-- whiteout/mod_favorites.lua
-- N_favorites: Wilderness Bookmarks / Favorites (`收藏夹` / `ui_panel_favorites_favoritebookmarkpanel`) Safe Sync & Jump Module (`ISS-d710ef55`, Wave 56.61 / Ops Wave 26 — 80%+ MILESTONE 32/39 = 82.1%!).
-- Composes `common_nav` (`S1_hub` / `S2_nav`, `nav.persistGet/Set` — 100% `gmEngine 1.4.0` Clean-VM Ready, ZERO `_G.GM_*` globals!) and `shared_march` (`S7_march` World Map homing & exit).
-- Empirically verified on Lead `phone` (Lv.14 `1440x3200`, `wave26_phone_01..07.png`, `verifiedRuntimeEdges: 118`):
--   - City HUD -> `hud_world_btn` -> World Map HUD gold rounded-square star button (`world_btn_favorites_star`, `(995, 2770)` bottom-anchored beside `#1531 X:... Y:...`).
--   - Opens `收藏夹` (`favorites_panel_screen_marker`, 5 tabs: `全部`/`中立`/`友好`/`敌对`/`联盟`):
--     * Populated tab (`全部`/`联盟`): `favorites_bookmark_row_jump` detects blue `mail_icon_003` + light-ice card interior; `tapOffset = { -768, 15 }` lands strictly on left-center underlined `X:... Y:...` coordinate link (`x~478`), jumping World Map camera safely with ZERO spend / ZERO teleport / ZERO mutation!
--     * Empty tab (`中立` / no bookmarks): `favorites_empty_marker` (`暂无标签` snowflake watermark) -> emits `favorites_empty` + persists 4h (`14400s`) cooldown via `rt.persist` (NEVER fakes `favorites_synced` on empty list!).
-- P0 ZERO-SPEND & ANTI-DESTRUCTIVE IRON LAW (NON-NEGOTIABLE):
--   1. STRICTLY NEVER taps `BtnDel` (row trash `[875..975]`), `BtnDelete` (bottom batch delete `[428..1013, 2957..3146]`), `BtnEdit` (`[1020..1125]`), `BtnShare` (`[1175..1275]`), `BtnTick` (`[1280..1360]` / `[1314..1404, 3000..3090]`), `BtnTran` / Teleport / Advanced Teleport (`[1160..1340, 1700..1860]`), or any cash/diamond modal (`>= 24px` exclusion!).
--   2. EVERY bookmark jump tap passes `{ commit = true }` + `r.captureEvidence("favorites_before_commit")` so L3 `GM_DRY_COMMIT=true` intercepts cleanly (`dry_commit_target`)!
--   3. Persists `4h` (`14400s`) cooldown via `nav.persistSet(r, "favorites_done_ts", os.time())` on jump, empty list, or locked Wilderness/HUD.
--   4. PR #48 3-Phase Homing Solo Driver (`M.registerSoloTestFlow`) active strictly when `soloModule == "favorites"` | `"world_favorites"` | `"mod_favorites"`.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash / destructive spend risk, `crossSliceGlobalCount: 0`.

local nav = require("whiteout.common_nav")
local sharedMarch = require("whiteout.shared_march")

local M = {}

local FAVORITES_COOLDOWN_SEC = 14400 -- 4h

