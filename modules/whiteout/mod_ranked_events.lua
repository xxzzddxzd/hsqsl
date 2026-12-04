-- whiteout/mod_ranked_events.lua
-- N_ranked_events: Periodic Ranked Events, SvS/Most Lords Milestones & Lucky Wheel Free Claim (`ISS-4baea864`, Wave 56.53 / Ops Wave 18).
-- Composes Col 0 shared leaf `shared_event_claim.lua` (`S9_event_claim`)!
-- Empirically verified on Lead `phone` (Lv.14 `1440x3200`, `p5_phone_ranked_events_01..05.png`):
--   - Regular Events Hub (`常规活动` -> `最强王国` SvS personal/alliance milestone chests + `幸运大转盘` Lucky Wheel).
--   - On `幸运大转盘`, yellow `转动1次 [🪙 1]` / `转动10次 [🪙 9]` (`hazard_turntable_paid_spin_yellow`) are P0 spend traps when 0 Lucky Coins!
-- P0 ZERO-SPEND IRON LAW (NON-NEGOTIABLE):
--   1. STRICTLY skips top-right Cash Top-Up (`储值`), Value Packs (`超值活动`), `宝石大师礼包`, `首充`, locked right-column Battle Pass,
--      `最强王国` top-right shop cart, `幸运币补给` supply shop, and yellow paid Lucky Wheel spin buttons (`>= 24px` exclusion!).
--   2. EVERY irreversible milestone / chest claim tap passes `{ commit = true }` + `r.captureEvidence("ranked_events_before_commit")`!
--   3. Persists `>= 3h` (`10800s`) cooldown via `nav.persistSet(r, "ranked_events_done_ts", os.time())` once all active milestones are claimed or none are active.
--   4. PR #48 3-Phase Homing Solo Driver (`M.registerSoloTestFlow`) active strictly when `soloModule == "ranked_events"` or `"mod_ranked_events"`.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk.

local nav = require("whiteout.common_nav")
local sharedEventClaim = require("whiteout.shared_event_claim")

local M = {}

local RANKED_EVENTS_COOLDOWN_SEC = 10800 -- 3h

local RANKED_CLAIM_ANCHORS = {
    "btn_event_claim_green_16x9",
    "btn_event_claim_green",
    "btn_claim_green",
    "btn_mission_claim_green",
}

local RANKED_CHEST_ANCHORS = {
    "event_milestone_chest_glow",
}

local RANKED_TAB_ANCHORS = {
    "event_tab_inactive_red_dot",
    "event_tab_inactive_red_dot_16x9",
}

local RANKED_PAID_HAZARD_ANCHORS = {
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "btn_diamond_instant_yellow",
    "btn_instant_finish_diamond_bottom",
    "modal_get_more_header",
    "modal_hire_builder_queue",
    -- Note: dedicated `btn_buy_use_yellow` anchor requires live-device `anchor_extract`;
    -- covered today by `btn_diamond_instant_yellow` + `modal_get_more_header` + geometric guards.
}

-- Static P0 exclusion rectangles (1440x3200 baseline, attach-tagged for 20:9 / 16:9 / 720p cross-res mapping!)
-- covering top-right diamond +, SvS shop cart, Lucky Wheel paid supply chest, and bottom yellow paid spin bar!
local DEFAULT_RANKED_HAZARD_RECTS = {
    { 1040, 10, 1440, 260, "top_right" },  -- top-right diamond + top-up
    { 1210, 670, 1410, 840, "top_right" }, -- SvS top-right shop cart
    { 60, 760, 290, 990, "top_left" },     -- Lucky Wheel paid coin supply chest
    { 90, 2935, 1350, 3160, "bottom" },    -- Lucky Wheel bottom yellow paid spin buttons
}

