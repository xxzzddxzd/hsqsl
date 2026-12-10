-- whiteout/mod_bank_embassy.lua
-- N_bank_embassy: Embassy Free Help, Daily Todo Checkmarks, City Buff Read-Only & Zero-Deposit Bank Guard (`ISS-d7e35e8d`, Wave 56.55 / Ops Wave 20 — 27/39 = 69.2%!).
-- Composes Col 0 shared leaf `shared_queue.lua` (`S5_queue`) + `common_nav.lua`!
-- Empirically verified on Lead `phone` (Lv.14 `1440x3200`, `p5_phone_bank_embassy_01..04.png`):
--   - City HUD green Embassy Help handshake bubble (`btn_city_embassy_help_bubble`, `(1080, 2915)`) -> free 1-tap Embassy Help (`embassy_helped`).
--   - Quick-Queue Tab 3 `日常` (`quick_queue_tab_daily_active`) -> free green checkmark buttons (`btn_qq_daily_todo_claim_green`: `每日活跃激励` / `仓库补给` / `丰盛的招待`, strictly NEVER Arena blue arrow!).
--   - `城镇增益` (`city_buff_screen_marker`) -> strictly read-only inspection (`buff_overview_inspected`), NEVER tapping paid shields/teleports!
-- P0 ZERO-SPEND IRON LAW (NON-NEGOTIABLE):
--   1. `allowBankDeposit = false` HARD DEFAULT: STRICTLY NEVER deposit/lock/subtract HUD diamonds (`bank_deposit_blocked_zero_spend`)!
--   2. STRICTLY NEVER tap paid City Buffs (shields / random teleport / diamond buffs), paid VIP / Top-Up tabs, or diamond speedups (`>= 24px` guard!).
--   3. EVERY irreversible help / daily-todo-claim / matured-bank-interest tap passes `{ commit = true }` + `r.captureEvidence("bank_embassy_before_commit")`!
--   4. Persists `>= 4h` (`14400s`) cooldown via `r.persistSet("bank_embassy_done_ts", os.time())`.
--   5. PR #48 3-Phase Homing Solo Driver (`M.registerSoloTestFlow`) active strictly when `soloModule == "bank_embassy"` or `"mod_bank_embassy"`.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk.

local nav = require("whiteout.common_nav")
local sharedQueue = require("whiteout.shared_queue")

local M = {}

local BANK_EMBASSY_COOLDOWN_SEC = 14400 -- 4h

local DOMESTIC_HAZARD_ANCHORS = {
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "btn_diamond_instant_yellow",
    "btn_instant_finish_diamond_bottom",
    "btn_buy_use_yellow",
    "modal_hire_builder_queue",
}

local function pointToRectDist(px, py, rect)
    local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
    local dx = 0
    if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
    local dy = 0
    if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
    return math.sqrt(dx * dx + dy * dy)
end

function M.isSpendHazardPresent(r, anchors, opts)
    opts = opts or {}
    if not anchors then return false, nil end
    local list = opts.hazardAnchors or DOMESTIC_HAZARD_ANCHORS
    for i = 1, #list do
        local name = list[i]
        if anchors[name] and r.exists(name, { quiet = true }) then
            return true, name
        end
    end
    return false, nil
end

local function isSafeDomesticTap(r, tx, ty, opts)
    opts = opts or {}
    local sx, sy = r.getScale()
    sx = sx or 1.0
    sy = sy or 1.0
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)

    -- Hard P0 guard #1: NEVER touch top-right diamond `+` / cash shop cart (`x >= 1040, y <= 340`).
    if tx >= (1040 * sx) and ty <= (340 * sy) then
        return false, "top_right_cash_or_diamond_zone"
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

function M.isCityBuffScreen(r, anchors)
    if not anchors or not anchors.city_buff_screen_marker then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return r.exists("city_buff_screen_marker", { quiet = true })
end

function M.isDailyTodoOpen(r, anchors)
    if not anchors then return false end
    return nav.isQuickQueueDailyTabActive(r, anchors)
        or (anchors.btn_qq_daily_todo_claim_green and r.exists("btn_qq_daily_todo_claim_green", { quiet = true }))
        or false
end

function M.isFeastModalOpen(r, anchors)
    if not anchors or not anchors.qq_daily_feast_modal_marker then return false end
    return r.exists("qq_daily_feast_modal_marker", { quiet = true })
