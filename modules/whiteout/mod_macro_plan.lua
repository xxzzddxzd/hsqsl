-- whiteout/mod_macro_plan.lua
-- N_macro_plan: L4 Top-Level Cross-Day Event Center & Resource Hoard/Push Strategy Orchestrator (`ISS-20d3cdcd`, Wave 56.62 / Ops Wave 27 — 33/39 = 84.6%!).
-- Composes `common_nav` (`S1_hub`/`S2_nav`, `nav.persistGet/Set` — 100% `gmEngine 1.4.0` Clean-VM Ready, ZERO `_G.GM_*` globals!)
-- and `shared_event_claim` (`S9_event_claim` Event Center screen recognition & paid-pass hazard shields),
-- and provides read-only cross-day strategy advisory (`getStrategy` / `shouldHoardSpeedups` / `isPushTarget`) consumed by `mod_accel_ops` & `mod_autoloop`.
-- Empirically verified on Lead `phone` (Lv.14 `1440x3200`, `wave27_phone_01..09.png`, `verifiedRuntimeEdges: 122`):
--   - Opens Event Center (`常规活动`) via red-dot-free 3-res `hud_btn_events_regular` (or red-dot `signal_hud_events_regular_red` / `_16x9`),
--     strictly ABOVE `超值活动` and strictly NEVER touching cash/top-up/diamond banners.
--   - Probes active timed sprint theme (`mostlords_svs` / `alliance_duel` / `hero_wheel` / `normal_growth`), syncs Tab 1 `日历`
--     (`event_calendar_tab_icon` -> `event_calendar_today_pill_marker`, `{ commit = true }` + `captureEvidence`),
--     and persists cross-day policy state exclusively in `rt.persist` (`macro_plan_*` keys, 45m–60m cooldown).
--   - Safely defaults to `normal_growth` (`hoardSpeedups = false`) whenever no timed sprint is active — NEVER stalls or starves F25 progression!
-- P0 ZERO-SPEND IRON LAW (NON-NEGOTIABLE):
--   1. STRICTLY avoids `超值活动`, top-right diamond `+` / `储值中心`, `首充`, milestone cash packs, SvS top-right shop cart,
--      Lucky Wheel yellow paid spins (`hazard_turntable_paid_spin_yellow`), and `BtnCompleteNow` (`>= 24px` exclusion!).
--   2. Emits STRICTLY ONE yield event (`macro_plan_dispatched`) per active probe/sync (plus informational `macro_plan_theme_applied`),
--      and `macro_plan_standby` / `macro_plan_locked` when cooling or locked (zero double-counting!).
--   3. Cross-res emulator settle hardening baked in: `12`-tick × `500ms` cold open wait & `4`-tick post-back settle before `r.key("back")`.
--   4. PR #48 3-Phase Homing Solo Driver (`M.registerSoloTestFlow`) active strictly when `soloModule == "macro_plan"` or `"mod_macro_plan"`.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk, `crossSliceGlobalCount: 0`.

local nav = require("whiteout.common_nav")
local sharedEventClaim = require("whiteout.shared_event_claim")

local M = {}

local MACRO_PLAN_COOLDOWN_SEC = 2700       -- 45m active probe cooldown
local MACRO_PLAN_LOCKED_COOLDOWN_SEC = 3600 -- 60m when Event Center unavailable/locked
local MACRO_PLAN_MAX_POLICY_AGE_SEC = 43200 -- 12h max staleness for advisory hoard policy

local MACRO_PLAN_HAZARD_ANCHORS = {
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "btn_diamond_instant_yellow",
    "btn_instant_finish_diamond_bottom",
    "modal_get_more_header",
    "modal_hire_builder_queue",
    "hazard_turntable_paid_spin_yellow",
    -- Note: dedicated `btn_buy_use_yellow` anchor requires live-device `anchor_extract`;
    -- covered today by `btn_diamond_instant_yellow` + `modal_get_more_header` + geometric guards.
}

local function utcDayKey()
    if type(os) == "table" and type(os.date) == "function" then
        local ok, s = pcall(os.date, "!%Y-%m-%d")
        if ok and type(s) == "string" and s ~= "" then
            return s
        end
    end
    return "unknown_day"
end

