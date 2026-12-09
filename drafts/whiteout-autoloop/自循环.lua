-- whiteout-autoloop v1.50.98 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.98 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 63 (`mumu2:ISS-0bfb3b36` #140 March-Deploy Confirm-Dialog Period-2 Loop Root Fix across Intel / Gather / Shared March / City Ops & Guide + `standby_wake` Spurious `intel_late_slice_deferred` Polish — 523 anchors, `50/50` suites `334/334` scenarios PASS across all 6 matrices, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Primary `mumu2:ISS-0bfb3b36` (`#140`) — Global Confirm-Dialog Attribution (`common_nav.lua`)] When `installGlobalInterrupts` safely dismisses `modal_exit_game_cancel_orange` via LEFT orange `取消` (strictly NEVER tapping the right blue button — P0 zero-spend fail-closed), record `triggerAnchor = tracker.lastName` in `recovery` trace and increment `tracker.marchDeployConfirmDismisses` + `lastMarchConfirmDismissRound` + `lastMarchConfirmAnchor` whenever `triggerAnchor` is `btn_world_march_deploy_blue` or `btn_world_gather_deploy_blue`, without affecting normal exit-game dialogs or speedup overflow dismissals.
-- (2) [Intel Confirm-Blocked Rollback & Bounded 4-Min Cooldown (`mod_intel.lua` + `mod_autoloop.lua`)] In `handleStaminaOrQueueFullModal` (top of `sMap`/`sAct`/`sExit`), detect `tracker.marchDeployConfirmDismisses >= 1`, roll back phantom `dispatched`/`tasksDone`/`summary` counts, persist `intel_march_confirm_blocked_until_ts` (+240s) immediately, emit `intel_march_deploy_confirm_blocked`, and exit March Formation cleanly via `<` without re-tapping `出征` or faking `staminaLow`/`allPinsCleared`; `mod_autoloop` honors `isIntelMarchConfirmBlocked()` across `canWakeIntelForGatherDeferral`, `priority_2e`, `qq_daily`, `guide` `intel_handoff`, and `standby_wake`, and clears it via `qaExtraLocks.intel` (`rt.applyQaClearCooldowns`).
-- (3) [Gather, Shared March & Guide/City Ops Confirm-Blocked Rollback (`shared_march.lua` + `mod_gather.lua` + `mod_city_ops.lua` + `mod_guide.lua`)] `shared_march.stepMarchDeploy` returns `"confirm_blocked"` (recording `tracker.recordTap` on every deploy tap); `mod_gather` rolls back phantom `gatherDispatched`/`worldMarchesSent`/`worldBeastHunts` in `sAct` & `sExit` and applies a bounded 240s `gather_march_deploy_confirm_cooldown` without bogus empty backoff; `mod_city_ops` rolls back phantom march/beast counts, backs out via `<`, and yields `march_deploy_confirm_blocked` (handled before `budget_expired` in `mod_guide`, emitting `guide_march_deploy_confirm_cooldown`).
-- (4) [`mumu1` `standby_wake` Late-Slice Trace Polish (`mod_autoloop.lua`)] Short-circuit `checkIntelLateSlice(r, "standby_wake")` BEFORE evaluating it whenever `intel` is already empty-locked (`isEmptyLocked`/`isIntelEmptyLocked`), stamina-low, confirm-blocked, policy-disabled/cooling, ready, or already woken in slice — eliminating spurious `intel_late_slice_deferred` traces after `intel_all_claimed`.
-- (5) [Offline Verification] Added `solo_autoloop_wave63_scenarios.json` (7 scenarios across 720p/16:9/20:9 covering Intel, Gather/Shared March, City Ops/Guide, autoloop deferral/standby/QA-clear, spurious late-slice suppression, and positive normal exit-game regression); preserves `gmide.economy.json` and `gmide.conditions.json` (`policyHash 739f3b0ac8b1a6f3`) verbatim.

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
