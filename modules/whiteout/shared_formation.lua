-- whiteout/shared_formation.lua
-- S6 Shared Hero & Troop Formation Primitive (`ISS-d447b25b`, Wave 56.43 / Ops Wave 8 Col 0 Leaf-First Campaign #1).
-- Unifies squad formation detection, quick-deploy/equalize, optional preset selection, PR #48 `dryCommit` + `captureEvidence`
-- commit hooks, clean exit back-out, and a 3-Phase Homing Solo Test Driver (`soloModule == "formation"`) across:
--   1. `slg_formation` (`进攻阵容配置` / `ui_panel_arena_arenaslgformationallocationpopuppanel`)
--   2. `hero_pick` (`小队设置` / `ui_panel_arena_arenapickpanel` & Exploration deploy)
--   3. `march_deploy` (`出征` / World Map gather & beast march deploy)
-- Strictly Lua 5.2.4, `gmRuntime v2.6.0`, ZERO spend / ZERO diamond risk.

local nav = require("whiteout.common_nav")

local M = {}

-- Detects which formation/deploy layout is currently on screen.
-- Returns "slg_formation" | "hero_pick" | "march_deploy" | nil.
function M.detectMode(r, anchors)
    if not anchors then
        return nil
    end
    if anchors.arena_slg_formation_marker and r.exists("arena_slg_formation_marker", { quiet = true }) then
        return "slg_formation"
    end
    if (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
        or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true })) then
        return "hero_pick"
    end
    if (anchors.btn_world_gather_deploy_blue and r.exists("btn_world_gather_deploy_blue", { quiet = true }))
        or (anchors.btn_world_march_deploy_blue and r.exists("btn_world_march_deploy_blue", { quiet = true })) then
        return "march_deploy"
    end
    return nil
end

