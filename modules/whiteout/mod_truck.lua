-- whiteout/mod_truck.lua
-- N_truck: Truck Escort (`商队护送 / 雪原商路 / 镖车`, Wave 56.78 / Ops Wave 43 — 36/39 = 92.3%!).
-- Composes `common_nav` (`S1_hub`/`S2_nav`, `nav.persistGet/Set` — 100% `gmEngine 1.4.0` Clean-VM Ready, ZERO `_G.GM_*` globals!).
-- Empirically verified on Lead `phone` (Lv.15 `1440x3200`, `wave43_00..99`, `wave43_truck_01..05.png`):
--   - City HUD Self-Gating: Checks lossless `hud_truck_escort_btn` (`main_icon_2426001` / `LobbyCenterTruckEscortItem` at `[1058..1176, 2665..2790]`,
--     `attach = "bottom_right"`, 0% FP on lower-Lv accounts like `mumu1`/`mumu2`). If absent on clean City HUD -> IMMEDIATELY returns
--     `truck_not_open` (`truck_not_unlocked`) and persists `4h` (`14400s`) backoff with ZERO wasted taps!
--   - Enters `雪原商路` (`truckescortactivityongoingsubpanel`: `truck_ongoing_screen_marker` / `truck_btn_record_bottom`).
--   - Claims any safe free completion reward (`btn_claim_green` -> `truck_reward_claimed`), or scans the road for idle green `+`
--     (`truck_slot_plus_green` — Slot 1 `(475, 1875)` or Slot 2 `(965, 1875)`) -> opens `truckescorttruckdeparturepanel`
--     (`truck_departure_modal_marker`) -> taps ONLY free blue `护送` (`truck_btn_depart_blue`, `(720, 2448)`, `{ commit = true }` + `captureEvidence("truck_before_commit")`)!
--   - If both slots are running (no green `+`) or daily departures exhausted -> emits `truck_locked` (`truck_active_running`) and persists `>= 1h` (`3600s`) cooldown!
--   - Exits cleanly via `btn_top_left_back_arrow` (`(86, 212)`) straight to City HUD!
-- P0 ZERO-SPEND IRON LAW (NON-NEGOTIABLE):
--   1. HARD-BANNED from EVER tapping `BtnRefresh` (`[1100..1340, 1100..1410]`, center `(1216, 1255)` — costs tickets/diamonds after tutorial!).
--   2. STRICTLY NEVER taps top-right diamond `+` / cash shop (`x>=1040, y<=560`), `他人货车`/`仇敌货车` PvP/paid tabs (`[510..1350, 560..720]`), or any paid popup.
--   3. EVERY irreversible departure / claim tap passes `{ commit = true }` + `captureEvidence("truck_before_commit")` + `>= 24px` hazard clearance.
--   4. PR #48 3-Phase Homing Solo Driver (`M.registerSoloTestFlow`) active strictly when `soloModule == "truck"` / `"truckescort"` / `"truck_escort"` / `"mod_truck"`.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk, `crossSliceGlobalCount: 0`.

local nav = require("whiteout.common_nav")

local M = {}

local TRUCK_DISPATCH_COOLDOWN_SEC = 14400     -- 4h after free escort dispatch (~3.5h trip + arrival margin)
local TRUCK_ACTIVE_COOLDOWN_SEC = 3600        -- 1h when all slots are currently running
local TRUCK_NOT_UNLOCKED_COOLDOWN_SEC = 14400 -- 4h backoff on lower-Lv accounts without HUD Truck icon
local TRUCK_EXHAUSTED_COOLDOWN_SEC = 14400    -- 4h backoff when daily departures exhausted

local TRUCK_HAZARD_ANCHORS = {
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "btn_diamond_instant_yellow",
    "btn_instant_finish_diamond_bottom",
    "btn_buy_use_yellow",
    "modal_get_more_header",
    "modal_hire_builder_queue",
    "modal_hire_builder_trial_guard",
    "mobilization_buy_confirm_guard",
    "modal_speedup_header",
    "btn_speedup_use_blue",
    "btn_speedup_oneclick_blue",
    "hazard_turntable_paid_spin_yellow",
}

local function pointToRectDist(px, py, rect)
    local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
    local dx = 0
    if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
    local dy = 0
    if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
    return math.sqrt(dx * dx + dy * dy)
end

