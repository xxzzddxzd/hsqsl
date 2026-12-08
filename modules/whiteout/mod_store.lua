-- whiteout/mod_store.lua
-- N_store: Nomadic Merchant / Mystery Shop (`游荡商人` / `ui_panel_store_storevendorpanel`, Wave 56.49 / Ops Wave 14 / ISS-6ab1341b).
-- Composes Col 0 shared leaf `shared_shop.lua` (`S10_shop`)!
-- P0 ZERO-SPEND IRON LAW (STRICT POSITIVE WHITELIST — FAIL-CLOSED):
--   1. ONLY taps positively verified lossless AFFORDABLE basic-resource slots (`store_vendor_price_meat_safe`: Meat `🥩` icon +
--      white pill + dark-navy affordable digit — NEVER matches blue diamond `💎` slots or red unaffordable `30M` text!)
--      AND strictly bright green `免费刷新` (`btn_store_vendor_free_refresh` via `shared_shop.tryFreeRefresh` — NEVER yellow paid refresh!).
--   2. EVERY irreversible slot trade AND free refresh tap passes `{ commit = true }` + `r.captureEvidence("store_before_commit")`
--      so PR #48 `dryCommit = true` intercepts 100% of irreversible taps before any live trade fires!
--   3. Because buying a Nomadic Merchant slot immediately replaces that slot with a random new item (which can be `💎 400`!),
--      ALWAYS waits `delay + 950ms` and re-scans fresh pixels on the next tick — NEVER blind-double-taps any slot coordinate!
--   4. Hard-blocks all diamond/cash hazards (`shared_shop.isCurrencyHazardPresent`, `>= 24px` exclusion from top-right diamond `+`
--      and paid refresh/cash zones) and persists a long `>= 4h` (`14400s`) cooldown so core F25 pillars are never starved.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk.

local nav = require("whiteout.common_nav")
local sharedShop = require("whiteout.shared_shop")

local M = {}

local SAFE_RESOURCE_SLOT_ANCHORS = {
    { anchor = "store_vendor_price_meat_safe", nodeId = "resource.meat" },
    { anchor = "store_vendor_price_wood_safe", nodeId = "resource.wood" },
    { anchor = "store_vendor_price_coal_safe", nodeId = "resource.coal" },
    { anchor = "store_vendor_price_iron_safe", nodeId = "resource.iron" },
}

local SLOT_POLICY_NODES = {
    store_vendor_price_meat_safe = "resource.meat",
    store_vendor_price_wood_safe = "resource.wood",
    store_vendor_price_coal_safe = "resource.coal",
    store_vendor_price_iron_safe = "resource.iron",
}

local FREE_REFRESH_ANCHORS = {
    "btn_store_vendor_free_refresh",
}

local function pointToRectDist(px, py, rect)
    local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
    local dx = 0
    if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
    local dy = 0
    if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
    return math.sqrt(dx * dx + dy * dy)
end

local function isSafeStoreTap(r, tx, ty, opts)
    opts = opts or {}
    local sx, sy = r.getScale()
    sx = sx or 1.0
    sy = sy or 1.0
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)

    -- Hard P0 guard: NEVER touch top-right diamond balance / `+` top-up corner (`x >= 1040, y <= 260` @ 1440w).
    if tx >= (1040 * sx) and ty <= (260 * sy) then
        return false, "top_right_diamond_plus_zone"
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

-- Computes deterministic cross-resolution midpoint between `hud_btn_bag` and `hud_btn_alliance`
-- (lands cleanly on City HUD bottom `商店` -> default `游荡商人` `storevendorpanel` across 20:9, 16:9, and 720p!).
local function tapCityHudStoreEntry(r, anchors, delayMs)
    if anchors and anchors.hud_btn_bag and anchors.hud_btn_alliance then
        local bx, by = r.find("hud_btn_bag", { quiet = true })
        local ax, ay = r.find("hud_btn_alliance", { quiet = true })
        if bx and ax and math.abs(by - ay) <= 90 then
            local mx = math.floor((bx + ax) / 2 + 0.5)
            local my = math.floor((by + ay) / 2 + 0.5)
            r.tap(mx, my, {
                raw = true,
                label = "store_open_nomadic_merchant",
                afterMs = delayMs + 900,
            })
            return true
        end
    end
    r.tap(841, 3072, {
        attach = "bottom",
        label = "store_open_nomadic_merchant",
        afterMs = delayMs + 900,
    })
    return true
end

