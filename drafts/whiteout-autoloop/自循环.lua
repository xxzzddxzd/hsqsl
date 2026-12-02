-- whiteout-autoloop v1.50.29 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.5.0 + whiteout/* library.
-- Wave 56.29 (`1440x3200` + `1440x2560` + `720x1280`): Cross-slice persistent 4-way World Gather rotation
-- (`_G.GM_GATHER_ROTATION`: coal->wood->meat->iron) + verified shortage-resource detection (`get_more_res_iron` /
-- `get_more_res_coal` -> `_G.GM_LAST_SHORTAGE_RESOURCE`) + `shortage_wake_gather` unlocking Furnace Lv.8->9 Iron
-- gathering (`ISS-cb46ce65`); 317 anchors, ZERO spend.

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
    exploreDefeatCooldownRounds = PARAMS.exploreDefeatCooldownRounds,
    guideDefeatCooldownRounds = PARAMS.guideDefeatCooldownRounds,
    exploreDefeatCooldownSec = PARAMS.exploreDefeatCooldownSec,
    allowFurnaceClimb = PARAMS.allowFurnaceClimb,
    allowChiefOrders = PARAMS.allowChiefOrders,
    allowResearch = PARAMS.allowResearch,
    allowTroops = PARAMS.allowTroops,
    allowGuide = PARAMS.allowGuide,
    allowExplore = PARAMS.allowExplore,
    allowHero = PARAMS.allowHero,
    allowDaily = PARAMS.allowDaily,
    allowIntel = PARAMS.allowIntel,
    allowGather = PARAMS.allowGather,
    maxIntelTasks = PARAMS.maxIntelTasks,
    stopWhenIdle = PARAMS.stopWhenIdle,
    allowExit = PARAMS.allowExit,
})

rt.run(entryState)
