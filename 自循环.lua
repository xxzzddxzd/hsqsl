-- whiteout-autoloop v1.50.118 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.118 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 83 (`mumu2:ISS-8023b03c` `CROSS_SLICE_MACRO_LOOP::loop_intel_exit::intel_pin_green_skull` + `mumu2:ISS-179dad76` `LOW_DISPATCH_COVERAGE::alliance` — 543 anchors, `81/81` suites `551/551` scenarios PASS, `crossSliceGlobalCount = 0`, `undefinedGlobalReadCount = 0`, ZERO spend!):
-- (1) [`mumu2:ISS-8023b03c` Fix 1 — Unwinnable Intel March Guard (`march_low_win_chance_red` / `本次出征胜算较低`), Searchlight XP Bar FP Exclusion, Exit Headroom & Deadlock-Wake Anti-Loop (`common_anchors.lua`, `mod_intel.lua`, `mod_autoloop.lua`, 0 new closure locals)] Live `mumu2` forensics (`w83_mumu2_forensic_02_intel_map.png` & `w83_mumu2_forensic_05_march_screen.png`) proved 4 compounding root causes: (a) sole remaining Gold Skull pin `新手悬赏：16号` (`(356,756)`, rec power `454,284` vs max march `305,888`) displayed red `本次出征胜算较低` yet was blindly deployed every slice (losing troops `2,144,748 -> 2,143,920`, refunding stamina, never clearing pin); added lossless `march_low_win_chance_red` (`attach="top"`, `strictRegion=true`, 0% FP on green `本次出征胜券在握`) and aborted BEFORE deploy (`intel_march_low_win_chance_skip`), blacklisting the pin, backing out via `<`, reopening Intel once for remaining winnable pins, and committing escalating `intel_only_unwinnable_pins` (`1800->3600->7200s` `intel_unwinnable_until_ts` + `intel_cleared_until_ts` unlocking `world_gather`!); (b) legacy `intel_pin_green_skull` (`y2=2520`, `sim=86`, no `strictRegion`) false-hit the bottom Searchlight XP bar `[7] 87/90` at `(218,1077)`, wasting 11s and swallowing `<`; capped all 7 legacy 20:9 `intel_pin_*` anchors at `y2=2360` (`<=1020` @ 720p, `strictRegion=true, fallback=false, minScore=0.95`, `intel_pin_green_skull` `sim=90`, `intel_pin_grey_skull` `sim=92`); (c) tightened Intel mid-flow yield `58s/7.5rd -> 50s/9.0rd` and pre-committed `intel_done` before `sExit`; (d) bounded cross-slice `intel_deadlock_wake_for_gather` to `<=2` wakes/600s without clear (`intel_deadlock_wake_suppressed`, `600s` cooldown unblocking `world_gather`).
-- (2) [`mumu2:ISS-179dad76` Fix 2 — Promote Signal-Gated / Help-Bubble / Overdue `alliance` to Priority 1b1c (`mod_alliance.lua`, `mod_autoloop.lua`, 0 new closure locals)] Root cause: `alliance` sat at Priority 2c behind heavy `research`/`troops`/`qq_daily_sweep`/`intel` fairness (hitting `hub_late_slice_deferred` at `elapsedSec=68..85s >= 64s` for 15+ consecutive runs!), AND floating City HUD green handshake `12` bubble (`btn_city_embassy_help_bubble`, 2/2 TP on live `mumu2`) physically occluded `signal_hud_alliance_red`. Added `btn_city_embassy_help_bubble` (`hud_help_bubble`) signal detection to `mod_alliance.hasAnyDueSubflow` and promoted hot-signal (`hud_red_badge`/`hud_help_bubble`) or deferred/overdue (`alliance_late_deferred_ts` / `>=1800s` since `last_alliance_dispatch_ts`) `alliance` to **Priority 1b1c** (right after `missions`, BEFORE `qq_daily_sweep`, `guide`, and `gather`/`intel` fairness) while preserving all policy/economy/`gated_standby`/64s late-slice gates; added 9-scenario `solo_autoloop_wave83_scenarios.json`; preserves `gmide.economy.json` verbatim.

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
    maxArenaNextBattleSliceSec = PARAMS.maxArenaNextBattleSliceSec,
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
    testWave56116Migration = PARAMS.testWave56116Migration,
    stopWhenIdle = PARAMS.stopWhenIdle,
    allowExit = PARAMS.allowExit,
})

rt.run(entryState)