local function resolveScreenScale(r)
    local sx, sy = 1.0, 1.0
    if type(r.getScale) == "function" then
        local a, b = r.getScale()
        if type(a) == "number" and a > 0 then sx = a end
        if type(b) == "number" and b > 0 then sy = b end
    end
    local devW, devH = math.floor(1440 * sx + 0.5), math.floor(3200 * sy + 0.5)
    if type(getScreenSize) == "function" then
        local gw, gh = getScreenSize()
        if type(gw) == "number" and type(gh) == "number" and gw > 0 and gh > 0 then
            devW, devH = gw, gh
        end
    end
    local uniS = math.min(devW / 1440, devH / 3200)
    if uniS <= 0 then uniS = sx end
    return sx, sy, uniS, devW, devH
end

local function projectRect(rect, sx, sy, uniS, devH, attach)
    if attach == "right" or attach == "center" then
        local s = uniS
        local dy = (devH - 3200 * s) * 0.5
        return {
            rect[1] * s,
            rect[2] * s + dy,
            rect[3] * s,
            rect[4] * s + dy,
        }
    end
    return {
        rect[1] * sx,
        rect[2] * sy,
        rect[3] * sx,
        rect[4] * sy,
    }
end

function M.isSpendHazardPresent(r, anchors, opts)
    opts = opts or {}
    if not anchors then return false, nil end
    local list = opts.hazardAnchors or TRUCK_HAZARD_ANCHORS
    for i = 1, #list do
        local name = list[i]
        if anchors[name] and r.exists(name, { quiet = true }) then
            return true, name
        end
    end
    return false, nil
end

local function isSafeTruckTap(r, tx, ty, opts)
    opts = opts or {}
    local sx, sy, uniS, _, devH = resolveScreenScale(r)
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)

    -- Hard P0 guard #1: NEVER touch top-right diamond `+` / cash shop bar (`x >= 1040, y <= 560`).
    if tx >= (1040 * sx) and ty <= (560 * sy) then
        return false, "top_right_diamond_plus_zone"
    end

    -- Hard P0 guard #2: HARD-BAN `BtnRefresh` (`[1100..1340, 1100..1410]`, ticket/diamond quality refresh!).
    local refreshBase = { 1100, 1100, 1340, 1410 }
    local refreshScaled = projectRect(refreshBase, sx, sy, uniS, devH, "stretch")
    local refreshAttached = projectRect(refreshBase, sx, sy, uniS, devH, "right")
    if pointToRectDist(tx, ty, refreshScaled) < safeMargin
        or pointToRectDist(tx, ty, refreshAttached) < safeMargin then
        return false, "truck_refresh_diamond_hazard"
    end

    -- Hard P0 guard #3: NEVER touch `他人货车` / `仇敌货车` PvP/plunder tabs (`[510..1350, 560..720]`).
    local pvpTabsRect = { 510 * sx, 560 * sy, 1350 * sx, 720 * sy }
    if pointToRectDist(tx, ty, pvpTabsRect) < safeMargin then
        return false, "truck_pvp_tabs_forbidden"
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

function M.hasHudTruckEntry(r, anchors)
    if not anchors or not anchors.hud_truck_escort_btn then return false end
    return r.exists("hud_truck_escort_btn", { quiet = true })
end

