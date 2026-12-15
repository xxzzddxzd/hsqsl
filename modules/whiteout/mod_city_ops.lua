-- whiteout/mod_city_ops.lua
-- Reusable Lv.7 -> Lv.25 City Progression & Operations module for Whiteout Survival (com.gof.global).
-- Automates:
--   1. Furnace & Building Upgrade Prerequisite Chain (`大熔炉 升级` -> `需要条件 前往` -> radial `升级` -> modal `升级`)
--   2. Zero-Diamond Barracks Troop Training (`训练` radial -> blue `训练` button -> clean exit)
--   3. Safe Backpack dismissal / item use helper
-- Strictly ZERO diamond spending (never touches yellow `立即完成` buttons).

local nav = require("whiteout.common_nav")
local sharedAccel = require("whiteout.shared_accel")
local sharedQueue = require("whiteout.shared_queue")
local modGather = require("whiteout.mod_gather")

local M = {}

local function isBuildSpeedupAllowed(r, context, emitOnBlock, anchorLabel)
    local nodeId, edgeId = sharedAccel.resolveSpeedupPolicyTarget({ queueLine = "build" })
    local ctx = tostring(context or "city_ops")
    local allowed, reason, meta = r.canSpend(nodeId, { edgeId = edgeId, context = ctx })
    if not allowed and emitOnBlock then
        r.trace("economy_spend_blocked", {
            item = nodeId,
            edge = edgeId or "",
            reason = reason or "policy_denied",
            hardForbidden = (meta and meta.hardForbidden == true) or false,
            context = ctx,
            anchor = anchorLabel or "btn_speedup_use_blue",
        })
    end
    return allowed, reason, meta
end

local function resolveShortageBoxNode(detectedRes, tier)
    local res = (detectedRes == "iron" or detectedRes == "coal" or detectedRes == "wood") and detectedRes or "meat"
    local suffix = (tier == "large") and "box_10k" or "box_1k"
    return "resource." .. res .. "." .. suffix, res
end

local function resolveBagCratePolicy(crateAnchor)
    local key = tostring(crateAnchor or "")
    local res = "meat"
    if string.find(key, "iron", 1, true) then
        res = "iron"
    elseif string.find(key, "coal", 1, true) then
        res = "coal"
    elseif string.find(key, "wood", 1, true) then
        res = "wood"
    end
    local isLarge = string.find(key, "10k", 1, true) ~= nil
    local nodeId = "resource." .. res .. "." .. (isLarge and "box_10k" or "box_1k")
    local edgeId = isLarge and ("edge:" .. res .. "_box_10k->" .. res) or nil
    return nodeId, edgeId
end

-- Wave 56.111 (Ops Wave 76 / ISS-e3aaa6d8): Reset `获取更多` visit counters & sticky close-latch ONLY when
-- `modal_get_more_header` is confirmed absent (or after a multi-round gap) — NEVER before close verification!
function M.resetGetMoreVisitState(tracker)
    if type(tracker) ~= "table" then return end
    tracker.getMoreUsesInVisit = 0
    tracker.getMoreBatchUsesInVisit = 0
    tracker.getMoreTabSwitchesInVisit = 0
    tracker.getMoreEmptyTabSwitches = 0
    tracker.getMoreClosingReason = nil
    tracker.getMoreCloseAttempts = 0
    tracker._getMoreLastSeenRound = nil
end

-- Wave 56.89 (Ops Wave 54) + Wave 56.111 (Ops Wave 76 / ISS-e3aaa6d8 / hsqsl#152): Shared toast-immune multi-tab
-- `获取更多` (`modal_get_more_header`) zero-spend refill helper. Used by `mod_city_ops`, `mod_research`, `mod_hospital`,
-- and troop training (`quick_troops`) so all callers share identical 1/2/3/4-tab shortage switching, full-tab early
-- exit, sticky close-latch + `key("back")` escalation (ZERO extra box burn if close-X misses!), and P0 zero-diamond guards!
-- Returns: handled (bool), outcome ("switched_tab"|"all_satisfied"|"refilled"|"visit_cap"|"empty"|"closing_retry"|"close_stuck"|nil)
function M.tryGetMoreRefillStep(r, tracker, anchors, summary, opts)
    opts = opts or {}
    if not (anchors and anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true })) then
        M.resetGetMoreVisitState(tracker)
        return false, nil
    end

    local delay = tracker.actionDelayMs
    local source = tostring(opts.source or "city_ops")
    local maxTabSwitches = tonumber(opts.maxTabSwitches) or 6
    local maxBatchUses = tonumber(opts.maxBatchUses) or 8
    local maxLargeUses = tonumber(opts.maxLargeUses) or 16
    local maxSmallUses = tonumber(opts.maxSmallUses) or 12
    local emitResearchEvent = opts.emitResearchEvent == true

    local curRound = (type(r.getRound) == "function" and r.getRound()) or (tracker.totalRounds or 0)
    local prevSeenRound = tracker._getMoreLastSeenRound
    if prevSeenRound ~= nil and (curRound - prevSeenRound) > 1 then
        M.resetGetMoreVisitState(tracker)
    end
    tracker._getMoreLastSeenRound = curRound

    -- Roll back optimistic `cityUpgradesStarted` if tapping `升级` popped `获取更多` shortage.
    if tracker._pendingUpgradeConfirm then
        tracker._pendingUpgradeConfirm = false
        if summary and (summary.cityUpgradesStarted or 0) > 0 then
            summary.cityUpgradesStarted = summary.cityUpgradesStarted - 1
        end
    end

    -- Sticky Close-Latch (Wave 56.111 / ISS-e3aaa6d8): Once a close was initiated (`all_satisfied`, `visit_cap`,
    -- or `empty`) and `modal_get_more_header` remained continuously open on the next round, NEVER reset visit counters
    -- or spend another resource box! Escalate directly to Android `key("back")` and fail-fast abort if still stuck.
    if tracker.getMoreClosingReason then
        local closingReason = tracker.getMoreClosingReason
        local closeAttempts = tracker.getMoreCloseAttempts or 1
        local usedInVisit = tracker.getMoreUsesInVisit or 0
        r.resetStagnation()
        tracker.resetStreak()
        if closeAttempts < 3 then
            local nextAttempt = closeAttempts + 1
            tracker.getMoreCloseAttempts = nextAttempt
            local via = (nextAttempt == 2) and "key_back" or "key_back_retry"
            r.key("back", { afterMs = delay + ((nextAttempt == 2) and 750 or 900) })
            r.trace("get_more_close_escalate", {
                source = source,
                reason = closingReason,
                via = via,
                attempt = nextAttempt,
                usedInVisit = usedInVisit,
            })
            tracker.lastCityOpsAction = "get_more_close_retry"
            return true, "closing_retry"
        end
        r.trace("get_more_close_stuck_abort", {
            source = source,
            reason = closingReason,
            attempts = closeAttempts,
            usedInVisit = usedInVisit,
        })
        M.resetGetMoreVisitState(tracker)
        tracker.getMoreExhausted = true
        tracker.needResourceRefill = true
        tracker.lastCityOpsAction = "get_more_close_empty"
        return true, "close_stuck"
    end

    local function performInitialClose(reason)
        local closedVia = "modal_get_more_close_x"
        if not (anchors.modal_get_more_close_x
            and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delay + 550 })) then
            closedVia = "key_back"
            r.key("back", { afterMs = delay + 650 })
        end
        tracker.getMoreClosingReason = reason
        tracker.getMoreCloseAttempts = 1
        tracker.resetStreak()
        r.resetStagnation()
        return closedVia
    end

    local detectedShortage = nil
    if anchors.get_more_res_iron and r.exists("get_more_res_iron", { quiet = true }) then
        detectedShortage = "iron"
    elseif anchors.get_more_res_coal and r.exists("get_more_res_coal", { quiet = true }) then
        detectedShortage = "coal"
    elseif anchors.get_more_res_wood and r.exists("get_more_res_wood", { quiet = true }) then
        detectedShortage = "wood"
    elseif anchors.get_more_res_meat and r.exists("get_more_res_meat", { quiet = true }) then
        detectedShortage = "meat"
    end

    -- Toast-immune active-tab satisfaction check:
    -- 1. Right-end solid green bar + adjacent refresh icon (`get_more_bar_satisfied_green`), OR
    -- 2. Inactive sibling tab has a red dot (`get_more_tab_red_dot_inactive`) while active tab red dot
    --    (`get_more_tab_red_dot_active`) has cleared (100% immune to `您已获得...` grey toast over the bar!).
    local hasFullGreenBar = anchors.get_more_bar_satisfied_green
        and r.exists("get_more_bar_satisfied_green", { quiet = true }) or false
    local hasSiblingRedDot = anchors.get_more_tab_red_dot_inactive
        and r.exists("get_more_tab_red_dot_inactive", { quiet = true }) or false
    local hasActiveRedDot = anchors.get_more_tab_red_dot_active
        and r.exists("get_more_tab_red_dot_active", { quiet = true }) or false
    local activeSatisfied = hasFullGreenBar or (hasSiblingRedDot and not hasActiveRedDot)

    if detectedShortage and not activeSatisfied then
        local changed = tracker.lastShortageResource ~= detectedShortage
            or nav.persistGet(r, "last_shortage_resource") ~= detectedShortage
        tracker.lastShortageResource = detectedShortage
        nav.persistSet(r, "last_shortage_resource", detectedShortage)
        nav.persistSet(r, "last_shortage_ts", os.time())
        if changed or emitResearchEvent then
            r.trace("shortage_resource_detected", { resource = detectedShortage, source = source })
        end
    end

    local tabSwitches = tracker.getMoreTabSwitchesInVisit or 0
    local emptyTabSwitches = tracker.getMoreEmptyTabSwitches or 0

    local function trySwitchSiblingTab(switchReason, isEmptySwitch)
        if not hasSiblingRedDot or tabSwitches >= maxTabSwitches then
            return false
        end
        if isEmptySwitch and emptyTabSwitches >= 3 then
            return false
        end
        if r.tapAnchor("get_more_tab_red_dot_inactive", { quiet = true, afterMs = delay + 450 }) then
            tracker.getMoreUsesInVisit = 0
            tracker.getMoreBatchUsesInVisit = 0
            tracker.getMoreTabSwitchesInVisit = tabSwitches + 1
            tracker.getMoreEmptyTabSwitches = isEmptySwitch and (emptyTabSwitches + 1) or 0
            tracker.resetStreak()
            r.resetStagnation()
            r.trace("get_more_switch_shortage_tab", {
                source = source,
                fromRes = detectedShortage or "unknown",
                reason = switchReason,
                tabSwitches = tracker.getMoreTabSwitchesInVisit,
            })
            tracker.lastCityOpsAction = "progress"
            return true
        end
        return false
    end

    -- 1. Active tab is ALREADY SATISFIED -> NEVER waste boxes on it! Switch to short sibling tab or close cleanly.
    if activeSatisfied then
        if trySwitchSiblingTab(hasFullGreenBar and "active_bar_full" or "active_red_dot_cleared", false) then
            return true, "switched_tab"
        end
        local closedVia = performInitialClose("all_satisfied")
        tracker.getMoreVisitCapStreak = 0
        tracker._getMoreCapStreakRound = nil
        r.trace("get_more_all_satisfied", {
            source = source,
            resource = detectedShortage or "unknown",
            tabSwitches = tabSwitches,
            via = closedVia ~= "modal_get_more_close_x" and closedVia or nil,
        })
        tracker.lastCityOpsAction = "get_more_all_satisfied"
        return true, "all_satisfied"
    end

    -- 2. Active tab is STILL SHORT -> strictly zero-spend green-only refill (`×N` batch -> `使用`), gated via `r.commitSpend`.
    --    STRICTLY NEVER taps yellow `购买并使用` / yellow `×N [diamond]` or bottom `一键补齐所有`!
    local getMoreUses = tracker.getMoreUsesInVisit or 0
    local batchUses = tracker.getMoreBatchUsesInVisit or 0
    local hasYellowDiamondOverlay = anchors.btn_diamond_instant_yellow
        and r.exists("btn_diamond_instant_yellow", { quiet = true })
    local policyDeniedBox = false
    local boxResHint = detectedShortage or tracker.lastShortageResource

    if not hasYellowDiamondOverlay and batchUses < maxBatchUses then
        for _, batchSpec in ipairs({
            { anchor = "btn_get_more_batch_green_large", tier = "large" },
            { anchor = "btn_get_more_batch_green", tier = "all" },
        }) do
            if anchors[batchSpec.anchor] then
                local bx, by = r.find(batchSpec.anchor, { quiet = true })
                if bx and not (tracker.isSameSpot(batchSpec.anchor, bx, by) and tracker.streak >= 6) then
                    local boxNodeId = resolveShortageBoxNode(boxResHint, batchSpec.tier)
                    local ok, tag = r.commitSpend(boxNodeId, batchSpec.anchor, {
                        context = "shortage_refill",
                        quiet = true,
                        label = batchSpec.anchor,
                        afterMs = delay + 150,
                    })
                    if ok then
                        tracker.recordTap(batchSpec.anchor, bx, by)
                        r.resetStagnation()
                        tracker.getMoreBatchUsesInVisit = batchUses + 1
                        tracker.getMoreEmptyTabSwitches = 0
                        if summary then
                            summary.bagItemsUsed = (summary.bagItemsUsed or 0) + 1
                        end
                        r.trace("shortage_batch_refill", {
                            source = source,
                            anchor = batchSpec.anchor,
                            item = boxNodeId,
                            tier = batchSpec.tier,
                            batchUses = tracker.getMoreBatchUsesInVisit,
                            count = summary and summary.bagItemsUsed or 1,
                        })
                        if emitResearchEvent then
                            r.trace("research_get_more_use_green", { tier = "batch_" .. batchSpec.tier, item = boxNodeId, uses = tracker.getMoreBatchUsesInVisit })
                        end
                        tracker.lastCityOpsAction = "progress"
                        return true, "refilled"
                    elseif tag and tag ~= "anchor_not_found" then
                        policyDeniedBox = true
                    end
                end
            end
        end
    end

    if not hasYellowDiamondOverlay and getMoreUses < maxLargeUses and anchors.btn_get_more_use_green_large
        and r.exists("btn_get_more_use_green_large", { quiet = true }) then
        local boxNodeId = resolveShortageBoxNode(boxResHint, "large")
        local ok, tag = r.commitSpend(boxNodeId, "btn_get_more_use_green_large", {
            context = "shortage_refill",
            quiet = true,
            afterMs = math.min(delay, 420),
        })
        if ok then
            r.resetStagnation()
            tracker.getMoreUsesInVisit = getMoreUses + 1
            tracker.getMoreEmptyTabSwitches = 0
            if summary then
                summary.bagItemsUsed = (summary.bagItemsUsed or 0) + 1
            end
            if emitResearchEvent then
                r.trace("research_get_more_use_green", { tier = "large", item = boxNodeId, uses = tracker.getMoreUsesInVisit })
            else
                r.trace("city_ops_get_more_use_green", { tier = "large", item = boxNodeId, uses = tracker.getMoreUsesInVisit, count = summary and summary.bagItemsUsed or 1 })
            end
            tracker.lastCityOpsAction = "progress"
            return true, "refilled"
        elseif tag and tag ~= "anchor_not_found" then
            policyDeniedBox = true
        end
    end

    if not hasYellowDiamondOverlay and getMoreUses < maxSmallUses and anchors.btn_get_more_use_green
        and r.exists("btn_get_more_use_green", { quiet = true }) then
        local boxNodeId = resolveShortageBoxNode(boxResHint, "small")
        local ok, tag = r.commitSpend(boxNodeId, "btn_get_more_use_green", {
            context = "shortage_refill",
            quiet = true,
            afterMs = math.min(delay, 420),
        })
        if ok then
            r.resetStagnation()
            tracker.getMoreUsesInVisit = getMoreUses + 1
            tracker.getMoreEmptyTabSwitches = 0
            if summary then
                summary.bagItemsUsed = (summary.bagItemsUsed or 0) + 1
            end
            if emitResearchEvent then
                r.trace("research_get_more_use_green", { tier = "small", item = boxNodeId, uses = tracker.getMoreUsesInVisit })
            else
                r.trace("city_ops_get_more_use_green", { tier = "small", item = boxNodeId, uses = tracker.getMoreUsesInVisit, count = summary and summary.bagItemsUsed or 1 })
            end
            tracker.lastCityOpsAction = "progress"
            return true, "refilled"
        elseif tag and tag ~= "anchor_not_found" then
            policyDeniedBox = true
        end
    end

    -- 3. No refill ran on current tab -> if an unsatisfied sibling tab exists, switch to it before giving up!
    if trySwitchSiblingTab(policyDeniedBox and "tab_policy_denied" or "tab_exhausted", true) then
        return true, "switched_tab"
    end

    local stillHasGreenBags = (not policyDeniedBox) and (not hasYellowDiamondOverlay) and (
        (anchors.btn_get_more_batch_green_large and r.exists("btn_get_more_batch_green_large", { quiet = true }))
        or (anchors.btn_get_more_batch_green and r.exists("btn_get_more_batch_green", { quiet = true }))
        or (anchors.btn_get_more_use_green_large and r.exists("btn_get_more_use_green_large", { quiet = true }))
        or (anchors.btn_get_more_use_green and r.exists("btn_get_more_use_green", { quiet = true }))
    )
    if stillHasGreenBags then
        local prevCapRound = tracker._getMoreCapStreakRound
        local capStreak = (prevCapRound ~= nil and (curRound - prevCapRound) <= 30)
            and ((tracker.getMoreVisitCapStreak or 0) + 1) or 1
        tracker.getMoreVisitCapStreak = capStreak
        tracker._getMoreCapStreakRound = curRound
        local capExhausted = capStreak >= 2
        local closedVia = performInitialClose(capExhausted and "visit_cap_exhausted" or "visit_cap")
        r.trace("city_ops_get_more_visit_cap", {
            source = source,
            usedInVisit = getMoreUses,
            batchUsesInVisit = batchUses,
            stillHasGreenBags = true,
            capStreak = capStreak,
            exhausted = capExhausted or nil,
            via = closedVia ~= "modal_get_more_close_x" and closedVia or nil,
        })
        if capExhausted then
            tracker.getMoreExhausted = true
            tracker.needResourceRefill = true
            tracker.lastCityOpsAction = "get_more_close_empty"
            return true, "empty"
        end
        tracker.lastCityOpsAction = "progress"
        return true, "visit_cap"
    end

    local closedVia = performInitialClose("empty")
    if policyDeniedBox then
        r.trace("city_ops_get_more_policy_denied", { source = source, usedInVisit = getMoreUses, batchUsesInVisit = batchUses })
    end
    r.trace("city_ops_get_more_close_empty", {
        source = source,
        usedInVisit = getMoreUses,
        batchUsesInVisit = batchUses,
        policyDenied = policyDeniedBox,
        via = closedVia ~= "modal_get_more_close_x" and closedVia or nil,
    })
    tracker.getMoreExhausted = true
    tracker.needResourceRefill = true
    tracker.lastCityOpsAction = "get_more_close_empty"
    return true, "empty"
end

