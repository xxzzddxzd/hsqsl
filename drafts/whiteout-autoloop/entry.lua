-- whiteout-autoloop v1.50.130 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.130 (`1440x3200` + `1440x2560` + `720x1280`, `zh-Hans` + `en`): Ops Wave 95 (`mumu3` EN `ISS-51b59cbf` / `hsqsl#192` — Pre-QQ Lv.4-6 Slot 5 Alliance Padlock, Strict Quick-Queue Provenance, Self-Healing `qq_unlocked` Eviction, Bounded Edge-Tap Cap & Structural Furnace Empty-Backoff Preservation — 555 anchors, 38/38 P0 zero-spend guards `zeroSpendGapCount=0`, 189 Tier-0 `universal` + 16 `localized` complete, `gmide.i18n-debt.json` frozen at 350 with `debtGrowthCount=0`, ZERO `if locale ==` branches in business Lua, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Pre-QQ Slot 5 Alliance Padlock & Strict Quick-Queue Provenance (`common_anchors.lua`, `common_nav.lua`, `mod_autoloop.lua`)]: Extracted pure-visual Tier-0 `universal` `hud_bottom_nav_alliance_padlock` (Slot 5 padlock staying locked across Lv.1-Lv.6 after Lv.4 Exploration/Heroes unlock until Lv.7 Alliance/QQ; Tier-2 full-corpus lock across 331 PNGs: 25/25 TP `score=1.00`, 0/306 FP `0.00% FP`). Added `nav.isPreQuickQueuePadlocked` gating `markQuickQueueUnlocked`/`isQuickQueueKnownUnlocked`/`hasQuickQueueRedDot`/`hasQuickQueueTab`/`openQuickQueue`/`isQuickQueueOpen` plus `w62.syncPreQuickQueueState` self-healing stale `qq_unlocked=1` immediately on City HUD (`pre_qq_bogus_lock_cleared`). Hardened `nav.isQuickQueueOpen` & `hasQuickQueueTab`/`openQuickQueue` so lone `quick_queue_close_arrow*` or dusk/dark tab FPs can NEVER poison `qq_unlocked=1` (requires genuine open QQ drawer header/content `strongQqOpen`).
-- (2) [Bounded QQ Edge Fallback, Auto-Eviction & Structural Empty-Backoff Preservation (`mod_city_ops.lua`, `mod_autoloop.lua`)]: Tracked `st.qqEdgeFallbackTaps` monotonically in `loop_furnace_open` (marking exhausted when an edge tap opens a non-QQ building drawer so wrong-screen recenter NEVER replays phases 1..3), removed bogus 0-arg `onBusy()` calls on `quick_queue_tab_timeout`/`furnace_not_centered_yield`/`non_build_screen_yield` (eliminating phantom 1200s `construction_busy_until_ts` locks), added 2-visit `qq_edge_miss_streak` auto-eviction (`qq_stale_unlock_evicted`), and persisted `furnace_last_empty_reason` with `w62.isFurnaceStructuralEmptyLocked` so unrelated `guide` build progress (`guide_build_progress`/`hub_yield_sync`) clears construction busy for `guide` while preserving `furnace` structural empty backoff & streak (`furnace_empty_backoff_preserved`); added 5 dual-locale scenarios (`solo_autoloop_wave95_scenarios.json`) + 2 EN scenarios (`locales/en/solo_autoloop_wave95_en_scenarios.json`); preserves `gmide.economy.json` verbatim.
-- (3) Retained Wave 56.129 (Ops Wave 94 animated 3D cutscene RGB motion settle, bounded cross-slice yield & multi-scene skip interrupt tracking) & Wave 56.128 (Ops Wave 93 quest pan-settle & universal progress-aware furniture CTA).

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

local guardSample = rt.getString("guard.modal_cash_shop_header")
rt.trace("i18n_runtime_ready", {
    locale = rt.getLocale(),
    defaultLocale = "zh-Hans",
    guardSample = type(guardSample) == "table" and guardSample[1] or guardSample,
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
