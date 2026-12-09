-- whiteout/shared_shop.lua
-- S10 Zero-Spend Safe Shop Buyer & Free-Refresh Primitive (`ISS-c0330fb1`, Wave 56.45 / Ops Wave 10 Col 0 Leaf-First Campaign #3).
-- P0 ZERO-SPEND CURRENCY IRON LAW (FAIL-CLOSED):
--   1. STRICT POSITIVE WHITELIST ONLY: may ONLY tap slots whose currency/buy button matches a lossless positive whitelist
--      (`btn_alliance_shop_buy_coin` silver-blue Alliance Coins, or caller-verified FREE / non-diamond token anchors).
--   2. FAIL-CLOSED PROHIBITION: NEVER taps diamond (`💎`) slots, yellow diamond refresh (`btn_diamond_instant_yellow`),
--      `US$` cash packs, Frost Star, top-right `+` top-up buttons, or unverified/ambiguous currency slots (`shop_hazard_blocked`).
--   3. 100% IRREVERSIBLE COMMIT TAGGING: EVERY buy/exchange/free-refresh tap passes `{ commit = true }` so PR #48
--      `dryCommit = true` intercepts 100% of irreversible taps and records `r.captureEvidence("shop_before_commit")` +
--      `[GM_TRACE] dry_commit_target` for visual currency verification before any L4 live purchase fires!
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk.

local nav = require("whiteout.common_nav")

local M = {}

local DEFAULT_CURRENCY_HAZARD_ANCHORS = {
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "btn_diamond_instant_yellow",
    "btn_instant_finish_diamond_bottom",
    "modal_hire_builder_queue",
}

local DEFAULT_CONFIRM_HEADER_ANCHORS = {
    "alliance_shop_confirm_header",
}

local DEFAULT_WHITELIST_BUY_ANCHORS = {
    "btn_alliance_shop_buy_coin",
}

local DEFAULT_SHOP_ITEM_ANCHORS = {
    "alliance_shop_item_5m_build",
    "alliance_shop_item_1h_build",
    "alliance_shop_item_1h_research",
}

local DEFAULT_ITEM_EDGE_MAP = {
    alliance_shop_item_5m_build = "edge:alliance_coin->speedup.build.5m",
    alliance_shop_item_1h_build = "edge:alliance_coin->speedup.build.1h",
    alliance_shop_item_1h_research = "edge:alliance_coin->speedup.research.1h",
}

local function resolveShopSpendPolicy(itemKey, opts)
    opts = opts or {}
    local currencyNodeId = tostring(opts.currencyNodeId or "currency.alliance_coin")
    local edgeMap = type(opts.itemEdgeMap) == "table" and opts.itemEdgeMap or DEFAULT_ITEM_EDGE_MAP
    local edgeId = (itemKey and edgeMap[itemKey]) or opts.defaultEdgeId or nil
    local spendCtx = tostring(opts.context or opts.labelPrefix or "alliance_shop")
    return currencyNodeId, edgeId, spendCtx
end

-- Checks if any supported Shop screen is currently visible (strictly false on City/World HUD).
function M.isShopScreen(r, anchors, opts)
    if not anchors then
        return false
    end
    if nav.isOnCityOrWorldHud(r, anchors) then
        return false
    end
    opts = opts or {}
    if type(opts.shopHeaderAnchors) == "table" then
        for i = 1, #opts.shopHeaderAnchors do
            local name = opts.shopHeaderAnchors[i]
            if anchors[name] and r.exists(name, { quiet = true }) then
                return true
            end
        end
        return false
    end
    return nav.isAllianceShopScreen(r, anchors)
end

-- Checks if any Shop Purchase Confirm modal (`确定购买`) is currently visible.
function M.isConfirmModalOpen(r, anchors, opts)
    if not anchors then
        return false, nil
    end
    opts = opts or {}
    local list = opts.confirmHeaderAnchors or DEFAULT_CONFIRM_HEADER_ANCHORS
    for i = 1, #list do
        local name = list[i]
        if anchors[name] and r.exists(name, { quiet = true }) then
            return true, name
        end
    end
    return false, nil
end

-- P0 Fail-Closed Currency / Spend Hazard Detector.
function M.isCurrencyHazardPresent(r, anchors, opts)
    if not anchors then
        return false, nil
    end
    opts = opts or {}
    local list = opts.currencyHazardAnchors or DEFAULT_CURRENCY_HAZARD_ANCHORS
    local isWhitelistedAllianceCoinConfirm = nil
    for i = 1, #list do
        local name = list[i]
        if anchors[name] and r.exists(name, { quiet = true }) then
            -- Wave 56.92 (ISS-542a9079 / mumu2_052014 720p): Alliance Shop confirm modal's yellow coin buy button
            -- shares `0xFFB80F`/`0xFFB80E` with `btn_diamond_instant_yellow`. When BOTH `alliance_shop_confirm_header`
            -- AND positive silver-blue coin whitelist `btn_alliance_shop_buy_coin` match (NEVER diamonds/cash!),
            -- defer to `verifySlotCurrency` + `r.canSpend("currency.alliance_coin")` fail-closed!
            if name == "btn_diamond_instant_yellow" then
                if isWhitelistedAllianceCoinConfirm == nil then
                    isWhitelistedAllianceCoinConfirm = (anchors.alliance_shop_confirm_header
                        and anchors.btn_alliance_shop_buy_coin
                        and r.exists("alliance_shop_confirm_header", { quiet = true })
                        and r.exists("btn_alliance_shop_buy_coin", { quiet = true })) == true
                end
                if not isWhitelistedAllianceCoinConfirm then
                    return true, name
                end
            else
                return true, name
            end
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

local function isSafeShopPoint(r, tx, ty, opts)
    opts = opts or {}
    local sx, sy = r.getScale()
    sx = sx or 1.0
    sy = sy or 1.0
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)

    -- Hard P0 guard: NEVER touch the top-right currency `+` buy/top-up corner (`x >= 1270, y <= 240` @ 1440w).
    if tx >= (1270 * sx) and ty <= (240 * sy) then
        return false, "top_right_currency_plus_zone"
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

