-- whiteout-autoloop v1.50.100 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.100 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 65 (+ P0 `mumu2` `2c24` Radial Zero-Diamond Mutual-Exclusion Rework + `phone:ISS-4fc5e394` `#142` Offline Splash Reconnect: Hardened `btn_building_radial_upgrade` & Background-Free `btn_building_radial_instant_lightning` + Mandatory Code Precedence + KM-Bubble-Free `modal_network_offline_splash_reconnect` + Guide Centered-Building Transition Clear + Busy Instant-Diamond/Lightning Radial Yield + Chapter-Tasks Claim-Before-Handoff + Furnace Prereq-Training-Busy Escalation / Standby & QQ-Handoff Gates + Intel March-Queue-Full Streak Escalation & Gather 5th-Tier 3.0x/1800s Cap + Anchor Hygiene — 524 anchors, `52/52` suites `361/361` scenarios PASS across all 6 matrices, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (0) [P0 CRITICAL `mumu2` `2c24` / `p0_hazard_fp_1f16a02090.png` 3-Layer Radial Zero-Diamond Defense & `phone:ISS-4fc5e394` (`#142`) Offline Splash Reconnect (`common_anchors.lua` + `mod_city_ops.lua` + `common_nav.lua`)] Re-extract `btn_building_radial_upgrade` (`strictRegion=true`, upward-arrow T-junction `{640,1710,920,1920}`, 9/9 TP, 0 FP on all `立即完成` frames) and background-free `btn_building_radial_instant_lightning` (`{560,2000,720,2220}`, 19/19 TP across 720p snow/16:9/20:9, 0 FP); enforce mandatory mutual-exclusion precedence across `tryCityUpgradeStep` (check `btn_building_radial_instant_diamond`/`_lightning` FIRST without `not inCityHud` gate, guard `btn_building_radial_upgrade` with `not radialInstantAnchor and not hasRadialSpeedup`), `isRadialTrainingBlocked`, and `tryTapGuideHandOrRadialUpgrade`; add KM-bubble-free, backdrop-free `modal_network_offline_splash_reconnect` (`x=635..805`, `tapOffset={315,350}` -> right `[重新连接]` `(1034,1915)`) wired BEFORE `game_loading_splash_logo` in `common_nav.lua` (off-HUD/no-back-arrow/no-cash-shop guarded).
-- (1) [P1 `mumu2` `ff8f` Guide `no_action_yield` & `chapter_tasks` Claim-Before-Handoff (`mod_guide.lua` + `mod_city_ops.lua`)] Clear `tracker._guideAwaitingTransition` / `_guideCloudSettleTicks` on `guide_centered_building_tap` (eliminating bogus 11s `guide_cloud_transition_settle`); detect `btn_building_radial_instant_diamond` / `btn_building_radial_instant_lightning` in `mod_city_ops.tryCityUpgradeStep` (emitting `city_ops_radial_training_blocked`, safe top-backdrop `(640,520)` dismissal with ZERO diamond tap, setting `radial_training_busy`/`radial_speedup_busy` so `follow_guide` yields `troop_training_busy`/`construction_background_yield` and `furnace_climb` yields `prereq_training_busy`); in `chapter_tasks`, corroborate 3-tab Missions modals and claim visible Chapter rewards (`btn_claim_all_green`/`btn_claim_green`/`btn_mission_claim_green` on `missions_tab_chapter_active`, emitting `guide_chapter_claimed` = `S`) BEFORE yielding `missions_modal_handoff` (never stealing Daily-tab claims).
-- (2) [P2 `furnace` `prereq_training_busy` Escalation + Standby/QQ-Handoff Gates (`mod_autoloop.lua`)] Persist `furnace_prereq_training_busy_until_ts` + `furnace_prereq_training_busy_streak` (`w62.isFurnacePrereqTrainingBusyLocked`): escalate via `FURNACE_PREREQ_TRAINING_BUSY_SCHEDULE_DENIED = { 300, 600, 900, 1200 }` when `speedup.train`/`speedup.build` is policy-denied (preserving `180s` when allowed), clear on build start / clean exit via `clearFurnacePrereqTroopsHold` and `qaExtraLocks.furnace`, preserve `furnace` cooldown on open Tab-1 `b1IdleNow`, gate `autoloop_standby_wake` & hub dispatch, and skip `research->furnace` handoff in `inspectOpenQuickQueueHandoff` emitting `qq_handoff_furnace_prereq_training_skipped`.
-- (3) [P2 `intel` `march_queue_full` Escalation & `world_gather` 5th-Tier 1800s Cap (`mod_autoloop.lua` + `mod_gather.lua`)] Persist `intel_march_queue_full_streak` with escalating `{ 600, 900, 1200, 1500 }` schedule in `intel` `onQueueFull` (emitting `streak`, resetting immediately on productive `onFinish` claim/dispatch and in `qaExtraLocks.intel`); extend `mod_gather.recordQueueFullBackoff` to `{ 1.0, 1.5, 2.0, 2.5, 3.0 }` with `1800s` (30m) cap at streak >= 5 (preserving `1500s` at streak 4).
-- (4) [P3 Anchor Hygiene (`common_anchors.lua` + `common_nav.lua`) + Offline Verification] Re-extract damage-invariant `trials_achievement_popup_marker` via `anchor_extract` spanning blue titlebar + warm-yellow `"个人历史最高单次伤害："` banner (`2/2 TP, 0/1,926 FP` full corpus) & guard `onTrialsPopup` off HUD/Alliance Territory; add `hasTopBackArrow and not onCityOrWorldHudNow` parity guard on `hero_starup_screen_header` in `common_nav.lua` (no positive Hero Star-Up PNG on disk, so anchor hex untouched). Added `solo_autoloop_wave65_scenarios.json` (14 scenarios across 720p/16:9/20:9 incl. 2 exact `2c24` P0 mutual-exclusion proofs + `phone:ISS-4fc5e394` `#142` splash reconnect); preserves `gmide.economy.json` and `gmide.conditions.json` (`policyHash 739f3b0ac8b1a6f3`) verbatim.

local buildGmRuntime = require("gmRuntime")
local A = require("whiteout.common_anchors")
local nav = require("whiteout.common_nav")
local modAutoloop = require("whiteout.mod_autoloop")

local ANCHORS = A.ALL

local PARAMS = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS or {}
local MAX_ROUNDS = PARAMS.maxRounds ~= nil and tonumber(PARAMS.maxRounds) or 180
local MAX_IDLE_ROUNDS = PARAMS.maxIdleRounds ~= nil and tonumber(PARAMS.maxIdleRounds) or 18
local ACTION_DELAY_MS = PARAMS.actionDelayMs ~= nil and tonumber(PARAMS.actionDelayMs) or 650

local rt = buildGmRuntime()
rt.init({
    app = "com.gof.global",
    autoLaunch = true,
    postLaunchGraceSec = 25,
    baseWidth = 1440,
    baseHeight = 3200,
    anchors = ANCHORS,
    maxRounds = MAX_ROUNDS,
    onMaxRounds = "succeed",
    maxIdleRounds = MAX_IDLE_ROUNDS,
    tickDelayMs = 350,
    soloModule = PARAMS.soloModule,
    dryCommit = PARAMS.dryCommit,
    captureOnStep = PARAMS.captureOnStep,
})

local tracker = nav.createTracker({ actionDelayMs = ACTION_DELAY_MS })
nav.installGlobalInterrupts(rt, tracker, { anchors = ANCHORS })

local entryState = modAutoloop.register(rt, tracker, ANCHORS, {
    maxCycles = PARAMS.maxCycles,
    cooldownRounds = PARAMS.cooldownRounds,
    persistCooldowns = PARAMS.persistCooldowns,
    guideBudgetRounds = PARAMS.guideBudgetRounds,
    furnaceClimbSteps = PARAMS.furnaceClimbSteps,
    maxExploreBattles = PARAMS.maxExploreBattles,
    maxRounds = MAX_ROUNDS,
    maxSliceExploreStageSec = PARAMS.maxSliceExploreStageSec,
    maxExploreNextStageSliceSec = PARAMS.maxExploreNextStageSliceSec,
    maxSlicePeriodicSec = PARAMS.maxSlicePeriodicSec,
    maxSliceIntelSec = PARAMS.maxSliceIntelSec,
    minSliceIntelRemainRounds = PARAMS.minSliceIntelRemainRounds,
    simulatedSliceElapsedSec = PARAMS.simulatedSliceElapsedSec,
    disableSliceExploreBudget = PARAMS.disableSliceExploreBudget,
    disableSlicePeriodicBudget = PARAMS.disableSlicePeriodicBudget,
    disableSliceIntelBudget = PARAMS.disableSliceIntelBudget,
    maxArenaBattles = PARAMS.maxArenaBattles,
    maxStoreTrades = PARAMS.maxStoreTrades,
    maxStoreFreeRefreshes = PARAMS.maxStoreFreeRefreshes,
    maxAccelOpsSpeedups = PARAMS.maxAccelOpsSpeedups,
    macroPlanCooldownSec = PARAMS.macroPlanCooldownSec,
    exploreDefeatCooldownRounds = PARAMS.exploreDefeatCooldownRounds,
    guideDefeatCooldownRounds = PARAMS.guideDefeatCooldownRounds,
    exploreDefeatCooldownSec = PARAMS.exploreDefeatCooldownSec,
    allowFurnace = PARAMS.allowFurnace,
    allowFurnaceClimb = PARAMS.allowFurnaceClimb,
    allowChiefOrders = PARAMS.allowChiefOrders,
    allowResearch = PARAMS.allowResearch,
    allowTroops = PARAMS.allowTroops,
    allowHospital = PARAMS.allowHospital,
    allowArena = PARAMS.allowArena,
    allowStore = PARAMS.allowStore,
    allowGuide = PARAMS.allowGuide,
    allowExplore = PARAMS.allowExplore,
    allowHero = PARAMS.allowHero,
    allowHeroEquip = PARAMS.allowHeroEquip,
    allowRankedEvents = PARAMS.allowRankedEvents,
    allowAutoRally = PARAMS.allowAutoRally,
    allowBankEmbassy = PARAMS.allowBankEmbassy,
    allowPlayer = PARAMS.allowPlayer,
    allowTrapJoy = PARAMS.allowTrapJoy,
    allowMercDuel = PARAMS.allowMercDuel,
    allowAccelOps = PARAMS.allowAccelOps,
    allowFavorites = PARAMS.allowFavorites,
    allowMacroPlan = PARAMS.allowMacroPlan,
    allowTrials = PARAMS.allowTrials,
    allowRank = PARAMS.allowRank,
    allowTruck = PARAMS.allowTruck,
    allowMobilization = PARAMS.allowMobilization,
    allowDaily = PARAMS.allowDaily,
    allowQqDaily = PARAMS.allowQqDaily,
    allowBag = PARAMS.allowBag == true,
    allowSurvivors = PARAMS.allowSurvivors,
    allowIntel = PARAMS.allowIntel,
    allowGather = PARAMS.allowGather,
    maxIntelTasks = PARAMS.maxIntelTasks,
    stopWhenIdle = PARAMS.stopWhenIdle,
    allowExit = PARAMS.allowExit,
})

rt.run(entryState)