-- Executes one atomic Lv.7+ city building upgrade / prerequisite climb / troop training step if visible.
-- Returns true if an action was executed, false otherwise.
function M.tryCityUpgradeStep(r, tracker, anchors, summary, opts)
    local delay = tracker.actionDelayMs
    local skipTrain = type(opts) == "table" and opts.skipTrain == true
    tracker.lastCityOpsAction = nil

    -- 0. Resource Shortage (`获取更多`) modal -> delegate to shared toast-immune multi-tab zero-spend refill helper.
    local gmHandled = M.tryGetMoreRefillStep(r, tracker, anchors, summary, {
        source = (type(opts) == "table" and opts.getMoreSource) or "city_ops",
    })
    if gmHandled then
        return true
    else
        tracker._pendingUpgradeConfirm = false
        M.resetGetMoreVisitState(tracker)
    end

    -- 1. Inside Barracks training screen: start blue Training ONLY when idle (NEVER when `barracks_training_progress_bar` is visible!)
    local isBarracksBusy = anchors.barracks_training_progress_bar
        and r.exists("barracks_training_progress_bar", { quiet = true })
    if isBarracksBusy or (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true })) then
        if not isBarracksBusy and anchors.btn_troop_train_blue then
            local px, py, m = r.find("btn_troop_train_blue", { quiet = true })
            if px and not (tracker.isSameSpot("btn_troop_train_blue", px, py) and tracker.streak >= 2) then
                tracker.tapMatch(r, anchors, "btn_troop_train_blue", px, py, m, delay + 550)
                if summary then
                    summary.troopsTrained = (summary.troopsTrained or 0) + 1
                end
                r.trace("city_ops_troop_train", { count = summary and summary.troopsTrained or 1 })
                tracker.lastCityOpsAction = "progress"
                return true
            end
        end
        if nav.tryTapSubscreenTutorialHand(r, tracker, anchors) then
            tracker.lastCityOpsAction = "tutorial_hand"
            return true
        end
        if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 350 }) then
            tracker.troopTrainingBusy = true
            r.trace("city_ops_barracks_busy_exit", { trainingBar = isBarracksBusy == true })
            tracker.resetStreak()
            tracker.lastCityOpsAction = "barracks_busy_exit"
            return true
        end
    end

    -- 1a. Arena (`万国探险竞技场` & `挑战列表`): fight weakest opponent (row 5) up to 2 free attempts per run (zero diamonds)
    if nav.isArenaChallengeList(r, anchors) then
        tracker.arenaCombatWait = 0
        tracker.arenaQuickDeployed = false
        local battles = (summary and summary.arenaBattles) or 0
        if battles < 2 and (anchors.btn_arena_fight_swords_row5 or anchors.btn_arena_fight_swords or anchors.btn_arena_fight_swords_row4) then
            local swordName = nil
            local px, py, m = nil, nil, nil
            for _, cand in ipairs({ "btn_arena_fight_swords_row5", "btn_arena_fight_swords", "btn_arena_fight_swords_row4" }) do
                if anchors[cand] then
                    px, py, m = r.find(cand, { quiet = true })
                    if px then
                        swordName = cand
                        break
                    end
                end
            end
            if px and swordName and not (tracker.isSameSpot(swordName, px, py) and tracker.streak >= 2) then
                tracker.inArenaFlow = true
                tracker.tapMatch(r, anchors, swordName, px, py, m, delay + 750)
                r.trace("city_ops_arena_pick_opponent", { battle = battles + 1, anchor = swordName })
                return true
            end
        end
        if anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 300 }) then
            tracker.inArenaFlow = false
            r.trace("city_ops_arena_list_close", { battles = battles })
            tracker.resetStreak()
            return true
        end
    end

    if anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }) then
        tracker.arenaCombatWait = 0
        if not tracker.arenaQuickDeployed and anchors.btn_explore_quick_deploy
            and r.tapAnchor("btn_explore_quick_deploy", { quiet = true, afterMs = delay + 450 }) then
            tracker.arenaQuickDeployed = true
            tracker.resetStreak()
            r.trace("city_ops_arena_quick_deploy", {})
            return true
        end
        local px, py, m = r.find("btn_explore_fight_start", { quiet = true })
        if px and not (tracker.isSameSpot("btn_explore_fight_start", px, py) and tracker.streak >= 2) then
            tracker.arenaQuickDeployed = false
            tracker.arenaCombatWait = 20
            tracker.tapMatch(r, anchors, "btn_explore_fight_start", px, py, m, delay + 1800)
            if summary then
                summary.arenaBattles = (summary.arenaBattles or 0) + 1
            end
            r.trace("city_ops_arena_fight_start", { count = summary and summary.arenaBattles or 1 })
            return true
        end
    end

    if nav.isArenaScreen(r, anchors) then
        tracker.arenaCombatWait = 0
        tracker.arenaQuickDeployed = false
        local battles = (summary and summary.arenaBattles) or 0
        if battles < 2 and anchors.btn_arena_challenge_blue then
            local px, py, m = r.find("btn_arena_challenge_blue", { quiet = true })
            if px and not (tracker.isSameSpot("btn_arena_challenge_blue", px, py) and tracker.streak >= 2) then
                tracker.inArenaFlow = true
                tracker.tapMatch(r, anchors, "btn_arena_challenge_blue", px, py, m, delay + 650)
                r.trace("city_ops_arena_challenge_open", { battle = battles + 1 })
                return true
            end
        end
        if nav.tryTapSubscreenTutorialHand(r, tracker, anchors) then
            return true
        end
        if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 450 }) then
            tracker.inArenaFlow = false
            r.trace("city_ops_arena_exit", { battles = battles })
            tracker.resetStreak()
            return true
        end
    end

    if (tracker.arenaCombatWait or 0) > 0 then
        if nav.isInCity(r, anchors) then
            tracker.arenaCombatWait = 0
            tracker.inArenaFlow = false
        else
            tracker.arenaCombatWait = tracker.arenaCombatWait - 1
            r.heartbeat("arena_combat_wait")
            r.sleep(1500)
            return true
        end
    end

    -- 1b. Construction / Troop Speedup Modal (`建造加速` / `士兵训练加速`): delegate to `shared_accel` (Wave 56.46 / S8_accel)!
    --     Strictly taps whitelisted FREE blue `使用` (`btn_speedup_use_blue`, `{ commit = true }`) and closes cleanly
    --     via top-right X on `accel_no_free_coupons` / `modal_speedup_empty_prompt` without EVER touching yellow `立即完成 💎`!
    local isAccelOpen, accelKind = sharedAccel.isAccelModalOpen(r, anchors)
    local isEmptySpeedupPrompt = (accelKind == "empty_prompt")
    if isAccelOpen then
        if tracker._pendingUpgradeConfirm then
            tracker._pendingUpgradeConfirm = false
            if summary and (summary.cityUpgradesStarted or 0) > 0 then
                summary.cityUpgradesStarted = summary.cityUpgradesStarted - 1
            end
        end
        local accelStatus = "overflow_abort"
        if (tracker.speedupOverflowDismisses or 0) >= 1 then
            tracker.speedupOverflowDismisses = 0
        else
            local accelState = { uses = 0 }
            accelStatus = sharedAccel.stepAccelerate(r, anchors, nav, tracker, accelState, {
                summary = summary,
                queueLine = "build",
                context = "city_ops",
                commit = true,
                maxUses = 1,
                sameSpotStreakCap = 12,
                delayMs = delay,
                afterUseMs = math.min(delay, 420),
                labelPrefix = "city_ops_speedup",
            })
        end
        if accelStatus == "used" then
            r.trace("city_ops_speedup_item_use", { count = summary and summary.speedupsUsed or 1 })
            tracker.lastCityOpsAction = "progress"
            return true
        elseif accelStatus == "dry_commit" then
            tracker.lastCityOpsAction = "progress"
            return true
        end
        -- Out of free speedup items, capped, or hazard blocked -> close speedup modal cleanly (never touch yellow `立即完成`!)
        tracker.speedupsExhausted = true
        tracker.speedupClosedEmpty = true
        if isEmptySpeedupPrompt then
            tracker.troopTrainingBusy = true
        end
        if (anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 300 }))
            or (isEmptySpeedupPrompt and r.tapAnchor("modal_speedup_empty_prompt", { quiet = true, afterMs = delay + 300 })) then
            r.trace("city_ops_speedup_close_empty", { emptyPrompt = isEmptySpeedupPrompt == true, status = accelStatus })
            tracker.inSpeedupModal = false
            tracker.resetStreak()
            tracker.lastCityOpsAction = "speedup_close_empty"
            return true
        end
    end

    -- 1c. World Map Beast / Target Card (`攻击` orange button OR `前往` blue CTA) BEFORE Search drawer
    -- ISS-MUMU2-07 guard: World-Map-only anchors NEVER fire when City HUD (`hud_world_btn`) is visible!
    local inCityHud = anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true })
    if inCityHud then
        tracker.worldSearchTapCount = 0
        tracker.worldSearchStuck = false
        tracker.worldBeastStepDowns = 0
        tracker.worldBeastSteppedDown = false
        tracker.worldBeastPrereqGotoTaps = 0
        tracker._worldSearchPanSettleTicks = 0
        tracker.pendingWorldBeastHunt = false
        tracker.troopTrainingBusy = false
        tracker._lastCityOpsMarchWasBeast = false
        tracker.marchDeployConfirmDismisses = 0
        tracker.lastMarchConfirmAnchor = nil
    else
        -- Wave 56.98 (Ops Wave 63 / ISS-0bfb3b36): If tapping `出征` popped a 2-button confirmation dialog
        -- (`modal_exit_game_cancel_orange`, e.g. low troop power / insufficient troops) that global interrupt
        -- safely dismissed via LEFT orange `取消`, NEVER re-tap `攻击`/`出征` in a period-2 loop! Roll back
        -- phantom march stats, back out cleanly, and yield via `lastCityOpsAction = "blocked"`.
        if (tracker.marchDeployConfirmDismisses or 0) >= 1 then
            local triggerAnchor = tracker.lastMarchConfirmAnchor or "btn_world_march_deploy_blue"
            tracker.marchDeployConfirmDismisses = 0
            tracker.lastMarchConfirmAnchor = nil
            tracker.worldMarchDispatched = false
            tracker._guideWorldMarchSent = false
            if summary then
                if (summary.worldMarchesSent or 0) > 0 then
                    summary.worldMarchesSent = summary.worldMarchesSent - 1
                end
                if tracker._lastCityOpsMarchWasBeast and (summary.worldBeastHunts or 0) > 0 then
                    summary.worldBeastHunts = summary.worldBeastHunts - 1
                end
            end
            tracker._lastCityOpsMarchWasBeast = false
            r.trace("city_ops_march_deploy_confirm_blocked", {
                anchor = triggerAnchor,
            })
            if anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }) then
                nav.tapBackArrowOrKey(r, tracker, anchors, {
                    reason = "exit_march_deploy_confirm_blocked",
                    verifiedBackArrow = true,
                })
            else
                nav.tryBackOrClose(r, tracker, { anchors = anchors })
            end
            tracker.lastCityOpsAction = "blocked"
            return true
        end
        local hasSearchDrawer = (anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true }))
            or (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))
        if anchors.btn_world_beast_attack_orange
            and not nav.findExitOrConfirmCancelAnchor(r, anchors) then
            local px, py, m = r.find("btn_world_beast_attack_orange", { quiet = true })
            if px and not (tracker.isSameSpot("btn_world_beast_attack_orange", px, py) and tracker.streak >= 2) then
                tracker.worldSearchTapCount = 0
                tracker.worldSearchStuck = false
                tracker.worldBeastStepDowns = 0
                tracker.worldBeastSteppedDown = false
                tracker.worldBeastPrereqGotoTaps = 0
                tracker._worldSearchPanSettleTicks = 0
                tracker.pendingWorldBeastHunt = true
                nav.persistSet(r, "guide_world_quest_needs_march_until_ts", os.time() + 1800)
                tracker.tapMatch(r, anchors, "btn_world_beast_attack_orange", px, py, m, delay + 750)
                r.trace("city_ops_world_beast_attack", {})
                return true
            end
        end

        -- Wave 56.93 + Wave 56.94 (Ops Wave 58–59 / ISS-31ab6181 / ISS-5cd2fccb): Prereq-locked Beast card
        -- (`等级6 北极狼` + `必须先击败4级的野兽！` + blue `前往`) pops OVER the open World Search drawer!
        -- Tapping `world_beast_prereq_goto_blue` (bounded <=2x) closes Search & pans (~2.5-3.5s on MuMu) to Lv.4
        -- beast card (`攻击 10`); re-arm `_guideAwaitingWorldCard` so `follow_guide` waits cleanly through the pan!
        if anchors.world_beast_prereq_goto_blue and (tracker.worldBeastPrereqGotoTaps or 0) < 2 then
            local px, py, m = r.find("world_beast_prereq_goto_blue", { quiet = true })
            if px and not (tracker.isSameSpot("world_beast_prereq_goto_blue", px, py) and tracker.streak >= 2) then
                tracker.worldBeastPrereqGotoTaps = (tracker.worldBeastPrereqGotoTaps or 0) + 1
                tracker.worldSearchTapCount = 0
                tracker.worldSearchStuck = false
                tracker.worldBeastStepDowns = 0
                tracker.worldBeastSteppedDown = false
                tracker._worldSearchPanSettleTicks = 0
                tracker._guideAwaitingWorldCard = true
                tracker._guideWorldSettleTicks = 0
                nav.persistSet(r, "guide_world_quest_needs_march_until_ts", os.time() + 1800)
                r.resetStagnation()
                tracker.tapMatch(r, anchors, "world_beast_prereq_goto_blue", px, py, m, delay + 1400)
                r.trace("city_ops_world_beast_prereq_goto", {
                    attempt = tracker.worldBeastPrereqGotoTaps,
                    overSearchDrawer = hasSearchDrawer,
                })
                return true
            end
        end

        -- Wave 56 (Gap #08): When `world_beast_card_cta` (`前往`) AND `world_search_drawer_search` are BOTH visible
        -- without `world_beast_prereq_goto_blue`, skip re-tapping `world_beast_card_cta` so step 1d can step down via `-`!
        if not hasSearchDrawer and anchors.world_beast_card_cta then
            local px, py, m = r.find("world_beast_card_cta", { quiet = true })
            if px and not (tracker.isSameSpot("world_beast_card_cta", px, py) and tracker.streak >= 2) then
                tracker.worldSearchTapCount = 0
                tracker.worldSearchStuck = false
                tracker.worldBeastStepDowns = 0
                tracker.worldBeastSteppedDown = false
                tracker.worldBeastPrereqGotoTaps = 0
                tracker._worldSearchPanSettleTicks = 0
                tracker._guideAwaitingWorldCard = true
                tracker._guideWorldSettleTicks = 0
                nav.persistSet(r, "guide_world_quest_needs_march_until_ts", os.time() + 1800)
                tracker.tapMatch(r, anchors, "world_beast_card_cta", px, py, m, delay + 750)
                r.trace("city_ops_world_beast_cta", {})
                return true
            end
        end

        -- 1d. World Map Search Drawer (`搜索` button + Wave 56.94 pan-settle + Wave 56 Gap #08 Beast level `-` auto step-down up to 3x!
        --     Wave 56.41 ISS-d6d33234: support BOTH `world_search_drawer_search` AND `btn_world_search_blue` on 720p!
        --     Wave 56.132 Round 2 (Ops Wave 97 QA): World Search drawer NEVER has a top-left `<` back arrow
        --     (`btn_top_left_back_arrow`); strictly exclude `<` subscreens so `btn_world_search_blue` NEVER false-matches
        --     centered bottom blue buttons (`Hero Recruitment` on EN Heroes list) or poisons `guide_world_quest_needs_march_until_ts`!)
        local hasBackArrowForWorldSearch = anchors.btn_top_left_back_arrow
            and r.exists("btn_top_left_back_arrow", { quiet = true })
        local searchKey, spx, spy, sm = nil, nil, nil, nil
        if not hasBackArrowForWorldSearch then
            for _, cand in ipairs({ "world_search_drawer_search", "btn_world_search_blue" }) do
                if anchors[cand] then
                    local fx, fy, fm = r.find(cand, { quiet = true })
                    if fx then
                        searchKey, spx, spy, sm = cand, fx, fy, fm
                        break
                    end
                end
            end
        end
        if searchKey then
            local taps = tracker.worldSearchTapCount or 0
            local stepDowns = tracker.worldBeastStepDowns or 0
            nav.persistSet(r, "guide_world_quest_needs_march_until_ts", os.time() + 1800)
            -- Wave 56.94 (Ops Wave 59 / ISS-5cd2fccb): On MuMu (`1440x2560`/`720x1280`), tapping `搜索` pans the map
            -- (~48km, 2.0-3.0s) before popping the prereq card (`world_beast_prereq_goto_blue`) or attack card.
            -- Absorb up to 2 quiet pan-settle ticks (`700ms` each) BEFORE assuming Search failed and tapping `-`!
            if taps >= 1 and not tracker.worldBeastSteppedDown
                and (tracker._worldSearchPanSettleTicks or 0) < 2 then
                tracker._worldSearchPanSettleTicks = (tracker._worldSearchPanSettleTicks or 0) + 1
                tracker._lastCityOpsSettle = true
                r.heartbeat("world_search_pan_settle")
                r.sleep(700)
                return true
            end
            -- If a previous `搜索` kept the drawer open after pan settle (prereq beast locked without `前往`!) and `-` is available, step down level (<= 3)!
            if taps >= 1 and not tracker.worldBeastSteppedDown and stepDowns < 3
                and anchors.btn_world_search_level_minus
                and r.tapAnchor("btn_world_search_level_minus", { quiet = true, afterMs = delay + 350 }) then
                tracker.worldBeastStepDowns = stepDowns + 1
                tracker.worldBeastSteppedDown = true
                tracker._worldSearchPanSettleTicks = 0
                r.resetStagnation()
                r.trace("world_beast_level_step_down", { step = tracker.worldBeastStepDowns, searchAttempt = taps })
                return true
            end
            if (taps < 1 or tracker.worldBeastSteppedDown)
                and taps < 5
                and not (tracker.isSameSpot(searchKey, spx, spy) and tracker.streak >= 3) then
                tracker.worldSearchTapCount = taps + 1
                tracker.worldBeastSteppedDown = false
                tracker._worldSearchPanSettleTicks = 0
                tracker.tapMatch(r, anchors, searchKey, spx, spy, sm, delay + 1150)
                r.trace("city_ops_world_search", { anchor = searchKey, attempt = tracker.worldSearchTapCount, stepDowns = tracker.worldBeastStepDowns or 0 })
                return true
            end
            tracker.worldSearchStuck = true
        end
    end

    local hasSplitSubscreenBack = anchors.btn_top_left_back_arrow
        and r.exists("btn_top_left_back_arrow", { quiet = true })

    -- 2. World Map March Deploy screen (`出征` blue button ONLY, zero diamond stamina buy) — MUST evaluate BEFORE
    --    Split Upgrade Sheet (`btn_upgrade_bottom_right_blue`)! On 16:9 & 720p (`mumu1 c517`, `mumu2 3a34`), March
    --    Formation `出征` matches BOTH `btn_world_march_deploy_blue` AND `btn_upgrade_bottom_right_blue`; running March
    --    Deploy first records `worldMarchDispatched`/`_guideWorldMarchSent`, clears `_guideAwaitingWorldCard`, and emits
    --    canonical `world_beast_hunt_dispatched` whenever dispatched from `city_ops_world_beast_attack`!
    --    Wave 56.1/56.2 (ISS-5467389f / ISS-38f358e9): NEVER false-hit Barracks bottom-right `训练`/`加速`!
    local onBarracksOrTrainingInProgress = tracker.troopTrainingBusy == true
        or (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
        or (anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }))
        or (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
        or (anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
        or (anchors.icon_upgrade_cancel_red and r.exists("icon_upgrade_cancel_red", { quiet = true }))
    local hasMarchDeployBtn = (not inCityHud) and hasSplitSubscreenBack
        and anchors.btn_world_march_deploy_blue
        and r.exists("btn_world_march_deploy_blue", { quiet = true })
    if hasMarchDeployBtn and not onBarracksOrTrainingInProgress then
        local px, py, m = r.find("btn_world_march_deploy_blue", { quiet = true })
        if px and not (tracker.isSameSpot("btn_world_march_deploy_blue", px, py) and tracker.streak >= 2) then
            local isBeastHunt = tracker.pendingWorldBeastHunt == true
            local tapped, tapMeta = true, nil
            if opts and opts.commit == true then
                local spec = anchors.btn_world_march_deploy_blue
                local sx, sy = r.getScale()
                if m and m.scaleX and m.scaleY then sx, sy = m.scaleX, m.scaleY end
                local ox = (spec and spec.tapOffset and spec.tapOffset[1]) or 0
                local oy = (spec and spec.tapOffset and spec.tapOffset[2]) or 0
                tracker.recordTap("btn_world_march_deploy_blue", px, py)
                tapped, tapMeta = r.tap(px + ox * sx, py + oy * sy, {
                    raw = true,
                    label = "btn_world_march_deploy_blue",
                    afterMs = delay + 950,
                    commit = true,
                })
            else
                tracker.tapMatch(r, anchors, "btn_world_march_deploy_blue", px, py, m, delay + 950)
            end
            if tapped and tapMeta ~= "dry_commit" then
                tracker.pendingWorldBeastHunt = false
                tracker._lastCityOpsMarchWasBeast = isBeastHunt
                tracker.worldMarchDispatched = true
                tracker._guideWorldMarchSent = true
                tracker._guideAwaitingWorldCard = false
                tracker._guideWorldSettleTicks = 0
                if summary then
                    summary.worldMarchesSent = (summary.worldMarchesSent or 0) + 1
                    if isBeastHunt then
                        summary.worldBeastHunts = (summary.worldBeastHunts or 0) + 1
                    end
                end
                r.trace("city_ops_world_march_deploy", {
                    count = summary and summary.worldMarchesSent or 1,
                    beastHunt = isBeastHunt,
                })
                if isBeastHunt then
                    r.trace("world_beast_hunt_dispatched", {
                        anchor = "btn_world_march_deploy_blue",
                        source = "city_ops_guide",
                        count = summary and summary.worldBeastHunts or 1,
                    })
                end
                tracker.lastCityOpsAction = "progress"
                return true
            elseif tapMeta == "dry_commit" then
                tracker.pendingWorldBeastHunt = false
                tracker.worldMarchDispatched = true
                tracker._guideWorldMarchSent = true
                tracker._guideAwaitingWorldCard = false
                tracker._guideWorldSettleTicks = 0
                r.trace("city_ops_world_march_deploy_dry_commit", {
                    anchor = "btn_world_march_deploy_blue",
                    beastHunt = isBeastHunt,
                })
                tracker.lastCityOpsAction = "progress"
                return true
            end
        end
    end

    -- 2a. Lv.7->Lv.25 Furnace / Building Split Upgrade Sheet bottom-right blue `升级` ONLY (never left yellow `立即完成`!)
    -- Wave 56.25 (ISS-36872110): Never re-tap `升级` when `tracker.getMoreExhausted` is already set (breaks shortage loop!).
    -- Wave 56.95 (Ops Wave 60): Explicitly guard against March Formation (`hasMarchDeployBtn` / `arena_slg_formation_marker`)
    -- so `btn_upgrade_bottom_right_blue` NEVER misfires on March Formation `出征` or logs fake `city_ops_furnace_or_building_upgrade`!
    -- Wave 56.28 (ISS-cfa309af): On 720p (`0.5x`), `btn_upgrade_bottom_right_blue` misses due to 1px timer-digit anti-aliasing
    -- while `btn_furnace_speedup_left_half` (0/80 FPs across all non-upgrade screens) cleanly hits the bright-blue bottom-right
    -- `升级 00:xx:xx` button at `(379,1238) -> tap(532,1202)`! Strictly guarded off City/World HUD, Hero, Barracks, Furniture
    -- Drawer, full-screen `<` subscreens, and real under-construction markers (`icon_upgrade_cancel_red` / `btn_instant_finish_diamond_bottom`).
    local onMarchOrArenaFormation = hasMarchDeployBtn
        or (anchors.arena_slg_formation_marker and r.exists("arena_slg_formation_marker", { quiet = true }))
    if not tracker.getMoreExhausted and not onMarchOrArenaFormation and anchors.btn_upgrade_bottom_right_blue then
        local px, py, m = r.find("btn_upgrade_bottom_right_blue", { quiet = true })
        if px and not (tracker.isSameSpot("btn_upgrade_bottom_right_blue", px, py) and tracker.streak >= 2) then
            tracker.tapMatch(r, anchors, "btn_upgrade_bottom_right_blue", px, py, m, delay + 750)
            tracker._pendingUpgradeConfirm = true
            if summary then
                summary.cityUpgradesStarted = (summary.cityUpgradesStarted or 0) + 1
            end
            r.trace("city_ops_furnace_or_building_upgrade", { count = summary and summary.cityUpgradesStarted or 1 })
            tracker.lastCityOpsAction = "progress"
            return true
        end
    end
    local onHeroOrBarracksSplit = (hasSplitSubscreenBack and anchors.btn_hero_recruit_entry and r.exists("btn_hero_recruit_entry", { quiet = true }))
        or (anchors.btn_hero_recruit_entry_right and r.exists("btn_hero_recruit_entry_right", { quiet = true }))
        or (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
        or (anchors.hero_list_sort_dropdown and r.exists("hero_list_sort_dropdown", { quiet = true }))
        or (anchors.hero_recruit_preview_icon and r.exists("hero_recruit_preview_icon", { quiet = true }))
        or (anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
        or (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
        or (anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }))
        or (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
        or (anchors.building_tab_furniture_active_border and r.exists("building_tab_furniture_active_border", { quiet = true }))
        or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
    local hasActiveConstructionMarker = (anchors.icon_upgrade_cancel_red and r.exists("icon_upgrade_cancel_red", { quiet = true }))
        or (anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
        or (anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }))
    if not tracker.getMoreExhausted and not inCityHud and not hasSplitSubscreenBack
        and not onMarchOrArenaFormation and not onHeroOrBarracksSplit and not hasActiveConstructionMarker
        and anchors.btn_furnace_speedup_left_half then
        local px, py, m = r.find("btn_furnace_speedup_left_half", { quiet = true })
        if px and not (tracker.isSameSpot("btn_furnace_speedup_left_half", px, py) and tracker.streak >= 2) then
            tracker.tapMatch(r, anchors, "btn_furnace_speedup_left_half", px, py, m, delay + 750)
            tracker._pendingUpgradeConfirm = true
            if summary then
                summary.cityUpgradesStarted = (summary.cityUpgradesStarted or 0) + 1
            end
            r.trace("city_ops_furnace_or_building_upgrade", {
                count = summary and summary.cityUpgradesStarted or 1,
                anchor = "btn_furnace_speedup_left_half_720p",
            })
            tracker.lastCityOpsAction = "progress"
            return true
        end
    end

    -- 2b. Building Upgrade Modal (`盾兵营` / `大使馆` / `城墙` etc.): tap blue `升级` on right side ONLY
    local onResearchStartModal = anchors.btn_research_start_blue
        and r.exists("btn_research_start_blue", { quiet = true })
    if not tracker.getMoreExhausted and not onResearchStartModal and anchors.btn_modal_upgrade_blue then
        local px, py, m = r.find("btn_modal_upgrade_blue", { quiet = true })
        if px and not (tracker.isSameSpot("btn_modal_upgrade_blue", px, py) and tracker.streak >= 2) then
            tracker.tapMatch(r, anchors, "btn_modal_upgrade_blue", px, py, m, delay + 650)
            tracker._pendingUpgradeConfirm = true
            if summary then
                summary.cityUpgradesStarted = (summary.cityUpgradesStarted or 0) + 1
            end
            r.trace("city_ops_building_upgrade", { count = summary and summary.cityUpgradesStarted or 1 })
            tracker.lastCityOpsAction = "progress"
            return true
        end
    end

    -- 3. Furnace / Building Prerequisite unmet (`需要条件 -> 前往`): jump straight to required building!
    -- Wave 56.121 (ISS-ad5b161c): Exclude Furnace drawer (`furnace_drawer_energy_gauge`) where `btn_prereq_goto_blue`
    -- can false-match the right edge of the Furnace `Upgrade` button, ensuring Step 4 fires `city_ops_furnace_upgrade_open`!
    -- Wave 56.128 (Ops Wave 93 / mumu3:ISS-c3aea351): Also exclude Building Furniture Drawers (`inFurnitureDrawer`),
    -- where `btn_prereq_goto_blue` false-matches the right-hand Furniture CTA button after `tryFurnitureAction` caps!
    local onFurnaceDrawerGauge = anchors.furnace_drawer_energy_gauge
        and r.exists("furnace_drawer_energy_gauge", { quiet = true }) or false
    local inFurnitureDrawer = (not onFurnaceDrawerGauge)
        and ((anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
            or (anchors.building_tab_furniture_active_border and r.exists("building_tab_furniture_active_border", { quiet = true }))
            or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true })))
    if not onFurnaceDrawerGauge and not inFurnitureDrawer then
        for _, prereqAnchor in ipairs({ "btn_prereq_goto_blue", "btn_prereq_goto_blue_720p", "btn_prereq_goto_blue_left" }) do
            if anchors[prereqAnchor] then
                local px, py, m = r.find(prereqAnchor, { quiet = true })
                if px and not (tracker.isSameSpot(prereqAnchor, px, py) and tracker.streak >= 3) then
                    tracker.cameraCenteredOnFurnace = false
                    tracker.cameraCenteredOnBuilding = true
                    tracker.tapMatch(r, anchors, prereqAnchor, px, py, m, delay + 650)
                    r.trace("city_ops_prereq_goto", { anchor = prereqAnchor })
                    tracker.lastCityOpsAction = "progress"
                    return true
                end
            end
        end
    end

    -- 4. Furnace drawer header `升级` / `Upgrade` CTA -> open Furnace upgrade/prerequisite sheet
    -- ISS-34729fc0 guard: NEVER fire on a Building Furniture Drawer (`家具`/`幸存者` bottom tabs), where
    -- `btn_furnace_drawer_upgrade` false-hits the furniture upgrade button and causes stagnation bounce!
    -- Wave 56.121 (ISS-ad5b161c / ISS-5d3ddcb8): Exclude verified Furnace drawer (`onFurnaceDrawerGauge`) from
    -- `inFurnitureDrawer` (where `building_tab_furniture_active` false-hits the English `Enabled` pill at (218,1220)),
    -- and prioritize universal `furnace_drawer_energy_gauge` (dead-center `Upgrade` tap at (620,720) @720p / (1238,2080)
    -- @20:9, immune to `tutorial_hand_dr` occlusion & `btn_furnace_drawer_upgrade` -16px Y-offset miss; gated on
    -- `not hasActiveConstructionMarker`) ahead of legacy `btn_furnace_drawer_upgrade` / `_left`!
    local furnaceSheetSettling = tonumber(tracker._furnaceSheetSettleRound) ~= nil
        and (tracker.totalRounds or 0) <= (tonumber(tracker._furnaceSheetSettleRound) + 1)
    if not inFurnitureDrawer and not furnaceSheetSettling then
        for _, upgKey in ipairs({ "furnace_drawer_energy_gauge", "btn_furnace_drawer_upgrade", "btn_furnace_drawer_upgrade_left" }) do
            if anchors[upgKey] and (upgKey ~= "furnace_drawer_energy_gauge" or not hasActiveConstructionMarker) then
                local px, py, m = r.find(upgKey, { quiet = true })
                if px and not (tracker.isSameSpot(upgKey, px, py) and tracker.streak >= 2) then
                    tracker.cameraCenteredOnFurnace = true
                    tracker.cameraCenteredOnBuilding = false
                    tracker._furnaceSheetSettleRound = tracker.totalRounds or 0
                    tracker.tapMatch(r, anchors, upgKey, px, py, m, delay + 1150)
                    r.trace("city_ops_furnace_upgrade_open", { anchor = upgKey })
                    tracker.lastCityOpsAction = "furnace_upgrade_open"
                    return true
                end
            end
        end
    end

    -- 5. Selected building radial menu — Wave 56.100 P0 ZERO-DIAMOND PRECEDENCE:
    --    `立即完成 (💎)` (`btn_building_radial_instant_diamond` / `btn_building_radial_instant_lightning`) and `升级`
    --    (`btn_building_radial_upgrade`) are MUTUALLY EXCLUSIVE on building radials, and City bottom HUD (`hud_world_btn`)
    --    STAYS VISIBLE while a building radial is open! ALWAYS check instant-diamond / instant-lightning FIRST before
    --    trusting `btn_building_radial_upgrade` so a busy training/upgrading radial can NEVER tap into `立即完成`!
    local hasTopBackArrow = anchors.btn_top_left_back_arrow
        and r.exists("btn_top_left_back_arrow", { quiet = true })
    if not hasTopBackArrow then
        local radialInstantAnchor = nil
        if anchors.btn_building_radial_instant_diamond
            and r.exists("btn_building_radial_instant_diamond", { quiet = true }) then
            radialInstantAnchor = "btn_building_radial_instant_diamond"
        elseif anchors.btn_building_radial_instant_lightning
            and r.exists("btn_building_radial_instant_lightning", { quiet = true }) then
            radialInstantAnchor = "btn_building_radial_instant_lightning"
        end
        local hasRadialTrain = anchors.btn_building_radial_train
            and r.exists("btn_building_radial_train", { quiet = true }) or false
        local hasRadialSpeedup = anchors.btn_building_radial_speedup
            and r.exists("btn_building_radial_speedup", { quiet = true }) or false

        if radialInstantAnchor then
            local prereqHoldUntil = tonumber(nav.persistGet(r, "furnace_prereq_troops_hold_until_ts")) or 0
            local hasPrereqHold = prereqHoldUntil > os.time()
            local isTrainingBusy = hasRadialTrain
                or hasPrereqHold
                or (radialInstantAnchor == "btn_building_radial_instant_lightning" and not hasRadialSpeedup)
            local canUseFreeBuildSpeedup = (not isTrainingBusy) and hasRadialSpeedup
                and (not tracker.speedupsExhausted)
                and select(1, isBuildSpeedupAllowed(r, "city_ops", false, "btn_building_radial_speedup"))
            if not canUseFreeBuildSpeedup then
                local actionTag = isTrainingBusy and "radial_training_busy" or "radial_speedup_busy"
                r.trace("city_ops_radial_training_blocked", {
                    anchor = radialInstantAnchor,
                    hasRadialTrain = hasRadialTrain,
                    hasPrereqHold = hasPrereqHold,
                    action = actionTag,
                })
                r.tap(640, 520, {
                    attach = "top",
                    label = "dismiss_busy_building_radial",
                    afterMs = delay + 350,
                })
                tracker.resetStreak()
                tracker.noActionRounds = 0
                r.resetStagnation()
                tracker.lastCityOpsAction = actionTag
                return true
            end
        end

        if (not radialInstantAnchor) and (not hasRadialSpeedup) and anchors.btn_building_radial_upgrade then
            local px, py, m = r.find("btn_building_radial_upgrade", { quiet = true })
            if px and not (tracker.isSameSpot("btn_building_radial_upgrade", px, py) and tracker.streak >= 2) then
                tracker.tapMatch(r, anchors, "btn_building_radial_upgrade", px, py, m, delay + 550)
                r.trace("city_ops_radial_upgrade", {})
                tracker.lastCityOpsAction = "radial_upgrade"
                return true
            end
        end

        local isBarracksTrainingRadial = skipTrain and not inCityHud and hasRadialTrain
        -- Wave 56.96 (Ops Wave 61 / ISS-5a85aa0f mumu1_20261209_124730_bab1): When `btn_building_radial_speedup` is
        -- visible (and not a Barracks training radial needing `训练`), NEVER fall through silently when `speedup.build`
        -- is policy-denied or exhausted! Return `true` with `lastCityOpsAction="radial_speedup_busy"` so `follow_guide`
        -- & `furnace_climb` immediately record construction busy cooldown and yield cleanly (0 `quest_scroll_icon` stagnation!).
        if not isBarracksTrainingRadial and (skipTrain or not hasRadialTrain) and anchors.btn_building_radial_speedup then
            local px, py, m = r.find("btn_building_radial_speedup", { quiet = true })
            if px and not (tracker.isSameSpot("btn_building_radial_speedup", px, py) and tracker.streak >= 2) then
                if tracker.speedupsExhausted then
                    r.trace("city_ops_radial_speedup_busy", {
                        anchor = "btn_building_radial_speedup",
                        reason = "speedups_exhausted",
                    })
                    tracker.lastCityOpsAction = "radial_speedup_busy"
                    return true
                end
                local buildSpOk, buildSpReason = isBuildSpeedupAllowed(r, "city_ops", true, "btn_building_radial_speedup")
                if not buildSpOk then
                    tracker.speedupsExhausted = true
                    r.trace("city_ops_speedup_policy_skipped", {
                        anchor = "btn_building_radial_speedup",
                        reason = buildSpReason or "policy_denied",
                    })
                    tracker.lastCityOpsAction = "radial_speedup_busy"
                    return true
                else
                    tracker.inSpeedupModal = true
                    tracker.radialSpeedupJustTapped = true
                    tracker.tapMatch(r, anchors, "btn_building_radial_speedup", px, py, m, delay + 550)
                    r.trace("city_ops_radial_speedup", {})
                    tracker.lastCityOpsAction = "radial_speedup"
                    return true
                end
            end
        end

        if not skipTrain and not inCityHud and not radialInstantAnchor and anchors.btn_building_radial_train then
            local px, py, m = r.find("btn_building_radial_train", { quiet = true })
            if px and not (tracker.isSameSpot("btn_building_radial_train", px, py) and tracker.streak >= 2) then
                tracker.tapMatch(r, anchors, "btn_building_radial_train", px, py, m, delay + 600)
                r.trace("city_ops_radial_train", {})
                tracker.lastCityOpsAction = "radial_train"
                return true
            end
        end
    end

    return false
end

local BARRACKS_TIER_SLOT_X = { 185, 452, 720, 988, 1255 }
local BARRACKS_TIER_SLOT_Y = 2040 -- attach="bottom" @ 1440x3200 (1400 @ 1440x2560, 700 @ 720x1280)

local function readTargetTroopTier(r, opts)
    opts = opts or {}
    local tier = tonumber(opts.targetTroopTier)
    if tier == nil and r and type(r.getModuleParam) == "function" then
        tier = tonumber(r.getModuleParam("quick_troops_and_barracks", "targetTroopTier", 0))
    end
    tier = math.floor(tier or 0)
    if tier < 0 then tier = 0 end
    if tier > 10 then tier = 10 end
    return tier
end

-- Wave 56.72 (Wave 50 Benchmark Use Case 2): Parameterized troop tier selector (`建造 n 级兵`).
-- Strictly no-op when `targetTier == 0` (preserves default highest-unlocked training with 0 extra taps!).
local function stepSelectTroopTier(r, st, targetTier, delay)
    if targetTier <= 0 or st.tierSelected then
        return false
    end
    if targetTier > 5 and not st.tierStripSwiped then
        st.tierStripSwiped = true
        r.swipe(1220, BARRACKS_TIER_SLOT_Y, 180, BARRACKS_TIER_SLOT_Y, 450, {
            attach = "bottom",
            label = "quick_troops_scroll_tier_strip",
            afterMs = delay + 450,
        })
        r.resetStagnation()
        r.trace("quick_troops_scroll_tier_strip", { targetTier = targetTier })
        return true
    end
    local slotIdx = ((targetTier - 1) % 5) + 1
    local sx = BARRACKS_TIER_SLOT_X[slotIdx] or 720
    st.tierSelected = true
    r.tap(sx, BARRACKS_TIER_SLOT_Y, {
        attach = "bottom",
        label = "quick_troops_select_tier_" .. tostring(targetTier),
        afterMs = delay + 450,
    })
    r.resetStagnation()
    r.trace("quick_troops_select_tier", {
        targetTier = targetTier,
        slot = slotIdx,
        scrolled = st.tierStripSwiped == true,
    })
    return true
end

-- Composable Barracks Training sub-flow (used when autoloop resumes inside Barracks or radial train menu)
function M.registerBarracksFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "barracks"
    local nextState = opts.nextState
    local summary = opts.summary
    local delay = tracker.actionDelayMs

    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"
    local st = { ticks = 0, exitTicks = 0, tierSelected = false, tierStripSwiped = false }

    local function done(r)
        st.ticks = 0
        st.exitTicks = 0
        st.tierSelected = false
        st.tierStripSwiped = false
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("barracks_complete")
    end

    rt.state(sAct, function(r)
        if anchors.barracks_training_progress_bar
            and r.exists("barracks_training_progress_bar", { quiet = true }) then
            local canTrainSp, spReason, spMeta = r.canSpend("speedup.train", {
                edgeId = "edge:speedup.train->troop_power",
                context = "barracks",
            })
            if not canTrainSp then
                r.trace("economy_spend_blocked", {
                    item = "speedup.train",
                    edge = "edge:speedup.train->troop_power",
                    reason = spReason or "policy_denied",
                    hardForbidden = (spMeta and spMeta.hardForbidden == true) or false,
                    context = "barracks",
                    anchor = "btn_speedup_use_blue",
                })
            end
            r.trace("barracks_already_training", {
                source = "training_progress_bar",
                speedupPolicyAllowed = canTrainSp == true,
            })
            st.exitTicks = 0
            return sExit
        end
        if nav.isConstructionSheet(r, anchors) then
            st.exitTicks = 0
            return sExit
        end
        local targetTier = readTargetTroopTier(r, opts)
        if targetTier > 0
            and ((anchors.btn_troop_train_blue and r.exists("btn_troop_train_blue", { quiet = true }))
                or (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))) then
            if stepSelectTroopTier(r, st, targetTier, delay) then
                return
            end
        end
        if anchors.btn_troop_train_blue and r.tapAnchor("btn_troop_train_blue", { quiet = true, afterMs = delay + 600 }) then
            if summary then
                summary.troopsTrained = (summary.troopsTrained or 0) + 1
            end
            r.trace("barracks_train_started", {
                count = summary and summary.troopsTrained or 1,
                targetTier = targetTier,
            })
            st.exitTicks = 0
            return sExit
        end

        local hasTopBackArrow = anchors.btn_top_left_back_arrow
            and r.exists("btn_top_left_back_arrow", { quiet = true })
        local onCityHud = nav.isOnCityOrWorldHud(r, anchors)
        if not hasTopBackArrow and not onCityHud and anchors.btn_building_radial_train
            and r.tapAnchor("btn_building_radial_train", { quiet = true, afterMs = delay + 650 }) then
            st.ticks = 0
            return
        end

        if anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }) then
            r.trace("barracks_already_training", {})
            st.exitTicks = 0
            return sExit
        end

        -- ISS-8e5eccc5: unblock forced tutorial hand immediately if Barracks flow landed on a tutorial-locked subscreen!
        if nav.tryTapSubscreenTutorialHand(r, tracker, anchors) then
            st.ticks = 0
            return
        end

        st.ticks = st.ticks + 1
        if st.ticks >= 4 then
            st.exitTicks = 0
            return sExit
        end
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            return done(r)
        end
        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 6 then
            return done(r)
        end
    end)

    return sAct
