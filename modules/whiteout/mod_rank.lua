-- whiteout/mod_rank.lua
-- N_rank: Daily Leaderboard Free Like (`排行榜每日免费点赞`, Wave 56.78 / Ops Wave 43 — 36/39 = 92.3%!).
-- Composes `common_nav` (`S1_hub`/`S2_nav`, `nav.persistGet/Set` — 100% `gmEngine 1.4.0` Clean-VM Ready, ZERO `_G.GM_*` globals!).
-- Empirically verified on Lead `phone` (Lv.15 `1440x3200`, `wave43_01_live_hud.png` & `wave43_rank_01..05.png`):
--   - City HUD top-left Chief Avatar (`rank_hud_chief_avatar_frost` / `hud_chief_avatar_top_left`) -> `领主档案` (`playermainpanel`).
--   - Bottom bar `排行榜` (`player_btn_rank_bottom`, `(900, 3105)`) -> `排行榜` (`rankpanel`, `rank_main_screen_marker`).
--   - Kingdom-independent personal sub-leaderboard card (`rank_card_personal_power` `个人实力` or `rank_card_furnace_level` `大熔炉等级`) -> `ranklstpanel` (`rank_sublist_screen_marker`).
--   - Top-1 podium (`rank_sublist_screen_marker` `tapOffset = { 103, 397 }`) -> `playerotherpanel` (`rank_other_profile_bottom_bar`).
--   - Tap ONLY the red Heart Like button (`rank_other_profile_heart_btn`, `(1330, 1580)`, `{ commit = true }` + `captureEvidence("rank_before_commit")`).
--   - Clean exit: `btn_top_left_back_arrow` (`(86, 212)`) -> `rank_btn_close_x` (`(1365, 220)`, 1-tap straight to City HUD!).
-- P0 ZERO-SPEND IRON LAW (NON-NEGOTIABLE):
--   1. STRICTLY NEVER taps `赠礼` (Gift button `[1105..1235, 1515..1680]`, >=24px exclusion; actual heart tap is >=95px clear!).
--   2. STRICTLY NEVER taps `BtnReName` pencil (`[1180..1340, 1765..1920]`), top-right diamond `+` / cash cart (`x>=1040, y<=340`), or any paid popup.
--   3. Persists `>= 12h` (`43200s`) cooldown via `nav.persistSet(r, "rank_done_ts", os.time())` so patrol NEVER wastes cycles re-entering daily.
--   4. PR #48 3-Phase Homing Solo Driver (`M.registerSoloTestFlow`) active strictly when `soloModule == "rank"` / `"rank_like"` / `"leaderboard"` / `"mod_rank"`.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk, `crossSliceGlobalCount: 0`.

local nav = require("whiteout.common_nav")

local M = {}

local RANK_COOLDOWN_SEC = 43200 -- 12h persisted daily sweep cooldown (`rt.persist`)
local RANK_UNAVAILABLE_COOLDOWN_SEC = 21600 -- 6h backoff if avatar/rank panel temporarily unavailable

local RANK_HAZARD_ANCHORS = {
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "btn_diamond_instant_yellow",
    "btn_instant_finish_diamond_bottom",
    "btn_buy_use_yellow",
    "modal_get_more_header",
    "modal_hire_builder_queue",
    "hazard_turntable_paid_spin_yellow",
}

local function pointToRectDist(px, py, rect)
    local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
    local dx = 0
    if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
    local dy = 0
    if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
    return math.sqrt(dx * dx + dy * dy)
end

local function resolveScreenScale(r)
    local sx, sy = 1.0, 1.0
    if type(r.getScale) == "function" then
        local a, b = r.getScale()
        if type(a) == "number" and a > 0 then sx = a end
        if type(b) == "number" and b > 0 then sy = b end
    end
    local devW, devH = math.floor(1440 * sx + 0.5), math.floor(3200 * sy + 0.5)
    if type(getScreenSize) == "function" then
        local gw, gh = getScreenSize()
        if type(gw) == "number" and type(gh) == "number" and gw > 0 and gh > 0 then
            devW, devH = gw, gh
        end
    end
    local uniS = math.min(devW / 1440, devH / 3200)
    if uniS <= 0 then uniS = sx end
    return sx, sy, uniS, devW, devH
