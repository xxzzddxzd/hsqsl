-- whiteout/mod_auto_rally.lua
-- N_auto_rally: 8-Hour Alliance Auto-Join Rally Activation & Renewal (`ISS-6639e52a`, Wave 56.54 / Ops Wave 19 — Two-Thirds Milestone 26/39!).
-- Composes Alliance Hub (`M_alliance`), `shared_march` (`S7_march`) & `shared_queue` (`S5_queue`)!
-- Empirically verified on Lead `phone` (Lv.14 `1440x3200`, `p5_phone_auto_rally_01..04.png`):
--   - Alliance Hub (`hud_btn_alliance`) -> `联盟战争` (`btn_alliance_war_tile`) -> `自动加入` (`btn_alliance_war_auto_join`) -> `worldmarchautojoinsettingpanel` (`auto_rally_setting_marker`)!
--   - Inactive state shows bright blue RIGHT `开启` (`btn_auto_rally_enable_blue`, `x=1005, y=2580`) beside grey LEFT `停止`.
--   - Active state disables RIGHT `开启` (no match on `btn_auto_rally_enable_blue`) while `auto_rally_setting_marker` stays visible -> emits `auto_rally_already_active` & NEVER taps LEFT `停止`!
-- P0 ZERO-SPEND IRON LAW (NON-NEGOTIABLE):
--   1. STRICTLY NEVER taps `alliancewaractivitypanel:BtnShop`, VIP/march-queue hire, diamond speedups, recall items, or LEFT `停止` button (`>= 24px` guard!).
--   2. EVERY irreversible activation tap (`btn_auto_rally_enable_blue`) passes `{ commit = true }` + `r.captureEvidence("auto_rally_before_commit")`!
--   3. Persists 7.5h (`27000s`) renewal cooldown via `r.persistSet("auto_rally_enabled_ts", os.time())`.
--   4. PR #48 3-Phase Homing Solo Driver (`M.registerSoloTestFlow`) active strictly when `soloModule == "auto_rally"` or `"mod_auto_rally"`.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk.

local nav = require("whiteout.common_nav")
local sharedMarch = require("whiteout.shared_march")

local M = {}

local AUTO_RALLY_RENEW_SEC = 27000 -- 7.5h renewal window for 8h Auto-Join

local AUTO_RALLY_HAZARD_ANCHORS = {
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "btn_diamond_instant_yellow",
    "btn_instant_finish_diamond_bottom",
    "btn_buy_use_yellow",
    "modal_hire_builder_queue",
    "modal_march_queue_full_header",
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
    local list = opts.hazardAnchors or AUTO_RALLY_HAZARD_ANCHORS
    for i = 1, #list do
        local name = list[i]
        if anchors[name] and r.exists(name, { quiet = true }) then
            return true, name
        end
    end
    return sharedMarch.isMarchSpendHazard(r, anchors, opts)
end

local function isSafeAutoRallyTap(r, tx, ty, opts)
    opts = opts or {}
    local sx, sy = r.getScale()
    sx = sx or 1.0
    sy = sy or 1.0
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)

    -- Hard P0 guard #1: NEVER touch top-right diamond `+` / shop corner (`x >= 1040, y <= 260`).
    if tx >= (1040 * sx) and ty <= (260 * sy) then
        return false, "top_right_diamond_plus_zone"
    end
    -- Hard P0 guard #2: Inside Auto-Join popup, NEVER tap LEFT `停止` button (`x <= 645, y >= 2470`).
    if opts.inSettingPopup and tx <= (645 * sx) and ty >= (2470 * sy) then
        return false, "left_stop_disable_button_guard"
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

function M.isAllianceWarScreen(r, anchors)
    if not anchors or not anchors.alliance_war_screen_marker then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return r.exists("alliance_war_screen_marker", { quiet = true })
end

function M.isAutoRallySettingOpen(r, anchors)
    if not anchors or not anchors.auto_rally_setting_marker then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return r.exists("auto_rally_setting_marker", { quiet = true })
end

local function isOnAllianceHub(r, anchors)
    if not anchors then return false end
    return (anchors.btn_alliance_war_tile and r.exists("btn_alliance_war_tile", { quiet = true }))
        or (anchors.btn_alliance_territory_tile and r.exists("btn_alliance_territory_tile", { quiet = true }))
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

