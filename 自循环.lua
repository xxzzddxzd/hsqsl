-- whiteout-autoloop v1.50.90 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.90 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 55 (`ISS-2894008e` P0-Guarded City-HUD Forced Tutorial Hand Unblocker + `phone` `1440x3200` KM/Accessibility-Immune `大熔炉 Lv.16` Prerequisite `[ 前往 ]` CTA + `ISS-fd6e9ef2` Cross-Slice Arena Combat Exit Guard — 503 anchors, `42/42` suites `258/258` scenarios PASS on 4 pre-promote matrices, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Pillar 1 — `ISS-2894008e` P0-Guarded City-HUD Forced Tutorial Hand Unblocker (`common_nav.lua` + `mod_autoloop.lua`)] Extend `nav.tryTapSubscreenTutorialHand` with explicit `{ allowCityHud = true, blockExploreBtn = exploreDefeatLocked }` and wire a bounded (`cityHudHandUnblockTries < 3`, `+950ms` subscreen slide-in settle, reset on subscreen/World transition or clean handless City HUD) fallback branch in `autoloop_hub` when `hasTutorialHand` is true on City HUD while `guide` is gated off by `exploreDefeatLocked` or cooldown (unblocking both `mumu1` `里程碑->雪国相册` and `phone` `仓库补给宝箱`!); strictly P0-guarded against building speedup/diamond radials & modals (`btn_building_radial_instant_diamond`, `btn_building_radial_speedup`, `modal_speedup_*`, `btn_speedup_*`, `btn_diamond_instant_yellow`, `btn_instant_finish_diamond_bottom`, `modal_get_more_header`, `mobilization_buy_confirm_guard`), top bar (`byTop < 220`), top-right cash/event rail (`bx > 1140, byTop < 1050`), bottom-right edge (`bx > 1050, byBottom < 520`), and defeated Explore button (`bx < 260, byBottom < 260`), raising follow-up subscreen tutorial cap to 4 (`_fromCityHudTutorial`) and emitting `recovery { reason = "unblock_city_tutorial_hand" }`;
-- (2) [Pillar 2 — `phone` `1440x3200` KM/Accessibility-Immune Prerequisite `[ 前往 ]` (`common_anchors.lua` + `mod_city_ops.lua` + `common_nav.lua` + `mod_autoloop.lua`)] Extract lossless `btn_prereq_goto_blue_left` (red `❌` + left blue edge + white `前` strictly `x <= 1192`, `tapOffset = {80, -11}` landing at `x = 1180` >=95px clear of floating Android Accessibility circle `x >= 1275`; Tier 2 full-corpus verified 6/6 = 100% TP across `1440x3200` & `720x1280` with 0/1,411 = 0.00% FP, 0 hits on `[ 获得更多 ]`) and wire across `tryCityUpgradeStep`, `hasFurnaceUi`, `wasPrereqGoto`, `onBuildingSheet`, `FURNACE_SUBSCREEN_ANCHORS`, `GUIDE_SUBSCREEN_ANCHORS`, and `onConstructionOrUpgradeSheet`;
-- (3) [Pillar 3 — `ISS-fd6e9ef2` (`hsqsl#118`) Cross-Slice Arena Combat Exit Guard (`mod_exploration.lua`)] Detect `nav.isArenaScreen(r, anchors)` & `modal_arena_list_header` immediately in `loop_exp_combat` & `guide_explore_hook` when live combat ends onto Arena Challenge List (`挑战列表`) or Arena Hub, leaving `exploration_combat` critical section cleanly (`explore_stopped { reason = "returned_to_arena" }`) and closing back to City HUD via `sExit` (`modal_upgrade_close_x` + `<`) with 0 visual freeze and 0 false `exploreDefeatLocked`; preserves `gmide.economy.json` & `gmide.conditions.json` 100% verbatim, ZERO spend.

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
    maxSlicePeriodicSec = PARAMS.maxSlicePeriodicSec,
    simulatedSliceElapsedSec = PARAMS.simulatedSliceElapsedSec,
    disableSliceExploreBudget = PARAMS.disableSliceExploreBudget,
    disableSlicePeriodicBudget = PARAMS.disableSlicePeriodicBudget,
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
