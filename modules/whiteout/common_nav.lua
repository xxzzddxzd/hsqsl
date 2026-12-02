-- whiteout/common_nav.lua
-- Shared random-account self-orientation, anti-stuck tracking, zero-diamond global interrupts,
-- and universal back/dismiss navigation for all Whiteout Survival (com.gof.global) functional skills.

local M = {}

function M.createTracker(opts)
    opts = opts or {}
    local tracker = {
        lastName = "",
        lastX = -1,
        lastY = -1,
        streak = 0,
        noActionRounds = 0,
        dialogueStreak = 0,
        waitTicks = 0,
        orientAttempts = 0,
        totalRounds = 0,
        actionDelayMs = tonumber(opts.actionDelayMs) or 650,
    }

    function tracker.resetStreak()
        tracker.lastName = ""
        tracker.lastX = -1
        tracker.lastY = -1
        tracker.streak = 0
    end

    function tracker.isSameSpot(name, px, py)
        return tracker.lastName == name
            and math.abs(px - tracker.lastX) <= 32
            and math.abs(py - tracker.lastY) <= 32
    end

    function tracker.recordTap(name, px, py)
        if tracker.isSameSpot(name, px, py) then
            tracker.streak = tracker.streak + 1
        else
            tracker.lastName = name
            tracker.lastX = px
            tracker.lastY = py
            tracker.streak = 1
        end
        tracker.noActionRounds = 0
    end

    function tracker.tapMatch(r, anchors, name, px, py, match, afterMs)
        local spec = anchors and anchors[name]
        local sx, sy = r.getScale()
        if match and match.scaleX and match.scaleY then
            sx, sy = match.scaleX, match.scaleY
        end
        local ox = (spec and spec.tapOffset and spec.tapOffset[1]) or 0
        local oy = (spec and spec.tapOffset and spec.tapOffset[2]) or 0
        tracker.recordTap(name, px, py)
        return r.tap(px + ox * sx, py + oy * sy, {
            raw = true,
            label = name,
            afterMs = afterMs or tracker.actionDelayMs,
        })
    end

    return tracker
end

