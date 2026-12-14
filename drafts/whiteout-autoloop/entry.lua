-- whiteout-autoloop v1.50.131 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.131 (`1440x3200` + `1440x2560` + `720x1280`, `zh-Hans` + `en`): Ops Wave 96 (`mumu1` `ISS-70f2c194` & `ISS-7167ccba` — Alliance Mobilization Task Detail `公共任务`/`专属任务` vs Exit-Game Cancel Oscillation & P0 `刷新任务` / `购买确认` Hardening — 556 anchors, 38/38 P0 zero-spend guards `zeroSpendGapCount=0`, 191 Tier-0 `universal` + 16 `localized` complete, `legacyDebtCount=349 <= 350` allowlist with `debtGrowthCount=0`, ZERO `if locale ==` branches in business Lua, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Layer-1+2 Exit-Game Cancel & Task-Detail Modal Disambiguation (`common_anchors.lua`, `common_nav.lua`)]: Tightened `modal_exit_game_cancel_orange_v2` region to `{245,725,360,800}` (Tier-2 full-corpus 377 PNGs: 5/5 TP `score=1.00`, 0/372 FP `0.00% FP`, strictly rejecting lower `y=813.5` @ 720p / `1627` @ 1440x2560 left orange `刷新任务` on `公共任务`/`专属任务`), tightened `mobilization_buy_confirm_guard` region to `{610,425,670,490}` (0/327 FP on `zh-Hans` & 0 FP on all Mobilization Task Detail modals), promoted pure-visual `mobilization_quest_modal_marker` to `localeScope="universal"` (7/7 TP `score=1.00`, 0/370 FP across 377 PNGs), and added pure-visual zero-text-zone `mobilization_quest_accept_blue_v2` (7/7 TP `score=1.00`, 0/369 FP across 376 PNGs covering 2-button & 1-button modals across 3 resolutions & `zh-Hans`/`en`). Guarded `nav.findExitOrConfirmCancelAnchor` & `installGlobalInterrupts` `inSubscreen` on `mobilization_quest_modal_marker`, and added `close_mobilization_quest_modal` via `mobilization_quest_modal_close_x` in `nav.tryBackOrClose`.
-- (2) [Mobilization Double-Barrier Refresh-Zone & Buy-Confirm Hardening (`mod_mobilization.lua`)]: Added `isBuyConfirmGuardActive` (excluding `mobilization_quest_modal_marker` & `nav.findExitOrConfirmCancelAnchor`) wired consistently across `M.isSpendHazardPresent` (avoiding raw `list` bypass in `sharedEventClaim.isPaidPassHazardPresent`), `M.isQuestDetailHazardPresent`, `M.isQuestDetailModalOpen`, `dismissMobilizationModal`, `stepMobilization`, and exit handlers; added P0 Guard #5 `rejectQuestRefreshZone` (`tx <= 704*sx`) and universal `mobilization_quest_accept_blue_v2` preference before legacy `mobilization_quest_accept_blue`; added 5 dual-locale scenarios (`solo_autoloop_wave96_scenarios.json`) + 2 EN scenarios (`locales/en/solo_autoloop_wave96_en_scenarios.json`); preserves `gmide.economy.json` verbatim.
-- (3) Retained Wave 56.130 (Ops Wave 95 Slot 5 Alliance padlock `hud_bottom_nav_alliance_padlock`, strict Quick-Queue provenance, stale `qq_unlocked` self-healing & structural furnace empty-backoff preservation) & Wave 56.129 (Ops Wave 94 animated 3D cutscene RGB motion settle).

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
