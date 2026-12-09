-- whiteout-autoloop v1.50.102 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.102 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 67 (`mumu1:ISS-fc52ca88` + `mumu2_201310_28dc` `活跃激励` bottom-attach golden chest fix & multi-row `qq_daily_sweep` reopen `< 3` + inline reward overlay dismiss + `mumu2` `193755_2821` `sExploreEnter` -> `sExpEnter` typo fix & VIP1 capped idle chest override — 524 anchors, `54/54` suites `379/379` scenarios PASS across all 6 matrices, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [P1 `mumu1:ISS-fc52ca88` & `mumu2_201310_28dc` `qq_daily_sweep` `活跃激励` Cross-Res & Multi-Row Sweep (`common_anchors.lua` + `mod_autoloop.lua`)] (a) Fix `btn_alliance_activity_personal_chest_gold` `attach = "center"` -> `"bottom"` (Unity anchors the golden `个人活跃激励宝箱` card to the bottom above the two `积分获取途径` rows; `3/3 TP score=1.0` across `1440x3200`, `1440x2560` & `720x1280`, `0%` FP across full corpus), eliminating 100% emulator miss / `activity_no_claimable` / 3600s starvation; (b) raise `qqDaily.reopenAfterTodo` cap `< 1` -> `< 3` on both `qq_daily_reopen_after_warehouse` and `qq_daily_reopen_after_activity` (plus reset `qqDaily.openTries = 0` on drawer-open confirmation so reopen slide-in settle works cleanly) so concurrent free rows (`每日活跃激励` + `仓库补给` + `丰盛的招待` + `灯塔情报`) all sweep in one visit; (c) add bounded inline post-claim reward-celebration overlay dismissal (`activityDismissTicks < 2`, safe top-center `(720, 450, attach="top")`, `qq_daily_activity_reward_dismissed`) when `activityClaimed == true` off City/QQ/`alliance_activity_screen_marker`, and emit uniform `emptyStreak` on `qq_daily_sweep_done`.
-- (2) [P1 `mumu2` `193755_2821` `qq_daily_handoff -> explore` Typo & VIP1 Capped Idle Chest Override (`mod_autoloop.lua` + `mod_exploration.lua`)] Fix undeclared global typo `return sExploreEnter` -> `return sExpEnter` in `sQqDailyAct` (eliminating `nil` return -> bogus `drawer_open_standby`), delete stale `explore_chest_empty_until_ts`, and set ephemeral `tracker.qqExploreChestCapped = true` (0 `_G` globals); in `mod_exploration.lua` `sHub`, bypass `isExploreChestReady(r)` once when `tracker.qqExploreChestCapped` is true (`explore_chest_qq_capped_override`) so VIP1 7h-capped chests harvest cleanly instead of skipping on `idleChestMinHours = 8h`, clearing `tracker.qqExploreChestCapped = nil` in `recordExploreChestClaimed`, `explore_chest_empty`, modal close, and `resetFlow`.
-- (3) [Verification] Added `solo_autoloop_wave67_scenarios.json` (6 scenarios across 16:9 / 720p / 20:9 with Wave 91 `ESC-154` trace assertions); preserves `gmide.economy.json` and `gmide.conditions.json` (`policyHash 739f3b0ac8b1a6f3`) verbatim.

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
    simulatedSliceElapsedSec = PARAMS.simulatedSliceElapsedSec,
    disableSliceExploreBudget = PARAMS.disableSliceExploreBudget,
    disableSlicePeriodicBudget = PARAMS.disableSlicePeriodicBudget,
    disableSliceIntelBudget = PARAMS.disableSliceIntelBudget,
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
