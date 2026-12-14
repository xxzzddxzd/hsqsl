-- whiteout/mod_gather.lua
-- M_gather: Standalone Wilderness Gathering & Beast Hunt Module (`ISS-8a2498cc`, Wave 56.51 / Ops Wave 16).
-- Composes Col 0 shared leaves `shared_march.lua` (`S7_march`) + `shared_queue.lua` (`S5_queue`)!
-- Empirically verified on Lead `phone` (Lv.14 `1440x3200`, `p5_phone_gather_01..06.png`):
--   - 4-way Resource Mine gathering (Coal / Wood / Meat / Iron) with 30m shortage-resource priority & Lighthouse Intel mutex lock.
--   - Wilderness Beast Hunt (`野兽` `world_search_tab_beast` -> `搜索` -> `攻击` -> `出征`, `{ commit = true }`, emitting `world_beast_hunt_dispatched`).
--   - Auto-Hunt entry detection (`btn_world_auto_hunt_entry` / `自动狩猎` unlocked at Lv.14) with strict zero-spend stamina protection.
-- P0 ZERO-SPEND IRON LAW (NON-NEGOTIABLE):
--   - EVERY irreversible march-deploy (`btn_world_gather_deploy_blue`, `btn_world_march_deploy_blue`) passes `{ commit = true }` +
--     `r.captureEvidence("gather_before_commit")` via `shared_march.stepMarchDeploy`!
--   - STRICTLY NEVER spends diamonds on stamina, march recall, speedup, or advanced teleport (`>= 24px` safety margin enforced!).
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO diamond / cash spend risk.

local nav = require("whiteout.common_nav")
local sharedMarch = require("whiteout.shared_march")
local sharedQueue = require("whiteout.shared_queue")

local M = {}

local RESOURCE_TABS = {
    "world_search_tab_coal",
    "world_search_tab_wood",
    "world_search_tab_meat",
    "world_search_tab_iron",
}

local SHORTAGE_TAB_MAP = {
    coal = "world_search_tab_coal",
    wood = "world_search_tab_wood",
    meat = "world_search_tab_meat",
    iron = "world_search_tab_iron",
}

local MINE_LEVEL_OCR_SPEC = {
    region = { 1150, 2715, 1290, 2785 },
    capture = { 1440, 3200 },
    attach = "bottom",
    polarity = "dark_on_light",
    whitelist = "0123456789",
}

-- Wave 56.85 (Ops Wave 50 / ISS-8e1ff34b): Empirically verified 3-res World Map `行军 X/Y` counter OCR specs
-- (`ocr_probe` 7/7 verified: mumu1 1440x2560 2/2 conf=0.88 & 1/2 conf=0.88, mumu2 720x1280 expanded/collapsed 2/2
-- conf=0.83 & 0-march snow nil, phone 1440x3200 2/3 & 2/2 conf=0.85!).
local MARCH_RATIO_OCR_SPEC_20x9 = {
    region = { 380, 565, 485, 645 },
    capture = { 1440, 3200 },
    attach = "top_left",
    polarity = "light_on_dark",
    whitelist = "0123456789/",
}
local MARCH_RATIO_OCR_SPEC_16x9 = {
    region = { 380, 435, 485, 515 },
    capture = { 1440, 2560 },
    attach = "top_left",
    polarity = "light_on_dark",
    whitelist = "0123456789/",
}
local MAX_MINE_LEVEL_CACHE_TTL_SEC = 3600

local function readGatherParams(r, opts)
    opts = opts or {}
    local baseMax = tonumber(opts.maxMarches) or 4
    local targetLvl = tonumber(opts.targetMineLevel)
    local resPrio = opts.resourcePriority
    local reserveSlots = tonumber(opts.reserveMarchSlots)
    if r and type(r.getModuleParam) == "function" then
        if targetLvl == nil then
            targetLvl = tonumber(r.getModuleParam("world_gather", "targetMineLevel", 6))
        end
        if resPrio == nil then
            resPrio = r.getModuleParam("world_gather", "resourcePriority", "auto_balanced")
        end
        if reserveSlots == nil then
            reserveSlots = tonumber(r.getModuleParam("world_gather", "reserveMarchSlots", 0))
        end
    end
    targetLvl = math.max(1, math.min(8, math.floor(targetLvl or 6)))
    resPrio = tostring(resPrio or "auto_balanced")
    reserveSlots = math.max(0, math.min(5, math.floor(reserveSlots or 0)))
    local effectiveMax = math.max(1, baseMax - reserveSlots)
    return targetLvl, resPrio, reserveSlots, effectiveMax
end

local function readGatherCooldownSec(r, opts)
    opts = opts or {}
    local explicit = tonumber(opts.queueFullCooldownSec or opts.cooldownSec)
    if explicit and explicit > 0 then
        return math.floor(explicit)
    end
    if r and type(r.getModulePolicy) == "function" then
        local mp = r.getModulePolicy("world_gather")
        if type(mp) == "table" and tonumber(mp.cooldownSec) and tonumber(mp.cooldownSec) > 0 then
            return math.floor(tonumber(mp.cooldownSec))
        end
    end
    return 180
end

local function readDisplayedMineLevel(r, stepOffset)
    local sp = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS.soloOcrValues or nil
    if type(sp) == "table" and sp["world_gather.mine_level"] ~= nil then
        local base = tonumber(sp["world_gather.mine_level"])
        local dir = tonumber(sp["world_gather.mine_level_dir"]) or 1
        if base then
            return base + (stepOffset or 0) * dir
        end
    end
    if r and type(r.ocrNumber) == "function" then
        local num = r.ocrNumber(MINE_LEVEL_OCR_SPEC, { label = "world_gather.mine_level" })
        if type(num) == "number" and num >= 1 and num <= 8 then
            return math.floor(num)
        end
    end
    return nil
end

local function resourceKeyFromTab(tabKey)
    if type(tabKey) ~= "string" then return "any" end
    local res = tabKey:match("^world_search_tab_([%a_]+)$")
    return res or "any"
end

local function getCachedMaxMineLevel(r, tabKey)
    local resKey = resourceKeyFromTab(tabKey)
    local expTs = tonumber(nav.persistGet(r, "gather_max_mine_lvl_exp_" .. resKey))
    local cached = tonumber(nav.persistGet(r, "gather_max_mine_lvl_" .. resKey))
    if type(expTs) == "number" and os.time() < expTs
        and type(cached) == "number" and cached >= 1 and cached <= 8 then
        return math.floor(cached)
    end
    return nil
end

local function setCachedMaxMineLevel(r, tabKey, lvl)
    local n = math.floor(tonumber(lvl) or 0)
    if n < 1 or n > 8 then return end
    local resKey = resourceKeyFromTab(tabKey)
    nav.persistSet(r, "gather_max_mine_lvl_" .. resKey, n)
    nav.persistSet(r, "gather_max_mine_lvl_exp_" .. resKey, os.time() + MAX_MINE_LEVEL_CACHE_TTL_SEC)
end

