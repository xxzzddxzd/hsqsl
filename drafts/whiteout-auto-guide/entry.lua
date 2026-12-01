-- whiteout-auto-guide v2.45.0 (com.gof.global — 寒霜启示录-主线推进)
-- Modular AI-native continuous progression skill built on gmRuntime v2.4.0 + whiteout/* shared library.
-- Wave 45 hardened (`1440x3200` + `1440x2560` + `720x1280`): synced 277 verified lossless projection anchors (0% FP),
-- fixes `prompt_tap_to_exit` FP on Furnace/Building sheets & 720p dead-hero portraits (ISS-00039397), upgrades
-- `explore_battle_defeat_banner` to flat-interior navy-framed `返回城镇` (ISS-MUMU2-10), and prevents redundant quick-deploy taps; strictly ZERO diamonds/cash.

local buildGmRuntime = require("gmRuntime")
local A = require("whiteout.common_anchors")
local nav = require("whiteout.common_nav")
local modExplore = require("whiteout.mod_exploration")
local modGuide = require("whiteout.mod_guide")

local ANCHORS = A.ALL

local PARAMS = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS or {}
local MAX_ROUNDS = PARAMS.maxRounds ~= nil and tonumber(PARAMS.maxRounds) or 60
local MAX_IDLE_ROUNDS = PARAMS.maxIdleRounds ~= nil and tonumber(PARAMS.maxIdleRounds) or 45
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
modExplore.register(rt, tracker, ANCHORS, { returnState = "follow_guide" })
modGuide.register(rt, tracker, ANCHORS, { exploreState = "exploration_battle" })
nav.registerOrientState(rt, tracker, "follow_guide", {
    anchors = ANCHORS,
    yieldOnGuideSignals = true,
    maxAttempts = 6,
    fallbackState = "follow_guide",
})

rt.run("orient_to_city")
