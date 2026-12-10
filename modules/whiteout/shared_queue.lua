-- whiteout/shared_queue.lua
-- S5 Left Quick-Queue Drawer 3-Tab Status Reader & Safe Navigation Primitive (`ISS-cd8f0967`, Wave 56.47 / Ops Wave 12 Col 0 Leaf-First #5).
-- P0 ZERO-SPEND QUEUE GUARDRAILS (NON-NEGOTIABLE):
--   1. Read-only status probe + strictly whitelisted safe navigation jump ONLY!
--   2. HARD-BLOCKS yellow 2nd Builder Queue Hire (`队列2 雇佣`, `modal_hire_builder_queue`) and any diamond instant-finish /
--      cash pack controls (`>= 24px` safety margin enforced on every jump!).
--   3. `M.jumpToQueueRow` marks jump taps with `{ commit = true }` (default) so PR #48 `dryCommit = true` intercepts jumps
--      and emits `r.captureEvidence("queue_before_commit")` + `[GM_TRACE] dry_commit_target` without leaving the drawer!
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk.

local nav = require("whiteout.common_nav")

local M = {}

local DEFAULT_HAZARD_ANCHORS = {
    "modal_hire_builder_queue",
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "btn_diamond_instant_yellow",
    "btn_instant_finish_diamond_bottom",
}

-- Checks if the Left Quick-Queue Drawer tab is unlocked and visible on City HUD.
function M.hasQuickQueueTab(r, anchors)
    return nav.hasQuickQueueTab(r, anchors)
end

-- Checks if the Left Quick-Queue Drawer is currently open (City, Wilderness, or Daily tab).
function M.isDrawerOpen(r, anchors)
    return nav.isQuickQueueOpen(r, anchors)
end

-- P0 Fail-Closed Hazard Check (2nd Builder Queue hire modal, cash shop, diamond instant finish).
function M.isQueueHazardPresent(r, anchors, opts)
    if not anchors then
        return false, nil
    end
    opts = opts or {}
    local list = opts.hazardAnchors or DEFAULT_HAZARD_ANCHORS
    for i = 1, #list do
        local name = list[i]
        if anchors[name] and r.exists(name, { quiet = true }) then
            return true, name
        end
    end
    return false, nil
end

local function pointToRectDist(px, py, rect)
    local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
    local dx = 0
    if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
    local dy = 0
    if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
    return math.sqrt(dx * dx + dy * dy)
end

local function isSafeQueueJumpTarget(r, tx, ty, opts)
    opts = opts or {}
    local sx, sy = r.getScale()
    sx = sx or 1.0
    sy = sy or 1.0
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)

    -- Hard P0 guard: 2nd Builder Queue yellow Hire CTA sits at Row 2 right (`x=660..875, y=1265..1405` left-anchored).
    local hx1, hy1 = r.mapPoint(660, 1265, "left")
    local hx2, hy2 = r.mapPoint(875, 1405, "left")
    if pointToRectDist(tx, ty, { hx1, hy1, hx2, hy2 }) < safeMargin then
        return false, "second_builder_hire_zone"
    end

    if type(opts.paidHazardRects) == "table" then
        for i = 1, #opts.paidHazardRects do
            local hr = opts.paidHazardRects[i]
            if type(hr) == "table" and #hr >= 4 then
                local scaled = { hr[1] * sx, hr[2] * sy, hr[3] * sx, hr[4] * sy }
                if pointToRectDist(tx, ty, scaled) < safeMargin then
                    return false, "paid_hazard_proximity"
                end
            end
        end
    end

    return true, nil
end

-- Opens Left Quick-Queue Drawer safely from City HUD.
function M.openDrawer(r, anchors, navMod, tracker, opts)
    opts = opts or {}
    local navLib = navMod or nav
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    if navLib.isQuickQueueOpen(r, anchors) then
        return true, "already_open"
    end
    if not navLib.hasQuickQueueTab(r, anchors) then
        return false, "queue_not_unlocked"
    end
    if navLib.openQuickQueue(r, anchors, delayMs + 550) then
        r.resetStagnation()
        return true, "opened"
    end
    return false, "open_failed"
