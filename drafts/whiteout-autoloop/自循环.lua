-- whiteout-autoloop v1.50.87 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.87 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 52 (`N_mobilization` 37/39 = 94.9% Leaf Module Milestone + `mumu1` `explore_red` Full-Chest 16:9 Anchor & Late-Slice Standby Closure — 492 anchors, `39/39` suites `236/236` scenarios PASS on 4 pre-promote matrices, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Pillar 1 — `N_mobilization` (`modules/whiteout/mod_mobilization.lua` + `common_anchors.lua` + `mod_autoloop.lua`)] Added Alliance Mobilization (`联盟总动员`) leaf module reaching `37/39` (94.9%) leaf map! Empirically Mode B captured across all 3 fleet resolutions (`phone` 15-tab + `mumu1` 9-tab negative evidence; `mumu2` full live board/milestone/quest/count-popup capture, `16,804->16,804` diamonds delta=0). Features blizzard-proof red-dot-free `hud_btn_events_regular` entry (`M.findEventsHubEntry`, 1-tick settle retry, never persists 4h cooldown on transient `no_events_hud_entry`), marquee-free ticket-bar screen marker (`mobilization_screen_marker`), inactive purple trophy tab sweep (`mobilization_tab_inactive`), zero-spend `联盟里程碑` `一键领取` claim (`mobilization_reward_claimed`, `{ commit = true }`) + post-claim `prompt_tap_to_exit`/`banner_chapter_reward` dismissal + claim-state-invariant `mobilization_milestone_modal_marker` & `milestoneModalExpected` belt-and-suspenders close-X, double-barrier whitelisted safe task acceptance (Wolf/Beast `击杀20只野兽` + unclaimed Meat Gather; strictly skips speedup arrows unless policy-allowed, hard-blacklists diamond-pile `消耗10,000个钻石` & gift+diamond cards, `购买确认` `BtnAdd`, ticket green `+`, and orange `刷新任务` with `>=24px` exclusion!), independent 3h/4h `rt.persist` cooldown (NEVER blocked by `regular_events` `isEventHubBackoffLocked`), canonical `mobilization_not_open`/`mobilization_no_tasks`/`mobilization_done` telemetry, and PR #48 3-Phase Homing Solo Driver + 8-scenario offline suite;
-- (2) [Pillar 2 — `mumu1` `explore_red` Full-Chest 16:9 Anchor + Late-Slice Standby Closure (`common_anchors.lua` + `mod_exploration.lua` + `mod_autoloop.lua`)] Mode B capture on `mumu1` (`1440x2560`) proved 8h+ full Explore Idle Chest replaces its dark slate backing with a bright radiant ice-blue snowflake halo + sparkle sweep, causing legacy `explore_idle_chest`/`explore_idle_chest_720p` to miss (`score=0`). Added `explore_idle_chest_full` (100% TP on full-chest frames, 0% FP across full corpus & grey empty chest `20fb`), 1-tick (`450ms`) settle retry in `sHub`, 1800s `explore_chest_empty_until_ts` backoff (cleared on claim), `standby_wake` late-slice guard requiring BOTH `exploreChestReady` AND `signal_hud_explore_red`, and semantic `explore_done` standby reasons (`late_slice_standby`/`defeat_cooldown_standby`/`stage_push_disabled_standby`); preserves `gmide.economy.json` & `gmide.conditions.json` 100% verbatim, ZERO spend.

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
