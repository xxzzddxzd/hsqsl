-- whiteout/mod_accel_ops.lua
-- N_accel_ops: 4-Line Free Speedup Orchestrator (Hospital / Construction / Research / Troops) (`ISS-ae4942b2`, Wave 56.60 / Ops Wave 25 — 31 / 39 = 79.5%!).
-- Composes `shared_queue` (`S5_queue`), `shared_accel` (`S8_accel`), and `common_nav` (`nav.persistGet/Set` — 100% `gmEngine 1.4.0` Clean-VM Ready, ZERO `_G.GM_*` globals!).
-- Empirically verified on Lead `phone` (Lv.14 `1440x3200`, `p5_phone_accel_ops_01..07.png`, `verifiedRuntimeEdges: 114`):
--   - Priority 1 (Hospital): Active Hospital healing (`hospital_screen_marker` + speedup CTA or City HUD wounded bubble check) -> `accel_ops_hospital_boosted`
--   - Priority 2 (Construction / Furnace): Quick-Queue `quick_queue_builder1_busy_go` (strictly excluding idle & 2nd Queue Hire!) -> radial/sheet Speedup -> `accel_ops_build_boosted`
--   - Priority 3 (Academy Research): Quick-Queue `quick_queue_research_busy_go` (0/296 FP!) -> radial `btn_building_radial_speedup` -> `研究加速` -> `accel_ops_research_boosted`
--   - Priority 4 (Barracks Troops): Quick-Queue `quick_queue_troop_busy_go` (0/295 FP, y1=1431 >= 26px below 2nd Queue Hire!) -> radial `btn_building_radial_speedup` -> `accel_ops_troops_boosted`
-- P0 ZERO-SPEND IRON LAW (NON-NEGOTIABLE):
--   1. STRICTLY NEVER taps yellow `立即完成 💎` (`btn_diamond_instant_yellow`, `btn_instant_finish_diamond_bottom`, radial `⚡ 立即完成`),
--      yellow `购买并使用` (`btn_buy_use_yellow`), bottom `一键补齐所有`, or 2nd Construction Queue hire (`modal_hire_builder_queue`, `[660..875, 1265..1405]`)!
--   2. Enforces `>= 24px` hazard clearance (`isSpendHazardPresent` + `isSafeRadialTap` + `shared_accel` safe-target guard) and caps every visit at bounded burst (`maxSpeedupsPerVisit = 6`, solo `1`).
--   3. EVERY irreversible free speedup consumption tap passes `{ commit = true }` + `r.captureEvidence(...)` via `shared_accel.stepAccelerate`.
--   4. Immediately closes modal via `shared_accel.exitAccelModal` / `modal_upgrade_close_x` on `modal_speedup_empty_prompt` or 0 blue speedups,
--      emitting Wave 39 telemetry (`accel_ops_no_speedups` / `accel_ops_no_active_queue` / `accel_ops_locked`) and persisting `1800s`–`3600s` cooldown via `nav.persistSet(r, "accel_ops_done_ts", os.time())`.
--   5. PR #48 3-Phase Homing Solo Driver (`M.registerSoloTestFlow`) active strictly when `soloModule == "accel_ops"` or `"mod_accel_ops"`.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk, `crossSliceGlobalCount: 0`.

local nav = require("whiteout.common_nav")
local sharedQueue = require("whiteout.shared_queue")
local sharedAccel = require("whiteout.shared_accel")
local modMacroPlan = require("whiteout.mod_macro_plan")

local M = {}

local ACCEL_OPS_ACTIVE_COOLDOWN_SEC = 1800 -- 30m after boosting
local ACCEL_OPS_EMPTY_COOLDOWN_SEC = 3600  -- 60m when out of speedups / idle / locked
local DEFAULT_MAX_SPEEDUPS_PER_VISIT = 6

local ACCEL_OPS_BLOCKING_HAZARDS = {
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "modal_hire_builder_queue",
    "modal_get_more_header",
    "btn_diamond_instant_yellow",
    "btn_buy_use_yellow",
}

local RADIAL_SPEEDUP_ANCHORS = {
    "btn_building_radial_speedup",
    "btn_furnace_speedup_bottom_right",
    "btn_furnace_speedup_left_half",
}

local LINE_BOOST_EVENT = {
    hospital = "accel_ops_hospital_boosted",
    build = "accel_ops_build_boosted",
    research = "accel_ops_research_boosted",
    troops = "accel_ops_troops_boosted",
}

local function pointToRectDist(px, py, rect)
    local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
    local dx = 0
    if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
    local dy = 0
    if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
    return math.sqrt(dx * dx + dy * dy)
end

