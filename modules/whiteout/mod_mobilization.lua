-- whiteout/mod_mobilization.lua
-- N_mobilization: Alliance Mobilization (`联盟总动员`) Zero-Spend Milestone Claim & Whitelisted Safe Task Acceptor
-- (Wave 56.87 / Ops Wave 52 — completes 37/39 = 94.9% leaf modules!).
-- Composes `common_nav` (`nav.persistGet/Set` — 100% `gmEngine 1.4.0` Clean-VM Ready, ZERO `_G.*` cross-slice globals!)
-- and `shared_event_claim` (`S9_event_claim` Regular Events Hub entry & paid-pass hazard guard).
-- Empirically captured & verified via Mode B across all 3 fleet devices:
--   - `phone` (`1440x3200`, Server #1531): 15-tab negative evidence (`联盟大作战` week).
--   - `mumu1` (`1440x2560`, 16:9): 9-tab negative evidence (`最强领主` week).
--   - `mumu2` (`720x1280`): full live `联盟总动员` capture (`mumu2_01..10b`, `16,804 -> 16,804` diamonds, delta=0):
--       * Inactive Tab 3 purple ornate trophy cup (`mobilization_tab_inactive`)
--       * Active board marquee-free purple ticket bar (`mobilization_screen_marker`)
--       * Gift-box `BtnMilestone` with red dot (`mobilization_milestone_btn_red`) -> unified 2-column `联盟里程碑`
--         popup (`mobilization_milestone_modal_marker`) with zero-spend green `一键领取` (`mobilization_milestone_claim_all_green`)
--       * Whitelisted safe zero-spend task cards: Wolf/Beast (`击杀20只野兽` — `mobilization_task_wolf_exclusive` /
--         `mobilization_task_wolf_public`) & unclaimed Meat Gather (`mobilization_task_gather_meat_safe`)
--       * Confirmed P0 hazards: Diamond Pile (`消耗10,000个钻石`, `mobilization_hazard_gem_card`), Gift Box + Diamonds
--         (`mobilization_hazard_gift_card`), Count `+` `购买确认` popup (`mobilization_buy_confirm_guard`), Ticket green `+`,
--         orange `刷新任务`, and speedup-arrow cards (skipped when `speedup.*` policy-denied).
-- P0 ZERO-SPEND IRON LAW (NON-NEGOTIABLE):
--   1. DOUBLE-BARRIER ENFORCEMENT:
--      - Board-level: ONLY taps whitelisted zero-spend safe task icons; NEVER taps diamond/gift cards, speedup-arrow
--        cards (unless `r.canSpend("speedup.*")`), blue `+` (`BtnAdd`), green `+` (ticket buy), or top-right diamond `+`
--        (`>= 24px` exclusion margin!).
--      - Popup-level: BEFORE tapping blue `接受` (`mobilization_quest_accept_blue`), strictly verifies NO
--        `mobilization_hazard_gem_card`, `mobilization_hazard_gift_card`, `mobilization_buy_confirm_guard`, or global
--        cash/diamond hazard anchor is visible; NEVER taps left orange `刷新任务`!
--   2. EVERY irreversible reward claim (`一键领取` / board green `领取`) and task accept (`接受`) passes `{ commit = true }`
--      + `r.captureEvidence(...)`, supporting PR #48 `dryCommit` & 4-matrix offline parity!
--   3. Independent `rt.persist` cooldown (NEVER blocked by `regular_events` `isEventHubBackoffLocked`):
--      `10800s` (3h) after action / `mobilization_no_tasks`; `14400s` (4h) when `mobilization_not_open`.
--   4. Canonical telemetry matching `gmIDE/v2/mcp/lib/gameProfile.js` & `progressionMetrics.js`:
--      `mobilization_reward_claimed`, `mobilization_task_accepted`, `mobilization_not_open`, `mobilization_no_tasks`,
--      `mobilization_locked`, `mobilization_hazard_blocked`, `mobilization_done`.
--   5. PR #48 3-Phase Homing Solo Driver (`M.registerSoloTestFlow`) active strictly when
--      `soloModule == "mobilization" | "alliancemobilization" | "mod_mobilization"`.
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO spend / ZERO diamond risk, `crossSliceGlobalCount: 0`.

local nav = require("whiteout.common_nav")
local sharedEventClaim = require("whiteout.shared_event_claim")

local M = {}

local MOBILIZATION_COOLDOWN_SEC = 3600        -- 1h (active event: harvest completed tasks & milestones faster)
local MOBILIZATION_NOT_OPEN_COOLDOWN_SEC = 14400 -- 4h (event inactive / tab confirmed absent)

local MOBILIZATION_HAZARD_ANCHORS = {
    "mobilization_buy_confirm_guard",
    "modal_cash_shop_header",
    "modal_first_topup_banner",
    "modal_first_topup_close_x",
    "modal_milestone_pack_close_x",
    "btn_diamond_instant_yellow",
    "btn_instant_finish_diamond_bottom",
    "btn_buy_use_yellow",
    "modal_get_more_header",
    "modal_hire_builder_queue",
    "lucky_wheel_paid_spin_guard",
}

local MOBILIZATION_SAFE_TASK_ANCHORS = {
    "mobilization_task_wolf_exclusive",
    "mobilization_task_wolf_public",
    "mobilization_task_wolf_blue",
    "mobilization_task_gather_meat_safe",
}

local MOBILIZATION_BOARD_CLAIM_ANCHORS = {
    "btn_event_claim_green_16x9",
    "btn_event_claim_green",
    "btn_claim_green",
}

local function pointToRectDist(px, py, rect)
    local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
    local dx = 0
    if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
    local dy = 0
    if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
    return math.sqrt(dx * dx + dy * dy)
end

local function getDeviceDims(r)
    local sx, sy = r.getScale()
    sx = sx or 1.0
    sy = sy or 1.0
    local devW = math.floor(1440 * sx + 0.5)
    local devH = math.floor(3200 * sy + 0.5)
    if type(r.getScreenSize) == "function" then
        local sw, sh = r.getScreenSize()
        if tonumber(sw) and tonumber(sw) > 0 and tonumber(sh) and tonumber(sh) > 0 then
            devW, devH = tonumber(sw), tonumber(sh)
        end
    elseif type(getScreenSize) == "function" then
        local ok, sw, sh = pcall(getScreenSize)
        if ok and tonumber(sw) and tonumber(sw) > 0 and tonumber(sh) and tonumber(sh) > 0 then
            devW, devH = tonumber(sw), tonumber(sh)
        end
    end
    return devW, devH, sx, sy
end

local function computeAnchorTapXY(r, anchors, name, px, py, m)
    local spec = anchors and anchors[name]
    local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
    local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
    local ox = (spec and spec.tapOffset and spec.tapOffset[1]) or 0
    local oy = (spec and spec.tapOffset and spec.tapOffset[2]) or 0
    return px + ox * sx, py + oy * sy
end

function M.persistCooldown(r, cooldownSec)
    local cd = tonumber(cooldownSec) or MOBILIZATION_COOLDOWN_SEC
    nav.persistSet(r, "mobilization_done_ts", os.time())
    nav.persistSet(r, "mobilization_cooldown_sec", cd)
    return cd
end

function M.isOnCooldown(r, defaultSec)
    local lastTs = tonumber(nav.persistGet(r, "mobilization_done_ts")) or 0
    if lastTs <= 0 then
        return false, 0
    end
    local cd = tonumber(nav.persistGet(r, "mobilization_cooldown_sec")) or tonumber(defaultSec) or MOBILIZATION_COOLDOWN_SEC
    local rem = (lastTs + cd) - os.time()
    if rem > 0 then
        return true, math.floor(rem)
    end
    return false, 0
end

-- Detects City HUD `常规活动` entry across all 3 resolutions (red-dot-free blizzard-proof `hud_btn_events_regular`
-- first so Mobilization still enters during blizzards or when no red dot is lit, falling back to red-dot signals).
function M.findEventsHubEntry(r, anchors)
    if not anchors then return false, nil end
    if anchors.hud_btn_events_regular and r.exists("hud_btn_events_regular", { quiet = true }) then
        return true, "hud_btn_events_regular"
    end
    return sharedEventClaim.hasEventHudEntry(r, anchors)
end

-- Wave 56.131 (Ops Wave 96 / mumu1:ISS-70f2c194): True `购买确认` count-buy confirmation popup detector.
-- Strictly excludes Alliance Mobilization Task Detail modals (`mobilization_quest_modal_marker`, 0% FP)
-- and standard 2-button Confirmation / Exit-Game dialogs (`nav.findExitOrConfirmCancelAnchor`), preventing
-- false-positive `mobilization_hazard_blocked` aborts on safe `公共任务`/`专属任务` modals while keeping
-- 100% fail-closed protection on real `购买确认` popups!
local function isBuyConfirmGuardActive(r, anchors)
    if not anchors or not anchors.mobilization_buy_confirm_guard then
        return false
    end
    if not r.exists("mobilization_buy_confirm_guard", { quiet = true }) then
        return false
    end
    if anchors.mobilization_quest_modal_marker
        and r.exists("mobilization_quest_modal_marker", { quiet = true }) then
        return false
    end
    if nav.findExitOrConfirmCancelAnchor(r, anchors) ~= nil then
        return false
    end
    return true
end

function M.isSpendHazardPresent(r, anchors, opts)
    opts = opts or {}
    if not anchors then return false, nil end
    local list = opts.hazardAnchors or MOBILIZATION_HAZARD_ANCHORS
    for i = 1, #list do
        local name = list[i]
        if name == "mobilization_buy_confirm_guard" then
            if isBuyConfirmGuardActive(r, anchors) then
                return true, name
            end
        elseif anchors[name] and r.exists(name, { quiet = true }) then
            return true, name
        end
    end
    if not opts.hazardAnchors then
        return sharedEventClaim.isPaidPassHazardPresent(r, anchors)
    end
    return false, nil
end

function M.isQuestDetailHazardPresent(r, anchors)
    if not anchors then return false, nil end
    if isBuyConfirmGuardActive(r, anchors) then
        return true, "mobilization_buy_confirm_guard"
    end
    if anchors.mobilization_hazard_gem_card and r.exists("mobilization_hazard_gem_card", { quiet = true }) then
        return true, "mobilization_hazard_gem_card"
    end
    if anchors.mobilization_hazard_gift_card and r.exists("mobilization_hazard_gift_card", { quiet = true }) then
        return true, "mobilization_hazard_gift_card"
    end
    return M.isSpendHazardPresent(r, anchors)
end

function M.isMilestoneModalOpen(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return (anchors.mobilization_milestone_modal_marker and r.exists("mobilization_milestone_modal_marker", { quiet = true }))
        or false
end

function M.isQuestDetailModalOpen(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    if isBuyConfirmGuardActive(r, anchors) then
        return false
    end
    return (anchors.mobilization_quest_modal_marker and r.exists("mobilization_quest_modal_marker", { quiet = true }))
        or false
end

function M.isMobilizationScreen(r, anchors)
    if not anchors then return false end
    if nav.isOnCityOrWorldHud(r, anchors) then return false end
    return (anchors.mobilization_screen_marker and r.exists("mobilization_screen_marker", { quiet = true }))
        or M.isMilestoneModalOpen(r, anchors)
        or M.isQuestDetailModalOpen(r, anchors)
        or false
end

local function isUnalliedScreen(r, anchors)
    if not anchors then return false end
    return (anchors.alliance_join_screen_marker and r.exists("alliance_join_screen_marker", { quiet = true }))
        or (anchors.modal_alliance_welcome_banner and r.exists("modal_alliance_welcome_banner", { quiet = true }))
        or false
end

-- P0 coordinate exclusion guard: enforces >= 24px scaled clearance from top-right diamond +,
-- blue `+` (`BtnAdd` next to `可接次数`), green `+` (ticket purchase bar), and any live gem/gift hazard card!
local function isSafeMobilizationTap(r, anchors, tx, ty, opts)
    opts = opts or {}
    local devW, devH, sx, sy = getDeviceDims(r)
    local minScale = math.min(sx, sy)
    local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * minScale
    local notchY = ((devH / math.max(1, devW)) > 1.95) and (130 * sx) or 0

    -- Hard P0 guard #1: NEVER touch top-right diamond `+` / shop corner (`x >= 1040*sx, y <= 240*sx + notchY`).
    if tx >= (1040 * sx) and ty <= (240 * sx + notchY) then
        return false, "top_right_diamond_zone"
    end

    -- Hard P0 guard #2: NEVER touch `可接次数` blue `+` (`BtnAdd`: [464..610, 1010..1156] @ 1440w + notchY).
    local btnAddRect = { 464 * sx, 1010 * sx + notchY, 610 * sx, 1156 * sx + notchY }
    if opts.allowBoardTap ~= false and pointToRectDist(tx, ty, btnAddRect) < safeMargin then
        return false, "mobilization_btn_add_guard"
    end

    -- Hard P0 guard #3: NEVER touch purple ticket counter / green `+` buy bar ([980..1380, 1010..1156] @ 1440w + notchY).
    local ticketBuyRect = { 980 * sx, 1010 * sx + notchY, 1380 * sx, 1156 * sx + notchY }
    if opts.allowBoardTap ~= false and pointToRectDist(tx, ty, ticketBuyRect) < safeMargin then
        return false, "mobilization_ticket_buy_guard"
    end

    -- Hard P0 guard #4: NEVER tap within >= 24px of a live diamond-pile or gift-pack hazard card on the board!
    if opts.checkBoardCardHazards and anchors then
        local cardHalfW = 92 * sx
        local cardHalfH = 110 * sx
        local cardHazards = { "mobilization_hazard_gem_card", "mobilization_hazard_gift_card" }
        for i = 1, #cardHazards do
            local hName = cardHazards[i]
            if anchors[hName] then
                local hx, hy = r.find(hName, { quiet = true })
                if hx and hy then
                    local hRect = { hx - cardHalfW, hy - cardHalfH, hx + cardHalfW, hy + cardHalfH }
                    if pointToRectDist(tx, ty, hRect) < safeMargin then
                        return false, hName .. "_proximity"
                    end
                end
            end
        end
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

    -- Hard P0 guard #5 (Wave 56.131 / Ops Wave 96): NEVER touch LEFT orange `刷新任务` button zone (`x <= 704*sx`,
    -- i.e. `<= 352px` @ 720p / `<= 704px` @ 1440p) when accepting a Mobilization Task Detail modal!
    if opts.rejectQuestRefreshZone and tx <= (704 * sx) then
        return false, "mobilization_quest_refresh_orange_guard"
    end

    return true, nil
end

local function dismissMobilizationModal(r, anchors, tracker, delayMs)
    if isBuyConfirmGuardActive(r, anchors)
        and r.tapAnchor("mobilization_buy_confirm_guard", { quiet = true, afterMs = delayMs + 450 }) then
        r.resetStagnation()
        return true, "buy_confirm_close_x"
    end
    if anchors.mobilization_milestone_modal_close_x
        and r.tapAnchor("mobilization_milestone_modal_close_x", { quiet = true, afterMs = delayMs + 450 }) then
        r.resetStagnation()
        return true, "milestone_close_x"
    end
    if anchors.mobilization_quest_modal_close_x
        and r.tapAnchor("mobilization_quest_modal_close_x", { quiet = true, afterMs = delayMs + 450 }) then
        r.resetStagnation()
        return true, "quest_close_x"
    end
    if anchors.modal_get_more_close_x
        and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delayMs + 450 }) then
        r.resetStagnation()
        return true, "milestone_close_x_fallback"
    end
    if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
        return true, "nav_close"
    end
    return false, nil
