-- whiteout/mod_daily.lua
-- Composable Daily Routine module for Whiteout Survival (com.gof.global).
-- Exposes independent composable micro-flows (with { prefix, nextState, summary }):
--   - M.registerMailFlow
--   - M.registerCheckinFlow
--   - M.registerVipFlow
--   - M.registerAllianceFlow
--   - M.registerMissionsFlow
-- And M.register(...) chains Mail -> Exploration -> Hero -> 7-Day Check-in -> VIP -> Alliance -> Missions -> Done.

local nav = require("whiteout.common_nav")
local modExplore = require("whiteout.mod_exploration")
local modHero = require("whiteout.mod_hero")
local modIntel = require("whiteout.mod_intel")
local sharedEventClaim = require("whiteout.shared_event_claim")
local modAlliance = require("whiteout.mod_alliance")

local M = {}

local function recordSkip(r, summary, featureName, reason)
    r.heartbeat("skip_" .. tostring(featureName))
    r.trace("feature_skipped", { feature = featureName, reason = reason or "locked_or_absent" })
    if summary and type(summary.skippedFeatures) == "table" then
        summary.skippedFeatures[#summary.skippedFeatures + 1] = featureName
    end
end

-- Micro-Flow 1: Mail claim-all
function M.registerMailFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "daily_mail"
    local nextState = opts.nextState
    local summary = opts.summary
    local onEmptyVisit = opts.onEmptyVisit
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sClaim = prefix .. "_claim"
    local sExit = prefix .. "_exit"

    local st = {
        enterMisses = 0,
        claimTapped = false,
        anyClaimed = false,
        tabSwitches = 0,
        visitedTabXs = {},
        reopenTries = 0,
        detailBackTries = 0,
        waitTicks = 0,
        exitTicks = 0,
        exitLoops = 0,
    }

    local function resetFlow()
        st.enterMisses = 0
        st.claimTapped = false
        st.anyClaimed = false
        st.tabSwitches = 0
        st.visitedTabXs = {}
        st.reopenTries = 0
        st.detailBackTries = 0
        st.waitTicks = 0
        st.exitTicks = 0
        st.exitLoops = 0
    end

    local function hasVisitedMailTab(px)
        for i = 1, #st.visitedTabXs do
            if math.abs(st.visitedTabXs[i] - px) <= 85 then
                return true
            end
        end
        return false
    end

    local function hasMailHudBadge(r)
        return (anchors.signal_hud_mail_badge and r.exists("signal_hud_mail_badge", { quiet = true }))
            or (anchors.signal_hud_mail_badge_v2 and r.exists("signal_hud_mail_badge_v2", { quiet = true }))
            or (anchors.signal_hud_mail_badge_v3 and r.exists("signal_hud_mail_badge_v3", { quiet = true }))
            or false
    end

    local function finishFlow(r, reason, badgeUnchanged)
        local wasEmpty = ((not st.anyClaimed) or badgeUnchanged == true) and reason ~= "mail_skipped"
        local finalReason = badgeUnchanged and "mail_badge_unchanged" or (reason or "mail_complete")
        resetFlow()
        tracker.resetStreak()
        if wasEmpty and type(onEmptyVisit) == "function" then
            onEmptyVisit(r, finalReason)
        end
        if nextState then
            return nextState
        end
        r.succeed(finalReason)
    end

    rt.state(sEnter, function(r)
        if nav.isMailScreen(r, anchors) then
            st.enterMisses = 0
            st.waitTicks = 0
            return sClaim
        end

        if r.tapAnchor("hud_btn_mail", { quiet = true, afterMs = delay + 550 }) then
            st.enterMisses = 0
            st.waitTicks = 0
            return sClaim
        end

        st.enterMisses = st.enterMisses + 1
        if nav.isInCity(r, anchors) and st.enterMisses >= 3 then
            recordSkip(r, summary, "mail", "locked_or_absent")
            return finishFlow(r, "mail_skipped")
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end

        if st.enterMisses >= 5 then
            recordSkip(r, summary, "mail", "entry_timeout")
            return finishFlow(r, "mail_skipped")
        end
    end)

    rt.state(sClaim, function(r)
        -- Wave 56.33 (ISS-1a88b346): Exclude ONLY `bag_screen_stats_icon` (unique to Bag), NEVER generic
        -- `bag_screen_marker` which false-matched Mail's identical white+blue top tab bar 680x on `mumu1`!
        local onBagStats = anchors.bag_screen_stats_icon and r.exists("bag_screen_stats_icon", { quiet = true })
        local inMailSubscreen = not nav.isOnCityOrWorldHud(r, anchors)
            and not onBagStats
            and not nav.isVipScreen(r, anchors)
            and anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true })
        local hasInactiveMailTabRed = (anchors.mail_tab_inactive_red_dot
                and r.exists("mail_tab_inactive_red_dot", { quiet = true }))
            or (anchors.mail_tab_inactive_red_dot_16x9
                and r.exists("mail_tab_inactive_red_dot_16x9", { quiet = true }))
        local onMail = nav.isMailScreen(r, anchors)
            or (inMailSubscreen and (r.exists("btn_mail_claim_all", { quiet = true })
                or r.exists("mail_empty_text", { quiet = true })
                or hasInactiveMailTabRed))
        if onMail then
            if st.detailBackTries > 0 then
                tracker.subscreenBackArrowTries = 0
                if tracker._dismissSettleAnchor == "btn_top_left_back_arrow" then
                    tracker._dismissSettleAnchor = nil
                    tracker._dismissSettleRound = -1
                end
            end
            if not st.claimTapped and r.tapAnchor("btn_mail_claim_all", { quiet = true, afterMs = delay + 750 }) then
                st.claimTapped = true
                st.anyClaimed = true
                st.waitTicks = 0
                tracker.speedupsExhausted = false
                tracker.newSpeedupsHarvested = true
                if summary then
                    summary.mailClaimed = true
                end
                r.trace("daily_mail_claimed", { tabSwitches = st.tabSwitches })
                return
            end

            -- Wave 56 + Wave 56.92 (Ops Wave 57 / mail_claim 16:9 & 720p): Sweep remaining unread Mail tabs
            -- (`战争`/`联盟`/`系统`/`报告`) via BOTH 20:9 `mail_tab_inactive_red_dot` AND 16:9/720p
            -- `mail_tab_inactive_red_dot_16x9` (max 4 tabs)!
            if st.tabSwitches < 4 then
                local tabAnchor, px, py, m = nil, nil, nil, nil
                for _, cand in ipairs({ "mail_tab_inactive_red_dot", "mail_tab_inactive_red_dot_16x9" }) do
                    if anchors[cand] then
                        local fx, fy, fm = r.find(cand, { quiet = true })
                        if fx and not hasVisitedMailTab(fx) then
                            tabAnchor, px, py, m = cand, fx, fy, fm
                            break
                        end
                    end
                end
                if px and tabAnchor then
                    st.visitedTabXs[#st.visitedTabXs + 1] = px
                    st.tabSwitches = st.tabSwitches + 1
                    st.claimTapped = false
                    st.waitTicks = 0
                    r.resetStagnation()
                    tracker.tapMatch(r, anchors, tabAnchor, px, py, m, delay + 600)
                    r.trace("daily_mail_switch_tab", { tabSwitch = st.tabSwitches, x = px, anchor = tabAnchor })
                    return
                end
            end

            if st.claimTapped
                or r.exists("mail_empty_text", { quiet = true })
                or not r.exists("btn_mail_claim_all", { quiet = true }) then
                st.exitTicks = 0
                return sExit
            end
        end

        st.waitTicks = st.waitTicks + 1
        -- Wave 56.101 (Ops Wave 66 / mumu1_20261209_183906_b431): If `daily_mail_reopen_retry` (or a laggy tap)
        -- landed inside a single Mail detail subscreen (`btn_top_left_back_arrow` visible off City/World/Bag/VIP,
        -- `not onMail`), back out once via `nav.tapBackArrowOrKey` (bounded `< 2`) to return to Mail inbox and claim!
        if inMailSubscreen and st.detailBackTries < 2 and st.waitTicks >= 2 then
            if nav.tapBackArrowOrKey(r, tracker, anchors, {
                reason = "daily_mail_detail_back",
                verifiedBackArrow = true,
            }) then
                if tracker.lastBackOrCloseOutcome ~= "settle" then
                    st.detailBackTries = st.detailBackTries + 1
                    r.trace("daily_mail_detail_back", {
                        attempt = st.detailBackTries,
                        outcome = tracker.lastBackOrCloseOutcome or "tap",
                    })
                end
                st.waitTicks = 0
                r.resetStagnation()
                return
            end
        end
        -- Wave 56.92 (Ops Wave 57 / phone_20261209_024910_eff8): If the initial `hud_btn_mail` tap was dropped on City
        -- HUD, retry tapping `hud_btn_mail` ONCE after 2 wait ticks instead of burning 6 idle ticks into 2400s backoff!
        if not st.anyClaimed and st.tabSwitches == 0 and st.reopenTries < 1 and st.waitTicks == 2
            and nav.isInCity(r, anchors)
            and r.tapAnchor("hud_btn_mail", { quiet = true, afterMs = delay + 650 }) then
            st.reopenTries = st.reopenTries + 1
            st.waitTicks = 0
            r.resetStagnation()
            r.trace("daily_mail_reopen_retry", { attempt = st.reopenTries })
            return
        end
        r.heartbeat("daily_mail_wait")
        if st.waitTicks >= 6 then
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            -- Wave 56.79 (Ops Wave 44 / ISS-a715c8c2): If the HUD mail red badge STILL persists untouched right after
            -- tapping `btn_mail_claim_all` with 0 unread tab switches (non-claimable unread report/notification!),
            -- escalate empty backoff so `autoloop_standby_wake` NEVER loops Mail every watcher slice!
            local badgePersisted = st.anyClaimed and st.tabSwitches == 0 and hasMailHudBadge(r)
            if badgePersisted then
                r.trace("daily_mail_badge_unchanged", { tabSwitches = st.tabSwitches })
            end
            return finishFlow(r, "mail_complete", badgePersisted)
        end

        st.exitLoops = st.exitLoops + 1
        if st.exitLoops >= 10 then
            return finishFlow(r, "mail_exit_cap")
        end
        if st.exitLoops == 8 then
            r.key("back", { afterMs = delay + 450 })
            return
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end

        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 8 then
            return finishFlow(r, "mail_complete")
        end
    end)

    return sEnter
end

