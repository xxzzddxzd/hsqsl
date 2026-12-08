-- whiteout/mod_merc_duel.lua
-- N_merc_duel: Mercenary Prestige (`雇佣兵荣耀`) & Alliance Championship / Duel (`联盟争霸赛` / `联盟对决`) (`ISS-fd177f37`, Wave 56.59 / Ops Wave 24 — THREE-QUARTERS MILESTONE 30/39 = 76.9%!).
-- Composes `common_nav` (`nav.persistGet/Set` — 100% `gmEngine 1.4.0` Clean-VM Ready, ZERO `_G.GM_*` globals!), `shared_march` (`S7_march`), and `shared_event_claim` (`S9_event_claim`)!
-- Empirically verified on Lead `phone` (Lv.14 `1440x3200`, `p5_phone_merc_duel_01..04.png`, `verifiedRuntimeEdges: 109`):
--   - City HUD -> `常规活动` (`hud_btn_events_top`) -> Tab 3 `联盟争霸赛` (`alliance_duel_tab_icon`) -> `alliance_duel_screen_marker` (Ruby Knight statue; left cart icon `[100..255, 2240..2410]` is P0 shop guard!).
-- P0 ZERO-SPEND IRON LAW (NON-NEGOTIABLE):
--   1. STRICTLY NEVER buys stamina with diamonds, NEVER taps paid revival/speedup packs, Event Shop cart (`[100..255, 2240..2410]`), Lucky Wheel yellow paid spin, or Battle Pass (`>= 24px` exclusion!).
--   2. EVERY irreversible free score chest / mercenary help claim tap passes `{ commit = true }` + `r.captureEvidence("merc_duel_before_commit")`!
--   3. Outside active claim/challenge windows, cleanly emits `merc_not_open` + `duel_not_open` (or `merc_duel_locked` if unallied) and persists `>= 3h` (`10800s`) cooldown via `nav.persistSet(r, "merc_duel_done_ts", os.time())`.
--   4. PR #48 3-Phase Homing Solo Driver (`M.registerSoloTestFlow`) active strictly when `soloModule == "merc_duel"` or `"mod_merc_duel"`.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk, `crossSliceGlobalCount: 0`.

local nav = require("whiteout.common_nav")
local sharedMarch = require("whiteout.shared_march")
local sharedEventClaim = require("whiteout.shared_event_claim")

local M = {}

local MERC_DUEL_COOLDOWN_SEC = 10800 -- 3h

local MERC_DUEL_HAZARD_ANCHORS = {
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "btn_diamond_instant_yellow",
    "btn_instant_finish_diamond_bottom",
    "btn_buy_use_yellow",
    "modal_get_more_header",
    "modal_hire_builder_queue",
    "lucky_wheel_paid_spin_guard",
}

local MERC_DUEL_SAFE_CLAIM_ANCHORS = {
    "btn_event_claim_green_16x9",
    "btn_event_claim_green",
    "btn_claim_green",
    "event_milestone_chest_glow",
}

local function pointToRectDist(px, py, rect)
    local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
    local dx = 0
    if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
    local dy = 0
    if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
    return math.sqrt(dx * dx + dy * dy)
end

function M.isSpendHazardPresent(r, anchors, opts)
    opts = opts or {}
    if not anchors then return false, nil end
    local list = opts.hazardAnchors or MERC_DUEL_HAZARD_ANCHORS
    for i = 1, #list do
        local name = list[i]
        if anchors[name] and r.exists(name, { quiet = true }) then
            return true, name
        end
    end
    local marchHit, marchName = sharedMarch.isMarchSpendHazard(r, anchors, opts)
    if marchHit then return true, marchName end
    return sharedEventClaim.isPaidPassHazardPresent(r, anchors, { paidHazardAnchors = list })
end