end

-- Closes Left Quick-Queue Drawer cleanly back to City HUD (`dismiss_quick_queue_drawer`).
function M.closeDrawer(r, anchors, navMod, tracker, opts)
    opts = opts or {}
    local navLib = navMod or nav
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    if not navLib.isQuickQueueOpen(r, anchors) then
        return true, "already_closed"
    end
    navLib.closeQuickQueue(r, anchors, delayMs + 350)
    r.resetStagnation()
    r.trace("dismiss_quick_queue_drawer", {})
    return true, "closed"
end

-- Switches Quick-Queue Drawer tab cleanly: "city" (`城镇`) | "wilderness" (`野外`) | "daily" (`日常`).
function M.switchTab(r, anchors, tabName, opts)
    opts = opts or {}
    local delayMs = tonumber(opts.delayMs) or 650
    if not anchors then
        return false, "no_anchors"
    end

    if tabName == "city" then
        if nav.isQuickQueueCityTabActive(r, anchors) then
            return true, "already_city"
        end
        local ok, via = nav.trySwitchQuickQueueToCityTab(r, anchors, delayMs + 450)
        return ok, via == "city_inactive_anchor" and "switched_city" or "switched_city_fallback"
    end

    if tabName == "daily" then
        if nav.isQuickQueueDailyTabActive(r, anchors) then
            return true, "already_daily"
        end
        local ok, via = nav.trySwitchQuickQueueToDailyTab(r, anchors, delayMs + 500)
        return ok, via == "daily_red_anchor" and "switched_daily" or ("switched_daily_" .. tostring(via or "fallback"))
    end

    local tabAnchor = nil
    if anchors.quick_queue_tab_city_active and r.exists("quick_queue_tab_city_active", { quiet = true }) then
        tabAnchor = "quick_queue_tab_city_active"
    elseif anchors.quick_queue_tab_city_inactive and r.exists("quick_queue_tab_city_inactive", { quiet = true }) then
        tabAnchor = "quick_queue_tab_city_inactive"
    end

    local offsetX = (tabName == "wilderness") and 290 or 580
    local label = (tabName == "wilderness") and "quick_queue_tab_wilderness" or "quick_queue_tab_daily"

    if tabAnchor then
        local px, py, m = r.find(tabAnchor, { quiet = true })
        if px then
            local sx, sy = r.getScale()
            if m and m.scaleX and m.scaleY then
                sx, sy = m.scaleX, m.scaleY
            end
            r.tap(px + offsetX * sx, py + 25 * sy, {
                raw = true,
                label = label,
                afterMs = delayMs + 500,
            })
            r.resetStagnation()
            return true, "switched_" .. tostring(tabName)
        end
    end

    local fallbackX = (tabName == "wilderness") and 445 or 737
    r.tap(fallbackX, 910, { attach = "left", label = label .. "_fallback", afterMs = delayMs + 500 })
    r.resetStagnation()
    return true, "switched_" .. tostring(tabName) .. "_fallback"
end

-- Checks if Tab 3 (`日常`) displays a red dot while Tab 1 (`城镇`) or Tab 2 (`野外`) is active.
function M.hasDailyTabRedDot(r, anchors)
    if not anchors then return false end
    return (anchors.quick_queue_tab_daily_red and r.exists("quick_queue_tab_daily_red", { quiet = true })) == true
end

-- Wave 56.84 (Ops Wave 49 / ISS-17f135a6): Scrolls Tab 3 (`日常`) viewport downward to reveal below-the-fold rows
-- (`联盟激励 / 每日活跃激励 可领取`, `灯塔情报`, `仓库补给`, `丰盛的招待`) across 20:9, 16:9, and 720p.
function M.scrollDailyTabDown(r, anchors, opts)
    opts = opts or {}
    local delayMs = tonumber(opts.delayMs) or 550
    return nav.scrollQuickQueueDailyDown(r, anchors, delayMs)
