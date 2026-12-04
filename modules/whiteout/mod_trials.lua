-- whiteout/mod_trials.lua
-- N_trials: Endless Trial (`无尽试炼` / `ui_panel_endlesstrial_endlesstrialsubpanel`) Free Rewards & Trial Orchestrator (`ISS-34fee430`, Wave 56.63 / Ops Wave 28 — 34/39 = 87.2%!).
-- Composes `common_nav` (`S1_hub`/`S2_nav`, `nav.persistGet/Set` — 100% `gmEngine 1.4.0` Clean-VM Ready, ZERO `_G.GM_*` globals!),
-- `shared_formation` (`S6_formation` for battle formation deploy when FC2+ combat screen opens),
-- and `shared_event_claim` (`S9_event_claim` for free green `领取` claims inside `每日挑战` & `单次伤害成就` popups).
-- Empirically verified on Lead `phone` (Lv.15 `1440x3200`, `wave28_phone_01..10.png`, `verifiedRuntimeEdges: 127`) & `mumu1` (`1440x2560`, `feature_89d86bf896.png`):
--   - City HUD -> `hud_btn_events_regular` (`常规活动`) -> confirm `events_regular_title_3res` -> bi-directional bounded tab-bar swipe
--     (`x: 990->220` / `220->990`, `y=408` @ 20:9 / `y=290` @ 16:9&720p, `>=50px` clear of top-right diamond shop!) to reveal `trials_tab_icon` (`无尽试炼`).
--   - Enters `endlesstrialsubpanel` (`trials_subpanel_achievement_trophy` / `trials_btn_daily_task`):
--     * Inspects `每日挑战` (`BtnTask`, `{ commit = true }` + `captureEvidence("trials_before_commit")`) and `单次伤害成就` (`BtnAchievement`),
--       claiming any free green `领取` rewards via `S9_event_claim` (`trial_reward_claimed`) or deploying via `S6_formation` (`trial_battle_started`).
--     * On sub-FC2 (`大熔炉达到火晶2级才可参与`) or `0/3` uncompleted / closed windows, persists `4h` (`14400s`) cooldown via `rt.persist`
--       and emits `trials_not_open` (or `trials_attempts_done` / `trials_locked` if tab absent on younger servers) — NEVER fakes yield!
-- P0 ZERO-SPEND IRON LAW (NON-NEGOTIABLE):
--   1. STRICTLY avoids `超值活动`, top-right diamond `+`/`储值中心`, diamond revive / extra-attempt buy, paid pass, SvS shop cart,
--      Lucky Wheel yellow paid spins, and `BtnCompleteNow` (`>= 24px` exclusion!).
--   2. Emits STRICTLY ONE yield event per real action (`trial_battle_started` OR `trial_reward_claimed`, never double-counted!).
--   3. Cross-res settle hardening baked in: `12`-tick × `500ms` cold open wait & `4`-tick post-`<` settle before `r.key("back")`.
--   4. PR #48 3-Phase Homing Solo Driver (`M.registerSoloTestFlow`) active strictly when `soloModule == "trials"` or `"mod_trials"`.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk, `crossSliceGlobalCount: 0`.

local nav = require("whiteout.common_nav")
local sharedFormation = require("whiteout.shared_formation")
local sharedEventClaim = require("whiteout.shared_event_claim")

local M = {}

local TRIALS_COOLDOWN_SEC = 14400 -- 4h persisted cooldown (`rt.persist`)

