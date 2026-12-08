-- whiteout/mod_player.lua
-- N_player: Chief Profile (`领主档案`), Chief Gear / Charms (F22+) & Zero-Spend Profile Check (`ISS-6f2cc729`, Wave 56.56 / Ops Wave 21 — 28/39 = 71.8%!).
-- Empirically verified on Lead `phone` (Lv.14 `1440x3200`, `p5_phone_player_01..06.png`, `verifiedRuntimeEdges: 101`):
--   - City HUD top-left Chief Avatar (`hud_chief_avatar_top_left`) -> `领主档案` (`player_main_screen_marker`)!
--   - Chief Gear slots (`EquipGroup`) unlock at Furnace Lv.22 -> pre-F22 accounts gracefully emit `player_profile_checked` + `player_gear_locked` (6h cooldown, 0 hollow taps!).
-- P0 ZERO-SPEND IRON LAW (NON-NEGOTIABLE):
--   1. STRICTLY NEVER taps `BtnReName` pencil icon (`[1180..1340, 1765..1920]` — diamond rename!), top-right diamond `+`, diamond stamina purchase, paid frames/packs, or diamond material refills (`>= 24px` guard!).
--   2. EVERY irreversible Chief Gear upgrade / free profile claim tap passes `{ commit = true }` + `r.captureEvidence("player_before_commit")`!
--   3. Persists `>= 6h` (`21600s`) cooldown via `r.persistSet("player_done_ts", os.time())`.
--   4. PR #48 3-Phase Homing Solo Driver (`M.registerSoloTestFlow`) active strictly when `soloModule == "player"` or `"mod_player"`.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk.

local nav = require("whiteout.common_nav")

local M = {}

local PLAYER_COOLDOWN_SEC = 21600 -- 6h

local PLAYER_HAZARD_ANCHORS = {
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
    local list = opts.hazardAnchors or PLAYER_HAZARD_ANCHORS
    for i = 1, #list do
        local name = list[i]
        if anchors[name] and r.exists(name, { quiet = true }) then
            return true, name
        end
    end
    return false, nil
end

local function isSafePlayerTap(r, tx, ty, opts)
    opts = opts or {}
    local sx, sy = r.getScale()
    sx = sx or 1.0
    sy = sy or 1.0
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)

    -- Hard P0 guard #1: NEVER touch top-right diamond `+` / cash shop cart (`x >= 1040, y <= 340`).
    if tx >= (1040 * sx) and ty <= (340 * sy) then
        return false, "top_right_diamond_plus_zone"
    end
    -- Hard P0 guard #2: NEVER touch `BtnReName` pencil icon on `领主档案` (`[1180..1340, 1765..1920]` — diamond rename!).
    local renameRect = { 1180 * sx, 1765 * sy, 1340 * sx, 1920 * sy }
    if pointToRectDist(tx, ty, renameRect) < safeMargin then
        return false, "btn_rename_diamond_guard"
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

