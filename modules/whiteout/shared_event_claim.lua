-- whiteout/shared_event_claim.lua
-- S9 Shared Event Red-Dot & Free Milestone Reward Claimer (`ISS-8da85b0b`, Wave 56.44 / Ops Wave 9 Col 0 Leaf-First Campaign #2).
-- Configuration-driven, strictly ZERO-SPEND reusable event claimer & PR #48 3-Phase Homing Solo Driver (`soloModule == "event_claim"`):
--   - `M.isEventHubScreen(r, anchors)`: cross-res Regular Events detection (`events_regular_screen_header` + `_16x9`).
--   - `M.hasEventHudEntry(r, anchors)`: cross-res City HUD red-dot entry detection (`signal_hud_events_regular_red` + `_16x9`).
--   - `M.isPaidPassHazardPresent(r, anchors, opts)`: P0 cash/diamond/top-up/paid-pass hazard detector.
--   - `M.stepClaim(r, anchors, state, opts)`: scans FREE green claim buttons, FREE glowing milestone chests, and inactive red-dot tabs;
--     marks every irreversible claim tap with `{ commit = true }` (supporting PR #48 `dryCommit` + `captureEvidence`), enforces paid-column
--     & `>= 24px` spend-hazard margins, and bounds `maxClaims`, `maxChestClaims`, `maxTabSwitches`, `maxDurationSec`.
--   - `M.registerSoloTestFlow(rt, tracker, anchors, opts)`: PR #48 3-Phase Homing Solo Driver active ONLY for `soloModule == "event_claim"`.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO spend / ZERO diamond risk.

local nav = require("whiteout.common_nav")

local M = {}

local DEFAULT_CLAIM_ANCHORS = {
    "btn_event_claim_green_16x9",
    "btn_event_claim_green",
    "btn_claim_green",
    "btn_mission_claim_green",
}

local DEFAULT_CHEST_ANCHORS = {
    "event_milestone_chest_glow",
}

local DEFAULT_TAB_ANCHORS = {
    "event_tab_inactive_red_dot",
    "event_tab_inactive_red_dot_16x9",
}

local DEFAULT_PAID_HAZARD_ANCHORS = {
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "btn_diamond_instant_yellow",
    "btn_instant_finish_diamond_bottom",
    "btn_buy_use_yellow",
    "hazard_turntable_paid_spin_yellow",
    "modal_hire_builder_queue",
}

-- Cross-resolution Regular Events Hub screen check (never true on City/World HUD).
function M.isEventHubScreen(r, anchors)
    if not anchors then
        return false
    end
    if nav.isOnCityOrWorldHud(r, anchors) then
        return false
    end
    if (anchors.events_regular_screen_header and r.exists("events_regular_screen_header", { quiet = true }))
        or (anchors.events_regular_screen_header_16x9 and r.exists("events_regular_screen_header_16x9", { quiet = true }))
        or (anchors.btn_event_claim_green_16x9 and r.exists("btn_event_claim_green_16x9", { quiet = true })) then
        return true
    end
    -- Wave 56.86 (Ops Wave 51 / mumu2_20261208_165235_a626): Recognize Event Center via tab-invariant 3-res
    -- `events_regular_title_3res` even after horizontal swipe scrolls Tab-1 `日历` off-screen left, strictly
    -- excluding Arena (`探险竞技场`, which shares dark-blue top-bar text layout on 720p) & other non-event screens!
    if anchors.events_regular_title_3res
        and r.exists("events_regular_title_3res", { quiet = true })
        and not nav.isArenaScreen(r, anchors)
        and not nav.isMailScreen(r, anchors)
        and not nav.isVipScreen(r, anchors)
        and not nav.isBagScreen(r, anchors)
        and not nav.isResearchScreen(r, anchors)
        and not nav.isHospitalScreen(r, anchors)
        and not nav.isStoreScreen(r, anchors)
        and not nav.isIntelScreen(r, anchors)
        and not (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
        and not (anchors.hero_list_sort_dropdown and r.exists("hero_list_sort_dropdown", { quiet = true }))
        and not (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true })) then
        return true
    end
    return false
end

-- Cross-resolution City HUD Regular Events red-dot signal check.
function M.hasEventHudEntry(r, anchors)
    if not anchors then
        return false, nil
    end
    if anchors.signal_hud_events_regular_red and r.exists("signal_hud_events_regular_red", { quiet = true }) then
        return true, "signal_hud_events_regular_red"
    end
    if anchors.signal_hud_events_regular_red_16x9 and r.exists("signal_hud_events_regular_red_16x9", { quiet = true }) then
        return true, "signal_hud_events_regular_red_16x9"
    end
    return false, nil
end

-- P0 Paid-Pass / Cash / Diamond hazard detector.
function M.isPaidPassHazardPresent(r, anchors, opts)
    if not anchors then
        return false, nil
    end
    opts = opts or {}
    local list = opts.paidHazardAnchors or DEFAULT_PAID_HAZARD_ANCHORS
    for i = 1, #list do
        local name = list[i]
        if anchors[name] and r.exists(name, { quiet = true }) then
            return true, name
        end
    end
    return false, nil
end

local function pointToRectDist(px, py, rect)
    local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
    local dx = 0
    if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
    local dy = 0
    if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
    return math.sqrt(dx * dx + dy * dy)
end

local function isSafeClaimTarget(r, tx, ty, opts)
    opts = opts or {}
    local sx, sy = r.getScale()
    sx = sx or 1.0
    sy = sy or 1.0
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)

    -- Hard P0 Battle Pass right-column guard when caller specifies `freeColumnMaxX` (in 1440-base coords).
    if type(opts.freeColumnMaxX) == "number" then
        local maxX = opts.freeColumnMaxX * sx
        if tx > maxX then
            return false, "paid_pass_right_column"
        end
    end

    if type(opts.paidHazardRects) == "table" then
        for i = 1, #opts.paidHazardRects do
            local hr = opts.paidHazardRects[i]
            if type(hr) == "table" and #hr >= 4 then
                local scaled = { hr[1] * sx, hr[2] * sy, hr[3] * sx, hr[4] * sy }
                if pointToRectDist(tx, ty, scaled) < safeMargin then
                    return false, "paid_hazard_proximity"
                end
            end
        end
    end

    return true, nil