function M.isRankedEventScreen(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return sharedEventClaim.isEventHubScreen(r, anchors)
        or (anchors.ranked_event_svs_stage_marker and r.exists("ranked_event_svs_stage_marker", { quiet = true }))
        or (anchors.ranked_event_turntable_marker and r.exists("ranked_event_turntable_marker", { quiet = true }))
        or false
end

function M.isTurntablePaidSpinPresent(r, anchors)
    if not anchors then return false end
    return (anchors.hazard_turntable_paid_spin_yellow
        and r.exists("hazard_turntable_paid_spin_yellow", { quiet = true })) == true
end

local function mergeHazardRects(extraRects)
    local out = {}
    for i = 1, #DEFAULT_RANKED_HAZARD_RECTS do
        out[#out + 1] = DEFAULT_RANKED_HAZARD_RECTS[i]
    end
    if type(extraRects) == "table" then
        for i = 1, #extraRects do
            out[#out + 1] = extraRects[i]
        end
    end
    return out
end

-- Executes ONE bounded, fail-closed Ranked Events claim step (composing `shared_event_claim`!).
-- Returns: status ("dry_commit" | "claimed" | "claimed_chest" | "switched_tab" | "paid_tab_skipped" | "all_claimed" | "hazard_blocked" | "waiting"), detail.
function M.stepRankedEventClaim(r, anchors, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or 650
    local maxClaims = tonumber(opts.maxClaims) or 10
    local maxChestClaims = tonumber(opts.maxChestClaims) or 6
    local maxTabSwitches = tonumber(opts.maxTabSwitches) or 5
    local labelPrefix = tostring(opts.labelPrefix or "ranked_events")

    state.claimed = state.claimed or state.claims or 0
    state.claims = state.claimed
    state.chestClaims = state.chestClaims or 0
    state.tabSwitches = state.tabSwitches or 0
    state.paidTabsSkipped = state.paidTabsSkipped or 0

    -- 0. Hard P0 Cash/Diamond/Paid-Pass Shield via `shared_event_claim` (FAIL-CLOSED!)
    local hazardHit, hazardName = sharedEventClaim.isPaidPassHazardPresent(r, anchors, {
        paidHazardAnchors = opts.paidHazardAnchors or RANKED_PAID_HAZARD_ANCHORS,
    })
    if hazardHit then
        r.trace("ranked_events_paid_tab_skipped", { reason = hazardName, claimed = state.claimed })
        return "hazard_blocked", hazardName
    end

    -- 1. P0 Lucky Wheel Paid-Spin Guard (`hazard_turntable_paid_spin_yellow`):
    --    When on `幸运大转盘` with yellow `转动1次 [🪙 1]` (0 free spins), NEVER spin — skip past to another red-dot tab or finish!
    if M.isTurntablePaidSpinPresent(r, anchors) then
        state.paidTabsSkipped = state.paidTabsSkipped + 1
        r.trace("ranked_events_paid_tab_skipped", {
            reason = "turntable_paid_spin_blocked",
            skipped = state.paidTabsSkipped,
        })
        if state.paidTabsSkipped <= 2 and state.tabSwitches < maxTabSwitches then
            for i = 1, #RANKED_TAB_ANCHORS do
                local ta = RANKED_TAB_ANCHORS[i]
                if anchors[ta] and r.tapAnchor(ta, { quiet = true, afterMs = delayMs + 600 }) then
                    state.tabSwitches = state.tabSwitches + 1
                    r.resetStagnation()
                    return "paid_tab_skipped", ta
                end
            end
        end
        return "hazard_blocked", "turntable_paid_spin_blocked"
    end

    if not M.isRankedEventScreen(r, anchors) then
        return "waiting", "not_on_ranked_events_screen"
    end

    -- 2. Delegate free green claims, glowing milestone chests, and inactive red-dot tab switching cleanly to `shared_event_claim.stepClaim`!
    local prevChestClaims = state.chestClaims or 0
    local status, detail = sharedEventClaim.stepClaim(r, anchors, state, {
        summary = summary,
        commit = commitFlag,
        delayMs = delayMs,
        maxClaims = maxClaims,
        maxChestClaims = maxChestClaims,
        maxTabSwitches = maxTabSwitches,
        claimAnchors = opts.claimAnchors or RANKED_CLAIM_ANCHORS,
        chestAnchors = opts.chestAnchors or RANKED_CHEST_ANCHORS,
        tabAnchors = opts.tabAnchors or RANKED_TAB_ANCHORS,
        paidHazardAnchors = opts.paidHazardAnchors or RANKED_PAID_HAZARD_ANCHORS,
        paidHazardRects = mergeHazardRects(opts.paidHazardRects),
        minSafeMarginPx = tonumber(opts.minSafeMarginPx) or 24,
        labelPrefix = labelPrefix,
    })
    state.claims = state.claimed or 0

    if status == "dry_commit" then
        if type(r.captureEvidence) == "function" then
            r.captureEvidence("ranked_events_before_commit", { anchor = detail })
        end
        r.trace("ranked_event_dry_commit", { anchor = detail })
        return "dry_commit", detail
    elseif status == "claimed" then
        if summary then
            summary.rankedEventClaims = (summary.rankedEventClaims or 0) + 1
        end
        if (state.chestClaims or 0) > prevChestClaims then
            r.trace("milestone_chest_claimed", {
                anchor = detail,
                count = state.chestClaims,
                claimed = state.claimed,
                total = summary and summary.rankedEventClaims or state.claimed,
            })
            return "claimed_chest", detail
        end
        r.trace("ranked_event_claimed", {
            anchor = detail,
            count = state.claimed,
            chests = state.chestClaims,
            total = summary and summary.rankedEventClaims or state.claimed,
        })
        return "claimed", detail
    elseif status == "tab_switched" or status == "tab_swiped" or status == "dismissed_banner" then
        return "switched_tab", detail
    elseif status == "paid_hazard_skipped" then
        r.trace("ranked_events_paid_tab_skipped", { reason = detail, claimed = state.claimed })
        return "hazard_blocked", detail
    elseif status == "event_claim_done" or status == "event_claim_empty" then
        nav.persistSet(r, "ranked_events_done_ts", os.time())
        if (state.claimed or 0) > 0 then
            r.trace("ranked_events_all_claimed", { claimed = state.claimed, chests = state.chestClaims })
        else
            r.trace("ranked_events_none_active", { tabSwitches = state.tabSwitches })
        end
        return "all_claimed", detail
    end

    return "waiting", detail
end

-- Registers periodic low-overhead Ranked Events & Milestones flow (`loop_ranked_events_*`, >= 3h cooldown) for `mod_autoloop`.
function M.registerRankedEventsFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "loop_ranked_events"
    local nextState = opts.nextState
    local summary = opts.summary
    local onDone = opts.onDone
    local delay = (tracker and tracker.actionDelayMs) or 650

    local sEnter = prefix .. "_enter"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local st = {
        enterTries = 0,
        waitTicks = 0,
        exitTicks = 0,
        outcome = "unknown",
        claim = { claimed = 0, claims = 0, chestClaims = 0, tabSwitches = 0, paidTabsSkipped = 0, visitedTabXs = {}, swipedTabs = false, startedAt = nil },
    }

    local function resetFlow()
        st.enterTries = 0
        st.waitTicks = 0
        st.exitTicks = 0
        st.outcome = "unknown"
        st.claim.claimed = 0
        st.claim.claims = 0
        st.claim.chestClaims = 0
        st.claim.tabSwitches = 0
        st.claim.paidTabsSkipped = 0
        st.claim.visitedTabXs = {}
        st.claim.swipedTabs = false
        st.claim.startedAt = nil
    end

    local function finish(r, reason)
        local finalReason = reason or st.outcome or "ranked_events_done"
        local total = math.max(st.claim.claimed or 0, st.claim.chestClaims or 0)
        r.trace("ranked_events_done", { reason = finalReason, claimed = total })
        if type(onDone) == "function" then
            onDone(r, finalReason, total)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("ranked_events_complete")
    end

    rt.state(sEnter, function(r)
        if M.isRankedEventScreen(r, anchors) or M.isTurntablePaidSpinPresent(r, anchors) then
            st.waitTicks = 0
            return sAct
        end
        if nav.isInCity(r, anchors) then
            local hasEntry, entryAnchor = sharedEventClaim.hasEventHudEntry(r, anchors)
            if hasEntry and entryAnchor and st.enterTries < 2 then
                st.enterTries = st.enterTries + 1
                if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 900 }) then
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("ranked_events_open_hub", { anchor = entryAnchor })
                    return
                end
            end
            nav.persistSet(r, "ranked_events_done_ts", os.time())
            r.trace("ranked_events_none_active", { reason = "no_hud_red_dot" })
            return finish(r, "ranked_events_none_active")
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sAct, function(r)
        local status, detail = M.stepRankedEventClaim(r, anchors, st.claim, {
            summary = summary,
            commit = true,
            delayMs = delay,
            maxClaims = tonumber(opts.maxRankedEventClaims) or 10,
            maxChestClaims = tonumber(opts.maxRankedChestClaims) or 6,
            maxTabSwitches = tonumber(opts.maxRankedTabSwitches) or 5,
            labelPrefix = "ranked_events",
        })
        if status == "claimed" or status == "claimed_chest" or status == "switched_tab" or status == "paid_tab_skipped" then
            st.waitTicks = 0
            return
        end
        if status == "dry_commit" or status == "all_claimed" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("ranked_events_act_finish", { outcome = status, detail = detail })
            st.exitTicks = 0
            return sExit
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            st.outcome = "ranked_events_none_active"
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            return finish(r, st.outcome)
        end
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks > 8 then
            return finish(r, st.outcome or "exit_timeout")
        end
        sharedEventClaim.exitEventHub(r, anchors, nav, tracker, { delayMs = delay })
    end)

    return sEnter
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "ranked_events"` or `"mod_ranked_events"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` -> clean City HUD or `HOMING_FAILED`)
--   Phase 1: `ranked_events_solo_enter` (City HUD -> Regular Events Hub via `shared_event_claim.hasEventHudEntry`)
--   Phase 2: `ranked_events_solo_act` (`M.stepRankedEventClaim(..., { commit = true })` with paid-spin/pass shield)
--   Phase 3: `ranked_events_homing_exit` (mandatory Post-Homing cleanly back to City HUD -> `SUCC_EXIT (ranked_events_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10

    local sHoming = "homing_to_city"
    local sEnter = "ranked_events_solo_enter"
    local sAct = "ranked_events_solo_act"
    local sExit = "ranked_events_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        enterTries = 0,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
        claim = { claimed = 0, claims = 0, chestClaims = 0, tabSwitches = 0, paidTabsSkipped = 0, visitedTabXs = {}, swipedTabs = false, startedAt = nil },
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
        st.claim.claims = 0
        st.claim.chestClaims = 0
        st.claim.tabSwitches = 0
        st.claim.paidTabsSkipped = 0
        st.claim.visitedTabXs = {}
        st.claim.swipedTabs = false
        st.claim.startedAt = nil
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps, arrowless splash key:back fallback!).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.enterTries = 0
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("ranked_events_pre_homing_city", { phase = "phase0" })
            end
            r.trace("ranked_events_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("ranked_events_homing_failed", { steps = st.homingSteps })
            r.fail("HOMING_FAILED")
            return
        end

        local _, exitTag = sharedEventClaim.exitEventHub(r, anchors, nav, tracker, { delayMs = delay })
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

    -- Phase 1: Entry Driver -> City HUD -> Regular Events Hub (`shared_event_claim.hasEventHudEntry`).
    rt.state(sEnter, function(r)
        if M.isRankedEventScreen(r, anchors)
            or M.isTurntablePaidSpinPresent(r, anchors)
            or select(1, sharedEventClaim.isPaidPassHazardPresent(r, anchors, { paidHazardAnchors = RANKED_PAID_HAZARD_ANCHORS })) then
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("ranked_events_entered", {})
            end
            return sAct
        end

        if nav.isInCity(r, anchors) then
            local hasEntry, entryAnchor = sharedEventClaim.hasEventHudEntry(r, anchors)
            if hasEntry and entryAnchor and st.enterTries < 2 then
                st.enterTries = st.enterTries + 1
                if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 900 }) then
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("ranked_events_solo_open_hub", { anchor = entryAnchor })
                    return
                end
            end
            st.outcome = "ranked_events_none_active"
            nav.persistSet(r, "ranked_events_done_ts", os.time())
            r.trace("ranked_events_none_active", { reason = "no_hud_red_dot" })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "ranked_events_none_active"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 2: Fail-Closed Ranked Event Claim (`commit = true`!).
    rt.state(sAct, function(r)
        local status, detail = M.stepRankedEventClaim(r, anchors, st.claim, {
            commit = true,
            delayMs = delay,
            maxClaims = tonumber(opts.maxRankedEventClaims) or 1,
            maxChestClaims = tonumber(opts.maxRankedChestClaims) or 1,
            maxTabSwitches = tonumber(opts.maxRankedTabSwitches) or 2,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "ranked_events_solo",
        })
        if status == "switched_tab" or status == "paid_tab_skipped" then
            st.waitTicks = 0
            return
        end
        if status == "dry_commit" or status == "claimed" or status == "claimed_chest"
            or status == "all_claimed" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("ranked_events_solo_act_finish", { outcome = status, detail = detail })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            st.outcome = "ranked_events_none_active"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> exit Event Center cleanly back to City HUD -> SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("ranked_events_post_homing_city", { outcome = finalOutcome })
            end
            r.trace("ranked_events_solo_done", { outcome = finalOutcome })
            resetSoloState()
            r.succeed("ranked_events_solo_complete")
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("ranked_events_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        local _, exitTag = sharedEventClaim.exitEventHub(r, anchors, nav, tracker, { delayMs = delay })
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
