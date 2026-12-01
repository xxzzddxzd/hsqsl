-- whiteout-hero v1.8.3 (com.gof.global — 寒霜启示录-英雄)
-- Modular functional skill built on gmRuntime v2.4.0 + whiteout/* shared library (Wave 48.3 hardened, 1440x3200 + 1440x2560 + 720x1280).
-- Syncs Wave 48.3 `nav.isConstructionSheet` clean dismissal, tightened `btn_troop_train_blue`/`btn_world_search_blue`,
-- and Wave 48.1/48.2 zero-FP subscreen guards + P0 `首次充值赠送` dismiss; strictly ZERO spend.

local buildGmRuntime = require("gmRuntime")
local A = require("whiteout.common_anchors")
local nav = require("whiteout.common_nav")
local modHero = require("whiteout.mod_hero")

local ANCHORS = A.merge(A.POPUPS, A.NAV, A.HERO)

local PARAMS = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS or {}
local MAX_ROUNDS = PARAMS.maxRounds ~= nil and tonumber(PARAMS.maxRounds) or 80
local MAX_IDLE_ROUNDS = PARAMS.maxIdleRounds ~= nil and tonumber(PARAMS.maxIdleRounds) or 18
local ACTION_DELAY_MS = PARAMS.actionDelayMs ~= nil and tonumber(PARAMS.actionDelayMs) or 650
local MAX_FREE_RECRUITS = PARAMS.maxFreeRecruits ~= nil and tonumber(PARAMS.maxFreeRecruits) or 3
local MAX_HERO_BROWSE = PARAMS.maxHeroBrowse ~= nil and tonumber(PARAMS.maxHeroBrowse) or 4
local RECRUIT_ONLY = PARAMS.recruitOnly == true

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

local summary = { heroFreeRecruited = 0, heroLevelUps = 0, heroStarUps = 0, heroSkillUps = 0, skippedFeatures = {} }
local entryState = modHero.registerFlow(rt, tracker, ANCHORS, {
    prefix = "hero",
    recruitOnly = RECRUIT_ONLY,
    maxFreeRecruits = MAX_FREE_RECRUITS,
    maxHeroBrowse = MAX_HERO_BROWSE,
    summary = summary,
})

nav.registerOrientState(rt, tracker, entryState, {
    anchors = ANCHORS,
    maxAttempts = 10,
    fallbackState = entryState,
})

rt.run("orient_to_city")
