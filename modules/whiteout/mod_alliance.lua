-- whiteout/mod_alliance.lua
-- M_alliance: Standalone Alliance Center, Territory Warehouse, Shop (S10_shop) & Unallied Auto-Apply (`ISS-3cedd887`, Wave 56.50 / Ops Wave 15).
-- P0 ZERO-SPEND IRON LAW (NON-NEGOTIABLE):
--   1. Alliance Tech: strictly taps RIGHT BLUE resource donation (`btn_alliance_tech_donate_blue`) ONLY — NEVER left yellow diamond donate!
--   2. Alliance Shop: delegates strictly to `shared_shop.lua` (`S10_shop`) silver-blue Alliance Coin whitelist (`btn_alliance_shop_buy_coin`, `{ commit = true }`).
--   3. Territory Warehouse: opens `联盟领地` (`btn_alliance_territory_tile`) -> `查看仓库` (`btn_alliance_territory_warehouse`),
--      claims strictly whitelisted FREE green rewards with `{ commit = true }` + `captureEvidence("alliance_before_warehouse_claim")`,
--      or emits `alliance_warehouse_empty` and persists a 12h (`43200s`) cooldown when read-only/empty!
--   4. Unallied Auto-Apply: taps FREE right-side `加入联盟` (`modal_alliance_welcome_banner`) / green `btn_alliance_join_green` (`{ commit = true }`,
--      emitting `alliance_apply_sent` + `>= 30m` cooldown) — NEVER taps yellow "Create Alliance" (`建立联盟`) diamond spend!
--   5. PR #48 3-Phase Homing Solo Driver (`M.registerSoloTestFlow`) active strictly when `soloModule == "alliance"` or `"mod_alliance"`.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk.

local nav = require("whiteout.common_nav")
local sharedShop = require("whiteout.shared_shop")

local M = {}

local SHOP_SPEEDUP_ITEMS = {
    "alliance_shop_item_5m_build",
    "alliance_shop_item_1h_build",
    "alliance_shop_item_1h_research",
}

local WAREHOUSE_FREE_CLAIM_ANCHORS = {
    "btn_alliance_chest_claim_all_green",
    "btn_alliance_chest_claim_green",
    "btn_event_claim_green",
    "btn_claim_green",
}

local WAREHOUSE_COOLDOWN_SEC = 43200 -- 12h
local APPLY_COOLDOWN_SEC = 1800      -- 30m

local function recordSkip(r, summary, feature, reason)
    if summary and type(summary.skippedFeatures) == "table" then
        summary.skippedFeatures[feature] = reason or "not_unlocked"
    end
    r.trace("feature_skipped", { feature = feature, reason = reason or "not_unlocked" })
end

local function pointToRectDist(px, py, rect)
    local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
    local dx = 0
    if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
    local dy = 0
    if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
    return math.sqrt(dx * dx + dy * dy)
end

local function isSafeAllianceTap(r, tx, ty, opts)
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

local function isOnAllianceHub(r, anchors)
    if not anchors then return false end
    return (anchors.btn_alliance_help_tile and r.exists("btn_alliance_help_tile", { quiet = true }))
        or (anchors.btn_alliance_chest_tile and r.exists("btn_alliance_chest_tile", { quiet = true }))
        or (anchors.btn_alliance_tech_tile and r.exists("btn_alliance_tech_tile", { quiet = true }))
        or (anchors.btn_alliance_shop_tile and r.exists("btn_alliance_shop_tile", { quiet = true }))
        or (anchors.btn_alliance_territory_tile and r.exists("btn_alliance_territory_tile", { quiet = true }))
        or false
end

local function getDevScreenSize()
    if type(getScreenSize) == "function" then
        local ok, w, h = pcall(getScreenSize)
        if ok and type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then
            return w, h
        end
    end
    return 1440, 3200
end

local function getSoloOcrOverride(key)
    local sp = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS.soloOcrValues or nil
    if type(sp) == "table" and sp[key] ~= nil then
        return tonumber(sp[key])
    end
    return nil
end

local function isPolicyCooldownActive(r, moduleKey)
    if not r or type(r.persist) ~= "table" or type(r.persist.get) ~= "function" then
        return false
    end
    local cdUntil = tonumber(r.persist.get("cond_cd:" .. tostring(moduleKey or "")))
    return type(cdUntil) == "number" and os.time() < cdUntil
end

local function isPolicyModuleEnabled(r, moduleKey)
    if type(r.getModulePolicy) == "function" then
        local mp = r.getModulePolicy(moduleKey)
        if type(mp) == "table" and mp.enabled == false then
            return false
        end
    end
    return true
end

local function readStaticParam(r, modKey, paramKey, fallback)
    if r and type(r.getModuleParam) == "function" then
        local val = r.getModuleParam(modKey, paramKey, fallback)
        if val ~= nil then
            return val
        end
    end
    return fallback
end

local function readStaticPolicyCooldown(r, modKey, fallback)
    if r and type(r.getModulePolicy) == "function" then
        local mp = r.getModulePolicy(modKey)
        if type(mp) == "table" and tonumber(mp.cooldownSec) and tonumber(mp.cooldownSec) > 0 then
            return math.floor(tonumber(mp.cooldownSec))
        end
    end
    return fallback
end