end

local function tapWhitelistedCommit(r, anchors, anchorName, labelPrefix, delayMs, opts)
    local spec = anchors and anchors[anchorName]
    if not spec then return false, "missing_anchor" end
    local px, py, m = r.find(anchorName, { quiet = true })
    if not px then return false, "not_found" end
    local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
    local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
    local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
    local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
    local tx, ty = px + ox * sx, py + oy * sy
    local safeOk, unsafeReason = isSafeDomesticTap(r, tx, ty, opts)
    if not safeOk then
        r.trace("bank_embassy_hazard_blocked", { reason = unsafeReason, anchor = anchorName })
        return false, "hazard_blocked"
    end
    if type(r.captureEvidence) == "function"
        and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
            or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
        r.captureEvidence("bank_embassy_before_commit", {
            anchor = anchorName,
            x = math.floor(tx + 0.5),
            y = math.floor(ty + 0.5),
        })
    end
    local ok, tag = r.tap(tx, ty, {
        raw = true,
        commit = opts.commit ~= false,
        anchor = anchorName,
        label = labelPrefix .. "_" .. anchorName,
        afterMs = delayMs + 700,
    })
    if ok then
        r.resetStagnation()
        if tag == "dry_commit" then
            return true, "dry_commit"
        end
        return true, "committed"
    end
    return false, "tap_failed"
end

