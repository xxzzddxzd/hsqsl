-- whiteout-daily v1.43.0 (com.gof.global — 寒霜启示录-日常)
-- Modular functional skill built on gmRuntime v2.4.0 + whiteout/* shared library.
-- Wave 46 hardened (`1440x3200` + `1440x2560` + `720x1280`): synced 277 shared library anchors (0% FP),
-- hardens `chapter_dialog_close` (`strictRegion` + `not hasTopBackArrow`, ISS-a4cef0e1), fixes `hero_recruit_screen_marker`
-- `attach = "bottom_left"`, and harvests free Chapter Task rewards in early-game Missions check; strictly ZERO diamonds/cash.

local buildGmRuntime = require("gmRuntime")
local A = require("whiteout.common_anchors")
local nav = require("whiteout.common_nav")
local modDaily = require("whiteout.mod_daily")

local ANCHORS = A.merge(A.POPUPS, A.NAV, A.DAILY, A.EXPLORATION, A.HERO, A.AUTOLOOP, A.INTEL, {
    modal_upgrade_close_x = A.CITY_OPS.modal_upgrade_close_x,
    modal_get_more_header = A.CITY_OPS.modal_get_more_header,
    modal_get_more_close_x = A.CITY_OPS.modal_get_more_close_x,
    btn_world_beast_attack_orange = A.CITY_OPS.btn_world_beast_attack_orange,
    world_beast_card_cta = A.CITY_OPS.world_beast_card_cta,
    btn_world_march_deploy_blue = A.CITY_OPS.btn_world_march_deploy_blue,
    btn_world_gather_deploy_blue = A.CITY_OPS.btn_world_gather_deploy_blue,
    btn_world_search_blue = A.CITY_OPS.btn_world_search_blue,
    btn_world_gather_blue = A.CITY_OPS.btn_world_gather_blue,
    chief_orders_screen_marker = A.CITY_OPS.chief_orders_screen_marker,
    chief_order_rush_build_detail = A.CITY_OPS.chief_order_rush_build_detail,
    chief_order_instant_prod_detail = A.CITY_OPS.chief_order_instant_prod_detail,
    chief_order_festivities_detail = A.CITY_OPS.chief_order_festivities_detail,
    chief_order_efficient_work_detail = A.CITY_OPS.chief_order_efficient_work_detail,
})

local PARAMS = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS or {}
local MAX_ROUNDS = PARAMS.maxRounds ~= nil and tonumber(PARAMS.maxRounds) or 140
local MAX_IDLE_ROUNDS = PARAMS.maxIdleRounds ~= nil and tonumber(PARAMS.maxIdleRounds) or 18
local ACTION_DELAY_MS = PARAMS.actionDelayMs ~= nil and tonumber(PARAMS.actionDelayMs) or 650
local MAX_FREE_RECRUITS = PARAMS.maxFreeRecruits ~= nil and tonumber(PARAMS.maxFreeRecruits) or 2
local MAX_MISSION_CLAIMS = PARAMS.maxMissionClaims ~= nil and tonumber(PARAMS.maxMissionClaims) or 10
local MAX_INTEL_TASKS = PARAMS.maxIntelTasks ~= nil and tonumber(PARAMS.maxIntelTasks) or 6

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

local entryState = modDaily.register(rt, tracker, ANCHORS, {
    maxFreeRecruits = MAX_FREE_RECRUITS,
    maxMissionClaims = MAX_MISSION_CLAIMS,
    maxIntelTasks = MAX_INTEL_TASKS,
    skipIntel = PARAMS.skipIntel,
})

nav.registerOrientState(rt, tracker, entryState, {
    anchors = ANCHORS,
    maxAttempts = 10,
    fallbackState = entryState,
})

rt.run("orient_to_city")
