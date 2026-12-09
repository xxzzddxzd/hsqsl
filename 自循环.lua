-- whiteout-autoloop v1.50.91 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.91 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 56 (`phone` `-70°C` Great Furnace Coal-Only Auto-Ignite + QQ Edge Timeout `guarded_temp_jump` Fallback + Lv.16->17 `盾兵营` Prereq-vs-Troops Hold + `mumu1` `qq_daily_sweep` Known-Gated Row Standby + Arena Hub `btn_hero_recruit_entry_right` 0%-FP Hardening & Defense-in-Depth Guard — 507 anchors, `43/43` suites `267/267` scenarios PASS on 4 pre-promote matrices, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Pillar 1 — `phone` `furnace_climb` (`phone_20261209_011650_bd57` + `-70°C` Extinguished Great Furnace + `盾兵营` Prereq-vs-Troops Starvation) (`common_anchors.lua` + `common_nav.lua` + `mod_city_ops.lua` + `mod_autoloop.lua`)] (a) Extract & Tier-2 lock coal-only `furnace_power_switch_off` + read-only `furnace_status_extinguished` (`10/10 = 100% TP` across `1440x3200` & `720x1280`, `0/1,459 = 0.00% FP`) and add bounded 1-shot coal-only auto-ignite guard in `loop_furnace_act` (toggles ONLY `开关 Off -> On`, NEVER touches `最大功率` or any diamond/cash CTA); (b) Extract extreme `-70°C` frost QQ tab `hud_quick_queue_tab_frost_red` (`213/213 TP` across `20:9`/`720p`, `0/1,256 = 0.00% FP`) AND fall back ONCE (`not st.tempJumpTried`) in `loop_furnace_open` from QQ edge-fallback failure to `guarded_temp_jump` (`720,280 -> modal_temp_info_jump_furnace -> 大熔炉`), eliminating empty `quick_queue_tab_timeout` exits while staying strictly bounded; (c) Add price-digit-independent read-only `btn_building_radial_instant_lightning` (`11/11 TP`, `0/1,458 = 0.00% FP`) inside `isRadialTrainingBlocked` BEFORE `tutorial_hand_dl` (skipping redundant `温度说明` detour when `fromPrereqGoto`), add bounded 1-shot `select_prereq_after_collect` follow-up tap for finished-troop bubbles on prerequisite barracks, and persist bounded 3600s `furnace_prereq_troops_hold_until_ts` (`furnace_prereq_troops_hold_set`/`cleared`, `troops_deferred_for_furnace_prereq`) gating `quick_troops`, `barracks_resume`, `qq_open_handoff`, and `autoloop_standby_wake` until `furnace_climb` starts an upgrade or exits cleanly without `prereq_training_busy`;
-- (2) [Pillar 2 — `mumu1_20261209_011713_cd72` `qq_daily_sweep` Known-Gated Row Disambiguation (`mod_autoloop.lua`)] Match `quick_queue_daily_row_go_red` `(gx, gy)` against known safe row icons (`recruit`, `intel`, `alliance`, `arena`) FIRST before setting `sawUnhandledRowRed`; legitimately gated rows (`alliance.tech_donate` cooldown, `march_queue_full`, `intel_stamina_low`, `arena_handoff_cooldown`, etc.) set `sawGatedKnownRowRed = true` + `gatedReason` and emit clean `qq_daily_sweep_done { reason = "daily_standby", unhandledRowRed = false, gatedKnownRowRed = true }` while preserving genuine unknown red rows as `daily_standby_unactionable_red`;
-- (3) [Pillar 3 — Ops Wave 55 Backlog #2: Arena Hub `btn_hero_recruit_entry_right` False Match -> `hero_resume` Detour (`common_anchors.lua` + `common_nav.lua` + `mod_autoloop.lua`)] Tighten `btn_hero_recruit_entry_right` (`x1=884`, dark navy header `-174|-38|0x003565` + `英雄招募` white strokes + right blue edge `x=1319`; Tier-2 locked `17/17 = 100% TP` across `1440x3200`/`720x1280`, `0/1,452 = 0.00% FP` across all 3 resolutions including 0 FP on Arena Hub `挑战` & Arena Pick `开始战斗`), harden `nav.isArenaScreen` so 720p `research_screen_marker` false hits cannot suppress `arena_screen_header_720p`, and exclude `nav.isArenaScreen` / `arena_screen_header_720p` / `modal_arena_list_header` / `explore_hub_header*` from `onHeroScreen` and `nav.isConstructionSheet`; preserves `gmide.economy.json` & `gmide.conditions.json` 100% verbatim, ZERO spend.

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