local function captureBeforeCommit(r, mode, anchorName)
    if type(r.captureEvidence) ~= "function" then
        return
    end
    local shouldCapture = (type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
        or (type(r.isDryCommit) == "function" and r.isDryCommit())
    if shouldCapture then
        r.captureEvidence("formation_before_commit", {
            mode = mode or "unknown",
            anchor = anchorName or "",
        })
    end
end

-- Executes one bounded deploy/commit step on any recognized formation screen.
-- Returns: status ("committed" | "dry_commit" | "quick_deployed" | "waiting" | "timeout"), mode, anchorName.
function M.stepDeployAndCommit(r, anchors, state, opts)
    state = state or {}
    opts = opts or {}
    local commitFlag = opts.commit ~= false
    local delayMs = tonumber(opts.delayMs) or 650
    local afterCommitMs = tonumber(opts.afterCommitMs) or (delayMs + 1400)
    local maxWaitTicks = tonumber(opts.maxWaitTicks) or 5
    local labelPrefix = tostring(opts.labelPrefix or "formation")
    local skipQuickDeploy = opts.skipQuickDeploy == true
    local defenseMode = opts.defenseMode == true

    local mode = M.detectMode(r, anchors)
    if not mode then
        state.waitTicks = (state.waitTicks or 0) + 1
        if state.waitTicks >= maxWaitTicks then
            return "timeout", nil, nil
        end
        return "waiting", nil, nil
    end

    state.waitTicks = 0

    -- Optional preset-slot hook (no blind coordinates; delegates to caller's verified presetTapFn if supplied).
    if type(opts.presetSlot) == "number" and opts.presetSlot >= 1 and opts.presetSlot <= 8
        and not state.presetTapped and type(opts.presetTapFn) == "function" then
        state.presetTapped = true
        local presetOk = opts.presetTapFn(r, opts.presetSlot, mode)
        if presetOk then
            r.trace("formation_preset_selected", { slot = opts.presetSlot, mode = mode })
            return "quick_deployed", mode, "preset_slot_" .. tostring(opts.presetSlot)
        end
    end

    if mode == "slg_formation" then
        if anchors.btn_arena_slg_fight_blue and r.exists("btn_arena_slg_fight_blue", { quiet = true }) then
            captureBeforeCommit(r, mode, "btn_arena_slg_fight_blue")
            local ok, tag = r.tapAnchor("btn_arena_slg_fight_blue", {
                quiet = true,
                commit = commitFlag,
                label = labelPrefix .. "_slg_fight",
                afterMs = afterCommitMs,
            })
            if ok then
                state.quickDeployed = false
                if tag == "dry_commit" then
                    return "dry_commit", mode, "btn_arena_slg_fight_blue"
                end
                return "committed", mode, "btn_arena_slg_fight_blue"
            end
        elseif not skipQuickDeploy and not state.quickDeployed
            and r.tapAnchor("arena_slg_formation_marker", {
                quiet = true,
                label = labelPrefix .. "_slg_equalize",
                afterMs = delayMs + 450,
            }) then
            state.quickDeployed = true
            return "quick_deployed", mode, "arena_slg_formation_marker"
        end
        return "waiting", mode, nil
    end

    if mode == "hero_pick" then
        local hasQuickDeploy = anchors.btn_explore_quick_deploy
            and r.exists("btn_explore_quick_deploy", { quiet = true })
        local hasFightStart = anchors.btn_explore_fight_start
            and r.exists("btn_explore_fight_start", { quiet = true })

        if not skipQuickDeploy and not state.quickDeployed and hasQuickDeploy
            and r.tapAnchor("btn_explore_quick_deploy", {
                quiet = true,
                label = labelPrefix .. "_quick_deploy",
                afterMs = delayMs + 350,
            }) then
            state.quickDeployed = true
            return "quick_deployed", mode, "btn_explore_quick_deploy"
        end

        if hasFightStart then
            captureBeforeCommit(r, mode, "btn_explore_fight_start")
            local ok, tag = r.tapAnchor("btn_explore_fight_start", {
                quiet = true,
                commit = commitFlag,
                label = labelPrefix .. "_fight_start",
                afterMs = afterCommitMs,
            })
            if ok then
                state.quickDeployed = false
                if tag == "dry_commit" then
                    return "dry_commit", mode, "btn_explore_fight_start"
                end
                return "committed", mode, "btn_explore_fight_start"
            end
        end

        if defenseMode and state.quickDeployed and hasQuickDeploy then
            captureBeforeCommit(r, "defense_save", "arena_pick_btn_save")
            local ok, tag = r.tap(1055, 3037, {
                attach = "bottom_right",
                commit = commitFlag,
                label = labelPrefix .. "_defense_save",
                afterMs = delayMs + 750,
            })
            if ok then
                state.quickDeployed = false
                if tag == "dry_commit" then
                    return "dry_commit", "defense_save", "arena_pick_btn_save"
                end
                return "committed", "defense_save", "arena_pick_btn_save"
            end
        end
        return "waiting", mode, nil
    end

    if mode == "march_deploy" then
        local deployAnchor = (anchors.btn_world_gather_deploy_blue
            and r.exists("btn_world_gather_deploy_blue", { quiet = true }))
            and "btn_world_gather_deploy_blue" or "btn_world_march_deploy_blue"
        if anchors[deployAnchor] and r.exists(deployAnchor, { quiet = true }) then
            captureBeforeCommit(r, mode, deployAnchor)
            local ok, tag = r.tapAnchor(deployAnchor, {
                quiet = true,
                commit = commitFlag,
                label = labelPrefix .. "_march_deploy",
                afterMs = afterCommitMs,
            })
            if ok then
                state.quickDeployed = false
                if tag == "dry_commit" then
                    return "dry_commit", mode, deployAnchor
                end
                return "committed", mode, deployAnchor
            end
        end
        return "waiting", mode, nil
    end

    return "waiting", mode, nil
end

-- Exits formation / parent screens cleanly back toward City HUD without leaking residual modals.
-- Returns: reachedCity (boolean), stepTag (string).
function M.exitFormation(r, anchors, navMod, tracker, opts)
    opts = opts or {}
    local navLib = navMod or nav
    local delayMs = (tracker and tracker.actionDelayMs) or tonumber(opts.delayMs) or 650

    if navLib.isInCity(r, anchors) then
        return true, "city_hud"
    end

    if anchors.modal_arena_list_header and r.exists("modal_arena_list_header", { quiet = true }) then
        if anchors.modal_upgrade_close_x and navLib.dismissModalCloseX(r, tracker, anchors, "modal_upgrade_close_x", {
            reason = "exit_formation_close_arena_list",
            afterMs = delayMs + 550,
        }) then
            return false, "close_arena_list"
        end
        r.key("back", { afterMs = delayMs + 550 })
        return false, "key_back_arena_list"
    end

    if navLib.isQuickQueueOpen(r, anchors) then
        navLib.closeQuickQueue(r, anchors, delayMs + 400)
        return false, "close_quick_queue"
    end

    if anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }) then
        if navLib.tapBackArrowOrKey(r, tracker, anchors, {
            reason = "exit_formation_back_arrow",
            verifiedBackArrow = true,
        }) then
            return false, "back_arrow"
        end
    end

    if navLib.tryBackOrClose(r, tracker, { anchors = anchors }) then
        return false, "try_back_or_close"
    end

    return false, "waiting"