local FAVORITES_HAZARD_ANCHORS = {
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "btn_diamond_instant_yellow",
    "btn_instant_finish_diamond_bottom",
    "btn_buy_use_yellow",
    "modal_get_more_header",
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

-- P0 Fail-Closed Spend & Destructive Hazard Detector for Favorites / Wilderness Bookmarks.
function M.isSpendHazardPresent(r, anchors, opts)
    opts = opts or {}
    if not anchors then return false, nil end
    local list = opts.hazardAnchors or FAVORITES_HAZARD_ANCHORS
    for i = 1, #list do
        local name = list[i]
        if anchors[name] and r.exists(name, { quiet = true }) then
            return true, name
        end
    end
    return false, nil
end

-- Enforces `>= 24px` geometric clearance from ALL P0 destructive (`BtnDel`/`BtnDelete`), mutation (`BtnEdit`/`BtnShare`/`BtnTick`),
-- Teleport (`BtnTran`), and cash/diamond zones on `收藏夹` and `favoritemarkdetailpanel`.
local function isSafeFavoritesTap(r, tx, ty, opts)
    opts = opts or {}
    local sx, sy = r.getScale()
    sx = sx or 1.0
    sy = sy or 1.0
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)

    -- Guard 1: Top-right diamond `+` / Cash Shop cart (`x >= 1040, y <= 340`).
    if tx >= (1040 * sx) and ty <= (340 * sy) then
        return false, "top_right_diamond_shop_zone"
    end

    -- Guard 2: Right-side per-row action rail on `收藏夹` (`BtnDel` [875..975], `BtnEdit` [1020..1125],
    -- `BtnShare` [1175..1275], `BtnTick` [1280..1360]) — ALL safe coordinate jump taps MUST stay `x <= 780`!
    local rightActionRail = { 850 * sx, 460 * sy, 1440 * sx, 2900 * sy }
    if pointToRectDist(tx, ty, rightActionRail) < safeMargin then
        return false, "favorites_row_destructive_or_action_rail"
    end

    -- Guard 3: Bottom batch `BtnDelete` (`[428..1013, 2957..3146]` bottom-anchored) & bottom-right `BtnTick` (`[1314..1404, 3000..3090]`).
    local dx1, dy1 = r.mapPoint(428, 2957, "bottom")
    local dx2, dy2 = r.mapPoint(1013, 3146, "bottom")
    if pointToRectDist(tx, ty, { dx1, dy1, dx2, dy2 }) < safeMargin then
        return false, "favorites_btn_delete_bottom_guard"
    end
    local tx1, ty1 = r.mapPoint(1314, 3000, "bottom_right")
    local tx2, ty2 = r.mapPoint(1404, 3090, "bottom_right")
    if pointToRectDist(tx, ty, { tx1, ty1, tx2, ty2 }) < safeMargin then
        return false, "favorites_btn_tick_bottom_guard"
    end

    -- Guard 4: Detail popup `BtnTran` (Teleport / Transfer `[1160..1340, 1700..1860]`) is ALWAYS armed;
    -- Detail popup `BtnDel` (`[280..540, 1900..2080]` left-anchored) applies ONLY when `opts.onDetailPopup == true`
    -- (NEVER blocking valid lower-row `X:... Y:...` bookmark jumps on `favoritebookmarkpanel`, where destructive controls
    -- exist strictly on the right action rail `x >= 850` [Guard 2] and bottom delete bar `y >= 2957` [Guard 3]!).
    local trx1, try1 = r.mapPoint(1160, 1700, "right")
    local trx2, try2 = r.mapPoint(1340, 1860, "right")
    if pointToRectDist(tx, ty, { trx1, try1, trx2, try2 }) < safeMargin then
        return false, "favorites_btn_tran_teleport_guard"
    end
    if opts.onDetailPopup == true then
        local dlx1, dly1 = r.mapPoint(280, 1900, "left")
        local dlx2, dly2 = r.mapPoint(540, 2080, "left")
        if pointToRectDist(tx, ty, { dlx1, dly1, dlx2, dly2 }) < safeMargin then
            return false, "favorites_detail_btn_del_guard"
        end
    end

    -- Guard 5: Scenario / caller-supplied hazard rects (`>= 24px` clearance).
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

