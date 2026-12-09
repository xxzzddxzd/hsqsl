-- whiteout-autoloop v1.50.101 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.101 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 66 (`mumu1` `2f7c` Research Enter Modal/Transition Hardening + `b431` Mail Detail Subscreen Recovery + `mumu2:ISS-f480eae4` Escalating `intel` Confirm-Block & Zero-Inversion Same-Slice Gather Unblock + `mumu1` `e256`/`d1cc` Intel `march_queue_full` Cooldown Sync / 5th-Tier 1800s & World->City Cloud-Wipe Settle — 524 anchors, `53/53` suites `373/373` scenarios PASS across all 6 matrices, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [P1 `academy_research` & `mail` Subscreen Hardening (`mod_research.lua` + `mod_daily.lua`)] In `loop_research_enter` (`mumu1_20261209_190431_2f7c` r4–r10): (a) if a Research node detail modal (`btn_research_start_blue`/`_720p`, `btn_research_prereq_goto_blue`, `research_modal_maxed_badge`) is already visible off City HUD after `st.jumpedToBuilding`, hand off directly to `sTree` (`research_enter_node_modal_handoff`); (b) if an incidental close-X modal (`modal_upgrade_close_x`/`modal_wilderness_explore_close_x`) occludes `research_screen_marker` off City HUD, dismiss via `nav.tryBackOrClose` (bounded `st.enterModalDismisses < 2`, trace `research_enter_dismiss_modal`) WITHOUT advancing `st.phase`; (c) gate `research_claim_bubble` / `research_radial_retry` strictly on `nav.isInCity` and absorb up to 2 non-City transition settle ticks (`heartbeat("research_open_settle")`) after `research_radial_btn`. In `loop_mail_claim` (`mumu1_20261209_183906_b431` r2–r14): if landed inside a single Mail detail subscreen (`inMailSubscreen` & `not onMail`), back out cleanly via `nav.tapBackArrowOrKey` (bounded `st.detailBackTries < 2`, trace `daily_mail_detail_back`), reset `waitTicks=0`, and claim from Mail inbox instead of `empty_exit`.
-- (2) [P2 `mumu2:ISS-f480eae4` `LOW_DISPATCH_COVERAGE::gather` & `intel` `march_deploy_confirm_blocked` Escalation (`mod_intel.lua` + `mod_autoloop.lua`)] Persist escalating `intel_march_confirm_blocked_streak` in `rt.persist` (`{ 240, 480, 720, 900 }`, resetting on clean completion without `marchDeployBlocked` and via `qaExtraLocks.intel`), synced across `intel_march_confirm_blocked_until_ts`, `intel_march_deploy_confirm_blocked`, `intel_march_deploy_confirm_cooldown`, and `intel` cooldown; track per-slice `tracker.intelRanThisSlice = true` (zero `_G` globals) so when `intel` ALREADY ran first in THIS slice and hit a troop-deficit confirm modal (`isIntelMarchConfirmBlocked()`), `shouldDeferGatherForStaminaTasks` unlocks `world_gather` in the SAME slice (`gather_unlocked_after_intel_confirm_blocked`, `firstIntelIndex < firstGatherDispatchIndex` -> `intelBeforeGather=true`, `gatherBeforeIntel=false`) while keeping `world_gather` strictly deferred on subsequent slices!
-- (3) [P2 `mumu1` `intel` `march_queue_full` Cooldown Sync / 5th-Tier 1800s & World->City Exit Settle (`mod_intel.lua` + `mod_autoloop.lua`)] Extend `INTEL_MARCH_QUEUE_FULL_SCHEDULE` to `{ 600, 900, 1200, 1500, 1800 }` and return `(cdSec, streak)` from `onQueueFull` so `mod_intel.lua` updates `fullSec` + `st.queueFullCooldownSec` BEFORE emitting `intel_march_queue_full_exit` (eliminating stale `600s` trace); arm a bounded 3-tick `awaitingCityReturn` cloud-wipe settle guard (`heartbeat("intel_city_return_settle")`, `sleep(500)`) in `loop_intel_exit` right after tapping `hud_city_btn` so `dismiss_intel_modal_backdrop` / hardware `key("back")` never fire mid-cloud-wipe and pop the Exit Game dialog (`mumu1_20261209_190639_e256` & `d1cc`).
-- (4) [Verification] Added `solo_autoloop_wave66_scenarios.json` (12 scenarios across 720p/16:9/20:9 with Wave 91 `ESC-154` trace assertions); preserves `gmide.economy.json` and `gmide.conditions.json` (`policyHash 739f3b0ac8b1a6f3`) verbatim.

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
