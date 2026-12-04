-- whiteout/mod_research.lua
-- Composable Academy / Research Center (`科研所` -> `科技研究`) module for Whiteout Survival (com.gof.global).
-- Wave 55 (Gap #02): Visual non-MAX tech node scanner (`research_node_unmaxed`) across Growth (`发展`),
-- Economy (`经济`), and Battle (`战斗`) tabs with bounded vertical scroll (1-2 swipes/tab), skipping MAX
-- and grey locked nodes automatically. Handles zero-diamond green batch shortage refill, Alliance Help,
-- and FREE research speedups, emitting progressionMetrics-aligned `research_started` / `research_busy` / `research_done`.
-- Strictly ZERO diamond spending (never touches yellow `立即完成`!).

local nav = require("whiteout.common_nav")

local M = {}

-- 3 columns x 4 vertical bands in 1440x3200 base coordinates (attach="center") for enumerating ALL visible
-- unmaxed research nodes in a viewport (even when top/left unmaxed nodes are Academy-prereq-locked).
local VISUAL_SCAN_BANDS = {
    { 100, 620, 520, 1260 },
    { 520, 620, 920, 1260 },
    { 920, 620, 1340, 1260 },
    { 100, 1220, 520, 1880 },
    { 520, 1220, 920, 1880 },
    { 920, 1220, 1340, 1880 },
    { 100, 1840, 520, 2500 },
    { 520, 1840, 920, 2500 },
    { 920, 1840, 1340, 2500 },
    { 100, 2460, 520, 2940 },
    { 520, 2460, 920, 2940 },
    { 920, 2460, 1340, 2940 },
}

local TAB_TAPS = {
    [1] = { x = 265, y = 365, label = "research_tab_dev", name = "growth" },
    [2] = { x = 720, y = 365, label = "research_tab_eco", name = "economy" },
    [3] = { x = 1175, y = 365, label = "research_tab_battle", name = "battle" },
}

local MAX_SCROLLS_PER_TAB = 4
local MAX_FREE_RESEARCH_SPEEDUPS = 8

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

    local function newTabStats()
        return {
            [1] = { candidates = 0, tapped = 0, locked = 0, started = 0, greySeen = 0, greyTapped = false, greyNode = nil, emitted = false },
            [2] = { candidates = 0, tapped = 0, locked = 0, started = 0, greySeen = 0, greyTapped = false, greyNode = nil, emitted = false },
            [3] = { candidates = 0, tapped = 0, locked = 0, started = 0, greySeen = 0, greyTapped = false, greyNode = nil, emitted = false },
        }
    end

    local st = {
        phase = 0,
        currentTab = 0,
        scrollIdx = 0,
        triedNodes = {},
        triedCount = 0,
        lastNode = nil,
        modalTicks = 0,
        exitTicks = 0,
        jumpedToBuilding = false,
        builder1Idle = false,
        builder1Busy = false,
        prereqLockedCount = 0,
        prereqJumpTab = 0,
        prereqJumpScroll = 0,
        prereqJumpBand = 0,
        prereqJumpAnchor = nil,
        prereqJumpX = 0,
        prereqJumpY = 0,
        jumpingToAcademy = false,
        jumpRetries = 0,
        startedAny = false,
        startPending = false,
        startAttempts = 0,
        wasBusy = false,
        getMoreUses = 0,
        getMoreBatchUses = 0,
        speedupsUsed = 0,
        noEligible = false,
        prereqLockedBuilderBusy = false,
        tabStats = newTabStats(),
    }

    local function resetLocal()
        st.phase = 0
        st.currentTab = 0
        st.scrollIdx = 0
        st.triedNodes = {}
        st.triedCount = 0
        st.lastNode = nil
        st.modalTicks = 0
        st.exitTicks = 0
        st.jumpedToBuilding = false
        st.builder1Idle = false
        st.builder1Busy = false
        st.prereqLockedCount = 0
        st.prereqJumpTab = 0
        st.prereqJumpScroll = 0
        st.prereqJumpBand = 0
        st.prereqJumpAnchor = nil
        st.prereqJumpX = 0
        st.prereqJumpY = 0
        st.jumpingToAcademy = false
        st.jumpRetries = 0
        st.startedAny = false
        st.startPending = false
        st.startAttempts = 0
        st.wasBusy = false
        st.getMoreUses = 0
        st.getMoreBatchUses = 0
        st.speedupsUsed = 0
        st.noEligible = false
        st.prereqLockedBuilderBusy = false
        st.tabStats = newTabStats()
    end

    -- Wave 56.67 (Section 3.6 Standard Macro Probe): Emit `research_tab_scan_summary` once per visited tab!
    local function emitTabScanSummary(r, tabIdx, reason)
        local ts = st.tabStats and st.tabStats[tabIdx]
        if not ts or ts.emitted then return end
        ts.emitted = true
        local tabMeta = TAB_TAPS[tabIdx]
        local finalReason = reason
        if not finalReason then
            if ts.started > 0 then
                finalReason = "started"
            elseif ts.locked > 0 then
                finalReason = "all_remaining_prereq_locked"
            elseif ts.tapped > 0 then
                finalReason = "tapped_no_start"
            elseif ts.greySeen > 0 then
                finalReason = "grey_locked_only"
            else
                finalReason = "all_maxed_or_none_visible"
            end
        end
        r.trace("research_tab_scan_summary", {
            tab = tabIdx,
            name = tabMeta and tabMeta.name or ("tab" .. tostring(tabIdx)),
            candidates = ts.candidates,
            tapped = ts.tapped,
            locked = ts.locked,
            started = ts.started,
            greyLockedSeen = ts.greySeen,
            reason = finalReason,
        })
    end

    local function finish(r, reason)
        local triggeredCooldown = st.noEligible and not st.startedAny and not st.wasBusy
        local jumpedAcademy = st.jumpingToAcademy
        local started = st.startedAny
        local busy = st.wasBusy
        local prereqLockedBusy = st.prereqLockedBuilderBusy
        local prereqLocked = st.prereqLockedCount
        local tried = st.triedCount
        local builder1Idle = st.builder1Idle
        local builder1Busy = st.builder1Busy
        local finalReason = jumpedAcademy and "academy_prereq_jump"
            or (started and "started")
            or (busy and "busy")
            or (prereqLockedBusy and "prereq_locked_builder_busy")
            or (triggeredCooldown and "no_eligible_tech")
            or reason
        resetLocal()
        tracker.resetStreak()
        tracker.noActionRounds = 0
        if jumpedAcademy and type(onAcademyPrereqJump) == "function" then
            onAcademyPrereqJump(r)
        elseif triggeredCooldown and type(onNoEligibleTech) == "function" then
            onNoEligibleTech(r, {
                reason = finalReason,
                prereqLocked = prereqLocked,
                tried = tried,
                builder1Idle = builder1Idle,
                builder1Busy = builder1Busy,
            })
        end
        r.trace("research_done", {
            reason = finalReason,
            tried = tried,
            prereqLocked = prereqLocked,
        })
        if nextState then return nextState end
        r.succeed("research_complete")
    end

    local function markResearchStarted(r, source)
        if not st.startedAny then
            st.startedAny = true
            if st.tabStats and st.tabStats[st.currentTab] then
                st.tabStats[st.currentTab].started = st.tabStats[st.currentTab].started + 1
            end
            nav.persistDelete(r, "research_prereq_locked_until_ts")
            if summary then
                summary.researchStarted = (summary.researchStarted or 0) + 1
            end
            r.trace("research_started", {
                count = summary and summary.researchStarted or 1,
                source = source or "tree",
                tab = st.currentTab,
                scroll = st.scrollIdx,
                tried = st.triedCount,
            })
            if st.currentTab >= 1 and st.currentTab <= #TAB_TAPS then
                emitTabScanSummary(r, st.currentTab, "started")
            end
        end
    end

    -- Wave 56.35 (ISS-52bb0822): Tap `发展`/`经济`/`战斗` tab anchored relative to live matched
    -- `research_screen_marker` (`≡` icon at y=422 on non-notched 16:9 vs y=555 on 20:9; tabs sit 197*s above `my`)!
    local function tapResearchTab(r, tabTap)
        local mx, my, m = nil, nil, nil
        if anchors and anchors.research_screen_marker then
            mx, my, m = r.find("research_screen_marker", { quiet = true })
        end
        if mx then
            local ms = m and tonumber(m.scaleX)
            local sx = select(1, r.getScale())
            local s = (ms and ms > 0) and ms or ((tonumber(sx) and sx > 0) and sx or 1.0)
            local ty = math.max(40, math.floor(my - 197 * s + 0.5))
            r.tap(math.floor(tabTap.x * s + 0.5), ty, { raw = true, label = tabTap.label, afterMs = delay + 550 })
            return
        end
        r.tap(tabTap.x, tabTap.y, { attach = "top", label = tabTap.label, afterMs = delay + 550 })
    end

    -- Visual banded scanner for non-MAX unlocked tech nodes (`research_node_unmaxed`).
    -- Returns first untried (px, py, match, bandIdx, nodeKey) in current viewport, or nil.
    local function findNextVisualUnmaxedNode(r)
        if not (anchors and anchors.research_node_unmaxed) then
            return nil
        end
        for bandIdx = 1, #VISUAL_SCAN_BANDS do
            local px, py, m = r.find("research_node_unmaxed", {
                quiet = true,
                region = VISUAL_SCAN_BANDS[bandIdx],
            })
            if px then
                local qx = math.floor(px / 90)
                local qy = math.floor(py / 90)
                local nodeKey = tostring(st.currentTab) .. ":" .. tostring(st.scrollIdx) .. ":" .. tostring(qx) .. ":" .. tostring(qy)
                if not st.triedNodes[nodeKey] then
                    return px, py, m, bandIdx, nodeKey
                end
            end
        end
        return nil
    end

    rt.state(sEnter, function(r)
        if anchors.research_screen_marker and r.exists("research_screen_marker", { quiet = true }) then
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
                    and r.exists("quick_queue_builder1_idle_go", { quiet = true }))
                    or (anchors.quick_queue_builder1_idle_go_16x9
                        and r.exists("quick_queue_builder1_idle_go_16x9", { quiet = true }))
                    or false
                st.builder1Busy = (not st.builder1Idle)
                    and ((anchors.quick_queue_builder1_busy_go
                        and r.exists("quick_queue_builder1_busy_go", { quiet = true })) or false)
                if st.builder1Idle then
                    nav.persistDelete(r, "research_prereq_locked_until_ts")
                end
                local prereqUntil = tonumber(nav.persistGet(r, "research_prereq_locked_until_ts"))
                local prereqCacheActive = type(prereqUntil) == "number"
                    and os.time() < prereqUntil
                if anchors.quick_queue_research_idle_go
                    and r.exists("quick_queue_research_idle_go", { quiet = true }) then
                    -- Wave 56.22 (ISS-ef42af76 / ISS-f8f414bf): When Academy was recently confirmed 100% prereq-locked
                    -- AND Builder 1 is still actively busy (`quick_queue_builder1_busy_go`), close Quick-Queue cleanly
                    -- without wasting 30+ actions re-scanning locked tech nodes; auto-unlocks the instant Builder 1 is idle!
                    if prereqCacheActive and st.builder1Busy then
                        st.noEligible = true
                        st.prereqLockedBuilderBusy = true
                        r.trace("research_prereq_locked_builder_busy", {
                            source = "quick_queue_cached",
                            remainingSec = math.max(0, prereqUntil - os.time()),
                            builder1Busy = true,
                        })
                        nav.closeQuickQueue(r, anchors, delay + 300)
                        return finish(r, "prereq_locked_builder_busy")
                    end
                    if r.tapAnchor("quick_queue_research_idle_go", { quiet = true, afterMs = delay + 750 }) then
                        st.jumpedToBuilding = true
                        st.phase = 0
                        tracker.cameraCenteredOnFurnace = false
                        r.trace("research_qq_jump_idle", {
                            builder1Idle = st.builder1Idle,
                            builder1Busy = st.builder1Busy,
                        })
                        return
                    end
                end
                -- Research queue is already active / locked -> emit `research_busy` & close drawer cleanly!
                st.wasBusy = true
                r.trace("research_busy", { source = "quick_queue" })
                nav.closeQuickQueue(r, anchors, delay + 300)
                return finish(r, "busy")
            end
            st.phase = st.phase + 1
            if st.phase >= 4 then
                nav.closeQuickQueue(r, anchors, delay + 300)
                return finish(r, "research_qq_timeout")
            end
            return
        end

        -- Clean City HUD: open Left Quick-Queue Drawer (Wave 56.66: resilient to 1-frame Quick-Queue flicker on 720p!)
        if nav.isInCity(r, anchors) then
            st.phase = st.phase + 1
            if st.phase <= 3 and nav.hasQuickQueueTab(r, anchors) and nav.openQuickQueue(r, anchors, delay + 600) then
                r.trace("research_open_quick_queue", { attempt = st.phase })
                return
            end
            if st.phase == 3 or st.phase == 5 then
                r.tap(20, 1360, { attach = "left", label = "research_open_quick_queue_edge", afterMs = delay + 600 })
                r.resetStagnation()
                r.trace("research_open_quick_queue", { attempt = st.phase, via = "left_edge_fallback" })
                return
            end
            if st.phase >= 6 then
                return finish(r, "quick_queue_unavailable")
            end
            r.sleep(400)
            return
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end
        st.phase = st.phase + 1
        if st.phase >= 6 then
            return finish(r, "research_enter_timeout")
        end
        r.sleep(400)
    end)

    rt.state(sTree, function(r)
        -- 0a. FREE Research Speedup modal (`加速`) -> tap ONLY safe blue `使用` (ZERO diamonds, never `立即完成` or `获取更多`!)
        if anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }) then
            local hasYellowDiamondOverlay = anchors.btn_diamond_instant_yellow
                and r.exists("btn_diamond_instant_yellow", { quiet = true })
            if not hasYellowDiamondOverlay and st.speedupsUsed < MAX_FREE_RESEARCH_SPEEDUPS
                and anchors.btn_speedup_use_blue
                and r.tapAnchor("btn_speedup_use_blue", { quiet = true, afterMs = math.min(delay, 420) }) then
                st.speedupsUsed = st.speedupsUsed + 1
                r.resetStagnation()
                if summary then
                    summary.speedupsUsed = (summary.speedupsUsed or 0) + 1
                end
                r.trace("speedup_item_used", { source = "research", count = st.speedupsUsed })
                return
            end
            if anchors.modal_upgrade_close_x
                and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 350 }) then
                r.trace("research_speedup_close", { used = st.speedupsUsed })
                st.exitTicks = 0
                return sExit
            end
        end

        -- 0b. FREE Alliance Help button on active research bottom bar (`联盟互助`) -> request help immediately!
        if anchors.btn_research_alliance_help_blue
            and r.tapAnchor("btn_research_alliance_help_blue", { quiet = true, afterMs = delay + 550 }) then
            r.resetStagnation()
            if st.startPending then
                markResearchStarted(r, "alliance_help_confirm")
                st.startPending = false
            elseif not st.startedAny then
                st.wasBusy = true
                r.trace("research_busy", { source = "tree_alliance_help_bar" })
            end
            r.trace("research_alliance_help_requested", { count = summary and summary.researchStarted or 1 })
            st.exitTicks = 0
            return sExit
        end

        -- 1. Resource shortage (`获取更多` or `资源不足`) inside Research ->
        -- Wave 54/55 (Gap #03): prioritize zero-diamond left green batch button (`×54` / `×107`) before single green `使用` or Bag refill!
        if anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }) then
            st.startPending = false
            local detectedRes = (anchors.get_more_res_iron and r.exists("get_more_res_iron", { quiet = true }) and "iron")
                or (anchors.get_more_res_coal and r.exists("get_more_res_coal", { quiet = true }) and "coal")
                or nil
            if detectedRes then
                tracker.lastShortageResource = detectedRes
                nav.persistSet(r, "last_shortage_resource", detectedRes)
                nav.persistSet(r, "last_shortage_ts", os.time())
                r.trace("shortage_resource_detected", { resource = detectedRes, source = "research" })
            end
            local refillItemId = detectedRes == "iron" and "resource.iron.box_1k"
                or (detectedRes == "coal" and "resource.coal.box_1k" or "cat.basic_resource")
            local refillPolicyBlocked = false
            local hasYellowDiamondOverlay = anchors.btn_diamond_instant_yellow
                and r.exists("btn_diamond_instant_yellow", { quiet = true })
            if not hasYellowDiamondOverlay and (st.getMoreBatchUses or 0) < 8 then
                for _, batchSpec in ipairs({
                    { anchor = "btn_get_more_batch_green_large", tier = "large" },
                    { anchor = "btn_get_more_batch_green", tier = "all" },
                }) do
                    if anchors[batchSpec.anchor] then
                        local bx, by, bm = r.find(batchSpec.anchor, { quiet = true })
                        if bx and not (tracker.isSameSpot(batchSpec.anchor, bx, by) and tracker.streak >= 6) then
                            local spentOk, spentTag = nav.commitSpend(r, refillItemId, {
                                context = "research",
                                anchor = batchSpec.anchor,
                                tapFn = function()
                                    return tracker.tapMatch(r, anchors, batchSpec.anchor, bx, by, bm, delay + 150)
                                end,
                            })
                            if spentOk then
                                st.getMoreBatchUses = (st.getMoreBatchUses or 0) + 1
                                r.resetStagnation()
                                if summary then
                                    summary.bagItemsUsed = (summary.bagItemsUsed or 0) + 1
                                end
                                r.trace("shortage_batch_refill", {
                                    source = "research",
                                    anchor = batchSpec.anchor,
                                    tier = batchSpec.tier,
                                    batchUses = st.getMoreBatchUses,
                                })
                                r.trace("research_get_more_use_green", { tier = "batch_" .. batchSpec.tier, uses = st.getMoreBatchUses })
                                return
                            elseif spentTag ~= "tap_failed" then
                                refillPolicyBlocked = true
                                break
                            end
                        end
                    end
                end
            end
            if not hasYellowDiamondOverlay and not refillPolicyBlocked and st.getMoreUses < 16 and anchors.btn_get_more_use_green_large
                and r.exists("btn_get_more_use_green_large", { quiet = true }) then
                local spentOk, spentTag = nav.commitSpend(r, refillItemId, {
                    context = "research",
                    anchor = "btn_get_more_use_green_large",
                    tapFn = function()
                        return r.tapAnchor("btn_get_more_use_green_large", { quiet = true, afterMs = math.min(delay, 480) })
                    end,
                })
                if spentOk then
                    st.getMoreUses = st.getMoreUses + 1
                    r.resetStagnation()
                    r.trace("research_get_more_use_green", { tier = "large", uses = st.getMoreUses })
                    return
                elseif spentTag ~= "tap_failed" then
                    refillPolicyBlocked = true
                end
            end
            if not hasYellowDiamondOverlay and not refillPolicyBlocked and st.getMoreUses < 12 and anchors.btn_get_more_use_green
                and r.exists("btn_get_more_use_green", { quiet = true }) then
                local spentOk, spentTag = nav.commitSpend(r, refillItemId, {
                    context = "research",
                    anchor = "btn_get_more_use_green",
                    tapFn = function()
                        return r.tapAnchor("btn_get_more_use_green", { quiet = true, afterMs = math.min(delay, 480) })
                    end,
                })
                if spentOk then
                    st.getMoreUses = st.getMoreUses + 1
                    r.resetStagnation()
                    r.trace("research_get_more_use_green", { tier = "small", uses = st.getMoreUses })
                    return
                elseif spentTag ~= "tap_failed" then
                    refillPolicyBlocked = true
                end
            end
            local stillHasGreenBags = not hasYellowDiamondOverlay and not refillPolicyBlocked and (
                (anchors.btn_get_more_batch_green_large and r.exists("btn_get_more_batch_green_large", { quiet = true }))
                or (anchors.btn_get_more_batch_green and r.exists("btn_get_more_batch_green", { quiet = true }))
                or (anchors.btn_get_more_use_green_large and r.exists("btn_get_more_use_green_large", { quiet = true }))
                or (anchors.btn_get_more_use_green and r.exists("btn_get_more_use_green", { quiet = true }))
            )
            if anchors.modal_get_more_close_x
                and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delay + 350 }) then
                local usedInVisit = st.getMoreUses
                local batchUsesInVisit = st.getMoreBatchUses or 0
                st.getMoreUses = 0
                st.getMoreBatchUses = 0
                tracker.resetStreak()
                if stillHasGreenBags then
                    -- Per-visit safety cap reached while FREE green bags STILL exist -> do NOT falsely mark resource shortage!
                    r.trace("research_get_more_visit_cap", {
                        usedInVisit = usedInVisit,
                        batchUses = batchUsesInVisit,
                        stillHasGreenBags = true,
                    })
                    return
                end
                tracker.needResourceRefill = true
                r.trace("research_resource_shortage", { usedInVisit = usedInVisit, batchUses = batchUsesInVisit })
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

        -- 2. Tech detail modal has safe blue `研究` button (strictly gated on `modal_upgrade_close_x`, no diamond
        --    instant-finish, AND strictly right half `px >= 0.48 * devW` so left yellow `立即完成` can NEVER be tapped!)
        --    Wave 56.66 (ISS-66092718 / ISS-74ed1516): supports BOTH `btn_research_start_blue` AND 0.5x/3-res clock+blue `btn_research_start_blue_720p`!
        local hasDiamondOverlay = anchors.btn_diamond_instant_yellow
            and r.exists("btn_diamond_instant_yellow", { quiet = true })
        local onTechDetailModal = anchors.modal_upgrade_close_x
            and r.exists("modal_upgrade_close_x", { quiet = true })
        if onTechDetailModal and not hasDiamondOverlay and st.startAttempts < 3 then
            local devW = 1440
            if type(getScreenSize) == "function" then
                local gw = select(1, getScreenSize())
                if type(gw) == "number" and gw > 0 then devW = gw end
            end
            local startAnchor, px, py, m = nil, nil, nil, nil
            for _, candName in ipairs({ "btn_research_start_blue", "btn_research_start_blue_720p" }) do
                if anchors[candName] then
                    local fx, fy, fm = r.find(candName, { quiet = true })
                    if fx and fx >= (0.48 * devW) then
                        startAnchor, px, py, m = candName, fx, fy, fm
                        break
                    end
                end
            end
            if px and startAnchor and not (tracker.isSameSpot(startAnchor, px, py) and tracker.streak >= 3) then
                tracker.tapMatch(r, anchors, startAnchor, px, py, m, delay + 750)
                st.startPending = true
                st.startAttempts = st.startAttempts + 1
                r.resetStagnation()
                r.trace("research_start_tapped", {
                    anchor = startAnchor,
                    attempt = st.startAttempts,
                    tab = st.currentTab,
                    scroll = st.scrollIdx,
                })
                return
            end
        end

        -- 2b. Previous `研究` tap succeeded (modal closed, no shortage popup, and no `联盟互助` button needed/visible)!
        if st.startPending and anchors.research_screen_marker and r.exists("research_screen_marker", { quiet = true }) then
            st.startPending = false
            markResearchStarted(r, "modal_closed")
            st.exitTicks = 0
            return sExit
        end

        -- 3. Tech detail modal open WITHOUT start button (prereq locked / already researching / maxed)
        local hasPrereqGoto = anchors.btn_research_prereq_goto_blue
            and r.exists("btn_research_prereq_goto_blue", { quiet = true })
        -- Direct zero-switch jump if already jumping to Academy upgrade
        if hasPrereqGoto and st.builder1Idle and st.jumpingToAcademy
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
                if st.tabStats and st.tabStats[st.currentTab] then
                    st.tabStats[st.currentTab].locked = st.tabStats[st.currentTab].locked + 1
                end
                if st.lastNode and (st.lastNode.scroll == 0 or st.prereqJumpTab == 0) then
                    st.prereqJumpTab = st.lastNode.tab
                    st.prereqJumpScroll = st.lastNode.scroll or 0
                    st.prereqJumpBand = st.lastNode.band or 0
                    st.prereqJumpAnchor = st.lastNode.anchor or "research_node_unmaxed"
                    st.prereqJumpX = st.lastNode.x
                    st.prereqJumpY = st.lastNode.y
                end
                r.trace("research_node_prereq_locked", {
                    count = st.prereqLockedCount,
                    tab = st.currentTab,
                    scroll = st.scrollIdx,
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
                st.getMoreBatchUses = 0
                return
            end
        end

        -- 4. On Research Tree canvas: visually locate next UNMAXED unlocked node (`research_node_unmaxed`)
        --    across Growth (1) -> Economy (2) -> Battle (3) with up to 2 vertical swipes per tab!
        if anchors.research_screen_marker and r.exists("research_screen_marker", { quiet = true }) then
            st.modalTicks = 0
            if st.jumpingToAcademy then
                st.jumpRetries = st.jumpRetries + 1
                if st.jumpRetries > 5 then
                    st.jumpingToAcademy = false
                    st.noEligible = true
                    st.exitTicks = 0
                    return sExit
                end
                if st.prereqJumpTab ~= st.currentTab and TAB_TAPS[st.prereqJumpTab] then
                    local tabTap = TAB_TAPS[st.prereqJumpTab]
                    st.currentTab = st.prereqJumpTab
                    st.scrollIdx = 0
                    r.resetStagnation()
                    tapResearchTab(r, tabTap)
                    return
                end
                if st.scrollIdx < (st.prereqJumpScroll or 0) then
                    st.scrollIdx = st.scrollIdx + 1
                    r.resetStagnation()
                    r.swipe(720, 2250, 720, 1050, 450, {
                        attach = "center",
                        label = "research_prereq_scroll_" .. tostring(st.scrollIdx),
                        afterMs = delay + 550,
                    })
                    return
                end
                -- Re-find via `research_node_unmaxed` OR `research_node_locked_grey` + `tracker.tapMatch`
                -- so cross-res scaling and `tapOffset` (e.g. `{-60, -137}` for grey locked nodes!) are ALWAYS honored!
                local jx, jy, jm, jAnchor = nil, nil, nil, nil
                if st.prereqJumpAnchor == "research_node_locked_grey" and anchors.research_node_locked_grey then
                    jx, jy, jm = r.find("research_node_locked_grey", { quiet = true })
                    if jx then jAnchor = "research_node_locked_grey" end
                end
                if not jx and anchors.research_node_unmaxed then
                    if st.prereqJumpBand and VISUAL_SCAN_BANDS[st.prereqJumpBand] then
                        jx, jy, jm = r.find("research_node_unmaxed", {
                            quiet = true,
                            region = VISUAL_SCAN_BANDS[st.prereqJumpBand],
                        })
                    end
                    if not jx then
                        jx, jy, jm = r.find("research_node_unmaxed", { quiet = true })
                    end
                    if jx then jAnchor = "research_node_unmaxed" end
                end
                if not jx and anchors.research_node_locked_grey then
                    jx, jy, jm = r.find("research_node_locked_grey", { quiet = true })
                    if jx then jAnchor = "research_node_locked_grey" end
                end
                r.resetStagnation()
                if jx and jAnchor then
                    r.trace("research_reopen_prereq_for_jump", {
                        tab = st.currentTab,
                        scroll = st.scrollIdx,
                        band = st.prereqJumpBand,
                        anchor = jAnchor,
                        x = jx,
                        y = jy,
                        retry = st.jumpRetries,
                    })
                    tracker.tapMatch(r, anchors, jAnchor, jx, jy, jm, delay + 600)
                else
                    local fbAnchor = st.prereqJumpAnchor or "research_node_unmaxed"
                    r.trace("research_reopen_prereq_for_jump", {
                        tab = st.currentTab,
                        scroll = st.scrollIdx,
                        anchor = fbAnchor,
                        x = st.prereqJumpX,
                        y = st.prereqJumpY,
                        retry = st.jumpRetries,
                        fallback = true,
                    })
                    tracker.tapMatch(r, anchors, fbAnchor, st.prereqJumpX, st.prereqJumpY, nil, delay + 600)
                end
                return
            end

            -- Start on Tab 1 (发展 / Growth — Tool Enhancement & Construction Speed!)
            if st.currentTab == 0 then
                st.currentTab = 1
                st.scrollIdx = 0
                local tabTap = TAB_TAPS[1]
                r.resetStagnation()
                r.trace("research_switch_tab", { tab = 1, name = tabTap.name })
                tapResearchTab(r, tabTap)
                return
            end

            -- Visual scan of current viewport across all 12 grid bands (never taps MAX or grey locked nodes first!)
            local curTabStats = st.tabStats and st.tabStats[st.currentTab]
            local nx, ny, nm, bandIdx, nodeKey = findNextVisualUnmaxedNode(r)
            if nx then
                st.triedNodes[nodeKey] = true
                st.triedCount = st.triedCount + 1
                if curTabStats then
                    curTabStats.candidates = curTabStats.candidates + 1
                    curTabStats.tapped = curTabStats.tapped + 1
                end
                st.lastNode = { tab = st.currentTab, scroll = st.scrollIdx, band = bandIdx, anchor = "research_node_unmaxed", x = nx, y = ny, key = nodeKey }
                st.startPending = false
                st.startAttempts = 0
                st.getMoreUses = 0
                st.getMoreBatchUses = 0
                r.resetStagnation()
                tracker.tapMatch(r, anchors, "research_node_unmaxed", nx, ny, nm, delay + 600)
                r.trace("research_visual_node_tap", {
                    tab = st.currentTab,
                    scroll = st.scrollIdx,
                    band = bandIdx,
                    x = nx,
                    y = ny,
                    tried = st.triedCount,
                })
                return
            end

            -- Wave 56.67 (RESEARCH_TAB_STARVATION): Record visible grey Academy-locked tech nodes (`research_node_locked_grey`)
            -- while scrolling, so if ALL unlocked nodes on this tab are MAX we probe 1 grey locked node to confirm Academy prereq lock!
            if curTabStats and curTabStats.tapped == 0 and not curTabStats.greyTapped
                and anchors.research_node_locked_grey then
                local gx, gy, gm = r.find("research_node_locked_grey", { quiet = true })
                if gx then
                    curTabStats.greySeen = curTabStats.greySeen + 1
                    if not curTabStats.greyNode then
                        curTabStats.greyNode = { x = gx, y = gy, m = gm, scroll = st.scrollIdx }
                    end
                    -- If we already reached bottom of bounded scroll or found a grey locked node with 0 bright nodes on scroll >= 2,
                    -- probe it ONCE immediately while it's in the live viewport!
                    if st.scrollIdx >= 2 then
                        curTabStats.greyTapped = true
                        curTabStats.candidates = curTabStats.candidates + 1
                        curTabStats.tapped = curTabStats.tapped + 1
                        st.triedCount = st.triedCount + 1
                        st.lastNode = { tab = st.currentTab, scroll = st.scrollIdx, band = 0, anchor = "research_node_locked_grey", x = gx, y = gy, key = "grey:" .. tostring(st.currentTab) }
                        st.startPending = false
                        st.startAttempts = 0
                        r.resetStagnation()
                        tracker.tapMatch(r, anchors, "research_node_locked_grey", gx, gy, gm, delay + 600)
                        r.trace("research_visual_node_tap", {
                            tab = st.currentTab,
                            scroll = st.scrollIdx,
                            band = 0,
                            kind = "grey_locked_probe",
                            x = gx,
                            y = gy,
                            tried = st.triedCount,
                        })
                        return
                    end
                end
            end

            -- No untried unmaxed node in visible viewport -> bounded vertical scroll (up to 4 swipes/tab so Lv.13-15 Tab 1 reaches Tier III/IV!)
            if st.scrollIdx < MAX_SCROLLS_PER_TAB then
                st.scrollIdx = st.scrollIdx + 1
                r.resetStagnation()
                r.trace("research_scroll_tree", { tab = st.currentTab, scroll = st.scrollIdx })
                r.swipe(720, 2250, 720, 1050, 450, {
                    attach = "center",
                    label = "research_scroll_down_" .. tostring(st.currentTab) .. "_" .. tostring(st.scrollIdx),
                    afterMs = delay + 550,
                })
                return
            end

            -- Before leaving this tab: if 0 bright nodes were tapped and a grey locked node was seen in this viewport,
            -- probe `curTabStats.greyNode` cleanly once to confirm Academy prerequisite lock!
            if curTabStats and curTabStats.tapped == 0 and not curTabStats.greyTapped
                and curTabStats.greyNode and curTabStats.greyNode.scroll == st.scrollIdx
                and anchors.research_node_locked_grey then
                local gn = curTabStats.greyNode
                curTabStats.greyTapped = true
                curTabStats.candidates = curTabStats.candidates + 1
                curTabStats.tapped = curTabStats.tapped + 1
                st.triedCount = st.triedCount + 1
                st.lastNode = { tab = st.currentTab, scroll = st.scrollIdx, band = 0, anchor = "research_node_locked_grey", x = gn.x, y = gn.y, key = "grey:" .. tostring(st.currentTab) }
                st.startPending = false
                st.startAttempts = 0
                r.resetStagnation()
                tracker.tapMatch(r, anchors, "research_node_locked_grey", gn.x, gn.y, gn.m, delay + 600)
                r.trace("research_visual_node_tap", {
                    tab = st.currentTab,
                    scroll = st.scrollIdx,
                    band = 0,
                    kind = "grey_locked_probe",
                    x = gn.x,
                    y = gn.y,
                    tried = st.triedCount,
                })
                return
            end

            -- Exhausted scrolls on current tab -> emit Section 3.6 `research_tab_scan_summary` and advance to next tab!
            emitTabScanSummary(r, st.currentTab)
            if st.currentTab < #TAB_TAPS then
                st.currentTab = st.currentTab + 1
                st.scrollIdx = 0
                local tabTap = TAB_TAPS[st.currentTab]
                r.resetStagnation()
                r.trace("research_switch_tab", { tab = st.currentTab, name = tabTap.name })
                tapResearchTab(r, tabTap)
                return
            end

            -- All 3 tabs scanned with bounded scrolling: trigger Academy upgrade if Builder 1 idle & prereq-locked
            if st.builder1Idle and st.prereqLockedCount >= 1 and st.prereqJumpTab > 0 then
                st.jumpingToAcademy = true
                st.jumpRetries = 0
                r.resetStagnation()
                r.trace("research_trigger_academy_upgrade", {
                    prereqLocked = st.prereqLockedCount,
                    tab = st.prereqJumpTab,
                    scroll = st.prereqJumpScroll,
                })
                if st.prereqJumpTab ~= st.currentTab and TAB_TAPS[st.prereqJumpTab] then
                    local tabTap = TAB_TAPS[st.prereqJumpTab]
                    st.currentTab = st.prereqJumpTab
                    st.scrollIdx = 0
                    tapResearchTab(r, tabTap)
                    return
                end
                if st.scrollIdx == (st.prereqJumpScroll or 0) then
                    local jx, jy, jm, jAnchor = nil, nil, nil, nil
                    if st.prereqJumpAnchor == "research_node_locked_grey" and anchors.research_node_locked_grey then
                        jx, jy, jm = r.find("research_node_locked_grey", { quiet = true })
                        if jx then jAnchor = "research_node_locked_grey" end
                    end
                    if not jx and anchors.research_node_unmaxed then
                        if st.prereqJumpBand and VISUAL_SCAN_BANDS[st.prereqJumpBand] then
                            jx, jy, jm = r.find("research_node_unmaxed", {
                                quiet = true,
                                region = VISUAL_SCAN_BANDS[st.prereqJumpBand],
                            })
                        end
                        if not jx then
                            jx, jy, jm = r.find("research_node_unmaxed", { quiet = true })
                        end
                        if jx then jAnchor = "research_node_unmaxed" end
                    end
                    if not jx and anchors.research_node_locked_grey then
                        jx, jy, jm = r.find("research_node_locked_grey", { quiet = true })
                        if jx then jAnchor = "research_node_locked_grey" end
                    end
                    if jx and jAnchor then
                        tracker.tapMatch(r, anchors, jAnchor, jx, jy, jm, delay + 600)
                        return
                    end
                end
                -- Otherwise let the next tick in `st.jumpingToAcademy` switch/scroll/reopen cleanly
                return
            end

            st.noEligible = true
            -- Wave 56.51 (mumu2 ISS-dc496ac4): When all 3 tabs have been scanned (`tried >= 3`) and ZERO nodes
            -- offered `btn_research_start_blue`, every remaining tech at this Furnace/Academy level is prerequisite-locked
            -- (even if `btn_prereq_goto_blue` y1=2000 missed on 720p). Apply a 1800s prereq lock so `guide_research_screen_handoff`
            -- does not bounce `research` back in prematurely!
            local allPrereqLocked = ((st.prereqLockedCount >= 1 and st.prereqLockedCount >= st.triedCount)
                or (st.triedCount >= 3 and not st.startedAny))
                and not st.builder1Idle
            if allPrereqLocked then
                st.prereqLockedBuilderBusy = true
                nav.persistSet(r, "research_prereq_locked_until_ts", os.time() + (st.builder1Busy and 3600 or 1800))
                r.trace("research_prereq_locked_builder_busy", {
                    source = "tree_scan",
                    tried = st.triedCount,
                    prereqLocked = st.prereqLockedCount,
                    builder1Busy = st.builder1Busy,
                })
            else
                r.trace("research_no_eligible_tech", {
                    tried = st.triedCount,
                    prereqLocked = st.prereqLockedCount,
                    builder1Idle = st.builder1Idle,
                    builder1Busy = st.builder1Busy,
                })
            end
            st.exitTicks = 0
            return sExit
        end

        -- Grace wait / dismiss transient tech modal before abandoning research tree
        st.modalTicks = st.modalTicks + 1
        if st.modalTicks == 2 then
            if not (anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 400 })) then
                r.tap(640, 520, { attach = "top", label = "research_dismiss_modal", afterMs = delay + 400 })
            end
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
