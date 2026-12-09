-- whiteout-autoloop v1.50.97 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.97 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 62 (Wave 89 ESC-146 `rt.applyQaClearCooldowns` Adoption + `guide` Construction-Busy Anti-Amnesia `guide_quest_needs_builder_until_ts` + `guide` `march_queue_full` Cooldown Alignment & `guide_progress` Guard + Denied-Speedup Busy-Lock Escalation Schedules + `world_gather` 600s Condition Alignment + `mumu1:ISS-ca275541` #139 Stale Blocked Radial Ping-Pong Elimination — 523 anchors, `49/49` suites `327/327` scenarios PASS across all 6 matrices, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Target 1 — Wave 89 (`ESC-146`) `rt.applyQaClearCooldowns` Adoption (`mod_autoloop.lua`)] Replace the manual 56-line `rt.shouldClearQaCooldown` loop with canonical `rt.applyQaClearCooldowns(qaCooldownMap, { aliases, persistPrefixes = { "al_cd_", "al_eu_", "al_es_" }, onClear })`, unioning `persistedCooldowns`/`emptyUntilTs`/`emptyStreak`/`cond_cd:*` and standalone `qaExtraLocks` (including `alliance_warehouse_ts`/`alliance_apply_ts`, `guide_quest_needs_builder_until_ts`, `*_busy_streak`) while remaining a fast zero-overhead no-op on `stable`.
-- (2) [Target 2 — `phone` & `mumu2` `guide` Construction-Busy Amnesia Churn Elimination (`mod_autoloop.lua`)] Persist 2h `guide_quest_needs_builder_until_ts` when `markConstructionBusy(..., { fromGuide = true })` confirms a building quest (preserved across `construction_busy_until_ts` expiry, cleared immediately on `b1IdleNow`, `prereq_training_busy`, `city_upgrade_started`, speedup harvest, non-building `guide` yields, or QA clear), and re-sync `guide_construction_busy_until_ts` + `guide` cooldown on `furnace` busy refreshes while keeping `hasVisibleClaimableQuestReward` unblocked and non-building quests (e.g. `mumu1` Lv.6 beast hunt) unaffected.
-- (3) [Target 3 — `mumu1` `guide` `march_queue_full` Churn Elimination (`mod_autoloop.lua`)] Persist `guide_world_quest_needs_march_until_ts`, clear building-quest markers, align `guide` cooldown to full `gatherCd` (`march_queue_full_cooldown` emits `guideCooldownSec`), and guard `guide_progress` fallback & Priority 1c/standby wake with `(not guideBlockedOnMarchFull or hasVisibleClaimableQuestReward)`.
-- (4) [Target 4 — Denied-Speedup Busy-Lock Escalation Schedules (`mod_autoloop.lua`)] Keep short caps when speedups are allowed (`{360,540,720}` / `{300,480,600}`) and escalate cleanly ONLY when `speedup.build`/`speedup.research`/`speedup.train` is policy-denied or exhausted (`{360,540,720,1200,1800}`, `{300,480,720,1200,1800}`, `{300,480,720,1080,1500}`), preserving streaks 1–2 and all instant idle/start streak resets.
-- (5) [Target 5 — Dashboard Conditions Alignment (`gmide.conditions.json` `policyHash 739f3b0ac8b1a6f3`)] Raise `world_gather.cooldownSec` `480 -> 600` via `module_conditions_set` (`0` actionable recommendations), preserving `targetMineLevel=6`, `resourcePriority="auto_balanced"`, `reserveMarchSlots=0`, all 12 other overrides, and `gmide.economy.json` verbatim.
-- (6) [Target 7 — `mumu1:ISS-ca275541` (`#139`, `mod_city_ops.lua`)] Add `isStaleBlockedRadial(r)` in `registerFurnaceClimbFlow` so a lingering/occluded training/speedup radial (`tutorial_hand_dl` over `btn_building_radial_instant_lightning` with `btn_building_radial_train` occluded) is safely dismissed ONCE via open snow `(200,1400)` without entering `sAct` or tapping diamonds, plus cap zero-progress `furnace_climb_loop_reopen` (`reopenCount >= 2`) to eliminate 0-action `loop_furnace_open <-> loop_furnace_act` ping-pong `STATE_IDLE_TIMEOUT`.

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
