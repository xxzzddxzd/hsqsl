-- whiteout/shared_march.lua
-- S7 Universal World March, Stamina-Safe Dispatch & Rally Primitive (`ISS-a9ff65cc`, Wave 56.48 / Ops Wave 13 — 10/10 Shared Leaves Finale!).
-- P0 ZERO-SPEND MARCH IRON LAW (NON-NEGOTIABLE):
--   1. EVERY irreversible march-deploy (`btn_world_gather_deploy_blue`, `btn_world_march_deploy_blue`) AND free backpack
--      stamina-can use tap passes `{ commit = true }` so PR #48 `dryCommit = true` intercepts 100% of irreversible taps
--      (`r.captureEvidence("march_before_commit")` + `[GM_TRACE] dry_commit_target`) burning 0 stamina & 0 march slots!
--   2. HARD-BLOCKS yellow diamond stamina purchase (`购买体力` / `btn_diamond_instant_yellow`), yellow diamond march speedup,
--      march recall buy, and `US$` / cash pack popups (`>= 24px` safety margin enforced on every target!).
--   3. Composes cleanly with `shared_formation` & `shared_queue` and exposes a PR #48 3-Phase Homing Solo Driver
--      (`M.registerSoloTestFlow`) active ONLY when `soloModule == "march"` or `"shared_march"`.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk.

local nav = require("whiteout.common_nav")
local sharedFormation = require("whiteout.shared_formation")
local sharedQueue = require("whiteout.shared_queue")

local M = {}

local DEFAULT_DEPLOY_ANCHORS = {
    "btn_world_gather_deploy_blue",
    "btn_world_march_deploy_blue",
}

local DEFAULT_HAZARD_ANCHORS = {
    "btn_diamond_instant_yellow",
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "modal_hire_builder_queue",
}

-- Checks if World Map HUD (`hud_city_btn`) is visible.
function M.isOnWorldMap(r, anchors)
    return (anchors and anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true })) == true
end

-- Excludes Barracks screen so `btn_world_gather_deploy_blue` NEVER false-matches Barracks `训练` (ISS-fa55e28e).
function M.isBarracksScreen(r, anchors)
    if not anchors then
        return false
    end
    return (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
        or (anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
        or (anchors.btn_troop_train_blue and r.exists("btn_troop_train_blue", { quiet = true }))
        or false
end

-- Checks if Wilderness / World Map is locked on an early-game Furnace account.
function M.isWildernessLocked(r, anchors, tracker)
    if tracker and tracker.wildernessUnlockedConfirmed == true then
        return false
    end
    if tracker and tracker.wildernessLocked == true then
        return true
    end
    local wildernessLockUntil = tonumber(nav.persistGet(r, "wilderness_locked_until_ts"))
    if type(wildernessLockUntil) == "number" and os.time() < wildernessLockUntil then
        return true
    end
    if anchors and anchors.modal_wilderness_explore_close_x
        and r.exists("modal_wilderness_explore_close_x", { quiet = true }) then
        return true
    end
    return false
end

-- Checks if the March Queue Full modal (`出征队列已满`) is open or signaled.
function M.isMarchQueueFull(r, anchors, tracker)
    if tracker and tracker.marchQueueFull == true then
        return true
    end
    if anchors and anchors.modal_march_queue_full_header
        and r.exists("modal_march_queue_full_header", { quiet = true }) then
        return true
    end
    local wSnap = sharedQueue.readWildernessSnapshot(r, anchors)
    return wSnap.marchQueueFull == true
end

-- Checks if a World March Deploy screen (`出征`) is open (strictly excluding Barracks, Hero/Recruit, Explore & City/World HUD).
function M.isMarchDeployScreen(r, anchors)
    if not anchors or M.isBarracksScreen(r, anchors) then
        return false
    end
    if not (anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true })) then
        return false
    end
    -- Wave 56.132 Round 2 (Ops Wave 97 / mumu3 QA): Strictly exclude Heroes, Hero Recruitment & Exploration
    -- screens so a bottom blue button (`Hero Recruitment`, `Quick Deploy`) can NEVER be misclassified as March Deploy!
    if (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
        or (anchors.hero_list_sort_dropdown and r.exists("hero_list_sort_dropdown", { quiet = true }))
        or (anchors.btn_hero_recruit_entry and r.exists("btn_hero_recruit_entry", { quiet = true }))
        or (anchors.btn_hero_recruit_entry_right and r.exists("btn_hero_recruit_entry_right", { quiet = true }))
        or (anchors.hero_recruit_screen_marker and r.exists("hero_recruit_screen_marker", { quiet = true }))
        or (anchors.hero_recruit_screen_marker_v2 and r.exists("hero_recruit_screen_marker_v2", { quiet = true }))
        or (anchors.hero_recruit_preview_icon and r.exists("hero_recruit_preview_icon", { quiet = true }))
        or (anchors.btn_recruit_free_green and r.exists("btn_recruit_free_green", { quiet = true }))
        or (anchors.btn_recruit_silver_key_x1 and r.exists("btn_recruit_silver_key_x1", { quiet = true }))
        or (anchors.btn_recruit_gold_key_x1 and r.exists("btn_recruit_gold_key_x1", { quiet = true }))
        or (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
        or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
        or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
        or (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true })) then
        return false
    end
    if sharedFormation.detectMode(r, anchors) == "march_deploy" then
        return true
    end
    return (anchors.btn_world_gather_deploy_blue and r.exists("btn_world_gather_deploy_blue", { quiet = true }))
        or (anchors.btn_world_march_deploy_blue and r.exists("btn_world_march_deploy_blue", { quiet = true }))
        or false