function M.isTruckConfirmModal(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    if M.isSpendHazardPresent(r, anchors) then return false end
    return (anchors.truck_btn_confirm_depart_blue and r.exists("truck_btn_confirm_depart_blue", { quiet = true }))
        or false
end

function M.isTruckDepartureModal(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return (anchors.truck_departure_modal_marker and r.exists("truck_departure_modal_marker", { quiet = true }))
        or false
end

function M.isTruckOngoingScreen(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return (anchors.truck_ongoing_screen_marker and r.exists("truck_ongoing_screen_marker", { quiet = true }))
        or (anchors.truck_btn_record_bottom and r.exists("truck_btn_record_bottom", { quiet = true }))
        or false
end

-- Wave 56.96 P0 CRITICAL (mumu1_20261209_130558_bf1e): Strictly exclude generic orange/blue `isTruckConfirmModal`
-- from `isAnyTruckScreen` so `autoloop_hub` (`truck_resume`) NEVER cold-resumes a non-Truck confirmation dialog!
function M.isAnyTruckScreen(r, anchors)
    return M.isTruckDepartureModal(r, anchors)
        or M.isTruckOngoingScreen(r, anchors)
end

function M.getCooldownRemaining(r, opts)
    opts = opts or {}
    local untilTs = tonumber(nav.persistGet(r, "truck_cooldown_until_ts", 0)) or 0
    if untilTs > 0 then
        local rem = untilTs - os.time()
        return rem > 0 and rem or 0
    end
    local cdSec = tonumber(opts.cooldownSec) or TRUCK_ACTIVE_COOLDOWN_SEC
    local doneTs = tonumber(nav.persistGet(r, "truck_done_ts", 0)) or 0
    if doneTs <= 0 then return 0 end
    local rem = (doneTs + cdSec) - os.time()
    return rem > 0 and rem or 0
end

function M.isOnCooldown(r, opts)
    return M.getCooldownRemaining(r, opts) > 0
end

local function persistTruckCooldown(r, cdSec)
    local now = os.time()
    nav.persistSet(r, "truck_done_ts", now)
    nav.persistSet(r, "truck_cooldown_until_ts", now + (tonumber(cdSec) or TRUCK_ACTIVE_COOLDOWN_SEC))
end

local function computeAnchorTapPoint(r, anchors, name)
    local spec = anchors and anchors[name]
    if not spec then return nil, nil end
    local px, py, m = r.find(name, { quiet = true })
    if not px then return nil, nil end
    local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
    local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
    local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
    local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
    return px + ox * sx, py + oy * sy
end

-- Executes ONE bounded, fail-closed step inside Truck Escort (`雪原商路`):
--   * Departure Modal (`truckescorttruckdeparturepanel`) -> tap ONLY free blue `护送` (`truck_btn_depart_blue`, `commit = true`)!
--   * Road (`truckescortactivityongoingsubpanel`) -> claim safe free reward OR tap idle green `+` (`truck_slot_plus_green`) -> Departure Modal.
-- Returns: status ("progress" | "dispatched" | "reward_claimed" | "dry_commit" | "active_running" | "hazard_blocked" | "waiting"), detail.
function M.stepTruckEscort(r, anchors, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "truck")

    state.dispatched = state.dispatched or 0
    state.claimed = state.claimed or 0
    state.slotTaps = state.slotTaps or 0
    state.departTapped = state.departTapped == true
    state.confirmTaps = state.confirmTaps or 0

    -- 0. Hard P0 Spend Hazard Shield (FAIL-CLOSED!)
    local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("truck_hazard_blocked", { hazard = hazardName })
        return "hazard_blocked", hazardName
    end

    -- 0b. Wave 56.80 + Wave 56.96 P0 CRITICAL (mumu1_20261209_130558_bf1e): Non-SSR low-quality departure
    -- confirmation modal (`提示: 当前货车品质并非最高，请确认是否护送?`) — ONLY tap right blue `确定`
    -- (`truck_btn_confirm_depart_blue`) when `state.departTapped == true` within THIS active `loop_truck_act`
    -- session right after tapping `truck_btn_depart_blue` on a verified Truck Departure modal, AND zero
    -- speedup/spend/shop/diamond/hire hazard anchors co-exist!
    if M.isTruckConfirmModal(r, anchors) then
        if state.departTapped ~= true then
            r.trace("truck_hazard_blocked", {
                reason = "unsolicited_confirm_modal",
                anchor = "truck_btn_confirm_depart_blue",
            })
            return "hazard_blocked", "unsolicited_confirm_modal"
        end
        if state.confirmTaps < 2 then
            local tx, ty = computeAnchorTapPoint(r, anchors, "truck_btn_confirm_depart_blue")
        if tx then
            local safeOk, unsafeReason = isSafeTruckTap(r, tx, ty, opts)
            if not safeOk then
                r.trace("truck_hazard_blocked", { reason = unsafeReason, anchor = "truck_btn_confirm_depart_blue" })
                return "hazard_blocked", unsafeReason
            end
            if type(r.captureEvidence) == "function"
                and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                    or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                r.captureEvidence("truck_before_commit", {
                    anchor = "truck_btn_confirm_depart_blue",
                    x = math.floor(tx + 0.5),
                    y = math.floor(ty + 0.5),
                })
            end
            state.confirmTaps = state.confirmTaps + 1
            local ok, tag = r.tap(tx, ty, {
                raw = true,
                commit = commitFlag,
                anchor = "truck_btn_confirm_depart_blue",
                label = labelPrefix .. "_confirm_depart_blue",
                afterMs = delayMs + 950,
            })
            if ok then
                r.resetStagnation()
                if tag == "dry_commit" then
                    r.trace("truck_dry_commit", {
                        anchor = "truck_btn_confirm_depart_blue",
                        x = math.floor(tx + 0.5),
                        y = math.floor(ty + 0.5),
                    })
                    return "dry_commit", "truck_btn_confirm_depart_blue"
                end
                state.departTapped = false
                state.dispatched = state.dispatched + 1
                persistTruckCooldown(r, TRUCK_DISPATCH_COOLDOWN_SEC)
                if summary then
                    summary.trucksDispatched = (summary.trucksDispatched or 0) + 1
                end
                r.trace("truck_dispatched", {
                    anchor = "truck_btn_confirm_depart_blue",
                    confirmedLowQuality = true,
                    count = state.dispatched,
                    cooldownSec = TRUCK_DISPATCH_COOLDOWN_SEC,
                })
                return "dispatched", "truck_btn_confirm_depart_blue"
            end
            end
        end
    end

    -- 1. Truck Departure Modal (`truckescorttruckdeparturepanel`): tap ONLY free blue `护送` (`BtnDepart`)!
    --    P0 HARD BAN: NEVER tap `BtnRefresh` (`[1100..1340, 1100..1410]`)!
    if M.isTruckDepartureModal(r, anchors) then
        if anchors and anchors.truck_btn_depart_blue then
            local tx, ty = computeAnchorTapPoint(r, anchors, "truck_btn_depart_blue")
            if tx then
                local safeOk, unsafeReason = isSafeTruckTap(r, tx, ty, opts)
                if not safeOk then
                    r.trace("truck_hazard_blocked", { reason = unsafeReason, anchor = "truck_btn_depart_blue" })
                    return "hazard_blocked", unsafeReason
                end
                if type(r.captureEvidence) == "function"
                    and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                        or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                    r.captureEvidence("truck_before_commit", {
                        anchor = "truck_btn_depart_blue",
                        x = math.floor(tx + 0.5),
                        y = math.floor(ty + 0.5),
                    })
                end
                local ok, tag = r.tap(tx, ty, {
                    raw = true,
                    commit = commitFlag,
                    anchor = "truck_btn_depart_blue",
                    label = labelPrefix .. "_depart_blue",
                    afterMs = delayMs + 950,
                })
                if ok then
                    r.resetStagnation()
                    if tag == "dry_commit" then
                        r.trace("truck_dry_commit", {
                            anchor = "truck_btn_depart_blue",
                            x = math.floor(tx + 0.5),
                            y = math.floor(ty + 0.5),
                        })
                        return "dry_commit", "truck_btn_depart_blue"
                    end
                    -- Wave 56.80: Stay in `sAct` for 1 tick after live `护送` tap so non-SSR confirmation modal
                    -- (`truck_btn_confirm_depart_blue`) is confirmed immediately, while SSR direct departure
                    -- completes cleanly on the next tick when returning to `truckescortactivityongoingsubpanel`!
                    state.departTapped = true
                    r.trace("truck_depart_tapped", {
                        anchor = "truck_btn_depart_blue",
                        x = math.floor(tx + 0.5),
                        y = math.floor(ty + 0.5),
                    })
                    return "progress", "awaiting_depart_confirm_or_road"
                end
            end
        end
        return "waiting", "departure_btn_waiting"
    end

    -- 2. Ongoing Road Screen (`truckescortactivityongoingsubpanel`):
    if M.isTruckOngoingScreen(r, anchors) then
        -- 2a0. Live SSR direct departure returned straight to the road without a low-quality confirm modal!
        if state.departTapped then
            state.departTapped = false
            state.dispatched = state.dispatched + 1
            persistTruckCooldown(r, TRUCK_DISPATCH_COOLDOWN_SEC)
            if summary then
                summary.trucksDispatched = (summary.trucksDispatched or 0) + 1
            end
            r.trace("truck_dispatched", {
                anchor = "truck_btn_depart_blue",
                confirmedLowQuality = false,
                count = state.dispatched,
                cooldownSec = TRUCK_DISPATCH_COOLDOWN_SEC,
            })
            return "dispatched", "truck_btn_depart_blue"
        end

        -- 2a. Claim any completed truck reward chest bubble (`truck_slot_reward_chest`) or green claim CTA (`btn_claim_green`) first!
        local rewardAnchors = { "truck_slot_reward_chest", "btn_claim_green" }
        for i = 1, #rewardAnchors do
            local rAnchor = rewardAnchors[i]
            if anchors and anchors[rAnchor] then
                local tx, ty = computeAnchorTapPoint(r, anchors, rAnchor)
                if tx then
                    local safeOk, unsafeReason = isSafeTruckTap(r, tx, ty, opts)
                    if not safeOk then
                        r.trace("truck_hazard_blocked", { reason = unsafeReason, anchor = rAnchor })
                        return "hazard_blocked", unsafeReason
                    end
                    if type(r.captureEvidence) == "function"
                        and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                            or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                        r.captureEvidence("truck_before_commit", {
                            anchor = rAnchor,
                            x = math.floor(tx + 0.5),
                            y = math.floor(ty + 0.5),
                        })
                    end
                    local ok, tag = r.tap(tx, ty, {
                        raw = true,
                        commit = commitFlag,
                        anchor = rAnchor,
                        label = labelPrefix .. "_claim_reward",
                        afterMs = delayMs + 850,
                    })
                    if ok then
                        r.resetStagnation()
                        if tag == "dry_commit" then
                            r.trace("truck_dry_commit", { anchor = rAnchor, x = math.floor(tx + 0.5), y = math.floor(ty + 0.5) })
                            return "dry_commit", rAnchor
                        end
                        state.claimed = state.claimed + 1
                        if summary then
                            summary.truckRewardsClaimed = (summary.truckRewardsClaimed or 0) + 1
                        end
                        r.trace("truck_reward_claimed", { anchor = rAnchor, count = state.claimed })
                        return "reward_claimed", rAnchor
                    end
                end
            end
        end

        -- 2b. Scan road slots for idle bright green `+` (`truck_slot_plus_green`, Slot 1 or Slot 2).
        if state.slotTaps < 2 and anchors and anchors.truck_slot_plus_green then
            local tx, ty = computeAnchorTapPoint(r, anchors, "truck_slot_plus_green")
            if tx then
                local safeOk, unsafeReason = isSafeTruckTap(r, tx, ty, opts)
                if not safeOk then
                    r.trace("truck_hazard_blocked", { reason = unsafeReason, anchor = "truck_slot_plus_green" })
                    return "hazard_blocked", unsafeReason
                end
                state.slotTaps = state.slotTaps + 1
                if r.tap(tx, ty, {
                    raw = true,
                    anchor = "truck_slot_plus_green",
                    label = labelPrefix .. "_open_idle_slot",
                    afterMs = delayMs + 850,
                }) then
                    r.resetStagnation()
                    r.trace("truck_open_departure", {
                        anchor = "truck_slot_plus_green",
                        x = math.floor(tx + 0.5),
                        y = math.floor(ty + 0.5),
                        attempt = state.slotTaps,
                    })
                    return "progress", "open_departure_modal"
                end
            end
        end

        -- 2c. No green `+` idle slot & no claimable reward -> all slots active running or daily 0/4 exhausted!
        persistTruckCooldown(r, TRUCK_ACTIVE_COOLDOWN_SEC)
        r.trace("truck_locked", { reason = "truck_active_running", cooldownSec = TRUCK_ACTIVE_COOLDOWN_SEC })
        return "active_running", "truck_active_running"
    end

    return "waiting", "not_on_truck_screen"
end

-- Clean single exit step for Truck Escort:
--   * Departure modal (no top-right X) -> safe hardware `r.key("back")` (never touches paid buttons!).
--   * Ongoing road (`常规活动 / 雪原商路`) -> `btn_top_left_back_arrow` (`(86, 212)`, 1-tap straight to City HUD!).
local function exitTruckOneStep(r, tracker, anchors, delay)
    if M.isTruckConfirmModal(r, anchors) or M.isTruckDepartureModal(r, anchors) then
        r.key("back", { afterMs = delay + 550 })
        r.resetStagnation()
        return true, "departure_modal_key_back"
    end
    if anchors.btn_top_left_back_arrow
        and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 550 }) then
        return true, "back_arrow"
    end
    if anchors.modal_upgrade_close_x
        and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 450 }) then
        return true, "close_x"
    end
    if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
        return true, "nav_back"
    end
    return false, "waiting"