end

-- Projects a 1440x3200 baseline rect with optional `attach = "right"` / `"bottom_right"` vertical shift
-- so hazard exclusion zones remain exact across 1440x3200, 1440x2560 (16:9), and 720x1280 (0.5x).
local function projectRect(rect, sx, sy, uniS, devH, attach)
    if attach == "right" or attach == "center" then
        local s = uniS
        local dy = (devH - 3200 * s) * 0.5
        return {
            rect[1] * s,
            rect[2] * s + dy,
            rect[3] * s,
            rect[4] * s + dy,
        }
    end
    if attach == "bottom_right" or attach == "bottom" then
        local s = uniS
        local dy = devH - 3200 * s
        return {
            rect[1] * s,
            rect[2] * s + dy,
            rect[3] * s,
            rect[4] * s + dy,
        }
    end
    return {
        rect[1] * sx,
        rect[2] * sy,
        rect[3] * sx,
        rect[4] * sy,
    }
end

function M.isSpendHazardPresent(r, anchors, opts)
    opts = opts or {}
    if not anchors then return false, nil end
    local list = opts.hazardAnchors or RANK_HAZARD_ANCHORS
    for i = 1, #list do
        local name = list[i]
        if anchors[name] and r.exists(name, { quiet = true }) then
            return true, name
        end
    end
    return false, nil
end

local function isSafeRankTap(r, tx, ty, opts)
    opts = opts or {}
    local sx, sy, uniS, _, devH = resolveScreenScale(r)
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)

    -- Hard P0 guard #1: NEVER touch top-right diamond `+` / cash shop cart (`x >= 1040, y <= 340`).
    if tx >= (1040 * sx) and ty <= (340 * sy) then
        return false, "top_right_diamond_plus_zone"
    end

    -- Hard P0 guard #2: NEVER touch `赠礼` (Gift) button on `playerotherpanel` (`[1105..1235, 1515..1680]`).
    local giftBase = { 1105, 1515, 1235, 1680 }
    local giftScaled = projectRect(giftBase, sx, sy, uniS, devH, "stretch")
    local giftAttached = projectRect(giftBase, sx, sy, uniS, devH, "right")
    local giftBottom = projectRect(giftBase, sx, sy, uniS, devH, "bottom_right")
    if pointToRectDist(tx, ty, giftScaled) < safeMargin
        or pointToRectDist(tx, ty, giftAttached) < safeMargin
        or pointToRectDist(tx, ty, giftBottom) < safeMargin then
        return false, "rank_gift_button_hazard"
    end

    -- Hard P0 guard #3: NEVER touch `BtnReName` diamond rename pencil (`[1180..1340, 1765..1920]`).
    local renameRect = { 1180 * sx, 1765 * sy, 1340 * sx, 1920 * sy }
    if pointToRectDist(tx, ty, renameRect) < safeMargin then
        return false, "btn_rename_diamond_guard"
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

