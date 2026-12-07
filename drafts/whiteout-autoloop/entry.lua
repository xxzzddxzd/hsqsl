-- whiteout-autoloop v1.50.75 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.75 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 40 (`ISS-8e0197bd` Chief Orders `>=3600s` declarative gating + `ISS-e0b3a299` Alliance Hub no-red-dot/warehouse convergence & `autoloop_standby_wake` policy gate + `ISS-0733aebd` 720p Guide Alliance Tech bounce-break & durable streak persistence — 426 anchors, `28/28` suites = `130/130` PASS!):
-- (1) `ISS-8e0197bd` (`hsqsl#79` `chief_orders`): Added `chief_orders` (`cooldownSec=3600`) to `gmide.conditions.json` (`policyHash: fcd8520f61bf1b55`, preserving all L0 Wave 51 overrides verbatim); removed red-dot-free `hud_btn_chief_orders` fallback in `mod_city_ops.lua`, gated entry strictly on `rt.shouldRun("chief_orders", { anyAnchors = { "hud_btn_chief_orders_red" } })`, persisted `>= 3600s` (`1h->2h->4h` empty backoff + `3600s` enacted cooldown) via `rt.markModuleCondition("chief_orders", ...)` + `rt.persist`, and added 5-scenario `solo_chief_orders_scenarios.json`;
-- (2) `ISS-e0b3a299` (`hsqsl#75` `alliance`): Fixed `mod_alliance.hasAnyDueSubflow` to enforce `alliance_pipeline` `gated_standby` (`1800s`) FIRST, converge legacy `alliance_warehouse_ts` with `cond_cd:alliance.territory_warehouse` (plus `tile_unavailable` cooldown convergence), and block red-dot-free `chest`/`help` probes while preserving L0 `alliance.tech_donate` (`minDonationsToEnter=20`, `refillCooldownSec=21600`); wired `onGatedStandby` + universal `isPolicyCooldownActive` inside `mod_autoloop` `isReady()` and `autoloop_standby_wake` `consider()` (+3 Wave 40 `solo_alliance` regressions);
-- (3) `ISS-0733aebd` (`hsqsl#78` `guide` on `mumu2` 720p): Added Priority `3b4` `nav.isAllianceTechScreen` handler in `mod_guide.lua` (immediate `<` exit + `alliance_tech_cooldown_yield` when Tech cools, or `alliance_tech_handoff` when eligible — 0 stalled bounces); persisted `cond_cd:guide_progression` + `guide_last_empty_reason` and removed the `daily_mail_claimed` (`newSpeedupsHarvested` when speedups policy-denied) & `missionsClaimed` streak-wiping bugs in `mod_autoloop.lua` (+ `solo_guide` 2 scenarios & `solo_autoloop_wave40` 3 integration scenarios); `gmide.economy.json` (`policyHash: 81c8d3a8c31a9c82`) 100% verbatim, ZERO spend.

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