local function captureBeforeCommit(r, tag, anchorName, tx, ty, extra)
    if type(r.captureEvidence) ~= "function" then
        return
    end
    local shouldCapture = (type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
        or (type(r.isDryCommit) == "function" and r.isDryCommit())
    if shouldCapture then
        local payload = {
            anchor = anchorName or "",
            x = tx or 0,
            y = ty or 0,
        }
        if type(extra) == "table" then
            for k, v in pairs(extra) do
                if payload[k] == nil then
                    payload[k] = v
                end
            end
        end
        r.captureEvidence(tag or "shop_before_commit", payload)
    end
end

-- Strict Positive Currency Whitelist Verification (FAIL-CLOSED).
-- Returns: buyAnchor, tx, ty, px, py (or nil, errReason, errDetail when blocked / unverified!).
function M.verifySlotCurrency(r, anchors, opts)
    opts = opts or {}
    local hazardHit, hazardName = M.isCurrencyHazardPresent(r, anchors, opts)
    if hazardHit then
        return nil, "currency_hazard_present", hazardName
    end

    if opts.requireConfirmHeader ~= false then
        local hasConfirm = M.isConfirmModalOpen(r, anchors, opts)
        if not hasConfirm then
            return nil, "confirm_header_missing", nil
        end
    end

    local buyAnchors = opts.buyAnchors or DEFAULT_WHITELIST_BUY_ANCHORS
    for i = 1, #buyAnchors do
        local anchorName = buyAnchors[i]
        local spec = anchors and anchors[anchorName]
        if spec then
            local px, py, m = r.find(anchorName, { quiet = true })
            if px then
                local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                local tx, ty = px + ox * sx, py + oy * sy
                local safeOk, unsafeReason = isSafeShopPoint(r, tx, ty, opts)
                if not safeOk then
                    return nil, unsafeReason, anchorName
                end
                return anchorName, tx, ty, px, py
            end
        end
    end

    return nil, "unverified_currency_fail_closed", nil
end

-- Generic 0-Diamond Free Refresh Primitive (FAIL-CLOSED).
-- Requires explicit lossless `opts.freeRefreshAnchors` whitelist + 0 currency hazards + `{ commit = true }`!
-- Returns: "dry_commit" | "refreshed" | "hazard_blocked" | "none", detail.
function M.tryFreeRefresh(r, anchors, state, opts)
    state = state or {}
    opts = opts or {}
    local refreshAnchors = opts.freeRefreshAnchors
    if type(refreshAnchors) ~= "table" or #refreshAnchors == 0 then
        return "none", nil
    end
    local maxFreeRefreshes = tonumber(opts.maxFreeRefreshes) or 1
    state.freeRefreshes = state.freeRefreshes or 0
    if state.freeRefreshes >= maxFreeRefreshes then
        return "none", "refresh_cap"
    end

    local hazardHit, hazardName = M.isCurrencyHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("shop_hazard_blocked", { phase = "free_refresh", hazard = hazardName })
        return "hazard_blocked", hazardName
    end

    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "shop")

    for i = 1, #refreshAnchors do
        local anchorName = refreshAnchors[i]
        local spec = anchors and anchors[anchorName]
        if spec then
            local px, py, m = r.find(anchorName, { quiet = true })
            if px then
                local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                local tx, ty = px + ox * sx, py + oy * sy
                local safeOk, unsafeReason = isSafeShopPoint(r, tx, ty, opts)
                if not safeOk then
                    r.trace("shop_hazard_blocked", { phase = "free_refresh", reason = unsafeReason, anchor = anchorName })
                    return "hazard_blocked", unsafeReason
                end
                captureBeforeCommit(r, "shop_before_free_refresh", anchorName, math.floor(tx + 0.5), math.floor(ty + 0.5))
                local ok, tag = r.tap(tx, ty, {
                    raw = true,
                    commit = commitFlag,
                    anchor = anchorName,
                    label = labelPrefix .. "_free_refresh_" .. anchorName,
                    afterMs = delayMs + 700,
                })
                if ok then
                    r.resetStagnation()
                    if tag == "dry_commit" then
                        r.trace("shop_free_refresh_dry_commit", { anchor = anchorName })
                        return "dry_commit", anchorName
                    end
                    state.freeRefreshes = state.freeRefreshes + 1
                    r.trace("shop_free_refreshed", { anchor = anchorName, count = state.freeRefreshes })
                    return "refreshed", anchorName
                end
            end
        end
    end

    return "none", nil
