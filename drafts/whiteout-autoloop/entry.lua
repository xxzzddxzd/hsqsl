-- whiteout-autoloop v1.50.78 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.78 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 43 (Phase 2 Leaf Expansion `34/39 -> 36/39` = 92.3% — NEW `N_rank` `mod_rank.lua` + NEW `N_truck` `mod_truck.lua` — 445 anchors, `32/32` suites PASS, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) `N_rank` (`modules/whiteout/mod_rank.lua` — 排行榜每日免费点赞, 9 lossless `M.RANK` anchors): City HUD (`rank_hud_chief_avatar_frost` 3-res frost-resilient / `hud_chief_avatar_top_left`) -> Chief Profile (`playermainpanel`) -> bottom bar `排行榜` (`player_btn_rank_bottom`) -> `rankpanel` (`rank_main_screen_marker`) -> kingdom-independent personal card (`rank_card_personal_power` / `rank_card_furnace_level`) -> `ranklstpanel` (`rank_sublist_screen_marker`) -> Top-1 `playerotherpanel` (`rank_other_profile_bottom_bar`) -> red Heart Like (`rank_other_profile_heart_btn`, `{ commit = true }` + `captureEvidence("rank_before_commit")`) -> 1-tap `rank_btn_close_x` cleanly back to City HUD; P0 hard-guarded `>=24px` (`>=95px` actual) away from `赠礼` (`[1105..1235, 1515..1680]`) & `BtnReName`, with `>=12h` (`43200s`) `rt.persist` daily cooldown + PR #48 `soloModule="rank"` driver (`solo_rank_scenarios.json`);
-- (2) `N_truck` (`modules/whiteout/mod_truck.lua` — 商队护送 / 雪原商路 / 镖车, 6 lossless `M.TRUCK` anchors): HUD self-gating via `hud_truck_escort_btn` (`main_icon_2426001` / `LobbyCenterTruckEscortItem`, 0% FP & 0 wasted taps on lower-Lv accounts -> `truck_not_open` 4h backoff) -> `truckescortactivityongoingsubpanel` (`truck_ongoing_screen_marker` / `truck_btn_record_bottom`) -> free arrival reward claim or idle green `+` (`truck_slot_plus_green`) -> `truckescorttruckdeparturepanel` (`truck_departure_modal_marker`) -> free blue `护送` (`truck_btn_depart_blue`, `{ commit = true }` + `captureEvidence("truck_before_commit")`, `truck_dispatched`) -> clean Back to City HUD; P0 HARD-BANNED from `BtnRefresh` (`[1100..1340, 1100..1410]`, ticket/diamond quality refresh!) & PvP tabs, with `rt.persist` cooldowns (`4h` dispatched/unlocked, `1h` active running) + PR #48 `soloModule="truck"` driver (`solo_truck_scenarios.json`);
-- (3) Retains all Wave 56.77 (`regular_events` 30m CD + `>=1h` backoff + `ranked_events` coupling, `daily_missions` 720p settle/probe, `world_gather` 720p magnifier, `research:tab1` grey-lock `busy_lock`) & Wave 56.76/75/74 hardening; `gmide.economy.json` (`81c8d3a8c31a9c82`) & `gmide.conditions.json` (`592b96b46b647b2c`) 100% verbatim, ZERO spend.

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
    allowRank = PARAMS.allowRank,
    allowTruck = PARAMS.allowTruck,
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