-- Detects whether `收藏夹` (`ui_panel_favorites_favoritebookmarkpanel`) is currently open.
function M.isFavoritesPanel(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return (anchors.favorites_panel_screen_marker and r.exists("favorites_panel_screen_marker", { quiet = true }))
        or (anchors.favorites_bookmark_row_jump and r.exists("favorites_bookmark_row_jump", { quiet = true }))
        or (anchors.favorites_empty_marker and r.exists("favorites_empty_marker", { quiet = true }))
        or false
end

-- Detects whether the currently visible `收藏夹` tab is empty (`暂无标签`).
function M.isFavoritesEmpty(r, anchors)
    if not anchors then return false end
    if anchors.favorites_bookmark_row_jump and r.exists("favorites_bookmark_row_jump", { quiet = true }) then
        return false
    end
    return (anchors.favorites_empty_marker and r.exists("favorites_empty_marker", { quiet = true })) or false
end

-- Detects whether the World Map HUD gold star Bookmarks button is visible.
function M.hasWorldFavoritesButton(r, anchors)
    if not anchors then return false end
    return (anchors.world_btn_favorites_star and r.exists("world_btn_favorites_star", { quiet = true })) == true
end

-- Executes ONE bounded, fail-closed Wilderness Bookmark inspection / safe coordinate jump (`commit = true`!).
-- Returns: status ("dry_commit" | "jumped" | "empty" | "hazard_blocked" | "waiting"), detail.
function M.stepFavorites(r, anchors, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "favorites")

    state.jumps = state.jumps or 0

    -- 0. Hard P0 Spend / Teleport / Destructive Shield (FAIL-CLOSED!)
    local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("favorites_hazard_blocked", { hazard = hazardName })
        return "hazard_blocked", hazardName
    end

    if not M.isFavoritesPanel(r, anchors) then
        return "waiting", "not_on_favorites_panel"
    end

    -- 1. Populated bookmark row -> safe left-center underlined `X:... Y:...` coordinate jump (`{ commit = true }`!)
    if anchors.favorites_bookmark_row_jump then
        local spec = anchors.favorites_bookmark_row_jump
        local px, py, m = r.find("favorites_bookmark_row_jump", { quiet = true })
        if px then
            local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
            local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
            local ox = (spec.tapOffset and spec.tapOffset[1]) or -768
            local oy = (spec.tapOffset and spec.tapOffset[2]) or 15
            local tx, ty = px + ox * sx, py + oy * sy
            local safeOk, unsafeReason = isSafeFavoritesTap(r, tx, ty, opts)
            if not safeOk then
                r.trace("favorites_hazard_blocked", {
                    reason = unsafeReason,
                    anchor = "favorites_bookmark_row_jump",
                    x = math.floor(tx + 0.5),
                    y = math.floor(ty + 0.5),
                })
                return "hazard_blocked", unsafeReason
            end
            if type(r.captureEvidence) == "function"
                and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                    or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                r.captureEvidence("favorites_before_commit", {
                    anchor = "favorites_bookmark_row_jump",
                    x = math.floor(tx + 0.5),
                    y = math.floor(ty + 0.5),
                })
            end
            local ok, tag = r.tap(tx, ty, {
                raw = true,
                commit = commitFlag,
                anchor = "favorites_bookmark_row_jump",
                label = labelPrefix .. "_jump_bookmark",
                afterMs = delayMs + 950,
            })
            if ok then
                r.resetStagnation()
                if tag == "dry_commit" then
                    r.trace("favorites_dry_commit", {
                        anchor = "favorites_bookmark_row_jump",
                        x = math.floor(tx + 0.5),
                        y = math.floor(ty + 0.5),
                    })
                    return "dry_commit", "favorites_bookmark_row_jump"
                end
                state.jumps = state.jumps + 1
                if summary then
                    summary.favoritesJumps = (summary.favoritesJumps or 0) + 1
                end
                nav.persistSet(r, "favorites_done_ts", os.time())
                r.trace("favorites_jumped", {
                    anchor = "favorites_bookmark_row_jump",
                    x = math.floor(tx + 0.5),
                    y = math.floor(ty + 0.5),
                    count = state.jumps,
                })
                return "jumped", "favorites_bookmark_row_jump"
            end
        end
    end

    -- 2. Empty bookmark list (`暂无标签` or 0 populated rows) -> NEVER fake `favorites_synced`;
    --    persist 4h (`14400s`) cooldown via `rt.persist` and exit cleanly!
    local emptyReason = M.isFavoritesEmpty(r, anchors) and "empty_marker_visible" or "no_bookmark_rows"
    nav.persistSet(r, "favorites_done_ts", os.time())
    r.trace("favorites_empty", { reason = emptyReason, cooldownSec = FAVORITES_COOLDOWN_SEC })
    return "empty", emptyReason
end

-- Helper: exits `收藏夹` (`<` back arrow) and World Map (`hud_city_btn`) cleanly back to City HUD.
local function exitFavoritesToCityStep(r, anchors, tracker, delay)
    local onIntelMap = anchors.intel_screen_marker and r.exists("intel_screen_marker", { quiet = true })
    if onIntelMap and anchors.btn_top_left_back_arrow
        and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 550 }) then
        tracker._closeXStreak = 0
        return true, "back_arrow_intel"
    end
    if M.isFavoritesPanel(r, anchors) and anchors.btn_top_left_back_arrow
        and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 650 }) then
        tracker._closeXStreak = 0
        return true, "back_arrow_favorites"
    end
    return sharedMarch.exitToCity(r, anchors, nav, tracker, { delayMs = delay })
