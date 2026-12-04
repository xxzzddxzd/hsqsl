-- whiteout/shared_accel.lua
-- S8 Universal Free Speedup Popup Primitive (`ISS-c957a416`, Wave 56.46 / Ops Wave 11 Col 0 Leaf-First Campaign #4).
-- P0 ZERO-SPEND SPEEDUP IRON LAW (STRICT POSITIVE WHITELIST — FAIL-CLOSED):
--   1. ONLY taps positively verified lossless FREE blue coupon buttons (`btn_speedup_use_blue`, or explicitly opted-in
--      `btn_speedup_oneclick_blue`) — marking EVERY irreversible coupon-spend tap with `{ commit = true }` so PR #48
--      `dryCommit = true` intercepts 100% of coupon uses (`r.captureEvidence("accel_before_commit")` + `[GM_TRACE] dry_commit_target`).
--   2. HARD PROHIBITION: NEVER taps yellow `购买并使用` (Buy & Use), yellow `立即完成 💎` (`btn_instant_finish_diamond_bottom`,
--      `btn_diamond_instant_yellow`), or any coordinate in the modal's bottom-left yellow diamond button band (`>= 24px` margin enforced!).
--   3. FAIL-CLOSED: on zero free coupons (`modal_speedup_empty_prompt` or missing `btn_speedup_use_blue`) or any blocking
--      diamond/cash hazard (`accel_hazard_blocked`), emits semantic trace, persists cooldown via `r.persistSet`, and cleanly exits!
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk.

local nav = require("whiteout.common_nav")
local sharedQueue = require("whiteout.shared_queue")

local M = {}

local DEFAULT_FREE_USE_ANCHORS = {
    "btn_speedup_use_blue",
}

local SPEEDUP_PURPOSE_POLICY = {
    build = { group = "speedup.build", edge = "edge:speedup.build->building_upgrade" },
    construction = { group = "speedup.build", edge = "edge:speedup.build->building_upgrade" },
    furnace = { group = "speedup.build", edge = "edge:speedup.build->building_upgrade" },
    research = { group = "speedup.research", edge = "edge:speedup.research->tech_research" },
    tech = { group = "speedup.research", edge = "edge:speedup.research->tech_research" },
    academy = { group = "speedup.research", edge = "edge:speedup.research->tech_research" },
    heal = { group = "speedup.heal", edge = "edge:speedup.heal->troop_healed" },
    hospital = { group = "speedup.heal", edge = "edge:speedup.heal->troop_healed" },
    train = { group = "speedup.train", edge = "edge:speedup.train->troop_power" },
    troops = { group = "speedup.train", edge = "edge:speedup.train->troop_power" },
    barracks = { group = "speedup.train", edge = "edge:speedup.train->troop_power" },
    general = { group = "speedup.general", edge = "edge:speedup.general->building_upgrade" },
    march = { group = "speedup.march", edge = "edge:speedup.march->wilderness_loot" },
    expert = { group = "speedup.expert", edge = "edge:speedup.expert->expert_learning" },
    dragon_march = { group = "speedup.dragon_march", edge = "edge:speedup.dragon_march->wilderness_loot" },
}

-- Resolves canonical Wave 46 economy policy nodeId & edgeId for a speedup purpose/queueLine + optional durationTier.
function M.resolveSpeedupPolicyTarget(opts)
    opts = opts or {}
    local rawPurpose = tostring(opts.purpose or opts.queueLine or "build"):lower()
    local spec = SPEEDUP_PURPOSE_POLICY[rawPurpose] or SPEEDUP_PURPOSE_POLICY.build
    local nodeId = opts.speedupNodeId and tostring(opts.speedupNodeId) or nil
    if not nodeId or nodeId == "" then
        local tier = opts.durationTier and tostring(opts.durationTier) or nil
        if tier and tier ~= "" then
            nodeId = spec.group .. "." .. tier
        else
            nodeId = spec.group
        end
    end
    local edgeId = opts.speedupEdgeId ~= nil and opts.speedupEdgeId or spec.edge
    if edgeId == "" then
        edgeId = nil
    end
    return nodeId, edgeId, rawPurpose
end

local DEFAULT_BLOCKING_HAZARD_ANCHORS = {
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "modal_hire_builder_queue",
}

local BUSY_QUEUE_GO_ANCHORS = {
    "quick_queue_builder1_busy_go",
}

local RADIAL_SPEEDUP_ANCHORS = {
    "btn_building_radial_speedup",
    "btn_furnace_speedup_bottom_right",
    "btn_furnace_speedup_left_half",
}

-- Cross-resolution Speedup Modal detector (`建造加速` / `研究加速` / `士兵训练加速` / `治疗加速`, strictly false on City/World HUD).
-- Returns: isOpen (boolean), kind ("empty_prompt" | "speedup_modal" | nil).
function M.isAccelModalOpen(r, anchors, opts)
    if not anchors then
        return false, nil
    end
    if nav.isOnCityOrWorldHud(r, anchors) then
        return false, nil
    end
    opts = opts or {}
    if anchors.modal_speedup_empty_prompt and r.exists("modal_speedup_empty_prompt", { quiet = true }) then
        return true, "empty_prompt"
    end
    if type(opts.modalHeaderAnchors) == "table" then
        for i = 1, #opts.modalHeaderAnchors do
            local name = opts.modalHeaderAnchors[i]
            if anchors[name] and r.exists(name, { quiet = true }) then
                return true, "speedup_modal"
            end
        end
    end
    if (anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }))
        or (anchors.btn_speedup_use_blue and r.exists("btn_speedup_use_blue", { quiet = true }))
        or (anchors.btn_speedup_oneclick_blue and r.exists("btn_speedup_oneclick_blue", { quiet = true })) then
        return true, "speedup_modal"
    end
    return false, nil
