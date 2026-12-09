-- whiteout-autoloop v1.50.103 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.103 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 68 (`mumu1_20261209_210901_b5fd` false `wilderness_locked` 10m lockout elimination + `mumu1` `53fb`/`ff27`/`e15e` & `mumu2` `bed6` `qq_daily_sweep` Warehouse pan settle, lossless `warehouse_supply_chest_bubble` anchor, 720p post-Warehouse overlay dismissal & instant-claim multi-row chaining + `mumu2` `b5b7` `guide_quest_needs_explore_until_ts` & full-duration `explore_defeat` guide sync + `mumu1` escalating `alliance_gated_standby_streak` / `alliance_chest_empty_streak` `{1800,3600,5400}` & `mod_city_ops` post-refill Barracks settle `<4` — 525 anchors, `55/55` suites `388/388` scenarios PASS across all 6 matrices, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [P1 `mumu1_20261209_210901_b5fd` Eliminate False `wilderness_locked` 10m Lockout on Unlocked Accounts (`common_nav.lua` + `shared_march.lua` + `mod_intel.lua` + `mod_gather.lua` + `mod_favorites.lua` + `mod_autoloop.lua`)] (a) Add `nav.confirmWildernessUnlocked(r, tracker)` setting ephemeral `tracker.wildernessUnlockedConfirmed = true` (0 `_G` globals) and clearing `tracker.wildernessLocked` / persisted `wilderness_locked_until_ts` whenever World Map (`hud_city_btn`), Intel screen, World Search, March Deploy, or Favorites Panel is observed; (b) in `common_nav.tryBackOrClose` `modal_wilderness_explore_close_x` branch, still dismiss unrelated modals cleanly (e.g. Furnace Temperature modal) while NEVER firing `wilderness_locked_cooldown` or setting `tracker.wildernessLocked`/`wildernessModalJustClosed` once `tracker.wildernessUnlockedConfirmed == true`; (c) track per-visit `st.reachedWorld` in `mod_intel`, `mod_gather`, and `mod_favorites`, guard `inWorldEntry` & `commitIntelDoneOnce`/`finishFlow` against `"wilderness_locked"` once unlocked or yielded (preserving pre-Lv.6 genuine `wilderness_locked` when `reachedWorld == false` and 0 yield), raise `mod_intel` `sExit` `cityReturnSettleTicks < 5` (`5x450ms`), and relocate `dismiss_intel_modal_backdrop` tap from `(720, 200)` (directly on `hud_temp_badge`!) to safe non-HUD snow `(200, 360, attach="top")`.
-- (2) [P1 `mumu1` `53fb`/`ff27`/`e15e` & `mumu2` `bed6` `qq_daily_sweep` Warehouse Pan Settle, Direct Floating Chest Bubble Anchor, 720p Post-Warehouse Overlay Dismissal & Instant-Claim Chaining (`common_anchors.lua` + `mod_autoloop.lua`)] (a) Extract lossless `warehouse_supply_chest_bubble` (`capture={1440,2560}`, `attach="center"`, `strictRegion=true`, `tapOffset={-12,5}`, Tier 2 verified `25/25 TP score=1.0` across `1440x2560` & `720x1280` frost frames, `0/2,015 + 0/122 golden_corpus = 0.00% FP`); (b) in `sQqDailyAct`, immediately tap `tutorial_hand_dl` (`source="tutorial_hand"`) or `warehouse_supply_chest_bubble` (`source="chest_bubble"`), and absorb 1 bounded pan settle tick (`cityTodoSettleTicks < 1`, `heartbeat("qq_daily_city_todo_settle")`, `r.sleep(550)`) before falling through to `instant_city_claim`; (c) mirror `activityClaimed`'s bounded inline celebration overlay dismissal (`warehouseDismissTicks < 2`, safe `(720, 450, attach="top")`, `qq_daily_warehouse_reward_dismissed`) when `warehouseHandTapped == true` off HUD and 720p misses `warehouse_supply_reward_girl`; (d) on confirmed `instant_city_claim` with `reopenAfterTodo < 3`, `not instantReopenDone`, and `nav.hasQuickQueueRedDot`, re-open once (`qq_daily_reopen_after_instant`).
-- (3) [P1 `mumu2_20261209_212701_b5b7` Eliminate Repetitive `guide_yield:explore_defeat_cooldown` Busy Bounces (`mod_autoloop.lua` + `mod_guide.lua`)] Persist `guide_quest_needs_explore_until_ts` (`w62.GUIDE_QUEST_NEEDS_EXPLORE_TTL_SEC = 14400`, set on `explore_defeat_cooldown`/`explore_defeat_yield`, cleared on explore victory / non-explore guide yields / `guide_chapter_claimed` / QA clear); in startup restore and `recordExploreDefeat()`, re-sync `guide_explore_blocked_until_ts` and `guide` cooldown to full `remSec` (`3600s`–`14400s`, removing the artificial `1800s` cap!) whenever `isGuideExploreBlocked() or w62.isGuideQuestNeedsExplore()` (exempting `hasVisibleClaimableQuestReward`); guard `curIntelYield` & `curFurnaceYield` hooks against wiping active `isGuideExploreBlocked()` / `isGuideConstructionBusyLocked()`.
-- (4) [P2 `mumu1` `53fb`/`e15e` Escalating Alliance Gated Standby & Chest Empty Backoff (`mod_autoloop.lua` + `mod_alliance.lua`) + `mumu2` `b5b7` Post-Refill Barracks Settle (`mod_city_ops.lua`)] Persist `alliance_gated_standby_streak` and `alliance_chest_empty_streak` (`{ 1800, 3600, 5400 }`), propagate escalated cooldown into `alliance_pipeline`, reset both streaks on any genuine Alliance yield, and raise `mod_city_ops` `maxNoBtnSettle` after `refilledThisVisit` from `3` to `4` (`+1` 400ms settle beat for slow 720p fadeout); added `solo_autoloop_wave68_scenarios.json` (9 scenarios across 16:9 / 720p); preserves `gmide.economy.json` and `gmide.conditions.json` (`policyHash 739f3b0ac8b1a6f3`) verbatim.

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