-- P0 Fail-Closed Spend Hazard Detector for Speedup Modals & Queue Transitions.
function M.isSpendHazardPresent(r, anchors, opts)
    opts = opts or {}
    if not anchors then
        return false, nil
    end
    local list = opts.blockingHazardAnchors or ACCEL_OPS_BLOCKING_HAZARDS
    for i = 1, #list do
        local name = list[i]
        if anchors[name] and r.exists(name, { quiet = true }) then
            return true, name
        end
    end
    local accelHit, accelName = sharedAccel.isDiamondSpeedupHazard(r, anchors, opts)
    if accelHit then
        return true, accelName
    end
    -- If yellow diamond bottom instant-finish appears WITHOUT any whitelisted free blue speedup button,
    -- fail-closed as a blocking diamond hazard!
    if anchors.btn_instant_finish_diamond_bottom
        and r.exists("btn_instant_finish_diamond_bottom", { quiet = true })
        and not (anchors.btn_speedup_use_blue and r.exists("btn_speedup_use_blue", { quiet = true }))
        and not (anchors.btn_building_radial_speedup and r.exists("btn_building_radial_speedup", { quiet = true }))
        and not (anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }))
        and not (anchors.btn_furnace_speedup_left_half and r.exists("btn_furnace_speedup_left_half", { quiet = true })) then
        return true, "btn_instant_finish_diamond_bottom"
    end
    return false, nil
end

-- Enforces `>= 24px` geometric clearance from ALL P0 diamond/hire buttons on radials, sheets & Hospital.
local function isSafeRadialOrSheetTarget(r, tx, ty, opts)
    opts = opts or {}
    local sx, sy = r.getScale()
    sx = sx or 1.0
    sy = sy or 1.0
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)

    -- Guard 1: Radial left-adjacent diamond `⚡ 立即完成` hexagon (`[490..700, 2020..2260]` center-anchored).
    local rx1, ry1 = r.mapPoint(490, 2020, "center")
    local rx2, ry2 = r.mapPoint(700, 2260, "center")
    if pointToRectDist(tx, ty, { rx1, ry1, rx2, ry2 }) < safeMargin then
        return false, "radial_diamond_instant_zone"
    end

    -- Guard 2: Hospital bottom-center yellow `BtnCompleteNow` (`[323..843, 2966..3146]` bottom-anchored).
    local hx1, hy1 = r.mapPoint(323, 2966, "bottom")
    local hx2, hy2 = r.mapPoint(843, 3146, "bottom")
    if pointToRectDist(tx, ty, { hx1, hy1, hx2, hy2 }) < safeMargin then
        return false, "hospital_diamond_complete_now_zone"
    end

    -- Guard 3: Quick-Queue 2nd Builder Queue Hire (`[660..875, 1265..1405]` left-anchored).
    local bx1, by1 = r.mapPoint(660, 1265, "left")
    local bx2, by2 = r.mapPoint(875, 1405, "left")
    if pointToRectDist(tx, ty, { bx1, by1, bx2, by2 }) < safeMargin then
        return false, "second_builder_hire_zone"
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

-- Safely taps a visible radial / sheet Speedup CTA (`btn_building_radial_speedup`, `btn_furnace_speedup_bottom_right`,
-- `btn_furnace_speedup_left_half`) with `>= 24px` diamond-hazard exclusion.
local function tryOpenSpeedupModalFromBuilding(r, anchors, delayMs, opts)
    for i = 1, #RADIAL_SPEEDUP_ANCHORS do
        local name = RADIAL_SPEEDUP_ANCHORS[i]
        local spec = anchors and anchors[name]
        if spec then
            local px, py, m = r.find(name, { quiet = true })
            if px then
                local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                local tx, ty = px + ox * sx, py + oy * sy
                local safeOk, unsafeReason = isSafeRadialOrSheetTarget(r, tx, ty, opts)
                if safeOk then
                    if r.tap(tx, ty, {
                        raw = true,
                        anchor = name,
                        label = "accel_ops_open_" .. name,
                        afterMs = delayMs + 750,
                    }) then
                        r.resetStagnation()
                        return true, name
                    end
                else
                    r.trace("accel_ops_hazard_blocked", {
                        anchor = name,
                        reason = unsafeReason,
                        x = math.floor(tx + 0.5),
                        y = math.floor(ty + 0.5),
                    })
                    return false, "hazard_blocked"
                end
            end
        end
    end

    -- Empirically verified on `phone` (`p5_phone_accel_ops_03_research_jump.png`):
    -- When a hint hand (`tutorial_hand_dl`) hovers directly over the `>> 加速` hexagon (`[745..945, 2010..2260]`),
    -- it may occlude `btn_building_radial_speedup` — accept it ONLY if its computed tap point falls strictly inside
    -- the verified `>> 加速` band (NEVER `⚡ 立即完成` on the left, NEVER `训练`/`研究` on the right!).
    if anchors and anchors.tutorial_hand_dl then
        local px, py, m = r.find("tutorial_hand_dl", { quiet = true })
        if px then
            local spec = anchors.tutorial_hand_dl
            local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
            local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
            local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
            local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
            local tx, ty = px + ox * sx, py + oy * sy
            local minX, minY = r.mapPoint(745, 2010, "center")
            local maxX, maxY = r.mapPoint(945, 2260, "center")
            if tx >= minX and tx <= maxX and ty >= minY and ty <= maxY then
                local safeOk = select(1, isSafeRadialOrSheetTarget(r, tx, ty, opts))
                if safeOk and r.tap(tx, ty, {
                    raw = true,
                    anchor = "tutorial_hand_dl",
                    label = "accel_ops_radial_hand_speedup",
                    afterMs = delayMs + 750,
                }) then
                    r.resetStagnation()
                    return true, "tutorial_hand_dl_speedup"
                end
            end
        end
    end

    return false, nil
end

