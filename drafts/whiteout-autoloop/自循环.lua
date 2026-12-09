-- whiteout-autoloop v1.50.104 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.104 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 69 (50-run visit-efficiency & truncation audit — policy-denied busy schedules raised to match 26-40m troop & 40-180m tech/build durations + unified cross-module `intel`<->`gather` `march_queue_full` streak & `900->2400s` curve + `intel_all_claimed` `al_cd_intel=7200s` sync + `research`/`world_gather`/`qq_daily` late-slice budget guards & prereq-locked tab early-stop scroll + `explore_defeat_cooldown_restored` Wave 98 `guideSynced` telemetry alignment — 525 anchors, `56/56` suites `404/404` scenarios PASS across all 6 matrices, `crossSliceGlobalCount = 0`, `undefinedGlobalReadCount = 0`, ZERO spend!):
-- (1) [P1 Visit Efficiency — Policy-Denied Busy-Lock Schedules (`mod_autoloop.lua`)] Keep speedup-allowed schedules (`CONSTRUCTION_BUSY_SCHEDULE = {360,540,720}`, `RESEARCH_BUSY_SCHEDULE = {300,480,600}`, `TROOPS_BUSY_SCHEDULE = {300,480,600}`) 100% UNCHANGED; raise ONLY policy-denied schedules in `w62`: `TROOPS_BUSY_SCHEDULE_DENIED = {1500,1800,2400,3000,3600}` (25m->60m), `RESEARCH_BUSY_SCHEDULE_DENIED = {1200,1800,2400,3000,3600}` (20m->60m), `CONSTRUCTION_BUSY_SCHEDULE_DENIED = {1200,1800,2400,3000,3600}` (20m->60m), automatically powering `refreshDeniedSiblingBusyLock` while `inspectOpenQuickQueueHandoff` still wakes idle/done queues immediately.
-- (2) [P1 Unified `march_queue_full` Cross-Module Streak, Lv.5+ Backoff & `intel_all_claimed` Sync (`mod_gather.lua` + `mod_autoloop.lua` + `mod_guide.lua`)] Cross-sync `gather_queue_full_streak` <-> `intel_march_queue_full_streak` via `math.max` on both modules (preventing alternating streak-1 resets), raise `INTEL_MARCH_QUEUE_FULL_SCHEDULE` to `{900,1200,1500,1800,2400}` & `mod_gather` `base >= 600` curve to `{1.5,2.0,2.5,3.0,4.0}` cap `2400s` (preserving `{1.0..3.0}` when `base < 600`), reset BOTH streaks on any genuine dispatch or live `used < max` ratio (`mod_gather`/`mod_autoloop`/`mod_guide`) and in `qaExtraLocks`, and call `markCooldown("intel", 3600, 7200)` on `intel_all_claimed` so `al_cd_intel` aligns with `7200s` `intel_empty_until_ts`.
-- (3) [P1 Eliminate `research` & `world_gather` Mid-Slice Truncations (`mod_autoloop.lua` + `mod_research.lua` + `entry.lua`)] Add late-slice budget guards inside `w61` (`maxSliceResearchSec=45`/`minSliceResearchRemainRounds=18` emitting `research_late_slice_deferred`, `maxSliceGatherSec=58`/`minSliceGatherRemainRounds=15` emitting `gather_late_slice_deferred`, 0 new top-level locals) gating primary dispatches and `autoloop_standby_wake`, plus `checkIntelLateSlice(r, "qq_daily_handoff")` on Tab 3 `灯塔情报` handoff (35s current-slice cool without burning 900s/1800s `qq_daily` cooldown when `claims == 0`); in `mod_research.lua`, stop scrolling prereq-locked tabs early (`research_scroll_early_stop`) when `locked >= 1`, `started == 0`, `scrollIdx >= 2`, and `emptyScrollStreak >= 2` while keeping all 4 scrolls untouched when `locked == 0`.
-- (4) [P2 `explore_defeat_cooldown_restored` Telemetry Alignment (`mod_autoloop.lua`)] Track `w61.restoredDefeatGuideSynced` during startup restore and emit explicit `guideSynced`, `guideCooldownSec`, and conditional `guideCooldownRounds` (`>=120` when linked, `0` when unlinked) on `explore_defeat_cooldown_restored` matching `explore_defeat_cooldown`; preserves `gmide.economy.json` (`c5a10bf7912a70a1b4de9b2e611997f876e4ad241ca4ce7ec455e617353373c3`) and `gmide.conditions.json` (`739f3b0ac8b1a6f3`) verbatim.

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
    maxSliceResearchSec = PARAMS.maxSliceResearchSec,
    minSliceResearchRemainRounds = PARAMS.minSliceResearchRemainRounds,
    maxSliceGatherSec = PARAMS.maxSliceGatherSec,
    minSliceGatherRemainRounds = PARAMS.minSliceGatherRemainRounds,
    simulatedSliceElapsedSec = PARAMS.simulatedSliceElapsedSec,
    disableSliceExploreBudget = PARAMS.disableSliceExploreBudget,
    disableSlicePeriodicBudget = PARAMS.disableSlicePeriodicBudget,
    disableSliceIntelBudget = PARAMS.disableSliceIntelBudget,
    disableSliceResearchBudget = PARAMS.disableSliceResearchBudget,
    disableSliceGatherBudget = PARAMS.disableSliceGatherBudget,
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
