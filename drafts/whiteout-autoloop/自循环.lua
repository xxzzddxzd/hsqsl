-- whiteout-autoloop v1.50.108 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.108 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 73 (Universal Pace-Aware Slice-Budget Architecture, Hero/Intel Mid-Flow Budget Yields & Frost-Immune Scrolled Alliance Donate Anchor — 532 anchors, `60/60` suites `452/452` scenarios PASS across all 6 matrices, `crossSliceGlobalCount = 0`, `undefinedGlobalReadCount = 0`, ZERO spend!):
-- (1) [Pillar 1 — Universal Pace-Aware Hub Late-Slice Dispatch Gate (`mod_autoloop.lua` `w61`, 0 new top-level locals)] Add `w61.evalPaceBudget` (`sliceWindowSec=90`, observing real device pace `estSecPerRound=clamp(elapsed/curRd, 1.5, 8.0)` once `curRd>=4` & `elapsed>=12`) gating ALL fresh City HUD dispatches (NEVER gating `*_resume` recovery dispatches), `inspectOpenQuickQueueHandoff`, `qq_daily_sweep` handoffs (`hero`/`intel`/`arena`/`alliance`, 35s retry cooldown), and `autoloop_standby_wake` (`maxSliceStandbyWakeSec=68`, `minNeedRounds=6` + per-candidate tier checks): `research` (36s/12rd), `explore` push (42s/12rd), `intel` (56s/9rd), `gather` (56s/8rd), `hero` (60s/8rd), `events` & periodic subflows (`ranked_events`/`macro_plan`/`mobilization`/`trap_joy`/`auto_rally`/`bank_embassy`/`merc_duel`/`arena`/`store`/`hero_equip`/`player`/`favorites`/`trials`/`rank`/`truck`/`accel_ops`, 62s/7rd), `city_queue` (`furnace`/`quick_troops`/`alliance`/`guide`, 64s/7rd), `quick_modal` (`chief_orders`/`qq_daily_sweep`/`vip`/`missions`/`checkin`/`harvest_feast`/`bag`/`hospital`, 68s/6rd), and `fast_hud` (`survivors_arrival`/`survivors`/`mail`/`red_packet`/`explore_red`, 74s/4rd), deduplicating `hub_late_slice_deferred` / `<mod>_late_slice_deferred` once per group per slice.
-- (2) [Pillar 2 — Pace-Aware Mid-Flow Yield Checkpoints (`mod_autoloop.lua` + `mod_hero.lua` + `mod_intel.lua`)] Add shared `w61.shouldYieldMidFlow(r, hardSec, exitRounds)` wired to `mod_hero` (`72s/4.5rd`: clean Hero Detail yield right after `hero_star_up_exit`/`hero_story_closed` or before new subflows + between recruit pulls, 45s short cooldown on all yields), `mod_intel` (`68s/4.5rd`: isolated `sMap` check after `dispatched>0 or claimed>0` yielding cleanly to `sExit` with `intel_slice_budget_yield` + 45s short cooldown without touching any march-confirm logic), `mod_daily.registerEventsFlow` (`72s/4.0rd`), and `mod_research` (`68s/6.0rd`).
-- (3) [Pillar 3 — Frost-Immune Scrolled `联盟捐献` Quick-Queue Daily Icon (`common_anchors.lua` + `mod_autoloop.lua`)] Extract lossless right-interior `quick_queue_daily_alliance_icon_v3` (`capture={1440,2560}`, `attach="left"`, `region={88,800,106,1760}`, `similarity=90`, `minScore=0.95`, `strictRegion=true`, `fallback=false`; Tier-2 verified 36/36 TP score=1.0 across 720x1280/1440x2560/1440x3200, 0/2,033 corpus FP + 3/3 TP 0/119 `golden_corpus` FP = 0.00% FP across 2,191 lossless PNGs) and prioritize `v3 -> v2 -> v1` in `sQqDailyAct` Priority 3d; preserves `gmide.economy.json` (`c5a10bf7912a70a1b4de9b2e611997f876e4ad241ca4ce7ec455e617353373c3`) and `gmide.conditions.json` (`739f3b0ac8b1a6f3`) verbatim.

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