function M.isChiefProfileScreen(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    if (anchors.rank_other_profile_bottom_bar and r.exists("rank_other_profile_bottom_bar", { quiet = true }))
        or (anchors.rank_other_profile_bottom_bar_720p and r.exists("rank_other_profile_bottom_bar_720p", { quiet = true })) then
        return false
    end
    return (anchors.player_btn_rank_bottom and r.exists("player_btn_rank_bottom", { quiet = true }))
        or (anchors.player_main_screen_marker and r.exists("player_main_screen_marker", { quiet = true }))
        or false
end

function M.isRankMainScreen(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return (anchors.rank_main_screen_marker and r.exists("rank_main_screen_marker", { quiet = true }))
        or (anchors.rank_card_personal_power and r.exists("rank_card_personal_power", { quiet = true }))
        or (anchors.rank_card_furnace_level and r.exists("rank_card_furnace_level", { quiet = true }))
        or false
end

function M.isRankSublistScreen(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return (anchors.rank_sublist_screen_marker and r.exists("rank_sublist_screen_marker", { quiet = true }))
        or false
end

function M.isOtherPlayerProfileScreen(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    if anchors.player_btn_rank_bottom and r.exists("player_btn_rank_bottom", { quiet = true }) then
        return false
    end
    return (anchors.rank_other_profile_bottom_bar and r.exists("rank_other_profile_bottom_bar", { quiet = true }))
        or (anchors.rank_other_profile_bottom_bar_720p and r.exists("rank_other_profile_bottom_bar_720p", { quiet = true }))
        or false
end

function M.isAnyRankScreen(r, anchors)
    return M.isChiefProfileScreen(r, anchors)
        or M.isRankMainScreen(r, anchors)
        or M.isRankSublistScreen(r, anchors)
        or M.isOtherPlayerProfileScreen(r, anchors)
end

function M.getCooldownRemaining(r, opts)
    opts = opts or {}
    local cdSec = tonumber(opts.cooldownSec) or RANK_COOLDOWN_SEC
    local doneTs = tonumber(nav.persistGet(r, "rank_done_ts", 0)) or 0
    if doneTs <= 0 then return 0 end
    local rem = (doneTs + cdSec) - os.time()
    return rem > 0 and rem or 0
end

function M.isOnDailyCooldown(r, opts)
    return M.getCooldownRemaining(r, opts) > 0
end

local function findChiefAvatarAnchor(r, anchors)
    if anchors and anchors.rank_hud_chief_avatar_frost and r.exists("rank_hud_chief_avatar_frost", { quiet = true }) then
        return "rank_hud_chief_avatar_frost"
    end
    if anchors and anchors.hud_chief_avatar_top_left and r.exists("hud_chief_avatar_top_left", { quiet = true }) then
        return "hud_chief_avatar_top_left"
    end
    return nil
end

local function computeAnchorTapPoint(r, anchors, name)
    local spec = anchors and anchors[name]
    if not spec then return nil, nil end
    local px, py, m = r.find(name, { quiet = true })
    if not px then return nil, nil end
    local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
    local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
    local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
    local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
    return px + ox * sx, py + oy * sy
end

-- Executes ONE bounded, fail-closed step across the Leaderboard Free Like chain:
--   `playermainpanel` -> `rankpanel` -> `ranklstpanel` -> `playerotherpanel` -> Heart Like (`commit = true`).
-- Returns: status ("progress" | "liked" | "dry_commit" | "cooldown_active" | "daily_done" | "hazard_blocked" | "waiting"), detail.
function M.stepRankLike(r, anchors, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "rank")

    state.likes = state.likes or 0
    state.navSteps = state.navSteps or 0
    state.maxNavSteps = tonumber(opts.maxNavSteps) or 10

    -- 0. Hard P0 Spend Hazard Shield (FAIL-CLOSED!)
    local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("rank_hazard_blocked", { hazard = hazardName })
        return "hazard_blocked", hazardName
    end

    -- 1. Persisted daily cooldown idempotency guard (`>= 12h` via `rt.persist`)
    if not opts.ignoreCooldown and M.isOnDailyCooldown(r, opts) then
        local rem = M.getCooldownRemaining(r, opts)
        r.trace("rank_cooldown_active", { remainingSec = rem })
        return "cooldown_active", "daily_done"
    end

    -- 2. Other Player Profile (`playerotherpanel`): tap ONLY red Heart Like button (`commit = true`)!
    if M.isOtherPlayerProfileScreen(r, anchors) then
        if anchors and anchors.rank_other_profile_heart_btn then
            local tx, ty = computeAnchorTapPoint(r, anchors, "rank_other_profile_heart_btn")
            if tx then
                local safeOk, unsafeReason = isSafeRankTap(r, tx, ty, opts)
                if not safeOk then
                    r.trace("rank_hazard_blocked", { reason = unsafeReason, anchor = "rank_other_profile_heart_btn" })
                    return "hazard_blocked", unsafeReason
                end
                if type(r.captureEvidence) == "function"
                    and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                        or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                    r.captureEvidence("rank_before_commit", {
                        anchor = "rank_other_profile_heart_btn",
                        x = math.floor(tx + 0.5),
                        y = math.floor(ty + 0.5),
                    })
                end
                local ok, tag = r.tap(tx, ty, {
                    raw = true,
                    commit = commitFlag,
                    anchor = "rank_other_profile_heart_btn",
                    label = labelPrefix .. "_heart_like",
                    afterMs = delayMs + 750,
                })
                if ok then
                    r.resetStagnation()
                    if tag == "dry_commit" then
                        r.trace("rank_dry_commit", {
                            anchor = "rank_other_profile_heart_btn",
                            x = math.floor(tx + 0.5),
                            y = math.floor(ty + 0.5),
                        })
                        return "dry_commit", "rank_other_profile_heart_btn"
                    end
                    state.likes = state.likes + 1
                    nav.persistSet(r, "rank_done_ts", os.time())
                    if summary then
                        summary.rankLikes = (summary.rankLikes or 0) + 1
                    end
                    r.trace("rank_liked", { anchor = "rank_other_profile_heart_btn", count = state.likes })
                    r.trace("player_profile_checked", { source = "rank", likes = state.likes })
                    return "liked", "rank_other_profile_heart_btn"
                end
            end
        end
        -- Other-player profile open but Heart anchor absent (already liked / UI variant) -> daily_done backoff!
        nav.persistSet(r, "rank_done_ts", os.time())
        r.trace("rank_heart_unavailable", { likes = state.likes })
        return "daily_done", "daily_done"
    end

    if state.navSteps >= state.maxNavSteps then
        nav.persistSet(r, "rank_done_ts", os.time())
        return "daily_done", "daily_done"
    end

    -- 3. Sub-Leaderboard (`ranklstpanel`): tap Rank #1 podium via `rank_sublist_screen_marker` relative `tapOffset`.
    if M.isRankSublistScreen(r, anchors) then
        local tx, ty = computeAnchorTapPoint(r, anchors, "rank_sublist_screen_marker")
        if tx then
            local safeOk, unsafeReason = isSafeRankTap(r, tx, ty, opts)
            if not safeOk then
                r.trace("rank_hazard_blocked", { reason = unsafeReason, anchor = "rank_sublist_screen_marker" })
                return "hazard_blocked", unsafeReason
            end
            state.navSteps = state.navSteps + 1
            if r.tap(tx, ty, {
                raw = true,
                anchor = "rank_sublist_screen_marker",
                label = labelPrefix .. "_open_rank1_profile",
                afterMs = delayMs + 850,
            }) then
                r.resetStagnation()
                r.trace("rank_open_player_profile", { rank = 1, step = state.navSteps })
                return "progress", "open_rank1_profile"
            end
        end
        return "waiting", "sublist_podium_waiting"
    end

    -- 4. Leaderboard Main (`rankpanel`): tap personal sub-leaderboard card (`个人实力` -> fallback `大熔炉等级`).
    if M.isRankMainScreen(r, anchors) then
        local cardList = { "rank_card_personal_power", "rank_card_furnace_level" }
        for i = 1, #cardList do
            local cardName = cardList[i]
            local tx, ty = computeAnchorTapPoint(r, anchors, cardName)
            if tx then
                local safeOk, unsafeReason = isSafeRankTap(r, tx, ty, opts)
                if not safeOk then
                    r.trace("rank_hazard_blocked", { reason = unsafeReason, anchor = cardName })
                    return "hazard_blocked", unsafeReason
                end
                state.navSteps = state.navSteps + 1
                if r.tap(tx, ty, {
                    raw = true,
                    anchor = cardName,
                    label = labelPrefix .. "_" .. cardName,
                    afterMs = delayMs + 850,
                }) then
                    r.resetStagnation()
                    r.trace("rank_open_sublist", { card = cardName, step = state.navSteps })
                    return "progress", cardName
                end
            end
        end
        return "waiting", "rank_card_waiting"
    end

    -- 5. Chief Profile (`playermainpanel`): tap bottom bar `排行榜` (`player_btn_rank_bottom`).
    if M.isChiefProfileScreen(r, anchors) then
        local tx, ty = computeAnchorTapPoint(r, anchors, "player_btn_rank_bottom")
        if tx then
            local safeOk, unsafeReason = isSafeRankTap(r, tx, ty, opts)
            if not safeOk then
                r.trace("rank_hazard_blocked", { reason = unsafeReason, anchor = "player_btn_rank_bottom" })
                return "hazard_blocked", unsafeReason
            end
            state.navSteps = state.navSteps + 1
            if r.tap(tx, ty, {
                raw = true,
                anchor = "player_btn_rank_bottom",
                label = labelPrefix .. "_open_rank_main",
                afterMs = delayMs + 850,
            }) then
                r.resetStagnation()
                r.trace("rank_open_main", { step = state.navSteps })
                return "progress", "open_rank_main"
            end
        end
        -- Chief profile open but `排行榜` button not visible -> treat as unavailable & back off cleanly.
        return "waiting", "rank_btn_waiting"
    end

    return "waiting", "not_on_rank_screen"
end

-- Clean single exit step for Leaderboard hierarchy:
--   * `playerotherpanel` -> `btn_top_left_back_arrow` (`ranklstpanel`)
--   * `ranklstpanel` / `rankpanel` -> `rank_btn_close_x` (1-tap straight to City HUD!)
--   * fallback -> `btn_top_left_back_arrow` / `nav.tryBackOrClose` / `r.key("back")`
local function exitRankOneStep(r, tracker, anchors, delay)
    if (M.isRankSublistScreen(r, anchors) or M.isRankMainScreen(r, anchors))
        and anchors.rank_btn_close_x
        and r.tapAnchor("rank_btn_close_x", { quiet = true, afterMs = delay + 550 }) then
        return true, "rank_close_x"
    end
    if anchors.btn_top_left_back_arrow
        and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 550 }) then
        return true, "back_arrow"
    end
    if anchors.rank_btn_close_x
        and r.tapAnchor("rank_btn_close_x", { quiet = true, afterMs = delay + 550 }) then
        return true, "rank_close_x_fallback"
    end
    if anchors.modal_upgrade_close_x
        and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 450 }) then
        return true, "close_x"
    end
    if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
        return true, "nav_back"
    end
    return false, "waiting"