end

-- Composable Bag cleanup / safe resource-crate refill flow (strictly ZERO diamond spend).
-- Unpacks 10K Wood / Meat / Coal / Iron crates (+ 1K fallbacks) using inline MAX (`⬆`) + blue `使用`,
-- and also claims safe `其他` tab chests/items when Bag red-dot triggers.
function M.registerBagFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "bag"
    local nextState = opts.nextState
    local summary = opts.summary
    local onEmptyVisit = opts.onEmptyVisit
    local maxUses = tonumber(opts.maxUses) or 8
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"
    local st = {
        enterMisses = 0,
        used = 0,
        refillUsed = 0,
        exitTicks = 0,
        refillMode = false,
        selectedResource = false,
        selectedCrateAnchor = nil,
        maxTapped = false,
        checkedOtherTab = false,
        crateStep = 1,
        idleTicks = 0,
        markerMissTicks = 0,
    }

    local CRATE_ANCHORS = {
        "bag_item_res_chest_10k",
        "bag_item_res_chest_10k",
        "bag_item_coal_10k",
        "bag_item_iron_10k",
        "bag_item_coal_1k",
        "bag_item_iron_1k",
        "bag_item_coal_100",
        "bag_item_iron_100",
        "bag_item_wood_10k",
        "bag_item_meat_10k",
    }

    local function done(r)
        local wasEmpty = (st.used == 0)
        if st.refillUsed > 0 then
            tracker.resourcesRefilled = true
        end
        tracker.getMoreExhausted = false
        tracker.needResourceRefill = false
        if wasEmpty and type(onEmptyVisit) == "function" then
            onEmptyVisit(r, "bag_empty")
        end
        st.enterMisses = 0
        st.used = 0
        st.refillUsed = 0
        st.exitTicks = 0
        st.refillMode = false
        st.selectedResource = false
        st.selectedCrateAnchor = nil
        st.maxTapped = false
        st.checkedOtherTab = false
        st.crateStep = 1
        st.idleTicks = 0
        st.markerMissTicks = 0
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("bag_complete")
    end

    rt.state(sEnter, function(r)
        if tracker.needResourceRefill then
            st.refillMode = true
        end
        if nav.isBagScreen(r, anchors)
            or (anchors.modal_bag_res_limit_warn and r.exists("modal_bag_res_limit_warn", { quiet = true })) then
            st.enterMisses = 0
            st.idleTicks = 0
            st.markerMissTicks = 0
            return sAct
        end
        if (anchors.hud_btn_bag and r.tapAnchor("hud_btn_bag", { quiet = true, afterMs = delay + 650 }))
            or (anchors.signal_hud_bag_red and r.tapAnchor("signal_hud_bag_red", { quiet = true, afterMs = delay + 650 })) then
            st.enterMisses = 0
            st.idleTicks = 0
            st.markerMissTicks = 0
            return sAct
        end
        st.enterMisses = st.enterMisses + 1
        if st.enterMisses >= 3 then
            return done(r)
        end
    end)

    rt.state(sAct, function(r)
        -- 0. Storehouse protection-limit warning modal (`警示 -> 坚持使用`) when unpacking 10K crates:
        --    Wait cleanly through its 1-3s grey countdown (`坚持使用(N)`), then tap blue `坚持使用` ONLY (0% FP vs diamond modals!).
        if anchors.modal_bag_res_limit_warn and r.exists("modal_bag_res_limit_warn", { quiet = true }) then
            st.markerMissTicks = 0
            if anchors.btn_bag_warn_proceed_blue
                and r.tapAnchor("btn_bag_warn_proceed_blue", { quiet = true, afterMs = delay + 750 }) then
                r.resetStagnation()
                st.idleTicks = 0
                tracker.resourcesRefilled = true
                r.trace("bag_res_limit_warn_confirmed", { count = st.used, refillUsed = st.refillUsed })
                return
            end
            r.sleep(700)
            return
        end

        if not nav.isBagScreen(r, anchors) then
            st.markerMissTicks = st.markerMissTicks + 1
            if st.markerMissTicks < 2 then
                r.sleep(450)
                return
            end
            st.exitTicks = 0
            return sExit
        end
        st.markerMissTicks = 0

        if st.used >= maxUses or (st.refillMode and st.refillUsed >= 6) then
            st.exitTicks = 0
            return sExit
        end

        -- 1. Inline Bag item card expanded (`使用` blue button visible — centered single-CTA OR right-hand `详情|使用` dual-CTA!):
        --    In refillMode, ONLY use when we explicitly selected a verified Wood/Meat/Coal/Iron/Supply-Chest crate!
        --    (Strictly NEVER taps `使用` on Diamond pouches or unselected items!)
        local inlineUseAnchor = nil
        if anchors.btn_bag_inline_use_blue and r.exists("btn_bag_inline_use_blue", { quiet = true }) then
            inlineUseAnchor = "btn_bag_inline_use_blue"
        elseif st.selectedResource and anchors.btn_bag_inline_use_right_blue
            and r.exists("btn_bag_inline_use_right_blue", { quiet = true }) then
            inlineUseAnchor = "btn_bag_inline_use_right_blue"
        end
        if inlineUseAnchor then
            if (not st.refillMode) or st.selectedResource then
                if st.selectedResource and not st.maxTapped and anchors.btn_bag_inline_max_blue
                    and r.tapAnchor("btn_bag_inline_max_blue", { quiet = true, afterMs = delay + 350 }) then
                    st.maxTapped = true
                    r.resetStagnation()
                    r.trace("bag_resource_max_selected", {})
                    return
                end
                local bagNodeId, bagEdgeId, bagCtx
                if st.selectedResource then
                    bagNodeId, bagEdgeId = resolveBagCratePolicy(st.selectedCrateAnchor)
                    bagCtx = st.refillMode and "bag_refill" or "proactive_bag"
                else
                    bagNodeId = "item.alliance_chest"
                    bagEdgeId = nil
                    bagCtx = "bag_chest"
                end
                local ok, tag = r.commitSpend(bagNodeId, inlineUseAnchor, {
                    edgeId = bagEdgeId,
                    context = bagCtx,
                    quiet = true,
                    afterMs = delay + 800,
                })
                if ok then
                    r.resetStagnation()
                    st.used = st.used + 1
                    if st.selectedResource then
                        st.refillUsed = st.refillUsed + 1
                        tracker.resourcesRefilled = true
                    end
                    st.selectedResource = false
                    st.selectedCrateAnchor = nil
                    st.maxTapped = false
                    st.idleTicks = 0
                    tracker.speedupsExhausted = false
                    if summary then
                        summary.bagItemsUsed = (summary.bagItemsUsed or 0) + 1
                    end
                    r.trace("bag_item_used", { count = st.used, refillUsed = st.refillUsed, mode = inlineUseAnchor, item = bagNodeId })
                    return
                elseif tag and tag ~= "anchor_not_found" then
                    st.selectedResource = false
                    st.selectedCrateAnchor = nil
                    st.maxTapped = false
                    st.idleTicks = st.idleTicks + 1
                    r.trace("bag_policy_denied", { item = bagNodeId, edge = bagEdgeId or "", context = bagCtx, reason = tag })
                end
            end
        end

        -- 2. Wave 56.33 (ISS-9cd3ebf2): Proactive Bag resource-crate consumption disabled by default (game auto-refills
        --    resources on demand via `获取更多` during construction/research/training). Opt-in ONLY via allowProactiveResourceCrates!
        if st.refillMode and opts.allowProactiveResourceCrates == true then
            while st.crateStep <= #CRATE_ANCHORS do
                local key = CRATE_ANCHORS[st.crateStep]
                st.crateStep = st.crateStep + 1
                if anchors[key] and r.tapAnchor(key, { quiet = true, afterMs = delay + 550 }) then
                    st.selectedResource = true
                    st.selectedCrateAnchor = key
                    st.maxTapped = false
                    st.idleTicks = 0
                    r.resetStagnation()
                    r.trace("bag_select_resource_crate", { crate = key })
                    return
                end
            end
        end

        -- 3. Switch to `其他` tab once when red dot is visible (chests / shards / VIP points / speedup boxes!)
        if not st.checkedOtherTab and not st.refillMode
            and anchors.bag_tab_other_red
            and r.tapAnchor("bag_tab_other_red", { quiet = true, afterMs = delay + 550 }) then
            st.checkedOtherTab = true
            st.idleTicks = 0
            r.resetStagnation()
            r.trace("bag_switch_other_tab", {})
            return
        end

        -- 4. Legacy / popup blue `使用` button fallback (non-refill chest/gift tab only)
        if not st.refillMode and anchors.btn_bag_use_blue
            and r.exists("btn_bag_use_blue", { quiet = true }) then
            local ok, tag = r.commitSpend("item.alliance_chest", "btn_bag_use_blue", {
                context = "bag_chest",
                quiet = true,
                afterMs = delay + 550,
            })
            if ok then
                r.resetStagnation()
                st.used = st.used + 1
                tracker.speedupsExhausted = false
                if summary then
                    summary.bagItemsUsed = (summary.bagItemsUsed or 0) + 1
                end
                r.trace("bag_item_used", { count = st.used, mode = "modal", item = "item.alliance_chest" })
                return
            elseif tag and tag ~= "anchor_not_found" then
                r.trace("bag_policy_denied", { item = "item.alliance_chest", context = "bag_chest", reason = tag })
            end
        end

        st.idleTicks = st.idleTicks + 1
        if st.idleTicks >= 2 then
            st.exitTicks = 0
            return sExit
        end
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            return done(r)
        end
        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 6 then
            return done(r)
        end
    end)

    return sEnter
end

-- Composable Quick-Queue Idle Barracks Training Flow (`城镇 -> 部队训练 空闲中` -> `训练` -> blue `训练`).
-- Trains ALL 3 idle troop types (盾兵/矛兵/射手) deterministically with zero camera drift & zero diamonds!
function M.registerQuickTroopsFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "quick_troops"
    local nextState = opts.nextState
    local summary = opts.summary
    local onEmptyVisit = opts.onEmptyVisit
    local onResourceShortage = opts.onResourceShortage
    local onBusy = opts.onBusy
    local onDone = opts.onDone
    local onQuickQueueBusyHandoff = opts.onQuickQueueBusyHandoff
    local maxBarracks = tonumber(opts.maxBarracks) or 3
    local delay = tracker.actionDelayMs

    local sQueue = prefix .. "_queue"
    local sTrain = prefix .. "_train"
    local sExit = prefix .. "_exit"

    local st = {
        trainedThisVisit = 0,
        ticks = 0,
        barracksNoBtnTicks = 0,
        openTries = 0,
        tabSwitchTries = 0,
        exitTicks = 0,
        skipTopUnbuilt = false,
        triedMarksmanFallback = false,
        trainTapped = false,
        trainVerifyTicks = 0,
        tierSelected = false,
        tierStripSwiped = false,
        fromDoneCheck = false,
        refilledThisVisit = false,
        sawBusy = false,
        busyReported = false,
        shortageHit = false,
        exitReason = nil,
    }

    local function finish(r, reason)
        local finalReason = reason or st.exitReason or "exited_to_city"
        local trained = st.trainedThisVisit
        local wasBusy = st.sawBusy
            or string.find(finalReason, "busy", 1, true) ~= nil
            or string.find(finalReason, "already_training", 1, true) ~= nil
        local busyReported = st.busyReported
        local wasShortage = st.shortageHit or finalReason == "resource_shortage"
        st.trainedThisVisit = 0
        st.ticks = 0
        st.barracksNoBtnTicks = 0
        st.openTries = 0
        st.tabSwitchTries = 0
        st.exitTicks = 0
        st.skipTopUnbuilt = false
        st.triedMarksmanFallback = false
        st.trainTapped = false
        st.trainVerifyTicks = 0
        st.tierSelected = false
        st.tierStripSwiped = false
        st.fromDoneCheck = false
        st.refilledThisVisit = false
        st.sawBusy = false
        st.busyReported = false
        st.shortageHit = false
        st.exitReason = nil
        tracker.resetStreak()
        r.trace("quick_troops_done", { reason = finalReason, trained = trained })
        if trained == 0 then
            if wasShortage and type(onResourceShortage) == "function" then
                onResourceShortage(r, finalReason)
            elseif wasBusy then
                if not busyReported and type(onBusy) == "function" then
                    onBusy(r, finalReason)
                end
            elseif type(onEmptyVisit) == "function" then
                onEmptyVisit(r, finalReason)
            end
        end
        if type(onDone) == "function" then
            onDone(r, finalReason, trained)
        end
        if nextState then return nextState end
        r.succeed("quick_troops_complete")
    end

    rt.state(sQueue, function(r)
        if st.trainedThisVisit >= maxBarracks then
            st.exitTicks = 0
            st.exitReason = "max_barracks_trained"
            return sExit
        end

        local hasTopBackArrow = anchors.btn_top_left_back_arrow
            and r.exists("btn_top_left_back_arrow", { quiet = true })
        local onCityHud = nav.isOnCityOrWorldHud(r, anchors)
        if (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
            or (anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }))
            or (not hasTopBackArrow and not onCityHud and anchors.btn_building_radial_train and r.exists("btn_building_radial_train", { quiet = true })) then
            st.ticks = 0
            st.barracksNoBtnTicks = 0
            st.refilledThisVisit = false
            st.trainTapped = false
            st.trainVerifyTicks = 0
            st.tierSelected = false
            st.tierStripSwiped = false
            st.radialTrainTappedSettle = false
            st.radialTrainTries = 0
            return sTrain
        end

        if nav.isQuickQueueOpen(r, anchors) then
            local cityTabActive = nav.isQuickQueueCityTabActive(r, anchors)
            local dailyActive = nav.isQuickQueueDailyTabActive(r, anchors)
            local cityInactive = anchors.quick_queue_tab_city_inactive
                and r.exists("quick_queue_tab_city_inactive", { quiet = true })
            local extremeFrostCityFallback = (not cityTabActive)
                and (not dailyActive)
                and (not cityInactive)
                and (st.tabSwitchTries >= 2)
                and (anchors.quick_queue_drawer_marker and r.exists("quick_queue_drawer_marker", { quiet = true }))
            if not cityTabActive and not extremeFrostCityFallback then
                st.tabSwitchTries = st.tabSwitchTries + 1
                if st.tabSwitchTries <= 2 then
                    local _, via = nav.trySwitchQuickQueueToCityTab(r, anchors, delay + 450)
                    r.trace("quick_troops_qq_switch_city", { attempt = st.tabSwitchTries, via = via })
                    return
                end
                st.ticks = st.ticks + 1
                if st.ticks >= 2 then
                    nav.closeQuickQueue(r, anchors, delay + 300)
                    return finish(r, "qq_timeout")
                end
                return
            end
            st.tabSwitchTries = 0
            if anchors.quick_queue_troop_done_check
                and r.tapAnchor("quick_queue_troop_done_check", { quiet = true, afterMs = delay + 800 }) then
                nav.persistDelete(r, "troops_busy_streak")
                st.ticks = 0
                st.barracksNoBtnTicks = 0
                st.refilledThisVisit = false
                st.openTries = 0
                st.fromDoneCheck = true
                st.trainTapped = false
                st.trainVerifyTicks = 0
                st.tierSelected = false
                st.tierStripSwiped = false
                st.radialTrainTappedSettle = false
                st.radialTrainTries = 0
                tracker.cameraCenteredOnFurnace = false
                r.trace("quick_troops_collect_done", { visit = st.trainedThisVisit + 1 })
                return sTrain
            end
            if st.skipTopUnbuilt then
                st.triedMarksmanFallback = true
                if anchors.quick_queue_marksman_idle_go
                    and r.tapAnchor("quick_queue_marksman_idle_go", { quiet = true, afterMs = delay + 750 }) then
                    nav.persistDelete(r, "troops_busy_streak")
                    st.ticks = 0
                    st.barracksNoBtnTicks = 0
                    st.refilledThisVisit = false
                    st.openTries = 0
                    st.fromDoneCheck = false
                    st.trainTapped = false
                    st.trainVerifyTicks = 0
                    st.tierSelected = false
                    st.tierStripSwiped = false
                    st.radialTrainTappedSettle = false
                    st.radialTrainTries = 0
                    tracker.cameraCenteredOnFurnace = false
                    r.trace("quick_troops_jump_marksman_fallback", { visit = st.trainedThisVisit + 1 })
                    return sTrain
                end
                st.sawBusy = true
                if type(onBusy) == "function" then
                    st.busyReported = true
                    onBusy(r, "remaining_barracks_busy_or_unbuilt")
                end
                local handoff = type(onQuickQueueBusyHandoff) == "function"
                    and onQuickQueueBusyHandoff(r, "troops", "remaining_barracks_busy_or_unbuilt") or nil
                if handoff then
                    local trained = st.trainedThisVisit
                    st.trainedThisVisit = 0
                    st.ticks = 0
                    st.barracksNoBtnTicks = 0
                    st.refilledThisVisit = false
                    st.openTries = 0
                    st.fromDoneCheck = false
                    st.tabSwitchTries = 0
                    st.skipTopUnbuilt = false
                    st.triedMarksmanFallback = false
                    st.sawBusy = false
                    st.busyReported = false
                    tracker.resetStreak()
                    r.trace("quick_troops_done", { reason = "qq_handoff:" .. tostring(handoff), trained = trained })
                    return handoff
                end
                nav.closeQuickQueue(r, anchors, delay + 300)
                return finish(r, "remaining_barracks_busy_or_unbuilt")
            end
            if anchors.quick_queue_troop_idle_go
                and r.tapAnchor("quick_queue_troop_idle_go", { quiet = true, afterMs = delay + 750 }) then
                nav.persistDelete(r, "troops_busy_streak")
                st.ticks = 0
                st.barracksNoBtnTicks = 0
                st.refilledThisVisit = false
                st.openTries = 0
                st.fromDoneCheck = false
                st.trainTapped = false
                st.trainVerifyTicks = 0
                st.tierSelected = false
                st.tierStripSwiped = false
                st.radialTrainTappedSettle = false
                st.radialTrainTries = 0
                tracker.cameraCenteredOnFurnace = false
                r.trace("quick_troops_jump_idle", { visit = st.trainedThisVisit + 1 })
                return sTrain
            end
            st.sawBusy = true
            if type(onBusy) == "function" then
                st.busyReported = true
                onBusy(r, "all_barracks_busy")
            end
            local handoff = type(onQuickQueueBusyHandoff) == "function"
                and onQuickQueueBusyHandoff(r, "troops", "all_barracks_busy") or nil
            if handoff then
                local trained = st.trainedThisVisit
                st.trainedThisVisit = 0
                st.ticks = 0
                st.barracksNoBtnTicks = 0
                st.refilledThisVisit = false
                st.openTries = 0
                st.tabSwitchTries = 0
                st.skipTopUnbuilt = false
                st.triedMarksmanFallback = false
                st.sawBusy = false
                st.busyReported = false
                tracker.resetStreak()
                r.trace("quick_troops_done", { reason = "qq_handoff:" .. tostring(handoff), trained = trained })
                return handoff
            end
            nav.closeQuickQueue(r, anchors, delay + 300)
            return finish(r, "all_barracks_busy")
        end

        -- Wave 56.76 (Ops Wave 41 / mumu2 9cf0 + phone dedf/8355): Track `st.openTries` separately from `st.ticks` so
        -- 1-3 transient 720p dusk/blizzard flicker frames NEVER exhaust `openQuickQueue` before the tab matches, and
        -- fall back to 1 left-edge tap when Quick-Queue is known unlocked (`qq_unlocked=1`) under `-50°C` blizzard!
        if nav.isInCity(r, anchors) then
            if nav.hasQuickQueueTab(r, anchors) then
                if st.openTries < 2 and nav.openQuickQueue(r, anchors, delay + 550) then
                    st.openTries = st.openTries + 1
                    st.ticks = 0
                    return
                end
                return finish(r, "qq_absent")
            end
            st.ticks = st.ticks + 1
            if (st.ticks == 2 or (st.ticks == 3 and nav.isQuickQueueKnownUnlocked(r, tracker, anchors))) and st.openTries < 2 then
                st.openTries = st.openTries + 1
                nav.tapQuickQueueEdgeFallback(r, delay + 650, {
                    attempt = st.openTries,
                    label = "quick_troops_open_qq_edge",
                })
                r.resetStagnation()
                r.trace("quick_troops_open_qq_edge", { attempt = st.openTries })
                return
            end
            if st.ticks >= 5 then
                return finish(r, "qq_absent")
            end
            r.sleep(350)
            return
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end
        st.ticks = st.ticks + 1
        if st.ticks >= 4 then
            return finish(r, "orient_timeout")
        end
    end)

    rt.state(sTrain, function(r)
        if tracker.builderQueueFull then
            tracker.builderQueueFull = false
            st.skipTopUnbuilt = true
            st.trainTapped = false
            st.trainVerifyTicks = 0
            st.exitTicks = 0
            st.exitReason = "builder_queue_full"
            return sExit
        end

        -- Wave 56.38 (ISS-2bc52212): Check `modal_get_more_header` BEFORE `barracks_training_progress_bar` / `btn_troop_train_blue`
        -- so if tapping `训练` popped a resource-shortage modal (e.g. Iron short on 1440x2560 Marksman Camp),
        -- we immediately run zero-diamond left batch refill (`×N`) OR cleanly exit with `resource_shortage` + `shortage_wake_gather`!
        if anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }) then
            st.trainTapped = false
            st.trainVerifyTicks = 0
            st.radialTrainTappedSettle = false
            st.radialTrainTries = 0
            if M.tryCityUpgradeStep(r, tracker, anchors, summary, { skipTrain = true, getMoreSource = "quick_troops" }) then
                if tracker.lastCityOpsAction == "get_more_close_empty" then
                    tracker.getMoreExhausted = false
                    st.shortageHit = true
                    st.exitReason = "resource_shortage"
                    r.trace("quick_troops_resource_shortage", {
                        resource = tracker.lastShortageResource or nav.persistGet(r, "last_shortage_resource") or "unknown",
                    })
                    st.exitTicks = 0
                    return sExit
                end
                st.refilledThisVisit = true
                st.barracksNoBtnTicks = 0
                st.ticks = 0
                return
            end
        else
            M.resetGetMoreVisitState(tracker)
        end

        if not nav.isOnCityOrWorldHud(r, anchors)
            and anchors.modal_shortage_close_x and r.exists("modal_shortage_close_x", { quiet = true }) then
            st.trainTapped = false
            st.trainVerifyTicks = 0
            st.shortageHit = true
            st.exitReason = "resource_shortage"
            tracker.needResourceRefill = true
            r.tapAnchor("modal_shortage_close_x", { quiet = true, afterMs = delay + 350 })
            r.trace("quick_troops_resource_shortage", { source = "modal_shortage_close_x" })
            st.exitTicks = 0
            return sExit
        end

        if anchors.barracks_training_progress_bar
            and r.exists("barracks_training_progress_bar", { quiet = true }) then
            if st.trainTapped then
                st.trainTapped = false
                st.trainVerifyTicks = 0
                st.trainedThisVisit = st.trainedThisVisit + 1
                if summary then
                    summary.troopsTrained = (summary.troopsTrained or 0) + 1
                end
                r.trace("quick_troops_started", { total = summary and summary.troopsTrained or 1, confirmed = "progress_bar" })
                st.exitReason = "trained"
            else
                st.sawBusy = true
                st.exitReason = "barracks_already_training"
                r.trace("barracks_already_training", { source = "quick_troops", trained = st.trainedThisVisit })
                r.trace("quick_troops_barracks_already_training", { trained = st.trainedThisVisit })
            end
            st.exitTicks = 0
            return sExit
        end

        if st.trainTapped then
            local trainBtnStillVisible = anchors.btn_troop_train_blue
                and r.exists("btn_troop_train_blue", { quiet = true })
            if not trainBtnStillVisible then
                st.trainTapped = false
                st.trainVerifyTicks = 0
                st.trainedThisVisit = st.trainedThisVisit + 1
                if summary then
                    summary.troopsTrained = (summary.troopsTrained or 0) + 1
                end
                r.trace("quick_troops_started", { total = summary and summary.troopsTrained or 1, confirmed = "btn_cleared" })
                st.exitReason = "trained"
                st.exitTicks = 0
                return sExit
            end
            st.trainVerifyTicks = st.trainVerifyTicks + 1
            if st.trainVerifyTicks >= 2 then
                st.trainTapped = false
                st.trainVerifyTicks = 0
                st.exitReason = "barracks_train_no_change"
                r.trace("quick_troops_train_no_change", { trained = st.trainedThisVisit })
                st.exitTicks = 0
                return sExit
            end
            r.sleep(400)
            return
        end

        local targetTier = readTargetTroopTier(r, opts)
        if targetTier > 0 and not st.tierSelected
            and ((anchors.btn_troop_train_blue and r.exists("btn_troop_train_blue", { quiet = true }))
                or (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))) then
            if stepSelectTroopTier(r, st, targetTier, delay) then
                st.ticks = 0
                st.barracksNoBtnTicks = 0
                return
            end
        end

        if anchors.btn_troop_train_blue and r.tapAnchor("btn_troop_train_blue", { quiet = true, afterMs = delay + 750 }) then
            st.trainTapped = true
            st.trainVerifyTicks = 0
            st.ticks = 0
            st.barracksNoBtnTicks = 0
            r.resetStagnation()
            r.trace("quick_troops_train_tap", {
                visit = st.trainedThisVisit + 1,
                targetTier = targetTier,
            })
            return
        end

        local onBarracksNow = anchors.barracks_screen_marker
            and r.exists("barracks_screen_marker", { quiet = true }) or false
        if targetTier > 0 and st.tierSelected and onBarracksNow then
            r.trace("quick_troops_target_tier_locked", { targetTier = targetTier })
            st.sawBusy = true
            st.exitReason = "target_tier_locked"
            st.exitTicks = 0
            return sExit
        end

        local hasTopBackArrow = anchors.btn_top_left_back_arrow
            and r.exists("btn_top_left_back_arrow", { quiet = true })
        if onBarracksNow or hasTopBackArrow then
            st.radialTrainTappedSettle = false
            st.radialTrainTries = 0
        end
        -- Wave 56.111 (Ops Wave 76 / ISS-e3aaa6d8): 1-round post-tap settle guard on `btn_building_radial_train`!
        -- On 1440x2560 & 720x1280, `btn_building_radial_train` (`(987,1713)` / `(494,859)`) shares exact screen
        -- coordinates with the Barracks `木材` cost button; blind consecutive double-taps during Barracks fade-in
        -- landed on `木材` and popped an already-full single-tab `获取更多 (木材)` modal!
        if not hasTopBackArrow and not onBarracksNow and anchors.btn_building_radial_train
            and r.exists("btn_building_radial_train", { quiet = true }) then
            if st.radialTrainTappedSettle then
                st.radialTrainTappedSettle = false
                r.heartbeat("barracks_radial_train_settle")
                r.sleep(650)
                return
            end
            if (st.radialTrainTries or 0) < 2
                and r.tapAnchor("btn_building_radial_train", { quiet = true, afterMs = delay + 950 }) then
                st.radialTrainTappedSettle = true
                st.radialTrainTries = (st.radialTrainTries or 0) + 1
                st.ticks = 0
                st.barracksNoBtnTicks = 0
                return
            end
        end

        -- Unbuilt Barracks empty-plot `建造` CTA (e.g. `矛兵营` 1s build unlocked at Furnace Lv.9)
        if anchors.btn_build_bottom and r.tapAnchor("btn_build_bottom", { quiet = true, afterMs = delay + 750 }) then
            st.ticks = 0
            st.barracksNoBtnTicks = 0
            r.trace("quick_troops_build_barracks", {})
            return
        end

        for _, handName in ipairs({ "tutorial_hand_dl", "tutorial_hand_dr", "tutorial_hand_down", "tutorial_hand_ul", "tutorial_hand_up", "tutorial_hand_ur" }) do
            if anchors[handName] then
                local hpx, hpy, hm = r.find(handName, { quiet = true })
                if hpx and not (hpx > 1050 and hpy > 2150) and not (hpx > 1140 and hpy < 850) then
                    local sy = (hm and hm.scaleY and hm.scaleY > 0) and hm.scaleY or (select(2, r.getScale()) or 1.0)
                    tracker.tapMatch(r, anchors, handName, hpx, hpy, hm, delay + 750)
                    st.ticks = 0
                    st.barracksNoBtnTicks = 0
                    -- Wave 56.88 (Ops Wave 53 / mumu1_205355): When tutorial hand overlays Barracks lower train CTA,
                    -- mark `trainTapped=true` so the next frame's `barracks_training_progress_bar` confirms `trained=1`
                    -- instead of misclassifying our own newly started training as `barracks_already_training`!
                    local tappedTrainCta = onBarracksNow and (hpy >= (1900 * sy))
                    if tappedTrainCta then
                        st.trainTapped = true
                        st.trainVerifyTicks = 0
                    end
                    r.trace("quick_troops_tutorial_hand", {
                        anchor = handName,
                        trainCta = tappedTrainCta or nil,
                        y = hpy,
                    })
                    return
                end
            end
        end

        -- Wave 56.88 + Wave 56.103 (Ops Wave 53/68 / mumu1_205919 + mumu2_212701_b5b7): Use dedicated `st.barracksNoBtnTicks`
        -- (isolated from shortage-refill modal fade-in `st.ticks`) so Barracks gets full settle ticks (`< 4` after refill,
        -- `< 2` normally) to render `btn_troop_train_blue` after `modal_get_more_header` closes on slow 720p emulators!
        if onBarracksNow then
            st.barracksNoBtnTicks = st.barracksNoBtnTicks + 1
            local maxNoBtnSettle = st.refilledThisVisit and 4 or 2
            if st.barracksNoBtnTicks < maxNoBtnSettle then
                r.heartbeat("quick_troops_barracks_settle")
                r.sleep(400)
                return
            end
            r.trace("quick_troops_barracks_no_btn", {
                trained = st.trainedThisVisit,
                refilled = st.refilledThisVisit,
            })
            st.exitReason = "barracks_no_btn"
            st.exitTicks = 0
            return sExit
        end

        st.ticks = st.ticks + 1
        -- Wave 56.81 (Ops Wave 46 / phone d197 C2 R35-R42): After jumping to a Barracks with finished troops
        -- (`fromDoneCheck`), tap #1 collects finished troops, tick #2 absorbs 1 settle beat for the collect burst
        -- animation, and ticks #3..5 send up to 3 select taps so Barracks radial (`btn_building_radial_train`) opens!
        if st.fromDoneCheck and nav.isInCity(r, anchors) then
            if st.ticks == 1 then
                r.tap(720, 1540, { attach = "center", label = "barracks_collect_or_select", afterMs = delay + 900 })
                return
            elseif st.ticks == 2 then
                r.heartbeat("barracks_collect_settle")
                r.sleep(650)
                return
            elseif st.ticks >= 3 and st.ticks <= 5 then
                r.tap(720, 1540, { attach = "center", label = "barracks_collect_or_select", afterMs = delay + 750 })
                return
            elseif st.ticks == 6 then
                r.sleep(450)
                return
            end
        elseif (st.ticks >= 1 and st.ticks <= 3) and nav.isInCity(r, anchors) then
            r.tap(720, 1540, { attach = "center", label = "barracks_collect_or_select", afterMs = delay + 700 })
            return
        elseif st.ticks == 4 and nav.isInCity(r, anchors) then
            r.sleep(450)
            return
        end
        local maxEnterTicks = (st.fromDoneCheck or st.refilledThisVisit) and 7 or 5
        if st.ticks >= maxEnterTicks then
            st.exitReason = st.exitReason or "barracks_enter_timeout"
            st.exitTicks = 0
            return sExit
        end
        if hasTopBackArrow and not nav.isInCity(r, anchors) then
            r.sleep(350)
        end
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            if st.skipTopUnbuilt and not st.triedMarksmanFallback and not tracker.needResourceRefill then
                st.ticks = 0
                st.barracksNoBtnTicks = 0
                st.refilledThisVisit = false
                st.busyReported = false
                st.openTries = 0
                st.fromDoneCheck = false
                st.tabSwitchTries = 0
                st.exitReason = nil
                return sQueue
            end
            if st.trainedThisVisit > 0 and st.trainedThisVisit < maxBarracks and not tracker.needResourceRefill and not st.shortageHit then
                st.ticks = 0
                st.barracksNoBtnTicks = 0
                st.refilledThisVisit = false
                st.busyReported = false
                st.openTries = 0
                st.fromDoneCheck = false
                st.tabSwitchTries = 0
                st.exitReason = nil
                return sQueue
            end
            return finish(r, st.exitReason or "exited_to_city")
        end
        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 6 then
            return finish(r, "exit_timeout")
        end
    end)

    return sQueue