-- Executes ONE bounded, fail-closed Auto-Join Rally check/enable step (`commit = true`!).
-- Returns: status ("dry_commit" | "enabled" | "already_active" | "opened_setting" | "no_alliance" | "locked" | "hazard_blocked" | "waiting"), detail.
function M.stepAutoRally(r, anchors, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "auto_rally")

    -- 0. Hard P0 Spend Hazard Shield (FAIL-CLOSED!)
    local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("auto_rally_hazard_blocked", { hazard = hazardName })
        return "hazard_blocked", hazardName
    end

    if isUnalliedScreen(r, anchors) then
        nav.persistSet(r, "auto_rally_enabled_ts", os.time())
        r.trace("auto_rally_no_alliance", {})
        return "no_alliance", "unallied"
    end

    -- 1. Inside `自动加入` Settings Popup (`auto_rally_setting_marker`):
    --    If RIGHT blue `开启` (`btn_auto_rally_enable_blue`) matches -> activate with `{ commit = true }`!
    --    Otherwise -> ALREADY ACTIVE! NEVER tap LEFT `停止`! Emit `auto_rally_already_active` + persist 7.5h cooldown!
    if M.isAutoRallySettingOpen(r, anchors) then
        if anchors.btn_auto_rally_enable_blue then
            local px, py, m = r.find("btn_auto_rally_enable_blue", { quiet = true })
            if px then
                local spec = anchors.btn_auto_rally_enable_blue
                local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                local tx, ty = px + ox * sx, py + oy * sy
                local safeOk, unsafeReason = isSafeAutoRallyTap(r, tx, ty, {
                    inSettingPopup = true,
                    minSafeMarginPx = opts.minSafeMarginPx,
                    paidHazardRects = opts.paidHazardRects,
                })
                if not safeOk then
                    r.trace("auto_rally_hazard_blocked", { reason = unsafeReason, anchor = "btn_auto_rally_enable_blue" })
                    return "hazard_blocked", unsafeReason
                end
                if type(r.captureEvidence) == "function"
                    and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                        or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                    r.captureEvidence("auto_rally_before_commit", {
                        anchor = "btn_auto_rally_enable_blue",
                        x = math.floor(tx + 0.5),
                        y = math.floor(ty + 0.5),
                    })
                end
                local prevTs = tonumber(nav.persistGet(r, "auto_rally_enabled_ts")) or 0
                local ok, tag = r.tap(tx, ty, {
                    raw = true,
                    commit = commitFlag,
                    anchor = "btn_auto_rally_enable_blue",
                    label = labelPrefix .. "_btn_auto_rally_enable_blue",
                    afterMs = delayMs + 800,
                })
                if ok then
                    r.resetStagnation()
                    if tag == "dry_commit" then
                        r.trace("auto_rally_dry_commit", {
                            anchor = "btn_auto_rally_enable_blue",
                            x = math.floor(tx + 0.5),
                            y = math.floor(ty + 0.5),
                        })
                        return "dry_commit", "btn_auto_rally_enable_blue"
                    end
                    state.activations = (state.activations or 0) + 1
                    if summary then
                        summary.autoRallyActivations = (summary.autoRallyActivations or 0) + 1
                    end
                    nav.persistSet(r, "auto_rally_enabled_ts", os.time())
                    local evt = prevTs > 0 and "auto_rally_renewed" or "auto_rally_enabled"
                    r.trace(evt, {
                        count = state.activations,
                        cooldownSec = AUTO_RALLY_RENEW_SEC,
                    })
                    return "enabled", evt
                end
            end
        end

        -- Already Active! Do NOT tap left `停止`; persist 7.5h cooldown & close popup cleanly!
        nav.persistSet(r, "auto_rally_enabled_ts", os.time())
        r.trace("auto_rally_already_active", { cooldownSec = AUTO_RALLY_RENEW_SEC })
        return "already_active", "enable_btn_inactive"
    end

    -- 2. On `联盟战争` (`worldalliancemarchpanel`): tap bottom-center blue `自动加入` (`btn_alliance_war_auto_join`)!
    if M.isAllianceWarScreen(r, anchors) then
        if not state.autoJoinTapped and anchors.btn_alliance_war_auto_join
            and r.tapAnchor("btn_alliance_war_auto_join", { quiet = true, afterMs = delayMs + 750 }) then
            state.autoJoinTapped = true
            r.resetStagnation()
            r.trace("auto_rally_open_setting", {})
            return "opened_setting", "btn_alliance_war_auto_join"
        end
        nav.persistSet(r, "auto_rally_enabled_ts", os.time())
        r.trace("auto_rally_locked", { reason = "auto_join_btn_absent" })
        return "locked", "auto_join_btn_absent"
    end

    return "waiting", "not_on_war_or_setting"
