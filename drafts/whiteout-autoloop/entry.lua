-- whiteout-autoloop v1.50.69 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.69 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 34 (`ISS-2dcc1bab` / `hsqsl#42` + `ISS-a3acab7f` + P0 `ISS-6072306a` / `hsqsl#43` + 720p Research Grey-Locked/MAX/Blizzard Hardening — 34/39 = 87.2% built + 133 runtime edges + gmEngine 1.4.0 Clean-VM Ready `crossSliceGlobalCount: 0`!):
-- (1) `ISS-2dcc1bab` (`hsqsl#42`): Eliminates `autoloop_hub` World-Map `hud_city_btn` x62 `INTRA_ROUND_SPIN_LOOP` by computing `onWorldMapHud` / `checkCitySubscreen` ONCE and deduplicating `hud_city_btn`/`hud_world_btn` across `mod_autoloop.lua` and `common_nav.lua` (`<= 5` `hud_city_btn` finds/round on World Map!);
-- (2) `ISS-a3acab7f`: Honors `shortage_wake_gather` with persisted 600s urgent Priority 1a gather lane (ahead of `research`/`troops`/`guide`/`missions`/`alliance`/`intel`) AND adds 900s anti-starvation Priority 1d fairness lane via `rt.persist` (`gather_urgent_wake_until_ts`, `last_gather_dispatch_ts`), ending 720p `gather` priority starvation;
-- (3) 720p Research Hardening: Adds Blizzard-immune `nav.isResearchScreen` + `strictRegion=true` on `research_screen_marker` (blocks 720p `暴风雪持续中` banner FP), adds lossless 0%-FP `research_node_locked_grey_720p` + `research_modal_maxed_badge`, and classifies MAX modals cleanly while scanning grey Academy-locked nodes even after MAX taps;
-- (4) P0 `ISS-6072306a` (`hsqsl#43`): 3-layer fail-closed `获取更多` (`modal_get_more_header`) P0 zero-spend shield in `mod_autoloop.lua` + `mod_exploration.lua` (immediately closes via `modal_get_more_close_x` when unclaimed by `furnace_resume`, blocking fall-through to `explore_resume`/non-GetMore states) + root-cause tightening of `btn_explore_battle` & `explore_idle_chest`/`_720p` (wood-chest+pill & 2-char blue-flank anchors, 0.00% FP on `一键补齐所有` & `使用`); 32 modules, 418 anchors, ZERO spend.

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