end

-- Composable Furnace-First Construction Climb Flow (Lv.7 -> Lv.25, strictly ZERO diamond spend).
-- Opens Great Furnace / Idle Builder 1 deterministically via Left Quick-Queue Drawer (`城镇 -> 建筑队列 队列1`),
-- follows unmet prerequisite `[前往]` chains, constructs empty-plot buildings, upgrades buildings,
-- triggers automatic Bag Resource Refill on `资源不足`, and accelerates timers using FREE speedup items ONLY.
function M.registerFurnaceClimbFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "furnace_climb"
    local nextState = opts.nextState
    local summary = opts.summary
    local onBusy = opts.onBusy
    local onDone = opts.onDone
    local maxSteps = tonumber(opts.maxSteps) or 65
    local delay = tracker.actionDelayMs

    local sOpen = prefix .. "_open"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local st = {
        steps = 0,
        openPhase = 0,
        missTicks = 0,
        exitTicks = 0,
        exitLoops = 0,
        furnitureDrawerTaps = 0,
        recoveryTries = 0,
        consecutiveModalNoAction = 0,
        speedupOpened = false,
        radialSpeedupTried = false,
        justStartedPrereqBuild = false,
        justStartedUpgrade = false,
        justFinishedSpeedup = false,
        jumpedViaQuickQueue = false,
        jumpedBusyBuilder = false,
        centeringFurnace = false,
        furnaceCenterStage = 0,
        furnaceCenterTicks = 0,
        triedFurnaceFirst = false,
        triedPreQqDirectTap = false,
        triedTempBadge = false,
        awaitingTempBadge = false,
        tempBadgeWait = 0,
        postFurnaceTapWait = 0,
        triedPreQqCenter = false,
        preQqPanSpec = nil,
        clearedExitRadial = false,
        speedupsExhaustedExit = false,
        furnaceUpgradeOpenCount = 0,
        onFurnaceUpgradeSheet = false,
        furnaceUpgradeSheetWait = 0,
        headerUpgradeSettleTicks = 0,
        qqConfirmedIdle = false,
        tempJumpTried = false,
        pendingTempBadgeTap = false,
        prereqTrainingBusyExit = false,
        furnaceIgniteTried = false,
        qqTimeoutFallbackUsed = false,
        qqEdgeFallbackTaps = 0,
        fromPrereqGoto = false,
        prereqCollectPending = false,
        prereqCollectSettleTicks = 0,
        prereqCollectFollowupUsed = false,
        staleRadialDismissed = false,
        reopenCount = 0,
        tempBadgeWasWarm = false,
        emptyFurnitureDrawerExit = false,
        furnitureUpgradeCommitted = false,
        preQqVisibleProbes = 0,
        triedPreQqPowerJump = false,
        powerJumpStage = 0,
        powerJumpTicks = 0,
    }

    -- Wave 56.132 Round 2 (Ops Wave 97 / mumu3:ISS-715f49a8 QA): Empirically proven 563-576px @720p (`durationMs=600`)
    -- closed-diamond vectors (`ne -> nw -> sw -> se`, zero net East-wall drift across visits) paired with
    -- `afterMs = delay + 1900` (~2550ms > `600ms` drag + `1000ms` `GMEngine.DEFAULT_SWIPE_RELEASE_DELAY_MS` + settle)
    -- so follow-up taps NEVER cancel the in-flight `GMAccessibilityService.swipePath` gesture on software-rendered 720p!
    local PRE_QQ_PANS = {
        { name = "ne", x1 = 980, y1 = 1040, x2 = 460, y2 = 2040 },
        { name = "nw", x1 = 440, y1 = 1040, x2 = 960, y2 = 2040 },
        { name = "sw", x1 = 360, y1 = 2040, x2 = 1080, y2 = 1140 },
        { name = "se", x1 = 960, y1 = 2040, x2 = 440, y2 = 1040 },
    }

    local function resetLocal()
        st.steps = 0
        st.openPhase = 0
        st.missTicks = 0
        st.exitTicks = 0
        st.exitLoops = 0
        st.furnitureDrawerTaps = 0
        st.recoveryTries = 0
        st.consecutiveModalNoAction = 0
        st.speedupOpened = false
        st.radialSpeedupTried = false
        st.justStartedPrereqBuild = false
        st.justStartedUpgrade = false
        st.justFinishedSpeedup = false
        st.jumpedViaQuickQueue = false
        st.jumpedBusyBuilder = false
        st.centeringFurnace = false
        st.furnaceCenterStage = 0
        st.furnaceCenterTicks = 0
        st.triedFurnaceFirst = false
        st.triedPreQqDirectTap = false
        st.preQqVisibleProbes = 0
        st.triedPreQqPowerJump = false
        st.powerJumpStage = 0
        st.powerJumpTicks = 0
        st.triedTempBadge = false
        st.awaitingTempBadge = false
        st.tempBadgeWait = 0
        st.postFurnaceTapWait = 0
        st.triedPreQqCenter = false
        st.preQqPanSpec = nil
        st.clearedExitRadial = false
        st.speedupsExhaustedExit = false
        st.furnaceUpgradeOpenCount = 0
        st.onFurnaceUpgradeSheet = false
        st.furnaceUpgradeSheetWait = 0
        st.headerUpgradeSettleTicks = 0
        st.quickQueueJumps = 0
        st.emptySpeedupCloses = 0
        st.qqConfirmedIdle = false
        st.tempJumpTried = false
        st.pendingTempBadgeTap = false
        st.prereqTrainingBusyExit = false
        st.furnaceIgniteTried = false
        st.qqTimeoutFallbackUsed = false
        st.qqEdgeFallbackTaps = 0
        st.fromPrereqGoto = false
        st.prereqCollectPending = false
        st.prereqCollectSettleTicks = 0
        st.prereqCollectFollowupUsed = false
        st.staleRadialDismissed = false
        st.reopenCount = 0
        st.tempBadgeWasWarm = false
        st.emptyFurnitureDrawerExit = false
        st.furnitureUpgradeCommitted = false
        st.startCityUpgrades = summary and (summary.cityUpgradesStarted or 0) or 0
    end

    local function finish(r, reason)
        resetLocal()
        tracker.resetStreak()
        tracker.noActionRounds = 0
        if type(onDone) == "function" then
            onDone(r, reason)
        end
        r.trace("furnace_climb_done", { reason = reason })
        if nextState then return nextState end
        r.succeed("furnace_climb_complete")
    end

    local function isInFurnitureDrawer(r)
        if anchors.furnace_drawer_energy_gauge and r.exists("furnace_drawer_energy_gauge", { quiet = true }) then
            return false
        end
        return (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
            or (anchors.building_tab_furniture_active_border and r.exists("building_tab_furniture_active_border", { quiet = true }))
            or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
    end

    local function hasFurnaceDrawerUpgrade(r)
        return (anchors.furnace_drawer_energy_gauge and r.exists("furnace_drawer_energy_gauge", { quiet = true }))
            or (anchors.btn_furnace_drawer_upgrade and r.exists("btn_furnace_drawer_upgrade", { quiet = true }))
            or (anchors.btn_furnace_drawer_upgrade_left and r.exists("btn_furnace_drawer_upgrade_left", { quiet = true }))
            or false
    end

    local function isRadialTrainingBlocked(r)
        local hasTopBackArrow = anchors.btn_top_left_back_arrow
            and r.exists("btn_top_left_back_arrow", { quiet = true })
        if hasTopBackArrow then
            return false, nil
        end
        -- Wave 56.100 P0 ZERO-DIAMOND PRECEDENCE: `立即完成 (💎)` / `加速` and `升级` are MUTUALLY EXCLUSIVE on
        -- building radials! ALWAYS check instant-diamond / instant-lightning / speedup FIRST so a false positive on
        -- `btn_building_radial_upgrade` can NEVER suppress `isRadialTrainingBlocked` and tap into the diamond button!
        if anchors.btn_building_radial_instant_diamond and r.exists("btn_building_radial_instant_diamond", { quiet = true }) then
            return true, "btn_building_radial_instant_diamond"
        end
        if anchors.btn_building_radial_instant_lightning and r.exists("btn_building_radial_instant_lightning", { quiet = true }) then
            return true, "btn_building_radial_instant_lightning"
        end
        if anchors.btn_building_radial_speedup and r.exists("btn_building_radial_speedup", { quiet = true }) then
            return true, "btn_building_radial_speedup"
        end
        return false, nil
    end

    -- Wave 56.97 (Ops Wave 62 / mumu1 ISS-ca275541 #139): Detect a stale/occluded blocked building radial
    -- (e.g. `11 射手营` training troops with `tutorial_hand_dl` occluding BOTH `btn_building_radial_speedup` and
    -- `btn_building_radial_train` while `btn_building_radial_instant_lightning` stays visible, OR policy-denied
    -- radial speedup) so `loop_furnace_open <-> loop_furnace_act` NEVER 0-action ping-pongs!
    local function isStaleBlockedRadial(r)
        local radBlocked, radAnchor = isRadialTrainingBlocked(r)
        if not radBlocked then
            return false, nil
        end
        local hasSpeedupBtn = anchors.btn_building_radial_speedup
            and r.exists("btn_building_radial_speedup", { quiet = true })
        local hasTrainBtn = anchors.btn_building_radial_train
            and r.exists("btn_building_radial_train", { quiet = true })
        if hasSpeedupBtn and (not hasTrainBtn) and (not tracker.speedupsExhausted)
            and select(1, isBuildSpeedupAllowed(r, "furnace_climb", false, "btn_building_radial_speedup")) then
            return false, nil
        end
        return true, radAnchor
    end

    local function hasFurnaceUi(r)
        local inFurnDrawer = isInFurnitureDrawer(r)
        local keys = {
            "modal_get_more_header",
            "modal_speedup_header",
            "furnace_drawer_energy_gauge",
            "btn_furnace_drawer_upgrade",
            "btn_furnace_drawer_upgrade_left",
            "btn_upgrade_bottom_right_blue",
            "btn_furnace_speedup_bottom_right",
            "btn_building_alliance_help_bubble_city",
            "btn_building_alliance_help_bubble",
            "btn_prereq_goto_blue",
            "btn_prereq_goto_blue_720p",
            "btn_prereq_goto_blue_left",
            "btn_instant_finish_diamond_bottom",
            "icon_upgrade_cancel_red",
        }
        for i = 1, #keys do
            local k = keys[i]
            local isDrawerUpg = (k == "furnace_drawer_energy_gauge" or k == "btn_furnace_drawer_upgrade" or k == "btn_furnace_drawer_upgrade_left")
            if (not inFurnDrawer or not isDrawerUpg)
                and anchors[k] and r.exists(k, { quiet = true }) then
                return true
            end
        end
        return false
    end

    local function findBuildTutorialHand(r)
        for _, handName in ipairs({ "tutorial_hand_dl", "tutorial_hand_dr", "tutorial_hand_down", "tutorial_hand_ul", "tutorial_hand_up", "tutorial_hand_ur" }) do
            if anchors[handName] then
                local px, py, m = r.find(handName, { quiet = true })
                if px and not (px > 1050 and py > 2150) and not (px > 1140 and py < 850) then
                    return handName, px, py, m
                end
            end
        end
        return nil
    end

    local function hasAnyBuildUi(r)
        if hasFurnaceUi(r) then return true end
        if findBuildTutorialHand(r) then return true end
        local hasTopBackArrow = anchors.btn_top_left_back_arrow
            and r.exists("btn_top_left_back_arrow", { quiet = true })
        local isBarracksTraining = not hasTopBackArrow and not nav.isOnCityOrWorldHud(r, anchors)
            and anchors.btn_building_radial_train
            and r.exists("btn_building_radial_train", { quiet = true })
        local keys = {
            "btn_modal_upgrade_blue",
            "btn_build_bottom",
            "btn_upgrade_bottom_blue",
            "btn_build_bottom_v2",
            "btn_upgrade_bottom",
        }
        if isInFurnitureDrawer(r) then
            keys[#keys + 1] = "btn_building_header_upgrade_universal"
            keys[#keys + 1] = "btn_building_header_upgrade"
            if not (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
                and not (anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }))
                and not (anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }))
                and not (anchors.modal_cash_shop_header and r.exists("modal_cash_shop_header", { quiet = true }))
                and not (anchors.modal_hire_builder_queue and r.exists("modal_hire_builder_queue", { quiet = true })) then
                keys[#keys + 1] = "btn_furniture_cta_blue_universal"
            end
        end
        if not hasTopBackArrow then
            keys[#keys + 1] = "btn_building_radial_upgrade"
            if not isBarracksTraining then
                keys[#keys + 1] = "btn_building_radial_speedup"
            end
        end
        for i = 1, #keys do
            local k = keys[i]
            if anchors[k] and r.exists(k, { quiet = true }) then
                return true
            end
        end
        return false
    end

    local function tryTapGuideHandOrRadialUpgrade(r, traceReason)
        -- Wave 56.100 P0 ZERO-DIAMOND PRECEDENCE: Check `isRadialTrainingBlocked` BEFORE BOTH `btn_building_radial_upgrade`
        -- AND `tutorial_hand_*` so a busy training/upgrading radial NEVER taps `btn_building_radial_upgrade` or `加速`!
        if select(1, isRadialTrainingBlocked(r)) then
            return false
        end
        local hasTopBackArrow = anchors.btn_top_left_back_arrow
            and r.exists("btn_top_left_back_arrow", { quiet = true })
        if not hasTopBackArrow and anchors.btn_building_radial_upgrade then
            local px, py, m = r.find("btn_building_radial_upgrade", { quiet = true })
            if px and not (tracker.isSameSpot("btn_building_radial_upgrade", px, py) and tracker.streak >= 2) then
                st.missTicks = 0
                st.jumpedViaQuickQueue = false
                st.jumpSettleTicks = 0
                st.fromPrereqGoto = false
                st.prereqCollectPending = false
                st.prereqCollectSettleTicks = 0
                tracker.tapMatch(r, anchors, "btn_building_radial_upgrade", px, py, m, delay + 550)
                r.trace(traceReason or "furnace_climb_radial_upgrade", { anchor = "btn_building_radial_upgrade" })
                return true
            end
        end
        for _, handName in ipairs({ "tutorial_hand_dl", "tutorial_hand_dr", "tutorial_hand_down", "tutorial_hand_ul", "tutorial_hand_up", "tutorial_hand_ur" }) do
            if anchors[handName] then
                local px, py, m = r.find(handName, { quiet = true })
                -- Ignore tutorial hands pointing at bottom-right HUD rail (`颁布领主指令`) or top-right cash rail
                -- so furnace/building upgrades are never hijacked out of City construction or toward paid icons!
                local isBlockedHudHand = px and py and ((px > 1050 and py > 2150) or (px > 1140 and py < 850))
                if px and not isBlockedHudHand and not (tracker.isSameSpot(handName, px, py) and tracker.streak >= 3) then
                    st.missTicks = 0
                    st.jumpedViaQuickQueue = false
                    st.jumpSettleTicks = 0
                    tracker.cameraCenteredOnFurnace = false
                    tracker.cameraCenteredOnBuilding = false
                    tracker.tapMatch(r, anchors, handName, px, py, m, delay + 500)
                    r.trace(traceReason or "furnace_climb_tutorial_hand", { anchor = handName })
                    return true
                end
            end
        end
        return false
    end

    rt.state(sOpen, function(r)
        st.steps = st.steps + 1
        if st.steps > maxSteps then
            if type(onBusy) == "function" then
                onBusy()
            end
            return finish(r, "budget_reached")
        end

        local inPowerModalStage = st.powerJumpStage == 1 or st.powerJumpStage == 2
        local readyForFurnaceUi = (not inPowerModalStage) and ((not st.centeringFurnace) or (st.furnaceCenterStage >= 2))
        local hasSimpleFurnaceDrawer = (not inPowerModalStage) and (not isInFurnitureDrawer(r)) and hasFurnaceDrawerUpgrade(r)
        if (readyForFurnaceUi and hasFurnaceUi(r)) or hasSimpleFurnaceDrawer then
            if hasSimpleFurnaceDrawer then
                tracker.cameraCenteredOnFurnace = true
            end
            st.centeringFurnace = false
            st.furnaceCenterStage = 0
            st.furnaceCenterTicks = 0
            st.powerJumpStage = 0
            st.powerJumpTicks = 0
            st.postFurnaceTapWait = 0
            st.pendingTempBadgeTap = false
            st.awaitingTempBadge = false
            st.tempBadgeWait = 0
            st.openPhase = 0
            st.missTicks = 0
            return sAct
        end

        local staleRadBlocked, staleRadAnchor = isStaleBlockedRadial(r)
        if staleRadBlocked and not inPowerModalStage and not st.centeringFurnace and not st.pendingTempBadgeTap and not st.awaitingTempBadge
            and not hasFurnaceUi(r) then
            if not st.staleRadialDismissed then
                st.staleRadialDismissed = true
                st.openPhase = 0
                st.missTicks = 0
                r.resetStagnation()
                r.trace("furnace_climb_dismiss_stale_radial", {
                    source = "loop_furnace_open",
                    anchor = staleRadAnchor,
                })
                r.tap(200, 1400, { attach = "center", label = "furnace_dismiss_stale_radial", afterMs = delay + 450 })
                return
            end
        elseif (not inPowerModalStage) and (not st.centeringFurnace or (st.preQqPanSpec and st.furnaceCenterStage >= 4))
            and not st.pendingTempBadgeTap and not st.awaitingTempBadge and hasAnyBuildUi(r) then
            st.centeringFurnace = false
            st.furnaceCenterStage = 0
            st.furnaceCenterTicks = 0
            st.preQqPanSpec = nil
            st.powerJumpStage = 0
            st.powerJumpTicks = 0
            st.postFurnaceTapWait = 0
            st.awaitingTempBadge = false
            st.tempBadgeWait = 0
            st.openPhase = 0
            st.missTicks = 0
            return sAct
        end

        -- Wave 56.18 (ISS-d1c7fb21) + Wave 56.132 Round 6 (`mumu3_20261214_192654_8bff` r30->r35):
        -- Software-rendered 720p (`mumu3`) takes ~3.5-4.5s for Unity camera-zoom + building drawer slide-in.
        -- Because `hasFurnaceUi` / `hasAnyBuildUi` above short-circuits on Tick 0 on fast devices (0ms penalty!),
        -- `r.sleep(1550)` x 2 ticks (+ `afterMs = delay + 1150`) gives ~5.4s real-time grace in ONLY 2 rounds!
        if st.postFurnaceTapWait > 0 then
            st.postFurnaceTapWait = st.postFurnaceTapWait - 1
            r.heartbeat("furnace_drawer_settle")
            r.sleep(1550)
            return
        end

        -- Wave 56.89 + Wave 56.126 (Ops Wave 91 / mumu3 f221 R27): Deterministically tap matched `hud_temp_badge` /
        -- `hud_temp_badge_frost` / `hud_temp_badge_blizzard` directly (hitting `(358,89)` dead-center on 720p instead of
        -- hardcoded 20:9 `(362,139)`!), falling back to aspect-aware `top` Y (`280` @20:9 vs `184` @16:9/720p) only if hidden.
        local function tapTempBadgeJump(sourceName)
            r.resetStagnation()
            for _, badgeAnchor in ipairs({ "hud_temp_badge", "hud_temp_badge_frost", "hud_temp_badge_blizzard" }) do
                if anchors[badgeAnchor] then
                    local bx, by, bm = r.find(badgeAnchor, { quiet = true })
                    if bx then
                        r.trace("furnace_climb_tap_temp_badge", {
                            source = sourceName,
                            anchor = badgeAnchor,
                            qqConfirmedIdle = st.qqConfirmedIdle == true,
                        })
                        tracker.tapMatch(r, anchors, badgeAnchor, bx, by, bm, delay + 700)
                        return
                    end
                end
            end
            local fallbackY = nav.isTall20x9Screen() and 280 or 184
            r.trace("furnace_climb_tap_temp_badge", {
                source = sourceName,
                fallbackY = fallbackY,
                qqConfirmedIdle = st.qqConfirmedIdle == true,
            })
            r.tap(720, fallbackY, { attach = "top", label = "furnace_temp_badge_jump", afterMs = delay + 700 })
        end

        if st.pendingTempBadgeTap then
            st.pendingTempBadgeTap = false
            st.tempJumpTried = true
            st.triedTempBadge = true
            st.awaitingTempBadge = true
            st.tempBadgeWait = 0
            st.openPhase = 0
            tapTempBadgeJump("guarded_temp_jump")
            return
        end

        -- Wave 56.18 (ISS-d1c7fb21) + Wave 56.89 (Ops Wave 54): Handle `温度说明` modal (`modal_temp_info_jump_furnace` /
        -- `btn_temp_info_goto_furnace` `>>`) BEFORE `centeringFurnace`/`isInCity`!
        -- Wave 56.132 Round 3 (Ops Wave 97 / mumu3:ISS-715f49a8): Deterministic zero-spend Pre-QQ teleport via
        -- `Power Badge -> Bonus Overview ([≡ Power]) -> Power (Row 1 Building Power -> [Enhance])`. Works from ANY
        -- lost camera corner (deep SE ocean fog, NE rock cliff, SW/NW cliff) across all locales & resolutions!
        if (st.powerJumpStage or 0) > 0 then
            -- Wave 56.132 Round 5 (Bug A, mumu3_20261214_191102_078e r24-25): A slow-720p building drawer opened by
            -- `tap_preqq_village_ul` (e.g. Clinic Lv.1) can finish sliding in DURING `powerJumpStage 1/2`! Always hand
            -- off directly to `sAct` BEFORE ever timing out into `nav.tryBackOrClose` (zero false hits on Power modals!).
            if hasFurnaceUi(r) or hasAnyBuildUi(r) then
                st.powerJumpStage = 0
                st.powerJumpTicks = 0
                st.triedPreQqPowerJump = true
                st.postFurnaceTapWait = 0
                st.openPhase = 0
                st.missTicks = 0
                r.trace("furnace_climb_power_jump_caught_building_drawer", {})
                return sAct
            end
            st.powerJumpTicks = (st.powerJumpTicks or 0) + 1
            if st.powerJumpStage == 1 then
                if anchors.modal_bonus_overview_power_btn
                    and r.tapAnchor("modal_bonus_overview_power_btn", { quiet = true, afterMs = delay + 1250 }) then
                    st.powerJumpStage = 2
                    st.powerJumpTicks = 0
                    r.resetStagnation()
                    r.trace("furnace_climb_power_overview_open", {})
                    return
                end
                if anchors.modal_power_breakdown_marker
                    and r.exists("modal_power_breakdown_marker", { quiet = true }) then
                    st.powerJumpStage = 2
                    st.powerJumpTicks = 0
                elseif st.powerJumpTicks <= 3 then
                    r.heartbeat("power_jump_modal_settle")
                    r.sleep(1100)
                    return
                else
                    st.powerJumpStage = 0
                    st.powerJumpTicks = 0
                    st.triedPreQqPowerJump = true
                    if hasFurnaceUi(r) or hasAnyBuildUi(r) then
                        st.openPhase = 0
                        return sAct
                    end
                    if not nav.isInCity(r, anchors) and nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                        return
                    end
                end
            end
            if st.powerJumpStage == 2 then
                if anchors.modal_power_breakdown_marker
                    and r.tapAnchor("modal_power_breakdown_marker", { quiet = true, afterMs = delay + 1900 }) then
                    st.powerJumpStage = 3
                    st.powerJumpTicks = 0
                    r.resetStagnation()
                    r.trace("furnace_climb_power_building_enhance", {})
                    return
                end
                if st.powerJumpTicks <= 3 then
                    r.heartbeat("power_breakdown_settle")
                    r.sleep(1100)
                    return
                else
                    st.powerJumpStage = 0
                    st.powerJumpTicks = 0
                    st.triedPreQqPowerJump = true
                    if hasFurnaceUi(r) or hasAnyBuildUi(r) then
                        st.openPhase = 0
                        return sAct
                    end
                    if not nav.isInCity(r, anchors) and nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                        return
                    end
                end
            end
            if st.powerJumpStage == 3 then
                if tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_power_enhance_hand") then
                    st.powerJumpStage = 0
                    st.powerJumpTicks = 0
                    st.triedPreQqPowerJump = true
                    st.openPhase = 0
                    return sAct
                end
                if st.powerJumpTicks <= 4 then
                    r.heartbeat("power_enhance_teleport_settle")
                    r.sleep(950)
                    return
                else
                    -- Camera teleported to an upgradeable building without auto-opening its drawer -> probe center once!
                    st.powerJumpStage = 0
                    st.powerJumpTicks = 0
                    st.triedPreQqPowerJump = true
                    if nav.isInCity(r, anchors) then
                        st.postFurnaceTapWait = 2
                        r.trace("furnace_climb_power_enhance_center_tap", {})
                        r.tap(720, 1400, { attach = "center", label = "tap_power_teleported_building", afterMs = delay + 1150 })
                        return
                    end
                end
            end
        end

        if st.awaitingTempBadge then
            if nav.tryTapSubscreenTutorialHand(r, tracker, anchors) then
                st.awaitingTempBadge = false
                st.tempBadgeWait = 0
                tracker.cameraCenteredOnFurnace = true
                r.trace("furnace_climb_temp_badge_tutorial_jump", {})
                return
            end
            local tempJumpAnchor = (anchors.modal_temp_info_jump_furnace
                    and r.exists("modal_temp_info_jump_furnace", { quiet = true }) and "modal_temp_info_jump_furnace")
                or (anchors.btn_temp_info_goto_furnace
                    and r.exists("btn_temp_info_goto_furnace", { quiet = true }) and "btn_temp_info_goto_furnace")
                or nil
            if tempJumpAnchor
                and not (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
                and r.tapAnchor(tempJumpAnchor, { quiet = true, afterMs = delay + 750 }) then
                st.awaitingTempBadge = false
                st.tempBadgeWait = 0
                st.tempBadgeWasWarm = false
                nav.persistDelete(r, "temp_badge_no_jump_until_ts")
                tracker.cameraCenteredOnFurnace = true
                tracker.cameraCenteredOnBuilding = false
                st.openPhase = 0
                r.resetStagnation()
                r.trace("furnace_climb_temp_info_goto_furnace", { anchor = tempJumpAnchor })
                return
            end
            -- Wave 56.132 (Ops Wave 97 / mumu3:ISS-715f49a8): Software-rendered 720p `mumu3` takes ~1.5-2.5s
            -- to render the 3D Furnace preview inside `Temperature` modal. Wait up to 3 settle ticks (~2.0-2.5s)
            -- so `awaitingTempBadge` never gives up prematurely and fires `tap_great_furnace_preqq_direct` under the opening modal!
            if nav.isInCity(r, anchors) and st.tempBadgeWait < 3 then
                st.tempBadgeWait = st.tempBadgeWait + 1
                r.heartbeat("temp_badge_modal_settle")
                r.sleep(650)
                return
            end
            st.awaitingTempBadge = false
            st.tempBadgeWait = 0
            if not nav.isInCity(r, anchors) then
                local isTempModal = anchors.modal_temp_info_marker
                    and r.exists("modal_temp_info_marker", { quiet = true }) or false
                if isTempModal or st.tempBadgeWasWarm then
                    -- Warm Furnace `Temperature` modal omits the cold-warning `>>` jump button -> cache 600s skip
                    -- for warm `hud_temp_badge` (always bypassed immediately if frost/blizzard badge appears!).
                    nav.persistSet(r, "temp_badge_no_jump_until_ts", os.time() + 600)
                end
                st.tempBadgeWasWarm = false
                st.openPhase = 0
                r.trace("furnace_climb_temp_badge_dismiss_modal", { warmModal = isTempModal })
                if not nav.tryBackOrClose(r, tracker, { anchors = anchors, isTempInfoModal = true }) then
                    if anchors.modal_get_more_close_x then
                        r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delay + 350 })
                    end
                end
                return
            end
            st.tempBadgeWasWarm = false
        end

        -- Furnace-First deterministic camera locator (Wave 35 live-verified geometry):
        -- Note: live phone verification proved both `野外->城镇` preserves prior City pan and `hud_temp_badge` opens `温度说明`.
        -- Probe current center first, then deterministic SSE pan from northern cliff (`英雄大厅`/`射手营` -> Great Furnace),
        -- then SW correction (`竞技场` -> Great Furnace), before cleanly falling back to Quick-Queue Builder 1!
        -- Immune to floating FREE Hero Recruit silver-key bubble: consumes ONE strictly FREE green recruit or backs out.
        if st.centeringFurnace then
            if nav.isQuickQueueOpen(r, anchors) then
                nav.closeQuickQueue(r, anchors, delay + 350)
                return
            end
            if anchors.btn_recruit_free_green and r.exists("btn_recruit_free_green", { quiet = true }) then
                st.furnaceCenterTicks = 0
                r.tapAnchor("btn_recruit_free_green", { quiet = true, afterMs = delay + 1200 })
                r.trace("furnace_climb_clear_free_hero_bubble", {})
                st.furnaceCenterStage = 2
                return
            end
            if (anchors.hero_recruit_screen_marker and r.exists("hero_recruit_screen_marker", { quiet = true }))
                or (anchors.hero_recruit_preview_icon and r.exists("hero_recruit_preview_icon", { quiet = true })) then
                st.furnaceCenterTicks = 0
                if anchors.btn_top_left_back_arrow
                    and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 600 }) then
                    r.trace("furnace_climb_exit_hero_recruit", {})
                    if st.furnaceCenterStage < 3 then
                        st.furnaceCenterStage = 3
                    end
                    return
                end
            end
            if not nav.isInCity(r, anchors) and nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                st.furnaceCenterTicks = 0
                return
            end
            if st.furnaceCenterStage == 1 then
                -- Stage 1: Pan camera SSE (from northern cliff `英雄大厅`/`射手营` toward Great Furnace)
                -- Wave 56.70 (`ISS-45805357`): Strictly finite 1-shot pan stage (`1->2`) resets stagnation so City HUD
                -- staying visible across multi-stage centering + fallback NEVER trips false `ineffective_tap streak=5`!
                if nav.isInCity(r, anchors) then
                    st.furnaceCenterStage = 2
                    st.furnaceCenterTicks = 0
                    r.resetStagnation()
                    r.trace("furnace_climb_pan_se", { attempt = 1 })
                    r.swipe(860, 2050, 560, 1100, 450, { attach = "center", label = "pan_se_to_furnace", afterMs = delay + 1450 })
                    return
                end
            elseif st.furnaceCenterStage == 2 then
                if nav.isInCity(r, anchors) then
                    if tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_open_direct_guide") then
                        st.centeringFurnace = false
                        st.furnaceCenterStage = 0
                        st.furnaceCenterTicks = 0
                        st.openPhase = 0
                        return sAct
                    end
                    st.furnaceCenterStage = 3
                    st.furnaceCenterTicks = 0
                    st.postFurnaceTapWait = 1
                    r.trace("furnace_climb_tap_furnace_direct", { attempt = 1 })
                    r.tap(720, 1500, { attach = "center", label = "tap_great_furnace_hearth", afterMs = delay + 750 })
                    return
                end
            elseif st.furnaceCenterStage == 3 then
                if nav.isInCity(r, anchors) then
                    -- Stage 3: Wave 56.6 (ISS-0229e229) + Wave 56.70 (ISS-45805357) — In Pre-QQ mode, pan along cycling
                    -- recovery vector; in QQ mode keep proven SW correction. Reset stagnation on finite `3->4` pan transition!
                    st.furnaceCenterStage = 4
                    st.furnaceCenterTicks = 0
                    r.resetStagnation()
                    local pan = st.preQqPanSpec
                    if pan then
                        r.trace("furnace_climb_pan_" .. pan.name, { attempt = 1, preQq = true })
                        r.swipe(pan.x1, pan.y1, pan.x2, pan.y2, 600, { attach = "center", label = "pan_" .. pan.name .. "_to_furnace", afterMs = delay + 1900 })
                    else
                        r.trace("furnace_climb_pan_sw", { attempt = 2 })
                        r.swipe(460, 2050, 960, 1280, 450, { attach = "center", label = "pan_sw_to_furnace", afterMs = delay + 1450 })
                    end
                    return
                end
            elseif st.furnaceCenterStage == 4 then
                if nav.isInCity(r, anchors) then
                    if tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_open_direct_guide") then
                        st.centeringFurnace = false
                        st.furnaceCenterStage = 0
                        st.furnaceCenterTicks = 0
                        st.preQqPanSpec = nil
                        st.openPhase = 0
                        return sAct
                    end
                    -- Wave 56.132 Round 3/6: Anti-perimeter-orbit! Cap fallback pan at 1 swipe + 1 centered probe tap
                    -- with generous ~5.4s (`2 x 1550ms + delay+1150`) `postFurnaceTapWait` in Pre-QQ mode so slow-720p
                    -- building drawers (`mumu3_20261214_192654_8bff` r30->r35) finish sliding in BEFORE yielding!
                    st.furnaceCenterStage = 7
                    st.furnaceCenterTicks = 0
                    st.postFurnaceTapWait = st.preQqPanSpec and 2 or 1
                    r.trace("furnace_climb_tap_furnace_direct", { attempt = 2, preQq = st.preQqPanSpec ~= nil or nil })
                    r.tap(720, 1520, { attach = "center", label = "tap_great_furnace_sw_retry", afterMs = delay + (st.preQqPanSpec and 1150 or 750) })
                    return
                end
            elseif st.furnaceCenterStage == 7 and st.preQqPanSpec then
                -- Wave 56.41 (ISS-5f5bbe6a) + Wave 56.132: Strictly cap Pre-QQ recenter swipes at <= 2 and yield cleanly
                -- (`furnace_not_centered_yield`) ONLY after probing post-swipe-2 screen!
                if nav.isInCity(r, anchors) and tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_open_direct_guide") then
                    st.centeringFurnace = false
                    st.furnaceCenterStage = 0
                    st.furnaceCenterTicks = 0
                    st.preQqPanSpec = nil
                    st.openPhase = 0
                    return sAct
                end
                st.centeringFurnace = false
                st.furnaceCenterStage = 0
                st.furnaceCenterTicks = 0
                st.preQqPanSpec = nil
                tracker.cameraCenteredOnFurnace = false
                tracker.cameraCenteredOnBuilding = false
                r.resetStagnation()
                -- Wave 56.130 (Ops Wave 95 / ISS-51b59cbf): Do NOT call 0-arg `onBusy()` on centering miss
                -- (Builder 1 was never observed busy; `onDone` already applies bounded `furnace_empty_visit_backoff`).
                return finish(r, "furnace_not_centered_yield")
            else
                -- Could not open Great Furnace drawer directly -> clear accidental radial & fall back cleanly to Quick-Queue.
                -- Wave 56.70 (`ISS-45805357`): Reset stagnation on finite `centeringFurnace -> false` fallback so
                -- `clear_non_furnace_radial` + subsequent `furnace_climb_open_quick_queue` never carry stale pan streak=4->5!
                st.centeringFurnace = false
                st.furnaceCenterStage = 0
                st.furnaceCenterTicks = 0
                st.preQqPanSpec = nil
                tracker.cameraCenteredOnFurnace = false
                r.resetStagnation()
                r.trace("furnace_climb_direct_fallback", {})
                if st.qqConfirmedIdle and not st.tempJumpTried then
                    if nav.isInCity(r, anchors) and (hasAnyBuildUi(r) or not nav.hasQuickQueueTab(r, anchors)) then
                        st.pendingTempBadgeTap = true
                        r.tap(200, 1400, { attach = "center", label = "clear_non_furnace_radial", afterMs = delay + 350 })
                    else
                        st.tempJumpTried = true
                        st.triedTempBadge = true
                        st.awaitingTempBadge = true
                        st.tempBadgeWait = 0
                        st.openPhase = 0
                        tapTempBadgeJump("direct_fallback_temp_jump")
                    end
                    return
                end
                if nav.isInCity(r, anchors) and (hasAnyBuildUi(r) or not nav.hasQuickQueueTab(r, anchors)) then
                    r.tap(200, 1400, { attach = "center", label = "clear_non_furnace_radial", afterMs = delay + 350 })
                end
                return
            end

            if not nav.isInCity(r, anchors) and nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                st.furnaceCenterTicks = 0
                return
            end

            st.furnaceCenterTicks = st.furnaceCenterTicks + 1
            if st.furnaceCenterTicks >= 4 then
                st.centeringFurnace = false
                st.furnaceCenterStage = 0
                st.furnaceCenterTicks = 0
                tracker.cameraCenteredOnFurnace = false
                r.resetStagnation()
                r.trace("furnace_climb_recenter_timeout_fallback", {})
            else
                r.sleep(400)
            end
            return
        end

        -- Left Quick-Queue Drawer open: switch to `城镇` tab, jump deterministically via Builder 1 (`队列1`)!
        -- NEVER tap `队列2 购买队列` (paid/diamond queue!).
        if nav.isQuickQueueOpen(r, anchors) then
            local cityTabActive = nav.isQuickQueueCityTabActive(r, anchors)
            local dailyActive = nav.isQuickQueueDailyTabActive(r, anchors)
            local cityInactive = anchors.quick_queue_tab_city_inactive
                and r.exists("quick_queue_tab_city_inactive", { quiet = true })
            local extremeFrostCityFallback = (not cityTabActive)
                and (not dailyActive)
                and (not cityInactive)
                and (st.openPhase >= 2)
                and (anchors.quick_queue_drawer_marker and r.exists("quick_queue_drawer_marker", { quiet = true }))
            if not cityTabActive and not extremeFrostCityFallback then
                st.openPhase = st.openPhase + 1
                if st.openPhase <= 2 then
                    local _, via = nav.trySwitchQuickQueueToCityTab(r, anchors, delay + 450)
                    r.trace("furnace_climb_qq_switch_city", { attempt = st.openPhase, via = via })
                    return
                end
                if st.openPhase >= 4 then
                    nav.closeQuickQueue(r, anchors, delay + 300)
                    return finish(r, "quick_queue_tab_timeout")
                end
                return
            end
            if cityTabActive or extremeFrostCityFallback then
                local b1State, b1Anchor = sharedQueue.classifyBuilder1State(r, anchors)
                local b1IdleKey = (b1State == "idle") and b1Anchor or nil
                if b1IdleKey then
                    st.qqConfirmedIdle = true
                    nav.persistDelete(r, "construction_busy_streak")
                    -- FURNACE-FIRST GUARANTEE: When Builder 1 is IDLE, ALWAYS route directly to Great Furnace
                    -- (deterministic `野外 -> 城镇` recenter landing Great Furnace dead-center `(720,1480)`)
                    -- BEFORE ever falling back to the game's generic idle-builder suggestion!
                    if not st.triedFurnaceFirst then
                        st.triedFurnaceFirst = true
                        st.centeringFurnace = true
                        st.furnaceCenterTicks = 0
                        st.openPhase = 0
                        st.missTicks = 0
                        if tracker.cameraCenteredOnFurnace then
                            st.furnaceCenterStage = 2
                        else
                            st.furnaceCenterStage = 1
                        end
                        nav.closeQuickQueue(r, anchors, delay + 350)
                        r.trace("furnace_climb_qq_idle_route_furnace", {
                            cached = tracker.cameraCenteredOnFurnace == true,
                        })
                        return
                    end
                    -- Wave 56.47 (ISS-7352564c / ISS-b35a1e14): If we already closed a speedup modal without starting
                    -- an upgrade OR already jumped via `quick_queue_builder1_idle_go` >= 2 times with 0 upgrades in
                    -- this visit (e.g., idle builder suggesting a barracks currently training troops!), yield cleanly
                    -- instead of period-4 bouncing back into the same empty/training speedup modal!
                    local upgradesDelta = (summary and (summary.cityUpgradesStarted or 0) or 0) - (st.startCityUpgrades or 0)
                    if upgradesDelta <= 0 and ((st.emptySpeedupCloses or 0) >= 1 or (st.quickQueueJumps or 0) >= 2) then
                        nav.closeQuickQueue(r, anchors, delay + 300)
                        r.trace("furnace_climb_speedup_empty_yield", {
                            reason = "qq_idle_jump_cap",
                            jumps = st.quickQueueJumps or 0,
                            closes = st.emptySpeedupCloses or 0,
                            qqConfirmedIdle = true,
                        })
                        return finish(r, "prereq_training_busy")
                    end
                    if r.tapAnchor(b1IdleKey, { quiet = true, afterMs = delay + 1000 }) then
                        st.openPhase = 0
                        st.missTicks = 0
                        st.jumpedViaQuickQueue = true
                        st.jumpSettleTicks = 0
                        st.jumpedBusyBuilder = false
                        st.quickQueueJumps = (st.quickQueueJumps or 0) + 1
                        tracker.cameraCenteredOnFurnace = false
                        tracker.cameraCenteredOnBuilding = true
                        r.trace("furnace_climb_qq_builder1_idle", { anchor = b1IdleKey, jumps = st.quickQueueJumps })
                        return sAct
                    end
                end
                st.qqConfirmedIdle = false
                -- Builder 1 has NO red dot -> actively constructing! Jump once ONLY if build speedups are policy-allowed & unexhausted.
                if not tracker.speedupsExhausted and not st.jumpedBusyBuilder then
                    local buildSpOk, buildSpReason = isBuildSpeedupAllowed(r, "furnace_climb", true, "quick_queue_builder1_busy_go")
                    if buildSpOk then
                        st.openPhase = 0
                        st.missTicks = 0
                        st.jumpedBusyBuilder = true
                        st.jumpedViaQuickQueue = true
                        tracker.cameraCenteredOnFurnace = false
                        tracker.cameraCenteredOnBuilding = true
                        r.trace("furnace_climb_qq_builder1_speedup_check", {})
                        if not (anchors.quick_queue_builder1_busy_go
                            and r.tapAnchor("quick_queue_builder1_busy_go", { quiet = true, afterMs = delay + 750 })) then
                            r.tap(810, 1138, { attach = "left", label = "qq_builder1_busy_jump", afterMs = delay + 750 })
                        end
                        return sAct
                    else
                        tracker.speedupsExhausted = true
                        r.trace("furnace_climb_speedup_policy_skipped", {
                            source = "quick_queue_builder1_busy",
                            reason = buildSpReason or "policy_denied",
                        })
                    end
                end
                tracker.furnaceBusyWaitingSpeedup = true
                if type(onBusy) == "function" then
                    onBusy(r, "quick_queue_builder1_busy")
                end
                local handoff = type(opts.onQuickQueueBusyHandoff) == "function"
                    and opts.onQuickQueueBusyHandoff(r, "furnace", "quick_queue_builder1_busy") or nil
                if handoff then
                    resetLocal()
                    tracker.resetStreak()
                    r.trace("furnace_climb_done", { reason = "qq_handoff:" .. tostring(handoff) })
                    return handoff
                end
                nav.closeQuickQueue(r, anchors, delay + 300)
                return finish(r, "quick_queue_builder1_busy")
            end
        end

        if not nav.isInCity(r, anchors) then
            -- Wave 56.132 (Ops Wave 97 / mumu3:ISS-715f49a8): Defense-in-depth for ultra-slow 720p `Temperature`
            -- modal rendering AFTER `awaitingTempBadge` timed out: jump via `>>` if cold, or cleanly dismiss warm
            -- `modal_temp_info_marker` (caching 600s warm skip) WITHOUT misclassifying as `close_wilderness_explore_modal`!
            local lateTempJump = (anchors.modal_temp_info_jump_furnace
                    and r.exists("modal_temp_info_jump_furnace", { quiet = true }) and "modal_temp_info_jump_furnace")
                or (anchors.btn_temp_info_goto_furnace
                    and r.exists("btn_temp_info_goto_furnace", { quiet = true }) and "btn_temp_info_goto_furnace")
                or nil
            if lateTempJump
                and not (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
                and r.tapAnchor(lateTempJump, { quiet = true, afterMs = delay + 750 }) then
                nav.persistDelete(r, "temp_badge_no_jump_until_ts")
                tracker.cameraCenteredOnFurnace = true
                tracker.cameraCenteredOnBuilding = false
                st.openPhase = 0
                r.resetStagnation()
                r.trace("furnace_climb_temp_info_goto_furnace", { anchor = lateTempJump, late = true })
                return
            end
            if anchors.modal_temp_info_marker and r.exists("modal_temp_info_marker", { quiet = true }) then
                nav.persistSet(r, "temp_badge_no_jump_until_ts", os.time() + 600)
                st.openPhase = 0
                r.trace("furnace_climb_temp_badge_dismiss_modal", { warmModal = true, late = true })
                nav.tryBackOrClose(r, tracker, { anchors = anchors, isTempInfoModal = true })
                return
            end
            local openedWrongScreen = st.openPhase >= 1
            if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                if openedWrongScreen then
                    tracker.cameraCenteredOnFurnace = false
                    tracker.cameraCenteredOnBuilding = false
                    -- Wave 56.130 (Ops Wave 95 / mumu3_20261214_150212_b75f R10-R17): If a `qq_edge_fallback_tap`
                    -- accidentally opened a building drawer (instead of Quick-Queue), mark edge taps exhausted so
                    -- resetting `st.openPhase` NEVER replays phases 1..3 onto the exact same building!
                    if (st.qqEdgeFallbackTaps or 0) >= 1 then
                        st.qqEdgeFallbackTaps = 3
                    end
                    -- Wave 56.7: If a stale center tap opened a non-build screen (e.g. Lighthouse Intel on mumu1 where
                    -- Great Furnace sits just NE of Lighthouse!), dismiss it and stay in `sOpen` to run our cycling
                    -- Pre-QQ NE recovery pan ONCE instead of immediately yielding `non_build_screen_yield`!
                    if not st.triedPreQqCenter and not nav.hasQuickQueueTab(r, anchors) then
                        st.openPhase = 0
                        r.trace("furnace_climb_wrong_screen_recenter", {
                            closeReason = tracker.lastBackOrCloseReason or "unknown",
                        })
                        return
                    end
                    return finish(r, "non_build_screen_yield")
                end
                return
            end
            st.openPhase = st.openPhase + 1
            if st.openPhase >= 4 then
                return finish(r, "cannot_orient_city")
            end
            return
        end

        -- Clean City HUD: deterministically open Left Quick-Queue Drawer FIRST (immune to camera drift onto Academy/other buildings!).
        st.openPhase = st.openPhase + 1
        if st.openPhase <= 2 and nav.openQuickQueue(r, anchors, delay + 550) then
            r.trace("furnace_climb_open_quick_queue", { phase = st.openPhase })
            return
        end
        -- Wave 56.76 (Ops Wave 41) + Wave 56.82 (Ops Wave 47 / phone_face) + Wave 56.130 (Ops Wave 95 / ISS-51b59cbf):
        -- On accounts where Quick-Queue is ALREADY unlocked (`st.triedFurnaceFirst` OR persisted `qq_unlocked=1` with
        -- no Pre-QQ bottom-nav padlock), use cross-resolution `nav.tapQuickQueueEdgeFallback` capped monotonically at
        -- <= 3 taps per visit via `st.qqEdgeFallbackTaps` (never replayed after wrong-screen recenter!).
        local qqKnownUnlocked = st.triedFurnaceFirst or nav.isQuickQueueKnownUnlocked(r, tracker, anchors)
        if qqKnownUnlocked then
            if (not st.qqTimeoutFallbackUsed) and (st.qqEdgeFallbackTaps or 0) < 3 then
                local nextAttempt = (st.qqEdgeFallbackTaps or 0) + 1
                st.qqEdgeFallbackTaps = nextAttempt
                if nextAttempt == 2 and hasAnyBuildUi(r) then
                    r.tap(640, 520, { attach = "top", label = "furnace_qq_clear_radial", afterMs = delay + 450 })
                    return
                end
                r.trace("furnace_climb_qq_direct_fallback_tap", {
                    phase = nextAttempt,
                    persistedUnlock = not st.triedFurnaceFirst,
                })
                nav.tapQuickQueueEdgeFallback(r, delay + 750, {
                    attempt = nextAttempt,
                    label = "qq_edge_fallback_tap",
                })
                return
            elseif not st.tempJumpTried then
                -- Wave 56.91 (Ops Wave 56 / phone_20261209_011650_bd57): When left-edge QQ fallback fails under
                -- `-70°C` frost or lingering radial, fall back cleanly ONCE (`not st.tempJumpTried`) to
                -- `guarded_temp_jump` (top-center temp badge -> `modal_temp_info_jump_furnace` -> Great Furnace drawer)
                -- instead of immediately yielding empty `quick_queue_tab_timeout`!
                st.tempJumpTried = true
                st.qqTimeoutFallbackUsed = true
                st.triedTempBadge = true
                st.awaitingTempBadge = true
                st.tempBadgeWait = 0
                st.openPhase = 0
                tapTempBadgeJump("qq_timeout_guarded_temp_jump")
                return
            else
                -- Wave 56.130 (Ops Wave 95 / ISS-51b59cbf): Never call bogus 0-arg `onBusy()` here (Builder 1 was
                -- never confirmed busy; calling `onBusy()` with `r=nil` wrote phantom 1200s `construction_busy_until_ts`!).
                -- Also self-heal stale persisted `qq_unlocked=1` after 2 consecutive full QQ-edge timeouts without any
                -- confirmed Quick-Queue tab/drawer!
                if (not st.triedFurnaceFirst) and (not nav.hasQuickQueueTab(r, anchors)) then
                    local missStreak = (tonumber(nav.persistGet(r, "qq_edge_miss_streak")) or 0) + 1
                    if missStreak >= 2 then
                        nav.clearQuickQueueUnlocked(r)
                        r.trace("qq_stale_unlock_evicted", {
                            missStreak = missStreak,
                            source = "furnace_qq_timeout",
                        })
                    else
                        nav.persistSet(r, "qq_edge_miss_streak", missStreak)
                    end
                end
                return finish(r, "quick_queue_tab_timeout")
            end
        end
        if st.openPhase == 1 and tracker.cameraCenteredOnFurnace then
            if tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_open_guide_before_center") then
                return sAct
            end
            st.postFurnaceTapWait = 1
            r.trace("furnace_climb_tap_center", { cached = "furnace" })
            r.tap(720, 1480, { attach = "center", label = "tap_great_furnace_center", afterMs = delay + 600 })
            return
        end
        if st.openPhase == 1 and tracker.cameraCenteredOnBuilding then
            if tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_open_guide_before_center") then
                return sAct
            end
            st.postFurnaceTapWait = 1
            r.trace("furnace_climb_tap_center", { cached = "building" })
            r.tap(720, 1560, { attach = "center", label = "tap_centered_building", afterMs = delay + 600 })
            return
        end

        -- Wave 56.41 (ISS-5f5bbe6a) + Wave 56.132 (Ops Wave 97 / mumu3:ISS-715f49a8): On Pre-QQ accounts (< Lv.7),
        -- ALWAYS tap cold/storm temp badges (`hud_temp_badge_frost` / `hud_temp_badge_blizzard`) to jump via `>>`;
        -- on warm `hud_temp_badge`, respect persisted 600s `temp_badge_no_jump_until_ts` once confirmed `>>`-less!
        if not st.triedTempBadge and not nav.hasQuickQueueTab(r, anchors) then
            local tempAnchor = nil
            local isColdBadge = false
            if anchors.hud_temp_badge_frost and r.exists("hud_temp_badge_frost", { quiet = true }) then
                tempAnchor = "hud_temp_badge_frost"
                isColdBadge = true
            elseif anchors.hud_temp_badge_blizzard and r.exists("hud_temp_badge_blizzard", { quiet = true }) then
                tempAnchor = "hud_temp_badge_blizzard"
                isColdBadge = true
            elseif anchors.hud_temp_badge and r.exists("hud_temp_badge", { quiet = true }) then
                local warmSkipUntil = tonumber(nav.persistGet(r, "temp_badge_no_jump_until_ts")) or 0
                if os.time() < warmSkipUntil then
                    r.trace("furnace_climb_temp_badge_warm_cached_skip", {
                        remSec = warmSkipUntil - os.time(),
                    })
                else
                    tempAnchor = "hud_temp_badge"
                end
            end
            if tempAnchor and r.tapAnchor(tempAnchor, { quiet = true, afterMs = delay + 950 }) then
                st.triedTempBadge = true
                st.awaitingTempBadge = true
                st.tempBadgeWait = 0
                st.tempBadgeWasWarm = not isColdBadge
                st.openPhase = 0
                r.resetStagnation()
                r.trace("furnace_climb_tap_temp_badge", { anchor = tempAnchor })
                return
            end
            st.triedTempBadge = true
        end

        -- Wave 56.18 (ISS-d1c7fb21): If temp badge missed and cached center didn't already probe, try 1 direct center tap.
        -- Wave 56.18 (ISS-d1c7fb21) + Wave 56.132 Round 5/6: Give slow-720p Pre-QQ building taps 2 settle ticks
        -- (`2 * 1550ms + afterMs delay+1150` ≈ 5.4s real-time grace; instant 0ms short-circuit when drawer appears!).
        if not st.triedPreQqDirectTap and not tracker.cameraCenteredOnFurnace and not nav.hasQuickQueueTab(r, anchors) then
            st.triedPreQqDirectTap = true
            st.postFurnaceTapWait = 2
            r.trace("furnace_climb_pre_qq_direct_tap", {})
            r.tap(720, 1400, { attach = "center", label = "tap_great_furnace_preqq_direct", afterMs = delay + 1150 })
            return
        end

        -- Wave 56.132 Round 3/5/6 (Ops Wave 97 / mumu3:ISS-715f49a8): Before EVER opening Power modal or panning away
        -- (which blasted off-island when Great Furnace Lv.4 sat at upper-left `(250,380)` in `forensic_8874fb50d6.png`!),
        -- probe upper-left village `(500,1080)` (`(250,380)` @720p, 2 settle ticks ≈ 5.4s for slow 720p drawer open!).
        if (st.preQqVisibleProbes or 0) < 1 and not nav.hasQuickQueueTab(r, anchors) and nav.isInCity(r, anchors) then
            st.preQqVisibleProbes = 1
            st.postFurnaceTapWait = 2
            r.trace("furnace_climb_pre_qq_visible_probe", { slot = "upper_left", attempt = 1 })
            r.tap(500, 1080, { attach = "center", label = "tap_preqq_village_ul", afterMs = delay + 1150 })
            return
        end

        -- Wave 56.132 Round 3/6 (Ops Wave 97 / mumu3:ISS-715f49a8): Deterministic zero-spend Pre-QQ Power Teleport!
        -- Tap proven Power Badge `(370,150)` (`(185,75)` @720p, verified live in `185212_d9b9` r51!) -> `Bonus Overview` ->
        -- `Power` Row 1 `Building Power -> [Enhance]`, teleporting straight to an upgradeable building!
        if not st.triedPreQqPowerJump and not nav.hasQuickQueueTab(r, anchors) and nav.isInCity(r, anchors)
            and anchors.modal_bonus_overview_power_btn and anchors.modal_power_breakdown_marker then
            st.triedPreQqPowerJump = true
            st.powerJumpStage = 1
            st.powerJumpTicks = 0
            r.resetStagnation()
            r.trace("furnace_climb_pre_qq_power_jump", {})
            r.tap(370, 150, { attach = "top_left", label = "hud_power_badge_preqq_jump", afterMs = delay + 1250 })
            return
        end

        -- Step 3 (bounded fallback: 1 swipe + 1 centered probe, NEVER 2x same-direction perimeter orbit!):
        if not st.triedPreQqCenter and not nav.hasQuickQueueTab(r, anchors) then
            local panIdx = (tonumber(nav.persistGet(r, "pre_qq_pan_idx")) or 0) % #PRE_QQ_PANS
            nav.persistSet(r, "pre_qq_pan_idx", (panIdx + 1) % #PRE_QQ_PANS)
            local pan = PRE_QQ_PANS[panIdx + 1]
            st.preQqPanSpec = pan
            st.triedPreQqCenter = true
            st.awaitingTempBadge = false
            st.tempBadgeWait = 0
            st.centeringFurnace = true
            st.furnaceCenterStage = 4
            st.furnaceCenterTicks = 0
            st.openPhase = 0
            r.trace("furnace_climb_pre_qq_recenter", { pan = pan.name })
            r.trace("furnace_climb_pan_" .. pan.name, { attempt = 1, preQq = true })
            r.swipe(pan.x1, pan.y1, pan.x2, pan.y2, 600, { attach = "center", label = "pan_" .. pan.name .. "_to_furnace", afterMs = delay + 1900 })
            return
        end

        if st.furnitureUpgradeCommitted or (st.furnitureDrawerTaps or 0) > 0 then
            return finish(r, "furnace_furniture_upgraded")
        end
        tracker.cameraCenteredOnFurnace = false
        tracker.cameraCenteredOnBuilding = false
        return finish(r, "furnace_not_centered_yield")
    end)

    rt.state(sAct, function(r)
        st.steps = st.steps + 1
        if st.steps > maxSteps then
            if type(onBusy) == "function" then
                onBusy()
            end
            st.exitTicks = 0
            return sExit
        end

        -- 0a. Builder queue full (`雇佣队列` dismissed by global interrupt) -> yield cleanly without re-tapping!
        if tracker.builderQueueFull then
            tracker.builderQueueFull = false
            r.trace("furnace_climb_builder_queue_full", {})
            if type(onBusy) == "function" then
                onBusy()
            end
            st.exitTicks = 0
            return sExit
        end

        -- 0a2. Wave 55.3 (ISS-5a842a5b): Radial speedup / speedup modal closed with 0 free speedups available ->
        --      immediately record construction_busy & yield cleanly (NEVER loop tap_furnace -> radial_speedup -> close_speedup_modal)!
        if tracker.radialSpeedupJustTapped then
            tracker.radialSpeedupJustTapped = false
            st.radialSpeedupTried = true
        end
        if tracker.speedupClosedEmpty then
            tracker.speedupClosedEmpty = false
            tracker.speedupsExhausted = true
            st.radialSpeedupTried = true
            st.emptySpeedupCloses = (st.emptySpeedupCloses or 0) + 1
            if st.qqConfirmedIdle and not st.jumpedBusyBuilder then
                -- Builder 1 was confirmed IDLE on Quick-Queue -> speedup modal came from a training barracks, NOT busy Builder 1!
                r.trace("furnace_climb_radial_training_blocked", {
                    source = "speedup_closed_empty",
                    tempJumpTried = st.tempJumpTried == true,
                })
                if not st.tempJumpTried then
                    st.tempJumpTried = true
                    st.pendingTempBadgeTap = true
                    st.centeringFurnace = false
                    st.openPhase = 0
                    r.resetStagnation()
                    return sOpen
                end
                st.prereqTrainingBusyExit = true
                st.exitTicks = 0
                st.exitLoops = 0
                return sExit
            end
            tracker.furnaceBusyWaitingSpeedup = true
            r.trace("furnace_climb_speedup_empty_yield", {
                reason = "speedup_closed_empty",
                jumps = st.quickQueueJumps or 0,
                closes = st.emptySpeedupCloses,
            })
            r.trace("furnace_climb_queue_busy", { exhausted = true, source = "speedup_closed_empty" })
            if type(onBusy) == "function" then
                onBusy()
            end
            st.exitTicks = 0
            return sExit
        end

        -- 0b. Resource Shortage (`获取更多` empty or capped) -> yield cleanly to Bag/Daily/Gather!
        if tracker.getMoreExhausted then
            tracker.getMoreExhausted = false
            tracker.furnaceBusyWaitingSpeedup = false
            tracker.furnaceResourcesExhausted = true
            r.trace("furnace_climb_resources_exhausted", {})
            if type(onBusy) == "function" then
                onBusy()
            end
            st.exitTicks = 0
            return sExit
        end

        -- 0. Resource Shortage modal (`资源不足`) -> close & trigger safe Bag Coal/Iron crate refill!
        if anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }) then
            st.justStartedUpgrade = false
            if M.tryCityUpgradeStep(r, tracker, anchors, summary, { skipTrain = true }) then
                if tracker.lastCityOpsAction == "get_more_close_empty" then
                    tracker.getMoreExhausted = false
                    tracker.furnaceBusyWaitingSpeedup = false
                    tracker.furnaceResourcesExhausted = true
                    r.trace("furnace_climb_resources_exhausted", { source = "get_more_close_empty" })
                    if type(onBusy) == "function" then
                        onBusy()
                    end
                    st.exitTicks = 0
                    return sExit
                end
                st.missTicks = 0
                return
            end
        else
            M.resetGetMoreVisitState(tracker)
        end

        if not nav.isOnCityOrWorldHud(r, anchors)
            and anchors.modal_shortage_close_x and r.exists("modal_shortage_close_x", { quiet = true }) then
            tracker.needResourceRefill = true
            r.tapAnchor("modal_shortage_close_x", { quiet = true, afterMs = delay + 400 })
            r.trace("furnace_climb_resource_shortage", {})
            st.exitTicks = 0
            return sExit
        end

        -- 1. Speedup modal open -> apply FREE speedup items ONLY (zero diamonds)
        if anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }) then
            st.missTicks = 0
            st.justStartedPrereqBuild = false
            st.justFinishedSpeedup = true
            tracker.cameraCenteredOnBuilding = true
            local wasExhausted = tracker.speedupsExhausted == true
            if M.tryCityUpgradeStep(r, tracker, anchors, summary, { skipTrain = true }) then
                if tracker.speedupsExhausted and not wasExhausted then
                    r.trace("furnace_climb_speedups_exhausted", {})
                    st.speedupsExhaustedExit = true
                    if type(onBusy) == "function" then
                        onBusy()
                    end
                    st.exitTicks = 0
                    return sExit
                end
                return
            end
        end

        -- 1a1. Wave 56.91 (Ops Wave 56 / Pillar 1): Zero-spend coal-only Great Furnace auto-ignite guard!
        --      When Great Furnace drawer is open (`hasFurnaceDrawerUpgrade`, NOT furniture drawer) AND BOTH
        --      `furnace_status_extinguished` (`熔炉状态 熄灭`) + `furnace_power_switch_off` (`开关 Off`) match,
        --      toggle `开关` ON once (coal-only; strictly NEVER touches `最大功率` overdrive or any diamond/cash CTA!).
        if not st.furnaceIgniteTried
            and not isInFurnitureDrawer(r)
            and hasFurnaceDrawerUpgrade(r)
            and anchors.furnace_power_switch_off
            and anchors.furnace_status_extinguished
            and r.exists("furnace_status_extinguished", { quiet = true })
            and r.tapAnchor("furnace_power_switch_off", { quiet = true, afterMs = delay + 750 }) then
            st.furnaceIgniteTried = true
            st.missTicks = 0
            r.resetStagnation()
            r.trace("furnace_climb_auto_ignite_coal", {
                anchor = "furnace_power_switch_off",
                extinguishedAnchor = "furnace_status_extinguished",
            })
            return
        end

        -- 1a2. Wave 56.89 + Wave 56.91 (Ops Wave 54/56 / phone Lv.16 barracks-training radial deadlock):
        --      When Builder 1 is CONFIRMED IDLE (`st.qqConfirmedIdle`), OR a barracks training radial is visible
        --      (`btn_building_radial_train` + `isRadialTrainingBlocked`, NEVER present during construction!),
        --      NEVER tap `tutorial_hand_dl` / `加速` and NEVER falsely set `constructionBusy`!
        --      If we already arrived via prerequisite `前往` (`st.fromPrereqGoto`), exit `prereq_training_busy`
        --      immediately without a redundant `温度说明` detour back to Great Furnace!
        local barracksTrainingRadialCue = anchors.btn_building_radial_train
            and r.exists("btn_building_radial_train", { quiet = true })
        if (st.qqConfirmedIdle or barracksTrainingRadialCue) and not st.jumpedBusyBuilder then
            local radBlocked, radAnchor = isRadialTrainingBlocked(r)
            if radBlocked then
                local alreadyFromPrereq = st.fromPrereqGoto == true
                r.trace("furnace_climb_radial_training_blocked", {
                    anchor = radAnchor,
                    tempJumpTried = st.tempJumpTried == true,
                    fromPrereqGoto = alreadyFromPrereq,
                })
                st.jumpedViaQuickQueue = false
                st.jumpSettleTicks = 0
                st.fromPrereqGoto = false
                st.prereqCollectPending = false
                st.missTicks = 0
                if not st.tempJumpTried and not alreadyFromPrereq then
                    st.tempJumpTried = true
                    st.pendingTempBadgeTap = true
                    st.centeringFurnace = false
                    st.openPhase = 0
                    r.resetStagnation()
                    r.tap(200, 1400, { attach = "center", label = "furnace_dismiss_training_radial", afterMs = delay + 450 })
                    return sOpen
                end
                st.prereqTrainingBusyExit = true
                st.exitTicks = 0
                st.exitLoops = 0
                return sExit
            end
        elseif not st.jumpedBusyBuilder then
            local staleRadBlocked, staleRadAnchor = isStaleBlockedRadial(r)
            if staleRadBlocked then
                st.jumpedViaQuickQueue = false
                st.jumpSettleTicks = 0
                st.fromPrereqGoto = false
                st.prereqCollectPending = false
                st.missTicks = 0
                if not st.staleRadialDismissed then
                    st.staleRadialDismissed = true
                    st.openPhase = 0
                    r.resetStagnation()
                    r.trace("furnace_climb_dismiss_stale_radial", {
                        source = "loop_furnace_act",
                        anchor = staleRadAnchor,
                    })
                    r.tap(200, 1400, { attach = "center", label = "furnace_dismiss_stale_radial", afterMs = delay + 450 })
                    return sOpen
                end
                r.trace("furnace_climb_stale_radial_exit", {
                    anchor = staleRadAnchor,
                    reopenCount = st.reopenCount or 0,
                })
                if type(onBusy) == "function" then
                    onBusy(r, "stale_blocked_radial")
                end
                st.exitTicks = 0
                st.exitLoops = 0
                return sExit
            end
        end

        -- 1b. Wave 38 Alliance-Bubble Trap fix: right after Quick-Queue IDLE jump (e.g. `使馆`), ALWAYS check
        --     `tutorial_hand_dl`/`dr`/`down` and `btn_building_radial_upgrade` FIRST BEFORE tapping floating bubbles
        --     or blind screen center `(720, 1540/1560)` (which can hit Embassy's Alliance bubble and open Alliance!).
        if st.jumpedViaQuickQueue and not st.jumpedBusyBuilder then
            if tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_qq_idle_direct_tap") then
                return
            end
        end

        -- 1c. FREE Alliance Help handshake bubble floating over upgrading building -> request help immediately!
        --     Wave 56.79 (P0 ISS-3ad1173b): Strictly routed via `nav.tapSafeCityBubble` so bubbles behind the 2-column
        --     top-right City HUD paid/event rail (`x >= 0.67*W, y <= 0.44*H`) can NEVER trigger a paid-rail tap!
        for _, helpBubble in ipairs({ "btn_building_alliance_help_bubble_city", "btn_building_alliance_help_bubble" }) do
            if anchors[helpBubble] then
                local tappedHelp = nav.tapSafeCityBubble(r, tracker, anchors, helpBubble, {
                    maxSameSpot = 2,
                    afterMs = delay + 450,
                })
                if tappedHelp then
                    st.missTicks = 0
                    r.trace("furnace_climb_alliance_help_requested", { anchor = helpBubble })
                    return
                end
            end
        end

        -- 2. Active construction timer visible (`立即完成` yellow, red cancel X, or radial speedup when out of items):
        --    Try FREE speedup button (`建造加速`) first (both full & hand-immune left-half anchor); NEVER tap yellow `立即完成`!
        local hasTopBackArrow = anchors.btn_top_left_back_arrow
            and r.exists("btn_top_left_back_arrow", { quiet = true })
        local onBarracksInFurnace = (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
            or (anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }))
        local inProgress = (not onBarracksInFurnace and anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
            or (anchors.icon_upgrade_cancel_red and r.exists("icon_upgrade_cancel_red", { quiet = true }))
            or (not hasTopBackArrow and (tracker.speedupsExhausted or st.radialSpeedupTried)
                and anchors.btn_building_radial_speedup and r.exists("btn_building_radial_speedup", { quiet = true }))
        if inProgress then
            if not tracker.speedupsExhausted and not st.speedupOpened then
                local hasSheetSpeedupBtn = (anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }))
                    or (anchors.btn_furnace_speedup_left_half and r.exists("btn_furnace_speedup_left_half", { quiet = true }))
                if hasSheetSpeedupBtn then
                    local buildSpOk, buildSpReason = isBuildSpeedupAllowed(r, "furnace_climb", true, "btn_furnace_speedup_bottom_right")
                    if buildSpOk
                        and ((anchors.btn_furnace_speedup_bottom_right and r.tapAnchor("btn_furnace_speedup_bottom_right", { quiet = true, afterMs = delay + 550 }))
                            or (anchors.btn_furnace_speedup_left_half and r.tapAnchor("btn_furnace_speedup_left_half", { quiet = true, afterMs = delay + 550 }))) then
                        st.speedupOpened = true
                        st.missTicks = 0
                        tracker.resetStreak()
                        r.trace("furnace_climb_open_speedup", {})
                        return
                    elseif not buildSpOk then
                        tracker.speedupsExhausted = true
                        r.trace("furnace_climb_speedup_policy_skipped", {
                            source = "in_progress_sheet",
                            reason = buildSpReason or "policy_denied",
                        })
                    end
                end
            end
            r.trace("furnace_climb_queue_busy", { exhausted = tracker.speedupsExhausted == true })
            tracker.furnaceBusyWaitingSpeedup = true
            if type(onBusy) == "function" then
                onBusy()
            end
            st.exitTicks = 0
            return sExit
        end

        -- 2b. Standalone bottom-right `加速` button on Furnace/building sheet when speedups remain & policy allows
        if not tracker.speedupsExhausted and not st.speedupOpened
            and anchors.btn_furnace_speedup_bottom_right
            and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }) then
            local buildSpOk, buildSpReason = isBuildSpeedupAllowed(r, "furnace_climb", true, "btn_furnace_speedup_bottom_right")
            if buildSpOk
                and r.tapAnchor("btn_furnace_speedup_bottom_right", { quiet = true, afterMs = delay + 550 }) then
                st.speedupOpened = true
                st.missTicks = 0
                tracker.resetStreak()
                r.trace("furnace_climb_open_speedup_sheet", {})
                return
            elseif not buildSpOk then
                tracker.speedupsExhausted = true
                r.trace("furnace_climb_speedup_policy_skipped", {
                    source = "standalone_sheet",
                    reason = buildSpReason or "policy_denied",
                })
                r.trace("furnace_climb_queue_busy", { exhausted = true, reason = "policy_denied" })
                tracker.furnaceBusyWaitingSpeedup = true
                if type(onBusy) == "function" then
                    onBusy()
                end
                st.exitTicks = 0
                return sExit
            end
        end

        -- 3. Forced tutorial pointer or radial `升级` button (never while yellow diamond instant-finish is up!)
        if tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_tutorial_hand") then
            return
        end

        -- 4. Core upgrade / prerequisite chain step (F1->F25 audit: capture `wasPrereqGoto` so `前往` smoothly opens target building!)
        local wasModalUpgrade = (anchors.btn_modal_upgrade_blue and r.exists("btn_modal_upgrade_blue", { quiet = true }))
            or (anchors.btn_upgrade_bottom_right_blue and r.exists("btn_upgrade_bottom_right_blue", { quiet = true }))
            or (not inProgress and anchors.btn_furnace_speedup_left_half and r.exists("btn_furnace_speedup_left_half", { quiet = true }))
        local wasPrereqGoto = (anchors.btn_prereq_goto_blue and r.exists("btn_prereq_goto_blue", { quiet = true }))
            or (anchors.btn_prereq_goto_blue_720p and r.exists("btn_prereq_goto_blue_720p", { quiet = true }))
            or (anchors.btn_prereq_goto_blue_left and r.exists("btn_prereq_goto_blue_left", { quiet = true }))
        -- Wave 56.8 (ISS-ae02827f): Deterministic breaker if `btn_furnace_drawer_upgrade` is about to reopen >=2x
        -- without any upgrade/prereq/speedup progress on the Furnace Upgrade Sheet!
        local furnaceSheetSettling = tonumber(tracker._furnaceSheetSettleRound) ~= nil
            and (tracker.totalRounds or 0) <= (tonumber(tracker._furnaceSheetSettleRound) + 1)
        local willReopenFurnaceDrawer = (not wasModalUpgrade) and (not wasPrereqGoto)
            and (not isInFurnitureDrawer(r))
            and (not furnaceSheetSettling)
            and hasFurnaceDrawerUpgrade(r)
        if willReopenFurnaceDrawer and st.furnaceUpgradeOpenCount >= 1 then
            r.trace("furnace_climb_upgrade_sheet_no_action_break", {
                opens = st.furnaceUpgradeOpenCount,
                reason = "drawer_reopen_oscillation_guard",
            })
            st.onFurnaceUpgradeSheet = false
            st.furnaceUpgradeSheetWait = 0
            tracker.furnaceUpgradeSheetNoAction = true
            if type(onBusy) == "function" then
                onBusy()
            end
            st.exitTicks = 0
            st.exitLoops = 0
            return sExit
        end
        if M.tryCityUpgradeStep(r, tracker, anchors, summary, { skipTrain = true }) then
            st.missTicks = 0
            if tracker.lastCityOpsAction == "radial_training_busy" then
                r.trace("furnace_climb_radial_training_blocked", {
                    anchor = "try_city_upgrade_step",
                    tempJumpTried = st.tempJumpTried == true,
                    fromPrereqGoto = st.fromPrereqGoto == true,
                })
                st.prereqTrainingBusyExit = true
                st.exitTicks = 0
                st.exitLoops = 0
                return sExit
            elseif tracker.lastCityOpsAction == "radial_speedup_busy" then
                r.trace("furnace_climb_queue_busy", { exhausted = true, reason = "radial_speedup_policy_skipped" })
                tracker.furnaceBusyWaitingSpeedup = true
                if type(onBusy) == "function" then
                    onBusy()
                end
                st.exitTicks = 0
                return sExit
            elseif tracker.lastCityOpsAction == "progress" then
                st.consecutiveModalNoAction = 0
                st.furnaceUpgradeOpenCount = 0
                st.onFurnaceUpgradeSheet = false
                st.furnaceUpgradeSheetWait = 0
            elseif tracker.lastCityOpsAction == "furnace_upgrade_open" then
                st.furnaceUpgradeOpenCount = st.furnaceUpgradeOpenCount + 1
                st.onFurnaceUpgradeSheet = true
                st.furnaceUpgradeSheetWait = 0
            end
            st.speedupOpened = false
            st.justFinishedSpeedup = false
            st.jumpedViaQuickQueue = false
            if wasModalUpgrade or wasPrereqGoto then
                st.justStartedPrereqBuild = true
                if wasModalUpgrade and not wasPrereqGoto and tracker.lastCityOpsAction == "progress" then
                    st.justStartedUpgrade = true
                    st.fromPrereqGoto = false
                    st.prereqCollectPending = false
                end
                st.triedFurnaceFirst = false
                tracker.cameraCenteredOnBuilding = true
                if wasPrereqGoto then
                    tracker.cameraCenteredOnFurnace = false
                    st.fromPrereqGoto = true
                    st.prereqCollectPending = false
                    st.prereqCollectSettleTicks = 0
                    st.prereqCollectFollowupUsed = false
                end
            end
            return
        end

        -- 5. Empty-plot `建造` / bottom `升级` / building header `升级` / strictly bounded interior furniture CTAs
        -- Wave 56.8 (ISS-ae02827f): Strictly gate `btn_building_header_upgrade` on `inFurnDrawer == true` AND
        -- NOT `btn_furnace_sheet_back` AND NOT `st.onFurnaceUpgradeSheet`! On the `大熔炉` Upgrade Requirements sheet,
        -- `inFurnDrawer` is false and the top-right blue button at `(582,496)` is `返回` (`btn_furnace_sheet_back`),
        -- which previously false-matched `btn_building_header_upgrade` and caused period-2 oscillation!
        local inFurnDrawer = isInFurnitureDrawer(r)
        local onFurnaceBackSheet = (st.onFurnaceUpgradeSheet == true)
            or (not inFurnDrawer and anchors.btn_furnace_sheet_back and r.exists("btn_furnace_sheet_back", { quiet = true }))
            or (not inFurnDrawer and anchors.btn_furnace_sheet_back_720p and r.exists("btn_furnace_sheet_back_720p", { quiet = true }))
        local ctaList = { "btn_build_bottom", "btn_upgrade_bottom_blue", "btn_build_bottom_v2", "btn_upgrade_bottom" }
        if inFurnDrawer and not onFurnaceBackSheet then
            ctaList[#ctaList + 1] = "btn_building_header_upgrade_universal"
            ctaList[#ctaList + 1] = "btn_building_header_upgrade"
        end
        if not inFurnDrawer then
            st.headerUpgradeSettleTicks = 0
        elseif (st.headerUpgradeSettleTicks or 0) > 0 and (st.headerUpgradeSettleTicks or 0) < 3 then
            -- Wave 56.28 (ISS-cfa309af): Give slow 720p (`mumu2`) up to 2 settle ticks (~1.3s) after tapping
            -- `btn_building_header_upgrade` before re-tapping or bailing out of `loop_furnace_act`!
            st.headerUpgradeSettleTicks = st.headerUpgradeSettleTicks + 1
            r.heartbeat("furnace_header_upgrade_settle")
            r.sleep(650)
            return
        end
        for _, ctaName in ipairs(ctaList) do
            if anchors[ctaName] then
                local px, py, m = r.find(ctaName, { quiet = true })
                if px and not (tracker.isSameSpot(ctaName, px, py) and tracker.streak >= 2) then
                    local isHeaderUpgradeCta = (ctaName == "btn_building_header_upgrade"
                        or ctaName == "btn_building_header_upgrade_universal")
                    if (not isHeaderUpgradeCta) and tracker.getMoreExhausted then
                        break
                    end
                    local isFirstBottomCommit = (not isHeaderUpgradeCta) and (not tracker.isSameSpot(ctaName, px, py))
                    st.missTicks = 0
                    st.recoveryTries = 0
                    st.furnitureDrawerTaps = 0
                    st.speedupOpened = false
                    st.justFinishedSpeedup = false
                    st.justStartedPrereqBuild = true
                    st.triedFurnaceFirst = false
                    st.jumpedViaQuickQueue = false
                    st.onFurnaceUpgradeSheet = false
                    st.furnaceUpgradeSheetWait = 0
                    if isHeaderUpgradeCta then
                        st.headerUpgradeSettleTicks = 1
                    else
                        st.headerUpgradeSettleTicks = 0
                    end
                    tracker.cameraCenteredOnBuilding = true
                    tracker.tapMatch(r, anchors, ctaName, px, py, m, delay + (isHeaderUpgradeCta and 950 or 550))
                    if isFirstBottomCommit then
                        st.justStartedUpgrade = true
                        tracker._pendingUpgradeConfirm = true
                        if summary then
                            summary.cityUpgradesStarted = (summary.cityUpgradesStarted or 0) + 1
                        end
                        r.trace("city_ops_building_upgrade", {
                            anchor = ctaName,
                            count = summary and summary.cityUpgradesStarted or 1,
                        })
                    end
                    r.trace("furnace_climb_cta", { anchor = ctaName })
                    return
                end
            end
        end

        -- Wave 56.8 (ISS-ae02827f) + Wave 56.15 (ISS-4fab3401): On `大熔炉` Upgrade Requirements sheet with no
        -- actionable zero-spend upgrade/prereq/speedup CTA after 4 ticks (~3s render headroom on 720p `mumu2`),
        -- exit cleanly back to City HUD + busy/empty backoff instead of toggling `升级` <-> `返回`!
        if st.onFurnaceUpgradeSheet and not inFurnDrawer then
            -- Wave 56.18: If a stale pre-close drawer tap actually landed on clean City HUD, do NOT wait 4 ticks
            -- and falsely emit `furnace_upgrade_sheet_no_action` — clear the flag and reopen cleanly via `sOpen`!
            if st.furnaceUpgradeSheetWait >= 1 and nav.isInCity(r, anchors) then
                st.onFurnaceUpgradeSheet = false
                st.furnaceUpgradeSheetWait = 0
                st.missTicks = 0
                st.openPhase = 0
                r.trace("furnace_climb_sheet_returned_city_reopen", {})
                return sOpen
            end
            st.furnaceUpgradeSheetWait = st.furnaceUpgradeSheetWait + 1
            if st.furnaceUpgradeSheetWait >= 4 then
                r.trace("furnace_climb_upgrade_sheet_no_action_break", {
                    opens = st.furnaceUpgradeOpenCount,
                    waitTicks = st.furnaceUpgradeSheetWait,
                    reason = "upgrade_sheet_no_actionable_cta",
                })
                st.onFurnaceUpgradeSheet = false
                st.furnaceUpgradeSheetWait = 0
                tracker.furnaceUpgradeSheetNoAction = true
                if type(onBusy) == "function" then
                    onBusy()
                end
                st.exitTicks = 0
                st.exitLoops = 0
                return sExit
            end
            r.heartbeat("furnace_upgrade_sheet_wait")
            r.sleep(450)
            return
        end

        -- ISS-34729fc0 + Wave 56.132 (Ops Wave 97 / mumu3:ISS-715f49a8): On a building furniture drawer (`家具`/`Furniture`),
        -- prioritize pure-visual Tier-0 `universal` `btn_furniture_cta_blue_universal` (strictly gated on `inFurnDrawer`
        -- + zero-spend modal exclusions) ahead of legacy zh-Hans CTAs, capped at max 3 taps per visit!
        if st.furnitureDrawerTaps < 3 then
            local noSpendModalOverlay = not (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
                and not (anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }))
                and not (anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }))
                and not (anchors.modal_cash_shop_header and r.exists("modal_cash_shop_header", { quiet = true }))
                and not (anchors.modal_hire_builder_queue and r.exists("modal_hire_builder_queue", { quiet = true }))
            local furnCtaList = {}
            if inFurnDrawer and noSpendModalOverlay then
                furnCtaList[#furnCtaList + 1] = "btn_furniture_cta_blue_universal"
            end
            furnCtaList[#furnCtaList + 1] = "btn_furniture_upgrade_blue"
            furnCtaList[#furnCtaList + 1] = "btn_furniture_build_blue"
            furnCtaList[#furnCtaList + 1] = "btn_furniture_next_blue"
            for _, furnCta in ipairs(furnCtaList) do
                if anchors[furnCta] then
                    local px, py, m = r.find(furnCta, { quiet = true })
                    if px and not (tracker.isSameSpot(furnCta, px, py) and tracker.streak >= 2) then
                        st.furnitureDrawerTaps = st.furnitureDrawerTaps + 1
                        st.missTicks = 0
                        st.recoveryTries = 0
                        st.speedupOpened = false
                        st.justFinishedSpeedup = false
                        st.triedFurnaceFirst = false
                        st.jumpedViaQuickQueue = false
                        tracker.cameraCenteredOnBuilding = true
                        tracker.tapMatch(r, anchors, furnCta, px, py, m, delay + 750)
                        r.trace("furnace_climb_cta", { anchor = furnCta, furnitureTaps = st.furnitureDrawerTaps })
                        -- Wave 56.132 Round 5 (Bug B, mumu3_20261214_191102_078e r27): Emit canonical effective
                        -- `city_ops_building_upgrade` & mark `st.furnitureUpgradeCommitted` (NOT `justStartedPrereqBuild`!)
                        -- so furniture upgrades register as effective `furnace` progress and finish cleanly on return to
                        -- City HUD instead of bouncing back to `loop_furnace_open -> pan -> furnace_not_centered_yield`!
                        if furnCta ~= "btn_furniture_next_blue" then
                            st.furnitureUpgradeCommitted = true
                            if summary then
                                summary.cityUpgradesStarted = (summary.cityUpgradesStarted or 0) + 1
                            end
                            r.trace("city_ops_building_upgrade", {
                                anchor = furnCta,
                                kind = "furniture",
                                furnitureTaps = st.furnitureDrawerTaps,
                                count = summary and summary.cityUpgradesStarted or st.furnitureDrawerTaps,
                            })
                        end
                        return
                    end
                end
            end
        end

        if inFurnDrawer then
            local upgradesDelta = (summary and (summary.cityUpgradesStarted or 0) or 0) - (st.startCityUpgrades or 0)
            if (st.furnitureDrawerTaps or 0) == 0 and upgradesDelta <= 0 then
                st.emptyFurnitureDrawerExit = true
            end
            r.trace("furnace_climb_furniture_drawer_exit", {
                furnitureTaps = st.furnitureDrawerTaps,
                empty = st.emptyFurnitureDrawerExit == true,
            })
            st.exitTicks = 0
            st.exitLoops = 0
            return sExit
        end

        -- Wave 56.86 (Ops Wave 51 / mumu1_20261208_165805_2510 r=25-30): Right after a real building upgrade
        -- commits cleanly (`st.justStartedUpgrade` with no `modal_get_more_header` shortage and back on clean
        -- City HUD), if `speedup.build` is policy-denied by `gmide.economy.json`, immediately yield back to
        -- `autoloop_hub` (`upgrade_started_speedup_denied`) instead of wasting 5 rounds tapping
        -- `select_upgrading_prereq` and reopening Quick-Queue just to see the newly busy builder!
        if st.justStartedUpgrade and nav.isInCity(r, anchors) and not hasAnyBuildUi(r) then
            st.justStartedUpgrade = false
            tracker._pendingUpgradeConfirm = false
            local buildSpOk = select(1, isBuildSpeedupAllowed(r, "furnace_climb", false, "btn_speedup_use_blue"))
            if not buildSpOk then
                tracker.furnaceBusyWaitingSpeedup = true
                return finish(r, "upgrade_started_speedup_denied")
            end
        end

        -- Wave 56.132 Round 5 (Bug B): Returning to clean City HUD right after committing a furniture upgrade ->
        -- finish cleanly with `furnace_furniture_upgraded` (never bouncing back into `loop_furnace_open -> pan`)!
        if st.furnitureUpgradeCommitted and nav.isInCity(r, anchors) and not hasAnyBuildUi(r) then
            st.furnitureUpgradeCommitted = false
            return finish(r, "furnace_furniture_upgraded")
        end

        -- 6. Right after jumping via Quick-Queue, starting an upgrade, OR finishing a speedup,
        --    give late-animating tutorial hands / radial menus 1 settle tick, then tap centered building once!
        if (st.justStartedPrereqBuild or st.justFinishedSpeedup or st.jumpedViaQuickQueue)
            and nav.isInCity(r, anchors) and not hasAnyBuildUi(r) then
            if st.jumpedViaQuickQueue and (st.jumpSettleTicks or 0) < 1 then
                st.jumpSettleTicks = (st.jumpSettleTicks or 0) + 1
                r.sleep(450)
                return
            end
            if tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_pre_center_guide") then
                return
            end
            local tapY = tracker.cameraCenteredOnFurnace and 1450 or 1560
            local reason = st.jumpedViaQuickQueue and "select_after_quick_queue"
                or (st.justFinishedSpeedup and "reselect_after_speedup" or "select_upgrading_prereq")
            if st.justStartedPrereqBuild and st.fromPrereqGoto and not st.prereqCollectFollowupUsed then
                st.prereqCollectPending = true
                st.prereqCollectSettleTicks = 0
            end
            st.justStartedPrereqBuild = false
            st.justFinishedSpeedup = false
            st.jumpedViaQuickQueue = false
            st.jumpSettleTicks = 0
            st.missTicks = 0
            r.trace("furnace_climb_select_building", { reason = reason, tapY = tapY })
            r.tap(720, tapY, { attach = "center", label = reason, afterMs = delay + 550 })
            return
        end

        -- 6b. Wave 56.91 (Ops Wave 56 / Pillar 1): When a prerequisite barracks (e.g. `盾兵营`) just finished training
        --     under `furnace_prereq_troops_hold`, tap #1 (`select_upgrading_prereq`) collects its finished-troop bubble
        --     and lands back on clean City HUD -> absorb 1 settle beat, then send ONE bounded follow-up tap to open its
        --     now-clear `升级` radial immediately without an extra Quick-Queue round-trip!
        if st.prereqCollectPending and nav.isInCity(r, anchors) and not hasAnyBuildUi(r) then
            if (st.prereqCollectSettleTicks or 0) < 1 then
                st.prereqCollectSettleTicks = (st.prereqCollectSettleTicks or 0) + 1
                r.heartbeat("prereq_collect_settle")
                r.sleep(550)
                return
            end
            st.prereqCollectPending = false
            st.prereqCollectSettleTicks = 0
            st.prereqCollectFollowupUsed = true
            if tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_post_collect_guide") then
                return
            end
            st.missTicks = 0
            r.trace("furnace_climb_select_building", { reason = "select_prereq_after_collect", tapY = 1560 })
            r.tap(720, 1560, { attach = "center", label = "select_prereq_after_collect", afterMs = delay + 600 })
            return
        end

        -- 7. Returned to Clean City HUD -> re-open via Quick-Queue to climb next level (bounded against empty-speedup loops!)
        if nav.isInCity(r, anchors) then
            st.furnitureDrawerTaps = 0
            st.recoveryTries = 0
            st.missTicks = st.missTicks + 1
            if st.missTicks >= 2 then
                local upgradesDelta = (summary and (summary.cityUpgradesStarted or 0) or 0) - (st.startCityUpgrades or 0)
                if upgradesDelta <= 0 and ((st.emptySpeedupCloses or 0) >= 1 or (st.quickQueueJumps or 0) >= 2 or (st.reopenCount or 0) >= 2) then
                    local suppressReason = (st.reopenCount or 0) >= 2 and "reopen_cap_reached" or "reopen_suppressed"
                    tracker.furnaceBusyWaitingSpeedup = true
                    r.trace("furnace_climb_speedup_empty_yield", {
                        reason = suppressReason,
                        jumps = st.quickQueueJumps or 0,
                        closes = st.emptySpeedupCloses or 0,
                        reopens = st.reopenCount or 0,
                    })
                    r.trace("furnace_climb_queue_busy", {
                        exhausted = true,
                        reason = "speedup_empty_yield",
                        source = suppressReason,
                    })
                    if type(onBusy) == "function" then
                        onBusy()
                    end
                    return finish(r, "furnace_climb_speedup_empty_yield")
                end
                st.reopenCount = (st.reopenCount or 0) + 1
                st.missTicks = 0
                st.openPhase = 0
                st.speedupOpened = false
                r.trace("furnace_climb_loop_reopen", { steps = st.steps, reopen = st.reopenCount })
                return sOpen
            end
            return
        end

        -- 8. Unknown modal / drawer: bounded recovery + Wave 56.4/56.5/56.47 circuit breakers!
        st.missTicks = st.missTicks + 1
        if st.missTicks >= 2 then
            st.recoveryTries = st.recoveryTries + 1
            if st.recoveryTries <= 2 and nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                st.missTicks = 0
                local rsn = tracker.lastBackOrCloseReason
                -- Wave 56.47 (ISS-7352564c / ISS-b35a1e14): Closing a Speedup modal (e.g. `士兵训练加速` opened via
                -- `tutorial_hand_dl` on an idle-builder barracks jump!) without starting an upgrade MUST yield cleanly
                -- instead of looping `sAct -> sOpen -> quick_queue_builder1_idle_go`!
                if rsn == "close_speedup_modal" then
                    st.emptySpeedupCloses = (st.emptySpeedupCloses or 0) + 1
                    if st.qqConfirmedIdle and not st.jumpedBusyBuilder then
                        r.trace("furnace_climb_radial_training_blocked", {
                            source = "close_speedup_modal",
                            tempJumpTried = st.tempJumpTried == true,
                        })
                        st.prereqTrainingBusyExit = true
                        st.exitTicks = 0
                        st.exitLoops = 0
                        return sExit
                    end
                    tracker.furnaceBusyWaitingSpeedup = true
                    r.trace("furnace_climb_speedup_empty_yield", {
                        reason = "close_speedup_modal",
                        jumps = st.quickQueueJumps or 0,
                        closes = st.emptySpeedupCloses,
                    })
                    r.trace("furnace_climb_queue_busy", { exhausted = true, reason = "speedup_empty_yield", source = "close_speedup_modal" })
                    if type(onBusy) == "function" then
                        onBusy()
                    end
                    st.exitTicks = 0
                    return sExit
                end
                if rsn == "close_upgrade_modal" or rsn == "exit_subscreen_back_arrow" or rsn == "exit_intel_back_arrow" then
                    st.consecutiveModalNoAction = st.consecutiveModalNoAction + 1
                    if st.consecutiveModalNoAction >= 2 then
                        st.consecutiveModalNoAction = 0
                        r.resetStagnation()
                        if type(onBusy) == "function" then
                            onBusy()
                        end
                        r.trace("furnace_climb_done", { reason = "modal_no_action_yield", closeReason = rsn, steps = st.steps })
                        st.exitTicks = 0
                        return sExit
                    end
                end
                return
            end
            if type(onBusy) == "function" then
                onBusy()
            end
            st.exitTicks = 0
            st.exitLoops = 0
            return sExit
        end
        if st.missTicks >= 4 then
            st.exitTicks = 0
            st.exitLoops = 0
            return sExit
        end
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            -- Dismiss lingering building radial (which hides Left Quick-Queue tab) via safe open snow (Gap #06: away from 4/16 Survivor HUD pill!)
            if not st.clearedExitRadial and not nav.hasQuickQueueTab(r, anchors) then
                st.clearedExitRadial = true
                r.tap(200, 1400, { attach = "center", label = "furnace_exit_clear_radial", afterMs = delay + 350 })
                return
            end
            -- Wave 56.56 (mumu2 ISS-1a886d8f) + Wave 56.89 (Ops Wave 54) + Wave 56.132: Preserve semantic exit reasons!
            local doneReason = (st.prereqTrainingBusyExit and "prereq_training_busy")
                or (st.speedupsExhaustedExit and "furnace_climb_speedup_empty_yield")
                or (tracker.furnaceResourcesExhausted and "resources_exhausted")
                or (tracker.furnaceUpgradeSheetNoAction and "furnace_upgrade_sheet_no_action")
                or (st.furnitureUpgradeCommitted and "furnace_furniture_upgraded")
                or (st.emptyFurnitureDrawerExit and "furnace_furniture_drawer_empty")
                or "exited_to_city"
            tracker.furnaceResourcesExhausted = false
            return finish(r, doneReason)
        end
        st.exitLoops = st.exitLoops + 1
        if st.exitLoops >= 10 then
            return finish(r, "exit_loop_cap")
        end
        if st.exitLoops == 6 then
            r.key("back", { afterMs = delay + 450 })
            return
        end
        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end
        if tracker.lastBackOrCloseReason == "construction_sheet_tutorial_policy_locked" then
            r.resetStagnation()
            return finish(r, "construction_tutorial_policy_wait")
        end
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 6 then
            return finish(r, "exit_timeout")
        end
    end)

    return sOpen
end

-- Composable World Map Resource Gathering Flow (`野外` -> `🔍` -> `煤矿`/`铁矿`/`木材` -> `搜索` -> `采集` -> `出征`).
-- Composable World Map Multi-March Resource Gathering Flow (`野外 -> 搜索放大镜 -> 煤矿/木材/生肉/铁矿 -> 搜索 -> 采集 -> 出征`).
-- Wave 56 (Gap #14d): 4-way rotation (`coal -> wood -> meat -> iron`) + scarce resource priority (`tracker.lastShortageResource`)
-- + multi-march loop (dispatches up to `maxMarches = 4` idle queues in a single World Map visit!); strictly ZERO spend.
-- Wave 56.51 (Ops Wave 16 / M_gather / ISS-8a2498cc): Wilderness Gathering & Beast Hunt extracted into
-- standalone `modules/whiteout/mod_gather.lua` (composing `shared_march` + `shared_queue`).
-- Retained as a thin backwards-compatible re-export for any external callers.
function M.registerWorldGatherFlow(rt, tracker, anchors, opts)
    return modGather.registerWorldGatherFlow(rt, tracker, anchors, opts)
end

-- Wave 56.75 (Ops Wave 40 / ISS-8e0197bd / hsqsl#79): Reads declarative `chief_orders` condition policy
-- (`enabled`, `cooldownSec`, `params.emptyCooldownSec`, `params.maxEmptyCooldownSec`, `params.maxEnactsPerVisit`)
-- via `rt.getModulePolicy` / `rt.getModuleParam`, enforcing a minimum `>= 3600s` (1h) empty/cooldown floor.
function M.readChiefOrdersPolicy(r, opts)
    opts = opts or {}
    local enabled = true
    local cooldownSec = tonumber(opts.cooldownSec)
    local emptyCooldownSec = tonumber(opts.emptyCooldownSec)
    local maxEmptyCooldownSec = tonumber(opts.maxEmptyCooldownSec)
    local maxEnacts = tonumber(opts.maxEnacts)

    if r and type(r.getModulePolicy) == "function" then
        local mp = r.getModulePolicy("chief_orders")
        if type(mp) == "table" then
            if mp.enabled == false then
                enabled = false
            end
            if cooldownSec == nil and tonumber(mp.cooldownSec) and tonumber(mp.cooldownSec) > 0 then
                cooldownSec = math.floor(tonumber(mp.cooldownSec))
            end
        end
    end
    if r and type(r.getModuleParam) == "function" then
        if emptyCooldownSec == nil then
            local pEmpty = tonumber(r.getModuleParam("chief_orders", "emptyCooldownSec", nil))
            if pEmpty and pEmpty > 0 then
                emptyCooldownSec = math.floor(pEmpty)
            end
        end
        if maxEmptyCooldownSec == nil then
            local pMaxEmpty = tonumber(r.getModuleParam("chief_orders", "maxEmptyCooldownSec", nil))
            if pMaxEmpty and pMaxEmpty > 0 then
                maxEmptyCooldownSec = math.floor(pMaxEmpty)
            end
        end
        if maxEnacts == nil then
            local pMaxEnacts = tonumber(r.getModuleParam("chief_orders", "maxEnactsPerVisit", nil))
            if pMaxEnacts and pMaxEnacts > 0 then
                maxEnacts = math.floor(pMaxEnacts)
            end
        end
    end

    cooldownSec = (cooldownSec and cooldownSec > 0) and math.floor(cooldownSec) or 3600
    emptyCooldownSec = math.max(3600, (emptyCooldownSec and emptyCooldownSec > 0) and math.floor(emptyCooldownSec) or cooldownSec)
    maxEmptyCooldownSec = math.max(emptyCooldownSec, (maxEmptyCooldownSec and maxEmptyCooldownSec > 0) and math.floor(maxEmptyCooldownSec) or 14400)
    maxEnacts = (maxEnacts and maxEnacts > 0) and math.floor(maxEnacts) or 4
    return enabled, cooldownSec, emptyCooldownSec, maxEmptyCooldownSec, maxEnacts
end

-- Composable FREE Chief Order Multi-Enact Flow (`领主指令` -> up to 4 ready free orders in 1 visit!).
-- Wave 56 (Gap #14a) + Wave 56.75 (Ops Wave 40 / ISS-8e0197bd / hsqsl#79):
--   - Enters ONLY when `hud_btn_chief_orders_red` is verified active AND `rt.shouldRun("chief_orders", ...)` passes
--     (NEVER taps red-dot-free `hud_btn_chief_orders`!).
--   - Enacts `加速建造` ONLY when construction is NOT already busy, plus `立即生产`, `高效工作`, and `节日狂欢`
--     using FREE `民意` ONLY; returns to shelf after each enact; strictly ZERO diamonds / cash!
--   - Persists `>= 3600s` (`1h -> 2h -> 4h` escalating on empty/all-cooldown/locked shelf) via BOTH
--     `rt.markModuleCondition("chief_orders", ...)` (`cond_cd:chief_orders`) and `onEmptyVisit` / `onEnacted`.
function M.registerChiefOrderFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "chief_order"
    local nextState = opts.nextState
    local summary = opts.summary
    local onEmptyVisit = opts.onEmptyVisit
    local onEnacted = opts.onEnacted
    local onFinish = opts.onFinish
    local commitFlag = opts.commit == true
    local isConstructionBusyFn = opts.isConstructionBusy
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sShelf = prefix .. "_shelf"
    local sDetail = prefix .. "_detail"
    local sExit = prefix .. "_exit"

    local st = {
        enterTicks = 0,
        shelfTicks = 0,
        detailTicks = 0,
        exitTicks = 0,
        backSettleTicks = 0,
        triedRush = false,
        triedInstantProd = false,
        triedFestivities = false,
        triedEfficientWork = false,
        activeOrder = "",
        enactedOnCurrent = false,
        enactedCount = 0,
        shelfVerifiedNoneReady = false,
    }

    local function resetFlow()
        st.enterTicks = 0
        st.shelfTicks = 0
        st.detailTicks = 0
        st.exitTicks = 0
        st.backSettleTicks = 0
        st.triedRush = false
        st.triedInstantProd = false
        st.triedFestivities = false
        st.triedEfficientWork = false
        st.activeOrder = ""
        st.enactedOnCurrent = false
        st.enactedCount = 0
        st.shelfVerifiedNoneReady = false
    end

    local function isConstructionBusy()
        if type(isConstructionBusyFn) == "function" then
            return isConstructionBusyFn() == true
        end
        return tracker.furnaceBusyWaitingSpeedup == true
    end

    local function hasOrderDetail(r)
        return (anchors.chief_order_rush_build_detail and r.exists("chief_order_rush_build_detail", { quiet = true }))
            or (anchors.chief_order_instant_prod_detail and r.exists("chief_order_instant_prod_detail", { quiet = true }))
            or (anchors.chief_order_festivities_detail and r.exists("chief_order_festivities_detail", { quiet = true }))
            or (anchors.chief_order_efficient_work_detail and r.exists("chief_order_efficient_work_detail", { quiet = true }))
    end

    local function markChiefCond(r, outcome, cdSec)
        if type(r.markModuleCondition) == "function" then
            r.markModuleCondition("chief_orders", outcome, { cooldownSec = cdSec })
        elseif type(cdSec) == "number" and cdSec > 0 then
            nav.persistSet(r, "cond_cd:chief_orders", os.time() + math.floor(cdSec))
        end
    end

    local function finishFlow(r, reason, finishOpts)
        finishOpts = finishOpts or {}
        local enactedNow = st.enactedCount
        local wasEmpty = (enactedNow == 0)
        local gated = finishOpts.skipEmptyBackoff == true
        local _, policyCd, emptyCd = M.readChiefOrdersPolicy(r, opts)
        r.trace("chief_order_done", {
            reason = reason or "complete",
            enacted = enactedNow > 0,
            enactedCount = enactedNow,
            gated = gated,
            order = st.activeOrder,
        })
        if not gated then
            if enactedNow > 0 then
                local doneCd = math.max(3600, policyCd)
                markChiefCond(r, "completed", doneCd)
                if type(onEnacted) == "function" then
                    onEnacted(r, enactedNow, doneCd)
                end
            elseif wasEmpty then
                local baseEmpty = math.max(3600, emptyCd)
                local escalatedSec = nil
                if type(onEmptyVisit) == "function" then
                    escalatedSec = select(1, onEmptyVisit(r, reason or "complete", baseEmpty))
                end
                local finalCd = math.max(3600, baseEmpty, tonumber(escalatedSec) or 0)
                markChiefCond(r, "empty_backoff", finalCd)
            end
        end
        if type(onFinish) == "function" then
            onFinish(r, {
                reason = reason or "complete",
                enactedCount = enactedNow,
                gated = gated,
            })
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed(reason or "chief_order_complete")
    end

    rt.state(sEnter, function(r)
        if hasOrderDetail(r) then
            st.detailTicks = 0
            return sDetail
        end
        if anchors.chief_orders_screen_marker and r.exists("chief_orders_screen_marker", { quiet = true }) then
            st.shelfTicks = 0
            return sShelf
        end
        if nav.isInCity(r, anchors) then
            local okRun, skipReason = true, nil
            if type(r.shouldRun) == "function" then
                okRun, skipReason = r.shouldRun("chief_orders", {
                    anyAnchors = { "hud_btn_chief_orders_red" },
                })
            else
                local polEnabled = select(1, M.readChiefOrdersPolicy(r, opts))
                if not polEnabled then
                    okRun, skipReason = false, "disabled_by_policy"
                elseif not (anchors.hud_btn_chief_orders_red and r.exists("hud_btn_chief_orders_red", { quiet = true })) then
                    okRun, skipReason = false, "anchor_condition_unmet"
                end
            end
            if not okRun then
                return finishFlow(r, "chief_order_gated_" .. tostring(skipReason or "skipped"), { skipEmptyBackoff = true })
            end
            if anchors.hud_btn_chief_orders_red
                and r.tapAnchor("hud_btn_chief_orders_red", { quiet = true, afterMs = delay + 750 }) then
                st.enterTicks = 0
                st.shelfTicks = 0
                r.trace("chief_order_open_shelf", {})
                return sShelf
            end
        end
        st.enterTicks = st.enterTicks + 1
        if st.enterTicks >= 3 then
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sShelf, function(r)
        local maxEnacts = select(5, M.readChiefOrdersPolicy(r, opts))
        if st.enactedCount >= maxEnacts then
            st.exitTicks = 0
            return sExit
        end
        if hasOrderDetail(r) then
            st.detailTicks = 0
            return sDetail
        end

        if anchors.chief_orders_screen_marker and r.exists("chief_orders_screen_marker", { quiet = true }) then
            if not st.triedRush and not isConstructionBusy() and anchors.chief_order_rush_build_ready
                and r.tapAnchor("chief_order_rush_build_ready", { quiet = true, afterMs = delay + 750 }) then
                st.triedRush = true
                st.activeOrder = "rush_build"
                st.enactedOnCurrent = false
                st.detailTicks = 0
                r.resetStagnation()
                r.trace("chief_order_select_rush_build", {})
                return sDetail
            end
            if not st.triedInstantProd and anchors.chief_order_instant_prod_ready
                and r.tapAnchor("chief_order_instant_prod_ready", { quiet = true, afterMs = delay + 750 }) then
                st.triedInstantProd = true
                st.activeOrder = "instant_prod"
                st.enactedOnCurrent = false
                st.detailTicks = 0
                r.resetStagnation()
                r.trace("chief_order_select_instant_prod", {})
                return sDetail
            end
            if not st.triedEfficientWork and anchors.chief_order_efficient_work_ready
                and r.tapAnchor("chief_order_efficient_work_ready", { quiet = true, afterMs = delay + 750 }) then
                st.triedEfficientWork = true
                st.activeOrder = "efficient_work"
                st.enactedOnCurrent = false
                st.detailTicks = 0
                r.resetStagnation()
                r.trace("chief_order_select_efficient_work", {})
                return sDetail
            end
            if not st.triedFestivities and anchors.chief_order_festivities_ready
                and r.tapAnchor("chief_order_festivities_ready", { quiet = true, afterMs = delay + 750 }) then
                st.triedFestivities = true
                st.activeOrder = "festivities"
                st.enactedOnCurrent = false
                st.detailTicks = 0
                r.resetStagnation()
                r.trace("chief_order_select_festivities", {})
                return sDetail
            end
            st.shelfVerifiedNoneReady = true
            r.trace("chief_order_none_ready", {
                enactedCount = st.enactedCount,
                constructionBusy = isConstructionBusy(),
                triedRush = st.triedRush,
                triedInstantProd = st.triedInstantProd,
                triedFestivities = st.triedFestivities,
                triedEfficientWork = st.triedEfficientWork,
            })
            st.exitTicks = 0
            return sExit
        end

        st.shelfTicks = st.shelfTicks + 1
        if st.shelfTicks >= 4 then
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sDetail, function(r)
        local maxEnacts = select(5, M.readChiefOrdersPolicy(r, opts))
        if (anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }))
            or (not nav.isOnCityOrWorldHud(r, anchors)
                and anchors.modal_shortage_close_x and r.exists("modal_shortage_close_x", { quiet = true }))
            or (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true })) then
            nav.tryBackOrClose(r, tracker, { anchors = anchors })
            r.trace("chief_order_zero_diamond_abort", {})
            st.exitTicks = 0
            return sExit
        end

        if anchors.chief_orders_screen_marker and r.exists("chief_orders_screen_marker", { quiet = true }) then
            st.shelfTicks = 0
            return sShelf
        end

        if hasOrderDetail(r) then
            local enactedNow = false
            local enactTag = nil
            if not st.enactedOnCurrent then
                local enactAnchors = {
                    "btn_chief_order_enact_blue",
                    "btn_chief_order_enact_star_blue",
                    "btn_chief_order_enact_50k_star_blue",
                    "btn_chief_order_enact_festivities_blue",
                }
                for i = 1, #enactAnchors do
                    local aName = enactAnchors[i]
                    if anchors[aName] then
                        local okTap, tag = r.tapAnchor(aName, {
                            quiet = true,
                            commit = commitFlag,
                            afterMs = delay + 1400,
                        })
                        if okTap then
                            enactedNow = true
                            enactTag = tag
                            break
                        end
                    end
                end
            end
            if enactedNow then
                st.enactedOnCurrent = true
                st.enactedCount = st.enactedCount + 1
                r.resetStagnation()
                if summary then
                    summary.chiefOrdersEnacted = (summary.chiefOrdersEnacted or 0) + 1
                end
                local orderTag = st.activeOrder ~= "" and st.activeOrder or "chief_order"
                if enactTag == "dry_commit" then
                    r.trace("chief_order_dry_commit", {
                        order = orderTag,
                        visitCount = st.enactedCount,
                    })
                    st.exitTicks = 0
                    return sExit
                end
                r.trace("chief_order_enacted", {
                    order = orderTag,
                    count = summary and summary.chiefOrdersEnacted or st.enactedCount,
                    visitCount = st.enactedCount,
                })
                if st.enactedCount >= maxEnacts then
                    st.exitTicks = 0
                    return sExit
                end
                st.detailTicks = 0
                return
            end
            if not st.enactedOnCurrent then
                r.trace("chief_order_enact_unavailable", { order = st.activeOrder, enactedCount = st.enactedCount })
            end
            if anchors.btn_top_left_back_arrow
                and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 500 }) then
                st.shelfTicks = 0
                return sShelf
            end
            st.exitTicks = 0
            return sExit
        end

        st.detailTicks = st.detailTicks + 1
        if st.detailTicks >= 3 then
            st.shelfTicks = 0
            return sShelf
        end
        r.sleep(350)
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            local doneReason = st.enactedCount > 0 and "chief_order_enacted"
                or (st.shelfVerifiedNoneReady and "chief_order_standby" or "chief_order_checked")
            return finishFlow(r, doneReason)
        end
        if st.backSettleTicks > 0 and not nav.isOnCityOrWorldHud(r, anchors) then
            st.backSettleTicks = st.backSettleTicks - 1
            r.heartbeat("chief_order_city_return_settle")
            r.sleep(450)
            return
        end
        if nav.tryTapSubscreenTutorialHand(r, tracker, anchors) then
            st.exitTicks = 0
            return
        end
        if nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "chief_order_exit_back_arrow" }) then
            st.backSettleTicks = 3
            st.exitTicks = 0
            return
        end
        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.backSettleTicks = 2
            st.exitTicks = 0
            return
        end
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks == 4 or st.exitTicks == 7 then
            r.key("back", { afterMs = delay + 550 })
            r.resetStagnation()
            st.backSettleTicks = 3
            return
        end
        if st.exitTicks >= 10 then
            return finishFlow(r, "chief_order_exit_timeout")
        end
        r.sleep(450)
    end)

    return sEnter
