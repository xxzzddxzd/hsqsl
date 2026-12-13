-- whiteout-autoloop v1.50.116 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.116 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 81 (`mumu1:ISS-0ddea134` + `mumu2:ISS-1e6f5d4b` + `mumu1:ISS-94b1cce3` + `mumu2:ISS-50716ee1` + `exploration` 60%->100% Arena cross-slice combat resume — 542 anchors, `79/79` suites `535/535` scenarios PASS, `crossSliceGlobalCount = 0`, `undefinedGlobalReadCount = 0`, ZERO spend!):
-- (1) [`mumu1:ISS-0ddea134` Fix 1 — `qq_daily_sweep` Inline Free Explore Idle-Chest Claim While Defeat-Locked + `tutorial_hand_dr` Occlusion Fallback + 1-Tick Subscreen Settle (`common_anchors.lua`, `mod_exploration.lua`, `mod_autoloop.lua`, 0 new closure locals)] Hardened lower-pill static `explore_idle_chest_pill_green` (`y=1721..1767`, `localGradient<=13`, sparkle/bounce/AA-immune, 8/8 TP across `1440x2560` & `720x1280`, 0 FP); un-gated Explore Hub recognition in `loop_qq_daily_act` from `allowExplore` / `isExploreDefeatLocked()` so tapping `探险挂机收益 已达上限` while defeat-locked claims the FREE idle chest INLINE (`explore_idle_chest_pill_green` or right-quadrant `tutorial_hand_dr`/`dl` occlusion fallback `qq_daily_explore_chest_tap_hand` -> `btn_explore_claim_chest`, 0 `btn_explore_battle` combat taps!), exits `<`, and reopens Quick-Queue (`qq_daily_reopen_after_explore_chest`) to sweep `仓库补给` & `丰盛的招待` in the same visit; added identical right-quadrant hand occlusion fallback (`explore_chest_tap_hand`) in `mod_exploration.lua` + 1-tick `qq_daily_subscreen_settle` fade-in guard before `qq_daily_dismiss_unhandled_subscreen`.
-- (2) [`mumu2:ISS-1e6f5d4b` Fix 2 — 4-Factor Zero-Spend Troop-Ratio Confirm Deploy + Unknown-Confirm Pin-Skip + Cross-Slice Gather Unblock (`common_anchors.lua`, `common_nav.lua`, `mod_intel.lua`, `mod_autoloop.lua`)] Extracted `modal_march_troop_ratio_confirm_blue` (co-anchored with LEFT orange `取消` rim + bright pale `今日不再提示！` band + blue `出征`, strictly rejecting `无网络` & `确认退出游戏吗?` at `sim=96`, 4/4 TP across 720p & 1440p) & `modal_march_troop_ratio_dont_remind_box` (4/4 TP); added 4-factor zero-spend handler in `common_nav.lua` checking `[ ] 今日不再提示！` (`march_troop_ratio_dont_remind_checked`) then tapping blue `出征` (`march_troop_ratio_confirm_deploy`) while keeping fail-closed orange `取消` for all other confirm modals; added 1x pin-skip reopen on unknown confirm modals in `mod_intel.lua` + cross-slice `world_gather` unblock on sustained confirm-block `streak >= 3`.
-- (3) [`mumu1:ISS-94b1cce3` + `mumu2:ISS-50716ee1` Fix 3 — Flaming Completed Pin Check v2, Clock-Immune High-Tier Pins, Single-Tap `goto_view` Settle, Anti-Ping-Pong Silent Queue-Full Fallback & 58s/7.5rd Exit Headroom (`common_anchors.lua`, `mod_intel.lua`, `mod_autoloop.lua`)] Extracted `intel_pin_completed_check_v2` (flaming-orange completed `✓`, 0 FP), `intel_pin_gold_swords`, `intel_pin_blue_swords_v2`, `intel_pin_purple_tent`, & `intel_pin_purple_skull_v2` (clock-badge-immune, 100% TP across 3-res); added 1-tick `intel_goto_view_settle` guard preventing 2x `btn_intel_goto_view_blue` double-taps, 3-tick `intel_march_deploy_wait` post-attack settle switching to zero-march Adventure crossed-swords (`intel_world_attack_no_deploy`) with immediate open-card dismissal (`intel_reopen_after_no_deploy`) + `suppressWorldCardReentry` anti-ping-pong guard eliminating `loop_intel_map <-> loop_intel_act` loops, and widened `intel_slice_budget_yield` headroom (`68s/4.5rd -> 58s/7.5rd`) so slow 720p `loop_intel_exit` always completes cloud return before slice cutoff.
-- (4) [`exploration` 60%->100% Fix 4 — Cross-Slice Arena Live-Combat Persistence, Battle #2 Slice-Budget Yield & One-Shot Stale Lock Migration v2 (`common_nav.lua`, `mod_arena.lua`, `mod_autoloop.lua`, 0 new closure locals)] Persisted `arena_combat_active_until_ts` (+180s) on `arena_battle_start` / `enterCombatCritical` (cleared on finish / result / hub / city), exported `sArenaCombat`, preempted `explore_live_combat_resume` with `arena_live_combat_resume` (`group="arena"`, crediting canonical `arena_battle_done(resumed=true)` instead of empty `explore_done(reason="returned_to_arena")`), added `maxArenaNextBattleSliceSec=45` yield before battle #2+ (`arena_next_battle_slice_yield`), and added one-shot `wave56116_qq_intel_migrated_v2` clearing stale `explore_chest_empty_until_ts`, `qq_daily`, & `intel` locks once (`wave56116_stale_locks_migrated`); added 15-scenario `solo_autoloop_wave81_scenarios.json`; preserves `gmide.economy.json` verbatim.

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
