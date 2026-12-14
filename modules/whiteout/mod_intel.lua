-- whiteout/mod_intel.lua
-- Reusable Lighthouse Intel (`灯塔情报`) automation module for Whiteout Survival (com.gof.global).
-- Enters World Map -> Lighthouse Intel (`情报`), claims completed Intel rewards (`✓`), and dispatches
-- free Intel missions (Survivor Rescue `营救`, Beast/March `攻击`/`出征`, Exploration Battle) using
-- regenerating stamina ONLY — strictly ZERO diamond stamina purchases or paid buttons!

local nav = require("whiteout.common_nav")

local M = {}

-- Wave 56.80 + Wave 56.83 + Wave 56.116 (Ops Wave 45, 48 & 81): Prioritize zero-march Adventure crossed-swords
-- (`gold_swords`, `blue_swords_v2`) alongside high-tier Gold/Purple/Blue pins, including clock-badge-immune v2 pins!
local SWORDS_PIN_ORDER = {
    "intel_pin_gold_swords",
    "intel_pin_blue_swords_v2",
    "intel_pin_blue_swords",
    "intel_pin_green_swords",
    "intel_pin_grey_swords",
}

local PIN_DISPATCH_ORDER = {
    "intel_pin_gold_skull",
    "intel_pin_gold_tent",
    "intel_pin_gold_swords",
    "intel_pin_blue_swords_v2",
    "intel_pin_blue_swords",
    "intel_pin_purple_skull",
    "intel_pin_purple_skull_v2",
    "intel_pin_purple_tent",
    "intel_pin_blue_tent",
    "intel_pin_green_tent",
    "intel_pin_grey_tent",
    "intel_pin_blue_skull",
    "intel_pin_blue_skull_16x9",
    "intel_pin_green_skull",
    "intel_pin_green_skull_16x9",
    "intel_pin_grey_skull",
    "intel_pin_green_swords",
    "intel_pin_grey_swords",
}

local DEFAULT_MARCH_CONFIRM_BLOCKED_SCHEDULE = { 240, 480, 720, 900 }
local DEFAULT_UNWINNABLE_SCHEDULE = { 1800, 3600, 7200 }
local MARCH_INFLIGHT_GRACE_SEC = 60
local MARCH_REPEAT_WINDOW_SEC = 1800
local MARCH_REPEAT_FAIL_THRESHOLD = 2
local PIN_COORD_TOLERANCE = 65
local PIN_BLACKLIST_MAX_ENTRIES = 8
local PIN_BLACKLIST_HISTORY_PAD_SEC = 7200

-- Wave 56.124 (Ops Wave 89 / mumu2:ISS-8f1c30ea): Universal locale-agnostic cross-slice march-pin
-- tracker & persisted pin blacklist (`rt.persist`, ZERO `_G.*`, ZERO locale branches).
-- Persists:
--   1. `intel_pin_blacklist`: compact `"x,y,untilTs,hits;..."` list (escalating 1800->3600->7200s TTL)
--      populated immediately when Layer 1 (`march_low_win_chance_red` / `march_uncertain_win_chance_white`)
--      skips an unwinnable boss OR when Layer 2 detects >=2 non-clearing cross-slice march dispatches.
--   2. `intel_march_pin_{x,y,ts,count,name}`: tracks consecutive dispatches to the same `(px, py)`
--      with a 60s in-flight grace window so normal in-flight marches are never misclassified as failures.
local pinGuard = {}

function pinGuard.coordsMatch(x1, y1, x2, y2)
    return type(x1) == "number" and type(y1) == "number"
        and type(x2) == "number" and type(y2) == "number"
        and x1 > 0 and y1 > 0 and x2 > 0 and y2 > 0
        and math.abs(x1 - x2) <= PIN_COORD_TOLERANCE
        and math.abs(y1 - y2) <= PIN_COORD_TOLERANCE
end

