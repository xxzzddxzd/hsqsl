-- whiteout-exploration v1.9.1 (com.gof.global — 寒霜启示录-探险)
-- Modular functional skill built on gmRuntime v2.4.0 + whiteout/* shared library (Wave 49.1 hotfix, 1440x3200 + 1440x2560 + 720x1280).
-- Syncs Wave 49.1 shared library (breaks Blizzard-frost mutual recursion in `nav.isQuickQueueOpen`, 284 pure 1440x3200-base lossless anchors,
-- furniture drawer hand guard, 60-tick combat timeout, P0 `首次充值赠送` dismiss); strictly ZERO spend.

local buildGmRuntime = require("gmRuntime")
local A = require("whiteout.common_anchors")
local nav = require("whiteout.common_nav")
local modExplore = require("whiteout.mod_exploration")

local ANCHORS = A.merge(A.POPUPS, A.NAV, A.EXPLORATION)

local PARAMS = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS or {}
local MAX_ROUNDS = PARAMS.maxRounds ~= nil and tonumber(PARAMS.maxRounds) or 80
local MAX_IDLE_ROUNDS = PARAMS.maxIdleRounds ~= nil and tonumber(PARAMS.maxIdleRounds) or 18
local ACTION_DELAY_MS = PARAMS.actionDelayMs ~= nil and tonumber(PARAMS.actionDelayMs) or 650
local MAX_BATTLES = PARAMS.maxBattles ~= nil and tonumber(PARAMS.maxBattles) or 3
local CHEST_ONLY = PARAMS.chestOnly == true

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

local summary = { exploreChestClaimed = false, exploreBattlesWon = 0, exploreDefeats = 0, skippedFeatures = {} }
local entryState = modExplore.registerFlow(rt, tracker, ANCHORS, {
    prefix = "exp",
    chestOnly = CHEST_ONLY,
    maxBattles = MAX_BATTLES,
    summary = summary,
})

nav.registerOrientState(rt, tracker, entryState, {
    anchors = ANCHORS,
    maxAttempts = 10,
    fallbackState = entryState,
})

rt.run("orient_to_city")
