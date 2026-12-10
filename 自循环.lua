-- whiteout-autoloop v1.50.114 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.114 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 79 (`mumu1:ISS-275cc162` + `mumu1:ISS-f9f9ddb8` + `mumu2:ISS-4b70ee97` — 534 anchors, `77/77` suites `510/510` scenarios PASS, `crossSliceGlobalCount = 0`, `undefinedGlobalReadCount = 0`, ZERO spend!):
-- (1) [`mumu1:ISS-275cc162` QQ Daily Arena FP & Enter-Settle 3-Layer Fix (`common_anchors.lua` + `mod_autoloop.lua` + `shared_queue.lua` + `mod_arena.lua`)] Replaced generic blue-circle `quick_queue_arena_icon` with 12-point frost-clear interior Shield+Sword signature (`mainColor="0x4080D4"`, `x∈[78,112]@1440p`/`[39,56]@720p`, `region={76,680,134,850}`, `capture={1440,2560}`, `attach="left"`, `similarity=92`, `minScore=0.95`, `strictRegion=true`, `fallback=false`); Tier-2 full-corpus verified **27/27 + 5/5 golden = 32/32 TP score=1.0** across all 3 resolutions incl. `-69.9°C` frost, **0/2,093 + 0/124 golden = 0.00% FP across 2,249 PNGs** (rejects scrolled-up `联盟捐献` & Tab 2 `返回中`); reordered `mod_autoloop` Priority 3 to check Alliance (`3c`) BEFORE Arena (`3d`, gated on `scrollDownTries==0`); added Alliance row-band mutual-exclusion (`<=95*sy`) in `shared_queue.readDailySnapshot`; added bounded 1-tick `arena_enter_settle` (`450ms`) in `mod_arena` `sHub` right after `arena_enter_qq_daily` to absorb transient drawer-close City HUD flashes.
-- (2) [`mumu1:ISS-f9f9ddb8` `follow_guide` Subscreen Cloud-Settle Stall Fix (`mod_guide.lua`, 0 new locals)] Added `or hasTopBackArrowGuide` to `_guideAwaitingTransition` exit condition so opening a full-screen subscreen (`btn_top_left_back_arrow`, e.g. Research/Alliance/Heroes) immediately clears `_guideAwaitingTransition` on tick 0 instead of wasting 6 ticks (~8s) on `guide_cloud_transition_settle` heartbeats.
-- (3) [`mumu2:ISS-4b70ee97` `guide_explore_hook` Defeat Cooldown Sync (`mod_autoloop.lua`, 0 new closure locals)] Updated `recordExploreDefeat(r, source)` to detect `guide_explore_hook`/`guide_explore_hook_post_interrupt` defeats and ALWAYS persist `guide_explore_blocked_until_ts` + `guide_quest_needs_explore_until_ts` (`math.max(curUntil, now + GUIDE_QUEST_NEEDS_EXPLORE_TTL_SEC)`) with `guideSynced=true` even after a prior 4h TTL expires (preserving `explore_defeat_cooldown_restored` cross-slice `guideSynced=true`); added 6-scenario `solo_autoloop_wave79_scenarios.json` (`77/77` suites / `510/510` scenarios PASS); preserves `gmide.economy.json` verbatim.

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
    sliceWindowSec = PARAMS.sliceWindowSec,
    enablePaceBudget = PARAMS.enablePaceBudget,
    maxSliceExploreStageSec = PARAMS.maxSliceExploreStageSec,
    maxExploreNextStageSliceSec = PARAMS.maxExploreNextStageSliceSec,
    maxSlicePeriodicSec = PARAMS.maxSlicePeriodicSec,
    maxSliceIntelSec = PARAMS.maxSliceIntelSec,
    minSliceIntelRemainRounds = PARAMS.minSliceIntelRemainRounds,
    maxSliceResearchSec = PARAMS.maxSliceResearchSec,
    minSliceResearchRemainRounds = PARAMS.minSliceResearchRemainRounds,
    maxSliceGatherSec = PARAMS.maxSliceGatherSec,
    minSliceGatherRemainRounds = PARAMS.minSliceGatherRemainRounds,
    maxSliceQqDailySec = PARAMS.maxSliceQqDailySec,
    maxSliceEventsSec = PARAMS.maxSliceEventsSec,
    maxSliceVipSec = PARAMS.maxSliceVipSec,
    maxSliceHeroSec = PARAMS.maxSliceHeroSec,
    maxSliceCityQueueSec = PARAMS.maxSliceCityQueueSec,
    maxSliceQuickModalSec = PARAMS.maxSliceQuickModalSec,
    maxSliceFastHudSec = PARAMS.maxSliceFastHudSec,
    maxSliceStandbyWakeSec = PARAMS.maxSliceStandbyWakeSec,
    simulatedSliceElapsedSec = PARAMS.simulatedSliceElapsedSec,
    disableSliceHubBudget = PARAMS.disableSliceHubBudget,
    disableSliceCityQueueBudget = PARAMS.disableSliceCityQueueBudget,
    disableSliceQuickModalBudget = PARAMS.disableSliceQuickModalBudget,
    disableSliceFastHudBudget = PARAMS.disableSliceFastHudBudget,
    disableSliceExploreBudget = PARAMS.disableSliceExploreBudget,
    disableSlicePeriodicBudget = PARAMS.disableSlicePeriodicBudget,
    disableSliceIntelBudget = PARAMS.disableSliceIntelBudget,
    disableSliceResearchBudget = PARAMS.disableSliceResearchBudget,
    disableSliceGatherBudget = PARAMS.disableSliceGatherBudget,
    disableSliceQqDailyBudget = PARAMS.disableSliceQqDailyBudget,
    disableSliceEventsBudget = PARAMS.disableSliceEventsBudget,
    disableSliceVipBudget = PARAMS.disableSliceVipBudget,
    disableSliceHeroBudget = PARAMS.disableSliceHeroBudget,
    disableSliceStandbyWakeBudget = PARAMS.disableSliceStandbyWakeBudget,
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