end

local function closeConfirmModal(r, anchors, delayMs)
    if anchors.modal_close_x_mid and r.tapAnchor("modal_close_x_mid", { quiet = true, afterMs = delayMs + 400 }) then
        return true
    end
    if anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delayMs + 400 }) then
        return true
    end
    if anchors.chapter_dialog_close and not nav.isOnCityOrWorldHud(r, anchors)
        and r.tapAnchor("chapter_dialog_close", { quiet = true, afterMs = delayMs + 400 }) then
        return true
    end
    return false
end

-- Executes one bounded currency-safe Shop step (insufficient-token dismissal, confirm-modal positive currency
-- verification & `{ commit = true }` buy, whitelisted shelf item selection, optional secondary tab switch,
-- optional 0-diamond free refresh, and semantic completion with persistence).
-- Returns: status ("dry_commit" | "bought" | "selected_item" | "tab_switched" | "refreshed" | "confirm_closed"
--                  | "shop_insufficient_tokens" | "shop_hazard_blocked" | "shop_daily_done" | "shop_empty" | "waiting"), detail.
function M.stepBuy(r, anchors, navMod, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local navLib = navMod or nav
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local maxBuys = tonumber(opts.maxBuys) or 3
    local labelPrefix = tostring(opts.labelPrefix or "shop")
    local itemAnchors = opts.itemAnchors or DEFAULT_SHOP_ITEM_ANCHORS
    local secondaryTabAnchor = opts.secondaryTabAnchor
    if secondaryTabAnchor == nil and opts.allowSecondaryTab ~= false then
        secondaryTabAnchor = "alliance_shop_tab_weekly_inactive"
    end

    state.bought = state.bought or 0
    state.itemIdx = state.itemIdx or 1
    state.confirmTries = state.confirmTries or 0
    state.selectCounts = type(state.selectCounts) == "table" and state.selectCounts or {}
    state.secondaryTabChecked = state.secondaryTabChecked == true
    state.opened = state.opened == true
    state.insufficientTokens = state.insufficientTokens == true

    -- 0. Hard P0 Currency / Spend Hazard Shield (FAIL-CLOSED!)
    local hazardHit, hazardName = M.isCurrencyHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("shop_hazard_blocked", { hazard = hazardName, bought = state.bought })
        return "shop_hazard_blocked", hazardName
    end

    -- 1. Insufficient Tokens (`获取更多` modal popped inside Shop): close cleanly & roll back speculative count!
    if state.opened and anchors.modal_get_more_header
        and r.exists("modal_get_more_header", { quiet = true }) then
        if state.confirmTries > 0 and state.bought > 0 then
            state.bought = state.bought - 1
            if summary and (summary.allianceShopBought or 0) > 0 then
                summary.allianceShopBought = summary.allianceShopBought - 1
            end
        end
        state.confirmTries = 1
        state.insufficientTokens = true
        if anchors.modal_get_more_close_x
            and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delayMs + 400 }) then
            r.resetStagnation()
            r.trace("shop_insufficient_tokens", {
                bought = state.bought,
                idx = state.itemIdx,
                secondaryTab = state.secondaryTabChecked,
            })
            return "shop_insufficient_tokens", "modal_get_more_close_x"
        end
        r.key("back", { afterMs = delayMs + 400 })
        r.trace("shop_insufficient_tokens", { bought = state.bought, via = "key_back" })
        return "shop_insufficient_tokens", "key_back"
    end

    -- 2. Confirm Purchase Modal (`确定购买`): STRICT POSITIVE CURRENCY WHITELIST VERIFICATION + Wave 46 `rt.commitSpend`!
    local hasConfirm, confirmHeader = M.isConfirmModalOpen(r, anchors, opts)
    if hasConfirm then
        state.opened = true
        if state.confirmTries < 1 and state.bought < maxBuys and not state.insufficientTokens then
            local buyAnchor, tx, ty, px, py = M.verifySlotCurrency(r, anchors, opts)
            if buyAnchor then
                local currencyNodeId, itemEdgeId, spendCtx = resolveShopSpendPolicy(state.lastItemKey, opts)
                local canBuy, denyReason, denyMeta = r.canSpend(currencyNodeId, {
                    edgeId = itemEdgeId,
                    context = spendCtx,
                })
                if not canBuy then
                    r.trace("economy_spend_blocked", {
                        item = currencyNodeId,
                        edge = itemEdgeId or "",
                        reason = denyReason or "policy_denied",
                        hardForbidden = (denyMeta and denyMeta.hardForbidden == true) or false,
                        context = spendCtx,
                        anchor = buyAnchor,
                    })
                    r.trace("shop_policy_denied", {
                        item = state.lastItemKey or "",
                        currency = currencyNodeId,
                        edge = itemEdgeId or "",
                        reason = denyReason or "policy_denied",
                    })
                    state.confirmTries = 0
                    state.itemIdx = state.itemIdx + 1
                    closeConfirmModal(r, anchors, delayMs)
                    return "confirm_closed", "policy_denied"
                end
                captureBeforeCommit(r, "shop_before_commit", buyAnchor, math.floor(tx + 0.5), math.floor(ty + 0.5), {
                    item = state.lastItemKey or "",
                    confirmHeader = confirmHeader or "",
                })
                local ok, tag
                if commitFlag then
                    ok, tag = r.commitSpend(currencyNodeId, buyAnchor, {
                        edgeId = itemEdgeId,
                        context = spendCtx,
                        quiet = true,
                        anchor = buyAnchor,
                        label = labelPrefix .. "_" .. buyAnchor,
                        afterMs = delayMs + 750,
                    })
                else
                    ok, tag = r.tap(tx, ty, {
                        raw = true,
                        commit = false,
                        anchor = buyAnchor,
                        label = labelPrefix .. "_" .. buyAnchor,
                        afterMs = delayMs + 750,
                    })
                end
                if ok then
                    if tracker and type(tracker.recordTap) == "function" then
                        tracker.recordTap(buyAnchor, px, py)
                    end
                    r.resetStagnation()
                    if tag == "dry_commit" then
                        r.trace("shop_dry_commit", {
                            anchor = buyAnchor,
                            item = state.lastItemKey or "",
                            currency = currencyNodeId,
                            edge = itemEdgeId or "",
                            x = math.floor(tx + 0.5),
                            y = math.floor(ty + 0.5),
                        })
                        return "dry_commit", buyAnchor
                    end
                    state.confirmTries = state.confirmTries + 1
                    state.bought = state.bought + 1
                    if state.lastItemKey then
                        state.selectCounts[state.lastItemKey] = 0
                    end
                    if tracker then
                        tracker.speedupsExhausted = false
                        tracker.newSpeedupsHarvested = true
                    end
                    if summary then
                        summary.allianceShopBought = (summary.allianceShopBought or 0) + 1
                    end
                    r.trace("shop_bought_whitelisted", {
                        anchor = buyAnchor,
                        count = state.bought,
                        item = state.lastItemKey or "",
                        currency = currencyNodeId,
                        edge = itemEdgeId or "",
                        secondaryTab = state.secondaryTabChecked,
                    })
                    return "bought", buyAnchor
                elseif commitFlag and tag and tag ~= "anchor_not_found" then
                    r.trace("shop_policy_denied", {
                        item = state.lastItemKey or "",
                        currency = currencyNodeId,
                        edge = itemEdgeId or "",
                        reason = tag,
                    })
                    state.confirmTries = 0
                    state.itemIdx = state.itemIdx + 1
                    closeConfirmModal(r, anchors, delayMs)
                    return "confirm_closed", "policy_denied"
                end
            else
                -- FAIL-CLOSED: Unrecognized / non-whitelisted currency -> NEVER tap buy! Close modal & skip!
                local errReason = tx
                r.trace("shop_hazard_blocked", {
                    reason = errReason or "unverified_currency_fail_closed",
                    item = state.lastItemKey or "",
                })
                state.confirmTries = 0
                state.itemIdx = state.itemIdx + 1
                closeConfirmModal(r, anchors, delayMs)
                return "shop_hazard_blocked", errReason or "unverified_currency_fail_closed"
            end
        end

        -- Confirm modal remained open (red insufficient-coin price / cap reached) -> close cleanly & advance!
        state.confirmTries = 0
        state.itemIdx = state.itemIdx + 1
        if closeConfirmModal(r, anchors, delayMs) then
            r.trace("shop_confirm_closed", {
                bought = state.bought,
                nextIdx = state.itemIdx,
                insufficientTokens = state.insufficientTokens,
                secondaryTab = state.secondaryTabChecked,
            })
            return "confirm_closed", state.insufficientTokens and "insufficient_tokens" or "next_item"
        end
        return "waiting", "confirm_close_wait"
    end

    -- 3. Shop Shelf Scan: select whitelisted item cards (opens confirm modal for currency verification!)
    if M.isShopScreen(r, anchors, opts) then
        state.opened = true
        state.confirmTries = 0
        if not state.insufficientTokens then
            while state.bought < maxBuys and state.itemIdx <= #itemAnchors do
                local itemKey = itemAnchors[state.itemIdx]
                local shouldSkip = (type(opts.skipItemFn) == "function" and opts.skipItemFn(itemKey, state))
                local currencyNodeId, itemEdgeId, spendCtx = resolveShopSpendPolicy(itemKey, opts)
                local policyOk, policyReason, policyMeta = true, nil, nil
                if not shouldSkip then
                    policyOk, policyReason, policyMeta = r.canSpend(currencyNodeId, {
                        edgeId = itemEdgeId,
                        context = spendCtx,
                    })
                end
                if shouldSkip then
                    state.itemIdx = state.itemIdx + 1
                elseif not policyOk then
                    r.trace("economy_spend_blocked", {
                        item = currencyNodeId,
                        edge = itemEdgeId or "",
                        reason = policyReason or "policy_denied",
                        hardForbidden = (policyMeta and policyMeta.hardForbidden == true) or false,
                        context = spendCtx,
                        anchor = itemKey,
                    })
                    r.trace("shop_policy_skipped", {
                        item = itemKey,
                        currency = currencyNodeId,
                        edge = itemEdgeId or "",
                        reason = policyReason or "policy_denied",
                    })
                    state.itemIdx = state.itemIdx + 1
                elseif anchors[itemKey] then
                    -- Wave 56.92 (ISS-542a9079 / mumu2 period-2 loop fix): Never re-select the exact same shelf card
                    -- after its confirm modal was externally dismissed by a global interrupt (e.g. diamond/X shield)!
                    if (state.selectCounts[itemKey] or 0) >= 1 then
                        r.trace("shop_item_dismissed_skip", {
                            item = itemKey,
                            tries = state.selectCounts[itemKey],
                            secondaryTab = state.secondaryTabChecked,
                        })
                        state.itemIdx = state.itemIdx + 1
                    else
                        local px, py, m = r.find(itemKey, { quiet = true })
                        if px then
                            local spec = anchors[itemKey]
                            local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                            local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                            local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                            local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                            local tx, ty = px + ox * sx, py + oy * sy
                            local safeOk, unsafeReason = isSafeShopPoint(r, tx, ty, opts)
                            if not safeOk then
                                r.trace("shop_hazard_blocked", { reason = unsafeReason, item = itemKey })
                                state.itemIdx = state.itemIdx + 1
                            else
                                state.lastItemKey = itemKey
                                state.selectCounts[itemKey] = (state.selectCounts[itemKey] or 0) + 1
                                r.tap(tx, ty, {
                                    raw = true,
                                    anchor = itemKey,
                                    label = labelPrefix .. "_select_" .. itemKey,
                                    afterMs = delayMs + 650,
                                })
                                r.resetStagnation()
                                r.trace("shop_select_item", {
                                    item = itemKey,
                                    bought = state.bought,
                                    secondaryTab = state.secondaryTabChecked,
                                })
                                return "selected_item", itemKey
                            end
                        else
                            state.itemIdx = state.itemIdx + 1
                        end
                    end
                else
                    state.itemIdx = state.itemIdx + 1
                end
            end

            -- 4. Switch to secondary tab (e.g. `本周` Weekly `-40%` shop) once if not yet checked
            if not state.secondaryTabChecked and state.bought < maxBuys
                and secondaryTabAnchor and anchors[secondaryTabAnchor]
                and r.tapAnchor(secondaryTabAnchor, { quiet = true, afterMs = delayMs + 650 }) then
                state.secondaryTabChecked = true
                state.itemIdx = 1
                state.selectCounts = {}
                r.resetStagnation()
                r.trace("shop_switch_tab", { tab = secondaryTabAnchor, boughtSoFar = state.bought })
                return "tab_switched", secondaryTabAnchor
            end

            -- 5. Optional 0-Diamond Free Refresh hook (only fires if caller supplied verified freeRefreshAnchors!)
            local refStatus, refDetail = M.tryFreeRefresh(r, anchors, state, opts)
            if refStatus == "dry_commit" or refStatus == "refreshed" then
                if refStatus == "refreshed" then
                    state.itemIdx = 1
                    state.selectCounts = {}
                end
                return refStatus, refDetail
            elseif refStatus == "hazard_blocked" then
                return "shop_hazard_blocked", refDetail
            end
        end

        -- 6. Shop scan finished cleanly -> persist cooldown timestamp & return semantic status!
        if state.bought > 0 then
            if type(r.persistSet) == "function" then
                r.persistSet("shop_last_done_ts", os.time())
            end
            return "shop_daily_done", "bought_complete"
        end
        if type(r.persistSet) == "function" then
            r.persistSet("shop_last_empty_ts", os.time())
        end
        return "shop_empty", state.insufficientTokens and "insufficient_tokens" or "no_whitelisted_items"
    end

    if navLib.isInCity(r, anchors) then
        return state.bought > 0 and "shop_daily_done" or "shop_empty", "returned_to_city"
    end

    return "waiting", "shop_not_visible"