function pinGuard.parseBlacklist(raw, now)
    local out = {}
    if type(raw) ~= "string" or raw == "" then
        return out
    end
    for entry in string.gmatch(raw, "[^;]+") do
        local xs, ys, us, hs = string.match(entry, "^(%-?%d+),(%-?%d+),(%d+),(%d+)$")
        local x = tonumber(xs)
        local y = tonumber(ys)
        local untilTs = tonumber(us)
        local hits = tonumber(hs)
        if x and y and untilTs and hits and x > 0 and y > 0
            and now < (untilTs + PIN_BLACKLIST_HISTORY_PAD_SEC) then
            out[#out + 1] = { x = x, y = y, untilTs = untilTs, hits = hits }
        end
    end
    return out
end

function pinGuard.serializeBlacklist(entries)
    local parts = {}
    local startIdx = 1
    if #entries > PIN_BLACKLIST_MAX_ENTRIES then
        startIdx = #entries - PIN_BLACKLIST_MAX_ENTRIES + 1
    end
    for i = startIdx, #entries do
        local e = entries[i]
        parts[#parts + 1] = string.format("%d,%d,%d,%d",
            math.floor(e.x), math.floor(e.y), math.floor(e.untilTs), math.floor(e.hits))
    end
    return table.concat(parts, ";")
end

function pinGuard.saveBlacklist(r, entries)
    if #entries == 0 then
        nav.persistDelete(r, "intel_pin_blacklist")
    else
        nav.persistSet(r, "intel_pin_blacklist", pinGuard.serializeBlacklist(entries))
    end
end

function pinGuard.findActiveBlacklist(r, px, py, now)
    now = now or os.time()
    local entries = pinGuard.parseBlacklist(nav.persistGet(r, "intel_pin_blacklist"), now)
    for i = 1, #entries do
        local e = entries[i]
        if now < e.untilTs and pinGuard.coordsMatch(e.x, e.y, px, py) then
            return true, math.max(1, e.untilTs - now), e.hits
        end
    end
    return false, 0, 0
end

function pinGuard.addBlacklist(r, px, py, schedule, now)
    now = now or os.time()
    if type(px) ~= "number" or type(py) ~= "number" or px <= 0 or py <= 0 then
        return 0, 0
    end
    local sched = (type(schedule) == "table" and #schedule > 0) and schedule or DEFAULT_UNWINNABLE_SCHEDULE
    local entries = pinGuard.parseBlacklist(nav.persistGet(r, "intel_pin_blacklist"), now)
    local matched = nil
    for i = 1, #entries do
        if pinGuard.coordsMatch(entries[i].x, entries[i].y, px, py) then
            matched = entries[i]
            break
        end
    end
    local nextHits = (matched and matched.hits or 0) + 1
    local ttlSec = sched[math.min(nextHits, #sched)] or 1800
    local untilTs = now + ttlSec
    if matched then
        matched.x = math.floor(px)
        matched.y = math.floor(py)
        matched.untilTs = untilTs
        matched.hits = nextHits
    else
        entries[#entries + 1] = {
            x = math.floor(px),
            y = math.floor(py),
            untilTs = untilTs,
            hits = nextHits,
        }
    end
    pinGuard.saveBlacklist(r, entries)
    return ttlSec, nextHits
end

function pinGuard.removeBlacklistCoord(r, px, py, now)
    now = now or os.time()
    local raw = nav.persistGet(r, "intel_pin_blacklist")
    if type(raw) ~= "string" or raw == "" then
        return
    end
    local entries = pinGuard.parseBlacklist(raw, now)
    local kept = {}
    for i = 1, #entries do
        if not pinGuard.coordsMatch(entries[i].x, entries[i].y, px, py) then
            kept[#kept + 1] = entries[i]
        end
    end
    pinGuard.saveBlacklist(r, kept)
end

function pinGuard.readMarchPin(r)
    local mx = tonumber(nav.persistGet(r, "intel_march_pin_x"))
    local my = tonumber(nav.persistGet(r, "intel_march_pin_y"))
    local ts = tonumber(nav.persistGet(r, "intel_march_pin_ts"))
    local cnt = tonumber(nav.persistGet(r, "intel_march_pin_count")) or 0
    local name = nav.persistGet(r, "intel_march_pin_name")
    if mx and my and ts and mx > 0 and my > 0 and cnt > 0 then
        return { x = mx, y = my, ts = ts, count = cnt, name = type(name) == "string" and name or "" }
    end
    return nil
end

function pinGuard.clearMarchPin(r)
    nav.persistDelete(r, "intel_march_pin_x")
    nav.persistDelete(r, "intel_march_pin_y")
    nav.persistDelete(r, "intel_march_pin_ts")
    nav.persistDelete(r, "intel_march_pin_count")
    nav.persistDelete(r, "intel_march_pin_name")
end

function pinGuard.restoreMarchPin(r, snap)
    if type(snap) ~= "table" then
        pinGuard.clearMarchPin(r)
        return
    end
    nav.persistSet(r, "intel_march_pin_x", snap.x)
    nav.persistSet(r, "intel_march_pin_y", snap.y)
    nav.persistSet(r, "intel_march_pin_ts", snap.ts)
    nav.persistSet(r, "intel_march_pin_count", snap.count)
    if type(snap.name) == "string" and snap.name ~= "" then
        nav.persistSet(r, "intel_march_pin_name", snap.name)
    else
        nav.persistDelete(r, "intel_march_pin_name")
    end
end

function pinGuard.recordMarchDispatch(r, pinName, px, py, now)
    now = now or os.time()
    if type(px) ~= "number" or type(py) ~= "number" or px <= 0 or py <= 0 then
        return nil, 0
    end
    local prev = pinGuard.readMarchPin(r)
    local nextCount = 1
    if prev and pinGuard.coordsMatch(prev.x, prev.y, px, py) then
        local elapsed = now - prev.ts
        if elapsed >= 0 and elapsed <= MARCH_REPEAT_WINDOW_SEC then
            if elapsed >= MARCH_INFLIGHT_GRACE_SEC then
                nextCount = prev.count + 1
            else
                nextCount = prev.count
            end
        end
    end
    nav.persistSet(r, "intel_march_pin_x", math.floor(px))
    nav.persistSet(r, "intel_march_pin_y", math.floor(py))
    nav.persistSet(r, "intel_march_pin_ts", now)
    nav.persistSet(r, "intel_march_pin_count", nextCount)
    if type(pinName) == "string" and pinName ~= "" then
        nav.persistSet(r, "intel_march_pin_name", pinName)
    else
        nav.persistDelete(r, "intel_march_pin_name")
    end
    return prev, nextCount
end

function pinGuard.inspectBeforeOpen(r, pinName, px, py, schedule, now)
    now = now or os.time()
    local blActive, blRem, blHits = pinGuard.findActiveBlacklist(r, px, py, now)
    if blActive then
        return "blacklisted", { remainingSec = blRem, streak = blHits }
    end
    local prev = pinGuard.readMarchPin(r)
    if prev and pinGuard.coordsMatch(prev.x, prev.y, px, py) then
        local elapsed = now - prev.ts
        if elapsed >= 0 and elapsed < MARCH_INFLIGHT_GRACE_SEC then
            return "inflight", {
                elapsedSec = elapsed,
                graceSec = MARCH_INFLIGHT_GRACE_SEC,
                dispatchCount = prev.count,
            }
        elseif elapsed >= MARCH_INFLIGHT_GRACE_SEC and elapsed <= MARCH_REPEAT_WINDOW_SEC
            and prev.count >= MARCH_REPEAT_FAIL_THRESHOLD then
            local ttlSec, hits = pinGuard.addBlacklist(r, px, py, schedule, now)
            pinGuard.clearMarchPin(r)
            return "repeat_blacklist", {
                dispatchCount = prev.count,
                elapsedSec = elapsed,
                cooldownSec = ttlSec,
                streak = hits,
            }
        end
    end
    return "allow", nil
end

local function readMarchQueueFullCooldownSec(r, opts)
    opts = opts or {}
    local minFullSec = 480
    local explicit = tonumber(opts.marchQueueFullCooldownSec)
    if explicit and explicit > 0 then
        minFullSec = math.max(minFullSec, math.floor(explicit))
    end
    if r and type(r.getModulePolicy) == "function" then
        local mp = r.getModulePolicy("world_gather")
        if type(mp) == "table" and tonumber(mp.cooldownSec) and tonumber(mp.cooldownSec) > 0 then
            minFullSec = math.max(minFullSec, math.floor(tonumber(mp.cooldownSec)))
        end
    end
    return minFullSec
end

local function isMarchQueueFullCooling(r)
    local untilTs = tonumber(nav.persistGet(r, "march_queue_full_until_ts"))
    if type(untilTs) == "number" then
        if os.time() < untilTs then
            return true, math.max(1, untilTs - os.time())
        end
        nav.persistDelete(r, "march_queue_full_until_ts")
    end
    return false, 0
end

function M.registerFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "intel"
    local nextState = opts.nextState
    local summary = opts.summary
    local onEmptyVisit = opts.onEmptyVisit
    local onQueueFull = opts.onQueueFull
    local onFinish = opts.onFinish
    local shouldYieldForSliceBudget = opts.shouldYieldForSliceBudget
    local marchConfirmSchedule = (type(opts.marchConfirmBlockedSchedule) == "table" and #opts.marchConfirmBlockedSchedule > 0)
        and opts.marchConfirmBlockedSchedule
        or DEFAULT_MARCH_CONFIRM_BLOCKED_SCHEDULE
    local unwinnableSchedule = (type(opts.unwinnableSchedule) == "table" and #opts.unwinnableSchedule > 0)
        and opts.unwinnableSchedule
        or DEFAULT_UNWINNABLE_SCHEDULE
    local maxTasks = tonumber(opts.maxTasks) or 6
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sMap = prefix .. "_map"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local st = {
        enterTicks = 0,
        worldNoBtnTicks = 0,
        mapMissTicks = 0,
        actTicks = 0,
        combatWait = 0,
        quickDeployed = false,
        tasksDone = 0,
        claimed = 0,
        dispatched = 0,
        exitTicks = 0,
        staminaLow = false,
        marchQueueFull = false,
        marchDeployBlocked = false,
        marchDeployBlockedCooldownSec = 0,
        marchDeployBlockedStreak = 0,
        queueFullCooldownSec = 0,
        skipCoords = {},
        lastPinX = -1,
        lastPinY = -1,
        lastPinName = nil,
        inflightPinSkipped = 0,
        prevMarchPinSnap = nil,
        hasMarchPinSnap = false,
        attempts = 0,
        worldSwitches = 0,
        worldTapWaitTicks = 0,
        worldBtnMissTicks = 0,
        intelOpenSettleTicks = 0,
        pinOpenSettleTicks = 0,
        awaitingWorldCard = false,
        postGotoViewWaitTicks = 0,
        exitReason = nil,
        tutorialHandUnblocks = 0,
        fromTutorialHand = false,
        intelReopenTries = 0,
        worldExitTries = 0,
        awaitingCityReturn = false,
        cityReturnSettleTicks = 0,
        headerFallbackStep = 0,
        allPinsCleared = false,
        featureAbsent = false,
        lastDispatchRound = -99,
        lastDispatchType = nil,
        noCardBounces = 0,
        doneCommitted = false,
        committedReason = nil,
        lastWorldSwitchInterruptRound = 0,
        interruptRetries = 0,
        reachedWorld = false,
        gotoViewTappedOnce = false,
        gotoViewSettleTicks = 0,
        awaitingMarchDeploy = false,
        postAttackWaitTicks = 0,
        silentAttackDropCount = 0,
        preferSwordsOnly = false,
        pendingConfirmPinSkip = nil,
        confirmPinSkipCount = 0,
        confirmPinSkipBackTries = 0,
        confirmPinSkipReopenTries = 0,
        suppressWorldCardReentry = false,
        worldCardDismissReopenTries = 0,
        unwinnableSkipped = 0,
        pendingUnwinnablePinSkip = false,
        unwinnableBackTries = 0,
        unwinnableReopenTries = 0,
        onlyUnwinnablePins = false,
        unwinnableCooldownSec = 0,
        unwinnableStreak = 0,
    }

    local function resetFlow()
        st.enterTicks = 0
        st.worldNoBtnTicks = 0
        st.mapMissTicks = 0
        st.actTicks = 0
        st.combatWait = 0
        st.quickDeployed = false
        st.tasksDone = 0
        st.claimed = 0
        st.dispatched = 0
        st.exitTicks = 0
        st.staminaLow = false
        st.marchQueueFull = false
        st.marchDeployBlocked = false
        st.marchDeployBlockedCooldownSec = 0
        st.marchDeployBlockedStreak = 0
        st.queueFullCooldownSec = 0
        st.skipCoords = {}
        st.lastPinX = -1
        st.lastPinY = -1
        st.lastPinName = nil
        st.inflightPinSkipped = 0
        st.prevMarchPinSnap = nil
        st.hasMarchPinSnap = false
        st.attempts = 0
        st.worldSwitches = 0
        st.worldTapWaitTicks = 0
        st.worldBtnMissTicks = 0
        st.intelOpenSettleTicks = 0
        st.pinOpenSettleTicks = 0
        st.awaitingWorldCard = false
        st.postGotoViewWaitTicks = 0
        st.exitReason = nil
        st.tutorialHandUnblocks = 0
        st.fromTutorialHand = false
        st.intelReopenTries = 0
        st.worldExitTries = 0
        st.awaitingCityReturn = false
        st.cityReturnSettleTicks = 0
        st.headerFallbackStep = 0
        st.allPinsCleared = false
        st.featureAbsent = false
        st.lastDispatchRound = -99
        st.lastDispatchType = nil
        st.noCardBounces = 0
        st.doneCommitted = false
        st.committedReason = nil
        st.lastWorldSwitchInterruptRound = 0
        st.interruptRetries = 0
        st.reachedWorld = false
        st.gotoViewTappedOnce = false
        st.gotoViewSettleTicks = 0
        st.awaitingMarchDeploy = false
        st.postAttackWaitTicks = 0
        st.silentAttackDropCount = 0
        st.preferSwordsOnly = false
        st.pendingConfirmPinSkip = nil
        st.confirmPinSkipCount = 0
        st.confirmPinSkipBackTries = 0
        st.confirmPinSkipReopenTries = 0
        st.suppressWorldCardReentry = false
        st.worldCardDismissReopenTries = 0
        st.unwinnableSkipped = 0
        st.pendingUnwinnablePinSkip = false
        st.unwinnableBackTries = 0
        st.unwinnableReopenTries = 0
        st.onlyUnwinnablePins = false
        st.unwinnableCooldownSec = 0
        st.unwinnableStreak = 0
        tracker.inWildernessEntry = false
        tracker.wildernessModalJustClosed = false
        tracker.marchDeployConfirmDismisses = 0
        tracker.lastMarchConfirmAnchor = nil
    end

    local function isSkippedPin(px, py)
        for i = 1, #st.skipCoords do
            local c = st.skipCoords[i]
            if math.abs(c[1] - px) <= 65 and math.abs(c[2] - py) <= 65 then
                return true
            end
        end
        return false
    end

    -- Wave 56.96 (Ops Wave 61 / mumu1_20261209_120105_f935): Wave 53 pre-exit commit helper so a verified
    -- 0-pin cleared Intel map commits cooldowns & canonical `intel_done` (`reason="intel_all_claimed"`, NEVER faking
    -- `staminaLow`) BEFORE entering `loop_intel_exit`, while deduping cleanly so `finishFlow` never double-emits!
    local function commitIntelDoneOnce(r, reason)
        if st.doneCommitted then
            return st.committedReason or reason or "intel_complete"
        end
        local unlockedProof = st.reachedWorld == true
            or tracker.wildernessUnlockedConfirmed == true
            or (st.claimed or 0) > 0
            or (st.dispatched or 0) > 0
        local wLockUntil = (not unlockedProof) and tonumber(nav.persistGet(r, "wilderness_locked_until_ts")) or nil
        local isWildernessLocked = (not unlockedProof) and (
            reason == "wilderness_locked"
            or st.exitReason == "wilderness_locked"
            or tracker.wildernessLocked == true
            or (type(wLockUntil) == "number" and os.time() < wLockUntil)
        )
        local effectiveExitReason = (st.exitReason == "wilderness_locked" and unlockedProof) and nil or st.exitReason
        local effectiveReason = (reason == "wilderness_locked" and unlockedProof) and nil or reason
        local finalReason = (st.claimed == 0 and st.dispatched == 0 and isWildernessLocked and "wilderness_locked")
            or (st.staminaLow and "stamina_low")
            or effectiveExitReason
            or (st.claimed == 0 and st.dispatched == 0 and st.allPinsCleared
                and (effectiveReason == nil or effectiveReason == "intel_complete") and "intel_all_claimed")
            or effectiveReason
            or "intel_complete"
        local isWorldSwitchBusy = (finalReason == "world_switch_busy")
        local isMarchInflightWait = (finalReason == "intel_march_inflight_wait")
        local wasEmpty = (st.claimed == 0 and st.dispatched == 0
            and not isWildernessLocked
            and not isWorldSwitchBusy
            and not isMarchInflightWait
            and not st.staminaLow
            and not st.marchQueueFull
            and not st.marchDeployBlocked
            and not st.onlyUnwinnablePins)
        local hasMorePotential = (st.tasksDone >= maxTasks
            and not st.allPinsCleared
            and not st.staminaLow
            and not st.marchQueueFull
            and not st.marchDeployBlocked
            and not st.onlyUnwinnablePins
            and not isWildernessLocked
            and not isWorldSwitchBusy
            and not isMarchInflightWait)
        local cleanWithoutConfirmBlock = (not st.marchDeployBlocked)
            and (st.allPinsCleared or st.staminaLow or hasMorePotential
                or (not st.marchQueueFull and not isWildernessLocked and not isWorldSwitchBusy
                    and not isMarchInflightWait
                    and (st.claimed > 0 or st.dispatched > 0)))
        if cleanWithoutConfirmBlock then
            nav.persistDelete(r, "intel_march_confirm_blocked_streak")
        end
        if (not st.onlyUnwinnablePins) and (st.unwinnableSkipped or 0) == 0
            and (st.claimed > 0 or st.dispatched > 0) then
            nav.persistDelete(r, "intel_unwinnable_streak")
            nav.persistDelete(r, "intel_unwinnable_until_ts")
        end
        local finishMeta = {
            claimed = st.claimed,
            dispatched = st.dispatched,
            staminaLow = st.staminaLow,
            marchQueueFull = st.marchQueueFull,
            marchDeployBlocked = st.marchDeployBlocked,
            marchDeployBlockedCooldownSec = st.marchDeployBlockedCooldownSec,
            marchDeployBlockedStreak = st.marchDeployBlockedStreak,
            onlyUnwinnablePins = st.onlyUnwinnablePins,
            unwinnableSkipped = st.unwinnableSkipped,
            unwinnableCooldownSec = st.unwinnableCooldownSec,
            unwinnableStreak = st.unwinnableStreak,
            allPinsCleared = st.allPinsCleared,
            featureAbsent = st.featureAbsent,
            hasMorePotential = hasMorePotential,
            cooldownSec = st.onlyUnwinnablePins and st.unwinnableCooldownSec
                or (st.marchDeployBlocked and st.marchDeployBlockedCooldownSec or st.queueFullCooldownSec),
        }
        st.doneCommitted = true
        st.committedReason = finalReason
        r.trace("intel_done", {
            reason = finalReason,
            claimed = st.claimed,
            dispatched = st.dispatched,
            staminaLow = st.staminaLow,
            marchQueueFull = st.marchQueueFull,
            marchDeployBlocked = st.marchDeployBlocked,
            onlyUnwinnablePins = st.onlyUnwinnablePins,
            unwinnableSkipped = st.unwinnableSkipped,
            allPinsCleared = st.allPinsCleared,
            hasMorePotential = hasMorePotential,
        })
        if wasEmpty and type(onEmptyVisit) == "function" then
            onEmptyVisit(r, finalReason)
        end
        if type(onFinish) == "function" then
            onFinish(r, finalReason, finishMeta)
        end
        return finalReason
    end

    local function finishFlow(r, reason)
        local alreadyCommitted = st.doneCommitted == true
        local finalReason = commitIntelDoneOnce(r, reason)
        if alreadyCommitted and reason == "intel_exit_blocked" then
            finalReason = reason
            if type(onFinish) == "function" then
                onFinish(r, finalReason, {
                    claimed = st.claimed,
                    dispatched = st.dispatched,
                    staminaLow = st.staminaLow,
                    marchQueueFull = st.marchQueueFull,
                    marchDeployBlocked = st.marchDeployBlocked,
                    marchDeployBlockedCooldownSec = st.marchDeployBlockedCooldownSec,
                    marchDeployBlockedStreak = st.marchDeployBlockedStreak,
                    onlyUnwinnablePins = st.onlyUnwinnablePins,
                    unwinnableSkipped = st.unwinnableSkipped,
                    unwinnableCooldownSec = st.unwinnableCooldownSec,
                    unwinnableStreak = st.unwinnableStreak,
                    allPinsCleared = st.allPinsCleared,
                    featureAbsent = st.featureAbsent,
                    hasMorePotential = false,
                    cooldownSec = st.onlyUnwinnablePins and st.unwinnableCooldownSec
                        or (st.marchDeployBlocked and st.marchDeployBlockedCooldownSec or st.queueFullCooldownSec),
                })
            end
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then
            return nextState
        end
        r.succeed(finalReason or "intel_complete")
    end

    local function hasActiveTaskUi(r)
        local confirmModalVisible = anchors.modal_exit_game_cancel_orange
            and r.exists("modal_exit_game_cancel_orange", { quiet = true })
        local keys = {
            "btn_intel_goto_view_blue",
            "btn_intel_goto_view_blue_720p",
            "modal_intel_card_header_720p",
            "btn_intel_rescue_green",
            "btn_intel_rescue_green_720p",
            "btn_intel_explore_blue",
            "btn_world_beast_attack_orange",
            "world_beast_card_cta",
            "btn_world_march_deploy_blue",
            "btn_explore_fight_start",
            "btn_explore_quick_deploy",
            "btn_explore_return_city",
        }
        for i = 1, #keys do
            local k = keys[i]
            if not (confirmModalVisible and (k == "btn_world_beast_attack_orange" or k == "world_beast_card_cta"))
                and anchors[k] and r.exists(k, { quiet = true }) then
                return true
            end
        end
        return false
    end

    local function getCurrentRound(r)
        return (r and tonumber(r._round)) or (tracker and tracker.totalRounds) or 0
    end

    local function rollbackUnconfirmedDispatch(r, maxRoundLag)
        local curRound = getCurrentRound(r)
        local lagLimit = tonumber(maxRoundLag) or 2
        if st.lastDispatchType == nil or (curRound - (st.lastDispatchRound or -99)) > lagLimit then
            return false
        end
        if st.dispatched > 0 then
            st.dispatched = st.dispatched - 1
        end
        if st.tasksDone > 0 then
            st.tasksDone = st.tasksDone - 1
        end
        if summary then
            if (summary.intelDispatched or 0) > 0 then
                summary.intelDispatched = summary.intelDispatched - 1
            end
            if st.lastDispatchType == "march" and (summary.worldMarchesSent or 0) > 0 then
                summary.worldMarchesSent = summary.worldMarchesSent - 1
            end
        end
        if st.lastDispatchType == "march" and st.hasMarchPinSnap then
            pinGuard.restoreMarchPin(r, st.prevMarchPinSnap)
            st.prevMarchPinSnap = nil
            st.hasMarchPinSnap = false
        end
        st.lastDispatchRound = -99
        st.lastDispatchType = nil
        return true
    end

    local function commitConfirmBlocked(r, info)
        info = info or st.pendingConfirmPinSkip or {}
        st.pendingConfirmPinSkip = nil
        local prevStreak = tonumber(nav.persistGet(r, "intel_march_confirm_blocked_streak")) or 0
        local nextStreak = prevStreak + 1
        nav.persistSet(r, "intel_march_confirm_blocked_streak", nextStreak)
        local cdSec = marchConfirmSchedule[math.min(nextStreak, #marchConfirmSchedule)] or 240
        st.marchDeployBlocked = true
        st.exitReason = "march_deploy_confirm_blocked"
        st.marchDeployBlockedCooldownSec = cdSec
        st.marchDeployBlockedStreak = nextStreak
        nav.persistSet(r, "intel_march_confirm_blocked_until_ts", os.time() + cdSec)
        r.trace("intel_march_deploy_confirm_blocked", {
            rolledBack = info.rolledBack == true,
            dispatched = st.dispatched,
            claimed = st.claimed,
            cooldownSec = cdSec,
            streak = nextStreak,
            triggerAnchor = info.triggerAnchor or "btn_world_march_deploy_blue",
            directDismiss = info.directDismiss == true,
        })
    end

    -- Wave 56.118 (Ops Wave 83 / mumu2:ISS-8023b03c): Commit escalating unwinnable-only Intel lock
    -- (`1800 -> 3600 -> 7200s`) AND unlock `world_gather` (`intel_cleared_until_ts`) BEFORE `sExit` so an
    -- over-level Intel boss (`本次出征胜算较低`) NEVER causes a suicide-march or cross-slice macro loop!
    local function commitUnwinnableOnly(r)
        st.pendingUnwinnablePinSkip = false
        local prevStreak = tonumber(nav.persistGet(r, "intel_unwinnable_streak")) or 0
        local nextStreak = prevStreak + 1
        nav.persistSet(r, "intel_unwinnable_streak", nextStreak)
        local cdSec = unwinnableSchedule[math.min(nextStreak, #unwinnableSchedule)] or 1800
        local untilTs = os.time() + cdSec
        st.onlyUnwinnablePins = true
        st.exitReason = "intel_only_unwinnable_pins"
        st.unwinnableCooldownSec = cdSec
        st.unwinnableStreak = nextStreak
        nav.persistSet(r, "intel_unwinnable_until_ts", untilTs)
        local curCleared = tonumber(nav.persistGet(r, "intel_cleared_until_ts")) or 0
        if untilTs > curCleared then
            nav.persistSet(r, "intel_cleared_until_ts", untilTs)
        end
        r.trace("intel_only_unwinnable_pins", {
            skipped = st.unwinnableSkipped or 0,
            claimed = st.claimed,
            dispatched = st.dispatched,
            cooldownSec = cdSec,
            streak = nextStreak,
        })
        r.trace("intel_stamina_tasks_cleared", {
            reason = "only_unwinnable_pins",
            claimed = st.claimed,
            dispatched = st.dispatched,
            clearedTtlSec = cdSec,
        })
        commitIntelDoneOnce(r, "intel_only_unwinnable_pins")
    end

    -- Wave 56.83 (Ops Wave 48 / ISS-2831f785): Shared zero-diamond stamina & march-queue-full modal guard
    -- called at the TOP of `sMap`, `sAct`, AND `sExit` (before `nav.tryBackOrClose` in `sExit`) so a
    -- `modal_get_more_header` ("获取更多体力", e.g. 2 stamina < 12) or `modal_march_queue_full_header`
    -- triggered immediately after tapping `btn_intel_rescue_green`/`btn_world_march_deploy_blue` rolls back
    -- the unconfirmed dispatch, persists `intel_stamina_low_until_ts` + `intel_cleared_until_ts` (1800s),
    -- safely closes the modal (0 spend!), and exits in 1 shot!
    local function handleStaminaOrQueueFullModal(r, fromExit)
        -- Wave 56.98 + Wave 56.101 + Wave 56.112 + Wave 56.116 (Ops Wave 81 / mumu2:ISS-1e6f5d4b):
        -- If `btn_world_march_deploy_blue` popped an UNRECOGNIZED 2-button confirmation dialog (`modal_exit_game_cancel_orange`,
        -- where the zero-spend troop-ratio blue `出征` anchor did NOT match), global interrupt (or belt-and-suspenders direct
        -- dismiss) cancelled it via LEFT orange `取消` (STRICTLY NEVER tapping an unverified right button!). Roll back phantom
        -- dispatch, blacklist `(lastPinX, lastPinY)`, and allow 1 bounded pin-skip reopen to try remaining non-blocked pins
        -- (completed `✓` / Adventure swords / Rescue tents) before committing `march_deploy_confirm_blocked`!
        local confirmModalDirect = (not st.marchDeployBlocked)
            and st.lastDispatchType == "march"
            and (getCurrentRound(r) - (st.lastDispatchRound or -99)) <= 4
            and anchors.modal_exit_game_cancel_orange
            and r.exists("modal_exit_game_cancel_orange", { quiet = true })
        if ((tracker.marchDeployConfirmDismisses or 0) >= 1 or confirmModalDirect) and not st.marchDeployBlocked then
            local triggerAnchor = tracker.lastMarchConfirmAnchor or "btn_world_march_deploy_blue"
            if confirmModalDirect and (tracker.marchDeployConfirmDismisses or 0) < 1 then
                if r.tapAnchor("modal_exit_game_cancel_orange", { quiet = true, afterMs = delay + 900 }) then
                    tracker._exitDialogSettleRound = tracker.totalRounds or 0
                    r.trace("recovery", {
                        reason = "dismiss_march_deploy_confirm_direct",
                        triggerAnchor = triggerAnchor,
                    })
                end
            end
            tracker.marchDeployConfirmDismisses = 0
            tracker.lastMarchConfirmAnchor = nil
            local rolledBack = rollbackUnconfirmedDispatch(r, 4)
            if st.lastPinX > 0 then
                st.skipCoords[#st.skipCoords + 1] = { st.lastPinX, st.lastPinY }
                st.lastPinX = -1
                st.lastPinY = -1
            end
            local info = {
                rolledBack = rolledBack,
                triggerAnchor = triggerAnchor,
                directDismiss = confirmModalDirect == true,
            }
            if (not fromExit) and (not confirmModalDirect)
                and (st.confirmPinSkipCount or 0) < 1
                and st.tasksDone < maxTasks then
                st.confirmPinSkipCount = (st.confirmPinSkipCount or 0) + 1
                st.confirmPinSkipBackTries = 0
                st.confirmPinSkipReopenTries = 0
                st.pendingConfirmPinSkip = info
                r.trace("intel_confirm_pin_skipped", {
                    rolledBack = rolledBack,
                    skipCount = #st.skipCoords,
                    triggerAnchor = triggerAnchor,
                })
                return false
            end
            commitConfirmBlocked(r, info)
            return true
        end
        local queueFullModalVisible = anchors.modal_march_queue_full_header
            and r.exists("modal_march_queue_full_header", { quiet = true })
        if tracker.marchQueueFull or (queueFullModalVisible and not st.marchQueueFull) then
            if queueFullModalVisible then
                nav.tryBackOrClose(r, tracker, { anchors = anchors })
            end
            tracker.marchQueueFull = false
            local rolledBack = rollbackUnconfirmedDispatch(r)
            local fullSec = readMarchQueueFullCooldownSec(r, opts)
            local queueFullStreak = nil
            if type(onQueueFull) == "function" then
                local escalatedSec, escalatedStreak = onQueueFull(r, fullSec, "march_queue_full")
                if tonumber(escalatedSec) and tonumber(escalatedSec) > 0 then
                    fullSec = math.max(fullSec, math.floor(tonumber(escalatedSec)))
                end
                if tonumber(escalatedStreak) and tonumber(escalatedStreak) > 0 then
                    queueFullStreak = math.floor(tonumber(escalatedStreak))
                end
            end
            local targetUntil = os.time() + fullSec
            local prevUntil = tonumber(nav.persistGet(r, "march_queue_full_until_ts")) or 0
            if targetUntil > prevUntil then
                nav.persistSet(r, "march_queue_full_until_ts", targetUntil)
            end
            st.marchQueueFull = true
            st.exitReason = "march_queue_full"
            st.queueFullCooldownSec = fullSec
            r.trace("intel_march_queue_full_exit", {
                cooldownSec = fullSec,
                streak = queueFullStreak,
                rolledBack = rolledBack,
            })
            return true
        end
        local staminaModalVisible = (anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }))
            or (not nav.isOnCityOrWorldHud(r, anchors)
                and anchors.modal_shortage_close_x and r.exists("modal_shortage_close_x", { quiet = true }))
        if staminaModalVisible and not st.staminaLow then
            local rolledBack = rollbackUnconfirmedDispatch(r)
            st.staminaLow = true
            st.exitReason = "stamina_low"
            local staminaRegenSec = 1800
            nav.persistSet(r, "intel_stamina_low_until_ts", os.time() + staminaRegenSec)
            nav.persistSet(r, "intel_cleared_until_ts", os.time() + staminaRegenSec)
            nav.tryBackOrClose(r, tracker, { anchors = anchors })
            r.trace("intel_stamina_guard_abort", {
                staminaRegenSec = staminaRegenSec,
                rolledBack = rolledBack,
            })
            r.trace("intel_stamina_tasks_cleared", {
                reason = "stamina_depleted",
                claimed = st.claimed,
                dispatched = st.dispatched,
                clearedTtlSec = staminaRegenSec,
                rolledBack = rolledBack,
            })
            return true
        end
        return false
    end

    rt.state(sEnter, function(r)
        local wLockUntil = (not tracker.wildernessUnlockedConfirmed)
            and tonumber(nav.persistGet(r, "wilderness_locked_until_ts")) or nil
        local wildernessLocked = (not tracker.wildernessUnlockedConfirmed) and (
            tracker.wildernessLocked == true
            or (type(wLockUntil) == "number" and os.time() < wLockUntil)
        )
        if wildernessLocked then
            tracker.inWildernessEntry = false
            if nav.isInCity(r, anchors) then
                return finishFlow(r, "wilderness_locked")
            end
            st.exitTicks = 0
            return sExit
        end
        if st.staminaLow or st.marchQueueFull or st.marchDeployBlocked or st.onlyUnwinnablePins or st.tasksDone >= maxTasks then
            st.exitTicks = 0
            return sExit
        end

        -- Already on Intel map
        if nav.isIntelScreen(r, anchors) then
            nav.confirmWildernessUnlocked(r, tracker)
            st.reachedWorld = true
            tracker.inWildernessEntry = false
            tracker.lastWorldSwitchTs = nil
            st.enterTicks = 0
            st.mapMissTicks = 0
            return sMap
        end

        -- Already inside an Intel detail modal / rescue card / battle / march deploy
        if hasActiveTaskUi(r) then
            nav.confirmWildernessUnlocked(r, tracker)
            st.reachedWorld = true
            tracker.inWildernessEntry = false
            tracker.lastWorldSwitchTs = nil
            st.enterTicks = 0
            st.actTicks = 0
            return sAct
        end

        -- On World Map -> tap Lighthouse Intel icon (`情报`)
        -- Wave 56.34 (ISS-d960dcbe / 9904 r05): Strictly require World Map (`hud_city_btn` visible and NOT on City HUD)
        -- so `hud_world_btn_intel` can never false-hit right-edge City HUD icons (`(691, 984)`)!
        if not nav.isInCity(r, anchors)
            and anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }) then
            nav.confirmWildernessUnlocked(r, tracker)
            st.reachedWorld = true
            if anchors.hud_world_btn_intel and r.tapAnchor("hud_world_btn_intel", { quiet = true, afterMs = delay + 950 }) then
                tracker.inWildernessEntry = false
                tracker.lastWorldSwitchTs = nil
                st.enterTicks = 0
                st.mapMissTicks = 0
                st.intelOpenSettleTicks = 0
                r.trace("intel_open_from_world", {})
                return sMap
            end
        end

        -- On City HUD -> switch to World Map first (Wave 56.96 / mumu2_20261209_122833_2843: raise base cap to 3 AND
        -- refund a swallowed attempt whenever a global modal interrupt like `dismiss_milestone_cash_pack` fired between ticks!)
        if nav.isInCity(r, anchors) and anchors.hud_world_btn then
            local curInterruptRound = tonumber(tracker.lastInterruptActionRound) or 0
            if st.worldSwitches >= 1 and curInterruptRound > (st.lastWorldSwitchInterruptRound or 0)
                and (st.interruptRetries or 0) < 2 then
                st.interruptRetries = (st.interruptRetries or 0) + 1
                st.worldSwitches = math.max(0, st.worldSwitches - 1)
                st.lastWorldSwitchInterruptRound = curInterruptRound
                st.worldTapWaitTicks = 2
                r.trace("intel_world_switch_interrupt_retry", {
                    interruptRound = curInterruptRound,
                    retries = st.interruptRetries,
                    worldSwitches = st.worldSwitches,
                })
            end
            -- Wave 56.22 (ISS-3baadf30): Wait up to 2 settle ticks on slow 720p emulators after tapping `hud_world_btn`
            -- so late-rendering Wilderness Explore locked modals are caught inside `sEnter` with `inWildernessEntry=true`.
            if st.worldSwitches >= 1 and st.worldTapWaitTicks < 2 then
                st.worldTapWaitTicks = st.worldTapWaitTicks + 1
                r.heartbeat("intel_world_tap_settle")
                r.sleep(650)
                return
            end
            if st.worldSwitches < 3
                and r.tapAnchor("hud_world_btn", { quiet = true, afterMs = delay + 1450 }) then
                tracker.inWildernessEntry = true
                tracker.lastWorldSwitchTs = os.time()
                st.lastWorldSwitchInterruptRound = tonumber(tracker.lastInterruptActionRound) or 0
                st.worldSwitches = st.worldSwitches + 1
                st.worldTapWaitTicks = 0
                st.worldBtnMissTicks = 0
                st.enterTicks = 0
                r.trace("intel_switch_to_world", { attempt = st.worldSwitches })
                return
            end
            -- Wave 56.99 (Ops Wave 64 / mumu2_20261209_160010_ea8a): Match `mod_gather.lua` parity!
            -- Absorb up to 2 transient 720p blizzard/animation misses on `hud_world_btn` before exiting;
            -- if retries still fail while `st.worldSwitches == 0`, classify cleanly as `world_switch_busy`
            -- (NEVER bogus `intel_complete`, preventing 1500s `intel_empty_visit_backoff`!).
            if st.worldSwitches < 3 and st.worldBtnMissTicks < 2 then
                st.worldBtnMissTicks = st.worldBtnMissTicks + 1
                r.heartbeat("intel_world_btn_retry")
                r.sleep(450)
                return
            end
            tracker.inWildernessEntry = false
            if st.worldSwitches == 0 then
                st.exitReason = "world_switch_busy"
            end
            st.exitTicks = 0
            return sExit
        end

        st.enterTicks = st.enterTicks + 1
        -- On World Map but Lighthouse Intel icon absent -> wait 2 World Map ticks (separate from cloud-wipe enterTicks!)
        if anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }) then
            nav.confirmWildernessUnlocked(r, tracker)
            st.reachedWorld = true
            tracker.inWildernessEntry = false
            tracker.lastWorldSwitchTs = nil
            st.worldNoBtnTicks = st.worldNoBtnTicks + 1
            if st.worldNoBtnTicks >= 2 then
                st.featureAbsent = true
                nav.persistSet(r, "intel_cleared_until_ts", os.time() + 3600)
                if summary and type(summary.skippedFeatures) == "table" then
                    summary.skippedFeatures[#summary.skippedFeatures + 1] = "lighthouse_intel"
                end
                r.trace("feature_skipped", { feature = "lighthouse_intel", reason = "locked_or_absent" })
                st.exitTicks = 0
                return sExit
            end
            r.sleep(350)
            return
        end

        local inWorldEntryNow = (st.worldSwitches >= 1) and (not st.reachedWorld) and (not tracker.wildernessUnlockedConfirmed)
        if nav.tryBackOrClose(r, tracker, { anchors = anchors, inWorldEntry = inWorldEntryNow }) then
            if tracker.wildernessModalJustClosed or tracker.wildernessLocked then
                tracker.wildernessModalJustClosed = false
                tracker.inWildernessEntry = false
                if (not st.reachedWorld) and (not tracker.wildernessUnlockedConfirmed)
                    and (st.claimed or 0) == 0 and (st.dispatched or 0) == 0 then
                    st.exitReason = "wilderness_locked"
                    st.exitTicks = 0
                    return sExit
                end
            end
            return
        end

        local maxEnterTicks = st.worldSwitches >= 1 and 10 or 5
        if st.enterTicks >= maxEnterTicks then
            tracker.inWildernessEntry = false
            st.exitTicks = 0
            return sExit
        end
        if st.worldSwitches >= 1 then
            if st.enterTicks == 3 or st.enterTicks == 6 then
                r.heartbeat("intel_world_transition")
            end
            r.sleep(450)
        end
    end)

    rt.state(sMap, function(r)
        if handleStaminaOrQueueFullModal(r) then
            st.exitTicks = 0
            return sExit
        end
        if st.staminaLow or st.marchQueueFull or st.marchDeployBlocked or st.onlyUnwinnablePins or st.tasksDone >= maxTasks or st.attempts >= (maxTasks * 2 + 2) then
            st.exitTicks = 0
            return sExit
        end
        -- Wave 56.108 + Wave 56.118 (Ops Wave 73 & 83 / mumu2:ISS-8023b03c): After >= 1 pin is dispatched/claimed/skipped,
        -- yield cleanly to `sExit` BEFORE reopening Intel Map for pin #2 when slice budget / device pace is nearly
        -- exhausted, AND pre-commit `intel_done` BEFORE `sExit` so slow 720p cloud-wipe cutoffs can never drop cooldowns!
        if (st.dispatched > 0 or st.claimed > 0 or (st.unwinnableSkipped or 0) > 0 or (st.noCardBounces or 0) > 0)
            and type(shouldYieldForSliceBudget) == "function"
            and shouldYieldForSliceBudget(r) then
            r.trace("intel_slice_budget_yield", {
                phase = "map",
                dispatched = st.dispatched,
                claimed = st.claimed,
                unwinnableSkipped = st.unwinnableSkipped or 0,
            })
            if st.claimed == 0 and st.dispatched == 0 and (st.unwinnableSkipped or 0) > 0
                and not st.pendingUnwinnablePinSkip then
                commitUnwinnableOnly(r)
            else
                st.exitReason = "intel_slice_budget_yield"
                commitIntelDoneOnce(r, "intel_slice_budget_yield")
            end
            st.pendingUnwinnablePinSkip = false
            st.exitTicks = 0
            return sExit
        end

        -- Wave 56.116 (Ops Wave 81): After blacklisting a confirm-blocked pin, back out of March Deploy (`<`) ->
        -- World Map -> reopen Intel Map (`hud_world_btn_intel`) to try remaining non-blocked pins (or commit
        -- `march_deploy_confirm_blocked` immediately if `hud_world_btn_intel` is unavailable).
        if st.pendingConfirmPinSkip and not nav.isIntelScreen(r, anchors) then
            if anchors.hud_world_btn_intel and r.exists("hud_world_btn_intel", { quiet = true }) then
                if (st.confirmPinSkipReopenTries or 0) < 1 then
                    st.confirmPinSkipReopenTries = (st.confirmPinSkipReopenTries or 0) + 1
                    st.intelOpenSettleTicks = 0
                    r.tapAnchor("hud_world_btn_intel", { quiet = true, afterMs = delay + 950 })
                    r.trace("intel_confirm_pin_skip_reopen", { skipCount = #st.skipCoords })
                    return
                end
                if st.intelOpenSettleTicks < 3 then
                    st.intelOpenSettleTicks = st.intelOpenSettleTicks + 1
                    r.heartbeat("intel_map_open_settle")
                    r.sleep(500)
                    return
                end
                commitConfirmBlocked(r)
                st.exitTicks = 0
                return sExit
            end
            if anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }) then
                commitConfirmBlocked(r)
                st.exitTicks = 0
                return sExit
            end
            if (st.confirmPinSkipBackTries or 0) < 2
                and anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }) then
                st.confirmPinSkipBackTries = (st.confirmPinSkipBackTries or 0) + 1
                nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "intel_confirm_pin_skip_back", verifiedBackArrow = true })
                return
            end
            commitConfirmBlocked(r)
            st.exitTicks = 0
            return sExit
        end

        -- Wave 56.118 (Ops Wave 83 / mumu2:ISS-8023b03c): After blacklisting an unwinnable (`本次出征胜算较低`)
        -- March Formation pin and backing out via `<`, reopen Intel Map ONCE to check for other winnable pins!
        if st.pendingUnwinnablePinSkip then
            if nav.isIntelScreen(r, anchors) then
                st.pendingUnwinnablePinSkip = false
            elseif anchors.hud_world_btn_intel and r.exists("hud_world_btn_intel", { quiet = true }) then
                if (st.unwinnableReopenTries or 0) < 1 then
                    st.unwinnableReopenTries = (st.unwinnableReopenTries or 0) + 1
                    st.intelOpenSettleTicks = 0
                    r.tapAnchor("hud_world_btn_intel", { quiet = true, afterMs = delay + 950 })
                    r.trace("intel_unwinnable_pin_skip_reopen", {
                        skipCount = #st.skipCoords,
                        skipped = st.unwinnableSkipped or 0,
                    })
                    return
                end
                if st.intelOpenSettleTicks < 3 then
                    st.intelOpenSettleTicks = st.intelOpenSettleTicks + 1
                    r.heartbeat("intel_map_open_settle")
                    r.sleep(500)
                    return
                end
                st.pendingUnwinnablePinSkip = false
                if st.claimed == 0 and st.dispatched == 0 then
                    commitUnwinnableOnly(r)
                end
                st.exitTicks = 0
                return sExit
            elseif (st.unwinnableBackTries or 0) < 3
                and anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }) then
                st.unwinnableBackTries = (st.unwinnableBackTries or 0) + 1
                nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "intel_unwinnable_march_back", verifiedBackArrow = true })
                return
            else
                st.pendingUnwinnablePinSkip = false
                if st.claimed == 0 and st.dispatched == 0 then
                    commitUnwinnableOnly(r)
                end
                st.exitTicks = 0
                return sExit
            end
        end

        -- Wave 56.116 (Ops Wave 81 / mumu2:ISS-50716ee1): Anti-ping-pong guard after `intel_world_attack_no_deploy`!
        -- Never re-enter `sAct` on a still-open `btn_world_beast_attack_orange` World target card; instead dismiss/reopen
        -- Intel Map cleanly via `hud_world_btn_intel` (or safe World snow tap) until `nav.isIntelScreen` is confirmed!
        if st.suppressWorldCardReentry then
            if nav.isIntelScreen(r, anchors) then
                st.suppressWorldCardReentry = false
                st.worldCardDismissReopenTries = 0
            elseif anchors.hud_world_btn_intel and r.exists("hud_world_btn_intel", { quiet = true }) then
                if (st.worldCardDismissReopenTries or 0) < 2 then
                    st.worldCardDismissReopenTries = (st.worldCardDismissReopenTries or 0) + 1
                    st.intelOpenSettleTicks = 0
                    r.tapAnchor("hud_world_btn_intel", { quiet = true, afterMs = delay + 950 })
                    tracker.resetStreak()
                    r.trace("intel_reopen_after_no_deploy", { tries = st.worldCardDismissReopenTries })
                    return
                end
                if st.intelOpenSettleTicks < 3 then
                    st.intelOpenSettleTicks = st.intelOpenSettleTicks + 1
                    r.heartbeat("intel_map_open_settle")
                    r.sleep(500)
                    return
                end
                st.suppressWorldCardReentry = false
                st.exitTicks = 0
                return sExit
            elseif anchors.btn_world_beast_attack_orange and r.exists("btn_world_beast_attack_orange", { quiet = true }) then
                if (st.worldCardDismissReopenTries or 0) < 2 then
                    st.worldCardDismissReopenTries = (st.worldCardDismissReopenTries or 0) + 1
                    r.tap(200, 360, { attach = "top_left", label = "intel_dismiss_world_card", afterMs = delay + 650 })
                    tracker.resetStreak()
                    r.trace("intel_dismiss_world_card_after_no_deploy", { tries = st.worldCardDismissReopenTries })
                    return
                end
                st.suppressWorldCardReentry = false
                st.exitTicks = 0
                return sExit
            else
                st.suppressWorldCardReentry = false
                st.worldCardDismissReopenTries = 0
            end
        end

        -- Transitioned to Intel modal / Rescue card / March / Battle
        if (not st.suppressWorldCardReentry) and hasActiveTaskUi(r) then
            nav.confirmWildernessUnlocked(r, tracker)
            st.reachedWorld = true
            st.actTicks = 0
            st.mapMissTicks = 0
            st.pinOpenSettleTicks = 0
            return sAct
        end

        if nav.isIntelScreen(r, anchors) then
            nav.confirmWildernessUnlocked(r, tracker)
            st.reachedWorld = true
            st.intelReopenTries = 0
            -- Priority 0 (Wave 56.71 / ISS-fa713592): Unblock mandatory Intel tutorial hand (e.g. Lv.6 upward-pointing
            -- hand on golden Hero Portrait pin) BEFORE tapping regular pins, because the spotlight overlay intercepts
            -- all other pins, `<` back arrow, and Android `key:back`! Zero-spend guarded inside `tryTapSubscreenTutorialHand`.
            if st.tutorialHandUnblocks < 4
                and nav.tryTapSubscreenTutorialHand(r, tracker, anchors, { afterMs = delay + 900 }) then
                st.tutorialHandUnblocks = st.tutorialHandUnblocks + 1
                st.mapMissTicks = 0
                st.actTicks = 0
                st.pinOpenSettleTicks = 0
                st.fromTutorialHand = true
                st.lastPinX = -1
                st.lastPinY = -1
                st.awaitingWorldCard = false
                st.postGotoViewWaitTicks = 0
                st.headerFallbackStep = 0
                tracker.intelEmptyUntilTs = nil
                nav.persistDelete(r, "intel_empty_until_ts")
                r.resetStagnation()
                r.trace("intel_tutorial_hand_unblocked", {
                    source = "intel_map",
                    count = st.tutorialHandUnblocks,
                })
                return sAct
            end

            -- Priority 1: Claim any completed Intel pin (white circle + green checkmark, incl. flaming-orange v2!)
            for _, checkKey in ipairs({ "intel_pin_completed_check", "intel_pin_completed_check_v2" }) do
                if anchors[checkKey] then
                    local px, py, m = r.find(checkKey, { quiet = true })
                    if px and not (tracker.isSameSpot(checkKey, px, py) and tracker.streak >= 3) then
                        r.resetStagnation()
                        st.mapMissTicks = 0
                        st.pendingConfirmPinSkip = nil
                        tracker.intelEmptyUntilTs = nil
                        nav.persistDelete(r, "intel_empty_until_ts")
                        tracker.tapMatch(r, anchors, checkKey, px, py, m, delay + 750)
                        pinGuard.removeBlacklistCoord(r, px, py)
                        local prevMarch = pinGuard.readMarchPin(r)
                        if prevMarch and pinGuard.coordsMatch(prevMarch.x, prevMarch.y, px, py) then
                            pinGuard.clearMarchPin(r)
                        end
                        st.claimed = st.claimed + 1
                        st.tasksDone = st.tasksDone + 1
                        tracker.speedupsExhausted = false
                        tracker.newSpeedupsHarvested = true
                        if summary then
                            summary.intelClaimed = (summary.intelClaimed or 0) + 1
                        end
                        r.trace("intel_claim_pin", { claimed = st.claimed, anchor = checkKey, x = px, y = py })
                        return
                    end
                end
            end

            -- Wave 56.76 (ISS-a9331f6c / hsqsl#83): After claiming any free `✓` pins above, strictly skip dispatching
            -- new world-attack/rescue pins when `march_queue_full_until_ts` is active (prevents CROSS_SLICE_MACRO_LOOP!).
            local marchFullCooling, marchFullRem = isMarchQueueFullCooling(r)
            if marchFullCooling then
                st.marchQueueFull = true
                st.exitReason = "march_queue_full"
                st.queueFullCooldownSec = marchFullRem
                r.trace("intel_march_queue_full_skip_dispatch", { remainingSec = marchFullRem, claimed = st.claimed })
                st.exitTicks = 0
                return sExit
            end

            -- Priority 2: Tap next unskipped Intel pin (prefers zero-march Adventure crossed-swords when silent queue-full hit!)
            local pinOrder = st.preferSwordsOnly and SWORDS_PIN_ORDER or PIN_DISPATCH_ORDER
            for i = 1, #pinOrder do
                local pinName = pinOrder[i]
                if anchors[pinName] then
                    local px, py, m = r.find(pinName, { quiet = true })
                    if px and not isSkippedPin(px, py) then
                        local guardAction, guardInfo = pinGuard.inspectBeforeOpen(r, pinName, px, py, unwinnableSchedule)
                        if guardAction == "blacklisted" then
                            st.skipCoords[#st.skipCoords + 1] = { px, py }
                            st.unwinnableSkipped = (st.unwinnableSkipped or 0) + 1
                            r.trace("intel_pin_persisted_blacklist_skip", {
                                pin = pinName,
                                x = px,
                                y = py,
                                remainingSec = guardInfo.remainingSec,
                                streak = guardInfo.streak,
                                skipped = st.unwinnableSkipped,
                            })
                        elseif guardAction == "inflight" then
                            st.skipCoords[#st.skipCoords + 1] = { px, py }
                            st.inflightPinSkipped = (st.inflightPinSkipped or 0) + 1
                            r.trace("intel_pin_inflight_skip", {
                                pin = pinName,
                                x = px,
                                y = py,
                                elapsedSec = guardInfo.elapsedSec,
                                graceSec = guardInfo.graceSec,
                                dispatchCount = guardInfo.dispatchCount,
                            })
                        elseif guardAction == "repeat_blacklist" then
                            st.skipCoords[#st.skipCoords + 1] = { px, py }
                            st.unwinnableSkipped = (st.unwinnableSkipped or 0) + 1
                            r.trace("intel_pin_repeat_nonclearing_blacklist", {
                                pin = pinName,
                                x = px,
                                y = py,
                                dispatchCount = guardInfo.dispatchCount,
                                elapsedSec = guardInfo.elapsedSec,
                                cooldownSec = guardInfo.cooldownSec,
                                streak = guardInfo.streak,
                                skipped = st.unwinnableSkipped,
                            })
                        elseif tracker.isSameSpot(pinName, px, py) and tracker.streak >= 2 then
                            st.skipCoords[#st.skipCoords + 1] = { px, py }
                        else
                            r.resetStagnation()
                            st.mapMissTicks = 0
                            tracker.intelEmptyUntilTs = nil
                            nav.persistDelete(r, "intel_empty_until_ts")
                            st.lastPinX = px
                            st.lastPinY = py
                            st.lastPinName = pinName
                            st.attempts = st.attempts + 1
                            st.pinOpenSettleTicks = 0
                            st.gotoViewTappedOnce = false
                            st.gotoViewSettleTicks = 0
                            st.awaitingWorldCard = false
                            st.postGotoViewWaitTicks = 0
                            st.awaitingMarchDeploy = false
                            st.postAttackWaitTicks = 0
                            st.suppressWorldCardReentry = false
                            st.worldCardDismissReopenTries = 0
                            st.headerFallbackStep = 0
                            tracker.tapMatch(r, anchors, pinName, px, py, m, delay + 900)
                            st.actTicks = 0
                            r.trace("intel_open_pin", { pin = pinName, x = px, y = py })
                            return sAct
                        end
                    end
                end
            end

            -- No more claimable or dispatchable pins visible on Intel map -> check pending confirm-block / silent queue-full first!
            st.mapMissTicks = st.mapMissTicks + 1
            if st.mapMissTicks >= 2 then
                if st.pendingConfirmPinSkip and st.claimed == 0 and st.dispatched == 0 then
                    commitConfirmBlocked(r)
                    st.exitTicks = 0
                    return sExit
                end
                if st.preferSwordsOnly then
                    if st.claimed == 0 and st.dispatched == 0 then
                        local fullSec = readMarchQueueFullCooldownSec(r, opts)
                        local queueFullStreak = nil
                        if type(onQueueFull) == "function" then
                            local escalatedSec, escalatedStreak = onQueueFull(r, fullSec, "march_queue_full")
                            if tonumber(escalatedSec) and tonumber(escalatedSec) > 0 then
                                fullSec = math.max(fullSec, math.floor(tonumber(escalatedSec)))
                            end
                            if tonumber(escalatedStreak) and tonumber(escalatedStreak) > 0 then
                                queueFullStreak = math.floor(tonumber(escalatedStreak))
                            end
                        end
                        local targetUntil = os.time() + fullSec
                        local prevUntil = tonumber(nav.persistGet(r, "march_queue_full_until_ts")) or 0
                        if targetUntil > prevUntil then
                            nav.persistSet(r, "march_queue_full_until_ts", targetUntil)
                        end
                        st.marchQueueFull = true
                        st.exitReason = "march_queue_full"
                        st.queueFullCooldownSec = fullSec
                        r.trace("intel_march_queue_full_exit", {
                            cooldownSec = fullSec,
                            streak = queueFullStreak,
                            rolledBack = false,
                            source = "silent_world_attack_no_deploy",
                        })
                    end
                    st.exitTicks = 0
                    return sExit
                end
                if (st.unwinnableSkipped or 0) > 0 then
                    if st.claimed == 0 and st.dispatched == 0 then
                        commitUnwinnableOnly(r)
                    else
                        local clearedTtl = 1500
                        nav.persistSet(r, "intel_cleared_until_ts", os.time() + clearedTtl)
                        r.trace("intel_stamina_tasks_cleared", {
                            reason = "remaining_pins_unwinnable",
                            claimed = st.claimed,
                            dispatched = st.dispatched,
                            unwinnableSkipped = st.unwinnableSkipped,
                            clearedTtlSec = clearedTtl,
                        })
                    end
                    st.exitTicks = 0
                    return sExit
                end
                if (st.inflightPinSkipped or 0) > 0 then
                    if st.claimed == 0 and st.dispatched == 0 then
                        st.exitReason = "intel_march_inflight_wait"
                        r.trace("intel_march_inflight_wait", {
                            inflightSkipped = st.inflightPinSkipped,
                            claimed = st.claimed,
                            dispatched = st.dispatched,
                        })
                        commitIntelDoneOnce(r, "intel_march_inflight_wait")
                    end
                    st.exitTicks = 0
                    return sExit
                end
                st.allPinsCleared = true
                pinGuard.clearMarchPin(r)
                nav.persistDelete(r, "intel_pin_blacklist")
                -- Wave 56.83 (Ops Wave 48): Verified 0-pin empty Intel map follows an 8h refresh cadence
                -- (while Quick-Queue Tab 3 `日常` red dot still clears `intel_cleared_until_ts` & `intel_empty_until_ts`
                -- immediately!). Persist BOTH `intel_cleared_until_ts` & `intel_empty_until_ts` for 7200s (2h);
                -- keep 1500s when marches were just dispatched so completed checkmarks are harvested promptly!
                local clearedTtl = (st.claimed == 0 and st.dispatched == 0) and 7200 or 1500
                nav.persistSet(r, "intel_cleared_until_ts", os.time() + clearedTtl)
                r.trace("intel_stamina_tasks_cleared", {
                    reason = "all_pins_cleared",
                    claimed = st.claimed,
                    dispatched = st.dispatched,
                    clearedTtlSec = clearedTtl,
                })
                if st.claimed == 0 and st.dispatched == 0 then
                    local emptyUntil = os.time() + 7200
                    tracker.intelEmptyUntilTs = emptyUntil
                    nav.persistSet(r, "intel_empty_until_ts", emptyUntil)
                    -- Wave 56.96 (Ops Wave 61 / mumu1_20261209_120105_f935): Commit cooldowns & canonical pre-exit
                    -- `intel_done` (`reason="intel_all_claimed"`, NEVER faking `staminaLow`) BEFORE entering `sExit`
                    -- so slice cutoff mid-exit can never drop `intel_done` or degrade to `empty_exit`!
                    commitIntelDoneOnce(r, "intel_all_claimed")
                end
                st.exitTicks = 0
                return sExit
            end
            r.sleep(350)
            return
        end

        -- Back on World Map after finishing a march/rescue -> FIRST check for mandatory World Map tutorial hands
        -- (e.g. Watchtower `0:00:02` `tutorial_hand_ur` after Gina's Intel Lv.6 cutscene!), then allow at most 2 bounded
        -- retries to re-enter Intel via `hud_world_btn_intel` (eliminating the 27-tap deadlock on `mumu1`)!
        local onWorldMap = (anchors.hud_world_btn_intel and r.exists("hud_world_btn_intel", { quiet = true }))
            or (anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }))
        if onWorldMap then
            nav.confirmWildernessUnlocked(r, tracker)
            st.reachedWorld = true
            if st.tutorialHandUnblocks < 4
                and nav.tryTapSubscreenTutorialHand(r, tracker, anchors, { allowWorldMap = true, afterMs = delay + 900 }) then
                st.tutorialHandUnblocks = st.tutorialHandUnblocks + 1
                st.intelOpenSettleTicks = 0
                st.intelReopenTries = 0
                st.mapMissTicks = 0
                st.actTicks = 0
                st.pinOpenSettleTicks = 0
                st.fromTutorialHand = true
                r.resetStagnation()
                r.trace("intel_tutorial_hand_unblocked", {
                    source = "world_map",
                    count = st.tutorialHandUnblocks,
                })
                return sAct
            end
            if anchors.hud_world_btn_intel and r.exists("hud_world_btn_intel", { quiet = true }) then
                if st.intelOpenSettleTicks < 4 then
                    st.intelOpenSettleTicks = st.intelOpenSettleTicks + 1
                    r.heartbeat("intel_map_open_settle")
                    r.sleep(500)
                    return
                end
                if st.tasksDone < maxTasks and not st.staminaLow and not st.marchQueueFull and not st.marchDeployBlocked then
                    if st.intelReopenTries >= 2 then
                        r.trace("intel_reopen_blocked", {
                            tries = st.intelReopenTries,
                            handUnblocks = st.tutorialHandUnblocks,
                        })
                        st.exitReason = st.exitReason or "intel_reopen_blocked"
                        st.exitTicks = 0
                        return sExit
                    end
                    st.intelReopenTries = st.intelReopenTries + 1
                    st.intelOpenSettleTicks = 0
                    r.tapAnchor("hud_world_btn_intel", { quiet = true, afterMs = delay + 950 })
                    r.trace("intel_reopen_tap", { attempt = st.intelReopenTries })
                    st.mapMissTicks = 0
                    return
                end
                st.exitTicks = 0
                return sExit
            end
        end

        st.mapMissTicks = st.mapMissTicks + 1
        if st.mapMissTicks >= 4 then
            st.exitTicks = 0
            return sExit
        end
        r.sleep(450)
    end)

    rt.state(sAct, function(r)
        if handleStaminaOrQueueFullModal(r) then
            st.exitTicks = 0
            return sExit
        end

        -- 1. Intel Detail Modal (`前往查看` blue button — 1440p, 720p, or toast-proof card header above `已开启精简模式` toast!)
        --    Wave 56.73 (ISS-bf9d4650): Direct `btn_intel_goto_view_blue` / `_720p` now span taller high-tier cards
        --    (y up to 2400 @ 1440x3200 / 1030 @ 720p). When toast-occluded and falling back to `modal_intel_card_header_720p`,
        --    tap horizontally centered (`x=720, attach="center"`) across standard (2120) -> taller (2255) -> legacy 720p (2088)
        --    CTA heights instead of adding `+74*scale` to a horizontally sliding blue header bar!
        if not nav.isBagScreen(r, anchors) and not nav.isOnCityOrWorldHud(r, anchors) then
            for _, gotoKey in ipairs({ "btn_intel_goto_view_blue", "btn_intel_goto_view_blue_720p" }) do
                if anchors[gotoKey] then
                    local px, py, m = r.find(gotoKey, { quiet = true })
                    if px and not (tracker.isSameSpot(gotoKey, px, py) and tracker.streak >= 3) then
                        -- Wave 56.116 (Ops Wave 81 / mumu1:ISS-94b1cce3): Absorb 1 settle tick after tapping
                        -- `btn_intel_goto_view_blue` so slow camera pan transitions never double-tap `goto_view`
                        -- or tap through onto the transitioning World Map!
                        if st.gotoViewTappedOnce and (st.gotoViewSettleTicks or 0) < 1 then
                            st.gotoViewSettleTicks = (st.gotoViewSettleTicks or 0) + 1
                            r.heartbeat("intel_goto_view_settle")
                            r.sleep(500)
                            return
                        end
                        r.resetStagnation()
                        st.actTicks = 0
                        st.pinOpenSettleTicks = 0
                        st.fromTutorialHand = false
                        st.gotoViewTappedOnce = true
                        st.gotoViewSettleTicks = 0
                        st.awaitingWorldCard = true
                        st.postGotoViewWaitTicks = 0
                        st.awaitingMarchDeploy = false
                        st.postAttackWaitTicks = 0
                        st.headerFallbackStep = 0
                        tracker.tapMatch(r, anchors, gotoKey, px, py, m, delay + 1150)
                        r.trace("intel_goto_view", { anchor = gotoKey })
                        return
                    end
                end
            end
            if anchors.modal_intel_card_header_720p and st.headerFallbackStep < 3
                and r.exists("modal_intel_card_header_720p", { quiet = true }) then
                st.headerFallbackStep = st.headerFallbackStep + 1
                local fallbackYs = { 2140, 2255, 2088 }
                local tapY = fallbackYs[st.headerFallbackStep] or 2140
                r.resetStagnation()
                st.actTicks = 0
                st.pinOpenSettleTicks = 0
                st.fromTutorialHand = false
                st.awaitingWorldCard = true
                st.postGotoViewWaitTicks = 0
                r.tap(720, tapY, {
                    attach = "center",
                    label = "intel_card_header_goto_" .. tostring(st.headerFallbackStep),
                    afterMs = delay + 1150,
                })
                r.trace("intel_goto_view", {
                    anchor = "modal_intel_card_header_720p",
                    step = st.headerFallbackStep,
                    tapY = tapY,
                })
                return
            end
        end

        -- 2. Survivor Rescue World Card (`营救 [stamina]` green button — 1440p or 720p variant, NEVER matches diamonds!)
        for _, rescueKey in ipairs({ "btn_intel_rescue_green", "btn_intel_rescue_green_720p" }) do
            if anchors[rescueKey] then
                local px, py, m = r.find(rescueKey, { quiet = true })
                if px and not (tracker.isSameSpot(rescueKey, px, py) and tracker.streak >= 2) then
                    r.resetStagnation()
                    st.actTicks = 0
                    st.pinOpenSettleTicks = 0
                    st.fromTutorialHand = false
                    st.gotoViewTappedOnce = false
                    st.gotoViewSettleTicks = 0
                    st.awaitingWorldCard = false
                    st.postGotoViewWaitTicks = 0
                    st.awaitingMarchDeploy = false
                    st.postAttackWaitTicks = 0
                    st.pendingConfirmPinSkip = nil
                    st.lastPinX = -1
                    st.lastPinY = -1
                    tracker.tapMatch(r, anchors, rescueKey, px, py, m, delay + 1150)
                    st.dispatched = st.dispatched + 1
                    st.tasksDone = st.tasksDone + 1
                    st.lastDispatchRound = getCurrentRound(r)
                    st.lastDispatchType = "rescue"
                    if summary then
                        summary.intelDispatched = (summary.intelDispatched or 0) + 1
                    end
                    r.trace("intel_rescue_dispatched", { dispatched = st.dispatched, anchor = rescueKey })
                    return sMap
                end
            end
        end

        -- 2b. Hero's Journey Exploration Intel World Card (`探险 [stamina]` blue button — NEVER matches diamonds!)
        if anchors.btn_intel_explore_blue then
            local px, py, m = r.find("btn_intel_explore_blue", { quiet = true })
            if px and not (tracker.isSameSpot("btn_intel_explore_blue", px, py) and tracker.streak >= 2) then
                r.resetStagnation()
                st.actTicks = 0
                st.gotoViewTappedOnce = false
                st.gotoViewSettleTicks = 0
                st.awaitingWorldCard = false
                st.postGotoViewWaitTicks = 0
                st.awaitingMarchDeploy = false
                st.postAttackWaitTicks = 0
                st.lastPinX = -1
                st.lastPinY = -1
                tracker.tapMatch(r, anchors, "btn_intel_explore_blue", px, py, m, delay + 1000)
                r.trace("intel_explore_open", {})
                return
            end
        end

        -- 3. Beast / World Target Card (`攻击` orange / `前往` blue CTA)
        -- Wave 56.112 (Ops Wave 77 / ISS-a0f9d998): Belt-and-suspenders guard — NEVER tap `btn_world_beast_attack_orange`
        -- while a 2-button confirm modal (`modal_exit_game_cancel_orange`) is visible!
        if anchors.btn_world_beast_attack_orange
            and not (anchors.modal_exit_game_cancel_orange and r.exists("modal_exit_game_cancel_orange", { quiet = true })) then
            local px, py, m = r.find("btn_world_beast_attack_orange", { quiet = true })
            if px and not (tracker.isSameSpot("btn_world_beast_attack_orange", px, py) and tracker.streak >= 2) then
                r.resetStagnation()
                st.actTicks = 0
                st.gotoViewTappedOnce = false
                st.gotoViewSettleTicks = 0
                st.awaitingWorldCard = false
                st.postGotoViewWaitTicks = 0
                st.awaitingMarchDeploy = true
                st.postAttackWaitTicks = 0
                tracker.tapMatch(r, anchors, "btn_world_beast_attack_orange", px, py, m, delay + 800)
                r.trace("intel_world_attack", {})
                return
            end
        end

        if anchors.world_beast_card_cta then
            local px, py, m = r.find("world_beast_card_cta", { quiet = true })
            if px and not (tracker.isSameSpot("world_beast_card_cta", px, py) and tracker.streak >= 2) then
                r.resetStagnation()
                st.actTicks = 0
                st.gotoViewTappedOnce = false
                st.gotoViewSettleTicks = 0
                st.awaitingWorldCard = false
                st.postGotoViewWaitTicks = 0
                st.awaitingMarchDeploy = true
                st.postAttackWaitTicks = 0
                tracker.tapMatch(r, anchors, "world_beast_card_cta", px, py, m, delay + 800)
                r.trace("intel_world_card_cta", {})
                return
            end
        end

        -- 4. World March Deploy (`出征` blue button — zero diamond stamina buy, and NEVER suicide into red `本次出征胜算较低`
        --    or pale ice-blue `本次出征胜负难料，请谨慎`!)
        if anchors.btn_world_march_deploy_blue and anchors.btn_top_left_back_arrow
            and r.exists("btn_top_left_back_arrow", { quiet = true }) then
            local px, py, m = r.find("btn_world_march_deploy_blue", { quiet = true })
            if px and not (tracker.isSameSpot("btn_world_march_deploy_blue", px, py) and tracker.streak >= 2) then
                -- Wave 56.118 (Ops Wave 83 / mumu2:ISS-8023b03c) + Wave 56.124 (Ops Wave 89 / mumu2:ISS-8f1c30ea):
                -- Abort before deploying whenever March Formation shows red `本次出征胜算较低` (`march_low_win_chance_red`)
                -- OR uncertain pale ice-blue `本次出征胜负难料，请谨慎` (`march_uncertain_win_chance_white`), persisting the
                -- pin coordinate in `intel_pin_blacklist` (`1800->3600->7200s`) so subsequent slices skip it immediately!
                local lowWinAnchor = nil
                if anchors.march_low_win_chance_red and r.exists("march_low_win_chance_red", { quiet = true }) then
                    lowWinAnchor = "march_low_win_chance_red"
                elseif anchors.march_uncertain_win_chance_white
                    and r.exists("march_uncertain_win_chance_white", { quiet = true }) then
                    lowWinAnchor = "march_uncertain_win_chance_white"
                end
                if lowWinAnchor then
                    r.resetStagnation()
                    local skipX, skipY = st.lastPinX, st.lastPinY
                    local blTtl, blStreak = 0, 0
                    if st.lastPinX > 0 then
                        st.skipCoords[#st.skipCoords + 1] = { st.lastPinX, st.lastPinY }
                        blTtl, blStreak = pinGuard.addBlacklist(r, skipX, skipY, unwinnableSchedule)
                        local prevMarch = pinGuard.readMarchPin(r)
                        if prevMarch and pinGuard.coordsMatch(prevMarch.x, prevMarch.y, skipX, skipY) then
                            pinGuard.clearMarchPin(r)
                        end
                        st.lastPinX = -1
                        st.lastPinY = -1
                        st.lastPinName = nil
                    end
                    st.unwinnableSkipped = (st.unwinnableSkipped or 0) + 1
                    st.actTicks = 0
                    st.gotoViewTappedOnce = false
                    st.gotoViewSettleTicks = 0
                    st.awaitingWorldCard = false
                    st.postGotoViewWaitTicks = 0
                    st.awaitingMarchDeploy = false
                    st.postAttackWaitTicks = 0
                    st.unwinnableBackTries = 1
                    st.unwinnableReopenTries = 0
                    st.intelOpenSettleTicks = 0
                    r.trace("intel_march_low_win_chance_skip", {
                        anchor = lowWinAnchor,
                        pinX = skipX,
                        pinY = skipY,
                        skipped = st.unwinnableSkipped,
                        skipCount = #st.skipCoords,
                        cooldownSec = blTtl,
                        blacklistStreak = blStreak,
                        claimed = st.claimed,
                        dispatched = st.dispatched,
                    })
                    nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "intel_unwinnable_march_back", verifiedBackArrow = true })
                    if st.unwinnableSkipped >= 3 and st.claimed == 0 and st.dispatched == 0 then
                        commitUnwinnableOnly(r)
                        st.exitTicks = 0
                        return sExit
                    end
                    st.pendingUnwinnablePinSkip = true
                    return sMap
                end
                r.resetStagnation()
                st.actTicks = 0
                st.gotoViewTappedOnce = false
                st.gotoViewSettleTicks = 0
                st.awaitingWorldCard = false
                st.postGotoViewWaitTicks = 0
                st.awaitingMarchDeploy = false
                st.postAttackWaitTicks = 0
                st.pendingConfirmPinSkip = nil
                st.pendingUnwinnablePinSkip = false
                local prevSnap, nextCnt = pinGuard.recordMarchDispatch(r, st.lastPinName, st.lastPinX, st.lastPinY)
                st.prevMarchPinSnap = prevSnap
                st.hasMarchPinSnap = (st.lastPinX > 0 and st.lastPinY > 0)
                tracker.tapMatch(r, anchors, "btn_world_march_deploy_blue", px, py, m, delay + 1100)
                st.dispatched = st.dispatched + 1
                st.tasksDone = st.tasksDone + 1
                st.lastDispatchRound = getCurrentRound(r)
                st.lastDispatchType = "march"
                if summary then
                    summary.intelDispatched = (summary.intelDispatched or 0) + 1
                    summary.worldMarchesSent = (summary.worldMarchesSent or 0) + 1
                end
                r.trace("intel_march_deployed", {
                    dispatched = st.dispatched,
                    pin = st.lastPinName,
                    pinX = st.lastPinX,
                    pinY = st.lastPinY,
                    repeatCount = nextCnt,
                })
                return sMap
            end
        end

        -- 5. Exploration-style Intel Battle (`一键布阵` -> `战斗` -> wait -> victory)
        if anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }) then
            st.combatWait = 0
            st.actTicks = 0
            st.awaitingMarchDeploy = false
            st.postAttackWaitTicks = 0
            if not st.quickDeployed and anchors.btn_explore_quick_deploy
                and r.tapAnchor("btn_explore_quick_deploy", { quiet = true, afterMs = delay + 450 }) then
                st.quickDeployed = true
                tracker.resetStreak()
                r.trace("intel_battle_quick_deploy", {})
                return
            end
            local px, py, m = r.find("btn_explore_fight_start", { quiet = true })
            if px and not (tracker.isSameSpot("btn_explore_fight_start", px, py) and tracker.streak >= 2) then
                r.resetStagnation()
                st.quickDeployed = false
                st.pendingConfirmPinSkip = nil
                st.combatWait = 24
                tracker.tapMatch(r, anchors, "btn_explore_fight_start", px, py, m, delay + 2000)
                st.dispatched = st.dispatched + 1
                st.tasksDone = st.tasksDone + 1
                if summary then
                    summary.intelDispatched = (summary.intelDispatched or 0) + 1
                end
                r.trace("intel_battle_started", { dispatched = st.dispatched })
                return
            end
        end

        if not nav.isOnCityOrWorldHud(r, anchors)
            and not (anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }))
            and anchors.intel_battle_victory_banner
            and r.tapAnchor("intel_battle_victory_banner", { quiet = true, afterMs = delay + 750 }) then
            st.combatWait = 0
            st.actTicks = 0
            r.trace("intel_battle_victory_exit", {})
            return sMap
        end

        if anchors.btn_explore_return_city and r.tapAnchor("btn_explore_return_city", { quiet = true, afterMs = delay + 900 }) then
            st.combatWait = 0
            st.actTicks = 0
            r.trace("intel_battle_return", {})
            return sMap
        end

        -- 5b. Wave 56.71 (ISS-fa713592 + ISS-60c8c1e2): Unblock any follow-up mandatory tutorial hand on an Intel card,
        --     subscreen, or World Map (`allowWorldMap = true`, bounded `< 4` & zero-spend guarded) before bouncing back to `sMap`!
        if st.tutorialHandUnblocks < 4
            and nav.tryTapSubscreenTutorialHand(r, tracker, anchors, { allowWorldMap = true, afterMs = delay + 800 }) then
            st.tutorialHandUnblocks = st.tutorialHandUnblocks + 1
            st.actTicks = 0
            st.pinOpenSettleTicks = 0
            st.fromTutorialHand = true
            r.resetStagnation()
            r.trace("intel_tutorial_hand_unblocked", {
                source = "intel_act",
                count = st.tutorialHandUnblocks,
            })
            return
        end

        -- 6. Returned to Intel Map or World Map
        -- Wave 56.31 (ISS-6c3ab7e0 / 9939 r17->r18): On slow 720p (`mumu2`), tapping a pin takes ~2.5-3.5s to render the mission card;
        -- absorb up to 5 settle ticks (or 3 ticks after unblocking a tutorial hand) before bouncing back to `sMap`!
        if nav.isIntelScreen(r, anchors) then
            st.combatWait = 0
            if (st.lastPinX > 0 and st.pinOpenSettleTicks < 5)
                or (st.fromTutorialHand and st.pinOpenSettleTicks < 3) then
                st.pinOpenSettleTicks = st.pinOpenSettleTicks + 1
                r.heartbeat("intel_card_open_settle")
                r.sleep(500)
                return
            end
            st.pinOpenSettleTicks = 0
            st.fromTutorialHand = false
            -- Wave 56.83 (Ops Wave 48 / ISS-f25af54c): ALWAYS blacklist any tapped pin coordinate that remained on
            -- `isIntelScreen` across the full settle window (previously gated on `st.actTicks >= 1` which stayed 0!),
            -- and bound total no-card bounces (`<= 3`) so an inert overlay can never cause a cross-slice macro loop!
            if st.lastPinX > 0 then
                st.skipCoords[#st.skipCoords + 1] = { st.lastPinX, st.lastPinY }
                st.noCardBounces = (st.noCardBounces or 0) + 1
                r.trace("intel_pin_skipped_no_card", {
                    x = st.lastPinX,
                    y = st.lastPinY,
                    skipCount = #st.skipCoords,
                    bounces = st.noCardBounces,
                })
                st.lastPinX = -1
                st.lastPinY = -1
                if st.noCardBounces >= 3 then
                    st.exitReason = st.exitReason or "intel_no_card_bounce_cap"
                    st.exitTicks = 0
                    return sExit
                end
            end
            return sMap
        end

        if anchors.hud_world_btn_intel and r.exists("hud_world_btn_intel", { quiet = true }) then
            st.combatWait = 0
            -- Wave 56.34 (ISS-d960dcbe): After `intel_goto_view` (`前往查看`), the World Map camera pans ~2.5-3.5s
            -- to the Beast/Rescue/Explore tile on slow 720p while `hud_world_btn_intel` stays visible on the right edge!
            -- Wait up to 6 ticks x 500ms (`intel_world_card_wait`) instead of bouncing after 1 tick (450ms)!
            if st.awaitingWorldCard and st.postGotoViewWaitTicks < 6 then
                st.postGotoViewWaitTicks = st.postGotoViewWaitTicks + 1
                r.heartbeat("intel_world_card_wait")
                r.sleep(500)
                return
            end
            st.awaitingWorldCard = false
            st.postGotoViewWaitTicks = 0
            -- Wave 56.116 (Ops Wave 81 / mumu1:ISS-94b1cce3): After tapping `btn_world_beast_attack_orange`,
            -- absorb up to 3 settle ticks (~1.5s) for March Formation (`btn_world_march_deploy_blue`) to render;
            -- if bare World Map persists with 0 deploy & 0 modal (silent `行军 3/3` full toast), blacklist this
            -- march pin and switch to zero-march Adventure crossed-swords preference!
            if st.awaitingMarchDeploy then
                if (st.postAttackWaitTicks or 0) < 3 then
                    st.postAttackWaitTicks = (st.postAttackWaitTicks or 0) + 1
                    r.heartbeat("intel_march_deploy_wait")
                    r.sleep(500)
                    return
                end
                st.awaitingMarchDeploy = false
                st.postAttackWaitTicks = 0
                st.silentAttackDropCount = (st.silentAttackDropCount or 0) + 1
                st.preferSwordsOnly = true
                st.suppressWorldCardReentry = true
                st.worldCardDismissReopenTries = 0
                st.intelOpenSettleTicks = 0
                r.trace("intel_world_attack_no_deploy", {
                    pinX = st.lastPinX,
                    pinY = st.lastPinY,
                    drops = st.silentAttackDropCount,
                })
                if st.lastPinX > 0 then
                    st.skipCoords[#st.skipCoords + 1] = { st.lastPinX, st.lastPinY }
                    st.lastPinX = -1
                    st.lastPinY = -1
                end
                -- Wave 56.116 (mumu2:ISS-50716ee1): If the World target card (`btn_world_beast_attack_orange`)
                -- stayed open after a full-queue toast, dismiss/reopen Intel Map immediately before entering `sMap`!
                if anchors.btn_world_beast_attack_orange and r.exists("btn_world_beast_attack_orange", { quiet = true }) then
                    if anchors.hud_world_btn_intel and r.exists("hud_world_btn_intel", { quiet = true }) then
                        st.worldCardDismissReopenTries = 1
                        r.tapAnchor("hud_world_btn_intel", { quiet = true, afterMs = delay + 950 })
                        tracker.resetStreak()
                        r.trace("intel_reopen_after_no_deploy", { tries = 1, fromAct = true })
                    else
                        st.worldCardDismissReopenTries = 1
                        r.tap(200, 360, { attach = "top_left", label = "intel_dismiss_world_card", afterMs = delay + 650 })
                        tracker.resetStreak()
                        r.trace("intel_dismiss_world_card_after_no_deploy", { tries = 1, fromAct = true })
                    end
                end
                return sMap
            end
            st.actTicks = st.actTicks + 1
            if st.actTicks < 2 then
                r.sleep(450)
                return
            end
            if st.lastPinX > 0 then
                st.skipCoords[#st.skipCoords + 1] = { st.lastPinX, st.lastPinY }
                st.lastPinX = -1
                st.lastPinY = -1
            end
            return sMap
        end

        -- 7. Waiting for Intel exploration combat to finish
        if st.combatWait > 0 then
            if nav.isInCity(r, anchors) then
                st.combatWait = 0
                return finishFlow(r, "intel_battle_returned_city")
            end
            st.combatWait = st.combatWait - 1
            r.heartbeat("intel_combat_wait")
            r.sleep(1500)
            return
        end

        st.actTicks = st.actTicks + 1
        if st.actTicks == 2 then
            if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                return
            end
        end
        if st.actTicks >= 4 then
            if st.lastPinX > 0 then
                st.skipCoords[#st.skipCoords + 1] = { st.lastPinX, st.lastPinY }
                st.lastPinX = -1
                st.lastPinY = -1
            end
            st.exitTicks = 0
            return sExit
        end
        r.sleep(450)
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            st.awaitingCityReturn = false
            st.cityReturnSettleTicks = 0
            return finishFlow(r, st.exitReason or "intel_complete")
        end
        if handleStaminaOrQueueFullModal(r, true) then
            st.exitTicks = 0
            return
        end

        if nav.isIntelScreen(r, anchors) then
            nav.confirmWildernessUnlocked(r, tracker)
            st.reachedWorld = true
            st.awaitingCityReturn = false
            st.cityReturnSettleTicks = 0
            -- Wave 56.71 (ISS-fa713592): Unblock any mandatory tutorial hand on Intel BEFORE attempting `<`/`key:back`!
            if st.tutorialHandUnblocks < 4
                and nav.tryTapSubscreenTutorialHand(r, tracker, anchors, { afterMs = delay + 900 }) then
                st.tutorialHandUnblocks = st.tutorialHandUnblocks + 1
                st.exitTicks = 0
                st.actTicks = 0
                st.pinOpenSettleTicks = 0
                st.fromTutorialHand = true
                r.resetStagnation()
                r.trace("intel_tutorial_hand_unblocked", {
                    source = "intel_exit",
                    count = st.tutorialHandUnblocks,
                })
                return sAct
            end
            -- Bound `tapBackArrowOrKey` retries strictly below `MID_CYCLE_STAGNATION` (`tries <= 3`); if Intel still
            -- refuses to exit (e.g. unknown forced overlay), bail cleanly via `finishFlow` instead of spinning `key:back`!
            local backTries = (tracker and tracker.subscreenBackArrowTries) or 0
            local settlingBack = tracker and tracker._dismissSettleAnchor == "btn_top_left_back_arrow"
            if backTries < 3 or (backTries == 3 and settlingBack) then
                if nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "exit_intel_back_arrow", verifiedBackArrow = true }) then
                    st.exitTicks = 0
                    return
                end
            else
                r.trace("intel_exit_blocked_bail", {
                    backTries = backTries,
                    handUnblocks = st.tutorialHandUnblocks,
                })
                return finishFlow(r, st.exitReason or "intel_exit_blocked")
            end
        end

        if anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }) then
            nav.confirmWildernessUnlocked(r, tracker)
            st.reachedWorld = true
            st.awaitingCityReturn = false
            st.cityReturnSettleTicks = 0
            -- Wave 56.71 Round 2 (ISS-60c8c1e2): Unblock any mandatory World Map tutorial hand (e.g. Watchtower
            -- `tutorial_hand_ur`) BEFORE tapping `hud_city_btn`, and bound `hud_city_btn` retries at <= 3!
            if st.tutorialHandUnblocks < 4
                and nav.tryTapSubscreenTutorialHand(r, tracker, anchors, { allowWorldMap = true, afterMs = delay + 900 }) then
                st.tutorialHandUnblocks = st.tutorialHandUnblocks + 1
                st.exitTicks = 0
                st.actTicks = 0
                st.worldExitTries = 0
                st.pinOpenSettleTicks = 0
                st.fromTutorialHand = true
                r.resetStagnation()
                r.trace("intel_tutorial_hand_unblocked", {
                    source = "intel_exit_world",
                    count = st.tutorialHandUnblocks,
                })
                return sAct
            end
            st.worldExitTries = st.worldExitTries + 1
            if st.worldExitTries > 3 then
                r.trace("intel_exit_blocked_bail", {
                    worldExitTries = st.worldExitTries,
                    handUnblocks = st.tutorialHandUnblocks,
                })
                return finishFlow(r, st.exitReason or "intel_exit_blocked")
            end
            if r.tapAnchor("hud_city_btn", { quiet = true, afterMs = delay + 1350 }) then
                -- Wave 56.7: World->City preserves prior City camera pan (e.g. Lighthouse); do NOT falsely assert Furnace centered!
                -- Wave 56.101 + Wave 56.103 (Ops Wave 66/68 / mumu1 b5fd): Arm bounded 5-tick (5x450ms) World->City
                -- cloud-wipe settle guard BEFORE `dismiss_intel_modal_backdrop` / hardware `key("back")` so 4-tick
                -- cloud wipes finish cleanly before any backdrop tap or `key("back")`!
                st.awaitingCityReturn = true
                st.cityReturnSettleTicks = 0
                st.exitTicks = 0
                return
            end
        end

        -- Wave 56.101 + Wave 56.103 (Ops Wave 66/68 / mumu1 b5fd): Absorb up to 5 cloud-wipe transition settle ticks
        -- (5x450ms) right after tapping `hud_city_btn` while neither City HUD, Intel screen, nor World Map `hud_city_btn` is visible!
        if st.awaitingCityReturn then
            if (st.cityReturnSettleTicks or 0) < 5 then
                st.cityReturnSettleTicks = (st.cityReturnSettleTicks or 0) + 1
                r.heartbeat("intel_city_return_settle")
                r.sleep(450)
                return
            end
            st.awaitingCityReturn = false
            st.cityReturnSettleTicks = 0
        end

        local inWorldEntryExit = (st.worldSwitches >= 1) and (not st.reachedWorld) and (not tracker.wildernessUnlockedConfirmed)
        if nav.tryBackOrClose(r, tracker, { anchors = anchors, inWorldEntry = inWorldEntryExit }) then
            if tracker.wildernessModalJustClosed or tracker.wildernessLocked then
                tracker.wildernessModalJustClosed = false
                if (not st.reachedWorld) and (not tracker.wildernessUnlockedConfirmed)
                    and (st.claimed or 0) == 0 and (st.dispatched or 0) == 0 then
                    st.exitReason = "wilderness_locked"
                end
            end
            st.exitTicks = 0
            return
        end

        -- Wave 56.31 (ISS-6c3ab7e0) + Wave 56.103 (Ops Wave 68 / mumu1 b5fd): Intel Mission Cards have NO `X` close
        -- button and blur `<`! Tap safe non-HUD top-left snow margin `(200, 360, attach="top")` on tick 2 (clear of
        -- chief avatar, `hud_temp_badge` at `(722, 210)`, VIP, right event rail, and Quick-Queue tab) and escalate to
        -- hardware `key("back")` on ticks 4 & 6!
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks == 2 then
            r.trace("recovery", { reason = "dismiss_intel_modal_backdrop", exitTicks = st.exitTicks })
            r.tap(200, 360, { attach = "top", label = "dismiss_intel_modal_backdrop", afterMs = delay + 450 })
            return
        end
        if st.exitTicks == 4 or st.exitTicks == 6 then
            r.trace("recovery", { reason = "intel_exit_key_back", exitTicks = st.exitTicks })
            r.key("back", { afterMs = delay + 650 })
            return
        end
        if st.exitTicks >= 8 then
            return finishFlow(r, st.exitReason or "intel_exit_timeout")
        end
        r.sleep(400)
    end)

    return sEnter
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "intel"` or `"mod_intel"` ONLY; ZERO effect on normal autoloop):
-- Verifies mandatory Intel tutorial hand unblock (`tutorial_hand_up`), bounded `sExit` bail, and zero-spend stamina guards.
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = tracker.actionDelayMs
    local maxHomingSteps = tonumber(opts.maxHomingSteps) or 10
    local sHoming = "homing_to_city"
    local sDone = "intel_solo_done"
    local solo = {
        homingSteps = 0,
        lastReason = nil,
        queueFullCooldownSec = 0,
        exitSteps = 0,
    }

    local sIntelEnter = M.registerFlow(rt, tracker, anchors, {
        prefix = "intel_solo",
        nextState = sDone,
        maxTasks = tonumber(opts.maxTasks) or 2,
        onQueueFull = function(_r, fullSec)
            solo.queueFullCooldownSec = tonumber(fullSec) or 0
        end,
        onFinish = function(_r, reason, meta)
            solo.lastReason = reason
            if type(meta) == "table" and tonumber(meta.cooldownSec) and tonumber(meta.cooldownSec) > 0 then
                solo.queueFullCooldownSec = tonumber(meta.cooldownSec)
            end
        end,
    })

    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("intel_pre_homing_city", {})
            end
            solo.homingSteps = 0
            return sIntelEnter
        end
        if nav.isIntelScreen(r, anchors) then
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("intel_dirty_start_map", {})
            end
            solo.homingSteps = 0
            return sIntelEnter
        end
        solo.homingSteps = solo.homingSteps + 1
        if solo.homingSteps > maxHomingSteps then
            r.fail("HOMING_FAILED")
            return
        end
        if not nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            r.key("back", { afterMs = delay + 550 })
            r.resetStagnation()
        end
    end)

    rt.state(sDone, function(r)
        if nav.isInCity(r, anchors) then
            local finalReason = solo.lastReason or "intel_complete"
            local suffix = ""
            if finalReason == "march_queue_full" then
                local persistedUntil = tonumber(nav.persistGet(r, "march_queue_full_until_ts")) or 0
                local persistedRem = math.max(0, persistedUntil - os.time())
                suffix = ":cd=" .. tostring(solo.queueFullCooldownSec or 0)
                    .. ":persist=" .. tostring(persistedRem >= 470 and "ge480" or persistedRem)
            end
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("intel_post_homing_city", { reason = finalReason })
            end
            r.trace("intel_solo_done", {
                reason = finalReason,
                cooldownSec = solo.queueFullCooldownSec,
            })
            r.succeed("intel_solo_complete:" .. tostring(finalReason) .. suffix)
            return
        end
        if solo.lastReason == "intel_exit_blocked" then
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("intel_exit_blocked_bail", { reason = solo.lastReason })
            end
            r.trace("intel_solo_done", { reason = solo.lastReason })
            r.succeed("intel_solo_complete:intel_exit_blocked")
            return
        end
        solo.exitSteps = solo.exitSteps + 1
        if solo.exitSteps > 8 then
            r.fail("POST_HOMING_FAILED")
            return
        end
        if not nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            r.key("back", { afterMs = delay + 550 })
            r.resetStagnation()
        end
    end)

    return sHoming
end

return M