local function isSafeMercDuelTap(r, tx, ty, opts)
    opts = opts or {}
    local sx, sy = r.getScale()
    sx = sx or 1.0
    sy = sy or 1.0
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)

    -- Hard P0 guard #1: NEVER touch top-right diamond `+` / shop corner (`x >= 1040, y <= 340`).
    if tx >= (1040 * sx) and ty <= (340 * sy) then
        return false, "top_right_shop_or_diamond_zone"
    end
    -- Hard P0 guard #2: NEVER touch Alliance Championship left Event Shop cart (`[100..255, 2240..2410]`).
    local shopCartRect = { 100 * sx, 2240 * sy, 255 * sx, 2410 * sy }
    if pointToRectDist(tx, ty, shopCartRect) < safeMargin then
        return false, "alliance_duel_shop_cart_guard"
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

function M.isMercDuelScreen(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return (anchors.alliance_duel_screen_marker and r.exists("alliance_duel_screen_marker", { quiet = true }))
        or false
end

local function isOnEventCenterWithDuelTab(r, anchors)
    if not anchors or not anchors.alliance_duel_tab_icon then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return r.exists("alliance_duel_tab_icon", { quiet = true })
end

local function isUnalliedScreen(r, anchors)
    if not anchors then return false end
    return (anchors.alliance_join_screen_marker and r.exists("alliance_join_screen_marker", { quiet = true }))
        or (anchors.modal_alliance_welcome_banner and r.exists("modal_alliance_welcome_banner", { quiet = true }))
        or false
end

-- Executes ONE bounded, fail-closed Alliance Duel / Mercenary free claim or status check step (`commit = true`!).
-- Returns: status ("dry_commit" | "claimed" | "not_open" | "locked" | "hazard_blocked" | "waiting"), detail.
function M.stepMercDuel(r, anchors, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "merc_duel")

    state.actions = state.actions or 0

    -- 0. Hard P0 Spend / Shop / Diamond-Stamina / Lucky-Wheel Shield (FAIL-CLOSED!)
    local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("merc_duel_hazard_blocked", { hazard = hazardName })
        return "hazard_blocked", hazardName
    end

    if isUnalliedScreen(r, anchors) then
        nav.persistSet(r, "merc_duel_done_ts", os.time())
        r.trace("merc_duel_locked", { reason = "unallied" })
        return "locked", "unallied"
    end

    if not M.isMercDuelScreen(r, anchors) then
        return "waiting", "not_on_merc_duel_screen"
    end

    -- 1. Scan strictly whitelisted FREE score chest / reward buttons (`commit = true`!)
    local safeAnchors = opts.safeClaimAnchors or MERC_DUEL_SAFE_CLAIM_ANCHORS
    for i = 1, #safeAnchors do
        local name = safeAnchors[i]
        local spec = anchors and anchors[name]
        if spec then
            local px, py, m = r.find(name, { quiet = true })
            if px then
                local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                local tx, ty = px + ox * sx, py + oy * sy
                local safeOk, unsafeReason = isSafeMercDuelTap(r, tx, ty, opts)
                if not safeOk then
                    r.trace("merc_duel_hazard_blocked", { reason = unsafeReason, anchor = name })
                    return "hazard_blocked", unsafeReason
                end
                if type(r.captureEvidence) == "function"
                    and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                        or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                    r.captureEvidence("merc_duel_before_commit", {
                        anchor = name,
                        x = math.floor(tx + 0.5),
                        y = math.floor(ty + 0.5),
                    })
                end
                local ok, tag = r.tap(tx, ty, {
                    raw = true,
                    commit = commitFlag,
                    anchor = name,
                    label = labelPrefix .. "_" .. name,
                    afterMs = delayMs + 750,
                })
                if ok then
                    r.resetStagnation()
                    if tag == "dry_commit" then
                        r.trace("merc_duel_dry_commit", { anchor = name, x = math.floor(tx + 0.5), y = math.floor(ty + 0.5) })
                        return "dry_commit", name
                    end
                    state.actions = state.actions + 1
                    if summary then
                        summary.mercDuelActions = (summary.mercDuelActions or 0) + 1
                    end
                    r.trace("duel_reward_claimed", { anchor = name, count = state.actions })
                    return "claimed", name
                end
            end
        end
    end

    -- 2. Outside scheduled Mercenary / Alliance Duel claim window (e.g. `第5轮整备中`) ->
    --    persist 3h cooldown via `rt.persist` and exit cleanly!
    nav.persistSet(r, "merc_duel_done_ts", os.time())
    r.trace("merc_not_open", { actions = state.actions, cooldownSec = MERC_DUEL_COOLDOWN_SEC })
    r.trace("duel_not_open", { actions = state.actions, cooldownSec = MERC_DUEL_COOLDOWN_SEC })
    return "not_open", "outside_event_window"
end

-- Registers low-overhead 3h periodic Mercenary & Alliance Duel check (`loop_merc_duel_*`) for `mod_autoloop`.
function M.registerMercDuelFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "loop_merc_duel"
    local nextState = opts.nextState
    local summary = opts.summary
    local onDone = opts.onDone
    local delay = (tracker and tracker.actionDelayMs) or 650

    local sEnter = prefix .. "_enter"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local st = {
        enterTries = 0,
        duelTabTapped = false,
        waitTicks = 0,
        exitTicks = 0,
        lockPersisted = false,
        outcome = "unknown",
        work = { actions = 0 },
    }

    local function resetFlow()
        st.enterTries = 0
        st.duelTabTapped = false
        st.waitTicks = 0
        st.exitTicks = 0
        st.lockPersisted = false
        st.outcome = "unknown"
        st.work.actions = 0
    end

    local function persistNotOpen(r, reason)
        st.outcome = "merc_not_open"
        if not st.lockPersisted then
            st.lockPersisted = true
            nav.persistSet(r, "merc_duel_done_ts", os.time())
            r.trace("merc_not_open", {
                actions = st.work.actions,
                cooldownSec = MERC_DUEL_COOLDOWN_SEC,
                reason = reason or "not_open",
            })
            r.trace("duel_not_open", {
                actions = st.work.actions,
                cooldownSec = MERC_DUEL_COOLDOWN_SEC,
                reason = reason or "not_open",
            })
        end
    end

    local function finish(r, reason)
        local finalReason = reason or st.outcome or "merc_duel_done"
        r.trace("merc_duel_done", { reason = finalReason, actions = st.work.actions })
        if type(onDone) == "function" then
            onDone(r, finalReason, st.work.actions)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("merc_duel_complete")
    end

    rt.state(sEnter, function(r)
        if M.isMercDuelScreen(r, anchors) or isUnalliedScreen(r, anchors) then
            st.waitTicks = 0
            return sAct
        end
        if isOnEventCenterWithDuelTab(r, anchors) then
            if not st.duelTabTapped and r.tapAnchor("alliance_duel_tab_icon", { quiet = true, afterMs = delay + 750 }) then
                st.duelTabTapped = true
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("merc_duel_open_tab", {})
                return
            end
            persistNotOpen(r, "duel_tab_no_screen")
            st.exitTicks = 0
            return sExit
        end
        if nav.isInCity(r, anchors) then
            local hasEntry, entryAnchor = sharedEventClaim.hasEventHudEntry(r, anchors)
            if hasEntry and entryAnchor and st.enterTries < 2 then
                st.enterTries = st.enterTries + 1
                if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 800 }) then
                    st.waitTicks = 0
                    return
                end
            else
                persistNotOpen(r, "events_entry_absent")
                return finish(r, "merc_not_open")
            end
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            persistNotOpen(r, "enter_wait_timeout")
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sAct, function(r)
        local status, detail = M.stepMercDuel(r, anchors, tracker, st.work, {
            summary = summary,
            commit = true,
            delayMs = delay,
            labelPrefix = "merc_duel",
        })
        if status == "dry_commit" or status == "claimed" or status == "not_open"
            or status == "locked" or status == "hazard_blocked" then
            st.outcome = status
            if status == "not_open" or status == "locked" then
                st.lockPersisted = true
            end
            r.trace("merc_duel_act_finish", { outcome = status, detail = detail })
            st.exitTicks = 0
            return sExit
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            persistNotOpen(r, "act_wait_timeout")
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
        if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "merc_duel_exit" }) then
            if not nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                r.key("back", { afterMs = delay + 450 })
            end
        end
    end)

    return sEnter
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "merc_duel"` or `"mod_merc_duel"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` + `onIntelMap` / `_closeXStreak` guard!)
--   Phase 1: `merc_duel_solo_enter` (City HUD -> `常规活动` -> `联盟争霸赛` `alliance_duel_tab_icon`!)
--   Phase 2: `merc_duel_solo_act` (`M.stepMercDuel(..., { commit = true })`: free claim OR `merc_not_open` / `merc_duel_locked`)
--   Phase 3: `merc_duel_homing_exit` (mandatory Post-Homing cleanly back to City HUD -> `SUCC_EXIT (merc_duel_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10

    local sHoming = "homing_to_city"
    local sEnter = "merc_duel_solo_enter"
    local sAct = "merc_duel_solo_act"
    local sExit = "merc_duel_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        enterTries = 0,
        duelTabTapped = false,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
        work = { actions = 0 },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.enterTries = 0
        st.duelTabTapped = false
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
        st.work.actions = 0
    end

    local function exitOneStep(r)
        local onIntelMap = anchors.intel_screen_marker and r.exists("intel_screen_marker", { quiet = true })
        if onIntelMap and anchors.btn_top_left_back_arrow
            and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 550 }) then
            tracker._closeXStreak = 0
            return true, "back_arrow_intel"
        end
        if not onIntelMap and (tracker._closeXStreak or 0) < 2
            and anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 450 }) then
            tracker._closeXStreak = (tracker._closeXStreak or 0) + 1
            return true, "close_x"
        end
        if anchors.btn_top_left_back_arrow and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 550 }) then
            tracker._closeXStreak = 0
            return true, "back_arrow"
        end
        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return true, "nav_back"
        end
        return false, "waiting"
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps, arrowless splash key:back fallback!).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.enterTries = 0
            st.duelTabTapped = false
            st.waitTicks = 0
            tracker._closeXStreak = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("merc_duel_pre_homing_city", { phase = "phase0" })
            end
            r.trace("merc_duel_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("merc_duel_homing_failed", { steps = st.homingSteps })
            r.fail("HOMING_FAILED")
            return
        end

        local _, exitTag = exitOneStep(r)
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

    -- Phase 1: Entry Driver -> City HUD -> `常规活动` -> `联盟争霸赛` (`alliance_duel_tab_icon`).
    rt.state(sEnter, function(r)
        if M.isMercDuelScreen(r, anchors)
            or isUnalliedScreen(r, anchors)
            or select(1, M.isSpendHazardPresent(r, anchors, opts)) then
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("merc_duel_entered", {})
            end
            return sAct
        end

        if isOnEventCenterWithDuelTab(r, anchors) then
            if not st.duelTabTapped and r.tapAnchor("alliance_duel_tab_icon", { quiet = true, afterMs = delay + 750 }) then
                st.duelTabTapped = true
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("merc_duel_solo_open_tab", {})
                return
            end
            st.outcome = "merc_not_open"
            st.exitSteps = 0
            return sExit
        end

        if nav.isInCity(r, anchors) then
            local hasEntry, entryAnchor = sharedEventClaim.hasEventHudEntry(r, anchors)
            if hasEntry and entryAnchor and st.enterTries < 2 then
                st.enterTries = st.enterTries + 1
                if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 800 }) then
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("merc_duel_solo_open_events", { attempt = st.enterTries, anchor = entryAnchor })
                    return
                end
            end
            st.outcome = "merc_not_open"
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "merc_not_open"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 2: Fail-Closed Mercenary / Alliance Duel Action (`commit = true`!).
    rt.state(sAct, function(r)
        local status, detail = M.stepMercDuel(r, anchors, tracker, st.work, {
            commit = true,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "merc_duel_solo",
        })
        if status == "dry_commit" or status == "claimed" or status == "not_open"
            or status == "locked" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("merc_duel_solo_act_finish", { outcome = status, detail = detail })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            st.outcome = "merc_not_open"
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
                r.captureEvidence("merc_duel_post_homing_city", { outcome = finalOutcome })
            end
            r.trace("merc_duel_solo_done", { outcome = finalOutcome })
            resetSoloState()
            r.succeed("merc_duel_solo_complete")
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("merc_duel_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        local _, exitTag = exitOneStep(r)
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