end

-- Registers low-overhead daily Leaderboard Free Like flow (`loop_rank_*`) for `mod_autoloop`.
function M.registerRankFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "loop_rank"
    local nextState = opts.nextState
    local summary = opts.summary
    local onDone = opts.onDone
    local delay = (tracker and tracker.actionDelayMs) or 650

    local sEnter = prefix .. "_enter"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local st = {
        enterTries = 0,
        waitTicks = 0,
        exitTicks = 0,
        outcome = "unknown",
        work = { likes = 0, navSteps = 0 },
    }

    local function resetFlow()
        st.enterTries = 0
        st.waitTicks = 0
        st.exitTicks = 0
        st.outcome = "unknown"
        st.work.likes = 0
        st.work.navSteps = 0
    end

    local function finish(r, reason)
        local finalReason = reason or st.outcome or "daily_done"
        local cdSec = (finalReason == "rank_unavailable") and RANK_UNAVAILABLE_COOLDOWN_SEC or RANK_COOLDOWN_SEC
        r.trace("rank_done", { reason = finalReason, likes = st.work.likes, cooldownSec = cdSec })
        if type(onDone) == "function" then
            onDone(r, finalReason, st.work.likes, cdSec)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("rank_complete")
    end

    rt.state(sEnter, function(r)
        if M.isOnDailyCooldown(r, opts) and nav.isInCity(r, anchors) then
            r.trace("rank_cooldown_active", { remainingSec = M.getCooldownRemaining(r, opts) })
            return finish(r, "daily_done")
        end
        if M.isAnyRankScreen(r, anchors) then
            st.waitTicks = 0
            return sAct
        end
        if nav.isInCity(r, anchors) then
            local avatarAnchor = findChiefAvatarAnchor(r, anchors)
            if not avatarAnchor or st.enterTries >= 2 then
                return finish(r, "rank_unavailable")
            end
            st.enterTries = st.enterTries + 1
            if r.tapAnchor(avatarAnchor, { quiet = true, afterMs = delay + 800 }) then
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("rank_open_profile", { anchor = avatarAnchor, attempt = st.enterTries })
                return
            end
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "rank_unavailable"
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sAct, function(r)
        local status, detail = M.stepRankLike(r, anchors, tracker, st.work, {
            summary = summary,
            commit = true,
            delayMs = delay,
            labelPrefix = "rank",
        })
        if status == "progress" then
            st.waitTicks = 0
            return
        end
        if status == "liked" or status == "dry_commit" then
            st.outcome = status == "liked" and "rank_liked" or "dry_commit"
            r.trace("rank_act_finish", { outcome = st.outcome, detail = detail })
            st.exitTicks = 0
            return sExit
        end
        if status == "cooldown_active" or status == "daily_done" or status == "hazard_blocked" then
            st.outcome = status == "hazard_blocked" and "hazard_blocked" or "daily_done"
            r.trace("rank_act_finish", { outcome = st.outcome, detail = detail })
            st.exitTicks = 0
            return sExit
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 6 then
            st.outcome = "rank_unavailable"
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            return finish(r, st.outcome)
        end
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks > 10 then
            return finish(r, st.outcome or "daily_done")
        end
        local exited = exitRankOneStep(r, tracker, anchors, delay)
        if not exited then
            r.key("back", { afterMs = delay + 450 })
        end
    end)

    return sEnter
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "rank"` / `"rank_like"` / `"leaderboard"` / `"mod_rank"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` -> clean City HUD or `HOMING_FAILED`)
--   Phase 1: `rank_solo_enter` (City HUD -> Chief Avatar -> `playermainpanel` / `rankpanel` / `ranklstpanel` / `playerotherpanel`)
--   Phase 2: `rank_solo_act` (`M.stepRankLike(..., { commit = true })`: navigate to Top-1 & Heart Like OR cooldown/hazard/daily_done)
--   Phase 3: `rank_homing_exit` (mandatory Post-Homing cleanly back to City HUD -> `SUCC_EXIT (rank_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
    local params = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS or {}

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

    local sHoming = "homing_to_city"
    local sEnter = "rank_solo_enter"
    local sAct = "rank_solo_act"
    local sExit = "rank_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        enterTries = 0,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
        work = { likes = 0, navSteps = 0 },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.enterTries = 0
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
        st.work.likes = 0
        st.work.navSteps = 0
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps, arrowless splash key:back fallback!).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.enterTries = 0
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("rank_pre_homing_city", { phase = "phase0" })
            end
            r.trace("rank_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("rank_homing_failed", { steps = st.homingSteps })
            r.fail("HOMING_FAILED")
            return
        end

        local _, exitTag = exitRankOneStep(r, tracker, anchors, delay)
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

    -- Phase 1: Entry Driver -> City HUD -> Chief Avatar -> Chief Profile / Leaderboard.
    rt.state(sEnter, function(r)
        if M.isOnDailyCooldown(r, opts) and nav.isInCity(r, anchors) then
            r.trace("rank_cooldown_active", { remainingSec = M.getCooldownRemaining(r, opts) })
            st.outcome = "daily_done"
            st.exitSteps = 0
            return sExit
        end

        if M.isAnyRankScreen(r, anchors)
            or select(1, M.isSpendHazardPresent(r, anchors, opts)) then
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("rank_profile_entered", {})
            end
            return sAct
        end

        if nav.isInCity(r, anchors) then
            if st.enterTries >= 2 then
                st.outcome = "rank_unavailable"
                st.exitSteps = 0
                return sExit
            end
            st.enterTries = st.enterTries + 1
            local avatarAnchor = findChiefAvatarAnchor(r, anchors)
            if avatarAnchor
                and r.tapAnchor(avatarAnchor, { quiet = true, afterMs = delay + 800 }) then
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("rank_solo_open_profile", { anchor = avatarAnchor, attempt = st.enterTries })
                return
            end
            st.outcome = "rank_unavailable"
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "rank_unavailable"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 2: Fail-Closed Leaderboard Free Like Chain (`commit = true` on Heart Like!).
    rt.state(sAct, function(r)
        local status, detail = M.stepRankLike(r, anchors, tracker, st.work, {
            commit = true,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "rank_solo",
        })
        if status == "progress" then
            st.waitTicks = 0
            return
        end
        if status == "dry_commit" or status == "liked" or status == "cooldown_active"
            or status == "daily_done" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("rank_solo_act_finish", { outcome = status, detail = detail })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "daily_done"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> exit Leaderboard cleanly back to City HUD -> SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("rank_post_homing_city", { outcome = finalOutcome })
            end
            r.trace("rank_solo_done", { outcome = finalOutcome, likes = st.work.likes })
            resetSoloState()
            r.succeed("rank_solo_complete")
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("rank_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        local _, exitTag = exitRankOneStep(r, tracker, anchors, delay)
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
