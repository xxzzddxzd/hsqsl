-- whiteout-autoloop v1.50.136 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.136 (`1440x3200` + `1440x2560` + `720x1280`, `zh-Hans` + `en`): Ops Wave 101 CRITICAL P0 (`mumu3` `ISS-e1048c34` — `ZERO_SPEND_CASH_SHOP_NAVIGATION::loop_hero_detail` Root-Cause Fix + Live-Verified EN `modal_get_more_header` + Post-Level-Up Settle Barrier + `btn_chat_close_x` Overshoot Guard — 563 anchors, 38/38 P0 zero-spend guards `zeroSpendGapCount=0`, 202 Tier-0 `universal` + 17 `localized` complete, `legacyDebtCount=344 <= 344` allowlist with `debtGrowthCount=0`, ZERO `if locale ==` branches in business Lua, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Live-Verified EN `modal_get_more_header` (`locales/en/anchors.lua`, `locales/en/strings.json`)]: Replaced textKey-only stub (which previously inherited Chinese `获取更多` glyphs and returned 0% on EN `Obtain more` modals, blinding `mod_hero` Section 0 for 9 `hero_detail_wait` ticks!) with lossless `anchor_extract` English `Obtain more` header pixels from `golden_corpus/locales/en/720x1280/modal_obtain_more_gold_key/forensic_2178bf88ff.png` (all 10 points `localGradient==0`, `capture={720,1280}`, `attach="center"`, `strictRegion=true`, Tier-2 373-PNG full-corpus lock: 1/1 TP `score=1.00`, 0/372 FP `0.00%`; `zh-Hans` pixels untouched!).
-- (2) [Hero Detail P0 Cash-Shop Race Shield & Fail-Closed Shortage Breaker (`mod_hero.lua`)]: Root-caused `mumu3_20261214_235427_c1ad` R31->R34 (`spend_item.hero_xp` -> `btn_hero_story_red` `(680,45)` / `hero_starup_btn_red_dot` `(615,872)` -> `Top-up Center: Starter Booster Pack`): rapid `spend_item.hero_xp` taps (`afterMs=650ms`) outran slow-720p UI refresh on EXP exhaustion, queuing `Obtain more` (`获取更多`) whose top-right `💎 [+]` overlaps Story `(680,45)` and whose `Packs -> Go` overlaps Star-Up `(615,872)`! Now: (a) pace `spend_item.hero_xp` (`delay+450` in `sDetail`, `delay+350` in `M.tryLevelUpRedDot`) with explicit spend-modal guards; (b) enforce 2-tick zero-tap `hero_levelup_post_settle` barrier after `heroLevelTaps > 0` before Story/Star-Up/Skills/Next so delayed `Obtain more` always surfaces and closes first; (c) upgrade `sDetail` Section 0 with locale-agnostic `modal_get_more_close_x` fallback + fail-closed `key:back` if close-X misses; (d) add bounded 2-tick `hero_star_up_enter_settle` & `hero_story_enter_settle` guards preventing stray taps on slow-720p transitions.
-- (3) [Bonus P0 `btn_chat_close_x` Overshoot Guard (`common_nav.lua`)]: Upgraded `btn_chat_close_x` exit to paced `M.dismissModalCloseX` (`not onCityOrWorldHud`, `afterMs=delay+750`, `maxTries=2`, 2 settle ticks -> `key:back`) preventing slow-720p repeated `(682,44)` taps from spilling onto City HUD top-right `💎 [+]` (`gmide.economy.json` untouched).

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
