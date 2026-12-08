-- whiteout-autoloop v1.50.85 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.85 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 50 (`ISS-8e1ff34b` / `hsqsl#113` + `ISS-6ccce534` / `hsqsl#114` + Wave 69 `ESC-93` 1:1 Solo Parity + Research Hardening + Store Canonical Telemetry + Checkin Fade-In Settle + `mumu1` QQ Cross-Sync & World Gather Magnifier/Streak Backoff — 474 anchors, `37/37` suites `214/214` scenarios PASS on BOTH `entry.lua` & `candidate/script.lua` normal + `--dry-commit`, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [`ISS-8e1ff34b` / `hsqsl#113` `world_gather` Blocking Fix (`mod_gather.lua`)] (a) Pre-Search 3-res World Map `行军 X/Y` OCR short-circuit (`MARCH_RATIO_OCR_SPEC_20x9` / `_16x9`, `ocr_probe` 7/7 verified `0.83–0.88` conf across 20:9/16:9/720p expanded+collapsed & `nil` on 0-march snow): when `used >= cap` (`2/2`, `3/3`, etc.), immediately emits `march_queue_full` + backed-off cooldown and exits cleanly to City (`queue_full` -> `B`, 0 wasted Search taps!); (b) Search-No-Result mine-level step-down (`6 -> 5 -> 4 -> ... -> 1`) in `loop_gather_act`/`loop_gather_search`: when `btn_world_search_blue` stays visible 2 ticks after search ("未找到目标" in outer frostland), decrements `effectiveMineLevel`, caches per-resource reachable cap for 1h (`rt.persist`), taps `-`, and re-searches cleanly instead of timing out empty!
-- (2) [`ISS-6ccce534` / `hsqsl#114` & `mumu2` Research Hardening (`mod_research.lua` + `mod_autoloop.lua`)] (a) On `research_started` / `research_done { reason="started" }`, immediately sets `research_busy_cooldown` (`source="research_started"`, 300s) so `autoloop_hub` NEVER re-dispatches `research` 1 round after `qq_open_handoff` starts a tech (`phone_160640_8975`); (b) `markResearchStarted` clears ONLY the current tab's prereq lock (preserving confirmed Academy-prereq-locked sibling tabs like Tab 1 across cycles!); (c) Catches tech prereq modals via `btn_research_prereq_goto_blue` when `modal_upgrade_close_x` is occluded (`research_modal_close_x_fallback` + `key:back`) and stops blind `(640,520)` canvas taps while `<` is visible (`mumu2_145848`); (d) Emits `research_tab_skipped` consistently on grey-locked-only tabs including before `academy_prereq_jump` (`mumu2_150248`); (e) Persists per-tab prereq locks across slices even when Builder 1 stays idle, invalidating ONLY when `research_builder1_was_busy == 1` transitions busy->idle, skipping all-cached trees inside QQ (`all_tabs_cached_qq`), and escalating `onAcademyPrereqJump` cooldown `180s->600s`;
-- (3) [Wave 69 `ESC-93` Solo-Scenario Parity Calibration] Updated 7 stale mock coordinates (`bank_embassy`/`merc_duel`/`rank`/`trap_joy` `btn_instant_finish_diamond_bottom` `y:2412->3052`; `gather`/`march` `world_btn_search_magnifier_day` `y:1750->2390`; `autoloop_wave42` `quick_queue_drawer_marker` `(140,730)->(447,564)`) so all 4 `--solo-dry-test-all` gates pass 100% under strict Wave 69 region clipping;
-- (4) [Store Canonical Telemetry & Checkin Fade-In Settle (`mod_store.lua` + `mod_daily.lua`)] `mod_store` emits canonical `shop_exchange_done` / `shop_free_refresh` alongside `store_*` traces and maps 0-trade/0-refresh `store_done` to `reason="no_free_refresh"` (or `"policy_denied"`) aligned with `gameProfile.js`; `mod_daily.registerCheckinFlow` adds a bounded 2-round `daily_checkin_open_settle` wait after tapping `signal_hud_7day_calendar_red` (`mumu1_145058`) and emits `reason="already_claimed"` (`detail="paid_only_or_already_claimed"`) on paid-only `登录好礼` exits;
-- (5) [`mumu1` `effRate` Boost (`mod_autoloop.lua` + `mod_gather.lua` + `shared_march.lua` + `common_anchors.lua`)] `inspectOpenQuickQueueHandoff` cross-syncs `research_busy_cooldown` (`qq_sync_research_busy_<caller>`, 300s) while Quick-Queue Tab 1 is already open (`mumu1_152023`); extracted snow-immune 3-res `world_btn_search_magnifier_16x9` (`20/20 TP` across 20:9/16:9/720p, `0/1,716 FP`), tightened World Map cloud transition pacing (`700ms`, cap 7), and added consecutive `march_queue_full` streak backoff (`1.0x->1.5x->2.0x` capped at `960s`, i.e. `480s->720s->960s`, reset on dispatch); preserves `gmide.economy.json` & `gmide.conditions.json` 100% verbatim, ZERO spend.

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
