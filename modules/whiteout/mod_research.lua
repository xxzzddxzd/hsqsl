-- whiteout/mod_research.lua
-- Composable Academy / Research Center (`科研所` -> `科技研究`) module for Whiteout Survival (com.gof.global).
-- Uses Left Quick-Queue Drawer (`城镇 -> 科技研究 空闲中`) for 100% deterministic navigation,
-- opens Research Tree (`发展` / `经济`), and starts FREE resource-only tech research (`研究` blue button).
-- Strictly ZERO diamond spending (never touches yellow `立即完成`!).

local nav = require("whiteout.common_nav")

local M = {}

local CANDIDATE_NODES = {
    -- Tab 1: 发展 (Development: prioritize `工具改良II` construction speed at (720,1800) + visible frontier rows!)
    { tab = 1, x = 720, y = 1800, name = "dev_mid_tools2" },
    { tab = 1, x = 280, y = 740, name = "dev_top_left_bandage" },
    { tab = 1, x = 1160, y = 740, name = "dev_top_right_train" },
    { tab = 1, x = 720, y = 1280, name = "dev_r3_command_art" },
    { tab = 1, x = 280, y = 2340, name = "dev_bot_left_ward2" },
    { tab = 1, x = 1160, y = 2340, name = "dev_bot_right_camp2" },
    -- Tab 2: 经济 (Economy: Gathering / Production Speed frontier rows)
    { tab = 2, x = 720, y = 720, name = "eco_r1_top" },
    { tab = 2, x = 720, y = 1180, name = "eco_r2_mid" },
    { tab = 2, x = 280, y = 1740, name = "eco_r3_left" },
    { tab = 2, x = 1160, y = 1740, name = "eco_r3_right" },
    { tab = 2, x = 720, y = 2320, name = "eco_r4_mid" },
    -- Tab 3: 战斗 (Battle: Combat / March stats frontier rows)
    { tab = 3, x = 720, y = 720, name = "battle_r1_top" },
    { tab = 3, x = 280, y = 1180, name = "battle_r2_left" },
    { tab = 3, x = 720, y = 1180, name = "battle_r2_mid" },
    { tab = 3, x = 1160, y = 1180, name = "battle_r2_right" },
    { tab = 3, x = 720, y = 1740, name = "battle_r3_mid" },
}

local TAB_TAPS = {
    [1] = { x = 265, y = 365, label = "research_tab_dev" },
    [2] = { x = 720, y = 365, label = "research_tab_eco" },
    [3] = { x = 1175, y = 365, label = "research_tab_battle" },
}