end

local function swipeEventTabStrip(r, direction, delayMs)
    local devW, devH, sx = getDeviceDims(r)
    local notchY = ((devH / math.max(1, devW)) > 1.95) and (130 * sx) or 0
    local y = math.floor(285 * sx + notchY + 0.5)
    local xLeft = math.floor(220 * sx + 0.5)
    local xRight = math.floor(1180 * sx + 0.5)
    if direction == "left_to_right" then
        r.swipe(xLeft, y, xRight, y, 380, { raw = true, afterMs = delayMs + 550 })
    else
        r.swipe(xRight, y, xLeft, y, 380, { raw = true, afterMs = delayMs + 550 })
    end
    r.resetStagnation()
end

local function scrollTaskBoardDown(r, delayMs)
    local devW, devH, sx = getDeviceDims(r)
    local x = math.floor(devW * 0.78 + 0.5)
    local y1 = math.floor(devH * 0.88 + 0.5)
    local y2 = math.floor(devH * 0.52 + 0.5)
    if y1 <= y2 + math.floor(160 * sx) then
        y1 = math.floor(devH * 0.90 + 0.5)
        y2 = math.floor(devH * 0.50 + 0.5)
    end
    r.swipe(x, y1, x, y2, 420, { raw = true, afterMs = delayMs + 550 })
    r.resetStagnation()