local function csvToList(csv)
    local out = {}
    if type(csv) ~= "string" or csv == "" then
        return out
    end
    for item in string.gmatch(csv, "([^,]+)") do
        local trimmed = string.gsub(item, "^%s*(.-)%s*$", "%1")
        if trimmed ~= "" then
            out[#out + 1] = trimmed
        end
    end
    return out
end

local function listToCsv(list)
    if type(list) ~= "table" then return "" end
    local out = {}
    for i = 1, #list do
        if type(list[i]) == "string" and list[i] ~= "" then
            out[#out + 1] = list[i]
        end
    end
    return table.concat(out, ",")
end

local function pointToRectDist(px, py, rect)
    local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
    local dx = 0
    if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
    local dy = 0
    if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
    return math.sqrt(dx * dx + dy * dy)
end

-- Reads persisted cross-day strategy from `rt.persist` (ZERO `_G.GM_*` globals!).
function M.getStrategy(r)
    local nowTs = os.time()
    local today = utcDayKey()
    local mode = nav.persistGet(r, "macro_plan_mode", "normal_growth")
    local theme = nav.persistGet(r, "macro_plan_theme", "normal_growth")
    local dayKey = nav.persistGet(r, "macro_plan_day_key", today)
    local lastProbeAt = tonumber(nav.persistGet(r, "macro_plan_last_probe_ts", 0)) or 0
    local hoardRaw = nav.persistGet(r, "macro_plan_hoard_speedups", false)
    local pushCsv = nav.persistGet(r, "macro_plan_push_targets", "furnace,research,troops,gather")

    if mode ~= "normal_growth" and mode ~= "hoard" and mode ~= "push" then
        mode = "normal_growth"
    end
    if type(theme) ~= "string" or theme == "" then
        theme = "normal_growth"
    end
    local ageSec = (lastProbeAt > 0 and nowTs >= lastProbeAt) and (nowTs - lastProbeAt) or -1
    local stale = (lastProbeAt <= 0) or (dayKey ~= today) or (ageSec > MACRO_PLAN_MAX_POLICY_AGE_SEC)
    local hoardSpeedups = (not stale) and (mode == "hoard") and (hoardRaw == true or hoardRaw == "true")

    return {
        mode = stale and "normal_growth" or mode,
        theme = stale and "normal_growth" or theme,
        dayKey = dayKey,
        lastProbeAt = lastProbeAt,
        ageSec = ageSec,
        stale = stale,
        hoardSpeedups = hoardSpeedups,
        pushTargetsCsv = type(pushCsv) == "string" and pushCsv or "",
        pushTargets = csvToList(pushCsv),
    }
end

-- Clean read-only advisory check for `mod_accel_ops` & speedups:
-- NEVER hoards in `normal_growth` or `push`, and NEVER hoards Hospital healing!
function M.shouldHoardSpeedups(r, line)
    if line == "hospital" then
        return false
    end
    local strat = M.getStrategy(r)
    return strat.hoardSpeedups == true
end

function M.isPushTarget(r, target)
    if type(target) ~= "string" or target == "" then
        return false
    end
    local strat = M.getStrategy(r)
    for i = 1, #strat.pushTargets do
        if strat.pushTargets[i] == target then
            return true
        end
    end
    return false
end

function M.getPolicySnapshot(r)
    local s = M.getStrategy(r)
    return {
        mode = s.mode,
        theme = s.theme,
        dayKey = s.dayKey,
        lastProbeAt = s.lastProbeAt,
        hoardSpeedups = s.hoardSpeedups,
        pushTargets = s.pushTargetsCsv,
        stale = s.stale,
    }
end

-- Checks whether `macro_plan` already completed a fresh probe within `cooldownSec` via `rt.persist`.
function M.isWithinProbeCooldown(r, cooldownSec)
    local cd = tonumber(cooldownSec) or MACRO_PLAN_COOLDOWN_SEC
    if cd <= 0 then return false, 0 end
    local lastTs = tonumber(nav.persistGet(r, "macro_plan_last_probe_ts", 0)) or 0
    if lastTs <= 0 then return false, 0 end
    local rem = (lastTs + cd) - os.time()
    if rem > 0 then
        return true, rem
    end
    return false, 0
end

local function persistStrategy(r, policy)
    local nowTs = os.time()
    local today = utcDayKey()
    local mode = policy.mode or "normal_growth"
    local theme = policy.theme or "normal_growth"
    local hoardSpeedups = (mode == "hoard") and (policy.hoardSpeedups == true) or false
    local pushCsv = type(policy.pushTargets) == "table" and listToCsv(policy.pushTargets)
        or (type(policy.pushTargetsCsv) == "string" and policy.pushTargetsCsv or "furnace,research,troops,gather")

    nav.persistSet(r, "macro_plan_mode", mode)
    nav.persistSet(r, "macro_plan_theme", theme)
    nav.persistSet(r, "macro_plan_day_key", today)
    nav.persistSet(r, "macro_plan_last_probe_ts", nowTs)
    nav.persistSet(r, "macro_plan_hoard_speedups", hoardSpeedups)
    nav.persistSet(r, "macro_plan_push_targets", pushCsv)
    nav.persistSet(r, "macro_plan_done_ts", nowTs)

    return {
        mode = mode,
        theme = theme,
        dayKey = today,
        lastProbeAt = nowTs,
        hoardSpeedups = hoardSpeedups,
        pushTargets = pushCsv,
    }
end

-- P0 Fail-Closed Spend / Top-Up / Paid-Spin Hazard Detector for Event Center & Calendar.
function M.isSpendHazardPresent(r, anchors, opts)
    opts = opts or {}
    if not anchors then return false, nil end
    local list = opts.hazardAnchors or MACRO_PLAN_HAZARD_ANCHORS
    for i = 1, #list do
        local name = list[i]
        if anchors[name] and r.exists(name, { quiet = true }) then
            return true, name
        end
    end
    return false, nil
end

-- Enforces `>= 24px` geometric clearance from ALL P0 cash/diamond/value-pack/paid-spin zones
-- WITHOUT self-blocking valid Event Center Tab 1 `日历` (`event_calendar_tab_icon`) at 1440x3200, 1440x2560, or 720x1280!
local function isSafeMacroPlanTap(r, tx, ty, opts)
    opts = opts or {}
    local sx, sy = r.getScale()
    sx = sx or 1.0
    sy = sy or 1.0
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)

    -- Guard 1: Top-right diamond `+` / Cash Shop cart (`[1040..1440, 0..255]` top_right).
    local cx1, cy1 = r.mapPoint(1040, 0, "top_right")
    local cx2, cy2 = r.mapPoint(1440, 255, "top_right")
    if pointToRectDist(tx, ty, { cx1, cy1, cx2, cy2 }) < safeMargin then
        return false, "top_right_diamond_shop_zone"
    end

    -- Guard 2: City HUD `超值活动` paid value-pack gift rail (ONLY when tapping from City HUD, strictly below `常规活动`).
    if opts.onCityHud == true then
        local vx1, vy1 = r.mapPoint(1210, 540, "top_right")
        local vx2, vy2 = r.mapPoint(1435, 735, "top_right")
        if pointToRectDist(tx, ty, { vx1, vy1, vx2, vy2 }) < safeMargin then
            return false, "city_hud_value_pack_guard"
        end
    end

    -- Guard 3: Event Center SvS shop cart (`[1210..1410, 670..840]` top_right),
    -- Lucky Wheel bottom yellow paid spin bar (`[90..1350, 2935..3160]` bottom),
    -- and Hospital `BtnCompleteNow` (`[323..843, 2966..3146]` bottom).
    local sx1, sy1 = r.mapPoint(1210, 670, "top_right")
    local sx2, sy2 = r.mapPoint(1410, 840, "top_right")
    if pointToRectDist(tx, ty, { sx1, sy1, sx2, sy2 }) < safeMargin then
        return false, "event_shop_cart_guard"
    end
    local bx1, by1 = r.mapPoint(90, 2935, "bottom")
    local bx2, by2 = r.mapPoint(1350, 3160, "bottom")
    if pointToRectDist(tx, ty, { bx1, by1, bx2, by2 }) < safeMargin then
        return false, "bottom_paid_spin_or_complete_now_guard"
    end

    -- Guard 4: Caller / scenario hazard rects (`>= 24px` clearance).
    if type(opts.paidHazardRects) == "table" then
        for i = 1, #opts.paidHazardRects do
            local hr = opts.paidHazardRects[i]
            if type(hr) == "table" and #hr >= 4 then
                local scaled = nav.mapRect(r, hr, hr[5] or hr.attach or "top_left")
                if scaled and pointToRectDist(tx, ty, scaled) < safeMargin then
                    return false, "paid_hazard_proximity"
                end
            end
        end
    end

    return true, nil
end

-- Detects City HUD `常规活动` entry (prefers red-dot-free 3-res `hud_btn_events_regular`, falls back to red-dot signals).
function M.hasEventCenterEntry(r, anchors)
    if not anchors then return false, nil end
    if anchors.hud_btn_events_regular and r.exists("hud_btn_events_regular", { quiet = true }) then
        return true, "hud_btn_events_regular"
    end
    return sharedEventClaim.hasEventHudEntry(r, anchors)
end

-- Detects whether Event Center (`常规活动`) or Event Calendar (`日历`) is currently open across 20:9, 16:9, and 720p.
function M.isEventCenterOrCalendarOpen(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return sharedEventClaim.isEventHubScreen(r, anchors)
        or (anchors.events_regular_title_3res and r.exists("events_regular_title_3res", { quiet = true }))
        or (anchors.mostlords_hall_screen_marker and r.exists("mostlords_hall_screen_marker", { quiet = true }))
        or (anchors.event_calendar_tab_icon and r.exists("event_calendar_tab_icon", { quiet = true }))
        or (anchors.event_calendar_today_pill_marker and r.exists("event_calendar_today_pill_marker", { quiet = true }))
        or (anchors.ranked_event_svs_stage_marker and r.exists("ranked_event_svs_stage_marker", { quiet = true }))
        or (anchors.alliance_duel_screen_marker and r.exists("alliance_duel_screen_marker", { quiet = true }))
        or (anchors.alliance_duel_tab_icon and r.exists("alliance_duel_tab_icon", { quiet = true }))
        or (anchors.ranked_event_turntable_marker and r.exists("ranked_event_turntable_marker", { quiet = true }))
        or false
end

-- Empirically detects active cross-day sprint theme on Event Center / Calendar using deterministic lossless anchors.
-- Always falls back cleanly to `normal_growth` (`hoardSpeedups = false`) so daily F25 progression NEVER starves!
function M.detectActiveTheme(r, anchors, prevPolicy)
    if anchors then
        if anchors.ranked_event_svs_stage_marker and r.exists("ranked_event_svs_stage_marker", { quiet = true }) then
            return {
                theme = "mostlords_svs",
                mode = "push",
                hoardSpeedups = false,
                pushTargets = { "furnace", "research", "troops", "ranked_events" },
            }
        end
        if anchors.mostlords_hall_screen_marker and r.exists("mostlords_hall_screen_marker", { quiet = true }) then
            return {
                theme = "mostlords_hall",
                mode = "push",
                hoardSpeedups = false,
                pushTargets = { "furnace", "research", "troops", "hero", "ranked_events" },
            }
        end
        if (anchors.alliance_duel_screen_marker and r.exists("alliance_duel_screen_marker", { quiet = true }))
            or (anchors.alliance_duel_tab_icon and r.exists("alliance_duel_tab_icon", { quiet = true })) then
            return {
                theme = "alliance_duel",
                mode = "push",
                hoardSpeedups = false,
                pushTargets = { "furnace", "research", "troops", "alliance", "merc_duel" },
            }
        end
        if anchors.ranked_event_turntable_marker and r.exists("ranked_event_turntable_marker", { quiet = true }) then
            return {
                theme = "hero_wheel",
                mode = "push",
                hoardSpeedups = false,
                pushTargets = { "hero", "hero_equip", "ranked_events" },
            }
        end
    end
    if type(prevPolicy) == "table" and prevPolicy.theme and prevPolicy.theme ~= "normal_growth" then
        return prevPolicy
    end
    return {
        theme = "normal_growth",
        mode = "normal_growth",
        hoardSpeedups = false,
        pushTargets = { "furnace", "research", "troops", "gather" },
    }
end

-- Executes ONE bounded, fail-closed Event Center sprint-theme probe & Calendar sync (`commit = true`!).
-- Emits STRICTLY ONE yield event (`macro_plan_dispatched`) + informational `macro_plan_theme_applied` on active sync,
-- OR `macro_plan_standby` when already synced / calendar-only standby without a tab switch target, OR `macro_plan_hazard_blocked`.
-- Returns: status ("dry_commit" | "dispatched" | "standby" | "hazard_blocked" | "waiting"), detail.
function M.stepMacroPlan(r, anchors, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "macro_plan")

    state.synced = state.synced or 0
    state.tabSwipes = state.tabSwipes or 0

    -- 0. Hard P0 Spend / Cash / Diamond / Paid-Spin Shield (FAIL-CLOSED!)
    local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("macro_plan_hazard_blocked", { hazard = hazardName })
        return "hazard_blocked", hazardName
    end

    if not M.isEventCenterOrCalendarOpen(r, anchors) then
        return "waiting", "not_on_event_center"
    end

    -- 1. Probe active timed sprint theme on current Event Center view
    local policy = M.detectActiveTheme(r, anchors, state.detectedPolicy)
    state.detectedPolicy = policy

    -- 2. Sync Event Calendar Tab 1 (`日历`) via lossless `event_calendar_tab_icon` (or 16:9 `events_regular_screen_header_16x9`)
    --    carrying `{ commit = true }` + `captureEvidence("macro_plan_before_commit")` (100% read-only & zero-spend!).
    if not state.calendarTapped then
        local tabAnchor = nil
        if anchors.event_calendar_tab_icon and r.exists("event_calendar_tab_icon", { quiet = true }) then
            tabAnchor = "event_calendar_tab_icon"
        elseif anchors.events_regular_screen_header_16x9 and r.exists("events_regular_screen_header_16x9", { quiet = true }) then
            tabAnchor = "events_regular_screen_header_16x9"
        end
        if tabAnchor then
            local spec = anchors[tabAnchor]
            local px, py, m = r.find(tabAnchor, { quiet = true })
            if px then
                local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                local tx, ty = px + ox * sx, py + oy * sy
                local safeOk, unsafeReason = isSafeMacroPlanTap(r, tx, ty, opts)
                if not safeOk then
                    r.trace("macro_plan_hazard_blocked", {
                        reason = unsafeReason,
                        anchor = tabAnchor,
                        x = math.floor(tx + 0.5),
                        y = math.floor(ty + 0.5),
                    })
                    return "hazard_blocked", unsafeReason
                end
                if type(r.captureEvidence) == "function"
                    and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                        or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                    r.captureEvidence("macro_plan_before_commit", {
                        anchor = tabAnchor,
                        theme = policy.theme,
                        mode = policy.mode,
                        x = math.floor(tx + 0.5),
                        y = math.floor(ty + 0.5),
                    })
                end
                local ok, tag = r.tap(tx, ty, {
                    raw = true,
                    commit = commitFlag,
                    anchor = tabAnchor,
                    label = labelPrefix .. "_sync_calendar",
                    afterMs = delayMs + 850,
                })
                if ok then
                    r.resetStagnation()
                    if tag == "dry_commit" then
                        r.trace("macro_plan_dry_commit", {
                            anchor = tabAnchor,
                            theme = policy.theme,
                            mode = policy.mode,
                            x = math.floor(tx + 0.5),
                            y = math.floor(ty + 0.5),
                        })
                        return "dry_commit", tabAnchor
                    end
                    state.calendarTapped = true
                    state.synced = state.synced + 1
                    local snap = persistStrategy(r, policy)
                    if summary then
                        summary.macroPlanDispatches = (summary.macroPlanDispatches or 0) + 1
                    end
                    r.trace("macro_plan_theme_applied", snap)
                    r.trace("macro_plan_dispatched", {
                        theme = snap.theme,
                        mode = snap.mode,
                        dayKey = snap.dayKey,
                        hoardSpeedups = snap.hoardSpeedups,
                        pushTargets = snap.pushTargets,
                        anchor = tabAnchor,
                        count = state.synced,
                    })
                    return "dispatched", snap.theme
                end
            end
        end

        -- 2b. Wave 56.62 QA micro-fix (mumu1/mumu2 scrolled tab strip): If Event Center auto-scrolled Tab 1 `日历` off-screen left
        --     (and we are NOT already viewing `event_calendar_today_pill_marker`), perform up to 3 bounded aspect-aware right-swipes
        --     strictly inside the top tab bar (`y=408` @ 20:9, `y=270` @ 16:9/720p) to reveal `日历`!
        local onCalendarBody = anchors.event_calendar_today_pill_marker
            and r.exists("event_calendar_today_pill_marker", { quiet = true })
        local maxTabSwipes = tonumber(opts.maxTabSwipes) or 3
        if not onCalendarBody and state.tabSwipes < maxTabSwipes then
            local devW, devH = 1440, 3200
            if type(getScreenSize) == "function" then
                local gw, gh = getScreenSize()
                if type(gw) == "number" and type(gh) == "number" and gw > 0 and gh > 0 then
                    devW, devH = gw, gh
                end
            end
            local tabSwipeY = ((devH / devW) >= 2.0) and 408 or 290
            state.tabSwipes = state.tabSwipes + 1
            r.swipe(220, tabSwipeY, 990, tabSwipeY, 380, { attach = "top" })
            r.sleep(550)
            r.resetStagnation()
            r.trace("macro_plan_swipe_tabs_right", {
                swipe = state.tabSwipes,
                y = tabSwipeY,
                theme = policy.theme,
            })
            return "swiped_tabs", "swipe_" .. tostring(state.tabSwipes)
        end
    end

    -- 3. Calendar already open (`event_calendar_today_pill_marker`) or max tab swipes reached -> persist safe policy & emit standby!
    local snap = persistStrategy(r, policy)
    r.trace("macro_plan_theme_applied", snap)
    r.trace("macro_plan_standby", {
        reason = "calendar_already_synced",
        theme = snap.theme,
        mode = snap.mode,
        cooldownSec = MACRO_PLAN_COOLDOWN_SEC,
    })
    return "standby", snap.theme
end

-- Helper: exits Event Center (`常规活动` / `日历`) cleanly back to City HUD via `<` (`btn_top_left_back_arrow`).
local function exitMacroPlanStep(r, anchors, tracker, delay)
    if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
        return true, "city_hud"
    end
    if anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }) then
        if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 }) then
            tracker._closeXStreak = 0
            r.resetStagnation()
            return false, "back_arrow_events"
        end
    end
    if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
        return false, "try_back_or_close"
    end
    return false, "waiting"
