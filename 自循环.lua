-- whiteout-autoloop v1.50.126 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.126 (`1440x3200` + `1440x2560` + `720x1280`, `zh-Hans` + `en`): Ops Wave 91 (`mumu3` Ch.1-Ch.5 Pre-Explore Progression Unblock, Zero Construction-Busy Double-Increment & QA `f221` 3-Bug Fix — 551 anchors, 38/38 P0 zero-spend guards `zeroSpendGapCount=0`, 185 Tier-0 `universal` + 16 `localized` complete, `gmide.i18n-debt.json` frozen at 350 with `debtGrowthCount=0`, ZERO `if locale ==` branches in business Lua, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Zero Construction-Busy Double-Increment (`mod_guide.lua` + `mod_autoloop.lua`)]: Added `markGuideConstructionBusyOnce` + `tracker._guideConstructionBusyMarkedInVisit` dedup across `wait_construction`, `construction_busy_speedup_modal`, `header_upgrade_busy_yield`, `builder_queue_full`, and `radial_speedup_busy` so a single construction-busy episode NEVER calls `markConstructionBusy` twice (eliminating `streak 3->4->5` / `3000s->3600s` double-increment).
-- (2) [Pre-Explore Ch.1-Ch.5 Bounded Construction Cooldown, Bogus Lock Self-Heal & Stale `qq_unlocked` Clear (`common_nav.lua` + `mod_autoloop.lua` + `mod_city_ops.lua`)]: `w62.syncPreExploreState` (live `hud_bottom_nav_explore_padlock` with zero unlocked Explore/Hero/Alliance/Quick-Queue/World markers) enables `{ 60, 120, 180, 300 }s` bounded schedule + `300s` needs-builder TTL + `clampPreExploreConstructionLocks` (preserving mid/late-game Lv.16+ `{ 1200..3600 }s` & `7200s` unchanged), clears stale `qq_unlocked`/`march_queue_full_until_ts` (`pre_explore_bogus_locks_cleared`), defers Priority 1 `furnace_climb` when `follow_guide` + `quest_scroll_icon` is active without Quick-Queue, and upgrades `furnace_temp_badge_jump` to tap matched `hud_temp_badge`/`_frost`/`_blizzard` directly (aspect-aware fallback `280`/`184`).
-- (3) [City `modal_march_queue_full_header` FP Guard & Unified Furniture Spatial Same-Spot Cap (`common_nav.lua` + `mod_guide.lua` + `mod_autoloop.lua`)]: Blocked `modal_march_queue_full_header` on pre-Explore, City drawers/modals (`hud_temp_badge`, furniture drawer, survivors panel), and City-only states (plus `mod_guide.lua` pre-Explore bogus `marchQueueFull` clear); unified spatial furniture-spot streak across all 6 `tryFurnitureAction` CTAs (`cap=3` when `btn_building_header_upgrade` visible, `4` otherwise, `guide_furniture_same_spot_capped`) handing off cleanly to `btn_building_header_upgrade` -> `btn_build_bottom`; recorded real guide build progress (`guide_building_upgrade_tap`, `construction_busy_cleared`, resetting stale `streak->1`, preserving Wave 64 `construction_busy_streak_preserved`); added 11-scenario multi-locale `solo_autoloop_wave91_scenarios.json`; preserves `gmide.economy.json` verbatim.
-- (4) Retained Wave 56.125 (`mumu3:ISS-7d5d8747` universal `modal_exit_game_cancel_orange_v2` & Furniture `btn_goto_blue`) & Wave 56.124 (`mumu2:ISS-8f1c30ea` two-layer unwinnable Intel Boss circuit breaker).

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