local STORE_SLOT_BANDS = {
    { 80, 1180, 505, 1630 },
    { 505, 1180, 935, 1630 },
    { 935, 1180, 1360, 1630 },
    { 80, 1630, 505, 2240 },
    { 505, 1630, 935, 2240 },
    { 935, 1630, 1360, 2240 },
}

local function makeSlotPosKey(slotAnchor, px, py)
    return tostring(slotAnchor) .. ":" .. tostring(math.floor(px / 40)) .. ":" .. tostring(math.floor(py / 40))
end

local function isSlotPriceUnaffordableRed(r, anchors, tx, ty, sx, sy)
    if not (anchors and anchors.store_vendor_price_unaffordable_red) then
        return false
    end
    local safeSx = (sx and sx > 0) and sx or 1.0
    local safeSy = (sy and sy > 0) and sy or 1.0
    local cx1 = math.max(0, math.floor((tx / safeSx) - 35))
    local cy1 = math.max(0, math.floor((ty / safeSy) - 44))
    local cx2 = math.min(1440, math.floor((tx / safeSx) + 175))
    local cy2 = math.min(2560, math.floor((ty / safeSy) + 44))
    if cx2 <= cx1 or cy2 <= cy1 then
        return false
    end
    local rx = r.find("store_vendor_price_unaffordable_red", {
        quiet = true,
        region = { cx1, cy1, cx2, cy2 },
        strictRegion = true,
    })
    return rx ~= nil
end

local function findEligibleSlotForAnchor(r, anchors, state, slotAnchor, spendNode, spec)
    local function evaluateMatch(px, py, m, matchedRegion)
        if not px then
            return nil
        end
        local slotPosKey = makeSlotPosKey(slotAnchor, px, py)
        if state.blockedSlotKeys and state.blockedSlotKeys[slotPosKey] then
            return nil, true, slotPosKey
        end
        local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
        local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
        local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
        local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
        local tx, ty = px + ox * sx, py + oy * sy
        if isSlotPriceUnaffordableRed(r, anchors, tx, ty, sx, sy) then
            state.blockedSlotKeys = state.blockedSlotKeys or {}
            state.blockedSlotKeys[slotPosKey] = true
            r.trace("store_slot_unaffordable_skipped", {
                anchor = slotAnchor,
                item = spendNode,
                x = math.floor(tx + 0.5),
                y = math.floor(ty + 0.5),
            })
            return nil, true, slotPosKey
        end
        return {
            px = px,
            py = py,
            m = m,
            sx = sx,
            sy = sy,
            tx = tx,
            ty = ty,
            slotPosKey = slotPosKey,
            region = matchedRegion,
        }, false, slotPosKey
    end

    -- Fast path: single full-shelf scan (100% compatible with existing solo tests and minimal find calls!).
    local px, py, m = r.find(slotAnchor, { quiet = true })
    if not px then
        return nil
    end
    local chosen, skippedFirst, firstKey = evaluateMatch(px, py, m, nil)
    if chosen then
        return chosen
    end
    if not skippedFirst then
        return nil
    end

    -- Fallback: matched slot was unaffordable red or previously blocked -> scan remaining shelf bands
    -- so an unaffordable Col 1 slot NEVER hides an affordable Col 2/3 slot of the same resource!
    for b = 1, #STORE_SLOT_BANDS do
        local band = STORE_SLOT_BANDS[b]
        local bpx, bpy, bm = r.find(slotAnchor, {
            quiet = true,
            region = band,
            strictRegion = true,
        })
        if bpx then
            local bKey = makeSlotPosKey(slotAnchor, bpx, bpy)
            if bKey ~= firstKey then
                local bandChosen = evaluateMatch(bpx, bpy, bm, band)
                if bandChosen then
                    return bandChosen
                end
            end
        end
    end
    return nil
end