-- Micro-Flow 2: 7-Day Check-in free reward (zero diamond / cash spend)
function M.registerCheckinFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "daily_checkin"
    local nextState = opts.nextState
    local summary = opts.summary
    local onEmptyVisit = opts.onEmptyVisit
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sClaim = prefix .. "_claim"
    local sExit = prefix .. "_exit"

    local st = {
        enterMisses = 0,
        claimTapped = false,
        claimTaps = 0,
        confirmedClaims = 0,
        sameGlowSpotTaps = 0,
        lastGlowY = nil,
        sawLoginGifts = false,
        justTappedEntry = false,
        panelSettled = false,
        openSettleTicks = 0,
        waitTicks = 0,
        exitTicks = 0,
        exitLoops = 0,
    }

    local function resetFlow()
        st.enterMisses = 0
        st.claimTapped = false
        st.claimTaps = 0
        st.confirmedClaims = 0
        st.sameGlowSpotTaps = 0
        st.lastGlowY = nil
        st.sawLoginGifts = false
        st.justTappedEntry = false
        st.panelSettled = false
        st.openSettleTicks = 0
        st.waitTicks = 0
        st.exitTicks = 0
        st.exitLoops = 0
    end

    local function findFreeLoginGift(r)
        for _, name in ipairs({ "btn_login_gift_free_glow_16x9", "btn_login_gift_free_glow", "btn_login_gift_day1_free" }) do
            if anchors[name] then
                local gx, gy, gm = r.find(name, { quiet = true })
                if gx then
                    return name, gx, gy, gm
                end
            end
        end
        return nil
    end

    local function finishFlow(r, reason)
        local claimed = st.claimTapped and math.max(1, st.confirmedClaims) or 0
        local finalReason = st.claimTapped and "claimed"
            or (st.sawLoginGifts and "already_claimed")
            or reason
            or "checkin_complete"
        r.trace("daily_checkin_done", {
            claimed = claimed,
            sawLoginGifts = st.sawLoginGifts,
            reason = finalReason,
            detail = (not st.claimTapped and st.sawLoginGifts) and "paid_only_or_already_claimed" or nil,
        })
        if not st.claimTapped and type(onEmptyVisit) == "function" then
            onEmptyVisit(r, finalReason)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then
            return nextState
        end
        r.succeed(reason or "checkin_complete")
    end

    rt.state(sEnter, function(r)
        local onLoginGifts = anchors.login_gifts_free_header and r.exists("login_gifts_free_header", { quiet = true })
        if onLoginGifts then
            st.sawLoginGifts = true
            st.panelSettled = true
        end
        if r.exists("checkin_7day_banner", { quiet = true })
            or r.exists("btn_7day_claim_green", { quiet = true })
            or onLoginGifts then
            st.enterMisses = 0
            st.waitTicks = 0
            return sClaim
        end

        if (anchors.hud_btn_7day_checkin and r.tapAnchor("hud_btn_7day_checkin", { quiet = true, afterMs = delay + 600 }))
            or (anchors.signal_hud_7day_calendar_red and r.tapAnchor("signal_hud_7day_calendar_red", { quiet = true, afterMs = delay + 850 })) then
            st.enterMisses = 0
            st.waitTicks = 0
            st.justTappedEntry = true
            st.panelSettled = false
            st.openSettleTicks = 0
            return sClaim
        end

        st.enterMisses = st.enterMisses + 1
        if nav.isInCity(r, anchors) and st.enterMisses >= 2 then
            recordSkip(r, summary, "7day_checkin", "locked_or_absent")
            return finishFlow(r, "checkin_skipped")
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end

        if st.enterMisses >= 5 then
            recordSkip(r, summary, "7day_checkin", "locked_or_absent")
            return finishFlow(r, "checkin_skipped")
        end
    end)

    rt.state(sClaim, function(r)
        if anchors.login_gifts_free_header and r.exists("login_gifts_free_header", { quiet = true }) then
            st.sawLoginGifts = true
            -- Wave 56.109 (ISS-df2a8fe1): Absorb 1 post-open settle beat so 登录好礼 scroll/fade-in completes before tapping the left 免费 column.
            if st.justTappedEntry and not st.panelSettled then
                st.panelSettled = true
                st.justTappedEntry = false
                r.heartbeat("daily_checkin_panel_settle")
                r.sleep(450)
                return
            end
            st.justTappedEntry = false
            local glowName, gx, gy, gm = findFreeLoginGift(r)
            if glowName then
                local sy = (gm and gm.scaleY and gm.scaleY > 0) and gm.scaleY or (select(2, r.getScale()) or 1.0)
                local sameSpot = st.lastGlowY ~= nil and math.abs(gy - st.lastGlowY) <= (45 * sy)
                if st.claimTaps > 0 and not sameSpot then
                    st.confirmedClaims = st.confirmedClaims + 1
                    st.sameGlowSpotTaps = 0
                end
                if st.claimTaps < 4 and (not sameSpot or st.sameGlowSpotTaps < 2) then
                    tracker.tapMatch(r, anchors, glowName, gx, gy, gm, delay + 850)
                    st.claimTapped = true
                    st.claimTaps = st.claimTaps + 1
                    st.sameGlowSpotTaps = sameSpot and (st.sameGlowSpotTaps + 1) or 1
                    st.lastGlowY = gy
                    st.waitTicks = 0
                    tracker.speedupsExhausted = false
                    tracker.newSpeedupsHarvested = true
                    if summary then
                        summary.checkinClaimed = true
                    end
                    r.trace("daily_checkin_claimed", { mode = "login_gifts_free", tap = st.claimTaps, y = gy })
                    return
                end
                r.trace("daily_checkin_glow_persisted", {
                    taps = st.claimTaps,
                    confirmed = st.confirmedClaims,
                    lastY = gy,
                })
                if st.confirmedClaims == 0 then
                    st.claimTapped = false
                end
            elseif st.claimTaps > 0 then
                st.confirmedClaims = st.confirmedClaims + 1
            end
            if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 }) then
                st.exitTicks = 0
                return sExit
            end
        end

        if not st.claimTapped and r.tapAnchor("btn_7day_claim_green", { quiet = true, afterMs = delay + 750 }) then
            st.claimTapped = true
            st.waitTicks = 0
            tracker.speedupsExhausted = false
            tracker.newSpeedupsHarvested = true
            if summary then
                summary.checkinClaimed = true
            end
            r.trace("daily_checkin_claimed", { mode = "7day_banner" })
            return
        end

        if r.exists("checkin_7day_banner", { quiet = true }) then
            r.tapAnchor("checkin_7day_banner", { quiet = true, afterMs = delay + 450 })
            st.exitTicks = 0
            return sExit
        end

        if nav.isInCity(r, anchors) then
            local hasBackArrow = anchors.btn_top_left_back_arrow
                and r.exists("btn_top_left_back_arrow", { quiet = true })
            -- Wave 56.85 (Ops Wave 50 / mumu1_145058): Tolerate up to 2 fade-in settle ticks right after tapping
            -- `signal_hud_7day_calendar_red` when `hud_world_btn` lingers for 1 frame before `登录好礼` finishes opening!
            if st.justTappedEntry and not st.claimTapped and not st.sawLoginGifts
                and not hasBackArrow and st.openSettleTicks < 2 then
                st.openSettleTicks = st.openSettleTicks + 1
                r.heartbeat("daily_checkin_open_settle")
                r.sleep(450)
                return
            end
            return finishFlow(r, "checkin_complete")
        end
        st.justTappedEntry = false

        st.waitTicks = st.waitTicks + 1
        r.heartbeat("daily_checkin_wait")
        if st.waitTicks >= 4 then
            st.exitTicks = 0
            return sExit
        end
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            return finishFlow(r, "checkin_complete")
        end

        st.exitLoops = st.exitLoops + 1
        if st.exitLoops >= 10 then
            return finishFlow(r, "checkin_exit_cap")
        end
        if st.exitLoops == 8 then
            r.key("back", { afterMs = delay + 450 })
            return
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end

        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 6 then
            return finishFlow(r, "checkin_complete")
        end
    end)

    return sEnter
end

