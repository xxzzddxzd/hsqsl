-- whiteout-autoloop v1.50.105 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.105 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 70 (`丰盛的招待` 100% FREE Daily Stamina Feast `+120` modal support in `qq_daily_sweep` & `mod_bank_embassy` + `events_regular_screen_header` 720p City HUD FP hardening + `research` 36s dispatch cap & mid-scan slice-budget yield — 527 anchors, `57/57` suites `413/413` scenarios PASS across all 6 matrices, `crossSliceGlobalCount = 0`, `undefinedGlobalReadCount = 0`, ZERO spend!):
-- (1) [P1 `丰盛的招待` Free Daily Stamina Feast (`common_anchors.lua` + `mod_autoloop.lua` + `mod_bank_embassy.lua`)] Extract lossless `qq_daily_feast_modal_marker` (Chef Patrick static upper portrait, avoiding cloche & mid-claim banner) and `btn_qq_daily_feast_claim_green` (`capture={1440,2560}`, `attach="center"`, `strictRegion=true`, `minScore=0.95`, `fallback=false`; Tier 2 full-corpus verified **7/7 TP score=1.0** across `phone` 1440x3200 + `mumu1` 1440x2560 + `mumu2` 720x1280, **0/2,107 + 0/122 golden_corpus = 0.00% FP**!). Handle inside `sQqDailyAct` BEFORE `btn_top_left_back_arrow`/`unhandled_themed_subscreen` (strictly gating `btn_qq_daily_feast_claim_green` under `qq_daily_feast_modal_marker`, emitting `qq_daily_feast_claimed` + `qq_daily_todo_claimed(source="feast_stamina")`, post-claim settle & safe backdrop dismiss, `qq_daily_reopen_after_feast` when red dot remains, and zero `instant_city_claim` double-counting; resolving `mumu1:ISS-5cdab445`/`ISS-f42f914d` & `mumu2:ISS-95c34ae2`), plus `dryCommit`-safe `tapWhitelistedCommit` feast handling in `mod_bank_embassy.lua`.
-- (2) [P1 Harden `events_regular_screen_header` Against 720p City HUD FPs (`common_anchors.lua`)] Add explicit `capture={1440,3200}`, `strictRegion=true`, `minScore=0.95`, `fallback=false`, `similarity=92` to `events_regular_screen_header` (Tier 2 full-corpus verified **32/32 + 9/9 golden_corpus = 41/41 TP score=1.0** on 20:9 Regular Events screens, **0/2,082 + 0/113 golden_corpus = 0.00% FP**, eliminating all `mumu2_20261209_232726_7204` City HUD FPs at `(93,94)`).
-- (3) [P1 Eliminate `research` Mid-Scan Slice Truncations (`mod_autoloop.lua` + `mod_research.lua`)] Tighten `maxSliceResearchSec` default `45 -> 36` (preserving `opts.maxSliceResearchSec` override) and pass `shouldYieldForSliceBudget` (`elapsed >= 68s` or `sliceMaxRounds >= 35 and remainRounds <= 6`) + `onSliceBudgetYield` (45s non-poisoning cooldown, 0 `research_empty_visit_backoff`) into `modResearch.registerFlow`, yielding cleanly via `sExit` with `research_slice_budget_yield` + `research_done(reason="prereq_locked_slice_budget"|"slice_budget_busy")` before tab switches or extra scrolls (`mumu2_20261209_233821_53c7`); preserves `gmide.economy.json` (`c5a10bf7912a70a1b4de9b2e611997f876e4ad241ca4ce7ec455e617353373c3`) and `gmide.conditions.json` (`739f3b0ac8b1a6f3`) verbatim.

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