end

-- Exits Shop modals, Shop shelf, and Alliance Hub cleanly back toward City HUD (preserves ISS-b9e30fc3 720p escalation!).
function M.exitShop(r, anchors, navMod, tracker, opts)
    opts = opts or {}
    local navLib = navMod or nav
    local delayMs = (tracker and tracker.actionDelayMs) or tonumber(opts.delayMs) or 650

    if navLib.isInCity(r, anchors) and not navLib.isQuickQueueOpen(r, anchors) then
        return true, "city_hud"
    end

    if anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }) then
        if anchors.modal_get_more_close_x
            and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delayMs + 400 }) then
            return false, "close_get_more"
        end
    end

    if select(1, M.isConfirmModalOpen(r, anchors, opts)) then
        if closeConfirmModal(r, anchors, delayMs) then
            return false, "close_confirm_modal"
        end
    end

    if not navLib.isOnCityOrWorldHud(r, anchors)
        and not (anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }))
        and not (anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
        and anchors.modal_alliance_switch_close_x
        and navLib.dismissModalCloseX(r, tracker, anchors, "modal_alliance_switch_close_x", {
            reason = "exit_shop_dismiss_alliance_switch",
            afterMs = delayMs + 750,
        }) then
        return false, "close_alliance_switch"
    end

    if anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }) then
        if navLib.tapBackArrowOrKey(r, tracker, anchors, {
            reason = "exit_shop_back_arrow",
            verifiedBackArrow = true,
        }) then
            return false, "back_arrow"
        end
    end

    if navLib.tryBackOrClose(r, tracker, { anchors = anchors }) then
        return false, "try_back_or_close"
    end

    r.sleep(math.min(delayMs, 400))
    return false, "waiting"
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "shop"` or `"shared_shop"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` -> confirm clean City HUD or `HOMING_FAILED`)
--   Phase 1: `shop_solo_enter` (City HUD -> Alliance Hub -> Alliance Shop; handles Switch-Alliance modal & no_alliance backoff!)
--   Phase 2: `shop_solo_act` (`M.stepBuy(..., { commit = true, maxBuys = 1 })`)
--   Phase 3: `shop_homing_exit` (mandatory Post-Homing back to clean City HUD -> `SUCC_EXIT (shop_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10

    local sHoming = "homing_to_city"
    local sEnter = "shop_solo_enter"
    local sAct = "shop_solo_act"
    local sExit = "shop_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        enterTries = 0,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
        shop = {
            opened = false,
            bought = 0,
            itemIdx = 1,
            confirmTries = 0,
            secondaryTabChecked = false,
            insufficientTokens = false,
            freeRefreshes = 0,
            lastItemKey = nil,
        },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.enterTries = 0
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
        st.shop.opened = false
        st.shop.bought = 0
        st.shop.itemIdx = 1
        st.shop.confirmTries = 0
        st.shop.secondaryTabChecked = false
        st.shop.insufficientTokens = false
        st.shop.freeRefreshes = 0
        st.shop.lastItemKey = nil
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps, with arrowless splash key:back fallback!).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.enterTries = 0
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("shop_pre_homing_city", { phase = "phase0" })
            end
            r.trace("shop_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("shop_homing_failed", { steps = st.homingSteps })
            r.fail("HOMING_FAILED")
            return
        end

        local _, exitTag = M.exitShop(r, anchors, nav, tracker, { delayMs = delay })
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

    -- Phase 1: Entry Driver -> City HUD -> Alliance Hub -> Alliance Shop (handles Switch-Alliance modal & no_alliance cleanly!).
    rt.state(sEnter, function(r)
        tracker.inAllianceFlow = true

        if M.isShopScreen(r, anchors, opts) or select(1, M.isConfirmModalOpen(r, anchors, opts)) then
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("shop_screen_entered", {})
            end
            return sAct
        end

        -- Intercept Switch-Alliance `温馨提示` modal via `×` (NEVER green `加入`!), strictly OFF City/World HUD!
        if not nav.isOnCityOrWorldHud(r, anchors)
            and not (anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }))
            and not (anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
            and anchors.modal_alliance_switch_close_x
            and nav.dismissModalCloseX(r, tracker, anchors, "modal_alliance_switch_close_x", {
                reason = "shop_solo_dismiss_alliance_switch",
                afterMs = delay + 750,
            }) then
            st.waitTicks = 0
            return
        end

        -- Account not in an alliance -> graceful backoff without joining or spending!
        if (anchors.alliance_join_screen_marker and r.exists("alliance_join_screen_marker", { quiet = true }))
            or (anchors.modal_alliance_welcome_banner and r.exists("modal_alliance_welcome_banner", { quiet = true })) then
            st.outcome = "no_alliance"
            if type(r.persistSet) == "function" then
                r.persistSet("shop_solo_no_alliance_ts", os.time())
            end
            r.trace("shop_locked", { reason = "no_alliance" })
            st.exitSteps = 0
            return sExit
        end

        -- On Alliance Hub -> tap Alliance Shop tile (`联盟商店`)
        if anchors.btn_alliance_shop_tile
            and r.tapAnchor("btn_alliance_shop_tile", { quiet = true, afterMs = delay + 750 }) then
            st.waitTicks = 0
            r.resetStagnation()
            r.trace("shop_enter_open_alliance_shop", {})
            return sAct
        end

        -- On City HUD -> open Alliance Hub (`hud_btn_alliance`)
        if nav.isInCity(r, anchors) then
            if st.enterTries >= 2 then
                st.outcome = "shop_locked"
                if type(r.persistSet) == "function" then
                    r.persistSet("shop_solo_locked_ts", os.time())
                end
                r.trace("shop_locked", { reason = "alliance_entry_unavailable" })
                st.exitSteps = 0
                return sExit
            end
            if anchors.hud_btn_alliance
                and r.tapAnchor("hud_btn_alliance", { quiet = true, afterMs = delay + 850 }) then
                st.enterTries = st.enterTries + 1
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("shop_enter_open_alliance_hub", {})
                return
            end
            st.outcome = "shop_locked"
            r.trace("shop_locked", { reason = "no_alliance_hud_btn" })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "shop_locked"
            r.trace("shop_locked", { reason = "entry_wait_timeout" })
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 2: Currency-Safe Shop Execution (`commit = true`, `maxBuys = 1` for solo safety!).
    rt.state(sAct, function(r)
        tracker.inAllianceFlow = true

        local status, detail = M.stepBuy(r, anchors, nav, tracker, st.shop, {
            commit = true,
            maxBuys = tonumber(opts.maxShopBuys) or 1,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
            freeRefreshAnchors = opts.freeRefreshAnchors,
            labelPrefix = "shop_solo",
        })

        if status == "dry_commit" or status == "bought" or status == "shop_hazard_blocked"
            or status == "shop_daily_done" or status == "shop_empty" then
            st.outcome = status
            r.trace("shop_solo_act_finish", { outcome = status, detail = detail, bought = st.shop.bought })
            st.exitSteps = 0
            return sExit
        end

        if status == "shop_insufficient_tokens" then
            st.outcome = "shop_insufficient_tokens"
            st.exitSteps = 0
            return sExit
        end

        if status == "selected_item" or status == "tab_switched" or status == "refreshed" or status == "confirm_closed" then
            st.waitTicks = 0
            return
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = st.shop.bought > 0 and "shop_daily_done" or "shop_empty"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> close modals + exit Alliance Shop + exit Alliance Hub -> confirm clean City HUD!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            local boughtCount = st.shop.bought
            tracker.inAllianceFlow = false
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("shop_post_homing_city", { outcome = finalOutcome, bought = boughtCount })
            end
            r.trace("shop_solo_done", { outcome = finalOutcome, bought = boughtCount })
            resetSoloState()
            r.succeed("shop_solo_complete")
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            tracker.inAllianceFlow = false
            r.trace("shop_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        local _, exitTag = M.exitShop(r, anchors, nav, tracker, { delayMs = delay })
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