-- Micro-Flow 3: VIP daily points claim (zero diamond / cash spend)
function M.registerVipFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "daily_vip"
    local nextState = opts.nextState
    local summary = opts.summary
    local onEmptyVisit = opts.onEmptyVisit
    local onClaimed = opts.onClaimed
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sClaim = prefix .. "_claim"
    local sExit = prefix .. "_exit"

    local st = {
        enterMisses = 0,
        claimTapped = false,
        pointsClaimed = false,
        freeChestClaimed = false,
        postClaimWait = 0,
        doneEmitted = false,
        waitTicks = 0,
        exitTicks = 0,
        exitLoops = 0,
    }

    local function resetFlow()
        st.enterMisses = 0
        st.claimTapped = false
        st.pointsClaimed = false
        st.freeChestClaimed = false
        st.postClaimWait = 0
        st.doneEmitted = false
        st.waitTicks = 0
        st.exitTicks = 0
        st.exitLoops = 0
    end

    local function isVipSpendHazardOpen(r)
        return (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
            or (anchors.modal_cash_shop_header and r.exists("modal_cash_shop_header", { quiet = true }))
            or (anchors.modal_first_topup_banner and r.exists("modal_first_topup_banner", { quiet = true }))
            or (anchors.modal_first_topup_close_x and r.exists("modal_first_topup_close_x", { quiet = true }))
            or (anchors.modal_milestone_pack_close_x and r.exists("modal_milestone_pack_close_x", { quiet = true }))
            or (anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
            or false
    end

    local function emitVipDoneOnce(r, fallbackReason)
        if st.doneEmitted then
            return
        end
        st.doneEmitted = true
        local claimedCount = (st.pointsClaimed and 1 or 0) + (st.freeChestClaimed and 1 or 0)
        if claimedCount > 0 or st.claimTapped then
            r.trace("daily_vip_done", {
                claimed = math.max(1, claimedCount),
                pointsClaimed = st.pointsClaimed == true,
                freeChestClaimed = st.freeChestClaimed == true,
                reason = "claimed",
            })
        else
            r.trace("daily_vip_done", {
                claimed = 0,
                pointsClaimed = false,
                freeChestClaimed = false,
                reason = fallbackReason or "already_claimed",
            })
        end
    end

    local function finishFlow(r, reason)
        local claimedCount = (st.pointsClaimed and 1 or 0) + (st.freeChestClaimed and 1 or 0)
        local didClaim = (claimedCount > 0) or (st.claimTapped == true)
        local stats = {
            reason = reason or "vip_complete",
            claimed = didClaim and math.max(1, claimedCount) or 0,
            pointsClaimed = st.pointsClaimed == true,
            freeChestClaimed = st.freeChestClaimed == true,
        }
        if didClaim then
            if type(onClaimed) == "function" then
                onClaimed(r, stats)
            end
        elseif type(onEmptyVisit) == "function" then
            onEmptyVisit(r, reason)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then
            return nextState
        end
        r.succeed(reason or "vip_complete")
    end

    rt.state(sEnter, function(r)
        if nav.isVipScreen(r, anchors) then
            st.enterMisses = 0
            st.waitTicks = 0
            return sClaim
        end

        for _, vipAnchor in ipairs({ "hud_btn_vip", "hud_btn_vip_active_gold", "signal_hud_vip_red" }) do
            if anchors[vipAnchor] and r.tapAnchor(vipAnchor, { quiet = true, afterMs = delay + 600 }) then
                st.enterMisses = 0
                st.waitTicks = 0
                r.trace("feature_unlocked", { feature = "vip", anchor = vipAnchor })
                return sClaim
            end
        end

        st.enterMisses = st.enterMisses + 1
        if nav.isInCity(r, anchors) and st.enterMisses >= 2 then
            recordSkip(r, summary, "vip", "locked_or_absent")
            return finishFlow(r, "vip_skipped")
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end

        if st.enterMisses >= 4 then
            recordSkip(r, summary, "vip", "entry_timeout")
            return finishFlow(r, "vip_skipped")
        end
    end)

    rt.state(sClaim, function(r)
        -- Wave 39 (ISS-d85ce407): dismiss Polar-bear `连续登录天数` modal (center-attached for 1440x2560 + 1440x3200)
        if anchors.modal_vip_login_days_close_x
            and r.tapAnchor("modal_vip_login_days_close_x", { quiet = true, afterMs = delay + 350 }) then
            st.waitTicks = 0
            r.trace("daily_vip_dismiss_login_days_modal", {})
            return
        end
        if anchors.modal_vip_login_close_x
            and r.tapAnchor("modal_vip_login_close_x", { quiet = true, afterMs = delay + 350 }) then
            st.waitTicks = 0
            r.trace("daily_vip_dismiss_login_modal", {})
            return
        end

        -- Wave 56.107 Addendum: dismiss post-claim reward banner via empty bottom-left margin (120,3060,bottom ->
        -- (60,1210) at 720p, >=144px left of BtnActive `20:57:46` & >=442px away from BtnBuy `US$9.99`!)
        if st.claimTapped
            and ((anchors.prompt_tap_to_exit and r.exists("prompt_tap_to_exit", { quiet = true }))
                or (anchors.banner_chapter_reward and r.exists("banner_chapter_reward", { quiet = true }))) then
            st.waitTicks = 0
            st.postClaimWait = 0
            r.tap(120, 3060, {
                attach = "bottom",
                label = "vip_claim_reward_dismiss",
                afterMs = delay + 450,
            })
            r.trace("daily_vip_dismiss_reward_banner", {})
            return
        end

        if nav.isVipScreen(r, anchors) then
            if not st.pointsClaimed
                and anchors.btn_vip_daily_points_red
                and r.tapAnchor("btn_vip_daily_points_red", { quiet = true, afterMs = delay + 700 }) then
                st.pointsClaimed = true
                st.claimTapped = true
                st.postClaimWait = 0
                st.waitTicks = 0
                if summary then
                    summary.vipClaimed = true
                end
                r.trace("daily_vip_claimed", { kind = "daily_points", anchor = "btn_vip_daily_points_red" })
                return
            end

            if not st.freeChestClaimed
                and not isVipSpendHazardOpen(r)
                and anchors.btn_vip_daily_free_chest_green
                and r.tapAnchor("btn_vip_daily_free_chest_green", { quiet = true, afterMs = delay + 700 }) then
                st.freeChestClaimed = true
                st.claimTapped = true
                st.postClaimWait = 1
                st.waitTicks = 0
                if summary then
                    summary.vipClaimed = true
                end
                r.trace("daily_vip_claimed", { kind = "daily_free_chest", anchor = "btn_vip_daily_free_chest_green" })
                return
            end

            if st.freeChestClaimed and st.postClaimWait > 0 then
                st.postClaimWait = st.postClaimWait - 1
                r.heartbeat("daily_vip_post_claim_settle")
                r.sleep(450)
                return
            end

            emitVipDoneOnce(r, "already_claimed")
            st.exitTicks = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        r.heartbeat("daily_vip_wait")
        if st.waitTicks >= 4 then
            st.exitTicks = 0
            return sExit
        end
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            return finishFlow(r, "vip_complete")
        end

        st.exitLoops = st.exitLoops + 1
        if st.exitLoops >= 10 then
            return finishFlow(r, "vip_exit_cap")
        end
        if st.exitLoops == 8 then
            r.key("back", { afterMs = delay + 450 })
            return
        end

        if anchors.modal_vip_login_days_close_x
            and r.tapAnchor("modal_vip_login_days_close_x", { quiet = true, afterMs = delay + 350 }) then
            st.exitTicks = 0
            r.trace("daily_vip_exit_dismiss_login_days", {})
            return
        end
        if anchors.modal_vip_login_close_x
            and r.tapAnchor("modal_vip_login_close_x", { quiet = true, afterMs = delay + 350 }) then
            st.exitTicks = 0
            r.trace("daily_vip_exit_dismiss_login", {})
            return
        end
        -- Wave 39 (ISS-d7824a3c) + Wave 56.15 (ISS-4fab3401): on VIP screen, use paced back arrow with
        -- deterministic `key("back")` escalation (`tries >= 2`) so slow 720p never over-taps Chief Avatar!
        if nav.isVipScreen(r, anchors)
            and not nav.tryTapSubscreenTutorialHand(r, tracker, anchors)
            and nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "daily_vip_exit_back_arrow" }) then
            st.exitTicks = 0
            return
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end

        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 6 then
            return finishFlow(r, "vip_complete")
        end
    end)

    return sEnter
end

-- Micro-Flow 4: Alliance open-join (optional) + FREE Alliance Chests (`联盟宝箱`) + FREE Alliance Shop (`联盟商店`,
-- Alliance Coins ONLY — ZERO diamonds!) + FREE Alliance Tech (`联盟科技`) + FREE Alliance Help (`联盟互助`)
-- Strictly ZERO diamond / cash spending (never touches yellow diamond donate button or paid gift `前往` CTA!).
-- Micro-Flow 4: Alliance Center pipeline extracted into standalone `modules/whiteout/mod_alliance.lua` (Wave 56.50 / ISS-3cedd887).
-- Retained as a thin backwards-compatible re-export so `whiteout-daily` and external callers remain 100% compatible.
function M.registerAllianceFlow(rt, tracker, anchors, opts)
    return modAlliance.registerAllianceFlow(rt, tracker, anchors, opts)
end

