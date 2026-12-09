-- whiteout-autoloop v1.50.92 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.92 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 57 (Missions 3-Res HUD Badge + 2/3-Tab Growth & Main Quest Sweep + Mail 16:9/720p Unread Tab Switch & Dropped-Tap Retry + Quick-Queue Daily Scrolled-Row Arena Guard / Epic Recruit / 720p Alliance Collision Guard / 每日活跃激励 & 仓库补给 Inline Claim + ISS-542a9079 Alliance Shop Confirm-Modal Period-2 Loop & Hazard-Exit Guard — 516 anchors, `44/44` suites `279/279` scenarios PASS on all 6 matrices, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [Pillar 1 — Missions Red-Dot Persistence (`ISS-a4ba434c` `mumu1` + `ISS-8fba3413` `phone`) (`common_anchors.lua` + `mod_daily.lua` + `mod_autoloop.lua`)] (a) Extract background-independent & digit-agnostic `signal_hud_missions_badge_v3` (opaque scroll parchment/ring + left/right red rims, 100% TP across `1440x3200`/`1440x2560`/`720x1280`, badge `1`/`2`+, clear & `-69.9°C` frost) and wire into `autoloop_hub` & `registerMissionsFlow`; (b) Rebuild `missions_tab_growth_inactive_red` (`region={580,2240,960,2450}`, `tapOffset={-180,-30}`, Tier-2 `10/10 TP`, `0/1,483 = 0.00% FP` across 2-tab `phone` & 3-tab `mumu1`/`mumu2`); (c) Extract `btn_main_quest_claim_green` locked onto the warm-gold `主线任务` card (`0xEECE83`, Tier-2 `1/1 TP`, `0/1,506 = 0.00% FP`); (d) Remove `st.claimed == 0` guard in `mod_daily.lua` so every Missions visit probes `成长任务` once after claiming Daily, plus bounded 1x `daily_missions_switch_growth_retry` if reward-banner fade-out swallows the first Growth tap!
-- (2) [Pillar 2 — Mail 16:9/720p Unread Tab Switch (`mail_claim` 0% `mumu1` + `phone_024910` dropped tap) (`common_anchors.lua` + `common_nav.lua` + `mod_daily.lua`)] (a) Extract `mail_tab_inactive_red_dot_16x9` (Tier-2 `7/7 TP`, `0/1,486 = 0.00% FP`) and unique `mail_screen_header_16x9` (`收藏` tab marker; Tier-2 `7/7 TP`, `0/1,510 = 0.00% FP`) and wire into `nav.isMailScreen`/`isBagScreen` & `registerMailFlow`; (b) Add bounded 1x City-HUD `daily_mail_reopen_retry` in `loop_mail_claim` when the initial `hud_btn_mail` tap drops on City HUD!
-- (3) [Pillar 3 — Quick-Queue Tab 3 `日常` Scrolled-Row Arena Guard, Epic Recruit, 720p Alliance Collision Guard, `每日活跃激励` & `仓库补给` Inline Claim + No-Phantom-Claim Guard (`ISS-250404ad` `mumu2` + `ISS-06162e19` `phone`) (`common_anchors.lua` + `shared_queue.lua` + `mod_autoloop.lua`)] (a) Center `quick_queue_tab_daily_red` `tapOffset={-130,52}` across 3 res and require `quick_queue_arena_icon` within `95 * sy` of `quick_queue_arena_go_red` in BOTH `shared_queue.readDailySnapshot` AND `loop_qq_daily_act` (`scrollDownTries == 0`); (b) Extract `quick_queue_daily_epic_recruit_icon` (`13/13 TP, 0/1,480 FP`) & `_720p` (`3/3 TP, 0/1,490 FP`) routing scrolled `史诗招募` to Hero Recruit, plus `claimedIconYs` 720p Alliance collision guard; (c) Extract `alliance_activity_screen_marker` (`1/1 TP, 0/1,517 FP`) + static `btn_alliance_activity_personal_chest_gold` (`1/1 TP, 0/1,542 FP`) + `warehouse_supply_reward_girl` (`1/1 TP, 0/1,492 FP`) to claim `每日活跃激励` (`个人活跃激励宝箱`) & `仓库补给` inline with bounded 1x QQ reopen (`qq_daily_reopen_after_activity`/`_warehouse`), defer `qq_daily_todo_claimed` until confirmed, AND dismiss unrecognized todo subscreens cleanly with `claimed=0, cooldownSec=300, reason="unhandled_todo_subscreen"`!
-- (4) [Pillar 4 — `ISS-542a9079` (#120 `mumu2` `REPEATING_ACTION_LOOP` & `mumu2_052014` `STATE_STUCK_ZERO_ACTION` in `loop_alliance_action`) (`common_nav.lua` + `shared_shop.lua` + `mod_alliance.lua`)] Yield `btn_diamond_instant_yellow` ONLY when BOTH `alliance_shop_confirm_header` AND positive silver-blue coin whitelist `btn_alliance_shop_buy_coin` match in BOTH `common_nav.lua` AND `shared_shop.isCurrencyHazardPresent` (strict P0 preserved on all non-whitelisted diamond/cash hazards!), bound per-item shelf selections via `state.selectCounts` (`shop_item_dismissed_skip`), and dismiss `modal_close_x_mid`/`key:back` + transition to `sExit` on `shop_hazard_blocked` in `mod_alliance.lua`. Preserves `gmide.economy.json` & `gmide.conditions.json` 100% verbatim, ZERO spend.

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
