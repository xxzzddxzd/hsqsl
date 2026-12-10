-- whiteout-autoloop v1.50.115 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.115 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 80 (`mumu2:ISS-d58f2cde` + `mumu1:ISS-d12dbb9e` — 534 anchors, `78/78` suites `520/520` scenarios PASS, `crossSliceGlobalCount = 0`, `undefinedGlobalReadCount = 0`, ZERO spend!):
-- (1) [`mumu2:ISS-d58f2cde` Fix 1A — Explore Hub in `follow_guide` + Post-`explore_late_slice_deferred` Dispatch Guard + Unified Explore Subscreen Resume (`mod_guide.lua` + `mod_autoloop.lua`, 0 new closure locals)] Deferred `guide_chapter_priority` / `guide_progress` / standby `guide` when `guide_quest_needs_explore_until_ts` is active and `w61.checkExploreLateSlice` fires (no claimable quest reward); added `follow_guide` Priority 3b1 handling Explore Hub (`explore_hub_header*` / `btn_explore_battle`): hands off directly to `autoloop_hub` (`explore_hub_handoff` -> `loop_exp_hub` without closing Explore Hub!) when allowed or exits cleanly in 1 tap (`<`, 0 recovery bounces) with `35s` short cooldown on late-slice deferral (`explore_hub_late_deferred`) / `300s` when disabled (`explore_hub_disabled`), and taps `btn_explore_battle` in standalone mode; unified `autoloop_hub` `onExploreUiQuick` subscreen recognition directly into `loop_exp_deploy` / `loop_exp_hub` (or clean `<` exit when defeat-locked/disabled/late-deferred).
-- (2) [`mumu2:ISS-d58f2cde` Fix 1B — `btn_world_search_blue` FP & `hero_list_header` FP on `小队设置` (`mod_guide.lua` + `mod_autoloop.lua`, 0 new locals)] Guarded `follow_guide` Priority 0e `onWorldBeastSearchUi` with `not hasTopBackArrowGuide and not modExplore.isActive` and Explore UI exclusions (preventing `btn_world_search_blue` FP on blue `一键上阵` from firing bogus `guide_march_queue_full_yield`), and added `or onExploreUiQuick` to `autoloop_hub` `onArenaOrExploreHeader` (plus `not onExploreUiQuick` on `furnace_resume`) so `小队设置` / Explore Hub / Live Combat can NEVER match `onHeroScreen` or dispatch `hero_resume`.
-- (3) [`mumu1:ISS-d12dbb9e` Fix 2 — `qq_daily_sweep` Cooldown Hygiene, `autoloop_cooldowns_restored.qq_daily` & `gatedReason` Accuracy (`mod_autoloop.lua`, 0 new closure locals)] Exposed active `qq_daily_checked_until_ts` remaining seconds in `autoloop_cooldowns_restored.qq_daily`; reordered Intel `gatedReason` so `isIntelMarchConfirmBlocked()` beats stale `intelQueueFullCooling` and preserved all distinct non-late-slice gated rows via comma-joined `w62.addQqDailyGatedReason` (`alliance_tech_donate_cooldown,march_queue_full`); tuned `qq_daily` cooldowns to `600s` on `claimed > 0`/handoffs (safely below `900s` persistence floor), `900s` on transient known gates (`march_queue_full`/`intel_march_confirm_blocked`/`intel_stamina_low`/`arena_handoff_cooldown`), `35s` on late-slice deferral, and `1800s` on pure policy/0-red-dot standby; added one-shot `wave56115_qq_daily_migrated` clearing orphaned pre-fix `qq_daily_checked_until_ts`; added 10-scenario `solo_autoloop_wave80_scenarios.json` (`78/78` suites / `520/520` scenarios PASS); preserves `gmide.economy.json` verbatim.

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