end

-- P0 Blocking Diamond / Cash Speedup Hazard Detector.
-- Distinguishes blocking full-screen/purchase overlays (which halt immediately with `accel_hazard_blocked`)
-- from the co-located bottom-left yellow `立即完成 💎` inside a valid Speedup modal (which is enforced via `>= 24px`
-- coordinate exclusion in `isSafeAccelTarget` so free right-side blue `使用` remains safely clickable!).
function M.isDiamondSpeedupHazard(r, anchors, opts)
    if not anchors then
        return false, nil
    end
    opts = opts or {}
    local list = opts.blockingHazardAnchors or DEFAULT_BLOCKING_HAZARD_ANCHORS
    for i = 1, #list do
        local name = list[i]
        if anchors[name] and r.exists(name, { quiet = true }) then
            return true, name
        end
    end
    -- Yellow diamond instant-buy confirmation (`btn_diamond_instant_yellow`) is ALWAYS a blocking hazard!
    if anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }) then
        return true, "btn_diamond_instant_yellow"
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

local function isSafeAccelTarget(r, tx, ty, anchors, opts)
    opts = opts or {}
    local sx, sy = r.getScale()
    sx = sx or 1.0
    sy = sy or 1.0
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)

    -- Hard P0 modal geometry guard: yellow `立即完成 💎` occupies the left half (`x <= 705` @ 1440w)
    -- of the Speedup modal action row (`y` in [1810, 2040] center-anchored). Strictly reject any target
    -- inside or within `>= 24px` of that left-half diamond button!
    local _, yTop = r.mapPoint(140, 1810, "center")
    local xRight, yBot = r.mapPoint(705, 2040, "center")
    local xLeft = select(1, r.mapPoint(140, 1810, "center"))
    if pointToRectDist(tx, ty, { xLeft, yTop, xRight, yBot }) < safeMargin then
        return false, "left_diamond_instant_zone"
    end

    -- Dynamic check against `btn_instant_finish_diamond_bottom` if visible on screen
    if anchors and anchors.btn_instant_finish_diamond_bottom then
        local dx, dy = r.find("btn_instant_finish_diamond_bottom", { quiet = true })
        if dx and math.sqrt((tx - dx) * (tx - dx) + (ty - dy) * (ty - dy)) < (safeMargin + 40 * math.min(sx, sy)) then
            return false, "btn_instant_finish_diamond_proximity"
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