local function readWorldMarchQueueRatio(r)
    local sp = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS.soloOcrValues or nil
    if type(sp) == "table" and sp["world_gather.march_ratio"] ~= nil then
        local raw = sp["world_gather.march_ratio"]
        if type(raw) == "string" then
            local u, c = raw:match("(%d+)%s*/%s*(%d+)")
            u, c = tonumber(u), tonumber(c)
            if u and c and c >= 1 and c <= 6 and u >= 1 and u <= c then
                return u, c, { ok = true, text = raw, confidence = 0.99, engine = "solo_override" }
            end
        elseif type(raw) == "table" then
            local u = tonumber(raw.used ~= nil and raw.used or raw.current)
            local c = tonumber(raw.max ~= nil and raw.max or raw.cap)
            if u and c and c >= 1 and c <= 6 and u >= 1 and u <= c then
                return u, c, { ok = true, text = tostring(u) .. "/" .. tostring(c), confidence = 0.99, engine = "solo_override" }
            end
        end
    end
    if r and type(r.ocrRatio) == "function" then
        local devW, devH = 1440, 3200
        if type(getScreenSize) == "function" then
            local gw, gh = getScreenSize()
            if tonumber(gw) and tonumber(gw) > 0 and tonumber(gh) and tonumber(gh) > 0 then
                devW, devH = tonumber(gw), tonumber(gh)
            end
        end
        local spec = ((devH / devW) >= 2.0) and MARCH_RATIO_OCR_SPEC_20x9 or MARCH_RATIO_OCR_SPEC_16x9
        local used, cap, meta = r.ocrRatio(spec, { label = "world_gather.march_ratio" })
        local conf = (type(meta) == "table" and tonumber(meta.confidence)) or 1.0
        if type(used) == "number" and type(cap) == "number"
            and cap >= 1 and cap <= 6 and used >= 1 and used <= cap
            and conf >= 0.70 then
            return math.floor(used), math.floor(cap), meta
        end
    end
    return nil, nil, nil
end
M.readWorldMarchQueueRatio = readWorldMarchQueueRatio

local function stepAdjustMineLevel(r, st, targetLevel, delay)
    if st.levelAdjusted then return false end
    local steps = st.levelAdjustSteps or 0
    if steps >= 7 then
        st.levelAdjusted = true
        return false
    end
    local curLvl = readDisplayedMineLevel(r, st.levelSimDelta or 0)
    if curLvl == nil then
        if (st.forceStepDownTaps or 0) > 0 then
            st.forceStepDownTaps = st.forceStepDownTaps - 1
            st.levelAdjustSteps = steps + 1
            st.levelSimDelta = (st.levelSimDelta or 0) - 1
            r.tap(132, 2746, {
                attach = "bottom",
                label = "world_gather_mine_level_minus",
                afterMs = math.min(delay, 280),
            })
            r.resetStagnation()
            r.trace("world_gather_adjust_mine_level", {
                current = 0,
                target = targetLevel,
                dir = "down",
                forced = true,
                step = st.levelAdjustSteps,
            })
            if st.forceStepDownTaps <= 0 then
                st.levelAdjusted = true
            end
            return true
        end
        st.levelAdjusted = true
        return false
    end
    if curLvl == targetLevel then
        st.levelAdjusted = true
        st.forceStepDownTaps = 0
        r.trace("world_gather_mine_level_ready", {
            current = curLvl,
            target = targetLevel,
            steps = steps,
        })
        return false
    end
    st.levelAdjustSteps = steps + 1
    if curLvl < targetLevel then
        st.levelSimDelta = (st.levelSimDelta or 0) + 1
        r.tap(975, 2746, {
            attach = "bottom",
            label = "world_gather_mine_level_plus",
            afterMs = math.min(delay, 280),
        })
        r.resetStagnation()
        r.trace("world_gather_adjust_mine_level", {
            current = curLvl,
            target = targetLevel,
            dir = "up",
            step = st.levelAdjustSteps,
        })
        return true
    end
    st.forceStepDownTaps = math.max(0, (st.forceStepDownTaps or 0) - 1)
    st.levelSimDelta = (st.levelSimDelta or 0) - 1
    r.tap(132, 2746, {
        attach = "bottom",
        label = "world_gather_mine_level_minus",
        afterMs = math.min(delay, 280),
    })
    r.resetStagnation()
    r.trace("world_gather_adjust_mine_level", {
        current = curLvl,
        target = targetLevel,
        dir = "down",
        step = st.levelAdjustSteps,
    })
    return true
end

function M.isAutoHuntAvailable(r, anchors)
    return (anchors and anchors.btn_world_auto_hunt_entry
        and r.exists("btn_world_auto_hunt_entry", { quiet = true })) == true
end