-- Micro-Flow 5: Daily Missions (`每日任务` tab; gracefully skips on Lv.4 chapter-only modal)
function M.registerMissionsFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "daily_missions"
    local nextState = opts.nextState
    local summary = opts.summary
    local onEmptyVisit = opts.onEmptyVisit
    local maxMissionClaims = tonumber(opts.maxMissionClaims) or 10
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sClaim = prefix .. "_claim"
    local sExit = prefix .. "_exit"

    local st = {
        enterMisses = 0,
        waitTicks = 0,
        claimed = 0,
        activityChestsClaimed = 0,
        tabSwitchTries = 0,
        checkedGrowth = false,
        growthRetryTries = 0,
        recognizedMissionsModal = false,
        dailyFadeSettleTicks = 0,
        growthSwitchSettleTicks = 0,
        chapterFadeSettleTicks = 0,
        exitTicks = 0,
        exitLoops = 0,
    }

    local function resetFlow()
        st.enterMisses = 0
        st.waitTicks = 0
        st.claimed = 0
        st.activityChestsClaimed = 0
        st.tabSwitchTries = 0
        st.checkedGrowth = false
        st.checkedDailyFromChapter = false
        st.growthRetryTries = 0
        st.recognizedMissionsModal = false
        st.dailyFadeSettleTicks = 0
        st.growthSwitchSettleTicks = 0
        st.chapterFadeSettleTicks = 0
        st.exitTicks = 0
        st.exitLoops = 0
    end

    local function markMissionsCond(r, outcome, cdSec)
        if type(r.markModuleCondition) == "function" then
            r.markModuleCondition("daily_missions", outcome, { cooldownSec = cdSec })
        elseif outcome == "clear_cooldown" then
            nav.persistDelete(r, "cond_cd:daily_missions")
        elseif type(cdSec) == "number" and cdSec > 0 then
            nav.persistSet(r, "cond_cd:daily_missions", os.time() + math.floor(cdSec))
        end
    end

    local function finishFlow(r, reason, finishOpts)
        finishOpts = finishOpts or {}
        local gated = finishOpts.skipEmptyBackoff == true
        local totalClaimed = (st.claimed or 0) + (st.activityChestsClaimed or 0)
        local wasEmpty = (totalClaimed == 0 and reason ~= "missions_skipped" and not gated)
        resetFlow()
        tracker.resetStreak()
        if not gated then
            if totalClaimed > 0 then
                markMissionsCond(r, "clear_cooldown", 0)
            elseif wasEmpty then
                local escalatedSec = nil
                if type(onEmptyVisit) == "function" then
                    escalatedSec = select(1, onEmptyVisit(r, reason or "missions_empty"))
                end
                local finalCd = math.max(1800, tonumber(escalatedSec) or 1800)
                markMissionsCond(r, "empty_backoff", finalCd)
            end
        end
        if nextState then
            return nextState
        end
        r.succeed(reason or "missions_complete")
    end

    rt.state(sEnter, function(r)
        local hasWildernessModal = anchors.modal_wilderness_explore_close_x
            and r.exists("modal_wilderness_explore_close_x", { quiet = true })
        if not hasWildernessModal and ((anchors.missions_header_daily and r.exists("missions_header_daily", { quiet = true }))
            or (anchors.missions_tab_daily_active and r.exists("missions_tab_daily_active", { quiet = true }))
            or (not nav.isInCity(r, anchors) and ((anchors.missions_tab_daily_inactive and r.exists("missions_tab_daily_inactive", { quiet = true }))
                or (anchors.missions_tab_daily_inactive_3tab and r.exists("missions_tab_daily_inactive_3tab", { quiet = true }))
                or (anchors.missions_tab_chapter_active and r.exists("missions_tab_chapter_active", { quiet = true }))))) then
            st.enterMisses = 0
            st.waitTicks = 0
            return sClaim
        end

        if nav.isInCity(r, anchors) and opts.enforceConditionGate ~= false and type(r.shouldRun) == "function" then
            local okRun, skipReason = r.shouldRun("daily_missions", {})
            if not okRun then
                return finishFlow(r, "missions_gated_" .. tostring(skipReason or "skipped"), { skipEmptyBackoff = true })
            end
        end

        if (anchors.hud_btn_missions and r.tapAnchor("hud_btn_missions", { quiet = true, afterMs = delay + 600 }))
            or (anchors.signal_hud_missions_badge_v3 and r.tapAnchor("signal_hud_missions_badge_v3", { quiet = true, afterMs = delay + 600 }))
            or (anchors.signal_hud_missions_badge and r.tapAnchor("signal_hud_missions_badge", { quiet = true, afterMs = delay + 600 }))
            or (anchors.signal_hud_missions_badge_v2 and r.tapAnchor("signal_hud_missions_badge_v2", { quiet = true, afterMs = delay + 600 })) then
            st.enterMisses = 0
            st.waitTicks = 0
            return sClaim
        end

        st.enterMisses = st.enterMisses + 1
        -- Wave 56.77 (ISS-fce37b84 / mumu2 002554): Tolerate 1-frame 720p HUD badge flicker before skipping!
        if nav.isInCity(r, anchors) and st.enterMisses >= 2 then
            recordSkip(r, summary, "daily_missions", "locked_or_absent")
            return finishFlow(r, "missions_skipped")
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end

        if st.enterMisses >= 4 then
            recordSkip(r, summary, "daily_missions", "entry_timeout")
            return finishFlow(r, "missions_skipped")
        end
        r.sleep(350)
    end)

    rt.state(sClaim, function(r)
        -- Wave 56.138 (Ops Wave 103 / mumu3:ISS-1c989788 P0 Zero-Spend Defense-in-Depth):
        -- Fail closed if `modal_get_more_header` (`获取更多` / EN `Obtain more`) is ever active inside `sClaim`:
        -- close immediately via `modal_get_more_close_x` (or `key:back` fallback when close-X is occluded) and
        -- NEVER fall through to tapping `btn_claim_green` or mission tabs (which overlap `Obtain more` row/diamond CTAs)!
        if anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }) then
            local closeVia = nil
            if anchors.modal_get_more_close_x
                and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delay + 550 }) then
                closeVia = "close_x"
            else
                r.key("back", { afterMs = delay + 650 })
                closeVia = "key_back"
            end
            st.waitTicks = 0
            r.resetStagnation()
            r.trace("missions_get_more_modal_closed", { via = closeVia })
            return
        end

        -- Wave 56.13 (ISS-3f873082): Dismiss Daily Activity Chest `获得奖励` (`banner_chapter_reward`) or
        -- `点击任意位置退出` (`prompt_tap_to_exit`) overlay BEFORE matching green claim buttons underneath!
        if anchors.banner_chapter_reward
            and r.tapAnchor("banner_chapter_reward", { quiet = true, afterMs = delay + 350 }) then
            r.resetStagnation()
            tracker.resetStreak()
            st.activityChestsClaimed = st.activityChestsClaimed + 1
            st.waitTicks = 0
            r.trace("daily_mission_reward_dismissed", { source = "banner_chapter_reward", count = st.activityChestsClaimed })
            return
        end
        if not nav.isOnCityOrWorldHud(r, anchors)
            and not (anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }))
            and anchors.prompt_tap_to_exit
            and r.tapAnchor("prompt_tap_to_exit", { quiet = true, afterMs = delay + 350 }) then
            r.resetStagnation()
            tracker.resetStreak()
            st.activityChestsClaimed = st.activityChestsClaimed + 1
            st.waitTicks = 0
            r.trace("daily_mission_reward_dismissed", { source = "prompt_tap_to_exit", count = st.activityChestsClaimed })
            return
        end

        local hasWildernessModal = anchors.modal_wilderness_explore_close_x
            and r.exists("modal_wilderness_explore_close_x", { quiet = true })
        local hasDailyTabActive = anchors.missions_tab_daily_active
            and r.exists("missions_tab_daily_active", { quiet = true }) or false
        local hasDailyTabInactive = ((anchors.missions_tab_daily_inactive
                and r.exists("missions_tab_daily_inactive", { quiet = true }))
            or (anchors.missions_tab_daily_inactive_3tab
                and r.exists("missions_tab_daily_inactive_3tab", { quiet = true }))) and true or false
        local hasChapterTabActive = anchors.missions_tab_chapter_active
            and r.exists("missions_tab_chapter_active", { quiet = true }) or false
        local hasMissionsHeader = anchors.missions_header_daily
            and r.exists("missions_header_daily", { quiet = true }) or false
        -- Wave 56.81 (Ops Wave 46 / mumu2 653c): Once `st.checkedGrowth` switched tabs and `missions_tab_daily_active`
        -- disappears (or `missions_tab_daily_inactive` appears), NEVER let shared blue header `missions_header_daily`
        -- shadow the Growth-tab handler below!
        local onDailyTab = not hasWildernessModal
            and not hasDailyTabInactive
            and (hasDailyTabActive
                or (hasMissionsHeader and not st.checkedGrowth))

        if onDailyTab then
            st.recognizedMissionsModal = true
            if st.claimed < maxMissionClaims then
                local claimAnchor = nil
                if anchors.btn_missions_claim_all_green
                    and r.tapAnchor("btn_missions_claim_all_green", { quiet = true, afterMs = delay + 650 }) then
                    claimAnchor = "btn_missions_claim_all_green"
                elseif anchors.btn_mission_claim_green
                    and r.tapAnchor("btn_mission_claim_green", { quiet = true, afterMs = delay + 650 }) then
                    claimAnchor = "btn_mission_claim_green"
                elseif anchors.btn_claim_green
                    and r.tapAnchor("btn_claim_green", { quiet = true, afterMs = delay + 650 }) then
                    claimAnchor = "btn_claim_green"
                elseif anchors.btn_main_quest_claim_green
                    and r.tapAnchor("btn_main_quest_claim_green", { quiet = true, afterMs = delay + 650 }) then
                    claimAnchor = "btn_main_quest_claim_green"
                end
                if claimAnchor then
                    r.resetStagnation()
                    st.claimed = st.claimed + 1
                    st.dailyFadeSettleTicks = 0
                    tracker.speedupsExhausted = false
                    tracker.newSpeedupsHarvested = true
                    if summary then
                        summary.missionsClaimed = (summary.missionsClaimed or 0) + 1
                    end
                    st.waitTicks = 0
                    r.trace("daily_mission_claimed", { count = st.claimed, anchor = claimAnchor })
                    return
                end
            end

            -- Wave 56.77 (ISS-fce37b84 / mumu2 720p): Absorb 1 fade-in settle tick on Daily tab before exiting
            -- with claimed=0 so slow 720p modal row rendering never causes premature empty visits!
            if st.claimed == 0 and not st.checkedGrowth and st.dailyFadeSettleTicks < 1 then
                st.dailyFadeSettleTicks = st.dailyFadeSettleTicks + 1
                r.heartbeat("daily_missions_fade_settle")
                r.sleep(450)
                return
            end

            if not st.checkedGrowth and anchors.missions_tab_growth_inactive_red
                and r.tapAnchor("missions_tab_growth_inactive_red", { quiet = true, afterMs = delay + 600 }) then
                st.checkedGrowth = true
                st.growthSwitchSettleTicks = 0
                st.waitTicks = 0
                r.trace("daily_missions_switch_growth", { via = "red_dot" })
                return
            end

            -- Wave 56.77 + Wave 56.92 (Ops Wave 57 / ISS-a4ba434c + ISS-8fba3413): After draining Daily tab (even
            -- when `st.claimed > 0`!), probe the adjacent non-spend `成长任务` tab ONCE so unclaimed Growth / Main
            -- Quest rewards (`将厨房升到5级 (5/5)`, `将1位英雄升到2星 (12/12)`) are NEVER left behind after claiming Daily!
            if not st.checkedGrowth and not nav.isOnCityOrWorldHud(r, anchors) then
                st.checkedGrowth = true
                st.growthSwitchSettleTicks = 0
                st.waitTicks = 0
                local dx, dy, dm = nil, nil, nil
                if anchors.missions_tab_daily_active then
                    dx, dy, dm = r.find("missions_tab_daily_active", { quiet = true })
                end
                r.resetStagnation()
                if dx then
                    local sx = (dm and dm.scaleX) or select(1, r.getScale()) or 1.0
                    local sy = (dm and dm.scaleY) or select(2, r.getScale()) or 1.0
                    r.tap(math.floor(dx - 456 * sx + 0.5), math.floor(dy - 30 * sy + 0.5), {
                        raw = true,
                        label = "missions_tab_growth_probe",
                        afterMs = delay + 600,
                    })
                    r.trace("daily_missions_switch_growth", { via = "growth_probe_relative", dailyClaimed = st.claimed })
                else
                    -- (590, 2635) lands cleanly inside `成长任务` across BOTH 2-tab (260..710) and 3-tab (495..945) layouts!
                    r.tap(590, 2635, {
                        attach = "center",
                        label = "missions_tab_growth_probe",
                        afterMs = delay + 600,
                    })
                    r.trace("daily_missions_switch_growth", { via = "growth_probe_center", dailyClaimed = st.claimed })
                end
                return
            end

            -- Wave 56.77 + Wave 56.92 (mumu1 Cycle 1 r39): Absorb 1 settle tick if `missions_tab_daily_active` lingers
            -- right after tapping Growth tab; if `missions_tab_growth_inactive_red` is STILL visible after settling
            -- (e.g. first tap swallowed by reward banner fade-out), retry ONCE before exiting!
            if st.checkedGrowth and st.growthSwitchSettleTicks < 1 then
                st.growthSwitchSettleTicks = st.growthSwitchSettleTicks + 1
                r.heartbeat("daily_missions_growth_settle")
                r.sleep(450)
                return
            end
            if st.checkedGrowth and st.growthRetryTries < 1 and anchors.missions_tab_growth_inactive_red
                and r.tapAnchor("missions_tab_growth_inactive_red", { quiet = true, afterMs = delay + 600 }) then
                st.growthRetryTries = st.growthRetryTries + 1
                st.growthSwitchSettleTicks = 0
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("daily_missions_switch_growth_retry", { via = "red_dot", attempt = st.growthRetryTries })
                return
            end

            local dailyDoneReason = (st.claimed > 0) and "claimed"
                or (st.checkedGrowth and "all_already_claimed" or nil)
            r.trace("daily_missions_done", {
                claimed = st.claimed,
                checkedGrowth = st.checkedGrowth,
                reason = dailyDoneReason,
            })
            st.exitTicks = 0
            return sExit
        end

        -- Wave 56.93 (Ops Wave 58 / ISS-e55cfc94): Fix table-truthy bug (`anchors.missions_tab_daily_inactive`) and
        -- support full 3-tab sweep (`章节任务 -> 每日任务 -> 成长任务`) so opening on `章节任务` never skips Daily/Growth!
        local onNonDailyMissionsTab = not nav.isInCity(r, anchors)
            and (hasDailyTabInactive or hasChapterTabActive or st.checkedGrowth)
        if onNonDailyMissionsTab then
            if hasDailyTabInactive or hasChapterTabActive then
                st.recognizedMissionsModal = true
            end
            if st.claimed < maxMissionClaims then
                local gClaimAnchor = nil
                if anchors.btn_missions_claim_all_green
                    and r.tapAnchor("btn_missions_claim_all_green", { quiet = true, afterMs = delay + 600 }) then
                    gClaimAnchor = "btn_missions_claim_all_green"
                elseif anchors.btn_mission_claim_green
                    and r.tapAnchor("btn_mission_claim_green", { quiet = true, afterMs = delay + 600 }) then
                    gClaimAnchor = "btn_mission_claim_green"
                elseif anchors.btn_claim_green
                    and r.tapAnchor("btn_claim_green", { quiet = true, afterMs = delay + 600 }) then
                    gClaimAnchor = "btn_claim_green"
                elseif anchors.btn_main_quest_claim_green
                    and r.tapAnchor("btn_main_quest_claim_green", { quiet = true, afterMs = delay + 600 }) then
                    gClaimAnchor = "btn_main_quest_claim_green"
                end
                if gClaimAnchor then
                    r.resetStagnation()
                    st.claimed = st.claimed + 1
                    st.growthSwitchSettleTicks = 0
                    tracker.speedupsExhausted = false
                    tracker.newSpeedupsHarvested = true
                    if summary then
                        summary.missionsClaimed = (summary.missionsClaimed or 0) + 1
                    end
                    st.waitTicks = 0
                    r.trace(hasChapterTabActive and "chapter_task_claimed_in_missions" or "growth_mission_claimed", {
                        count = st.claimed,
                        anchor = gClaimAnchor,
                    })
                    return
                end
            end
            if st.checkedGrowth then
                if st.claimed == 0 and st.growthSwitchSettleTicks < 1 then
                    st.growthSwitchSettleTicks = st.growthSwitchSettleTicks + 1
                    r.heartbeat("daily_missions_growth_settle")
                    r.sleep(450)
                    return
                end
                local growthDoneReason = (st.claimed > 0) and "claimed"
                    or (st.recognizedMissionsModal and "all_already_claimed" or nil)
                r.trace("growth_missions_done", {
                    claimed = st.claimed,
                    reason = growthDoneReason,
                })
                st.exitTicks = 0
                return sExit
            end
            if st.tabSwitchTries < 2 then
                local switchedVia = nil
                if anchors.missions_tab_daily_inactive_3tab
                    and r.tapAnchor("missions_tab_daily_inactive_3tab", { quiet = true, afterMs = delay + 550 }) then
                    switchedVia = "missions_tab_daily_inactive_3tab"
                elseif anchors.missions_tab_daily_inactive
                    and r.tapAnchor("missions_tab_daily_inactive", { quiet = true, afterMs = delay + 550 }) then
                    switchedVia = "missions_tab_daily_inactive"
                elseif hasChapterTabActive and anchors.missions_tab_chapter_active then
                    local cx, cy, cm = r.find("missions_tab_chapter_active", { quiet = true })
                    if cx then
                        local sx = (cm and cm.scaleX) or select(1, r.getScale()) or 1.0
                        local sy = (cm and cm.scaleY) or select(2, r.getScale()) or 1.0
                        r.tap(math.floor(cx + 678 * sx + 0.5), math.floor(cy - 5 * sy + 0.5), {
                            raw = true,
                            label = "missions_tab_daily_from_chapter",
                            afterMs = delay + 550,
                        })
                        switchedVia = "chapter_relative"
                    end
                end
                if switchedVia then
                    st.tabSwitchTries = st.tabSwitchTries + 1
                    if hasChapterTabActive then
                        st.checkedDailyFromChapter = true
                        r.trace("daily_missions_switch_from_chapter", {
                            target = "daily",
                            via = switchedVia,
                            chapterClaimed = st.claimed,
                        })
                    else
                        r.trace("feature_unlocked", { feature = "daily_missions", via = switchedVia })
                    end
                    st.waitTicks = 0
                    return
                end
            end
        end

        -- Wave 56.33 (ISS-026cc748): Chapter Missions dialog (`chapter_dialog_close` / `chapter_header_title`) on early
        -- 1-tab accounts (no Daily/Growth tabs) or after 3-tab switch retries exhaust.
        if r.exists("chapter_dialog_close", { quiet = true })
            or (anchors.chapter_header_title and r.exists("chapter_header_title", { quiet = true })) then
            if st.claimed < maxMissionClaims
                and ((anchors.btn_claim_green and r.tapAnchor("btn_claim_green", { quiet = true, afterMs = delay + 650 }))
                    or (anchors.btn_mission_claim_green and r.tapAnchor("btn_mission_claim_green", { quiet = true, afterMs = delay + 650 }))
                    or (anchors.btn_main_quest_claim_green and r.tapAnchor("btn_main_quest_claim_green", { quiet = true, afterMs = delay + 650 }))) then
                r.resetStagnation()
                st.claimed = st.claimed + 1
                st.waitTicks = 0
                st.chapterFadeSettleTicks = 0
                tracker.speedupsExhausted = false
                tracker.newSpeedupsHarvested = true
                if summary then
                    summary.missionsClaimed = (summary.missionsClaimed or 0) + 1
                end
                r.trace("chapter_task_claimed_in_missions", { count = st.claimed })
                return
            end
            if st.chapterFadeSettleTicks < 1 then
                st.chapterFadeSettleTicks = st.chapterFadeSettleTicks + 1
                r.heartbeat("chapter_missions_fade_settle")
                r.sleep(500)
                return
            end
            if st.claimed > 0 then
                r.trace("daily_missions_done", { claimed = st.claimed, mode = "chapter" })
            else
                recordSkip(r, summary, "daily_missions", "locked_or_absent")
            end
            st.exitTicks = 0
            return sExit
        end

        -- Wave 56.33 (ISS-026cc748 / 8a4d r08->r13): Slow 720p (`mumu2`) takes ~2.5-4s to render the Missions / Chapter
        -- modal after tapping `hud_btn_missions`; pace wait ticks with 450ms sleep and allow >= 9 ticks!
        st.waitTicks = st.waitTicks + 1
        r.heartbeat("daily_missions_wait")
        if st.waitTicks >= 9 then
            recordSkip(r, summary, "daily_missions", "locked_or_absent")
            st.exitTicks = 0
            return sExit
        end
        r.sleep(450)
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            return finishFlow(r, "missions_complete")
        end

        st.exitLoops = st.exitLoops + 1
        if st.exitLoops >= 10 then
            return finishFlow(r, "missions_exit_cap")
        end
        if st.exitLoops == 8 then
            r.key("back", { afterMs = delay + 450 })
            return
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end

        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 6 then
            return finishFlow(r, "missions_complete")
        end
    end)

    return sEnter
