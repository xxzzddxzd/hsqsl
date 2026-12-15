-- whiteout/mod_hero.lua
-- Reusable Hero Hall module:
--   1. M.tryFreeRecruit / M.tryLevelUpRedDot: atomic helpers for whiteout-auto-guide
--   2. M.registerFlow: full standalone / composable Hero flow
--      (City HUD -> Hero List -> Free Recruit ONLY -> Optional Red-Dot Level-Up -> Return to City).
-- Strictly ZERO diamond / key spending: only taps green Free recruit button.

local nav = require("whiteout.common_nav")

local M = {}

local KEY_ANCHOR_MIN_KEYS = {
    btn_recruit_silver_key_multi = 10,
    btn_recruit_gold_key_multi = 10,
    btn_recruit_silver_key_x2 = 2,
    btn_recruit_silver_key_x1 = 1,
    btn_recruit_gold_key_x1 = 1,
}

local EMPTY_SKILL_BACKOFF_SCHEDULE = { 1800, 3600, 7200 }

local function resolveKeySpendTarget(keyAnchor)
    if string.find(tostring(keyAnchor or ""), "gold", 1, true) then
        return "item.gold_key", "edge:gold_key->hero_shard"
    end
    return "item.silver_key", "edge:silver_key->hero_shard"
end

-- Wave 56.74 (Wave 51 Operator Policy 63d0fe46a28c1368): Reads `hero_hall_and_recruit` policy (`enabled`, `cooldownSec`,
-- `params.minKeysToRecruit`) via `rt.getModulePolicy`/`rt.getModuleParam` with clean fallbacks when policy is absent.
function M.readHeroPolicy(r, opts)
    opts = opts or {}
    local enabled = true
    local cooldownSec = tonumber(opts.heroCooldownSec)
    local minKeys = tonumber(opts.minKeysToRecruit)
    if r and type(r.getModulePolicy) == "function" then
        local mp = r.getModulePolicy("hero_hall_and_recruit")
        if type(mp) == "table" then
            if mp.enabled == false then
                enabled = false
            end
            if cooldownSec == nil and tonumber(mp.cooldownSec) and tonumber(mp.cooldownSec) > 0 then
                cooldownSec = math.floor(tonumber(mp.cooldownSec))
            end
        end
    end
    if minKeys == nil and r and type(r.getModuleParam) == "function" then
        minKeys = tonumber(r.getModuleParam("hero_hall_and_recruit", "minKeysToRecruit", 1))
    end
    cooldownSec = (cooldownSec and cooldownSec > 0) and math.floor(cooldownSec) or 180
    minKeys = (minKeys ~= nil) and math.max(0, math.floor(minKeys)) or 1
    return enabled, cooldownSec, minKeys
end

local function isKeyAnchorAllowedByPolicy(keyAnchor, minKeysToRecruit)
    if minKeysToRecruit <= 0 then
        return false
    end
    local anchorKeys = KEY_ANCHOR_MIN_KEYS[keyAnchor] or 1
    return anchorKeys >= minKeysToRecruit
end

-- Wave 56.133 (Ops Wave 98 / mumu3:ISS-0089af36): Detects Hero List across `zh-Hans`, `en`, and all resolutions
-- via Tier-0 pure-visual `hero_list_sort_dropdown` + localized `hero_list_header` / `btn_hero_recruit_entry*`
-- (ZERO `if locale ==` branches!).
function M.isOnHeroList(r, anchors)
    if not anchors then return false end
    return (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
        or (anchors.hero_list_sort_dropdown and r.exists("hero_list_sort_dropdown", { quiet = true }))
        or (anchors.btn_hero_recruit_entry_right and r.exists("btn_hero_recruit_entry_right", { quiet = true }))
        or ((anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }))
            and anchors.btn_hero_recruit_entry and r.exists("btn_hero_recruit_entry", { quiet = true }))
        or false
end

-- Wave 56.133: Detects Hero Detail / Story / Star-Up subscreens across all locales & resolutions.
function M.isOnHeroDetail(r, anchors)
    if not anchors then return false end
    return (anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
        or (anchors.hero_detail_tab_attr_3tab and r.exists("hero_detail_tab_attr_3tab", { quiet = true }))
        or (anchors.hero_detail_tab_skill_active_red and r.exists("hero_detail_tab_skill_active_red", { quiet = true }))
        or (anchors.hero_detail_tab_skill_active_red_3tab and r.exists("hero_detail_tab_skill_active_red_3tab", { quiet = true }))
        or (anchors.modal_hero_story_close_x and r.exists("modal_hero_story_close_x", { quiet = true }))
        or ((anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }))
            and anchors.hero_starup_screen_header and r.exists("hero_starup_screen_header", { quiet = true }))
        or false
end

-- Detects whether the current screen is Hero Recruitment (`英雄招募` / `Hero Recruitment`) across 1440x3200, 1440x2560, and 720x1280.
function M.isOnRecruitScreen(r, anchors)
    if not anchors then return false end
    return (anchors.hero_recruit_screen_marker and r.exists("hero_recruit_screen_marker", { quiet = true }))
        or (anchors.hero_recruit_screen_marker_v2 and r.exists("hero_recruit_screen_marker_v2", { quiet = true }))
        or (anchors.hero_recruit_preview_icon and r.exists("hero_recruit_preview_icon", { quiet = true }))
        or false
end

-- Attempts a single free hero recruitment tap (green Free button ONLY; never taps key/diamond yellow button).
function M.tryFreeRecruit(r, tracker, anchors)
    local px, py, m = r.find("btn_recruit_free_green", { quiet = true })
    if px then
        if not (tracker.isSameSpot("btn_recruit_free_green", px, py) and tracker.streak >= 2) then
            tracker.guidePendingKeyConfirm = false
            r.resetStagnation()
            tracker.tapMatch(r, anchors, "btn_recruit_free_green", px, py, m, tracker.actionDelayMs + 1200)
            return true
        end
    end
    return false
end

-- Double-gated ZERO-DIAMOND helper: taps yellow `确定` ONLY when strictly inside a pending owned-key recruit
-- AND confirmed NOT on a diamond/cash-shop/first-topup dialog.
local function tryTapKeyConfirm(r, anchors, afterMs)
    if not (anchors and anchors.btn_hero_key_confirm_yellow) then
        return false
    end
    if (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
        or (anchors.modal_cash_shop_header and r.exists("modal_cash_shop_header", { quiet = true }))
        or (anchors.modal_first_topup_banner and r.exists("modal_first_topup_banner", { quiet = true }))
        or (anchors.modal_first_topup_close_x and r.exists("modal_first_topup_close_x", { quiet = true })) then
        return false
    end
    return r.tapAnchor("btn_hero_key_confirm_yellow", { quiet = true, afterMs = afterMs }) == true
end

-- Attempts a free hero recruit first, or strictly OWNED Silver/Gold Key recruit when on `英雄招募`
-- (sim=92 locked to metallic Key icon + WHITE count; NEVER matches diamond icons or red 0-key counts).
-- Also confirms `使用确认 -> 确定` when gated by tracker.guidePendingKeyConfirm (capped at 2 tries).
function M.tryFreeOrKeyRecruit(r, tracker, anchors, maxKeyRecruits)
    local cap = tonumber(maxKeyRecruits) or 2
    if tracker.guidePendingKeyConfirm then
        local hasConfirmUi = (anchors.btn_hero_key_confirm_yellow and r.exists("btn_hero_key_confirm_yellow", { quiet = true }))
            or (anchors.alliance_shop_confirm_header and r.exists("alliance_shop_confirm_header", { quiet = true }))
        if hasConfirmUi then
            if (tracker.guideKeyConfirmTries or 0) >= 2 then
                tracker.guidePendingKeyConfirm = false
                tracker.guideKeyConfirmTries = 0
                if not r.tapAnchor("modal_close_x_mid", { quiet = true, afterMs = tracker.actionDelayMs + 350 }) then
                    r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = tracker.actionDelayMs + 750 })
                end
                r.trace("guide_hero_key_confirm_breaker", {})
                return false
            end
            if tryTapKeyConfirm(r, anchors, tracker.actionDelayMs + 2000) then
                tracker.guideKeyConfirmTries = (tracker.guideKeyConfirmTries or 0) + 1
                r.resetStagnation()
                r.trace("guide_hero_key_confirm", { attempt = tracker.guideKeyConfirmTries })
                return true
            end
            tracker.guideKeyConfirmTries = (tracker.guideKeyConfirmTries or 0) + 1
            return false
        end
    end

    if M.tryFreeRecruit(r, tracker, anchors) then
        tracker.guideKeyConfirmTries = 0
        return true
    end

    if M.isOnRecruitScreen(r, anchors) then
        tracker.guidePendingKeyConfirm = false
        tracker.guideKeyConfirmTries = 0
        local _, _, minKeysToRecruit = M.readHeroPolicy(r)
        if (tracker.guideKeyRecruits or 0) < cap and minKeysToRecruit > 0 then
            for _, keyAnchor in ipairs({ "btn_recruit_silver_key_x1", "btn_recruit_silver_key_x2", "btn_recruit_silver_key_multi", "btn_recruit_gold_key_multi", "btn_recruit_gold_key_x1" }) do
                if anchors[keyAnchor] and isKeyAnchorAllowedByPolicy(keyAnchor, minKeysToRecruit) then
                    local px, py = r.find(keyAnchor, { quiet = true })
                    if px and not (tracker.isSameSpot(keyAnchor, px, py) and tracker.streak >= 2) then
                        local keyNode, keyEdge = resolveKeySpendTarget(keyAnchor)
                        local ok, tag = r.commitSpend(keyNode, keyAnchor, {
                            edgeId = keyEdge,
                            context = "hero_recruit",
                            quiet = true,
                            label = keyAnchor,
                            afterMs = tracker.actionDelayMs + 1500,
                        })
                        if ok then
                            tracker.recordTap(keyAnchor, px, py)
                            tracker.guideKeyRecruits = (tracker.guideKeyRecruits or 0) + 1
                            tracker.guidePendingKeyConfirm = (tag ~= "dry_commit")
                            tracker.guideKeyConfirmTries = 0
                            r.resetStagnation()
                            r.trace("guide_hero_key_recruit", { anchor = keyAnchor, item = keyNode, count = tracker.guideKeyRecruits })
                            return true
                        end
                    end
                end
            end
        end
    end

    return false
end

