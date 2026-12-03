-- whiteout/mod_hero_equip.lua
-- M_hero Deepening: Hero Drill Camp Resonance (`英雄特训营` / `hero_train`) & Hero Gear Wear/Enhance (`装备`, Wave 56.52 / Ops Wave 17 / ISS-1ab453ba).
-- Empirically verified on Lead `phone` (Lv.14 `1440x3200`, `p5_phone_hero_equip_01..06.png`):
--   - `特训营` (`btn_hero_drill_camp_entry`) is unlocked at Lv.14 with 4 FREE unlocked white `+` resonance slots in Row 1!
--   - `装备` tab shows padlock `🔒` (`hero_detail_tab_equip_locked`) until Furnace Lv.15 -> gracefully detects lock & persists 4h cooldown (0 hollow loops!).
-- P0 ZERO-SPEND IRON LAW (NON-NEGOTIABLE):
--   1. STRICTLY ONLY taps Row 1 FREE unlocked white `+` slots (`btn_hero_drill_empty_plus`, `y = 2320..2580`) — NEVER touches Rows 2-3
--      grey padlock 🔒 paid/locked slots (`y > 2600`) or diamond cooldown-clear!
--   2. NEVER taps 0-key Diamond Recruit, `herodevelopment` paid Star-Up Fund, Buy/Shop material refill, or yellow diamond CTAs (`>= 24px` guard!).
--   3. EVERY irreversible assign / equip / enhance tap passes `{ commit = true }` + `r.captureEvidence("hero_equip_before_commit")`!
--   4. PR #48 3-Phase Homing Solo Driver (`M.registerSoloTestFlow`) active strictly when `soloModule == "hero_equip"` or `"mod_hero_equip"`.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk.

local nav = require("whiteout.common_nav")

local M = {}

local DRILL_COOLDOWN_SEC = 14400 -- 4h
local EQUIP_COOLDOWN_SEC = 14400 -- 4h

local HERO_SPEND_HAZARDS = {
    "modal_cash_shop_header",
    "modal_first_topup_header",
    "modal_milestone_pack_close_x",
    "btn_diamond_instant_yellow",
    "btn_instant_finish_diamond_bottom",
    "btn_buy_use_yellow",
    "modal_get_more_header",
    "modal_hire_builder_queue",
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
    local list = opts.hazardAnchors or HERO_SPEND_HAZARDS
    for i = 1, #list do
        local name = list[i]
        if anchors[name] and r.exists(name, { quiet = true }) then
            return true, name
        end
    end
    return false, nil
end

local function isSafeHeroEquipTap(r, tx, ty, opts)
    opts = opts or {}
    local sx, sy = r.getScale()
    sx = sx or 1.0
    sy = sy or 1.0
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)

    -- Hard P0 guard #1: NEVER touch top-right diamond balance / `+` corner (`x >= 1040, y <= 260`).
    if tx >= (1040 * sx) and ty <= (260 * sy) then
        return false, "top_right_diamond_plus_zone"
    end
    -- Hard P0 guard #2: On Drill Camp, NEVER tap Rows 2-3 locked grey padlock 🔒 slots (`y >= 2600` @ 3200h).
    if opts.inDrillCamp and ty >= (2600 * sy) then
        return false, "drill_locked_padlock_row"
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

function M.isDrillCampScreen(r, anchors)
    if not anchors or not anchors.hero_drill_screen_marker then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return r.exists("hero_drill_screen_marker", { quiet = true })
end

