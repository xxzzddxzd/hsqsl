-- whiteout-autoloop v1.50.79 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.79 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 44 (P0 Paid-Rail Guard + Unified Quick-Queue Red-Dot Sweep + Research Scroll-Bottom Fix + Cross-Slice Anti-Loop + Stamina-First Wilderness Ordering — 451 anchors, `33/33` suites PASS, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [P0 `ISS-3ad1173b` / `hsqsl#102`] Floating City Bubble Paid-Rail Guard (`common_nav.lua` `isCityBubbleInHudExclusionZone` / `findSafeCityBubble` / `tapSafeCityBubble`, `mod_hospital.lua`, `mod_accel_ops.lua`, `mod_city_ops.lua`): excludes the entire 2-column top-right City HUD event/paid-pack rail (`x >= 0.67*W, y <= 0.44*H`) + Wave 60 `rt.isInHudPaidRail` + top/bottom/left chrome across 20:9/16:9/720p; `mod_hospital` safely pans the center snowfield down-left (<=2 tries) to pull an occluded Infirmary bubble clear of `登录好礼`/`超值活动` or aborts cleanly with 0 paid-rail taps;
-- (2) [`ISS-ca2c20a3` / `hsqsl#98`] Unified Quick-Queue Red-Dot Sweep & Zero-Close Handoffs (6 new 0%-FP anchors + widened 16:9 Row-2 `btn_qq_daily_todo_claim_green` `y1=1000` & `quick_queue_arena_go_red` `y1=940` + `quick_queue_tab_daily_active_16x9` + `quick_queue_tab_daily_red`): when Tab 1 (`城镇`) caller is busy, `inspectOpenQuickQueueHandoff` immediately hands off WITHOUT closing drawer to live `troops` / `research` / `furnace` red dots or Tab 3 `日常` (`loop_qq_daily_act`: claims free green checkmarks `探险挂机收益`/`每日活跃激励`/`仓库补给`/`丰盛的招待` & routes FREE Arena / Recruit / Intel / Alliance);
-- (3) [`ISS-a715c8c2` / `hsqsl#100`] Cross-Slice Macro Loop Elimination: `mod_daily.lua` detects `daily_mail_badge_unchanged` when `signal_hud_mail_badge` persists untouched after `btn_mail_claim_all` (`600->1200->2400s` backoff), and `furnace`/`troops`/`research` persist busy locks (`construction_busy_until_ts` 480s when build speedups policy-denied, `troops_busy_until_ts` 300s, `research_busy_until_ts` 300s) honored by `autoloop_hub` & `autoloop_standby_wake`;
-- (4) [`ISS-85253521` / `hsqsl#103`] Research Tree Scroll-Bottom / Same-Spot Dedup (`mod_research.lua`): snapshots visible `research_node_unmaxed` coordinates pre-swipe and immediately stops scrolling (`research_scroll_bottom_reached`) when a swipe leaves coordinates unchanged (`<=28px`), eliminating the 9-action period-3 `(tap -> close -> swipe)` repeating loop on Economy `铁矿产量I`;
-- (5) [`ISS-0f8fdb46` / `hsqsl#99`] Stamina-First-Then-Long-Gather Wilderness Orchestration (`mod_intel.lua` + `mod_autoloop.lua`): `prioritizeStaminaBeforeGather` (default `true`) ensures regenerating stamina tasks (`intel`) ALWAYS preempt `world_gather` across `shortage_wake`, `fairness`, `priority_2e` & `standby_wake`, and unlocks `world_gather` immediately once Intel clears all pins (`all_pins_cleared`), stamina depletes (`stamina_depleted`), or Intel is absent; `gmide.economy.json` (`81c8d3a8c31a9c82`) & `gmide.conditions.json` (`592b96b46b647b2c`) 100% verbatim, ZERO spend.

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
