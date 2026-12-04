-- whiteout/mod_hero_equip.lua
-- M_hero Deepening: Lv.15+ Hero Gear (`英雄装备` / `ui_panel_hero_heroequipsubpanel`), Exclusive Gear Free Activation (`专属装备激活`),
-- Bounded Free XP Enhancement (`强化`), and Drill Camp Resonance (`英雄特训营` / `hero_train`) (Wave 56.65 / Ops Wave 30 / ISS-bc51e6f5).
-- Empirically verified on Lead `phone` (Furnace Lv.15 `1440x3200`, `wave30_phone_01..14.png`, `verifiedRuntimeEdges: 133`)
-- AND backward-compatible with Lv.<15 `mumu1`/`mumu2` (`hero_detail_tab_equip_locked` padlock -> `hero_equip_not_unlocked` 6h `rt.persist` cooldown!).
-- P0 ZERO-SPEND & ANTI-UNLOAD IRON LAW (NON-NEGOTIABLE):
--   1. NEVER tap left-side `一键脱下` (`BtnUnload`, `[125..685, 2780..2945]`) on `装备` subpanel!
--   2. NEVER tap `穿戴列表` blue `前往获取` (routes to paid packs/shop!) — immediately close `穿戴列表` via `BtnClose` X!
--   3. NEVER tap top-right diamond `+`, paid cash packs (`英雄装备特惠` US$4.99), `获取更多`, `购买并使用`, Essence Stone / diamond buy,
--      or Drill Camp Rows 2-3 grey padlock 🔒 paid slots (`y >= 2600`) (`>= 24px` exclusion!).
--   4. EVERY irreversible equip / exclusive activation / free XP enhance / Drill Camp assign tap passes
--      `{ commit = true }` + `r.captureEvidence("hero_equip_before_commit")` and emits strictly ONE yield event
--      (`hero_gear_equipped` OR `hero_equip_enhanced` OR `hero_drill_assigned`).
--   5. 100% `gmEngine 1.4.0` Clean-VM Ready (`nav.persistGet` / `nav.persistSet`, ZERO `_G.GM_*` globals!).
--   6. PR #48 3-Phase Homing Solo Driver (`M.registerSoloTestFlow`) active strictly when `soloModule == "hero_equip"` or `"mod_hero_equip"`.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk.

local nav = require("whiteout.common_nav")

local M = {}

local DRILL_COOLDOWN_SEC = 14400       -- 4h
local EQUIP_ACTIVE_COOLDOWN_SEC = 7200 -- 2h after real equip/enhance
local EQUIP_EMPTY_COOLDOWN_SEC = 10800 -- 3h when equipped & empty
local EQUIP_LOCKED_COOLDOWN_SEC = 21600 -- 6h on Lv.<15 padlock
local MAX_FREE_ENHANCES_PER_VISIT = 2

local HERO_SPEND_HAZARDS = {
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "btn_diamond_instant_yellow",
    "btn_instant_finish_diamond_bottom",
    "modal_get_more_header",
    "modal_hire_builder_queue",
    -- Note: dedicated `btn_buy_use_yellow` anchor requires live-device `anchor_extract`;
    -- covered today by `btn_diamond_instant_yellow` + `modal_get_more_header` + geometric guards.
}

-- On verified `专属装备激活` / `穿戴列表` popups, omit generic blue `modal_get_more_header` while keeping ALL
-- real spend/diamond/cash anchors 100% armed!
local HERO_POPUP_SPEND_HAZARDS = {
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "btn_diamond_instant_yellow",
    "btn_instant_finish_diamond_bottom",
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

function M.isExclusiveGearPopupOpen(r, anchors)
    if not anchors or not anchors.hero_equip_exclusive_popup_marker then return false end
    return r.exists("hero_equip_exclusive_popup_marker", { quiet = true })
end

function M.isWearListPopupOpen(r, anchors)
    if not anchors or not anchors.hero_equip_wear_list_popup_marker then return false end
    return r.exists("hero_equip_wear_list_popup_marker", { quiet = true })
end

function M.isHeroEquipSubpanelOpen(r, anchors)
    if not anchors or not anchors.hero_equip_subpanel_marker then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return r.exists("hero_equip_subpanel_marker", { quiet = true })
end

function M.isSpendHazardPresent(r, anchors, opts)
    opts = opts or {}
    if not anchors then return false, nil end
    local onSafePopup = M.isExclusiveGearPopupOpen(r, anchors) or M.isWearListPopupOpen(r, anchors)
    local list = opts.hazardAnchors or (onSafePopup and HERO_POPUP_SPEND_HAZARDS or HERO_SPEND_HAZARDS)
    for i = 1, #list do
        local name = list[i]
        if not (onSafePopup and name == "modal_get_more_header")
            and anchors[name] and r.exists(name, { quiet = true }) then
            return true, name
        end
    end
    return false, nil
end

local function isSafeHeroEquipTap(r, tx, ty, opts)
    opts = opts or {}
    local sx, sy = r.getScale()
    sx = sx or 1.0
    sy = sy or 1.0
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)

    -- Hard P0 guard #1: NEVER touch top-right diamond balance / `+` corner (`[1040..1440, 0..260]`).
    local dx1, dy1 = r.mapPoint(1040, 0, "top_right")
    local dx2, dy2 = r.mapPoint(1440, 260, "top_right")
    if pointToRectDist(tx, ty, { dx1, dy1, dx2, dy2 }) < safeMargin then
        return false, "top_right_diamond_plus_zone"
    end

    -- Hard P0 guard #2: On Hero Gear (`装备`) subpanel, NEVER touch left-side `一键脱下` (`BtnUnload`, `[125..685, 2780..2945]`).
    if opts.inGearTab then
        local ux1, uy1 = r.mapPoint(125, 2780, "bottom_left")
        local ux2, uy2 = r.mapPoint(685, 2945, "bottom_left")
        if pointToRectDist(tx, ty, { ux1, uy1, ux2, uy2 }) < safeMargin then
            return false, "hero_gear_btn_unload_forbidden"
        end
    end

    -- Hard P0 guard #3: On Drill Camp (`hero_drill_screen_marker` is bottom-anchored), NEVER tap Rows 2-3
    -- locked grey padlock 🔒 slots (`y >= 2600` @ 3200h -> bottom-mapped cleanly across 20:9, 16:9, and 720p!).
    if opts.inDrillCamp then
        local _, lockRowY = r.mapPoint(720, 2600, "bottom")
        if ty >= lockRowY then
            return false, "drill_locked_padlock_row"
        end
    end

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