-- Attempts a single hero level-up tap ONLY when red-dot proves XP is sufficient, no spend/shortage modal is open,
-- & policy allows `item.hero_xp`.
-- Wave 56.133: Falls back to universal `hero_levelup_red_dot` (same as `sDetail`) when `btn_hero_levelup_blue`
-- is absent or occluded by a tutorial hand across non-`zh-Hans` locales!
-- Wave 56.136 (Ops Wave 101 / mumu3:ISS-e1048c34 P0): Guard against active `modal_get_more_header`/cash/diamond
-- modals and pace `afterMs = actionDelayMs + 350` so rapid taps never overrun stale red-dot frames into `Obtain more`!
function M.tryLevelUpRedDot(r, tracker, anchors)
    if anchors and ((anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }))
        or (anchors.modal_cash_shop_header and r.exists("modal_cash_shop_header", { quiet = true }))
        or (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
        or (anchors.modal_first_topup_banner and r.exists("modal_first_topup_banner", { quiet = true }))
        or (anchors.modal_first_topup_close_x and r.exists("modal_first_topup_close_x", { quiet = true }))) then
        return false
    end
    if r.exists("hero_levelup_red_dot", { quiet = true }) then
        local lvlAnchor = (anchors and anchors.btn_hero_levelup_blue and r.exists("btn_hero_levelup_blue", { quiet = true }))
            and "btn_hero_levelup_blue" or "hero_levelup_red_dot"
        local px, py = r.find(lvlAnchor, { quiet = true })
        if px then
            if not (tracker.isSameSpot(lvlAnchor, px, py) and tracker.streak >= 8) then
                local ok = r.commitSpend("item.hero_xp", lvlAnchor, {
                    edgeId = "edge:hero_xp->hero_growth",
                    context = "hero_level_up",
                    quiet = true,
                    label = lvlAnchor,
                    afterMs = tracker.actionDelayMs + 350,
                })
                if ok then
                    tracker.recordTap(lvlAnchor, px, py)
                    r.resetStagnation()
                    return true
                end
            end
        end
    end
    return false
end