end

-- Wave 56.75 (Ops Wave 40 / ISS-8e0197bd / hsqsl#79): PR #48 3-Phase Homing Solo Test Driver
-- (`soloModule == "chief_orders"` ONLY — ZERO effect on normal 24/7 autoloop when `soloModule == nil`!).
function M.registerChiefOrderSoloFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local sp = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8

    if type(sp.seedCooldowns) == "table" and type(rt.markModuleCondition) == "function" then
        for modKey, cdSec in pairs(sp.seedCooldowns) do
            rt.markModuleCondition(modKey, "seeded", { cooldownSec = tonumber(cdSec) or 0 })
        end
    end

    local sHoming = "homing_to_city"
    local sDone = "chief_orders_solo_done"
    local lastInfo = { reason = "unknown", enactedCount = 0, gated = false }
    local homingSteps = 0

    local sFlowEnter = M.registerChiefOrderFlow(rt, tracker, anchors, {
        prefix = "chief_orders_solo",
        nextState = sDone,
        commit = sp.chiefOrdersCommit ~= false,
        isConstructionBusy = function()
            return sp.constructionBusy == true
        end,
        onFinish = function(_r, info)
            lastInfo = info or lastInfo
        end,
    })

    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            homingSteps = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("chief_orders_pre_homing_city", { phase = "phase0" })
            end
            return sFlowEnter
        end
        homingSteps = homingSteps + 1
        if homingSteps > maxPreHomingSteps then
            r.fail("HOMING_FAILED")
            return
        end
        if not nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            r.key("back", { afterMs = delay + 450 })
            r.resetStagnation()
        end
    end)

    rt.state(sDone, function(r)
        local cdUntil = tonumber(nav.persistGet(r, "cond_cd:chief_orders")) or 0
        local cdRem = cdUntil > 0 and math.max(0, math.floor(cdUntil - os.time())) or 0
        local reentryBlocked = false
        if type(r.shouldRun) == "function" then
            local canAgain = r.shouldRun("chief_orders", {
                anyAnchors = { "hud_btn_chief_orders_red" },
                quiet = true,
            })
            reentryBlocked = (canAgain == false)
        end
        r.trace("chief_orders_solo_done", {
            reason = lastInfo.reason,
            enactedCount = lastInfo.enactedCount,
            gated = lastInfo.gated,
            cooldownRemainingSec = cdRem,
            reentryBlocked = reentryBlocked,
        })
        r.succeed("chief_orders_solo_complete:enacted=" .. tostring(lastInfo.enactedCount)
            .. ":gated=" .. tostring(lastInfo.gated == true)
            .. ":cdGe3600=" .. tostring(cdRem >= 3590)
            .. ":reentryBlocked=" .. tostring(reentryBlocked))
    end)

    return sHoming