function M.isDrillCampScreen(r, anchors)
    if not anchors or not anchors.hero_drill_screen_marker then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return r.exists("hero_drill_screen_marker", { quiet = true })
end

function M.isHeroDetailScreen(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return (anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
        or (anchors.hero_detail_tab_attr_3tab and r.exists("hero_detail_tab_attr_3tab", { quiet = true }))
        or false
end

function M.isEquipTabLocked(r, anchors)
    if not anchors or not anchors.hero_detail_tab_equip_locked then return false end
    return r.exists("hero_detail_tab_equip_locked", { quiet = true })
end

function M.isAnyHeroEquipWorkScreen(r, anchors)
    return M.isDrillCampScreen(r, anchors)
        or M.isHeroDetailScreen(r, anchors)
        or M.isHeroEquipSubpanelOpen(r, anchors)
        or M.isExclusiveGearPopupOpen(r, anchors)
        or M.isWearListPopupOpen(r, anchors)
end

local function isCooldownReady(r, key, sec)
    local lastTs = tonumber(nav.persistGet(r, key)) or 0
    if lastTs <= 0 then return true end
    return (os.time() - lastTs) >= sec
end

local function tapHeroListFirstHero(r, delayMs)
    local tx, ty = r.mapPoint(215, 620, "top_left")
    return r.tap(tx, ty, {
        raw = true,
        label = "hero_equip_open_first_hero",
        afterMs = delayMs + 900,
    })
end

-- Wave 56.65 (ISS-fa642302): Prefer an actually matched white close-X (`modal_upgrade_close_x` / `modal_close_x_mid`)
-- FIRST over any body-marker `tapOffset` when closing `专属装备激活` / `穿戴列表` popups!
local function closeVerifiedHeroPopup(r, anchors, popupAnchor, waitMs)
    if anchors and anchors.modal_upgrade_close_x and r.exists("modal_upgrade_close_x", { quiet = true })
        and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = waitMs }) then
        return true, "modal_upgrade_close_x"
    end
    if anchors and anchors.modal_close_x_mid and r.exists("modal_close_x_mid", { quiet = true })
        and r.tapAnchor("modal_close_x_mid", { quiet = true, afterMs = waitMs }) then
        return true, "modal_close_x_mid"
    end
    if popupAnchor and anchors and anchors[popupAnchor]
        and r.tapAnchor(popupAnchor, { quiet = true, afterMs = waitMs }) then
        return true, popupAnchor
    end
    r.key("back", { afterMs = waitMs })
    return true, "key_back"
end

