-- whiteout-autoloop v1.50.132 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.132 (`1440x3200` + `1440x2560` + `720x1280`, `zh-Hans` + `en`): Ops Wave 97 Round 6 (`mumu3` `ISS-715f49a8` / GH #194 — ~5.4s Slow-720p Pre-QQ Drawer Settle + Late-Drawer Catch + Effective Furniture Upgrade Telemetry + Glow-Invariant Power Teleport — 559 anchors, 38/38 P0 zero-spend guards `zeroSpendGapCount=0`, 194 Tier-0 `universal` + 16 `localized` complete, `legacyDebtCount=349 <= 350` allowlist with `debtGrowthCount=0`, ZERO `if locale ==` branches in business Lua, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Tier-0 Universal `modal_temp_info_marker`, Glow-Invariant `modal_bonus_overview_power_btn`, `modal_power_breakdown_marker` & 2-Tick/+2-Round Settle (`common_anchors.lua`, `common_nav.lua`)]: Extracted 3 pure-visual ZERO-text Tier-0 `universal` anchors locked across all 207 Golden Corpus PNGs (`modal_temp_info_marker` 2/2 TP 0/205 FP; glow-invariant `modal_bonus_overview_power_btn` 2/2 TP `score=1.00` on BOTH glow+static frames, 0/205 FP; `modal_power_breakdown_marker` 1/1 TP `score=1.00`, 0/206 FP); added `close_temp_info_modal` & `close_power_modal` X dismissal before `modal_wilderness_explore_close_x`, and upgraded BOTH `tapBackArrowOrKey` and `dismissModalCloseX` to 2 `dismiss_settle` ticks with `+2` round window (0 Quit-Game overshoots across all 89 QA rounds!).
-- (2) [Pre-QQ ~5.4s Drawer Settle + Late-Drawer Catch + Effective Furniture Upgrade Telemetry + Zero-Spend Power Teleport (`mod_city_ops.lua`, `mod_autoloop.lua`)]: Raised `postFurnaceTapWait` sleep (`550->1550ms`) × 2 ticks + `afterMs=delay+1150` (~5.4s real-time grace; instant 0ms short-circuit when drawer appears!) at all Pre-QQ tap sites (fixing `192654_8bff` r30->r35 late drawer open!) and `power_jump_modal_settle`/`power_breakdown_settle` (`1100ms` × 3 ≈ 5.2s) with proven Power Badge `(370,150,top_left)`; `powerJumpStage` catches `hasFurnaceUi/hasAnyBuildUi -> sAct` before `tryBackOrClose`; furniture CTAs emit `city_ops_building_upgrade(kind="furniture")`, increment `summary.cityUpgradesStarted`, drop bogus `justStartedPrereqBuild`, and finish cleanly with `furnace_furniture_upgraded`.
-- (3) [Near-P0 EN Heroes / Recruit `gather_resume` & World Search Guard (`common_anchors.lua`, `mod_city_ops.lua`, `shared_march.lua`, `mod_gather.lua`, `mod_autoloop.lua`)]: Tightened `btn_world_gather_deploy_blue` to bottom-right `x1=940` (`>=470` @720p, `strictRegion=true`, `minScore=0.96`, `capture={1440,3200}`, 0/61 EN FPs), gated `btn_world_search_blue` off `<` back-arrow subscreens, and excluded Hero/Recruit/Explore screens in `shared_march.isMarchDeployScreen` & `gather_resume` (`zh-Hans` 93/93 633/633 + `en` 99/99 656/656 = 192/192 1,289/1,289 PASS; `gmide.economy.json` untouched).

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