-- Registers composable Wilderness Resource Gathering & Beast Hunt flow (`loop_gather_*`), preserving 100% of
-- shortage prioritization, 4-way rotation, Lighthouse Intel mutex lock, and slow-720p World->City settle handling.
function M.registerWorldGatherFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "world_gather"
    local nextState = opts.nextState
    local summary = opts.summary
    local onEmptyVisit = opts.onEmptyVisit
    local onQueueFull = opts.onQueueFull
    local onQueueReserved = opts.onQueueReserved
    local onConfirmBlocked = opts.onConfirmBlocked
    local maxMarches = tonumber(opts.maxMarches) or 4
    local searchMode = opts.searchMode or "resource" -- "resource" | "beast"
    local delay = (tracker and tracker.actionDelayMs) or 650

    local sEnter = prefix .. "_enter"
    local sSearch = prefix .. "_search"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local st = {
        enterTicks = 0,
        worldNoBtnTicks = 0,
        worldBtnMissTicks = 0,
        worldSettleTicks = 0,
        worldSwitches = 0,
        worldTapWaitTicks = 0,
        magnifierFallbackTapped = false,
        searchReopenTries = 0,
        swipedTabs = false,
        swipeTries = 0,
        tabOccludedTicks = 0,
        resourceSelected = false,
        selectedTab = nil,
        selectedPrioritized = false,
        beastSelected = false,
        levelAdjusted = false,
        levelAdjustSteps = 0,
        levelSimDelta = 0,
        effectiveMineLevel = nil,
        levelStepDowns = 0,
        forceStepDownTaps = 0,
        marchRatioChecked = false,
        searched = false,
        searchTicks = 0,
        gatherTapped = false,
        actTicks = 0,
        dispatchedInVisit = 0,
        lastDispatchRound = -99,
        lastDispatchWasBeast = false,
        marchDeployBlocked = false,
        exitTicks = 0,
        exitLoops = 0,
        cityReturnSettleTicks = 0,
        dismissTries = 0,
        exitReason = nil,
        reachedWorld = false,
        transitionRecovered = false,
    }

    local function resetPerMarch()
        st.swipedTabs = false
        st.swipeTries = 0
        st.tabOccludedTicks = 0
        st.resourceSelected = false
        st.selectedTab = nil
        st.selectedPrioritized = false
        st.beastSelected = false
        st.levelAdjusted = false
        st.levelAdjustSteps = 0
        st.levelSimDelta = 0
        st.effectiveMineLevel = nil
        st.levelStepDowns = 0
        st.forceStepDownTaps = 0
        st.marchRatioChecked = false
        st.searched = false
        st.searchTicks = 0
        st.searchReopenTries = 0
        st.gatherTapped = false
        st.actTicks = 0
        st.enterTicks = 0
        st.worldNoBtnTicks = 0
        st.worldBtnMissTicks = 0
        st.worldSettleTicks = 0
        st.worldTapWaitTicks = 0
        st.magnifierFallbackTapped = false
    end

    local function resetFlow()
        resetPerMarch()
        st.worldSwitches = 0
        st.dispatchedInVisit = 0
        st.lastDispatchRound = -99
        st.lastDispatchWasBeast = false
        st.marchDeployBlocked = false
        st.exitTicks = 0
        st.exitLoops = 0
        st.cityReturnSettleTicks = 0
        st.dismissTries = 0
        st.exitReason = nil
        st.reachedWorld = false
        st.transitionRecovered = false
        tracker.inWildernessEntry = false
        tracker.wildernessModalJustClosed = false
        tracker.marchDeployConfirmDismisses = 0
        tracker.lastMarchConfirmAnchor = nil
    end

    local function isPersistedMarchQueueFull(r)
        local qUntil = tonumber(nav.persistGet(r, "march_queue_full_until_ts"))
        if type(qUntil) == "number" and os.time() < qUntil then
            return true, math.max(1, math.floor(qUntil - os.time()))
        end
        return false, 0
    end

    -- Wave 56.85 + Wave 56.99 + Wave 56.100 + Wave 56.104 + Wave 56.107 (Ops Wave 50 / 64 / 65 / 69 / 72): Unified
    -- cross-module `march_queue_full` streak backoff synced across BOTH `gather_queue_full_streak` AND
    -- `intel_march_queue_full_streak` so alternating `intel` <-> `world_gather` full checks never restart each other
    -- at streak=1! On Lv.5+ long gather policy (`base >= 600`), escalates `{ 1.5, 3.0, 4.5, 6.0 }` capped at `3600s`
    -- (`900->1800->2700->3600s`, 15m->30m->45m->60m); when `base < 600`, preserves `{ 1.0, 1.5, 2.0, 2.5, 3.0 }` capped
    -- at `1500s`/`1800s`; resets BOTH streaks cleanly to 0 on any successful dispatch or live `used < max` ratio!
    local function recordQueueFullBackoff(r, baseSec)
        local base = math.max(60, math.floor(tonumber(baseSec) or 180))
        local prevGather = tonumber(nav.persistGet(r, "gather_queue_full_streak")) or 0
        local prevIntel = tonumber(nav.persistGet(r, "intel_march_queue_full_streak")) or 0
        local streak = math.max(prevGather, prevIntel) + 1
        nav.persistSet(r, "gather_queue_full_streak", streak)
        nav.persistSet(r, "intel_march_queue_full_streak", streak)
        local mult, cap
        if base >= 600 then
            mult = (streak <= 1) and 1.5
                or ((streak == 2) and 3.0
                    or ((streak == 3) and 4.5 or 6.0))
            cap = 3600
        else
            mult = (streak <= 1) and 1.0
                or ((streak == 2) and 1.5
                    or ((streak == 3) and 2.0
                        or ((streak == 4) and 2.5 or 3.0)))
            cap = (streak <= 4) and 1500 or 1800
        end
        local escalated = math.floor(base * mult + 0.5)
        if base <= cap then
            escalated = math.min(cap, escalated)
        end
        local finalSec = math.max(base, escalated)
        local prevUntil = tonumber(nav.persistGet(r, "march_queue_full_until_ts")) or 0
        local targetUntil = os.time() + finalSec
        if targetUntil > prevUntil then
            nav.persistSet(r, "march_queue_full_until_ts", targetUntil)
        end
        return finalSec, streak
    end

    local function shortCircuitFullMarchRatio(r, used, cap, source)
        tracker.inWildernessEntry = false
        tracker.lastWorldSwitchTs = nil
        st.exitReason = "queue_full"
        local fullSec, fullStreak = recordQueueFullBackoff(r, readGatherCooldownSec(r, opts))
        if type(onQueueFull) == "function" then
            onQueueFull(r, fullSec, "queue_full", fullStreak)
        end
        r.trace("march_queue_full", {
            dispatched = st.dispatchedInVisit,
            cooldownSec = fullSec,
            used = used,
            max = cap,
            source = source or "world_hud_ratio",
        })
        r.trace("world_gather_queue_full_dismissed", {
            dispatched = st.dispatchedInVisit,
            cooldownSec = fullSec,
            streak = fullStreak,
            used = used,
            max = cap,
            source = source or "world_hud_ratio",
        })
        st.exitTicks = 0
        return sExit
    end

    local function getEffectiveReserveSlots(r, maxCap)
        local _, _, reserveSlots = readGatherParams(r, opts)
        local effectiveReserve = reserveSlots
        if searchMode ~= "beast" and type(maxCap) == "number" and maxCap >= 2 then
            local guideMarchUntil = tonumber(nav.persistGet(r, "guide_world_quest_needs_march_until_ts"))
            if type(guideMarchUntil) == "number" and os.time() < guideMarchUntil then
                effectiveReserve = math.max(effectiveReserve, 1)
            end
        end
        return effectiveReserve
    end

    local function shortCircuitReservedMarchRatio(r, used, cap, effectiveReserve, source)
        tracker.inWildernessEntry = false
        tracker.lastWorldSwitchTs = nil
        st.exitReason = "queue_busy"
        local cdSec = math.min(readGatherCooldownSec(r, opts), 240)
        if type(onQueueReserved) == "function" then
            onQueueReserved(r, cdSec, "reserved_for_guide", used, cap, effectiveReserve)
        end
        r.trace("world_gather_queue_busy", {
            dispatched = st.dispatchedInVisit,
            cooldownSec = cdSec,
            used = used,
            max = cap,
            reservedSlots = effectiveReserve,
            reason = "reserved_for_guide",
            source = source or "world_hud_ratio",
        })
        st.exitTicks = 0
        return sExit
    end

    local function rollbackUnconfirmedGatherDispatch(r)
        local curRound = (r and tonumber(r._round)) or (tracker and tracker.totalRounds) or 0
        if (curRound - (st.lastDispatchRound or -99)) > 4 then
            return false
        end
        if st.dispatchedInVisit > 0 then
            st.dispatchedInVisit = st.dispatchedInVisit - 1
        end
        if summary then
            if (summary.gatherDispatched or 0) > 0 then
                summary.gatherDispatched = summary.gatherDispatched - 1
            end
            if (summary.worldMarchesSent or 0) > 0 then
                summary.worldMarchesSent = summary.worldMarchesSent - 1
            end
            if st.lastDispatchWasBeast and (summary.worldBeastHunts or 0) > 0 then
                summary.worldBeastHunts = summary.worldBeastHunts - 1
            end
        end
        st.lastDispatchRound = -99
        st.lastDispatchWasBeast = false
        return true
    end

    local function finishFlow(r, reason)
        local unlockedProof = st.reachedWorld == true
            or tracker.wildernessUnlockedConfirmed == true
            or (st.dispatchedInVisit or 0) > 0
        local isWildernessLocked = (not unlockedProof) and (
            reason == "wilderness_locked"
            or st.exitReason == "wilderness_locked"
            or sharedMarch.isWildernessLocked(r, anchors, tracker)
        )
        local effectiveExitReason = (st.exitReason == "wilderness_locked" and unlockedProof) and nil or st.exitReason
        local effectiveReason = (reason == "wilderness_locked" and unlockedProof) and nil or reason
        local finalReason = (st.dispatchedInVisit == 0 and isWildernessLocked and "wilderness_locked")
            or effectiveExitReason
            or effectiveReason
            or "complete"
        local isLegitBusy = isWildernessLocked
            or finalReason == "queue_full"
            or finalReason == "queue_busy"
            or finalReason == "world_switch_busy"
            or finalReason == "march_deploy_confirm_blocked"
        local wasEmpty = (st.dispatchedInVisit == 0 and not isLegitBusy)
        r.trace("world_gather_done", { reason = finalReason, dispatched = st.dispatchedInVisit })
        if wasEmpty and type(onEmptyVisit) == "function" then
            onEmptyVisit(r, finalReason)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed(finalReason or "world_gather_complete")
    end

    rt.state(sEnter, function(r)
        if sharedMarch.isWildernessLocked(r, anchors, tracker) then
            tracker.inWildernessEntry = false
            st.exitReason = "wilderness_locked"
            if nav.isInCity(r, anchors) then
                return finishFlow(r, "wilderness_locked")
            end
            st.exitTicks = 0
            return sExit
        end

        -- Wave 56.77 (Ops Wave 42 / mumu2 114507): Classify pre-dispatch march-queue lock cleanly as `queue_full` (`busy_lock`)!
        local qFullPersisted = isPersistedMarchQueueFull(r)
        if qFullPersisted or sharedMarch.isMarchQueueFull(r, anchors, tracker) then
            tracker.inWildernessEntry = false
            st.exitReason = "queue_full"
            if not qFullPersisted then
                local fullSec, fullStreak = recordQueueFullBackoff(r, readGatherCooldownSec(r, opts))
                if type(onQueueFull) == "function" then
                    onQueueFull(r, fullSec, "queue_full", fullStreak)
                end
            end
            if nav.isInCity(r, anchors) then
                return finishFlow(r, "queue_full")
            end
            st.exitTicks = 0
            return sExit
        end

        if st.marchDeployBlocked then
            st.exitTicks = 0
            return sExit
        end
        if (tracker.marchDeployConfirmDismisses or 0) >= 1 then
            st.actTicks = 0
            return sAct
        end

        local _, _, _, effectiveMaxMarches = readGatherParams(r, opts)
        if st.dispatchedInVisit >= effectiveMaxMarches then
            st.exitTicks = 0
            return sExit
        end

        -- Already on Resource/Beast card or March Deploy (strictly excluding Barracks via `shared_march`!)
        if (anchors.btn_world_gather_blue and r.exists("btn_world_gather_blue", { quiet = true }))
            or (anchors.btn_world_beast_attack_orange
                and not nav.findExitOrConfirmCancelAnchor(r, anchors)
                and r.exists("btn_world_beast_attack_orange", { quiet = true }))
            or sharedMarch.isMarchDeployScreen(r, anchors) then
            nav.confirmWildernessUnlocked(r, tracker)
            st.reachedWorld = true
            tracker.inWildernessEntry = false
            tracker.lastWorldSwitchTs = nil
            st.actTicks = 0
            return sAct
        end

        if not (anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }))
            and ((anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))
                or (anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true }))) then
            nav.confirmWildernessUnlocked(r, tracker)
            st.reachedWorld = true
            tracker.inWildernessEntry = false
            tracker.lastWorldSwitchTs = nil
            st.searchTicks = 0
            return sSearch
        end

        -- Wave 56.85 (Ops Wave 50 / ISS-8e1ff34b): Pre-Search `行军 X/Y` full short-circuit on World Map!
        -- Before tapping Search magnifier, read top-left `行军 X/Y` ratio; if `used >= cap` (e.g. `2/2`, `3/3`),
        -- emit `march_queue_full` + backed-off cooldown and return cleanly to City (`B` busy-lock, 0 wasted Search taps!).
        if sharedMarch.isOnWorldMap(r, anchors) then
            nav.confirmWildernessUnlocked(r, tracker)
            st.reachedWorld = true
            if not st.marchRatioChecked then
                st.marchRatioChecked = true
                local usedMarches, maxCap = readWorldMarchQueueRatio(r)
                if usedMarches and maxCap then
                    if usedMarches >= maxCap then
                        return shortCircuitFullMarchRatio(r, usedMarches, maxCap, "world_hud_ratio")
                    end
                    nav.persistDelete(r, "gather_queue_full_streak")
                    nav.persistDelete(r, "intel_march_queue_full_streak")
                    local effectiveReserve = getEffectiveReserveSlots(r, maxCap)
                    if effectiveReserve > 0 and usedMarches >= math.max(1, maxCap - effectiveReserve) then
                        return shortCircuitReservedMarchRatio(r, usedMarches, maxCap, effectiveReserve, "world_hud_ratio")
                    end
                end
            end
        end

        for _, magAnchor in ipairs({ "world_btn_search_magnifier", "world_btn_search_magnifier_16x9", "world_btn_search_magnifier_day", "world_btn_search_magnifier_720p" }) do
            if anchors[magAnchor]
                and r.tapAnchor(magAnchor, { quiet = true, afterMs = delay + 750 }) then
                nav.confirmWildernessUnlocked(r, tracker)
                st.reachedWorld = true
                tracker.inWildernessEntry = false
                tracker.lastWorldSwitchTs = nil
                st.enterTicks = 0
                st.searchTicks = 0
                st.worldSettleTicks = 0
                r.trace("world_gather_open_search", { marchIndex = st.dispatchedInVisit + 1, anchor = magAnchor })
                return sSearch
            end
        end

        if nav.isInCity(r, anchors) and anchors.hud_world_btn then
            if st.worldSwitches >= 1 and st.worldTapWaitTicks < 2 then
                st.worldTapWaitTicks = st.worldTapWaitTicks + 1
                r.heartbeat("world_gather_world_tap_settle")
                r.sleep(650)
                return
            end
            if st.worldSwitches < 3
                and r.tapAnchor("hud_world_btn", { quiet = true, afterMs = delay + 1450 }) then
                tracker.inWildernessEntry = true
                tracker.lastWorldSwitchTs = os.time()
                st.worldSwitches = st.worldSwitches + 1
                st.worldTapWaitTicks = 0
                st.worldBtnMissTicks = 0
                st.enterTicks = 0
                r.trace("world_gather_switch_world", { attempt = st.worldSwitches })
                return
            end
            -- Wave 56.77 (mumu2 114507_b83e): Absorb up to 2 transient 720p blizzard/animation misses on `hud_world_btn`
            -- before exiting; if `hud_world_btn` remains unavailable on City HUD, classify cleanly as `busy_lock`!
            if st.worldSwitches < 3 and st.worldBtnMissTicks < 2 then
                st.worldBtnMissTicks = st.worldBtnMissTicks + 1
                r.heartbeat("world_gather_world_btn_retry")
                r.sleep(450)
                return
            end
            tracker.inWildernessEntry = false
            st.exitReason = (st.worldSwitches == 0) and "wilderness_locked" or "world_switch_busy"
            st.exitTicks = 0
            return sExit
        end

        st.enterTicks = st.enterTicks + 1
        if sharedMarch.isOnWorldMap(r, anchors) then
            nav.confirmWildernessUnlocked(r, tracker)
            st.reachedWorld = true
            tracker.inWildernessEntry = false
            tracker.lastWorldSwitchTs = nil
            -- Wave 56.77 (mumu2 005318_72ad): Absorb 1 settle tick after `hud_city_btn` first appears so slow 720p
            -- World Map HUD finishes animating in the left-edge `🔍` magnifier before firing coordinate fallback!
            if st.worldSettleTicks < 1 then
                st.worldSettleTicks = st.worldSettleTicks + 1
                r.heartbeat("world_gather_world_settle")
                r.sleep(600)
                return
            end
            if not st.magnifierFallbackTapped then
                st.magnifierFallbackTapped = true
                st.searchTicks = 0
                r.tap(90, 2390, { attach = "bottom_left", label = "world_search_magnifier_fallback", afterMs = delay + 750 })
                r.trace("world_gather_open_search", { marchIndex = st.dispatchedInVisit + 1, anchor = "magnifier_bottom_left_fallback" })
                return sSearch
            end
            st.worldNoBtnTicks = st.worldNoBtnTicks + 1
            if st.worldNoBtnTicks >= 2 then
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
                    and (st.dispatchedInVisit or 0) == 0 then
                    st.exitReason = "wilderness_locked"
                    st.exitTicks = 0
                    return sExit
                end
            end
            return
        end

        -- Wave 56.106 (Ops Wave 71 / mumu1_20261210_002701_4aa4): Slow 16:9 World cloud-wipe transitions can take
        -- 8-11 ticks before `hud_city_btn` renders. Raise post-switch `maxEnterTicks` `7 -> 12` (heartbeats at 2/5/8/10)
        -- and tag unresolved timeouts `world_transition_timeout` so `sExit` can recover ONCE back to `sEnter`!
        local maxEnterTicks = st.worldSwitches >= 1 and 12 or 5
        if st.enterTicks >= maxEnterTicks then
            tracker.inWildernessEntry = false
            if st.worldSwitches >= 1 and not st.reachedWorld and not st.exitReason then
                st.exitReason = "world_transition_timeout"
            end
            st.exitTicks = 0
            return sExit
        end
        if st.worldSwitches >= 1 then
            if st.enterTicks == 2 or st.enterTicks == 5 or st.enterTicks == 8 or st.enterTicks == 10 then
                r.heartbeat("world_gather_world_transition")
            end
            r.sleep(700)
        end
    end)

    rt.state(sSearch, function(r)
        if (anchors.btn_world_gather_blue and r.exists("btn_world_gather_blue", { quiet = true }))
            or (anchors.btn_world_beast_attack_orange
                and not nav.findExitOrConfirmCancelAnchor(r, anchors)
                and r.exists("btn_world_beast_attack_orange", { quiet = true })) then
            st.actTicks = 0
            return sAct
        end

        local searchBtn = (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }) and "btn_world_search_blue")
            or (anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true }) and "world_search_drawer_search")
            or nil
        if searchBtn then
            -- Optional Wilderness Beast Hunt mode (`野兽` tab empirically verified on Lv.14 `phone`)
            if searchMode == "beast" then
                if not st.beastSelected then
                    if anchors.world_search_tab_beast
                        and r.tapAnchor("world_search_tab_beast", { quiet = true, afterMs = delay + 550 }) then
                        st.beastSelected = true
                        st.selectedTab = "world_search_tab_beast"
                        st.searchTicks = 0
                        r.trace("world_gather_select_beast", { autoHuntAvailable = M.isAutoHuntAvailable(r, anchors) })
                        return
                    end
                    if st.swipeTries < 2 then
                        st.swipeTries = st.swipeTries + 1
                        st.searchTicks = 0
                        r.swipe(200, 2420, 1100, 2420, 500, { attach = "bottom" })
                        r.sleep(700)
                        return
                    end
                    st.beastSelected = true
                end
            else
                -- 4-Way Resource Mine Selection with 30m shortage priority (`last_shortage_resource` via `rt.persist`)
                local savedShortageRes = nav.persistGet(r, "last_shortage_resource")
                local savedShortageTs = tonumber(nav.persistGet(r, "last_shortage_ts"))
                local persistedShortage = (type(savedShortageRes) == "string"
                    and type(savedShortageTs) == "number"
                    and (os.time() - savedShortageTs) <= 1800) and savedShortageRes or nil
                local targetMineLevel, resourcePriority = readGatherParams(r, opts)
                local shortageRes = tracker.lastShortageResource or persistedShortage
                local preferredTab = nil
                if st.dispatchedInVisit == 0 and type(shortageRes) == "string" then
                    preferredTab = SHORTAGE_TAB_MAP[shortageRes]
                elseif resourcePriority ~= "auto_balanced" and SHORTAGE_TAB_MAP[resourcePriority] then
                    preferredTab = SHORTAGE_TAB_MAP[resourcePriority]
                end
                local curRot = tonumber(nav.persistGet(r, "gather_rotation")) or tonumber(tracker.gatherRotation) or 0
                tracker.gatherRotation = curRot
                local rot = curRot % #RESOURCE_TABS
                local orderedTabs = {}
                if preferredTab then
                    orderedTabs[#orderedTabs + 1] = preferredTab
                end
                for offset = 0, #RESOURCE_TABS - 1 do
                    local tabKey = RESOURCE_TABS[((rot + offset) % #RESOURCE_TABS) + 1]
                    if tabKey ~= preferredTab then
                        orderedTabs[#orderedTabs + 1] = tabKey
                    end
                end

                local targetTab = orderedTabs[1]
                local targetVisible = targetTab and anchors[targetTab] and r.exists(targetTab, { quiet = true })
                local anyTabVisible = targetVisible
                if not anyTabVisible then
                    for i = 1, #RESOURCE_TABS do
                        local tk = RESOURCE_TABS[i]
                        if anchors[tk] and r.exists(tk, { quiet = true }) then
                            anyTabVisible = true
                            break
                        end
                    end
                end
                if not anyTabVisible and st.tabOccludedTicks < 6 then
                    st.tabOccludedTicks = st.tabOccludedTicks + 1
                    st.searchTicks = 0
                    r.heartbeat("world_gather_toast_wait")
                    r.sleep(900)
                    return
                end
                if not targetVisible and st.swipeTries < 2 then
                    st.swipedTabs = true
                    st.swipeTries = st.swipeTries + 1
                    st.searchTicks = 0
                    r.swipe(1100, 2420, 200, 2420, 600, { attach = "bottom" })
                    r.sleep(750)
                    r.trace("world_gather_swipe_resources", {
                        target = targetTab or "",
                        preferred = preferredTab or "",
                        attempt = st.swipeTries,
                    })
                    return
                end

                if not st.resourceSelected then
                    for i = 1, #orderedTabs do
                        local tabKey = orderedTabs[i]
                        if anchors[tabKey] and r.tapAnchor(tabKey, { quiet = true, afterMs = delay + 550 }) then
                            st.resourceSelected = true
                            st.selectedTab = tabKey
                            st.selectedPrioritized = (tabKey == preferredTab)
                            local cachedCap = getCachedMaxMineLevel(r, tabKey)
                            st.effectiveMineLevel = (cachedCap and cachedCap < targetMineLevel) and cachedCap or targetMineLevel
                            st.searchTicks = 0
                            r.trace("world_gather_select_resource", {
                                tab = tabKey,
                                prioritized = st.selectedPrioritized,
                                priorityParam = resourcePriority,
                                targetMineLevel = st.effectiveMineLevel,
                                cachedCap = cachedCap,
                                rotation = curRot,
                            })
                            return
                        end
                    end
                    st.resourceSelected = true
                end

                local effectiveTargetLvl = st.effectiveMineLevel
                if not effectiveTargetLvl then
                    local cachedCap = getCachedMaxMineLevel(r, st.selectedTab)
                    effectiveTargetLvl = (cachedCap and cachedCap < targetMineLevel) and cachedCap or targetMineLevel
                    st.effectiveMineLevel = effectiveTargetLvl
                end

                -- Wave 56.72 + Wave 56.85 (ISS-8e1ff34b): OCR-driven mine level calibration & step-down (`1..8`)
                if stepAdjustMineLevel(r, st, effectiveTargetLvl, delay) then
                    st.searchTicks = 0
                    return
                end
            end

            local baseMineLvl, submitResPrio = readGatherParams(r, opts)
            local submitMineLvl = st.effectiveMineLevel or baseMineLvl
            if not st.searched
                and r.tapAnchor(searchBtn, { quiet = true, afterMs = delay + 1250 }) then
                st.searched = true
                st.actTicks = 0
                r.trace("world_gather_search_submit", {
                    marchIndex = st.dispatchedInVisit + 1,
                    mode = searchMode,
                    targetMineLevel = submitMineLvl,
                    resourcePriority = submitResPrio,
                })
                return sAct
            end
        end

        st.searchTicks = st.searchTicks + 1
        -- Wave 56.77 + Wave 56.85 (ISS-8e1ff34b): Check march queue full & World Map `行军 X/Y` before timing out!
        if sharedMarch.isMarchQueueFull(r, anchors, tracker) then
            local fullSec, fullStreak = recordQueueFullBackoff(r, readGatherCooldownSec(r, opts))
            st.exitReason = "queue_full"
            if type(onQueueFull) == "function" then
                onQueueFull(r, fullSec, "queue_full", fullStreak)
            end
            r.trace("world_gather_queue_full_dismissed", {
                dispatched = st.dispatchedInVisit,
                cooldownSec = fullSec,
                streak = fullStreak,
                source = "search_wait",
            })
            st.exitTicks = 0
            return sExit
        end
        if sharedMarch.isOnWorldMap(r, anchors) and (not st.marchRatioChecked or st.searchTicks == 4) then
            st.marchRatioChecked = true
            local usedMarches, maxCap = readWorldMarchQueueRatio(r)
            if usedMarches and maxCap then
                if usedMarches >= maxCap then
                    return shortCircuitFullMarchRatio(r, usedMarches, maxCap, "search_wait_hud_ratio")
                end
                nav.persistDelete(r, "gather_queue_full_streak")
                nav.persistDelete(r, "intel_march_queue_full_streak")
                local effectiveReserve = getEffectiveReserveSlots(r, maxCap)
                if effectiveReserve > 0 and usedMarches >= math.max(1, maxCap - effectiveReserve) then
                    return shortCircuitReservedMarchRatio(r, usedMarches, maxCap, effectiveReserve, "search_wait_hud_ratio")
                end
            end
        end
        if st.searchTicks == 2 and st.searchReopenTries < 1 and sharedMarch.isOnWorldMap(r, anchors) then
            st.searchReopenTries = st.searchReopenTries + 1
            st.searchTicks = 0
            for _, magAnchor in ipairs({ "world_btn_search_magnifier", "world_btn_search_magnifier_16x9", "world_btn_search_magnifier_day", "world_btn_search_magnifier_720p" }) do
                if anchors[magAnchor]
                    and r.tapAnchor(magAnchor, { quiet = true, afterMs = delay + 750 }) then
                    r.resetStagnation()
                    r.trace("world_gather_reopen_search", { marchIndex = st.dispatchedInVisit + 1, anchor = magAnchor })
                    return
                end
            end
            r.tap(90, 2390, { attach = "bottom_left", label = "world_search_magnifier_retry", afterMs = delay + 750 })
            r.resetStagnation()
            r.trace("world_gather_reopen_search", { marchIndex = st.dispatchedInVisit + 1, anchor = "magnifier_bottom_left_retry" })
            return
        end
        if st.searchTicks >= 6 then
            st.exitTicks = 0
            return sExit
        end
        r.sleep(450)
    end)

    rt.state(sAct, function(r)
        -- Delegate march_queue_full, zero-diamond hazard abort, and March Deploy (`{ commit = true }`) to `shared_march`!
        local wSnap = sharedQueue.readWildernessSnapshot(r, anchors)
        if wSnap.marchQueueFull then
            tracker.marchQueueFull = true
        end
        local marchState = { dispatched = st.dispatchedInVisit }
        local gatherCdSec = readGatherCooldownSec(r, opts)
        local mStatus, mDetail = sharedMarch.stepMarchDeploy(r, anchors, nav, tracker, marchState, {
            commit = true,
            delayMs = delay,
            queueFullCooldownSec = gatherCdSec,
            labelPrefix = "world_gather",
        })
        if mStatus == "march_queue_full" then
            local fullSec, fullStreak = recordQueueFullBackoff(r, gatherCdSec)
            st.exitReason = "queue_full"
            if type(onQueueFull) == "function" then
                onQueueFull(r, fullSec, "queue_full", fullStreak)
            end
            r.trace("world_gather_queue_full_dismissed", {
                dispatched = st.dispatchedInVisit,
                cooldownSec = fullSec,
                streak = fullStreak,
            })
            st.exitTicks = 0
            return sExit
        elseif mStatus == "hazard_blocked" then
            r.trace("world_gather_zero_diamond_abort", { dispatched = st.dispatchedInVisit, hazard = mDetail })
            st.exitTicks = 0
            return sExit
        elseif mStatus == "wilderness_locked" then
            st.exitReason = "wilderness_locked"
            st.exitTicks = 0
            return sExit
        elseif mStatus == "confirm_blocked" then
            local rolledBack = rollbackUnconfirmedGatherDispatch(r)
            local cdSec = math.min(readGatherCooldownSec(r, opts), 240)
            st.marchDeployBlocked = true
            st.exitReason = "march_deploy_confirm_blocked"
            if type(onConfirmBlocked) == "function" then
                onConfirmBlocked(r, cdSec, "march_deploy_confirm_blocked")
            end
            r.trace("world_gather_march_deploy_confirm_blocked", {
                dispatched = st.dispatchedInVisit,
                rolledBack = rolledBack,
                anchor = mDetail,
                cooldownSec = cdSec,
            })
            st.exitTicks = 0
            return sExit
        elseif mStatus == "dry_commit" then
            st.exitTicks = 0
            return sExit
        elseif mStatus == "dispatched" then
            nav.persistDelete(r, "gather_queue_full_streak")
            nav.persistDelete(r, "intel_march_queue_full_streak")
            local nextRot = (tonumber(nav.persistGet(r, "gather_rotation")) or tonumber(tracker.gatherRotation) or 0) + 1
            tracker.gatherRotation = nextRot
            nav.persistSet(r, "gather_rotation", nextRot)
            if st.selectedPrioritized then
                tracker.lastShortageResource = nil
                nav.persistDelete(r, "last_shortage_resource")
                nav.persistDelete(r, "last_shortage_ts")
            end
            st.dispatchedInVisit = st.dispatchedInVisit + 1
            st.lastDispatchRound = (r and tonumber(r._round)) or (tracker and tracker.totalRounds) or 0
            st.lastDispatchWasBeast = (st.beastSelected or searchMode == "beast") == true
            if summary then
                summary.gatherDispatched = (summary.gatherDispatched or 0) + 1
                summary.worldMarchesSent = (summary.worldMarchesSent or 0) + 1
                if st.beastSelected or searchMode == "beast" then
                    summary.worldBeastHunts = (summary.worldBeastHunts or 0) + 1
                end
            end
            if st.beastSelected or searchMode == "beast" then
                r.trace("world_beast_hunt_dispatched", {
                    anchor = mDetail,
                    count = summary and summary.worldBeastHunts or st.dispatchedInVisit,
                })
            end
            r.trace("world_gather_dispatched", {
                anchor = mDetail,
                tab = st.selectedTab or "",
                prioritized = st.selectedPrioritized == true,
                count = summary and summary.gatherDispatched or st.dispatchedInVisit,
                visitMarch = st.dispatchedInVisit,
                rotation = nextRot,
            })
            local _, _, _, effectiveMaxAfter = readGatherParams(r, opts)
            if st.dispatchedInVisit < effectiveMaxAfter then
                resetPerMarch()
                return sEnter
            end
            st.exitTicks = 0
            return sExit
        end

        -- 2. Resource Mine Card (`采集`) OR Beast Attack Card (`攻击`)
        if not st.gatherTapped then
            local hasConfirmCancel = nav.findExitOrConfirmCancelAnchor(r, anchors) ~= nil
            for _, cardAnchor in ipairs({ "btn_world_gather_blue", "btn_world_beast_attack_orange", "world_beast_card_cta" }) do
                if anchors[cardAnchor] and not (hasConfirmCancel and cardAnchor == "btn_world_beast_attack_orange") then
                    local px, py, m = r.find(cardAnchor, { quiet = true })
                    if px then
                        r.resetStagnation()
                        st.gatherTapped = true
                        st.actTicks = 0
                        tracker.tapMatch(r, anchors, cardAnchor, px, py, m, delay + 950)
                        r.trace("world_gather_tap_card", { anchor = cardAnchor, marchIndex = st.dispatchedInVisit + 1 })
                        return
                    end
                end
            end
        end

        -- Wave 56.85 (Ops Wave 50 / ISS-8e1ff34b): Search-No-Result Mine-Level Step-Down (`6 -> 5 -> 4 -> ... -> 1`)!
        -- When `btn_world_search_blue` remains visible 2 ticks after submitting a search ("未找到目标" in outer frostland),
        -- step down `effectiveMineLevel - 1`, cache the reachable cap for 1h, and return to `sSearch` to re-search!
        if not st.gatherTapped and searchMode ~= "beast" and st.actTicks >= 2 then
            local searchStillOpen = (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))
                or (anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true }))
            if searchStillOpen then
                local baseTarget = select(1, readGatherParams(r, opts))
                local curSearchLvl = st.effectiveMineLevel or baseTarget
                if curSearchLvl > 1 and (st.levelStepDowns or 0) < 5 then
                    local nextLvl = curSearchLvl - 1
                    st.effectiveMineLevel = nextLvl
                    st.levelStepDowns = (st.levelStepDowns or 0) + 1
                    st.forceStepDownTaps = 1
                    st.searched = false
                    st.levelAdjusted = false
                    st.levelAdjustSteps = 0
                    st.searchTicks = 0
                    st.actTicks = 0
                    setCachedMaxMineLevel(r, st.selectedTab, nextLvl)
                    r.resetStagnation()
                    r.trace("world_gather_mine_level_stepdown", {
                        from = curSearchLvl,
                        to = nextLvl,
                        tab = st.selectedTab or "",
                        stepDowns = st.levelStepDowns,
                    })
                    return sSearch
                end
            end
        end

        st.actTicks = st.actTicks + 1
        if st.gatherTapped and st.actTicks >= 2 then
            local fullSec, fullStreak = recordQueueFullBackoff(r, readGatherCooldownSec(r, opts))
            st.exitReason = "queue_busy"
            if type(onQueueFull) == "function" then
                onQueueFull(r, fullSec, "queue_busy", fullStreak)
            end
            r.trace("world_gather_queue_busy", { dispatched = st.dispatchedInVisit, cooldownSec = fullSec, streak = fullStreak })
            st.exitTicks = 0
            return sExit
        end
        if st.actTicks >= 6 then
            st.exitTicks = 0
            return sExit
        end
        r.sleep(450)
    end)

    rt.state(sExit, function(r)
        if (tracker.marchDeployConfirmDismisses or 0) >= 1 and not st.marchDeployBlocked then
            local marchState = { dispatched = st.dispatchedInVisit }
            local mStatus, mDetail = sharedMarch.stepMarchDeploy(r, anchors, nav, tracker, marchState, {
                commit = true,
                delayMs = delay,
                labelPrefix = "world_gather",
            })
            if mStatus == "confirm_blocked" then
                local rolledBack = rollbackUnconfirmedGatherDispatch(r)
                local cdSec = math.min(readGatherCooldownSec(r, opts), 240)
                st.marchDeployBlocked = true
                st.exitReason = "march_deploy_confirm_blocked"
                if type(onConfirmBlocked) == "function" then
                    onConfirmBlocked(r, cdSec, "march_deploy_confirm_blocked")
                end
                r.trace("world_gather_march_deploy_confirm_blocked", {
                    dispatched = st.dispatchedInVisit,
                    rolledBack = rolledBack,
                    anchor = mDetail,
                    cooldownSec = cdSec,
                })
            end
        end
        if nav.isInCity(r, anchors) then
            return finishFlow(r, st.exitReason or "world_gather_complete")
        end

        st.exitLoops = st.exitLoops + 1
        if st.exitLoops >= 18 then
            return finishFlow(r, st.exitReason or "world_gather_exit_cap")
        end

        if st.dismissTries < 2
            and not (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
            and not (anchors.hero_list_sort_dropdown and r.exists("hero_list_sort_dropdown", { quiet = true }))
            and ((anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))
                or (anchors.btn_world_gather_blue and r.exists("btn_world_gather_blue", { quiet = true }))) then
            st.dismissTries = st.dismissTries + 1
            if st.dismissTries == 1 then
                r.tap(720, 620, { attach = "top", label = "world_gather_dismiss_overlay", afterMs = delay + 450 })
            else
                r.key("back", { afterMs = delay + 500 })
            end
            st.exitTicks = 0
            return
        end

        if anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }) then
            nav.confirmWildernessUnlocked(r, tracker)
            st.reachedWorld = true
            -- Wave 56.106 (Ops Wave 71 / mumu1_20261210_002701_4aa4): If `sEnter` timed out during a slow World
            -- cloud-wipe (`world_transition_timeout`) and `hud_city_btn` just appeared in `sExit` with 0 dispatched,
            -- recover ONCE cleanly back to `sEnter` instead of immediately tapping back to City empty-handed!
            if st.exitReason == "world_transition_timeout"
                and not st.transitionRecovered
                and (st.dispatchedInVisit or 0) == 0 then
                st.transitionRecovered = true
                st.exitReason = nil
                st.enterTicks = 0
                st.exitTicks = 0
                r.resetStagnation()
                r.trace("world_gather_transition_recovered", {
                    worldSwitches = st.worldSwitches,
                    exitLoops = st.exitLoops,
                })
                return sEnter
            end
            if st.cityReturnSettleTicks > 0 then
                st.cityReturnSettleTicks = st.cityReturnSettleTicks - 1
                r.heartbeat("world_gather_city_return_settle")
                r.sleep(600)
                return
            end
            if r.tapAnchor("hud_city_btn", { quiet = true, afterMs = delay + 1450 }) then
                st.cityReturnSettleTicks = 2
                st.exitTicks = 0
                return
            end
        end

        local inWorldEntryExit = (st.worldSwitches >= 1) and (not st.reachedWorld) and (not tracker.wildernessUnlockedConfirmed)
        if nav.tryBackOrClose(r, tracker, { anchors = anchors, inWorldEntry = inWorldEntryExit }) then
            if tracker.wildernessModalJustClosed or tracker.wildernessLocked then
                tracker.wildernessModalJustClosed = false
                if (not st.reachedWorld) and (not tracker.wildernessUnlockedConfirmed)
                    and (st.dispatchedInVisit or 0) == 0 then
                    st.exitReason = "wilderness_locked"
                end
            end
            st.exitTicks = 0
            return
        end

        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 10 then
            return finishFlow(r, st.exitReason or "world_gather_exit_timeout")
        end
        r.sleep(450)
    end)

    return sEnter
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "gather"` | `"world_gather"` | `"mod_gather"` ONLY):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback` -> clean City HUD or `HOMING_FAILED`)
--   Phase 1: `gather_solo_enter` (City -> World Map -> Search Magnifier -> Resource/Beast Tab -> Search Submit -> Node Card)
--   Phase 2: `gather_solo_act` (`shared_march.stepMarchDeploy(..., { commit = true })` with `captureEvidence("gather_before_commit")`)
--   Phase 3: `gather_homing_exit` (mandatory Post-Homing via `hud_city_btn` cleanly back to City HUD -> `SUCC_EXIT (gather_solo_complete)`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10

    local sHoming = "homing_to_city"
    local sEnter = "gather_solo_enter"
    local sAct = "gather_solo_act"
    local sExit = "gather_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        worldSwitches = 0,
        tabSelected = false,
        levelAdjusted = false,
        levelAdjustSteps = 0,
        levelSimDelta = 0,
        searched = false,
        waitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
        march = { dispatched = 0, searched = false },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.worldSwitches = 0
        st.tabSelected = false
        st.levelAdjusted = false
        st.levelAdjustSteps = 0
        st.levelSimDelta = 0
        st.searched = false
        st.waitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
        st.march.dispatched = 0
        st.march.searched = false
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps, arrowless splash key:back fallback!).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.worldSwitches = 0
            st.tabSelected = false
            st.searched = false
            st.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("gather_pre_homing_city", { phase = "phase0" })
            end
            r.trace("gather_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("gather_homing_failed", { steps = st.homingSteps })
            r.fail("HOMING_FAILED")
            return
        end

        local _, exitTag = sharedMarch.exitToCity(r, anchors, nav, tracker, { delayMs = delay })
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

    -- Phase 1: Entry Driver -> City -> World Map -> Search -> Resource/Beast Tab -> Search Submit -> Node CTA -> March Deploy.
    rt.state(sEnter, function(r)
        if sharedMarch.isWildernessLocked(r, anchors, tracker) then
            st.outcome = "wilderness_locked"
            st.exitSteps = 0
            return sExit
        end
        if sharedMarch.isMarchQueueFull(r, anchors, tracker)
            or select(1, sharedMarch.isMarchSpendHazard(r, anchors, opts)) then
            return sAct
        end
        if sharedMarch.isMarchDeployScreen(r, anchors) then
            st.waitTicks = 0
            return sAct
        end

        if nav.isInCity(r, anchors) then
            if st.worldSwitches >= 2 then
                st.outcome = "wilderness_locked"
                st.exitSteps = 0
                return sExit
            end
            if anchors.hud_world_btn
                and r.tapAnchor("hud_world_btn", { quiet = true, afterMs = delay + 1100 }) then
                st.worldSwitches = st.worldSwitches + 1
                st.waitTicks = 0
                tracker.inWildernessEntry = true
                tracker.lastWorldSwitchTs = os.time()
                r.resetStagnation()
                r.trace("gather_solo_enter_world", { attempt = st.worldSwitches })
                return
            end
            st.outcome = "wilderness_locked"
            st.exitSteps = 0
            return sExit
        end

        -- Select Resource or Beast tab inside World Search drawer before submitting search (honoring Wave 50 params!)
        local onSearchPanel = (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))
            or (anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true }))
        if onSearchPanel then
            local targetMineLevel, resourcePriority = readGatherParams(r, opts)
            if not st.tabSelected then
                local soloTabs = {}
                local prioTab = resourcePriority ~= "auto_balanced" and SHORTAGE_TAB_MAP[resourcePriority] or nil
                if prioTab then soloTabs[#soloTabs + 1] = prioTab end
                for _, tk in ipairs({ "world_search_tab_coal", "world_search_tab_wood", "world_search_tab_meat", "world_search_tab_iron", "world_search_tab_beast" }) do
                    if tk ~= prioTab then soloTabs[#soloTabs + 1] = tk end
                end
                for _, tk in ipairs(soloTabs) do
                    if anchors[tk] and r.tapAnchor(tk, { quiet = true, afterMs = delay + 500 }) then
                        st.tabSelected = true
                        st.waitTicks = 0
                        r.resetStagnation()
                        r.trace("gather_solo_select_tab", {
                            tab = tk,
                            targetMineLevel = targetMineLevel,
                            resourcePriority = resourcePriority,
                        })
                        return
                    end
                end
                st.tabSelected = true
            end
            if stepAdjustMineLevel(r, st, targetMineLevel, delay) then
                st.waitTicks = 0
                return
            end
        end

        local navStatus = sharedMarch.stepRallyJoinOrSearch(r, anchors, nav, tracker, st.march, { delayMs = delay })
        if navStatus == "on_deploy" or navStatus == "march_queue_full" or navStatus == "hazard_blocked" then
            st.waitTicks = 0
            return sAct
        elseif navStatus == "wilderness_locked" then
            st.outcome = "wilderness_locked"
            st.exitSteps = 0
            return sExit
        elseif navStatus == "node_tapped" then
            st.waitTicks = 0
            return sAct
        elseif navStatus == "search_submitted" or navStatus == "search_opened" then
            st.waitTicks = 0
            return
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 5 then
            st.outcome = "gather_no_target"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 2: Safe March Deploy via `shared_march.stepMarchDeploy(..., { commit = true })`!
    rt.state(sAct, function(r)
        local gatherCdSec = readGatherCooldownSec(r, opts)
        local status, detail = sharedMarch.stepMarchDeploy(r, anchors, nav, tracker, st.march, {
            commit = true,
            delayMs = delay,
            queueFullCooldownSec = gatherCdSec,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "gather_solo",
        })
        if status == "dry_commit" or status == "dispatched" or status == "march_queue_full"
            or status == "wilderness_locked" or status == "hazard_blocked" or status == "confirm_blocked" then
            st.outcome = status
            r.trace("gather_solo_act_finish", {
                outcome = status,
                detail = detail,
                dispatched = st.march.dispatched,
                cooldownSec = gatherCdSec,
            })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "gather_no_target"
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 3: Post-Homing -> exit March Deploy + World Map (`hud_city_btn`) cleanly back to City HUD -> SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            local dispatchedCount = st.march.dispatched
            local gatherCdSec = readGatherCooldownSec(r, opts)
            tracker.inWildernessEntry = false
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("gather_post_homing_city", { outcome = finalOutcome, dispatched = dispatchedCount })
            end
            r.trace("gather_solo_done", {
                outcome = finalOutcome,
                dispatched = dispatchedCount,
                cooldownSec = gatherCdSec,
            })
            resetSoloState()
            r.succeed("gather_solo_complete:" .. tostring(finalOutcome) .. ":cd=" .. tostring(gatherCdSec))
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            tracker.inWildernessEntry = false
            r.trace("gather_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        local _, exitTag = sharedMarch.exitToCity(r, anchors, nav, tracker, { delayMs = delay })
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
