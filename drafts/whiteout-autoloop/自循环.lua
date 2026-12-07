-- whiteout-autoloop v1.50.73 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.73 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 38 (`ISS-db1e1385` Research Tab 1 Starvation + `ISS-bf9d4650` Intel Taller-Card Funnel Drop-Off — 425 anchors, `gmide.conditions.json`, `23/23` suites = `104/104` PASS!):
-- (1) `ISS-db1e1385` (`RESEARCH_TAB_STARVATION` across `phone`/`mumu1`/`mumu2`): Re-extracted `research_node_unmaxed` from lossless `phone_tab1_s0.png` as a compact 56px-tall, icon-free lower-right blue hex bevel (`0x017DC3`) + narrow `k/n` pill geometry (`134px` vs `160px` `MAX` pill, `sim=91`, `strictRegion=true`, `capture={1440,3200}`, `attach="center"`, `tapOffset={-64,-75}`), eliminating top-apex `0|-228` artwork occlusion (`器材优化` microscope, `工具改良` lid) and 720p `MAX`-pill `tolerance=35` false hits (35/35 TP score=1.00 across 3 tabs & 3 res, 0.00% FP across full 3-res corpus); widened top-row `VISUAL_SCAN_BANDS[1..3]` `y1: 620->560`, versioned persisted locks to `research_maxed_nodes_v2` (1800s TTL, auto-cleared on `research_started`) & `research_prereq_locked_until_ts_v2` + one-shot `wave5673_research_intel_migrated` upgrade reset + `ignorePrereqCache` in `soloModule="research"` (`6/6` `solo_research_scenarios.json` PASS);
-- (2) `ISS-bf9d4650` (`FUNNEL_DROP_OFF` on `intel`): Widened `btn_intel_goto_view_blue` bottom `y2: 2244->2400` (`capture={1440,3200}`, 0.00% FP across full 3-res corpus) for taller high-tier blue-skull Intel cards whose `前往查看` shifts ~100px lower (`y~2255`), and replaced drifting `modal_intel_card_header_720p` `+74*scale` offset tap with horizontally centered (`x=720`, `attach="center"`) multi-height CTA fallback (`2140 -> 2255 -> 2088`) + 2 new `solo_intel_scenarios.json` regressions (`9/9` PASS); `gmide.economy.json` (`policyHash: 81c8d3a8c31a9c82`) & `gmide.conditions.json` 100% verbatim, ZERO spend.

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
    allowDaily = PARAMS.allowDaily,
    allowBag = PARAMS.allowBag == true,
    allowSurvivors = PARAMS.allowSurvivors,
    allowIntel = PARAMS.allowIntel,
    allowGather = PARAMS.allowGather,
    maxIntelTasks = PARAMS.maxIntelTasks,
    stopWhenIdle = PARAMS.stopWhenIdle,
    allowExit = PARAMS.allowExit,
})

rt.run(entryState)