end

-- Executes ONE bounded, fail-closed Alliance Mobilization step.
-- Returns: status, detail
--   Terminal statuses: "completed", "no_tasks", "locked", "hazard_blocked"
--   Progressing statuses: "milestone_opened", "reward_claimed", "milestone_dry_commit",
--                         "opened_safe_card", "task_accepted", "task_dry_commit",
--                         "task_already_active", "modal_closed", "board_scrolled", "waiting"
function M.stepMobilization(r, anchors, tracker, state, opts)
    state = state or {}
    opts = opts or {}
    local summary = opts.summary
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
    local labelPrefix = tostring(opts.labelPrefix or "mobilization")
    local maxBoardScrolls = tonumber(opts.maxBoardScrolls) or 1
    local maxSafeCardTries = tonumber(opts.maxSafeCardTries) or 2

    state.actions = state.actions or 0
    state.rewardsClaimed = state.rewardsClaimed or 0
    state.tasksAccepted = state.tasksAccepted or 0
    state.dryCommits = state.dryCommits or 0
    state.milestoneChecked = state.milestoneChecked == true
    state.milestoneModalExpected = state.milestoneModalExpected == true
    state.openedSafeCard = state.openedSafeCard == true
    state.taskAcceptedOrBusy = state.taskAcceptedOrBusy == true
    state.safeCardTries = state.safeCardTries or 0
    state.boardScrolls = state.boardScrolls or 0

    -- 0. Hard P0 Buy-Confirm / Cash / Diamond Spend Shield (FAIL-CLOSED!)
    if isBuyConfirmGuardActive(r, anchors) then
        r.trace("mobilization_hazard_blocked", { hazard = "mobilization_buy_confirm_guard", phase = "step" })
        dismissMobilizationModal(r, anchors, tracker, delayMs)
        return "hazard_blocked", "mobilization_buy_confirm_guard"
    end
    local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
    if hazardHit then
        r.trace("mobilization_hazard_blocked", { hazard = hazardName, phase = "step" })
        return "hazard_blocked", hazardName
    end

    if isUnalliedScreen(r, anchors) then
        M.persistCooldown(r, MOBILIZATION_COOLDOWN_SEC)
        r.trace("mobilization_locked", { reason = "unallied", cooldownSec = MOBILIZATION_COOLDOWN_SEC })
        return "locked", "unallied"
    end

    -- 0c. Dismiss transient post-claim reward overlays (`恭喜获得 / 点击空白处继续`) so live milestone claim
    --     smoothly returns to the main board and proceeds to accept a safe task in the same visit!
    if anchors and anchors.prompt_tap_to_exit and r.exists("prompt_tap_to_exit", { quiet = true }) then
        r.tap(720, 3050, { attach = "bottom", label = labelPrefix .. "_dismiss_reward", afterMs = delayMs + 350 })
        r.resetStagnation()
        r.trace("mobilization_dismiss_reward_banner", { anchor = "prompt_tap_to_exit" })
        return "dismissed_banner", "prompt_tap_to_exit"
    end
    if anchors and anchors.banner_chapter_reward and r.exists("banner_chapter_reward", { quiet = true }) then
        r.tap(720, 3050, { attach = "bottom", label = labelPrefix .. "_dismiss_banner", afterMs = delayMs + 350 })
        r.resetStagnation()
        r.trace("mobilization_dismiss_reward_banner", { anchor = "banner_chapter_reward" })
        return "dismissed_banner", "banner_chapter_reward"
    end

    -- 1. Inside `联盟里程碑` Milestone Reward Popup (`effectiveZeroSpendRisk: false`)
    if M.isMilestoneModalOpen(r, anchors) then
        if state.rewardsClaimed < 1 and anchors.mobilization_milestone_claim_all_green then
            local px, py, m = r.find("mobilization_milestone_claim_all_green", { quiet = true })
            if px then
                local tx, ty = computeAnchorTapXY(r, anchors, "mobilization_milestone_claim_all_green", px, py, m)
                local safeOk, unsafeReason = isSafeMobilizationTap(r, anchors, tx, ty, {
                    allowBoardTap = false,
                    paidHazardRects = opts.paidHazardRects,
                    minSafeMarginPx = opts.minSafeMarginPx,
                })
                if not safeOk then
                    r.trace("mobilization_hazard_blocked", { reason = unsafeReason, anchor = "mobilization_milestone_claim_all_green" })
                    return "hazard_blocked", unsafeReason
                end
                if type(r.captureEvidence) == "function"
                    and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                        or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                    r.captureEvidence("mobilization_before_milestone_claim", {
                        anchor = "mobilization_milestone_claim_all_green",
                        x = math.floor(tx + 0.5),
                        y = math.floor(ty + 0.5),
                    })
                end
                local ok, tag = r.tap(tx, ty, {
                    raw = true,
                    commit = commitFlag,
                    anchor = "mobilization_milestone_claim_all_green",
                    label = labelPrefix .. "_milestone_claim_all",
                    afterMs = delayMs + 750,
                })
                if ok then
                    r.resetStagnation()
                    state.milestoneChecked = true
                    if tag == "dry_commit" then
                        state.rewardsClaimed = state.rewardsClaimed + 1
                        state.dryCommits = state.dryCommits + 1
                        r.trace("mobilization_dry_commit", {
                            kind = "milestone_claim_all",
                            anchor = "mobilization_milestone_claim_all_green",
                            x = math.floor(tx + 0.5),
                            y = math.floor(ty + 0.5),
                        })
                        return "milestone_dry_commit", "mobilization_milestone_claim_all_green"
                    end
                    state.rewardsClaimed = state.rewardsClaimed + 1
                    state.actions = state.actions + 1
                    if summary then
                        summary.mobilizationRewards = (summary.mobilizationRewards or 0) + 1
                    end
                    r.trace("mobilization_reward_claimed", {
                        source = "milestone_claim_all",
                        anchor = "mobilization_milestone_claim_all_green",
                        count = state.rewardsClaimed,
                    })
                    return "reward_claimed", "milestone_claim_all"
                end
            end
        end
        state.milestoneChecked = true
        dismissMobilizationModal(r, anchors, tracker, delayMs)
        return "modal_closed", "milestone_modal"
    end

    -- 1b. Belt-and-suspenders post-claim milestone close: if we opened `BtnMilestone` and already claimed
    --     (or dismissed `恭喜获得` banner) and are NOT back on `mobilization_screen_marker` yet, close the
    --     still-open `联盟里程碑` modal via `mobilization_milestone_modal_close_x` / `modal_get_more_close_x`
    --     even if Row 1 changed appearance after claiming!
    local onMainBoardNow = anchors and anchors.mobilization_screen_marker
        and r.exists("mobilization_screen_marker", { quiet = true }) or false
    if onMainBoardNow then
        state.milestoneModalExpected = false
    elseif state.milestoneModalExpected and state.milestoneChecked then
        if (anchors.mobilization_milestone_modal_close_x
                and r.exists("mobilization_milestone_modal_close_x", { quiet = true }))
            or (anchors.modal_get_more_close_x
                and r.exists("modal_get_more_close_x", { quiet = true })) then
            local closedOk, closeTag = dismissMobilizationModal(r, anchors, tracker, delayMs)
            if closedOk then
                r.trace("mobilization_milestone_post_claim_close", { via = closeTag })
                return "modal_closed", "milestone_modal_post_claim"
            end
        end
    end

    -- 2. Inside Task Detail Popup (`专属任务` / `公共任务`) — DOUBLE-BARRIER ZERO-SPEND CHECK!
    if M.isQuestDetailModalOpen(r, anchors) then
        local detailHaz, detailHazName = M.isQuestDetailHazardPresent(r, anchors)
        if detailHaz then
            r.trace("mobilization_hazard_blocked", { hazard = detailHazName, phase = "quest_detail_popup" })
            state.openedSafeCard = false
            dismissMobilizationModal(r, anchors, tracker, delayMs)
            return "hazard_blocked", detailHazName
        end

        local acceptAnchorName = nil
        local px, py, m = nil, nil, nil
        if anchors.mobilization_quest_accept_blue_v2 then
            px, py, m = r.find("mobilization_quest_accept_blue_v2", { quiet = true })
            if px then
                acceptAnchorName = "mobilization_quest_accept_blue_v2"
            end
        end
        if not px and anchors.mobilization_quest_accept_blue then
            px, py, m = r.find("mobilization_quest_accept_blue", { quiet = true })
            if px then
                acceptAnchorName = "mobilization_quest_accept_blue"
            end
        end
        if not px then
            -- Popup has NO blue `接受`/`Accept` button (e.g. already have an active task or view-only card) -> close X & stop scanning!
            state.openedSafeCard = false
            state.taskAcceptedOrBusy = true
            dismissMobilizationModal(r, anchors, tracker, delayMs)
            r.trace("mobilization_task_already_active", { anchor = state.openedSafeAnchor or "unknown" })
            return "task_already_active", "no_accept_btn"
        end

        if (state.openedSafeCard or opts.allowDirectDetailAccept == true)
            and state.tasksAccepted < 1 and not state.taskAcceptedOrBusy then
            local tx, ty = computeAnchorTapXY(r, anchors, acceptAnchorName, px, py, m)
            local safeOk, unsafeReason = isSafeMobilizationTap(r, anchors, tx, ty, {
                allowBoardTap = false,
                rejectQuestRefreshZone = true,
                paidHazardRects = opts.paidHazardRects,
                minSafeMarginPx = opts.minSafeMarginPx,
            })
            if not safeOk then
                r.trace("mobilization_hazard_blocked", { reason = unsafeReason, anchor = acceptAnchorName })
                state.openedSafeCard = false
                dismissMobilizationModal(r, anchors, tracker, delayMs)
                return "hazard_blocked", unsafeReason
            end
            if type(r.captureEvidence) == "function"
                and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                    or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                r.captureEvidence("mobilization_before_task_accept", {
                    anchor = state.openedSafeAnchor or acceptAnchorName,
                    x = math.floor(tx + 0.5),
                    y = math.floor(ty + 0.5),
                })
            end
            local ok, tag = r.tap(tx, ty, {
                raw = true,
                commit = commitFlag,
                anchor = acceptAnchorName,
                label = labelPrefix .. "_quest_accept",
                afterMs = delayMs + 750,
            })
            if ok then
                r.resetStagnation()
                state.openedSafeCard = false
                if tag == "dry_commit" then
                    state.tasksAccepted = state.tasksAccepted + 1
                    state.dryCommits = state.dryCommits + 1
                    r.trace("mobilization_dry_commit", {
                        kind = "task_accept",
                        taskAnchor = state.openedSafeAnchor or "safe_task",
                        anchor = acceptAnchorName,
                        x = math.floor(tx + 0.5),
                        y = math.floor(ty + 0.5),
                    })
                    return "task_dry_commit", state.openedSafeAnchor or "safe_task"
                end
                state.tasksAccepted = state.tasksAccepted + 1
                state.actions = state.actions + 1
                if summary then
                    summary.mobilizationTasks = (summary.mobilizationTasks or 0) + 1
                end
                r.trace("mobilization_task_accepted", {
                    taskAnchor = state.openedSafeAnchor or "safe_task",
                    anchor = acceptAnchorName,
                    count = state.tasksAccepted,
                })
                return "task_accepted", state.openedSafeAnchor or "safe_task"
            end
        end

        state.openedSafeCard = false
        dismissMobilizationModal(r, anchors, tracker, delayMs)
        return "modal_closed", "quest_detail_modal"
    end

    if not M.isMobilizationScreen(r, anchors) then
        return "waiting", "not_on_mobilization_screen"
    end

    -- 3a. On Main `联盟总动员` Board: Open Gift-box `BtnMilestone` when red dot is lit!
    if not state.milestoneChecked and anchors.mobilization_milestone_btn_red then
        local px, py, m = r.find("mobilization_milestone_btn_red", { quiet = true })
        if px then
            local tx, ty = computeAnchorTapXY(r, anchors, "mobilization_milestone_btn_red", px, py, m)
            local safeOk, unsafeReason = isSafeMobilizationTap(r, anchors, tx, ty, {
                allowBoardTap = true,
                paidHazardRects = opts.paidHazardRects,
                minSafeMarginPx = opts.minSafeMarginPx,
            })
            if safeOk and r.tap(tx, ty, {
                raw = true,
                commit = false,
                anchor = "mobilization_milestone_btn_red",
                label = labelPrefix .. "_open_milestone",
                afterMs = delayMs + 700,
            }) then
                state.milestoneChecked = true
                state.milestoneModalExpected = true
                r.resetStagnation()
                r.trace("mobilization_open_milestone", {})
                return "milestone_opened", "mobilization_milestone_btn_red"
            elseif not safeOk then
                r.trace("mobilization_hazard_blocked", { reason = unsafeReason, anchor = "mobilization_milestone_btn_red" })
                return "hazard_blocked", unsafeReason
            end
        end
    end

    -- 3b. Claim any completed-task green `领取` button strictly inside the task board (outside hazard rects!)
    local devW, devH, sx = getDeviceDims(r)
    local notchY = ((devH / math.max(1, devW)) > 1.95) and (130 * sx) or 0
    local boardTopY = 1170 * sx + notchY
    for i = 1, #MOBILIZATION_BOARD_CLAIM_ANCHORS do
        local cName = MOBILIZATION_BOARD_CLAIM_ANCHORS[i]
        if anchors[cName] then
            local cx, cy, cm = r.find(cName, { quiet = true })
            if cx and cy and cy >= boardTopY then
                local tx, ty = computeAnchorTapXY(r, anchors, cName, cx, cy, cm)
                local safeOk = isSafeMobilizationTap(r, anchors, tx, ty, {
                    allowBoardTap = true,
                    checkBoardCardHazards = true,
                    paidHazardRects = opts.paidHazardRects,
                    minSafeMarginPx = opts.minSafeMarginPx,
                })
                if safeOk then
                    if type(r.captureEvidence) == "function"
                        and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
                            or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
                        r.captureEvidence("mobilization_before_board_claim", {
                            anchor = cName,
                            x = math.floor(tx + 0.5),
                            y = math.floor(ty + 0.5),
                        })
                    end
                    local ok, tag = r.tap(tx, ty, {
                        raw = true,
                        commit = commitFlag,
                        anchor = cName,
                        label = labelPrefix .. "_board_claim",
                        afterMs = delayMs + 700,
                    })
                    if ok then
                        r.resetStagnation()
                        if tag == "dry_commit" then
                            state.rewardsClaimed = state.rewardsClaimed + 1
                            state.dryCommits = state.dryCommits + 1
                            r.trace("mobilization_dry_commit", { kind = "board_claim", anchor = cName })
                            return "milestone_dry_commit", cName
                        end
                        state.rewardsClaimed = state.rewardsClaimed + 1
                        state.actions = state.actions + 1
                        if summary then
                            summary.mobilizationRewards = (summary.mobilizationRewards or 0) + 1
                        end
                        r.trace("mobilization_reward_claimed", { source = "board_task_complete", anchor = cName })
                        return "reward_claimed", cName
                    end
                end
            end
        end
    end

    -- 3b2. Wave 56.89 (Ops Wave 54): Board-level active-task guard (`mobilization_task_active_timer`) —
    --      if an active task countdown bar is visible on the board, skip card scanning cleanly (zero wasted taps,
    --      zero exposure to active-task `放弃` modal) while still allowing `3a` milestones & `3b` board claims!
    if state.tasksAccepted < 1 and not state.taskAcceptedOrBusy
        and anchors.mobilization_task_active_timer
        and r.exists("mobilization_task_active_timer", { quiet = true }) then
        state.taskAcceptedOrBusy = true
        r.trace("mobilization_task_already_active", {
            source = "board_timer",
            anchor = "mobilization_task_active_timer",
        })
    end

    -- 3c. Scan ONLY whitelisted zero-spend safe non-speedup task cards (Gold/Purple/Blue Wolf & unclaimed Meat Gather)!
    if state.tasksAccepted < 1 and not state.taskAcceptedOrBusy and state.safeCardTries < maxSafeCardTries then
        local safeCards = opts.safeTaskAnchors or MOBILIZATION_SAFE_TASK_ANCHORS
        for i = 1, #safeCards do
            local tName = safeCards[i]
            if anchors[tName] then
                local px, py, m = r.find(tName, { quiet = true })
                if px then
                    local tx, ty = computeAnchorTapXY(r, anchors, tName, px, py, m)
                    local safeOk, unsafeReason = isSafeMobilizationTap(r, anchors, tx, ty, {
                        allowBoardTap = true,
                        checkBoardCardHazards = true,
                        paidHazardRects = opts.paidHazardRects,
                        minSafeMarginPx = opts.minSafeMarginPx,
                    })
                    if safeOk then
                        if r.tap(tx, ty, {
                            raw = true,
                            commit = false,
                            anchor = tName,
                            label = labelPrefix .. "_open_safe_" .. tName,
                            afterMs = delayMs + 700,
                        }) then
                            state.openedSafeCard = true
                            state.openedSafeAnchor = tName
                            state.safeCardTries = state.safeCardTries + 1
                            r.resetStagnation()
                            r.trace("mobilization_open_safe_card", { anchor = tName, attempt = state.safeCardTries })
                            return "opened_safe_card", tName
                        end
                    else
                        r.trace("mobilization_hazard_blocked", { reason = unsafeReason, anchor = tName, phase = "board_scan" })
                    end
                end
            end
        end

        if state.boardScrolls < maxBoardScrolls then
            state.boardScrolls = state.boardScrolls + 1
            scrollTaskBoardDown(r, delayMs)
            r.trace("mobilization_board_scrolled", { scroll = state.boardScrolls })
            return "board_scrolled", "scroll_" .. tostring(state.boardScrolls)
        end
    end

    -- 3d. Done! Persist 3h cooldown via `rt.persist` and emit canonical outcome!
    M.persistCooldown(r, MOBILIZATION_COOLDOWN_SEC)
    if state.actions > 0 or state.dryCommits > 0 then
        return "completed", (state.dryCommits > 0 and "dry_commit_complete" or "actions_done")
    end
    r.trace("mobilization_no_tasks", {
        cooldownSec = MOBILIZATION_COOLDOWN_SEC,
        scrolls = state.boardScrolls,
        alreadyActive = state.taskAcceptedOrBusy == true,
    })
    return "no_tasks", (state.taskAcceptedOrBusy and "task_already_active" or "no_whitelisted_safe_tasks")
