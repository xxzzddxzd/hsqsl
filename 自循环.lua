-- whiteout-autoloop v1.50.112 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.112 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 77 (`mumu1:ISS-a0f9d998` / `hsqsl#153` & `mumu1:ISS-c37795f1` — 3-Layer Fix for 2-Button Troop-Imbalance Confirm Modal Period-2 Intel Oscillation & `CROSS_SLICE_MACRO_LOOP` — 532 anchors, `75/75` suites `498/498` scenarios PASS, `crossSliceGlobalCount = 0`, `undefinedGlobalReadCount = 0`, ZERO spend!):
-- (1) [Hardened `btn_speedup_use_blue` (`common_anchors.lua`)] Replaced legacy 5-pixel anchor (`0x4DA0F5`, `sim=88`, no `capture`/`minScore`/`strictRegion`) that false-hit RIGHT blue `出征` at `(1022,1575)` on `mumu1` `1440x2560` 2-button `确认` modal and defeated `common_nav`'s exit-dialog interrupt (`onSpeedupOrUpgradeForExitGuard=true`). Re-extracted via `anchor_extract` co-anchoring `使用` (`0x0A75EA`) with centered `一键使用` top + right-side pale-blue surround (`180|82|0xDAE6F7`, strictly clear of MIUI KM bubble, `region={780,1800,1140,2150}`, `capture={1440,3200}`, `attach="center"`, `similarity=90`, `minScore=0.95`, `fallback=false`, `strictRegion=true`, `tapOffset={52,-74}`); Tier-2 full-corpus verified 4/4 TP (20:9 + 16:9, score=1.0), 0/2,081 FP (0.00% FP) + 0/123 golden_corpus FP + 0/3 confirm modal FP (all 7 `onSpeedupOrUpgradeForExitGuard` anchors 0/3 FP on confirm modals!).
-- (2) [Hardened `btn_world_beast_attack_orange` (`common_anchors.lua`)] Replaced legacy 5-pixel anchor (`region={440,1250,1000,2720}`, no `strictRegion`/`capture`/`minScore`) that false-hit LEFT orange `取消` at `(436,1598)` on `mumu1` `1440x2560` 2-button `确认` modal (driving period-2 `btn_world_march_deploy_blue -> btn_world_beast_attack_orange` oscillation & 46 phantom commits!) and paid pack banners. Re-extracted via `anchor_extract` centered on `攻击` (`x∈[630,810]` `strictRegion=true`, `y∈[1450,2680]`, `capture={1440,3200}`, `attach="center"`, `similarity=90`, `minScore=0.95`, `fallback=false`, `tapOffset={15,0}`, variable-stamina-digit-free); Tier-2 full-corpus verified 10/10 TP across 20:9 + 16:9 + 720p (above- & below-tile cards, score=1.0), 0/2,075 FP (0.00% FP) + 0/124 golden_corpus FP + 0/3 confirm modal FP!
-- (3) [Defense-in-Depth Confirm Modal Guards (`mod_intel.lua` + `mod_gather.lua` + `mod_city_ops.lua` + `mod_guide.lua` + `shared_march.lua`)] Guarded `mod_intel.lua` `hasActiveTaskUi` & `sAct` step 3 (plus all sibling `btn_world_beast_attack_orange` callers) against `modal_exit_game_cancel_orange` (0 new top-level locals); added belt-and-suspenders direct LEFT orange `取消` dismissal (`dismiss_march_deploy_confirm_direct`, STRICTLY NEVER right blue!) + phantom-dispatch rollback + `intel_march_confirm_blocked_until_ts` (`240->480->720->900s`) in `handleStaminaOrQueueFullModal`; added 4-scenario `solo_autoloop_wave77_scenarios.json` (`75/75` suites / `498/498` scenarios PASS); preserves `gmide.economy.json` verbatim.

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
    sliceWindowSec = PARAMS.sliceWindowSec,
    enablePaceBudget = PARAMS.enablePaceBudget,
    maxSliceExploreStageSec = PARAMS.maxSliceExploreStageSec,
    maxExploreNextStageSliceSec = PARAMS.maxExploreNextStageSliceSec,
    maxSlicePeriodicSec = PARAMS.maxSlicePeriodicSec,
    maxSliceIntelSec = PARAMS.maxSliceIntelSec,
    minSliceIntelRemainRounds = PARAMS.minSliceIntelRemainRounds,
    maxSliceResearchSec = PARAMS.maxSliceResearchSec,
    minSliceResearchRemainRounds = PARAMS.minSliceResearchRemainRounds,
    maxSliceGatherSec = PARAMS.maxSliceGatherSec,
    minSliceGatherRemainRounds = PARAMS.minSliceGatherRemainRounds,
    maxSliceQqDailySec = PARAMS.maxSliceQqDailySec,
    maxSliceEventsSec = PARAMS.maxSliceEventsSec,
    maxSliceVipSec = PARAMS.maxSliceVipSec,
    maxSliceHeroSec = PARAMS.maxSliceHeroSec,
    maxSliceCityQueueSec = PARAMS.maxSliceCityQueueSec,
    maxSliceQuickModalSec = PARAMS.maxSliceQuickModalSec,
    maxSliceFastHudSec = PARAMS.maxSliceFastHudSec,
    maxSliceStandbyWakeSec = PARAMS.maxSliceStandbyWakeSec,
    simulatedSliceElapsedSec = PARAMS.simulatedSliceElapsedSec,
    disableSliceHubBudget = PARAMS.disableSliceHubBudget,
    disableSliceCityQueueBudget = PARAMS.disableSliceCityQueueBudget,
    disableSliceQuickModalBudget = PARAMS.disableSliceQuickModalBudget,
    disableSliceFastHudBudget = PARAMS.disableSliceFastHudBudget,
    disableSliceExploreBudget = PARAMS.disableSliceExploreBudget,
    disableSlicePeriodicBudget = PARAMS.disableSlicePeriodicBudget,
    disableSliceIntelBudget = PARAMS.disableSliceIntelBudget,
    disableSliceResearchBudget = PARAMS.disableSliceResearchBudget,
    disableSliceGatherBudget = PARAMS.disableSliceGatherBudget,
    disableSliceQqDailyBudget = PARAMS.disableSliceQqDailyBudget,
    disableSliceEventsBudget = PARAMS.disableSliceEventsBudget,
    disableSliceVipBudget = PARAMS.disableSliceVipBudget,
    disableSliceHeroBudget = PARAMS.disableSliceHeroBudget,
    disableSliceStandbyWakeBudget = PARAMS.disableSliceStandbyWakeBudget,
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