end

-- Reads Tab 1 (`城镇`) structured queue snapshot: Construction, Research, Barracks/Troops, Hospital, Hire-Queue Hazard.
-- Wave 56.86 (Ops Wave 51): Unambiguous Builder-1 busy-vs-idle classifier across 20:9, 16:9, and 720p.
-- Legacy `quick_queue_builder1_busy_go` only samples the blue GO circle and therefore ALSO matches truly IDLE
-- Builder 1 (`队列1 空闲中` + red dot); checking the construction progress bar (`quick_queue_builder1_progress_green` /
-- `quick_queue_builder1_progress_track`, 0% FP on IDLE) FIRST resolves both overlaps cleanly:
--   1. Progress bar visible -> "busy" (overrides any speedup/help red dot on `idle_go` / `_16x9`!)
--   2. No progress bar + `idle_go` / `_16x9` visible -> "idle" (overrides legacy `busy_go` circle FP!)
--   3. Neither progress bar nor `idle_go` + `busy_go` visible -> "busy" (100% backwards-compat with legacy mocks!)
function M.classifyBuilder1State(r, anchors)
    if not anchors then
        return "unknown", nil
    end
    local hasProgGreen = anchors.quick_queue_builder1_progress_green
        and r.exists("quick_queue_builder1_progress_green", { quiet = true }) or false
    local hasProgTrack = (not hasProgGreen)
        and anchors.quick_queue_builder1_progress_track
        and r.exists("quick_queue_builder1_progress_track", { quiet = true }) or false
    local hasBusyGo = anchors.quick_queue_builder1_busy_go
        and r.exists("quick_queue_builder1_busy_go", { quiet = true }) or false
    if hasProgGreen or hasProgTrack then
        return "busy", (hasBusyGo and "quick_queue_builder1_busy_go")
            or (hasProgTrack and "quick_queue_builder1_progress_track")
            or "quick_queue_builder1_progress_green"
    end
    if anchors.quick_queue_builder1_idle_go
        and r.exists("quick_queue_builder1_idle_go", { quiet = true }) then
        return "idle", "quick_queue_builder1_idle_go"
    end
    if anchors.quick_queue_builder1_idle_go_16x9
        and r.exists("quick_queue_builder1_idle_go_16x9", { quiet = true }) then
        return "idle", "quick_queue_builder1_idle_go_16x9"
    end
    if hasBusyGo then
        return "busy", "quick_queue_builder1_busy_go"
    end
    return "unknown", nil
end

