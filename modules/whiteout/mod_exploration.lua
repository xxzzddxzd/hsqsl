-- whiteout/mod_exploration.lua
-- Reusable Exploration module:
--   1. M.isActive / M.register: lightweight combat hook for whiteout-auto-guide
--   2. M.registerFlow: full standalone / composable Exploration flow
--      (City HUD -> Exploration Hub -> Idle Chest Claim -> Optional Stage Battles -> Return to City).

local nav = require("whiteout.common_nav")
local sharedFormation = require("whiteout.shared_formation")

local M = {}

-- Wave 56.74 (Wave 51 Operator Policy 63d0fe46a28c1368): Reads `exploration` policy (`enabled`, `cooldownSec`,
-- `params.idleChestMinHours`, `params.allowStagePush`) via `rt.getModulePolicy`/`rt.getModuleParam` with clean fallbacks.
function M.readExplorePolicy(r, opts)
    opts = opts or {}
    local enabled = true
    local cooldownSec = tonumber(opts.exploreCooldownSec)
    local chestCooldownSec = tonumber(opts.exploreChestCooldownSec)
    local allowStagePush = (opts.chestOnly ~= true)
    local idleChestMinHours = nil

    if r and type(r.getModulePolicy) == "function" then
        local mp = r.getModulePolicy("exploration")
        if type(mp) == "table" then
            if mp.enabled == false then
                enabled = false
            end
            if cooldownSec == nil and tonumber(mp.cooldownSec) and tonumber(mp.cooldownSec) > 0 then
                cooldownSec = math.floor(tonumber(mp.cooldownSec))
            end
        end
    end
    if r and type(r.getModuleParam) == "function" then
        local minH = tonumber(r.getModuleParam("exploration", "idleChestMinHours", nil))
        if minH and minH > 0 then
            idleChestMinHours = minH
            if chestCooldownSec == nil then
                chestCooldownSec = math.floor(minH * 3600)
            end
        end
        if allowStagePush then
            local stagePushParam = r.getModuleParam("exploration", "allowStagePush", nil)
            if stagePushParam == false then
                allowStagePush = false
            end
        end
    end

    cooldownSec = (cooldownSec and cooldownSec > 0) and math.floor(cooldownSec) or 900
    chestCooldownSec = (chestCooldownSec and chestCooldownSec > 0) and math.floor(chestCooldownSec) or 9000
    idleChestMinHours = idleChestMinHours or (chestCooldownSec / 3600)
    return enabled, cooldownSec, chestCooldownSec, allowStagePush, idleChestMinHours
end

-- Wave 54 (ISS-83690de1): Detects active Exploration combat HUD (bottom-left Pause `||` or bottom-right Auto button).
function M.isInLiveCombat(r, anchors)
    if not anchors then
        return false
    end
    return (anchors.explore_combat_pause_btn and r.exists("explore_combat_pause_btn", { quiet = true }))
        or (anchors.explore_combat_auto_btn and r.exists("explore_combat_auto_btn", { quiet = true }))
end

-- Wave 56.69 (P0 ISS-6072306a / hsqsl#43): `获取更多` modal (`modal_get_more_header`) hosts yellow diamond
-- `购买并使用` and bottom blue `一键补齐所有`; NEVER treat it as Exploration Hub, Deploy, or Combat!
local function isGetMoreModalPresent(r, anchors)
    return anchors and anchors.modal_get_more_header
        and r.exists("modal_get_more_header", { quiet = true }) or false
end

-- Wave 56.68 (`ISS-858a1306` / `hsqsl#35`): Structural non-combat guard — real live Exploration combat NEVER displays
-- Barracks (`barracks_screen_marker` / `barracks_training_progress_bar`), `获取更多` modal, top-left `<` back arrow, upgrade close-X, or City/World HUD!
local function isNonCombatUiPresent(r, anchors)
    if not anchors then
        return false
    end
    if nav.isOnCityOrWorldHud(r, anchors) or isGetMoreModalPresent(r, anchors) then
        return true
    end
    if (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
        or (anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }))
        or (anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }))
        or (anchors.modal_upgrade_close_x and r.exists("modal_upgrade_close_x", { quiet = true })) then
        return true
    end
    return false
end

local function findSkillTutorialTip(r, anchors)
    if isNonCombatUiPresent(r, anchors) then
        return nil, nil, nil
    end
    if anchors and not anchors.explore_skill_tutorial_tip then
        return nil, nil, nil
    end
    return r.find("explore_skill_tutorial_tip", { quiet = true })
end

function M.isActive(r, anchors, tracker)
    if tracker and tracker.inArenaFlow then
        return false
    end
    if isGetMoreModalPresent(r, anchors) then
        return false
    end
    if anchors and ((anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
        or (anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }))) then
        return false
    end
    local hasFightStart = (not anchors or anchors.btn_explore_fight_start)
        and r.exists("btn_explore_fight_start", { quiet = true })
    local hasNextStage = (not anchors or anchors.btn_explore_next_stage)
        and r.exists("btn_explore_next_stage", { quiet = true })
    return M.isInLiveCombat(r, anchors)
        or (select(1, findSkillTutorialTip(r, anchors)) ~= nil)
        or r.exists("explore_battle_defeat_banner", { quiet = true })
        or (anchors and anchors.explore_battle_defeat_return_city and r.exists("explore_battle_defeat_return_city", { quiet = true }))
        or r.exists("btn_explore_return_city", { quiet = true })
        or hasFightStart
        or hasNextStage
end