end

local function captureBeforeClaim(r, anchorName, tx, ty)
    if type(r.captureEvidence) ~= "function" then
        return
    end
    local shouldCapture = (type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
        or (type(r.isDryCommit) == "function" and r.isDryCommit())
    if shouldCapture then
        r.captureEvidence("event_claim_before_commit", {
            anchor = anchorName or "",
            x = tx or 0,
            y = ty or 0,
        })
    end
end

local function hasVisitedTab(visited, px, sx)
    local tol = 85 * (sx or 1.0)
    for i = 1, #visited do
        if math.abs(visited[i] - px) <= tol then
            return true
        end
    end
    return false
end

-- Executes one bounded scan/claim/tab-switch step on an open event screen.
-- Returns: status ("dry_commit" | "claimed" | "tab_switched" | "tab_swiped" | "dismissed_banner"
--                  | "paid_hazard_skipped" | "event_claim_done" | "event_claim_empty"), detail.
function M.stepClaim(r, anchors, state, opts)
    state = state or {}
    opts = opts or {}
    local tracker = opts.tracker
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local maxClaims = tonumber(opts.maxClaims) or 12
    local maxChestClaims = tonumber(opts.maxChestClaims) or 6
    local maxTabSwitches = tonumber(opts.maxTabSwitches) or 4
    local maxDurationSec = tonumber(opts.maxDurationSec) or 45
    local labelPrefix = tostring(opts.labelPrefix or "event_claim")
    local claimAnchors = opts.claimAnchors or DEFAULT_CLAIM_ANCHORS
    local chestAnchors = opts.chestAnchors or DEFAULT_CHEST_ANCHORS
    local tabAnchors = opts.tabAnchors or DEFAULT_TAB_ANCHORS

    state.claimed = state.claimed or 0
    state.chestClaims = state.chestClaims or 0
    state.tabSwitches = state.tabSwitches or 0
    state.visitedTabXs = state.visitedTabXs or {}
    state.startedAt = state.startedAt or os.time()

    -- 0. Hard P0 Paid-Pass / Cash / Diamond Shield
    local hazardHit, hazardName = M.isPaidPassHazardPresent(r, anchors, opts)
    if hazardHit then
        local backoffSec = math.max(3600, tonumber(opts.emptyBackoffSec) or 3600)
        local targetUntil = os.time() + backoffSec
        local prevUntil = tonumber(nav.persistGet(r, "event_hub_paid_or_empty_until_ts")) or 0
        if targetUntil > prevUntil then
            nav.persistSet(r, "event_hub_paid_or_empty_until_ts", targetUntil)
        end
        r.trace("event_claim_paid_hazard_skipped", {
            hazard = hazardName,
            claimed = state.claimed,
            backoffSec = backoffSec,
        })
        return "paid_hazard_skipped", hazardName
    end

    -- 0b. Slice duration guard
    if maxDurationSec > 0 and (os.time() - state.startedAt) >= maxDurationSec then
        local outStatus = state.claimed > 0 and "event_claim_done" or "event_claim_empty"
        r.trace("event_claim_duration_cap", { elapsedSec = os.time() - state.startedAt, claimed = state.claimed })
        return outStatus, "duration_cap"
    end

    -- 1. Dismiss transient reward banners cleanly before scanning next claim
    if anchors.prompt_tap_to_exit and r.exists("prompt_tap_to_exit", { quiet = true }) then
        r.tap(720, 3050, { attach = "bottom", label = labelPrefix .. "_dismiss_reward", afterMs = delayMs + 350 })
        r.resetStagnation()
        return "dismissed_banner", "prompt_tap_to_exit"
    end
    if anchors.banner_chapter_reward and r.exists("banner_chapter_reward", { quiet = true }) then
        r.tap(720, 3050, { attach = "bottom", label = labelPrefix .. "_dismiss_banner", afterMs = delayMs + 350 })
        r.resetStagnation()
        return "dismissed_banner", "banner_chapter_reward"
    end

    -- 2. Scan strictly FREE green claim buttons (`commit = true` -> dryCommit intercepts safely!)
    if state.claimed < maxClaims then
        for i = 1, #claimAnchors do
            local anchorName = claimAnchors[i]
            local spec = anchors[anchorName]
            if spec then
                local px, py, m = r.find(anchorName, { quiet = true })
                if px then
                    local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                    local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                    local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                    local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                    local tx, ty = px + ox * sx, py + oy * sy
                    local safeOk, unsafeReason = isSafeClaimTarget(r, tx, ty, opts)
                    if not safeOk then
                        r.trace("event_claim_paid_hazard_skipped", {
                            anchor = anchorName,
                            reason = unsafeReason,
                            x = math.floor(tx + 0.5),
                            y = math.floor(ty + 0.5),
                        })
                        return "paid_hazard_skipped", unsafeReason
                    end
                    if not (tracker and tracker.isSameSpot(anchorName, px, py) and tracker.streak >= 2) then
                        captureBeforeClaim(r, anchorName, math.floor(tx + 0.5), math.floor(ty + 0.5))
                        local ok, tag = r.tap(tx, ty, {
                            raw = true,
                            commit = commitFlag,
                            anchor = anchorName,
                            label = labelPrefix .. "_" .. anchorName,
                            afterMs = delayMs + 700,
                        })
                        if ok then
                            if tracker and type(tracker.recordTap) == "function" then
                                tracker.recordTap(anchorName, px, py)
                            end
                            r.resetStagnation()
                            if tag == "dry_commit" then
                                r.trace("event_claim_dry_commit", { anchor = anchorName, x = math.floor(tx + 0.5), y = math.floor(ty + 0.5) })
                                return "dry_commit", anchorName
                            end
                            state.claimed = state.claimed + 1
                            if tracker then
                                tracker.speedupsExhausted = false
                                tracker.newSpeedupsHarvested = true
                            end
                            if summary then
                                summary.eventsClaimed = (summary.eventsClaimed or 0) + 1
                            end
                            r.trace("event_claim_claimed", { anchor = anchorName, count = state.claimed })
                            return "claimed", anchorName
                        end
                    end
                end
            end
        end
    end

    -- 3. Scan FREE glowing milestone reward chests (`commit = true`!)
    if state.chestClaims < maxChestClaims and state.claimed < maxClaims then
        for i = 1, #chestAnchors do
            local chestName = chestAnchors[i]
            local spec = anchors[chestName]
            if spec then
                local cx, cy, cm = r.find(chestName, { quiet = true })
                if cx and not (tracker and tracker.isSameSpot(chestName, cx, cy) and tracker.streak >= 2) then
                    local sx = (cm and cm.scaleX) or select(1, r.getScale()) or 1.0
                    local sy = (cm and cm.scaleY) or select(2, r.getScale()) or 1.0
                    local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                    local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                    local tx, ty = cx + ox * sx, cy + oy * sy
                    local safeOk, unsafeReason = isSafeClaimTarget(r, tx, ty, opts)
                    if not safeOk then
                        r.trace("event_claim_paid_hazard_skipped", { anchor = chestName, reason = unsafeReason })
                        return "paid_hazard_skipped", unsafeReason
                    end
                    captureBeforeClaim(r, chestName, math.floor(tx + 0.5), math.floor(ty + 0.5))
                    local ok, tag = r.tap(tx, ty, {
                        raw = true,
                        commit = commitFlag,
                        anchor = chestName,
                        label = labelPrefix .. "_" .. chestName,
                        afterMs = delayMs + 800,
                    })
                    if ok then
                        if tracker and type(tracker.recordTap) == "function" then
                            tracker.recordTap(chestName, cx, cy)
                        end
                        r.resetStagnation()
                        if tag == "dry_commit" then
                            r.trace("event_claim_dry_commit", { anchor = chestName, x = math.floor(tx + 0.5), y = math.floor(ty + 0.5) })
                            return "dry_commit", chestName
                        end
                        state.chestClaims = state.chestClaims + 1
                        state.claimed = state.claimed + 1
                        if tracker then
                            tracker.speedupsExhausted = false
                            tracker.newSpeedupsHarvested = true
                        end
                        if summary then
                            summary.eventsClaimed = (summary.eventsClaimed or 0) + 1
                        end
                        r.trace("event_claim_chest_claimed", { anchor = chestName, count = state.chestClaims, x = cx, y = cy })
                        return "claimed", chestName
                    end
                end
            end
        end
    end

    -- 4. Switch to next unvisited inactive red-dot subtab (cross-res 20:9 + 16:9/720p)
    -- Wave 56.82 (Ops Wave 47 / mumu2_2005): Use global 1440-base scale `r.getScale()` for `hasVisitedTab`
    -- tolerance (avoiding 2x inflation on `capture={720,1280}` anchors) and record exact device `lastTabBarY`
    -- so step 5 swipes the actual top tab strip on 16:9 (`y~282`) & 720p (`y~141`) instead of `y=210` banner!
    if state.tabSwitches < maxTabSwitches then
        local gsx = select(1, r.getScale()) or 1.0
        for i = 1, #tabAnchors do
            local tabName = tabAnchors[i]
            local spec = anchors[tabName]
            if spec then
                local px, py, m = r.find(tabName, { quiet = true })
                if px then
                    local sx = (m and m.scaleX) or gsx
                    local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                    local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                    state.lastTabBarY = math.floor(py + oy * sy + 0.5)
                    if not hasVisitedTab(state.visitedTabXs, px, gsx) then
                        state.visitedTabXs[#state.visitedTabXs + 1] = px
                        state.tabSwitches = state.tabSwitches + 1
                        if tracker then
                            tracker.tapMatch(r, anchors, tabName, px, py, m, delayMs + 700)
                        else
                            local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                            r.tap(px + ox * sx, py + oy * sy, { raw = true, anchor = tabName, label = tabName, afterMs = delayMs + 700 })
                        end
                        r.resetStagnation()
                        r.trace("event_claim_switch_tab", { anchor = tabName, tabSwitch = state.tabSwitches, x = px })
                        return "tab_switched", tabName
                    end
                end
            end
        end
    end

    -- 5. Bounded single left-swipe of the top event tab bar to inspect hidden right-side tabs
    -- Wave 56.82 (Ops Wave 47 / mumu2_2005): Swipe at exact observed `state.lastTabBarY` (raw device px),
    -- else aspect-aware top tab strip (`y=410` on 20:9 vs `y=282` on 16:9 / `y=141` on 720p) — NEVER `y=420`
    -- on 16:9/720p which missed the tab bar by 70px/140px and caused empty ping-pong tab re-visits!
    if opts.allowTabSwipe ~= false and not state.swipedTabs and state.tabSwitches < maxTabSwitches then
        state.swipedTabs = true
        state.visitedTabXs = {}
        local swipeY = nil
        if type(state.lastTabBarY) == "number" and state.lastTabBarY > 0 then
            local sx1 = select(1, r.mapPoint(1200, 410, "top"))
            local sx2 = select(1, r.mapPoint(300, 410, "top"))
            swipeY = state.lastTabBarY
            r.swipe(sx1, swipeY, sx2, swipeY, 350, { raw = true })
        elseif nav.isTall20x9Screen() then
            swipeY = select(2, r.mapPoint(1200, 410, "top"))
            r.swipe(1200, 410, 300, 410, 350, { attach = "top" })
        else
            swipeY = select(2, r.mapPoint(1200, 282, "top", { 1440, 2560 }))
            r.swipe(1200, 282, 300, 282, 350, { attach = "top", capture = { 1440, 2560 } })
        end
        r.sleep(650)
        r.trace("event_claim_swipe_tabs", { y = swipeY })
        return "tab_swiped", "tab_bar"
    end

    -- 6. Graceful completion / empty backoff persistence
    if state.claimed > 0 then
        if type(r.persistSet) == "function" then
            r.persistSet("event_claim_last_done_ts", os.time())
        end
        return "event_claim_done", "all_tabs_claimed"
    end

    if type(r.persistSet) == "function" then
        r.persistSet("event_claim_last_empty_ts", os.time())
    end
    local emptyBackoffSec = math.max(3600, tonumber(opts.emptyBackoffSec) or 3600)
    local targetUntil = os.time() + emptyBackoffSec
    local prevUntil = tonumber(nav.persistGet(r, "event_hub_paid_or_empty_until_ts")) or 0
    if targetUntil > prevUntil then
        nav.persistSet(r, "event_hub_paid_or_empty_until_ts", targetUntil)
    end
    return "event_claim_empty", "no_free_claims"
end

-- Exits an open Event Hub cleanly back toward City HUD.
function M.exitEventHub(r, anchors, navMod, tracker, opts)
    opts = opts or {}
    local navLib = navMod or nav
    local delayMs = (tracker and tracker.actionDelayMs) or tonumber(opts.delayMs) or 650

    if navLib.isInCity(r, anchors) and not navLib.isQuickQueueOpen(r, anchors) then
        return true, "city_hud"
    end
    if anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }) then
        if navLib.tapBackArrowOrKey(r, tracker, anchors, {
            reason = "exit_event_hub_back_arrow",
            verifiedBackArrow = true,
        }) then
            return false, "back_arrow"
        end
    end
    if navLib.tryBackOrClose(r, tracker, { anchors = anchors }) then
        return false, "try_back_or_close"
    end
    r.sleep(math.min(delayMs, 400))
    return false, "waiting"
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "event_claim"` or `"shared_event_claim"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps -> confirm clean City HUD or `HOMING_FAILED`)
--   Phase 1: `event_claim_solo_enter` (City HUD `signal_hud_events_regular_red` / `_16x9` -> Regular Events Hub)
--   Phase 2: `event_claim_solo_act` (`M.stepClaim(..., { commit = true })`)
--   Phase 3: `event_claim_homing_exit` (mandatory Post-Homing to clean City HUD -> `SUCC_EXIT`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10

    local sHoming = "homing_to_city"
    local sEnter = "event_claim_solo_enter"
    local sAct = "event_claim_solo_act"
    local sExit = "event_claim_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        enterTries = 0,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
        claim = {
            claimed = 0,
            chestClaims = 0,
            tabSwitches = 0,
            swipedTabs = false,
            visitedTabXs = {},
            startedAt = nil,
        },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.enterTries = 0
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
        st.claim.claimed = 0
        st.claim.chestClaims = 0
        st.claim.tabSwitches = 0
        st.claim.swipedTabs = false
        st.claim.visitedTabXs = {}
        st.claim.startedAt = nil
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.enterTries = 0
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("event_claim_pre_homing_city", { phase = "phase0" })
            end
            r.trace("event_claim_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("event_claim_homing_failed", { steps = st.homingSteps })
            r.fail("HOMING_FAILED")
            return
        end

        local _, exitTag = M.exitEventHub(r, anchors, nav, tracker, { delayMs = delay })
        -- Wave 56.44 (ISS-6db8ca02): Arrowless fullscreen splash (e.g. `雇佣队列 [试用15分钟]`, no `<` & no `×`) ->
        -- after >=1 idle round off City/World HUD, press Android hardware Back without touching any splash CTA!
        if exitTag == "waiting" and not nav.isOnCityOrWorldHud(r, anchors) then
            st.homingIdleSteps = st.homingIdleSteps + 1
            if st.homingIdleSteps >= 1 then
                r.key("back", { afterMs = delay + 550 })
                r.resetStagnation()
                r.trace("homing_key_back_fallback", { steps = st.homingSteps, phase = "pre_homing" })
            end
        else
            st.homingIdleSteps = 0
        end
    end)

    -- Phase 1: Entry Driver -> enter Regular Events Hub from City HUD.
    rt.state(sEnter, function(r)
        if M.isEventHubScreen(r, anchors) then
            st.waitTicks = 0
            st.claim.startedAt = os.time()
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("event_claim_hub_entered", {})
            end
            return sAct
        end

        local hasEntry, entryAnchor = M.hasEventHudEntry(r, anchors)
        if hasEntry and entryAnchor and st.enterTries < 2 then
            if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 750 }) then
                st.enterTries = st.enterTries + 1
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("event_claim_enter_regular_events", { anchor = entryAnchor })
                return sAct
            end
        end

        if nav.isInCity(r, anchors) then
            st.outcome = "event_claim_empty"
            if type(r.persistSet) == "function" then
                r.persistSet("event_claim_last_empty_ts", os.time())
            end
            r.trace("event_claim_empty", { reason = "no_red_dot_on_hud" })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "event_claim_empty"
            r.trace("event_claim_empty", { reason = "entry_wait_timeout" })
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 2: Shared Event Claimer execution (`commit = true` -> dryCommit intercepts safely!).
    rt.state(sAct, function(r)
        if M.isEventHubScreen(r, anchors)
            or (anchors.prompt_tap_to_exit and r.exists("prompt_tap_to_exit", { quiet = true }))
            or (anchors.banner_chapter_reward and r.exists("banner_chapter_reward", { quiet = true }))
            or select(1, M.isPaidPassHazardPresent(r, anchors, opts)) then
            st.waitTicks = 0
            local status, detail = M.stepClaim(r, anchors, st.claim, {
                tracker = tracker,
                commit = true,
                delayMs = delay,
                maxClaims = tonumber(opts.maxEventClaims) or 12,
                maxTabSwitches = tonumber(opts.maxTabSwitches) or 4,
                maxDurationSec = tonumber(opts.maxDurationSec) or 45,
                freeColumnMaxX = opts.freeColumnMaxX,
                paidHazardRects = opts.paidHazardRects,
                allowTabSwipe = opts.allowTabSwipe,
                labelPrefix = "event_claim_solo",
            })

            if status == "dry_commit" then
                st.outcome = "dry_commit"
                st.exitSteps = 0
                return sExit
            elseif status == "paid_hazard_skipped" then
                st.outcome = "paid_hazard_skipped"
                st.exitSteps = 0
                return sExit
            elseif status == "event_claim_done" or status == "event_claim_empty" then
                st.outcome = status
                r.trace(status, { claimed = st.claim.claimed, tabSwitches = st.claim.tabSwitches, detail = detail })
                st.exitSteps = 0
                return sExit
            end
            return
        end

        if nav.isInCity(r, anchors) then
            st.outcome = st.claim.claimed > 0 and "event_claim_done" or "event_claim_empty"
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = st.claim.claimed > 0 and "event_claim_done" or "event_claim_empty"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> mandatory return to clean City HUD (0 residual modals) before SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            local claimedCount = st.claim.claimed
            local tabCount = st.claim.tabSwitches
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("event_claim_post_homing_city", { outcome = finalOutcome, claimed = claimedCount })
            end
            r.trace("event_claim_solo_done", {
                outcome = finalOutcome,
                claimed = claimedCount,
                tabSwitches = tabCount,
            })
            resetSoloState()
            r.succeed("event_claim_solo_complete")
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("event_claim_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        local _, exitTag = M.exitEventHub(r, anchors, nav, tracker, { delayMs = delay })
        if exitTag == "waiting" and not nav.isOnCityOrWorldHud(r, anchors) then
            st.exitIdleSteps = st.exitIdleSteps + 1
            if st.exitIdleSteps >= 1 then
                r.key("back", { afterMs = delay + 550 })
                r.resetStagnation()
                r.trace("homing_key_back_fallback", { steps = st.exitSteps, phase = "post_homing" })
            end
        else
            st.exitIdleSteps = 0
        end
    end)

    return sHoming
end

return M
