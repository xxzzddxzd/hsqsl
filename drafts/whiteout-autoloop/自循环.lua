-- whiteout-autoloop v1.50.89 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.89 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 54 (Toast-Immune Multi-Tab `获取更多` Unified Refill + `N_mobilization` Active-Task Board Timer Guard, Blue Wolf Card & 1h Active Cooldown + `phone` Lv.16 Barracks-Training Radial Deadlock Break & Guarded `温度说明->大熔炉` Homing — 502 anchors, `41/41` suites `252/252` scenarios PASS on 4 pre-promote matrices, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Pillar 1 — Toast-Immune Multi-Tab `modal_get_more_header` Unified Refill (`mod_city_ops.lua` + `mod_research.lua` + `mod_hospital.lua` + `common_anchors.lua`)] Extract 3-res lossless anchors `get_more_tab_red_dot_inactive` (21/21 TP across 2/3/4-tab 20:9/16:9/720p, 0 FP), `get_more_tab_red_dot_active`, `get_more_bar_satisfied_green` (21/21 TP, 0 FP), `get_more_res_wood`/`meat` + widen `get_more_res_iron`/`coal` (`y2: 601->840`); unify `mod_city_ops`/`mod_research`/`mod_hospital`/`quick_troops` onto shared `modCityOps.tryGetMoreRefillStep` so satisfied tabs (even under `您已获得...` grey toast!) never waste boxes, immediately switch to short sibling tabs (`get_more_switch_shortage_tab`), and close cleanly with `get_more_all_satisfied` once all tabs are full (strictly zero-diamond, never tapping yellow `购买并使用` or bottom `一键补齐所有`);
-- (2) [Pillar 2 — `N_mobilization` Active-Task Guard, Blue Wolf Safe Card & 1h Active Cooldown (`mod_mobilization.lua` + `mod_autoloop.lua` + `common_anchors.lua`)] Add lossless `mobilization_task_active_timer` (left-capsule countdown bar, 0 FP on all inactive mobilization boards) right before card scanning so active tasks skip card opens (`mobilization_task_already_active`, zero exposure to `放弃` modal) while still claiming `BtnMilestone` & board `领取`; add Blue Public Wolf (`+30`, `mobilization_task_wolf_blue`, 2/2 TP 0/1,915 FP) to safe whitelist; reduce active-event cooldown `10800s -> 3600s` (keeping `14400s` when `tabConfirmedAbsent`) and persist cooldown on solo exit to overwrite stale `not_open` locks;
-- (3) [Pillar 3 — `phone` Furnace Climb Lv.16->Lv.19 Barracks-Training Radial Deadlock Break (`mod_city_ops.lua` + `mod_autoloop.lua` + `common_anchors.lua`)] Add read-only `btn_building_radial_instant_diamond` (10/10 TP across 20:9 & 720p, 0 FP), `modal_temp_info_jump_furnace` (`>>`, 1/1 TP 0/1,916 FP), and KM-bubble-immune `btn_furnace_drawer_upgrade_left` (6/6 TP across 20:9 & 720p, 0 FP); forbid `tryTapGuideHandOrRadialUpgrade` from tapping `tutorial_hand_*` onto a training barracks's `加速`/`立即完成` radial when `btn_building_radial_upgrade` is absent (`furnace_climb_radial_training_blocked`); route confirmed-idle Builder 1 via guarded top-center temperature badge `(720,280)` -> `温度说明 >>` straight into `大熔炉` drawer (using safe left-snow `(200,1400)` radial dismiss clear of Lighthouse); never escalate `constructionBusy=true` (720s lockout) when Builder 1 is confirmed idle, exiting with `prereq_training_busy` (`180s` non-busy retry); preserves `gmide.economy.json` & `gmide.conditions.json` 100% verbatim, ZERO spend.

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
    maxSliceExploreStageSec = PARAMS.maxSliceExploreStageSec,
    maxExploreNextStageSliceSec = PARAMS.maxExploreNextStageSliceSec,
    maxSlicePeriodicSec = PARAMS.maxSlicePeriodicSec,
    simulatedSliceElapsedSec = PARAMS.simulatedSliceElapsedSec,
    disableSliceExploreBudget = PARAMS.disableSliceExploreBudget,
    disableSlicePeriodicBudget = PARAMS.disableSlicePeriodicBudget,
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