-- Executes ONE bounded, fail-closed Nomadic Merchant action step (composing `shared_shop`!).
-- Returns: status ("dry_commit" | "bought_resource_slot" | "free_refreshed" | "store_done" | "store_empty" | "hazard_blocked" | "waiting"), detail.
function M.stepVendorStore(r, anchors, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local maxTrades = tonumber(opts.maxTrades) or 6
    local maxFreeRefreshes = tonumber(opts.maxFreeRefreshes) or 2
    local labelPrefix = tostring(opts.labelPrefix or "store")

    state.trades = state.trades or 0
    state.freeRefreshes = state.freeRefreshes or 0

    -- 0. Hard P0 Currency / Spend Hazard Shield via `shared_shop` (FAIL-CLOSED!)
    local hazardHit, hazardName = sharedShop.isCurrencyHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("shop_hazard_blocked", { module = "store", hazard = hazardName, trades = state.trades })
        return "hazard_blocked", hazardName
    end

    -- 1. Confirm Nomadic Merchant (`store_vendor_screen_marker`) is positively visible!
    if not nav.isStoreScreen(r, anchors) then
        return "waiting", "vendor_screen_not_visible"
    end

    -- 2. Scan strictly whitelisted AFFORDABLE basic-resource slots (`resource.meat`, `resource.wood`, `resource.coal`, `resource.iron`,
    --    Wave 46 `rt.commitSpend` + Wave 56.84 Wood/Iron expansion + `store_vendor_price_unaffordable_red` pre-tap rejection!).
    --    Re-scans fresh every single tick because buying immediately replaces the slot with a random new item!
    --    Pre-tap red-text guard rejects unaffordable slots with 0 taps & 0 fake trade counts; unchanged-slot guard
    --    (`sameSlotStreak >= 2`) prevents any non-red stubborn slot from looping and resets cleanly on free refresh.
    if state.trades < maxTrades then
        local spendEdge = opts.edgeId
        local spendCtx = tostring(opts.context or "nomadic_merchant")
        local slotAnchors = opts.safeResourceSlotAnchors or SAFE_RESOURCE_SLOT_ANCHORS
        local policyDeniedAny = false
        for i = 1, #slotAnchors do
            local entry = slotAnchors[i]
            local slotAnchor = type(entry) == "table" and entry.anchor or entry
            local defaultNode = type(entry) == "table" and entry.nodeId or SLOT_POLICY_NODES[slotAnchor] or "resource.meat"
            local spendNode = tostring(opts.currencyNodeId or defaultNode)
            local spec = slotAnchor and anchors and anchors[slotAnchor] or nil
            if spec then
                local chosen = findEligibleSlotForAnchor(r, anchors, state, slotAnchor, spendNode, spec)
                if chosen then
                    local px, py, tx, ty = chosen.px, chosen.py, chosen.tx, chosen.ty
                    local canTrade, denyReason, denyMeta = r.canSpend(spendNode, {
                        edgeId = spendEdge,
                        context = spendCtx,
                    })
                    if not canTrade then
                        policyDeniedAny = true
                        r.trace("economy_spend_blocked", {
                            item = spendNode,
                            edge = spendEdge or "",
                            reason = denyReason or "policy_denied",
                            hardForbidden = (denyMeta and denyMeta.hardForbidden == true) or false,
                            context = spendCtx,
                            anchor = slotAnchor,
                        })
                        r.trace("store_policy_denied", {
                            item = spendNode,
                            edge = spendEdge or "",
                            anchor = slotAnchor,
                            reason = denyReason or "policy_denied",
                        })
                    else
                        local safeOk, unsafeReason = isSafeStoreTap(r, tx, ty, opts)
                        if not safeOk then
                            r.trace("shop_hazard_blocked", {
                                module = "store",
                                reason = unsafeReason,
                                anchor = slotAnchor,
                            })
                            return "hazard_blocked", unsafeReason
                        end
                        if type(r.captureEvidence) == "function"
                            and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                                or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                            r.captureEvidence("store_before_commit", {
                                anchor = slotAnchor,
                                x = math.floor(tx + 0.5),
                                y = math.floor(ty + 0.5),
                            })
                        end
                        local ok, tag
                        if commitFlag then
                            local commitOpts = {
                                edgeId = spendEdge,
                                context = spendCtx,
                                quiet = true,
                                anchor = slotAnchor,
                                label = labelPrefix .. "_" .. slotAnchor,
                                afterMs = delayMs + 950,
                            }
                            if chosen.region then
                                commitOpts.region = chosen.region
                                commitOpts.strictRegion = true
                            end
                            ok, tag = r.commitSpend(spendNode, slotAnchor, commitOpts)
                        else
                            ok, tag = r.tap(tx, ty, {
                                raw = true,
                                commit = false,
                                anchor = slotAnchor,
                                label = labelPrefix .. "_" .. slotAnchor,
                                afterMs = delayMs + 950,
                            })
                        end
                        if ok then
                            if tracker and type(tracker.recordTap) == "function" then
                                tracker.recordTap(slotAnchor, px, py)
                            end
                            r.resetStagnation()
                            if tag == "dry_commit" then
                                r.trace("store_trade_dry_commit", {
                                    anchor = slotAnchor,
                                    item = spendNode,
                                    x = math.floor(tx + 0.5),
                                    y = math.floor(ty + 0.5),
                                })
                                return "dry_commit", slotAnchor
                            end
                            state.trades = state.trades + 1
                            local slotPosKey = chosen.slotPosKey
                            if state.lastSlotPosKey == slotPosKey then
                                state.sameSlotStreak = (state.sameSlotStreak or 1) + 1
                                if state.sameSlotStreak >= 2 then
                                    state.blockedSlotKeys = state.blockedSlotKeys or {}
                                    state.blockedSlotKeys[slotPosKey] = true
                                end
                            else
                                state.lastSlotPosKey = slotPosKey
                                state.sameSlotStreak = 1
                            end
                            if summary then
                                summary.storeTrades = (summary.storeTrades or 0) + 1
                            end
                            r.trace("store_trade_resource_ok", {
                                anchor = slotAnchor,
                                item = spendNode,
                                trades = state.trades,
                                total = summary and summary.storeTrades or state.trades,
                            })
                            r.trace("shop_exchange_done", {
                                module = "store",
                                anchor = slotAnchor,
                                item = spendNode,
                                trades = state.trades,
                                total = summary and summary.storeTrades or state.trades,
                            })
                            return "bought_resource_slot", slotAnchor
                        elseif commitFlag and tag and tag ~= "anchor_not_found" then
                            policyDeniedAny = true
                            r.trace("store_policy_denied", {
                                item = spendNode,
                                edge = spendEdge or "",
                                anchor = slotAnchor,
                                reason = tag,
                            })
                        end
                    end
                end
            end
        end
        if policyDeniedAny then
            if type(r.persistSet) == "function" then
                r.persistSet("store_last_done_ts", os.time())
            end
            return "store_empty", "policy_denied"
        end
    end

    -- 3. Free Green Refresh ONLY via `shared_shop.tryFreeRefresh` (`btn_store_vendor_free_refresh`, `{ commit = true }`!)
    if state.trades < maxTrades and state.freeRefreshes < maxFreeRefreshes then
        local refStatus, refDetail = sharedShop.tryFreeRefresh(r, anchors, state, {
            freeRefreshAnchors = opts.freeRefreshAnchors or FREE_REFRESH_ANCHORS,
            maxFreeRefreshes = maxFreeRefreshes,
            commit = commitFlag,
            delayMs = delayMs,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = labelPrefix,
        })
        if refStatus == "dry_commit" then
            return "dry_commit", refDetail
        elseif refStatus == "refreshed" then
            -- Free Refresh replaces all 6 shelf slots -> clear per-slot unaffordable/blocked memory immediately!
            state.blockedSlotKeys = nil
            state.lastSlotPosKey = nil
            state.sameSlotStreak = 0
            if summary then
                summary.storeFreeRefreshes = (summary.storeFreeRefreshes or 0) + 1
            end
            r.trace("store_free_refreshed", { count = state.freeRefreshes })
            r.trace("shop_free_refresh", {
                module = "store",
                anchor = refDetail or "",
                count = state.freeRefreshes,
            })
            return "free_refreshed", refDetail
        elseif refStatus == "hazard_blocked" then
            return "hazard_blocked", refDetail
        end
    end

    -- 4. Exhausted all safe resource trades & free refreshes -> persist long >= 4h cooldown & finish cleanly!
    if type(r.persistSet) == "function" then
        r.persistSet("store_last_done_ts", os.time())
    end
    if state.trades > 0 or state.freeRefreshes > 0 then
        return "store_done", "trades_or_refresh_complete"
    end
    return "store_empty", "no_safe_resource_slots"
end

-- Registers Nomadic Merchant (`游荡商人`) flow for `mod_autoloop` (low-priority >= 4h cooldown!).
function M.registerStoreFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "loop_store"
    local nextState = opts.nextState
    local summary = opts.summary
    local onDone = opts.onDone
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxTrades = tonumber(opts.maxStoreTrades) or 6
    local maxFreeRefreshes = tonumber(opts.maxStoreFreeRefreshes) or 2

    local sEnter = prefix .. "_enter"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local st = {
        enterTries = 0,
        tabSwitchTries = 0,
        waitTicks = 0,
        exitTicks = 0,
        outcome = "unknown",
        detail = nil,
        vendor = { trades = 0, freeRefreshes = 0 },
    }

    local function resetFlow()
        st.enterTries = 0
        st.tabSwitchTries = 0
        st.waitTicks = 0
        st.exitTicks = 0
        st.outcome = "unknown"
        st.detail = nil
        st.vendor.trades = 0
        st.vendor.freeRefreshes = 0
        st.vendor.lastSlotPosKey = nil
        st.vendor.sameSlotStreak = 0
        st.vendor.blockedSlotKeys = nil
    end

    local function finish(r, reason)
        local finalReason = reason or st.outcome or "store_done"
        local trades = st.vendor.trades
        local refreshes = st.vendor.freeRefreshes
        if finalReason == "store_empty" and trades == 0 and refreshes == 0 then
            finalReason = (st.detail == "policy_denied") and "policy_denied" or "no_free_refresh"
        end
        nav.persistSet(r, "store_last_done_ts", os.time())
        r.trace("store_done", { reason = finalReason, trades = trades, freeRefreshes = refreshes })
        if type(onDone) == "function" then
            onDone(r, finalReason, trades, refreshes)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("store_complete")
    end

    rt.state(sEnter, function(r)
        if nav.isStoreScreen(r, anchors) then
            st.waitTicks = 0
            return sAct
        end
        if select(1, sharedShop.isCurrencyHazardPresent(r, anchors, opts)) then
            st.outcome = "hazard_blocked"
            nav.persistSet(r, "store_last_done_ts", os.time())
            st.exitTicks = 0
            return sExit
        end
        -- Wave 56.81 (Ops Wave 46 / phone d197): Lv.15+ HUD `商店` defaults to Tab 1 `神秘商店`;
        -- switch cleanly to Tab 2 `游荡商人` (`store_tab_vendor_inactive`, bounded <= 2 tries) instead of aborting!
        if not nav.isInCity(r, anchors) and st.tabSwitchTries < 2
            and anchors.store_tab_vendor_inactive
            and r.tapAnchor("store_tab_vendor_inactive", { quiet = true, afterMs = delay + 750 }) then
            st.tabSwitchTries = st.tabSwitchTries + 1
            st.waitTicks = 0
            r.resetStagnation()
            r.trace("store_switch_vendor_tab", { attempt = st.tabSwitchTries })
            return
        end
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local lastStoreTs = tonumber(nav.persistGet(r, "store_last_done_ts")) or 0
            if lastStoreTs > 0 and (os.time() - lastStoreTs) < 14400 then
                st.outcome = "store_cooldown_skip"
                return finish(r, "store_cooldown_skip")
            end
            if st.enterTries >= 1 then
                st.outcome = "store_not_unlocked"
                nav.persistSet(r, "store_last_done_ts", os.time())
                return finish(r, "store_not_unlocked")
            end
            st.enterTries = st.enterTries + 1
            st.waitTicks = 0
            tapCityHudStoreEntry(r, anchors, delay)
            r.resetStagnation()
            r.trace("store_enter_tap_hud", { attempt = st.enterTries })
            return
        end
        st.waitTicks = st.waitTicks + 1
        local maxWait = (st.enterTries >= 1) and 8 or 3
        if st.waitTicks >= maxWait then
            st.outcome = "store_non_vendor_abort"
            nav.persistSet(r, "store_last_done_ts", os.time())
            st.exitTicks = 0
            return sExit
        end
        if st.enterTries >= 1 and st.waitTicks == 4 then
            r.heartbeat("store_open_transition")
        end
        r.sleep(450)
    end)

    rt.state(sAct, function(r)
        local status, detail = M.stepVendorStore(r, anchors, tracker, st.vendor, {
            summary = summary,
            commit = true,
            delayMs = delay,
            maxTrades = maxTrades,
            maxFreeRefreshes = maxFreeRefreshes,
            labelPrefix = "store",
        })
        if status == "bought_resource_slot" or status == "free_refreshed" then
            st.waitTicks = 0
            return
        end
        if status == "dry_commit" or status == "store_done" or status == "store_empty" or status == "hazard_blocked" then
            st.outcome = status
            st.detail = detail
            r.trace("store_act_finish", { outcome = status, detail = detail, trades = st.vendor.trades, freeRefreshes = st.vendor.freeRefreshes })
            st.exitTicks = 0
            return sExit
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            st.outcome = st.vendor.trades > 0 and "store_done" or "store_empty"
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            return finish(r, st.outcome)
        end
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks > 8 then
            return finish(r, st.outcome or "exit_timeout")
        end
        sharedShop.exitShop(r, anchors, nav, tracker, { delayMs = delay })
    end)

    return sEnter
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "store"` | `"nomadic_merchant"` | `"mysterious_store"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` -> clean City HUD or `HOMING_FAILED`)
--   Phase 1: `store_solo_enter` (City HUD -> Nomadic Merchant `store_vendor_screen_marker`, graceful `store_not_unlocked`)
--   Phase 2: `store_solo_act` (`M.stepVendorStore(..., { commit = true, maxTrades = 1, maxFreeRefreshes = 1 })`)
--   Phase 3: `store_homing_exit` (clean `<` exit back to City HUD -> `SUCC_EXIT (store_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10

    local sHoming = "homing_to_city"
    local sEnter = "store_solo_enter"
    local sAct = "store_solo_act"
    local sExit = "store_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        enterTries = 0,
        tabSwitchTries = 0,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
        vendor = { trades = 0, freeRefreshes = 0 },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.enterTries = 0
        st.tabSwitchTries = 0
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
        st.vendor.trades = 0
        st.vendor.freeRefreshes = 0
        st.vendor.lastSlotPosKey = nil
        st.vendor.sameSlotStreak = 0
        st.vendor.blockedSlotKeys = nil
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps, arrowless splash key:back fallback!).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.enterTries = 0
            st.tabSwitchTries = 0
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("store_pre_homing_city", { phase = "phase0" })
            end
            r.trace("store_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("store_homing_failed", { steps = st.homingSteps })
            r.fail("HOMING_FAILED")
            return
        end

        local _, exitTag = sharedShop.exitShop(r, anchors, nav, tracker, { delayMs = delay })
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

    -- Phase 1: Entry Driver -> City HUD -> (Mystery Shop ->) Nomadic Merchant (`store_vendor_screen_marker`).
    rt.state(sEnter, function(r)
        if nav.isStoreScreen(r, anchors)
            or select(1, sharedShop.isCurrencyHazardPresent(r, anchors, opts)) then
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("store_vendor_entered", {})
            end
            return sAct
        end

        if not nav.isInCity(r, anchors) and st.tabSwitchTries < 2
            and anchors.store_tab_vendor_inactive
            and r.tapAnchor("store_tab_vendor_inactive", { quiet = true, afterMs = delay + 750 }) then
            st.tabSwitchTries = st.tabSwitchTries + 1
            st.waitTicks = 0
            r.resetStagnation()
            r.trace("store_switch_vendor_tab", { attempt = st.tabSwitchTries, solo = true })
            return
        end

        if nav.isInCity(r, anchors) then
            if st.enterTries >= 1 then
                st.outcome = "store_not_unlocked"
                if type(r.persistSet) == "function" then
                    r.persistSet("store_last_done_ts", os.time())
                end
                r.trace("store_not_unlocked", { reason = "vendor_screen_did_not_open" })
                st.exitSteps = 0
                return sExit
            end
            st.enterTries = st.enterTries + 1
            st.waitTicks = 0
            tapCityHudStoreEntry(r, anchors, delay)
            r.resetStagnation()
            r.trace("store_solo_open_hud", { attempt = st.enterTries })
            return
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            st.outcome = "store_non_vendor_abort"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 2: Fail-Closed Resource Trade / Free Refresh (`commit = true`, `maxTrades = 1`, `maxFreeRefreshes = 1` in solo!).
    rt.state(sAct, function(r)
        local status, detail = M.stepVendorStore(r, anchors, tracker, st.vendor, {
            commit = true,
            delayMs = delay,
            maxTrades = tonumber(opts.maxStoreTrades) or 1,
            maxFreeRefreshes = tonumber(opts.maxStoreFreeRefreshes) or 1,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "store_solo",
        })

        if status == "dry_commit" or status == "bought_resource_slot" or status == "free_refreshed"
            or status == "store_done" or status == "store_empty" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("store_solo_act_finish", { outcome = status, detail = detail, trades = st.vendor.trades, freeRefreshes = st.vendor.freeRefreshes })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 3 then
            st.outcome = "store_empty"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> exit Nomadic Merchant back to clean City HUD (`0` residual modals) -> SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            local trades = st.vendor.trades
            local refreshes = st.vendor.freeRefreshes
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("store_post_homing_city", { outcome = finalOutcome, trades = trades, freeRefreshes = refreshes })
            end
            r.trace("store_solo_done", { outcome = finalOutcome, trades = trades, freeRefreshes = refreshes })
            resetSoloState()
            r.succeed("store_solo_complete")
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("store_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        local _, exitTag = sharedShop.exitShop(r, anchors, nav, tracker, { delayMs = delay })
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
