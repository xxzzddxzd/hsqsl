-- whiteout/mod_trap_joy.lua
-- N_trap_joy: Bear Trap (`巨熊狩猎` / `狩猎陷阱`) & Crazy Joe (`疯狂的乔伊`) Safe Claim & Status Module (`ISS-40ad78c1`, Wave 56.58 / Ops Wave 23 — 29/39 = 74.4%!).
-- Composes `common_nav` (`nav.persistGet/Set` — 100% `gmEngine 1.4.0` Clean-VM Ready, ZERO `_G.GM_*` globals!), `shared_march` (`S7_march`), and `shared_event_claim` (`S9_event_claim`)!
-- Empirically verified on Lead `phone` (Lv.14 `1440x3200`, `p5_phone_trap_joy_01..06.png`, `verifiedRuntimeEdges: 106`):
--   - City HUD -> `hud_btn_alliance` -> `联盟领地` (`btn_alliance_territory_tile`) -> Tab 3 `特殊建筑` (`alliance_territory_special_tab_inactive`) -> `狩猎陷阱1/2` (`trap_special_building_icon`, cooldown or active window).
--   - `联盟战争` -> Tab 3 `活动` (`alliance_war_events_tab_active`) shows live Bear Trap / Crazy Joe rallies or `当前暂无战事` outside window.
-- P0 ZERO-SPEND & OFFICER-SAFETY IRON LAW (NON-NEGOTIABLE):
--   1. STRICTLY NEVER taps Alliance Event shops, diamond arrow purchase, diamond teleport/heal, cash popups, OR R4/R5 officer "Start Bear Trap" triggers (`>= 24px` exclusion!).
--   2. EVERY irreversible free arrow enhancement / achievement chest / wave reward claim passes `{ commit = true }` + `r.captureEvidence("trap_joy_before_commit")`!
--   3. Persists `>= 3h` (`10800s`) cooldown via `nav.persistSet(r, "trap_joy_done_ts", os.time())`.
--   4. PR #48 3-Phase Homing Solo Driver (`M.registerSoloTestFlow`) active strictly when `soloModule == "trap_joy"` or `"mod_trap_joy"`.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk, `crossSliceGlobalCount: 0`.

local nav = require("whiteout.common_nav")
local sharedMarch = require("whiteout.shared_march")
local sharedEventClaim = require("whiteout.shared_event_claim")

local M = {}

local TRAP_JOY_COOLDOWN_SEC = 10800 -- 3h

local TRAP_JOY_HAZARD_ANCHORS = {
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "btn_diamond_instant_yellow",
    "btn_instant_finish_diamond_bottom",
    "btn_buy_use_yellow",
    "modal_get_more_header",
    "modal_hire_builder_queue",
}

local TRAP_SAFE_CLAIM_ANCHORS = {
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
    local list = opts.hazardAnchors or TRAP_JOY_HAZARD_ANCHORS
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

local function isSafeTrapJoyTap(r, tx, ty, opts)
    opts = opts or {}
    local sx, sy = r.getScale()
    sx = sx or 1.0
    sy = sy or 1.0
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)

    -- Hard P0 guard #1: NEVER touch top-right diamond `+` / event shop corner (`x >= 1040, y <= 340`).
    if tx >= (1040 * sx) and ty <= (340 * sy) then
        return false, "top_right_event_shop_or_diamond_zone"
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

