-- whiteout/mod_arena.lua
-- Reusable Exploration Arena (`探险竞技场` / `万国远征竞技场`) Daily Free Challenge FSM for Whiteout Survival (com.gof.global).
-- Wave 56.42 (Ops Wave 7B P5 Wave 1 / ISS-e08d9c03): Strictly ZERO-SPEND & ZERO-DIAMOND daily Arena flow:
--   <prefix>_enter -> <prefix>_hub -> <prefix>_pick -> <prefix>_combat -> <prefix>_exit
-- P0 HARD GUARDS:
--   1. NEVER taps `BtnShop` (`top_right @[1300,276..415]`), even when red-dotted!
--   2. NEVER taps `FreeGroup/Button` (`+` buy attempts) or paid Refresh (`BtnClickNub` / `BtnClick`).
--   3. Self-gates entry strictly on Left Quick-Queue Drawer Tab 3 (`日常`) `quick_queue_arena_icon` +
--      `quick_queue_arena_go_red` (red dot disappears when `0/5` exhausted or Arena locked -> immediate >=6h cooldown!).
--   4. Bounds each visit to `maxBattles` (default `2`) so Arena never starves core F25 pillars.

local nav = require("whiteout.common_nav")

local M = {}

function M.registerArenaFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "arena"
    local nextState = opts.nextState
    local summary = opts.summary
    local maxBattles = tonumber(opts.maxBattles) or 2
    local onDailyDone = opts.onDailyDone
    local onLocked = opts.onLocked
    local onEmptyVisit = opts.onEmptyVisit
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sHub = prefix .. "_hub"
    local sPick = prefix .. "_pick"
    local sCombat = prefix .. "_combat"
    local sExit = prefix .. "_exit"

    local st = {
        enterTicks = 0,
        dailyTabTapped = false,
        dailyTabWaitTicks = 0,
        dailyScanTicks = 0,
        hubTicks = 0,
        pickTicks = 0,
        combatTicks = 0,
        exitTicks = 0,
        challengeTaps = 0,
        battlesThisVisit = 0,
        quickDeployed = false,
        settingDefense = false,
        inCombatCritical = false,
        dailyDone = false,
        locked = false,
        exitReason = nil,
    }

    local function enterCombatCritical(r)
        if not st.inCombatCritical and r and type(r.beginCritical) == "function" then
            st.inCombatCritical = true
            r.beginCritical("arena_combat")
        end
    end

    local function leaveCombatCritical(r)
        if st.inCombatCritical and r and type(r.endCritical) == "function" then
            st.inCombatCritical = false
            r.endCritical("arena_combat")
        end
    end

    local function resetFlow(r)
        leaveCombatCritical(r)
        st.enterTicks = 0
        st.dailyTabTapped = false
        st.dailyTabWaitTicks = 0
        st.dailyScanTicks = 0
        st.hubTicks = 0
        st.pickTicks = 0
        st.combatTicks = 0
        st.exitTicks = 0
        st.challengeTaps = 0
        st.battlesThisVisit = 0
        st.quickDeployed = false
        st.settingDefense = false
        st.inCombatCritical = false
        st.dailyDone = false
        st.locked = false
        st.exitReason = nil
    end

    local function finish(r, reason)
        local finalReason = reason or st.exitReason or "arena_complete"
        local battles = st.battlesThisVisit
        local wasDailyDone = st.dailyDone or finalReason == "daily_done"
        local wasLocked = st.locked or finalReason == "arena_locked"
        resetFlow(r)
        tracker.inArenaFlow = false
        tracker.arenaQuickDeployed = false
        tracker.arenaDefenseSaveTapped = false
        tracker.resetStreak()
        r.trace("arena_done", {
            reason = finalReason,
            battles = battles,
            dailyDone = wasDailyDone,
            locked = wasLocked,
        })
        if wasLocked and type(onLocked) == "function" then
            onLocked(r, finalReason)
        elseif wasDailyDone and type(onDailyDone) == "function" then
            onDailyDone(r, finalReason)
        elseif battles == 0 and type(onEmptyVisit) == "function" then
            onEmptyVisit(r, finalReason)
        end
        if nextState then
            return nextState
        end
        r.succeed("arena_complete")
    end

    local function dismissDiamondBuyGuard(r, source)
        if not (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true })) then
            return false
        end
        if not nav.dismissModalCloseX(r, tracker, anchors, "modal_close_x_mid", {
            reason = "arena_dismiss_diamond_modal",
            afterMs = delay + 750,
        }) and not (anchors.modal_upgrade_close_x and nav.dismissModalCloseX(r, tracker, anchors, "modal_upgrade_close_x", {
            reason = "arena_dismiss_diamond_modal",
            afterMs = delay + 750,
        })) then
            r.key("back", { afterMs = delay + 750 })
        end
        st.dailyDone = true
        st.exitReason = "daily_done"
        r.trace("arena_daily_done", { source = source or "diamond_buy_guard", battles = st.battlesThisVisit })
        return true
    end

    local function tapQuickQueueDailyTab(r)
        local tabAnchor = nil
        if anchors.quick_queue_tab_city_active and r.exists("quick_queue_tab_city_active", { quiet = true }) then
            tabAnchor = "quick_queue_tab_city_active"
        elseif anchors.quick_queue_tab_city_inactive and r.exists("quick_queue_tab_city_inactive", { quiet = true }) then
            tabAnchor = "quick_queue_tab_city_inactive"
        end
        if tabAnchor then
            local px, py, m = r.find(tabAnchor, { quiet = true })
            if px then
                local sx, sy = r.getScale()
                if m and m.scaleX and m.scaleY then
                    sx, sy = m.scaleX, m.scaleY
                end
                r.tap(px + 580 * sx, py + 25 * sy, {
                    raw = true,
                    label = "quick_queue_tab_daily",
                    afterMs = delay + 450,
                })
                return true
            end
        end
        r.tap(735, 920, { attach = "left", label = "quick_queue_tab_daily_fixed", afterMs = delay + 450 })
        return true
    end

    rt.state(sEnter, function(r)
        tracker.inArenaFlow = true

        if nav.isArenaScreen(r, anchors)
            or (anchors.modal_arena_list_header and r.exists("modal_arena_list_header", { quiet = true })) then
            st.enterTicks = 0
            st.hubTicks = 0
            return sHub
        end

        if (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
            or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
            or (anchors.arena_slg_formation_marker and r.exists("arena_slg_formation_marker", { quiet = true })) then
            st.enterTicks = 0
            st.pickTicks = 0
            return sPick
        end

        if nav.isQuickQueueOpen(r, anchors) then
            local onDailyTab = anchors.quick_queue_tab_daily_active
                and r.exists("quick_queue_tab_daily_active", { quiet = true })
            if onDailyTab then
                local hasArenaIcon = anchors.quick_queue_arena_icon
                    and r.exists("quick_queue_arena_icon", { quiet = true })
                local hasArenaGoRed = anchors.quick_queue_arena_go_red
                    and r.exists("quick_queue_arena_go_red", { quiet = true })
                if hasArenaIcon and hasArenaGoRed then
                    if r.tapAnchor("quick_queue_arena_go_red", { quiet = true, afterMs = delay + 950 }) then
                        _G.GM_ARENA_EVER_UNLOCKED = true
                        st.enterTicks = 0
                        st.hubTicks = 0
                        r.resetStagnation()
                        r.trace("arena_enter_qq_daily", {})
                        return sHub
                    end
                elseif hasArenaIcon then
                    -- Arena row visible without red dot -> 0/5 free daily attempts left!
                    _G.GM_ARENA_EVER_UNLOCKED = true
                    st.dailyDone = true
                    st.exitReason = "daily_done"
                    r.trace("arena_daily_done", { source = "qq_daily_no_red_dot" })
                    nav.closeQuickQueue(r, anchors, delay + 350)
                    st.exitTicks = 0
                    return sExit
                else
                    st.dailyScanTicks = st.dailyScanTicks + 1
                    if st.dailyScanTicks < 2 then
                        r.sleep(350)
                        return
                    end
                    if _G.GM_ARENA_EVER_UNLOCKED == true then
                        st.dailyDone = true
                        st.exitReason = "daily_done"
                        r.trace("arena_daily_done", { source = "qq_daily_hidden" })
                    else
                        st.locked = true
                        st.exitReason = "arena_locked"
                        r.trace("arena_locked", { source = "qq_daily_absent" })
                    end
                    nav.closeQuickQueue(r, anchors, delay + 350)
                    st.exitTicks = 0
                    return sExit
                end
            else
                if st.dailyTabTapped then
                    st.dailyTabWaitTicks = st.dailyTabWaitTicks + 1
                    if st.dailyTabWaitTicks >= 2 then
                        st.locked = true
                        st.exitReason = "arena_locked"
                        r.trace("arena_locked", { source = "qq_daily_tab_unavailable" })
                        nav.closeQuickQueue(r, anchors, delay + 350)
                        st.exitTicks = 0
                        return sExit
                    end
                    r.sleep(350)
                    return
                end
                tapQuickQueueDailyTab(r)
                st.dailyTabTapped = true
                st.dailyTabWaitTicks = 0
                r.resetStagnation()
                r.trace("arena_qq_tap_daily_tab", {})
                return
            end
        end

        if nav.isInCity(r, anchors) then
            if nav.hasQuickQueueTab(r, anchors) then
                if nav.openQuickQueue(r, anchors, delay + 550) then
                    st.enterTicks = 0
                    st.dailyTabTapped = false
                    st.dailyTabWaitTicks = 0
                    r.resetStagnation()
                    r.trace("arena_open_qq", {})
                    return
                end
            else
                st.locked = true
                st.exitReason = "arena_locked"
                r.trace("arena_locked", { source = "no_quick_queue" })
                return finish(r, "arena_locked")
            end
        end

        st.enterTicks = st.enterTicks + 1
        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end
        if st.enterTicks >= 4 then
            return finish(r, "enter_timeout")
        end
    end)

    rt.state(sHub, function(r)
        tracker.inArenaFlow = true

        -- 0. P0 ZERO-SPEND GUARD: immediately abort & lock >=6h if a diamond-buy attempts modal ever appears!
        if dismissDiamondBuyGuard(r, "hub_diamond_guard") then
            st.exitTicks = 0
            return sExit
        end

        -- 1. First-visit Bahiti intro dialogue over ArenaMainPanel -> advance safely via bottom-right arrow
        if nav.isArenaScreen(r, anchors)
            and anchors.dialogue_next_arrow and r.tapAnchor("dialogue_next_arrow", { quiet = true, afterMs = delay + 350 }) then
            st.hubTicks = 0
            r.resetStagnation()
            r.trace("arena_intro_dialogue_skip", {})
            return
        end

        -- 2. Dismiss lingering Arena Victory/Defeat result popup cleanly
        if anchors.arena_result_vs_badge and r.exists("arena_result_vs_badge", { quiet = true }) then
            r.tap(720, 3085, { attach = "bottom", label = "arena_result_exit", afterMs = delay + 650 })
            st.hubTicks = 0
            r.resetStagnation()
            r.trace("arena_battle_done", { source = "hub_result_dismiss", battles = st.battlesThisVisit })
            if st.battlesThisVisit >= maxBattles then
                st.exitReason = "battles_complete"
                st.exitTicks = 0
                return sExit
            end
            return
        end

        -- 3. Inside `ui_panel_arena_arenachallengepopuppanel` (`挑战列表`):
        --    STRICTLY ZERO-SPEND: NEVER tap `FreeGroup/Button` (`+` buy) or Refresh (`BtnClick`/`BtnClickNub`)!
        if anchors.modal_arena_list_header and r.exists("modal_arena_list_header", { quiet = true }) then
            _G.GM_ARENA_EVER_UNLOCKED = true
            st.challengeTaps = 0
            if st.battlesThisVisit >= maxBattles then
                if anchors.modal_upgrade_close_x then
                    nav.dismissModalCloseX(r, tracker, anchors, "modal_upgrade_close_x", {
                        reason = "arena_close_challenge_list",
                        afterMs = delay + 600,
                    })
                else
                    r.key("back", { afterMs = delay + 600 })
                end
                st.exitReason = "battles_complete"
                st.exitTicks = 0
                return sExit
            end

            -- Prefer bottom Row 5 weakest opponent (`btn_arena_fight_swords_row5` unoccluded left+center beside KM widget,
            -- then legacy `btn_arena_fight_swords`), falling back to Row 4 (`btn_arena_fight_swords_row4`).
            local swordAnchor = nil
            local px, py, m = nil, nil, nil
            for _, cand in ipairs({ "btn_arena_fight_swords_row5", "btn_arena_fight_swords", "btn_arena_fight_swords_row4" }) do
                if anchors[cand] then
                    px, py, m = r.find(cand, { quiet = true })
                    if px then
                        swordAnchor = cand
                        break
                    end
                end
            end
            if px and swordAnchor and not (tracker.isSameSpot(swordAnchor, px, py) and tracker.streak >= 2) then
                st.settingDefense = false
                st.quickDeployed = false
                st.pickTicks = 0
                st.hubTicks = 0
                tracker.tapMatch(r, anchors, swordAnchor, px, py, m, delay + 800)
                r.resetStagnation()
                r.trace("arena_pick_opponent", {
                    battle = st.battlesThisVisit + 1,
                    anchor = swordAnchor,
                })
                return sPick
            end

            st.hubTicks = st.hubTicks + 1
            if st.hubTicks >= 2 then
                if anchors.modal_upgrade_close_x then
                    nav.dismissModalCloseX(r, tracker, anchors, "modal_upgrade_close_x", {
                        reason = "arena_close_challenge_list_empty",
                        afterMs = delay + 600,
                    })
                else
                    r.key("back", { afterMs = delay + 600 })
                end
                st.exitReason = st.battlesThisVisit > 0 and "battles_complete" or "opponent_not_found"
                st.exitTicks = 0
                return sExit
            end
            r.sleep(350)
            return
        end

        -- 4. Already on `ui_panel_arena_arenapickpanel` or `ui_panel_arena_arenaslgformationallocationpopuppanel` -> `sPick`
        if (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
            or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
            or (anchors.arena_slg_formation_marker and r.exists("arena_slg_formation_marker", { quiet = true })) then
            st.pickTicks = 0
            return sPick
        end

        -- 5. Inside `ui_panel_arena_arenamainpanel`:
        --    P0 HARD GUARD: NEVER tap top-right `BtnShop` (or neighboring `BtnReward` preview)!
        if nav.isArenaScreen(r, anchors) then
            _G.GM_ARENA_EVER_UNLOCKED = true
            if st.battlesThisVisit >= maxBattles then
                st.exitReason = "battles_complete"
                st.exitTicks = 0
                return sExit
            end

            -- Handle first-visit Defense Squad forced tutorial hand safely (`allowBottomRight = true` for `BtnDefense`)
            if nav.tryTapSubscreenTutorialHand(r, tracker, anchors, { allowBottomRight = true }) then
                st.settingDefense = true
                st.quickDeployed = false
                st.hubTicks = 0
                r.resetStagnation()
                r.trace("arena_defense_tutorial_tap", {})
                return sPick
            end

            if anchors.btn_arena_challenge_blue and st.challengeTaps < 2 then
                local px, py, m = r.find("btn_arena_challenge_blue", { quiet = true })
                if px and not (tracker.isSameSpot("btn_arena_challenge_blue", px, py) and tracker.streak >= 2) then
                    st.challengeTaps = st.challengeTaps + 1
                    st.hubTicks = 0
                    tracker.tapMatch(r, anchors, "btn_arena_challenge_blue", px, py, m, delay + 750)
                    r.resetStagnation()
                    r.trace("arena_challenge_open", { battle = st.battlesThisVisit + 1 })
                    return
                end
            end

            st.hubTicks = st.hubTicks + 1
            if st.hubTicks >= 3 or st.challengeTaps >= 2 then
                st.exitReason = st.battlesThisVisit > 0 and "battles_complete" or "challenge_unavailable"
                st.exitTicks = 0
                return sExit
            end
            r.sleep(350)
            return
        end

        if nav.isInCity(r, anchors) then
            return finish(r, st.battlesThisVisit > 0 and "battles_complete" or "returned_to_city")
        end

        st.hubTicks = st.hubTicks + 1
        if st.hubTicks >= 5 then
            st.exitReason = st.exitReason or "hub_timeout"
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sPick, function(r)
        tracker.inArenaFlow = true

        if dismissDiamondBuyGuard(r, "pick_diamond_guard") then
            st.exitTicks = 0
            return sExit
        end

        if anchors.arena_result_vs_badge and r.exists("arena_result_vs_badge", { quiet = true }) then
            return sCombat
        end

        if (anchors.explore_combat_pause_btn and r.exists("explore_combat_pause_btn", { quiet = true }))
            or (anchors.explore_combat_auto_btn and r.exists("explore_combat_auto_btn", { quiet = true })) then
            enterCombatCritical(r)
            st.combatTicks = 0
            return sCombat
        end

        -- Path A: Cross-state SLG Expedition Arena (`万国远征竞技场` -> `进攻阵容配置` / `ui_panel_arena_arenaslgformationallocationpopuppanel`).
        -- Squad is auto-populated; tap bottom-right bright blue `开始战斗` (`btn_arena_slg_fight_blue`, strictly gated on `arena_slg_formation_marker`!),
        -- or tap `平均配置` (`arena_slg_formation_marker`) once if `开始战斗` is greyed/unequalized.
        local onSlgFormation = anchors.arena_slg_formation_marker
            and r.exists("arena_slg_formation_marker", { quiet = true })
        if onSlgFormation then
            if anchors.btn_arena_slg_fight_blue
                and r.tapAnchor("btn_arena_slg_fight_blue", { quiet = true, afterMs = delay + 1400 }) then
                st.quickDeployed = false
                st.pickTicks = 0
                r.resetStagnation()
                if st.settingDefense then
                    st.settingDefense = false
                    st.hubTicks = 0
                    r.trace("arena_defense_saved", { via = "btn_arena_slg_fight_blue" })
                    return sHub
                end
                st.battlesThisVisit = st.battlesThisVisit + 1
                if summary then
                    summary.arenaBattles = (summary.arenaBattles or 0) + 1
                end
                st.combatTicks = 0
                st.challengeTaps = 0
                enterCombatCritical(r)
                r.trace("arena_battle_start", {
                    battle = st.battlesThisVisit,
                    total = summary and summary.arenaBattles or st.battlesThisVisit,
                    mode = "slg_formation",
                })
                return sCombat
            elseif not st.quickDeployed
                and r.tapAnchor("arena_slg_formation_marker", { quiet = true, afterMs = delay + 450 }) then
                st.quickDeployed = true
                st.pickTicks = 0
                r.resetStagnation()
                r.trace("arena_quick_deploy", { mode = "slg_equalize", defense = st.settingDefense })
                return
            end
        end

        -- Path B: Local Exploration Arena (`探险竞技场` -> `ui_panel_arena_arenapickpanel`, 5-hero `一键上阵` + green `战斗`).
        local hasQuickDeploy = anchors.btn_explore_quick_deploy
            and r.exists("btn_explore_quick_deploy", { quiet = true })
        local hasFightStart = anchors.btn_explore_fight_start
            and r.exists("btn_explore_fight_start", { quiet = true })

        if not st.quickDeployed and hasQuickDeploy
            and r.tapAnchor("btn_explore_quick_deploy", { quiet = true, afterMs = delay + 450 }) then
            st.quickDeployed = true
            st.pickTicks = 0
            r.resetStagnation()
            r.trace("arena_quick_deploy", { defense = st.settingDefense })
            return
        end

        if hasFightStart and r.tapAnchor("btn_explore_fight_start", { quiet = true, afterMs = delay + 1400 }) then
            st.quickDeployed = false
            st.pickTicks = 0
            r.resetStagnation()
            if st.settingDefense then
                st.settingDefense = false
                st.hubTicks = 0
                r.trace("arena_defense_saved", { via = "btn_explore_fight_start" })
                return sHub
            end
            st.battlesThisVisit = st.battlesThisVisit + 1
            if summary then
                summary.arenaBattles = (summary.arenaBattles or 0) + 1
            end
            st.combatTicks = 0
            st.challengeTaps = 0
            enterCombatCritical(r)
            r.trace("arena_battle_start", {
                battle = st.battlesThisVisit,
                total = summary and summary.arenaBattles or st.battlesThisVisit,
                mode = "hero_pick",
            })
            return sCombat
        end

        if st.settingDefense and st.quickDeployed and hasQuickDeploy then
            st.settingDefense = false
            st.quickDeployed = false
            st.pickTicks = 0
            st.hubTicks = 0
            r.resetStagnation()
            r.trace("arena_defense_saved", { via = "arena_pick_btn_save" })
            r.tap(1055, 3037, { attach = "bottom_right", label = "arena_defense_save_confirm", afterMs = delay + 750 })
            return sHub
        end

        if nav.isArenaScreen(r, anchors)
            or (anchors.modal_arena_list_header and r.exists("modal_arena_list_header", { quiet = true })) then
            st.hubTicks = 0
            return sHub
        end

        if nav.isInCity(r, anchors) then
            return finish(r, st.battlesThisVisit > 0 and "battles_complete" or "returned_to_city")
        end

        st.pickTicks = st.pickTicks + 1
        if st.pickTicks >= 5 then
            st.exitReason = "pick_timeout"
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sCombat, function(r)
        tracker.inArenaFlow = true

        if anchors.arena_result_vs_badge and r.exists("arena_result_vs_badge", { quiet = true }) then
            leaveCombatCritical(r)
            r.tap(720, 3085, { attach = "bottom", label = "arena_result_exit", afterMs = delay + 650 })
            st.combatTicks = 0
            st.hubTicks = 0
            st.quickDeployed = false
            r.resetStagnation()
            r.trace("arena_battle_done", {
                battle = st.battlesThisVisit,
                total = summary and summary.arenaBattles or st.battlesThisVisit,
            })
            if st.battlesThisVisit >= maxBattles then
                st.exitReason = "battles_complete"
                st.exitTicks = 0
                return sExit
            end
            return sHub
        end

        if nav.isArenaScreen(r, anchors)
            or (anchors.modal_arena_list_header and r.exists("modal_arena_list_header", { quiet = true })) then
            leaveCombatCritical(r)
            st.combatTicks = 0
            st.hubTicks = 0
            st.quickDeployed = false
            r.trace("arena_battle_done", {
                battle = st.battlesThisVisit,
                source = "returned_to_hub",
                total = summary and summary.arenaBattles or st.battlesThisVisit,
            })
            if st.battlesThisVisit >= maxBattles then
                st.exitReason = "battles_complete"
                st.exitTicks = 0
                return sExit
            end
            return sHub
        end

        if nav.isInCity(r, anchors) then
            leaveCombatCritical(r)
            return finish(r, st.battlesThisVisit > 0 and "battles_complete" or "returned_to_city")
        end

        if st.combatTicks < 24 then
            st.combatTicks = st.combatTicks + 1
            r.heartbeat("arena_combat")
            r.sleep(1500)
            return
        end

        leaveCombatCritical(r)
        r.trace("arena_combat_timeout", { combatTicks = st.combatTicks, battles = st.battlesThisVisit })
        st.exitReason = "combat_timeout"
        st.exitTicks = 0
        return sExit
    end)

    rt.state(sExit, function(r)
        leaveCombatCritical(r)

        if nav.isInCity(r, anchors) then
            return finish(r, st.exitReason or "exited_to_city")
        end

        if anchors.arena_result_vs_badge and r.exists("arena_result_vs_badge", { quiet = true }) then
            r.tap(720, 3085, { attach = "bottom", label = "arena_result_exit", afterMs = delay + 550 })
            st.exitTicks = 0
            r.resetStagnation()
            return
        end

        if anchors.modal_arena_list_header and r.exists("modal_arena_list_header", { quiet = true }) then
            if anchors.modal_upgrade_close_x and nav.dismissModalCloseX(r, tracker, anchors, "modal_upgrade_close_x", {
                reason = "arena_close_challenge_list",
                afterMs = delay + 600,
            }) then
                st.exitTicks = 0
                return
            end
            r.key("back", { afterMs = delay + 600 })
            st.exitTicks = 0
            return
        end

        if nav.isQuickQueueOpen(r, anchors) then
            nav.closeQuickQueue(r, anchors, delay + 400)
            st.exitTicks = 0
            return
        end

        if nav.isArenaScreen(r, anchors)
            and anchors.btn_top_left_back_arrow
            and nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "exit_arena_back_arrow", verifiedBackArrow = true }) then
            st.exitTicks = 0
            r.resetStagnation()
            return
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end

        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 6 then
            return finish(r, st.exitReason or "exit_timeout")
        end
    end)

    return sEnter, sHub
end

return M
