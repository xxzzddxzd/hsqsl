-- whiteout/mod_autoloop.lua
-- Screen-Aware Dynamic Dispatcher + Continuous Loop for Whiteout Survival (com.gof.global).
-- Recognizes current screen state (tutorial hands, building drawers, exploration, hero, mail, VIP,
-- daily missions, world map, or clean City HUD) and dispatches composable whiteout/* micro-flows
-- with per-module cooldowns and zero diamond/cash spending.

local nav = require("whiteout.common_nav")
local modExplore = require("whiteout.mod_exploration")
local modHero = require("whiteout.mod_hero")
local modDaily = require("whiteout.mod_daily")
local modGuide = require("whiteout.mod_guide")
local modCityOps = require("whiteout.mod_city_ops")
local modResearch = require("whiteout.mod_research")
local modIntel = require("whiteout.mod_intel")
local modHospital = require("whiteout.mod_hospital")
local modArena = require("whiteout.mod_arena")
local modStore = require("whiteout.mod_store")
local modAlliance = require("whiteout.mod_alliance")
local modGather = require("whiteout.mod_gather")
local modHeroEquip = require("whiteout.mod_hero_equip")
local modRankedEvents = require("whiteout.mod_ranked_events")
local modAutoRally = require("whiteout.mod_auto_rally")
local modBankEmbassy = require("whiteout.mod_bank_embassy")
local modPlayer = require("whiteout.mod_player")
local modTrapJoy = require("whiteout.mod_trap_joy")
local modMercDuel = require("whiteout.mod_merc_duel")
local modAccelOps = require("whiteout.mod_accel_ops")
local modFavorites = require("whiteout.mod_favorites")
local modMacroPlan = require("whiteout.mod_macro_plan")
local modTrials = require("whiteout.mod_trials")
local modRank = require("whiteout.mod_rank")
local modTruck = require("whiteout.mod_truck")
local modMobilization = require("whiteout.mod_mobilization")
local sharedFormation = require("whiteout.shared_formation")
local sharedEventClaim = require("whiteout.shared_event_claim")
local sharedShop = require("whiteout.shared_shop")
local sharedAccel = require("whiteout.shared_accel")
local sharedQueue = require("whiteout.shared_queue")
local sharedMarch = require("whiteout.shared_march")

local M = {}

local INTEL_SUBSCREEN_ANCHORS = {
    "btn_intel_goto_view_blue",
    "btn_intel_goto_view_blue_720p",
    "modal_intel_card_header_720p",
    "btn_intel_rescue_green",
    "btn_intel_rescue_green_720p",
    "btn_intel_explore_blue",
}

local FURNACE_SUBSCREEN_ANCHORS = {
    "modal_get_more_header",
    "furnace_drawer_energy_gauge",
    "btn_furnace_drawer_upgrade",
    "btn_furnace_drawer_upgrade_left",
    "btn_upgrade_bottom_right_blue",
    "btn_furnace_speedup_bottom_right",
    "btn_building_alliance_help_bubble_city",
    "btn_building_alliance_help_bubble",
    "icon_upgrade_cancel_red",
    "btn_prereq_goto_blue",
    "btn_prereq_goto_blue_720p",
    "btn_prereq_goto_blue_left",
    "modal_speedup_header",
    "btn_modal_upgrade_blue",
    "btn_building_radial_upgrade",
    "btn_building_radial_speedup",
}

local RESEARCH_SUBSCREEN_ANCHORS = {
    "research_screen_marker",
}

local GUIDE_SUBSCREEN_ANCHORS = {
    "tutorial_hand_dl",
    "tutorial_hand_dr",
    "tutorial_hand_down",
    "tutorial_hand_ul",
    "tutorial_hand_up",
    "tutorial_hand_ur",
    "chapter_header_title",
    "btn_claim_green",
    "btn_claim_all_green",
    "modal_survivor_arrival_goto",
    "btn_build_bottom",
    "btn_upgrade_bottom_blue",
    "btn_build_bottom_v2",
    "btn_survivor_assign_plus_green",
    "btn_upgrade_bottom",
    "btn_building_header_upgrade",
    "furnace_drawer_energy_gauge",
    "btn_furnace_drawer_upgrade",
    "btn_furnace_drawer_upgrade_left",
    "btn_upgrade_bottom_right_blue",
    "btn_prereq_goto_blue",
    "btn_prereq_goto_blue_720p",
    "btn_prereq_goto_blue_left",
    "btn_building_radial_upgrade",
    "btn_modal_upgrade_blue",
    "modal_speedup_header",
    "arena_screen_header",
    "arena_screen_header_16x9",
    "arena_screen_header_720p",
    "modal_arena_list_header",
    "modal_arena_list_title_header",
    "btn_world_march_deploy_blue",
    "btn_world_beast_attack_orange",
    "world_beast_card_cta",
    "world_search_drawer_search",
    "btn_furniture_upgrade_blue",
    "btn_furniture_build_blue",
    "btn_furniture_build_blue_720p",
    "btn_furniture_action_blue",
    "btn_furniture_next_blue",
    "btn_instant_finish_diamond_bottom",
    "icon_upgrade_cancel_red",
    "btn_recruit_free_green",
    "hero_levelup_red_dot",
}

local BARRACKS_SUBSCREEN_ANCHORS = {
    "barracks_screen_marker",
    "btn_troop_train_blue",
    "btn_building_radial_train",
}

local EXPLORE_SUBSCREEN_ANCHORS = {
    "explore_hub_header",
    "explore_hub_header_720p",
    "explore_idle_chest_720p",
    "explore_idle_chest_full",
    "explore_idle_chest_pill_green",
    "btn_explore_battle",
    "btn_explore_battle_universal",
    "btn_explore_battle_boss_universal",
    "btn_explore_quick_deploy",
    "btn_explore_fight_start",
    "btn_explore_next_stage",
    "btn_explore_return_city",
    "explore_battle_defeat_banner",
    "explore_battle_defeat_return_city",
    "explore_skill_tutorial_tip",
    "explore_combat_pause_btn",
    "explore_combat_auto_btn",
}

local HERO_SUBSCREEN_ANCHORS = {
    "hero_list_header",
    "hero_list_sort_dropdown",
    "btn_hero_recruit_entry",
    "btn_hero_recruit_entry_right",
    "hero_card_recruitable_green",
    "hero_recruit_screen_marker",
    "hero_recruit_screen_marker_v2",
    "hero_recruit_preview_icon",
    "btn_recruit_free_green",
    "btn_recruit_gold_key_x1",
    "hero_detail_tab_attr",
    "hero_detail_tab_attr_3tab",
    "modal_hero_story_close_x",
    "hero_starup_btn_red_dot",
    "hero_detail_tab_skill_active_red",
    "hero_detail_tab_skill_active_red_3tab",
}

local RADIAL_ANCHORS = {
    btn_building_radial_upgrade = true,
    btn_building_radial_speedup = true,
    btn_building_radial_train = true,
}

local WORLD_MAP_ONLY_ANCHORS = {
    btn_world_march_deploy_blue = true,
    btn_world_beast_attack_orange = true,
    world_beast_card_cta = true,
    world_search_drawer_search = true,
}

local function anyExists(r, anchors, names, skipRadial, skipWorldMap, skipSkillTip)
    for i = 1, #names do
        local name = names[i]
        if (not skipRadial or not RADIAL_ANCHORS[name])
            and (not skipWorldMap or not WORLD_MAP_ONLY_ANCHORS[name])
            and (not skipSkillTip or name ~= "explore_skill_tutorial_tip")
            and anchors[name] and r.exists(name, { quiet = true }) then
            return true
        end
    end
    return false
end

function M.register(rt, tracker, anchors, opts)
    opts = opts or {}
    local cooldownRounds = tonumber(opts.cooldownRounds) or 90
    local guideCooldownRounds = tonumber(opts.guideCooldownRounds) or 12
    local guideBudgetRounds = tonumber(opts.guideBudgetRounds) or 18
    local maxCycles = tonumber(opts.maxCycles) or 0
    local stopWhenIdle = (opts.stopWhenIdle == true) or (opts.allowExit == true)

    local soloMod = (type(rt.getSoloModule) == "function" and rt.getSoloModule()) or nil
    if soloMod == "" then soloMod = nil end
    -- Wave 56.43 (ISS-d447b25b / S6_formation): Activate PR #48 3-Phase Homing Solo Driver ONLY when soloModule == "formation"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "formation" or soloMod == "shared_formation" then
        return sharedFormation.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.44 (ISS-8da85b0b / S9_event_claim): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "event_claim"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "event_claim" or soloMod == "shared_event_claim" then
        return sharedEventClaim.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.45 (ISS-c0330fb1 / S10_shop): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "shop"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "shop" or soloMod == "shared_shop" then
        return sharedShop.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.46 (ISS-c957a416 / S8_accel): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "accel"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "accel" or soloMod == "shared_accel" then
        return sharedAccel.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.47 (ISS-cd8f0967 / S5_queue): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "queue"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "queue" or soloMod == "shared_queue" then
        return sharedQueue.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.48 (ISS-a9ff65cc / S7_march): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "march"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "march" or soloMod == "shared_march" then
        return sharedMarch.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.49 (ISS-6ab1341b / N_store): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "store"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "store" or soloMod == "nomadic_merchant" or soloMod == "mysterious_store" then
        return modStore.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.50 (ISS-3cedd887 / M_alliance): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "alliance"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "alliance" or soloMod == "mod_alliance" then
        return modAlliance.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.51 (ISS-8a2498cc / M_gather): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "gather"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "gather" or soloMod == "world_gather" or soloMod == "mod_gather" then
        return modGather.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.52 (ISS-1ab453ba / M_hero): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "hero_equip"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "hero_equip" or soloMod == "mod_hero_equip" then
        return modHeroEquip.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.53 (ISS-4baea864 / N_ranked_events): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "ranked_events"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "ranked_events" or soloMod == "mod_ranked_events" then
        return modRankedEvents.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.54 (ISS-6639e52a / N_auto_rally): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "auto_rally"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "auto_rally" or soloMod == "mod_auto_rally" then
        return modAutoRally.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.55 (ISS-d7e35e8d / N_bank_embassy): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "bank_embassy"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "bank_embassy" or soloMod == "mod_bank_embassy" then
        return modBankEmbassy.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.56 (ISS-6f2cc729 / N_player): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "player"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "player" or soloMod == "mod_player" then
        return modPlayer.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.58 (ISS-40ad78c1 / N_trap_joy): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "trap_joy"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "trap_joy" or soloMod == "mod_trap_joy" then
        return modTrapJoy.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.59 (ISS-fd177f37 / N_merc_duel): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "merc_duel"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "merc_duel" or soloMod == "mod_merc_duel" then
        return modMercDuel.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.60 (ISS-ae4942b2 / N_accel_ops): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "accel_ops"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "accel_ops" or soloMod == "mod_accel_ops" then
        return modAccelOps.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.61 (ISS-d710ef55 / N_favorites): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "favorites"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "favorites" or soloMod == "world_favorites" or soloMod == "mod_favorites" then
        return modFavorites.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.62 (ISS-20d3cdcd / N_macro_plan): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "macro_plan"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "macro_plan" or soloMod == "mod_macro_plan" then
        return modMacroPlan.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.63 (ISS-34fee430 / N_trials): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "trials"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "trials" or soloMod == "endlesstrial" or soloMod == "mod_trials" then
        return modTrials.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.71 (ISS-fa713592 / hsqsl#48): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "intel"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "intel" or soloMod == "mod_intel" then
        return modIntel.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.73 (Ops Wave 38 / ISS-db1e1385): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "research"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "research" or soloMod == "mod_research" then
        return modResearch.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.72 (Wave 50 Benchmark Use Case 2): Solo routing for `quick_troops` / `quick_troops_and_barracks` parameterized tier tests
    if soloMod == "quick_troops" or soloMod == "quick_troops_and_barracks" then
        return modCityOps.registerQuickTroopsFlow(rt, tracker, anchors, {
            prefix = "quick_troops_solo",
            maxBarracks = 1,
        })
    end
    -- Wave 56.74 (Ops Wave 39 / ISS-c58e484d + Wave 51 Policy): Solo routing for `hero` and `exploration` regression suites
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "hero" or soloMod == "mod_hero" or soloMod == "hero_hall_and_recruit" then
        return modHero.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    if soloMod == "exploration" or soloMod == "explore" or soloMod == "mod_exploration" then
        return modExplore.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.75 (Ops Wave 40 / ISS-8e0197bd + ISS-0733aebd): Solo routing for `chief_orders` & `guide` regression suites
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "chief_orders" or soloMod == "mod_chief_orders" then
        return modCityOps.registerChiefOrderSoloFlow(rt, tracker, anchors, opts)
    end
    if soloMod == "guide" or soloMod == "guide_progression" or soloMod == "mod_guide" then
        return modGuide.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.78 (Ops Wave 43 / N_rank + N_truck): Activate PR #48 3-Phase Homing Solo Drivers ONLY for soloModule == "rank" / "truck"
    -- (ZERO effect on normal 24/7 autoloop when soloModule == nil!).
    if soloMod == "rank" or soloMod == "rank_like" or soloMod == "leaderboard" or soloMod == "mod_rank" then
        return modRank.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    if soloMod == "truck" or soloMod == "truckescort" or soloMod == "truck_escort" or soloMod == "mod_truck" then
        return modTruck.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    -- Wave 56.87 (Ops Wave 52 / N_mobilization): Activate PR #48 3-Phase Homing Solo Driver ONLY for soloModule == "mobilization"
    if soloMod == "mobilization" or soloMod == "alliancemobilization" or soloMod == "mod_mobilization" then
        return modMobilization.registerSoloTestFlow(rt, tracker, anchors, opts)
    end
    local isAutoloopWave40Solo = type(soloMod) == "string" and string.sub(soloMod, 1, 13) == "autoloop_wave"
    local function allowModule(name, optVal)
        if soloMod and not isAutoloopWave40Solo then
            return soloMod == name
        end
        return optVal ~= false
    end
    local furnaceOpt = opts.allowFurnaceClimb
    if furnaceOpt == nil then
        furnaceOpt = opts.allowFurnace
    end
    local allowGuide = allowModule("guide", opts.allowGuide)
    local allowFurnaceClimb = allowModule("furnace", furnaceOpt)
    local allowChiefOrders = allowModule("chief_orders", opts.allowChiefOrders)
    local allowResearch = allowModule("research", opts.allowResearch)
    local allowTroops = allowModule("troops", opts.allowTroops)
    local allowHospital = allowModule("hospital", opts.allowHospital)
    local allowArena = allowModule("arena", opts.allowArena)
    local allowStore = allowModule("store", opts.allowStore)
    local allowExplore = allowModule("explore", opts.allowExplore)
    local allowHero = allowModule("hero", opts.allowHero)
    local allowHeroEquip = allowModule("hero_equip", opts.allowHeroEquip)
    local allowRankedEvents = allowModule("ranked_events", opts.allowRankedEvents)
    local allowAutoRally = allowModule("auto_rally", opts.allowAutoRally)
    local allowBankEmbassy = allowModule("bank_embassy", opts.allowBankEmbassy)
    local allowPlayer = allowModule("player", opts.allowPlayer)
    local allowTrapJoy = allowModule("trap_joy", opts.allowTrapJoy)
    local allowMercDuel = allowModule("merc_duel", opts.allowMercDuel)
    local allowAccelOps = allowModule("accel_ops", opts.allowAccelOps)
    local allowFavorites = allowModule("favorites", opts.allowFavorites)
    local allowMacroPlan = allowModule("macro_plan", opts.allowMacroPlan)
    local allowTrials = allowModule("trials", opts.allowTrials)
    local allowRank = allowModule("rank", isAutoloopWave40Solo and (opts.allowRank == true) or opts.allowRank)
    local allowTruck = allowModule("truck", isAutoloopWave40Solo and (opts.allowTruck == true) or opts.allowTruck)
    local mobOpt = opts.allowMobilization
    if isAutoloopWave40Solo then
        mobOpt = (opts.allowMobilization == true)
    end
    local allowMobilization = allowModule("mobilization", mobOpt)
    local allowDaily = allowModule("daily", opts.allowDaily)
    local isLegacyWaveSolo = (soloMod == "autoloop_wave40" or soloMod == "autoloop_wave41" or soloMod == "autoloop_wave42")
    local qqDailyOpt = (opts.allowQqDaily ~= false) and (allowDaily or allowArena or allowBankEmbassy)
    if isLegacyWaveSolo then
        qqDailyOpt = (opts.allowQqDaily == true)
    end
    local allowQqDaily = allowModule("qq_daily", qqDailyOpt)
    -- Wave 56.33 (ISS-9cd3ebf2): Product policy disables proactive Bag opening / resource-crate consumption by default;
    -- rely on the game's on-demand `获取更多` (`modal_get_more`) refill & World Map gathering instead!
    local allowBag = (soloMod == "bag") or ((not soloMod) and opts.allowBag == true)
    local allowSurvivors = allowModule("survivors", opts.allowSurvivors)
    local allowIntel = allowModule("intel", opts.allowIntel)
    local allowGather = allowModule("gather", opts.allowGather)
    local furnaceClimbSteps = tonumber(opts.furnaceClimbSteps) or 65

    local summary = {
        mailClaimed = false,
        exploreChestClaimed = false,
        survivorsAssigned = 0,
        exploreBattlesWon = 0,
        exploreDefeats = 0,
        heroFreeRecruited = 0,
        heroLevelUps = 0,
        heroStarUps = 0,
        heroSkillUps = 0,
        checkinClaimed = false,
        vipClaimed = false,
        allianceStatus = "skipped",
        allianceChestsClaimed = 0,
        allianceShopBought = 0,
        allianceTechDonated = 0,
        eventsClaimed = 0,
        harvestFeastClaimed = 0,
        redPacketsClaimed = 0,
        intelClaimed = 0,
        intelDispatched = 0,
        gatherDispatched = 0,
        chiefOrdersEnacted = 0,
        missionsClaimed = 0,
        cityUpgradesStarted = 0,
        researchStarted = 0,
        speedupsUsed = 0,
        worldMarchesSent = 0,
        worldBeastHunts = 0,
        troopsTrained = 0,
        hospitalHealsStarted = 0,
        arenaBattles = 0,
        arenaRewardsClaimed = 0,
        storeTrades = 0,
        storeFreeRefreshes = 0,
        allianceWarehouseClaims = 0,
        allianceApplies = 0,
        heroDrillAssigned = 0,
        heroGearEquipped = 0,
        heroGearUpgrades = 0,
        rankedEventClaims = 0,
        autoRallyActivations = 0,
        bankEmbassyActions = 0,
        playerUpgrades = 0,
        trapJoyActions = 0,
        mercDuelActions = 0,
        accelOpsBoosts = 0,
        favoritesJumps = 0,
        macroPlanDispatches = 0,
        trialRunsCompleted = 0,
        rankLikes = 0,
        trucksDispatched = 0,
        truckRewardsClaimed = 0,
        mobilizationRewards = 0,
        mobilizationTasks = 0,
        bagItemsUsed = 0,
        skippedFeatures = {},
        dispatched = {
            chief_orders = 0,
            furnace = 0,
            research = 0,
            troops = 0,
            hospital = 0,
            arena = 0,
            store = 0,
            hero_equip = 0,
            ranked_events = 0,
            auto_rally = 0,
            bank_embassy = 0,
            player = 0,
            trap_joy = 0,
            merc_duel = 0,
            accel_ops = 0,
            favorites = 0,
            macro_plan = 0,
            trials = 0,
            rank = 0,
            truck = 0,
            mobilization = 0,
            guide = 0,
            barracks = 0,
            bag = 0,
            vip = 0,
            mail = 0,
            missions = 0,
            checkin = 0,
            hero = 0,
            explore = 0,
            alliance = 0,
            events = 0,
            harvest_feast = 0,
            red_packet = 0,
            intel = 0,
            gather = 0,
        },
        cycles = 0,
    }

    local hubState = "autoloop_hub"
    local cooldowns = {}
    local subscreenMisses = 0
    local subscreenEscapeCycles = 0
    local unknownScreenSettleTicks = 0
    local unknownFinalBackSent = false
    local lastSeenInterruptRound = 0
    local standbyTicks = 0
    local lastStandbyWakeKey = nil
    -- Wave 56.70 (Ops Wave 35 / ISS-3a7bacfe): Per-slice standby-wake dedup & Quick-Queue cap (`<= 2` QQ wakes
    -- = max 4 QQ open/close actions, strictly below mumuMonitor's 9-action `REPEATING_ACTION_LOOP` threshold!).
    local standbyWokenInSlice = {}
    local qqStandbyWakesInSlice = 0
    local QQ_STANDBY_MODULES = { furnace = true, research = true, troops = true }
    local MAX_QQ_STANDBY_WAKES_PER_SLICE = 2
    local cycleCount = 0
    local sliceStartTs = os.time()
    local maxSliceExploreStageSec = tonumber(opts.maxSliceExploreStageSec) or 42
    local maxExploreNextStageSliceSec = tonumber(opts.maxExploreNextStageSliceSec) or 40
    local exploreLateDeferredTraced = false
    local maxSlicePeriodicSec = tonumber(opts.maxSlicePeriodicSec) or 62
    local periodicLateDeferredTraced = false
    local getSliceElapsedSec = type(opts.getSliceElapsedSec) == "function"
        and opts.getSliceElapsedSec
        or function()
            local sim = tonumber(opts.simulatedSliceElapsedSec)
            if sim ~= nil then
                return math.max(0, sim)
            end
            return math.max(0, os.time() - sliceStartTs)
        end
    local sliceExploreBudgetEnabled = (opts.disableSliceExploreBudget ~= true)
        and (not soloMod or isAutoloopWave40Solo)
        and (maxSliceExploreStageSec > 0)
    local slicePeriodicBudgetEnabled = (opts.disableSlicePeriodicBudget ~= true)
        and (not soloMod or isAutoloopWave40Solo)
        and (maxSlicePeriodicSec > 0)
    -- Wave 56.96 (Ops Wave 61) + Wave 56.104 (Ops Wave 69) + Wave 56.106 (Ops Wave 71) + Wave 56.107 (Ops Wave 72)
    -- + Wave 56.108 (Ops Wave 73): Universal pace-aware hub dispatch gate & mid-flow slice-budget yield helpers
    -- stored strictly inside existing `w61` table (0 new top-level locals for strict Lua 5.2 200-local hygiene!).
    local w61 = {
        sliceWindowSec = tonumber(opts.sliceWindowSec) or 90,
        enablePaceBudget = (opts.enablePaceBudget == true),
        maxSliceIntelSec = tonumber(opts.maxSliceIntelSec) or 56,
        minSliceIntelRemainRounds = tonumber(opts.minSliceIntelRemainRounds) or 15,
        maxSliceResearchSec = tonumber(opts.maxSliceResearchSec) or 36,
        minSliceResearchRemainRounds = tonumber(opts.minSliceResearchRemainRounds) or 18,
        maxSliceGatherSec = tonumber(opts.maxSliceGatherSec) or 56,
        minSliceGatherRemainRounds = tonumber(opts.minSliceGatherRemainRounds) or 15,
        maxSliceQqDailySec = tonumber(opts.maxSliceQqDailySec) or 68,
        maxSliceEventsSec = tonumber(opts.maxSliceEventsSec) or 50,
        maxSliceVipSec = tonumber(opts.maxSliceVipSec) or 68,
        maxSliceHeroSec = tonumber(opts.maxSliceHeroSec) or 44,
        maxSliceCityQueueSec = tonumber(opts.maxSliceCityQueueSec) or 64,
        maxSliceQuickModalSec = tonumber(opts.maxSliceQuickModalSec) or 68,
        maxSliceFastHudSec = tonumber(opts.maxSliceFastHudSec) or 74,
        maxSliceStandbyWakeSec = tonumber(opts.maxSliceStandbyWakeSec) or 68,
        sliceMaxRounds = tonumber(opts.maxRounds) or 0,
        intelLateDeferredTraced = false,
        researchLateDeferredTraced = false,
        gatherLateDeferredTraced = false,
        qqDailyLateDeferredTraced = false,
        eventsLateDeferredTraced = false,
        vipLateDeferredTraced = false,
        heroLateDeferredTraced = false,
        standbyWakeLateSuppressedTraced = false,
        hubLateDeferredTraced = {},
        accelOpsCurrencySkippedTraced = false,
        restoredDefeatGuideSynced = false,
        sliceIntelBudgetEnabled = (opts.disableSliceIntelBudget ~= true)
            and (not soloMod or isAutoloopWave40Solo)
            and ((tonumber(opts.maxSliceIntelSec) or 56) > 0),
        sliceResearchBudgetEnabled = (opts.disableSliceResearchBudget ~= true)
            and (not soloMod or isAutoloopWave40Solo)
            and ((tonumber(opts.maxSliceResearchSec) or 36) > 0),
        sliceGatherBudgetEnabled = (opts.disableSliceGatherBudget ~= true)
            and (not soloMod or isAutoloopWave40Solo)
            and ((tonumber(opts.maxSliceGatherSec) or 56) > 0),
        sliceEventsBudgetEnabled = (opts.disableSliceEventsBudget ~= true)
            and (not soloMod or isAutoloopWave40Solo)
            and ((tonumber(opts.maxSliceEventsSec) or 50) > 0),
        sliceVipBudgetEnabled = (opts.disableSliceVipBudget ~= true)
            and (not soloMod or isAutoloopWave40Solo)
            and ((tonumber(opts.maxSliceVipSec) or 68) > 0),
        sliceHeroBudgetEnabled = (opts.disableSliceHeroBudget ~= true)
            and (not soloMod or isAutoloopWave40Solo)
            and ((tonumber(opts.maxSliceHeroSec) or 44) > 0),
        sliceCityQueueBudgetEnabled = (opts.disableSliceHubBudget ~= true)
            and (opts.disableSliceCityQueueBudget ~= true)
            and (not soloMod or isAutoloopWave40Solo)
            and ((tonumber(opts.maxSliceCityQueueSec) or 64) > 0),
        sliceQuickModalBudgetEnabled = (opts.disableSliceHubBudget ~= true)
            and (opts.disableSliceQuickModalBudget ~= true)
            and (not soloMod or isAutoloopWave40Solo)
            and ((tonumber(opts.maxSliceQuickModalSec) or 68) > 0),
        sliceFastHudBudgetEnabled = (opts.disableSliceHubBudget ~= true)
            and (opts.disableSliceFastHudBudget ~= true)
            and (not soloMod or isAutoloopWave40Solo)
            and ((tonumber(opts.maxSliceFastHudSec) or 74) > 0),
        sliceStandbyWakeBudgetEnabled = (opts.disableSliceStandbyWakeBudget ~= true)
            and (not soloMod or isAutoloopWave40Solo)
            and ((tonumber(opts.maxSliceStandbyWakeSec) or 68) > 0),
    }
    w61.evalPaceBudget = function(maxSec, minRemainRounds, minNeedRounds, strictGt)
        local curRd = tracker.totalRounds or 0
        local elapsed = getSliceElapsedSec()
        local windowSec = w61.sliceWindowSec or 90
        local remSec = math.max(0, windowSec - elapsed)
        local remRounds = (w61.sliceMaxRounds >= 35) and math.max(0, w61.sliceMaxRounds - curRd) or 999
        local paceActive = (curRd >= 4) and (elapsed >= 12)
            and ((opts.simulatedSliceElapsedSec == nil) or (w61.enablePaceBudget == true))
        local estSecPerRound = paceActive and math.min(8.0, math.max(1.5, elapsed / curRd)) or 0
        local estRounded = paceActive and (math.floor(estSecPerRound * 100 + 0.5) / 100) or 0
        local needRounds = tonumber(minNeedRounds) or 0
        local minRem = tonumber(minRemainRounds) or 0
        local timeHit = strictGt and (elapsed > maxSec) or (elapsed >= maxSec)
        local isLate = timeHit
            or (w61.sliceMaxRounds >= 35 and minRem > 0 and remRounds < minRem)
            or (paceActive and needRounds > 0 and remSec < (needRounds * estSecPerRound))
        return isLate, elapsed, curRd, remSec, remRounds, estRounded, paceActive
    end
    w61.shouldYieldMidFlow = function(_r, hardSec, exitRounds)
        local curRd = tracker.totalRounds or 0
        local elapsed = getSliceElapsedSec()
        if elapsed >= hardSec then
            return true
        end
        local windowSec = w61.sliceWindowSec or 90
        local remSec = math.max(0, windowSec - elapsed)
        local paceActive = (curRd >= 4) and (elapsed >= 12)
            and ((opts.simulatedSliceElapsedSec == nil) or (w61.enablePaceBudget == true))
        if paceActive then
            local estSecPerRound = math.min(8.0, math.max(1.5, elapsed / curRd))
            if remSec <= (exitRounds * estSecPerRound) then
                return true
            end
        end
        if w61.sliceMaxRounds >= 35 and (w61.sliceMaxRounds - curRd) <= math.ceil(exitRounds) then
            return true
        end
        return false
    end
    local function checkIntelLateSlice(r, lane)
        if not w61.sliceIntelBudgetEnabled then
            return false
        end
        local isLate, elapsed, curRd, remSec, remRounds, estSec = w61.evalPaceBudget(
            w61.maxSliceIntelSec, w61.minSliceIntelRemainRounds, 9)
        if isLate and lane and not w61.intelLateDeferredTraced then
            w61.intelLateDeferredTraced = true
            r.trace("intel_late_slice_deferred", {
                module = "intel",
                group = "intel",
                lane = lane,
                source = lane,
                elapsedSec = elapsed,
                limitSec = w61.maxSliceIntelSec,
                remSec = remSec,
                estSecPerRound = estSec,
                minNeedRounds = 9,
                round = curRd,
                remainRounds = remRounds,
            })
        end
        return isLate
    end
    w61.checkResearchLateSlice = function(r, lane)
        if not w61.sliceResearchBudgetEnabled then
            return false
        end
        local isLate, elapsed, curRd, remSec, remRounds, estSec = w61.evalPaceBudget(
            w61.maxSliceResearchSec, w61.minSliceResearchRemainRounds, 12)
        if isLate and lane and not w61.researchLateDeferredTraced then
            w61.researchLateDeferredTraced = true
            r.trace("research_late_slice_deferred", {
                module = "research",
                group = "research",
                lane = lane,
                source = lane,
                elapsedSec = elapsed,
                limitSec = w61.maxSliceResearchSec,
                remSec = remSec,
                estSecPerRound = estSec,
                minNeedRounds = 12,
                round = curRd,
                remainRounds = remRounds,
            })
        end
        return isLate
    end
    w61.checkGatherLateSlice = function(r, lane)
        if not w61.sliceGatherBudgetEnabled then
            return false
        end
        local isLate, elapsed, curRd, remSec, remRounds, estSec = w61.evalPaceBudget(
            w61.maxSliceGatherSec, w61.minSliceGatherRemainRounds, 8)
        if isLate and lane and not w61.gatherLateDeferredTraced then
            w61.gatherLateDeferredTraced = true
            r.trace("gather_late_slice_deferred", {
                module = "gather",
                group = "gather",
                lane = lane,
                source = lane,
                elapsedSec = elapsed,
                limitSec = w61.maxSliceGatherSec,
                remSec = remSec,
                estSecPerRound = estSec,
                minNeedRounds = 8,
                round = curRd,
                remainRounds = remRounds,
            })
        end
        return isLate
    end
    w61.checkExploreLateSlice = function(r, source)
        if not sliceExploreBudgetEnabled then
            return false
        end
        local isLate, elapsed, curRd, remSec, remRounds, estSec = w61.evalPaceBudget(
            maxSliceExploreStageSec, 12, 12, true)
        if isLate and source and not exploreLateDeferredTraced then
            exploreLateDeferredTraced = true
            r.trace("explore_late_slice_deferred", {
                module = "explore",
                group = "explore",
                lane = source,
                source = source,
                elapsedSec = elapsed,
                limitSec = maxSliceExploreStageSec,
                remSec = remSec,
                estSecPerRound = estSec,
                minNeedRounds = 12,
                round = curRd,
                remainRounds = remRounds,
            })
        end
        return isLate
    end
    w61.checkQqDailyLateSlice = function(r, source)
        if not slicePeriodicBudgetEnabled or (opts.disableSliceQqDailyBudget == true) or (w61.maxSliceQqDailySec or 0) <= 0 then
            return false
        end
        local isLate, elapsed, curRd, remSec, remRounds, estSec = w61.evalPaceBudget(
            w61.maxSliceQqDailySec, 6, 6)
        if isLate and source and not w61.qqDailyLateDeferredTraced then
            w61.qqDailyLateDeferredTraced = true
            r.trace("qq_daily_late_slice_deferred", {
                module = "qq_daily_sweep",
                group = "quick_modal",
                lane = source,
                source = source,
                elapsedSec = elapsed,
                limitSec = w61.maxSliceQqDailySec,
                remSec = remSec,
                estSecPerRound = estSec,
                minNeedRounds = 6,
                round = curRd,
                remainRounds = remRounds,
            })
        end
        return isLate
    end
    w61.checkEventsLateSlice = function(r, source)
        if not w61.sliceEventsBudgetEnabled then
            return false
        end
        local isLate, elapsed, curRd, remSec, remRounds, estSec = w61.evalPaceBudget(
            w61.maxSliceEventsSec, 10, 10)
        if isLate and source and not w61.eventsLateDeferredTraced then
            w61.eventsLateDeferredTraced = true
            r.trace("events_late_slice_deferred", {
                module = "events",
                group = "events",
                lane = source,
                source = source,
                elapsedSec = elapsed,
                limitSec = w61.maxSliceEventsSec,
                remSec = remSec,
                estSecPerRound = estSec,
                minNeedRounds = 10,
                round = curRd,
                remainRounds = remRounds,
            })
        end
        return isLate
    end
    w61.checkVipLateSlice = function(r, source)
        if not w61.sliceVipBudgetEnabled then
            return false
        end
        local isLate, elapsed, curRd, remSec, remRounds, estSec = w61.evalPaceBudget(
            w61.maxSliceVipSec, 6, 6)
        if isLate and source and not w61.vipLateDeferredTraced then
            w61.vipLateDeferredTraced = true
            r.trace("vip_late_slice_deferred", {
                module = "vip",
                group = "quick_modal",
                lane = source,
                source = source,
                elapsedSec = elapsed,
                limitSec = w61.maxSliceVipSec,
                remSec = remSec,
                estSecPerRound = estSec,
                minNeedRounds = 6,
                round = curRd,
                remainRounds = remRounds,
            })
        end
        return isLate
    end
    w61.checkHeroLateSlice = function(r, source)
        if not w61.sliceHeroBudgetEnabled then
            return false
        end
        local isLate, elapsed, curRd, remSec, remRounds, estSec = w61.evalPaceBudget(
            w61.maxSliceHeroSec, 12, 12)
        if isLate and source and not w61.heroLateDeferredTraced then
            w61.heroLateDeferredTraced = true
            r.trace("hero_late_slice_deferred", {
                module = "hero",
                group = "hero",
                lane = source,
                source = source,
                elapsedSec = elapsed,
                limitSec = w61.maxSliceHeroSec,
                remSec = remSec,
                estSecPerRound = estSec,
                minNeedRounds = 12,
                round = curRd,
                remainRounds = remRounds,
            })
        end
        return isLate
    end
    w61.checkPeriodicLateSlice = function(r, modName, lane)
        if not slicePeriodicBudgetEnabled then
            return false
        end
        local isLate, elapsed, curRd, remSec, remRounds, estSec = w61.evalPaceBudget(
            maxSlicePeriodicSec, 7, 7)
        if isLate and r and not periodicLateDeferredTraced then
            periodicLateDeferredTraced = true
            r.trace("periodic_late_slice_deferred", {
                module = modName or "periodic",
                group = "periodic",
                lane = lane or "periodic",
                elapsedSec = elapsed,
                limitSec = maxSlicePeriodicSec,
                remSec = remSec,
                estSecPerRound = estSec,
                minNeedRounds = 7,
                round = curRd,
                remainRounds = remRounds,
            })
        end
        return isLate
    end
    w61.checkHubLateSlice = function(r, modName, group, lane)
        if group == "periodic" then
            return w61.checkPeriodicLateSlice(r, modName, lane)
        end
        local enabled, maxSec, needRounds = false, 0, 0
        if group == "city_queue" then
            enabled = w61.sliceCityQueueBudgetEnabled
            maxSec = w61.maxSliceCityQueueSec
            needRounds = 7
        elseif group == "quick_modal" then
            enabled = w61.sliceQuickModalBudgetEnabled
            maxSec = w61.maxSliceQuickModalSec
            needRounds = 6
        elseif group == "fast_hud" then
            enabled = w61.sliceFastHudBudgetEnabled
            maxSec = w61.maxSliceFastHudSec
            needRounds = 4
        end
        if not enabled then
            return false
        end
        local isLate, elapsed, curRd, remSec, remRounds, estSec = w61.evalPaceBudget(
            maxSec, needRounds, needRounds)
        if isLate and r and not w61.hubLateDeferredTraced[group] then
            w61.hubLateDeferredTraced[group] = true
            r.trace("hub_late_slice_deferred", {
                module = modName or group,
                group = group,
                lane = lane or "hub",
                elapsedSec = elapsed,
                limitSec = maxSec,
                remSec = remSec,
                estSecPerRound = estSec,
                minNeedRounds = needRounds,
                round = curRd,
                remainRounds = remRounds,
            })
        end
        return isLate
    end
    w61.checkCandidateTierLateSlice = function(r, modKey, lane)
        if modKey == "furnace" or modKey == "troops" or modKey == "alliance" or modKey == "guide" then
            return w61.checkHubLateSlice(r, modKey, "city_queue", lane)
        elseif modKey == "missions" or modKey == "checkin" or modKey == "bag"
            or modKey == "chief_orders" or modKey == "harvest_feast" or modKey == "hospital" then
            return w61.checkHubLateSlice(r, modKey, "quick_modal", lane)
        elseif modKey == "survivors" or modKey == "mail" or modKey == "red_packet" then
            return w61.checkHubLateSlice(r, modKey, "fast_hud", lane)
        elseif modKey == "research" then
            return w61.checkResearchLateSlice(r, lane)
        elseif modKey == "intel" then
            return checkIntelLateSlice(r, lane)
        elseif modKey == "gather" then
            return w61.checkGatherLateSlice(r, lane)
        elseif modKey == "hero" then
            return w61.checkHeroLateSlice(r, lane)
        elseif modKey == "events" then
            return w61.checkEventsLateSlice(r, lane)
        elseif modKey == "vip" then
            return w61.checkVipLateSlice(r, lane)
        elseif modKey == "explore" then
            return w61.checkExploreLateSlice(r, lane)
        end
        return false
    end
    w61.checkStandbyWakeLateSlice = function(r, modKey, prevRemSec)
        if not w61.sliceStandbyWakeBudgetEnabled then
            return false
        end
        local isLate, elapsed, curRd, remSec, remRounds, estSec = w61.evalPaceBudget(
            w61.maxSliceStandbyWakeSec, 6, 6)
        if isLate and r and not w61.standbyWakeLateSuppressedTraced then
            w61.standbyWakeLateSuppressedTraced = true
            r.trace("standby_wake_late_slice_suppressed", {
                module = modKey or "unknown",
                group = "standby_wake",
                lane = "standby_wake",
                prevRemSec = tonumber(prevRemSec) or 0,
                elapsedSec = elapsed,
                limitSec = w61.maxSliceStandbyWakeSec,
                remSec = remSec,
                estSecPerRound = estSec,
                minNeedRounds = 6,
                round = curRd,
                remainRounds = remRounds,
                standbyTicks = standbyTicks,
            })
        end
        return isLate
    end
    local function hasVisibleClaimableQuestReward(r)
        return (anchors.quest_tracker_banner and r.exists("quest_tracker_banner", { quiet = true }))
            or (anchors.banner_chapter_reward and r.exists("banner_chapter_reward", { quiet = true }))
            or false
    end
    local sliceStartHits = tonumber(_G.GM_HIT_COUNT) or 0
    tracker.sliceStartHits = sliceStartHits
    tracker.reconnectTapsInSlice = 0
    tracker.intelRanThisSlice = false
    tracker.lastIntelConfirmBlockedSec = 0
    tracker.onSliceYield = function(r)
        summary.cycles = cycleCount
        r.trace("autoloop_summary", summary)
    end

    local persistCooldowns = opts.persistCooldowns ~= false
    local PERSIST_TTL_SEC = {
        furnace = 210,
        bag_refill = 210,
        bag = 180,
        chief_orders = 3600,
        research = 210,
        troops = 180,
        hospital = 300,
        store = 14400,
        hero_equip = 14400,
        ranked_events = 10800,
        auto_rally = 27000,
        bank_embassy = 14400,
        player = 21600,
        trap_joy = 10800,
        merc_duel = 10800,
        accel_ops = 1800,
        favorites = 14400,
        macro_plan = 2700,
        trials = 14400,
        missions = 180,
        red_packet = 120,
        mail = 180,
        vip = 240,
        checkin = 240,
        harvest_feast = 240,
        alliance = 180,
        hero = 180,
        hero_recruit = 180,
        events = 1800,
        intel = 1500,
        gather = 180,
        explore = 900,
        arena = 3600,
        rank = 43200,
        truck = 3600,
        mobilization = 10800,
    }
    -- Wave 56.74 + Wave 56.75 + Wave 56.77 (Ops Wave 40/42): Dynamically resolve `enabled`, `cooldownSec`, and persisted
    -- `cond_cd:<polKey>` gates from `_G.GM_MODULE_POLICY` via `rt.getModulePolicy(...)` / `rt.persist`,
    -- with clean fallbacks to `PERSIST_TTL_SEC` when absent.
    local POLICY_MODULE_KEY_MAP = {
        gather = "world_gather",
        explore = "exploration",
        hero = "hero_hall_and_recruit",
        hero_recruit = "hero_hall_and_recruit",
        troops = "quick_troops_and_barracks",
        alliance = "alliance_pipeline",
        chief_orders = "chief_orders",
        guide = "guide_progression",
        events = "regular_events",
        missions = "daily_missions",
        research = "academy_research",
        mobilization = "mobilization",
        accel_ops = "accel_ops",
    }
    local function isPolicyModuleEnabled(r, key)
        local polKey = POLICY_MODULE_KEY_MAP[key] or key
        if r and type(r.getModulePolicy) == "function" then
            local mp = r.getModulePolicy(polKey)
            if type(mp) == "table" and mp.enabled == false then
                return false
            end
        end
        return true
    end
    local function resolvePolicyCooldownSec(r, key, defaultSec)
        local polKey = POLICY_MODULE_KEY_MAP[key] or key
        if r and type(r.getModulePolicy) == "function" then
            local mp = r.getModulePolicy(polKey)
            if type(mp) == "table" and tonumber(mp.cooldownSec) and tonumber(mp.cooldownSec) > 0 then
                return math.floor(tonumber(mp.cooldownSec))
            end
        end
        return defaultSec
    end
    local function isPolicyCooldownActive(r, key)
        local polKey = POLICY_MODULE_KEY_MAP[key] or key
        local cdUntil = tonumber(nav.persistGet(r or rt, "cond_cd:" .. tostring(polKey or "")))
        if type(cdUntil) == "number" then
            if os.time() < cdUntil then
                return true, math.max(1, math.floor(cdUntil - os.time()))
            end
            nav.persistDelete(r or rt, "cond_cd:" .. tostring(polKey or ""))
        end
        return false, 0
    end
    local function clearPolicyCooldown(r, key)
        local polKey = POLICY_MODULE_KEY_MAP[key] or key
        nav.persistDelete(r or rt, "cond_cd:" .. tostring(polKey or ""))
    end
    local function isEventHubBackoffLocked(r)
        local untilTs = tonumber(nav.persistGet(r or rt, "event_hub_paid_or_empty_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then
                return true, math.max(1, math.floor(untilTs - os.time()))
            end
            nav.persistDelete(r or rt, "event_hub_paid_or_empty_until_ts")
        end
        return false, 0
    end
    -- Wave 56.57 (ISS-d8736dfa / gmEngine 1.4.0 Clean-VM Readiness):
    -- Flat-key disk-backed `rt.persist` caches (`al_cd_<k>`, `al_eu_<k>`, `al_es_<k>`) — ZERO `_G.*` cross-slice globals!
    local persistedCooldowns = {}
    local emptyUntilTs = {}
    local emptyStreak = {}
    local EMPTY_BACKOFF_SCHEDULE = {
        intel = { 1500, 2700, 3600 },
        events = { 3600, 5400, 7200 },
        guide = { 300, 900, 1800 },
        research = { 600, 1200, 1800 },
        hospital = { 600, 1200, 1800 },
        arena = { 3600, 10800, 21600 },
        alliance = { 360, 720, 1440 },
        vip = { 3600, 7200, 14400 },
        furnace = { 300, 600, 1200 },
        troops = { 300, 600, 1200 },
        gather = { 300, 600, 1200 },
        hero = { 300, 600, 1200 },
        chief_orders = { 3600, 7200, 14400 },
        bag = { 300, 600, 1200 },
        mail = { 600, 1200, 2400 },
        missions = { 1800, 3600, 7200 },
        explore = { 300, 600, 1200 },
    }
    local function setPersistedCooldown(key, ts)
        persistedCooldowns[key] = ts
        if persistCooldowns then
            if ts == nil then
                nav.persistDelete(rt, "al_cd_" .. tostring(key))
            else
                nav.persistSet(rt, "al_cd_" .. tostring(key), ts)
            end
        end
    end
    local function setEmptyUntil(key, ts)
        emptyUntilTs[key] = ts
        if persistCooldowns then
            if ts == nil then
                nav.persistDelete(rt, "al_eu_" .. tostring(key))
            else
                nav.persistSet(rt, "al_eu_" .. tostring(key), ts)
            end
        end
    end
    local function setEmptyStreak(key, n)
        emptyStreak[key] = n
        if persistCooldowns then
            if n == nil or n == 0 then
                nav.persistDelete(rt, "al_es_" .. tostring(key))
            else
                nav.persistSet(rt, "al_es_" .. tostring(key), n)
            end
        end
    end
    if isAutoloopWave40Solo then
        local sp = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS or {}
        if type(sp.seedCooldowns) == "table" and type(rt.markModuleCondition) == "function" then
            for modKey, cdSec in pairs(sp.seedCooldowns) do
                rt.markModuleCondition(modKey, "seeded", { cooldownSec = tonumber(cdSec) or 0 })
            end
        end
        if type(sp.seedPersist) == "table" then
            for k, v in pairs(sp.seedPersist) do
                if type(v) == "table" and v.offsetFromNowSec ~= nil then
                    nav.persistSet(rt, k, os.time() + math.floor(tonumber(v.offsetFromNowSec) or 0))
                else
                    nav.persistSet(rt, k, v)
                end
            end
        end
    end
    if persistCooldowns then
        local allSaved = nav.persistAll(rt)
        if type(allSaved) == "table" then
            for k, v in pairs(allSaved) do
                if type(k) == "string" then
                    if string.sub(k, 1, 6) == "al_cd_" then
                        persistedCooldowns[string.sub(k, 7)] = tonumber(v)
                    elseif string.sub(k, 1, 6) == "al_eu_" then
                        emptyUntilTs[string.sub(k, 7)] = tonumber(v)
                    elseif string.sub(k, 1, 6) == "al_es_" then
                        emptyStreak[string.sub(k, 7)] = tonumber(v)
                    end
                end
            end
        end
        local intelEmptySaved = tonumber(nav.persistGet(rt, "intel_empty_until_ts"))
        if type(intelEmptySaved) == "number" then
            if os.time() < intelEmptySaved then
                tracker.intelEmptyUntilTs = intelEmptySaved
                setEmptyUntil("intel", math.max(tonumber(emptyUntilTs["intel"]) or 0, intelEmptySaved))
            else
                nav.persistDelete(rt, "intel_empty_until_ts")
            end
        end
        local storeDoneSaved = tonumber(nav.persistGet(rt, "store_last_done_ts"))
        if type(storeDoneSaved) == "number" and storeDoneSaved > 0 then
            local storeUntil = storeDoneSaved + 14400
            if os.time() < storeUntil then
                setEmptyUntil("store", math.max(tonumber(emptyUntilTs["store"]) or 0, storeUntil))
            end
        end
        local periodicTsSpecs = {
            { persistKey = "trap_joy_done_ts", modKey = "trap_joy", ttl = 10800 },
            { persistKey = "auto_rally_enabled_ts", modKey = "auto_rally", ttl = 27000 },
            { persistKey = "merc_duel_done_ts", modKey = "merc_duel", ttl = 10800 },
        }
        for i = 1, #periodicTsSpecs do
            local sp = periodicTsSpecs[i]
            local savedTs = tonumber(nav.persistGet(rt, sp.persistKey))
            if type(savedTs) == "number" and savedTs > 0 then
                local untilTs = savedTs + sp.ttl
                if os.time() < untilTs then
                    setEmptyUntil(sp.modKey, math.max(tonumber(emptyUntilTs[sp.modKey]) or 0, untilTs))
                end
            end
        end
        -- Wave 56.73 (Ops Wave 38 / ISS-db1e1385 + ISS-bf9d4650): One-shot migration on upgrade from v1.50.72 -> v1.50.73
        -- clears any poisoned v1.50.72 Research/Intel empty backoffs & legacy unversioned prereq/MAX caches ONCE!
        if nav.persistGet(rt, "wave5673_research_intel_migrated") ~= "1" then
            setPersistedCooldown("research", nil)
            setEmptyUntil("research", nil)
            setEmptyStreak("research", 0)
            nav.persistDelete(rt, "research_prereq_locked_until_ts")
            nav.persistDelete(rt, "research_maxed_nodes_v1")
            setEmptyUntil("intel", nil)
            setEmptyStreak("intel", 0)
            tracker.intelEmptyUntilTs = nil
            nav.persistDelete(rt, "intel_empty_until_ts")
            nav.persistSet(rt, "wave5673_research_intel_migrated", "1")
        end
        -- Wave 56.74 (Ops Wave 39 / ISS-c58e484d): One-shot migration on upgrade from v1.50.73 -> v1.50.74
        -- clears any stale v1.50.73 `hero` empty-visit backoff caused by the 3-tab `hero:skills` active-dot gap ONCE!
        if nav.persistGet(rt, "wave5674_hero_skills_migrated") ~= "1" then
            setEmptyUntil("hero", nil)
            setEmptyStreak("hero", 0)
            nav.persistDelete(rt, "hero_skills_empty_until_ts")
            nav.persistDelete(rt, "hero_skills_empty_streak")
            nav.persistSet(rt, "wave5674_hero_skills_migrated", "1")
        end
        -- Wave 56.79 (Ops Wave 44 / ISS-ca2c20a3): One-shot migration clears any poisoned 16:9/720p `arena` 6h lock
        -- caused by legacy `quick_queue_tab_daily_active` missing on `1440x2560`/`720x1280` ONCE!
        if nav.persistGet(rt, "wave5679_arena_daily_migrated") ~= "1" then
            setPersistedCooldown("arena", nil)
            setEmptyUntil("arena", nil)
            setEmptyStreak("arena", 0)
            nav.persistDelete(rt, "qq_daily_checked_until_ts")
            nav.persistSet(rt, "wave5679_arena_daily_migrated", "1")
        end
        -- Wave 56.80 (Ops Wave 45 / ISS-a876392d + ISS-2605e41d): One-shot migration clears stale Wave 43 16:9/720p
        -- `rank_done_ts` (from missed Heart), poisoned 1800s `qq_daily_checked_until_ts`, stale pre-reset `arena`/`player`
        -- empty locks, and stale 16:9 `intel_cleared_until_ts` ONCE on upgrade to v1.50.80!
        if nav.persistGet(rt, "wave5680_rank_qq_intel_migrated") ~= "1" then
            nav.persistDelete(rt, "rank_done_ts")
            setPersistedCooldown("rank", nil)
            setEmptyUntil("rank", nil)
            nav.persistDelete(rt, "qq_daily_checked_until_ts")
            nav.persistDelete(rt, "arena_qq_handoff_until_ts")
            setPersistedCooldown("arena", nil)
            setEmptyUntil("arena", nil)
            setEmptyStreak("arena", 0)
            setPersistedCooldown("player", nil)
            setEmptyUntil("player", nil)
            setEmptyStreak("player", 0)
            nav.persistDelete(rt, "intel_cleared_until_ts")
            nav.persistDelete(rt, "intel_empty_until_ts")
            setPersistedCooldown("intel", nil)
            setEmptyUntil("intel", nil)
            setEmptyStreak("intel", 0)
            tracker.intelEmptyUntilTs = nil
            nav.persistSet(rt, "wave5680_rank_qq_intel_migrated", "1")
        end
        -- Wave 56.84 (Ops Wave 49 / ISS-17f135a6 + mod_store): One-shot live migration clears stale v1.50.83 poisoned
        -- `qq_daily_checked_until_ts` (from translucent `日常` tab miss) & `store` empty/cooldown locks ONCE on upgrade!
        if (not isAutoloopWave40Solo) and (not soloMod)
            and nav.persistGet(rt, "wave5684_qq_daily_store_migrated") ~= "1" then
            nav.persistDelete(rt, "qq_daily_checked_until_ts")
            nav.persistDelete(rt, "store_last_done_ts")
            setPersistedCooldown("store", nil)
            setEmptyUntil("store", nil)
            setEmptyStreak("store", 0)
            nav.persistSet(rt, "wave5684_qq_daily_store_migrated", "1")
        end
        -- Wave 56.92 (Ops Wave 57 / ISS-a4ba434c + ISS-8fba3413 + ISS-250404ad + ISS-06162e19 + mail_claim 16:9):
        -- One-shot live migration clears stale poisoned `mail`, `missions`, `qq_daily_checked_until_ts`, and `arena`
        -- (`hub_timeout` from scrolled-row mis-handoff) locks ONCE on upgrade to v1.50.92!
        if (not isAutoloopWave40Solo) and (not soloMod)
            and nav.persistGet(rt, "wave5692_w57_mail_missions_qq_migrated_v2") ~= "1" then
            setPersistedCooldown("mail", nil)
            setEmptyUntil("mail", nil)
            setEmptyStreak("mail", 0)
            setPersistedCooldown("missions", nil)
            setEmptyUntil("missions", nil)
            setEmptyStreak("missions", 0)
            nav.persistDelete(rt, "cond_cd:daily_missions")
            nav.persistDelete(rt, "qq_daily_checked_until_ts")
            nav.persistDelete(rt, "arena_qq_handoff_until_ts")
            setPersistedCooldown("arena", nil)
            setEmptyUntil("arena", nil)
            setEmptyStreak("arena", 0)
            nav.persistSet(rt, "wave5692_w57_mail_missions_qq_migrated_v2", "1")
        end
        -- Wave 56.115 (Ops Wave 80 / mumu1:ISS-d12dbb9e): One-shot live migration clears stale orphaned
        -- `qq_daily_checked_until_ts` (e.g. from pre-fix 1800s standby / mid-run TCP drop) ONCE on upgrade to v1.50.115!
        if (not isAutoloopWave40Solo) and (not soloMod)
            and nav.persistGet(rt, "wave56115_qq_daily_migrated") ~= "1" then
            nav.persistDelete(rt, "qq_daily_checked_until_ts")
            nav.persistSet(rt, "wave56115_qq_daily_migrated", "1")
        end
        -- Wave 56.116 (Ops Wave 81 / mumu1:ISS-0ddea134 + mumu2:ISS-1e6f5d4b): One-shot live migration v2 clears
        -- stale pre-fix `qq_daily` (`unhandled_todo_subscreen` / occluded `explore_chest_empty` backoff),
        -- `explore_chest_empty_until_ts`, and `intel` (`march_deploy_confirm_blocked` streak + `al_cd_intel`) locks
        -- ONCE on upgrade so live devices immediately verify Fix 1, Fix 2 & Fix 3!
        if (((not isAutoloopWave40Solo) and (not soloMod)) or opts.testWave56116Migration == true)
            and nav.persistGet(rt, "wave56116_qq_intel_migrated_v2") ~= "1" then
            local nowMig = os.time()
            local qqCheckedUntil = tonumber(nav.persistGet(rt, "qq_daily_checked_until_ts")) or 0
            local qqCdUntil = tonumber(persistedCooldowns["qq_daily"])
                or tonumber(nav.persistGet(rt, "al_cd_qq_daily")) or 0
            local qqStreakPrev = tonumber(nav.persistGet(rt, "qq_daily_empty_streak")) or 0
            local clearedQqDaily = false
            if qqCheckedUntil > nowMig or qqCdUntil > nowMig or qqStreakPrev > 0 then
                nav.persistDelete(rt, "qq_daily_checked_until_ts")
                nav.persistDelete(rt, "qq_daily_empty_streak")
                setPersistedCooldown("qq_daily", nil)
                setEmptyUntil("qq_daily", nil)
                setEmptyStreak("qq_daily", 0)
                clearedQqDaily = true
            end
            local exploreChestEmptyUntil = tonumber(nav.persistGet(rt, "explore_chest_empty_until_ts")) or 0
            local clearedExploreChestEmpty = false
            if exploreChestEmptyUntil > nowMig then
                nav.persistDelete(rt, "explore_chest_empty_until_ts")
                clearedExploreChestEmpty = true
            end
            local intelConfirmUntil = tonumber(nav.persistGet(rt, "intel_march_confirm_blocked_until_ts")) or 0
            local intelConfirmStreak = tonumber(nav.persistGet(rt, "intel_march_confirm_blocked_streak")) or 0
            local intelCdUntil = tonumber(persistedCooldowns["intel"])
                or tonumber(nav.persistGet(rt, "al_cd_intel")) or 0
            local clearedIntelConfirm = false
            if intelConfirmUntil > nowMig or intelConfirmStreak > 0 or intelCdUntil > nowMig then
                nav.persistDelete(rt, "intel_march_confirm_blocked_until_ts")
                nav.persistDelete(rt, "intel_march_confirm_blocked_streak")
                setPersistedCooldown("intel", nil)
                setEmptyUntil("intel", nil)
                setEmptyStreak("intel", 0)
                clearedIntelConfirm = true
            end
            nav.persistSet(rt, "wave56116_qq_intel_migrated", "1")
            nav.persistSet(rt, "wave56116_qq_intel_migrated_v2", "1")
            if type(rt.trace) == "function" then
                rt.trace("wave56116_stale_locks_migrated", {
                    version = "v2",
                    clearedQqDaily = clearedQqDaily,
                    clearedExploreChestEmpty = clearedExploreChestEmpty,
                    clearedIntelConfirm = clearedIntelConfirm,
                    prevQqRemainingSec = qqCheckedUntil > nowMig and (qqCheckedUntil - nowMig) or 0,
                    prevExploreChestEmptySec = exploreChestEmptyUntil > nowMig and (exploreChestEmptyUntil - nowMig) or 0,
                    prevIntelConfirmRemainingSec = intelConfirmUntil > nowMig and (intelConfirmUntil - nowMig) or 0,
                    prevIntelCdRemainingSec = intelCdUntil > nowMig and (intelCdUntil - nowMig) or 0,
                    prevIntelConfirmStreak = intelConfirmStreak,
                })
            end
        end
    end

    local function currentRound()
        return tracker.totalRounds or 0
    end

    local function getPersistCooldownRemaining(key)
        if not persistCooldowns then
            return 0
        end
        local untilTs = tonumber(persistedCooldowns[key])
        if not untilTs then
            return 0
        end
        local rem = untilTs - os.time()
        if rem <= 0 then
            setPersistedCooldown(key, nil)
            return 0
        end
        return rem
    end

    local function isEmptyLocked(key)
        local untilTs = tonumber(emptyUntilTs[key])
        if not untilTs then
            return false
        end
        if os.time() >= untilTs then
            setEmptyUntil(key, nil)
            return false
        end
        return true
    end

    local function clearEmptyLock(key, resetStreak)
        setEmptyUntil(key, nil)
        if resetStreak ~= false then
            setEmptyStreak(key, 0)
        end
    end

    local GATHER_URGENT_WAKE_TTL_SEC = 600
    local GATHER_FAIRNESS_INTERVAL_SEC = 900

    local function isGatherUrgentWakeActive()
        if tracker.urgentGatherWake == true then
            return true
        end
        local untilTs = tonumber(nav.persistGet(rt, "gather_urgent_wake_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then
                tracker.urgentGatherWake = true
                return true
            end
            nav.persistDelete(rt, "gather_urgent_wake_until_ts")
        end
        return false
    end

    local function isMarchQueueFullLocked()
        local untilTs = tonumber(nav.persistGet(rt, "march_queue_full_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then
                return true
            end
            nav.persistDelete(rt, "march_queue_full_until_ts")
        end
        return false
    end

    local function isReady(key)
        if isEmptyLocked(key) then
            return false
        end
        if isPolicyCooldownActive(rt, key) then
            return false
        end
        local untilRound = cooldowns[key]
        if untilRound and currentRound() < untilRound then
            return false
        end
        if getPersistCooldownRemaining(key) > 0 then
            return false
        end
        return true
    end

    local function clearCooldown(key)
        cooldowns[key] = 0
        if persistCooldowns then
            setPersistedCooldown(key, nil)
        end
    end

    -- Wave 56.69 (Ops Wave 34 / ISS-a3acab7f): Persist 600s urgent shortage wake for `gather` in `rt.persist`
    -- (ZERO `_G.*` globals!) so `autoloop_hub` immediately elevates `world_gather` ahead of lower-priority queues!
    local function wakeGatherForShortage(r, source)
        clearEmptyLock("gather", true)
        clearCooldown("gather")
        tracker.urgentGatherWake = true
        nav.persistSet(r, "gather_urgent_wake_until_ts", os.time() + GATHER_URGENT_WAKE_TTL_SEC)
        r.trace("shortage_wake_gather", {
            source = source or "shortage",
            urgentTtlSec = GATHER_URGENT_WAKE_TTL_SEC,
            resource = tracker.lastShortageResource or nav.persistGet(r, "last_shortage_resource") or "rotation",
        })
    end

    local function markCooldown(key, duration, persistSec)
        cooldowns[key] = currentRound() + (duration or cooldownRounds)
        if persistCooldowns then
            local ttl = persistSec
            if ttl == nil then
                ttl = resolvePolicyCooldownSec(rt, key, PERSIST_TTL_SEC[key])
            end
            if type(ttl) == "number" and ttl > 0 then
                local targetTs = os.time() + ttl
                local prevTs = tonumber(persistedCooldowns[key]) or 0
                if targetTs > prevTs then
                    setPersistedCooldown(key, targetTs)
                end
            end
        end
    end

    -- Wave 56.97 (Ops Wave 62 / ESC-146): Adopt canonical `rt.applyQaClearCooldowns` contract from gmRuntime v2.6.0
    -- (fast zero-overhead no-op returning 0,{} on `stable` / when `SKILL_PARAMS.qaClearCooldownModules` is unset/empty).
    -- Builds union key map across `persistedCooldowns`, `emptyUntilTs`, `emptyStreak`, `cond_cd:*`, and standalone
    -- `qaExtraLocks` so modules with ONLY a standalone lock (no `al_cd_<k>`) are still cleanly cleared once per run.
    do
        local spQa = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS or nil
        local qaList = spQa and spQa.qaClearCooldownModules or nil
        if type(rt.applyQaClearCooldowns) == "function" then
            local hasQaTokens = false
            if type(qaList) == "table" then
                if #qaList > 0 then
                    hasQaTokens = true
                else
                    for _, v in pairs(qaList) do
                        if v == true then
                            hasQaTokens = true
                            break
                        end
                    end
                end
            end
            if not hasQaTokens then
                -- Fast zero-overhead no-op on `stable` (0 traces, 0 persist mutations)
                rt.applyQaClearCooldowns(persistedCooldowns)
            else
                local qaAliases = {
                    accel_ops = { "accel_ops" },
                    research = { "academy_research" },
                    intel = { "lighthouse_intel" },
                    gather = { "world_gather" },
                    guide = { "guide_progression" },
                    furnace = { "furnace_climb" },
                    troops = { "quick_troops_and_barracks" },
                    alliance = {
                        "alliance_pipeline",
                        "alliance.shop",
                        "alliance.tech_donate",
                        "alliance.chest",
                        "alliance.help",
                        "alliance.territory_warehouse",
                    },
                    explore = { "exploration" },
                    hero = { "hero_hall_and_recruit" },
                    events = { "regular_events" },
                    missions = { "daily_missions" },
                    chief_orders = { "chief_orders" },
                    arena = { "arena_daily_free" },
                    truck = { "truck_escort", "truckescort" },
                    mobilization = { "alliancemobilization" },
                    rank = { "rank_like", "leaderboard" },
                    store = { "nomadic_merchant", "mysterious_store" },
                    qq_daily = { "qq_daily_sweep" },
                    survivors = { "survivors_arrival" },
                    favorites = { "world_favorites" },
                    trials = { "endlesstrial" },
                    auto_rally = { "auto_rally" },
                    trap_joy = { "trap_joy" },
                    merc_duel = { "merc_duel" },
                    bank_embassy = { "bank_embassy" },
                    player = { "player" },
                    hero_equip = { "hero_equip" },
                    ranked_events = { "ranked_events" },
                    macro_plan = { "macro_plan" },
                    vip = { "vip" },
                }
                local qaExtraLocks = {
                    accel_ops = { "accel_ops_done_ts", "accel_last_done_ts", "accel_last_empty_ts", "accel_last_policy_denied_ts" },
                    intel = {
                        "intel_empty_until_ts",
                        "intel_cleared_until_ts",
                        "intel_stamina_low_until_ts",
                        "intel_unwinnable_until_ts",
                        "intel_unwinnable_streak",
                        "intel_deadlock_wake_streak",
                        "intel_deadlock_wake_last_ts",
                        "intel_deadlock_wake_cooldown_until_ts",
                        "intel_march_confirm_blocked_until_ts",
                        "intel_march_confirm_blocked_streak",
                        "intel_march_queue_full_streak",
                        "gather_queue_full_streak",
                    },
                    research = {
                        "research_busy_until_ts",
                        "research_busy_streak",
                        "research_prereq_locked_until_ts_v2",
                        "research_academy_jump_cooldown_ts",
                        "research_academy_jump_streak",
                        "research_tab_locked_until_v1_1",
                        "research_tab_locked_until_v1_2",
                        "research_tab_locked_until_v1_3",
                    },
                    guide = {
                        "guide_construction_busy_until_ts",
                        "guide_quest_needs_builder_until_ts",
                        "guide_explore_blocked_until_ts",
                        "guide_quest_needs_explore_until_ts",
                        "guide_world_quest_needs_march_until_ts",
                        "guide_last_empty_reason",
                    },
                    furnace = {
                        "construction_busy_until_ts",
                        "construction_busy_streak",
                        "furnace_prereq_troops_hold_until_ts",
                        "furnace_prereq_training_busy_until_ts",
                        "furnace_prereq_training_busy_streak",
                    },
                    troops = {
                        "troops_busy_until_ts",
                        "troops_busy_streak",
                        "furnace_prereq_troops_hold_until_ts",
                    },
                    gather = {
                        "march_queue_full_until_ts",
                        "gather_queue_full_streak",
                        "intel_march_queue_full_streak",
                        "march_queue_full_streak",
                        "march_queue_full_ts",
                    },
                    alliance = {
                        "alliance_warehouse_ts",
                        "alliance_apply_ts",
                        "alliance_gated_standby_streak",
                        "alliance_chest_empty_streak",
                        "last_alliance_dispatch_ts",
                        "alliance_late_deferred_ts",
                        "shop_last_done_ts",
                        "shop_last_empty_ts",
                    },
                    explore = {
                        "explore_defeat_until_ts",
                        "explore_defeat_streak",
                        "explore_defeat_upgrade_pts",
                        "guide_explore_blocked_until_ts",
                        "guide_quest_needs_explore_until_ts",
                        "explore_chest_empty_until_ts",
                        "explore_last_chest_ts",
                        "post_defeat_hero_checked_ts",
                    },
                    hero = { "hero_recruit_empty_until_ts", "hero_skills_empty_until_ts", "hero_skills_empty_streak" },
                    events = { "event_hub_paid_or_empty_until_ts", "event_claim_last_done_ts", "event_claim_last_empty_ts" },
                    arena = { "arena_daily_done_until_ts", "arena_qq_handoff_until_ts" },
                    truck = { "truck_cooldown_until_ts", "truck_done_ts" },
                    mobilization = { "mobilization_done_ts", "mobilization_cooldown_sec" },
                    rank = { "rank_done_ts" },
                    store = { "store_last_done_ts" },
                    qq_daily = { "qq_daily_checked_until_ts", "qq_daily_empty_streak" },
                    survivors = { "al_cd_survivors_arrive" },
                    auto_rally = { "auto_rally_enabled_ts" },
                    trap_joy = { "trap_joy_done_ts" },
                    merc_duel = { "merc_duel_done_ts" },
                    bank_embassy = { "bank_embassy_done_ts" },
                    player = { "player_done_ts" },
                    favorites = { "favorites_done_ts" },
                    trials = { "trials_done_ts" },
                    hero_equip = { "hero_equip_ts", "hero_drill_ts" },
                    ranked_events = { "ranked_events_done_ts" },
                    macro_plan = { "macro_plan_done_ts" },
                    vip = { "vip_daily_claimed_until_ts" },
                }
                local qaCooldownMap = {}
                for k, v in pairs(persistedCooldowns) do
                    if v ~= nil and v ~= false then qaCooldownMap[k] = v end
                end
                for k, v in pairs(emptyUntilTs) do
                    if v ~= nil and v ~= false and qaCooldownMap[k] == nil then qaCooldownMap[k] = v end
                end
                for k, v in pairs(emptyStreak) do
                    if tonumber(v) and tonumber(v) > 0 and qaCooldownMap[k] == nil then qaCooldownMap[k] = v end
                end
                for shortKey, aliasList in pairs(qaAliases) do
                    if qaCooldownMap[shortKey] == nil then
                        local hasActive = (nav.persistGet(rt, "cond_cd:" .. shortKey) ~= nil)
                        if not hasActive and type(aliasList) == "table" then
                            for i = 1, #aliasList do
                                if nav.persistGet(rt, "cond_cd:" .. aliasList[i]) ~= nil then
                                    hasActive = true
                                    break
                                end
                            end
                        end
                        if not hasActive then
                            local extras = qaExtraLocks[shortKey]
                            if type(extras) == "table" then
                                for j = 1, #extras do
                                    if nav.persistGet(rt, extras[j]) ~= nil then
                                        hasActive = true
                                        break
                                    end
                                end
                            end
                        end
                        if hasActive then
                            qaCooldownMap[shortKey] = true
                        end
                    end
                end
                rt.applyQaClearCooldowns(qaCooldownMap, {
                    aliases = qaAliases,
                    persistPrefixes = { "al_cd_", "al_eu_", "al_es_" },
                    onClear = function(fullKey)
                        persistedCooldowns[fullKey] = nil
                        emptyUntilTs[fullKey] = nil
                        emptyStreak[fullKey] = nil
                        cooldowns[fullKey] = 0
                        if fullKey == "intel" then
                            tracker.intelEmptyUntilTs = nil
                        elseif fullKey == "survivors" then
                            setPersistedCooldown("survivors_arrive", nil)
                        end
                        local extras = qaExtraLocks[fullKey]
                        if type(extras) == "table" then
                            for j = 1, #extras do
                                nav.persistDelete(rt, extras[j])
                            end
                        end
                    end,
                })
            end
        end
    end

    local restoredPersistedSummary = nil
    if persistCooldowns then
        local nowTs = os.time()
        local active = {}
        local expired = {}
        for k, ts in pairs(persistedCooldowns) do
            local n = tonumber(ts)
            if n and n > nowTs then
                active[k] = n - nowTs
            else
                expired[#expired + 1] = k
            end
        end
        for i = 1, #expired do
            setPersistedCooldown(expired[i], nil)
        end
        local qqDailyUntil = tonumber(nav.persistGet(rt, "qq_daily_checked_until_ts"))
        if type(qqDailyUntil) == "number" then
            if qqDailyUntil > nowTs then
                active["qq_daily"] = qqDailyUntil - nowTs
            else
                nav.persistDelete(rt, "qq_daily_checked_until_ts")
            end
        end
        if next(active) ~= nil then
            restoredPersistedSummary = active
        end
    end

    local function isWildernessLocked()
        local untilTs = tonumber(nav.persistGet(rt, "wilderness_locked_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then
                return true
            end
            nav.persistDelete(rt, "wilderness_locked_until_ts")
            tracker.wildernessLocked = false
            return false
        end
        return tracker.wildernessLocked == true
    end
    local restoredWildernessLock = isWildernessLocked()

    -- Wave 56.86 (Ops Wave 51) + Wave 56.97 (Ops Wave 62): Consecutive busy-lock escalation schedules persisted strictly
    -- in `rt.persist` (0 cross-slice globals): keeps short caps when speedups are allowed, escalates cleanly on streak
    -- >= 3..5 ONLY when the corresponding speedup line is policy-denied/exhausted, and resets immediately to 0 on real
    -- progress OR whenever Quick-Queue observes an idle/done queue!
    local CONSTRUCTION_BUSY_SCHEDULE = { 360, 540, 720 }
    local RESEARCH_BUSY_SCHEDULE = { 300, 480, 600 }
    local TROOPS_BUSY_SCHEDULE = { 300, 480, 600 }
    -- Wave 56.99 (Ops Wave 64) + Wave 56.104 (Ops Wave 69) + Wave 56.107 (Ops Wave 72): Raise ONLY policy-denied busy
    -- schedules (speedup-allowed schedules above stay 100% unchanged!) to match real mid-game training (26-40m) &
    -- research/construction (40-180m) durations while `inspectOpenQuickQueueHandoff` still wakes idle/done queues
    -- immediately; escalate sustained `INTEL_MARCH_QUEUE_FULL_SCHEDULE` (`900->1800->2700->3600s`, 15m->30m->45m->60m)
    -- synced with `mod_gather` Lv.5+ long gather backoff, and scale `explore_defeat_upgrade_pts` thresholds by streak.
    local w62 = {
        CONSTRUCTION_BUSY_SCHEDULE_DENIED = { 1200, 1800, 2400, 3000, 3600 },
        RESEARCH_BUSY_SCHEDULE_DENIED = { 1200, 1800, 2400, 3000, 3600 },
        TROOPS_BUSY_SCHEDULE_DENIED = { 1500, 1800, 2400, 3000, 3600 },
        FURNACE_PREREQ_TRAINING_BUSY_SCHEDULE_DENIED = { 300, 600, 900, 1200 },
        INTEL_MARCH_QUEUE_FULL_SCHEDULE = { 900, 1800, 2700, 3600 },
        INTEL_MARCH_CONFIRM_BLOCKED_SCHEDULE = { 240, 480, 720, 900 },
        INTEL_UNWINNABLE_SCHEDULE = { 1800, 3600, 7200 },
        EXPLORE_DEFEAT_UPGRADE_PTS_BY_STREAK = { 2, 5, 8, 12 },
        QQ_DAILY_EMPTY_SCHEDULE = { 900, 1800, 3600 },
        GUIDE_QUEST_NEEDS_BUILDER_TTL_SEC = 7200,
        GUIDE_QUEST_NEEDS_EXPLORE_TTL_SEC = 14400,
        PRE_EXPLORE_CONSTRUCTION_BUSY_SCHEDULE = { 60, 120, 180, 300 },
        PRE_EXPLORE_CONSTRUCTION_BUSY_MAX_SEC = 300,
        PRE_EXPLORE_GUIDE_QUEST_NEEDS_BUILDER_TTL_SEC = 300,
        PRE_EXPLORE_EMPTY_BACKOFF_SCHEDULE = { 90, 150, 240 },
        PRE_EXPLORE_EMPTY_BACKOFF_MAX_SEC = 240,
        ALLIANCE_GATED_STANDBY_SCHEDULE = { 1800, 3600, 5400 },
        QQ_DAILY_TRANSIENT_GATES = {
            march_queue_full = true,
            intel_march_confirm_blocked = true,
            intel_stamina_low = true,
            arena_handoff_cooldown = true,
        },
        -- Wave 56.129 (Ops Wave 94 / mumu3:ISS-84b69bd4): Animated 3D cutscene / camera-flyover motion detector
        -- stored inside existing `w62` table (0 new locals in M.register, 0 `_G` globals, 0 `if locale ==` branches).
        unknownStaticTicks = 0,
        unknownTotalTicks = 0,
        unknownAnimMotions = 0,
        unknownLastSig = nil,
        unknownPrevSig = nil,
        MAX_STATIC_UNKNOWN_TICKS = 14,
        MAX_ANIM_UNKNOWN_TOTAL_TICKS = 26,
        CUTSCENE_SLICE_YIELD_SEC = math.max(45, (w61.sliceWindowSec or 90) - 16),
        MAX_CONSECUTIVE_CUTSCENE_YIELDS = 1,
        CUTSCENE_YIELD_WINDOW_SEC = 300,
    }
    w62.resetUnknownCutsceneState = function(r, clearPersist)
        w62.unknownStaticTicks = 0
        w62.unknownTotalTicks = 0
        w62.unknownAnimMotions = 0
        w62.unknownLastSig = nil
        w62.unknownPrevSig = nil
        if clearPersist and r then
            if nav.persistGet(r, "cutscene_yield_streak") ~= nil then
                nav.persistDelete(r, "cutscene_yield_streak")
            end
            if nav.persistGet(r, "cutscene_yield_last_ts") ~= nil then
                nav.persistDelete(r, "cutscene_yield_last_ts")
            end
        end
    end
    w62.sampleUnknownScreenSig = function()
        if type(getColor) ~= "function" then
            return nil
        end
        local devW, devH = 720, 1280
        if type(getScreenSize) == "function" then
            local sw, sh = getScreenSize()
            if sw and sw > 0 and sh and sh > 0 then
                devW, devH = sw, sh
            end
        end
        if devW < 16 or devH < 16 then
            return nil
        end
        local xs = {
            math.floor(devW * 0.15),
            math.floor(devW * 0.38),
            math.floor(devW * 0.62),
            math.floor(devW * 0.85),
        }
        local ys = {
            math.floor(devH * 0.12),
            math.floor(devH * 0.36),
            math.floor(devH * 0.62),
            math.floor(devH * 0.84),
        }
        local sig = {}
        local idx = 0
        for yi = 1, 4 do
            for xi = 1, 4 do
                idx = idx + 1
                local ok, c = pcall(getColor, xs[xi], ys[yi])
                sig[idx] = (ok and tonumber(c)) or 0
            end
        end
        return sig
    end
    w62.countUnknownSigDelta = function(sigA, sigB, minChannelDiff)
        if type(sigA) ~= "table" or type(sigB) ~= "table" or #sigA ~= #sigB then
            return 0
        end
        local thr = tonumber(minChannelDiff) or 18
        local changed = 0
        for i = 1, #sigA do
            local c1 = sigA[i] or 0
            local c2 = sigB[i] or 0
            if c1 ~= c2 then
                local r1 = bit32.band(bit32.rshift(c1, 16), 255)
                local g1 = bit32.band(bit32.rshift(c1, 8), 255)
                local b1 = bit32.band(c1, 255)
                local r2 = bit32.band(bit32.rshift(c2, 16), 255)
                local g2 = bit32.band(bit32.rshift(c2, 8), 255)
                local b2 = bit32.band(c2, 255)
                if math.abs(r1 - r2) >= thr or math.abs(g1 - g2) >= thr or math.abs(b1 - b2) >= thr then
                    changed = changed + 1
                end
            end
        end
        return changed
    end
    -- Wave 56.118 (Ops Wave 83 / mumu2:ISS-8023b03c): Unwinnable Intel lock + bounded deadlock-wake anti-loop helpers.
    w62.isIntelUnwinnableLocked = function(r)
        local untilTs = tonumber(nav.persistGet(r or rt, "intel_unwinnable_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then
                return true
            end
            nav.persistDelete(r or rt, "intel_unwinnable_until_ts")
        end
        return false
    end
    w62.isIntelDeadlockWakeCooling = function(r)
        local untilTs = tonumber(nav.persistGet(r or rt, "intel_deadlock_wake_cooldown_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then
                return true
            end
            nav.persistDelete(r or rt, "intel_deadlock_wake_cooldown_until_ts")
        end
        return false
    end
    w62.tryConsumeIntelDeadlockWake = function(r, lane)
        local nowTs = os.time()
        local lastTs = tonumber(nav.persistGet(r or rt, "intel_deadlock_wake_last_ts")) or 0
        local prevStreak = ((nowTs - lastTs) <= 600)
            and (tonumber(nav.persistGet(r or rt, "intel_deadlock_wake_streak")) or 0)
            or 0
        if prevStreak >= 2 then
            local cdSec = 600
            nav.persistSet(r or rt, "intel_deadlock_wake_cooldown_until_ts", nowTs + cdSec)
            nav.persistDelete(r or rt, "intel_deadlock_wake_streak")
            nav.persistDelete(r or rt, "intel_deadlock_wake_last_ts")
            if r and type(r.trace) == "function" then
                r.trace("intel_deadlock_wake_suppressed", {
                    lane = lane or "unknown",
                    streak = prevStreak,
                    cooldownSec = cdSec,
                    reason = "repeated_wake_without_clear",
                })
            end
            return false, prevStreak
        end
        nav.persistSet(r or rt, "intel_deadlock_wake_streak", prevStreak + 1)
        nav.persistSet(r or rt, "intel_deadlock_wake_last_ts", nowTs)
        return true, prevStreak + 1
    end
    w62.resetIntelDeadlockWakeState = function(r)
        nav.persistDelete(r or rt, "intel_deadlock_wake_streak")
        nav.persistDelete(r or rt, "intel_deadlock_wake_last_ts")
        nav.persistDelete(r or rt, "intel_deadlock_wake_cooldown_until_ts")
    end
    w62.getExploreDefeatRequiredUpgradePts = function(streak)
        local s = math.max(1, math.floor(tonumber(streak) or 1))
        local tbl = w62.EXPLORE_DEFEAT_UPGRADE_PTS_BY_STREAK
        return tbl[math.min(s, #tbl)] or 12
    end
    w62.isVipDailyClaimedLocked = function(r)
        local untilTs = tonumber(nav.persistGet(r or rt, "vip_daily_claimed_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then
                return true
            end
            nav.persistDelete(r or rt, "vip_daily_claimed_until_ts")
        end
        return false
    end
    w62.emitGatherUnlockedAfterConfirm = function(r, lane)
        local streak = tonumber(nav.persistGet(r or rt, "intel_march_confirm_blocked_streak")) or 1
        local sched = w62.INTEL_MARCH_CONFIRM_BLOCKED_SCHEDULE
        local cdSec = (tonumber(tracker.lastIntelConfirmBlockedSec) and tonumber(tracker.lastIntelConfirmBlockedSec) > 0)
            and math.floor(tonumber(tracker.lastIntelConfirmBlockedSec))
            or (sched[math.min(math.max(1, streak), #sched)] or 240)
        local blockedUntil = tonumber(nav.persistGet(r or rt, "intel_march_confirm_blocked_until_ts")) or 0
        local remSec = math.max(0, blockedUntil - os.time())
        r.trace("gather_unlocked_after_intel_confirm_blocked", {
            lane = lane or "unknown",
            streak = streak,
            cooldownSec = cdSec,
            remainingSec = remSec,
        })
    end
    w62.isFurnacePrereqTrainingBusyLocked = function(r)
        local untilTs = tonumber(nav.persistGet(r or rt, "furnace_prereq_training_busy_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then
                return true, math.max(1, math.floor(untilTs - os.time()))
            end
            nav.persistDelete(r or rt, "furnace_prereq_training_busy_until_ts")
        end
        return false, 0
    end
    w62.advanceQqDailyEmptyCooldown = function(r)
        local streak = (tonumber(nav.persistGet(r or rt, "qq_daily_empty_streak")) or 0) + 1
        nav.persistSet(r or rt, "qq_daily_empty_streak", streak)
        local sched = w62.QQ_DAILY_EMPTY_SCHEDULE
        return sched[math.min(streak, #sched)] or 900, streak
    end
    w62.resetQqDailyEmptyStreak = function(r)
        nav.persistDelete(r or rt, "qq_daily_empty_streak")
    end
    w62.addQqDailyGatedReason = function(qd, reason)
        if not qd or type(reason) ~= "string" or reason == "" then
            return
        end
        if type(qd.gatedReasons) ~= "table" then
            qd.gatedReasons = {}
        end
        for i = 1, #qd.gatedReasons do
            if qd.gatedReasons[i] == reason then
                return
            end
        end
        qd.gatedReasons[#qd.gatedReasons + 1] = reason
        qd.gatedReason = table.concat(qd.gatedReasons, ",")
    end
    w62.hasTransientQqDailyGate = function(reasons)
        if type(reasons) ~= "table" then
            return false
        end
        for i = 1, #reasons do
            if w62.QQ_DAILY_TRANSIENT_GATES[reasons[i]] then
                return true
            end
        end
        return false
    end
    w62.isGuideQuestNeedsBuilder = function()
        local untilTs = tonumber(nav.persistGet(rt, "guide_quest_needs_builder_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then
                return true
            end
            nav.persistDelete(rt, "guide_quest_needs_builder_until_ts")
        end
        return false
    end
    w62.clearGuideQuestNeedsBuilder = function(r)
        nav.persistDelete(r or rt, "guide_quest_needs_builder_until_ts")
    end
    w62.isGuideQuestNeedsExplore = function()
        local untilTs = tonumber(nav.persistGet(rt, "guide_quest_needs_explore_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then
                return true
            end
            nav.persistDelete(rt, "guide_quest_needs_explore_until_ts")
        end
        return false
    end
    w62.clearGuideQuestNeedsExplore = function(r)
        nav.persistDelete(r or rt, "guide_quest_needs_explore_until_ts")
    end
    w62.advanceAllianceGatedStandbyCooldown = function(r, baseSec)
        local streak = (tonumber(nav.persistGet(r or rt, "alliance_gated_standby_streak")) or 0) + 1
        nav.persistSet(r or rt, "alliance_gated_standby_streak", streak)
        local sched = w62.ALLIANCE_GATED_STANDBY_SCHEDULE
        local schedSec = sched[math.min(streak, #sched)] or 1800
        return math.max(tonumber(baseSec) or 1800, schedSec), streak
    end
    w62.resetAllianceGatedStandbyStreak = function(r)
        nav.persistDelete(r or rt, "alliance_gated_standby_streak")
        nav.persistDelete(r or rt, "alliance_chest_empty_streak")
    end
    -- Wave 56.116 (Ops Wave 81): Cross-slice Arena combat ownership + QQ Explore idle-chest helpers (0 new closure locals!).
    w62.sArenaCombat = nil
    w62.isArenaCombatActive = function(r)
        local untilTs = tonumber(nav.persistGet(r or rt, "arena_combat_active_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then
                return true
            end
            nav.persistDelete(r or rt, "arena_combat_active_until_ts")
        end
        return false
    end
    w62.findQqExploreIdleChest = function(r, anc)
        if not anc or (anc.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true })) then
            return nil
        end
        for _, k in ipairs({
            "explore_idle_chest_pill_green",
            "explore_idle_chest_full",
            "explore_idle_chest",
            "explore_idle_chest_720p",
        }) do
            if anc[k] and r.exists(k, { quiet = true }) then
                return k
            end
        end
        return nil
    end
    -- Wave 56.116 (Ops Wave 81 / mumu1_20261213_075441_e4b0): When jumping from Quick-Queue `探险挂机收益`,
    -- a bouncing `tutorial_hand_dr` physically occludes the idle chest / `领取` pill (`(1082..1114, 1539..1571)` +
    -- `{+150,+180}` = `(1232..1264, 1719..1751)`). Match strictly inside the right-side idle-chest quadrant
    -- (`tx >= 0.62*W`, `0.50*H <= ty <= 0.78*H` — strictly separated from bottom-center `btn_explore_battle` at `y≈0.92*H`).
    w62.findQqExploreIdleChestHand = function(r, anc)
        if not anc or (anc.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true })) then
            return nil, nil, nil, nil
        end
        local devW, devH = 1440, 2560
        if type(getScreenSize) == "function" then
            local sw, sh = getScreenSize()
            if tonumber(sw) and tonumber(sw) > 0 and tonumber(sh) and tonumber(sh) > 0 then
                devW, devH = tonumber(sw), tonumber(sh)
            end
        end
        local sx, sy = r.getScale()
        for _, hk in ipairs({ "tutorial_hand_dr", "tutorial_hand_dl" }) do
            local spec = anc[hk]
            if spec then
                local hx, hy, hm = r.find(hk, { quiet = true })
                if hx and hy then
                    local hsx = (hm and hm.scaleX) or sx or 1
                    local hsy = (hm and hm.scaleY) or sy or 1
                    local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                    local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                    local tx = hx + ox * hsx
                    local ty = hy + oy * hsy
                    if tx >= devW * 0.62 and ty >= devH * 0.50 and ty <= devH * 0.78 then
                        return hk, hx, hy, hm
                    end
                end
            end
        end
        return nil, nil, nil, nil
    end
    w62.resetQqDailyReopenFields = function(qd)
        qd.openTries = 0
        qd.enterWaitTicks = 0
        qd.openSettleTicks = 0
        qd.switchTries = 0
        qd.scrollDownTries = 0
        qd.warehouseHandTapped = false
        qd.warehouseDismissTicks = 0
        qd.cityTodoSettleTicks = 0
        qd.activityClaimed = false
        qd.activitySettleTicks = 0
        qd.activityDismissTicks = 0
        qd.feastClaimed = false
        qd.feastSettleTicks = 0
        qd.exploreChestClaimed = false
        qd.exploreChestDone = false
        qd.exploreChestOpenTries = 0
        qd.exploreChestSettleTicks = 0
        qd.exploreDismissTicks = 0
        qd.unhandledBackSettleTicks = 0
        qd.themedSettleTicks = 0
        qd.rowIconSettleScroll = -1
        qd.rowIconSettleCount = 0
    end
    local function advanceBusyStreak(r, streakKey, schedule, resetFirst)
        local prev = resetFirst and 0 or (tonumber(nav.persistGet(r or rt, streakKey)) or 0)
        local nextStreak = prev + 1
        nav.persistSet(r or rt, streakKey, nextStreak)
        return schedule[math.min(nextStreak, #schedule)], nextStreak
    end
    local function resetBusyStreak(r, streakKey)
        nav.persistDelete(r or rt, streakKey)
    end

    local constructionBusyCooldownSec = tonumber(opts.constructionBusyCooldownSec) or 180
    local function isConstructionBusyLocked()
        local untilTs = tonumber(nav.persistGet(rt, "construction_busy_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then
                return true
            end
            nav.persistDelete(rt, "construction_busy_until_ts")
            nav.persistDelete(rt, "guide_construction_busy_until_ts")
        end
        return false
    end
    -- Wave 56.94 (Ops Wave 59 / ISS-5cd2fccb) + Wave 56.97 (Ops Wave 62): Track whether `guide` ITSELF proved blocked
    -- on Builder 1 busy (`guide_construction_busy_until_ts` + 2h `guide_quest_needs_builder_until_ts`) separately from
    -- `furnace_climb`'s `construction_busy_until_ts` so non-building quests (`击杀1只6级野兽`) are NEVER starved during
    -- 3h+ upgrades, while confirmed building quests (`将民居1升到5级`) stay suppressed across `furnace` busy refreshes!
    local function isGuideConstructionBusyLocked()
        if not isConstructionBusyLocked() then
            return false
        end
        local untilTs = tonumber(nav.persistGet(rt, "guide_construction_busy_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then
                return true
            end
            nav.persistDelete(rt, "guide_construction_busy_until_ts")
        end
        if w62.isGuideQuestNeedsBuilder() then
            return true
        end
        return false
    end
    local function isGuideWorldQuestNeedsMarch()
        local untilTs = tonumber(nav.persistGet(rt, "guide_world_quest_needs_march_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then
                return true
            end
            nav.persistDelete(rt, "guide_world_quest_needs_march_until_ts")
        end
        return false
    end
    local restoredConstructionBusy = false
    if constructionBusyCooldownSec > 0 and isConstructionBusyLocked() then
        local busyUntil = tonumber(nav.persistGet(rt, "construction_busy_until_ts")) or os.time()
        local remSec = math.max(1, busyUntil - os.time())
        if isGuideConstructionBusyLocked() then
            local guideBusyUntil = tonumber(nav.persistGet(rt, "guide_construction_busy_until_ts")) or busyUntil
            markCooldown("guide", 75, math.max(1, math.min(remSec, guideBusyUntil - os.time())))
        end
        markCooldown("furnace", 75, remSec)
        restoredConstructionBusy = true
    end
    do
        local ptLocked, ptRem = w62.isFurnacePrereqTrainingBusyLocked(rt)
        if ptLocked and ptRem > 0 then
            markCooldown("furnace", math.max(75, math.floor(ptRem / 2)), ptRem)
        end
    end
    -- Wave 56.126 (Ops Wave 91 / mumu3 Ch.1-Ch.5 pre-Explore progression): Deterministically track pre-Explore
    -- padlocked City HUD (`hud_bottom_nav_explore_padlock` with zero unlocked Explore/Hero/Alliance/Quick-Queue/World
    -- markers) so short 15s-180s early buildings use bounded 60->120->180->300s cooldowns (and clamp oversized
    -- restored locks >300s on City HUD entry) while mid/late-game Lv.16+ non-padlocked accounts preserve 100%
    -- unchanged 1200->3600s schedules & 7200s `guide_quest_needs_builder_until_ts`!
    w62.syncPreExploreState = function(r)
        local hasPostExplore = tracker.wildernessUnlockedConfirmed == true
            or nav.cachedAnchorExists(r, anchors, "hud_city_btn")
            or nav.cachedAnchorExists(r, anchors, "hud_btn_explore")
            or nav.cachedAnchorExists(r, anchors, "hud_btn_hero")
            or nav.cachedAnchorExists(r, anchors, "hud_btn_alliance")
            or nav.isQuickQueueOpen(r, anchors)
            or nav.hasQuickQueueTab(r, anchors)
        if hasPostExplore then
            tracker.preExploreEarlyGame = false
            return false
        end
        if nav.cachedAnchorExists(r, anchors, "hud_bottom_nav_explore_padlock") then
            tracker.preExploreEarlyGame = true
            local clearedQq = nav.clearQuickQueueUnlocked(r)
            local nowTs = os.time()
            local hadMarchFull = ((tonumber(nav.persistGet(r, "march_queue_full_until_ts")) or 0) > nowTs)
                or ((tonumber(nav.persistGet(r, "guide_world_quest_needs_march_until_ts")) or 0) > nowTs)
                or (tracker.marchQueueFull == true)
            if hadMarchFull then
                nav.persistDelete(r, "march_queue_full_until_ts")
                nav.persistDelete(r, "guide_world_quest_needs_march_until_ts")
                tracker.marchQueueFull = false
                if not isGuideConstructionBusyLocked() then
                    clearCooldown("guide")
                end
            end
            if (clearedQq or hadMarchFull) and r and type(r.trace) == "function" then
                r.trace("pre_explore_bogus_locks_cleared", {
                    clearedQuickQueueUnlock = clearedQq == true,
                    clearedMarchQueueFull = hadMarchFull == true,
                })
            end
            return true
        end
        return tracker.preExploreEarlyGame == true
    end
    -- Wave 56.130 (Ops Wave 95 / mumu3:ISS-51b59cbf): Self-heal stale persisted `qq_unlocked=1` on Lv.4-Lv.6 accounts
    -- AFTER Exploration unlocks (when `hud_bottom_nav_explore_padlock` is gone yet Slot 5 `hud_bottom_nav_alliance_padlock`
    -- is still padlocked and Quick-Queue has not unlocked yet!).
    w62.syncPreQuickQueueState = function(r)
        if not nav.isPreQuickQueuePadlocked(r, anchors) then
            return false
        end
        local clearedQq = nav.clearQuickQueueUnlocked(r)
        if clearedQq and r and type(r.trace) == "function" then
            r.trace("pre_qq_bogus_lock_cleared", {
                clearedQuickQueueUnlock = true,
                source = nav.cachedAnchorExists(r, anchors, "hud_bottom_nav_explore_padlock")
                    and "explore_padlock" or "alliance_padlock",
            })
        end
        return true
    end
    -- Wave 56.130 (Ops Wave 95 / ISS-51b59cbf): Detect when `furnace` is backed off due to a structural UI/navigation
    -- failure (`quick_queue_tab_timeout`, `furnace_not_centered_yield`, `non_build_screen_yield`,
    -- `furnace_upgrade_sheet_no_action`) so unrelated `guide` build progress never wipes `furnace` empty backoff/streak!
    w62.isFurnaceStructuralEmptyLocked = function(r)
        local lastReason = tostring(nav.persistGet(r, "furnace_last_empty_reason") or "")
        local isStructural = (lastReason == "quick_queue_tab_timeout"
            or lastReason == "furnace_not_centered_yield"
            or lastReason == "non_build_screen_yield"
            or lastReason == "furnace_upgrade_sheet_no_action"
            or lastReason == "furnace_furniture_drawer_empty")
        if not isStructural then
            return false, nil
        end
        if isEmptyLocked("furnace") or (tonumber(emptyStreak["furnace"]) or 0) > 0 then
            return true, lastReason
        end
        return false, nil
    end
    w62.clampPreExploreConstructionLocks = function(r)
        local nowTs = os.time()
        local maxSec = w62.PRE_EXPLORE_CONSTRUCTION_BUSY_MAX_SEC
        local capUntil = nowTs + maxSec
        local cUntil = tonumber(nav.persistGet(r, "construction_busy_until_ts")) or 0
        local gUntil = tonumber(nav.persistGet(r, "guide_construction_busy_until_ts")) or 0
        local nUntil = tonumber(nav.persistGet(r, "guide_quest_needs_builder_until_ts")) or 0
        local prevCRem = cUntil > nowTs and (cUntil - nowTs) or 0
        local prevGRem = gUntil > nowTs and (gUntil - nowTs) or 0
        local prevNRem = nUntil > nowTs and (nUntil - nowTs) or 0
        local clamped = false
        if cUntil > capUntil then
            nav.persistSet(r, "construction_busy_until_ts", capUntil)
            clamped = true
        end
        if gUntil > capUntil then
            nav.persistSet(r, "guide_construction_busy_until_ts", capUntil)
            clamped = true
        end
        if nUntil > capUntil then
            nav.persistSet(r, "guide_quest_needs_builder_until_ts", capUntil)
            clamped = true
        end
        if clamped then
            local maxStreak = #w62.PRE_EXPLORE_CONSTRUCTION_BUSY_SCHEDULE
            local curStreak = tonumber(nav.persistGet(r, "construction_busy_streak")) or 0
            if curStreak > maxStreak then
                nav.persistSet(r, "construction_busy_streak", maxStreak)
            end
            local maxRoundCd = currentRound() + math.max(15, math.floor(maxSec / 2))
            for _, modKey in ipairs({ "guide", "furnace" }) do
                local cdUntil = tonumber(persistedCooldowns[modKey]) or 0
                if cdUntil > capUntil then
                    setPersistedCooldown(modKey, capUntil)
                end
                if cooldowns[modKey] and cooldowns[modKey] > maxRoundCd then
                    cooldowns[modKey] = maxRoundCd
                end
            end
            if r and type(r.trace) == "function" then
                r.trace("pre_explore_construction_busy_clamped", {
                    prevConstructionRemSec = prevCRem,
                    prevGuideBusyRemSec = prevGRem,
                    prevNeedsBuilderRemSec = prevNRem,
                    clampedMaxSec = maxSec,
                })
            end
        end
        return clamped
    end
    -- Wave 56.127 (Ops Wave 92 / mumu3 EN 1200s guide_empty_visit_backoff recovery): On confirmed pre-Explore
    -- padlocked City HUD (`hud_bottom_nav_explore_padlock`), clamp any stale over-long persisted `guide`/`furnace`
    -- empty-visit lock or cooldown (`> 240s`, e.g. `1200s` upgraded from v1.50.126) while preserving any active
    -- bounded `<= 300s` construction busy lock and keeping mid/late-game Lv.16+ schedules 100% untouched!
    w62.clampPreExploreEmptyLocks = function(r)
        local nowTs = os.time()
        local maxSec = w62.PRE_EXPLORE_EMPTY_BACKOFF_MAX_SEC
        local emptyCapUntil = nowTs + maxSec
        local busyMaxUntil = nowTs + w62.PRE_EXPLORE_CONSTRUCTION_BUSY_MAX_SEC
        local busyUntil = math.min(busyMaxUntil, math.max(
            emptyCapUntil,
            tonumber(nav.persistGet(r, "construction_busy_until_ts")) or 0,
            tonumber(nav.persistGet(r, "guide_construction_busy_until_ts")) or 0
        ))
        local guideEu = tonumber(emptyUntilTs["guide"]) or tonumber(nav.persistGet(r, "al_eu_guide")) or 0
        local furnaceEu = tonumber(emptyUntilTs["furnace"]) or tonumber(nav.persistGet(r, "al_eu_furnace")) or 0
        local guidePol = tonumber(nav.persistGet(r, "cond_cd:guide_progression")) or 0
        local guideCd = tonumber(persistedCooldowns["guide"]) or tonumber(nav.persistGet(r, "al_cd_guide")) or 0
        local furnaceCd = tonumber(persistedCooldowns["furnace"]) or tonumber(nav.persistGet(r, "al_cd_furnace")) or 0
        local guideCdCap = isGuideConstructionBusyLocked() and busyUntil or emptyCapUntil
        local furnaceCdCap = isConstructionBusyLocked() and busyUntil or emptyCapUntil
        local prevGuideEmptyRem = guideEu > nowTs and (guideEu - nowTs) or 0
        local prevFurnaceEmptyRem = furnaceEu > nowTs and (furnaceEu - nowTs) or 0
        local prevGuidePolicyRem = guidePol > nowTs and (guidePol - nowTs) or 0
        local prevGuideCdRem = guideCd > nowTs and (guideCd - nowTs) or 0
        local prevFurnaceCdRem = furnaceCd > nowTs and (furnaceCd - nowTs) or 0
        local clamped = false
        if guideEu > emptyCapUntil then
            setEmptyUntil("guide", emptyCapUntil)
            clamped = true
        end
        if furnaceEu > emptyCapUntil then
            setEmptyUntil("furnace", emptyCapUntil)
            clamped = true
        end
        if guidePol > emptyCapUntil then
            nav.persistSet(r, "cond_cd:guide_progression", emptyCapUntil)
            clamped = true
        end
        if guideCd > guideCdCap then
            setPersistedCooldown("guide", guideCdCap)
            clamped = true
        end
        if furnaceCd > furnaceCdCap then
            setPersistedCooldown("furnace", furnaceCdCap)
            clamped = true
        end
        if clamped then
            local maxStreak = #w62.PRE_EXPLORE_EMPTY_BACKOFF_SCHEDULE
            local maxRoundCd = currentRound() + math.max(15, math.floor(maxSec / 2))
            for _, modKey in ipairs({ "guide", "furnace" }) do
                local curEs = tonumber(emptyStreak[modKey]) or 0
                if curEs > maxStreak then
                    setEmptyStreak(modKey, maxStreak)
                end
                local capRound = (modKey == "guide" and isGuideConstructionBusyLocked()
                        or modKey == "furnace" and isConstructionBusyLocked())
                    and (currentRound() + math.max(15, math.floor(w62.PRE_EXPLORE_CONSTRUCTION_BUSY_MAX_SEC / 2)))
                    or maxRoundCd
                if cooldowns[modKey] and cooldowns[modKey] > capRound then
                    cooldowns[modKey] = capRound
                end
            end
            if r and type(r.trace) == "function" then
                r.trace("pre_explore_empty_backoff_clamped", {
                    prevGuideEmptyRemSec = prevGuideEmptyRem,
                    prevFurnaceEmptyRemSec = prevFurnaceEmptyRem,
                    prevGuidePolicyRemSec = prevGuidePolicyRem,
                    prevGuideCdRemSec = prevGuideCdRem,
                    prevFurnaceCdRemSec = prevFurnaceCdRem,
                    clampedMaxSec = maxSec,
                })
            end
        end
        return clamped
    end
    w62.clearStaleConstructionBusyLocks = function(r, reason, yieldReason)
        local nowTs = os.time()
        local hadLock = ((tonumber(nav.persistGet(r, "construction_busy_until_ts")) or 0) > nowTs)
            or ((tonumber(nav.persistGet(r, "guide_construction_busy_until_ts")) or 0) > nowTs)
            or ((tonumber(nav.persistGet(r, "guide_quest_needs_builder_until_ts")) or 0) > nowTs)
            or ((tonumber(nav.persistGet(r, "construction_busy_streak")) or 0) > 0)
        nav.persistDelete(r, "construction_busy_until_ts")
        nav.persistDelete(r, "guide_construction_busy_until_ts")
        w62.clearGuideQuestNeedsBuilder(r)
        resetBusyStreak(r, "construction_busy_streak")
        local preserveFurnaceEmpty, furnaceEmptyReason = false, nil
        if not tracker._furnaceSelfProgress then
            preserveFurnaceEmpty, furnaceEmptyReason = w62.isFurnaceStructuralEmptyLocked(r)
        end
        if not preserveFurnaceEmpty then
            clearCooldown("furnace")
            clearEmptyLock("furnace", true)
            nav.persistDelete(r, "furnace_last_empty_reason")
        elseif r and type(r.trace) == "function" then
            r.trace("furnace_empty_backoff_preserved", {
                source = reason or "guide_build_progress",
                furnaceLastEmptyReason = furnaceEmptyReason or "",
                streak = tonumber(emptyStreak["furnace"]) or 0,
            })
        end
        clearCooldown("guide")
        clearEmptyLock("guide", true)
        if hadLock and r and type(r.trace) == "function" then
            r.trace("construction_busy_cleared", {
                reason = reason or "guide_build_progress",
                yieldReason = yieldReason or "",
            })
        end
        return hadLock
    end
    local function markConstructionBusy(r, source, customSec, busyOpts)
        busyOpts = busyOpts or {}
        local isPreExplore = (r and w62.syncPreExploreState(r)) or (tracker.preExploreEarlyGame == true)
        local isFromGuide = (busyOpts.fromGuide == true) or (source == "guide_construction_busy")
        local freshGuideBuild = isFromGuide and (tracker._guideBuildProgressInVisit == true)
        if freshGuideBuild then
            tracker._guideBuildProgressInVisit = false
        end
        local resetStreakNow = (busyOpts.resetStreak == true) or freshGuideBuild
        local buildSpAllowed = r and type(r.canSpend) == "function"
            and select(1, r.canSpend("speedup.build", {
                edgeId = "edge:speedup.build->building_upgrade",
                context = "furnace_climb",
            })) or false
        local buildSpDenied = (not buildSpAllowed) or (tracker.speedupsExhausted == true)
        local useEscalation = (customSec == nil)
            and (buildSpDenied or busyOpts.useSchedule == true)
        local schedSec, streak = nil, nil
        if useEscalation then
            local sched
            if isPreExplore then
                sched = w62.PRE_EXPLORE_CONSTRUCTION_BUSY_SCHEDULE
            else
                sched = buildSpDenied and w62.CONSTRUCTION_BUSY_SCHEDULE_DENIED or CONSTRUCTION_BUSY_SCHEDULE
            end
            schedSec, streak = advanceBusyStreak(r, "construction_busy_streak", sched, resetStreakNow)
        end
        local floorSec = isPreExplore
            and math.min(constructionBusyCooldownSec, w62.PRE_EXPLORE_CONSTRUCTION_BUSY_SCHEDULE[1])
            or constructionBusyCooldownSec
        local baseSec = math.max(floorSec, tonumber(customSec) or 0, tonumber(schedSec) or 0)
        if isPreExplore then
            baseSec = math.min(baseSec, w62.PRE_EXPLORE_CONSTRUCTION_BUSY_MAX_SEC)
        end
        local nowTs = os.time()
        local targetUntil = baseSec > 0 and (nowTs + baseSec) or 0
        local curUntil = tonumber(nav.persistGet(rt, "construction_busy_until_ts")) or 0
        if resetStreakNow or (isPreExplore and curUntil > (nowTs + w62.PRE_EXPLORE_CONSTRUCTION_BUSY_MAX_SEC)) or targetUntil > curUntil then
            nav.persistSet(rt, "construction_busy_until_ts", targetUntil)
            curUntil = targetUntil
        end
        nav.persistSet(rt, "research_builder1_was_busy", 1)
        nav.persistDelete(rt, "research_academy_jump_streak")
        local remSec = isConstructionBusyLocked()
            and math.max(1, curUntil - nowTs)
            or baseSec
        if isFromGuide then
            w62.clearGuideQuestNeedsExplore(r)
            local needTtl = isPreExplore
                and w62.PRE_EXPLORE_GUIDE_QUEST_NEEDS_BUILDER_TTL_SEC
                or w62.GUIDE_QUEST_NEEDS_BUILDER_TTL_SEC
            local prevNeedUntil = tonumber(nav.persistGet(rt, "guide_quest_needs_builder_until_ts")) or 0
            local targetNeedUntil = nowTs + needTtl
            if resetStreakNow or (isPreExplore and prevNeedUntil > targetNeedUntil) or targetNeedUntil > prevNeedUntil then
                nav.persistSet(rt, "guide_quest_needs_builder_until_ts", targetNeedUntil)
            end
        end
        local syncGuideOnBuilder = isFromGuide
            or (w62.isGuideQuestNeedsBuilder() and not (r and hasVisibleClaimableQuestReward(r)))
        if syncGuideOnBuilder then
            local prevGuideUntil = tonumber(nav.persistGet(rt, "guide_construction_busy_until_ts")) or 0
            if resetStreakNow or (isPreExplore and prevGuideUntil > curUntil) or curUntil > prevGuideUntil then
                nav.persistSet(rt, "guide_construction_busy_until_ts", curUntil)
            end
            nav.persistDelete(rt, "guide_world_quest_needs_march_until_ts")
            local guideCdRounds = isPreExplore and math.max(12, math.floor(remSec / 2)) or math.max(75, math.floor(remSec / 2))
            if resetStreakNow or (isPreExplore and (tonumber(persistedCooldowns["guide"]) or 0) > curUntil) then
                setPersistedCooldown("guide", curUntil)
                cooldowns["guide"] = currentRound() + guideCdRounds
            else
                markCooldown("guide", guideCdRounds, remSec)
            end
        end
        local furnacePersistSec = isPreExplore and remSec or math.max(remSec, 240)
        local furnaceCdRounds = isPreExplore and math.max(15, math.floor(remSec / 2))
            or (buildSpDenied and math.max(120, math.floor(remSec / 2)) or 30)
        local furnaceTargetUntil = nowTs + furnacePersistSec
        if resetStreakNow or (isPreExplore and (tonumber(persistedCooldowns["furnace"]) or 0) > furnaceTargetUntil) then
            setPersistedCooldown("furnace", furnaceTargetUntil)
            cooldowns["furnace"] = currentRound() + furnaceCdRounds
        else
            markCooldown("furnace", furnaceCdRounds, furnacePersistSec)
        end
        standbyWokenInSlice["furnace"] = true
        tracker._freshConstructionBusyLock = true
        if r then
            if busyOpts.silent == true then
                r.trace("furnace_post_upgrade_busy_lock", {
                    source = source or "upgrade_started_speedup_denied",
                    cooldownSec = remSec,
                    streak = streak or 1,
                    policyDenied = buildSpDenied,
                    guideSynced = syncGuideOnBuilder,
                    preExplore = isPreExplore,
                    round = currentRound(),
                })
            else
                r.trace("construction_busy_cooldown", {
                    source = source or "unknown",
                    cooldownSec = remSec,
                    streak = streak or 0,
                    policyDenied = buildSpDenied,
                    guideSynced = syncGuideOnBuilder,
                    preExplore = isPreExplore,
                    round = currentRound(),
                })
            end
        end
    end

    -- Wave 56.79 (Ops Wave 44 / ISS-ca2c20a3 + ISS-a715c8c2 + ISS-0f8fdb46) + Wave 56.86 (Ops Wave 51) + Wave 56.97 (Ops Wave 62):
    -- Persisted Quick-Queue busy locks (`troops_busy_until_ts`, `research_busy_until_ts`, `qq_daily_checked_until_ts`)
    -- with policy-aware consecutive busy-streak escalation and Stamina-First-Then-Long-Gather gate, 100% `rt.persist`!
    local function isTroopsBusyLocked()
        local untilTs = tonumber(nav.persistGet(rt, "troops_busy_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then return true end
            nav.persistDelete(rt, "troops_busy_until_ts")
        end
        return false
    end
    local function markTroopsBusy(r, source, customSec, busyOpts)
        busyOpts = busyOpts or {}
        local trainSpAllowed = r and type(r.canSpend) == "function"
            and select(1, r.canSpend("speedup.train", {
                edgeId = "edge:speedup.train->troop_power",
                context = "quick_troops",
            })) or false
        local trainSpDenied = (not trainSpAllowed) or (tracker.speedupsExhausted == true)
        local sched = trainSpDenied and w62.TROOPS_BUSY_SCHEDULE_DENIED or TROOPS_BUSY_SCHEDULE
        local schedSec, streak = advanceBusyStreak(r, "troops_busy_streak", sched, busyOpts.resetStreak == true)
        local sec = math.max(180, schedSec, tonumber(customSec) or 0)
        local targetUntil = os.time() + sec
        local prevUntil = tonumber(nav.persistGet(rt, "troops_busy_until_ts")) or 0
        if targetUntil > prevUntil then
            nav.persistSet(rt, "troops_busy_until_ts", targetUntil)
        end
        markCooldown("troops", math.max(90, math.floor(sec / 2)), sec)
        standbyWokenInSlice["troops"] = true
        if r then
            r.trace("troops_busy_cooldown", {
                source = source or "all_barracks_busy",
                cooldownSec = sec,
                streak = streak,
                policyDenied = trainSpDenied,
            })
        end
    end

    local function isResearchBusyLocked()
        local untilTs = tonumber(nav.persistGet(rt, "research_busy_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then return true end
            nav.persistDelete(rt, "research_busy_until_ts")
        end
        return false
    end
    local function isResearchPrereqLocked()
        local untilTs = tonumber(nav.persistGet(rt, "research_prereq_locked_until_ts_v2"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then return true end
            nav.persistDelete(rt, "research_prereq_locked_until_ts_v2")
        end
        return false
    end
    local function markResearchBusy(r, source, customSec, busyOpts)
        busyOpts = busyOpts or {}
        local resetFirst = (busyOpts.resetStreak == true) or (source == "research_started")
        local researchSpAllowed = r and type(r.canSpend) == "function"
            and select(1, r.canSpend("speedup.research", {
                edgeId = "edge:speedup.research->tech_research",
                context = "research",
            })) or false
        local researchSpDenied = (not researchSpAllowed) or (tracker.speedupsExhausted == true)
        local sched = researchSpDenied and w62.RESEARCH_BUSY_SCHEDULE_DENIED or RESEARCH_BUSY_SCHEDULE
        local schedSec, streak = advanceBusyStreak(r, "research_busy_streak", sched, resetFirst)
        local sec = math.max(210, schedSec, tonumber(customSec) or 0)
        local targetUntil = os.time() + sec
        local prevUntil = tonumber(nav.persistGet(rt, "research_busy_until_ts")) or 0
        if targetUntil > prevUntil then
            nav.persistSet(rt, "research_busy_until_ts", targetUntil)
        end
        markCooldown("research", math.max(105, math.floor(sec / 2)), sec)
        standbyWokenInSlice["research"] = true
        if r then
            r.trace("research_busy_cooldown", {
                source = source or "busy",
                cooldownSec = sec,
                streak = streak,
                policyDenied = researchSpDenied,
            })
        end
    end

    local function isQqDailyCooling()
        local untilTs = tonumber(nav.persistGet(rt, "qq_daily_checked_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then return true end
            nav.persistDelete(rt, "qq_daily_checked_until_ts")
        end
        return false
    end

    local function isIntelStaminaLow()
        local untilTs = tonumber(nav.persistGet(rt, "intel_stamina_low_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then return true end
            nav.persistDelete(rt, "intel_stamina_low_until_ts")
        end
        return false
    end

    local function isIntelEmptyLocked()
        local untilTs = tonumber(nav.persistGet(rt, "intel_empty_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then return true end
            nav.persistDelete(rt, "intel_empty_until_ts")
            tracker.intelEmptyUntilTs = nil
        end
        return false
    end

    local function isIntelMarchConfirmBlocked()
        local untilTs = tonumber(nav.persistGet(rt, "intel_march_confirm_blocked_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then return true end
            nav.persistDelete(rt, "intel_march_confirm_blocked_until_ts")
        end
        return false
    end

    local function isIntelClearedForGather()
        if not allowIntel or not isPolicyModuleEnabled(rt, "intel") then
            return true
        end
        if isEmptyLocked("intel") or isIntelEmptyLocked() or isIntelStaminaLow() or w62.isIntelUnwinnableLocked(rt) then
            return true
        end
        local clearedUntil = tonumber(nav.persistGet(rt, "intel_cleared_until_ts"))
        if type(clearedUntil) == "number" then
            if os.time() < clearedUntil then return true end
            nav.persistDelete(rt, "intel_cleared_until_ts")
        end
        return false
    end

    local function isGatherStaminaFirstEnabled(r)
        if r and type(r.getModuleParam) == "function" then
            local v = r.getModuleParam("world_gather", "prioritizeStaminaBeforeGather", true)
            if v == false then return false end
        end
        return true
    end

    local function shouldDeferGatherForStaminaTasks(r, worldUnlocked, wildernessLocked, marchQueueFullLocked)
        if not isGatherStaminaFirstEnabled(r) then
            return false, false
        end
        if not allowIntel or not isPolicyModuleEnabled(r, "intel") then
            return false, false
        end
        if not worldUnlocked or wildernessLocked or marchQueueFullLocked then
            return false, false
        end
        if isIntelClearedForGather() then
            return false, false
        end
        if w62.isIntelDeadlockWakeCooling(r) and not isReady("intel") then
            return false, false
        end
        -- Wave 56.101 + Wave 56.116 (Ops Wave 66 & 81): Same-slice gather unblock right after `intel` hit
        -- `march_deploy_confirm_blocked`, PLUS cross-slice gather unblock on sustained confirm-block (`streak >= 3`)
        -- so `world_gather` is never permanently starved across slices during repeated unrecognized confirm modals!
        if isIntelMarchConfirmBlocked() then
            local confirmStreak = tonumber(nav.persistGet(r or rt, "intel_march_confirm_blocked_streak")) or 0
            if tracker.intelRanThisSlice == true or confirmStreak >= 3 then
                return false, true
            end
        end
        return true, false
    end

    -- Wave 56.80 + Wave 56.83 + Wave 56.118 (Ops Wave 45, 48 & 83): When `world_gather` is ready & deferred because
    -- `intel_cleared_until_ts` is unset, NEVER let a stale generic `al_cd_intel` deadlock BOTH `intel` and `world_gather`
    -- — while strictly honoring `intel_empty_until_ts`, `intel_stamina_low_until_ts`, `intel_march_confirm_blocked_until_ts`,
    -- `intel_unwinnable_until_ts`, and `intel_deadlock_wake_cooldown_until_ts`!
    local function canWakeIntelForGatherDeferral(r)
        return allowIntel and isPolicyModuleEnabled(r, "intel")
            and not isEmptyLocked("intel")
            and not isIntelEmptyLocked()
            and not isPolicyCooldownActive(r, "intel")
            and not isIntelStaminaLow()
            and not isIntelMarchConfirmBlocked()
            and not w62.isIntelUnwinnableLocked(r)
            and not w62.isIntelDeadlockWakeCooling(r)
    end

    -- Wave 56.67 (Ops Wave 32 / ISS-7e6af9af EXPLORE_DEFEAT_CHURN & IDLE_REWARD_OVERCLAIM):
    -- Tiered exponential explore defeat backoff persisted exclusively in `rt.persist` (ZERO `_G.GM_*` globals!):
    -- streak 1->5m, 2->15m, 3->30m, 4->1h, 5->2h, 6+->4h; resets to 0 on victory and steps down on real hero power growth!
    local EXPLORE_DEFEAT_BACKOFF_SCHEDULE = { 300, 900, 1800, 3600, 7200, 14400 }
    local exploreDefeatCooldownRounds = tonumber(opts.exploreDefeatCooldownRounds) or 200
    local guideDefeatCooldownRounds = tonumber(opts.guideDefeatCooldownRounds) or math.max(guideCooldownRounds, 120)
    local exploreDefeatCooldownSec = opts.exploreDefeatCooldownSec ~= nil
        and tonumber(opts.exploreDefeatCooldownSec)
        or 300
    local function isExploreDefeatLocked()
        local untilTs = tonumber(nav.persistGet(rt, "explore_defeat_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then
                return true
            end
            nav.persistDelete(rt, "explore_defeat_until_ts")
            nav.persistDelete(rt, "post_defeat_hero_checked_ts")
        end
        return false
    end
    local function isExploreChestReady()
        local emptyUntil = tonumber(nav.persistGet(rt, "explore_chest_empty_until_ts")) or 0
        if emptyUntil > os.time() then
            return false
        elseif emptyUntil > 0 then
            nav.persistDelete(rt, "explore_chest_empty_until_ts")
        end
        local _, _, chestCdSec = modExplore.readExplorePolicy(rt)
        local lastTs = tonumber(nav.persistGet(rt, "explore_last_chest_ts")) or 0
        if lastTs <= 0 then return true end
        return (os.time() - lastTs) >= chestCdSec
    end
    local function armPostDefeatHeroCheck(r)
        -- Wave 56.17 (ISS-998ad7e7 / ISS-c53b2d75) + Wave 56.99 (Ops Wave 64): NEVER bypass an active `hero`
        -- empty-visit backoff lock, NEVER re-arm `postDefeatHeroCheck` across slice restarts for an explore defeat
        -- already checked, and ONLY arm when `isReady("hero_recruit")` (so a recruit key/free pull may exist)
        -- instead of forcing a guaranteed `hero_all_capped_or_empty` visit when recruit is cooling!
        if isEmptyLocked("hero") then
            return false
        end
        local defeatTs = tonumber(nav.persistGet(r or rt, "explore_defeat_until_ts"))
        local checkedTs = tonumber(nav.persistGet(r or rt, "post_defeat_hero_checked_ts"))
        if defeatTs ~= nil and checkedTs == defeatTs then
            return false
        end
        if not isReady("hero_recruit") then
            if type(defeatTs) == "number" then
                nav.persistSet(r or rt, "post_defeat_hero_checked_ts", defeatTs)
            end
            tracker.postDefeatHeroCheck = false
            local tr = r or rt
            if tr and type(tr.trace) == "function" then
                tr.trace("post_defeat_hero_check_skipped", {
                    reason = "hero_recruit_cooling",
                    source = r and "arm" or "restore",
                })
            end
            return false
        end
        clearCooldown("hero")
        tracker.postDefeatHeroCheck = true
        return true
    end
    local function isGuideExploreBlocked()
        local untilTs = tonumber(nav.persistGet(rt, "guide_explore_blocked_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then
                return true
            end
            nav.persistDelete(rt, "guide_explore_blocked_until_ts")
        end
        if isExploreDefeatLocked() and w62.isGuideQuestNeedsExplore() then
            return true
        end
        return false
    end
    local restoredDefeatCooldown = false
    if exploreDefeatCooldownSec > 0 and isExploreDefeatLocked() then
        local defeatUntil = tonumber(nav.persistGet(rt, "explore_defeat_until_ts")) or os.time()
        local remSec = math.max(1, defeatUntil - os.time())
        markCooldown("explore", math.max(exploreDefeatCooldownRounds, math.floor(remSec / 2)), remSec)
        if isGuideExploreBlocked() or w62.isGuideQuestNeedsExplore() then
            local prevGuideUntil = tonumber(nav.persistGet(rt, "guide_explore_blocked_until_ts")) or 0
            if defeatUntil > prevGuideUntil then
                nav.persistSet(rt, "guide_explore_blocked_until_ts", defeatUntil)
            end
            markCooldown("guide", math.max(guideDefeatCooldownRounds, math.floor(remSec / 2)), remSec)
            w61.restoredDefeatGuideSynced = true
        end
        armPostDefeatHeroCheck()
        restoredDefeatCooldown = true
    end
    local function clearExploreDefeatCooldown(reason)
        nav.persistDelete(rt, "explore_defeat_until_ts")
        nav.persistDelete(rt, "explore_defeat_upgrade_pts")
        nav.persistDelete(rt, "guide_explore_blocked_until_ts")
        nav.persistDelete(rt, "post_defeat_hero_checked_ts")
        tracker.postDefeatHeroCheck = false
        -- Wave 56.107 (Ops Wave 72 / mumu1 explore F:2 fix): ONLY reset `explore_defeat_streak` on genuine
        -- `"victory"` (or `reason == nil`). On `"hero_upgraded"` unlock, KEEP `explore_defeat_streak` intact so if
        -- the retry still loses it returns to the full backoff tier instead of dropping 7->3->4 (3600s)!
        if reason == "victory" or reason == nil then
            nav.persistDelete(rt, "explore_defeat_streak")
            w62.clearGuideQuestNeedsExplore(rt)
        end
    end
    local function recordExploreDefeat(r, source)
        nav.persistDelete(r, "explore_defeat_upgrade_pts")
        local defeatStreak = (tonumber(nav.persistGet(r, "explore_defeat_streak")) or 0) + 1
        nav.persistSet(r, "explore_defeat_streak", defeatStreak)
        local schedSec = EXPLORE_DEFEAT_BACKOFF_SCHEDULE[math.min(defeatStreak, #EXPLORE_DEFEAT_BACKOFF_SCHEDULE)]
        local cdSec = (exploreDefeatCooldownSec > 0) and math.max(exploreDefeatCooldownSec, schedSec) or 0
        local targetUntil = cdSec > 0 and (os.time() + cdSec) or 0
        local curUntil = tonumber(nav.persistGet(r, "explore_defeat_until_ts")) or 0
        if targetUntil > curUntil then
            nav.persistSet(r, "explore_defeat_until_ts", targetUntil)
            curUntil = targetUntil
        end
        local remSec = isExploreDefeatLocked()
            and math.max(1, curUntil - os.time())
            or cdSec
        markCooldown("explore", math.max(exploreDefeatCooldownRounds, math.floor(remSec / 2)), remSec)
        local guideSynced = false
        -- Wave 56.114 (Ops Wave 79 / mumu2:ISS-4b70ee97): When `follow_guide` hands off directly into
        -- `exploration_battle` (`guide_explore_hook` / `guide_explore_hook_post_interrupt`) and loses, ALWAYS
        -- re-sync `guide_explore_blocked_until_ts` + `guide_quest_needs_explore_until_ts` even if a prior 4h TTL expired!
        local fromGuideHook = (source == "guide_explore_hook" or source == "guide_explore_hook_post_interrupt")
        if (fromGuideHook or isGuideExploreBlocked() or w62.isGuideQuestNeedsExplore())
            and not (r and hasVisibleClaimableQuestReward(r)) then
            local prevGuideUntil = tonumber(nav.persistGet(r, "guide_explore_blocked_until_ts")) or 0
            if curUntil > prevGuideUntil then
                nav.persistSet(r, "guide_explore_blocked_until_ts", curUntil)
            end
            if fromGuideHook then
                local prevNeedExploreUntil = tonumber(nav.persistGet(r, "guide_quest_needs_explore_until_ts")) or 0
                local targetNeedExploreUntil = math.max(curUntil, os.time() + w62.GUIDE_QUEST_NEEDS_EXPLORE_TTL_SEC)
                if targetNeedExploreUntil > prevNeedExploreUntil then
                    nav.persistSet(r, "guide_quest_needs_explore_until_ts", targetNeedExploreUntil)
                end
            end
            markCooldown("guide", math.max(guideDefeatCooldownRounds, math.floor(remSec / 2)), remSec)
            guideSynced = true
        end
        armPostDefeatHeroCheck(r)
        summary.exploreDefeats = (summary.exploreDefeats or 0) + 1
        tracker.exploreDefeated = false
        tracker.inExploreCombat = false
        r.trace("explore_defeat_cooldown", {
            source = source or "unknown",
            cooldownRounds = math.max(exploreDefeatCooldownRounds, math.floor(remSec / 2)),
            guideCooldownRounds = guideSynced and math.max(guideDefeatCooldownRounds, math.floor(remSec / 2)) or guideDefeatCooldownRounds,
            guideSynced = guideSynced,
            guideCooldownSec = guideSynced and remSec or 0,
            cooldownSec = remSec,
            defeatStreak = defeatStreak,
            defeats = summary.exploreDefeats,
            round = currentRound(),
        })
    end
    w62.processHeroExploreDefeatProgress = function(r)
        local curLvl = summary.heroLevelUps or 0
        local curStar = summary.heroStarUps or 0
        local curSkill = summary.heroSkillUps or 0
        local curGear = summary.heroGearUpgrades or 0
        local deltaLvl = math.max(0, curLvl - (tracker._lastExploreUnlockHeroLvl or 0))
        local deltaStar = math.max(0, curStar - (tracker._lastExploreUnlockHeroStar or 0))
        local deltaSkill = math.max(0, curSkill - (tracker._lastExploreUnlockHeroSkill or 0))
        local deltaGear = math.max(0, curGear - (tracker._lastExploreUnlockHeroGear or 0))
        local deltaPts = deltaStar * 3 + deltaGear * 3 + deltaSkill * 2 + deltaLvl * 1
        if deltaPts <= 0 then
            return
        end
        tracker._lastExploreUnlockHeroLvl = curLvl
        tracker._lastExploreUnlockHeroStar = curStar
        tracker._lastExploreUnlockHeroSkill = curSkill
        tracker._lastExploreUnlockHeroGear = curGear
        local heroUpgradesNow = curLvl + curStar + curSkill + curGear
        tracker._lastExploreUnlockHeroUpgrades = heroUpgradesNow
        local defeatUntil = tonumber(nav.persistGet(r, "explore_defeat_until_ts"))
        if type(defeatUntil) == "number" and os.time() < defeatUntil then
            local curStreak = tonumber(nav.persistGet(r, "explore_defeat_streak")) or 1
            local requiredPts = w62.getExploreDefeatRequiredUpgradePts(curStreak)
            local prevPts = tonumber(nav.persistGet(r, "explore_defeat_upgrade_pts")) or 0
            local accumPts = prevPts + deltaPts
            if accumPts < requiredPts then
                nav.persistSet(r, "explore_defeat_upgrade_pts", accumPts)
                r.trace("explore_defeat_upgrade_progress", {
                    deltaPts = deltaPts,
                    accumPts = accumPts,
                    requiredPts = requiredPts,
                    defeatStreak = curStreak,
                    remainingSec = math.max(1, math.floor(defeatUntil - os.time())),
                })
            else
                clearExploreDefeatCooldown("hero_upgraded")
                clearCooldown("explore")
                r.trace("explore_defeat_cooldown_cleared", {
                    reason = "hero_upgraded",
                    upgrades = heroUpgradesNow,
                    deltaPts = deltaPts,
                    accumPts = accumPts,
                    requiredPts = requiredPts,
                    defeatStreak = curStreak,
                })
            end
        end
    end

    local function markEmptyBackoff(key, baseRounds, baseSec, customSchedule)
        local isPreExploreBounded = (tracker.preExploreEarlyGame == true)
            and (key == "guide" or key == "furnace")
        local streak = (tonumber(emptyStreak[key]) or 0) + 1
        setEmptyStreak(key, streak)
        local sched = isPreExploreBounded
            and w62.PRE_EXPLORE_EMPTY_BACKOFF_SCHEDULE
            or (customSchedule or EMPTY_BACKOFF_SCHEDULE[key])
        local sec = tonumber(baseSec) or 300
        if sched and #sched > 0 then
            sec = sched[math.min(streak, #sched)]
        elseif streak >= 3 then
            sec = math.min(1800, sec * 4)
        elseif streak == 2 then
            sec = math.min(1800, sec * 2)
        end
        if isPreExploreBounded then
            sec = math.min(sec, w62.PRE_EXPLORE_EMPTY_BACKOFF_MAX_SEC)
        end
        local rounds = isPreExploreBounded
            and math.max(15, math.floor(sec / 2))
            or math.max(tonumber(baseRounds) or 120, math.floor(sec / 2))
        local nextEmptyTs = os.time() + sec
        if isPreExploreBounded then
            cooldowns[key] = currentRound() + rounds
            if persistCooldowns then
                setPersistedCooldown(key, nextEmptyTs)
            end
        else
            markCooldown(key, rounds, sec)
        end
        setEmptyUntil(key, nextEmptyTs)
        if key == "intel" then
            local prevPersist = tonumber(nav.persistGet(rt, "intel_empty_until_ts")) or 0
            local targetPersist = math.max(prevPersist, nextEmptyTs)
            nav.persistSet(rt, "intel_empty_until_ts", targetPersist)
            tracker.intelEmptyUntilTs = targetPersist
        end
        return sec, streak
    end

    -- Register composable functional micro-flows all returning to autoloop_hub
    local sVipEnter = modDaily.registerVipFlow(rt, tracker, anchors, {
        prefix = "loop_vip",
        nextState = hubState,
        summary = summary,
        onClaimed = function(r, stats)
            local cdSec = 14400
            nav.persistSet(r, "vip_daily_claimed_until_ts", os.time() + cdSec)
            clearEmptyLock("vip", true)
            markCooldown("vip", math.floor(cdSec / 2), cdSec)
            r.trace("vip_daily_claimed_cooldown", {
                cooldownSec = cdSec,
                claimed = type(stats) == "table" and stats.claimed or 1,
                pointsClaimed = type(stats) == "table" and stats.pointsClaimed == true or false,
                freeChestClaimed = type(stats) == "table" and stats.freeChestClaimed == true or false,
            })
        end,
        onEmptyVisit = function(r, reason)
            local sec, streak = markEmptyBackoff("vip", 1800, 3600)
            r.trace("vip_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
        end,
    })

    local sMailEnter = modDaily.registerMailFlow(rt, tracker, anchors, {
        prefix = "loop_mail",
        onEmptyVisit = function(r, reason)
            local sec, streak = markEmptyBackoff("mail", 300, 600)
            r.trace("mail_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sCheckinEnter = modDaily.registerCheckinFlow(rt, tracker, anchors, {
        prefix = "loop_checkin",
        onEmptyVisit = function(r, reason)
            local sec, streak = markEmptyBackoff("checkin", 1800, 3600, { 1800, 3600, 7200 })
            r.trace("checkin_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sAllianceEnter = modAlliance.registerAllianceFlow(rt, tracker, anchors, {
        prefix = "loop_alliance",
        autoJoinOpen = opts.autoJoinAlliance ~= false,
        onEmptyVisit = function(r, reason)
            local sec, streak = markEmptyBackoff("alliance", 180, 360)
            r.trace("alliance_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
        end,
        onGatedStandby = function(r, cdSec, reason)
            local sec, streak = w62.advanceAllianceGatedStandbyCooldown(r, cdSec)
            markCooldown("alliance", math.max(900, math.floor(sec / 2)), sec)
            r.trace("alliance_gated_standby_cooldown", {
                reason = reason or "gated_standby",
                cooldownSec = sec,
                streak = streak,
            })
            return sec, streak
        end,
        nextState = hubState,
        summary = summary,
    })

    local sEventsEnter = modDaily.registerEventsFlow(rt, tracker, anchors, {
        prefix = "loop_events",
        onEmptyVisit = function(r, reason, minEmptySec)
            local baseEmpty = math.max(3600, tonumber(minEmptySec) or 3600)
            local sched = { baseEmpty, math.max(5400, math.floor(baseEmpty * 1.5)), math.max(7200, baseEmpty * 2) }
            local sec, streak = markEmptyBackoff("events", math.max(1800, math.floor(baseEmpty / 2)), baseEmpty, sched)
            -- Wave 56.77 (ISS-bac21c24 / hsqsl#87): Couple `ranked_events` so it NEVER re-enters the exact same
            -- paid-only/empty Regular Events Hub 5 minutes after `regular_events` backed off!
            local targetUntil = os.time() + sec
            markCooldown("ranked_events", math.max(1800, math.floor(sec / 2)), sec)
            if targetUntil > (tonumber(emptyUntilTs["ranked_events"]) or 0) then
                setEmptyUntil("ranked_events", targetUntil)
            end
            r.trace("events_empty_visit_backoff", {
                reason = reason or "empty",
                cooldownSec = sec,
                streak = streak,
                coupledRankedEvents = true,
            })
            return sec, streak
        end,
        onClaimed = function(r, claimedCount, checkCdSec)
            local cdSec = math.max(1800, tonumber(checkCdSec) or resolvePolicyCooldownSec(r, "events", 1800))
            clearEmptyLock("events", true)
            markCooldown("events", math.max(900, math.floor(cdSec / 2)), cdSec)
            r.trace("events_claimed_backoff_reset", { claimed = claimedCount or 0, cooldownSec = cdSec })
        end,
        shouldYieldForSliceBudget = function(r)
            if not w61.sliceEventsBudgetEnabled then
                return false
            end
            return w61.shouldYieldMidFlow(r, 72, 4.0)
        end,
        onSliceBudgetYield = function(r, reason, claimedCount)
            standbyWokenInSlice["events"] = true
            if (claimedCount or 0) == 0 then
                clearCooldown("events")
                markCooldown("events", 15, 45)
                if r then
                    r.trace("events_slice_budget_cooldown", {
                        reason = reason or "events_slice_budget_yield",
                        cooldownSec = 45,
                    })
                end
            end
        end,
        nextState = hubState,
        summary = summary,
    })

    local sHarvestFeastEnter = modDaily.registerHarvestFeastFlow(rt, tracker, anchors, {
        prefix = "loop_harvest_feast",
        nextState = hubState,
        summary = summary,
    })

    local sRedPacketEnter = modDaily.registerRedPacketFlow(rt, tracker, anchors, {
        prefix = "loop_red_packet",
        onEmptyVisit = function(r, reason)
            local sec, streak = markEmptyBackoff("red_packet", 300, 600)
            r.trace("red_packet_empty_visit_backoff", {
                reason = reason or "empty",
                cooldownSec = sec,
                streak = streak,
            })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sIntelEnter = modIntel.registerFlow(rt, tracker, anchors, {
        prefix = "loop_intel",
        maxTasks = tonumber(opts.maxIntelTasks) or 6,
        marchConfirmBlockedSchedule = w62.INTEL_MARCH_CONFIRM_BLOCKED_SCHEDULE,
        unwinnableSchedule = w62.INTEL_UNWINNABLE_SCHEDULE,
        shouldYieldForSliceBudget = function(r)
            if not w61.sliceIntelBudgetEnabled then
                return false
            end
            -- Wave 56.118 (Ops Wave 83 / mumu2:ISS-8023b03c): Yield at `50s` hard cutoff / `9.0` pace rounds
            -- so slow 720p `loop_intel_exit` (`<` + `hud_city_btn` + 5-tick cloud return ~18-26s) ALWAYS finishes cleanly!
            return w61.shouldYieldMidFlow(r, 50, 9.0)
        end,
        onEmptyVisit = function(r, reason)
            local sec, streak = markEmptyBackoff("intel", 750, 1500)
            if reason == "intel_all_claimed" then
                local minAllClaimedUntil = os.time() + 7200
                if minAllClaimedUntil > (tonumber(emptyUntilTs["intel"]) or 0) then
                    setEmptyUntil("intel", minAllClaimedUntil)
                end
                local curPersist = tonumber(nav.persistGet(r, "intel_empty_until_ts")) or 0
                if minAllClaimedUntil > curPersist then
                    nav.persistSet(r, "intel_empty_until_ts", minAllClaimedUntil)
                    tracker.intelEmptyUntilTs = minAllClaimedUntil
                end
                -- Wave 56.104 (Ops Wave 69): Sync `al_cd_intel` to the full 7200s `intel_all_claimed` lock so
                -- `autoloop_cooldowns_restored` matches `intel_empty_until_ts` cleanly instead of reporting 1500s.
                markCooldown("intel", 3600, 7200)
                sec = math.max(sec, 7200)
            end
            local alCdRem = persistCooldowns
                and math.max(0, (tonumber(persistedCooldowns["intel"]) or 0) - os.time())
                or 0
            r.trace("intel_empty_visit_backoff", {
                reason = reason or "empty",
                cooldownSec = sec,
                alCdSec = alCdRem,
                alCdSynced = (alCdRem >= 7000),
                streak = streak,
            })
            -- Wave 56.7/56.9 (ISS-19123920 / ISS-33938588): Escalating cross-slice coupled backoff (300s -> 900s -> 1800s)
            -- when Intel exits empty right after `follow_guide` handed off a Lighthouse quest (`完成3项情报 (2/3)`).
            local handoffTs = tonumber(nav.persistGet(r, "guide_intel_handoff_ts"))
            if type(handoffTs) == "number" and (os.time() - handoffTs) <= 90 then
                nav.persistDelete(r, "guide_intel_handoff_ts")
                local gSec, gStreak = markEmptyBackoff("guide", 150, 300)
                r.trace("guide_intel_empty_backoff", { reason = "intel_empty_after_handoff", cooldownSec = gSec, streak = gStreak })
            end
        end,
        onQueueFull = function(r, sec, reason)
            -- Wave 56.76 + Wave 56.80 + Wave 56.100 + Wave 56.101 + Wave 56.104 (Ops Wave 65/66/69):
            -- Unified cross-module `march_queue_full` streak synced across BOTH `intel_march_queue_full_streak` AND
            -- `gather_queue_full_streak` (`900->1200->1500->1800->2400s`), aligned to `lockUntil`, returning `(cdSec, streak)`
            -- so alternating `intel` <-> `world_gather` full checks never restart each other at streak=1!
            local prevIntel = tonumber(nav.persistGet(r, "intel_march_queue_full_streak")) or 0
            local prevGather = tonumber(nav.persistGet(r, "gather_queue_full_streak")) or 0
            local streak = math.max(prevIntel, prevGather) + 1
            nav.persistSet(r, "intel_march_queue_full_streak", streak)
            nav.persistSet(r, "gather_queue_full_streak", streak)
            local sched = w62.INTEL_MARCH_QUEUE_FULL_SCHEDULE
            local schedSec = sched[math.min(streak, #sched)] or 900
            local cdSec = math.max(480, schedSec, tonumber(sec) or 0, resolvePolicyCooldownSec(r, "gather", 480))
            local targetUntil = os.time() + cdSec
            local prevUntil = tonumber(nav.persistGet(r, "march_queue_full_until_ts")) or 0
            local lockUntil = math.max(targetUntil, prevUntil)
            if lockUntil > prevUntil then
                nav.persistSet(r, "march_queue_full_until_ts", lockUntil)
            end
            cooldowns["intel"] = currentRound() + math.max(240, math.floor(cdSec / 2))
            if persistCooldowns then
                setPersistedCooldown("intel", lockUntil)
            end
            markCooldown("gather", math.max(240, math.floor(cdSec / 2)), cdSec)
            local handoffTs = tonumber(nav.persistGet(r, "guide_intel_handoff_ts"))
            if type(handoffTs) == "number" and (os.time() - handoffTs) <= 90 then
                nav.persistDelete(r, "guide_intel_handoff_ts")
                markCooldown("guide", math.max(120, math.floor(math.min(cdSec, 480) / 2)), math.min(cdSec, 480))
            end
            r.trace("intel_march_queue_full_cooldown", {
                reason = reason or "march_queue_full",
                cooldownSec = cdSec,
                streak = streak,
            })
            return cdSec, streak
        end,
        onFinish = function(r, reason, meta)
            if type(meta) ~= "table" then return end
            if (meta.dispatched or 0) > 0 or (meta.claimed or 0) > 0 then
                nav.persistDelete(r, "intel_march_queue_full_streak")
                nav.persistDelete(r, "gather_queue_full_streak")
            end
            if meta.allPinsCleared or meta.staminaLow or meta.onlyUnwinnablePins or meta.featureAbsent
                or (reason ~= "intel_exit_blocked" and reason ~= "intel_exit_timeout"
                    and ((meta.dispatched or 0) > 0 or (meta.claimed or 0) > 0)) then
                w62.resetIntelDeadlockWakeState(r)
            end
            -- Wave 56.118 (Ops Wave 83 / mumu2:ISS-8023b03c): When Intel Map only contains unwinnable bosses
            -- (`本次出征胜算较低`), sync escalating `intel_unwinnable_until_ts` + `intel_cleared_until_ts` + `al_cd_intel`
            -- (`1800 -> 3600 -> 7200s`) so `world_gather` immediately unlocks and `intel` never loops!
            if reason == "intel_only_unwinnable_pins" or meta.onlyUnwinnablePins then
                local streak = tonumber(meta.unwinnableStreak)
                    or tonumber(nav.persistGet(r, "intel_unwinnable_streak")) or 1
                local sched = w62.INTEL_UNWINNABLE_SCHEDULE
                local cdSec = tonumber(meta.unwinnableCooldownSec)
                    or (sched[math.min(math.max(1, streak), #sched)] or 1800)
                local lockUntil = os.time() + cdSec
                nav.persistSet(r, "intel_unwinnable_until_ts", lockUntil)
                local curCleared = tonumber(nav.persistGet(r, "intel_cleared_until_ts")) or 0
                if lockUntil > curCleared then
                    nav.persistSet(r, "intel_cleared_until_ts", lockUntil)
                end
                markCooldown("intel", math.max(900, math.floor(cdSec / 2)), cdSec)
                if persistCooldowns then
                    setPersistedCooldown("intel", lockUntil)
                end
                standbyWokenInSlice["intel"] = true
                r.trace("intel_unwinnable_cooldown", {
                    cooldownSec = cdSec,
                    streak = streak,
                    skipped = meta.unwinnableSkipped or 0,
                    claimed = meta.claimed or 0,
                    dispatched = meta.dispatched or 0,
                })
                return
            end
            -- Wave 56.98 (Ops Wave 63 / ISS-0bfb3b36) + Wave 56.101 (Ops Wave 66 / mumu2 ISS-f480eae4):
            -- Sync escalating confirm-block backoff (`240->480->720->900s`) when `出征` pops a 2-button
            -- confirmation modal (`modal_exit_game_cancel_orange`, e.g. low troop power while March #1 is out)
            -- without faking `staminaLow` or `allPinsCleared`; also briefly cool `guide` after handoff.
            if reason == "march_deploy_confirm_blocked" or meta.marchDeployBlocked then
                local streak = tonumber(meta.marchDeployBlockedStreak)
                    or tonumber(nav.persistGet(r, "intel_march_confirm_blocked_streak")) or 1
                local sched = w62.INTEL_MARCH_CONFIRM_BLOCKED_SCHEDULE
                local cdSec = tonumber(meta.marchDeployBlockedCooldownSec)
                    or (sched[math.min(math.max(1, streak), #sched)] or 240)
                local blockedUntil = os.time() + cdSec
                tracker.lastIntelConfirmBlockedSec = cdSec
                nav.persistSet(r, "intel_march_confirm_blocked_until_ts", blockedUntil)
                markCooldown("intel", math.max(120, math.floor(cdSec / 2)), cdSec)
                if persistCooldowns then
                    setPersistedCooldown("intel", blockedUntil)
                end
                local handoffTs = tonumber(nav.persistGet(r, "guide_intel_handoff_ts"))
                if type(handoffTs) == "number" and (os.time() - handoffTs) <= 90 then
                    nav.persistDelete(r, "guide_intel_handoff_ts")
                    markCooldown("guide", 90, 180)
                end
                r.trace("intel_march_deploy_confirm_cooldown", {
                    cooldownSec = cdSec,
                    streak = streak,
                    dispatched = meta.dispatched or 0,
                    claimed = meta.claimed or 0,
                })
                return
            end
            -- Wave 56.99 (Ops Wave 64 / mumu2_20261209_160010_ea8a): Persistent `hud_world_btn` occlusion on City HUD
            -- exits as non-empty `world_switch_busy` with a short bounded 60s cooldown (NO 1500s empty-visit backoff!).
            if reason == "world_switch_busy" then
                local cdSec = 60
                cooldowns["intel"] = currentRound() + 30
                if persistCooldowns then
                    setPersistedCooldown("intel", os.time() + cdSec)
                end
                r.trace("intel_world_switch_busy_cooldown", { cooldownSec = cdSec })
                return
            end
            -- Wave 56.124 (Ops Wave 89 / mumu2:ISS-8f1c30ea): When the only visible Intel march pin is still inside
            -- the <60s in-flight grace window, apply a short 65s cooldown (NO 1500s empty backoff, NO 7200s cleared lock,
            -- NO premature unwinnable penalty) so the next slice verifies whether the march cleared or failed!
            if reason == "intel_march_inflight_wait" then
                local cdSec = 65
                standbyWokenInSlice["intel"] = true
                cooldowns["intel"] = currentRound() + 30
                if persistCooldowns then
                    setPersistedCooldown("intel", os.time() + cdSec)
                end
                r.trace("intel_march_inflight_wait_cooldown", { cooldownSec = cdSec })
                return
            end
            -- Wave 56.108 (Ops Wave 73): Mid-flow slice-budget yield after >= 1 pin dispatched/claimed exits cleanly
            -- to City HUD WITHOUT setting `intel_empty_until_ts`/`intel_cleared_until_ts`, using a short 45s cooldown
            -- so the next slice finishes remaining pins cleanly from City HUD!
            if reason == "intel_slice_budget_yield" then
                standbyWokenInSlice["intel"] = true
                nav.persistDelete(r, "intel_march_confirm_blocked_until_ts")
                nav.persistDelete(r, "intel_march_confirm_blocked_streak")
                tracker.lastIntelConfirmBlockedSec = 0
                nav.persistDelete(r, "intel_empty_until_ts")
                nav.persistDelete(r, "intel_cleared_until_ts")
                tracker.intelEmptyUntilTs = nil
                clearEmptyLock("intel", true)
                clearCooldown("intel")
                markCooldown("intel", 15, 45)
                r.trace("intel_slice_budget_cooldown", {
                    reason = reason,
                    cooldownSec = 45,
                    dispatched = meta.dispatched or 0,
                    claimed = meta.claimed or 0,
                })
                return
            end
            nav.persistDelete(r, "intel_march_confirm_blocked_until_ts")
            tracker.lastIntelConfirmBlockedSec = 0
            if meta.allPinsCleared or meta.staminaLow or meta.hasMorePotential
                or (not meta.marchQueueFull and reason ~= "wilderness_locked"
                    and reason ~= "intel_exit_blocked" and reason ~= "intel_exit_timeout"
                    and ((meta.claimed or 0) > 0 or (meta.dispatched or 0) > 0)) then
                nav.persistDelete(r, "intel_march_confirm_blocked_streak")
            end
            -- Wave 56.79 (ISS-0f8fdb46 / hsqsl#99): If Intel hit `maxTasks` with MORE stamina tasks potentially
            -- remaining (NOT all pins cleared, NOT stamina low, NOT march queue full), keep `world_gather` deferred
            -- and shorten `intel`'s cooldown so it drains ALL remaining stamina tasks BEFORE long gather dispatches!
            if meta.hasMorePotential then
                nav.persistDelete(r, "intel_cleared_until_ts")
                clearCooldown("intel")
                r.trace("intel_more_stamina_tasks_pending", {
                    claimed = meta.claimed or 0,
                    dispatched = meta.dispatched or 0,
                })
            elseif meta.allPinsCleared or meta.staminaLow or meta.featureAbsent then
                -- Stamina tasks are now genuinely cleared/depleted/absent -> unlock `world_gather` immediately!
                local isVerifiedEmpty = meta.allPinsCleared and (meta.claimed or 0) == 0 and (meta.dispatched or 0) == 0
                local ttl = meta.featureAbsent and 3600
                    or (meta.staminaLow and 1800 or (isVerifiedEmpty and 7200 or 1500))
                local curCleared = tonumber(nav.persistGet(r, "intel_cleared_until_ts")) or 0
                if (os.time() + ttl) > curCleared then
                    nav.persistSet(r, "intel_cleared_until_ts", os.time() + ttl)
                end
            end
        end,
        nextState = hubState,
        summary = summary,
    })

    local sMissionsEnter = modDaily.registerMissionsFlow(rt, tracker, anchors, {
        prefix = "loop_missions",
        maxMissionClaims = tonumber(opts.maxMissionClaims) or 10,
        onEmptyVisit = function(r, reason)
            local sec, streak = markEmptyBackoff("missions", 900, 1800)
            r.trace("missions_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
            return sec, streak
        end,
        nextState = hubState,
        summary = summary,
    })

    local sHeroEnter = modHero.registerFlow(rt, tracker, anchors, {
        prefix = "loop_hero",
        recruitOnly = false,
        maxFreeRecruits = tonumber(opts.maxFreeRecruits) or 3,
        heroRecruitCooldownRounds = tonumber(opts.heroRecruitCooldownRounds) or 15,
        isRecruitCooling = function()
            return not isReady("hero_recruit")
        end,
        onRecruitEmpty = function(r, cdSec)
            local ttl = tonumber(cdSec) or resolvePolicyCooldownSec(r or rt, "hero_recruit", PERSIST_TTL_SEC.hero_recruit)
            markCooldown("hero_recruit", tonumber(opts.heroRecruitCooldownRounds) or 15, ttl)
        end,
        onEmptyVisit = function(r, reason)
            -- Wave 56.52 (ISS-65ea3ca7 / ISS-0f1f8d75 / ISS-1893659e): Escalate empty/capped hero visits (`900->1800->3600s`)
            -- after top-card inspection so genuinely XP/key-capped heroes never trigger MODULE_ZERO_YIELD loops!
            local sec, streak = markEmptyBackoff("hero", 600, 1200, { 900, 1800, 3600 })
            tracker.postDefeatHeroCheck = false
            local defeatTs = tonumber(nav.persistGet(r, "explore_defeat_until_ts"))
            if type(defeatTs) == "number" then
                nav.persistSet(r, "post_defeat_hero_checked_ts", defeatTs)
            end
            r.trace("hero_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
        end,
        shouldYieldForSliceBudget = function(r)
            if not w61.sliceHeroBudgetEnabled then
                return false
            end
            return w61.shouldYieldMidFlow(r, 72, 4.5)
        end,
        onSliceBudgetYield = function(r, reason, stats)
            standbyWokenInSlice["hero"] = true
            clearCooldown("hero")
            markCooldown("hero", 15, 45)
            if r then
                r.trace("hero_slice_budget_cooldown", {
                    reason = reason or "hero_slice_budget_yield",
                    cooldownSec = 45,
                    wasEmpty = (type(stats) == "table" and stats.wasEmpty == true) or false,
                })
            end
        end,
        onFinish = function(r, stats)
            if tracker._heroFromGuideHandoff then
                tracker._heroFromGuideHandoff = false
                if type(stats) == "table" and not stats.wasEmpty and not stats.yieldedForBudget then
                    nav.persistDelete(r, "guide_hero_handoff_empty_until_ts")
                    clearEmptyLock("guide", true)
                    clearCooldown("guide")
                    clearPolicyCooldown(r, "guide")
                    r.trace("hero_progress_wakes_guide", {
                        levelUps = stats.totalLevelUps or 0,
                        freeRecruits = stats.freeRecruits or 0,
                        keyRecruits = stats.keyRecruits or 0,
                        starUps = stats.totalStarUps or 0,
                        skillUps = stats.totalSkillUps or 0,
                    })
                elseif type(stats) == "table" and stats.wasEmpty and not stats.yieldedForBudget then
                    nav.persistSet(r, "guide_hero_handoff_empty_until_ts", os.time() + 600)
                    local gSec, gStreak = markEmptyBackoff("guide", 150, 300, { 300, 600, 1200 })
                    if type(r.markModuleCondition) == "function" then
                        r.markModuleCondition("guide_progression", "empty_backoff", { cooldownSec = gSec })
                    end
                    nav.persistSet(r, "guide_last_empty_reason", "hero_handoff_empty")
                    r.trace("guide_hero_handoff_empty_backoff", {
                        cooldownSec = gSec,
                        streak = gStreak,
                        heroEmptyCooldownSec = 600,
                    })
                end
            end
        end,
        nextState = hubState,
        summary = summary,
    })

    local sHeroEquipEnter = modHeroEquip.registerHeroEquipFlow(rt, tracker, anchors, {
        prefix = "loop_hero_equip",
        onDone = function(r, reason, _drillAssigned, _gearActions, cdSec)
            local ttl = tonumber(cdSec) or 10800
            local cdRounds = math.max(900, math.floor(ttl / 2))
            markCooldown("hero_equip", cdRounds, ttl)
            setEmptyUntil("hero_equip", os.time() + ttl)
            r.trace("hero_equip_cooldown_set", { reason = reason, cooldownSec = ttl })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sRankedEventsEnter = modRankedEvents.registerRankedEventsFlow(rt, tracker, anchors, {
        prefix = "loop_ranked_events",
        onDone = function(r, reason)
            markCooldown("ranked_events", 1200, 10800)
            setEmptyUntil("ranked_events", os.time() + 10800)
            if reason == "paid_tab_policy_denied" or reason == "hazard_blocked" or reason == "no_claimable" then
                local evCd = (reason == "no_claimable") and 7200 or 3600
                local evUntil = os.time() + evCd
                markCooldown("events", math.floor(evCd / 2), evCd)
                if evUntil > (tonumber(emptyUntilTs["events"]) or 0) then
                    setEmptyUntil("events", evUntil)
                end
            end
            r.trace("ranked_events_cooldown_set", { reason = reason, cooldownSec = 10800 })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sAutoRallyEnter = modAutoRally.registerAutoRallyFlow(rt, tracker, anchors, {
        prefix = "loop_auto_rally",
        onDone = function(r, reason)
            markCooldown("auto_rally", 2400, 27000)
            setEmptyUntil("auto_rally", os.time() + 27000)
            r.trace("auto_rally_cooldown_set", { reason = reason, cooldownSec = 27000 })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sBankEmbassyEnter = modBankEmbassy.registerBankEmbassyFlow(rt, tracker, anchors, {
        prefix = "loop_bank_embassy",
        onDone = function(r, reason)
            markCooldown("bank_embassy", 1800, 14400)
            setEmptyUntil("bank_embassy", os.time() + 14400)
            r.trace("bank_embassy_cooldown_set", { reason = reason, cooldownSec = 14400 })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sPlayerEnter = modPlayer.registerPlayerFlow(rt, tracker, anchors, {
        prefix = "loop_player",
        onDone = function(r, reason)
            markCooldown("player", 2400, 21600)
            setEmptyUntil("player", os.time() + 21600)
            r.trace("player_cooldown_set", { reason = reason, cooldownSec = 21600 })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sTrapJoyEnter = modTrapJoy.registerTrapJoyFlow(rt, tracker, anchors, {
        prefix = "loop_trap_joy",
        onDone = function(r, reason)
            markCooldown("trap_joy", 1200, 10800)
            setEmptyUntil("trap_joy", os.time() + 10800)
            r.trace("trap_joy_cooldown_set", { reason = reason, cooldownSec = 10800 })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sMercDuelEnter = modMercDuel.registerMercDuelFlow(rt, tracker, anchors, {
        prefix = "loop_merc_duel",
        onDone = function(r, reason)
            markCooldown("merc_duel", 1200, 10800)
            setEmptyUntil("merc_duel", os.time() + 10800)
            r.trace("merc_duel_cooldown_set", { reason = reason, cooldownSec = 10800 })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sAccelOpsEnter = modAccelOps.registerAccelOpsFlow(rt, tracker, anchors, {
        prefix = "loop_accel_ops",
        maxSpeedupsPerVisit = tonumber(opts.maxAccelOpsSpeedups) or 6,
        onDone = function(r, reason, uses)
            local cdSec = ((tonumber(uses) or 0) > 0) and 1800 or 3600
            local cdRounds = ((tonumber(uses) or 0) > 0) and 900 or 1800
            markCooldown("accel_ops", cdRounds, cdSec)
            setEmptyUntil("accel_ops", os.time() + cdSec)
            r.trace("accel_ops_cooldown_set", { reason = reason, uses = uses or 0, cooldownSec = cdSec })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sFavoritesEnter = modFavorites.registerFavoritesFlow(rt, tracker, anchors, {
        prefix = "loop_favorites",
        onDone = function(r, reason, jumps)
            markCooldown("favorites", 1800, 14400)
            setEmptyUntil("favorites", os.time() + 14400)
            r.trace("favorites_cooldown_set", { reason = reason, jumps = jumps or 0, cooldownSec = 14400 })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sMacroPlanEnter = modMacroPlan.registerMacroPlanFlow(rt, tracker, anchors, {
        prefix = "loop_macro_plan",
        probeCooldownSec = tonumber(opts.macroPlanCooldownSec) or 2700,
        onDone = function(r, reason, synced, cdSec)
            local ttl = tonumber(cdSec) or 2700
            local cdRounds = math.max(900, math.floor(ttl / 2))
            markCooldown("macro_plan", cdRounds, ttl)
            setEmptyUntil("macro_plan", os.time() + ttl)
            summary.macroPlanPolicy = modMacroPlan.getPolicySnapshot(r)
            r.trace("macro_plan_cooldown_set", { reason = reason, synced = synced or 0, cooldownSec = ttl })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sTrialsEnter = modTrials.registerTrialsFlow(rt, tracker, anchors, {
        prefix = "loop_trials",
        onDone = function(r, reason, actions)
            markCooldown("trials", 1800, 14400)
            setEmptyUntil("trials", os.time() + 14400)
            r.trace("trials_cooldown_set", { reason = reason, actions = actions or 0, cooldownSec = 14400 })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sRankEnter = modRank.registerRankFlow(rt, tracker, anchors, {
        prefix = "loop_rank",
        onDone = function(r, reason, likes, cdSec)
            local ttl = tonumber(cdSec) or 43200
            local cdRounds = math.max(1800, math.floor(ttl / 2))
            markCooldown("rank", cdRounds, ttl)
            setEmptyUntil("rank", os.time() + ttl)
            r.trace("rank_cooldown_set", { reason = reason, likes = likes or 0, cooldownSec = ttl })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sTruckEnter = modTruck.registerTruckFlow(rt, tracker, anchors, {
        prefix = "loop_truck",
        onDone = function(r, reason, dispatched, cdSec)
            local ttl = tonumber(cdSec) or 3600
            local cdRounds = math.max(900, math.floor(ttl / 2))
            markCooldown("truck", cdRounds, ttl)
            setEmptyUntil("truck", os.time() + ttl)
            r.trace("truck_cooldown_set", { reason = reason, dispatched = dispatched or 0, cooldownSec = ttl })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sMobilizationEnter = modMobilization.registerMobilizationFlow(rt, tracker, anchors, {
        prefix = "loop_mobilization",
        onDone = function(r, reason, actions, cdSec)
            local ttl = tonumber(cdSec) or 3600
            local cdRounds = math.max(90, math.floor(ttl / 2))
            markCooldown("mobilization", cdRounds, ttl)
            if ttl >= 1800 then
                setEmptyUntil("mobilization", os.time() + ttl)
            end
            r.trace("mobilization_cooldown_set", { reason = reason, actions = actions or 0, cooldownSec = ttl })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sExpEnter, sExpCombat = modExplore.registerFlow(rt, tracker, anchors, {
        prefix = "loop_exp",
        chestOnly = false,
        maxBattles = tonumber(opts.maxExploreBattles) or 1,
        getSliceElapsedSec = sliceExploreBudgetEnabled and getSliceElapsedSec or nil,
        maxSliceExploreStageSec = maxSliceExploreStageSec,
        maxNextStageSliceSec = maxExploreNextStageSliceSec,
        onDefeat = function(r)
            recordExploreDefeat(r, "exploration_flow")
        end,
        onVictory = function()
            clearExploreDefeatCooldown("victory")
            clearEmptyLock("explore", true)
        end,
        onBlocked = function(r, reason)
            if reason == "hub_wait_timeout" then
                local sec, streak = markEmptyBackoff("explore", 150, 300)
                r.trace("explore_blocked_cooldown", {
                    reason = reason,
                    cooldownRounds = math.max(150, math.floor(sec / 2)),
                    cooldownSec = sec,
                    streak = streak,
                    round = currentRound(),
                })
                return
            end
            markCooldown("explore", exploreDefeatCooldownRounds, 240)
            r.trace("explore_blocked_cooldown", {
                reason = reason or "blocked",
                cooldownRounds = exploreDefeatCooldownRounds,
                cooldownSec = 240,
                round = currentRound(),
            })
        end,
        nextState = hubState,
        summary = summary,
    })

    modExplore.register(rt, tracker, anchors, {
        stateName = "exploration_battle",
        returnState = "follow_guide",
        defeatReturnState = hubState,
        getSliceElapsedSec = sliceExploreBudgetEnabled and getSliceElapsedSec or nil,
        maxNextStageSliceSec = maxExploreNextStageSliceSec,
        onDefeat = function(r)
            recordExploreDefeat(r, "guide_explore_hook")
        end,
        onVictory = function()
            clearExploreDefeatCooldown()
        end,
    })

    local sBarracksAct = modCityOps.registerBarracksFlow(rt, tracker, anchors, {
        prefix = "loop_barracks",
        nextState = hubState,
        summary = summary,
    })

    local sBagAct = modCityOps.registerBagFlow(rt, tracker, anchors, {
        prefix = "loop_bag",
        onEmptyVisit = function(r, reason)
            local sec, streak = markEmptyBackoff("bag", 150, 300)
            r.trace("bag_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sSurvivorsEnter = modCityOps.registerSurvivorsFlow(rt, tracker, anchors, {
        prefix = "loop_survivors",
        onEmptyVisit = function(r, reason)
            local sec, streak = markEmptyBackoff("survivors", 150, 300)
            r.trace("survivors_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
        end,
        onNoVacancy = function(r, reason)
            markCooldown("survivors", 300, 900)
            setEmptyUntil("survivors", os.time() + 900)
            r.trace("survivors_no_vacancy_cooldown", { reason = reason or "survivors_no_vacancy", cooldownSec = 900 })
        end,
        onArrivalAccepted = function()
            clearEmptyLock("survivors", true)
            clearCooldown("survivors")
            markCooldown("survivors_arrive", 60, 180)
        end,
        nextState = hubState,
        summary = summary,
    })

    -- Forward declarations for zero-close Quick-Queue sidebar handoffs (`furnace` <-> `troops` <-> `research` -> `qq_daily` -> `arena`/`hero`/`intel`/`alliance`).
    local sQuickTroopsEnter, sResearchEnter, sFurnaceClimb, sArenaEnter, sArenaHub
    local sQqDailyEnter = "loop_qq_daily_enter"
    local sQqDailyAct = "loop_qq_daily_act"

    -- Wave 56.91 (Ops Wave 56 / Pillar 1C): Bounded Furnace-Prereq Troops Hold (`furnace_prereq_troops_hold_until_ts`,
    -- 3600s max) breaking the `phone` Lv.16->17 `盾兵营` prereq-vs-troops starvation deadlock: when `furnace_climb` hits
    -- `prereq_training_busy`, pause `quick_troops` / `barracks_resume` / QQ `troops` handoffs until `furnace_climb`
    -- starts an upgrade or Builder 1 becomes busy / exits cleanly without `prereq_training_busy`!
    local function isFurnacePrereqTroopsHoldActive(r)
        local untilTs = tonumber(nav.persistGet(r, "furnace_prereq_troops_hold_until_ts")) or 0
        local rem = untilTs - os.time()
        return rem > 0, math.max(0, rem)
    end

    local function clearFurnacePrereqTroopsHold(r, reason)
        local cur = tonumber(nav.persistGet(r, "furnace_prereq_troops_hold_until_ts")) or 0
        if cur > 0 then
            nav.persistDelete(r, "furnace_prereq_troops_hold_until_ts")
            r.trace("furnace_prereq_troops_hold_cleared", {
                reason = reason or "cleared",
                remainingSec = math.max(0, cur - os.time()),
            })
        end
        nav.persistDelete(r, "furnace_prereq_training_busy_until_ts")
        nav.persistDelete(r, "furnace_prereq_training_busy_streak")
    end

    -- Wave 56.99 (Ops Wave 64 / mumu2_160530_5385): While Tab 1 (`城镇`) is ALREADY open, if a policy-denied
    -- sibling queue is visibly busy and its existing busy lock has < 300s remaining, extend its busy lock & cooldown
    -- to at least the current denied floor (600s) WITHOUT incrementing streak so it doesn't bounce Quick-Queue 30s later!
    w62.refreshDeniedSiblingBusyLock = function(r, kind, caller)
        local spNode, spEdge, spCtx, untilKey, streakKey, sched, modKey
        if kind == "furnace" then
            spNode, spEdge, spCtx = "speedup.build", "edge:speedup.build->building_upgrade", "furnace_climb"
            untilKey, streakKey, sched, modKey = "construction_busy_until_ts", "construction_busy_streak", w62.CONSTRUCTION_BUSY_SCHEDULE_DENIED, "furnace"
        elseif kind == "troops" then
            spNode, spEdge, spCtx = "speedup.train", "edge:speedup.train->troop_power", "quick_troops"
            untilKey, streakKey, sched, modKey = "troops_busy_until_ts", "troops_busy_streak", w62.TROOPS_BUSY_SCHEDULE_DENIED, "troops"
        elseif kind == "research" then
            spNode, spEdge, spCtx = "speedup.research", "edge:speedup.research->tech_research", "research"
            untilKey, streakKey, sched, modKey = "research_busy_until_ts", "research_busy_streak", w62.RESEARCH_BUSY_SCHEDULE_DENIED, "research"
        else
            return false
        end
        local spAllowed = r and type(r.canSpend) == "function"
            and select(1, r.canSpend(spNode, { edgeId = spEdge, context = spCtx })) or false
        local spDenied = (not spAllowed) or (tracker.speedupsExhausted == true)
        if not spDenied then
            return false
        end
        local nowTs = os.time()
        local curUntil = tonumber(nav.persistGet(r, untilKey)) or 0
        local remSec = math.max(0, curUntil - nowTs)
        if remSec >= 300 then
            return false
        end
        local curStreak = math.max(1, tonumber(nav.persistGet(r, streakKey)) or 1)
        local targetSec = math.max(600, sched[math.min(curStreak, #sched)] or 600)
        local targetUntil = nowTs + targetSec
        if targetUntil > curUntil then
            nav.persistSet(r, untilKey, targetUntil)
        end
        if kind == "furnace" and w62.isGuideQuestNeedsBuilder() and not (r and hasVisibleClaimableQuestReward(r)) then
            local prevGuideUntil = tonumber(nav.persistGet(r, "guide_construction_busy_until_ts")) or 0
            if targetUntil > prevGuideUntil then
                nav.persistSet(r, "guide_construction_busy_until_ts", targetUntil)
            end
            markCooldown("guide", math.max(75, math.floor(targetSec / 2)), targetSec)
        end
        markCooldown(modKey, math.max(90, math.floor(targetSec / 2)), targetSec)
        standbyWokenInSlice[modKey] = true
        if r then
            r.trace("qq_sync_sibling_busy_refresh", {
                sibling = kind,
                from = caller or "unknown",
                prevRemainingSec = remSec,
                cooldownSec = targetSec,
                streak = curStreak,
                policyDenied = true,
            })
        end
        return true
    end

    local function inspectOpenQuickQueueHandoff(r, caller, busyReason)
        if not nav.isQuickQueueOpen(r, anchors) or not nav.isQuickQueueCityTabActive(r, anchors) then
            return nil
        end
        tracker._qqHandoffVisited = tracker._qqHandoffVisited or {}
        tracker._qqHandoffVisited[caller] = true

        local b1State = select(1, sharedQueue.classifyBuilder1State(r, anchors))
        local b1BusyNow = (b1State == "busy")
        local b1IdleNow = (b1State == "idle")

        -- Wave 56.84 + Wave 56.86 + Wave 56.99: Full 3-Queue Cross-Sync & Immediate Idle Clear on ALREADY-OPEN Tab 1 (`城镇`)!
        -- When Builder 1 is truly IDLE (progress bar absent + idle red dot present), immediately clear stale busy lock &
        -- streak so real upgrades are never delayed; when Builder 1 is BUSY and `speedup.build` is policy-denied/exhausted,
        -- persist escalating `construction_busy` (or refresh <300s expiring busy lock without artificially bumping streak)!
        if b1IdleNow then
            nav.persistDelete(r, "construction_busy_until_ts")
            nav.persistDelete(r, "guide_construction_busy_until_ts")
            w62.clearGuideQuestNeedsBuilder(r)
            resetBusyStreak(r, "construction_busy_streak")
            if not w62.isFurnacePrereqTrainingBusyLocked(r) then
                clearCooldown("furnace")
            end
        elseif b1BusyNow then
            clearFurnacePrereqTroopsHold(r, "qq_sync_builder1_busy")
            if caller ~= "furnace" then
                if not isConstructionBusyLocked() then
                    local buildSpAllowed = type(r.canSpend) == "function"
                        and select(1, r.canSpend("speedup.build", {
                            edgeId = "edge:speedup.build->building_upgrade",
                            context = "furnace_climb",
                        })) or false
                    if (not buildSpAllowed) or tracker.speedupsExhausted then
                        markConstructionBusy(r, "qq_sync_builder1_busy_" .. tostring(caller), nil, { useSchedule = true })
                    end
                else
                    w62.refreshDeniedSiblingBusyLock(r, "furnace", caller)
                end
            end
        end
        -- Likewise, if Academy is already prereq-locked and Builder 1 is observed busy, sync `research_busy_until_ts`
        -- so `research` does not bounce Quick-Queue right after `furnace` or `troops` observed the same busy builder.
        if caller ~= "research" and isResearchPrereqLocked() and (b1BusyNow or isConstructionBusyLocked())
            and not isResearchBusyLocked() then
            markResearchBusy(r, "qq_sync_prereq_builder_busy_" .. tostring(caller), 600)
        end

        -- 1. Live Barracks troop done/idle red dot on ALREADY-OPEN Tab 1 (`城镇`)
        local troopsActionableNow = ((anchors.quick_queue_troop_done_check and r.exists("quick_queue_troop_done_check", { quiet = true }))
            or (anchors.quick_queue_troop_idle_go and r.exists("quick_queue_troop_idle_go", { quiet = true }))
            or (anchors.quick_queue_marksman_idle_go and r.exists("quick_queue_marksman_idle_go", { quiet = true }))) or false
        if troopsActionableNow then
            local troopsHoldActive, troopsHoldRem = isFurnacePrereqTroopsHoldActive(r)
            if troopsHoldActive then
                r.trace("troops_deferred_for_furnace_prereq", {
                    lane = "qq_handoff",
                    from = caller,
                    remainingSec = troopsHoldRem,
                })
            else
                nav.persistDelete(r, "troops_busy_until_ts")
                resetBusyStreak(r, "troops_busy_streak")
                clearCooldown("troops")
                if caller ~= "troops" and not tracker._qqHandoffVisited["troops"]
                    and allowTroops and isPolicyModuleEnabled(r, "troops") and not isEmptyLocked("troops")
                    and not w61.checkHubLateSlice(r, "troops", "city_queue", "qq_open_handoff") then
                    r.trace("qq_open_handoff", { from = caller, to = "troops", busyReason = busyReason or "" })
                    return sQuickTroopsEnter
                end
            end
        elseif caller ~= "troops" and allowTroops and (not troopsActionableNow)
            and ((anchors.quick_queue_troop_busy_go and r.exists("quick_queue_troop_busy_go", { quiet = true }))
                or (nav.isQuickQueueCityTabActive(r, anchors) and (b1BusyNow or b1IdleNow))) then
            if not isTroopsBusyLocked() then
                markTroopsBusy(r, "qq_sync_barracks_busy_" .. tostring(caller))
            else
                w62.refreshDeniedSiblingBusyLock(r, "troops", caller)
            end
        end

        -- 2. Live Academy research idle red dot on ALREADY-OPEN Tab 1 (`城镇`) (skip ONLY if confirmed prereq-locked while Builder 1 busy!)
        -- Wave 56.85 + Wave 56.86 + Wave 56.99: Sync observed Research BUSY, refresh <300s expiring policy-denied lock,
        -- OR immediately clear busy lock/streak when idle!
        local researchIdleNow = anchors.quick_queue_research_idle_go
            and r.exists("quick_queue_research_idle_go", { quiet = true }) or false
        if researchIdleNow then
            nav.persistDelete(r, "research_busy_until_ts")
            resetBusyStreak(r, "research_busy_streak")
            if caller ~= "research" and not tracker._qqHandoffVisited["research"]
                and allowResearch and isPolicyModuleEnabled(r, "research") and not isEmptyLocked("research")
                and not (isResearchPrereqLocked() and (b1BusyNow or isConstructionBusyLocked()))
                and not w61.checkResearchLateSlice(r, "qq_open_handoff") then
                clearCooldown("research")
                r.trace("qq_open_handoff", { from = caller, to = "research", busyReason = busyReason or "" })
                return sResearchEnter
            end
        elseif caller ~= "research" and allowResearch and (not researchIdleNow)
            and ((anchors.quick_queue_research_busy_go and r.exists("quick_queue_research_busy_go", { quiet = true }))
                or (nav.isQuickQueueCityTabActive(r, anchors) and (b1BusyNow or b1IdleNow))) then
            if not isResearchBusyLocked() then
                markResearchBusy(r, "qq_sync_research_busy_" .. tostring(caller))
            else
                w62.refreshDeniedSiblingBusyLock(r, "research", caller)
            end
        end

        -- 3. Live Builder 1 idle red dot on ALREADY-OPEN Tab 1 (`城镇`)
        -- Wave 56.100 (Ops Wave 65): Skip handing off to `furnace` while `furnace_prereq_training_busy_until_ts` is
        -- active so `research` never wastes 14 actions panning/reopening for a known-blocked training barracks!
        if caller ~= "furnace" and not tracker._qqHandoffVisited["furnace"]
            and allowFurnaceClimb and not isEmptyLocked("furnace")
            and b1IdleNow then
            local prereqTrainLocked, prereqTrainRem = w62.isFurnacePrereqTrainingBusyLocked(r)
            if prereqTrainLocked then
                r.trace("qq_handoff_furnace_prereq_training_skipped", {
                    from = caller,
                    remainingSec = prereqTrainRem,
                })
            elseif not w61.checkHubLateSlice(r, "furnace", "city_queue", "qq_open_handoff") then
                r.trace("qq_open_handoff", { from = caller, to = "furnace", busyReason = busyReason or "" })
                return sFurnaceClimb
            end
        end

        -- 4. Live Tab 3 (`日常`) red dot while sidebar is ALREADY open -> sweep Daily red dots WITHOUT closing!
        if allowQqDaily and not tracker._qqHandoffVisited["qq_daily"] and not isQqDailyCooling()
            and sharedQueue.hasDailyTabRedDot(r, anchors)
            and not w61.checkQqDailyLateSlice(r, "qq_open_handoff") then
            tracker._qqHandoffVisited["qq_daily"] = true
            r.trace("qq_open_handoff", { from = caller, to = "qq_daily", busyReason = busyReason or "" })
            return sQqDailyAct
        end

        return nil
    end

    -- Wave 56.79 + Wave 56.80 + Wave 56.84 (Ops Wave 44/45/49 / ISS-ca2c20a3 + ISS-a876392d + ISS-2605e41d + ISS-17f135a6):
    -- Quick-Queue Tab 3 (`日常`) Red-Dot Sweep FSM with bounded enter/open settle windows, opaque Tab 3 detection,
    -- bounded downward scroll (`scrollDownTries <= 2`) to reach below-the-fold rows (`每日活跃激励 可领取`, `灯塔情报`,
    -- `仓库补给`, `丰盛的招待`), multi-row red-dot disambiguation, and clean unactionable-red backoff!
    local qqDaily = {
        openTries = 0,
        enterWaitTicks = 0,
        openSettleTicks = 0,
        switchTries = 0,
        scrollDownTries = 0,
        todoTaps = 0,
        claims = 0,
        warehouseHandTapped = false,
        warehouseDismissTicks = 0,
        cityTodoSettleTicks = 0,
        instantReopenDone = false,
        activityClaimed = false,
        activitySettleTicks = 0,
        activityDismissTicks = 0,
        feastClaimed = false,
        feastSettleTicks = 0,
        exploreChestClaimed = false,
        exploreChestDone = false,
        exploreChestOpenTries = 0,
        exploreChestSettleTicks = 0,
        exploreDismissTicks = 0,
        unhandledBackSettleTicks = 0,
        themedSettleTicks = 0,
        rowIconSettleScroll = -1,
        rowIconSettleCount = 0,
        reopenAfterTodo = 0,
        sawUnhandledRowRed = false,
        sawGatedKnownRowRed = false,
        sawIntelLateDeferred = false,
        sawHeroLateDeferred = false,
        sawArenaLateDeferred = false,
        sawAllianceLateDeferred = false,
        gatedReason = nil,
        gatedReasons = {},
        waitTicks = 0,
    }
    local function resetQqDaily()
        w62.resetQqDailyReopenFields(qqDaily)
        qqDaily.todoTaps = 0
        qqDaily.claims = 0
        qqDaily.instantReopenDone = false
        qqDaily.reopenAfterTodo = 0
        qqDaily.sawUnhandledRowRed = false
        qqDaily.sawGatedKnownRowRed = false
        qqDaily.sawIntelLateDeferred = false
        qqDaily.sawHeroLateDeferred = false
        qqDaily.sawArenaLateDeferred = false
        qqDaily.sawAllianceLateDeferred = false
        qqDaily.gatedReason = nil
        qqDaily.gatedReasons = {}
        qqDaily.waitTicks = 0
    end

    local function findRowIconInBand(r, anchorName, targetY, rowTol)
        local spec = anchors and anchors[anchorName]
        if not spec then
            return nil, nil
        end
        local devW, devH = 1440, 3200
        if type(getScreenSize) == "function" then
            local gw, gh = getScreenSize()
            if tonumber(gw) and tonumber(gw) > 0 then devW = tonumber(gw) end
            if tonumber(gh) and tonumber(gh) > 0 then devH = tonumber(gh) end
        end
        local capW = (spec.capture and spec.capture[1]) or 1440
        local capH = (spec.capture and spec.capture[2]) or 3200
        -- Wave 56.113 (Ops Wave 78): Match gmRuntime defaultUniformScale (portrait width-locked Unity Canvas Scaler)
        -- instead of math.min(devW/capW, devH/capH), preventing 0.4x/0.8x misprojection (up to 117px capY drift!)
        -- for 1440x3200 anchors on 16:9 (1440x2560) and 0.5x (720x1280) emulators.
        local scale = (devW <= devH) and (devW / capW) or (devH / capH)
        if scale <= 0 then scale = 1.0 end
        local offsetY = (devH - capH * scale) * 0.5
        local capY = (targetY - offsetY) / scale
        local capTol = math.max(45, math.ceil((rowTol or 90) / scale) + 12)
        local reg = spec.region or { 0, 0, capW, capH }
        local bandY1 = math.max(reg[2] or 0, math.floor(capY - capTol))
        local bandY2 = math.min(reg[4] or capH, math.ceil(capY + capTol))
        if bandY2 <= bandY1 then
            return nil, nil
        end
        local ix, iy = r.find(anchorName, {
            quiet = true,
            region = { reg[1] or 0, bandY1, reg[3] or capW, bandY2 },
            strictRegion = true,
        })
        if ix and iy and math.abs(iy - targetY) <= (rowTol or 90) then
            return ix, iy
        end
        return nil, nil
    end

    rt.state(sQqDailyEnter, function(r)
        if nav.isQuickQueueOpen(r, anchors) then
            w62.resetQqDailyReopenFields(qqDaily)
            if qqDaily.reopenAfterTodo == 0 then
                qqDaily.todoTaps = 0
                qqDaily.claims = 0
                qqDaily.instantReopenDone = false
            end
            qqDaily.sawUnhandledRowRed = false
            qqDaily.sawGatedKnownRowRed = false
            qqDaily.sawIntelLateDeferred = false
            qqDaily.sawHeroLateDeferred = false
            qqDaily.sawArenaLateDeferred = false
            qqDaily.sawAllianceLateDeferred = false
            qqDaily.gatedReason = nil
            qqDaily.gatedReasons = {}
            qqDaily.waitTicks = 0
            return sQqDailyAct
        end
        if nav.isInCity(r, anchors) then
            if nav.hasQuickQueueTab(r, anchors) then
                qqDaily.openTries = qqDaily.openTries + 1
                if qqDaily.openTries <= 2 and nav.openQuickQueue(r, anchors, tracker.actionDelayMs + 650) then
                    qqDaily.enterWaitTicks = 0
                    qqDaily.openSettleTicks = 0
                    r.resetStagnation()
                    r.trace("qq_daily_open_drawer", { attempt = qqDaily.openTries, reopen = qqDaily.reopenAfterTodo })
                    return sQqDailyAct
                end
            else
                -- Absorb transient 1-2 frame `-50°C` blizzard particle occlusions on the left Quick-Queue tab
                -- instead of immediately bailing with 0 taps & poisoning `qq_daily_checked_until_ts` for 1800s!
                qqDaily.enterWaitTicks = qqDaily.enterWaitTicks + 1
                if qqDaily.enterWaitTicks <= 3 then
                    r.heartbeat("qq_daily_enter_settle")
                    r.sleep(350)
                    return
                end
            end
        end
        local prevClaims = qqDaily.claims
        resetQqDaily()
        local emptyStreak = 0
        if prevClaims > 0 then
            w62.resetQqDailyEmptyStreak(r)
        else
            emptyStreak = tonumber(nav.persistGet(r, "qq_daily_empty_streak")) or 0
        end
        local cdSec = prevClaims > 0 and 600 or 300
        nav.persistSet(r, "qq_daily_checked_until_ts", os.time() + cdSec)
        r.trace("qq_daily_sweep_done", {
            claimed = prevClaims,
            cooldownSec = cdSec,
            emptyStreak = emptyStreak,
            reason = prevClaims > 0 and "claimed" or "qq_tab_standby",
        })
        return hubState
    end)

    local function hasVisibleMissionClaimAnchor(r, anc)
        return (anc.btn_missions_claim_all_green and r.exists("btn_missions_claim_all_green", { quiet = true }))
            or (anc.btn_mission_claim_green and r.exists("btn_mission_claim_green", { quiet = true }))
            or (anc.btn_claim_green and r.exists("btn_claim_green", { quiet = true }))
            or (anc.btn_main_quest_claim_green and r.exists("btn_main_quest_claim_green", { quiet = true }))
            or (anc.missions_tab_growth_inactive_red and r.exists("missions_tab_growth_inactive_red", { quiet = true }))
            or false
    end

    rt.state(sQqDailyAct, function(r)
        local delay = tracker.actionDelayMs
        if not nav.isQuickQueueOpen(r, anchors) then
            -- Absorb drawer slide-in animation latency (up to 4 settle ticks ~1.6s) after `qq_daily_open_drawer`
            -- (both initial open AND multi-row reopens) instead of prematurely bouncing to `autoloop_hub`!
            if qqDaily.openTries > 0 and qqDaily.openSettleTicks < 4 then
                qqDaily.openSettleTicks = qqDaily.openSettleTicks + 1
                r.heartbeat("qq_daily_open_settle")
                r.sleep(400)
                return
            end
            local taps = qqDaily.todoTaps
            -- Wave 56.92 + Wave 56.102 + Wave 56.103 (Ops Wave 57/67/68 / mumu1 53fb/ff27/e15e + mumu2 bed6):
            -- Tapping `btn_qq_daily_todo_claim_green` on `仓库补给` pans to Warehouse with `tutorial_hand_dl` or floating
            -- `warehouse_supply_chest_bubble` -> pops free chest celebration (`warehouse_supply_reward_girl` or 720p
            -- unrecognized reward overlay). Complete 1-tick pan settle, chest tap, and bounded inline overlay dismissal
            -- (`warehouseDismissTicks < 2`), then re-open Quick-Queue (`reopenAfterTodo < 3`) while red dot stays lit!
            if taps > 0 and anchors.warehouse_supply_reward_girl
                and r.exists("warehouse_supply_reward_girl", { quiet = true }) then
                qqDaily.warehouseDismissTicks = (qqDaily.warehouseDismissTicks or 0) + 1
                r.tap(720, 450, {
                    attach = "top",
                    label = "qq_daily_warehouse_reward_dismiss",
                    afterMs = delay + 650,
                })
                r.resetStagnation()
                r.trace("qq_daily_warehouse_reward_dismissed", {
                    claims = qqDaily.claims,
                    ticks = qqDaily.warehouseDismissTicks,
                    source = "reward_girl",
                })
                return
            end
            if taps > 0 and qqDaily.warehouseHandTapped
                and not nav.isInCity(r, anchors)
                and not (anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }))
                and not (anchors.hud_temp_badge and r.exists("hud_temp_badge", { quiet = true }))
                and not (anchors.hud_temp_badge_frost and r.exists("hud_temp_badge_frost", { quiet = true }))
                and not (anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true }))
                and not (anchors.hud_btn_hero and r.exists("hud_btn_hero", { quiet = true }))
                and not (anchors.hud_btn_mail and r.exists("hud_btn_mail", { quiet = true }))
                and (qqDaily.warehouseDismissTicks or 0) < 2 then
                qqDaily.warehouseDismissTicks = (qqDaily.warehouseDismissTicks or 0) + 1
                r.tap(720, 450, {
                    attach = "top",
                    label = "qq_daily_warehouse_reward_dismiss",
                    afterMs = delay + 650,
                })
                r.resetStagnation()
                r.trace("qq_daily_warehouse_reward_dismissed", {
                    claims = qqDaily.claims,
                    ticks = qqDaily.warehouseDismissTicks,
                    source = "unrecognized_overlay",
                })
                return
            end
            if taps > qqDaily.claims and nav.isInCity(r, anchors)
                and not qqDaily.warehouseHandTapped and not qqDaily.activityClaimed and not qqDaily.feastClaimed then
                local tappedWarehouseSource = nil
                if anchors.tutorial_hand_dl
                    and r.tapAnchor("tutorial_hand_dl", { quiet = true, afterMs = delay + 900 }) then
                    tappedWarehouseSource = "tutorial_hand"
                elseif anchors.warehouse_supply_chest_bubble
                    and r.tapAnchor("warehouse_supply_chest_bubble", { quiet = true, afterMs = delay + 900 }) then
                    tappedWarehouseSource = "chest_bubble"
                end
                if tappedWarehouseSource then
                    qqDaily.warehouseHandTapped = true
                    qqDaily.warehouseDismissTicks = 0
                    qqDaily.cityTodoSettleTicks = 0
                    qqDaily.claims = qqDaily.claims + 1
                    summary.bankEmbassyActions = (summary.bankEmbassyActions or 0) + 1
                    r.resetStagnation()
                    r.trace("qq_daily_warehouse_chest_tap", {
                        claims = qqDaily.claims,
                        source = tappedWarehouseSource,
                    })
                    r.trace("qq_daily_todo_claimed", {
                        count = qqDaily.claims,
                        source = (tappedWarehouseSource == "chest_bubble") and "chest_bubble" or "warehouse_supply",
                    })
                    return
                end
                if (qqDaily.cityTodoSettleTicks or 0) < 1 then
                    qqDaily.cityTodoSettleTicks = (qqDaily.cityTodoSettleTicks or 0) + 1
                    r.heartbeat("qq_daily_city_todo_settle")
                    r.sleep(550)
                    return
                end
            end
            if taps > 0 and nav.isInCity(r, anchors) and qqDaily.warehouseHandTapped
                and qqDaily.reopenAfterTodo < 3 and nav.hasQuickQueueRedDot(r, anchors) then
                qqDaily.reopenAfterTodo = qqDaily.reopenAfterTodo + 1
                w62.resetQqDailyReopenFields(qqDaily)
                r.resetStagnation()
                r.trace("qq_daily_reopen_after_warehouse", { claims = qqDaily.claims, reopen = qqDaily.reopenAfterTodo })
                return sQqDailyEnter
            end
            -- Wave 56.92 + Wave 56.102 (Ops Wave 57/67 / ISS-06162e19 + mumu1:ISS-fc52ca88 `每日活跃激励`): Tapping
            -- `btn_qq_daily_todo_claim_green` on `每日活跃激励 可领取` opens the `活跃激励` subscreen
            -- (`alliance_activity_screen_marker`) with a 100% FREE golden `个人活跃激励宝箱` card
            -- (`btn_alliance_activity_personal_chest_gold`, `attach="bottom"`, 0 paid buttons on screen!).
            -- Allow 1 bounded settle tick before exiting `activity_no_claimable`, claim inline (emitting
            -- `qq_daily_todo_claimed` + incrementing `bankEmbassyActions` ONLY on confirmed tap!), dismiss any
            -- post-claim celebration overlay inline (`activityDismissTicks < 2`), exit cleanly via `<` / `key:back`,
            -- and re-open Quick-Queue up to 3 times (`reopenAfterTodo < 3`) so sibling free rows are never starved!
            if taps > 0 and anchors.alliance_activity_screen_marker
                and r.exists("alliance_activity_screen_marker", { quiet = true }) then
                if not qqDaily.activityClaimed and anchors.btn_alliance_activity_personal_chest_gold
                    and r.tapAnchor("btn_alliance_activity_personal_chest_gold", { quiet = true, afterMs = delay + 750 }) then
                    qqDaily.activityClaimed = true
                    qqDaily.activitySettleTicks = 0
                    qqDaily.activityDismissTicks = 0
                    qqDaily.claims = qqDaily.claims + 1
                    summary.bankEmbassyActions = (summary.bankEmbassyActions or 0) + 1
                    r.resetStagnation()
                    r.trace("qq_daily_activity_chest_claimed", { claims = qqDaily.claims })
                    r.trace("qq_daily_todo_claimed", { count = qqDaily.claims, source = "alliance_activity" })
                    return
                end
                if not qqDaily.activityClaimed and qqDaily.activitySettleTicks < 1 then
                    qqDaily.activitySettleTicks = qqDaily.activitySettleTicks + 1
                    r.heartbeat("qq_daily_activity_settle")
                    r.sleep(450)
                    return
                end
                tracker.lastQqDailyExitRound = currentRound()
                if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "qq_daily_exit_alliance_activity" }) then
                    r.key("back", { afterMs = delay + 650 })
                end
                if qqDaily.activityClaimed and qqDaily.reopenAfterTodo < 3 then
                    qqDaily.reopenAfterTodo = qqDaily.reopenAfterTodo + 1
                    w62.resetQqDailyReopenFields(qqDaily)
                    r.resetStagnation()
                    r.trace("qq_daily_reopen_after_activity", { claims = qqDaily.claims, reopen = qqDaily.reopenAfterTodo })
                    return sQqDailyEnter
                end
                local effectiveClaimed = qqDaily.claims
                local cdSec, emptyStreak = 600, 0
                if effectiveClaimed > 0 then
                    w62.resetQqDailyEmptyStreak(r)
                else
                    cdSec, emptyStreak = w62.advanceQqDailyEmptyCooldown(r)
                end
                resetQqDaily()
                nav.persistSet(r, "qq_daily_checked_until_ts", os.time() + cdSec)
                r.trace("qq_daily_sweep_done", {
                    claimed = effectiveClaimed,
                    cooldownSec = cdSec,
                    emptyStreak = emptyStreak,
                    reason = effectiveClaimed > 0 and "claimed" or "activity_no_claimable",
                })
                return hubState
            end
            -- Wave 56.102 (Ops Wave 67): Bounded inline reward-celebration overlay dismissal after claiming
            -- `btn_alliance_activity_personal_chest_gold`, so a post-claim celebration popup never dumps `活跃激励`
            -- onto `autoloop_hub` or skips `qq_daily_reopen_after_activity`!
            if qqDaily.activityClaimed
                and not nav.isInCity(r, anchors)
                and not (anchors.alliance_activity_screen_marker and r.exists("alliance_activity_screen_marker", { quiet = true }))
                and (qqDaily.activityDismissTicks or 0) < 2 then
                qqDaily.activityDismissTicks = (qqDaily.activityDismissTicks or 0) + 1
                r.tap(720, 450, {
                    attach = "top",
                    label = "qq_daily_activity_reward_dismiss",
                    afterMs = delay + 550,
                })
                r.resetStagnation()
                r.trace("qq_daily_activity_reward_dismissed", {
                    claims = qqDaily.claims,
                    ticks = qqDaily.activityDismissTicks,
                })
                return
            end
            -- Wave 56.105 (Ops Wave 70 / mumu1:ISS-5cdab445 & mumu2:ISS-95c34ae2 `丰盛的招待`): Tapping
            -- `btn_qq_daily_todo_claim_green` on `丰盛的招待 已完成` opens Chef Patrick's 100% FREE Daily Stamina
            -- Feast modal (`qq_daily_feast_modal_marker`, +120 stamina, 0 cash/diamond buttons, no `<` back arrow).
            -- Claim via `btn_qq_daily_feast_claim_green` (strictly gated under `qq_daily_feast_modal_marker`),
            -- settle through the ~1.5-2s `领主体力+120` auto-dismiss animation, and reopen Quick-Queue when red dot stays lit!
            if taps > 0 and anchors.qq_daily_feast_modal_marker
                and r.exists("qq_daily_feast_modal_marker", { quiet = true }) then
                if not qqDaily.feastClaimed then
                    if anchors.btn_qq_daily_feast_claim_green
                        and r.tapAnchor("btn_qq_daily_feast_claim_green", { quiet = true, afterMs = delay + 1400 }) then
                        qqDaily.feastClaimed = true
                        qqDaily.feastSettleTicks = 0
                        qqDaily.claims = qqDaily.claims + 1
                        summary.bankEmbassyActions = (summary.bankEmbassyActions or 0) + 1
                        r.resetStagnation()
                        r.trace("qq_daily_feast_claimed", { claims = qqDaily.claims })
                        r.trace("qq_daily_todo_claimed", { count = qqDaily.claims, source = "feast_stamina" })
                        return
                    elseif (qqDaily.feastSettleTicks or 0) < 1 then
                        qqDaily.feastSettleTicks = (qqDaily.feastSettleTicks or 0) + 1
                        r.heartbeat("qq_daily_feast_settle")
                        r.sleep(450)
                        return
                    else
                        local effectiveClaimed = qqDaily.claims
                        local cdSec, emptyStreak = 600, 0
                        if effectiveClaimed > 0 then
                            w62.resetQqDailyEmptyStreak(r)
                        else
                            cdSec, emptyStreak = w62.advanceQqDailyEmptyCooldown(r)
                        end
                        tracker.lastQqDailyExitRound = currentRound()
                        r.tap(92, 80, {
                            attach = "top_left",
                            label = "qq_daily_feast_dismiss",
                            afterMs = delay + 550,
                        })
                        resetQqDaily()
                        nav.persistSet(r, "qq_daily_checked_until_ts", os.time() + cdSec)
                        r.trace("qq_daily_sweep_done", {
                            claimed = effectiveClaimed,
                            cooldownSec = cdSec,
                            emptyStreak = emptyStreak,
                            reason = effectiveClaimed > 0 and "claimed" or "feast_no_claimable",
                        })
                        return hubState
                    end
                else
                    if (qqDaily.feastSettleTicks or 0) < 2 then
                        qqDaily.feastSettleTicks = (qqDaily.feastSettleTicks or 0) + 1
                        r.heartbeat("qq_daily_feast_post_settle")
                        r.sleep(650)
                        return
                    else
                        r.tap(92, 80, {
                            attach = "top_left",
                            label = "qq_daily_feast_dismiss",
                            afterMs = delay + 550,
                        })
                        r.resetStagnation()
                        return
                    end
                end
            end
            if qqDaily.feastClaimed
                and not nav.isInCity(r, anchors)
                and not (anchors.qq_daily_feast_modal_marker and r.exists("qq_daily_feast_modal_marker", { quiet = true }))
                and (qqDaily.feastSettleTicks or 0) < 2 then
                qqDaily.feastSettleTicks = (qqDaily.feastSettleTicks or 0) + 1
                r.heartbeat("qq_daily_feast_post_settle")
                r.sleep(550)
                return
            end
            if taps > 0 and nav.isInCity(r, anchors) and qqDaily.feastClaimed
                and qqDaily.reopenAfterTodo < 3 and nav.hasQuickQueueRedDot(r, anchors) then
                qqDaily.reopenAfterTodo = qqDaily.reopenAfterTodo + 1
                w62.resetQqDailyReopenFields(qqDaily)
                r.resetStagnation()
                r.trace("qq_daily_reopen_after_feast", { claims = qqDaily.claims, reopen = qqDaily.reopenAfterTodo })
                return sQqDailyEnter
            end
            -- Wave 56.80 + Wave 56.102 + Wave 56.116 (Ops Wave 67 & 81 / mumu1:ISS-0ddea134): Tapping
            -- `btn_qq_daily_todo_claim_green` on `探险挂机收益 已达上限` opens Explore Hub (`< 探险`).
            -- NEVER gate free idle-chest collection on `allowExplore` / defeat cooldown!
            --   - When `allowExplore` & `isPolicyModuleEnabled("explore")` & NOT defeat-locked (fresh arrival):
            --     preserve clean handoff into `sExpEnter` (`tracker.qqExploreChestCapped = true`).
            --   - Otherwise (defeat-locked / disabled / inline claim in progress): claim the FREE idle chest
            --     DIRECTLY INLINE (`explore_idle_chest_pill_green` / `explore_idle_chest_full` / `explore_idle_chest*`
            --     -> `btn_explore_claim_chest`), NEVER tapping `btn_explore_battle`, exit via `<`, and reopen
            --     Quick-Queue (`sQqDailyEnter`) so `仓库补给` & `丰盛的招待` are claimed in the SAME sweep!
            if taps > 0 and not nav.isArenaScreen(r, anchors)
                and not (anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true })) then
                if anchors.btn_explore_claim_chest
                    and r.tapAnchor("btn_explore_claim_chest", { quiet = true, afterMs = delay + 700 }) then
                    qqDaily.exploreChestClaimed = true
                    qqDaily.exploreChestDone = true
                    qqDaily.exploreChestSettleTicks = 0
                    qqDaily.exploreDismissTicks = 0
                    qqDaily.claims = qqDaily.claims + 1
                    summary.exploreChestClaimed = true
                    summary.bankEmbassyActions = (summary.bankEmbassyActions or 0) + 1
                    nav.persistSet(r, "explore_last_chest_ts", os.time())
                    nav.persistDelete(r, "explore_chest_empty_until_ts")
                    r.resetStagnation()
                    r.trace("explore_chest_claimed", { source = "qq_daily" })
                    r.trace("qq_daily_explore_chest_claimed", { claims = qqDaily.claims })
                    r.trace("qq_daily_todo_claimed", { count = qqDaily.claims, source = "explore_idle_chest" })
                    return
                end
                if (qqDaily.exploreChestOpenTries or 0) > 0 and anchors.modal_close_x_upper
                    and nav.dismissModalCloseX(r, tracker, anchors, "modal_close_x_upper", {
                        reason = "qq_daily_close_explore_chest_modal",
                        afterMs = delay + 750,
                    }) then
                    qqDaily.exploreChestDone = true
                    return
                end
                local qqChestAnchorNow = w62.findQqExploreIdleChest(r, anchors)
                local onExploreHubForQq = (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
                    or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
                    or (anchors.btn_explore_battle and r.exists("btn_explore_battle", { quiet = true }))
                    or (anchors.btn_explore_battle_universal and r.exists("btn_explore_battle_universal", { quiet = true }))
                    or (anchors.btn_explore_battle_boss_universal and r.exists("btn_explore_battle_boss_universal", { quiet = true }))
                    or (qqChestAnchorNow ~= nil)
                if onExploreHubForQq then
                    if allowExplore and isPolicyModuleEnabled(r, "explore") and not isExploreDefeatLocked()
                        and not qqDaily.exploreChestClaimed and not qqDaily.exploreChestDone
                        and (qqDaily.exploreChestOpenTries or 0) == 0 then
                        local confirmed = math.max(qqDaily.claims, taps)
                        w62.resetQqDailyEmptyStreak(r)
                        resetQqDaily()
                        clearCooldown("explore")
                        nav.persistDelete(r, "explore_chest_empty_until_ts")
                        tracker.qqExploreChestCapped = true
                        nav.persistSet(r, "qq_daily_checked_until_ts", os.time() + 600)
                        r.trace("qq_daily_handoff", { target = "explore", claimed = confirmed })
                        return sExpEnter
                    end
                    if not qqDaily.exploreChestClaimed and not qqDaily.exploreChestDone then
                        if qqChestAnchorNow then
                            if (qqDaily.exploreChestOpenTries or 0) >= 1 and (qqDaily.exploreChestSettleTicks or 0) < 1 then
                                qqDaily.exploreChestSettleTicks = (qqDaily.exploreChestSettleTicks or 0) + 1
                                r.heartbeat("qq_daily_explore_chest_settle")
                                r.sleep(550)
                                return
                            end
                            if (qqDaily.exploreChestOpenTries or 0) < 2 then
                                qqDaily.exploreChestOpenTries = (qqDaily.exploreChestOpenTries or 0) + 1
                                qqDaily.exploreChestSettleTicks = 0
                                r.tapAnchor(qqChestAnchorNow, { quiet = true, afterMs = delay + 850 })
                                r.resetStagnation()
                                r.trace("qq_daily_explore_chest_open", {
                                    anchor = qqChestAnchorNow,
                                    tries = qqDaily.exploreChestOpenTries,
                                })
                                return
                            else
                                qqDaily.exploreChestDone = true
                            end
                        else
                            local handKey, hx, hy, hm = w62.findQqExploreIdleChestHand(r, anchors)
                            if handKey then
                                if (qqDaily.exploreChestOpenTries or 0) >= 1 and (qqDaily.exploreChestSettleTicks or 0) < 1 then
                                    qqDaily.exploreChestSettleTicks = (qqDaily.exploreChestSettleTicks or 0) + 1
                                    r.heartbeat("qq_daily_explore_chest_settle")
                                    r.sleep(550)
                                    return
                                end
                                if (qqDaily.exploreChestOpenTries or 0) < 2 then
                                    qqDaily.exploreChestOpenTries = (qqDaily.exploreChestOpenTries or 0) + 1
                                    qqDaily.exploreChestSettleTicks = 0
                                    tracker.tapMatch(r, anchors, handKey, hx, hy, hm, delay + 850)
                                    r.resetStagnation()
                                    r.trace("qq_daily_explore_chest_tap_hand", {
                                        anchor = handKey,
                                        x = hx,
                                        y = hy,
                                        tries = qqDaily.exploreChestOpenTries,
                                    })
                                    return
                                else
                                    qqDaily.exploreChestDone = true
                                end
                            elseif (qqDaily.exploreChestSettleTicks or 0) < 1 then
                                qqDaily.exploreChestSettleTicks = (qqDaily.exploreChestSettleTicks or 0) + 1
                                r.heartbeat("qq_daily_explore_chest_retry")
                                r.sleep(450)
                                return
                            else
                                qqDaily.exploreChestDone = true
                                nav.persistSet(r, "explore_chest_empty_until_ts", os.time() + 1800)
                            end
                        end
                    end
                    tracker.lastQqDailyExitRound = currentRound()
                    if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "qq_daily_exit_explore_hub" }) then
                        r.key("back", { afterMs = delay + 650 })
                    end
                    if qqDaily.exploreChestClaimed and qqDaily.reopenAfterTodo < 3 then
                        qqDaily.reopenAfterTodo = qqDaily.reopenAfterTodo + 1
                        w62.resetQqDailyReopenFields(qqDaily)
                        r.resetStagnation()
                        r.trace("qq_daily_reopen_after_explore_chest", {
                            claims = qqDaily.claims,
                            reopen = qqDaily.reopenAfterTodo,
                        })
                        return sQqDailyEnter
                    end
                    local effectiveClaimed = qqDaily.claims
                    local cdSec, emptyStreak = 600, 0
                    if effectiveClaimed > 0 then
                        w62.resetQqDailyEmptyStreak(r)
                    else
                        cdSec, emptyStreak = w62.advanceQqDailyEmptyCooldown(r)
                    end
                    resetQqDaily()
                    nav.persistSet(r, "qq_daily_checked_until_ts", os.time() + cdSec)
                    r.trace("qq_daily_sweep_done", {
                        claimed = effectiveClaimed,
                        cooldownSec = cdSec,
                        emptyStreak = emptyStreak,
                        reason = effectiveClaimed > 0 and "claimed" or "explore_chest_empty",
                    })
                    return hubState
                end
                if qqDaily.exploreChestClaimed and not nav.isInCity(r, anchors)
                    and (qqDaily.exploreDismissTicks or 0) < 2 then
                    qqDaily.exploreDismissTicks = (qqDaily.exploreDismissTicks or 0) + 1
                    r.tap(720, 450, {
                        attach = "top",
                        label = "qq_daily_explore_reward_dismiss",
                        afterMs = delay + 550,
                    })
                    r.resetStagnation()
                    r.trace("qq_daily_explore_reward_dismissed", {
                        claims = qqDaily.claims,
                        ticks = qqDaily.exploreDismissTicks,
                    })
                    return
                end
            end
            if taps > 0 and nav.isInCity(r, anchors) and qqDaily.exploreChestClaimed
                and qqDaily.reopenAfterTodo < 3 and nav.hasQuickQueueRedDot(r, anchors) then
                qqDaily.reopenAfterTodo = qqDaily.reopenAfterTodo + 1
                w62.resetQqDailyReopenFields(qqDaily)
                r.resetStagnation()
                r.trace("qq_daily_reopen_after_explore_chest", {
                    claims = qqDaily.claims,
                    reopen = qqDaily.reopenAfterTodo,
                })
                return sQqDailyEnter
            end
            -- Wave 56.88 (Ops Wave 53 / mumu2_205439): Tapping `btn_qq_daily_todo_claim_green` on `每日活跃激励` jumps
            -- straight onto `missions_header_daily` even when all mission rows are already claimed! Hand off ONLY if a
            -- visible green claim/growth-red anchor is present; otherwise close cleanly via `<` so `autoloop_hub` NEVER
            -- dispatches a doomed `missions_resume` deepEmpty visit!
            if taps > 0 and not nav.isInCity(r, anchors) then
                local hasWilderness = anchors.modal_wilderness_explore_close_x
                    and r.exists("modal_wilderness_explore_close_x", { quiet = true })
                local onMissionsNow = (not hasWilderness)
                    and ((anchors.missions_header_daily and r.exists("missions_header_daily", { quiet = true }))
                        or (anchors.missions_tab_daily_active and r.exists("missions_tab_daily_active", { quiet = true })))
                if onMissionsNow then
                    if allowDaily and isPolicyModuleEnabled(r, "missions") and not isEmptyLocked("missions")
                        and hasVisibleMissionClaimAnchor(r, anchors) then
                        local confirmed = math.max(qqDaily.claims, taps)
                        w62.resetQqDailyEmptyStreak(r)
                        resetQqDaily()
                        clearCooldown("missions")
                        nav.persistSet(r, "qq_daily_checked_until_ts", os.time() + 600)
                        r.trace("qq_daily_handoff", { target = "missions", claimed = confirmed })
                        return sMissionsEnter
                    end
                    local confirmed = math.max(qqDaily.claims, taps)
                    tracker.lastQqDailyExitRound = currentRound()
                    if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "qq_daily_dismiss_empty_missions" }) then
                        nav.tryBackOrClose(r, tracker, { anchors = anchors })
                    end
                    w62.resetQqDailyEmptyStreak(r)
                    resetQqDaily()
                    nav.persistSet(r, "qq_daily_checked_until_ts", os.time() + 600)
                    r.trace("qq_daily_sweep_done", {
                        claimed = confirmed,
                        cooldownSec = 600,
                        reason = "claimed",
                        closedSubscreen = "missions_empty",
                    })
                    return hubState
                end
                -- Wave 56.92 + Wave 56.99 + Wave 56.116 (Ops Wave 57/64/81): Absorb 1 bounded fade-in settle tick
                -- (matching `themedSettleTicks`) BEFORE dismissing an unrecognized subscreen with `<` back arrow so
                -- slow subscreen transitions never falsely bail into `unhandled_todo_subscreen`!
                if anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }) then
                    if (qqDaily.unhandledBackSettleTicks or 0) < 1 then
                        qqDaily.unhandledBackSettleTicks = (qqDaily.unhandledBackSettleTicks or 0) + 1
                        r.heartbeat("qq_daily_subscreen_settle")
                        r.sleep(500)
                        return
                    end
                    local confirmed = qqDaily.claims
                    local cdSec, emptyStreak = 600, 0
                    if confirmed > 0 then
                        w62.resetQqDailyEmptyStreak(r)
                    else
                        cdSec, emptyStreak = w62.advanceQqDailyEmptyCooldown(r)
                    end
                    tracker.lastQqDailyExitRound = currentRound()
                    if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "qq_daily_dismiss_unhandled_subscreen" }) then
                        r.key("back", { afterMs = delay + 650 })
                    end
                    resetQqDaily()
                    nav.persistSet(r, "qq_daily_checked_until_ts", os.time() + cdSec)
                    r.trace("qq_daily_sweep_done", {
                        claimed = confirmed,
                        cooldownSec = cdSec,
                        emptyStreak = emptyStreak,
                        reason = confirmed > 0 and "claimed" or "unhandled_todo_subscreen",
                    })
                    return hubState
                end
                -- Wave 56.99 (Ops Wave 64 / phone 154846..160424): If tapping `btn_qq_daily_todo_claim_green` opened a
                -- themed subscreen whose back arrow is not `btn_top_left_back_arrow` (and NO City/World HUD marker is
                -- visible), dismiss it inline via aspect-aware top-left back arrow and escalate 0-claim backoff!
                local anyHudMarker = (anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }))
                    or (anchors.hud_temp_badge and r.exists("hud_temp_badge", { quiet = true }))
                    or (anchors.hud_temp_badge_frost and r.exists("hud_temp_badge_frost", { quiet = true }))
                    or (anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true }))
                    or (anchors.hud_btn_hero and r.exists("hud_btn_hero", { quiet = true }))
                    or (anchors.hud_btn_mail and r.exists("hud_btn_mail", { quiet = true }))
                if not anyHudMarker then
                    -- Wave 56.113 (Ops Wave 78 / mumu2:ISS-dbb2e226): Absorb 1 bounded fade-in settle tick (500ms)
                    -- before dismissing an unrecognized themed subscreen so slow 720p Feast/Activity transitions
                    -- never prematurely abort into `unhandled_themed_subscreen`!
                    if (qqDaily.themedSettleTicks or 0) < 1 then
                        qqDaily.themedSettleTicks = (qqDaily.themedSettleTicks or 0) + 1
                        r.heartbeat("qq_daily_themed_settle")
                        r.sleep(500)
                        return
                    end
                    local devW, devH = 0, 0
                    if type(getScreenSize) == "function" then
                        devW, devH = getScreenSize()
                    end
                    local shortSide = math.min(tonumber(devW) or 0, tonumber(devH) or 0)
                    local longSide = math.max(tonumber(devW) or 0, tonumber(devH) or 0)
                    local isTall20x9 = (shortSide > 0 and (longSide / shortSide) >= 1.9)
                    local backY = isTall20x9 and 205 or 80
                    local confirmed = qqDaily.claims
                    local cdSec, emptyStreak = 600, 0
                    if confirmed > 0 then
                        w62.resetQqDailyEmptyStreak(r)
                    else
                        cdSec, emptyStreak = w62.advanceQqDailyEmptyCooldown(r)
                    end
                    tracker.lastQqDailyExitRound = currentRound()
                    r.tap(92, backY, {
                        attach = "top_left",
                        label = "qq_daily_dismiss_themed_subscreen",
                        afterMs = delay + 450,
                    })
                    resetQqDaily()
                    nav.persistSet(r, "qq_daily_checked_until_ts", os.time() + cdSec)
                    r.trace("qq_daily_sweep_done", {
                        claimed = confirmed,
                        cooldownSec = cdSec,
                        emptyStreak = emptyStreak,
                        backY = backY,
                        reason = confirmed > 0 and "claimed" or "unhandled_themed_subscreen",
                    })
                    return hubState
                end
                tracker.lastQqDailyExitRound = currentRound()
            end
            local confirmed = (taps > 0 and nav.isInCity(r, anchors)
                and not qqDaily.feastClaimed and not qqDaily.exploreChestClaimed)
                and math.max(qqDaily.claims, taps) or qqDaily.claims
            if confirmed > qqDaily.claims then
                summary.bankEmbassyActions = (summary.bankEmbassyActions or 0) + (confirmed - qqDaily.claims)
                qqDaily.claims = confirmed
                r.trace("qq_daily_todo_claimed", { count = confirmed, source = "instant_city_claim" })
                if qqDaily.reopenAfterTodo < 3 and not qqDaily.instantReopenDone
                    and nav.hasQuickQueueRedDot(r, anchors) then
                    qqDaily.instantReopenDone = true
                    qqDaily.reopenAfterTodo = qqDaily.reopenAfterTodo + 1
                    w62.resetQqDailyReopenFields(qqDaily)
                    r.resetStagnation()
                    r.trace("qq_daily_reopen_after_instant", {
                        claims = qqDaily.claims,
                        reopen = qqDaily.reopenAfterTodo,
                    })
                    return sQqDailyEnter
                end
            end
            local cdSec, emptyStreak = 600, 0
            if confirmed > 0 then
                w62.resetQqDailyEmptyStreak(r)
            else
                cdSec, emptyStreak = w62.advanceQqDailyEmptyCooldown(r)
            end
            resetQqDaily()
            nav.persistSet(r, "qq_daily_checked_until_ts", os.time() + cdSec)
            r.trace("qq_daily_sweep_done", {
                claimed = confirmed,
                cooldownSec = cdSec,
                emptyStreak = emptyStreak,
                reason = confirmed > 0 and "claimed" or "drawer_open_standby",
            })
            return hubState
        end
        qqDaily.openTries = 0
        qqDaily.openSettleTicks = 0
        -- If a previous `btn_qq_daily_todo_claim_green` tap completed instantly WITHOUT closing the Quick-Queue
        -- drawer, confirm that claim now!
        if qqDaily.todoTaps > qqDaily.claims then
            local delta = qqDaily.todoTaps - qqDaily.claims
            qqDaily.claims = qqDaily.todoTaps
            summary.bankEmbassyActions = (summary.bankEmbassyActions or 0) + delta
            r.trace("qq_daily_todo_claimed", { count = qqDaily.claims, source = "inline_drawer_claim" })
        end

        if not nav.isQuickQueueDailyTabActive(r, anchors) then
            qqDaily.switchTries = qqDaily.switchTries + 1
            if qqDaily.switchTries <= 2 then
                local _, via = nav.trySwitchQuickQueueToDailyTab(r, anchors, delay + 550)
                r.trace("qq_daily_switch_tab", { attempt = qqDaily.switchTries, via = via })
                return
            end
            nav.persistSet(r, "qq_daily_checked_until_ts", os.time() + 1800)
            r.trace("qq_daily_sweep_done", { claimed = qqDaily.claims, reason = "daily_tab_standby" })
            resetQqDaily()
            nav.closeQuickQueue(r, anchors, delay + 350)
            return hubState
        end

        -- Priority 1: Tap visible FREE green checkmarks (`btn_qq_daily_todo_claim_green`, max 6/visit); defer
        -- `qq_daily_todo_claimed` + `bankEmbassyActions` until the inline or subscreen claim is actually confirmed!
        if qqDaily.todoTaps < 6 and anchors.btn_qq_daily_todo_claim_green
            and r.tapAnchor("btn_qq_daily_todo_claim_green", { quiet = true, afterMs = delay + 700 }) then
            qqDaily.todoTaps = qqDaily.todoTaps + 1
            qqDaily.cityTodoSettleTicks = 0
            qqDaily.warehouseDismissTicks = 0
            qqDaily.activitySettleTicks = 0
            qqDaily.feastClaimed = false
            qqDaily.feastSettleTicks = 0
            qqDaily.exploreChestClaimed = false
            qqDaily.exploreChestDone = false
            qqDaily.exploreChestOpenTries = 0
            qqDaily.exploreChestSettleTicks = 0
            qqDaily.exploreDismissTicks = 0
            qqDaily.unhandledBackSettleTicks = 0
            qqDaily.themedSettleTicks = 0
            qqDaily.waitTicks = 0
            r.resetStagnation()
            r.trace("qq_daily_todo_tapped", { taps = qqDaily.todoTaps, scroll = qqDaily.scrollDownTries })
            return
        end

        -- Priority 2: FREE Arena daily attempts (`quick_queue_arena_go_red`, strictly WITH red dot — NEVER paid `钻石购买次数5/5`!)
        -- Wave 56.80 + Wave 56.92 (Ops Wave 57 / ISS-250404ad): `quick_queue_arena_go_red` has identical pixels to
        -- `quick_queue_daily_row_go_red` and differs ONLY by top-slot Y band! Require `scrollDownTries == 0` AND
        -- `quick_queue_arena_icon` matched within `95 * sy` of `ay` so scrolled-up rows (`史诗招募` at `y=370` on 720p)
        -- NEVER misroute into `loop_arena_enter` -> `hub_timeout`! If `quick_queue_arena_go_red` matched a non-Arena
        -- scrolled row, pass `(agx, agy)` into Priority 3 icon disambiguation below!
        local arenaHandoffUntil = tonumber(nav.persistGet(r, "arena_qq_handoff_until_ts")) or 0
        local topRowNonArenaGx, topRowNonArenaGy, topRowNonArenaGm = nil, nil, nil
        if anchors.quick_queue_arena_go_red then
            local agx, agy, agm = r.find("quick_queue_arena_go_red", { quiet = true })
            if agx and agy then
                local asy = (agm and agm.scaleY and agm.scaleY > 0) and agm.scaleY or (select(2, r.getScale()) or 1.0)
                local arenaIconMatched = false
                if qqDaily.scrollDownTries == 0 and anchors.quick_queue_arena_icon then
                    local aix, aiy = r.find("quick_queue_arena_icon", { quiet = true })
                    if aix and aiy and math.abs(aiy - agy) <= (95 * asy) then
                        arenaIconMatched = true
                    end
                end
                if arenaIconMatched then
                    local arenaCanHandoffBase = allowArena and os.time() >= arenaHandoffUntil
                    local arenaLateForHandoff = arenaCanHandoffBase and w61.checkPeriodicLateSlice(r, "arena", "qq_daily_handoff")
                    if arenaCanHandoffBase and not arenaLateForHandoff then
                        local c = qqDaily.claims
                        w62.resetQqDailyEmptyStreak(r)
                        resetQqDaily()
                        clearEmptyLock("arena", true)
                        clearCooldown("arena")
                        nav.persistSet(r, "arena_qq_handoff_until_ts", os.time() + 600)
                        nav.persistSet(r, "qq_daily_checked_until_ts", os.time() + 600)
                        r.trace("qq_daily_handoff", { target = "arena", claimed = c })
                        return sArenaEnter
                    else
                        qqDaily.sawGatedKnownRowRed = true
                        if arenaLateForHandoff then
                            qqDaily.sawArenaLateDeferred = true
                        else
                            w62.addQqDailyGatedReason(qqDaily, (not allowArena and "arena_disabled") or "arena_handoff_cooldown")
                        end
                    end
                else
                    topRowNonArenaGx, topRowNonArenaGy, topRowNonArenaGm = agx, agy, agm
                end
            end
        end

        -- Priority 3 (Wave 56.91 + Wave 56.92 + Wave 56.93 / Ops Wave 58 / ISS-605840e5):
        -- Scan ALL visible red-dot rows (top-to-bottom, up to 4 vertical bands!) and disambiguate each row's icon
        -- strictly inside THAT row's vertical ROI (`findRowIconInBand`), preventing top-down FP shadowing (e.g. Arena
        -- at y=360 shadowing Alliance Donate at y=766!) AND ensuring a gated row (e.g. Intel under `march_queue_full`)
        -- never blocks an actionable sibling row (e.g. `联盟捐献 可捐献25/25`) on the same viewport!
        do
            local redRows = {}
            local viewportHasUnhandled = false
            if topRowNonArenaGx and topRowNonArenaGy then
                redRows[#redRows + 1] = {
                    x = topRowNonArenaGx,
                    y = topRowNonArenaGy,
                    m = topRowNonArenaGm,
                }
            end
            if anchors.quick_queue_daily_row_go_red then
                local devW, devH = 1440, 3200
                if type(getScreenSize) == "function" then
                    local gw, gh = getScreenSize()
                    if tonumber(gw) and tonumber(gw) > 0 then devW = tonumber(gw) end
                    if tonumber(gh) and tonumber(gh) > 0 then devH = tonumber(gh) end
                end
                local rowSpec = anchors.quick_queue_daily_row_go_red
                local rowCapW = (rowSpec.capture and rowSpec.capture[1]) or 1440
                local rowCapH = (rowSpec.capture and rowSpec.capture[2]) or 3200
                -- Wave 56.113 (Ops Wave 78): Exact portrait short-side Unity scale parity with gmRuntime.
                local rowScale = (devW <= devH) and (devW / rowCapW) or (devH / rowCapH)
                if rowScale <= 0 then rowScale = 1.0 end
                local rowOffsetY = (devH - rowCapH * rowScale) * 0.5
                local rowReg = rowSpec.region or { 740, 1140, 888, 2160 }
                local scanCapY1 = rowReg[2] or 1140
                local scanCapY2 = rowReg[4] or 2160
                if topRowNonArenaGy then
                    local topCapY = (topRowNonArenaGy - rowOffsetY) / rowScale
                    scanCapY1 = math.max(scanCapY1, math.floor(topCapY + 130))
                end
                for _ = 1, 4 do
                    if scanCapY1 >= scanCapY2 - 40 then
                        break
                    end
                    local rx, ry, rm = r.find("quick_queue_daily_row_go_red", {
                        quiet = true,
                        region = { rowReg[1] or 740, scanCapY1, rowReg[3] or 888, scanCapY2 },
                        strictRegion = true,
                    })
                    if not rx or not ry then
                        break
                    end
                    local dup = false
                    for i = 1, #redRows do
                        if math.abs(redRows[i].y - ry) <= (65 * rowScale) then
                            dup = true
                            break
                        end
                    end
                    if not dup then
                        redRows[#redRows + 1] = { x = rx, y = ry, m = rm }
                    end
                    local hitCapY = (ry - rowOffsetY) / rowScale
                    local nextCapY1 = math.floor(hitCapY + 130)
                    if nextCapY1 <= scanCapY1 then
                        break
                    end
                    scanCapY1 = nextCapY1
                end
            end

            for rowIdx = 1, #redRows do
                local row = redRows[rowIdx]
                local gy, gm = row.y, row.m
                local sy = (gm and gm.scaleY and gm.scaleY > 0) and gm.scaleY or (select(2, r.getScale()) or 1.0)
                local rowTol = 90 * sy
                local matchedKnownRow = false

                -- 3a. Free Hero Recruit (`高级招募` OR `史诗招募` — strictly inside row band around `gy`)
                local recruitIconName = nil
                for _, cand in ipairs({
                    "quick_queue_daily_recruit_icon",
                    "quick_queue_daily_epic_recruit_icon",
                    "quick_queue_daily_epic_recruit_icon_720p",
                }) do
                    local ix, iy = findRowIconInBand(r, cand, gy, rowTol)
                    if ix and iy then
                        recruitIconName = cand
                        break
                    end
                end
                if recruitIconName then
                    matchedKnownRow = true
                    local heroCanHandoffBase = allowHero and isPolicyModuleEnabled(r, "hero") and not isEmptyLocked("hero")
                    local heroLateForHandoff = heroCanHandoffBase and w61.checkHeroLateSlice(r, "qq_daily_handoff")
                    if heroCanHandoffBase and not heroLateForHandoff then
                        local c = qqDaily.claims
                        w62.resetQqDailyEmptyStreak(r)
                        resetQqDaily()
                        clearCooldown("hero")
                        clearCooldown("hero_recruit")
                        nav.persistSet(r, "qq_daily_checked_until_ts", os.time() + 600)
                        nav.closeQuickQueue(r, anchors, delay + 550)
                        r.trace("qq_daily_handoff", { target = "hero", claimed = c, icon = recruitIconName })
                        return sHeroEnter
                    else
                        qqDaily.sawGatedKnownRowRed = true
                        if heroLateForHandoff then
                            qqDaily.sawHeroLateDeferred = true
                        else
                            w62.addQqDailyGatedReason(qqDaily, (not allowHero and "hero_disabled")
                                or (not isPolicyModuleEnabled(r, "hero") and "hero_policy_disabled")
                                or "hero_empty_locked")
                        end
                    end
                end

                -- 3b. Lighthouse Intel (`灯塔情报 情报数量N` — Wave 56.113 -69.9°C deep-blizzard-immune v3 first, v2/v1 fallback!)
                if not matchedKnownRow then
                    local intelIconName = nil
                    for _, cand in ipairs({
                        "quick_queue_daily_intel_icon_v3",
                        "quick_queue_daily_intel_icon_v2",
                        "quick_queue_daily_intel_icon",
                    }) do
                        local ix, iy = findRowIconInBand(r, cand, gy, rowTol)
                        if ix and iy then
                            intelIconName = cand
                            break
                        end
                    end
                    if intelIconName then
                        matchedKnownRow = true
                        local intelQueueFullCooling = ((tonumber(nav.persistGet(r, "intel_march_queue_full_streak")) or 0) >= 1)
                            and (not isReady("intel"))
                        local intelCanHandoffBase = allowIntel and isPolicyModuleEnabled(r, "intel")
                            and not isWildernessLocked() and not isMarchQueueFullLocked()
                            and not intelQueueFullCooling
                            and not isIntelStaminaLow()
                            and not isIntelMarchConfirmBlocked()
                            and not w62.isIntelUnwinnableLocked(r)
                        local intelLateForHandoff = intelCanHandoffBase and checkIntelLateSlice(r, "qq_daily_handoff")
                        if intelCanHandoffBase and not intelLateForHandoff then
                            local c = qqDaily.claims
                            w62.resetQqDailyEmptyStreak(r)
                            resetQqDaily()
                            nav.persistDelete(r, "intel_cleared_until_ts")
                            nav.persistDelete(r, "intel_empty_until_ts")
                            tracker.intelEmptyUntilTs = nil
                            clearEmptyLock("intel", true)
                            clearCooldown("intel")
                            nav.persistSet(r, "qq_daily_checked_until_ts", os.time() + 600)
                            nav.closeQuickQueue(r, anchors, delay + 350)
                            tracker.intelRanThisSlice = true
                            r.trace("qq_daily_handoff", { target = "intel", claimed = c, icon = intelIconName })
                            return sIntelEnter
                        else
                            qqDaily.sawGatedKnownRowRed = true
                            if intelLateForHandoff then
                                qqDaily.sawIntelLateDeferred = true
                            else
                                w62.addQqDailyGatedReason(qqDaily, (not allowIntel and "intel_disabled")
                                    or (not isPolicyModuleEnabled(r, "intel") and "intel_policy_disabled")
                                    or (isWildernessLocked() and "wilderness_locked")
                                    or (isMarchQueueFullLocked() and "march_queue_full")
                                    or (isIntelMarchConfirmBlocked() and "intel_march_confirm_blocked")
                                    or (w62.isIntelUnwinnableLocked(r) and "intel_only_unwinnable_pins")
                                    or (intelQueueFullCooling and "march_queue_full")
                                    or "intel_stamina_low")
                            end
                        end
                    end
                end

                -- 3c. Alliance Tech Donate (`联盟捐献 可捐献N/25` — Wave 56.114 Ops Wave 79 / mumu1:ISS-275cc162:
                -- checked BEFORE Arena so scrolled-up `联盟捐献` in top slot NEVER hijacks into `qq_daily_handoff:to_arena`!)
                if not matchedKnownRow then
                    local allianceIconName = nil
                    for _, cand in ipairs({
                        "quick_queue_daily_alliance_icon_v4",
                        "quick_queue_daily_alliance_icon_v3",
                        "quick_queue_daily_alliance_icon_v2",
                        "quick_queue_daily_alliance_icon",
                    }) do
                        local ix, iy = findRowIconInBand(r, cand, gy, rowTol)
                        if ix and iy then
                            allianceIconName = cand
                            break
                        end
                    end
                    if allianceIconName then
                        matchedKnownRow = true
                        local allianceCanHandoffBase = allowDaily and isPolicyModuleEnabled(r, "alliance")
                            and not isPolicyCooldownActive(r, "alliance")
                            and not isPolicyCooldownActive(r, "alliance.tech_donate")
                            and not isEmptyLocked("alliance")
                        local allianceLateForHandoff = allianceCanHandoffBase
                            and w61.checkHubLateSlice(r, "alliance", "city_queue", "qq_daily_handoff")
                        if allianceCanHandoffBase and not allianceLateForHandoff then
                            local c = qqDaily.claims
                            w62.resetQqDailyEmptyStreak(r)
                            resetQqDaily()
                            clearCooldown("alliance")
                            nav.persistDelete(r, "alliance_late_deferred_ts")
                            nav.persistSet(r, "last_alliance_dispatch_ts", os.time())
                            nav.persistSet(r, "qq_daily_checked_until_ts", os.time() + 600)
                            nav.closeQuickQueue(r, anchors, delay + 350)
                            r.trace("qq_daily_handoff", { target = "alliance", claimed = c, icon = allianceIconName })
                            return sAllianceEnter
                        else
                            qqDaily.sawGatedKnownRowRed = true
                            if allianceLateForHandoff then
                                qqDaily.sawAllianceLateDeferred = true
                            else
                                w62.addQqDailyGatedReason(qqDaily, (not allowDaily and "daily_disabled")
                                    or (not isPolicyModuleEnabled(r, "alliance") and "alliance_policy_disabled")
                                    or (isPolicyCooldownActive(r, "alliance.tech_donate") and "alliance_tech_donate_cooldown")
                                    or (isPolicyCooldownActive(r, "alliance") and "alliance_policy_cooldown")
                                    or "alliance_empty_locked")
                            end
                        end
                    end
                end

                -- 3d. Arena (`竞技场`, strictly inside row band around `gy`, ONLY on unscrolled top viewport & AFTER Alliance!)
                if not matchedKnownRow and qqDaily.scrollDownTries == 0 then
                    local aix, aiy = findRowIconInBand(r, "quick_queue_arena_icon", gy, rowTol)
                    if aix and aiy then
                        matchedKnownRow = true
                        local arenaCanHandoffBase = allowArena and os.time() >= arenaHandoffUntil
                        local arenaLateForHandoff = arenaCanHandoffBase and w61.checkPeriodicLateSlice(r, "arena", "qq_daily_handoff")
                        if arenaCanHandoffBase and not arenaLateForHandoff then
                            local c = qqDaily.claims
                            w62.resetQqDailyEmptyStreak(r)
                            resetQqDaily()
                            clearEmptyLock("arena", true)
                            clearCooldown("arena")
                            nav.persistSet(r, "arena_qq_handoff_until_ts", os.time() + 600)
                            nav.persistSet(r, "qq_daily_checked_until_ts", os.time() + 600)
                            r.trace("qq_daily_handoff", { target = "arena", claimed = c })
                            return sArenaEnter
                        else
                            qqDaily.sawGatedKnownRowRed = true
                            if arenaLateForHandoff then
                                qqDaily.sawArenaLateDeferred = true
                            else
                                w62.addQqDailyGatedReason(qqDaily, (not allowArena and "arena_disabled") or "arena_handoff_cooldown")
                            end
                        end
                    end
                end

                if not matchedKnownRow then
                    viewportHasUnhandled = true
                end
            end
            -- Wave 56.113 (Ops Wave 78 / mumu2:ISS-dbb2e226): Absorb 1 bounded transient snowflake / scroll-bounce
            -- settle tick per scroll viewport (max 2/visit) BEFORE committing `sawUnhandledRowRed = true`, preventing
            -- 1-frame blizzard particle occlusions from poisoning `daily_standby_unactionable_red` while preserving
            -- genuine unknown red-dot rows on the immediate retry tick!
            if viewportHasUnhandled then
                if (qqDaily.rowIconSettleScroll or -1) ~= qqDaily.scrollDownTries
                    and (qqDaily.rowIconSettleCount or 0) < 2 then
                    qqDaily.rowIconSettleScroll = qqDaily.scrollDownTries
                    qqDaily.rowIconSettleCount = (qqDaily.rowIconSettleCount or 0) + 1
                    r.heartbeat("qq_daily_row_icon_settle")
                    r.sleep(450)
                    return
                end
                qqDaily.sawUnhandledRowRed = true
            end
        end

        -- Priority 4 (Wave 56.84 / Ops Wave 49 / ISS-17f135a6): Bounded downward scroll inside Tab 3 (`日常`, max 2 scrolls)
        -- to reach below-the-fold claimable/actionable rows (`每日活跃激励 可领取`, `灯塔情报`, `仓库补给`, `丰盛的招待`)!
        -- Only scrolls when zero green checkmarks have been claimed on the current viewport, OR to check lower rows
        -- before backing off when nothing else was found on the top viewport.
        if qqDaily.scrollDownTries < 2 and qqDaily.claims < 6 then
            qqDaily.scrollDownTries = qqDaily.scrollDownTries + 1
            local _, via = sharedQueue.scrollDailyTabDown(r, anchors, { delayMs = delay + 450 })
            r.trace("qq_daily_scroll_down", {
                attempt = qqDaily.scrollDownTries,
                via = via or "",
                claims = qqDaily.claims,
            })
            return
        end

        local finalClaimed = qqDaily.claims
        local finalScrolls = qqDaily.scrollDownTries
        local unhandledRed = qqDaily.sawUnhandledRowRed == true
        local gatedKnownRowRed = qqDaily.sawGatedKnownRowRed == true
        local anyLateHandoffDeferred = qqDaily.sawIntelLateDeferred or qqDaily.sawHeroLateDeferred
            or qqDaily.sawArenaLateDeferred or qqDaily.sawAllianceLateDeferred
        local gatedReason = qqDaily.sawIntelLateDeferred and "intel_late_slice_deferred"
            or (qqDaily.sawHeroLateDeferred and "hero_late_slice_deferred"
                or (qqDaily.sawArenaLateDeferred and "arena_late_slice_deferred"
                    or (qqDaily.sawAllianceLateDeferred and "alliance_late_slice_deferred" or qqDaily.gatedReason)))
        local emptyStreak = 0
        if finalClaimed > 0 then
            w62.resetQqDailyEmptyStreak(r)
        else
            emptyStreak = tonumber(nav.persistGet(r, "qq_daily_empty_streak")) or 0
        end
        -- Wave 56.115 (Ops Wave 80 / mumu1:ISS-d12dbb9e):
        --   - `claimed > 0`: `600s` (10m, safely below 900s `QUICK_QUEUE_DAILY_RED_DOT_PERSISTENT` floor!).
        --   - `claimed == 0` & late-slice deferred: `35s` (fresh start next slice).
        --   - `claimed == 0` & transient known gate (`march_queue_full`/`intel_march_confirm_blocked`/`arena_handoff_cooldown`/`intel_stamina_low`): `900s` (15m).
        --   - Pure policy-gated / 0-daily-red-dot / unhandled-red standby: `1800s` (30m).
        local cdSec = 1800
        if finalClaimed > 0 then
            cdSec = 600
        elseif anyLateHandoffDeferred then
            cdSec = 35
        elseif gatedKnownRowRed and not unhandledRed and w62.hasTransientQqDailyGate(qqDaily.gatedReasons) then
            cdSec = 900
        end
        -- Wave 56.94 (Ops Wave 59 / mumu1 afaa): Emit canonical `daily_standby` when only known gated rows
        -- (`gatedKnownRowRed=true`, `unhandledRowRed=false`) remain, preserving `gatedKnownRowRed` & `gatedReason`
        -- for telemetry while aligning with `gameProfile.js` busy-neutral `qq_daily_sweep_done:daily_standby`!
        local doneReason = finalClaimed > 0 and "claimed"
            or (unhandledRed and "daily_standby_unactionable_red" or "daily_standby")
        nav.persistSet(r, "qq_daily_checked_until_ts", os.time() + cdSec)
        r.trace("qq_daily_sweep_done", {
            claimed = finalClaimed,
            scrolls = finalScrolls,
            unhandledRowRed = unhandledRed,
            gatedKnownRowRed = gatedKnownRowRed,
            gatedReason = gatedReason,
            cooldownSec = cdSec,
            emptyStreak = emptyStreak,
            reason = doneReason,
        })
        resetQqDaily()
        nav.closeQuickQueue(r, anchors, delay + 350)
        return hubState
    end)

    sQuickTroopsEnter = modCityOps.registerQuickTroopsFlow(rt, tracker, anchors, {
        prefix = "loop_quick_troops",
        onEmptyVisit = function(r, reason)
            local sec, streak = markEmptyBackoff("troops", 120, 300)
            r.trace("troops_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
        end,
        onBusy = function(r, reason)
            markTroopsBusy(r, reason)
        end,
        onDone = function(r, reason, trained)
            standbyWokenInSlice["troops"] = true
            if (tonumber(trained) or 0) == 0
                and type(reason) == "string"
                and (string.find(reason, "already_training", 1, true) ~= nil
                    or string.find(reason, "busy", 1, true) ~= nil)
                and not isTroopsBusyLocked() then
                markTroopsBusy(r, reason)
            end
        end,
        onQuickQueueBusyHandoff = function(r, caller, busyReason)
            return inspectOpenQuickQueueHandoff(r, caller, busyReason)
        end,
        onResourceShortage = function(r, reason)
            local sec, streak = markEmptyBackoff("troops", 120, 300)
            r.trace("troops_resource_shortage_cooldown", { reason = reason or "resource_shortage", cooldownSec = sec, streak = streak })
            if allowGather and not isWildernessLocked() and not isMarchQueueFullLocked() then
                wakeGatherForShortage(r, "troops_resource_shortage")
            end
        end,
        nextState = hubState,
        summary = summary,
    })

    local sHospitalEnter, sHospitalAct = modHospital.registerHospitalFlow(rt, tracker, anchors, {
        prefix = "loop_hospital",
        onEmptyVisit = function(r, reason)
            local sec, streak = markEmptyBackoff("hospital", 180, 600)
            r.trace("hospital_empty_visit_backoff", { reason = reason or "no_wounded", cooldownSec = sec, streak = streak })
        end,
        onResourceShortage = function(r, reason)
            local sec, streak = markEmptyBackoff("hospital", 180, 600)
            r.trace("hospital_resource_shortage_cooldown", { reason = reason or "resource_shortage", cooldownSec = sec, streak = streak })
            if allowGather and not isWildernessLocked() and not isMarchQueueFullLocked() then
                wakeGatherForShortage(r, "hospital_resource_shortage")
            end
        end,
        nextState = hubState,
        summary = summary,
    })

    sArenaEnter, sArenaHub, w62.sArenaCombat = modArena.registerArenaFlow(rt, tracker, anchors, {
        prefix = "loop_arena",
        maxBattles = tonumber(opts.maxArenaBattles) or 2,
        getSliceElapsedSec = (not (opts.disableSlicePeriodicBudget == true or opts.disableSliceHubBudget == true))
            and getSliceElapsedSec or nil,
        maxNextBattleSliceSec = tonumber(opts.maxArenaNextBattleSliceSec) or 45,
        onDailyDone = function(r, reason)
            markCooldown("arena", 3600, 21600)
            setEmptyUntil("arena", os.time() + 21600)
            r.trace("arena_daily_done_cooldown", { reason = reason or "daily_done", cooldownSec = 21600 })
        end,
        onLocked = function(r, reason)
            markCooldown("arena", 3600, 21600)
            setEmptyUntil("arena", os.time() + 21600)
            r.trace("arena_locked_cooldown", { reason = reason or "arena_locked", cooldownSec = 21600 })
        end,
        onEmptyVisit = function(r, reason)
            local sec, streak = markEmptyBackoff("arena", 1800, 3600)
            r.trace("arena_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
        end,
        nextState = hubState,
        summary = summary,
    })
    tracker.hasArenaCombatResume = (w62.sArenaCombat ~= nil)

    local sStoreEnter = modStore.registerStoreFlow(rt, tracker, anchors, {
        prefix = "loop_store",
        maxStoreTrades = tonumber(opts.maxStoreTrades) or 6,
        maxStoreFreeRefreshes = tonumber(opts.maxStoreFreeRefreshes) or 2,
        onDone = function(r, reason)
            markCooldown("store", 1800, 14400)
            setEmptyUntil("store", os.time() + 14400)
            r.trace("store_cooldown_set", { reason = reason, cooldownSec = 14400 })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sWorldGatherEnter = modGather.registerWorldGatherFlow(rt, tracker, anchors, {
        prefix = "loop_gather",
        onEmptyVisit = function(r, reason)
            local sec, streak = markEmptyBackoff("gather", 120, 300)
            r.trace("gather_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
        end,
        onQueueFull = function(r, sec, reason, streak)
            local cdSec = math.max(tonumber(sec) or 0, resolvePolicyCooldownSec(r, "gather", 180))
            local prevUntil = tonumber(nav.persistGet(r, "march_queue_full_until_ts")) or 0
            local targetUntil = os.time() + cdSec
            if targetUntil > prevUntil then
                nav.persistSet(r, "march_queue_full_until_ts", targetUntil)
            end
            markCooldown("gather", math.max(90, math.floor(cdSec / 2)), cdSec)
            r.trace("gather_march_queue_full_cooldown", {
                reason = reason or "queue_full",
                cooldownSec = cdSec,
                streak = tonumber(streak) or 1,
            })
        end,
        onQueueReserved = function(r, sec, reason, used, cap, reservedSlots)
            -- Wave 56.94 (Ops Wave 59 / ISS-5cd2fccb): Leave reserved slot(s) FREE for `guide` beast hunts!
            -- Cool ONLY `gather` (NEVER setting `march_queue_full_until_ts`!) and wake `guide` if ready.
            local cdSec = math.max(120, math.min(tonumber(sec) or 240, 240))
            markCooldown("gather", math.max(60, math.floor(cdSec / 2)), cdSec)
            if isGuideWorldQuestNeedsMarch() and not isEmptyLocked("guide") and not isPolicyCooldownActive(r, "guide") then
                clearCooldown("guide")
            end
            r.trace("gather_march_slot_reserved_for_guide", {
                reason = reason or "reserved_for_guide",
                cooldownSec = cdSec,
                used = used,
                max = cap,
                reservedSlots = reservedSlots,
            })
        end,
        onConfirmBlocked = function(r, sec, reason)
            local cdSec = math.max(120, math.min(tonumber(sec) or 240, 300))
            markCooldown("gather", math.max(60, math.floor(cdSec / 2)), cdSec)
            r.trace("gather_march_deploy_confirm_cooldown", {
                reason = reason or "march_deploy_confirm_blocked",
                cooldownSec = cdSec,
            })
        end,
        nextState = hubState,
        summary = summary,
    })

    local sChiefOrdersEnter = modCityOps.registerChiefOrderFlow(rt, tracker, anchors, {
        prefix = "loop_chief_orders",
        nextState = hubState,
        summary = summary,
        maxEnacts = 4,
        onEnacted = function(r, enactedCount, cdSec)
            local sec = math.max(3600, tonumber(cdSec) or resolvePolicyCooldownSec(r, "chief_orders", 3600))
            clearEmptyLock("chief_orders", true)
            markCooldown("chief_orders", math.max(1800, math.floor(sec / 2)), sec)
            r.trace("chief_orders_enacted_cooldown", { enactedCount = enactedCount or 0, cooldownSec = sec })
        end,
        onEmptyVisit = function(r, reason, minEmptySec)
            local baseEmpty = math.max(3600, tonumber(minEmptySec) or resolvePolicyCooldownSec(r, "chief_orders", 3600))
            local sched = { baseEmpty, math.min(14400, baseEmpty * 2), math.max(14400, baseEmpty * 4) }
            local sec, streak = markEmptyBackoff("chief_orders", math.max(1800, math.floor(baseEmpty / 2)), baseEmpty, sched)
            r.trace("chief_orders_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
            return sec, streak
        end,
        isConstructionBusy = function()
            return tracker.furnaceBusyWaitingSpeedup == true
                or isConstructionBusyLocked()
                or not isReady("furnace")
        end,
    })

    sResearchEnter = modResearch.registerFlow(rt, tracker, anchors, {
        prefix = "loop_research",
        nextState = hubState,
        summary = summary,
        onBusy = function(r, reason, sec)
            if reason == "research_started" then
                markResearchBusy(r, reason, nil, { resetStreak = true })
            elseif reason == "prereq_locked_builder_busy" then
                markResearchBusy(r, reason, sec)
            else
                markResearchBusy(r, reason)
            end
        end,
        onQuickQueueBusyHandoff = function(r, caller, busyReason)
            return inspectOpenQuickQueueHandoff(r, caller, busyReason)
        end,
        shouldYieldForSliceBudget = function(r)
            if not w61.sliceResearchBudgetEnabled then
                return false
            end
            return w61.shouldYieldMidFlow(r, 68, 6.0)
        end,
        onSliceBudgetYield = function(r, reason)
            standbyWokenInSlice["research"] = true
            markCooldown("research", 15, 45)
            if r then
                r.trace("research_slice_budget_cooldown", {
                    reason = reason or "slice_budget_busy",
                    cooldownSec = 45,
                })
            end
        end,
        onNoEligibleTech = function(r, info)
            local reason = (type(info) == "table" and info.reason) or "no_eligible_tech"
            if reason == "prereq_locked_slice_budget" or reason == "slice_budget_busy" then
                standbyWokenInSlice["research"] = true
                markCooldown("research", 15, 45)
                if r then
                    r.trace("research_slice_budget_cooldown", { reason = reason, cooldownSec = 45 })
                end
                return
            end
            local sec, streak = markEmptyBackoff("research", 150, 600)
            if reason == "prereq_locked_builder_busy" then
                tracker.researchPrereqLocked = true
            end
            if r then
                r.trace("research_empty_visit_backoff", {
                    reason = reason,
                    cooldownSec = sec,
                    streak = streak,
                    prereqLocked = type(info) == "table" and info.prereqLocked or 0,
                    tried = type(info) == "table" and info.tried or 0,
                    builder1Busy = type(info) == "table" and info.builder1Busy == true or false,
                })
            end
        end,
        onAcademyPrereqJump = function()
            tracker.cameraCenteredOnBuilding = true
            tracker.researchPrereqLocked = false
            nav.persistDelete(rt, "research_prereq_locked_until_ts_v2")
            nav.persistDelete(rt, "research_busy_until_ts")
            clearEmptyLock("research", true)
            clearCooldown("furnace")
            local jumpStreak = (tonumber(nav.persistGet(rt, "research_academy_jump_streak")) or 0) + 1
            nav.persistSet(rt, "research_academy_jump_streak", jumpStreak)
            local researchCd = (jumpStreak >= 2) and 600 or 180
            markCooldown("research", math.max(60, math.floor(researchCd / 2)), researchCd)
        end,
    })

    sFurnaceClimb = modCityOps.registerFurnaceClimbFlow(rt, tracker, anchors, {
        prefix = "loop_furnace",
        nextState = hubState,
        summary = summary,
        maxSteps = furnaceClimbSteps,
        tapCenterOnOpen = not allowGuide,
        onBusy = function(r, busyReason)
            if busyReason == "quick_queue_builder1_busy" then
                clearFurnacePrereqTroopsHold(r, "quick_queue_builder1_busy")
            end
            local buildSpAllowed = r and type(r.canSpend) == "function"
                and select(1, r.canSpend("speedup.build", {
                    edgeId = "edge:speedup.build->building_upgrade",
                    context = "furnace_climb",
                })) or false
            if (not buildSpAllowed) or tracker.speedupsExhausted then
                -- Wave 56.79 + Wave 56.86: Persist escalating `construction_busy_until_ts` (`360->540->720s`)
                -- when Builder 1 is busy and build speedups are policy-denied/exhausted!
                markConstructionBusy(r, busyReason or "quick_queue_builder1_busy", nil, { useSchedule = true })
            else
                markCooldown("furnace", 30, 240)
            end
        end,
        onQuickQueueBusyHandoff = function(r, caller, busyReason)
            return inspectOpenQuickQueueHandoff(r, caller, busyReason)
        end,
        onDone = function(r, reason)
            tracker.furnaceUpgradeSheetNoAction = false
            -- Wave 56.76 + Wave 56.77 + Wave 56.86 + Wave 56.91: Starting a city upgrade opens new survivor slots,
            -- resets `construction_busy_streak` to 0, and immediately clears any active `furnace_prereq_troops_hold`!
            if (summary.cityUpgradesStarted or 0) > (tracker._lastSeenCityUpgrades or 0) then
                tracker._lastSeenCityUpgrades = summary.cityUpgradesStarted or 0
                tracker._furnaceSelfProgress = true
                nav.persistDelete(r, "furnace_last_empty_reason")
                resetBusyStreak(r, "construction_busy_streak")
                w62.clearGuideQuestNeedsBuilder(r)
                clearEmptyLock("survivors", true)
                clearFurnacePrereqTroopsHold(r, "city_upgrade_started")
            end
            if reason == "upgrade_started_speedup_denied" then
                tracker._furnaceSelfProgress = true
                nav.persistDelete(r, "furnace_last_empty_reason")
                clearFurnacePrereqTroopsHold(r, "upgrade_started_speedup_denied")
                -- Persist fresh streak-1 (360s) busy lock silently (without emitting rollback event `construction_busy_cooldown`
                -- within `confirmPromoteWindowRounds=2` of `city_ops_building_upgrade`, preserving `S` verdict!).
                markConstructionBusy(r, "upgrade_started_speedup_denied", nil, {
                    resetStreak = true,
                    silent = true,
                    useSchedule = true,
                })
                return
            end
            if reason == "prereq_training_busy" then
                nav.persistDelete(r, "furnace_last_empty_reason")
                -- Wave 56.89 + Wave 56.91 + Wave 56.100 (Ops Wave 54/56/65): Builder 1 was confirmed IDLE, blocked only
                -- by a prerequisite barracks training troops -> clear construction busy lock, persist bounded 1h
                -- `furnace_prereq_troops_hold_until_ts` so `quick_troops` will NOT re-queue that barracks, AND persist
                -- `furnace_prereq_training_busy_until_ts` (escalating `300->600->900->1200s` when `speedup.train`/
                -- `speedup.build` is policy-denied/exhausted; `180s` when speedups are allowed) gating standby_wake & QQ handoff!
                nav.persistDelete(r, "construction_busy_until_ts")
                nav.persistDelete(r, "guide_construction_busy_until_ts")
                w62.clearGuideQuestNeedsBuilder(r)
                resetBusyStreak(r, "construction_busy_streak")
                nav.persistSet(r, "furnace_prereq_troops_hold_until_ts", os.time() + 3600)
                r.trace("furnace_prereq_troops_hold_set", { holdSec = 3600, reason = "prereq_training_busy" })
                local trainSpAllowed = r and type(r.canSpend) == "function"
                    and select(1, r.canSpend("speedup.train", {
                        edgeId = "edge:speedup.train->troop_power",
                        context = "furnace_climb",
                    })) or false
                local buildSpAllowed = r and type(r.canSpend) == "function"
                    and select(1, r.canSpend("speedup.build", {
                        edgeId = "edge:speedup.build->building_upgrade",
                        context = "furnace_climb",
                    })) or false
                local policyDenied = (not trainSpAllowed) or (not buildSpAllowed) or (tracker.speedupsExhausted == true)
                local cdSec, streak
                if policyDenied then
                    cdSec, streak = advanceBusyStreak(
                        r,
                        "furnace_prereq_training_busy_streak",
                        w62.FURNACE_PREREQ_TRAINING_BUSY_SCHEDULE_DENIED,
                        false
                    )
                else
                    streak = (tonumber(nav.persistGet(r, "furnace_prereq_training_busy_streak")) or 0) + 1
                    nav.persistSet(r, "furnace_prereq_training_busy_streak", streak)
                    cdSec = 180
                end
                nav.persistSet(r, "furnace_prereq_training_busy_until_ts", os.time() + cdSec)
                markCooldown("furnace", math.max(90, math.floor(cdSec / 2)), cdSec)
                standbyWokenInSlice["furnace"] = true
                r.trace("furnace_prereq_training_busy_cooldown", {
                    cooldownSec = cdSec,
                    constructionBusy = false,
                    streak = streak,
                    policyDenied = policyDenied,
                })
                return
            end
            if reason == "construction_tutorial_policy_wait" then
                nav.persistDelete(r, "furnace_last_empty_reason")
                return
            end
            if reason ~= "quick_queue_tab_timeout" and reason ~= "cannot_orient_city" and reason ~= "budget_reached" then
                clearFurnacePrereqTroopsHold(r, reason or "furnace_clean_exit")
            end
            -- Wave 56.50–51 (ISS-6b0c58ad / mumu2 ISS-497c2f24) + Wave 56.130 (Ops Wave 95 / ISS-51b59cbf):
            -- Apply escalating backoff and persist `furnace_last_empty_reason` so unrelated `guide` progress cannot wipe it!
            if reason == "furnace_climb_speedup_empty_yield" or reason == "quick_queue_tab_timeout" then
                local fSec, fStreak = markEmptyBackoff("furnace", 150, 300, { 300, 600, 1200 })
                nav.persistSet(r, "furnace_last_empty_reason", reason)
                r.trace("furnace_empty_visit_backoff", {
                    reason = reason,
                    cooldownSec = fSec,
                    streak = fStreak,
                    preExplore = tracker.preExploreEarlyGame == true,
                })
                return
            end
            if reason == "furnace_not_centered_yield"
                or reason == "non_build_screen_yield"
                or reason == "furnace_upgrade_sheet_no_action"
                or reason == "furnace_furniture_drawer_empty" then
                local sec, streak = markEmptyBackoff("furnace", 120, 300)
                nav.persistSet(r, "furnace_last_empty_reason", reason)
                r.trace("furnace_empty_visit_backoff", {
                    reason = reason,
                    cooldownSec = sec,
                    streak = streak,
                    preExplore = tracker.preExploreEarlyGame == true,
                })
            elseif reason == "resources_exhausted" then
                nav.persistDelete(r, "furnace_last_empty_reason")
                if allowBag and isReady("bag_refill") and not isEmptyLocked("bag") then
                    markCooldown("furnace", 35, 90)
                    r.trace("furnace_resource_shortage_cooldown", { mode = "await_bag_refill", cooldownSec = 90 })
                else
                    tracker.needResourceRefill = false
                    local sec, streak = markEmptyBackoff("furnace", 120, 300)
                    r.trace("furnace_resource_shortage_cooldown", { mode = "bag_exhausted_backoff", cooldownSec = sec, streak = streak })
                    if allowGather and not isWildernessLocked() and not isMarchQueueFullLocked() then
                        wakeGatherForShortage(r, "furnace_resources_exhausted")
                    end
                end
            else
                nav.persistDelete(r, "furnace_last_empty_reason")
                markCooldown("furnace", 25, 180)
            end
        end,
    })

    modGuide.register(rt, tracker, anchors, {
        exploreState = "exploration_battle",
        returnState = hubState,
        budgetRounds = guideBudgetRounds,
        summary = summary,
        shouldDeferExploreHub = function(r)
            if not allowExplore then
                return true, "explore_disabled"
            end
            if not isPolicyModuleEnabled(r, "explore") or not select(1, modExplore.readExplorePolicy(r)) then
                return true, "explore_policy_disabled"
            end
            if isExploreDefeatLocked() then
                return true, "explore_defeat_locked"
            end
            if w61.checkExploreLateSlice(r, "guide_explore_hub") then
                return true, "explore_late_slice_deferred"
            end
            return false, nil
        end,
        shouldDeferHeroScreen = function(r)
            if not allowHero then
                return true, "hero_disabled"
            end
            if not isPolicyModuleEnabled(r, "hero") or not select(1, modHero.readHeroPolicy(r)) then
                return true, "hero_policy_disabled"
            end
            local handoffEmptyUntil = tonumber(nav.persistGet(r, "guide_hero_handoff_empty_until_ts"))
            if type(handoffEmptyUntil) == "number" and os.time() < handoffEmptyUntil then
                return true, "hero_handoff_empty_cooling"
            end
            return false, nil
        end,
        onConstructionBusy = function(r)
            markConstructionBusy(r, "guide_construction_busy", nil, { fromGuide = true })
        end,
        onYield = function(r, reason)
            if reason == "hero_screen_handoff" then
                w62.clearGuideQuestNeedsBuilder(r)
                w62.clearGuideQuestNeedsExplore(r)
                clearEmptyLock("hero", true)
                clearCooldown("hero")
                clearPolicyCooldown(r, "hero")
                tracker._heroFromGuideHandoff = true
                markCooldown("guide", 30, 60)
                r.trace("guide_hero_screen_handoff_dispatch", { guideCooldownSec = 60 })
                return
            end
            if reason == "hero_screen_deferred" then
                w62.clearGuideQuestNeedsBuilder(r)
                w62.clearGuideQuestNeedsExplore(r)
                local gSec, gStreak = markEmptyBackoff("guide", 150, 300, { 300, 600, 1200 })
                if type(r.markModuleCondition) == "function" then
                    r.markModuleCondition("guide_progression", "empty_backoff", { cooldownSec = gSec })
                end
                nav.persistSet(r, "guide_last_empty_reason", reason)
                r.trace("guide_hero_screen_deferred_cooldown", {
                    reason = reason,
                    cooldownSec = gSec,
                    streak = gStreak,
                })
                return
            end
            if reason == "explore_hub_handoff" then
                w62.clearGuideQuestNeedsBuilder(r)
                local prevNeedExploreUntil = tonumber(nav.persistGet(r, "guide_quest_needs_explore_until_ts")) or 0
                local targetNeedExploreUntil = os.time() + w62.GUIDE_QUEST_NEEDS_EXPLORE_TTL_SEC
                if targetNeedExploreUntil > prevNeedExploreUntil then
                    nav.persistSet(r, "guide_quest_needs_explore_until_ts", targetNeedExploreUntil)
                end
                clearEmptyLock("explore", true)
                clearCooldown("explore")
                markCooldown("guide", 30, 60)
                r.trace("guide_explore_hub_handoff_dispatch", { guideCooldownSec = 60 })
                return
            end
            if reason == "explore_hub_late_deferred" then
                w62.clearGuideQuestNeedsBuilder(r)
                local prevNeedExploreUntil = tonumber(nav.persistGet(r, "guide_quest_needs_explore_until_ts")) or 0
                local targetNeedExploreUntil = os.time() + w62.GUIDE_QUEST_NEEDS_EXPLORE_TTL_SEC
                if targetNeedExploreUntil > prevNeedExploreUntil then
                    nav.persistSet(r, "guide_quest_needs_explore_until_ts", targetNeedExploreUntil)
                end
                markCooldown("guide", 18, 35)
                r.trace("guide_explore_hub_deferred_cooldown", { reason = reason, cooldownSec = 35 })
                return
            end
            if reason == "explore_hub_disabled" then
                w62.clearGuideQuestNeedsBuilder(r)
                local prevNeedExploreUntil = tonumber(nav.persistGet(r, "guide_quest_needs_explore_until_ts")) or 0
                local targetNeedExploreUntil = os.time() + w62.GUIDE_QUEST_NEEDS_EXPLORE_TTL_SEC
                if targetNeedExploreUntil > prevNeedExploreUntil then
                    nav.persistSet(r, "guide_quest_needs_explore_until_ts", targetNeedExploreUntil)
                end
                markCooldown("guide", 150, 300)
                r.trace("guide_explore_hub_deferred_cooldown", { reason = reason, cooldownSec = 300 })
                return
            end
            if reason == "explore_defeat_cooldown" or reason == "explore_defeat_yield" then
                w62.clearGuideQuestNeedsBuilder(r)
                if not isExploreDefeatLocked() and exploreDefeatCooldownSec > 0 then
                    nav.persistSet(r, "explore_defeat_until_ts", os.time() + exploreDefeatCooldownSec)
                end
                local defeatUntil = tonumber(nav.persistGet(r, "explore_defeat_until_ts")) or (os.time() + exploreDefeatCooldownSec)
                nav.persistSet(r, "guide_explore_blocked_until_ts", defeatUntil)
                local prevNeedExploreUntil = tonumber(nav.persistGet(r, "guide_quest_needs_explore_until_ts")) or 0
                local targetNeedExploreUntil = math.max(defeatUntil, os.time() + w62.GUIDE_QUEST_NEEDS_EXPLORE_TTL_SEC)
                if targetNeedExploreUntil > prevNeedExploreUntil then
                    nav.persistSet(r, "guide_quest_needs_explore_until_ts", targetNeedExploreUntil)
                end
                local remSec = isExploreDefeatLocked()
                    and math.max(180, defeatUntil - os.time())
                    or exploreDefeatCooldownSec
                markCooldown("explore", math.max(exploreDefeatCooldownRounds, math.floor(remSec / 2)), remSec)
                markCooldown("guide", math.max(guideDefeatCooldownRounds, math.floor(remSec / 2)), remSec)
                armPostDefeatHeroCheck(r)
                return
            end
            if reason == "troop_training_busy" then
                w62.clearGuideQuestNeedsBuilder(r)
                w62.clearGuideQuestNeedsExplore(r)
                markCooldown("troops", 45, 180)
                markCooldown("guide", 15, 60)
                r.trace("guide_troop_training_busy_cooldown", {})
                return
            end
            if reason == "march_queue_full" then
                local gatherCd = math.max(480, resolvePolicyCooldownSec(r, "gather", 480))
                local targetUntil = os.time() + gatherCd
                local prevUntil = tonumber(nav.persistGet(r, "march_queue_full_until_ts")) or 0
                if targetUntil > prevUntil then
                    nav.persistSet(r, "march_queue_full_until_ts", targetUntil)
                end
                local prevNeedUntil = tonumber(nav.persistGet(r, "guide_world_quest_needs_march_until_ts")) or 0
                local targetNeedUntil = os.time() + math.max(gatherCd, 1800)
                if targetNeedUntil > prevNeedUntil then
                    nav.persistSet(r, "guide_world_quest_needs_march_until_ts", targetNeedUntil)
                end
                nav.persistDelete(r, "guide_construction_busy_until_ts")
                w62.clearGuideQuestNeedsBuilder(r)
                w62.clearGuideQuestNeedsExplore(r)
                markCooldown("guide", math.max(120, math.floor(gatherCd / 2)), gatherCd)
                markCooldown("gather", math.max(240, math.floor(gatherCd / 2)), gatherCd)
                markCooldown("intel", math.max(240, math.floor(gatherCd / 2)), gatherCd)
                r.trace("march_queue_full_cooldown", { cooldownSec = gatherCd, guideCooldownSec = gatherCd })
                return
            end
            if reason == "march_deploy_confirm_blocked" then
                w62.clearGuideQuestNeedsBuilder(r)
                w62.clearGuideQuestNeedsExplore(r)
                markCooldown("guide", 90, 240)
                r.trace("guide_march_deploy_confirm_cooldown", { cooldownSec = 240 })
                return
            end
            if reason == "intel_handoff" then
                w62.clearGuideQuestNeedsBuilder(r)
                w62.clearGuideQuestNeedsExplore(r)
                local intelEmptySaved = tonumber(nav.persistGet(r, "intel_empty_until_ts"))
                local intelEmptyLocked = isEmptyLocked("intel")
                    or (type(intelEmptySaved) == "number" and os.time() < intelEmptySaved)
                if intelEmptyLocked then
                    local gSec, gStreak = markEmptyBackoff("guide", 150, 300)
                    r.trace("guide_intel_waiting_refresh_cooldown", { source = "handoff_blocked_empty", cooldownSec = gSec, streak = gStreak })
                    return
                end
                if isMarchQueueFullLocked() then
                    local qUntil = tonumber(nav.persistGet(r, "march_queue_full_until_ts")) or 0
                    local qRem = math.min(480, math.max(120, qUntil - os.time()))
                    markCooldown("guide", math.max(60, math.floor(qRem / 2)), qRem)
                    r.trace("guide_intel_waiting_refresh_cooldown", { source = "handoff_blocked_march_queue_full", cooldownSec = qRem })
                    return
                end
                if isIntelMarchConfirmBlocked() then
                    local bUntil = tonumber(nav.persistGet(r, "intel_march_confirm_blocked_until_ts")) or 0
                    local bRem = math.min(240, math.max(90, bUntil - os.time()))
                    markCooldown("guide", math.max(60, math.floor(bRem / 2)), bRem)
                    r.trace("guide_intel_waiting_refresh_cooldown", { source = "handoff_blocked_march_confirm", cooldownSec = bRem })
                    return
                end
                nav.persistSet(r, "guide_intel_handoff_ts", os.time())
                markCooldown("guide", 25, 75)
                if allowIntel and not isWildernessLocked() and not isMarchQueueFullLocked()
                    and not isIntelMarchConfirmBlocked() then
                    clearCooldown("intel")
                end
                r.trace("guide_intel_handoff_dispatch", { allowIntel = allowIntel, wildernessLocked = isWildernessLocked() })
                return
            end
            if reason == "intel_waiting_refresh" then
                w62.clearGuideQuestNeedsBuilder(r)
                w62.clearGuideQuestNeedsExplore(r)
                local gSec, gStreak = markEmptyBackoff("guide", 150, 300)
                r.trace("guide_intel_waiting_refresh_cooldown", { cooldownSec = gSec, streak = gStreak })
                return
            end
            if reason == "missions_modal_handoff" then
                w62.clearGuideQuestNeedsBuilder(r)
                w62.clearGuideQuestNeedsExplore(r)
                if not isEmptyLocked("missions") and not isPolicyCooldownActive(r, "missions") then
                    clearCooldown("missions")
                end
                r.trace("guide_missions_modal_handoff", {
                    emptyLocked = isEmptyLocked("missions") or isPolicyCooldownActive(r, "missions"),
                })
                return
            end
            if reason == "research_screen_handoff" then
                w62.clearGuideQuestNeedsBuilder(r)
                w62.clearGuideQuestNeedsExplore(r)
                local prereqUntil = tonumber(nav.persistGet(r, "research_prereq_locked_until_ts_v2"))
                local prereqLocked = type(prereqUntil) == "number"
                    and os.time() < prereqUntil
                local researchReady = isReady("research")
                -- Wave 56.50 (ISS-b6f4ec58): Apply escalating `guide` empty-visit backoff (`300->600->1200s`) on EVERY
                -- `research_screen_handoff` so `follow_guide` never loops 6x empty across runs, while still waking
                -- `research` immediately when allowed and unlocked!
                local gSec, gStreak = markEmptyBackoff("guide", 150, 300, { 300, 600, 1200 })
                if type(r.markModuleCondition) == "function" then
                    r.markModuleCondition("guide_progression", "empty_backoff", { cooldownSec = gSec })
                end
                nav.persistSet(r, "guide_last_empty_reason", "research_screen_handoff")
                if allowResearch and not prereqLocked then
                    clearEmptyLock("research", true)
                    clearCooldown("research")
                end
                r.trace("guide_research_screen_handoff", {
                    allowResearch = allowResearch,
                    prereqLocked = prereqLocked,
                    researchReady = researchReady,
                    backoffSec = gSec,
                    streak = gStreak,
                })
                r.trace("guide_empty_visit_backoff", {
                    reason = "research_screen_handoff",
                    cooldownSec = gSec,
                    streak = gStreak,
                    preExplore = tracker.preExploreEarlyGame == true,
                })
                return
            end
            if reason == "alliance_tech_cooldown_yield" then
                w62.clearGuideQuestNeedsBuilder(r)
                w62.clearGuideQuestNeedsExplore(r)
                local gSec, gStreak = markEmptyBackoff("guide", 300, 600, { 600, 1200, 1800 })
                if type(r.markModuleCondition) == "function" then
                    r.markModuleCondition("guide_progression", "empty_backoff", { cooldownSec = gSec })
                end
                nav.persistSet(r, "guide_last_empty_reason", "alliance_tech_cooldown_yield")
                tracker.guideExitingAllianceTech = true
                r.trace("guide_empty_visit_backoff", {
                    reason = reason,
                    cooldownSec = gSec,
                    streak = gStreak,
                    preExplore = tracker.preExploreEarlyGame == true,
                })
                return
            end
            if reason == "alliance_tech_handoff" then
                w62.clearGuideQuestNeedsBuilder(r)
                w62.clearGuideQuestNeedsExplore(r)
                local gSec, gStreak = markEmptyBackoff("guide", 150, 300, { 300, 600, 1200 })
                if type(r.markModuleCondition) == "function" then
                    r.markModuleCondition("guide_progression", "empty_backoff", { cooldownSec = gSec })
                end
                nav.persistSet(r, "guide_last_empty_reason", "alliance_tech_handoff")
                if allowDaily and not isPolicyCooldownActive(r, "alliance") then
                    clearEmptyLock("alliance", false)
                    clearCooldown("alliance")
                end
                r.trace("guide_alliance_tech_handoff", { allowDaily = allowDaily, backoffSec = gSec, streak = gStreak })
                r.trace("guide_empty_visit_backoff", {
                    reason = reason,
                    cooldownSec = gSec,
                    streak = gStreak,
                    preExplore = tracker.preExploreEarlyGame == true,
                })
                return
            end
            if reason == "upgrade_modal_no_action_yield" or reason == "guide_recovery_bounce_yield"
                or reason == "world_returned_city" or reason == "no_action_yield"
                or reason == "quest_tracker_unresponsive_yield" then
                local gSec, gStreak = markEmptyBackoff("guide", 150, 300, { 300, 600, 1200 })
                if type(r.markModuleCondition) == "function" then
                    r.markModuleCondition("guide_progression", "empty_backoff", { cooldownSec = gSec })
                end
                nav.persistSet(r, "guide_last_empty_reason", reason)
                r.trace("guide_empty_visit_backoff", {
                    reason = reason,
                    cooldownSec = gSec,
                    streak = gStreak,
                    preExplore = tracker.preExploreEarlyGame == true,
                })
                return
            end
            if reason == "construction_background_yield" or reason == "builder_queue_full"
                or reason == "header_upgrade_busy_yield" or reason == "construction_busy_speedup_modal"
                or reason == "construction_tutorial_policy_wait" then
                w62.clearGuideQuestNeedsExplore(r)
                if tracker._guideConstructionBusyMarkedInVisit then
                    tracker._guideConstructionBusyMarkedInVisit = false
                else
                    markConstructionBusy(r, reason, nil, { fromGuide = true })
                end
                return
            end
            if reason == "construction_done" then
                tracker._guideBuildProgressInVisit = false
                tracker._freshConstructionBusyLock = false
                w62.clearStaleConstructionBusyLocks(r, "construction_done", reason)
                markCooldown("guide", 2, 0)
                return
            end
            if reason == "world_march_returned_city" then
                clearEmptyLock("guide", true)
                nav.persistDelete(r, "guide_construction_busy_until_ts")
                w62.clearGuideQuestNeedsBuilder(r)
                w62.clearGuideQuestNeedsExplore(r)
                markCooldown("guide", math.max(guideCooldownRounds, 55), 180)
                return
            end
            if reason == "resource_shortage_refill" then
                w62.clearGuideQuestNeedsExplore(r)
                if allowBag and isReady("bag_refill") and not isEmptyLocked("bag") then
                    tracker.needResourceRefill = true
                    markCooldown("guide", 35, 90)
                    markCooldown("furnace", 35, 90)
                    r.trace("guide_resource_shortage_cooldown", { mode = "await_bag_refill", cooldownSec = 90 })
                else
                    tracker.needResourceRefill = false
                    local gSec, gStreak = markEmptyBackoff("guide", 150, 300, { 300, 600, 1200 })
                    markCooldown("furnace", 90, math.min(gSec, 300))
                    r.trace("guide_resource_shortage_cooldown", { mode = "bag_exhausted_backoff", cooldownSec = gSec, streak = gStreak })
                    if allowGather and not isWildernessLocked() and not isMarchQueueFullLocked() then
                        wakeGatherForShortage(r, "guide_resource_shortage")
                    end
                end
                return
            end
            if tracker._guideBuildProgressInVisit then
                tracker._guideBuildProgressInVisit = false
                tracker._freshConstructionBusyLock = false
                w62.clearStaleConstructionBusyLocks(r, "guide_build_progress", reason)
            end
            local hasQQ = nav.hasQuickQueueTab(r, anchors)
            local cd = hasQQ and math.max(guideCooldownRounds, 55) or guideCooldownRounds
            local persistSec = (hasQQ or reason == "world_search_blocked") and 180 or 0
            if reason == "recruit_no_free_key" then
                w62.clearGuideQuestNeedsBuilder(r)
                w62.clearGuideQuestNeedsExplore(r)
                cd = math.max(cd, 45)
                persistSec = math.max(persistSec, 120)
                markCooldown("hero_recruit", 30, 120)
            elseif reason == "furniture_drawer_blocked" then
                w62.clearGuideQuestNeedsExplore(r)
                cd = math.max(cd, 35)
                persistSec = math.max(persistSec, 90)
            end
            markCooldown("guide", cd, persistSec)
        end,
    })

    local function dispatchTo(r, key, targetState, countKey, customCooldown, customPersistSec)
        subscreenMisses = 0
        subscreenEscapeCycles = 0
        unknownScreenSettleTicks = 0
        unknownFinalBackSent = false
        w62.resetUnknownCutsceneState(r, true)
        standbyTicks = 0
        tracker.resetStreak()
        tracker.noActionRounds = 0
        tracker.marchDeployConfirmDismisses = 0
        tracker.lastMarchConfirmAnchor = nil
        -- Wave 56.44 (ISS-7e28ab1f): Reset runtime cross-module stagnation buffer on clean hub dispatches
        -- so healthy consecutive Quick-Queue dispatches (`furnace -> research -> troops`) never false-fire period-2 oscillation!
        if type(r.resetStagnation) == "function" then
            r.resetStagnation()
        end
        if customCooldown ~= false then
            markCooldown(countKey or key, customCooldown, customPersistSec)
        end
        -- Wave 56.88 (Ops Wave 53 / mumu1_205355): Once any Quick-Queue core pillar (`furnace`/`research`/`troops`)
        -- has already been dispatched in this 90s slice, mark it in `standbyWokenInSlice` so `autoloop_standby_wake`
        -- NEVER wakes the exact same QQ module again 12s later in the same slice!
        local dispatchGroup = countKey or key
        if QQ_STANDBY_MODULES[dispatchGroup] then
            standbyWokenInSlice[dispatchGroup] = true
        end
        if countKey and summary.dispatched[countKey] ~= nil then
            summary.dispatched[countKey] = summary.dispatched[countKey] + 1
        end
        if dispatchGroup == "guide" then
            tracker._guideConstructionBusyMarkedInVisit = false
            tracker._guideBuildProgressInVisit = false
            tracker._guideChapterClaimedInVisit = false
            tracker._freshConstructionBusyLock = false
            tracker._furnSpotX = nil
            tracker._furnSpotY = nil
            tracker._furnSpotStreak = 0
        elseif dispatchGroup == "furnace" then
            tracker._freshConstructionBusyLock = false
        end
        if dispatchGroup == "intel" then
            tracker.intelRanThisSlice = true
        end
        if dispatchGroup == "gather" then
            nav.persistSet(r, "last_gather_dispatch_ts", os.time())
            nav.persistDelete(r, "gather_urgent_wake_until_ts")
            tracker.urgentGatherWake = false
        end
        r.trace("autoloop_dispatch", { module = key, group = dispatchGroup, target = targetState, round = currentRound() })
        return targetState
    end

    rt.state(hubState, function(r)
        if restoredPersistedSummary then
            local restored = restoredPersistedSummary
            restoredPersistedSummary = nil
            r.trace("autoloop_cooldowns_restored", restored)
        end
        if restoredWildernessLock then
            restoredWildernessLock = false
            local wUntil = tonumber(nav.persistGet(r, "wilderness_locked_until_ts"))
            local remSec = type(wUntil) == "number"
                and math.max(0, wUntil - os.time())
                or 0
            r.trace("wilderness_locked_restored", { remainingSec = remSec })
        end
        if restoredDefeatCooldown then
            restoredDefeatCooldown = false
            local dUntil = tonumber(nav.persistGet(r, "explore_defeat_until_ts"))
            local remSec = type(dUntil) == "number"
                and math.max(0, dUntil - os.time())
                or 0
            local guideSyncedNow = (w61.restoredDefeatGuideSynced == true)
                or (remSec > 0 and (isGuideExploreBlocked() or w62.isGuideQuestNeedsExplore()))
            r.trace("explore_defeat_cooldown_restored", {
                remainingSec = remSec,
                cooldownRounds = exploreDefeatCooldownRounds,
                guideCooldownRounds = guideSyncedNow and math.max(guideDefeatCooldownRounds, math.floor(remSec / 2)) or 0,
                guideSynced = guideSyncedNow,
                guideCooldownSec = guideSyncedNow and remSec or 0,
                postDefeatHeroCheck = tracker.postDefeatHeroCheck == true,
            })
        end
        if restoredConstructionBusy then
            restoredConstructionBusy = false
            local cUntil = tonumber(nav.persistGet(r, "construction_busy_until_ts"))
            local remSec = type(cUntil) == "number"
                and math.max(0, cUntil - os.time())
                or 0
            r.trace("construction_busy_restored", { remainingSec = remSec })
        end
        if tracker.exploreDefeated then
            recordExploreDefeat(r, "global_interrupt")
        end
        -- Wave 56.9 (ISS-33938588) + Wave 56.75 (Ops Wave 40 / ISS-0733aebd): Automatically reset escalating
        -- empty-visit streak ONLY on genuine domain-relevant progress! Never wipe `guide`'s persisted empty lock /
        -- streak on `daily_mail_claimed` (`newSpeedupsHarvested` while speedups are policy-denied) or `missionsClaimed`!
        local guideBlockedOnAllianceTech = (nav.persistGet(r, "guide_last_empty_reason") == "alliance_tech_cooldown_yield")
        local curIntelYield = (summary.intelClaimed or 0) + (summary.intelDispatched or 0)
        if curIntelYield > (tracker._prevIntelYield or 0) then
            tracker._prevIntelYield = curIntelYield
            clearEmptyLock("intel", true)
            if not guideBlockedOnAllianceTech
                and not isGuideExploreBlocked()
                and not isGuideConstructionBusyLocked() then
                clearEmptyLock("guide", true)
                clearPolicyCooldown(r, "guide")
            end
            nav.persistDelete(r, "intel_empty_until_ts")
            tracker.intelEmptyUntilTs = nil
        end
        if summary.vipClaimed and not tracker._prevVipClaimed then
            tracker._prevVipClaimed = true
            clearEmptyLock("vip", true)
        end
        local curAllianceYield = (summary.allianceChestsClaimed or 0) + (summary.allianceShopBought or 0)
            + (summary.allianceTechDonated or 0) + ((summary.allianceStatus == "helped" or summary.allianceStatus == "joined") and 1 or 0)
        if curAllianceYield > (tracker._prevAllianceYield or 0) then
            tracker._prevAllianceYield = curAllianceYield
            clearEmptyLock("alliance", true)
            w62.resetAllianceGatedStandbyStreak(r)
        end
        local curAllianceTechDonated = summary.allianceTechDonated or 0
        if curAllianceTechDonated > (tracker._prevAllianceTechDonated or 0) then
            tracker._prevAllianceTechDonated = curAllianceTechDonated
            clearEmptyLock("guide", true)
            clearPolicyCooldown(r, "guide")
            nav.persistDelete(r, "guide_last_empty_reason")
            guideBlockedOnAllianceTech = false
        end
        local curFurnaceYield = (summary.cityUpgradesStarted or 0) + (summary.speedupsUsed or 0)
        if curFurnaceYield > (tracker._prevFurnaceYield or 0) then
            tracker._prevFurnaceYield = curFurnaceYield
            local preserveFurnaceEmpty, furnaceEmptyReason = false, nil
            if not tracker._furnaceSelfProgress then
                preserveFurnaceEmpty, furnaceEmptyReason = w62.isFurnaceStructuralEmptyLocked(r)
            end
            if not preserveFurnaceEmpty then
                clearEmptyLock("furnace", true)
                nav.persistDelete(r, "furnace_last_empty_reason")
            else
                r.trace("furnace_empty_backoff_preserved", {
                    source = "hub_yield_sync",
                    furnaceLastEmptyReason = furnaceEmptyReason or "",
                    streak = tonumber(emptyStreak["furnace"]) or 0,
                })
            end
            w62.clearGuideQuestNeedsBuilder(r)
            if not guideBlockedOnAllianceTech and not isGuideExploreBlocked() then
                clearEmptyLock("guide", true)
                clearPolicyCooldown(r, "guide")
            end
        end
        -- Wave 56.77 (Ops Wave 42 / mumu1 research:tab1): Starting a city building upgrade puts Builder 1 into BUSY
        -- state (it has NOT finished raising Academy level yet); leave `research_prereq_locked_until_ts_v2` intact
        -- until `mod_research.lua` detects `st.builder1Idle` or `summary.researchStarted` increments!
        -- Wave 56.99 (Ops Wave 64): NEVER wipe freshly-armed `streak=1` busy locks on the very next `autoloop_hub` tick!
        -- `upgrade_started_speedup_denied` / `research_started` / `troops` onBusy callbacks ALREADY set `streak=1` +
        -- `*_busy_until_ts`; only reset streak when the corresponding busy lock is NOT already active!
        local curCityUpgrades = summary.cityUpgradesStarted or 0
        if curCityUpgrades > (tracker._prevCityUpgradesStarted or 0) then
            tracker._prevCityUpgradesStarted = curCityUpgrades
            local freshBusyLock = tracker._freshConstructionBusyLock == true
            tracker._freshConstructionBusyLock = false
            if not isConstructionBusyLocked() then
                resetBusyStreak(r, "construction_busy_streak")
            elseif freshBusyLock then
                r.trace("construction_busy_streak_preserved", {
                    streak = tonumber(nav.persistGet(r, "construction_busy_streak")) or 0,
                })
            else
                w62.clearStaleConstructionBusyLocks(r, "city_upgrade_started_stale_lock", "hub_sync")
            end
            w62.clearGuideQuestNeedsBuilder(r)
            nav.persistSet(r, "research_builder1_was_busy", 1)
            nav.persistDelete(r, "research_academy_jump_streak")
        end
        tracker._furnaceSelfProgress = false
        local curResearchYield = summary.researchStarted or 0
        if curResearchYield > (tracker._prevResearchYield or 0) then
            tracker._prevResearchYield = curResearchYield
            clearEmptyLock("research", true)
            tracker.researchPrereqLocked = false
            nav.persistDelete(r, "research_prereq_locked_until_ts_v2")
            nav.persistDelete(r, "research_academy_jump_streak")
            if not isResearchBusyLocked() then
                resetBusyStreak(r, "research_busy_streak")
                markResearchBusy(r, "research_started", nil, { resetStreak = true })
            else
                r.trace("research_busy_streak_preserved", {
                    streak = tonumber(nav.persistGet(r, "research_busy_streak")) or 0,
                })
            end
        end
        local curGatherYield = summary.gatherDispatched or 0
        if curGatherYield > (tracker._prevGatherYield or 0) then
            tracker._prevGatherYield = curGatherYield
            clearEmptyLock("gather", true)
            nav.persistDelete(r, "gather_queue_full_streak")
            nav.persistDelete(r, "intel_march_queue_full_streak")
        end
        local curTroopsYield = summary.troopsTrained or 0
        if curTroopsYield > (tracker._prevTroopsYield or 0) then
            tracker._prevTroopsYield = curTroopsYield
            clearEmptyLock("troops", true)
            if not isTroopsBusyLocked() then
                resetBusyStreak(r, "troops_busy_streak")
            else
                r.trace("troops_busy_streak_preserved", {
                    streak = tonumber(nav.persistGet(r, "troops_busy_streak")) or 0,
                })
            end
        end
        local curBagYield = summary.bagItemsUsed or 0
        if curBagYield > (tracker._prevBagYield or 0) then
            tracker._prevBagYield = curBagYield
            clearEmptyLock("bag", true)
        end
        if tracker.needResourceRefill and isReady("bag_refill") then
            clearEmptyLock("bag", false)
        end
        if tracker.resourcesRefilled then
            tracker.getMoreExhausted = false
            if not guideBlockedOnAllianceTech then
                clearEmptyLock("guide", true)
                clearPolicyCooldown(r, "guide")
            end
            clearEmptyLock("furnace", true)
        end
        local curMissionsYield = summary.missionsClaimed or 0
        if curMissionsYield > (tracker._prevMissionsYield or 0) then
            tracker._prevMissionsYield = curMissionsYield
            clearEmptyLock("missions", true)
            clearPolicyCooldown(r, "missions")
        end
        local curExploreYield = (summary.exploreBattlesWon or 0) + (summary.exploreChestClaimed and 1 or 0)
        if curExploreYield > (tracker._prevExploreYield or 0) then
            tracker._prevExploreYield = curExploreYield
            clearEmptyLock("explore", true)
        end
        -- Wave 56.14 (ISS-8488809a) + Wave 56.75 (Ops Wave 40 / ISS-0733aebd): NEVER clear `guide`'s escalating
        -- empty-visit lock or streak on `exploreBattlesWon`, `missionsClaimed`, or `newSpeedupsHarvested` when
        -- build speedups are policy-denied (which previously caused every `daily_mail_claimed` / `daily_mission_claimed`
        -- on `mumu2` to reset `guide` streak 2 -> 1 and trigger `INEFFECTIVE_VISIT_LOOP`!).
        local curHeroYield = (summary.heroFreeRecruited or 0) + (summary.heroLevelUps or 0)
            + (summary.heroStarUps or 0) + (summary.heroSkillUps or 0)
        if curHeroYield > (tracker._prevHeroYield or 0) then
            tracker._prevHeroYield = curHeroYield
            clearEmptyLock("hero", true)
        end
        local curChiefOrdersYield = summary.chiefOrdersEnacted or 0
        if curChiefOrdersYield > (tracker._prevChiefOrdersYield or 0) then
            tracker._prevChiefOrdersYield = curChiefOrdersYield
            clearEmptyLock("chief_orders", true)
        end

        if tracker.heroShardUnlocked then
            tracker.heroShardUnlocked = false
            clearEmptyLock("hero", true)
        end
        if tracker.builderQueueFull then
            tracker.builderQueueFull = false
            markConstructionBusy(r, "hub_builder_queue_full", nil, { fromGuide = true })
        end
        w62.processHeroExploreDefeatProgress(r)

        if maxCycles > 0 and cycleCount >= maxCycles then
            summary.cycles = cycleCount
            r.trace("autoloop_summary", summary)
            r.succeed("autoloop_cycle_complete")
        end

        local exploreDefeatLocked = isExploreDefeatLocked()
        local marchQueueFullLocked = isMarchQueueFullLocked()
        -- Wave 56.69 (ISS-2dcc1bab) + Wave 56.82 (ISS-9c1243ea / ISS-eb0f7db6): Compute World Map, Quick-Queue,
        -- and City HUD flags ONCE via per-round probe cache so open Quick-Queue drawer NEVER leaves
        -- `checkCitySubscreen = true` (which previously ran 41-47x `isOnCityOrWorldHud -> isInCity -> isQuickQueueOpen`
        -- per round when `hud_world_btn` flickered off while `hud_btn_explore` + Quick-Queue stayed visible!).
        local onWorldMapHud = nav.cachedAnchorExists(r, anchors, "hud_city_btn")
        if onWorldMapHud then
            nav.confirmWildernessUnlocked(r, tracker)
            tracker.preExploreEarlyGame = false
        end
        local quickQueueOpen = (not onWorldMapHud) and nav.isQuickQueueOpen(r, anchors) or false
        if quickQueueOpen then
            tracker.preExploreEarlyGame = false
        end
        local inCity = (not onWorldMapHud) and (not quickQueueOpen) and nav.isInCity(r, anchors) or false
        local cityHudVisible = inCity
            or quickQueueOpen
            or ((not onWorldMapHud) and nav.cachedAnchorExists(r, anchors, "hud_world_btn"))
        local checkCitySubscreen = (not cityHudVisible) and (not onWorldMapHud)
        if checkCitySubscreen then
            if (tracker.cityHudHandUnblockTries or 0) > 0 then
                tracker._fromCityHudTutorial = true
                tracker.cityHudHandUnblockTries = 0
            end
        elseif onWorldMapHud then
            tracker.cityHudHandUnblockTries = 0
            tracker._fromCityHudTutorial = false
        end
        -- Wave 56.69 (P0 ISS-6072306a / hsqsl#43): Detect `获取更多` (`modal_get_more_header`) ONCE near the top of
        -- `autoloop_hub`. If `furnace_resume` does not legitimately claim it (e.g., `furnace` on cooldown or Hero EXP
        -- `获取更多`), IMMEDIATELY dismiss via `modal_get_more_close_x` — NEVER allowing fall-through to `explore_resume`
        -- or any other subscreen where green `使用` or P0-forbidden blue `一键补齐所有` could ever be tapped!
        local onGetMoreModal = checkCitySubscreen
            and (anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }) or false)

        -- 0. Active Forced Tutorial Pointer (Day-0 / milestone hand) MUST preempt mid-game subscreen resume checks!
        --    Strictly skip on Exploration Defeat screen (where hand points at paid Natalia promo), when exploreDefeatLocked
        --    on Explore screens, on `获取更多` modals (`onGetMoreModal`), and on Regular Events (`常规活动` -> `联盟争霸赛` optional rules-book hint hand, ISS-f7188aa2)!
        local onExploreDefeat = checkCitySubscreen and not onGetMoreModal and (
            (anchors.explore_battle_defeat_banner
                and r.exists("explore_battle_defeat_banner", { quiet = true }))
            or (anchors.explore_battle_defeat_return_city
                and r.exists("explore_battle_defeat_return_city", { quiet = true }))
        )
        local onRegularEventsQuick = checkCitySubscreen and not onGetMoreModal
            and (sharedEventClaim.isEventHubScreen(r, anchors)
                or (anchors.truck_ongoing_screen_marker and r.exists("truck_ongoing_screen_marker", { quiet = true }))
                or (anchors.truck_btn_record_bottom and r.exists("truck_btn_record_bottom", { quiet = true })))
        local onArenaScreenQuick = checkCitySubscreen and not onGetMoreModal
            and not onRegularEventsQuick and nav.isArenaScreen(r, anchors)
        if onArenaScreenQuick then
            tracker.inArenaFlow = true
        elseif checkCitySubscreen and not onGetMoreModal and tracker.inArenaFlow
            and ((anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
                or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))) then
            tracker.inArenaFlow = false
            tracker.arenaQuickDeployed = false
            tracker.arenaDefenseSaveTapped = false
        end
        local inArenaTutorial = onArenaScreenQuick or tracker.inArenaFlow == true
        local onExploreUiQuick = checkCitySubscreen and not onGetMoreModal and not inArenaTutorial
            and not (anchors.hero_list_sort_dropdown and r.exists("hero_list_sort_dropdown", { quiet = true }))
            and not (anchors.hero_recruit_preview_icon and r.exists("hero_recruit_preview_icon", { quiet = true }))
            and (
                modExplore.isInLiveCombat(r, anchors)
                or (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
                or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
                or (anchors.btn_explore_battle and r.exists("btn_explore_battle", { quiet = true }))
                or (anchors.btn_explore_battle_universal and r.exists("btn_explore_battle_universal", { quiet = true }))
                or (anchors.btn_explore_battle_boss_universal and r.exists("btn_explore_battle_boss_universal", { quiet = true }))
                or (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
                or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
            )
        local hasTopBackArrow = checkCitySubscreen and anchors.btn_top_left_back_arrow
            and r.exists("btn_top_left_back_arrow", { quiet = true }) or false
        local onIntelScreenQuick = checkCitySubscreen and not onGetMoreModal and hasTopBackArrow
            and nav.isIntelScreen(r, anchors)
        local hasTutorialHand = not onGetMoreModal and not onExploreDefeat and not onRegularEventsQuick and not (exploreDefeatLocked and onExploreUiQuick)
            and ((anchors.tutorial_hand_up and r.exists("tutorial_hand_up", { quiet = true }))
                or (anchors.tutorial_hand_ur and r.exists("tutorial_hand_ur", { quiet = true }))
                or (anchors.tutorial_hand_dl and r.exists("tutorial_hand_dl", { quiet = true }))
                or (anchors.tutorial_hand_dr and r.exists("tutorial_hand_dr", { quiet = true }))
                or (anchors.tutorial_hand_down and r.exists("tutorial_hand_down", { quiet = true }))
                or (anchors.tutorial_hand_ul and r.exists("tutorial_hand_ul", { quiet = true })))
        if hasTutorialHand then
            -- Wave 56.71 (ISS-fa713592 + ISS-d63726f2): When a mandatory tutorial hand overlays the Lighthouse Intel map (`情报`,
            -- e.g. Lv.6 upward-pointing hand on golden Hero Portrait pin), route directly to `mod_intel` (or unblock
            -- immediately if `allowIntel==false`) BEFORE `follow_guide` so Intel handles the ensuing Hero Card end-to-end!
            if onIntelScreenQuick then
                if allowIntel then
                    return dispatchTo(r, "intel_tutorial_hand", sIntelEnter, "intel", false)
                elseif ((tracker.subscreenHandUnblockTries or 0) < 4)
                    and nav.tryTapSubscreenTutorialHand(r, tracker, anchors) then
                    tracker.subscreenHandUnblockTries = (tracker.subscreenHandUnblockTries or 0) + 1
                    tracker.subscreenBackArrowTries = 0
                    return
                end
            -- Wave 56.71 Round 2 (ISS-60c8c1e2 / ISS-f88b9c42): Unblock mandatory World Map tutorial hands (e.g. Watchtower
            -- `0:00:02` `tutorial_hand_ur` right after Gina's Intel Lv.6 cutscene) immediately with strict World Map paid-rail
            -- guard (`bx > 1140, byTop < 850` blocked; Watchtower `bx~1320, byTop~1080` allowed), regardless of cooldowns!
            elseif onWorldMapHud and ((tracker.subscreenHandUnblockTries or 0) < 4)
                and nav.tryTapSubscreenTutorialHand(r, tracker, anchors, { allowWorldMap = true }) then
                tracker.subscreenHandUnblockTries = (tracker.subscreenHandUnblockTries or 0) + 1
                tracker.subscreenBackArrowTries = 0
                return
            elseif allowGuide and not exploreDefeatLocked and isReady("guide") and not inArenaTutorial
                and not (nav.hasConstructionSpeedupTutorialHand(r, anchors)
                    and not (type(r.canSpend) == "function" and select(1, r.canSpend("speedup.build", {
                        edgeId = "edge:speedup.build->building_upgrade",
                        context = "autoloop",
                    })))
                    and (tracker.constructionSheetTutorialLocked == true
                        or (tonumber(nav.persistGet(r, "construction_sheet_tutorial_locked_until_ts")) or 0) > os.time())) then
                return dispatchTo(r, "guide_tutorial_hand", "follow_guide", "guide", false)
            elseif not allowGuide and allowFurnaceClimb and isReady("furnace") and not inArenaTutorial
                and not (nav.hasConstructionSpeedupTutorialHand(r, anchors)
                    and not (type(r.canSpend) == "function" and select(1, r.canSpend("speedup.build", {
                        edgeId = "edge:speedup.build->building_upgrade",
                        context = "autoloop",
                    })))
                    and (tracker.constructionSheetTutorialLocked == true
                        or (tonumber(nav.persistGet(r, "construction_sheet_tutorial_locked_until_ts")) or 0) > os.time())) then
                return dispatchTo(r, "furnace_tutorial_hand", sFurnaceClimb, "furnace", false)
            elseif checkCitySubscreen then
                local maxHandUnblock = (inArenaTutorial or tracker._fromCityHudTutorial) and 4 or 2
                if ((tracker.subscreenHandUnblockTries or 0) < maxHandUnblock)
                    and (inArenaTutorial or (not hasTopBackArrow) or ((tracker.subscreenBackArrowTries or 0) >= 1))
                    and nav.tryTapSubscreenTutorialHand(r, tracker, anchors, { allowBottomRight = inArenaTutorial }) then
                    -- ISS-8e5eccc5 + Wave 56.6 + Wave 56.24 + Wave 56.90 (Ops Wave 55):
                    -- Unblock forced tutorial hands on Arena & post-City-HUD tutorial subscreens (cap 4)
                    -- and on generic subscreens AFTER `btn_top_left_back_arrow` proves inert (cap 2).
                    tracker.subscreenHandUnblockTries = (tracker.subscreenHandUnblockTries or 0) + 1
                    tracker.subscreenBackArrowTries = 0
                    return
                end
            elseif not checkCitySubscreen and not onWorldMapHud and not quickQueueOpen
                and ((tracker.cityHudHandUnblockTries or 0) < 3)
                and nav.tryTapSubscreenTutorialHand(r, tracker, anchors, {
                    allowCityHud = true,
                    blockExploreBtn = exploreDefeatLocked,
                    afterMs = tracker.actionDelayMs + 950,
                }) then
                -- Wave 56.90 (Ops Wave 55 / ISS-2894008e): Unblock forced City-HUD tutorial hands (e.g. `里程碑->雪国相册`,
                -- `仓库补给宝箱`) when `guide` is blocked by `exploreDefeatLocked` or cooldown; P0-guarded against speedup/diamond
                -- radials, top bar, top-right cash/event rail, bottom-right paid/world edge, and defeated Explore button!
                tracker.cityHudHandUnblockTries = (tracker.cityHudHandUnblockTries or 0) + 1
                tracker.subscreenBackArrowTries = 0
                tracker.subscreenHandUnblockTries = 0
                return
            end
        end

        -- Wave 56.82 (Ops Wave 47 / ISS-9c1243ea + ISS-eb0f7db6): When Quick-Queue drawer is open on City HUD
        -- (and no tutorial hand claimed it), bypass all full-screen city subscreen predicates and close it
        -- directly via `nav.tryBackOrClose` — NEVER falling through to `(640,520)` or `key: back` (which triggers
        -- the `"确认退出游戏吗？"` exit confirmation modal on City HUD!).
        if quickQueueOpen then
            standbyTicks = 0
            if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                subscreenMisses = 0
                subscreenEscapeCycles = 0
                unknownScreenSettleTicks = 0
                unknownFinalBackSent = false
                w62.resetUnknownCutsceneState(r, true)
                return
            end
            if tracker.lastBackOrCloseReason == "close_quick_queue_exhausted" then
                r.fail("autoloop_quick_queue_close_stuck (never sending key:back on City HUD)", { screenshot = true })
                return
            end
        end

        -- Wave 56.116 (Ops Wave 81): Cross-slice Arena live-combat / result-screen ownership MUST preempt
        -- `explore_live_combat_resume` whenever persisted `arena_combat_active_until_ts` is active (Arena & Exploration
        -- share `explore_combat_pause_btn` / `explore_combat_auto_btn`), crediting canonical `arena_battle_done` under
        -- `group="arena"` instead of an empty `explore_done(reason="returned_to_arena")` visit!
        if checkCitySubscreen and not onGetMoreModal and w62.sArenaCombat and w62.isArenaCombatActive(r)
            and (modExplore.isInLiveCombat(r, anchors) or select(1, nav.isArenaResultScreen(r, anchors))) then
            tracker.inArenaFlow = true
            return dispatchTo(r, "arena_live_combat_resume", w62.sArenaCombat, "arena", false)
        end

        -- Wave 54 (ISS-83690de1) + Wave 56.21 (ISS-5b2fb3fc): Active Exploration Combat (`explore_combat_pause_btn` /
        -- `explore_combat_auto_btn`) OR already-open Exploration Victory modal (`btn_explore_return_city` /
        -- `btn_explore_next_stage`, e.g. when a previous slice ended right on Victory while `explore` is on cooldown)
        -- MUST preempt ALL generic subscreen/dismiss branches (regardless of `explore` cooldown) and route directly
        -- to `loop_exp_combat` so live battles emit clean `exploration_combat` heartbeats and open Victory screens
        -- immediately claim (`explore_battle_win`) & exit cleanly to City!
        local inLiveExploreCombat = checkCitySubscreen and not onGetMoreModal and not tracker.inArenaFlow
            and modExplore.isInLiveCombat(r, anchors)
        local onExploreVictoryModal = checkCitySubscreen and not onGetMoreModal and not tracker.inArenaFlow and not inLiveExploreCombat
            and ((anchors.btn_explore_return_city and r.exists("btn_explore_return_city", { quiet = true }))
                or (anchors.btn_explore_next_stage and r.exists("btn_explore_next_stage", { quiet = true })))
        if inLiveExploreCombat or onExploreVictoryModal then
            tracker.inExploreCombat = true
            return dispatchTo(r, onExploreVictoryModal and "explore_victory_resume" or "explore_live_combat_resume", sExpCombat, "explore", false)
        end

        -- 1. Immediate Sub-Screen Recognition (resume whatever is right in front of us)
        --    Full-screen city subscreen headers are strictly gated by `checkCitySubscreen` (`not cityHudVisible and not onWorldMapHud`)
        --    so City HUD / Day-0 can NEVER be hijacked and World Map ticks skip all city-only subscreen checks!
        --    Wave 48.1 guard: require `chief_orders_screen_marker` OR `hasTopBackArrow` for `chief_order_*_detail` (prevents 7-day Checkin FP!).
        if checkCitySubscreen and not onGetMoreModal and allowChiefOrders
            and isPolicyModuleEnabled(r, "chief_orders") and isReady("chief_orders")
            and ((anchors.chief_orders_screen_marker and r.exists("chief_orders_screen_marker", { quiet = true }))
                or (hasTopBackArrow
                    and ((anchors.chief_order_rush_build_detail and r.exists("chief_order_rush_build_detail", { quiet = true }))
                        or (anchors.chief_order_instant_prod_detail and r.exists("chief_order_instant_prod_detail", { quiet = true }))
                        or (anchors.chief_order_festivities_detail and r.exists("chief_order_festivities_detail", { quiet = true }))
                        or (anchors.chief_order_efficient_work_detail and r.exists("chief_order_efficient_work_detail", { quiet = true }))))) then
            local chiefCd = math.max(3600, resolvePolicyCooldownSec(r, "chief_orders", 3600))
            return dispatchTo(r, "chief_orders_resume", sChiefOrdersEnter, "chief_orders", math.max(1800, math.floor(chiefCd / 2)), chiefCd)
        end

        local onVipScreen = checkCitySubscreen and nav.isVipScreen(r, anchors)
        local onBagScreen = checkCitySubscreen and nav.isBagScreen(r, anchors)
        -- Wave 56.28 (ISS-2ef953d6): Compute `inBuildingDrawer` BEFORE `onHeroScreen` (building furniture tabs NEVER
        -- coexist with Hero screens!) and require `hasTopBackArrow` for `hero_starup_screen_header` so a white survivor
        -- speech bubble above a building drawer can NEVER falsely dispatch `hero_resume`!
        local inBuildingDrawer = checkCitySubscreen
            and not (anchors.furnace_drawer_energy_gauge and r.exists("furnace_drawer_energy_gauge", { quiet = true }))
            and ((anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
                or (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
                or (anchors.building_tab_furniture_active_border and r.exists("building_tab_furniture_active_border", { quiet = true })))
        -- Wave 56.44 (ISS-dd4c4502): Compute construction/upgrade sheet BEFORE `onHeroScreen` & `barracks_resume` so
        -- F9 new-building `建造里程碑` sheets (`btn_building_header_upgrade` / `btn_prereq_goto_blue` + blue `建造`)
        -- can NEVER be misclassified by `btn_hero_recruit_entry` or `btn_troop_train_blue`!
        local onConstructionOrUpgradeSheet = checkCitySubscreen and not onRegularEventsQuick and (
            nav.isConstructionSheet(r, anchors)
            or (anchors.modal_upgrade_close_x and r.exists("modal_upgrade_close_x", { quiet = true }))
            or (anchors.btn_modal_upgrade_blue and r.exists("btn_modal_upgrade_blue", { quiet = true }))
            or (anchors.btn_upgrade_bottom_blue and r.exists("btn_upgrade_bottom_blue", { quiet = true }))
            or (anchors.btn_build_bottom_v2 and r.exists("btn_build_bottom_v2", { quiet = true }))
            or (anchors.btn_building_header_upgrade_universal and r.exists("btn_building_header_upgrade_universal", { quiet = true }))
            or (anchors.btn_building_header_upgrade and r.exists("btn_building_header_upgrade", { quiet = true }))
            or (anchors.btn_prereq_goto_blue and r.exists("btn_prereq_goto_blue", { quiet = true }))
            or (anchors.btn_prereq_goto_blue_720p and r.exists("btn_prereq_goto_blue_720p", { quiet = true }))
            or (anchors.btn_prereq_goto_blue_left and r.exists("btn_prereq_goto_blue_left", { quiet = true }))
        )
        -- Wave 56.91 (Ops Wave 56 / Pillar 3) + Wave 56.115 (Ops Wave 80 / mumu2_20261210_152539_3be2):
        -- Defense-in-depth Arena/Explore exclusion (`onExploreUiQuick` includes `小队设置`, Explore Hub & Live Combat!)
        -- so Arena Hub / Challenge List / Explore Hub / `小队设置` can NEVER match `onHeroScreen` or dispatch `hero_resume`!
        local onArenaOrExploreHeader = onArenaScreenQuick
            or onExploreUiQuick
            or (checkCitySubscreen and (
                (anchors.arena_screen_header_720p and r.exists("arena_screen_header_720p", { quiet = true }))
                or nav.isArenaChallengeList(r, anchors)
                or (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
                or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
            ))
        local onHeroScreen = checkCitySubscreen and not inCity and not inBuildingDrawer
            and not onConstructionOrUpgradeSheet and not onArenaOrExploreHeader and (
            (hasTopBackArrow and anchors.btn_hero_recruit_entry and r.exists("btn_hero_recruit_entry", { quiet = true }))
            or (hasTopBackArrow and anchors.hero_starup_screen_header and r.exists("hero_starup_screen_header", { quiet = true }))
            or anyExists(r, anchors, HERO_SUBSCREEN_ANCHORS)
        )
        local onConstructionSheet = checkCitySubscreen and not onHeroScreen
            and nav.isConstructionSheet(r, anchors)

        -- ISS-34729fc0 / v1.46.1 / Wave 55.2 guard: never hijack Hero List/Detail (`英雄招募` vs `btn_furnace_speedup_bottom_right`
        -- or Hero EXP `获取更多` over `hero_detail_tab_attr`), Bag, VIP, or furniture drawer into `furnace_resume`!
        local onHeroDetailGetMore = onGetMoreModal
            and (tracker.inHeroDetail == true
                or (anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
                or (anchors.hero_detail_tab_attr_3tab and r.exists("hero_detail_tab_attr_3tab", { quiet = true }))
                or (anchors.modal_hero_story_close_x and r.exists("modal_hero_story_close_x", { quiet = true })))
        local onBarracksSubscreen = checkCitySubscreen and (
            (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
            or (anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }))
        )
        local onResearchModal = checkCitySubscreen and hasTopBackArrow
            and anchors.research_screen_marker
            and r.exists("research_screen_marker", { quiet = true })
            and anchors.btn_research_start_blue
            and r.exists("btn_research_start_blue", { quiet = true })
        if not onWorldMapHud and not onVipScreen and not onBagScreen and not onHeroScreen and not onHeroDetailGetMore and not inBuildingDrawer
            and not onRegularEventsQuick and not onExploreUiQuick and not onBarracksSubscreen and not onResearchModal and not tracker.needResourceRefill
            and allowFurnaceClimb and isReady("furnace")
            and anyExists(r, anchors, FURNACE_SUBSCREEN_ANCHORS, hasTopBackArrow) then
            return dispatchTo(r, "furnace_resume", sFurnaceClimb, "furnace", false)
        end

        -- Wave 56.69 (P0 ISS-6072306a / hsqsl#43): Fail-closed `获取更多` modal shield!
        -- Whenever `modal_get_more_header` is visible and was NOT claimed by `furnace_resume` (e.g., `furnace` on
        -- cooldown, `onHeroDetailGetMore`, `not allowFurnaceClimb`, etc.), IMMEDIATELY close via `modal_get_more_close_x`
        -- (or `key("back")`) and `return` — NEVER allowing fall-through to `explore_resume`, `guide_resume`,
        -- `missions_resume`, `alliance_resume`, `barracks_resume`, `research_resume`, or `bag_resume`!
        if onGetMoreModal then
            r.resetStagnation()
            if anchors.modal_get_more_close_x
                and nav.dismissModalCloseX(r, tracker, anchors, "modal_get_more_close_x", {
                    reason = "close_get_more_modal_guard",
                    afterMs = tracker.actionDelayMs + 900,
                    maxTries = 2,
                }) then
                return
            end
            r.key("back", { afterMs = tracker.actionDelayMs + 800 })
            r.trace("recovery", { reason = "close_get_more_modal_guard_key_back", anchor = "modal_get_more_header" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            return
        end

        local onChatScreen = checkCitySubscreen
            and not nav.isMailScreen(r, anchors)
            and not nav.isAllianceHelpScreen(r, anchors)
            and not nav.isAllianceChestScreen(r, anchors)
            and anchors.btn_chat_close_x
            and r.exists("btn_chat_close_x", { quiet = true })

        local onCoolingHeroRecruit = checkCitySubscreen and modHero.isOnRecruitScreen(r, anchors)
            and not isReady("hero_recruit")
            and not (anchors.btn_recruit_free_green and r.exists("btn_recruit_free_green", { quiet = true }))
        if onHeroScreen and not onChatScreen and not inBuildingDrawer and not onCoolingHeroRecruit
            and allowHero and isPolicyModuleEnabled(r, "hero") and isReady("hero") then
            local defeatTs = tonumber(nav.persistGet(r, "explore_defeat_until_ts"))
            if tracker.postDefeatHeroCheck and type(defeatTs) == "number" then
                nav.persistSet(r, "post_defeat_hero_checked_ts", defeatTs)
            end
            tracker.postDefeatHeroCheck = false
            return dispatchTo(r, "hero_resume", sHeroEnter, "hero")
        end

        local wildernessLocked = isWildernessLocked()
        local onBarracksForGather = checkCitySubscreen and (
            (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
            or (anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
            or (anchors.btn_troop_train_blue and r.exists("btn_troop_train_blue", { quiet = true }))
        )
        if not cityHudVisible and not onVipScreen and not onBarracksForGather and not onHeroScreen
            and not onCoolingHeroRecruit and not wildernessLocked and not marchQueueFullLocked
            and allowGather and isPolicyModuleEnabled(r, "gather") and isReady("gather")
            and not (checkCitySubscreen and (
                (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
                or (anchors.hero_list_sort_dropdown and r.exists("hero_list_sort_dropdown", { quiet = true }))
                or modHero.isOnRecruitScreen(r, anchors)
                or (anchors.btn_recruit_free_green and r.exists("btn_recruit_free_green", { quiet = true }))
                or (anchors.btn_recruit_silver_key_x1 and r.exists("btn_recruit_silver_key_x1", { quiet = true }))
                or (anchors.btn_recruit_gold_key_x1 and r.exists("btn_recruit_gold_key_x1", { quiet = true }))
                or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
                or (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
            ))
            and ((onWorldMapHud
                    and ((anchors.btn_world_gather_blue and r.exists("btn_world_gather_blue", { quiet = true }))
                        or (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))))
                or (checkCitySubscreen and anchors.btn_world_gather_deploy_blue and hasTopBackArrow
                    and r.exists("btn_world_gather_deploy_blue", { quiet = true }))) then
            return dispatchTo(r, "gather_resume", sWorldGatherEnter, "gather", 120)
        end

        local suppressSkillTip = hasTopBackArrow or onBarracksSubscreen
            or (checkCitySubscreen and anchors.modal_upgrade_close_x and r.exists("modal_upgrade_close_x", { quiet = true }))
        local onTeamSetup = checkCitySubscreen and (
            (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
            or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
        )
        local onExploreScreen = checkCitySubscreen and not onChatScreen and not onBarracksSubscreen
            and anyExists(r, anchors, EXPLORE_SUBSCREEN_ANCHORS, false, false, suppressSkillTip)
        -- Wave 56.10 (ISS-cf0a4905): When ALREADY on Explore Deploy (`btn_explore_fight_start` / `btn_explore_quick_deploy`),
        -- immediately resume exploration (unless `exploreDefeatLocked` or `inArenaFlow`) BEFORE generic modal-close recovery
        -- (`modal_upgrade_close_x` FP on battlefield sky!), resetting stagnation cleanly!
        -- Wave 56.24 (ISS-da9fb8f7): Step-2 Arena Defense Squad setup (`ui_panel_arena_arenapickpanel`, audited
        -- zero-spend `risk=False, spend=[]` in hsqsl_meta) after tapping `防守` during forced first-time Arena
        -- tutorial: even if `exploreDefeatLocked` is active and no tutorial hand overlays `一键上阵`/`保存`,
        -- auto-deploy (`btn_explore_quick_deploy`) once and confirm green `保存`/`战斗` (`btn_explore_fight_start`
        -- or single-shot verified `BtnFight` center `(1055,3037,bottom_right)` strictly while `btn_explore_quick_deploy`
        -- is visible), then let `btn_top_left_back_arrow` exit cleanly back to City HUD!
        if tracker.inArenaFlow and checkCitySubscreen and not onChatScreen
            and anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }) then
            if not tracker.arenaQuickDeployed
                and r.tapAnchor("btn_explore_quick_deploy", { quiet = true, afterMs = tracker.actionDelayMs + 550 }) then
                tracker.arenaQuickDeployed = true
                r.resetStagnation()
                r.trace("arena_defense_quick_deploy", {})
                return
            end
            if anchors.btn_explore_fight_start
                and r.tapAnchor("btn_explore_fight_start", { quiet = true, afterMs = tracker.actionDelayMs + 750 }) then
                tracker.arenaDefenseSaveTapped = true
                r.resetStagnation()
                r.trace("arena_defense_confirm", { via = "btn_explore_fight_start" })
                return
            end
            if tracker.arenaQuickDeployed and not tracker.arenaDefenseSaveTapped then
                tracker.arenaDefenseSaveTapped = true
                r.resetStagnation()
                r.trace("arena_defense_confirm", { via = "arena_pick_btn_save" })
                r.tap(1055, 3037, { attach = "bottom_right", label = "arena_defense_save_confirm", afterMs = tracker.actionDelayMs + 750 })
                return
            end
        end

        -- Wave 56.81 (Ops Wave 46) + Wave 56.95 (Ops Wave 60 / phone_06ed) + Wave 56.106 (Ops Wave 71 / mumu2 bd98):
        -- Evaluate `onArenaSubscreen` (`arena_resume`) BEFORE `onTeamSetup` (`explore_resume`), strictly excluding
        -- Regular Events / Truck screens (`not onRegularEventsQuick`). If on Arena Challenge List (`挑战列表`) while
        -- Arena is cooling/disabled, IMMEDIATELY close via `modal_upgrade_close_x` (`close_arena_challenge_list_guard`)
        -- or `key("back")` and `return` so cooling `挑战列表` NEVER falls through to generic modal recovery!
        local onArenaChallengeListNow = checkCitySubscreen and not onRegularEventsQuick
            and nav.isArenaChallengeList(r, anchors)
        local onArenaSubscreen = checkCitySubscreen and not onRegularEventsQuick and (
            onArenaScreenQuick
            or (anchors.arena_screen_header_720p and r.exists("arena_screen_header_720p", { quiet = true }))
            or onArenaChallengeListNow
            or (anchors.arena_slg_formation_marker and r.exists("arena_slg_formation_marker", { quiet = true }))
        )
        if onArenaSubscreen and allowArena and isReady("arena") then
            r.resetStagnation()
            return dispatchTo(r, "arena_resume", sArenaHub, "arena", 1800, 3600)
        end
        if onArenaChallengeListNow then
            r.resetStagnation()
            if anchors.modal_upgrade_close_x
                and nav.dismissModalCloseX(r, tracker, anchors, "modal_upgrade_close_x", {
                    reason = "close_arena_challenge_list_guard",
                    afterMs = tracker.actionDelayMs + 700,
                    maxTries = 2,
                }) then
                return
            end
            r.key("back", { afterMs = tracker.actionDelayMs + 650 })
            r.trace("recovery", {
                reason = "close_arena_challenge_list_guard_key_back",
                anchor = "modal_arena_list_title_header",
            })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            return
        end

        -- Wave 56.115 (Ops Wave 80 / mumu2:ISS-d58f2cde): Unified Explore Hub & Team Setup (`小队设置`) subscreen
        -- recognition right after `onArenaSubscreen` (so Arena Hub / Challenge List / SLG Formation always take priority!).
        --   - When `exploreDefeatLocked` or Explore disabled: exit cleanly via `<` (`explore_defeat_exit` / `explore_disabled_exit`).
        --   - When already on `小队设置` (`onTeamSetup`): dispatch directly to `loop_exp_deploy` (`explore_deploy_resume`)
        --     unless late-slice deferred (`explore_deploy_late_deferred_exit`).
        --   - When on Explore Hub (`explore_hub_header*` / `btn_explore_battle`): dispatch directly to `loop_exp_hub`
        --     (`explore_hub_resume`) WITHOUT closing Explore Hub so `mod_exploration` handles Idle Chest + Stage Push +
        --     unified defeat-streak sync; exit cleanly via `<` if late-slice deferred (`explore_hub_late_deferred_exit`).
        if onExploreUiQuick and checkCitySubscreen and not onChatScreen and not onBarracksSubscreen
            and not tracker.inArenaFlow and not onArenaScreenQuick and not onArenaSubscreen then
            local explorePolEnabledNow = isPolicyModuleEnabled(r, "explore")
                and select(1, modExplore.readExplorePolicy(r))
            if exploreDefeatLocked or not allowExplore or not explorePolEnabledNow then
                r.resetStagnation()
                local exitReason = exploreDefeatLocked and "explore_defeat_exit" or "explore_disabled_exit"
                if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = exitReason }) then
                    r.key("back", { afterMs = tracker.actionDelayMs + 650 })
                end
                r.trace(exitReason, {
                    onTeamSetup = onTeamSetup,
                    defeatLocked = exploreDefeatLocked,
                    allowExplore = allowExplore,
                    policyEnabled = explorePolEnabledNow,
                })
                return
            elseif onTeamSetup then
                if w61.checkExploreLateSlice(r, "explore_deploy_resume") then
                    r.resetStagnation()
                    if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "explore_deploy_late_deferred_exit" }) then
                        r.key("back", { afterMs = tracker.actionDelayMs + 650 })
                    end
                    r.trace("explore_deploy_late_deferred_exit", {})
                    return
                end
                r.resetStagnation()
                return dispatchTo(r, "explore_deploy_resume", "loop_exp_deploy", "explore")
            else
                if w61.checkExploreLateSlice(r, "explore_hub_resume") then
                    r.resetStagnation()
                    if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "explore_hub_late_deferred_exit" }) then
                        r.key("back", { afterMs = tracker.actionDelayMs + 650 })
                    end
                    r.trace("explore_hub_late_deferred_exit", {})
                    return
                end
                r.resetStagnation()
                return dispatchTo(r, "explore_hub_resume", "loop_exp_hub", "explore")
            end
        end
        -- Wave 56.13 (ISS-3f873082) + Wave 56.88 (Ops Wave 53 / mumu2_205439): When ALREADY on an open Daily Missions
        -- modal (`missions_header_daily` / `missions_tab_daily_active`), resume `loop_missions_claim` ONLY when `missions`
        -- is ready/not empty-locked AND (not fresh from `qq_daily_sweep` OR a green claim / growth red-dot anchor is visible).
        -- Otherwise immediately close the modal via `<` back arrow so neither `missions_resume` nor `guide_resume` loops!
        local hasWildernessModalEarly = checkCitySubscreen and anchors.modal_wilderness_explore_close_x
            and r.exists("modal_wilderness_explore_close_x", { quiet = true })
        local onDailyMissionsModal = checkCitySubscreen and not hasWildernessModalEarly
            and ((anchors.missions_header_daily and r.exists("missions_header_daily", { quiet = true }))
                or (anchors.missions_tab_daily_active and r.exists("missions_tab_daily_active", { quiet = true })))
        local justFromQqDaily = (tracker.lastQqDailyExitRound ~= nil)
            and ((currentRound() - tracker.lastQqDailyExitRound) <= 4)
        if onDailyMissionsModal then
            local canResumeMissions = allowDaily and isPolicyModuleEnabled(r, "missions")
                and isReady("missions")
                and (not justFromQqDaily or hasVisibleMissionClaimAnchor(r, anchors))
            if canResumeMissions then
                r.resetStagnation()
                return dispatchTo(r, "missions_resume", sMissionsEnter, "missions")
            end
            if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "dismiss_gated_missions_modal" }) then
                nav.tryBackOrClose(r, tracker, { anchors = anchors })
            end
            return
        end

        -- Wave 56.49 (N_store / ISS-6ab1341b) + Wave 56.81: Resume Nomadic Merchant (`游荡商人`) OR Mystery Shop (`神秘商店` -> switch tab) if already open!
        if checkCitySubscreen and allowStore and isReady("store")
            and (nav.isStoreScreen(r, anchors)
                or (anchors.store_tab_vendor_inactive and r.exists("store_tab_vendor_inactive", { quiet = true }))) then
            r.resetStagnation()
            return dispatchTo(r, "store_resume", sStoreEnter, "store", 1800, 14400)
        end

        -- Wave 56.52 (M_hero / ISS-1ab453ba): Resume Drill Camp (`英雄特训营`) if already open!
        if checkCitySubscreen and allowHeroEquip and isReady("hero_equip") and modHeroEquip.isDrillCampScreen(r, anchors) then
            r.resetStagnation()
            return dispatchTo(r, "hero_equip_resume", sHeroEquipEnter, "hero_equip", 1800, 14400)
        end

        -- Wave 56.53 (N_ranked_events / ISS-4baea864): Resume Ranked Events / SvS if already open!
        if checkCitySubscreen and allowRankedEvents and isReady("ranked_events") and modRankedEvents.isRankedEventScreen(r, anchors) then
            r.resetStagnation()
            return dispatchTo(r, "ranked_events_resume", sRankedEventsEnter, "ranked_events", 1200, 10800)
        end

        -- Wave 56.54 (N_auto_rally / ISS-6639e52a): Resume Alliance War / Auto-Join Settings if already open!
        if checkCitySubscreen and allowAutoRally and isReady("auto_rally")
            and (modAutoRally.isAutoRallySettingOpen(r, anchors) or modAutoRally.isAllianceWarScreen(r, anchors)) then
            r.resetStagnation()
            return dispatchTo(r, "auto_rally_resume", sAutoRallyEnter, "auto_rally", 2400, 27000)
        end

        -- Wave 56.55 (N_bank_embassy / ISS-d7e35e8d): Resume read-only City Buffs screen if already open!
        if checkCitySubscreen and allowBankEmbassy and isReady("bank_embassy") and modBankEmbassy.isCityBuffScreen(r, anchors) then
            r.resetStagnation()
            return dispatchTo(r, "bank_embassy_resume", sBankEmbassyEnter, "bank_embassy", 1800, 14400)
        end

        -- Wave 56.56 (N_player / ISS-6f2cc729): Resume Chief Profile if already open!
        if checkCitySubscreen and allowPlayer and isReady("player") and modPlayer.isPlayerProfileScreen(r, anchors) then
            r.resetStagnation()
            return dispatchTo(r, "player_resume", sPlayerEnter, "player", 2400, 21600)
        end

        -- Wave 56.58 (N_trap_joy / ISS-40ad78c1): Resume Bear Trap / Special Buildings if already open!
        if checkCitySubscreen and allowTrapJoy and isReady("trap_joy") and modTrapJoy.isTrapJoyScreen(r, anchors) then
            r.resetStagnation()
            return dispatchTo(r, "trap_joy_resume", sTrapJoyEnter, "trap_joy", 1200, 10800)
        end

        -- Wave 56.59 (N_merc_duel / ISS-fd177f37): Resume Alliance Duel / Mercenary screen if already open!
        if checkCitySubscreen and allowMercDuel and isReady("merc_duel") and modMercDuel.isMercDuelScreen(r, anchors) then
            r.resetStagnation()
            return dispatchTo(r, "merc_duel_resume", sMercDuelEnter, "merc_duel", 1200, 10800)
        end

        -- Wave 56.61 (N_favorites / ISS-d710ef55): Resume Wilderness Bookmarks (`收藏夹`) if already open!
        -- (`favorites` panel is a full-screen overlay that hides `hud_city_btn`, so `isFavoritesPanel` is strictly false when `onWorldMapHud == true`!)
        if checkCitySubscreen and allowFavorites and isReady("favorites") and modFavorites.isFavoritesPanel(r, anchors) then
            r.resetStagnation()
            return dispatchTo(r, "favorites_resume", sFavoritesEnter, "favorites", 1800, 14400)
        end

        -- Wave 56.78 (Ops Wave 43 / N_rank + N_truck): Resume Leaderboard (`rankpanel`/`ranklstpanel`/`playerotherpanel`) or Truck Escort if already open!
        if checkCitySubscreen and allowRank and isReady("rank")
            and (modRank.isRankMainScreen(r, anchors)
                or modRank.isRankSublistScreen(r, anchors)
                or modRank.isOtherPlayerProfileScreen(r, anchors)) then
            r.resetStagnation()
            return dispatchTo(r, "rank_resume", sRankEnter, "rank", 3600, 43200)
        end
        if checkCitySubscreen and allowTruck and isReady("truck")
            and not (anchors.btn_speedup_use_blue and r.exists("btn_speedup_use_blue", { quiet = true }))
            and not select(1, modTruck.isSpendHazardPresent(r, anchors))
            and modTruck.isAnyTruckScreen(r, anchors) then
            r.resetStagnation()
            return dispatchTo(r, "truck_resume", sTruckEnter, "truck", 1800, 14400)
        end

        -- Wave 48.2/48.3 + Wave 50 + Wave 56.13 + Wave 56.20 (ISS-6eada81a) guard: never let `btn_build_bottom_v2` /
        -- `btn_claim_green` / `btn_furnace_drawer_upgrade` hijack Exploration Hub/Battle, Hero, Bag, open Daily Missions modal,
        -- busy construction sheet, or active `construction_busy_until_ts` lock into `guide_resume`,
        -- and strictly honor `exploreDefeatLocked` so cross-slice restarts never re-enter unwinnable exploration stages!
        -- Wave 56.120 (Ops Wave 85 / mumu2:ISS-39538ae1): Also exclude `onRegularEventsQuick` so `btn_build_bottom_v2`
        -- false-matching `联盟争霸赛`'s bottom-center blue `报名` button at (350,1224) NEVER hijacks Regular Events
        -- into `guide_resume` -> tapping `报名`!
        if (not onTeamSetup or tracker.inArenaFlow)
            and (not onExploreScreen or tracker.inArenaFlow)
            and not onArenaSubscreen
            and not onRegularEventsQuick
            and not onHeroScreen and not onBagScreen and not onConstructionSheet and not onDailyMissionsModal
            and not tracker.needResourceRefill
            and allowGuide and not exploreDefeatLocked
            and ((not isConstructionBusyLocked() and isReady("guide")
                    and (anyExists(r, anchors, GUIDE_SUBSCREEN_ANCHORS, hasTopBackArrow, cityHudVisible)
                        or (inBuildingDrawer
                            and anchors.btn_building_header_upgrade_universal
                            and r.exists("btn_building_header_upgrade_universal", { quiet = true }))))
                or (anchors.chapter_header_title and r.exists("chapter_header_title", { quiet = true })
                    and ((anchors.btn_claim_green and r.exists("btn_claim_green", { quiet = true }))
                        or (anchors.btn_claim_all_green and r.exists("btn_claim_all_green", { quiet = true }))))) then
            return dispatchTo(r, "guide_resume", "follow_guide", "guide", false)
        end

        if checkCitySubscreen and allowHospital and nav.isHospitalScreen(r, anchors) then
            r.resetStagnation()
            return dispatchTo(r, "hospital_resume", sHospitalAct, "hospital", 45, 300)
        end

        -- ISS-dac5d40c / ISS-8e5eccc5 / ISS-2ff4ea8f / Wave 56.44 (ISS-dd4c4502) + Wave 56.68 (ISS-858a1306) guard:
        -- NEVER dispatch `barracks_resume` from City HUD, World Map, Hospital, or a non-Barracks construction/upgrade sheet;
        -- DO dispatch when verified `onBarracksSubscreen` (`barracks_screen_marker` / `barracks_training_progress_bar`) is visible
        -- so active training screens (`矛兵营 训练中`) exit cleanly via `btn_top_left_back_arrow` instead of falling through!
        if checkCitySubscreen and not onVipScreen and not onChatScreen and not inBuildingDrawer
            and not nav.isHospitalScreen(r, anchors)
            and (onBarracksSubscreen or (not onConstructionSheet and not onConstructionOrUpgradeSheet))
            and allowGuide and isReady("barracks")
            and (onBarracksSubscreen or anyExists(r, anchors, BARRACKS_SUBSCREEN_ANCHORS, hasTopBackArrow)) then
            local troopsHoldActive, troopsHoldRem = isFurnacePrereqTroopsHoldActive(r)
            if troopsHoldActive then
                if tracker._lastTroopsHoldTraceRound ~= currentRound() then
                    tracker._lastTroopsHoldTraceRound = currentRound()
                    r.trace("troops_deferred_for_furnace_prereq", {
                        lane = "barracks_resume",
                        remainingSec = troopsHoldRem,
                    })
                end
            else
                return dispatchTo(r, "barracks_resume", sBarracksAct, "barracks", 6, 0)
            end
        end

        -- Wave 56.35 (ISS-43ab05e1 / ISS-52bb0822 / adce) + Wave 56.69: Gate `research_resume` STRICTLY on
        -- `checkCitySubscreen` + `hasTopBackArrow` + `research_screen_marker` (NEVER bare `btn_research_start_blue`,
        -- and NEVER 720p Blizzard banner on City HUD!).
        local onResearchTree = checkCitySubscreen and hasTopBackArrow
            and anchors.research_screen_marker and r.exists("research_screen_marker", { quiet = true })
        if onResearchTree and allowResearch and isReady("research") then
            return dispatchTo(r, "research_resume", sResearchEnter, "research", 25)
        end

        if checkCitySubscreen and not inBuildingDrawer and not tracker.guideExitingAllianceTech
            and allowDaily and isPolicyModuleEnabled(r, "alliance") and isReady("alliance")
            and ((anchors.modal_alliance_welcome_banner and r.exists("modal_alliance_welcome_banner", { quiet = true }))
                or (anchors.btn_alliance_help_tile and r.exists("btn_alliance_help_tile", { quiet = true }))
                or (anchors.btn_alliance_chest_tile and r.exists("btn_alliance_chest_tile", { quiet = true }))
                or (anchors.btn_alliance_tech_tile and r.exists("btn_alliance_tech_tile", { quiet = true }))
                or (anchors.btn_alliance_territory_tile and r.exists("btn_alliance_territory_tile", { quiet = true }))
                or modAlliance.isTerritoryScreen(r, anchors)
                or modAlliance.isWarehouseModalOpen(r, anchors)
                or nav.isAllianceHelpScreen(r, anchors)
                or nav.isAllianceChestScreen(r, anchors)
                or nav.isAllianceShopScreen(r, anchors)
                or (anchors.alliance_shop_confirm_header and r.exists("alliance_shop_confirm_header", { quiet = true }))
                or nav.isAllianceTechScreen(r, anchors)
                or (anchors.btn_alliance_tech_donate_blue and r.exists("btn_alliance_tech_donate_blue", { quiet = true }))) then
            nav.persistDelete(r, "alliance_late_deferred_ts")
            nav.persistSet(r, "last_alliance_dispatch_ts", os.time())
            return dispatchTo(r, "alliance_resume", sAllianceEnter, "alliance", 120)
        elseif checkCitySubscreen and not inBuildingDrawer and modAlliance.isWarehouseModalOpen(r, anchors) then
            modAlliance.dismissWarehouseModal(r, anchors, tracker, tracker.actionDelayMs)
            return
        end

        if checkCitySubscreen and allowMobilization and isPolicyModuleEnabled(r, "mobilization")
            and isReady("mobilization") and not modMobilization.isOnCooldown(r)
            and modMobilization.isMobilizationScreen(r, anchors) then
            return dispatchTo(r, "mobilization_resume", sMobilizationEnter, "mobilization", 1800, 10800)
        end

        if onRegularEventsQuick and allowDaily and isPolicyModuleEnabled(r, "events")
            and isReady("events") and not isEventHubBackoffLocked(r) then
            local evCd = math.max(1800, resolvePolicyCooldownSec(r, "events", 1800))
            return dispatchTo(r, "events_resume", sEventsEnter, "events", math.max(900, math.floor(evCd / 2)), evCd)
        end

        if checkCitySubscreen and allowDaily and isReady("harvest_feast")
            and anchors.harvest_feast_screen_header and r.exists("harvest_feast_screen_header", { quiet = true }) then
            return dispatchTo(r, "harvest_feast_resume", sHarvestFeastEnter, "harvest_feast", 120)
        end

        if allowDaily and isReady("red_packet")
            and ((anchors.btn_red_packet_open_orange and r.exists("btn_red_packet_open_orange", { quiet = true }))
                or (anchors.chat_red_packet_card and r.exists("chat_red_packet_card", { quiet = true }))
                or (anchors.modal_red_packet_close_x and r.exists("modal_red_packet_close_x", { quiet = true }))) then
            return dispatchTo(r, "red_packet_resume", sRedPacketEnter, "red_packet", 90)
        end

        local onIntelScreen = checkCitySubscreen and nav.isIntelScreen(r, anchors)
        local hasCompletedIntelPin = onIntelScreen
            and anchors.intel_pin_completed_check
            and r.exists("intel_pin_completed_check", { quiet = true })
        if not cityHudVisible and not onBagScreen and not wildernessLocked and allowIntel
            and (hasCompletedIntelPin or (not marchQueueFullLocked and isReady("intel")))
            and (onIntelScreen
                or anyExists(r, anchors, INTEL_SUBSCREEN_ANCHORS)
                or (anchors.hud_world_btn_intel and r.exists("hud_world_btn_intel", { quiet = true }))) then
            return dispatchTo(r, "intel_resume", sIntelEnter, "intel", 150)
        end

        if checkCitySubscreen and not onChatScreen and not onBarracksSubscreen
            and not onArenaScreenQuick and not onArenaSubscreen
            and allowExplore and isPolicyModuleEnabled(r, "explore") and not exploreDefeatLocked and isReady("explore")
            and anyExists(r, anchors, EXPLORE_SUBSCREEN_ANCHORS, false, false, suppressSkillTip) then
            r.resetStagnation()
            return dispatchTo(r, "explore_resume", sExpEnter, "explore")
        elseif checkCitySubscreen and not onChatScreen and not onBarracksSubscreen
            and not onArenaScreenQuick and not onArenaSubscreen
            and allowGuide and not exploreDefeatLocked and isReady("guide")
            and modExplore.isActive(r, anchors, tracker) then
            return dispatchTo(r, "guide_explore_resume", "follow_guide", "guide", false)
        end

        -- Wave 48.2 guard: strictly exclude Bag / VIP / Hero screens and require `nav.isMailScreen` so Bag (`背包`) never hijacks into `mail_resume`!
        if checkCitySubscreen and not onBagScreen and not onVipScreen and not onHeroScreen
            and allowDaily and isReady("mail") and nav.isMailScreen(r, anchors) then
            return dispatchTo(r, "mail_resume", sMailEnter, "mail")
        end

        if onVipScreen and allowDaily and isReady("vip") then
            return dispatchTo(r, "vip_resume", sVipEnter, "vip")
        end

        if checkCitySubscreen and allowDaily and isReady("checkin")
            and ((anchors.login_gifts_free_header and r.exists("login_gifts_free_header", { quiet = true }))
                or (anchors.checkin_7day_banner and r.exists("checkin_7day_banner", { quiet = true }))) then
            return dispatchTo(r, "checkin_resume", sCheckinEnter, "checkin")
        end

        -- ISS-MUMU2-02 guard + Wave 56.88: require `missions_header_daily` (excluding Wilderness modal) and honor
        -- `justFromQqDaily` empty suppression (also handled earlier in `onDailyMissionsModal`).
        local hasWildernessModal = checkCitySubscreen and anchors.modal_wilderness_explore_close_x
            and r.exists("modal_wilderness_explore_close_x", { quiet = true })
        if checkCitySubscreen and not hasWildernessModal and allowDaily
            and isPolicyModuleEnabled(r, "missions") and isReady("missions")
            and (not justFromQqDaily or hasVisibleMissionClaimAnchor(r, anchors))
            and anchors.missions_header_daily and r.exists("missions_header_daily", { quiet = true }) then
            return dispatchTo(r, "missions_resume", sMissionsEnter, "missions")
        end

        if checkCitySubscreen and allowSurvivors
            and anchors.modal_survivor_arrive_banner
            and r.exists("modal_survivor_arrive_banner", { quiet = true }) then
            return dispatchTo(r, "survivors_arrival_resume", sSurvivorsEnter, "survivors", 30, 120)
        end

        if checkCitySubscreen and allowSurvivors and isReady("survivors")
            and ((anchors.survivors_panel_overview_marker and r.exists("survivors_panel_overview_marker", { quiet = true }))
                or (anchors.survivors_panel_details_marker and r.exists("survivors_panel_details_marker", { quiet = true }))) then
            return dispatchTo(r, "survivors_resume", sSurvivorsEnter, "survivors", 90, 180)
        end

        if checkCitySubscreen and allowBag and allowDaily and isReady("bag")
            and (onBagScreen
                or (anchors.modal_bag_res_limit_warn and r.exists("modal_bag_res_limit_warn", { quiet = true }))) then
            return dispatchTo(r, "bag_resume", sBagAct, "bag", 10)
        end

        if not inCity then
            standbyTicks = 0
            if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                subscreenMisses = 0
                subscreenEscapeCycles = 0
                unknownScreenSettleTicks = 0
                unknownFinalBackSent = false
                w62.resetUnknownCutsceneState(r, true)
                return
            end
            -- Wave 56.137 (Ops Wave 102 / mumu3:ISS-c2dd3917): When an active construction sheet (e.g. Furnace Lv.4->Lv.5)
            -- is locked by a forced `Construction Speedup` tutorial hand while `speedup.build` is policy-denied (all 3
            -- dismiss vectors proved absorbed), wait cleanly in `autoloop_standby` (ZERO ineffective taps, ZERO spend,
            -- `hasLegitimateCooldownStandby = true` via `hud_temp_badge` + `construction_busy_*` + `autoloop_standby`!)
            -- until the upgrade completes or the tutorial clears!
            if tracker.lastBackOrCloseReason == "construction_sheet_tutorial_policy_locked" then
                if not isConstructionBusyLocked() then
                    markConstructionBusy(r, "construction_tutorial_policy_wait", nil, { fromGuide = true })
                end
                tracker.constructionTutorialWaitTicks = (tracker.constructionTutorialWaitTicks or 0) + 1
                if tracker.constructionTutorialWaitTicks == 1 or (tracker.constructionTutorialWaitTicks % 5 == 0) then
                    r.trace("construction_tutorial_policy_wait", {
                        ticks = tracker.constructionTutorialWaitTicks,
                        policyDenied = true,
                    })
                end
                r.resetStagnation()
                r.heartbeat("autoloop_standby")
                if stopWhenIdle
                    or (maxCycles > 0 and tracker.constructionTutorialWaitTicks >= maxCycles)
                    or tracker.constructionTutorialWaitTicks >= 24 then
                    summary.cycles = cycleCount
                    if type(r.checkpoint) == "function" then
                        r.checkpoint("construction_tutorial_policy_wait", { safe = true })
                    end
                    r.trace("autoloop_standby_slice_complete", {
                        reason = "construction_tutorial_policy_wait",
                        standbyTicks = tracker.constructionTutorialWaitTicks,
                        cycles = cycleCount,
                    })
                    r.trace("autoloop_summary", summary)
                    r.succeed("autoloop_construction_tutorial_policy_wait")
                end
                r.sleep(2500)
                return
            end
            -- Wave 56.123 (Ops Wave 88 / mumu3:ISS-f7cd632c) + Wave 56.137: When drawer or construction-sheet dismissal
            -- exhausts its bounded escalation + 2 quiet settle ticks, jump straight into quiet bounded settle instead of
            -- firing 6 more blind taps!
            if (tracker.lastBackOrCloseReason == "drawer_dismiss_exhausted"
                or tracker.lastBackOrCloseReason == "construction_sheet_dismiss_exhausted")
                and subscreenEscapeCycles < 2 then
                subscreenEscapeCycles = 2
            end

            -- Wave 56.23 (ISS-cce2a497 + ISS-43ab05e1) + Wave 56.129 (Ops Wave 94 / mumu3:ISS-84b69bd4):
            -- Cap blind unknown-subscreen escape at 2 full 3-step cycles (6 actions max, strictly <9 period-3
            -- REPEATING_ACTION_LOOP threshold!). During quiet post-escape settle, distinguish:
            --   (A) Truly STATIC or A<->B blinking unknown screens -> fire at most 1 zero-spend `key("back")` at
            --       tick 8 and fail deterministically after `MAX_STATIC_UNKNOWN_TICKS` (14 ticks, ~35-45s).
            --   (B) Actively animating HUD-less 3D cutscenes / camera flyovers (e.g. Furnace Lv.4 snowy canyon
            --       convoy arrival lasting >57s on 720p MuMu; >=4/16 RGB grid deltas >=18 and not oscillating back
            --       to `unknownPrevSig`) -> reset `unknownStaticTicks` on genuine forward motion, wait up to
            --       `CUTSCENE_SLICE_YIELD_SEC` (74s) / `MAX_ANIM_UNKNOWN_TOTAL_TICKS` (26), and cleanly slice-yield
            --       AT MOST ONCE across watch slices (`cutscene_yield_streak < 1`, ~148s total patience across 2
            --       slices) before deterministically failing `animated_cutscene_cap` so broken loops are never masked!
            if subscreenEscapeCycles >= 2 then
                local curInterruptRound = tonumber(tracker.lastInterruptActionRound) or 0
                if curInterruptRound > lastSeenInterruptRound then
                    lastSeenInterruptRound = curInterruptRound
                    unknownScreenSettleTicks = 0
                    w62.resetUnknownCutsceneState(r, true)
                end
                unknownScreenSettleTicks = unknownScreenSettleTicks + 1
                w62.unknownTotalTicks = (w62.unknownTotalTicks or 0) + 1

                local curSig = w62.sampleUnknownScreenSig()
                local changedPts = 0
                local motionDetected = false
                if curSig then
                    if not w62.unknownLastSig then
                        w62.unknownLastSig = curSig
                    else
                        changedPts = w62.countUnknownSigDelta(curSig, w62.unknownLastSig, 18)
                        local isOscillatingPrev = w62.unknownPrevSig ~= nil
                            and w62.countUnknownSigDelta(curSig, w62.unknownPrevSig, 18) < 3
                        if changedPts >= 4 and not isOscillatingPrev then
                            motionDetected = true
                            w62.unknownPrevSig = w62.unknownLastSig
                            w62.unknownLastSig = curSig
                            w62.unknownAnimMotions = (w62.unknownAnimMotions or 0) + 1
                            w62.unknownStaticTicks = 0
                        end
                    end
                end
                if not motionDetected then
                    w62.unknownStaticTicks = (w62.unknownStaticTicks or 0) + 1
                end

                local isAnimatingCutscene = (w62.unknownAnimMotions or 0) >= 1 and (w62.unknownStaticTicks or 0) < 8
                local sliceElapsed = getSliceElapsedSec()
                if w62.unknownTotalTicks == 1 or (w62.unknownTotalTicks % 5 == 0) or motionDetected then
                    r.trace(isAnimatingCutscene and "autoloop_cutscene_animation_wait" or "autoloop_unknown_screen_wait", {
                        escapeCycles = subscreenEscapeCycles,
                        settleTicks = unknownScreenSettleTicks,
                        totalTicks = w62.unknownTotalTicks,
                        staticTicks = w62.unknownStaticTicks,
                        animMotions = w62.unknownAnimMotions,
                        changedPts = changedPts,
                        motionDetected = motionDetected,
                        elapsedSec = sliceElapsed,
                    })
                end

                if w62.unknownTotalTicks == 8 and not unknownFinalBackSent then
                    unknownFinalBackSent = true
                    r.trace("recovery", {
                        reason = "autoloop_unknown_screen_final_back",
                        escapeCycles = subscreenEscapeCycles,
                    })
                    r.key("back", { afterMs = tracker.actionDelayMs + 600 })
                    return
                end

                local animCapReached = (w62.unknownAnimMotions or 0) >= 2
                    and (w62.unknownStaticTicks or 0) <= w62.MAX_STATIC_UNKNOWN_TICKS
                    and (sliceElapsed >= w62.CUTSCENE_SLICE_YIELD_SEC
                        or w62.unknownTotalTicks >= w62.MAX_ANIM_UNKNOWN_TOTAL_TICKS)
                if animCapReached then
                    local nowTs = os.time()
                    local lastYieldTs = tonumber(nav.persistGet(r, "cutscene_yield_last_ts")) or 0
                    local prevYieldStreak = ((nowTs - lastYieldTs) <= w62.CUTSCENE_YIELD_WINDOW_SEC)
                        and (tonumber(nav.persistGet(r, "cutscene_yield_streak")) or 0)
                        or 0
                    if prevYieldStreak < w62.MAX_CONSECUTIVE_CUTSCENE_YIELDS then
                        local nextStreak = prevYieldStreak + 1
                        nav.persistSet(r, "cutscene_yield_streak", nextStreak)
                        nav.persistSet(r, "cutscene_yield_last_ts", nowTs)
                        if type(r.checkpoint) == "function" then
                            r.checkpoint("cutscene_animation_wait", { safe = true })
                        end
                        r.trace("autoloop_cutscene_slice_yield", {
                            escapeCycles = subscreenEscapeCycles,
                            totalTicks = w62.unknownTotalTicks,
                            staticTicks = w62.unknownStaticTicks,
                            animMotions = w62.unknownAnimMotions,
                            elapsedSec = sliceElapsed,
                            yieldStreak = nextStreak,
                        })
                        r.succeed("autoloop_animated_cutscene_slice_yield")
                        return
                    end
                    r.trace("autoloop_cutscene_yield_cap_exceeded", {
                        escapeCycles = subscreenEscapeCycles,
                        totalTicks = w62.unknownTotalTicks,
                        staticTicks = w62.unknownStaticTicks,
                        animMotions = w62.unknownAnimMotions,
                        elapsedSec = sliceElapsed,
                        yieldStreak = prevYieldStreak,
                    })
                    r.fail("autoloop_unknown_screen_stuck (after " .. tostring(subscreenEscapeCycles) .. " escape cycles, animated_cutscene_cap)", { screenshot = true })
                    return
                end

                if (w62.unknownStaticTicks or 0) <= w62.MAX_STATIC_UNKNOWN_TICKS
                    and (w62.unknownTotalTicks or 0) < w62.MAX_ANIM_UNKNOWN_TOTAL_TICKS then
                    r.heartbeat(isAnimatingCutscene and "autoloop_cutscene_animation_settle" or "autoloop_unknown_screen_settle")
                    r.sleep(2500)
                    return
                end
                r.fail("autoloop_unknown_screen_stuck (after " .. tostring(subscreenEscapeCycles) .. " escape cycles)", { screenshot = true })
                return
            end

            -- Wave 56.93 (Ops Wave 58 / ISS-31ab6181): Absorb up to 3 quiet cloud-transition settle ticks right after
            -- `return_from_world_map` (`hud_city_btn` tap) so 2.5-3.5s World->City white cloud screen never fires false
            -- `autoloop_themed_back_arrow_tap` onto the top-left avatar!
            if tracker._awaitingWorldReturnCloud then
                local anyHudNow = cityHudVisible or onWorldMapHud
                    or (anchors.hud_temp_badge and r.exists("hud_temp_badge", { quiet = true }))
                    or (anchors.hud_temp_badge_frost and r.exists("hud_temp_badge_frost", { quiet = true }))
                    or (anchors.hud_bottom_nav_explore_padlock and r.exists("hud_bottom_nav_explore_padlock", { quiet = true }))
                    or (anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true }))
                    or (anchors.hud_btn_hero and r.exists("hud_btn_hero", { quiet = true }))
                    or (anchors.hud_btn_mail and r.exists("hud_btn_mail", { quiet = true }))
                if anyHudNow then
                    tracker._awaitingWorldReturnCloud = false
                    tracker._worldReturnCloudSettleTicks = 0
                elseif (tracker._worldReturnCloudSettleTicks or 0) < 6 then
                    tracker._worldReturnCloudSettleTicks = (tracker._worldReturnCloudSettleTicks or 0) + 1
                    r.heartbeat("world_return_cloud_settle")
                    r.sleep(1000)
                    return
                else
                    tracker._awaitingWorldReturnCloud = false
                end
            end

            subscreenMisses = subscreenMisses + 1
            -- Day-0 early intro / pre-world-button HUD: enter follow_guide when HUD markers appear (respect cooldown & defeat lock)
            if allowGuide and not exploreDefeatLocked and isReady("guide") and ((anchors.quest_scroll_icon and r.exists("quest_scroll_icon", { quiet = true }))
                or (anchors.quest_tracker_banner and r.exists("quest_tracker_banner", { quiet = true }))
                or (anchors.hud_temp_badge and r.exists("hud_temp_badge", { quiet = true }))
                or (anchors.hud_temp_badge_frost and r.exists("hud_temp_badge_frost", { quiet = true }))) then
                return dispatchTo(r, "guide_day0_intro", "follow_guide", "guide", false)
            end
            if subscreenMisses == 2 then
                -- Wave 53 (ISS-8a8f3bb5): NEVER tap top-left when any City/World HUD marker is visible (avoids Stamina pill!),
                -- and use aspect-aware back-arrow Y (~80px on 16:9 1440x2560/720x1280 vs ~205px on 20:9 Phone — NEVER y=210 on 16:9!).
                local anyHudMarker = cityHudVisible or onWorldMapHud
                    or (anchors.hud_temp_badge and r.exists("hud_temp_badge", { quiet = true }))
                    or (anchors.hud_temp_badge_frost and r.exists("hud_temp_badge_frost", { quiet = true }))
                    or (anchors.hud_bottom_nav_explore_padlock and r.exists("hud_bottom_nav_explore_padlock", { quiet = true }))
                    or (anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true }))
                    or (anchors.hud_btn_hero and r.exists("hud_btn_hero", { quiet = true }))
                    or (anchors.hud_btn_mail and r.exists("hud_btn_mail", { quiet = true }))
                if not anyHudMarker then
                    local devW, devH = 0, 0
                    if type(getScreenSize) == "function" then
                        devW, devH = getScreenSize()
                    end
                    local shortSide = math.min(tonumber(devW) or 0, tonumber(devH) or 0)
                    local longSide = math.max(tonumber(devW) or 0, tonumber(devH) or 0)
                    local isTall20x9 = (shortSide > 0 and (longSide / shortSide) >= 1.9)
                    local backY = isTall20x9 and 205 or 80
                    r.trace("recovery", { reason = "autoloop_themed_back_arrow_tap", backY = backY, cycle = subscreenEscapeCycles + 1 })
                    r.tap(92, backY, { attach = "top_left", label = "dismiss_themed_subscreen", afterMs = tracker.actionDelayMs + 450 })
                    return
                end
            end
            if subscreenMisses == 3 then
                r.trace("recovery", { reason = "autoloop_subscreen_fallback_tap", cycle = subscreenEscapeCycles + 1 })
                r.tap(640, 520, { attach = "top", label = "dismiss_unknown_drawer", afterMs = tracker.actionDelayMs + 250 })
                return
            end
            if subscreenMisses >= 4 then
                subscreenMisses = 0
                subscreenEscapeCycles = subscreenEscapeCycles + 1
                r.trace("recovery", { reason = "autoloop_subscreen_key_back", cycle = subscreenEscapeCycles })
                r.key("back", { afterMs = tracker.actionDelayMs + 500 })
            end
            return
        end

        -- 2. On Clean City HUD: Priority + Cooldown Dispatcher
        tracker._awaitingWorldReturnCloud = false
        tracker._worldReturnCloudSettleTicks = 0
        if w62.syncPreExploreState(r) then
            w62.clampPreExploreConstructionLocks(r)
            w62.clampPreExploreEmptyLocks(r)
            marchQueueFullLocked = isMarchQueueFullLocked()
        end
        w62.syncPreQuickQueueState(r)
        subscreenMisses = 0
        subscreenEscapeCycles = 0
        unknownScreenSettleTicks = 0
        unknownFinalBackSent = false
        w62.resetUnknownCutsceneState(r, true)
        lastSeenInterruptRound = tonumber(tracker.lastInterruptActionRound) or lastSeenInterruptRound
        tracker.inArenaFlow = false
        tracker.inAllianceFlow = false
        tracker.inHospitalFlow = false
        tracker.guideExitingAllianceTech = false
        tracker.arenaQuickDeployed = false
        tracker.arenaDefenseSaveTapped = false
        tracker.subscreenBackArrowTries = 0
        tracker.subscreenHandUnblockTries = 0
        if not hasTutorialHand then
            tracker.cityHudHandUnblockTries = 0
            tracker._fromCityHudTutorial = false
        end
        tracker.buildingDrawerDismissTries = 0
        tracker.simpleDrawerDismissTries = 0
        tracker.drawerDismissEpisodeTries = 0
        tracker.constructionSheetDismissTries = 0
        tracker.constructionSheetTutorialLocked = false
        tracker.constructionTutorialWaitTicks = 0
        if nav.persistGet(r, "construction_sheet_tutorial_locked_until_ts") ~= nil then
            nav.persistDelete(r, "construction_sheet_tutorial_locked_until_ts")
        end
        tracker.worldOverlayDismissTries = 0
        tracker.worldExitTries = 0
        tracker._qqHandoffVisited = {}
        if tracker.newSpeedupsHarvested then
            tracker.newSpeedupsHarvested = false
            local buildSpeedupAllowed = select(1, r.canSpend("speedup.build", {
                edgeId = "edge:speedup.build->building_upgrade",
                context = "autoloop",
            }))
            if buildSpeedupAllowed then
                tracker.speedupsExhausted = false
                clearEmptyLock("furnace")
                -- Wave 56.17 (ISS-998ad7e7 / ISS-c53b2d75): Do NOT call `clearEmptyLock("hero")` on city speedup harvests!
                -- Speedups never unlock hero EXP/stars/skills; wiping `hero` lock/streak caused repeat empty visits on phone & mumu1.
                if nav.persistGet(r, "construction_busy_until_ts") ~= nil then
                    nav.persistDelete(r, "construction_busy_until_ts")
                    nav.persistDelete(r, "guide_construction_busy_until_ts")
                    w62.clearGuideQuestNeedsBuilder(r)
                    r.trace("construction_busy_cleared", { reason = "new_speedups_harvested" })
                end
                if not isExploreDefeatLocked() and not isEmptyLocked("intel") and not guideBlockedOnAllianceTech then
                    clearEmptyLock("guide")
                    clearCooldown("guide")
                    clearPolicyCooldown(r, "guide")
                end
                if tracker.furnaceBusyWaitingSpeedup then
                    tracker.furnaceBusyWaitingSpeedup = false
                    clearCooldown("furnace")
                end
            end
        end

        if tracker.resourcesRefilled then
            tracker.resourcesRefilled = false
            clearEmptyLock("furnace")
            clearCooldown("furnace")
            local prereqUntil = tonumber(nav.persistGet(r, "research_prereq_locked_until_ts_v2"))
            local researchPrereqCached = type(prereqUntil) == "number"
                and os.time() < prereqUntil
            if not tracker.researchPrereqLocked and not researchPrereqCached then
                clearEmptyLock("research")
                clearCooldown("research")
            end
            clearCooldown("troops")
        end

        if allowGuide and not exploreDefeatLocked and ((anchors.modal_survivor_arrival_goto and r.exists("modal_survivor_arrival_goto", { quiet = true }))
            or (isReady("guide")
                and ((anchors.tutorial_hand_dl and r.exists("tutorial_hand_dl", { quiet = true }))
                    or (anchors.tutorial_hand_dr and r.exists("tutorial_hand_dr", { quiet = true }))
                    or (anchors.tutorial_hand_ul and r.exists("tutorial_hand_ul", { quiet = true }))
                    or (anchors.tutorial_hand_up and r.exists("tutorial_hand_up", { quiet = true }))
                    or (anchors.tutorial_hand_ur and r.exists("tutorial_hand_ur", { quiet = true })))))
            and not w61.checkHubLateSlice(r, "guide_urgent", "city_queue", "urgent") then
            return dispatchTo(r, "guide_urgent", "follow_guide", "guide", 2, 0)
        end

        -- Priority 0: Urgent Safe Resource Refill (ONLY if explicitly opted in via `allowBag=true`; default OFF per product policy!)
        if allowBag and tracker.needResourceRefill and isReady("bag_refill")
            and not w61.checkHubLateSlice(r, "bag_resource_refill", "quick_modal", "priority_0") then
            markCooldown("bag_refill", 25, 210)
            return dispatchTo(r, "bag_resource_refill", sBagAct, "bag", 10, 180)
        end
        if not allowBag and tracker.needResourceRefill then
            tracker.needResourceRefill = false
        end

        -- Priority 0b: FREE Chief Orders (`加速建造`/`立即生产`/`高效工作`/`节日庆典`) ONLY when policy enabled,
        -- persisted `>= 3600s` cooldown is clear, AND `hud_btn_chief_orders_red` red dot is verified active!
        if allowChiefOrders and allowFurnaceClimb
            and isPolicyModuleEnabled(r, "chief_orders") and isReady("chief_orders")
            and anchors.hud_btn_chief_orders_red and r.exists("hud_btn_chief_orders_red", { quiet = true })
            and not w61.checkHubLateSlice(r, "chief_orders_rush_build", "quick_modal", "priority_0b") then
            local chiefCd = math.max(3600, resolvePolicyCooldownSec(r, "chief_orders", 3600))
            return dispatchTo(r, "chief_orders_rush_build", sChiefOrdersEnter, "chief_orders", math.max(1800, math.floor(chiefCd / 2)), chiefCd)
        end

        -- Compute `worldUnlocked` & Stamina-First deferral ONCE cleanly on City HUD (reused across Priority 1a, 1d, 2e & Standby).
        local worldUnlocked = (anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
            and ((anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true }))
                or (anchors.hud_btn_hero and r.exists("hud_btn_hero", { quiet = true }))
                or (anchors.hud_btn_alliance and r.exists("hud_btn_alliance", { quiet = true })))
            or false
        -- Wave 56.122 (Ops Wave 87 / mumu3:ISS-c40ed001): On pre-Explore Chapter 1-3 accounts where all bottom-nav slots
        -- are padlocked (`hud_bottom_nav_explore_padlock`), Wilderness (`World`) is genuinely locked even though
        -- `hud_world_btn` is drawn. Emit factual once-per-slice `wilderness_locked_cooldown` telemetry (`cooldownSec = 0`,
        -- NEVER persisted so Explore/Wilderness unlock wakes immediately on the very next chapter!) without wasting taps.
        if not worldUnlocked and not wildernessLocked and not tracker.wildernessUnlockedConfirmed
            and not tracker._preExploreWildernessLockedTraced
            and anchors.hud_bottom_nav_explore_padlock and r.exists("hud_bottom_nav_explore_padlock", { quiet = true }) then
            tracker._preExploreWildernessLockedTraced = true
            r.trace("wilderness_locked_cooldown", {
                cooldownSec = 0,
                reason = "pre_explore_bottom_nav_padlocked",
                inWorldEntry = false,
                preExplorePadlock = true,
            })
        end
        local gatherBaseReady = allowGather and isPolicyModuleEnabled(r, "gather") and isReady("gather") and worldUnlocked
            and not wildernessLocked and not marchQueueFullLocked
        local deferGatherForStamina, gatherUnlockedAfterConfirm = shouldDeferGatherForStaminaTasks(r, worldUnlocked, wildernessLocked, marchQueueFullLocked)

        -- Priority 1: Direct Great Furnace / Building progression via Left Quick-Queue Drawer (or centered camera)
        -- Wave 56.126 (Ops Wave 91 / mumu3 f221): On pre-Explore padlocked HUD without Quick-Queue when `allowGuide`
        -- and `quest_scroll_icon` are active, let `follow_guide` drive Ch.1-Ch.5 progression instead of `furnace_climb`!
        if allowFurnaceClimb and isReady("furnace") and not isConstructionBusyLocked()
            and not w62.isFurnacePrereqTrainingBusyLocked(r)
            and not (tracker.preExploreEarlyGame == true and allowGuide
                and not nav.hasQuickQueueTab(r, anchors)
                and anchors.quest_scroll_icon and r.exists("quest_scroll_icon", { quiet = true }))
            and (tracker.cameraCenteredOnFurnace or tracker.cameraCenteredOnBuilding
                or nav.hasQuickQueueTab(r, anchors)
                or not allowGuide)
            and not w61.checkHubLateSlice(r, "furnace_climb", "city_queue", "priority_1") then
            return dispatchTo(r, "furnace_climb", sFurnaceClimb, "furnace", 25)
        end

        -- Priority 1a (Ops Wave 34 + Wave 56.79 / ISS-0f8fdb46): Urgent Resource-Shortage Gather Wake —
        -- honors Stamina-First-Then-Long-Gather: if regenerating stamina tasks (`intel`) are still pending,
        -- dispatch `intel` FIRST before filling march slots with long multi-hour resource gathering!
        if gatherBaseReady and isGatherUrgentWakeActive() then
            if deferGatherForStamina then
                local intelReadyNow = isReady("intel") and not isIntelMarchConfirmBlocked()
                    and not isIntelEmptyLocked() and not isIntelStaminaLow()
                    and not w62.isIntelUnwinnableLocked(r)
                r.trace("gather_deferred_for_stamina_tasks", {
                    lane = "shortage_wake",
                    reason = "stamina_tasks_pending",
                    intelReady = intelReadyNow,
                    round = currentRound(),
                })
                if intelReadyNow then
                    if not checkIntelLateSlice(r, "shortage_wake") then
                        return dispatchTo(r, "intel", sIntelEnter, "intel", 150)
                    end
                elseif canWakeIntelForGatherDeferral(r) then
                    if not checkIntelLateSlice(r, "shortage_wake") then
                        local wakeOk, wakeStreak = w62.tryConsumeIntelDeadlockWake(r, "shortage_wake")
                        if wakeOk then
                            clearCooldown("intel")
                            r.trace("intel_deadlock_wake_for_gather", {
                                lane = "shortage_wake",
                                reason = "stale_intel_cd_without_cleared_marker",
                                streak = wakeStreak,
                            })
                            return dispatchTo(r, "intel", sIntelEnter, "intel", 150)
                        end
                    end
                end
            else
                if not w61.checkGatherLateSlice(r, "shortage_wake") then
                    if gatherUnlockedAfterConfirm then
                        w62.emitGatherUnlockedAfterConfirm(r, "shortage_wake")
                    end
                    r.trace("gather_priority_dispatch", {
                        lane = "shortage_wake",
                        resource = tracker.lastShortageResource or nav.persistGet(r, "last_shortage_resource") or "rotation",
                        round = currentRound(),
                    })
                    return dispatchTo(r, "world_gather", sWorldGatherEnter, "gather", 120)
                end
            end
        end

        -- Priority 1b: Keep Academy Tech Research & Barracks Troop Training 100% busy (Quick-Queue gated; 0 cost on Day-0!)
        -- Wave 56.79 (ISS-ca2c20a3 / ISS-a715c8c2) + Wave 56.104 (Ops Wave 69): Skip opening Quick-Queue for `research`
        -- when prereq-locked while Builder 1 busy, actively researching (`isResearchBusyLocked`), or late in a 90s slice
        -- (`research_late_slice_deferred`), and skip `troops` while `isTroopsBusyLocked`!
        if allowResearch and isPolicyModuleEnabled(r, "research") and isReady("research")
            and not isResearchBusyLocked()
            and not (isResearchPrereqLocked() and isConstructionBusyLocked())
            and nav.hasQuickQueueTab(r, anchors)
            and not w61.checkResearchLateSlice(r, "priority_1b") then
            return dispatchTo(r, "research", sResearchEnter, "research", 60)
        end

        if allowTroops and isPolicyModuleEnabled(r, "troops") and isReady("troops")
            and not isTroopsBusyLocked()
            and nav.hasQuickQueueTab(r, anchors) then
            local troopsHoldActive, troopsHoldRem = isFurnacePrereqTroopsHoldActive(r)
            if troopsHoldActive then
                if tracker._lastTroopsHoldTraceRound ~= currentRound() then
                    tracker._lastTroopsHoldTraceRound = currentRound()
                    r.trace("troops_deferred_for_furnace_prereq", {
                        lane = "hub_quick_troops",
                        remainingSec = troopsHoldRem,
                    })
                end
            elseif not w61.checkHubLateSlice(r, "quick_troops", "city_queue", "priority_1b") then
                return dispatchTo(r, "quick_troops", sQuickTroopsEnter, "troops", 45)
            end
        end

        -- Wave 56.40 (ISS-c46e8c68): Conservative signal-only Hospital free healing — ONLY triggers when the floating
        -- City Infirmary bandaged-soldier bubble is deterministically visible (0% overhead on healthy cities!).
        if allowHospital and isReady("hospital")
            and anchors.signal_city_hospital_wounded_bubble
            and r.exists("signal_city_hospital_wounded_bubble", { quiet = true })
            and not w61.checkHubLateSlice(r, "hospital_heal", "quick_modal", "priority_1b") then
            return dispatchTo(r, "hospital_heal", sHospitalEnter, "hospital", 60, 300)
        end

        -- Priority 1b1 (Wave 56.95 / Ops Wave 60 / ISS-2d1ea79a): Fast 2-tap top-left Survivor Arrival acceptance
        -- (`signal_hud_survivor_arrive_card`, ~2s total) MUST preempt `qq_daily_sweep`, `guide_chapter_priority`,
        -- and `gather`/`intel` fairness so arriving survivors outside the gate are accepted on the VERY FIRST City HUD
        -- visit (even while workplace `+` sweep sits in 900s `survivors_no_vacancy_cooldown`)!
        local hasSurvivorArriveCard = anchors.signal_hud_survivor_arrive_card
            and r.exists("signal_hud_survivor_arrive_card", { quiet = true })
        if allowSurvivors and hasSurvivorArriveCard and isReady("survivors_arrive")
            and not w61.checkHubLateSlice(r, "survivors_arrival", "fast_hud", "priority_1b1") then
            markCooldown("survivors_arrive", 60, 180)
            clearEmptyLock("survivors", false)
            clearCooldown("survivors")
            return dispatchTo(r, "survivors_arrival", sSurvivorsEnter, "survivors", 60, 180)
        end

        -- Priority 1b1b (Wave 56.117 / Ops Wave 82 / mumu2:ISS-b61d58c8): Fast signal-gated City HUD Missions modal
        -- (`signal_hud_missions_badge_v3`/`v1`/`v2`, ~5-8 rounds / 10-18s) MUST preempt heavy multi-step
        -- `qq_daily_sweep` (-> `hero`, ~65-75s) and World-Map `gather`/`intel` fairness (`intel_deadlock_wake_for_gather`,
        -- ~65-80s across 5-8 consecutive slices!) so persistent Quest Scroll red badges are NEVER starved into
        -- `hub_late_slice_deferred` for 30m+; leaves ~70s in the SAME slice for `qq_daily_sweep`/`intel` and incurs
        -- 0% overhead when the badge is absent or cooling (180s / 1800s+ empty backoff).
        if allowDaily and isPolicyModuleEnabled(r, "missions") and isReady("missions")
            and ((anchors.signal_hud_missions_badge_v3 and r.exists("signal_hud_missions_badge_v3", { quiet = true }))
                or (anchors.signal_hud_missions_badge and r.exists("signal_hud_missions_badge", { quiet = true }))
                or (anchors.signal_hud_missions_badge_v2 and r.exists("signal_hud_missions_badge_v2", { quiet = true })))
            and not w61.checkHubLateSlice(r, "missions", "quick_modal", "priority_1b1b") then
            tracker.speedupsExhausted = false
            return dispatchTo(r, "missions", sMissionsEnter, "missions")
        end

        -- Priority 1b1c (Wave 56.118 / Ops Wave 83 / mumu2:ISS-179dad76): Core F25 Alliance pillar anti-starvation —
        -- promote signal-gated (`signal_hud_alliance_red` OR floating `btn_city_embassy_help_bubble` that can occlude
        -- the red dot!) OR previously deferred/overdue (`alliance_late_deferred_ts` set or `>= 1800s` since
        -- `last_alliance_dispatch_ts`) Alliance visits ahead of heavy `qq_daily_sweep` & `gather`/`intel` fairness
        -- so Alliance is NEVER starved into `hub_late_slice_deferred` for 15+ consecutive slices! Strictly preserves
        -- `isPolicyModuleEnabled`, `isReady("alliance")`, `hasAnyDueSubflow` (`gated_standby` + economy), and late-slice gate.
        if allowDaily and isPolicyModuleEnabled(r, "alliance") and isReady("alliance")
            and anchors.hud_btn_alliance and r.exists("hud_btn_alliance", { quiet = true }) then
            local allianceDueNow, allianceDueReason = modAlliance.hasAnyDueSubflow(r, anchors)
            if allianceDueNow then
                local allianceDeferredTs = tonumber(nav.persistGet(r, "alliance_late_deferred_ts"))
                local lastAllianceTs = tonumber(nav.persistGet(r, "last_alliance_dispatch_ts"))
                local allianceOverdue = (type(allianceDeferredTs) == "number" and allianceDeferredTs > 0)
                    or (type(lastAllianceTs) == "number" and (os.time() - lastAllianceTs) >= 1800)
                local allianceSignalHot = (allianceDueReason == "hud_red_badge")
                    or (allianceDueReason == "hud_help_bubble")
                if allianceSignalHot or allianceOverdue then
                    if not w61.checkHubLateSlice(r, "alliance", "city_queue", "priority_1b1c") then
                        nav.persistDelete(r, "alliance_late_deferred_ts")
                        nav.persistSet(r, "last_alliance_dispatch_ts", os.time())
                        return dispatchTo(r, "alliance", sAllianceEnter, "alliance", 120)
                    else
                        nav.persistSet(r, "alliance_late_deferred_ts", os.time())
                    end
                end
            end
        end

        -- Priority 1b2 (Wave 56.84 / Ops Wave 49 / ISS-17f135a6): When Tab 1 (`城镇`) queues are all busy/cooling yet
        -- `hud_quick_queue_tab_red` stays lit and `qq_daily_sweep` is off cooldown, sweep Tab 3 (`日常`) proactively
        -- (including below-the-fold `每日活跃激励 可领取` & `灯塔情报` red dots!) BEFORE gather fairness / low-priority modules!
        if allowQqDaily and not isQqDailyCooling() and nav.hasQuickQueueRedDot(r, anchors)
            and not w61.checkQqDailyLateSlice(r, "priority_1b2") then
            return dispatchTo(r, "qq_daily_sweep", sQqDailyEnter, nil, false)
        end

        -- Priority 1c (Wave 56.93–56.94 / Ops Wave 58–59 / ISS-5cd2fccb): Early-game Chapter Quests (`quest_scroll_icon`)
        -- OR pre-Quick-Queue Guide (`quest_tracker_banner`) MUST run BEFORE `world_gather` fairness lane (Priority 1d) so
        -- 2-slot accounts (`mumu1`) NEVER lose newly freed march slots to multi-hour resource gathering while a World Beast
        -- Hunt quest (`击杀1只6级野兽`) is stalled! When `guide` is already proven to need a march slot and `marchQueueFullLocked`
        -- is active, defer cleanly without wasting an empty World visit until a march slot frees up.
        local guideBlockedOnMarchFull = isGuideWorldQuestNeedsMarch() and marchQueueFullLocked
        if allowGuide and isReady("guide")
            and (not guideBlockedOnMarchFull or hasVisibleClaimableQuestReward(r))
            and (not isGuideConstructionBusyLocked() or hasVisibleClaimableQuestReward(r))
            and ((not isGuideExploreBlocked() and anchors.quest_scroll_icon and r.exists("quest_scroll_icon", { quiet = true }))
                or (not exploreDefeatLocked and not nav.hasQuickQueueTab(r, anchors)
                    and anchors.quest_tracker_banner and r.exists("quest_tracker_banner", { quiet = true })))
            and not (w62.isGuideQuestNeedsExplore() and not hasVisibleClaimableQuestReward(r)
                and allowExplore and isPolicyModuleEnabled(r, "explore")
                and select(1, modExplore.readExplorePolicy(r)) and not exploreDefeatLocked
                and w61.checkExploreLateSlice(r, "guide_chapter_priority"))
            and not w61.checkHubLateSlice(r, "guide_chapter_priority", "city_queue", "priority_1c") then
            return dispatchTo(r, "guide_chapter_priority", "follow_guide", "guide", guideCooldownRounds, 0)
        end

        -- Priority 1d (Ops Wave 34 + Wave 56.79 / ISS-0f8fdb46): Anti-Starvation Fairness Lane for Wilderness Gathering —
        -- strictly enforces Stamina-First-Then-Long-Gather (`prioritizeStaminaBeforeGather`): dispatches `intel` first
        -- whenever stamina tasks are pending, then immediately dispatches `world_gather` once stamina tasks clear/deplete!
        local lastGatherDispatchTs = tonumber(nav.persistGet(r, "last_gather_dispatch_ts"))
        local gatherFairnessDue = (lastGatherDispatchTs == nil)
            or ((os.time() - lastGatherDispatchTs) >= GATHER_FAIRNESS_INTERVAL_SEC)
        if gatherBaseReady and gatherFairnessDue then
            if deferGatherForStamina then
                local intelReadyNow = isReady("intel") and not isIntelMarchConfirmBlocked()
                    and not isIntelEmptyLocked() and not isIntelStaminaLow()
                    and not w62.isIntelUnwinnableLocked(r)
                r.trace("gather_deferred_for_stamina_tasks", {
                    lane = "fairness",
                    reason = "stamina_tasks_pending",
                    intelReady = intelReadyNow,
                    round = currentRound(),
                })
                if intelReadyNow then
                    if not checkIntelLateSlice(r, "fairness") then
                        return dispatchTo(r, "intel", sIntelEnter, "intel", 150)
                    end
                elseif canWakeIntelForGatherDeferral(r) then
                    if not checkIntelLateSlice(r, "fairness") then
                        local wakeOk, wakeStreak = w62.tryConsumeIntelDeadlockWake(r, "fairness")
                        if wakeOk then
                            clearCooldown("intel")
                            r.trace("intel_deadlock_wake_for_gather", {
                                lane = "fairness",
                                reason = "stale_intel_cd_without_cleared_marker",
                                streak = wakeStreak,
                            })
                            return dispatchTo(r, "intel", sIntelEnter, "intel", 150)
                        end
                    end
                end
            else
                if not w61.checkGatherLateSlice(r, "fairness") then
                    if gatherUnlockedAfterConfirm then
                        w62.emitGatherUnlockedAfterConfirm(r, "fairness")
                    end
                    r.trace("gather_priority_dispatch", {
                        lane = "fairness",
                        elapsedSec = lastGatherDispatchTs and math.max(0, os.time() - lastGatherDispatchTs) or -1,
                        round = currentRound(),
                    })
                    return dispatchTo(r, "world_gather", sWorldGatherEnter, "gather", 120)
                end
            end
        end

        -- (Wave 56.117 / mumu2:ISS-b61d58c8: signal-gated `missions` promoted to Priority 1b1b above `qq_daily_sweep` & `intel`/`gather` fairness.)

        -- Priority 2b: Fast City HUD Reward Claims (Alliance Red Packets, Mail, VIP Daily Points, 7-Day Login Gifts `登录好礼`)
        if allowDaily and isReady("red_packet")
            and anchors.signal_hud_red_packet and r.exists("signal_hud_red_packet", { quiet = true })
            and not w61.checkHubLateSlice(r, "red_packet", "fast_hud", "priority_2b") then
            return dispatchTo(r, "red_packet", sRedPacketEnter, "red_packet", 90)
        end

        -- (Wave 56.95 / ISS-2d1ea79a: `signal_hud_survivor_arrive_card` promoted to Priority 1b1 above `qq_daily_sweep`.)

        if allowSurvivors and isReady("survivors")
            and ((anchors.signal_hud_survivor_vacant_glow and r.exists("signal_hud_survivor_vacant_glow", { quiet = true }))
                or (anchors.signal_hud_survivor_vacant and r.exists("signal_hud_survivor_vacant", { quiet = true })))
            and not w61.checkHubLateSlice(r, "survivors", "fast_hud", "priority_2b") then
            return dispatchTo(r, "survivors", sSurvivorsEnter, "survivors", 90, 240)
        end

        if allowDaily and isReady("mail")
            and ((anchors.signal_hud_mail_badge and r.exists("signal_hud_mail_badge", { quiet = true }))
                or (anchors.signal_hud_mail_badge_v2 and r.exists("signal_hud_mail_badge_v2", { quiet = true }))
                or (anchors.signal_hud_mail_badge_v3 and r.exists("signal_hud_mail_badge_v3", { quiet = true })))
            and not w61.checkHubLateSlice(r, "mail", "fast_hud", "priority_2b") then
            tracker.speedupsExhausted = false
            return dispatchTo(r, "mail", sMailEnter, "mail", 120)
        end

        if allowDaily and isReady("vip") and not w62.isVipDailyClaimedLocked(r)
            and anchors.signal_hud_vip_red and r.exists("signal_hud_vip_red", { quiet = true })
            and not w61.checkVipLateSlice(r, "priority_2b") then
            return dispatchTo(r, "vip", sVipEnter, "vip")
        end

        if allowDaily and isReady("checkin")
            and ((anchors.signal_hud_7day_red and r.exists("signal_hud_7day_red", { quiet = true }))
                or (anchors.signal_hud_7day_calendar_red and r.exists("signal_hud_7day_calendar_red", { quiet = true })))
            and not w61.checkHubLateSlice(r, "checkin", "quick_modal", "priority_2b") then
            tracker.speedupsExhausted = false
            return dispatchTo(r, "checkin", sCheckinEnter, "checkin")
        end

        if allowDaily and isReady("harvest_feast")
            and anchors.signal_hud_harvest_feast_red and r.exists("signal_hud_harvest_feast_red", { quiet = true })
            and not w61.checkHubLateSlice(r, "harvest_feast", "quick_modal", "priority_2b") then
            tracker.speedupsExhausted = false
            return dispatchTo(r, "harvest_feast", sHarvestFeastEnter, "harvest_feast", 120)
        end

        -- Priority 2c: Alliance Chests + FREE Tech Donations + FREE Alliance Shop + FREE Alliance Help
        -- Wave 56.72 (Ops Wave 37 / ISS-c2a8e912) + Wave 56.75 (Ops Wave 40 / ISS-e0b3a299): Pre-gate on
        -- `isPolicyModuleEnabled` + `isReady("alliance")` (honors `cond_cd:alliance_pipeline` 1800s `gated_standby`!)
        -- + `modAlliance.hasAnyDueSubflow` (red dot OR genuinely due scheduled subflow ONLY!).
        if allowDaily and isPolicyModuleEnabled(r, "alliance") and isReady("alliance")
            and anchors.hud_btn_alliance and r.exists("hud_btn_alliance", { quiet = true })
            and select(1, modAlliance.hasAnyDueSubflow(r, anchors)) then
            if not w61.checkHubLateSlice(r, "alliance", "city_queue", "priority_2c") then
                nav.persistDelete(r, "alliance_late_deferred_ts")
                nav.persistSet(r, "last_alliance_dispatch_ts", os.time())
                return dispatchTo(r, "alliance", sAllianceEnter, "alliance", 120)
            else
                nav.persistSet(r, "alliance_late_deferred_ts", os.time())
            end
        end

        -- Priority 2c2: Hero Hall Free & Owned-Key Recruits + Red-Dot Level-Ups (anti-bounce cooldown on empty recruit!)
        -- Wave 56.99 (Ops Wave 64): After an Exploration defeat, ONLY bypass `signal_hud_hero_red` for
        -- `postDefeatHeroCheck` when `isReady("hero_recruit")` (so a key/free pull may exist); otherwise mark
        -- `post_defeat_hero_checked_ts` and skip forcing a guaranteed `hero_all_capped_or_empty` busy-lock visit!
        if allowHero and isPolicyModuleEnabled(r, "hero") and isReady("hero") then
            local hasHeroHudRed = anchors.signal_hud_hero_red and r.exists("signal_hud_hero_red", { quiet = true })
            local postDefeatEligible = false
            if not hasHeroHudRed and tracker.postDefeatHeroCheck then
                if isReady("hero_recruit") then
                    postDefeatEligible = (anchors.hud_btn_hero and r.exists("hud_btn_hero", { quiet = true })) or false
                else
                    local defeatTs = tonumber(nav.persistGet(r, "explore_defeat_until_ts"))
                    if type(defeatTs) == "number" then
                        nav.persistSet(r, "post_defeat_hero_checked_ts", defeatTs)
                    end
                    tracker.postDefeatHeroCheck = false
                    r.trace("post_defeat_hero_check_skipped", {
                        reason = "hero_recruit_cooling",
                        source = "priority_2c2",
                    })
                end
            end
            if hasHeroHudRed or postDefeatEligible then
                if not w61.checkHeroLateSlice(r, "priority_2c2") then
                    local defeatTs = tonumber(nav.persistGet(r, "explore_defeat_until_ts"))
                    if tracker.postDefeatHeroCheck and type(defeatTs) == "number" then
                        nav.persistSet(r, "post_defeat_hero_checked_ts", defeatTs)
                    end
                    tracker.postDefeatHeroCheck = false
                    return dispatchTo(r, "hero", sHeroEnter, "hero", 120)
                end
            end
        end

        -- Priority 2d: Regular Events Hub (`常规活动`) & Bag Red Dot (cross-res 20:9 + 16:9/720p!)
        -- Wave 56.77 (ISS-bac21c24 / hsqsl#87): Enforce `regular_events` >= 1800s (30m) check CD + >= 3600s empty/paid backoff!
        if allowDaily and isPolicyModuleEnabled(r, "events") and isReady("events")
            and not isEventHubBackoffLocked(r)
            and select(1, sharedEventClaim.hasEventHudEntry(r, anchors))
            and not w61.checkEventsLateSlice(r, "priority_2d") then
            local evCd = math.max(1800, resolvePolicyCooldownSec(r, "events", 1800))
            return dispatchTo(r, "events", sEventsEnter, "events", math.max(900, math.floor(evCd / 2)), evCd)
        end

        if allowBag and allowDaily and isReady("bag")
            and anchors.signal_hud_bag_red and r.exists("signal_hud_bag_red", { quiet = true })
            and not w61.checkHubLateSlice(r, "bag", "quick_modal", "priority_2d") then
            tracker.speedupsExhausted = false
            return dispatchTo(r, "bag", sBagAct, "bag")
        end

        -- Priority 2d2 (Ops Wave 44 / ISS-ca2c20a3 / hsqsl#98): Quick-Queue Tab 3 (`日常`) Red-Dot Sweep —
        -- when the left Quick-Queue tab still shows a red dot while Tab 1 queues are busy/cooling, proactively sweep
        -- Tab 3 `日常` free green checkmarks (`探险挂机收益`/`每日活跃激励`/`仓库补给`/`丰盛的招待`) & safe free red-dot rows!
        if allowQqDaily and not isQqDailyCooling() and nav.hasQuickQueueRedDot(r, anchors)
            and not w61.checkQqDailyLateSlice(r, "priority_2d2") then
            return dispatchTo(r, "qq_daily_sweep", sQqDailyEnter, nil, false)
        end

        -- Priority 2e: World Map Lighthouse Intel (`灯塔情报`) FIRST, then World Map Resource Gathering (`野外采集`) ONLY after
        -- stamina tasks are cleared/depleted (Wave 56.79 / ISS-0f8fdb46); Wave 56.96 adds late-slice guard (`intel_late_slice_deferred`)!
        if allowIntel and isReady("intel") and worldUnlocked and not wildernessLocked
            and not marchQueueFullLocked and not isIntelMarchConfirmBlocked()
            and not isIntelEmptyLocked() and not isIntelStaminaLow()
            and not w62.isIntelUnwinnableLocked(r) then
            if not checkIntelLateSlice(r, "priority_2e") then
                return dispatchTo(r, "intel", sIntelEnter, "intel", 150)
            end
        end

        if gatherBaseReady then
            if deferGatherForStamina then
                local intelReadyNow = isReady("intel") and not isIntelMarchConfirmBlocked()
                    and not isIntelEmptyLocked() and not isIntelStaminaLow()
                    and not w62.isIntelUnwinnableLocked(r)
                r.trace("gather_deferred_for_stamina_tasks", {
                    lane = "priority_2e",
                    reason = "stamina_tasks_pending",
                    intelReady = intelReadyNow,
                    round = currentRound(),
                })
                if intelReadyNow then
                    if not checkIntelLateSlice(r, "priority_2e") then
                        return dispatchTo(r, "intel", sIntelEnter, "intel", 150)
                    end
                elseif canWakeIntelForGatherDeferral(r) then
                    if not checkIntelLateSlice(r, "priority_2e") then
                        local wakeOk, wakeStreak = w62.tryConsumeIntelDeadlockWake(r, "priority_2e")
                        if wakeOk then
                            clearCooldown("intel")
                            r.trace("intel_deadlock_wake_for_gather", {
                                lane = "priority_2e",
                                reason = "stale_intel_cd_without_cleared_marker",
                                streak = wakeStreak,
                            })
                            return dispatchTo(r, "intel", sIntelEnter, "intel", 150)
                        end
                    end
                end
            else
                if not w61.checkGatherLateSlice(r, "priority_2e") then
                    if gatherUnlockedAfterConfirm then
                        w62.emitGatherUnlockedAfterConfirm(r, "priority_2e")
                    end
                    return dispatchTo(r, "world_gather", sWorldGatherEnter, "gather", 120)
                end
            end
        end

        -- Main / Chapter / Building Quest progression (teleports directly to Embassy/Furnace/prereq buildings!)
        if allowGuide and not exploreDefeatLocked and isReady("guide")
            and (not guideBlockedOnMarchFull or hasVisibleClaimableQuestReward(r))
            and (not isGuideConstructionBusyLocked() or hasVisibleClaimableQuestReward(r))
            and not (w62.isGuideQuestNeedsExplore() and not hasVisibleClaimableQuestReward(r)
                and allowExplore and isPolicyModuleEnabled(r, "explore")
                and select(1, modExplore.readExplorePolicy(r))
                and w61.checkExploreLateSlice(r, "guide_chapter_priority"))
            and not w61.checkHubLateSlice(r, "guide_progress", "city_queue", "priority_2f") then
            return dispatchTo(r, "guide_progress", "follow_guide", "guide", guideCooldownRounds, 0)
        end

        local explorePolicyEnabled, _, _, exploreAllowStagePush = modExplore.readExplorePolicy(r)
        local exploreChestReady = isExploreChestReady()
        if allowExplore and explorePolicyEnabled and not exploreDefeatLocked and exploreChestReady and isReady("explore")
            and anchors.signal_hud_explore_red and r.exists("signal_hud_explore_red", { quiet = true })
            and not w61.checkHubLateSlice(r, "explore_red", "fast_hud", "priority_2g") then
            return dispatchTo(r, "explore_red", sExpEnter, "explore")
        end

        if allowExplore and explorePolicyEnabled and not exploreDefeatLocked and (exploreAllowStagePush or exploreChestReady) and isReady("explore")
            and anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true }) then
            -- Wave 56.86 (Ops Wave 51 / mumu2 truncatedTail fix) + Wave 56.108 (Ops Wave 73): Never launch a 40-55s
            -- Exploration stage push past 42s (or <12 pace-adjusted rounds) into a 90s slice; defer cleanly!
            if not exploreChestReady then
                if not w61.checkExploreLateSlice(r, "primary_dispatch") then
                    return dispatchTo(r, "explore", sExpEnter, "explore")
                end
            elseif not w61.checkHubLateSlice(r, "explore", "fast_hud", "primary_dispatch") then
                return dispatchTo(r, "explore", sExpEnter, "explore")
            end
        end

        -- When Guide & Exploration are on defeat cooldown on low-level accounts without Quick-Queue,
        -- productively climb the Great Furnace / City buildings instead of idling!
        if allowFurnaceClimb and isReady("furnace") and not isConstructionBusyLocked()
            and not w62.isFurnacePrereqTrainingBusyLocked(r)
            and (exploreDefeatLocked or (not isReady("guide") and not isReady("explore")))
            and not w61.checkHubLateSlice(r, "furnace_post_defeat_growth", "city_queue", "post_defeat") then
            return dispatchTo(r, "furnace_post_defeat_growth", sFurnaceClimb, "furnace", 25)
        end

        -- Wave 56.42 (ISS-e08d9c03) + Wave 56.108 (Ops Wave 73): All periodic low-priority subflows below are
        -- uniformly gated by pace-aware `w61.checkPeriodicLateSlice` (`maxSlicePeriodicSec=62`, `minNeedRounds=7`).
        if allowArena and isReady("arena") and nav.hasQuickQueueTab(r, anchors)
            and not w61.checkPeriodicLateSlice(r, "arena", "periodic") then
            return dispatchTo(r, "arena", sArenaEnter, "arena", 1800, 3600)
        end

        -- Wave 56.49 (N_store / ISS-6ab1341b): Nomadic Merchant (`游荡商人`) free refresh & basic-resource trades
        if allowStore and isReady("store") and nav.hasQuickQueueTab(r, anchors)
            and not w61.checkPeriodicLateSlice(r, "store", "periodic") then
            return dispatchTo(r, "store", sStoreEnter, "store", 1800, 14400)
        end

        -- Wave 56.52 (M_hero / ISS-1ab453ba): Periodic low-priority Drill Camp / Hero Gear check (>= 4h cooldown!).
        if allowHeroEquip and isReady("hero_equip") and nav.hasQuickQueueTab(r, anchors)
            and not w61.checkPeriodicLateSlice(r, "hero_equip", "periodic") then
            return dispatchTo(r, "hero_equip", sHeroEquipEnter, "hero_equip", 1800, 14400)
        end

        -- Wave 56.53 + Wave 56.77 + Wave 56.108 (N_ranked_events): Low-overhead periodic Ranked Events / Milestones
        if allowRankedEvents and isPolicyModuleEnabled(r, "events") and isReady("ranked_events")
            and not isEmptyLocked("events") and not isPolicyCooldownActive(r, "events")
            and not isEventHubBackoffLocked(r)
            and nav.hasQuickQueueTab(r, anchors)
            and not w61.checkPeriodicLateSlice(r, "ranked_events", "periodic") then
            return dispatchTo(r, "ranked_events", sRankedEventsEnter, "ranked_events", 1200, 10800)
        end

        -- Wave 56.54 (N_auto_rally / ISS-6639e52a): Low-overhead 7.5h periodic Auto-Join Rally activation/renewal!
        if allowAutoRally and isReady("auto_rally") and nav.hasQuickQueueTab(r, anchors)
            and not w61.checkPeriodicLateSlice(r, "auto_rally", "periodic") then
            return dispatchTo(r, "auto_rally", sAutoRallyEnter, "auto_rally", 2400, 27000)
        end

        -- Wave 56.55 (N_bank_embassy / ISS-d7e35e8d): Low-overhead 4h periodic Embassy Help & Daily Todo green checkmarks!
        if allowBankEmbassy and isReady("bank_embassy") and nav.hasQuickQueueTab(r, anchors)
            and not w61.checkPeriodicLateSlice(r, "bank_embassy", "periodic") then
            return dispatchTo(r, "bank_embassy", sBankEmbassyEnter, "bank_embassy", 1800, 14400)
        end

        -- Wave 56.56 (N_player / ISS-6f2cc729): Low-overhead 6h periodic Chief Profile & Gear check!
        if allowPlayer and isReady("player") and nav.hasQuickQueueTab(r, anchors)
            and not w61.checkPeriodicLateSlice(r, "player", "periodic") then
            return dispatchTo(r, "player", sPlayerEnter, "player", 2400, 21600)
        end

        -- Wave 56.58 (N_trap_joy / ISS-40ad78c1): Low-overhead 3h periodic Bear Trap & Crazy Joe check!
        if allowTrapJoy and isReady("trap_joy") and nav.hasQuickQueueTab(r, anchors)
            and not w61.checkPeriodicLateSlice(r, "trap_joy", "periodic") then
            return dispatchTo(r, "trap_joy", sTrapJoyEnter, "trap_joy", 1200, 10800)
        end

        -- Wave 56.59 (N_merc_duel / ISS-fd177f37): Low-overhead 3h periodic Mercenary & Alliance Duel check!
        if allowMercDuel and isReady("merc_duel") and nav.hasQuickQueueTab(r, anchors)
            and not w61.checkPeriodicLateSlice(r, "merc_duel", "periodic") then
            return dispatchTo(r, "merc_duel", sMercDuelEnter, "merc_duel", 1200, 10800)
        end

        -- Wave 56.60 (N_accel_ops / ISS-ae4942b2) + Wave 56.96 (Ops Wave 61 / ESC-143):
        -- Hub pre-dispatch gate honoring `accel_ops` `params.skipWhenCurrencyDenied` paired with
        -- `modAccelOps.isAnySpeedupLineAllowed`: skips silently at hub (zero empty dispatch, zero persisted cooldown)
        -- while all speedup lines are denied in `gmide.economy.json`, auto-resuming immediately if any speedup is re-enabled!
        if allowAccelOps and isPolicyModuleEnabled(r, "accel_ops") and isReady("accel_ops")
            and nav.hasQuickQueueTab(r, anchors) then
            if modAccelOps.shouldSkipForDeniedCurrency(r, "accel_ops") then
                cooldowns["accel_ops"] = currentRound() + 60
                if not w61.accelOpsCurrencySkippedTraced then
                    w61.accelOpsCurrencySkippedTraced = true
                    r.trace("module_condition_skipped", {
                        module = "accel_ops",
                        reason = "economy_policy_denied",
                        currency = "speedup.*",
                        skipWhenCurrencyDenied = true,
                        gated = true,
                    })
                end
            elseif not w61.checkPeriodicLateSlice(r, "accel_ops", "periodic") then
                return dispatchTo(r, "accel_ops", sAccelOpsEnter, "accel_ops", 900, 1800)
            end
        end

        -- Wave 56.61 (N_favorites / ISS-d710ef55): Low-overhead 4h periodic Wilderness Bookmarks (`收藏夹`) check!
        if allowFavorites and isReady("favorites") and worldUnlocked and not wildernessLocked and nav.hasQuickQueueTab(r, anchors)
            and not w61.checkPeriodicLateSlice(r, "favorites", "periodic") then
            return dispatchTo(r, "favorites", sFavoritesEnter, "favorites", 1800, 14400)
        end

        -- Wave 56.62 (N_macro_plan / ISS-20d3cdcd): Low-overhead 45m–60m cross-day Event Center & Calendar strategy sync
        if allowMacroPlan and isReady("macro_plan") and nav.hasQuickQueueTab(r, anchors)
            and not w61.checkPeriodicLateSlice(r, "macro_plan", "periodic") then
            return dispatchTo(r, "macro_plan", sMacroPlanEnter, "macro_plan", 1350, 2700)
        end

        -- Wave 56.63 (N_trials / ISS-34fee430): Low-overhead 4h Endless Trial (`无尽试炼`) free rewards & trial check!
        if allowTrials and isReady("trials") and nav.hasQuickQueueTab(r, anchors)
            and not w61.checkPeriodicLateSlice(r, "trials", "periodic") then
            return dispatchTo(r, "trials", sTrialsEnter, "trials", 1800, 14400)
        end

        -- Wave 56.78 + Wave 56.80 (Ops Wave 43/45 / N_rank): Low-overhead 12h daily Leaderboard Free Like
        if allowRank and isReady("rank") and not modRank.isOnDailyCooldown(r)
            and (nav.hasQuickQueueTab(r, anchors) or nav.isQuickQueueKnownUnlocked(r, tracker, anchors))
            and not w61.checkPeriodicLateSlice(r, "rank", "periodic") then
            return dispatchTo(r, "rank", sRankEnter, "rank", 3600, 43200)
        end

        -- Wave 56.78 (Ops Wave 43 / N_truck): HUD self-gated Truck Escort (`商队护送 / 雪原商路`)
        if allowTruck and isReady("truck") and not modTruck.isOnCooldown(r) and modTruck.hasHudTruckEntry(r, anchors)
            and not w61.checkPeriodicLateSlice(r, "truck", "periodic") then
            return dispatchTo(r, "truck", sTruckEnter, "truck", 1800, 14400)
        end

        -- Wave 56.87 (Ops Wave 52 / N_mobilization): Independent 3h/4h Alliance Mobilization milestone claim & safe tasks
        if allowMobilization and isPolicyModuleEnabled(r, "mobilization")
            and isReady("mobilization") and not modMobilization.isOnCooldown(r)
            and (type(r.shouldRun) ~= "function" or select(1, r.shouldRun("mobilization", { quiet = true })))
            and select(1, modMobilization.findEventsHubEntry(r, anchors))
            and (nav.hasQuickQueueTab(r, anchors) or nav.isQuickQueueKnownUnlocked(r, tracker, anchors)
                or (anchors.hud_btn_alliance and r.exists("hud_btn_alliance", { quiet = true })))
            and not w61.checkPeriodicLateSlice(r, "mobilization", "periodic") then
            return dispatchTo(r, "mobilization", sMobilizationEnter, "mobilization", 1800, 10800)
        end

        -- 3. Idle / Cycle Watch
        cycleCount = cycleCount + 1
        summary.cycles = cycleCount
        if stopWhenIdle or (maxCycles > 0 and cycleCount >= maxCycles) then
            r.trace("autoloop_summary", summary)
            r.succeed("autoloop_cycle_complete")
        end

        standbyTicks = standbyTicks + 1
        -- Wave 49 + Wave 52 + Wave 56.70 (ISS-3a7bacfe) Standby Starvation & Anti-Loop Guard: when all modules sit
        -- in cooldown for >= 6 standby ticks (~18-20s) on clean City HUD, gently wake the shortest non-hard-locked
        -- cooldown while NEVER re-waking the same module twice in one slice (`standbyWokenInSlice`), capping
        -- Quick-Queue standby wakes (`furnace`/`research`/`troops`) at `<= 2` per slice (`qqStandbyWakesInSlice`),
        -- and preferring non-QQ candidates whenever the previous wake was a QQ module (prevents period-2
        -- `hud_quick_queue_tab_* <-> quick_queue_close_arrow` `REPEATING_ACTION_LOOP` when all 3 city queues are busy!).
        if standbyTicks >= 6 then
            local constructionBusyLocked = isConstructionBusyLocked()
            local hasQQ = nav.hasQuickQueueTab(r, anchors)
            local candidates = {}
            local function consider(key, allowed, eligible)
                if standbyWokenInSlice[key] then
                    return
                end
                if QQ_STANDBY_MODULES[key] and qqStandbyWakesInSlice >= MAX_QQ_STANDBY_WAKES_PER_SLICE then
                    return
                end
                if isPolicyCooldownActive(r, key) then
                    return
                end
                if allowed and eligible and not isReady(key) and not isEmptyLocked(key) then
                    if (key == "guide" or key == "furnace" or key == "troops" or key == "alliance")
                        and w61.checkHubLateSlice(r, key, "city_queue", "standby_wake") then
                        return
                    end
                    local remSec = getPersistCooldownRemaining(key)
                    local remRounds = math.max(0, (cooldowns[key] or 0) - currentRound())
                    local score = remSec > 0 and remSec or (remRounds * 2)
                    candidates[#candidates + 1] = {
                        key = key,
                        score = score,
                        remSec = remSec,
                        remRounds = remRounds,
                    }
                end
            end
            local hasQuestScroll = anchors.quest_scroll_icon and r.exists("quest_scroll_icon", { quiet = true }) or false
            local guideEligible = hasQuestScroll
                or (anchors.quest_tracker_banner and r.exists("quest_tracker_banner", { quiet = true }))
                or not hasQQ
            local furnaceEligible = hasQQ or tracker.cameraCenteredOnFurnace or tracker.cameraCenteredOnBuilding
                or not allowGuide or exploreDefeatLocked
            local troopsBusyLocked = isTroopsBusyLocked() or select(1, isFurnacePrereqTroopsHoldActive(r))
            local researchBusyLocked = isResearchBusyLocked()
                or (isResearchPrereqLocked() and constructionBusyLocked)
            local guideDefeatAllowed = hasQuestScroll and (not isGuideExploreBlocked()) or (not exploreDefeatLocked)
            local guideConstructionBlocked = isGuideConstructionBusyLocked()
            local guideMarchBlocked = isGuideWorldQuestNeedsMarch() and marchQueueFullLocked
            local claimableQuestReward = hasVisibleClaimableQuestReward(r)
            consider("guide", allowGuide and isPolicyModuleEnabled(r, "guide") and guideDefeatAllowed
                and (not guideConstructionBlocked or claimableQuestReward)
                and (not guideMarchBlocked or claimableQuestReward)
                and not (w62.isGuideQuestNeedsExplore() and not claimableQuestReward
                    and allowExplore and explorePolicyEnabled and not exploreDefeatLocked
                    and not standbyWokenInSlice["guide"] and not isPolicyCooldownActive(r, "guide")
                    and not isReady("guide") and not isEmptyLocked("guide")
                    and w61.checkExploreLateSlice(r, "guide_chapter_priority")), guideEligible)
            consider("furnace", allowFurnaceClimb and not constructionBusyLocked
                and not w62.isFurnacePrereqTrainingBusyLocked(r)
                and not (tracker.preExploreEarlyGame == true and allowGuide and (not hasQQ) and hasQuestScroll), furnaceEligible)
            consider("research", allowResearch and isPolicyModuleEnabled(r, "research")
                and not researchBusyLocked
                and hasQQ
                and not standbyWokenInSlice["research"]
                and qqStandbyWakesInSlice < MAX_QQ_STANDBY_WAKES_PER_SLICE
                and not isPolicyCooldownActive(r, "research")
                and not isReady("research")
                and not isEmptyLocked("research")
                and not w61.checkResearchLateSlice(r, "standby_wake"), hasQQ)
            consider("troops", allowTroops and isPolicyModuleEnabled(r, "troops") and not troopsBusyLocked, hasQQ)
            consider("missions", allowDaily and isPolicyModuleEnabled(r, "missions"),
                (anchors.signal_hud_missions_badge_v3 and r.exists("signal_hud_missions_badge_v3", { quiet = true }))
                    or (anchors.signal_hud_missions_badge and r.exists("signal_hud_missions_badge", { quiet = true }))
                    or (anchors.signal_hud_missions_badge_v2 and r.exists("signal_hud_missions_badge_v2", { quiet = true })))
            consider("survivors", allowSurvivors,
                (anchors.signal_hud_survivor_arrive_card and r.exists("signal_hud_survivor_arrive_card", { quiet = true }))
                    or (anchors.signal_hud_survivor_vacant_glow and r.exists("signal_hud_survivor_vacant_glow", { quiet = true }))
                    or (anchors.signal_hud_survivor_vacant and r.exists("signal_hud_survivor_vacant", { quiet = true })))
            consider("mail", allowDaily,
                (anchors.signal_hud_mail_badge and r.exists("signal_hud_mail_badge", { quiet = true }))
                    or (anchors.signal_hud_mail_badge_v2 and r.exists("signal_hud_mail_badge_v2", { quiet = true }))
                    or (anchors.signal_hud_mail_badge_v3 and r.exists("signal_hud_mail_badge_v3", { quiet = true })))
            consider("vip", allowDaily
                and not w62.isVipDailyClaimedLocked(r)
                and not standbyWokenInSlice["vip"]
                and not isPolicyCooldownActive(r, "vip")
                and not isReady("vip")
                and not isEmptyLocked("vip")
                and (anchors.signal_hud_vip_red and r.exists("signal_hud_vip_red", { quiet = true }))
                and not w61.checkVipLateSlice(r, "standby_wake"), true)
            consider("checkin", allowDaily,
                (anchors.signal_hud_7day_red and r.exists("signal_hud_7day_red", { quiet = true }))
                    or (anchors.signal_hud_7day_calendar_red and r.exists("signal_hud_7day_calendar_red", { quiet = true })))
            consider("events", allowDaily and isPolicyModuleEnabled(r, "events")
                and not isEventHubBackoffLocked(r)
                and not standbyWokenInSlice["events"]
                and not isPolicyCooldownActive(r, "events")
                and not isReady("events")
                and not isEmptyLocked("events")
                and select(1, sharedEventClaim.hasEventHudEntry(r, anchors))
                and not w61.checkEventsLateSlice(r, "standby_wake"), true)
            consider("bag", allowBag and allowDaily,
                anchors.signal_hud_bag_red and r.exists("signal_hud_bag_red", { quiet = true }))
            consider("alliance", allowDaily and isPolicyModuleEnabled(r, "alliance"),
                anchors.hud_btn_alliance and r.exists("hud_btn_alliance", { quiet = true })
                    and select(1, modAlliance.hasAnyDueSubflow(r, anchors)))
            -- Wave 56.119 (Ops Wave 84 / SUB100_OPT::hero): Do NOT force-wake `hero` early during standby when
            -- `hero_skills_empty_until_ts` is actively cooling AND `hero_recruit` is cooling (eliminates early-wake
            -- storms every 2-minute slice while preserving normal scheduled Priority 2c2 `isReady("hero")` dispatch!).
            consider("hero", allowHero and isPolicyModuleEnabled(r, "hero")
                and not standbyWokenInSlice["hero"]
                and not isPolicyCooldownActive(r, "hero")
                and not isReady("hero")
                and not isEmptyLocked("hero")
                and not (((tonumber(nav.persistGet(r, "hero_skills_empty_until_ts")) or 0) > os.time())
                    and not isReady("hero_recruit"))
                and (anchors.signal_hud_hero_red and r.exists("signal_hud_hero_red", { quiet = true }))
                and not w61.checkHeroLateSlice(r, "standby_wake"), true)
            local exploreStandbyEligible = anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true }) or false
            local hasExploreRedDot = anchors.signal_hud_explore_red and r.exists("signal_hud_explore_red", { quiet = true }) or false
            local exploreStandbyAllowed = allowExplore and explorePolicyEnabled and not exploreDefeatLocked
                and (exploreAllowStagePush or exploreChestReady)
            if exploreStandbyAllowed and exploreStandbyEligible
                and not standbyWokenInSlice["explore"] and not isPolicyCooldownActive(r, "explore")
                and not isReady("explore") and not isEmptyLocked("explore")
                and not (exploreChestReady and hasExploreRedDot)
                and w61.checkExploreLateSlice(r, "standby_wake") then
                exploreStandbyEligible = false
            end
            consider("explore", exploreStandbyAllowed, exploreStandbyEligible)
            if not wildernessLocked and worldUnlocked then
                -- Wave 56.98 (Ops Wave 63): Short-circuit `checkIntelLateSlice(r, "standby_wake")` BEFORE evaluating it
                -- whenever `intel` is already policy-disabled/cooling/ready/empty-locked/stamina-low/confirm-blocked/woken,
                -- eliminating spurious `intel_late_slice_deferred` traces after `intel_all_claimed`!
                consider("intel", allowIntel and isPolicyModuleEnabled(r, "intel")
                    and not marchQueueFullLocked
                    and not isIntelMarchConfirmBlocked()
                    and not w62.isIntelUnwinnableLocked(r)
                    and not standbyWokenInSlice["intel"]
                    and not isPolicyCooldownActive(r, "intel")
                    and not isReady("intel")
                    and not isEmptyLocked("intel")
                    and not isIntelEmptyLocked()
                    and not isIntelStaminaLow()
                    and not checkIntelLateSlice(r, "standby_wake"), true)
                consider("gather", allowGather and isPolicyModuleEnabled(r, "gather")
                    and not marchQueueFullLocked
                    and not deferGatherForStamina
                    and not standbyWokenInSlice["gather"]
                    and not isPolicyCooldownActive(r, "gather")
                    and not isReady("gather")
                    and not isEmptyLocked("gather")
                    and not w61.checkGatherLateSlice(r, "standby_wake"), true)
            end

            -- Last-resort anti-starvation fallback ONLY at >= 12 standby ticks (~36s) when zero other eligible modules exist
            -- Wave 56.79 (ISS-a715c8c2) + Wave 56.96 (Ops Wave 61 / phone_effb & ISS-4e0e273d):
            --   - NEVER wake `furnace` during `constructionBusyLocked` when `speedup.build` is policy-denied.
            --   - NEVER wake `guide` during `constructionBusyLocked` UNLESS a claimable quest reward banner is visibly
            --     detected on the quest scroll (eliminates 24/24 repeated `modal_hire_builder_queue` busy-lock churn!).
            local buildSpeedupAllowedNow = type(r.canSpend) == "function"
                and select(1, r.canSpend("speedup.build", {
                    edgeId = "edge:speedup.build->building_upgrade",
                    context = "autoloop",
                })) or false
            if #candidates == 0 and constructionBusyLocked and standbyTicks >= 12 then
                if buildSpeedupAllowedNow and not w62.isFurnacePrereqTrainingBusyLocked(r) then
                    consider("furnace", allowFurnaceClimb, furnaceEligible)
                end
                if claimableQuestReward then
                    consider("guide", allowGuide and isPolicyModuleEnabled(r, "guide") and guideDefeatAllowed, guideEligible)
                end
            end

            local standbyWakeSuppressed = false
            if #candidates > 0 then
                local prevWasQQ = (lastStandbyWakeKey ~= nil) and (QQ_STANDBY_MODULES[lastStandbyWakeKey] == true)
                table.sort(candidates, function(a, b)
                    local pa = (a.key == lastStandbyWakeKey) and 1 or 0
                    local pb = (b.key == lastStandbyWakeKey) and 1 or 0
                    if pa ~= pb then
                        return pa < pb
                    end
                    if prevWasQQ then
                        local qa = QQ_STANDBY_MODULES[a.key] and 1 or 0
                        local qb = QQ_STANDBY_MODULES[b.key] and 1 or 0
                        if qa ~= qb then
                            return qa < qb
                        end
                    end
                    if a.score ~= b.score then
                        return a.score < b.score
                    end
                    return a.key < b.key
                end)
                local pick = candidates[1]
                if w61.checkStandbyWakeLateSlice(r, pick.key, pick.remSec)
                    or w61.checkCandidateTierLateSlice(r, pick.key, "standby_wake") then
                    standbyWakeSuppressed = true
                else
                    local ticksWaited = standbyTicks
                    clearCooldown(pick.key)
                    lastStandbyWakeKey = pick.key
                    standbyWokenInSlice[pick.key] = true
                    if QQ_STANDBY_MODULES[pick.key] then
                        qqStandbyWakesInSlice = qqStandbyWakesInSlice + 1
                    end
                    standbyTicks = 0
                    r.trace("autoloop_standby_wake", {
                        module = pick.key,
                        prevRemSec = pick.remSec,
                        prevRemRounds = pick.remRounds,
                        standbyTicks = ticksWaited,
                        constructionBusy = constructionBusyLocked,
                        qqWakes = qqStandbyWakesInSlice,
                    })
                    return
                end
            end

            -- Wave 56.17 (ISS-998ad7e7 / ISS-c53b2d75) + Wave 56.70 (ISS-3a7bacfe): When all eligible modules are
            -- legitimately on cooldown / empty-backoff / QQ standby cap / late-slice wake guard, exit cleanly with
            -- SUCC_EXIT once >= 1 real action occurred in this slice (12 ticks ~30s once QQ standby cap reached,
            -- or 24 ticks ~65-75s otherwise — safely below gmRuntime's 120s maxHeartbeatSec & 15-tick starvation!).
            local sliceHits = math.max(0, (tonumber(_G.GM_HIT_COUNT) or 0) - sliceStartHits)
            local standbyExitTicks = (qqStandbyWakesInSlice >= MAX_QQ_STANDBY_WAKES_PER_SLICE) and 12 or 24
            if (#candidates == 0 or standbyWakeSuppressed) and standbyTicks >= standbyExitTicks and sliceHits > 0 then
                summary.cycles = cycleCount
                if type(r.checkpoint) == "function" then
                    r.checkpoint("standby_idle", { safe = true })
                end
                r.trace("autoloop_standby_slice_complete", {
                    standbyTicks = standbyTicks,
                    sliceHits = sliceHits,
                    qqWakes = qqStandbyWakesInSlice,
                    cycles = cycleCount,
                })
                r.trace("autoloop_summary", summary)
                r.succeed("autoloop_standby_all_cooldown")
            end
        end

        r.heartbeat("autoloop_standby")
        r.sleep(2500)
    end)

    return hubState
end

return M