function M.readCitySnapshot(r, anchors)
    local snap = {
        tabActive = false,
        builder1 = "unknown",
        builder1Anchor = nil,
        research = "unknown",
        researchAnchor = nil,
        troops = "unknown",
        troopsAnchor = nil,
        hospital = "idle",
        dailyTabRed = false,
        hasHireQueueHazard = false,
    }
    if not anchors then
        return snap
    end

    snap.tabActive = nav.isQuickQueueCityTabActive(r, anchors) == true
    snap.dailyTabRed = M.hasDailyTabRedDot(r, anchors)

    local b1State, b1Anchor = M.classifyBuilder1State(r, anchors)
    snap.builder1 = b1State
    snap.builder1Anchor = b1Anchor

    if anchors.quick_queue_research_idle_go and r.exists("quick_queue_research_idle_go", { quiet = true }) then
        snap.research = "idle"
        snap.researchAnchor = "quick_queue_research_idle_go"
    elseif anchors.quick_queue_research_busy_go and r.exists("quick_queue_research_busy_go", { quiet = true }) then
        snap.research = "busy"
        snap.researchAnchor = "quick_queue_research_busy_go"
    elseif snap.tabActive then
        snap.research = "busy"
    end

    if anchors.quick_queue_troop_done_check and r.exists("quick_queue_troop_done_check", { quiet = true }) then
        snap.troops = "done"
        snap.troopsAnchor = "quick_queue_troop_done_check"
    elseif anchors.quick_queue_troop_idle_go and r.exists("quick_queue_troop_idle_go", { quiet = true }) then
        snap.troops = "idle"
        snap.troopsAnchor = "quick_queue_troop_idle_go"
    elseif anchors.quick_queue_marksman_idle_go and r.exists("quick_queue_marksman_idle_go", { quiet = true }) then
        snap.troops = "idle"
        snap.troopsAnchor = "quick_queue_marksman_idle_go"
    elseif anchors.quick_queue_troop_busy_go and r.exists("quick_queue_troop_busy_go", { quiet = true }) then
        snap.troops = "busy"
        snap.troopsAnchor = "quick_queue_troop_busy_go"
    elseif snap.tabActive then
        snap.troops = "busy"
    end

    if anchors.signal_city_hospital_wounded_bubble
        and r.exists("signal_city_hospital_wounded_bubble", { quiet = true }) then
        snap.hospital = "wounded"
    elseif anchors.btn_hospital_cure_blue and r.exists("btn_hospital_cure_blue", { quiet = true }) then
        snap.hospital = "wounded"
    end

    snap.hasHireQueueHazard = select(1, M.isQueueHazardPresent(r, anchors)) == true
    return snap
end

-- Reads Tab 2 (`野外`) structured snapshot (march slot occupancy & wilderness gather readiness).
function M.readWildernessSnapshot(r, anchors)
    local snap = {
        marchQueueFull = false,
        hasGatherCta = false,
        wildernessTabOpen = false,
    }
    if not anchors then
        return snap
    end
    snap.wildernessTabOpen = M.isDrawerOpen(r, anchors)
        and not nav.isQuickQueueCityTabActive(r, anchors)
        and not nav.isQuickQueueDailyTabActive(r, anchors)
    snap.marchQueueFull = (anchors.modal_march_queue_full_header
        and r.exists("modal_march_queue_full_header", { quiet = true })) == true
    snap.hasGatherCta = (anchors.btn_world_gather_blue
        and r.exists("btn_world_gather_blue", { quiet = true })) == true
    return snap
end

-- Reads Tab 3 (`日常`) structured snapshot (Arena daily free quota red dot, free green checkmarks, Intel/Recruit/Alliance rows).
function M.readDailySnapshot(r, anchors)
    local snap = {
        tabActive = false,
        arena = "locked",
        arenaAnchor = nil,
        hasTodoGreen = false,
        hasRowGoRed = false,
    }
    if not anchors then
        return snap
    end
    snap.tabActive = nav.isQuickQueueDailyTabActive(r, anchors) == true
    -- Wave 56.92 (Ops Wave 57 / ISS-250404ad) + Wave 56.114 (Ops Wave 79 / mumu1:ISS-275cc162):
    -- `quick_queue_arena_go_red` shares identical blue-arrow+red-dot pixels with `quick_queue_daily_row_go_red`
    -- and differs only by top-slot Y band! Require `quick_queue_arena_icon` within `95 * sy` of `gy` AND
    -- cross-check that none of `quick_queue_daily_alliance_icon_v4/v3/v2/v1` matches in the same row band
    -- (`<= 95 * sy`) so scrolled-up non-Arena rows (`史诗招募`/`联盟捐献`/`灯塔情报`) NEVER misroute into `mod_arena`!
    local ax, ay, am = nil, nil, nil
    if anchors.quick_queue_arena_icon then
        ax, ay, am = r.find("quick_queue_arena_icon", { quiet = true })
    end
    if ax and ay then
        local asy = (am and am.scaleY and am.scaleY > 0) and am.scaleY or (select(2, r.getScale()) or 1.0)
        for _, cand in ipairs({
            "quick_queue_daily_alliance_icon_v4",
            "quick_queue_daily_alliance_icon_v3",
            "quick_queue_daily_alliance_icon_v2",
            "quick_queue_daily_alliance_icon",
        }) do
            if anchors[cand] then
                local ix, iy = r.find(cand, { quiet = true })
                if ix and iy and math.abs(iy - ay) <= (95 * asy) then
                    ax, ay = nil, nil
                    break
                end
            end
        end
    end
    if anchors.quick_queue_arena_go_red then
        local gx, gy, gm = r.find("quick_queue_arena_go_red", { quiet = true })
        if gx and gy and ax and ay then
            local sy = (gm and gm.scaleY and gm.scaleY > 0) and gm.scaleY or (select(2, r.getScale()) or 1.0)
            if math.abs(ay - gy) <= (95 * sy) then
                snap.arena = "ready"
                snap.arenaAnchor = "quick_queue_arena_go_red"
            end
        end
    end
    if snap.arena ~= "ready" and ax and ay then
        snap.arena = "done"
    end
    if snap.tabActive then
        snap.hasTodoGreen = (anchors.btn_qq_daily_todo_claim_green
            and r.exists("btn_qq_daily_todo_claim_green", { quiet = true })) == true
        snap.hasRowGoRed = (anchors.quick_queue_daily_row_go_red
            and r.exists("quick_queue_daily_row_go_red", { quiet = true })) == true
    end
    return snap
