-- whiteout-autoloop v1.50.106 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.106 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 71 (P0 proactive zero-spend hardening on Arena `挑战列表` & Arena Defeat `失败` screen + `mod_gather` slow World cloud-wipe transition recovery + `qq_daily_sweep` 72s late-slice budget guard — 529 anchors, `58/58` suites `424/424` scenarios PASS across all 6 matrices, `crossSliceGlobalCount = 0`, `undefinedGlobalReadCount = 0`, ZERO spend!):
-- (1) [P0 Proactive Zero-Spend Hardening on Arena `挑战列表` & Defeat `失败` (`common_anchors.lua` + `common_nav.lua` + `mod_arena.lua` + `mod_autoloop.lua` + `mod_exploration.lua` + `mod_city_ops.lua` + `shared_formation.lua`, `mumu2_20261210_003212_bd98` C1–C2)] Extract invariant chest-independent `modal_arena_list_title_header` (`挑战列表` centered blue title text, `capture={1440,3200}`, `attach="center"`, `strictRegion=true`, `minScore=0.95`, `fallback=false`; Tier 2 full-corpus verified **9/9 TP score=1.0** across `1440x3200` + `1440x2560`, **0 FP** across full corpus + golden_corpus!) and player-independent Arena Defeat `arena_result_defeat_vs_badge` (`VS` badge on `#003563` dark navy Defeat panel, `capture={720,1280}`, `attach="center"`, `strictRegion=true`, `minScore=0.95`, `fallback=false`; Tier 2 full-corpus verified **4/4 TP score=1.0** across `720x1280` + `1440x2560`, **0 FP** across full corpus + golden_corpus, strictly rejecting Victory/Explore Defeat!). Add `nav.isArenaChallengeList` & `nav.isArenaResultScreen`, include both in `inSubscreen`, hard-block generic `btn_confirm_green` whenever `modal_upgrade_close_x` / Arena list / Arena result / `tracker.inArenaFlow` is active (and shield `btn_confirm_blue` in Arena contexts), dismiss BOTH Victory & Defeat strictly via safe bottom `(720,3085,attach="bottom")` `arena_result_exit` (well below orange `获得传说英雄` cash promo bar) with `outcome="victory"|"defeat"`, and add fail-closed cooling `挑战列表` shield (`close_arena_challenge_list_guard`) in `autoloop_hub`.
-- (2) [P1 Slow World Cloud-Wipe Transition Fix (`mod_gather.lua`, `mumu1_20261210_002701_4aa4`)] Extend post-switch `maxEnterTicks` `7 -> 12` (heartbeats at ticks 2/5/8/10), tag unresolved transition timeouts `world_transition_timeout`, and recover ONCE cleanly from `sExit -> sEnter` (`world_gather_transition_recovered`) when `hud_city_btn` renders in `sExit` with `0` dispatched instead of wasting the World switch empty-handed.
-- (3) [P1 `qq_daily_sweep` Late-Slice Budget Guard (`mod_autoloop.lua`, `mumu2_20261210_004359_2929`)] Add `w61.maxSliceQqDailySec = 72` & `w61.checkQqDailyLateSlice(r, source)` (0 new top-level locals, respecting `slicePeriodicBudgetEnabled`, emitting `qq_daily_late_slice_deferred`) on both `qq_daily_sweep` dispatch sites (`priority_1b2` & `priority_2d2`) so late slices (`>=72s`) never open Quick-Queue drawer right before slice end; preserves `gmide.economy.json` (`c5a10bf7912a70a1b4de9b2e611997f876e4ad241ca4ce7ec455e617353373c3`) and `gmide.conditions.json` (`739f3b0ac8b1a6f3`) verbatim.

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
    maxSliceQqDailySec = PARAMS.maxSliceQqDailySec,
    simulatedSliceElapsedSec = PARAMS.simulatedSliceElapsedSec,
    disableSliceExploreBudget = PARAMS.disableSliceExploreBudget,
    disableSlicePeriodicBudget = PARAMS.disableSlicePeriodicBudget,
    disableSliceIntelBudget = PARAMS.disableSliceIntelBudget,
    disableSliceResearchBudget = PARAMS.disableSliceResearchBudget,
    disableSliceGatherBudget = PARAMS.disableSliceGatherBudget,
    disableSliceQqDailyBudget = PARAMS.disableSliceQqDailyBudget,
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
