-- whiteout-autoloop v1.50.82 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.82 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 47 (`ISS-9c1243ea` / GH #107 + `ISS-eb0f7db6` / GH #108 Intra-Round Spin & Quick-Queue Hardening + `furnace_climb` Edge-Gesture Fix + 720p/16:9 `regular_events` Tab-Bar Swipe Fix — 465 anchors, `34/34` suites `186/186` scenarios PASS on BOTH `entry.lua` & `candidate/script.lua`, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [`ISS-9c1243ea` + `ISS-eb0f7db6` Intra-Round Spin Elimination] Added per-round `(r._round, _G.GM_HIT_COUNT)` probe memoization on `r._navRoundCache` in `common_nav.lua` (ZERO `_G` writes, 100% Clean-VM) + `M.isOnCityOrWorldHud` returning true when Quick-Queue is open + `mod_autoloop.lua` short-circuiting all 45+ city subscreens whenever `quickQueueOpen` is true — slashing `autoloop_hub` per-round `find_hit`s from 141 (`phone` R61) / 124 (`mumu2` R1) down to <=4/round and `loop_furnace_open`/`loop_gather_enter` `hud_world_btn` hits from 7x/round down to 1x/round;
-- (2) [Cross-Res Quick-Queue Close Hardening & Hard `key:back` Prohibition] Upgraded `nav.closeQuickQueue` with empirically verified anchor-relative `<` handle derivation across ALL 6 opaque QQ tab/drawer anchors (20:9 `1440x3200`, 16:9 `1440x2560`, 720p `720x1280`), aspect-aware fixed fallback (fixing 70px/35px 16:9/720p Y drift), and 4-strategy escalation (center -> inner-upper 90ms -> inner-lower 100ms -> left-swipe + 1.5s settle + final retry); `tryBackOrClose` + `autoloop_hub` NEVER fall through to `(640,520)` or `key:back` (preventing `"确认退出游戏吗？"` exit-modal loop) when QQ is confirmed open on City HUD;
-- (3) [`furnace_climb` / `quick_troops` / `research` Android Left-Edge Gesture Fix] Added `nav.tapQuickQueueEdgeFallback` (`x=38..46` @ 1440w / `19..23` @ 720w strictly clear of Android `0..24px` left-edge back gesture; aspect-aware `y=1490` 20:9 vs `1100` 16:9 / `550` 720p) + adjusted `hud_quick_queue_tab_snow` `tapOffset={-5,-10}` + removed unguarded phase-2 `furnace_qq_clear_radial` tap in `loop_furnace_open` when no build UI is open (`phone_face` R44-47);
-- (4) [`regular_events` 720p/16:9 Tab-Bar Swipe Y & Dedupe Scale Fix] Fixed `shared_event_claim.lua` `r.swipe` Y from hardcoded `420` (`210` on 720p — 70px below tab bar!) to exact observed `state.lastTabBarY` (e.g. `141` on 720p / `282` on 16:9 / `410` on 20:9) and switched `hasVisitedTab` to global 1440-base `r.getScale()`; audited `ISS-c2c5b174` & `ISS-59dbc071` sealed in live `mumu2_101838_93ba`; `gmide.economy.json` & `gmide.conditions.json` 100% verbatim, ZERO spend.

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
    allowRank = PARAMS.allowRank,
    allowTruck = PARAMS.allowTruck,
    allowDaily = PARAMS.allowDaily,
    allowQqDaily = PARAMS.allowQqDaily,
    allowBag = PARAMS.allowBag == true,
    allowSurvivors = PARAMS.allowSurvivors,
    allowIntel = PARAMS.allowIntel,
    allowGather = PARAMS.allowGather,
    maxIntelTasks = PARAMS.maxIntelTasks,
    stopWhenIdle = PARAMS.stopWhenIdle,
    allowExit = PARAMS.allowExit,
})

rt.run(entryState)
