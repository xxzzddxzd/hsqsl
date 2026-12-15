-- whiteout/common_nav.lua
-- Shared random-account self-orientation, anti-stuck tracking, zero-diamond global interrupts,
-- and universal back/dismiss navigation for all Whiteout Survival (com.gof.global) functional skills.

local M = {}

local _localPersistFallback = {}

-- Wave 56.57 (ISS-d8736dfa / gmEngine 1.4.0 Clean-VM Readiness):
-- Universal disk-backed KV persistence helpers wrapping `gmRuntime v2.6.0`'s `r.persist` API
-- (ZERO `_G.*` cross-slice global writes!).
function M.persistGet(r, key, defaultVal)
    if key == nil then return defaultVal end
    if type(r) == "table" and type(r.persist) == "table" and type(r.persist.get) == "function" then
        return r.persist.get(key, defaultVal)
    end
    local v = _localPersistFallback[tostring(key)]
    if v == nil then return defaultVal end
    return v
end

function M.persistSet(r, key, val)
    if key == nil then return false end
    if type(r) == "table" and type(r.persist) == "table" and type(r.persist.set) == "function" then
        return r.persist.set(key, val)
    end
    _localPersistFallback[tostring(key)] = val
    return true
end

function M.persistDelete(r, key)
    if key == nil then return false end
    if type(r) == "table" and type(r.persist) == "table" and type(r.persist.delete) == "function" then
        return r.persist.delete(key)
    end
    _localPersistFallback[tostring(key)] = nil
    return true
end

function M.persistAll(r)
    if type(r) == "table" and type(r.persist) == "table" and type(r.persist.all) == "function" then
        return r.persist.all()
    end
    local out = {}
    for k, v in pairs(_localPersistFallback) do
        out[k] = v
    end
    return out
end

-- Wave 56.82 (Ops Wave 47 / ISS-9c1243ea + ISS-eb0f7db6): Per-round HUD/QQ anchor probe memoization
-- stored directly on the `rt` instance (`r._navRoundCache`, ZERO `_G` writes, ZERO module-level state!).
-- Automatically invalidates on round advance (`r._round`) OR any action (`_G.GM_HIT_COUNT` increment),
-- eliminating 41-47x/round `hud_btn_explore` + Quick-Queue predicate cascades and 7-10x/round `hud_world_btn` re-scans.
local function getRoundProbeCache(r)
    if type(r) ~= "table" then return nil end
    local round = tonumber(r._round)
    if not round or round <= 0 then return nil end
    local hits = tonumber(_G.GM_HIT_COUNT) or 0
    local c = r._navRoundCache
    if type(c) ~= "table" or c.round ~= round or c.hits ~= hits then
        c = { round = round, hits = hits, exists = {} }
        r._navRoundCache = c
    end
    return c
end

function M.invalidateRoundCache(r)
    if type(r) == "table" then
        r._navRoundCache = nil
    end
end

local function cachedAnchorExists(r, anchors, name)
    if not name then return false end
    if anchors and not anchors[name] then
        return false
    end
    local c = getRoundProbeCache(r)
    if c then
        local v = c.exists[name]
        if v ~= nil then
            return v
        end
        local res = r.exists(name, { quiet = true }) == true
        c.exists[name] = res
        return res
    end
    return r.exists(name, { quiet = true }) == true
end

M.cachedAnchorExists = cachedAnchorExists

function M.isTall20x9Screen()
    local devW, devH = 0, 0
    if type(getScreenSize) == "function" then
        devW, devH = getScreenSize()
    end
    local shortSide = math.min(tonumber(devW) or 0, tonumber(devH) or 0)
    local longSide = math.max(tonumber(devW) or 0, tonumber(devH) or 0)
    if shortSide > 0 then
        return (longSide / shortSide) >= 1.9
    end
    return true
end

function M.confirmWildernessUnlocked(r, tracker)
    if tracker then
        tracker.wildernessUnlockedConfirmed = true
        tracker.wildernessLocked = false
    end
    if r and tonumber(M.persistGet(r, "wilderness_locked_until_ts")) ~= nil then
        M.persistDelete(r, "wilderness_locked_until_ts")
    end
end

function M.createTracker(opts)
    opts = opts or {}
    local tracker = {
        wildernessUnlockedConfirmed = false,
        lastName = "",
        lastX = -1,
        lastY = -1,
        streak = 0,
        noActionRounds = 0,
        dialogueStreak = 0,
        waitTicks = 0,
        orientAttempts = 0,
        totalRounds = 0,
        subscreenBackArrowTries = 0,
        subscreenHandUnblockTries = 0,
        cityHudHandUnblockTries = 0,
        loadingSplashTicks = 0,
        loadingSplashStartTs = nil,
        lastNetworkReconnectTs = nil,
        reconnectTapsInSlice = 0,
        lastInterruptActionRound = 0,
        recruitRewardTapStreak = 0,
        recruitRewardCapTraced = false,
        marchDeployConfirmDismisses = 0,
        lastMarchConfirmDismissRound = -99,
        lastMarchConfirmAnchor = nil,
        lastMarchDeployTapRound = -99,
        lastMarchDeployAnchor = nil,
        troopRatioDontRemindTappedRound = -99,
        sliceStartHits = tonumber(_G.GM_HIT_COUNT) or 0,
        _dismissSettleAnchor = nil,
        _dismissSettleRound = -1,
        _exitDialogSettleRound = -99,
        _dismissAnchorTries = {},
        _dismissLastRound = {},
        actionDelayMs = tonumber(opts.actionDelayMs) or 650,
    }

    function tracker.resetStreak()
        tracker.lastName = ""
        tracker.lastX = -1
        tracker.lastY = -1
        tracker.streak = 0
    end

    function tracker.isSameSpot(name, px, py)
        return tracker.lastName == name
            and math.abs(px - tracker.lastX) <= 32
            and math.abs(py - tracker.lastY) <= 32
    end

    function tracker.recordTap(name, px, py)
        if tracker.isSameSpot(name, px, py) then
            tracker.streak = tracker.streak + 1
        else
            tracker.lastName = name
            tracker.lastX = px
            tracker.lastY = py
            tracker.streak = 1
        end
        if name == "btn_world_march_deploy_blue" or name == "btn_world_gather_deploy_blue" then
            tracker.lastMarchDeployTapRound = tracker.totalRounds or 0
            tracker.lastMarchDeployAnchor = name
        end
        tracker.noActionRounds = 0
    end

    function tracker.tapMatch(r, anchors, name, px, py, match, afterMs)
        local spec = anchors and anchors[name]
        local sx, sy = r.getScale()
        if match and match.scaleX and match.scaleY then
            sx, sy = match.scaleX, match.scaleY
        end
        local ox = (spec and spec.tapOffset and spec.tapOffset[1]) or 0
        local oy = (spec and spec.tapOffset and spec.tapOffset[2]) or 0
        tracker.recordTap(name, px, py)
        return r.tap(px + ox * sx, py + oy * sy, {
            raw = true,
            label = name,
            afterMs = afterMs or tracker.actionDelayMs,
        })
    end

    return tracker
end

local function currentRound(r, tracker)
    return (r and tonumber(r._round)) or (tracker and tracker.totalRounds) or 0
end

local function clearDismissGuards(tracker)
    if not tracker then return end
    tracker.subscreenBackArrowTries = 0
    tracker.subscreenHandUnblockTries = 0
    tracker._dismissSettleAnchor = nil
    tracker._dismissSettleRound = -1
    tracker._exitDialogSettleRound = -99
    tracker._dismissAnchorTries = {}
    tracker._dismissLastRound = {}
    tracker._qqCloseTries = 0
    tracker._qqSubscreenEscapeUsed = false
    tracker._closeXStreak = 0
    tracker.recruitRewardTapStreak = 0
    tracker.recruitRewardCapTraced = false
    tracker.survivorsPanelDismissTries = 0
    tracker.buildingDrawerDismissTries = 0
    tracker.simpleDrawerDismissTries = 0
    tracker.drawerDismissEpisodeTries = 0
    tracker.constructionSheetDismissTries = 0
    tracker.constructionSheetTutorialLocked = false
end

-- Wave 56.16: Post-tap 1-round settle guard + deterministic Android hardware `r.key("back")` escalation for modal close-X anchors.
-- Prevents 1-round tap-to-frame lag on 720p (`mumu2`) from double-tapping hazardous right-rail coordinates
-- (`modal_first_topup_close_x` over Cash Shop `(635,74)`, `modal_close_x_mid` over `首充` `(635,449)`,
-- `modal_wilderness_explore_close_x`, etc.):
--   Try 1: tap once (`afterMs = delay + 900`) and arm `_dismissSettleAnchor`.
--   Immediate next round while same anchor still visible: emit `r.heartbeat("dismiss_settle")` + `r.sleep(850)` (0 taps!).
--   If still visible after settle (`tries >= 1`): escalate to `r.key("back", { afterMs = delay + 900 })` (`reason = "dismiss_modal_key_back"`).
-- Returns "tap" | "settle" | "key_back" (all truthy) when handled, or false when anchor is absent.
function M.dismissModalCloseX(r, tracker, anchors, anchorName, opts)
    opts = opts or {}
    local key = opts.key or anchorName
    local verified = opts.verified == true
    if not verified then
        if anchors and anchorName and not anchors[anchorName] then
            return false
        end
        if not anchorName or not r.exists(anchorName, { quiet = true }) then
            return false
        end
    end
    local delay = (tracker and tracker.actionDelayMs) or 650
    local reason = opts.reason or ("close_" .. tostring(key))
    local curRound = currentRound(r, tracker)
    local triesMap = tracker and tracker._dismissAnchorTries
    local lastMap = tracker and tracker._dismissLastRound
    if tracker then
        if type(triesMap) ~= "table" then
            triesMap = {}
            tracker._dismissAnchorTries = triesMap
        end
        if type(lastMap) ~= "table" then
            lastMap = {}
            tracker._dismissLastRound = lastMap
        end
    end
    local lastRound = lastMap and lastMap[key] or -99
    if curRound - lastRound > 2 then
        if triesMap then triesMap[key] = 0 end
        if tracker and tracker._dismissSettleAnchor == key then
            tracker._dismissSettleAnchor = nil
            tracker._dismissSettleRound = -1
            tracker._dismissSettleRemaining = 0
        end
    end

    -- 1. Post-tap settle guard (Wave 56.132 Round 4/5: 2 settle ticks & +2 round window matching curRound-lastRound<=2!):
    if tracker and tracker._dismissSettleAnchor == key
        and curRound <= ((tracker._dismissSettleRound or -99) + 2) then
        local rem = (tracker._dismissSettleRemaining or 1) - 1
        if rem > 0 then
            tracker._dismissSettleRemaining = rem
            tracker._dismissSettleRound = curRound
        else
            tracker._dismissSettleAnchor = nil
            tracker._dismissSettleRound = -1
            tracker._dismissSettleRemaining = 0
        end
        lastMap[key] = curRound
        tracker.lastBackOrCloseReason = "dismiss_settle"
        tracker.lastBackOrCloseOutcome = "settle"
        r.heartbeat("dismiss_settle")
        r.sleep(opts.settleSleepMs or 1050)
        return "settle"
    end

    local tries = (triesMap and triesMap[key]) or 0
    local maxTries = tonumber(opts.maxTries)
    if maxTries and tries >= maxTries then
        return false
    end
    -- 2. Still visible after Try 1 + settle ticks -> escalate directly to Android hardware `r.key("back")`!
    if tries >= 1 and opts.escalateKeyBack ~= false then
        local nextTries = tries + 1
        if triesMap then triesMap[key] = nextTries end
        if lastMap then lastMap[key] = curRound end
        if tracker then
            tracker._dismissSettleAnchor = nil
            tracker._dismissSettleRound = -1
            tracker._dismissSettleRemaining = 0
            tracker.lastBackOrCloseReason = "dismiss_modal_key_back"
            tracker.lastBackOrCloseOutcome = "key_back"
            tracker.lastInterruptActionRound = curRound
        end
        r.key("back", { afterMs = opts.keyAfterMs or (delay + 900) })
        local fields = {
            reason = "dismiss_modal_key_back",
            source = reason,
            anchor = key,
            tries = nextTries,
            streak = tracker and tracker.streak or 0,
            noAction = tracker and tracker.noActionRounds or 0,
        }
        if type(opts.traceFields) == "table" then
            for k, v in pairs(opts.traceFields) do
                if fields[k] == nil then fields[k] = v end
            end
        end
        r.trace("recovery", fields)
        if tracker then
            tracker.resetStreak()
            tracker.noActionRounds = 0
            if opts.resetDialogue then
                tracker.dialogueStreak = 0
            end
        end
        return "key_back"
    end

    -- 3. Try 1: tap once with generous settle delay and arm 1-round settle guard.
    -- Wave 56.71 Round 2 (P0 mumu2): Defensive City/World HUD top-right paid-rail refusal guard!
    -- NEVER allow any modal close-X tap to land inside the top-right paid rail (`bx > 1140 and byTop < 920`,
    -- covering Cash Cart / + diamond / 超值活动 / 首充) while bright undimmed City/World HUD is visible!
    local onHudNow = anchors and (
        (anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }))
        or (anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
        or M.isOnCityOrWorldHud(r, anchors)
    )
    if onHudNow and anchorName and anchors[anchorName] and type(opts.tapFn) ~= "function" then
        local fx, fy, fm = r.find(anchorName, { quiet = true })
        if not fx then
            return false
        end
        local spec = anchors[anchorName]
        local sx, sy = r.getScale()
        if fm and fm.scaleX and fm.scaleY then
            sx, sy = fm.scaleX, fm.scaleY
        end
        local safeSx = (sx and sx > 0) and sx or 1
        local safeSy = (sy and sy > 0) and sy or 1
        local tx = fx + ((spec.tapOffset and spec.tapOffset[1]) or 0) * safeSx
        local ty = fy + ((spec.tapOffset and spec.tapOffset[2]) or 0) * safeSy
        local bx = tx / safeSx
        local byTop = ty / safeSy
        if bx > 1140 and byTop < 920 then
            r.trace("modal_close_paid_rail_blocked", {
                anchor = key,
                bx = math.floor(bx + 0.5),
                by = math.floor(byTop + 0.5),
            })
            return false
        end
    end
    local tapAfterMs = opts.afterMs or (delay + 900)
    local tapped
    if type(opts.tapFn) == "function" then
        tapped = opts.tapFn(tapAfterMs)
    else
        tapped = r.tapAnchor(anchorName, { quiet = true, afterMs = tapAfterMs })
    end
    if not tapped then
        return false
    end
    local nextTries = tries + 1
    if triesMap then triesMap[key] = nextTries end
    if lastMap then lastMap[key] = curRound end
    if tracker then
        tracker._dismissSettleAnchor = key
        tracker._dismissSettleRound = curRound
        tracker._dismissSettleRemaining = opts.settleTicks or 2
        tracker.lastBackOrCloseReason = reason
        tracker.lastBackOrCloseOutcome = "tap"
        tracker.lastInterruptActionRound = curRound
    end
    local fields = {
        reason = reason,
        anchor = key,
        tries = nextTries,
        streak = tracker and tracker.streak or 0,
        noAction = tracker and tracker.noActionRounds or 0,
    }
    if type(opts.traceFields) == "table" then
        for k, v in pairs(opts.traceFields) do
            if fields[k] == nil then fields[k] = v end
        end
    end
    r.trace("recovery", fields)
    if tracker then
        tracker.resetStreak()
        tracker.noActionRounds = 0
        if opts.resetDialogue then
            tracker.dialogueStreak = 0
        end
    end
    return "tap"
end

-- Wave 56.125 (Ops Wave 90 / mumu3:ISS-7d5d8747) + Wave 56.131 (Ops Wave 96 / mumu1:ISS-70f2c194):
-- Shared locale-agnostic 2-button Confirmation / Quit-Game LEFT orange Cancel detector (checks both legacy
-- `modal_exit_game_cancel_orange` and pure-visual Tier-0 `universal` `modal_exit_game_cancel_orange_v2`,
-- zero `if locale ==` branches). Strictly returns `nil` when Alliance Mobilization Task Detail modal
-- (`mobilization_quest_modal_marker`, pure-visual 0%-FP purple coin) is open so its LEFT ORANGE `刷新任务`
-- button is NEVER misclassified as an Exit-Game `Cancel`/`取消` dialog (prevents P0 refresh-ticket risk &
-- period-2 oscillation loop with the refresh-confirmation popup!).
function M.findExitOrConfirmCancelAnchor(r, anchors)
    if not anchors then return nil end
    if anchors.mobilization_quest_modal_marker
        and r.exists("mobilization_quest_modal_marker", { quiet = true }) then
        return nil
    end
    if anchors.modal_exit_game_cancel_orange
        and r.exists("modal_exit_game_cancel_orange", { quiet = true }) then
        return "modal_exit_game_cancel_orange"
    end
    if anchors.modal_exit_game_cancel_orange_v2
        and r.exists("modal_exit_game_cancel_orange_v2", { quiet = true }) then
        return "modal_exit_game_cancel_orange_v2"
    end
    return nil
end

-- Wave 56.126 (Ops Wave 91 / mumu3 f221): City-only state patterns where a World-Map `行军队列`
-- (`modal_march_queue_full_header`) modal can NEVER legitimately exist.
local CITY_ONLY_STATE_PATTERNS = {
    "survivor", "furnace", "research", "troop", "barracks",
    "hospital", "alliance", "mail", "mission", "vip",
    "checkin", "hero", "arena", "bag", "chief_order",
    "rank", "event", "store", "mobilization", "harvest_feast",
    "red_packet", "bank_embassy", "player", "accel_ops", "qq_daily",
}

local function isCityOnlyStateName(stateName)
    if not stateName or stateName == "" then return false end
    local lower = string.lower(stateName)
    for i = 1, #CITY_ONLY_STATE_PATTERNS do
        if string.find(lower, CITY_ONLY_STATE_PATTERNS[i], 1, true) then
            return true
        end
    end
    return false
end

