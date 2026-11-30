-- gmRuntime v2.3.4 — AI-Native Cross-Resolution Lua 5.2.4 Micro-Kernel for gmIDEv2 (Android)
-- Designed for readability, deterministic local diffs, universal multi-resolution adaptation
-- via GameMateCore native findAnchor + 9-zone coordinate mapping (short-side Unity scale locked first + strict no-fallback default), framework-level app launch,
-- visual stagnation / A-B oscillation & action-less state ping-pong detection, structured [GM_TRACE] telemetry, and scheduler compatibility.

local GM_RUNTIME_VERSION = "2.3.4"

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
            anchorMinScore = 0.90,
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
        _noActionRounds = 0,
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
        rt._noActionRounds = 0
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

    local function defaultUniformScale(devW, devH, bw, bh)
        -- Portrait mobile games (Unity Canvas Scaler Match-Width) scale uniformly by width;
        -- landscape games scale uniformly by height. Avoids shrinking 20:9 -> 16:9 UI by 0.8x.
        if devW <= devH then
            return devW / bw
        end
        return devH / bh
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
        local s = defaultUniformScale(devW, devH, bw, bh)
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
        rt._noActionRounds = 0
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

            local defaultScale = defaultUniformScale(devW, devH, bw, bh)
            local scaleArg = opts.scale or spec.scale
            if not scaleArg then
                if rt._learnedScale and rt._idleRounds < 2 then
                    scaleArg = rt._learnedScale
                elseif rt._inInterrupt or rt._idleRounds < 2 then
                    -- Prefer exact short-side Unity Canvas scale (e.g. 1.0 on 1440x2560 vs 1440x3200)
                    -- instead of wide "auto" sweeps that can falsely lock at 0.82x on another aspect ratio.
                    scaleArg = defaultScale
                else
                    scaleArg = "auto"
                end
            end

            local fallbackArg = opts.fallback
            if fallbackArg == nil then fallbackArg = spec.fallback end
            if fallbackArg == nil then
                -- Never silently widen bounded anchors to full-screen fallback scans on idle rounds;
                -- callers must explicitly opt in with fallback = true when a UI element can float anywhere.
                fallbackArg = false
            end

            local anchorSpec = {
                capture = { bw, bh },
                sim = sim,
                minScore = tonumber(opts.minScore or spec.minScore or rt._cfg.anchorMinScore) or 0.90,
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
                if not rt._inInterrupt and not rt._learnedScale and res.scaleX and res.scaleY
                   and math.abs(res.scaleX - res.scaleY) < 0.01
                   and math.abs(res.scaleX - defaultScale) <= defaultScale * 0.08 then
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
        rt._noActionRounds = 0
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
                if rt._stagnantActions == warnAt and rt._learnedScale then
                    rt._learnedScale = nil
                    rt.trace("scale_reset", { reason = "ineffective_tap_stagnation" })
                end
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
        rt._noActionRounds = 0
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
                        local didActionOrHeartbeat = (hitsAfter > hitsBefore) or (rt._heartbeatRound == rt._round)
                        if nextState and nextState ~= rt._currentState then
                            rt.trace("state_transition", { from = rt._currentState, to = nextState })
                            rt._currentState = nextState
                            rt._idleRounds = 0
                            if not didActionOrHeartbeat then
                                rt._noActionRounds = rt._noActionRounds + 1
                                if rt._noActionRounds >= maxIdle then
                                    rt.fail("Exceeded maxIdleRounds (" .. tostring(maxIdle) .. ", noActionPingPong) in state " .. tostring(rt._currentState))
                                end
                            else
                                rt._noActionRounds = 0
                                rt._launchedAt = nil
                            end
                        elseif not didActionOrHeartbeat then
                            local graceSec = tonumber(rt._cfg.postLaunchGraceSec) or 0
                            local inLaunchGrace = rt._launchedAt ~= nil
                                and graceSec > 0
                                and (os.time() - rt._launchedAt) < graceSec
                            if inLaunchGrace then
                                rt._round = math.max(0, rt._round - 1)
                            else
                                rt._launchedAt = nil
                                rt._idleRounds = rt._idleRounds + 1
                                rt._noActionRounds = rt._noActionRounds + 1
                                if rt._idleRounds >= maxIdle or rt._noActionRounds >= maxIdle then
                                    rt.fail("Exceeded maxIdleRounds (" .. tostring(maxIdle) .. ") in state " .. tostring(rt._currentState))
                                end
                            end
                        else
                            rt._noActionRounds = 0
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
-- 寒霜启示录 (Whiteout Survival, com.gof.global) — 宠物寻宝 (cwxb)
-- gmIDEv2 AI-Native Lua 5.2.4 Skill Script (Base Resolution: 720x1280 Portrait)
--
-- Re-architected from legacy gmIDE JSON + 3140-line supFramework.ts scene-loop:
--   1. Decoupled ANCHORS table (real com.gof.global 720x1280 multi-color signatures)
--   2. Declarative rt.onInterrupt global popup / reconnect / mis-nav guard layer
--   3. Explicit 6-state deterministic FSM (zero 3-tier STEP_DONE degradation or T1/T2/T3 guessing)
--   4. Fixes 3 production defects in legacy cwxb:
--        - Chest dispatch priority ordered high-to-low (orange -> purple -> blue)
--        - Never exits on no_attempts_left before claiming Alliance Treasure shares
--        - Bounds busy-chest popup retries to prevent infinite loops
--   5. Full [GM_TRACE] observability, cooperative stop, and explicit SUCC_EXIT / FAILED_EXIT

local ANCHORS = {
    -- ==================== Navigation & Entry ====================
    city_home = {
        mainColor = "0xFFFFFF",
        offsets = "16|-6|0xeaebf2,16|2|0xe9ebf0,16|14|0xeaedf5,602|666|0xd1a973,606|666|0x4075c3,610|666|0xaebce9,626|670|0xd8dfff,640|666|0xc6cff2,650|666|0x396db9,660|664|0xedc692",
        similarity = 90,
        region = { 0, 468, 688, 1274 },
    },
    world_home = {
        mainColor = "0xD1973E",
        offsets = "10|7|0xfff39f,16|14|0xfefaa5,23|21|0xf4a926,2|24|0xf5a823,139|132|0x89402d,140|140|0x873e2a,140|153|0xc06e41,149|134|0xe49f6a,149|144|0x6f3d35,150|159|0x505973,174|154|0x573434,175|165|0x3c2224,186|169|0x614d55,187|148|0x5c3940",
        similarity = 90,
        region = { 451, 1026, 708, 1268 },
    },
    world_home_alt = {
        mainColor = "0x733730",
        offsets = "8|-5|0xfffcb9,18|-9|0xfffec8,24|0|0x5a3637,17|4|0x5b3737,8|7|0xfff8bc,4|11|0xa85431,6|23|0xfad085,16|30|0x593636,40|34|0x7b4035,38|41|0x823e3b,21|41|0xfefefe,4|40|0x496ba2",
        similarity = 90,
        region = { 602, 1165, 695, 1258 },
    },
    city_sidebar_red = {
        mainColor = "0xFF1E1F",
        offsets = "0|3|0xff1e1f,3|2|0xff1e1f",
        similarity = 90,
        region = { 0, 465, 65, 535 },
    },
    sidebar_open = {
        mainColor = "0x64ABE4",
        offsets = "26|-4|0xfbfbfb,17|-10|0xfefeff,-5|-11|0x56a4e2,10|2|0xc8c8c8,33|8|0x65a2d1,48|9|0x73b6ec,36|-4|0xffffff",
        similarity = 90,
        region = { 0, 251, 446, 316 },
    },
    sidebar_open_tab = {
        mainColor = "0x9BAAC3",
        offsets = "0|-1|0xe7eaee,0|-6|0xe8ebf0,0|-7|0x9aaac4,14|-17|0x8199b8,14|-15|0x8199b8,14|-13|0x8199b8,13|-13|0xffffff,13|-11|0xffffff,13|-10|0xffffff",
        similarity = 90,
        region = { 442, 510, 489, 576 },
    },
    sidebar_page1_blue = {
        mainColor = "0x4CC6F4",
        offsets = "4|12|0xffffff,-2|79|0x4ac7f5,2|87|0xbdd9e4,2|186|0x4cc6f4,4|195|0xffffff,4|259|0x4cc6f4,4|269|0xffffff,1|335|0x4cc6f4,1|338|0x389bc1,1|344|0xffffff,2|442|0x4cc6f4,2|452|0x6ca5bb,2|457|0xfeffff",
        similarity = 90,
        region = { 385, 346, 416, 835 },
    },
    sidebar_scroll_hint_1 = {
        mainColor = "0xF5F8FD",
        offsets = "7|5|0x80aae3,14|-4|0xe8f0fa,10|-8|0x6498db,4|-6|0xffffff,-1|-2|0x4e8ad7,1|-9|0x548dd8,8|-3|0x5a8fd9",
        similarity = 90,
        region = { 9, 716, 442, 859 },
    },
    sidebar_scroll_hint_2 = {
        mainColor = "0xA1BEEA",
        offsets = "6|1|0xffffff,12|1|0x749cde,17|1|0x4885d6,21|2|0x4c89d8,24|-5|0xfbfcfe,22|-11|0xffffff,15|-11|0x5b92da,8|-11|0x82abe3,1|-10|0x87abe2,1|-15|0x5e95dc",
        similarity = 90,
        region = { 0, 244, 443, 850 },
    },
    sidebar_pet_treasure_red = {
        mainColor = "0xA0BDE9",
        offsets = "-3|-2|0xffffff,-9|-1|0xeff4fc,-9|3|0xbed4f1,2|4|0xacc7ed,7|4|0xa1c0eb,4|-3|0xf4f8fd,-6|-3|0x7eaae4,-10|-5|0xffffff,-5|-14|0x6797dc,0|-14|0x4682d6,371|-17|0xff1e1f,369|-16|0xff1e1f,372|-17|0xff1e1f",
        similarity = 90,
        region = { 7, 292, 446, 857 },
        tapOffset = { 368, 0 },
    },
    sidebar_pet_treasure_red_alt = {
        mainColor = "0xFFFFFF",
        offsets = "4|2|0x4181d3,8|2|0xffffff,13|3|0x4582d4,17|2|0x4380d4,20|2|0xffffff,18|10|0x4181d6,9|7|0x4c89d7,5|8|0xffffff,378|-13|0xff1e1f,381|-13|0xff1e1f",
        similarity = 90,
        region = { 4, 238, 445, 859 },
        tapOffset = { 368, 0 },
    },

    -- ==================== Pet Treasure (cwxb) Core ====================
    title_pet_treasure = {
        mainColor = "0xFFFFFF",
        offsets = "-15|-2|0xe2e3e3,-19|-11|0x113f69,-22|-21|0x113c64,10|-28|0x10385f,-11|-24|0xffffff,-5|-14|0xa2a3a6,-8|-9|0x19324b,-7|-8|0x102b48,6|-8|0x10304f,2|-9|0xffffff,0|-15|0xffffff",
        similarity = 90,
        region = { 86, 15, 136, 61 },
    },
    chest_done_check = {
        mainColor = "0xF7F2E5",
        offsets = "3|8|0x88f36a,3|18|0xf1eee4,12|21|0x347919,12|14|0x73eb59,12|8|0x7ab661,12|-2|0xf7f2e5,22|-5|0xf8f3e4,22|-2|0xaab597,22|8|0x76ee5b,22|12|0x3a8e22",
        similarity = 90,
        region = { 0, 0, 720, 1280 },
    },
    chest_done_check_alt = {
        mainColor = "0xF5EEE5",
        offsets = "9|5|0x73eb58,19|5|0x71ec58,29|7|0xeff0e1,28|16|0xf7f2e5,13|11|0x73eb59,5|13|0xd6d6d5",
        similarity = 90,
        region = { 0, 0, 720, 1280 },
    },
    chest_claim_overlay = {
        mainColor = "0xC7C7C7",
        offsets = "0|2|0x5a5956,0|4|0xf4f5f5,0|7|0x575451,0|8|0xb0afae,0|10|0xb6b6b5,0|11|0x696763",
        similarity = 90,
        region = { 257, 259, 473, 319 },
    },
    chest_orange = {
        mainColor = "0xE4E6EC",
        offsets = "-7|7|0xe5e7ed,-15|17|0xe6ebf2,-1|18|0xdd7d17,3|10|0xdd7d17,11|3|0xdd7d17,18|10|0x683f1e,15|16|0xc05f4a,8|24|0xec4b07",
        similarity = 90,
        region = { 0, 0, 720, 1280 },
    },
    chest_purple = {
        mainColor = "0xE6E5E4",
        offsets = "-10|5|0xe5e8ec,-2|-2|0xe3e4e8,13|18|0x9c8c61,9|16|0xaa9a5b,1|19|0xa8944f,7|26|0x4b3b2d,16|25|0xa9c7e0,10|21|0x8fabc9",
        similarity = 90,
        region = { 0, 0, 720, 1280 },
    },
    chest_blue = {
        mainColor = "0xE4E5E7",
        offsets = "3|-4|0xe4e5e7,7|-8|0xe4e5e8,14|12|0x4c688b,19|12|0x507095,17|20|0x796568,22|21|0x847a8b,27|13|0xabb3a6,29|15|0xb5bcaf",
        similarity = 90,
        region = { 16, 152, 718, 1132 },
    },
    btn_dispatch = {
        mainColor = "0x4FA5FC",
        offsets = "11|5|0x7d8792,14|9|0xffffff,14|18|0xf6f6f6,17|19|0x295787,17|24|0xfdfdfd,7|29|0x3672b0,2|32|0xa5a5a6,-3|35|0x4fa5fc,7|38|0x397abb,12|41|0x4fa5fc,13|45|0x4fa5fc,6|42|0x4fa5fc",
        similarity = 90,
        region = { 276, 1018, 442, 1071 },
    },
    btn_start_adventure = {
        mainColor = "0x616260",
        offsets = "26|2|0x428bd5,55|-3|0x4fa5fc,15|-11|0x4fa5fc,-11|-4|0x4fa5fc,-1|2|0xda7e03,10|1|0x9fa2ae,5|-4|0x8f8f95,24|-17|0x4fa5fc",
        similarity = 90,
        region = { 318, 969, 415, 1028 },
    },
    popup_adventure_busy = {
        mainColor = "0xF1C02A",
        offsets = "24|-3|0xf1c02a,40|3|0xf1c02a,22|5|0xf1c02a,6|3|0xf1c02a",
        similarity = 90,
        region = { 123, 555, 187, 585 },
    },
    no_attempts_left = {
        mainColor = "0x262E42",
        offsets = "-1|3|0x46484c,-3|6|0x1a2030,-3|12|0x171b27,6|14|0x171c28,4|14|0x2c2d32,0|7|0xffffff,0|11|0xffffff",
        similarity = 90,
        region = { 462, 119, 499, 151 },
    },
    alliance_treasure_red = {
        mainColor = "0xFF1E1F",
        offsets = "-20|20|0x6f827f,-28|33|0x235c6d,-22|38|0x3cadba,-12|39|0x242e33",
        similarity = 90,
        region = { 578, 1144, 699, 1251 },
    },
    alliance_ally_share_red = {
        mainColor = "0xFF1E1F",
        offsets = "2|0|0xff1e1f,-107|25|0x6d90b6,-115|24|0x5580ad,-112|35|0x7e9ebe,-101|38|0xc2d5e1",
        similarity = 90,
        region = { 523, 192, 681, 251 },
    },
    alliance_my_share_red = {
        mainColor = "0xFF1E1F",
        offsets = "-32|21|0x4fa5fc,-51|24|0xdddddd,-74|25|0xececec,-78|25|0xe5e5e5,-82|25|0x536578",
        similarity = 90,
        region = { 477, 297, 673, 384 },
    },

    -- ==================== Global Interrupts (default) ====================
    ad_close_1 = {
        mainColor = "0x2E668E",
        offsets = "1|0|0x4897c6,2|0|0x78c3ee,3|0|0xbce5fd,4|0|0xeaf6fe,5|0|0xfafcfe,4|-10|0x7a96a9,5|-10|0xccdbe4,6|-10|0xf0f8f9,8|-10|0xc7dae6,9|-10|0x7598b1,10|-10|0x426384",
        similarity = 90,
        region = { 0, 0, 720, 1280 },
    },
    ad_close_2 = {
        mainColor = "0xC59999",
        offsets = "3|-2|0xb5807f,7|1|0xcb9494,16|-10|0x7e6d6b,13|-13|0xd1b5b5,17|-18|0xe8cece,8|-26|0xc1b3b3,8|-25|0xeae2e2,8|-24|0xfbf8f8",
        similarity = 90,
        region = { 0, 0, 720, 1280 },
    },
    ad_close_3 = {
        mainColor = "0x84B2E1",
        offsets = "1|-1|0x87b8e5,3|-3|0x89b9e6,5|-5|0x8cbce9,8|-8|0xa5c9ef,-1|-3|0xd1f2f5,2|-6|0xd4f4f5,2|-15|0xd6dae6,-2|-12|0xc8d6e5,-6|-6|0xe2f0f3,-17|4|0xe6f0f2,-25|11|0x84afdc,-18|18|0x6d9cd0,1|18|0x7eaae2,8|11|0x9bc6f3",
        similarity = 90,
        region = { 0, 0, 720, 1280 },
    },
    ad_close_4 = {
        mainColor = "0x9F7B4F",
        offsets = "4|-4|0xb4957a,8|-8|0x9e7548,17|1|0x957156,27|-8|0x8c5b28,35|0|0x896137,26|10|0x9d7954,17|18|0xa57a40,8|24|0xfbf6ed,1|18|0xe9dac1,12|9|0xffffff,10|9|0xe9cca2",
        similarity = 90,
        region = { 0, 0, 720, 1280 },
    },
    ad_close_5 = {
        mainColor = "0xA57F70",
        offsets = "-5|5|0x865231,-10|-1|0x643744,0|4|0xffffff,-6|9|0xfefefe,-12|4|0xfefefe,-16|13|0x6c3c20,-12|13|0xf9f5ec,-6|20|0xf8edd6,-6|23|0x8c5e2e,-16|32|0x836035,-12|30|0x7a5138",
        similarity = 90,
        region = { 547, 122, 685, 272 },
    },
    ad_paywall = {
        mainColor = "0xFFF78A",
        offsets = "0|11|0xffb80f,8|11|0xffb80f,10|0|0xffb80f,51|23|0xfefefe,54|36|0xfefefe,62|38|0xfefefe,64|20|0xfbfbfb,70|22|0x4d4d4d,73|27|0xfefefe,85|35|0xfefefe",
        similarity = 90,
        region = { 173, 963, 516, 1279 },
    },
    ad_shop = {
        mainColor = "0x73654B",
        offsets = "7|-1|0xd7a041,17|-2|0xfef1d1,21|4|0xfef7d8,19|10|0xfcf0d0,10|11|0xfff0d0,-6|12|0x7d7253,10|18|0xc88c26,24|18|0x8c6a38,30|18|0x7f7455",
        similarity = 90,
        region = { 273, 159, 346, 199 },
    },
    popup_brown_x = {
        mainColor = "0x6E2E0A",
        offsets = "8|0|0xebe4dd,-6|1|0xfefefe,-8|9|0xfefefe,-9|13|0x8c6130,-9|25|0xfefefe,1|25|0x6a3713,13|25|0xfefefe,13|14|0x67300f,12|6|0xffffff",
        similarity = 90,
        region = { 578, 89, 644, 157 },
    },
    popup_rally_all = {
        mainColor = "0x6F352E",
        offsets = "-3|0|0xe9dbdb,-11|-13|0x6e3b35,-12|-8|0xfefefe,-25|-2|0x71342f,-19|-2|0xfdfcfc,-12|12|0x763b37,-13|5|0xfcfafa,-31|-19|0x661704,-26|-17|0xfcf7f7,8|-19|0x6a1705,4|-15|0xfcfafa",
        similarity = 90,
        region = { 597, 162, 669, 229 },
    },
    welcome_back_ok = {
        mainColor = "0x1B7237",
        offsets = "6|-5|0x22a54e,9|-3|0xa6a8a6,10|2|0x777777,10|6|0xfefefe,11|11|0x313e33,12|12|0x135025,11|18|0xf5f5f5,5|22|0xfafafa,10|26|0x21a24b,14|27|0x1c863e",
        similarity = 90,
        region = { 345, 1001, 393, 1042 },
    },
    welcome_back_ok_alt = {
        mainColor = "0x25B756",
        offsets = "12|-2|0x717171,22|-2|0xadadad,34|-2|0x1a7d3a,39|-2|0xcdcdcd,42|9|0xa0a1a0,30|9|0xf5f5f5,20|10|0x313131,8|9|0xf5f5f5,2|13|0x1b843c,0|25|0x25b756",
        similarity = 90,
        region = { 284, 999, 427, 1056 },
    },
    chat_close = {
        mainColor = "0x00305E",
        offsets = "3|0|0x081e38,11|0|0xf2f2f2,19|0|0x979798,23|8|0xc1c1c1,19|13|0xffffff,7|12|0xffffff,1|19|0x052547,11|24|0xe6e6e7,16|24|0xeceded,22|24|0x042447,32|-7|0x012f5b,18|-9|0x00315f,7|-9|0x00315f",
        similarity = 90,
        region = { 68, 7, 142, 67 },
    },
    chat_close_alt = {
        mainColor = "0x00305E",
        offsets = "3|0|0x07213e,11|0|0xf1f1f1,19|0|0x626569,23|8|0xf9f9f9,19|13|0xffffff,7|12|0xeeeeee,1|19|0x04274c,11|24|0x929497,16|24|0x7b7c7e,22|24|0x012c57,32|-7|0x032951,18|-9|0x012e5a,7|-9|0x022c56",
        similarity = 90,
        region = { 68, 7, 142, 67 },
    },
    lord_profile_close = {
        mainColor = "0x354278",
        offsets = "4|0|0xfcfcfc,12|0|0x232a4e,19|10|0xaeaeb0,9|13|0xffffff,1|9|0x9d9ea1,0|17|0x2b335b,16|19|0xffffff,30|21|0x353f73,12|25|0xcccdd1,3|25|0x252b4e",
        similarity = 90,
        region = { 93, 18, 171, 59 },
    },
    exit_game_cancel = {
        mainColor = "0xC0D0E8",
        offsets = "2|0|0x4e6a99,1|5|0x90a1c1,2|6|0x4e6a99,2|13|0x4e6a98,0|13|0xc0d0e8,0|18|0xa5b6d1,4|18|0xbecee6,6|15|0x496696,6|11|0xa4b6d3,8|12|0x6f87af",
        similarity = 90,
        region = { 0, 0, 720, 1280 },
    },
    resident_building_back = {
        mainColor = "0x5473A5",
        offsets = "5|0|0xdde0e5,11|0|0x929cb3,18|0|0xffffff,27|0|0xffffff,36|0|0x6288c2,45|0|0x4d6c9b,51|0|0x627797,57|0|0xeff0f2,74|1|0x6288c2",
        similarity = 90,
        region = { 12, 508, 263, 557 },
        tapOffset = { 0, -100 },
    },
    reconnect_btn = {
        mainColor = "0x4FA5FC",
        offsets = "1|4|0x646970,1|6|0xfefefe,1|9|0x525354,1|10|0x1e2935,0|16|0xfefefe,1|24|0x182e49,2|33|0x326ba5,12|40|0x4fa5fc,21|33|0x233145,21|25|0xb6b6b6,20|6|0xbfbfbf,20|-3|0x4fa5fc",
        similarity = 90,
        region = { 0, 0, 720, 1280 },
    },
    reconnect_btn_alt = {
        mainColor = "0x56595F",
        offsets = "26|-23|0xe8e8e8,55|-23|0xfefefe,101|-18|0xfefefe,116|-18|0x4fa5fc,118|0|0x4fa5fc,85|0|0xa6a7a7,71|-20|0x2d6094,53|-31|0x448fdb,25|-33|0x4fa5fc,4|-17|0x4491df,-13|-3|0xfefefe",
        similarity = 90,
        region = { 450, 759, 649, 829 },
    },
}

-- ==================== Runtime Parameters ====================
local userParams = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS or {}
local PARAMS = {
    chestPriority = userParams.chestPriority or { "chest_orange", "chest_purple", "chest_blue" },
    maxDispatchesPerRun = tonumber(userParams.maxDispatchesPerRun) or 8,
    maxSidebarSwipes = tonumber(userParams.maxSidebarSwipes) or 3,
    maxBusyRetries = tonumber(userParams.maxBusyRetries) or 3,
    claimChestTaps = tonumber(_G.GM_CLAIM_CHEST_TAPS) or tonumber(userParams.claimChestTaps) or 3,
    dismissTaps = tonumber(_G.GM_DISMISS_TAPS) or tonumber(userParams.dismissTaps) or 3,
    tapDelayMs = tonumber(_G.GM_TAP_DELAY_MS) or tonumber(userParams.tapDelayMs) or 600,
    reconnectWaitMs = tonumber(_G.GM_RECONNECT_WAIT_MS) or tonumber(userParams.reconnectWaitMs) or 300000,
    skipAppLaunch = (_G.GM_SKIP_APP_LAUNCH == true) or (userParams.skipAppLaunch == true),
    maxRounds = tonumber(_G.GM_MAX_ROUNDS) or 140,
    maxIdleRounds = tonumber(_G.GM_MAX_IDLE_ROUNDS) or 10,
    tickDelayMs = tonumber(_G.GM_TICK_DELAY_MS) or 300,
}

local rt = buildGmRuntime().init({
    app = "com.gof.global",
    autoLaunch = not PARAMS.skipAppLaunch,
    baseWidth = 720,
    baseHeight = 1280,
    anchors = ANCHORS,
    maxRounds = PARAMS.maxRounds,
    maxIdleRounds = PARAMS.maxIdleRounds,
    tickDelayMs = PARAMS.tickDelayMs,
    tapJitter = tonumber(_G.GM_TAP_JITTER) or 2,
    traceMisses = false,
})

-- ==================== Execution State & Telemetry ====================
local ctx = {
    sidebarSwipes = 0,
    cityNoRedDotChecks = 0,
    busyRetries = 0,
    noChestScans = 0,
    inAlliancePanel = false,
    backAttempts = 0,
    stats = {
        interruptsHandled = 0,
        claimedCompleted = 0,
        dispatched = 0,
        dispatchedOrange = 0,
        dispatchedPurple = 0,
        dispatchedBlue = 0,
        allySharesClaimed = 0,
        mySharesClaimed = 0,
    },
}

-- ==================== Global Interrupt Guard Layer ====================
local DIRECT_TAP_INTERRUPTS = {
    "ad_close_1",
    "ad_close_2",
    "ad_close_3",
    "ad_close_4",
    "ad_close_5",
    "popup_brown_x",
    "popup_rally_all",
    "welcome_back_ok",
    "welcome_back_ok_alt",
    "resident_building_back",
}

local FIXED_TAP_INTERRUPTS = {
    { anchor = "ad_paywall", x = 681, y = 1244, afterMs = 1500 },
    { anchor = "ad_shop", x = 680, y = 40, afterMs = 600 },
    { anchor = "chat_close", x = 47, y = 37, afterMs = 600 },
    { anchor = "chat_close_alt", x = 47, y = 37, afterMs = 600 },
    { anchor = "lord_profile_close", x = 40, y = 40, afterMs = 600 },
    { anchor = "exit_game_cancel", x = 210, y = 773, afterMs = 600 },
}

rt.onInterrupt(function(r)
    for i = 1, #DIRECT_TAP_INTERRUPTS do
        local name = DIRECT_TAP_INTERRUPTS[i]
        if r.tapAnchor(name, { quiet = true, afterMs = PARAMS.tapDelayMs }) then
            ctx.stats.interruptsHandled = ctx.stats.interruptsHandled + 1
            r.trace("interrupt", { kind = name })
            return true
        end
    end

    for i = 1, #FIXED_TAP_INTERRUPTS do
        local item = FIXED_TAP_INTERRUPTS[i]
        if r.exists(item.anchor, { quiet = true }) then
            r.tap(item.x, item.y, { label = item.anchor, afterMs = item.afterMs })
            ctx.stats.interruptsHandled = ctx.stats.interruptsHandled + 1
            r.trace("interrupt", { kind = item.anchor })
            return true
        end
    end

    local rx, ry = r.find("reconnect_btn", { quiet = true })
    if not rx then
        rx, ry = r.find("reconnect_btn_alt", { quiet = true })
    end
    if rx then
        ctx.stats.interruptsHandled = ctx.stats.interruptsHandled + 1
        r.trace("interrupt", { kind = "reconnect", waitMs = PARAMS.reconnectWaitMs })
        r.sleep(PARAMS.reconnectWaitMs)
        r.tap(rx, ry, { raw = true, label = "reconnect", afterMs = PARAMS.tapDelayMs })
        return true
    end

    return false
end)

-- ==================== Helper: Claim Completed Chest Overlay ====================
local function handleClaimChestOverlay(r)
    local cx, cy, m = r.find("chest_claim_overlay", { quiet = true })
    if not cx then return false end
    local _, sy = r.getScale()
    if m and m.scaleY then sy = m.scaleY end
    for i = 1, PARAMS.claimChestTaps do
        r.tap(cx, cy + math.floor(550 * sy + 0.5), { raw = true, label = "open_completed_chest_" .. tostring(i), afterMs = PARAMS.tapDelayMs })
    end
    r.tap(10, 10, { attach = "top_left", label = "dismiss_chest_reward", jitter = 0, afterMs = PARAMS.tapDelayMs })
    ctx.stats.claimedCompleted = ctx.stats.claimedCompleted + 1
    r.trace("pet_chest_claimed", { total = ctx.stats.claimedCompleted })
    return true
end

-- ==================== State 1: Locate & Enter Pet Treasure ====================
rt.state("locate_entry", function(r)
    -- Framework rt.run() automatically ensures com.gof.global is launched & foregrounded.
    if r.exists("title_pet_treasure", { quiet = true })
       or r.exists("chest_claim_overlay", { quiet = true })
       or r.exists("btn_dispatch", { quiet = true })
       or r.exists("btn_start_adventure", { quiet = true }) then
        return "collect_completed"
    end

    if r.exists("sidebar_open", { quiet = true })
       or r.exists("sidebar_open_tab", { quiet = true })
       or r.exists("sidebar_pet_treasure_red", { quiet = true })
       or r.exists("sidebar_pet_treasure_red_alt", { quiet = true }) then
        return "enter_from_sidebar"
    end

    if r.exists("world_home", { quiet = true }) or r.exists("world_home_alt", { quiet = true }) then
        r.tap(638, 1215, { label = "world_to_city", afterMs = PARAMS.tapDelayMs })
        return
    end

    if r.tapAnchor("city_sidebar_red", { quiet = true, afterMs = PARAMS.tapDelayMs }) then
        ctx.cityNoRedDotChecks = 0
        return "enter_from_sidebar"
    end

    if r.exists("city_home", { quiet = true }) then
        ctx.cityNoRedDotChecks = ctx.cityNoRedDotChecks + 1
        if ctx.cityNoRedDotChecks >= 2 then
            r.trace("summary", ctx.stats)
            r.succeed("no_pet_treasure_pending_in_city")
        end
    end
end)

-- ==================== State 2: Navigate Sidebar to Pet Treasure ====================
rt.state("enter_from_sidebar", function(r)
    if r.exists("title_pet_treasure", { quiet = true }) then
        return "collect_completed"
    end

    if r.tapAnchor("sidebar_pet_treasure_red", { quiet = true, afterMs = PARAMS.tapDelayMs })
       or r.tapAnchor("sidebar_pet_treasure_red_alt", { quiet = true, afterMs = PARAMS.tapDelayMs }) then
        return "collect_completed"
    end

    local canSwipe = r.exists("sidebar_page1_blue", { quiet = true })
        or r.exists("sidebar_scroll_hint_1", { quiet = true })
        or r.exists("sidebar_scroll_hint_2", { quiet = true })
        or r.exists("sidebar_open", { quiet = true })

    if canSwipe and ctx.sidebarSwipes < PARAMS.maxSidebarSwipes then
        ctx.sidebarSwipes = ctx.sidebarSwipes + 1
        r.swipe(238, 842, 238, 400, 350, { afterMs = PARAMS.tapDelayMs })
        return
    end

    if canSwipe and ctx.sidebarSwipes >= PARAMS.maxSidebarSwipes then
        r.tap(634, 1224, { label = "close_sidebar", afterMs = PARAMS.tapDelayMs })
        r.trace("summary", ctx.stats)
        r.succeed("no_pet_treasure_red_dot_in_sidebar")
    end
end)

-- ==================== State 3: Collect Completed Pet Treasures ====================
rt.state("collect_completed", function(r)
    if handleClaimChestOverlay(r) then
        return
    end

    if r.tapAnchor("chest_done_check", { quiet = true, afterMs = PARAMS.tapDelayMs })
       or r.tapAnchor("chest_done_check_alt", { quiet = true, afterMs = PARAMS.tapDelayMs }) then
        return
    end

    if r.exists("title_pet_treasure", { quiet = true })
       or r.exists("btn_dispatch", { quiet = true })
       or r.exists("btn_start_adventure", { quiet = true }) then
        return "dispatch_chests"
    end
end)

-- ==================== State 4: Dispatch Chests (Orange -> Purple -> Blue) ====================
rt.state("dispatch_chests", function(r)
    -- Handle sub-overlays & active dispatch confirmation sheets first
    if handleClaimChestOverlay(r) then
        return
    end

    if r.exists("popup_adventure_busy", { quiet = true }) then
        ctx.busyRetries = ctx.busyRetries + 1
        r.tap(640, 270, { label = "close_busy_popup", afterMs = PARAMS.tapDelayMs })
        r.trace("pet_chest_busy", { retries = ctx.busyRetries, limit = PARAMS.maxBusyRetries })
        if ctx.busyRetries >= PARAMS.maxBusyRetries then
            return "claim_alliance_treasure"
        end
        return
    end

    if r.tapAnchor("btn_start_adventure", { quiet = true, afterMs = PARAMS.tapDelayMs }) then
        ctx.stats.dispatched = ctx.stats.dispatched + 1
        ctx.noChestScans = 0
        r.trace("pet_chest_dispatched", { total = ctx.stats.dispatched })
        return
    end

    if r.tapAnchor("btn_dispatch", { quiet = true, afterMs = PARAMS.tapDelayMs }) then
        ctx.noChestScans = 0
        return
    end

    -- Check daily attempt exhaustion: ALWAYS advance to claim_alliance_treasure instead of exiting early!
    if r.exists("no_attempts_left", { quiet = true }) or ctx.stats.dispatched >= PARAMS.maxDispatchesPerRun then
        r.trace("dispatch_phase_complete", {
            dispatched = ctx.stats.dispatched,
            exhausted = r.exists("no_attempts_left", { quiet = true }),
        })
        return "claim_alliance_treasure"
    end

    -- Select highest-quality available chest (orange -> purple -> blue)
    for i = 1, #PARAMS.chestPriority do
        local anchorName = PARAMS.chestPriority[i]
        if r.tapAnchor(anchorName, { quiet = true, afterMs = PARAMS.tapDelayMs }) then
            if anchorName == "chest_orange" then
                ctx.stats.dispatchedOrange = ctx.stats.dispatchedOrange + 1
            elseif anchorName == "chest_purple" then
                ctx.stats.dispatchedPurple = ctx.stats.dispatchedPurple + 1
            elseif anchorName == "chest_blue" then
                ctx.stats.dispatchedBlue = ctx.stats.dispatchedBlue + 1
            end
            ctx.noChestScans = 0
            r.trace("pet_chest_selected", { quality = anchorName })
            return
        end
    end

    if r.exists("title_pet_treasure", { quiet = true }) then
        ctx.noChestScans = ctx.noChestScans + 1
        if ctx.noChestScans >= 2 then
            return "claim_alliance_treasure"
        end
    end
end)

-- ==================== State 5: Claim Alliance Treasure Shares ====================
rt.state("claim_alliance_treasure", function(r)
    if r.exists("alliance_ally_share_red", { quiet = true }) then
        ctx.inAlliancePanel = true
        r.tap(320, 1100, { label = "claim_ally_share", afterMs = PARAMS.tapDelayMs })
        for i = 1, PARAMS.dismissTaps do
            r.tap(10, 10, { label = "dismiss_ally_share_" .. tostring(i), jitter = 0, afterMs = 200 })
        end
        ctx.stats.allySharesClaimed = ctx.stats.allySharesClaimed + 1
        r.trace("alliance_ally_share_claimed", { total = ctx.stats.allySharesClaimed })
        return
    end

    if r.tapAnchor("alliance_my_share_red", { quiet = true, afterMs = PARAMS.tapDelayMs }) then
        ctx.inAlliancePanel = true
        r.tap(10, 10, { label = "dismiss_my_share", jitter = 0, afterMs = PARAMS.tapDelayMs })
        ctx.stats.mySharesClaimed = ctx.stats.mySharesClaimed + 1
        r.trace("alliance_my_share_claimed", { total = ctx.stats.mySharesClaimed })
        return
    end

    if r.tapAnchor("alliance_treasure_red", { quiet = true, afterMs = PARAMS.tapDelayMs }) then
        ctx.inAlliancePanel = true
        return
    end

    if ctx.inAlliancePanel and not r.exists("title_pet_treasure", { quiet = true }) then
        ctx.inAlliancePanel = false
        r.tap(43, 33, { label = "alliance_panel_back", afterMs = PARAMS.tapDelayMs })
        return
    end

    if r.exists("title_pet_treasure", { quiet = true }) or r.exists("no_attempts_left", { quiet = true }) then
        return "exit_to_city"
    end
end)

-- ==================== State 6: Exit Cleanly Back to City ====================
rt.state("exit_to_city", function(r)
    if r.exists("city_home", { quiet = true }) then
        r.trace("summary", ctx.stats)
        r.succeed("pet_treasure_completed")
    end

    if r.exists("sidebar_open", { quiet = true }) then
        r.tap(634, 1224, { label = "close_sidebar_on_exit", afterMs = PARAMS.tapDelayMs })
        return
    end

    if r.exists("title_pet_treasure", { quiet = true }) or r.exists("no_attempts_left", { quiet = true }) then
        ctx.backAttempts = ctx.backAttempts + 1
        r.tap(43, 33, { label = "pet_treasure_back", afterMs = PARAMS.tapDelayMs })
        return
    end

    if ctx.backAttempts >= 1 then
        r.trace("summary", ctx.stats)
        r.succeed("pet_treasure_exited")
    end
end)

rt.run("locate_entry")
