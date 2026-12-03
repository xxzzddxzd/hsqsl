-- whiteout/mod_city_ops.lua
-- Reusable Lv.7 -> Lv.25 City Progression & Operations module for Whiteout Survival (com.gof.global).
-- Automates:
--   1. Furnace & Building Upgrade Prerequisite Chain (`大熔炉 升级` -> `需要条件 前往` -> radial `升级` -> modal `升级`)
--   2. Zero-Diamond Barracks Troop Training (`训练` radial -> blue `训练` button -> clean exit)
--   3. Safe Backpack dismissal / item use helper
-- Strictly ZERO diamond spending (never touches yellow `立即完成` buttons).

local nav = require("whiteout.common_nav")
local sharedAccel = require("whiteout.shared_accel")

local M = {}

-- Executes one atomic Lv.7+ city building upgrade / prerequisite climb / troop training step if visible.
-- Returns true if an action was executed, false otherwise.
function M.tryCityUpgradeStep(r, tracker, anchors, summary, opts)
    local delay = tracker.actionDelayMs
    local skipTrain = type(opts) == "table" and opts.skipTrain == true
    tracker.lastCityOpsAction = nil

    -- 0. Resource Shortage (`获取更多`) modal:
    -- Wave 54 (Gap #03): Prioritize SAFE LEFT GREEN zero-diamond batch use button (`×54` / `×107`, exact shortage refill!)
    -- BEFORE falling back to right-column single-crate green `使用` or Bag `10K × MAX` refill!
    -- STRICTLY NEVER taps yellow `购买并使用` / yellow `×N [diamond]` or bottom `一键补齐所有`!
    if anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }) then
        -- Wave 56.25 (ISS-36872110): If tapping `升级` immediately popped `获取更多` (resource shortage),
        -- roll back the optimistic `summary.cityUpgradesStarted` increment so failed shortage taps never
        -- falsely report upgrade progress or reset resource-shortage cooldowns!
        if tracker._pendingUpgradeConfirm then
            tracker._pendingUpgradeConfirm = false
            if summary and (summary.cityUpgradesStarted or 0) > 0 then
                summary.cityUpgradesStarted = summary.cityUpgradesStarted - 1
            end
        end
        -- Wave 56.29 (ISS-cb46ce65): Identify exact missing resource inside `获取更多` (`铁矿`/`煤矿`) and persist
        -- across slices in `_G.GM_LAST_SHORTAGE_RESOURCE` so World Gather immediately targets the bottleneck resource!
        local detectedShortage = nil
        if anchors.get_more_res_iron and r.exists("get_more_res_iron", { quiet = true }) then
            detectedShortage = "iron"
        elseif anchors.get_more_res_coal and r.exists("get_more_res_coal", { quiet = true }) then
            detectedShortage = "coal"
        end
        if detectedShortage then
            local changed = tracker.lastShortageResource ~= detectedShortage
                or _G.GM_LAST_SHORTAGE_RESOURCE ~= detectedShortage
            tracker.lastShortageResource = detectedShortage
            _G.GM_LAST_SHORTAGE_RESOURCE = detectedShortage
            _G.GM_LAST_SHORTAGE_TS = os.time()
            if changed then
                r.trace("shortage_resource_detected", { resource = detectedShortage, source = "city_ops" })
            end
        end
        local getMoreUses = tracker.getMoreUsesInVisit or 0
        local batchUses = tracker.getMoreBatchUsesInVisit or 0
        local hasYellowDiamondOverlay = anchors.btn_diamond_instant_yellow
            and r.exists("btn_diamond_instant_yellow", { quiet = true })
        if not hasYellowDiamondOverlay and batchUses < 4 then
            for _, batchSpec in ipairs({
                { anchor = "btn_get_more_batch_green_large", tier = "large" },
                { anchor = "btn_get_more_batch_green", tier = "all" },
            }) do
                if anchors[batchSpec.anchor] then
                    local bx, by, bm = r.find(batchSpec.anchor, { quiet = true })
                    if bx and not (tracker.isSameSpot(batchSpec.anchor, bx, by) and tracker.streak >= 2) then
                        tracker.tapMatch(r, anchors, batchSpec.anchor, bx, by, bm, delay + 150)
                        r.resetStagnation()
                        tracker.getMoreBatchUsesInVisit = batchUses + 1
                        if summary then
                            summary.bagItemsUsed = (summary.bagItemsUsed or 0) + 1
                        end
                        r.trace("shortage_batch_refill", {
                            source = "city_ops",
                            anchor = batchSpec.anchor,
                            tier = batchSpec.tier,
                            batchUses = tracker.getMoreBatchUsesInVisit,
                            count = summary and summary.bagItemsUsed or 1,
                        })
                        tracker.lastCityOpsAction = "progress"
                        return true
                    end
                end
            end
        end
        if not hasYellowDiamondOverlay and getMoreUses < 6 and anchors.btn_get_more_use_green_large
            and r.tapAnchor("btn_get_more_use_green_large", { quiet = true, afterMs = math.min(delay, 480) }) then
            r.resetStagnation()
            tracker.getMoreUsesInVisit = getMoreUses + 1
            if summary then
                summary.bagItemsUsed = (summary.bagItemsUsed or 0) + 1
            end
            r.trace("city_ops_get_more_use_green", { tier = "large", count = summary and summary.bagItemsUsed or 1 })
            tracker.lastCityOpsAction = "progress"
            return true
        end
        if not hasYellowDiamondOverlay and getMoreUses < 2 and anchors.btn_get_more_use_green
            and r.tapAnchor("btn_get_more_use_green", { quiet = true, afterMs = math.min(delay, 480) }) then
            r.resetStagnation()
            tracker.getMoreUsesInVisit = getMoreUses + 1
            if summary then
                summary.bagItemsUsed = (summary.bagItemsUsed or 0) + 1
            end
            r.trace("city_ops_get_more_use_green", { tier = "small", count = summary and summary.bagItemsUsed or 1 })
            tracker.lastCityOpsAction = "progress"
            return true
        end
        if anchors.modal_get_more_close_x
            and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delay + 300 }) then
            r.trace("city_ops_get_more_close_empty", { usedInVisit = getMoreUses, batchUsesInVisit = batchUses })
            tracker.getMoreUsesInVisit = 0
            tracker.getMoreBatchUsesInVisit = 0
            tracker.getMoreExhausted = true
            tracker.needResourceRefill = true
            tracker.resetStreak()
            tracker.lastCityOpsAction = "get_more_close_empty"
            return true
        end
    else
        tracker._pendingUpgradeConfirm = false
        tracker.getMoreUsesInVisit = 0
        tracker.getMoreBatchUsesInVisit = 0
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
    if anchors.modal_arena_list_header and r.exists("modal_arena_list_header", { quiet = true }) then
        tracker.arenaCombatWait = 0
        tracker.arenaQuickDeployed = false
        local battles = (summary and summary.arenaBattles) or 0
        if battles < 2 and (anchors.btn_arena_fight_swords or anchors.btn_arena_fight_swords_row4) then
            local swordName = "btn_arena_fight_swords"
            local px, py, m = nil, nil, nil
            if anchors.btn_arena_fight_swords then
                px, py, m = r.find("btn_arena_fight_swords", { quiet = true })
            end
            if not px and anchors.btn_arena_fight_swords_row4 then
                swordName = "btn_arena_fight_swords_row4"
                px, py, m = r.find("btn_arena_fight_swords_row4", { quiet = true })
            end
            if px and not (tracker.isSameSpot(swordName, px, py) and tracker.streak >= 2) then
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
        local accelState = { uses = 0 }
        local accelStatus = sharedAccel.stepAccelerate(r, anchors, nav, tracker, accelState, {
            summary = summary,
            commit = true,
            maxUses = 1,
            sameSpotStreakCap = 80,
            delayMs = delay,
            afterUseMs = math.min(delay, 420),
            labelPrefix = "city_ops_speedup",
        })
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
        tracker.troopTrainingBusy = false
    else
        local hasSearchDrawer = (anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true }))
            or (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))
        if anchors.btn_world_beast_attack_orange then
            local px, py, m = r.find("btn_world_beast_attack_orange", { quiet = true })
            if px and not (tracker.isSameSpot("btn_world_beast_attack_orange", px, py) and tracker.streak >= 2) then
                tracker.worldSearchTapCount = 0
                tracker.worldSearchStuck = false
                tracker.worldBeastStepDowns = 0
                tracker.worldBeastSteppedDown = false
                tracker.tapMatch(r, anchors, "btn_world_beast_attack_orange", px, py, m, delay + 750)
                r.trace("city_ops_world_beast_attack", {})
                return true
            end
        end

        -- Wave 56 (Gap #08): When `world_beast_card_cta` (`前往`) AND `world_search_drawer_search` are BOTH visible
        -- (e.g. prereq toast `必须先击败4级的野兽!`), skip re-tapping `前往` so step 1d can step down level via `-`!
        if not hasSearchDrawer and anchors.world_beast_card_cta then
            local px, py, m = r.find("world_beast_card_cta", { quiet = true })
            if px and not (tracker.isSameSpot("world_beast_card_cta", px, py) and tracker.streak >= 2) then
                tracker.worldSearchTapCount = 0
                tracker.worldSearchStuck = false
                tracker.worldBeastStepDowns = 0
                tracker.worldBeastSteppedDown = false
                tracker.tapMatch(r, anchors, "world_beast_card_cta", px, py, m, delay + 750)
                r.trace("city_ops_world_beast_cta", {})
                return true
            end
        end

        -- 1d. World Map Search Drawer (`搜索` button + Wave 56 Gap #08 Beast level `-` auto step-down up to 3x!
        --     Wave 56.41 ISS-d6d33234: support BOTH `world_search_drawer_search` AND `btn_world_search_blue` on 720p!)
        local searchKey, spx, spy, sm = nil, nil, nil, nil
        for _, cand in ipairs({ "world_search_drawer_search", "btn_world_search_blue" }) do
            if anchors[cand] then
                local fx, fy, fm = r.find(cand, { quiet = true })
                if fx then
                    searchKey, spx, spy, sm = cand, fx, fy, fm
                    break
                end
            end
        end
        if searchKey then
            local taps = tracker.worldSearchTapCount or 0
            local stepDowns = tracker.worldBeastStepDowns or 0
            -- If a previous `搜索` kept the drawer open (prereq beast locked!) and `-` is available, step down level (<= 3)!
            if taps >= 1 and not tracker.worldBeastSteppedDown and stepDowns < 3
                and anchors.btn_world_search_level_minus
                and r.tapAnchor("btn_world_search_level_minus", { quiet = true, afterMs = delay + 350 }) then
                tracker.worldBeastStepDowns = stepDowns + 1
                tracker.worldBeastSteppedDown = true
                r.resetStagnation()
                r.trace("world_beast_level_step_down", { step = tracker.worldBeastStepDowns, searchAttempt = taps })
                return true
            end
            if (taps < 1 or tracker.worldBeastSteppedDown)
                and taps < 5
                and not (tracker.isSameSpot(searchKey, spx, spy) and tracker.streak >= 3) then
                tracker.worldSearchTapCount = taps + 1
                tracker.worldBeastSteppedDown = false
                tracker.tapMatch(r, anchors, searchKey, spx, spy, sm, delay + 750)
                r.trace("city_ops_world_search", { anchor = searchKey, attempt = tracker.worldSearchTapCount, stepDowns = tracker.worldBeastStepDowns or 0 })
                return true
            end
            tracker.worldSearchStuck = true
        end
    end

    -- 2. Lv.7->Lv.25 Furnace / Building Split Upgrade Sheet bottom-right blue `升级` ONLY (never left yellow `立即完成`!)
    -- Wave 56.25 (ISS-36872110): Never re-tap `升级` when `tracker.getMoreExhausted` is already set (breaks shortage loop!).
    -- Wave 56.28 (ISS-cfa309af): On 720p (`0.5x`), `btn_upgrade_bottom_right_blue` misses due to 1px timer-digit anti-aliasing
    -- while `btn_furnace_speedup_left_half` (0/80 FPs across all non-upgrade screens) cleanly hits the bright-blue bottom-right
    -- `升级 00:xx:xx` button at `(379,1238) -> tap(532,1202)`! Strictly guarded off City/World HUD, Hero, Barracks, Furniture
    -- Drawer, full-screen `<` subscreens, and real under-construction markers (`icon_upgrade_cancel_red` / `btn_instant_finish_diamond_bottom`).
    if not tracker.getMoreExhausted and anchors.btn_upgrade_bottom_right_blue then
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
    local onHeroOrBarracksSplit = (anchors.btn_hero_recruit_entry and r.exists("btn_hero_recruit_entry", { quiet = true }))
        or (anchors.btn_hero_recruit_entry_right and r.exists("btn_hero_recruit_entry_right", { quiet = true }))
        or (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
        or (anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
        or (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
        or (anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }))
        or (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
        or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
    local hasActiveConstructionMarker = (anchors.icon_upgrade_cancel_red and r.exists("icon_upgrade_cancel_red", { quiet = true }))
        or (anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
        or (anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }))
    local hasSplitSubscreenBack = anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true })
    if not tracker.getMoreExhausted and not inCityHud and not hasSplitSubscreenBack
        and not onHeroOrBarracksSplit and not hasActiveConstructionMarker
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

    -- 2a. World Map March Deploy screen (`出征` blue button ONLY, zero diamond stamina buy; checked after City upgrade sheet)
    -- Wave 56.1/56.2 (ISS-5467389f / ISS-38f358e9): NEVER false-hit Barracks bottom-right `训练`/`加速`!
    local onBarracksOrTrainingInProgress = tracker.troopTrainingBusy == true
        or (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
        or (anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }))
        or (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
        or (anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
        or (anchors.icon_upgrade_cancel_red and r.exists("icon_upgrade_cancel_red", { quiet = true }))
    if not inCityHud and not onBarracksOrTrainingInProgress
        and anchors.btn_world_march_deploy_blue and anchors.btn_top_left_back_arrow
        and r.exists("btn_top_left_back_arrow", { quiet = true }) then
        local px, py, m = r.find("btn_world_march_deploy_blue", { quiet = true })
        if px and not (tracker.isSameSpot("btn_world_march_deploy_blue", px, py) and tracker.streak >= 2) then
            tracker.tapMatch(r, anchors, "btn_world_march_deploy_blue", px, py, m, delay + 950)
            if summary then
                summary.worldMarchesSent = (summary.worldMarchesSent or 0) + 1
            end
            r.trace("city_ops_world_march_deploy", { count = summary and summary.worldMarchesSent or 1 })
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
    for _, prereqAnchor in ipairs({ "btn_prereq_goto_blue", "btn_prereq_goto_blue_720p" }) do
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

    -- 4. Furnace Lv.4+ drawer header `升级` CTA -> open Furnace upgrade/prerequisite sheet
    -- ISS-34729fc0 guard: NEVER fire on a Building Furniture Drawer (`家具`/`幸存者` bottom tabs), where
    -- `btn_furnace_drawer_upgrade` false-hits the furniture upgrade button and causes stagnation bounce!
    local inFurnitureDrawer = (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
        or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
    local furnaceSheetSettling = tonumber(tracker._furnaceSheetSettleRound) ~= nil
        and (tracker.totalRounds or 0) <= (tonumber(tracker._furnaceSheetSettleRound) + 1)
    if not inFurnitureDrawer and not furnaceSheetSettling and anchors.btn_furnace_drawer_upgrade then
        local px, py, m = r.find("btn_furnace_drawer_upgrade", { quiet = true })
        if px and not (tracker.isSameSpot("btn_furnace_drawer_upgrade", px, py) and tracker.streak >= 2) then
            tracker.cameraCenteredOnFurnace = true
            tracker.cameraCenteredOnBuilding = false
            tracker._furnaceSheetSettleRound = tracker.totalRounds or 0
            tracker.tapMatch(r, anchors, "btn_furnace_drawer_upgrade", px, py, m, delay + 1150)
            r.trace("city_ops_furnace_upgrade_open", {})
            tracker.lastCityOpsAction = "furnace_upgrade_open"
            return true
        end
    end

    -- 5. Selected building radial menu: prefer `升级`, then FREE `加速` (when speedups remain), else `训练`
    -- ISS-MUMU2-04 guard: city-map radial bubbles NEVER coexist with a full-screen subscreen back arrow (`btn_top_left_back_arrow`).
    local hasTopBackArrow = anchors.btn_top_left_back_arrow
        and r.exists("btn_top_left_back_arrow", { quiet = true })
    if not hasTopBackArrow then
        if anchors.btn_building_radial_upgrade then
            local px, py, m = r.find("btn_building_radial_upgrade", { quiet = true })
            if px and not (tracker.isSameSpot("btn_building_radial_upgrade", px, py) and tracker.streak >= 2) then
                tracker.tapMatch(r, anchors, "btn_building_radial_upgrade", px, py, m, delay + 550)
                r.trace("city_ops_radial_upgrade", {})
                tracker.lastCityOpsAction = "radial_upgrade"
                return true
            end
        end

        local isBarracksTrainingRadial = skipTrain and not inCityHud and anchors.btn_building_radial_train
            and r.exists("btn_building_radial_train", { quiet = true })
        if not isBarracksTrainingRadial and not tracker.speedupsExhausted and anchors.btn_building_radial_speedup then
            local px, py, m = r.find("btn_building_radial_speedup", { quiet = true })
            if px and not (tracker.isSameSpot("btn_building_radial_speedup", px, py) and tracker.streak >= 2) then
                tracker.inSpeedupModal = true
                tracker.radialSpeedupJustTapped = true
                tracker.tapMatch(r, anchors, "btn_building_radial_speedup", px, py, m, delay + 550)
                r.trace("city_ops_radial_speedup", {})
                tracker.lastCityOpsAction = "radial_speedup"
                return true
            end
        end

        if not skipTrain and not inCityHud and anchors.btn_building_radial_train then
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

-- Composable Barracks Training sub-flow (used when autoloop resumes inside Barracks or radial train menu)
function M.registerBarracksFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "barracks"
    local nextState = opts.nextState
    local summary = opts.summary
    local delay = tracker.actionDelayMs

    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"
    local st = { ticks = 0, exitTicks = 0 }

    local function done(r)
        st.ticks = 0
        st.exitTicks = 0
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("barracks_complete")
    end

    rt.state(sAct, function(r)
        if nav.isConstructionSheet(r, anchors) then
            st.exitTicks = 0
            return sExit
        end
        if anchors.barracks_training_progress_bar
            and r.exists("barracks_training_progress_bar", { quiet = true }) then
            r.trace("barracks_already_training", { source = "training_progress_bar" })
            st.exitTicks = 0
            return sExit
        end
        if anchors.btn_troop_train_blue and r.tapAnchor("btn_troop_train_blue", { quiet = true, afterMs = delay + 600 }) then
            if summary then
                summary.troopsTrained = (summary.troopsTrained or 0) + 1
            end
            r.trace("barracks_train_started", { count = summary and summary.troopsTrained or 1 })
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
                if r.tapAnchor(inlineUseAnchor, { quiet = true, afterMs = delay + 800 }) then
                    r.resetStagnation()
                    st.used = st.used + 1
                    if st.selectedResource then
                        st.refillUsed = st.refillUsed + 1
                        tracker.resourcesRefilled = true
                    end
                    st.selectedResource = false
                    st.maxTapped = false
                    st.idleTicks = 0
                    tracker.speedupsExhausted = false
                    if summary then
                        summary.bagItemsUsed = (summary.bagItemsUsed or 0) + 1
                    end
                    r.trace("bag_item_used", { count = st.used, refillUsed = st.refillUsed, mode = inlineUseAnchor })
                    return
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
            and r.tapAnchor("btn_bag_use_blue", { quiet = true, afterMs = delay + 550 }) then
            r.resetStagnation()
            st.used = st.used + 1
            tracker.speedupsExhausted = false
            if summary then
                summary.bagItemsUsed = (summary.bagItemsUsed or 0) + 1
            end
            r.trace("bag_item_used", { count = st.used, mode = "modal" })
            return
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
    local maxBarracks = tonumber(opts.maxBarracks) or 3
    local delay = tracker.actionDelayMs

    local sQueue = prefix .. "_queue"
    local sTrain = prefix .. "_train"
    local sExit = prefix .. "_exit"

    local st = {
        trainedThisVisit = 0,
        ticks = 0,
        exitTicks = 0,
        skipTopUnbuilt = false,
        triedMarksmanFallback = false,
        trainTapped = false,
        trainVerifyTicks = 0,
        sawBusy = false,
        shortageHit = false,
        exitReason = nil,
    }

    local function finish(r, reason)
        local finalReason = reason or st.exitReason or "exited_to_city"
        local trained = st.trainedThisVisit
        local wasBusy = st.sawBusy
            or string.find(finalReason, "busy", 1, true) ~= nil
            or string.find(finalReason, "already_training", 1, true) ~= nil
        local wasShortage = st.shortageHit or finalReason == "resource_shortage"
        st.trainedThisVisit = 0
        st.ticks = 0
        st.exitTicks = 0
        st.skipTopUnbuilt = false
        st.triedMarksmanFallback = false
        st.trainTapped = false
        st.trainVerifyTicks = 0
        st.sawBusy = false
        st.shortageHit = false
        st.exitReason = nil
        tracker.resetStreak()
        r.trace("quick_troops_done", { reason = finalReason, trained = trained })
        if trained == 0 then
            if wasShortage and type(onResourceShortage) == "function" then
                onResourceShortage(r, finalReason)
            elseif not wasBusy and type(onEmptyVisit) == "function" then
                onEmptyVisit(r, finalReason)
            end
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
            st.trainTapped = false
            st.trainVerifyTicks = 0
            return sTrain
        end

        if nav.isQuickQueueOpen(r, anchors) then
            if anchors.quick_queue_tab_city_inactive
                and r.tapAnchor("quick_queue_tab_city_inactive", { quiet = true, afterMs = delay + 450 }) then
                return
            end
            if anchors.quick_queue_tab_city_active and r.exists("quick_queue_tab_city_active", { quiet = true }) then
                if anchors.quick_queue_troop_done_check
                    and r.tapAnchor("quick_queue_troop_done_check", { quiet = true, afterMs = delay + 800 }) then
                    st.ticks = 0
                    st.trainTapped = false
                    st.trainVerifyTicks = 0
                    tracker.cameraCenteredOnFurnace = false
                    r.trace("quick_troops_collect_done", { visit = st.trainedThisVisit + 1 })
                    return sTrain
                end
                if st.skipTopUnbuilt then
                    st.triedMarksmanFallback = true
                    if anchors.quick_queue_marksman_idle_go
                        and r.tapAnchor("quick_queue_marksman_idle_go", { quiet = true, afterMs = delay + 750 }) then
                        st.ticks = 0
                        st.trainTapped = false
                        st.trainVerifyTicks = 0
                        tracker.cameraCenteredOnFurnace = false
                        r.trace("quick_troops_jump_marksman_fallback", { visit = st.trainedThisVisit + 1 })
                        return sTrain
                    end
                    nav.closeQuickQueue(r, anchors, delay + 300)
                    st.sawBusy = true
                    return finish(r, "remaining_barracks_busy_or_unbuilt")
                end
                if anchors.quick_queue_troop_idle_go
                    and r.tapAnchor("quick_queue_troop_idle_go", { quiet = true, afterMs = delay + 750 }) then
                    st.ticks = 0
                    st.trainTapped = false
                    st.trainVerifyTicks = 0
                    tracker.cameraCenteredOnFurnace = false
                    r.trace("quick_troops_jump_idle", { visit = st.trainedThisVisit + 1 })
                    return sTrain
                end
                nav.closeQuickQueue(r, anchors, delay + 300)
                st.sawBusy = true
                return finish(r, "all_barracks_busy")
            end
            st.ticks = st.ticks + 1
            if st.ticks >= 4 then
                nav.closeQuickQueue(r, anchors, delay + 300)
                return finish(r, "qq_timeout")
            end
            return
        end

        if nav.isInCity(r, anchors) and nav.hasQuickQueueTab(r, anchors) then
            st.ticks = st.ticks + 1
            if st.ticks <= 2 and nav.openQuickQueue(r, anchors, delay + 550) then
                return
            end
            return finish(r, "qq_absent")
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
            if M.tryCityUpgradeStep(r, tracker, anchors, summary, { skipTrain = true }) then
                if tracker.lastCityOpsAction == "get_more_close_empty" then
                    tracker.getMoreExhausted = false
                    st.shortageHit = true
                    st.exitReason = "resource_shortage"
                    r.trace("quick_troops_resource_shortage", {
                        resource = tracker.lastShortageResource or _G.GM_LAST_SHORTAGE_RESOURCE or "unknown",
                    })
                    st.exitTicks = 0
                    return sExit
                end
                st.ticks = 0
                return
            end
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

        if anchors.btn_troop_train_blue and r.tapAnchor("btn_troop_train_blue", { quiet = true, afterMs = delay + 750 }) then
            st.trainTapped = true
            st.trainVerifyTicks = 0
            st.ticks = 0
            r.resetStagnation()
            r.trace("quick_troops_train_tap", { visit = st.trainedThisVisit + 1 })
            return
        end

        local hasTopBackArrow = anchors.btn_top_left_back_arrow
            and r.exists("btn_top_left_back_arrow", { quiet = true })
        if not hasTopBackArrow and anchors.btn_building_radial_train
            and r.tapAnchor("btn_building_radial_train", { quiet = true, afterMs = delay + 650 }) then
            st.ticks = 0
            return
        end

        -- Unbuilt Barracks empty-plot `建造` CTA (e.g. `矛兵营` 1s build unlocked at Furnace Lv.9)
        if anchors.btn_build_bottom and r.tapAnchor("btn_build_bottom", { quiet = true, afterMs = delay + 750 }) then
            st.ticks = 0
            r.trace("quick_troops_build_barracks", {})
            return
        end

        for _, handName in ipairs({ "tutorial_hand_dl", "tutorial_hand_dr", "tutorial_hand_down", "tutorial_hand_ul" }) do
            if anchors[handName] and r.tapAnchor(handName, { quiet = true, afterMs = delay + 750 }) then
                st.ticks = 0
                r.trace("quick_troops_tutorial_hand", { anchor = handName })
                return
            end
        end

        if anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }) then
            st.ticks = st.ticks + 1
            if st.ticks < 2 then
                r.sleep(350)
                return
            end
            r.trace("quick_troops_barracks_no_btn", { trained = st.trainedThisVisit })
            st.exitReason = "barracks_no_btn"
            st.exitTicks = 0
            return sExit
        end

        st.ticks = st.ticks + 1
        -- After jumping to a Barracks with finished troops bubble, tap #1 collects troops & tap #2 opens radial!
        if (st.ticks == 1 or st.ticks == 2) and nav.isInCity(r, anchors) then
            r.tap(720, 1540, { attach = "center", label = "barracks_collect_or_select", afterMs = delay + 600 })
            return
        end
        if st.ticks >= 4 then
            st.exitReason = st.exitReason or "barracks_enter_timeout"
            st.exitTicks = 0
            return sExit
        end
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            if st.skipTopUnbuilt and not st.triedMarksmanFallback and not tracker.needResourceRefill then
                st.ticks = 0
                st.exitReason = nil
                return sQueue
            end
            if st.trainedThisVisit > 0 and st.trainedThisVisit < maxBarracks and not tracker.needResourceRefill and not st.shortageHit then
                st.ticks = 0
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
        furnaceUpgradeOpenCount = 0,
        onFurnaceUpgradeSheet = false,
        furnaceUpgradeSheetWait = 0,
        headerUpgradeSettleTicks = 0,
    }

    local PRE_QQ_PANS = {
        { name = "ne", x1 = 1100, y1 = 1040, x2 = 300, y2 = 2040 },
        { name = "se", x1 = 960, y1 = 2040, x2 = 440, y2 = 1040 },
        { name = "nw", x1 = 440, y1 = 1040, x2 = 960, y2 = 2040 },
        { name = "sw", x1 = 340, y1 = 2040, x2 = 1060, y2 = 1140 },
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
        st.justFinishedSpeedup = false
        st.jumpedViaQuickQueue = false
        st.jumpedBusyBuilder = false
        st.centeringFurnace = false
        st.furnaceCenterStage = 0
        st.furnaceCenterTicks = 0
        st.triedFurnaceFirst = false
        st.triedPreQqDirectTap = false
        st.triedTempBadge = false
        st.awaitingTempBadge = false
        st.tempBadgeWait = 0
        st.postFurnaceTapWait = 0
        st.triedPreQqCenter = false
        st.preQqPanSpec = nil
        st.clearedExitRadial = false
        st.furnaceUpgradeOpenCount = 0
        st.onFurnaceUpgradeSheet = false
        st.furnaceUpgradeSheetWait = 0
        st.headerUpgradeSettleTicks = 0
        st.quickQueueJumps = 0
        st.emptySpeedupCloses = 0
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
        return (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
            or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
    end

    local function hasFurnaceUi(r)
        local inFurnDrawer = isInFurnitureDrawer(r)
        local keys = {
            "modal_get_more_header",
            "modal_speedup_header",
            "btn_furnace_drawer_upgrade",
            "btn_upgrade_bottom_right_blue",
            "btn_furnace_speedup_bottom_right",
            "btn_building_alliance_help_bubble_city",
            "btn_building_alliance_help_bubble",
            "btn_prereq_goto_blue",
            "btn_prereq_goto_blue_720p",
            "btn_instant_finish_diamond_bottom",
            "icon_upgrade_cancel_red",
        }
        for i = 1, #keys do
            local k = keys[i]
            if (not inFurnDrawer or k ~= "btn_furnace_drawer_upgrade")
                and anchors[k] and r.exists(k, { quiet = true }) then
                return true
            end
        end
        return false
    end

    local function findBuildTutorialHand(r)
        for _, handName in ipairs({ "tutorial_hand_dl", "tutorial_hand_dr", "tutorial_hand_down", "tutorial_hand_ul" }) do
            if anchors[handName] then
                local px, py, m = r.find(handName, { quiet = true })
                if px and not (px > 1050 and py > 2150) then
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
            "btn_upgrade_bottom",
            "btn_building_header_upgrade",
        }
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
        local hasTopBackArrow = anchors.btn_top_left_back_arrow
            and r.exists("btn_top_left_back_arrow", { quiet = true })
        if not hasTopBackArrow and anchors.btn_building_radial_upgrade then
            local px, py, m = r.find("btn_building_radial_upgrade", { quiet = true })
            if px and not (tracker.isSameSpot("btn_building_radial_upgrade", px, py) and tracker.streak >= 2) then
                st.missTicks = 0
                st.jumpedViaQuickQueue = false
                st.jumpSettleTicks = 0
                tracker.tapMatch(r, anchors, "btn_building_radial_upgrade", px, py, m, delay + 550)
                r.trace(traceReason or "furnace_climb_radial_upgrade", { anchor = "btn_building_radial_upgrade" })
                return true
            end
        end
        for _, handName in ipairs({ "tutorial_hand_dl", "tutorial_hand_dr", "tutorial_hand_down", "tutorial_hand_ul" }) do
            if anchors[handName] then
                local px, py, m = r.find(handName, { quiet = true })
                -- Ignore tutorial hands pointing at the bottom-right HUD rail (e.g. Chief Orders `颁布领主指令` at x>1050, y>2150)
                -- so furnace/building upgrades are never hijacked out of City construction!
                local isBottomRightHudHand = px and py and px > 1050 and py > 2150
                if px and not isBottomRightHudHand and not (tracker.isSameSpot(handName, px, py) and tracker.streak >= 3) then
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

        local readyForFurnaceUi = (not st.centeringFurnace) or (st.furnaceCenterStage >= 2)
        local hasSimpleFurnaceDrawer = (not isInFurnitureDrawer(r))
            and anchors.btn_furnace_drawer_upgrade
            and r.exists("btn_furnace_drawer_upgrade", { quiet = true })
        if (readyForFurnaceUi and hasFurnaceUi(r)) or hasSimpleFurnaceDrawer then
            if hasSimpleFurnaceDrawer then
                tracker.cameraCenteredOnFurnace = true
            end
            st.centeringFurnace = false
            st.furnaceCenterStage = 0
            st.furnaceCenterTicks = 0
            st.postFurnaceTapWait = 0
            st.awaitingTempBadge = false
            st.tempBadgeWait = 0
            st.openPhase = 0
            st.missTicks = 0
            return sAct
        end

        if not st.centeringFurnace and hasAnyBuildUi(r) then
            st.centeringFurnace = false
            st.furnaceCenterStage = 0
            st.furnaceCenterTicks = 0
            st.postFurnaceTapWait = 0
            st.awaitingTempBadge = false
            st.tempBadgeWait = 0
            st.openPhase = 0
            st.missTicks = 0
            return sAct
        end

        -- Wave 56.18 (ISS-d1c7fb21): Absorb 1 tap-to-frame render-lag tick after tapping Great Furnace on 720p (`mumu2`)
        -- so `btn_furnace_drawer_upgrade` has time to slide up BEFORE running `clear_non_furnace_radial` or yielding!
        if st.postFurnaceTapWait > 0 then
            st.postFurnaceTapWait = st.postFurnaceTapWait - 1
            r.heartbeat("furnace_drawer_settle")
            r.sleep(550)
            return
        end

        -- Wave 56.18 (ISS-d1c7fb21): Handle `hud_temp_badge` -> `温度说明` modal BEFORE `centeringFurnace`/`isInCity`
        -- so slow modal pop-in NEVER races into `pan_ne` while `温度说明` is opening over City HUD!
        if st.awaitingTempBadge then
            if nav.tryTapSubscreenTutorialHand(r, tracker, anchors) then
                st.awaitingTempBadge = false
                st.tempBadgeWait = 0
                tracker.cameraCenteredOnFurnace = true
                r.trace("furnace_climb_temp_badge_tutorial_jump", {})
                return
            end
            if anchors.btn_temp_info_goto_furnace
                and not (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
                and r.tapAnchor("btn_temp_info_goto_furnace", { quiet = true, afterMs = delay + 750 }) then
                st.awaitingTempBadge = false
                st.tempBadgeWait = 0
                tracker.cameraCenteredOnFurnace = true
                tracker.cameraCenteredOnBuilding = false
                st.openPhase = 0
                r.resetStagnation()
                r.trace("furnace_climb_temp_info_goto_furnace", {})
                return
            end
            if nav.isInCity(r, anchors) and st.tempBadgeWait < 1 then
                st.tempBadgeWait = st.tempBadgeWait + 1
                r.heartbeat("temp_badge_modal_settle")
                r.sleep(550)
                return
            end
            st.awaitingTempBadge = false
            st.tempBadgeWait = 0
            if not nav.isInCity(r, anchors) then
                r.trace("furnace_climb_temp_badge_dismiss_modal", {})
                nav.tryBackOrClose(r, tracker, { anchors = anchors })
                return
            end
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
            if anchors.hero_recruit_screen_marker and r.exists("hero_recruit_screen_marker", { quiet = true }) then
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
                if nav.isInCity(r, anchors) then
                    st.furnaceCenterStage = 2
                    st.furnaceCenterTicks = 0
                    r.trace("furnace_climb_pan_se", { attempt = 1 })
                    r.swipe(860, 2050, 560, 1100, 450, { attach = "center", label = "pan_se_to_furnace", afterMs = delay + 450 })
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
                    -- Stage 3: Wave 56.6 (ISS-0229e229) — In Pre-QQ mode, pan along cycling recovery vector (starting NE
                    -- to pull SW-fog-trapped cameras back onto the city!); in QQ mode keep proven SW correction.
                    st.furnaceCenterStage = 4
                    st.furnaceCenterTicks = 0
                    local pan = st.preQqPanSpec
                    if pan then
                        r.trace("furnace_climb_pan_" .. pan.name, { attempt = 1, preQq = true })
                        r.swipe(pan.x1, pan.y1, pan.x2, pan.y2, 600, { attach = "center", label = "pan_" .. pan.name .. "_to_furnace", afterMs = delay + 600 })
                    else
                        r.trace("furnace_climb_pan_sw", { attempt = 2 })
                        r.swipe(460, 2050, 960, 1280, 450, { attach = "center", label = "pan_sw_to_furnace", afterMs = delay + 450 })
                    end
                    return
                end
            elseif st.furnaceCenterStage == 4 then
                if nav.isInCity(r, anchors) then
                    if tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_open_direct_guide") then
                        st.centeringFurnace = false
                        st.furnaceCenterStage = 0
                        st.furnaceCenterTicks = 0
                        st.openPhase = 0
                        return sAct
                    end
                    st.furnaceCenterStage = st.preQqPanSpec and 5 or 7
                    st.furnaceCenterTicks = 0
                    st.postFurnaceTapWait = 1
                    r.trace("furnace_climb_tap_furnace_direct", { attempt = 2 })
                    r.tap(720, 1520, { attach = "center", label = "tap_great_furnace_sw_retry", afterMs = delay + 750 })
                    return
                end
            elseif st.furnaceCenterStage == 5 and st.preQqPanSpec then
                if nav.isInCity(r, anchors) then
                    local pan = st.preQqPanSpec
                    st.furnaceCenterStage = 6
                    st.furnaceCenterTicks = 0
                    r.resetStagnation()
                    r.trace("furnace_climb_pan_" .. pan.name, { attempt = 2, preQq = true })
                    r.swipe(pan.x1, pan.y1, pan.x2, pan.y2, 600, { attach = "center", label = "pan_" .. pan.name .. "_to_furnace_2", afterMs = delay + 600 })
                    return
                end
            elseif st.furnaceCenterStage == 6 and st.preQqPanSpec then
                -- Wave 56.41 (ISS-5f5bbe6a): Strictly cap Pre-QQ recenter swipes at <= 2 and yield cleanly
                -- (`furnace_not_centered_yield`) instead of looping snow taps into `ineffective_tap streak=6`!
                if nav.isInCity(r, anchors) and tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_open_direct_guide") then
                    st.centeringFurnace = false
                    st.furnaceCenterStage = 0
                    st.furnaceCenterTicks = 0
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
                if type(onBusy) == "function" then
                    onBusy()
                end
                return finish(r, "furnace_not_centered_yield")
            else
                -- Could not open Great Furnace drawer directly -> clear accidental radial & fall back cleanly
                st.centeringFurnace = false
                st.furnaceCenterStage = 0
                st.furnaceCenterTicks = 0
                st.preQqPanSpec = nil
                tracker.cameraCenteredOnFurnace = false
                r.trace("furnace_climb_direct_fallback", {})
                if nav.isInCity(r, anchors) and (hasAnyBuildUi(r) or not nav.hasQuickQueueTab(r, anchors)) then
                    r.tap(640, 520, { attach = "top", label = "clear_non_furnace_radial", afterMs = delay + 350 })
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
                r.trace("furnace_climb_recenter_timeout_fallback", {})
            else
                r.sleep(400)
            end
            return
        end

        -- Left Quick-Queue Drawer open: switch to `城镇` tab, jump deterministically via Builder 1 (`队列1`)!
        -- NEVER tap `队列2 购买队列` (paid/diamond queue!).
        if nav.isQuickQueueOpen(r, anchors) then
            if anchors.quick_queue_tab_city_inactive
                and r.tapAnchor("quick_queue_tab_city_inactive", { quiet = true, afterMs = delay + 450 }) then
                r.trace("furnace_climb_qq_switch_city", {})
                return
            end
            if anchors.quick_queue_tab_city_active and r.exists("quick_queue_tab_city_active", { quiet = true }) then
                local b1IdleKey = (anchors.quick_queue_builder1_idle_go
                        and r.exists("quick_queue_builder1_idle_go", { quiet = true }) and "quick_queue_builder1_idle_go")
                    or (anchors.quick_queue_builder1_idle_go_16x9
                        and r.exists("quick_queue_builder1_idle_go_16x9", { quiet = true }) and "quick_queue_builder1_idle_go_16x9")
                    or nil
                if b1IdleKey then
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
                        tracker.furnaceBusyWaitingSpeedup = true
                        r.trace("furnace_climb_speedup_empty_yield", {
                            reason = "qq_idle_jump_cap",
                            jumps = st.quickQueueJumps or 0,
                            closes = st.emptySpeedupCloses or 0,
                        })
                        if type(onBusy) == "function" then
                            onBusy()
                        end
                        return finish(r, "furnace_climb_speedup_empty_yield")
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
                -- Builder 1 has NO red dot -> actively constructing! Jump once if free speedups/help may exist.
                if not tracker.speedupsExhausted and not st.jumpedBusyBuilder then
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
                end
                nav.closeQuickQueue(r, anchors, delay + 300)
                tracker.furnaceBusyWaitingSpeedup = true
                if type(onBusy) == "function" then
                    onBusy()
                end
                return finish(r, "quick_queue_builder1_busy")
            end
            st.openPhase = st.openPhase + 1
            if st.openPhase >= 4 then
                nav.closeQuickQueue(r, anchors, delay + 300)
                return finish(r, "quick_queue_tab_timeout")
            end
            return
        end

        if not nav.isInCity(r, anchors) then
            local openedWrongScreen = st.openPhase >= 1
            if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                if openedWrongScreen then
                    tracker.cameraCenteredOnFurnace = false
                    tracker.cameraCenteredOnBuilding = false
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
                    if type(onBusy) == "function" then
                        onBusy()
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
        if st.triedFurnaceFirst and st.openPhase <= 2 then
            -- After panning City camera, translucent Quick-Queue tab background may shift or a non-Furnace radial may linger;
            -- tap known left-edge Quick-Queue tab directly (we already confirmed Quick-Queue exists in this visit!).
            r.trace("furnace_climb_qq_direct_fallback_tap", { phase = st.openPhase })
            r.tap(24, 1495, { attach = "left", label = "qq_edge_fallback_tap", afterMs = delay + 650 })
            return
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

        -- Wave 56.41 (ISS-5f5bbe6a): On Pre-QQ accounts (< Lv.7), ALWAYS tap the top-center temperature badge
        -- (`hud_temp_badge` / `hud_temp_badge_frost` / `hud_temp_badge_blizzard`) BEFORE swiping snowfield!
        -- Opens `温度说明` -> `btn_temp_info_goto_furnace` (`>>`) to deterministically center Great Furnace in 1 tap!
        if not st.triedTempBadge and not nav.hasQuickQueueTab(r, anchors) then
            local tempAnchor = nil
            if anchors.hud_temp_badge and r.exists("hud_temp_badge", { quiet = true }) then
                tempAnchor = "hud_temp_badge"
            elseif anchors.hud_temp_badge_frost and r.exists("hud_temp_badge_frost", { quiet = true }) then
                tempAnchor = "hud_temp_badge_frost"
            elseif anchors.hud_temp_badge_blizzard and r.exists("hud_temp_badge_blizzard", { quiet = true }) then
                tempAnchor = "hud_temp_badge_blizzard"
            end
            if tempAnchor and r.tapAnchor(tempAnchor, { quiet = true, afterMs = delay + 650 }) then
                st.triedTempBadge = true
                st.awaitingTempBadge = true
                st.tempBadgeWait = 0
                st.openPhase = 0
                r.resetStagnation()
                r.trace("furnace_climb_tap_temp_badge", { anchor = tempAnchor })
                return
            end
            st.triedTempBadge = true
        end

        -- Wave 56.18 (ISS-d1c7fb21): If temp badge missed and cached center didn't already probe, try 1 direct center tap.
        if not st.triedPreQqDirectTap and not tracker.cameraCenteredOnFurnace and not nav.hasQuickQueueTab(r, anchors) then
            st.triedPreQqDirectTap = true
            st.postFurnaceTapWait = 1
            r.trace("furnace_climb_pre_qq_direct_tap", {})
            r.tap(720, 1400, { attach = "center", label = "tap_great_furnace_preqq_direct", afterMs = delay + 750 })
            return
        end

        -- Step 2 (bounded 1 attempt per visit): if direct center tap + temp badge didn't open the Great Furnace drawer,
        -- execute cycling Pre-QQ recovery pan (NE -> SE -> NW -> SW) IMMEDIATELY on this tick (0 idle ticks, advancing
        -- straight to stage 4 to tap the newly centered Furnace instead of re-tapping the already-failed center!).
        if not st.triedPreQqCenter and not nav.hasQuickQueueTab(r, anchors) then
            local panIdx = (tonumber(_G.GM_PRE_QQ_PAN_IDX) or 0) % #PRE_QQ_PANS
            _G.GM_PRE_QQ_PAN_IDX = (panIdx + 1) % #PRE_QQ_PANS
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
            r.swipe(pan.x1, pan.y1, pan.x2, pan.y2, 600, { attach = "center", label = "pan_" .. pan.name .. "_to_furnace", afterMs = delay + 600 })
            return
        end

        tracker.cameraCenteredOnFurnace = false
        tracker.cameraCenteredOnBuilding = false
        if type(onBusy) == "function" then
            onBusy()
        end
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
                    if type(onBusy) == "function" then
                        onBusy()
                    end
                    st.exitTicks = 0
                    return sExit
                end
                return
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
        --     Checks BOTH city-map scale (`btn_building_alliance_help_bubble_city`) and zoomed sheet bubble!
        for _, helpBubble in ipairs({ "btn_building_alliance_help_bubble_city", "btn_building_alliance_help_bubble" }) do
            if anchors[helpBubble] then
                local px, py, m = r.find(helpBubble, { quiet = true })
                if px and not (tracker.isSameSpot(helpBubble, px, py) and tracker.streak >= 2) then
                    tracker.tapMatch(r, anchors, helpBubble, px, py, m, delay + 450)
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
            if not tracker.speedupsExhausted and not st.speedupOpened
                and ((anchors.btn_furnace_speedup_bottom_right and r.tapAnchor("btn_furnace_speedup_bottom_right", { quiet = true, afterMs = delay + 550 }))
                    or (anchors.btn_furnace_speedup_left_half and r.tapAnchor("btn_furnace_speedup_left_half", { quiet = true, afterMs = delay + 550 }))) then
                st.speedupOpened = true
                st.missTicks = 0
                tracker.resetStreak()
                r.trace("furnace_climb_open_speedup", {})
                return
            end
            r.trace("furnace_climb_queue_busy", { exhausted = tracker.speedupsExhausted == true })
            tracker.furnaceBusyWaitingSpeedup = true
            if type(onBusy) == "function" then
                onBusy()
            end
            st.exitTicks = 0
            return sExit
        end

        -- 2b. Standalone bottom-right `加速` button on Furnace/building sheet when speedups remain
        if not tracker.speedupsExhausted and not st.speedupOpened
            and anchors.btn_furnace_speedup_bottom_right
            and r.tapAnchor("btn_furnace_speedup_bottom_right", { quiet = true, afterMs = delay + 550 }) then
            st.speedupOpened = true
            st.missTicks = 0
            tracker.resetStreak()
            r.trace("furnace_climb_open_speedup_sheet", {})
            return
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
        -- Wave 56.8 (ISS-ae02827f): Deterministic breaker if `btn_furnace_drawer_upgrade` is about to reopen >=2x
        -- without any upgrade/prereq/speedup progress on the Furnace Upgrade Sheet!
        local furnaceSheetSettling = tonumber(tracker._furnaceSheetSettleRound) ~= nil
            and (tracker.totalRounds or 0) <= (tonumber(tracker._furnaceSheetSettleRound) + 1)
        local willReopenFurnaceDrawer = (not wasModalUpgrade) and (not wasPrereqGoto)
            and (not isInFurnitureDrawer(r))
            and (not furnaceSheetSettling)
            and anchors.btn_furnace_drawer_upgrade
            and r.exists("btn_furnace_drawer_upgrade", { quiet = true })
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
            if tracker.lastCityOpsAction == "progress" then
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
                st.triedFurnaceFirst = false
                tracker.cameraCenteredOnBuilding = true
                if wasPrereqGoto then
                    tracker.cameraCenteredOnFurnace = false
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
        local ctaList = { "btn_build_bottom", "btn_upgrade_bottom" }
        if inFurnDrawer and not onFurnaceBackSheet then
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
                    if ctaName == "btn_building_header_upgrade" then
                        st.headerUpgradeSettleTicks = 1
                    else
                        st.headerUpgradeSettleTicks = 0
                    end
                    tracker.cameraCenteredOnBuilding = true
                    tracker.tapMatch(r, anchors, ctaName, px, py, m, delay + (ctaName == "btn_building_header_upgrade" and 950 or 550))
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

        -- ISS-34729fc0 fix: on a building furniture drawer (`家具`/`幸存者`), strictly cap furniture CTA taps
        -- (max 3 per visit) and exit cleanly to `sExit` + cooldown once capped/maxed/unresponsive!
        if st.furnitureDrawerTaps < 3 then
            for _, furnCta in ipairs({
                "btn_furniture_upgrade_blue",
                "btn_furniture_build_blue",
                "btn_furniture_next_blue",
            }) do
                if anchors[furnCta] then
                    local px, py, m = r.find(furnCta, { quiet = true })
                    if px and not (tracker.isSameSpot(furnCta, px, py) and tracker.streak >= 2) then
                        st.furnitureDrawerTaps = st.furnitureDrawerTaps + 1
                        st.missTicks = 0
                        st.recoveryTries = 0
                        st.speedupOpened = false
                        st.justFinishedSpeedup = false
                        st.justStartedPrereqBuild = true
                        st.triedFurnaceFirst = false
                        st.jumpedViaQuickQueue = false
                        tracker.cameraCenteredOnBuilding = true
                        tracker.tapMatch(r, anchors, furnCta, px, py, m, delay + 550)
                        r.trace("furnace_climb_cta", { anchor = furnCta, furnitureTaps = st.furnitureDrawerTaps })
                        return
                    end
                end
            end
        end

        if inFurnDrawer then
            r.trace("furnace_climb_furniture_drawer_exit", { furnitureTaps = st.furnitureDrawerTaps })
            if type(onBusy) == "function" then
                onBusy()
            end
            st.exitTicks = 0
            st.exitLoops = 0
            return sExit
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
            st.justStartedPrereqBuild = false
            st.justFinishedSpeedup = false
            st.jumpedViaQuickQueue = false
            st.jumpSettleTicks = 0
            st.missTicks = 0
            r.trace("furnace_climb_select_building", { reason = reason, tapY = tapY })
            r.tap(720, tapY, { attach = "center", label = reason, afterMs = delay + 550 })
            return
        end

        -- 7. Returned to Clean City HUD -> re-open via Quick-Queue to climb next level (bounded against empty-speedup loops!)
        if nav.isInCity(r, anchors) then
            st.furnitureDrawerTaps = 0
            st.recoveryTries = 0
            st.missTicks = st.missTicks + 1
            if st.missTicks >= 2 then
                local upgradesDelta = (summary and (summary.cityUpgradesStarted or 0) or 0) - (st.startCityUpgrades or 0)
                if upgradesDelta <= 0 and ((st.emptySpeedupCloses or 0) >= 1 or (st.quickQueueJumps or 0) >= 2) then
                    tracker.furnaceBusyWaitingSpeedup = true
                    r.trace("furnace_climb_speedup_empty_yield", {
                        reason = "reopen_suppressed",
                        jumps = st.quickQueueJumps or 0,
                        closes = st.emptySpeedupCloses or 0,
                    })
                    if type(onBusy) == "function" then
                        onBusy()
                    end
                    return finish(r, "furnace_climb_speedup_empty_yield")
                end
                st.missTicks = 0
                st.openPhase = 0
                st.speedupOpened = false
                r.trace("furnace_climb_loop_reopen", { steps = st.steps })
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
                    tracker.furnaceBusyWaitingSpeedup = true
                    r.trace("furnace_climb_speedup_empty_yield", {
                        reason = "close_speedup_modal",
                        jumps = st.quickQueueJumps or 0,
                        closes = st.emptySpeedupCloses,
                    })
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
                r.tap(640, 520, { attach = "top", label = "furnace_exit_clear_radial", afterMs = delay + 350 })
                return
            end
            local doneReason = tracker.furnaceResourcesExhausted and "resources_exhausted"
                or (tracker.furnaceUpgradeSheetNoAction and "furnace_upgrade_sheet_no_action" or "exited_to_city")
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
function M.registerWorldGatherFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "world_gather"
    local nextState = opts.nextState
    local summary = opts.summary
    local onEmptyVisit = opts.onEmptyVisit
    local onQueueFull = opts.onQueueFull
    local maxMarches = tonumber(opts.maxMarches) or 4
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sSearch = prefix .. "_search"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local RESOURCE_TABS = {
        "world_search_tab_coal",
        "world_search_tab_wood",
        "world_search_tab_meat",
        "world_search_tab_iron",
    }

    local SHORTAGE_TAB_MAP = {
        coal = "world_search_tab_coal",
        wood = "world_search_tab_wood",
        meat = "world_search_tab_meat",
        iron = "world_search_tab_iron",
    }

    local st = {
        enterTicks = 0,
        worldNoBtnTicks = 0,
        worldSwitches = 0,
        worldTapWaitTicks = 0,
        magnifierFallbackTapped = false,
        swipedTabs = false,
        swipeTries = 0,
        tabOccludedTicks = 0,
        resourceSelected = false,
        selectedTab = nil,
        selectedPrioritized = false,
        searched = false,
        searchTicks = 0,
        gatherTapped = false,
        actTicks = 0,
        dispatchedInVisit = 0,
        exitTicks = 0,
        exitLoops = 0,
        cityReturnSettleTicks = 0,
        dismissTries = 0,
        exitReason = nil,
    }

    local function resetPerMarch()
        st.swipedTabs = false
        st.swipeTries = 0
        st.tabOccludedTicks = 0
        st.resourceSelected = false
        st.selectedTab = nil
        st.selectedPrioritized = false
        st.searched = false
        st.searchTicks = 0
        st.gatherTapped = false
        st.actTicks = 0
        st.enterTicks = 0
        st.worldNoBtnTicks = 0
        st.worldTapWaitTicks = 0
        st.magnifierFallbackTapped = false
    end

    local function resetFlow()
        resetPerMarch()
        st.worldSwitches = 0
        st.dispatchedInVisit = 0
        st.exitTicks = 0
        st.exitLoops = 0
        st.cityReturnSettleTicks = 0
        st.dismissTries = 0
        st.exitReason = nil
        tracker.inWildernessEntry = false
        tracker.wildernessModalJustClosed = false
    end

    local function isOnBarracksScreen(r)
        return (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
            or (anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
            or (anchors.btn_troop_train_blue and r.exists("btn_troop_train_blue", { quiet = true }))
            or false
    end

    local function finishFlow(r, reason)
        local isWildernessLocked = reason == "wilderness_locked"
            or st.exitReason == "wilderness_locked"
            or tracker.wildernessLocked == true
            or (type(_G.GM_WILDERNESS_LOCKED_UNTIL_TS) == "number" and os.time() < _G.GM_WILDERNESS_LOCKED_UNTIL_TS)
        local finalReason = (st.dispatchedInVisit == 0 and isWildernessLocked and "wilderness_locked")
            or st.exitReason
            or reason
            or "complete"
        local isLegitBusy = isWildernessLocked or finalReason == "queue_full" or finalReason == "queue_busy"
        local wasEmpty = (st.dispatchedInVisit == 0 and not isLegitBusy)
        r.trace("world_gather_done", { reason = finalReason, dispatched = st.dispatchedInVisit })
        if wasEmpty and type(onEmptyVisit) == "function" then
            onEmptyVisit(r, finalReason)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed(finalReason or "world_gather_complete")
    end

    rt.state(sEnter, function(r)
        local wildernessLocked = tracker.wildernessLocked
            or (type(_G.GM_WILDERNESS_LOCKED_UNTIL_TS) == "number" and os.time() < _G.GM_WILDERNESS_LOCKED_UNTIL_TS)
        if wildernessLocked then
            tracker.inWildernessEntry = false
            if nav.isInCity(r, anchors) then
                return finishFlow(r, "wilderness_locked")
            end
            st.exitTicks = 0
            return sExit
        end

        if st.dispatchedInVisit >= maxMarches then
            st.exitTicks = 0
            return sExit
        end

        -- Wave 56.32 (ISS-fa55e28e / 047b Barracks FP): NEVER let `btn_world_gather_deploy_blue` false-match
        -- Barracks `训练` (`barracks_screen_marker` / `btn_instant_finish_diamond_bottom` / `btn_train_blue`)!
        if (anchors.btn_world_gather_blue and r.exists("btn_world_gather_blue", { quiet = true }))
            or (not isOnBarracksScreen(r)
                and anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true })
                and ((anchors.btn_world_gather_deploy_blue and r.exists("btn_world_gather_deploy_blue", { quiet = true }))
                    or (anchors.btn_world_march_deploy_blue and r.exists("btn_world_march_deploy_blue", { quiet = true })))) then
            tracker.inWildernessEntry = false
            tracker.lastWorldSwitchTs = nil
            st.actTicks = 0
            return sAct
        end

        if anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }) then
            tracker.inWildernessEntry = false
            tracker.lastWorldSwitchTs = nil
            st.searchTicks = 0
            return sSearch
        end

        for _, magAnchor in ipairs({ "world_btn_search_magnifier", "world_btn_search_magnifier_day" }) do
            if anchors[magAnchor]
                and r.tapAnchor(magAnchor, { quiet = true, afterMs = delay + 750 }) then
                tracker.inWildernessEntry = false
                tracker.lastWorldSwitchTs = nil
                st.enterTicks = 0
                st.searchTicks = 0
                r.trace("world_gather_open_search", { marchIndex = st.dispatchedInVisit + 1, anchor = magAnchor })
                return sSearch
            end
        end

        if nav.isInCity(r, anchors) and anchors.hud_world_btn then
            -- Wave 56.22 (ISS-3baadf30): On slow 720p emulators (`mumu2`), tapping `hud_world_btn` can take ~2-3s
            -- before `modal_wilderness_explore_close_x` (or World Map transition) renders. Wait up to 2 settle ticks
            -- BEFORE retrying or exiting while keeping `tracker.inWildernessEntry=true` so the lock modal is never missed!
            if st.worldSwitches >= 1 and st.worldTapWaitTicks < 2 then
                st.worldTapWaitTicks = st.worldTapWaitTicks + 1
                r.heartbeat("world_gather_world_tap_settle")
                r.sleep(650)
                return
            end
            -- Wave 56.32 (5d0c): Allow up to 3 world switch attempts so a transient exit-dialog/drawer popup
            -- intercepted by global recovery does not prematurely exhaust `worldSwitches`!
            if st.worldSwitches < 3
                and r.tapAnchor("hud_world_btn", { quiet = true, afterMs = delay + 1450 }) then
                tracker.inWildernessEntry = true
                tracker.lastWorldSwitchTs = os.time()
                st.worldSwitches = st.worldSwitches + 1
                st.worldTapWaitTicks = 0
                st.enterTicks = 0
                r.trace("world_gather_switch_world", { attempt = st.worldSwitches })
                return
            end
            tracker.inWildernessEntry = false
            st.exitTicks = 0
            return sExit
        end

        st.enterTicks = st.enterTicks + 1
        if anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }) then
            tracker.inWildernessEntry = false
            tracker.lastWorldSwitchTs = nil
            -- Wave 56.26 (ISS-9b3477ae): If on verified World Map (`hud_city_btn`) and storm/dusk tint shifts the
            -- semi-transparent `🔍` circle between night/day anchors, try a single verified `bottom_left` tap on `🔍`!
            if not st.magnifierFallbackTapped then
                st.magnifierFallbackTapped = true
                st.searchTicks = 0
                r.tap(90, 2390, { attach = "bottom_left", label = "world_search_magnifier_fallback", afterMs = delay + 750 })
                r.trace("world_gather_open_search", { marchIndex = st.dispatchedInVisit + 1, anchor = "magnifier_bottom_left_fallback" })
                return sSearch
            end
            st.worldNoBtnTicks = st.worldNoBtnTicks + 1
            if st.worldNoBtnTicks >= 2 then
                st.exitTicks = 0
                return sExit
            end
            r.sleep(350)
            return
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors, inWorldEntry = st.worldSwitches >= 1 }) then
            if tracker.wildernessModalJustClosed or tracker.wildernessLocked then
                tracker.wildernessModalJustClosed = false
                tracker.inWildernessEntry = false
                st.exitReason = "wilderness_locked"
                st.exitTicks = 0
                return sExit
            end
            return
        end

        local maxEnterTicks = st.worldSwitches >= 1 and 10 or 5
        if st.enterTicks >= maxEnterTicks then
            tracker.inWildernessEntry = false
            st.exitTicks = 0
            return sExit
        end
        if st.worldSwitches >= 1 then
            if st.enterTicks == 3 or st.enterTicks == 6 then
                r.heartbeat("world_gather_world_transition")
            end
            r.sleep(450)
        end
    end)

    rt.state(sSearch, function(r)
        if anchors.btn_world_gather_blue and r.exists("btn_world_gather_blue", { quiet = true }) then
            st.actTicks = 0
            return sAct
        end

        if anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }) then
            -- Wave 56.29 (ISS-cb46ce65): Persist BOTH 4-way rotation (`_G.GM_GATHER_ROTATION`) AND detected shortage
            -- priority (`_G.GM_LAST_SHORTAGE_RESOURCE`, valid 30m) across slices so 1-march accounts rotate evenly
            -- across coal/wood/meat/iron AND immediately target bottleneck resources (e.g. Iron for Furnace Lv.8->9)!
            local persistedShortage = (type(_G.GM_LAST_SHORTAGE_RESOURCE) == "string"
                and type(_G.GM_LAST_SHORTAGE_TS) == "number"
                and (os.time() - _G.GM_LAST_SHORTAGE_TS) <= 1800) and _G.GM_LAST_SHORTAGE_RESOURCE or nil
            local shortageRes = tracker.lastShortageResource or persistedShortage
            local preferredTab = nil
            if st.dispatchedInVisit == 0 and type(shortageRes) == "string" then
                preferredTab = SHORTAGE_TAB_MAP[shortageRes]
            end
            local curRot = tonumber(_G.GM_GATHER_ROTATION) or tonumber(tracker.gatherRotation) or 0
            tracker.gatherRotation = curRot
            local rot = curRot % #RESOURCE_TABS
            local orderedTabs = {}
            if preferredTab then
                orderedTabs[#orderedTabs + 1] = preferredTab
            end
            for offset = 0, #RESOURCE_TABS - 1 do
                local tabKey = RESOURCE_TABS[((rot + offset) % #RESOURCE_TABS) + 1]
                if tabKey ~= preferredTab then
                    orderedTabs[#orderedTabs + 1] = tabKey
                end
            end

            local targetTab = orderedTabs[1]
            local targetVisible = targetTab and anchors[targetTab] and r.exists(targetTab, { quiet = true })
            local anyTabVisible = targetVisible
            if not anyTabVisible then
                for i = 1, #RESOURCE_TABS do
                    local tk = RESOURCE_TABS[i]
                    if anchors[tk] and r.exists(tk, { quiet = true }) then
                        anyTabVisible = true
                        break
                    end
                end
            end
            -- Wave 56.32 (ISS-fa55e28e): On a clean World Search drawer, `world_search_tab_meat` (unswiped) or all
            -- 4 tabs (swiped) ALWAYS match at score=1.00 across 720p/1440p. When `btn_world_search_blue` is visible
            -- yet ZERO resource tabs match, the 6-10s `已开启精简模式` white toast (`y=850..960`) is occluding the
            -- strip! Wait up to 6 ticks (`world_gather_toast_wait`, 900ms each) BEFORE swiping or tapping `搜索`!
            if not anyTabVisible and st.tabOccludedTicks < 6 then
                st.tabOccludedTicks = st.tabOccludedTicks + 1
                st.searchTicks = 0
                r.heartbeat("world_gather_toast_wait")
                r.sleep(900)
                return
            end
            -- Wave 56.26 / 56.32: Swipe whenever `not targetVisible` (up to 2 attempts if slow-720p drag settled short),
            -- anchored to `"bottom"` (`y=2420` -> `y=890` on 720p) with `600ms` drag.
            if not targetVisible and st.swipeTries < 2 then
                st.swipedTabs = true
                st.swipeTries = st.swipeTries + 1
                st.searchTicks = 0
                r.swipe(1100, 2420, 200, 2420, 600, { attach = "bottom" })
                r.sleep(750)
                r.trace("world_gather_swipe_resources", {
                    target = targetTab or "",
                    preferred = preferredTab or "",
                    attempt = st.swipeTries,
                })
                return
            end

            if not st.resourceSelected then
                for i = 1, #orderedTabs do
                    local tabKey = orderedTabs[i]
                    if anchors[tabKey] and r.tapAnchor(tabKey, { quiet = true, afterMs = delay + 550 }) then
                        st.resourceSelected = true
                        st.selectedTab = tabKey
                        st.selectedPrioritized = (tabKey == preferredTab)
                        st.searchTicks = 0
                        r.trace("world_gather_select_resource", {
                            tab = tabKey,
                            prioritized = st.selectedPrioritized,
                            rotation = curRot,
                        })
                        return
                    end
                end
                st.resourceSelected = true
            end

            if not st.searched
                and r.tapAnchor("btn_world_search_blue", { quiet = true, afterMs = delay + 1250 }) then
                st.searched = true
                st.actTicks = 0
                r.trace("world_gather_search_submit", { marchIndex = st.dispatchedInVisit + 1 })
                return sAct
            end
        end

        -- Wave 56.32: Allow >= 6 ticks (`450ms` sleep) for slow-720p World Search drawer to open!
        st.searchTicks = st.searchTicks + 1
        if st.searchTicks >= 6 then
            st.exitTicks = 0
            return sExit
        end
        r.sleep(450)
    end)

    rt.state(sAct, function(r)
        if tracker.marchQueueFull then
            tracker.marchQueueFull = false
            local fullSec = 180
            _G.GM_MARCH_QUEUE_FULL_UNTIL_TS = os.time() + fullSec
            st.exitReason = "queue_full"
            if type(onQueueFull) == "function" then
                onQueueFull(r, fullSec, "queue_full")
            end
            r.trace("world_gather_queue_full_dismissed", { dispatched = st.dispatchedInVisit, cooldownSec = fullSec })
            st.exitTicks = 0
            return sExit
        end
        -- Strictly ZERO-DIAMOND guard: abort cleanly if any shortage/diamond popup appears
        if (anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }))
            or (not nav.isOnCityOrWorldHud(r, anchors)
                and anchors.modal_shortage_close_x and r.exists("modal_shortage_close_x", { quiet = true }))
            or (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true })) then
            nav.tryBackOrClose(r, tracker, { anchors = anchors })
            r.trace("world_gather_zero_diamond_abort", { dispatched = st.dispatchedInVisit })
            st.exitTicks = 0
            return sExit
        end

        -- 1. March Deploy screen (`出征` blue button ONLY — strictly excluded on Barracks `训练` screen!)
        if not isOnBarracksScreen(r)
            and anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }) then
            for _, deployAnchor in ipairs({ "btn_world_gather_deploy_blue", "btn_world_march_deploy_blue" }) do
                if anchors[deployAnchor] then
                    local px, py, m = r.find(deployAnchor, { quiet = true })
                    if px and not (tracker.isSameSpot(deployAnchor, px, py) and tracker.streak >= 2) then
                        r.resetStagnation()
                        tracker.tapMatch(r, anchors, deployAnchor, px, py, m, delay + 1100)
                        local nextRot = (tonumber(_G.GM_GATHER_ROTATION) or tonumber(tracker.gatherRotation) or 0) + 1
                        tracker.gatherRotation = nextRot
                        _G.GM_GATHER_ROTATION = nextRot
                        if st.selectedPrioritized then
                            tracker.lastShortageResource = nil
                            _G.GM_LAST_SHORTAGE_RESOURCE = nil
                            _G.GM_LAST_SHORTAGE_TS = nil
                        end
                        st.dispatchedInVisit = st.dispatchedInVisit + 1
                        if summary then
                            summary.gatherDispatched = (summary.gatherDispatched or 0) + 1
                            summary.worldMarchesSent = (summary.worldMarchesSent or 0) + 1
                        end
                        r.trace("world_gather_dispatched", {
                            anchor = deployAnchor,
                            tab = st.selectedTab or "",
                            prioritized = st.selectedPrioritized == true,
                            count = summary and summary.gatherDispatched or st.dispatchedInVisit,
                            visitMarch = st.dispatchedInVisit,
                            rotation = nextRot,
                        })
                        if st.dispatchedInVisit < maxMarches then
                            resetPerMarch()
                            return sEnter
                        end
                        st.exitTicks = 0
                        return sExit
                    end
                end
            end
        end

        -- 2. Resource Mine Card (`采集` blue button ONLY)
        if not st.gatherTapped and anchors.btn_world_gather_blue then
            local px, py, m = r.find("btn_world_gather_blue", { quiet = true })
            if px then
                r.resetStagnation()
                st.gatherTapped = true
                st.actTicks = 0
                tracker.tapMatch(r, anchors, "btn_world_gather_blue", px, py, m, delay + 950)
                r.trace("world_gather_tap_card", { marchIndex = st.dispatchedInVisit + 1 })
                return
            end
        end

        st.actTicks = st.actTicks + 1
        if st.gatherTapped and st.actTicks >= 2 then
            local fullSec = 180
            _G.GM_MARCH_QUEUE_FULL_UNTIL_TS = os.time() + fullSec
            st.exitReason = "queue_busy"
            if type(onQueueFull) == "function" then
                onQueueFull(r, fullSec, "queue_busy")
            end
            r.trace("world_gather_queue_busy", { dispatched = st.dispatchedInVisit, cooldownSec = fullSec })
            st.exitTicks = 0
            return sExit
        end
        if st.actTicks >= 6 then
            st.exitTicks = 0
            return sExit
        end
        r.sleep(450)
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            return finishFlow(r, st.exitReason or "world_gather_complete")
        end

        -- Wave 56.32 (ISS-fa55e28e): Slow 720p (`mumu2`) needs ~3 ticks to dismiss World Search + ~8 ticks for
        -- World->City cloud wipe (`4444`/`7626`/`e5bd` cut off mid-cloud-wipe at exitLoops>=10!). Raise cap to 18!
        st.exitLoops = st.exitLoops + 1
        if st.exitLoops >= 18 then
            return finishFlow(r, st.exitReason or "world_gather_exit_cap")
        end

        -- Wave 56.27 (ISS-c4e4141e): NEVER tap left-edge `(180,720)` on World Map (hits `+ 增加行军队列` HUD
        -- and oscillates `modal_march_queue_full_header`!). Use safe upper-center open snow `(720,620,top)`
        -- matching `common_nav.lua:1699` on try 1, escalating to zero-spend `r.key("back")` on try 2!
        if st.dismissTries < 2
            and not (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
            and ((anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))
                or (anchors.btn_world_gather_blue and r.exists("btn_world_gather_blue", { quiet = true }))) then
            st.dismissTries = st.dismissTries + 1
            if st.dismissTries == 1 then
                r.tap(720, 620, { attach = "top", label = "world_gather_dismiss_overlay", afterMs = delay + 450 })
            else
                r.key("back", { afterMs = delay + 500 })
            end
            st.exitTicks = 0
            return
        end

        if anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }) then
            if st.cityReturnSettleTicks > 0 then
                st.cityReturnSettleTicks = st.cityReturnSettleTicks - 1
                r.heartbeat("world_gather_city_return_settle")
                r.sleep(600)
                return
            end
            if r.tapAnchor("hud_city_btn", { quiet = true, afterMs = delay + 1450 }) then
                -- Wave 56.7 / 56.32: Wait up to 2 settle ticks before re-tapping `hud_city_btn` on slow 720p!
                st.cityReturnSettleTicks = 2
                st.exitTicks = 0
                return
            end
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors, inWorldEntry = st.worldSwitches >= 1 }) then
            if tracker.wildernessModalJustClosed or tracker.wildernessLocked then
                tracker.wildernessModalJustClosed = false
                st.exitReason = "wilderness_locked"
            end
            st.exitTicks = 0
            return
        end

        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 10 then
            return finishFlow(r, st.exitReason or "world_gather_exit_timeout")
        end
        r.sleep(450)
    end)

    return sEnter