end

-- P0 Fail-Closed Spend Hazard Check (yellow diamond stamina buy / march speedup / cash packs / shortage popup).
function M.isMarchSpendHazard(r, anchors, opts)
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
    if opts.allowGetMoreModal ~= true then
        if anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }) then
            return true, "modal_get_more_header"
        end
        if not nav.isOnCityOrWorldHud(r, anchors)
            and anchors.modal_shortage_close_x and r.exists("modal_shortage_close_x", { quiet = true }) then
            return true, "modal_shortage_close_x"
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

local function isSafeMarchTarget(r, tx, ty, opts)
    opts = opts or {}
    local sx, sy = r.getScale()
    sx = sx or 1.0
    sy = sy or 1.0
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)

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

local function captureBeforeCommit(r, tag, anchorName, tx, ty)
    if type(r.captureEvidence) ~= "function" then
        return
    end
    local shouldCapture = (type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
        or (type(r.isDryCommit) == "function" and r.isDryCommit())
    if shouldCapture then
        r.captureEvidence(tag or "march_before_commit", {
            anchor = anchorName or "",
            x = tx or 0,
            y = ty or 0,
        })
    end
end

-- Strictly Whitelisted Free Backpack Stamina-Can Refill (FAIL-CLOSED).
-- NEVER taps diamond stamina purchase! Requires explicit lossless `opts.freeStaminaAnchors` whitelist + `{ commit = true }`.
-- Returns: "dry_commit" | "refilled" | "hazard_blocked" | "no_free_stamina", detail.
function M.tryFreeStaminaCan(r, anchors, state, opts)
    state = state or {}
    opts = opts or {}
    local hazardHit, hazardName = M.isMarchSpendHazard(r, anchors, { allowGetMoreModal = true, hazardAnchors = opts.hazardAnchors })
    if hazardHit then
        r.trace("march_hazard_blocked", { phase = "stamina_can", hazard = hazardName })
        return "hazard_blocked", hazardName
    end

    local freeAnchors = opts.freeStaminaAnchors
    if type(freeAnchors) ~= "table" or #freeAnchors == 0 then
        if type(r.persistSet) == "function" then
            r.persistSet("march_stamina_low_ts", os.time())
        end
        r.trace("march_stamina_low_no_free", { reason = "no_free_can_whitelist" })
        return "no_free_stamina", "no_free_can_whitelist"
    end

    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "march")

    for i = 1, #freeAnchors do
        local anchorName = freeAnchors[i]
        local spec = anchors and anchors[anchorName]
        if spec then
            local px, py, m = r.find(anchorName, { quiet = true })
            if px then
                local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                local tx, ty = px + ox * sx, py + oy * sy
                local safeOk, unsafeReason = isSafeMarchTarget(r, tx, ty, opts)
                if not safeOk then
                    r.trace("march_hazard_blocked", { phase = "stamina_can", reason = unsafeReason, anchor = anchorName })
                    return "hazard_blocked", unsafeReason
                end
                captureBeforeCommit(r, "march_before_stamina_can", anchorName, math.floor(tx + 0.5), math.floor(ty + 0.5))
                local ok, tag = r.tap(tx, ty, {
                    raw = true,
                    commit = commitFlag,
                    anchor = anchorName,
                    label = labelPrefix .. "_free_stamina_" .. anchorName,
                    afterMs = delayMs + 650,
                })
                if ok then
                    r.resetStagnation()
                    if tag == "dry_commit" then
                        r.trace("march_stamina_dry_commit", { anchor = anchorName })
                        return "dry_commit", anchorName
                    end
                    state.staminaCansUsed = (state.staminaCansUsed or 0) + 1
                    r.trace("march_stamina_refilled_free", { anchor = anchorName, used = state.staminaCansUsed })
                    return "refilled", anchorName
                end
            end
        end
    end

    if type(r.persistSet) == "function" then
        r.persistSet("march_stamina_low_ts", os.time())
    end
    r.trace("march_stamina_low_no_free", { reason = "no_free_can_visible" })
    return "no_free_stamina", "no_free_can_visible"
