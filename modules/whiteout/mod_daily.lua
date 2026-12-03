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

    local function finishFlow(r, reason)
        local wasEmpty = (not st.anyClaimed and reason ~= "mail_skipped")
        resetFlow()
        tracker.resetStreak()
        if wasEmpty and type(onEmptyVisit) == "function" then
            onEmptyVisit(r, reason or "mail_empty")
        end
        if nextState then
            return nextState
        end
        r.succeed(reason or "mail_complete")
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
        local onMail = nav.isMailScreen(r, anchors)
            or (inMailSubscreen and (r.exists("btn_mail_claim_all", { quiet = true })
                or r.exists("mail_empty_text", { quiet = true })
                or (anchors.mail_tab_inactive_red_dot and r.exists("mail_tab_inactive_red_dot", { quiet = true }))))
        if onMail then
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

            -- Wave 56: Sweep remaining unread Mail tabs (`战争`/`联盟`/`系统`/`报告`) via `mail_tab_inactive_red_dot` (max 4 tabs)!
            if st.tabSwitches < 4 and anchors.mail_tab_inactive_red_dot then
                local px, py, m = r.find("mail_tab_inactive_red_dot", { quiet = true })
                if px and not hasVisitedMailTab(px) then
                    st.visitedTabXs[#st.visitedTabXs + 1] = px
                    st.tabSwitches = st.tabSwitches + 1
                    st.claimTapped = false
                    st.waitTicks = 0
                    r.resetStagnation()
                    tracker.tapMatch(r, anchors, "mail_tab_inactive_red_dot", px, py, m, delay + 600)
                    r.trace("daily_mail_switch_tab", { tabSwitch = st.tabSwitches, x = px })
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
        r.heartbeat("daily_mail_wait")
        if st.waitTicks >= 6 then
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            return finishFlow(r, "mail_complete")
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

-- Micro-Flow 2: 7-Day Check-in free reward
function M.registerCheckinFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "daily_checkin"
    local nextState = opts.nextState
    local summary = opts.summary
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sClaim = prefix .. "_claim"
    local sExit = prefix .. "_exit"

    local st = {
        enterMisses = 0,
        claimTapped = false,
        waitTicks = 0,
        exitTicks = 0,
        exitLoops = 0,
    }

    local function resetFlow()
        st.enterMisses = 0
        st.claimTapped = false
        st.waitTicks = 0
        st.exitTicks = 0
        st.exitLoops = 0
    end

    local function finishFlow(r, reason)
        resetFlow()
        tracker.resetStreak()
        if nextState then
            return nextState
        end
        r.succeed(reason or "checkin_complete")
    end

    rt.state(sEnter, function(r)
        if r.exists("checkin_7day_banner", { quiet = true })
            or r.exists("btn_7day_claim_green", { quiet = true })
            or (anchors.login_gifts_free_header and r.exists("login_gifts_free_header", { quiet = true })) then
            st.enterMisses = 0
            st.waitTicks = 0
            return sClaim
        end

        if (anchors.hud_btn_7day_checkin and r.tapAnchor("hud_btn_7day_checkin", { quiet = true, afterMs = delay + 600 }))
            or (anchors.signal_hud_7day_calendar_red and r.tapAnchor("signal_hud_7day_calendar_red", { quiet = true, afterMs = delay + 650 })) then
            st.enterMisses = 0
            st.waitTicks = 0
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
            if not st.claimTapped
                and ((anchors.btn_login_gift_free_glow
                        and r.tapAnchor("btn_login_gift_free_glow", { quiet = true, afterMs = delay + 750 }))
                    or (anchors.btn_login_gift_day1_free
                        and r.tapAnchor("btn_login_gift_day1_free", { quiet = true, afterMs = delay + 750 }))) then
                st.claimTapped = true
                st.waitTicks = 0
                tracker.speedupsExhausted = false
                tracker.newSpeedupsHarvested = true
                if summary then
                    summary.checkinClaimed = true
                end
                r.trace("daily_checkin_claimed", { mode = "login_gifts_free" })
                return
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
            return finishFlow(r, "checkin_complete")
        end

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
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sClaim = prefix .. "_claim"
    local sExit = prefix .. "_exit"

    local st = {
        enterMisses = 0,
        claimTapped = false,
        chestClaimed = false,
        waitTicks = 0,
        exitTicks = 0,
        exitLoops = 0,
    }

    local function resetFlow()
        st.enterMisses = 0
        st.claimTapped = false
        st.chestClaimed = false
        st.waitTicks = 0
        st.exitTicks = 0
        st.exitLoops = 0
    end

    local function finishFlow(r, reason)
        if not st.claimTapped and type(onEmptyVisit) == "function" then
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

        if anchors.hud_btn_vip and r.tapAnchor("hud_btn_vip", { quiet = true, afterMs = delay + 600 }) then
            st.enterMisses = 0
            st.waitTicks = 0
            r.trace("feature_unlocked", { feature = "vip" })
            return sClaim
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

        if nav.isVipScreen(r, anchors) then
            if not st.claimTapped
                and anchors.btn_vip_daily_points_red
                and r.tapAnchor("btn_vip_daily_points_red", { quiet = true, afterMs = delay + 700 }) then
                st.claimTapped = true
                st.waitTicks = 0
                if summary then
                    summary.vipClaimed = true
                end
                r.trace("daily_vip_claimed", {})
                return
            end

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
function M.registerAllianceFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "daily_alliance"
    local nextState = opts.nextState
    local summary = opts.summary
    local onEmptyVisit = opts.onEmptyVisit
    local autoJoinOpen = opts.autoJoinOpen == true
    local maxTechDonations = tonumber(opts.maxTechDonations) or 25
    local maxChestClaims = tonumber(opts.maxChestClaims) or 10
    local maxShopBuys = tonumber(opts.maxShopBuys) or 6
    local delay = tracker.actionDelayMs

    local SHOP_SPEEDUP_ITEMS = {
        "alliance_shop_item_5m_build",
        "alliance_shop_item_1h_build",
        "alliance_shop_item_1h_research",
    }

    local sEnter = prefix .. "_enter"
    local sAction = prefix .. "_action"
    local sExit = prefix .. "_exit"

    local st = {
        enterMisses = 0,
        waitTicks = 0,
        exitTicks = 0,
        exitLoops = 0,
        welcomeJoinTapped = false,
        joinTapped = false,
        chestOpened = false,
        chestGiftsChecked = false,
        chestLootChecked = false,
        chestClaims = 0,
        shopOpened = false,
        shopDone = false,
        shopWeeklyChecked = false,
        shopItemIdx = 1,
        shopConfirmTries = 0,
        shopBought = 0,
        techOpened = false,
        techNodeTapped = false,
        techDonated = 0,
        helpOpened = false,
        helpTapped = false,
    }

    local function resetFlow()
        st.enterMisses = 0
        st.waitTicks = 0
        st.exitTicks = 0
        st.exitLoops = 0
        st.welcomeJoinTapped = false
        st.joinTapped = false
        st.chestOpened = false
        st.chestGiftsChecked = false
        st.chestLootChecked = false
        st.chestClaims = 0
        st.shopOpened = false
        st.shopDone = false
        st.shopWeeklyChecked = false
        st.shopItemIdx = 1
        st.shopConfirmTries = 0
        st.shopBought = 0
        st.techOpened = false
        st.techNodeTapped = false
        st.techDonated = 0
        st.helpOpened = false
        st.helpTapped = false
    end

    local function finishFlow(r, reason)
        local wasEmpty = (not st.joinTapped and st.chestClaims == 0 and st.shopBought == 0
            and st.techDonated == 0 and not st.helpTapped)
        if wasEmpty and type(onEmptyVisit) == "function" then
            onEmptyVisit(r, reason or "alliance_complete")
        end
        resetFlow()
        tracker.inAllianceFlow = false
        tracker.resetStreak()
        if nextState then
            return nextState
        end
        r.succeed(reason or "alliance_complete")
    end

    rt.state(sEnter, function(r)
        tracker.inAllianceFlow = true
        if (anchors.alliance_join_screen_marker and r.exists("alliance_join_screen_marker", { quiet = true }))
            or (anchors.modal_alliance_welcome_banner and r.exists("modal_alliance_welcome_banner", { quiet = true }))
            or (anchors.btn_alliance_help_tile and r.exists("btn_alliance_help_tile", { quiet = true }))
            or (anchors.btn_alliance_chest_tile and r.exists("btn_alliance_chest_tile", { quiet = true }))
            or (anchors.btn_alliance_tech_tile and r.exists("btn_alliance_tech_tile", { quiet = true }))
            or (anchors.btn_alliance_shop_tile and r.exists("btn_alliance_shop_tile", { quiet = true }))
            or nav.isAllianceHelpScreen(r, anchors)
            or nav.isAllianceChestScreen(r, anchors)
            or nav.isAllianceShopScreen(r, anchors)
            or (anchors.alliance_shop_confirm_header and r.exists("alliance_shop_confirm_header", { quiet = true }))
            or nav.isAllianceTechScreen(r, anchors)
            or (anchors.btn_alliance_tech_donate_blue and r.exists("btn_alliance_tech_donate_blue", { quiet = true })) then
            st.enterMisses = 0
            st.waitTicks = 0
            return sAction
        end

        if anchors.hud_btn_alliance and r.tapAnchor("hud_btn_alliance", { quiet = true, afterMs = delay + 600 }) then
            st.enterMisses = 0
            st.waitTicks = 0
            r.trace("feature_unlocked", { feature = "alliance" })
            return sAction
        end

        st.enterMisses = st.enterMisses + 1
        if nav.isInCity(r, anchors) then
            if summary then
                summary.allianceStatus = "locked"
            end
            recordSkip(r, summary, "alliance", "locked_or_absent")
            return finishFlow(r, "alliance_skipped")
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end

        if st.enterMisses >= 4 then
            if summary then
                summary.allianceStatus = "locked"
            end
            recordSkip(r, summary, "alliance", "entry_timeout")
            return finishFlow(r, "alliance_skipped")
        end
    end)

    rt.state(sAction, function(r)
        tracker.inAllianceFlow = true
        -- 1. Inside Alliance Tech Donation Modal: tap RIGHT BLUE resource donation ONLY (NEVER left yellow diamond button!)
        if anchors.btn_alliance_tech_donate_blue and r.exists("btn_alliance_tech_donate_blue", { quiet = true }) then
            st.techOpened = true
            st.techNodeTapped = true
            st.waitTicks = 0
            if st.techDonated < maxTechDonations and not tracker.needResourceRefill then
                if r.tapAnchor("btn_alliance_tech_donate_blue", { quiet = true, afterMs = math.min(delay, 380) }) then
                    r.resetStagnation()
                    st.techDonated = st.techDonated + 1
                    if summary then
                        summary.allianceTechDonated = (summary.allianceTechDonated or 0) + 1
                    end
                    r.trace("daily_alliance_tech_donated", { count = st.techDonated })
                    return
                end
            end
            if anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 350 }) then
                r.trace("daily_alliance_tech_modal_close", { donated = st.techDonated })
                return
            end
        end

        -- 2. Inside `联盟宝箱` (Alliance Chests): claim FREE green `一键领取` / `领取` across BOTH `战利品宝箱` & `盟友赠礼` tabs!
        --    STRICTLY NEVER taps blue `前往` buttons!
        if nav.isAllianceChestScreen(r, anchors) then
            st.chestOpened = true
            st.waitTicks = 0
            if st.chestClaims < (maxChestClaims + 3)
                and anchors.btn_alliance_chest_claim_all_green
                and r.tapAnchor("btn_alliance_chest_claim_all_green", { quiet = true, afterMs = delay + 650 }) then
                r.resetStagnation()
                st.chestClaims = st.chestClaims + 1
                tracker.speedupsExhausted = false
                tracker.newSpeedupsHarvested = true
                if summary then
                    summary.allianceChestsClaimed = (summary.allianceChestsClaimed or 0) + 1
                end
                r.trace("daily_alliance_chest_claim", { mode = "claim_all", count = st.chestClaims })
                return
            end
            if st.chestClaims < maxChestClaims
                and anchors.btn_alliance_chest_claim_green
                and r.tapAnchor("btn_alliance_chest_claim_green", { quiet = true, afterMs = delay + 550 }) then
                r.resetStagnation()
                st.chestClaims = st.chestClaims + 1
                tracker.speedupsExhausted = false
                tracker.newSpeedupsHarvested = true
                if summary then
                    summary.allianceChestsClaimed = (summary.allianceChestsClaimed or 0) + 1
                end
                r.trace("daily_alliance_chest_claim", { mode = "single", count = st.chestClaims })
                return
            end
            if not st.chestGiftsChecked and anchors.alliance_chest_tab_gifts_inactive
                and r.tapAnchor("alliance_chest_tab_gifts_inactive", { quiet = true, afterMs = delay + 550 }) then
                st.chestGiftsChecked = true
                r.trace("daily_alliance_chest_switch_gifts", {})
                return
            end
            if not st.chestLootChecked and anchors.alliance_chest_tab_loot_inactive
                and r.tapAnchor("alliance_chest_tab_loot_inactive", { quiet = true, afterMs = delay + 550 }) then
                st.chestLootChecked = true
                r.trace("daily_alliance_chest_switch_loot", {})
                return
            end
            if nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "daily_alliance_chest_done" }) then
                r.trace("daily_alliance_chest_done", { claimed = st.chestClaims })
                return
            end
        end

        -- 2a. Insufficient Alliance Coins (`获取更多` modal popped inside `联盟商店`): close cleanly & mark confirm failed
        --     so underlying `确定购买` modal closes immediately without re-tapping! STRICTLY ZERO DIAMONDS!
        if st.shopOpened and anchors.modal_get_more_header
            and r.exists("modal_get_more_header", { quiet = true }) then
            st.waitTicks = 0
            if st.shopConfirmTries > 0 and st.shopBought > 0 then
                st.shopBought = st.shopBought - 1
                if summary and (summary.allianceShopBought or 0) > 0 then
                    summary.allianceShopBought = summary.allianceShopBought - 1
                end
            end
            st.shopConfirmTries = 1
            if anchors.modal_get_more_close_x
                and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delay + 400 }) then
                r.trace("daily_alliance_shop_insufficient_coins", { bought = st.shopBought, idx = st.shopItemIdx, weekly = st.shopWeeklyChecked })
                return
            end
        end

        -- 2b. Inside `联盟商店` Confirm Purchase Modal (`确定购买`): tap silver-blue Alliance Coin button ONLY!
        --     STRICTLY ZERO DIAMONDS: `btn_alliance_shop_buy_coin` locks onto the silver-blue Alliance Coin icon!
        if anchors.alliance_shop_confirm_header and r.exists("alliance_shop_confirm_header", { quiet = true }) then
            st.shopOpened = true
            st.waitTicks = 0
            if st.shopConfirmTries < 1 and st.shopBought < maxShopBuys
                and anchors.btn_alliance_shop_buy_coin
                and r.tapAnchor("btn_alliance_shop_buy_coin", { quiet = true, afterMs = delay + 750 }) then
                r.resetStagnation()
                st.shopConfirmTries = st.shopConfirmTries + 1
                st.shopBought = st.shopBought + 1
                tracker.speedupsExhausted = false
                tracker.newSpeedupsHarvested = true
                if summary then
                    summary.allianceShopBought = (summary.allianceShopBought or 0) + 1
                end
                r.trace("daily_alliance_shop_bought_coin", { count = st.shopBought, idx = st.shopItemIdx, weekly = st.shopWeeklyChecked })
                return
            end
            -- Modal stayed open (insufficient Alliance Coins / red price) or cap reached -> close & advance to next item!
            st.shopConfirmTries = 0
            st.shopItemIdx = st.shopItemIdx + 1
            if (anchors.modal_close_x_mid and r.tapAnchor("modal_close_x_mid", { quiet = true, afterMs = delay + 400 }))
                or (anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 400 }))
                or r.tapAnchor("chapter_dialog_close", { quiet = true, afterMs = delay + 400 }) then
                r.trace("daily_alliance_shop_modal_close", { bought = st.shopBought, nextIdx = st.shopItemIdx, weekly = st.shopWeeklyChecked })
                return
            end
        end

        -- 2c. Inside `联盟商店` (`今日` tab -> `本周` Weekly tab): buy FREE Alliance-Coin Build/Research Speedups ONLY (ZERO diamonds!)
        if nav.isAllianceShopScreen(r, anchors) then
            st.shopOpened = true
            st.shopConfirmTries = 0
            while st.shopBought < maxShopBuys and st.shopItemIdx <= #SHOP_SPEEDUP_ITEMS do
                local itemKey = SHOP_SPEEDUP_ITEMS[st.shopItemIdx]
                -- Prioritize `-40%` Weekly (`本周`) shop before full-price `今日` Research Speedups so coins buy Build Speedups first!
                if not st.shopWeeklyChecked and itemKey == "alliance_shop_item_1h_research" then
                    st.shopItemIdx = st.shopItemIdx + 1
                elseif anchors[itemKey] and r.tapAnchor(itemKey, { quiet = true, afterMs = delay + 650 }) then
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("daily_alliance_shop_tap_speedup", { item = itemKey, bought = st.shopBought, weekly = st.shopWeeklyChecked })
                    return
                else
                    st.shopItemIdx = st.shopItemIdx + 1
                end
            end
            -- Switch from `今日` tab to `本周` Weekly Shop tab once (catches `-40% 1h Build Speedup` ×4!)
            if not st.shopWeeklyChecked and st.shopBought < maxShopBuys
                and anchors.alliance_shop_tab_weekly_inactive
                and r.tapAnchor("alliance_shop_tab_weekly_inactive", { quiet = true, afterMs = delay + 650 }) then
                st.shopWeeklyChecked = true
                st.shopItemIdx = 1
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("daily_alliance_shop_switch_weekly", { boughtSoFar = st.shopBought })
                return
            end
            -- Wave 56.43 (ISS-b9e30fc3): Escalate unresponsive 720p `联盟商店` back arrow to Android `key("back")`
            -- via `nav.tapBackArrowOrKey`, and once `st.shopDone` finishes the Alliance pipeline transition cleanly to `sExit`!
            st.waitTicks = 0
            st.shopDone = true
            if nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "daily_alliance_shop_done" }) then
                r.trace("daily_alliance_shop_done", { bought = st.shopBought, weeklyChecked = st.shopWeeklyChecked })
                if st.chestOpened and st.helpOpened then
                    st.exitTicks = 0
                    return sExit
                end
                return
            end
            if st.chestOpened and st.helpOpened then
                st.exitTicks = 0
                return sExit
            end
        end

        -- 3. Inside `联盟科技` (Alliance Tech tree): open recommended green-thumb tech once to donate FREE resources!
        if nav.isAllianceTechScreen(r, anchors) then
            st.techOpened = true
            if not st.techNodeTapped and not tracker.needResourceRefill and maxTechDonations > 0 then
                if anchors.alliance_tech_recommend_thumb
                    and r.tapAnchor("alliance_tech_recommend_thumb", { quiet = true, afterMs = delay + 600 }) then
                    st.techNodeTapped = true
                    st.waitTicks = 0
                    r.trace("daily_alliance_tech_open_recommended", {})
                    return
                end
                if st.waitTicks < 1 then
                    st.waitTicks = st.waitTicks + 1
                    r.sleep(350)
                    return
                end
            end
            st.waitTicks = 0
            if nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "daily_alliance_tech_done" }) then
                r.trace("daily_alliance_tech_done", { donated = st.techDonated })
                return
            end
        end

        -- 4. Inside `联盟互助`: tap FREE green `全部帮助` ONLY (NEVER touch paid monthly card blue `查看`!)
        --    Earns up to 2,000 FREE Alliance Coins/day -> returns to Alliance Hub so `联盟商店` can spend them!
        if nav.isAllianceHelpScreen(r, anchors) then
            st.helpOpened = true
            if not st.helpTapped and anchors.btn_alliance_help_all_green
                and r.tapAnchor("btn_alliance_help_all_green", { quiet = true, afterMs = delay + 600 }) then
                st.helpTapped = true
                st.waitTicks = 0
                r.resetStagnation()
                if summary then
                    summary.allianceStatus = "helped"
                end
                r.trace("daily_alliance_status", { status = "helped_all" })
                if not st.shopOpened then
                    return
                end
                st.exitTicks = 0
                return sExit
            end
            if summary and summary.allianceStatus ~= "helped" then
                summary.allianceStatus = "visited"
            end
            r.trace("daily_alliance_status", { status = st.helpTapped and "helped_all" or "no_pending_helps" })
            if not st.shopOpened and nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "daily_alliance_help_done" }) then
                st.waitTicks = 0
                return
            end
            st.exitTicks = 0
            return sExit
        end

        -- 5. On Alliance Main Hub (already joined!): chain `联盟宝箱` -> `联盟科技` (earn coins!) -> `联盟互助` (earn up to 2K coins!) -> `联盟商店` (spend coins on `今日`+`本周`!)
        local onAllianceHub = (anchors.btn_alliance_help_tile and r.exists("btn_alliance_help_tile", { quiet = true }))
            or (anchors.btn_alliance_chest_tile and r.exists("btn_alliance_chest_tile", { quiet = true }))
            or (anchors.btn_alliance_tech_tile and r.exists("btn_alliance_tech_tile", { quiet = true }))
            or (anchors.btn_alliance_shop_tile and r.exists("btn_alliance_shop_tile", { quiet = true }))
        if onAllianceHub then
            if not st.chestOpened and anchors.btn_alliance_chest_tile
                and r.tapAnchor("btn_alliance_chest_tile", { quiet = true, afterMs = delay + 600 }) then
                st.chestOpened = true
                st.waitTicks = 0
                r.trace("daily_alliance_open_chests", {})
                return
            end
            if not st.techOpened and not tracker.needResourceRefill and maxTechDonations > 0
                and anchors.btn_alliance_tech_tile
                and r.tapAnchor("btn_alliance_tech_tile", { quiet = true, afterMs = delay + 600 }) then
                st.techOpened = true
                st.waitTicks = 0
                r.trace("daily_alliance_open_tech", {})
                return
            end
            if not st.helpOpened and anchors.btn_alliance_help_tile
                and r.tapAnchor("btn_alliance_help_tile", { quiet = true, afterMs = delay + 600 }) then
                st.helpOpened = true
                st.waitTicks = 0
                r.trace("daily_alliance_open_help", {})
                return
            end
            if not st.shopOpened and maxShopBuys > 0
                and anchors.btn_alliance_shop_tile
                and anchors.btn_alliance_shop_buy_coin
                and r.tapAnchor("btn_alliance_shop_tile", { quiet = true, afterMs = delay + 650 }) then
                st.shopOpened = true
                st.waitTicks = 0
                r.trace("daily_alliance_open_shop", {})
                return
            end
            if summary and summary.allianceStatus == "skipped" then
                summary.allianceStatus = "visited"
            end
            st.exitTicks = 0
            return sExit
        end

        -- 5b. Wave 56.30 (ce54/cycle_2_after.png): Lv.7 first-time `加入联盟` (`首次入盟奖励: 200💎`) welcome modal ->
        --     tap FREE right-side blue `加入联盟` (NEVER left yellow `建立联盟`!) to enter `alliance_join_screen_marker`
        --     where `autoJoinOpen` joins a free open alliance or exits cleanly via `<`!
        if anchors.modal_alliance_welcome_banner
            and r.exists("modal_alliance_welcome_banner", { quiet = true }) then
            if not st.welcomeJoinTapped
                and r.tapAnchor("modal_alliance_welcome_banner", { quiet = true, afterMs = delay + 900 }) then
                st.welcomeJoinTapped = true
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("daily_alliance_welcome_open_list", {})
                return
            end
            st.exitTicks = 0
            return sExit
        end

        -- 6. On Join Alliance screen (`加入联盟`): optionally join top open green `加入` Alliance (ZERO diamonds!)
        if anchors.alliance_join_screen_marker
            and r.exists("alliance_join_screen_marker", { quiet = true }) then
            if autoJoinOpen and not st.joinTapped and anchors.btn_alliance_join_green
                and r.tapAnchor("btn_alliance_join_green", { quiet = true, afterMs = delay + 900 }) then
                st.joinTapped = true
                st.waitTicks = 0
                if summary then
                    summary.allianceStatus = "joined"
                end
                r.trace("daily_alliance_status", { status = "joined_open" })
                return
            end
            if summary then
                summary.allianceStatus = "not_joined"
            end
            r.trace("daily_alliance_status", { status = "not_joined" })
            st.exitTicks = 0
            return sExit
        end

        -- 7. Close any lingering modal (e.g. Alliance Tech modal at 0/25 attempts where blue button turned grey)
        if st.techOpened and anchors.modal_upgrade_close_x
            and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 400 }) then
            st.waitTicks = 0
            return
        end

        if opts.allianceHelpAnchor and anchors[opts.allianceHelpAnchor]
            and r.tapAnchor(opts.allianceHelpAnchor, { quiet = true, afterMs = delay + 500 }) then
            if summary then
                summary.allianceStatus = "helped"
            end
            r.trace("daily_alliance_status", { status = "helped" })
            st.exitTicks = 0
            return sExit
        end

        -- Wave 56.30: Give slow 720p (`mumu2`) >= 7 ticks (~4-5s) after tapping `hud_btn_alliance` so a newly unlocked
        -- `加入联盟` welcome modal renders cleanly inside `loop_alliance_action` instead of leaking onto the next module!
        st.waitTicks = st.waitTicks + 1
        r.heartbeat("daily_alliance_wait")
        if st.waitTicks >= 7 then
            if summary and summary.allianceStatus == "skipped" then
                summary.allianceStatus = "visited"
            end
            r.trace("daily_alliance_status", { status = "visited" })
            st.exitTicks = 0
            return sExit
        end
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            return finishFlow(r, "alliance_complete")
        end

        st.exitLoops = st.exitLoops + 1
        if st.exitLoops >= 12 then
            return finishFlow(r, "alliance_exit_cap")
        end
        if st.exitLoops == 10 then
            r.key("back", { afterMs = delay + 450 })
            return
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end

        st.exitTicks = st.exitTicks + 1
        if st.exitTicks == 3 then
            r.trace("recovery", { reason = "alliance_exit_key_back", exitLoops = st.exitLoops })
            r.key("back", { afterMs = delay + 450 })
            return
        end
        if st.exitTicks >= 6 then
            return finishFlow(r, "alliance_complete")
        end
    end)

    return sEnter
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
        st.chapterFadeSettleTicks = 0
        st.exitTicks = 0
        st.exitLoops = 0
    end

    local function finishFlow(r, reason)
        local wasEmpty = (st.claimed == 0 and st.activityChestsClaimed == 0 and reason ~= "missions_skipped")
        resetFlow()
        tracker.resetStreak()
        if wasEmpty and type(onEmptyVisit) == "function" then
            onEmptyVisit(r, reason or "missions_empty")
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
            or (not nav.isInCity(r, anchors) and anchors.missions_tab_daily_inactive and r.exists("missions_tab_daily_inactive", { quiet = true }))) then
            st.enterMisses = 0
            st.waitTicks = 0
            return sClaim
        end

        if (anchors.hud_btn_missions and r.tapAnchor("hud_btn_missions", { quiet = true, afterMs = delay + 600 }))
            or (anchors.signal_hud_missions_badge and r.tapAnchor("signal_hud_missions_badge", { quiet = true, afterMs = delay + 600 }))
            or (anchors.signal_hud_missions_badge_v2 and r.tapAnchor("signal_hud_missions_badge_v2", { quiet = true, afterMs = delay + 600 })) then
            st.enterMisses = 0
            st.waitTicks = 0
            return sClaim
        end

        st.enterMisses = st.enterMisses + 1
        if nav.isInCity(r, anchors) then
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
    end)

    rt.state(sClaim, function(r)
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
        local onDailyTab = not hasWildernessModal
            and ((anchors.missions_header_daily and r.exists("missions_header_daily", { quiet = true }))
                or (anchors.missions_tab_daily_active and r.exists("missions_tab_daily_active", { quiet = true })))

        if onDailyTab then
            if st.claimed < maxMissionClaims
                and ((anchors.btn_mission_claim_green and r.tapAnchor("btn_mission_claim_green", { quiet = true, afterMs = delay + 650 }))
                    or (anchors.btn_claim_green and r.tapAnchor("btn_claim_green", { quiet = true, afterMs = delay + 650 }))) then
                r.resetStagnation()
                st.claimed = st.claimed + 1
                tracker.speedupsExhausted = false
                tracker.newSpeedupsHarvested = true
                if summary then
                    summary.missionsClaimed = (summary.missionsClaimed or 0) + 1
                end
                st.waitTicks = 0
                r.trace("daily_mission_claimed", { count = st.claimed })
                return
            end

            if not st.checkedGrowth and anchors.missions_tab_growth_inactive_red
                and r.tapAnchor("missions_tab_growth_inactive_red", { quiet = true, afterMs = delay + 600 }) then
                st.checkedGrowth = true
                st.waitTicks = 0
                r.trace("daily_missions_switch_growth", {})
                return
            end

            r.trace("daily_missions_done", { claimed = st.claimed })
            st.exitTicks = 0
            return sExit
        end

        if not nav.isInCity(r, anchors) and anchors.missions_tab_daily_inactive then
            if st.claimed < maxMissionClaims
                and ((anchors.btn_mission_claim_green and r.tapAnchor("btn_mission_claim_green", { quiet = true, afterMs = delay + 600 }))
                    or (anchors.btn_claim_green and r.tapAnchor("btn_claim_green", { quiet = true, afterMs = delay + 600 }))) then
                r.resetStagnation()
                st.claimed = st.claimed + 1
                tracker.speedupsExhausted = false
                tracker.newSpeedupsHarvested = true
                if summary then
                    summary.missionsClaimed = (summary.missionsClaimed or 0) + 1
                end
                st.waitTicks = 0
                r.trace("growth_mission_claimed", { count = st.claimed })
                return
            end
            if st.checkedGrowth then
                r.trace("growth_missions_done", { claimed = st.claimed })
                st.exitTicks = 0
                return sExit
            end
            if st.tabSwitchTries < 2
                and r.tapAnchor("missions_tab_daily_inactive", { quiet = true, afterMs = delay + 550 }) then
                st.tabSwitchTries = st.tabSwitchTries + 1
                st.waitTicks = 0
                r.trace("feature_unlocked", { feature = "daily_missions" })
                return
            end
        end

        -- Wave 56.33 (ISS-026cc748): Chapter Missions dialog (`chapter_header_title` / `chapter_dialog_close`) is what
        -- opens on Lv.7 accounts when tapping `hud_btn_missions`! Check BOTH `btn_claim_green` AND `btn_mission_claim_green`,
        -- and absorb 1 fade-in settle tick before exiting so slow-720p claim buttons are never missed!
        if r.exists("chapter_dialog_close", { quiet = true })
            or (anchors.chapter_header_title and r.exists("chapter_header_title", { quiet = true })) then
            if st.claimed < maxMissionClaims
                and ((anchors.btn_claim_green and r.tapAnchor("btn_claim_green", { quiet = true, afterMs = delay + 650 }))
                    or (anchors.btn_mission_claim_green and r.tapAnchor("btn_mission_claim_green", { quiet = true, afterMs = delay + 650 }))) then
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

-- Micro-Flow 5b: Regular Events Hub (`常规活动`) — strictly FREE green `领取` milestone claims ONLY!
-- Scans active tab, switches across visible inactive red-dot tabs, swipes tab strip once, never taps paid/前往 CTAs.
function M.registerEventsFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "daily_events"
    local nextState = opts.nextState
    local summary = opts.summary
    local maxEventClaims = tonumber(opts.maxEventClaims) or 12
    local maxTabSwitches = tonumber(opts.maxTabSwitches) or 4
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sClaim = prefix .. "_claim"
    local sExit = prefix .. "_exit"

    local st = {
        enterMisses = 0,
        waitTicks = 0,
        exitTicks = 0,
        exitLoops = 0,
        claimed = 0,
        chestClaims = 0,
        tabSwitches = 0,
        swipedTabs = false,
        visitedTabXs = {},
    }

    local function resetFlow()
        st.enterMisses = 0
        st.waitTicks = 0
        st.exitTicks = 0
        st.exitLoops = 0
        st.claimed = 0
        st.chestClaims = 0
        st.tabSwitches = 0
        st.swipedTabs = false
        st.visitedTabXs = {}
    end

    local function hasVisitedTab(px)
        for i = 1, #st.visitedTabXs do
            if math.abs(st.visitedTabXs[i] - px) <= 85 then
                return true
            end
        end
        return false
    end

    local function finishFlow(r, reason)
        resetFlow()
        tracker.resetStreak()
        if nextState then
            return nextState
        end
        r.succeed(reason or "events_complete")
    end

    rt.state(sEnter, function(r)
        if anchors.events_regular_screen_header and r.exists("events_regular_screen_header", { quiet = true }) then
            st.enterMisses = 0
            st.waitTicks = 0
            return sClaim
        end

        if anchors.signal_hud_events_regular_red
            and r.tapAnchor("signal_hud_events_regular_red", { quiet = true, afterMs = delay + 750 }) then
            st.enterMisses = 0
            st.waitTicks = 0
            r.trace("feature_unlocked", { feature = "regular_events" })
            return sClaim
        end

        st.enterMisses = st.enterMisses + 1
        if nav.isInCity(r, anchors) and st.enterMisses >= 2 then
            recordSkip(r, summary, "events", "no_red_dot_or_absent")
            return finishFlow(r, "events_skipped")
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end

        if st.enterMisses >= 4 then
            recordSkip(r, summary, "events", "entry_timeout")
            return finishFlow(r, "events_skipped")
        end
    end)

    rt.state(sClaim, function(r)
        if anchors.events_regular_screen_header and r.exists("events_regular_screen_header", { quiet = true }) then
            st.waitTicks = 0
            -- 1. Strictly FREE green `领取` milestone button ONLY (zero diamonds / zero paid CTAs!)
            if st.claimed < maxEventClaims and anchors.btn_event_claim_green
                and r.tapAnchor("btn_event_claim_green", { quiet = true, afterMs = delay + 700 }) then
                r.resetStagnation()
                st.claimed = st.claimed + 1
                tracker.speedupsExhausted = false
                tracker.newSpeedupsHarvested = true
                if summary then
                    summary.eventsClaimed = (summary.eventsClaimed or 0) + 1
                end
                r.trace("daily_event_claimed", { count = st.claimed })
                return
            end

            -- 1b. Wave 56 (Gap #05): Ready GLOWING golden milestone reward chests (`最强王国` alliance/stage chests)!
            --     Strictly matched via golden sunburst halo `event_milestone_chest_glow` (0 hits on unready chests, 0 spend)!
            if (st.chestClaims or 0) < 6 and st.claimed < maxEventClaims and anchors.event_milestone_chest_glow then
                local cx, cy, cm = r.find("event_milestone_chest_glow", { quiet = true })
                if cx and not (tracker.isSameSpot("event_milestone_chest_glow", cx, cy) and tracker.streak >= 2) then
                    r.resetStagnation()
                    st.chestClaims = (st.chestClaims or 0) + 1
                    st.claimed = st.claimed + 1
                    tracker.speedupsExhausted = false
                    tracker.newSpeedupsHarvested = true
                    if summary then
                        summary.eventsClaimed = (summary.eventsClaimed or 0) + 1
                    end
                    tracker.tapMatch(r, anchors, "event_milestone_chest_glow", cx, cy, cm, delay + 800)
                    r.trace("daily_event_chest_claimed", { count = st.chestClaims, x = cx, y = cy })
                    return
                end
            end

            -- 2. Switch to next unvisited inactive tab showing a red dot
            if st.tabSwitches < maxTabSwitches and anchors.event_tab_inactive_red_dot then
                local px, py, m = r.find("event_tab_inactive_red_dot", { quiet = true })
                if px and not hasVisitedTab(px) then
                    st.visitedTabXs[#st.visitedTabXs + 1] = px
                    st.tabSwitches = st.tabSwitches + 1
                    tracker.tapMatch(r, anchors, "event_tab_inactive_red_dot", px, py, m, delay + 700)
                    r.trace("daily_event_switch_tab", { tabSwitch = st.tabSwitches, x = px })
                    return
                end
            end

            -- 3. Swipe top tab bar left once to inspect hidden right-side event tabs
            if not st.swipedTabs and st.tabSwitches < maxTabSwitches then
                st.swipedTabs = true
                st.visitedTabXs = {}
                r.swipe(1200, 420, 300, 420, 350)
                r.sleep(650)
                r.trace("daily_event_swipe_tabs", {})
                return
            end

            if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 }) then
                r.trace("daily_events_done", { claimed = st.claimed, tabSwitches = st.tabSwitches })
                st.exitTicks = 0
                return sExit
            end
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

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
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

    local st = {
        enterMisses = 0,
        waitTicks = 0,
        exitTicks = 0,
        exitLoops = 0,
        openedCard = false,
        claimed = false,
    }

    local function resetFlow()
        st.enterMisses = 0
        st.waitTicks = 0
        st.exitTicks = 0
        st.exitLoops = 0
        st.openedCard = false
        st.claimed = false
    end

    local function finishFlow(r, reason)
        resetFlow()
        tracker.resetStreak()
        if nextState then
            return nextState
        end
        r.succeed(reason or "red_packet_complete")
    end

    rt.state(sEnter, function(r)
        if (anchors.btn_red_packet_open_orange and r.exists("btn_red_packet_open_orange", { quiet = true }))
            or (anchors.chat_red_packet_card and r.exists("chat_red_packet_card", { quiet = true }))
            or (anchors.modal_red_packet_close_x and r.exists("modal_red_packet_close_x", { quiet = true })) then
            st.enterMisses = 0
            st.waitTicks = 0
            return sClaim
        end

        if anchors.signal_hud_red_packet
            and r.tapAnchor("signal_hud_red_packet", { quiet = true, afterMs = delay + 750 }) then
            st.enterMisses = 0
            st.waitTicks = 0
            r.trace("daily_red_packet_open_chat", {})
            return sClaim
        end

        st.enterMisses = st.enterMisses + 1
        if st.enterMisses >= 2 then
            recordSkip(r, summary, "red_packet", "absent")
            return finishFlow(r, "red_packet_absent")
        end
    end)

    rt.state(sClaim, function(r)
        if not st.claimed and anchors.btn_red_packet_open_orange
            and r.tapAnchor("btn_red_packet_open_orange", { quiet = true, afterMs = delay + 950 }) then
            r.resetStagnation()
            st.claimed = true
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
            st.waitTicks = 0
            r.trace("daily_red_packet_tap_card", {})
            return
        end

        if anchors.modal_red_packet_close_x
            and nav.dismissModalCloseX(r, tracker, anchors, "modal_red_packet_close_x", { reason = "close_red_packet_modal", afterMs = delay + 900 }) then
            st.exitTicks = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        r.heartbeat("daily_red_packet_wait")
        if st.waitTicks >= 4 then
            st.exitTicks = 0
            return sExit
        end
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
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

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end

        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 6 then
            return finishFlow(r, "red_packet_exit_timeout")
        end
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