-- Install lightweight fixed-zone global interrupts shared by every functional skill.
-- Strictly zero-diamond-spend: automatically closes diamond instant-finish confirmation modals.
function M.installGlobalInterrupts(rt, tracker, opts)
    opts = opts or {}
    local delay = tracker.actionDelayMs

    rt.onInterrupt(function(r)
        tracker.totalRounds = (tracker.totalRounds or 0) + 1
        -- ISS-38a0d3b8: Customer Support WebView (`< 客服支持` + green `AI支持 ON` toggle) -> exit via Android Back (fallback `<` tap)!
        if opts.anchors and opts.anchors.webview_customer_support_top
            and r.exists("webview_customer_support_top", { quiet = true }) then
            tracker.webviewBackCount = (tracker.webviewBackCount or 0) + 1
            if tracker.webviewBackCount % 2 == 1 then
                r.key("back", { afterMs = delay + 600 })
                r.trace("recovery", { reason = "dismiss_customer_support_webview_back", attempt = tracker.webviewBackCount })
            else
                r.tapAnchor("webview_customer_support_top", { quiet = true, afterMs = delay + 600 })
                r.trace("recovery", { reason = "dismiss_customer_support_webview_tap", attempt = tracker.webviewBackCount })
            end
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        else
            tracker.webviewBackCount = 0
        end
        -- ISS-38a0d3b8 + Wave 38 VIP FP fix: Network disconnect modal (`无网络`: LEFT `联系客服` vs RIGHT `重新连接`) -> ALWAYS tap RIGHT `重新连接`!
        -- Real disconnect modal dims the whole screen and NEVER shows a bright `btn_top_left_back_arrow` (VIP/sub-screens do!).
        local hasTopBackArrow = opts.anchors and opts.anchors.btn_top_left_back_arrow
            and r.exists("btn_top_left_back_arrow", { quiet = true })
        if not hasTopBackArrow and opts.anchors and opts.anchors.modal_network_reconnect_right
            and r.tapAnchor("modal_network_reconnect_right", { quiet = true, afterMs = delay + 1200 }) then
            r.trace("recovery", { reason = "tap_network_reconnect_right" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        -- ISS-dac5d40c P0 ZERO-SPEND SAFETY GUARD: First Top-Up Cash Promo (`首次充值赠送 / 立即充值`) ->
        -- IMMEDIATELY dismiss via top-right white `X` (`modal_first_topup_close_x` or top-right fallback), NEVER touching bottom `立即充值`!
        if opts.anchors and ((opts.anchors.modal_first_topup_close_x and r.exists("modal_first_topup_close_x", { quiet = true }))
            or (opts.anchors.modal_first_topup_banner and r.exists("modal_first_topup_banner", { quiet = true }))) then
            if opts.anchors.modal_first_topup_close_x
                and r.tapAnchor("modal_first_topup_close_x", { quiet = true, afterMs = delay + 400 }) then
                r.trace("recovery", { reason = "dismiss_first_topup_modal_x" })
            else
                r.tap(1268, 146, { attach = "top_right", label = "modal_first_topup_close_x_fallback", afterMs = delay + 400 })
                r.trace("recovery", { reason = "dismiss_first_topup_modal_fallback_x" })
            end
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        -- Wave 54 P0 ZERO-SPEND SAFETY GUARD: Universal Milestone Cash-Pack Promo (`13级不灭曙光礼包` / `超越传说礼包` / F10->F25 `US$...` popups) ->
        -- IMMEDIATELY dismiss by tapping ONLY the matched top-right white `X` (`tapMatch` with tapOffset={0,0}),
        -- NEVER touching the card body or bottom yellow `US$...` purchase button!
        if opts.anchors and opts.anchors.modal_milestone_pack_close_x then
            local mpx, mpy, mpm = r.find("modal_milestone_pack_close_x", { quiet = true })
            if mpx then
                tracker.tapMatch(r, opts.anchors, "modal_milestone_pack_close_x", mpx, mpy, mpm, delay + 400)
                r.trace("recovery", { reason = "dismiss_milestone_cash_pack", x = mpx, y = mpy })
                tracker.resetStreak()
                tracker.noActionRounds = 0
                tracker.dialogueStreak = 0
                return true
            end
        end
        -- ISS-MUMU2-04 P0 ZERO-SPEND SAFETY GUARD: Cash Shop (`储值中心`) detected -> IMMEDIATELY escape via `<` back arrow!
        if opts.anchors and opts.anchors.modal_cash_shop_header
            and r.exists("modal_cash_shop_header", { quiet = true }) then
            if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 450 }) then
                r.trace("recovery", { reason = "escape_cash_shop_back_arrow" })
            else
                r.key("back", { afterMs = delay + 450 })
                r.trace("recovery", { reason = "escape_cash_shop_key_back" })
            end
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        local inChapterTasks = opts.anchors and (
            (opts.anchors.chapter_header_title and r.exists("chapter_header_title", { quiet = true }))
            or (opts.anchors.btn_claim_green and r.exists("btn_claim_green", { quiet = true }))
            or (opts.anchors.btn_claim_all_green and r.exists("btn_claim_all_green", { quiet = true }))
            or (opts.anchors.btn_goto_blue and r.exists("btn_goto_blue", { quiet = true }))
        )
        -- ISS-MUMU2-01 + Wave 56.11 guard: story cutscenes (`跳过 ⏭`) and dialogue boxes NEVER coexist with City/World HUD,
        -- top `hud_temp_badge`, or Furnace/Building drawers (prevents `btn_skip` FP at `(581,102)` on 720p Furnace Upgrade Sheet!).
        local hasBottomNavHud = opts.anchors and (
            (opts.anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
            or (opts.anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }))
            or (opts.anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true }))
            or (opts.anchors.hud_btn_hero and r.exists("hud_btn_hero", { quiet = true }))
        )
        local hasTempOrFurnaceUi = opts.anchors and (
            (opts.anchors.hud_temp_badge and r.exists("hud_temp_badge", { quiet = true }))
            or (opts.anchors.hud_temp_badge_frost and r.exists("hud_temp_badge_frost", { quiet = true }))
            or (opts.anchors.btn_furnace_drawer_upgrade and r.exists("btn_furnace_drawer_upgrade", { quiet = true }))
            or (opts.anchors.btn_furnace_sheet_back and r.exists("btn_furnace_sheet_back", { quiet = true }))
            or (opts.anchors.btn_building_header_upgrade and r.exists("btn_building_header_upgrade", { quiet = true }))
            or (opts.anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
        )
        -- Wave 54 (Gap #11) + Wave 56.11: Story dialogue skip (`跳过 ⏭`) never coexists with `<` back arrow, HUD, or Furnace/Building sheets.
        if not inChapterTasks and not hasTopBackArrow and not hasBottomNavHud and not hasTempOrFurnaceUi
            and (r.tapAnchor("btn_skip", { afterMs = delay })
                or r.tapAnchor("btn_skip_snow", { afterMs = delay })
                or (opts.anchors and opts.anchors.btn_skip_day and r.tapAnchor("btn_skip_day", { quiet = true, afterMs = delay }))) then
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if not hasBottomNavHud and not M.isInCity(r, opts.anchors) and r.exists("dialogue_next_arrow", { quiet = true }) then
            if tracker.dialogueStreak < 2 then
                tracker.dialogueStreak = tracker.dialogueStreak + 1
                if r.tapAnchor("dialogue_next_arrow", { quiet = true, afterMs = math.floor(delay * 0.7) }) then
                    tracker.resetStreak()
                    tracker.noActionRounds = 0
                    return true
                end
            else
                -- Yield one tick so forced dialogue CTAs / tutorial hands are never starved
                tracker.dialogueStreak = 0
            end
        else
            tracker.dialogueStreak = 0
        end
        -- Strictly zero-diamond guard: dismiss `雇佣队列` (2nd builder paid/1000-diamond offer) immediately!
        -- Wave 54 (Gap #13): Real `雇佣队列` is a dimmed overlay modal and NEVER coexists with `<` back arrow or Regular Events (`常规活动`).
        local onRegularEvents = opts.anchors and opts.anchors.events_regular_screen_header
            and r.exists("events_regular_screen_header", { quiet = true })
        if not hasTopBackArrow and not onRegularEvents and opts.anchors and opts.anchors.modal_hire_builder_queue
            and r.tapAnchor("modal_hire_builder_queue", { quiet = true, afterMs = delay + 300 }) then
            r.trace("recovery", { reason = "dismiss_hire_builder_queue_modal" })
            tracker.builderQueueFull = true
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        -- Strictly zero-spend guard: dismiss `行军队列` (march queue full / paid extra queue offer) immediately!
        -- ISS-9e170137 guard: march queue modals only appear on World Map, NEVER on City HUD or during forced tutorial hands!
        local onCityOrTutorial = opts.anchors and (
            (opts.anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
            or (opts.anchors.tutorial_hand_dl and r.exists("tutorial_hand_dl", { quiet = true }))
            or (opts.anchors.tutorial_hand_dr and r.exists("tutorial_hand_dr", { quiet = true }))
            or (opts.anchors.tutorial_hand_down and r.exists("tutorial_hand_down", { quiet = true }))
            or (opts.anchors.tutorial_hand_ul and r.exists("tutorial_hand_ul", { quiet = true }))
        )
        if not onCityOrTutorial and opts.anchors and opts.anchors.modal_march_queue_full_header
            and r.tapAnchor("modal_march_queue_full_header", { quiet = true, afterMs = delay + 300 }) then
            r.trace("recovery", { reason = "dismiss_march_queue_full_modal" })
            tracker.marchQueueFull = true
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        -- Wave 41 (mumu_20261130_210339_6f22): Exploration Defeat (`失败`) modal -> ALWAYS tap centered `返回城镇`
        -- BEFORE tutorial-hand preemption / `prompt_tap_to_exit` and signal long exploration cooldown!
        if opts.anchors and opts.anchors.explore_battle_defeat_banner
            and r.tapAnchor("explore_battle_defeat_banner", { quiet = true, afterMs = delay + 750 }) then
            r.trace("explore_battle_defeat", { source = "global_interrupt" })
            r.trace("recovery", { reason = "dismiss_explore_defeat_return_city" })
            tracker.exploreDefeated = true
            tracker.inExploreCombat = false
            tracker.exploreDefeatRound = tracker.totalRounds or 0
            local targetUntil = os.time() + 300
            if (tonumber(_G.GM_EXPLORE_DEFEAT_UNTIL_TS) or 0) < targetUntil then
                _G.GM_EXPLORE_DEFEAT_UNTIL_TS = targetUntil
            end
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        local inCheckin = opts.anchors and opts.anchors.checkin_7day_banner
            and r.exists("checkin_7day_banner", { quiet = true })
        local inSubscreen = opts.anchors and (
            M.isVipScreen(r, opts.anchors)
            or M.isBagScreen(r, opts.anchors)
            or (opts.anchors.modal_bag_res_limit_warn and r.exists("modal_bag_res_limit_warn", { quiet = true }))
            or (opts.anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }))
            or (opts.anchors.research_screen_marker and r.exists("research_screen_marker", { quiet = true }))
            or (opts.anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
            or (opts.anchors.arena_screen_header and r.exists("arena_screen_header", { quiet = true }))
            or (opts.anchors.modal_arena_list_header and r.exists("modal_arena_list_header", { quiet = true }))
            or (opts.anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
            or (opts.anchors.btn_hero_recruit_entry and r.exists("btn_hero_recruit_entry", { quiet = true }))
            or (opts.anchors.btn_hero_recruit_entry_right and r.exists("btn_hero_recruit_entry_right", { quiet = true }))
            or (opts.anchors.hero_card_recruitable_green and r.exists("hero_card_recruitable_green", { quiet = true }))
            or (opts.anchors.hero_starup_screen_header and r.exists("hero_starup_screen_header", { quiet = true }))
            or (opts.anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
            or (opts.anchors.alliance_join_screen_marker and r.exists("alliance_join_screen_marker", { quiet = true }))
            or (opts.anchors.btn_alliance_help_tile and r.exists("btn_alliance_help_tile", { quiet = true }))
            or (opts.anchors.alliance_help_screen_header and r.exists("alliance_help_screen_header", { quiet = true }))
            or (opts.anchors.alliance_chest_screen_header and r.exists("alliance_chest_screen_header", { quiet = true }))
            or M.isAllianceTechScreen(r, opts.anchors)
            or (opts.anchors.alliance_shop_screen_header and r.exists("alliance_shop_screen_header", { quiet = true }))
            or (opts.anchors.alliance_shop_confirm_header and r.exists("alliance_shop_confirm_header", { quiet = true }))
            or (opts.anchors.events_regular_screen_header and r.exists("events_regular_screen_header", { quiet = true }))
            or (opts.anchors.harvest_feast_screen_header and r.exists("harvest_feast_screen_header", { quiet = true }))
            or (opts.anchors.login_gifts_free_header and r.exists("login_gifts_free_header", { quiet = true }))
            or (opts.anchors.btn_alliance_tech_donate_blue and r.exists("btn_alliance_tech_donate_blue", { quiet = true }))
            or M.isIntelScreen(r, opts.anchors)
            or (opts.anchors.btn_intel_goto_view_blue and r.exists("btn_intel_goto_view_blue", { quiet = true }))
            or (opts.anchors.chief_orders_screen_marker and r.exists("chief_orders_screen_marker", { quiet = true }))
            or (opts.anchors.chief_order_rush_build_detail and r.exists("chief_order_rush_build_detail", { quiet = true }))
            or (opts.anchors.chief_order_instant_prod_detail and r.exists("chief_order_instant_prod_detail", { quiet = true }))
            or (opts.anchors.chief_order_festivities_detail and r.exists("chief_order_festivities_detail", { quiet = true }))
            or (opts.anchors.chief_order_efficient_work_detail and r.exists("chief_order_efficient_work_detail", { quiet = true }))
        )
        -- ISS-a9fe9409 / ISS-00039397 guard: Furnace & Building sheets/drawers never host generic centered confirm dialogs
        -- or dimmed tap-to-exit overlays (prevents btn_confirm_blue / prompt_tap_to_exit FP on bottom-right Upgrade/Speedup).
        local onHeroDetail = opts.anchors and opts.anchors.hero_detail_tab_attr
            and r.exists("hero_detail_tab_attr", { quiet = true })
        if onHeroDetail then
            inSubscreen = true
        end
        local onBuildingSheet = not hasBottomNavHud and not onHeroDetail and opts.anchors and (
            (opts.anchors.btn_furnace_sheet_back and r.exists("btn_furnace_sheet_back", { quiet = true }))
            or (opts.anchors.btn_panel_back and r.exists("btn_panel_back", { quiet = true }))
            or (opts.anchors.btn_panel_back_short and r.exists("btn_panel_back_short", { quiet = true }))
            or (opts.anchors.btn_prereq_goto_blue and r.exists("btn_prereq_goto_blue", { quiet = true }))
            or (opts.anchors.btn_furnace_drawer_upgrade and r.exists("btn_furnace_drawer_upgrade", { quiet = true }))
            or (opts.anchors.btn_building_header_upgrade and r.exists("btn_building_header_upgrade", { quiet = true }))
            or (opts.anchors.btn_build_bottom and r.exists("btn_build_bottom", { quiet = true }))
            or (opts.anchors.btn_build_bottom_v2 and r.exists("btn_build_bottom_v2", { quiet = true }))
            or (opts.anchors.btn_upgrade_bottom and r.exists("btn_upgrade_bottom", { quiet = true }))
            or (opts.anchors.btn_upgrade_bottom_right_blue and r.exists("btn_upgrade_bottom_right_blue", { quiet = true }))
            or (opts.anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }))
            or (opts.anchors.btn_furnace_speedup_left_half and r.exists("btn_furnace_speedup_left_half", { quiet = true }))
            or (opts.anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
            or (opts.anchors.icon_upgrade_cancel_red and r.exists("icon_upgrade_cancel_red", { quiet = true }))
            or (opts.anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }))
            or (opts.anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
            or (opts.anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
        )
        if not inCheckin and not inSubscreen and not onHeroDetail and not onBuildingSheet
            and r.tapAnchor("btn_confirm_green", { afterMs = delay }) then
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if not inSubscreen and not onHeroDetail and not onBuildingSheet
            and r.tapAnchor("btn_confirm_blue", { afterMs = delay }) then
            if tracker.inExploreCombat then
                tracker.inExploreCombat = false
                tracker.exploreDefeated = true
                tracker.exploreDefeatRound = tracker.totalRounds or 0
                local targetUntil = os.time() + 300
                if (tonumber(_G.GM_EXPLORE_DEFEAT_UNTIL_TS) or 0) < targetUntil then
                    _G.GM_EXPLORE_DEFEAT_UNTIL_TS = targetUntil
                end
                r.trace("explore_battle_defeat", { source = "global_interrupt_confirm_blue" })
            end
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        -- Wave 55.1 (ISS-825a96b7 / ISS-9df3e7c5): `btn_welcome_survivors_blue` is strictly a City-HUD welcome popup
        -- and MUST NEVER fire inside Hero Detail (where it false-hit blue `升级` on 720p), subscreens, or Building Sheets!
        if not inSubscreen and not onHeroDetail and not onBuildingSheet
            and r.tapAnchor("btn_welcome_survivors_blue", { afterMs = delay + 250 }) then
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if r.exists("btn_diamond_instant_yellow", { quiet = true }) then
            if r.tapAnchor("modal_close_x_mid", { quiet = true, afterMs = delay }) then
                r.trace("recovery", { reason = "dismiss_diamond_confirm_modal" })
                tracker.resetStreak()
                tracker.noActionRounds = 0
                tracker.dialogueStreak = 0
                return true
            end
        end
        -- ISS-MUMU2-02 guard: `banner_chapter_reward` is a centered full-screen celebration overlay and
        -- must never false-hit inside subscreens, Hero Detail, Building Sheets, or `野外探索` / high-X preview modals.
        local hasHighModalX = opts.anchors and opts.anchors.modal_wilderness_explore_close_x
            and r.exists("modal_wilderness_explore_close_x", { quiet = true })
        if not inSubscreen and not onHeroDetail and not onBuildingSheet and not hasHighModalX
            and r.tapAnchor("banner_chapter_reward", { afterMs = delay + 250 }) then
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        -- ISS-00039397 guard: a real dimmed `点击任意位置退出` overlay dims the entire screen and
        -- NEVER coexists with bright City/World HUD, `<` back arrow, or active Furnace/Building sheets
        -- (whose disabled gray `升级 00:01:00` button sits at bottom center).
        if not inSubscreen and not hasBottomNavHud and not hasTopBackArrow and not onBuildingSheet then
            local ptx, pty, ptm = r.find("prompt_tap_to_exit", { quiet = true })
            if ptx then
                tracker.tapMatch(r, opts.anchors, "prompt_tap_to_exit", ptx, pty, ptm, delay + 250)
                tracker.resetStreak()
                tracker.noActionRounds = 0
                tracker.dialogueStreak = 0
                return true
            end
        end
        if r.tapAnchor("prompt_hero_continue_purple", { afterMs = delay + 350 })
            or r.tapAnchor("prompt_hero_continue_blue", { afterMs = delay + 350 })
            or (opts.anchors and opts.anchors.prompt_troop_unlock_continue
                and r.tapAnchor("prompt_troop_unlock_continue", { quiet = true, afterMs = delay + 350 })) then
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if r.tapAnchor("prompt_recruit_tap_exit", { afterMs = delay + 350 })
            or r.tapAnchor("banner_recruit_reward", { afterMs = delay + 350 }) then
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if r.tapAnchor("popup_app_rating", { afterMs = delay + 250 }) then
            r.trace("recovery", { reason = "dismiss_app_rating_popup" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if opts.anchors and opts.anchors.toast_alliance_recruit_close_x
            and r.tapAnchor("toast_alliance_recruit_close_x", { quiet = true, afterMs = delay }) then
            r.trace("recovery", { reason = "dismiss_alliance_recruit_toast" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            return true
        end
        if opts.anchors and opts.anchors.modal_vip_login_days_close_x
            and r.tapAnchor("modal_vip_login_days_close_x", { quiet = true, afterMs = delay + 250 }) then
            r.trace("recovery", { reason = "dismiss_vip_login_days_modal" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if opts.anchors and opts.anchors.modal_vip_login_close_x
            and r.tapAnchor("modal_vip_login_close_x", { quiet = true, afterMs = delay + 250 }) then
            r.trace("recovery", { reason = "dismiss_vip_login_modal" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        -- Wave 56 (ISS-ed804dbc): Dismiss `问卷调查` survey parchment popup via its red-ribbon white `X` FIRST!
        if opts.anchors and opts.anchors.modal_survey_close_x
            and r.tapAnchor("modal_survey_close_x", { quiet = true, afterMs = delay + 250 }) then
            r.trace("recovery", { reason = "dismiss_survey_modal" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        -- Wave 56 (ISS-ed804dbc): `modal_return_welcome_x` NEVER coexists with clean City/World HUD or `问卷调查`!
        if not M.isOnCityOrWorldHud(r, opts.anchors)
            and opts.anchors and opts.anchors.modal_return_welcome_x
            and r.tapAnchor("modal_return_welcome_x", { quiet = true, afterMs = delay + 250 }) then
            r.trace("recovery", { reason = "dismiss_return_welcome_modal" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if opts.anchors and opts.anchors.modal_promo_bundle_close_x
            and r.tapAnchor("modal_promo_bundle_close_x", { quiet = true, afterMs = delay + 250 }) then
            r.trace("recovery", { reason = "dismiss_promo_bundle_modal" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if opts.anchors and opts.anchors.modal_promo_harvest_close_x
            and r.tapAnchor("modal_promo_harvest_close_x", { quiet = true, afterMs = delay + 250 }) then
            r.trace("recovery", { reason = "dismiss_promo_harvest_modal" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if opts.anchors and opts.anchors.modal_promo_carnival_close_x
            and r.tapAnchor("modal_promo_carnival_close_x", { quiet = true, afterMs = delay + 250 }) then
            r.trace("recovery", { reason = "dismiss_promo_carnival_modal" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if opts.anchors and opts.anchors.modal_promo_harvest_blessing_x
            and r.tapAnchor("modal_promo_harvest_blessing_x", { quiet = true, afterMs = delay + 250 }) then
            r.trace("recovery", { reason = "dismiss_promo_harvest_blessing_modal" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if opts.anchors and opts.anchors.modal_promo_icefire_close_x
            and r.tapAnchor("modal_promo_icefire_close_x", { quiet = true, afterMs = delay + 250 }) then
            r.trace("recovery", { reason = "dismiss_promo_icefire_modal" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if opts.anchors and opts.anchors.modal_blizzard_close_x
            and r.tapAnchor("modal_blizzard_close_x", { quiet = true, afterMs = delay + 250 }) then
            r.trace("recovery", { reason = "dismiss_blizzard_modal" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        -- Wave 55.3: do NOT intercept `intel_battle_victory_banner` while `tracker.inExploreCombat == true`
        -- so `mod_exploration.lua` handles victory cleanly (`explore_battle_win` + `btn_explore_next_stage`/`btn_explore_return_city`)
        -- and never misclassifies a win as `combat_returned_city_no_victory`!
        if not tracker.inExploreCombat and opts.anchors and opts.anchors.intel_battle_victory_banner
            and r.exists("intel_battle_victory_banner", { quiet = true }) then
            tracker.lastExploreVictoryAt = os.time()
            if opts.anchors.btn_explore_return_city
                and r.tapAnchor("btn_explore_return_city", { quiet = true, afterMs = delay + 550 }) then
                r.trace("explore_battle_win", { source = "global_interrupt_victory" })
                r.trace("recovery", { reason = "dismiss_intel_victory_return_city" })
            else
                -- ISS-27e563b0: attach="bottom" lands y=2400..2432 on 1440x2560 and y=3040 on 1440x3200
                -- (`点击任意位置退出`), strictly below locked `自动挑战下一关` (y~2218 on 1440x2560).
                r.tap(720, 3040, { attach = "bottom", label = "intel_battle_victory_exit", afterMs = delay + 550 })
                r.trace("recovery", { reason = "dismiss_intel_victory_banner" })
            end
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if opts.anchors and opts.anchors.arena_result_vs_badge
            and r.exists("arena_result_vs_badge", { quiet = true }) then
            r.tap(720, 3085, { attach = "bottom", label = "arena_result_exit", afterMs = delay + 450 })
            r.trace("recovery", { reason = "dismiss_arena_result_overlay" })
            tracker.arenaCombatWait = 0
            tracker.inArenaFlow = false
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if type(opts.extraInterrupt) == "function" then
            if opts.extraInterrupt(r) then
                tracker.resetStreak()
                tracker.noActionRounds = 0
                tracker.dialogueStreak = 0
                return true
            end
        end
        return false
    end)
end

-- 100% background-immune Left Quick-Queue Tab detection & open/close helpers.
function M.hasQuickQueueTab(r, anchors)
    if not anchors then return false end
    return (anchors.hud_quick_queue_tab_red and r.exists("hud_quick_queue_tab_red", { quiet = true }))
        or (anchors.hud_quick_queue_tab and r.exists("hud_quick_queue_tab", { quiet = true }))
        or (anchors.hud_quick_queue_tab_dark and r.exists("hud_quick_queue_tab_dark", { quiet = true }))
        or (anchors.hud_quick_queue_tab_dusk and r.exists("hud_quick_queue_tab_dusk", { quiet = true }))
        or (anchors.hud_quick_queue_tab_snow and r.exists("hud_quick_queue_tab_snow", { quiet = true }))
end

function M.openQuickQueue(r, anchors, delay)
    local afterMs = delay or 550
    if anchors and anchors.hud_quick_queue_tab_red
        and r.tapAnchor("hud_quick_queue_tab_red", { quiet = true, afterMs = afterMs }) then
        return true
    end
    if anchors and anchors.hud_quick_queue_tab
        and r.tapAnchor("hud_quick_queue_tab", { quiet = true, afterMs = afterMs }) then
        return true
    end
    if anchors and anchors.hud_quick_queue_tab_dark
        and r.tapAnchor("hud_quick_queue_tab_dark", { quiet = true, afterMs = afterMs }) then
        return true
    end
    if anchors and anchors.hud_quick_queue_tab_dusk
        and r.tapAnchor("hud_quick_queue_tab_dusk", { quiet = true, afterMs = afterMs }) then
        return true
    end
    if anchors and anchors.hud_quick_queue_tab_snow
        and r.tapAnchor("hud_quick_queue_tab_snow", { quiet = true, afterMs = afterMs }) then
        return true
    end
    return false
end

-- 100% background-immune Left Quick-Queue Drawer detection (checks opaque tab headers + arrow).
function M.isQuickQueueOpen(r, anchors)
    if not anchors then return false end
    -- ISS-3071348f guard: City Quick-Queue Drawer NEVER coexists with a full-screen subscreen `<` back arrow (Bag/Mail/Hero/VIP/etc.)!
    if anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }) then
        return false
    end
    -- Wave 39 guard (ISS-d7824a3c) + Wave 49.1 P0 fix: check `vip_screen_header` directly (leaf predicate)
    -- instead of calling M.isVipScreen -> M.isOnCityOrWorldHud -> M.isInCity -> M.isQuickQueueOpen,
    -- which caused an infinite tail-call spin when Blizzard frost occluded `hud_world_btn` while `hud_btn_explore` stayed visible!
    if anchors.vip_screen_header and r.exists("vip_screen_header", { quiet = true }) then
        return false
    end
    return (anchors.quick_queue_tab_city_active and r.exists("quick_queue_tab_city_active", { quiet = true }))
        or (anchors.quick_queue_tab_city_inactive and r.exists("quick_queue_tab_city_inactive", { quiet = true }))
        or (anchors.quick_queue_drawer_marker and r.exists("quick_queue_drawer_marker", { quiet = true }))
        or (anchors.quick_queue_close_arrow and r.exists("quick_queue_close_arrow", { quiet = true }))
end

-- 100% background-immune Left Quick-Queue Drawer close helper.
function M.closeQuickQueue(r, anchors, delay)
    local afterMs = delay or 450
    if anchors and anchors.quick_queue_close_arrow
        and r.tapAnchor("quick_queue_close_arrow", { quiet = true, afterMs = afterMs }) then
        return true
    end
    if anchors and anchors.quick_queue_drawer_marker
        and r.tapAnchor("quick_queue_drawer_marker", { quiet = true, afterMs = afterMs }) then
        return true
    end
    r.tap(930, 1490, { attach = "left", label = "quick_queue_close_fixed", afterMs = afterMs })
    return true
end

-- Returns true when the clean City HUD is visible (not covered by World Map, a building drawer, or modal).
function M.isInCity(r, anchors)
    -- On World Map (Lv.5+), Exploration/Hero bottom buttons remain visible while bottom-right shows `城镇` (hud_city_btn).
    if anchors and anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }) then
        return false
    end
    local hasWorldBtn = r.exists("hud_world_btn", { quiet = true })
    local bottomHud = hasWorldBtn
        or (anchors and anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true }))
        or (anchors and anchors.hud_btn_hero and r.exists("hud_btn_hero", { quiet = true }))
    if not bottomHud then
        return false
    end
    -- ISS-MUMU2-05 guard: a real building drawer (`家具`/`幸存者` bottom bar) ALWAYS occludes `hud_world_btn`;
    -- never let a 0.5x false positive on `building_tab_furniture_*` override clean City HUD!
    if (not hasWorldBtn and (r.exists("building_tab_furniture_inactive", { quiet = true })
            or r.exists("building_tab_furniture_active", { quiet = true })))
        or r.exists("btn_panel_back", { quiet = true })
        or (anchors and anchors.btn_panel_back_short and r.exists("btn_panel_back_short", { quiet = true }))
        or M.isQuickQueueOpen(r, anchors)
        or (anchors and anchors.btn_furnace_sheet_back and r.exists("btn_furnace_sheet_back", { quiet = true })) then
        return false
    end
    return true
end

-- Wave 48 guard helper: returns true when clean City HUD or World Map HUD is visible (`hud_world_btn` / `hud_city_btn` / `isInCity`).
function M.isOnCityOrWorldHud(r, anchors)
    if not anchors then return false end
    if (anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
        or (anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true })) then
        return true
    end
    return M.isInCity(r, anchors)
end

-- Wave 48.1 (ISS-3071348f): Cross-resolution (20:9 + 16:9 720p) Bag screen detection across ALL 5 Bag tabs.
function M.isBagScreen(r, anchors)
    if not anchors then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    return (anchors.bag_screen_marker and r.exists("bag_screen_marker", { quiet = true }))
        or (anchors.bag_screen_stats_icon and r.exists("bag_screen_stats_icon", { quiet = true }))
end

-- Wave 48.2 guard helper: true ONLY on real Mail screen (excludes Bag / VIP / City / World HUD and requires `<` back arrow).
function M.isMailScreen(r, anchors)
    if not anchors or not anchors.mail_screen_header then return false end
    if M.isOnCityOrWorldHud(r, anchors) or M.isBagScreen(r, anchors) or M.isVipScreen(r, anchors) then
        return false
    end
    if not (anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true })) then
        return false
    end
    return r.exists("mail_screen_header", { quiet = true })
end

-- Wave 56.5 (ISS-2ffe93b8): True ONLY on Lighthouse Intel map (`情报`), strictly excluding City/World HUD,
-- March/Gather Deploy (`出征`), and Exploration Team Setup (`小队设置`).
function M.isIntelScreen(r, anchors)
    if not anchors or not anchors.intel_screen_marker then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    if not (anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true })) then
        return false
    end
    if (anchors.btn_world_march_deploy_blue and r.exists("btn_world_march_deploy_blue", { quiet = true }))
        or (anchors.btn_world_gather_deploy_blue and r.exists("btn_world_gather_deploy_blue", { quiet = true }))
        or (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
        or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true })) then
        return false
    end
    return r.exists("intel_screen_marker", { quiet = true })
end

-- Wave 48.3 / Wave 55 guard helper: true when an under-construction building bottom sheet is open
-- (`btn_furnace_speedup_left_half`, `icon_upgrade_cancel_red`, or `btn_furnace_speedup_bottom_right` strictly off Hero List/Detail).
function M.isConstructionSheet(r, anchors)
    if not anchors then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    if (anchors.btn_hero_recruit_entry and r.exists("btn_hero_recruit_entry", { quiet = true }))
        or (anchors.btn_hero_recruit_entry_right and r.exists("btn_hero_recruit_entry_right", { quiet = true }))
        or (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
        or (anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
        or (anchors.hero_card_recruitable_green and r.exists("hero_card_recruitable_green", { quiet = true })) then
        return false
    end
    return (anchors.btn_furnace_speedup_left_half and r.exists("btn_furnace_speedup_left_half", { quiet = true }))
        or (anchors.icon_upgrade_cancel_red and r.exists("icon_upgrade_cancel_red", { quiet = true }))
        or (anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }))
end

-- Wave 48 guard helper: true ONLY on real VIP screen (excludes Bag / Hero / Explore / Events / City / World HUD).
function M.isVipScreen(r, anchors)
    if not anchors or not anchors.vip_screen_header then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    if M.isBagScreen(r, anchors)
        or (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
        or (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
        or (anchors.events_regular_screen_header and r.exists("events_regular_screen_header", { quiet = true })) then
        return false
    end
    return r.exists("vip_screen_header", { quiet = true })
end

-- Wave 48 guard helper: true ONLY on real Alliance Tech screen (excludes Building/Furniture drawers & City/World HUD).
function M.isAllianceTechScreen(r, anchors)
    if not anchors or not anchors.alliance_tech_screen_header then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    if (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
        or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
        or (anchors.btn_furnace_drawer_upgrade and r.exists("btn_furnace_drawer_upgrade", { quiet = true })) then
        return false
    end
    return r.exists("alliance_tech_screen_header", { quiet = true })
end

-- Wave 48 (ISS-8e5eccc5): Universal forced-tutorial-hand unblock on subscreens (`not cityHudVisible`).
-- When a subscreen (e.g. `民意信箱` Suggestion Box) opens a spotlight-masked forced tutorial,
-- `btn_top_left_back_arrow` is visible but inert; tapping the active tutorial hand advances/unblocks it!
-- Strictly zero-spend guarded against City/World HUD, Cash Shop, First Top-Up, Defeat Natalia hand,
-- bottom-right paid shop rail, and top-right cash promo rail.
function M.tryTapSubscreenTutorialHand(r, tracker, anchors, opts)
    if not anchors then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    if (anchors.modal_cash_shop_header and r.exists("modal_cash_shop_header", { quiet = true }))
        or (anchors.modal_first_topup_close_x and r.exists("modal_first_topup_close_x", { quiet = true }))
        or (anchors.modal_first_topup_banner and r.exists("modal_first_topup_banner", { quiet = true }))
        or (anchors.modal_milestone_pack_close_x and r.exists("modal_milestone_pack_close_x", { quiet = true }))
        or (anchors.explore_battle_defeat_banner and r.exists("explore_battle_defeat_banner", { quiet = true }))
        or (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true })) then
        return false
    end
    local exploreDefeatLocked = type(_G.GM_EXPLORE_DEFEAT_UNTIL_TS) == "number"
        and os.time() < _G.GM_EXPLORE_DEFEAT_UNTIL_TS
    if exploreDefeatLocked and (
        (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
        or (anchors.btn_explore_battle and r.exists("btn_explore_battle", { quiet = true }))
        or (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
        or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))) then
        return false
    end
    local delay = (opts and opts.afterMs) or ((tracker and tracker.actionDelayMs or 650) + 450)
    for _, handName in ipairs({ "tutorial_hand_dl", "tutorial_hand_dr", "tutorial_hand_down", "tutorial_hand_ul" }) do
        if anchors[handName] then
            local px, py, m = r.find(handName, { quiet = true })
            if px then
                local spec = anchors[handName]
                local sx, sy = r.getScale()
                if m and m.scaleX and m.scaleY then
                    sx, sy = m.scaleX, m.scaleY
                end
                local safeSx = (sx and sx > 0) and sx or 1
                local safeSy = (sy and sy > 0) and sy or 1
                local ox = (spec and spec.tapOffset and spec.tapOffset[1]) or 0
                local oy = (spec and spec.tapOffset and spec.tapOffset[2]) or 0
                local tx = px + ox * safeSx
                local ty = py + oy * safeSy
                local bx = tx / safeSx
                local byTop = ty / safeSy
                local devW, devH = 0, 0
                if type(getScreenSize) == "function" then
                    devW, devH = getScreenSize()
                end
                local byBottom = (devH and devH > 0) and ((devH - ty) / safeSy) or (3200 - byTop)
                local onCenteredModal = anchors.modal_upgrade_close_x
                    and r.exists("modal_upgrade_close_x", { quiet = true })
                -- Wave 55.3 (ISS-e7cd9104): Use bottom-relative `byBottom < 520` (not `byTop > 1800`) so 720p/16:9
                -- centered modals like `温度说明` (`>>` at ty=944 -> byBottom=672) are NEVER blocked, while real
                -- City HUD bottom-right paid rail (`byBottom < 520`) & top-right cash promo rail stay strictly blocked!
                local inBottomRightPaidZone = (bx > 1050 and byBottom < 520 and not onCenteredModal)
                local inTopRightCashZone = (bx > 1140 and byTop < 220)
                if not inBottomRightPaidZone and not inTopRightCashZone
                    and not (tracker and tracker.isSameSpot(handName, px, py) and tracker.streak >= 4) then
                    if tracker then
                        tracker.tapMatch(r, anchors, handName, px, py, m, delay)
                    else
                        r.tap(tx, ty, { raw = true, label = handName, afterMs = delay })
                    end
                    r.trace("recovery", {
                        reason = "unblock_subscreen_tutorial_hand",
                        anchor = handName,
                        bx = math.floor(bx + 0.5),
                        by = math.floor(byTop + 0.5),
                        byBottom = math.floor(byBottom + 0.5),
                    })
                    return true
                end
            end
        end
    end
    return false
end

-- Universal safe escape cascade from modals, building drawers, hero/exploration sub-screens, or World Map.
function M.tryBackOrClose(r, tracker, opts)
    opts = opts or {}
    local delay = tracker.actionDelayMs
    local anchors = opts.anchors
    tracker.lastBackOrCloseReason = nil
    if M.isOnCityOrWorldHud(r, anchors) then
        tracker.subscreenBackArrowTries = 0
        tracker.subscreenHandUnblockTries = 0
    end

    if M.isQuickQueueOpen(r, anchors) then
        M.closeQuickQueue(r, anchors, delay)
        tracker.lastBackOrCloseReason = "close_quick_queue_drawer"
        r.trace("recovery", { reason = "close_quick_queue_drawer", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end

    -- Wave 53 (ISS-8a8f3bb5): Close `获取更多` modal via its verified top-right X FIRST, BEFORE
    -- `btn_panel_back` / `btn_panel_back_short` can ever false-hit right-side blue `前往` buttons (e.g. `礼包购买`)!
    local hasGetMoreHeader = anchors and anchors.modal_get_more_header
        and r.exists("modal_get_more_header", { quiet = true })
    if hasGetMoreHeader and anchors and anchors.modal_get_more_close_x
        and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delay }) then
        tracker.lastBackOrCloseReason = "close_get_more_modal"
        r.trace("recovery", { reason = "close_get_more_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end

    if not hasGetMoreHeader and r.tapAnchor("btn_panel_back", { quiet = true, afterMs = delay }) then
        tracker.lastBackOrCloseReason = "exit_building_panel"
        r.trace("recovery", { reason = "exit_building_panel", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if not hasGetMoreHeader and anchors and anchors.btn_panel_back_short
        and not (anchors.modal_get_more_close_x and r.exists("modal_get_more_close_x", { quiet = true }))
        and r.tapAnchor("btn_panel_back_short", { quiet = true, afterMs = delay }) then
        tracker.lastBackOrCloseReason = "exit_building_panel_short"
        r.trace("recovery", { reason = "exit_building_panel_short", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if anchors and anchors.btn_furnace_sheet_back
        and r.tapAnchor("btn_furnace_sheet_back", { quiet = true, afterMs = delay }) then
        tracker.lastBackOrCloseReason = "exit_furnace_sheet"
        r.trace("recovery", { reason = "exit_furnace_sheet", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    -- Wave 34 / Wave 56.5 guard: on Lighthouse Intel map (`isIntelScreen`), prefer `btn_top_left_back_arrow`
    -- BEFORE `modal_close_x_upper` / `modal_upgrade_close_x` so background pixels never false-close Intel map!
    local onIntelMap = M.isIntelScreen(r, anchors)
    if onIntelMap and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 250 }) then
        tracker.lastBackOrCloseReason = "exit_intel_back_arrow"
        r.trace("recovery", { reason = "exit_intel_back_arrow", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end

    -- Wave 39 guard (ISS-d85ce407 / ISS-d7824a3c): on VIP screen, dismiss polar-bear `连续登录天数` modal first,
    -- then exit cleanly via `btn_top_left_back_arrow` BEFORE `modal_get_more_close_x` / other modal X anchors can FP!
    local onVipScreen = M.isVipScreen(r, anchors)
    if onVipScreen then
        if anchors.modal_vip_login_days_close_x
            and r.tapAnchor("modal_vip_login_days_close_x", { quiet = true, afterMs = delay + 200 }) then
            r.trace("recovery", { reason = "close_vip_login_days_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            return true
        end
        if anchors.modal_vip_login_close_x
            and r.tapAnchor("modal_vip_login_close_x", { quiet = true, afterMs = delay + 200 }) then
            r.trace("recovery", { reason = "close_vip_login_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            return true
        end
        if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 250 }) then
            r.trace("recovery", { reason = "exit_vip_back_arrow", streak = tracker.streak, noAction = tracker.noActionRounds })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            return true
        end
    end

    -- Wave 56.10 (ISS-cf0a4905): On Explore Deploy screen (`btn_explore_fight_start` / `btn_explore_quick_deploy`),
    -- NEVER let `modal_upgrade_close_x` or `modal_get_more_close_x` false-match the snowy battlefield sky at
    -- `(1250,767)` / `(1320,722)`! Exit cleanly via `btn_top_left_back_arrow` instead.
    local onExploreDeploy = anchors and (
        (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
        or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
    )
    if onExploreDeploy and not hasGetMoreHeader
        and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 250 }) then
        tracker.lastBackOrCloseReason = "exit_explore_deploy_back_arrow"
        r.trace("recovery", { reason = "exit_explore_deploy_back_arrow", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end

    -- ISS-a4cef0e1 guard: Chapter Tasks / Daily Missions modal is a dimmed center dialog and NEVER
    -- coexists with a bright full-screen top-left `<` back arrow (e.g. Hero Recruitment sky/title FP).
    local hasTopBackArrow = anchors and anchors.btn_top_left_back_arrow
        and r.exists("btn_top_left_back_arrow", { quiet = true })
    if not hasTopBackArrow and r.tapAnchor("chapter_dialog_close", { quiet = true, afterMs = delay }) then
        tracker.lastBackOrCloseReason = "close_modal"
        r.trace("recovery", { reason = "close_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    -- Close Construction / Troop Speedup modal (`建造加速` / `士兵训练加速`) via its own X BEFORE `modal_wilderness_explore_close_x`
    -- so speedup modals are NEVER misclassified as locked Wilderness modals (ISS-f7f64254 / ISS-5467389f).
    local isEmptySpeedupPrompt = anchors and anchors.modal_speedup_empty_prompt
        and r.exists("modal_speedup_empty_prompt", { quiet = true })
    local isSpeedupUi = opts.suppressWildernessLock == true
        or tracker.inSpeedupModal == true
        or isEmptySpeedupPrompt == true
        or (anchors and (
            (anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }))
            or (anchors.btn_speedup_use_blue and r.exists("btn_speedup_use_blue", { quiet = true }))
            or (anchors.btn_speedup_oneclick_blue and r.exists("btn_speedup_oneclick_blue", { quiet = true }))
            or (anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
        ))
    if isSpeedupUi and anchors and (
        (anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay }))
        or (isEmptySpeedupPrompt and r.tapAnchor("modal_speedup_empty_prompt", { quiet = true, afterMs = delay }))
        or (anchors.modal_wilderness_explore_close_x and r.tapAnchor("modal_wilderness_explore_close_x", { quiet = true, afterMs = delay }))) then
        local hasFreeSpeedupBtn = (not isEmptySpeedupPrompt) and anchors.btn_speedup_use_blue
            and r.exists("btn_speedup_use_blue", { quiet = true })
        if not hasFreeSpeedupBtn then
            tracker.speedupsExhausted = true
            tracker.speedupClosedEmpty = true
        end
        if isEmptySpeedupPrompt then
            tracker.troopTrainingBusy = true
        end
        tracker.lastBackOrCloseReason = "close_speedup_modal"
        r.trace("recovery", { reason = "close_speedup_modal", empty = not hasFreeSpeedupBtn, emptyPrompt = isEmptySpeedupPrompt == true, streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.inSpeedupModal = false
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    local onBarracksScreen = anchors and anchors.barracks_screen_marker
        and r.exists("barracks_screen_marker", { quiet = true })
    if not onIntelMap and not onVipScreen and not isSpeedupUi and not hasTopBackArrow
        and not hasGetMoreHeader and not onBarracksScreen
        and anchors and anchors.modal_wilderness_explore_close_x
        and r.tapAnchor("modal_wilderness_explore_close_x", { quiet = true, afterMs = delay }) then
        tracker.wildernessModalCount = (tracker.wildernessModalCount or 0) + 1
        tracker.wildernessModalJustClosed = true
        -- Wave 56.1 (ISS-5467389f): ONLY set 300s `wilderness_locked_cooldown` when actually entering World Map
        -- (`inWorldEntry`), NEVER when closing an unrelated modal over City/Barracks!
        if opts.inWorldEntry or tracker.inWildernessEntry then
            local lockSec = tonumber(opts.wildernessLockSec) or 300
            _G.GM_WILDERNESS_LOCKED_UNTIL_TS = os.time() + lockSec
            tracker.wildernessLocked = true
            r.trace("wilderness_locked_cooldown", {
                cooldownSec = lockSec,
                count = tracker.wildernessModalCount,
                inWorldEntry = true,
            })
        end
        tracker.lastBackOrCloseReason = "close_wilderness_explore_modal"
        r.trace("recovery", { reason = "close_wilderness_explore_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if not onIntelMap and not onVipScreen and r.tapAnchor("modal_close_x_upper", { quiet = true, afterMs = delay }) then
        tracker.lastBackOrCloseReason = "close_upper_modal"
        r.trace("recovery", { reason = "close_upper_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if r.tapAnchor("modal_close_x_mid", { quiet = true, afterMs = delay }) then
        tracker.lastBackOrCloseReason = "close_mid_modal"
        r.trace("recovery", { reason = "close_mid_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    -- ISS-3071348f guard: on Bag screen (without an open `获取更多` / `警示` overlay), exit cleanly via `<` back arrow
    -- BEFORE modal X fallbacks can FP on Bag's blue tab strip!
    if M.isBagScreen(r, anchors) and not hasGetMoreHeader
        and not (anchors and anchors.modal_bag_res_limit_warn and r.exists("modal_bag_res_limit_warn", { quiet = true })) then
        if not M.tryTapSubscreenTutorialHand(r, tracker, anchors)
            and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 250 }) then
            tracker.lastBackOrCloseReason = "exit_bag_back_arrow"
            r.trace("recovery", { reason = "exit_bag_back_arrow", streak = tracker.streak, noAction = tracker.noActionRounds })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            return true
        end
    end
    -- ISS-3071348f / Wave 56.10 guard: `modal_get_more_close_x` sits at y~142 on 720p / y~290 on 1440x2560 (same row as Bag/Mail blue tabs)
    -- and can FP on Explore Deploy sky; never fire it on VIP/Explore Deploy or when `<` back arrow is visible UNLESS `modal_get_more_header` is verified!
    if not onVipScreen and not onExploreDeploy and (not hasTopBackArrow or hasGetMoreHeader) and anchors and anchors.modal_get_more_close_x
        and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delay }) then
        tracker.lastBackOrCloseReason = "close_get_more_modal"
        r.trace("recovery", { reason = "close_get_more_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    -- Wave 55.3 (ISS-e7cd9104) + Wave 56.10 (ISS-cf0a4905): Never tap `modal_upgrade_close_x` on Explore Deploy sky!
    -- On forced-tutorial modals like `温度说明` (where spotlight disables `X`), advance tutorial hand (`>>`) FIRST!
    if not onExploreDeploy and anchors and anchors.modal_upgrade_close_x and r.exists("modal_upgrade_close_x", { quiet = true }) then
        if M.tryTapSubscreenTutorialHand(r, tracker, anchors) then
            tracker.lastBackOrCloseReason = "unblock_subscreen_tutorial_hand"
            return true
        end
        if r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay }) then
            tracker.lastBackOrCloseReason = "close_upgrade_modal"
            r.trace("recovery", { reason = "close_upgrade_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            return true
        end
    end
    if anchors and anchors.modal_overview_close_x
        and r.tapAnchor("modal_overview_close_x", { quiet = true, afterMs = delay }) then
        r.trace("recovery", { reason = "close_overview_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if anchors and anchors.modal_vip_login_days_close_x
        and r.tapAnchor("modal_vip_login_days_close_x", { quiet = true, afterMs = delay + 200 }) then
        r.trace("recovery", { reason = "close_vip_login_days_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if anchors and anchors.modal_vip_login_close_x
        and r.tapAnchor("modal_vip_login_close_x", { quiet = true, afterMs = delay + 200 }) then
        r.trace("recovery", { reason = "close_vip_login_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if anchors and anchors.modal_survey_close_x
        and r.tapAnchor("modal_survey_close_x", { quiet = true, afterMs = delay + 200 }) then
        r.trace("recovery", { reason = "close_survey_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if not M.isOnCityOrWorldHud(r, anchors) and anchors and anchors.modal_return_welcome_x
        and r.tapAnchor("modal_return_welcome_x", { quiet = true, afterMs = delay + 200 }) then
        r.trace("recovery", { reason = "close_return_welcome_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if anchors and anchors.modal_promo_bundle_close_x
        and r.tapAnchor("modal_promo_bundle_close_x", { quiet = true, afterMs = delay + 200 }) then
        r.trace("recovery", { reason = "close_promo_bundle_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if anchors and anchors.modal_promo_harvest_close_x
        and r.tapAnchor("modal_promo_harvest_close_x", { quiet = true, afterMs = delay + 200 }) then
        r.trace("recovery", { reason = "close_promo_harvest_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if anchors and anchors.modal_blizzard_close_x
        and r.tapAnchor("modal_blizzard_close_x", { quiet = true, afterMs = delay + 200 }) then
        r.trace("recovery", { reason = "close_blizzard_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if anchors and anchors.modal_promo_carnival_close_x
        and r.tapAnchor("modal_promo_carnival_close_x", { quiet = true, afterMs = delay + 200 }) then
        r.trace("recovery", { reason = "close_promo_carnival_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if anchors and anchors.modal_promo_harvest_blessing_x
        and r.tapAnchor("modal_promo_harvest_blessing_x", { quiet = true, afterMs = delay + 200 }) then
        r.trace("recovery", { reason = "close_promo_harvest_blessing_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if anchors and ((anchors.modal_first_topup_close_x and r.exists("modal_first_topup_close_x", { quiet = true }))
        or (anchors.modal_first_topup_banner and r.exists("modal_first_topup_banner", { quiet = true }))) then
        if anchors.modal_first_topup_close_x
            and r.tapAnchor("modal_first_topup_close_x", { quiet = true, afterMs = delay + 350 }) then
            r.trace("recovery", { reason = "close_first_topup_modal_x", streak = tracker.streak, noAction = tracker.noActionRounds })
        else
            r.tap(1268, 146, { attach = "top_right", label = "modal_first_topup_close_x_fallback", afterMs = delay + 350 })
            r.trace("recovery", { reason = "close_first_topup_modal_fallback_x", streak = tracker.streak, noAction = tracker.noActionRounds })
        end
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if anchors and anchors.modal_milestone_pack_close_x then
        local mpx, mpy, mpm = r.find("modal_milestone_pack_close_x", { quiet = true })
        if mpx then
            tracker.tapMatch(r, anchors, "modal_milestone_pack_close_x", mpx, mpy, mpm, delay + 350)
            r.trace("recovery", { reason = "dismiss_milestone_cash_pack", x = mpx, y = mpy, streak = tracker.streak, noAction = tracker.noActionRounds })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            return true
        end
    end
    if not M.isOnCityOrWorldHud(r, anchors) and r.tapAnchor("modal_shortage_close_x", { quiet = true, afterMs = delay }) then
        r.trace("recovery", { reason = "close_shortage_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if anchors and anchors.checkin_7day_banner
        and r.tapAnchor("checkin_7day_banner", { quiet = true, afterMs = delay }) then
        r.trace("recovery", { reason = "close_7day_checkin_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if anchors and anchors.explore_battle_defeat_banner
        and r.tapAnchor("explore_battle_defeat_banner", { quiet = true, afterMs = delay + 750 }) then
        r.trace("explore_battle_defeat", { source = "try_back_or_close" })
        r.trace("recovery", { reason = "exit_explore_defeat", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.exploreDefeated = true
        tracker.exploreDefeatRound = tracker.totalRounds or 0
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if anchors and anchors.btn_explore_return_city and r.tapAnchor("btn_explore_return_city", { quiet = true, afterMs = delay + 300 }) then
        r.trace("recovery", { reason = "exit_explore_victory", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    -- ISS-MUMU2-08 + Wave 54 (Gap #13): on World/Alliance Chat (`聊天`), top-left `<-` is inert; always close via top-right `X`!
    -- Strictly gated against Mail / Alliance Help / Alliance Chest (in addition to tightened Contacts+X anchor).
    local onMailOrAllianceHeader = anchors and (
        M.isMailScreen(r, anchors)
        or (anchors.alliance_help_screen_header and r.exists("alliance_help_screen_header", { quiet = true }))
        or (anchors.alliance_chest_screen_header and r.exists("alliance_chest_screen_header", { quiet = true }))
    )
    if not onMailOrAllianceHeader and anchors and anchors.btn_chat_close_x
        and r.tapAnchor("btn_chat_close_x", { quiet = true, afterMs = delay + 300 }) then
        r.trace("recovery", { reason = "exit_chat_close_x", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    -- Wave 56.6 (ISS-f7188aa2 + ISS-8e5eccc5): Try `btn_top_left_back_arrow` FIRST on normal subscreens (and ALWAYS
    -- on `常规活动` `events_regular_screen_header`, where `tutorial_hand_ul` points at the optional `联盟争霸赛` rules book
    -- and previously caused period-2 oscillation between rules-book tap and back-arrow!).
    -- ONLY fall back to `tryTapSubscreenTutorialHand` (bounded < 2 tries) AFTER `btn_top_left_back_arrow` proves inert
    -- (e.g. spotlight-masked `民意信箱`), so both normal subscreen exit and forced-tutorial unblock work with zero oscillation!
    local onRegularEventsSubscreen = anchors and anchors.events_regular_screen_header
        and r.exists("events_regular_screen_header", { quiet = true })
    if not M.isOnCityOrWorldHud(r, anchors) then
        local backArrowExists = anchors and anchors.btn_top_left_back_arrow
            and r.exists("btn_top_left_back_arrow", { quiet = true })
        local shouldUnblockHand = (not onRegularEventsSubscreen)
            and ((tracker.subscreenHandUnblockTries or 0) < 2)
            and ((not backArrowExists) or ((tracker.subscreenBackArrowTries or 0) >= 1))
        if shouldUnblockHand and M.tryTapSubscreenTutorialHand(r, tracker, anchors) then
            tracker.subscreenHandUnblockTries = (tracker.subscreenHandUnblockTries or 0) + 1
            tracker.subscreenBackArrowTries = 0
            tracker.lastBackOrCloseReason = "unblock_subscreen_tutorial_hand"
            return true
        end
        if backArrowExists and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 250 }) then
            tracker.subscreenBackArrowTries = (tracker.subscreenBackArrowTries or 0) + 1
            tracker.lastBackOrCloseReason = "exit_subscreen_back_arrow"
            r.trace("recovery", { reason = "exit_subscreen_back_arrow", streak = tracker.streak, noAction = tracker.noActionRounds })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            return true
        end
    end
    if anchors and anchors.btn_harvest_feast_back
        and r.tapAnchor("btn_harvest_feast_back", { quiet = true, afterMs = delay + 250 }) then
        tracker.lastBackOrCloseReason = "exit_harvest_feast_back"
        r.trace("recovery", { reason = "exit_harvest_feast_back", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    -- Wave 48.3 fix: dismiss under-construction building sheet cleanly via top clear-snow strip BEFORE
    -- `btn_world_search_blue` can false-match the blue `加速` button on 720p!
    local onConstructionSheet = M.isConstructionSheet(r, anchors)
    if onConstructionSheet then
        tracker.buildingDrawerDismissTries = (tracker.buildingDrawerDismissTries or 0) + 1
        local attempt = tracker.buildingDrawerDismissTries
        tracker.resetStreak()
        tracker.noActionRounds = 0
        if attempt == 2 then
            r.trace("recovery", { reason = "dismiss_construction_sheet_key_back", attempt = attempt })
            r.key("back", { afterMs = delay + 450 })
        else
            -- Wave 54 (Gap #06): Safe snow tap (640, 520, attach="top") — well below top 4/16 Survivor HUD pill & temp badge across all 3 resolutions.
            r.trace("recovery", { reason = "dismiss_construction_sheet_top", attempt = attempt })
            r.tap(640, 520, { attach = "top", label = "dismiss_construction_sheet_top", afterMs = delay + 300 })
        end
        return true
    end
    local hasWorldOverlay = not onConstructionSheet and anchors and (
        (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))
        or (anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true }))
        or (anchors.btn_world_gather_blue and r.exists("btn_world_gather_blue", { quiet = true }))
    )
    if hasWorldOverlay then
        tracker.worldOverlayDismissTries = (tracker.worldOverlayDismissTries or 0) + 1
        local attempt = tracker.worldOverlayDismissTries
        tracker.resetStreak()
        tracker.noActionRounds = 0
        if attempt == 1 then
            r.trace("recovery", { reason = "dismiss_world_search_or_gather_card", attempt = attempt })
            r.tap(720, 620, { attach = "top", label = "dismiss_world_overlay_top", afterMs = delay + 350 })
        elseif attempt == 2 then
            r.trace("recovery", { reason = "dismiss_world_overlay_key_back", attempt = attempt })
            r.key("back", { afterMs = delay + 450 })
        else
            r.trace("recovery", { reason = "dismiss_world_overlay_fallback", attempt = attempt })
            if anchors.hud_city_btn and r.tapAnchor("hud_city_btn", { quiet = true, afterMs = delay + 1000 }) then
                tracker.cameraCenteredOnFurnace = true
            else
                r.key("back", { afterMs = delay + 450 })
            end
        end
        return true
    else
        tracker.worldOverlayDismissTries = 0
    end
    local worldExit = opts.worldExitAnchor or "hud_city_btn"
    if worldExit and anchors and anchors[worldExit] and r.tapAnchor(worldExit, { quiet = true, afterMs = delay + 1200 }) then
        r.trace("recovery", { reason = "return_from_world_map", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.cameraCenteredOnFurnace = true
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    local hasWorldBtn = anchors and anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true })
    if not hasWorldBtn and (r.exists("building_tab_furniture_inactive", { quiet = true })
        or r.exists("building_tab_furniture_active", { quiet = true })) then
        tracker.buildingDrawerDismissTries = (tracker.buildingDrawerDismissTries or 0) + 1
        local attempt = tracker.buildingDrawerDismissTries
        tracker.resetStreak()
        tracker.noActionRounds = 0
        if attempt == 1 then
            -- ISS-34729fc0 + Wave 54 (Gap #06): Safe snow tap (640, 520, attach="top") — strictly below top 4/16 Survivor HUD pill
            -- and temp badge on 720x1280/1440x2560/1440x3200, right of Blizzard banner, and away from right-rail paid icons!
            r.trace("recovery", { reason = "exit_building_drawer_top", attempt = attempt })
            r.tap(640, 520, { attach = "top", label = "exit_building_drawer_top", afterMs = delay + 300 })
        elseif attempt == 2 then
            r.trace("recovery", { reason = "exit_building_drawer_key_back", attempt = attempt })
            r.key("back", { afterMs = delay + 450 })
        else
            r.trace("recovery", { reason = "exit_building_drawer_idle", attempt = attempt })
            r.tap(1080, 480, { attach = "top_right", label = "exit_building_drawer", afterMs = delay + 300 })
        end
        return true
    else
        tracker.buildingDrawerDismissTries = 0
    end
    -- Simple building / Furnace drawer / empty-plot `建造` CTA covers bottom HUD; tap safe open snow (never top HUD or right-rail paid icons!)
    local onTeamSetup = anchors and (
        (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
        or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
    )
    if not onTeamSetup and ((anchors and anchors.btn_furnace_drawer_upgrade and r.exists("btn_furnace_drawer_upgrade", { quiet = true }))
        or (anchors and anchors.btn_build_bottom and r.exists("btn_build_bottom", { quiet = true }))
        or (anchors and anchors.btn_build_bottom_v2 and r.exists("btn_build_bottom_v2", { quiet = true }))
        or ((r.exists("hud_temp_badge", { quiet = true }) or (anchors and anchors.hud_temp_badge_frost and r.exists("hud_temp_badge_frost", { quiet = true }))) and not M.isInCity(r, anchors))) then
        tracker.lastBackOrCloseReason = "dismiss_simple_building_drawer"
        r.trace("recovery", { reason = "dismiss_simple_building_drawer", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        r.tap(640, 520, {
            attach = "top",
            label = "dismiss_building_drawer",
            afterMs = delay + 250,
        })
        return true
    end
    return false
end

-- Random-account self-orientation state:
-- Safely brings ANY account (from World Map, Hero Hall, Mail, Exploration, Building Drawer, or Modal)
-- back to a clean City HUD before handing off to the functional skill's entry state.
function M.registerOrientState(rt, tracker, nextState, opts)
    opts = opts or {}
    local stateName = opts.stateName or "orient_to_city"
    local maxAttempts = tonumber(opts.maxAttempts) or 10
    local anchors = opts.anchors

    rt.state(stateName, function(r)
        if opts.yieldOnGuideSignals and anchors then
            local onTeamSetup = (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
                or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
            if (anchors.tutorial_hand_dl and r.exists("tutorial_hand_dl", { quiet = true }))
                or (anchors.tutorial_hand_dr and r.exists("tutorial_hand_dr", { quiet = true }))
                or (anchors.tutorial_hand_down and r.exists("tutorial_hand_down", { quiet = true }))
                or (anchors.tutorial_hand_ul and r.exists("tutorial_hand_ul", { quiet = true }))
                or (anchors.chapter_header_title and r.exists("chapter_header_title", { quiet = true }))
                or (not onTeamSetup and anchors.btn_build_bottom and r.exists("btn_build_bottom", { quiet = true }))
                or (not onTeamSetup and anchors.btn_build_bottom_v2 and r.exists("btn_build_bottom_v2", { quiet = true }))
                or (anchors.btn_survivor_assign_plus_green and r.exists("btn_survivor_assign_plus_green", { quiet = true }))
                or (not onTeamSetup and anchors.btn_upgrade_bottom and r.exists("btn_upgrade_bottom", { quiet = true })) then
                tracker.orientAttempts = 0
                tracker.resetStreak()
                r.trace("orient_ready", { mode = "guide_signal", target = nextState })
                return nextState
            end
        end

        if M.isInCity(r, anchors) then
            tracker.orientAttempts = 0
            tracker.inArenaFlow = false
            tracker.resetStreak()
            r.trace("orient_ready", { mode = "city_hud", target = nextState })
            return nextState
        end

        if M.tryBackOrClose(r, tracker, { anchors = anchors, worldExitAnchor = opts.worldExitAnchor }) then
            tracker.orientAttempts = tracker.orientAttempts + 1
            return
        end

        tracker.orientAttempts = tracker.orientAttempts + 1
        if tracker.orientAttempts >= maxAttempts then
            local fallback = opts.fallbackState or nextState
            r.trace("orient_fallback", { attempts = tracker.orientAttempts, target = fallback })
            tracker.orientAttempts = 0
            return fallback
        end
    end)

    return stateName
end

return M
