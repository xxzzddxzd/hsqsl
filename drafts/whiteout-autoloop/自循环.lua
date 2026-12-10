-- whiteout-autoloop v1.50.107 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.107 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 72 (5-pillar reliability & tail-truncation elimination + Pillar 2C/2D VIP2 Addendum — 531 anchors, `59/59` suites `440/440` scenarios PASS across all 6 matrices, `crossSliceGlobalCount = 0`, `undefinedGlobalReadCount = 0`, ZERO spend!):
-- (1) [Pillar 1 — Eliminate Remaining Mid-Slice Tail Truncations (`mod_autoloop.lua` + `mod_daily.lua` + `mod_hero.lua`)] Add `w61` late-slice budget guards (`maxSliceEventsSec=66`, `maxSliceVipSec=72`, `maxSliceHeroSec=64`, `maxSliceStandbyWakeSec=76`, 0 new top-level locals) gating Priority 2b/2c2/2d, `qq_daily_handoff -> hero`, and `autoloop_standby_wake` (`standby_wake_late_slice_suppressed`), plus clean mid-flow `shouldYieldForSliceBudget` (`>=76s` or `<=5` rounds remaining) inside `mod_daily.registerEventsFlow` (`events_slice_budget_yield`) and `mod_hero.registerFlow` (`hero_slice_budget_yield`) using short 45s cooldown when 0 actions occurred.
-- (2) [Pillar 2 + 2C/2D Addendum — Active Gold `V VIP2` Detection, Free Daily VIP Chest & Paid-Dot Cooldown (`common_anchors.lua` + `mod_daily.lua` + `mod_autoloop.lua`)] Extract lossless digit-/red-dot-agnostic `hud_btn_vip_active_gold` (`capture={720,1280}`, `attach="top"`, `strictRegion=true`, `minScore=0.95`, `fallback=false`), tighten `hud_btn_vip` (`similarity=92`, `strictRegion=true`, `minScore=0.95`, `fallback=false`, eliminating `y=135` roof FP), chain `hud_btn_vip -> hud_btn_vip_active_gold -> signal_hud_vip_red` in `registerVipFlow`; add lossless free daily VIP chest anchor `btn_vip_daily_free_chest_green` (`capture={720,1280}`, `attach="bottom_right"`, `strictRegion=true`, `minScore=0.95`, `fallback=false`, `y2=815` >=190px above `US$9.99` `BtnBuy` at 720p, 0 FP) guarded by `isVipSpendHazardOpen`, safe bottom-left `(120,3060,attach="bottom")` `prompt_tap_to_exit` reward-banner dismissal (`daily_vip_dismiss_reward_banner`), canonical `daily_vip_done` telemetry, `vip_daily_claimed_cooldown` (`14400s` persisted `vip_daily_claimed_until_ts` gating Priority 2b & `standby_wake` + `qaExtraLocks.vip`), and `EMPTY_BACKOFF_SCHEDULE.vip = {3600, 7200, 14400}`.
-- (3) [Pillar 3 — `qq_daily_handoff -> hero` Drawer-Close Settle Race (`mod_hero.lua` + `mod_autoloop.lua`)] Close lingering Quick-Queue drawer in `mod_hero` `sEnter` without burning `enterMisses` (`hero_enter_close_quick_queue`, `<3`), add `signal_hud_hero_red` fallback, pace City HUD settle (`450ms` sleep up to 4/5 ticks instead of premature `enterMisses>=2` skip), and extend `qq_daily_handoff -> hero` `closeQuickQueue` to `delay+550`.
-- (4) [Pillar 4 — Streak-Scaled Explore Defeat Unlock (`mod_autoloop.lua` `w62`)] Require streak-scaled persisted cumulative combat-power upgrade pts (`explore_defeat_upgrade_pts`: 2/5/8/12 pts for streak 1/2/3/4+, Star/Gear=3, Skill=2, Level=1) before clearing active `explore_defeat_until_ts`, and keep `explore_defeat_streak` unchanged on `hero_upgraded` unlock (resetting ONLY on actual `victory`).
-- (5) [Pillar 5 — Escalate Sustained `march_queue_full` Streaks (`mod_autoloop.lua` + `mod_gather.lua`)] Escalate unified Lv.5+ `march_queue_full` tiers to `{900, 1800, 2700, 3600}` (`15m->30m->45m->60m`, preserving fast 900s streak=1 & `base<600` unchanged) and guard `qq_daily_handoff -> intel` when `intel_march_queue_full_streak >= 1` and `not isReady("intel")`; preserves `gmide.economy.json` (`c5a10bf7912a70a1b4de9b2e611997f876e4ad241ca4ce7ec455e617353373c3`) and `gmide.conditions.json` (`739f3b0ac8b1a6f3`) verbatim.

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
    maxSliceEventsSec = PARAMS.maxSliceEventsSec,
    maxSliceVipSec = PARAMS.maxSliceVipSec,
    maxSliceHeroSec = PARAMS.maxSliceHeroSec,
    maxSliceStandbyWakeSec = PARAMS.maxSliceStandbyWakeSec,
    simulatedSliceElapsedSec = PARAMS.simulatedSliceElapsedSec,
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