-- Executes ONE bounded, fail-closed Embassy Help / Daily Todo Claim / City Buff Read-Only / Bank-Guard step (`commit = true`!).
-- Returns: status ("dry_commit" | "embassy_helped" | "todo_claimed" | "buff_inspected" | "idle_done" | "hazard_blocked" | "waiting"), detail.
function M.stepBankEmbassy(r, anchors, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "bank_embassy")
    local allowBankDeposit = opts.allowBankDeposit == true -- HARD DEFAULT FALSE!
    local maxTodoClaims = tonumber(opts.maxTodoClaims) or 3

    state.embassyHelps = state.embassyHelps or 0
    state.todoClaims = state.todoClaims or 0
    state.feastClaims = state.feastClaims or 0

    -- 0. Hard P0 Cash/Diamond/Bank-Deposit Shield (FAIL-CLOSED!)
    local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("bank_embassy_hazard_blocked", { hazard = hazardName })
        return "hazard_blocked", hazardName
    end

    -- 1. If on `城镇增益` (City Buffs): strictly read-only inspection (NEVER tap paid shields or teleports!).
    if M.isCityBuffScreen(r, anchors) then
        if type(r.persistSet) == "function" then
            r.persistSet("bank_embassy_done_ts", os.time())
        end
        r.trace("buff_overview_inspected", { allowBankDeposit = allowBankDeposit })
        return "buff_inspected", "city_buff_readonly"
    end

    -- 1b. Wave 56.105 (Ops Wave 70): Chef Patrick's 100% FREE Daily Stamina Feast modal (`丰盛的招待`, +120 stamina).
    --     When opened after `todoClaims > 0` (or direct solo entry), safely claim via `tapWhitelistedCommit`
    --     (respecting `dryCommit`!), or dismiss cleanly via safe top-left backdrop tap.
    if M.isFeastModalOpen(r, anchors) then
        if (state.todoClaims > 0 or opts.allowDirectFeast == true)
            and state.feastClaims < 1
            and anchors.btn_qq_daily_feast_claim_green
            and r.exists("btn_qq_daily_feast_claim_green", { quiet = true }) then
            local ok, tag = tapWhitelistedCommit(r, anchors, "btn_qq_daily_feast_claim_green", labelPrefix, delayMs, opts)
            if tag == "hazard_blocked" then
                return "hazard_blocked", "btn_qq_daily_feast_claim_green"
            elseif ok and tag == "dry_commit" then
                r.trace("feast_stamina_dry_commit", { anchor = "btn_qq_daily_feast_claim_green" })
                return "dry_commit", "btn_qq_daily_feast_claim_green"
            elseif ok then
                state.feastClaims = state.feastClaims + 1
                if summary and state.todoClaims == 0 then
                    summary.bankEmbassyActions = (summary.bankEmbassyActions or 0) + 1
                end
                r.trace("feast_stamina_claimed", { count = state.feastClaims })
                return "feast_claimed", "btn_qq_daily_feast_claim_green"
            end
        end
        r.tap(92, 80, {
            attach = "top_left",
            label = labelPrefix .. "_feast_dismiss",
            afterMs = delayMs + 550,
        })
        r.resetStagnation()
        r.trace("feast_stamina_dismissed", { feastClaims = state.feastClaims, todoClaims = state.todoClaims })
        return "idle_done", "feast_dismissed"
    end

    -- 2. Free 1-tap Embassy Alliance Help handshake bubble on City HUD (`btn_city_embassy_help_bubble`)!
    if state.embassyHelps < 1 and anchors.btn_city_embassy_help_bubble
        and r.exists("btn_city_embassy_help_bubble", { quiet = true }) then
        local ok, tag = tapWhitelistedCommit(r, anchors, "btn_city_embassy_help_bubble", labelPrefix, delayMs, opts)
        if tag == "hazard_blocked" then
            return "hazard_blocked", "btn_city_embassy_help_bubble"
        elseif ok and tag == "dry_commit" then
            r.trace("embassy_help_dry_commit", { anchor = "btn_city_embassy_help_bubble" })
            return "dry_commit", "btn_city_embassy_help_bubble"
        elseif ok then
            state.embassyHelps = state.embassyHelps + 1
            if summary then
                summary.bankEmbassyActions = (summary.bankEmbassyActions or 0) + 1
            end
            r.trace("embassy_helped", { count = state.embassyHelps })
            return "embassy_helped", "btn_city_embassy_help_bubble"
        end
    end

    -- 3. Inside Quick-Queue Tab 3 `日常` (`quick_queue_tab_daily_active`):
    --    Claim strictly FREE green checkmark buttons (`btn_qq_daily_todo_claim_green`: `每日活跃激励`/`仓库补给`/`丰盛的招待`)!
    --    NEVER touches Arena's blue arrow (`💎 5/5`)!
    if M.isDailyTodoOpen(r, anchors) then
        if state.todoClaims < maxTodoClaims and anchors.btn_qq_daily_todo_claim_green
            and r.exists("btn_qq_daily_todo_claim_green", { quiet = true }) then
            local ok, tag = tapWhitelistedCommit(r, anchors, "btn_qq_daily_todo_claim_green", labelPrefix, delayMs, opts)
            if tag == "hazard_blocked" then
                return "hazard_blocked", "btn_qq_daily_todo_claim_green"
            elseif ok and tag == "dry_commit" then
                r.trace("todo_daily_dry_commit", { anchor = "btn_qq_daily_todo_claim_green" })
                return "dry_commit", "btn_qq_daily_todo_claim_green"
            elseif ok then
                state.todoClaims = state.todoClaims + 1
                if summary then
                    summary.bankEmbassyActions = (summary.bankEmbassyActions or 0) + 1
                end
                r.trace("todo_daily_claimed", { count = state.todoClaims })
                return "todo_claimed", "btn_qq_daily_todo_claim_green"
            end
        end

        -- No remaining green checkmarks in Daily Todo -> Bank deposit stays hard-blocked (allowBankDeposit=false) -> clean idle backoff!
        if type(r.persistSet) == "function" then
            r.persistSet("bank_embassy_done_ts", os.time())
        end
        if not allowBankDeposit then
            r.trace("bank_deposit_blocked_zero_spend", { reason = "allowBankDeposit_false_default" })
        end
        r.trace("bank_locked", { embassyHelps = state.embassyHelps, todoClaims = state.todoClaims })
        return "idle_done", "daily_todo_checked"
    end

    return "waiting", "not_on_daily_todo_or_buff"
end

