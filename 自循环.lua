-- whiteout-autoloop v1.50.83 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.83 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 48 (`ISS-2831f785` 2-Stamina Intel Loop + `ISS-f25af54c` / GH #110 Searchlight Pin FP & Dead-Pin Blacklist + `ISS-b206d631` / GH #111 16:9 `登录好礼` Free-Col Glow & Paid-Only Backoff + `ISS-2f8db2ae` Unblock + `ISS-c2cef60b` Hero Skill Trace + 16:9 `btn_building_radial_train` + Blizzard Daily-Tab QQ Recovery + P0 `秘宝三选一` Promo Dismiss — 469 anchors, `35/35` suites `195/195` scenarios PASS on BOTH `entry.lua` & `candidate/script.lua`, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [`ISS-2831f785` 2-Stamina Intel Loop & 2h Empty Cadence] Factored shared `handleStaminaOrQueueFullModal(r)` called at top of `sMap`, `sAct`, AND `sExit` (before `tryBackOrClose`) in `mod_intel.lua` — catches `modal_get_more_header` ("获取更多体力", e.g. 2 stamina < 12) immediately after `btn_intel_rescue_green`/`btn_world_march_deploy_blue`, rolls back unconfirmed dispatch (`<=2` rounds), persists `intel_stamina_low_until_ts` + `intel_cleared_until_ts` (`1800s`), sets `finalReason="stamina_low"`, and unlocks `world_gather` immediately; raised verified-empty Intel cadence to `7200s` (honored by `isIntelClearedForGather` & `canWakeIntelForGatherDeferral`, still cleared by QQ Tab 3 `日常` red dot); tightened `btn_speedup_oneclick_blue` with pale-blue speedup modal surround (`15/15 TP, 0/1,687 FP`);
-- (2) [`ISS-f25af54c` / GH #110 Intel Searchlight FP & Dead-Pin Blacklist + `ISS-2f8db2ae` Unblock] Capped `region.y2` on ALL `intel_pin_*` anchors strictly above bottom Searchlight bar (`<=2520` 20:9 / `<=2160` 16:9 / `<=1080` 720p), tightened `intel_pin_grey_tent` (`4/4 TP, 0/1,698 FP`) & `intel_pin_grey_swords` (0 FP on `探照灯` popup!), added 0%-FP `intel_pin_gold_tent` (`2/2 TP, 0/1,700 FP`) & `intel_pin_blue_tent` (`45/45 Intel maps, 0/1,657 non-target FP`), and fixed `sAct` so any tapped pin staying on `isIntelScreen` past settle ALWAYS appends to `st.skipCoords` (capped at `<=3` no-card bounces);
-- (3) [`ISS-b206d631` / GH #111 16:9 `登录好礼` Free-Col Glow + Paid-Only Empty Backoff] Live `mumu1` diagnostic revealed unclaimed Day-1 FREE `100` diamonds in left `免费` column missed old `attach="left"` anchors (-320px 16:9 drift); extracted 0%-FP icon-agnostic `btn_login_gift_free_glow_16x9` (`1/1 TP, 0/1,718 FP`, `attach="top_left"`, strictly `x=160..420` >600px clear of `US$0.99` & `史诗` paid cols!), and wired `daily_checkin_done` + `onEmptyVisit` (`markEmptyBackoff("checkin", 1800, 3600, {1800, 3600, 7200})`) into `mod_daily.lua` + `mod_autoloop.lua` so paid-only red dots never loop on standby wake;
-- (4) [3-Res `btn_building_radial_train` + Blizzard Daily-Tab QQ Recovery + P0 `秘宝三选一` Dismiss + `ISS-c2cef60b` Hero Skill Trace] Replaced `btn_building_radial_train` with background-immune 3-res helmet+hexagon anchor (`21/21 TP, 0/1,681 FP`); hardened `nav.isQuickQueueOpen` with 4 verified 0%-closed-HUD-FP cues + `mod_research.lua` frost city-tab recovery; added 0%-FP `modal_promo_mibao_3pick1_close_x` (`11/11 TP, 0/1,691 FP`) in global interrupts + `tryBackOrClose` (0 spend); emitted `hero_skill_up` immediately (`afterMs=0`) before post-tap sleep; `gmide.economy.json` & `gmide.conditions.json` 100% verbatim, ZERO spend.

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
