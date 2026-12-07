-- whiteout-autoloop v1.50.74 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.74 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 39 (`ISS-c58e484d` 3-tab Hero `hero:skills` loop fix + L0 Wave 51 Operator Policy `d41f386e2481422a` runtime wiring — 426 anchors, `25/25` suites = `117/117` PASS!):
-- (1) `ISS-c58e484d` (`INEFFECTIVE_SUBFLOW_LOOP` on `hero:skills` at `1440x3200` 3-tab Hero Detail): Added `hero_detail_tab_skill_active_red_3tab` (text-free wide ice-white active tab + top bevel + dark navy sky + red dot, 0 pixels on neighboring `装备` tab, 2/2 TP score=1.00, 0/1,137 = 0.00% FP across full 3-res corpus!) so Lv.15+ 3-tab Hero Detail matches the active middle `技能` tab red dot and executes skill upgrades; added `rt.persist` empty-skill backoff (`hero_skills_empty_until_ts`, `1800->3600->7200s`, cleared on upgrade), explicit balanced `rt.enterSubflow`/`rt.exitSubflow("hero:skills", { outcome = "effective" | "busy" })` across all exit paths, one-shot `wave5674_hero_skills_migrated` stale backoff cleanup, and 6-scenario `solo_hero_scenarios.json`;
-- (2) L0 Wave 51 Operator Condition Policy (`gmide.conditions.json` verbatim — L0 save `63d0fe46a28c1368` / Wave 52 live compiled `policyHash: d41f386e2481422a`, `in_sync`): Wired `rt.getModulePolicy`/`rt.getModuleParam` across `exploration` (`cooldownSec=900`, `idleChestMinHours=6` = `21600s`, `allowStagePush`, + 4-scenario `solo_exploration_scenarios.json`), `world_gather` (`cooldownSec=300` across `march_queue_full`/`queue_busy`/dispatch + `solo_gather` Wave 51 regression), `hero_hall_and_recruit` (`cooldownSec=600`, `minKeysToRecruit=1`), and `alliance.tech_donate` (`minDonationsToEnter=20`, `refillCooldownSec=21600` + dynamic `chest`/`help` cooldowns + 2 Wave 51 `solo_alliance` regressions); `gmide.economy.json` (`policyHash: 81c8d3a8c31a9c82`) & `gmide.conditions.json` 100% verbatim, ZERO spend.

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