function M.registerFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "research"
    local nextState = opts.nextState
    local summary = opts.summary
    local onNoEligibleTech = opts.onNoEligibleTech
    local onAcademyPrereqJump = opts.onAcademyPrereqJump
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sTree = prefix .. "_tree"
    local sExit = prefix .. "_exit"

    local st = {
        phase = 0,
        nodeIdx = 1,
        currentTab = 0,
        modalTicks = 0,
        exitTicks = 0,
        jumpedToBuilding = false,
        builder1Idle = false,
        prereqLockedCount = 0,
        prereqJumpTab = 0,
        prereqJumpX = 0,
        prereqJumpY = 0,
        jumpingToAcademy = false,
        jumpRetries = 0,
        startedAny = false,
        startPending = false,
        startAttempts = 0,
        getMoreUses = 0,
        getMoreBatchUses = 0,
        noEligible = false,
    }

    local function resetLocal()
        st.phase = 0
        st.nodeIdx = 1
        st.currentTab = 0
        st.modalTicks = 0
        st.exitTicks = 0
        st.jumpedToBuilding = false
        st.builder1Idle = false
        st.prereqLockedCount = 0
        st.prereqJumpTab = 0
        st.prereqJumpX = 0
        st.prereqJumpY = 0
        st.jumpingToAcademy = false
        st.jumpRetries = 0
        st.startedAny = false
        st.startPending = false
        st.startAttempts = 0
        st.getMoreUses = 0
        st.getMoreBatchUses = 0
        st.noEligible = false
    end

    local function finish(r, reason)
        local triggeredCooldown = st.noEligible and not st.startedAny
        local jumpedAcademy = st.jumpingToAcademy
        resetLocal()
        tracker.resetStreak()
        tracker.noActionRounds = 0
        if jumpedAcademy and type(onAcademyPrereqJump) == "function" then
            onAcademyPrereqJump(r)
        elseif triggeredCooldown and type(onNoEligibleTech) == "function" then
            onNoEligibleTech(r)
        end
        r.trace("research_done", { reason = jumpedAcademy and "academy_prereq_jump" or (triggeredCooldown and "no_eligible_tech" or reason) })
        if nextState then return nextState end
        r.succeed("research_complete")
    end

    rt.state(sEnter, function(r)
        if (anchors.research_screen_marker and r.exists("research_screen_marker", { quiet = true }))
            or (anchors.btn_research_start_blue and r.exists("btn_research_start_blue", { quiet = true })) then
            st.phase = 0
            st.modalTicks = 0
            return sTree
        end

        -- Already jumped to Research Center radial menu -> tap right-side `研究` radial icon (975, 2085)
        if st.jumpedToBuilding then
            st.phase = st.phase + 1
            if st.phase == 1 then
                r.trace("research_tap_radial_open", {})
                r.tap(975, 2085, { attach = "center", label = "research_radial_btn", afterMs = delay + 750 })
                return
            end
            -- Sometimes jumping while a completed tech bubble floats finishes on 1st tap; tap once more or exit
            if st.phase == 2 then
                r.tap(720, 1450, { attach = "center", label = "research_claim_bubble", afterMs = delay + 600 })
                return
            end
            if st.phase == 3 then
                r.tap(975, 2085, { attach = "center", label = "research_radial_retry", afterMs = delay + 750 })
                return
            end
            st.exitTicks = 0
            return sExit
        end

        -- Quick-Queue drawer open: switch to `城镇`, then check if `科研所研究` is IDLE (has red dot!)
        if nav.isQuickQueueOpen(r, anchors) then
            if anchors.quick_queue_tab_city_inactive
                and r.tapAnchor("quick_queue_tab_city_inactive", { quiet = true, afterMs = delay + 450 }) then
                r.trace("research_qq_switch_city", {})
                return
            end
            if anchors.quick_queue_tab_city_active and r.exists("quick_queue_tab_city_active", { quiet = true }) then
                st.builder1Idle = (anchors.quick_queue_builder1_idle_go
                    and r.exists("quick_queue_builder1_idle_go", { quiet = true })) or false
                if anchors.quick_queue_research_idle_go
                    and r.tapAnchor("quick_queue_research_idle_go", { quiet = true, afterMs = delay + 750 }) then
                    st.jumpedToBuilding = true
                    st.phase = 0
                    tracker.cameraCenteredOnFurnace = false
                    r.trace("research_qq_jump_idle", { builder1Idle = st.builder1Idle })
                    return
                end
                -- Research queue is already active / locked -> close drawer cleanly!
                nav.closeQuickQueue(r, anchors, delay + 300)
                return finish(r, "research_busy_or_locked")
            end
            st.phase = st.phase + 1
            if st.phase >= 4 then
                nav.closeQuickQueue(r, anchors, delay + 300)
                return finish(r, "research_qq_timeout")
            end
            return
        end

        -- Clean City HUD: open Left Quick-Queue Drawer
        if nav.isInCity(r, anchors) and nav.hasQuickQueueTab(r, anchors) then
            st.phase = st.phase + 1
            if st.phase <= 2 and nav.openQuickQueue(r, anchors, delay + 550) then
                r.trace("research_open_quick_queue", {})
                return
            end
            return finish(r, "quick_queue_unavailable")
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end
        st.phase = st.phase + 1
        if st.phase >= 4 then
            return finish(r, "research_enter_timeout")
        end
    end)

    rt.state(sTree, function(r)
        -- 0. FREE Alliance Help button on active research bottom bar (`联盟互助`) -> request help immediately & exit!
        if anchors.btn_research_alliance_help_blue
            and r.tapAnchor("btn_research_alliance_help_blue", { quiet = true, afterMs = delay + 550 }) then
            r.resetStagnation()
            if not st.startedAny then
                st.startedAny = true
                if summary then
                    summary.researchStarted = (summary.researchStarted or 0) + 1
                end
            end
            st.startPending = false
            r.trace("research_alliance_help_requested", { count = summary and summary.researchStarted or 1 })
            st.exitTicks = 0
            return sExit
        end

        -- 1. Resource shortage (`获取更多` or `资源不足`) inside Research ->
        -- Wave 54 (Gap #03): prioritize zero-diamond left green batch button (`×54` / `×107`) before single green `使用` or Bag refill!
        if anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }) then
            st.startPending = false
            local hasYellowDiamondOverlay = anchors.btn_diamond_instant_yellow
                and r.exists("btn_diamond_instant_yellow", { quiet = true })
            if not hasYellowDiamondOverlay and (st.getMoreBatchUses or 0) < 4 then
                for _, batchSpec in ipairs({
                    { anchor = "btn_get_more_batch_green_large", tier = "large" },
                    { anchor = "btn_get_more_batch_green", tier = "all" },
                }) do
                    if anchors[batchSpec.anchor] then
                        local bx, by, bm = r.find(batchSpec.anchor, { quiet = true })
                        if bx and not (tracker.isSameSpot(batchSpec.anchor, bx, by) and tracker.streak >= 2) then
                            tracker.tapMatch(r, anchors, batchSpec.anchor, bx, by, bm, delay + 150)
                            st.getMoreBatchUses = (st.getMoreBatchUses or 0) + 1
                            r.resetStagnation()
                            r.trace("shortage_batch_refill", {
                                source = "research",
                                anchor = batchSpec.anchor,
                                tier = batchSpec.tier,
                                batchUses = st.getMoreBatchUses,
                            })
                            return
                        end
                    end
                end
            end
            if not hasYellowDiamondOverlay and st.getMoreUses < 6 and anchors.btn_get_more_use_green_large
                and r.tapAnchor("btn_get_more_use_green_large", { quiet = true, afterMs = math.min(delay, 480) }) then
                st.getMoreUses = st.getMoreUses + 1
                r.resetStagnation()
                r.trace("research_get_more_use_green", { tier = "large", uses = st.getMoreUses })
                return
            end
            if not hasYellowDiamondOverlay and st.getMoreUses < 6 and anchors.btn_get_more_use_green
                and r.tapAnchor("btn_get_more_use_green", { quiet = true, afterMs = math.min(delay, 480) }) then
                st.getMoreUses = st.getMoreUses + 1
                r.resetStagnation()
                r.trace("research_get_more_use_green", { tier = "small", uses = st.getMoreUses })
                return
            end
            if anchors.modal_get_more_close_x
                and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delay + 350 }) then
                tracker.needResourceRefill = true
                r.trace("research_resource_shortage", { usedInVisit = st.getMoreUses, batchUses = st.getMoreBatchUses or 0 })
                st.exitTicks = 0
                return sExit
            end
        end

        if not nav.isOnCityOrWorldHud(r, anchors)
            and anchors.modal_shortage_close_x and r.exists("modal_shortage_close_x", { quiet = true }) then
            st.startPending = false
            tracker.needResourceRefill = true
            r.tapAnchor("modal_shortage_close_x", { quiet = true, afterMs = delay + 350 })
            r.trace("research_resource_shortage", {})
            st.exitTicks = 0
            return sExit
        end

        -- 2. Tech detail modal has safe blue `研究` button -> START RESEARCH (ZERO diamonds!),
        --    then stay in sTree for 1 tick to catch either `获取更多` (shortage refill) OR `联盟互助` (free alliance help)!
        if anchors.btn_research_start_blue then
            local px, py, m = r.find("btn_research_start_blue", { quiet = true })
            if px and st.startAttempts < 3 and not (tracker.isSameSpot("btn_research_start_blue", px, py) and tracker.streak >= 3) then
                tracker.tapMatch(r, anchors, "btn_research_start_blue", px, py, m, delay + 750)
                st.startPending = true
                st.startAttempts = st.startAttempts + 1
                r.resetStagnation()
                r.trace("research_start_tapped", { attempt = st.startAttempts, nodeIdx = st.nodeIdx })
                return
            end
        end

        -- 2b. Previous `研究` tap succeeded (modal closed, no shortage popup, and no `联盟互助` button needed/visible)!
        if st.startPending and anchors.research_screen_marker and r.exists("research_screen_marker", { quiet = true }) then
            st.startPending = false
            st.startedAny = true
            if summary then
                summary.researchStarted = (summary.researchStarted or 0) + 1
            end
            r.trace("research_started", { count = summary and summary.researchStarted or 1, nodeIdx = st.nodeIdx })
            st.exitTicks = 0
            return sExit
        end

        -- 3. Tech detail modal open WITHOUT start button (prereq locked / already researching / maxed)
        local hasPrereqGoto = anchors.btn_research_prereq_goto_blue
            and r.exists("btn_research_prereq_goto_blue", { quiet = true })
        -- Direct zero-switch jump: if we are on the final node (or already jumping) and Builder 1 is IDLE,
        -- tap `前往` immediately on the already-open prereq modal to upgrade `科研所`!
        if hasPrereqGoto and st.builder1Idle
            and (st.jumpingToAcademy or (st.nodeIdx > #CANDIDATE_NODES and st.prereqLockedCount >= 1))
            and r.tapAnchor("btn_research_prereq_goto_blue", { quiet = true, afterMs = delay + 800 }) then
            st.jumpingToAcademy = true
            r.resetStagnation()
            r.trace("research_prereq_goto_academy", { lockedCount = st.prereqLockedCount + 1 })
            return finish(r, "academy_prereq_jump")
        end

        if (anchors.modal_upgrade_close_x and r.exists("modal_upgrade_close_x", { quiet = true }))
            or (anchors.modal_close_x_mid and r.exists("modal_close_x_mid", { quiet = true }))
            or (anchors.chapter_dialog_close and r.exists("chapter_dialog_close", { quiet = true })) then
            if hasPrereqGoto then
                st.prereqLockedCount = st.prereqLockedCount + 1
                local prevCand = CANDIDATE_NODES[st.nodeIdx - 1]
                -- Remember the MOST RECENT prereq-locked node (on the current tab/scroll!) so re-open needs 0 tab switches
                if prevCand and not prevCand.scroll then
                    st.prereqJumpTab = prevCand.tab
                    st.prereqJumpX = prevCand.x
                    st.prereqJumpY = prevCand.y
                end
                r.trace("research_node_prereq_locked", {
                    count = st.prereqLockedCount,
                    node = prevCand and prevCand.name or "unknown",
                })
            end
            if (anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 400 }))
                or (anchors.modal_close_x_mid and r.tapAnchor("modal_close_x_mid", { quiet = true, afterMs = delay + 400 }))
                or (anchors.chapter_dialog_close and r.tapAnchor("chapter_dialog_close", { quiet = true, afterMs = delay + 400 })) then
                r.resetStagnation()
                st.modalTicks = 0
                st.startPending = false
                st.startAttempts = 0
                st.getMoreUses = 0
                return
            end
        end

        -- 4. On Research Tree canvas: select next candidate tech node (switching to 经济/战斗 tab when needed)
        if anchors.research_screen_marker and r.exists("research_screen_marker", { quiet = true }) then
            st.modalTicks = 0
            if st.jumpingToAcademy then
                st.jumpRetries = st.jumpRetries + 1
                if st.jumpRetries > 3 then
                    st.jumpingToAcademy = false
                    st.noEligible = true
                    st.exitTicks = 0
                    return sExit
                end
                if st.prereqJumpTab ~= st.currentTab and TAB_TAPS[st.prereqJumpTab] then
                    local tabTap = TAB_TAPS[st.prereqJumpTab]
                    st.currentTab = st.prereqJumpTab
                    r.resetStagnation()
                    r.tap(tabTap.x, tabTap.y, { attach = "top", label = tabTap.label, afterMs = delay + 550 })
                    return
                end
                r.resetStagnation()
                r.trace("research_reopen_prereq_for_jump", { x = st.prereqJumpX, y = st.prereqJumpY, retry = st.jumpRetries })
                r.tap(st.prereqJumpX, st.prereqJumpY, { attach = "center", label = "research_prereq_reopen", afterMs = delay + 600 })
                return
            end
            if st.nodeIdx > #CANDIDATE_NODES then
                if st.builder1Idle and st.prereqLockedCount >= 2 and st.prereqJumpTab > 0 then
                    st.jumpingToAcademy = true
                    r.resetStagnation()
                    r.trace("research_trigger_academy_upgrade", {
                        prereqLocked = st.prereqLockedCount,
                        tab = st.prereqJumpTab,
                    })
                    if st.prereqJumpTab ~= st.currentTab and TAB_TAPS[st.prereqJumpTab] then
                        local tabTap = TAB_TAPS[st.prereqJumpTab]
                        st.currentTab = st.prereqJumpTab
                        r.tap(tabTap.x, tabTap.y, { attach = "top", label = tabTap.label, afterMs = delay + 550 })
                        return
                    end
                    r.tap(st.prereqJumpX, st.prereqJumpY, { attach = "center", label = "research_prereq_reopen", afterMs = delay + 600 })
                    return
                end
                st.noEligible = true
                r.trace("research_no_eligible_tech", { tried = #CANDIDATE_NODES, prereqLocked = st.prereqLockedCount })
                st.exitTicks = 0
                return sExit
            end
            local cand = CANDIDATE_NODES[st.nodeIdx]
            if cand.tab ~= st.currentTab then
                local tabTap = TAB_TAPS[cand.tab]
                st.currentTab = cand.tab
                r.resetStagnation()
                r.trace("research_switch_tab", { tab = cand.tab })
                r.tap(tabTap.x, tabTap.y, { attach = "top", label = tabTap.label, afterMs = delay + 550 })
                return
            end
            r.resetStagnation()
            st.startPending = false
            st.startAttempts = 0
            st.getMoreUses = 0
            if cand.scroll then
                r.trace("research_scroll_tree", { idx = st.nodeIdx, name = cand.name })
                r.swipe(720, 2250, 720, 950, 450, { attach = "center", label = cand.name, afterMs = delay + 550 })
            else
                r.trace("research_probe_node", { idx = st.nodeIdx, name = cand.name })
                r.tap(cand.x, cand.y, { attach = "center", label = cand.name, afterMs = delay + 600 })
            end
            st.nodeIdx = st.nodeIdx + 1
            return
        end

        -- Grace wait / dismiss transient tech modal before abandoning research tree
        st.modalTicks = st.modalTicks + 1
        if st.modalTicks == 2 then
            r.tap(1260, 720, { attach = "top_right", label = "research_dismiss_modal", afterMs = delay + 400 })
            return
        end
        if st.modalTicks >= 4 then
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            return finish(r, "exited_to_city")
        end
        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 6 then
            return finish(r, "exit_timeout")
        end
    end)

    return sEnter
end

return M