-- Registers a full reusable Hero Hall FSM:
--   <prefix>_enter -> <prefix>_list -> <prefix>_recruit -> (<prefix>_detail) -> <prefix>_exit
-- When opts.recruitOnly == true (used by whiteout-daily), runs free recruit only and exits to City.
function M.registerFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "hero"
    local recruitOnly = opts.recruitOnly == true
    local maxFreeRecruits = tonumber(opts.maxFreeRecruits) or 3
    local maxKeyRecruits = recruitOnly and 0 or (tonumber(opts.maxKeyRecruits) or 3)
    local maxHeroBrowse = tonumber(opts.maxHeroBrowse) or 4
    local maxLevelUpsPerHero = tonumber(opts.maxLevelUpsPerHero) or 15
    local maxStarUpsPerHero = tonumber(opts.maxStarUpsPerHero) or 6
    local maxSkillUpsPerHero = tonumber(opts.maxSkillUpsPerHero) or 6
    local heroRecruitCooldownRounds = tonumber(opts.heroRecruitCooldownRounds) or 15
    local isRecruitCoolingFn = opts.isRecruitCooling
    local onRecruitEmpty = opts.onRecruitEmpty
    local onEmptyVisit = opts.onEmptyVisit
    local shouldYieldForSliceBudget = opts.shouldYieldForSliceBudget
    local onSliceBudgetYield = opts.onSliceBudgetYield
    local nextState = opts.nextState
    local summary = opts.summary
    local delay = tracker.actionDelayMs

    local SKILL_SLOTS = {
        { x = 250, y = 940, label = "hero_skill_slot_1" },
        { x = 160, y = 1265, label = "hero_skill_slot_2" },
        { x = 250, y = 1595, label = "hero_skill_slot_3" },
        { x = 1185, y = 940, label = "hero_skill_slot_4" },
        { x = 1280, y = 1265, label = "hero_skill_slot_5" },
        { x = 1185, y = 1595, label = "hero_skill_slot_6" },
    }

    local sEnter = prefix .. "_enter"
    local sList = prefix .. "_list"
    local sRecruit = prefix .. "_recruit"
    local sDetail = prefix .. "_detail"
    local sExit = prefix .. "_exit"

    local st = {
        enterMisses = 0,
        qqCloseTries = 0,
        sliceBudgetYielded = false,
        listWait = 0,
        recruitEntryMisses = 0,
        recruitDone = false,
        freeRecruits = 0,
        keyRecruits = 0,
        shardUnlocks = 0,
        pendingShardUnlock = false,
        shardUnlockRecorded = false,
        shardUnlockTicks = 0,
        pendingDetailShardReveal = false,
        detailShardRevealTicks = 0,
        pendingKeyConfirm = false,
        keyConfirmTries = 0,
        recruitObserved = false,
        recruitEnterSettle = 0,
        recruitAnimTicks = 0,
        levelUpDone = false,
        topHeroInspected = false,
        heroBrowseCount = 0,
        browseDir = nil,
        equipRedChecked = false,
        equipRedSeen = false,
        heroLevelTaps = 0,
        heroLevelShortage = false,
        postLevelUpSettleTicks = 0,
        totalLevelUps = 0,
        starUpChecked = false,
        inStarUpScreen = false,
        starUpObserved = false,
        starUpEnterSettleTicks = 0,
        starUpWaitTicks = 0,
        heroStarUps = 0,
        totalStarUps = 0,
        skillChecked = false,
        inSkillTab = false,
        skillSubflowOpen = false,
        skillManualShortage = false,
        skillSlotIdx = 1,
        skillSlotTapped = false,
        skillSlotTaps = 0,
        heroSkillUps = 0,
        totalSkillUps = 0,
        storyChecked = false,
        pendingStoryOpen = false,
        storyOpenSettleTicks = 0,
        storyBoxTapped = false,
        storyTabSwitches = 0,
        storyChecks = 0,
        storyClaimed = 0,
        detailObserved = false,
        detailEnterSettle = 0,
        detailWait = 0,
        detailFadeSettleTicks = 0,
        exitTicks = 0,
        exitLoops = 0,
    }

    local function isHeroAttrTab(r)
        return (anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
            or (anchors.hero_detail_tab_attr_3tab and r.exists("hero_detail_tab_attr_3tab", { quiet = true }))
            or false
    end

    local function hasSkillActiveRed(r)
        return (anchors.hero_detail_tab_skill_active_red and r.exists("hero_detail_tab_skill_active_red", { quiet = true }))
            or (anchors.hero_detail_tab_skill_active_red_3tab and r.exists("hero_detail_tab_skill_active_red_3tab", { quiet = true }))
            or false
    end

    local function isSkillTabEmptyCooling(r)
        local untilTs = tonumber(nav.persistGet(r, "hero_skills_empty_until_ts"))
        if type(untilTs) == "number" then
            if os.time() < untilTs then
                return true, math.max(1, math.floor(untilTs - os.time()))
            end
            nav.persistDelete(r, "hero_skills_empty_until_ts")
        end
        return false, 0
    end

    local function clearEmptySkillTab(r)
        nav.persistDelete(r, "hero_skills_empty_until_ts")
        nav.persistDelete(r, "hero_skills_empty_streak")
    end

    local function recordEmptySkillTab(r, reason)
        local prevStreak = tonumber(nav.persistGet(r, "hero_skills_empty_streak")) or 0
        local nextStreak = (st.totalSkillUps > 0) and 1 or (prevStreak + 1)
        local customCd = tonumber(opts.emptySkillCooldownSec)
        local cdSec = customCd and customCd > 0 and math.floor(customCd)
            or EMPTY_SKILL_BACKOFF_SCHEDULE[math.min(nextStreak, #EMPTY_SKILL_BACKOFF_SCHEDULE)]
        nav.persistSet(r, "hero_skills_empty_streak", nextStreak)
        nav.persistSet(r, "hero_skills_empty_until_ts", os.time() + cdSec)
        r.trace("hero_skills_empty_backoff", {
            cooldownSec = cdSec,
            streak = nextStreak,
            reason = reason or "skills_capped_or_insufficient_manuals",
            browse = st.heroBrowseCount,
        })
        return cdSec, nextStreak
    end

    local function openSkillSubflow(r, meta)
        if not st.skillSubflowOpen then
            st.skillSubflowOpen = true
            if type(r.enterSubflow) == "function" then
                r.enterSubflow("hero:skills", meta or {})
            end
        end
    end

    local function closeSkillSubflow(r, reason)
        if not st.skillSubflowOpen then
            return
        end
        st.skillSubflowOpen = false
        if type(r.exitSubflow) == "function" then
            if st.heroSkillUps > 0 then
                r.exitSubflow("hero:skills", {
                    outcome = "effective",
                    count = st.heroSkillUps,
                    reason = reason or "skills_upgraded",
                })
            else
                r.exitSubflow("hero:skills", {
                    outcome = "busy",
                    count = 0,
                    reason = reason or (st.skillManualShortage and "skills_insufficient_manuals" or "skills_capped_or_insufficient_manuals"),
                })
            end
        end
    end

    local function resetHeroDetailState()
        st.equipRedChecked = false
        st.heroLevelTaps = 0
        st.heroLevelShortage = false
        st.postLevelUpSettleTicks = 0
        st.starUpChecked = false
        st.inStarUpScreen = false
        st.starUpObserved = false
        st.starUpEnterSettleTicks = 0
        st.starUpWaitTicks = 0
        st.heroStarUps = 0
        st.skillChecked = false
        st.inSkillTab = false
        st.skillSubflowOpen = false
        st.skillManualShortage = false
        st.skillSlotIdx = 1
        st.skillSlotTapped = false
        st.skillSlotTaps = 0
        st.heroSkillUps = 0
        st.storyChecked = false
        st.pendingStoryOpen = false
        st.storyOpenSettleTicks = 0
        st.storyBoxTapped = false
        st.storyTabSwitches = 0
        st.detailObserved = false
        st.detailEnterSettle = 0
        st.detailWait = 0
        st.detailFadeSettleTicks = 0
    end

    local function resetFlow()
        st.enterMisses = 0
        st.qqCloseTries = 0
        st.sliceBudgetYielded = false
        st.listWait = 0
        st.recruitEntryMisses = 0
        st.recruitDone = false
        st.freeRecruits = 0
        st.keyRecruits = 0
        st.shardUnlocks = 0
        st.pendingShardUnlock = false
        st.shardUnlockRecorded = false
        st.shardUnlockTicks = 0
        st.pendingDetailShardReveal = false
        st.detailShardRevealTicks = 0
        st.pendingKeyConfirm = false
        st.keyConfirmTries = 0
        st.recruitObserved = false
        st.recruitEnterSettle = 0
        st.recruitAnimTicks = 0
        st.levelUpDone = false
        st.topHeroInspected = false
        st.heroBrowseCount = 0
        st.browseDir = nil
        st.equipRedSeen = false
        st.totalLevelUps = 0
        st.totalStarUps = 0
        st.totalSkillUps = 0
        st.storyChecks = 0
        st.storyClaimed = 0
        resetHeroDetailState()
        st.exitTicks = 0
        st.exitLoops = 0
    end

    local function hasRecruitEntry(r)
        return (anchors.btn_hero_recruit_entry and r.exists("btn_hero_recruit_entry", { quiet = true }))
            or (anchors.btn_hero_recruit_entry_right and r.exists("btn_hero_recruit_entry_right", { quiet = true }))
            or false
    end

    local function tapRecruitEntry(r, afterMs)
        if anchors.btn_hero_recruit_entry_right
            and r.tapAnchor("btn_hero_recruit_entry_right", { quiet = true, afterMs = afterMs }) then
            return true
        end
        if anchors.btn_hero_recruit_entry
            and r.tapAnchor("btn_hero_recruit_entry", { quiet = true, afterMs = afterMs }) then
            return true
        end
        return false
    end

    local function finishFlow(r, reason)
        local yieldedForBudget = st.sliceBudgetYielded == true
        local finalReason = yieldedForBudget and "hero_slice_budget_yield" or (reason or "hero_complete")
        closeSkillSubflow(r, finalReason)
        local wasEmpty = (st.freeRecruits == 0 and st.keyRecruits == 0 and st.shardUnlocks == 0
            and st.totalLevelUps == 0 and st.totalStarUps == 0 and st.totalSkillUps == 0)
        local finishStats = {
            reason = finalReason,
            wasEmpty = wasEmpty,
            yieldedForBudget = yieldedForBudget,
            freeRecruits = st.freeRecruits,
            keyRecruits = st.keyRecruits,
            totalLevelUps = st.totalLevelUps,
            totalStarUps = st.totalStarUps,
            totalSkillUps = st.totalSkillUps,
            browsed = st.heroBrowseCount,
            browseDir = st.browseDir or "none",
            equipRedSeen = st.equipRedSeen == true,
        }
        if yieldedForBudget and type(onSliceBudgetYield) == "function" then
            onSliceBudgetYield(r, finalReason, finishStats)
        end
        if wasEmpty and not yieldedForBudget then
            r.trace("hero_all_capped_or_empty", { reason = finalReason, topHeroInspected = st.topHeroInspected == true })
            if type(onEmptyVisit) == "function" then
                onEmptyVisit(r, finalReason)
            end
        end
        if type(opts.onFinish) == "function" then
            opts.onFinish(r, finishStats)
        end
        resetFlow()
        tracker.inHeroDetail = false
        tracker.resetStreak()
        if nextState then
            return nextState
        end
        r.succeed(finalReason)
    end

    rt.state(sEnter, function(r)
        if M.isOnHeroList(r, anchors)
            or hasRecruitEntry(r)
            or (anchors.hero_card_recruitable_green and r.exists("hero_card_recruitable_green", { quiet = true })) then
            st.enterMisses = 0
            st.listWait = 0
            return sList
        end
        if M.isOnRecruitScreen(r, anchors)
            or r.exists("btn_recruit_free_green", { quiet = true }) then
            st.enterMisses = 0
            st.recruitObserved = true
            st.recruitEnterSettle = 0
            st.recruitAnimTicks = 0
            local recruitCooling = (tracker.heroRecruitSkipUntil or 0) > (tracker.totalRounds or 0)
            if recruitCooling and not r.exists("btn_recruit_free_green", { quiet = true }) then
                st.recruitDone = true
                if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 950 }) then
                    st.listWait = 0
                    return sList
                end
                st.exitTicks = 0
                return sExit
            end
            return sRecruit
        end
        local inBuildingDrawerHero = (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
            or (anchors.building_tab_furniture_active_border and r.exists("building_tab_furniture_active_border", { quiet = true }))
            or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
        if not nav.isOnCityOrWorldHud(r, anchors) and not inBuildingDrawerHero
            and (((anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }))
                    and anchors.hero_starup_screen_header and r.exists("hero_starup_screen_header", { quiet = true }))
                or isHeroAttrTab(r)
                or (anchors.modal_hero_story_close_x and r.exists("modal_hero_story_close_x", { quiet = true }))
                or hasSkillActiveRed(r)) then
            st.enterMisses = 0
            st.recruitDone = true
            resetHeroDetailState()
            return sDetail
        end

        -- Wave 56.107 (Ops Wave 72 / mumu2 qq_daily_handoff -> hero settle race): If left Quick-Queue drawer is still
        -- open over bottom-left `英雄`, close it first without burning `enterMisses` (bounded `< 3` tries)!
        if nav.isQuickQueueOpen(r, anchors) and st.qqCloseTries < 3 then
            st.qqCloseTries = st.qqCloseTries + 1
            nav.closeQuickQueue(r, anchors, delay + 550)
            r.resetStagnation()
            r.trace("hero_enter_close_quick_queue", { attempt = st.qqCloseTries })
            return
        end

        if r.tapAnchor("hud_btn_hero", { quiet = true, afterMs = delay + 550 })
            or (anchors.signal_hud_hero_red and r.tapAnchor("signal_hud_hero_red", { quiet = true, afterMs = delay + 550 })) then
            st.enterMisses = 0
            st.qqCloseTries = 0
            st.listWait = 0
            return sList
        end

        st.enterMisses = st.enterMisses + 1
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local hasExplore = (anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true })) == true
            local skipThresh = hasExplore and 4 or 5
            if st.enterMisses < skipThresh then
                r.heartbeat("hero_enter_hud_settle")
                r.sleep(450)
                return
            end
            r.heartbeat("skip_hero")
            r.trace("feature_skipped", { feature = "hero", reason = "locked_or_absent" })
            if summary and type(summary.skippedFeatures) == "table" then
                summary.skippedFeatures[#summary.skippedFeatures + 1] = "hero"
            end
            return finishFlow(r, "hero_skipped_locked")
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end

        if st.enterMisses >= 6 then
            st.exitTicks = 0
            return sExit
        end
    end)

    rt.state(sList, function(r)
        -- 0. Pending hero shard unlock celebration/confirm (`可招募 12/10`) -> dismiss celebration cleanly (0 diamonds!)
        --    Wave 55.2/55.3/56.8: if Hero Detail opens (`hero_detail_tab_attr` OR `btn_hero_detail_recruit_blue`),
        --    fast-route straight to `sDetail` WITHOUT faking `hero_shard_unlock`! Also never fake `hero_shard_unlock`
        --    on a screen showing `btn_top_left_back_arrow` (real unlock reveal animations hide the top-left back arrow).
        if st.pendingShardUnlock then
            if (anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
                or (anchors.btn_hero_detail_recruit_blue and r.exists("btn_hero_detail_recruit_blue", { quiet = true })) then
                st.pendingShardUnlock = false
                st.shardUnlockRecorded = false
                st.shardUnlockTicks = 0
                st.heroBrowseCount = 0
                resetHeroDetailState()
                return sDetail
            end
            if M.isOnHeroList(r, anchors) or hasRecruitEntry(r) then
                st.pendingShardUnlock = false
                st.shardUnlockRecorded = false
                st.shardUnlockTicks = 0
            elseif anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }) then
                -- Still on a Hero subscreen (e.g. Hero Detail) with top-left back arrow visible — NEVER fake shard unlock!
                st.shardUnlockTicks = st.shardUnlockTicks + 1
                if st.shardUnlockTicks >= 2 then
                    st.pendingShardUnlock = false
                    st.shardUnlockRecorded = false
                    st.shardUnlockTicks = 0
                    st.heroBrowseCount = 0
                    resetHeroDetailState()
                    return sDetail
                end
                r.sleep(350)
                return
            else
                if (anchors.btn_confirm_blue and r.tapAnchor("btn_confirm_blue", { quiet = true, afterMs = delay + 900 }))
                    or (anchors.prompt_hero_continue_purple and r.tapAnchor("prompt_hero_continue_purple", { quiet = true, afterMs = delay + 600 }))
                    or (anchors.prompt_hero_continue_blue and r.tapAnchor("prompt_hero_continue_blue", { quiet = true, afterMs = delay + 600 }))
                    or (anchors.prompt_tap_to_exit and r.tapAnchor("prompt_tap_to_exit", { quiet = true, afterMs = delay + 600 })) then
                    if not st.shardUnlockRecorded then
                        st.shardUnlockRecorded = true
                        st.shardUnlocks = st.shardUnlocks + 1
                        if summary then
                            summary.heroFreeRecruited = (summary.heroFreeRecruited or 0) + 1
                        end
                        r.trace("hero_shard_unlock", { count = st.shardUnlocks })
                        r.trace("hero_free_recruit", { count = st.shardUnlocks, source = "shard_unlock" })
                    end
                    st.shardUnlockTicks = 0
                    r.resetStagnation()
                    return
                end
                st.shardUnlockTicks = st.shardUnlockTicks + 1
                r.heartbeat("hero_shard_unlock_anim")
                if st.shardUnlockTicks == 2 or st.shardUnlockTicks == 4 then
                    if not st.shardUnlockRecorded then
                        st.shardUnlockRecorded = true
                        st.shardUnlocks = st.shardUnlocks + 1
                        if summary then
                            summary.heroFreeRecruited = (summary.heroFreeRecruited or 0) + 1
                        end
                        r.trace("hero_shard_unlock", { count = st.shardUnlocks })
                        r.trace("hero_free_recruit", { count = st.shardUnlocks, source = "shard_unlock" })
                    end
                    r.tap(720, 3110, { attach = "bottom", label = "dismiss_hero_unlock_reveal", afterMs = delay + 500 })
                    return
                end
                if st.shardUnlockTicks >= 6 then
                    st.pendingShardUnlock = false
                    st.shardUnlockRecorded = false
                    st.shardUnlockTicks = 0
                else
                    return
                end
            end
        end

        -- 0b. Wave 55/55.3: Unlockable hero shard card (`可招募 12/10`, `hero_card_recruitable_green`) -> tap card & confirm unlock (ZERO diamonds!)
        if not recruitOnly and st.shardUnlocks < 3 and anchors.hero_card_recruitable_green then
            local rx, ry, rm = r.find("hero_card_recruitable_green", { quiet = true })
            if rx and not (tracker.isSameSpot("hero_card_recruitable_green", rx, ry) and tracker.streak >= 2) then
                tracker.tapMatch(r, anchors, "hero_card_recruitable_green", rx, ry, rm, delay + 1100)
                st.pendingShardUnlock = true
                st.shardUnlockRecorded = false
                st.shardUnlockTicks = 0
                st.listWait = 0
                r.resetStagnation()
                r.trace("hero_shard_card_tapped", { x = rx, y = ry })
                return
            end
        end

        -- Wave 56.30 (ISS-95a27e01) + Wave 56.57 (`rt.persist`): Respect persisted `hero_recruit` cooldown
        -- so slow 720p accounts do NOT waste 12 rounds re-entering empty `英雄招募`!
        local recruitEmptyUntil = tonumber(nav.persistGet(r, "hero_recruit_empty_until_ts"))
        local persistedRecruitCooling = type(recruitEmptyUntil) == "number" and os.time() < recruitEmptyUntil
        local recruitCooling = ((tracker.heroRecruitSkipUntil or 0) > (tracker.totalRounds or 0))
            or persistedRecruitCooling
            or (type(isRecruitCoolingFn) == "function" and isRecruitCoolingFn() == true)
        if not st.recruitDone and not recruitCooling then
            if M.isOnRecruitScreen(r, anchors)
                or r.exists("btn_recruit_free_green", { quiet = true }) then
                st.recruitEntryMisses = 0
                st.recruitObserved = true
                st.recruitEnterSettle = 0
                st.recruitAnimTicks = 0
                return sRecruit
            end
            -- Wave 55 / 55.1 (Gap #01) + Wave 56.133 Rework: Supports BOTH shifted-right & centered `英雄招募`/`Recruit Hero`
            -- and arms `recruitObserved=false` so slow-720p `sRecruit` absorbs render transition ticks before checking `isOnHeroList`!
            if tapRecruitEntry(r, delay + 950) then
                st.listWait = 0
                st.recruitEntryMisses = 0
                st.recruitObserved = false
                st.recruitEnterSettle = 0
                st.recruitAnimTicks = 0
                return sRecruit
            end
            -- Wave 55.1 / Wave 56.133 fallback: if `英雄招募`/`Recruit Hero` button misses >= 2 ticks on confirmed
            -- Hero List (`hero_list_header` or universal `hero_list_sort_dropdown`), fall straight through to upgrades!
            if (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
                or (anchors.hero_list_sort_dropdown and r.exists("hero_list_sort_dropdown", { quiet = true })) then
                st.recruitEntryMisses = st.recruitEntryMisses + 1
                if st.recruitEntryMisses >= 2 then
                    st.recruitDone = true
                    st.listWait = 0
                    r.trace("hero_recruit_entry_miss_fallback", { misses = st.recruitEntryMisses })
                end
            end
        end

        if st.recruitDone or recruitCooling then
            st.recruitDone = true
            if recruitOnly or st.levelUpDone then
                st.exitTicks = 0
                return sExit
            end

            if type(shouldYieldForSliceBudget) == "function" and shouldYieldForSliceBudget(r) then
                st.sliceBudgetYielded = true
                st.levelUpDone = true
                r.trace("hero_slice_budget_yield", {
                    phase = "list",
                    browsed = st.heroBrowseCount,
                    totalLevelUps = st.totalLevelUps,
                    totalSkillUps = st.totalSkillUps,
                    totalStarUps = st.totalStarUps,
                })
                st.exitTicks = 0
                return sExit
            end

            local px, py, m = r.find("hero_list_red_dot", { quiet = true })
            if px then
                tracker.tapMatch(r, anchors, "hero_list_red_dot", px, py, m, delay + 950)
                st.heroBrowseCount = 0
                resetHeroDetailState()
                return sDetail
            end

            -- Wave 56.52 (Fleet-wide [hero] zero-yield fix: ISS-65ea3ca7 / ISS-0f1f8d75 / ISS-1893659e):
            -- On Hero List, XP level-up & skill-upgrade heroes display a green `↑` arrow rather than a red dot!
            -- Tap Top Hero Card #1 once per visit (`topHeroInspected`) to level up & upgrade skills on the carry hero!
            if not st.topHeroInspected and (M.isOnHeroList(r, anchors) or hasRecruitEntry(r)) then
                st.topHeroInspected = true
                r.tap(210, 620, { attach = "top_left", label = "hero_list_top_card_inspect", afterMs = delay + 950 })
                st.heroBrowseCount = 0
                resetHeroDetailState()
                r.trace("hero_list_inspect_top_card", {})
                return sDetail
            end

            if M.isOnHeroList(r, anchors) or hasRecruitEntry(r) then
                st.levelUpDone = true
                r.trace("hero_levelup_none", { topHeroInspected = st.topHeroInspected == true })
                st.exitTicks = 0
                return sExit
            end
        end

        -- Wave 56.30 (ISS-95a27e01 / d846): Slow 720p (`mumu2`) takes ~5-7s to load Hero List; pace each wait tick
        -- with 450ms sleep so 8 wait ticks give genuine ~7s render headroom instead of burning out in 4s!
        st.listWait = st.listWait + 1
        r.heartbeat("hero_list_wait")
        if st.listWait >= 8 then
            st.exitTicks = 0
            return sExit
        end
        r.sleep(450)
    end)

    rt.state(sRecruit, function(r)
        if M.isOnRecruitScreen(r, anchors)
            or r.exists("btn_recruit_free_green", { quiet = true })
            or (anchors.banner_recruit_reward and r.exists("banner_recruit_reward", { quiet = true }))
            or (anchors.prompt_recruit_tap_exit and r.exists("prompt_recruit_tap_exit", { quiet = true })) then
            st.recruitObserved = true
            st.recruitEnterSettle = 0
        end
        -- 0. Owned-Key multi-recruit confirmation modal (`使用确认 -> 确定`), strictly double-gated on pendingKeyConfirm
        --    + zero-diamond guard + 2-attempt loop breaker (ISS-7d76ab50: never fall through to skip_recruit_reveal loop!).
        if st.pendingKeyConfirm then
            local hasConfirmUi = (anchors.btn_hero_key_confirm_yellow and r.exists("btn_hero_key_confirm_yellow", { quiet = true }))
                or (anchors.alliance_shop_confirm_header and r.exists("alliance_shop_confirm_header", { quiet = true }))
            if hasConfirmUi then
                if st.keyConfirmTries >= 2 then
                    if not r.tapAnchor("modal_close_x_mid", { quiet = true, afterMs = delay + 350 }) then
                        r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 })
                    end
                    st.pendingKeyConfirm = false
                    st.keyConfirmTries = 0
                    st.recruitDone = true
                    tracker.heroRecruitSkipUntil = (tracker.totalRounds or 0) + heroRecruitCooldownRounds
                    r.trace("hero_key_confirm_breaker", { attempts = 2, untilRound = tracker.heroRecruitSkipUntil })
                    if type(onRecruitEmpty) == "function" then
                        onRecruitEmpty(r)
                    end
                    st.exitTicks = 0
                    return sExit
                end
                if tryTapKeyConfirm(r, anchors, delay + 2000) then
                    st.keyConfirmTries = st.keyConfirmTries + 1
                    st.recruitAnimTicks = 0
                    r.resetStagnation()
                    r.trace("hero_key_recruit_confirmed", { count = st.keyRecruits, attempt = st.keyConfirmTries })
                    return
                end
                st.keyConfirmTries = st.keyConfirmTries + 1
                r.heartbeat("hero_key_confirm_wait")
                return
            end
        end

        -- Wave 56.108 (Ops Wave 73): Yield cleanly to `sExit` between recruit pulls once >= 1 pull already ran
        -- (strictly outside an open `使用确认` modal) so slow devices never truncate mid-reveal!
        if (st.freeRecruits + st.keyRecruits) > 0 and not st.pendingKeyConfirm
            and M.isOnRecruitScreen(r, anchors)
            and type(shouldYieldForSliceBudget) == "function" and shouldYieldForSliceBudget(r) then
            st.sliceBudgetYielded = true
            st.recruitDone = true
            st.levelUpDone = true
            r.trace("hero_slice_budget_yield", {
                phase = "recruit",
                freeRecruits = st.freeRecruits,
                keyRecruits = st.keyRecruits,
                browsed = st.heroBrowseCount,
                totalLevelUps = st.totalLevelUps,
                totalSkillUps = st.totalSkillUps,
                totalStarUps = st.totalStarUps,
            })
            st.exitTicks = 0
            return sExit
        end

        -- 1. Strictly green Free recruit button first (zero keys, zero diamonds!)
        if st.freeRecruits < maxFreeRecruits and r.exists("btn_recruit_free_green", { quiet = true }) then
            if r.tapAnchor("btn_recruit_free_green", { quiet = true, afterMs = delay + 1500 }) then
                st.freeRecruits = st.freeRecruits + 1
                st.pendingKeyConfirm = false
                st.keyConfirmTries = 0
                st.recruitAnimTicks = 0
                r.resetStagnation()
                if summary then
                    summary.heroFreeRecruited = st.freeRecruits
                end
                r.trace("hero_free_recruit", { count = st.freeRecruits })
                return
            end
        end

        -- 2. Strictly OWNED Silver/Gold Key recruits ONLY (sim=92 locked to Key icon + WHITE `x`; NEVER diamonds or red 0-key!)
        --    Wave 55 (Gap #04): includes Gold Key single-draw `btn_recruit_gold_key_x1` alongside multi & Silver Key `x1`/`x2`!
        --    Wave 56.74: honors `hero_hall_and_recruit.params.minKeysToRecruit` (default 1; e.g. 10 restricts to multi-10 draws).
        local hasDiamondOverlay = anchors.btn_diamond_instant_yellow
            and r.exists("btn_diamond_instant_yellow", { quiet = true })
        local _, heroPolicyCdSec, minKeysToRecruit = M.readHeroPolicy(r, opts)
        if not hasDiamondOverlay and st.keyRecruits < maxKeyRecruits and M.isOnRecruitScreen(r, anchors) then
            st.pendingKeyConfirm = false
            st.keyConfirmTries = 0
            for _, keyAnchor in ipairs({ "btn_recruit_silver_key_multi", "btn_recruit_gold_key_multi", "btn_recruit_silver_key_x2", "btn_recruit_silver_key_x1", "btn_recruit_gold_key_x1" }) do
                if anchors[keyAnchor] and r.exists(keyAnchor, { quiet = true }) then
                    if not isKeyAnchorAllowedByPolicy(keyAnchor, minKeysToRecruit) then
                        r.trace("hero_key_recruit_policy_skipped", {
                            anchor = keyAnchor,
                            minKeysToRecruit = minKeysToRecruit,
                            anchorKeys = KEY_ANCHOR_MIN_KEYS[keyAnchor] or 1,
                        })
                    else
                        local keyNode, keyEdge = resolveKeySpendTarget(keyAnchor)
                        local ok, tag = r.commitSpend(keyNode, keyAnchor, {
                            edgeId = keyEdge,
                            context = "hero_recruit",
                            quiet = true,
                            label = keyAnchor,
                            afterMs = delay + 1200,
                        })
                        if ok then
                            st.keyRecruits = st.keyRecruits + 1
                            st.pendingKeyConfirm = (tag ~= "dry_commit")
                            st.keyConfirmTries = 0
                            st.recruitAnimTicks = 0
                            r.resetStagnation()
                            if summary then
                                summary.heroFreeRecruited = (summary.heroFreeRecruited or 0) + 1
                            end
                            r.trace("hero_key_recruit", {
                                anchor = keyAnchor,
                                item = keyNode,
                                count = st.keyRecruits,
                                minKeysToRecruit = minKeysToRecruit,
                            })
                            return
                        end
                    end
                end
            end
        end

        -- On recruit screen and no green free button left (or quota hit) -> back to Hero List
        -- Anti-bounce: if 0 free/key recruits available (e.g. 0 keys or cooldown), cooldown hero_recruit using
        -- `hero_hall_and_recruit.cooldownSec` (600s under Wave 51 policy; 180s fallback) so `signal_hud_hero_red`
        -- (Hero Level-Up/Star-Up) does NOT bounce back into `英雄招募` on consecutive ticks!
        if M.isOnRecruitScreen(r, anchors) then
            if st.freeRecruits == 0 and st.keyRecruits == 0 then
                tracker.heroRecruitSkipUntil = (tracker.totalRounds or 0) + heroRecruitCooldownRounds
                nav.persistSet(r, "hero_recruit_empty_until_ts", os.time() + heroPolicyCdSec)
                r.trace("hero_recruit_cooldown_set", {
                    untilRound = tracker.heroRecruitSkipUntil,
                    cooldownSec = heroPolicyCdSec,
                })
                if type(onRecruitEmpty) == "function" then
                    onRecruitEmpty(r, heroPolicyCdSec)
                end
            end
            st.recruitDone = true
            st.pendingKeyConfirm = false
            st.recruitAnimTicks = 0
            if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 950 }) then
                st.listWait = 0
                return sList
            end
            st.exitTicks = 0
            return sExit
        end

        -- Wave 56.133 Rework (`mumu3_20261214_205453_7876` Blocker 1): When slow 720p is still transitioning from
        -- Heroes List -> Hero Recruitment (`not st.recruitObserved`), absorb up to 4 bounded settle ticks (`750ms` each)
        -- while `M.isOnHeroList` lingers — NEVER instantly set `st.recruitDone=true` and bounce before Recruit renders!
        if M.isOnHeroList(r, anchors) then
            if not st.recruitObserved and st.recruitEnterSettle < 4 then
                st.recruitEnterSettle = st.recruitEnterSettle + 1
                r.heartbeat("hero_recruit_enter_settle")
                r.sleep(750)
                return
            end
            st.recruitDone = true
            st.listWait = 0
            return sList
        end

        -- Wait out recruitment reveal animation; tap bottom continue zone if an unhandled rarity reveal persists
        st.recruitAnimTicks = st.recruitAnimTicks + 1
        r.heartbeat("hero_recruit_anim")
        if st.recruitAnimTicks == 4 or st.recruitAnimTicks == 7 then
            r.tap(720, 3110, {
                attach = "bottom",
                label = "skip_recruit_reveal",
                afterMs = delay + 450,
            })
            return
        end
        if st.recruitAnimTicks >= 10 then
            st.recruitDone = true
            st.exitTicks = 0
            return sExit
        end
    end)

    rt.state(sDetail, function(r)
        tracker.inHeroDetail = true
        if isHeroAttrTab(r)
            or hasSkillActiveRed(r)
            or (anchors.modal_hero_story_close_x and r.exists("modal_hero_story_close_x", { quiet = true }))
            or (anchors.hero_starup_screen_header and r.exists("hero_starup_screen_header", { quiet = true }))
            or (anchors.hero_levelup_red_dot and r.exists("hero_levelup_red_dot", { quiet = true })) then
            st.detailObserved = true
            st.detailEnterSettle = 0
        end
        -- 0. STRICT ZERO-DIAMOND GUARD: if `获取更多` / `Obtain more` pops on a maxed/shortage Hero EXP, skill, or shard,
        --    close immediately (fail-closed — NEVER fall through to Story `(680,45)` which overlaps top-right `💎 [+]`,
        --    or Star-Up `(615,872)` which overlaps `Obtain more` `Buy Pack -> Go`!).
        --    Wave 55.1 + Wave 56.136 (Ops Wave 101 / mumu3:ISS-e1048c34 P0): Detect via BOTH localized `modal_get_more_header`
        --    (`获取更多` / EN `Obtain more`) AND locale-agnostic pure-visual `modal_get_more_close_x` when dimmed off Hero Detail
        --    (no HUD, no Attr/Skill tab, no `<` back arrow, no Story `×`), with fail-closed `r.key("back")` fallback!
        local hasGetMoreHeader = anchors.modal_get_more_header
            and r.exists("modal_get_more_header", { quiet = true })
        local hasGetMoreCloseOnly = (not hasGetMoreHeader)
            and (not nav.isOnCityOrWorldHud(r, anchors))
            and (not isHeroAttrTab(r))
            and (not hasSkillActiveRed(r))
            and (not (anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true })))
            and (not (anchors.modal_hero_story_close_x and r.exists("modal_hero_story_close_x", { quiet = true })))
            and anchors.modal_get_more_close_x
            and r.exists("modal_get_more_close_x", { quiet = true })
        if hasGetMoreHeader or hasGetMoreCloseOnly then
            local closeVia = nil
            if anchors.modal_get_more_close_x
                and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delay + 550 }) then
                closeVia = hasGetMoreHeader and "close_x" or "universal_close_x"
            elseif hasGetMoreHeader then
                r.key("back", { afterMs = delay + 650 })
                closeVia = "key_back"
            end
            if closeVia then
                st.detailWait = 0
                st.inStarUpScreen = false
                st.starUpObserved = false
                st.starUpEnterSettleTicks = 0
                st.pendingStoryOpen = false
                st.storyOpenSettleTicks = 0
                r.resetStagnation()
                if not st.inSkillTab then
                    st.heroLevelShortage = true
                    st.heroLevelTaps = maxLevelUpsPerHero
                    st.postLevelUpSettleTicks = 2
                    r.trace("hero_detail_shortage_close", { reason = "hero_exp_shortage", heroTaps = st.heroLevelTaps, via = closeVia })
                else
                    st.skillManualShortage = true
                    st.skillSlotIdx = st.skillSlotIdx + 1
                    st.skillSlotTapped = false
                    st.skillSlotTaps = 0
                    r.trace("hero_detail_shortage_close", { reason = "skill_manual_shortage", slot = st.skillSlotIdx, via = closeVia })
                end
                return
            end
        end

        -- 0b. Wave 56.39 Iter 2 (ISS-16463c7d / ISS-e84b937d): Inside Hero Story popup (`ui_panel_hero_herostorypopuppanel`,
        --     effectiveZeroSpendRisk=false, 0 spend hazards): claim active chapter FREE diamond chest (`BtnBox`), switch to
        --     any inactive tab with a red dot (`hero_story_tab_red_dot`, up to 4 chapters), then close via top-right brown `×`!
        if anchors.modal_hero_story_close_x then
            local sx, sy, sm = r.find("modal_hero_story_close_x", { quiet = true })
            if sx then
                st.pendingStoryOpen = false
                st.storyOpenSettleTicks = 0
                st.detailWait = 0
                r.resetStagnation()
                if not st.storyBoxTapped then
                    st.storyBoxTapped = true
                    local scale = (sm and sm.scale) or 1
                    local boxX = math.floor(sx - 144 * scale + 0.5)
                    local boxY = math.floor(sy + 484 * scale + 0.5)
                    r.tap(boxX, boxY, { raw = true, label = "hero_story_box_claim", afterMs = delay + 650 })
                    st.storyClaimed = st.storyClaimed + 1
                    r.trace("hero_story_checked", { count = st.storyClaimed, tabSwitch = st.storyTabSwitches, boxX = boxX, boxY = boxY })
                    return
                end
                if st.storyTabSwitches < 4 and anchors.hero_story_tab_red_dot
                    and r.tapAnchor("hero_story_tab_red_dot", { quiet = true, afterMs = delay + 450 }) then
                    st.storyTabSwitches = st.storyTabSwitches + 1
                    st.storyBoxTapped = false
                    r.trace("hero_story_switch_tab", { tabSwitch = st.storyTabSwitches })
                    return
                end
                st.storyChecked = true
                st.storyBoxTapped = false
                st.storyTabSwitches = 0
                tracker.tapMatch(r, anchors, "modal_hero_story_close_x", sx, sy, sm, delay + 550)
                r.trace("hero_story_closed", { checks = st.storyChecks, claimed = st.storyClaimed })
                return
            end
        end

        -- 1. Inside Hero Star-Up screen (`升星预览` / `Ascend`): tap Ascend ONLY when green shard bar is 100% full (ZERO diamonds!)
        --    Wave 56.133: When `st.inStarUpScreen` was entered via `hero_starup_btn_red_dot`, also support locale-agnostic
        --    Star-Up screens (off `isHeroAttrTab` with `<` back arrow) without timing out 9 ticks on `hero_detail_wait`!
        --    Wave 56.136: Absorb up to 2 bounded `hero_star_up_enter_settle` ticks if `isHeroAttrTab` lingers on slow 720p
        --    before Star-Up renders (prevents stray `spend_item.hero_xp` taps while transitioning into Star-Up!).
        local onStarUpHeader = anchors.hero_starup_screen_header
            and r.exists("hero_starup_screen_header", { quiet = true })
        local onPendingStarUpSubscreen = st.inStarUpScreen
            and not nav.isOnCityOrWorldHud(r, anchors)
            and not isHeroAttrTab(r)
            and not M.isOnHeroList(r, anchors)
            and anchors.btn_top_left_back_arrow
            and r.exists("btn_top_left_back_arrow", { quiet = true })
        if onStarUpHeader or onPendingStarUpSubscreen then
            st.starUpChecked = true
            st.starUpObserved = true
            st.starUpEnterSettleTicks = 0
            st.detailWait = 0
            if st.heroStarUps < maxStarUpsPerHero and anchors.hero_starup_bar_full_green
                and r.tapAnchor("hero_starup_bar_full_green", { quiet = true, afterMs = delay + 550 }) then
                r.resetStagnation()
                st.starUpWaitTicks = 0
                st.heroStarUps = st.heroStarUps + 1
                st.totalStarUps = st.totalStarUps + 1
                if summary then
                    summary.heroStarUps = (summary.heroStarUps or 0) + 1
                end
                r.trace("hero_star_up", { heroTaps = st.heroStarUps, total = st.totalStarUps })
                return
            end
            if not onStarUpHeader and st.starUpWaitTicks < 1 then
                st.starUpWaitTicks = st.starUpWaitTicks + 1
                r.heartbeat("hero_star_up_settle")
                r.sleep(450)
                return
            end
            st.inStarUpScreen = false
            st.starUpObserved = false
            st.starUpEnterSettleTicks = 0
            st.starUpWaitTicks = 0
            if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 }) then
                r.trace("hero_star_up_exit", { heroTaps = st.heroStarUps })
                return
            end
        elseif st.inStarUpScreen and isHeroAttrTab(r) and not st.starUpObserved and st.starUpEnterSettleTicks < 2 then
            st.starUpEnterSettleTicks = st.starUpEnterSettleTicks + 1
            st.detailWait = 0
            r.heartbeat("hero_star_up_enter_settle")
            r.sleep(600)
            return
        elseif st.inStarUpScreen and (isHeroAttrTab(r) or M.isOnHeroList(r, anchors)) then
            st.inStarUpScreen = false
            st.starUpObserved = false
            st.starUpEnterSettleTicks = 0
            st.starUpWaitTicks = 0
        end

        -- 2. Inside Hero `技能` tab with active red dot (2-tab OR 3-tab `hero_detail_tab_skill_active_red_3tab`):
        --    upgrade skills using strictly FREE Skill Manuals ONLY! Stops immediately when `技能` tab red dot
        --    disappears (manuals exhausted or cap hit), arms persisted empty-skill backoff when 0 skills upgraded,
        --    and emits balanced `rt.enterSubflow`/`rt.exitSubflow("hero:skills", ...)` telemetry!
        if st.inSkillTab or hasSkillActiveRed(r) then
            openSkillSubflow(r, { source = st.inSkillTab and "in_skill_tab" or "resume_skill_tab" })
            st.inSkillTab = true
            st.skillChecked = true
            st.detailWait = 0
            local hasSkillRed = hasSkillActiveRed(r)
            if hasSkillRed and st.heroSkillUps < maxSkillUpsPerHero and st.skillSlotIdx <= #SKILL_SLOTS then
                if not st.skillSlotTapped then
                    local slot = SKILL_SLOTS[st.skillSlotIdx]
                    st.skillSlotTapped = true
                    st.skillSlotTaps = 0
                    r.resetStagnation()
                    r.tap(slot.x, slot.y, { attach = "center", label = slot.label, afterMs = delay + 350 })
                    return
                end
                if st.skillSlotTaps < 1 and anchors.btn_hero_skill_upgrade_blue
                    and r.tapAnchor("btn_hero_skill_upgrade_blue", { quiet = true, afterMs = 0 }) then
                    r.resetStagnation()
                    st.skillSlotTaps = st.skillSlotTaps + 1
                    st.heroSkillUps = st.heroSkillUps + 1
                    st.totalSkillUps = st.totalSkillUps + 1
                    clearEmptySkillTab(r)
                    if summary then
                        summary.heroSkillUps = (summary.heroSkillUps or 0) + 1
                    end
                    r.trace("hero_skill_up", { slot = st.skillSlotIdx, heroTaps = st.heroSkillUps, total = st.totalSkillUps })
                    r.sleep(delay + 420)
                    return
                end
                st.skillSlotIdx = st.skillSlotIdx + 1
                st.skillSlotTapped = false
                st.skillSlotTaps = 0
                return
            end
            -- Return from `技能` tab to `属性` tab so next-hero browsing works cleanly
            local exitReason = st.heroSkillUps > 0 and "skills_upgraded"
                or (st.skillManualShortage and "skills_insufficient_manuals" or "skills_capped_or_insufficient_manuals")
            if st.heroSkillUps == 0 then
                recordEmptySkillTab(r, exitReason)
            end
            closeSkillSubflow(r, exitReason)
            st.inSkillTab = false
            r.resetStagnation()
            -- Wave 56.119 (Ops Wave 84): `x=260` (`bottom_left`) hits dead-center of 3-tab `属性` (`TabItem1=[267,3106]`)
            -- while staying cleanly inside 2-tab `属性` (`[40..708]`).
            r.tap(260, 3110, { attach = "bottom_left", label = "hero_return_attr_tab", afterMs = delay + 450 })
            return
        end

        -- 2b. Wave 56.6 (ISS-ed76130b / ISS-0229e229): Shard-unlockable Hero Detail (`15/10` green bar + blue `招募` CTA)!
        --     Dismiss any unlock reveal animation first, or tap `btn_hero_detail_recruit_blue` (strictly ZERO diamonds!).
        if st.pendingDetailShardReveal then
            if (anchors.btn_confirm_blue and r.tapAnchor("btn_confirm_blue", { quiet = true, afterMs = delay + 900 }))
                or (anchors.prompt_hero_continue_purple and r.tapAnchor("prompt_hero_continue_purple", { quiet = true, afterMs = delay + 600 }))
                or (anchors.prompt_hero_continue_blue and r.tapAnchor("prompt_hero_continue_blue", { quiet = true, afterMs = delay + 600 }))
                or (anchors.prompt_tap_to_exit and r.tapAnchor("prompt_tap_to_exit", { quiet = true, afterMs = delay + 600 })) then
                st.detailShardRevealTicks = 0
                r.resetStagnation()
                return
            end
            if isHeroAttrTab(r)
                and not (anchors.btn_hero_detail_recruit_blue and r.exists("btn_hero_detail_recruit_blue", { quiet = true })) then
                st.pendingDetailShardReveal = false
                st.detailShardRevealTicks = 0
                resetHeroDetailState()
            elseif M.isOnHeroList(r, anchors) then
                st.pendingDetailShardReveal = false
                st.detailShardRevealTicks = 0
                st.listWait = 0
                return sList
            else
                st.detailShardRevealTicks = st.detailShardRevealTicks + 1
                r.heartbeat("hero_detail_shard_unlock_anim")
                if st.detailShardRevealTicks == 2 or st.detailShardRevealTicks == 4 then
                    r.tap(720, 3110, { attach = "bottom", label = "dismiss_hero_detail_unlock_reveal", afterMs = delay + 500 })
                    return
                end
                if st.detailShardRevealTicks >= 6 then
                    st.pendingDetailShardReveal = false
                    st.detailShardRevealTicks = 0
                else
                    return
                end
            end
        end

        -- Wave 56.108 (Ops Wave 73 / mumu2_20261210_040713_eedb): Mid-flow slice-budget yield on clean Hero Detail
        -- (strictly outside open `获取更多` / Story / Star-Up / Skill / Shard-Reveal submodals) so right after
        -- `hero_star_up_exit` or `hero_story_closed` — or before starting another subflow — we exit cleanly via `sExit`!
        if not nav.isOnCityOrWorldHud(r, anchors) and isHeroAttrTab(r)
            and type(shouldYieldForSliceBudget) == "function" and shouldYieldForSliceBudget(r) then
            local hasPostSubflowOrAction = st.starUpChecked or st.storyChecked or st.skillChecked
                or st.totalLevelUps > 0 or st.totalStarUps > 0 or st.totalSkillUps > 0
                or st.storyClaimed > 0 or st.shardUnlocks > 0
            local hasNextSubflowRed = (anchors.hero_levelup_red_dot and r.exists("hero_levelup_red_dot", { quiet = true }))
                or (anchors.hero_starup_btn_red_dot and r.exists("hero_starup_btn_red_dot", { quiet = true }))
                or (anchors.hero_starup_btn_red_dot_720p and r.exists("hero_starup_btn_red_dot_720p", { quiet = true }))
                or (anchors.hero_detail_tab_skill_red and r.exists("hero_detail_tab_skill_red", { quiet = true }))
                or (anchors.btn_hero_story_red and r.exists("btn_hero_story_red", { quiet = true }))
                or (anchors.btn_hero_detail_recruit_blue and r.exists("btn_hero_detail_recruit_blue", { quiet = true }))
            if hasPostSubflowOrAction or hasNextSubflowRed then
                st.sliceBudgetYielded = true
                closeSkillSubflow(r, "hero_slice_budget_yield")
                r.trace("hero_slice_budget_yield", {
                    phase = "detail",
                    browsed = st.heroBrowseCount,
                    totalLevelUps = st.totalLevelUps,
                    totalSkillUps = st.totalSkillUps,
                    totalStarUps = st.totalStarUps,
                    storyClaimed = st.storyClaimed,
                })
                st.levelUpDone = true
                st.exitTicks = 0
                return sExit
            end
        end

        if not nav.isOnCityOrWorldHud(r, anchors)
            and not (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
            and st.shardUnlocks < 3
            and (isHeroAttrTab(r)
                or (anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true })))
            and anchors.btn_hero_detail_recruit_blue then
            local rx, ry, rm = r.find("btn_hero_detail_recruit_blue", { quiet = true })
            if rx and not (tracker.isSameSpot("btn_hero_detail_recruit_blue", rx, ry) and tracker.streak >= 2) then
                tracker.tapMatch(r, anchors, "btn_hero_detail_recruit_blue", rx, ry, rm, delay + 1200)
                st.shardUnlocks = st.shardUnlocks + 1
                st.pendingDetailShardReveal = true
                st.detailShardRevealTicks = 0
                st.detailWait = 0
                tracker.heroShardUnlocked = true
                r.resetStagnation()
                if summary then
                    summary.heroFreeRecruited = (summary.heroFreeRecruited or 0) + 1
                end
                r.trace("hero_shard_unlock", { count = st.shardUnlocks, source = "detail_recruit_btn", x = rx, y = ry })
                r.trace("hero_free_recruit", { count = st.shardUnlocks, source = "detail_recruit_btn" })
                return
            end
        end

        -- 3. Level up ONLY when red-dot proves XP is sufficient, below Furnace cap, no spend modal is active, AND no liquid EXP shortage hit!
        --    Wave 55 / 55.1 (Gap #10 + EXP shortage breaker): stops immediately once `st.heroLevelShortage` is tripped.
        --    Wave 56.136 (Ops Wave 101 / mumu3:ISS-e1048c34 P0): Pace `spend_item.hero_xp` (`delay + 450`) and reset
        --    `st.postLevelUpSettleTicks = 0` so slow 720p emulators refresh the red dot cleanly and NEVER overrun into
        --    `Obtain more` -> `Top-up Center`!
        local hasHeroSpendHazard = (anchors.modal_cash_shop_header and r.exists("modal_cash_shop_header", { quiet = true }))
            or (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
            or (anchors.modal_first_topup_banner and r.exists("modal_first_topup_banner", { quiet = true }))
            or (anchors.modal_first_topup_close_x and r.exists("modal_first_topup_close_x", { quiet = true }))
        local hasLevelUpRedDot = (not hasHeroSpendHazard) and anchors.hero_levelup_red_dot
            and r.exists("hero_levelup_red_dot", { quiet = true })
        if hasLevelUpRedDot and not st.heroLevelShortage and st.heroLevelTaps < maxLevelUpsPerHero then
            local lvlAnchor = (anchors.btn_hero_levelup_blue and r.exists("btn_hero_levelup_blue", { quiet = true }))
                and "btn_hero_levelup_blue" or "hero_levelup_red_dot"
            local ok, tag = r.commitSpend("item.hero_xp", lvlAnchor, {
                edgeId = "edge:hero_xp->hero_growth",
                context = "hero_level_up",
                quiet = true,
                afterMs = delay + 450,
            })
            if ok then
                r.resetStagnation()
                st.heroLevelTaps = st.heroLevelTaps + 1
                st.postLevelUpSettleTicks = 0
                st.totalLevelUps = st.totalLevelUps + 1
                st.detailWait = 0
                if summary then
                    summary.heroLevelUps = st.totalLevelUps
                end
                r.trace("hero_level_up", { heroTaps = st.heroLevelTaps, total = st.totalLevelUps, item = "item.hero_xp" })
                return
            elseif tag and tag ~= "anchor_not_found" then
                st.heroLevelShortage = true
                st.heroLevelTaps = maxLevelUpsPerHero
                r.trace("hero_level_up_policy_denied", { item = "item.hero_xp", reason = tag })
            end
        end

        -- 4. On Hero Detail `属性` tab: check FREE Star-Up (`升星`), then FREE Skill-Up (`技能`), then browse next hero!
        --    Wave 55 / 55.1 (Gap #10 NO BLIND STAR-UP JUMPS): ONLY enter Star-Up when the dedicated Star-Up button red dot
        --    (`hero_starup_btn_red_dot` / `hero_starup_btn_red_dot_720p`) is actually present!
        if not hasHeroSpendHazard and not nav.isOnCityOrWorldHud(r, anchors) and isHeroAttrTab(r) then
            -- Wave 56.136 (Ops Wave 101 / mumu3:ISS-e1048c34 CRITICAL P0): Post-level-up settle barrier!
            -- After >=1 `spend_item.hero_xp` tap finishes (EXP exhausted or `maxLevelUpsPerHero` cap reached), absorb
            -- 2 bounded zero-tap settle ticks (`750ms` each) BEFORE tapping Story `(680,45)` (overlaps top-right `💎 [+]`),
            -- Star-Up `(615,872)` (overlaps `Obtain more` `Buy Pack -> Go`), Skills, or Next Hero so any delayed `Obtain more`
            -- shortage modal from the final Upgrade tap surfaces and is closed safely by Section 0 with ZERO cash-shop nav!
            if st.heroLevelTaps > 0 and not st.heroLevelShortage and st.postLevelUpSettleTicks < 2 then
                st.postLevelUpSettleTicks = st.postLevelUpSettleTicks + 1
                st.detailWait = 0
                r.heartbeat("hero_levelup_post_settle")
                r.sleep(750)
                return
            end

            -- Wave 56.136: Bounded enter-settle after tapping `btn_hero_story_red` so slow 720p lets Hero Story open
            -- cleanly before tapping `hero_starup_btn_red_dot` / `hero_detail_next_arrow` over the opening popup!
            if st.pendingStoryOpen then
                if st.storyOpenSettleTicks < 2 then
                    st.storyOpenSettleTicks = st.storyOpenSettleTicks + 1
                    st.detailWait = 0
                    r.heartbeat("hero_story_enter_settle")
                    r.sleep(600)
                    return
                end
                st.pendingStoryOpen = false
                st.storyOpenSettleTicks = 0
            end

            -- Wave 56.30 (mumu2_w10_hero_detail_actual.png) + Wave 56.119 (Ops Wave 84 / SUB100_OPT::hero):
            -- Absorb AT MOST 1 fade-settle tick ONLY on initial open (`st.heroBrowseCount == 0`) when neither
            -- `升级` nor any Hero Detail chrome (`>`/`<`/skill/equip/story) has rendered yet. Never stall 2 rounds/hero
            -- on already-rendered Drill-Camp resonated or browsed heroes (`st.heroBrowseCount > 0`)!
            local hasLevelUpBtn = anchors.btn_hero_levelup_blue
                and r.exists("btn_hero_levelup_blue", { quiet = true })
            if st.heroBrowseCount == 0 and not hasLevelUpRedDot and not hasLevelUpBtn
                and st.detailFadeSettleTicks < 1 then
                local hasDetailChrome = (anchors.hero_detail_next_arrow and r.exists("hero_detail_next_arrow", { quiet = true }))
                    or (anchors.hero_detail_next_arrow_720p and r.exists("hero_detail_next_arrow_720p", { quiet = true }))
                    or (anchors.hero_detail_prev_arrow and r.exists("hero_detail_prev_arrow", { quiet = true }))
                    or (anchors.hero_detail_tab_skill_red and r.exists("hero_detail_tab_skill_red", { quiet = true }))
                    or (anchors.hero_detail_tab_equip_red_3tab and r.exists("hero_detail_tab_equip_red_3tab", { quiet = true }))
                    or (anchors.btn_hero_story_red and r.exists("btn_hero_story_red", { quiet = true }))
                if not hasDetailChrome then
                    st.detailFadeSettleTicks = st.detailFadeSettleTicks + 1
                    st.detailWait = 0
                    r.heartbeat("hero_detail_fade_settle")
                    r.sleep(600)
                    return
                end
            end

            if not st.starUpChecked and (not hasLevelUpRedDot or st.heroLevelShortage)
                and ((anchors.hero_starup_btn_red_dot and r.tapAnchor("hero_starup_btn_red_dot", { quiet = true, afterMs = delay + 850 }))
                    or (anchors.hero_starup_btn_red_dot_720p and r.tapAnchor("hero_starup_btn_red_dot_720p", { quiet = true, afterMs = delay + 850 }))) then
                st.starUpChecked = true
                st.inStarUpScreen = true
                st.starUpObserved = false
                st.starUpEnterSettleTicks = 0
                st.starUpWaitTicks = 0
                st.detailWait = 0
                r.resetStagnation()
                r.trace("hero_open_star_up", { source = "starup_btn_red_dot" })
                return
            end

            if not st.skillChecked and anchors.hero_detail_tab_skill_red then
                local skillCooling, skillRemSec = isSkillTabEmptyCooling(r)
                if skillCooling then
                    st.skillChecked = true
                    r.trace("hero_skills_cooldown_skip", {
                        remainingSec = skillRemSec,
                        browse = st.heroBrowseCount,
                    })
                elseif r.tapAnchor("hero_detail_tab_skill_red", { quiet = true, afterMs = delay + 550 }) then
                    st.skillChecked = true
                    st.inSkillTab = true
                    st.skillManualShortage = false
                    st.skillSlotIdx = 1
                    st.skillSlotTapped = false
                    st.skillSlotTaps = 0
                    st.heroSkillUps = 0
                    st.detailWait = 0
                    r.resetStagnation()
                    openSkillSubflow(r, { source = "tab_skill_red", browse = st.heroBrowseCount })
                    r.trace("hero_open_skills", {})
                    return
                end
            end

            -- Wave 56.39 Iter 2 (ISS-16463c7d / ISS-e84b937d): Safe zero-spend Hero Story subpath (`BtnStory` -> `ui_panel_hero_herostorypopuppanel`).
            -- STRICTLY red-dot gated via `btn_hero_story_red` (capped at 4 heroes/visit) so we NEVER open already-read
            -- Story modals and immediately claim all FREE 100💎 Story chests & clear persistent Story red dots!
            if not st.storyChecked and st.storyChecks < 4
                and anchors.btn_hero_story_red
                and r.tapAnchor("btn_hero_story_red", { quiet = true, afterMs = delay + 850 }) then
                st.storyChecked = true
                st.pendingStoryOpen = true
                st.storyOpenSettleTicks = 0
                st.storyBoxTapped = false
                st.storyTabSwitches = 0
                st.storyChecks = st.storyChecks + 1
                st.detailWait = 0
                r.resetStagnation()
                r.trace("hero_open_story", { checks = st.storyChecks, browse = st.heroBrowseCount, source = "btn_hero_story_red" })
                return
            end

            -- Wave 56.81 (Ops Wave 46 / phone 4547): Recognize 3-tab `装备` red dot cleanly (handled by `mod_hero_equip`,
            -- NOT `技能`) so telemetry records why `hero_list_red_dot` was lit while browsing to upgradeable heroes!
            if not st.equipRedChecked and anchors.hero_detail_tab_equip_red_3tab
                and r.exists("hero_detail_tab_equip_red_3tab", { quiet = true })
                and (not anchors.hero_detail_tab_equip_unlocked
                    or r.exists("hero_detail_tab_equip_unlocked", { quiet = true })) then
                st.equipRedChecked = true
                st.equipRedSeen = true
                r.trace("hero_detail_equip_red_seen", { browse = st.heroBrowseCount })
            end

            -- Wave 56.81 (Ops Wave 46 / phone 4547): KM-occluded right-arrow (`>`) fallback to unoccluded left arrow
            -- (`hero_detail_prev_arrow`, `<`), locking consistent `st.browseDir` per visit so we never ping-pong `>`/`<`!
            if st.heroBrowseCount < maxHeroBrowse then
                if type(shouldYieldForSliceBudget) == "function" and shouldYieldForSliceBudget(r) then
                    st.sliceBudgetYielded = true
                    closeSkillSubflow(r, "hero_slice_budget_yield")
                    r.trace("hero_slice_budget_yield", {
                        phase = "detail_browse",
                        browsed = st.heroBrowseCount,
                        totalLevelUps = st.totalLevelUps,
                        totalSkillUps = st.totalSkillUps,
                        totalStarUps = st.totalStarUps,
                    })
                    st.levelUpDone = true
                    st.exitTicks = 0
                    return sExit
                end
                local browsedAnchor = nil
                local dir = st.browseDir
                if dir ~= "prev" then
                    if r.tapAnchor("hero_detail_next_arrow", { quiet = true, afterMs = delay + 450 }) then
                        browsedAnchor = "hero_detail_next_arrow"
                        st.browseDir = "next"
                    elseif anchors.hero_detail_next_arrow_720p
                        and r.tapAnchor("hero_detail_next_arrow_720p", { quiet = true, afterMs = delay + 450 }) then
                        browsedAnchor = "hero_detail_next_arrow_720p"
                        st.browseDir = "next"
                    end
                end
                if not browsedAnchor and dir ~= "next"
                    and anchors.hero_detail_prev_arrow
                    and r.tapAnchor("hero_detail_prev_arrow", { quiet = true, afterMs = delay + 450 }) then
                    browsedAnchor = "hero_detail_prev_arrow"
                    st.browseDir = "prev"
                end
                if browsedAnchor then
                    r.resetStagnation()
                    st.heroBrowseCount = st.heroBrowseCount + 1
                    resetHeroDetailState()
                    r.trace("hero_browse_next", {
                        index = st.heroBrowseCount,
                        dir = st.browseDir,
                        anchor = browsedAnchor,
                    })
                    return
                end
            end

            st.levelUpDone = true
            r.trace("hero_detail_done", {
                totalLevelUps = st.totalLevelUps,
                totalStarUps = st.totalStarUps,
                totalSkillUps = st.totalSkillUps,
                storyChecks = st.storyChecks,
                storyClaimed = st.storyClaimed,
                browsed = st.heroBrowseCount,
                browseDir = st.browseDir or "none",
                equipRedSeen = st.equipRedSeen == true,
            })
            st.exitTicks = 0
            return sExit
        end

        -- Wave 56.133 Rework (`mumu3_20261214_205453_7876` Blocker 2): When slow 720p is still transitioning from
        -- Heroes List -> 3D Hero Detail (`not st.detailObserved`), absorb up to 4 bounded settle ticks (`750ms` each)
        -- while `M.isOnHeroList` lingers — NEVER immediately abort to `sExit` before Hero Detail finishes rendering!
        if M.isOnHeroList(r, anchors) then
            if not st.detailObserved and st.detailEnterSettle < 4 then
                st.detailEnterSettle = st.detailEnterSettle + 1
                r.heartbeat("hero_detail_enter_settle")
                r.sleep(750)
                return
            end
            closeSkillSubflow(r, "returned_to_hero_list")
            st.levelUpDone = true
            st.exitTicks = 0
            return sExit
        end

        -- Wave 56.30 (ISS-95a27e01): Slow 720p (`mumu2`) takes 5-7s to render 3D Hero Detail (`c12d` r37->r43!);
        -- pace each wait tick with 450ms sleep and allow 9 ticks so Hero Detail always finishes loading!
        st.detailWait = st.detailWait + 1
        if st.detailWait >= 2
            and (st.starUpChecked or st.storyChecked or st.skillChecked
                or st.totalStarUps > 0 or st.totalLevelUps > 0 or st.totalSkillUps > 0)
            and type(shouldYieldForSliceBudget) == "function" and shouldYieldForSliceBudget(r) then
            st.sliceBudgetYielded = true
            closeSkillSubflow(r, "hero_slice_budget_yield")
            r.trace("hero_slice_budget_yield", {
                phase = "detail_wait",
                browsed = st.heroBrowseCount,
                totalLevelUps = st.totalLevelUps,
                totalSkillUps = st.totalSkillUps,
                totalStarUps = st.totalStarUps,
                storyClaimed = st.storyClaimed,
            })
            st.levelUpDone = true
            st.exitTicks = 0
            return sExit
        end
        r.heartbeat("hero_detail_wait")
        if st.detailWait >= 9 then
            closeSkillSubflow(r, "hero_detail_wait_timeout")
            st.levelUpDone = true
            st.exitTicks = 0
            return sExit
        end
        r.sleep(450)
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            return finishFlow(r, "hero_complete")
        end

        st.exitLoops = st.exitLoops + 1
        if st.exitLoops >= 14 then
            return finishFlow(r, "hero_exit_cap")
        end
        if st.exitLoops == 12 then
            r.key("back", { afterMs = delay + 650 })
            return
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end

        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 8 then
            return finishFlow(r, "hero_complete")
        end
    end)

    return sEnter
end

-- Wave 56.74 (Ops Wave 39 / ISS-c58e484d + Wave 51 Policy): PR #48 3-Phase Homing Solo Test Driver
-- (`soloModule == "hero"` | `"mod_hero"` | `"hero_hall_and_recruit"` ONLY; ZERO effect on normal 24/7 autoloop).
-- Verifies 3-tab `hero:skills` upgrade via `hero_detail_tab_skill_active_red_3tab`, empty-skill persisted backoff
-- (`hero_skills_empty_until_ts`) + clean skip on re-entry, balanced `rt.enterSubflow`/`rt.exitSubflow("hero:skills")`
-- parity, and `hero_hall_and_recruit` policy (`cooldownSec=600`, `minKeysToRecruit`).
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = tracker.actionDelayMs
    local maxHomingSteps = tonumber(opts.maxHomingSteps) or 10
    local sHoming = "homing_to_city"
    local sDone = "hero_solo_done"
    local params = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS or {}

    if type(params.seedPersist) == "table" then
        for sk, sv in pairs(params.seedPersist) do
            if type(sk) == "string" and sk ~= "" then
                if type(sv) == "table" and tonumber(sv.offsetFromNowSec) then
                    nav.persistSet(rt, sk, os.time() + tonumber(sv.offsetFromNowSec))
                else
                    nav.persistSet(rt, sk, sv)
                end
            end
        end
    end

    local solo = {
        homingSteps = 0,
        exitSteps = 0,
        finishStats = nil,
        subflowEnters = 0,
        subflowExits = 0,
        lastExitOutcome = "none",
    }

    local origEnter = rt.enterSubflow
    local origExit = rt.exitSubflow
    if type(origEnter) == "function" then
        rt.enterSubflow = function(name, meta)
            if name == "hero:skills" then
                solo.subflowEnters = solo.subflowEnters + 1
            end
            return origEnter(name, meta)
        end
    end
    if type(origExit) == "function" then
        rt.exitSubflow = function(name, exitOpts)
            if name == "hero:skills" then
                solo.subflowExits = solo.subflowExits + 1
                solo.lastExitOutcome = type(exitOpts) == "table" and tostring(exitOpts.outcome or "empty") or tostring(exitOpts or "empty")
            end
            return origExit(name, exitOpts)
        end
    end

    local sHeroEnter = M.registerFlow(rt, tracker, anchors, {
        prefix = "hero_solo",
        nextState = sDone,
        maxHeroBrowse = tonumber(params.maxHeroBrowse) or 0,
        maxFreeRecruits = tonumber(params.maxFreeRecruits) or 3,
        maxKeyRecruits = tonumber(params.maxKeyRecruits) or 3,
        isRecruitCooling = params.skipRecruit == true and function() return true end or nil,
        onFinish = function(_r, stats)
            solo.finishStats = stats
        end,
    })

    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("hero_pre_homing_city", {})
            end
            solo.homingSteps = 0
            return sHeroEnter
        end
        solo.homingSteps = solo.homingSteps + 1
        if solo.homingSteps > maxHomingSteps then
            r.fail("HOMING_FAILED")
            return
        end
        if not nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            r.key("back", { afterMs = delay + 550 })
            r.resetStagnation()
        end
    end)

    rt.state(sDone, function(r)
        if nav.isInCity(r, anchors) then
            local _, policyCdSec, minKeys = M.readHeroPolicy(r, opts)
            local skillBackoffUntil = tonumber(nav.persistGet(r, "hero_skills_empty_until_ts")) or 0
            local skillBackoffArmed = skillBackoffUntil > os.time()
            local recruitUntil = tonumber(nav.persistGet(r, "hero_recruit_empty_until_ts")) or 0
            local recruitRemSec = recruitUntil > os.time() and math.floor(recruitUntil - os.time()) or 0
            local balanced = (solo.subflowEnters == solo.subflowExits)
            local stats = solo.finishStats or {}
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("hero_post_homing_city", {
                    skillUps = stats.totalSkillUps or 0,
                    balanced = balanced,
                })
            end
            r.trace("hero_solo_done", {
                skillUps = stats.totalSkillUps or 0,
                levelUps = stats.totalLevelUps or 0,
                keyRecruits = stats.keyRecruits or 0,
                browsed = stats.browsed or 0,
                browseDir = stats.browseDir or "none",
                equipRedSeen = stats.equipRedSeen == true,
                subflowEnters = solo.subflowEnters,
                subflowExits = solo.subflowExits,
                subflowBalanced = balanced,
                lastExitOutcome = solo.lastExitOutcome,
                skillBackoffArmed = skillBackoffArmed,
                policyCooldownSec = policyCdSec,
                minKeysToRecruit = minKeys,
                recruitCooldownRemSec = recruitRemSec,
            })
            r.succeed("hero_solo_complete:skillUps=" .. tostring(stats.totalSkillUps or 0)
                .. ":sf=" .. tostring(solo.subflowEnters) .. "/" .. tostring(solo.subflowExits)
                .. ":out=" .. tostring(solo.lastExitOutcome)
                .. ":backoff=" .. tostring(skillBackoffArmed)
                .. ":cd=" .. tostring(policyCdSec)
                .. ":minKeys=" .. tostring(minKeys)
                .. ":keyRecruits=" .. tostring(stats.keyRecruits or 0)
                .. ":browsed=" .. tostring(stats.browsed or 0)
                .. ":dir=" .. tostring(stats.browseDir or "none"))
            return
        end
        solo.exitSteps = solo.exitSteps + 1
        if solo.exitSteps > 8 then
            r.fail("POST_HOMING_FAILED")
            return
        end
        if not nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            r.key("back", { afterMs = delay + 550 })
            r.resetStagnation()
        end
    end)

    return sHoming
end

return M