end

-- Composable FREE Chief Order Multi-Enact Flow (`领主指令` -> up to 4 ready free orders in 1 visit!).
-- Wave 56 (Gap #14a): Enacts `加速建造` ONLY when construction is NOT already busy, plus `立即生产`,
-- `高效工作`, and `节日狂欢` using FREE `民意` ONLY; returns to shelf after each enact; strictly ZERO diamonds / cash!
function M.registerChiefOrderFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "chief_order"
    local nextState = opts.nextState
    local summary = opts.summary
    local onEmptyVisit = opts.onEmptyVisit
    local maxEnacts = tonumber(opts.maxEnacts) or 4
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
        triedRush = false,
        triedInstantProd = false,
        triedFestivities = false,
        triedEfficientWork = false,
        activeOrder = "",
        enactedOnCurrent = false,
        enactedCount = 0,
    }

    local function resetFlow()
        st.enterTicks = 0
        st.shelfTicks = 0
        st.detailTicks = 0
        st.exitTicks = 0
        st.triedRush = false
        st.triedInstantProd = false
        st.triedFestivities = false
        st.triedEfficientWork = false
        st.activeOrder = ""
        st.enactedOnCurrent = false
        st.enactedCount = 0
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

    local function finishFlow(r, reason)
        local wasEmpty = (st.enactedCount == 0)
        r.trace("chief_order_done", {
            reason = reason or "complete",
            enacted = st.enactedCount > 0,
            enactedCount = st.enactedCount,
            order = st.activeOrder,
        })
        if wasEmpty and type(onEmptyVisit) == "function" then
            onEmptyVisit(r, reason or "complete")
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
        if nav.isInCity(r, anchors)
            and ((anchors.hud_btn_chief_orders_red and r.tapAnchor("hud_btn_chief_orders_red", { quiet = true, afterMs = delay + 750 }))
                or (anchors.hud_btn_chief_orders and r.tapAnchor("hud_btn_chief_orders", { quiet = true, afterMs = delay + 750 }))) then
            st.enterTicks = 0
            st.shelfTicks = 0
            r.trace("chief_order_open_shelf", {})
            return sShelf
        end
        st.enterTicks = st.enterTicks + 1
        if st.enterTicks >= 3 then
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sShelf, function(r)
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
            if not st.enactedOnCurrent then
                if anchors.btn_chief_order_enact_blue
                    and r.tapAnchor("btn_chief_order_enact_blue", { quiet = true, afterMs = delay + 1400 }) then
                    enactedNow = true
                elseif anchors.btn_chief_order_enact_star_blue
                    and r.tapAnchor("btn_chief_order_enact_star_blue", { quiet = true, afterMs = delay + 1400 }) then
                    enactedNow = true
                elseif anchors.btn_chief_order_enact_50k_star_blue
                    and r.tapAnchor("btn_chief_order_enact_50k_star_blue", { quiet = true, afterMs = delay + 1400 }) then
                    enactedNow = true
                elseif anchors.btn_chief_order_enact_festivities_blue
                    and r.tapAnchor("btn_chief_order_enact_festivities_blue", { quiet = true, afterMs = delay + 1400 }) then
                    enactedNow = true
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
            return finishFlow(r, st.enactedCount > 0 and "chief_order_enacted" or "chief_order_checked")
        end
        if nav.tryTapSubscreenTutorialHand(r, tracker, anchors) then
            st.exitTicks = 0
            return
        end
        if nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "chief_order_exit_back_arrow" }) then
            st.exitTicks = 0
            return
        end
        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 8 then
            return finishFlow(r, "chief_order_exit_timeout")
        end
    end)

    return sEnter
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

    -- Wave 56.34 (e54a fix): Anchor ALL taps & swipes directly to the live matched `survivors_panel_overview_marker`
    -- `my` (`1020` on 1440x2560, `510` on 720x1280) using `raw = true` and `s = (m.scaleX or rt.getScale())` so
    -- `rt.tap`/`rt.swipe` never suffer `-320px` base-resolution drift.
    local PLUS_ROWS_PAGE1 = {
        { x = 1295, dy = 762, name = "coal_mine" },
        { x = 1295, dy = 1016, name = "hunter_hut" },
        { x = 1295, dy = 1265, name = "iron_mine" },
        { x = 1295, dy = 252, name = "cookhouse" },
        { x = 1295, dy = 508, name = "clinic" },
    }
    local PLUS_ROWS_PAGE2 = {
        { x = 1295, dy = 762, name = "lower_row_3" },
        { x = 1295, dy = 1016, name = "lower_row_4" },
        { x = 1295, dy = 1265, name = "lower_row_5" },
    }

    local st = {
        enterTicks = 0,
        waitTicks = 0,
        arriveWaitTicks = 0,
        arriveAcceptTapped = false,
        acceptedArrival = false,
        introDismissed = false,
        rowIdx = 1,
        rowTapCount = 0,
        scrolled = false,
        assignTaps = 0,
        exitTicks = 0,
        exitReason = nil,
    }

    local function resetFlow()
        st.enterTicks = 0
        st.waitTicks = 0
        st.arriveWaitTicks = 0
        st.arriveAcceptTapped = false
        st.acceptedArrival = false
        st.introDismissed = false
        st.rowIdx = 1
        st.rowTapCount = 0
        st.scrolled = false
        st.assignTaps = 0
        st.exitTicks = 0
        st.exitReason = nil
    end

    local function resolvePanelScale(r, m)
        local ms = m and tonumber(m.scaleX)
        if ms and ms > 0 then
            return ms
        end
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

    rt.state(sEnter, function(r)
        if anchors.modal_survivor_arrive_banner
            and r.exists("modal_survivor_arrive_banner", { quiet = true }) then
            st.enterTicks = 0
            st.arriveWaitTicks = 0
            return sArrive
        end

        if anchors.survivors_panel_overview_marker
            and r.exists("survivors_panel_overview_marker", { quiet = true }) then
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

    -- Wave 56.36 (ISS-5d466209): Zero-spend Survivor Arrival dialog (`幸存者抵达` / `ui_panel_construct_survivorarrivepanel`).
    -- Strictly gated on unique `modal_survivor_arrive_banner` (`guide_bg_010_001`, 0 spend-panel collision) before tapping `欢迎新成员`!
    rt.state(sArrive, function(r)
        local bx, by, bm = nil, nil, nil
        if anchors.modal_survivor_arrive_banner then
            bx, by, bm = r.find("modal_survivor_arrive_banner", { quiet = true })
        end
        if bx then
            st.arriveWaitTicks = 0
            if not st.arriveAcceptTapped then
                local s = resolvePanelScale(r, bm)
                local tapSource = "btn_welcome_survivors_blue"
                local tapped = anchors.btn_welcome_survivors_blue
                    and r.tapAnchor("btn_welcome_survivors_blue", { quiet = true, afterMs = delay + 750 })
                if not tapped then
                    -- Exact anchor-relative center of `欢迎新成员` (`y = 2145` vs `modal_survivor_arrive_banner` `my = 555` -> `dy = +1590`)
                    tapSource = "arrive_banner_relative_accept"
                    r.tap(math.floor(720 * s + 0.5), math.floor(by + 1590 * s + 0.5), {
                        raw = true,
                        label = "survivors_arrival_accept_blue",
                        afterMs = delay + 750,
                    })
                end
                st.arriveAcceptTapped = true
                st.acceptedArrival = true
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

            -- Modal still up 1 tick after tapping accept -> retry once or exit cleanly via backdrop
            st.arriveWaitTicks = st.arriveWaitTicks + 1
            if st.arriveWaitTicks >= 3 then
                st.exitReason = "survivors_arrival_accepted"
                st.exitTicks = 0
                return sExit
            end
            r.sleep(450)
            return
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

        st.arriveWaitTicks = st.arriveWaitTicks + 1
        r.heartbeat("survivors_arrive_wait")
        if st.arriveWaitTicks >= 6 then
            st.exitReason = st.acceptedArrival and "survivors_arrival_accepted" or "survivors_arrive_timeout"
            st.exitTicks = 0
            return sExit
        end
        r.sleep(450)
    end)

    rt.state(sAssign, function(r)
        local mx, my, m = nil, nil, nil
        if anchors.survivors_panel_overview_marker then
            mx, my, m = r.find("survivors_panel_overview_marker", { quiet = true })
        end
        if not mx then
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
        local s = resolvePanelScale(r, m)

        -- Dismiss 1st-time `此处展示幸存者的人数信息` spotlight tooltip safely INSIDE the panel (`分配总览` at `(720*s, my)` —
        -- strictly BELOW modal top `my - 314*s`, NEVER above the panel where it would close the sheet!).
        if not st.introDismissed then
            st.introDismissed = true
            r.tap(math.floor(720 * s + 0.5), math.floor(my + 0.5), {
                raw = true,
                label = "survivors_dismiss_intro_tip",
                afterMs = delay + 350,
            })
            return
        end

        local rows = st.scrolled and PLUS_ROWS_PAGE2 or PLUS_ROWS_PAGE1
        if st.rowIdx <= #rows then
            local row = rows[st.rowIdx]
            r.resetStagnation()
            r.tap(math.floor(row.x * s + 0.5), math.floor(my + row.dy * s + 0.5), {
                raw = true,
                label = "survivors_assign_plus_" .. row.name,
                afterMs = 320,
            })
            st.assignTaps = st.assignTaps + 1
            st.rowTapCount = st.rowTapCount + 1
            if st.rowTapCount >= 2 then
                st.rowIdx = st.rowIdx + 1
                st.rowTapCount = 0
            end
            return
        end

        if not st.scrolled then
            st.scrolled = true
            st.rowIdx = 1
            st.rowTapCount = 0
            r.swipe(
                math.floor(720 * s + 0.5),
                math.floor(my + 1080 * s + 0.5),
                math.floor(720 * s + 0.5),
                math.floor(my + 280 * s + 0.5),
                500,
                { raw = true }
            )
            r.sleep(500)
            r.trace("survivors_list_scrolled", { assignTaps = st.assignTaps })
            return
        end

        if summary then
            summary.survivorsAssigned = (summary.survivorsAssigned or 0) + 1
        end
        r.trace("survivors_assigned", { taps = st.assignTaps, pages = 2 })
        st.exitReason = "survivors_assigned"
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
            elseif st.assignTaps > 0 then
                -- Vacancy dot persists after sweeping all production slots -> workplaces are maxed at current Lv!
                r.trace("survivors_no_vacancy", { taps = st.assignTaps })
                st.exitReason = "survivors_no_vacancy"
            end
            return finishFlow(r, st.exitReason or "survivors_complete", st.assignTaps > 0 or st.acceptedArrival)
        end

        local bx, by, bm = nil, nil, nil
        if anchors.modal_survivor_arrive_banner then
            bx, by, bm = r.find("modal_survivor_arrive_banner", { quiet = true })
        end
        if bx then
            local s = resolvePanelScale(r, bm)
            st.exitTicks = st.exitTicks + 1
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

        local mx, my, m = nil, nil, nil
        if anchors.survivors_panel_overview_marker then
            mx, my, m = r.find("survivors_panel_overview_marker", { quiet = true })
        end
        if mx then
            local s = resolvePanelScale(r, m)
            st.exitTicks = st.exitTicks + 1
            if st.exitTicks <= 2 then
                r.tap(math.floor(1372 * s + 0.5), math.floor(my - 314 * s + 0.5), {
                    raw = true,
                    label = "survivors_panel_close_x",
                    afterMs = delay + 450,
                })
                return
            end
            r.key("back", { afterMs = delay + 550 })
            return
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end

        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 6 then
            return finishFlow(r, st.exitReason or "survivors_exit_timeout", st.assignTaps > 0 or st.acceptedArrival)
        end
        r.sleep(400)
    end)

    return sEnter
end

return M
