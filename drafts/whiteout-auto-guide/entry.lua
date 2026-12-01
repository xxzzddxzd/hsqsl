-- whiteout-auto-guide v2.49.1 (com.gof.global — 寒霜启示录-主线推进)
-- Modular AI-native continuous progression skill built on gmRuntime v2.4.0 + whiteout/* shared library.
-- Wave 49.1 hotfix (`1440x3200` + `1440x2560` + `720x1280`): synced 284 pure 1440x3200-base lossless anchors (0% FP),
-- breaks Blizzard-frost mutual recursion in `nav.isQuickQueueOpen` and fixes live `hero_recruit_screen_marker_v2` / `btn_recruit_silver_key_x1/x2` parity; ZERO spend.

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
