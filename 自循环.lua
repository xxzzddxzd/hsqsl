-- whiteout-autoloop v1.50.93 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.93 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 58 (Guide Cloud-Transition Settle + Prereq Beast Card `前往` Over World Search Drawer + Non-Explore Quest Tracker Decoupling from `exploreDefeatLocked` + 3-Tab `章节任务 -> 每日任务 -> 成长任务` Sweep + 720p/20:9 Quick-Queue Daily Multi-Row Band Disambiguation & Frost-Immune Intel + `phone` 20:9 Quick-Queue Close Handle & Bounded 1x Zero-Spend `背包` Subscreen-Toggle Escape — 522 anchors, `45/45` suites `286/286` scenarios PASS on all 6 matrices, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Pillar 1 — `ISS-31ab6181` `mumu1`+`mumu2` `QUEST_TRACKER_STALLED::guide` (`common_anchors.lua` + `mod_city_ops.lua` + `mod_guide.lua` + `common_nav.lua` + `mod_autoloop.lua`)] (a) Absorb up to 4 quiet City->World cloud-transition ticks (`guide_cloud_transition_settle`, `700ms`) after tapping `quest_scroll_icon`/`quest_tracker_banner` without incrementing `noActionRounds`, plus <=3 quiet `world_return_cloud_settle` ticks after `return_from_world_map` (`hud_city_btn`) before `autoloop_themed_back_arrow_tap`; (b) Extract `world_beast_prereq_goto_blue` (`等级6 北极狼` `必须先击败4级的野兽！` blue `前往`) and allow bounded (`<=2x`) tap even over open World Search drawer (jumping straight to Lv.4 beast `攻击 10` in 1 tap while preserving `-` step-down fallback & `march_queue_full` guard); (c) Decouple explicit non-Explore `quest_scroll_icon` dispatch from blanket `exploreDefeatLocked` using proven `guide_explore_blocked_until_ts` (immediately locking proven Explore quests on `onExploreUi` exit while refusing Explore-button tutorial hands).
-- (2) [Pillar 2 — `ISS-e55cfc94` `mumu1` `MISSIONS_RED_DOT_PERSISTENT::missions` (`common_anchors.lua` + `mod_daily.lua`)] Fix `mod_daily.lua` line-885 table-truthy bug (`anchors.missions_tab_daily_inactive`), extract 3-tab lossless anchors (`missions_tab_daily_inactive_3tab`, seam-locked `missions_tab_chapter_active`, 0% FP), and sweep all 3 tabs (`章节任务 -> 每日任务 -> 成长任务`) cleanly on Chapter 9 accounts without premature `mode="chapter"` exit.
-- (3) [Pillar 3 — `ISS-605840e5` `mumu2` 720p & `phone` 20:9 `qq_daily_sweep` (`common_anchors.lua` + `mod_autoloop.lua`)] Widen `quick_queue_daily_row_go_red` `region.y1` (`1220->1140`, closing scrolled-up blind gap while staying strictly below Arena), add cross-res `quick_queue_daily_alliance_icon_v2` (8/8 exact row hits across 3 res, 0% FP) & frost-immune interior-only `quick_queue_daily_intel_icon_v2` (6/6 exact row hits including `-49.9°C` blizzard), and upgrade Priority 3 to multi-row red-dot scanning (<=4 vertical bands) with strict per-row vertical ROI `findRowIconInBand` so Arena never shadows Alliance Donate and a gated row never blocks an actionable sibling row!
-- (4) [Pillar 4 — `ISS-34623135` `phone` `#123` `autoloop_quick_queue_close_stuck` (`common_anchors.lua` + `common_nav.lua`)] Extract 20:9 `quick_queue_close_arrow_20x9` (`w58_phone_01_live.png`, 4/4 TP, 0% FP), upgrade Try 6 to `140ms` center-handle press (`quick_queue_close_long_press`), and add Try 7 bounded 1x zero-spend City subscreen toggle escape (`close_quick_queue_subscreen_escape` via `hud_btn_bag` -> `<` clean return to City HUD, NEVER sending `key:back` on City HUD!). Preserves `gmide.economy.json` & `gmide.conditions.json` 100% verbatim, ZERO spend.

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
    maxSliceExploreStageSec = PARAMS.maxSliceExploreStageSec,
    maxExploreNextStageSliceSec = PARAMS.maxExploreNextStageSliceSec,
    maxSlicePeriodicSec = PARAMS.maxSlicePeriodicSec,
    simulatedSliceElapsedSec = PARAMS.simulatedSliceElapsedSec,
    disableSliceExploreBudget = PARAMS.disableSliceExploreBudget,
    disableSlicePeriodicBudget = PARAMS.disableSlicePeriodicBudget,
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
    allowMobilization = PARAMS.allowMobilization,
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