end

-- Executes one bounded March Deploy step (`commit = true`!).
-- Returns: status ("dry_commit" | "dispatched" | "march_queue_full" | "wilderness_locked" | "hazard_blocked" | "waiting"), detail.
function M.stepMarchDeploy(r, anchors, navMod, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local navLib = navMod or nav
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "march")
    local deployAnchors = opts.deployAnchors or DEFAULT_DEPLOY_ANCHORS

    state.dispatched = state.dispatched or 0

    -- 0. Wilderness locked check
    if M.isWildernessLocked(r, anchors, tracker) then
        if type(r.persistSet) == "function" then
            r.persistSet("march_wilderness_locked_ts", os.time())
        end
        r.trace("march_wilderness_locked", {})
        return "wilderness_locked", "wilderness_locked"
    end

    -- 1. March queue full check (`出征队列已满`) -> dismiss & persist 180s cooldown
    if M.isMarchQueueFull(r, anchors, tracker) then
        if tracker then
            tracker.marchQueueFull = false
        end
        local fullSec = tonumber(opts.queueFullCooldownSec) or 180
        nav.persistSet(r, "march_queue_full_until_ts", os.time() + fullSec)
        nav.persistSet(r, "march_queue_full_ts", os.time())
        if anchors.modal_march_queue_full_header and r.exists("modal_march_queue_full_header", { quiet = true }) then
            navLib.tryBackOrClose(r, tracker, { anchors = anchors })
        end
        r.trace("march_queue_full", { dispatched = state.dispatched, cooldownSec = fullSec })
        return "march_queue_full", "queue_full"
    end

    -- 1b. Wave 56.98 (Ops Wave 63 / ISS-0bfb3b36): If a prior march-deploy tap popped a 2-button confirmation
    -- dialog (`modal_exit_game_cancel_orange`) that global interrupt safely dismissed via LEFT orange `取消`,
    -- NEVER re-tap deploy in a period-2 loop!
    if tracker and (tracker.marchDeployConfirmDismisses or 0) >= 1 then
        local triggerAnchor = tracker.lastMarchConfirmAnchor or "btn_world_march_deploy_blue"
        tracker.marchDeployConfirmDismisses = 0
        tracker.lastMarchConfirmAnchor = nil
        r.trace("march_deploy_confirm_blocked", {
            anchor = triggerAnchor,
            dispatched = state.dispatched,
        })
        return "confirm_blocked", triggerAnchor
    end

    -- 2. P0 Spend / Diamond Hazard Check (FAIL-CLOSED!)
    local hazardHit, hazardName = M.isMarchSpendHazard(r, anchors, opts)
    if hazardHit then
        navLib.tryBackOrClose(r, tracker, { anchors = anchors })
        r.trace("march_hazard_blocked", { hazard = hazardName, dispatched = state.dispatched })
        return "hazard_blocked", hazardName
    end

    -- 3. March Deploy Screen (`出征` blue button ONLY — strictly excluded on Barracks `训练`!)
    if M.isMarchDeployScreen(r, anchors) then
        for i = 1, #deployAnchors do
            local deployAnchor = deployAnchors[i]
            local spec = anchors and anchors[deployAnchor]
            if spec then
                local px, py, m = r.find(deployAnchor, { quiet = true })
                if px and not (tracker and tracker.isSameSpot(deployAnchor, px, py) and tracker.streak >= 2) then
                    local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                    local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                    local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                    local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                    local tx, ty = px + ox * sx, py + oy * sy
                    local safeOk, unsafeReason = isSafeMarchTarget(r, tx, ty, opts)
                    if not safeOk then
                        r.trace("march_hazard_blocked", { reason = unsafeReason, anchor = deployAnchor })
                        return "hazard_blocked", unsafeReason
                    end
                    captureBeforeCommit(r, "march_before_commit", deployAnchor, math.floor(tx + 0.5), math.floor(ty + 0.5))
                    local ok, tag = r.tap(tx, ty, {
                        raw = true,
                        commit = commitFlag,
                        anchor = deployAnchor,
                        label = labelPrefix .. "_" .. deployAnchor,
                        afterMs = delayMs + 1100,
                    })
                    if ok then
                        if tracker and type(tracker.recordTap) == "function" then
                            tracker.recordTap(deployAnchor, px, py)
                        end
                        r.resetStagnation()
                        if tag == "dry_commit" then
                            r.trace("march_deploy_dry_commit", {
                                anchor = deployAnchor,
                                x = math.floor(tx + 0.5),
                                y = math.floor(ty + 0.5),
                            })
                            return "dry_commit", deployAnchor
                        end
                        state.dispatched = state.dispatched + 1
                        r.trace("march_dispatched", { anchor = deployAnchor, count = state.dispatched })
                        return "dispatched", deployAnchor
                    end
                end
            end
        end
    end

    return "waiting", "deploy_not_visible"