-- Detects whether the currently open Hospital panel has an active healing timer/speedup CTA.
local function isHospitalHealingActive(r, anchors)
    if not anchors or not nav.isHospitalScreen(r, anchors) then
        return false
    end
    if anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }) then
        return true
    end
    if anchors.btn_furnace_speedup_left_half and r.exists("btn_furnace_speedup_left_half", { quiet = true }) then
        return true
    end
    if anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }) then
        return true
    end
    return false
end

local ALL_ACCEL_LINES = { "hospital", "build", "research", "troops" }

function M.isQueueLineAllowedByPolicy(r, line, context)
    local nodeId, edgeId = sharedAccel.resolveSpeedupPolicyTarget({ queueLine = line })
    local ctx = tostring(context or "accel_ops")
    local ok, reason, meta = r.canSpend(nodeId, { edgeId = edgeId, context = ctx })
    return ok, reason, meta, nodeId, edgeId
end

function M.isAnySpeedupLineAllowed(r, context)
    local lastReason, lastMeta, lastNode, lastEdge = nil, nil, "speedup.build", "edge:speedup.build->building_upgrade"
    for i = 1, #ALL_ACCEL_LINES do
        local line = ALL_ACCEL_LINES[i]
        local ok, reason, meta, nodeId, edgeId = M.isQueueLineAllowedByPolicy(r, line, context)
        if ok then
            return true, line, nil, nil, nodeId, edgeId
        end
        if line == "build" then
            lastReason, lastMeta, lastNode, lastEdge = reason, meta, nodeId, edgeId
        end
    end
    return false, nil, lastReason, lastMeta, lastNode, lastEdge
end

-- Wave 56.96 (Ops Wave 61 / ESC-143): Declarative hub pre-dispatch helper honoring `accel_ops`
-- `params.skipWhenCurrencyDenied` (default true) paired with `M.isAnySpeedupLineAllowed`:
-- skips silently at `autoloop_hub` while all 5 speedup categories are denied in `gmide.economy.json`
-- (eliminating empty `accel_ops` dispatches) and auto-resumes immediately once any speedup line is re-enabled!
function M.shouldSkipForDeniedCurrency(r, context)
    local skipParam = true
    if r and type(r.getModuleParam) == "function" then
        local v = r.getModuleParam("accel_ops", "skipWhenCurrencyDenied", true)
        if v == false then
            skipParam = false
        end
    end
    if not skipParam then
        return false, nil
    end
    local anyAllowed, _, denyReason, _, denyNode, denyEdge = M.isAnySpeedupLineAllowed(r, context or "accel_ops")
    if anyAllowed then
        return false, nil
    end
    return true, denyReason or "policy_denied", denyNode, denyEdge
end

-- Selects highest-priority active queue from Tab 1 (`城镇`) Quick-Queue snapshot:
--   Priority 1: Hospital (handled directly via Hospital active check / City HUD bubble)
--   Priority 2: Construction / Furnace (`builder1 == "busy"`)
--   Priority 3: Academy Research (`quick_queue_research_busy_go`, strictly NOT idle!)
--   Priority 4: Barracks Troops (`quick_queue_troop_busy_go`, strictly NOT idle/done & >= 26px below Builder 2 Hire!)
function M.selectQuickQueueCandidate(r, anchors, tried, opts)
    tried = tried or {}
    opts = opts or {}
    local respectPolicy = opts.respectPolicy == true
    local spendCtx = tostring(opts.context or "accel_ops")
    local snap = sharedQueue.readCitySnapshot(r, anchors)

    local function allowLine(line, rowAnchor)
        if not respectPolicy then
            return true
        end
        local ok, reason, meta, nodeId, edgeId = M.isQueueLineAllowedByPolicy(r, line, spendCtx)
        if ok then
            return true
        end
        local logKey = line .. "_policy_logged"
        if not tried[logKey] then
            tried[logKey] = true
            r.trace("economy_spend_blocked", {
                item = nodeId,
                edge = edgeId or "",
                reason = reason or "policy_denied",
                hardForbidden = (meta and meta.hardForbidden == true) or false,
                context = spendCtx,
                anchor = rowAnchor or "btn_speedup_use_blue",
            })
            r.trace("accel_ops_queue_policy_skipped", {
                queue = line,
                item = nodeId,
                reason = reason or "policy_denied",
            })
        end
        return false
    end

    if not tried.build and snap.builder1 == "busy" and snap.builder1Anchor and allowLine("build", snap.builder1Anchor) then
        return "build", snap.builder1Anchor, snap
    end
    if not tried.research and snap.research == "busy" and snap.researchAnchor == "quick_queue_research_busy_go"
        and allowLine("research", "quick_queue_research_busy_go") then
        return "research", "quick_queue_research_busy_go", snap
    end
    if not tried.troops and snap.troops == "busy" and snap.troopsAnchor == "quick_queue_troop_busy_go"
        and allowLine("troops", "quick_queue_troop_busy_go") then
        return "troops", "quick_queue_troop_busy_go", snap
    end
    return nil, nil, snap
end