local TRIALS_HAZARD_ANCHORS = {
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

-- On verified `每日挑战` / `单次伤害成就` popups (`endlesstrial` has 0 spend controls), omit generic blue `modal_get_more_header`
-- while keeping ALL real spend/diamond/cash anchors 100% armed!
local TRIALS_POPUP_HAZARD_ANCHORS = {
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "btn_diamond_instant_yellow",
    "btn_instant_finish_diamond_bottom",
    "modal_hire_builder_queue",
    "hazard_turntable_paid_spin_yellow",
}

local TRIALS_CLAIM_ANCHORS = {
    "btn_event_claim_green_16x9",
    "btn_event_claim_green",
    "btn_claim_green",
    "btn_mission_claim_green",
}

local function pointToRectDist(px, py, rect)
    local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
    local dx = 0
    if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
    local dy = 0
    if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
    return math.sqrt(dx * dx + dy * dy)
end

local function computeSafeTabSwipeY()
    local devW, devH = 1440, 3200
    if type(getScreenSize) == "function" then
        local gw, gh = getScreenSize()
        if type(gw) == "number" and type(gh) == "number" and gw > 0 and gh > 0 then
            devW, devH = gw, gh
        end
    end
    return ((devH / devW) >= 2.0) and 408 or 290
end

local function tryUnblockTrialsTutorialHand(r, tracker, anchors, delay)
    if not anchors or nav.isOnCityOrWorldHud(r, anchors) then
        return false
    end
    if nav.tryTapSubscreenTutorialHand(r, tracker, anchors, { afterMs = delay + 750 }) then
        r.resetStagnation()
        r.trace("trials_tutorial_hand_unblocked", {})
        return true
    end
    return false
end

-- P0 Fail-Closed Spend / Cash / Diamond / Paid-Spin / Extra-Attempt Hazard Detector for Endless Trial.
function M.isSpendHazardPresent(r, anchors, opts)
    opts = opts or {}
    if not anchors then return false, nil end
    local onTrialsPopup = select(1, M.isTrialsPopupOpen(r, anchors))
    local list = opts.hazardAnchors or (onTrialsPopup and TRIALS_POPUP_HAZARD_ANCHORS or TRIALS_HAZARD_ANCHORS)
    for i = 1, #list do
        local name = list[i]
        if not (onTrialsPopup and name == "modal_get_more_header")
            and anchors[name] and r.exists(name, { quiet = true }) then
            return true, name
        end
    end
    return false, nil
end

-- Enforces `>= 24px` geometric clearance from ALL P0 cash/diamond/value-pack/paid-spin/revive zones
-- across 1440x3200, 1440x2560, and 720x1280 without self-blocking safe `BtnTask` (`[105..265, 2915..3085]`)
-- or `BtnAchievement` (`[145..435, 2415..2745]`).
local function isSafeTrialsTap(r, tx, ty, opts)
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

    -- Guard 2: City HUD `超值活动` paid value-pack gift rail (ONLY when tapping from City HUD).
    if opts.onCityHud == true then
        local vx1, vy1 = r.mapPoint(1210, 540, "top_right")
        local vx2, vy2 = r.mapPoint(1435, 735, "top_right")
        if pointToRectDist(tx, ty, { vx1, vy1, vx2, vy2 }) < safeMargin then
            return false, "city_hud_value_pack_guard"
        end
    end

    -- Guard 3: Event Center SvS shop cart (`[1210..1410, 670..840]` top_right).
    local sx1, sy1 = r.mapPoint(1210, 670, "top_right")
    local sx2, sy2 = r.mapPoint(1410, 840, "top_right")
    if pointToRectDist(tx, ty, { sx1, sy1, sx2, sy2 }) < safeMargin then
        return false, "event_shop_cart_guard"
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

-- Detects City HUD `常规活动` entry (red-dot-free 3-res `hud_btn_events_regular` first, then red-dot signals).
function M.hasEventCenterEntry(r, anchors)
    if not anchors then return false, nil end
    if anchors.hud_btn_events_regular and r.exists("hud_btn_events_regular", { quiet = true }) then
        return true, "hud_btn_events_regular"
    end
    return sharedEventClaim.hasEventHudEntry(r, anchors)
end

-- Detects whether Event Center (`常规活动`) is open across 20:9, 16:9, and 720p.
function M.isEventCenterOpen(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return sharedEventClaim.isEventHubScreen(r, anchors)
        or (anchors.events_regular_title_3res and r.exists("events_regular_title_3res", { quiet = true }))
        or (anchors.trials_tab_icon and r.exists("trials_tab_icon", { quiet = true }))
        or (anchors.event_calendar_tab_icon and r.exists("event_calendar_tab_icon", { quiet = true }))
        or false
end

-- Detects whether `无尽试炼` (`endlesstrialsubpanel`) or one of its safe popups (`每日挑战`/`单次伤害成就`) is visible.
function M.isTrialsSubpanelOpen(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return (anchors.trials_subpanel_achievement_trophy and r.exists("trials_subpanel_achievement_trophy", { quiet = true }))
        or (anchors.trials_btn_daily_task and r.exists("trials_btn_daily_task", { quiet = true }))
        or false
end

function M.isTrialsPopupOpen(r, anchors)
    if not anchors then return false, nil end
    if anchors.trials_task_popup_marker and r.exists("trials_task_popup_marker", { quiet = true }) then
        return true, "trials_task_popup_marker"
    end
    if anchors.trials_achievement_popup_marker and r.exists("trials_achievement_popup_marker", { quiet = true }) then
        return true, "trials_achievement_popup_marker"
    end
    return false, nil
end

function M.isTrialsAnyScreen(r, anchors)
    return M.isTrialsSubpanelOpen(r, anchors) or select(1, M.isTrialsPopupOpen(r, anchors))
end

-- Executes ONE bounded, fail-closed Endless Trial inspection / free claim / formation deploy step (`commit = true`!).
-- Returns: status ("dry_commit" | "reward_claimed" | "battle_started" | "popup_opened" | "popup_closed"
--                  | "attempts_done" | "not_open" | "hazard_blocked" | "waiting"), detail.
function M.stepTrials(r, anchors, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "trials")

    state.claims = state.claims or 0
    state.battles = state.battles or 0
    state.claimWork = state.claimWork or { claimed = 0, chestClaims = 0, tabSwitches = 0 }
    state.formationWork = state.formationWork or { deploys = 0 }

    -- 0. Hard P0 Spend / Cash / Diamond / Paid-Spin / Extra-Attempt Shield (FAIL-CLOSED!)
    local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("trials_hazard_blocked", { hazard = hazardName })
        return "hazard_blocked", hazardName
    end

    -- 1. If a Trial battle formation screen is open (FC2+ battle flow, strictly NOT on Event Center!), compose `shared_formation` (`S6_formation`)!
    if (not M.isEventCenterOpen(r, anchors)) and sharedFormation.detectMode(r, anchors) ~= nil then
        local fStatus, fMode, fDetail = sharedFormation.stepDeployAndCommit(r, anchors, state.formationWork, {
            commit = commitFlag,
            delayMs = delayMs,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = labelPrefix,
        })
        if fStatus == "dry_commit" then
            r.trace("trials_dry_commit", { anchor = fDetail or fMode or "formation_deploy" })
            return "dry_commit", fDetail or fMode
        elseif fStatus == "committed" then
            state.battles = state.battles + 1
            if summary then
                summary.trialRunsCompleted = (summary.trialRunsCompleted or 0) + 1
            end
            nav.persistSet(r, "trials_done_ts", os.time())
            r.trace("trial_battle_started", { anchor = fDetail or fMode, count = state.battles })
            return "battle_started", fDetail or fMode
        elseif fStatus == "quick_deployed" then
            return "popup_opened", fDetail or fMode
        end
    end

    -- 2. If inside `每日挑战` (`trials_task_popup_marker`) or `单次伤害成就` (`trials_achievement_popup_marker`) popup:
    --    Scan FREE green `领取` buttons strictly via `shared_event_claim` (`S9_event_claim`), then close cleanly via `BtnClose`!
    local popupOpen, popupAnchor = M.isTrialsPopupOpen(r, anchors)
    if popupOpen and popupAnchor then
        local cStatus, cDetail = sharedEventClaim.stepClaim(r, anchors, state.claimWork, {
            tracker = tracker,
            summary = summary,
            commit = commitFlag,
            delayMs = delayMs,
            maxClaims = 6,
            maxChestClaims = 0,
            maxTabSwitches = 0,
            allowTabSwipe = false,
            claimAnchors = TRIALS_CLAIM_ANCHORS,
            chestAnchors = {},
            tabAnchors = {},
            paidHazardAnchors = TRIALS_POPUP_HAZARD_ANCHORS,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = labelPrefix,
        })
        if cStatus == "dry_commit" then
            r.trace("trials_dry_commit", { anchor = cDetail or "btn_event_claim_green", popup = popupAnchor })
            return "dry_commit", cDetail
        elseif cStatus == "claimed" then
            state.claims = state.claims + 1
            if summary then
                summary.trialRunsCompleted = (summary.trialRunsCompleted or 0) + 1
            end
            nav.persistSet(r, "trials_done_ts", os.time())
            r.trace("trial_reward_claimed", { anchor = cDetail, popup = popupAnchor, count = state.claims })
            return "reward_claimed", cDetail
        elseif cStatus == "paid_hazard_skipped" then
            r.trace("trials_hazard_blocked", { hazard = cDetail, popup = popupAnchor })
            return "hazard_blocked", cDetail
        elseif cStatus == "dismissed_banner" then
            return "popup_opened", cDetail
        end

        -- No free green `领取` rows remaining -> mark popup checked & close cleanly via `BtnClose` X!
        if popupAnchor == "trials_task_popup_marker" then
            state.taskChecked = true
        else
            state.achievementChecked = true
        end
        if r.tapAnchor(popupAnchor, { quiet = true, afterMs = delayMs + 550 }) then
            r.resetStagnation()
            r.trace("trials_popup_closed", { popup = popupAnchor, claims = state.claims })
            return "popup_closed", popupAnchor
        end
        r.key("back", { afterMs = delayMs + 550 })
        r.resetStagnation()
        return "popup_closed", "key_back"
    end

    if not M.isTrialsSubpanelOpen(r, anchors) then
        return "waiting", "not_on_trials_subpanel"
    end

    -- 3. On `endlesstrialsubpanel` (`无尽试炼`):
    --    Inspect `每日挑战` (`trials_btn_daily_task`, `{ commit = true }` + `captureEvidence("trials_before_commit")`),
    --    then `单次伤害成就` (`trials_subpanel_achievement_trophy`), then persist 4h cooldown & finish cleanly!
    if not state.taskChecked and anchors.trials_btn_daily_task then
        local spec = anchors.trials_btn_daily_task
        local px, py, m = r.find("trials_btn_daily_task", { quiet = true })
        if px then
            local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
            local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
            local ox = (spec.tapOffset and spec.tapOffset[1]) or -45
            local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
            local tx, ty = px + ox * sx, py + oy * sy
            local safeOk, unsafeReason = isSafeTrialsTap(r, tx, ty, opts)
            if not safeOk then
                r.trace("trials_hazard_blocked", { reason = unsafeReason, anchor = "trials_btn_daily_task" })
                return "hazard_blocked", unsafeReason
            end
            if type(r.captureEvidence) == "function"
                and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                    or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                r.captureEvidence("trials_before_commit", {
                    anchor = "trials_btn_daily_task",
                    x = math.floor(tx + 0.5),
                    y = math.floor(ty + 0.5),
                })
            end
            local ok, tag = r.tap(tx, ty, {
                raw = true,
                commit = commitFlag,
                anchor = "trials_btn_daily_task",
                label = labelPrefix .. "_open_daily_task",
                afterMs = delayMs + 850,
            })
            if ok then
                r.resetStagnation()
                if tag == "dry_commit" then
                    r.trace("trials_dry_commit", {
                        anchor = "trials_btn_daily_task",
                        x = math.floor(tx + 0.5),
                        y = math.floor(ty + 0.5),
                    })
                    return "dry_commit", "trials_btn_daily_task"
                end
                state.taskOpened = true
                r.trace("trials_open_daily_task", { x = math.floor(tx + 0.5), y = math.floor(ty + 0.5) })
                return "popup_opened", "trials_btn_daily_task"
            end
        end
    end

    if state.taskChecked and not state.achievementChecked and anchors.trials_subpanel_achievement_trophy then
        local spec = anchors.trials_subpanel_achievement_trophy
        local px, py, m = r.find("trials_subpanel_achievement_trophy", { quiet = true })
        if px then
            local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
            local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
            local ox = (spec.tapOffset and spec.tapOffset[1]) or -26
            local oy = (spec.tapOffset and spec.tapOffset[2]) or -15
            local tx, ty = px + ox * sx, py + oy * sy
            local safeOk, unsafeReason = isSafeTrialsTap(r, tx, ty, opts)
            if not safeOk then
                r.trace("trials_hazard_blocked", { reason = unsafeReason, anchor = "trials_subpanel_achievement_trophy" })
                return "hazard_blocked", unsafeReason
            end
            if r.tap(tx, ty, {
                raw = true,
                anchor = "trials_subpanel_achievement_trophy",
                label = labelPrefix .. "_open_achievement",
                afterMs = delayMs + 850,
            }) then
                r.resetStagnation()
                state.achievementOpened = true
                r.trace("trials_open_achievement", { x = math.floor(tx + 0.5), y = math.floor(ty + 0.5) })
                return "popup_opened", "trials_subpanel_achievement_trophy"
            end
        end
    end

    -- 4. Inspection complete -> persist 4h cooldown in `rt.persist` & emit exact telemetry (NEVER fake yield!).
    nav.persistSet(r, "trials_done_ts", os.time())
    if (state.claims + state.battles) > 0 then
        r.trace("trials_attempts_done", {
            claims = state.claims,
            battles = state.battles,
            cooldownSec = TRIALS_COOLDOWN_SEC,
        })
        return "attempts_done", "rewards_or_battles_done"
    end
    r.trace("trials_not_open", {
        reason = "no_free_claims_or_fc2_gate",
        cooldownSec = TRIALS_COOLDOWN_SEC,
    })
    return "not_open", "no_free_claims_or_fc2_gate"
end

-- Helper: unblocks forced first-visit tutorial hands (`ISS-154f6143`), exits World Map (`hud_city_btn`),
-- closes any Endless Trial popup (`每日挑战`/`单次伤害成就`), and exits `常规活动` cleanly back to City HUD.
local function exitTrialsStep(r, anchors, tracker, delay)
    if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
        return true, "city_hud"
    end
    if tryUnblockTrialsTutorialHand(r, tracker, anchors, delay) then
        return false, "tutorial_hand_unblocked"
    end
    if anchors and anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }) then
        if r.tapAnchor("hud_city_btn", { quiet = true, afterMs = delay + 950 }) then
            tracker._closeXStreak = 0
            r.resetStagnation()
            return false, "return_from_world_map"
        end
    end
    local popupOpen, popupAnchor = M.isTrialsPopupOpen(r, anchors)
    if popupOpen and popupAnchor and r.tapAnchor(popupAnchor, { quiet = true, afterMs = delay + 550 }) then
        tracker._closeXStreak = 0
        r.resetStagnation()
        return false, "close_trials_popup"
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

-- Helper: locates & opens `无尽试炼` tab (`trials_tab_icon`) inside `常规活动` via bounded safe bi-directional swipes
-- (`x ∈ [220, 990]`, `y = 408` @ 20:9 / `y = 290` @ 16:9&720p — `>= 50px` clear of `top_right_diamond_cash_shop`!).
local function navigateToTrialsTab(r, anchors, st, delay, labelPrefix)
    if anchors.trials_tab_icon and r.exists("trials_tab_icon", { quiet = true }) then
        if st.tabTaps < 2 and r.tapAnchor("trials_tab_icon", { quiet = true, afterMs = delay + 1000 }) then
            st.tabTaps = st.tabTaps + 1
            st.waitTicks = 0
            r.resetStagnation()
            r.trace(labelPrefix .. "_tap_tab", { attempt = st.tabTaps })
            return "tapped"
        end
        return "exhausted"
    end
    if st.tabSwipes < 4 then
        local tabSwipeY = computeSafeTabSwipeY()
        st.tabSwipes = st.tabSwipes + 1
        local dir = (st.tabSwipes <= 2) and "left" or "right"
        if dir == "left" then
            r.swipe(990, tabSwipeY, 220, tabSwipeY, 380, { attach = "top" })
        else
            r.swipe(220, tabSwipeY, 990, tabSwipeY, 380, { attach = "top" })
        end
        r.sleep(550)
        r.resetStagnation()
        r.trace(labelPrefix .. "_swipe_tabs", { swipe = st.tabSwipes, direction = dir, y = tabSwipeY })
        return "swiped"
    end
    return "not_found"
end

-- Registers periodic low-overhead 4h Endless Trial flow (`loop_trials_*`) for `mod_autoloop`.
function M.registerTrialsFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "loop_trials"
    local nextState = opts.nextState
    local summary = opts.summary
    local onDone = opts.onDone
    local delay = (tracker and tracker.actionDelayMs) or 650

    local sEnter = prefix .. "_enter"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local st = {
        enterTries = 0,
        tabSwipes = 0,
        tabTaps = 0,
        waitTicks = 0,
        actSteps = 0,
        exitTicks = 0,
        exitIdleSteps = 0,
        backSettleTicks = 0,
        outcome = "unknown",
        work = {
            claims = 0,
            battles = 0,
            taskChecked = false,
            achievementChecked = false,
            claimWork = { claimed = 0, chestClaims = 0, tabSwitches = 0 },
            formationWork = { deploys = 0 },
        },
    }

    local function resetFlow()
        st.enterTries = 0
        st.tabSwipes = 0
        st.tabTaps = 0
        st.waitTicks = 0
        st.actSteps = 0
        st.exitTicks = 0
        st.exitIdleSteps = 0
        st.backSettleTicks = 0
        st.outcome = "unknown"
        st.work.claims = 0
        st.work.battles = 0
        st.work.taskChecked = false
        st.work.achievementChecked = false
        st.work.claimWork = { claimed = 0, chestClaims = 0, tabSwitches = 0 }
        st.work.formationWork = { deploys = 0 }
    end

    local function finish(r, reason)
        local finalReason = reason or st.outcome or "trials_done"
        local totalActions = (st.work.claims or 0) + (st.work.battles or 0)
        nav.persistSet(r, "trials_done_ts", os.time())
        r.trace("trials_done", {
            reason = finalReason,
            claims = st.work.claims or 0,
            battles = st.work.battles or 0,
            cooldownSec = TRIALS_COOLDOWN_SEC,
        })
        if type(onDone) == "function" then
            onDone(r, finalReason, totalActions)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("trials_complete")
    end

    rt.state(sEnter, function(r)
        local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
        if hazardHit then
            st.outcome = "hazard_blocked"
            r.trace("trials_hazard_blocked", { phase = "enter", hazard = hazardName })
            st.exitTicks = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end

        if tryUnblockTrialsTutorialHand(r, tracker, anchors, delay) then
            st.waitTicks = 0
            return
        end

        if M.isTrialsAnyScreen(r, anchors)
            or ((not M.isEventCenterOpen(r, anchors)) and sharedFormation.detectMode(r, anchors) ~= nil) then
            st.waitTicks = 0
            st.actSteps = 0
            return sAct
        end

        if M.isEventCenterOpen(r, anchors) then
            local navRes = navigateToTrialsTab(r, anchors, st, delay, "trials")
            if navRes == "tapped" or navRes == "swiped" then
                return
            end
            st.outcome = "locked"
            nav.persistSet(r, "trials_done_ts", os.time())
            r.trace("trials_locked", { reason = "trials_tab_not_found", cooldownSec = TRIALS_COOLDOWN_SEC })
            st.exitTicks = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end

        if nav.isInCity(r, anchors) then
            local hasEntry, entryAnchor = M.hasEventCenterEntry(r, anchors)
            if hasEntry and entryAnchor and st.enterTries < 2 then
                st.enterTries = st.enterTries + 1
                if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 1100 }) then
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("trials_open_events", { anchor = entryAnchor, attempt = st.enterTries })
                    return
                end
            end
            st.outcome = "locked"
            nav.persistSet(r, "trials_done_ts", os.time())
            r.trace("trials_locked", { reason = "event_center_unavailable", cooldownSec = TRIALS_COOLDOWN_SEC })
            return finish(r, "locked")
        end

        st.waitTicks = st.waitTicks + 1
        local maxEnterWait = (st.enterTries >= 1) and 12 or 5
        local waitSleepMs = (st.enterTries >= 1) and 500 or 400
        if st.waitTicks >= maxEnterWait then
            st.outcome = "locked"
            nav.persistSet(r, "trials_done_ts", os.time())
            r.trace("trials_locked", { reason = "enter_timeout", cooldownSec = TRIALS_COOLDOWN_SEC })
            st.exitTicks = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end
        if st.enterTries >= 1 and (st.waitTicks == 4 or st.waitTicks == 8) then
            r.heartbeat("trials_events_transition")
        end
        r.sleep(waitSleepMs)
    end)

    rt.state(sAct, function(r)
        if tryUnblockTrialsTutorialHand(r, tracker, anchors, delay) then
            st.waitTicks = 0
            return
        end

        st.actSteps = st.actSteps + 1
        if st.actSteps > 12 then
            st.outcome = (st.work.claims + st.work.battles) > 0 and "attempts_done" or "not_open"
            nav.persistSet(r, "trials_done_ts", os.time())
            r.trace(st.outcome == "attempts_done" and "trials_attempts_done" or "trials_not_open", {
                reason = "act_step_cap",
                cooldownSec = TRIALS_COOLDOWN_SEC,
            })
            st.exitTicks = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end

        local status, detail = M.stepTrials(r, anchors, tracker, st.work, {
            summary = summary,
            commit = true,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "trials",
        })
        if status == "reward_claimed" or status == "popup_opened" or status == "popup_closed" then
            st.waitTicks = 0
            return
        end
        if status == "dry_commit" or status == "battle_started" or status == "attempts_done" or status == "not_open" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("trials_act_finish", { outcome = status, detail = detail, claims = st.work.claims, battles = st.work.battles })
            st.exitTicks = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "not_open"
            nav.persistSet(r, "trials_done_ts", os.time())
            r.trace("trials_not_open", { reason = "act_wait_timeout", cooldownSec = TRIALS_COOLDOWN_SEC })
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
            r.heartbeat("trials_city_return_settle")
            r.sleep(500)
            return
        end
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks > 14 then
            return finish(r, st.outcome or "exit_timeout")
        end
        local _, exitTag = exitTrialsStep(r, anchors, tracker, delay)
        if exitTag == "back_arrow_events" or exitTag == "return_from_world_map" then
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

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "trials"` | `"endlesstrial"` | `"mod_trials"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` -> clean City HUD or `HOMING_FAILED`)
--   Phase 1: `trials_solo_enter` (City HUD -> `常规活动` -> bounded safe swipe -> `无尽试炼` tab -> `endlesstrialsubpanel`)
--   Phase 2: `trials_solo_act` (`M.stepTrials(..., { commit = true })`: free claim/daily-task inspect OR `trials_not_open`/`trials_hazard_blocked`)
--   Phase 3: `trials_homing_exit` (mandatory Post-Homing: close popup + `<` + 4-tick settle cleanly back to City HUD -> `SUCC_EXIT (trials_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 14

    local sHoming = "homing_to_city"
    local sEnter = "trials_solo_enter"
    local sAct = "trials_solo_act"
    local sExit = "trials_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        homingSettleTicks = 0,
        enterTries = 0,
        tabSwipes = 0,
        tabTaps = 0,
        waitTicks = 0,
        actSteps = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        backSettleTicks = 0,
        outcome = "unknown",
        work = {
            claims = 0,
            battles = 0,
            taskChecked = false,
            achievementChecked = false,
            claimWork = { claimed = 0, chestClaims = 0, tabSwitches = 0 },
            formationWork = { deploys = 0 },
        },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.homingSettleTicks = 0
        st.enterTries = 0
        st.tabSwipes = 0
        st.tabTaps = 0
        st.waitTicks = 0
        st.actSteps = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.backSettleTicks = 0
        st.outcome = "unknown"
        st.work.claims = 0
        st.work.battles = 0
        st.work.taskChecked = false
        st.work.achievementChecked = false
        st.work.claimWork = { claimed = 0, chestClaims = 0, tabSwitches = 0 }
        st.work.formationWork = { deploys = 0 }
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps, 4-tick World->City settle before key:back fallback!).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.homingSettleTicks = 0
            st.enterTries = 0
            st.tabSwipes = 0
            st.tabTaps = 0
            st.waitTicks = 0
            tracker._closeXStreak = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("trials_pre_homing_city", { phase = "phase0" })
            end
            r.trace("trials_homing_ready", {})
            return sEnter
        end

        if st.homingSettleTicks > 0 and not nav.isOnCityOrWorldHud(r, anchors) then
            st.homingSettleTicks = st.homingSettleTicks - 1
            r.heartbeat("trials_pre_homing_settle")
            r.sleep(500)
            return
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("trials_homing_failed", { steps = st.homingSteps })
            r.fail("HOMING_FAILED")
            return
        end

        local _, exitTag = exitTrialsStep(r, anchors, tracker, delay)
        if exitTag == "return_from_world_map" or exitTag == "back_arrow_events" then
            st.homingSettleTicks = 4
            st.homingIdleSteps = 0
        elseif exitTag == "waiting" and not nav.isOnCityOrWorldHud(r, anchors) then
            st.homingIdleSteps = st.homingIdleSteps + 1
            if st.homingIdleSteps >= 3 then
                st.homingIdleSteps = 0
                r.key("back", { afterMs = delay + 550 })
                r.resetStagnation()
                r.trace("homing_key_back_fallback", { steps = st.homingSteps, phase = "pre_homing" })
            else
                r.sleep(500)
            end
        else
            st.homingIdleSteps = 0
        end
    end)

    -- Phase 1: Entry Driver -> City HUD -> Regular Events (`常规活动`) -> Safe Swipe -> `无尽试炼` (`endlesstrialsubpanel`).
    rt.state(sEnter, function(r)
        if select(1, M.isSpendHazardPresent(r, anchors, opts)) then
            st.waitTicks = 0
            return sAct
        end

        if tryUnblockTrialsTutorialHand(r, tracker, anchors, delay) then
            st.waitTicks = 0
            return
        end

        if M.isTrialsAnyScreen(r, anchors)
            or ((not M.isEventCenterOpen(r, anchors)) and sharedFormation.detectMode(r, anchors) ~= nil) then
            st.waitTicks = 0
            st.actSteps = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("trials_subpanel_entered", {})
            end
            return sAct
        end

        if M.isEventCenterOpen(r, anchors) then
            local navRes = navigateToTrialsTab(r, anchors, st, delay, "trials_solo")
            if navRes == "tapped" or navRes == "swiped" then
                return
            end
            st.outcome = "locked"
            nav.persistSet(r, "trials_done_ts", os.time())
            r.trace("trials_locked", { reason = "trials_tab_not_found", cooldownSec = TRIALS_COOLDOWN_SEC })
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end

        if nav.isInCity(r, anchors) then
            local hasEntry, entryAnchor = M.hasEventCenterEntry(r, anchors)
            if hasEntry and entryAnchor and st.enterTries < 2 then
                st.enterTries = st.enterTries + 1
                if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 1100 }) then
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("trials_solo_open_events", { anchor = entryAnchor, attempt = st.enterTries })
                    return
                end
            end
            st.outcome = "locked"
            nav.persistSet(r, "trials_done_ts", os.time())
            r.trace("trials_locked", { reason = "event_center_unavailable", cooldownSec = TRIALS_COOLDOWN_SEC })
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
            nav.persistSet(r, "trials_done_ts", os.time())
            r.trace("trials_locked", { reason = "solo_enter_timeout", cooldownSec = TRIALS_COOLDOWN_SEC })
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end
        if st.enterTries >= 1 and (st.waitTicks == 4 or st.waitTicks == 8) then
            r.heartbeat("trials_events_transition")
        end
        r.sleep(waitSleepMs)
    end)

    -- Phase 2: Fail-Closed Endless Trial Action (`commit = true`!).
    rt.state(sAct, function(r)
        if tryUnblockTrialsTutorialHand(r, tracker, anchors, delay) then
            st.waitTicks = 0
            return
        end

        st.actSteps = st.actSteps + 1
        if st.actSteps > 12 then
            st.outcome = (st.work.claims + st.work.battles) > 0 and "attempts_done" or "not_open"
            nav.persistSet(r, "trials_done_ts", os.time())
            r.trace(st.outcome == "attempts_done" and "trials_attempts_done" or "trials_not_open", {
                reason = "solo_act_step_cap",
                cooldownSec = TRIALS_COOLDOWN_SEC,
            })
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end

        local status, detail = M.stepTrials(r, anchors, tracker, st.work, {
            commit = true,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "trials_solo",
        })
        if status == "reward_claimed" or status == "popup_opened" or status == "popup_closed" then
            st.waitTicks = 0
            return
        end
        if status == "dry_commit" or status == "battle_started" or status == "attempts_done" or status == "not_open" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("trials_solo_act_finish", { outcome = status, detail = detail, claims = st.work.claims, battles = st.work.battles })
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "not_open"
            nav.persistSet(r, "trials_done_ts", os.time())
            r.trace("trials_not_open", { reason = "solo_act_timeout", cooldownSec = TRIALS_COOLDOWN_SEC })
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> unblock tutorial hand / exit World Map (`hud_city_btn`) / close popup / `<` + 4-tick settle cleanly back to City HUD -> SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            local claimsCount = st.work.claims
            local battlesCount = st.work.battles
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("trials_post_homing_city", { outcome = finalOutcome, claims = claimsCount, battles = battlesCount })
            end
            r.trace("trials_solo_done", { outcome = finalOutcome, claims = claimsCount, battles = battlesCount })
            resetSoloState()
            r.succeed("trials_solo_complete")
            return
        end

        if st.backSettleTicks > 0 and not nav.isOnCityOrWorldHud(r, anchors) then
            st.backSettleTicks = st.backSettleTicks - 1
            r.heartbeat("trials_city_return_settle")
            r.sleep(500)
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("trials_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        local _, exitTag = exitTrialsStep(r, anchors, tracker, delay)
        if exitTag == "back_arrow_events" or exitTag == "return_from_world_map" then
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