end

-- Wave 56.77 (Ops Wave 42 / ISS-bac21c24 / hsqsl#87): Declarative policy reader for `regular_events`
-- via `rt.getModulePolicy` / `rt.getModuleParam` with 30m (1800s) check cooldown & >= 1h (3600s) empty/paid backoff floor!
function M.readRegularEventsPolicy(r, opts)
    opts = opts or {}
    local enabled = true
    local cooldownSec = tonumber(opts.cooldownSec)
    local emptyCooldownSec = tonumber(opts.emptyCooldownSec)
    local maxEmptyCooldownSec = tonumber(opts.maxEmptyCooldownSec)
    local maxClaims = tonumber(opts.maxEventClaims)
    local maxTabs = tonumber(opts.maxTabSwitches)

    if r and type(r.getModulePolicy) == "function" then
        local mp = r.getModulePolicy("regular_events")
        if type(mp) == "table" then
            if mp.enabled == false then
                enabled = false
            end
            if cooldownSec == nil and tonumber(mp.cooldownSec) and tonumber(mp.cooldownSec) > 0 then
                cooldownSec = math.floor(tonumber(mp.cooldownSec))
            end
        end
    end
    if r and type(r.getModuleParam) == "function" then
        if emptyCooldownSec == nil then
            local pEmpty = tonumber(r.getModuleParam("regular_events", "emptyCooldownSec", nil))
            if pEmpty and pEmpty > 0 then
                emptyCooldownSec = math.floor(pEmpty)
            end
        end
        if maxEmptyCooldownSec == nil then
            local pMaxEmpty = tonumber(r.getModuleParam("regular_events", "maxEmptyCooldownSec", nil))
            if pMaxEmpty and pMaxEmpty > 0 then
                maxEmptyCooldownSec = math.floor(pMaxEmpty)
            end
        end
        if maxClaims == nil then
            local pClaims = tonumber(r.getModuleParam("regular_events", "maxClaimsPerVisit", nil))
            if pClaims and pClaims > 0 then
                maxClaims = math.floor(pClaims)
            end
        end
        if maxTabs == nil then
            local pTabs = tonumber(r.getModuleParam("regular_events", "maxTabSwitches", nil))
            if pTabs and pTabs > 0 then
                maxTabs = math.floor(pTabs)
            end
        end
    end

    cooldownSec = math.max(1800, (cooldownSec and cooldownSec > 0) and math.floor(cooldownSec) or 1800)
    emptyCooldownSec = math.max(3600, (emptyCooldownSec and emptyCooldownSec > 0) and math.floor(emptyCooldownSec) or 3600)
    maxEmptyCooldownSec = math.max(emptyCooldownSec, (maxEmptyCooldownSec and maxEmptyCooldownSec > 0) and math.floor(maxEmptyCooldownSec) or 7200)
    maxClaims = (maxClaims and maxClaims > 0) and math.floor(maxClaims) or 12
    maxTabs = (maxTabs and maxTabs > 0) and math.floor(maxTabs) or 4
    return enabled, cooldownSec, emptyCooldownSec, maxEmptyCooldownSec, maxClaims, maxTabs
end

-- Micro-Flow 5b: Regular Events Hub (`常规活动`) — strictly FREE green `领取` milestone claims ONLY!
-- Wave 56.77 (ISS-bac21c24 / hsqsl#87): Wired to `rt.shouldRun("regular_events")` / `rt.getModuleParam` /
-- `rt.markModuleCondition("regular_events", ...)`, enforcing 30m (1800s) check cooldown & >= 1h (3600s) persisted
-- empty / paid-tab backoff across slices. Strictly ZERO cash / diamond spending!
function M.registerEventsFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "daily_events"
    local nextState = opts.nextState
    local summary = opts.summary
    local onEmptyVisit = opts.onEmptyVisit
    local onClaimed = opts.onClaimed
    local shouldYieldForSliceBudget = opts.shouldYieldForSliceBudget
    local onSliceBudgetYield = opts.onSliceBudgetYield
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sClaim = prefix .. "_claim"
    local sExit = prefix .. "_exit"

    local st = {
        enterMisses = 0,
        waitTicks = 0,
        exitTicks = 0,
        exitLoops = 0,
        lastStatus = nil,
        lastDetail = nil,
        sliceBudgetYielded = false,
        claim = {
            claimed = 0,
            chestClaims = 0,
            tabSwitches = 0,
            swipedTabs = false,
            visitedTabXs = {},
            startedAt = nil,
        },
    }

    local function resetFlow()
        st.enterMisses = 0
        st.waitTicks = 0
        st.exitTicks = 0
        st.exitLoops = 0
        st.lastStatus = nil
        st.lastDetail = nil
        st.sliceBudgetYielded = false
        st.claim.claimed = 0
        st.claim.chestClaims = 0
        st.claim.tabSwitches = 0
        st.claim.swipedTabs = false
        st.claim.visitedTabXs = {}
        st.claim.startedAt = nil
    end

    local function markRegularEventsCond(r, outcome, cdSec)
        if type(r.markModuleCondition) == "function" then
            r.markModuleCondition("regular_events", outcome, { cooldownSec = cdSec })
        elseif type(cdSec) == "number" and cdSec > 0 then
            nav.persistSet(r, "cond_cd:regular_events", os.time() + math.floor(cdSec))
        end
    end

    local function finishFlow(r, reason, finishOpts)
        finishOpts = finishOpts or {}
        local yieldedForBudget = st.sliceBudgetYielded == true
        local claimedCount = (st.claim and st.claim.claimed) or 0
        local gated = (finishOpts.skipEmptyBackoff == true) or (yieldedForBudget and claimedCount == 0)
        local lastStatus = st.lastStatus
        local finalReason = (yieldedForBudget and "events_slice_budget_yield")
            or (lastStatus == "paid_hazard_skipped" and "paid_tab_policy_denied")
            or (lastStatus == "event_claim_empty" and st.lastDetail == "no_free_claims" and claimedCount == 0 and "no_claimable")
            or reason
            or "events_complete"
        local _, checkCd, emptyCd = M.readRegularEventsPolicy(r, opts)
        if yieldedForBudget and type(onSliceBudgetYield) == "function" then
            onSliceBudgetYield(r, finalReason, claimedCount)
        end
        if not gated then
            if claimedCount == 0 then
                local baseEmpty = math.max(3600, emptyCd)
                local escalatedSec = nil
                if type(onEmptyVisit) == "function" then
                    escalatedSec = select(1, onEmptyVisit(r, finalReason, baseEmpty))
                end
                local finalCd = math.max(3600, baseEmpty, tonumber(escalatedSec) or 0)
                if finalReason == "no_claimable" then
                    finalCd = math.max(7200, finalCd)
                end
                markRegularEventsCond(r, "empty_backoff", finalCd)
                local targetUntil = os.time() + finalCd
                local prevUntil = tonumber(nav.persistGet(r, "event_hub_paid_or_empty_until_ts")) or 0
                if targetUntil > prevUntil then
                    nav.persistSet(r, "event_hub_paid_or_empty_until_ts", targetUntil)
                end
            else
                local doneCd = math.max(1800, checkCd)
                markRegularEventsCond(r, "completed", doneCd)
                nav.persistDelete(r, "event_hub_paid_or_empty_until_ts")
                if type(onClaimed) == "function" then
                    onClaimed(r, claimedCount, doneCd)
                end
            end
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then
            return nextState
        end
        r.succeed(finalReason)
    end

    rt.state(sEnter, function(r)
        if sharedEventClaim.isEventHubScreen(r, anchors) then
            st.enterMisses = 0
            st.waitTicks = 0
            st.claim.startedAt = os.time()
            return sClaim
        end

        if nav.isInCity(r, anchors) then
            local okRun, skipReason = true, nil
            if type(r.shouldRun) == "function" then
                okRun, skipReason = r.shouldRun("regular_events", {
                    anyAnchors = { "signal_hud_events_regular_red", "signal_hud_events_regular_red_16x9" },
                })
            else
                local polEnabled = select(1, M.readRegularEventsPolicy(r, opts))
                if not polEnabled then
                    okRun, skipReason = false, "disabled_by_policy"
                elseif not select(1, sharedEventClaim.hasEventHudEntry(r, anchors)) then
                    okRun, skipReason = false, "anchor_condition_unmet"
                end
            end
            if not okRun then
                return finishFlow(r, "events_gated_" .. tostring(skipReason or "skipped"), { skipEmptyBackoff = true })
            end
            local paidEmptyUntil = tonumber(nav.persistGet(r, "event_hub_paid_or_empty_until_ts"))
            if type(paidEmptyUntil) == "number" and os.time() < paidEmptyUntil then
                r.trace("module_condition_skipped", {
                    module = "regular_events",
                    reason = "event_hub_backoff_active",
                    remainingSec = math.max(1, math.floor(paidEmptyUntil - os.time())),
                    gated = true,
                })
                return finishFlow(r, "events_gated_backoff_active", { skipEmptyBackoff = true })
            end
        end

        local hasEntry, entryAnchor = sharedEventClaim.hasEventHudEntry(r, anchors)
        if hasEntry and entryAnchor
            and r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 750 }) then
            st.enterMisses = 0
            st.waitTicks = 0
            st.claim.startedAt = os.time()
            r.trace("feature_unlocked", { feature = "regular_events", anchor = entryAnchor })
            return sClaim
        end

        st.enterMisses = st.enterMisses + 1
        if nav.isInCity(r, anchors) and st.enterMisses >= 2 then
            recordSkip(r, summary, "events", "no_red_dot_or_absent")
            return finishFlow(r, "events_skipped", { skipEmptyBackoff = true })
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end

        if st.enterMisses >= 4 then
            recordSkip(r, summary, "events", "entry_timeout")
            return finishFlow(r, "events_skipped", { skipEmptyBackoff = true })
        end
    end)

    rt.state(sClaim, function(r)
        if sharedEventClaim.isEventHubScreen(r, anchors)
            or select(1, sharedEventClaim.isPaidPassHazardPresent(r, anchors))
            or (anchors.prompt_tap_to_exit and r.exists("prompt_tap_to_exit", { quiet = true }))
            or (anchors.banner_chapter_reward and r.exists("banner_chapter_reward", { quiet = true })) then
            st.waitTicks = 0
            if type(shouldYieldForSliceBudget) == "function" and shouldYieldForSliceBudget(r) then
                st.sliceBudgetYielded = true
                r.trace("events_slice_budget_yield", {
                    claimed = st.claim.claimed,
                    tabSwitches = st.claim.tabSwitches,
                })
                nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "events_slice_budget_yield" })
                st.exitTicks = 0
                return sExit
            end
            local _, _, emptyCd, _, maxEventClaims, maxTabSwitches = M.readRegularEventsPolicy(r, opts)
            local status, detail = sharedEventClaim.stepClaim(r, anchors, st.claim, {
                tracker = tracker,
                summary = summary,
                commit = true,
                delayMs = delay,
                maxClaims = maxEventClaims,
                maxTabSwitches = maxTabSwitches,
                maxDurationSec = tonumber(opts.maxDurationSec) or 45,
                emptyBackoffSec = emptyCd,
                labelPrefix = "daily_events",
            })

            if status == "claimed" then
                r.trace("daily_event_claimed", { count = st.claim.claimed, anchor = detail })
                return
            elseif status == "tab_switched" then
                r.trace("daily_event_switch_tab", { tabSwitch = st.claim.tabSwitches, anchor = detail })
                return
            elseif status == "tab_swiped" then
                r.trace("daily_event_swipe_tabs", {})
                return
            elseif status == "dismissed_banner" then
                return
            end

            -- `dry_commit` | `paid_hazard_skipped` | `event_claim_done` | `event_claim_empty`
            st.lastStatus = status
            st.lastDetail = detail
            local donePayload = {
                claimed = st.claim.claimed,
                tabSwitches = st.claim.tabSwitches,
                status = status,
                detail = detail,
            }
            if status == "paid_hazard_skipped" and st.claim.claimed == 0 then
                donePayload.reason = "paid_tab_policy_denied"
            elseif status == "event_claim_empty" and detail == "no_free_claims" and st.claim.claimed == 0 then
                -- Wave 56.86 (Ops Wave 51 / mumu2_165235_a626): Genuinely completed full hub scan with 0 free claims
                -- -> canonical `no_claimable` standby reason (strictly NOT `duration_cap` or `waitTicks` timeout!).
                donePayload.reason = "no_claimable"
            end
            r.trace("daily_events_done", donePayload)
            nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "daily_events_done" })
            st.exitTicks = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        r.heartbeat("daily_events_wait")
        if st.waitTicks >= 4 then
            st.exitTicks = 0
            return sExit
        end
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            return finishFlow(r, "events_complete")
        end

        st.exitLoops = st.exitLoops + 1
        if st.exitLoops >= 10 then
            return finishFlow(r, "events_exit_cap")
        end
        if st.exitLoops == 8 then
            r.key("back", { afterMs = delay + 450 })
            return
        end

        local reachedCity = sharedEventClaim.exitEventHub(r, anchors, nav, tracker, { delayMs = delay })
        if reachedCity then
            return finishFlow(r, "events_complete")
        end

        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 6 then
            return finishFlow(r, "events_complete")
        end
    end)

    return sEnter