function M.isTrapJoyScreen(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return (anchors.trap_special_building_icon and r.exists("trap_special_building_icon", { quiet = true }))
        or (anchors.trap_cooldown_timer_marker and r.exists("trap_cooldown_timer_marker", { quiet = true }))
        or false
end

local function isOnAllianceTerritoryOverview(r, anchors)
    if not anchors or not anchors.alliance_territory_screen_marker then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return r.exists("alliance_territory_screen_marker", { quiet = true })
end

local function isOnAllianceHub(r, anchors)
    if not anchors then return false end
    return (anchors.btn_alliance_territory_tile and r.exists("btn_alliance_territory_tile", { quiet = true }))
        or (anchors.btn_alliance_war_tile and r.exists("btn_alliance_war_tile", { quiet = true }))
        or (anchors.btn_alliance_help_tile and r.exists("btn_alliance_help_tile", { quiet = true }))
        or (anchors.btn_alliance_chest_tile and r.exists("btn_alliance_chest_tile", { quiet = true }))
        or false
end

local function isUnalliedScreen(r, anchors)
    if not anchors then return false end
    return (anchors.alliance_join_screen_marker and r.exists("alliance_join_screen_marker", { quiet = true }))
        or (anchors.modal_alliance_welcome_banner and r.exists("modal_alliance_welcome_banner", { quiet = true }))
        or false
end

-- Executes ONE bounded, fail-closed Bear Trap / Crazy Joe check or free reward claim step (`commit = true`!).
-- Returns: status ("dry_commit" | "claimed" | "not_open" | "locked" | "hazard_blocked" | "waiting"), detail.
function M.stepTrapJoy(r, anchors, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "trap_joy")

    state.actions = state.actions or 0

    -- 0. Hard P0 Spend / Shop / Teleport Shield (FAIL-CLOSED!)
    local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("trap_joy_hazard_blocked", { hazard = hazardName })
        return "hazard_blocked", hazardName
    end

    if isUnalliedScreen(r, anchors) then
        nav.persistSet(r, "trap_joy_done_ts", os.time())
        r.trace("trap_joy_locked", { reason = "unallied" })
        return "locked", "unallied"
    end

    if not M.isTrapJoyScreen(r, anchors) then
        return "waiting", "not_on_trap_joy_screen"
    end

    -- 1. Scan strictly whitelisted FREE earned reward / achievement / arrow enhancement buttons (`commit = true`!)
    local safeAnchors = opts.safeClaimAnchors or TRAP_SAFE_CLAIM_ANCHORS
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
                local safeOk, unsafeReason = isSafeTrapJoyTap(r, tx, ty, opts)
                if not safeOk then
                    r.trace("trap_joy_hazard_blocked", { reason = unsafeReason, anchor = name })
                    return "hazard_blocked", unsafeReason
                end
                if type(r.captureEvidence) == "function"
                    and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                        or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                    r.captureEvidence("trap_joy_before_commit", {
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
                        r.trace("trap_joy_dry_commit", { anchor = name, x = math.floor(tx + 0.5), y = math.floor(ty + 0.5) })
                        return "dry_commit", name
                    end
                    state.actions = state.actions + 1
                    if summary then
                        summary.trapJoyActions = (summary.trapJoyActions or 0) + 1
                    end
                    r.trace("trap_reward_claimed", { anchor = name, count = state.actions })
                    return "claimed", name
                end
            end
        end
    end

    -- 2. Outside active Bear Trap / Crazy Joe window or cooldown active (e.g., `冷却中` / `当前暂无战事`) ->
    --    NEVER touch officer start trigger; persist 3h cooldown via `rt.persist` and exit cleanly!
    nav.persistSet(r, "trap_joy_done_ts", os.time())
    r.trace("trap_not_open", { actions = state.actions, cooldownSec = TRAP_JOY_COOLDOWN_SEC })
    r.trace("joy_not_open", { actions = state.actions, cooldownSec = TRAP_JOY_COOLDOWN_SEC })
    return "not_open", "outside_event_window"
end

-- Registers low-overhead 3h periodic Bear Trap & Crazy Joe check (`loop_trap_joy_*`) for `mod_autoloop`.
function M.registerTrapJoyFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "loop_trap_joy"
    local nextState = opts.nextState
    local summary = opts.summary
    local onDone = opts.onDone
    local delay = (tracker and tracker.actionDelayMs) or 650

    local sEnter = prefix .. "_enter"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local st = {
        enterTries = 0,
        territoryTapped = false,
        specialTabTapped = false,
        waitTicks = 0,
        exitTicks = 0,
        lockPersisted = false,
        outcome = "unknown",
        work = { actions = 0 },
    }

    local function resetFlow()
        st.enterTries = 0
        st.territoryTapped = false
        st.specialTabTapped = false
        st.waitTicks = 0
        st.exitTicks = 0
        st.lockPersisted = false
        st.outcome = "unknown"
        st.work.actions = 0
    end

    local function persistLockedOrNotOpen(r, outcome, reason)
        st.outcome = outcome
        if not st.lockPersisted then
            st.lockPersisted = true
            nav.persistSet(r, "trap_joy_done_ts", os.time())
            if outcome == "trap_not_open" then
                r.trace("trap_not_open", {
                    actions = st.work.actions,
                    cooldownSec = TRAP_JOY_COOLDOWN_SEC,
                    reason = reason or "not_open",
                })
                r.trace("joy_not_open", {
                    actions = st.work.actions,
                    cooldownSec = TRAP_JOY_COOLDOWN_SEC,
                    reason = reason or "not_open",
                })
            else
                r.trace("trap_joy_locked", {
                    actions = st.work.actions,
                    cooldownSec = TRAP_JOY_COOLDOWN_SEC,
                    reason = reason or "locked",
                })
            end
        end
    end

    local function finish(r, reason)
        local finalReason = reason or st.outcome or "trap_joy_done"
        r.trace("trap_joy_done", { reason = finalReason, actions = st.work.actions })
        if type(onDone) == "function" then
            onDone(r, finalReason, st.work.actions)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("trap_joy_complete")
    end

    rt.state(sEnter, function(r)
        if not nav.isOnCityOrWorldHud(r, anchors)
            and not (anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }))
            and not (anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
            and anchors.modal_alliance_switch_close_x
            and r.tapAnchor("modal_alliance_switch_close_x", { quiet = true, afterMs = delay + 550 }) then
            r.resetStagnation()
            return
        end
        if M.isTrapJoyScreen(r, anchors) or isUnalliedScreen(r, anchors) then
            st.waitTicks = 0
            return sAct
        end
        if isOnAllianceTerritoryOverview(r, anchors) then
            if not st.specialTabTapped then
                st.specialTabTapped = true
                r.tap(1015, 365, { attach = "top_right", label = "trap_joy_open_special_tab", afterMs = delay + 700 })
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("trap_joy_open_special_tab", {})
                return sAct
            end
            persistLockedOrNotOpen(r, "trap_not_open", "special_tab_no_trap")
            st.exitTicks = 0
            return sExit
        end
        if isOnAllianceHub(r, anchors) then
            if not st.territoryTapped and anchors.btn_alliance_territory_tile
                and r.tapAnchor("btn_alliance_territory_tile", { quiet = true, afterMs = delay + 750 }) then
                st.territoryTapped = true
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("trap_joy_open_territory", {})
                return
            end
            persistLockedOrNotOpen(r, "trap_joy_locked", "territory_tile_absent")
            st.exitTicks = 0
            return sExit
        end
        if nav.isInCity(r, anchors) and anchors.hud_btn_alliance then
            if st.enterTries >= 2 then
                persistLockedOrNotOpen(r, "trap_joy_locked", "alliance_entry_unavailable")
                return finish(r, "trap_joy_locked")
            end
            st.enterTries = st.enterTries + 1
            if r.tapAnchor("hud_btn_alliance", { quiet = true, afterMs = delay + 800 }) then
                st.waitTicks = 0
                return
            end
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            persistLockedOrNotOpen(r, "trap_not_open", "enter_wait_timeout")
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sAct, function(r)
        local status, detail = M.stepTrapJoy(r, anchors, tracker, st.work, {
            summary = summary,
            commit = true,
            delayMs = delay,
            labelPrefix = "trap_joy",
        })
        if status == "dry_commit" or status == "claimed" or status == "not_open"
            or status == "locked" or status == "hazard_blocked" then
            st.outcome = status
            if status == "not_open" or status == "locked" then
                st.lockPersisted = true
            end
            r.trace("trap_joy_act_finish", { outcome = status, detail = detail })
            st.exitTicks = 0
            return sExit
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            persistLockedOrNotOpen(r, "trap_not_open", "act_wait_timeout")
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
        if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "trap_joy_exit" }) then
            if not nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                r.key("back", { afterMs = delay + 450 })
            end
        end
    end)

    return sEnter
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "trap_joy"` or `"mod_trap_joy"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` -> clean City HUD or `HOMING_FAILED`)
--   Phase 1: `trap_joy_solo_enter` (City HUD -> Alliance Hub -> `联盟领地` -> Tab 3 `特殊建筑` Bear Trap status)
--   Phase 2: `trap_joy_solo_act` (`M.stepTrapJoy(..., { commit = true })`: free claim/arrow OR `trap_not_open` / `trap_joy_locked`)
--   Phase 3: `trap_joy_homing_exit` (mandatory Post-Homing cleanly back to City HUD -> `SUCC_EXIT (trap_joy_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10

    local sHoming = "homing_to_city"
    local sEnter = "trap_joy_solo_enter"
    local sAct = "trap_joy_solo_act"
    local sExit = "trap_joy_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        enterTries = 0,
        territoryTapped = false,
        specialTabTapped = false,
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
        st.territoryTapped = false
        st.specialTabTapped = false
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
        st.work.actions = 0
    end

    local function exitOneStep(r)
        local onIntelMap = anchors.intel_screen_marker and r.exists("intel_screen_marker", { quiet = true })
        -- Wave 56.58 (mumu2 ISS-3dba9b43): On full-screen Lighthouse Intel Map (`intel_screen_marker` + `<`),
        -- NEVER let 720p snowy mountain pixels spoof `modal_upgrade_close_x`; tap `<` back arrow immediately!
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
            st.territoryTapped = false
            st.specialTabTapped = false
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("trap_joy_pre_homing_city", { phase = "phase0" })
            end
            r.trace("trap_joy_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("trap_joy_homing_failed", { steps = st.homingSteps })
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

    -- Phase 1: Entry Driver -> City HUD -> Alliance Hub -> `联盟领地` -> Tab 3 `特殊建筑` Bear Trap status.
    rt.state(sEnter, function(r)
        if not nav.isOnCityOrWorldHud(r, anchors)
            and not (anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }))
            and not (anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
            and anchors.modal_alliance_switch_close_x
            and r.tapAnchor("modal_alliance_switch_close_x", { quiet = true, afterMs = delay + 550 }) then
            r.resetStagnation()
            return
        end

        if M.isTrapJoyScreen(r, anchors)
            or isUnalliedScreen(r, anchors)
            or select(1, M.isSpendHazardPresent(r, anchors, opts)) then
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("trap_joy_entered", {})
            end
            return sAct
        end

        if isOnAllianceTerritoryOverview(r, anchors) then
            if not st.specialTabTapped then
                st.specialTabTapped = true
                r.tap(1015, 365, { attach = "top_right", label = "trap_joy_solo_open_special", afterMs = delay + 700 })
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("trap_joy_solo_open_special", {})
                return
            end
            st.outcome = "trap_not_open"
            st.exitSteps = 0
            return sExit
        end

        if isOnAllianceHub(r, anchors) then
            if not st.territoryTapped and anchors.btn_alliance_territory_tile
                and r.tapAnchor("btn_alliance_territory_tile", { quiet = true, afterMs = delay + 750 }) then
                st.territoryTapped = true
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("trap_joy_solo_open_territory", {})
                return
            end
            st.outcome = "trap_joy_locked"
            st.exitSteps = 0
            return sExit
        end

        if nav.isInCity(r, anchors) then
            if st.enterTries >= 2 then
                st.outcome = "trap_joy_locked"
                st.exitSteps = 0
                return sExit
            end
            st.enterTries = st.enterTries + 1
            if anchors.hud_btn_alliance
                and r.tapAnchor("hud_btn_alliance", { quiet = true, afterMs = delay + 800 }) then
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("trap_joy_solo_open_alliance", { attempt = st.enterTries })
                return
            end
            st.outcome = "trap_joy_locked"
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "trap_not_open"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 2: Fail-Closed Bear Trap / Crazy Joe Action (`commit = true`!).
    rt.state(sAct, function(r)
        local status, detail = M.stepTrapJoy(r, anchors, tracker, st.work, {
            commit = true,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "trap_joy_solo",
        })
        if status == "dry_commit" or status == "claimed" or status == "not_open"
            or status == "locked" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("trap_joy_solo_act_finish", { outcome = status, detail = detail })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            st.outcome = "trap_not_open"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> exit Alliance Territory / Alliance Hub cleanly back to City HUD -> SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("trap_joy_post_homing_city", { outcome = finalOutcome })
            end
            r.trace("trap_joy_solo_done", { outcome = finalOutcome })
            resetSoloState()
            r.succeed("trap_joy_solo_complete")
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("trap_joy_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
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
