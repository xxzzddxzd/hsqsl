-- whiteout/mod_hospital.lua
-- Reusable Infirmary / Hospital Free Wounded-Troop Healing FSM for Whiteout Survival (com.gof.global).
-- Wave 56.40 (P4 Pilot / ISS-c46e8c68): Strictly ZERO-SPEND & ZERO-DIAMOND healing flow:
--   <prefix>_enter -> <prefix>_act -> <prefix>_exit
-- P0 HARD GUARD: NEVER taps yellow `BtnCompleteNow` (`立即完成` diamond spend) or speedup buttons.
-- ONLY uses free `快速选择` (`btn_hospital_quick_select_blue`) -> free blue `治疗` (`btn_hospital_cure_blue`),
-- optional zero-diamond left batch refill on `modal_get_more_header`, and free Alliance Help bubble.

local nav = require("whiteout.common_nav")
local modCityOps = require("whiteout.mod_city_ops")

local M = {}

function M.registerHospitalFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "hospital"
    local nextState = opts.nextState
    local summary = opts.summary
    local onEmptyVisit = opts.onEmptyVisit
    local onResourceShortage = opts.onResourceShortage
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sAct = prefix .. "_act"
    local sExit = prefix .. "_exit"

    local st = {
        enterTicks = 0,
        actTicks = 0,
        exitTicks = 0,
        quickSelectTapped = false,
        cureTapped = false,
        cureVerifyTicks = 0,
        healedThisVisit = 0,
        sawBusy = false,
        shortageHit = false,
        helpTapped = false,
        exitReason = nil,
    }

    local function resetFlow()
        st.enterTicks = 0
        st.actTicks = 0
        st.exitTicks = 0
        st.quickSelectTapped = false
        st.cureTapped = false
        st.cureVerifyTicks = 0
        st.healedThisVisit = 0
        st.sawBusy = false
        st.shortageHit = false
        st.helpTapped = false
        st.exitReason = nil
    end

    local function finish(r, reason)
        local finalReason = reason or st.exitReason or "hospital_complete"
        local healed = st.healedThisVisit
        local wasBusy = st.sawBusy
            or string.find(finalReason, "already_healing", 1, true) ~= nil
        local wasShortage = st.shortageHit or finalReason == "resource_shortage"
        resetFlow()
        tracker.inHospitalFlow = false
        tracker.resetStreak()
        r.trace("hospital_done", { reason = finalReason, healed = healed })
        if healed == 0 then
            if wasShortage and type(onResourceShortage) == "function" then
                onResourceShortage(r, finalReason)
            elseif not wasBusy and type(onEmptyVisit) == "function" then
                onEmptyVisit(r, finalReason)
            end
        end
        if nextState then
            return nextState
        end
        r.succeed("hospital_complete")
    end

    local function creditHealStarted(r, confirmed)
        st.cureTapped = false
        st.cureVerifyTicks = 0
        st.healedThisVisit = st.healedThisVisit + 1
        if summary then
            summary.hospitalHealsStarted = (summary.hospitalHealsStarted or 0) + 1
        end
        st.exitReason = "heal_started"
        r.trace("hospital_heal_started", {
            total = summary and summary.hospitalHealsStarted or 1,
            confirmed = confirmed or "unknown",
        })
    end

    local function tryTapFreeAllianceHelp(r)
        if st.helpTapped then
            return false
        end
        if anchors.btn_building_alliance_help_bubble_city
            and r.tapAnchor("btn_building_alliance_help_bubble_city", { quiet = true, afterMs = delay + 450 }) then
            st.helpTapped = true
            r.resetStagnation()
            r.trace("hospital_alliance_help", { source = "city_bubble" })
            return true
        end
        if anchors.btn_building_alliance_help_bubble
            and r.tapAnchor("btn_building_alliance_help_bubble", { quiet = true, afterMs = delay + 450 }) then
            st.helpTapped = true
            r.resetStagnation()
            r.trace("hospital_alliance_help", { source = "radial_bubble" })
            return true
        end
        return false
    end

    rt.state(sEnter, function(r)
        tracker.inHospitalFlow = true
        if nav.isHospitalScreen(r, anchors) then
            st.enterTicks = 0
            st.actTicks = 0
            return sAct
        end

        if nav.isInCity(r, anchors)
            and anchors.signal_city_hospital_wounded_bubble
            and r.tapAnchor("signal_city_hospital_wounded_bubble", { quiet = true, afterMs = delay + 750 }) then
            st.enterTicks = 0
            st.actTicks = 0
            r.resetStagnation()
            r.trace("hospital_enter_bubble", {})
            return sAct
        end

        st.enterTicks = st.enterTicks + 1
        if nav.isInCity(r, anchors) then
            r.trace("hospital_no_wounded", { source = "enter_no_bubble" })
            return finish(r, "no_wounded")
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end
        if st.enterTicks >= 4 then
            return finish(r, "enter_timeout")
        end
    end)

    rt.state(sAct, function(r)
        tracker.inHospitalFlow = true

        -- 1. If tapping free `治疗` (`btn_hospital_cure_blue`) popped a resource shortage modal (`获取更多`),
        --    run strictly ZERO-DIAMOND left batch refill (`×N`) OR cleanly exit with `resource_shortage`!
        if anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }) then
            st.cureTapped = false
            st.cureVerifyTicks = 0
            if modCityOps.tryCityUpgradeStep(r, tracker, anchors, summary, { skipTrain = true }) then
                if tracker.lastCityOpsAction == "get_more_close_empty" then
                    tracker.getMoreExhausted = false
                    st.shortageHit = true
                    st.exitReason = "resource_shortage"
                    r.trace("hospital_resource_shortage", {
                        resource = tracker.lastShortageResource or nav.persistGet(r, "last_shortage_resource") or "unknown",
                    })
                    st.exitTicks = 0
                    return sExit
                end
                st.actTicks = 0
                return
            end
        end

        if not nav.isOnCityOrWorldHud(r, anchors)
            and anchors.modal_shortage_close_x and r.exists("modal_shortage_close_x", { quiet = true }) then
            st.cureTapped = false
            st.cureVerifyTicks = 0
            st.shortageHit = true
            st.exitReason = "resource_shortage"
            tracker.needResourceRefill = true
            r.tapAnchor("modal_shortage_close_x", { quiet = true, afterMs = delay + 350 })
            r.trace("hospital_resource_shortage", { source = "modal_shortage_close_x" })
            st.exitTicks = 0
            return sExit
        end

        -- 2. Post-tap verification after tapping FREE blue `治疗` (`btn_hospital_cure_blue`):
        --    In `com.gof.global` (`p4_phone_hospital_healing.png`), starting free healing auto-returns directly
        --    to City HUD with a green healing bar + free Alliance Help handshake bubble over the Infirmary!
        if st.cureTapped then
            if nav.isInCity(r, anchors) then
                creditHealStarted(r, "returned_to_city")
                tryTapFreeAllianceHelp(r)
                return finish(r, "heal_started")
            end
            local cureStillVisible = anchors.btn_hospital_cure_blue
                and r.exists("btn_hospital_cure_blue", { quiet = true })
            if not cureStillVisible then
                creditHealStarted(r, "cure_btn_cleared")
                st.exitTicks = 0
                return sExit
            end
            st.cureVerifyTicks = st.cureVerifyTicks + 1
            if st.cureVerifyTicks >= 2 then
                st.cureTapped = false
                st.cureVerifyTicks = 0
                st.exitReason = "cure_no_change"
                r.trace("hospital_cure_no_change", {})
                st.exitTicks = 0
                return sExit
            end
            r.sleep(400)
            return
        end

        -- 3. Inside `ui_panel_hospital_hospitalmainpanel` (or popup variant):
        --    STRICTLY ZERO-SPEND: ONLY tap bottom-left `快速选择` and bottom-right blue `治疗` — NEVER bottom-center yellow `立即完成`!
        if nav.isHospitalScreen(r, anchors) then
            -- 3a. Free blue `治疗` (`BtnCure`) is enabled -> tap it and verify next tick!
            if anchors.btn_hospital_cure_blue
                and r.tapAnchor("btn_hospital_cure_blue", { quiet = true, afterMs = delay + 800 }) then
                st.cureTapped = true
                st.cureVerifyTicks = 0
                st.actTicks = 0
                r.resetStagnation()
                r.trace("hospital_cure_tap", { quickSelected = st.quickSelectTapped })
                return
            end

            -- 3b. Sliders start at 0 until `快速选择` (`BtnQuickSelection`) is tapped once -> tap it to select wounded troops!
            if not st.quickSelectTapped and anchors.btn_hospital_quick_select_blue
                and r.tapAnchor("btn_hospital_quick_select_blue", { quiet = true, afterMs = delay + 600 }) then
                st.quickSelectTapped = true
                st.actTicks = 0
                r.resetStagnation()
                r.trace("hospital_quick_select", {})
                return
            end

            -- 3c. Already healing (active healing progress bar or bottom-right speedup button present without blue `治疗`):
            --     NEVER tap yellow `立即完成` or speedup; record legitimate busy-lock and exit cleanly!
            local isAlreadyHealing = (anchors.barracks_training_progress_bar
                    and r.exists("barracks_training_progress_bar", { quiet = true }))
                or (anchors.btn_furnace_speedup_bottom_right
                    and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }))
            if isAlreadyHealing then
                st.sawBusy = true
                st.exitReason = "already_healing"
                r.trace("hospital_already_healing", { source = "hospital_screen" })
                st.exitTicks = 0
                return sExit
            end

            -- 3d. Neither blue `治疗` nor active healing -> 0 wounded troops (healthy Infirmary)! Exit cleanly + backoff.
            st.exitReason = "no_wounded"
            r.trace("hospital_no_wounded", { quickSelected = st.quickSelectTapped })
            st.exitTicks = 0
            return sExit
        end

        -- 4. Wait up to 3 ticks for Infirmary screen transition after tapping City bubble
        st.actTicks = st.actTicks + 1
        if st.actTicks >= 3 then
            if nav.isInCity(r, anchors) then
                r.trace("hospital_no_wounded", { source = "act_city_fallback" })
                return finish(r, "no_wounded")
            end
            st.exitReason = st.exitReason or "act_timeout"
            st.exitTicks = 0
            return sExit
        end
        r.sleep(350)
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            if st.healedThisVisit > 0 then
                tryTapFreeAllianceHelp(r)
            end
            return finish(r, st.exitReason or "exited_to_city")
        end

        if nav.isHospitalScreen(r, anchors)
            and anchors.btn_top_left_back_arrow
            and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 650 }) then
            st.exitTicks = 0
            r.resetStagnation()
            return
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end

        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 6 then
            return finish(r, st.exitReason or "exit_timeout")
        end
    end)

    return sEnter, sAct
end

return M