end

-- Micro-Flow 5c: Seasonal Harvest Feast Hub (`丰收与欢宴`) — strictly FREE `丰饶盛宴菜单` `全部使用` bags,
-- strictly FREE left-column `美食大集结` pass milestones (`harvest_feast_pass_free_glow`, x=272..528 ONLY),
-- and strictly FREE green `领取` commissions inside `喀莎的许愿屋 -> 委托` (`btn_hf_commission_claim_green`).
-- NEVER touches middle/right paid locked columns, paid bundles, or ticket-purchase `+` buttons!
function M.registerHarvestFeastFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "daily_harvest_feast"
    local nextState = opts.nextState
    local summary = opts.summary
    local maxClaims = tonumber(opts.maxClaims) or 16
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sClaim = prefix .. "_claim"
    local sExit = prefix .. "_exit"

    local st = {
        enterMisses = 0,
        waitTicks = 0,
        exitTicks = 0,
        exitLoops = 0,
        usedAll = false,
        checkedMenu = false,
        checkedPass = false,
        checkedWishTab = false,
        checkedCommissions = false,
        returnedWishSubtab = false,
        claimed = 0,
    }

    local function resetFlow()
        st.enterMisses = 0
        st.waitTicks = 0
        st.exitTicks = 0
        st.exitLoops = 0
        st.usedAll = false
        st.checkedMenu = false
        st.checkedPass = false
        st.checkedWishTab = false
        st.checkedCommissions = false
        st.returnedWishSubtab = false
        st.claimed = 0
    end

    local function finishFlow(r, reason)
        resetFlow()
        tracker.resetStreak()
        if nextState then
            return nextState
        end
        r.succeed(reason or "harvest_feast_complete")
    end

    rt.state(sEnter, function(r)
        if anchors.harvest_feast_screen_header and r.exists("harvest_feast_screen_header", { quiet = true }) then
            st.enterMisses = 0
            st.waitTicks = 0
            return sClaim
        end

        if anchors.signal_hud_harvest_feast_red
            and r.tapAnchor("signal_hud_harvest_feast_red", { quiet = true, afterMs = delay + 800 }) then
            st.enterMisses = 0
            st.waitTicks = 0
            r.trace("feature_unlocked", { feature = "harvest_feast" })
            return sClaim
        end

        st.enterMisses = st.enterMisses + 1
        if nav.isInCity(r, anchors) and st.enterMisses >= 2 then
            recordSkip(r, summary, "harvest_feast", "no_red_dot_or_absent")
            return finishFlow(r, "harvest_feast_skipped")
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end

        if st.enterMisses >= 4 then
            recordSkip(r, summary, "harvest_feast", "entry_timeout")
            return finishFlow(r, "harvest_feast_skipped")
        end
    end)

    rt.state(sClaim, function(r)
        if anchors.harvest_feast_screen_header and r.exists("harvest_feast_screen_header", { quiet = true }) then
            st.waitTicks = 0
            -- 1. Use all FREE ingredient bags (`全部使用`) on `丰饶盛宴菜单`
            if not st.usedAll and anchors.btn_harvest_feast_use_all
                and r.tapAnchor("btn_harvest_feast_use_all", { quiet = true, afterMs = delay + 950 }) then
                r.resetStagnation()
                st.usedAll = true
                st.checkedMenu = true
                st.checkedPass = false
                tracker.speedupsExhausted = false
                tracker.newSpeedupsHarvested = true
                if summary then
                    summary.harvestFeastClaimed = (summary.harvestFeastClaimed or 0) + 1
                end
                r.trace("daily_harvest_feast_use_all", {})
                return
            end

            -- 2. Claim STRICTLY FREE left-column glowing rewards (`美食大集结` pass, x=272..528 ONLY!)
            if st.claimed < maxClaims and anchors.harvest_feast_pass_free_glow
                and r.tapAnchor("harvest_feast_pass_free_glow", { quiet = true, afterMs = delay + 750 }) then
                r.resetStagnation()
                st.claimed = st.claimed + 1
                tracker.speedupsExhausted = false
                tracker.newSpeedupsHarvested = true
                if summary then
                    summary.harvestFeastClaimed = (summary.harvestFeastClaimed or 0) + 1
                end
                r.trace("daily_harvest_feast_free_claim", { count = st.claimed })
                return
            end

            -- 2b. Claim 10-wish milestone chest (`+3,000` FREE Diamonds) inside `喀莎的许愿屋` ONLY when unclaimed & full!
            if st.claimed < maxClaims and anchors.hf_wish_milestone_10_ready
                and r.tapAnchor("hf_wish_milestone_10_ready", { quiet = true, afterMs = delay + 900 }) then
                r.resetStagnation()
                st.claimed = st.claimed + 1
                st.checkedWishTab = true
                tracker.speedupsExhausted = false
                tracker.newSpeedupsHarvested = true
                if summary then
                    summary.harvestFeastClaimed = (summary.harvestFeastClaimed or 0) + 1
                end
                r.trace("daily_harvest_feast_wish_milestone_10", { count = st.claimed })
                return
            end

            -- 2c. Spend strictly OWNED FREE Wish Tickets (`btn_hf_wish_ticket_x1`, locked to blue ticket + WHITE `x1`, sim=92).
            -- NEVER matches red `x1`/`x10` (0 tickets) or any diamond purchase!
            if st.claimed < maxClaims and anchors.btn_hf_wish_ticket_x1
                and r.tapAnchor("btn_hf_wish_ticket_x1", { quiet = true, afterMs = delay + 1400 }) then
                r.resetStagnation()
                st.claimed = st.claimed + 1
                st.checkedWishTab = true
                tracker.speedupsExhausted = false
                tracker.newSpeedupsHarvested = true
                if summary then
                    summary.harvestFeastClaimed = (summary.harvestFeastClaimed or 0) + 1
                end
                r.trace("daily_harvest_feast_wish_free_ticket", { count = st.claimed })
                return
            end

            -- 3. Claim strictly FREE green `领取` buttons on `喀莎的许愿屋 -> 委托` (or `丰穰领主`)
            if st.claimed < maxClaims and anchors.btn_hf_commission_claim_green
                and r.tapAnchor("btn_hf_commission_claim_green", { quiet = true, afterMs = delay + 750 }) then
                r.resetStagnation()
                st.claimed = st.claimed + 1
                st.checkedWishTab = true
                st.checkedCommissions = true
                tracker.speedupsExhausted = false
                tracker.newSpeedupsHarvested = true
                if summary then
                    summary.harvestFeastClaimed = (summary.harvestFeastClaimed or 0) + 1
                end
                r.trace("daily_harvest_feast_commission_claim", { count = st.claimed })
                return
            end

            -- 4. Inside `喀莎的许愿屋`, open `委托` sub-tab once when red dot is showing
            if not st.checkedCommissions and anchors.hf_subtab_commissions_red
                and r.tapAnchor("hf_subtab_commissions_red", { quiet = true, afterMs = delay + 650 }) then
                st.checkedWishTab = true
                st.checkedCommissions = true
                r.trace("daily_harvest_feast_open_commissions", {})
                return
            end

            -- 4b. After claiming commissions, return to `喀莎的许愿屋` sub-tab once if red dot is showing (to spend tickets!)
            if st.checkedCommissions and not st.returnedWishSubtab and anchors.hf_subtab_wish_red
                and r.tapAnchor("hf_subtab_wish_red", { quiet = true, afterMs = delay + 650 }) then
                st.returnedWishSubtab = true
                r.trace("daily_harvest_feast_return_wish_subtab", {})
                return
            end

            -- 5. Switch to `丰饶盛宴菜单` once if inactive (to check `全部使用`)
            if not st.checkedMenu and anchors.harvest_feast_tab_menu_inactive
                and r.tapAnchor("harvest_feast_tab_menu_inactive", { quiet = true, afterMs = delay + 650 }) then
                st.checkedMenu = true
                r.trace("daily_harvest_feast_open_menu", {})
                return
            end

            -- 6. Switch to `美食大集结` pass tab if red dot is showing (to claim FREE speedups & chests!)
            if not st.checkedPass and anchors.harvest_feast_tab_pass_red
                and r.tapAnchor("harvest_feast_tab_pass_red", { quiet = true, afterMs = delay + 650 }) then
                st.checkedPass = true
                r.trace("daily_harvest_feast_open_pass", {})
                return
            end

            -- 7. Switch to `喀莎的许愿屋` top tab once if inactive with red dot (to reach `委托` claims!)
            if not st.checkedWishTab and anchors.hf_tab_wish_house_red
                and r.tapAnchor("hf_tab_wish_house_red", { quiet = true, afterMs = delay + 650 }) then
                st.checkedWishTab = true
                r.trace("daily_harvest_feast_open_wish_tab", {})
                return
            end

            if anchors.btn_harvest_feast_back
                and r.tapAnchor("btn_harvest_feast_back", { quiet = true, afterMs = delay + 550 }) then
                r.trace("daily_harvest_feast_done", { claimed = st.claimed, usedAll = st.usedAll })
                st.exitTicks = 0
                return sExit
            end
        end

        if nav.isInCity(r, anchors) then
            return finishFlow(r, "harvest_feast_complete")
        end

        st.waitTicks = st.waitTicks + 1
        r.heartbeat("daily_harvest_feast_wait")
        if st.waitTicks >= 4 then
            st.exitTicks = 0
            return sExit
        end
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            return finishFlow(r, "harvest_feast_complete")
        end

        st.exitLoops = st.exitLoops + 1
        if st.exitLoops >= 10 then
            return finishFlow(r, "harvest_feast_exit_cap")
        end
        if st.exitLoops == 8 then
            r.key("back", { afterMs = delay + 450 })
            return
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end

        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 6 then
            return finishFlow(r, "harvest_feast_complete")
        end
    end)

    return sEnter
