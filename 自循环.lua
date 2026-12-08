-- whiteout-autoloop v1.50.81 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.81 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 46 (N_store Mystery->Vendor Tab Switch & Safe Coal Trade + daily_missions Growth-Tab Header Unshadowing & 一键领取 + Hero KM-Occluded Prev-Arrow Fallback & 3-Tab Gear Red-Dot + Arena>Explore Resume Disambiguation & Explore Hub Fast-Exit + quick_troops Collect-Settle-Select Cadence + Research ISS-cb5fe970 Cached Busy Cap — 465 anchors, `33/33` suites `180/180` scenarios PASS on BOTH `entry.lua` & `candidate/script.lua`, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [`N_store` Mystery->Vendor Tab Switch + Coal Trade Yield] Extracted lossless `store_tab_vendor_inactive` (`w46_phone_store.png`, 0/1,590 FP) and `store_vendor_price_coal_safe` (`w46_phone_store_vendor.png`, hits all 3 Coal slots `134K`/`40,000`/`100K`, 0/1,590 FP, 0 diamond hits); `mod_store.lua` `sEnter` switches cleanly from `神秘商店` -> `游荡商人` (<=2 tries) in both production & solo flows, pairs `SAFE_RESOURCE_SLOT_ANCHORS` to per-resource economy nodes (`resource.meat`, `resource.coal`) with `r.canSpend` + `r.commitSpend`, and `mod_autoloop.lua` resumes `store` on `store_tab_vendor_inactive`;
-- (2) [`daily_missions` Growth-Tab Shadowing Fix + `一键领取`] Extracted 0%-FP cross-res `btn_missions_claim_all_green` (`w46_phone_missions.png`, 2/2 TP 1440p+720p, 0/1,578 FP) and widened `missions_tab_daily_active` `x1: 1009->760` (14/14 TP covering BOTH 2-tab & 3-tab layouts, 0/1,577 FP); fixed `mod_daily.lua` `onDailyTab` so shared blue `missions_header_daily` never shadows Growth-tab claims once `checkedGrowth` switches tabs (`mumu2 653c`), claims `一键领取` first, and refined fallback probe `(590,2635)`;
-- (3) [`hero` KM-Occluded `hero_detail_prev_arrow` Fallback & 3-Tab Gear Red-Dot] Extracted 0%-FP 3-res `hero_detail_prev_arrow` (`23/23 TP` across 20:9/16:9/720p, 0/1,568 FP) & `hero_detail_tab_equip_red_3tab` (1/1 TP, 0/1,590 FP); `mod_hero.lua` `sDetail` falls back to `<` (`hero_detail_prev_arrow`) when `>` is occluded by `KM` (`phone 4547`), locking consistent `st.browseDir` per visit to prevent `>`/`<` ping-pong, and records `hero_detail_equip_red_seen`;
-- (4) [`explore` vs `arena` Disambiguation + `quick_troops` Cadence + `research` `ISS-cb5fe970`] `mod_autoloop.lua` evaluates `onArenaSubscreen` (`arena_resume`) BEFORE `onTeamSetup` (`explore_resume`) and guards `explore_resume` with `not onArenaScreenQuick and not onArenaSubscreen`; `mod_exploration.lua` `sHub` fast-exits on tick 1 (`explore_cooldown_skip` -> `explore_done`) when both chest & defeat cooldowns block action; `mod_city_ops.lua` hardens `quick_queue_troop_done_check` with collect tap + 1 settle beat + up to 3 select taps; `mod_research.lua` caps `quick_queue_cached` `onBusy` to <=600s and marks `st.wasBusy=true` so real 3600s prereq locks never starve `research` for 45m after Builder 1 finishes (`ISS-cb5fe970`); `gmide.economy.json` & `gmide.conditions.json` 100% verbatim, ZERO spend.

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
