-- whiteout-autoloop v1.50.68 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.68 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 33 (`ISS-0fef1ed4` / `hsqsl#34` + `ISS-858a1306` / `hsqsl#35` — Wave 46 Declarative Game Economy Policy Graph & Runtime Consumer Integration + Barracks `explore_skill_tutorial_tip` P0-Adjacent FP Elimination — 34/39 = 87.2% built + 133 runtime edges + gmEngine 1.4.0 Clean-VM Ready `crossSliceGlobalCount: 0`!):
-- (1) Embeds Git-tracked `gmide.economy.json` (`_G.GM_ECONOMY_POLICY`, P0 hard-locks on cash/Frost Star/Diamond + user Dashboard rules verbatim) into self-contained packages;
-- (2) Zero-Leakage Speedup Policy Gate (`rt.canSpend`/`rt.commitSpend` + anti-stall early-exit) across `shared_accel.lua`, `mod_accel_ops.lua`, `mod_city_ops.lua`, `mod_research.lua`, `mod_guide.lua`, and `mod_autoloop.lua`;
-- (3) Shop & Shortage & Hero Consumer Gates across `shared_shop.lua` (`currency.alliance_coin` + per-destination edges), `mod_store.lua` (`resource.meat` safe trades, 0-cost free refresh preserved), `mod_city_ops.lua`/`mod_research.lua` (`resource.*.box_10k/1k` shortage refills & Bag crates), `mod_hero.lua` (`item.silver_key`/`item.gold_key`/`item.hero_xp`), and `mod_hero_equip.lua` (`item.hero_gear_stone` stone-consuming enhance);
-- (4) `ISS-858a1306` (`hsqsl#35`): Hardens `explore_skill_tutorial_tip` (`sim=93/minScore=0.96/strictRegion=true/fallback=false/capture={1440,3200}`, 0 FP on 720p Barracks) + adds structural Barracks/back-arrow/modal guards in `mod_exploration.lua` & `mod_autoloop.lua` + Barracks busy `speedup.train` policy audit & clean `<` exit; 32 modules, 416 anchors, ZERO spend.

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
