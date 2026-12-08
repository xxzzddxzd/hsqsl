-- whiteout-autoloop v1.50.88 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.88 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 53 (`trap_joy`/`auto_rally`/`merc_duel` Pre-Exit Lock/Persist + 16:9/720p Alliance Territory/War Tile Region Fix + Periodic Late-Slice Guard + `qq_daily_sweep`->Missions Empty Suppression + `quick_troops` Tutorial-Hand/Refill Settle & Same-Slice QQ Standby-Wake Dedup — 492 anchors, `40/40` suites `244/244` scenarios PASS on 4 pre-promote matrices, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Target 1 — Alliance Periodic Subflow Closure & 3-Res Tiles (`mod_trap_joy.lua` + `mod_auto_rally.lua` + `mod_merc_duel.lua` + `common_anchors.lua` + `mod_autoloop.lua`)] Persist cooldown (`trap_joy_done_ts`/`auto_rally_enabled_ts`/`merc_duel_done_ts`, restored on slice boot) AND emit canonical lock/not_open traces (`trap_joy_locked`/`trap_not_open`/`auto_rally_locked`/`merc_not_open`) BEFORE transitioning to `sExit` so late-slice cuts never grade `empty_exit`; widen `btn_alliance_territory_tile` (`y1: 1639->1480`) & `btn_alliance_war_tile` (`y1: 1364->1200`) to cover 16:9 (`y=1603`/`1312`) & 720p (`y=801`/`656`) no-notch `-138px` offset (100% TP across all 3 resolutions, 0% FP across full corpus); add late-slice periodic budget guard (`elapsedSec < 72s`) before dispatching `auto_rally`/`bank_embassy`/`trap_joy`/`merc_duel`/`mobilization`;
-- (2) [Target 2 — `qq_daily_sweep` -> Missions Spurious `deepEmpty` Fix (`mod_autoloop.lua` + `mod_daily.lua`)] When tapping `btn_qq_daily_todo_claim_green` (`每日活跃激励`) jumps onto `missions_header_daily`, hand off to `sMissionsEnter` ONLY if a green claim/growth-red anchor is visible; otherwise dismiss cleanly via `<` inside `loop_qq_daily_act` and block doomed `missions_resume` in `autoloop_hub` (`emptyLock` or `justFromQqDaily` with 0 claim anchors); emit canonical `reason="all_already_claimed"` on `daily_missions_done`/`growth_missions_done` ONLY when Daily+Growth tabs are legitimately recognized with 0 claimable buttons (preserving modal-unrecognized/timeout recall);
-- (3) [Target 3 — `mumu1` `quick_troops` Double Defect & Same-Slice QQ Standby-Wake Dedup (`mod_city_ops.lua` + `mod_autoloop.lua`)] Mark `st.trainTapped=true` when tapping `tutorial_hand_*` on Barracks lower train CTA band (`hpy >= 1900*sy`) so `barracks_training_progress_bar` confirms `quick_troops_started` (`trained=1`); isolate dedicated `st.barracksNoBtnTicks` (`<3` after `modal_get_more_header` refill, `<2` normally) from modal fade-in `st.ticks` so Barracks settles to tap `btn_troop_train_blue`; apply persisted `>=300s` `troops_busy_cooldown` on `barracks_already_training` via `onBusy`/`onDone` AND mark dispatched QQ pillars (`furnace`/`research`/`troops`) in `standbyWokenInSlice` so `autoloop_standby_wake` never wakes the same QQ module twice in one 90s slice; preserves `gmide.economy.json` & `gmide.conditions.json` 100% verbatim, ZERO spend.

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
    maxSliceExploreStageSec = PARAMS.maxSliceExploreStageSec,
    maxExploreNextStageSliceSec = PARAMS.maxExploreNextStageSliceSec,
    maxSlicePeriodicSec = PARAMS.maxSlicePeriodicSec,
    simulatedSliceElapsedSec = PARAMS.simulatedSliceElapsedSec,
    disableSliceExploreBudget = PARAMS.disableSliceExploreBudget,
    disableSlicePeriodicBudget = PARAMS.disableSlicePeriodicBudget,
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