end

-- Registers periodic low-overhead Cross-Day Strategy Orchestrator flow (`loop_macro_plan_*`, 45m–60m cooldown) for `mod_autoloop`.
function M.registerMacroPlanFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "loop_macro_plan"
    local nextState = opts.nextState
    local summary = opts.summary
    local onDone = opts.onDone
    local probeCooldownSec = tonumber(opts.probeCooldownSec) or MACRO_PLAN_COOLDOWN_SEC
    local delay = (tracker and tracker.actionDelayMs) or 650

    local sEnter = prefix .. "_enter"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local st = {
        enterTries = 0,
        waitTicks = 0,
        exitTicks = 0,
        exitIdleSteps = 0,
        backSettleTicks = 0,
        outcome = "unknown",
        work = { synced = 0, calendarTapped = false, tabSwipes = 0, detectedPolicy = nil },
    }

    local function resetFlow()
        st.enterTries = 0
        st.waitTicks = 0
        st.exitTicks = 0
        st.exitIdleSteps = 0
        st.backSettleTicks = 0
        st.outcome = "unknown"
        st.work.synced = 0
        st.work.calendarTapped = false
        st.work.tabSwipes = 0
        st.work.detectedPolicy = nil
    end

    local function finish(r, reason)
        local finalReason = reason or st.outcome or "macro_plan_done"
        local syncedCount = st.work.synced or 0
        local cdSec = (finalReason == "locked" or finalReason == "standby")
            and MACRO_PLAN_LOCKED_COOLDOWN_SEC or MACRO_PLAN_COOLDOWN_SEC
        r.trace("macro_plan_done", {
            reason = finalReason,
            synced = syncedCount,
            cooldownSec = cdSec,
            policy = M.getPolicySnapshot(r),
        })
        if type(onDone) == "function" then
            onDone(r, finalReason, syncedCount, cdSec)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("macro_plan_complete")
    end

    rt.state(sEnter, function(r)
        local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
        if hazardHit then
            st.outcome = "hazard_blocked"
            r.trace("macro_plan_hazard_blocked", { phase = "enter", hazard = hazardName })
            st.exitTicks = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end

        if M.isEventCenterOrCalendarOpen(r, anchors) then
            st.waitTicks = 0
            return sAct
        end

        if nav.isInCity(r, anchors) then
            local inCd, remSec = M.isWithinProbeCooldown(r, probeCooldownSec)
            if inCd then
                st.outcome = "standby"
                r.trace("macro_plan_standby", {
                    reason = "within_probe_cooldown",
                    remainingSec = remSec,
                    policy = M.getPolicySnapshot(r),
                })
                return finish(r, "standby")
            end

            local hasEntry, entryAnchor = M.hasEventCenterEntry(r, anchors)
            if hasEntry and entryAnchor and st.enterTries < 2 then
                st.enterTries = st.enterTries + 1
                if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 1100 }) then
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("macro_plan_open_events", { anchor = entryAnchor, attempt = st.enterTries })
                    return
                end
            end

            st.outcome = "locked"
            nav.persistSet(r, "macro_plan_done_ts", os.time())
            r.trace("macro_plan_locked", { reason = "event_center_unavailable", cooldownSec = MACRO_PLAN_LOCKED_COOLDOWN_SEC })
            return finish(r, "locked")
        end

        st.waitTicks = st.waitTicks + 1
        local maxEnterWait = (st.enterTries >= 1) and 12 or 5
        local waitSleepMs = (st.enterTries >= 1) and 500 or 400
        if st.waitTicks >= maxEnterWait then
            st.outcome = "locked"
            nav.persistSet(r, "macro_plan_done_ts", os.time())
            r.trace("macro_plan_locked", { reason = "enter_timeout", cooldownSec = MACRO_PLAN_LOCKED_COOLDOWN_SEC })
            st.exitTicks = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end
        if st.enterTries >= 1 and (st.waitTicks == 4 or st.waitTicks == 8) then
            r.heartbeat("macro_plan_events_transition")
        end
        r.sleep(waitSleepMs)
    end)

    rt.state(sAct, function(r)
        local status, detail = M.stepMacroPlan(r, anchors, tracker, st.work, {
            summary = summary,
            commit = true,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "macro_plan",
        })
        if status == "swiped_tabs" then
            st.waitTicks = 0
            return
        end
        if status == "dry_commit" or status == "dispatched" or status == "standby" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("macro_plan_act_finish", { outcome = status, detail = detail, synced = st.work.synced })
            st.exitTicks = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "standby"
            nav.persistSet(r, "macro_plan_done_ts", os.time())
            r.trace("macro_plan_standby", { reason = "act_wait_timeout", cooldownSec = MACRO_PLAN_COOLDOWN_SEC })
            st.exitTicks = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end
        r.sleep(400)
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            return finish(r, st.outcome)
        end
        if st.backSettleTicks > 0 and not nav.isOnCityOrWorldHud(r, anchors) then
            st.backSettleTicks = st.backSettleTicks - 1
            r.heartbeat("macro_plan_city_return_settle")
            r.sleep(500)
            return
        end
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks > 14 then
            return finish(r, st.outcome or "exit_timeout")
        end
        local _, exitTag = exitMacroPlanStep(r, anchors, tracker, delay)
        if exitTag == "back_arrow_events" then
            st.backSettleTicks = 4
            st.exitIdleSteps = 0
        elseif exitTag == "waiting" and not nav.isOnCityOrWorldHud(r, anchors) then
            st.exitIdleSteps = st.exitIdleSteps + 1
            if st.exitIdleSteps >= 4 then
                st.exitIdleSteps = 0
                r.key("back", { afterMs = delay + 550 })
                r.resetStagnation()
            else
                r.sleep(500)
            end
        else
            st.exitIdleSteps = 0
        end
    end)

    return sEnter
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "macro_plan"` | `"mod_macro_plan"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` -> clean City HUD or `HOMING_FAILED`)
--   Phase 1: `macro_plan_solo_enter` (City HUD -> Event Center `常规活动` via `hud_btn_events_regular` / red-dot signals)
--   Phase 2: `macro_plan_solo_act` (`M.stepMacroPlan(..., { commit = true })`: Event Center theme probe + Calendar sync OR standby/hazard_blocked)
--   Phase 3: `macro_plan_homing_exit` (mandatory Post-Homing: `<` + 4-tick settle cleanly back to City HUD -> `SUCC_EXIT (macro_plan_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 14
    local probeCooldownSec = tonumber(opts.probeCooldownSec) or MACRO_PLAN_COOLDOWN_SEC

    local sHoming = "homing_to_city"
    local sEnter = "macro_plan_solo_enter"
    local sAct = "macro_plan_solo_act"
    local sExit = "macro_plan_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        enterTries = 0,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        backSettleTicks = 0,
        outcome = "unknown",
        work = { synced = 0, calendarTapped = false, tabSwipes = 0, detectedPolicy = nil },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.enterTries = 0
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.backSettleTicks = 0
        st.outcome = "unknown"
        st.work.synced = 0
        st.work.calendarTapped = false
        st.work.tabSwipes = 0
        st.work.detectedPolicy = nil
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps, arrowless splash key:back fallback!).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.enterTries = 0
            st.waitTicks = 0
            tracker._closeXStreak = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("macro_plan_pre_homing_city", { phase = "phase0" })
            end
            r.trace("macro_plan_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("macro_plan_homing_failed", { steps = st.homingSteps })
            r.fail("HOMING_FAILED")
            return
        end

        local _, exitTag = exitMacroPlanStep(r, anchors, tracker, delay)
        if exitTag == "waiting" and not nav.isOnCityOrWorldHud(r, anchors) then
            st.homingIdleSteps = st.homingIdleSteps + 1
            if st.homingIdleSteps >= 1 then
                r.key("back", { afterMs = delay + 550 })
                r.resetStagnation()
                r.trace("homing_key_back_fallback", { steps = st.homingSteps, phase = "pre_homing" })
            end
        else
            st.homingIdleSteps = 0
        end
    end)

    -- Phase 1: Entry Driver -> City HUD -> Regular Events (`常规活动`).
    rt.state(sEnter, function(r)
        if select(1, M.isSpendHazardPresent(r, anchors, opts)) then
            st.waitTicks = 0
            return sAct
        end

        if M.isEventCenterOrCalendarOpen(r, anchors) then
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("macro_plan_events_entered", {})
            end
            return sAct
        end

        if nav.isInCity(r, anchors) then
            local inCd, remSec = M.isWithinProbeCooldown(r, probeCooldownSec)
            if inCd then
                st.outcome = "standby"
                r.trace("macro_plan_standby", { reason = "within_probe_cooldown", remainingSec = remSec })
                st.exitSteps = 0
                st.exitIdleSteps = 0
                st.backSettleTicks = 0
                return sExit
            end

            local hasEntry, entryAnchor = M.hasEventCenterEntry(r, anchors)
            if hasEntry and entryAnchor and st.enterTries < 2 then
                st.enterTries = st.enterTries + 1
                if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 1100 }) then
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("macro_plan_solo_open_events", { anchor = entryAnchor, attempt = st.enterTries })
                    return
                end
            end

            st.outcome = "locked"
            nav.persistSet(r, "macro_plan_done_ts", os.time())
            r.trace("macro_plan_locked", { reason = "event_center_unavailable", cooldownSec = MACRO_PLAN_LOCKED_COOLDOWN_SEC })
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        local maxEnterWait = (st.enterTries >= 1) and 12 or 5
        local waitSleepMs = (st.enterTries >= 1) and 500 or 350
        if st.waitTicks >= maxEnterWait then
            st.outcome = "locked"
            nav.persistSet(r, "macro_plan_done_ts", os.time())
            r.trace("macro_plan_locked", { reason = "solo_enter_timeout", cooldownSec = MACRO_PLAN_LOCKED_COOLDOWN_SEC })
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end
        if st.enterTries >= 1 and (st.waitTicks == 4 or st.waitTicks == 8) then
            r.heartbeat("macro_plan_events_transition")
        end
        r.sleep(waitSleepMs)
    end)

    -- Phase 2: Fail-Closed Event Center Sprint-Theme Probe & Calendar Sync (`commit = true`!).
    rt.state(sAct, function(r)
        local status, detail = M.stepMacroPlan(r, anchors, tracker, st.work, {
            commit = true,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "macro_plan_solo",
        })
        if status == "swiped_tabs" then
            st.waitTicks = 0
            return
        end
        if status == "dry_commit" or status == "dispatched" or status == "standby" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("macro_plan_solo_act_finish", { outcome = status, detail = detail, synced = st.work.synced })
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "standby"
            nav.persistSet(r, "macro_plan_done_ts", os.time())
            r.trace("macro_plan_standby", { reason = "solo_act_timeout", cooldownSec = MACRO_PLAN_COOLDOWN_SEC })
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> exit Event Center (`<`) with 4-tick settle cleanly back to City HUD -> SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            local syncedCount = st.work.synced
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("macro_plan_post_homing_city", { outcome = finalOutcome, synced = syncedCount })
            end
            r.trace("macro_plan_solo_done", {
                outcome = finalOutcome,
                synced = syncedCount,
                policy = M.getPolicySnapshot(r),
            })
            resetSoloState()
            r.succeed("macro_plan_solo_complete")
            return
        end

        if st.backSettleTicks > 0 and not nav.isOnCityOrWorldHud(r, anchors) then
            st.backSettleTicks = st.backSettleTicks - 1
            r.heartbeat("macro_plan_city_return_settle")
            r.sleep(500)
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("macro_plan_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        local _, exitTag = exitMacroPlanStep(r, anchors, tracker, delay)
        if exitTag == "back_arrow_events" then
            st.backSettleTicks = 4
            st.exitIdleSteps = 0
        elseif exitTag == "waiting" and not nav.isOnCityOrWorldHud(r, anchors) then
            st.exitIdleSteps = st.exitIdleSteps + 1
            if st.exitIdleSteps >= 4 then
                st.exitIdleSteps = 0
                r.key("back", { afterMs = delay + 550 })
                r.resetStagnation()
                r.trace("homing_key_back_fallback", { steps = st.exitSteps, phase = "post_homing" })
            else
                r.sleep(500)
            end
        else
            st.exitIdleSteps = 0
        end
    end)

    return sHoming
end

return M