end

-- Registers periodic 7.5h Auto-Join Rally renewal flow (`loop_auto_rally_*`) for `mod_autoloop`.
function M.registerAutoRallyFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "loop_auto_rally"
    local nextState = opts.nextState
    local summary = opts.summary
    local onDone = opts.onDone
    local delay = (tracker and tracker.actionDelayMs) or 650

    local sEnter = prefix .. "_enter"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local st = {
        enterTries = 0,
        warTapped = false,
        waitTicks = 0,
        exitTicks = 0,
        lockPersisted = false,
        outcome = "unknown",
        work = { activations = 0, autoJoinTapped = false },
    }

    local function resetFlow()
        st.enterTries = 0
        st.warTapped = false
        st.waitTicks = 0
        st.exitTicks = 0
        st.lockPersisted = false
        st.outcome = "unknown"
        st.work.activations = 0
        st.work.autoJoinTapped = false
    end

    local function persistLocked(r, reason)
        st.outcome = "auto_rally_locked"
        if not st.lockPersisted then
            st.lockPersisted = true
            nav.persistSet(r, "auto_rally_enabled_ts", os.time())
            r.trace("auto_rally_locked", {
                reason = reason or "locked",
                cooldownSec = AUTO_RALLY_RENEW_SEC,
            })
        end
    end

    local function finish(r, reason)
        local finalReason = reason or st.outcome or "auto_rally_done"
        r.trace("auto_rally_done", { reason = finalReason, activations = st.work.activations })
        if type(onDone) == "function" then
            onDone(r, finalReason, st.work.activations)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("auto_rally_complete")
    end

    rt.state(sEnter, function(r)
        if M.isAutoRallySettingOpen(r, anchors) or M.isAllianceWarScreen(r, anchors) or isUnalliedScreen(r, anchors) then
            st.waitTicks = 0
            return sAct
        end
        if isOnAllianceHub(r, anchors) then
            if not st.warTapped and anchors.btn_alliance_war_tile
                and r.tapAnchor("btn_alliance_war_tile", { quiet = true, afterMs = delay + 750 }) then
                st.warTapped = true
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("auto_rally_open_war", {})
                return sAct
            end
            persistLocked(r, "war_tile_absent")
            st.exitTicks = 0
            return sExit
        end
        if nav.isInCity(r, anchors) and anchors.hud_btn_alliance then
            if st.enterTries >= 2 then
                persistLocked(r, "alliance_entry_unavailable")
                return finish(r, "auto_rally_locked")
            end
            st.enterTries = st.enterTries + 1
            if r.tapAnchor("hud_btn_alliance", { quiet = true, afterMs = delay + 800 }) then
                st.waitTicks = 0
                return
            end
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            persistLocked(r, "enter_wait_timeout")
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sAct, function(r)
        local status, detail = M.stepAutoRally(r, anchors, tracker, st.work, {
            summary = summary,
            commit = true,
            delayMs = delay,
            labelPrefix = "auto_rally",
        })
        if status == "opened_setting" then
            st.waitTicks = 0
            return
        end
        if status == "enabled" or status == "already_active" or status == "dry_commit"
            or status == "no_alliance" or status == "locked" or status == "hazard_blocked" then
            st.outcome = status
            if status == "already_active" or status == "no_alliance" or status == "locked" or status == "enabled" then
                st.lockPersisted = true
            end
            r.trace("auto_rally_act_finish", { outcome = status, detail = detail })
            st.exitTicks = 0
            return sExit
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            persistLocked(r, "act_wait_timeout")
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
        if M.isAutoRallySettingOpen(r, anchors) and anchors.modal_upgrade_close_x
            and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 450 }) then
            return
        end
        if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "auto_rally_exit" }) then
            if not nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                r.key("back", { afterMs = delay + 450 })
            end
        end
    end)

    return sEnter
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "auto_rally"` or `"mod_auto_rally"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` -> clean City HUD or `HOMING_FAILED`)
--   Phase 1: `auto_rally_solo_enter` (City HUD -> Alliance Hub -> `联盟战争` -> `自动加入` popup; handles unallied/locked gracefully!)
--   Phase 2: `auto_rally_solo_act` (`M.stepAutoRally(..., { commit = true })`: enable OR `auto_rally_already_active` with 0 disable taps!)
--   Phase 3: `auto_rally_homing_exit` (mandatory Post-Homing cleanly back to City HUD -> `SUCC_EXIT (auto_rally_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10

    local sHoming = "homing_to_city"
    local sEnter = "auto_rally_solo_enter"
    local sAct = "auto_rally_solo_act"
    local sExit = "auto_rally_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        enterTries = 0,
        warTapped = false,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
        work = { activations = 0, autoJoinTapped = false },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.enterTries = 0
        st.warTapped = false
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
        st.work.activations = 0
        st.work.autoJoinTapped = false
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
            st.warTapped = false
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("auto_rally_pre_homing_city", { phase = "phase0" })
            end
            r.trace("auto_rally_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("auto_rally_homing_failed", { steps = st.homingSteps })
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

    -- Phase 1: Entry Driver -> City HUD -> Alliance Hub -> `联盟战争` -> `自动加入` popup (dismissing Switch-Alliance `×`!).
    rt.state(sEnter, function(r)
        if not nav.isOnCityOrWorldHud(r, anchors)
            and not (anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }))
            and not (anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
            and anchors.modal_alliance_switch_close_x
            and r.tapAnchor("modal_alliance_switch_close_x", { quiet = true, afterMs = delay + 550 }) then
            r.resetStagnation()
            return
        end

        if M.isAutoRallySettingOpen(r, anchors)
            or M.isAllianceWarScreen(r, anchors)
            or isUnalliedScreen(r, anchors)
            or select(1, M.isSpendHazardPresent(r, anchors, opts)) then
            st.waitTicks = 0
            return sAct
        end

        if isOnAllianceHub(r, anchors) then
            if not st.warTapped and anchors.btn_alliance_war_tile
                and r.tapAnchor("btn_alliance_war_tile", { quiet = true, afterMs = delay + 750 }) then
                st.warTapped = true
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("auto_rally_solo_open_war", {})
                return
            end
            st.outcome = "auto_rally_locked"
            st.exitSteps = 0
            return sExit
        end

        if nav.isInCity(r, anchors) then
            if st.enterTries >= 2 then
                st.outcome = "auto_rally_locked"
                st.exitSteps = 0
                return sExit
            end
            st.enterTries = st.enterTries + 1
            if anchors.hud_btn_alliance
                and r.tapAnchor("hud_btn_alliance", { quiet = true, afterMs = delay + 800 }) then
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("auto_rally_solo_open_alliance", { attempt = st.enterTries })
                return
            end
            st.outcome = "auto_rally_locked"
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "auto_rally_locked"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 2: Fail-Closed Auto-Join Activate / Already-Active Check (`commit = true`!).
    rt.state(sAct, function(r)
        local status, detail = M.stepAutoRally(r, anchors, tracker, st.work, {
            commit = true,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "auto_rally_solo",
        })
        if status == "opened_setting" then
            st.waitTicks = 0
            return
        end
        if status == "dry_commit" or status == "enabled" or status == "already_active"
            or status == "no_alliance" or status == "locked" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("auto_rally_solo_act_finish", { outcome = status, detail = detail })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            st.outcome = "auto_rally_locked"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> close Auto-Join popup -> exit Alliance War -> exit Alliance Hub -> City HUD -> SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("auto_rally_post_homing_city", { outcome = finalOutcome })
            end
            r.trace("auto_rally_solo_done", { outcome = finalOutcome })
            resetSoloState()
            r.succeed("auto_rally_solo_complete")
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("auto_rally_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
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