-- Executes ONE bounded free-speedup step inside an open Speedup modal (`commit = true`!), delegating strictly to `shared_accel`.
-- Emits exact Wave 39 telemetry: `accel_ops_speedup_used` + per-line `accel_ops_<line>_boosted`, OR `accel_ops_no_speedups` / `accel_ops_policy_denied` / `accel_ops_hazard_blocked`.
-- Returns: status ("dry_commit" | "used" | "done" | "no_speedups" | "policy_denied" | "hazard_blocked" | "waiting"), detail.
function M.stepAccelOps(r, anchors, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local queueLine = tostring(state.activeQueue or opts.queueLine or "build")
    local maxUses = tonumber(opts.maxSpeedupsPerVisit) or DEFAULT_MAX_SPEEDUPS_PER_VISIT
    -- Wave 56.62 (N_macro_plan advisory): Read-only cross-day strategy consultation; NEVER blocks `normal_growth`/`push` or `hospital`,
    -- and softly bounds non-hospital burst to 1 when explicit `hoard` mode is active so daily F25 progression never starves!
    local macroStrategy = modMacroPlan.getStrategy(r)
    if modMacroPlan.shouldHoardSpeedups(r, queueLine) and maxUses > 1 then
        maxUses = 1
    end
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650

    state.uses = state.uses or 0
    state.accel = state.accel or { uses = state.uses }
    state.accel.uses = state.uses

    -- 0. Hard P0 Spend / Diamond / 2nd-Queue-Hire Shield (FAIL-CLOSED!)
    local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("accel_ops_hazard_blocked", {
            queue = queueLine,
            hazard = hazardName,
            uses = state.uses,
        })
        return "hazard_blocked", hazardName
    end

    -- 0b. Overflow dialog circuit-breaker (e.g., 1h coupon triggered orange `取消` on <1h timer)
    if tracker and (tracker.speedupOverflowDismisses or 0) >= 1 then
        tracker.speedupOverflowDismisses = 0
        nav.persistSet(r, "accel_ops_done_ts", os.time())
        r.trace("accel_ops_overflow_stop", { queue = queueLine, uses = state.uses })
        return (state.uses > 0) and "done" or "no_speedups", "overflow_stop"
    end

    -- 1. Confirm Speedup modal is open
    local isOpen, modalKind = sharedAccel.isAccelModalOpen(r, anchors, opts)
    if not isOpen then
        return "waiting", "accel_modal_not_visible"
    end

    -- 2. Explicit empty prompt -> immediately persist cooldown & exit (`accel_ops_no_speedups`)
    if modalKind == "empty_prompt" then
        nav.persistSet(r, "accel_ops_done_ts", os.time())
        if state.uses == 0 then
            r.trace("accel_ops_no_speedups", {
                queue = queueLine,
                reason = "empty_prompt",
                cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC,
            })
            return "no_speedups", "empty_prompt"
        end
        return "done", "empty_after_boost"
    end

    -- 3. Bounded burst cap reached
    if state.uses >= maxUses then
        nav.persistSet(r, "accel_ops_done_ts", os.time())
        return "done", "max_speedups_reached"
    end

    -- 4. Evidence snapshot before irreversible commit (paired with `shared_accel.stepAccelerate`'s own capture + `{ commit = true }`)
    if type(r.captureEvidence) == "function"
        and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
            or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
        r.captureEvidence("accel_ops_before_commit", {
            queue = queueLine,
            uses = state.uses,
        })
    end

    -- 5. Strictly delegate free blue speedup tap to `shared_accel` (`S8_accel`, `{ commit = true }`, `>= 24px` exclusion!)
    local status, detail = sharedAccel.stepAccelerate(r, anchors, nav, tracker, state.accel, {
        summary = summary,
        queueLine = queueLine,
        context = opts.context or "accel_ops",
        commit = commitFlag,
        maxUses = maxUses,
        delayMs = delayMs,
        afterUseMs = math.min(delayMs, 420),
        sameSpotStreakCap = 12,
        paidHazardRects = opts.paidHazardRects,
        labelPrefix = "accel_ops_" .. queueLine,
    })

    if status == "dry_commit" then
        r.trace("accel_ops_dry_commit", {
            queue = queueLine,
            anchor = detail or "btn_speedup_use_blue",
        })
        return "dry_commit", detail
    end

    if status == "used" then
        state.uses = state.accel.uses or (state.uses + 1)
        if summary then
            summary.accelOpsBoosts = (summary.accelOpsBoosts or 0) + 1
        end
        nav.persistSet(r, "accel_ops_done_ts", os.time())
        r.trace("accel_ops_speedup_used", {
            queue = queueLine,
            anchor = detail or "btn_speedup_use_blue",
            uses = state.uses,
            total = summary and summary.accelOpsBoosts or state.uses,
            macroPlanMode = macroStrategy and macroStrategy.mode or "normal_growth",
        })
        local lineEvent = LINE_BOOST_EVENT[queueLine] or "accel_ops_build_boosted"
        r.trace(lineEvent, {
            queue = queueLine,
            anchor = detail or "btn_speedup_use_blue",
            uses = state.uses,
        })
        if state.uses >= maxUses then
            return "done", "max_speedups_reached"
        end
        return "used", detail
    end

    if status == "accel_hazard_blocked" then
        r.trace("accel_ops_hazard_blocked", {
            queue = queueLine,
            hazard = detail or "shared_accel_hazard",
            uses = state.uses,
        })
        return "hazard_blocked", detail
    end

    if status == "accel_policy_denied" then
        nav.persistSet(r, "accel_ops_done_ts", os.time())
        r.trace("accel_ops_policy_denied", {
            queue = queueLine,
            reason = detail or "policy_denied",
            cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC,
        })
        return "policy_denied", detail
    end

    if status == "accel_no_free_coupons" then
        nav.persistSet(r, "accel_ops_done_ts", os.time())
        if state.uses == 0 then
            r.trace("accel_ops_no_speedups", {
                queue = queueLine,
                reason = detail or "no_free_button",
                cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC,
            })
            return "no_speedups", detail
        end
        return "done", "coupons_exhausted_after_boost"
    end

    if status == "accel_done" then
        nav.persistSet(r, "accel_ops_done_ts", os.time())
        return "done", detail
    end

    return "waiting", detail
end

-- Registers low-overhead periodic 4-Line Free Speedup Orchestrator (`loop_accel_ops_*`) for `mod_autoloop`.
function M.registerAccelOpsFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "loop_accel_ops"
    local nextState = opts.nextState
    local summary = opts.summary
    local onDone = opts.onDone
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxSpeedupsPerVisit = tonumber(opts.maxSpeedupsPerVisit) or DEFAULT_MAX_SPEEDUPS_PER_VISIT

    local sEnter = prefix .. "_enter"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local st = {
        qqOpenTries = 0,
        hospitalBubbleTapped = false,
        tried = {},
        activeQueue = nil,
        jumpedQueue = false,
        centerBuildingTapped = false,
        waitTicks = 0,
        exitTicks = 0,
        outcome = "unknown",
        work = { uses = 0, activeQueue = nil, accel = { uses = 0 } },
    }

    local function resetFlow()
        st.qqOpenTries = 0
        st.hospitalBubbleTapped = false
        st.tried = {}
        st.activeQueue = nil
        st.jumpedQueue = false
        st.centerBuildingTapped = false
        st.waitTicks = 0
        st.exitTicks = 0
        st.outcome = "unknown"
        st.work.uses = 0
        st.work.activeQueue = nil
        st.work.accel.uses = 0
    end

    local function finish(r, reason)
        local finalReason = reason or st.outcome or "accel_ops_done"
        local usesCount = st.work.uses or 0
        local line = st.activeQueue or "none"
        nav.persistSet(r, "accel_ops_done_ts", os.time())
        r.trace("accel_ops_done", {
            reason = finalReason,
            queue = line,
            uses = usesCount,
        })
        if type(onDone) == "function" then
            onDone(r, finalReason, usesCount)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("accel_ops_complete")
    end

    rt.state(sEnter, function(r)
        local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
        if hazardHit then
            st.outcome = "hazard_blocked"
            r.trace("accel_ops_hazard_blocked", { phase = "enter", hazard = hazardName })
            st.exitTicks = 0
            return sExit
        end

        -- Wave 46 Economy Policy Pre-Check (ANTI-STALL): if ALL 4 speedup lines are policy-denied, emit
        -- `economy_spend_blocked` once, persist 60m cooldown, and exit cleanly without opening Quick-Queue or any modal!
        local anyLineAllowed, _, allDenyReason, allDenyMeta, allDenyNode, allDenyEdge = M.isAnySpeedupLineAllowed(r, "accel_ops")
        if not anyLineAllowed then
            st.outcome = "policy_denied"
            nav.persistSet(r, "accel_ops_done_ts", os.time())
            r.trace("economy_spend_blocked", {
                item = allDenyNode,
                edge = allDenyEdge or "",
                reason = allDenyReason or "policy_denied",
                hardForbidden = (allDenyMeta and allDenyMeta.hardForbidden == true) or false,
                context = "accel_ops",
                anchor = "btn_speedup_use_blue",
            })
            r.trace("accel_ops_policy_denied", {
                queue = "all",
                reason = allDenyReason or "policy_denied",
                cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC,
            })
            if nav.isInCity(r, anchors) and not sharedQueue.isDrawerOpen(r, anchors) then
                return finish(r, "accel_ops_policy_denied")
            end
            st.exitTicks = 0
            return sExit
        end

        if select(1, sharedAccel.isAccelModalOpen(r, anchors, opts)) then
            st.work.activeQueue = st.activeQueue or "build"
            st.waitTicks = 0
            return sAct
        end

        -- Priority 1 (Hospital): Already inside Hospital screen -> check for active healing speedup!
        if nav.isHospitalScreen(r, anchors) then
            if select(1, M.isQueueLineAllowedByPolicy(r, "hospital", "accel_ops"))
                and isHospitalHealingActive(r, anchors) then
                st.activeQueue = "hospital"
                st.work.activeQueue = "hospital"
                local opened, tag = tryOpenSpeedupModalFromBuilding(r, anchors, delay, opts)
                if opened then
                    st.waitTicks = 0
                    r.trace("accel_ops_open_speedup", { queue = "hospital", anchor = tag })
                    return sAct
                elseif tag == "hazard_blocked" then
                    st.outcome = "hazard_blocked"
                    st.exitTicks = 0
                    return sExit
                end
            end
            -- Hospital open with no active healing timer (or heal speedups policy-denied) -> back out cleanly!
            st.tried.hospital = true
            nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "accel_ops_hospital_not_healing" })
            return
        end

        -- Already focused on a building radial/sheet showing Speedup CTA -> open Speedup modal!
        if st.jumpedQueue then
            local opened, tag = tryOpenSpeedupModalFromBuilding(r, anchors, delay, opts)
            if opened then
                st.waitTicks = 0
                r.trace("accel_ops_open_speedup", { queue = st.activeQueue or "build", anchor = tag })
                return sAct
            elseif tag == "hazard_blocked" then
                st.outcome = "hazard_blocked"
                st.exitTicks = 0
                return sExit
            end
            if not sharedQueue.isDrawerOpen(r, anchors) and not st.centerBuildingTapped then
                st.centerBuildingTapped = true
                st.waitTicks = 0
                r.tap(720, 1560, {
                    attach = "center",
                    label = "accel_ops_select_centered_building",
                    afterMs = delay + 600,
                })
                r.resetStagnation()
                return
            end
        end

        -- Quick-Queue drawer open -> ensure `城镇` tab, select Priority 2 (Build) -> 3 (Research) -> 4 (Troops)!
        if sharedQueue.isDrawerOpen(r, anchors) then
            if anchors.quick_queue_tab_city_inactive
                and r.exists("quick_queue_tab_city_inactive", { quiet = true }) then
                sharedQueue.switchTab(r, anchors, "city", { delayMs = delay })
                return
            end
            local line, rowAnchor = M.selectQuickQueueCandidate(r, anchors, st.tried, {
                respectPolicy = true,
                context = "accel_ops",
            })
            if line and rowAnchor then
                local jStatus = sharedQueue.jumpToQueueRow(r, anchors, rowAnchor, {
                    commit = false,
                    delayMs = delay,
                    paidHazardRects = opts.paidHazardRects,
                    labelPrefix = "accel_ops_" .. line,
                })
                if jStatus == "jumped" then
                    st.activeQueue = line
                    st.work.activeQueue = line
                    st.tried[line] = true
                    st.jumpedQueue = true
                    st.centerBuildingTapped = false
                    st.waitTicks = 0
                    r.trace("accel_ops_select_queue", { queue = line, anchor = rowAnchor })
                    return
                elseif jStatus == "hazard_blocked" then
                    st.outcome = "hazard_blocked"
                    r.trace("accel_ops_hazard_blocked", { phase = "queue_jump", queue = line, anchor = rowAnchor })
                    st.exitTicks = 0
                    return sExit
                end
            end
            -- None of the 4 allowed queues are active -> emit `accel_ops_no_active_queue` & exit cleanly!
            st.outcome = "no_active_queue"
            nav.persistSet(r, "accel_ops_done_ts", os.time())
            r.trace("accel_ops_no_active_queue", { cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC })
            sharedQueue.closeDrawer(r, anchors, nav, tracker, { delayMs = delay })
            st.exitTicks = 0
            return sExit
        end

        -- On City HUD:
        if nav.isInCity(r, anchors) and not st.jumpedQueue then
            -- Priority 1 check: if City Hospital wounded/healing bubble is visible (and strictly clear of HUD paid rail!), inspect once
            if not st.tried.hospital and not st.hospitalBubbleTapped
                and select(1, M.isQueueLineAllowedByPolicy(r, "hospital", "accel_ops"))
                and anchors.signal_city_hospital_wounded_bubble then
                local tappedHosp, hospStatus = nav.tapSafeCityBubble(r, tracker, anchors, "signal_city_hospital_wounded_bubble", { afterMs = delay + 750 })
                if tappedHosp then
                    st.hospitalBubbleTapped = true
                    st.activeQueue = "hospital"
                    st.work.activeQueue = "hospital"
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("accel_ops_check_hospital", {})
                    return
                elseif hospStatus == "hud_zone_blocked" then
                    st.tried.hospital = true
                end
            end

            -- Otherwise open Left Quick-Queue Drawer (`S5_queue`)
            if not sharedQueue.hasQuickQueueTab(r, anchors) then
                st.outcome = "locked"
                nav.persistSet(r, "accel_ops_done_ts", os.time())
                r.trace("accel_ops_locked", { reason = "quick_queue_not_unlocked", cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC })
                return finish(r, "accel_ops_locked")
            end
            if st.qqOpenTries >= 2 then
                st.outcome = "no_active_queue"
                nav.persistSet(r, "accel_ops_done_ts", os.time())
                r.trace("accel_ops_no_active_queue", { reason = "quick_queue_open_failed", cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC })
                return finish(r, "accel_ops_no_active_queue")
            end
            st.qqOpenTries = st.qqOpenTries + 1
            if sharedQueue.openDrawer(r, anchors, nav, tracker, { delayMs = delay }) then
                st.waitTicks = 0
                r.trace("accel_ops_open_quick_queue", { attempt = st.qqOpenTries })
                return
            end
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "no_active_queue"
            nav.persistSet(r, "accel_ops_done_ts", os.time())
            r.trace("accel_ops_no_active_queue", { reason = "enter_wait_timeout", cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC })
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sAct, function(r)
        local status, detail = M.stepAccelOps(r, anchors, tracker, st.work, {
            summary = summary,
            queueLine = st.activeQueue,
            maxSpeedupsPerVisit = maxSpeedupsPerVisit,
            commit = true,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
        })

        if status == "used" then
            st.waitTicks = 0
            return
        end
        if status == "dry_commit" or status == "done" or status == "no_speedups"
            or status == "policy_denied" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("accel_ops_act_finish", {
                queue = st.activeQueue or "unknown",
                outcome = status,
                detail = detail,
                uses = st.work.uses,
            })
            st.exitTicks = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = (st.work.uses > 0) and "done" or "no_speedups"
            if st.work.uses == 0 then
                nav.persistSet(r, "accel_ops_done_ts", os.time())
                r.trace("accel_ops_no_speedups", {
                    queue = st.activeQueue or "unknown",
                    reason = "act_wait_timeout",
                    cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC,
                })
            end
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not sharedQueue.isDrawerOpen(r, anchors) then
            return finish(r, st.outcome)
        end
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks > 8 then
            return finish(r, st.outcome or "exit_timeout")
        end
        sharedAccel.exitAccelModal(r, anchors, nav, tracker, { delayMs = delay })
    end)

    return sEnter
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "accel_ops"` or `"mod_accel_ops"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` + `onIntelMap` / `_closeXStreak` guard -> clean City HUD)
--   Phase 1: `accel_ops_solo_enter` (4-Line priority Hospital -> Build -> Research -> Troops -> Speedup modal, or graceful `accel_ops_locked` / `accel_ops_no_active_queue`)
--   Phase 2: `accel_ops_solo_act` (`M.stepAccelOps(..., { commit = true, maxSpeedupsPerVisit = 1 })`)
--   Phase 3: `accel_ops_homing_exit` (clean Speedup modal dismiss via `sharedAccel.exitAccelModal` + mandatory Post-Homing to City HUD -> `SUCC_EXIT (accel_ops_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
    local maxSoloSpeedups = tonumber(opts.maxSoloSpeedups) or 1

    local sHoming = "homing_to_city"
    local sEnter = "accel_ops_solo_enter"
    local sAct = "accel_ops_solo_act"
    local sExit = "accel_ops_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        qqOpenTries = 0,
        hospitalBubbleTapped = false,
        tried = {},
        activeQueue = nil,
        jumpedQueue = false,
        centerBuildingTapped = false,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
        work = { uses = 0, activeQueue = nil, accel = { uses = 0 } },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.qqOpenTries = 0
        st.hospitalBubbleTapped = false
        st.tried = {}
        st.activeQueue = nil
        st.jumpedQueue = false
        st.centerBuildingTapped = false
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
        st.work.uses = 0
        st.work.activeQueue = nil
        st.work.accel.uses = 0
    end

    local function exitOneStep(r)
        local onIntelMap = anchors.intel_screen_marker and r.exists("intel_screen_marker", { quiet = true })
        if onIntelMap and anchors.btn_top_left_back_arrow
            and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 550 }) then
            tracker._closeXStreak = 0
            return false, "back_arrow_intel"
        end
        return sharedAccel.exitAccelModal(r, anchors, nav, tracker, { delayMs = delay })
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps, arrowless splash key:back fallback!).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not sharedQueue.isDrawerOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.qqOpenTries = 0
            st.hospitalBubbleTapped = false
            st.tried = {}
            st.activeQueue = nil
            st.jumpedQueue = false
            st.centerBuildingTapped = false
            st.waitTicks = 0
            tracker._closeXStreak = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("accel_ops_pre_homing_city", { phase = "phase0" })
            end
            r.trace("accel_ops_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("accel_ops_homing_failed", { steps = st.homingSteps })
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

    -- Phase 1: 4-Line Entry Driver -> Hospital -> Build -> Research -> Troops -> Speedup modal.
    rt.state(sEnter, function(r)
        if select(1, M.isSpendHazardPresent(r, anchors, opts))
            or select(1, sharedAccel.isAccelModalOpen(r, anchors, opts)) then
            st.work.activeQueue = st.activeQueue or "build"
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("accel_ops_modal_entered", { queue = st.work.activeQueue })
            end
            return sAct
        end

        -- Priority 1 (Hospital): Already inside Hospital screen
        if nav.isHospitalScreen(r, anchors) then
            if isHospitalHealingActive(r, anchors) then
                st.activeQueue = "hospital"
                st.work.activeQueue = "hospital"
                local opened, tag = tryOpenSpeedupModalFromBuilding(r, anchors, delay, opts)
                if opened then
                    st.waitTicks = 0
                    r.trace("accel_ops_solo_open_speedup", { queue = "hospital", anchor = tag })
                    return sAct
                elseif tag == "hazard_blocked" then
                    st.outcome = "hazard_blocked"
                    st.exitSteps = 0
                    return sExit
                end
            end
            st.tried.hospital = true
            nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "accel_ops_solo_hospital_not_healing" })
            return
        end

        -- Already focused on an active building/radial -> open Speedup modal!
        if st.jumpedQueue then
            local opened, tag = tryOpenSpeedupModalFromBuilding(r, anchors, delay, opts)
            if opened then
                st.waitTicks = 0
                r.trace("accel_ops_solo_open_speedup", { queue = st.activeQueue or "build", anchor = tag })
                return sAct
            elseif tag == "hazard_blocked" then
                st.outcome = "hazard_blocked"
                st.exitSteps = 0
                return sExit
            end
            if not sharedQueue.isDrawerOpen(r, anchors) and not st.centerBuildingTapped then
                st.centerBuildingTapped = true
                st.waitTicks = 0
                r.tap(720, 1560, {
                    attach = "center",
                    label = "accel_ops_solo_select_building",
                    afterMs = delay + 600,
                })
                r.resetStagnation()
                return
            end
        end

        -- Quick-Queue drawer open -> enforce Priority 2 (Build) -> 3 (Research) -> 4 (Troops)
        if sharedQueue.isDrawerOpen(r, anchors) then
            if anchors.quick_queue_tab_city_inactive
                and r.exists("quick_queue_tab_city_inactive", { quiet = true }) then
                sharedQueue.switchTab(r, anchors, "city", { delayMs = delay })
                return
            end
            local line, rowAnchor = M.selectQuickQueueCandidate(r, anchors, st.tried)
            if line and rowAnchor then
                local jStatus = sharedQueue.jumpToQueueRow(r, anchors, rowAnchor, {
                    commit = false,
                    delayMs = delay,
                    paidHazardRects = opts.paidHazardRects,
                    labelPrefix = "accel_ops_solo_" .. line,
                })
                if jStatus == "jumped" then
                    st.activeQueue = line
                    st.work.activeQueue = line
                    st.tried[line] = true
                    st.jumpedQueue = true
                    st.centerBuildingTapped = false
                    st.waitTicks = 0
                    r.trace("accel_ops_solo_select_queue", { queue = line, anchor = rowAnchor })
                    return
                elseif jStatus == "hazard_blocked" then
                    st.outcome = "hazard_blocked"
                    r.trace("accel_ops_hazard_blocked", { phase = "solo_queue_jump", queue = line, anchor = rowAnchor })
                    st.exitSteps = 0
                    return sExit
                end
            end
            st.outcome = "no_active_queue"
            nav.persistSet(r, "accel_ops_done_ts", os.time())
            r.trace("accel_ops_no_active_queue", { reason = "all_4_queues_idle", cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC })
            sharedQueue.closeDrawer(r, anchors, nav, tracker, { delayMs = delay })
            st.exitSteps = 0
            return sExit
        end

        -- On City HUD -> Priority 1 Hospital bubble check, else open Quick-Queue drawer
        if nav.isInCity(r, anchors) and not st.jumpedQueue then
            if not st.tried.hospital and not st.hospitalBubbleTapped
                and anchors.signal_city_hospital_wounded_bubble then
                local tappedHosp, hospStatus = nav.tapSafeCityBubble(r, tracker, anchors, "signal_city_hospital_wounded_bubble", { afterMs = delay + 750 })
                if tappedHosp then
                    st.hospitalBubbleTapped = true
                    st.activeQueue = "hospital"
                    st.work.activeQueue = "hospital"
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("accel_ops_solo_check_hospital", {})
                    return
                elseif hospStatus == "hud_zone_blocked" then
                    st.tried.hospital = true
                end
            end
            if not sharedQueue.hasQuickQueueTab(r, anchors) then
                st.outcome = "locked"
                nav.persistSet(r, "accel_ops_done_ts", os.time())
                r.trace("accel_ops_locked", { reason = "quick_queue_not_unlocked", cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC })
                st.exitSteps = 0
                return sExit
            end
            if st.qqOpenTries >= 2 then
                st.outcome = "no_active_queue"
                nav.persistSet(r, "accel_ops_done_ts", os.time())
                r.trace("accel_ops_no_active_queue", { reason = "quick_queue_unavailable", cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC })
                st.exitSteps = 0
                return sExit
            end
            st.qqOpenTries = st.qqOpenTries + 1
            if sharedQueue.openDrawer(r, anchors, nav, tracker, { delayMs = delay }) then
                st.waitTicks = 0
                r.trace("accel_ops_solo_open_quick_queue", { attempt = st.qqOpenTries })
                return
            end
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "no_active_queue"
            nav.persistSet(r, "accel_ops_done_ts", os.time())
            r.trace("accel_ops_no_active_queue", { reason = "solo_enter_timeout", cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC })
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 2: Fail-Closed Free Speedup Execution (`commit = true`, bounded burst = 1 in solo!).
    rt.state(sAct, function(r)
        local status, detail = M.stepAccelOps(r, anchors, tracker, st.work, {
            queueLine = st.activeQueue or "build",
            maxSpeedupsPerVisit = maxSoloSpeedups,
            commit = true,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
        })

        if status == "dry_commit" or status == "used" or status == "done"
            or status == "no_speedups" or status == "policy_denied" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("accel_ops_solo_act_finish", {
                queue = st.activeQueue or "build",
                outcome = status,
                detail = detail,
                uses = st.work.uses,
            })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            st.outcome = "no_speedups"
            nav.persistSet(r, "accel_ops_done_ts", os.time())
            r.trace("accel_ops_no_speedups", {
                queue = st.activeQueue or "build",
                reason = "solo_act_timeout",
                cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC,
            })
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> close Speedup modal cleanly + confirm clean City HUD -> SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not sharedQueue.isDrawerOpen(r, anchors) then
            local finalOutcome = st.outcome
            local usesCount = st.work.uses
            local line = st.activeQueue or "none"
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("accel_ops_post_homing_city", {
                    outcome = finalOutcome,
                    queue = line,
                    uses = usesCount,
                })
            end
            r.trace("accel_ops_solo_done", {
                outcome = finalOutcome,
                queue = line,
                uses = usesCount,
            })
            resetSoloState()
            r.succeed("accel_ops_solo_complete")
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("accel_ops_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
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