end

-- Wave 56.34 / 56.36 (ISS-12bb7ae0 / ISS-5d466209): Zero-spend Survivor Arrival Acceptance & Worker Assignment
-- micro-flow (`幸存者抵达` / `ui_panel_construct_survivorarrivepanel` + `幸存者状态` / `ui_panel_firecrystalcard_survivorspanel`).
-- Priority 1: When top-left Arrival portrait card (`signal_hud_survivor_arrive_card`) is visible, opens `幸存者抵达`,
-- verifies unique `modal_survivor_arrive_banner` (`riskSource: safe`, `spendButtons: []`, 0 collision with spend panels!),
-- taps `欢迎新成员` (`btn_welcome_survivors_blue` or exact anchor-relative `(720*s, my+1590*s)`, NEVER `BtnRefuse`!),
-- emits Wave 10.27 `survivor_accepted` + `survivors_arrival_accepted` + `hud_survivor_arrive_cleared`, and chains
-- straight into workplace assignment if open slots remain!
-- Priority 2: When top-center `N/24` vacancy alert dot (`signal_hud_survivor_vacant`/`_glow`) is lit, opens `幸存者状态`,
-- verifies `survivors_panel_overview_marker`, sweeps production building `+` slots (2 pages, anchor-relative `raw=true`),
-- and emits `survivors_assigned` / `survivors_all_assigned` / `survivors_no_vacancy` / `hud_survivor_full_verified`.
function M.registerSurvivorsFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "loop_survivors"
    local nextState = opts.nextState
    local summary = opts.summary
    local onEmptyVisit = opts.onEmptyVisit
    local onNoVacancy = opts.onNoVacancy
    local onArrivalAccepted = opts.onArrivalAccepted
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sArrive = prefix .. "_arrive"
    local sAssign = prefix .. "_assign"
    local sExit = prefix .. "_exit"

    -- Wave 56.76 (Ops Wave 41 / ISS-df6635c9): Visual active BLUE `+` scanning (`survivors_assign_plus_blue`) replaces
    -- blind 10+6 grey-`+` row tapping! Full grey `+` pages scroll immediately in 1 tick (0 wasted taps), clipped bottom
    -- rows behind `状态` tab bar are excluded on Page 1 so Page 2 scrolls them cleanly into center, and strict tap/round
    -- caps guarantee `sAssign` finishes in ~3-6s without ever spilling across watcher slices!
    local MAX_SURVIVOR_ASSIGN_TAPS = 10
    local MAX_SURVIVOR_TAPS_PER_ROW = 4
    local MAX_SURVIVOR_ASSIGN_ROUNDS = 14

    local st = {
        enterTicks = 0,
        waitTicks = 0,
        arriveWaitTicks = 0,
        arriveModalTicks = 0,
        arriveAcceptRetries = 0,
        arriveAcceptTapped = false,
        acceptedArrival = false,
        introDismissed = false,
        introFollowupTaps = 0,
        switchedFromDetails = false,
        assignHandTries = 0,
        exitHandTries = 0,
        scrolled = false,
        assignTaps = 0,
        assignRounds = 0,
        scanMinCapY = 1180,
        rowTapCounts = {},
        exitTicks = 0,
        exitReason = nil,
    }

    local function resetFlow()
        st.enterTicks = 0
        st.waitTicks = 0
        st.arriveWaitTicks = 0
        st.arriveModalTicks = 0
        st.arriveAcceptRetries = 0
        st.arriveAcceptTapped = false
        st.acceptedArrival = false
        st.introDismissed = false
        st.introFollowupTaps = 0
        st.switchedFromDetails = false
        st.assignHandTries = 0
        st.exitHandTries = 0
        st.scrolled = false
        st.assignTaps = 0
        st.assignRounds = 0
        st.scanMinCapY = 1180
        st.rowTapCounts = {}
        st.exitTicks = 0
        st.exitReason = nil
    end

    -- Wave 56.134 (Ops Wave 99 / mumu3:ISS-10511fac): Always resolve true 1440-base screen scale (`0.5` @ 720p,
    -- `1.0` @ 1440x2560 / 1440x3200) via `r.getScale()` rather than anchor-capture-dependent `m.scaleX` (which is `1.0`
    -- on 720p and `2.0` on 1440p for `capture={720,1280}` anchors like `modal_survivor_arrive_banner` &
    -- `survivors_panel_details_marker`!).
    local function resolvePanelScale(r)
        local sx = select(1, r.getScale())
        return (tonumber(sx) and sx > 0) and sx or 1.0
    end

    local function hasVacancyDot(r)
        return (anchors.signal_hud_survivor_vacant_glow and r.exists("signal_hud_survivor_vacant_glow", { quiet = true }))
            or (anchors.signal_hud_survivor_vacant and r.exists("signal_hud_survivor_vacant", { quiet = true }))
            or false
    end

    local function hasArriveCard(r)
        return (anchors.signal_hud_survivor_arrive_card and r.exists("signal_hud_survivor_arrive_card", { quiet = true }))
            or false
    end

    local function finishFlow(r, reason, didProgress)
        local finalReason = st.exitReason or reason or "survivors_complete"
        local wasEmpty = (not didProgress and not st.acceptedArrival and finalReason ~= "survivors_full" and finalReason ~= "survivors_all_assigned")
        resetFlow()
        tracker.resetStreak()
        if finalReason == "survivors_no_vacancy" and type(onNoVacancy) == "function" then
            onNoVacancy(r, finalReason)
        elseif wasEmpty and type(onEmptyVisit) == "function" then
            onEmptyVisit(r, finalReason)
        end
        if nextState then
            return nextState
        end
        r.succeed(finalReason)
    end

    local function tapWelcomeAccept(r, by)
        if anchors.btn_welcome_survivors_blue
            and r.tapAnchor("btn_welcome_survivors_blue", { quiet = true, afterMs = delay + 750 }) then
            return "btn_welcome_survivors_blue"
        end
        if anchors.btn_welcome_survivors_blue_720p
            and r.tapAnchor("btn_welcome_survivors_blue_720p", { quiet = true, afterMs = delay + 750 }) then
            return "btn_welcome_survivors_blue_720p"
        end
        -- Strictly gated on unique `modal_survivor_arrive_banner` (`guide_bg_010_001`, 0 spend-panel collision!):
        -- exact center of `欢迎新成员` / `Welcome in` (`BtnAccept` center `y=1074` @ 720p / `2148` @ 16:9 / `2468` @ 20:9
        -- vs universal opaque banner `by=317` @ 720p / `634` @ 16:9 / `954` @ 20:9 -> `dy = +1514 * s`).
        local s = resolvePanelScale(r)
        r.tap(math.floor(720 * s + 0.5), math.floor(by + 1514 * s + 0.5), {
            raw = true,
            label = "survivors_arrival_accept_blue",
            afterMs = delay + 750,
        })
        return "arrive_banner_relative_accept"
    end

    rt.state(sEnter, function(r)
        if anchors.modal_survivor_arrive_banner
            and r.exists("modal_survivor_arrive_banner", { quiet = true }) then
            st.enterTicks = 0
            st.arriveWaitTicks = 0
            st.arriveModalTicks = 0
            st.arriveAcceptRetries = 0
            return sArrive
        end

        if (anchors.survivors_panel_overview_marker
                and r.exists("survivors_panel_overview_marker", { quiet = true }))
            or (anchors.survivors_panel_details_marker
                and r.exists("survivors_panel_details_marker", { quiet = true })) then
            st.enterTicks = 0
            st.waitTicks = 0
            return sAssign
        end

        if nav.isInCity(r, anchors) then
            -- Priority 1 (Wave 56.36 / ISS-5d466209): Accept arriving survivors at the gate FIRST!
            if not st.acceptedArrival and anchors.signal_hud_survivor_arrive_card
                and r.tapAnchor("signal_hud_survivor_arrive_card", { quiet = true, afterMs = delay + 750 }) then
                r.resetStagnation()
                st.enterTicks = 0
                st.arriveWaitTicks = 0
                st.arriveModalTicks = 0
                st.arriveAcceptRetries = 0
                st.arriveAcceptTapped = false
                r.trace("hud_survivor_arrive_card", { anchor = "signal_hud_survivor_arrive_card" })
                return sArrive
            end

            -- Priority 2: Assign unassigned workers via top-center `N/24` vacancy alert pill!
            for _, sigKey in ipairs({ "signal_hud_survivor_vacant_glow", "signal_hud_survivor_vacant" }) do
                if anchors[sigKey] and r.tapAnchor(sigKey, { quiet = true, afterMs = delay + 750 }) then
                    r.resetStagnation()
                    st.enterTicks = 0
                    st.waitTicks = 0
                    r.trace("hud_survivor_vacant_alert", { anchor = sigKey })
                    return sAssign
                end
            end

            if st.acceptedArrival then
                if not hasArriveCard(r) then
                    r.trace("hud_survivor_arrive_cleared", {})
                end
                return finishFlow(r, "survivors_arrival_accepted", true)
            end
            r.trace("hud_survivor_full_verified", {})
            r.trace("survivors_all_assigned", { reason = "no_vacant_dot" })
            return finishFlow(r, "survivors_all_assigned", false)
        end

        st.enterTicks = st.enterTicks + 1
        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end
        if st.enterTicks >= 4 then
            st.exitTicks = 0
            return sExit
        end
        r.sleep(400)
    end)

    -- Wave 56.36 (ISS-5d466209) + Wave 56.119 (Ops Wave 84 / mumu2:ISS-a503dc90): Zero-spend Survivor Arrival dialog
    -- (`幸存者抵达` / `ui_panel_construct_survivorarrivepanel`). Strictly gated on unique `modal_survivor_arrive_banner`
    -- (`guide_bg_010_001`, 0 spend-panel collision): tracks `st.arriveModalTicks` separately from `st.arriveWaitTicks`
    -- (NEVER reset while banner persists!), absorbs 1 settle tick after initial tap, retries `欢迎新成员` up to 2x
    -- without double-counting `summary.survivorsAssigned`/`survivors_arrival_accepted`, and exits cleanly to `sExit`!
    rt.state(sArrive, function(r)
        local bx, by = nil, nil
        if anchors.modal_survivor_arrive_banner then
            bx, by = r.find("modal_survivor_arrive_banner", { quiet = true })
        end
        if bx then
            st.arriveWaitTicks = 0
            st.arriveModalTicks = st.arriveModalTicks + 1
            if not st.arriveAcceptTapped then
                local tapSource = tapWelcomeAccept(r, by)
                st.arriveAcceptTapped = true
                st.acceptedArrival = true
                st.arriveAcceptRetries = 0
                r.resetStagnation()
                if summary then
                    summary.survivorsAssigned = (summary.survivorsAssigned or 0) + 1
                end
                r.trace("survivor_accepted", { source = tapSource })
                r.trace("survivors_arrival_accepted", { source = tapSource })
                if type(onArrivalAccepted) == "function" then
                    onArrivalAccepted(r)
                end
                return
            end

            -- Tick 2 while banner remains visible: allow 1 settle tick in case initial tap is still animating dismissal.
            if st.arriveModalTicks == 2 then
                r.heartbeat("survivors_arrive_settle")
                r.sleep(450)
                return
            end

            -- Swallowed entrance tap: retry tapping `欢迎新成员` / `Welcome in` up to 2x (3 total taps) without double-counting!
            if st.arriveAcceptRetries < 2 and st.arriveModalTicks < 5 then
                local tapSource = tapWelcomeAccept(r, by)
                st.arriveAcceptRetries = st.arriveAcceptRetries + 1
                r.resetStagnation()
                r.trace("survivors_arrival_accept_retry", {
                    attempt = st.arriveAcceptRetries,
                    source = tapSource,
                    modalTicks = st.arriveModalTicks,
                })
                return
            end

            -- Bounded escape: if banner STILL persists after 3 total taps (`arriveModalTicks >= 5`), exit cleanly!
            r.trace("survivors_arrival_modal_persisted", {
                retries = st.arriveAcceptRetries,
                modalTicks = st.arriveModalTicks,
            })
            st.exitReason = "survivors_arrival_accepted"
            st.exitTicks = 0
            return sExit
        end

        -- Wave 56.59 (mumu2 ISS-cf427795): When `welcome_modal_interrupt` already tapped `btn_welcome_survivors_blue`,
        -- honor `tracker.survivorsJustAccepted` immediately instead of spinning 6x `survivors_arrive_wait` into timeout!
        if tracker.survivorsJustAccepted then
            tracker.survivorsJustAccepted = false
            st.arriveAcceptTapped = true
            st.acceptedArrival = true
            if summary then
                summary.survivorsAssigned = (summary.survivorsAssigned or 0) + 1
            end
            r.trace("survivors_arrival_accepted", { source = "welcome_modal_interrupt_sync" })
            if type(onArrivalAccepted) == "function" then
                onArrivalAccepted(r)
            end
        end

        -- Back on City HUD after accepting arrival -> verify clearance & immediately chain into workplace staffing!
        if st.arriveAcceptTapped and nav.isInCity(r, anchors) then
            if not hasArriveCard(r) then
                r.trace("hud_survivor_arrive_cleared", {})
            end
            if hasVacancyDot(r) then
                -- Immediately staff newly accepted workers into open workplaces in this same visit!
                st.enterTicks = 0
                st.waitTicks = 0
                return sEnter
            end
            return finishFlow(r, "survivors_arrival_accepted", true)
        end

        -- Wave 56.134 (Ops Wave 99 / mumu3:ISS-10511fac): Slow-720p camera pan to city gate takes ~3-4 ticks +
        -- modal fade-in ~1 tick; allow up to 8 ticks (`500ms` sleep) so slow devices never time out mid-pan.
        st.arriveWaitTicks = st.arriveWaitTicks + 1
        r.heartbeat("survivors_arrive_wait")
        if st.arriveWaitTicks >= 8 then
            st.exitReason = st.acceptedArrival and "survivors_arrival_accepted" or "survivors_arrive_timeout"
            st.exitTicks = 0
            return sExit
        end
        r.sleep(500)
    end)

    rt.state(sAssign, function(r)
        local mx, my, m = nil, nil, nil
        if anchors.survivors_panel_overview_marker then
            mx, my, m = r.find("survivors_panel_overview_marker", { quiet = true })
        end
        if not mx then
            -- Wave 56.122 (Ops Wave 87 / mumu3:ISS-0e63f5c6): Recognize `Survivor Status -> Details` tab
            -- (`survivors_panel_details_marker`, Tier-0 universal) so tapping the forced `Details` tutorial hand
            -- switches cleanly back to the left `Status` tab (zero-spend!) instead of timing out!
            local dx, _, _ = nil, nil, nil
            if anchors.survivors_panel_details_marker then
                dx = r.find("survivors_panel_details_marker", { quiet = true })
            end
            if dx then
                if st.assignHandTries < 3
                    and nav.tryTapSubscreenTutorialHand(r, tracker, anchors, { allowBottomRight = true }) then
                    st.assignHandTries = st.assignHandTries + 1
                    st.waitTicks = 0
                    r.resetStagnation()
                    return
                end
                if not st.switchedFromDetails then
                    st.switchedFromDetails = true
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("survivors_switch_to_status_tab", {})
                    r.tap(360, 3080, {
                        attach = "bottom_left",
                        label = "survivors_switch_status_tab",
                        afterMs = delay + 450,
                    })
                    return
                end
                st.exitReason = st.assignTaps > 0 and "survivors_assigned" or "survivors_no_vacancy"
                st.exitTicks = 0
                return sExit
            end

            -- Wave 56.122 (Ops Wave 87 / mumu3:ISS-0e63f5c6): While on the dimmed Step-2 spotlight tooltip right after
            -- dismissing Step 1 (`st.introDismissed == true`), `survivors_panel_overview_marker` is temporarily dimmed;
            -- unblock any forced tutorial hand or tap safe center card (<=2x, strictly off City HUD) to reveal the panel!
            if not nav.isInCity(r, anchors) then
                if st.assignHandTries < 3
                    and nav.tryTapSubscreenTutorialHand(r, tracker, anchors, { allowBottomRight = true }) then
                    st.assignHandTries = st.assignHandTries + 1
                    st.waitTicks = 0
                    r.resetStagnation()
                    return
                end
                if st.introDismissed and st.introFollowupTaps < 2 and st.waitTicks >= 1 then
                    st.introFollowupTaps = st.introFollowupTaps + 1
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("survivors_dismiss_intro_tip_step2", { attempt = st.introFollowupTaps })
                    r.tap(720, 1280, {
                        attach = "center",
                        label = "survivors_dismiss_intro_tip_step2",
                        afterMs = delay + 450,
                    })
                    return
                end
            end

            st.waitTicks = st.waitTicks + 1
            r.heartbeat("survivors_panel_wait")
            if st.waitTicks >= 6 then
                st.exitReason = st.acceptedArrival and "survivors_arrival_accepted" or "survivors_panel_timeout"
                st.exitTicks = 0
                return sExit
            end
            r.sleep(450)
            return
        end
        st.waitTicks = 0
        st.assignRounds = st.assignRounds + 1
        local s = resolvePanelScale(r)

        if st.assignRounds > MAX_SURVIVOR_ASSIGN_ROUNDS or st.assignTaps >= MAX_SURVIVOR_ASSIGN_TAPS then
            if st.assignTaps > 0 then
                if summary then
                    summary.survivorsAssigned = (summary.survivorsAssigned or 0) + 1
                end
                r.trace("survivors_assigned", { taps = st.assignTaps, pages = st.scrolled and 2 or 1, visualBluePlus = true })
                st.exitReason = "survivors_assigned"
            else
                r.trace("survivors_no_vacancy", { taps = 0, pages = st.scrolled and 2 or 1, reason = "assign_round_cap" })
                st.exitReason = "survivors_no_vacancy"
            end
            st.exitTicks = 0
            return sExit
        end

        -- Wave 56.76 (ISS-df6635c9): Visually locate an active BLUE `+` button strictly above the bottom `状态` tab bar
        -- (100% skips full GREY `+` rows in 0 rounds; per-row cap of 4 taps prevents spinning on an unresponsive slot!).
        if anchors.survivors_assign_plus_blue and st.scanMinCapY < 2240 then
            local bx, by, bm = r.find("survivors_assign_plus_blue", {
                quiet = true,
                region = { 1215, st.scanMinCapY, 1375, 2265 },
            })
            if bx then
                local capY = 1020 + math.floor((by - my) / s + 0.5)
                local yBucket = math.floor(capY / 120)
                local prevCount = st.rowTapCounts[yBucket] or 0
                if prevCount < MAX_SURVIVOR_TAPS_PER_ROW then
                    st.introDismissed = true
                    nav.persistSet(r, "survivors_intro_dismissed", 1)
                    st.rowTapCounts[yBucket] = prevCount + 1
                    st.assignTaps = st.assignTaps + 1
                    r.resetStagnation()
                    tracker.tapMatch(r, anchors, "survivors_assign_plus_blue", bx, by, bm, 320)
                    r.trace("survivors_assign_blue_plus_tap", {
                        page = st.scrolled and 2 or 1,
                        taps = st.assignTaps,
                        rowTaps = st.rowTapCounts[yBucket],
                        x = bx,
                        y = by,
                    })
                    return
                else
                    -- Row hit per-row cap (still blue / 0 idle workers left) -> advance scan strictly below this row!
                    st.scanMinCapY = math.max(st.scanMinCapY + 120, capY + 95)
                    if st.scanMinCapY < 2240 then
                        local bx2, by2, bm2 = r.find("survivors_assign_plus_blue", {
                            quiet = true,
                            region = { 1215, st.scanMinCapY, 1375, 2265 },
                        })
                        if bx2 then
                            local capY2 = 1020 + math.floor((by2 - my) / s + 0.5)
                            local yBucket2 = math.floor(capY2 / 120)
                            st.rowTapCounts[yBucket2] = (st.rowTapCounts[yBucket2] or 0) + 1
                            st.assignTaps = st.assignTaps + 1
                            r.resetStagnation()
                            tracker.tapMatch(r, anchors, "survivors_assign_plus_blue", bx2, by2, bm2, 320)
                            r.trace("survivors_assign_blue_plus_tap", {
                                page = st.scrolled and 2 or 1,
                                taps = st.assignTaps,
                                rowTaps = st.rowTapCounts[yBucket2],
                                x = bx2,
                                y = by2,
                            })
                            return
                        end
                    end
                end
            end
        end

        -- Wave 56.122 (Ops Wave 87 / mumu3:ISS-0e63f5c6): If a forced 1st-time tutorial hand (`tutorial_hand_dl`)
        -- is pointing at the bottom-right `Details` / `属性详情` tab, unblock it immediately inside `sAssign`
        -- (`allowBottomRight = true`, zero-spend!) before intro-tip dismissal or scrolling!
        if st.assignHandTries < 3
            and nav.tryTapSubscreenTutorialHand(r, tracker, anchors, { allowBottomRight = true }) then
            st.assignHandTries = st.assignHandTries + 1
            r.resetStagnation()
            return
        end

        -- Dismiss 1st-time `此处展示幸存者的人数信息` spotlight tooltip ONCE per account (persisted via `rt.persist`!)
        -- ONLY when no live blue `+` matched on Page 1 — zero wasted rounds on veteran accounts!
        if not st.introDismissed and not st.scrolled and tonumber(nav.persistGet(r, "survivors_intro_dismissed")) ~= 1 then
            st.introDismissed = true
            nav.persistSet(r, "survivors_intro_dismissed", 1)
            r.tap(math.floor(720 * s + 0.5), math.floor(my + 0.5), {
                raw = true,
                label = "survivors_dismiss_intro_tip",
                afterMs = delay + 350,
            })
            return
        end

        if not st.scrolled then
            st.scrolled = true
            st.scanMinCapY = 1180
            st.rowTapCounts = {}
            r.resetStagnation()
            r.swipe(
                math.floor(720 * s + 0.5),
                math.floor(my + 1080 * s + 0.5),
                math.floor(720 * s + 0.5),
                math.floor(my + 280 * s + 0.5),
                450,
                { raw = true }
            )
            r.sleep(400)
            r.trace("survivors_list_scrolled", { assignTaps = st.assignTaps })
            return
        end

        if st.assignTaps > 0 then
            if summary then
                summary.survivorsAssigned = (summary.survivorsAssigned or 0) + 1
            end
            r.trace("survivors_assigned", { taps = st.assignTaps, pages = 2, visualBluePlus = true })
            st.exitReason = "survivors_assigned"
        else
            -- Zero active BLUE `+` buttons across BOTH Page 1 and Page 2 -> all production workplaces are maxed!
            r.trace("survivors_no_vacancy", { taps = 0, pages = 2, reason = "no_blue_plus_visible" })
            st.exitReason = "survivors_no_vacancy"
        end
        st.exitTicks = 0
        return sExit
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            if st.acceptedArrival and not hasArriveCard(r) then
                r.trace("hud_survivor_arrive_cleared", {})
            end
            local stillVacant = hasVacancyDot(r)
            if not stillVacant then
                r.trace("hud_survivor_full_verified", {})
                r.trace("survivors_all_assigned", { afterAssign = st.assignTaps > 0 })
            elseif st.assignTaps > 0 or st.exitReason == "survivors_no_vacancy" then
                -- Vacancy dot persists after visually exhausting all active BLUE `+` slots -> workplaces are maxed at current Lv!
                r.trace("survivors_no_vacancy", { taps = st.assignTaps })
                st.exitReason = "survivors_no_vacancy"
            end
            return finishFlow(r, st.exitReason or "survivors_complete", st.assignTaps > 0 or st.acceptedArrival)
        end

        local bx = nil
        if anchors.modal_survivor_arrive_banner then
            bx = r.find("modal_survivor_arrive_banner", { quiet = true })
        end
        if bx then
            local s = resolvePanelScale(r)
            st.exitTicks = st.exitTicks + 1
            if st.exitTicks >= 6 then
                return finishFlow(r, st.exitReason or "survivors_exit_timeout", st.assignTaps > 0 or st.acceptedArrival)
            end
            if st.exitTicks <= 2 then
                r.tap(math.floor(720 * s + 0.5), math.floor(120 * s + 0.5), {
                    raw = true,
                    label = "survivors_arrive_dismiss_mask",
                    afterMs = delay + 450,
                })
                return
            end
            r.key("back", { afterMs = delay + 550 })
            return
        end

        local mx = nil
        if anchors.survivors_panel_overview_marker then
            mx = r.find("survivors_panel_overview_marker", { quiet = true })
        end
        if not mx and anchors.survivors_panel_details_marker then
            mx = r.find("survivors_panel_details_marker", { quiet = true })
        end
        if mx then
            if st.exitHandTries < 2
                and nav.tryTapSubscreenTutorialHand(r, tracker, anchors, { allowBottomRight = true }) then
                st.exitHandTries = st.exitHandTries + 1
                r.resetStagnation()
                return
            end
            local s = resolvePanelScale(r)
            st.exitTicks = st.exitTicks + 1
            if st.exitTicks >= 6 then
                return finishFlow(r, st.exitReason or "survivors_exit_timeout", st.assignTaps > 0 or st.acceptedArrival)
            end
            -- P0 Zero-Spend Shield (ISS-df6635c9): NEVER raw-tap the right-edge close X (`x=1372*s`) which sits
            -- directly over the City HUD `首充` (First-Purchase) paid-rail icon (`x=1270..1400, y=625..755`) and
            -- bleeds through on panel dismiss! Always dismiss via safe hardware `key("back")` first, with at most
            -- one top-center dimmed-mask fallback (`x=720*s, y=120*s`, strictly `< 1100`) if back is swallowed.
            if st.exitTicks <= 2 or st.exitTicks >= 4 then
                r.key("back", { afterMs = delay + 650 })
                r.trace("survivors_panel_exit_back", { tick = st.exitTicks })
                return
            end
            r.tap(math.floor(720 * s + 0.5), math.floor(120 * s + 0.5), {
                raw = true,
                label = "survivors_panel_dismiss_mask",
                afterMs = delay + 550,
            })
            return
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end

        -- Wave 56.134 (Ops Wave 99): Space unknown-screen `key:back` by 2 full settle ticks (`tick==2` & `tick==5`,
        -- `afterMs=delay+900`) matching Wave 98's 2-tick `key:back` settle so slow 720p modal dismissals never
        -- overshoot onto City HUD and pop up `Quit game?`.
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 7 then
            return finishFlow(r, st.exitReason or "survivors_exit_timeout", st.assignTaps > 0 or st.acceptedArrival)
        end
        if st.exitTicks == 2 or st.exitTicks == 5 then
            r.trace("survivors_exit_unknown_back", { tick = st.exitTicks })
            r.key("back", { afterMs = delay + 900 })
            return
        end
        r.sleep(400)
    end)

    return sEnter
end

return M
