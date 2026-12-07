-- whiteout-autoloop v1.50.76 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.76 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 41 (P0/P1 `ISS-df6635c9` Survivors visual blue-`+` fast sweep, key-back exit shielding `首充` paid rail & standby-wake no-vacancy lock + P1 `ISS-a9331f6c` `march_queue_full` >=480s unification across `mod_intel`/`mod_autoloop` + Wave 54 `<100%` `furnace`/`troops`/`research` `-50°C` blizzard Quick-Queue & `日常→城镇` tab switching + per-tab prereq-locked `research_tab_skipped` cache + P0 hardened `modal_upgrade_close_x` & Wave 54 `ESC-50` `gmRuntime.lua` lazy HUD probe — 429 anchors, `29/29` suites = `141/141` PASS!):
-- (1) P0/P1 `ISS-df6635c9` (`hsqsl#82` `mumu1` `loop_survivors_assign` `CROSS_SLICE_MACRO_LOOP` + P0 `loop_survivors_exit` paid-rail bleed-through): Extracted 0%-FP lossless `survivors_assign_plus_blue` (`1215..1375`, `capture={1440,2560}`, 9/9 TP, 0/1,265 FP across 1,274 PNGs); replaced 10+6 blind fixed-row taps in `mod_city_ops.lua` with visual active blue-`+` scanning (0 wasted taps on full grey-`+` pages, bottom-clipped row excluded on Page 1, capped `<=4` taps/row & `<=14` rounds, persisted 1-time `survivors_intro_dismissed`); eliminated raw right-edge `survivors_panel_close_x` tap `(1372*s, my-314*s)` over City HUD `首充` paid rail in `loop_survivors_exit` (now dismisses via hardware `key("back")` first with top-center dimmed-mask fallback `(720*s,120*s)` and `exitTicks<6` cap); added `setEmptyUntil("survivors", +900s)` in `mod_autoloop.lua` `onNoVacancy` (cleared on arrival/city upgrade) so `autoloop_standby_wake` never re-enters 100%-full workplaces;
-- (2) P1 `ISS-a9331f6c` (`hsqsl#83` `CROSS_SLICE_MACRO_LOOP` on `modal_march_queue_full_header` / `intel_march_queue_full_exit`): Replaced hardcoded `120s` in `mod_intel.lua` with policy-aware `math.max(480, world_gather.cooldownSec)` non-shortening `march_queue_full_until_ts` persistence, clean `reason="march_queue_full"` busy-lock telemetry (`staminaLow=false`), `onQueueFull` callback cooling both `intel` and `gather`, and `sMap` post-claim dispatch skip while cooling; enforced `not marchQueueFullLocked` on `mod_autoloop.lua` Priority 2e `intel` dispatch & `guide` `intel_handoff` and unified `guide` `march_queue_full` backoff to `>=480s`;
-- (3) Wave 54 `<100%` optimization (`furnace`, `troops`, `research`, `research:tab1`): Extracted 0%-FP `-50°C` blizzard `hud_quick_queue_tab_blizzard_red` & frost-immune right-half `quick_queue_tab_city_active_frost` (`x>=169`, 24/24 TP, 0/1,250 FP); added `nav.markQuickQueueUnlocked`/`isQuickQueueKnownUnlocked` (`qq_unlocked=1`), `nav.isQuickQueueCityTabActive`, and anchor-relative `nav.trySwitchQuickQueueToCityTab` across `common_nav.lua`/`shared_queue.lua`/`mod_city_ops.lua`/`mod_research.lua` (fixing `phone` `-50°C` blizzard Pre-QQ misroute & `qq_timeout`, `mumu2 9cf0` `st.openTries`/`st.ticks` `qq_absent`, and `mumu2 e66a` `日常` tab `research_qq_timeout`); added auto-invalidating per-tab prereq-locked cache (`research_tab_locked_until_v1_<tab>`, emits `research_tab_skipped`) and fixed Lua `allowFurnaceClimb=false` ternary pitfall in `mod_autoloop.lua`;
-- (4) P0 Safety Shield: Hardened `modal_upgrade_close_x` (`0x6892CE` + crisp `X` `0xC5DCFF` + modal body `0xDAE6F7`, `sim=91`, `minScore=0.95`, `strictRegion=true`, `capture={1440,3200}`, 0% HUD/paid-rail FP across 1,274 PNGs) and bundled Wave 54 `ESC-50` `gmRuntime.lua` lazy HUD probe (`solo_intel` 10 + `solo_autoloop_wave41` 10 scenarios); `gmide.economy.json` (`81c8d3a8c31a9c82`) & `gmide.conditions.json` (`dea711b53cdabc92`) 100% verbatim, ZERO spend.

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