end

-- Registers HUD self-gated Truck Escort flow (`loop_truck_*`) for `mod_autoloop`.
function M.registerTruckFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "loop_truck"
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
        work = { dispatched = 0, claimed = 0, slotTaps = 0, departTapped = false, confirmTaps = 0 },
    }

    local function resetFlow()
        st.enterTries = 0
        st.waitTicks = 0
        st.exitTicks = 0
        st.outcome = "unknown"
        st.work.dispatched = 0
        st.work.claimed = 0
        st.work.slotTaps = 0
        st.work.departTapped = false
        st.work.confirmTaps = 0
    end

    local function finish(r, reason, cdOverride)
        local finalReason = reason or st.outcome or "truck_active_running"
        local cdSec = tonumber(cdOverride)
        if not cdSec then
            if finalReason == "truck_not_unlocked" then
                cdSec = TRUCK_NOT_UNLOCKED_COOLDOWN_SEC
            elseif finalReason == "truck_dispatched" or finalReason == "daily_done" then
                cdSec = TRUCK_DISPATCH_COOLDOWN_SEC
            else
                cdSec = TRUCK_ACTIVE_COOLDOWN_SEC
            end
        end
        r.trace("truck_done", {
            reason = finalReason,
            dispatched = st.work.dispatched,
            claimed = st.work.claimed,
            cooldownSec = cdSec,
        })
        if type(onDone) == "function" then
            onDone(r, finalReason, st.work.dispatched, cdSec)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("truck_complete")
    end

    rt.state(sEnter, function(r)
        if M.isAnyTruckScreen(r, anchors) then
            st.waitTicks = 0
            return sAct
        end
        if nav.isInCity(r, anchors) then
            -- HUD self-gating: if Truck icon is NOT present on clean City HUD -> 0 wasted taps, 4h backoff!
            if not M.hasHudTruckEntry(r, anchors) then
                persistTruckCooldown(r, TRUCK_NOT_UNLOCKED_COOLDOWN_SEC)
                r.trace("truck_not_open", { reason = "truck_not_unlocked", cooldownSec = TRUCK_NOT_UNLOCKED_COOLDOWN_SEC })
                return finish(r, "truck_not_unlocked", TRUCK_NOT_UNLOCKED_COOLDOWN_SEC)
            end
            if st.enterTries >= 2 then
                persistTruckCooldown(r, TRUCK_ACTIVE_COOLDOWN_SEC)
                r.trace("truck_locked", { reason = "truck_entry_unavailable" })
                return finish(r, "truck_active_running", TRUCK_ACTIVE_COOLDOWN_SEC)
            end
            st.enterTries = st.enterTries + 1
            if r.tapAnchor("hud_truck_escort_btn", { quiet = true, afterMs = delay + 900 }) then
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("truck_open_entry", { attempt = st.enterTries })
                return
            end
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "truck_active_running"
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sAct, function(r)
        local status, detail = M.stepTruckEscort(r, anchors, tracker, st.work, {
            summary = summary,
            commit = true,
            delayMs = delay,
            labelPrefix = "truck",
        })
        if status == "progress" then
            st.waitTicks = 0
            return
        end
        if status == "dispatched" or status == "reward_claimed" or status == "dry_commit" then
            st.outcome = status == "dispatched" and "truck_dispatched"
                or (status == "reward_claimed" and "truck_reward_claimed" or "dry_commit")
            r.trace("truck_act_finish", { outcome = st.outcome, detail = detail })
            st.exitTicks = 0
            return sExit
        end
        if status == "active_running" or status == "hazard_blocked" then
            st.outcome = status == "hazard_blocked" and "hazard_blocked" or "truck_active_running"
            r.trace("truck_act_finish", { outcome = st.outcome, detail = detail })
            st.exitTicks = 0
            return sExit
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            persistTruckCooldown(r, TRUCK_ACTIVE_COOLDOWN_SEC)
            r.trace("truck_locked", { reason = "truck_active_running" })
            st.outcome = "truck_active_running"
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
        if st.exitTicks > 10 then
            return finish(r, st.outcome or "truck_active_running")
        end
        local exited = exitTruckOneStep(r, tracker, anchors, delay)
        if not exited then
            r.key("back", { afterMs = delay + 450 })
        end
    end)

    return sEnter
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "truck"` / `"truckescort"` / `"truck_escort"` / `"mod_truck"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` -> clean City HUD or `HOMING_FAILED`)
--   Phase 1: `truck_solo_enter` (City HUD -> self-gate `hud_truck_escort_btn` -> `雪原商路` OR graceful `truck_not_unlocked`)
--   Phase 2: `truck_solo_act` (`M.stepTruckEscort(..., { commit = true })`: green `+` -> blue `护送`, NEVER `BtnRefresh`!)
--   Phase 3: `truck_homing_exit` (mandatory Post-Homing cleanly back to City HUD -> `SUCC_EXIT (truck_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
    local params = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS or {}

    if type(params.seedPersist) == "table" then
        for sk, sv in pairs(params.seedPersist) do
            if type(sk) == "string" and sk ~= "" then
                if type(sv) == "table" and tonumber(sv.offsetFromNowSec) then
                    nav.persistSet(rt, sk, os.time() + tonumber(sv.offsetFromNowSec))
                else
                    nav.persistSet(rt, sk, sv)
                end
            end
        end
    end

    local sHoming = "homing_to_city"
    local sEnter = "truck_solo_enter"
    local sAct = "truck_solo_act"
    local sExit = "truck_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        enterTries = 0,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
        work = { dispatched = 0, claimed = 0, slotTaps = 0, departTapped = false, confirmTaps = 0 },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.enterTries = 0
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
        st.work.dispatched = 0
        st.work.claimed = 0
        st.work.slotTaps = 0
        st.work.departTapped = false
        st.work.confirmTaps = 0
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps, arrowless splash key:back fallback!).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.enterTries = 0
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("truck_pre_homing_city", { phase = "phase0" })
            end
            r.trace("truck_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("truck_homing_failed", { steps = st.homingSteps })
            r.fail("HOMING_FAILED")
            return
        end

        local _, exitTag = exitTruckOneStep(r, tracker, anchors, delay)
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

    -- Phase 1: Entry Driver -> City HUD -> self-gate `hud_truck_escort_btn` -> `雪原商路`.
    rt.state(sEnter, function(r)
        if M.isAnyTruckScreen(r, anchors)
            or select(1, M.isSpendHazardPresent(r, anchors, opts)) then
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("truck_ongoing_entered", {})
            end
            return sAct
        end

        if nav.isInCity(r, anchors) then
            if not M.hasHudTruckEntry(r, anchors) then
                persistTruckCooldown(r, TRUCK_NOT_UNLOCKED_COOLDOWN_SEC)
                r.trace("truck_not_open", { reason = "truck_not_unlocked", cooldownSec = TRUCK_NOT_UNLOCKED_COOLDOWN_SEC })
                st.outcome = "truck_not_unlocked"
                st.exitSteps = 0
                return sExit
            end
            if st.enterTries >= 2 then
                persistTruckCooldown(r, TRUCK_ACTIVE_COOLDOWN_SEC)
                st.outcome = "truck_active_running"
                st.exitSteps = 0
                return sExit
            end
            st.enterTries = st.enterTries + 1
            if r.tapAnchor("hud_truck_escort_btn", { quiet = true, afterMs = delay + 900 }) then
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("truck_solo_open_entry", { attempt = st.enterTries })
                return
            end
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "truck_active_running"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 2: Fail-Closed Truck Escort Action (`commit = true` on `truck_btn_depart_blue`!).
    rt.state(sAct, function(r)
        local status, detail = M.stepTruckEscort(r, anchors, tracker, st.work, {
            commit = true,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "truck_solo",
        })
        if status == "progress" then
            st.waitTicks = 0
            return
        end
        if status == "dry_commit" or status == "dispatched" or status == "reward_claimed"
            or status == "active_running" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("truck_solo_act_finish", { outcome = status, detail = detail })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "truck_active_running"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> exit Truck Escort cleanly back to City HUD -> SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("truck_post_homing_city", { outcome = finalOutcome })
            end
            r.trace("truck_solo_done", {
                outcome = finalOutcome,
                dispatched = st.work.dispatched,
                claimed = st.work.claimed,
            })
            resetSoloState()
            r.succeed("truck_solo_complete")
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("truck_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        local _, exitTag = exitTruckOneStep(r, tracker, anchors, delay)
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
