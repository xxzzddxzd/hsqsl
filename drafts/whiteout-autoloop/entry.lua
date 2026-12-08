-- whiteout-autoloop v1.50.84 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.84 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 49 (`ISS-17f135a6` Quick-Queue Red-Dot Churn + `mod_store` Wood/Iron/Free-Refresh/Tab1-Switch + Pre-Tap Red Unaffordable Guard — 473 anchors, `36/36` suites `203/203` scenarios PASS on BOTH `entry.lua` & `candidate/script.lua`, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [`ISS-17f135a6` Quick-Queue Red-Dot Churn & Below-the-Fold Tab 3 (`日常`) Sweep] Extracted 100% opaque, background-immune `quick_queue_tab_daily_active_opaque` (18/18 TP across 20:9/16:9/720p incl. `-50°C` blizzard, 0/1,723 FP); added `nav.scrollQuickQueueDailyDown` / `sharedQueue.scrollDailyTabDown` inside `loop_qq_daily_act` (`scrollDownTries <= 2`) to reach below-the-fold `每日活跃激励 可领取` & `灯塔情报` red dots, multi-row Y-band red-dot disambiguation (`hasDailyRowGoRedNearY`), and clean unactionable-red backoff (`daily_standby_unactionable_red`, 1800s); synced observed Tab 1 busy state (`construction_busy_until_ts` 480s, `research_busy_until_ts` 600s, `troops_busy_until_ts` 300s) inside `inspectOpenQuickQueueHandoff` so `research`/`troops` observing `quick_queue_builder1_busy_go` immediately blocks redundant `furnace_climb` standby bounces; elevated Tab-1-busy `qq_daily_sweep` to Priority 1b2 + added one-shot `wave5684_qq_daily_store_migrated` hygiene;
-- (2) [`mod_store` Nomadic Merchant Wood/Iron Expansion, 16:9 Free Refresh, Tab-1 `游荡商人` Switch & Pre-Tap Red Price Guard] Extracted 0%-FP `store_vendor_price_wood_safe` (1/1 TP, 0/1,740 FP, hits both `3,000` & `400K`), `store_vendor_price_iron_safe` (1/1 TP, 0/1,738 non-shop FP, 0 diamond hits), and `store_vendor_price_unaffordable_red` (6/6 store TP + 5 Alliance Shop red TP across 3 resolutions); widened `btn_store_vendor_free_refresh` (`y1: 589->420`, 6/6 TP incl. 16:9 `y=530`, 0/1,735 FP), `store_vendor_price_meat_safe`/`coal_safe` (`y1: 1280->1180`, 0 FP), and `store_tab_vendor_inactive` (`x1: 464->20`, 2/2 TP covering BOTH Tab-1 `VIP商店->游荡商人` & Tab-2 `神秘商店->游荡商人`, 0/1,739 FP); upgraded `mod_store.lua` with pre-tap `store_vendor_price_unaffordable_red` rejection (0 taps & 0 fake trades on red slots!), per-band shelf fallback (`STORE_SLOT_BANDS`), unchanged-slot guard (`sameSlotStreak >= 2`), and automatic `blockedSlotKeys` reset on free refresh;
-- (3) [Preserved Wave 56.83 / Ops Wave 48 Fixes] Keeps `ISS-2831f785` 2-Stamina Intel Loop, `ISS-f25af54c` / GH #110 Searchlight Pin FP & Dead-Pin Blacklist, `ISS-b206d631` / GH #111 16:9 `登录好礼` Free-Col Glow & Paid-Only Backoff, 3-Res `btn_building_radial_train`, P0 `秘宝三选一` Dismiss, `gmide.economy.json` & `gmide.conditions.json` 100% verbatim, ZERO spend.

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
