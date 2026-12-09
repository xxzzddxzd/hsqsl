-- whiteout-autoloop v1.50.95 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.95 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 60 (Regular Events/Truck Arena Exclusion + Hardened `arena_main_reward_icon` + `仓库` Construction Sheet `btn_build_bottom_v2` Unblock & Arrowless 2nd-Builder Trial Splash Zero-Spend Dismiss + March Formation Deploy-Before-Upgrade & `world_beast_hunt_dispatched` Telemetry + Priority 1b1 Survivor Arrival Anti-Starvation — 523 anchors, `47/47` suites `302/302` scenarios PASS on all 6 matrices, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Fix 1 — `arena_daily_free` & `phone_20261209_111830_06ed` (`common_anchors.lua` + `common_nav.lua` + `mod_arena.lua` + `mod_autoloop.lua`)] Exclude Regular Events / Truck screens (`events_regular_screen_header`, `events_regular_screen_header_16x9`, `truck_ongoing_screen_marker`, `truck_btn_record_bottom`, `onRegularEventsQuick`) from `nav.isArenaScreen`, `mod_arena.isArenaHub`, and `mod_autoloop` `onArenaScreenQuick`/`onArenaSubscreen`, AND re-extract `arena_main_reward_icon` with fiery orange Arena banner (`0xD8641D`) + white gift-box pixels (0% FP on Regular Events Truck tab!).
-- (2) [Fix 2 — `guide_progression` & `mumu2` `f253`/`cd7c`/`ea4d`/`2372` (`common_anchors.lua` + `common_nav.lua` + `mod_guide.lua` + `mod_city_ops.lua` + `mod_autoloop.lua`)] (2A) Require `btn_top_left_back_arrow` for `btn_hero_recruit_entry` in `mod_guide` (`onExploreOrHero`/`onHeroList`), `mod_city_ops`, `common_nav.isConstructionSheet`, and `mod_autoloop` so `btn_build_bottom_v2` (`建造 00:00:01`) fires immediately on half-screen construction sheets (`建造仓库`) with 0 cloud-settle/drawer-dismiss bounce; (2B) Extract read-only `modal_hire_builder_trial_guard` (`secondqueue_bg_001`, `attach="center"`, zero overlap with green `试用15分钟`), dismiss arrowless `雇佣队列 — 试用15分钟` splash strictly via top-left dimmed backdrop `(200,140)` / `key:back` (NEVER tapping `试用15分钟`), set `tracker.builderQueueFull = true`, and yield cleanly as busy (`builder_queue_full`, NOT `empty_backoff`).
-- (3) [Fix 3 — Carry-Forward Wave 59 March Formation Deploy Priority & `beastHuntsDispatched` (`mod_city_ops.lua` + `mod_guide.lua`)] Promote Step 2 World Map March Deploy (`btn_world_march_deploy_blue`) ABOVE Split Upgrade Sheet (`btn_upgrade_bottom_right_blue`) and guard `btn_upgrade_bottom_right_blue` against March/Arena Formation; record `worldMarchDispatched`/`_guideWorldMarchSent` (eliminating fake `city_ops_furnace_or_building_upgrade` & `sentMarch=false` empty backoff), clear `_guideAwaitingWorldCard`, and emit `world_beast_hunt_dispatched` on beast-attack deploys so `progressionMetrics.js` accurately counts `yields.beastHuntsDispatched`.
-- (4) [Fix 4 — `ISS-2d1ea79a` `SURVIVOR_ARRIVAL_UNACCEPTED::survivors` (`mod_autoloop.lua`)] Promote fast 2-tap `signal_hud_survivor_arrive_card` (`survivors_arrival`) to Priority 1b1 right after `hospital_heal` and ahead of `qq_daily_sweep`, `guide_chapter_priority`, and `gather`/`intel` fairness so arriving survivors are accepted on the very first City HUD visit. Preserves `gmide.economy.json` & `gmide.conditions.json` 100% verbatim.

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