-- Install lightweight fixed-zone global interrupts shared by every functional skill.
-- Strictly zero-diamond-spend: automatically closes diamond instant-finish confirmation modals.
function M.installGlobalInterrupts(rt, tracker, opts)
    opts = opts or {}
    -- Wave 56.57 (ISS-d8736dfa): Bind convenience `persistGet/Set/Delete` aliases to `gmRuntime v2.6.0`'s
    -- disk-backed `rt.persist` table so all Phase 2 & shared leaf modules automatically persist cleanly across VMs!
    if type(rt) == "table" and type(rt.persist) == "table" then
        if type(rt.persistGet) ~= "function" and type(rt.persist.get) == "function" then
            rt.persistGet = rt.persist.get
        end
        if type(rt.persistSet) ~= "function" and type(rt.persist.set) == "function" then
            rt.persistSet = rt.persist.set
        end
        if type(rt.persistDelete) ~= "function" and type(rt.persist.delete) == "function" then
            rt.persistDelete = rt.persist.delete
        end
    end
    local delay = tracker.actionDelayMs

    rt.onInterrupt(function(r)
        tracker.totalRounds = (tracker.totalRounds or 0) + 1
        -- Wave 56.19 (mumu2 QA 1ec9) + Wave 56.21 (ISS-5b2fb3fc) + Wave 56.49 (P0 ISS-52d06449):
        -- Android `确认退出游戏吗?` dialog -> ALWAYS tap LEFT orange `取消` (strictly NEVER right blue `确定` and NEVER `r.key("back")`),
        -- AND STRICTLY FORBIDDEN whenever ANY Speedup/Upgrade/Diamond modal (`modal_upgrade_close_x`, `btn_speedup_use_blue`,
        -- `btn_speedup_oneclick_blue`, `btn_modal_upgrade_blue`, `modal_speedup_header`, `modal_speedup_empty_prompt`,
        -- `btn_diamond_instant_yellow`) is visible — prevents P0 false-match on yellow `立即完成 💎`!
        local onSpeedupOrUpgradeForExitGuard = opts.anchors and (
            (opts.anchors.modal_upgrade_close_x and r.exists("modal_upgrade_close_x", { quiet = true }))
            or (opts.anchors.btn_speedup_use_blue and r.exists("btn_speedup_use_blue", { quiet = true }))
            or (opts.anchors.btn_speedup_oneclick_blue and r.exists("btn_speedup_oneclick_blue", { quiet = true }))
            or (opts.anchors.btn_modal_upgrade_blue and r.exists("btn_modal_upgrade_blue", { quiet = true }))
            or (opts.anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }))
            or (opts.anchors.modal_speedup_empty_prompt and r.exists("modal_speedup_empty_prompt", { quiet = true }))
            or (opts.anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
        )
        local exitCancelAnchor = (not onSpeedupOrUpgradeForExitGuard)
            and M.findExitOrConfirmCancelAnchor(r, opts.anchors) or nil
        if exitCancelAnchor then
            local curRound = tracker.totalRounds or 0
            if type(tracker._exitDialogSettleRound) == "number"
                and curRound <= (tracker._exitDialogSettleRound + 1) then
                tracker._exitDialogSettleRound = -99
                tracker.lastBackOrCloseReason = "dismiss_settle"
                tracker.lastBackOrCloseOutcome = "settle"
                r.heartbeat("dismiss_settle")
                r.sleep(850)
                return true
            end
            local triggerAnchor = tracker.lastName
            local effectiveMarchAnchor = (triggerAnchor == "btn_world_march_deploy_blue"
                or triggerAnchor == "btn_world_gather_deploy_blue")
                and triggerAnchor
                or ((tracker.lastMarchDeployAnchor == "btn_world_march_deploy_blue"
                    or tracker.lastMarchDeployAnchor == "btn_world_gather_deploy_blue")
                    and (curRound - (tracker.lastMarchDeployTapRound or -99)) <= 3
                    and tracker.lastMarchDeployAnchor or nil)
            -- Wave 56.116 (Ops Wave 81 / mumu2:ISS-1e6f5d4b): Strict 4-factor ZERO-SPEND guard for the
            -- troop-ratio warning modal (`此部队编队中的矛兵人数过少...` -> `[ ] 今日不再提示！` + LEFT orange `取消`
            -- + RIGHT blue `出征`). Strictly requires: (1) recent march-deploy tap, (2) zero spend/diamond/get_more/cash_shop
            -- anchor visible, (3) `modal_march_troop_ratio_confirm_blue` (`sim=96`) matched, AND (4) `[ ] 今日不再提示！`
            -- checkbox matched now or checked within <=2 rounds! Any other confirm modal ALWAYS cancels via LEFT orange `取消`.
            local hasDontRemindAnchor = opts.anchors.modal_march_troop_ratio_dont_remind_box
                and r.exists("modal_march_troop_ratio_dont_remind_box", { quiet = true })
            local dontRemindRecentlyChecked = curRound <= ((tracker.troopRatioDontRemindTappedRound or -99) + 2)
            local hasTroopRatioConfirmBlue = (effectiveMarchAnchor ~= nil)
                and (hasDontRemindAnchor or dontRemindRecentlyChecked)
                and not (opts.anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }))
                and not (opts.anchors.modal_cash_shop_header and r.exists("modal_cash_shop_header", { quiet = true }))
                and opts.anchors.modal_march_troop_ratio_confirm_blue
                and r.exists("modal_march_troop_ratio_confirm_blue", { quiet = true })
            if hasTroopRatioConfirmBlue then
                if hasDontRemindAnchor
                    and not dontRemindRecentlyChecked
                    and r.tapAnchor("modal_march_troop_ratio_dont_remind_box", { quiet = true, afterMs = delay + 450 }) then
                    tracker.troopRatioDontRemindTappedRound = curRound
                    tracker.lastMarchDeployTapRound = curRound
                    tracker.lastMarchDeployAnchor = effectiveMarchAnchor
                    r.trace("march_troop_ratio_dont_remind_checked", {
                        triggerAnchor = effectiveMarchAnchor,
                    })
                    tracker.noActionRounds = 0
                    tracker.dialogueStreak = 0
                    return true
                end
                if r.tapAnchor("modal_march_troop_ratio_confirm_blue", { quiet = true, afterMs = delay + 950 }) then
                    tracker._exitDialogSettleRound = curRound
                    tracker.troopRatioDontRemindTappedRound = -99
                    tracker.lastMarchDeployTapRound = -99
                    tracker.lastMarchDeployAnchor = nil
                    tracker.marchDeployConfirmDismisses = 0
                    tracker.lastMarchConfirmAnchor = nil
                    r.trace("march_troop_ratio_confirm_deploy", {
                        triggerAnchor = effectiveMarchAnchor,
                    })
                    tracker.resetStreak()
                    tracker.noActionRounds = 0
                    tracker.dialogueStreak = 0
                    return true
                end
            end
            if r.tapAnchor(exitCancelAnchor, { quiet = true, afterMs = delay + 900 }) then
                tracker._exitDialogSettleRound = curRound
                -- Wave 56.49 (ISS-52d06449) + Wave 56.98 (Ops Wave 63 / ISS-0bfb3b36):
                -- If this orange `取消` was popped right after tapping `btn_speedup_use_blue` (speedup overflow)
                -- OR `btn_world_march_deploy_blue` / `btn_world_gather_deploy_blue` (unrecognized confirm warning),
                -- flag the corresponding counter so callers exit cleanly instead of re-tapping in a period-2 loop!
                -- Strictly NEVER tap an unverified right button (P0 zero-spend fail-closed).
                if triggerAnchor == "btn_speedup_use_blue" then
                    tracker.speedupOverflowDismisses = (tracker.speedupOverflowDismisses or 0) + 1
                elseif effectiveMarchAnchor ~= nil then
                    tracker.marchDeployConfirmDismisses = (tracker.marchDeployConfirmDismisses or 0) + 1
                    tracker.lastMarchConfirmDismissRound = curRound
                    tracker.lastMarchConfirmAnchor = effectiveMarchAnchor
                end
                tracker.lastMarchDeployTapRound = -99
                tracker.lastMarchDeployAnchor = nil
                tracker.troopRatioDontRemindTappedRound = -99
                r.trace("recovery", {
                    reason = "dismiss_exit_game_dialog",
                    anchor = exitCancelAnchor,
                    triggerAnchor = effectiveMarchAnchor or triggerAnchor,
                })
                tracker.resetStreak()
                tracker.noActionRounds = 0
                tracker.dialogueStreak = 0
                return true
            end
        else
            tracker._exitDialogSettleRound = -99
        end
        -- ISS-38a0d3b8: Customer Support WebView (`< 客服支持` + green `AI支持 ON` toggle) -> exit via Android Back (fallback `<` tap)!
        if opts.anchors and opts.anchors.webview_customer_support_top
            and r.exists("webview_customer_support_top", { quiet = true }) then
            tracker.webviewBackCount = (tracker.webviewBackCount or 0) + 1
            if tracker.webviewBackCount % 2 == 1 then
                r.key("back", { afterMs = delay + 600 })
                r.trace("recovery", { reason = "dismiss_customer_support_webview_back", attempt = tracker.webviewBackCount })
            else
                r.tapAnchor("webview_customer_support_top", { quiet = true, afterMs = delay + 600 })
                r.trace("recovery", { reason = "dismiss_customer_support_webview_tap", attempt = tracker.webviewBackCount })
            end
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        else
            tracker.webviewBackCount = 0
        end
        -- ISS-38a0d3b8 + Wave 38 VIP FP fix + Wave 56.100 (`phone:ISS-4fc5e394` `#142`): Network disconnect modal
        -- (`无网络`: LEFT `联系客服` vs RIGHT `重新连接`) -> ALWAYS tap RIGHT `重新连接` BEFORE `game_loading_splash_logo`!
        -- Real disconnect modal dims/blurs the screen and NEVER coexists with `btn_top_left_back_arrow`, City/World HUD, or Cash Shop.
        local hasTopBackArrow = cachedAnchorExists(r, opts.anchors, "btn_top_left_back_arrow")
        if not hasTopBackArrow and opts.anchors then
            local reconnectAnchor = nil
            if opts.anchors.modal_network_reconnect_right
                and r.tapAnchor("modal_network_reconnect_right", { quiet = true, afterMs = delay + 1200 }) then
                reconnectAnchor = "modal_network_reconnect_right"
            elseif opts.anchors.modal_network_offline_splash_reconnect
                and not cachedAnchorExists(r, opts.anchors, "hud_world_btn")
                and not cachedAnchorExists(r, opts.anchors, "hud_city_btn")
                and not (opts.anchors.modal_cash_shop_header and r.exists("modal_cash_shop_header", { quiet = true }))
                and not M.findExitOrConfirmCancelAnchor(r, opts.anchors)
                and r.tapAnchor("modal_network_offline_splash_reconnect", { quiet = true, afterMs = delay + 1200 }) then
                reconnectAnchor = "modal_network_offline_splash_reconnect"
            end
            if reconnectAnchor then
                tracker.lastNetworkReconnectTs = os.time()
                tracker.reconnectTapsInSlice = (tracker.reconnectTapsInSlice or 0) + 1
                r.trace("recovery", {
                    reason = "tap_network_reconnect_right",
                    anchor = reconnectAnchor,
                    reconnectTaps = tracker.reconnectTapsInSlice,
                })
                tracker.resetStreak()
                tracker.noActionRounds = 0
                tracker.dialogueStreak = 0
                return true
            end
        end
        -- Wave 56.23 (ISS-cce2a497): Game Loading / Reconnect Splash Screen (`寒霜启示录 WHITE OUT SURVIVAL`) ->
        -- NEVER let `autoloop_hub` or subscreen fallback tap `(92,205)` (near Customer Support headset!), `(640,520)`,
        -- or spam `key("back")` in a period-3 `REPEATING_ACTION_LOOP`! Wait peacefully via pure heartbeat; if wedged
        -- >=28 ticks (~70s, safely below gmRuntime's 120s maxHeartbeatSec), yield cleanly ONLY when real non-reconnect
        -- gameplay actions (`gameplayHits > 0`) ran earlier in this slice; otherwise fail explicitly with
        -- `game_loading_splash_stuck` so persistent network/VPN outages are NEVER silently masked!
        if M.isLoadingSplash(r, opts.anchors) then
            local nowTs = os.time()
            tracker.loadingSplashTicks = (tracker.loadingSplashTicks or 0) + 1
            if not tracker.loadingSplashStartTs then
                tracker.loadingSplashStartTs = nowTs
            end
            local elapsed = math.max(0, nowTs - tracker.loadingSplashStartTs)
            local afterReconnect = type(tracker.lastNetworkReconnectTs) == "number"
                and (nowTs - tracker.lastNetworkReconnectTs) <= 180
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            if tracker.loadingSplashTicks == 1 or (tracker.loadingSplashTicks % 5 == 0) then
                r.trace("game_loading_splash_wait", {
                    ticks = tracker.loadingSplashTicks,
                    elapsedSec = elapsed,
                    afterReconnect = afterReconnect,
                })
            end
            r.heartbeat("game_loading_splash")
            if elapsed >= 15 and (tracker.loadingSplashTicks % 5 == 0) and type(r.checkpoint) == "function" then
                r.checkpoint("loading_splash_wait", { safe = true })
            end
            if tracker.loadingSplashTicks >= 28 or elapsed >= 75 then
                local sliceHits = math.max(0, (tonumber(_G.GM_HIT_COUNT) or 0) - (tonumber(tracker.sliceStartHits) or 0))
                local reconnectTaps = tonumber(tracker.reconnectTapsInSlice) or 0
                local gameplayHits = math.max(0, sliceHits - reconnectTaps)
                if gameplayHits > 0 then
                    if type(r.checkpoint) == "function" then
                        r.checkpoint("loading_splash_wait", { safe = true })
                    end
                    r.trace("game_loading_splash_yield", {
                        ticks = tracker.loadingSplashTicks,
                        elapsedSec = elapsed,
                        sliceHits = sliceHits,
                        gameplayHits = gameplayHits,
                        reconnectTaps = reconnectTaps,
                        afterReconnect = afterReconnect,
                    })
                    if type(tracker.onSliceYield) == "function" then
                        tracker.onSliceYield(r)
                    end
                    r.succeed("game_loading_splash_slice_yield")
                else
                    r.trace("game_loading_stuck", {
                        ticks = tracker.loadingSplashTicks,
                        elapsedSec = elapsed,
                        sliceHits = sliceHits,
                        gameplayHits = gameplayHits,
                        reconnectTaps = reconnectTaps,
                        afterReconnect = afterReconnect,
                    })
                    r.fail("game_loading_splash_stuck (" .. tostring(elapsed) .. "s)", { screenshot = true })
                end
            end
            r.sleep(2500)
            return true
        else
            tracker.loadingSplashTicks = 0
            tracker.loadingSplashStartTs = nil
        end
        -- ISS-dac5d40c + Wave 56.16 P0 ZERO-SPEND SAFETY GUARD: First Top-Up Cash Promo (`首次充值赠送 / 立即充值`) ->
        -- Tap top-right white `X` AT MOST ONCE (`afterMs = delay + 900`) -> 1-round `dismiss_settle` -> `r.key("back")`,
        -- NEVER spamming `(635,74)` onto the underlying City HUD Cash Shop banner!
        if opts.anchors and opts.anchors.modal_first_topup_close_x
            and M.dismissModalCloseX(r, tracker, opts.anchors, "modal_first_topup_close_x", {
                reason = "dismiss_first_topup_modal_x",
                afterMs = delay + 900,
                resetDialogue = true,
            }) then
            return true
        end
        if opts.anchors and opts.anchors.modal_first_topup_banner
            and r.exists("modal_first_topup_banner", { quiet = true }) then
            if M.dismissModalCloseX(r, tracker, opts.anchors, "modal_first_topup_banner", {
                key = "modal_first_topup_close_x",
                reason = "dismiss_first_topup_modal_fallback_x",
                afterMs = delay + 900,
                verified = true,
                resetDialogue = true,
                tapFn = function(afterMs)
                    r.tap(1268, 146, { attach = "top_right", label = "modal_first_topup_close_x_fallback", afterMs = afterMs })
                    return true
                end,
            }) then
                return true
            end
        end
        -- Wave 54 + Wave 56.16 P0 ZERO-SPEND SAFETY GUARD: Universal Milestone Cash-Pack Promo (`13级不灭曙光礼包` / `超越传说礼包` / F10->F25 `US$...` popups) ->
        -- Tap matched top-right white `X` (`tapMatch`) AT MOST ONCE -> 1-round `dismiss_settle` -> `r.key("back")`,
        -- NEVER touching the card body, bottom yellow `US$...` button, or underlying Cash Shop rail!
        if opts.anchors and opts.anchors.modal_milestone_pack_close_x then
            local mpx, mpy, mpm = r.find("modal_milestone_pack_close_x", { quiet = true })
            if mpx then
                if M.dismissModalCloseX(r, tracker, opts.anchors, "modal_milestone_pack_close_x", {
                    reason = "dismiss_milestone_cash_pack",
                    afterMs = delay + 900,
                    verified = true,
                    resetDialogue = true,
                    traceFields = { x = mpx, y = mpy },
                    tapFn = function(afterMs)
                        tracker.tapMatch(r, opts.anchors, "modal_milestone_pack_close_x", mpx, mpy, mpm, afterMs)
                        return true
                    end,
                }) then
                    return true
                end
            end
        end
        -- ISS-MUMU2-04 + Wave 56.16 P0 ZERO-SPEND SAFETY GUARD: Cash Shop (`储值中心`) detected ->
        -- IMMEDIATELY escape via paced `tapBackArrowOrKey` (1 tap -> 1-round settle -> `r.key("back")`)!
        if opts.anchors and opts.anchors.modal_cash_shop_header
            and r.exists("modal_cash_shop_header", { quiet = true }) then
            if hasTopBackArrow and M.tapBackArrowOrKey(r, tracker, opts.anchors, {
                reason = "escape_cash_shop_back_arrow",
                verifiedBackArrow = true,
            }) then
                tracker.dialogueStreak = 0
                return true
            end
            r.key("back", { afterMs = delay + 800 })
            r.trace("recovery", { reason = "escape_cash_shop_key_back" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        local inChapterTasks = opts.anchors and (
            (opts.anchors.chapter_header_title and r.exists("chapter_header_title", { quiet = true }))
            or (opts.anchors.btn_claim_green and r.exists("btn_claim_green", { quiet = true }))
            or (opts.anchors.btn_claim_all_green and r.exists("btn_claim_all_green", { quiet = true }))
            or (opts.anchors.btn_goto_blue and r.exists("btn_goto_blue", { quiet = true }))
        )
        -- ISS-MUMU2-01 + Wave 56.11 + Wave 56.69 (ISS-2dcc1bab) + Wave 56.82 guard: compute City/World HUD flags ONCE
        -- via per-round probe cache so World Map & City HUD ticks NEVER repeat `hud_city_btn`/`hud_world_btn`/`hud_btn_explore`!
        local hasWorldBtn = cachedAnchorExists(r, opts.anchors, "hud_world_btn")
        local hasCityBtn = (not hasWorldBtn) and cachedAnchorExists(r, opts.anchors, "hud_city_btn")
        local hasBottomNavHud = hasWorldBtn or hasCityBtn
            or cachedAnchorExists(r, opts.anchors, "hud_bottom_nav_explore_padlock")
            or cachedAnchorExists(r, opts.anchors, "hud_btn_explore")
            or cachedAnchorExists(r, opts.anchors, "hud_btn_hero")
        local inCityNow = hasBottomNavHud and (not hasCityBtn) and M.isInCity(r, opts.anchors) or false
        local onCityOrWorldHud = hasWorldBtn or hasCityBtn or inCityNow or ((not hasCityBtn) and M.isQuickQueueOpen(r, opts.anchors))
        -- Wave 56.37 (ISS-cae72b3d): Clear dismiss guards ONLY on clean City HUD (`inCityNow`), NEVER on World Map
        -- (`hud_city_btn`), so `dismissModalCloseX` settle/retry counters are never wiped to 0 every round on World Map!
        if inCityNow then
            clearDismissGuards(tracker)
        end
        local hasFurnitureDrawerUi = opts.anchors and (
            (opts.anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
            or (opts.anchors.building_tab_furniture_active_border and r.exists("building_tab_furniture_active_border", { quiet = true }))
            or (opts.anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
        )
        local hasTempOrFurnaceUi = opts.anchors and (
            hasFurnitureDrawerUi
            or (opts.anchors.hud_temp_badge and r.exists("hud_temp_badge", { quiet = true }))
            or (opts.anchors.hud_temp_badge_frost and r.exists("hud_temp_badge_frost", { quiet = true }))
            or (opts.anchors.btn_furnace_drawer_upgrade and r.exists("btn_furnace_drawer_upgrade", { quiet = true }))
            or (opts.anchors.btn_furnace_sheet_back and r.exists("btn_furnace_sheet_back", { quiet = true }))
            or (not hasFurnitureDrawerUi and opts.anchors.btn_furnace_sheet_back_720p and r.exists("btn_furnace_sheet_back_720p", { quiet = true }))
            or (opts.anchors.btn_building_header_upgrade and r.exists("btn_building_header_upgrade", { quiet = true }))
        )
        -- Wave 54 (Gap #11) + Wave 56.11 + Wave 56.129 (Ops Wave 94): Story dialogue skip (`跳过 ⏭` / `Skip ▶|`)
        -- never coexists with `<` back arrow, HUD, or Furnace/Building sheets. Update `lastInterruptActionRound`
        -- so multi-scene cutscenes cleanly reset `autoloop_hub` unknown-screen settle counters!
        if not inChapterTasks and not hasTopBackArrow and not hasBottomNavHud and not hasTempOrFurnaceUi
            and (r.tapAnchor("btn_skip", { afterMs = delay })
                or r.tapAnchor("btn_skip_snow", { afterMs = delay })
                or (opts.anchors and opts.anchors.btn_skip_day and r.tapAnchor("btn_skip_day", { quiet = true, afterMs = delay }))) then
            tracker.lastInterruptActionRound = tracker.totalRounds or 0
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if not hasBottomNavHud and not inCityNow and r.exists("dialogue_next_arrow", { quiet = true }) then
            if tracker.dialogueStreak < 2 then
                tracker.dialogueStreak = tracker.dialogueStreak + 1
                if r.tapAnchor("dialogue_next_arrow", { quiet = true, afterMs = math.floor(delay * 0.7) }) then
                    tracker.lastInterruptActionRound = tracker.totalRounds or 0
                    tracker.resetStreak()
                    tracker.noActionRounds = 0
                    return true
                end
            else
                -- Yield one tick so forced dialogue CTAs / tutorial hands are never starved
                tracker.dialogueStreak = 0
            end
        else
            tracker.dialogueStreak = 0
        end
        -- Wave 56.64 (ISS-ab975f71): Generic blue-header modal dismissers (`modal_hire_builder_queue` /
        -- `modal_march_queue_full_header`) MUST prefer an actually matched close-X (`modal_upgrade_close_x` /
        -- `modal_close_x_mid` within `<= 60px` scaled y-band of the header) over a hardcoded narrower-modal `tapOffset`!
        local function tapHeaderOrMatchedCloseX(headerName, waitMs)
            if not (opts.anchors and opts.anchors[headerName]) then return false end
            local hx, hy, hm = r.find(headerName, { quiet = true })
            if not hx then return false end
            local safeSy = (hm and hm.scaleY and hm.scaleY > 0) and hm.scaleY or (select(2, r.getScale()) or 1.0)
            local yBand = 60 * safeSy
            for _, closeName in ipairs({ "modal_upgrade_close_x", "modal_close_x_mid" }) do
                if opts.anchors[closeName] then
                    local cx, cy = r.find(closeName, { quiet = true })
                    if cx and math.abs(cy - hy) <= yBand then
                        if r.tapAnchor(closeName, { quiet = true, afterMs = waitMs }) then
                            return true, closeName
                        end
                    end
                end
            end
            if r.tapAnchor(headerName, { quiet = true, afterMs = waitMs }) then
                return true, headerName
            end
            return false, nil
        end
        local onAllianceTerritory = opts.anchors and opts.anchors.alliance_territory_screen_marker
            and r.exists("alliance_territory_screen_marker", { quiet = true }) or false
        local onTrialsPopup = (not onCityOrWorldHud) and (not onAllianceTerritory) and opts.anchors and (
            (opts.anchors.trials_task_popup_marker and r.exists("trials_task_popup_marker", { quiet = true }))
            or (opts.anchors.trials_achievement_popup_marker and r.exists("trials_achievement_popup_marker", { quiet = true }))
            or (opts.anchors.hero_equip_exclusive_popup_marker and r.exists("hero_equip_exclusive_popup_marker", { quiet = true }))
            or (opts.anchors.hero_equip_wear_list_popup_marker and r.exists("hero_equip_wear_list_popup_marker", { quiet = true }))
        )
        -- Strictly zero-diamond guard: dismiss `雇佣队列` (2nd builder paid/1000-diamond offer) immediately!
        -- Wave 54 (Gap #13) + Wave 56.120 (Ops Wave 85 / ISS-39538ae1): Real `雇佣队列` is a dimmed overlay modal
        -- and NEVER coexists with `<` back arrow or Regular Events (`常规活动` across 20:9, 16:9/720p, and scrolled tabs!).
        local onRegularEvents = (not onCityOrWorldHud) and opts.anchors and (
            (opts.anchors.events_regular_screen_header and r.exists("events_regular_screen_header", { quiet = true }))
            or (opts.anchors.events_regular_screen_header_16x9 and r.exists("events_regular_screen_header_16x9", { quiet = true }))
            or (opts.anchors.events_regular_title_3res and r.exists("events_regular_title_3res", { quiet = true }))
        )
        if not hasTopBackArrow and not onRegularEvents and not onTrialsPopup then
            local dismissedHire, hireVia = tapHeaderOrMatchedCloseX("modal_hire_builder_queue", delay + 300)
            if dismissedHire then
                r.trace("recovery", { reason = "dismiss_hire_builder_queue_modal", via = hireVia })
                tracker.builderQueueFull = true
                tracker.resetStreak()
                tracker.noActionRounds = 0
                tracker.dialogueStreak = 0
                return true
            end
            -- Wave 56.95 (Ops Wave 60 / mumu2 f253 & ea4d): Strictly zero-spend guard for arrowless fullscreen
            -- 2nd-Builder Trial Splash (`雇佣队列 — 试用15分钟`, `secondqueue_bg_001`): NEVER tap green `试用15分钟`!
            -- Dismiss via top-left dimmed `BtnClose` backdrop (`(200,140)`, clear of 108px phone notch & diamond bar)
            -- with hardware Back retry, and set `tracker.builderQueueFull = true` so guide/furnace yields as busy!
            if not onCityOrWorldHud and opts.anchors and opts.anchors.modal_hire_builder_trial_guard
                and r.exists("modal_hire_builder_trial_guard", { quiet = true }) then
                tracker.hireBuilderTrialDismissTries = (tracker.hireBuilderTrialDismissTries or 0) + 1
                local attempt = tracker.hireBuilderTrialDismissTries
                local via = "top_left_backdrop"
                if attempt >= 2 and (attempt % 2 == 0) then
                    via = "key_back"
                    r.key("back", { afterMs = delay + 450 })
                else
                    r.tap(200, 140, {
                        attach = "top_left",
                        label = "dismiss_hire_builder_trial_backdrop",
                        afterMs = delay + 450,
                    })
                end
                r.trace("recovery", {
                    reason = "dismiss_hire_builder_trial_splash",
                    anchor = "modal_hire_builder_trial_guard",
                    via = via,
                    attempt = attempt,
                })
                tracker.builderQueueFull = true
                tracker.resetStreak()
                tracker.noActionRounds = 0
                tracker.dialogueStreak = 0
                return true
            else
                tracker.hireBuilderTrialDismissTries = 0
            end
        end
        -- Strictly zero-spend guard: dismiss `行军队列` (march queue full / paid extra queue offer) immediately!
        -- ISS-9e170137 + ISS-ab975f71 + Wave 56.126 (mumu3 f221) guard: march queue modals ONLY appear on World Map,
        -- NEVER on pre-Explore padlocked accounts, City HUD, City drawers/modals (`hud_temp_badge`, furniture drawer,
        -- survivors panel), City-only states (`loop_survivors_assign`, etc.), forced tutorial hands, or Endless Trial popups!
        -- Wave 56.134 (Ops Wave 99): gmRuntime v2.6.0 stores active state in `r._currentState` (no `r.getState()`
        -- accessor), so fall back cleanly to `r._currentState` so `isCityOnlyStateName`, `inProfileOrRankState`,
        -- and `welcome_modal_interrupt` state-defer guards see the real active state name!
        local curStateName = (type(r.getState) == "function" and tostring(r.getState() or ""))
            or tostring(r._currentState or "")
        local onCityOrTutorial = (tracker and tracker.preExploreEarlyGame == true)
            or isCityOnlyStateName(curStateName)
            or (opts.anchors and (
                hasWorldBtn
                or hasFurnitureDrawerUi
                or cachedAnchorExists(r, opts.anchors, "hud_bottom_nav_explore_padlock")
                or cachedAnchorExists(r, opts.anchors, "hud_temp_badge")
                or cachedAnchorExists(r, opts.anchors, "hud_temp_badge_frost")
                or cachedAnchorExists(r, opts.anchors, "building_tab_furniture_active_border")
                or (opts.anchors.survivors_panel_overview_marker and r.exists("survivors_panel_overview_marker", { quiet = true }))
                or (opts.anchors.survivors_panel_details_marker and r.exists("survivors_panel_details_marker", { quiet = true }))
                or (opts.anchors.tutorial_hand_dl and r.exists("tutorial_hand_dl", { quiet = true }))
                or (opts.anchors.tutorial_hand_dr and r.exists("tutorial_hand_dr", { quiet = true }))
                or (opts.anchors.tutorial_hand_down and r.exists("tutorial_hand_down", { quiet = true }))
                or (opts.anchors.tutorial_hand_ul and r.exists("tutorial_hand_ul", { quiet = true }))
                or (opts.anchors.tutorial_hand_up and r.exists("tutorial_hand_up", { quiet = true }))
                or (opts.anchors.tutorial_hand_ur and r.exists("tutorial_hand_ur", { quiet = true }))
                or (opts.anchors.tutorial_hand_ur_emblem_info and r.exists("tutorial_hand_ur_emblem_info", { quiet = true }))
                or onTrialsPopup
            ))
        if not onCityOrTutorial then
            local dismissedMarch, marchVia = tapHeaderOrMatchedCloseX("modal_march_queue_full_header", delay + 300)
            if dismissedMarch then
                r.trace("recovery", { reason = "dismiss_march_queue_full_modal", via = marchVia })
                tracker.marchQueueFull = true
                tracker.resetStreak()
                tracker.noActionRounds = 0
                tracker.dialogueStreak = 0
                return true
            end
        end
        -- Wave 56.62 (ISS-1dd9d8ab): Lv.14+ `赤铜饰章I` Decoration Collection forced Step-4 top-right tutorial hand
        -- pointing at the highlighted `!` info button while `<` & `key:back` are disabled by the game.
        -- Strictly gated off City/World HUD & bounded (< 4 same-spot taps) so zero HUD/diamond risk!
        if opts.anchors and opts.anchors.tutorial_hand_ur_emblem_info
            and not onCityOrWorldHud then
            local hpx, hpy, hm = r.find("tutorial_hand_ur_emblem_info", { quiet = true })
            if hpx and not (tracker and tracker.isSameSpot("tutorial_hand_ur_emblem_info", hpx, hpy) and tracker.streak >= 4) then
                tracker.tapMatch(r, opts.anchors, "tutorial_hand_ur_emblem_info", hpx, hpy, hm, delay + 550)
                r.resetStagnation()
                r.trace("recovery", {
                    reason = "unblock_emblem_info_tutorial_hand",
                    anchor = "tutorial_hand_ur_emblem_info",
                    x = hpx,
                    y = hpy,
                })
                tracker.noActionRounds = 0
                tracker.dialogueStreak = 0
                return true
            end
        end
        -- Wave 41 + Wave 56.14 + Wave 56.80: Exploration Defeat (`失败`) modal (both 1-button early `explore_battle_defeat_banner`
        -- and 2-button mid-game `explore_battle_defeat_return_city`) -> ALWAYS tap `返回城镇` BEFORE tutorial-hand preemption,
        -- STRICTLY guarded off Chief Profile / Leaderboard screens (which have `btn_top_left_back_arrow` / `player_btn_rank_bottom`
        -- / `rank_other_profile_bottom_bar`, never present on the full-screen Exploration Defeat modal!).
        local inProfileOrRankState = string.find(curStateName, "player", 1, true) ~= nil
            or string.find(curStateName, "rank", 1, true) ~= nil
        local onProfileOrBackArrowSubscreen = opts.anchors and (
            cachedAnchorExists(r, opts.anchors, "btn_top_left_back_arrow")
            or (opts.anchors.player_btn_rank_bottom and r.exists("player_btn_rank_bottom", { quiet = true }))
            or (opts.anchors.rank_other_profile_bottom_bar and r.exists("rank_other_profile_bottom_bar", { quiet = true }))
            or (opts.anchors.rank_other_profile_bottom_bar_720p and r.exists("rank_other_profile_bottom_bar_720p", { quiet = true }))
            or (opts.anchors.rank_main_screen_marker and r.exists("rank_main_screen_marker", { quiet = true }))
        ) or false
        if opts.anchors and not inProfileOrRankState and not onProfileOrBackArrowSubscreen and (
            (opts.anchors.explore_battle_defeat_banner and r.tapAnchor("explore_battle_defeat_banner", { quiet = true, afterMs = delay + 750 }))
            or (opts.anchors.explore_battle_defeat_return_city and r.tapAnchor("explore_battle_defeat_return_city", { quiet = true, afterMs = delay + 750 }))) then
            r.trace("explore_battle_defeat", { source = "global_interrupt" })
            r.trace("recovery", { reason = "dismiss_explore_defeat_return_city" })
            tracker.exploreDefeated = true
            tracker.inExploreCombat = false
            tracker.exploreDefeatRound = tracker.totalRounds or 0
            local targetUntil = os.time() + 300
            if (tonumber(M.persistGet(r, "explore_defeat_until_ts")) or 0) < targetUntil then
                M.persistSet(r, "explore_defeat_until_ts", targetUntil)
            end
            r.resetStagnation()
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        local inCheckin = opts.anchors and opts.anchors.checkin_7day_banner
            and r.exists("checkin_7day_banner", { quiet = true })
        local onCityOrWorldHudNow = onCityOrWorldHud
        local onFavoritesPanelNow = (not onCityOrWorldHudNow) and opts.anchors and opts.anchors.favorites_panel_screen_marker
            and r.exists("favorites_panel_screen_marker", { quiet = true }) or false
        local onArenaChallengeList = opts.anchors and M.isArenaChallengeList(r, opts.anchors) or false
        local onArenaResultScreen, arenaResultOutcome = M.isArenaResultScreen(r, opts.anchors)
        local inSubscreen = opts.anchors and (
            onRegularEvents
            or (not onCityOrWorldHudNow and (
                M.isVipScreen(r, opts.anchors)
                or M.isBagScreen(r, opts.anchors)
                or (opts.anchors.research_screen_marker and r.exists("research_screen_marker", { quiet = true }))
                or M.isArenaScreen(r, opts.anchors)
                or (not onFavoritesPanelNow
                    and opts.anchors.alliance_join_screen_marker and r.exists("alliance_join_screen_marker", { quiet = true }))
                or M.isAllianceHelpScreen(r, opts.anchors)
                or M.isAllianceChestScreen(r, opts.anchors)
                or M.isAllianceTechScreen(r, opts.anchors)
                or M.isAllianceShopScreen(r, opts.anchors)
                or M.isIntelScreen(r, opts.anchors)
                or (opts.anchors.survivors_panel_overview_marker
                    and r.exists("survivors_panel_overview_marker", { quiet = true }))
                or (opts.anchors.survivors_panel_details_marker
                    and r.exists("survivors_panel_details_marker", { quiet = true }))
                or M.isHospitalScreen(r, opts.anchors)
            ))
            or (opts.anchors.modal_bag_res_limit_warn and r.exists("modal_bag_res_limit_warn", { quiet = true }))
            or (opts.anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }))
            or (opts.anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
            or onArenaChallengeList
            or onArenaResultScreen
            or (opts.anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
            or (opts.anchors.hero_list_sort_dropdown and r.exists("hero_list_sort_dropdown", { quiet = true }))
            or (opts.anchors.btn_hero_recruit_entry and r.exists("btn_hero_recruit_entry", { quiet = true }))
            or (opts.anchors.btn_hero_recruit_entry_right and r.exists("btn_hero_recruit_entry_right", { quiet = true }))
            or (opts.anchors.hero_recruit_preview_icon and r.exists("hero_recruit_preview_icon", { quiet = true }))
            or (opts.anchors.hero_card_recruitable_green and r.exists("hero_card_recruitable_green", { quiet = true }))
            or (hasTopBackArrow and not onCityOrWorldHudNow
                and opts.anchors.hero_starup_screen_header and r.exists("hero_starup_screen_header", { quiet = true }))
            or (opts.anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
            or (opts.anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
            or (opts.anchors.btn_alliance_help_tile and r.exists("btn_alliance_help_tile", { quiet = true }))
            or (opts.anchors.btn_alliance_chest_tile and r.exists("btn_alliance_chest_tile", { quiet = true }))
            or (opts.anchors.btn_alliance_tech_tile and r.exists("btn_alliance_tech_tile", { quiet = true }))
            or (opts.anchors.btn_alliance_shop_tile and r.exists("btn_alliance_shop_tile", { quiet = true }))
            or (opts.anchors.alliance_shop_confirm_header and r.exists("alliance_shop_confirm_header", { quiet = true }))
            or (opts.anchors.events_regular_screen_header and r.exists("events_regular_screen_header", { quiet = true }))
            or (opts.anchors.events_regular_screen_header_16x9 and r.exists("events_regular_screen_header_16x9", { quiet = true }))
            or (opts.anchors.harvest_feast_screen_header and r.exists("harvest_feast_screen_header", { quiet = true }))
            or (opts.anchors.login_gifts_free_header and r.exists("login_gifts_free_header", { quiet = true }))
            or (opts.anchors.btn_alliance_tech_donate_blue and r.exists("btn_alliance_tech_donate_blue", { quiet = true }))
            or (opts.anchors.btn_intel_goto_view_blue and r.exists("btn_intel_goto_view_blue", { quiet = true }))
            or (opts.anchors.btn_intel_goto_view_blue_720p and r.exists("btn_intel_goto_view_blue_720p", { quiet = true }))
            or (opts.anchors.modal_intel_card_header_720p and r.exists("modal_intel_card_header_720p", { quiet = true }))
            or (opts.anchors.btn_intel_rescue_green_720p and r.exists("btn_intel_rescue_green_720p", { quiet = true }))
            or (opts.anchors.modal_survivor_arrive_banner and r.exists("modal_survivor_arrive_banner", { quiet = true }))
            or (opts.anchors.chief_orders_screen_marker and r.exists("chief_orders_screen_marker", { quiet = true }))
            or (opts.anchors.chief_order_rush_build_detail and r.exists("chief_order_rush_build_detail", { quiet = true }))
            or (opts.anchors.chief_order_instant_prod_detail and r.exists("chief_order_instant_prod_detail", { quiet = true }))
            or (opts.anchors.chief_order_festivities_detail and r.exists("chief_order_festivities_detail", { quiet = true }))
            or (opts.anchors.chief_order_efficient_work_detail and r.exists("chief_order_efficient_work_detail", { quiet = true }))
            or onFavoritesPanelNow
            or (opts.anchors.event_calendar_today_pill_marker and r.exists("event_calendar_today_pill_marker", { quiet = true }))
            or (opts.anchors.events_regular_title_3res and r.exists("events_regular_title_3res", { quiet = true }))
            or (opts.anchors.trials_subpanel_achievement_trophy and r.exists("trials_subpanel_achievement_trophy", { quiet = true }))
            or (opts.anchors.hero_equip_subpanel_marker and r.exists("hero_equip_subpanel_marker", { quiet = true }))
            or (opts.anchors.hero_equip_exclusive_popup_marker and r.exists("hero_equip_exclusive_popup_marker", { quiet = true }))
            or (opts.anchors.mobilization_quest_modal_marker and r.exists("mobilization_quest_modal_marker", { quiet = true }))
        )
        -- ISS-a9fe9409 / ISS-00039397 guard: Furnace & Building sheets/drawers never host generic centered confirm dialogs
        -- or dimmed tap-to-exit overlays (prevents btn_confirm_blue / prompt_tap_to_exit FP on bottom-right Upgrade/Speedup).
        local onHeroDetail = opts.anchors and (
            (opts.anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
            or (opts.anchors.hero_detail_tab_attr_3tab and r.exists("hero_detail_tab_attr_3tab", { quiet = true }))
            or (opts.anchors.modal_hero_story_close_x and r.exists("modal_hero_story_close_x", { quiet = true }))
        )
        if onHeroDetail then
            inSubscreen = true
        end
        local onBuildingSheet = not inSubscreen and not hasBottomNavHud and not onHeroDetail and opts.anchors and (
            hasFurnitureDrawerUi
            or (opts.anchors.btn_furnace_sheet_back and r.exists("btn_furnace_sheet_back", { quiet = true }))
            or (not hasFurnitureDrawerUi and opts.anchors.btn_furnace_sheet_back_720p and r.exists("btn_furnace_sheet_back_720p", { quiet = true }))
            or (opts.anchors.btn_panel_back and r.exists("btn_panel_back", { quiet = true }))
            or (opts.anchors.btn_panel_back_short and r.exists("btn_panel_back_short", { quiet = true }))
            or (opts.anchors.btn_prereq_goto_blue and r.exists("btn_prereq_goto_blue", { quiet = true }))
            or (opts.anchors.btn_prereq_goto_blue_720p and r.exists("btn_prereq_goto_blue_720p", { quiet = true }))
            or (opts.anchors.btn_prereq_goto_blue_left and r.exists("btn_prereq_goto_blue_left", { quiet = true }))
            or (opts.anchors.furnace_drawer_energy_gauge and r.exists("furnace_drawer_energy_gauge", { quiet = true }))
            or (opts.anchors.btn_furnace_drawer_upgrade and r.exists("btn_furnace_drawer_upgrade", { quiet = true }))
            or (opts.anchors.btn_building_header_upgrade and r.exists("btn_building_header_upgrade", { quiet = true }))
            or (opts.anchors.btn_build_bottom and r.exists("btn_build_bottom", { quiet = true }))
            or (opts.anchors.btn_build_bottom_v2 and r.exists("btn_build_bottom_v2", { quiet = true }))
            or (opts.anchors.btn_upgrade_bottom and r.exists("btn_upgrade_bottom", { quiet = true }))
            or (opts.anchors.btn_upgrade_bottom_right_blue and r.exists("btn_upgrade_bottom_right_blue", { quiet = true }))
            or (opts.anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }))
            or (opts.anchors.btn_furnace_speedup_left_half and r.exists("btn_furnace_speedup_left_half", { quiet = true }))
            or (opts.anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
            or (opts.anchors.icon_upgrade_cancel_red and r.exists("icon_upgrade_cancel_red", { quiet = true }))
            or (opts.anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }))
            or (opts.anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
            or (opts.anchors.building_tab_furniture_active_border and r.exists("building_tab_furniture_active_border", { quiet = true }))
            or (opts.anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
        )
        -- Wave 56.38 + Wave 56.71 + Wave 56.80 + Wave 56.106: Intercept "Inactive Alliance Leader — Switch Alliance?" (`温馨提示`)
        -- STRICTLY OFF City/World HUD AND OFF known subscreens (especially Arena Challenge List / Result / Hub,
        -- where 16:9 Arena opponent picker false-matched `modal_alliance_switch_close_x` at (939,433) in mumu1 f4ee!).
        if not onCityOrWorldHud and not hasCityBtn and not hasWorldBtn
            and not inSubscreen
            and not onArenaChallengeList
            and not onArenaResultScreen
            and opts.anchors and opts.anchors.modal_alliance_switch_close_x
            and M.dismissModalCloseX(r, tracker, opts.anchors, "modal_alliance_switch_close_x", {
                reason = "dismiss_alliance_switch_modal",
                afterMs = delay + 900,
                resetDialogue = true,
            }) then
            return true
        end
        -- Wave 56.106 (Ops Wave 71 / mumu2_20261210_003212_bd98 C2 P0 Zero-Spend Guard):
        -- NEVER allow generic `btn_confirm_green` to fire when ANY `modal_upgrade_close_x` popup is open (e.g.
        -- Arena `挑战列表`'s green `免费刷新` button which flips to diamond refresh after free attempts exhaust!),
        -- nor inside Arena Challenge List / Arena Result / `tracker.inArenaFlow`. Also shield `btn_confirm_blue`
        -- from Arena Challenge List / Arena Result / `tracker.inArenaFlow`!
        local hasModalUpgradeCloseX = opts.anchors and opts.anchors.modal_upgrade_close_x
            and r.exists("modal_upgrade_close_x", { quiet = true }) or false
        local inArenaContext = onArenaChallengeList or onArenaResultScreen
            or (tracker and tracker.inArenaFlow == true)
        if not inCheckin and not inSubscreen and not onHeroDetail and not onBuildingSheet
            and not (tracker and tracker.inAllianceFlow == true)
            and not hasModalUpgradeCloseX and not inArenaContext
            and r.tapAnchor("btn_confirm_green", { afterMs = delay }) then
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if not inSubscreen and not onHeroDetail and not onBuildingSheet
            and not inArenaContext
            and r.tapAnchor("btn_confirm_blue", { afterMs = delay }) then
            if tracker.inExploreCombat then
                tracker.inExploreCombat = false
                tracker.exploreDefeated = true
                tracker.exploreDefeatRound = tracker.totalRounds or 0
                local targetUntil = os.time() + 300
                if (tonumber(M.persistGet(r, "explore_defeat_until_ts")) or 0) < targetUntil then
                    M.persistSet(r, "explore_defeat_until_ts", targetUntil)
                end
                r.trace("explore_battle_defeat", { source = "global_interrupt_confirm_blue" })
            end
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        -- Wave 56.121 (Ops Wave 86 / mumu3:ISS-fd988672 & ISS-22873aa6): Pure-visual `localeScope="universal"` handler
        -- for the 3-option Sick Survivor arrival modal (`Survivors have arrived!` / `幸存者抵达` with pre-selected
        -- `Accept All` cyan corner brackets). Runs BEFORE `btn_welcome_survivors_blue` and `autoloop_hub`, deliberately
        -- NOT gated on `not onBuildingSheet` because bottom blue `Confirm` at y~1175 false-matches `btn_build_bottom_v2`
        -- (and `btn_explore_quick_deploy`/`btn_world_search_blue`/`btn_world_gather_deploy_blue`), while `key:back` is
        -- rejected ("Unable to return"). Zero spend, 0 new locals, protects both zh-Hans & en!
        if not onCityOrWorldHudNow and not inSubscreen and not onHeroDetail
            and opts.anchors and opts.anchors.modal_survivor_sick_choice_confirm
            and r.tapAnchor("modal_survivor_sick_choice_confirm", { afterMs = delay + 450 }) then
            tracker.survivorsJustAccepted = true
            tracker.lastInterruptActionRound = tracker.totalRounds or 0
            r.trace("survivor_accepted", { source = "sick_survivor_choice_modal_interrupt" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        -- Wave 55.1 / 56.36 (ISS-5d466209) + Wave 56.134 (Ops Wave 99 / mumu3:ISS-10511fac):
        -- `modal_survivor_arrive_banner` and `btn_welcome_survivors_blue`/`_720p` are pure-visual Tier-0 `universal`
        -- anchors across zh-Hans & en!
        --   1) Inside `autoloop_hub` or `registerSurvivorsFlow` (`*survivors*`), defer cleanly to `sArrive` so full
        --      Wave 10.27 `survivors` telemetry & immediate worker staffing run!
        --   2) Outside `autoloop_hub` / `*survivors*` (spontaneous arrival popup mid-guide/other flow), STRICTLY gate
        --      `welcome_modal_interrupt` on unique `modal_survivor_arrive_banner` (`guide_bg_010_001`, 0 spend-panel
        --      collision; note it sets `inSubscreen=true` above to suppress generic confirm/exit handlers) so a
        --      text-free safe-zone blue button can NEVER false-tap any unrelated modal!
        local onSurvivorArriveModal = opts.anchors and opts.anchors.modal_survivor_arrive_banner
            and r.exists("modal_survivor_arrive_banner", { quiet = true })
        if onSurvivorArriveModal
            and curStateName ~= "autoloop_hub"
            and string.find(curStateName, "survivors", 1, true) == nil
            and not onHeroDetail
            and ((opts.anchors.btn_welcome_survivors_blue and r.tapAnchor("btn_welcome_survivors_blue", { afterMs = delay + 250 }))
                or (opts.anchors.btn_welcome_survivors_blue_720p and r.tapAnchor("btn_welcome_survivors_blue_720p", { afterMs = delay + 250 }))) then
            tracker.survivorsJustAccepted = true
            tracker.lastInterruptActionRound = tracker.totalRounds or 0
            r.trace("survivor_accepted", { source = "welcome_modal_interrupt" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if r.exists("btn_diamond_instant_yellow", { quiet = true }) then
            -- Wave 56.92 (ISS-542a9079 / mumu2 720p): At 720p, Alliance Shop's yellow coin buy button shares
            -- `0xFFB80F`/`0xFFB80E` with `btn_diamond_instant_yellow`. When BOTH `alliance_shop_confirm_header` AND
            -- positive-whitelist `btn_alliance_shop_buy_coin` (silver-blue coin icon!) match, yield to
            -- `shared_shop.stepBuy` (strict `verifySlotCurrency` + `r.canSpend`/`r.commitSpend` fail-closed!) instead
            -- of bouncing `key:back` forever; all non-whitelisted diamond modals are STILL immediately dismissed!
            local isWhitelistedAllianceCoinConfirm = opts.anchors
                and opts.anchors.alliance_shop_confirm_header
                and opts.anchors.btn_alliance_shop_buy_coin
                and r.exists("alliance_shop_confirm_header", { quiet = true })
                and r.exists("btn_alliance_shop_buy_coin", { quiet = true })
            if not isWhitelistedAllianceCoinConfirm then
                if M.dismissModalCloseX(r, tracker, opts.anchors, "modal_close_x_mid", {
                    reason = "dismiss_diamond_confirm_modal",
                    afterMs = delay + 900,
                    resetDialogue = true,
                }) or (opts.anchors and opts.anchors.modal_upgrade_close_x and M.dismissModalCloseX(r, tracker, opts.anchors, "modal_upgrade_close_x", {
                    reason = "dismiss_diamond_confirm_modal",
                    afterMs = delay + 900,
                    resetDialogue = true,
                })) or (opts.anchors and opts.anchors.modal_close_x_upper and M.dismissModalCloseX(r, tracker, opts.anchors, "modal_close_x_upper", {
                    reason = "dismiss_diamond_confirm_modal",
                    afterMs = delay + 900,
                    resetDialogue = true,
                })) then
                    return true
                end
                r.key("back", { afterMs = delay + 900 })
                r.trace("recovery", { reason = "dismiss_diamond_confirm_key_back" })
                tracker.resetStreak()
                tracker.noActionRounds = 0
                tracker.dialogueStreak = 0
                return true
            end
        end
        -- ISS-MUMU2-02 guard: `banner_chapter_reward` is a centered full-screen celebration overlay and
        -- must never false-hit inside subscreens, Hero Detail, Building Sheets, or `野外探索` / high-X preview modals.
        local hasHighModalX = opts.anchors and opts.anchors.modal_wilderness_explore_close_x
            and r.exists("modal_wilderness_explore_close_x", { quiet = true })
        if not inSubscreen and not onHeroDetail and not onBuildingSheet and not hasHighModalX
            and r.tapAnchor("banner_chapter_reward", { afterMs = delay + 250 }) then
            tracker.lastInterruptActionRound = tracker.totalRounds or 0
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        -- ISS-00039397 guard: a real dimmed `点击任意位置退出` overlay dims the entire screen and
        -- NEVER coexists with bright City/World HUD, `<` back arrow, or active Furnace/Building sheets
        -- (whose disabled gray `升级 00:01:00` button sits at bottom center).
        if not inSubscreen and not hasBottomNavHud and not hasTopBackArrow and not onBuildingSheet then
            local ptx, pty, ptm = r.find("prompt_tap_to_exit", { quiet = true })
            if ptx then
                tracker.tapMatch(r, opts.anchors, "prompt_tap_to_exit", ptx, pty, ptm, delay + 250)
                tracker.lastInterruptActionRound = tracker.totalRounds or 0
                tracker.resetStreak()
                tracker.noActionRounds = 0
                tracker.dialogueStreak = 0
                return true
            end
        end
        -- Wave 56.109 (ISS-df2a8fe1): Fullscreen hero/troop reveal overlays never coexist with subscreens, `<` back arrow, HUD, or building sheets.
        if not inSubscreen and not hasBottomNavHud and not hasTopBackArrow and not onBuildingSheet
            and (r.tapAnchor("prompt_hero_continue_purple", { afterMs = delay + 350 })
                or r.tapAnchor("prompt_hero_continue_blue", { afterMs = delay + 350 })
                or (opts.anchors and opts.anchors.prompt_troop_unlock_continue
                    and r.tapAnchor("prompt_troop_unlock_continue", { quiet = true, afterMs = delay + 350 }))) then
            tracker.lastInterruptActionRound = tracker.totalRounds or 0
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        -- Wave 56.120 (Ops Wave 85 / mumu2:ISS-39538ae1 #170): Fullscreen recruit/claim reward overlays
        -- (`prompt_recruit_tap_exit` / `banner_recruit_reward`) NEVER coexist with active subscreens (e.g. Regular
        -- Events `联盟争霸赛` blue banner matching `banner_recruit_reward` at (367,247) while `events_regular_title_3res`
        -- is visible), bright City/World HUD, Hero Detail, Building Sheets, or high-X modals.
        -- Deliberately omits `not hasTopBackArrow` so genuine Hero Recruit reward screens (which keep a bright top-left
        -- `<` arrow across all 3 devices) still dismiss cleanly. Also enforces a bounded consecutive-tap cap (`< 3`,
        -- strictly below gmRuntime's `stagnantWarnActions = 4`) as defense-in-depth against unknown blue banners.
        if not inSubscreen and not onCityOrWorldHud and not hasBottomNavHud
            and not onHeroDetail and not onBuildingSheet and not hasHighModalX then
            if (tracker.recruitRewardTapStreak or 0) < 3 then
                if r.tapAnchor("prompt_recruit_tap_exit", { afterMs = delay + 350 })
                    or r.tapAnchor("banner_recruit_reward", { afterMs = delay + 350 }) then
                    tracker.recruitRewardTapStreak = (tracker.recruitRewardTapStreak or 0) + 1
                    tracker.recruitRewardCapTraced = false
                    tracker.lastInterruptActionRound = tracker.totalRounds or 0
                    tracker.resetStreak()
                    tracker.noActionRounds = 0
                    tracker.dialogueStreak = 0
                    return true
                else
                    tracker.recruitRewardTapStreak = 0
                    tracker.recruitRewardCapTraced = false
                end
            elseif r.exists("prompt_recruit_tap_exit", { quiet = true })
                or r.exists("banner_recruit_reward", { quiet = true }) then
                if not tracker.recruitRewardCapTraced then
                    tracker.recruitRewardCapTraced = true
                    r.trace("recruit_reward_banner_cap_yield", {
                        streak = tracker.recruitRewardTapStreak,
                        state = curStateName,
                    })
                end
            else
                tracker.recruitRewardTapStreak = 0
                tracker.recruitRewardCapTraced = false
            end
        else
            tracker.recruitRewardTapStreak = 0
            tracker.recruitRewardCapTraced = false
        end
        if r.tapAnchor("popup_app_rating", { afterMs = delay + 250 }) then
            r.trace("recovery", { reason = "dismiss_app_rating_popup" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if opts.anchors and opts.anchors.toast_alliance_recruit_close_x
            and r.tapAnchor("toast_alliance_recruit_close_x", { quiet = true, afterMs = delay }) then
            r.trace("recovery", { reason = "dismiss_alliance_recruit_toast" })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            return true
        end
        if opts.anchors and opts.anchors.modal_vip_login_days_close_x
            and M.dismissModalCloseX(r, tracker, opts.anchors, "modal_vip_login_days_close_x", {
                reason = "dismiss_vip_login_days_modal",
                afterMs = delay + 900,
                resetDialogue = true,
            }) then
            return true
        end
        if opts.anchors and opts.anchors.modal_vip_login_close_x
            and M.dismissModalCloseX(r, tracker, opts.anchors, "modal_vip_login_close_x", {
                reason = "dismiss_vip_login_modal",
                afterMs = delay + 900,
                resetDialogue = true,
            }) then
            return true
        end
        -- Wave 56 (ISS-ed804dbc): Dismiss `问卷调查` survey parchment popup via its red-ribbon white `X` FIRST!
        if opts.anchors and opts.anchors.modal_survey_close_x
            and M.dismissModalCloseX(r, tracker, opts.anchors, "modal_survey_close_x", {
                reason = "dismiss_survey_modal",
                afterMs = delay + 900,
                resetDialogue = true,
            }) then
            return true
        end
        -- Wave 56 (ISS-ed804dbc): `modal_return_welcome_x` NEVER coexists with clean City/World HUD or `问卷调查`!
        if not onCityOrWorldHud
            and opts.anchors and opts.anchors.modal_return_welcome_x
            and M.dismissModalCloseX(r, tracker, opts.anchors, "modal_return_welcome_x", {
                reason = "dismiss_return_welcome_modal",
                afterMs = delay + 900,
                resetDialogue = true,
            }) then
            return true
        end
        if opts.anchors and opts.anchors.modal_promo_bundle_close_x
            and M.dismissModalCloseX(r, tracker, opts.anchors, "modal_promo_bundle_close_x", {
                reason = "dismiss_promo_bundle_modal",
                afterMs = delay + 900,
                resetDialogue = true,
            }) then
            return true
        end
        if opts.anchors and opts.anchors.modal_promo_harvest_close_x
            and M.dismissModalCloseX(r, tracker, opts.anchors, "modal_promo_harvest_close_x", {
                reason = "dismiss_promo_harvest_modal",
                afterMs = delay + 900,
                resetDialogue = true,
            }) then
            return true
        end
        if opts.anchors and opts.anchors.modal_promo_carnival_close_x
            and M.dismissModalCloseX(r, tracker, opts.anchors, "modal_promo_carnival_close_x", {
                reason = "dismiss_promo_carnival_modal",
                afterMs = delay + 900,
                resetDialogue = true,
            }) then
            return true
        end
        if opts.anchors and opts.anchors.modal_promo_harvest_blessing_x
            and M.dismissModalCloseX(r, tracker, opts.anchors, "modal_promo_harvest_blessing_x", {
                reason = "dismiss_promo_harvest_blessing_modal",
                afterMs = delay + 900,
                resetDialogue = true,
            }) then
            return true
        end
        if opts.anchors and opts.anchors.modal_promo_icefire_close_x
            and M.dismissModalCloseX(r, tracker, opts.anchors, "modal_promo_icefire_close_x", {
                reason = "dismiss_promo_icefire_modal",
                afterMs = delay + 900,
                resetDialogue = true,
            }) then
            return true
        end
        -- Wave 56.83 (Ops Wave 48): Strictly zero-spend 1-round dismiss for `秘宝三选一` cash promo overlay
        -- via upper-right golden `×` (`x≈1340, y≈565`), NEVER touching bottom `US$4.99`/`9.99`/`19.99` tiles!
        if opts.anchors and opts.anchors.modal_promo_mibao_3pick1_close_x
            and M.dismissModalCloseX(r, tracker, opts.anchors, "modal_promo_mibao_3pick1_close_x", {
                reason = "dismiss_promo_mibao_3pick1_modal",
                afterMs = delay + 900,
                resetDialogue = true,
            }) then
            return true
        end
        if opts.anchors and opts.anchors.modal_blizzard_close_x
            and M.dismissModalCloseX(r, tracker, opts.anchors, "modal_blizzard_close_x", {
                reason = "dismiss_blizzard_modal",
                afterMs = delay + 900,
                resetDialogue = true,
            }) then
            return true
        end
        -- Wave 55.3 + Wave 56.117 (Ops Wave 82 / mumu1_20261213_082813_ffe5 R48):
        -- 1. Do NOT intercept `intel_battle_victory_banner` while `tracker.inExploreCombat == true`
        --    so `mod_exploration.lua` handles victory cleanly (`explore_battle_win` + `btn_explore_next_stage`/`btn_explore_return_city`)
        --    and never misclassifies a win as `combat_returned_city_no_victory`!
        -- 2. A genuine dimmed full-screen Intel/Adventure Victory overlay NEVER coexists with City/World HUD
        --    (`onCityOrWorldHud`/`hasBottomNavHud`/`hasCityBtn`/`hasWorldBtn`), top-left `<` back arrow
        --    (`hasTopBackArrow`), subscreens (`inSubscreen`), Hero Detail (`onHeroDetail`), or Building Sheets
        --    (`onBuildingSheet`) — eliminates 16:9 City Cookhouse roof FP at `(759,935)`!
        if not tracker.inExploreCombat
            and not onCityOrWorldHud and not hasBottomNavHud and not hasCityBtn and not hasWorldBtn
            and not hasTopBackArrow and not inSubscreen and not onHeroDetail and not onBuildingSheet
            and opts.anchors and opts.anchors.intel_battle_victory_banner
            and r.exists("intel_battle_victory_banner", { quiet = true }) then
            tracker.lastExploreVictoryAt = os.time()
            if opts.anchors.btn_explore_return_city
                and r.tapAnchor("btn_explore_return_city", { quiet = true, afterMs = delay + 550 }) then
                r.trace("explore_battle_win", { source = "global_interrupt_victory" })
                r.trace("recovery", { reason = "dismiss_intel_victory_return_city" })
            else
                -- ISS-27e563b0: attach="bottom" lands y=2400..2432 on 1440x2560 and y=3040 on 1440x3200
                -- (`点击任意位置退出`), strictly below locked `自动挑战下一关` (y~2218 on 1440x2560).
                r.tap(720, 3040, { attach = "bottom", label = "intel_battle_victory_exit", afterMs = delay + 550 })
                r.trace("recovery", { reason = "dismiss_intel_victory_banner" })
            end
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        -- Wave 56.42 (ISS-e08d9c03) + Wave 56.106 (Ops Wave 71 / mumu2_20261210_003212_bd98):
        -- Dismiss BOTH Arena Victory (`arena_result_vs_badge`) AND Defeat (`arena_result_defeat_vs_badge`) via safe
        -- bottom `点击任意位置退出` ONLY (strictly below orange `获得传说英雄` cash promo bar!). Defer to `mod_arena.lua`
        -- while `tracker.inArenaFlow == true` so `loop_arena_combat` leaves critical section cleanly and emits `arena_battle_done`.
        local arenaCombatResumeArmed = tracker.hasArenaCombatResume == true
            and (tonumber(M.persistGet(r, "arena_combat_active_until_ts")) or 0) > os.time()
        if not tracker.inArenaFlow and not arenaCombatResumeArmed and onArenaResultScreen then
            r.tap(720, 3085, { attach = "bottom", label = "arena_result_exit", afterMs = delay + 450 })
            r.trace("recovery", { reason = "dismiss_arena_result_overlay", outcome = arenaResultOutcome })
            tracker.arenaCombatWait = 0
            tracker.inArenaFlow = false
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if type(opts.extraInterrupt) == "function" then
            if opts.extraInterrupt(r) then
                tracker.resetStreak()
                tracker.noActionRounds = 0
                tracker.dialogueStreak = 0
                return true
            end
        end
        return false
    end)
end

-- Wave 56.23 (ISS-cce2a497): Theme-independent Game Loading / Reconnect Splash Screen detector.
function M.isLoadingSplash(r, anchors)
    if not anchors or not anchors.game_loading_splash_logo then return false end
    return r.exists("game_loading_splash_logo", { quiet = true })
end

-- Wave 56.24 (ISS-da9fb8f7) + Wave 56.42 (ISS-e08d9c03): Cross-resolution Exploration/Expedition Arena (`探险竞技场` /
-- `万国远征竞技场`) detector (`arena_main_banner_marker` + `arena_main_reward_icon` + legacy headers), strictly excluding
-- City/World HUD, World March/Gather Deploy (`出征`), Explore Hub/Deploy, Hero, Research, and Barracks!
function M.isArenaScreen(r, anchors)
    if not anchors then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    if (anchors.btn_world_march_deploy_blue and r.exists("btn_world_march_deploy_blue", { quiet = true }))
        or (anchors.btn_world_gather_deploy_blue and r.exists("btn_world_gather_deploy_blue", { quiet = true }))
        or (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
        or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
        or (anchors.btn_explore_battle and r.exists("btn_explore_battle", { quiet = true }))
        or (anchors.btn_explore_battle_universal and r.exists("btn_explore_battle_universal", { quiet = true }))
        or (anchors.btn_explore_battle_boss_universal and r.exists("btn_explore_battle_boss_universal", { quiet = true }))
        or (anchors.explore_idle_chest and r.exists("explore_idle_chest", { quiet = true }))
        or (anchors.explore_idle_chest_720p and r.exists("explore_idle_chest_720p", { quiet = true }))
        or (anchors.explore_idle_chest_full and r.exists("explore_idle_chest_full", { quiet = true }))
        or (anchors.explore_idle_chest_pill_green and r.exists("explore_idle_chest_pill_green", { quiet = true }))
        or (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
        or (anchors.hero_list_sort_dropdown and r.exists("hero_list_sort_dropdown", { quiet = true }))
        or (anchors.hero_recruit_preview_icon and r.exists("hero_recruit_preview_icon", { quiet = true }))
        or (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
        or (anchors.events_regular_screen_header and r.exists("events_regular_screen_header", { quiet = true }))
        or (anchors.events_regular_screen_header_16x9 and r.exists("events_regular_screen_header_16x9", { quiet = true }))
        or (anchors.truck_ongoing_screen_marker and r.exists("truck_ongoing_screen_marker", { quiet = true }))
        or (anchors.truck_btn_record_bottom and r.exists("truck_btn_record_bottom", { quiet = true })) then
        return false
    end
    -- Wave 56.80 + Wave 56.91 (Ops Wave 56 / mumu2_20261209_005739_4895): Evaluate Arena-unique markers BEFORE
    -- `explore_hub_header` AND without letting 720p `research_screen_marker` false hits suppress `arena_screen_header_720p`!
    local arenaUniqueHit = (anchors.arena_main_banner_marker and r.exists("arena_main_banner_marker", { quiet = true }))
        or (anchors.arena_main_reward_icon and r.exists("arena_main_reward_icon", { quiet = true }))
        or (anchors.arena_screen_header_720p and r.exists("arena_screen_header_720p", { quiet = true }))
        or false
    if arenaUniqueHit then
        return true
    end
    if anchors.research_screen_marker and r.exists("research_screen_marker", { quiet = true }) then
        return false
    end
    return (anchors.arena_screen_header and r.exists("arena_screen_header", { quiet = true }))
        or (anchors.arena_screen_header_16x9 and r.exists("arena_screen_header_16x9", { quiet = true }))
        or false
end

-- Wave 56.106 (Ops Wave 71 / mumu2_20261210_003212_bd98 C2): Invariant Arena Challenge List (`挑战列表`) detector.
-- Combines chest-independent `modal_arena_list_title_header`, legacy `modal_arena_list_header`, and defense-in-depth
-- (`modal_upgrade_close_x` + any crossed-swords opponent button) so post-5/5 chest state changes NEVER blind detection.
function M.isArenaChallengeList(r, anchors)
    if not anchors then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    if anchors.modal_arena_list_title_header and r.exists("modal_arena_list_title_header", { quiet = true }) then
        return true
    end
    if anchors.modal_arena_list_header and r.exists("modal_arena_list_header", { quiet = true }) then
        return true
    end
    if anchors.modal_upgrade_close_x and r.exists("modal_upgrade_close_x", { quiet = true }) then
        if (anchors.btn_arena_fight_swords_row5 and r.exists("btn_arena_fight_swords_row5", { quiet = true }))
            or (anchors.btn_arena_fight_swords_row4 and r.exists("btn_arena_fight_swords_row4", { quiet = true }))
            or (anchors.btn_arena_fight_swords and r.exists("btn_arena_fight_swords", { quiet = true })) then
            return true
        end
    end
    return false
end

-- Wave 56.106 (Ops Wave 71 / mumu2_20261210_003212_bd98 C1-C2): Cross-resolution Arena Result screen detector
-- covering BOTH Victory (`胜利`, `arena_result_vs_badge`) AND Defeat (`失败`, `arena_result_defeat_vs_badge`).
-- Returns `(true, "victory" | "defeat")` or `(false, nil)`.
function M.isArenaResultScreen(r, anchors)
    if not anchors then return false, nil end
    if anchors.arena_result_vs_badge and r.exists("arena_result_vs_badge", { quiet = true }) then
        return true, "victory"
    end
    if anchors.arena_result_defeat_vs_badge and r.exists("arena_result_defeat_vs_badge", { quiet = true }) then
        return true, "defeat"
    end
    return false, nil
end

-- Wave 56.76 (Ops Wave 41): Durable Quick-Queue unlock flag (`qq_unlocked=1` in `rt.persist`).
-- Once a Lv.7+ account unlocks Quick-Queue it never reverts; remembering unlock prevents `-50°C` blizzard
-- frost occlusion from misrouting Lv.15+ `furnace` / `troops` into Pre-QQ (<Lv.7) blind taps!
-- Wave 56.79 (Ops Wave 44 / P0 ISS-3ad1173b / hsqsl#102): Strict P0 City HUD paid-rail & chrome exclusion mask for
-- ALL floating world-space city bubbles (`signal_city_hospital_wounded_bubble`, `btn_building_alliance_help_bubble[_city]`)
-- across 20:9 (`1440x3200`), 16:9 (`1440x2560`), and 0.5x (`720x1280`). Covers BOTH columns of the top-right HUD event/
-- paid-pack rail (`x >= 0.67*W, y <= 0.44*H`: `超值活动`, `登录好礼`, `首充`, `秘宝二选一`, `霜龙霸主`, `除雪小分队`,
-- `常规活动`, `生存者试炼`, `钓鱼锦标赛`, `妙趣奇旅`, `宝石大师礼包`) PLUS Wave 60 `rt.isInHudPaidRail`, top diamond/cash
-- bar, bottom nav bar, bottom-right HUD rail, and left Quick-Queue edge!
function M.isCityBubbleInHudExclusionZone(r, tx, ty)
    local nx, ny = tonumber(tx), tonumber(ty)
    if not nx or not ny then
        return true, "invalid_coord", 0, 0
    end
    local devW, devH = 1440, 3200
    if type(getScreenSize) == "function" then
        local gw, gh = getScreenSize()
        if type(gw) == "number" and gw > 0 and type(gh) == "number" and gh > 0 then
            devW, devH = gw, gh
        end
    end
    local pctW = nx / devW
    local pctH = ny / devH
    if r and type(r.isInHudPaidRail) == "function" and r.isInHudPaidRail(nx, ny) then
        return true, "runtime_paid_rail", pctW, pctH
    end
    if pctH < 0.14 then
        return true, "top_hud_bar", pctW, pctH
    end
    if pctW >= 0.67 and pctH <= 0.44 then
        return true, "top_right_event_paid_rail", pctW, pctH
    end
    if pctW >= 0.80 and pctH >= 0.72 then
        return true, "bottom_right_hud_rail", pctW, pctH
    end
    if pctH >= 0.87 then
        return true, "bottom_nav_bar", pctW, pctH
    end
    if pctW <= 0.08 then
        return true, "left_edge_hud", pctW, pctH
    end
    return false, nil, pctW, pctH
end

-- Finds a floating world-space City bubble anchor and validates its computed tap point against `isCityBubbleInHudExclusionZone`.
-- Returns: (infoTable | nil), status ("safe" | "hud_zone_blocked" | "not_found"), blockedInfo.
function M.findSafeCityBubble(r, anchors, anchorName, opts)
    opts = opts or {}
    if not (anchors and anchorName and anchors[anchorName]) then
        return nil, "not_found", nil
    end
    local px, py, m = r.find(anchorName, { quiet = opts.quiet ~= false })
    if not px then
        return nil, "not_found", nil
    end
    local spec = anchors[anchorName]
    local sx, sy = r.getScale()
    if m and m.scaleX and m.scaleY then
        sx, sy = m.scaleX, m.scaleY
    end
    local safeSx = (sx and sx > 0) and sx or 1.0
    local safeSy = (sy and sy > 0) and sy or 1.0
    local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
    local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
    local tx = math.floor(px + ox * safeSx + 0.5)
    local ty = math.floor(py + oy * safeSy + 0.5)
    local blocked, zone, pctW, pctH = M.isCityBubbleInHudExclusionZone(r, tx, ty)
    if blocked then
        local info = {
            anchor = anchorName,
            x = px,
            y = py,
            tx = tx,
            ty = ty,
            zone = zone,
            pctW = math.floor(pctW * 1000 + 0.5) / 10,
            pctH = math.floor(pctH * 1000 + 0.5) / 10,
        }
        if opts.silentBlock ~= true then
            r.trace("city_bubble_hud_zone_blocked", info)
        end
        return nil, "hud_zone_blocked", info
    end
    return {
        anchor = anchorName,
        x = px,
        y = py,
        tx = tx,
        ty = ty,
        match = m,
        pctW = math.floor(pctW * 1000 + 0.5) / 10,
        pctH = math.floor(pctH * 1000 + 0.5) / 10,
    }, "safe", nil
end

-- Safely taps a floating City bubble ONLY when its tap target lies strictly outside all HUD / paid-rail exclusion zones.
-- Returns: tapped (bool), status ("tapped" | "hud_zone_blocked" | "not_found" | "same_spot_capped"), infoOrBlocked.
function M.tapSafeCityBubble(r, tracker, anchors, anchorName, opts)
    opts = opts or {}
    local info, status, blockedInfo = M.findSafeCityBubble(r, anchors, anchorName, opts)
    if status ~= "safe" or not info then
        return false, status, blockedInfo
    end
    local maxSameSpot = tonumber(opts.maxSameSpot) or 0
    if maxSameSpot > 0 and tracker and tracker.isSameSpot(anchorName, info.x, info.y) and tracker.streak >= maxSameSpot then
        return false, "same_spot_capped", info
    end
    local tapped = r.tap(info.tx, info.ty, {
        raw = true,
        anchor = anchorName,
        label = opts.label or anchorName,
        afterMs = opts.afterMs or (tracker and (tracker.actionDelayMs + 550)) or 1100,
    })
    if tapped and tracker and type(tracker.recordTap) == "function" then
        tracker.recordTap(anchorName, info.x, info.y)
    end
    return tapped == true, tapped and "tapped" or "hud_zone_blocked", info
end

-- Wave 56.130 (Ops Wave 95 / mumu3:ISS-51b59cbf): Bottom-nav padlock check covering BOTH pre-Explore (Lv.1-3 Slot 1)
-- AND post-Explore / pre-Quick-Queue (Lv.4-6 Slot 5 Alliance padlock, which stays padlocked until Lv.7 Alliance/QQ).
function M.isPreQuickQueuePadlocked(r, anchors)
    if not anchors then return false end
    return cachedAnchorExists(r, anchors, "hud_bottom_nav_explore_padlock")
        or cachedAnchorExists(r, anchors, "hud_bottom_nav_alliance_padlock")
end

function M.markQuickQueueUnlocked(r, tracker, anchors)
    if tracker and tracker.preExploreEarlyGame == true then
        return
    end
    if M.isPreQuickQueuePadlocked(r, anchors) then
        return
    end
    if r and type(r.persistSet) == "function" then
        local cur = M.persistGet(r, "qq_unlocked")
        if cur ~= 1 and cur ~= "1" then
            M.persistSet(r, "qq_unlocked", 1)
        end
        if M.persistGet(r, "qq_edge_miss_streak") ~= nil then
            M.persistDelete(r, "qq_edge_miss_streak")
        end
    end
end

function M.clearQuickQueueUnlocked(r)
    if not r then return false end
    local v1 = M.persistGet(r, "qq_unlocked")
    local v2 = M.persistGet(r, "quick_queue_unlocked")
    local had = (v1 == 1 or v1 == "1" or v1 == true or v2 == 1 or v2 == "1" or v2 == true)
    if v1 ~= nil then M.persistDelete(r, "qq_unlocked") end
    if v2 ~= nil then M.persistDelete(r, "quick_queue_unlocked") end
    if M.persistGet(r, "qq_edge_miss_streak") ~= nil then M.persistDelete(r, "qq_edge_miss_streak") end
    return had
end

function M.isQuickQueueKnownUnlocked(r, tracker, anchors)
    if not r then return false end
    if tracker and tracker.preExploreEarlyGame == true then
        return false
    end
    if M.isPreQuickQueuePadlocked(r, anchors) then
        return false
    end
    local v = M.persistGet(r, "qq_unlocked")
    return v == 1 or v == "1" or v == true
end

-- 100% background-immune Left Quick-Queue Tab detection & open/close helpers.
function M.hasQuickQueueRedDot(r, anchors)
    if not anchors then return false end
    if M.isPreQuickQueuePadlocked(r, anchors) then
        return false
    end
    local hit = (anchors.hud_quick_queue_tab_red and r.exists("hud_quick_queue_tab_red", { quiet = true }))
        or (anchors.hud_quick_queue_tab_blizzard_red and r.exists("hud_quick_queue_tab_blizzard_red", { quiet = true }))
        or (anchors.hud_quick_queue_tab_frost_red and r.exists("hud_quick_queue_tab_frost_red", { quiet = true }))
    if hit then
        M.markQuickQueueUnlocked(r, nil, anchors)
        return true
    end
    return false
end

function M.hasQuickQueueTab(r, anchors)
    if not anchors then return false end
    -- Wave 56.123 (Ops Wave 88) + Wave 56.130 (Ops Wave 95 / mumu3:ISS-51b59cbf): Pre-Quick-Queue Lv.1-6 accounts
    -- (bottom nav Explore or Alliance padlocked) have NOT unlocked Left Quick-Queue yet; reject tab FPs!
    if M.isPreQuickQueuePadlocked(r, anchors) then
        return false
    end
    local strongTabHit = (anchors.hud_quick_queue_tab_red and r.exists("hud_quick_queue_tab_red", { quiet = true }))
        or (anchors.hud_quick_queue_tab_blizzard_red and r.exists("hud_quick_queue_tab_blizzard_red", { quiet = true }))
        or (anchors.hud_quick_queue_tab_frost_red and r.exists("hud_quick_queue_tab_frost_red", { quiet = true }))
        or (anchors.hud_quick_queue_tab and r.exists("hud_quick_queue_tab", { quiet = true }))
        or (anchors.hud_quick_queue_tab_snow and r.exists("hud_quick_queue_tab_snow", { quiet = true }))
    if strongTabHit then
        M.markQuickQueueUnlocked(r, nil, anchors)
        return true
    end
    -- Dusk/dark edge-tab variants can false-hit dark scenery/buildings; allow detection on unlocked HUDs without
    -- poisoning durable `qq_unlocked=1` until an actual QQ drawer tab/marker confirms unlock!
    if (anchors.hud_quick_queue_tab_dark and r.exists("hud_quick_queue_tab_dark", { quiet = true }))
        or (anchors.hud_quick_queue_tab_dusk and r.exists("hud_quick_queue_tab_dusk", { quiet = true })) then
        return true
    end
    return false
end

function M.openQuickQueue(r, anchors, delay)
    if M.isPreQuickQueuePadlocked(r, anchors) then
        return false
    end
    local afterMs = delay or 550
    for _, key in ipairs({
        "hud_quick_queue_tab_red",
        "hud_quick_queue_tab_blizzard_red",
        "hud_quick_queue_tab_frost_red",
        "hud_quick_queue_tab",
        "hud_quick_queue_tab_dark",
        "hud_quick_queue_tab_dusk",
        "hud_quick_queue_tab_snow",
    }) do
        if anchors and anchors[key] and r.tapAnchor(key, { quiet = true, afterMs = afterMs }) then
            if key ~= "hud_quick_queue_tab_dark" and key ~= "hud_quick_queue_tab_dusk" then
                M.markQuickQueueUnlocked(r, nil, anchors)
            end
            return true
        end
    end
    return false
end

-- Wave 56.82 (Ops Wave 47 / phone_face + ISS-9c1243ea): Cross-resolution left-edge Quick-Queue open fallback.
-- Places taps strictly inside the `[0..65]` `BtnArrow` interior (`x=38..46` @ 1440w, `x=19..23` @ 720w) clear of
-- Android/MIUI's `0..24px` left-edge back-gesture exclusion zone, and uses aspect-aware Y (`1490` on 20:9 vs `1100`
-- on 16:9 / `550` on 720p — fixing the 70px/35px downward drift of legacy `r.tap(24, 1495, { attach = "left" })`!).
function M.tapQuickQueueEdgeFallback(r, delay, opts)
    opts = opts or {}
    local attempt = tonumber(opts.attempt) or 1
    local afterMs = delay or 650
    local label = opts.label or "qq_edge_fallback_tap"
    local tx = 38
    local dy = 0
    local dur = 60
    if attempt == 2 then
        -- Wave 56.96 (Ops Wave 61 / phone_20261209_121729_60d7): Keep retry strictly inside [34..42] interior
        -- instead of drifting out to x=46..48 outer bevel (where phone missed 3/4 times!).
        tx = 36
        dur = 90
    elseif attempt >= 3 then
        tx = 40
        dy = -25
        dur = 110
    end
    local isTall = M.isTall20x9Screen()
    local baseY = isTall and (1490 + dy) or (1100 + dy)
    local tapOpts = {
        attach = "left",
        jitter = 2,
        durationMs = dur,
        label = label,
        afterMs = afterMs,
    }
    if not isTall then
        tapOpts.capture = { 1440, 2560 }
    end
    r.tap(tx, baseY, tapOpts)
    return true
end

-- Wave 56.76 (Ops Wave 41): Frost-immune `城镇` active tab detector (accepts both legacy `quick_queue_tab_city_active`
-- AND right-half frost-immune `quick_queue_tab_city_active_frost` at `x >= 169` outside `-50°C` blizzard ice vignette!).
function M.isQuickQueueCityTabActive(r, anchors)
    if not anchors then return false end
    return cachedAnchorExists(r, anchors, "quick_queue_tab_city_active")
        or cachedAnchorExists(r, anchors, "quick_queue_tab_city_active_frost")
end

-- Wave 56.79 + Wave 56.84 (Ops Wave 44/49 / ISS-ca2c20a3 + ISS-17f135a6): Cross-res `日常` (Tab 3) active detector.
-- Includes 100% opaque `quick_queue_tab_daily_active_opaque` (zero translucent `野外` pixels; immune to snow/building shift
-- across 20:9 `1440x3200`, 16:9 `1440x2560` & 0.5x `720x1280`!) alongside legacy anchors.
function M.isQuickQueueDailyTabActive(r, anchors)
    if not anchors then return false end
    return cachedAnchorExists(r, anchors, "quick_queue_tab_daily_active_opaque")
        or cachedAnchorExists(r, anchors, "quick_queue_tab_daily_active")
        or cachedAnchorExists(r, anchors, "quick_queue_tab_daily_active_16x9")
end

-- Wave 56.84 (Ops Wave 49 / ISS-17f135a6): Cross-res vertical scroll inside an open Quick-Queue Tab 3 (`日常`) drawer
-- to reveal below-the-fold rows (`联盟激励 / 每日活跃激励 可领取`, `灯塔情报`, `仓库补给`, `丰盛的招待`) on 16:9/720p & 20:9!
-- Swipe stays strictly inside the drawer center (`x ~ 450 @ 1440w`, >450px clear of `<` handle & right-side HUD!).
function M.scrollQuickQueueDailyDown(r, anchors, delay)
    local afterMs = delay or 550
    local headerSpecs = {
        { key = "quick_queue_tab_daily_active_opaque", y1Off = 1040, y2Off = 240 },
        { key = "quick_queue_tab_daily_active", y1Off = 1000, y2Off = 200 },
        { key = "quick_queue_tab_daily_active_16x9", y1Off = 1005, y2Off = 205 },
        { key = "quick_queue_tab_city_inactive", y1Off = 1040, y2Off = 240 },
    }
    if anchors then
        for i = 1, #headerSpecs do
            local sp = headerSpecs[i]
            if anchors[sp.key] then
                local ax, ay, am = r.find(sp.key, { quiet = true })
                if ax then
                    local sx, sy = r.getScale()
                    if am and am.scaleX and am.scaleY then
                        sx, sy = am.scaleX, am.scaleY
                    end
                    sx = (sx and sx > 0) and sx or 1.0
                    sy = (sy and sy > 0) and sy or 1.0
                    local swipeX = math.floor(450 * sx + 0.5)
                    local y1 = math.floor(ay + sp.y1Off * sy + 0.5)
                    local y2 = math.floor(ay + sp.y2Off * sy + 0.5)
                    r.swipe(swipeX, y1, swipeX, y2, 380, { raw = true, afterMs = afterMs })
                    r.resetStagnation()
                    return true, sp.key
                end
            end
        end
    end
    local isTall = M.isTall20x9Screen()
    local swipeOpts = { attach = "left", afterMs = afterMs }
    if not isTall then
        swipeOpts.capture = { 1440, 2560 }
    end
    r.swipe(450, isTall and 1920 or 1535, 450, isTall and 1120 or 735, 380, swipeOpts)
    r.resetStagnation()
    return true, "fixed_left_fallback"
end

-- Wave 56.79 (Ops Wave 44 / ISS-ca2c20a3): Deterministically switch an open Quick-Queue drawer to Tab 3 (`日常`),
-- tapping `quick_queue_tab_daily_red` directly when visible, else anchor-relative off `quick_queue_drawer_marker` /
-- `quick_queue_tab_city_active` / `quick_queue_tab_city_active_frost` (100% cross-res safe across 20:9, 16:9 & 720p!).
function M.trySwitchQuickQueueToDailyTab(r, anchors, delay)
    local afterMs = delay or 500
    if M.isQuickQueueDailyTabActive(r, anchors) then
        return true, "already_daily"
    end
    if anchors and anchors.quick_queue_tab_daily_red
        and r.tapAnchor("quick_queue_tab_daily_red", { quiet = true, afterMs = afterMs }) then
        r.resetStagnation()
        return true, "daily_red_anchor"
    end
    if anchors and anchors.quick_queue_drawer_marker then
        local mx, my, mm = r.find("quick_queue_drawer_marker", { quiet = true })
        if mx then
            local sx, sy = r.getScale()
            if mm and mm.scaleX and mm.scaleY then
                sx, sy = mm.scaleX, mm.scaleY
            end
            r.tap(math.floor(mx + 290 * sx + 0.5), math.floor(my - 35 * sy + 0.5), {
                raw = true,
                label = "quick_queue_tab_daily_from_marker",
                afterMs = afterMs,
            })
            r.resetStagnation()
            return true, "drawer_marker_relative"
        end
    end
    for _, cityKey in ipairs({ "quick_queue_tab_city_active", "quick_queue_tab_city_active_frost", "quick_queue_tab_city_inactive" }) do
        if anchors and anchors[cityKey] then
            local cx, cy, cm = r.find(cityKey, { quiet = true })
            if cx then
                local sx, sy = r.getScale()
                if cm and cm.scaleX and cm.scaleY then
                    sx, sy = cm.scaleX, cm.scaleY
                end
                local dx = (cityKey == "quick_queue_tab_city_active_frost") and 500 or 580
                r.tap(math.floor(cx + dx * sx + 0.5), math.floor(cy + 25 * sy + 0.5), {
                    raw = true,
                    label = "quick_queue_tab_daily_from_city",
                    afterMs = afterMs,
                })
                r.resetStagnation()
                return true, "city_tab_relative"
            end
        end
    end
    r.tap(737, 910, { attach = "left", label = "quick_queue_tab_daily_fallback", afterMs = afterMs })
    r.resetStagnation()
    return true, "fixed_left_fallback"
end

-- Wave 56.76 (Ops Wave 41): Deterministically switch an open Quick-Queue drawer to Tab 1 (`城镇`), using
-- `quick_queue_tab_city_inactive` first, then exact anchor-relative coordinates off `quick_queue_drawer_marker` /
-- `quick_queue_tab_daily_active*` (100% immune to 720p font blur & `-50°C` blizzard frost!).
function M.trySwitchQuickQueueToCityTab(r, anchors, delay)
    local afterMs = delay or 450
    if anchors and anchors.quick_queue_tab_city_inactive
        and r.tapAnchor("quick_queue_tab_city_inactive", { quiet = true, afterMs = afterMs }) then
        r.resetStagnation()
        return true, "city_inactive_anchor"
    end
    if anchors and anchors.quick_queue_drawer_marker then
        local mx, my, mm = r.find("quick_queue_drawer_marker", { quiet = true })
        if mx then
            local sx, sy = r.getScale()
            if mm and mm.scaleX and mm.scaleY then
                sx, sy = mm.scaleX, mm.scaleY
            end
            r.tap(math.floor(mx - 290 * sx + 0.5), math.floor(my - 35 * sy + 0.5), {
                raw = true,
                label = "quick_queue_tab_city_from_marker",
                afterMs = afterMs,
            })
            r.resetStagnation()
            return true, "drawer_marker_relative"
        end
    end
    for _, dailySpec in ipairs({
        { key = "quick_queue_tab_daily_active_opaque", dx = -603, dy = 45 },
        { key = "quick_queue_tab_daily_active", dx = -505, dy = 0 },
        { key = "quick_queue_tab_daily_active_16x9", dx = -505, dy = 0 },
    }) do
        local dailyKey = dailySpec.key
        if anchors and anchors[dailyKey] then
            local dx, dy, dm = r.find(dailyKey, { quiet = true })
            if dx then
                local sx, sy = r.getScale()
                if dm and dm.scaleX and dm.scaleY then
                    sx, sy = dm.scaleX, dm.scaleY
                end
                r.tap(math.floor(dx + dailySpec.dx * sx + 0.5), math.floor(dy + dailySpec.dy * sy + 0.5), {
                    raw = true,
                    label = "quick_queue_tab_city_from_daily",
                    afterMs = afterMs,
                })
                r.resetStagnation()
                return true, "daily_tab_relative"
            end
        end
    end
    if anchors and anchors.quick_queue_tab_daily_red then
        local dx, dy, dm = r.find("quick_queue_tab_daily_red", { quiet = true })
        if dx then
            local sx, sy = r.getScale()
            if dm and dm.scaleX and dm.scaleY then
                sx, sy = dm.scaleX, dm.scaleY
            end
            r.tap(math.floor(dx - 710 * sx + 0.5), math.floor(dy + 25 * sy + 0.5), {
                raw = true,
                label = "quick_queue_tab_city_from_daily_red",
                afterMs = afterMs,
            })
            r.resetStagnation()
            return true, "daily_red_relative"
        end
    end
    local isTall = M.isTall20x9Screen()
    local tapOpts = { attach = "left", label = "quick_queue_tab_city", afterMs = afterMs }
    if not isTall then
        tapOpts.capture = { 1440, 2560 }
    end
    r.tap(157, isTall and 910 or 520, tapOpts)
    r.resetStagnation()
    return true, "fixed_left_fallback"
end

-- 100% background-immune Left Quick-Queue Drawer detection (checks opaque tab headers + arrow),
-- memoized per (round, hits) so sibling subscreen predicates NEVER repeat 41-47x/round find_hits!
function M.isQuickQueueOpen(r, anchors)
    if not anchors then return false end
    local cache = getRoundProbeCache(r)
    if cache and cache.isQuickQueueOpen ~= nil then
        return cache.isQuickQueueOpen
    end
    local function finishQq(val)
        if cache then cache.isQuickQueueOpen = val end
        return val
    end
    -- ISS-3071348f guard: City Quick-Queue Drawer NEVER coexists with a full-screen subscreen `<` back arrow (Bag/Mail/Hero/VIP/etc.)!
    if cachedAnchorExists(r, anchors, "btn_top_left_back_arrow") then
        return finishQq(false)
    end
    -- Wave 56.123 (Ops Wave 88) + Wave 56.130 (Ops Wave 95 / mumu3:ISS-51b59cbf): Pre-Quick-Queue Lv.1-6 accounts
    -- (bottom nav Explore or Alliance padlocked) have no Quick-Queue; reject modal-transition `quick_queue_close_arrow` FPs!
    if M.isPreQuickQueuePadlocked(r, anchors) then
        return finishQq(false)
    end
    -- Wave 39 guard (ISS-d7824a3c) + Wave 49.1 P0 fix: check `vip_screen_header` directly (leaf predicate)
    -- instead of calling M.isVipScreen -> M.isOnCityOrWorldHud -> M.isInCity -> M.isQuickQueueOpen,
    -- which caused an infinite tail-call spin when Blizzard frost occluded `hud_world_btn` while `hud_btn_explore` stayed visible!
    if cachedAnchorExists(r, anchors, "vip_screen_header") then
        return finishQq(false)
    end
    -- Wave 56.37 (ISS-cae72b3d) + Wave 56.58 (mumu2 ISS-233d8285): City Quick-Queue Drawer NEVER coexists with
    -- World Map HUD, World Search/Gather drawers, or Intel Mission Preview modal (`btn_intel_goto_view_blue`).
    if cachedAnchorExists(r, anchors, "hud_city_btn")
        or cachedAnchorExists(r, anchors, "btn_world_search_blue")
        or cachedAnchorExists(r, anchors, "world_search_drawer_search")
        or cachedAnchorExists(r, anchors, "btn_world_gather_blue")
        or cachedAnchorExists(r, anchors, "btn_intel_goto_view_blue") then
        return finishQq(false)
    end
    -- Wave 56.58 (mumu2 ISS-233d8285): Real Left Quick-Queue Drawer leaves bottom City HUD visible (or shows drawer marker/close arrow);
    -- never let a tab-header color hit over a dimmed modal (without City HUD or drawer chrome) spoof Quick-Queue!
    local hasDrawerOrCityCue = cachedAnchorExists(r, anchors, "quick_queue_drawer_marker")
        or cachedAnchorExists(r, anchors, "quick_queue_close_arrow_20x9")
        or cachedAnchorExists(r, anchors, "quick_queue_close_arrow")
        or cachedAnchorExists(r, anchors, "quick_queue_close_arrow_16x9")
        or cachedAnchorExists(r, anchors, "hud_world_btn")
        or cachedAnchorExists(r, anchors, "hud_btn_explore")
        or cachedAnchorExists(r, anchors, "hud_temp_badge")
    if not hasDrawerOrCityCue then
        return finishQq(false)
    end
    local strongQqOpen = M.isQuickQueueCityTabActive(r, anchors)
        or M.isQuickQueueDailyTabActive(r, anchors)
        or cachedAnchorExists(r, anchors, "quick_queue_tab_city_inactive")
        or cachedAnchorExists(r, anchors, "quick_queue_tab_daily_red")
        or cachedAnchorExists(r, anchors, "quick_queue_arena_go_red")
        or cachedAnchorExists(r, anchors, "btn_qq_daily_todo_claim_green")
        or cachedAnchorExists(r, anchors, "quick_queue_daily_row_go_red")
        or cachedAnchorExists(r, anchors, "quick_queue_drawer_marker")
    -- Wave 56.130 (Ops Wave 95 / mumu3_20261214_144207_dc91 R32): ONLY persist `qq_unlocked=1` when an actual
    -- Quick-Queue drawer tab/header/row (`strongQqOpen`) is observed — NEVER from a lone `quick_queue_close_arrow*`
    -- match which can false-hit modal transitions on Pre-QQ Lv.4-6 accounts!
    if strongQqOpen then
        M.markQuickQueueUnlocked(r, nil, anchors)
        return finishQq(true)
    end
    local closeArrowOnly = cachedAnchorExists(r, anchors, "quick_queue_close_arrow_20x9")
        or cachedAnchorExists(r, anchors, "quick_queue_close_arrow")
        or cachedAnchorExists(r, anchors, "quick_queue_close_arrow_16x9")
    if closeArrowOnly then
        return finishQq(true)
    end
    return finishQq(false)
end

-- Wave 56.82 (Ops Wave 47 / ISS-9c1243ea + ISS-eb0f7db6): Cross-resolution Left Quick-Queue Drawer close helper
-- with empirically verified anchor-relative `<` handle derivation off ALL opaque QQ tab headers across 20:9 (`1440x3200`),
-- 16:9 (`1440x2560`) & 0.5x (`720x1280`), plus escalating retry strategies (`attempt=1` center -> `2` inner-upper 90ms ->
-- `3` inner-lower 100ms -> `4+` left-swipe across handle/drawer). Eliminates 16:9/720p 70px Y drift and single-point dead taps!
local QQ_CLOSE_RELATIVE_SPECS = {
    { key = "quick_queue_drawer_marker", dx = 479, dy = 536 },
    { key = "quick_queue_tab_city_active_frost", dx = 660, dy = 573 },
    { key = "quick_queue_tab_city_active", dx = 772, dy = 608 },
    { key = "quick_queue_tab_daily_active_opaque", dx = 166, dy = 606 },
    { key = "quick_queue_tab_daily_active", dx = 265, dy = 574 },
    { key = "quick_queue_tab_daily_active_16x9", dx = 273, dy = 576 },
    { key = "quick_queue_tab_city_inactive", dx = 796, dy = 604 },
    { key = "quick_queue_tab_daily_red", dx = 65, dy = 608 },
}

local function resolveQuickQueueHandlePoint(r, anchors)
    if anchors then
        for i = 1, #QQ_CLOSE_RELATIVE_SPECS do
            local sp = QQ_CLOSE_RELATIVE_SPECS[i]
            if anchors[sp.key] then
                local ax, ay, am = r.find(sp.key, { quiet = true })
                if ax then
                    local sx, sy = r.getScale()
                    if am and am.scaleX and am.scaleY then
                        sx, sy = am.scaleX, am.scaleY
                    end
                    sx = (sx and sx > 0) and sx or 1.0
                    sy = (sy and sy > 0) and sy or 1.0
                    return math.floor(ax + sp.dx * sx + 0.5), math.floor(ay + sp.dy * sy + 0.5), sx, sy, sp.key
                end
            end
        end
    end
    local sx, sy = r.getScale()
    sx = (sx and sx > 0) and sx or 1.0
    sy = (sy and sy > 0) and sy or 1.0
    local isTall = M.isTall20x9Screen()
    local fx, fy
    if isTall then
        fx, fy = r.mapPoint(926, 1489, "left")
    else
        fx, fy = r.mapPoint(926, 1100, "left", { 1440, 2560 })
    end
    return fx, fy, sx, sy, "fixed"
end

function M.closeQuickQueue(r, anchors, delay, opts)
    opts = opts or {}
    local attempt = tonumber(opts.attempt) or 1
    local afterMs = delay or 450
    if attempt <= 1 then
        if anchors and anchors.quick_queue_close_arrow_20x9
            and r.tapAnchor("quick_queue_close_arrow_20x9", { quiet = true, afterMs = afterMs }) then
            return true, "quick_queue_close_arrow_20x9"
        end
        if anchors and anchors.quick_queue_close_arrow
            and r.tapAnchor("quick_queue_close_arrow", { quiet = true, afterMs = afterMs }) then
            return true, "quick_queue_close_arrow"
        end
        if anchors and anchors.quick_queue_close_arrow_16x9
            and r.tapAnchor("quick_queue_close_arrow_16x9", { quiet = true, afterMs = afterMs }) then
            return true, "quick_queue_close_arrow_16x9"
        end
        if anchors and anchors.quick_queue_drawer_marker
            and r.tapAnchor("quick_queue_drawer_marker", { quiet = true, afterMs = afterMs }) then
            return true, "quick_queue_drawer_marker"
        end
    end
    local hx, hy, sx, sy, via = resolveQuickQueueHandlePoint(r, anchors)
    if attempt == 4 then
        local targetX = math.max(math.floor(120 * sx + 0.5), math.floor(hx - 760 * sx + 0.5))
        r.swipe(hx, hy, targetX, hy, 300, { raw = true, afterMs = afterMs + 350 })
        return true, "quick_queue_close_swipe"
    end
    local tx = hx
    local ty = hy
    local dur = 50
    local label = (via == "fixed") and "quick_queue_close_fixed" or "quick_queue_close_from_tab"
    local waitMs = afterMs
    if attempt == 2 then
        tx = math.floor(hx - 12 * sx + 0.5)
        ty = math.floor(hy - 36 * sy + 0.5)
        dur = 90
        label = "quick_queue_close_retry_upper"
        waitMs = afterMs + 250
    elseif attempt == 3 then
        tx = math.floor(hx - 10 * sx + 0.5)
        ty = math.floor(hy + 42 * sy + 0.5)
        dur = 100
        label = "quick_queue_close_retry_lower"
        waitMs = afterMs + 300
    elseif attempt >= 5 then
        -- Wave 56.93 (Ops Wave 58 / ISS-34623135): Longer 140ms solid press centered on protruding `<` handle.
        tx = math.floor(hx + 6 * sx + 0.5)
        ty = hy
        dur = 140
        label = "quick_queue_close_long_press"
        waitMs = afterMs + 350
    end
    r.tap(tx, ty, {
        raw = true,
        jitter = 2,
        durationMs = dur,
        label = label,
        afterMs = waitMs,
    })
    return true, label
end

-- Returns true when the clean City HUD is visible (not covered by World Map, a building drawer, or modal).
function M.isInCity(r, anchors)
    local cache = getRoundProbeCache(r)
    if cache and cache.isInCity ~= nil then
        return cache.isInCity
    end
    local function finishCity(val)
        if cache then cache.isInCity = val end
        return val
    end
    -- On World Map (Lv.5+), Exploration/Hero bottom buttons remain visible while bottom-right shows `城镇` (hud_city_btn).
    if cachedAnchorExists(r, anchors, "hud_city_btn") then
        return finishCity(false)
    end
    local hasWorldBtn = cachedAnchorExists(r, anchors, "hud_world_btn")
    local hasExplorePadlock = cachedAnchorExists(r, anchors, "hud_bottom_nav_explore_padlock")
    local bottomHud = hasWorldBtn
        or hasExplorePadlock
        or cachedAnchorExists(r, anchors, "hud_btn_explore")
        or cachedAnchorExists(r, anchors, "hud_btn_hero")
    if not bottomHud then
        return finishCity(false)
    end
    -- ISS-MUMU2-05 + Wave 56.123 (mumu3:ISS-f7cd632c) guard: a real building drawer (`家具`/`Furniture` bottom bar)
    -- ALWAYS occludes both `hud_world_btn` and `hud_bottom_nav_explore_padlock`; never let a 0.5x false positive on
    -- `building_tab_furniture_*` override clean City HUD, and keep pre-Explore padlocked City HUD recognized during
    -- transient blizzard-frost occlusion of bottom-right `hud_world_btn`!
    local hasFurnDrawerTab = cachedAnchorExists(r, anchors, "building_tab_furniture_inactive")
        or cachedAnchorExists(r, anchors, "building_tab_furniture_active")
        or cachedAnchorExists(r, anchors, "building_tab_furniture_active_border")
    if (not hasWorldBtn and not hasExplorePadlock and hasFurnDrawerTab)
        or cachedAnchorExists(r, anchors, "btn_panel_back")
        or cachedAnchorExists(r, anchors, "btn_panel_back_short")
        or M.isQuickQueueOpen(r, anchors)
        or cachedAnchorExists(r, anchors, "btn_furnace_sheet_back")
        or (not hasFurnDrawerTab and cachedAnchorExists(r, anchors, "btn_furnace_sheet_back_720p")) then
        return finishCity(false)
    end
    return finishCity(true)
end

-- Wave 48 + Wave 56.82 guard helper: returns true when clean City HUD, open Quick-Queue drawer on City HUD,
-- or World Map HUD is visible (`hud_world_btn` / `hud_city_btn` / `isInCity` / `isQuickQueueOpen`).
function M.isOnCityOrWorldHud(r, anchors)
    if not anchors then return false end
    local cache = getRoundProbeCache(r)
    if cache and cache.isOnCityOrWorldHud ~= nil then
        return cache.isOnCityOrWorldHud
    end
    local res = cachedAnchorExists(r, anchors, "hud_world_btn")
        or cachedAnchorExists(r, anchors, "hud_city_btn")
        or M.isQuickQueueOpen(r, anchors)
        or M.isInCity(r, anchors)
    if cache then
        cache.isOnCityOrWorldHud = res
    end
    return res
end

-- Wave 48.1 / 56.33 (ISS-3071348f / ISS-1a88b346): Cross-resolution (20:9 + 16:9 + 720p) Bag screen detection.
-- Explicitly exclude Mail (`mail_screen_header` / `btn_mail_claim_all` / `mail_empty_text`) because Mail shares the
-- identical dark-blue + white active tab chrome that `bag_screen_marker` matched 680x on `mumu1` `1440x2560`!
function M.isBagScreen(r, anchors)
    if not anchors then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    if (anchors.mail_screen_header and r.exists("mail_screen_header", { quiet = true }))
        or (anchors.mail_screen_header_16x9 and r.exists("mail_screen_header_16x9", { quiet = true }))
        or (anchors.btn_mail_claim_all and r.exists("btn_mail_claim_all", { quiet = true }))
        or (anchors.mail_empty_text and r.exists("mail_empty_text", { quiet = true })) then
        return false
    end
    return (anchors.bag_screen_marker and r.exists("bag_screen_marker", { quiet = true }))
        or (anchors.bag_screen_stats_icon and r.exists("bag_screen_stats_icon", { quiet = true }))
end

-- Wave 48.2 / 56.33 (ISS-1a88b346) + Wave 56.92 (16:9/720p): True ONLY on real Mail screen (excludes unique
-- `bag_screen_stats_icon`, VIP, City/World HUD; requires `<` back arrow; NEVER blinded by `bag_screen_marker`!).
function M.isMailScreen(r, anchors)
    if not anchors then return false end
    if M.isOnCityOrWorldHud(r, anchors) or M.isVipScreen(r, anchors) then
        return false
    end
    if (anchors.bag_screen_stats_icon and r.exists("bag_screen_stats_icon", { quiet = true }))
        or (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
        or (anchors.hero_list_sort_dropdown and r.exists("hero_list_sort_dropdown", { quiet = true }))
        or (anchors.hero_recruit_preview_icon and r.exists("hero_recruit_preview_icon", { quiet = true })) then
        return false
    end
    if not cachedAnchorExists(r, anchors, "btn_top_left_back_arrow") then
        return false
    end
    return (anchors.mail_screen_header and r.exists("mail_screen_header", { quiet = true }))
        or (anchors.mail_screen_header_16x9 and r.exists("mail_screen_header_16x9", { quiet = true }))
        or (anchors.btn_mail_claim_all and r.exists("btn_mail_claim_all", { quiet = true }))
        or (anchors.mail_empty_text and r.exists("mail_empty_text", { quiet = true }))
        or false
end

-- Wave 56.5 (ISS-2ffe93b8): True ONLY on Lighthouse Intel map (`情报`), strictly excluding City/World HUD,
-- March/Gather Deploy (`出征`), and Exploration Team Setup (`小队设置`).
function M.isIntelScreen(r, anchors)
    if not anchors or not anchors.intel_screen_marker then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    if not cachedAnchorExists(r, anchors, "btn_top_left_back_arrow") then
        return false
    end
    if (anchors.btn_world_march_deploy_blue and r.exists("btn_world_march_deploy_blue", { quiet = true }))
        or (anchors.btn_world_gather_deploy_blue and r.exists("btn_world_gather_deploy_blue", { quiet = true }))
        or (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
        or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true })) then
        return false
    end
    return r.exists("intel_screen_marker", { quiet = true })
end

-- Wave 48.3 / Wave 55 guard helper: true when an under-construction building bottom sheet is open
-- (`btn_furnace_speedup_left_half`, `icon_upgrade_cancel_red`, or `btn_furnace_speedup_bottom_right` strictly off Hero List/Detail).
function M.isConstructionSheet(r, anchors)
    if not anchors then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    if M.isArenaScreen(r, anchors)
        or M.isArenaChallengeList(r, anchors)
        or (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
        or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true })) then
        return false
    end
    local hasTopBackArrow = anchors.btn_top_left_back_arrow
        and r.exists("btn_top_left_back_arrow", { quiet = true })
    if (hasTopBackArrow and anchors.btn_hero_recruit_entry and r.exists("btn_hero_recruit_entry", { quiet = true }))
        or (anchors.btn_hero_recruit_entry_right and r.exists("btn_hero_recruit_entry_right", { quiet = true }))
        or (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
        or (anchors.hero_list_sort_dropdown and r.exists("hero_list_sort_dropdown", { quiet = true }))
        or (anchors.hero_recruit_preview_icon and r.exists("hero_recruit_preview_icon", { quiet = true }))
        or (anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
        or (anchors.hero_card_recruitable_green and r.exists("hero_card_recruitable_green", { quiet = true })) then
        return false
    end
    return (anchors.btn_furnace_speedup_left_half and r.exists("btn_furnace_speedup_left_half", { quiet = true }))
        or (anchors.icon_upgrade_cancel_red and r.exists("icon_upgrade_cancel_red", { quiet = true }))
        or (anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }))
end

-- Wave 56.137 (Ops Wave 102 / mumu3:ISS-c2dd3917): Pure-visual Tier-0 universal detector for the forced
-- Day-0 Construction Speedup tutorial (`guide_slg_talk_12`, e.g. Furnace Lv.4->Lv.5 `ConstructionUpgradePanel`)
-- where `tutorial_hand_*` + glowing ring locks onto the bottom-right `Construction Speedup` CTA (`OperationAccelerateBtn`:
-- `bx in [720..1420]`, `byBottom <= 360` across 720x1280 / 1440x2560 / 1440x3200, strictly right of left yellow `Finish`
-- diamond button `bx <= 700`). Zero text, zero locale branches!
function M.hasConstructionSpeedupTutorialHand(r, anchors)
    if not anchors then return false end
    if not M.isConstructionSheet(r, anchors) then return false end
    local devH = 0
    if type(getScreenSize) == "function" then
        local _, sh = getScreenSize()
        devH = tonumber(sh) or 0
    end
    local handList = {
        "tutorial_hand_dl",
        "tutorial_hand_dr",
        "tutorial_hand_down",
        "tutorial_hand_ul",
        "tutorial_hand_up",
        "tutorial_hand_ur",
    }
    for i = 1, #handList do
        local handName = handList[i]
        local spec = anchors[handName]
        if spec then
            local px, py, m = r.find(handName, { quiet = true })
            if px then
                local sx, sy = r.getScale()
                if m and m.scaleX and m.scaleY then
                    sx, sy = m.scaleX, m.scaleY
                end
                local safeSx = (sx and sx > 0) and sx or 1
                local safeSy = (sy and sy > 0) and sy or 1
                local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                local tx = px + ox * safeSx
                local ty = py + oy * safeSy
                local bx = tx / safeSx
                local byBottom = (devH > 0) and ((devH - ty) / safeSy) or (3200 - (ty / safeSy))
                if bx >= 720 and bx <= 1420 and byBottom <= 360 then
                    return true, handName, math.floor(bx + 0.5), math.floor(byBottom + 0.5)
                end
            end
        end
    end
    return false
end

-- Wave 48 guard helper: true ONLY on real VIP screen (excludes Bag / Hero / Explore / Events / City / World HUD).
function M.isVipScreen(r, anchors)
    if not anchors or not anchors.vip_screen_header then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    if M.isBagScreen(r, anchors)
        or (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
        or (anchors.hero_list_sort_dropdown and r.exists("hero_list_sort_dropdown", { quiet = true }))
        or (anchors.hero_recruit_preview_icon and r.exists("hero_recruit_preview_icon", { quiet = true }))
        or (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
        or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
        or (anchors.events_regular_screen_header and r.exists("events_regular_screen_header", { quiet = true }))
        or (anchors.events_regular_screen_header_16x9 and r.exists("events_regular_screen_header_16x9", { quiet = true })) then
        return false
    end
    return r.exists("vip_screen_header", { quiet = true })
end

-- Wave 48 / Wave 56.38 Iter 2 guard helpers: Cross-resolution (20:9 + 16:9 + 720p) Alliance subscreen detectors.
function M.isAllianceTechScreen(r, anchors)
    if not anchors then return false end
    if not anchors.alliance_tech_screen_header and not anchors.alliance_tech_screen_header_16x9 then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    if (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
        or (anchors.building_tab_furniture_active_border and r.exists("building_tab_furniture_active_border", { quiet = true }))
        or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
        or (anchors.furnace_drawer_energy_gauge and r.exists("furnace_drawer_energy_gauge", { quiet = true }))
        or (anchors.btn_furnace_drawer_upgrade and r.exists("btn_furnace_drawer_upgrade", { quiet = true })) then
        return false
    end
    return (anchors.alliance_tech_screen_header and r.exists("alliance_tech_screen_header", { quiet = true }))
        or (anchors.alliance_tech_screen_header_16x9 and r.exists("alliance_tech_screen_header_16x9", { quiet = true }))
        or false
end

function M.isAllianceChestScreen(r, anchors)
    if not anchors then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    if (anchors.alliance_chest_screen_header and r.exists("alliance_chest_screen_header", { quiet = true }))
        or (anchors.alliance_chest_screen_header_16x9 and r.exists("alliance_chest_screen_header_16x9", { quiet = true })) then
        return true
    end
    -- Wave 56.38 Iter 3 (ISS-e11cbf93): Static `战利品宝箱` / `盟友赠礼` inactive tab anchors (gated on `<` back arrow)
    -- provide 100% animation-proof secondary recognition of the Alliance Chests screen across all resolutions.
    if anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }) then
        return (anchors.alliance_chest_tab_loot_inactive and r.exists("alliance_chest_tab_loot_inactive", { quiet = true }))
            or (anchors.alliance_chest_tab_gifts_inactive and r.exists("alliance_chest_tab_gifts_inactive", { quiet = true }))
            or false
    end
    return false
end

function M.isAllianceHelpScreen(r, anchors)
    if not anchors then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    return (anchors.alliance_help_screen_header and r.exists("alliance_help_screen_header", { quiet = true }))
        or (anchors.alliance_help_screen_header_16x9 and r.exists("alliance_help_screen_header_16x9", { quiet = true }))
        or false
end

function M.isAllianceShopScreen(r, anchors)
    if not anchors then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    return (anchors.alliance_shop_screen_header and r.exists("alliance_shop_screen_header", { quiet = true }))
        or (anchors.alliance_shop_screen_header_16x9 and r.exists("alliance_shop_screen_header_16x9", { quiet = true }))
        or false
end

-- Wave 56.40 (ISS-c46e8c68): Infirmary / Hospital main screen detector (`main_icon_014` unique top banner marker).
function M.isHospitalScreen(r, anchors)
    if not anchors or not anchors.hospital_screen_marker then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    return r.exists("hospital_screen_marker", { quiet = true })
end

-- Wave 56.49 (Ops Wave 14 / N_store / ISS-6ab1341b): Nomadic Merchant (`游荡商人` / `storevendorpanel`) screen detector.
function M.isStoreScreen(r, anchors)
    if not anchors or not anchors.store_vendor_screen_marker then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    return r.exists("store_vendor_screen_marker", { quiet = true })
end

-- Wave 56.69 (Ops Wave 34): Blizzard-immune Academy / Research Tree (`科技研究`) detector.
-- Excludes City/World HUD AND requires top-left `<` back arrow so a 720p City Blizzard banner
-- (`暴风雪持续中`) can NEVER spoof `research_screen_marker` and swipe the City map!
function M.isResearchScreen(r, anchors)
    if not anchors or not anchors.research_screen_marker then return false end
    if M.isOnCityOrWorldHud(r, anchors) then return false end
    if anchors.btn_top_left_back_arrow
        and not r.exists("btn_top_left_back_arrow", { quiet = true }) then
        return false
    end
    return r.exists("research_screen_marker", { quiet = true })
end

-- Wave 48 (ISS-8e5eccc5): Universal forced-tutorial-hand unblock on subscreens (`not cityHudVisible`).
-- When a subscreen (e.g. `民意信箱` Suggestion Box) opens a spotlight-masked forced tutorial,
-- `btn_top_left_back_arrow` is visible but inert; tapping the active tutorial hand advances/unblocks it!
-- Strictly zero-spend guarded against City/World HUD, Cash Shop, First Top-Up, Defeat Natalia hand,
-- bottom-right paid shop rail, and top-right cash promo rail.
function M.tryTapSubscreenTutorialHand(r, tracker, anchors, opts)
    if not anchors then return false end
    local allowWorldMap = opts and opts.allowWorldMap == true
    local allowCityHud = opts and opts.allowCityHud == true
    local onWorldMapNow = allowWorldMap
        and not M.isInCity(r, anchors)
        and anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true })
    local onCityHudNow = allowCityHud
        and not onWorldMapNow
        and not M.isQuickQueueOpen(r, anchors)
        and (M.isInCity(r, anchors) or (anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true })))
    if M.isOnCityOrWorldHud(r, anchors) and not onWorldMapNow and not onCityHudNow then return false end
    if (anchors.modal_cash_shop_header and r.exists("modal_cash_shop_header", { quiet = true }))
        or (anchors.modal_first_topup_close_x and r.exists("modal_first_topup_close_x", { quiet = true }))
        or (anchors.modal_first_topup_banner and r.exists("modal_first_topup_banner", { quiet = true }))
        or (anchors.modal_milestone_pack_close_x and r.exists("modal_milestone_pack_close_x", { quiet = true }))
        or (anchors.explore_battle_defeat_banner and r.exists("explore_battle_defeat_banner", { quiet = true }))
        or (anchors.explore_battle_defeat_return_city and r.exists("explore_battle_defeat_return_city", { quiet = true }))
        or (not (anchors.furnace_drawer_energy_gauge and r.exists("furnace_drawer_energy_gauge", { quiet = true }))
            and ((anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
                or (anchors.building_tab_furniture_active_border and r.exists("building_tab_furniture_active_border", { quiet = true })))) then
        return false
    end
    -- Wave 56.90 (Ops Wave 55 P0 Zero-Speedup & Zero-Diamond Radial Guard): NEVER tap a City-HUD tutorial hand
    -- when ANY speedup/instant-finish radial, speedup modal, `获取更多` modal, or diamond confirm modal is visible!
    if onCityHudNow and (
        (anchors.btn_building_radial_instant_diamond and r.exists("btn_building_radial_instant_diamond", { quiet = true }))
        or (anchors.btn_building_radial_instant_lightning and r.exists("btn_building_radial_instant_lightning", { quiet = true }))
        or (anchors.btn_building_radial_speedup and r.exists("btn_building_radial_speedup", { quiet = true }))
        or (anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }))
        or (anchors.modal_speedup_empty_prompt and r.exists("modal_speedup_empty_prompt", { quiet = true }))
        or (anchors.btn_speedup_use_blue and r.exists("btn_speedup_use_blue", { quiet = true }))
        or (anchors.btn_speedup_oneclick_blue and r.exists("btn_speedup_oneclick_blue", { quiet = true }))
        or (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
        or (anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
        or (anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }))
        or (anchors.mobilization_buy_confirm_guard and r.exists("mobilization_buy_confirm_guard", { quiet = true }))
    ) then
        return false
    end
    -- Wave 56.137 (Ops Wave 102 / mumu3:ISS-c2dd3917 P0 Zero-Speedup Subscreen Shield):
    -- Even off City HUD, NEVER let generic tutorial-hand unblocking tap ANY hand over an active construction sheet
    -- (`icon_upgrade_cancel_red` / `btn_furnace_speedup_bottom_right`) or Speedup / `获取更多` / diamond confirm modal!
    -- Closes the 2px bounce edge where `tutorial_hand_dl` at `bx = 1052` almost slipped under `inBottomRightPaidZone = 1050`!
    if not onCityHudNow and (
        (anchors.icon_upgrade_cancel_red and r.exists("icon_upgrade_cancel_red", { quiet = true }))
        or (anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }))
        or (anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }))
        or (anchors.modal_speedup_empty_prompt and r.exists("modal_speedup_empty_prompt", { quiet = true }))
        or (anchors.btn_speedup_use_blue and r.exists("btn_speedup_use_blue", { quiet = true }))
        or (anchors.btn_speedup_oneclick_blue and r.exists("btn_speedup_oneclick_blue", { quiet = true }))
        or (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
        or (anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
        or (anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }))
        or (anchors.mobilization_buy_confirm_guard and r.exists("mobilization_buy_confirm_guard", { quiet = true }))
    ) then
        return false
    end
    local onArenaScreen = (not onWorldMapNow) and (not onCityHudNow) and M.isArenaScreen(r, anchors)
    if onArenaScreen and tracker then
        tracker.inArenaFlow = true
    end
    local inArena = (not onCityHudNow) and (onArenaScreen or (tracker and tracker.inArenaFlow == true))
    local defeatUntil = tonumber(M.persistGet(r, "explore_defeat_until_ts"))
    local exploreDefeatLocked = type(defeatUntil) == "number" and os.time() < defeatUntil
    if exploreDefeatLocked and not inArena and not onWorldMapNow and not onCityHudNow and (
        (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
        or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
        or (anchors.btn_explore_battle and r.exists("btn_explore_battle", { quiet = true }))
        or (anchors.btn_explore_battle_universal and r.exists("btn_explore_battle_universal", { quiet = true }))
        or (anchors.btn_explore_battle_boss_universal and r.exists("btn_explore_battle_boss_universal", { quiet = true }))
        or (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
        or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))) then
        return false
    end
    local delay = (opts and opts.afterMs) or ((tracker and tracker.actionDelayMs or 650) + 450)
    local blockExploreBtn = (opts and opts.blockExploreBtn == true) or exploreDefeatLocked
    local handList = { "tutorial_hand_up", "tutorial_hand_ur", "tutorial_hand_dl", "tutorial_hand_dr", "tutorial_hand_down", "tutorial_hand_ul", "tutorial_hand_ur_emblem_info" }
    for _, handName in ipairs(handList) do
        if anchors[handName] and not ((onWorldMapNow or onCityHudNow) and handName == "tutorial_hand_ur_emblem_info") then
            local px, py, m = r.find(handName, { quiet = true })
            if px then
                local spec = anchors[handName]
                local sx, sy = r.getScale()
                if m and m.scaleX and m.scaleY then
                    sx, sy = m.scaleX, m.scaleY
                end
                local safeSx = (sx and sx > 0) and sx or 1
                local safeSy = (sy and sy > 0) and sy or 1
                local ox = (spec and spec.tapOffset and spec.tapOffset[1]) or 0
                local oy = (spec and spec.tapOffset and spec.tapOffset[2]) or 0
                local tx = px + ox * safeSx
                local ty = py + oy * safeSy
                local bx = tx / safeSx
                local byTop = ty / safeSy
                local devW, devH = 0, 0
                if type(getScreenSize) == "function" then
                    devW, devH = getScreenSize()
                end
                local byBottom = (devH and devH > 0) and ((devH - ty) / safeSy) or (3200 - byTop)
                local onCenteredModal = (not onWorldMapNow) and (not onCityHudNow) and anchors.modal_upgrade_close_x
                    and r.exists("modal_upgrade_close_x", { quiet = true })
                local onSurvivorsPanel = (not onWorldMapNow) and (not onCityHudNow) and (
                    (anchors.survivors_panel_overview_marker and r.exists("survivors_panel_overview_marker", { quiet = true }))
                    or (anchors.survivors_panel_details_marker and r.exists("survivors_panel_details_marker", { quiet = true }))
                )
                -- Wave 55.3 + Wave 56.24 + Wave 56.71 + Wave 56.90 + Wave 56.122 (Ops Wave 87 / mumu3:ISS-0e63f5c6):
                -- Strictly block bottom-right paid/world edge (`bx > 1050, byBottom < 520`), top-right cash/event rail
                -- (`bx > 1140, byTop < 1050` on City HUD covering Cash Cart/`+`/`常规活动`/`超值活动`/`首充`/`除雪小分队`;
                -- `< 850` on World Map; `< 220` on subscreens), top bar (`byTop < 220` on City HUD), and bottom-left Explore
                -- (`bx < 260, byBottom < 260` on City HUD when `exploreDefeatLocked`). Exempt verified zero-spend
                -- `Survivor Status` panel (`onSurvivorsPanel`) so forced `tutorial_hand_dl` pointing at the bottom-right
                -- `Details` / `属性详情` tab (`bx ≈ 1048..1120, byBottom ≈ 118`) unblocks on tick 1 instead of stalling!
                local allowBottomRight = (not onWorldMapNow) and (not onCityHudNow) and ((opts and opts.allowBottomRight == true) or onCenteredModal or inArena or onSurvivorsPanel)
                local inBottomRightPaidZone = (bx > 1050 and byBottom < 520 and not allowBottomRight)
                local topRightMaxY = onCityHudNow and 1050 or (onWorldMapNow and 850 or 220)
                local inTopRightCashZone = (bx > 1140 and byTop < topRightMaxY and handName ~= "tutorial_hand_ur_emblem_info")
                local inTopBarZone = onCityHudNow and (byTop < 220)
                local inExploreBtnZone = onCityHudNow and blockExploreBtn and (bx < 260 and byBottom < 260)
                if not inBottomRightPaidZone and not inTopRightCashZone and not inTopBarZone and not inExploreBtnZone
                    and not (tracker and tracker.isSameSpot(handName, px, py) and tracker.streak >= 4) then
                    if tracker then
                        tracker.tapMatch(r, anchors, handName, px, py, m, delay)
                    else
                        r.tap(tx, ty, { raw = true, label = handName, afterMs = delay })
                    end
                    local traceReason = onCityHudNow and "unblock_city_tutorial_hand"
                        or (onWorldMapNow and "unblock_world_tutorial_hand" or "unblock_subscreen_tutorial_hand")
                    r.trace("recovery", {
                        reason = traceReason,
                        anchor = handName,
                        inArena = inArena,
                        onWorldMap = onWorldMapNow,
                        onCityHud = onCityHudNow,
                        bx = math.floor(bx + 0.5),
                        by = math.floor(byTop + 0.5),
                        byBottom = math.floor(byBottom + 0.5),
                    })
                    return true
                end
            end
        end
    end
    return false
end

-- Wave 56.15/56.16 (ISS-4fab3401): Paced top-left back-arrow exit with 1-round `dismiss_settle` guard
-- and deterministic Android hardware `r.key("back")` escalation.
-- On slow 720p transitions (`mumu2`), `btn_top_left_back_arrow` overlaps City HUD Chief Avatar (`领主档案`).
-- Try 1 taps once (`afterMs = delay + 750`); immediate next round yields `dismiss_settle` (`sleep(850)`, 0 taps);
-- if STILL on subscreen afterwards (`tries >= 1`), escalates directly to `r.key("back", { afterMs = delay + 800 })`
-- so we NEVER double-tap Chief Avatar coordinates!
function M.tapBackArrowOrKey(r, tracker, anchors, opts)
    opts = opts or {}
    if anchors and M.isOnCityOrWorldHud(r, anchors) then
        if M.isInCity(r, anchors) then
            clearDismissGuards(tracker)
        elseif tracker then
            tracker.subscreenBackArrowTries = 0
            tracker.subscreenHandUnblockTries = 0
        end
        return false
    end
    local backArrowOk = (opts.verifiedBackArrow == true)
        or ((not anchors or anchors.btn_top_left_back_arrow)
            and r.exists("btn_top_left_back_arrow", { quiet = true }))
    if not backArrowOk then
        return false
    end
    local delay = (tracker and tracker.actionDelayMs) or 650
    local reason = opts.reason or "exit_subscreen_back_arrow"
    local curRound = currentRound(r, tracker)
    local key = "btn_top_left_back_arrow"
    local lastMap = tracker and tracker._dismissLastRound
    if tracker and type(lastMap) ~= "table" then
        lastMap = {}
        tracker._dismissLastRound = lastMap
    end
    local lastRound = lastMap and lastMap[key] or -99
    if curRound - lastRound > 2 then
        if tracker then
            tracker.subscreenBackArrowTries = 0
            if tracker._dismissSettleAnchor == key then
                tracker._dismissSettleAnchor = nil
                tracker._dismissSettleRound = -1
                tracker._dismissSettleRemaining = 0
            end
        end
    end

    if tracker and tracker._dismissSettleAnchor == key
        and curRound <= ((tracker._dismissSettleRound or -99) + 2) then
        local rem = (tracker._dismissSettleRemaining or 1) - 1
        if rem > 0 then
            tracker._dismissSettleRemaining = rem
            tracker._dismissSettleRound = curRound
        else
            tracker._dismissSettleAnchor = nil
            tracker._dismissSettleRound = -1
            tracker._dismissSettleRemaining = 0
        end
        lastMap[key] = curRound
        tracker.lastBackOrCloseReason = "dismiss_settle"
        tracker.lastBackOrCloseOutcome = "settle"
        r.heartbeat("dismiss_settle")
        -- Wave 56.132 Round 3 (Ops Wave 97 / mumu3 QA): Slow software-rendered 720p subscreens (Heroes / Exploration)
        -- need up to 2 settle ticks (`delay+1250` + `2 * 1150ms` ≈ 4.8-5.5s total) before escalating to `key:back`!
        r.sleep(opts.settleSleepMs or 1150)
        return true
    end

    local tries = (tracker and tracker.subscreenBackArrowTries) or 0
    if tries >= 1 then
        local nextTries = tries + 1
        if tracker then
            tracker.subscreenBackArrowTries = nextTries
            -- Wave 56.28 (ISS-cfa309af) + Wave 56.133 Rework (`mumu3_20261214_205453_7876` R19->R21):
            -- Arm the same 2-tick `dismiss_settle` (`opts.settleTicks or 2`) after `key("back")` as after `<` tap
            -- so slow 720p (`mumu2`/`mumu3`) transitions back to City HUD never fire a redundant 2nd `key("back")`
            -- that overshoots into `确认退出游戏`/`Exit Game?`!
            tracker._dismissSettleAnchor = key
            tracker._dismissSettleRound = curRound
            tracker._dismissSettleRemaining = opts.settleTicks or 2
            tracker.lastBackOrCloseReason = "exit_subscreen_key_back"
            tracker.lastBackOrCloseOutcome = "key_back"
        end
        if lastMap then lastMap[key] = curRound end
        r.key("back", { afterMs = opts.keyAfterMs or (delay + 1250) })
        r.trace("recovery", {
            reason = "exit_subscreen_key_back",
            source = reason,
            tries = nextTries,
            streak = tracker and tracker.streak or 0,
            noAction = tracker and tracker.noActionRounds or 0,
        })
        if tracker then
            tracker.resetStreak()
            tracker.noActionRounds = 0
        end
        return true
    end
    if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = opts.tapAfterMs or (delay + 1250) }) then
        local nextTries = tries + 1
        if tracker then
            tracker.subscreenBackArrowTries = nextTries
            tracker._dismissSettleAnchor = key
            tracker._dismissSettleRound = curRound
            tracker._dismissSettleRemaining = opts.settleTicks or 2
            tracker.lastBackOrCloseReason = reason
            tracker.lastBackOrCloseOutcome = "tap"
        end
        if lastMap then lastMap[key] = curRound end
        r.trace("recovery", {
            reason = reason,
            tries = nextTries,
            streak = tracker and tracker.streak or 0,
            noAction = tracker and tracker.noActionRounds or 0,
        })
        if tracker then
            tracker.resetStreak()
            tracker.noActionRounds = 0
        end
        return true
    end
    return false
end

-- Universal safe escape cascade from modals, building drawers, hero/exploration sub-screens, or World Map.
function M.tryBackOrClose(r, tracker, opts)
    opts = opts or {}
    local delay = tracker.actionDelayMs
    local anchors = opts.anchors
    tracker.lastBackOrCloseReason = nil
    tracker.lastBackOrCloseOutcome = nil
    -- Wave 56.69 (ISS-2dcc1bab) + Wave 56.82: Compute City/World HUD flags ONCE via per-round probe cache!
    local hasWorldBtn = cachedAnchorExists(r, anchors, "hud_world_btn")
    local hasCityBtn = (not hasWorldBtn) and cachedAnchorExists(r, anchors, "hud_city_btn")
    local qqOpenNow = (not hasCityBtn) and M.isQuickQueueOpen(r, anchors) or false
    local inCityNow = (not hasCityBtn) and (not qqOpenNow) and M.isInCity(r, anchors) or false
    local onCityOrWorldHud = hasWorldBtn or hasCityBtn or qqOpenNow or inCityNow
    local hasCityBottomHud = hasWorldBtn
        or cachedAnchorExists(r, anchors, "hud_bottom_nav_explore_padlock")
        or cachedAnchorExists(r, anchors, "hud_btn_explore")
        or cachedAnchorExists(r, anchors, "hud_btn_hero")
    -- Wave 56.37 (ISS-cae72b3d): Clear dismiss guards ONLY on clean City HUD (`inCityNow`), NEVER on World Map
    -- (`hud_city_btn`), so any World Map dismiss retries stay bounded instead of looping at tries=1 forever!
    if inCityNow then
        clearDismissGuards(tracker)
        if M.persistGet(r, "construction_sheet_tutorial_locked_until_ts") ~= nil then
            M.persistDelete(r, "construction_sheet_tutorial_locked_until_ts")
        end
    end

    if qqOpenNow then
        -- Wave 56.58 (mumu2 ISS-233d8285) + Wave 56.82 (phone ISS-9c1243ea / mumu2 ISS-eb0f7db6):
        -- When Quick-Queue drawer is confirmed open on City HUD (`hasCityBottomHud`), NEVER fall through
        -- to `key: back` (which opens `"确认退出游戏吗？"` exit modal on City HUD!). Escalate across 4
        -- distinct close strategies (center -> inner-upper 90ms -> inner-lower 100ms -> left-swipe),
        -- settle once, retry once, then return `false` with `close_quick_queue_exhausted`.
        -- Only when bottom City HUD is absent (weak modal FP guard) cap at <= 2 before modal fallback.
        tracker._qqCloseTries = (tracker._qqCloseTries or 0) + 1
        if hasCityBottomHud then
            if tracker._qqCloseTries <= 4 then
                local _, closeVia = M.closeQuickQueue(r, anchors, delay, { attempt = tracker._qqCloseTries })
                tracker.lastBackOrCloseReason = "close_quick_queue_drawer"
                r.trace("recovery", {
                    reason = "close_quick_queue_drawer",
                    via = closeVia,
                    tries = tracker._qqCloseTries,
                    streak = tracker.streak,
                    noAction = tracker.noActionRounds,
                })
                tracker.resetStreak()
                tracker.noActionRounds = 0
                return true
            elseif tracker._qqCloseTries == 5 then
                tracker.lastBackOrCloseReason = "close_quick_queue_settle"
                r.trace("recovery", {
                    reason = "close_quick_queue_settle",
                    tries = tracker._qqCloseTries,
                    streak = tracker.streak,
                    noAction = tracker.noActionRounds,
                })
                r.heartbeat("close_quick_queue_settle")
                r.sleep(1500)
                return true
            elseif tracker._qqCloseTries == 6 then
                local _, closeVia = M.closeQuickQueue(r, anchors, delay + 350, { attempt = 5 })
                tracker.lastBackOrCloseReason = "close_quick_queue_drawer"
                r.trace("recovery", {
                    reason = "close_quick_queue_drawer",
                    via = closeVia,
                    tries = tracker._qqCloseTries,
                    streak = tracker.streak,
                    noAction = tracker.noActionRounds,
                })
                tracker.resetStreak()
                tracker.noActionRounds = 0
                return true
            elseif tracker._qqCloseTries == 7 and not tracker._qqSubscreenEscapeUsed
                and anchors and anchors.hud_btn_bag and r.exists("hud_btn_bag", { quiet = true }) then
                -- Wave 56.93 (Ops Wave 58 / ISS-34623135): Bounded 1x zero-spend City subscreen toggle escape when
                -- Quick-Queue `<` handle refuses all 5 handle gestures (e.g. phone Accessibility hiccup): tapping
                -- bottom-nav `背包` (`hud_btn_bag`) collapses Quick-Queue cleanly and `<` returns to City HUD with
                -- ZERO spend and NEVER sending `key:back` on City HUD!
                tracker._qqSubscreenEscapeUsed = true
                r.tapAnchor("hud_btn_bag", { quiet = true, afterMs = delay + 950 })
                tracker.lastBackOrCloseReason = "close_quick_queue_subscreen_escape"
                r.trace("recovery", {
                    reason = "close_quick_queue_subscreen_escape",
                    via = "hud_btn_bag",
                    tries = tracker._qqCloseTries,
                    streak = tracker.streak,
                    noAction = tracker.noActionRounds,
                })
                tracker.resetStreak()
                tracker.noActionRounds = 0
                return true
            else
                tracker.lastBackOrCloseReason = "close_quick_queue_exhausted"
                r.trace("recovery", {
                    reason = "close_quick_queue_exhausted",
                    tries = tracker._qqCloseTries,
                    streak = tracker.streak,
                    noAction = tracker.noActionRounds,
                })
                return false
            end
        elseif tracker._qqCloseTries <= 2 then
            local _, closeVia = M.closeQuickQueue(r, anchors, delay, { attempt = tracker._qqCloseTries })
            tracker.lastBackOrCloseReason = "close_quick_queue_drawer"
            r.trace("recovery", {
                reason = "close_quick_queue_drawer",
                via = closeVia,
                tries = tracker._qqCloseTries,
                streak = tracker.streak,
                noAction = tracker.noActionRounds,
            })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            return true
        end
    end

    -- Wave 53 (ISS-8a8f3bb5): Close `获取更多` modal via its verified top-right X FIRST, BEFORE
    -- `btn_panel_back` / `btn_panel_back_short` can ever false-hit right-side blue `前往` buttons (e.g. `礼包购买`)!
    local hasGetMoreHeader = anchors and anchors.modal_get_more_header
        and r.exists("modal_get_more_header", { quiet = true })
    if hasGetMoreHeader and anchors and anchors.modal_get_more_close_x
        and M.dismissModalCloseX(r, tracker, anchors, "modal_get_more_close_x", {
            reason = "close_get_more_modal",
            afterMs = delay + 900,
        }) then
        return true
    end

    if not hasGetMoreHeader and r.tapAnchor("btn_panel_back", { quiet = true, afterMs = delay }) then
        tracker.lastBackOrCloseReason = "exit_building_panel"
        r.trace("recovery", { reason = "exit_building_panel", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if not hasGetMoreHeader and anchors and anchors.btn_panel_back_short
        and not (anchors.modal_get_more_close_x and r.exists("modal_get_more_close_x", { quiet = true }))
        and r.tapAnchor("btn_panel_back_short", { quiet = true, afterMs = delay }) then
        tracker.lastBackOrCloseReason = "exit_building_panel_short"
        r.trace("recovery", { reason = "exit_building_panel_short", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    -- Wave 56.19 (mumu2 QA 1ec9): Strictly gate `btn_furnace_sheet_back_720p` off building furniture drawers
    -- (`building_tab_furniture_active/inactive`) AND route through `dismissModalCloseX` (1-round settle + key_back escalation)
    -- so it NEVER loops 4x into `screen_stagnant`!
    local inFurnitureDrawer = anchors and (
        (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
        or (anchors.building_tab_furniture_active_border and r.exists("building_tab_furniture_active_border", { quiet = true }))
        or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
    )
    if not inFurnitureDrawer and anchors then
        local sheetBackAnchor = nil
        if anchors.btn_furnace_sheet_back and r.exists("btn_furnace_sheet_back", { quiet = true }) then
            sheetBackAnchor = "btn_furnace_sheet_back"
        elseif anchors.btn_furnace_sheet_back_720p and r.exists("btn_furnace_sheet_back_720p", { quiet = true }) then
            sheetBackAnchor = "btn_furnace_sheet_back_720p"
        end
        if sheetBackAnchor and M.dismissModalCloseX(r, tracker, anchors, sheetBackAnchor, {
            key = "btn_furnace_sheet_back",
            reason = "exit_furnace_sheet",
            afterMs = delay + 750,
            verified = true,
        }) then
            return true
        end
    end
    local hasTopBackArrow = cachedAnchorExists(r, anchors, "btn_top_left_back_arrow")
    -- Wave 34 / Wave 56.5 / Wave 56.71 (ISS-fa713592) guard: on Lighthouse Intel map (`isIntelScreen`), unblock any
    -- mandatory tutorial hand (e.g. Lv.6 upward-pointing hand on Hero Portrait pin where `<` & `key:back` are inert!)
    -- first (bounded < 2), then prefer `btn_top_left_back_arrow` BEFORE modal close-X fallbacks!
    local onIntelMap = (not onCityOrWorldHud) and hasTopBackArrow and M.isIntelScreen(r, anchors)
    if onIntelMap then
        if ((tracker.subscreenHandUnblockTries or 0) < 2)
            and M.tryTapSubscreenTutorialHand(r, tracker, anchors) then
            tracker.subscreenHandUnblockTries = (tracker.subscreenHandUnblockTries or 0) + 1
            tracker.subscreenBackArrowTries = 0
            tracker._dismissSettleAnchor = nil
            tracker._dismissSettleRound = -1
            tracker.lastBackOrCloseReason = "unblock_subscreen_tutorial_hand"
            return true
        end
        if M.tapBackArrowOrKey(r, tracker, anchors, { reason = "exit_intel_back_arrow", verifiedBackArrow = true }) then
            return true
        end
    end

    -- Wave 39 guard (ISS-d85ce407 / ISS-d7824a3c): on VIP screen, dismiss polar-bear `连续登录天数` modal first,
    -- then exit cleanly via `btn_top_left_back_arrow` BEFORE `modal_get_more_close_x` / other modal X anchors can FP!
    local onVipScreen = (not onCityOrWorldHud) and M.isVipScreen(r, anchors)
    if onVipScreen then
        if anchors.modal_vip_login_days_close_x
            and M.dismissModalCloseX(r, tracker, anchors, "modal_vip_login_days_close_x", {
                reason = "close_vip_login_days_modal",
                afterMs = delay + 900,
            }) then
            return true
        end
        if anchors.modal_vip_login_close_x
            and M.dismissModalCloseX(r, tracker, anchors, "modal_vip_login_close_x", {
                reason = "close_vip_login_modal",
                afterMs = delay + 900,
            }) then
            return true
        end
        if hasTopBackArrow and M.tapBackArrowOrKey(r, tracker, anchors, { reason = "exit_vip_back_arrow", verifiedBackArrow = true }) then
            return true
        end
    end

    -- Wave 56.10 (ISS-cf0a4905): On Explore Deploy screen (`btn_explore_fight_start` / `btn_explore_quick_deploy`),
    -- NEVER let `modal_upgrade_close_x` or `modal_get_more_close_x` false-match the snowy battlefield sky at
    -- `(1250,767)` / `(1320,722)`! Exit cleanly via `btn_top_left_back_arrow` instead.
    local onExploreDeploy = anchors
        and not (anchors.hero_list_sort_dropdown and r.exists("hero_list_sort_dropdown", { quiet = true }))
        and not (anchors.hero_recruit_preview_icon and r.exists("hero_recruit_preview_icon", { quiet = true }))
        and ((anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
            or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true })))
    if onExploreDeploy and not hasGetMoreHeader and hasTopBackArrow
        and M.tapBackArrowOrKey(r, tracker, anchors, { reason = "exit_explore_deploy_back_arrow", verifiedBackArrow = true }) then
        return true
    end

    -- ISS-a4cef0e1 + Wave 56.44 (P0 ISS-22f2b1aa) guard: Chapter Tasks / Daily Missions modal is a dimmed center dialog
    -- and NEVER coexists with bright City/World HUD (`onCityOrWorldHud`, where 720p World Map FP at (701,189) sat right on
    -- paid `超值活动`!) OR a bright full-screen top-left `<` back arrow. Route via `dismissModalCloseX` for settle + cap!
    if not onCityOrWorldHud and not hasTopBackArrow
        and M.dismissModalCloseX(r, tracker, anchors, "chapter_dialog_close", { reason = "close_modal", afterMs = delay }) then
        return true
    end
    -- Close Construction / Troop Speedup modal (`建造加速` / `士兵训练加速`) via its own X BEFORE `modal_wilderness_explore_close_x`
    -- so speedup modals are NEVER misclassified as locked Wilderness modals (ISS-f7f64254 / ISS-5467389f).
    local isEmptySpeedupPrompt = anchors and anchors.modal_speedup_empty_prompt
        and r.exists("modal_speedup_empty_prompt", { quiet = true })
    local isSpeedupUi = opts.suppressWildernessLock == true
        or tracker.inSpeedupModal == true
        or isEmptySpeedupPrompt == true
        or (anchors and (
            (anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }))
            or (anchors.btn_speedup_use_blue and r.exists("btn_speedup_use_blue", { quiet = true }))
            or (anchors.btn_speedup_oneclick_blue and r.exists("btn_speedup_oneclick_blue", { quiet = true }))
            or (anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
        ))
    if isSpeedupUi and anchors then
        local hasFreeSpeedupBtn = (not isEmptySpeedupPrompt) and anchors.btn_speedup_use_blue
            and r.exists("btn_speedup_use_blue", { quiet = true })
        local speedupTrace = { empty = not hasFreeSpeedupBtn, emptyPrompt = isEmptySpeedupPrompt == true }
        local speedupOutcome = (anchors.modal_upgrade_close_x
                and M.dismissModalCloseX(r, tracker, anchors, "modal_upgrade_close_x", { reason = "close_speedup_modal", afterMs = delay + 900, traceFields = speedupTrace }))
            or (isEmptySpeedupPrompt
                and M.dismissModalCloseX(r, tracker, anchors, "modal_speedup_empty_prompt", { reason = "close_speedup_modal", afterMs = delay + 900, verified = true, traceFields = speedupTrace }))
            or (anchors.modal_wilderness_explore_close_x
                and M.dismissModalCloseX(r, tracker, anchors, "modal_wilderness_explore_close_x", { reason = "close_speedup_modal", afterMs = delay + 900, traceFields = speedupTrace }))
        if speedupOutcome then
            tracker.lastBackOrCloseOutcome = speedupOutcome
            tracker.lastBackOrCloseReason = "close_speedup_modal"
            if speedupOutcome ~= "settle" then
                if not hasFreeSpeedupBtn then
                    tracker.speedupsExhausted = true
                    tracker.speedupClosedEmpty = true
                end
                if isEmptySpeedupPrompt then
                    tracker.troopTrainingBusy = true
                end
                tracker.inSpeedupModal = false
            end
            return true
        end
    end
    -- Wave 56.132 (Ops Wave 97 / mumu3:ISS-715f49a8): Dismiss `Temperature`/`温度说明` modal cleanly BEFORE
    -- `modal_wilderness_explore_close_x` using generous 720p settle (`delay+1100` + `1200ms` settle) so warm-Furnace
    -- Temperature modals (which have no `>>` jump button) are NEVER misclassified as `close_wilderness_explore_modal`
    -- and NEVER overshoot `key:back` onto City HUD (triggering the Quit-Game confirmation dialog!).
    -- Wave 56.132 Round 3 (Ops Wave 97): Dismiss leftover `Bonus Overview` / `Power` breakdown modals cleanly
    -- via top-right `X` (never escalating prematurely to `key:back`!).
    local onPowerModal = not onCityOrWorldHud and not hasTopBackArrow and not hasGetMoreHeader
        and anchors and (
            (anchors.modal_bonus_overview_power_btn and r.exists("modal_bonus_overview_power_btn", { quiet = true }))
            or (anchors.modal_power_breakdown_marker and r.exists("modal_power_breakdown_marker", { quiet = true }))
        )
    if onPowerModal then
        if anchors.modal_get_more_close_x and r.exists("modal_get_more_close_x", { quiet = true })
            and M.dismissModalCloseX(r, tracker, anchors, "modal_get_more_close_x", {
                reason = "close_power_modal",
                afterMs = delay + 900,
                settleSleepMs = 1000,
                verifiedPresent = true,
            }) then
            return true
        end
        if anchors.modal_upgrade_close_x and r.exists("modal_upgrade_close_x", { quiet = true })
            and M.dismissModalCloseX(r, tracker, anchors, "modal_upgrade_close_x", {
                reason = "close_power_modal",
                afterMs = delay + 900,
                settleSleepMs = 1000,
                verifiedPresent = true,
            }) then
            return true
        end
    end

    local onTempInfoModal = not onCityOrWorldHud and not hasTopBackArrow and not hasGetMoreHeader
        and not isSpeedupUi and anchors and (
            opts.isTempInfoModal == true
            or (anchors.modal_temp_info_marker and r.exists("modal_temp_info_marker", { quiet = true }))
        )
    if onTempInfoModal then
        local tempCloseOutcome = (anchors.modal_upgrade_close_x
                and M.dismissModalCloseX(r, tracker, anchors, "modal_upgrade_close_x", {
                    key = "modal_temp_info_close_x",
                    reason = "close_temp_info_modal",
                    afterMs = delay + 1100,
                    settleSleepMs = 1200,
                }))
            or (anchors.modal_wilderness_explore_close_x
                and M.dismissModalCloseX(r, tracker, anchors, "modal_wilderness_explore_close_x", {
                    key = "modal_temp_info_close_x",
                    reason = "close_temp_info_modal",
                    afterMs = delay + 1100,
                    settleSleepMs = 1200,
                }))
        if tempCloseOutcome then
            tracker.lastBackOrCloseOutcome = tempCloseOutcome
            tracker.lastBackOrCloseReason = "close_temp_info_modal"
            return true
        end
    end
    local onBarracksScreen = anchors and anchors.barracks_screen_marker
        and r.exists("barracks_screen_marker", { quiet = true })
    if not onIntelMap and not onVipScreen and not isSpeedupUi and not onTempInfoModal and not hasTopBackArrow
        and not hasGetMoreHeader and not onBarracksScreen
        and anchors and anchors.modal_wilderness_explore_close_x then
        local wildOutcome = M.dismissModalCloseX(r, tracker, anchors, "modal_wilderness_explore_close_x", {
            reason = "close_wilderness_explore_modal",
            afterMs = delay + 900,
        })
        if wildOutcome then
            if wildOutcome ~= "settle" then
                tracker.wildernessModalCount = (tracker.wildernessModalCount or 0) + 1
                -- Wave 56.103 (Ops Wave 68 / mumu1_20261209_210901_b5fd): Once World Map / Intel / World Search
                -- has been confirmed unlocked in this slice (`tracker.wildernessUnlockedConfirmed == true`),
                -- still dismiss modals matching `modal_wilderness_explore_close_x` (e.g. Furnace Temperature modal)
                -- cleanly, NEVER misclassifying them as pre-Lv.6 `wilderness_locked_cooldown` (600s)!
                if not tracker.wildernessUnlockedConfirmed then
                    tracker.wildernessModalJustClosed = true
                    -- Wave 56.1 (ISS-5467389f) + Wave 56.22 (ISS-3baadf30): Set `wilderness_locked_cooldown` ONLY when
                    -- entering World Map (`inWorldEntry` / `inWildernessEntry`) OR within 15s of tapping `hud_world_btn`
                    -- (`tracker.lastWorldSwitchTs`, catching slow 720p `mumu2` modal animations that appear after leaving
                    -- `loop_gather_enter`), NEVER when closing an unrelated modal over City/Barracks!
                    local recentWorldSwitch = type(tracker.lastWorldSwitchTs) == "number"
                        and (os.time() - tracker.lastWorldSwitchTs) <= 15
                    if opts.inWorldEntry or tracker.inWildernessEntry or recentWorldSwitch then
                        local lockSec = tonumber(opts.wildernessLockSec) or 600
                        M.persistSet(r, "wilderness_locked_until_ts", os.time() + lockSec)
                        tracker.wildernessLocked = true
                        tracker.lastWorldSwitchTs = nil
                        r.trace("wilderness_locked_cooldown", {
                            cooldownSec = lockSec,
                            count = tracker.wildernessModalCount,
                            inWorldEntry = (opts.inWorldEntry or tracker.inWildernessEntry) == true,
                            recentWorldSwitch = recentWorldSwitch == true,
                        })
                    end
                end
            end
            return true
        end
    end
    -- Wave 56.37 (ISS-cae72b3d): Centered dimmed-modal close-X anchors (`modal_close_x_upper`, `modal_close_x_mid`,
    -- `modal_get_more_close_x` without header, `modal_upgrade_close_x`, `modal_overview_close_x`) NEVER coexist with
    -- bright undimmed City/World HUD (`onCityOrWorldHud`), where `modal_close_x_mid` sits right over paid `首充` (635,449)
    -- and World Map neighbor-city diamond borders (621,489). Guard all five off `onCityOrWorldHud` and bound `maxTries=2`
    -- so any unexpected FP still falls through cleanly to `hud_city_btn` / `<` back arrow!
    if not onCityOrWorldHud and not onIntelMap and not onVipScreen
        and M.dismissModalCloseX(r, tracker, anchors, "modal_close_x_upper", {
            reason = "close_upper_modal",
            afterMs = delay + 900,
            maxTries = 2,
        }) then
        return true
    end
    -- Wave 56.131 (Ops Wave 96 / mumu1:ISS-70f2c194): If an Alliance Mobilization Task Detail modal
    -- (`公共任务`/`专属任务`, identified by 0%-FP pure-visual `mobilization_quest_modal_marker`) reaches generic
    -- `tryBackOrClose` recovery (e.g., resuming after a crash on that modal), close it cleanly via its top-right `X`
    -- (`mobilization_quest_modal_close_x`) — NEVER tap LEFT orange `刷新任务` and avoid unnecessary `key:back`!
    if not onCityOrWorldHud and anchors
        and anchors.mobilization_quest_modal_marker
        and r.exists("mobilization_quest_modal_marker", { quiet = true })
        and M.dismissModalCloseX(r, tracker, anchors, "mobilization_quest_modal_close_x", {
            reason = "close_mobilization_quest_modal",
            afterMs = delay + 750,
            maxTries = 2,
        }) then
        return true
    end
    -- Wave 56.125 (Ops Wave 90 / mumu3:ISS-7d5d8747): Layer-2 defense before `modal_close_x_mid` — if any 2-button
    -- Confirmation / Quit-Game modal (`modal_exit_game_cancel_orange*`) reaches `tryBackOrClose` (strictly off
    -- diamond/speedup/mobilization-quest modals), ALWAYS tap LEFT orange Cancel (NEVER `modal_close_x_mid` -> `key:back` oscillation!).
    if not onCityOrWorldHud and not (anchors and (
            (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
            or (anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }))
            or (anchors.btn_speedup_use_blue and r.exists("btn_speedup_use_blue", { quiet = true }))
            or (anchors.btn_speedup_oneclick_blue and r.exists("btn_speedup_oneclick_blue", { quiet = true }))
            or (anchors.btn_modal_upgrade_blue and r.exists("btn_modal_upgrade_blue", { quiet = true }))
        )) then
        local exitCancelFallback = M.findExitOrConfirmCancelAnchor(r, anchors)
        if exitCancelFallback and r.tapAnchor(exitCancelFallback, { quiet = true, afterMs = delay + 900 }) then
            tracker._exitDialogSettleRound = tracker.totalRounds or 0
            tracker.lastBackOrCloseReason = "dismiss_exit_game_dialog_fallback"
            tracker.lastBackOrCloseOutcome = "tap"
            r.trace("recovery", { reason = "dismiss_exit_game_dialog_fallback", anchor = exitCancelFallback })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            return true
        end
    end
    if not onCityOrWorldHud and not onIntelMap and not onVipScreen and not onExploreDeploy
        and M.dismissModalCloseX(r, tracker, anchors, "modal_close_x_mid", {
            reason = "close_mid_modal",
            afterMs = delay + 900,
            maxTries = 2,
        }) then
        return true
    end
    -- ISS-3071348f guard: on Bag screen (without an open `获取更多` / `警示` overlay), exit cleanly via `<` back arrow
    -- BEFORE modal X fallbacks can FP on Bag's blue tab strip!
    if (not onCityOrWorldHud) and M.isBagScreen(r, anchors) and not hasGetMoreHeader
        and not (anchors and anchors.modal_bag_res_limit_warn and r.exists("modal_bag_res_limit_warn", { quiet = true })) then
        if not M.tryTapSubscreenTutorialHand(r, tracker, anchors)
            and hasTopBackArrow
            and M.tapBackArrowOrKey(r, tracker, anchors, { reason = "exit_bag_back_arrow", verifiedBackArrow = true }) then
            return true
        end
    end
    -- ISS-3071348f / Wave 56.10 guard: `modal_get_more_close_x` sits at y~142 on 720p / y~290 on 1440x2560 (same row as Bag/Mail blue tabs)
    -- and can FP on Explore Deploy sky; never fire it on VIP/Explore Deploy or when `<` back arrow or bright City/World HUD is visible UNLESS `modal_get_more_header` is verified!
    if not onVipScreen and not onExploreDeploy and (hasGetMoreHeader or (not onCityOrWorldHud and not hasTopBackArrow))
        and anchors and anchors.modal_get_more_close_x
        and M.dismissModalCloseX(r, tracker, anchors, "modal_get_more_close_x", {
            reason = "close_get_more_modal",
            afterMs = delay + 900,
            maxTries = 2,
        }) then
        return true
    end
    -- Wave 55.3 (ISS-e7cd9104) + Wave 56.10 (ISS-cf0a4905) + Wave 56.58 (mumu2 ISS-3dba9b43):
    -- Never tap `modal_upgrade_close_x` on Explore Deploy sky, bright City/World HUD, OR full-screen Lighthouse Intel Map
    -- (`onIntelMap`, where snowy mountain ridges on 720p `issue_cd0f1a940a.png` spoof X while `<` back arrow is visible!);
    -- also cap consecutive generic close-X taps at <= 2 (`tracker._closeXStreak`) so homing always falls through to `<` / `key: back`!
    if not onCityOrWorldHud and not onExploreDeploy and not onIntelMap
        and (tracker._closeXStreak or 0) < 2
        and anchors and anchors.modal_upgrade_close_x and r.exists("modal_upgrade_close_x", { quiet = true }) then
        if M.tryTapSubscreenTutorialHand(r, tracker, anchors) then
            tracker.lastBackOrCloseReason = "unblock_subscreen_tutorial_hand"
            return true
        end
        tracker._closeXStreak = (tracker._closeXStreak or 0) + 1
        if M.dismissModalCloseX(r, tracker, anchors, "modal_upgrade_close_x", {
            reason = "close_upgrade_modal",
            afterMs = delay + 900,
            verified = true,
            maxTries = 2,
        }) then
            return true
        end
    end
    if not onCityOrWorldHud and anchors and anchors.modal_hero_story_close_x
        and M.dismissModalCloseX(r, tracker, anchors, "modal_hero_story_close_x", {
            reason = "close_hero_story_modal",
            afterMs = delay + 700,
            maxTries = 2,
        }) then
        return true
    end
    if not onCityOrWorldHud and anchors and anchors.modal_overview_close_x
        and M.dismissModalCloseX(r, tracker, anchors, "modal_overview_close_x", {
            reason = "close_overview_modal",
            afterMs = delay + 900,
            maxTries = 2,
        }) then
        return true
    end
    if anchors and anchors.modal_red_packet_close_x
        and M.dismissModalCloseX(r, tracker, anchors, "modal_red_packet_close_x", {
            reason = "close_red_packet_modal",
            afterMs = delay + 900,
        }) then
        return true
    end
    if anchors and anchors.modal_vip_login_days_close_x
        and M.dismissModalCloseX(r, tracker, anchors, "modal_vip_login_days_close_x", {
            reason = "close_vip_login_days_modal",
            afterMs = delay + 900,
        }) then
        return true
    end
    if anchors and anchors.modal_vip_login_close_x
        and M.dismissModalCloseX(r, tracker, anchors, "modal_vip_login_close_x", {
            reason = "close_vip_login_modal",
            afterMs = delay + 900,
        }) then
        return true
    end
    if anchors and anchors.modal_survey_close_x
        and M.dismissModalCloseX(r, tracker, anchors, "modal_survey_close_x", {
            reason = "close_survey_modal",
            afterMs = delay + 900,
        }) then
        return true
    end
    if not onCityOrWorldHud and anchors and anchors.modal_return_welcome_x
        and M.dismissModalCloseX(r, tracker, anchors, "modal_return_welcome_x", {
            reason = "close_return_welcome_modal",
            afterMs = delay + 900,
        }) then
        return true
    end
    if anchors and anchors.modal_promo_bundle_close_x
        and M.dismissModalCloseX(r, tracker, anchors, "modal_promo_bundle_close_x", {
            reason = "close_promo_bundle_modal",
            afterMs = delay + 900,
        }) then
        return true
    end
    if anchors and anchors.modal_promo_harvest_close_x
        and M.dismissModalCloseX(r, tracker, anchors, "modal_promo_harvest_close_x", {
            reason = "close_promo_harvest_modal",
            afterMs = delay + 900,
        }) then
        return true
    end
    if anchors and anchors.modal_blizzard_close_x
        and M.dismissModalCloseX(r, tracker, anchors, "modal_blizzard_close_x", {
            reason = "close_blizzard_modal",
            afterMs = delay + 900,
        }) then
        return true
    end
    if anchors and anchors.modal_promo_carnival_close_x
        and M.dismissModalCloseX(r, tracker, anchors, "modal_promo_carnival_close_x", {
            reason = "close_promo_carnival_modal",
            afterMs = delay + 900,
        }) then
        return true
    end
    if anchors and anchors.modal_promo_harvest_blessing_x
        and M.dismissModalCloseX(r, tracker, anchors, "modal_promo_harvest_blessing_x", {
            reason = "close_promo_harvest_blessing_modal",
            afterMs = delay + 900,
        }) then
        return true
    end
    if anchors and anchors.modal_promo_mibao_3pick1_close_x
        and M.dismissModalCloseX(r, tracker, anchors, "modal_promo_mibao_3pick1_close_x", {
            reason = "dismiss_promo_mibao_3pick1_modal",
            afterMs = delay + 900,
        }) then
        return true
    end
    if anchors and anchors.modal_first_topup_close_x
        and M.dismissModalCloseX(r, tracker, anchors, "modal_first_topup_close_x", {
            reason = "close_first_topup_modal_x",
            afterMs = delay + 900,
        }) then
        return true
    end
    if anchors and anchors.modal_first_topup_banner
        and r.exists("modal_first_topup_banner", { quiet = true }) then
        if M.dismissModalCloseX(r, tracker, anchors, "modal_first_topup_banner", {
            key = "modal_first_topup_close_x",
            reason = "close_first_topup_modal_fallback_x",
            afterMs = delay + 900,
            verified = true,
            tapFn = function(afterMs)
                r.tap(1268, 146, { attach = "top_right", label = "modal_first_topup_close_x_fallback", afterMs = afterMs })
                return true
            end,
        }) then
            return true
        end
    end
    if anchors and anchors.modal_milestone_pack_close_x then
        local mpx, mpy, mpm = r.find("modal_milestone_pack_close_x", { quiet = true })
        if mpx then
            if M.dismissModalCloseX(r, tracker, anchors, "modal_milestone_pack_close_x", {
                reason = "dismiss_milestone_cash_pack",
                afterMs = delay + 900,
                verified = true,
                traceFields = { x = mpx, y = mpy },
                tapFn = function(afterMs)
                    tracker.tapMatch(r, anchors, "modal_milestone_pack_close_x", mpx, mpy, mpm, afterMs)
                    return true
                end,
            }) then
                return true
            end
        end
    end
    if not onCityOrWorldHud
        and M.dismissModalCloseX(r, tracker, anchors, "modal_shortage_close_x", {
            reason = "close_shortage_modal",
            afterMs = delay + 900,
            maxTries = 2,
        }) then
        return true
    end
    if anchors and anchors.checkin_7day_banner
        and r.tapAnchor("checkin_7day_banner", { quiet = true, afterMs = delay }) then
        r.trace("recovery", { reason = "close_7day_checkin_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if anchors and (
        (anchors.explore_battle_defeat_banner and r.tapAnchor("explore_battle_defeat_banner", { quiet = true, afterMs = delay + 750 }))
        or (anchors.explore_battle_defeat_return_city and r.tapAnchor("explore_battle_defeat_return_city", { quiet = true, afterMs = delay + 750 }))) then
        r.trace("explore_battle_defeat", { source = "try_back_or_close" })
        r.trace("recovery", { reason = "exit_explore_defeat", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.exploreDefeated = true
        tracker.exploreDefeatRound = tracker.totalRounds or 0
        local targetUntil = os.time() + 300
        if (tonumber(M.persistGet(r, "explore_defeat_until_ts")) or 0) < targetUntil then
            M.persistSet(r, "explore_defeat_until_ts", targetUntil)
        end
        r.resetStagnation()
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if anchors and anchors.btn_explore_return_city and r.tapAnchor("btn_explore_return_city", { quiet = true, afterMs = delay + 300 }) then
        r.trace("recovery", { reason = "exit_explore_victory", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    -- ISS-MUMU2-08 + Wave 54 (Gap #13): on World/Alliance Chat (`聊天`), top-left `<-` is inert; always close via top-right `X`!
    -- Strictly gated against Mail / Alliance Help / Alliance Chest (in addition to tightened Contacts+X anchor).
    local onMailOrAllianceHeader = (not onCityOrWorldHud) and anchors and (
        M.isMailScreen(r, anchors)
        or M.isAllianceHelpScreen(r, anchors)
        or M.isAllianceChestScreen(r, anchors)
    )
    -- Wave 56.136 (Ops Wave 101 P0 hardening): Pace `btn_chat_close_x` via `dismissModalCloseX` (off HUD, maxTries=2,
    -- 2 settle ticks -> `key:back`) so slow 720p emulators NEVER machine-gun `(682,44)` onto City HUD's top-right `💎 [+]`!
    if not onCityOrWorldHud and not onMailOrAllianceHeader and anchors and anchors.btn_chat_close_x
        and M.dismissModalCloseX(r, tracker, anchors, "btn_chat_close_x", {
            reason = "exit_chat_close_x",
            afterMs = delay + 750,
            maxTries = 2,
        }) then
        return true
    end
    -- Wave 56.6 (ISS-f7188aa2 + ISS-8e5eccc5) + Wave 56.120 (Ops Wave 85 / ISS-39538ae1): Try `btn_top_left_back_arrow`
    -- FIRST on normal subscreens and ALWAYS on `常规活动` across all 3 resolutions & scrolled tab states
    -- (`events_regular_screen_header` / `_16x9` / `events_regular_title_3res`, strictly excluding Arena so 720p Arena
    -- forced tutorial hands keep unblocking), where `tutorial_hand_ul` points at the optional `联盟争霸赛` rules book
    -- and previously caused period-2 oscillation between rules-book tap and back-arrow!
    -- ONLY fall back to `tryTapSubscreenTutorialHand` (bounded < 2 tries) AFTER `btn_top_left_back_arrow` proves inert
    -- (e.g. spotlight-masked `民意信箱`), so both normal subscreen exit and forced-tutorial unblock work with zero oscillation!
    if not onCityOrWorldHud then
        local backArrowExists = hasTopBackArrow
        local onArenaSubscreen = M.isArenaScreen(r, anchors)
        if onArenaSubscreen and tracker then
            tracker.inArenaFlow = true
        end
        local onRegularEventsSubscreen = (not onArenaSubscreen) and anchors and (
            (anchors.events_regular_screen_header and r.exists("events_regular_screen_header", { quiet = true }))
            or (anchors.events_regular_screen_header_16x9 and r.exists("events_regular_screen_header_16x9", { quiet = true }))
            or (anchors.events_regular_title_3res and r.exists("events_regular_title_3res", { quiet = true }))
        )
        local inArenaTutorial = onArenaSubscreen or (tracker and tracker.inArenaFlow == true)
        local maxHandTries = (inArenaTutorial or (tracker and tracker._fromCityHudTutorial == true)) and 4 or 2
        local shouldUnblockHand = (not onRegularEventsSubscreen)
            and ((tracker.subscreenHandUnblockTries or 0) < maxHandTries)
            and (inArenaTutorial or (not backArrowExists) or ((tracker.subscreenBackArrowTries or 0) >= 1))
        if shouldUnblockHand and M.tryTapSubscreenTutorialHand(r, tracker, anchors, { allowBottomRight = inArenaTutorial }) then
            tracker.subscreenHandUnblockTries = (tracker.subscreenHandUnblockTries or 0) + 1
            tracker.subscreenBackArrowTries = 0
            tracker._dismissSettleAnchor = nil
            tracker._dismissSettleRound = -1
            tracker.lastBackOrCloseReason = "unblock_subscreen_tutorial_hand"
            return true
        end
        if backArrowExists and M.tapBackArrowOrKey(r, tracker, anchors, { reason = "exit_subscreen_back_arrow", verifiedBackArrow = true }) then
            return true
        end
    end
    if anchors and anchors.btn_harvest_feast_back
        and r.tapAnchor("btn_harvest_feast_back", { quiet = true, afterMs = delay + 250 }) then
        tracker.lastBackOrCloseReason = "exit_harvest_feast_back"
        r.trace("recovery", { reason = "exit_harvest_feast_back", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    -- Wave 56.30 (ce54/cycle_2_after.png): Lv.7 `加入联盟` (`首次入盟奖励: 200💎`) welcome modal has no X and ignores
    -- Android `key("back")`. Try 1 taps safe dark top backdrop `(720, 120, top)`; Try 2+ taps the FREE right blue
    -- `加入联盟` button via `modal_alliance_welcome_banner` tapOffset (NEVER left yellow `建立联盟`!) to reach the
    -- standard Alliance List (`alliance_join_screen_marker`) which has `<` back arrow!
    -- Wave 56.71 Round 2 (P0 mumu2) + Wave 56.106: Strictly gate `modal_alliance_switch_close_x` OFF City/World HUD & Arena!
    if not onCityOrWorldHud and not hasCityBtn and not hasWorldBtn
        and not M.isArenaChallengeList(r, anchors)
        and not select(1, M.isArenaResultScreen(r, anchors))
        and anchors and anchors.modal_alliance_switch_close_x
        and M.dismissModalCloseX(r, tracker, anchors, "modal_alliance_switch_close_x", {
            reason = "dismiss_alliance_switch_modal",
            afterMs = delay + 900,
        }) then
        return true
    end
    if anchors and anchors.modal_alliance_welcome_banner
        and r.exists("modal_alliance_welcome_banner", { quiet = true }) then
        tracker.allianceWelcomeDismissTries = (tracker.allianceWelcomeDismissTries or 0) + 1
        local attempt = tracker.allianceWelcomeDismissTries
        tracker.resetStreak()
        tracker.noActionRounds = 0
        if attempt == 1 then
            tracker.lastBackOrCloseReason = "dismiss_alliance_welcome_backdrop"
            r.trace("recovery", { reason = "dismiss_alliance_welcome_backdrop", attempt = attempt })
            r.tap(720, 120, { attach = "top", label = "dismiss_alliance_welcome_backdrop", afterMs = delay + 450 })
        else
            tracker.lastBackOrCloseReason = "dismiss_alliance_welcome_join_blue"
            r.trace("recovery", { reason = "dismiss_alliance_welcome_join_blue", attempt = attempt })
            r.tapAnchor("modal_alliance_welcome_banner", { quiet = true, afterMs = delay + 750 })
        end
        return true
    else
        tracker.allianceWelcomeDismissTries = 0
    end
    -- Wave 56.95 (Ops Wave 60): Direct-fallback dismiss for arrowless 2nd-Builder Trial Splash (`雇佣队列 — 试用15分钟`)
    -- when `tryBackOrClose` is invoked outside global interrupts (NEVER taps `试用15分钟` CTA!).
    if (not onCityOrWorldHud) and anchors and anchors.modal_hire_builder_trial_guard
        and r.exists("modal_hire_builder_trial_guard", { quiet = true }) then
        tracker.hireBuilderTrialDismissTries = (tracker.hireBuilderTrialDismissTries or 0) + 1
        local attempt = tracker.hireBuilderTrialDismissTries
        local via = "top_left_backdrop"
        tracker.builderQueueFull = true
        tracker.lastBackOrCloseReason = "dismiss_hire_builder_trial_splash"
        tracker.resetStreak()
        tracker.noActionRounds = 0
        if attempt >= 2 and (attempt % 2 == 0) then
            via = "key_back"
            r.key("back", { afterMs = delay + 450 })
        else
            r.tap(200, 140, {
                attach = "top_left",
                label = "dismiss_hire_builder_trial_backdrop",
                afterMs = delay + 450,
            })
        end
        r.trace("recovery", {
            reason = "dismiss_hire_builder_trial_splash",
            anchor = "modal_hire_builder_trial_guard",
            via = via,
            attempt = attempt,
        })
        return true
    end
    -- Wave 48.3 + Wave 56.137 (Ops Wave 102 / mumu3:ISS-c2dd3917): Strictly bounded, escalating construction-sheet
    -- dismissal BEFORE `btn_world_search_blue` can false-match the blue speedup button on 720p!
    --   - Attempt 1: safe clear snow (640, 520, top, afterMs=delay+650)
    --   - Attempt 2 / 4: hardware `key("back")` (afterMs=delay+850)
    --   - Attempt 3: alternate clear snow (940, 420, top, afterMs=delay+650) — prevents same-spot stagnation!
    --   - Forced Day-0 `Construction Speedup` tutorial (`hasConstructionSpeedupTutorialHand`) while `speedup.build` is
    --     policy-denied: after all 3 dismiss vectors prove absorbed (attempt >= 4, 0 `screen_stagnant` warnings!),
    --     persist 300s `construction_sheet_tutorial_locked_until_ts` and return `false` (`construction_sheet_tutorial_policy_locked`)
    --     so `wait_construction` & `autoloop_hub` enter quiet `autoloop_standby` (ZERO spend, ZERO ineffective_tap loop!).
    --   - Non-tutorial stuck sheet: attempts 5..6 quiet settle heartbeats -> attempt >= 7 `construction_sheet_dismiss_exhausted`.
    local onConstructionSheet = (not onCityOrWorldHud) and M.isConstructionSheet(r, anchors)
    if onConstructionSheet then
        local hasSpeedupHand, handName, handBx, handByBottom = M.hasConstructionSpeedupTutorialHand(r, anchors)
        local buildSpAllowed = (type(r.canSpend) == "function")
            and select(1, r.canSpend("speedup.build", {
                edgeId = "edge:speedup.build->building_upgrade",
                context = "construction_sheet_dismiss",
            })) or false
        local tutorialLockUntil = tonumber(M.persistGet(r, "construction_sheet_tutorial_locked_until_ts")) or 0
        if hasSpeedupHand and (not buildSpAllowed)
            and (tracker.constructionSheetTutorialLocked == true or os.time() < tutorialLockUntil) then
            tracker.constructionSheetTutorialLocked = true
            tracker.lastBackOrCloseReason = "construction_sheet_tutorial_policy_locked"
            return false
        end
        tracker.buildingDrawerDismissTries = (tracker.buildingDrawerDismissTries or 0) + 1
        tracker.constructionSheetDismissTries = (tracker.constructionSheetDismissTries or 0) + 1
        local attempt = tracker.constructionSheetDismissTries
        tracker.resetStreak()
        tracker.noActionRounds = 0
        if hasSpeedupHand and (not buildSpAllowed) and attempt >= 4 then
            tracker.constructionSheetTutorialLocked = true
            M.persistSet(r, "construction_sheet_tutorial_locked_until_ts", os.time() + 300)
            tracker.lastBackOrCloseReason = "construction_sheet_tutorial_policy_locked"
            r.trace("recovery", {
                reason = "construction_sheet_tutorial_policy_locked",
                attempt = attempt - 1,
                hand = handName,
                bx = handBx,
                byBottom = handByBottom,
                policyDenied = true,
            })
            return false
        end
        if attempt == 1 then
            -- Wave 54 (Gap #06) + Wave 56.137: Safe snow tap (640, 520, attach="top") — well below top Survivor HUD pill & temp badge.
            tracker.lastBackOrCloseReason = "dismiss_construction_sheet_top"
            r.trace("recovery", { reason = "dismiss_construction_sheet_top", attempt = attempt })
            r.tap(640, 520, { attach = "top", label = "dismiss_construction_sheet_top", afterMs = delay + 650 })
            return true
        elseif attempt == 2 or attempt == 4 then
            tracker.lastBackOrCloseReason = "dismiss_construction_sheet_key_back"
            r.trace("recovery", { reason = "dismiss_construction_sheet_key_back", attempt = attempt })
            r.key("back", { afterMs = delay + 850 })
            return true
        elseif attempt == 3 then
            tracker.lastBackOrCloseReason = "dismiss_construction_sheet_alt"
            r.trace("recovery", { reason = "dismiss_construction_sheet_alt", attempt = attempt })
            r.tap(940, 420, { attach = "top", label = "dismiss_construction_sheet_alt", afterMs = delay + 650 })
            return true
        elseif attempt <= 6 then
            tracker.lastBackOrCloseReason = "dismiss_construction_sheet_settle"
            r.trace("recovery", { reason = "dismiss_construction_sheet_settle", attempt = attempt })
            r.heartbeat("dismiss_construction_sheet_settle")
            r.sleep(1500)
            return true
        else
            tracker.lastBackOrCloseReason = "construction_sheet_dismiss_exhausted"
            r.trace("recovery", { reason = "construction_sheet_dismiss_exhausted", attempt = attempt })
            return false
        end
    end
    local hasWorldOverlay = not onConstructionSheet and anchors and (
        (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))
        or (anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true }))
        or (anchors.btn_world_gather_blue and r.exists("btn_world_gather_blue", { quiet = true }))
    )
    if hasWorldOverlay then
        tracker.worldOverlayDismissTries = (tracker.worldOverlayDismissTries or 0) + 1
        local attempt = tracker.worldOverlayDismissTries
        tracker.resetStreak()
        tracker.noActionRounds = 0
        if attempt == 1 then
            r.trace("recovery", { reason = "dismiss_world_search_or_gather_card", attempt = attempt })
            r.tap(720, 620, { attach = "top", label = "dismiss_world_overlay_top", afterMs = delay + 350 })
        elseif attempt == 2 then
            r.trace("recovery", { reason = "dismiss_world_overlay_key_back", attempt = attempt })
            r.key("back", { afterMs = delay + 450 })
        else
            r.trace("recovery", { reason = "dismiss_world_overlay_fallback", attempt = attempt })
            if anchors.hud_city_btn and r.tapAnchor("hud_city_btn", { quiet = true, afterMs = delay + 1000 }) then
                tracker.cameraCenteredOnFurnace = true
            else
                r.key("back", { afterMs = delay + 450 })
            end
        end
        return true
    else
        tracker.worldOverlayDismissTries = 0
    end
    local worldExit = opts.worldExitAnchor or "hud_city_btn"
    local worldExitVisible = false
    if worldExit == "hud_city_btn" then
        worldExitVisible = hasCityBtn
    elseif worldExit and anchors and anchors[worldExit] then
        worldExitVisible = r.exists(worldExit, { quiet = true })
    end
    if worldExitVisible then
        tracker.worldExitTries = (tracker.worldExitTries or 0) + 1
        local attempt = tracker.worldExitTries
        if attempt >= 3 then
            -- Wave 56.37 (ISS-cae72b3d): If a World Map tile/neighbor-city popup absorbs two consecutive
            -- `hud_city_btn` taps, send Android hardware `key("back")` to close the popup cleanly (never blind-tapping
            -- World Map snow which can select another beast/city!), then retry `hud_city_btn` on the next round.
            tracker.worldExitTries = 0
            r.trace("recovery", { reason = "return_from_world_map_key_back", attempt = attempt, streak = tracker.streak, noAction = tracker.noActionRounds })
            tracker.resetStreak()
            tracker.noActionRounds = 0
            r.key("back", { afterMs = delay + 650 })
            return true
        end
        if r.tapAnchor(worldExit, { quiet = true, afterMs = delay + 1200 }) then
            r.trace("recovery", { reason = "return_from_world_map", attempt = attempt, streak = tracker.streak, noAction = tracker.noActionRounds })
            tracker.cameraCenteredOnFurnace = true
            tracker._awaitingWorldReturnCloud = true
            tracker._worldReturnCloudSettleTicks = 0
            tracker.resetStreak()
            tracker.noActionRounds = 0
            return true
        end
    else
        tracker.worldExitTries = 0
    end
    -- Wave 56.123 (Ops Wave 88 / mumu3:ISS-f7cd632c): Coordinate Furniture drawer & Simple drawer dismissal under
    -- one shared bounded episode counter (`tracker.drawerDismissEpisodeTries`, cleared ONLY on clean City HUD via
    -- `clearDismissGuards` / `mod_autoloop.lua`), include pure-visual `building_tab_furniture_active_border`, guard
    -- off pre-Explore `hud_bottom_nav_explore_padlock`, diversify attempt 3 to alternate upper-right clear snow
    -- `(940, 420, attach="top")` (clear of centered Shelter/Cookhouse AND strictly left of right-rail paid zone),
    -- absorb 2 quiet settle heartbeats (attempts 5..6, 0 taps), and yield `drawer_dismiss_exhausted` at attempt >= 7
    -- so >=9-action `REPEATING_ACTION_LOOP` across `dismiss_building_drawer`/`back`/`exit_building_drawer_top` is impossible!
    if not hasWorldBtn and not M.isInCity(r, anchors) and not cachedAnchorExists(r, anchors, "hud_bottom_nav_explore_padlock")
        and not (anchors and anchors.furnace_drawer_energy_gauge and r.exists("furnace_drawer_energy_gauge", { quiet = true }))
        and (r.exists("building_tab_furniture_inactive", { quiet = true })
            or r.exists("building_tab_furniture_active", { quiet = true })
            or (anchors and anchors.building_tab_furniture_active_border and r.exists("building_tab_furniture_active_border", { quiet = true }))) then
        tracker.buildingDrawerDismissTries = (tracker.buildingDrawerDismissTries or 0) + 1
        tracker.drawerDismissEpisodeTries = (tracker.drawerDismissEpisodeTries or 0) + 1
        local epAttempt = tracker.drawerDismissEpisodeTries
        tracker.resetStreak()
        tracker.noActionRounds = 0
        if epAttempt == 1 then
            -- ISS-34729fc0 + Wave 54 (Gap #06) + Wave 56.125: Safe snow tap (640, 520, attach="top") with generous
            -- `delay + 750` settle so slow 720p emulators finish closing the drawer before attempt 2 `key:back` fires!
            tracker.lastBackOrCloseReason = "exit_building_drawer_top"
            r.trace("recovery", { reason = "exit_building_drawer_top", attempt = epAttempt })
            r.tap(640, 520, { attach = "top", label = "exit_building_drawer_top", afterMs = delay + 750 })
            return true
        elseif epAttempt == 2 or epAttempt == 4 then
            -- Wave 56.22 (ISS-3baadf30) + Wave 56.123: Give slow 720p emulators 950ms after `key("back")` so the
            -- furniture drawer finishes closing cleanly before any retry can fire!
            tracker.lastBackOrCloseReason = "exit_building_drawer_key_back"
            r.trace("recovery", { reason = "exit_building_drawer_key_back", attempt = epAttempt })
            r.key("back", { afterMs = delay + 950 })
            return true
        elseif epAttempt == 3 then
            -- Wave 56.123 (mumu3:ISS-f7cd632c): Alternate clear-snow point (940, 420, attach="top") = (470, 210) @ 720p —
            -- strictly clear of centered Shelter 1 / Cookhouse 1 AND strictly left of right-rail paid icons (`x > 1140`)!
            tracker.lastBackOrCloseReason = "exit_building_drawer_alt"
            r.trace("recovery", { reason = "exit_building_drawer_alt", attempt = epAttempt })
            r.tap(940, 420, { attach = "top", label = "exit_building_drawer_alt", afterMs = delay + 450 })
            return true
        elseif epAttempt <= 6 then
            tracker.lastBackOrCloseReason = "exit_building_drawer_settle"
            r.trace("recovery", { reason = "exit_building_drawer_settle", attempt = epAttempt })
            r.heartbeat("exit_building_drawer_settle")
            r.sleep(1500)
            return true
        else
            tracker.lastBackOrCloseReason = "drawer_dismiss_exhausted"
            r.trace("recovery", { reason = "drawer_dismiss_exhausted", source = "building_drawer", attempt = epAttempt })
            return false
        end
    end
    -- Wave 56.122 (Ops Wave 87 / mumu3:ISS-0e63f5c6): Handle `Survivor Status` (`Status` / `Details` tabs) explicitly
    -- BEFORE generic `dismiss_simple_building_drawer`: unblock any forced `Details`-tab tutorial hand (`allowBottomRight`)
    -- first, then dismiss safely via hardware `key("back")` alternating with top-center mask tap (P0 shield: NEVER tap
    -- right-edge close X over City HUD `首充`!).
    if not onCityOrWorldHud and anchors and (
        (anchors.survivors_panel_overview_marker and r.exists("survivors_panel_overview_marker", { quiet = true }))
        or (anchors.survivors_panel_details_marker and r.exists("survivors_panel_details_marker", { quiet = true }))
    ) then
        if ((tracker.subscreenHandUnblockTries or 0) < 3)
            and M.tryTapSubscreenTutorialHand(r, tracker, anchors, { allowBottomRight = true }) then
            tracker.subscreenHandUnblockTries = (tracker.subscreenHandUnblockTries or 0) + 1
            tracker.survivorsPanelDismissTries = 0
            tracker.lastBackOrCloseReason = "unblock_subscreen_tutorial_hand"
            return true
        end
        tracker.survivorsPanelDismissTries = (tracker.survivorsPanelDismissTries or 0) + 1
        tracker.resetStreak()
        tracker.noActionRounds = 0
        if tracker.survivorsPanelDismissTries == 2 then
            tracker.lastBackOrCloseReason = "dismiss_survivors_panel_mask"
            r.trace("recovery", { reason = "dismiss_survivors_panel_mask", attempt = tracker.survivorsPanelDismissTries })
            r.tap(640, 520, { attach = "top", label = "dismiss_survivors_panel_mask", afterMs = delay + 550 })
        else
            tracker.lastBackOrCloseReason = "dismiss_survivors_panel_back"
            r.trace("recovery", { reason = "dismiss_survivors_panel_back", attempt = tracker.survivorsPanelDismissTries })
            r.key("back", { afterMs = delay + 650 })
        end
        return true
    else
        tracker.survivorsPanelDismissTries = 0
    end
    -- Simple building / Furnace drawer / empty-plot `建造` CTA covers bottom HUD; tap safe open snow (never top HUD or right-rail paid icons!)
    -- Wave 56.122 + Wave 56.123 (mumu3:ISS-0e63f5c6 & ISS-f7cd632c): Bounded 4-action escalation sharing
    -- `tracker.drawerDismissEpisodeTries` (1: (640,520) -> 2: key:back -> 3: alt snow (940,420) -> 4: key:back ->
    -- 5..6: quiet heartbeat settle -> 7+: yield `drawer_dismiss_exhausted` cleanly, strictly < 9 actions!).
    local onTeamSetup = anchors and (
        (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
        or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
    )
    if not onTeamSetup and not M.isInCity(r, anchors) and ((anchors and anchors.furnace_drawer_energy_gauge and r.exists("furnace_drawer_energy_gauge", { quiet = true }))
        or (anchors and anchors.btn_furnace_drawer_upgrade and r.exists("btn_furnace_drawer_upgrade", { quiet = true }))
        or (anchors and anchors.btn_build_bottom and r.exists("btn_build_bottom", { quiet = true }))
        or (anchors and anchors.btn_build_bottom_v2 and r.exists("btn_build_bottom_v2", { quiet = true }))
        or (r.exists("hud_temp_badge", { quiet = true }) or (anchors and anchors.hud_temp_badge_frost and r.exists("hud_temp_badge_frost", { quiet = true })))) then
        tracker.simpleDrawerDismissTries = (tracker.simpleDrawerDismissTries or 0) + 1
        tracker.drawerDismissEpisodeTries = (tracker.drawerDismissEpisodeTries or 0) + 1
        local epAttempt = tracker.drawerDismissEpisodeTries
        tracker.resetStreak()
        tracker.noActionRounds = 0
        if epAttempt == 1 then
            tracker.lastBackOrCloseReason = "dismiss_simple_building_drawer"
            r.trace("recovery", {
                reason = "dismiss_simple_building_drawer",
                attempt = epAttempt,
                streak = tracker.streak,
                noAction = tracker.noActionRounds,
            })
            r.tap(640, 520, {
                attach = "top",
                label = "dismiss_building_drawer",
                afterMs = delay + 650,
            })
            return true
        elseif epAttempt == 2 or epAttempt == 4 then
            tracker.lastBackOrCloseReason = "dismiss_simple_building_drawer_back"
            r.trace("recovery", {
                reason = "dismiss_simple_building_drawer_back",
                attempt = epAttempt,
                streak = tracker.streak,
                noAction = tracker.noActionRounds,
            })
            r.key("back", { afterMs = delay + 950 })
            return true
        elseif epAttempt == 3 then
            tracker.lastBackOrCloseReason = "dismiss_simple_building_drawer_alt"
            r.trace("recovery", {
                reason = "dismiss_simple_building_drawer_alt",
                attempt = epAttempt,
                streak = tracker.streak,
                noAction = tracker.noActionRounds,
            })
            r.tap(940, 420, {
                attach = "top",
                label = "dismiss_building_drawer_alt",
                afterMs = delay + 450,
            })
            return true
        elseif epAttempt <= 6 then
            tracker.lastBackOrCloseReason = "dismiss_simple_building_drawer_settle"
            r.trace("recovery", {
                reason = "dismiss_simple_building_drawer_settle",
                attempt = epAttempt,
                streak = tracker.streak,
                noAction = tracker.noActionRounds,
            })
            r.heartbeat("dismiss_simple_building_drawer_settle")
            r.sleep(1500)
            return true
        else
            tracker.lastBackOrCloseReason = "drawer_dismiss_exhausted"
            r.trace("recovery", {
                reason = "drawer_dismiss_exhausted",
                source = "simple_drawer",
                attempt = epAttempt,
                streak = tracker.streak,
                noAction = tracker.noActionRounds,
            })
            return false
        end
    end
    return false
end

-- Random-account self-orientation state:
-- Safely brings ANY account (from World Map, Hero Hall, Mail, Exploration, Building Drawer, or Modal)
-- back to a clean City HUD before handing off to the functional skill's entry state.
function M.registerOrientState(rt, tracker, nextState, opts)
    opts = opts or {}
    local stateName = opts.stateName or "orient_to_city"
    local maxAttempts = tonumber(opts.maxAttempts) or 10
    local anchors = opts.anchors

    rt.state(stateName, function(r)
        if opts.yieldOnGuideSignals and anchors then
            local onTeamSetup = (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
                or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
            if (anchors.tutorial_hand_dl and r.exists("tutorial_hand_dl", { quiet = true }))
                or (anchors.tutorial_hand_dr and r.exists("tutorial_hand_dr", { quiet = true }))
                or (anchors.tutorial_hand_down and r.exists("tutorial_hand_down", { quiet = true }))
                or (anchors.tutorial_hand_ul and r.exists("tutorial_hand_ul", { quiet = true }))
                or (anchors.tutorial_hand_up and r.exists("tutorial_hand_up", { quiet = true }))
                or (anchors.tutorial_hand_ur and r.exists("tutorial_hand_ur", { quiet = true }))
                or (anchors.chapter_header_title and r.exists("chapter_header_title", { quiet = true }))
                or (not onTeamSetup and anchors.btn_build_bottom and r.exists("btn_build_bottom", { quiet = true }))
                or (not onTeamSetup and anchors.btn_build_bottom_v2 and r.exists("btn_build_bottom_v2", { quiet = true }))
                or (anchors.btn_survivor_assign_plus_green and r.exists("btn_survivor_assign_plus_green", { quiet = true }))
                or (not onTeamSetup and anchors.btn_upgrade_bottom and r.exists("btn_upgrade_bottom", { quiet = true })) then
                tracker.orientAttempts = 0
                tracker.resetStreak()
                r.trace("orient_ready", { mode = "guide_signal", target = nextState })
                return nextState
            end
        end

        if M.isInCity(r, anchors) then
            tracker.orientAttempts = 0
            tracker.inArenaFlow = false
            clearDismissGuards(tracker)
            tracker.resetStreak()
            r.trace("orient_ready", { mode = "city_hud", target = nextState })
            return nextState
        end

        if M.tryBackOrClose(r, tracker, { anchors = anchors, worldExitAnchor = opts.worldExitAnchor }) then
            tracker.orientAttempts = tracker.orientAttempts + 1
            return
        end

        tracker.orientAttempts = tracker.orientAttempts + 1
        if tracker.orientAttempts >= maxAttempts then
            local fallback = opts.fallbackState or nextState
            r.trace("orient_fallback", { attempts = tracker.orientAttempts, target = fallback })
            tracker.orientAttempts = 0
            return fallback
        end
    end)

    return stateName
end

return M