function M.register(rt, tracker, anchors, opts)
    opts = opts or {}
    local stateName = opts.stateName or "exploration_battle"
    local returnState = opts.returnState or "follow_guide"
    local defeatReturnState = opts.defeatReturnState or returnState
    local getSliceElapsedSec = type(opts.getSliceElapsedSec) == "function" and opts.getSliceElapsedSec or nil
    local maxNextStageSliceSec = tonumber(opts.maxNextStageSliceSec) or 40
    local delay = tracker.actionDelayMs
    local st = {
        quickDeployed = false,
        inCombat = false,
        combatTicks = 0,
        sawLiveCombat = false,
        postCombatNoUiTicks = 0,
        inCombatCritical = false,
    }

    local function enterCombatCritical(r)
        if not st.inCombatCritical and r and type(r.beginCritical) == "function" then
            st.inCombatCritical = true
            r.beginCritical("exploration_combat")
        end
    end

    local function leaveCombatCritical(r)
        if st.inCombatCritical and r and type(r.endCritical) == "function" then
            st.inCombatCritical = false
            r.endCritical("exploration_combat")
        end
    end

    local function resetHook(r)
        leaveCombatCritical(r)
        st.quickDeployed = false
        st.inCombat = false
        st.combatTicks = 0
        st.sawLiveCombat = false
        st.postCombatNoUiTicks = 0
        st.inCombatCritical = false
        tracker.inExploreCombat = false
    end

    local function triggerHookDefeat(r, source, alreadyEmittedDefeat)
        local targetUntil = os.time() + 300
        local curUntil = tonumber(nav.persistGet(r, "explore_defeat_until_ts")) or 0
        if curUntil < targetUntil then
            nav.persistSet(r, "explore_defeat_until_ts", targetUntil)
            curUntil = targetUntil
        end
        if not alreadyEmittedDefeat then
            r.trace("explore_battle_defeat", { source = source or "guide_explore_hook" })
        end
        tracker.exploreDefeated = false
        tracker.exploreDefeatRound = tracker.totalRounds or 0
        -- Wave 55 dedup: when `opts.onDefeat` (autoloop `recordExploreDefeat`) is registered, let it be the SOLE
        -- emitter of `explore_defeat_cooldown` so ONE defeat NEVER double-increments `exploreDefeats`!
        if type(opts.onDefeat) == "function" then
            opts.onDefeat(r)
        else
            r.trace("guide_explore_defeat_cooldown", {
                source = source or "guide_explore_hook",
                cooldownSec = math.max(0, curUntil - os.time()),
                combatTicks = st.combatTicks,
            })
        end
        resetHook(r)
        tracker.resetStreak()
        return defeatReturnState
    end

    rt.state(stateName, function(r)
        -- 0. Defeat caught by global interrupt (which already emitted `explore_battle_defeat`) or directly visible ->
        --    persist 300s lock & emit exactly ONE cooldown trace before yielding to defeatReturnState!
        if tracker.exploreDefeated then
            return triggerHookDefeat(r, "guide_explore_hook_post_interrupt", true)
        end
        if anchors and (
            (anchors.explore_battle_defeat_banner and r.tapAnchor("explore_battle_defeat_banner", { quiet = true, afterMs = delay + 750 }))
            or (anchors.explore_battle_defeat_return_city and r.tapAnchor("explore_battle_defeat_return_city", { quiet = true, afterMs = delay + 750 }))) then
            r.resetStagnation()
            return triggerHookDefeat(r, "guide_explore_hook", false)
        end

        -- 1. Exploration Team Setup (`小队设置`): delegate quick-deploy + fight commit to `shared_formation` (Wave 56.43 / S6_formation).
        if (not anchors or anchors.btn_explore_fight_start)
            and r.exists("btn_explore_fight_start", { quiet = true }) then
            leaveCombatCritical(r)
            st.sawLiveCombat = false
            st.postCombatNoUiTicks = 0
            local formState = { quickDeployed = st.quickDeployed, waitTicks = 0 }
            local status = sharedFormation.stepDeployAndCommit(r, anchors or {}, formState, {
                commit = true,
                delayMs = delay,
                labelPrefix = "explore_guide",
            })
            st.quickDeployed = formState.quickDeployed == true
            if status == "quick_deployed" then
                r.resetStagnation()
                tracker.resetStreak()
                r.trace("explore_guide_quick_deploy", {})
                return
            elseif status == "dry_commit" then
                r.resetStagnation()
                tracker.resetStreak()
                r.trace("explore_guide_dry_commit", {})
                resetHook(r)
                return returnState
            elseif status == "committed" then
                st.quickDeployed = true
                st.inCombat = true
                st.combatTicks = 0
                st.sawLiveCombat = false
                st.postCombatNoUiTicks = 0
                tracker.inExploreCombat = true
                r.resetStagnation()
                tracker.resetStreak()
                r.trace("explore_guide_battle_start", {})
                return
            end
        end

        -- 2. In-combat tutorial skill prompt (strictly gated off Barracks / back-arrow / modal screens!)
        local px, py, m = findSkillTutorialTip(r, anchors)
        if px then
            st.combatTicks = 0
            st.postCombatNoUiTicks = 0
            tracker.tapMatch(r, anchors, "explore_skill_tutorial_tip", px, py, m, delay + 600)
            return
        end

        -- 3. Victory screen -> emit `explore_battle_win` & return cleanly to City (or follow_guide)
        px, py, m = r.find("btn_explore_return_city", { quiet = true })
        if px then
            tracker.lastExploreVictoryAt = os.time()
            r.trace("explore_battle_win", { source = "guide_explore_hook_return" })
            if type(opts.onVictory) == "function" then
                opts.onVictory(r)
            end
            leaveCombatCritical(r)
            tracker.tapMatch(r, anchors, "btn_explore_return_city", px, py, m, delay + 550)
            resetHook(r)
            tracker.resetStreak()
            return returnState
        end

        if (not anchors or anchors.btn_explore_next_stage)
            and r.exists("btn_explore_next_stage", { quiet = true }) then
            tracker.lastExploreVictoryAt = os.time()
            r.trace("explore_battle_win", { source = "guide_explore_hook_next" })
            if type(opts.onVictory) == "function" then
                opts.onVictory(r)
            end
            leaveCombatCritical(r)
            local sliceElapsed = getSliceElapsedSec and tonumber(getSliceElapsedSec()) or nil
            if sliceElapsed ~= nil and sliceElapsed > maxNextStageSliceSec then
                r.trace("explore_next_stage_slice_yield", {
                    source = "guide_explore_hook",
                    elapsedSec = sliceElapsed,
                    limitSec = maxNextStageSliceSec,
                })
                resetHook(r)
                tracker.resetStreak()
                return returnState
            end
            if r.tapAnchor("btn_explore_next_stage", { quiet = true, afterMs = delay + 700 }) then
                resetHook(r)
                tracker.resetStreak()
                r.trace("explore_guide_next_stage", {})
                return
            end
        end

        -- 4. Wait cleanly while battle is in progress (live Pause/Auto HUD OR post-fight-start transition).
        -- Wave 54 (ISS-83690de1) + Wave 56.21 (ISS-5b2fb3fc): Live combat enters critical section (`exploration_combat`),
        -- emits clean heartbeat("exploration_combat") + sleep(2000), and once live Pause/Auto HUD disappears (post-combat
        -- Victory/reward cascade), taps safe neutral upper-center on `postCombatNoUiTicks == 2` / `4` to fast-forward the
        -- reward cascade so `btn_explore_return_city` / `btn_explore_next_stage` appear immediately!
        local liveCombat = M.isInLiveCombat(r, anchors)
        if liveCombat then
            st.inCombat = true
            st.sawLiveCombat = true
            st.postCombatNoUiTicks = 0
            tracker.inExploreCombat = true
            enterCombatCritical(r)
        end
        if st.inCombat or liveCombat then
            if not liveCombat and nav.isInCity(r, anchors) then
                -- Wave 55.3: if global interrupt dismissed a Victory screen moments ago, treat as WIN (never false defeat!).
                local recentVictory = (tonumber(tracker.lastExploreVictoryAt) or 0) > 0
                    and (os.time() - tracker.lastExploreVictoryAt) <= 15
                if recentVictory then
                    tracker.lastExploreVictoryAt = 0
                    resetHook(r)
                    tracker.resetStreak()
                    return returnState
                end
                -- ISS-94249dc2: Combat returned straight to City HUD without hitting Victory (`btn_explore_return_city`/`btn_explore_next_stage`),
                -- e.g. Defeat `返回城镇` dismissed by `btn_confirm_blue` -> treat as Defeat so we NEVER suicide-loop!
                if st.combatTicks >= 1 then
                    return triggerHookDefeat(r, "combat_returned_city_no_victory", false)
                end
                resetHook(r)
                tracker.resetStreak()
                return returnState
            end
            if not liveCombat and (nav.isArenaScreen(r, anchors)
                or nav.isArenaChallengeList(r, anchors)) then
                r.trace("explore_stopped", { reason = "returned_to_arena", source = "guide_explore_hook" })
                resetHook(r)
                tracker.resetStreak()
                return returnState
            end
            if not liveCombat and st.combatTicks >= 2 and ((anchors and anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
                or (anchors and anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
                or (anchors and anchors.btn_explore_battle and r.exists("btn_explore_battle", { quiet = true }))
                or (anchors and anchors.btn_explore_battle_universal and r.exists("btn_explore_battle_universal", { quiet = true }))
                or (anchors and anchors.btn_explore_battle_boss_universal and r.exists("btn_explore_battle_boss_universal", { quiet = true }))) then
                resetHook(r)
                tracker.resetStreak()
                return returnState
            end
            if not liveCombat and st.sawLiveCombat then
                st.postCombatNoUiTicks = st.postCombatNoUiTicks + 1
                if st.postCombatNoUiTicks == 2 or st.postCombatNoUiTicks == 4 then
                    r.tap(720, 900, { attach = "center", label = "explore_victory_anim_skip", afterMs = delay + 550 })
                    r.trace("explore_post_combat_anim_skip", { ticks = st.postCombatNoUiTicks, source = "guide_explore_hook" })
                    return
                end
            end
            if st.combatTicks < 65 or (not liveCombat and st.sawLiveCombat and st.postCombatNoUiTicks <= 5) then
                st.combatTicks = st.combatTicks + 1
                r.heartbeat("exploration_combat")
                r.sleep(1200)
                return
            end
            r.trace("explore_guide_combat_timeout", { combatTicks = st.combatTicks, liveCombat = liveCombat })
        end

        resetHook(r)
        tracker.resetStreak()
        return returnState
    end)

    return stateName
end

-- Registers a full reusable Exploration FSM:
--   <prefix>_enter -> <prefix>_hub -> (<prefix>_deploy -> <prefix>_combat) -> <prefix>_exit
-- When opts.chestOnly == true (used by whiteout-daily), claims idle chest only and exits to City.
function M.registerFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "exp"
    local chestOnly = opts.chestOnly == true
    local maxBattles = tonumber(opts.maxBattles) or 2
    local maxBattleEntryTries = tonumber(opts.maxBattleEntryTries) or 2
    local onBlocked = opts.onBlocked
    local getSliceElapsedSec = type(opts.getSliceElapsedSec) == "function" and opts.getSliceElapsedSec or nil
    local maxSliceExploreStageSec = tonumber(opts.maxSliceExploreStageSec) or 42
    local maxNextStageSliceSec = tonumber(opts.maxNextStageSliceSec) or 40
    local nextState = opts.nextState
    local summary = opts.summary
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sHub = prefix .. "_hub"
    local sDeploy = prefix .. "_deploy"
    local sCombat = prefix .. "_combat"
    local sExit = prefix .. "_exit"

    local st = {
        enterMisses = 0,
        hubWait = 0,
        cityReentryTries = 0,
        wrongSubscreenExits = 0,
        chestOpenTries = 0,
        chestSettleTicks = 0,
        chestMissTicks = 0,
        chestClaimedThisFlow = false,
        chestDone = false,
        qqCappedOverrideEmitted = false,
        quickDeployed = false,
        deployWait = 0,
        battleEntryTries = 0,
        deployHubLagTicks = 0,
        combatTicks = 0,
        sawLiveCombat = false,
        postCombatNoUiTicks = 0,
        inCombatCritical = false,
        battlesWon = 0,
        exitReason = nil,
        exitTicks = 0,
        exitLoops = 0,
    }

    local function enterCombatCritical(r)
        if not st.inCombatCritical and r and type(r.beginCritical) == "function" then
            st.inCombatCritical = true
            r.beginCritical("exploration_combat")
        end
    end

    local function leaveCombatCritical(r)
        if st.inCombatCritical and r and type(r.endCritical) == "function" then
            st.inCombatCritical = false
            r.endCritical("exploration_combat")
        end
    end

    local function hasExploreHubHeader(r)
        if nav.isArenaScreen(r, anchors) then
            return false
        end
        return r.exists("explore_hub_header", { quiet = true })
            or (anchors and anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
    end

    local function findExploreIdleChest(r)
        if r.exists("explore_idle_chest", { quiet = true }) then
            return "explore_idle_chest"
        end
        if anchors and anchors.explore_idle_chest_720p and r.exists("explore_idle_chest_720p", { quiet = true }) then
            return "explore_idle_chest_720p"
        end
        -- Wave 56.87 (Ops Wave 52 / mumu1 1440x2560 full-chest fix): At 100% full (8h+), the dark slate circular
        -- backing disappears and is replaced by a bright radiant ice-blue snowflake halo -> match `explore_idle_chest_full`!
        if anchors and anchors.explore_idle_chest_full and r.exists("explore_idle_chest_full", { quiet = true }) then
            return "explore_idle_chest_full"
        end
        -- Wave 56.116 (Ops Wave 81 / mumu1:ISS-0ddea134): Static green `领取` pill immune to chest bounce/snowflake halo.
        if anchors and anchors.explore_idle_chest_pill_green
            and not isGetMoreModalPresent(r, anchors)
            and r.exists("explore_idle_chest_pill_green", { quiet = true }) then
            return "explore_idle_chest_pill_green"
        end
        return nil
    end

    -- Wave 56.116 (Ops Wave 81 / mumu1_20261213_075441_e4b0): When jumping from Quick-Queue `探险挂机收益`,
    -- the game spawns a bouncing `tutorial_hand_dr` directly over the idle chest / `领取` pill, occluding all
    -- `explore_idle_chest*` anchors! Match it ONLY in the strict right-side idle-chest quadrant
    -- (`tx >= 0.62*W`, `0.50*H <= ty <= 0.78*H` — strictly separated from bottom-center `btn_explore_battle`).
    local function findExploreIdleChestHand(r)
        if not anchors or isGetMoreModalPresent(r, anchors) then
            return nil, nil, nil, nil
        end
        local devW, devH = 1440, 2560
        if type(getScreenSize) == "function" then
            local sw, sh = getScreenSize()
            if tonumber(sw) and tonumber(sw) > 0 and tonumber(sh) and tonumber(sh) > 0 then
                devW, devH = tonumber(sw), tonumber(sh)
            end
        end
        local sx, sy = r.getScale()
        for _, hk in ipairs({ "tutorial_hand_dr", "tutorial_hand_dl" }) do
            local spec = anchors[hk]
            if spec then
                local hx, hy, hm = r.find(hk, { quiet = true })
                if hx and hy then
                    local hsx = (hm and hm.scaleX) or sx or 1
                    local hsy = (hm and hm.scaleY) or sy or 1
                    local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
                    local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
                    local tx = hx + ox * hsx
                    local ty = hy + oy * hsy
                    if tx >= devW * 0.62 and ty >= devH * 0.50 and ty <= devH * 0.78 then
                        return hk, hx, hy, hm
                    end
                end
            end
        end
        return nil, nil, nil, nil
    end

    -- Wave 56.67 + Wave 56.74 + Wave 56.87: Persist `explore_last_chest_ts` & short `explore_chest_empty_until_ts` (1800s)
    -- in `rt.persist` and dynamically enforce `exploration.params.idleChestMinHours`.
    local function isExploreChestReady(r)
        local _, _, chestCdSec = M.readExplorePolicy(r, opts)
        local emptyUntil = tonumber(nav.persistGet(r, "explore_chest_empty_until_ts")) or 0
        if emptyUntil > os.time() then
            return false, math.max(1, math.floor(emptyUntil - os.time()))
        elseif emptyUntil > 0 then
            nav.persistDelete(r, "explore_chest_empty_until_ts")
        end
        local lastTs = tonumber(nav.persistGet(r, "explore_last_chest_ts")) or 0
        if lastTs <= 0 then return true, chestCdSec end
        return (os.time() - lastTs) >= chestCdSec, chestCdSec
    end
    local function recordExploreChestClaimed(r, source)
        local _, _, chestCdSec, _, minHours = M.readExplorePolicy(r, opts)
        local nowTs = os.time()
        local prevTs = tonumber(nav.persistGet(r, "explore_last_chest_ts")) or 0
        local elapsedSec = (prevTs > 0) and math.max(0, nowTs - prevTs) or 0
        nav.persistSet(r, "explore_last_chest_ts", nowTs)
        nav.persistDelete(r, "explore_chest_empty_until_ts")
        if tracker then
            tracker.qqExploreChestCapped = nil
        end
        st.chestClaimedThisFlow = true
        if summary then
            summary.exploreChestClaimed = true
        end
        r.trace("explore_chest_claimed", {
            source = source or "hub",
            elapsedSinceLastSec = elapsedSec,
            cooldownSec = chestCdSec,
            idleChestMinHours = minHours,
        })
    end

    local function resetFlow(r)
        leaveCombatCritical(r)
        st.enterMisses = 0
        st.hubWait = 0
        st.cityReentryTries = 0
        st.wrongSubscreenExits = 0
        st.chestOpenTries = 0
        st.chestSettleTicks = 0
        st.chestMissTicks = 0
        st.chestClaimedThisFlow = false
        st.chestDone = false
        st.qqCappedOverrideEmitted = false
        st.quickDeployed = false
        st.deployWait = 0
        st.battleEntryTries = 0
        st.deployHubLagTicks = 0
        st.combatTicks = 0
        st.sawLiveCombat = false
        st.postCombatNoUiTicks = 0
        st.inCombatCritical = false
        st.battlesWon = 0
        st.exitReason = nil
        st.exitTicks = 0
        st.exitLoops = 0
        tracker.inExploreCombat = false
        tracker.qqExploreChestCapped = nil
    end

    local function finishFlow(r, reason)
        local stats = {
            reason = reason or "exploration_complete",
            battlesWon = st.battlesWon,
            chestDone = st.chestDone == true,
        }
        r.trace("explore_done", {
            reason = stats.reason,
            battlesWon = stats.battlesWon,
            chestDone = stats.chestDone,
        })
        if type(opts.onFinish) == "function" then
            opts.onFinish(r, stats)
        end
        resetFlow(r)
        tracker.resetStreak()
        if nextState then
            return nextState
        end
        r.succeed(reason or "exploration_complete")
    end

    local function hasDefeatModal(r)
        return anchors and (
            (anchors.explore_battle_defeat_banner and r.exists("explore_battle_defeat_banner", { quiet = true }))
            or (anchors.explore_battle_defeat_return_city and r.exists("explore_battle_defeat_return_city", { quiet = true }))
        )
    end

    local function handleDefeat(r, source, alreadyTapped)
        leaveCombatCritical(r)
        st.sawLiveCombat = false
        st.postCombatNoUiTicks = 0
        tracker.inExploreCombat = false
        if not alreadyTapped and anchors then
            if not (anchors.explore_battle_defeat_banner and r.tapAnchor("explore_battle_defeat_banner", { quiet = true, afterMs = delay + 750 })) then
                if anchors.explore_battle_defeat_return_city then
                    r.tapAnchor("explore_battle_defeat_return_city", { quiet = true, afterMs = delay + 750 })
                end
            end
            r.resetStagnation()
        end
        -- Wave 55 dedup: when `alreadyTapped` is true from `global_interrupt` (`*_post_interrupt`),
        -- `global_interrupt` already emitted `explore_battle_defeat`; avoid double-emitting!
        if not (alreadyTapped and type(source) == "string" and source:find("post_interrupt", 1, true)) then
            r.trace("explore_battle_defeat", { source = source or "flow", battlesWon = st.battlesWon })
        end
        tracker.exploreDefeated = false
        if type(opts.onDefeat) == "function" then
            opts.onDefeat(r)
        else
            local streak = (tonumber(nav.persistGet(r, "explore_defeat_streak")) or 0) + 1
            nav.persistSet(r, "explore_defeat_streak", streak)
            local sched = { 300, 900, 1800, 3600, 7200, 14400 }
            local cdSec = sched[math.min(streak, #sched)]
            local targetUntil = os.time() + cdSec
            if (tonumber(nav.persistGet(r, "explore_defeat_until_ts")) or 0) < targetUntil then
                nav.persistSet(r, "explore_defeat_until_ts", targetUntil)
            end
            tracker.exploreDefeatRound = tracker.totalRounds or 0
            if summary then
                summary.exploreDefeats = (summary.exploreDefeats or 0) + 1
            end
            r.trace("explore_defeat_cooldown", {
                source = source or "flow",
                cooldownSec = cdSec,
                defeatStreak = streak,
                defeats = summary and summary.exploreDefeats or streak,
            })
        end
        st.exitTicks = 0
        if nav.isInCity(r, anchors) then
            return finishFlow(r, "exploration_defeat_yield")
        end
        return sExit
    end

    local function dismissGetMoreAndExit(r, source)
        r.resetStagnation()
        if anchors and anchors.modal_get_more_close_x
            and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delay + 900 }) then
            r.trace("recovery", {
                reason = "explore_abort_get_more_modal",
                source = source or "explore",
                anchor = "modal_get_more_close_x",
            })
        else
            r.key("back", { afterMs = delay + 800 })
            r.trace("recovery", {
                reason = "explore_abort_get_more_modal_key_back",
                source = source or "explore",
            })
        end
        return finishFlow(r, "exploration_aborted_get_more_modal")
    end

    rt.state(sEnter, function(r)
        leaveCombatCritical(r)
        st.sawLiveCombat = false
        st.postCombatNoUiTicks = 0

        if isGetMoreModalPresent(r, anchors) then
            return dismissGetMoreAndExit(r, "enter")
        end

        if tracker.exploreDefeated then
            return handleDefeat(r, "enter_post_interrupt", true)
        end
        if hasDefeatModal(r) then
            return handleDefeat(r, "enter_defeat_banner", false)
        end

        if M.isInLiveCombat(r, anchors)
            or r.exists("btn_explore_return_city", { quiet = true })
            or r.exists("btn_explore_next_stage", { quiet = true })
            or (select(1, findSkillTutorialTip(r, anchors)) ~= nil) then
            st.enterMisses = 0
            st.combatTicks = 0
            tracker.inExploreCombat = true
            return sCombat
        end

        if r.exists("btn_explore_fight_start", { quiet = true })
            or r.exists("btn_explore_quick_deploy", { quiet = true }) then
            st.enterMisses = 0
            st.deployWait = 0
            r.resetStagnation()
            return sDeploy
        end

        if hasExploreHubHeader(r)
            or r.exists("btn_explore_battle", { quiet = true })
            or (anchors and anchors.btn_explore_battle_universal and r.exists("btn_explore_battle_universal", { quiet = true }))
            or (anchors and anchors.btn_explore_battle_boss_universal and r.exists("btn_explore_battle_boss_universal", { quiet = true }))
            or findExploreIdleChest(r) ~= nil then
            st.enterMisses = 0
            st.hubWait = 0
            return sHub
        end

        if r.tapAnchor("hud_btn_explore", { quiet = true, afterMs = delay + 750 }) then
            st.enterMisses = 0
            st.hubWait = 0
            return sHub
        end

        st.enterMisses = st.enterMisses + 1
        if nav.isInCity(r, anchors) and st.enterMisses >= 2 then
            r.heartbeat("skip_exploration")
            r.trace("feature_skipped", { feature = "exploration", reason = "locked_or_absent" })
            if summary and type(summary.skippedFeatures) == "table" then
                summary.skippedFeatures[#summary.skippedFeatures + 1] = "exploration"
            end
            return finishFlow(r, "exploration_skipped_locked")
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end

        if st.enterMisses >= 6 then
            return sExit
        end
    end)

    rt.state(sHub, function(r)
        leaveCombatCritical(r)
        st.sawLiveCombat = false
        st.postCombatNoUiTicks = 0

        -- P0 Shield (`ISS-6072306a` / `hsqsl#43`): NEVER tap `explore_idle_chest*` or `btn_explore_battle` on `获取更多`!
        if isGetMoreModalPresent(r, anchors) then
            return dismissGetMoreAndExit(r, "hub")
        end

        -- 0. Defeat modal caught by global interrupt or directly visible -> immediately yield to City!
        if tracker.exploreDefeated then
            return handleDefeat(r, "hub_post_interrupt", true)
        end
        if hasDefeatModal(r) then
            return handleDefeat(r, "hub_defeat_banner", false)
        end

        -- 1. Idle chest modal already open -> claim green button!
        if r.tapAnchor("btn_explore_claim_chest", { quiet = true, afterMs = delay + 700 }) then
            st.chestDone = true
            st.hubWait = 0
            recordExploreChestClaimed(r, "hub")
            return
        end

        -- 2. Upper modal still open (e.g. chest already empty) -> dismiss cleanly with 1-round settle guard
        if nav.dismissModalCloseX(r, tracker, anchors, "modal_close_x_upper", { reason = "close_upper_modal", afterMs = delay + 900 }) then
            st.chestDone = true
            st.hubWait = 0
            if tracker then
                tracker.qqExploreChestCapped = nil
            end
            return
        end

        -- 3. Open idle chest if green claim pill is visible AND >= `idleChestMinHours` cooldown elapsed (IDLE_REWARD_OVERCLAIM guard!)
        -- Wave 56.28 (ISS-cfa309af): On slow 720p (`mumu2`), wait 1 settle tick after tapping `explore_idle_chest*`
        -- before marking `chestDone = true` and tapping `btn_explore_battle`, so the idle chest popup never arrives
        -- late over `sDeploy`!
        -- Wave 56.102 (Ops Wave 67 / mumu2 193755_2821): When handed off directly from Quick-Queue `探险挂机收益 已达上限`
        -- (`tracker.qqExploreChestCapped == true`), bypass `isExploreChestReady(r)` once so VIP1 7h-capped chests are
        -- not skipped by the default `idleChestMinHours = 8h` cooldown!
        if not st.chestDone then
            local chestReady, chestCdSec = isExploreChestReady(r)
            if not chestReady then
                if tracker and tracker.qqExploreChestCapped then
                    if not st.qqCappedOverrideEmitted then
                        st.qqCappedOverrideEmitted = true
                        r.trace("explore_chest_qq_capped_override", {
                            cooldownSec = chestCdSec,
                            idleChestMinHours = chestCdSec / 3600,
                        })
                    end
                else
                    st.chestDone = true
                    r.trace("explore_chest_cooldown_skip", {
                        cooldownSec = chestCdSec,
                        idleChestMinHours = chestCdSec / 3600,
                    })
                end
            end
        end
        local chestAnchor = (not st.chestDone) and findExploreIdleChest(r) or nil
        if chestAnchor then
            if st.chestOpenTries >= 1 and st.chestSettleTicks < 1 then
                st.chestSettleTicks = st.chestSettleTicks + 1
                r.heartbeat("explore_chest_settle")
                r.sleep(550)
                return
            end
            if st.chestOpenTries < 2 then
                st.chestOpenTries = st.chestOpenTries + 1
                st.chestSettleTicks = 0
                st.hubWait = 0
                r.tapAnchor(chestAnchor, { quiet = true, afterMs = delay + 850 })
                return
            else
                st.chestDone = true
            end
        elseif not st.chestDone and (hasExploreHubHeader(r)
            or r.exists("btn_explore_battle", { quiet = true })
            or (anchors.btn_explore_battle_universal and r.exists("btn_explore_battle_universal", { quiet = true }))
            or (anchors.btn_explore_battle_boss_universal and r.exists("btn_explore_battle_boss_universal", { quiet = true }))) then
            local handKey, hx, hy, hm = findExploreIdleChestHand(r)
            if handKey then
                st.chestMissTicks = 0
                if st.chestOpenTries >= 1 and st.chestSettleTicks < 1 then
                    st.chestSettleTicks = st.chestSettleTicks + 1
                    r.heartbeat("explore_chest_settle")
                    r.sleep(550)
                    return
                end
                if st.chestOpenTries < 2 then
                    st.chestOpenTries = st.chestOpenTries + 1
                    st.chestSettleTicks = 0
                    st.hubWait = 0
                    tracker.tapMatch(r, anchors, handKey, hx, hy, hm, delay + 850)
                    r.trace("explore_chest_tap_hand", { anchor = handKey, x = hx, y = hy, tries = st.chestOpenTries })
                    return
                else
                    st.chestDone = true
                end
            end
            -- Wave 56.87 (Ops Wave 52): Wait 1 settle tick (~450ms) before concluding `explore_chest_empty` so a
            -- momentary chest bounce/sparkle sweep frame never drops a ready idle chest!
            if not st.chestDone and st.chestMissTicks < 1 then
                st.chestMissTicks = st.chestMissTicks + 1
                r.heartbeat("explore_chest_retry")
                r.sleep(450)
                return
            end
            if not st.chestDone then
                st.chestDone = true
                if tracker then
                    tracker.qqExploreChestCapped = nil
                end
                nav.persistSet(r, "explore_chest_empty_until_ts", os.time() + 1800)
                r.trace("explore_chest_empty", { backoffSec = 1800 })
            end
        end

        -- 4. After idle chest phase: exit cleanly on tick 1 if chestOnly, allowStagePush == false, defeat cooldown active,
        --    or battle quota met — NEVER stall 8 rounds in `explore_hub_wait` when both chest & battle cooldowns block action!
        if st.chestDone then
            local _, _, _, allowStagePush, minHours = M.readExplorePolicy(r, opts)
            local defeatUntil = tonumber(nav.persistGet(r, "explore_defeat_until_ts")) or 0
            local defeatCooling = defeatUntil > os.time()
            local sliceElapsed = getSliceElapsedSec and tonumber(getSliceElapsedSec()) or nil
            local lateSliceStageDefer = (not chestOnly) and allowStagePush and (not defeatCooling)
                and st.battlesWon == 0
                and sliceElapsed ~= nil and sliceElapsed > maxSliceExploreStageSec
            if lateSliceStageDefer then
                r.trace("explore_late_slice_deferred", {
                    source = "hub_chest_only_exit",
                    elapsedSec = sliceElapsed,
                    limitSec = maxSliceExploreStageSec,
                    chestDone = st.chestDone == true,
                })
                if st.battlesWon == 0 and not st.chestClaimedThisFlow then
                    st.exitReason = "late_slice_standby"
                end
                st.exitTicks = 0
                return sExit
            end
            if chestOnly or not allowStagePush or defeatCooling or st.battlesWon >= maxBattles then
                if defeatCooling then
                    r.trace("explore_cooldown_skip", {
                        reason = "defeat_cooldown_active",
                        remainingSec = math.max(1, math.floor(defeatUntil - os.time())),
                        chestDone = st.chestDone == true,
                    })
                    if st.battlesWon == 0 and not st.chestClaimedThisFlow then
                        st.exitReason = "defeat_cooldown_standby"
                    end
                elseif not chestOnly and not allowStagePush then
                    r.trace("explore_stage_push_disabled", { idleChestMinHours = minHours })
                    if st.battlesWon == 0 and not st.chestClaimedThisFlow then
                        st.exitReason = "stage_push_disabled_standby"
                    end
                end
                st.exitTicks = 0
                return sExit
            end

            if st.battleEntryTries >= maxBattleEntryTries then
                r.trace("explore_battle_entry_blocked", { tries = st.battleEntryTries })
                if type(onBlocked) == "function" then
                    onBlocked(r, "battle_entry_bounce")
                end
                st.exitTicks = 0
                return sExit
            end

            if r.tapAnchor("btn_explore_battle", { quiet = true, afterMs = delay + 950 })
                or (anchors.btn_explore_battle_universal
                    and r.tapAnchor("btn_explore_battle_universal", { quiet = true, afterMs = delay + 950 }))
                or (anchors.btn_explore_battle_boss_universal
                    and r.tapAnchor("btn_explore_battle_boss_universal", { quiet = true, afterMs = delay + 950 })) then
                st.battleEntryTries = st.battleEntryTries + 1
                st.quickDeployed = false
                st.deployWait = 0
                st.deployHubLagTicks = 0
                st.combatTicks = 0
                return sDeploy
            end
            -- Wave 56.133 Rework + Wave 56.135 (Ops Wave 100 / mumu3:ISS-b2756b5f): On confirmed Explore Hub header
            -- (`explore_hub_header`/`_720p`) during unknown/future stage badge variants in non-`zh-Hans` locales, tap
            -- Unity-verified `BtnAdventure` center `(720, 2990, bottom)` strictly when zero true Arena markers
            -- (`arena_main_banner_marker`, `arena_main_reward_icon`, `arena_screen_header_720p`, `arena_screen_header`,
            -- `btn_arena_challenge_blue`), Hero screens, or City/World HUD are present — intentionally decoupling from
            -- `arena_screen_header_16x9` which false-hits the EN `Exploration` top bar!
            local rawExploreHubHeader = r.exists("explore_hub_header", { quiet = true })
                or (anchors and anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
            if st.hubWait >= 2 and rawExploreHubHeader and not nav.isOnCityOrWorldHud(r, anchors)
                and not (anchors.arena_main_banner_marker and r.exists("arena_main_banner_marker", { quiet = true }))
                and not (anchors.arena_main_reward_icon and r.exists("arena_main_reward_icon", { quiet = true }))
                and not (anchors.arena_screen_header_720p and r.exists("arena_screen_header_720p", { quiet = true }))
                and not (anchors.arena_screen_header and r.exists("arena_screen_header", { quiet = true }))
                and not (anchors.btn_arena_challenge_blue and r.exists("btn_arena_challenge_blue", { quiet = true }))
                and not (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
                and not (anchors.hero_list_sort_dropdown and r.exists("hero_list_sort_dropdown", { quiet = true }))
                and not (anchors.hero_recruit_preview_icon and r.exists("hero_recruit_preview_icon", { quiet = true })) then
                r.tap(720, 2990, { attach = "bottom", label = "btn_explore_battle_boss_fallback", afterMs = delay + 950 })
                st.battleEntryTries = st.battleEntryTries + 1
                st.quickDeployed = false
                st.deployWait = 0
                st.deployHubLagTicks = 0
                st.combatTicks = 0
                r.trace("explore_battle_entry_boss_fallback", { tries = st.battleEntryTries })
                return sDeploy
            end
        end

        -- 5. Already transitioned into deploy or combat/victory
        if r.exists("btn_explore_fight_start", { quiet = true }) then
            st.deployWait = 0
            st.deployHubLagTicks = 0
            return sDeploy
        end
        if M.isInLiveCombat(r, anchors)
            or r.exists("btn_explore_return_city", { quiet = true })
            or r.exists("btn_explore_next_stage", { quiet = true })
            or r.exists("explore_skill_tutorial_tip", { quiet = true }) then
            st.combatTicks = 0
            tracker.inExploreCombat = true
            return sCombat
        end

        -- Wave 56.18 (ISS-d1c7fb21): If the `hud_btn_explore` tap in `sEnter` was swallowed by 720p lag (still on
        -- City HUD after 2 wait ticks) OR a stale prior transition landed on Hero List, recover cleanly ONCE instead of
        -- burning 9 wait ticks and triggering a 1200s `hub_wait_timeout`!
        if st.hubWait >= 2 and st.cityReentryTries < 1 and nav.isInCity(r, anchors)
            and r.tapAnchor("hud_btn_explore", { quiet = true, afterMs = delay + 900 }) then
            st.cityReentryTries = st.cityReentryTries + 1
            st.hubWait = 0
            r.trace("explore_hub_city_retap", { attempt = st.cityReentryTries })
            return
        end
        if st.hubWait >= 2 and st.wrongSubscreenExits < 1
            and anchors
            and ((anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
                or (anchors.hero_list_sort_dropdown and r.exists("hero_list_sort_dropdown", { quiet = true })))
            and anchors.btn_top_left_back_arrow
            and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 }) then
            st.wrongSubscreenExits = st.wrongSubscreenExits + 1
            st.hubWait = 0
            r.trace("explore_hub_exit_wrong_subscreen", { screen = "hero_list" })
            return sEnter
        end

        -- Wave 56.15 (ISS-4fab3401) + Wave 56.135 (Ops Wave 100 / mumu3:ISS-b2756b5f): Give slow 720p transitions
        -- >= 8 ticks (~8s) to load Explore Hub before declaring `hub_wait_timeout`. Check `not st.chestClaimedThisFlow`
        -- (NOT `not st.chestDone`) so visits that skipped the idle chest on cooldown/empty and stalled without starting
        -- any battle still trigger `onBlocked(r, "hub_wait_timeout")` -> `markEmptyBackoff` instead of looping empty!
        st.hubWait = st.hubWait + 1
        r.heartbeat("explore_hub_wait")
        if st.hubWait >= 9 then
            if st.battlesWon == 0 and not st.chestClaimedThisFlow and type(onBlocked) == "function" then
                onBlocked(r, "hub_wait_timeout")
            end
            st.exitTicks = 0
            return sExit
        end
        r.sleep(450)
    end)

    rt.state(sDeploy, function(r)
        leaveCombatCritical(r)
        st.sawLiveCombat = false
        st.postCombatNoUiTicks = 0

        if isGetMoreModalPresent(r, anchors) then
            return dismissGetMoreAndExit(r, "deploy")
        end

        if nav.isInCity(r, anchors) then
            return finishFlow(r, "exploration_deploy_returned_city")
        end

        -- Wave 56.28 (ISS-cfa309af): If a delayed Idle Chest popup rendered right as we entered `sDeploy`,
        -- claim or dismiss it cleanly instead of stalling 3 ticks and bouncing back to Explore Hub!
        if r.tapAnchor("btn_explore_claim_chest", { quiet = true, afterMs = delay + 700 }) then
            st.chestDone = true
            recordExploreChestClaimed(r, "deploy_late_popup")
            return sHub
        end
        if nav.dismissModalCloseX(r, tracker, anchors, "modal_close_x_upper", { reason = "close_upper_modal", afterMs = delay + 750 })
            or nav.dismissModalCloseX(r, tracker, anchors, "modal_wilderness_explore_close_x", { reason = "close_explore_chest_popup", afterMs = delay + 750 }) then
            st.chestDone = true
            return sHub
        end

        if r.exists("btn_explore_fight_start", { quiet = true }) then
            st.deployHubLagTicks = 0
            local formState = { quickDeployed = st.quickDeployed, waitTicks = 0 }
            if not st.quickDeployed then
                local qStatus = sharedFormation.stepDeployAndCommit(r, anchors, formState, {
                    commit = false,
                    delayMs = delay,
                    labelPrefix = "explore",
                })
                if qStatus == "quick_deployed" then
                    st.quickDeployed = true
                    r.resetStagnation()
                    return
                end
            end
            st.deployWait = st.deployWait + 1
            if st.deployWait > 4 then
                r.trace("explore_deploy_unresponsive", { attempts = st.deployWait })
                if type(onBlocked) == "function" then
                    onBlocked(r, "deploy_unresponsive")
                end
                st.exitTicks = 0
                return sExit
            end
            formState.quickDeployed = true
            local cStatus = sharedFormation.stepDeployAndCommit(r, anchors, formState, {
                commit = true,
                skipQuickDeploy = true,
                delayMs = delay,
                labelPrefix = "explore",
            })
            if cStatus == "dry_commit" then
                r.resetStagnation()
                r.trace("explore_battle_dry_commit", { battleIndex = st.battlesWon + 1, maxBattles = maxBattles })
                st.exitTicks = 0
                return sExit
            elseif cStatus == "committed" then
                st.battleEntryTries = 0
                st.combatTicks = 0
                tracker.inExploreCombat = true
                r.resetStagnation()
                r.trace("explore_battle_start", { battleIndex = st.battlesWon + 1, maxBattles = maxBattles })
                return sCombat
            end
        end

        if M.isInLiveCombat(r, anchors)
            or r.exists("btn_explore_return_city", { quiet = true })
            or r.exists("btn_explore_next_stage", { quiet = true })
            or (select(1, findSkillTutorialTip(r, anchors)) ~= nil) then
            st.combatTicks = 0
            tracker.inExploreCombat = true
            return sCombat
        end

        -- Wave 56.28 (ISS-cfa309af): Give slow 720p (`mumu2`) up to 4 settle ticks (~2.5s) for Deploy screen
        -- (`btn_explore_fight_start`) to finish rendering before declaring `deploy_hub_bounce`!
        if hasExploreHubHeader(r) then
            st.deployHubLagTicks = st.deployHubLagTicks + 1
            if st.deployHubLagTicks < 4 then
                r.heartbeat("explore_deploy_transition")
                r.sleep(500)
                return
            end
            if st.battleEntryTries >= maxBattleEntryTries then
                r.trace("explore_deploy_bounce_abort", { tries = st.battleEntryTries })
                if type(onBlocked) == "function" then
                    onBlocked(r, "deploy_hub_bounce")
                end
                st.exitTicks = 0
                return sExit
            end
            st.hubWait = 0
            return sHub
        end

        st.deployWait = st.deployWait + 1
        r.heartbeat("explore_deploy_wait")
        if st.deployWait >= 6 then
            if type(onBlocked) == "function" then
                onBlocked(r, "deploy_wait_timeout")
            end
            st.exitTicks = 0
            return sExit
        end
    end)

    rt.state(sCombat, function(r)
        -- 0. Defeat (`失败`) caught by global interrupt or directly visible -> tap `返回城镇`, apply cooldown, yield to City!
        if tracker.exploreDefeated then
            return handleDefeat(r, "combat_post_interrupt", true)
        end
        if hasDefeatModal(r) then
            return handleDefeat(r, "combat_defeat_banner", false)
        end

        local px, py, m = findSkillTutorialTip(r, anchors)
        if px then
            st.postCombatNoUiTicks = 0
            tracker.tapMatch(r, anchors, "explore_skill_tutorial_tip", px, py, m, delay + 500)
            return
        end

        local hasReturn = r.exists("btn_explore_return_city", { quiet = true })
        local hasNext = r.exists("btn_explore_next_stage", { quiet = true })
        if hasReturn or hasNext then
            tracker.lastExploreVictoryAt = os.time()
            st.battlesWon = st.battlesWon + 1
            if summary then
                summary.exploreBattlesWon = st.battlesWon
            end
            if type(opts.onVictory) == "function" then
                opts.onVictory(r)
            end
            r.trace("explore_battle_win", { battlesWon = st.battlesWon, maxBattles = maxBattles })
            leaveCombatCritical(r)
            st.sawLiveCombat = false
            st.postCombatNoUiTicks = 0
            tracker.inExploreCombat = false

            local sliceElapsed = getSliceElapsedSec and tonumber(getSliceElapsedSec()) or nil
            local canChainNextStage = (sliceElapsed == nil) or (sliceElapsed <= maxNextStageSliceSec)
            if st.battlesWon < maxBattles and hasNext and not canChainNextStage then
                r.trace("explore_next_stage_slice_yield", {
                    elapsedSec = sliceElapsed,
                    limitSec = maxNextStageSliceSec,
                    battlesWon = st.battlesWon,
                    maxBattles = maxBattles,
                })
            end

            if st.battlesWon < maxBattles and hasNext and canChainNextStage
                and r.tapAnchor("btn_explore_next_stage", { quiet = true, afterMs = delay + 700 }) then
                st.quickDeployed = false
                st.deployWait = 0
                st.combatTicks = 0
                return sDeploy
            end

            if hasReturn and r.tapAnchor("btn_explore_return_city", { quiet = true, afterMs = delay + 750 }) then
                st.exitTicks = 0
                return sExit
            end

            st.exitTicks = 0
            return sExit
        end

        -- Wave 54 (ISS-83690de1) + Wave 56.21 (ISS-5b2fb3fc) + Wave 56.86 (Ops Wave 51): Live Exploration combat
        -- (`explore_combat_pause_btn` / `explore_combat_auto_btn`) enters Wave 8 critical section (`exploration_combat`)
        -- and emits clean `heartbeat("exploration_combat")` + `sleep(1200)` (40% faster Victory/Defeat detection,
        -- bounded <= 65 ticks ~= 78s).
        local liveCombat = M.isInLiveCombat(r, anchors)
        if liveCombat then
            tracker.inExploreCombat = true
            st.sawLiveCombat = true
            st.postCombatNoUiTicks = 0
            enterCombatCritical(r)
            st.combatTicks = st.combatTicks + 1
            if st.combatTicks <= 65 then
                r.heartbeat("exploration_combat")
                r.sleep(1200)
                return
            end
            leaveCombatCritical(r)
            st.sawLiveCombat = false
            st.postCombatNoUiTicks = 0
            tracker.inExploreCombat = false
            r.trace("explore_combat_timeout", { combatTicks = st.combatTicks, battlesWon = st.battlesWon, liveCombat = true })
            st.exitTicks = 0
            return sExit
        end

        if nav.isInCity(r, anchors) then
            leaveCombatCritical(r)
            st.sawLiveCombat = false
            st.postCombatNoUiTicks = 0
            local recentVictory = (tonumber(tracker.lastExploreVictoryAt) or 0) > 0
                and (os.time() - tracker.lastExploreVictoryAt) <= 15
            if recentVictory then
                tracker.lastExploreVictoryAt = 0
                st.battlesWon = math.max(st.battlesWon, 1)
                r.trace("explore_stopped", { reason = "returned_to_city_after_victory", battlesWon = st.battlesWon })
                return finishFlow(r, "exploration_returned_city")
            end
            if st.battlesWon == 0 and st.combatTicks >= 1 then
                return handleDefeat(r, "combat_returned_city_no_victory", true)
            end
            r.trace("explore_stopped", { reason = "returned_to_city", battlesWon = st.battlesWon })
            return finishFlow(r, "exploration_returned_city")
        end

        -- Wave 56.90 (Ops Wave 55 / ISS-fd6e9ef2): Cross-slice Arena combat shares `explore_combat_pause_btn`.
        -- When combat ends on Arena Challenge List (`modal_arena_list_header`) or Arena Hub (`nav.isArenaScreen`),
        -- immediately exit `exploration_combat` critical section and close cleanly to City HUD (no freeze, no false defeat!).
        if nav.isArenaScreen(r, anchors)
            or nav.isArenaChallengeList(r, anchors) then
            leaveCombatCritical(r)
            st.sawLiveCombat = false
            st.postCombatNoUiTicks = 0
            tracker.inExploreCombat = false
            r.trace("explore_stopped", { reason = "returned_to_arena", battlesWon = st.battlesWon })
            st.exitReason = "returned_to_arena"
            st.exitTicks = 0
            st.exitLoops = 0
            return sExit
        end

        -- Defeat or returned straight to Exploration Hub -> stop pushing stages safely
        if st.combatTicks >= 2 and (hasExploreHubHeader(r)
            or r.exists("btn_explore_battle", { quiet = true })
            or (anchors and anchors.btn_explore_battle_universal and r.exists("btn_explore_battle_universal", { quiet = true }))
            or (anchors and anchors.btn_explore_battle_boss_universal and r.exists("btn_explore_battle_boss_universal", { quiet = true }))) then
            leaveCombatCritical(r)
            st.sawLiveCombat = false
            st.postCombatNoUiTicks = 0
            tracker.inExploreCombat = false
            r.trace("explore_stopped", { reason = "returned_to_hub", battlesWon = st.battlesWon })
            st.exitTicks = 0
            return sExit
        end

        if r.exists("btn_explore_fight_start", { quiet = true }) then
            leaveCombatCritical(r)
            st.sawLiveCombat = false
            st.postCombatNoUiTicks = 0
            tracker.inExploreCombat = false
            return sDeploy
        end

        -- Wave 56.21 (ISS-5b2fb3fc): Live combat JUST ended (Pause/Auto HUD vanished) and Victory/reward cascade is
        -- fading in -> tap safe neutral upper-center trophy region on ticks 2 & 4 to fast-forward the 12s animation so
        -- `btn_explore_return_city` / `btn_explore_next_stage` appear immediately instead of stalling to slice timeout!
        if st.sawLiveCombat then
            st.postCombatNoUiTicks = st.postCombatNoUiTicks + 1
            if st.postCombatNoUiTicks == 2 or st.postCombatNoUiTicks == 4 then
                r.tap(720, 900, { attach = "center", label = "explore_victory_anim_skip", afterMs = delay + 550 })
                r.trace("explore_post_combat_anim_skip", { ticks = st.postCombatNoUiTicks })
                return
            end
        end

        st.combatTicks = st.combatTicks + 1
        if st.combatTicks <= 65 or (st.sawLiveCombat and st.postCombatNoUiTicks <= 5) then
            r.heartbeat("exploration_combat")
            r.sleep(1200)
            return
        end

        leaveCombatCritical(r)
        st.sawLiveCombat = false
        st.postCombatNoUiTicks = 0
        tracker.inExploreCombat = false
        r.trace("explore_combat_timeout", { combatTicks = st.combatTicks, battlesWon = st.battlesWon })
        st.exitTicks = 0
        return sExit
    end)

    rt.state(sExit, function(r)
        leaveCombatCritical(r)
        st.sawLiveCombat = false
        st.postCombatNoUiTicks = 0

        if nav.isInCity(r, anchors) then
            return finishFlow(r, st.exitReason or "exploration_complete")
        end

        st.exitLoops = st.exitLoops + 1
        if st.exitLoops >= 10 then
            return finishFlow(r, "exploration_exit_cap")
        end
        if st.exitLoops == 8 then
            r.key("back", { afterMs = delay + 450 })
            return
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end

        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 8 then
            return finishFlow(r, "exploration_complete")
        end
    end)

    return sEnter, sCombat
end

-- Wave 56.74 (Wave 51 Operator Policy 63d0fe46a28c1368): PR #48 3-Phase Homing Solo Test Driver
-- (`soloModule == "exploration"` | `"explore"` | `"mod_exploration"` ONLY; ZERO effect on normal 24/7 autoloop).
-- Verifies `exploration.cooldownSec` (`900`), `params.idleChestMinHours` (`6` -> `21600s`), `params.allowStagePush`
-- (`true`/`false`), and clean fallback when `_G.GM_MODULE_POLICY` is absent!
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = tracker.actionDelayMs
    local maxHomingSteps = tonumber(opts.maxHomingSteps) or 10
    local sHoming = "homing_to_city"
    local sDone = "explore_solo_done"
    local params = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS or {}

    if type(params.seedPersist) == "table" then
        for sk, sv in pairs(params.seedPersist) do
            if type(sk) == "string" and sk ~= "" then
                if type(sv) == "table" and tonumber(sv.offsetFromNowSec) then
                    nav.persistSet(rt, sk, os.time() + tonumber(sv.offsetFromNowSec))
                else
                    nav.persistSet(rt, sk, sv)
                end
            end
        end
    end

    local solo = {
        homingSteps = 0,
        exitSteps = 0,
        finishStats = nil,
    }
    local summary = { exploreChestClaimed = false, exploreBattlesWon = 0 }

    local simElapsed = tonumber(params.simulatedSliceElapsedSec)
    local sExpEnter = M.registerFlow(rt, tracker, anchors, {
        prefix = "explore_solo",
        chestOnly = params.chestOnly == true,
        maxBattles = tonumber(params.maxExploreBattles) or 1,
        getSliceElapsedSec = simElapsed ~= nil and function() return simElapsed end or nil,
        maxSliceExploreStageSec = tonumber(params.maxSliceExploreStageSec) or 42,
        maxNextStageSliceSec = tonumber(params.maxExploreNextStageSliceSec) or 40,
        nextState = sDone,
        summary = summary,
        onFinish = function(_r, stats)
            solo.finishStats = stats
        end,
    })

    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("explore_pre_homing_city", {})
            end
            solo.homingSteps = 0
            return sExpEnter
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
            local enabled, cdSec, chestCdSec, allowStagePush, minHours = M.readExplorePolicy(r, opts)
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("explore_post_homing_city", {
                    chestClaimed = summary.exploreChestClaimed == true,
                })
            end
            r.trace("explore_solo_done", {
                enabled = enabled,
                cooldownSec = cdSec,
                chestCooldownSec = chestCdSec,
                idleChestMinHours = minHours,
                allowStagePush = allowStagePush,
                chestClaimed = summary.exploreChestClaimed == true,
                battlesWon = summary.exploreBattlesWon or 0,
            })
            r.succeed("explore_solo_complete:cd=" .. tostring(cdSec)
                .. ":chestCd=" .. tostring(chestCdSec)
                .. ":push=" .. tostring(allowStagePush)
                .. ":claimed=" .. tostring(summary.exploreChestClaimed == true))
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