-- Executes ONE bounded, fail-closed Lv.15+ Hero Gear / Exclusive Gear / Free XP Enhance / Drill Camp step (`commit = true`!).
-- Returns: status ("dry_commit" | "gear_equipped" | "gear_enhanced" | "drill_assigned" | "popup_opened" | "popup_closed"
--                  | "tab_switched" | "drill_slots_full" | "equip_locked" | "equip_empty" | "hazard_blocked" | "waiting"), detail.
function M.stepDrillOrEquip(r, anchors, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "hero_equip")
    local maxFreeEnhances = tonumber(opts.maxFreeEnhances) or MAX_FREE_ENHANCES_PER_VISIT

    state.drillAssigned = state.drillAssigned or 0
    state.gearEquipped = state.gearEquipped or 0
    state.gearEnhanced = state.gearEnhanced or 0

    -- 0. Hard P0 Spend Hazard Shield (FAIL-CLOSED!)
    local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("hero_equip_hazard_blocked", { hazard = hazardName })
        return "hazard_blocked", hazardName
    end

    -- 1. If `穿戴列表` (`没有可穿戴的装备` + dangerous `前往获取`) is open -> IMMEDIATELY close via matched close-X!
    if M.isWearListPopupOpen(r, anchors) then
        local _, via = closeVerifiedHeroPopup(r, anchors, "hero_equip_wear_list_popup_marker", delayMs + 550)
        r.resetStagnation()
        r.trace("hero_equip_close_wear_list", { via = via })
        return "popup_closed", via
    end

    -- 2. If `专属装备激活` (`hero_equip_exclusive_popup_marker`) is open:
    --    Tap blue FREE `激活` (`hero_equip_exclusive_btn_activate`) with `{ commit = true }` + evidence; otherwise close cleanly!
    if M.isExclusiveGearPopupOpen(r, anchors) then
        if not state.exclusiveActivated and anchors.hero_equip_exclusive_btn_activate then
            local px, py, m = r.find("hero_equip_exclusive_btn_activate", { quiet = true })
            if px then
                local spec = anchors.hero_equip_exclusive_btn_activate
                local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                local oy = (spec.tapOffset and spec.tapOffset[2]) or -13
                local tx, ty = px + ox * sx, py + oy * sy
                local safeOk, unsafeReason = isSafeHeroEquipTap(r, tx, ty, opts)
                if not safeOk then
                    r.trace("hero_equip_hazard_blocked", { reason = unsafeReason, anchor = "hero_equip_exclusive_btn_activate" })
                    return "hazard_blocked", unsafeReason
                end
                if type(r.captureEvidence) == "function"
                    and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                        or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                    r.captureEvidence("hero_equip_before_commit", {
                        anchor = "hero_equip_exclusive_btn_activate",
                        x = math.floor(tx + 0.5),
                        y = math.floor(ty + 0.5),
                    })
                end
                local ok, tag = nav.commitSpend(r, opts.equipEconomyItemId or "outcome.hero_growth", {
                    context = "hero_equip",
                    anchor = "hero_equip_exclusive_btn_activate",
                    tapFn = function()
                        return r.tap(tx, ty, {
                            raw = true,
                            commit = commitFlag,
                            anchor = "hero_equip_exclusive_btn_activate",
                            label = labelPrefix .. "_activate_exclusive_gear",
                            afterMs = delayMs + 950,
                        })
                    end,
                })
                if not ok and tag ~= "tap_failed" then
                    r.trace("hero_equip_hazard_blocked", {
                        reason = "economy_policy:" .. tostring(tag),
                        anchor = "hero_equip_exclusive_btn_activate",
                    })
                    return "hazard_blocked", "economy_policy:" .. tostring(tag)
                end
                if ok then
                    r.resetStagnation()
                    if tag == "dry_commit" then
                        r.trace("hero_equip_dry_commit", {
                            anchor = "hero_equip_exclusive_btn_activate",
                            x = math.floor(tx + 0.5),
                            y = math.floor(ty + 0.5),
                        })
                        return "dry_commit", "hero_equip_exclusive_btn_activate"
                    end
                    state.exclusiveActivated = true
                    state.gearEquipped = state.gearEquipped + 1
                    if summary then
                        summary.heroGearEquipped = (summary.heroGearEquipped or 0) + 1
                        summary.heroGearUpgrades = (summary.heroGearUpgrades or 0) + 1
                    end
                    nav.persistSet(r, "hero_equip_ts", os.time())
                    r.trace("hero_gear_equipped", {
                        anchor = "hero_equip_exclusive_btn_activate",
                        kind = "exclusive_gear_activate",
                        count = state.gearEquipped,
                    })
                    return "gear_equipped", "hero_equip_exclusive_btn_activate"
                end
            end
        end
        -- Shards not ready or already activated -> close popup cleanly via matched close-X!
        state.exclusiveChecked = true
        local _, via = closeVerifiedHeroPopup(r, anchors, "hero_equip_exclusive_popup_marker", delayMs + 550)
        r.resetStagnation()
        r.trace("hero_equip_close_exclusive_popup", { via = via })
        return "popup_closed", via
    end

    -- 3. Inside `装备` (`ui_panel_hero_heroequipsubpanel`, verified by `hero_equip_subpanel_marker`):
    --    Priority A: Active `快速穿戴` (`BtnQuickLoad` right side `(1033, 2865)`, strictly `>= 348px` clear of left P0 `BtnUnload`!)
    --                detected empirically when `hero_equip_btn_quick_load_grey` is ABSENT!
    --    Priority B: Exclusive Gear red dot (`hero_equip_exclusive_red_dot` -> opens `专属装备激活`).
    --    Priority C: Bounded Free XP Enhancement (`opts.safeEnhanceAnchors`, max `2` steps, strictly zero-spend!).
    --    Priority D: All equipped & idle -> persist 3h `rt.persist` cooldown & emit `hero_equip_empty`!
    if M.isHeroEquipSubpanelOpen(r, anchors) then
        local quickLoadDisabled = anchors.hero_equip_btn_quick_load_grey
            and r.exists("hero_equip_btn_quick_load_grey", { quiet = true })
        state.equipSubpanelStableTicks = (state.equipSubpanelStableTicks or 0) + 1

        -- Post-tap verification for `快速穿戴`: ONLY credit `heroGearUpgrades` / `heroGearEquipped` once the
        -- next frame confirms `hero_equip_btn_quick_load_grey` appeared (or positive anchor cleared) — prevents
        -- blind taps on lag frames from falsely clearing `explore_defeat_until_ts`!
        local quickLoadActiveAnchor = type(opts.quickLoadActiveAnchor) == "string"
            and opts.quickLoadActiveAnchor
            or (anchors["hero_equip_btn_quick_load"] and "hero_equip_btn_quick_load" or nil)
        if state.quickLoadVerifyPending then
            state.quickLoadVerifyPending = false
            local activeGone = quickLoadActiveAnchor and anchors[quickLoadActiveAnchor]
                and not r.exists(quickLoadActiveAnchor, { quiet = true })
            local dotCleared = state.quickLoadHadExclusiveDot == true
                and not (anchors.hero_equip_exclusive_red_dot
                    and r.exists("hero_equip_exclusive_red_dot", { quiet = true }))
            if quickLoadDisabled or activeGone or dotCleared then
                state.gearEquipped = state.gearEquipped + 1
                if summary then
                    summary.heroGearEquipped = (summary.heroGearEquipped or 0) + 1
                    summary.heroGearUpgrades = (summary.heroGearUpgrades or 0) + 1
                end
                nav.persistSet(r, "hero_equip_ts", os.time())
                r.trace("hero_gear_equipped", {
                    anchor = "hero_equip_btn_quick_load",
                    kind = "quick_load",
                    verified = true,
                    count = state.gearEquipped,
                })
                return "gear_equipped", "hero_equip_btn_quick_load"
            end
            r.trace("hero_equip_quick_load_unverified", {
                quickLoadDisabled = quickLoadDisabled == true,
            })
        end

        if not quickLoadDisabled and not state.quickLoadTried then
            local qx, qy = nil, nil
            if quickLoadActiveAnchor and anchors[quickLoadActiveAnchor] then
                -- Positive lossless anchor present: require positive match (never blind-tap!).
                local px, py, m = r.find(quickLoadActiveAnchor, { quiet = true })
                if px then
                    local spec = anchors[quickLoadActiveAnchor]
                    local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                    local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                    local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                    local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                    qx, qy = px + ox * sx, py + oy * sy
                end
            else
                -- Positive `hero_equip_btn_quick_load` anchor not yet extracted: guard against transition frames
                -- by requiring the `装备` subpanel to stay settled for >= 2 ticks before tapping!
                if state.equipSubpanelStableTicks < 2 then
                    r.sleep(250)
                    return "quick_load_settling", "wait_subpanel_settle"
                end
                qx, qy = r.mapPoint(1033, 2865, "bottom_right")
            end

            if qx and qy then
                local safeOk, unsafeReason = isSafeHeroEquipTap(r, qx, qy, {
                    inGearTab = true,
                    minSafeMarginPx = opts.minSafeMarginPx,
                    paidHazardRects = opts.paidHazardRects,
                })
                if not safeOk then
                    r.trace("hero_equip_hazard_blocked", { reason = unsafeReason, anchor = "btn_quick_load" })
                    return "hazard_blocked", unsafeReason
                end
                if type(r.captureEvidence) == "function"
                    and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                        or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                    r.captureEvidence("hero_equip_before_commit", {
                        anchor = "hero_equip_btn_quick_load",
                        x = math.floor(qx + 0.5),
                        y = math.floor(qy + 0.5),
                    })
                end
                state.quickLoadHadExclusiveDot = (anchors.hero_equip_exclusive_red_dot
                    and r.exists("hero_equip_exclusive_red_dot", { quiet = true })) == true
                local ok, tag = nav.commitSpend(r, opts.equipEconomyItemId or "outcome.hero_growth", {
                    context = "hero_equip",
                    anchor = "hero_equip_btn_quick_load",
                    tapFn = function()
                        return r.tap(qx, qy, {
                            raw = true,
                            commit = commitFlag,
                            anchor = "hero_equip_btn_quick_load",
                            label = labelPrefix .. "_btn_quick_load",
                            afterMs = delayMs + 850,
                        })
                    end,
                })
                if not ok and tag ~= "tap_failed" then
                    r.trace("hero_equip_hazard_blocked", {
                        reason = "economy_policy:" .. tostring(tag),
                        anchor = "hero_equip_btn_quick_load",
                    })
                    return "hazard_blocked", "economy_policy:" .. tostring(tag)
                end
                if ok then
                    r.resetStagnation()
                    if tag == "dry_commit" then
                        r.trace("hero_equip_dry_commit", {
                            anchor = "hero_equip_btn_quick_load",
                            x = math.floor(qx + 0.5),
                            y = math.floor(qy + 0.5),
                        })
                        return "dry_commit", "hero_equip_btn_quick_load"
                    end
                    state.quickLoadTried = true
                    state.quickLoadVerifyPending = true
                    r.trace("hero_equip_quick_load_tapped", {
                        anchor = "hero_equip_btn_quick_load",
                        x = math.floor(qx + 0.5),
                        y = math.floor(qy + 0.5),
                    })
                    return "quick_load_pending", "hero_equip_btn_quick_load"
                end
            end
        end

        if not state.exclusiveChecked and not state.exclusiveActivated
            and anchors.hero_equip_exclusive_red_dot
            and r.exists("hero_equip_exclusive_red_dot", { quiet = true }) then
            if r.tapAnchor("hero_equip_exclusive_red_dot", { quiet = true, afterMs = delayMs + 850 }) then
                r.resetStagnation()
                r.trace("hero_equip_open_exclusive_gear", {})
                return "popup_opened", "hero_equip_exclusive_red_dot"
            end
        end

        if state.gearEnhanced < maxFreeEnhances and type(opts.safeEnhanceAnchors) == "table" then
            for i = 1, #opts.safeEnhanceAnchors do
                local ea = opts.safeEnhanceAnchors[i]
                local spec = anchors and anchors[ea]
                if spec then
                    local px, py, m = r.find(ea, { quiet = true })
                    if px then
                        local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                        local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                        local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                        local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                        local tx, ty = px + ox * sx, py + oy * sy
                        local safeOk, unsafeReason = isSafeHeroEquipTap(r, tx, ty, {
                            inGearTab = true,
                            minSafeMarginPx = opts.minSafeMarginPx,
                            paidHazardRects = opts.paidHazardRects,
                        })
                        if not safeOk then
                            r.trace("hero_equip_hazard_blocked", { reason = unsafeReason, anchor = ea })
                            return "hazard_blocked", unsafeReason
                        end
                        if type(r.captureEvidence) == "function"
                            and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                                or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                            r.captureEvidence("hero_equip_before_commit", {
                                anchor = ea,
                                x = math.floor(tx + 0.5),
                                y = math.floor(ty + 0.5),
                            })
                        end
                        local ok, tag = nav.commitSpend(r, opts.economyItemId or "item.hero_gear_stone", {
                            context = "hero_equip",
                            anchor = ea,
                            tapFn = function()
                                return r.tap(tx, ty, {
                                    raw = true,
                                    commit = commitFlag,
                                    anchor = ea,
                                    label = labelPrefix .. "_enhance_" .. ea,
                                    afterMs = delayMs + 750,
                                })
                            end,
                        })
                        if not ok and tag ~= "tap_failed" then
                            r.trace("hero_equip_hazard_blocked", {
                                reason = "economy_policy:" .. tostring(tag),
                                anchor = ea,
                            })
                            return "hazard_blocked", "economy_policy:" .. tostring(tag)
                        end
                        if ok then
                            r.resetStagnation()
                            if tag == "dry_commit" then
                                r.trace("hero_equip_dry_commit", { anchor = ea })
                                return "dry_commit", ea
                            end
                            state.gearEnhanced = state.gearEnhanced + 1
                            if summary then
                                summary.heroGearUpgrades = (summary.heroGearUpgrades or 0) + 1
                            end
                            nav.persistSet(r, "hero_equip_ts", os.time())
                            r.trace("hero_equip_enhanced", { anchor = ea, count = state.gearEnhanced })
                            return "gear_enhanced", ea
                        end
                    end
                end
            end
        end

        nav.persistSet(r, "hero_equip_ts", os.time())
        r.trace("hero_equip_empty", {
            quickLoadDisabled = quickLoadDisabled == true,
            equipped = state.gearEquipped,
            enhanced = state.gearEnhanced,
            cooldownSec = EQUIP_EMPTY_COOLDOWN_SEC,
        })
        return "equip_empty", "no_free_gear_action"
    end

    -- 4. On Hero Detail (`hero_detail_tab_attr*`): check Lv.<15 `装备` padlock (`hero_detail_tab_equip_locked`) FIRST,
    --    then tap unlocked `装备` tab (`hero_detail_tab_equip_unlocked`) to enter `ui_panel_hero_heroequipsubpanel`!
    if M.isHeroDetailScreen(r, anchors) then
        if M.isEquipTabLocked(r, anchors) then
            nav.persistSet(r, "hero_equip_ts", os.time())
            r.trace("hero_equip_not_unlocked", {
                reason = "equip_tab_padlock_lv15",
                cooldownSec = EQUIP_LOCKED_COOLDOWN_SEC,
            })
            return "equip_locked", "equip_tab_padlock_lv15"
        end
        if not state.equipTabTapped and anchors.hero_detail_tab_equip_unlocked
            and r.exists("hero_detail_tab_equip_unlocked", { quiet = true }) then
            if r.tapAnchor("hero_detail_tab_equip_unlocked", { quiet = true, afterMs = delayMs + 850 }) then
                state.equipTabTapped = true
                r.resetStagnation()
                r.trace("hero_equip_switch_tab", {})
                return "tab_switched", "hero_detail_tab_equip_unlocked"
            end
        end
        -- Lv.<15 hero detail without an unlocked `装备` tab -> graceful 6h cooldown!
        nav.persistSet(r, "hero_equip_ts", os.time())
        r.trace("hero_equip_not_unlocked", {
            reason = "equip_tab_absent_or_locked",
            cooldownSec = EQUIP_LOCKED_COOLDOWN_SEC,
        })
        return "equip_locked", "equip_tab_absent_or_locked"
    end

    -- 5. Inside `英雄特训营` (`hero_drill_screen_marker`): assign strictly FREE Row-1 white `+` slot (`btn_hero_drill_empty_plus`)!
    if M.isDrillCampScreen(r, anchors) then
        if anchors.btn_hero_drill_empty_plus then
            local px, py, m = r.find("btn_hero_drill_empty_plus", { quiet = true })
            if px then
                local spec = anchors.btn_hero_drill_empty_plus
                local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
                local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
                local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                local tx, ty = px + ox * sx, py + oy * sy
                local safeOk, unsafeReason = isSafeHeroEquipTap(r, tx, ty, {
                    inDrillCamp = true,
                    minSafeMarginPx = opts.minSafeMarginPx,
                    paidHazardRects = opts.paidHazardRects,
                })
                if not safeOk then
                    r.trace("hero_equip_hazard_blocked", { reason = unsafeReason, anchor = "btn_hero_drill_empty_plus" })
                    return "hazard_blocked", unsafeReason
                end
                if type(r.captureEvidence) == "function"
                    and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                        or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                    r.captureEvidence("hero_equip_before_commit", {
                        anchor = "btn_hero_drill_empty_plus",
                        x = math.floor(tx + 0.5),
                        y = math.floor(ty + 0.5),
                    })
                end
                local ok, tag = r.tap(tx, ty, {
                    raw = true,
                    commit = commitFlag,
                    anchor = "btn_hero_drill_empty_plus",
                    label = labelPrefix .. "_btn_hero_drill_empty_plus",
                    afterMs = delayMs + 800,
                })
                if ok then
                    r.resetStagnation()
                    if tag == "dry_commit" then
                        r.trace("hero_drill_dry_commit", {
                            anchor = "btn_hero_drill_empty_plus",
                            x = math.floor(tx + 0.5),
                            y = math.floor(ty + 0.5),
                        })
                        return "dry_commit", "btn_hero_drill_empty_plus"
                    end
                    state.drillAssigned = state.drillAssigned + 1
                    if summary then
                        summary.heroDrillAssigned = (summary.heroDrillAssigned or 0) + 1
                    end
                    r.trace("hero_drill_assigned", { count = state.drillAssigned })
                    return "drill_assigned", "btn_hero_drill_empty_plus"
                end
            end
        end

        nav.persistSet(r, "hero_drill_ts", os.time())
        r.trace("drill_slots_full", { assigned = state.drillAssigned })
        return "drill_slots_full", "row1_full"
    end

    return "waiting", "not_on_drill_or_detail"
