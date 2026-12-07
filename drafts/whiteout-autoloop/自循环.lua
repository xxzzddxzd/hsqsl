-- whiteout-autoloop v1.50.71 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.71 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 36 (`ISS-fa713592` / `hsqsl#48` + `ISS-d63726f2` / `hsqsl#51` + `ISS-60c8c1e2` + `ISS-f88b9c42` + P0 `mumu2` `modal_alliance_switch_close_x` Guard — Dual-Res Intel `tutorial_hand_up` + World Map Watchtower `tutorial_hand_ur`, P0 Paid-Rail Shield, Bounded `loop_intel_map`/`loop_intel_exit` & Wave 49 Solo Parity — 34/39 = 87.2% + Clean-VM Ready `crossSliceGlobalCount: 0`!):
-- (1) P0 `modal_alliance_switch_close_x` World Map Paid-Rail Shield: Re-extracted `modal_alliance_switch_close_x` onto blue header + dimmed navy backdrop with short safe `tapOffset={447,-39}` (3/3 TP, 0/825=0.00% FP), gated ALL call sites strictly OFF City/World HUD, and added defensive `modal_close_paid_rail_blocked` refusal (`bx > 1140, byTop < 920` on HUD) inside `common_nav.dismissModalCloseX`;
-- (2) `ISS-fa713592` + `ISS-d63726f2` + `ISS-60c8c1e2` + `ISS-f88b9c42`: Added lossless 9-point `tutorial_hand_up` (6/6 TP, 0/808 FP) & full-viewport `tutorial_hand_ur` (8/8 TP across `mumu1` `1440x2560` + `mumu2` `720x1280`, 0/820 FP, `tapOffset={180,-132}` hitting Watchtower `0:00:02` while strictly blocking `bx > 1140, byTop < 850` World Map paid rail & bottom-right paid rail), wired into `common_nav` (`allowWorldMap=true`), `mod_autoloop` (cooldown-bypassing Intel & World Map unblock), `mod_intel` (`sMap`/`sAct`/`sExit` + `intelReopenTries <= 2` -> `intel_reopen_blocked` + `backTries <= 3` -> `intel_exit_blocked_bail` + `solo_intel_scenarios.json` 7/7 PASS), `mod_guide`, & `mod_city_ops`;
-- (3) Wave 49 `toLuaLiteral()` Solo Override Parity: `21/21` suites = `88/88` PASS while production `gmide.economy.json` remains 100% verbatim (`policyHash: 81c8d3a8c31a9c82`, `speedupsUsed: 0`); 32 modules, 420 anchors, ZERO spend.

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
