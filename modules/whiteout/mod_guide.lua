-- whiteout/mod_guide.lua
-- Reusable Main Story / Chapter Tasks / Building & Furniture Upgrade / Construction Wait module.
-- Composed by whiteout-auto-guide v2.0.0.

local nav = require("whiteout.common_nav")
local modHero = require("whiteout.mod_hero")
local modExplore = require("whiteout.mod_exploration")
local modCityOps = require("whiteout.mod_city_ops")
local modGather = require("whiteout.mod_gather")

local M = {}

local function isPolicyCooldownActive(r, moduleKey)
    if not r or type(r.persist) ~= "table" or type(r.persist.get) ~= "function" then
        return false
    end
    local cdUntil = tonumber(r.persist.get("cond_cd:" .. tostring(moduleKey or "")))
    return type(cdUntil) == "number" and os.time() < cdUntil
end

function M.register(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = tracker.actionDelayMs
    local exploreState = opts.exploreState or "exploration_battle"
    local returnState = opts.returnState
    local summary = opts.summary
    local onConstructionBusy = opts.onConstructionBusy
    local onYield = opts.onYield
    local budgetRounds = tonumber(opts.budgetRounds) or 12
    local guideRounds = 0
    local centerTapTries = 0
    local questPanSettleTicks = 0
    local questHudStallTaps = 0
    local headerUpgradeTries = 0
    local headerUpgradeSettleTicks = 0
    local chapterMissTicks = 0
    local consecutiveRecoveryBounces = 0
    local drawerHandTapped = false
    local waitExiting = false
    local waitExitTicks = 0
    local speedupTried = false

    local function maybeYield(r, reason)
        if not returnState then
            return nil
        end
        guideRounds = 0
        centerTapTries = 0
        questPanSettleTicks = 0
        questHudStallTaps = 0
        headerUpgradeTries = 0
        headerUpgradeSettleTicks = 0
        chapterMissTicks = 0
        consecutiveRecoveryBounces = 0
        drawerHandTapped = false
        waitExiting = false
        waitExitTicks = 0
        speedupTried = false
        tracker.inSpeedupModal = false
        tracker.guideKeyRecruits = 0
        tracker.guidePendingKeyConfirm = false
        tracker.worldSearchTapCount = 0
        tracker.worldSearchStuck = false
        tracker.worldOverlayDismissTries = 0
        tracker.worldBeastPrereqGotoTaps = 0
        tracker._guideAwaitingTransition = false
        tracker._guideCloudSettleTicks = 0
        tracker._guideAwaitingQuestPan = false
        tracker._guideMarchRatioChecked = false
        tracker._worldSearchPanSettleTicks = 0
        tracker._lastCityOpsSettle = false
        tracker._furnaceSheetSettleRound = nil
        tracker.getMoreExhausted = false
        tracker._pendingUpgradeConfirm = false
        tracker.worldMarchDispatched = false
        tracker.pendingWorldBeastHunt = false
        tracker.marchDeployConfirmDismisses = 0
        tracker.lastMarchConfirmAnchor = nil
        tracker._lastCityOpsMarchWasBeast = false
        tracker.resetStreak()
        tracker.noActionRounds = 0
        if type(onYield) == "function" then
            onYield(r, reason)
        end
        tracker._guideConstructionBusyMarkedInVisit = false
        tracker._guideBuildProgressInVisit = false
        tracker._guideChapterClaimedInVisit = false
        tracker._furnSpotX = nil
        tracker._furnSpotY = nil
        tracker._furnSpotStreak = 0
        tracker._furnLastSig = nil
        tracker._furnTotalTaps = 0
        r.trace("guide_yield", { reason = reason, target = returnState })
        return returnState
    end

    local function markGuideConstructionBusyOnce(r)
        if tracker._guideConstructionBusyMarkedInVisit then
            return
        end
        if type(onConstructionBusy) == "function" then
            tracker._guideConstructionBusyMarkedInVisit = true
            onConstructionBusy(r)
        end
    end

    -- Wave 56.128 (Ops Wave 93 / mumu3:ISS-c3aea351): Lightweight bottom-anchored 10-point RGB signature across the
    -- static opaque Furniture drawer (`header % bar` + `left furniture portrait` + `stats row`), scaled proportionally
    -- across `720x1280`, `1440x2560`, and `1440x3200`. Lets `tryFurnitureAction` distinguish real multi-level furniture
    -- progression (Cookhouse Lv.2 requiring 8+ consecutive upgrades + `Next` switches) from truly unresponsive CTAs!
    local function sampleFurnitureCardSignature()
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
        local k = devW / 720
        local pts = {
            -- Header `%` progress bar (bottom-right anchored, `dyFromBottom = 746`)
            { math.floor(devW - 165 * k + 0.5), math.floor(devH - 746 * k + 0.5) },
            { math.floor(devW - 115 * k + 0.5), math.floor(devH - 746 * k + 0.5) },
            { math.floor(devW - 75 * k + 0.5), math.floor(devH - 746 * k + 0.5) },
            { math.floor(devW - 42 * k + 0.5), math.floor(devH - 746 * k + 0.5) },
            -- Left furniture portrait card (changes on `Next` item switches)
            { math.floor(65 * k + 0.5), math.floor(devH - 630 * k + 0.5) },
            { math.floor(100 * k + 0.5), math.floor(devH - 610 * k + 0.5) },
            { math.floor(130 * k + 0.5), math.floor(devH - 645 * k + 0.5) },
            -- Top stats value row (changes on every level increment)
            { math.floor(228 * k + 0.5), math.floor(devH - 502 * k + 0.5) },
            { math.floor(244 * k + 0.5), math.floor(devH - 502 * k + 0.5) },
            { math.floor(260 * k + 0.5), math.floor(devH - 502 * k + 0.5) },
        }
        local sig = {}
        for i = 1, #pts do
            local px = math.max(0, math.min(devW - 1, pts[i][1]))
            local py = math.max(0, math.min(devH - 1, pts[i][2]))
            sig[i] = tonumber(getColor(px, py)) or 0
        end
        return sig
    end

    local function countSignatureDelta(sigA, sigB)
        if type(sigA) ~= "table" or type(sigB) ~= "table" or #sigA ~= #sigB then
            return 0
        end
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
                if (math.abs(r1 - r2) + math.abs(g1 - g2) + math.abs(b1 - b2)) >= 24 then
                    changed = changed + 1
                end
            end
        end
        return changed
    end

    -- Wave 56.126 (Ops Wave 91 / mumu3 f221 R14-R19) + Wave 56.128 (Ops Wave 93 / mumu3:ISS-c3aea351):
    -- Unified spatial furniture-spot streak across ALL Furniture CTA anchors (including pure-visual Tier-0
    -- `btn_furniture_cta_blue_universal`) so switching anchor names on an unresponsive button NEVER resets streak
    -- or starves Priority 4b `btn_building_header_upgrade`, while confirmed drawer visual progress (`not hasHeaderUpgrade`)
    -- resets the stagnant streak (bounded at 16 total taps/visit) so multi-level upgrades finish smoothly in one visit!
    local function tryFurnitureAction(r, inFurnitureDrawer)
        local hasHeaderUpgrade = inFurnitureDrawer
            and ((anchors.btn_building_header_upgrade_universal
                    and r.exists("btn_building_header_upgrade_universal", { quiet = true }))
                or (anchors.btn_building_header_upgrade
                    and r.exists("btn_building_header_upgrade", { quiet = true })))
            or false
        local unifiedCap = hasHeaderUpgrade and 3 or 4
        local curSig = inFurnitureDrawer and sampleFurnitureCardSignature() or nil
        if inFurnitureDrawer and not hasHeaderUpgrade and curSig and tracker._furnLastSig
            and (tracker._furnTotalTaps or 0) > 0 and (tracker._furnTotalTaps or 0) < 16 then
            local diffCount = countSignatureDelta(curSig, tracker._furnLastSig)
            if diffCount >= 1 then
                tracker._furnSpotStreak = 0
                tracker.resetStreak()
                tracker._guideBuildProgressInVisit = true
                tracker._furnLastSig = curSig
                r.trace("guide_furniture_progress_detected", {
                    changedPoints = diffCount,
                    totalTaps = tracker._furnTotalTaps or 0,
                })
            end
        end

        local function tryTapFurnitureSpot(name, px, py, m, anchorCap, afterMs, extraTrace)
            local spec = anchors and anchors[name]
            local sx, sy = r.getScale()
            if m and m.scaleX and m.scaleY then
                sx, sy = m.scaleX, m.scaleY
            end
            local safeSx = (sx and sx > 0) and sx or 0.5
            local safeSy = (sy and sy > 0) and sy or 0.5
            local tx = px + ((spec and spec.tapOffset and spec.tapOffset[1]) or 0) * safeSx
            local ty = py + ((spec and spec.tapOffset and spec.tapOffset[2]) or 0) * safeSy
            local tol = math.max(45, math.floor(90 * safeSx + 0.5))
            local sameSpatial = (tracker._furnSpotX ~= nil and tracker._furnSpotY ~= nil
                and math.abs(tx - tracker._furnSpotX) <= tol
                and math.abs(ty - tracker._furnSpotY) <= tol)
            if (sameSpatial and (tracker._furnSpotStreak or 0) >= unifiedCap)
                or (tracker._furnTotalTaps or 0) >= 16 then
                if tracker._furnSpotCapTracedRound ~= (tracker.totalRounds or 0) then
                    tracker._furnSpotCapTracedRound = tracker.totalRounds or 0
                    r.trace("guide_furniture_same_spot_capped", {
                        anchor = name,
                        streak = tracker._furnSpotStreak or 0,
                        cap = unifiedCap,
                        hasHeaderUpgrade = hasHeaderUpgrade,
                        tx = math.floor(tx + 0.5),
                        ty = math.floor(ty + 0.5),
                    })
                end
                return false
            end
            if tracker.isSameSpot(name, px, py) and tracker.streak >= anchorCap then
                return false
            end
            if sameSpatial then
                tracker._furnSpotStreak = (tracker._furnSpotStreak or 0) + 1
            else
                tracker._furnSpotX = tx
                tracker._furnSpotY = ty
                tracker._furnSpotStreak = 1
            end
            tracker._furnTotalTaps = (tracker._furnTotalTaps or 0) + 1
            if curSig then
                tracker._furnLastSig = curSig
            end
            drawerHandTapped = false
            tracker._guideAwaitingTransition = false
            tracker._guideCloudSettleTicks = 0
            tracker._guideAwaitingQuestPan = false
            questPanSettleTicks = 0
            questHudStallTaps = 0
            centerTapTries = 0
            r.resetStagnation()
            if extraTrace then
                r.trace(extraTrace.event, extraTrace.fields)
            end
            tracker.tapMatch(r, anchors, name, px, py, m, afterMs)
            return true
        end

        local noSpendModalOverlay = not (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
            and not (anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }))
            and not (anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }))
            and not (anchors.modal_cash_shop_header and r.exists("modal_cash_shop_header", { quiet = true }))
            and not (anchors.modal_hire_builder_queue and r.exists("modal_hire_builder_queue", { quiet = true }))

        if inFurnitureDrawer and anchors.btn_furniture_cta_blue_universal and noSpendModalOverlay then
            local px, py, m = r.find("btn_furniture_cta_blue_universal", { quiet = true })
            if px and tryTapFurnitureSpot("btn_furniture_cta_blue_universal", px, py, m, 5, delay + 750) then
                return true
            end
        end

        local px, py, m = r.find("btn_furniture_upgrade_blue", { quiet = true })
        if px and tryTapFurnitureSpot("btn_furniture_upgrade_blue", px, py, m, 5, delay + 750) then
            return true
        end

        px, py, m = r.find("btn_furniture_build_blue", { quiet = true })
        if px and tryTapFurnitureSpot("btn_furniture_build_blue", px, py, m, 5, delay + 750) then
            return true
        end

        if inFurnitureDrawer and anchors.btn_furniture_build_blue_720p then
            px, py, m = r.find("btn_furniture_build_blue_720p", { quiet = true })
            if px and tryTapFurnitureSpot("btn_furniture_build_blue_720p", px, py, m, 5, delay + 750) then
                return true
            end
        end

        px, py, m = r.find("btn_furniture_action_blue", { quiet = true })
        if px and tryTapFurnitureSpot("btn_furniture_action_blue", px, py, m, 4, delay + 750) then
            return true
        end

        px, py, m = r.find("btn_furniture_next_blue", { quiet = true })
        if px and tryTapFurnitureSpot("btn_furniture_next_blue", px, py, m, 3, delay + 350) then
            return true
        end

        -- Wave 56.125 (Ops Wave 90 / mumu3:ISS-7d5d8747 R12-R20): Inside an active Building Furniture drawer
        -- (`inFurnitureDrawer == true`, strictly off Furnace drawer and zero spend/speedup/get-more/cash-shop hazards),
        -- when cross-locale Furniture CTAs (`Next` / `Upgrade` / `Build` / prerequisite `Go`) miss zh-Hans glyph
        -- `btn_furniture_*` anchors, `btn_goto_blue` matches the right-hand blue Furniture CTA slot (`byBottom in [950, 1350]`,
        -- e.g. `(608,705)` @ 720p -> taps `(607,678)`). Strictly bounded (unified spatial cap, 0 `if locale ==` branches!).
        if inFurnitureDrawer and anchors.btn_goto_blue and noSpendModalOverlay then
            px, py, m = r.find("btn_goto_blue", { quiet = true })
            if px then
                local sy = (m and m.scaleY and m.scaleY > 0) and m.scaleY or (select(2, r.getScale()) or 1.0)
                local _, devH = 0, 0
                if type(getScreenSize) == "function" then _, devH = getScreenSize() end
                local byBottom = (devH and devH > 0) and ((devH - py) / sy) or (3200 - (py / sy))
                if byBottom >= 950 and byBottom <= 1350 then
                    if tryTapFurnitureSpot("btn_goto_blue", px, py, m, 4, delay + 750, {
                        event = "guide_furniture_goto_cta",
                        fields = {
                            anchor = "btn_goto_blue",
                            x = px,
                            y = py,
                            byBottom = math.floor(byBottom + 0.5),
                        },
                    }) then
                        return true
                    end
                end
            end
        end

        return false
    end

    -- Primary progression loop: follow forced tutorial hands, enter chapter modal,
    -- confirm building/furniture actions, handle hero recruit/upgrade, dismiss finished drawers,
    -- or jump via quest tracker.
    rt.state("follow_guide", function(r)
        if returnState then
            guideRounds = guideRounds + 1
        end

        -- Priority 0: Construction-in-progress / Builder-Queue-Full guard (never loop on `雇佣队列` or yellow diamond!)
        if tracker.builderQueueFull then
            tracker.builderQueueFull = false
            if tracker._pendingUpgradeConfirm then
                tracker._pendingUpgradeConfirm = false
                if summary and (summary.cityUpgradesStarted or 0) > 0 then
                    summary.cityUpgradesStarted = summary.cityUpgradesStarted - 1
                end
            end
            tracker._guideBuildProgressInVisit = false
            nav.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true })
            if returnState then
                if type(onYield) ~= "function" then
                    markGuideConstructionBusyOnce(r)
                end
                return maybeYield(r, "builder_queue_full")
            end
            markGuideConstructionBusyOnce(r)
            return "wait_construction"
        end
        local hasTopBackArrowGuide = anchors.btn_top_left_back_arrow
            and r.exists("btn_top_left_back_arrow", { quiet = true })
        local onHeroList = modHero.isOnHeroList(r, anchors)
            or modHero.isOnHeroDetail(r, anchors)
            or (anchors.hero_card_recruitable_green and r.exists("hero_card_recruitable_green", { quiet = true }))
        local onBarracksScreen = (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
            or (anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }))
            or (anchors.btn_troop_train_blue and r.exists("btn_troop_train_blue", { quiet = true }))
        -- Wave 56.28 (ISS-cfa309af): Do NOT include bare `btn_furnace_speedup_left_half` here! On 720p (`mumu2`),
        -- `btn_furnace_speedup_left_half` also matches the bright-blue bottom-right `升级` button on Ready-to-Upgrade
        -- split sheets (`伐木场 Lv.4 -> Lv.5`, `大熔炉 Lv.6 -> Lv.7`) when `icon_upgrade_cancel_red` & `btn_instant_finish_diamond_bottom`
        -- are absent; letting it reach Priority 4c (`tryCityUpgradeStep`) starts the upgrade (or safely opens free `建造加速` if busy)!
        local hasSpeedupOnlySheet = not onHeroList and not onBarracksScreen and not nav.isOnCityOrWorldHud(r, anchors)
            and (anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }))
        if not onBarracksScreen and (r.exists("btn_instant_finish_diamond_bottom", { quiet = true })
            or r.exists("icon_upgrade_cancel_red", { quiet = true })
            or hasSpeedupOnlySheet) then
            waitExiting = false
            waitExitTicks = 0
            speedupTried = false
            tracker.inSpeedupModal = false
            tracker._guideConstructionBusyMarkedInVisit = false
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.waitTicks = 0
            return "wait_construction"
        end

        -- Priority 0a2 (Wave 56.20 / ISS-6eada81a): Construction Speedup modal (`建造加速`) opened during `follow_guide`
        -- (e.g. Furnace Lv.7->8 prerequisite already under construction -> `btn_prereq_goto_blue` -> `tutorial_hand_dl` on `加速`) ->
        -- close immediately (0 wasted `noActionRounds`, 0 diamond/speedup taps!), mark construction busy & yield once close completes
        -- (strictly honoring `dismiss_settle` 1-round lag guard without prematurely yielding!).
        local isEmptySpeedupPrompt = anchors.modal_speedup_empty_prompt
            and r.exists("modal_speedup_empty_prompt", { quiet = true })
        local hasSpeedupModalOpen = not nav.isOnCityOrWorldHud(r, anchors)
            and not onHeroList and not onBarracksScreen
            and (isEmptySpeedupPrompt
                or (((anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }))
                        or (anchors.btn_speedup_use_blue and r.exists("btn_speedup_use_blue", { quiet = true }))
                        or (anchors.btn_speedup_oneclick_blue and r.exists("btn_speedup_oneclick_blue", { quiet = true })))
                    and ((anchors.modal_upgrade_close_x and r.exists("modal_upgrade_close_x", { quiet = true }))
                        or (anchors.modal_wilderness_explore_close_x and r.exists("modal_wilderness_explore_close_x", { quiet = true })))))
        if hasSpeedupModalOpen then
            if nav.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true }) then
                if tracker.lastBackOrCloseReason == "close_speedup_modal"
                    and tracker.lastBackOrCloseOutcome ~= "settle" then
                    if returnState then
                        if type(onYield) ~= "function" then
                            markGuideConstructionBusyOnce(r)
                        end
                        r.resetStagnation()
                        return maybeYield(r, "construction_busy_speedup_modal")
                    end
                    markGuideConstructionBusyOnce(r)
                    r.resetStagnation()
                    waitExiting = false
                    waitExitTicks = 0
                    speedupTried = false
                    tracker.inSpeedupModal = false
                    tracker.resetStreak()
                    tracker.noActionRounds = 0
                    tracker.waitTicks = 0
                    return "wait_construction"
                end
                return
            end
        end

        -- Priority 0b: Resource shortage modal -> close & flag safe Bag Coal/Iron crate refill
        -- ISS-dac5d40c guard: shortage modal NEVER coexists with clean City/World HUD (prevents right-edge `首充` FP).
        if not nav.isOnCityOrWorldHud(r, anchors)
            and anchors.modal_shortage_close_x and r.exists("modal_shortage_close_x", { quiet = true }) then
            if tracker._pendingUpgradeConfirm then
                tracker._pendingUpgradeConfirm = false
                if summary and (summary.cityUpgradesStarted or 0) > 0 then
                    summary.cityUpgradesStarted = summary.cityUpgradesStarted - 1
                end
            end
            tracker._guideBuildProgressInVisit = false
            tracker.needResourceRefill = true
            r.tapAnchor("modal_shortage_close_x", { quiet = true, afterMs = delay + 400 })
            r.trace("guide_resource_shortage", {})
            if returnState then
                return maybeYield(r, "resource_shortage_refill")
            end
            return
        end
        -- Priority 0b2 (Wave 56.25 / ISS-36872110): `获取更多` already closed empty/capped (`tracker.getMoreExhausted`) ->
        -- close the underlying upgrade modal/sheet ONCE and yield `resource_shortage_refill` (NEVER re-tap `升级`!).
        if tracker.getMoreExhausted then
            tracker.getMoreExhausted = false
            tracker._guideBuildProgressInVisit = false
            tracker.needResourceRefill = true
            if not nav.isOnCityOrWorldHud(r, anchors) then
                if anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 450 }) then
                    r.trace("recovery", { reason = "guide_shortage_close_upgrade_modal" })
                elseif anchors.btn_furnace_sheet_back and r.tapAnchor("btn_furnace_sheet_back", { quiet = true, afterMs = delay + 450 }) then
                    r.trace("recovery", { reason = "guide_shortage_close_furnace_sheet" })
                elseif anchors.btn_furnace_sheet_back_720p and r.tapAnchor("btn_furnace_sheet_back_720p", { quiet = true, afterMs = delay + 450 }) then
                    r.trace("recovery", { reason = "guide_shortage_close_furnace_sheet_720p" })
                end
            end
            r.resetStagnation()
            r.trace("guide_resource_shortage", { source = "get_more_exhausted" })
            if returnState then
                return maybeYield(r, "resource_shortage_refill")
            end
            return
        end

        -- Priority 0c (ISS-94249dc2): Exploration Defeat screen or active cross-slice defeat lock (`_G.GM_EXPLORE_DEFEAT_UNTIL_TS`) ->
        -- dismiss defeat screen (if visible), exit Explore Hub/Deploy cleanly via `<` (NEVER tapping battle or tutorial hands!),
        -- persist 300s lock, and yield `explore_defeat_cooldown` to autoloop_hub so Hero/Bag/Building/Daily can run first!
        if (anchors.explore_battle_defeat_banner and r.exists("explore_battle_defeat_banner", { quiet = true }))
            or (anchors.explore_battle_defeat_return_city and r.exists("explore_battle_defeat_return_city", { quiet = true })) then
            if not (anchors.explore_battle_defeat_banner and r.tapAnchor("explore_battle_defeat_banner", { quiet = true, afterMs = delay + 750 }))
                and not (anchors.explore_battle_defeat_return_city and r.tapAnchor("explore_battle_defeat_return_city", { quiet = true, afterMs = delay + 750 })) then
                r.tapAnchor("btn_confirm_blue", { quiet = true, afterMs = delay + 750 })
            end
            r.resetStagnation()
            local targetUntil = os.time() + 300
            local curDefeatUntil = tonumber(nav.persistGet(r, "explore_defeat_until_ts")) or 0
            if curDefeatUntil < targetUntil then
                nav.persistSet(r, "explore_defeat_until_ts", targetUntil)
                curDefeatUntil = targetUntil
            end
            tracker.exploreDefeated = false
            tracker.inExploreCombat = false
            r.trace("guide_explore_defeat_cooldown", { source = "follow_guide_defeat_banner", cooldownSec = math.max(0, curDefeatUntil - os.time()) })
            if returnState then
                return maybeYield(r, "explore_defeat_cooldown")
            end
            return
        end
        local persistedDefeatUntil = tonumber(nav.persistGet(r, "explore_defeat_until_ts"))
        local exploreDefeatCooling = type(persistedDefeatUntil) == "number"
            and os.time() < persistedDefeatUntil
        local guideExploreBlockedUntil = tonumber(nav.persistGet(r, "guide_explore_blocked_until_ts"))
        local guideExploreBlocked = type(guideExploreBlockedUntil) == "number"
            and os.time() < guideExploreBlockedUntil
        if tracker.exploreDefeated or exploreDefeatCooling then
            local onExploreUi = (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
                or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
                or (anchors.btn_explore_battle and r.exists("btn_explore_battle", { quiet = true }))
                or (anchors.btn_explore_battle_universal and r.exists("btn_explore_battle_universal", { quiet = true }))
                or (anchors.btn_explore_battle_boss_universal and r.exists("btn_explore_battle_boss_universal", { quiet = true }))
                or (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
                or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
            if onExploreUi then
                r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 })
                local lockUntil = (exploreDefeatCooling and persistedDefeatUntil) or (os.time() + 300)
                nav.persistSet(r, "guide_explore_blocked_until_ts", lockUntil)
                r.trace("guide_explore_defeat_exit", { remainingSec = math.max(0, lockUntil - os.time()) })
                if returnState then
                    return maybeYield(r, "explore_defeat_cooldown")
                end
                return
            end
            -- Wave 56.93 (Ops Wave 58 / ISS-31ab6181): Only immediately yield on City HUD if `tracker.exploreDefeated`
            -- just fired OR `guide_explore_blocked_until_ts` already proved the active Quest Tracker is an Explore stage.
            -- Non-Explore chapter quests (`击杀1只6级野兽`, `建造仓库`, Furnace upgrades) remain free to run!
            if returnState and (tracker.exploreDefeated or guideExploreBlocked) then
                return maybeYield(r, "explore_defeat_cooldown")
            end
        end

        -- Wave 56.98 (Ops Wave 63 / ISS-0bfb3b36): If tapping `出征` popped a 2-button confirmation dialog
        -- (`modal_exit_game_cancel_orange`) that global interrupt dismissed via LEFT orange `取消`, delegate
        -- immediately to `modCityOps.tryCityUpgradeStep` BEFORE `budget_expired` or tutorial hands can intercept,
        -- so phantom march stats always roll back, March Formation exits cleanly via `<`, and guide yields blocked!
        if (tracker.marchDeployConfirmDismisses or 0) >= 1
            and not (anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
            and modCityOps.tryCityUpgradeStep(r, tracker, anchors, summary)
            and tracker.lastCityOpsAction == "blocked" then
            tracker.resetStreak()
            tracker.noActionRounds = 0
            r.resetStagnation()
            if returnState then
                return maybeYield(r, "march_deploy_confirm_blocked")
            end
            return
        end

        -- Yield back to autoloop hub when burst budget expires and no active tutorial hand or arena combat is mid-flight
        if returnState and guideRounds > budgetRounds and (tracker.arenaCombatWait or 0) <= 0 then
            local hasHand = r.exists("tutorial_hand_dl", { quiet = true })
                or r.exists("tutorial_hand_dr", { quiet = true })
                or (anchors.tutorial_hand_down and r.exists("tutorial_hand_down", { quiet = true }))
                or (anchors.tutorial_hand_ul and r.exists("tutorial_hand_ul", { quiet = true }))
                or (anchors.tutorial_hand_up and r.exists("tutorial_hand_up", { quiet = true }))
                or (anchors.tutorial_hand_ur and r.exists("tutorial_hand_ur", { quiet = true }))
            if not hasHand or guideRounds >= budgetRounds + 6 then
                return maybeYield(r, "budget_expired")
            end
        end

        -- Priority 0d: Wave 56.5 (ISS-5467389f / ISS-38f358e9) — When free speedups are already known exhausted or
        -- empty `士兵训练加速` was just closed, exit busy Barracks BEFORE Priority 1 tutorial hands can re-tap `加速`!
        if (tracker.troopTrainingBusy == true or tracker.speedupsExhausted == true)
            and ((anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }))
                or (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true })
                    and not (anchors.btn_troop_train_blue and r.exists("btn_troop_train_blue", { quiet = true })))) then
            tracker.troopTrainingBusy = false
            if anchors.btn_top_left_back_arrow then
                r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 })
            end
            r.resetStagnation()
            if returnState then
                return maybeYield(r, "troop_training_busy")
            end
            return
        end

        -- Priority 0e / 0e2 (Wave 56.9 + Wave 56.94 / ISS-5cd2fccb / mumu1 bacd R26-R28):
        -- Evaluate live World Map `行军 X/Y` OCR BEFORE stale persisted `march_queue_full_until_ts` can abort
        -- `onWorldBeastSearchUi`!
        --   • If live OCR proves `usedMarches < maxCap` (e.g. `1/2` after a gathering march returned), immediately
        --     clear stale `march_queue_full_until_ts` / `march_queue_full_streak` / `gather_queue_full_streak` and
        --     emit `guide_world_march_slot_open` so the beast hunt proceeds uninterrupted!
        --   • If live OCR proves `usedMarches >= maxCap` (e.g. `2/2`), persist `guide_world_quest_needs_march_until_ts`
        --     (so `world_gather` reserves 1 slot when a gather returns), return to City, and yield `march_queue_full`.
        --   • Genuine in-flight `tracker.marchQueueFull` (from `modal_march_queue_full_header` in THIS visit) ALWAYS aborts!
        -- Wave 56.115 (Ops Wave 80 / mumu2_20261210_152539_3be2): World Search drawer NEVER has a top-left `<`
        -- back arrow or Exploration UI (`小队设置` / Explore Hub), preventing `btn_world_search_blue` FP on blue
        -- `一键上阵` (`btn_explore_quick_deploy`) from firing bogus `guide_march_queue_full_yield`!
        local onWorldBeastSearchUi = (not hasTopBackArrowGuide)
            and (not modExplore.isActive(r, anchors, tracker))
            and not (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
            and not (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
            and not (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
            and ((anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true }))
                or (anchors.btn_world_beast_attack_orange
                    and not nav.findExitOrConfirmCancelAnchor(r, anchors)
                    and r.exists("btn_world_beast_attack_orange", { quiet = true }))
                or (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))
                or (anchors.world_beast_prereq_goto_blue and r.exists("world_beast_prereq_goto_blue", { quiet = true })))
        local isPreExploreGuide = (tracker.preExploreEarlyGame == true)
            or nav.cachedAnchorExists(r, anchors, "hud_bottom_nav_explore_padlock")
        local onWorldMapNow = (not isPreExploreGuide) and anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }) or false
        if (not isPreExploreGuide) and (onWorldMapNow or onWorldBeastSearchUi) and not tracker.marchQueueFull
            and not tracker._guideWorldMarchSent and not tracker._guideMarchRatioChecked
            and type(modGather.readWorldMarchQueueRatio) == "function" then
            local usedMarches, maxCap = modGather.readWorldMarchQueueRatio(r)
            if (usedMarches and maxCap) or onWorldMapNow then
                tracker._guideMarchRatioChecked = true
            end
            if usedMarches and maxCap then
                if usedMarches < maxCap then
                    local prevLockTs = tonumber(nav.persistGet(r, "march_queue_full_until_ts"))
                    local hadStaleLock = type(prevLockTs) == "number" and os.time() < prevLockTs
                    nav.persistDelete(r, "march_queue_full_until_ts")
                    nav.persistDelete(r, "march_queue_full_streak")
                    nav.persistDelete(r, "gather_queue_full_streak")
                    nav.persistDelete(r, "intel_march_queue_full_streak")
                    tracker.marchQueueFull = false
                    r.trace("guide_world_march_slot_open", {
                        used = usedMarches,
                        max = maxCap,
                        hadStaleLock = hadStaleLock,
                        source = "world_hud_ratio",
                    })
                else
                    nav.persistSet(r, "guide_world_quest_needs_march_until_ts", os.time() + 1800)
                    r.resetStagnation()
                    r.trace("guide_world_march_queue_full", {
                        used = usedMarches,
                        max = maxCap,
                        source = "world_hud_ratio",
                    })
                    r.trace("march_queue_full", {
                        used = usedMarches,
                        max = maxCap,
                        source = "guide_world_hud_ratio",
                    })
                    r.trace("guide_march_queue_full_yield", {
                        onWorldSearch = onWorldBeastSearchUi,
                        used = usedMarches,
                        max = maxCap,
                        source = "world_hud_ratio",
                    })
                    if onWorldMapNow and r.tapAnchor("hud_city_btn", { quiet = true, afterMs = delay + 1350 }) then
                        tracker._awaitingWorldReturnCloud = true
                        tracker._worldReturnCloudSettleTicks = 0
                    elseif onWorldBeastSearchUi then
                        r.tap(720, 620, { attach = "top", label = "dismiss_world_overlay_march_full", afterMs = delay + 400 })
                    end
                    if returnState then
                        return maybeYield(r, "march_queue_full")
                    end
                    return
                end
            end
        end

        -- Wave 56.126 (Ops Wave 91 / mumu3 f221 R50): On pre-Explore padlocked accounts, Wilderness is locked;
        -- NEVER let a bogus City-modal `tracker.marchQueueFull` flag yield 600s `march_queue_full`!
        if isPreExploreGuide and tracker.marchQueueFull then
            tracker.marchQueueFull = false
            nav.persistDelete(r, "march_queue_full_until_ts")
            nav.persistDelete(r, "guide_world_quest_needs_march_until_ts")
            r.trace("guide_pre_explore_clear_bogus_march_full", {})
        end
        local marchFullUntil = tonumber(nav.persistGet(r, "march_queue_full_until_ts"))
        local marchFullCooling = type(marchFullUntil) == "number" and os.time() < marchFullUntil
        if (not isPreExploreGuide) and (tracker.marchQueueFull or (marchFullCooling and onWorldBeastSearchUi)) then
            tracker.marchQueueFull = false
            tracker.worldSearchTapCount = 0
            tracker.worldSearchStuck = false
            tracker.worldOverlayDismissTries = 0
            nav.persistSet(r, "guide_world_quest_needs_march_until_ts", os.time() + 1800)
            r.resetStagnation()
            r.trace("guide_march_queue_full_yield", { onWorldSearch = onWorldBeastSearchUi })
            if anchors.hud_city_btn and r.tapAnchor("hud_city_btn", { quiet = true, afterMs = delay + 1350 }) then
                tracker._awaitingWorldReturnCloud = true
                tracker._worldReturnCloudSettleTicks = 0
                if returnState then
                    return maybeYield(r, "march_queue_full")
                end
                return
            end
            if onWorldBeastSearchUi then
                r.tap(720, 620, { attach = "top", label = "dismiss_world_overlay_march_full", afterMs = delay + 400 })
            else
                nav.tryBackOrClose(r, tracker, { anchors = anchors })
            end
            if returnState then
                return maybeYield(r, "march_queue_full")
            end
            return
        end

        -- ISS-587c2713 fix: On an active building furniture drawer (`building_tab_furniture_active`),
        -- ALWAYS prioritize the real furniture Build/Upgrade/Action CTA BEFORE `tutorial_hand_dr`
        -- (which often points at the non-interactive building completion % progress bar!).
        local inFurnitureDrawer = (not (anchors.furnace_drawer_energy_gauge and r.exists("furnace_drawer_energy_gauge", { quiet = true })))
            and ((anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
                or (anchors.building_tab_furniture_active_border and r.exists("building_tab_furniture_active_border", { quiet = true })))
        if inFurnitureDrawer then
            tracker.cameraCenteredOnFurnace = false
            tracker._furnaceSheetSettleRound = nil
            tracker._guideAwaitingTransition = false
            tracker._guideCloudSettleTicks = 0
            tracker._guideAwaitingQuestPan = false
            questPanSettleTicks = 0
            questHudStallTaps = 0
            centerTapTries = 0
            if tryFurnitureAction(r, true) then
                consecutiveRecoveryBounces = 0
                return
            end
        else
            drawerHandTapped = false
            tracker._furnSpotX = nil
            tracker._furnSpotY = nil
            tracker._furnSpotStreak = 0
            tracker._furnLastSig = nil
            tracker._furnTotalTaps = 0
        end

        -- Priority 1: Forced tutorial pointers (`dl` / `ul` / `dr` / `down`)
        -- Wave 56.6 (ISS-f7188aa2): Never follow optional event hint hands (e.g. `联盟争霸赛` rules book on `常规活动`).
        local onRegularEvents = anchors.events_regular_screen_header
            and r.exists("events_regular_screen_header", { quiet = true })
        local function isHandTargetingLockedExplore(handName, hx, hy, hm)
            if not exploreDefeatCooling or not nav.isInCity(r, anchors) then
                return false
            end
            local spec = anchors[handName]
            local sx, sy = r.getScale()
            if hm and hm.scaleX and hm.scaleY then sx, sy = hm.scaleX, hm.scaleY end
            local safeSx = (sx and sx > 0) and sx or 1
            local safeSy = (sy and sy > 0) and sy or 1
            local tx = hx + ((spec and spec.tapOffset and spec.tapOffset[1]) or 0) * safeSx
            local ty = hy + ((spec and spec.tapOffset and spec.tapOffset[2]) or 0) * safeSy
            local bx = tx / safeSx
            local _, devH = 0, 0
            if type(getScreenSize) == "function" then _, devH = getScreenSize() end
            local byBottom = (devH and devH > 0) and ((devH - ty) / safeSy) or (3200 - (ty / safeSy))
            return bx < 260 and byBottom < 260
        end
        local function clearQuestPanState()
            tracker._guideAwaitingQuestPan = false
            questPanSettleTicks = 0
            questHudStallTaps = 0
            centerTapTries = 0
        end
        -- Priority 0f (Wave 56.133 / Ops Wave 98 / mumu3:ISS-0089af36): On Hero Detail with an active red-dot
        -- upgrade (`hero_levelup_red_dot`) in autoloop mode (`returnState`), hand off cleanly to `mod_hero` BEFORE
        -- Priority 1 `tutorial_hand_*` so Hero XP upgrades ALWAYS flow through `r.commitSpend("item.hero_xp")` +
        -- canonical `hero_level_up` telemetry and seamlessly finish Story/Star-Up/next-hero checks!
        if returnState and not nav.isOnCityOrWorldHud(r, anchors)
            and modHero.isOnHeroDetail(r, anchors)
            and anchors.hero_levelup_red_dot and r.exists("hero_levelup_red_dot", { quiet = true }) then
            local deferHeroNow = false
            if type(opts.shouldDeferHeroScreen) == "function" then
                deferHeroNow = opts.shouldDeferHeroScreen(r) == true
            end
            if not deferHeroNow then
                consecutiveRecoveryBounces = 0
                tracker._guideAwaitingTransition = false
                tracker._guideCloudSettleTicks = 0
                clearQuestPanState()
                r.resetStagnation()
                tracker.resetStreak()
                tracker.noActionRounds = 0
                r.trace("guide_hero_screen_handoff", { screen = "detail", source = "hero_levelup_red_dot" })
                return maybeYield(r, "hero_screen_handoff")
            end
        end
        local px, py, m = nil, nil, nil
        if not onRegularEvents then
            px, py, m = r.find("tutorial_hand_dl", { quiet = true })
            if px and not isHandTargetingLockedExplore("tutorial_hand_dl", px, py, m) then
                if not (tracker.isSameSpot("tutorial_hand_dl", px, py) and tracker.streak >= 4) then
                    local onCityHudForHand = nav.isInCity(r, anchors)
                    tracker._guideAwaitingTransition = false
                    tracker._guideCloudSettleTicks = 0
                    clearQuestPanState()
                    if onCityHudForHand then
                        -- Wave 56.133: Absorb up to 2 quiet settle ticks if City HUD lingers while slow 720p
                        -- opens Heroes List / Explore Hub (prevents stray `quest_scroll_icon` tap onto loading subscreen!).
                        tracker._guideAwaitingQuestPan = true
                        questPanSettleTicks = 0
                    end
                    if onWorldMapNow then
                        tracker._guideAwaitingWorldCard = true
                        tracker._guideWorldSettleTicks = 0
                        nav.persistSet(r, "guide_world_quest_needs_march_until_ts", os.time() + 1800)
                    end
                    tracker.tapMatch(r, anchors, "tutorial_hand_dl", px, py, m, delay + (onCityHudForHand and 450 or 250))
                    return
                end
            end
            if anchors.tutorial_hand_ul then
                px, py, m = r.find("tutorial_hand_ul", { quiet = true })
                if px and not isHandTargetingLockedExplore("tutorial_hand_ul", px, py, m)
                    and not (tracker.isSameSpot("tutorial_hand_ul", px, py) and tracker.streak >= 4) then
                    local onCityHudForHand = nav.isInCity(r, anchors)
                    tracker._guideAwaitingTransition = false
                    tracker._guideCloudSettleTicks = 0
                    clearQuestPanState()
                    if onCityHudForHand then
                        tracker._guideAwaitingQuestPan = true
                        questPanSettleTicks = 0
                    end
                    if onWorldMapNow then
                        tracker._guideAwaitingWorldCard = true
                        tracker._guideWorldSettleTicks = 0
                        nav.persistSet(r, "guide_world_quest_needs_march_until_ts", os.time() + 1800)
                    end
                    tracker.tapMatch(r, anchors, "tutorial_hand_ul", px, py, m, delay + (onCityHudForHand and 450 or 250))
                    return
                end
            end

            -- Priority 2: Forced tutorial pointer (down-right)
            -- ISS-587c2713 guard: if `tutorial_hand_dr` inside a building furniture drawer was already tapped once
            -- without leaving the drawer (e.g. pointing at 56% progress bar), never tap it again — exit & yield cleanly!
            px, py, m = r.find("tutorial_hand_dr", { quiet = true })
            if px then
                if inFurnitureDrawer and drawerHandTapped then
                    drawerHandTapped = false
                    r.trace("recovery", { reason = "furniture_drawer_hand_no_effect" })
                    nav.tryBackOrClose(r, tracker, { anchors = anchors })
                    if returnState then
                        return maybeYield(r, "furniture_drawer_blocked")
                    end
                    return
                end
                if not (tracker.isSameSpot("tutorial_hand_dr", px, py) and tracker.streak >= 4) then
                    if inFurnitureDrawer then
                        drawerHandTapped = true
                    end
                    clearQuestPanState()
                    tracker.tapMatch(r, anchors, "tutorial_hand_dr", px, py, m, delay + 250)
                    return
                end
            end

            -- Priority 2b: Forced tutorial pointer (straight down)
            if anchors.tutorial_hand_down then
                px, py, m = r.find("tutorial_hand_down", { quiet = true })
                if px and not isHandTargetingLockedExplore("tutorial_hand_down", px, py, m) then
                    if not (tracker.isSameSpot("tutorial_hand_down", px, py) and tracker.streak >= 4) then
                        tracker._guideAwaitingTransition = false
                        tracker._guideCloudSettleTicks = 0
                        clearQuestPanState()
                        if onWorldMapNow then
                            tracker._guideAwaitingWorldCard = true
                            tracker._guideWorldSettleTicks = 0
                            nav.persistSet(r, "guide_world_quest_needs_march_until_ts", os.time() + 1800)
                        end
                        tracker.tapMatch(r, anchors, "tutorial_hand_down", px, py, m, delay + 250)
                        return
                    end
                end
            end

            -- Priority 2c/2d (Wave 56.71 / ISS-fa713592 + ISS-60c8c1e2): Forced tutorial pointers (straight up & up-right, zero-spend rail guarded)
            local onHudForHand = nav.isOnCityOrWorldHud(r, anchors)
            local topRightMaxY = onHudForHand and 850 or 220
            for _, handName in ipairs({ "tutorial_hand_up", "tutorial_hand_ur" }) do
                if anchors[handName] then
                    px, py, m = r.find(handName, { quiet = true })
                    if px then
                        local spec = anchors[handName]
                        local sx, sy = r.getScale()
                        if m and m.scaleX and m.scaleY then sx, sy = m.scaleX, m.scaleY end
                        local safeSx = (sx and sx > 0) and sx or 1
                        local safeSy = (sy and sy > 0) and sy or 1
                        local tx = px + ((spec.tapOffset and spec.tapOffset[1]) or 0) * safeSx
                        local ty = py + ((spec.tapOffset and spec.tapOffset[2]) or 0) * safeSy
                        local bx, byTop = tx / safeSx, ty / safeSy
                        local _, devH = 0, 0
                        if type(getScreenSize) == "function" then _, devH = getScreenSize() end
                        local byBottom = (devH and devH > 0) and ((devH - ty) / safeSy) or (3200 - byTop)
                        local inPaidRail = (bx > 1050 and byBottom < 520) or (bx > 1140 and byTop < topRightMaxY)
                        if not inPaidRail and not (tracker.isSameSpot(handName, px, py) and tracker.streak >= 4) then
                            clearQuestPanState()
                            tracker.tapMatch(r, anchors, handName, px, py, m, delay + 250)
                            return
                        end
                    end
                end
            end
        end

        -- Priority 3: Chapter Tasks modal already open -> dedicated handler
        -- Wave 56.28 (ISS-2ef953d6): NEVER enter `chapter_tasks` on a building furniture drawer (where white
        -- survivor speech bubbles can FP `chapter_header_title` on 720p!), and require real Chapter dialog
        -- corroboration (`chapter_dialog_close` / `btn_goto_blue` / `btn_chapter_claim_blue` / `btn_claim*`).
        local onChapterBlockedDrawer = inFurnitureDrawer
            or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
        local hasCorroboratedChapter = not onChapterBlockedDrawer and (
            r.exists("btn_claim_green", { quiet = true })
            or r.exists("btn_claim_all_green", { quiet = true })
            or (r.exists("chapter_header_title", { quiet = true })
                and (r.exists("chapter_dialog_close", { quiet = true })
                    or r.exists("btn_goto_blue", { quiet = true })
                    or (anchors.missions_tab_chapter_active and r.exists("missions_tab_chapter_active", { quiet = true }))
                    or (anchors.missions_tab_daily_active and r.exists("missions_tab_daily_active", { quiet = true }))))
        )
        if hasCorroboratedChapter then
            nav.persistDelete(r, "guide_world_quest_needs_march_until_ts")
            chapterMissTicks = 0
            consecutiveRecoveryBounces = 0
            tracker.resetStreak()
            tracker.noActionRounds = 0
            return "chapter_tasks"
        end

        -- Priority 3b: Exploration team setup / combat / victory / defeat -> shared exploration module
        if modExplore.isActive(r, anchors, tracker) then
            nav.persistDelete(r, "guide_world_quest_needs_march_until_ts")
            consecutiveRecoveryBounces = 0
            tracker.resetStreak()
            tracker.noActionRounds = 0
            return exploreState
        end

        -- Priority 3b1 (Wave 56.115 / Ops Wave 80 / mumu2:ISS-d58f2cde): Explore Hub (`探险`) opened via
        -- `quest_scroll_icon` without `tutorial_hand_dl` (when `exploreDefeatCooling == false`)!
        -- In autoloop mode (`returnState`), check `opts.shouldDeferExploreHub(r)`:
        --   - Deferred (disabled / defeat-locked / late-slice): tap `<` ONCE via `nav.tapBackArrowOrKey` and yield
        --     `explore_hub_late_deferred` or `explore_hub_disabled` (0 recovery bounces!).
        --   - Allowed: DO NOT close Explore Hub; hand off cleanly (`explore_hub_handoff`) so `autoloop_hub` resumes
        --     `loop_exp_hub` directly (Idle Chest + Stage Push + unified defeat-streak tracking)!
        -- In standalone guide mode (`not returnState`): tap `btn_explore_battle` (streak < 3) to enter `小队设置`.
        if not nav.isArenaScreen(r, anchors) and (
            (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
            or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
            or (anchors.btn_explore_battle and r.exists("btn_explore_battle", { quiet = true }))
            or (anchors.btn_explore_battle_universal and r.exists("btn_explore_battle_universal", { quiet = true }))
            or (anchors.btn_explore_battle_boss_universal and r.exists("btn_explore_battle_boss_universal", { quiet = true }))
        ) then
            nav.persistDelete(r, "guide_world_quest_needs_march_until_ts")
            consecutiveRecoveryBounces = 0
            tracker._guideAwaitingTransition = false
            tracker._guideCloudSettleTicks = 0
            if returnState then
                local deferHub, deferReason = false, nil
                if type(opts.shouldDeferExploreHub) == "function" then
                    deferHub, deferReason = opts.shouldDeferExploreHub(r)
                end
                r.resetStagnation()
                tracker.resetStreak()
                tracker.noActionRounds = 0
                if deferHub then
                    if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "guide_explore_hub_deferred_exit" }) then
                        r.key("back", { afterMs = delay + 650 })
                    end
                    r.trace("guide_explore_hub_deferred", { reason = deferReason or "explore_disabled" })
                    return maybeYield(r, deferReason == "explore_late_slice_deferred"
                        and "explore_hub_late_deferred" or "explore_hub_disabled")
                end
                r.trace("guide_explore_hub_handoff", {})
                return maybeYield(r, "explore_hub_handoff")
            end
            for _, expBattleAnchor in ipairs({ "btn_explore_battle", "btn_explore_battle_universal", "btn_explore_battle_boss_universal" }) do
                if anchors[expBattleAnchor] then
                    px, py, m = r.find(expBattleAnchor, { quiet = true })
                    if px and not (tracker.isSameSpot(expBattleAnchor, px, py) and tracker.streak >= 3) then
                        r.resetStagnation()
                        tracker.tapMatch(r, anchors, expBattleAnchor, px, py, m, delay + 750)
                        return
                    end
                end
            end
        end

        -- Priority 3b2: Wave 56.5 (ISS-2ffe93b8) — Lighthouse Intel screen (`情报`) opened via quest scroll (`完成3项情报`)!
        -- Hand off directly to autoloop's `intel` module (which claims completed `✓` pins and dispatches free missions)
        -- instead of bouncing `quest_scroll_icon -> tutorial_hand_dl -> exit_subscreen_back_arrow`!
        if nav.isIntelScreen(r, anchors) then
            local hasCompletedIntel = anchors.intel_pin_completed_check
                and r.exists("intel_pin_completed_check", { quiet = true })
            local intelEmptyTs = math.max(
                tonumber(tracker.intelEmptyUntilTs) or 0,
                tonumber(nav.persistGet(r, "intel_empty_until_ts")) or 0
            )
            local intelWaitingRefresh = (not hasCompletedIntel) and os.time() < intelEmptyTs
            if returnState then
                r.resetStagnation()
                if intelWaitingRefresh then
                    r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 })
                    return maybeYield(r, "intel_waiting_refresh")
                end
                return maybeYield(r, "intel_handoff")
            end
            if hasCompletedIntel then
                local ix, iy, im = r.find("intel_pin_completed_check", { quiet = true })
                if ix and not (tracker.isSameSpot("intel_pin_completed_check", ix, iy) and tracker.streak >= 3) then
                    consecutiveRecoveryBounces = 0
                    r.resetStagnation()
                    tracker.tapMatch(r, anchors, "intel_pin_completed_check", ix, iy, im, delay + 750)
                    return
                end
            end
            r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 })
            return
        end

        -- Priority 3b3: Wave 56.35 (ISS-52bb0822 / 1e62 C1 r13 & r50) + Wave 56.69 — Academy Tech Tree (`科技研究`) opened via quest
        -- scroll (`研究科技：指挥艺术I`)! Hand off directly to autoloop's `research_resume` WITHOUT closing Academy (Blizzard-immune)!
        if returnState and nav.isResearchScreen(r, anchors) then
            consecutiveRecoveryBounces = 0
            r.resetStagnation()
            tracker.resetStreak()
            return maybeYield(r, "research_screen_handoff")
        end

        -- Priority 3b4: Wave 56.75 (Ops Wave 40 / ISS-0733aebd / hsqsl#78) — Alliance Tech (`联盟科技`, both 20:9 & 16:9/720p)
        -- opened via quest scroll + tutorial hands (`quest_scroll_icon -> hud_btn_alliance -> btn_alliance_tech_tile`).
        -- NEVER stall 2 idle rounds + 2 recovery bounces on `alliance_tech_screen_header_16x9`!
        --   - When `alliance.tech_donate` or `alliance_pipeline` is cooling/disabled: exit immediately via `<` and yield
        --     `alliance_tech_cooldown_yield` (persisting durable `guide` backoff!).
        --   - When `alliance.tech_donate` is eligible: hand off cleanly to `autoloop_hub` (`alliance_tech_handoff`)
        --     so `alliance_resume` evaluates & executes safe right-blue resource donations!
        if nav.isAllianceTechScreen(r, anchors) then
            consecutiveRecoveryBounces = 0
            r.resetStagnation()
            tracker.resetStreak()
            tracker.noActionRounds = 0
            local techPolicyDisabled = false
            if type(r.getModulePolicy) == "function" then
                local mp = r.getModulePolicy("alliance.tech_donate")
                if type(mp) == "table" and mp.enabled == false then
                    techPolicyDisabled = true
                end
            end
            local techCooling = techPolicyDisabled
                or isPolicyCooldownActive(r, "alliance.tech_donate")
                or isPolicyCooldownActive(r, "alliance_pipeline")
            r.trace("guide_alliance_tech_detected", {
                cooling = techCooling,
                disabled = techPolicyDisabled,
            })
            if returnState then
                if techCooling then
                    if anchors.btn_top_left_back_arrow then
                        r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 650 })
                    else
                        r.key("back", { afterMs = delay + 650 })
                    end
                    return maybeYield(r, "alliance_tech_cooldown_yield")
                end
                return maybeYield(r, "alliance_tech_handoff")
            end
            if anchors.btn_top_left_back_arrow then
                r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 650 })
            else
                r.key("back", { afterMs = delay + 650 })
            end
            return
        end

        -- Priority 3c: Survivor shortage modal with waiting survivors outside gate -> Go-To welcome them
        px, py, m = r.find("modal_survivor_arrival_goto", { quiet = true })
        if px then
            if not (tracker.isSameSpot("modal_survivor_arrival_goto", px, py) and tracker.streak >= 2) then
                consecutiveRecoveryBounces = 0
                r.trace("recovery", { reason = "shortage_goto_survivor_arrival" })
                tracker.tapMatch(r, anchors, "modal_survivor_arrival_goto", px, py, m, delay + 450)
                return
            end
        end

        -- Priority 3d/3e: Shared Hero module (free recruit OR strictly owned key recruit + red-dot level-up)
        -- ISS-a49eeee5 fix: if `follow_guide` lands on `英雄招募` with no free/key recruit CTA available,
        -- cleanly back out via `<` AND yield with guide cooldown so `quest_scroll_icon` never loops period-2!
        if modHero.tryFreeOrKeyRecruit(r, tracker, anchors, 2) then
            consecutiveRecoveryBounces = 0
            return
        end
        if modHero.isOnRecruitScreen(r, anchors) then
            tracker.guidePendingKeyConfirm = false
            r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 })
            r.trace("guide_recruit_no_free_key", { keyRecruits = tracker.guideKeyRecruits or 0 })
            if returnState then
                return maybeYield(r, "recruit_no_free_key")
            end
            return
        end
        if modHero.tryLevelUpRedDot(r, tracker, anchors) then
            consecutiveRecoveryBounces = 0
            return
        end

        -- Priority 3f (Wave 56.133 / Ops Wave 98 / mumu3:ISS-0089af36): Hero List or Hero Detail opened via
        -- `quest_scroll_icon -> tutorial_hand_dl` (e.g. `Upgrade a Hero to Lv. 5`, `Recruit a Hero`, `Ascend a Hero`)!
        -- In autoloop mode (`returnState`):
        --   - Allowed: DO NOT close Heroes! Hand off cleanly (`hero_screen_handoff`) so `autoloop_hub` immediately
        --     dispatches `hero_resume` (`sHeroEnter -> sList / sDetail`) with 0 recovery bounces!
        --   - Deferred (hero disabled or recently empty after guide handoff): exit ONCE via `<` and yield
        --     `hero_screen_deferred` (clean backoff, 0 `guide_recovery_bounce_yield`!).
        if returnState and not nav.isOnCityOrWorldHud(r, anchors)
            and (modHero.isOnHeroList(r, anchors) or modHero.isOnHeroDetail(r, anchors)) then
            local deferHero, deferReason = false, nil
            if type(opts.shouldDeferHeroScreen) == "function" then
                deferHero, deferReason = opts.shouldDeferHeroScreen(r)
            end
            local screenTag = modHero.isOnHeroList(r, anchors) and "list" or "detail"
            consecutiveRecoveryBounces = 0
            tracker._guideAwaitingTransition = false
            tracker._guideCloudSettleTicks = 0
            clearQuestPanState()
            r.resetStagnation()
            tracker.resetStreak()
            tracker.noActionRounds = 0
            if deferHero then
                if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "guide_hero_deferred_exit" }) then
                    r.key("back", { afterMs = delay + 650 })
                end
                r.trace("guide_hero_screen_deferred", {
                    screen = screenTag,
                    reason = deferReason or "hero_disabled",
                })
                return maybeYield(r, "hero_screen_deferred")
            end
            r.trace("guide_hero_screen_handoff", { screen = screenTag })
            return maybeYield(r, "hero_screen_handoff")
        end

        -- Priority 4: Building sheet bottom CTA (Build / Upgrade) — strictly guarded against Team Setup (`小队设置`), Exploration Hub, & Hero screens!
        -- Wave 56.95 (Ops Wave 60 / mumu2 cd7c): Require `btn_top_left_back_arrow` for `btn_hero_recruit_entry`
        -- (Hero List ALWAYS has `<`; half-screen construction sheets like `建造仓库` NEVER have `<`), so centered blue
        -- `建造 00:00:01` (`btn_build_bottom_v2`) is NEVER blocked by a `btn_hero_recruit_entry` false hit!
        local onTeamSetup = (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
            or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
        local onExploreOrHero = (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
            or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
            or (anchors.btn_explore_battle and r.exists("btn_explore_battle", { quiet = true }))
            or (anchors.btn_explore_battle_universal and r.exists("btn_explore_battle_universal", { quiet = true }))
            or (anchors.btn_explore_battle_boss_universal and r.exists("btn_explore_battle_boss_universal", { quiet = true }))
            or modHero.isOnHeroList(r, anchors)
            or modHero.isOnHeroDetail(r, anchors)
        if not onTeamSetup and not onExploreOrHero then
            for _, buildAnchor in ipairs({ "btn_build_bottom", "btn_upgrade_bottom_blue", "btn_build_bottom_v2", "btn_upgrade_bottom" }) do
                if anchors[buildAnchor] then
                    px, py, m = r.find(buildAnchor, { quiet = true })
                    if px and not (tracker.isSameSpot(buildAnchor, px, py) and tracker.streak >= 3) then
                        local isFirstTapOnSheet = not tracker.isSameSpot(buildAnchor, px, py)
                        consecutiveRecoveryBounces = 0
                        tracker._guideAwaitingTransition = false
                        tracker._guideCloudSettleTicks = 0
                        tracker.tapMatch(r, anchors, buildAnchor, px, py, m, delay + 350)
                        if isFirstTapOnSheet then
                            tracker._pendingUpgradeConfirm = true
                            tracker._guideBuildProgressInVisit = true
                            if summary then
                                summary.cityUpgradesStarted = (summary.cityUpgradesStarted or 0) + 1
                            end
                            r.trace("guide_building_upgrade_tap", {
                                anchor = buildAnchor,
                                count = summary and summary.cityUpgradesStarted or 1,
                            })
                        end
                        return
                    end
                end
            end
        end

        -- Priority 4b: Building drawer header Upgrade CTA (furniture 100%)
        -- Wave 55.4 (ISS-14d80017) + Wave 56.8 (ISS-ae02827f): strictly gate on a Building Furniture Drawer
        -- (`building_tab_furniture_active`/`inactive`) and NOT `btn_furnace_sheet_back` so `btn_building_header_upgrade`
        -- NEVER false-matches the top-right `返回` button on the `大熔炉` Upgrade Requirements sheet!
        local onAnyFurnitureDrawer = inFurnitureDrawer
            or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
        if onAnyFurnitureDrawer then
            tracker.cameraCenteredOnFurnace = false
            tracker._guideAwaitingTransition = false
            tracker._guideCloudSettleTicks = 0
        end
        local onFurnaceSheetBack = not onAnyFurnitureDrawer and (
            (anchors.btn_furnace_sheet_back and r.exists("btn_furnace_sheet_back", { quiet = true }))
            or (anchors.btn_furnace_sheet_back_720p and r.exists("btn_furnace_sheet_back_720p", { quiet = true }))
        )
        local headerUpgradeAnchor = nil
        px, py, m = nil, nil, nil
        if onAnyFurnitureDrawer and not onFurnaceSheetBack then
            if anchors.btn_building_header_upgrade_universal then
                px, py, m = r.find("btn_building_header_upgrade_universal", { quiet = true })
                if px then
                    headerUpgradeAnchor = "btn_building_header_upgrade_universal"
                end
            end
            if not px and anchors.btn_building_header_upgrade then
                px, py, m = r.find("btn_building_header_upgrade", { quiet = true })
                if px then
                    headerUpgradeAnchor = "btn_building_header_upgrade"
                end
            end
        end
        if px and headerUpgradeAnchor then
            -- Wave 56.28 (ISS-cfa309af) + Wave 56.126 (Ops Wave 91) + Wave 56.127 (Ops Wave 92): On slow 720p
            -- (`mumu2`/`mumu3`), tapping header blue `Upgrade`/`升级` takes ~1.5-2.2s to animate open the upgrade
            -- requirements sheet. Absorb up to 2 settle ticks per tap (exempt from `guideRounds` budget!) AND allow
            -- 2 actual taps before declaring `header_upgrade_busy_yield`.
            if headerUpgradeTries >= 1 and headerUpgradeSettleTicks < 2 then
                headerUpgradeSettleTicks = headerUpgradeSettleTicks + 1
                if returnState and guideRounds > 0 then
                    guideRounds = guideRounds - 1
                end
                r.heartbeat("building_header_upgrade_settle")
                r.sleep(650)
                return
            end
            if headerUpgradeTries >= 2 then
                headerUpgradeTries = 0
                headerUpgradeSettleTicks = 0
                if returnState then
                    if type(onYield) ~= "function" then
                        markGuideConstructionBusyOnce(r)
                    end
                    r.resetStagnation()
                    return maybeYield(r, "header_upgrade_busy_yield")
                end
                markGuideConstructionBusyOnce(r)
                r.resetStagnation()
                waitExiting = false
                waitExitTicks = 0
                speedupTried = false
                tracker.inSpeedupModal = false
                return "wait_construction"
            end
            if not (tracker.isSameSpot(headerUpgradeAnchor, px, py) and tracker.streak >= 3) then
                centerTapTries = 0
                headerUpgradeTries = headerUpgradeTries + 1
                headerUpgradeSettleTicks = 0
                tracker._furnSpotX = nil
                tracker._furnSpotY = nil
                tracker._furnSpotStreak = 0
                r.trace("guide_building_header_upgrade_tap", {
                    anchor = headerUpgradeAnchor,
                    attempt = headerUpgradeTries,
                })
                tracker.tapMatch(r, anchors, headerUpgradeAnchor, px, py, m, delay + 950)
                return
            end
        elseif not onAnyFurnitureDrawer then
            headerUpgradeSettleTicks = 0
        end

        -- Priority 4b2: Wave 56.1/56.2 (ISS-5467389f / ISS-38f358e9) — Busy Barracks training-in-progress exit!
        -- When Barracks is actively training (`barracks_training_progress_bar`, or `barracks_screen_marker` without
        -- `btn_troop_train_blue`, or right after closing empty `士兵训练加速`), exit via `btn_top_left_back_arrow`
        -- and yield `troop_training_busy`!
        local onBusyBarracks = (anchors.barracks_training_progress_bar
                and r.exists("barracks_training_progress_bar", { quiet = true }))
            or (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true })
                and not (anchors.btn_troop_train_blue and r.exists("btn_troop_train_blue", { quiet = true })))
            or (tracker.troopTrainingBusy == true and anchors.btn_top_left_back_arrow
                and r.exists("btn_top_left_back_arrow", { quiet = true }))
        if onBusyBarracks then
            tracker.troopTrainingBusy = false
            if anchors.btn_top_left_back_arrow then
                r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 })
            end
            r.resetStagnation()
            if returnState then
                return maybeYield(r, "troop_training_busy")
            end
            return
        end

        -- Priority 4c: Lv.7->Lv.25 Furnace & Building prerequisite upgrade chain + zero-diamond Barracks training
        local marchesBeforeGuideStep = summary and (summary.worldMarchesSent or 0) or 0
        local upgradesBeforeGuideStep = summary and (summary.cityUpgradesStarted or 0) or 0
        if modCityOps.tryCityUpgradeStep(r, tracker, anchors, summary) then
            if tracker._lastCityOpsSettle then
                tracker._lastCityOpsSettle = false
                if returnState and guideRounds > 0 then
                    guideRounds = guideRounds - 1
                end
                return
            end
            tracker._guideAwaitingTransition = false
            tracker._guideCloudSettleTicks = 0
            if summary and (summary.cityUpgradesStarted or 0) > upgradesBeforeGuideStep then
                tracker._guideBuildProgressInVisit = true
            end
            if (summary and (summary.worldMarchesSent or 0) > marchesBeforeGuideStep)
                or tracker.worldMarchDispatched == true then
                tracker._guideWorldMarchSent = true
                tracker.worldMarchDispatched = false
                nav.persistDelete(r, "gather_queue_full_streak")
                nav.persistDelete(r, "intel_march_queue_full_streak")
            end
            if tracker.lastCityOpsAction == "radial_training_busy" then
                -- Wave 56.100 (Ops Wave 65 / mumu2_20261209_171117_ff8f): Centered busy barracks radial dismissed via
                -- top snow -> immediately yield `troop_training_busy` (`B`) instead of idling into `no_action_yield` (`D`)!
                tracker.resetStreak()
                tracker.noActionRounds = 0
                r.resetStagnation()
                if returnState then
                    return maybeYield(r, "troop_training_busy")
                end
                return
            end
            if tracker.lastCityOpsAction == "radial_speedup_busy" then
                -- Wave 56.96 (Ops Wave 61 / ISS-5a85aa0f mumu1_20261209_124730_bab1): Centered building radial showed
                -- `加速` (`btn_building_radial_speedup`) while `speedup.build` is policy-denied/exhausted -> building
                -- is already actively upgrading! Record construction busy cooldown and immediately yield cleanly!
                tracker.resetStreak()
                tracker.noActionRounds = 0
                r.resetStagnation()
                if returnState then
                    if type(onYield) ~= "function" then
                        markGuideConstructionBusyOnce(r)
                    end
                    return maybeYield(r, "construction_background_yield")
                end
                markGuideConstructionBusyOnce(r)
                return "wait_construction"
            end
            if tracker.lastCityOpsAction == "get_more_close_empty" then
                tracker._guideBuildProgressInVisit = false
                r.resetStagnation()
                r.trace("guide_resource_shortage", { source = "get_more_close_empty" })
                if returnState then
                    return maybeYield(r, "resource_shortage_refill")
                end
                return
            end
            if tracker.lastCityOpsAction == "blocked" then
                tracker.resetStreak()
                tracker.noActionRounds = 0
                r.resetStagnation()
                if returnState then
                    return maybeYield(r, "march_deploy_confirm_blocked")
                end
                return
            end
            if tracker.lastCityOpsAction == "progress" then
                consecutiveRecoveryBounces = 0
                tracker._furnaceSheetSettleRound = nil
            end
            return
        end

        -- Wave 56.41 (ISS-2ff4ea8f): If `btn_modal_upgrade_blue` is still visible after `streak >= 2` (unresponsive
        -- upgrade modal — e.g. Builder 1 busy), dismiss it cleanly right away via `modal_upgrade_close_x` instead of
        -- idling 6 rounds into `no_action_yield`!
        if anchors.btn_modal_upgrade_blue then
            local umx, umy = r.find("btn_modal_upgrade_blue", { quiet = true })
            if umx and tracker.isSameSpot("btn_modal_upgrade_blue", umx, umy) and tracker.streak >= 2 then
                local wasPending = tracker._pendingUpgradeConfirm == true
                tracker._pendingUpgradeConfirm = false
                if wasPending then
                    tracker._guideBuildProgressInVisit = false
                    if summary and (summary.cityUpgradesStarted or 0) > 0 then
                        summary.cityUpgradesStarted = summary.cityUpgradesStarted - 1
                    end
                end
                if anchors.modal_upgrade_close_x
                    and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 650 }) then
                    r.trace("guide_unresponsive_upgrade_modal_close", { via = "modal_upgrade_close_x", busy = wasPending })
                else
                    r.key("back", { afterMs = delay + 650 })
                    r.trace("guide_unresponsive_upgrade_modal_close", { via = "key_back", busy = wasPending })
                end
                if wasPending then
                    markGuideConstructionBusyOnce(r)
                end
                tracker.resetStreak()
                tracker.noActionRounds = 0
                r.resetStagnation()
                if returnState then
                    return maybeYield(r, "upgrade_modal_no_action_yield")
                end
                return
            end
        end

        -- ISS-849ae9cd fix: World Search drawer persisted after bounded search taps -> escalate dismiss cleanly
        -- (top map tap -> Android Back -> return City / yield) with ZERO period-3 bounce!
        if tracker.worldSearchStuck then
            local hasSearchOverlay = (anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true }))
                or (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))
            if not hasSearchOverlay then
                tracker.worldSearchStuck = false
                tracker.worldSearchTapCount = 0
                tracker.worldOverlayDismissTries = 0
            elseif (tracker.worldOverlayDismissTries or 0) >= 3 then
                tracker.worldSearchStuck = false
                tracker.worldSearchTapCount = 0
                tracker.worldOverlayDismissTries = 0
                if returnState then
                    return maybeYield(r, "world_search_blocked")
                end
                r.key("back", { afterMs = delay + 450 })
                return
            else
                if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                    return
                end
            end
        end

        -- Priority 4d: Bare World Map (after march deploy / no active hand, card, or search drawer) -> return cleanly to City
        -- Wave 56.41 + Wave 56.94 (ISS-5cd2fccb): Absorb up to 4 quiet settle ticks (`4 * 650ms = 2.6s`, exempt from
        -- `guideRounds` budget!) after `quest_scroll_icon`, World tutorial hand, or `world_beast_prereq_goto_blue` (`前往`)
        -- so MuMu finishes panning to Lv.4/Lv.5 beasts and popping the orange `攻击 10` card before returning to City!
        if anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }) then
            tracker._guideAwaitingTransition = false
            tracker._guideCloudSettleTicks = 0
            if tracker._guideAwaitingWorldCard and (tracker._guideWorldSettleTicks or 0) < 4 then
                tracker._guideWorldSettleTicks = (tracker._guideWorldSettleTicks or 0) + 1
                if returnState and guideRounds > 0 then
                    guideRounds = guideRounds - 1
                end
                r.heartbeat("guide_world_card_settle")
                r.sleep(650)
                return
            end
            tracker._guideAwaitingWorldCard = false
            tracker._guideWorldSettleTicks = 0
            if r.tapAnchor("hud_city_btn", { quiet = true, afterMs = delay + 1350 }) then
                local sentMarch = tracker._guideWorldMarchSent == true
                tracker._guideWorldMarchSent = false
                tracker._awaitingWorldReturnCloud = true
                tracker._worldReturnCloudSettleTicks = 0
                tracker.cameraCenteredOnFurnace = true
                tracker.worldSearchTapCount = 0
                tracker.worldSearchStuck = false
                tracker.worldOverlayDismissTries = 0
                tracker.resetStreak()
                tracker.noActionRounds = 0
                r.trace("guide_world_return_city", { sentMarch = sentMarch })
                if returnState then
                    return maybeYield(r, sentMarch and "world_march_returned_city" or "world_returned_city")
                end
                return
            end
        end

        -- Priority 5: Building interior furniture Upgrade / Build / Action / Next
        if tryFurnitureAction(r, inFurnitureDrawer) then
            consecutiveRecoveryBounces = 0
            return
        end

        -- Priority 5b: Building survivor tab unassigned (0/1) -> tap green '+' to assign idle survivor!
        local hasWorldBtn = anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true })
        if not hasWorldBtn and anchors.btn_survivor_assign_plus_green
            and r.exists("building_tab_furniture_inactive", { quiet = true }) then
            px, py, m = r.find("btn_survivor_assign_plus_green", { quiet = true })
            if px and not (tracker.isSameSpot("btn_survivor_assign_plus_green", px, py) and tracker.streak >= 3) then
                consecutiveRecoveryBounces = 0
                r.resetStagnation()
                r.trace("guide_assign_survivor", {})
                tracker.tapMatch(r, anchors, "btn_survivor_assign_plus_green", px, py, m, delay + 450)
                return
            end
        end

        -- Priority 6: Building survivor tab already assigned (1/1) -> exit drawer to city via safe snow (Gap #06)
        if not hasWorldBtn and r.exists("building_tab_furniture_inactive", { quiet = true })
            and r.exists("btn_survivor_assigned_minus", { quiet = true }) then
            r.trace("recovery", { reason = "exit_assigned_survivor_drawer" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            r.tap(640, 520, {
                attach = "top",
                label = "exit_building_drawer_top",
                afterMs = delay + 300,
            })
            return
        end

        -- Wave 56.19 (mumu2 QA 1ec9): Right after `btn_furnace_drawer_upgrade`, wait 1 quiet settle tick so
        -- slow 720p (`mumu2`) finishes rendering the Lv.6->7 Furnace Upgrade Sheet (allowing `btn_prereq_goto_blue_720p`
        -- to fire cleanly!) BEFORE falling through to `quest_scroll_icon`!
        local settleRound = tonumber(tracker._furnaceSheetSettleRound)
        if settleRound and (tracker.totalRounds or 0) <= settleRound + 1 then
            tracker._furnaceSheetSettleRound = nil
            r.heartbeat("furnace_sheet_settle")
            r.sleep(600)
            return
        end
        tracker._furnaceSheetSettleRound = nil

        -- Priority 7: Bottom-left quest tracker (scroll icon preferred; blue banner fallback)
        -- Wave 56.128 (Ops Wave 93 / mumu3:ISS-c3aea351):
        -- 1. When NOT on City HUD (`not hasWorldBtn`), reset City-HUD quest pan/stall counters cleanly.
        -- 2. After the 1st tap on `quest_scroll_icon` / `quest_tracker_banner` on City HUD, absorb up to 2 quiet
        --    camera-pan/drawer-open settle ticks (`guide_quest_pan_settle`, `850ms` each, exempt from `guideRounds`)
        --    so slow 720p emulators finish opening Cookhouse/building drawers on Tap 1 with ZERO repeat spam or
        --    premature `guide_centered_building` snow taps!
        -- 3. If still on City HUD after pan-settle + 2nd quest tap, probe centered building: Attempt 1 `(720, 1450)`
        --    (classic Sawmill/Barracks/Furnace center, preserving Wave 61/65 100%) and Attempt 2 `(720, 1060)`
        --    (zoomed-in upper-half Cookhouse `(360, 370)` @ 720p), then cleanly yield `quest_tracker_unresponsive_yield`
        --    BEFORE `gmRuntime` `stagnantWarnActions = 4` can fire `MID_CYCLE_STAGNATION`!
        if not hasWorldBtn then
            tracker._guideAwaitingQuestPan = false
            questPanSettleTicks = 0
            questHudStallTaps = 0
            centerTapTries = 0
        end
        px, py, m = r.find("quest_scroll_icon", { quiet = true })
        if px then
            if hasWorldBtn and tracker._guideAwaitingQuestPan and questPanSettleTicks < 2 then
                questPanSettleTicks = questPanSettleTicks + 1
                if returnState and guideRounds > 0 then
                    guideRounds = guideRounds - 1
                end
                r.heartbeat("guide_quest_pan_settle")
                r.sleep(850)
                return
            end
            tracker._guideAwaitingQuestPan = false

            if hasWorldBtn and centerTapTries >= 2 and questHudStallTaps >= 4 then
                r.trace("guide_quest_unresponsive_yield", {
                    stallTaps = questHudStallTaps,
                    centerTaps = centerTapTries,
                })
                r.resetStagnation()
                if returnState then
                    return maybeYield(r, "quest_tracker_unresponsive_yield")
                end
                questHudStallTaps = 0
                centerTapTries = 0
                return
            end

            local shouldTryCenteredTap = hasWorldBtn and (
                (tracker.isSameSpot("quest_scroll_icon", px, py) and tracker.streak >= 2 and centerTapTries == 0)
                or (centerTapTries == 1 and questHudStallTaps >= 3)
            )
            if shouldTryCenteredTap then
                centerTapTries = centerTapTries + 1
                questHudStallTaps = questHudStallTaps + 1
                local targetY = (centerTapTries == 1) and 1450 or 1060
                tracker.cameraCenteredOnFurnace = false
                tracker._guideAwaitingTransition = false
                tracker._guideCloudSettleTicks = 0
                tracker._guideAwaitingQuestPan = false
                tracker._guideAwaitingWorldCard = false
                tracker._guideWorldSettleTicks = 0
                r.trace("guide_centered_building_tap", {
                    streak = tracker.streak,
                    attempt = centerTapTries,
                    y = targetY,
                })
                tracker.resetStreak()
                tracker.noActionRounds = 0
                r.tap(720, targetY, {
                    attach = "center",
                    label = "guide_centered_building",
                    afterMs = delay + 750,
                })
                return
            end
            if not (tracker.isSameSpot("quest_scroll_icon", px, py) and tracker.streak >= 4) then
                local isFirstQuestTap = not tracker.isSameSpot("quest_scroll_icon", px, py)
                tracker.cameraCenteredOnFurnace = false
                tracker._guideAwaitingWorldCard = true
                tracker._guideWorldSettleTicks = 0
                tracker._guideAwaitingTransition = true
                tracker._guideCloudSettleTicks = 0
                tracker._guideAwaitingQuestPan = (isFirstQuestTap and hasWorldBtn) and true or false
                if isFirstQuestTap then
                    questPanSettleTicks = 0
                end
                if hasWorldBtn then
                    questHudStallTaps = questHudStallTaps + 1
                end
                tracker._guideMarchRatioChecked = false
                tracker._worldSearchPanSettleTicks = 0
                tracker._guideWorldMarchSent = false
                tracker.worldMarchDispatched = false
                tracker.pendingWorldBeastHunt = false
                tracker.tapMatch(r, anchors, "quest_scroll_icon", px, py, m, delay + 950)
                return
            end
        end

        px, py, m = r.find("quest_tracker_banner", { quiet = true })
        if px then
            if hasWorldBtn and tracker._guideAwaitingQuestPan and questPanSettleTicks < 2 then
                questPanSettleTicks = questPanSettleTicks + 1
                if returnState and guideRounds > 0 then
                    guideRounds = guideRounds - 1
                end
                r.heartbeat("guide_quest_pan_settle")
                r.sleep(850)
                return
            end
            tracker._guideAwaitingQuestPan = false
            if not (tracker.isSameSpot("quest_tracker_banner", px, py) and tracker.streak >= 3) then
                local isFirstBannerTap = not tracker.isSameSpot("quest_tracker_banner", px, py)
                tracker.cameraCenteredOnFurnace = false
                tracker._guideAwaitingWorldCard = true
                tracker._guideWorldSettleTicks = 0
                tracker._guideAwaitingTransition = true
                tracker._guideCloudSettleTicks = 0
                tracker._guideAwaitingQuestPan = (isFirstBannerTap and hasWorldBtn) and true or false
                if isFirstBannerTap then
                    questPanSettleTicks = 0
                end
                if hasWorldBtn then
                    questHudStallTaps = questHudStallTaps + 1
                end
                tracker._guideMarchRatioChecked = false
                tracker._worldSearchPanSettleTicks = 0
                tracker._guideWorldMarchSent = false
                tracker.worldMarchDispatched = false
                tracker.pendingWorldBeastHunt = false
                tracker.tapMatch(r, anchors, "quest_tracker_banner", px, py, m, delay + 950)
                return
            end
        end

        -- Wave 56.93 + Wave 56.94 + Wave 56.114 (Ops Wave 58–59 / Ops Wave 79 mumu1:ISS-f9f9ddb8): Absorb up to 6 quiet
        -- City->World cloud-transition settle ticks (`6 * 1000ms` + tick overhead ≈ `8–9s` real wall-clock, exempt from
        -- `guideRounds` budget!) right after tapping `quest_scroll_icon`/`quest_tracker_banner` when neither City/World
        -- HUD nor any full-screen subscreen (`btn_top_left_back_arrow`, e.g. Research/Alliance/Heroes) is visible!
        if tracker._guideAwaitingTransition then
            if nav.isOnCityOrWorldHud(r, anchors) or hasTopBackArrowGuide or onAnyFurnitureDrawer then
                tracker._guideAwaitingTransition = false
                tracker._guideCloudSettleTicks = 0
            elseif (tracker._guideCloudSettleTicks or 0) < 6 then
                tracker._guideCloudSettleTicks = (tracker._guideCloudSettleTicks or 0) + 1
                if returnState and guideRounds > 0 then
                    guideRounds = guideRounds - 1
                end
                r.heartbeat("guide_cloud_transition_settle")
                r.sleep(1000)
                return
            else
                tracker._guideAwaitingTransition = false
            end
        end

        -- Priority 8: Anti-stuck & safe sub-panel / building drawer exit recovery
        tracker.noActionRounds = tracker.noActionRounds + 1
        if returnState and tracker.noActionRounds >= 6 then
            return maybeYield(r, "no_action_yield")
        end
        if tracker.streak >= 3 or tracker.noActionRounds >= 2 then
            if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                local closeReason = tracker.lastBackOrCloseReason or "unknown"
                if closeReason == "close_speedup_modal" and tracker.lastBackOrCloseOutcome ~= "settle" then
                    if returnState then
                        if type(onYield) ~= "function" then
                            markGuideConstructionBusyOnce(r)
                        end
                        r.resetStagnation()
                        return maybeYield(r, "construction_busy_speedup_modal")
                    end
                    markGuideConstructionBusyOnce(r)
                    r.resetStagnation()
                    waitExiting = false
                    waitExitTicks = 0
                    speedupTried = false
                    tracker.inSpeedupModal = false
                    tracker.resetStreak()
                    tracker.noActionRounds = 0
                    tracker.waitTicks = 0
                    return "wait_construction"
                end
                if tracker.lastBackOrCloseOutcome == "settle" or closeReason == "dismiss_settle" then
                    return
                end
                consecutiveRecoveryBounces = consecutiveRecoveryBounces + 1
                if returnState and consecutiveRecoveryBounces >= 2 then
                    consecutiveRecoveryBounces = 0
                    r.resetStagnation()
                    local yieldReason = closeReason == "close_upgrade_modal"
                        and "upgrade_modal_no_action_yield"
                        or "guide_recovery_bounce_yield"
                    r.trace("guide_recovery_bounce_break", {
                        closeReason = closeReason,
                        yieldReason = yieldReason,
                    })
                    return maybeYield(r, yieldReason)
                end
                return
            end
        end

        -- Safe HUD nudge if in city but quest tracker missed (lifts above Global Chat bar once bottom nav unlocks)
        if tracker.noActionRounds >= 4 and nav.isInCity(r, anchors) then
            local hasChatBar = anchors and anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true })
            local nudgeY = hasChatBar and 2745 or 2885
            r.trace("recovery", { reason = "hud_quest_tracker_nudge", noAction = tracker.noActionRounds, y = nudgeY })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            r.tap(260, nudgeY, {
                attach = "bottom_left",
                label = "quest_tracker_nudge",
                afterMs = delay + 250,
            })
            return
        end
    end)

    -- Chapter Tasks modal handler: dismiss any reward celebration overlay FIRST, hand off Daily Missions modals cleanly,
    -- then claim completed Chapter Task rewards and dispatch next Go-To task.
    rt.state("chapter_tasks", function(r)
        -- Wave 56.28 (ISS-2ef953d6): Immediately escape if we are on a building furniture drawer (720p speech-bubble FP!)
        if (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
            or (anchors.building_tab_furniture_active_border and r.exists("building_tab_furniture_active_border", { quiet = true }))
            or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true })) then
            chapterMissTicks = 0
            tracker.resetStreak()
            r.trace("chapter_tasks_escape", { reason = "building_furniture_drawer_detected" })
            return "follow_guide"
        end

        -- Wave 56.13 (ISS-3f873082): ALWAYS check & dismiss `获得奖励` (`banner_chapter_reward`) or
        -- `点击任意位置退出` (`prompt_tap_to_exit`) BEFORE matching `btn_claim_green` / `btn_claim_all_green`!
        if anchors.banner_chapter_reward
            and r.tapAnchor("banner_chapter_reward", { quiet = true, afterMs = delay + 300 }) then
            chapterMissTicks = 0
            r.resetStagnation()
            tracker.resetStreak()
            r.trace("chapter_reward_banner_dismissed", { source = "chapter_tasks" })
            return
        end
        if not nav.isOnCityOrWorldHud(r, anchors)
            and not (anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }))
            and anchors.prompt_tap_to_exit
            and r.tapAnchor("prompt_tap_to_exit", { quiet = true, afterMs = delay + 300 }) then
            chapterMissTicks = 0
            r.resetStagnation()
            tracker.resetStreak()
            r.trace("chapter_reward_banner_dismissed", { source = "chapter_tasks_tap_exit" })
            return
        end

        local hasDailyTabActive = anchors.missions_tab_daily_active
            and r.exists("missions_tab_daily_active", { quiet = true }) or false
        local hasChapterTabActive = anchors.missions_tab_chapter_active
            and r.exists("missions_tab_chapter_active", { quiet = true }) or false
        local onMissionsModal = returnState
            and not (anchors.modal_wilderness_explore_close_x and r.exists("modal_wilderness_explore_close_x", { quiet = true }))
            and ((anchors.missions_header_daily and r.exists("missions_header_daily", { quiet = true }))
                or hasDailyTabActive)

        -- Wave 56.100 (Ops Wave 65 / mumu2_20261209_171117_ff8f R14-R19): Claim any visibly claimable Chapter reward
        -- BEFORE yielding `missions_modal_handoff` (when NOT on Daily tab), emitting `guide_chapter_claimed` (`S`),
        -- and still handing off Daily/Growth tabs via `missions_modal_handoff` once no chapter claim CTA remains!
        if not hasDailyTabActive then
            local px, py, m = r.find("btn_claim_all_green", { quiet = true })
            if px then
                if not (tracker.isSameSpot("btn_claim_all_green", px, py) and tracker.streak >= 3) then
                    chapterMissTicks = 0
                    r.resetStagnation()
                    tracker.speedupsExhausted = false
                    tracker.newSpeedupsHarvested = true
                    tracker._guideChapterClaimedInVisit = true
                    nav.persistDelete(r, "guide_quest_needs_explore_until_ts")
                    nav.persistDelete(r, "guide_quest_needs_builder_until_ts")
                    nav.persistDelete(r, "guide_construction_busy_until_ts")
                    r.trace("guide_chapter_claimed", {
                        anchor = "btn_claim_all_green",
                        chapterTab = hasChapterTabActive,
                    })
                    tracker.tapMatch(r, anchors, "btn_claim_all_green", px, py, m, delay + 350)
                    return
                end
            end

            px, py, m = r.find("btn_claim_green", { quiet = true })
            if px then
                if not (tracker.isSameSpot("btn_claim_green", px, py) and tracker.streak >= 4) then
                    chapterMissTicks = 0
                    r.resetStagnation()
                    tracker.speedupsExhausted = false
                    tracker.newSpeedupsHarvested = true
                    tracker._guideChapterClaimedInVisit = true
                    nav.persistDelete(r, "guide_quest_needs_explore_until_ts")
                    nav.persistDelete(r, "guide_quest_needs_builder_until_ts")
                    nav.persistDelete(r, "guide_construction_busy_until_ts")
                    r.trace("guide_chapter_claimed", {
                        anchor = "btn_claim_green",
                        chapterTab = hasChapterTabActive,
                    })
                    tracker.tapMatch(r, anchors, "btn_claim_green", px, py, m, delay)
                    return
                end
            end

            if hasChapterTabActive and anchors.btn_mission_claim_green then
                px, py, m = r.find("btn_mission_claim_green", { quiet = true })
                if px then
                    if not (tracker.isSameSpot("btn_mission_claim_green", px, py) and tracker.streak >= 4) then
                        chapterMissTicks = 0
                        r.resetStagnation()
                        tracker.speedupsExhausted = false
                        tracker.newSpeedupsHarvested = true
                        tracker._guideChapterClaimedInVisit = true
                        nav.persistDelete(r, "guide_quest_needs_explore_until_ts")
                        nav.persistDelete(r, "guide_quest_needs_builder_until_ts")
                        nav.persistDelete(r, "guide_construction_busy_until_ts")
                        r.trace("guide_chapter_claimed", {
                            anchor = "btn_mission_claim_green",
                            chapterTab = true,
                        })
                        tracker.tapMatch(r, anchors, "btn_mission_claim_green", px, py, m, delay)
                        return
                    end
                end
            end
        end

        if onMissionsModal then
            chapterMissTicks = 0
            tracker.resetStreak()
            return maybeYield(r, "missions_modal_handoff")
        end

        local px, py, m = r.find("btn_goto_blue", { quiet = true })
        if px then
            chapterMissTicks = 0
            tracker.tapMatch(r, anchors, "btn_goto_blue", px, py, m, delay + 450)
            tracker.resetStreak()
            return "follow_guide"
        end

        if r.exists("chapter_header_title", { quiet = true }) then
            if r.tapAnchor("chapter_dialog_close", { afterMs = delay }) then
                chapterMissTicks = 0
                tracker.resetStreak()
                if returnState then
                    return maybeYield(r, "chapter_closed")
                end
                return "follow_guide"
            end
            -- Wave 56.28 (ISS-2ef953d6): Bounded escape if `chapter_dialog_close` and all CTAs miss for >= 4 ticks
            -- (NEVER idle to `maxIdleRounds (18)` on a false-matched `chapter_header_title`!).
            chapterMissTicks = chapterMissTicks + 1
            if chapterMissTicks >= 4 then
                local ticks = chapterMissTicks
                chapterMissTicks = 0
                tracker.resetStreak()
                r.trace("chapter_tasks_escape", { reason = "no_close_or_cta", ticks = ticks })
                if returnState then
                    return maybeYield(r, "chapter_unresponsive")
                end
                return "follow_guide"
            end
            return
        end

        chapterMissTicks = 0
        tracker.resetStreak()
        return "follow_guide"
    end)

    -- Construction wait handler: zero diamond spend; waits cleanly via heartbeat until active timer completes.
    -- When invoked by autoloop (returnState set), backs cleanly all the way out to City HUD after 2 wait ticks
    -- so other city activities (exploration, troops, hero, daily) can run while long Lv.7+ builds tick in background.
    rt.state("wait_construction", function(r)
        if waitExiting then
            if nav.isInCity(r, anchors) or waitExitTicks >= 5 then
                waitExiting = false
                waitExitTicks = 0
                speedupTried = false
                tracker.inSpeedupModal = false
                tracker.waitTicks = 0
                return maybeYield(r, "construction_background_yield")
            end
            waitExitTicks = waitExitTicks + 1
            local handled = nav.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true })
            if not handled and (tracker.lastBackOrCloseReason == "construction_sheet_tutorial_policy_locked"
                or tracker.lastBackOrCloseReason == "construction_sheet_dismiss_exhausted") then
                waitExiting = false
                waitExitTicks = 0
                speedupTried = false
                tracker.inSpeedupModal = false
                tracker.waitTicks = 0
                r.resetStagnation()
                return maybeYield(r, tracker.lastBackOrCloseReason == "construction_sheet_tutorial_policy_locked"
                    and "construction_tutorial_policy_wait"
                    or "construction_background_yield")
            end
            return
        end

        -- If Construction Speedup modal (`建造加速`) is open, apply FREE speedup items ONLY (zero diamonds!)
        local hasSpeedupModal = (anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }))
            or (speedupTried and ((anchors.btn_speedup_use_blue and r.exists("btn_speedup_use_blue", { quiet = true }))
                or (anchors.btn_speedup_oneclick_blue and r.exists("btn_speedup_oneclick_blue", { quiet = true }))))
        if hasSpeedupModal then
            tracker.inSpeedupModal = true
            local wasExhausted = tracker.speedupsExhausted == true
            if modCityOps.tryCityUpgradeStep(r, tracker, anchors, summary) then
                if not tracker.speedupsExhausted or wasExhausted then
                    return
                end
            end
            -- No free speedup items remain -> mark construction busy once and back cleanly out to City HUD!
            markGuideConstructionBusyOnce(r)
            if returnState then
                waitExiting = true
                waitExitTicks = 1
                nav.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true })
                return
            end
            nav.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true })
            return
        end

        local inProgress = r.exists("btn_instant_finish_diamond_bottom", { quiet = true })
            or r.exists("icon_upgrade_cancel_red", { quiet = true })
            or (anchors.btn_furnace_speedup_left_half and r.exists("btn_furnace_speedup_left_half", { quiet = true }))
            or (anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }))
        if not inProgress then
            -- ISS-f7f64254 fix: when `speedupTried` opened the Speedup modal on top of the Furnace drawer
            -- (hiding `icon_upgrade_cancel_red` / `加速` underneath), NEVER falsely yield `construction_done`
            -- while still off City HUD! Mark construction busy once and cleanly exit modal + drawer to City HUD.
            if speedupTried and not nav.isInCity(r, anchors) then
                tracker.inSpeedupModal = true
                markGuideConstructionBusyOnce(r)
                if returnState then
                    waitExiting = true
                    waitExitTicks = 1
                    nav.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true })
                    return
                end
                speedupTried = false
                nav.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true })
                return
            end
            tracker.waitTicks = 0
            speedupTried = false
            tracker.inSpeedupModal = false
            tracker.resetStreak()
            if returnState then
                return maybeYield(r, "construction_done")
            end
            return "follow_guide"
        end

        -- Try FREE item speedup (`建造加速` -> `一键使用`/`使用`) at most once per visit if economy policy allows!
        -- Wave 56.137 (Ops Wave 102 / mumu3:ISS-c2dd3917): Also recognize forced `Construction Speedup` tutorial hand
        -- (`hasConstructionSpeedupTutorialHand`, pure-visual Tier-0 universal across EN/zh-Hans) so policy-denied
        -- `speedup.build` immediately marks busy & starts bounded dismissal on tick 1!
        if not speedupTried then
            local hasGuideSpeedupBtn = (anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }))
                or (anchors.btn_furnace_speedup_left_half and r.exists("btn_furnace_speedup_left_half", { quiet = true }))
            local hasSpeedupTutorialHand = nav.hasConstructionSpeedupTutorialHand(r, anchors)
            if hasGuideSpeedupBtn or hasSpeedupTutorialHand then
                local canSp, spReason, spMeta = r.canSpend("speedup.build", {
                    edgeId = "edge:speedup.build->building_upgrade",
                    context = "guide",
                })
                if not canSp then
                    speedupTried = true
                    tracker.speedupsExhausted = true
                    r.trace("economy_spend_blocked", {
                        item = "speedup.build",
                        edge = "edge:speedup.build->building_upgrade",
                        reason = spReason or "policy_denied",
                        hardForbidden = (spMeta and spMeta.hardForbidden == true) or false,
                        context = "guide",
                        anchor = hasGuideSpeedupBtn and "btn_furnace_speedup_bottom_right" or "tutorial_hand_speedup_cta",
                    })
                    r.trace("wait_construction_speedup_policy_skipped", {
                        reason = spReason or "policy_denied",
                        tutorialHand = hasSpeedupTutorialHand,
                    })
                    if returnState then
                        waitExiting = true
                        waitExitTicks = 1
                        markGuideConstructionBusyOnce(r)
                        local handled = nav.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true })
                        if not handled and tracker.lastBackOrCloseReason == "construction_sheet_tutorial_policy_locked" then
                            waitExiting = false
                            waitExitTicks = 0
                            speedupTried = false
                            tracker.inSpeedupModal = false
                            tracker.waitTicks = 0
                            r.resetStagnation()
                            return maybeYield(r, "construction_tutorial_policy_wait")
                        end
                        return
                    end
                elseif hasGuideSpeedupBtn
                    and ((anchors.btn_furnace_speedup_bottom_right and r.tapAnchor("btn_furnace_speedup_bottom_right", { quiet = true, afterMs = delay + 550 }))
                        or (anchors.btn_furnace_speedup_left_half and r.tapAnchor("btn_furnace_speedup_left_half", { quiet = true, afterMs = delay + 550 }))) then
                    speedupTried = true
                    tracker.inSpeedupModal = true
                    tracker.resetStreak()
                    r.trace("wait_construction_try_free_speedup", {})
                    return
                end
            end
        end

        tracker.waitTicks = tracker.waitTicks + 1
        if returnState and tracker.waitTicks >= 2 then
            waitExiting = true
            waitExitTicks = 1
            markGuideConstructionBusyOnce(r)
            nav.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true })
            return
        end
        local sleepMs = tracker.waitTicks <= 4 and 3000 or 6000
        r.heartbeat("wait_construction")
        r.trace("wait_construction", { waitTicks = tracker.waitTicks, sleepMs = sleepMs })
        r.sleep(sleepMs)
    end)

    return "follow_guide"
end

-- Wave 56.75 (Ops Wave 40 / ISS-0733aebd / hsqsl#78): Solo test driver for `soloModule == "guide"`
-- (ZERO effect on normal 24/7 autoloop when `soloModule == nil`!).
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local sp = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS or {}
    if type(sp.seedCooldowns) == "table" and type(rt.markModuleCondition) == "function" then
        for modKey, cdSec in pairs(sp.seedCooldowns) do
            rt.markModuleCondition(modKey, "seeded", { cooldownSec = tonumber(cdSec) or 0 })
        end
    end
    local sDone = "guide_solo_done"
    local lastYieldReason = "none"
    M.register(rt, tracker, anchors, {
        returnState = sDone,
        budgetRounds = tonumber(sp.guideBudgetRounds) or 12,
        onYield = function(_r, reason)
            lastYieldReason = tostring(reason or "yield")
        end,
    })
    rt.state(sDone, function(r)
        r.trace("guide_solo_done", { reason = lastYieldReason })
        r.succeed("guide_solo_complete:reason=" .. tostring(lastYieldReason))
    end)
    return "follow_guide"
end

return M
