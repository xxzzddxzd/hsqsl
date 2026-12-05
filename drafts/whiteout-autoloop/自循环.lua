-- whiteout-autoloop v1.50.70 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.70 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 35 (`ISS-3a7bacfe` + `ISS-45805357` — `mumu1` `autoloop_standby_wake` Quick-Queue `REPEATING_ACTION_LOOP` Guard & `loop_furnace_open` Finite-Stage Stagnation Reset — 34/39 = 87.2% built + 133 runtime edges + gmEngine 1.4.0 Clean-VM Ready `crossSliceGlobalCount: 0`!):
-- (1) `ISS-3a7bacfe`: Tracks per-slice `standbyWokenInSlice` & `qqStandbyWakesInSlice` in `mod_autoloop.lua` (0 `_G` globals), never standby-waking the same module twice per slice, capping Quick-Queue (`furnace`/`research`/`troops`) standby wakes at `<= 2` per slice (<= 4 actions, strictly < 9 `REPEATING_ACTION_LOOP` threshold), preferring non-QQ candidates after a QQ wake, and cleanly exiting `SUCC_EXIT (autoloop_standby_all_cooldown)` once capped with no non-QQ candidates;
-- (2) `ISS-45805357`: Calls `r.resetStagnation()` on finite one-shot `st.centeringFurnace` stage transitions (`pan_se`, `pan_sw`/`preQqPanSpec`, `direct_fallback`/`clear_non_furnace_radial`, `timeout_fallback`) in `mod_city_ops.lua`, eliminating false `MID_CYCLE_STAGNATION` (`ineffective_tap streak=5`) on valid Quick-Queue fallback;
-- (3) Retains all Wave 56.69 (Ops Wave 34) fixes: P0 `ISS-6072306a` 3-layer `modal_get_more_header` shield + 0%-FP `btn_explore_battle`/`explore_idle_chest*`, `ISS-2dcc1bab` World-Map `hud_city_btn <= 5`/round, `ISS-a3acab7f` Priority 1a/1d gather lanes, and 720p Blizzard-immune Research + grey-locked/MAX recognition; 32 modules, 418 anchors, ZERO spend.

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