end

-- Registers the PR #48 3-Phase Homing Solo Test Flow (`soloModule == "formation"` ONLY):
--   Phase 0: `homing_to_city` (max 8 steps -> confirm clean City HUD or `HOMING_FAILED`)
--   Phase 1: `formation_solo_enter` (Explore Hub -> Battle entry driver; works on all 3 devices Lv.1-Lv.25!)
--            -> `formation_solo_act` (`M.stepDeployAndCommit` with `commit = true`)
--   Phase 2: `formation_homing_exit` (mandatory Post-Homing back to clean City HUD -> `SUCC_EXIT`)
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local delay = (tracker and tracker.actionDelayMs) or 650
    local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
    local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10

    local sHoming = "homing_to_city"
    local sEnter = "formation_solo_enter"
    local sAct = "formation_solo_act"
    local sExit = "formation_homing_exit"

    local st = {
        homingSteps = 0,
        homingIdleSteps = 0,
        entryTries = 0,
        enterWaitTicks = 0,
        exitSteps = 0,
        exitIdleSteps = 0,
        outcome = "unknown",
        form = { quickDeployed = false, presetTapped = false, waitTicks = 0 },
    }

    local function resetSoloState()
        st.homingSteps = 0
        st.homingIdleSteps = 0
        st.entryTries = 0
        st.enterWaitTicks = 0
        st.exitSteps = 0
        st.exitIdleSteps = 0
        st.outcome = "unknown"
        st.form.quickDeployed = false
        st.form.presetTapped = false
        st.form.waitTicks = 0
    end

    -- Phase 0: Pre-Homing -> strongly confirm clean City HUD (max 8 steps).
    rt.state(sHoming, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            st.homingSteps = 0
            st.homingIdleSteps = 0
            st.entryTries = 0
            st.enterWaitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("formation_pre_homing_city", { phase = "phase0" })
            end
            r.trace("formation_homing_ready", {})
            return sEnter
        end

        st.homingSteps = st.homingSteps + 1
        if st.homingSteps > maxPreHomingSteps then
            r.trace("formation_homing_failed", { steps = st.homingSteps })
            r.fail("HOMING_FAILED")
            return
        end

        local _, exitTag = M.exitFormation(r, anchors, nav, tracker, { delayMs = delay })
        -- Wave 56.44 (ISS-6db8ca02): Arrowless fullscreen splash (e.g. `雇佣队列 [试用15分钟]`, no `<` & no `×`) ->
        -- after >=1 idle round off City/World HUD, press Android hardware Back without touching any splash CTA!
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

    -- Phase 1a: Entry Driver -> navigate from City HUD into a live Formation screen (Explore Hub -> Battle).
    rt.state(sEnter, function(r)
        if M.detectMode(r, anchors) ~= nil then
            st.form.quickDeployed = false
            st.form.waitTicks = 0
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("formation_screen_entered", { mode = M.detectMode(r, anchors) })
            end
            return sAct
        end

        local onExploreHub = (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
            or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
            or (anchors.btn_explore_battle and r.exists("btn_explore_battle", { quiet = true }))

        if onExploreHub then
            if anchors.btn_explore_battle and r.tapAnchor("btn_explore_battle", { quiet = true, afterMs = delay + 900 }) then
                st.enterWaitTicks = 0
                r.resetStagnation()
                r.trace("formation_entry_explore_battle", {})
                return sAct
            end
            -- Idempotent / unavailable state: Explore Hub has no battle CTA -> record persist cooldown & exit cleanly!
            st.outcome = "empty"
            if type(r.persistSet) == "function" then
                r.persistSet("formation_solo_empty_ts", os.time())
            end
            r.trace("formation_solo_empty", { reason = "explore_battle_unavailable" })
            st.exitSteps = 0
            return sExit
        end

        if nav.isInCity(r, anchors) then
            if st.entryTries >= 2 then
                st.outcome = "empty"
                if type(r.persistSet) == "function" then
                    r.persistSet("formation_solo_empty_ts", os.time())
                end
                r.trace("formation_solo_empty", { reason = "entry_unavailable" })
                st.exitSteps = 0
                return sExit
            end
            if anchors.hud_btn_explore and r.tapAnchor("hud_btn_explore", { quiet = true, afterMs = delay + 950 }) then
                st.entryTries = st.entryTries + 1
                st.enterWaitTicks = 0
                r.resetStagnation()
                r.trace("formation_entry_open_explore", {})
                return
            end
            st.outcome = "empty"
            if type(r.persistSet) == "function" then
                r.persistSet("formation_solo_empty_ts", os.time())
            end
            r.trace("formation_solo_empty", { reason = "no_explore_hud_button" })
            st.exitSteps = 0
            return sExit
        end

        st.enterWaitTicks = st.enterWaitTicks + 1
        if st.enterWaitTicks >= 4 then
            st.outcome = "empty"
            r.trace("formation_solo_empty", { reason = "entry_wait_timeout" })
            st.exitSteps = 0
            return sExit
        end
        r.sleep(350)
    end)

    -- Phase 1b: Execute Shared Formation Primitive (`commit = true` -> dryCommit intercepts safely!).
    rt.state(sAct, function(r)
        local status, mode, anchorName = M.stepDeployAndCommit(r, anchors, st.form, {
            commit = true,
            delayMs = delay,
            maxWaitTicks = 4,
            labelPrefix = "formation_solo",
        })

        if status == "quick_deployed" then
            r.resetStagnation()
            r.trace("formation_solo_quick_deploy", { mode = mode, anchor = anchorName })
            return
        end

        if status == "dry_commit" then
            st.outcome = "dry_commit"
            r.resetStagnation()
            r.trace("formation_solo_dry_commit", { mode = mode, anchor = anchorName })
            st.exitSteps = 0
            return sExit
        end

        if status == "committed" then
            st.outcome = "committed"
            r.resetStagnation()
            r.trace("formation_solo_committed", { mode = mode, anchor = anchorName })
            st.exitSteps = 0
            return sExit
        end

        if status == "timeout" then
            st.outcome = "empty"
            if type(r.persistSet) == "function" then
                r.persistSet("formation_solo_empty_ts", os.time())
            end
            r.trace("formation_solo_empty", { reason = "formation_timeout" })
            st.exitSteps = 0
            return sExit
        end

        r.sleep(350)
    end)

    -- Phase 2: Post-Homing -> mandatory return to clean City HUD with 0 residual modals before SUCC_EXIT!
    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
            local finalOutcome = st.outcome
            if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
                r.captureEvidence("formation_post_homing_city", { outcome = finalOutcome })
            end
            r.trace("formation_solo_done", { outcome = finalOutcome })
            resetSoloState()
            r.succeed("formation_solo_complete")
            return
        end

        st.exitSteps = st.exitSteps + 1
        if st.exitSteps > maxPostHomingSteps then
            r.trace("formation_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
            resetSoloState()
            r.fail("POST_HOMING_FAILED")
            return
        end

        local _, exitTag = M.exitFormation(r, anchors, nav, tracker, { delayMs = delay })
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