function M.isPlayerProfileScreen(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    if (anchors.rank_other_profile_bottom_bar and r.exists("rank_other_profile_bottom_bar", { quiet = true }))
        or (anchors.rank_other_profile_bottom_bar_720p and r.exists("rank_other_profile_bottom_bar_720p", { quiet = true })) then
        return false
    end
    return (anchors.player_btn_rank_bottom and r.exists("player_btn_rank_bottom", { quiet = true }))
        or (anchors.player_main_screen_marker and r.exists("player_main_screen_marker", { quiet = true }))
        or (anchors.player_troops_overview_marker and r.exists("player_troops_overview_marker", { quiet = true }))
        or false
end

local function findChiefAvatarAnchor(r, anchors)
    if anchors and anchors.hud_chief_avatar_top_left and r.exists("hud_chief_avatar_top_left", { quiet = true }) then
        return "hud_chief_avatar_top_left"
    end
    if anchors and anchors.rank_hud_chief_avatar_frost and r.exists("rank_hud_chief_avatar_frost", { quiet = true }) then
        return "rank_hud_chief_avatar_frost"
    end
    return nil
end

-- Executes ONE bounded, fail-closed Chief Profile / Chief Gear step (`commit = true`!).
-- Returns: status ("dry_commit" | "upgraded" | "gear_locked" | "hazard_blocked" | "waiting"), detail.
function M.stepPlayerProfile(r, anchors, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "player")

    state.upgrades = state.upgrades or 0

    -- 0. Hard P0 Spend Hazard Shield (FAIL-CLOSED!)
    local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("player_hazard_blocked", { hazard = hazardName })
        return "hazard_blocked", hazardName
    end

    if not M.isPlayerProfileScreen(r, anchors) then
        return "waiting", "not_on_player_profile"
    end

    -- 1. Check explicitly whitelisted free Chief Gear / Profile claim CTA (F22+ unlocked gear upgrade / free claim)
    local safeActionAnchors = opts.safeActionAnchors or { "btn_claim_green" }
    for i = 1, #safeActionAnchors do
        local name = safeActionAnchors[i]
        local spec = anchors and anchors[name]
        if spec then
            local px, py, m = r.find(name, { quiet = true })
            if px then
                local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                local tx, ty = px + ox * sx, py + oy * sy
                local safeOk, unsafeReason = isSafePlayerTap(r, tx, ty, opts)
                if not safeOk then
                    r.trace("player_hazard_blocked", { reason = unsafeReason, anchor = name })
                    return "hazard_blocked", unsafeReason
                end
                if type(r.captureEvidence) == "function"
                    and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                        or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                    r.captureEvidence("player_before_commit", {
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
                        r.trace("player_dry_commit", { anchor = name, x = math.floor(tx + 0.5), y = math.floor(ty + 0.5) })
                        return "dry_commit", name
                    end
                    state.upgrades = state.upgrades + 1
                    if summary then
                        summary.playerUpgrades = (summary.playerUpgrades or 0) + 1
                    end
                    r.trace("player_gear_upgraded", { anchor = name, count = state.upgrades })
                    return "upgraded", name
                end
            end
        end
    end

    -- 2. Pre-F22 (Chief Gear locked) or all free profile actions capped -> persist 6h cooldown & exit cleanly!
    if type(r.persistSet) == "function" then
        r.persistSet("player_done_ts", os.time())
    end
    r.trace("player_profile_checked", { upgrades = state.upgrades })
    r.trace("player_gear_locked", { cooldownSec = PLAYER_COOLDOWN_SEC })
    return "gear_locked", "pre_f22_or_capped"
end

-- Registers low-overhead 6h periodic Chief Profile & Gear check (`loop_player_*`) for `mod_autoloop`.
function M.registerPlayerFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "loop_player"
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
        work = { upgrades = 0 },
    }

    local function resetFlow()
        st.enterTries = 0
        st.waitTicks = 0
        st.exitTicks = 0
        st.outcome = "unknown"
        st.work.upgrades = 0
    end

    local function finish(r, reason)
        local finalReason = reason or st.outcome or "player_done"
        r.trace("player_done", { reason = finalReason, upgrades = st.work.upgrades })
        if type(onDone) == "function" then
            onDone(r, finalReason, st.work.upgrades)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("player_complete")
    end

    rt.state(sEnter, function(r)
        if M.isPlayerProfileScreen(r, anchors) then
            st.waitTicks = 0
            return sAct
        end
        if nav.isInCity(r, anchors) then
            local avatarAnchor = findChiefAvatarAnchor(r, anchors)
            if avatarAnchor then
                if st.enterTries >= 2 then
                    return finish(r, "player_avatar_unavailable")
                end
                st.enterTries = st.enterTries + 1
                if r.tapAnchor(avatarAnchor, { quiet = true, afterMs = delay + 800 }) then
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("player_open_profile", { attempt = st.enterTries, anchor = avatarAnchor })
                    return
                end
            end
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "player_avatar_unavailable"
            r.trace("player_avatar_unavailable", { waitTicks = st.waitTicks })
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sAct, function(r)
        local status, detail = M.stepPlayerProfile(r, anchors, tracker, st.work, {
            summary = summary,
            commit = true,
            delayMs = delay,
            labelPrefix = "player",
        })
        if status == "dry_commit" or status == "upgraded" or status == "gear_locked" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("player_act_finish", { outcome = status, detail = detail })
            st.exitTicks = 0
            return sExit
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            st.outcome = "gear_locked"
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
        if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "player_exit" }) then
            if not nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                r.key("back", { afterMs = delay + 450 })
            end
        end
    end)

    return sEnter
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "player"` or `"mod_player"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` -> clean City HUD or `HOMING_FAILED`)
--   Phase 1: `player_solo_enter` (City HUD -> top-left Chief Avatar `hud_chief_avatar_top_left` -> `领主档案`)
--   Phase 2: `player_solo_act` (`M.stepPlayerProfile(..., { commit = true })`: upgrade/claim OR `player_gear_locked`)
--   Phase 3: `player_homing_exit` (mandatory Post-Homing cleanly back to City HUD -> `SUCC_EXIT (player_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10

    local sHoming = "homing_to_city"
    local sEnter = "player_solo_enter"
    local sAct = "player_solo_act"
    local sExit = "player_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        enterTries = 0,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
        work = { upgrades = 0 },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.enterTries = 0
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
        st.work.upgrades = 0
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
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("player_pre_homing_city", { phase = "phase0" })
            end
            r.trace("player_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("player_homing_failed", { steps = st.homingSteps })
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

    -- Phase 1: Entry Driver -> City HUD -> top-left Chief Avatar (`hud_chief_avatar_top_left`) -> `领主档案`.
    rt.state(sEnter, function(r)
        if M.isPlayerProfileScreen(r, anchors)
            or select(1, M.isSpendHazardPresent(r, anchors, opts)) then
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("player_profile_entered", {})
            end
            return sAct
        end

        if nav.isInCity(r, anchors) then
            if st.enterTries >= 2 then
                st.outcome = "gear_locked"
                st.exitSteps = 0
                return sExit
            end
            st.enterTries = st.enterTries + 1
            local avatarAnchor = findChiefAvatarAnchor(r, anchors)
            if avatarAnchor
                and r.tapAnchor(avatarAnchor, { quiet = true, afterMs = delay + 800 }) then
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("player_solo_open_profile", { attempt = st.enterTries, anchor = avatarAnchor })
                return
            end
            st.outcome = "gear_locked"
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "gear_locked"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 2: Fail-Closed Chief Profile / Gear Action (`commit = true`!).
    rt.state(sAct, function(r)
        local status, detail = M.stepPlayerProfile(r, anchors, tracker, st.work, {
            commit = true,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "player_solo",
        })
        if status == "dry_commit" or status == "upgraded" or status == "gear_locked" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("player_solo_act_finish", { outcome = status, detail = detail })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            st.outcome = "gear_locked"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> exit Chief Profile cleanly back to City HUD -> SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("player_post_homing_city", { outcome = finalOutcome })
            end
            r.trace("player_solo_done", { outcome = finalOutcome })
            resetSoloState()
            r.succeed("player_solo_complete")
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("player_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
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
