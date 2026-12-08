-- whiteout-autoloop v1.50.80 (com.gof.global — 寒霜启示录-自循环)
-- Screen-aware intelligent dispatcher & Furnace-First zero-spend loop built on gmRuntime v2.6.0 + whiteout/* library.
-- Wave 56.80 (`1440x3200` + `1440x2560` + `720x1280`): Ops Wave 45 (16:9/High-Tier Intel Pins + ISS-6e563a29 Anti-Deadlock + QQ Daily Settle & Arena 5/5/Explore Handoff + 3-Res Rank Heart & 720p Other-Profile/Arena Hub + Truck Non-SSR Confirm & Reward Chest + ISS-ef6f80b0/ISS-2a6c1aa0 Red Packet Settle & Backoff + ESC-68 Compiled Solo Parity — 460 anchors, `33/33` suites `172/172` scenarios PASS on BOTH `entry.lua` & `candidate/script.lua`, `crossSliceGlobalCount = 0`, ZERO spend!):
-- (1) [`lighthouse_intel` 16:9/High-Tier Pins + `ISS-6e563a29`] Extracted 5 0%-FP pins from `mumu1_10_intel_map.png` (`intel_pin_gold_skull`, `purple_skull`, `blue_swords`, `blue_skull_16x9`, `green_skull_16x9`), raised 0-pin `intel_cleared_until_ts` TTL `1500->3600s` & emitted `intel_all_claimed`; aligned `intel` `onQueueFull` cooldown to `march_queue_full_until_ts` and added `canWakeIntelForGatherDeferral` across all 3 gather lanes so stale `al_cd_intel` never deadlocks `world_gather`;
-- (2) [`ISS-a876392d` / `ISS-2605e41d` QQ Daily + `ISS-ef6f80b0` / `ISS-2a6c1aa0` Red Packet] Added 3-tick enter / 4-tick drawer slide-in settle in `loop_qq_daily_enter/act`, widened 16:9 `hud_quick_queue_tab`/`_snow` `y1=1360`, cleared stale `emptyLock("arena")` on live `quick_queue_arena_go_red` (`5/5`), handed off `探险挂机收益` to `sExploreEnter`; added 350ms sleep + 10-tick Chat settle, clean `btn_chat_close_x` exit, `red_packet_done`, and `600->1200->1800s` empty backoff to `mod_daily.registerRedPacketFlow`;
-- (3) [3-Res `N_rank`, 720p Arena Hub, 16:9 Arena Picker & `player:profile`] Added native 720p `arena_screen_header_720p` (`issue_a093d07f6c.png`) & `rank_other_profile_bottom_bar_720p` (`issue_3cfda4689d.png`), fixed `isArenaScreen` so `explore_hub_header` prefix never suppresses Arena Hub, guarded `modal_alliance_switch_close_x` off `inSubscreen`/`modal_arena_list_header`, guarded `explore_battle_defeat_return_city` off Chief/Rank profiles, re-extracted 3-res `rank_other_profile_heart_btn` + `bottom_right` Gift guard, and added `player_btn_rank_bottom` + frost avatar to `mod_player.lua`;
-- (4) [`N_truck` Non-SSR Confirmation Modal & Reward Chest] Extracted `truck_btn_confirm_depart_blue` (`phone_05_after_depart_tap.png`: free blue `确定`) & `truck_slot_reward_chest` (`phone_03_truck_main.png`), handling two-step live departure confirmation + reward harvest while keeping `BtnRefresh` hard-banned;
-- (5) [`chief_orders` / `alliance_pipeline` / `ESC-68`] Emitted `chief_order_standby` on verified empty/busy shelf, added 350ms sleep + `waitTicks>=10` on `daily_alliance_wait`, added `wave5680_rank_qq_intel_migrated` one-shot migration, and achieved 100% compiled+draft solo parity (`33/33` suites, `172/172` scenarios); `gmide.economy.json` & `gmide.conditions.json` (`592b96b46b647b2c`) 100% verbatim, ZERO spend.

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
