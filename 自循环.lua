-- whiteout-autoloop v1.50.94 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.94 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 59 (Guide Construction-Busy Decoupling + Guide-Before-Gather Anti-Starvation & 1-Slot Gather Reservation + Extended MuMu Cloud/Pan Settle + Early World `行军 X/Y` Full Short-Circuit & Stale-Lock Clear + `qq_daily_sweep` Gated-Row `daily_standby` Alignment + `alliance.shop` Dynamic `currency.alliance_coin` Economy Pre-Entry Gate — 522 anchors, `46/46` suites `294/294` scenarios PASS on all 6 matrices, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Objective 1 — `ISS-5cd2fccb` `mumu1` `QUEST_TRACKER_STALLED::guide` (`mod_autoloop.lua` + `mod_guide.lua` + `mod_city_ops.lua` + `mod_gather.lua`)] (a) Separate proven guide construction-busy (`guide_construction_busy_until_ts`, set ONLY when `guide` itself hits Builder 1 busy) from `furnace_climb`'s `construction_busy_until_ts` so `restoredConstructionBusy`, `markConstructionBusy`, and `autoloop_standby_wake` NEVER starve non-building quests (`击杀1只6级野兽`) during 3h+ Embassy/Furnace upgrades (while preserving proven building-quest busy locks and fixing standby fallback line 4647 to use `guideDefeatAllowed`); (b) Elevate `Priority 1c` (`guide_chapter_priority`) ahead of `Priority 1d` (`world_gather` fairness lane), export `modGather.readWorldMarchQueueRatio` for live World `行军 X/Y` evaluation BEFORE stale `march_queue_full_until_ts` can abort `onWorldBeastSearchUi` (clearing stale `march_queue_full_until_ts` + emitting `guide_world_march_slot_open` whenever live OCR proves `used < max`, while short-circuiting `used >= max` via `guide_world_march_queue_full` + busy-neutral `march_queue_full` yield and persisting `guide_world_quest_needs_march_until_ts`), and dynamically reserve 1 march slot in `mod_gather.lua` (`world_gather_queue_busy` + `onQueueReserved` waking `guide` without locking `march_queue_full_until_ts`) while a World Beast quest is active; (c) Extend empirically measured MuMu transition settles (`guide_cloud_transition_settle` `<=6` ticks × `1000ms` ≈ 8–9s, `world_return_cloud_settle` `<=6` ticks × `1000ms` ≈ 8–9s, `guide_world_card_settle` `<=4` ticks = 2.6s re-armed after World tutorial hands & `world_beast_prereq_goto_blue`, and `world_search_pan_settle` `<=2` ticks before `-` step-down), exempting quiet settle heartbeats from `guideRounds` budget.
-- (2) [Objective 2 — `mumu1_20261209_073313_afaa` `qq_daily_sweep` (`mod_autoloop.lua`)] Emit canonical `reason = "daily_standby"` when only known gated rows remain (`gatedKnownRowRed = true`, `unhandledRowRed = false`), preserving `gatedKnownRowRed`/`gatedReason` trace telemetry while aligning 100% with `gameProfile.js` busy-neutral `qq_daily_sweep_done:daily_standby` (keeping `daily_standby_unactionable_red` strictly for unknown red rows).
-- (3) [Objective 2b — L0 Addendum `alliance.shop` Economy Gate (`mod_alliance.lua` + `gmide.conditions.json`)] Dynamically gate `alliance.shop` in BOTH `M.hasAnyDueSubflow` (`shopDue`) and Alliance Hub step ⑤ (`btn_alliance_shop_tile`) on `r.canSpend("currency.alliance_coin", { context = "alliance_shop_gate", allowWhenUnconfigured = true })` so when `gmide.economy.json` denies `currency.alliance_coin` (`policyHash: f6ca01db1d6ac19e`), `autoloop_hub` NEVER opens Alliance Hub without a HUD red dot and NEVER taps `btn_alliance_shop_tile` (`module_condition_skipped:economy_policy_denied`). Preserves `gmide.economy.json` 100% verbatim & unstaged, ZERO spend.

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
