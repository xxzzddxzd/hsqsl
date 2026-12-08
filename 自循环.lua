-- whiteout-autoloop v1.50.86 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.86 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 51 (100% Node-Health Closure on `events` / `ranked_events` + `mumu2` `explore` `truncatedTail` Slice-Budget Elimination + `mumu1` Builder-1 Progress-Bar Busy/Idle Disambiguation, Post-Upgrade Speedup-Denied Fast Exit & 3-Queue Consecutive Busy-Lock Escalation — 476 anchors, `38/38` suites `225/225` scenarios PASS on BOTH `entry.lua` & `candidate/script.lua` normal + `--dry-commit`, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Pillar 1 — `events` / `ranked_events` 100% Closure (`shared_event_claim.lua` + `mod_daily.lua` + `mod_ranked_events.lua` + `mod_autoloop.lua`)] (a) Added tab-invariant 3-res `events_regular_title_3res` to `sharedEventClaim.isEventHubScreen` (strictly excluding Arena `探险竞技场` & non-event screens) so post-swipe Event Center tabs on `720x1280`/`1440x2560`/`1440x3200` remain recognized after Tab-1 `日历` scrolls off-screen left (`mumu2_20261208_165235_a626`); (b) In `mod_daily.registerEventsFlow` & `mod_ranked_events`, emit canonical `reason="no_claimable"` ONLY when `stepClaim` genuinely completes a full hub scan (`status=="event_claim_empty" and detail=="no_free_claims" and claimed==0`, keeping `duration_cap` & `waitTicks` timeouts unmasked!) and persist >=2h (`7200s`) `event_hub_paid_or_empty_until_ts` coupled across `events` & `ranked_events`; aligned `mod_ranked_events.stepRankedEventClaim` with all real `shared_event_claim.stepClaim` statuses (`tab_switched`, `tab_swiped`, `dismissed_banner`, `paid_hazard_skipped`, `event_claim_done`, `event_claim_empty`);
-- (2) [Pillar 2 — `mumu2` `explore` `truncatedTail` Elimination (`mod_autoloop.lua` + `mod_exploration.lua`)] (a) Track slice elapsed time (`sliceStartTs` / `getSliceElapsedSec`) in `mod_autoloop`: defer `explore` stage-push dispatches & `standby_wake` past `42s` (`explore_late_slice_deferred`, allowing quick chest-only claim if chest ready while deferring battle push in `sHub`) so stages launch fresh early in the next slice with full 90s headroom; (b) In `mod_exploration` (`sCombat` & `M.register`), yield cleanly to City via `btn_explore_return_city` (`explore_next_stage_slice_yield`) instead of chaining `btn_explore_next_stage` when elapsed `> 40s`, and tighten live combat poll interval `2000ms -> 1200ms` (cap `65` ticks);
-- (3) [Pillar 3 — `mumu1` Builder-1 Disambiguation, Post-Upgrade Fast Exit & 3-Queue Busy Escalation (`common_anchors.lua` + `shared_queue.lua` + `mod_city_ops.lua` + `mod_research.lua` + `mod_autoloop.lua`)] (a) Full-corpus audit proved legacy `quick_queue_builder1_busy_go` false-matched truly IDLE Builder 1 (`p5_phone_accel_ops_02_qq_open.png`, `mumu1_164307`/`164839`/`165421`)! Extracted two 3-res construction progress-bar anchors `quick_queue_builder1_progress_green` & `quick_queue_builder1_progress_track` (6/6 TP across 20:9/16:9/720p, 0% FP on IDLE & non-QQ corpus) and centralized `sharedQueue.classifyBuilder1State` across `shared_queue`, `mod_city_ops`, `mod_research`, and `mod_autoloop`: progress bar overrides any red dot (`busy`), absent progress bar + idle red dot resolves `idle` (fixing `inspectOpenQuickQueueHandoff` idle-builder lockup!), and legacy busy-only mocks stay 100% compatible; (b) Right after `city_ops_building_upgrade` commits on clean City HUD with `speedup.build` policy-denied, `loop_furnace_act` fast-exits via `upgrade_started_speedup_denied` + silent `furnace_post_upgrade_busy_lock` (preserving `S` upgrade verdict, eliminating 5 wasted rounds in `mumu1_165805_2510`); (c) Consecutive busy-lock escalation persisted strictly in `rt.persist` (`construction_busy`: `360->540->720s`, `research_busy`/`troops_busy`: `300->480->600s`, immediately reset on progress or QQ idle observation) + full 3-queue cross-sync inside `inspectOpenQuickQueueHandoff`; preserves `gmide.economy.json` & `gmide.conditions.json` 100% verbatim, ZERO spend.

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
    simulatedSliceElapsedSec = PARAMS.simulatedSliceElapsedSec,
    disableSliceExploreBudget = PARAMS.disableSliceExploreBudget,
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