end

-- Registers low-overhead 4h periodic Wilderness Bookmarks check (`loop_favorites_*`) for `mod_autoloop`.
function M.registerFavoritesFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "loop_favorites"
    local nextState = opts.nextState
    local summary = opts.summary
    local onDone = opts.onDone
    local delay = (tracker and tracker.actionDelayMs) or 650

    local sEnter = prefix .. "_enter"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local st = {
        worldSwitches = 0,
        worldTapWaitTicks = 0,
        starTries = 0,
        waitTicks = 0,
        exitTicks = 0,
        exitIdleSteps = 0,
        citySwitchSettleTicks = 0,
        outcome = "unknown",
        work = { jumps = 0 },
        reachedWorld = false,
    }

    local function resetFlow()
        st.worldSwitches = 0
        st.worldTapWaitTicks = 0
        st.starTries = 0
        st.waitTicks = 0
        st.exitTicks = 0
        st.exitIdleSteps = 0
        st.citySwitchSettleTicks = 0
        st.outcome = "unknown"
        st.work.jumps = 0
        st.reachedWorld = false
        tracker.inWildernessEntry = false
        tracker.wildernessModalJustClosed = false
    end

    local function finish(r, reason)
        local finalReason = reason or st.outcome or "favorites_done"
        local jumpCount = st.work.jumps or 0
        nav.persistSet(r, "favorites_done_ts", os.time())
        r.trace("favorites_done", { reason = finalReason, jumps = jumpCount })
        if type(onDone) == "function" then
            onDone(r, finalReason, jumpCount)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("favorites_complete")
    end

    rt.state(sEnter, function(r)
        local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
        if hazardHit then
            st.outcome = "hazard_blocked"
            r.trace("favorites_hazard_blocked", { phase = "enter", hazard = hazardName })
            st.exitTicks = 0
            return sExit
        end

        if sharedMarch.isWildernessLocked(r, anchors, tracker) then
            st.outcome = "locked"
            nav.persistSet(r, "favorites_done_ts", os.time())
            r.trace("favorites_locked", { reason = "wilderness_locked", cooldownSec = FAVORITES_COOLDOWN_SEC })
            if nav.isInCity(r, anchors) then
                return finish(r, "favorites_locked")
            end
            st.exitTicks = 0
            return sExit
        end

        if M.isFavoritesPanel(r, anchors) then
            nav.confirmWildernessUnlocked(r, tracker)
            st.reachedWorld = true
            tracker.inWildernessEntry = false
            tracker.lastWorldSwitchTs = nil
            st.waitTicks = 0
            return sAct
        end

        -- On World Map HUD -> open `收藏夹` via gold star button (`world_btn_favorites_star`)
        if sharedMarch.isOnWorldMap(r, anchors) then
            nav.confirmWildernessUnlocked(r, tracker)
            st.reachedWorld = true
            tracker.inWildernessEntry = false
            tracker.lastWorldSwitchTs = nil
            if M.hasWorldFavoritesButton(r, anchors) and st.starTries < 2 then
                st.starTries = st.starTries + 1
                if r.tapAnchor("world_btn_favorites_star", { quiet = true, afterMs = delay + 950 }) then
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("favorites_open_panel", { attempt = st.starTries })
                    return
                end
            end
            st.waitTicks = st.waitTicks + 1
            if st.waitTicks >= 3 or st.starTries >= 2 then
                st.outcome = "locked"
                nav.persistSet(r, "favorites_done_ts", os.time())
                r.trace("favorites_locked", { reason = "world_star_unavailable", cooldownSec = FAVORITES_COOLDOWN_SEC })
                st.exitTicks = 0
                return sExit
            end
            r.sleep(350)
            return
        end

        -- On City HUD -> switch to World Map (`hud_world_btn`)
        if nav.isInCity(r, anchors) and anchors.hud_world_btn then
            if st.worldSwitches >= 1 and st.worldTapWaitTicks < 2 then
                st.worldTapWaitTicks = st.worldTapWaitTicks + 1
                r.heartbeat("favorites_world_tap_settle")
                r.sleep(650)
                return
            end
            if st.worldSwitches < 2
                and r.tapAnchor("hud_world_btn", { quiet = true, afterMs = delay + 1450 }) then
                tracker.inWildernessEntry = true
                tracker.lastWorldSwitchTs = os.time()
                st.worldSwitches = st.worldSwitches + 1
                st.worldTapWaitTicks = 0
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("favorites_switch_world", { attempt = st.worldSwitches })
                return
            end
            st.outcome = "locked"
            nav.persistSet(r, "favorites_done_ts", os.time())
            r.trace("favorites_locked", { reason = "world_switch_failed", cooldownSec = FAVORITES_COOLDOWN_SEC })
            return finish(r, "favorites_locked")
        end

        local inWorldEntryNow = (st.worldSwitches >= 1) and (not st.reachedWorld) and (not tracker.wildernessUnlockedConfirmed)
        if nav.tryBackOrClose(r, tracker, { anchors = anchors, inWorldEntry = inWorldEntryNow }) then
            if tracker.wildernessModalJustClosed or tracker.wildernessLocked then
                tracker.wildernessModalJustClosed = false
                tracker.inWildernessEntry = false
                if (not st.reachedWorld) and (not tracker.wildernessUnlockedConfirmed) then
                    st.outcome = "locked"
                    nav.persistSet(r, "favorites_done_ts", os.time())
                    r.trace("favorites_locked", { reason = "wilderness_modal_locked", cooldownSec = FAVORITES_COOLDOWN_SEC })
                    st.exitTicks = 0
                    return sExit
                end
            end
            return
        end

        st.waitTicks = st.waitTicks + 1
        local maxEnterWait = (st.worldSwitches >= 1) and 12 or 5
        local waitSleepMs = (st.worldSwitches >= 1) and 500 or 400
        if st.waitTicks >= maxEnterWait then
            st.outcome = "locked"
            nav.persistSet(r, "favorites_done_ts", os.time())
            r.trace("favorites_locked", { reason = "enter_timeout", cooldownSec = FAVORITES_COOLDOWN_SEC })
            st.exitTicks = 0
            st.exitIdleSteps = 0
            st.citySwitchSettleTicks = 0
            return sExit
        end
        if st.worldSwitches >= 1 and (st.waitTicks == 4 or st.waitTicks == 8) then
            r.heartbeat("favorites_world_transition")
        end
        r.sleep(waitSleepMs)
    end)

    rt.state(sAct, function(r)
        local status, detail = M.stepFavorites(r, anchors, tracker, st.work, {
            summary = summary,
            commit = true,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "favorites",
        })
        if status == "dry_commit" or status == "jumped" or status == "empty" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("favorites_act_finish", { outcome = status, detail = detail, jumps = st.work.jumps })
            st.exitTicks = 0
            st.exitIdleSteps = 0
            st.citySwitchSettleTicks = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            st.outcome = "empty"
            nav.persistSet(r, "favorites_done_ts", os.time())
            r.trace("favorites_empty", { reason = "act_wait_timeout", cooldownSec = FAVORITES_COOLDOWN_SEC })
            st.exitTicks = 0
            st.exitIdleSteps = 0
            st.citySwitchSettleTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            return finish(r, st.outcome)
        end
        if st.citySwitchSettleTicks > 0 and not nav.isOnCityOrWorldHud(r, anchors) then
            st.citySwitchSettleTicks = st.citySwitchSettleTicks - 1
            r.heartbeat("favorites_city_return_settle")
            r.sleep(500)
            return
        end
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks > 14 then
            return finish(r, st.outcome or "exit_timeout")
        end
        local _, exitTag = exitFavoritesToCityStep(r, anchors, tracker, delay)
        if exitTag == "return_to_city" then
            st.citySwitchSettleTicks = 4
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

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "favorites"` | `"world_favorites"` | `"mod_favorites"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` -> clean City HUD or `HOMING_FAILED`)
--   Phase 1: `favorites_solo_enter` (City HUD -> `homing_to_world` via `hud_world_btn` -> gold star `world_btn_favorites_star` -> `收藏夹`)
--   Phase 2: `favorites_solo_act` (`M.stepFavorites(..., { commit = true })`: safe coordinate jump OR `favorites_empty` / `favorites_hazard_blocked`)
--   Phase 3: `favorites_homing_exit` (mandatory Post-Homing: `<` from `收藏夹` + `hud_city_btn` cleanly back to City HUD -> `SUCC_EXIT (favorites_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 14

    local sHoming = "homing_to_city"
    local sEnter = "favorites_solo_enter"
    local sAct = "favorites_solo_act"
    local sExit = "favorites_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        worldSwitches = 0,
        starTries = 0,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        citySwitchSettleTicks = 0,
        outcome = "unknown",
        work = { jumps = 0 },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.worldSwitches = 0
        st.starTries = 0
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.citySwitchSettleTicks = 0
        st.outcome = "unknown"
        st.work.jumps = 0
        tracker.inWildernessEntry = false
        tracker.wildernessModalJustClosed = false
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps, arrowless splash key:back fallback!).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.worldSwitches = 0
            st.starTries = 0
            st.waitTicks = 0
            tracker._closeXStreak = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("favorites_pre_homing_city", { phase = "phase0" })
            end
            r.trace("favorites_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("favorites_homing_failed", { steps = st.homingSteps })
            r.fail("HOMING_FAILED")
            return
        end

        local _, exitTag = exitFavoritesToCityStep(r, anchors, tracker, delay)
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

    -- Phase 1: Entry Driver -> City HUD -> World Map (`hud_world_btn`) -> Gold Star (`world_btn_favorites_star`) -> `收藏夹`.
    rt.state(sEnter, function(r)
        if select(1, M.isSpendHazardPresent(r, anchors, opts)) then
            st.waitTicks = 0
            return sAct
        end

        if sharedMarch.isWildernessLocked(r, anchors, tracker) then
            st.outcome = "locked"
            nav.persistSet(r, "favorites_done_ts", os.time())
            r.trace("favorites_locked", { reason = "wilderness_locked", cooldownSec = FAVORITES_COOLDOWN_SEC })
            st.exitSteps = 0
            return sExit
        end

        if M.isFavoritesPanel(r, anchors) then
            nav.confirmWildernessUnlocked(r, tracker)
            tracker.inWildernessEntry = false
            tracker.lastWorldSwitchTs = nil
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("favorites_panel_entered", {})
            end
            return sAct
        end

        if sharedMarch.isOnWorldMap(r, anchors) then
            nav.confirmWildernessUnlocked(r, tracker)
            tracker.inWildernessEntry = false
            tracker.lastWorldSwitchTs = nil
            if M.hasWorldFavoritesButton(r, anchors) and st.starTries < 2 then
                st.starTries = st.starTries + 1
                if r.tapAnchor("world_btn_favorites_star", { quiet = true, afterMs = delay + 950 }) then
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("favorites_solo_open_panel", { attempt = st.starTries })
                    return
                end
            end
            st.waitTicks = st.waitTicks + 1
            if st.waitTicks >= 3 or st.starTries >= 2 then
                st.outcome = "locked"
                nav.persistSet(r, "favorites_done_ts", os.time())
                r.trace("favorites_locked", { reason = "world_star_unavailable", cooldownSec = FAVORITES_COOLDOWN_SEC })
                st.exitSteps = 0
                return sExit
            end
            r.sleep(350)
            return
        end

        if nav.isInCity(r, anchors) then
            if st.worldSwitches >= 2 then
                st.outcome = "locked"
                nav.persistSet(r, "favorites_done_ts", os.time())
                r.trace("favorites_locked", { reason = "world_switch_failed", cooldownSec = FAVORITES_COOLDOWN_SEC })
                st.exitSteps = 0
                return sExit
            end
            if anchors.hud_world_btn
                and r.tapAnchor("hud_world_btn", { quiet = true, afterMs = delay + 1450 }) then
                st.worldSwitches = st.worldSwitches + 1
                st.waitTicks = 0
                tracker.inWildernessEntry = true
                tracker.lastWorldSwitchTs = os.time()
                r.resetStagnation()
                r.trace("favorites_solo_enter_world", { attempt = st.worldSwitches })
                return
            end
            st.outcome = "locked"
            nav.persistSet(r, "favorites_done_ts", os.time())
            r.trace("favorites_locked", { reason = "hud_world_unavailable", cooldownSec = FAVORITES_COOLDOWN_SEC })
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.citySwitchSettleTicks = 0
            return sExit
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors, inWorldEntry = (st.worldSwitches >= 1) and (not tracker.wildernessUnlockedConfirmed) }) then
            if tracker.wildernessModalJustClosed or tracker.wildernessLocked then
                tracker.wildernessModalJustClosed = false
                tracker.inWildernessEntry = false
                if not tracker.wildernessUnlockedConfirmed then
                    st.outcome = "locked"
                    nav.persistSet(r, "favorites_done_ts", os.time())
                    r.trace("favorites_locked", { reason = "wilderness_modal_locked", cooldownSec = FAVORITES_COOLDOWN_SEC })
                    st.exitSteps = 0
                    st.exitIdleSteps = 0
                    st.citySwitchSettleTicks = 0
                    return sExit
                end
            end
            return
        end

        st.waitTicks = st.waitTicks + 1
        local maxEnterWait = (st.worldSwitches >= 1) and 12 or 5
        local waitSleepMs = (st.worldSwitches >= 1) and 500 or 350
        if st.waitTicks >= maxEnterWait then
            st.outcome = "locked"
            nav.persistSet(r, "favorites_done_ts", os.time())
            r.trace("favorites_locked", { reason = "solo_enter_timeout", cooldownSec = FAVORITES_COOLDOWN_SEC })
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.citySwitchSettleTicks = 0
            return sExit
        end
        if st.worldSwitches >= 1 and (st.waitTicks == 4 or st.waitTicks == 8) then
            r.heartbeat("favorites_world_transition")
        end
        r.sleep(waitSleepMs)
    end)

    -- Phase 2: Fail-Closed Wilderness Bookmark Inspection / Safe Jump (`commit = true`!).
    rt.state(sAct, function(r)
        local status, detail = M.stepFavorites(r, anchors, tracker, st.work, {
            commit = true,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "favorites_solo",
        })
        if status == "dry_commit" or status == "jumped" or status == "empty" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("favorites_solo_act_finish", { outcome = status, detail = detail, jumps = st.work.jumps })
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.citySwitchSettleTicks = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            st.outcome = "empty"
            nav.persistSet(r, "favorites_done_ts", os.time())
            r.trace("favorites_empty", { reason = "solo_act_timeout", cooldownSec = FAVORITES_COOLDOWN_SEC })
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.citySwitchSettleTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> exit `收藏夹` + World Map (`hud_city_btn`) cleanly back to City HUD -> SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            local jumpsCount = st.work.jumps
            tracker.inWildernessEntry = false
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("favorites_post_homing_city", { outcome = finalOutcome, jumps = jumpsCount })
            end
            r.trace("favorites_solo_done", { outcome = finalOutcome, jumps = jumpsCount })
            resetSoloState()
            r.succeed("favorites_solo_complete")
            return
        end

        if st.citySwitchSettleTicks > 0 and not nav.isOnCityOrWorldHud(r, anchors) then
            st.citySwitchSettleTicks = st.citySwitchSettleTicks - 1
            r.heartbeat("favorites_city_return_settle")
            r.sleep(500)
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            tracker.inWildernessEntry = false
            r.trace("favorites_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        local _, exitTag = exitFavoritesToCityStep(r, anchors, tracker, delay)
        if exitTag == "return_to_city" then
            st.citySwitchSettleTicks = 4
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