end

-- Helper: exits any Hero Gear popup (`专属装备激活`/`穿戴列表`), Hero Detail / Drill Camp, and Hero Hall cleanly back to City HUD.
local function exitHeroEquipStep(r, anchors, tracker, delay)
    if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
        return true, "city_hud"
    end
    if M.isWearListPopupOpen(r, anchors) then
        closeVerifiedHeroPopup(r, anchors, "hero_equip_wear_list_popup_marker", delay + 550)
        tracker._closeXStreak = 0
        r.resetStagnation()
        return false, "close_wear_list"
    end
    if M.isExclusiveGearPopupOpen(r, anchors) then
        closeVerifiedHeroPopup(r, anchors, "hero_equip_exclusive_popup_marker", delay + 550)
        tracker._closeXStreak = 0
        r.resetStagnation()
        return false, "close_exclusive_popup"
    end
    if anchors.modal_upgrade_close_x and r.exists("modal_upgrade_close_x", { quiet = true })
        and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 500 }) then
        tracker._closeXStreak = 0
        r.resetStagnation()
        return false, "close_x"
    end
    if anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true })
        and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 650 }) then
        tracker._closeXStreak = 0
        r.resetStagnation()
        return false, "back_arrow"
    end
    if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
        return false, "nav_back"
    end
    return false, "waiting"