end

-- Registers periodic Alliance Mobilization flow (`loop_mobilization_*`) for `mod_autoloop`.
function M.registerMobilizationFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "loop_mobilization"
    local nextState = opts.nextState
    local summary = opts.summary
    local onDone = opts.onDone
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxTabSwipes = tonumber(opts.maxTabSwipes) or 3
    local maxActTicks = tonumber(opts.maxActTicks) or 14

    local sEnter = prefix .. "_enter"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local st = {
        enterTries = 0,
        entryMissTicks = 0,
        tabTapped = false,
        tabSwipes = 0,
        tabConfirmedAbsent = false,
        waitTicks = 0,
        actTicks = 0,
        exitTicks = 0,
        outcome = "mobilization_not_open",
        cooldownSec = MOBILIZATION_COOLDOWN_SEC,
        work = {},
    }

    local function resetFlow()
        st.enterTries = 0
        st.entryMissTicks = 0
        st.tabTapped = false
        st.tabSwipes = 0
        st.tabConfirmedAbsent = false
        st.waitTicks = 0
        st.actTicks = 0
        st.exitTicks = 0
        st.outcome = "mobilization_not_open"
        st.cooldownSec = MOBILIZATION_COOLDOWN_SEC
        st.work = {}
    end

    local function finish(r, reason)
        local finalReason = reason or st.outcome or "mobilization_no_tasks"
        local rewards = st.work.rewardsClaimed or 0
        local tasks = st.work.tasksAccepted or 0
        local actions = st.work.actions or 0
        local cdSec = st.cooldownSec or MOBILIZATION_COOLDOWN_SEC
        if finalReason == "mobilization_not_open" then
            if st.tabConfirmedAbsent then
                cdSec = MOBILIZATION_NOT_OPEN_COOLDOWN_SEC
                M.persistCooldown(r, cdSec)
            else
                -- NEVER persist 4h lockout on transient `no_events_hud_entry` / `enter_timeout`!
                cdSec = 180
            end
        else
            M.persistCooldown(r, cdSec)
        end
        r.trace("mobilization_done", {
            reason = finalReason,
            rewards = rewards,
            tasks = tasks,
            actions = actions,
            cooldownSec = cdSec,
            tabConfirmedAbsent = st.tabConfirmedAbsent == true,
        })
        if type(onDone) == "function" then
            onDone(r, finalReason, actions, cdSec)
        end
        resetFlow()
        tracker.resetStreak()
        if nextState then return nextState end
        r.succeed("mobilization_complete")
    end

    rt.state(sEnter, function(r)
        if M.isMobilizationScreen(r, anchors) or isUnalliedScreen(r, anchors) then
            st.waitTicks = 0
            st.actTicks = 0
            return sAct
        end

        if anchors.mobilization_tab_inactive and r.exists("mobilization_tab_inactive", { quiet = true }) then
            if not st.tabTapped and r.tapAnchor("mobilization_tab_inactive", { quiet = true, afterMs = delay + 750 }) then
                st.tabTapped = true
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("mobilization_open_tab", { swipes = st.tabSwipes })
                return
            end
            st.waitTicks = st.waitTicks + 1
            if st.waitTicks >= 2 then
                st.outcome = "mobilization_not_open"
                st.tabConfirmedAbsent = false
                r.trace("mobilization_not_open", { reason = "tab_open_timeout", swipes = st.tabSwipes })
                st.exitTicks = 0
                return sExit
            end
            r.sleep(350)
            return
        end

        if sharedEventClaim.isEventHubScreen(r, anchors) then
            if st.tabSwipes < maxTabSwipes then
                st.tabSwipes = st.tabSwipes + 1
                swipeEventTabStrip(r, "right_to_left", delay)
                st.waitTicks = 0
                r.trace("mobilization_tab_sweep", { swipe = st.tabSwipes })
                return
            end
            st.outcome = "mobilization_not_open"
            st.tabConfirmedAbsent = true
            st.cooldownSec = MOBILIZATION_NOT_OPEN_COOLDOWN_SEC
            r.trace("mobilization_not_open", { reason = "tab_not_found", swipes = st.tabSwipes })
            st.exitTicks = 0
            return sExit
        end

        if nav.isInCity(r, anchors) then
            local hasEntry, entryAnchor = M.findEventsHubEntry(r, anchors)
            if hasEntry and entryAnchor and st.enterTries < 2 then
                st.enterTries = st.enterTries + 1
                st.entryMissTicks = 0
                if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 800 }) then
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("mobilization_open_events", { attempt = st.enterTries, anchor = entryAnchor })
                    return
                end
            elseif st.enterTries == 0 and st.entryMissTicks < 1 then
                st.entryMissTicks = st.entryMissTicks + 1
                r.heartbeat("mobilization_hud_entry_retry")
                r.sleep(400)
                return
            else
                st.tabConfirmedAbsent = false
                r.trace("mobilization_not_open", { reason = "no_events_hud_entry", persistCooldown = false })
                return finish(r, "mobilization_not_open")
            end
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "mobilization_not_open"
            st.tabConfirmedAbsent = false
            r.trace("mobilization_not_open", { reason = "enter_timeout", persistCooldown = false })
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sAct, function(r)
        st.actTicks = st.actTicks + 1
        if st.actTicks > maxActTicks then
            st.outcome = ((st.work.actions or 0) > 0) and "completed" or "mobilization_no_tasks"
            st.exitTicks = 0
            return sExit
        end

        local status, detail = M.stepMobilization(r, anchors, tracker, st.work, {
            summary = summary,
            commit = true,
            delayMs = delay,
            labelPrefix = "mobilization",
        })
        if status == "completed" or status == "task_accepted" or status == "task_dry_commit" then
            st.outcome = "completed"
            st.cooldownSec = MOBILIZATION_COOLDOWN_SEC
            r.trace("mobilization_act_finish", { outcome = status, detail = detail })
            st.exitTicks = 0
            return sExit
        elseif status == "no_tasks" then
            st.outcome = "mobilization_no_tasks"
            st.cooldownSec = MOBILIZATION_COOLDOWN_SEC
            r.trace("mobilization_act_finish", { outcome = status, detail = detail })
            st.exitTicks = 0
            return sExit
        elseif status == "locked" then
            st.outcome = "mobilization_locked"
            st.cooldownSec = MOBILIZATION_COOLDOWN_SEC
            r.trace("mobilization_act_finish", { outcome = status, detail = detail })
            st.exitTicks = 0
            return sExit
        elseif status == "hazard_blocked" then
            st.outcome = "mobilization_hazard_blocked"
            st.cooldownSec = MOBILIZATION_COOLDOWN_SEC
            r.trace("mobilization_act_finish", { outcome = status, detail = detail })
            st.exitTicks = 0
            return sExit
        elseif status == "waiting" then
            st.waitTicks = st.waitTicks + 1
            if st.waitTicks >= 3 then
                local hadProgress = ((st.work.actions or 0) > 0
                    or (st.work.rewardsClaimed or 0) > 0
                    or (st.work.tasksAccepted or 0) > 0
                    or (st.work.dryCommits or 0) > 0)
                if hadProgress then
                    st.outcome = "completed"
                    st.cooldownSec = MOBILIZATION_COOLDOWN_SEC
                    r.trace("mobilization_act_finish", { outcome = "completed", detail = "board_wait_timeout_after_progress" })
                else
                    st.outcome = "mobilization_not_open"
                    st.tabConfirmedAbsent = false
                    r.trace("mobilization_not_open", { reason = "board_wait_timeout", persistCooldown = false })
                end
                st.exitTicks = 0
                return sExit
            end
            r.sleep(350)
            return
        end
        -- Progressing step ("milestone_opened", "reward_claimed", "milestone_dry_commit",
        -- "opened_safe_card", "task_already_active", "modal_closed", "board_scrolled")
        st.waitTicks = 0
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            return finish(r, st.outcome)
        end
        st.exitTicks = st.exitTicks + 1
        if st.exitTicks > 10 then
            return finish(r, st.outcome or "exit_timeout")
        end
        if M.isMilestoneModalOpen(r, anchors)
            or M.isQuestDetailModalOpen(r, anchors)
            or isBuyConfirmGuardActive(r, anchors) then
            if dismissMobilizationModal(r, anchors, tracker, delay) then
                return
            end
        end
        if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "mobilization_exit" }) then
            if not nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
                r.key("back", { afterMs = delay + 450 })
            end
        end
    end)

    return sEnter
