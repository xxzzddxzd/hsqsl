-- whiteout-autoloop v1.50.96 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.96 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 61 (Economy<->Condition `skipWhenCurrencyDenied` Alignment for `alliance.shop` & `accel_ops` + Research Quick-Queue Left-Edge Interior Tap & Vanished-Tab Settle/City-Switch Recovery + Lighthouse Intel Late-Slice Guard, Pre-Exit `intel_all_claimed` Commit & Modal-Interrupt World-Switch Retry + `autoloop_standby_wake` `constructionBusy` Guide Guard — 523 anchors, `48/48` suites PASS on all 6 matrices, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Target 1 — Economy<->Module Condition Alignment (`gmide.conditions.json` `policyHash 57350fcb888b7c7f` + `mod_alliance.lua` + `mod_accel_ops.lua` + `mod_autoloop.lua`)] Set non-disabling `params.skipWhenCurrencyDenied: true` on `alliance.shop` and `accel_ops` (preserving all other 11 operator overrides & `gmide.economy.json` verbatim; `0` `ECONOMY_CURRENCY_DENIED_MODULE_ACTIVE` advisories); honor `skipWhenCurrencyDenied` in `mod_alliance` paired with `r.canSpend("currency.alliance_coin")`, and add `modAccelOps.shouldSkipForDeniedCurrency` hub pre-dispatch gate in `mod_autoloop` so all-speedups-denied skips silently at `autoloop_hub` without persisted cooldown (eliminating empty `accel_ops` dispatches and auto-resuming immediately if any speedup line is re-enabled).
-- (2) [Target 2 — `academy_research` `deepEmpty` (`phone_20261209_121729_60d7` `common_anchors.lua` + `common_nav.lua` + `mod_research.lua`)] Shift `hud_quick_queue_tab_red`/`hud_quick_queue_tab_frost_red` `tapOffset` X inward (`-28 -> -17`/`-19`, landing at `x≈38..40` @ 1440w / `x≈20` @ 720w, clear of MIUI `0..30px` left-edge back-gesture zone) and keep `tapQuickQueueEdgeFallback` retries strictly inside `[34..42]`; harden `loop_research_enter` to check `nav.hasQuickQueueTab` every tick, NEVER fire `left_edge_fallback` after the tab has already vanished (settling + switching to Tab 1 `城镇` instead), and escalate promptly when closed.
-- (3) [Target 3 — `lighthouse_intel` `deepEmpty` (`mumu1_20261209_120105_f935` + `mumu2_20261209_122833_2843` `common_nav.lua` + `mod_intel.lua` + `mod_autoloop.lua`)] Add late-slice budget guard (`intel_late_slice_deferred`, `maxSliceIntelSec=60`, `minSliceIntelRemainRounds=15`) across Priority 1a/1d/2e/standby; add Wave 53 pre-exit `commitIntelDoneOnce` in `loop_intel_map` committing 7200s cooldowns + canonical `intel_done` (`reason="intel_all_claimed"`, NEVER faking `staminaLow`, deduped in `finishFlow`) BEFORE `loop_intel_exit`; record `lastInterruptActionRound` in `dismissModalCloseX`, raise `loop_intel_enter` `hud_world_btn` cap `2 -> 3`, and refund swallowed switch attempts on global modal interrupts (`intel_world_switch_interrupt_retry`).
-- (4) [Target 4 — `phone` `effectiveVisitRate` & `ISS-4e0e273d` (`phone_20261209_122314_effb` `mod_autoloop.lua`)] Remove unconditional `standbyTicks >= 12` `guide` wake during `constructionBusyLocked` unless a claimable quest reward banner (`quest_tracker_banner`/`banner_chapter_reward`) is visible; align `markConstructionBusy(..., { fromGuide = true })` to full `remSec` and gate Priority 1c/`guide_progress` on `(not isGuideConstructionBusyLocked() or hasVisibleClaimableQuestReward)` (preserving Wave 59 non-building quest dispatches when `guide_construction_busy_until_ts` is unset).
-- (5) [Target 5 — `mumu1:ISS-5a85aa0f` (`mumu1_20261209_124730_bab1` `mod_city_ops.lua` + `mod_guide.lua`)] When `btn_building_radial_speedup` hits while `speedup.build` is policy-denied or exhausted, `tryCityUpgradeStep` returns `true` with `lastCityOpsAction="radial_speedup_busy"` instead of falling through; `follow_guide` immediately yields `construction_background_yield` (recording `construction_busy_cooldown` + `guide_construction_busy_until_ts`, 0 `quest_scroll_icon` stagnation taps) and `loop_furnace_act` exits cleanly as `furnace_climb_queue_busy`.
-- (6) [Target 6 P0 CRITICAL — `truck_resume` Generic-Modal Cash-Shop Hijack Guard (`mumu1_20261209_130558_bf1e` `mod_truck.lua` + `mod_autoloop.lua`) & `qaClearCooldownModules`] Remove generic orange/blue `isTruckConfirmModal` from `modTruck.isAnyTruckScreen`, require `state.departTapped == true` (active Truck session right after `truck_btn_depart_blue`) AND zero speedup/spend/shop/diamond/hire hazard anchors before ever tapping `truck_btn_confirm_depart_blue`, and wire candidate-only `rt.shouldClearQaCooldown` into `mod_autoloop` persisted cooldown restoration.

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
    maxRounds = MAX_ROUNDS,
    maxSliceExploreStageSec = PARAMS.maxSliceExploreStageSec,
    maxExploreNextStageSliceSec = PARAMS.maxExploreNextStageSliceSec,
    maxSlicePeriodicSec = PARAMS.maxSlicePeriodicSec,
    maxSliceIntelSec = PARAMS.maxSliceIntelSec,
    minSliceIntelRemainRounds = PARAMS.minSliceIntelRemainRounds,
    simulatedSliceElapsedSec = PARAMS.simulatedSliceElapsedSec,
    disableSliceExploreBudget = PARAMS.disableSliceExploreBudget,
    disableSlicePeriodicBudget = PARAMS.disableSlicePeriodicBudget,
    disableSliceIntelBudget = PARAMS.disableSliceIntelBudget,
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
