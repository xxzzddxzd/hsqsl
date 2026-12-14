-- whiteout-autoloop v1.50.119 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.119 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 84 (`mumu2:ISS-a503dc90` `STATE_IDLE_TIMEOUT::loop_survivors_arrive::btn_welcome_survivors_blue` + `SUB100_OPT::hero` + `SUB100_OPT::events` — 544 anchors, `82/82` suites `559/559` scenarios PASS, `crossSliceGlobalCount = 0`, `undefinedGlobalReadCount = 0`, ZERO spend!):
-- (1) [`mumu2:ISS-a503dc90` Fix 1 — Survivor Arrival Dead-Counter Loop, Swallowed-Tap Retry & Native 720p Coverage (`common_anchors.lua`, `mod_city_ops.lua`)] Fixed `sArrive` dead-counter infinite loop where `st.arriveWaitTicks = 0` unconditionally reset every tick while `modal_survivor_arrive_banner` remained visible (trapping it at `1` across 18 `maxIdleRounds` into `STATE_IDLE_TIMEOUT`): tracked `st.arriveModalTicks` & `st.arriveAcceptRetries` separately (never reset while banner persists), absorbed 1 settle tick (`survivors_arrive_settle`), retried tapping `欢迎新成员` up to 2x (3 total taps, ZERO double-counting of `summary.survivorsAssigned`/`survivors_arrival_accepted`/`onArrivalAccepted`), and exited cleanly to `sExit` at `arriveModalTicks >= 5`; hardened `btn_welcome_survivors_blue` with explicit `capture={1440,3200}`/`strictRegion=true`/`minScore=0.95`/`fallback=false`, added lossless native 720p `btn_welcome_survivors_blue_720p` (`attach="center"`, `strictRegion=true`, 0% FP), and calibrated banner-relative fallback center (`dy = +1546*s` -> exact `(360,1075)` @ 720p strictly gated on unique `modal_survivor_arrive_banner`, 0 spend collision).
-- (2) [`SUB100_OPT::hero` Fix 2 — Tighten Late-Slice Guard, Stop Standby Early-Wake Storm & Skip Redundant Browse Fade-Settle (`mod_autoloop.lua`, `mod_hero.lua`, 0 new closure locals)] Tightened default `maxSliceHeroSec` `60 -> 44` and `minNeedRounds` `8 -> 12` (`>=28s` headroom before `72s/4.5rd` mid-flow yield); guarded `consider("hero")` inside `autoloop_standby_wake` so it does NOT force-wake `hero` early when `hero_skills_empty_until_ts > os.time()` and `not isReady("hero_recruit")` (preserving normal Priority 2c2 dispatch & ready-recruit wakes); skipped `hero_detail_fade_settle` when `st.heroBrowseCount > 0` or any Hero Detail chrome (`>`/`<`/skill/equip/story) is already visible (max 1 tick on initial open only, eliminating ~24s wasted browsing Drill-Camp resonated heroes); centered `hero_return_attr_tab` at `x=260` (`bottom_left`) for 3-tab & 2-tab safety.
-- (3) [`SUB100_OPT::events` Fix 3 — Tighten Events Late-Slice Guard (`mod_autoloop.lua`)] Tightened default `maxSliceEventsSec` `62 -> 50` and `minNeedRounds` `7 -> 10` (`>=22s` headroom before `72s/4.0rd` mid-flow yield so late slices defer cleanly via `events_late_slice_deferred`); added 8-scenario `solo_autoloop_wave84_scenarios.json` and aligned Wave 72 default `limitSec` assertions; preserves `gmide.economy.json` verbatim.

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
    maxArenaNextBattleSliceSec = PARAMS.maxArenaNextBattleSliceSec,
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
    testWave56116Migration = PARAMS.testWave56116Migration,
    stopWhenIdle = PARAMS.stopWhenIdle,
    allowExit = PARAMS.allowExit,
})

rt.run(entryState)