end

-- Micro-Flow 5d: Alliance Red Packet (`🧧` City HUD -> Alliance Chat -> `熔炉升级红包` -> `开启` -> Close).
-- Claims FREE alliance member Diamonds with zero diamond/cash spending.
function M.registerRedPacketFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "daily_red_packet"
    local nextState = opts.nextState
    local summary = opts.summary
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sClaim = prefix .. "_claim"
    local sExit = prefix .. "_exit"

    local onEmptyVisit = opts.onEmptyVisit

    local st = {
        enterMisses = 0,
        waitTicks = 0,
        chatOpenTicks = 0,
        exitTicks = 0,
        exitLoops = 0,
        openedCard = false,
        claimed = false,
        chatOpened = false,
    }

    local function resetFlow()
        st.enterMisses = 0
        st.waitTicks = 0
        st.chatOpenTicks = 0
        st.exitTicks = 0
        st.exitLoops = 0
        st.openedCard = false
        st.claimed = false
        st.chatOpened = false
    end

    local function finishFlow(r, reason)
        local wasClaimed = st.claimed
        local wasChatOpened = st.chatOpened
        local finalReason = wasClaimed and "red_packet_claimed"
            or (wasChatOpened and "red_packet_standby")
            or reason
            or "red_packet_complete"
        r.trace("red_packet_done", {
            reason = finalReason,
            claimed = wasClaimed,
            chatOpened = wasChatOpened,
        })
        if not wasClaimed and type(onEmptyVisit) == "function" then
            onEmptyVisit(r, finalReason)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then
            return nextState
        end
        r.succeed(finalReason)
    end

    rt.state(sEnter, function(r)
        if (anchors.btn_red_packet_open_orange and r.exists("btn_red_packet_open_orange", { quiet = true }))
            or (anchors.chat_red_packet_card and r.exists("chat_red_packet_card", { quiet = true }))
            or (anchors.modal_red_packet_close_x and r.exists("modal_red_packet_close_x", { quiet = true }))
            or (anchors.btn_chat_close_x and r.exists("btn_chat_close_x", { quiet = true })) then
            st.enterMisses = 0
            st.waitTicks = 0
            st.chatOpenTicks = 0
            return sClaim
        end

        if anchors.signal_hud_red_packet
            and r.tapAnchor("signal_hud_red_packet", { quiet = true, afterMs = delay + 950 }) then
            st.enterMisses = 0
            st.waitTicks = 0
            st.chatOpenTicks = 0
            r.trace("daily_red_packet_open_chat", {})
            return sClaim
        end

        st.enterMisses = st.enterMisses + 1
        if st.enterMisses >= 2 then
            recordSkip(r, summary, "red_packet", "absent")
            return finishFlow(r, "red_packet_absent")
        end
        r.sleep(350)
    end)

    rt.state(sClaim, function(r)
        if not st.claimed and anchors.btn_red_packet_open_orange
            and r.tapAnchor("btn_red_packet_open_orange", { quiet = true, afterMs = delay + 950 }) then
            r.resetStagnation()
            st.claimed = true
            st.chatOpened = true
            st.waitTicks = 0
            if summary then
                summary.redPacketsClaimed = (summary.redPacketsClaimed or 0) + 1
            end
            r.trace("daily_red_packet_claimed", { count = summary and summary.redPacketsClaimed or 1 })
            return
        end

        if st.claimed and anchors.modal_red_packet_close_x
            and nav.dismissModalCloseX(r, tracker, anchors, "modal_red_packet_close_x", { reason = "close_red_packet_modal", afterMs = delay + 900 }) then
            st.exitTicks = 0
            return sExit
        end

        if not st.openedCard and anchors.chat_red_packet_card
            and r.tapAnchor("chat_red_packet_card", { quiet = true, afterMs = delay + 750 }) then
            r.resetStagnation()
            st.openedCard = true
            st.chatOpened = true
            st.waitTicks = 0
            r.trace("daily_red_packet_tap_card", {})
            return
        end

        if anchors.modal_red_packet_close_x
            and nav.dismissModalCloseX(r, tracker, anchors, "modal_red_packet_close_x", { reason = "close_red_packet_modal", afterMs = delay + 900 }) then
            st.chatOpened = true
            st.exitTicks = 0
            return sExit
        end

        -- Wave 56.80 (ISS-ef6f80b0 / ISS-2a6c1aa0): Once Chat finishes sliding open (`btn_chat_close_x`),
        -- wait up to 3 ticks for any red-packet card to settle before closing Chat cleanly inside `sExit`;
        -- while Chat is still sliding open, wait up to 10 ticks (~4.5s) with `r.sleep(350)`!
        if anchors.btn_chat_close_x and r.exists("btn_chat_close_x", { quiet = true }) then
            st.chatOpened = true
            st.chatOpenTicks = st.chatOpenTicks + 1
            if st.chatOpenTicks >= 3 then
                st.exitTicks = 0
                return sExit
            end
            r.heartbeat("daily_red_packet_chat_scan")
            r.sleep(350)
            return
        end

        st.waitTicks = st.waitTicks + 1
        r.heartbeat("daily_red_packet_wait")
        if st.waitTicks >= 10 then
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not (anchors.btn_chat_close_x and r.exists("btn_chat_close_x", { quiet = true })) then
            return finishFlow(r, "red_packet_complete")
        end

        st.exitLoops = st.exitLoops + 1
        if st.exitLoops >= 10 then
            return finishFlow(r, "red_packet_exit_cap")
        end
        if st.exitLoops == 8 then
            r.key("back", { afterMs = delay + 450 })
            return
        end

        if anchors.modal_red_packet_close_x
            and nav.dismissModalCloseX(r, tracker, anchors, "modal_red_packet_close_x", { reason = "close_red_packet_modal", afterMs = delay + 900 }) then
            st.exitTicks = 0
            return
        end

        if anchors.btn_chat_close_x
            and r.tapAnchor("btn_chat_close_x", { quiet = true, afterMs = delay + 750 }) then
            st.chatOpened = true
            st.exitTicks = 0
            r.resetStagnation()
            r.trace("recovery", { reason = "red_packet_exit_chat_close_x" })
            return
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end

        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 6 then
            return finishFlow(r, "red_packet_exit_timeout")
        end
        r.sleep(350)
    end)

    return sEnter