local function captureBeforeCommit(r, anchorName, tx, ty)
    if type(r.captureEvidence) ~= "function" then
        return
    end
    local shouldCapture = (type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
        or (type(r.isDryCommit) == "function" and r.isDryCommit())
    if shouldCapture then
        r.captureEvidence("accel_before_commit", {
            anchor = anchorName or "",
            x = tx or 0,
            y = ty or 0,
        })
    end
end

-- Executes one bounded free-speedup step inside an open Speedup modal (`commit = true`!, Wave 46 `rt.canSpend`/`rt.commitSpend`).
-- Returns: status ("dry_commit" | "used" | "accel_done" | "accel_no_free_coupons" | "accel_policy_denied" | "accel_hazard_blocked" | "waiting"), detail.
function M.stepAccelerate(r, anchors, navMod, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local afterUseMs = tonumber(opts.afterUseMs) or math.min(delayMs, 420)
    local maxUses = tonumber(opts.maxUses) or 1
    local labelPrefix = tostring(opts.labelPrefix or "accel")
    local freeUseAnchors = opts.freeUseAnchors or DEFAULT_FREE_USE_ANCHORS

    state.uses = state.uses or 0

    -- 0. Hard P0 Blocking Diamond / Cash Hazard Shield (FAIL-CLOSED!)
    local hazardHit, hazardName = M.isDiamondSpeedupHazard(r, anchors, opts)
    if hazardHit then
        r.trace("accel_hazard_blocked", { hazard = hazardName, uses = state.uses })
        return "accel_hazard_blocked", hazardName
    end

    -- 1. Check Speedup Modal open state
    local isOpen, kind = M.isAccelModalOpen(r, anchors, opts)
    if not isOpen then
        return "waiting", "accel_modal_not_visible"
    end

    -- 2. Explicit Empty Prompt ("背包中没有加速道具。"): NEVER touch blue `获取更多` or yellow `立即完成 💎`!
    if kind == "empty_prompt" then
        if type(r.persistSet) == "function" then
            r.persistSet("accel_last_empty_ts", os.time())
        end
        r.trace("accel_no_free_coupons", { reason = "empty_prompt", uses = state.uses })
        return "accel_no_free_coupons", "empty_prompt"
    end

    -- 3. Bound check
    if state.uses >= maxUses then
        if type(r.persistSet) == "function" then
            r.persistSet("accel_last_done_ts", os.time())
        end
        r.trace("accel_done", { uses = state.uses, reason = "max_uses_reached" })
        return "accel_done", "max_uses_reached"
    end

    -- 3b. Wave 46 Declarative Economy Policy Gate (FAIL-CLOSED BEFORE tapping `btn_speedup_use_blue`!)
    local speedupNodeId, speedupEdgeId, purposeKey = M.resolveSpeedupPolicyTarget(opts)
    local spendCtx = tostring(opts.context or opts.labelPrefix or purposeKey or "accel")
    local canUse, denyReason, denyMeta = r.canSpend(speedupNodeId, {
        edgeId = speedupEdgeId,
        context = spendCtx,
    })
    if not canUse then
        local reasonStr = denyReason or "policy_denied"
        local isHardForbidden = (denyMeta and denyMeta.hardForbidden == true) or false
        r.trace("economy_spend_blocked", {
            item = speedupNodeId,
            edge = speedupEdgeId or "",
            reason = reasonStr,
            hardForbidden = isHardForbidden,
            context = spendCtx,
            anchor = freeUseAnchors[1] or "btn_speedup_use_blue",
        })
        r.trace("accel_policy_denied", {
            item = speedupNodeId,
            edge = speedupEdgeId or "",
            purpose = purposeKey,
            reason = reasonStr,
            hardForbidden = isHardForbidden,
        })
        if type(r.persistSet) == "function" then
            r.persistSet("accel_last_policy_denied_ts", os.time())
        end
        return "accel_policy_denied", reasonStr
    end

    -- 4. Positive Whitelist Free Coupon Use (`btn_speedup_use_blue`, `rt.commitSpend` + `{ commit = true }`)
    for i = 1, #freeUseAnchors do
        local anchorName = freeUseAnchors[i]
        local spec = anchors and anchors[anchorName]
        if spec then
            local px, py, m = r.find(anchorName, { quiet = true })
            if px then
                local streakCap = tonumber(opts.sameSpotStreakCap) or 80
                if not (tracker and tracker.isSameSpot(anchorName, px, py) and tracker.streak >= streakCap) then
                    local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                    local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                    local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                    local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                    local tx, ty = px + ox * sx, py + oy * sy
                    local safeOk, unsafeReason = isSafeAccelTarget(r, tx, ty, anchors, opts)
                    if not safeOk then
                        r.trace("accel_hazard_blocked", {
                            anchor = anchorName,
                            reason = unsafeReason,
                            x = math.floor(tx + 0.5),
                            y = math.floor(ty + 0.5),
                        })
                        return "accel_hazard_blocked", unsafeReason
                    end
                    captureBeforeCommit(r, anchorName, math.floor(tx + 0.5), math.floor(ty + 0.5))
                    local ok, tag
                    if commitFlag then
                        ok, tag = r.commitSpend(speedupNodeId, anchorName, {
                            edgeId = speedupEdgeId,
                            context = spendCtx,
                            quiet = true,
                            anchor = anchorName,
                            label = labelPrefix .. "_" .. anchorName,
                            afterMs = afterUseMs,
                        })
                    else
                        ok, tag = r.tap(tx, ty, {
                            raw = true,
                            commit = false,
                            anchor = anchorName,
                            label = labelPrefix .. "_" .. anchorName,
                            afterMs = afterUseMs,
                        })
                    end
                    if ok then
                        if tracker and type(tracker.recordTap) == "function" then
                            tracker.recordTap(anchorName, px, py)
                        end
                        r.resetStagnation()
                        if tag == "dry_commit" then
                            r.trace("accel_dry_commit", {
                                anchor = anchorName,
                                item = speedupNodeId,
                                x = math.floor(tx + 0.5),
                                y = math.floor(ty + 0.5),
                            })
                            return "dry_commit", anchorName
                        end
                        state.uses = state.uses + 1
                        if summary then
                            summary.speedupsUsed = (summary.speedupsUsed or 0) + 1
                        end
                        r.trace("accel_used_free_coupon", {
                            anchor = anchorName,
                            item = speedupNodeId,
                            uses = state.uses,
                            total = summary and summary.speedupsUsed or state.uses,
                        })
                        return "used", anchorName
                    elseif commitFlag and tag and tag ~= "anchor_not_found" then
                        r.trace("accel_policy_denied", {
                            item = speedupNodeId,
                            edge = speedupEdgeId or "",
                            purpose = purposeKey,
                            reason = tag,
                        })
                        return "accel_policy_denied", tag
                    end
                end
            end
        end
    end

    -- 5. FAIL-CLOSED: Modal open, but no whitelisted free blue `使用` button found (0 free coupons / yellow Buy & Use only!)
    if type(r.persistSet) == "function" then
        r.persistSet("accel_last_empty_ts", os.time())
    end
    r.trace("accel_no_free_coupons", { reason = "no_free_button", uses = state.uses })
    return "accel_no_free_coupons", "no_free_button"
end

-- Cleanly exits Speedup modal & parent drawer back to City HUD (never taps yellow `立即完成` or blue `获取更多`!).
function M.exitAccelModal(r, anchors, navMod, tracker, opts)
    opts = opts or {}
    local navLib = navMod or nav
    local delayMs = (tracker and tracker.actionDelayMs) or tonumber(opts.delayMs) or 650

    if navLib.isInCity(r, anchors) and not navLib.isQuickQueueOpen(r, anchors) then
        return true, "city_hud"
    end

    local isOpen, kind = M.isAccelModalOpen(r, anchors, opts)
    if isOpen then
        if anchors.modal_upgrade_close_x
            and navLib.dismissModalCloseX(r, tracker, anchors, "modal_upgrade_close_x", {
                reason = "exit_accel_modal_x",
                afterMs = delayMs + 400,
            }) then
            return false, "close_accel_modal_x"
        end
        if kind == "empty_prompt" and anchors.modal_speedup_empty_prompt
            and r.tapAnchor("modal_speedup_empty_prompt", { quiet = true, afterMs = delayMs + 400 }) then
            return false, "close_empty_prompt_x"
        end
        r.key("back", { afterMs = delayMs + 450 })
        return false, "key_back_accel_modal"
    end

    if navLib.isQuickQueueOpen(r, anchors) then
        navLib.closeQuickQueue(r, anchors, delayMs + 350)
        return false, "close_quick_queue"
    end

    if navLib.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true }) then
        return false, "try_back_or_close"
    end

    r.sleep(math.min(delayMs, 400))
    return false, "waiting"
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "accel"` or `"shared_accel"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` -> clean City HUD or `HOMING_FAILED`)
--   Phase 1: `accel_solo_enter` (Quick-Queue -> busy queue go -> radial/sheet Speedup button -> Speedup modal;
--                                graceful `accel_no_active_queue` if no queue is busy!)
--   Phase 2: `accel_solo_act` (`M.stepAccelerate(..., { commit = true, maxUses = 1 })`)
--   Phase 3: `accel_homing_exit` (clean close + mandatory Post-Homing to clean City HUD -> `SUCC_EXIT (accel_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10

    local sHoming = "homing_to_city"
    local sEnter = "accel_solo_enter"
    local sAct = "accel_solo_act"
    local sExit = "accel_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        qqOpenTries = 0,
        busyQueueTapped = false,
        centerBuildingTapped = false,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
        accel = { uses = 0 },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.qqOpenTries = 0
        st.busyQueueTapped = false
        st.centerBuildingTapped = false
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
        st.accel.uses = 0
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps, arrowless splash key:back fallback!).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.qqOpenTries = 0
            st.busyQueueTapped = false
            st.centerBuildingTapped = false
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("accel_pre_homing_city", { phase = "phase0" })
            end
            r.trace("accel_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("accel_homing_failed", { steps = st.homingSteps })
            r.fail("HOMING_FAILED")
            return
        end

        local _, exitTag = M.exitAccelModal(r, anchors, nav, tracker, { delayMs = delay })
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

    -- Phase 1: Entry Driver -> open Quick-Queue -> jump to busy queue -> open Speedup modal (or graceful `accel_no_active_queue`).
    rt.state(sEnter, function(r)
        if select(1, M.isAccelModalOpen(r, anchors, opts))
            or select(1, M.isDiamondSpeedupHazard(r, anchors, opts)) then
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("accel_modal_entered", {})
            end
            return sAct
        end

        -- Already focused on an active building/queue showing a Speedup CTA -> open Speedup modal!
        for i = 1, #RADIAL_SPEEDUP_ANCHORS do
            local name = RADIAL_SPEEDUP_ANCHORS[i]
            if anchors[name] and r.tapAnchor(name, { quiet = true, afterMs = delay + 750 }) then
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("accel_entry_open_speedup_modal", { anchor = name })
                return sAct
            end
        end

        -- Wave 56.46 Iter 2 (`mumu1_20261203_173321_f667`): Tapping `quick_queue_builder1_busy_go` pans the camera
        -- onto the live upgrading building WITHOUT opening its radial menu -> tap the centered building once
        -- (and follow `tutorial_hand_dl` if pointing at the radial speedup icon!) to reveal `btn_building_radial_speedup`!
        if st.busyQueueTapped and not nav.isQuickQueueOpen(r, anchors) then
            if anchors.tutorial_hand_dl
                and r.tapAnchor("tutorial_hand_dl", { quiet = true, afterMs = delay + 650 }) then
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("accel_entry_radial_hand", {})
                return
            end
            if not st.centerBuildingTapped then
                st.centerBuildingTapped = true
                st.waitTicks = 0
                r.tap(720, 1560, {
                    attach = "center",
                    label = "accel_select_centered_building",
                    afterMs = delay + 600,
                })
                r.resetStagnation()
                r.trace("accel_select_centered_building", { x = 720, y = 1560 })
                return
            end
        end

        -- Quick-Queue drawer open -> read City snapshot via `shared_queue` & jump to busy builder!
        if sharedQueue.isDrawerOpen(r, anchors) then
            local citySnap = sharedQueue.readCitySnapshot(r, anchors)
            if citySnap.builder1 == "busy" and citySnap.builder1Anchor then
                local jStatus = sharedQueue.jumpToQueueRow(r, anchors, citySnap.builder1Anchor, {
                    commit = false,
                    delayMs = delay,
                    labelPrefix = "accel_entry",
                })
                if jStatus == "jumped" then
                    st.busyQueueTapped = true
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("accel_entry_goto_busy_queue", { anchor = citySnap.builder1Anchor })
                    return
                end
            end
            for i = 1, #BUSY_QUEUE_GO_ANCHORS do
                local name = BUSY_QUEUE_GO_ANCHORS[i]
                if anchors[name] and r.tapAnchor(name, { quiet = true, afterMs = delay + 800 }) then
                    st.busyQueueTapped = true
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("accel_entry_goto_busy_queue", { anchor = name })
                    return
                end
            end
            -- No busy queue found -> close Quick-Queue & gracefully exit!
            st.outcome = "accel_no_active_queue"
            if type(r.persistSet) == "function" then
                r.persistSet("accel_last_empty_ts", os.time())
            end
            r.trace("accel_no_active_queue", { reason = "no_busy_queue_in_drawer" })
            sharedQueue.closeDrawer(r, anchors, nav, tracker, { delayMs = delay })
            st.exitSteps = 0
            return sExit
        end

        -- On City HUD -> open Quick-Queue drawer via `shared_queue`
        if nav.isInCity(r, anchors) and not st.busyQueueTapped then
            if st.qqOpenTries >= 2 then
                st.outcome = "accel_no_active_queue"
                r.trace("accel_no_active_queue", { reason = "quick_queue_unavailable" })
                st.exitSteps = 0
                return sExit
            end
            st.qqOpenTries = st.qqOpenTries + 1
            if sharedQueue.openDrawer(r, anchors, nav, tracker, { delayMs = delay }) then
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("accel_entry_open_quick_queue", { attempt = st.qqOpenTries })
                return
            end
            st.outcome = "accel_no_active_queue"
            r.trace("accel_no_active_queue", { reason = "quick_queue_tab_missing" })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "accel_no_active_queue"
            r.trace("accel_no_active_queue", { reason = "entry_wait_timeout" })
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 2: Safe Free-Coupon Acceleration (`commit = true`, `maxUses = 1` in solo!).
    rt.state(sAct, function(r)
        local status, detail = M.stepAccelerate(r, anchors, nav, tracker, st.accel, {
            commit = true,
            maxUses = tonumber(opts.maxAccelUses) or 1,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "accel_solo",
        })

        if status == "dry_commit" or status == "used" or status == "accel_done"
            or status == "accel_no_free_coupons" or status == "accel_policy_denied" or status == "accel_hazard_blocked" then
            st.outcome = status
            r.trace("accel_solo_act_finish", { outcome = status, detail = detail, uses = st.accel.uses })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "accel_no_free_coupons"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> close Speedup modal cleanly + confirm clean City HUD -> SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            local usesCount = st.accel.uses
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("accel_post_homing_city", { outcome = finalOutcome, uses = usesCount })
            end
            r.trace("accel_solo_done", { outcome = finalOutcome, uses = usesCount })
            resetSoloState()
            r.succeed("accel_solo_complete")
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("accel_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        local _, exitTag = M.exitAccelModal(r, anchors, nav, tracker, { delayMs = delay })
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
