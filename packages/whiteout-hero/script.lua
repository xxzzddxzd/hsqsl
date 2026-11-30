-- gmRuntime v2.3.0 — AI-Native Cross-Resolution Lua 5.2.4 Micro-Kernel for gmIDEv2 (Android)
-- Designed for readability, deterministic local diffs, universal multi-resolution adaptation
-- via GameMateCore native findAnchor + 9-zone coordinate mapping, framework-level app launch,
-- visual stagnation / A-B oscillation detection, structured [GM_TRACE] telemetry, and scheduler compatibility.

local GM_RUNTIME_VERSION = "2.3.0"

local function buildGmRuntime()
    local rt = {
        VERSION = GM_RUNTIME_VERSION,
        _cfg = {
            app = nil,
            autoLaunch = true,
            launchWaitMs = 2500,
            maxLaunchAttempts = 8,
            postLaunchGraceSec = 25,
            baseWidth = 0,
            baseHeight = 0,
            anchors = {},
            anchorMinScore = 0.85,
            maxRounds = 300,
            onMaxRounds = "fail", -- "fail" (finite skills) | "succeed" (continuous progression skills)
            maxIdleRounds = 12,
            stagnantWarnActions = 4, -- warn via [GM_TRACE] screen_stagnant after N visually ineffective/oscillating actions
            maxStagnantActions = 8,  -- abort with FAILED_EXIT after N stagnant/oscillating action ticks (0 = disable)
            tickDelayMs = 250,
            tapDurationMs = 50,
            tapJitter = 3,
            blindThresholdSec = 10,
            traceMisses = true,
        },
        _states = {},
        _interrupts = {},
        _currentState = nil,
        _round = 0,
        _idleRounds = 0,
        _launchAttempts = 0,
        _launchedAt = nil,
        _learnedScale = nil,
        _inInterrupt = false,
        _stagnantActions = 0,
        _oscillationActions = 0,
        _prevActionFp = nil,
        _prevPrevActionFp = nil,
        _heartbeatRound = -1,
    }

    local function logRaw(line)
        if type(nLog) == "function" then
            nLog(line)
        else
            print(line)
        end
    end

    local function jsonEscape(s)
        s = tostring(s or "")
        s = s:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", "\\n"):gsub("\r", "\\r"):gsub("\t", "\\t")
        return '"' .. s .. '"'
    end

    local function encodeJsonValue(v, depth)
        local t = type(v)
        if t == "number" or t == "boolean" then
            return tostring(v)
        elseif v == nil then
            return "null"
        elseif t == "table" and (depth or 0) < 3 then
            local isArr = true
            local maxIdx = 0
            local count = 0
            for k in pairs(v) do
                count = count + 1
                if type(k) ~= "number" or k < 1 or math.floor(k) ~= k then
                    isArr = false
                    break
                end
                if k > maxIdx then maxIdx = k end
            end
            if isArr and count > 0 and maxIdx == count then
                local arr = {}
                for i = 1, count do
                    arr[i] = encodeJsonValue(v[i], (depth or 0) + 1)
                end
                return "[" .. table.concat(arr, ",") .. "]"
            end
            local keys = {}
            for k in pairs(v) do keys[#keys + 1] = k end
            table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
            local parts = {}
            for i = 1, #keys do
                local k = keys[i]
                parts[#parts + 1] = jsonEscape(k) .. ":" .. encodeJsonValue(v[k], (depth or 0) + 1)
            end
            return "{" .. table.concat(parts, ",") .. "}"
        else
            return jsonEscape(v)
        end
    end

    local function encodeFlatJson(tbl)
        return encodeJsonValue(tbl, 0)
    end

    function rt.trace(event, fields)
        local payload = { event = event, state = rt._currentState or "", round = rt._round }
        if type(fields) == "table" then
            for k, v in pairs(fields) do payload[k] = v end
        end
        logRaw("[GM_TRACE] " .. encodeFlatJson(payload))
    end

    local function markProgress(reason)
        _G.GM_HIT_COUNT = (_G.GM_HIT_COUNT or 0) + 1
        _G.GM_LAST_PROGRESS_AT = os.time()
        _G.GM_LAST_PROGRESS_REASON = tostring(reason or "")
        rt._idleRounds = 0
        rt._launchedAt = nil
    end

    local function checkStop()
        if _G.SCHEDULER_SHOULD_STOP then
            rt.trace("stopped", { reason = "scheduler_stop_flag" })
            error("SCRIPT_STOPPED")
        end
    end

    function rt.sleep(ms)
        local remaining = math.floor(tonumber(ms) or 0)
        if remaining <= 0 then
            checkStop()
            return
        end
        local longThreshold = tonumber(_G.GM_LONG_SLEEP_MS) or 10000
        if remaining >= longThreshold then
            _G.GM_LAST_PROGRESS_AT = (_G.GM_LAST_PROGRESS_AT or os.time()) + math.floor(remaining / 1000)
        end
        while remaining > 0 do
            checkStop()
            local step = remaining > 500 and 500 or remaining
            if type(mSleep) == "function" then
                mSleep(step)
            end
            remaining = remaining - step
        end
        checkStop()
    end

    local function parseHexColor(color)
        if type(color) == "number" then return color end
        if type(color) == "string" then
            local clean = color:gsub("^#", "0x")
            local n = tonumber(clean)
            if n then return n end
        end
        return 0
    end

    local function formatHex(c)
        return string.format("0x%06X", bit32.band(tonumber(c) or 0, 0xFFFFFF))
    end

    local function getDeviceSize()
        local w, h = nil, nil
        if type(getFrameSize) == "function" then
            local ok, fw, fh = pcall(getFrameSize)
            if ok and type(fw) == "number" and fw > 0 and type(fh) == "number" and fh > 0 then
                w, h = fw, fh
            end
        end
        if (not w or not h) and type(getScreenSize) == "function" then
            local ok, sw, sh = pcall(getScreenSize)
            if ok and type(sw) == "number" and sw > 0 and type(sh) == "number" and sh > 0 then
                w, h = sw, sh
            end
        end
        if not w or not h then
            w = rt._cfg.baseWidth > 0 and rt._cfg.baseWidth or 720
            h = rt._cfg.baseHeight > 0 and rt._cfg.baseHeight or 1280
        end
        return w, h
    end

    local function getEffectiveBase(devW, devH)
        local bw = rt._cfg.baseWidth or 0
        local bh = rt._cfg.baseHeight or 0
        if bw <= 0 or bh <= 0 then
            return devW, devH
        end
        if (bw < bh) ~= (devW < devH) and bw ~= bh and devW ~= devH then
            return bh, bw
        end
        return bw, bh
    end

    local function isCrossResolution(devW, devH)
        local bw, bh = getEffectiveBase(devW, devH)
        return bw ~= devW or bh ~= devH
    end

    function rt.getScale()
        local devW, devH = getDeviceSize()
        local bw, bh = getEffectiveBase(devW, devH)
        if bw == devW and bh == devH then
            return 1.0, 1.0
        end
        if rt._learnedScale and rt._learnedScale > 0 then
            return rt._learnedScale, rt._learnedScale
        end
        local s = math.min(devW / bw, devH / bh)
        return s, s
    end

    local function mapAxis(v, l0, l, s, side)
        if side == 0 then
            return v * s
        elseif side == 2 then
            return l - (l0 - v) * s
        else
            return l * 0.5 + (v - l0 * 0.5) * s
        end
    end

    local function resolveAttachSides(attach, x, y, bw, bh)
        local sxSide, sySide = nil, nil
        if attach == "top_left" then sxSide, sySide = 0, 0
        elseif attach == "top" then sxSide, sySide = 1, 0
        elseif attach == "top_right" then sxSide, sySide = 2, 0
        elseif attach == "left" then sxSide, sySide = 0, 1
        elseif attach == "center" then sxSide, sySide = 1, 1
        elseif attach == "right" then sxSide, sySide = 2, 1
        elseif attach == "bottom_left" then sxSide, sySide = 0, 2
        elseif attach == "bottom" then sxSide, sySide = 1, 2
        elseif attach == "bottom_right" then sxSide, sySide = 2, 2
        end
        if sxSide == nil then
            if x <= bw * 0.25 then sxSide = 0
            elseif x >= bw * 0.75 then sxSide = 2
            else sxSide = 1 end
        end
        if sySide == nil then
            if y <= bh * 0.20 then sySide = 0
            elseif y >= bh * 0.80 then sySide = 2
            else sySide = 1 end
        end
        return sxSide, sySide
    end

    function rt.mapPoint(x, y, attach)
        local devW, devH = getDeviceSize()
        local bw, bh = getEffectiveBase(devW, devH)
        if bw == devW and bh == devH then
            return math.floor(x + 0.5), math.floor(y + 0.5)
        end
        local px, py
        if attach == "stretch" then
            px = x * (devW / bw)
            py = y * (devH / bh)
        else
            local sx, sy = rt.getScale()
            local sxSide, sySide = resolveAttachSides(attach, x, y, bw, bh)
            px = mapAxis(x, bw, devW, sx, sxSide)
            py = mapAxis(y, bh, devH, sy, sySide)
        end
        px = math.max(0, math.min(devW - 1, math.floor(px + 0.5)))
        py = math.max(0, math.min(devH - 1, math.floor(py + 0.5)))
        return px, py
    end

    local function resolveAnchor(anchorOrName)
        if type(anchorOrName) == "string" then
            local spec = rt._cfg.anchors[anchorOrName]
            if not spec then
                error("Unknown anchor: " .. anchorOrName)
            end
            return anchorOrName, spec
        elseif type(anchorOrName) == "table" then
            return anchorOrName.name or "inline", anchorOrName
        end
        error("Invalid anchor argument: " .. type(anchorOrName))
    end

    local function checkBlindScreen()
        if type(getColor) ~= "function" then return false end
        local ok0, c0 = pcall(getColor, 10, 10)
        if not ok0 or (type(c0) == "number" and c0 ~= 0) then
            _G.__BLIND_SINCE = 0
            _G.__BLIND_REPORTED = false
            return false
        end
        local now = os.time()
        if not _G.__BLIND_SINCE or _G.__BLIND_SINCE == 0 then
            _G.__BLIND_SINCE = now
            return false
        end
        if now - _G.__BLIND_SINCE < rt._cfg.blindThresholdSec then
            return false
        end
        local w, h = getDeviceSize()
        local probes = {
            { math.floor(w * 0.25), math.floor(h * 0.25) },
            { math.floor(w * 0.50), math.floor(h * 0.50) },
            { math.floor(w * 0.75), math.floor(h * 0.75) },
        }
        for i = 1, #probes do
            local okp, cp = pcall(getColor, probes[i][1], probes[i][2])
            if okp and type(cp) == "number" and cp ~= 0 then
                _G.__BLIND_SINCE = 0
                _G.__BLIND_REPORTED = false
                rt.trace("blind_recovered", { probeHex = formatHex(cp) })
                return false
            end
        end
        if not _G.__BLIND_REPORTED then
            _G.__BLIND_REPORTED = true
            rt.trace("blind_detected", { elapsedSec = now - _G.__BLIND_SINCE })
        end
        return true
    end

    function rt.init(opts)
        opts = opts or {}
        for k, v in pairs(opts) do
            rt._cfg[k] = v
        end
        rt._states = {}
        rt._interrupts = {}
        rt._currentState = nil
        rt._round = 0
        rt._idleRounds = 0
        rt._launchAttempts = 0
        rt._launchedAt = nil
        rt._learnedScale = nil
        rt._inInterrupt = false
        _G.__BLIND_SINCE = 0
        _G.__BLIND_REPORTED = false
        -- gmRuntime manages cross-resolution mapping explicitly (via native findAnchor +
        -- 9-zone mapPoint) to avoid aspect-ratio stretch distortion and double-scaling.
        if type(setScreenScale) == "function" then
            setScreenScale(false)
        end
        local devW, devH = getDeviceSize()
        rt.trace("init", {
            version = GM_RUNTIME_VERSION,
            app = rt._cfg.app or "",
            baseW = rt._cfg.baseWidth,
            baseH = rt._cfg.baseHeight,
            devW = devW,
            devH = devH,
            crossRes = isCrossResolution(devW, devH),
            hasFindAnchor = (type(findAnchor) == "function"),
        })
        return rt
    end

    function rt.ensureApp(pkg)
        local target = pkg or rt._cfg.app
        if not target or target == "" then return true end

        local inFront = nil
        if type(frontAppBid) == "function" then
            local ok, cur = pcall(frontAppBid)
            if ok and type(cur) == "string" and cur ~= "" then
                inFront = (cur == target)
            end
        end
        if inFront == nil and type(isFrontApp) == "function" then
            local ok, flag = pcall(isFrontApp, target)
            if ok then
                inFront = (flag == 1 or flag == true)
            end
        end
        if inFront == nil then
            return true
        end
        if inFront then
            rt._launchAttempts = 0
            return true
        end

        rt._launchAttempts = rt._launchAttempts + 1
        local maxAttempts = tonumber(rt._cfg.maxLaunchAttempts) or 8
        if rt._launchAttempts > maxAttempts then
            rt.fail("Failed to launch/foreground app: " .. tostring(target))
        end

        rt.trace("launch_app", { package = target, attempt = rt._launchAttempts })
        if type(runApp) == "function" then
            runApp(target)
        end
        rt._launchedAt = os.time()
        _G.GM_LAST_PROGRESS_AT = os.time()
        rt.sleep(tonumber(rt._cfg.launchWaitMs) or 2500)
        return false
    end

    function rt.find(anchorOrName, opts)
        checkStop()
        opts = opts or {}
        local name, spec = resolveAnchor(anchorOrName)
        local mainColor = parseHexColor(spec.mainColor)
        local offsets = spec.offsets or ""
        local sim = tonumber(opts.similarity or spec.similarity) or 90

        local devW, devH = getDeviceSize()
        local bw, bh = getEffectiveBase(devW, devH)
        local crossRes = isCrossResolution(devW, devH)
        local r = opts.region or spec.region or { 0, 0, bw, bh }
        local x1, y1, x2, y2 = r[1] or 0, r[2] or 0, r[3] or bw, r[4] or bh

        if (crossRes or spec.image) and type(findAnchor) == "function" then
            local areaRatio = (bw > 0 and bh > 0)
                and (((math.abs(x2 - x1)) * (math.abs(y2 - y1))) / (bw * bh))
                or 1.0
            local fullScreen = (areaRatio >= 0.75)

            local scaleArg = opts.scale or spec.scale
            if not scaleArg then
                if rt._learnedScale and rt._idleRounds < 2 then
                    scaleArg = rt._learnedScale
                elseif rt._inInterrupt then
                    scaleArg = math.min(devW / bw, devH / bh)
                else
                    scaleArg = "auto"
                end
            end

            local fallbackArg = opts.fallback
            if fallbackArg == nil then fallbackArg = spec.fallback end
            if fallbackArg == nil then
                if fullScreen or rt._inInterrupt then
                    fallbackArg = false
                else
                    fallbackArg = (rt._idleRounds >= 1)
                end
            end

            local anchorSpec = {
                capture = { bw, bh },
                sim = sim,
                minScore = tonumber(opts.minScore or spec.minScore or rt._cfg.anchorMinScore) or 0.85,
                scale = scaleArg,
                attach = opts.attach or spec.attach or "auto",
                fallback = fallbackArg,
            }
            if spec.image then
                anchorSpec.image = spec.image
            else
                anchorSpec.mainColor = mainColor
                anchorSpec.offsetColors = offsets
            end
            if not fullScreen then
                anchorSpec.region = { x1, y1, x2, y2 }
            end
            if spec.x and spec.y then
                anchorSpec.x = spec.x
                anchorSpec.y = spec.y
            end

            local res = findAnchor(anchorSpec)
            if type(res) == "table" and type(res.px) == "number" and type(res.py) == "number" then
                if not rt._learnedScale and res.scaleX and res.scaleY
                   and math.abs(res.scaleX - res.scaleY) < 0.01 then
                    rt._learnedScale = res.scaleX
                    rt.trace("scale_learned", {
                        scale = res.scaleX,
                        devW = devW,
                        devH = devH,
                        baseW = bw,
                        baseH = bh,
                        anchor = name,
                    })
                end
                rt.trace("find_hit", {
                    anchor = name,
                    x = res.px,
                    y = res.py,
                    sim = sim,
                    scale = res.scaleX or 1,
                    score = res.score or 1,
                    fallback = res.fallback == true,
                })
                return res.px, res.py, res
            end
        else
            local fx, fy = -1, -1
            if type(findMultiColorInRegionFuzzy) == "function" then
                fx, fy = findMultiColorInRegionFuzzy(mainColor, offsets, sim, x1, y1, x2, y2)
            elseif type(findColor) == "function" then
                local tol = math.floor((100 - sim) * 2.55)
                fx, fy = findColor(mainColor, tol, x1, y1, x2, y2)
            end

            if type(fx) == "number" and fx >= 0 and type(fy) == "number" and fy >= 0 then
                rt.trace("find_hit", { anchor = name, x = fx, y = fy, sim = sim })
                return fx, fy, { px = fx, py = fy, scaleX = 1, scaleY = 1, score = 1, fallback = false }
            end
        end

        if rt._cfg.traceMisses and not opts.quiet and not rt._inInterrupt then
            local cx, cy = rt.mapPoint(math.floor((x1 + x2) / 2), math.floor((y1 + y2) / 2), spec.attach)
            local actualHex = ""
            if type(getColor) == "function" then
                local ok, c = pcall(getColor, cx, cy)
                if ok then actualHex = formatHex(c) end
            end
            rt.trace("find_miss", {
                anchor = name,
                expected = formatHex(mainColor),
                probeX = cx,
                probeY = cy,
                actual = actualHex,
            })
        end
        return nil, nil, nil
    end

    function rt.exists(anchorOrName, opts)
        local x = rt.find(anchorOrName, opts)
        return x ~= nil
    end

    local function refreshScreen()
        if type(keepScreen) == "function" then
            pcall(keepScreen, true)
        elseif type(resetScreen) == "function" then
            pcall(resetScreen)
        end
    end

    local function releaseScreen()
        if type(keepScreen) == "function" then
            pcall(keepScreen, false)
        end
    end

    function rt.wait(anchorOrName, timeoutMs, intervalMs)
        local timeout = tonumber(timeoutMs) or 5000
        local interval = tonumber(intervalMs) or 300
        local elapsed = 0
        while elapsed <= timeout do
            refreshScreen()
            local x, y, m = rt.find(anchorOrName, { quiet = elapsed < timeout })
            releaseScreen()
            if x then return x, y, m end
            if elapsed >= timeout then break end
            local step = math.min(interval, timeout - elapsed)
            rt.sleep(step)
            elapsed = elapsed + step
        end
        return nil, nil, nil
    end

    function rt.tapRaw(px, py, opts)
        checkStop()
        releaseScreen()
        opts = opts or {}
        local devW, devH = getDeviceSize()
        local sx = rt.getScale()
        local jitter = opts.jitter ~= nil and opts.jitter or rt._cfg.tapJitter
        local tx, ty = math.floor(px + 0.5), math.floor(py + 0.5)
        if jitter > 0 then
            local scaledJitter = math.max(1, math.floor(jitter * sx + 0.5))
            tx = tx + math.random(-scaledJitter, scaledJitter)
            ty = ty + math.random(-scaledJitter, scaledJitter)
        end
        tx = math.max(0, math.min(devW - 1, tx))
        ty = math.max(0, math.min(devH - 1, ty))
        local dur = tonumber(opts.durationMs) or rt._cfg.tapDurationMs
        if type(tap) == "function" then
            tap(tx, ty, dur)
        elseif type(touchDown) == "function" and type(touchUp) == "function" then
            touchDown(1, tx, ty)
            rt.sleep(dur)
            touchUp(1, tx, ty)
        end
        markProgress("tap")
        rt.trace("action", { kind = "tap", x = tx, y = ty, durationMs = dur, label = opts.label or "" })
        if opts.afterMs and opts.afterMs > 0 then
            rt.sleep(opts.afterMs)
        end
        return true
    end

    function rt.tap(x, y, opts)
        opts = opts or {}
        if opts.raw then
            return rt.tapRaw(x, y, opts)
        end
        local px, py = rt.mapPoint(x, y, opts.attach)
        return rt.tapRaw(px, py, opts)
    end

    function rt.tapAnchor(anchorOrName, opts)
        opts = opts or {}
        local name, spec = resolveAnchor(anchorOrName)
        local px, py, match = rt.find(anchorOrName, opts)
        if not px then return false end
        local sx, sy = rt.getScale()
        if match and match.scaleX and match.scaleY then
            sx, sy = match.scaleX, match.scaleY
        end
        local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
        local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
        local tapOpts = {}
        for k, v in pairs(opts) do tapOpts[k] = v end
        tapOpts.label = tapOpts.label or name
        return rt.tapRaw(px + ox * sx, py + oy * sy, tapOpts)
    end

    function rt.swipe(x1, y1, x2, y2, durationMs, opts)
        checkStop()
        releaseScreen()
        opts = opts or {}
        local sx1, sy1, sx2, sy2
        if opts.raw then
            sx1, sy1 = math.floor(x1 + 0.5), math.floor(y1 + 0.5)
            sx2, sy2 = math.floor(x2 + 0.5), math.floor(y2 + 0.5)
        else
            sx1, sy1 = rt.mapPoint(x1, y1, opts.attach)
            sx2, sy2 = rt.mapPoint(x2, y2, opts.attach)
        end
        local dur = tonumber(durationMs) or 350
        if type(swipe) == "function" then
            swipe(sx1, sy1, sx2, sy2, dur)
        elseif type(touchDown) == "function" and type(touchMove) == "function" and type(touchUp) == "function" then
            touchDown(1, sx1, sy1)
            rt.sleep(math.floor(dur / 2))
            touchMove(1, sx2, sy2)
            rt.sleep(math.floor(dur / 2))
            touchUp(1, sx2, sy2)
        end
        markProgress("swipe")
        rt.trace("action", { kind = "swipe", x1 = sx1, y1 = sy1, x2 = sx2, y2 = sy2, durationMs = dur })
        if opts.afterMs and opts.afterMs > 0 then
            rt.sleep(opts.afterMs)
        end
        return true
    end

    function rt.key(keyName, opts)
        checkStop()
        opts = opts or {}
        if keyName == "back" and type(pressBackKey) == "function" then
            pressBackKey()
        elseif keyName == "home" and type(pressHomeKey) == "function" then
            pressHomeKey()
        elseif keyName == "recent" then
            if type(pressKey) == "function" then
                pressKey(187)
            elseif type(pressMenuKey) == "function" then
                pressMenuKey()
            end
        elseif keyName == "menu" and type(pressMenuKey) == "function" then
            pressMenuKey()
        end
        markProgress("key:" .. tostring(keyName))
        rt.trace("action", { kind = "key", key = tostring(keyName) })
        if opts.afterMs and opts.afterMs > 0 then
            rt.sleep(opts.afterMs)
        end
        return true
    end

    function rt.report(execStatus, opts)
        opts = opts or {}
        local reportUrl = _G.REPORT_URL
        if not reportUrl or reportUrl == "" or type(http) ~= "table" or type(http.request) ~= "function" then
            return 0
        end
        local ctx = _G.RPA_CTX or _G.ACTIVE_RPA_REPORT_CTX or {}
        local payload = {
            exec_status = tostring(execStatus or "RUNNING"),
            tips = tostring(opts.tips or ""),
            err_msg = tostring(opts.errMsg or ""),
            rpa_id = tostring(ctx.rpa_id or _G.RPA_ID or ""),
            rpa_ins_id = tostring(ctx.rpa_ins_id or ctx.rpa_instance_id or _G.RPA_INSTANCE_ID or ""),
            user_id = tostring(ctx.user_id or _G.USER_ID or ""),
            game_id = tostring(ctx.game_id or _G.GAME_ID or ""),
        }
        if opts.screenshot and type(screenshotToJpeg) == "function" then
            local ok, b64 = pcall(screenshotToJpeg, opts.quality or 75)
            if ok and type(b64) == "string" and #b64 > 0 then
                payload.screenshot = b64
            end
        end
        local body = (type(json) == "table" and type(json.encode) == "function")
            and json.encode(payload)
            or encodeFlatJson(payload)
        local headers = { ["Content-Type"] = "application/json" }
        if _G.AUTH_TOKEN and _G.AUTH_TOKEN ~= "" then
            headers["Authorization"] = "Bearer " .. tostring(_G.AUTH_TOKEN)
        end
        local ok, res = pcall(http.request, {
            method = "POST",
            url = reportUrl,
            headers = headers,
            body = body,
            timeout = tonumber(opts.timeoutMs) or 15000,
        })
        if ok and type(res) == "table" then
            return tonumber(res.status or res.code) or 0
        end
        return -1
    end

    local function exitWith(status, msg, opts)
        opts = opts or {}
        _G.SCRIPT_EXIT_REQUESTED = true
        _G.SCRIPT_EXIT_STATUS = status
        _G.SCRIPT_EXIT_ERR_MSG = tostring(msg or "")
        rt.trace("exit", { status = status, message = tostring(msg or "") })
        if not _G.SCHEDULER_REPORTS_FINAL_STATUS then
            rt.report(status, {
                tips = status == "SUCC_EXIT" and tostring(msg or "") or "",
                errMsg = status == "FAILED_EXIT" and tostring(msg or "") or "",
                screenshot = opts.screenshot == true,
            })
        end
        error("SCRIPT_EXIT")
    end

    function rt.succeed(msg, opts)
        exitWith("SUCC_EXIT", msg or "completed", opts)
    end

    function rt.fail(err, opts)
        opts = opts or {}
        if opts.screenshot == nil then opts.screenshot = true end
        exitWith("FAILED_EXIT", err or "failed", opts)
    end

    function rt.onInterrupt(fn)
        rt._interrupts[#rt._interrupts + 1] = fn
        return rt
    end

    function rt.state(name, fn)
        rt._states[name] = fn
        return rt
    end

    -- 16-point (4x4) quantized visual screen fingerprint for runtime stuck/oscillation detection.
    -- Covers top resource counters, middle 3D/modal area, and bottom drawer/action regions.
    -- Returns nil on flat/uniform frames (e.g. solid loading screens or synthetic dry-run mocks).
    local function sampleFrameFingerprint()
        if type(getColor) ~= "function" then return nil end
        local w, h = getDeviceSize()
        if w < 16 or h < 16 then return nil end
        local xs = { math.floor(w * 0.15), math.floor(w * 0.38), math.floor(w * 0.62), math.floor(w * 0.85) }
        local ys = { math.floor(h * 0.08), math.floor(h * 0.34), math.floor(h * 0.64), math.floor(h * 0.86) }
        local pts = {}
        local firstKey = nil
        local distinct = false
        for yi = 1, 4 do
            for xi = 1, 4 do
                local ok, c = pcall(getColor, xs[xi], ys[yi])
                if not ok or type(c) ~= "number" then return nil end
                local r = math.floor(math.floor(c / 65536) % 256 / 16)
                local g = math.floor(math.floor(c / 256) % 256 / 16)
                local b = math.floor((c % 256) / 16)
                local key = r * 256 + g * 16 + b
                pts[#pts + 1] = key
                if firstKey == nil then
                    firstKey = key
                elseif key ~= firstKey then
                    distinct = true
                end
            end
        end
        if not distinct then return nil end
        return pts
    end

    local function fingerprintsSimilar(a, b)
        if not a or not b or #a ~= #b then return false end
        local matched = 0
        for i = 1, #a do
            if a[i] == b[i] then
                matched = matched + 1
            end
        end
        return matched >= 13 -- >=81% identical tolerates snow/particles on 1-3 cells while sensing drawer/resource deltas
    end

    function rt.resetStagnation()
        rt._stagnantActions = 0
        rt._oscillationActions = 0
        rt._prevActionFp = nil
        rt._prevPrevActionFp = nil
    end

    -- Intentional non-action liveness signal (e.g. waiting on a verified construction/battle timer).
    -- Keeps idleRounds reset & updates GM_LAST_PROGRESS_AT without incrementing tap/hit count or triggering stagnation.
    function rt.heartbeat(reason)
        rt._idleRounds = 0
        rt._launchedAt = nil
        rt._heartbeatRound = rt._round
        _G.GM_LAST_PROGRESS_AT = os.time()
        _G.GM_LAST_PROGRESS_REASON = tostring(reason or "heartbeat")
        rt.trace("heartbeat", { reason = tostring(reason or "waiting") })
    end

    local function trackActionVisualProgress(fp)
        if not fp then return end
        local warnAt = tonumber(rt._cfg.stagnantWarnActions) or 4
        local failAt = tonumber(rt._cfg.maxStagnantActions) or 8
        if rt._prevActionFp and fingerprintsSimilar(fp, rt._prevActionFp) then
            rt._stagnantActions = rt._stagnantActions + 1
            rt._oscillationActions = 0
            if warnAt > 0 and rt._stagnantActions >= warnAt then
                rt.trace("screen_stagnant", {
                    kind = "ineffective_tap",
                    streak = rt._stagnantActions,
                    lastAction = tostring(_G.GM_LAST_PROGRESS_REASON or ""),
                })
            end
            if failAt > 0 and rt._stagnantActions >= failAt then
                rt.fail("Screen stagnant (ineffective_tap x" .. tostring(rt._stagnantActions) .. ", last=" .. tostring(_G.GM_LAST_PROGRESS_REASON or "") .. ") in state " .. tostring(rt._currentState))
            end
        elseif rt._prevPrevActionFp and fingerprintsSimilar(fp, rt._prevPrevActionFp) then
            rt._oscillationActions = rt._oscillationActions + 1
            rt._stagnantActions = 0
            if warnAt > 0 and rt._oscillationActions >= math.max(3, warnAt - 1) then
                rt.trace("screen_stagnant", {
                    kind = "oscillation",
                    streak = rt._oscillationActions,
                    lastAction = tostring(_G.GM_LAST_PROGRESS_REASON or ""),
                })
            end
            if failAt > 0 and rt._oscillationActions >= failAt then
                rt.fail("Screen stagnant (A-B oscillation x" .. tostring(rt._oscillationActions) .. ", last=" .. tostring(_G.GM_LAST_PROGRESS_REASON or "") .. ") in state " .. tostring(rt._currentState))
            end
            rt._prevPrevActionFp = rt._prevActionFp
            rt._prevActionFp = fp
        else
            rt._stagnantActions = 0
            rt._oscillationActions = 0
            rt._prevPrevActionFp = rt._prevActionFp
            rt._prevActionFp = fp
        end
    end

    function rt.run(entryState, opts)
        opts = opts or {}
        local maxRounds = opts.maxRounds ~= nil and tonumber(opts.maxRounds) or tonumber(rt._cfg.maxRounds) or 300
        local onMaxRounds = opts.onMaxRounds or rt._cfg.onMaxRounds or "fail"
        local maxIdle = tonumber(opts.maxIdleRounds) or rt._cfg.maxIdleRounds
        local tickDelay = tonumber(opts.tickDelayMs) or rt._cfg.tickDelayMs
        local autoLaunch = opts.autoLaunch
        if autoLaunch == nil then autoLaunch = rt._cfg.autoLaunch end
        rt._currentState = entryState
        rt._round = 0
        rt._idleRounds = 0
        rt._launchAttempts = 0
        rt._stagnantActions = 0
        rt._oscillationActions = 0
        rt._prevActionFp = nil
        rt._prevPrevActionFp = nil

        local ok, err = pcall(function()
            while maxRounds <= 0 or rt._round < maxRounds do
                checkStop()
                rt._round = rt._round + 1
                rt.trace("state_tick", { state = rt._currentState, idle = rt._idleRounds })

                if autoLaunch ~= false and not _G.GM_SKIP_APP_LAUNCH
                   and rt._cfg.app and rt._cfg.app ~= "" then
                    if not rt.ensureApp(rt._cfg.app) then
                        -- Waiting for target app to launch/foreground; do not consume idleRounds.
                        goto continue_loop
                    end
                end

                refreshScreen()

                if checkBlindScreen() then
                    releaseScreen()
                    rt.sleep(1000)
                else
                    local frameFp = sampleFrameFingerprint()
                    local hitsBefore = _G.GM_HIT_COUNT or 0
                    local interrupted = false
                    rt._inInterrupt = true
                    for i = 1, #rt._interrupts do
                        if rt._interrupts[i](rt) == true then
                            interrupted = true
                            break
                        end
                    end
                    rt._inInterrupt = false

                    if not interrupted then
                        local handler = rt._states[rt._currentState]
                        if not handler then
                            rt.fail("Undefined state: " .. tostring(rt._currentState))
                        end
                        local nextState = handler(rt)
                        local hitsAfter = _G.GM_HIT_COUNT or 0
                        if nextState and nextState ~= rt._currentState then
                            rt.trace("state_transition", { from = rt._currentState, to = nextState })
                            rt._currentState = nextState
                            rt._idleRounds = 0
                            rt._launchedAt = nil
                        elseif hitsAfter == hitsBefore and rt._heartbeatRound ~= rt._round then
                            local graceSec = tonumber(rt._cfg.postLaunchGraceSec) or 0
                            local inLaunchGrace = rt._launchedAt ~= nil
                                and graceSec > 0
                                and (os.time() - rt._launchedAt) < graceSec
                            if inLaunchGrace then
                                rt._round = math.max(0, rt._round - 1)
                            else
                                rt._launchedAt = nil
                                rt._idleRounds = rt._idleRounds + 1
                                if rt._idleRounds >= maxIdle then
                                    rt.fail("Exceeded maxIdleRounds (" .. tostring(maxIdle) .. ") in state " .. tostring(rt._currentState))
                                end
                            end
                        else
                            rt._launchedAt = nil
                        end
                    end
                    local totalHitsAfter = _G.GM_HIT_COUNT or 0
                    if interrupted or totalHitsAfter > hitsBefore then
                        trackActionVisualProgress(frameFp)
                    end
                    releaseScreen()
                    rt.sleep(tickDelay)
                end

                ::continue_loop::
            end
            if onMaxRounds == "succeed" then
                rt.succeed("completed_budget_rounds (" .. tostring(maxRounds) .. ")")
            else
                rt.fail("Exceeded maxRounds (" .. tostring(maxRounds) .. ")")
            end
        end)

        if not ok then
            local msg = tostring(err)
            if msg:find("SCRIPT_STOPPED", 1, true) then
                if _G.SCHEDULER_REPORTS_FINAL_STATUS then error(err) end
                return false, "SCRIPT_STOPPED"
            elseif msg:find("SCRIPT_EXIT", 1, true) then
                if _G.SCHEDULER_REPORTS_FINAL_STATUS then error(err) end
                return _G.SCRIPT_EXIT_STATUS == "SUCC_EXIT", _G.SCRIPT_EXIT_ERR_MSG
            else
                rt.trace("runtime_error", { error = msg })
                error(err)
            end
        end
        return true, ""
    end

    return rt
end


-- ==================== Agent Skill Script ====================
-- ==================== Bundled Local Lua Modules ====================

package.loaded["whiteout.common_anchors"] = nil
package.preload["whiteout.common_anchors"] = function(...)
-- whiteout/common_anchors.lua
-- Single source of truth for deterministically extracted & verified Whiteout Survival (com.gof.global)
-- visual anchors (1440x3200 lossless MediaProjection frames, 0% false positives, 9-zone attach).

local M = {}

M.POPUPS = {
    btn_skip = {
        mainColor = "0x143C83",
        offsets = "-98|21|0xF2F5F7,58|-14|0x8591B3,-59|0|0x4D6193,-20|28|0xBEC3D1,-98|-21|0x38528F",
        region = { 1130, 270, 1390, 388 },
        similarity = 86,
        tapOffset = { -20, 8 },
        attach = "top_right",
    },
    btn_skip_snow = {
        mainColor = "0x3A508E",
        offsets = "-78|-28|0xF2F4F7,78|-28|0x8D96B6,-59|14|0xBFC4D4,-39|-14|0x5F6D9D,59|21|0x3A508F",
        region = { 1130, 270, 1390, 388 },
        similarity = 86,
        tapOffset = { 0, -6 },
        attach = "top_right",
    },
    dialogue_next_arrow = {
        mainColor = "0x617BAA",
        offsets = "46|-36|0xFFFFFF,39|-7|0xAEB9D2,0|-50|0x8697BA,31|0|0xD4DBE7,23|-50|0x9BA8C6",
        region = { 1251, 3031, 1369, 3144 },
        similarity = 90,
        tapOffset = { 23, -24 },
        attach = "bottom_right",
    },
    btn_confirm_green = {
        mainColor = "0x27B757",
        offsets = "44|0|0xFEFEFE,-178|-52|0x25B756,-44|-26|0x0E1610,178|-52|0x26B756,-133|52|0x25B756,178|52|0x26B756",
        region = { 442, 2342, 998, 2543 },
        similarity = 90,
        tapOffset = { 0, -3 },
        attach = "center",
    },
    btn_confirm_blue = {
        mainColor = "0x4EA8FE",
        offsets = "-60|11|0x0E1419,60|43|0x2D6297,-30|43|0xFDFDFD,-121|75|0x4FA5FC,121|-11|0x4FA5FC,121|75|0x4FA5FC",
        region = { 460, 1850, 980, 2900 },
        similarity = 88,
        tapOffset = { 0, 32 },
        attach = "center",
    },
    btn_welcome_survivors_blue = {
        mainColor = "0x4EA6FD",
        offsets = "128|-35|0x111E2D,-128|-70|0xFEFEFE,-85|-70|0x356EAA,85|-12|0xB6B6B6,-171|11|0x4FA5FC,-85|-12|0x1E3E62",
        region = { 450, 2440, 990, 2630 },
        similarity = 88,
        tapOffset = { 0, -35 },
        attach = "center",
    },
    btn_diamond_instant_yellow = {
        mainColor = "0xFFB80E",
        offsets = "-106|-6|0x1C150C,105|-50|0xFDFDFD,-79|-50|0x767676,79|-6|0xA6770E,-53|-6|0x61450E,52|-19|0xB4B1AC",
        region = { 500, 1800, 940, 2100 },
        similarity = 88,
        tapOffset = { 2, 3 },
        attach = "center",
    },
    modal_close_x_mid = {
        mainColor = "0xC5DCFF",
        offsets = "-20|-20|0xBCD1F4,20|20|0xC5DCFF,0|-15|0x6088C3,0|15|0x7B9BC9,-5|0|0xC5DDFF",
        region = { 1180, 1180, 1360, 1380 },
        similarity = 90,
        tapOffset = { 0, 0 },
        attach = "center",
    },
    banner_chapter_reward = {
        mainColor = "0x358BBF",
        offsets = "160|-19|0xA0E0FE,-96|25|0x66AED9,64|-25|0x4798C8,-32|25|0x7ADDFF,-96|-25|0x59A7D4",
        region = { 511, 961, 919, 1079 },
        similarity = 85,
        tapOffset = { 37, 0 },
        attach = "center",
    },
    prompt_tap_to_exit = {
        mainColor = "0x222D40",
        offsets = "-149|11|0xD0D0CD,112|-24|0x7B7B7A,-75|-18|0x4A4A4A,37|-18|0xA2A2A1,75|5|0x626261",
        region = { 486, 2951, 954, 3064 },
        similarity = 88,
        tapOffset = { 0, 0 },
        attach = "bottom",
    },
    prompt_hero_continue_purple = {
        mainColor = "0x680081",
        offsets = "109|-19|0xB9BBBC,-109|12|0x895699,73|19|0x9A8BA4,146|19|0x6B0884,-146|-25|0x670081,-73|-25|0x680182",
        region = { 490, 3070, 950, 3190 },
        similarity = 86,
        tapOffset = { 0, 0 },
        attach = "bottom",
    },
    prompt_hero_continue_blue = {
        mainColor = "0x00489C",
        offsets = "142|24|0xADB1B8,-142|8|0x8B95AF,107|-16|0x4265A2,-71|-32|0x01489B,-71|32|0x00489C",
        region = { 496, 3056, 944, 3192 },
        similarity = 88,
        tapOffset = { 0, -4 },
        attach = "bottom",
    },
    banner_recruit_reward = {
        mainColor = "0x40A7DF",
        offsets = "75|28|0xA0E8FF,-30|14|0x6BC4F1,30|49|0x3794CC,45|0|0x55B3E5,-45|49|0x42A1D8,15|21|0x82E2FF",
        region = { 610, 820, 830, 950 },
        similarity = 88,
        tapOffset = { 15, 21 },
        attach = "center",
    },
    prompt_recruit_tap_exit = {
        mainColor = "0x67ACD5",
        offsets = "-153|6|0x11161B,153|-28|0x365971,76|-14|0xCECECD,-76|-28|0x666666,115|6|0x8F8F8F,-115|20|0x5692B6",
        region = { 480, 2650, 960, 2775 },
        similarity = 88,
        tapOffset = { 0, 2 },
        attach = "bottom",
    },
    popup_app_rating = {
        mainColor = "0x27B857",
        offsets = "-43|20|0xFEFEFE,171|49|0x26B756,-171|-29|0x25B756,43|-19|0xAEAFAE,-43|-19|0x15582A,43|39|0x7F8280",
        region = { 130, 2170, 650, 2320 },
        similarity = 88,
        tapOffset = { 330, 295 },
        attach = "center",
    },
}

M.NAV = {
    hud_world_btn = {
        mainColor = "0xF7A01C",
        offsets = "83|94|0x4A6B9F,100|-31|0xE0E6F0,-33|79|0x896A43,67|32|0xF0C78E,17|63|0x9FB7C8,17|-15|0xD68717",
        region = { 1192, 2942, 1433, 3173 },
        similarity = 88,
        tapOffset = { 31, 34 },
        attach = "bottom_right",
    },
    hud_temp_badge = {
        mainColor = "0xF3C674",
        offsets = "-62|30|0x4E6996,62|-5|0x92DAF8,-31|-5|0xBF9173,47|20|0x6A87BD,-62|5|0x85B4D6",
        region = { 626, 221, 814, 314 },
        similarity = 88,
        tapOffset = { 0, -8 },
        attach = "top",
    },
    hud_btn_explore = {
        mainColor = "0x4E6FA7",
        offsets = "51|-36|0xFFFFFF,-21|27|0xB4BED1,20|-18|0x7D92B7,41|27|0xE3E4EA,-31|-36|0x5278AE",
        region = { 58, 3002, 212, 3144 },
        similarity = 88,
        tapOffset = { 10, 12 },
        attach = "bottom_left",
    },
    hud_btn_hero = {
        mainColor = "0x5175AD",
        offsets = "45|-68|0xFFFFFF,36|40|0xB0B8C8,-27|-68|0x5175AD,45|-14|0x8F9FBD,27|-41|0xD4DBE3,-9|27|0x45608C",
        region = { 296, 3004, 432, 3192 },
        similarity = 90,
        tapOffset = { 15, -27 },
        attach = "bottom_left",
    },
    hud_btn_mail = {
        mainColor = "0x587FBC",
        offsets = "37|-36|0xFEFEFE,-37|18|0xB7C3DB,-37|-36|0xD2D8E9,19|0|0x899FCA,37|36|0x587FBC",
        region = { 1248, 2676, 1392, 2816 },
        similarity = 88,
        tapOffset = { 2, 0 },
        attach = "bottom_right",
    },
    hud_city_btn = {
        mainColor = "0xE28A40",
        offsets = "-57|100|0xF1F1F1,43|86|0x443B4F,-57|29|0xA14F31,-28|71|0x7984A1,-57|-14|0xDBAE9E,29|43|0x6E352D",
        region = { 1209, 2949, 1401, 3141 },
        similarity = 88,
        tapOffset = { -14, 58 },
        attach = "bottom_right",
    },
    btn_top_left_back_arrow = {
        mainColor = "0xB6EBFF",
        offsets = "-38|-25|0xCCFFFF,22|-25|0xE5FFFF,-31|3|0xCCFFFF,-8|-25|0xCCFFFF,22|0|0xCBFFFF",
        region = { 32, 172, 156, 252 },
        similarity = 88,
        tapOffset = { -14, -11 },
        attach = "top_left",
    },
    btn_panel_back = {
        mainColor = "0x4EA5FD",
        offsets = "-28|-42|0x0D0E10,83|-49|0xFBFBFB,-83|-28|0x676767,28|-42|0xBEBEBE,0|-49|0x336AA3,110|7|0x4FA5FC",
        region = { 1040, 1595, 1390, 1715 },
        similarity = 88,
        tapOffset = { 0, -21 },
        attach = "right",
    },
    chapter_dialog_close = {
        mainColor = "0x779AD1",
        offsets = "-18|-45|0xF3F7FB,-27|9|0x9CC6F4,27|-45|0x5E7DB6,36|27|0x7090C9,27|9|0x89AEDC",
        region = { 1311, 581, 1439, 709 },
        similarity = 90,
        tapOffset = { 0, -9 },
        attach = "center",
    },
    modal_close_x_upper = {
        mainColor = "0x648DCE",
        offsets = "-42|-20|0xC8DDFF,-16|-20|0x9DB8DF,-32|20|0x7596C6,-26|-10|0xB0C9EE,0|20|0x91ABD5",
        region = { 1192, 912, 1332, 1048 },
        similarity = 88,
        tapOffset = { -21, 0 },
        attach = "center",
    },
    modal_shortage_close_x = {
        mainColor = "0x6791CC",
        offsets = "-21|-42|0xC6DCFF,-14|-21|0x9DB8DD,27|-42|0x5E85C1,0|-35|0x85A4D1,27|-14|0x6189C6",
        region = { 1275, 1085, 1390, 1205 },
        similarity = 88,
        tapOffset = { -1, -14 },
        attach = "center",
    },
    building_tab_furniture_inactive = {
        mainColor = "0x44679B",
        offsets = "28|-19|0xB9D5EF,-43|-10|0x7B99BF,57|37|0x406398,43|9|0x9CB8D6,-14|-19|0x5E7DAA",
        region = { 294, 2999, 486, 3136 },
        similarity = 90,
        tapOffset = { 0, 0 },
        attach = "bottom_left",
    },
    building_tab_furniture_active = {
        mainColor = "0x5F84BC",
        offsets = "-71|47|0xD5E8FC,-57|0|0xA4BCE1,-28|-19|0x7999C8,29|19|0x8FAAD3,43|-28|0xC9DDFB",
        region = { 294, 2999, 486, 3136 },
        similarity = 90,
        tapOffset = { -14, 10 },
        attach = "bottom_left",
    },
}

M.GUIDE = {
    tutorial_hand_dl = {
        mainColor = "0x91684C",
        offsets = "40|-84|0xDAD4C9,-44|-106|0x000000,-66|-34|0xB69D8B,40|50|0x684836,-26|-84|0xA7866C,-66|50|0xBBA99B",
        region = { 0, 140, 1440, 3160 },
        similarity = 86,
        tapOffset = { -126, 174 },
        attach = "auto",
    },
    tutorial_hand_dr = {
        mainColor = "0x8B6144",
        offsets = "-13|-67|0xDBD5CB,-44|-121|0x000000,59|-100|0x08090B,-75|75|0x000000,64|-50|0xB19580,64|67|0xC2B2A6",
        region = { 0, 140, 1440, 3160 },
        similarity = 86,
        tapOffset = { 150, 180 },
        attach = "auto",
    },
    quest_scroll_icon = {
        mainColor = "0xDCBEA0",
        offsets = "16|32|0x856C54,-26|37|0xD4E7E4,-26|11|0xF7E1C8,11|37|0xA89B8A,-10|21|0xDDD1BE",
        region = { 30, 2650, 150, 2955 },
        similarity = 85,
        tapOffset = { 185, 34 },
        attach = "bottom_left",
    },
    quest_tracker_banner = {
        mainColor = "0x5A94F7",
        offsets = "-89|44|0xACFBFE,-89|-44|0x87D2FB,89|-44|0x5992F6,89|44|0xB0D7FB,-44|-44|0x66A3F8",
        region = { 350, 2630, 610, 2960 },
        similarity = 90,
        tapOffset = { -180, 3 },
        attach = "bottom_left",
    },
    chapter_header_title = {
        mainColor = "0x6988BC",
        offsets = "120|-31|0xFFFFFF,-120|16|0x314364,60|23|0x546D99,-120|-31|0xB5B7BB,-60|-8|0x496089",
        region = { 561, 586, 879, 704 },
        similarity = 90,
        tapOffset = { 0, 0 },
        attach = "center",
    },
    btn_claim_green = {
        mainColor = "0x25B756",
        offsets = "-50|-43|0xFBFBFB,49|-21|0x112C18,24|-53|0xA5A5A5,24|-21|0x6A6A6A,-99|11|0x26B757,98|-75|0x26B756",
        region = { 980, 1250, 1380, 2550 },
        similarity = 88,
        tapOffset = { 2, -32 },
        attach = "right",
    },
    btn_claim_all_green = {
        mainColor = "0x27B756",
        offsets = "68|7|0xFEFEFE,-34|46|0x0D1D11,34|7|0xB4B4B4,85|38|0x424843,85|0|0x808781",
        region = { 1000, 2320, 1280, 2490 },
        similarity = 88,
        tapOffset = { 37, 20 },
        attach = "right",
    },
    btn_goto_blue = {
        mainColor = "0x056EDF",
        offsets = "27|-39|0xFEFEFE,-109|-104|0x4B9EF3,-28|-78|0x353A41,-109|0|0x056EDF,108|-104|0x4B9FF3,108|0|0x056EDF",
        region = { 980, 1250, 1400, 2300 },
        similarity = 88,
        tapOffset = { -1, -53 },
        attach = "right",
    },
    btn_build_bottom = {
        mainColor = "0xCE8F21",
        offsets = "-40|-44|0x4FA5FC,0|-37|0xFEF1D1,-32|-37|0x313E44,16|-7|0x7C5612,16|-37|0x43729D",
        region = { 490, 3010, 720, 3175 },
        similarity = 86,
        tapOffset = { 122, -46 },
        attach = "bottom",
    },
    btn_upgrade_bottom = {
        mainColor = "0x4DA1F7",
        offsets = "-39|19|0x0F1319,39|19|0xFEFEFE,-20|38|0x285584,20|-7|0xB8B9BB,78|-7|0x4EA5FD,-78|-7|0x4FA5FC",
        region = { 560, 2960, 880, 3100 },
        similarity = 88,
        tapOffset = { 0, 56 },
        attach = "bottom",
    },
    btn_instant_finish_diamond_bottom = {
        mainColor = "0xFAB50E",
        offsets = "92|-25|0x3A290D,-185|-50|0xFFB80E,-92|-6|0x858382,46|-13|0xFBFBFB,185|-50|0xFFB80F,0|-44|0xAB7C0E",
        region = { 436, 2966, 1004, 3084 },
        similarity = 88,
        tapOffset = { 0, 5 },
        attach = "bottom",
    },
    icon_upgrade_cancel_red = {
        mainColor = "0xFF6600",
        offsets = "-14|-21|0xFFFFFF,28|14|0x7C8199,-28|14|0x752B23,28|-35|0xFF9961,-28|-42|0xFE2408,7|-28|0xA91E02",
        region = { 1250, 1950, 1390, 2600 },
        similarity = 88,
        tapOffset = { 0, -14 },
        attach = "right",
    },
    btn_building_header_upgrade = {
        mainColor = "0x4FA6FC",
        offsets = "0|8|0x111D2B,50|38|0x2D6094,25|23|0xFCFCFC,-102|53|0x4EA4FC,101|-7|0x4FA5FC,-77|-7|0x4FA5FC",
        region = { 1040, 1640, 1400, 1780 },
        similarity = 88,
        tapOffset = { -1, 23 },
        attach = "right",
    },
    btn_furniture_upgrade_blue = {
        mainColor = "0x4EA8FD",
        offsets = "38|30|0x0D0F12,-39|30|0xFEFEFE,19|-15|0x2A5684,19|8|0xA3A3A4,-20|-15|0x3F86CF,-77|-22|0x4FA5FC",
        region = { 1040, 1850, 1400, 2020 },
        similarity = 88,
        tapOffset = { 0, 49 },
        attach = "right",
    },
    btn_furniture_build_blue = {
        mainColor = "0x4FA5FC",
        offsets = "19|8|0x11151C,-39|45|0xFDFDFD,38|30|0x787878,-20|0|0x3A7BBE,38|0|0x214164,-77|-7|0x4FA5FC",
        region = { 1040, 1850, 1400, 2020 },
        similarity = 88,
        tapOffset = { 0, 64 },
        attach = "right",
    },
    btn_furniture_action_blue = {
        mainColor = "0x65A3F6",
        offsets = "32|-7|0x181818,-10|-29|0xC17D47,-32|-7|0xEFE097,32|-36|0x3C6295,-42|-15|0x804425",
        region = { 1070, 1950, 1225, 2075 },
        similarity = 88,
        tapOffset = { 62, -50 },
        attach = "right",
    },
    btn_furniture_next_blue = {
        mainColor = "0x4EA5FD",
        offsets = "80|-12|0x2D3A4C,-53|-25|0xFCFCFC,53|-25|0x7F7F7F,-27|-12|0x3877B9,-107|36|0x4FA5FC,-107|-61|0x4FA5FC",
        region = { 1050, 1880, 1390, 2055 },
        similarity = 88,
        tapOffset = { 0, -10 },
        attach = "right",
    },
    btn_survivor_assigned_minus = {
        mainColor = "0xFF6600",
        offsets = "-53|75|0x7B7187,-13|25|0xFEFEFE,13|37|0x000000,53|75|0xB5210C,53|-25|0xFFB597",
        region = { 371, 2676, 569, 2864 },
        similarity = 90,
        tapOffset = { 0, 0 },
        attach = "bottom",
    },
    modal_survivor_arrival_goto = {
        mainColor = "0xC6851A",
        offsets = "-85|-96|0xFAFBFD,-102|16|0x4B6FAB,34|-64|0x1F2B3E,-34|-64|0xABB8CE,-17|32|0x81432E,-85|-16|0x5A85EF",
        region = { 110, 1420, 340, 1640 },
        similarity = 88,
        tapOffset = { 911, -32 },
        attach = "center",
    },
}

M.DAILY = {
    mail_screen_header = {
        mainColor = "0x00315E",
        offsets = "-54|-31|0xFFFFFF,27|-24|0x969696,54|-12|0xCCCCCD,-41|13|0x494E57,0|-24|0x28384B",
        region = { 164, 162, 356, 270 },
        similarity = 88,
        tapOffset = { 0, -12 },
        attach = "top_left",
    },
    btn_mail_claim_all = {
        mainColor = "0x488EDD",
        offsets = "-48|40|0xFFFFFF,0|49|0x3468A1,-39|10|0xC0CFDF,-48|20|0x85A0C1,-67|-19|0x4791DF",
        region = { 820, 3036, 974, 3192 },
        similarity = 88,
        tapOffset = { 134, 21 },
        attach = "bottom_right",
    },
    mail_gift_icon = {
        mainColor = "0xFDEC3C",
        offsets = "45|49|0xB430B7,-9|49|0xCA6E57,9|20|0xFFB6D0,27|-9|0x8A3B27,-18|-9|0xFD8A34",
        region = { 1244, 560, 1390, 2600 },
        similarity = 88,
        tapOffset = { 7, 21 },
        attach = "right",
    },
    mail_empty_text = {
        mainColor = "0x17599D",
        offsets = "-100|-36|0x7EA5E1,100|-36|0x668BC2,-25|-63|0x0D457D,50|-18|0x193658,-75|-9|0x4B6996",
        region = { 556, 1626, 884, 1774 },
        similarity = 88,
        tapOffset = { 0, -27 },
        attach = "center",
    },
    hud_btn_7day_checkin = {
        mainColor = "0xE8955B",
        offsets = "-25|-72|0x5CCBE8,17|-36|0x1F1C20,26|-72|0x368BBA,-25|-36|0x7E534C,9|-18|0xF8D7BF",
        region = { 1250, 372, 1392, 518 },
        similarity = 88,
        tapOffset = { -4, -31 },
        attach = "top_right",
    },
    checkin_7day_banner = {
        mainColor = "0xFBC72E",
        offsets = "155|-112|0x2194D6,124|16|0x0D0E10,-93|-96|0xF1F1F1,31|-112|0xACACAC,-93|-16|0xA88520",
        region = { 216, 1016, 614, 1244 },
        similarity = 88,
        tapOffset = { 976, -89 },
        attach = "center",
    },
    btn_7day_claim_green = {
        mainColor = "0x26B857",
        offsets = "-41|-66|0xFEFEFE,164|-88|0x25B756,41|-33|0x111E14,-164|0|0x25B756,-41|-22|0x818481",
        region = { 466, 2430, 974, 2600 },
        similarity = 88,
        tapOffset = { 0, -44 },
        attach = "bottom",
    },
    hud_btn_alliance = {
        mainColor = "0x4D70A7",
        offsets = "-51|-49|0xFFFFFF,-10|10|0x9AA9C4,31|-39|0xD7DBE5,-51|29|0x5276AF,31|29|0x5276AF",
        region = { 992, 2999, 1138, 3141 },
        similarity = 88,
        tapOffset = { -10, 5 },
        attach = "bottom_right",
    },
    alliance_join_screen_marker = {
        mainColor = "0x4572A4",
        offsets = "134|-31|0xE1F0F3,54|-16|0xA1B7CC,-53|-8|0x7191B5,134|15|0xB6C9D9,27|15|0x6387AF",
        region = { 554, 334, 886, 451 },
        similarity = 88,
        tapOffset = { 27, -1 },
        attach = "top",
    },
    hud_btn_missions = {
        mainColor = "0xBF5708",
        offsets = "76|0|0xF7F3CD,76|67|0x4070AA,9|42|0xDDA06D,0|67|0xAAC3E9,76|17|0x55403A",
        region = { 16, 2696, 154, 2821 },
        similarity = 88,
        tapOffset = { 38, 25 },
        attach = "bottom_left",
    },
    missions_header_daily = {
        mainColor = "0x6288C1",
        offsets = "107|-18|0xFFFFFF,-107|17|0x1D3250,53|-26|0x405D88,-53|-35|0xE5E6E7,53|25|0x4D6D9D",
        region = { 554, 579, 886, 706 },
        similarity = 88,
        tapOffset = { 0, -1 },
        attach = "center",
    },
    missions_tab_daily_active = {
        mainColor = "0x5F84BC",
        offsets = "136|-56|0xC8DBFC,55|-40|0x91ACD8,-81|-56|0xC7DBFB,109|-16|0xAEC5E7,-81|8|0xD5E7FC",
        region = { 1009, 2589, 1346, 2711 },
        similarity = 88,
        tapOffset = { 30, -24 },
        attach = "bottom_right",
    },
    missions_tab_daily_inactive = {
        mainColor = "0x3F6398",
        offsets = "-82|32|0xBDD7F0,81|32|0x708EB8,27|32|0x8BA6C8,-28|32|0x5373A2,108|24|0xA0BCD9",
        region = { 1009, 2589, 1346, 2711 },
        similarity = 88,
        tapOffset = { 2, 24 },
        attach = "bottom_right",
    },
    btn_mission_claim_green = {
        mainColor = "0x25B756",
        offsets = "-50|26|0xE3E3E3,49|35|0x102C18,-25|60|0x6C6E6C,24|43|0xA6A6A6,0|26|0x197A39",
        region = { 1015, 1380, 1365, 2500 },
        similarity = 88,
        tapOffset = { -1, 34 },
        attach = "right",
    },
    hud_btn_vip = {
        mainColor = "0x6288C1",
        offsets = "-35|12|0x495360,-28|-23|0xA3A7AC,-56|-17|0x516C92,-56|6|0x838890,-14|23|0x446088",
        region = { 848, 226, 952, 318 },
        similarity = 88,
        tapOffset = { 32, 0 },
        attach = "top",
    },
    vip_screen_header = {
        mainColor = "0x00325E",
        offsets = "49|-21|0xFFFFFF,0|-21|0x9B9B9C,-36|-7|0x5B6069,-12|14|0xC4C4C5,37|7|0x232931",
        region = { 161, 161, 324, 269 },
        similarity = 88,
        tapOffset = { 10, -7 },
        attach = "top_left",
    },
    btn_vip_daily_points_red = {
        mainColor = "0xFF1E1F",
        offsets = "-58|-14|0x1784C3,-39|42|0xFBF0D9,-9|42|0xDC9D35,-29|14|0x783D03,-29|-7|0xFFD467",
        region = { 1226, 596, 1362, 704 },
        similarity = 88,
        tapOffset = { -68, 59 },
        attach = "top_right",
    },
}

M.EXPLORATION = {
    explore_hub_header = {
        mainColor = "0x164672",
        offsets = "-68|-25|0xFFFFFF,13|-44|0x9DA1A6,-28|-13|0x6E7179,40|-31|0x111A26,-68|-37|0xCECECF",
        region = { 164, 162, 356, 270 },
        similarity = 88,
        tapOffset = { -14, -25 },
        attach = "top_left",
    },
    explore_idle_chest = {
        mainColor = "0x26B757",
        offsets = "70|-16|0xFEFEFE,42|0|0x0E110E,42|-24|0xA3A8A4,56|16|0x424843,14|-24|0x1D8A42",
        region = { 1084, 2300, 1288, 2436 },
        similarity = 88,
        tapOffset = { 13, 0 },
        attach = "bottom_right",
    },
    btn_explore_claim_chest = {
        mainColor = "0x26B857",
        offsets = "44|-47|0xFEFEFE,-178|-81|0x25B756,178|11|0x26B857,-44|-70|0x7F8781,0|-70|0x10401D",
        region = { 446, 2151, 994, 2329 },
        similarity = 88,
        tapOffset = { 0, -35 },
        attach = "center",
    },
    btn_explore_battle = {
        mainColor = "0x4CA2F7",
        offsets = "-44|-44|0x0D1013,178|-77|0x4FA5FC,44|-44|0xFEFEFE,-178|11|0x4FA5FC,44|0|0x25507A",
        region = { 446, 2904, 994, 3076 },
        similarity = 88,
        tapOffset = { 0, -33 },
        attach = "bottom",
    },
    btn_explore_quick_deploy = {
        mainColor = "0x4999EB",
        offsets = "96|23|0x111E2E,-192|-46|0x4FA5FC,-96|0|0xFEFEFE,192|-46|0x4FA5FC,48|23|0xB5B6B7",
        region = { 91, 2948, 679, 3126 },
        similarity = 88,
        tapOffset = { 0, 0 },
        attach = "bottom_left",
    },
    btn_explore_fight_start = {
        mainColor = "0x27B656",
        offsets = "-48|46|0xF7F7F7,192|69|0x26B756,48|58|0x0E2615,-192|-23|0x26B757,144|-23|0x25B756",
        region = { 761, 2948, 1349, 3126 },
        similarity = 88,
        tapOffset = { 0, 23 },
        attach = "bottom_right",
    },
    btn_explore_next_stage = {
        mainColor = "0x4FA5FC",
        offsets = "121|12|0x101010,-82|35|0xFEFEFE,40|58|0x2D5E92,162|35|0xB8BBBF,-163|-11|0x4EA5FD",
        region = { 766, 2326, 1269, 2504 },
        similarity = 88,
        tapOffset = { 2, 35 },
        attach = "center",
    },
    explore_skill_tutorial_tip = {
        mainColor = "0x16517B",
        offsets = "-302|-32|0xD5F0FF,182|-16|0x597C99,-181|16|0xBDD8E8,-241|-8|0x8EAAC0,61|0|0x6D96B3,121|-16|0x19527B",
        region = { 360, 2540, 1080, 2670 },
        similarity = 88,
        tapOffset = { -60, 335 },
        attach = "bottom",
    },
    btn_explore_return_city = {
        mainColor = "0x4A9FF6",
        offsets = "129|33|0x162A40,-130|22|0xD9DADC,86|-34|0x346EAA,172|-45|0x4FA5FC,43|-23|0xA4A4A4,-87|-45|0x4FA5FC",
        region = { 120, 2330, 645, 2495 },
        similarity = 88,
        tapOffset = { -1, 2 },
        attach = "center",
    },
}

M.HERO = {
    hero_list_header = {
        mainColor = "0x003563",
        offsets = "100|31|0xFFFFFF,-100|-7|0xBABABB,-50|37|0x63676E,50|18|0x07203A,-25|-13|0x424449",
        region = { 164, 162, 486, 270 },
        similarity = 88,
        tapOffset = { 0, 12 },
        attach = "top_left",
    },
    btn_hero_recruit_entry = {
        mainColor = "0x4FA5FC",
        offsets = "98|66|0x142336,-196|77|0x4FA5FC,-98|44|0xFEFEFE,-49|0|0x2D6095,196|-11|0x4FA5FC",
        region = { 416, 2974, 1012, 3144 },
        similarity = 88,
        tapOffset = { 6, 32 },
        attach = "bottom",
    },
    hero_list_red_dot = {
        mainColor = "0xFF1E1F",
        offsets = "11|-11|0x17447B,-12|-11|0x842E4E,-12|11|0xCE333C,11|7|0xD6170E",
        region = { 300, 340, 1410, 2200 },
        similarity = 88,
        tapOffset = { -161, 253 },
        attach = "top",
    },
    hero_recruit_screen_marker = {
        mainColor = "0x1671CF",
        offsets = "132|-36|0xFFFFFF,-132|9|0x5FB0FD,66|-9|0xADD3FE,-66|36|0x679DE0,-66|-36|0x116ECD",
        region = { 42, 1834, 458, 1980 },
        similarity = 88,
        tapOffset = { 0, -7 },
        attach = "left",
    },
    btn_recruit_free_green = {
        mainColor = "0x26B757",
        offsets = "40|44|0xFFFFFF,-61|-45|0xB2D794,80|-45|0x09792A,-81|44|0x25B756,40|-23|0x6B865A,0|-45|0xD9FAB4",
        region = { 220, 2220, 560, 3140 },
        similarity = 88,
        tapOffset = { -3, -1 },
        attach = "bottom_left",
    },
    hero_detail_tab_attr = {
        mainColor = "0x4572A4",
        offsets = "-78|-36|0xE0F0F3,59|18|0x93B0CA,-39|18|0x7797B9,39|-18|0xB1C5D5,20|18|0x6689B0",
        region = { 236, 3036, 504, 3184 },
        similarity = 88,
        tapOffset = { 0, 0 },
        attach = "bottom_left",
    },
    hero_detail_next_arrow = {
        mainColor = "0x5CAFF2",
        offsets = "-48|-8|0x3C6A8E,-16|-40|0xBCEEF2,16|-40|0x5886AF,-48|-32|0x5099D2,0|-8|0x8CCEF2",
        region = { 1276, 1996, 1404, 2126 },
        similarity = 88,
        tapOffset = { -16, -9 },
        attach = "right",
    },
    btn_hero_levelup_blue = {
        mainColor = "0x4FA5FC",
        offsets = "-103|28|0x162A40,137|-28|0x74B8FD,-138|-21|0x396EA4,-69|-14|0xF8F8F8,68|28|0x4FA5FC,-69|28|0xA0A2A4",
        region = { 615, 2755, 1050, 2885 },
        similarity = 88,
        tapOffset = { -113, 40 },
        attach = "bottom",
    },
    hero_levelup_red_dot = {
        mainColor = "0xFF1E1F",
        offsets = "-15|-4|0x84CAEB,-11|-7|0x0E3B85,-15|14|0xA05D84,12|14|0xD1170C,-7|-7|0x8C284C",
        region = { 975, 2748, 1052, 2826 },
        similarity = 88,
        tapOffset = { -295, 73 },
        attach = "bottom",
    },
}

function M.merge(...)
    local out = {}
    local n = select("#", ...)
    for i = 1, n do
        local tbl = select(i, ...)
        if type(tbl) == "table" then
            for k, v in pairs(tbl) do
                out[k] = v
            end
        end
    end
    return out
end

M.ALL = M.merge(M.POPUPS, M.NAV, M.DAILY, M.GUIDE, M.EXPLORATION, M.HERO)

return M
end

package.loaded["whiteout.common_nav"] = nil
package.preload["whiteout.common_nav"] = function(...)
-- whiteout/common_nav.lua
-- Shared random-account self-orientation, anti-stuck tracking, zero-diamond global interrupts,
-- and universal back/dismiss navigation for all Whiteout Survival (com.gof.global) functional skills.

local M = {}

function M.createTracker(opts)
    opts = opts or {}
    local tracker = {
        lastName = "",
        lastX = -1,
        lastY = -1,
        streak = 0,
        noActionRounds = 0,
        dialogueStreak = 0,
        waitTicks = 0,
        orientAttempts = 0,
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

-- Install lightweight fixed-zone global interrupts shared by every functional skill.
-- Strictly zero-diamond-spend: automatically closes diamond instant-finish confirmation modals.
function M.installGlobalInterrupts(rt, tracker, opts)
    opts = opts or {}
    local delay = tracker.actionDelayMs

    rt.onInterrupt(function(r)
        if r.tapAnchor("btn_skip", { afterMs = delay })
            or r.tapAnchor("btn_skip_snow", { afterMs = delay }) then
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if r.exists("dialogue_next_arrow", { quiet = true }) then
            if tracker.dialogueStreak < 2 then
                tracker.dialogueStreak = tracker.dialogueStreak + 1
                if r.tapAnchor("dialogue_next_arrow", { quiet = true, afterMs = math.floor(delay * 0.7) }) then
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
        local inCheckin = opts.anchors and opts.anchors.checkin_7day_banner
            and r.exists("checkin_7day_banner", { quiet = true })
        if not inCheckin and r.tapAnchor("btn_confirm_green", { afterMs = delay }) then
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if r.tapAnchor("btn_confirm_blue", { afterMs = delay }) then
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if r.tapAnchor("btn_welcome_survivors_blue", { afterMs = delay + 250 }) then
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if r.exists("btn_diamond_instant_yellow", { quiet = true }) then
            if r.tapAnchor("modal_close_x_mid", { quiet = true, afterMs = delay }) then
                r.trace("recovery", { reason = "dismiss_diamond_confirm_modal" })
                tracker.resetStreak()
                tracker.noActionRounds = 0
                tracker.dialogueStreak = 0
                return true
            end
        end
        if r.tapAnchor("banner_chapter_reward", { afterMs = delay + 250 }) then
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if r.tapAnchor("prompt_tap_to_exit", { afterMs = delay + 250 }) then
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if r.tapAnchor("prompt_hero_continue_purple", { afterMs = delay + 350 })
            or r.tapAnchor("prompt_hero_continue_blue", { afterMs = delay + 350 }) then
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if r.tapAnchor("prompt_recruit_tap_exit", { afterMs = delay + 350 })
            or r.tapAnchor("banner_recruit_reward", { afterMs = delay + 350 }) then
            tracker.resetStreak()
            tracker.noActionRounds = 0
            tracker.dialogueStreak = 0
            return true
        end
        if r.tapAnchor("popup_app_rating", { afterMs = delay + 250 }) then
            r.trace("recovery", { reason = "dismiss_app_rating_popup" })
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

-- Returns true when the clean City HUD is visible (not covered by World Map, a building drawer, or modal).
function M.isInCity(r, anchors)
    -- On World Map (Lv.5+), Exploration/Hero bottom buttons remain visible while bottom-right shows `城镇` (hud_city_btn).
    if anchors and anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }) then
        return false
    end
    local bottomHud = r.exists("hud_world_btn", { quiet = true })
        or (anchors and anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true }))
        or (anchors and anchors.hud_btn_hero and r.exists("hud_btn_hero", { quiet = true }))
    if not bottomHud then
        return false
    end
    if r.exists("building_tab_furniture_inactive", { quiet = true })
        or r.exists("building_tab_furniture_active", { quiet = true })
        or r.exists("btn_panel_back", { quiet = true }) then
        return false
    end
    return true
end

-- Universal safe escape cascade from modals, building drawers, hero/exploration sub-screens, or World Map.
function M.tryBackOrClose(r, tracker, opts)
    opts = opts or {}
    local delay = tracker.actionDelayMs
    local anchors = opts.anchors

    if r.tapAnchor("btn_panel_back", { quiet = true, afterMs = delay }) then
        r.trace("recovery", { reason = "exit_building_panel", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if r.tapAnchor("chapter_dialog_close", { quiet = true, afterMs = delay }) then
        r.trace("recovery", { reason = "close_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if r.tapAnchor("modal_close_x_upper", { quiet = true, afterMs = delay }) then
        r.trace("recovery", { reason = "close_upper_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if r.tapAnchor("modal_close_x_mid", { quiet = true, afterMs = delay }) then
        r.trace("recovery", { reason = "close_mid_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if r.tapAnchor("modal_shortage_close_x", { quiet = true, afterMs = delay }) then
        r.trace("recovery", { reason = "close_shortage_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if anchors and anchors.checkin_7day_banner
        and r.tapAnchor("checkin_7day_banner", { quiet = true, afterMs = delay }) then
        r.trace("recovery", { reason = "close_7day_checkin_modal", streak = tracker.streak, noAction = tracker.noActionRounds })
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
    if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 250 }) then
        r.trace("recovery", { reason = "exit_subscreen_back_arrow", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    local worldExit = opts.worldExitAnchor or "hud_city_btn"
    if worldExit and anchors and anchors[worldExit] and r.tapAnchor(worldExit, { quiet = true, afterMs = delay + 1200 }) then
        r.trace("recovery", { reason = "return_from_world_map", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        return true
    end
    if r.exists("building_tab_furniture_inactive", { quiet = true })
        or r.exists("building_tab_furniture_active", { quiet = true }) then
        r.trace("recovery", { reason = "exit_building_drawer_idle", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        r.tap(1150, 1350, {
            attach = "center",
            label = "exit_building_drawer",
            afterMs = delay,
        })
        return true
    end
    -- Simple building drawer (e.g. Furnace Lv.4) covers bottom HUD while top temp badge remains bright
    if r.exists("hud_temp_badge", { quiet = true }) and not M.isInCity(r, anchors) then
        r.trace("recovery", { reason = "dismiss_simple_building_drawer", streak = tracker.streak, noAction = tracker.noActionRounds })
        tracker.resetStreak()
        tracker.noActionRounds = 0
        r.tap(720, 1100, {
            attach = "center",
            label = "dismiss_building_drawer",
            afterMs = delay,
        })
        return true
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
            if (anchors.tutorial_hand_dl and r.exists("tutorial_hand_dl", { quiet = true }))
                or (anchors.tutorial_hand_dr and r.exists("tutorial_hand_dr", { quiet = true }))
                or (anchors.chapter_header_title and r.exists("chapter_header_title", { quiet = true }))
                or (anchors.btn_build_bottom and r.exists("btn_build_bottom", { quiet = true }))
                or (anchors.btn_upgrade_bottom and r.exists("btn_upgrade_bottom", { quiet = true })) then
                tracker.orientAttempts = 0
                tracker.resetStreak()
                r.trace("orient_ready", { mode = "guide_signal", target = nextState })
                return nextState
            end
        end

        if M.isInCity(r, anchors) then
            tracker.orientAttempts = 0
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
end

package.loaded["whiteout.mod_hero"] = nil
package.preload["whiteout.mod_hero"] = function(...)
-- whiteout/mod_hero.lua
-- Reusable Hero Hall module:
--   1. M.tryFreeRecruit / M.tryLevelUpRedDot: atomic helpers for whiteout-auto-guide
--   2. M.registerFlow: full standalone / composable Hero flow
--      (City HUD -> Hero List -> Free Recruit ONLY -> Optional Red-Dot Level-Up -> Return to City).
-- Strictly ZERO diamond / key spending: only taps green Free recruit button.

local nav = require("whiteout.common_nav")

local M = {}

-- Attempts a single free hero recruitment tap (green Free button ONLY; never taps key/diamond yellow button).
function M.tryFreeRecruit(r, tracker, anchors)
    local px, py, m = r.find("btn_recruit_free_green", { quiet = true })
    if px then
        if not (tracker.isSameSpot("btn_recruit_free_green", px, py) and tracker.streak >= 2) then
            tracker.tapMatch(r, anchors, "btn_recruit_free_green", px, py, m, tracker.actionDelayMs + 1200)
            return true
        end
    end
    return false
end

-- Attempts a single hero level-up tap ONLY when red-dot proves XP is sufficient & below level cap.
function M.tryLevelUpRedDot(r, tracker, anchors)
    if r.exists("hero_levelup_red_dot", { quiet = true }) then
        local px, py, m = r.find("btn_hero_levelup_blue", { quiet = true })
        if px then
            if not (tracker.isSameSpot("btn_hero_levelup_blue", px, py) and tracker.streak >= 8) then
                r.resetStagnation()
                tracker.tapMatch(r, anchors, "btn_hero_levelup_blue", px, py, m, tracker.actionDelayMs)
                return true
            end
        end
    end
    return false
end

-- Registers a full reusable Hero Hall FSM:
--   <prefix>_enter -> <prefix>_list -> <prefix>_recruit -> (<prefix>_detail) -> <prefix>_exit
-- When opts.recruitOnly == true (used by whiteout-daily), runs free recruit only and exits to City.
function M.registerFlow(rt, tracker, anchors, opts)
    opts = opts or {}
    local prefix = opts.prefix or "hero"
    local recruitOnly = opts.recruitOnly == true
    local maxFreeRecruits = tonumber(opts.maxFreeRecruits) or 3
    local maxHeroBrowse = tonumber(opts.maxHeroBrowse) or 4
    local maxLevelUpsPerHero = tonumber(opts.maxLevelUpsPerHero) or 15
    local nextState = opts.nextState
    local summary = opts.summary
    local delay = tracker.actionDelayMs

    local sEnter = prefix .. "_enter"
    local sList = prefix .. "_list"
    local sRecruit = prefix .. "_recruit"
    local sDetail = prefix .. "_detail"
    local sExit = prefix .. "_exit"

    local st = {
        enterMisses = 0,
        listWait = 0,
        recruitDone = false,
        freeRecruits = 0,
        recruitAnimTicks = 0,
        levelUpDone = false,
        heroBrowseCount = 0,
        heroLevelTaps = 0,
        totalLevelUps = 0,
        detailWait = 0,
        exitTicks = 0,
    }

    local function resetFlow()
        st.enterMisses = 0
        st.listWait = 0
        st.recruitDone = false
        st.freeRecruits = 0
        st.recruitAnimTicks = 0
        st.levelUpDone = false
        st.heroBrowseCount = 0
        st.heroLevelTaps = 0
        st.totalLevelUps = 0
        st.detailWait = 0
        st.exitTicks = 0
    end

    local function finishFlow(r, reason)
        resetFlow()
        tracker.resetStreak()
        if nextState then
            return nextState
        end
        r.succeed(reason or "hero_complete")
    end

    rt.state(sEnter, function(r)
        if r.exists("hero_list_header", { quiet = true })
            or r.exists("btn_hero_recruit_entry", { quiet = true }) then
            st.enterMisses = 0
            st.listWait = 0
            return sList
        end
        if r.exists("hero_recruit_screen_marker", { quiet = true }) then
            st.enterMisses = 0
            st.recruitAnimTicks = 0
            return sRecruit
        end

        if r.tapAnchor("hud_btn_hero", { quiet = true, afterMs = delay + 550 }) then
            st.enterMisses = 0
            st.listWait = 0
            return sList
        end

        st.enterMisses = st.enterMisses + 1
        if nav.isInCity(r, anchors) and st.enterMisses >= 2 then
            r.trace("feature_skipped", { feature = "hero", reason = "locked_or_absent" })
            if summary and type(summary.skippedFeatures) == "table" then
                summary.skippedFeatures[#summary.skippedFeatures + 1] = "hero"
            end
            return finishFlow(r, "hero_skipped_locked")
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            return
        end

        if st.enterMisses >= 6 then
            st.exitTicks = 0
            return sExit
        end
    end)

    rt.state(sList, function(r)
        if not st.recruitDone then
            if r.exists("hero_recruit_screen_marker", { quiet = true })
                or r.exists("btn_recruit_free_green", { quiet = true }) then
                st.recruitAnimTicks = 0
                return sRecruit
            end
            if r.tapAnchor("btn_hero_recruit_entry", { quiet = true, afterMs = delay + 650 }) then
                st.listWait = 0
                st.recruitAnimTicks = 0
                return sRecruit
            end
        else
            if recruitOnly or st.levelUpDone then
                st.exitTicks = 0
                return sExit
            end

            local px, py, m = r.find("hero_list_red_dot", { quiet = true })
            if px then
                tracker.tapMatch(r, anchors, "hero_list_red_dot", px, py, m, delay + 550)
                st.heroBrowseCount = 0
                st.heroLevelTaps = 0
                st.detailWait = 0
                return sDetail
            end

            if r.exists("hero_list_header", { quiet = true }) then
                st.levelUpDone = true
                r.trace("hero_levelup_none", {})
                st.exitTicks = 0
                return sExit
            end
        end

        st.listWait = st.listWait + 1
        r.heartbeat("hero_list_wait")
        if st.listWait >= 5 then
            st.exitTicks = 0
            return sExit
        end
    end)

    rt.state(sRecruit, function(r)
        -- Strictly green Free recruit button ONLY (zero keys, zero diamonds!)
        if st.freeRecruits < maxFreeRecruits and r.exists("btn_recruit_free_green", { quiet = true }) then
            if r.tapAnchor("btn_recruit_free_green", { quiet = true, afterMs = delay + 1500 }) then
                st.freeRecruits = st.freeRecruits + 1
                st.recruitAnimTicks = 0
                r.resetStagnation()
                if summary then
                    summary.heroFreeRecruited = st.freeRecruits
                end
                r.trace("hero_free_recruit", { count = st.freeRecruits })
                return
            end
        end

        -- On recruit screen and no green free button left (or quota hit) -> back to Hero List
        if r.exists("hero_recruit_screen_marker", { quiet = true }) then
            st.recruitDone = true
            st.recruitAnimTicks = 0
            if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 500 }) then
                st.listWait = 0
                return sList
            end
            st.exitTicks = 0
            return sExit
        end

        -- Already back on Hero List
        if r.exists("hero_list_header", { quiet = true }) then
            st.recruitDone = true
            st.listWait = 0
            return sList
        end

        -- Wait out recruitment reveal animation; tap bottom continue zone if an unhandled rarity reveal persists
        st.recruitAnimTicks = st.recruitAnimTicks + 1
        r.heartbeat("hero_recruit_anim")
        if st.recruitAnimTicks == 4 or st.recruitAnimTicks == 7 then
            r.tap(720, 3110, {
                attach = "bottom",
                label = "skip_recruit_reveal",
                afterMs = delay + 450,
            })
            return
        end
        if st.recruitAnimTicks >= 10 then
            st.recruitDone = true
            st.exitTicks = 0
            return sExit
        end
    end)

    rt.state(sDetail, function(r)
        -- Level up ONLY when red-dot proves XP is sufficient & below Furnace cap
        if r.exists("hero_levelup_red_dot", { quiet = true }) and st.heroLevelTaps < maxLevelUpsPerHero then
            if r.tapAnchor("btn_hero_levelup_blue", { quiet = true, afterMs = delay }) then
                r.resetStagnation()
                st.heroLevelTaps = st.heroLevelTaps + 1
                st.totalLevelUps = st.totalLevelUps + 1
                st.detailWait = 0
                if summary then
                    summary.heroLevelUps = st.totalLevelUps
                end
                r.trace("hero_level_up", { heroTaps = st.heroLevelTaps, total = st.totalLevelUps })
                return
            end
        end

        -- On Hero Detail screen without level-up red dot -> browse next owned hero via '>' arrow
        if r.exists("hero_detail_tab_attr", { quiet = true }) then
            if st.heroBrowseCount < maxHeroBrowse
                and r.tapAnchor("hero_detail_next_arrow", { quiet = true, afterMs = delay + 400 }) then
                r.resetStagnation()
                st.heroBrowseCount = st.heroBrowseCount + 1
                st.heroLevelTaps = 0
                st.detailWait = 0
                r.trace("hero_browse_next", { index = st.heroBrowseCount })
                return
            end

            st.levelUpDone = true
            r.trace("hero_detail_done", { totalLevelUps = st.totalLevelUps, browsed = st.heroBrowseCount })
            st.exitTicks = 0
            return sExit
        end

        if r.exists("hero_list_header", { quiet = true }) then
            st.levelUpDone = true
            st.exitTicks = 0
            return sExit
        end

        st.detailWait = st.detailWait + 1
        r.heartbeat("hero_detail_wait")
        if st.detailWait >= 5 then
            st.levelUpDone = true
            st.exitTicks = 0
            return sExit
        end
    end)

    rt.state(sExit, function(r)
        if nav.isInCity(r, anchors) then
            return finishFlow(r, "hero_complete")
        end

        if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
            st.exitTicks = 0
            return
        end

        st.exitTicks = st.exitTicks + 1
        if st.exitTicks >= 8 then
            return finishFlow(r, "hero_complete")
        end
    end)

    return sEnter
end

return M
end

-- ==================== Entry Skill Script ====================

-- whiteout-hero v1.1.0 (com.gof.global — 寒霜启示录-英雄)
-- Modular functional skill built on gmRuntime v2.3.0 + whiteout/* shared library.
-- Self-orients to City HUD from any random screen (including World Map via hud_city_btn), claims strictly FREE Hero Recruitment
-- (zero keys, zero diamonds), levels up red-dot-eligible heroes, and exits cleanly.

local A = require("whiteout.common_anchors")
local nav = require("whiteout.common_nav")
local modHero = require("whiteout.mod_hero")

local ANCHORS = A.merge(A.POPUPS, A.NAV, A.HERO)

local PARAMS = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS or {}
local MAX_ROUNDS = PARAMS.maxRounds ~= nil and tonumber(PARAMS.maxRounds) or 80
local MAX_IDLE_ROUNDS = PARAMS.maxIdleRounds ~= nil and tonumber(PARAMS.maxIdleRounds) or 18
local ACTION_DELAY_MS = PARAMS.actionDelayMs ~= nil and tonumber(PARAMS.actionDelayMs) or 650
local MAX_FREE_RECRUITS = PARAMS.maxFreeRecruits ~= nil and tonumber(PARAMS.maxFreeRecruits) or 3
local MAX_HERO_BROWSE = PARAMS.maxHeroBrowse ~= nil and tonumber(PARAMS.maxHeroBrowse) or 4
local RECRUIT_ONLY = PARAMS.recruitOnly == true

local rt = buildGmRuntime()
rt.init({
    app = "com.gof.global",
    autoLaunch = true,
    postLaunchGraceSec = 25,
    baseWidth = 1440,
    baseHeight = 3200,
    anchors = ANCHORS,
    maxRounds = MAX_ROUNDS,
    onMaxRounds = "succeed",
    maxIdleRounds = MAX_IDLE_ROUNDS,
    tickDelayMs = 350,
})

local tracker = nav.createTracker({ actionDelayMs = ACTION_DELAY_MS })
nav.installGlobalInterrupts(rt, tracker, { anchors = ANCHORS })

local summary = { heroFreeRecruited = 0, heroLevelUps = 0, skippedFeatures = {} }
local entryState = modHero.registerFlow(rt, tracker, ANCHORS, {
    prefix = "hero",
    recruitOnly = RECRUIT_ONLY,
    maxFreeRecruits = MAX_FREE_RECRUITS,
    maxHeroBrowse = MAX_HERO_BROWSE,
    summary = summary,
})

nav.registerOrientState(rt, tracker, entryState, {
    anchors = ANCHORS,
    maxAttempts = 10,
    fallbackState = entryState,
})

rt.run("orient_to_city")
