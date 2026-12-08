-- whiteout-autoloop v1.50.77 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.77 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 42 (P1 `ISS-bac21c24` / `hsqsl#87` `regular_events` 30m check CD + >=1h persisted backoff & `ranked_events` coupling + `rt.shouldRun`/`rt.getModuleParam` wiring + P1 `ISS-fce37b84` / `hsqsl#85` `daily_missions` 720p fade/growth-switch settle, empty-daily Growth probe & >=30m persisted backoff + `<85%` `world_gather` 720p magnifier anchor/settle/reopen/transient-miss fixes + `research:tab1` prereq-locked `research_tab_skipped` busy_lock & non-premature lock preservation — 430 anchors, `30/30` suites = `150/150` PASS!):
-- (1) P1 `ISS-bac21c24` (`hsqsl#87` `regular_events` 16:9 paid-tab backoff & `ranked_events` 5-min re-entry root cause): Updated `gmide.conditions.json` (`regular_events` `cooldownSec: 180 -> 1800`, `policyHash: 592b96b46b647b2c`, preserving all 11 existing operator overrides verbatim); wired `M.readRegularEventsPolicy`, `rt.shouldRun("regular_events")`, `rt.getModuleParam`, and `rt.markModuleCondition("regular_events", ...)` across `mod_daily.lua`/`mod_autoloop.lua`/`mod_ranked_events.lua`/`shared_event_claim.lua`; raised check CD to `>=1800s` (30m) and empty/paid-tab backoff to `3600->5400->7200s` (`>=1h`) in `cond_cd:regular_events` + `al_eu_events` + `event_hub_paid_or_empty_until_ts`; coupled `ranked_events` so it NEVER re-enters the shared Regular Events Hub during `regular_events` backoff and hardened P0 `DEFAULT_PAID_HAZARD_ANCHORS` (`hazard_turntable_paid_spin_yellow`, `btn_buy_use_yellow`, `paid_tab_policy_denied`);
-- (2) P1 `ISS-fce37b84` (`hsqsl#85` `mumu2` 720p `daily_missions` empty runs): Added 1-tick fade-in settle (`dailyFadeSettleTicks`) and 1-tick Growth-tab switch settle (`growthSwitchSettleTicks`, fixing `001618` r8->r9 lingering header abort), bounded empty-daily adjacent `成长任务` tab probe (`missions_tab_growth_probe`), 2-miss `sEnter` 720p HUD flicker tolerance, and escalated `EMPTY_BACKOFF_SCHEDULE.missions = { 1800, 3600, 7200 }` (`30m->1h->2h`) synced with `cond_cd:daily_missions` (protecting against persistent activity-chest HUD badges while resetting immediately on any claim);
-- (3) `world_gather` 720p reliability (`mumu2 005318_72ad` + `114507_b83e`): Extracted lossless `world_btn_search_magnifier_720p` (`capture={720,1280}`, `attach="bottom_left"`, `strictRegion=true`, 13/13 TP across 720x1280/1440x2560/1440x3200, 0/1,391 FP across 1,404 PNGs), added pre-dispatch `queue_full` busy-lock check, 2-tick `hud_world_btn` blizzard retry (fixing tick-1 `114507` exit), 1-tick World Map settle before magnifier fallback, and 1-shot `loop_gather_search` magnifier reopen retry (`world_gather_reopen_search`, fixing dropped-first-tap `005318`);
-- (4) `research:tab1` (`mumu1` `113324`/`113701`/`235906`): Stopped `mod_autoloop.lua` from wiping `research_prereq_locked_until_ts_v2` & `research_tab_locked_until_v1_*` when a building upgrade merely *starts* (Builder 1 just became busy — locks still auto-clear on `st.builder1Idle` / `researchStarted`), extended busy per-tab TTL to `3600s` (including fully prereq-locked Tab 2), and emitted `research_tab_skipped` (`all_remaining_prereq_locked`) when a tab finishes with `candidates==0` + visually verified grey-node `btn_research_prereq_goto_blue` (`locked>=1`, `greySeen>=1`) while Builder 1 is busy; `gmide.economy.json` (`81c8d3a8c31a9c82`) 100% verbatim, ZERO spend.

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
    allowDaily = PARAMS.allowDaily,
    allowBag = PARAMS.allowBag == true,
    allowSurvivors = PARAMS.allowSurvivors,
    allowIntel = PARAMS.allowIntel,
    allowGather = PARAMS.allowGather,
    maxIntelTasks = PARAMS.maxIntelTasks,
    stopWhenIdle = PARAMS.stopWhenIdle,
    allowExit = PARAMS.allowExit,
})

rt.run(entryState)
