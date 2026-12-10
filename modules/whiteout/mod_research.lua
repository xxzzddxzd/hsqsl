-- whiteout/mod_research.lua
-- Composable Academy / Research Center (`科研所` -> `科技研究`) module for Whiteout Survival (com.gof.global).
-- Wave 55 (Gap #02): Visual non-MAX tech node scanner (`research_node_unmaxed`) across Growth (`发展`),
-- Economy (`经济`), and Battle (`战斗`) tabs with bounded vertical scroll (1-2 swipes/tab), skipping MAX
-- and grey locked nodes automatically. Handles zero-diamond green batch shortage refill, Alliance Help,
-- and FREE research speedups, emitting progressionMetrics-aligned `research_started` / `research_busy` / `research_done`.
-- Strictly ZERO diamond spending (never touches yellow `立即完成`!).

local nav = require("whiteout.common_nav")
local sharedQueue = require("whiteout.shared_queue")
local modCityOps = require("whiteout.mod_city_ops")

local M = {}

-- 3 columns x 4 vertical bands in 1440x3200 base coordinates (attach="center") for enumerating ALL visible
-- unmaxed research nodes in a viewport (even when top/left unmaxed nodes are Academy-prereq-locked).
local VISUAL_SCAN_BANDS = {
    { 100, 560, 520, 1260 },
    { 520, 560, 920, 1260 },
    { 920, 560, 1340, 1260 },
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
    [3] = { x = 1130, y = 365, label = "research_tab_battle", name = "battle" },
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
    local onBusy = opts.onBusy
    local onQuickQueueBusyHandoff = opts.onQuickQueueBusyHandoff
    local onFinish = opts.onFinish
    local shouldYieldForSliceBudget = opts.shouldYieldForSliceBudget
    local onSliceBudgetYield = opts.onSliceBudgetYield
    local ignorePrereqCache = opts.ignorePrereqCache == true
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sTree = prefix .. "_tree"
    local sExit = prefix .. "_exit"

    local function newTabStats()
        return {
            [1] = { candidates = 0, tapped = 0, locked = 0, started = 0, maxed = 0, greySeen = 0, greyTapped = false, greyNode = nil, emptyScrollStreak = 0, emitted = false },
            [2] = { candidates = 0, tapped = 0, locked = 0, started = 0, maxed = 0, greySeen = 0, greyTapped = false, greyNode = nil, emptyScrollStreak = 0, emitted = false },
            [3] = { candidates = 0, tapped = 0, locked = 0, started = 0, maxed = 0, greySeen = 0, greyTapped = false, greyNode = nil, emptyScrollStreak = 0, emitted = false },
        }
    end

    local st = {
        phase = 0,
        tabSwitchTries = 0,
        currentTab = 0,
        scrollIdx = 0,
        triedNodes = {},
        tabTriedCoords = {},
        preSwipeCoords = nil,
        preSwipeTab = 0,
        triedCount = 0,
        maxedCount = 0,
        lastNode = nil,
        modalTicks = 0,
        modalCloseRetries = 0,
        exitTicks = 0,
        jumpedToBuilding = false,
        builder1Idle = false,
        builder1Busy = false,
        prereqLockedCount = 0,
        prereqJumpTab = 0,
        prereqJumpScroll = 0,
        prereqJumpBand = 0,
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
        edgeFallbackTapped = false,
        openTapped = false,
        openSettleTicks = 0,
        enterModalDismisses = 0,
        triedFrostCitySwitch = false,
        frostCitySwitchTries = 0,
        frostCitySwitchSettle = 0,
        hadCandidateOnScroll = false,
        sliceBudgetYielded = false,
        sliceBudgetReason = nil,
        tabStats = newTabStats(),
    }

    local function resetLocal()
        st.phase = 0
        st.tabSwitchTries = 0
        st.currentTab = 0
        st.scrollIdx = 0
        st.triedNodes = {}
        st.tabTriedCoords = {}
        st.preSwipeCoords = nil
        st.preSwipeTab = 0
        st.triedCount = 0
        st.maxedCount = 0
        st.lastNode = nil
        st.modalTicks = 0
        st.modalCloseRetries = 0
        st.exitTicks = 0
        st.jumpedToBuilding = false
        st.builder1Idle = false
        st.builder1Busy = false
        st.prereqLockedCount = 0
        st.prereqJumpTab = 0
        st.prereqJumpScroll = 0
        st.prereqJumpBand = 0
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
        st.edgeFallbackTapped = false
        st.openTapped = false
        st.openSettleTicks = 0
        st.enterModalDismisses = 0
        st.triedFrostCitySwitch = false
        st.frostCitySwitchTries = 0
        st.frostCitySwitchSettle = 0
        st.hadCandidateOnScroll = false
        st.sliceBudgetYielded = false
        st.sliceBudgetReason = nil
        st.tabStats = newTabStats()
    end

    -- Wave 56.76 + Wave 56.77 (Ops Wave 41/42): Bounded per-tab prereq-locked cache (`research_tab_locked_until_v1_<tab>`,
    -- 3600s when Builder 1 is busy / 1800s otherwise). Auto-clears whenever Builder 1 becomes idle, any research starts,
    -- or `ignorePrereqCache=true` so newly unlocked Academy tiers are ALWAYS rescanned immediately while confirmed
    -- prereq-locked tabs emit clean `research_tab_skipped` (`busy_lock`)!
    local TAB_PREREQ_LOCK_TTL_SEC = 1800
    local TAB_PREREQ_LOCK_BUSY_TTL_SEC = 3600
    local function clearAllPerTabPrereqLocks(r)
        for ti = 1, #TAB_TAPS do
            nav.persistDelete(r, "research_tab_locked_until_v1_" .. tostring(ti))
        end
    end

    local function getPerTabPrereqLockRemSec(r, tabIdx)
        if ignorePrereqCache then
            return 0
        end
        local ts = tonumber(nav.persistGet(r, "research_tab_locked_until_v1_" .. tostring(tabIdx)))
        if type(ts) == "number" and ts > os.time() then
            return math.max(1, ts - os.time())
        end
        return 0
    end

    local function allPerTabPrereqLocked(r)
        if ignorePrereqCache then
            return false, 0
        end
        local minRem = nil
        for ti = 1, #TAB_TAPS do
            local rem = getPerTabPrereqLockRemSec(r, ti)
            if rem <= 0 then
                return false, 0
            end
            if not minRem or rem < minRem then
                minRem = rem
            end
        end
        return true, minRem or 0
    end

    local function isTabConfirmedPrereqLocked(ts)
        if not ts or ts.started > 0 or ts.locked < 1 then
            return false
        end
        if ts.candidates == 0 and ts.greySeen >= 1 then
            return true
        end
        local nonMaxed = math.max(0, (ts.candidates or 0) - (ts.maxed or 0))
        return nonMaxed >= 1 and ts.locked >= nonMaxed
    end

    local function maybeCacheTabPrereqLock(r, tabIdx)
        if ignorePrereqCache then return 0 end
        local ts = st.tabStats and st.tabStats[tabIdx]
        if not isTabConfirmedPrereqLocked(ts) then return 0 end
        local ttl = st.builder1Busy and TAB_PREREQ_LOCK_BUSY_TTL_SEC or TAB_PREREQ_LOCK_TTL_SEC
        nav.persistSet(r, "research_tab_locked_until_v1_" .. tostring(tabIdx), os.time() + ttl)
        return ttl
    end

    -- Wave 56.67 + Wave 56.69 + Wave 56.77 + Wave 56.85 (Section 3.6 Standard Macro Probe): Emit `research_tab_scan_summary`
    -- (or `research_tab_skipped` whenever a tab has 0 bright unmaxed nodes + visually confirmed `btn_research_prereq_goto_blue`
    -- on a grey Academy-locked node — including right before `research_trigger_academy_upgrade`, while preserving regression
    -- detection whenever `locked == 0`!).
    local function emitTabScanSummary(r, tabIdx, reason, cachedTtlSec)
        local ts = st.tabStats and st.tabStats[tabIdx]
        if not ts or ts.emitted then return end
        ts.emitted = true
        local tabMeta = TAB_TAPS[tabIdx]
        if not reason and ts.started == 0 and ts.candidates == 0 and ts.locked >= 1 and ts.greySeen >= 1 then
            r.trace("research_tab_skipped", {
                tab = tabIdx,
                name = tabMeta and tabMeta.name or ("tab" .. tostring(tabIdx)),
                reason = "all_remaining_prereq_locked",
                locked = ts.locked,
                greyLockedSeen = ts.greySeen,
                builder1Busy = st.builder1Busy == true,
                builder1Idle = st.builder1Idle == true,
                cachedTtlSec = tonumber(cachedTtlSec) or 0,
            })
            return
        end
        local finalReason = reason
        if not finalReason then
            if ts.started > 0 then
                finalReason = "started"
            elseif ts.locked > 0 then
                finalReason = "all_remaining_prereq_locked"
            elseif ts.greySeen > 0 then
                finalReason = "grey_locked_only"
            elseif ts.tapped > 0 and (ts.maxed or 0) >= ts.tapped then
                finalReason = "all_maxed_or_none_visible"
            elseif ts.tapped > 0 then
                finalReason = "tapped_no_start"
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
            maxed = ts.maxed or 0,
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
        local sliceBudgetYielded = st.sliceBudgetYielded
        local sliceBudgetReason = st.sliceBudgetReason
        local prereqLocked = st.prereqLockedCount
        local tried = st.triedCount
        local builder1Idle = st.builder1Idle
        local builder1Busy = st.builder1Busy
        local finalReason = jumpedAcademy and "academy_prereq_jump"
            or (started and "started")
            or (sliceBudgetYielded and (sliceBudgetReason or "slice_budget_busy"))
            or (prereqLockedBusy and "prereq_locked_builder_busy")
            or (busy and "busy")
            or (triggeredCooldown and "no_eligible_tech")
            or reason
        resetLocal()
        tracker.resetStreak()
        tracker.noActionRounds = 0
        if jumpedAcademy and type(onAcademyPrereqJump) == "function" then
            onAcademyPrereqJump(r)
        elseif started and type(onBusy) == "function" then
            -- Wave 56.85 (Ops Wave 50 / ISS-6ccce534 hsqsl#114): Immediately mark Research busy when a new tech
            -- starts (including after zero-close `qq_open_handoff`, which cleared cooldown prior to entry!), so
            -- `autoloop_hub` NEVER re-dispatches `research` 1 round later just to bounce Quick-Queue on `research_busy`!
            onBusy(r, "research_started", 300)
        elseif sliceBudgetYielded and type(onSliceBudgetYield) == "function" then
            onSliceBudgetYield(r, finalReason)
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
        if type(onFinish) == "function" then
            onFinish(finalReason)
        end
        if nextState then return nextState end
        r.succeed("research_complete")
    end

    -- Wave 56.105 (Ops Wave 70 / mumu2_20261209_233821_53c7): Yield cleanly back to City HUD via `sExit` before
    -- slice cutoff with a busy-neutral non-poisoning reason (`prereq_locked_slice_budget` / `slice_budget_busy`)
    -- instead of truncating mid-tree scan inside `loop_research_tree`!
    local function tryYieldForSliceBudget(r, phase)
        if type(shouldYieldForSliceBudget) ~= "function" or not shouldYieldForSliceBudget() then
            return false
        end
        local yieldReason = (st.prereqLockedCount > 0) and "prereq_locked_slice_budget" or "slice_budget_busy"
        st.sliceBudgetYielded = true
        st.sliceBudgetReason = yieldReason
        r.trace("research_slice_budget_yield", {
            tab = st.currentTab,
            scroll = st.scrollIdx,
            phase = phase or "tree",
            prereqLocked = st.prereqLockedCount,
            tried = st.triedCount,
            reason = yieldReason,
        })
        st.exitTicks = 0
        return true
    end

    local function markResearchStarted(r, source)
        if not st.startedAny then
            st.startedAny = true
            if st.tabStats and st.tabStats[st.currentTab] then
                st.tabStats[st.currentTab].started = st.tabStats[st.currentTab].started + 1
            end
            nav.persistDelete(r, "research_prereq_locked_until_ts_v2")
            -- Wave 56.85 (Ops Wave 50 / ISS-6ccce534 hsqsl#114): Starting a tech in Tab 2/3 does NOT upgrade the
            -- Academy building! Clear ONLY the current tab's lock so confirmed Academy-prereq-locked sibling tabs
            -- (e.g. Tab 1 `growth` with `maxed=1, locked=2`) stay cached across research cycles!
            if st.currentTab and st.currentTab >= 1 then
                nav.persistDelete(r, "research_tab_locked_until_v1_" .. tostring(st.currentTab))
            end
            -- Wave 56.73 (ISS-db1e1385): Starting/completing tech can shift the game's Tier auto-scroll viewport,
            -- so invalidate the TTL-bounded MAX-node coordinate cache whenever a research starts cleanly!
            nav.persistDelete(r, "research_maxed_nodes_v2")
            nav.persistDelete(r, "research_maxed_nodes_v2_ts")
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

    -- Wave 56.72 + Wave 56.73 (ISS-358bfb01 / ISS-db1e1385): TTL-bounded (1800s) persisted cache of confirmed MAXed
    -- tech nodes (`research_maxed_nodes_v2`, auto-cleared on `research_started`). Cleanly bypasses any stale v1 entries
    -- left by the legacy 720p MAX false-hit bug and prevents Tier auto-scroll shifts from ever starving a screen bucket!
    local MAXED_CACHE_TTL_SEC = 1800
    local function loadPersistedMaxedNodes(r)
        local map = {}
        local ts = tonumber(nav.persistGet(r, "research_maxed_nodes_v2_ts"))
        if type(ts) == "number" and (os.time() - ts) > MAXED_CACHE_TTL_SEC then
            nav.persistDelete(r, "research_maxed_nodes_v2")
            nav.persistDelete(r, "research_maxed_nodes_v2_ts")
            return map
        end
        local raw = nav.persistGet(r, "research_maxed_nodes_v2")
        if type(raw) == "string" and raw ~= "" then
            for tok in string.gmatch(raw, "[^|]+") do
                if tok ~= "" then
                    map[tok] = true
                end
            end
        end
        return map
    end

    local function rememberPersistedMaxedNode(r, nodeKey)
        if type(nodeKey) ~= "string" or nodeKey == "" then return end
        local raw = nav.persistGet(r, "research_maxed_nodes_v2")
        local list, seen = {}, {}
        if type(raw) == "string" and raw ~= "" then
            for tok in string.gmatch(raw, "[^|]+") do
                if tok ~= "" and not seen[tok] then
                    seen[tok] = true
                    list[#list + 1] = tok
                end
            end
        end
        if not seen[nodeKey] then
            list[#list + 1] = nodeKey
            while #list > 64 do
                table.remove(list, 1)
            end
            nav.persistSet(r, "research_maxed_nodes_v2", table.concat(list, "|"))
            nav.persistSet(r, "research_maxed_nodes_v2_ts", os.time())
        end
    end

    -- Collect all currently visible `research_node_unmaxed` coordinates across the 12 grid bands
    -- (used for bottom-of-tree / stuck-scroll detection to prevent ISS-85253521 period-3 swipe loops!).
    local function collectVisibleUnmaxedCoords(r)
        local coords = {}
        if not (anchors and anchors.research_node_unmaxed) then
            return coords
        end
        for bandIdx = 1, #VISUAL_SCAN_BANDS do
            local px, py = r.find("research_node_unmaxed", {
                quiet = true,
                region = VISUAL_SCAN_BANDS[bandIdx],
            })
            if px then
                local dup = false
                for i = 1, #coords do
                    if math.abs(coords[i].x - px) <= 28 and math.abs(coords[i].y - py) <= 28 then
                        dup = true
                        break
                    end
                end
                if not dup then
                    coords[#coords + 1] = { x = px, y = py, band = bandIdx }
                end
            end
        end
        return coords
    end

    local function isScrollUnchanged(prevCoords, curCoords)
        if type(prevCoords) ~= "table" or #prevCoords == 0 or type(curCoords) ~= "table" or #curCoords == 0 then
            return false
        end
        for i = 1, #curCoords do
            local c = curCoords[i]
            local matchedPrev = false
            for j = 1, #prevCoords do
                local p = prevCoords[j]
                if math.abs(c.x - p.x) <= 28 and math.abs(c.y - p.y) <= 28 then
                    matchedPrev = true
                    break
                end
            end
            if not matchedPrev then
                return false
            end
        end
        return true
    end

    local function wasTriedAtSameSpotPrevScroll(tabIdx, px, py, curScroll)
        local list = st.tabTriedCoords and st.tabTriedCoords[tabIdx]
        if type(list) ~= "table" then return false end
        for i = 1, #list do
            local item = list[i]
            if item.scroll == (curScroll - 1)
                and math.abs(item.x - px) <= 28 and math.abs(item.y - py) <= 28 then
                return true
            end
        end
        return false
    end

    local function recordTriedCoord(tabIdx, px, py, curScroll)
        st.tabTriedCoords = st.tabTriedCoords or {}
        st.tabTriedCoords[tabIdx] = st.tabTriedCoords[tabIdx] or {}
        local list = st.tabTriedCoords[tabIdx]
        list[#list + 1] = { x = px, y = py, scroll = curScroll }
    end

    -- Visual banded scanner for non-MAX unlocked tech nodes (`research_node_unmaxed`).
    -- Returns first untried (px, py, match, bandIdx, nodeKey) in current viewport, or nil.
    local function findNextVisualUnmaxedNode(r)
        if not (anchors and anchors.research_node_unmaxed) then
            return nil
        end
        local persistedMaxed = loadPersistedMaxedNodes(r)
        for bandIdx = 1, #VISUAL_SCAN_BANDS do
            local px, py, m = r.find("research_node_unmaxed", {
                quiet = true,
                region = VISUAL_SCAN_BANDS[bandIdx],
            })
            if px then
                local qx = math.floor(px / 90)
                local qy = math.floor(py / 90)
                local nodeKey = tostring(st.currentTab) .. ":" .. tostring(st.scrollIdx) .. ":" .. tostring(qx) .. ":" .. tostring(qy)
                if not st.triedNodes[nodeKey] and not persistedMaxed[nodeKey] then
                    if wasTriedAtSameSpotPrevScroll(st.currentTab, px, py, st.scrollIdx) then
                        st.triedNodes[nodeKey] = true
                        r.trace("research_duplicate_node_skipped", {
                            tab = st.currentTab,
                            scroll = st.scrollIdx,
                            x = px,
                            y = py,
                        })
                    else
                        return px, py, m, bandIdx, nodeKey
                    end
                end
            end
        end
        return nil
    end

    -- Wave 56.69 (Ops Wave 34): Dual 720p + 1440p grey Academy-prereq-locked node scanner.
    local function findGreyLockedNode(r)
        for _, candName in ipairs({ "research_node_locked_grey_720p", "research_node_locked_grey" }) do
            if anchors and anchors[candName] then
                local gx, gy, gm = r.find(candName, { quiet = true })
                if gx then
                    return gx, gy, gm, candName
                end
            end
        end
        return nil
    end

    rt.state(sEnter, function(r)
        if nav.isResearchScreen(r, anchors) then
            st.phase = 0
            st.modalTicks = 0
            return sTree
        end

        -- Already jumped to Research Center radial menu -> tap right-side `研究` radial icon (975, 2085)
        -- Wave 56.101 (Ops Wave 66 / mumu1_20261209_190431_2f7c): Handle mid-transition Research node detail
        -- modals (`sTree` handoff), generic modal close-X overlays over `research_screen_marker` (`tryBackOrClose`
        -- without advancing `st.phase`), and non-City transition settle (`research_open_settle`) so
        -- `research_claim_bubble`/`research_radial_retry` NEVER misfire onto an opening Research Tree!
        if st.jumpedToBuilding then
            local inCityNow = nav.isInCity(r, anchors)
            local hasResearchNodeModal = (not inCityNow) and (
                (anchors.btn_research_start_blue and r.exists("btn_research_start_blue", { quiet = true }))
                or (anchors.btn_research_start_blue_720p and r.exists("btn_research_start_blue_720p", { quiet = true }))
                or (anchors.btn_research_prereq_goto_blue and r.exists("btn_research_prereq_goto_blue", { quiet = true }))
                or (anchors.research_modal_maxed_badge and r.exists("research_modal_maxed_badge", { quiet = true }))
            )
            if hasResearchNodeModal then
                st.phase = 0
                st.modalTicks = 0
                st.openSettleTicks = 0
                r.trace("research_enter_node_modal_handoff", {})
                return sTree
            end

            local hasEnterModalX = (not inCityNow) and (
                (anchors.modal_upgrade_close_x and r.exists("modal_upgrade_close_x", { quiet = true }))
                or (anchors.modal_wilderness_explore_close_x and r.exists("modal_wilderness_explore_close_x", { quiet = true }))
            )
            if hasEnterModalX and (st.enterModalDismisses or 0) < 2 then
                if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                    if tracker.lastBackOrCloseOutcome ~= "settle" then
                        st.enterModalDismisses = (st.enterModalDismisses or 0) + 1
                        r.trace("research_enter_dismiss_modal", {
                            dismisses = st.enterModalDismisses,
                            phase = st.phase,
                            reason = tracker.lastBackOrCloseReason or "modal_close",
                        })
                    end
                    return
                end
            end

            if st.phase == 1 and not inCityNow and (st.openSettleTicks or 0) < 2 then
                st.openSettleTicks = (st.openSettleTicks or 0) + 1
                r.heartbeat("research_open_settle")
                r.sleep(450)
                return
            end

            st.phase = st.phase + 1
            if st.phase == 1 then
                st.openSettleTicks = 0
                r.trace("research_tap_radial_open", {})
                r.tap(975, 2085, { attach = "center", label = "research_radial_btn", afterMs = delay + 750 })
                return
            end
            -- Sometimes jumping while a completed tech bubble floats finishes on 1st tap; ONLY tap `research_claim_bubble`
            -- while still on City HUD (NEVER mid-transition onto an opening Research Tree!)
            if st.phase == 2 then
                if inCityNow then
                    r.tap(720, 1450, { attach = "center", label = "research_claim_bubble", afterMs = delay + 600 })
                    return
                end
                st.exitTicks = 0
                return sExit
            end
            if st.phase == 3 then
                if inCityNow then
                    r.tap(975, 2085, { attach = "center", label = "research_radial_retry", afterMs = delay + 750 })
                    return
                end
                st.exitTicks = 0
                return sExit
            end
            st.exitTicks = 0
            return sExit
        end

        -- Quick-Queue drawer open: switch to `城镇`, then check if `科研所研究` is IDLE (has red dot!)
        -- Wave 56.76 (Ops Wave 41 / mumu2 e66a + phone d3ad): Use frost-immune `nav.isQuickQueueCityTabActive` AND
        -- anchor-relative `nav.trySwitchQuickQueueToCityTab` so `日常`/`野外` default tabs & `-50°C` blizzard never
        -- time out with `research_qq_timeout`!
        if nav.isQuickQueueOpen(r, anchors) then
            local cityTabActive = nav.isQuickQueueCityTabActive(r, anchors)
            local dailyActive = nav.isQuickQueueDailyTabActive(r, anchors)
            local cityInactive = anchors.quick_queue_tab_city_inactive
                and r.exists("quick_queue_tab_city_inactive", { quiet = true })
            local extremeFrostCityFallback = (not cityTabActive)
                and (not dailyActive)
                and (not cityInactive)
                and (st.tabSwitchTries >= 2)
                and (anchors.quick_queue_drawer_marker and r.exists("quick_queue_drawer_marker", { quiet = true }))
            if not cityTabActive and not extremeFrostCityFallback then
                st.tabSwitchTries = st.tabSwitchTries + 1
                if st.tabSwitchTries <= 2 then
                    local _, via = nav.trySwitchQuickQueueToCityTab(r, anchors, delay + 450)
                    r.trace("research_qq_switch_city", { attempt = st.tabSwitchTries, via = via })
                    return
                end
                st.phase = st.phase + 1
                if st.phase >= 2 then
                    nav.closeQuickQueue(r, anchors, delay + 300)
                    return finish(r, "research_qq_timeout")
                end
                return
            end
            st.tabSwitchTries = 0
            local b1State = select(1, sharedQueue.classifyBuilder1State(r, anchors))
            st.builder1Busy = (b1State == "busy")
            st.builder1Idle = (b1State == "idle")
            if st.builder1Busy then
                nav.persistSet(r, "research_builder1_was_busy", 1)
            elseif st.builder1Idle then
                -- Wave 56.85 (Ops Wave 50 / mumu2 cross-slice tab churn): Only invalidate persisted prereq-locked
                -- caches when Builder 1 actually completed a construction (`research_builder1_was_busy == 1`)!
                -- When Builder 1 stays idle because of resource shortage (no upgrade started), preserve the TTL-bounded
                -- per-tab prereq cache across slices instead of re-probing all 3 tabs every slice!
                local sawBuilderBusy = tonumber(nav.persistGet(r, "research_builder1_was_busy")) == 1
                if sawBuilderBusy then
                    nav.persistDelete(r, "research_builder1_was_busy")
                    nav.persistDelete(r, "research_academy_jump_streak")
                    nav.persistDelete(r, "research_prereq_locked_until_ts_v2")
                    clearAllPerTabPrereqLocks(r)
                end
            end
            local prereqUntil = tonumber(nav.persistGet(r, "research_prereq_locked_until_ts_v2"))
            local prereqCacheActive = (not ignorePrereqCache)
                and type(prereqUntil) == "number"
                and os.time() < prereqUntil
            local allTabsCached, minTabRem = allPerTabPrereqLocked(r)
            if anchors.quick_queue_research_idle_go
                and r.exists("quick_queue_research_idle_go", { quiet = true }) then
                -- Wave 56.22 + Wave 56.73 + Wave 56.79 + Wave 56.81 + Wave 56.85 (ISS-cb5fe970 / mumu2 churn):
                -- When Academy is prereq-locked while Builder 1 is busy OR all 3 tabs are already confirmed prereq-locked
                -- within TTL (and no building upgrade finished in between), hand off cleanly to another live Quick-Queue
                -- red dot (`troops` / `daily`) BEFORE closing without re-entering the Research Tree!
                if (prereqCacheActive and st.builder1Busy) or allTabsCached then
                    local isBuilderBusyCache = prereqCacheActive and st.builder1Busy
                    local remSec = isBuilderBusyCache and math.max(0, prereqUntil - os.time()) or minTabRem
                    local busyWaitSec = math.min(600, math.max(300, remSec))
                    st.wasBusy = true
                    st.prereqLockedBuilderBusy = true
                    r.trace("research_prereq_locked_builder_busy", {
                        source = isBuilderBusyCache and "quick_queue_cached" or "all_tabs_cached_qq",
                        remainingSec = remSec,
                        busyWaitSec = busyWaitSec,
                        builder1Busy = st.builder1Busy == true,
                        builder1Idle = st.builder1Idle == true,
                    })
                    if type(onBusy) == "function" then
                        onBusy(r, "prereq_locked_builder_busy", busyWaitSec)
                    end
                    local handoff = type(onQuickQueueBusyHandoff) == "function"
                        and onQuickQueueBusyHandoff(r, "research", "prereq_locked_builder_busy") or nil
                    if handoff then
                        resetLocal()
                        tracker.resetStreak()
                        tracker.noActionRounds = 0
                        r.trace("research_done", { reason = "qq_handoff:" .. tostring(handoff), tried = 0, prereqLocked = 0 })
                        return handoff
                    end
                    nav.closeQuickQueue(r, anchors, delay + 300)
                    return finish(r, "prereq_locked_builder_busy")
                end
                if r.tapAnchor("quick_queue_research_idle_go", { quiet = true, afterMs = delay + 750 }) then
                    nav.persistDelete(r, "research_busy_streak")
                    st.jumpedToBuilding = true
                    st.phase = 0
                    st.openSettleTicks = 0
                    st.enterModalDismisses = 0
                    tracker.cameraCenteredOnFurnace = false
                    r.trace("research_qq_jump_idle", {
                        builder1Idle = st.builder1Idle,
                        builder1Busy = st.builder1Busy,
                    })
                    return
                end
            end
            -- Research queue is already active / locked -> persist busy lock & check live Quick-Queue handoff BEFORE closing!
            st.wasBusy = true
            r.trace("research_busy", { source = "quick_queue" })
            if type(onBusy) == "function" then
                onBusy(r, "busy", 300)
            end
            local handoff = type(onQuickQueueBusyHandoff) == "function"
                and onQuickQueueBusyHandoff(r, "research", "busy") or nil
            if handoff then
                resetLocal()
                tracker.resetStreak()
                tracker.noActionRounds = 0
                r.trace("research_done", { reason = "qq_handoff:" .. tostring(handoff), tried = 0, prereqLocked = 0 })
                return handoff
            end
            nav.closeQuickQueue(r, anchors, delay + 300)
            return finish(r, "busy")
        end

        -- Clean City HUD: open Left Quick-Queue Drawer
        -- Wave 56.96 (Ops Wave 61 / phone_20261209_121729_60d7): Check `nav.hasQuickQueueTab` EVERY tick!
        --   (a) If the left tab ALREADY vanished after a previous open tap (`st.openTapped and not tabVisible`),
        --       the drawer has slid/is sliding open even though `isQuickQueueOpen` hasn't matched yet -> NEVER fire
        --       `left_edge_fallback` (which risked toggling or missing an open drawer); settle 1 tick then switch
        --       onto Tab 1 (`城镇`) via `nav.trySwitchQuickQueueToCityTab`!
        --   (b) While the left tab is STILL visible, try `nav.openQuickQueue` once (`x≈38`), then escalate
        --       immediately to `tapQuickQueueEdgeFallback` (attempts 1..3 inside proven `[34..42]` interior with
        --       firmer press) + 1 settle beat before reporting `quick_queue_unavailable`!
        if nav.isInCity(r, anchors) then
            if (st.frostCitySwitchSettle or 0) > 0 then
                st.frostCitySwitchSettle = st.frostCitySwitchSettle - 1
                r.heartbeat("research_qq_frost_city_settle")
                r.sleep(450)
                return
            end
            local tabVisible = nav.hasQuickQueueTab(r, anchors)
            if st.openTapped and not tabVisible then
                if (st.openSettleTicks or 0) < 1 then
                    st.openSettleTicks = (st.openSettleTicks or 0) + 1
                    r.heartbeat("research_qq_open_settle")
                    r.sleep(500)
                    return
                end
                if (st.frostCitySwitchTries or 0) < 2 then
                    st.frostCitySwitchTries = (st.frostCitySwitchTries or 0) + 1
                    st.triedFrostCitySwitch = true
                    st.frostCitySwitchSettle = 1
                    local _, via = nav.trySwitchQuickQueueToCityTab(r, anchors, delay + 550)
                    r.resetStagnation()
                    r.trace("research_qq_frost_city_switch", {
                        phase = st.phase,
                        attempt = st.frostCitySwitchTries,
                        via = via,
                    })
                    return
                end
                st.phase = st.phase + 1
                if st.phase >= 6 then
                    return finish(r, "quick_queue_unavailable")
                end
                r.sleep(400)
                return
            end
            st.openSettleTicks = 0
            st.phase = st.phase + 1
            if tabVisible then
                if st.phase == 1 and nav.openQuickQueue(r, anchors, delay + 650) then
                    st.openTapped = true
                    r.trace("research_open_quick_queue", { attempt = st.phase })
                    return
                end
                if st.phase >= 2 and st.phase <= 4 then
                    nav.tapQuickQueueEdgeFallback(r, delay + 700, {
                        attempt = st.phase - 1,
                        label = "research_open_quick_queue_edge",
                    })
                    st.openTapped = true
                    st.edgeFallbackTapped = true
                    r.resetStagnation()
                    r.trace("research_open_quick_queue", { attempt = st.phase, via = "left_edge_fallback" })
                    return
                end
                if st.phase == 5 then
                    r.heartbeat("research_qq_open_settle")
                    r.sleep(500)
                    return
                end
            elseif st.phase == 2 or st.phase == 4 then
                nav.tapQuickQueueEdgeFallback(r, delay + 650, {
                    attempt = (st.phase == 2) and 1 or 2,
                    label = "research_open_quick_queue_edge",
                })
                st.openTapped = true
                st.edgeFallbackTapped = true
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
        -- 0a. FREE Research Speedup modal (`加速`) -> Wave 46 `r.commitSpend("speedup.research", ...)` (ZERO diamonds!)
        if anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }) then
            local hasYellowDiamondOverlay = anchors.btn_diamond_instant_yellow
                and r.exists("btn_diamond_instant_yellow", { quiet = true })
            local researchSpeedupPolicyDenied = false
            if not hasYellowDiamondOverlay and st.speedupsUsed < MAX_FREE_RESEARCH_SPEEDUPS
                and anchors.btn_speedup_use_blue
                and r.exists("btn_speedup_use_blue", { quiet = true }) then
                local ok, tag = r.commitSpend("speedup.research", "btn_speedup_use_blue", {
                    edgeId = "edge:speedup.research->tech_research",
                    context = "research",
                    quiet = true,
                    afterMs = math.min(delay, 420),
                })
                if ok then
                    st.speedupsUsed = st.speedupsUsed + 1
                    r.resetStagnation()
                    if summary then
                        summary.speedupsUsed = (summary.speedupsUsed or 0) + 1
                    end
                    r.trace("speedup_item_used", { source = "research", item = "speedup.research", count = st.speedupsUsed })
                    return
                elseif tag and tag ~= "anchor_not_found" then
                    researchSpeedupPolicyDenied = true
                    r.trace("research_speedup_policy_denied", { item = "speedup.research", reason = tag })
                end
            end
            if anchors.modal_upgrade_close_x
                and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 350 }) then
                r.trace("research_speedup_close", { used = st.speedupsUsed, policyDenied = researchSpeedupPolicyDenied })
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
            local gmHandled, gmOutcome = modCityOps.tryGetMoreRefillStep(r, tracker, anchors, summary, {
                source = "research",
                emitResearchEvent = true,
            })
            if gmHandled then
                if gmOutcome == "empty" or gmOutcome == "close_stuck" then
                    tracker.getMoreExhausted = false
                    tracker.needResourceRefill = true
                    r.trace("research_resource_shortage", {
                        resource = tracker.lastShortageResource or nav.persistGet(r, "last_shortage_resource") or "unknown",
                        usedInVisit = st.getMoreUses or 0,
                        batchUses = st.getMoreBatchUses or 0,
                    })
                    st.exitTicks = 0
                    return sExit
                end
                if gmOutcome == "refilled" then
                    st.getMoreUses = (st.getMoreUses or 0) + 1
                end
                return
            end
        else
            modCityOps.resetGetMoreVisitState(tracker)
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
        if st.startPending and nav.isResearchScreen(r, anchors) then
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

        local hasModalCloseAnchor = (anchors.modal_upgrade_close_x and r.exists("modal_upgrade_close_x", { quiet = true }))
            or (anchors.modal_close_x_mid and r.exists("modal_close_x_mid", { quiet = true }))
            or (anchors.chapter_dialog_close and r.exists("chapter_dialog_close", { quiet = true }))
        -- Wave 56.85 (Ops Wave 50 / mumu2_145848): Also catch tech-prereq modals when `btn_research_prereq_goto_blue`
        -- is visible even if `modal_upgrade_close_x` is briefly occluded (e.g. post-swipe accidental open or toast banner),
        -- closing cleanly and resuming the tab scan instead of bailing prematurely to `loop_research_exit`!
        if hasModalCloseAnchor or hasPrereqGoto then
            local firstVisitToModal = (st.modalCloseRetries or 0) == 0
            local isMaxedModal = (not hasPrereqGoto)
                and (anchors.research_modal_maxed_badge and r.exists("research_modal_maxed_badge", { quiet = true }) or false)
            if firstVisitToModal then
                if hasPrereqGoto then
                    st.prereqLockedCount = st.prereqLockedCount + 1
                    if st.tabStats and st.tabStats[st.currentTab] then
                        st.tabStats[st.currentTab].locked = st.tabStats[st.currentTab].locked + 1
                    end
                    if st.lastNode and (st.lastNode.scroll == 0 or st.prereqJumpTab == 0) then
                        st.prereqJumpTab = st.lastNode.tab
                        st.prereqJumpScroll = st.lastNode.scroll or 0
                        st.prereqJumpBand = st.lastNode.band or 0
                        st.prereqJumpX = st.lastNode.x
                        st.prereqJumpY = st.lastNode.y
                    end
                    r.trace("research_node_prereq_locked", {
                        count = st.prereqLockedCount,
                        tab = st.currentTab,
                        scroll = st.scrollIdx,
                    })
                elseif isMaxedModal then
                    st.maxedCount = (st.maxedCount or 0) + 1
                    if st.tabStats and st.tabStats[st.currentTab] then
                        st.tabStats[st.currentTab].maxed = (st.tabStats[st.currentTab].maxed or 0) + 1
                    end
                    if st.lastNode and st.lastNode.key then
                        rememberPersistedMaxedNode(r, st.lastNode.key)
                    end
                    r.trace("research_node_maxed_skipped", {
                        count = st.maxedCount,
                        tab = st.currentTab,
                        scroll = st.scrollIdx,
                        nodeKey = (st.lastNode and st.lastNode.key) or "",
                    })
                else
                    r.trace("research_node_unstartable_modal", {
                        tab = st.currentTab,
                        scroll = st.scrollIdx,
                        hasDiamondOverlay = hasDiamondOverlay == true,
                        nodeKey = (st.lastNode and st.lastNode.key) or "",
                    })
                end
            end
            if (anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 400 }))
                or (anchors.modal_close_x_mid and r.tapAnchor("modal_close_x_mid", { quiet = true, afterMs = delay + 400 }))
                or (anchors.chapter_dialog_close and r.tapAnchor("chapter_dialog_close", { quiet = true, afterMs = delay + 400 })) then
                r.resetStagnation()
                st.modalTicks = 0
                st.modalCloseRetries = 0
                st.startPending = false
                st.startAttempts = 0
                st.getMoreUses = 0
                st.getMoreBatchUses = 0
                return
            end
            -- Fallback close when `btn_research_prereq_goto_blue` is visible while close-X anchor is transiently occluded:
            st.modalCloseRetries = (st.modalCloseRetries or 0) + 1
            st.modalTicks = 0
            st.startPending = false
            st.startAttempts = 0
            if st.modalCloseRetries <= 2 then
                r.resetStagnation()
                r.tap(1278, 740, { attach = "center", label = "research_modal_close_x_fallback", afterMs = delay + 450 })
                r.trace("research_modal_close_fallback", {
                    attempt = st.modalCloseRetries,
                    via = "close_x_coord",
                    tab = st.currentTab,
                    scroll = st.scrollIdx,
                })
                return
            elseif st.modalCloseRetries == 3 then
                r.resetStagnation()
                r.key("back", { afterMs = delay + 450 })
                r.trace("research_modal_close_fallback", {
                    attempt = st.modalCloseRetries,
                    via = "key_back",
                    tab = st.currentTab,
                    scroll = st.scrollIdx,
                })
                return
            end
            st.exitTicks = 0
            return sExit
        end

        -- 4. On Research Tree canvas: visually locate next UNMAXED unlocked node (`research_node_unmaxed`)
        --    across Growth (1) -> Economy (2) -> Battle (3) with up to 4 vertical swipes per tab!
        if nav.isResearchScreen(r, anchors) then
            st.modalTicks = 0
            st.modalCloseRetries = 0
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
                -- Re-find via `research_node_unmaxed` + `tracker.tapMatch` to honor cross-res scaling and `tapOffset`!
                local jx, jy, jm = nil, nil, nil
                if anchors.research_node_unmaxed then
                    if st.prereqJumpBand and VISUAL_SCAN_BANDS[st.prereqJumpBand] then
                        jx, jy, jm = r.find("research_node_unmaxed", {
                            quiet = true,
                            region = VISUAL_SCAN_BANDS[st.prereqJumpBand],
                        })
                    end
                    if not jx then
                        jx, jy, jm = r.find("research_node_unmaxed", { quiet = true })
                    end
                end
                r.resetStagnation()
                if jx then
                    r.trace("research_reopen_prereq_for_jump", {
                        tab = st.currentTab,
                        scroll = st.scrollIdx,
                        band = st.prereqJumpBand,
                        x = jx,
                        y = jy,
                        retry = st.jumpRetries,
                    })
                    tracker.tapMatch(r, anchors, "research_node_unmaxed", jx, jy, jm, delay + 600)
                else
                    r.trace("research_reopen_prereq_for_jump", {
                        tab = st.currentTab,
                        scroll = st.scrollIdx,
                        x = st.prereqJumpX,
                        y = st.prereqJumpY,
                        retry = st.jumpRetries,
                        fallback = true,
                    })
                    r.tap(st.prereqJumpX, st.prereqJumpY, { raw = true, label = "research_prereq_reopen", afterMs = delay + 600 })
                end
                return
            end

            -- Start on first non-cached tab (Tab 1 Growth -> Tab 2 Economy -> Tab 3 Battle), emitting clean
            -- `research_tab_skipped` for tabs already confirmed 100% maxed+grey-Academy-locked while Builder 1 is busy!
            if st.currentTab == 0 then
                local chosenTab = nil
                for ti = 1, #TAB_TAPS do
                    local lockRem = getPerTabPrereqLockRemSec(r, ti)
                    if lockRem > 0 then
                        local skipMeta = TAB_TAPS[ti]
                        r.trace("research_tab_skipped", {
                            tab = ti,
                            name = skipMeta and skipMeta.name or ("tab" .. tostring(ti)),
                            reason = "prereq_locked_cached",
                            remainingSec = lockRem,
                        })
                    else
                        chosenTab = ti
                        break
                    end
                end
                if not chosenTab then
                    st.noEligible = true
                    st.prereqLockedBuilderBusy = true
                    r.trace("research_prereq_locked_builder_busy", {
                        source = "all_tabs_cached",
                        tried = st.triedCount,
                        prereqLocked = st.prereqLockedCount,
                        builder1Busy = st.builder1Busy,
                    })
                    st.exitTicks = 0
                    return sExit
                end
                st.currentTab = chosenTab
                st.scrollIdx = 0
                st.hadCandidateOnScroll = false
                local tabTap = TAB_TAPS[chosenTab]
                r.resetStagnation()
                r.trace("research_switch_tab", { tab = chosenTab, name = tabTap.name })
                tapResearchTab(r, tabTap)
                return
            end

            -- Wave 56.79 (Ops Wave 44 / ISS-85253521 / hsqsl#103): Post-swipe bottom-of-tree / stuck-scroll detector!
            -- If a vertical swipe failed to move ANY visible `research_node_unmaxed` coordinate (`|dx|<=28, |dy|<=28`),
            -- the tab has hit the bottom of its tree (e.g. `mumu1` Economy `铁矿产量I` at `(789, 1502)`). Immediately
            -- skip remaining scrolls on this tab instead of re-tapping the identical node in a period-3 repeating loop!
            local curTabStats = st.tabStats and st.tabStats[st.currentTab]
            local scrollHitBottom = false
            if st.preSwipeCoords and st.preSwipeTab == st.currentTab then
                local prevCoords = st.preSwipeCoords
                st.preSwipeCoords = nil
                st.preSwipeTab = 0
                local curCoords = collectVisibleUnmaxedCoords(r)
                if isScrollUnchanged(prevCoords, curCoords) then
                    scrollHitBottom = true
                    st.scrollIdx = MAX_SCROLLS_PER_TAB
                    r.trace("research_scroll_bottom_reached", {
                        tab = st.currentTab,
                        scroll = st.scrollIdx,
                        unchangedCount = #curCoords,
                        sampleX = curCoords[1] and curCoords[1].x or 0,
                        sampleY = curCoords[1] and curCoords[1].y or 0,
                    })
                end
            end

            -- Visual scan of current viewport across all 12 grid bands (never taps MAX or grey locked nodes first!)
            local nx, ny, nm, bandIdx, nodeKey = nil, nil, nil, nil, nil
            if not scrollHitBottom then
                nx, ny, nm, bandIdx, nodeKey = findNextVisualUnmaxedNode(r)
            end
            if nx then
                st.triedNodes[nodeKey] = true
                recordTriedCoord(st.currentTab, nx, ny, st.scrollIdx)
                st.triedCount = st.triedCount + 1
                st.hadCandidateOnScroll = true
                if curTabStats then
                    curTabStats.candidates = curTabStats.candidates + 1
                    curTabStats.tapped = curTabStats.tapped + 1
                    curTabStats.emptyScrollStreak = 0
                end
                st.lastNode = { tab = st.currentTab, scroll = st.scrollIdx, band = bandIdx, x = nx, y = ny, key = nodeKey }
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

            -- Wave 56.67 + Wave 56.69 (Ops Wave 34): Record visible grey Academy-locked tech nodes
            -- (`research_node_locked_grey_720p` / `research_node_locked_grey`) while scrolling whenever this tab has
            -- not yet started or confirmed a prereq-locked node (even if MAX nodes were tapped on scroll 0!).
            if not scrollHitBottom and curTabStats and curTabStats.started == 0 and curTabStats.locked == 0 and not curTabStats.greyTapped then
                local gx, gy, gm, greyAnchor = findGreyLockedNode(r)
                if gx and greyAnchor then
                    curTabStats.greySeen = curTabStats.greySeen + 1
                    if not curTabStats.greyNode then
                        curTabStats.greyNode = { x = gx, y = gy, m = gm, anchor = greyAnchor, scroll = st.scrollIdx }
                    end
                    -- Once scroll >= 2 (all top bright nodes checked) with 0 started & 0 confirmed locked,
                    -- probe 1 grey locked node immediately while in viewport to confirm Academy prereq lock!
                    if st.scrollIdx >= 2 then
                        curTabStats.greyTapped = true
                        curTabStats.tapped = curTabStats.tapped + 1
                        st.triedCount = st.triedCount + 1
                        st.lastNode = { tab = st.currentTab, scroll = st.scrollIdx, band = 0, x = gx, y = gy, key = "grey:" .. tostring(st.currentTab) }
                        st.startPending = false
                        st.startAttempts = 0
                        r.resetStagnation()
                        tracker.tapMatch(r, anchors, greyAnchor, gx, gy, gm, delay + 600)
                        r.trace("research_visual_node_tap", {
                            tab = st.currentTab,
                            scroll = st.scrollIdx,
                            band = 0,
                            kind = "grey_locked_probe",
                            anchor = greyAnchor,
                            x = gx,
                            y = gy,
                            tried = st.triedCount,
                        })
                        return
                    end
                end
            end

            -- Wave 56.104 (Ops Wave 69 / mumu2 research mid-slice truncation fix): Track consecutive scrolls with
            -- zero bright `research_node_unmaxed` candidates. Once a tab already confirmed >= 1 Academy prereq-locked
            -- node (`locked >= 1`, `started == 0`) AND `scrollIdx >= 2` with `emptyScrollStreak >= 2`, stop scrolling
            -- early instead of burning empty swipes 3..4! Whenever `locked == 0`, ALL `MAX_SCROLLS_PER_TAB = 4` swipes
            -- remain 100% untouched so deep Tier III/IV nodes below maxed top nodes are NEVER missed.
            if not scrollHitBottom and curTabStats then
                if st.hadCandidateOnScroll then
                    curTabStats.emptyScrollStreak = 0
                else
                    curTabStats.emptyScrollStreak = (curTabStats.emptyScrollStreak or 0) + 1
                end
                if curTabStats.locked >= 1 and curTabStats.started == 0
                    and st.scrollIdx >= 2 and st.scrollIdx < MAX_SCROLLS_PER_TAB
                    and curTabStats.emptyScrollStreak >= 2 then
                    scrollHitBottom = true
                    local earlyMeta = TAB_TAPS[st.currentTab]
                    r.trace("research_scroll_early_stop", {
                        tab = st.currentTab,
                        name = earlyMeta and earlyMeta.name or ("tab" .. tostring(st.currentTab)),
                        scroll = st.scrollIdx,
                        locked = curTabStats.locked,
                        emptyScrollStreak = curTabStats.emptyScrollStreak,
                    })
                end
            end

            -- No untried unmaxed node in visible viewport -> bounded vertical scroll (up to 4 swipes/tab so Lv.13-15 Tab 1 reaches Tier III/IV!)
            -- Wave 56.105 (Ops Wave 70): Yield cleanly to `sExit` before another scroll when slice budget is nearly exhausted
            -- and locked nodes were already observed (or after >= 1 scroll) so we never truncate mid-tree!
            if not scrollHitBottom and st.scrollIdx < MAX_SCROLLS_PER_TAB then
                if (st.prereqLockedCount > 0 or (curTabStats and curTabStats.locked > 0) or st.scrollIdx >= 1)
                    and tryYieldForSliceBudget(r, "before_scroll") then
                    return sExit
                end
                st.preSwipeCoords = collectVisibleUnmaxedCoords(r)
                st.preSwipeTab = st.currentTab
                st.hadCandidateOnScroll = false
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

            -- Exhausted scrolls on current tab -> cache confirmed prereq-locked tab & advance to next non-cached tab!
            local cachedTtl = maybeCacheTabPrereqLock(r, st.currentTab)
            emitTabScanSummary(r, st.currentTab, nil, cachedTtl)
            if st.currentTab < #TAB_TAPS then
                local nextTab = nil
                for ti = st.currentTab + 1, #TAB_TAPS do
                    local lockRem = getPerTabPrereqLockRemSec(r, ti)
                    if lockRem > 0 then
                        local skipMeta = TAB_TAPS[ti]
                        r.trace("research_tab_skipped", {
                            tab = ti,
                            name = skipMeta and skipMeta.name or ("tab" .. tostring(ti)),
                            reason = "prereq_locked_cached",
                            remainingSec = lockRem,
                        })
                    else
                        nextTab = ti
                        break
                    end
                end
                if nextTab then
                    if tryYieldForSliceBudget(r, "before_tab_switch") then
                        return sExit
                    end
                    st.currentTab = nextTab
                    st.scrollIdx = 0
                    st.preSwipeCoords = nil
                    st.preSwipeTab = 0
                    st.hadCandidateOnScroll = false
                    local tabTap = TAB_TAPS[nextTab]
                    r.resetStagnation()
                    r.trace("research_switch_tab", { tab = nextTab, name = tabTap.name })
                    tapResearchTab(r, tabTap)
                    return
                end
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
                if st.scrollIdx == (st.prereqJumpScroll or 0) and anchors.research_node_unmaxed then
                    local jx, jy, jm = nil, nil, nil
                    if st.prereqJumpBand and VISUAL_SCAN_BANDS[st.prereqJumpBand] then
                        jx, jy, jm = r.find("research_node_unmaxed", {
                            quiet = true,
                            region = VISUAL_SCAN_BANDS[st.prereqJumpBand],
                        })
                    end
                    if not jx then
                        jx, jy, jm = r.find("research_node_unmaxed", { quiet = true })
                    end
                    if jx then
                        tracker.tapMatch(r, anchors, "research_node_unmaxed", jx, jy, jm, delay + 600)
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
            local nonMaxedTried = math.max(0, st.triedCount - (st.maxedCount or 0))
            local allPrereqLocked = ((st.prereqLockedCount >= 1 and st.prereqLockedCount >= nonMaxedTried)
                or (nonMaxedTried >= 3 and not st.startedAny))
                and not st.builder1Idle
            if allPrereqLocked then
                st.prereqLockedBuilderBusy = true
                nav.persistSet(r, "research_prereq_locked_until_ts_v2", os.time() + (st.builder1Busy and 3600 or 1800))
                r.trace("research_prereq_locked_builder_busy", {
                    source = "tree_scan",
                    tried = st.triedCount,
                    maxed = st.maxedCount or 0,
                    prereqLocked = st.prereqLockedCount,
                    builder1Busy = st.builder1Busy,
                })
            else
                r.trace("research_no_eligible_tech", {
                    tried = st.triedCount,
                    maxed = st.maxedCount or 0,
                    prereqLocked = st.prereqLockedCount,
                    builder1Idle = st.builder1Idle,
                    builder1Busy = st.builder1Busy,
                })
            end
            st.exitTicks = 0
            return sExit
        end

        -- Grace wait / dismiss transient tech modal before abandoning research tree
        -- Wave 56.85 (Ops Wave 50 / mumu2_145848): Never blindly tap `(640,520)` into the middle of the Research Tree
        -- when `btn_top_left_back_arrow` confirms the tree is simply occluded by a transient banner/scroll!
        st.modalTicks = st.modalTicks + 1
        if (anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 400 }))
            or (anchors.modal_close_x_mid and r.tapAnchor("modal_close_x_mid", { quiet = true, afterMs = delay + 400 }))
            or (anchors.chapter_dialog_close and r.tapAnchor("chapter_dialog_close", { quiet = true, afterMs = delay + 400 })) then
            r.resetStagnation()
            st.modalTicks = 0
            st.modalCloseRetries = 0
            return
        end
        if st.modalTicks == 2 then
            local hasTreeBackArrow = anchors.btn_top_left_back_arrow
                and r.exists("btn_top_left_back_arrow", { quiet = true })
            if hasTreeBackArrow then
                r.heartbeat("research_tree_occluded_wait")
                r.sleep(450)
                return
            end
            r.tap(1278, 740, { attach = "center", label = "research_dismiss_modal", afterMs = delay + 400 })
            return
        end
        if st.modalTicks == 4 then
            r.resetStagnation()
            r.key("back", { afterMs = delay + 450 })
            r.trace("research_modal_back_fallback", { tab = st.currentTab, scroll = st.scrollIdx })
            return
        end
        if st.modalTicks >= 6 then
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

-- Wave 56.73 (Ops Wave 38 / ISS-db1e1385): PR #48 3-Phase Homing Solo Test Driver (`soloModule == "research"` or `"mod_research"` ONLY;
-- ZERO effect on normal 24/7 autoloop). Verifies Tab 1 (`发展`) unstarted (`0/3`) & partial (`1/3`) research starts across 3 resolutions,
-- zero-spend yellow diamond guards, and clean Tab 1 -> Tab 2 fallback + post-homing to City HUD!
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = tracker.actionDelayMs
    local maxHomingSteps = tonumber(opts.maxHomingSteps) or 10
    local sHoming = "homing_to_city"
    local sDone = "research_solo_done"
    local solo = {
        homingSteps = 0,
        lastReason = nil,
        exitSteps = 0,
    }

    local params = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS or {}
    local soloIgnorePrereq = true
    if opts.ignorePrereqCache ~= nil then
        soloIgnorePrereq = opts.ignorePrereqCache == true
    elseif params.ignorePrereqCache ~= nil then
        soloIgnorePrereq = params.ignorePrereqCache == true
    end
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

    local sResearchEnter = M.registerFlow(rt, tracker, anchors, {
        prefix = "research_solo",
        nextState = sDone,
        ignorePrereqCache = soloIgnorePrereq,
        onFinish = function(reason)
            solo.lastReason = reason
        end,
    })

    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("research_pre_homing_city", {})
            end
            solo.homingSteps = 0
            return sResearchEnter
        end
        if nav.isResearchScreen(r, anchors) then
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("research_dirty_start_tree", {})
            end
            solo.homingSteps = 0
            return sResearchEnter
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
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("research_post_homing_city", { reason = solo.lastReason or "research_complete" })
            end
            r.trace("research_solo_done", { reason = solo.lastReason or "research_complete" })
            r.succeed("research_solo_complete:" .. tostring(solo.lastReason or "research_complete"))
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