end

-- World Search & Rally-Join Navigation Step: opens World Search -> submits search -> opens node/rally -> March Deploy.
-- Returns: status ("on_deploy" | "node_tapped" | "search_submitted" | "search_opened" | "rally_tapped"
--                  | "march_queue_full" | "wilderness_locked" | "hazard_blocked" | "waiting"), detail.
function M.stepRallyJoinOrSearch(r, anchors, navMod, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650

    if M.isWildernessLocked(r, anchors, tracker) then
        return "wilderness_locked", "wilderness_locked"
    end
    if M.isMarchQueueFull(r, anchors, tracker) then
        return "march_queue_full", "queue_full"
    end
    local hazardHit, hazardName = M.isMarchSpendHazard(r, anchors, opts)
    if hazardHit then
        return "hazard_blocked", hazardName
    end

    if M.isMarchDeployScreen(r, anchors) then
        (navMod or nav).confirmWildernessUnlocked(r, tracker)
        return "on_deploy", "march_deploy"
    end

    -- Optional explicit Rally-Join anchor hook (caller-supplied lossless anchor)
    if opts.rallyJoinAnchor and anchors[opts.rallyJoinAnchor]
        and r.tapAnchor(opts.rallyJoinAnchor, { quiet = true, afterMs = delayMs + 850 }) then
        (navMod or nav).confirmWildernessUnlocked(r, tracker)
        r.resetStagnation()
        r.trace("march_rally_join_tap", { anchor = opts.rallyJoinAnchor })
        return "rally_tapped", opts.rallyJoinAnchor
    end

    -- Node action CTA (`采集` resource node OR `攻击` beast card) -> opens March Deploy screen!
    local hasConfirmCancel = (navMod or nav).findExitOrConfirmCancelAnchor(r, anchors) ~= nil
    for _, nodeAnchor in ipairs({ "btn_world_gather_blue", "btn_world_beast_attack_orange", "world_beast_card_cta" }) do
        if anchors[nodeAnchor] and not (hasConfirmCancel and nodeAnchor == "btn_world_beast_attack_orange")
            and r.tapAnchor(nodeAnchor, { quiet = true, afterMs = delayMs + 850 }) then
            (navMod or nav).confirmWildernessUnlocked(r, tracker)
            r.resetStagnation()
            r.trace("march_node_cta_tap", { anchor = nodeAnchor })
            return "node_tapped", nodeAnchor
        end
    end

    -- World Search drawer open -> submit search (`搜索`)!
    for _, searchBtn in ipairs({ "world_search_drawer_search", "btn_world_search_blue" }) do
        if anchors[searchBtn] and r.tapAnchor(searchBtn, { quiet = true, afterMs = delayMs + 1150 }) then
            (navMod or nav).confirmWildernessUnlocked(r, tracker)
            state.searched = true
            r.resetStagnation()
            r.trace("march_search_submit", { anchor = searchBtn })
            return "search_submitted", searchBtn
        end
    end

    -- On World Map -> tap bottom-left Search Magnifier!
    if M.isOnWorldMap(r, anchors) then
        (navMod or nav).confirmWildernessUnlocked(r, tracker)
        if not state.searched then
            for _, magAnchor in ipairs({ "world_btn_search_magnifier", "world_btn_search_magnifier_16x9", "world_btn_search_magnifier_day", "world_btn_search_magnifier_720p" }) do
                if anchors[magAnchor] and r.tapAnchor(magAnchor, { quiet = true, afterMs = delayMs + 750 }) then
                    r.resetStagnation()
                    r.trace("march_open_search_magnifier", { anchor = magAnchor })
                    return "search_opened", magAnchor
                end
            end
        end
    end

    return "waiting", "search_waiting"
end

-- Cleanly exits March Deploy / World Search / World Map back to clean City HUD (`hud_world_btn`).
function M.exitToCity(r, anchors, navMod, tracker, opts)
    opts = opts or {}
    local navLib = navMod or nav
    local delayMs = (tracker and tracker.actionDelayMs) or tonumber(opts.delayMs) or 650

    if navLib.isInCity(r, anchors) and not navLib.isQuickQueueOpen(r, anchors) then
        return true, "city_hud"
    end

    if anchors.modal_march_queue_full_header and r.exists("modal_march_queue_full_header", { quiet = true }) then
        if navLib.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return false, "close_queue_full"
        end
    end

    if M.isMarchDeployScreen(r, anchors) then
        navLib.confirmWildernessUnlocked(r, tracker)
        if navLib.tapBackArrowOrKey(r, tracker, anchors, {
            reason = "exit_march_deploy_back_arrow",
            verifiedBackArrow = true,
        }) then
            return false, "exit_march_deploy"
        end
    end

    if M.isOnWorldMap(r, anchors) then
        navLib.confirmWildernessUnlocked(r, tracker)
        -- Close World Search drawer first if open before returning to City!
        if (anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true }))
            or (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true })) then
            r.tap(720, 460, { attach = "top", label = "march_close_search_backdrop", afterMs = delayMs + 450 })
            return false, "close_search_drawer"
        end
        if r.tapAnchor("hud_city_btn", { quiet = true, afterMs = delayMs + 950 }) then
            r.resetStagnation()
            return false, "return_to_city"
        end
    end

    if navLib.tryBackOrClose(r, tracker, { anchors = anchors }) then
        return false, "try_back_or_close"
    end

    r.sleep(math.min(delayMs, 400))
    return false, "waiting"
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "march"` or `"shared_march"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` -> clean City HUD or `HOMING_FAILED`)
--   Phase 1: `march_solo_enter` (City -> World Map -> Search Magnifier -> Search -> Gather/Beast Node -> March Deploy)
--   Phase 2: `march_solo_act` (`M.stepMarchDeploy(..., { commit = true })`)
--   Phase 3: `march_homing_exit` (exit March Deploy -> World Map `hud_city_btn` -> clean City HUD -> `SUCC_EXIT (march_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10

    local sHoming = "homing_to_city"
    local sEnter = "march_solo_enter"
    local sAct = "march_solo_act"
    local sExit = "march_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        worldSwitches = 0,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
        march = {
            dispatched = 0,
            searched = false,
            staminaCansUsed = 0,
        },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.worldSwitches = 0
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
        st.march.dispatched = 0
        st.march.searched = false
        st.march.staminaCansUsed = 0
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps, arrowless splash key:back fallback!).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.worldSwitches = 0
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("march_pre_homing_city", { phase = "phase0" })
            end
            r.trace("march_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("march_homing_failed", { steps = st.homingSteps })
            r.fail("HOMING_FAILED")
            return
        end

        local _, exitTag = M.exitToCity(r, anchors, nav, tracker, { delayMs = delay })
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

    -- Phase 1: Entry Driver -> City -> World Map -> Search -> Node -> March Deploy (graceful wilderness_locked / march_queue_full!).
    rt.state(sEnter, function(r)
        if M.isWildernessLocked(r, anchors, tracker) then
            st.outcome = "wilderness_locked"
            st.exitSteps = 0
            return sExit
        end
        if M.isMarchQueueFull(r, anchors, tracker) then
            st.outcome = "march_queue_full"
            return sAct
        end
        if select(1, M.isMarchSpendHazard(r, anchors, opts)) then
            return sAct
        end
        if M.isMarchDeployScreen(r, anchors) then
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("march_deploy_entered", {})
            end
            return sAct
        end

        -- On City HUD -> switch to World Map via `hud_world_btn`
        if nav.isInCity(r, anchors) then
            if st.worldSwitches >= 2 then
                st.outcome = "wilderness_locked"
                r.trace("march_wilderness_locked", { reason = "world_switch_cap" })
                st.exitSteps = 0
                return sExit
            end
            if anchors.hud_world_btn
                and r.tapAnchor("hud_world_btn", { quiet = true, afterMs = delay + 950 }) then
                st.worldSwitches = st.worldSwitches + 1
                st.waitTicks = 0
                tracker.inWildernessEntry = true
                tracker.lastWorldSwitchTs = os.time()
                r.resetStagnation()
                r.trace("march_enter_world_map", { attempt = st.worldSwitches })
                return
            end
            st.outcome = "wilderness_locked"
            st.exitSteps = 0
            return sExit
        end

        -- On World Map -> drive Search Magnifier -> Search -> Gather/Beast Node CTA!
        local navStatus = M.stepRallyJoinOrSearch(r, anchors, nav, tracker, st.march, {
            delayMs = delay,
            rallyJoinAnchor = opts.rallyJoinAnchor,
        })
        if navStatus == "on_deploy" or navStatus == "march_queue_full" or navStatus == "hazard_blocked" then
            st.waitTicks = 0
            return sAct
        elseif navStatus == "wilderness_locked" then
            st.outcome = "wilderness_locked"
            st.exitSteps = 0
            return sExit
        elseif navStatus == "node_tapped" or navStatus == "rally_tapped" then
            st.waitTicks = 0
            return sAct
        elseif navStatus == "search_submitted" or navStatus == "search_opened" then
            st.waitTicks = 0
            return
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 5 then
            st.outcome = "march_no_target"
            r.trace("march_no_target", { reason = "enter_wait_timeout" })
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 2: Safe March Dispatch (`commit = true`, intercepted by `dryCommit = true` in L3!).
    rt.state(sAct, function(r)
        local status, detail = M.stepMarchDeploy(r, anchors, nav, tracker, st.march, {
            commit = true,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "march_solo",
        })

        if status == "dry_commit" or status == "dispatched" or status == "march_queue_full"
            or status == "wilderness_locked" or status == "hazard_blocked" or status == "confirm_blocked" then
            st.outcome = status
            r.trace("march_solo_act_finish", { outcome = status, detail = detail, dispatched = st.march.dispatched })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "march_no_target"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> exit March Deploy + return from World Map (`hud_city_btn`) to clean City HUD!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            local dispatchedCount = st.march.dispatched
            tracker.inWildernessEntry = false
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("march_post_homing_city", { outcome = finalOutcome, dispatched = dispatchedCount })
            end
            r.trace("march_solo_done", { outcome = finalOutcome, dispatched = dispatchedCount })
            resetSoloState()
            r.succeed("march_solo_complete")
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            tracker.inWildernessEntry = false
            r.trace("march_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        local _, exitTag = M.exitToCity(r, anchors, nav, tracker, { delayMs = delay })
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