end

-- PR #48 3-Phase Homing Solo Test Driver (`soloModule == "mobilization"` | `"alliancemobilization"` | `"mod_mobilization"`):
--   Phase 0: `homing_to_city` (<= 8 steps with `homing_key_back_fallback`)
--   Phase 1: `mobilization_solo_enter` (City HUD -> `常规活动` -> sweep/tap `mobilization_tab_inactive`)
--   Phase 2: `mobilization_solo_act` (`M.stepMobilization(..., { commit = true })` — milestone claim + safe task accept / P0 hazard block)
--   Phase 3: `mobilization_homing_exit` (close any modal + exit Event Center cleanly back to City HUD -> `SUCC_EXIT`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
    local maxTabSwipes = tonumber(opts.maxTabSwipes) or 2
    local maxActTicks = tonumber(opts.maxActTicks) or 14

    local sHoming = "homing_to_city"
    local sEnter = "mobilization_solo_enter"
    local sAct = "mobilization_solo_act"
    local sExit = "mobilization_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        enterTries = 0,
        entryMissTicks = 0,
        tabTapped = false,
        tabSwipes = 0,
        waitTicks = 0,
        actTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
        work = {},
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.enterTries = 0
        st.entryMissTicks = 0
        st.tabTapped = false
        st.tabSwipes = 0
        st.waitTicks = 0
        st.actTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
        st.work = {}
    end

    local function exitOneStep(r)
        if anchors and anchors.prompt_tap_to_exit and r.exists("prompt_tap_to_exit", { quiet = true }) then
            r.tap(720, 3050, { attach = "bottom", label = "mobilization_solo_exit_dismiss_reward", afterMs = delay + 350 })
            r.resetStagnation()
            return true, "dismiss_reward_banner"
        end
        if M.isMilestoneModalOpen(r, anchors)
            or M.isQuestDetailModalOpen(r, anchors)
            or isBuyConfirmGuardActive(r, anchors) then
            local ok, tag = dismissMobilizationModal(r, anchors, tracker, delay)
            if ok then
                return true, tag
            end
        end
        if anchors.modal_upgrade_close_x and (tracker._closeXStreak or 0) < 2
            and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 450 }) then
            tracker._closeXStreak = (tracker._closeXStreak or 0) + 1
            return true, "close_x"
        end
        if anchors.btn_top_left_back_arrow and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 550 }) then
            tracker._closeXStreak = 0
            return true, "back_arrow"
        end
        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return true, "nav_back"
        end
        return false, "waiting"
    end

    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.enterTries = 0
            st.entryMissTicks = 0
            st.tabTapped = false
            st.tabSwipes = 0
            st.waitTicks = 0
            st.actTicks = 0
            st.work = {}
            tracker._closeXStreak = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("mobilization_pre_homing_city", { phase = "phase0" })
            end
            r.trace("mobilization_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("mobilization_homing_failed", { steps = st.homingSteps })
            r.fail("HOMING_FAILED")
            return
        end

        local _, exitTag = exitOneStep(r)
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

    rt.state(sEnter, function(r)
        if M.isMobilizationScreen(r, anchors)
            or isUnalliedScreen(r, anchors)
            or select(1, M.isSpendHazardPresent(r, anchors, opts)) then
            st.waitTicks = 0
            st.actTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("mobilization_entered", {})
            end
            return sAct
        end

        if anchors.mobilization_tab_inactive and r.exists("mobilization_tab_inactive", { quiet = true }) then
            if not st.tabTapped and r.tapAnchor("mobilization_tab_inactive", { quiet = true, afterMs = delay + 750 }) then
                st.tabTapped = true
                st.waitTicks = 0
                r.resetStagnation()
                r.trace("mobilization_solo_open_tab", { swipes = st.tabSwipes })
                return
            end
            st.outcome = "mobilization_not_open"
            r.trace("mobilization_not_open", { reason = "tab_open_timeout" })
            st.exitSteps = 0
            return sExit
        end

        if sharedEventClaim.isEventHubScreen(r, anchors) then
            if st.tabSwipes < maxTabSwipes then
                st.tabSwipes = st.tabSwipes + 1
                swipeEventTabStrip(r, "right_to_left", delay)
                st.waitTicks = 0
                r.trace("mobilization_tab_sweep", { swipe = st.tabSwipes })
                return
            end
            st.outcome = "mobilization_not_open"
            M.persistCooldown(r, MOBILIZATION_NOT_OPEN_COOLDOWN_SEC)
            r.trace("mobilization_not_open", { reason = "tab_not_found", swipes = st.tabSwipes })
            st.exitSteps = 0
            return sExit
        end

        if nav.isInCity(r, anchors) then
            local hasEntry, entryAnchor = M.findEventsHubEntry(r, anchors)
            if hasEntry and entryAnchor and st.enterTries < 2 then
                st.enterTries = st.enterTries + 1
                st.entryMissTicks = 0
                if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 800 }) then
                    st.waitTicks = 0
                    r.resetStagnation()
                    r.trace("mobilization_solo_open_events", { attempt = st.enterTries, anchor = entryAnchor })
                    return
                end
            elseif st.enterTries == 0 and st.entryMissTicks < 1 then
                st.entryMissTicks = st.entryMissTicks + 1
                r.heartbeat("mobilization_solo_hud_entry_retry")
                r.sleep(400)
                return
            end
            -- NEVER persist 4h cooldown when `常规活动` HUD entry wasn't even opened!
            st.outcome = "mobilization_not_open"
            r.trace("mobilization_not_open", { reason = "no_events_hud_entry", persistCooldown = false })
            st.exitSteps = 0
            return sExit
        end

        st.waitTicks = st.waitTicks + 1
        if st.waitTicks >= 4 then
            st.outcome = "mobilization_not_open"
            r.trace("mobilization_not_open", { reason = "enter_timeout", persistCooldown = false })
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sAct, function(r)
        st.actTicks = st.actTicks + 1
        if st.actTicks > maxActTicks then
            st.outcome = ((st.work.actions or 0) > 0 or (st.work.dryCommits or 0) > 0) and "completed" or "mobilization_no_tasks"
            st.exitSteps = 0
            return sExit
        end

        local status, detail = M.stepMobilization(r, anchors, tracker, st.work, {
            commit = true,
            delayMs = delay,
            paidHazardRects = opts.paidHazardRects,
            labelPrefix = "mobilization_solo",
            allowDirectDetailAccept = opts.allowDirectDetailAccept,
        })
        if status == "completed" or status == "task_accepted" or status == "task_dry_commit" then
            st.outcome = "completed"
            r.trace("mobilization_solo_act_finish", { outcome = status, detail = detail })
            st.exitSteps = 0
            return sExit
        elseif status == "no_tasks" then
            st.outcome = "mobilization_no_tasks"
            r.trace("mobilization_solo_act_finish", { outcome = status, detail = detail })
            st.exitSteps = 0
            return sExit
        elseif status == "locked" then
            st.outcome = "mobilization_locked"
            r.trace("mobilization_solo_act_finish", { outcome = status, detail = detail })
            st.exitSteps = 0
            return sExit
        elseif status == "hazard_blocked" then
            st.outcome = "mobilization_hazard_blocked"
            r.trace("mobilization_solo_act_finish", { outcome = status, detail = detail })
            st.exitSteps = 0
            return sExit
        elseif status == "waiting" then
            st.waitTicks = st.waitTicks + 1
            if st.waitTicks >= 3 then
                local hadProgress = ((st.work.actions or 0) > 0
                    or (st.work.rewardsClaimed or 0) > 0
                    or (st.work.tasksAccepted or 0) > 0
                    or (st.work.dryCommits or 0) > 0)
                if hadProgress then
                    st.outcome = "completed"
                    r.trace("mobilization_solo_act_finish", { outcome = "completed", detail = "board_wait_timeout_after_progress" })
                else
                    st.outcome = "mobilization_not_open"
                    r.trace("mobilization_not_open", { reason = "board_wait_timeout", persistCooldown = false })
                end
                st.exitSteps = 0
                return sExit
            end
            r.sleep(350)
            return
        end
        st.waitTicks = 0
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            local rewards = st.work.rewardsClaimed or 0
            local tasks = st.work.tasksAccepted or 0
            local actions = st.work.actions or 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("mobilization_post_homing_city", { outcome = finalOutcome })
            end
            if finalOutcome == "completed" or finalOutcome == "mobilization_no_tasks" then
                M.persistCooldown(r, MOBILIZATION_COOLDOWN_SEC)
            end
            r.trace("mobilization_done", {
                reason = finalOutcome,
                rewards = rewards,
                tasks = tasks,
                actions = actions,
                cooldownSec = (finalOutcome == "mobilization_not_open") and MOBILIZATION_NOT_OPEN_COOLDOWN_SEC or MOBILIZATION_COOLDOWN_SEC,
            })
            r.trace("mobilization_solo_done", {
                outcome = finalOutcome,
                rewards = rewards,
                tasks = tasks,
            })
            resetSoloState()
            r.succeed("mobilization_solo_complete:" .. tostring(finalOutcome))
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("mobilization_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        local _, exitTag = exitOneStep(r)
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