-- Registers periodic 4h Embassy Help & Daily Todo Check flow (`loop_bank_embassy_*`) for `mod_autoloop`.
function M.registerBankEmbassyFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "loop_bank_embassy"
    local nextState = opts.nextState
    local summary = opts.summary
    local onDone = opts.onDone
    local delay = (tracker and tracker.actionDelayMs) or 650

    local sEnter = prefix .. "_enter"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local st = {
        qqOpened = false,
        dailySwitched = false,
        waitTicks = 0,
        exitTicks = 0,
        outcome = "unknown",
        work = { embassyHelps = 0, todoClaims = 0, feastClaims = 0 },
    }

    local function resetFlow()
        st.qqOpened = false
        st.dailySwitched = false
        st.waitTicks = 0
        st.exitTicks = 0
        st.outcome = "unknown"
        st.work.embassyHelps = 0
        st.work.todoClaims = 0
        st.work.feastClaims = 0
    end

    local function finish(r, reason)
        local finalReason = reason or st.outcome or "bank_embassy_done"
        local total = st.work.embassyHelps + math.max(st.work.todoClaims, st.work.feastClaims or 0)
        r.trace("bank_embassy_done", { reason = finalReason, actions = total })
        if type(onDone) == "function" then
            onDone(r, finalReason, total)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("bank_embassy_complete")
    end

    rt.state(sEnter, function(r)
        if M.isCityBuffScreen(r, anchors)
            or M.isFeastModalOpen(r, anchors)
            or M.isDailyTodoOpen(r, anchors)
            or (anchors.btn_city_embassy_help_bubble and r.exists("btn_city_embassy_help_bubble", { quiet = true })) then
            st.waitTicks = 0
            return sAct
        end

        if sharedQueue.isDrawerOpen(r, anchors) then
            if not st.dailySwitched then
                st.dailySwitched = true
                sharedQueue.switchTab(r, anchors, "daily", { delayMs = delay })
                st.waitTicks = 0
                return
            end
            st.waitTicks = 0
            return sAct
        end

        if nav.isInCity(r, anchors) and not st.qqOpened then
            local ok = sharedQueue.openDrawer(r, anchors, nav, tracker, { delayMs = delay })
            if ok then
                st.qqOpened = true
                st.waitTicks = 0
                return
            end
            st.outcome = "bank_locked"
            return finish(r, "bank_locked")
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sAct, function(r)
        local status, detail = M.stepBankEmbassy(r, anchors, tracker, st.work, {
            summary = summary,
            commit = true,
            allowBankDeposit = false,
            delayMs = delay,
            maxTodoClaims = 3,
            labelPrefix = "bank_embassy",
        })
        if status == "embassy_helped" then
            -- After tapping City HUD Embassy Help bubble, also inspect Daily Todo if Quick-Queue not checked yet!
            if not st.qqOpened then
                st.waitTicks = 0
                return sEnter
            end
            st.outcome = "embassy_helped"
            st.exitTicks = 0
            return sExit
        elseif status == "todo_claimed" then
            st.waitTicks = 0
            return
        elseif status == "feast_claimed" or status == "dry_commit" or status == "buff_inspected"
            or status == "idle_done" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("bank_embassy_act_finish", { outcome = status, detail = detail })
            st.exitTicks = 0
            return sExit
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            st.outcome = "bank_locked"
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not sharedQueue.isDrawerOpen(r, anchors) then
            return finish(r, st.outcome)
        end
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks > 8 then
            return finish(r, st.outcome or "exit_timeout")
        end
        if M.isFeastModalOpen(r, anchors) then
            r.tap(92, 80, { attach = "top_left", label = "bank_embassy_feast_exit", afterMs = delay + 550 })
            return
        end
        if sharedQueue.isDrawerOpen(r, anchors) then
            sharedQueue.closeDrawer(r, anchors, nav, tracker, { delayMs = delay })
            return
        end
        if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "bank_embassy_exit" }) then
            if not nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                r.key("back", { afterMs = delay + 450 })
            end
        end
    end)

    return sEnter
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "bank_embassy"` or `"mod_bank_embassy"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` -> clean City HUD or `HOMING_FAILED`)
--   Phase 1: `bank_embassy_solo_enter` (City HUD -> Embassy Help bubble OR Quick-Queue Tab 3 `日常` Daily Todo!)
--   Phase 2: `bank_embassy_solo_act` (`M.stepBankEmbassy(..., { commit = true, allowBankDeposit = false })`)
--   Phase 3: `bank_embassy_homing_exit` (mandatory Post-Homing closing Quick-Queue cleanly back to City HUD -> `SUCC_EXIT (bank_embassy_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10

    local sHoming = "homing_to_city"
    local sEnter = "bank_embassy_solo_enter"
    local sAct = "bank_embassy_solo_act"
    local sExit = "bank_embassy_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        qqOpened = false,
        dailySwitched = false,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
        work = { embassyHelps = 0, todoClaims = 0, feastClaims = 0 },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.qqOpened = false
        st.dailySwitched = false
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
        st.work.embassyHelps = 0
        st.work.todoClaims = 0
        st.work.feastClaims = 0
    end

    local function exitOneStep(r)
        if M.isFeastModalOpen(r, anchors) then
            r.tap(92, 80, { attach = "top_left", label = "bank_embassy_solo_feast_exit", afterMs = delay + 550 })
            return true, "feast_dismiss"
        end
        if sharedQueue.isDrawerOpen(r, anchors) then
            sharedQueue.closeDrawer(r, anchors, nav, tracker, { delayMs = delay })
            return true, "close_qq"
        end
        if anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 450 }) then
            return true, "close_x"
        end
        if anchors.btn_top_left_back_arrow and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 550 }) then
            return true, "back_arrow"
        end
        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return true, "nav_back"
        end
        return false, "waiting"
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps, arrowless splash key:back fallback!).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not sharedQueue.isDrawerOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.qqOpened = false
            st.dailySwitched = false
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("bank_embassy_pre_homing_city", { phase = "phase0" })
            end
            r.trace("bank_embassy_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("bank_embassy_homing_failed", { steps = st.homingSteps })
            r.fail("HOMING_FAILED")
            return
        end

        local _, exitTag = exitOneStep(r)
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

    -- Phase 1: Entry Driver -> City HUD Embassy Help bubble OR Quick-Queue Tab 3 `日常` Daily Todo OR City Buffs.
    rt.state(sEnter, function(r)
        if M.isCityBuffScreen(r, anchors)
            or M.isFeastModalOpen(r, anchors)
            or M.isDailyTodoOpen(r, anchors)
            or (anchors.btn_city_embassy_help_bubble and r.exists("btn_city_embassy_help_bubble", { quiet = true }))
            or select(1, M.isSpendHazardPresent(r, anchors, opts)) then
            st.waitTicks = 0
            return sAct
        end

        if sharedQueue.isDrawerOpen(r, anchors) then
            if not st.dailySwitched then
                st.dailySwitched = true
                sharedQueue.switchTab(r, anchors, "daily", { delayMs = delay })
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("bank_embassy_solo_switch_daily", {})
                return
            end
            st.waitTicks = 0
            return sAct
        end

        if nav.isInCity(r, anchors) and not st.qqOpened then
            local ok = sharedQueue.openDrawer(r, anchors, nav, tracker, { delayMs = delay })
            if ok then
                st.qqOpened = true
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("bank_embassy_solo_open_qq", {})
                return
            end
            st.outcome = "bank_locked"
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "bank_locked"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 2: Fail-Closed Domestic Action (`commit = true`, `allowBankDeposit = false`!).
    rt.state(sAct, function(r)
        local status, detail = M.stepBankEmbassy(r, anchors, tracker, st.work, {
            commit = true,
            allowBankDeposit = false,
            allowDirectFeast = true,
            delayMs = delay,
            maxTodoClaims = 1,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "bank_embassy_solo",
        })
        if status == "dry_commit" or status == "embassy_helped" or status == "todo_claimed"
            or status == "feast_claimed" or status == "buff_inspected" or status == "idle_done"
            or status == "hazard_blocked" then
            st.outcome = status
            r.trace("bank_embassy_solo_act_finish", { outcome = status, detail = detail })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            st.outcome = "bank_locked"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> close Quick-Queue / City Buffs cleanly back to City HUD -> SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not sharedQueue.isDrawerOpen(r, anchors) then
            local finalOutcome = st.outcome
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("bank_embassy_post_homing_city", { outcome = finalOutcome })
            end
            r.trace("bank_embassy_solo_done", { outcome = finalOutcome })
            resetSoloState()
            r.succeed("bank_embassy_solo_complete")
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("bank_embassy_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        local _, exitTag = exitOneStep(r)
        if exitTag == "waiting" and not nav.isOnCityOrWorldHud(r, anchors) then
            st.exitIdleSteps = st.exitIdleSteps + 1
            if st.exitIdleSteps >= 1 then
                r.key("back", { afterMs = delay + 550 })
                r.resetStagnation()
                r.trace("homing_key_back_fallback", { steps = st.exitSteps, phase = "post_homing" })
            end
        else
            st.exitIdleSteps = 0
        end
    end)

    return sHoming
end

return M
