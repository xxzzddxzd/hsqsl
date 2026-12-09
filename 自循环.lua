-- whiteout-autoloop v1.50.99 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.99 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 64 (Intel Blizzard World-Button Retry & Non-Empty `world_switch_busy` + Busy-Streak Wipe Fix / Raised Denied Busy Schedules / Open Tab-1 Sibling Busy Refresh + Alliance Territory 720p Anchor Fix / 12h Wait-Timeout Backoff / `ISS-ce9996de` `#141` Non-Deadlocking 720p Warehouse Modal Close + Quick-Queue Daily Inline Themed-Subscreen Dismissal & Escalating 0-Claim Backoff + Gather 2.5x/1500s Cap & `postDefeatHeroCheck` Recruit Guard — 523 anchors, `51/51` suites `347/347` scenarios PASS across all 6 matrices, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [P1 `mumu2` `ea8a` Intel Blizzard Flicker (`mod_intel.lua` + `mod_autoloop.lua`)] Add `mod_gather`-parity `st.worldBtnMissTicks` (2 retries via `intel_world_btn_retry`) when `hud_world_btn` transiently misses on City HUD during 720p blizzard; persistent miss while `st.worldSwitches == 0` sets `st.exitReason = "world_switch_busy"` (treated non-empty in `commitIntelDoneOnce` -> ZERO bogus 1500s `intel_empty_visit_backoff`, bounded 60s `intel_world_switch_busy_cooldown`).
-- (2) [P1 Busy-Streak Wipe Fix + Policy-Denied Escalation + Tab-1 Sibling Busy Refresh (`mod_autoloop.lua`)] Preserve freshly-armed `streak=1` busy locks across `autoloop_hub` (`curCityUpgrades`/`curResearchYield`/`curTroopsYield` skip `resetBusyStreak` when `is*BusyLocked()` is already true, emitting `*_busy_streak_preserved`); raise ONLY policy-denied schedules (`CONSTRUCTION/RESEARCH: 600->900->1200->1800->2400s`, `TROOPS: 600->900->1200->1500->1800s`, speedup-allowed schedules 100% unchanged); add `w62.refreshDeniedSiblingBusyLock` inside `inspectOpenQuickQueueHandoff` to extend `<300s` expiring policy-denied sibling busy locks to `>=600s` without bumping streak (`qq_sync_sibling_busy_refresh`).
-- (3) [P1 `mumu2` `alliance:warehouse` Loop & `ISS-ce9996de` (`#141`) Modal Close Deadlock (`mod_alliance.lua` + `common_anchors.lua` + `mod_autoloop.lua`)] Persist 12h `alliance_warehouse_ts` + `cond_cd:alliance.territory_warehouse` on `st.territoryOpened and not st.warehouseDone and st.waitTicks >= 6` (`alliance_warehouse_timeout_backoff` + `subflow_exit reason="territory_wait_timeout"`); widen `alliance_territory_screen_marker` (`y1: 944->760`, tighten `y2: 1426->1250` eliminating 720p City HUD FP) & `btn_alliance_territory_warehouse` (`y1: 634->470`, `8/8 TP, 0/1,910 FP`); add shared non-deadlocking `M.dismissWarehouseModal` (`modal_get_more_close_x` -> `mobilization_milestone_modal_close_x` -> `modal_upgrade_close_x` -> `tryBackOrClose` -> `key:back`, matching 720p `(661,171)` & 20:9 `(1323,731)` at `score=1.0`) across `stepTerritoryWarehouse`, `sAction` (bounded `warehouseCloseTries`), `sExit`, solo exit, and `autoloop_hub` cooling fallback.
-- (4) [P1 `qq_daily_sweep` 0-Claim Churn & Inline Themed-Subscreen Dismissal (`mod_autoloop.lua`)] Replace fixed `300s` 0-claim cooldown in `sQqDailyAct` with persisted escalating `qq_daily_empty_streak` (`900->1800->3600s`, resets immediately on claim or handoff, cleared by `qaExtraLocks.qq_daily`); dismiss unrecognized themed subscreens inline via aspect-aware top-left back arrow `(92, isTall20x9 and 205 or 80)` (`qq_daily_dismiss_themed_subscreen`, `reason="unhandled_themed_subscreen"`).
-- (5) [P2 `world_gather` 2.5x/1500s Cap & `postDefeatHeroCheck` Guard (`mod_gather.lua` + `mod_autoloop.lua`) + Offline Verification] Raise `recordQueueFullBackoff` to `{1.0, 1.5, 2.0, 2.5}` capped at `1500s` (resets on dispatch); gate `postDefeatHeroCheck` bypass on `isReady("hero_recruit")` (else mark `post_defeat_hero_checked_ts` and skip guaranteed empty hero visit). Added `solo_autoloop_wave64_scenarios.json` (13 scenarios across 720p/16:9/20:9, incl. `ISS-ce9996de` `#141` tall close-X & `key:back` fallback proofs); preserves `gmide.economy.json` and `gmide.conditions.json` (`policyHash 739f3b0ac8b1a6f3`) verbatim.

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