end

-- Safely jumps to a whitelisted Quick-Queue row anchor (`commit = true` by default for PR #48 `dryCommit`!).
-- Strictly blocks any hazard modal or coordinate within `>= 24px` of 2nd Builder Queue Hire / spend hazards.
-- Returns: status ("dry_commit" | "jumped" | "hazard_blocked" | "missing"), anchorName.
function M.jumpToQueueRow(r, anchors, targetAnchor, opts)
    opts = opts or {}
    local hazardHit, hazardName = M.isQueueHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("queue_hazard_blocked", { hazard = hazardName, target = targetAnchor or "" })
        return "hazard_blocked", hazardName
    end
    if not targetAnchor or not anchors or not anchors[targetAnchor] then
        return "missing", targetAnchor
    end

    local px, py, m = r.find(targetAnchor, { quiet = true })
    if not px then
        return "missing", targetAnchor
    end

    local spec = anchors[targetAnchor]
    local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
    local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
    local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
    local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
    local tx, ty = px + ox * sx, py + oy * sy

    local safeOk, unsafeReason = isSafeQueueJumpTarget(r, tx, ty, opts)
    if not safeOk then
        r.trace("queue_hazard_blocked", {
            reason = unsafeReason,
            target = targetAnchor,
            x = math.floor(tx + 0.5),
            y = math.floor(ty + 0.5),
        })
        return "hazard_blocked", unsafeReason
    end

    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "queue")

    if type(r.captureEvidence) == "function"
        and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
            or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
        r.captureEvidence("queue_before_commit", {
            anchor = targetAnchor,
            x = math.floor(tx + 0.5),
            y = math.floor(ty + 0.5),
        })
    end

    local ok, tag = r.tap(tx, ty, {
        raw = true,
        commit = commitFlag,
        anchor = targetAnchor,
        label = labelPrefix .. "_" .. targetAnchor,
        afterMs = delayMs + 750,
    })
    if ok then
        r.resetStagnation()
        if tag == "dry_commit" then
            r.trace("queue_jump_dry_commit", { anchor = targetAnchor, x = math.floor(tx + 0.5), y = math.floor(ty + 0.5) })
            return "dry_commit", targetAnchor
        end
        r.trace("queue_jump_ok", { anchor = targetAnchor })
        return "jumped", targetAnchor
    end
    return "missing", targetAnchor
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "queue"` or `"shared_queue"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` -> clean City HUD or `HOMING_FAILED`)
--   Phase 1: `queue_solo_enter` (checks `hasQuickQueueTab` -> graceful `queue_not_unlocked` if low-Furnace; else opens drawer)
--   Phase 2: `queue_solo_act` (reads City snapshot -> switches to Daily tab & reads Daily snapshot -> optional safe jump `{ commit = true }`)
--   Phase 3: `queue_homing_exit` (closes drawer cleanly + confirms clean City HUD -> `SUCC_EXIT (queue_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10

    local sHoming = "homing_to_city"
    local sEnter = "queue_solo_enter"
    local sAct = "queue_solo_act"
    local sExit = "queue_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        openTries = 0,
        cityRead = false,
        dailyTapped = false,
        dailyRead = false,
        cityJumpAnchor = nil,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.openTries = 0
        st.cityRead = false
        st.dailyTapped = false
        st.dailyRead = false
        st.cityJumpAnchor = nil
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps, arrowless splash key:back fallback!).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.openTries = 0
            st.cityRead = false
            st.dailyTapped = false
            st.dailyRead = false
            st.cityJumpAnchor = nil
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("queue_pre_homing_city", { phase = "phase0" })
            end
            r.trace("queue_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("queue_homing_failed", { steps = st.homingSteps })
            r.fail("HOMING_FAILED")
            return
        end

        if nav.isQuickQueueOpen(r, anchors) then
            M.closeDrawer(r, anchors, nav, tracker, { delayMs = delay })
            return
        end
        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.homingIdleSteps = 0
            return
        end
        if not nav.isOnCityOrWorldHud(r, anchors) then
            st.homingIdleSteps = st.homingIdleSteps + 1
            if st.homingIdleSteps >= 1 then
                r.key("back", { afterMs = delay + 550 })
                r.resetStagnation()
                r.trace("homing_key_back_fallback", { steps = st.homingSteps, phase = "pre_homing" })
            end
        end
    end)

    -- Phase 1: Entry Driver -> check `hasQuickQueueTab` (graceful `queue_not_unlocked`!) and open drawer.
    rt.state(sEnter, function(r)
        if M.isDrawerOpen(r, anchors) or select(1, M.isQueueHazardPresent(r, anchors, opts)) then
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("queue_drawer_opened", {})
            end
            return sAct
        end

        if nav.isInCity(r, anchors) then
            if not M.hasQuickQueueTab(r, anchors) then
                st.outcome = "queue_not_unlocked"
                if type(r.persistSet) == "function" then
                    r.persistSet("queue_not_unlocked_ts", os.time())
                end
                r.trace("queue_not_unlocked", { reason = "hud_quick_queue_tab_absent" })
                st.exitSteps = 0
                return sExit
            end
            if st.openTries >= 2 then
                st.outcome = "queue_not_unlocked"
                r.trace("queue_not_unlocked", { reason = "open_drawer_retries_exhausted" })
                st.exitSteps = 0
                return sExit
            end
            st.openTries = st.openTries + 1
            local opened = M.openDrawer(r, anchors, nav, tracker, { delayMs = delay })
            if opened then
                st.waitTicks = 0
                r.trace("queue_solo_open_drawer", { attempt = st.openTries })
                return sAct
            end
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "queue_not_unlocked"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 2: Read City + Daily Snapshots and perform 1 bounded safe jump check (`commit = true`!).
    rt.state(sAct, function(r)
        local hazardHit, hazardName = M.isQueueHazardPresent(r, anchors, opts)
        if hazardHit then
            st.outcome = "queue_hazard_blocked"
            r.trace("queue_hazard_blocked", { hazard = hazardName })
            st.exitSteps = 0
            return sExit
        end

        if not M.isDrawerOpen(r, anchors) then
            st.waitTicks = st.waitTicks + 1
            if st.waitTicks >= 3 then
                st.outcome = st.cityRead and "queue_snapshot_done" or "queue_empty"
                st.exitSteps = 0
                return sExit
            end
            r.sleep(350)
            return
        end
        st.waitTicks = 0

        -- Step 1: Read City Tab snapshot (`城镇`)
        if not st.cityRead then
            if anchors.quick_queue_tab_city_inactive and r.exists("quick_queue_tab_city_inactive", { quiet = true }) then
                M.switchTab(r, anchors, "city", { delayMs = delay })
                return
            end
            local citySnap = M.readCitySnapshot(r, anchors)
            st.cityRead = true
            st.cityJumpAnchor = citySnap.builder1Anchor or citySnap.researchAnchor or citySnap.troopsAnchor
            r.trace("queue_snapshot_city", {
                builder1 = citySnap.builder1,
                research = citySnap.research,
                troops = citySnap.troops,
                hospital = citySnap.hospital,
                hasHireQueueHazard = citySnap.hasHireQueueHazard,
            })
            -- Switch to Tab 3 (`日常`) to inspect Daily queues!
            M.switchTab(r, anchors, "daily", { delayMs = delay })
            st.dailyTapped = true
            return
        end

        -- Step 2: Read Daily Tab snapshot (`日常`)
        if not st.dailyRead then
            local dailySnap = M.readDailySnapshot(r, anchors)
            if not dailySnap.tabActive and st.dailyTapped then
                st.waitTicks = st.waitTicks + 1
                if st.waitTicks < 2 then
                    r.sleep(350)
                    return
                end
            end
            st.dailyRead = true
            r.trace("queue_snapshot_daily", {
                tabActive = dailySnap.tabActive,
                arena = dailySnap.arena,
            })
            -- If Daily Arena has a ready red-dot jump, dry-commit / verify it cleanly without entering Arena in L3!
            if dailySnap.arena == "ready" and dailySnap.arenaAnchor then
                local jStatus = M.jumpToQueueRow(r, anchors, dailySnap.arenaAnchor, {
                    commit = true,
                    delayMs = delay,
                    paidHazardRects = opts.paidHazardRects,
                    labelPrefix = "queue_solo",
                })
                st.outcome = (jStatus == "dry_commit") and "dry_commit" or jStatus
                st.exitSteps = 0
                return sExit
            end
            -- Otherwise switch back to City tab for a safe City row jump check (or finish cleanly if all busy/unknown!)
            if st.cityJumpAnchor then
                M.switchTab(r, anchors, "city", { delayMs = delay })
                return
            end
            st.outcome = "queue_snapshot_done"
            st.exitSteps = 0
            return sExit
        end

        -- Step 3: Back on City tab -> safe jump check (`commit = true`, intercepted by `dryCommit` in L3!)
        if st.cityJumpAnchor then
            local jStatus = M.jumpToQueueRow(r, anchors, st.cityJumpAnchor, {
                commit = true,
                delayMs = delay,
                paidHazardRects = opts.paidHazardRects,
                labelPrefix = "queue_solo",
            })
            st.outcome = (jStatus == "dry_commit") and "dry_commit" or ((jStatus == "missing") and "queue_snapshot_done" or jStatus)
            st.exitSteps = 0
            return sExit
        end

        st.outcome = "queue_snapshot_done"
        st.exitSteps = 0
        return sExit
    end)

    -- Phase 3: Post-Homing -> close Quick-Queue drawer cleanly + confirm clean City HUD -> SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("queue_post_homing_city", { outcome = finalOutcome })
            end
            r.trace("queue_solo_done", { outcome = finalOutcome })
            resetSoloState()
            r.succeed("queue_solo_complete")
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("queue_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        if nav.isQuickQueueOpen(r, anchors) then
            M.closeDrawer(r, anchors, nav, tracker, { delayMs = delay })
            return
        end
        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitIdleSteps = 0
            return
        end
        if not nav.isOnCityOrWorldHud(r, anchors) then
            st.exitIdleSteps = st.exitIdleSteps + 1
            if st.exitIdleSteps >= 1 then
                r.key("back", { afterMs = delay + 550 })
                r.resetStagnation()
                r.trace("homing_key_back_fallback", { steps = st.exitSteps, phase = "post_homing" })
            end
        end
    end)

    return sHoming
end

return M
