-- whiteout-autoloop v1.50.133 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.133 (`1440x3200` + `1440x2560` + `720x1280`, `zh-Hans` + `en`): Ops Wave 98 (`mumu3` `ISS-0089af36` / GH #199 — Tier-0 Universal Hero List / Recruit / Explore Hub / Deploy Seam + Slow-720p Hero Transition Settle + Guide->Hero Handoff + 2-Tick Key-Back Settle — 562 anchors, 38/38 P0 zero-spend guards `zeroSpendGapCount=0`, 198 Tier-0 `universal` + 17 `localized` complete, `legacyDebtCount=347 <= 348` allowlist with `debtGrowthCount=0`, ZERO `if locale ==` branches in business Lua, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Tier-0 Universal `hero_list_sort_dropdown`, `hero_recruit_preview_icon`, `btn_explore_quick_deploy` Seam, `btn_explore_battle_universal` & EN `btn_hero_recruit_entry` (`common_anchors.lua`, `locales/en/anchors.lua`, `gmide.i18n-debt.json`)]: Upgraded `btn_explore_quick_deploy` to pure-visual zero-text zero-gradient bottom seam (1/1 TP, 0/690 FP across 691 PNGs — eliminating all 14 legacy FPs!); added Tier-0 `universal` `hero_list_sort_dropdown` (6/6 TP, 0/685 FP), `hero_recruit_preview_icon` (2/2 TP, 0/689 FP), and `btn_explore_battle_universal` (6/6 TP across `zh-Hans` 1440x2560 + `en` 720x1280, 0/693 FP across 699 PNGs); added live-extracted EN `btn_hero_recruit_entry` override (5/5 Hero List TP, 0/686 FP); relaxed `tutorial_hand_dl` `sim=91->89` (4/4 live EN TP, 0 new FPs); shrank `gmide.i18n-debt.json` `349 -> 347`.
-- (2) [Slow-720p Hero Recruit/Detail Transition Settle, 2-Tick Key-Back Settle & Cross-Locale Explore Hub (`mod_hero.lua`, `common_nav.lua`, `mod_exploration.lua`, `shared_march.lua`, `shared_event_claim.lua`, `mod_city_ops.lua`, `mod_gather.lua`, `mod_hero_equip.lua`)]: Added `recruitObserved`/`recruitEnterSettle` (`<=4` × `750ms` `hero_recruit_enter_settle`) & `detailObserved`/`detailEnterSettle` (`<=4` × `750ms` `hero_detail_enter_settle`) in `mod_hero` so slow-720p transitions never bounce/abort while `M.isOnHeroList` lingers (fixing `7876` C1 R12–18!); upgraded `tapBackArrowOrKey` `key:back` settle from `1 -> 2` ticks + raised `sExit` cap (`10->14`, raw back `8->12`) eliminating Quit-Game overshoots; excluded Hero List/Recruit in `isMailScreen` (blocking `btn_mail_claim_all` EN FP) and `btn_explore_battle*` in `isArenaScreen`; wired `btn_explore_battle_universal` + confirmed-header Boss fallback into `mod_exploration` `sHub` (fixing `7876` C2!).
-- (3) [Guide -> Hero Clean Handoff, Progress Wake-Back & Anti-Loop Defer (`mod_guide.lua`, `mod_autoloop.lua`)]: Added `follow_guide` Priority 0f (Hero Detail red-dot -> `hero_screen_handoff` before `tutorial_hand_*` via `commitSpend("item.hero_xp")`) & Priority 3f (Hero List/Detail -> `hero_screen_handoff` waking stale cooling `hero`, or single-`<` `hero_screen_deferred` exit under 600s empty anti-loop); `modHero` `onFinish` wakes `guide` on real hero progress (`hero_progress_wakes_guide`) and arms 600s anti-loop when empty; post-hand City HUD taps arm `guide_quest_pan_settle` (`zh-Hans` 94/94 639/639 + `en` 101/101 668/668 = 195/195 1,307/1,307 PASS; `gmide.economy.json` untouched).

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