end

-- Full Daily Routine chain (100% backward-compatible with whiteout-daily entry.lua):
--   Mail -> Exploration (chestOnly) -> Hero (recruitOnly) -> 7-Day Check-in -> VIP -> Alliance
--   -> Events -> Harvest Feast -> Alliance Red Packet -> Lighthouse Intel -> Missions -> Done.
function M.register(rt, tracker, anchors, opts)
    opts = opts or {}
    local maxFreeRecruits = tonumber(opts.maxFreeRecruits) or 2
    local maxMissionClaims = tonumber(opts.maxMissionClaims) or 10

    local summary = {
        mailClaimed = false,
        exploreChestClaimed = false,
        heroFreeRecruited = 0,
        checkinClaimed = false,
        vipClaimed = false,
        allianceStatus = "skipped",
        allianceChestsClaimed = 0,
        allianceShopBought = 0,
        allianceTechDonated = 0,
        eventsClaimed = 0,
        harvestFeastClaimed = 0,
        redPacketsClaimed = 0,
        intelClaimed = 0,
        intelDispatched = 0,
        missionsClaimed = 0,
        skippedFeatures = {},
    }

    local doneTicks = 0
    rt.state("daily_done", function(r)
        if nav.isInCity(r, anchors) or doneTicks >= 3 then
            r.trace("daily_summary", {
                mailClaimed = summary.mailClaimed,
                exploreChestClaimed = summary.exploreChestClaimed,
                heroFreeRecruited = summary.heroFreeRecruited,
                checkinClaimed = summary.checkinClaimed,
                vipClaimed = summary.vipClaimed,
                allianceStatus = summary.allianceStatus,
                allianceChestsClaimed = summary.allianceChestsClaimed,
                allianceShopBought = summary.allianceShopBought,
                allianceTechDonated = summary.allianceTechDonated,
                eventsClaimed = summary.eventsClaimed,
                harvestFeastClaimed = summary.harvestFeastClaimed,
                redPacketsClaimed = summary.redPacketsClaimed,
                intelClaimed = summary.intelClaimed,
                intelDispatched = summary.intelDispatched,
                missionsClaimed = summary.missionsClaimed,
                skippedFeatures = summary.skippedFeatures,
            })
            r.succeed("daily_complete")
        end

        doneTicks = doneTicks + 1
        nav.tryBackOrClose(r, tracker, { anchors = anchors })
    end)

    local sMissionsEnter = M.registerMissionsFlow(rt, tracker, anchors, {
        prefix = "daily_missions",
        maxMissionClaims = maxMissionClaims,
        summary = summary,
        nextState = "daily_done",
    })

    local sIntelEnter = modIntel.registerFlow(rt, tracker, anchors, {
        prefix = "daily_intel",
        maxTasks = tonumber(opts.maxIntelTasks) or 6,
        summary = summary,
        nextState = sMissionsEnter,
    })

    local afterRedPacket = opts.skipIntel and sMissionsEnter or sIntelEnter
    local sRedPacketEnter = M.registerRedPacketFlow(rt, tracker, anchors, {
        prefix = "daily_red_packet",
        summary = summary,
        nextState = afterRedPacket,
    })

    local sHarvestFeastEnter = M.registerHarvestFeastFlow(rt, tracker, anchors, {
        prefix = "daily_harvest_feast",
        summary = summary,
        nextState = sRedPacketEnter,
    })

    local sEventsEnter = M.registerEventsFlow(rt, tracker, anchors, {
        prefix = "daily_events",
        summary = summary,
        nextState = sHarvestFeastEnter,
    })

    local sAllianceEnter = M.registerAllianceFlow(rt, tracker, anchors, {
        prefix = "daily_alliance",
        allianceHelpAnchor = opts.allianceHelpAnchor,
        summary = summary,
        nextState = sEventsEnter,
    })

    local sVipEnter = M.registerVipFlow(rt, tracker, anchors, {
        prefix = "daily_vip",
        summary = summary,
        nextState = sAllianceEnter,
    })

    local sCheckinEnter = M.registerCheckinFlow(rt, tracker, anchors, {
        prefix = "daily_checkin",
        summary = summary,
        nextState = opts.skipVip and sAllianceEnter or sVipEnter,
    })

    local sHeroEnter = modHero.registerFlow(rt, tracker, anchors, {
        prefix = "daily_hero",
        recruitOnly = true,
        maxFreeRecruits = maxFreeRecruits,
        summary = summary,
        nextState = sCheckinEnter,
    })

    local sExpEnter = modExplore.registerFlow(rt, tracker, anchors, {
        prefix = "daily_exp",
        chestOnly = true,
        summary = summary,
        nextState = sHeroEnter,
    })

    local sMailEnter = M.registerMailFlow(rt, tracker, anchors, {
        prefix = "daily_mail",
        summary = summary,
        nextState = sExpEnter,
    })

    return sMailEnter
end

return M