-- Wave 56.75 (Ops Wave 40 / ISS-e0b3a299 / hsqsl#75): Unified Territory Warehouse cooldown remaining seconds
-- converging BOTH `cond_cd:alliance.territory_warehouse` AND legacy `alliance_warehouse_ts` so City HUD pre-gating
-- and Alliance Hub subflow checks NEVER disagree!
local function getWarehouseCooldownRemaining(r, cooldownSec)
    local cd = tonumber(cooldownSec) or WAREHOUSE_COOLDOWN_SEC
    local nowTs = os.time()
    local bestRem = 0
    if r and type(r.persist) == "table" and type(r.persist.get) == "function" then
        local condUntil = tonumber(r.persist.get("cond_cd:alliance.territory_warehouse"))
        if type(condUntil) == "number" and condUntil > nowTs then
            bestRem = math.max(bestRem, math.floor(condUntil - nowTs))
        end
    end
    local lastTs = tonumber(nav.persistGet(r, "alliance_warehouse_ts")) or 0
    if lastTs > 0 then
        local legacyUntil = lastTs + cd
        if legacyUntil > nowTs then
            bestRem = math.max(bestRem, math.floor(legacyUntil - nowTs))
        end
    end
    return bestRem
end

local function isWarehouseCooldownReady(r, cooldownSec)
    return getWarehouseCooldownRemaining(r, cooldownSec) <= 0
end

-- Wave 56.72 (Ops Wave 37 / ISS-969a447f): Calibrated cross-resolution OCR region for the red donation count badge
-- on `btn_alliance_tech_tile` (verified via `ocr_probe` on `1440x2560`, `720x1280`, and `1440x3200`).
-- Anchoring relative to matched `(px, py)` of `btn_alliance_tech_tile` removes the 138px notch Y-offset cleanly.
local function computeTechBadgeOcrSpec(r, anchors)
    local devW, devH = getDevScreenSize()
    if anchors and anchors.btn_alliance_tech_tile then
        local px, py, m = r.find("btn_alliance_tech_tile", { quiet = true })
        if px then
            local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
            local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
            return {
                region = {
                    math.max(0, math.floor(px + 529 * sx + 0.5)),
                    math.max(0, math.floor(py - 116 * sy + 0.5)),
                    math.min(devW - 1, math.floor(px + 620 * sx + 0.5)),
                    math.min(devH - 1, math.floor(py - 50 * sy + 0.5)),
                },
                capture = { devW, devH },
                attach = "top_right",
                mode = "number",
                polarity = "white_on_red",
                whitelist = "0123456789",
            }
        end
    end
    return {
        region = { 1315, 1748, 1406, 1814 },
        capture = { 1440, 2560 },
        attach = "top_right",
        mode = "number",
        polarity = "white_on_red",
        whitelist = "0123456789",
    }
end

-- Calibrated cross-resolution OCR region for `次数：X/25` strictly above `btn_alliance_tech_donate_blue`
-- (verified on `phone` `1440x3200` `5/25` and `mumu1` `1440x2560` `25/25` regardless of modal height).
local function computeTechModalRatioOcrSpec(r, px, py, m)
    local devW, devH = getDevScreenSize()
    local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
    local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
    return {
        region = {
            math.max(0, math.floor(px + 60 * sx + 0.5)),
            math.max(0, math.floor(py - 125 * sy + 0.5)),
            math.min(devW - 1, math.floor(px + 225 * sx + 0.5)),
            math.min(devH - 1, math.floor(py - 65 * sy + 0.5)),
        },
        capture = { devW, devH },
        attach = "center",
        mode = "ratio",
        polarity = "dark_on_light",
        whitelist = "0123456789/",
    }
end

local function shouldSkipAllianceShopWhenCurrencyDenied(r)
    return readStaticParam(r, "alliance.shop", "skipWhenCurrencyDenied", true) ~= false
end

local function isAllianceShopEconomyAllowed(r)
    if not shouldSkipAllianceShopWhenCurrencyDenied(r) then
        return true
    end
    if not r or type(r.canSpend) ~= "function" then
        return true
    end
    local ok = r.canSpend("currency.alliance_coin", {
        context = "alliance_shop_gate",
        allowWhenUnconfigured = true,
    })
    return ok == true
end

-- Wave 56.72 (Ops Wave 37 / ISS-c2a8e912) + Wave 56.75 (Ops Wave 40 / ISS-e0b3a299 / hsqsl#75) + Wave 56.94 (Ops Wave 59):
-- Top-level City HUD pre-entry gate:
--   1. Strictly respects `alliance_pipeline` policy disable & active `gated_standby` (`1800s`) cooldown!
--   2. Enters Alliance Hub ONLY when City HUD Alliance button has an active red dot (`signal_hud_alliance_red`)
--      AND a red-dot subflow (`chest`/`help`/`tech`) is due, OR when a genuinely spendable scheduled subflow
--      (`alliance.shop` ONLY when `r.canSpend("currency.alliance_coin")` is allowed, `alliance.territory_warehouse`,
--      or `alliance.tech_donate` after its refill cooldown has elapsed) is due!
--   3. NEVER probes Alliance Hub with no red dot when `currency.alliance_coin` is policy-denied!
function M.hasAnyDueSubflow(r, anchors)
    if not isPolicyModuleEnabled(r, "alliance_pipeline") then
        return false, "disabled_by_policy"
    end
    if isPolicyCooldownActive(r, "alliance_pipeline") then
        return false, "pipeline_cooldown_active"
    end

    local hasHudRed = anchors and anchors.signal_hud_alliance_red
        and r.exists("signal_hud_alliance_red", { quiet = true }) or false
    -- Wave 56.118 (Ops Wave 83 / mumu2:ISS-179dad76): The floating green Alliance Help handshake bubble
    -- (`btn_city_embassy_help_bubble`, e.g. `12` helps waiting) + chest icon frequently overlaps and physically
    -- occludes `signal_hud_alliance_red` on `720x1280` City HUD; treat it as an equivalent hot City HUD signal!
    local hasHelpBubble = anchors and anchors.btn_city_embassy_help_bubble
        and r.exists("btn_city_embassy_help_bubble", { quiet = true }) or false

    local chestDue = isPolicyModuleEnabled(r, "alliance.chest") and not isPolicyCooldownActive(r, "alliance.chest")
    local helpDue = isPolicyModuleEnabled(r, "alliance.help") and not isPolicyCooldownActive(r, "alliance.help")
    local techDue = isPolicyModuleEnabled(r, "alliance.tech_donate") and not isPolicyCooldownActive(r, "alliance.tech_donate")
    local whHours = tonumber(readStaticParam(r, "alliance.territory_warehouse", "warehouseCooldownHours", 12)) or 12
    local whCooldownSec = math.max(3600, math.floor(whHours * 3600))
    local whDue = isPolicyModuleEnabled(r, "alliance.territory_warehouse")
        and isWarehouseCooldownReady(r, whCooldownSec)
    local shopDue = isPolicyModuleEnabled(r, "alliance.shop")
        and isAllianceShopEconomyAllowed(r)
        and not isPolicyCooldownActive(r, "alliance.shop")

    if hasHudRed and (chestDue or helpDue or techDue) then
        return true, "hud_red_badge"
    end
    if hasHelpBubble and (helpDue or chestDue or techDue) then
        return true, "hud_help_bubble"
    end
    if shopDue then
        return true, "shop_window_due"
    end
    if whDue then
        return true, "warehouse_window_due"
    end
    if techDue then
        return true, "tech_window_due"
    end
    return false, "no_red_dot_or_scheduled_due"
end

function M.isTerritoryScreen(r, anchors)
    if not anchors or not anchors.alliance_territory_screen_marker then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return r.exists("alliance_territory_screen_marker", { quiet = true })
end

function M.isWarehouseModalOpen(r, anchors)
    if not anchors or not anchors.alliance_warehouse_modal_marker then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return r.exists("alliance_warehouse_modal_marker", { quiet = true })
end

-- Wave 56.99 (Ops Wave 64 / ISS-ce9996de #141): Non-deadlocking cross-res `联盟仓库` modal dismiss helper!
-- On 16:9 / 720x1280, the tall `联盟仓库` modal close `X` sits at `y≈155-161` (above `modal_upgrade_close_x`'s
-- strictRegion `[195..365]` at 720p), while `modal_get_more_close_x` & `mobilization_milestone_modal_close_x`
-- match both 720p (`(661,171)`) and 20:9 (`(1323,731)`) at `score=1.0`. NEVER ignore a missed `tapAnchor`!
function M.dismissWarehouseModal(r, anchors, tracker, delayMs, opts)
    opts = opts or {}
    local afterMs = (tonumber(delayMs) or (tracker and tracker.actionDelayMs) or 650) + 400
    if not opts.forceKeyBack then
        for _, closeAnchor in ipairs({
            "modal_get_more_close_x",
            "mobilization_milestone_modal_close_x",
            "modal_upgrade_close_x",
        }) do
            if anchors and anchors[closeAnchor]
                and r.tapAnchor(closeAnchor, { quiet = true, afterMs = afterMs }) then
                r.resetStagnation()
                return true, closeAnchor
            end
        end
        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            r.resetStagnation()
            r.trace("alliance_warehouse_close_fallback", {
                via = "try_back_or_close",
                tries = opts.tries or 1,
            })
            return true, "try_back_or_close"
        end
    end
    r.key("back", { afterMs = afterMs + 50 })
    r.resetStagnation()
    r.trace("alliance_warehouse_close_fallback", {
        via = opts.forceKeyBack and "key_back_retry" or "key_back",
        tries = opts.tries or 1,
    })
    return true, "key_back"
end

local function isApplyCooldownReady(r)
    local lastTs = tonumber(nav.persistGet(r, "alliance_apply_ts")) or 0
    return (os.time() - lastTs) >= APPLY_COOLDOWN_SEC
end

-- Executes one bounded Territory Warehouse claim/inspect step (`commit = true`!).
-- Returns: status ("dry_commit" | "claimed" | "opened_warehouse" | "empty" | "hazard_blocked" | "waiting"), detail.
function M.stepTerritoryWarehouse(r, anchors, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "alliance_wh")

    local hazardHit, hazardName = sharedShop.isCurrencyHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("alliance_hazard_blocked", { phase = "territory_warehouse", hazard = hazardName })
        return "hazard_blocked", hazardName
    end

    -- 1. Inside `联盟仓库` popup (or Territory screen with an explicit free green claim button)
    local inWarehouse = M.isWarehouseModalOpen(r, anchors)
    local onTerritory = M.isTerritoryScreen(r, anchors)
    if inWarehouse or (onTerritory and state.warehouseOpened) then
        local claimAnchors = opts.warehouseClaimAnchors or WAREHOUSE_FREE_CLAIM_ANCHORS
        for i = 1, #claimAnchors do
            local name = claimAnchors[i]
            local spec = anchors and anchors[name]
            if spec then
                local px, py, m = r.find(name, { quiet = true })
                if px then
                    local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                    local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                    local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                    local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                    local tx, ty = px + ox * sx, py + oy * sy
                    local safeOk, unsafeReason = isSafeAllianceTap(r, tx, ty, opts)
                    if not safeOk then
                        r.trace("alliance_hazard_blocked", { phase = "warehouse_claim", reason = unsafeReason, anchor = name })
                        return "hazard_blocked", unsafeReason
                    end
                    if type(r.captureEvidence) == "function"
                        and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                            or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                        r.captureEvidence("alliance_before_warehouse_claim", {
                            anchor = name,
                            x = math.floor(tx + 0.5),
                            y = math.floor(ty + 0.5),
                        })
                    end
                    local ok, tag = r.tap(tx, ty, {
                        raw = true,
                        commit = commitFlag,
                        anchor = name,
                        label = labelPrefix .. "_" .. name,
                        afterMs = delayMs + 650,
                    })
                    if ok then
                        r.resetStagnation()
                        if tag == "dry_commit" then
                            r.trace("alliance_warehouse_dry_commit", { anchor = name })
                            return "dry_commit", name
                        end
                        state.warehouseClaimed = true
                        if summary then
                            summary.allianceWarehouseClaims = (summary.allianceWarehouseClaims or 0) + 1
                        end
                        local whHours = tonumber(readStaticParam(r, "alliance.territory_warehouse", "warehouseCooldownHours", 12)) or 12
                        local whCdSec = math.max(3600, math.floor(whHours * 3600))
                        nav.persistSet(r, "alliance_warehouse_ts", os.time())
                        if type(r.markModuleCondition) == "function" then
                            r.markModuleCondition("alliance.territory_warehouse", "full_complete", { cooldownSec = whCdSec })
                        end
                        r.trace("alliance_warehouse_claimed", {
                            anchor = name,
                            total = summary and summary.allianceWarehouseClaims or 1,
                        })
                        return "claimed", name
                    end
                end
            end
        end

        -- Read-only / already claimed / empty Warehouse -> persist 12h cooldown & close modal cleanly!
        state.warehouseDone = true
        local whHours = tonumber(readStaticParam(r, "alliance.territory_warehouse", "warehouseCooldownHours", 12)) or 12
        local whCdSec = math.max(3600, math.floor(whHours * 3600))
        nav.persistSet(r, "alliance_warehouse_ts", os.time())
        if type(r.markModuleCondition) == "function" then
            r.markModuleCondition("alliance.territory_warehouse", "empty_backoff", { cooldownSec = whCdSec })
        end
        r.trace("alliance_warehouse_empty", { inWarehouse = inWarehouse })
        if inWarehouse then
            M.dismissWarehouseModal(r, anchors, tracker, delayMs)
        end
        return "empty", "warehouse_empty"
    end

    -- 2. On `联盟领地` overview -> open `查看仓库` (`btn_alliance_territory_warehouse`)!
    if onTerritory and not state.warehouseOpened then
        if anchors.btn_alliance_territory_warehouse
            and r.tapAnchor("btn_alliance_territory_warehouse", { quiet = true, afterMs = delayMs + 700 }) then
            state.warehouseOpened = true
            r.resetStagnation()
            r.trace("alliance_open_warehouse", {})
            return "opened_warehouse", "btn_alliance_territory_warehouse"
        end
        state.warehouseDone = true
        local whHours = tonumber(readStaticParam(r, "alliance.territory_warehouse", "warehouseCooldownHours", 12)) or 12
        local whCdSec = math.max(3600, math.floor(whHours * 3600))
        nav.persistSet(r, "alliance_warehouse_ts", os.time())
        if type(r.markModuleCondition) == "function" then
            r.markModuleCondition("alliance.territory_warehouse", "locked_backoff", { cooldownSec = whCdSec })
        end
        r.trace("alliance_warehouse_locked", { reason = "warehouse_btn_absent" })
        return "empty", "warehouse_locked"
    end

    return "waiting", "territory_not_visible"
end

-- Executes safe Unallied Auto-Apply (`btn_alliance_join_green`, `{ commit = true }`) — NEVER taps Create Alliance!
function M.stepUnalliedAutoApply(r, anchors, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "alliance_apply")

    local hazardHit, hazardName = sharedShop.isCurrencyHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("alliance_hazard_blocked", { phase = "unallied_apply", hazard = hazardName })
        return "hazard_blocked", hazardName
    end

    if not isApplyCooldownReady(r) then
        r.trace("alliance_apply_cooldown", { cooldownSec = APPLY_COOLDOWN_SEC })
        return "cooldown", "apply_cooldown"
    end

    if anchors and anchors.btn_alliance_join_green then
        local px, py, m = r.find("btn_alliance_join_green", { quiet = true })
        if px then
            local spec = anchors.btn_alliance_join_green
            local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
            local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
            local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
            local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
            local tx, ty = px + ox * sx, py + oy * sy
            local safeOk, unsafeReason = isSafeAllianceTap(r, tx, ty, opts)
            if not safeOk then
                r.trace("alliance_hazard_blocked", { phase = "unallied_apply", reason = unsafeReason })
                return "hazard_blocked", unsafeReason
            end
            if type(r.captureEvidence) == "function"
                and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                    or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                r.captureEvidence("alliance_before_apply", {
                    anchor = "btn_alliance_join_green",
                    x = math.floor(tx + 0.5),
                    y = math.floor(ty + 0.5),
                })
            end
            local ok, tag = r.tap(tx, ty, {
                raw = true,
                commit = commitFlag,
                anchor = "btn_alliance_join_green",
                label = labelPrefix .. "_btn_alliance_join_green",
                afterMs = delayMs + 900,
            })
            if ok then
                r.resetStagnation()
                if tag == "dry_commit" then
                    r.trace("alliance_apply_dry_commit", { anchor = "btn_alliance_join_green" })
                    return "dry_commit", "btn_alliance_join_green"
                end
                state.joinTapped = true
                if summary then
                    summary.allianceStatus = "joined"
                    summary.allianceApplies = (summary.allianceApplies or 0) + 1
                end
                if type(r.persistSet) == "function" then
                    r.persistSet("alliance_apply_ts", os.time())
                end
                r.trace("alliance_apply_sent", { total = summary and summary.allianceApplies or 1 })
                r.trace("daily_alliance_status", { status = "joined_open" })
                return "applied", "btn_alliance_join_green"
            end
        end
    end

    if type(r.persistSet) == "function" then
        r.persistSet("alliance_apply_ts", os.time())
    end
    return "empty", "no_join_button"
end

-- Registers the complete Alliance Center pipeline (Chests -> Tech -> Help -> Territory Warehouse -> Shop via S10_shop + Unallied Auto-Apply).
-- Wave 56.72 (Ops Wave 37 / PR #63 Wave 50 First-Wave Adoption):
--   - Independent `rt.shouldRun(...)` / `rt.markModuleCondition(...)` gating on all 5 subflows.
--   - `alliance.tech_donate`: OCR badge >= `minDonationsToEnter` (default 25) + 7.5h (`27000s`) persistent refill cooldown
--     + `alliance_tech_node_donatable` fallback when green thumb is absent + strictly right-half BLUE donate ONLY!
--   - Standardized `rt.enterSubflow` / `rt.exitSubflow` telemetry across `alliance:chest`, `alliance:tech`,
--     `alliance:help`, `alliance:warehouse`, and `alliance:shop`.
function M.registerAllianceFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "daily_alliance"
    local nextState = opts.nextState
    local summary = opts.summary
    local onEmptyVisit = opts.onEmptyVisit
    local onGatedStandby = opts.onGatedStandby
    local autoJoinOpen = opts.autoJoinOpen ~= false
    local delay = (tracker and tracker.actionDelayMs) or 650

    local sEnter = prefix .. "_enter"
    local sAction = prefix .. "_action"
    local sExit = prefix .. "_exit"

    local st = {
        enterMisses = 0,
        waitTicks = 0,
        allianceOpened = false,
        reenterRetries = 0,
        cityHudWaitTicks = 0,
        exitTicks = 0,
        exitLoops = 0,
        welcomeJoinTapped = false,
        joinTapped = false,
        activeSubflow = nil,
        skippedAnyByCondition = false,
        chestChecked = false,
        chestOpened = false,
        chestGiftsChecked = false,
        chestLootChecked = false,
        chestClaims = 0,
        warehouseChecked = false,
        territoryOpened = false,
        warehouseOpened = false,
        warehouseClaimed = false,
        warehouseDone = false,
        warehouseCloseTries = 0,
        shopChecked = false,
        shopOpened = false,
        shopDone = false,
        shopWeeklyChecked = false,
        shopBought = 0,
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
        techChecked = false,
        techOpened = false,
        techEnteringTicks = 0,
        techPassedHubOcr = false,
        techModalRatioChecked = false,
        techModalShortReason = nil,
        techNodeTapped = false,
        techDonated = 0,
        helpChecked = false,
        helpOpened = false,
        helpTapped = false,
    }

    local function resetFlow()
        st.enterMisses = 0
        st.waitTicks = 0
        st.allianceOpened = false
        st.reenterRetries = 0
        st.cityHudWaitTicks = 0
        st.exitTicks = 0
        st.exitLoops = 0
        st.welcomeJoinTapped = false
        st.joinTapped = false
        st.activeSubflow = nil
        st.skippedAnyByCondition = false
        st.chestChecked = false
        st.chestOpened = false
        st.chestGiftsChecked = false
        st.chestLootChecked = false
        st.chestClaims = 0
        st.warehouseChecked = false
        st.territoryOpened = false
        st.warehouseOpened = false
        st.warehouseClaimed = false
        st.warehouseDone = false
        st.warehouseCloseTries = 0
        st.shopChecked = false
        st.shopOpened = false
        st.shopDone = false
        st.shopWeeklyChecked = false
        st.shopBought = 0
        st.shop.opened = false
        st.shop.bought = 0
        st.shop.itemIdx = 1
        st.shop.confirmTries = 0
        st.shop.secondaryTabChecked = false
        st.shop.insufficientTokens = false
        st.shop.freeRefreshes = 0
        st.shop.lastItemKey = nil
        st.techChecked = false
        st.techOpened = false
        st.techEnteringTicks = 0
        st.techPassedHubOcr = false
        st.techModalRatioChecked = false
        st.techModalShortReason = nil
        st.techNodeTapped = false
        st.techDonated = 0
        st.helpChecked = false
        st.helpOpened = false
        st.helpTapped = false
    end

    local function openSubflow(r, name, meta)
        if st.activeSubflow and st.activeSubflow ~= name then
            if type(r.exitSubflow) == "function" then
                r.exitSubflow(st.activeSubflow, { outcome = "standby", reason = "switched_subflow" })
            end
        end
        if st.activeSubflow ~= name then
            st.activeSubflow = name
            if type(r.enterSubflow) == "function" then
                r.enterSubflow(name, meta)
            end
        end
    end

    local function closeSubflow(r, name, exitOpts)
        local target = name or st.activeSubflow
        if not target then return end
        if st.activeSubflow == target or name ~= nil then
            if type(r.exitSubflow) == "function" then
                r.exitSubflow(target, exitOpts or { outcome = "empty" })
            end
            if st.activeSubflow == target then
                st.activeSubflow = nil
            end
        end
    end

    local function readParam(r, modKey, paramKey, fallback)
        if type(r.getModuleParam) == "function" then
            local val = r.getModuleParam(modKey, paramKey, fallback)
            if val ~= nil then return val end
        end
        return fallback
    end

    local function readPolicyCooldown(r, modKey, fallback)
        if type(r.getModulePolicy) == "function" then
            local mp = r.getModulePolicy(modKey)
            if type(mp) == "table" and tonumber(mp.cooldownSec) and tonumber(mp.cooldownSec) > 0 then
                return math.floor(tonumber(mp.cooldownSec))
            end
        end
        return fallback
    end

    local function markCond(r, modKey, outcome, condOpts)
        if type(r.markModuleCondition) == "function" then
            r.markModuleCondition(modKey, outcome, condOpts)
        end
    end

    local function finishFlow(r, reason)
        if st.activeSubflow then
            closeSubflow(r, st.activeSubflow, { outcome = "standby", reason = reason or "alliance_complete" })
        end
        local hadYield = st.joinTapped or st.chestClaims > 0 or st.shopBought > 0
            or st.techDonated > 0 or st.helpTapped or st.warehouseClaimed
        if hadYield then
            nav.persistDelete(r, "alliance_gated_standby_streak")
            nav.persistDelete(r, "alliance_chest_empty_streak")
        end
        if not hadYield and st.skippedAnyByCondition then
            -- All checked subflows were legitimately gated by Wave 50 preconditions; arm escalating
            -- 30m -> 60m -> 90m pipeline standby cooldown (`alliance_gated_standby_streak`) and notify
            -- autoloop so `autoloop_hub` & `autoloop_standby_wake` do NOT re-enter an idle Alliance Hall!
            local standbySec = math.max(1800, readPolicyCooldown(r, "alliance_pipeline", 1800))
            if type(onGatedStandby) == "function" then
                local escalatedSec = onGatedStandby(r, standbySec, reason or "gated_standby")
                if tonumber(escalatedSec) and tonumber(escalatedSec) > standbySec then
                    standbySec = math.floor(tonumber(escalatedSec))
                end
            end
            markCond(r, "alliance_pipeline", "gated_standby", { cooldownSec = standbySec })
        elseif not hadYield and type(onEmptyVisit) == "function" then
            onEmptyVisit(r, reason or "alliance_complete")
        end
        resetFlow()
        tracker.inAllianceFlow = false
        tracker.resetStreak()
        if nextState then
            return nextState
        end
        r.succeed(reason or "alliance_complete")
    end

    rt.state(sEnter, function(r)
        tracker.inAllianceFlow = true
        if (anchors.alliance_join_screen_marker and r.exists("alliance_join_screen_marker", { quiet = true }))
            or (anchors.modal_alliance_welcome_banner and r.exists("modal_alliance_welcome_banner", { quiet = true }))
            or isOnAllianceHub(r, anchors)
            or M.isTerritoryScreen(r, anchors)
            or M.isWarehouseModalOpen(r, anchors)
            or nav.isAllianceHelpScreen(r, anchors)
            or nav.isAllianceChestScreen(r, anchors)
            or nav.isAllianceShopScreen(r, anchors)
            or (anchors.alliance_shop_confirm_header and r.exists("alliance_shop_confirm_header", { quiet = true }))
            or nav.isAllianceTechScreen(r, anchors)
            or (anchors.btn_alliance_tech_donate_blue and r.exists("btn_alliance_tech_donate_blue", { quiet = true })) then
            st.enterMisses = 0
            st.waitTicks = 0
            st.cityHudWaitTicks = 0
            st.allianceOpened = true
            return sAction
        end

        if anchors.hud_btn_alliance and r.tapAnchor("hud_btn_alliance", { quiet = true, afterMs = delay + 600 }) then
            st.enterMisses = 0
            st.waitTicks = 0
            st.cityHudWaitTicks = 0
            r.trace("feature_unlocked", { feature = "alliance" })
            return sAction
        end

        st.enterMisses = st.enterMisses + 1
        if nav.isInCity(r, anchors) then
            if summary then
                summary.allianceStatus = "locked"
            end
            recordSkip(r, summary, "alliance", "locked_or_absent")
            return finishFlow(r, "alliance_skipped")
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end

        if st.enterMisses >= 4 then
            if summary then
                summary.allianceStatus = "locked"
            end
            recordSkip(r, summary, "alliance", "entry_timeout")
            return finishFlow(r, "alliance_skipped")
        end
    end)

    rt.state(sAction, function(r)
        tracker.inAllianceFlow = true

        local minTechDonations = tonumber(opts.minTechDonations)
            or tonumber(readParam(r, "alliance.tech_donate", "minDonationsToEnter", 20)) or 20
        local maxTechDonations = tonumber(opts.maxTechDonations)
            or tonumber(readParam(r, "alliance.tech_donate", "maxDonationsPerVisit", 25)) or 25
        local techRefillCooldownSec = tonumber(readParam(r, "alliance.tech_donate", "refillCooldownSec", nil))
            or readPolicyCooldown(r, "alliance.tech_donate", 21600)
        local chestCooldownSec = readPolicyCooldown(r, "alliance.chest", 300)
        local helpCooldownSec = readPolicyCooldown(r, "alliance.help", 180)
        local maxChestClaims = tonumber(opts.maxChestClaims)
            or tonumber(readParam(r, "alliance.chest", "maxChestClaims", 10)) or 10
        local warehouseCooldownSec = (tonumber(readParam(r, "alliance.territory_warehouse", "warehouseCooldownHours", 12)) or 12) * 3600
        local maxShopBuys = tonumber(opts.maxShopBuys)
            or tonumber(readParam(r, "alliance.shop", "maxShopBuys", 6)) or 6

        -- 0. Resource shortage popup inside Alliance Tech donation (`获取更多`): close cleanly & stop donating!
        if st.techOpened and not st.shopOpened and anchors.modal_get_more_header
            and r.exists("modal_get_more_header", { quiet = true }) then
            st.allianceOpened = true
            st.cityHudWaitTicks = 0
            tracker.needResourceRefill = true
            st.techModalShortReason = "resource_shortage"
            if anchors.modal_get_more_close_x
                and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delay + 400 }) then
                r.trace("daily_alliance_tech_resource_shortage", { donated = st.techDonated })
                return
            end
            r.key("back", { afterMs = delay + 400 })
            return
        end

        -- 1. Inside Alliance Tech Donation Modal: tap RIGHT BLUE resource donation ONLY (NEVER left yellow diamond button!)
        if anchors.btn_alliance_tech_donate_blue then
            local dpx, dpy, dm = r.find("btn_alliance_tech_donate_blue", { quiet = true })
            local devW = select(1, getDevScreenSize())
            if dpx and dpx >= math.floor(devW * 0.50) then
                st.allianceOpened = true
                st.cityHudWaitTicks = 0
                openSubflow(r, "alliance:tech", { source = "donate_modal" })
                st.techChecked = true
                st.techOpened = true
                st.techEnteringTicks = 0
                st.techNodeTapped = true
                st.waitTicks = 0

                -- Secondary OCR ratio check on `次数：X/25` when resuming directly inside modal (prevents 1-by-1 draining!)
                if st.techDonated == 0 and not st.techModalRatioChecked then
                    st.techModalRatioChecked = true
                    local mockModalVal = getSoloOcrOverride("alliance.tech_donate_modal")
                    local curCnt = mockModalVal
                    if curCnt == nil and type(r.ocrRatio) == "function" then
                        local ratioSpec = computeTechModalRatioOcrSpec(r, dpx, dpy, dm)
                        local cVal = r.ocrRatio(ratioSpec, { label = "alliance.tech_donate_modal" })
                        curCnt = cVal
                    end
                    if curCnt ~= nil and curCnt < minTechDonations and not st.techPassedHubOcr then
                        local refillSec = math.max(1200, math.min(techRefillCooldownSec, (minTechDonations - curCnt) * 1200))
                        st.techModalShortReason = "ocr_below_threshold"
                        st.skippedAnyByCondition = true
                        markCond(r, "alliance.tech_donate", "below_threshold", { cooldownSec = refillSec })
                        r.trace("module_condition_skipped", {
                            module = "alliance.tech_donate",
                            reason = "ocr_below_threshold",
                            gated = true,
                            observed = curCnt,
                            threshold = minTechDonations,
                        })
                        if anchors.modal_upgrade_close_x
                            and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 350 }) then
                            return
                        end
                    end
                end

                if st.techModalShortReason == nil and st.techDonated < maxTechDonations and not tracker.needResourceRefill then
                    local spec = anchors.btn_alliance_tech_donate_blue
                    local sx = (dm and dm.scaleX) or select(1, r.getScale()) or 1.0
                    local sy = (dm and dm.scaleY) or select(2, r.getScale()) or 1.0
                    local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                    local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                    local tx, ty = dpx + ox * sx, dpy + oy * sy
                    local safeOk, unsafeReason = isSafeAllianceTap(r, tx, ty, opts)
                    if not safeOk then
                        st.techModalShortReason = unsafeReason
                        r.trace("alliance_hazard_blocked", { phase = "tech_donate", reason = unsafeReason })
                    else
                        local commitFlag = opts.techCommit == true
                        local ok, tag = r.tap(tx, ty, {
                            raw = true,
                            commit = commitFlag,
                            anchor = "btn_alliance_tech_donate_blue",
                            label = "btn_alliance_tech_donate_blue",
                            afterMs = math.min(delay, 320),
                        })
                        if ok then
                            r.resetStagnation()
                            if tag == "dry_commit" then
                                st.techDonated = st.techDonated + 1
                                r.trace("daily_alliance_tech_dry_commit", { count = st.techDonated })
                                markCond(r, "alliance.tech_donate", "full_complete", { cooldownSec = techRefillCooldownSec })
                                if anchors.modal_upgrade_close_x then
                                    r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 350 })
                                end
                                return
                            end
                            st.techDonated = st.techDonated + 1
                            if summary then
                                summary.allianceTechDonated = (summary.allianceTechDonated or 0) + 1
                            end
                            r.trace("daily_alliance_tech_donated", {
                                count = st.techDonated,
                                maxDonations = maxTechDonations,
                            })
                            return
                        end
                    end
                end
                if anchors.modal_upgrade_close_x
                    and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 350 }) then
                    r.trace("daily_alliance_tech_modal_close", { donated = st.techDonated })
                    return
                end
            end
        end

        -- 1b. Inside `联盟领地` / `联盟仓库` (`allianceterritory`): check daily free Warehouse claim (`{ commit = true }`)!
        if M.isWarehouseModalOpen(r, anchors) or M.isTerritoryScreen(r, anchors) then
            st.allianceOpened = true
            st.cityHudWaitTicks = 0
            openSubflow(r, "alliance:warehouse", {})
            st.warehouseChecked = true
            st.territoryOpened = true
            st.waitTicks = 0
            if not st.warehouseDone then
                local whStatus = M.stepTerritoryWarehouse(r, anchors, tracker, st, {
                    summary = summary,
                    commit = true,
                    delayMs = delay,
                    labelPrefix = "alliance_wh",
                })
                if whStatus == "opened_warehouse" or whStatus == "claimed" then
                    return
                elseif whStatus == "dry_commit" or whStatus == "hazard_blocked" then
                    st.warehouseDone = true
                elseif whStatus == "empty" then
                    st.warehouseDone = true
                    if M.isWarehouseModalOpen(r, anchors) then
                        return
                    end
                end
            end
            if M.isWarehouseModalOpen(r, anchors) then
                st.warehouseCloseTries = (st.warehouseCloseTries or 0) + 1
                if st.warehouseCloseTries >= 5 then
                    st.exitTicks = 0
                    return sExit
                end
                M.dismissWarehouseModal(r, anchors, tracker, delay, {
                    forceKeyBack = st.warehouseCloseTries >= 3,
                    tries = st.warehouseCloseTries,
                })
                return
            end
            st.warehouseCloseTries = 0
            if nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "alliance_territory_done" }) then
                markCond(r, "alliance.territory_warehouse", "full_complete", { cooldownSec = warehouseCooldownSec })
                closeSubflow(r, "alliance:warehouse", {
                    outcome = st.warehouseClaimed and "success" or "standby",
                    count = st.warehouseClaimed and 1 or 0,
                    reason = st.warehouseClaimed and "claimed" or "warehouse_empty",
                })
                r.trace("alliance_territory_done", { claimed = st.warehouseClaimed == true })
                return
            end
        end

        -- 2. Inside `联盟宝箱` (Alliance Chests): claim FREE green `一键领取` / `领取` across BOTH `战利品宝箱` & `盟友赠礼` tabs!
        if nav.isAllianceChestScreen(r, anchors) then
            st.allianceOpened = true
            st.cityHudWaitTicks = 0
            openSubflow(r, "alliance:chest", {})
            st.chestChecked = true
            st.chestOpened = true
            st.waitTicks = 0
            if st.chestClaims < (maxChestClaims + 3)
                and anchors.btn_alliance_chest_claim_all_green
                and r.tapAnchor("btn_alliance_chest_claim_all_green", { quiet = true, afterMs = delay + 650 }) then
                r.resetStagnation()
                st.chestClaims = st.chestClaims + 1
                tracker.speedupsExhausted = false
                tracker.newSpeedupsHarvested = true
                if summary then
                    summary.allianceChestsClaimed = (summary.allianceChestsClaimed or 0) + 1
                end
                r.trace("daily_alliance_chest_claim", { mode = "claim_all", count = st.chestClaims })
                return
            end
            if st.chestClaims < maxChestClaims
                and anchors.btn_alliance_chest_claim_green
                and r.tapAnchor("btn_alliance_chest_claim_green", { quiet = true, afterMs = delay + 550 }) then
                r.resetStagnation()
                st.chestClaims = st.chestClaims + 1
                tracker.speedupsExhausted = false
                tracker.newSpeedupsHarvested = true
                if summary then
                    summary.allianceChestsClaimed = (summary.allianceChestsClaimed or 0) + 1
                end
                r.trace("daily_alliance_chest_claim", { mode = "single", count = st.chestClaims })
                return
            end
            if not st.chestGiftsChecked and anchors.alliance_chest_tab_gifts_inactive
                and r.tapAnchor("alliance_chest_tab_gifts_inactive", { quiet = true, afterMs = delay + 550 }) then
                st.chestGiftsChecked = true
                r.trace("daily_alliance_chest_switch_gifts", {})
                return
            end
            if not st.chestLootChecked and anchors.alliance_chest_tab_loot_inactive
                and r.tapAnchor("alliance_chest_tab_loot_inactive", { quiet = true, afterMs = delay + 550 }) then
                st.chestLootChecked = true
                r.trace("daily_alliance_chest_switch_loot", {})
                return
            end
            if nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "daily_alliance_chest_done" }) then
                if st.chestClaims > 0 then
                    nav.persistDelete(r, "alliance_chest_empty_streak")
                    nav.persistDelete(r, "alliance_gated_standby_streak")
                    markCond(r, "alliance.chest", "completed", { cooldownSec = chestCooldownSec })
                    closeSubflow(r, "alliance:chest", { outcome = "success", count = st.chestClaims, reason = "claimed" })
                else
                    local chestEmptyStreak = (tonumber(nav.persistGet(r, "alliance_chest_empty_streak")) or 0) + 1
                    nav.persistSet(r, "alliance_chest_empty_streak", chestEmptyStreak)
                    local chestBackoffSched = { 1800, 3600, 5400 }
                    local chestEmptySec = chestBackoffSched[math.min(chestEmptyStreak, #chestBackoffSched)] or 1800
                    markCond(r, "alliance.chest", "empty_backoff", { cooldownSec = chestEmptySec })
                    closeSubflow(r, "alliance:chest", { outcome = "standby", count = 0, reason = "already_claimed" })
                end
                r.trace("daily_alliance_chest_done", { claimed = st.chestClaims })
                return
            end
        end

        -- 2a-2c. Alliance Shop (`S10_shop` `shared_shop.stepBuy`, strict silver-blue Alliance Coin whitelist!)
        local onAllianceShopCtx = nav.isAllianceShopScreen(r, anchors)
            or select(1, sharedShop.isConfirmModalOpen(r, anchors))
            or (st.shopOpened and anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }))
        if onAllianceShopCtx then
            st.allianceOpened = true
            st.cityHudWaitTicks = 0
            openSubflow(r, "alliance:shop", {})
            st.shopChecked = true
            st.shopOpened = true
            st.shop.opened = true
            local shopStatus, shopDetail = sharedShop.stepBuy(r, anchors, nav, tracker, st.shop, {
                summary = summary,
                commit = true,
                delayMs = delay,
                maxBuys = maxShopBuys,
                itemAnchors = SHOP_SPEEDUP_ITEMS,
                secondaryTabAnchor = "alliance_shop_tab_weekly_inactive",
                labelPrefix = "daily_alliance_shop",
                skipItemFn = function(itemKey, shopState)
                    return (not shopState.secondaryTabChecked) and itemKey == "alliance_shop_item_1h_research"
                end,
            })
            st.shopBought = st.shop.bought
            st.shopWeeklyChecked = st.shop.secondaryTabChecked

            if shopStatus == "bought" then
                st.waitTicks = 0
                r.trace("daily_alliance_shop_bought_coin", { count = st.shopBought, idx = st.shop.itemIdx, weekly = st.shopWeeklyChecked })
                return
            elseif shopStatus == "shop_insufficient_tokens" then
                st.waitTicks = 0
                r.trace("daily_alliance_shop_insufficient_coins", { bought = st.shopBought, idx = st.shop.itemIdx, weekly = st.shopWeeklyChecked })
                return
            elseif shopStatus == "confirm_closed" then
                st.waitTicks = 0
                r.trace("daily_alliance_shop_modal_close", { bought = st.shopBought, nextIdx = st.shop.itemIdx, weekly = st.shopWeeklyChecked })
                return
            elseif shopStatus == "selected_item" then
                st.waitTicks = 0
                r.trace("daily_alliance_shop_tap_speedup", { item = shopDetail, bought = st.shopBought, weekly = st.shopWeeklyChecked })
                return
            elseif shopStatus == "tab_switched" then
                st.waitTicks = 0
                r.trace("daily_alliance_shop_switch_weekly", { boughtSoFar = st.shopBought })
                return
            elseif shopStatus == "waiting" then
                return
            end

            st.waitTicks = 0
            st.shopDone = true
            if st.shopBought > 0 or shopStatus == "dry_commit" then
                markCond(r, "alliance.shop", "full_complete")
                closeSubflow(r, "alliance:shop", {
                    outcome = "success",
                    count = math.max(1, st.shopBought),
                    reason = shopStatus == "dry_commit" and "dry_commit" or "bought_complete",
                })
            elseif shopStatus == "shop_hazard_blocked" then
                markCond(r, "alliance.shop", "hazard_backoff", { cooldownSec = 3600 })
                closeSubflow(r, "alliance:shop", {
                    outcome = "empty",
                    count = 0,
                    reason = "shop_hazard_blocked",
                })
            else
                markCond(r, "alliance.shop", "empty_backoff", { cooldownSec = 7200 })
                closeSubflow(r, "alliance:shop", {
                    outcome = "standby",
                    count = 0,
                    reason = st.shop.insufficientTokens and "insufficient_tokens" or "daily_done",
                })
            end
            -- Wave 56.92 (mumu2_052014 STATE_STUCK_ZERO_ACTION fix): When exiting Alliance Shop on `shop_hazard_blocked`
            -- or while `确定购买` confirm modal is still open (blurring `btn_top_left_back_arrow`!), dismiss
            -- `modal_close_x_mid` / `modal_upgrade_close_x` / `key:back` FIRST and transition cleanly to `sExit`!
            local dismissedConfirm = false
            if select(1, sharedShop.isConfirmModalOpen(r, anchors)) or shopStatus == "shop_hazard_blocked" then
                if anchors.modal_close_x_mid
                    and r.tapAnchor("modal_close_x_mid", { quiet = true, afterMs = delay + 450 }) then
                    dismissedConfirm = true
                elseif anchors.modal_upgrade_close_x
                    and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 450 }) then
                    dismissedConfirm = true
                elseif not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "daily_alliance_shop_done" }) then
                    r.key("back", { afterMs = delay + 500 })
                    dismissedConfirm = true
                else
                    dismissedConfirm = true
                end
            end
            if dismissedConfirm or nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "daily_alliance_shop_done" }) then
                r.trace("daily_alliance_shop_done", {
                    bought = st.shopBought,
                    weeklyChecked = st.shopWeeklyChecked,
                    status = shopStatus,
                    dismissedConfirm = dismissedConfirm,
                })
                if shopStatus == "shop_hazard_blocked" or (st.chestOpened and st.helpOpened) then
                    st.exitTicks = 0
                    return sExit
                end
                return
            end
            r.key("back", { afterMs = delay + 500 })
            r.trace("daily_alliance_shop_done", {
                bought = st.shopBought,
                weeklyChecked = st.shopWeeklyChecked,
                status = shopStatus,
                via = "key_back_fallback",
            })
            st.exitTicks = 0
            return sExit
        end

        -- 3. Inside `联盟科技`: open recommended green-thumb tech first, else fall back to unmaxed golden node (`alliance_tech_node_donatable`)!
        if nav.isAllianceTechScreen(r, anchors) then
            st.allianceOpened = true
            st.cityHudWaitTicks = 0
            openSubflow(r, "alliance:tech", {})
            st.techChecked = true
            st.techOpened = true
            st.techEnteringTicks = 0
            if not st.techNodeTapped and not tracker.needResourceRefill and maxTechDonations > 0 then
                if anchors.alliance_tech_recommend_thumb
                    and r.tapAnchor("alliance_tech_recommend_thumb", { quiet = true, afterMs = delay + 600 }) then
                    st.techNodeTapped = true
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("daily_alliance_tech_open_recommended", {})
                    return
                end
                if anchors.alliance_tech_node_donatable
                    and r.tapAnchor("alliance_tech_node_donatable", { quiet = true, afterMs = delay + 600 }) then
                    st.techNodeTapped = true
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("daily_alliance_tech_open_donatable", {})
                    return
                end
                if st.waitTicks < 1 then
                    st.waitTicks = st.waitTicks + 1
                    r.sleep(350)
                    return
                end
            end
            st.waitTicks = 0
            if st.techDonated > 0 then
                markCond(r, "alliance.tech_donate", "full_complete", { cooldownSec = techRefillCooldownSec })
                closeSubflow(r, "alliance:tech", {
                    outcome = "success",
                    count = st.techDonated,
                    reason = "donated_complete",
                })
            else
                if st.techModalShortReason ~= "ocr_below_threshold" then
                    markCond(r, "alliance.tech_donate", "standby", { cooldownSec = 3600 })
                end
                closeSubflow(r, "alliance:tech", {
                    outcome = "standby",
                    count = 0,
                    reason = st.techModalShortReason or "daily_done",
                })
            end
            if nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "daily_alliance_tech_done" }) then
                r.trace("daily_alliance_tech_done", { donated = st.techDonated })
                return
            end
        end

        -- 4. Inside `联盟互助`: tap FREE green `全部帮助` ONLY!
        if nav.isAllianceHelpScreen(r, anchors) then
            st.allianceOpened = true
            st.cityHudWaitTicks = 0
            openSubflow(r, "alliance:help", {})
            st.helpChecked = true
            st.helpOpened = true
            if not st.helpTapped and anchors.btn_alliance_help_all_green
                and r.tapAnchor("btn_alliance_help_all_green", { quiet = true, afterMs = delay + 600 }) then
                st.helpTapped = true
                st.waitTicks = 0
                r.resetStagnation()
                if summary then
                    summary.allianceStatus = "helped"
                end
                r.trace("daily_alliance_status", { status = "helped_all" })
                markCond(r, "alliance.help", "completed", { cooldownSec = helpCooldownSec })
                closeSubflow(r, "alliance:help", { outcome = "success", count = 1, reason = "helped_all" })
                if not st.shopOpened then
                    return
                end
                st.exitTicks = 0
                return sExit
            end
            if summary and summary.allianceStatus ~= "helped" then
                summary.allianceStatus = "visited"
            end
            r.trace("daily_alliance_status", { status = st.helpTapped and "helped_all" or "no_pending_helps" })
            if st.helpTapped then
                markCond(r, "alliance.help", "completed", { cooldownSec = helpCooldownSec })
                closeSubflow(r, "alliance:help", { outcome = "success", count = 1, reason = "helped_all" })
            else
                markCond(r, "alliance.help", "standby", { cooldownSec = 600 })
                closeSubflow(r, "alliance:help", { outcome = "standby", count = 0, reason = "no_pending_helps" })
            end
            if not st.shopOpened and nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "daily_alliance_help_done" }) then
                st.waitTicks = 0
                return
            end
            st.exitTicks = 0
            return sExit
        end

        -- 5. On Alliance Main Hub: independently gate all 5 subflows via Wave 50 `rt.shouldRun(...)`!
        if isOnAllianceHub(r, anchors) then
            st.allianceOpened = true
            st.cityHudWaitTicks = 0
            -- Guard against slow Hub->Tech screen transition (`mumu1_001912` race where `r=36` re-tapped Help tile)
            if st.techEnteringTicks > 0 and st.techEnteringTicks < 2 then
                st.techEnteringTicks = st.techEnteringTicks + 1
                r.sleep(350)
                return
            end
            st.techEnteringTicks = 0

            -- ① Alliance Chests: gate strictly on `signal_alliance_chest_red` + cooldown!
            if not st.chestChecked then
                st.chestChecked = true
                local chestOk = true
                if type(r.shouldRun) == "function" then
                    chestOk = r.shouldRun("alliance.chest", {
                        anyAnchors = { "signal_alliance_chest_red" },
                    })
                end
                if chestOk and anchors.btn_alliance_chest_tile
                    and r.tapAnchor("btn_alliance_chest_tile", { quiet = true, afterMs = delay + 600 }) then
                    st.chestOpened = true
                    st.waitTicks = 0
                    openSubflow(r, "alliance:chest", { source = "hub_red_badge" })
                    r.trace("daily_alliance_open_chests", {})
                    return
                end
                st.skippedAnyByCondition = true
                st.chestOpened = true
            end

            -- ② Alliance Tech Donate: gate strictly on Wave 50 OCR count >= `minDonationsToEnter` (25) + 7.5h cooldown!
            if not st.techChecked then
                st.techChecked = true
                if not tracker.needResourceRefill and maxTechDonations > 0 and anchors.btn_alliance_tech_tile then
                    local ocrSpec = computeTechBadgeOcrSpec(r, anchors)
                    local techCtx = {
                        ocrSpec = {
                            mode = "number",
                            polarity = "white_on_red",
                            whitelist = "0123456789",
                            op = ">=",
                            threshold = minTechDonations,
                        },
                        ocrRegion = ocrSpec.region,
                        capture = ocrSpec.capture,
                        attach = ocrSpec.attach,
                        threshold = minTechDonations,
                        op = ">=",
                        failClosed = true,
                    }
                    local soloVal = getSoloOcrOverride("alliance.tech_donate")
                    if soloVal ~= nil then
                        techCtx.value = soloVal
                    end
                    local techOk, _, techMeta = true, "allowed", {}
                    if type(r.shouldRun) == "function" then
                        techOk, _, techMeta = r.shouldRun("alliance.tech_donate", techCtx)
                    end
                    if techOk and r.tapAnchor("btn_alliance_tech_tile", { quiet = true, afterMs = delay + 650 }) then
                        st.techPassedHubOcr = true
                        st.techOpened = true
                        st.techEnteringTicks = 1
                        st.waitTicks = 0
                        openSubflow(r, "alliance:tech", {
                            observed = techMeta and techMeta.observed or minTechDonations,
                            threshold = minTechDonations,
                        })
                        r.trace("daily_alliance_open_tech", {
                            observed = techMeta and techMeta.observed or minTechDonations,
                            threshold = minTechDonations,
                        })
                        return
                    end
                    st.skippedAnyByCondition = true
                end
                st.techOpened = true
            end

            -- ③ Alliance Help: gate strictly on `signal_alliance_help_red` + cooldown!
            if not st.helpChecked then
                st.helpChecked = true
                local helpOk = true
                if type(r.shouldRun) == "function" then
                    helpOk = r.shouldRun("alliance.help", {
                        anyAnchors = { "signal_alliance_help_red" },
                    })
                end
                if helpOk and anchors.btn_alliance_help_tile
                    and r.tapAnchor("btn_alliance_help_tile", { quiet = true, afterMs = delay + 600 }) then
                    st.helpOpened = true
                    st.waitTicks = 0
                    openSubflow(r, "alliance:help", { source = "hub_red_badge" })
                    r.trace("daily_alliance_open_help", {})
                    return
                end
                st.skippedAnyByCondition = true
                st.helpOpened = true
            end

            -- ④ Alliance Territory Warehouse: 12h cooldown gated (converges legacy `alliance_warehouse_ts` + `cond_cd` + unavailable tile)!
            if not st.warehouseChecked then
                st.warehouseChecked = true
                local whRemSec = getWarehouseCooldownRemaining(r, warehouseCooldownSec)
                local whOk = (whRemSec <= 0)
                if not whOk then
                    if not isPolicyCooldownActive(r, "alliance.territory_warehouse") then
                        markCond(r, "alliance.territory_warehouse", "cooldown_synced", { cooldownSec = whRemSec })
                    end
                    r.trace("module_condition_skipped", {
                        module = "alliance.territory_warehouse",
                        reason = "cooldown_active",
                        gated = true,
                        remainingSec = whRemSec,
                    })
                elseif type(r.shouldRun) == "function" then
                    whOk = r.shouldRun("alliance.territory_warehouse")
                end
                if whOk then
                    if anchors.btn_alliance_territory_tile
                        and r.tapAnchor("btn_alliance_territory_tile", { quiet = true, afterMs = delay + 650 }) then
                        st.territoryOpened = true
                        st.waitTicks = 0
                        openSubflow(r, "alliance:warehouse", {})
                        r.trace("alliance_open_territory", {})
                        return
                    end
                    markCond(r, "alliance.territory_warehouse", "tile_unavailable", { cooldownSec = warehouseCooldownSec })
                    nav.persistSet(r, "alliance_warehouse_ts", os.time())
                    r.trace("module_condition_skipped", {
                        module = "alliance.territory_warehouse",
                        reason = "tile_unavailable",
                        gated = true,
                        cooldownSec = warehouseCooldownSec,
                    })
                end
                st.skippedAnyByCondition = true
                st.territoryOpened = true
                st.warehouseDone = true
            end

            -- ⑤ Alliance Shop: Economy-policy gated (`currency.alliance_coin`) + 12h schedule / backoff cooldown gated!
            if not st.shopChecked then
                st.shopChecked = true
                if not isAllianceShopEconomyAllowed(r) then
                    r.trace("module_condition_skipped", {
                        module = "alliance.shop",
                        reason = "economy_policy_denied",
                        currency = "currency.alliance_coin",
                        skipWhenCurrencyDenied = shouldSkipAllianceShopWhenCurrencyDenied(r),
                        gated = true,
                    })
                    st.skippedAnyByCondition = true
                elseif maxShopBuys > 0 and anchors.btn_alliance_shop_tile and anchors.btn_alliance_shop_buy_coin then
                    local shopOk = true
                    if type(r.shouldRun) == "function" then
                        shopOk = r.shouldRun("alliance.shop")
                    end
                    if shopOk then
                        if r.tapAnchor("btn_alliance_shop_tile", { quiet = true, afterMs = delay + 650 }) then
                            st.shopOpened = true
                            st.waitTicks = 0
                            openSubflow(r, "alliance:shop", {})
                            r.trace("daily_alliance_open_shop", {})
                            return
                        end
                        markCond(r, "alliance.shop", "tile_unavailable", { cooldownSec = 3600 })
                        r.trace("module_condition_skipped", {
                            module = "alliance.shop",
                            reason = "tile_unavailable",
                            gated = true,
                            cooldownSec = 3600,
                        })
                    end
                    st.skippedAnyByCondition = true
                end
                st.shopOpened = true
                st.shopDone = true
            end

            if summary and summary.allianceStatus == "skipped" then
                summary.allianceStatus = "visited"
            end
            st.exitTicks = 0
            return sExit
        end

        -- 5b. Lv.7 first-time `加入联盟` welcome modal -> tap FREE right-side blue `加入联盟` (NEVER left yellow `建立联盟`!)
        if anchors.modal_alliance_welcome_banner
            and r.exists("modal_alliance_welcome_banner", { quiet = true }) then
            st.allianceOpened = true
            st.cityHudWaitTicks = 0
            if not st.welcomeJoinTapped
                and r.tapAnchor("modal_alliance_welcome_banner", { quiet = true, afterMs = delay + 900 }) then
                st.welcomeJoinTapped = true
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("daily_alliance_welcome_open_list", {})
                return
            end
            st.exitTicks = 0
            return sExit
        end

        -- 6. On Join Alliance screen (`加入联盟`): auto-apply via `stepUnalliedAutoApply` (ZERO diamonds, >= 30m cooldown!)
        if anchors.alliance_join_screen_marker
            and r.exists("alliance_join_screen_marker", { quiet = true }) then
            st.allianceOpened = true
            st.cityHudWaitTicks = 0
            if autoJoinOpen and not st.joinTapped then
                local applyStatus = M.stepUnalliedAutoApply(r, anchors, tracker, st, {
                    summary = summary,
                    commit = true,
                    delayMs = delay,
                    labelPrefix = "daily_alliance_apply",
                })
                if applyStatus == "applied" then
                    st.waitTicks = 0
                    return
                end
            end
            if summary then
                summary.allianceStatus = "not_joined"
            end
            r.trace("daily_alliance_status", { status = "not_joined" })
            st.exitTicks = 0
            return sExit
        end

        -- 7. Close lingering Tech modal at 0/25 attempts
        if st.techOpened and anchors.modal_upgrade_close_x
            and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 400 }) then
            st.allianceOpened = true
            st.cityHudWaitTicks = 0
            st.waitTicks = 0
            return
        end

        if opts.allianceHelpAnchor and anchors[opts.allianceHelpAnchor]
            and r.tapAnchor(opts.allianceHelpAnchor, { quiet = true, afterMs = delay + 500 }) then
            st.allianceOpened = true
            st.cityHudWaitTicks = 0
            if summary then
                summary.allianceStatus = "helped"
            end
            r.trace("daily_alliance_status", { status = "helped" })
            st.exitTicks = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        -- Wave 56.110 (Ops Wave 75 / mumu2_20261210_071707_4293): If a global interrupt (e.g. milestone cash pack)
        -- dismissed back to City HUD before any Alliance panel opened (`not st.allianceOpened`), bounce cleanly
        -- back to `sEnter` after 2 consecutive City-HUD wait ticks (bounded to `reenterRetries < 2`) so
        -- `loop_alliance_enter` re-taps `hud_btn_alliance` instead of suffering a fake empty visit!
        if not st.allianceOpened and nav.isInCity(r, anchors) then
            st.cityHudWaitTicks = st.cityHudWaitTicks + 1
            if st.cityHudWaitTicks >= 2 then
                if st.reenterRetries < 2 then
                    st.reenterRetries = st.reenterRetries + 1
                    r.trace("alliance_reenter_after_interrupt", {
                        retries = st.reenterRetries,
                        waitTicks = st.waitTicks,
                    })
                    st.waitTicks = 0
                    st.cityHudWaitTicks = 0
                    st.enterMisses = 0
                    r.resetStagnation()
                    return sEnter
                end
                if summary and summary.allianceStatus == "skipped" then
                    summary.allianceStatus = "visited"
                end
                r.trace("daily_alliance_status", { status = "visited", reenterExhausted = true })
                st.exitTicks = 0
                return sExit
            end
        else
            st.cityHudWaitTicks = 0
        end
        r.heartbeat("daily_alliance_wait")
        -- Wave 56.99 (Ops Wave 64 / mumu2 1d64 & 242c): If `alliance:warehouse` opened Territory (`st.territoryOpened`)
        -- and Territory/Warehouse markers fail to match within 6 wait ticks, ALWAYS persist 12h `alliance_warehouse_ts`
        -- + `cond_cd:alliance.territory_warehouse`, mark `st.warehouseDone = true`, emit `alliance_warehouse_timeout_backoff`,
        -- and close `alliance:warehouse` cleanly so `hasAnyDueSubflow()` NEVER loops forever on `warehouse_window_due`!
        if st.territoryOpened and not st.warehouseDone and st.waitTicks >= 6 then
            st.warehouseDone = true
            nav.persistSet(r, "alliance_warehouse_ts", os.time())
            markCond(r, "alliance.territory_warehouse", "territory_wait_timeout", { cooldownSec = warehouseCooldownSec })
            r.trace("alliance_warehouse_timeout_backoff", {
                waitTicks = st.waitTicks,
                cooldownSec = warehouseCooldownSec,
                reason = "territory_wait_timeout",
            })
            closeSubflow(r, "alliance:warehouse", {
                outcome = "standby",
                count = 0,
                reason = "territory_wait_timeout",
            })
            if summary and summary.allianceStatus == "skipped" then
                summary.allianceStatus = "visited"
            end
            r.trace("daily_alliance_status", { status = "visited" })
            st.exitTicks = 0
            return sExit
        end
        if st.waitTicks >= 10 then
            if summary and summary.allianceStatus == "skipped" then
                summary.allianceStatus = "visited"
            end
            r.trace("daily_alliance_status", { status = "visited" })
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            return finishFlow(r, "alliance_complete")
        end

        st.exitLoops = st.exitLoops + 1
        if st.exitLoops >= 12 then
            return finishFlow(r, "alliance_exit_cap")
        end
        if st.exitLoops == 10 then
            r.key("back", { afterMs = delay + 450 })
            return
        end

        if M.isWarehouseModalOpen(r, anchors) then
            M.dismissWarehouseModal(r, anchors, tracker, delay, { tries = st.exitLoops })
            st.exitTicks = 0
            return
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end

        st.exitTicks = st.exitTicks + 1
        if st.exitTicks == 3 then
            r.trace("recovery", { reason = "alliance_exit_key_back", exitLoops = st.exitLoops })
            r.key("back", { afterMs = delay + 450 })
            return
        end
        if st.exitTicks >= 6 then
            return finishFlow(r, "alliance_complete")
        end
    end)

    return sEnter
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "alliance"` or `"mod_alliance"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` -> clean City HUD or `HOMING_FAILED`)
--   Phase 1: `alliance_solo_enter` (City HUD -> `hud_btn_alliance` -> Allied Hub / Territory / Unallied Join; handles Switch-Alliance `×`)
--   Phase 2: `alliance_solo_act` (Territory Warehouse claim `{ commit = true }` | Unallied Auto-Apply `{ commit = true }` | Help/Shop fallback)
--   Phase 3: `alliance_homing_exit` (mandatory Post-Homing cleanly back to City HUD -> `SUCC_EXIT (alliance_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local sp = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS or {}
    if sp.soloAllianceMode == "hub_gate" then
        if type(sp.seedCooldowns) == "table" and type(rt.markModuleCondition) == "function" then
            for modKey, cdSec in pairs(sp.seedCooldowns) do
                rt.markModuleCondition(modKey, "seeded", { cooldownSec = tonumber(cdSec) or 0 })
            end
        end
        if type(sp.seedPersist) == "table" then
            for k, v in pairs(sp.seedPersist) do
                if type(v) == "table" and v.offsetFromNowSec ~= nil then
                    nav.persistSet(rt, k, os.time() + math.floor(tonumber(v.offsetFromNowSec) or 0))
                else
                    nav.persistSet(rt, k, v)
                end
            end
        end
        local sGate = "alliance_solo_hub_gate"
        rt.state(sGate, function(r)
            local due, reason = M.hasAnyDueSubflow(r, anchors)
            r.trace("alliance_solo_hub_gate_eval", { due = due, reason = reason })
            r.succeed("alliance_solo_hub_gate:due=" .. tostring(due) .. ":reason=" .. tostring(reason))
        end)
        return sGate
    end
    if sp.soloAllianceMode == "pipeline" then
        if type(sp.seedCooldowns) == "table" and type(rt.markModuleCondition) == "function" then
            for modKey, cdSec in pairs(sp.seedCooldowns) do
                rt.markModuleCondition(modKey, "seeded", { cooldownSec = tonumber(cdSec) or 0 })
            end
        end
        if type(sp.seedPersist) == "table" then
            for k, v in pairs(sp.seedPersist) do
                if type(v) == "table" and v.offsetFromNowSec ~= nil then
                    nav.persistSet(rt, k, os.time() + math.floor(tonumber(v.offsetFromNowSec) or 0))
                else
                    nav.persistSet(rt, k, v)
                end
            end
        end
        local sPipeDone = "alliance_solo_pipeline_done"
        local sPipeEnter = M.registerAllianceFlow(rt, tracker, anchors, {
            prefix = "alliance_solo_pipe",
            nextState = sPipeDone,
            techCommit = sp.techCommit == true,
            maxTechDonations = tonumber(sp.maxTechDonations),
            maxShopBuys = tonumber(sp.maxShopBuys),
        })
        rt.state(sPipeDone, function(r)
            local techUntil = tonumber(nav.persistGet(r, "cond_cd:alliance.tech_donate")) or 0
            local techRem = techUntil > 0 and math.max(0, math.floor(techUntil - os.time())) or 0
            local whUntil = tonumber(nav.persistGet(r, "cond_cd:alliance.territory_warehouse")) or 0
            local whRem = whUntil > 0 and math.max(0, math.floor(whUntil - os.time())) or 0
            local pipeUntil = tonumber(nav.persistGet(r, "cond_cd:alliance_pipeline")) or 0
            local pipeRem = pipeUntil > 0 and math.max(0, math.floor(pipeUntil - os.time())) or 0
            local minDon = (type(r.getModuleParam) == "function"
                and tonumber(r.getModuleParam("alliance.tech_donate", "minDonationsToEnter", 20))) or 20
            local refCd = (type(r.getModuleParam) == "function"
                and tonumber(r.getModuleParam("alliance.tech_donate", "refillCooldownSec", nil))) or 21600
            local nextDue, nextReason = M.hasAnyDueSubflow(r, anchors)
            r.trace("alliance_solo_done", {
                outcome = "pipeline_complete",
                minDonationsToEnter = minDon,
                refillCooldownSec = refCd,
                techCooldownRemainingSec = techRem,
                whCooldownRemainingSec = whRem,
                pipelineCooldownRemainingSec = pipeRem,
                nextDue = nextDue,
                nextReason = nextReason,
            })
            r.succeed("alliance_solo_complete:min=" .. tostring(minDon) .. ":cd=" .. tostring(refCd)
                .. ":armed=" .. tostring(techRem > 0)
                .. ":whArmed=" .. tostring(whRem > 0)
                .. ":pipeArmed=" .. tostring(pipeRem > 0)
                .. ":nextDue=" .. tostring(nextDue))
        end)
        return sPipeEnter
    end

    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10

    local sHoming = "homing_to_city"
    local sEnter = "alliance_solo_enter"
    local sAct = "alliance_solo_act"
    local sExit = "alliance_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        enterTries = 0,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
        territoryTapped = false,
        warehouseOpened = false,
        warehouseClaimed = false,
        warehouseDone = false,
        joinTapped = false,
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.enterTries = 0
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
        st.territoryTapped = false
        st.warehouseOpened = false
        st.warehouseClaimed = false
        st.warehouseDone = false
        st.joinTapped = false
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps, arrowless splash key:back fallback!).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.enterTries = 0
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("alliance_pre_homing_city", { phase = "phase0" })
            end
            r.trace("alliance_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("alliance_homing_failed", { steps = st.homingSteps })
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

    -- Phase 1: Entry Driver -> City HUD -> Alliance Hub / Territory / Unallied Join (dismissing Switch-Alliance `温馨提示` via `×`!).
    rt.state(sEnter, function(r)
        if not nav.isOnCityOrWorldHud(r, anchors)
            and not (anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }))
            and not (anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
            and anchors.modal_alliance_switch_close_x
            and r.tapAnchor("modal_alliance_switch_close_x", { quiet = true, afterMs = delay + 550 }) then
            r.resetStagnation()
            r.trace("alliance_solo_dismiss_switch_modal", {})
            return
        end

        if isOnAllianceHub(r, anchors)
            or M.isTerritoryScreen(r, anchors)
            or M.isWarehouseModalOpen(r, anchors)
            or (anchors.alliance_join_screen_marker and r.exists("alliance_join_screen_marker", { quiet = true }))
            or select(1, sharedShop.isCurrencyHazardPresent(r, anchors, opts)) then
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("alliance_entered", {})
            end
            return sAct
        end

        if anchors.modal_alliance_welcome_banner
            and r.tapAnchor("modal_alliance_welcome_banner", { quiet = true, afterMs = delay + 900 }) then
            st.waitTicks = 0
            r.resetStagnation()
            r.trace("alliance_solo_welcome_open_list", {})
            return sAct
        end

        if nav.isInCity(r, anchors) then
            if st.enterTries >= 2 then
                st.outcome = "alliance_locked"
                r.trace("alliance_solo_locked", { reason = "hud_alliance_unavailable" })
                st.exitSteps = 0
                return sExit
            end
            st.enterTries = st.enterTries + 1
            if anchors.hud_btn_alliance
                and r.tapAnchor("hud_btn_alliance", { quiet = true, afterMs = delay + 800 }) then
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("alliance_solo_tap_hud", { attempt = st.enterTries })
                return
            end
            st.outcome = "alliance_locked"
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "alliance_locked"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 2: Territory Warehouse / Unallied Auto-Apply (`commit = true`!).
    rt.state(sAct, function(r)
        if not nav.isOnCityOrWorldHud(r, anchors)
            and not (anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }))
            and not (anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
            and anchors.modal_alliance_switch_close_x
            and r.tapAnchor("modal_alliance_switch_close_x", { quiet = true, afterMs = delay + 550 }) then
            r.resetStagnation()
            return
        end

        local hazardHit, hazardName = sharedShop.isCurrencyHazardPresent(r, anchors, opts)
        if hazardHit then
            st.outcome = "hazard_blocked"
            r.trace("alliance_hazard_blocked", { hazard = hazardName })
            st.exitSteps = 0
            return sExit
        end

        -- Unallied Join screen -> safe auto-apply (`{ commit = true }`, NEVER Create Alliance!)
        if anchors.alliance_join_screen_marker and r.exists("alliance_join_screen_marker", { quiet = true }) then
            local applyStatus = M.stepUnalliedAutoApply(r, anchors, tracker, st, {
                commit = true,
                delayMs = delay,
                paidHazardRects = opts.paidHazardRects,
                labelPrefix = "alliance_solo_apply",
            })
            st.outcome = applyStatus
            st.exitSteps = 0
            return sExit
        end

        -- Inside Territory or Warehouse -> run `stepTerritoryWarehouse` (`commit = true`!)
        if M.isWarehouseModalOpen(r, anchors) or M.isTerritoryScreen(r, anchors) then
            local whStatus = M.stepTerritoryWarehouse(r, anchors, tracker, st, {
                commit = true,
                delayMs = delay,
                paidHazardRects = opts.paidHazardRects,
                labelPrefix = "alliance_solo_wh",
            })
            if whStatus == "opened_warehouse" then
                st.waitTicks = 0
                return
            end
            st.outcome = whStatus
            st.exitSteps = 0
            return sExit
        end

        -- On Alliance Main Hub -> enter `联盟领地` (`btn_alliance_territory_tile`)!
        if isOnAllianceHub(r, anchors) then
            if not st.territoryTapped and anchors.btn_alliance_territory_tile
                and r.tapAnchor("btn_alliance_territory_tile", { quiet = true, afterMs = delay + 750 }) then
                st.territoryTapped = true
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("alliance_solo_open_territory", {})
                return
            end
            -- Territory tile absent -> fall back cleanly to Help-All screen or exit cleanly
            if anchors.btn_alliance_help_tile
                and r.tapAnchor("btn_alliance_help_tile", { quiet = true, afterMs = delay + 650 }) then
                st.waitTicks = 0
                st.outcome = "alliance_help_checked"
                st.exitSteps = 0
                return sExit
            end
            st.outcome = "alliance_hub_empty"
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "alliance_empty"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> close Warehouse / Territory / Hub cleanly back to City HUD -> SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("alliance_post_homing_city", { outcome = finalOutcome })
            end
            r.trace("alliance_solo_done", { outcome = finalOutcome })
            resetSoloState()
            r.succeed("alliance_solo_complete")
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("alliance_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        if M.isWarehouseModalOpen(r, anchors) then
            M.dismissWarehouseModal(r, anchors, tracker, delay)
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
