-- whiteout-autoloop v1.50.72 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.72 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 37 (PR #63 Wave 50 First-Wave Adoption + Alliance Self-Healing `hsqsl#56-#61` + `mumu2` Research `ISS-358bfb01` — 425 anchors, `gmide.conditions.json`, `22/22` suites = `96/96` PASS!):
-- (1) Wave 50 Alliance Subflow Gating & OCR>=25 Gate (`ISS-969a447f` / `ISS-3802462a` / `ISS-fc2d318a` / `ISS-c2a8e912` / `ISS-3ee88af4` / `ISS-3c169cc6`): Adopted `rt.shouldRun`/`rt.markModuleCondition`/`rt.getModuleParam` + `rt.enterSubflow`/`rt.exitSubflow` across all 5 alliance subflows + top-level `modAlliance.hasAnyDueSubflow` HUD pre-gate (`signal_hud_alliance_red`/`signal_alliance_chest_red`/`signal_alliance_help_red`/`signal_alliance_shop_red`, 0% FP); `alliance.tech_donate` enforces calibrated 3-res OCR >= 25 + 7.5h (`27000s`) persistent refill cooldown + `alliance_tech_node_donatable` fallback when leader green thumb is absent + 0/500 FP context-anchored right-half blue `btn_alliance_tech_donate_blue` (`attach="center"`); re-extracted digit-independent silver-coin `btn_alliance_shop_buy_coin` (2/2 TP, 0/500 FP) + 2h/12h shop cooldowns;
-- (2) Wave 50 Parameterized Inputs (`gmide.conditions.json`): Wired `world_gather` (`targetMineLevel` 1..8 via 3-res verified mine-level OCR `[1150,2715,1290,2785]` `attach="bottom"`, `resourcePriority`, `reserveMarchSlots`) and `quick_troops_and_barracks` (`targetTroopTier` 0..10 with 0-extra-tap default at `0`, plus new `solo_quick_troops_scenarios.json` suite);
-- (3) `mumu2` `ISS-358bfb01` Research 720p Fix: Re-extracted icon-free `research_modal_maxed_badge` strictly inside the `MAX` pill (`y=438..456`, 0% FP) + monotonic `rt.persist` MAX-node cache (`research_maxed_nodes_v1`) so 720p runs skip maxed Tab 1/2 nodes in 0 taps and reach startable Tab 3 tech cleanly; `gmide.economy.json` 100% verbatim (`policyHash: 81c8d3a8c31a9c82`), ZERO spend.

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