end

-- Registers periodic low-priority Lv.15+ Hero Gear & Drill Camp check (`loop_hero_equip_*`) for `mod_autoloop`.
function M.registerHeroEquipFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "loop_hero_equip"
    local nextState = opts.nextState
    local summary = opts.summary
    local onDone = opts.onDone
    local delay = (tracker and tracker.actionDelayMs) or 650

    local sEnter = prefix .. "_enter"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local st = {
        enterTries = 0,
        heroOpened = false,
        drillTapped = false,
        waitTicks = 0,
        actSteps = 0,
        exitTicks = 0,
        exitIdleSteps = 0,
        backSettleTicks = 0,
        outcome = "unknown",
        work = {
            drillAssigned = 0,
            gearEquipped = 0,
            gearEnhanced = 0,
            equipTabTapped = false,
            quickLoadTried = false,
            quickLoadVerifyPending = false,
            quickLoadHadExclusiveDot = false,
            equipSubpanelStableTicks = 0,
            exclusiveChecked = false,
            exclusiveActivated = false,
        },
    }

    local function resetFlow()
        st.enterTries = 0
        st.heroOpened = false
        st.drillTapped = false
        st.waitTicks = 0
        st.actSteps = 0
        st.exitTicks = 0
        st.exitIdleSteps = 0
        st.backSettleTicks = 0
        st.outcome = "unknown"
        st.work.drillAssigned = 0
        st.work.gearEquipped = 0
        st.work.gearEnhanced = 0
        st.work.equipTabTapped = false
        st.work.quickLoadTried = false
        st.work.quickLoadVerifyPending = false
        st.work.quickLoadHadExclusiveDot = false
        st.work.equipSubpanelStableTicks = 0
        st.work.exclusiveChecked = false
        st.work.exclusiveActivated = false
    end

    local function finish(r, reason)
        local finalReason = reason or st.outcome or "hero_equip_done"
        local cdSec = EQUIP_EMPTY_COOLDOWN_SEC
        if finalReason == "equip_locked" then
            cdSec = EQUIP_LOCKED_COOLDOWN_SEC
        elseif (st.work.gearEquipped + st.work.gearEnhanced) > 0 then
            cdSec = EQUIP_ACTIVE_COOLDOWN_SEC
        end
        r.trace("hero_equip_done", {
            reason = finalReason,
            drillAssigned = st.work.drillAssigned,
            gearEquipped = st.work.gearEquipped,
            gearEnhanced = st.work.gearEnhanced,
            cooldownSec = cdSec,
        })
        if type(onDone) == "function" then
            onDone(r, finalReason, st.work.drillAssigned, st.work.gearEquipped + st.work.gearEnhanced, cdSec)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("hero_equip_complete")
    end

    rt.state(sEnter, function(r)
        if select(1, M.isSpendHazardPresent(r, anchors, opts)) then
            st.outcome = "hazard_blocked"
            st.exitTicks = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end
        if M.isAnyHeroEquipWorkScreen(r, anchors) then
            st.waitTicks = 0
            st.actSteps = 0
            return sAct
        end
        if anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }) then
            -- Priority 1: Check Lv.15+ Hero Gear (`装备` tab on lead Hero #1) when cooldown ready!
            if not st.heroOpened and isCooldownReady(r, "hero_equip_ts", EQUIP_ACTIVE_COOLDOWN_SEC) then
                st.heroOpened = true
                st.waitTicks = 0
                tapHeroListFirstHero(r, delay)
                r.resetStagnation()
                r.trace("hero_equip_open_lead_hero", {})
                return
            end
            -- Priority 2: Drill Camp (`特训营`) free Row-1 resonance check when cooldown ready!
            if not st.drillTapped and isCooldownReady(r, "hero_drill_ts", DRILL_COOLDOWN_SEC)
                and anchors.btn_hero_drill_camp_entry
                and r.tapAnchor("btn_hero_drill_camp_entry", { quiet = true, afterMs = delay + 750 }) then
                st.drillTapped = true
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("hero_equip_open_drill_camp", {})
                return
            end
            st.outcome = "equip_empty"
            nav.persistSet(r, "hero_equip_ts", os.time())
            st.exitTicks = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end
        if nav.isInCity(r, anchors) and anchors.hud_btn_hero then
            if st.enterTries >= 2 then
                return finish(r, "hero_locked")
            end
            st.enterTries = st.enterTries + 1
            if r.tapAnchor("hud_btn_hero", { quiet = true, afterMs = delay + 950 }) then
                st.waitTicks = 0
                r.resetStagnation()
                return
            end
        end
        st.waitTicks = st.waitTicks + 1
        local maxWait = (st.enterTries >= 1 or st.heroOpened or st.drillTapped) and 10 or 4
        if st.waitTicks >= maxWait then
            st.outcome = "equip_empty"
            st.exitTicks = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end
        if st.waitTicks == 4 or st.waitTicks == 8 then
            r.heartbeat("hero_equip_open_transition")
        end
        r.sleep(450)
    end)

    rt.state(sAct, function(r)
        st.actSteps = st.actSteps + 1
        if st.actSteps > 10 then
            st.outcome = (st.work.gearEquipped + st.work.gearEnhanced) > 0 and "gear_equipped" or "equip_empty"
            nav.persistSet(r, "hero_equip_ts", os.time())
            st.exitTicks = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end
        local status, detail = M.stepDrillOrEquip(r, anchors, tracker, st.work, {
            summary = summary,
            commit = true,
            delayMs = delay,
            labelPrefix = "hero_equip",
        })
        if status == "tab_switched" or status == "popup_opened" or status == "popup_closed"
            or status == "gear_enhanced" or status == "quick_load_settling" or status == "quick_load_pending" then
            st.waitTicks = 0
            return
        end
        if status == "gear_equipped" then
            st.outcome = "gear_equipped"
            st.exitTicks = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end
        if status == "dry_commit" or status == "drill_assigned" or status == "drill_slots_full"
            or status == "equip_locked" or status == "equip_empty" or status == "hazard_blocked" then
            st.outcome = status
            r.trace("hero_equip_act_finish", { outcome = status, detail = detail })
            st.exitTicks = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end
        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "equip_empty"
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
            r.heartbeat("hero_equip_city_return_settle")
            r.sleep(450)
            return
        end
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks > 14 then
            return finish(r, st.outcome or "exit_timeout")
        end
        local _, exitTag = exitHeroEquipStep(r, anchors, tracker, delay)
        if exitTag == "back_arrow" then
            st.backSettleTicks = 3
            st.exitIdleSteps = 0
        elseif exitTag == "waiting" and not nav.isOnCityOrWorldHud(r, anchors) then
            st.exitIdleSteps = st.exitIdleSteps + 1
            if st.exitIdleSteps >= 4 then
                st.exitIdleSteps = 0
                r.key("back", { afterMs = delay + 550 })
                r.resetStagnation()
            else
                r.sleep(450)
            end
        else
            st.exitIdleSteps = 0
        end
    end)

    return sEnter
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "hero_equip"` or `"mod_hero_equip"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with settle -> clean City HUD or `HOMING_FAILED`)
--   Phase 1: `hero_equip_solo_enter` (City HUD -> Hero Hall -> Lead Hero Detail -> `装备` subpanel, OR Drill Camp)
--   Phase 2: `hero_equip_solo_act` (`M.stepDrillOrEquip(..., { commit = true })` with `captureEvidence("hero_equip_before_commit")`)
--   Phase 3: `hero_equip_homing_exit` (mandatory Post-Homing cleanly back to City HUD -> `SUCC_EXIT (hero_equip_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 14

    local sHoming = "homing_to_city"
    local sEnter = "hero_equip_solo_enter"
    local sAct = "hero_equip_solo_act"
    local sExit = "hero_equip_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        homingSettleTicks = 0,
        enterTries = 0,
        heroOpened = false,
        drillTapped = false,
        waitTicks = 0,
        actSteps = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        backSettleTicks = 0,
        outcome = "unknown",
        work = {
            drillAssigned = 0,
            gearEquipped = 0,
            gearEnhanced = 0,
            equipTabTapped = false,
            quickLoadTried = false,
            quickLoadVerifyPending = false,
            quickLoadHadExclusiveDot = false,
            equipSubpanelStableTicks = 0,
            exclusiveChecked = false,
            exclusiveActivated = false,
        },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.homingSettleTicks = 0
        st.enterTries = 0
        st.heroOpened = false
        st.drillTapped = false
        st.waitTicks = 0
        st.actSteps = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.backSettleTicks = 0
        st.outcome = "unknown"
        st.work.drillAssigned = 0
        st.work.gearEquipped = 0
        st.work.gearEnhanced = 0
        st.work.equipTabTapped = false
        st.work.quickLoadTried = false
        st.work.quickLoadVerifyPending = false
        st.work.quickLoadHadExclusiveDot = false
        st.work.equipSubpanelStableTicks = 0
        st.work.exclusiveChecked = false
        st.work.exclusiveActivated = false
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps, arrowless splash key:back fallback!).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.homingSettleTicks = 0
            st.enterTries = 0
            st.heroOpened = false
            st.drillTapped = false
            st.waitTicks = 0
            tracker._closeXStreak = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("hero_equip_pre_homing_city", { phase = "phase0" })
            end
            r.trace("hero_equip_homing_ready", {})
            return sEnter
        end

        if st.homingSettleTicks > 0 and not nav.isOnCityOrWorldHud(r, anchors) then
            st.homingSettleTicks = st.homingSettleTicks - 1
            r.heartbeat("hero_equip_pre_homing_settle")
            r.sleep(450)
            return
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("hero_equip_homing_failed", { steps = st.homingSteps })
            r.fail("HOMING_FAILED")
            return
        end

        local _, exitTag = exitHeroEquipStep(r, anchors, tracker, delay)
        if exitTag == "back_arrow" then
            st.homingSettleTicks = 3
            st.homingIdleSteps = 0
        elseif exitTag == "waiting" and not nav.isOnCityOrWorldHud(r, anchors) then
            st.homingIdleSteps = st.homingIdleSteps + 1
            if st.homingIdleSteps >= 1 then
                st.homingIdleSteps = 0
                r.key("back", { afterMs = delay + 550 })
                r.resetStagnation()
                r.trace("homing_key_back_fallback", { steps = st.homingSteps, phase = "pre_homing" })
            end
        else
            st.homingIdleSteps = 0
        end
    end)

    -- Phase 1: Entry Driver -> City HUD -> Hero Hall -> Lead Hero Detail (`装备` tab) OR Drill Camp (`特训营`).
    rt.state(sEnter, function(r)
        if M.isAnyHeroEquipWorkScreen(r, anchors)
            or select(1, M.isSpendHazardPresent(r, anchors, opts)) then
            st.waitTicks = 0
            st.actSteps = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("hero_equip_entered", {})
            end
            return sAct
        end

        if anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }) then
            if not st.heroOpened then
                st.heroOpened = true
                st.waitTicks = 0
                tapHeroListFirstHero(r, delay)
                r.resetStagnation()
                r.trace("hero_equip_solo_open_lead_hero", {})
                return
            end
            if not st.drillTapped and anchors.btn_hero_drill_camp_entry
                and r.tapAnchor("btn_hero_drill_camp_entry", { quiet = true, afterMs = delay + 750 }) then
                st.drillTapped = true
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("hero_equip_solo_open_drill", {})
                return
            end
            st.outcome = "equip_locked"
            nav.persistSet(r, "hero_equip_ts", os.time())
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end

        if nav.isInCity(r, anchors) then
            if st.enterTries >= 2 then
                st.outcome = "hero_locked"
                st.exitSteps = 0
                st.exitIdleSteps = 0
                st.backSettleTicks = 0
                return sExit
            end
            st.enterTries = st.enterTries + 1
            if anchors.hud_btn_hero
                and r.tapAnchor("hud_btn_hero", { quiet = true, afterMs = delay + 950 }) then
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("hero_equip_solo_open_hall", { attempt = st.enterTries })
                return
            end
            st.outcome = "hero_locked"
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        local maxWait = (st.enterTries >= 1 or st.heroOpened or st.drillTapped) and 10 or 4
        if st.waitTicks >= maxWait then
            st.outcome = "equip_locked"
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end
        if st.waitTicks == 4 or st.waitTicks == 8 then
            r.heartbeat("hero_equip_open_transition")
        end
        r.sleep(450)
    end)

    -- Phase 2: Fail-Closed Lv.15+ Hero Gear / Exclusive Gear / Free Enhance / Drill Camp Action (`commit = true`!).
    rt.state(sAct, function(r)
        st.actSteps = st.actSteps + 1
        if st.actSteps > 10 then
            st.outcome = (st.work.gearEquipped + st.work.gearEnhanced) > 0 and "gear_equipped" or "equip_empty"
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end

        local status, detail = M.stepDrillOrEquip(r, anchors, tracker, st.work, {
            commit = true,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "hero_equip_solo",
        })
        if status == "tab_switched" or status == "popup_opened" or status == "popup_closed"
            or status == "gear_enhanced" or status == "quick_load_settling" or status == "quick_load_pending" then
            st.waitTicks = 0
            return
        end
        if status == "dry_commit" or status == "drill_assigned" or status == "gear_equipped"
            or status == "drill_slots_full" or status == "equip_locked" or status == "equip_empty"
            or status == "hazard_blocked" then
            st.outcome = status
            r.trace("hero_equip_solo_act_finish", { outcome = status, detail = detail })
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "equip_empty"
            st.exitSteps = 0
            st.exitIdleSteps = 0
            st.backSettleTicks = 0
            return sExit
        end
        r.sleep(400)
    end)

    -- Phase 3: Post-Homing -> close popup + exit Hero Detail / Hall (`<`) with settle cleanly back to City HUD -> SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("hero_equip_post_homing_city", { outcome = finalOutcome })
            end
            r.trace("hero_equip_solo_done", { outcome = finalOutcome })
            resetSoloState()
            r.succeed("hero_equip_solo_complete")
            return
        end

        if st.backSettleTicks > 0 and not nav.isOnCityOrWorldHud(r, anchors) then
            st.backSettleTicks = st.backSettleTicks - 1
            r.heartbeat("hero_equip_city_return_settle")
            r.sleep(450)
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("hero_equip_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        local _, exitTag = exitHeroEquipStep(r, anchors, tracker, delay)
        if exitTag == "back_arrow" then
            st.backSettleTicks = 3
            st.exitIdleSteps = 0
        elseif exitTag == "waiting" and not nav.isOnCityOrWorldHud(r, anchors) then
            st.exitIdleSteps = st.exitIdleSteps + 1
            if st.exitIdleSteps >= 4 then
                st.exitIdleSteps = 0
                r.key("back", { afterMs = delay + 550 })
                r.resetStagnation()
                r.trace("homing_key_back_fallback", { steps = st.exitSteps, phase = "post_homing" })
            else
                r.sleep(450)
            end
        else
            st.exitIdleSteps = 0
        end
    end)

    return sHoming
end

return M