function M.isHeroDetailScreen(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return (anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
        or (anchors.hero_detail_tab_attr_3tab and r.exists("hero_detail_tab_attr_3tab", { quiet = true }))
        or false
end

function M.isEquipTabLocked(r, anchors)
    if not anchors or not anchors.hero_detail_tab_equip_locked then return false end
    return r.exists("hero_detail_tab_equip_locked", { quiet = true })
end

local function isCooldownReady(r, key, sec)
    if type(r.persistGet) ~= "function" then return true end
    local lastTs = tonumber(r.persistGet(key)) or 0
    return (os.time() - lastTs) >= sec
end

-- Executes ONE bounded, fail-closed Drill Camp resonance OR Hero Gear step (`commit = true`!).
-- Returns: status ("dry_commit" | "drill_assigned" | "gear_equipped" | "drill_slots_full" | "equip_locked" | "hazard_blocked" | "waiting"), detail.
function M.stepDrillOrEquip(r, anchors, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "hero_equip")

    -- 0. Hard P0 Spend Hazard Shield (FAIL-CLOSED!)
    local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("hero_equip_hazard_blocked", { hazard = hazardName })
        return "hazard_blocked", hazardName
    end

    -- 1. Inside `英雄特训营` (`hero_drill_screen_marker`): assign strictly FREE Row-1 white `+` slot (`btn_hero_drill_empty_plus`)!
    if M.isDrillCampScreen(r, anchors) then
        if anchors.btn_hero_drill_empty_plus then
            local px, py, m = r.find("btn_hero_drill_empty_plus", { quiet = true })
            if px then
                local spec = anchors.btn_hero_drill_empty_plus
                local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                local tx, ty = px + ox * sx, py + oy * sy
                local safeOk, unsafeReason = isSafeHeroEquipTap(r, tx, ty, {
                    inDrillCamp = true,
                    minSafeMarginPx = opts.minSafeMarginPx,
                    paidHazardRects = opts.paidHazardRects,
                })
                if not safeOk then
                    r.trace("hero_equip_hazard_blocked", { reason = unsafeReason, anchor = "btn_hero_drill_empty_plus" })
                    return "hazard_blocked", unsafeReason
                end
                if type(r.captureEvidence) == "function"
                    and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                        or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                    r.captureEvidence("hero_equip_before_commit", {
                        anchor = "btn_hero_drill_empty_plus",
                        x = math.floor(tx + 0.5),
                        y = math.floor(ty + 0.5),
                    })
                end
                local ok, tag = r.tap(tx, ty, {
                    raw = true,
                    commit = commitFlag,
                    anchor = "btn_hero_drill_empty_plus",
                    label = labelPrefix .. "_btn_hero_drill_empty_plus",
                    afterMs = delayMs + 800,
                })
                if ok then
                    r.resetStagnation()
                    if tag == "dry_commit" then
                        r.trace("hero_drill_dry_commit", {
                            anchor = "btn_hero_drill_empty_plus",
                            x = math.floor(tx + 0.5),
                            y = math.floor(ty + 0.5),
                        })
                        return "dry_commit", "btn_hero_drill_empty_plus"
                    end
                    state.drillAssigned = (state.drillAssigned or 0) + 1
                    if summary then
                        summary.heroDrillAssigned = (summary.heroDrillAssigned or 0) + 1
                    end
                    r.trace("hero_drill_assigned", { count = state.drillAssigned })
                    return "drill_assigned", "btn_hero_drill_empty_plus"
                end
            end
        end

        -- All Row-1 free slots occupied -> persist 4h cooldown & finish cleanly (NEVER touch padlock rows!)
        if type(r.persistSet) == "function" then
            r.persistSet("hero_drill_ts", os.time())
        end
        r.trace("drill_slots_full", { assigned = state.drillAssigned or 0 })
        return "drill_slots_full", "row1_full"
    end

    -- 2. On Hero Detail (`hero_detail_tab_attr*`): check `装备` lock (`hero_detail_tab_equip_locked`) or safe equip CTA!
    if M.isHeroDetailScreen(r, anchors) then
        if M.isEquipTabLocked(r, anchors) then
            if type(r.persistSet) == "function" then
                r.persistSet("hero_equip_ts", os.time())
            end
            r.trace("hero_equip_not_unlocked", { reason = "equip_tab_padlock_lv15" })
            return "equip_locked", "equip_tab_padlock_lv15"
        end
        -- Lv.15+ unlocked Hero Gear CTA (`btn_claim_green` / `btn_confirm_blue` on Gear tab when explicitly provided)
        local gearAnchors = opts.safeGearAnchors or { "btn_confirm_blue" }
        for i = 1, #gearAnchors do
            local ga = gearAnchors[i]
            local spec = anchors and anchors[ga]
            if spec then
                local px, py, m = r.find(ga, { quiet = true })
                if px then
                    local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                    local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                    local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                    local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                    local tx, ty = px + ox * sx, py + oy * sy
                    local safeOk, unsafeReason = isSafeHeroEquipTap(r, tx, ty, opts)
                    if not safeOk then
                        r.trace("hero_equip_hazard_blocked", { reason = unsafeReason, anchor = ga })
                        return "hazard_blocked", unsafeReason
                    end
                    if type(r.captureEvidence) == "function"
                        and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                            or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                        r.captureEvidence("hero_equip_before_commit", {
                            anchor = ga,
                            x = math.floor(tx + 0.5),
                            y = math.floor(ty + 0.5),
                        })
                    end
                    local ok, tag = r.tap(tx, ty, {
                        raw = true,
                        commit = commitFlag,
                        anchor = ga,
                        label = labelPrefix .. "_" .. ga,
                        afterMs = delayMs + 700,
                    })
                    if ok then
                        r.resetStagnation()
                        if tag == "dry_commit" then
                            r.trace("hero_equip_dry_commit", { anchor = ga })
                            return "dry_commit", ga
                        end
                        state.gearEquipped = (state.gearEquipped or 0) + 1
                        if summary then
                            summary.heroGearEquipped = (summary.heroGearEquipped or 0) + 1
                        end
                        r.trace("hero_gear_equipped", { anchor = ga, count = state.gearEquipped })
                        return "gear_equipped", ga
                    end
                end
            end
        end
        if type(r.persistSet) == "function" then
            r.persistSet("hero_equip_ts", os.time())
        end
        r.trace("hero_equip_empty", {})
        return "equip_locked", "no_free_gear_action"
    end

    return "waiting", "not_on_drill_or_detail"
end

-- Registers periodic low-priority Hero Drill Camp & Gear check (`loop_hero_equip_*`, >= 4h cooldown) for `mod_autoloop`.
function M.registerHeroEquipFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "loop_hero_equip"
    local nextState = opts.nextState
    local summary = opts.summary
    local onDone = opts.onDone
    local delay = (tracker and tracker.actionDelayMs) or 650

    local sEnter = prefix .. "_enter"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local st = {
        enterTries = 0,
        drillTapped = false,
        waitTicks = 0,
        exitTicks = 0,
        outcome = "unknown",
        work = { drillAssigned = 0, gearEquipped = 0 },
    }

    local function resetFlow()
        st.enterTries = 0
        st.drillTapped = false
        st.waitTicks = 0
        st.exitTicks = 0
        st.outcome = "unknown"
        st.work.drillAssigned = 0
        st.work.gearEquipped = 0
    end

    local function finish(r, reason)
        local finalReason = reason or st.outcome or "hero_equip_done"
        r.trace("hero_equip_done", {
            reason = finalReason,
            drillAssigned = st.work.drillAssigned,
            gearEquipped = st.work.gearEquipped,
        })
        if type(onDone) == "function" then
            onDone(r, finalReason, st.work.drillAssigned, st.work.gearEquipped)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("hero_equip_complete")
    end

    rt.state(sEnter, function(r)
        if M.isDrillCampScreen(r, anchors) or M.isHeroDetailScreen(r, anchors) then
            st.waitTicks = 0
            return sAct
        end
        if anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }) then
            if not st.drillTapped and isCooldownReady(r, "hero_drill_ts", DRILL_COOLDOWN_SEC)
                and anchors.btn_hero_drill_camp_entry
                and r.tapAnchor("btn_hero_drill_camp_entry", { quiet = true, afterMs = delay + 750 }) then
                st.drillTapped = true
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("hero_equip_open_drill_camp", {})
                return sAct
            end
            st.outcome = "drill_not_unlocked"
            if type(r.persistSet) == "function" then
                r.persistSet("hero_drill_ts", os.time())
            end
            st.exitTicks = 0
            return sExit
        end
        if nav.isInCity(r, anchors) and anchors.hud_btn_hero then
            if st.enterTries >= 2 then
                return finish(r, "hero_locked")
            end
            st.enterTries = st.enterTries + 1
            if r.tapAnchor("hud_btn_hero", { quiet = true, afterMs = delay + 800 }) then
                st.waitTicks = 0
                return
            end
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sAct, function(r)
        local status, detail = M.stepDrillOrEquip(r, anchors, tracker, st.work, {
            summary = summary,
            commit = true,
            delayMs = delay,
            labelPrefix = "hero_equip",
        })
        if status == "drill_assigned" then
            -- If a hero-picker modal popped after tapping `+`, select first idle hero or close cleanly on next tick
            st.outcome = "drill_assigned"
            st.exitTicks = 0
            return sExit
        end
        if status == "dry_commit" or status == "gear_equipped" or status == "drill_slots_full"
            or status == "equip_locked" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("hero_equip_act_finish", { outcome = status, detail = detail })
            st.exitTicks = 0
            return sExit
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            st.outcome = "hero_equip_empty"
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
        if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "hero_equip_exit" }) then
            if not nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                r.key("back", { afterMs = delay + 450 })
            end
        end
    end)

    return sEnter
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "hero_equip"` or `"mod_hero_equip"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` -> clean City HUD or `HOMING_FAILED`)
--   Phase 1: `hero_equip_solo_enter` (City HUD -> `hud_btn_hero` -> `特训营` Drill Camp OR Hero Detail `装备` tab)
--   Phase 2: `hero_equip_solo_act` (`M.stepDrillOrEquip(..., { commit = true })` with `captureEvidence("hero_equip_before_commit")`)
--   Phase 3: `hero_equip_homing_exit` (mandatory Post-Homing cleanly back to City HUD -> `SUCC_EXIT (hero_equip_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10

    local sHoming = "homing_to_city"
    local sEnter = "hero_equip_solo_enter"
    local sAct = "hero_equip_solo_act"
    local sExit = "hero_equip_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        enterTries = 0,
        drillTapped = false,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
        work = { drillAssigned = 0, gearEquipped = 0 },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.enterTries = 0
        st.drillTapped = false
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
        st.work.drillAssigned = 0
        st.work.gearEquipped = 0
    end

    local function exitOneStep(r)
        if anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 450 }) then
            return true, "close_x"
        end
        if anchors.btn_top_left_back_arrow and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 550 }) then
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
            st.drillTapped = false
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("hero_equip_pre_homing_city", { phase = "phase0" })
            end
            r.trace("hero_equip_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("hero_equip_homing_failed", { steps = st.homingSteps })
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

    -- Phase 1: Entry Driver -> City HUD -> Hero Hall -> Drill Camp (`特训营`) OR Hero Detail (`装备` tab).
    rt.state(sEnter, function(r)
        if M.isDrillCampScreen(r, anchors)
            or M.isHeroDetailScreen(r, anchors)
            or select(1, M.isSpendHazardPresent(r, anchors, opts)) then
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("hero_equip_entered", {})
            end
            return sAct
        end

        if anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }) then
            if not st.drillTapped and anchors.btn_hero_drill_camp_entry
                and r.tapAnchor("btn_hero_drill_camp_entry", { quiet = true, afterMs = delay + 750 }) then
                st.drillTapped = true
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("hero_equip_solo_open_drill", {})
                return
            end
            st.outcome = "drill_not_unlocked"
            if type(r.persistSet) == "function" then
                r.persistSet("hero_drill_ts", os.time())
            end
            st.exitSteps = 0
            return sExit
        end

        if nav.isInCity(r, anchors) then
            if st.enterTries >= 2 then
                st.outcome = "hero_locked"
                st.exitSteps = 0
                return sExit
            end
            st.enterTries = st.enterTries + 1
            if anchors.hud_btn_hero
                and r.tapAnchor("hud_btn_hero", { quiet = true, afterMs = delay + 800 }) then
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("hero_equip_solo_open_hall", { attempt = st.enterTries })
                return
            end
            st.outcome = "hero_locked"
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "drill_not_unlocked"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 2: Fail-Closed Drill Camp / Hero Gear Action (`commit = true`!).
    rt.state(sAct, function(r)
        local status, detail = M.stepDrillOrEquip(r, anchors, tracker, st.work, {
            commit = true,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "hero_equip_solo",
        })
        if status == "dry_commit" or status == "drill_assigned" or status == "gear_equipped"
            or status == "drill_slots_full" or status == "equip_locked" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("hero_equip_solo_act_finish", { outcome = status, detail = detail })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            st.outcome = "hero_equip_empty"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> exit Drill Camp / Hero Hall cleanly back to City HUD -> SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("hero_equip_post_homing_city", { outcome = finalOutcome })
            end
            r.trace("hero_equip_solo_done", { outcome = finalOutcome })
            resetSoloState()
            r.succeed("hero_equip_solo_complete")
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("hero_equip_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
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
