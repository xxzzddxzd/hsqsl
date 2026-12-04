local GM_RUNTIME_VERSION = "2.6.0"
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
onMaxRounds = "fail",
maxIdleRounds = 12,
stagnantWarnActions = 4,
maxStagnantActions = 8,
oscillationWindow = 8,
maxHeartbeatSec = 120,
tickDelayMs = 250,
tapDurationMs = 50,
tapJitter = 3,
blindThresholdSec = 10,
traceMisses = true,
autoCheckpoint = true,
checkpointIntervalSec = 15,
safeCheckpointStates = nil,
persistNamespace = nil,
persistPath = nil,
dryCommit = false,
captureOnStep = false,
soloModule = nil,
fragileScoreThreshold = 0.85,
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
_actionFpHistory = {},
_heartbeatRound = -1,
_heartbeatStreakStart = nil,
_criticalDepth = 0,
_criticalName = nil,
_lastCheckpointAt = 0,
_entryState = nil,
_persistCache = nil,
_persistLoaded = false,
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
local function encodeJsonValue(v, depth, maxDepth)
local t = type(v)
local limit = maxDepth or 3
if t == "number" then
if v ~= v or v == math.huge or v == -math.huge then
return "null"
end
return tostring(v)
elseif t == "boolean" then
return tostring(v)
elseif v == nil then
return "null"
elseif t == "table" and (depth or 0) < limit then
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
arr[i] = encodeJsonValue(v[i], (depth or 0) + 1, limit)
end
return "[" .. table.concat(arr, ",") .. "]"
end
local keys = {}
for k in pairs(v) do keys[#keys + 1] = k end
table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
local parts = {}
for i = 1, #keys do
local k = keys[i]
parts[#parts + 1] = jsonEscape(k) .. ":" .. encodeJsonValue(v[k], (depth or 0) + 1, limit)
end
return "{" .. table.concat(parts, ",") .. "}"
else
return jsonEscape(v)
end
end
local function encodeFlatJson(tbl)
return encodeJsonValue(tbl, 0, 3)
end
local function decodeJsonFallback(str)
if type(str) ~= "string" then return nil end
local pos = 1
local len = #str
local function skipWs()
while pos <= len do
local b = str:byte(pos)
if b == 32 or b == 9 or b == 10 or b == 13 then
pos = pos + 1
else
break
end
end
end
local parseValue
local function parseString()
pos = pos + 1
local out = {}
while pos <= len do
local ch = str:sub(pos, pos)
if ch == '"' then
pos = pos + 1
return table.concat(out)
elseif ch == "\\" then
pos = pos + 1
if pos > len then error("unterminated escape") end
local esc = str:sub(pos, pos)
if esc == '"' or esc == "\\" or esc == "/" then
out[#out + 1] = esc
elseif esc == "n" then
out[#out + 1] = "\n"
elseif esc == "r" then
out[#out + 1] = "\r"
elseif esc == "t" then
out[#out + 1] = "\t"
elseif esc == "b" then
out[#out + 1] = "\b"
elseif esc == "f" then
out[#out + 1] = "\f"
elseif esc == "u" then
local hex = str:sub(pos + 1, pos + 4)
local code = tonumber(hex, 16)
if not code then error("invalid unicode escape") end
if code < 128 then
out[#out + 1] = string.char(code)
else
out[#out + 1] = "?"
end
pos = pos + 4
else
out[#out + 1] = esc
end
pos = pos + 1
else
out[#out + 1] = ch
pos = pos + 1
end
end
error("unterminated string")
end
local function parseNumber()
local s, e = str:find("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
if not s then error("invalid number") end
local num = tonumber(str:sub(s, e))
if num == nil then error("invalid number") end
pos = e + 1
return num
end
local function parseArray()
pos = pos + 1
local arr = {}
skipWs()
if str:sub(pos, pos) == "]" then
pos = pos + 1
return arr
end
while pos <= len do
skipWs()
arr[#arr + 1] = parseValue()
skipWs()
local ch = str:sub(pos, pos)
if ch == "]" then
pos = pos + 1
return arr
elseif ch == "," then
pos = pos + 1
else
error("expected ',' or ']'")
end
end
error("unterminated array")
end
local function parseObject()
pos = pos + 1
local obj = {}
skipWs()
if str:sub(pos, pos) == "}" then
pos = pos + 1
return obj
end
while pos <= len do
skipWs()
if str:sub(pos, pos) ~= '"' then error("expected string key") end
local key = parseString()
skipWs()
if str:sub(pos, pos) ~= ":" then error("expected ':'") end
pos = pos + 1
skipWs()
local val = parseValue()
obj[key] = val
skipWs()
local ch = str:sub(pos, pos)
if ch == "}" then
pos = pos + 1
return obj
elseif ch == "," then
pos = pos + 1
else
error("expected ',' or '}'")
end
end
error("unterminated object")
end
parseValue = function()
skipWs()
if pos > len then error("unexpected eof") end
local ch = str:sub(pos, pos)
if ch == "{" then
return parseObject()
elseif ch == "[" then
return parseArray()
elseif ch == '"' then
return parseString()
elseif ch == "t" and str:sub(pos, pos + 3) == "true" then
pos = pos + 4
return true
elseif ch == "f" and str:sub(pos, pos + 4) == "false" then
pos = pos + 5
return false
elseif ch == "n" and str:sub(pos, pos + 3) == "null" then
pos = pos + 4
return nil
elseif ch == "-" or (ch >= "0" and ch <= "9") then
return parseNumber()
else
error("unexpected token: " .. ch)
end
end
local ok, res = pcall(function()
skipWs()
local v = parseValue()
return v
end)
if ok then return res end
return nil
end
local function persistEncodeJson(tbl)
if type(json) == "table" and type(json.encode) == "function" then
local ok, res = pcall(json.encode, tbl)
if ok and type(res) == "string" and res ~= "" then
return res
end
end
local ok, res = pcall(encodeJsonValue, tbl, 0, 8)
if ok and type(res) == "string" then
return res
end
return nil
end
local function persistDecodeJson(raw)
if type(raw) ~= "string" or raw == "" then return nil end
if type(json) == "table" and type(json.decode) == "function" then
local ok, res = pcall(json.decode, raw)
if ok and type(res) == "table" then
return res
end
end
local res = decodeJsonFallback(raw)
if type(res) == "table" then
return res
end
return nil
end
local function sanitizePersistNs(raw)
local s = tostring(raw or "default"):gsub("[^%w%._%-]", "_"):gsub("^_+", ""):gsub("_+$", "")
if s == "" then s = "default" end
return s
end
local function resolvePersistPath()
local explicit = rt._cfg.persistPath
if explicit == false then
return nil
end
if type(explicit) == "string" and explicit ~= "" then
return explicit
end
if type(userPath) == "function" then
local ok, base = pcall(userPath)
if ok and type(base) == "string" and base ~= "" then
local cleanBase = base:gsub("/+$", "")
local ns = sanitizePersistNs(rt._cfg.persistNamespace or rt._cfg.app or "default")
return cleanBase .. "/gm_persist_" .. ns .. ".json"
end
end
return nil
end
local function deepCopyPersist(val, depth)
if type(val) ~= "table" or (depth or 0) >= 8 then
return val
end
local out = {}
for k, v in pairs(val) do
if type(k) == "string" or type(k) == "number" then
out[k] = deepCopyPersist(v, (depth or 0) + 1)
end
end
return out
end
local function getMemoryPersistTable()
if type(_G.__GM_PERSIST_STORE) ~= "table" then
_G.__GM_PERSIST_STORE = {}
end
local ns = sanitizePersistNs(rt._cfg.persistNamespace or rt._cfg.app or "default")
if type(_G.__GM_PERSIST_STORE[ns]) ~= "table" then
_G.__GM_PERSIST_STORE[ns] = {}
end
return _G.__GM_PERSIST_STORE[ns]
end
local function canUseDiskPersist(filePath)
return type(filePath) == "string"
and filePath ~= ""
and type(io) == "table"
and type(io.open) == "function"
end
local function loadPersistTable()
if rt._persistLoaded and type(rt._persistCache) == "table" then
return rt._persistCache
end
local filePath = resolvePersistPath()
if canUseDiskPersist(filePath) then
local okOpen, f = pcall(io.open, filePath, "r")
if okOpen and f then
local okRead, raw = pcall(function()
local s = f:read("*a")
f:close()
return s
end)
if okRead and type(raw) == "string" and raw ~= "" then
local parsed = persistDecodeJson(raw)
if type(parsed) == "table" then
rt._persistCache = parsed
rt._persistLoaded = true
return parsed
end
end
end
rt._persistCache = {}
rt._persistLoaded = true
return rt._persistCache
end
local mem = getMemoryPersistTable()
rt._persistCache = mem
rt._persistLoaded = true
return mem
end
local function savePersistTable(tbl)
if type(tbl) ~= "table" then tbl = {} end
rt._persistCache = tbl
rt._persistLoaded = true
local filePath = resolvePersistPath()
if not canUseDiskPersist(filePath) then
local mem = getMemoryPersistTable()
if mem ~= tbl then
for k in pairs(mem) do mem[k] = nil end
for k, v in pairs(tbl) do mem[k] = v end
rt._persistCache = mem
end
return true
end
local encoded = persistEncodeJson(tbl)
if type(encoded) ~= "string" then
return false
end
local tmpPath = filePath .. ".tmp." .. tostring(os.time()) .. "." .. tostring(math.random(1000, 9999))
local wroteAtomically = false
local okTmp, tf = pcall(io.open, tmpPath, "w")
if okTmp and tf then
local okW = pcall(function()
tf:write(encoded)
tf:flush()
tf:close()
end)
if okW and type(os) == "table" and type(os.rename) == "function" then
local okRen, renRes = pcall(os.rename, tmpPath, filePath)
if okRen and renRes then
wroteAtomically = true
end
end
if not wroteAtomically and type(os) == "table" and type(os.remove) == "function" then
pcall(os.remove, tmpPath)
end
end
if wroteAtomically then
return true
end
local okDirect, df = pcall(io.open, filePath, "w")
if okDirect and df then
local okW = pcall(function()
df:write(encoded)
df:flush()
df:close()
end)
if okW then
return true
end
end
local mem = getMemoryPersistTable()
if mem ~= tbl then
for k in pairs(mem) do mem[k] = nil end
for k, v in pairs(tbl) do mem[k] = v end
rt._persistCache = mem
end
return false
end
rt.persist = {
path = function()
return resolvePersistPath()
end,
get = function(key, defaultVal)
if key == nil then return defaultVal end
local k = tostring(key)
local store = loadPersistTable()
local v = store[k]
if v == nil then return defaultVal end
return deepCopyPersist(v, 0)
end,
set = function(key, val)
if key == nil then return false end
local k = tostring(key)
local store = loadPersistTable()
if val == nil then
store[k] = nil
else
store[k] = deepCopyPersist(val, 0)
end
return savePersistTable(store)
end,
delete = function(key)
if key == nil then return false end
local k = tostring(key)
local store = loadPersistTable()
store[k] = nil
return savePersistTable(store)
end,
all = function()
local store = loadPersistTable()
return deepCopyPersist(store, 0)
end,
clear = function()
local empty = {}
local filePath = resolvePersistPath()
if canUseDiskPersist(filePath) then
if type(os) == "table" and type(os.remove) == "function" then
pcall(os.remove, filePath)
end
local okCheck, f = pcall(io.open, filePath, "r")
if okCheck and f then
pcall(function() f:close() end)
savePersistTable(empty)
end
end
local mem = getMemoryPersistTable()
for k in pairs(mem) do mem[k] = nil end
rt._persistCache = canUseDiskPersist(filePath) and empty or mem
rt._persistLoaded = true
return true
end,
}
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
rt._heartbeatStreakStart = nil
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
local function getEffectiveAnchorBase(devW, devH, spec, opts)
local cap = (type(opts) == "table" and opts.capture) or (type(spec) == "table" and spec.capture)
local capW = (type(cap) == "table" and tonumber(cap[1])) or nil
local capH = (type(cap) == "table" and tonumber(cap[2])) or nil
if capW and capW > 0 and capH and capH > 0 then
local bw = math.floor(capW)
local bh = math.floor(capH)
if (bw < bh) ~= (devW < devH) and bw ~= bh and devW ~= devH then
bw, bh = bh, bw
end
return bw, bh, true
end
local bw, bh = getEffectiveBase(devW, devH)
return bw, bh, false
end
local function mapPointWithBase(x, y, attach, devW, devH, bw, bh, useLearnedScale)
if bw == devW and bh == devH then
return math.floor(x + 0.5), math.floor(y + 0.5)
end
local px, py
if attach == "stretch" then
px = x * (devW / bw)
py = y * (devH / bh)
else
local s = (useLearnedScale and rt._learnedScale and rt._learnedScale > 0)
and rt._learnedScale
or defaultUniformScale(devW, devH, bw, bh)
local sxSide, sySide = resolveAttachSides(attach, x, y, bw, bh)
px = mapAxis(x, bw, devW, s, sxSide)
py = mapAxis(y, bh, devH, s, sySide)
end
px = math.max(0, math.min(devW - 1, math.floor(px + 0.5)))
py = math.max(0, math.min(devH - 1, math.floor(py + 0.5)))
return px, py
end
function rt.mapPoint(x, y, attach, capture)
local devW, devH = getDeviceSize()
local globalBw, globalBh = getEffectiveBase(devW, devH)
local bw, bh = getEffectiveAnchorBase(devW, devH, nil, capture and { capture = capture } or nil)
local usesGlobalBase = (bw == globalBw and bh == globalBh)
return mapPointWithBase(x, y, attach, devW, devH, bw, bh, usesGlobalBase)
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
function rt.isDryCommit()
return rt._cfg.dryCommit == true or _G.GM_DRY_COMMIT == true
end
function rt.isCaptureOnStep()
return rt._cfg.captureOnStep == true or _G.GM_CAPTURE_ON_STEP == true
end
function rt.getSoloModule()
local m = rt._cfg.soloModule or _G.GM_SOLO_MODULE
if type(m) == "string" and m ~= "" then
return m
end
return nil
end
function rt.captureEvidence(tag, extra)
local cleanTag = tostring(tag or "step"):gsub("[^%w_%-]", "_")
if cleanTag == "" then cleanTag = "step" end
local outPath = ""
local saved = false
if type(snapshot) == "function" then
local base = ""
if type(userPath) == "function" then
local ok, up = pcall(userPath)
if ok and type(up) == "string" and up ~= "" then
base = up:gsub("/+$", "")
end
end
outPath = (base ~= "" and (base .. "/") or "") .. "gm_evidence_" .. cleanTag .. "_r" .. tostring(rt._round or 0) .. ".png"
local ok = pcall(snapshot, outPath)
saved = (ok == true)
end
local payload = {
tag = cleanTag,
path = outPath,
saved = saved,
simulated = (type(snapshot) ~= "function"),
}
if type(extra) == "table" then
for k, v in pairs(extra) do
if payload[k] == nil then
payload[k] = v
end
end
end
rt.trace("evidence_capture", payload)
return saved, outPath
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
rt._stagnantActions = 0
rt._stagnantState = nil
rt._oscillationActions = 0
rt._actionFpHistory = {}
rt._heartbeatRound = -1
rt._heartbeatStreakStart = nil
rt._criticalDepth = 0
rt._criticalName = nil
rt._lastCheckpointAt = 0
rt._entryState = nil
rt._persistCache = nil
rt._persistLoaded = false
_G.__BLIND_SINCE = 0
_G.__BLIND_REPORTED = false
if opts.resetPersist == true or _G.GM_RESET_PERSIST == true then
local keys = opts.resetPersistKeys
if type(keys) == "table" and #keys > 0 then
for i = 1, #keys do
rt.persist.delete(keys[i])
end
rt.trace("persist_reset", { scoped = true, count = #keys })
else
rt.persist.clear()
rt.trace("persist_reset", { scoped = false })
end
end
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
dryCommit = rt.isDryCommit(),
captureOnStep = rt.isCaptureOnStep(),
soloModule = rt.getSoloModule() or "",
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
local globalBw, globalBh = getEffectiveBase(devW, devH)
local bw, bh = getEffectiveAnchorBase(devW, devH, spec, opts)
local usesGlobalBase = (bw == globalBw and bh == globalBh)
local crossRes = (bw ~= devW or bh ~= devH)
local r = opts.region or spec.region or { 0, 0, bw, bh }
local x1, y1, x2, y2 = r[1] or 0, r[2] or 0, r[3] or bw, r[4] or bh
if type(findAnchor) == "function" and opts.useLegacyFuzzy ~= true then
local areaRatio = (bw > 0 and bh > 0)
and (((math.abs(x2 - x1)) * (math.abs(y2 - y1))) / (bw * bh))
or 1.0
local fullScreen = (areaRatio >= 0.75)
local defaultScale = defaultUniformScale(devW, devH, bw, bh)
local scaleArg = opts.scale or spec.scale
if not scaleArg then
if not crossRes then
scaleArg = 1
elseif usesGlobalBase and rt._learnedScale and rt._idleRounds < 2 then
scaleArg = rt._learnedScale
elseif rt._inInterrupt or rt._idleRounds < 2 then
scaleArg = defaultScale
else
scaleArg = "auto"
end
end
local fallbackArg = opts.fallback
if fallbackArg == nil then fallbackArg = spec.fallback end
if fallbackArg == nil then
fallbackArg = false
end
local marginArg
if opts.margin ~= nil then
marginArg = opts.margin
elseif spec.margin ~= nil then
marginArg = spec.margin
elseif not crossRes or opts.strictRegion == true or spec.strictRegion == true then
marginArg = 0
else
local s = (usesGlobalBase and rt._learnedScale) or defaultScale
marginArg = math.max(12, math.min(28, math.floor(24 * s + 0.5)))
end
local anchorSpec = {
capture = { bw, bh },
sim = sim,
minScore = tonumber(opts.minScore or spec.minScore or rt._cfg.anchorMinScore) or 0.90,
scale = scaleArg,
attach = opts.attach or spec.attach or "auto",
fallback = fallbackArg,
margin = marginArg,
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
local hasOptPos = (tonumber(opts.x) ~= nil and tonumber(opts.y) ~= nil)
local refX = tonumber(opts.x)
local refY = tonumber(opts.y)
if not hasOptPos then
refX = tonumber(spec.x)
refY = tonumber(spec.y)
if (refX == nil or refY == nil) and type(spec.anchorPoint) == "table" then
refX = tonumber(spec.anchorPoint[1])
refY = tonumber(spec.anchorPoint[2])
end
if refX ~= nil and refY ~= nil and type(opts.capture) == "table" and type(spec.capture) == "table" then
local scW, scH = tonumber(spec.capture[1]), tonumber(spec.capture[2])
if scW and scH and scW > 0 and scH > 0 and (math.floor(scW) ~= bw or math.floor(scH) ~= bh) then
refX, refY = mapPointWithBase(refX, refY, anchorSpec.attach, bw, bh, math.floor(scW), math.floor(scH), false)
end
end
end
if refX ~= nil and refY ~= nil then
anchorSpec.x = math.floor(refX + 0.5)
anchorSpec.y = math.floor(refY + 0.5)
end
local res = findAnchor(anchorSpec)
if type(res) == "table" and type(res.px) == "number" and type(res.py) == "number" then
if crossRes and usesGlobalBase and not rt._inInterrupt and not rt._learnedScale and res.scaleX and res.scaleY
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
local fragileTh = tonumber(rt._cfg.fragileScoreThreshold) or 0
if fragileTh > 0 and ((type(res.score) == "number" and res.score < fragileTh) or res.fallback == true) then
rt.trace("fragile_anchor", {
anchor = name,
x = res.px,
y = res.py,
score = res.score or 0,
threshold = fragileTh,
fallback = res.fallback == true,
})
end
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
local cx, cy = mapPointWithBase(
math.floor((x1 + x2) / 2),
math.floor((y1 + y2) / 2),
opts.attach or spec.attach,
devW, devH, bw, bh, usesGlobalBase
)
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
if opts.commit == true and rt.isDryCommit() then
rt.captureEvidence("dry_commit_" .. tostring(opts.label or opts.anchor or "tap"), {
x = tx,
y = ty,
label = opts.label or "",
anchor = opts.anchor or "",
})
markProgress("dry_commit")
rt.trace("dry_commit_target", {
kind = "tap",
x = tx,
y = ty,
label = opts.label or "",
anchor = opts.anchor or "",
})
return true, "dry_commit"
end
if opts.commit == true and rt.isCaptureOnStep() then
rt.captureEvidence("pre_commit_" .. tostring(opts.label or opts.anchor or "tap"), { x = tx, y = ty, label = opts.label or "" })
end
if type(tap) == "function" then
tap(tx, ty, dur)
elseif type(touchDown) == "function" and type(touchUp) == "function" then
touchDown(1, tx, ty)
rt.sleep(dur)
touchUp(1, tx, ty)
end
markProgress("tap")
rt.trace("action", { kind = "tap", x = tx, y = ty, durationMs = dur, label = opts.label or "", commit = opts.commit == true })
if opts.afterMs and opts.afterMs > 0 then
rt.sleep(opts.afterMs)
end
if opts.commit == true and rt.isCaptureOnStep() then
rt.captureEvidence("post_commit_" .. tostring(opts.label or opts.anchor or "tap"), { x = tx, y = ty, label = opts.label or "" })
end
return true
end
function rt.tap(x, y, opts)
opts = opts or {}
if opts.raw then
return rt.tapRaw(x, y, opts)
end
local px, py = rt.mapPoint(x, y, opts.attach, opts.capture)
return rt.tapRaw(px, py, opts)
end
function rt.tapAnchor(anchorOrName, opts)
opts = opts or {}
local name, spec = resolveAnchor(anchorOrName)
local px, py, match = rt.find(anchorOrName, opts)
if not px then return false end
local sx, sy
if match and match.scaleX and match.scaleY then
sx, sy = match.scaleX, match.scaleY
else
local devW, devH = getDeviceSize()
local globalBw, globalBh = getEffectiveBase(devW, devH)
local bw, bh = getEffectiveAnchorBase(devW, devH, spec, opts)
if bw == globalBw and bh == globalBh then
sx, sy = rt.getScale()
else
local s = (bw == devW and bh == devH) and 1.0 or defaultUniformScale(devW, devH, bw, bh)
sx, sy = s, s
end
end
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tapOpts = {}
for k, v in pairs(opts) do tapOpts[k] = v end
tapOpts.label = tapOpts.label or name
tapOpts.anchor = tapOpts.anchor or name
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
sx1, sy1 = rt.mapPoint(x1, y1, opts.attach, opts.capture)
sx2, sy2 = rt.mapPoint(x2, y2, opts.attach, opts.capture)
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
if rt.isCaptureOnStep() then
rt.captureEvidence("exit_" .. tostring(status), { status = status, message = tostring(msg or "") })
end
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
return matched >= 13
end
function rt.resetStagnation()
rt._stagnantActions = 0
rt._stagnantState = nil
rt._oscillationActions = 0
rt._actionFpHistory = {}
end
function rt.heartbeat(reason)
local now = os.time()
if rt._heartbeatStreakStart == nil then
rt._heartbeatStreakStart = now
end
local maxHbSec = tonumber(rt._cfg.maxHeartbeatSec) or 0
if maxHbSec > 0 and (now - rt._heartbeatStreakStart) >= maxHbSec then
rt.fail("Heartbeat wait timeout (>" .. tostring(maxHbSec) .. "s without action) in state " .. tostring(rt._currentState))
end
rt._idleRounds = 0
rt._noActionRounds = 0
rt._launchedAt = nil
rt._heartbeatRound = rt._round
_G.GM_LAST_PROGRESS_AT = now
_G.GM_LAST_PROGRESS_REASON = tostring(reason or "heartbeat")
rt.trace("heartbeat", { reason = tostring(reason or "waiting"), elapsedSec = now - rt._heartbeatStreakStart })
end
local function isSafeCheckpointState(stateName, overrideStates)
if type(stateName) ~= "string" or stateName == "" then
return false
end
local cfgStates = overrideStates ~= nil and overrideStates or rt._cfg.safeCheckpointStates
if type(cfgStates) == "table" then
if cfgStates[stateName] == true then
return true
end
for i = 1, #cfgStates do
if cfgStates[i] == stateName then
return true
end
end
return false
end
if rt._entryState and stateName == rt._entryState then
return true
end
if stateName == "hub" or stateName == "autoloop_hub" or stateName == "city_hub" or stateName == "orient_to_city" then
return true
end
if stateName:sub(-4) == "_hub" then
return true
end
return false
end
function rt.beginCritical(name)
rt._criticalDepth = (rt._criticalDepth or 0) + 1
rt._criticalName = tostring(name or "critical")
rt.trace("critical_enter", { name = rt._criticalName, depth = rt._criticalDepth })
end
function rt.endCritical(name)
local exitName = tostring(name or rt._criticalName or "critical")
rt._criticalDepth = math.max(0, (rt._criticalDepth or 0) - 1)
rt.trace("critical_exit", { name = exitName, depth = rt._criticalDepth })
if rt._criticalDepth == 0 then
rt._criticalName = nil
end
end
function rt.isInCritical()
return (rt._criticalDepth or 0) > 0
end
function rt.checkpoint(tag, fields)
local force = type(fields) == "table" and fields.force == true
if (rt._criticalDepth or 0) > 0 and not force then
return false
end
local payload = {
safe = true,
tag = tostring(tag or "manual"),
inCritical = (rt._criticalDepth or 0) > 0,
hits = _G.GM_HIT_COUNT or 0,
idle = rt._idleRounds,
}
if type(fields) == "table" then
for k, v in pairs(fields) do
if payload[k] == nil then
payload[k] = v
end
end
end
rt.trace("checkpoint", payload)
rt._lastCheckpointAt = os.time()
return true
end
local function trackActionVisualProgress(fp, transitioned)
if not fp then return end
local warnAt = tonumber(rt._cfg.stagnantWarnActions) or 4
local failAt = tonumber(rt._cfg.maxStagnantActions) or 8
local winSize = math.max(2, math.floor(tonumber(rt._cfg.oscillationWindow) or 8))
local hist = rt._actionFpHistory
local n = #hist
local lastFp = n >= 1 and hist[n] or nil
if lastFp and fingerprintsSimilar(fp, lastFp) then
if transitioned then
rt._stagnantActions = 0
rt._stagnantState = nil
return
end
if rt._stagnantState ~= nil and rt._stagnantState ~= rt._currentState then
rt._stagnantActions = 0
rt._stagnantState = nil
end
if rt._stagnantActions == 0 then
rt._stagnantState = rt._currentState
end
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
return
end
local matchedIdx = nil
for i = n - 1, 1, -1 do
if fingerprintsSimilar(fp, hist[i]) then
matchedIdx = i
break
end
end
hist[n + 1] = fp
if #hist > winSize then
table.remove(hist, 1)
end
if matchedIdx ~= nil then
local period = (n - matchedIdx) + 1
rt._oscillationActions = rt._oscillationActions + 1
rt._stagnantActions = 0
rt._stagnantState = nil
if warnAt > 0 and rt._oscillationActions >= math.max(3, warnAt - 1) then
rt.trace("screen_stagnant", {
kind = "oscillation",
period = period,
streak = rt._oscillationActions,
lastAction = tostring(_G.GM_LAST_PROGRESS_REASON or ""),
})
end
if failAt > 0 and rt._oscillationActions >= failAt then
rt.fail("Screen stagnant (period-" .. tostring(period) .. " oscillation x" .. tostring(rt._oscillationActions) .. ", last=" .. tostring(_G.GM_LAST_PROGRESS_REASON or "") .. ") in state " .. tostring(rt._currentState))
end
else
rt._stagnantActions = 0
rt._stagnantState = nil
rt._oscillationActions = 0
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
local autoCheckpoint = opts.autoCheckpoint
if autoCheckpoint == nil then autoCheckpoint = rt._cfg.autoCheckpoint end
local checkpointInterval = opts.checkpointIntervalSec ~= nil
and tonumber(opts.checkpointIntervalSec)
or tonumber(rt._cfg.checkpointIntervalSec)
if checkpointInterval == nil then checkpointInterval = 15 end
local safeCheckpointStates = opts.safeCheckpointStates
rt._entryState = entryState
rt._currentState = entryState
rt._round = 0
rt._idleRounds = 0
rt._noActionRounds = 0
rt._launchAttempts = 0
rt._stagnantActions = 0
rt._stagnantState = nil
rt._oscillationActions = 0
rt._actionFpHistory = {}
rt._heartbeatRound = -1
rt._heartbeatStreakStart = nil
rt._criticalDepth = 0
rt._criticalName = nil
rt._lastCheckpointAt = os.time()
local nonSafeHadAction = false
local ok, err = pcall(function()
while maxRounds <= 0 or rt._round < maxRounds do
checkStop()
rt._round = rt._round + 1
rt.trace("state_tick", { state = rt._currentState, idle = rt._idleRounds })
if autoLaunch ~= false and not _G.GM_SKIP_APP_LAUNCH
and rt._cfg.app and rt._cfg.app ~= "" then
if not rt.ensureApp(rt._cfg.app) then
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
local transitionedState = false
if not interrupted then
local prevState = rt._currentState
local prevWasSafe = isSafeCheckpointState(prevState, safeCheckpointStates)
local handler = rt._states[prevState]
if not handler then
rt.fail("Undefined state: " .. tostring(prevState))
end
local nextState = handler(rt)
local hitsAfter = _G.GM_HIT_COUNT or 0
local didActionOrHeartbeat = (hitsAfter > hitsBefore) or (rt._heartbeatRound == rt._round)
if not prevWasSafe and hitsAfter > hitsBefore then
nonSafeHadAction = true
end
if nextState and nextState ~= rt._currentState then
rt.trace("state_transition", { from = rt._currentState, to = nextState })
rt._currentState = nextState
if rt.isCaptureOnStep() then
rt.captureEvidence("state_" .. tostring(nextState), { from = prevState, to = nextState })
end
rt._idleRounds = 0
transitionedState = true
if rt._stagnantActions > 0 then
rt._stagnantActions = 0
rt._stagnantState = nil
end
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
local currIsSafe = isSafeCheckpointState(rt._currentState, safeCheckpointStates)
local justReturnedToSafeState = (prevState ~= rt._currentState) and (not prevWasSafe) and currIsSafe
if autoCheckpoint ~= false and (rt._criticalDepth or 0) == 0 and currIsSafe then
local nowTs = os.time()
local intervalElapsed = (checkpointInterval > 0) and ((nowTs - rt._lastCheckpointAt) >= checkpointInterval)
local returnedAfterAction = justReturnedToSafeState and (hitsAfter > hitsBefore or nonSafeHadAction)
if intervalElapsed or returnedAfterAction then
rt.trace("checkpoint", {
safe = true,
auto = true,
tag = returnedAfterAction and "state_return" or "interval",
inCritical = false,
hits = _G.GM_HIT_COUNT or 0,
idle = rt._idleRounds,
})
rt._lastCheckpointAt = nowTs
end
end
if currIsSafe then
nonSafeHadAction = false
end
end
local totalHitsAfter = _G.GM_HIT_COUNT or 0
local pureInterruptHeartbeat = interrupted and totalHitsAfter == hitsBefore and rt._heartbeatRound == rt._round
if (interrupted or totalHitsAfter > hitsBefore) and not pureInterruptHeartbeat then
trackActionVisualProgress(frameFp, transitionedState)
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
package.loaded["whiteout.common_anchors"] = nil
package.preload["whiteout.common_anchors"] = function(...)
local M = {}
M.POPUPS = {
modal_exit_game_cancel_orange = {
mainColor = "0xFF6600",
offsets = "131|27|0x3593F5,98|-36|0xDAE6F6,-131|36|0xFC5E02,-98|-27|0xFF6600,65|27|0xFF6600,-65|27|0xFF6600,131|-27|0x62AEFB,-33|-27|0xFF6600",
region = { 58, 722, 456, 852 },
similarity = 92,
minScore = 0.98,
fallback = false,
strictRegion = true,
tapOffset = { -51, 1 },
capture = { 720, 1280 },
attach = "center",
},
webview_customer_support_top = {
mainColor = "0x34C759",
offsets = "62|-18|0xFFFFFF,-63|-31|0x000000,-32|-12|0xA2A9B0,-63|0|0x55595C,31|0|0x38C85C,15|-31|0x34C759",
region = { 1220, 0, 1439, 130 },
similarity = 88,
tapOffset = { -1286, -7 },
attach = "top_right",
scale = "auto",
},
modal_network_reconnect_right = {
mainColor = "0x4FA5FC",
offsets = "128|0|0x13181E,-128|-31|0xCDCECF,64|-10|0x27527F,-64|0|0x3671AE,32|-31|0xFEFEFE,-128|31|0x4FA5FC,0|-180|0xC0D0E8,0|80|0x919CB3",
region = { 820, 1820, 1260, 2040 },
similarity = 92,
minScore = 0.96,
fallback = false,
tapOffset = { 0, -8 },
attach = "center",
},
game_loading_splash_logo = {
mainColor = "0xF68D67",
offsets = "-43|-34|0xFFFFFF,37|-25|0xFFFFFF,-43|58|0xF6D766,-74|46|0xF6D766,16|64|0xF5D766,-251|62|0xF6D867,-347|62|0xF6D867",
region = { 780, 400, 1020, 620 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
capture = { 1440, 3200 },
attach = "top",
},
btn_skip = {
mainColor = "0x143C83",
offsets = "-98|21|0xF2F5F7,58|-14|0x8591B3,-59|0|0x4D6193,-20|28|0xBEC3D1,-98|-21|0x38528F",
region = { 1120, 110, 1400, 395 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -20, 8 },
capture = { 1440, 3200 },
attach = "top_right",
},
btn_skip_snow = {
mainColor = "0x474C86",
offsets = "67|-10|0xFAFAFC,-22|10|0xA2A5BC,-67|-20|0xD1D2DC,44|10|0x565B8F,89|29|0x454C86,89|-49|0x464C86,44|-30|0xECECF0",
region = { 1115, 110, 1405, 405 },
similarity = 92,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, -10 },
capture = { 1440, 3200 },
attach = "top_right",
},
btn_skip_day = {
mainColor = "0x43548E",
offsets = "-74|11|0xFCFEFE,98|43|0x42548E,73|-32|0x43548E,73|11|0x6A749D,-25|54|0x43548E,24|43|0x42548E",
region = { 1109, 114, 1416, 401 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 11 },
capture = { 1440, 2560 },
attach = "top_right",
},
dialogue_next_arrow = {
mainColor = "0x617BAA",
offsets = "46|-36|0xFFFFFF,39|-7|0xAEB9D2,0|-50|0x8697BA,31|0|0xD4DBE7,23|-50|0x9BA8C6",
region = { 1251, 3031, 1369, 3144 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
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
region = { 540, 1850, 900, 2360 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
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
similarity = 94,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
attach = "center",
},
banner_chapter_reward = {
mainColor = "0x358BBF",
offsets = "160|-19|0xA0E0FE,-96|25|0x66AED9,64|-25|0x4798C8,-32|25|0x7ADDFF,-96|-25|0x59A7D4",
region = { 511, 961, 919, 1079 },
similarity = 90,
minScore = 0.95,
fallback = false,
tapOffset = { 37, 0 },
attach = "center",
},
prompt_tap_to_exit = {
mainColor = "0x222D40",
offsets = "-149|11|0xD0D0CD,112|-24|0x7B7B7A,-75|-18|0x4A4A4A,37|-18|0xA2A2A1,75|5|0x626261",
region = { 640, 2960, 800, 3055 },
similarity = 91,
minScore = 0.95,
fallback = false,
strictRegion = true,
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
prompt_troop_unlock_continue = {
mainColor = "0x5785B0",
offsets = "-188|-27|0xE1E3E6,188|0|0x294056,-94|-36|0x3D5874,94|9|0x7D838B,47|-27|0xA6A7A9",
region = { 439, 3059, 1001, 3191 },
similarity = 88,
tapOffset = { 0, 0 },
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
toast_alliance_recruit_close_x = {
mainColor = "0xF04F4F",
offsets = "39|-42|0xFBFDFF,20|41|0x9FA1A7,-29|-11|0x7A1818,-29|31|0xCA2D2D,10|-21|0xFA9489",
region = { 1264, 2474, 1406, 2621 },
similarity = 88,
tapOffset = { 0, 0 },
attach = "bottom_right",
},
modal_survey_close_x = {
mainColor = "0xDD4444",
offsets = "-25|-7|0xFEFEFE,-44|36|0xAE3030,6|22|0xB6855B,-19|36|0x876242,-44|-21|0xBA3636,6|-14|0xCD3D3D,-31|15|0xA92828",
region = { 540, 200, 650, 330 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -18, -1 },
capture = { 720, 1280 },
attach = "center",
},
modal_speedup_empty_prompt = {
mainColor = "0x4FA5FC",
offsets = "-206|-142|0x315189,206|-171|0xCEE0F0,206|57|0x2B89F1,-206|57|0x4FA5FC,155|-57|0x8EC6FD,0|-171|0xCEE0F0,-103|57|0x4FA5FC,103|57|0x4FA5FC,-150|460|0xFFB80F,150|460|0xFFB80F",
region = { 200, 820, 1240, 1850 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 613, -699 },
capture = { 1440, 2560 },
attach = "center",
},
modal_return_welcome_x = {
mainColor = "0xCAAC70",
offsets = "-60|-32|0xFFFFFF,-69|16|0xE7D8C6,0|24|0xA17C53,-26|-40|0xD8C08E,-34|16|0xB29864",
region = { 1154, 679, 1281, 801 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
capture = { 1440, 3200 },
attach = "center",
},
modal_vip_login_close_x = {
mainColor = "0x45CEED",
offsets = "-59|-75|0x43536C,9|-66|0xECFFFF,-49|-9|0x7EE5FD,-10|-9|0x4091AC,-49|-75|0x74B7CA",
region = { 1191, 906, 1349, 1059 },
similarity = 88,
tapOffset = { -20, -37 },
attach = "top_right",
},
modal_vip_login_days_close_x = {
mainColor = "0x42D3F2",
offsets = "56|14|0x44546D,7|42|0xECFFFF,28|35|0x438EA8,0|42|0x9CECFD,7|7|0x3FB6D2,42|42|0x63DAF4",
region = { 1204, 848, 1332, 976 },
similarity = 92,
minScore = 0.95,
fallback = false,
tapOffset = { 28, 14 },
attach = "center",
},
modal_promo_bundle_close_x = {
mainColor = "0x4DA8D8",
offsets = "-42|-21|0xFEFEFE,-42|7|0x334F69,-14|-28|0x8E79A1,14|-14|0x9BD3F1,-21|21|0x3A7DA7,-42|-7|0x72C0E9",
region = { 1158, 576, 1286, 702 },
similarity = 88,
tapOffset = { -14, -7 },
attach = "center",
},
arena_result_vs_badge = {
mainColor = "0x75D0F2",
offsets = "-92|66|0x572E17,-92|-40|0xFDFFFF,37|-14|0x437CA0,-73|13|0xB1EAFA,55|66|0x4B3035",
region = { 600, 1620, 845, 1810 },
similarity = 88,
tapOffset = { -18, 13 },
attach = "center",
},
modal_hire_builder_queue = {
mainColor = "0xFFB80F",
offsets = "-426|80|0x4FA5FC,256|-53|0xFBFCFE,-256|-80|0x228EFF,-341|107|0x101925,86|-107|0x3E6A8A,171|107|0xFFB80F,-170|80|0x4FA5FC,0|107|0xFFB80F",
region = { 224, 2214, 1216, 2546 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { -85, -1900 },
capture = { 1440, 3200 },
attach = "center",
},
modal_march_queue_full_header = {
mainColor = "0x6189C1",
offsets = "-114|-23|0xFFFFFF,114|-23|0x325184,-57|-12|0x4B70A2,-85|-23|0xACBCCC,85|44|0x6288C2",
region = { 544, 989, 896, 1146 },
similarity = 93,
minScore = 0.96,
fallback = false,
tapOffset = { 560, -2 },
attach = "center",
},
modal_promo_harvest_close_x = {
mainColor = "0x5896D4",
offsets = "78|-42|0xDCC58A,59|41|0x987649,49|-11|0xFFFFFF,19|-42|0x6E779D,78|10|0xC4A66A",
region = { 1149, 669, 1291, 816 },
similarity = 88,
tapOffset = { 39, 2 },
attach = "center",
},
modal_promo_carnival_close_x = {
mainColor = "0x8B3F14",
offsets = "-30|-58|0xFEFEFE,15|-36|0xDEBF8F,30|-7|0xB78651,-30|-7|0xF5E1C8,0|-58|0x6E2F0B",
region = { 1162, 688, 1278, 802 },
similarity = 88,
tapOffset = { 0, -29 },
attach = "center",
},
modal_promo_harvest_blessing_x = {
mainColor = "0x5998D3",
offsets = "-146|-7|0x1C2530,146|-15|0xFDFDFD,73|-30|0x31577D,-73|8|0x8C9094,-36|-23|0xB9B9B9,-36|8|0x44729F",
region = { 159, 674, 601, 791 },
similarity = 93,
minScore = 0.96,
fallback = false,
tapOffset = { 842, 2 },
attach = "center",
},
modal_promo_icefire_close_x = {
mainColor = "0x3C8AD8",
offsets = "224|203|0x351E1F,224|-33|0xE0ADAE,-32|169|0x354F85,128|102|0xA47397,-32|-33|0x83CEFB,32|102|0x8691C4",
region = { 520, 940, 920, 1360 },
similarity = 88,
tapOffset = { 696, -448 },
attach = "center",
},
modal_blizzard_close_x = {
mainColor = "0x88BCF2",
offsets = "53|-58|0x525D9A,-27|-58|0xEEF2F6,40|-47|0x6C8FC7,-27|23|0x74A4D8,53|34|0x535D9A,13|-24|0xBAE0F6,-27|-24|0x537CB6",
region = { 1235, 25, 1425, 290 },
similarity = 90,
minScore = 0.95,
fallback = false,
tapOffset = { -5, -22 },
attach = "top_right",
},
modal_cash_shop_header = {
mainColor = "0xC01E25",
offsets = "-64|62|0xECDAB0,-126|-38|0xC29E67,0|62|0x0B1B3F,126|36|0xC53A43,-64|0|0xDABD80",
region = { 520, 8, 920, 196 },
similarity = 88,
minScore = 0.95,
fallback = false,
tapOffset = { -620, -6 },
attach = "top",
},
modal_first_topup_close_x = {
mainColor = "0xECD0D0",
offsets = "0|-42|0x413D2F,-24|6|0xFEFEFE,-24|-42|0xFEFEFE,22|-36|0xFEFEFE,22|6|0xFEFEFE,6|-22|0xFEFEFE",
region = { 1200, 40, 1345, 290 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -2, -18 },
attach = "top_right",
},
modal_first_topup_banner = {
mainColor = "0x2A91D5",
offsets = "-370|20|0xFF8479,370|20|0x79B7E1,92|-40|0xFFFFFF,-184|-50|0x4594D6,278|-50|0x2E95DA,184|0|0x2C94DA",
region = { 520, 1620, 920, 1840 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
attach = "center",
},
modal_milestone_pack_close_x = {
mainColor = "0xFEFEFE",
offsets = "-16|-16|0xFEFEFE,16|-16|0xFEFEFE,-16|16|0xFEFEFE,16|16|0xFEFEFE,-1005|104|0xC45C5C,-1005|80|0xFFF1D1,-996|131|0xCF8F20,-96|680|0xD54C3E",
region = { 1140, 520, 1300, 740 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
capture = { 1440, 3200 },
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
mainColor = "0xECB561",
offsets = "43|-7|0x86DFFC,-21|-35|0x355F98,-43|7|0x6388C2,43|-42|0xC1F3FF,0|7|0xF6E498,11|-28|0xA1D5F6",
region = { 290, 38, 430, 190 },
similarity = 86,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, -14 },
capture = { 720, 1280 },
attach = "top",
},
hud_temp_badge_frost = {
mainColor = "0x7CB2FE",
offsets = "-75|-56|0xCAFFFF,-43|-7|0xE0D0AF,-64|-21|0x93EBFF,-21|0|0x739DD8,11|-56|0xD8FFFF,-64|0|0x96C4FF",
region = { 290, 38, 430, 190 },
similarity = 86,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -32, -28 },
capture = { 720, 1280 },
attach = "top",
},
hud_temp_badge_blizzard = {
mainColor = "0x8AECFF",
offsets = "53|-30|0x628ECB,64|14|0x82AFEE,11|-44|0xD8FFFF,32|-15|0xAFF2FF,0|14|0x9FC4F8,43|14|0x75A0E1,21|7|0x5C79A6",
region = { 284, 28, 436, 142 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 32, -16 },
capture = { 720, 1280 },
attach = "top",
},
btn_temp_info_goto_furnace = {
mainColor = "0x4184D5",
offsets = "19|33|0xFEFFFF,-4|-20|0x4184D5,-14|-7|0x4184D5,5|-7|0x4184D5,-14|-13|0x4184D5,-135|0|0x0D3D7C,-135|25|0x0F3D7C",
region = { 430, 850, 690, 1040 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -2, 2 },
capture = { 720, 1280 },
attach = "center",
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
mainColor = "0x9BD3FF",
offsets = "-68|-36|0xF8FFFF,-34|-63|0xD8D8D9,-45|9|0xC8FCFF,-68|0|0x93CCFF,-11|-9|0xB5EAFF,23|-27|0xCCFFFF",
region = { 34, 24, 172, 260 },
similarity = 90,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { -29, -14 },
capture = { 1440, 3200 },
attach = "top_left",
},
btn_chat_close_x = {
mainColor = "0x2E87C6",
offsets = "55|-10|0xD4F4F5,33|20|0x00315F,-33|-20|0x1E6BA1,44|10|0x8CC6F6,-33|20|0x1E6BA1,-11|-20|0x1E6BA1,-11|20|0x1E6BA1,22|-20|0x00315F",
region = { 560, 4, 714, 150 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 50, 1 },
capture = { 720, 1280 },
attach = "top_right",
},
btn_panel_back = {
mainColor = "0x4EA5FD",
offsets = "-28|-42|0x0D0E10,83|-49|0xFBFBFB,-83|-28|0x676767,28|-42|0xBEBEBE,0|-49|0x336AA3,110|7|0x4FA5FC",
region = { 1040, 1595, 1390, 1775 },
similarity = 88,
tapOffset = { 0, -21 },
attach = "bottom_right",
},
btn_panel_back_short = {
mainColor = "0x4FA5FC",
offsets = "0|-44|0x15212D,119|7|0x3995F5,29|-22|0xFEFEFE,-120|-22|0x4FA5FC,-30|-15|0x7B7B7B,0|-15|0x2D5E93",
region = { 1029, 1595, 1396, 1775 },
similarity = 95,
minScore = 0.99,
fallback = false,
strictRegion = true,
tapOffset = { -1, -23 },
attach = "bottom_right",
},
chapter_dialog_close = {
mainColor = "0x779AD1",
offsets = "-18|-45|0xF3F7FB,-27|9|0x9CC6F4,27|-45|0x5E7DB6,36|27|0x7090C9,27|9|0x89AEDC",
region = { 1311, 490, 1439, 709 },
similarity = 92,
minScore = 0.98,
fallback = false,
strictRegion = true,
tapOffset = { 0, -9 },
attach = "center",
},
modal_wilderness_explore_close_x = {
mainColor = "0x648ECC",
offsets = "-42|-20|0xC7DDFF,-21|15|0x9DB6DD,0|-20|0x88A3CF,-42|5|0x7598C5,-21|-20|0x6189C4,0|20|0xA8C0E5",
region = { 1220, 844, 1336, 944 },
similarity = 92,
minScore = 0.95,
fallback = false,
tapOffset = { -21, 0 },
attach = "center",
},
modal_close_x_upper = {
mainColor = "0x648DCE",
offsets = "-42|-20|0xC8DDFF,-16|-20|0x9DB8DF,-32|20|0x7596C6,-26|-10|0xB0C9EE,0|20|0x91ABD5",
region = { 1192, 912, 1332, 1048 },
similarity = 92,
minScore = 0.95,
fallback = false,
tapOffset = { -21, 0 },
attach = "center",
},
modal_shortage_close_x = {
mainColor = "0x6791CC",
offsets = "-21|-42|0xC6DCFF,-14|-21|0x9DB8DD,27|-42|0x5E85C1,0|-35|0x85A4D1,27|-14|0x6189C6",
region = { 1308, 1095, 1345, 1240 },
similarity = 91,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { -1, -14 },
attach = "center",
},
building_tab_furniture_inactive = {
mainColor = "0x44679B",
offsets = "28|-19|0xB9D5EF,-43|-10|0x7B99BF,57|37|0x406398,43|9|0x9CB8D6,-14|-19|0x5E7DAA",
region = { 294, 2999, 486, 3136 },
similarity = 92,
minScore = 0.95,
fallback = false,
tapOffset = { 0, 0 },
attach = "bottom_left",
},
building_tab_furniture_active = {
mainColor = "0x5F84BC",
offsets = "-71|47|0xD5E8FC,-57|0|0xA4BCE1,-28|-19|0x7999C8,29|19|0x8FAAD3,43|-28|0xC9DDFB",
region = { 294, 2999, 486, 3136 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { -14, 10 },
attach = "bottom_left",
},
}
M.GUIDE = {
tutorial_hand_dl = {
mainColor = "0x91684C",
offsets = "40|-84|0xDAD4C9,-44|-106|0x000000,-66|-34|0xB69D8B,40|50|0x684836,-26|-84|0xA7866C,-66|50|0xBBA99B",
region = { 0, 140, 1440, 3160 },
similarity = 91,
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
tutorial_hand_down = {
mainColor = "0xA67A5B",
offsets = "48|-67|0x040303,-64|-67|0xDDD6CA,64|66|0x744B3A,-32|66|0xBFA594,63|85|0x020202,-65|37|0xB79680",
region = { 0, 140, 1440, 3160 },
similarity = 86,
tapOffset = { 37, 210 },
attach = "auto",
},
tutorial_hand_ul = {
mainColor = "0x9B6746",
offsets = "102|71|0xCEC3B6,162|14|0xDCD4C8,130|86|0xB6AA9F,162|77|0x000000,102|-36|0xB48E74,20|71|0x604034,-62|-71|0xBB9E8A,20|-71|0xB8957D,40|36|0x855135",
region = { 60, 140, 1380, 2400 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -130, -105 },
capture = { 1440, 2560 },
attach = "center",
},
tutorial_hand_ur_emblem_info = {
mainColor = "0x956040",
offsets = "-118|19|0xDED7CB,-118|-39|0x000000,71|-77|0xBC9F8C,71|57|0x573E36,-47|-96|0xB2886A",
region = { 960, 80, 1340, 480 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 167, -133 },
capture = { 1440, 3200 },
attach = "top_right",
},
quest_scroll_icon = {
mainColor = "0xDCBEA0",
offsets = "16|32|0x856C54,-26|37|0xD4E7E4,-26|11|0xF7E1C8,11|37|0xA89B8A,-10|21|0xDDD1BE",
region = { 16, 2670, 154, 2950 },
similarity = 85,
tapOffset = { 185, 34 },
attach = "bottom_left",
},
quest_tracker_banner = {
mainColor = "0x5A94F7",
offsets = "-89|44|0xACFBFE,-89|-44|0x87D2FB,89|-44|0x5992F6,89|44|0xB0D7FB,-44|-44|0x66A3F8",
region = { 350, 2630, 610, 3000 },
similarity = 90,
tapOffset = { -180, 3 },
attach = "bottom_left",
},
chapter_header_title = {
mainColor = "0x6988BC",
offsets = "120|-31|0xFFFFFF,-120|16|0x314364,60|23|0x546D99,-120|-31|0xB5B7BB,-60|-8|0x496089",
region = { 561, 490, 879, 704 },
similarity = 90,
minScore = 0.94,
fallback = false,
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
region = { 1000, 2240, 1360, 2490 },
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
btn_build_bottom_v2 = {
mainColor = "0x4FA5FC",
offsets = "-199|-44|0x4FA5FC,199|-44|0x4FA5FC,0|-13|0x15181D,50|-31|0x31689F,-100|-25|0x4FA5FC,-50|-7|0x448FDC",
region = { 620, 2960, 820, 3090 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, 11 },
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
mainColor = "0xFFB80F",
offsets = "-228|-63|0xFFB80F,228|-63|0xFFB80F,-171|62|0xFFB710,171|62|0xFFB710,-114|-47|0xFFB80F,114|-47|0xFFB80F,-57|62|0xFFB710,57|62|0xFFB710,0|-135|0x1B4370",
region = { 46, 2311, 714, 2514 },
similarity = 90,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
capture = { 1440, 2560 },
attach = "bottom_left",
},
icon_upgrade_cancel_red = {
mainColor = "0xFF6600",
offsets = "-14|-21|0xFFFFFF,28|14|0x7C8199,-28|14|0x752B23,28|-35|0xFF9961,-28|-42|0xFE2408,7|-28|0xA91E02",
region = { 1250, 1950, 1390, 2660 },
similarity = 88,
tapOffset = { 0, -14 },
attach = "bottom_right",
},
btn_building_header_upgrade = {
mainColor = "0x4FA6FC",
offsets = "0|-32|0x6288C2,-106|64|0x0A48A3,25|23|0xFCFCFC,-102|53|0x4EA4FC,101|-7|0x4FA5FC,-77|-7|0x4FA5FC",
region = { 1040, 1620, 1400, 1840 },
similarity = 88,
minScore = 0.85,
fallback = false,
tapOffset = { -1, 23 },
attach = "bottom_right",
},
btn_furniture_upgrade_blue = {
mainColor = "0x4EA8FD",
offsets = "38|30|0x0D0F12,-39|30|0xFEFEFE,19|-15|0x2A5684,19|8|0xA3A3A4,-20|-15|0x3F86CF,-77|-22|0x4FA5FC",
region = { 1040, 1840, 1400, 2090 },
similarity = 88,
tapOffset = { 0, 49 },
attach = "bottom_right",
},
btn_furniture_build_blue = {
mainColor = "0x4FA5FC",
offsets = "19|8|0x11151C,-39|45|0xFDFDFD,38|30|0x787878,-20|0|0x3A7BBE,38|0|0x214164,-77|-7|0x4FA5FC",
region = { 1040, 1840, 1400, 2090 },
similarity = 88,
tapOffset = { 0, 64 },
attach = "bottom_right",
},
btn_furniture_build_blue_720p = {
mainColor = "0x5DA9FC",
offsets = "-108|-40|0xFFFFFE,-54|-32|0xE2DCD1,-144|0|0x5FAAFC,-108|0|0x62ABFC,-72|0|0x62ABFC,-18|0|0x5FAAFC,-126|0|0x60AAFC",
region = { 1090, 1852, 1370, 2020 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { -78, 8 },
attach = "bottom_right",
},
btn_furniture_action_blue = {
mainColor = "0x65A3F6",
offsets = "32|-7|0x181818,-10|-29|0xC17D47,-32|-7|0xEFE097,32|-36|0x3C6295,-42|-15|0x804425",
region = { 1070, 1940, 1225, 2145 },
similarity = 88,
tapOffset = { 62, -50 },
attach = "bottom_right",
},
btn_furniture_next_blue = {
mainColor = "0x4EA5FD",
offsets = "80|-12|0x2D3A4C,-53|-25|0xFCFCFC,53|-25|0x7F7F7F,-27|-12|0x3877B9,-107|36|0x4FA5FC,-107|-61|0x4FA5FC",
region = { 1050, 1870, 1390, 2125 },
similarity = 88,
tapOffset = { 0, -10 },
attach = "bottom_right",
},
btn_survivor_assign_plus_green = {
mainColor = "0x89FA4E",
offsets = "87|86|0x119531,37|54|0xFEFEFE,87|11|0x38BD61,62|54|0xB1B1B1,-13|75|0x23B452,25|22|0x515151",
region = { 864, 2630, 1034, 2855 },
similarity = 90,
tapOffset = { 36, 43 },
attach = "bottom",
},
btn_survivor_assigned_minus = {
mainColor = "0xFF6600",
offsets = "-53|75|0x7B7187,-13|25|0xFEFEFE,13|37|0x000000,53|75|0xB5210C,53|-25|0xFFB597",
region = { 371, 2630, 569, 2865 },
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
signal_hud_survivor_vacant = {
mainColor = "0xFF1E1F",
offsets = "24|34|0x3A577D,-24|34|0x2A4263,0|-21|0xF61B1B,-8|-7|0xFF1E1F,8|-7|0xFF1E1F,0|-7|0xFF1E1F,0|-14|0xFF1E1F",
region = { 684, 0, 806, 91 },
similarity = 88,
minScore = 0.90,
fallback = false,
strictRegion = true,
tapOffset = { -125, 18 },
capture = { 1440, 2560 },
attach = "top",
},
signal_hud_survivor_vacant_glow = {
mainColor = "0xFF27A6",
offsets = "17|31|0x3170FF,43|-19|0x2A4263,9|-19|0xF48BFF,26|0|0x7BDAFF,9|0|0xFF3DED,0|31|0x2B46B9,-26|-13|0x3057F5",
region = { 684, 0, 811, 86 },
similarity = 88,
minScore = 0.90,
fallback = false,
strictRegion = true,
tapOffset = { -119, 20 },
capture = { 1440, 2560 },
attach = "top",
},
survivors_panel_overview_marker = {
mainColor = "0xD97471",
offsets = "-362|-49|0xA7BEE6,361|-49|0xA7BEE6,-181|29|0xA7BEE6,180|29|0xA7BEE6,0|29|0x863630,-91|-49|0xA7BEE6,90|-49|0xA7BEE6,271|-10|0xA7BEE6",
region = { 555, 975, 650, 1065 },
similarity = 93,
minScore = 0.97,
fallback = false,
strictRegion = true,
tapOffset = { 0, -10 },
capture = { 1440, 2560 },
attach = "center",
},
signal_hud_survivor_arrive_card = {
mainColor = "0x1C7ACD",
offsets = "-127|150|0x91573C,-101|0|0xE2E5E9,51|150|0x31435D,51|75|0xD8A463,-25|75|0x8FA0BC,-152|75|0x727989,-76|75|0x411D1D,-50|150|0xAFB5C2",
region = { 0, 489, 316, 731 },
similarity = 88,
minScore = 0.88,
fallback = false,
strictRegion = true,
tapOffset = { -50, 75 },
capture = { 1440, 2560 },
attach = "top_left",
},
modal_survivor_arrive_banner = {
mainColor = "0x8B9EB9",
offsets = "306|-178|0x2D313C,306|178|0xEBF9FE,-306|-178|0x474851,-306|178|0xC9DDEF,-76|178|0x814B2A,-153|-89|0x9B8884,0|-178|0x743E1D,306|0|0xB5C3D5",
region = { 244, 294, 1136, 826 },
similarity = 88,
minScore = 0.90,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
capture = { 1440, 2560 },
attach = "center",
},
}
M.DAILY = {
mail_screen_header = {
mainColor = "0x00315E",
offsets = "-54|-31|0xFFFFFF,27|-24|0x969696,54|-12|0xCCCCCD,-41|13|0x494E57,0|-24|0x28384B",
region = { 256, 65, 274, 255 },
similarity = 95,
minScore = 0.98,
fallback = false,
strictRegion = true,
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
mail_tab_inactive_red_dot = {
mainColor = "0xFF3939",
offsets = "41|40|0x6B9FD9,41|-24|0x00315E,14|-8|0xFEFEFE,27|-16|0xB72F3F,-14|-16|0x79B1EF,27|8|0xEE2F2F",
region = { 80, 275, 1170, 410 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -84, 43 },
capture = { 1440, 3200 },
attach = "top",
},
hud_btn_7day_checkin = {
mainColor = "0xE8955B",
offsets = "-25|-72|0x5CCBE8,17|-36|0x1F1C20,26|-72|0x368BBA,-25|-36|0x7E534C,9|-18|0xF8D7BF",
region = { 1235, 360, 1410, 1180 },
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
attach = "center",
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
mainColor = "0x4472A4",
offsets = "-178|66|0xE0F0F3,106|66|0xE1F0F3,-107|13|0x537BA7,106|-40|0xE1F0F3,35|13|0xB2C6D6,-178|-40|0xE0F0F3,-36|66|0xE0F0F3",
region = { 660, 175, 780, 390 },
similarity = 94,
minScore = 0.98,
fallback = false,
strictRegion = true,
tapOffset = { -36, 13 },
capture = { 1440, 3200 },
attach = "top",
},
modal_alliance_welcome_banner = {
mainColor = "0xFFDA56",
offsets = "-131|59|0x2689CD,130|78|0xFFFFFF,97|0|0xFFDA56,130|39|0x42AAE8,-98|0|0xFFDA56,65|49|0x2689CD,-33|78|0xFFFFFF,-33|0|0xFFDA56",
region = { 164, 579, 561, 721 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 130, 403 },
capture = { 720, 1280 },
attach = "center",
},
modal_alliance_switch_close_x = {
mainColor = "0x476887",
offsets = "27|-195|0xE3EDFB,20|117|0xBECBDB,0|-117|0xA8B6C9,-28|78|0xE3EDFB,13|0|0x778CA4,-28|0|0x637C96,-28|-78|0xE3EDFB",
region = { 164, 1314, 271, 1786 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 1117, -1176 },
capture = { 1440, 2560 },
attach = "center",
},
btn_alliance_join_green = {
mainColor = "0x26B756",
offsets = "29|-37|0xFFFFFF,-116|-73|0x25B756,116|24|0x25B555,0|-12|0x0F2414,-116|24|0x25B756",
region = { 995, 950, 1365, 2950 },
similarity = 88,
tapOffset = { 0, -24 },
attach = "right",
},
btn_alliance_help_tile = {
mainColor = "0x00DBFD",
offsets = "29|-74|0xBE5B46,-58|-74|0x22649E,0|-59|0xFEDCC3,58|-30|0x76A0C9,29|-30|0xF8976F",
region = { 732, 2090, 926, 2380 },
similarity = 88,
tapOffset = { 201, -57 },
attach = "top_right",
},
btn_alliance_chest_tile = {
mainColor = "0x03DAFD",
offsets = "-43|-74|0xD27416,29|-119|0x4E7FA9,-87|-15|0xFAFEF9,-87|-119|0x08529C,-15|-89|0x5496FF",
region = { 732, 1290, 926, 1580 },
similarity = 88,
tapOffset = { 172, -52 },
attach = "top_right",
},
btn_alliance_tech_tile = {
mainColor = "0x02DAFD",
offsets = "86|59|0x032F48,86|-45|0xE4EBF3,-15|44|0x7493B6,43|44|0x20ACC6,86|14|0x07549E",
region = { 732, 1780, 926, 2110 },
similarity = 88,
tapOffset = { 244, 2 },
attach = "top_right",
},
alliance_help_screen_header = {
mainColor = "0x00315E",
offsets = "113|31|0xFFFFFF,-85|10|0xB0B1B1,113|-31|0x586678,56|31|0xC9C9CA,85|0|0x091D37,-28|41|0x00325E,-56|-42|0x00325F",
region = { 152, 55, 496, 283 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { -239, 0 },
attach = "top_left",
},
alliance_help_screen_header_16x9 = {
mainColor = "0x00315F",
offsets = "107|40|0xFFFFFF,-107|48|0x022D57,80|-8|0x0A1930,53|8|0x00315F,80|8|0x072242,-27|48|0x032B52,80|40|0x022D56",
region = { 164, 19, 496, 141 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, 16 },
capture = { 1440, 2560 },
attach = "top_left",
},
btn_alliance_help_all_green = {
mainColor = "0x29B859",
offsets = "-107|39|0xFFFFFF,213|65|0x26B756,107|39|0x0E1E12,-213|-39|0x25B756,-107|-13|0xA6A8A6",
region = { 404, 2964, 1036, 3141 },
similarity = 88,
tapOffset = { 0, 12 },
attach = "bottom",
},
alliance_chest_screen_header = {
mainColor = "0x12416D",
offsets = "115|31|0x4D545D,-115|-32|0x103960,29|-11|0x343C4A,86|-32|0x0F3559,57|21|0x123352,-86|31|0x143E65,0|31|0x112D4B",
region = { 150, 55, 500, 285 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
attach = "top_left",
},
alliance_chest_screen_header_16x9 = {
mainColor = "0xF9D23D",
offsets = "-34|52|0x88C4FF,11|52|0x5A4C57,11|-10|0x07BAD0,-11|0|0xC07E25,-6|42|0xFEF9B6",
region = { 79, 524, 174, 795 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -8, 13 },
capture = { 1440, 2560 },
attach = "top_left",
},
btn_alliance_chest_claim_all_green = {
mainColor = "0x26B757",
offsets = "-101|28|0xFFFFFF,203|83|0x26B757,101|14|0x0D2012,-203|-28|0x26B757,51|41|0x787978",
region = { 417, 2957, 1023, 3148 },
similarity = 88,
tapOffset = { 0, 28 },
attach = "bottom",
},
btn_alliance_chest_claim_green = {
mainColor = "0x25B756",
offsets = "-26|-10|0xFEFEFE,50|-38|0x0E2113,25|-19|0xB2B2B2,-102|-66|0x26B757,-51|-47|0x1B7738",
region = { 1047, 1320, 1368, 2650 },
similarity = 88,
tapOffset = { 0, -28 },
attach = "right",
},
alliance_chest_tab_gifts_inactive = {
mainColor = "0x2E68A0",
offsets = "-92|25|0xB5DBFF,69|0|0x7BA3CF,-46|25|0x4679AE,-69|-35|0x2E69A2,0|25|0x96BEE5",
region = { 914, 740, 1206, 996 },
similarity = 88,
tapOffset = { 0, 0 },
attach = "top_right",
},
alliance_chest_tab_loot_inactive = {
mainColor = "0x2F69A2",
offsets = "105|37|0xB5DBFF,-210|62|0x2E69A2,210|-38|0x2E69A2,-105|-38|0x2E69A2,-105|62|0x2E69A2,210|62|0x2E69A2",
region = { 74, 709, 696, 881 },
similarity = 90,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { -20, 12 },
capture = { 1440, 2560 },
attach = "top_left",
},
alliance_tech_screen_header = {
mainColor = "0x0D2E57",
offsets = "103|23|0xFFFFFF,-77|-23|0x929497,77|-23|0xD0D1D1,-103|15|0x646973,-52|15|0xB7B8B8",
region = { 200, 65, 440, 255 },
similarity = 93,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
attach = "top_left",
},
alliance_tech_screen_header_16x9 = {
mainColor = "0x147DCB",
offsets = "59|-36|0xFFFFFF,98|92|0x0D63B3,-39|92|0x0C5FB1,117|-55|0x0C6DBE,-39|-55|0x107DCC,117|19|0x0C6BBB,-39|37|0x197DCA",
region = { 1174, 194, 1426, 431 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 39, 19 },
capture = { 1440, 2560 },
attach = "top_right",
},
alliance_tech_recommend_thumb = {
mainColor = "0x01C028",
offsets = "30|32|0xFFFFFE,15|-32|0x7B8CA8,-31|-32|0x0D457D,-16|24|0x47D060,-16|-16|0xBDC2CE",
region = { 80, 820, 1360, 2950 },
similarity = 86,
tapOffset = { 87, 90 },
attach = "center",
},
btn_alliance_shop_tile = {
mainColor = "0x00DAFC",
offsets = "-112|-16|0xE83933,-64|48|0x125798,-48|-64|0xF5F7F6,-128|32|0x7C9EC1,-128|-64|0x5CE0FC",
region = { 48, 1780, 274, 2120 },
similarity = 88,
tapOffset = { 135, 0 },
attach = "top_left",
},
btn_alliance_territory_tile = {
mainColor = "0x00DAFC",
offsets = "-71|-47|0xAD1831,-100|62|0xFCFCF8,-43|62|0x06539B,-71|0|0x7B8BB8,-29|-47|0xE3424E,14|62|0x00DAFC,14|-63|0x00DAFC",
region = { 69, 1639, 261, 1846 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 157, 2 },
capture = { 1440, 3200 },
attach = "top_left",
},
alliance_territory_screen_marker = {
mainColor = "0x1A171B",
offsets = "-181|-160|0xB2CCE9,181|-120|0x465985,181|120|0x83868D,-181|160|0x505463,0|-160|0x31333B,0|160|0x0F1836,-181|0|0x77777E",
region = { 434, 944, 976, 1426 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
capture = { 1440, 3200 },
attach = "top",
},
btn_alliance_territory_warehouse = {
mainColor = "0x99BDE7",
offsets = "98|-31|0xFFFFFF,-99|0|0x7090BB,-50|-52|0x98BCE7,73|31|0xDCF5FD,24|0|0x53709C,-50|21|0x98BCE7,49|-52|0x98BCE7",
region = { 1089, 634, 1396, 781 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -3, -10 },
capture = { 1440, 3200 },
attach = "top_right",
},
alliance_warehouse_modal_marker = {
mainColor = "0x5192CE",
offsets = "-235|-14|0xCE5B46,141|-56|0x7EDDFB,94|27|0xEDD67D,-141|41|0x66B5E3,141|41|0x1B5E91,-94|-56|0x5FA9DC,-47|55|0xDAE6F7",
region = { 124, 909, 686, 1096 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -47, -3 },
capture = { 1440, 3200 },
attach = "center",
},
btn_alliance_war_tile = {
mainColor = "0x00DBFD",
offsets = "-104|16|0xD97E16,-59|-16|0x04519B,-30|47|0xE8FCFB,-74|16|0xA0AECD,-119|-47|0x00DBFD,-119|78|0x07DAFC,0|-47|0x00DBFD",
region = { 59, 1364, 256, 1571 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 148, 13 },
capture = { 1440, 3200 },
attach = "top_left",
},
alliance_war_screen_marker = {
mainColor = "0x1E6BA1",
offsets = "0|32|0xCEEDFE,-46|-32|0x2D88C8,35|-43|0x297DB9,0|21|0x91B5D2,-46|21|0x2E87C6,46|43|0x2D86C5,46|0|0x297DB9",
region = { 1279, 139, 1439, 291 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
capture = { 1440, 3200 },
attach = "top_right",
},
btn_alliance_war_auto_join = {
mainColor = "0x4EA5FD",
offsets = "-199|-96|0x305581,199|-96|0xBFD7F1,-149|57|0x4FA5FC,199|57|0x4FA5FC,100|38|0xFEFEFE,-100|-39|0x386194,-50|57|0x152A41",
region = { 364, 2889, 956, 3136 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 60, 53 },
capture = { 1440, 3200 },
attach = "bottom",
},
auto_rally_setting_marker = {
mainColor = "0x16B33B",
offsets = "-319|-46|0xCBDBEF,318|0|0x2255AF,159|-23|0x5C7389,-160|23|0x16B33B,-239|-12|0x16B33B,79|23|0x16B43B,-80|-12|0x16B43B",
region = { 119, 1489, 1046, 1651 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -3, 0 },
capture = { 1440, 3200 },
attach = "center",
},
btn_auto_rally_enable_blue = {
mainColor = "0x4FA5FC",
offsets = "-256|53|0xDAE6F6,256|-53|0x4FA5FC,-128|-53|0x4EA5FD,128|53|0x4FA5FC,128|-53|0x4FA5FC,-128|53|0x4FA5FC,256|53|0x4FA5FC",
region = { 544, 2489, 1296, 2671 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 85, 0 },
capture = { 1440, 3200 },
attach = "center",
},
city_buff_screen_marker = {
mainColor = "0x4EC2F4",
offsets = "-93|91|0x504155,-112|-19|0xCAEEFE,-37|73|0xBFAD8D,-56|128|0x387B9D,19|55|0x74ACD5,-131|128|0x6FD3FD,-131|36|0x5EB1DE",
region = { 59, 514, 301, 751 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -56, 54 },
capture = { 1440, 3200 },
attach = "top_left",
},
btn_qq_daily_todo_claim_green = {
mainColor = "0x1FFF6D",
offsets = "35|-26|0xFF1E1F,18|9|0xFEFFFE,-17|43|0x01AB3A,-26|-26|0x3E4B6B,44|34|0x0CC84D,35|-9|0xDD1610,-26|9|0x1FFF6C",
region = { 740, 1280, 880, 2120 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 9, 9 },
capture = { 1440, 3200 },
attach = "left",
},
btn_city_embassy_help_bubble = {
mainColor = "0xCE8700",
offsets = "-105|114|0xFAF9F4,-15|85|0x16A932,-105|14|0x999F95,-60|29|0xEF9479,-75|71|0xA8624F,15|114|0xC4D1DA,-30|43|0xFFD6BE",
region = { 979, 2819, 1181, 3011 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -45, 57 },
capture = { 1440, 3200 },
attach = "bottom_right",
},
hud_chief_avatar_top_left = {
mainColor = "0xEFC0AB",
offsets = "26|-52|0x231C1D,39|39|0x5787B8,-52|-52|0x715048,-39|52|0x90B5D8,-13|26|0xBA8575,52|-26|0xC7D6F2,39|52|0x2D4A79",
region = { 14, 15, 195, 330 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -8, -13 },
capture = { 1440, 3200 },
attach = "top_left",
},
player_main_screen_marker = {
mainColor = "0xFBC916",
offsets = "163|-392|0x9FB9E8,163|-147|0x232A63,-27|-294|0xEAAE97,136|-294|0x8F6B62,27|-392|0xFEDDCC,27|-196|0x7897B8,163|0|0x232A63",
region = { 139, 1784, 476, 2366 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 57, -221 },
capture = { 1440, 3200 },
attach = "center",
},
player_troops_overview_marker = {
mainColor = "0x315D9D",
offsets = "201|-12|0xC9E9FE,-151|-35|0x82B6DB,100|46|0x325D9D,-51|-35|0x5C8AB9,-202|46|0x325D9D,100|-46|0x325D9D,-101|35|0x325D9D",
region = { 29, 499, 626, 661 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -8, 0 },
capture = { 1440, 3200 },
attach = "top_left",
},
trap_special_building_icon = {
mainColor = "0x8CC8FC",
offsets = "92|-92|0x2C395F,138|23|0xFEFEFE,-23|-115|0x808DA6,46|-46|0x3F5990,138|-161|0x8FC9FE,46|-161|0x8DC8FD,115|-46|0xD1D9EA",
region = { 69, 669, 361, 961 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 46, -69 },
capture = { 1440, 3200 },
attach = "top_left",
},
trap_cooldown_timer_marker = {
mainColor = "0xFF5A0D",
offsets = "-195|89|0xC9E5FF,-195|-53|0x13436E,117|89|0xC9E5FF,117|-53|0xC9E5FF,-78|89|0xC9E5FF,-78|-35|0xC9E5FF,78|18|0xCAE5FF",
region = { 364, 664, 836, 896 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -39, 18 },
capture = { 1440, 3200 },
attach = "top_left",
},
alliance_duel_tab_icon = {
mainColor = "0xF14B45",
offsets = "-35|58|0x0F56C6,-35|0|0xFAF8F3,-18|-34|0xA8A492,69|58|0x33649A,0|47|0x543F2D,69|-34|0x336499,-18|0|0x287DD9",
region = { 964, 324, 1191, 486 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 2, 17 },
capture = { 1440, 3200 },
attach = "top_right",
},
alliance_duel_screen_marker = {
mainColor = "0x831C16",
offsets = "214|-235|0xD5AA6A,214|235|0x8285AD,43|-176|0xFFFFFF,214|0|0xFEDD94,-128|235|0x8A81AC,43|176|0x60171D,-128|-176|0xE0BB72",
region = { 464, 1064, 976, 1756 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 43, 0 },
capture = { 1440, 3200 },
attach = "center",
},
alliance_shop_screen_header = {
mainColor = "0x1BACED",
offsets = "103|-35|0xFFFFFF,-103|-35|0x2D4652,-52|-9|0x8B9AA7,26|-52|0x107FC0,52|17|0x3C6A7F",
region = { 155, 55, 485, 280 },
similarity = 88,
strictRegion = true,
tapOffset = { 0, -18 },
attach = "top_left",
},
alliance_shop_screen_header_16x9 = {
mainColor = "0x23BDF9",
offsets = "114|-53|0x105E8A,-114|-75|0x0B8CB5,28|-21|0xFFFFFF,-114|11|0x3CE2FE,57|-43|0x179DDF,-28|-75|0x1075B1,114|11|0x25BFF9",
region = { 159, 9, 511, 161 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, -32 },
capture = { 1440, 2560 },
attach = "top_left",
},
alliance_shop_confirm_header = {
mainColor = "0x6086BE",
offsets = "107|8|0xFFFFFF,-107|25|0x2E4F7F,53|0|0xCED2DA,-80|-26|0x4B6B9B,-53|34|0x5175AB",
region = { 554, 1184, 886, 1311 },
similarity = 93,
minScore = 0.96,
fallback = false,
tapOffset = { 0, 0 },
attach = "center",
},
btn_alliance_shop_buy_coin = {
mainColor = "0xFFB80F",
offsets = "-19|-49|0x527BA7,47|-59|0xE5EEF6,56|-29|0x604918,19|-39|0x7EA5CA,37|-78|0xD99D0A",
region = { 490, 1975, 720, 2125 },
similarity = 88,
tapOffset = { 131, -39 },
attach = "center",
},
alliance_shop_item_1h_research = {
mainColor = "0xEB8F00",
offsets = "147|-142|0x325D94,129|0|0x9FD8F8,55|-142|0x0C0D0D,147|-71|0x6A9CC9,19|-35|0xFDCBA3",
region = { 60, 520, 1380, 2850 },
similarity = 88,
tapOffset = { 71, 179 },
attach = "center",
},
alliance_shop_item_5m_build = {
mainColor = "0x88D36C",
offsets = "-32|10|0x090902,-11|-52|0x325C92,0|-41|0xF0FBFB,32|0|0x6BA4C8,-43|-31|0x4B813C",
region = { 60, 520, 1380, 2850 },
similarity = 90,
tapOffset = { 29, 177 },
attach = "center",
},
alliance_shop_item_1h_build = {
mainColor = "0x5EB0F6",
offsets = "54|-72|0x1D1D1B,32|-83|0x365E94,86|-10|0xA2DBFA,0|-52|0x818EA0,32|-21|0x5E3B17",
region = { 60, 520, 1380, 2850 },
similarity = 90,
tapOffset = { 83, 146 },
attach = "center",
},
alliance_shop_tab_weekly_inactive = {
mainColor = "0x6BA0D9",
offsets = "235|-43|0x0E2E59,-235|71|0x6B9FD8,-59|42|0xF3F5F8,117|71|0x6B9FD9,0|57|0x34689E,-176|-43|0x11335E",
region = { 734, 3014, 1426, 3199 },
similarity = 90,
minScore = 0.95,
fallback = false,
tapOffset = { 0, 19 },
attach = "bottom_right",
},
events_regular_screen_header = {
mainColor = "0x123E69",
offsets = "-102|-16|0xFFFFFF,101|-23|0x838790,50|30|0xC7C7C8,-77|30|0x4C535D,76|0|0x0F1723",
region = { 160, 150, 485, 275 },
similarity = 88,
tapOffset = { -3, -1 },
attach = "top_left",
},
events_regular_screen_header_16x9 = {
mainColor = "0x1377E7",
offsets = "63|7|0xFFE3C3,16|14|0x873606,32|-7|0x8BB5FA,63|-21|0x336399,16|21|0xAD602D,16|-7|0xBED8FF",
region = { 72, 88, 191, 196 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 30, 5 },
capture = { 720, 1280 },
attach = "top_left",
},
btn_event_claim_green = {
mainColor = "0x26B757",
offsets = "26|43|0xD6D6D6,-27|43|0x0D160F,106|-11|0x26B857,-107|-11|0x26B756,-107|75|0x25B756",
region = { 960, 1200, 1360, 2950 },
similarity = 88,
tapOffset = { -1, 31 },
attach = "right",
},
btn_event_claim_green_16x9 = {
mainColor = "0xFF1E1F",
offsets = "-93|87|0x24B554,13|87|0xF4E0C1,-53|87|0x05831D,-93|0|0x26B757,13|0|0xDA160F,-40|37|0x25B756,0|74|0x129A32",
region = { 1140, 850, 1365, 2460 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -135, 42 },
capture = { 1440, 2560 },
attach = "right",
},
event_tab_inactive_red_dot = {
mainColor = "0xFF1E1F",
offsets = "-20|-19|0x336499,19|-19|0x0D1C40,14|5|0x7A4460,-5|-19|0xAF2E39,4|-19|0xDC150D",
region = { 120, 324, 1325, 408 },
similarity = 88,
tapOffset = { -167, 54 },
attach = "top",
},
event_tab_inactive_red_dot_16x9 = {
mainColor = "0xFF1E1F",
offsets = "-18|21|0x336399,13|-13|0x0D1C40,-5|-4|0xFF1E1F,0|-4|0xFF1E1F,0|-9|0xFF1E1F,4|-4|0xFF1E1F",
region = { 60, 80, 665, 158 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -87, 25 },
capture = { 720, 1280 },
attach = "top",
},
event_milestone_chest_glow = {
mainColor = "0xECC833",
offsets = "60|-89|0x5E281D,60|53|0xAD8D39,-45|53|0xC0BB83,-15|-54|0x8D5629,60|-18|0xF5B645,15|-18|0xFFFF7C",
region = { 150, 2560, 1300, 2860 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 15, -8 },
capture = { 1440, 3200 },
attach = "bottom",
},
ranked_event_svs_stage_marker = {
mainColor = "0xF0BA2D",
offsets = "-296|-19|0x2C73CD,-148|-96|0x656185,99|-96|0xF9F6B0,-148|57|0xE2BE99,99|19|0xAB7D1F,-197|-19|0x2EA6CD,0|-77|0xD7A639",
region = { 794, 1454, 1381, 1701 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -101, -22 },
capture = { 1440, 3200 },
attach = "center",
},
ranked_event_turntable_marker = {
mainColor = "0x2A90B9",
offsets = "-55|199|0xF5FBFE,110|170|0x72ADDB,-110|-29|0x1C4664,-83|85|0xAFDEF5,110|28|0x58809E,28|199|0x44A5CA,55|-29|0x3D617F",
region = { 549, 1514, 891, 1866 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 85 },
capture = { 1440, 3200 },
attach = "center",
},
hazard_turntable_paid_spin_yellow = {
mainColor = "0xFFB90E",
offsets = "-196|-60|0xFFB80F,196|-60|0xFFB80E,-49|-60|0xFFFFFF,-147|60|0xFFB80F,147|60|0xFFB80F,98|-30|0xFFB80F,0|45|0xB68830",
region = { 104, 2949, 686, 3151 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
capture = { 1440, 3200 },
attach = "bottom_left",
},
btn_alliance_tech_donate_blue = {
mainColor = "0x50A6FD",
offsets = "-19|14|0x0D0D0D,37|34|0xFEFEFE,0|7|0x2E5F95,-37|55|0x3D7FC3,0|48|0x20354C",
region = { 897, 2352, 1143, 2463 },
similarity = 88,
tapOffset = { 0, 65 },
attach = "bottom_right",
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
region = { 1009, 2560, 1346, 2740 },
similarity = 92,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 30, -24 },
attach = "center",
},
missions_tab_daily_inactive = {
mainColor = "0x3F6398",
offsets = "-82|32|0xBDD7F0,81|32|0x708EB8,27|32|0x8BA6C8,-28|32|0x5373A2,108|24|0xA0BCD9",
region = { 1009, 2560, 1346, 2670 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 2, 24 },
attach = "center",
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
region = { 848, 100, 952, 318 },
similarity = 88,
tapOffset = { 32, 0 },
attach = "top",
},
vip_screen_header = {
mainColor = "0x0673E8",
offsets = "-85|-111|0x9AE2FD,29|-97|0x51A6FC,-71|-28|0x377ED3,-28|-69|0xFFFFFF,29|0|0x084A9D,-28|-28|0x2963BD,-56|0|0x0B76E9",
region = { 1140, 260, 1380, 620 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
capture = { 1440, 2560 },
attach = "top_right",
},
btn_vip_daily_points_red = {
mainColor = "0xF1521E",
offsets = "-30|-16|0x1885C5,-60|48|0xFEF0D8,60|-8|0xFF1E1F,30|8|0x743405,-30|24|0xC7350A,0|8|0xCAA154,-60|-16|0x174798",
region = { 1140, 440, 1380, 740 },
similarity = 86,
minScore = 0.94,
fallback = false,
strictRegion = true,
tapOffset = { -5, 61 },
capture = { 1440, 2560 },
attach = "top_right",
},
signal_hud_mail_badge_v2 = {
mainColor = "0xFF3A3A",
offsets = "3|30|0x587FBC,-15|30|0xFFFFFF,3|9|0xBC0F14,-4|9|0x78496D,-8|0|0xE02626",
region = { 1338, 2654, 1396, 2736 },
similarity = 88,
tapOffset = { -48, 63 },
attach = "bottom_right",
},
signal_hud_mail_badge_v3 = {
mainColor = "0xFE3A3A",
offsets = "-22|-5|0x90B5F5,29|23|0x345585,22|0|0x840417,-22|23|0x587FBC,36|-16|0xFC7A7A",
region = { 1316, 2638, 1430, 2732 },
similarity = 88,
tapOffset = { -31, 56 },
attach = "bottom_right",
},
signal_hud_7day_calendar_red = {
mainColor = "0x11C5F9",
offsets = "46|-13|0xFF1E1F,-47|79|0xF7F1BF,46|92|0x636475,35|40|0xC7956F,-24|40|0xA25735",
region = { 1255, 360, 1426, 1300 },
similarity = 88,
tapOffset = { -9, 38 },
attach = "top_right",
},
login_gifts_free_header = {
mainColor = "0x23478D",
offsets = "-142|-78|0xFFFFFF,142|-89|0xA2C3EF,107|-22|0x0E0F14,-107|0|0x152A5A,-107|-44|0x8A8B8D",
region = { 37, 522, 473, 683 },
similarity = 88,
tapOffset = { -165, -437 },
attach = "top_left",
},
btn_login_gift_free_glow = {
mainColor = "0xFFD867",
offsets = "68|18|0x445373,-68|-4|0x9B6F94,34|-4|0xFFFFE6,-34|-7|0xFFFC97,68|0|0x8C6253",
region = { 169, 1260, 391, 3050 },
similarity = 88,
tapOffset = { -2, -102 },
attach = "left",
},
btn_login_gift_day1_free = {
mainColor = "0x277BDB",
offsets = "-75|90|0xD6B7F3,74|72|0x2C2631,-75|-54|0x7C3ABD,0|72|0x5EC0F8,-75|18|0xA977DC",
region = { 159, 1284, 398, 1518 },
similarity = 86,
tapOffset = { -1, 17 },
attach = "left",
},
missions_tab_growth_inactive_red = {
mainColor = "0xFF3939",
offsets = "-52|-40|0x406398,31|0|0xBD181E,21|24|0x2B303D,-52|24|0x496B9F,-10|-8|0xF35A5A,-10|8|0xCB1313",
region = { 819, 2244, 966, 2366 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -183, -53 },
capture = { 1440, 2560 },
attach = "center",
},
harvest_feast_screen_header = {
mainColor = "0xB03F35",
offsets = "172|-24|0xFFFFFF,69|24|0xBDAAA8,-103|-32|0x90745F,-68|32|0xCE5543,172|16|0x362819",
region = { 149, 152, 566, 274 },
similarity = 88,
tapOffset = { 27, -1 },
attach = "top_left",
},
btn_harvest_feast_back = {
mainColor = "0xC67D2E",
offsets = "-72|-37|0xFFF5DF,-12|-74|0xE1B992,24|-9|0x642F0E,-48|-74|0x85532F,-72|0|0xD6924B",
region = { 2, 146, 168, 282 },
similarity = 88,
tapOffset = { -24, -39 },
attach = "top_left",
},
harvest_feast_tab_menu_inactive = {
mainColor = "0xED8139",
offsets = "-124|106|0xBFBFBF,124|93|0x483A3A,-62|53|0xA36B79,31|66|0x953217,124|0|0x833A3A",
region = { 84, 329, 466, 511 },
similarity = 88,
tapOffset = { 0, 58 },
attach = "top_left",
},
btn_harvest_feast_use_all = {
mainColor = "0xF33B35",
offsets = "-105|124|0xFBFBFB,-15|124|0x92908C,-105|15|0xD5A95E,-45|31|0x34190C,-60|93|0xB14E14",
region = { 50, 2292, 248, 2498 },
similarity = 88,
tapOffset = { -49, 57 },
attach = "bottom_left",
},
harvest_feast_tab_pass_red = {
mainColor = "0xDE8C4E",
offsets = "-104|41|0x3B1B1B,52|41|0xEFEFEF,104|-55|0x833B3B,-52|0|0xF6C07F,-78|27|0xE6463F",
region = { 554, 326, 878, 511 },
similarity = 88,
tapOffset = { -51, 6 },
attach = "top",
},
harvest_feast_pass_free_glow = {
mainColor = "0xE17922",
offsets = "-80|22|0x5AA8EC,80|7|0xFFFF9E,40|22|0x2A5899,-40|-3|0x84501F,-80|7|0xFDB957",
region = { 272, 1440, 528, 3120 },
similarity = 88,
tapOffset = { 0, 106 },
attach = "left",
},
hf_tab_wish_house_red = {
mainColor = "0xFF1E1F",
offsets = "-163|99|0x487B9F,-46|113|0xEDEDED,-116|0|0x833A3A,-186|57|0xE9CC44,-140|85|0xAFB4B9",
region = { 500, 319, 1300, 508 },
similarity = 88,
tapOffset = { -164, 68 },
attach = "top",
},
hf_subtab_commissions_red = {
mainColor = "0xFF1E1F",
offsets = "-44|39|0xAAC7E7,-44|-24|0xFFFFD8,14|0|0xE8A68B,7|-24|0xDA382A,-8|0|0xD5150D",
region = { 1316, 494, 1426, 609 },
similarity = 88,
tapOffset = { -206, 41 },
attach = "top_right",
},
btn_hf_commission_claim_green = {
mainColor = "0x25B756",
offsets = "50|53|0xFAFAFA,0|43|0x0D1D11,-25|43|0xA8A8A8,-100|-11|0x25B756,75|75|0x0F912E",
region = { 990, 950, 1345, 2900 },
similarity = 88,
tapOffset = { 0, 32 },
attach = "right",
},
hf_subtab_wish_red = {
mainColor = "0x0681FD",
offsets = "20|-28|0xFA1C1C,-21|-35|0xFFFFD8,20|21|0x17426B,20|7|0xBBBEAB,-7|-14|0x34A6FD",
region = { 409, 489, 516, 601 },
similarity = 88,
tapOffset = { -196, 28 },
attach = "top_left",
},
btn_hf_wish_ticket_x1 = {
mainColor = "0x0B89CC",
offsets = "69|-18|0xEFEFE8,41|19|0x535959,-28|0|0x44DAF5,27|0|0xA6A6A2,-42|31|0x3BA3B9,-14|19|0x256A95",
region = { 624, 2729, 811, 2828 },
similarity = 92,
tapOffset = { 16, -32 },
attach = "bottom",
},
hf_wish_milestone_10_ready = {
mainColor = "0x1981C1",
offsets = "-128|94|0x7FD8FF,42|-31|0x6D4121,-128|-31|0x799BB0,42|47|0xF8D2A9,-22|-15|0xBA7D4C,-43|79|0x98AFBF",
region = { 224, 1094, 496, 1301 },
similarity = 90,
tapOffset = { 12, 9 },
attach = "top_left",
},
signal_hud_red_packet = {
mainColor = "0xEFAF23",
offsets = "43|46|0x273751,-43|-46|0xF8FFFE,-43|12|0x92928E,-11|23|0xB6351E,0|-35|0xE97158",
region = { 1150, 2745, 1310, 2915 },
similarity = 88,
tapOffset = { -2, -5 },
attach = "bottom_right",
},
chat_red_packet_card = {
mainColor = "0xF24216",
offsets = "78|-20|0xFFE48D,-78|82|0x481709,78|123|0xF07D3C,20|61|0x962A0D,-20|-41|0xB2AB7C",
region = { 895, 2520, 1155, 2790 },
similarity = 88,
tapOffset = { -45, 36 },
attach = "bottom_right",
},
btn_red_packet_open_orange = {
mainColor = "0xF06A4B",
offsets = "-107|134|0xC85533,-53|27|0xFFFFFF,107|134|0xC05F43,107|-80|0xFC9464,53|27|0x2D1511",
region = { 550, 1930, 890, 2270 },
similarity = 88,
tapOffset = { 0, 27 },
attach = "center",
},
modal_red_packet_close_x = {
mainColor = "0xFFBF19",
offsets = "-39|-56|0xFBF8D6,20|-56|0x9B5D33,29|-18|0xC4A788,-29|-28|0xE6853E,-20|-47|0xFFEB42",
region = { 1160, 780, 1310, 925 },
similarity = 88,
tapOffset = { 0, -19 },
attach = "top_right",
},
}
M.EXPLORATION = {
explore_hub_header = {
mainColor = "0x164672",
offsets = "-68|-25|0xFFFFFF,13|-44|0x9DA1A6,-28|-13|0x6E7179,40|-31|0x111A26,-68|-37|0xCECECF",
region = { 164, 40, 356, 270 },
similarity = 92,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -14, -25 },
attach = "top_left",
},
explore_hub_header_720p = {
mainColor = "0x174A78",
offsets = "-43|-38|0xFFFFFF,-43|28|0x8EADE5,43|37|0x9ABCF5,32|9|0x0C2F55,-11|-38|0xD2D2D2,43|-29|0x144471,0|37|0x96B4ED,-32|37|0xBBD1FF",
region = { 76, 4, 226, 141 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -18, -31 },
capture = { 720, 1280 },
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
explore_idle_chest_720p = {
mainColor = "0x25B756",
offsets = "-48|15|0xFEFEFE,25|35|0x0B8C28,-12|35|0x23B351,-73|0|0x25B756,-73|30|0x25B756,25|5|0x25B756,-24|-5|0x26B757",
region = { 532, 822, 700, 908 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -24, 15 },
capture = { 720, 1280 },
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
offsets = "-107|52|0x4DA4FB,107|41|0x4FA5FC,-27|21|0xFEFEFE,-107|-10|0x4FA5FC,80|-10|0x4FA5FC,53|41|0x4FA5FC,0|-60|0x3B221C,-80|-60|0x3B221C",
region = { 366, 920, 690, 1110 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 25 },
capture = { 720, 1280 },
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
mainColor = "0x4FA5FC",
offsets = "53|21|0xFEFEFE,-80|-10|0x4FA5FC,107|-10|0x4FA5FC,-53|41|0x4FA5FC,0|52|0x4EA4FC,0|-60|0x3B221C,-80|-60|0x3B221C,80|-60|0x3B221C",
region = { 30, 920, 354, 1110 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 46, 25 },
capture = { 720, 1280 },
attach = "center",
},
explore_battle_defeat_banner = {
mainColor = "0x4FA5FC",
offsets = "-320|178|0x162647,320|178|0x162647,80|30|0xFEFEFE,-240|0|0x4FA5FC,320|-60|0x162647,-80|118|0x4FA5FC,240|60|0x4FA5FC",
region = { 540, 2070, 900, 2360 },
similarity = 90,
minScore = 0.95,
fallback = false,
tapOffset = { 0, 54 },
attach = "center",
},
explore_battle_defeat_return_city = {
mainColor = "0x3493F5",
offsets = "-202|-168|0x162747,201|-144|0x8BC3FD,-151|-24|0x4FA5FC,151|0|0x3593F6,50|-96|0xFDFDFD,-101|-120|0x4FA5FC,201|-72|0x4EA6FD,-202|-96|0x4FA5FC",
region = { 94, 2129, 691, 2431 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 60, -70 },
capture = { 1440, 3200 },
attach = "center",
},
explore_combat_pause_btn = {
mainColor = "0x0C77EA",
offsets = "-37|-73|0xFFF4CF,24|-97|0x8FDBFD,-61|-12|0x4FA5FC,24|0|0x0A4DB3,0|-48|0x598FDA,-73|-48|0x4FA5FC",
region = { 35, 1800, 215, 2030 },
similarity = 90,
minScore = 0.95,
fallback = false,
tapOffset = { -24, -48 },
capture = { 1440, 2560 },
attach = "bottom_left",
},
explore_combat_auto_btn = {
mainColor = "0xFFB80F",
offsets = "-37|23|0xFFFFFF,50|69|0xD57547,-37|-23|0xFFF17F,-12|69|0xEF923C,50|-23|0xFDBF26,-50|58|0xF4A727",
region = { 1228, 1620, 1408, 1835 },
similarity = 90,
minScore = 0.95,
fallback = false,
tapOffset = { 0, 23 },
capture = { 1440, 2560 },
attach = "bottom_right",
},
}
M.HERO = {
hero_list_header = {
mainColor = "0x003563",
offsets = "100|31|0xFFFFFF,-100|-7|0xBABABB,-50|37|0x63676E,50|18|0x07203A,-25|-13|0x424449",
region = { 164, 40, 486, 270 },
similarity = 88,
tapOffset = { 0, 12 },
attach = "top_left",
},
btn_hero_recruit_entry = {
mainColor = "0x4FA5FC",
offsets = "98|66|0x142336,-196|77|0x4FA5FC,-98|44|0xFEFEFE,-49|0|0x2D6095,196|-11|0x4FA5FC",
region = { 416, 2974, 1012, 3144 },
similarity = 92,
minScore = 0.95,
fallback = false,
tapOffset = { 6, 32 },
capture = { 1440, 3200 },
attach = "bottom",
},
btn_hero_recruit_entry_right = {
mainColor = "0x4FA5FC",
offsets = "-241|-63|0x003563,240|105|0x0674E8,-121|42|0xFEFEFE,180|-42|0x9AE5FF,-241|105|0x47A0FA,60|105|0x479FFB,-61|105|0x479FFB,-121|-63|0x003563",
region = { 719, 2914, 1426, 3181 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, 31 },
capture = { 1440, 3200 },
attach = "bottom_right",
},
hero_card_recruitable_green = {
mainColor = "0x55C40B",
offsets = "89|7|0x48A70A,76|-7|0x55C40B,-13|-4|0x55C40B,89|-7|0x54C40A,76|4|0x55C40B,-13|7|0x48A70A",
region = { 24, 180, 696, 1120 },
similarity = 90,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 37, -98 },
capture = { 720, 1280 },
attach = "top",
},
hero_list_red_dot = {
mainColor = "0xFF1E1F",
offsets = "0|-22|0x0D457D,20|-20|0x0D457D,22|0|0x0D457D,20|28|0x0D457D,-24|-20|0x0D457D,0|-10|0xFF1E1F,-10|0|0xFF1E1F,10|0|0xFF1E1F,0|10|0xFF1E1F",
region = { 280, 180, 1420, 2200 },
similarity = 91,
minScore = 1.0,
fallback = false,
strictRegion = true,
tapOffset = { -162, 252 },
attach = "top",
},
hero_recruit_screen_marker = {
mainColor = "0x1671CF",
offsets = "132|-36|0xFFFFFF,-132|9|0x5FB0FD,66|-9|0xADD3FE,-66|36|0x679DE0,-66|-36|0x116ECD",
region = { 42, 1834, 458, 1980 },
similarity = 88,
minScore = 0.95,
fallback = false,
tapOffset = { 0, -7 },
attach = "bottom_left",
},
hero_recruit_screen_marker_v2 = {
mainColor = "0x1772CD",
offsets = "139|-39|0xFFFFFF,-139|-20|0x4292E5,-69|-49|0x106DCB,-69|29|0x1B76CF,69|-49|0x3383DA,69|19|0x499BEB",
region = { 31, 1826, 469, 1984 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, -10 },
attach = "bottom_left",
},
btn_recruit_free_green = {
mainColor = "0x26B757",
offsets = "40|44|0xFFFFFF,-61|-45|0xB2D794,80|-45|0x09792A,-81|44|0x25B756,40|-23|0x6B865A,0|-45|0xD9FAB4",
region = { 220, 2220, 560, 3140 },
similarity = 88,
tapOffset = { -3, -1 },
attach = "bottom_left",
},
btn_recruit_silver_key_multi = {
mainColor = "0xFFB90E",
offsets = "39|-6|0x1A1613,-39|-12|0x7E8387,65|19|0xEBEBE5,-26|-12|0x946B09,39|19|0xDA9D0F,-39|25|0x5A4E25",
region = { 955, 2300, 1150, 2420 },
similarity = 92,
tapOffset = { 10, -30 },
attach = "bottom_right",
},
btn_recruit_gold_key_multi = {
mainColor = "0xFFB90E",
offsets = "32|6|0x21201F,-43|0|0x858074,32|-6|0xEFEFE8,-22|6|0xA87A07,-32|-19|0xFBE16F,-32|25|0xD0950A",
region = { 940, 3025, 1140, 3135 },
similarity = 92,
tapOffset = { -1, -30 },
attach = "bottom_right",
},
btn_recruit_silver_key_x1 = {
mainColor = "0xFFB80F",
offsets = "49|-19|0xEFEFE8,-38|-13|0xA1A3A5,62|26|0xF7A21E,-25|19|0xFFB80F,12|-26|0xFFB80F,24|26|0xF7A21E,62|0|0xFFB80F",
region = { 296, 2306, 484, 2426 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 7, -31 },
attach = "bottom_left",
},
btn_recruit_silver_key_x2 = {
mainColor = "0xFFB80F",
offsets = "63|21|0x3B2B0D,47|-21|0xEFEFE8,-47|28|0xF39627,-16|-14|0xA1A2A4,-47|-28|0xFFB80F,16|-28|0xFFB80F",
region = { 951, 2301, 1174, 2429 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 8, -35 },
attach = "bottom_right",
},
btn_recruit_gold_key_x1 = {
mainColor = "0xFFB80F",
offsets = "17|-5|0xEFEFE8,26|0|0x835D0E,-26|10|0xEA783A,-9|-11|0xF0D56B,43|-26|0xFFB80F,-26|-26|0xFFB80F,9|-26|0xFFB80F,43|5|0xFAA919",
region = { 125, 1175, 260, 1265 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 6, -24 },
capture = { 720, 1280 },
attach = "bottom_left",
},
btn_hero_key_confirm_yellow = {
mainColor = "0xFFB80F",
offsets = "198|-106|0xDAE6F6,-198|-106|0x94B2C4,-198|106|0xFFB80F,198|106|0xFDA922,-98|-26|0xFFCF5D,-50|106|0xFFB80F,148|0|0xFFB80F",
region = { 396, 1652, 1044, 2048 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, 50 },
attach = "center",
},
hero_detail_tab_attr = {
mainColor = "0x79B1EE",
offsets = "-46|52|0x224267,-185|-17|0xE1EFF2,0|52|0x6B9FD8,-93|-17|0xE1EFF2,-139|52|0xE1EFF2",
region = { 560, 2354, 856, 2481 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { -402, 54 },
capture = { 1440, 2560 },
attach = "bottom_left",
},
hero_detail_tab_attr_3tab = {
mainColor = "0x1A3656",
offsets = "-21|69|0xFFFFFF,85|-42|0x234368,85|69|0x1A3657,-85|-42|0x224267,-64|14|0x131F32,64|14|0x1A3657,-85|69|0x1A3656",
region = { 194, 2459, 466, 2646 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, 14 },
capture = { 1440, 3200 },
attach = "bottom",
},
hero_detail_next_arrow = {
mainColor = "0x5CAFF2",
offsets = "-48|-8|0x3C6A8E,-16|-40|0xBCEEF2,16|-40|0x5886AF,-48|-32|0x5099D2,0|-8|0x8CCEF2",
region = { 1276, 1996, 1404, 2126 },
similarity = 88,
tapOffset = { -16, -9 },
attach = "bottom_right",
},
hero_detail_next_arrow_720p = {
mainColor = "0x5FB2F3",
offsets = "-30|13|0x3D6C8E,-24|-27|0xBDF0F5,18|-34|0x6699C0,-12|20|0x5180A4,12|20|0x5F8EB6,18|-7|0x6395BB",
region = { 624, 652, 719, 758 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -6, -7 },
capture = { 720, 1280 },
attach = "bottom_right",
},
btn_hero_story_icon = {
mainColor = "0x345C7F",
offsets = "-26|-50|0xE1F7FF,-26|0|0x8DA4B7,-9|0|0xBAD0DC,26|-50|0xE1F7FF,-35|-13|0x4E6E8B,26|0|0x829AAE,-18|-13|0xCCE2EC",
region = { 1265, 25, 1425, 295 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -2, -30 },
capture = { 1440, 3200 },
attach = "top_right",
},
btn_hero_story_red = {
mainColor = "0xFF1E1F",
offsets = "-54|49|0xE1F7FF,18|59|0x355D7F,-18|59|0xA6BCCB,-9|-9|0xD6150C,-45|20|0x628099,9|-19|0xF31A19",
region = { 1319, 0, 1439, 280 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -48, 35 },
capture = { 1440, 2560 },
attach = "top_right",
},
modal_hero_story_close_x = {
mainColor = "0xA3723F",
offsets = "-36|-35|0xF4E8CE,-18|34|0x7A4F23,18|34|0x96592C,36|-35|0xF4E8CD,18|-18|0xA3713E,-18|-18|0xA3723F,-27|17|0x9C6A3A",
region = { 1239, 600, 1371, 836 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, -1 },
capture = { 1440, 3200 },
attach = "center",
},
hero_story_tab_red_dot = {
mainColor = "0xFF1E1F",
offsets = "-38|-39|0xF3E8CD,-38|39|0x998471,28|39|0x141015,0|-20|0xDD140E,9|-10|0xFF1E1F,9|0|0xFF1E1F",
region = { 340, 1950, 1320, 2200 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -113, 40 },
capture = { 1440, 2560 },
attach = "center",
},
btn_hero_detail_recruit_blue = {
mainColor = "0x4FA5FC",
offsets = "-110|-55|0x224267,110|-68|0x4BBE66,-107|-79|0x4BBE66,115|-79|0x4BBE66,-110|40|0x4FA5FC,110|40|0x4FA5FC,83|-14|0x6EB4FC,-55|13|0x4FA5FC,28|27|0xFEFEFE",
region = { 189, 984, 531, 1168 },
similarity = 90,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 33, 21 },
capture = { 720, 1280 },
attach = "bottom",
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
offsets = "-16|17|0x4FA5FC,11|17|0x173A71,-16|-5|0x94CDFD,0|-5|0xFF1E1F,3|0|0xFF1E1F,-4|0|0xFF1E1F",
region = { 475, 1045, 538, 1112 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -147, 31 },
capture = { 720, 1280 },
attach = "bottom",
},
hero_starup_btn_red_dot = {
mainColor = "0xFF1E1F",
offsets = "-106|100|0x4FA5FC,0|100|0x193F78,-66|38|0xFFFFFF,-106|0|0x9BE3FE,-80|75|0x3578C0,0|50|0x0B4AAA,-13|100|0x2A8BF1",
region = { 1154, 1654, 1336, 1826 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -63, 50 },
capture = { 1440, 2560 },
attach = "bottom_right",
},
hero_starup_btn_red_dot_720p = {
mainColor = "0xFF1E1F",
offsets = "-55|52|0x2B5D96,-31|22|0x8390A3,0|59|0x26476E,-55|15|0x3E71A5,0|30|0x35689E,-31|59|0x245493,8|0|0xFF1E1F",
region = { 562, 809, 681, 924 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -23, 30 },
capture = { 720, 1280 },
attach = "bottom_right",
},
hero_detail_tab_attr_red = {
mainColor = "0xFF1E1F",
offsets = "-21|21|0xE0F0F3,21|-21|0x224267,5|11|0xCE6C6B,0|-21|0x9AA4B1,-5|11|0xCB3D36",
region = { 649, 2989, 741, 3081 },
similarity = 90,
tapOffset = { 540, -650 },
attach = "bottom_left",
},
hero_starup_screen_header = {
mainColor = "0x496A8E",
offsets = "-160|-47|0xFFFFFF,96|-47|0xFFFFFF,-96|9|0x496A8E,96|28|0xFFFFFF,-160|28|0xFFFFFF,-64|-47|0xFFFFFF",
region = { 804, 300, 1196, 560 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -32, -9 },
capture = { 1440, 2560 },
attach = "center",
},
hero_starup_bar_full_green = {
mainColor = "0x4BBE66",
offsets = "62|24|0x153150,-63|32|0x224267,-63|-24|0x4BBE66,47|-24|0x4BBE66,-32|16|0x4BBE66,31|8|0x4BBE66",
region = { 864, 2069, 1071, 2191 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -248, 215 },
capture = { 1440, 2560 },
attach = "bottom",
},
hero_detail_tab_skill_red = {
mainColor = "0xFF1E1F",
offsets = "16|21|0x74ABE7,-21|-21|0x224267,11|-5|0x992C3F,-11|16|0x8D7397,0|16|0xCF170D",
region = { 850, 2999, 1421, 3091 },
similarity = 90,
tapOffset = { -200, 65 },
attach = "bottom_right",
},
hero_detail_tab_skill_active_red = {
mainColor = "0xFF1E1F",
offsets = "-21|26|0xD8E6E9,21|26|0x224267,-5|5|0xCE5A52,16|-6|0xD0312B,11|0|0xE01712",
region = { 1329, 2999, 1421, 3091 },
similarity = 90,
tapOffset = { -295, 70 },
attach = "bottom_right",
},
btn_hero_skill_upgrade_blue = {
mainColor = "0x4FA5FC",
offsets = "36|20|0x111213,-36|27|0xFEFEFE,0|40|0x3168A0,18|40|0x9A9CA0,-71|-13|0x54A7FC,18|-6|0x204063",
region = { 602, 2767, 838, 2876 },
similarity = 90,
tapOffset = { 0, 52 },
attach = "bottom",
},
btn_hero_drill_camp_entry = {
mainColor = "0x2788F1",
offsets = "-85|-91|0xFEFEFE,85|-26|0x4FA5FC,-85|0|0x2788F1,-43|-26|0x4FA5FC,43|0|0x2788F2,21|-26|0x4FA5FC,-43|-104|0x4FA5FC",
region = { 234, 2994, 506, 3171 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -5, -75 },
capture = { 1440, 3200 },
attach = "bottom_left",
},
hero_drill_screen_marker = {
mainColor = "0xFCCD4D",
offsets = "317|69|0x646E87,181|-23|0x787F92,91|69|0x69728A,272|-12|0x717A8E,181|69|0x677088,91|-23|0x798093,-45|69|0x6A738A",
region = { 734, 2024, 1276, 2186 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 136, 23 },
capture = { 1440, 3200 },
attach = "bottom",
},
btn_hero_drill_empty_plus = {
mainColor = "0x172D47",
offsets = "-49|28|0xD3D4D6,-35|-14|0xACAEB2,-7|35|0xC0C1C3,-49|0|0x172D47,7|-14|0x172D48,-42|42|0x1A2D44,-49|-14|0x172D48",
region = { 320, 2320, 1380, 2530 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -21, 14 },
capture = { 1440, 3200 },
attach = "bottom",
},
hero_detail_tab_equip_locked = {
mainColor = "0x224267",
offsets = "-14|29|0xFFFFFF,-28|22|0x496B91,-28|-29|0x224267,27|-29|0x224267,27|29|0x224267,27|0|0x224267",
region = { 1329, 2962, 1436, 3076 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -188, 66 },
capture = { 1440, 3200 },
attach = "bottom_right",
},
}
M.AUTOLOOP = {
signal_hud_mail_badge = {
mainColor = "0xCE3A46",
offsets = "-7|-8|0xE9636A,-37|37|0x7E9CCB,-37|52|0xE3E8F3,-28|52|0x587FBC",
region = { 1330, 2635, 1430, 2750 },
similarity = 86,
tapOffset = { -82, 82 },
attach = "bottom_right",
},
signal_hud_hero_red = {
mainColor = "0xFF1E1F",
offsets = "10|0|0xFF1F1F,0|9|0xFF1E1F,0|-11|0xEA1714,-25|25|0xFFFFFF,25|25|0x5277AE",
region = { 379, 2969, 481, 3066 },
similarity = 88,
tapOffset = { -55, 57 },
attach = "bottom_left",
},
signal_hud_vip_red = {
mainColor = "0xFF1E1F",
offsets = "-31|-20|0x79A7ED,0|15|0xA75A7F,19|5|0xD2170D,-31|20|0x6289C1,13|-10|0xEA1815",
region = { 1069, 75, 1148, 268 },
similarity = 88,
strictRegion = true,
tapOffset = { -146, 17 },
attach = "top",
},
signal_hud_missions_badge = {
mainColor = "0xFD3939",
offsets = "31|22|0xB1C8ED,13|22|0x1D4B7B,26|-4|0x9B111F,26|18|0x517CBD,-5|15|0xDAB99A",
region = { 92, 2684, 166, 2738 },
similarity = 86,
tapOffset = { -20, 43 },
attach = "bottom_left",
},
signal_hud_missions_badge_v2 = {
mainColor = "0xFF3A3A",
offsets = "10|26|0x349EFF,-32|26|0xF6DCC1,-16|-11|0x7F0318,5|-11|0xA86290,0|16|0xD21516",
region = { 89, 2654, 181, 2744 },
similarity = 86,
tapOffset = { -56, 56 },
attach = "bottom_left",
},
signal_hud_7day_red = {
mainColor = "0xFD1E1E",
offsets = "-100|114|0x89ABF3,0|114|0x525559,-43|71|0xFBCCAC,-100|43|0xCEF6FF,-43|100|0xC0733A",
region = { 1235, 360, 1415, 1180 },
similarity = 88,
tapOffset = { -53, 62 },
attach = "top_right",
},
signal_hud_explore_red = {
mainColor = "0xFF1E1F",
offsets = "-10|11|0x5276AF,14|-10|0xCC1B14,-3|14|0x8C577B,-3|7|0xEB1915",
region = { 156, 2982, 222, 3048 },
similarity = 86,
tapOffset = { -65, 65 },
attach = "bottom_left",
},
signal_hud_bag_red = {
mainColor = "0xFF1E1F",
offsets = "28|-25|0x729CDA,-28|6|0xFFFFFF,28|25|0x5276AF,7|12|0xAC2F36,14|-12|0xD8160D",
region = { 600, 2965, 720, 3075 },
similarity = 88,
tapOffset = { -45, 55 },
attach = "bottom",
},
signal_hud_events_regular_red = {
mainColor = "0xFF1E1F",
offsets = "-64|0|0x8ECDDB,-46|54|0x54C43E,0|45|0xE29D33,-27|18|0x5B8795,-9|63|0x9B592D",
region = { 1272, 348, 1415, 488 },
similarity = 88,
tapOffset = { -42, 34 },
attach = "top_right",
},
signal_hud_events_regular_red_16x9 = {
mainColor = "0xFF1E1F",
offsets = "5|40|0xD3E1FE,-34|30|0x52BD3D,0|20|0xE09D33,-23|10|0x87B5C0,5|0|0xFF1E1F,0|5|0xFF1E1F",
region = { 626, 97, 719, 184 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -20, 29 },
capture = { 720, 1280 },
attach = "top_right",
},
signal_hud_harvest_feast_red = {
mainColor = "0xFC8B1F",
offsets = "54|26|0x492316,-9|26|0xD53931,-18|-4|0xE8C442,65|-44|0xFF1E1F",
region = { 1030, 340, 1425, 1300 },
similarity = 84,
tapOffset = { 15, -8 },
attach = "top_right",
},
}
M.CITY_OPS = {
hud_btn_bag = {
mainColor = "0x4D70A6",
offsets = "-37|40|0xFFFFFF,-25|-27|0xA9B5CB,36|66|0x5276AF,36|-40|0x5276AF,0|53|0xE7E9EE",
region = { 524, 2984, 691, 3166 },
similarity = 88,
tapOffset = { 0, 15 },
attach = "bottom",
},
modal_overview_close_x = {
mainColor = "0x648ECD",
offsets = "-23|46|0xC5DCFF,23|16|0x9EB6DC,-38|-15|0x6288C2,23|46|0xAFC5EB,-30|16|0x7896C4",
region = { 1314, 1284, 1431, 1401 },
similarity = 93,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, 15 },
attach = "center",
},
modal_upgrade_close_x = {
mainColor = "0x6891CE",
offsets = "-19|-49|0xC9DDFF,-29|-10|0x98B3DB,37|-59|0x628CCB,37|19|0x6590CD,18|-30|0x6087C0",
region = { 1250, 720, 1405, 1015 },
similarity = 88,
tapOffset = { 0, -20 },
attach = "center",
},
btn_furnace_drawer_upgrade = {
mainColor = "0x0762CC",
offsets = "-29|-63|0xFEFEFE,116|-72|0x4FA5FC,29|-54|0x393B40,-116|0|0x0762CD,29|-27|0xBBBCBF",
region = { 1059, 2000, 1416, 2220 },
similarity = 88,
tapOffset = { 0, -30 },
attach = "bottom_right",
},
btn_prereq_goto_blue = {
mainColor = "0x1D80EE",
offsets = "-120|-31|0xFEFEFE,-48|-31|0x101722,24|-83|0x5697C5,-168|-72|0x4FA5FC,-24|-52|0x285582",
region = { 1020, 2000, 1390, 2900 },
similarity = 88,
strictRegion = true,
tapOffset = { -30, -30 },
attach = "bottom_right",
},
btn_prereq_goto_blue_720p = {
mainColor = "0x268AF0",
offsets = "-53|-28|0xF25050,71|-28|0xFDFDFD,18|-33|0x4FA5FC,0|-38|0x9AE7FF,-35|-5|0xC8D7ED,36|0|0x2C8EF2,89|-5|0x4FA5FC",
region = { 462, 620, 700, 1140 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 54, -19 },
capture = { 720, 1280 },
attach = "bottom_right",
},
btn_building_radial_upgrade = {
mainColor = "0x5F8EDA",
offsets = "-61|-30|0xE5FEFF,-61|29|0x608FD8,-9|19|0xB9D8E7,-52|-10|0x507AB7,9|-49|0x5F8FD9,-52|10|0x5B89D2,-35|29|0x5F8ED9",
region = { 580, 1880, 1080, 2290 },
similarity = 90,
minScore = 0.95,
fallback = false,
tapOffset = { -26, -10 },
attach = "center",
},
btn_building_radial_train = {
mainColor = "0x5F8FD9",
offsets = "53|50|0xE7FDFF,-53|-25|0x5E5559,-40|75|0x547CB9,40|-25|0x81B1FA,-13|75|0xB7D4E4",
region = { 885, 1965, 1040, 2075 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, 20 },
attach = "right",
},
btn_modal_upgrade_blue = {
mainColor = "0x4FA5FC",
offsets = "-217|-32|0xDAE6F6,-318|9|0xDAE6F6,-352|41|0xFFB80F,217|54|0x4FA5FC,-108|54|0x4FA5FC,108|-10|0x64B0FC,54|54|0x4FA5FC,-217|43|0x4FA5FC",
region = { 680, 1860, 1370, 2240 },
similarity = 90,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 5, 61 },
capture = { 1440, 2560 },
attach = "center",
},
barracks_screen_marker = {
mainColor = "0x6FA5C9",
offsets = "-15|116|0x4B5562,-60|-116|0x80B3DD,60|-116|0x7CADD6,60|58|0x80858D,0|58|0xA9ADB3,-60|-29|0x74ABCD,60|-29|0x6DA1C5",
region = { 1199, 1020, 1401, 1480 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
capture = { 1440, 2560 },
attach = "right",
},
barracks_training_progress_bar = {
mainColor = "0x27598D",
offsets = "-340|-39|0xFFFFFF,340|-49|0x152E46,170|-59|0x0D0D0D,-170|-78|0x36637C,255|0|0x27598D,-255|0|0x27598D,-85|0|0x27598D,85|0|0x27598D",
region = { 331, 1700, 1314, 2120 },
similarity = 90,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, -39 },
capture = { 1440, 2560 },
attach = "bottom",
},
btn_troop_train_blue = {
mainColor = "0x4FA5FC",
offsets = "-114|48|0xCD9021,228|-64|0x4FA5FC,114|48|0xFEFEFE,-228|-64|0x4FA5FC,-228|64|0x4FA5FC,228|64|0x4FA5FC,-114|-64|0x4FA5FC,114|-64|0x4FA5FC",
region = { 726, 2150, 1394, 2514 },
similarity = 90,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
capture = { 1440, 2560 },
attach = "bottom_right",
},
bag_screen_marker = {
mainColor = "0x00325F",
offsets = "-191|-56|0xEAF8FB,190|-56|0x6397C8,95|-14|0x2E6DAD,-96|0|0x9FBCD3,190|55|0x6398C8",
region = { 24, 130, 591, 461 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
attach = "top_left",
},
bag_screen_stats_icon = {
mainColor = "0x2E69B6",
offsets = "36|36|0xFFFFFF,-34|70|0x00315F,46|-22|0x2E69B6,-34|24|0x2E69B6,12|70|0x2E69B6,-34|-10|0x2E69B6",
region = { 1280, 20, 1439, 275 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
attach = "top_right",
},
bag_tab_other_red = {
mainColor = "0xFF1E1F",
offsets = "-184|91|0x6397C8,-92|52|0xF7F7FA,-184|-13|0x366998,0|91|0x6397C8,-138|52|0xA7B6D2",
region = { 1134, 274, 1426, 451 },
similarity = 88,
tapOffset = { -102, 41 },
attach = "top_right",
},
btn_bag_use_blue = {
mainColor = "0x4EA4FB",
offsets = "-48|14|0x111E2D,192|-71|0x4FA5FC,-192|-71|0x4EA5FD,48|-42|0xFEFEFE,144|43|0x4FA5FC",
region = { 724, 950, 1296, 2600 },
similarity = 88,
tapOffset = { 0, 0 },
attach = "center",
},
modal_speedup_header = {
mainColor = "0x294C7D",
offsets = "-114|31|0xFFFFFF,114|31|0xA4ACBF,114|-31|0x577EBF,-114|-42|0xC2D8F9,-57|0|0x47699C,57|-42|0xA4BFEC,57|20|0x6189C1",
region = { 44, 844, 396, 991 },
similarity = 92,
minScore = 0.96,
fallback = false,
tapOffset = { 0, 0 },
attach = "center",
},
btn_speedup_oneclick_blue = {
mainColor = "0x4EA5FC",
offsets = "49|59|0x0F131B,-196|89|0x4FA5FC,-98|30|0xEAEAEA,196|-30|0x4FA5FC,0|44|0x2F6399",
region = { 421, 2076, 1019, 2289 },
similarity = 88,
tapOffset = { 0, 30 },
attach = "center",
},
btn_speedup_use_blue = {
mainColor = "0x4DA0F5",
offsets = "50|31|0x142337,-202|-63|0x4FA5FC,201|-63|0x4EA5FD,-151|62|0x4FA5FC,201|62|0x4AA1FB",
region = { 706, 1861, 1319, 2084 },
similarity = 88,
tapOffset = { 0, 0 },
attach = "center",
},
btn_upgrade_bottom_right_blue = {
mainColor = "0x53A7FC",
offsets = "-149|-8|0x98DCFE,-37|16|0x28313A,149|56|0x4FA5FC,37|56|0x3F83CA,0|40|0x656565",
region = { 836, 2946, 1304, 3084 },
similarity = 88,
tapOffset = { 0, 24 },
attach = "bottom_right",
},
btn_furnace_sheet_back = {
mainColor = "0x4C9FF6",
offsets = "-31|-18|0x0F151E,123|-35|0x96E6FC,-124|34|0x4EA5FD,30|-26|0x336AA3,123|34|0x3A96F6",
region = { 1016, 1576, 1409, 1780 },
similarity = 88,
tapOffset = { 0, 0 },
attach = "bottom_right",
},
btn_furnace_sheet_back_720p = {
mainColor = "0x4FA5FC",
offsets = "85|21|0x174696,43|0|0xFEFEFE,-85|-21|0x6288C2,85|-21|0x98EFFC,-43|16|0x459EF8,-43|-11|0x4FA5FC,64|-11|0x4FA5FC",
region = { 444, 475, 716, 520 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 28, 0 },
capture = { 720, 1280 },
attach = "bottom_right",
},
btn_furnace_speedup_bottom_right = {
mainColor = "0x4EA5FC",
offsets = "-110|28|0x3F4042,219|-57|0x4FA5FC,109|-28|0xFEFEFE,-220|-57|0x4FA5FC,219|57|0x4FA5FC,0|-120|0xDAE5F4",
region = { 860, 2951, 1399, 3159 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
capture = { 1440, 3200 },
attach = "bottom_right",
},
btn_furnace_speedup_left_half = {
mainColor = "0x0571E6",
offsets = "-11|-137|0xDAE5F4,78|-68|0x4FA5FC,-11|-68|0x328FF1,67|-137|0x61AEFD,78|0|0x4EA5FC,-11|-17|0x0952B3",
region = { 717, 2944, 878, 3173 },
similarity = 88,
tapOffset = { 306, -72 },
attach = "bottom_right",
},
btn_building_alliance_help_bubble = {
mainColor = "0x178CFF",
offsets = "43|-57|0x95492E,-57|-100|0xEBF0EF,-14|-71|0xEA8B6F,-57|-29|0x1060B0,43|0|0x6EADFC",
region = { 360, 320, 1080, 1500 },
similarity = 88,
tapOffset = { 0, -53 },
attach = "center",
},
btn_building_alliance_help_bubble_city = {
mainColor = "0x168DFF",
offsets = "96|-102|0xF9FFFF,16|-51|0x9C4430,64|-17|0xE4977A,64|-85|0x25456A,0|-102|0xADCCFF",
region = { 360, 320, 1080, 1650 },
similarity = 88,
tapOffset = { 32, -34 },
attach = "center",
},
arena_screen_header = {
mainColor = "0x0D3563",
offsets = "181|49|0xFFFFFF,-181|58|0xA1A2A4,91|49|0x505663,-91|58|0xDFDFDF,136|9|0x0D2544,-91|0|0x2A3C56,45|39|0xBDBEC1",
region = { 154, 40, 696, 281 },
similarity = 92,
minScore = 0.96,
fallback = false,
tapOffset = { 0, 29 },
attach = "top_left",
},
arena_screen_header_16x9 = {
mainColor = "0x0D3563",
offsets = "-128|-28|0xFFFFFF,128|-14|0x0D192D,64|-42|0x0D223E,-32|-56|0x0D3563,-64|0|0x0D213D,32|-21|0x0D3563,-32|0|0x0D2C52",
region = { 159, 24, 551, 136 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, -28 },
capture = { 1440, 2560 },
attach = "top_left",
},
btn_arena_challenge_blue = {
mainColor = "0x4EA5FD",
offsets = "-44|78|0x18273B,178|91|0x4FA5FC,89|65|0x2D5F94,-178|-13|0x4FA5FC,0|52|0xFFFFFF",
region = { 430, 2965, 970, 3150 },
similarity = 88,
tapOffset = { 0, 39 },
attach = "bottom",
},
modal_arena_list_header = {
mainColor = "0xE9A230",
offsets = "39|112|0x0E0801,-98|48|0x487EA7,-20|48|0x965607,-98|80|0xCDD8E7,-79|0|0x68AAE0,58|0|0x3B4339",
region = { 96, 2276, 364, 2504 },
similarity = 88,
tapOffset = { -20, 64 },
attach = "center",
},
btn_arena_fight_swords = {
mainColor = "0x3C97F7",
offsets = "-52|-78|0xFFFFFF,-39|-26|0x105FB3,26|-104|0x70BCFD,13|-52|0x4EA5FC,-78|-104|0x9BE1FD",
region = { 1158, 2038, 1342, 2222 },
similarity = 88,
tapOffset = { -26, -52 },
attach = "right",
},
world_btn_search_magnifier = {
mainColor = "0x1E3667",
offsets = "56|40|0xFFFFFF,16|16|0x9DA3B8,32|-24|0x5E688A,40|-8|0xCED0D7,24|-8|0x8088A0",
region = { 29, 2329, 151, 2451 },
similarity = 88,
tapOffset = { 24, 13 },
attach = "bottom_left",
},
world_btn_search_magnifier_day = {
mainColor = "0x66759A",
offsets = "26|35|0xFFFFFF,-35|26|0x304475,-9|-8|0xABB0C1,35|-17|0x66759A,-17|-26|0xE2E3E9,0|44|0x66759A",
region = { 26, 1686, 154, 1814 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 9 },
capture = { 1440, 2560 },
attach = "bottom_left",
},
world_search_tab_wood = {
mainColor = "0x4372A1",
offsets = "41|131|0xFEFEFE,101|37|0xC2C2C4,-40|75|0x433B43,61|-19|0x8996AF,-40|131|0x2C507E",
region = { 504, 2334, 761, 2576 },
similarity = 88,
tapOffset = { 23, 56 },
attach = "bottom",
},
world_search_tab_coal = {
mainColor = "0x5E85B4",
offsets = "-102|56|0xEDF9FE,-20|-56|0x051408,41|94|0x2C507D,-81|-18|0x8E7064,21|-56|0xA3B9DC",
region = { 819, 2334, 1081, 2576 },
similarity = 88,
tapOffset = { -20, 19 },
attach = "bottom",
},
world_search_tab_iron = {
mainColor = "0xE4750D",
offsets = "143|-75|0x335987,102|56|0xBEE7FD,81|-19|0x862A1A,20|-94|0xA4A8B5,0|-38|0xDC9239",
region = { 1134, 2334, 1396, 2576 },
similarity = 88,
tapOffset = { 61, -19 },
attach = "bottom_right",
},
world_search_tab_meat = {
mainColor = "0x386193",
offsets = "-61|156|0xFFFFFF,-82|58|0x0B0914,41|98|0xA6A5B8,-123|117|0xBDE7FC,-21|78|0x342C48,0|117|0x8D7E78,-123|0|0x386193",
region = { 100, 2320, 1360, 2600 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -41, 78 },
capture = { 1440, 3200 },
attach = "bottom",
},
world_search_tab_beast = {
mainColor = "0x386294",
offsets = "-106|98|0xFFFFFF,0|79|0x0F121C,-85|39|0xC5BA9F,43|20|0x8D7B63,64|118|0xBCE7FD,-21|39|0x433C36,-106|-19|0x315A8C",
region = { 39, 2319, 311, 2571 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -21, 59 },
capture = { 1440, 3200 },
attach = "bottom_left",
},
btn_world_auto_hunt_entry = {
mainColor = "0x5378AF",
offsets = "59|-59|0xFFFFFF,74|15|0x353D41,-30|-89|0x8096CB,30|0|0x466484,15|-74|0x5378AE,-30|30|0x6180B2,-30|-44|0x5378AE",
region = { 1199, 2904, 1396, 3101 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 27, -27 },
capture = { 1440, 3200 },
attach = "bottom_right",
},
btn_world_search_level_minus = {
mainColor = "0x0277EF",
offsets = "-44|-86|0x9EE9FE,44|-75|0x52A6FD,44|0|0x13397F,-44|-11|0x298AF4,-11|-43|0xFFFFFF,22|-32|0x2F80CC,0|-86|0x4EA5FC",
region = { 56, 2668, 224, 2834 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -1, -43 },
capture = { 1440, 3200 },
attach = "bottom_left",
},
btn_world_search_blue = {
mainColor = "0x4DA5FC",
offsets = "52|-13|0x101926,-206|-66|0x4FA5FC,206|40|0x4EA6FD,-52|-26|0xFFFFFF,-155|40|0x4FA5FC",
region = { 414, 2969, 1026, 3151 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, -13 },
attach = "bottom",
},
btn_world_gather_blue = {
mainColor = "0x0573E9",
offsets = "-158|-68|0xFFFFFF,-253|0|0x4EA4FC,-95|-29|0x323435,-158|-19|0x2C5C8F,-95|-68|0xA2A2A2",
region = { 480, 1300, 960, 2100 },
similarity = 88,
tapOffset = { -129, -39 },
attach = "center",
},
world_search_drawer_search = {
mainColor = "0x5379AE",
offsets = "51|-81|0xFAF9F9,51|62|0x1B2E43,-51|-102|0x8499CF,-51|41|0x325785,51|-40|0x655E48",
region = { 1185, 2895, 1415, 3165 },
similarity = 91,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -563, 15 },
attach = "bottom_right",
},
world_beast_card_cta = {
mainColor = "0x00B6FC",
offsets = "-94|28|0xF7A723,37|-29|0xFFFFFF,56|37|0x4D75AD,-75|-38|0xFED848,-38|18|0x976D4E,56|9|0x0388D5",
region = { 885, 755, 1135, 900 },
similarity = 88,
tapOffset = { -309, 739 },
attach = "center",
},
btn_world_beast_attack_orange = {
mainColor = "0xFF6600",
offsets = "32|-25|0xFEFEFE,-128|-44|0xFF6600,-32|-38|0x807C7B,128|6|0xFF6600,0|-31|0x5B3223",
region = { 440, 1250, 1000, 2720 },
similarity = 88,
tapOffset = { 0, 9 },
attach = "center",
},
btn_world_march_deploy_blue = {
mainColor = "0x4EA5FC",
offsets = "40|27|0x0D0F13,200|-28|0x57A9FC,80|-14|0xE6E6E6,-120|27|0x4FA5FC,40|-14|0x89898A",
region = { 840, 2975, 1330, 3090 },
similarity = 92,
minScore = 0.98,
fallback = false,
strictRegion = true,
tapOffset = { 57, 38 },
capture = { 1440, 3200 },
attach = "bottom_right",
},
btn_world_gather_deploy_blue = {
mainColor = "0x4EA5FD",
offsets = "51|-13|0x0E1319,-203|-66|0x4EA6FD,203|40|0x4FA5FC,0|-40|0x295888,-152|40|0x4FA5FC",
region = { 799, 2984, 1401, 3166 },
similarity = 88,
tapOffset = { 0, -13 },
attach = "bottom_right",
},
btn_building_radial_speedup = {
mainColor = "0x5E8DD7",
offsets = "-53|-26|0xE3FFFF,-66|52|0x608FD8,14|26|0xB8D3DF,40|0|0x8FAFD2,27|-52|0x5F8FD9",
region = { 560, 1980, 1020, 2260 },
similarity = 91,
minScore = 0.95,
fallback = false,
tapOffset = { -13, 2 },
attach = "center",
},
hud_quick_queue_tab = {
mainColor = "0x677FA7",
offsets = "-20|-43|0xFFFFFF,-25|-11|0xBAC5D7,5|-22|0xA4B0C6,-25|32|0x6780A7,-5|0|0x8697B5",
region = { 6, 1455, 65, 1550 },
similarity = 92,
minScore = 0.97,
fallback = false,
strictRegion = true,
tapOffset = { -8, -11 },
attach = "left",
},
hud_quick_queue_tab_snow = {
mainColor = "0x4670AD",
offsets = "-27|-32|0xFFFFFF,-32|21|0xA1B6D4,10|43|0x4E78B1,10|-43|0x4B76B0,-11|-21|0xDEE2EB",
region = { 6, 1450, 60, 1545 },
similarity = 90,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { -15, -5 },
attach = "left",
},
hud_quick_queue_tab_dark = {
mainColor = "0x657DA7",
offsets = "52|-29|0xF5F5F9,39|85|0x4A628A,45|-29|0x889EBD,13|42|0xFFFFFF,26|14|0xE3E5EA",
region = { 0, 1320, 88, 1591 },
similarity = 88,
tapOffset = { 22, 28 },
attach = "left",
},
hud_quick_queue_tab_dusk = {
mainColor = "0x285586",
offsets = "-22|-39|0xFFFFFF,-17|13|0x9EA8BC,17|-65|0x53709F,22|39|0xD5D7DC,11|-26|0x4B608B,-6|-65|0x45679A",
region = { 0, 1404, 82, 1581 },
similarity = 88,
tapOffset = { -3, -11 },
attach = "left",
},
hud_quick_queue_tab_red = {
mainColor = "0xFF1E1F",
offsets = "-6|0|0xFF1E1F,6|0|0xFF1E1F,0|-6|0xFF1E1F,-41|105|0xFFFFFF,-43|61|0xFFFFFF,-24|85|0xFFFFFF",
region = { 0, 1260, 90, 1545 },
similarity = 88,
tapOffset = { -28, 93 },
attach = "left",
},
quick_queue_close_arrow = {
mainColor = "0x295788",
offsets = "27|-38|0xFFFFFF,16|-38|0xA4ACBF,11|7|0x7587A4,32|-8|0x516991,0|-8|0xD1D5DE",
region = { 880, 1340, 970, 1552 },
similarity = 88,
tapOffset = { 11, -7 },
attach = "left",
},
quick_queue_close_arrow_16x9 = {
mainColor = "0x6774A0",
offsets = "-33|0|0xFEFEFF,-20|-60|0x52638F,-20|59|0x616F9B,-47|-30|0x6874A0,-40|29|0x67739F,0|-30|0x6774A0,0|29|0x6874A0",
region = { 876, 1004, 982, 1201 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -20, 0 },
capture = { 1440, 2560 },
attach = "left",
},
quick_queue_drawer_marker = {
mainColor = "0x0A4C85",
offsets = "-23|-33|0x9DCFF1,92|-58|0x0A4D85,23|-41|0x7FA8C7,-92|8|0x074C85,69|8|0x175189",
region = { 304, 780, 590, 988 },
similarity = 95,
minScore = 0.98,
fallback = false,
strictRegion = true,
tapOffset = { 483, 537 },
attach = "left",
},
quick_queue_tab_city_active = {
mainColor = "0x4B99D7",
offsets = "23|46|0xFCFCFC,-91|61|0x73B2E5,0|31|0x2A465C,91|31|0x5EA5DD,-23|46|0x85888B",
region = { 12, 780, 298, 986 },
similarity = 88,
tapOffset = { 0, 29 },
attach = "left",
},
quick_queue_tab_city_inactive = {
mainColor = "0x124F86",
offsets = "43|44|0x9FD2F4,22|52|0x7298B3,-66|52|0x0B4D85,109|0|0x1F5288,22|37|0x16273A",
region = { 14, 780, 291, 981 },
similarity = 88,
tapOffset = { 24, 31 },
attach = "left",
},
quick_queue_builder1_idle_go = {
mainColor = "0xFF1E1F",
offsets = "-56|49|0x42BBF6,0|68|0x0B2D45,-19|29|0xFEFFFF,-38|-10|0x357E9F,18|-10|0xA5262B",
region = { 744, 1066, 880, 1206 },
similarity = 88,
tapOffset = { -21, 31 },
attach = "left",
},
quick_queue_builder1_idle_go_16x9 = {
mainColor = "0xFF1E1F",
offsets = "-49|49|0x4CC6F4,19|68|0x4D516F,-20|29|0xFFFFFF,9|29|0x3492B6,-10|68|0x38A5DF,-49|68|0x202638,-40|0|0x4CC6F4",
region = { 739, 674, 881, 816 },
similarity = 88,
minScore = 0.90,
fallback = false,
strictRegion = true,
tapOffset = { -20, 29 },
capture = { 1440, 2560 },
attach = "left",
},
quick_queue_builder1_busy_go = {
mainColor = "0x47C2F7",
offsets = "22|15|0x071C30,-22|-24|0xFFFFFF,15|-32|0x2C84A2,-36|15|0x165177,-7|-32|0xAFCDDA",
region = { 750, 1075, 875, 1205 },
similarity = 88,
tapOffset = { -8, -17 },
attach = "left",
},
quick_queue_troop_done_check = {
mainColor = "0x1FFF6A",
offsets = "23|-23|0xFF1E1F,-46|24|0x004413,0|24|0xF4FBF4,46|58|0x475372,-12|58|0x00A93B",
region = { 732, 1422, 892, 1920 },
similarity = 88,
tapOffset = { 0, 12 },
attach = "left",
},
quick_queue_troop_idle_go = {
mainColor = "0xFD1E1E",
offsets = "-45|48|0x4CC6F5,15|56|0x25609B,-23|24|0xFCFDFE,-38|16|0x399BC2,-15|8|0xA3BFCE",
region = { 744, 1420, 880, 1900 },
similarity = 88,
tapOffset = { -17, 24 },
attach = "left",
},
quick_queue_marksman_idle_go = {
mainColor = "0xFF1E1F",
offsets = "-48|48|0x4CC6F5,16|56|0x184D73,-24|24|0xFFFFFF,-8|40|0x318DB1,-8|0|0xB84850",
region = { 752, 1744, 874, 1866 },
similarity = 88,
tapOffset = { -17, 42 },
attach = "left",
},
quick_queue_research_idle_go = {
mainColor = "0xFF1E1F",
offsets = "-23|64|0x4CC6F4,8|64|0x195B83,-30|24|0xFFFFFF,15|8|0xB44853,-38|64|0x278DCD",
region = { 744, 1850, 880, 2220 },
similarity = 88,
tapOffset = { -17, 32 },
attach = "left",
},
quick_queue_troop_busy_go = {
mainColor = "0x4CC6F6",
offsets = "-41|29|0x0C0C16,41|-10|0xFFFFFF,27|39|0x2B8ED0,-41|-29|0x3D4866,68|20|0x2E90D1,27|-39|0x4CC6F4,27|-20|0x42B2DC",
region = { 691, 1431, 892, 1915 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 34, 0 },
capture = { 1440, 3200 },
attach = "left",
},
quick_queue_research_busy_go = {
mainColor = "0x4CC6F5",
offsets = "-82|62|0x0E0E17,27|72|0x485471,-27|31|0xFFFFFF,-41|62|0x2B8DCD,-14|72|0x40B0E6,27|31|0x4DC7F5,14|10|0x4CC6F4",
region = { 691, 1850, 892, 2200 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -7, 30 },
capture = { 1440, 3200 },
attach = "left",
},
btn_bag_inline_use_blue = {
mainColor = "0x4CA1F6",
offsets = "-36|-12|0x0D0D0E,142|-61|0x4FA5FC,36|-37|0xF4F4F5,-142|-61|0x4EA5FD,-36|-37|0x545B63",
region = { 460, 950, 980, 2950 },
similarity = 88,
tapOffset = { 0, -10 },
attach = "center",
},
btn_bag_inline_use_right_blue = {
mainColor = "0x4FA5FC",
offsets = "44|12|0x16283E,-177|-50|0x4FA5FC,-45|25|0xFFFFFF,176|-50|0x4EA5FD,-177|50|0x4FA5FC,176|50|0x4FA5FC",
region = { 820, 950, 1280, 2950 },
similarity = 90,
tapOffset = { -3, 0 },
attach = "right",
},
btn_bag_inline_max_blue = {
mainColor = "0x1A7DED",
offsets = "-41|53|0xFFFFFF,-61|-11|0x62AEFD,0|53|0x0666C9,-51|21|0x4693E1,-20|21|0xB0C9F2",
region = { 1120, 800, 1300, 2750 },
similarity = 88,
tapOffset = { -32, 33 },
attach = "right",
},
modal_bag_res_limit_warn = {
mainColor = "0xFFB302",
offsets = "-96|-78|0xBFD0E8,-96|78|0xFFF993,-19|59|0xB25704,-19|-78|0xFFDA5B,57|59|0xFFB402",
region = { 170, 1450, 425, 1710 },
similarity = 90,
tapOffset = { 693, 410 },
attach = "center",
},
btn_bag_warn_proceed_blue = {
mainColor = "0x4FA5FC",
offsets = "-94|0|0x0D0E11,188|45|0x449DFA,94|-45|0xFCFCFC,47|0|0x6A6B6E,-188|-75|0x4FA5FC",
region = { 725, 1885, 1295, 2095 },
similarity = 90,
tapOffset = { 0, -15 },
attach = "center",
},
bag_item_wood_10k = {
mainColor = "0xE4C96C",
offsets = "87|71|0x141004,-88|-36|0x4271AC,-88|71|0x82B8DF,21|53|0x9A501F,87|-71|0x2B548C",
region = { 60, 500, 1380, 2900 },
similarity = 88,
tapOffset = { 2, 25 },
attach = "center",
},
bag_item_meat_10k = {
mainColor = "0xCE5541",
offsets = "-88|89|0x7FB4DB,-88|-53|0x2C5791,87|71|0xE6AC70,0|89|0xF3E4D3,87|-18|0x7E7566",
region = { 60, 500, 1380, 2900 },
similarity = 88,
tapOffset = { 2, 43 },
attach = "center",
},
bag_item_coal_10k = {
mainColor = "0x4270A7",
offsets = "-62|72|0x040303,-50|63|0xE9D5BA,-75|0|0x978062,0|54|0x413933,-38|9|0x695A4E",
region = { 60, 500, 1380, 2900 },
similarity = 88,
tapOffset = { -51, 61 },
attach = "center",
},
bag_item_iron_10k = {
mainColor = "0x4472AD",
offsets = "80|-31|0xF6F5E8,112|21|0x1D2935,48|52|0xA9B4B8,-16|42|0x796755,16|-31|0x284D80",
region = { 60, 500, 1380, 2900 },
similarity = 90,
tapOffset = { 53, 63 },
attach = "center",
},
bag_item_coal_1k = {
mainColor = "0x7CC263",
offsets = "53|-109|0x16250C,-71|-109|0x3E8E32,0|-125|0xD0BFAA,-71|-31|0x2F3547,71|0|0x6BA955",
region = { 60, 500, 1380, 2900 },
similarity = 88,
tapOffset = { -2, -65 },
attach = "center",
},
bag_item_iron_1k = {
mainColor = "0x7FCA67",
offsets = "85|0|0x1F262B,34|-97|0xD5D7CE,119|-97|0x4E5660,-17|-61|0x323F54,51|0|0x939EA1",
region = { 60, 500, 1380, 2900 },
similarity = 88,
tapOffset = { 49, -51 },
attach = "center",
},
bag_item_res_chest_10k = {
mainColor = "0xC3842E",
offsets = "20|-54|0xFCFFFF,-78|-67|0x6690B5,39|0|0x040505,-78|13|0x665144,-20|-54|0xD7BDA2",
region = { 60, 500, 1380, 2900 },
similarity = 88,
tapOffset = { 0, 3 },
attach = "center",
},
bag_item_coal_100 = {
mainColor = "0xA2927B",
offsets = "-53|-32|0x12130F,0|-63|0xF7F6EA,-71|62|0x42557D,71|62|0x4E453C,71|-32|0x70787D",
region = { 60, 500, 1380, 2900 },
similarity = 88,
tapOffset = { 0, 27 },
attach = "center",
},
bag_item_iron_100 = {
mainColor = "0x6B7D85",
offsets = "-18|-78|0xF4F3E6,-89|-15|0x383B3B,18|47|0xABB5B6,53|-78|0x50595D,-54|47|0x5E6F7C",
region = { 60, 500, 1380, 2900 },
similarity = 88,
tapOffset = { -18, 12 },
attach = "center",
},
modal_get_more_header = {
mainColor = "0x618AC1",
offsets = "96|-13|0xFFFFFF,-96|0|0x2E4F81,64|24|0x4A6C9F,-32|-25|0x9FABBE,128|48|0x6188C1,-64|24|0x3D5D90,32|-49|0x6189C1",
region = { 526, 581, 914, 744 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
attach = "center",
},
modal_get_more_close_x = {
mainColor = "0x6791CD",
offsets = "-20|-37|0xC5DCFF,29|-37|0xA3BCE1,-39|19|0x638DCC,39|19|0x658FCD,-29|-9|0x6289C2",
region = { 1259, 594, 1401, 731 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, -21 },
attach = "center",
},
get_more_res_iron = {
mainColor = "0x3D4C62",
offsets = "54|-72|0xDDDED7,-53|-54|0x888E92,71|0|0xB6BABC,-18|-89|0x6C7378,-35|-54|0x1F2121,-53|35|0xCFD2D3,54|-36|0x4B5E6E",
region = { 94, 369, 326, 601 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
capture = { 1440, 2560 },
attach = "center",
},
get_more_res_coal = {
mainColor = "0xAE9E85",
offsets = "-18|53|0x141209,71|-71|0x60686D,71|71|0xCFD2D3,-36|-53|0x393B48,53|18|0x8E7D67,0|-36|0xC8B9A1,-53|18|0x2A292C",
region = { 94, 369, 326, 601 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
capture = { 1440, 2560 },
attach = "center",
},
btn_get_more_batch_green_large = {
mainColor = "0x25B756",
offsets = "-56|-40|0x89FA4D,0|66|0x05831D,-89|66|0xF3FDFF,172|13|0x26B757,172|66|0x05831E,220|13|0x23B453,243|-40|0xF4FEFF",
region = { 559, 1780, 981, 2320 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 95, 16 },
capture = { 1440, 3200 },
attach = "center",
},
btn_get_more_batch_green = {
mainColor = "0x25B756",
offsets = "-56|-40|0x89FA4D,0|66|0x05831D,-89|66|0xF3FDFF,172|13|0x26B757,172|66|0x05831E,220|13|0x23B453,243|-40|0xF4FEFF",
region = { 559, 1220, 981, 2320 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 95, 16 },
capture = { 1440, 3200 },
attach = "center",
},
btn_get_more_use_green_large = {
mainColor = "0x26B756",
offsets = "31|-49|0xFFFFFF,-127|-73|0x26B756,126|24|0x24B454,-32|-24|0x1D1D1D,31|-12|0xA2A3A3",
region = { 964, 1620, 1355, 2140 },
similarity = 88,
tapOffset = { 0, -25 },
attach = "right",
},
btn_get_more_use_green = {
mainColor = "0x26B756",
offsets = "31|-49|0xFFFFFF,-127|-73|0x26B756,126|24|0x24B454,-32|-24|0x1D1D1D,31|-12|0xA2A3A3",
region = { 964, 1060, 1355, 2140 },
similarity = 88,
tapOffset = { 0, -25 },
attach = "right",
},
hud_btn_chief_orders = {
mainColor = "0x5A81BD",
offsets = "-40|-35|0xFBFCFD,-40|7|0xB5C0DB,24|-35|0xD6DDEA,8|-28|0x8199C7,24|7|0x9BACD1",
region = { 1269, 2499, 1391, 2611 },
similarity = 88,
tapOffset = { -10, -12 },
attach = "bottom_right",
},
hud_btn_chief_orders_red = {
mainColor = "0xFF1E1F",
offsets = "-100|104|0x587FBC,-29|74|0xFDFDFD,-100|-15|0x87A9F1,-57|0|0x3C6091,-86|59|0xCAD2E5,14|15|0xCE1913",
region = { 1239, 2429, 1431, 2626 },
similarity = 88,
tapOffset = { -48, 47 },
attach = "bottom_right",
},
chief_orders_screen_marker = {
mainColor = "0xC19262",
offsets = "-161|-57|0x564134,-96|11|0x8C6A4B,97|-23|0xBD8E5F,32|0|0x121210,-64|-23|0xA27B53,-161|34|0x5C473B,0|-46|0x9A7250",
region = { 523, 480, 917, 722 },
similarity = 92,
minScore = 0.96,
fallback = false,
tapOffset = { -32, -11 },
attach = "center",
},
chief_order_rush_build_tile = {
mainColor = "0xF2CB79",
offsets = "-106|-105|0x7B583D,-85|63|0xBA885E,64|-84|0xFFF8DA,-106|-21|0xFDDB8E,-42|-63|0xD0B690",
region = { 849, 1559, 1121, 1826 },
similarity = 88,
tapOffset = { -21, -24 },
attach = "center",
},
chief_order_rush_build_ready = {
mainColor = "0xFF2020",
offsets = "-43|-26|0xCABA9D,-43|43|0x8E6B4C,-34|9|0xB59065,0|-17|0xCE5241,17|9|0x9F3C29",
region = { 1064, 1454, 1191, 1581 },
similarity = 88,
tapOffset = { -151, 181 },
attach = "center",
},
chief_order_rush_build_detail = {
mainColor = "0xE6B672",
offsets = "120|-141|0x6E503D,0|-141|0xFFF9EA,96|-28|0xFDD889,-24|-85|0xA48262,120|84|0x6C4D38",
region = { 569, 1094, 871, 1441 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 24, -26 },
attach = "center",
},
btn_chief_order_enact_blue = {
mainColor = "0x4EA5FD",
offsets = "-98|37|0xB04C2A,196|-50|0x4FA5FC,98|50|0xFAFAFA,49|-50|0x244A74,-196|-50|0x4FA5FC",
region = { 429, 2149, 1011, 2321 },
similarity = 88,
tapOffset = { 0, 0 },
attach = "center",
},
chief_order_instant_prod_ready = {
mainColor = "0xFF1F1F",
offsets = "-45|-36|0xCBBA9E,-45|36|0x8E6C4C,18|-18|0xB33528,-45|0|0xB49065,-9|-9|0xD8150C",
region = { 1064, 804, 1196, 936 },
similarity = 88,
tapOffset = { -149, 150 },
attach = "center",
},
chief_order_instant_prod_detail = {
mainColor = "0xDBB272",
offsets = "100|114|0x6C4D3A,-25|-114|0xFFFCF5,-100|57|0xA88054,100|0|0xFEDB8E,-100|-57|0xFEF5BF",
region = { 564, 1089, 876, 1441 },
similarity = 88,
tapOffset = { 0, 0 },
attach = "center",
},
btn_chief_order_enact_star_blue = {
mainColor = "0x4FA5FC",
offsets = "-98|39|0xB3241D,98|39|0xFFFFFF,49|-52|0x2C5D8F,-196|-52|0x4FA5FC,196|-52|0x4FA5FC",
region = { 429, 2149, 1011, 2326 },
similarity = 88,
tapOffset = { 0, 2 },
attach = "center",
},
chief_order_efficient_work_ready = {
mainColor = "0xFF1E1F",
offsets = "-45|-34|0xCABB9E,-45|44|0x8D6B4C,44|-45|0x503726,22|-12|0xAD3022,-34|11|0xB28D63",
region = { 504, 2079, 661, 2236 },
similarity = 88,
tapOffset = { -148, 162 },
attach = "center",
},
chief_order_efficient_work_detail = {
mainColor = "0xFEDA8B",
offsets = "103|119|0x6A4C39,-77|-60|0xAE8A6A,103|-120|0x6D5240,-103|119|0x6B4E3B,0|89|0xF1AC78",
region = { 559, 1084, 881, 1451 },
similarity = 88,
tapOffset = { 0, 0 },
attach = "center",
},
btn_chief_order_enact_50k_star_blue = {
mainColor = "0x4FA5FC",
offsets = "-105|47|0xD1832D,210|62|0x469EFB,105|15|0xFFFFFF,0|-47|0x142335,-210|-63|0x4FA5FC",
region = { 409, 2134, 1031, 2341 },
similarity = 88,
tapOffset = { 0, 2 },
attach = "center",
},
chief_order_festivities_ready = {
mainColor = "0xFF1E1F",
offsets = "-50|-39|0xC4B296,50|-52|0x2B2D33,-50|52|0x8E6B4C,37|52|0x63493A,-12|39|0xB28D63,12|13|0xC31F11",
region = { 1045, 2060, 1225, 2245 },
similarity = 88,
tapOffset = { -145, 167 },
attach = "center",
},
chief_order_festivities_detail = {
mainColor = "0xFCD786",
offsets = "-100|116|0x6B4E3A,75|87|0xC88B65,0|-116|0xFEFBDD,-100|0|0xE2BE79,100|-58|0xF6DCA4,-75|-87|0xCCBD97",
region = { 560, 1085, 880, 1450 },
similarity = 88,
tapOffset = { 0, 0 },
attach = "center",
},
btn_chief_order_enact_festivities_blue = {
mainColor = "0x4FA5FC",
offsets = "-96|39|0xBA2920,192|-52|0x4EA5FD,48|52|0x22456C,-48|13|0xFFFFFF,-192|-52|0x4FA5FC",
region = { 430, 2145, 1010, 2330 },
similarity = 88,
tapOffset = { 0, -3 },
attach = "center",
},
}
M.RESEARCH = {
research_screen_marker = {
mainColor = "0x396FB3",
offsets = "28|-47|0xFBFBFB,-29|-47|0x909FB9,37|-10|0x3364A3,-19|-19|0x677FA8,0|-66|0x3B72B7",
region = { 24, 310, 161, 601 },
similarity = 90,
tapOffset = { -1, -29 },
attach = "top_left",
},
btn_research_start_blue = {
mainColor = "0x58A9FD",
offsets = "48|53|0x182B44,-96|-8|0x99E2FF,-24|38|0x787878,48|7|0x4693E1,48|30|0x2B6399",
region = { 860, 2240, 1170, 2405 },
similarity = 88,
tapOffset = { 0, 60 },
attach = "center",
},
btn_research_alliance_help_blue = {
mainColor = "0x0975E9",
offsets = "88|-69|0xFBFBFB,-117|-111|0x4FA5FC,-29|-83|0x4C4D4E,-117|0|0x0875E9,29|-83|0x959698,117|0|0x0874E9",
region = { 1027, 2942, 1393, 3133 },
similarity = 90,
tapOffset = { 0, -58 },
attach = "bottom_right",
},
btn_research_prereq_goto_blue = {
mainColor = "0x167CED",
offsets = "159|-45|0xFEFEFE,-63|-9|0xDA3737,95|-9|0xA3A5A7,32|-72|0x90D3FD,95|-63|0x4FA4FC,64|-9|0x404D5D",
region = { 904, 2069, 1291, 2201 },
similarity = 90,
minScore = 0.95,
fallback = false,
tapOffset = { 111, -36 },
attach = "center",
},
research_node_unmaxed = {
mainColor = "0xF7F6E9",
offsets = "-44|0|0x12365B,44|0|0x12395F,-70|0|0x0D467E,70|0|0x0D457D,68|-42|0x037DC3,-68|-42|0x0083CF,-72|-220|0x0D457D,72|-220|0x0D457D,0|-228|0x03A5FF",
region = { 100, 620, 1340, 2900 },
similarity = 86,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, -110 },
capture = { 1440, 3200 },
attach = "center",
},
}
M.INTEL = {
hud_world_btn_intel = {
mainColor = "0x587FBC",
offsets = "-35|-32|0xFFFFFF,34|16|0xBFC9DF,25|-16|0x8BA1CB,-35|8|0x708EC2,0|-32|0x587FBC,25|8|0xDFE4EF",
region = { 1267, 2497, 1398, 2623 },
similarity = 88,
tapOffset = { -1, -2 },
attach = "bottom_right",
},
intel_screen_marker = {
mainColor = "0xFDA416",
offsets = "53|14|0x536177,15|21|0x9A3D00,8|14|0xC98300,31|-21|0x95908E,0|14|0xF5880B,265|0|0x41FF28",
region = { 1050, 20, 1420, 310 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
capture = { 1440, 2560 },
attach = "top_right",
},
intel_pin_completed_check = {
mainColor = "0x44C129",
offsets = "27|-17|0xFBFEFB,18|-4|0x52BD3A,-4|0|0x35941F,9|0|0x49BD2F,27|17|0xEDE9E0,-4|-4|0x41B527",
region = { 80, 350, 1360, 2320 },
similarity = 88,
minScore = 0.95,
fallback = false,
tapOffset = { -34, 57 },
capture = { 1440, 2560 },
attach = "center",
},
intel_pin_green_tent = {
mainColor = "0x26610A",
offsets = "36|-48|0xFFFFFF,36|7|0x9AAE92,0|-27|0x55794A,9|-20|0xD1D6D1,18|-48|0x6C8863",
region = { 80, 580, 1360, 2750 },
similarity = 85,
tapOffset = { 18, -8 },
attach = "center",
},
intel_pin_grey_swords = {
mainColor = "0x505356",
offsets = "-28|-39|0xFFFFFF,19|-23|0x999A9B,-37|8|0x7D7F81,-19|-15|0xB9BABB,-9|-15|0xDCDCDD",
region = { 80, 580, 1360, 2750 },
similarity = 88,
tapOffset = { 0, -1 },
attach = "center",
},
btn_intel_goto_view_blue = {
mainColor = "0x4FA5FC",
offsets = "-87|-11|0x17181B,131|-23|0xC2C3C5,87|22|0x3B7EC1,44|-34|0xFEFEFE,-174|33|0x4EA5FD",
region = { 451, 2071, 989, 2244 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, -14 },
attach = "center",
},
btn_intel_goto_view_blue_720p = {
mainColor = "0x0573E8",
offsets = "-103|-72|0x68B2FC,103|-63|0x4FA5FC,52|-27|0xF6F6F6,-77|0|0x0573E8,103|0|0x0573E8,-52|-45|0xBBBBBB,0|-63|0x4FA5FC,52|0|0x0573E8",
region = { 280, 880, 420, 950 },
similarity = 88,
minScore = 0.87,
fallback = false,
strictRegion = true,
tapOffset = { 0, -36 },
capture = { 720, 1280 },
attach = "center",
},
modal_intel_card_header_720p = {
mainColor = "0x4D82D1",
offsets = "-188|53|0xBBDEF9,188|30|0x7CB1ED,-94|46|0x94C8FA,94|38|0x89BEF4,-141|15|0x6297DE,141|7|0x558BD7,-188|0|0x4D83D1,47|0|0x4D83D1",
region = { 79, 294, 641, 411 },
similarity = 88,
minScore = 0.90,
fallback = false,
strictRegion = true,
tapOffset = { 74, 551 },
capture = { 720, 1280 },
attach = "center",
},
btn_intel_rescue_green = {
mainColor = "0xFFC61A",
offsets = "178|-66|0x25B756,72|-66|0xD2D2D2,72|-19|0x8E5648,-106|-66|0x26B756,0|-57|0x145427",
region = { 440, 1200, 1000, 2200 },
similarity = 88,
tapOffset = { 36, -29 },
attach = "center",
},
btn_intel_rescue_green_720p = {
mainColor = "0x88F94D",
offsets = "35|57|0x068113,-5|66|0xEFF9FF,35|19|0x26B756,25|0|0x47C170,-5|38|0x1FAF4D,20|38|0x25B756,10|19|0x25B756,-5|47|0x0B9325",
region = { 224, 560, 311, 1136 },
similarity = 88,
minScore = 0.87,
fallback = false,
strictRegion = true,
tapOffset = { 107, 26 },
capture = { 720, 1280 },
attach = "center",
},
btn_intel_explore_blue = {
mainColor = "0xFFC718",
offsets = "178|-66|0x4FA5FC,36|-66|0x23456A,72|0|0xFAF8F8,-106|-66|0x4FA5FC,72|-47|0xA8AAAC",
region = { 440, 1200, 1000, 2520 },
similarity = 88,
tapOffset = { 36, -29 },
attach = "center",
},
intel_pin_green_skull = {
mainColor = "0x27610A",
offsets = "-38|-16|0xEEF2F6,10|24|0x809C79,29|-16|0xBCC9C1,19|16|0x578046,-10|24|0x447131",
region = { 80, 580, 1360, 2750 },
similarity = 86,
tapOffset = { 0, -3 },
attach = "center",
},
intel_pin_grey_skull = {
mainColor = "0xEEF3F6",
offsets = "36|-32|0x4F5255,9|32|0x9CA1A3,0|-32|0xC3C7CA,-37|16|0x818588,-19|32|0x6D7275",
region = { 80, 580, 1360, 2750 },
similarity = 88,
tapOffset = { -1, 6 },
attach = "center",
},
intel_pin_grey_tent = {
mainColor = "0xFFFFFF",
offsets = "-37|-28|0x505357,-37|21|0xA0A1A3,18|28|0xD3D3D4,9|-28|0x7E7F81,36|0|0xB6B6B7",
region = { 80, 580, 1360, 2750 },
similarity = 88,
tapOffset = { -1, 10 },
attach = "center",
},
intel_pin_green_swords = {
mainColor = "0x26610A",
offsets = "-36|57|0xFDFDFD,-9|29|0xA0B19C,36|57|0x5F7D58,9|19|0xCFD7CD,-18|47|0x42702F",
region = { 80, 580, 1360, 2750 },
similarity = 86,
tapOffset = { 0, 36 },
attach = "center",
},
intel_pin_blue_skull = {
mainColor = "0x47A0FF",
offsets = "75|-75|0x154192,9|-66|0xEDF3F7,56|-19|0x5571A9,47|-56|0xA2B1CD,28|-9|0x7886AF",
region = { 80, 580, 1360, 2750 },
similarity = 86,
tapOffset = { 37, -35 },
attach = "center",
},
intel_battle_victory_banner = {
mainColor = "0xCA833D",
offsets = "-75|40|0xEEE6DA,-60|-24|0xD3BFA9,45|32|0xDC9C4E,45|-16|0xC17432,-60|16|0xD39046,30|8|0xCF8942,-30|8|0xE0D2C2",
region = { 240, 340, 480, 560 },
similarity = 88,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -15, 798 },
capture = { 720, 1280 },
attach = "center",
},
}
M.HOSPITAL = {
hospital_screen_marker = {
mainColor = "0x136CA5",
offsets = "11|49|0xE1DACA,34|-36|0x9A653D,56|61|0x2C1C1C,45|0|0xCCAE89,67|25|0x5A8694,-11|61|0x174068,78|-36|0x1465A1",
region = { 585, 240, 750, 560 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 34, 13 },
capture = { 1440, 3200 },
attach = "top",
},
btn_hospital_quick_select_blue = {
mainColor = "0x0573E8",
offsets = "-126|-120|0x99E7FF,42|-120|0x50A5FC,-126|0|0x1F83EF,-63|-90|0xFFFFFF,-63|0|0x3A96F7,21|-60|0x4FA5FC,-126|-60|0x4FA5FC",
region = { 26, 2959, 294, 3161 },
similarity = 90,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { -42, -65 },
capture = { 1440, 3200 },
attach = "bottom_left",
},
btn_hospital_cure_blue = {
mainColor = "0x3A96F7",
offsets = "-23|-55|0xCE8D1D,-23|-21|0xFFF1D1,23|-41|0x4FA5FC,-7|-34|0xC35C5C,23|-14|0x4FA5FC,-38|0|0x3B97F7,0|-14|0xCF9021",
region = { 964, 3039, 1081, 3146 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 110, -60 },
capture = { 1440, 3200 },
attach = "bottom_right",
},
signal_city_hospital_wounded_bubble = {
mainColor = "0x30599C",
offsets = "74|94|0xFAF9F4,-15|79|0xC3BBAA,15|-31|0x9E663A,29|94|0x191715,29|-15|0x6CACC1,15|47|0x949D99,0|-15|0x4A3C4E",
region = { 120, 420, 1320, 2400 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 12, 34 },
capture = { 1440, 3200 },
attach = "center",
},
}
M.ARENA = {
quick_queue_tab_daily_active = {
mainColor = "0x5CA4DD",
offsets = "-152|-36|0x064C85,151|-36|0x4895D5,-76|36|0x0F224A,75|36|0x75B4E5,-152|36|0x1E5186,75|-36|0x4796D4,151|36|0x75B3E5",
region = { 435, 760, 900, 1010 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 72, 5 },
capture = { 1440, 3200 },
attach = "left",
},
quick_queue_arena_icon = {
mainColor = "0x3D7FD4",
offsets = "56|28|0xFDFDFF,74|-28|0x3A4968,18|47|0x4780D3,28|-28|0x4380D6,74|38|0x4B699A,74|0|0x4380D4",
region = { 20, 1000, 165, 1220 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 759, 10 },
capture = { 1440, 3200 },
attach = "left",
},
quick_queue_arena_go_red = {
mainColor = "0xFF1E1F",
offsets = "-59|39|0x4CC6F5,19|68|0x465372,-20|29|0xFFFFFF,-49|68|0x07101B,-10|68|0x2C90D3,-10|-10|0xE71713",
region = { 740, 1000, 888, 1220 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -21, 32 },
capture = { 1440, 3200 },
attach = "left",
},
arena_main_banner_marker = {
mainColor = "0xDE5E1B",
offsets = "-50|-49|0x9DB8C5,-21|-14|0x100706,-57|-14|0x696B89,-21|-35|0xECD79F,-28|0|0x622622,-36|-35|0x995C4F",
region = { 455, 310, 580, 435 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -29, -28 },
capture = { 1440, 3200 },
attach = "top",
},
arena_main_reward_icon = {
mainColor = "0x9E4B2E",
offsets = "41|-56|0xFFFFFF,41|0|0x9D4B2E,-25|-56|0xFFFFFF,-25|0|0x9D4A2E,16|0|0x99452C,8|-35|0xFFFFFF",
region = { 1080, 370, 1215, 488 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 8, -28 },
capture = { 1440, 3200 },
attach = "top_right",
},
btn_arena_fight_swords_row4 = {
mainColor = "0x4EA5FD",
offsets = "61|-25|0xFFFFFF,49|24|0x125EAB,-12|-49|0x9AE0FD,37|-25|0x3480DC,-12|48|0x4FA5FC,85|48|0x4FA5FC",
region = { 1160, 1785, 1335, 1960 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 36, -1 },
capture = { 1440, 3200 },
attach = "center",
},
btn_arena_fight_swords_row5 = {
mainColor = "0x4EA5FD",
offsets = "26|35|0x0C5DB1,44|-12|0xFBFBFB,-27|-46|0x98DBFE,-27|46|0x449EFA,0|-23|0x2978D1,35|-46|0x4FA4FB",
region = { 1159, 2042, 1288, 2204 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 25, 0 },
capture = { 1440, 3200 },
attach = "center",
},
arena_slg_formation_marker = {
mainColor = "0x386192",
offsets = "-199|24|0xFFFFFF,199|96|0x4294F7,199|-96|0x0D315E,-100|-72|0xCADBF9,100|-72|0x3F78B5,199|0|0x4D9ADF,-100|96|0x386192",
region = { 104, 2814, 696, 3116 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 190, 40 },
capture = { 1440, 3200 },
attach = "bottom_left",
},
btn_arena_slg_fight_blue = {
mainColor = "0x4FA5FC",
offsets = "-205|-85|0x386192,-164|43|0xF6F6F6,123|85|0x4EA6FD,123|-85|0x386192,-82|-85|0x386192,-41|85|0x4FA5FC,123|0|0x4FA5FC",
region = { 1070, 2970, 1185, 3060 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -53, 32 },
capture = { 1440, 3200 },
attach = "bottom_right",
},
}
M.STORE = {
store_vendor_screen_marker = {
mainColor = "0xD27C4B",
offsets = "-103|-114|0x4D1A00,103|114|0xA34F1F,-52|-57|0x66B7A1,103|-114|0xAF731A,-103|114|0xA25539,52|-57|0xEED95A,26|114|0x7F3A11",
region = { 234, 314, 556, 666 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
capture = { 1440, 3200 },
attach = "top_left",
},
btn_store_vendor_free_refresh = {
mainColor = "0x29B756",
offsets = "99|-12|0xFEFEFE,-66|-12|0x103019,132|46|0x05831D,-132|46|0x26B757,-132|-46|0x26B756,66|46|0x25B756,-66|46|0x25B756",
region = { 989, 589, 1391, 751 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 0 },
capture = { 1440, 3200 },
attach = "top_right",
},
store_vendor_price_meat_safe = {
mainColor = "0xD35D48",
offsets = "121|-34|0xE6FCFF,61|17|0x475177,-20|26|0xD9AB82,-40|-8|0xC54F3D,0|17|0xEDD0AB,-40|26|0x896F73,121|26|0x475177",
region = { 80, 1280, 1360, 2240 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 58, -11 },
capture = { 1440, 3200 },
attach = "top",
},
}
M.FAVORITES = {
world_btn_favorites_star = {
mainColor = "0xF8AA26",
offsets = "0|-45|0xFEEA98,16|-22|0xB67443,-31|-60|0xFED646,-31|-22|0xFBBA33,31|-45|0xFDCD3E",
region = { 910, 2690, 1080, 2850 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, -30 },
capture = { 1440, 3200 },
attach = "bottom",
},
favorites_panel_screen_marker = {
mainColor = "0x6B9FD8",
offsets = "256|-57|0x79B0EE,52|-57|0x00325F,154|14|0xFFFFFF,-153|-57|0x79B0ED,-51|43|0x385F85",
region = { 540, 180, 1170, 500 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 54, 1 },
capture = { 1440, 3200 },
attach = "top",
},
favorites_bookmark_row_jump = {
mainColor = "0x488EDE",
offsets = "-74|-44|0xDCF7FE,-74|33|0xCBE3EA,-24|22|0x3972B2,-24|-44|0x488EDE,-49|-11|0x478CDB",
region = { 1130, 360, 1320, 2500 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { -768, 15 },
capture = { 1440, 3200 },
attach = "top_right",
},
favorites_empty_marker = {
mainColor = "0x0D477F",
offsets = "85|-28|0x7AA1DC,-85|-56|0x195EA5,-64|0|0x185A9F,64|-21|0x0D213A,-21|-56|0x0D457D",
region = { 584, 1494, 856, 1606 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 0, -28 },
capture = { 1440, 3200 },
attach = "center",
},
}
M.MACRO_PLAN = {
hud_btn_events_regular = {
mainColor = "0x5BC643",
offsets = "-46|-30|0xF7F8FD,28|31|0x88482B,-9|-51|0x9AC7D1,-46|-10|0xE8BB77,19|-30|0x558290",
region = { 1230, 180, 1430, 515 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -7, -4 },
capture = { 1440, 3200 },
attach = "top_right",
},
event_calendar_tab_icon = {
mainColor = "0x047AFE",
offsets = "91|-10|0xD7402C,52|-10|0xFFEBD8,65|-50|0x8CB9FD,104|20|0xB58055,13|-40|0xBDD8FF",
region = { 140, 160, 400, 500 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 49, -12 },
capture = { 1440, 3200 },
attach = "top_left",
},
event_calendar_today_pill_marker = {
mainColor = "0xEAA438",
offsets = "-128|100|0x81BFD8,-32|100|0xFFFFFF,96|100|0xACE1E7,-128|-33|0xACE0E8,128|-33|0xACE0E7",
region = { 300, 560, 740, 960 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { 0, 51 },
capture = { 1440, 3200 },
attach = "top",
},
events_regular_title_3res = {
mainColor = "0x134370",
offsets = "-100|-23|0xFFFFFF,100|17|0xDBDBDB,50|12|0x102841,-50|23|0x154471,-75|0|0x113C66",
region = { 275, 50, 410, 260 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { -5, -2 },
capture = { 1440, 2560 },
attach = "top_left",
},
mostlords_hall_screen_marker = {
mainColor = "0x527899",
offsets = "-96|12|0xFFF0D0,-77|-75|0x33446A,58|25|0x819DB3,39|-62|0xCEE4F3,-96|25|0xC35B5B",
region = { 16, 186, 264, 425 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -19, -27 },
capture = { 720, 1280 },
attach = "top_left",
},
}
M.TRIALS = {
trials_tab_icon = {
mainColor = "0x2D5884",
offsets = "14|-58|0x6C98C2,14|-47|0x51789A,-57|0|0x40515A,14|-35|0x3A587F,43|-35|0x6786AA",
region = { 80, 285, 1340, 480 },
similarity = 93,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { -5, -8 },
capture = { 1440, 3200 },
attach = "top",
},
trials_subpanel_achievement_trophy = {
mainColor = "0xF4B40A",
offsets = "-129|88|0x166FDF,-103|-117|0x824B0E,51|117|0xEDEDED,77|-117|0xA0806B,0|-88|0xC99D41",
region = { 110, 2360, 470, 2800 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -26, -15 },
capture = { 1440, 3200 },
attach = "bottom_left",
},
trials_btn_daily_task = {
mainColor = "0x3F398B",
offsets = "-86|-15|0xFFFFFF,-100|60|0x605A9F,-43|-30|0x2D2965,0|60|0x5B549A,14|-60|0x413A8B",
region = { 80, 2860, 295, 3120 },
similarity = 90,
minScore = 0.95,
fallback = false,
strictRegion = true,
tapOffset = { -45, 0 },
capture = { 1440, 3200 },
attach = "bottom_left",
},
trials_task_popup_marker = {
mainColor = "0x6188C0",
offsets = "100|28|0xFFFFFF,-75|35|0x3E5F92,50|-14|0x2B4C7E,100|-14|0x325385,-25|35|0x5E86BD",
region = { 540, 1000, 900, 1160 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 613, 7 },
capture = { 1440, 3200 },
attach = "center",
},
trials_achievement_popup_marker = {
mainColor = "0x6188C0",
offsets = "156|-39|0xFFFFFF,-117|-46|0x47699E,78|-8|0x335284,-39|-54|0x6288C1,39|-54|0x6288C2",
region = { 484, 620, 956, 770 },
similarity = 92,
minScore = 0.96,
fallback = false,
strictRegion = true,
tapOffset = { 613, -26 },
capture = { 1440, 3200 },
attach = "center",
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
M.ALL = M.merge(M.POPUPS, M.NAV, M.DAILY, M.GUIDE, M.EXPLORATION, M.HERO, M.AUTOLOOP, M.CITY_OPS, M.RESEARCH, M.INTEL, M.HOSPITAL, M.ARENA, M.STORE, M.FAVORITES, M.MACRO_PLAN, M.TRIALS)
return M
end
package.loaded["whiteout.common_nav"] = nil
package.preload["whiteout.common_nav"] = function(...)
local M = {}
local _localPersistFallback = {}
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
totalRounds = 0,
subscreenBackArrowTries = 0,
subscreenHandUnblockTries = 0,
loadingSplashTicks = 0,
loadingSplashStartTs = nil,
lastNetworkReconnectTs = nil,
reconnectTapsInSlice = 0,
lastInterruptActionRound = 0,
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
tracker._closeXStreak = 0
end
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
end
end
if tracker and tracker._dismissSettleAnchor == key
and curRound <= ((tracker._dismissSettleRound or -99) + 1) then
tracker._dismissSettleAnchor = nil
tracker._dismissSettleRound = -1
lastMap[key] = curRound
tracker.lastBackOrCloseReason = "dismiss_settle"
tracker.lastBackOrCloseOutcome = "settle"
r.heartbeat("dismiss_settle")
r.sleep(opts.settleSleepMs or 850)
return "settle"
end
local tries = (triesMap and triesMap[key]) or 0
local maxTries = tonumber(opts.maxTries)
if maxTries and tries >= maxTries then
return false
end
if tries >= 1 and opts.escalateKeyBack ~= false then
local nextTries = tries + 1
if triesMap then triesMap[key] = nextTries end
if lastMap then lastMap[key] = curRound end
if tracker then
tracker._dismissSettleAnchor = nil
tracker._dismissSettleRound = -1
tracker.lastBackOrCloseReason = "dismiss_modal_key_back"
tracker.lastBackOrCloseOutcome = "key_back"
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
tracker.lastBackOrCloseReason = reason
tracker.lastBackOrCloseOutcome = "tap"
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
function M.installGlobalInterrupts(rt, tracker, opts)
opts = opts or {}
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
local onSpeedupOrUpgradeForExitGuard = opts.anchors and (
(opts.anchors.modal_upgrade_close_x and r.exists("modal_upgrade_close_x", { quiet = true }))
or (opts.anchors.btn_speedup_use_blue and r.exists("btn_speedup_use_blue", { quiet = true }))
or (opts.anchors.btn_speedup_oneclick_blue and r.exists("btn_speedup_oneclick_blue", { quiet = true }))
or (opts.anchors.btn_modal_upgrade_blue and r.exists("btn_modal_upgrade_blue", { quiet = true }))
or (opts.anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }))
or (opts.anchors.modal_speedup_empty_prompt and r.exists("modal_speedup_empty_prompt", { quiet = true }))
or (opts.anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
)
if not onSpeedupOrUpgradeForExitGuard
and opts.anchors and opts.anchors.modal_exit_game_cancel_orange
and r.exists("modal_exit_game_cancel_orange", { quiet = true }) then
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
if r.tapAnchor("modal_exit_game_cancel_orange", { quiet = true, afterMs = delay + 900 }) then
tracker._exitDialogSettleRound = curRound
if tracker.lastName == "btn_speedup_use_blue" then
tracker.speedupOverflowDismisses = (tracker.speedupOverflowDismisses or 0) + 1
end
r.trace("recovery", { reason = "dismiss_exit_game_dialog" })
tracker.resetStreak()
tracker.noActionRounds = 0
tracker.dialogueStreak = 0
return true
end
else
tracker._exitDialogSettleRound = -99
end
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
local hasTopBackArrow = opts.anchors and opts.anchors.btn_top_left_back_arrow
and r.exists("btn_top_left_back_arrow", { quiet = true })
if not hasTopBackArrow and opts.anchors and opts.anchors.modal_network_reconnect_right
and r.tapAnchor("modal_network_reconnect_right", { quiet = true, afterMs = delay + 1200 }) then
tracker.lastNetworkReconnectTs = os.time()
tracker.reconnectTapsInSlice = (tracker.reconnectTapsInSlice or 0) + 1
r.trace("recovery", {
reason = "tap_network_reconnect_right",
reconnectTaps = tracker.reconnectTapsInSlice,
})
tracker.resetStreak()
tracker.noActionRounds = 0
tracker.dialogueStreak = 0
return true
end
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
local hasBottomNavHud = opts.anchors and (
(opts.anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
or (opts.anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }))
or (opts.anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true }))
or (opts.anchors.hud_btn_hero and r.exists("hud_btn_hero", { quiet = true }))
)
local onCityOrWorldHud = hasBottomNavHud and M.isOnCityOrWorldHud(r, opts.anchors)
if hasBottomNavHud and M.isInCity(r, opts.anchors) then
clearDismissGuards(tracker)
end
local hasFurnitureDrawerUi = opts.anchors and (
(opts.anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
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
if not inChapterTasks and not hasTopBackArrow and not hasBottomNavHud and not hasTempOrFurnaceUi
and (r.tapAnchor("btn_skip", { afterMs = delay })
or r.tapAnchor("btn_skip_snow", { afterMs = delay })
or (opts.anchors and opts.anchors.btn_skip_day and r.tapAnchor("btn_skip_day", { quiet = true, afterMs = delay }))) then
tracker.resetStreak()
tracker.noActionRounds = 0
tracker.dialogueStreak = 0
return true
end
if not hasBottomNavHud and not M.isInCity(r, opts.anchors) and r.exists("dialogue_next_arrow", { quiet = true }) then
if tracker.dialogueStreak < 2 then
tracker.dialogueStreak = tracker.dialogueStreak + 1
if r.tapAnchor("dialogue_next_arrow", { quiet = true, afterMs = math.floor(delay * 0.7) }) then
tracker.resetStreak()
tracker.noActionRounds = 0
return true
end
else
tracker.dialogueStreak = 0
end
else
tracker.dialogueStreak = 0
end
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
local onTrialsPopup = opts.anchors and (
(opts.anchors.trials_task_popup_marker and r.exists("trials_task_popup_marker", { quiet = true }))
or (opts.anchors.trials_achievement_popup_marker and r.exists("trials_achievement_popup_marker", { quiet = true }))
)
local onRegularEvents = opts.anchors and opts.anchors.events_regular_screen_header
and r.exists("events_regular_screen_header", { quiet = true })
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
end
local onCityOrTutorial = opts.anchors and (
(opts.anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
or (opts.anchors.tutorial_hand_dl and r.exists("tutorial_hand_dl", { quiet = true }))
or (opts.anchors.tutorial_hand_dr and r.exists("tutorial_hand_dr", { quiet = true }))
or (opts.anchors.tutorial_hand_down and r.exists("tutorial_hand_down", { quiet = true }))
or (opts.anchors.tutorial_hand_ul and r.exists("tutorial_hand_ul", { quiet = true }))
or (opts.anchors.tutorial_hand_ur_emblem_info and r.exists("tutorial_hand_ur_emblem_info", { quiet = true }))
or onTrialsPopup
)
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
if opts.anchors and opts.anchors.tutorial_hand_ur_emblem_info
and not M.isOnCityOrWorldHud(r, opts.anchors) then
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
if opts.anchors and (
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
local onCityOrWorldHudNow = opts.anchors and M.isOnCityOrWorldHud(r, opts.anchors) or false
local onFavoritesPanelNow = opts.anchors and opts.anchors.favorites_panel_screen_marker
and r.exists("favorites_panel_screen_marker", { quiet = true }) or false
local inSubscreen = opts.anchors and (
M.isVipScreen(r, opts.anchors)
or M.isBagScreen(r, opts.anchors)
or (opts.anchors.modal_bag_res_limit_warn and r.exists("modal_bag_res_limit_warn", { quiet = true }))
or (opts.anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }))
or (opts.anchors.research_screen_marker and r.exists("research_screen_marker", { quiet = true }))
or (opts.anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
or M.isArenaScreen(r, opts.anchors)
or (opts.anchors.modal_arena_list_header and r.exists("modal_arena_list_header", { quiet = true }))
or (opts.anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
or (opts.anchors.btn_hero_recruit_entry and r.exists("btn_hero_recruit_entry", { quiet = true }))
or (opts.anchors.btn_hero_recruit_entry_right and r.exists("btn_hero_recruit_entry_right", { quiet = true }))
or (opts.anchors.hero_card_recruitable_green and r.exists("hero_card_recruitable_green", { quiet = true }))
or (opts.anchors.hero_starup_screen_header and r.exists("hero_starup_screen_header", { quiet = true }))
or (opts.anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
or (opts.anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
or (not onCityOrWorldHudNow and not onFavoritesPanelNow
and opts.anchors.alliance_join_screen_marker and r.exists("alliance_join_screen_marker", { quiet = true }))
or (opts.anchors.btn_alliance_help_tile and r.exists("btn_alliance_help_tile", { quiet = true }))
or (opts.anchors.btn_alliance_chest_tile and r.exists("btn_alliance_chest_tile", { quiet = true }))
or (opts.anchors.btn_alliance_tech_tile and r.exists("btn_alliance_tech_tile", { quiet = true }))
or (opts.anchors.btn_alliance_shop_tile and r.exists("btn_alliance_shop_tile", { quiet = true }))
or M.isAllianceHelpScreen(r, opts.anchors)
or M.isAllianceChestScreen(r, opts.anchors)
or M.isAllianceTechScreen(r, opts.anchors)
or M.isAllianceShopScreen(r, opts.anchors)
or (opts.anchors.alliance_shop_confirm_header and r.exists("alliance_shop_confirm_header", { quiet = true }))
or (opts.anchors.events_regular_screen_header and r.exists("events_regular_screen_header", { quiet = true }))
or (opts.anchors.harvest_feast_screen_header and r.exists("harvest_feast_screen_header", { quiet = true }))
or (opts.anchors.login_gifts_free_header and r.exists("login_gifts_free_header", { quiet = true }))
or (opts.anchors.btn_alliance_tech_donate_blue and r.exists("btn_alliance_tech_donate_blue", { quiet = true }))
or M.isIntelScreen(r, opts.anchors)
or (opts.anchors.btn_intel_goto_view_blue and r.exists("btn_intel_goto_view_blue", { quiet = true }))
or (opts.anchors.btn_intel_goto_view_blue_720p and r.exists("btn_intel_goto_view_blue_720p", { quiet = true }))
or (opts.anchors.modal_intel_card_header_720p and r.exists("modal_intel_card_header_720p", { quiet = true }))
or (opts.anchors.btn_intel_rescue_green_720p and r.exists("btn_intel_rescue_green_720p", { quiet = true }))
or (not onCityOrWorldHudNow and opts.anchors.survivors_panel_overview_marker
and r.exists("survivors_panel_overview_marker", { quiet = true }))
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
or M.isHospitalScreen(r, opts.anchors)
)
local onHeroDetail = opts.anchors and (
(opts.anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
or (opts.anchors.hero_detail_tab_attr_3tab and r.exists("hero_detail_tab_attr_3tab", { quiet = true }))
or (opts.anchors.modal_hero_story_close_x and r.exists("modal_hero_story_close_x", { quiet = true }))
)
if onHeroDetail then
inSubscreen = true
end
local onBuildingSheet = not hasBottomNavHud and not onHeroDetail and opts.anchors and (
hasFurnitureDrawerUi
or (opts.anchors.btn_furnace_sheet_back and r.exists("btn_furnace_sheet_back", { quiet = true }))
or (not hasFurnitureDrawerUi and opts.anchors.btn_furnace_sheet_back_720p and r.exists("btn_furnace_sheet_back_720p", { quiet = true }))
or (opts.anchors.btn_panel_back and r.exists("btn_panel_back", { quiet = true }))
or (opts.anchors.btn_panel_back_short and r.exists("btn_panel_back_short", { quiet = true }))
or (opts.anchors.btn_prereq_goto_blue and r.exists("btn_prereq_goto_blue", { quiet = true }))
or (opts.anchors.btn_prereq_goto_blue_720p and r.exists("btn_prereq_goto_blue_720p", { quiet = true }))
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
or (opts.anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
)
if opts.anchors and opts.anchors.modal_alliance_switch_close_x
and M.dismissModalCloseX(r, tracker, opts.anchors, "modal_alliance_switch_close_x", {
reason = "dismiss_alliance_switch_modal",
afterMs = delay + 900,
resetDialogue = true,
}) then
return true
end
if not inCheckin and not inSubscreen and not onHeroDetail and not onBuildingSheet
and not (tracker and tracker.inAllianceFlow == true)
and r.tapAnchor("btn_confirm_green", { afterMs = delay }) then
tracker.resetStreak()
tracker.noActionRounds = 0
tracker.dialogueStreak = 0
return true
end
if not inSubscreen and not onHeroDetail and not onBuildingSheet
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
local onSurvivorArriveModal = opts.anchors and opts.anchors.modal_survivor_arrive_banner
and r.exists("modal_survivor_arrive_banner", { quiet = true })
if not inSubscreen and not onHeroDetail and not onBuildingSheet and not onSurvivorArriveModal
and r.tapAnchor("btn_welcome_survivors_blue", { afterMs = delay + 250 }) then
tracker.survivorsJustAccepted = true
r.trace("survivor_accepted", { source = "welcome_modal_interrupt" })
tracker.resetStreak()
tracker.noActionRounds = 0
tracker.dialogueStreak = 0
return true
end
if r.exists("btn_diamond_instant_yellow", { quiet = true }) then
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
local hasHighModalX = opts.anchors and opts.anchors.modal_wilderness_explore_close_x
and r.exists("modal_wilderness_explore_close_x", { quiet = true })
if not inSubscreen and not onHeroDetail and not onBuildingSheet and not hasHighModalX
and r.tapAnchor("banner_chapter_reward", { afterMs = delay + 250 }) then
tracker.resetStreak()
tracker.noActionRounds = 0
tracker.dialogueStreak = 0
return true
end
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
if r.tapAnchor("prompt_hero_continue_purple", { afterMs = delay + 350 })
or r.tapAnchor("prompt_hero_continue_blue", { afterMs = delay + 350 })
or (opts.anchors and opts.anchors.prompt_troop_unlock_continue
and r.tapAnchor("prompt_troop_unlock_continue", { quiet = true, afterMs = delay + 350 })) then
tracker.lastInterruptActionRound = tracker.totalRounds or 0
tracker.resetStreak()
tracker.noActionRounds = 0
tracker.dialogueStreak = 0
return true
end
if r.tapAnchor("prompt_recruit_tap_exit", { afterMs = delay + 350 })
or r.tapAnchor("banner_recruit_reward", { afterMs = delay + 350 }) then
tracker.lastInterruptActionRound = tracker.totalRounds or 0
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
if opts.anchors and opts.anchors.modal_survey_close_x
and M.dismissModalCloseX(r, tracker, opts.anchors, "modal_survey_close_x", {
reason = "dismiss_survey_modal",
afterMs = delay + 900,
resetDialogue = true,
}) then
return true
end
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
if opts.anchors and opts.anchors.modal_blizzard_close_x
and M.dismissModalCloseX(r, tracker, opts.anchors, "modal_blizzard_close_x", {
reason = "dismiss_blizzard_modal",
afterMs = delay + 900,
resetDialogue = true,
}) then
return true
end
if not tracker.inExploreCombat and opts.anchors and opts.anchors.intel_battle_victory_banner
and r.exists("intel_battle_victory_banner", { quiet = true }) then
tracker.lastExploreVictoryAt = os.time()
if opts.anchors.btn_explore_return_city
and r.tapAnchor("btn_explore_return_city", { quiet = true, afterMs = delay + 550 }) then
r.trace("explore_battle_win", { source = "global_interrupt_victory" })
r.trace("recovery", { reason = "dismiss_intel_victory_return_city" })
else
r.tap(720, 3040, { attach = "bottom", label = "intel_battle_victory_exit", afterMs = delay + 550 })
r.trace("recovery", { reason = "dismiss_intel_victory_banner" })
end
tracker.resetStreak()
tracker.noActionRounds = 0
tracker.dialogueStreak = 0
return true
end
if not tracker.inArenaFlow and opts.anchors and opts.anchors.arena_result_vs_badge
and r.exists("arena_result_vs_badge", { quiet = true }) then
r.tap(720, 3085, { attach = "bottom", label = "arena_result_exit", afterMs = delay + 450 })
r.trace("recovery", { reason = "dismiss_arena_result_overlay" })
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
function M.isLoadingSplash(r, anchors)
if not anchors or not anchors.game_loading_splash_logo then return false end
return r.exists("game_loading_splash_logo", { quiet = true })
end
function M.isArenaScreen(r, anchors)
if not anchors then return false end
if M.isOnCityOrWorldHud(r, anchors) then return false end
if (anchors.btn_world_march_deploy_blue and r.exists("btn_world_march_deploy_blue", { quiet = true }))
or (anchors.btn_world_gather_deploy_blue and r.exists("btn_world_gather_deploy_blue", { quiet = true }))
or (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
or (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
or (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
or (anchors.research_screen_marker and r.exists("research_screen_marker", { quiet = true }))
or (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true })) then
return false
end
return (anchors.arena_main_banner_marker and r.exists("arena_main_banner_marker", { quiet = true }))
or (anchors.arena_main_reward_icon and r.exists("arena_main_reward_icon", { quiet = true }))
or (anchors.arena_screen_header and r.exists("arena_screen_header", { quiet = true }))
or (anchors.arena_screen_header_16x9 and r.exists("arena_screen_header_16x9", { quiet = true }))
or false
end
function M.hasQuickQueueTab(r, anchors)
if not anchors then return false end
return (anchors.hud_quick_queue_tab_red and r.exists("hud_quick_queue_tab_red", { quiet = true }))
or (anchors.hud_quick_queue_tab and r.exists("hud_quick_queue_tab", { quiet = true }))
or (anchors.hud_quick_queue_tab_dark and r.exists("hud_quick_queue_tab_dark", { quiet = true }))
or (anchors.hud_quick_queue_tab_dusk and r.exists("hud_quick_queue_tab_dusk", { quiet = true }))
or (anchors.hud_quick_queue_tab_snow and r.exists("hud_quick_queue_tab_snow", { quiet = true }))
end
function M.openQuickQueue(r, anchors, delay)
local afterMs = delay or 550
if anchors and anchors.hud_quick_queue_tab_red
and r.tapAnchor("hud_quick_queue_tab_red", { quiet = true, afterMs = afterMs }) then
return true
end
if anchors and anchors.hud_quick_queue_tab
and r.tapAnchor("hud_quick_queue_tab", { quiet = true, afterMs = afterMs }) then
return true
end
if anchors and anchors.hud_quick_queue_tab_dark
and r.tapAnchor("hud_quick_queue_tab_dark", { quiet = true, afterMs = afterMs }) then
return true
end
if anchors and anchors.hud_quick_queue_tab_dusk
and r.tapAnchor("hud_quick_queue_tab_dusk", { quiet = true, afterMs = afterMs }) then
return true
end
if anchors and anchors.hud_quick_queue_tab_snow
and r.tapAnchor("hud_quick_queue_tab_snow", { quiet = true, afterMs = afterMs }) then
return true
end
return false
end
function M.isQuickQueueOpen(r, anchors)
if not anchors then return false end
if anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }) then
return false
end
if anchors.vip_screen_header and r.exists("vip_screen_header", { quiet = true }) then
return false
end
if (anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }))
or (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))
or (anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true }))
or (anchors.btn_world_gather_blue and r.exists("btn_world_gather_blue", { quiet = true }))
or (anchors.btn_intel_goto_view_blue and r.exists("btn_intel_goto_view_blue", { quiet = true })) then
return false
end
local hasDrawerOrCityCue = (anchors.quick_queue_drawer_marker and r.exists("quick_queue_drawer_marker", { quiet = true }))
or (anchors.quick_queue_close_arrow and r.exists("quick_queue_close_arrow", { quiet = true }))
or (anchors.quick_queue_close_arrow_16x9 and r.exists("quick_queue_close_arrow_16x9", { quiet = true }))
or (anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
or (anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true }))
or (anchors.hud_temp_badge and r.exists("hud_temp_badge", { quiet = true }))
if not hasDrawerOrCityCue then
return false
end
return (anchors.quick_queue_tab_city_active and r.exists("quick_queue_tab_city_active", { quiet = true }))
or (anchors.quick_queue_tab_city_inactive and r.exists("quick_queue_tab_city_inactive", { quiet = true }))
or (anchors.quick_queue_tab_daily_active and r.exists("quick_queue_tab_daily_active", { quiet = true }))
or (anchors.quick_queue_drawer_marker and r.exists("quick_queue_drawer_marker", { quiet = true }))
or (anchors.quick_queue_close_arrow and r.exists("quick_queue_close_arrow", { quiet = true }))
or (anchors.quick_queue_close_arrow_16x9 and r.exists("quick_queue_close_arrow_16x9", { quiet = true }))
end
function M.closeQuickQueue(r, anchors, delay)
local afterMs = delay or 450
if anchors and anchors.quick_queue_close_arrow
and r.tapAnchor("quick_queue_close_arrow", { quiet = true, afterMs = afterMs }) then
return true
end
if anchors and anchors.quick_queue_close_arrow_16x9
and r.tapAnchor("quick_queue_close_arrow_16x9", { quiet = true, afterMs = afterMs }) then
return true
end
if anchors and anchors.quick_queue_drawer_marker
and r.tapAnchor("quick_queue_drawer_marker", { quiet = true, afterMs = afterMs }) then
return true
end
r.tap(930, 1490, { attach = "left", label = "quick_queue_close_fixed", afterMs = afterMs })
return true
end
function M.isInCity(r, anchors)
if anchors and anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }) then
return false
end
local hasWorldBtn = r.exists("hud_world_btn", { quiet = true })
local bottomHud = hasWorldBtn
or (anchors and anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true }))
or (anchors and anchors.hud_btn_hero and r.exists("hud_btn_hero", { quiet = true }))
if not bottomHud then
return false
end
local hasFurnDrawerTab = r.exists("building_tab_furniture_inactive", { quiet = true })
or r.exists("building_tab_furniture_active", { quiet = true })
if (not hasWorldBtn and hasFurnDrawerTab)
or r.exists("btn_panel_back", { quiet = true })
or (anchors and anchors.btn_panel_back_short and r.exists("btn_panel_back_short", { quiet = true }))
or M.isQuickQueueOpen(r, anchors)
or (anchors and anchors.btn_furnace_sheet_back and r.exists("btn_furnace_sheet_back", { quiet = true }))
or (not hasFurnDrawerTab and anchors and anchors.btn_furnace_sheet_back_720p and r.exists("btn_furnace_sheet_back_720p", { quiet = true })) then
return false
end
return true
end
function M.isOnCityOrWorldHud(r, anchors)
if not anchors then return false end
if (anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
or (anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true })) then
return true
end
return M.isInCity(r, anchors)
end
function M.isBagScreen(r, anchors)
if not anchors then return false end
if M.isOnCityOrWorldHud(r, anchors) then return false end
if (anchors.mail_screen_header and r.exists("mail_screen_header", { quiet = true }))
or (anchors.btn_mail_claim_all and r.exists("btn_mail_claim_all", { quiet = true }))
or (anchors.mail_empty_text and r.exists("mail_empty_text", { quiet = true })) then
return false
end
return (anchors.bag_screen_marker and r.exists("bag_screen_marker", { quiet = true }))
or (anchors.bag_screen_stats_icon and r.exists("bag_screen_stats_icon", { quiet = true }))
end
function M.isMailScreen(r, anchors)
if not anchors then return false end
if M.isOnCityOrWorldHud(r, anchors) or M.isVipScreen(r, anchors) then
return false
end
if anchors.bag_screen_stats_icon and r.exists("bag_screen_stats_icon", { quiet = true }) then
return false
end
if not (anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true })) then
return false
end
return (anchors.mail_screen_header and r.exists("mail_screen_header", { quiet = true }))
or (anchors.btn_mail_claim_all and r.exists("btn_mail_claim_all", { quiet = true }))
or (anchors.mail_empty_text and r.exists("mail_empty_text", { quiet = true }))
or false
end
function M.isIntelScreen(r, anchors)
if not anchors or not anchors.intel_screen_marker then return false end
if M.isOnCityOrWorldHud(r, anchors) then return false end
if not (anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true })) then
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
function M.isConstructionSheet(r, anchors)
if not anchors then return false end
if M.isOnCityOrWorldHud(r, anchors) then return false end
if (anchors.btn_hero_recruit_entry and r.exists("btn_hero_recruit_entry", { quiet = true }))
or (anchors.btn_hero_recruit_entry_right and r.exists("btn_hero_recruit_entry_right", { quiet = true }))
or (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
or (anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
or (anchors.hero_card_recruitable_green and r.exists("hero_card_recruitable_green", { quiet = true })) then
return false
end
return (anchors.btn_furnace_speedup_left_half and r.exists("btn_furnace_speedup_left_half", { quiet = true }))
or (anchors.icon_upgrade_cancel_red and r.exists("icon_upgrade_cancel_red", { quiet = true }))
or (anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }))
end
function M.isVipScreen(r, anchors)
if not anchors or not anchors.vip_screen_header then return false end
if M.isOnCityOrWorldHud(r, anchors) then return false end
if M.isBagScreen(r, anchors)
or (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
or (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
or (anchors.events_regular_screen_header and r.exists("events_regular_screen_header", { quiet = true })) then
return false
end
return r.exists("vip_screen_header", { quiet = true })
end
function M.isAllianceTechScreen(r, anchors)
if not anchors then return false end
if not anchors.alliance_tech_screen_header and not anchors.alliance_tech_screen_header_16x9 then return false end
if M.isOnCityOrWorldHud(r, anchors) then return false end
if (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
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
function M.isHospitalScreen(r, anchors)
if not anchors or not anchors.hospital_screen_marker then return false end
if M.isOnCityOrWorldHud(r, anchors) then return false end
return r.exists("hospital_screen_marker", { quiet = true })
end
function M.isStoreScreen(r, anchors)
if not anchors or not anchors.store_vendor_screen_marker then return false end
if M.isOnCityOrWorldHud(r, anchors) then return false end
return r.exists("store_vendor_screen_marker", { quiet = true })
end
function M.tryTapSubscreenTutorialHand(r, tracker, anchors, opts)
if not anchors then return false end
if M.isOnCityOrWorldHud(r, anchors) then return false end
if (anchors.modal_cash_shop_header and r.exists("modal_cash_shop_header", { quiet = true }))
or (anchors.modal_first_topup_close_x and r.exists("modal_first_topup_close_x", { quiet = true }))
or (anchors.modal_first_topup_banner and r.exists("modal_first_topup_banner", { quiet = true }))
or (anchors.modal_milestone_pack_close_x and r.exists("modal_milestone_pack_close_x", { quiet = true }))
or (anchors.explore_battle_defeat_banner and r.exists("explore_battle_defeat_banner", { quiet = true }))
or (anchors.explore_battle_defeat_return_city and r.exists("explore_battle_defeat_return_city", { quiet = true }))
or (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true })) then
return false
end
local onArenaScreen = M.isArenaScreen(r, anchors)
if onArenaScreen and tracker then
tracker.inArenaFlow = true
end
local inArena = onArenaScreen or (tracker and tracker.inArenaFlow == true)
local defeatUntil = tonumber(M.persistGet(r, "explore_defeat_until_ts"))
local exploreDefeatLocked = type(defeatUntil) == "number" and os.time() < defeatUntil
if exploreDefeatLocked and not inArena and (
(anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
or (anchors.btn_explore_battle and r.exists("btn_explore_battle", { quiet = true }))
or (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))) then
return false
end
local delay = (opts and opts.afterMs) or ((tracker and tracker.actionDelayMs or 650) + 450)
for _, handName in ipairs({ "tutorial_hand_dl", "tutorial_hand_dr", "tutorial_hand_down", "tutorial_hand_ul", "tutorial_hand_ur_emblem_info" }) do
if anchors[handName] then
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
local onCenteredModal = anchors.modal_upgrade_close_x
and r.exists("modal_upgrade_close_x", { quiet = true })
local allowBottomRight = (opts and opts.allowBottomRight == true) or onCenteredModal or inArena
local inBottomRightPaidZone = (bx > 1050 and byBottom < 520 and not allowBottomRight)
local inTopRightCashZone = (bx > 1140 and byTop < 220 and handName ~= "tutorial_hand_ur_emblem_info")
if not inBottomRightPaidZone and not inTopRightCashZone
and not (tracker and tracker.isSameSpot(handName, px, py) and tracker.streak >= 4) then
if tracker then
tracker.tapMatch(r, anchors, handName, px, py, m, delay)
else
r.tap(tx, ty, { raw = true, label = handName, afterMs = delay })
end
r.trace("recovery", {
reason = "unblock_subscreen_tutorial_hand",
anchor = handName,
inArena = inArena,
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
end
end
end
if tracker and tracker._dismissSettleAnchor == key
and curRound <= ((tracker._dismissSettleRound or -99) + 1) then
tracker._dismissSettleAnchor = nil
tracker._dismissSettleRound = -1
lastMap[key] = curRound
tracker.lastBackOrCloseReason = "dismiss_settle"
tracker.lastBackOrCloseOutcome = "settle"
r.heartbeat("dismiss_settle")
r.sleep(opts.settleSleepMs or 850)
return true
end
local tries = (tracker and tracker.subscreenBackArrowTries) or 0
if tries >= 1 then
local nextTries = tries + 1
if tracker then
tracker.subscreenBackArrowTries = nextTries
tracker._dismissSettleAnchor = key
tracker._dismissSettleRound = curRound
tracker.lastBackOrCloseReason = "exit_subscreen_key_back"
tracker.lastBackOrCloseOutcome = "key_back"
end
if lastMap then lastMap[key] = curRound end
r.key("back", { afterMs = opts.keyAfterMs or (delay + 800) })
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
if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = opts.tapAfterMs or (delay + 750) }) then
local nextTries = tries + 1
if tracker then
tracker.subscreenBackArrowTries = nextTries
tracker._dismissSettleAnchor = key
tracker._dismissSettleRound = curRound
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
function M.tryBackOrClose(r, tracker, opts)
opts = opts or {}
local delay = tracker.actionDelayMs
local anchors = opts.anchors
tracker.lastBackOrCloseReason = nil
tracker.lastBackOrCloseOutcome = nil
local onCityOrWorldHud = M.isOnCityOrWorldHud(r, anchors)
if onCityOrWorldHud and M.isInCity(r, anchors) then
clearDismissGuards(tracker)
end
if M.isQuickQueueOpen(r, anchors) then
tracker._qqCloseTries = (tracker._qqCloseTries or 0) + 1
if tracker._qqCloseTries <= 2 then
M.closeQuickQueue(r, anchors, delay)
tracker.lastBackOrCloseReason = "close_quick_queue_drawer"
r.trace("recovery", { reason = "close_quick_queue_drawer", tries = tracker._qqCloseTries, streak = tracker.streak, noAction = tracker.noActionRounds })
tracker.resetStreak()
tracker.noActionRounds = 0
return true
end
end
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
local inFurnitureDrawer = anchors and (
(anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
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
local hasTopBackArrow = anchors and anchors.btn_top_left_back_arrow
and r.exists("btn_top_left_back_arrow", { quiet = true })
local onIntelMap = hasTopBackArrow and M.isIntelScreen(r, anchors)
if onIntelMap and M.tapBackArrowOrKey(r, tracker, anchors, { reason = "exit_intel_back_arrow", verifiedBackArrow = true }) then
return true
end
local onVipScreen = M.isVipScreen(r, anchors)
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
local onExploreDeploy = anchors and (
(anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
)
if onExploreDeploy and not hasGetMoreHeader and hasTopBackArrow
and M.tapBackArrowOrKey(r, tracker, anchors, { reason = "exit_explore_deploy_back_arrow", verifiedBackArrow = true }) then
return true
end
if not onCityOrWorldHud and not hasTopBackArrow
and M.dismissModalCloseX(r, tracker, anchors, "chapter_dialog_close", { reason = "close_modal", afterMs = delay }) then
return true
end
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
local onBarracksScreen = anchors and anchors.barracks_screen_marker
and r.exists("barracks_screen_marker", { quiet = true })
if not onIntelMap and not onVipScreen and not isSpeedupUi and not hasTopBackArrow
and not hasGetMoreHeader and not onBarracksScreen
and anchors and anchors.modal_wilderness_explore_close_x then
local wildOutcome = M.dismissModalCloseX(r, tracker, anchors, "modal_wilderness_explore_close_x", {
reason = "close_wilderness_explore_modal",
afterMs = delay + 900,
})
if wildOutcome then
if wildOutcome ~= "settle" then
tracker.wildernessModalCount = (tracker.wildernessModalCount or 0) + 1
tracker.wildernessModalJustClosed = true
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
return true
end
end
if not onCityOrWorldHud and not onIntelMap and not onVipScreen
and M.dismissModalCloseX(r, tracker, anchors, "modal_close_x_upper", {
reason = "close_upper_modal",
afterMs = delay + 900,
maxTries = 2,
}) then
return true
end
if not onCityOrWorldHud and not onIntelMap and not onVipScreen and not onExploreDeploy
and M.dismissModalCloseX(r, tracker, anchors, "modal_close_x_mid", {
reason = "close_mid_modal",
afterMs = delay + 900,
maxTries = 2,
}) then
return true
end
if M.isBagScreen(r, anchors) and not hasGetMoreHeader
and not (anchors and anchors.modal_bag_res_limit_warn and r.exists("modal_bag_res_limit_warn", { quiet = true })) then
if not M.tryTapSubscreenTutorialHand(r, tracker, anchors)
and hasTopBackArrow
and M.tapBackArrowOrKey(r, tracker, anchors, { reason = "exit_bag_back_arrow", verifiedBackArrow = true }) then
return true
end
end
if not onVipScreen and not onExploreDeploy and (hasGetMoreHeader or (not onCityOrWorldHud and not hasTopBackArrow))
and anchors and anchors.modal_get_more_close_x
and M.dismissModalCloseX(r, tracker, anchors, "modal_get_more_close_x", {
reason = "close_get_more_modal",
afterMs = delay + 900,
maxTries = 2,
}) then
return true
end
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
if not M.isOnCityOrWorldHud(r, anchors) and anchors and anchors.modal_return_welcome_x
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
local onMailOrAllianceHeader = anchors and (
M.isMailScreen(r, anchors)
or M.isAllianceHelpScreen(r, anchors)
or M.isAllianceChestScreen(r, anchors)
)
if not onMailOrAllianceHeader and anchors and anchors.btn_chat_close_x
and r.tapAnchor("btn_chat_close_x", { quiet = true, afterMs = delay + 300 }) then
r.trace("recovery", { reason = "exit_chat_close_x", streak = tracker.streak, noAction = tracker.noActionRounds })
tracker.resetStreak()
tracker.noActionRounds = 0
return true
end
local onRegularEventsSubscreen = anchors and anchors.events_regular_screen_header
and r.exists("events_regular_screen_header", { quiet = true })
if not M.isOnCityOrWorldHud(r, anchors) then
local backArrowExists = hasTopBackArrow
local onArenaSubscreen = M.isArenaScreen(r, anchors)
if onArenaSubscreen and tracker then
tracker.inArenaFlow = true
end
local inArenaTutorial = onArenaSubscreen or (tracker and tracker.inArenaFlow == true)
local maxHandTries = inArenaTutorial and 4 or 2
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
if anchors and anchors.modal_alliance_switch_close_x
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
local onConstructionSheet = M.isConstructionSheet(r, anchors)
if onConstructionSheet then
tracker.buildingDrawerDismissTries = (tracker.buildingDrawerDismissTries or 0) + 1
local attempt = tracker.buildingDrawerDismissTries
tracker.resetStreak()
tracker.noActionRounds = 0
if attempt == 2 then
r.trace("recovery", { reason = "dismiss_construction_sheet_key_back", attempt = attempt })
r.key("back", { afterMs = delay + 450 })
else
r.trace("recovery", { reason = "dismiss_construction_sheet_top", attempt = attempt })
r.tap(640, 520, { attach = "top", label = "dismiss_construction_sheet_top", afterMs = delay + 300 })
end
return true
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
if worldExit and anchors and anchors[worldExit] and r.exists(worldExit, { quiet = true }) then
tracker.worldExitTries = (tracker.worldExitTries or 0) + 1
local attempt = tracker.worldExitTries
if attempt >= 3 then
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
tracker.resetStreak()
tracker.noActionRounds = 0
return true
end
else
tracker.worldExitTries = 0
end
local hasWorldBtn = anchors and anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true })
if not hasWorldBtn and (r.exists("building_tab_furniture_inactive", { quiet = true })
or r.exists("building_tab_furniture_active", { quiet = true })) then
tracker.buildingDrawerDismissTries = (tracker.buildingDrawerDismissTries or 0) + 1
local attempt = tracker.buildingDrawerDismissTries
tracker.resetStreak()
tracker.noActionRounds = 0
if attempt == 1 then
r.trace("recovery", { reason = "exit_building_drawer_top", attempt = attempt })
r.tap(640, 520, { attach = "top", label = "exit_building_drawer_top", afterMs = delay + 300 })
elseif attempt == 2 then
r.trace("recovery", { reason = "exit_building_drawer_key_back", attempt = attempt })
r.key("back", { afterMs = delay + 900 })
else
r.trace("recovery", { reason = "exit_building_drawer_idle", attempt = attempt })
r.tap(520, 460, { attach = "top", label = "exit_building_drawer", afterMs = delay + 300 })
end
return true
else
tracker.buildingDrawerDismissTries = 0
end
local onTeamSetup = anchors and (
(anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
)
if not onTeamSetup and ((anchors and anchors.btn_furnace_drawer_upgrade and r.exists("btn_furnace_drawer_upgrade", { quiet = true }))
or (anchors and anchors.btn_build_bottom and r.exists("btn_build_bottom", { quiet = true }))
or (anchors and anchors.btn_build_bottom_v2 and r.exists("btn_build_bottom_v2", { quiet = true }))
or ((r.exists("hud_temp_badge", { quiet = true }) or (anchors and anchors.hud_temp_badge_frost and r.exists("hud_temp_badge_frost", { quiet = true }))) and not M.isInCity(r, anchors))) then
tracker.lastBackOrCloseReason = "dismiss_simple_building_drawer"
r.trace("recovery", { reason = "dismiss_simple_building_drawer", streak = tracker.streak, noAction = tracker.noActionRounds })
tracker.resetStreak()
tracker.noActionRounds = 0
r.tap(640, 520, {
attach = "top",
label = "dismiss_building_drawer",
afterMs = delay + 250,
})
return true
end
return false
end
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
end
package.loaded["whiteout.shared_formation"] = nil
package.preload["whiteout.shared_formation"] = function(...)
local nav = require("whiteout.common_nav")
local M = {}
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
end
package.loaded["whiteout.mod_exploration"] = nil
package.preload["whiteout.mod_exploration"] = function(...)
local nav = require("whiteout.common_nav")
local sharedFormation = require("whiteout.shared_formation")
local M = {}
function M.isInLiveCombat(r, anchors)
if not anchors then
return false
end
return (anchors.explore_combat_pause_btn and r.exists("explore_combat_pause_btn", { quiet = true }))
or (anchors.explore_combat_auto_btn and r.exists("explore_combat_auto_btn", { quiet = true }))
end
function M.isActive(r, anchors, tracker)
if tracker and tracker.inArenaFlow then
return false
end
local hasFightStart = (not anchors or anchors.btn_explore_fight_start)
and r.exists("btn_explore_fight_start", { quiet = true })
local hasNextStage = (not anchors or anchors.btn_explore_next_stage)
and r.exists("btn_explore_next_stage", { quiet = true })
return M.isInLiveCombat(r, anchors)
or r.exists("explore_skill_tutorial_tip", { quiet = true })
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
if tracker.exploreDefeated then
return triggerHookDefeat(r, "guide_explore_hook_post_interrupt", true)
end
if anchors and (
(anchors.explore_battle_defeat_banner and r.tapAnchor("explore_battle_defeat_banner", { quiet = true, afterMs = delay + 750 }))
or (anchors.explore_battle_defeat_return_city and r.tapAnchor("explore_battle_defeat_return_city", { quiet = true, afterMs = delay + 750 }))) then
r.resetStagnation()
return triggerHookDefeat(r, "guide_explore_hook", false)
end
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
local px, py, m = r.find("explore_skill_tutorial_tip", { quiet = true })
if px then
st.combatTicks = 0
st.postCombatNoUiTicks = 0
tracker.tapMatch(r, anchors, "explore_skill_tutorial_tip", px, py, m, delay + 600)
return
end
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
if r.tapAnchor("btn_explore_next_stage", { quiet = true, afterMs = delay + 700 }) then
resetHook(r)
tracker.resetStreak()
r.trace("explore_guide_next_stage", {})
return
end
end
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
local recentVictory = (tonumber(tracker.lastExploreVictoryAt) or 0) > 0
and (os.time() - tracker.lastExploreVictoryAt) <= 15
if recentVictory then
tracker.lastExploreVictoryAt = 0
resetHook(r)
tracker.resetStreak()
return returnState
end
if st.combatTicks >= 1 then
return triggerHookDefeat(r, "combat_returned_city_no_victory", false)
end
resetHook(r)
tracker.resetStreak()
return returnState
end
if not liveCombat and st.combatTicks >= 2 and ((anchors and anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
or (anchors and anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
or (anchors and anchors.btn_explore_battle and r.exists("btn_explore_battle", { quiet = true }))) then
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
if st.combatTicks < 45 or (not liveCombat and st.sawLiveCombat and st.postCombatNoUiTicks <= 5) then
st.combatTicks = st.combatTicks + 1
r.heartbeat("exploration_combat")
r.sleep(2000)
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
function M.registerFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "exp"
local chestOnly = opts.chestOnly == true
local maxBattles = tonumber(opts.maxBattles) or 2
local maxBattleEntryTries = tonumber(opts.maxBattleEntryTries) or 2
local onBlocked = opts.onBlocked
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
chestDone = false,
quickDeployed = false,
deployWait = 0,
battleEntryTries = 0,
deployHubLagTicks = 0,
combatTicks = 0,
sawLiveCombat = false,
postCombatNoUiTicks = 0,
inCombatCritical = false,
battlesWon = 0,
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
return nil
end
local function resetFlow(r)
leaveCombatCritical(r)
st.enterMisses = 0
st.hubWait = 0
st.cityReentryTries = 0
st.wrongSubscreenExits = 0
st.chestOpenTries = 0
st.chestSettleTicks = 0
st.chestDone = false
st.quickDeployed = false
st.deployWait = 0
st.battleEntryTries = 0
st.deployHubLagTicks = 0
st.combatTicks = 0
st.sawLiveCombat = false
st.postCombatNoUiTicks = 0
st.inCombatCritical = false
st.battlesWon = 0
st.exitTicks = 0
st.exitLoops = 0
tracker.inExploreCombat = false
end
local function finishFlow(r, reason)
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
local targetUntil = os.time() + 300
if (tonumber(nav.persistGet(r, "explore_defeat_until_ts")) or 0) < targetUntil then
nav.persistSet(r, "explore_defeat_until_ts", targetUntil)
end
if not (alreadyTapped and type(source) == "string" and source:find("post_interrupt", 1, true)) then
r.trace("explore_battle_defeat", { source = source or "flow", battlesWon = st.battlesWon })
end
tracker.exploreDefeated = false
if type(opts.onDefeat) == "function" then
opts.onDefeat(r)
else
tracker.exploreDefeatRound = tracker.totalRounds or 0
if summary then
summary.exploreDefeats = (summary.exploreDefeats or 0) + 1
end
end
st.exitTicks = 0
if nav.isInCity(r, anchors) then
return finishFlow(r, "exploration_defeat_yield")
end
return sExit
end
rt.state(sEnter, function(r)
leaveCombatCritical(r)
st.sawLiveCombat = false
st.postCombatNoUiTicks = 0
if tracker.exploreDefeated then
return handleDefeat(r, "enter_post_interrupt", true)
end
if hasDefeatModal(r) then
return handleDefeat(r, "enter_defeat_banner", false)
end
if M.isInLiveCombat(r, anchors)
or r.exists("btn_explore_return_city", { quiet = true })
or r.exists("btn_explore_next_stage", { quiet = true })
or r.exists("explore_skill_tutorial_tip", { quiet = true }) then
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
if tracker.exploreDefeated then
return handleDefeat(r, "hub_post_interrupt", true)
end
if hasDefeatModal(r) then
return handleDefeat(r, "hub_defeat_banner", false)
end
if r.tapAnchor("btn_explore_claim_chest", { quiet = true, afterMs = delay + 700 }) then
st.chestDone = true
st.hubWait = 0
if summary then
summary.exploreChestClaimed = true
end
r.trace("explore_chest_claimed", {})
return
end
if nav.dismissModalCloseX(r, tracker, anchors, "modal_close_x_upper", { reason = "close_upper_modal", afterMs = delay + 900 }) then
st.chestDone = true
st.hubWait = 0
return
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
or r.exists("btn_explore_battle", { quiet = true })) then
st.chestDone = true
r.trace("explore_chest_empty", {})
end
if st.chestDone then
if chestOnly or st.battlesWon >= maxBattles then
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
if r.tapAnchor("btn_explore_battle", { quiet = true, afterMs = delay + 900 }) then
st.battleEntryTries = st.battleEntryTries + 1
st.quickDeployed = false
st.deployWait = 0
st.deployHubLagTicks = 0
st.combatTicks = 0
return sDeploy
end
end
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
if st.hubWait >= 2 and st.cityReentryTries < 1 and nav.isInCity(r, anchors)
and r.tapAnchor("hud_btn_explore", { quiet = true, afterMs = delay + 900 }) then
st.cityReentryTries = st.cityReentryTries + 1
st.hubWait = 0
r.trace("explore_hub_city_retap", { attempt = st.cityReentryTries })
return
end
if st.hubWait >= 2 and st.wrongSubscreenExits < 1
and anchors and anchors.hero_list_header and r.exists("hero_list_header", { quiet = true })
and anchors.btn_top_left_back_arrow
and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 }) then
st.wrongSubscreenExits = st.wrongSubscreenExits + 1
st.hubWait = 0
r.trace("explore_hub_exit_wrong_subscreen", { screen = "hero_list" })
return sEnter
end
st.hubWait = st.hubWait + 1
r.heartbeat("explore_hub_wait")
if st.hubWait >= 9 then
if st.battlesWon == 0 and not st.chestDone and type(onBlocked) == "function" then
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
if nav.isInCity(r, anchors) then
return finishFlow(r, "exploration_deploy_returned_city")
end
if r.tapAnchor("btn_explore_claim_chest", { quiet = true, afterMs = delay + 700 }) then
st.chestDone = true
if summary then
summary.exploreChestClaimed = true
end
r.trace("explore_chest_claimed", { source = "deploy_late_popup" })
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
or r.exists("explore_skill_tutorial_tip", { quiet = true }) then
st.combatTicks = 0
tracker.inExploreCombat = true
return sCombat
end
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
if tracker.exploreDefeated then
return handleDefeat(r, "combat_post_interrupt", true)
end
if hasDefeatModal(r) then
return handleDefeat(r, "combat_defeat_banner", false)
end
local px, py, m = r.find("explore_skill_tutorial_tip", { quiet = true })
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
if st.battlesWon < maxBattles and hasNext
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
local liveCombat = M.isInLiveCombat(r, anchors)
if liveCombat then
tracker.inExploreCombat = true
st.sawLiveCombat = true
st.postCombatNoUiTicks = 0
enterCombatCritical(r)
st.combatTicks = st.combatTicks + 1
if st.combatTicks <= 45 then
r.heartbeat("exploration_combat")
r.sleep(2000)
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
if st.combatTicks >= 2 and (hasExploreHubHeader(r)
or r.exists("btn_explore_battle", { quiet = true })) then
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
if st.sawLiveCombat then
st.postCombatNoUiTicks = st.postCombatNoUiTicks + 1
if st.postCombatNoUiTicks == 2 or st.postCombatNoUiTicks == 4 then
r.tap(720, 900, { attach = "center", label = "explore_victory_anim_skip", afterMs = delay + 550 })
r.trace("explore_post_combat_anim_skip", { ticks = st.postCombatNoUiTicks })
return
end
end
st.combatTicks = st.combatTicks + 1
if st.combatTicks <= 45 or (st.sawLiveCombat and st.postCombatNoUiTicks <= 5) then
r.heartbeat("exploration_combat")
r.sleep(2000)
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
return finishFlow(r, "exploration_complete")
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
return M
end
package.loaded["whiteout.mod_hero"] = nil
package.preload["whiteout.mod_hero"] = function(...)
local nav = require("whiteout.common_nav")
local M = {}
function M.isOnRecruitScreen(r, anchors)
return (anchors.hero_recruit_screen_marker and r.exists("hero_recruit_screen_marker", { quiet = true }))
or (anchors.hero_recruit_screen_marker_v2 and r.exists("hero_recruit_screen_marker_v2", { quiet = true }))
or false
end
function M.tryFreeRecruit(r, tracker, anchors)
local px, py, m = r.find("btn_recruit_free_green", { quiet = true })
if px then
if not (tracker.isSameSpot("btn_recruit_free_green", px, py) and tracker.streak >= 2) then
tracker.guidePendingKeyConfirm = false
r.resetStagnation()
tracker.tapMatch(r, anchors, "btn_recruit_free_green", px, py, m, tracker.actionDelayMs + 1200)
return true
end
end
return false
end
local function tryTapKeyConfirm(r, anchors, afterMs)
if not (anchors and anchors.btn_hero_key_confirm_yellow) then
return false
end
if (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
or (anchors.modal_cash_shop_header and r.exists("modal_cash_shop_header", { quiet = true }))
or (anchors.modal_first_topup_banner and r.exists("modal_first_topup_banner", { quiet = true }))
or (anchors.modal_first_topup_close_x and r.exists("modal_first_topup_close_x", { quiet = true })) then
return false
end
return r.tapAnchor("btn_hero_key_confirm_yellow", { quiet = true, afterMs = afterMs }) == true
end
function M.tryFreeOrKeyRecruit(r, tracker, anchors, maxKeyRecruits)
local cap = tonumber(maxKeyRecruits) or 2
if tracker.guidePendingKeyConfirm then
local hasConfirmUi = (anchors.btn_hero_key_confirm_yellow and r.exists("btn_hero_key_confirm_yellow", { quiet = true }))
or (anchors.alliance_shop_confirm_header and r.exists("alliance_shop_confirm_header", { quiet = true }))
if hasConfirmUi then
if (tracker.guideKeyConfirmTries or 0) >= 2 then
tracker.guidePendingKeyConfirm = false
tracker.guideKeyConfirmTries = 0
if not r.tapAnchor("modal_close_x_mid", { quiet = true, afterMs = tracker.actionDelayMs + 350 }) then
r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = tracker.actionDelayMs + 750 })
end
r.trace("guide_hero_key_confirm_breaker", {})
return false
end
if tryTapKeyConfirm(r, anchors, tracker.actionDelayMs + 2000) then
tracker.guideKeyConfirmTries = (tracker.guideKeyConfirmTries or 0) + 1
r.resetStagnation()
r.trace("guide_hero_key_confirm", { attempt = tracker.guideKeyConfirmTries })
return true
end
tracker.guideKeyConfirmTries = (tracker.guideKeyConfirmTries or 0) + 1
return false
end
end
if M.tryFreeRecruit(r, tracker, anchors) then
tracker.guideKeyConfirmTries = 0
return true
end
if M.isOnRecruitScreen(r, anchors) then
tracker.guidePendingKeyConfirm = false
tracker.guideKeyConfirmTries = 0
if (tracker.guideKeyRecruits or 0) < cap then
for _, keyAnchor in ipairs({ "btn_recruit_silver_key_x1", "btn_recruit_silver_key_x2", "btn_recruit_silver_key_multi", "btn_recruit_gold_key_multi", "btn_recruit_gold_key_x1" }) do
if anchors[keyAnchor] then
local px, py, m = r.find(keyAnchor, { quiet = true })
if px and not (tracker.isSameSpot(keyAnchor, px, py) and tracker.streak >= 2) then
tracker.guideKeyRecruits = (tracker.guideKeyRecruits or 0) + 1
tracker.guidePendingKeyConfirm = true
tracker.guideKeyConfirmTries = 0
r.resetStagnation()
tracker.tapMatch(r, anchors, keyAnchor, px, py, m, tracker.actionDelayMs + 1500)
r.trace("guide_hero_key_recruit", { anchor = keyAnchor, count = tracker.guideKeyRecruits })
return true
end
end
end
end
end
return false
end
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
function M.registerFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "hero"
local recruitOnly = opts.recruitOnly == true
local maxFreeRecruits = tonumber(opts.maxFreeRecruits) or 3
local maxKeyRecruits = recruitOnly and 0 or (tonumber(opts.maxKeyRecruits) or 3)
local maxHeroBrowse = tonumber(opts.maxHeroBrowse) or 4
local maxLevelUpsPerHero = tonumber(opts.maxLevelUpsPerHero) or 15
local maxStarUpsPerHero = tonumber(opts.maxStarUpsPerHero) or 6
local maxSkillUpsPerHero = tonumber(opts.maxSkillUpsPerHero) or 6
local heroRecruitCooldownRounds = tonumber(opts.heroRecruitCooldownRounds) or 15
local isRecruitCoolingFn = opts.isRecruitCooling
local onRecruitEmpty = opts.onRecruitEmpty
local onEmptyVisit = opts.onEmptyVisit
local nextState = opts.nextState
local summary = opts.summary
local delay = tracker.actionDelayMs
local SKILL_SLOTS = {
{ x = 250, y = 940, label = "hero_skill_slot_1" },
{ x = 160, y = 1265, label = "hero_skill_slot_2" },
{ x = 250, y = 1595, label = "hero_skill_slot_3" },
{ x = 1185, y = 940, label = "hero_skill_slot_4" },
{ x = 1280, y = 1265, label = "hero_skill_slot_5" },
{ x = 1185, y = 1595, label = "hero_skill_slot_6" },
}
local sEnter = prefix .. "_enter"
local sList = prefix .. "_list"
local sRecruit = prefix .. "_recruit"
local sDetail = prefix .. "_detail"
local sExit = prefix .. "_exit"
local st = {
enterMisses = 0,
listWait = 0,
recruitEntryMisses = 0,
recruitDone = false,
freeRecruits = 0,
keyRecruits = 0,
shardUnlocks = 0,
pendingShardUnlock = false,
shardUnlockRecorded = false,
shardUnlockTicks = 0,
pendingDetailShardReveal = false,
detailShardRevealTicks = 0,
pendingKeyConfirm = false,
keyConfirmTries = 0,
recruitAnimTicks = 0,
levelUpDone = false,
topHeroInspected = false,
heroBrowseCount = 0,
heroLevelTaps = 0,
heroLevelShortage = false,
totalLevelUps = 0,
starUpChecked = false,
heroStarUps = 0,
totalStarUps = 0,
skillChecked = false,
inSkillTab = false,
skillSlotIdx = 1,
skillSlotTapped = false,
skillSlotTaps = 0,
heroSkillUps = 0,
totalSkillUps = 0,
storyChecked = false,
storyBoxTapped = false,
storyTabSwitches = 0,
storyChecks = 0,
storyClaimed = 0,
detailWait = 0,
detailFadeSettleTicks = 0,
exitTicks = 0,
exitLoops = 0,
}
local function isHeroAttrTab(r)
return (anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
or (anchors.hero_detail_tab_attr_3tab and r.exists("hero_detail_tab_attr_3tab", { quiet = true }))
or false
end
local function resetHeroDetailState()
st.heroLevelTaps = 0
st.heroLevelShortage = false
st.starUpChecked = false
st.heroStarUps = 0
st.skillChecked = false
st.inSkillTab = false
st.skillSlotIdx = 1
st.skillSlotTapped = false
st.skillSlotTaps = 0
st.heroSkillUps = 0
st.storyChecked = false
st.storyBoxTapped = false
st.storyTabSwitches = 0
st.detailWait = 0
st.detailFadeSettleTicks = 0
end
local function resetFlow()
st.enterMisses = 0
st.listWait = 0
st.recruitEntryMisses = 0
st.recruitDone = false
st.freeRecruits = 0
st.keyRecruits = 0
st.shardUnlocks = 0
st.pendingShardUnlock = false
st.shardUnlockRecorded = false
st.shardUnlockTicks = 0
st.pendingDetailShardReveal = false
st.detailShardRevealTicks = 0
st.pendingKeyConfirm = false
st.keyConfirmTries = 0
st.recruitAnimTicks = 0
st.levelUpDone = false
st.topHeroInspected = false
st.heroBrowseCount = 0
st.totalLevelUps = 0
st.totalStarUps = 0
st.totalSkillUps = 0
st.storyChecks = 0
st.storyClaimed = 0
resetHeroDetailState()
st.exitTicks = 0
st.exitLoops = 0
end
local function hasRecruitEntry(r)
return (anchors.btn_hero_recruit_entry and r.exists("btn_hero_recruit_entry", { quiet = true }))
or (anchors.btn_hero_recruit_entry_right and r.exists("btn_hero_recruit_entry_right", { quiet = true }))
or false
end
local function tapRecruitEntry(r, afterMs)
if anchors.btn_hero_recruit_entry_right
and r.tapAnchor("btn_hero_recruit_entry_right", { quiet = true, afterMs = afterMs }) then
return true
end
if anchors.btn_hero_recruit_entry
and r.tapAnchor("btn_hero_recruit_entry", { quiet = true, afterMs = afterMs }) then
return true
end
return false
end
local function finishFlow(r, reason)
local wasEmpty = (st.freeRecruits == 0 and st.keyRecruits == 0 and st.shardUnlocks == 0
and st.totalLevelUps == 0 and st.totalStarUps == 0 and st.totalSkillUps == 0)
if wasEmpty then
r.trace("hero_all_capped_or_empty", { reason = reason or "hero_complete", topHeroInspected = st.topHeroInspected == true })
if type(onEmptyVisit) == "function" then
onEmptyVisit(r, reason)
end
end
resetFlow()
tracker.inHeroDetail = false
tracker.resetStreak()
if nextState then
return nextState
end
r.succeed(reason or "hero_complete")
end
rt.state(sEnter, function(r)
if r.exists("hero_list_header", { quiet = true })
or hasRecruitEntry(r)
or (anchors.hero_card_recruitable_green and r.exists("hero_card_recruitable_green", { quiet = true })) then
st.enterMisses = 0
st.listWait = 0
return sList
end
if M.isOnRecruitScreen(r, anchors)
or r.exists("btn_recruit_free_green", { quiet = true }) then
st.enterMisses = 0
st.recruitAnimTicks = 0
local recruitCooling = (tracker.heroRecruitSkipUntil or 0) > (tracker.totalRounds or 0)
if recruitCooling and not r.exists("btn_recruit_free_green", { quiet = true }) then
st.recruitDone = true
if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 }) then
st.listWait = 0
return sList
end
st.exitTicks = 0
return sExit
end
return sRecruit
end
local inBuildingDrawerHero = (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
if not nav.isOnCityOrWorldHud(r, anchors) and not inBuildingDrawerHero
and (((anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }))
and anchors.hero_starup_screen_header and r.exists("hero_starup_screen_header", { quiet = true }))
or isHeroAttrTab(r)
or (anchors.modal_hero_story_close_x and r.exists("modal_hero_story_close_x", { quiet = true }))
or (anchors.hero_detail_tab_skill_active_red and r.exists("hero_detail_tab_skill_active_red", { quiet = true }))) then
st.enterMisses = 0
st.recruitDone = true
resetHeroDetailState()
return sDetail
end
if r.tapAnchor("hud_btn_hero", { quiet = true, afterMs = delay + 550 }) then
st.enterMisses = 0
st.listWait = 0
return sList
end
st.enterMisses = st.enterMisses + 1
if nav.isInCity(r, anchors) and st.enterMisses >= 2 then
r.heartbeat("skip_hero")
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
if st.pendingShardUnlock then
if (anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
or (anchors.btn_hero_detail_recruit_blue and r.exists("btn_hero_detail_recruit_blue", { quiet = true })) then
st.pendingShardUnlock = false
st.shardUnlockRecorded = false
st.shardUnlockTicks = 0
st.heroBrowseCount = 0
resetHeroDetailState()
return sDetail
end
if r.exists("hero_list_header", { quiet = true }) or hasRecruitEntry(r) then
st.pendingShardUnlock = false
st.shardUnlockRecorded = false
st.shardUnlockTicks = 0
elseif anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }) then
st.shardUnlockTicks = st.shardUnlockTicks + 1
if st.shardUnlockTicks >= 2 then
st.pendingShardUnlock = false
st.shardUnlockRecorded = false
st.shardUnlockTicks = 0
st.heroBrowseCount = 0
resetHeroDetailState()
return sDetail
end
r.sleep(350)
return
else
if (anchors.btn_confirm_blue and r.tapAnchor("btn_confirm_blue", { quiet = true, afterMs = delay + 900 }))
or (anchors.prompt_hero_continue_purple and r.tapAnchor("prompt_hero_continue_purple", { quiet = true, afterMs = delay + 600 }))
or (anchors.prompt_hero_continue_blue and r.tapAnchor("prompt_hero_continue_blue", { quiet = true, afterMs = delay + 600 }))
or (anchors.prompt_tap_to_exit and r.tapAnchor("prompt_tap_to_exit", { quiet = true, afterMs = delay + 600 })) then
if not st.shardUnlockRecorded then
st.shardUnlockRecorded = true
st.shardUnlocks = st.shardUnlocks + 1
if summary then
summary.heroFreeRecruited = (summary.heroFreeRecruited or 0) + 1
end
r.trace("hero_shard_unlock", { count = st.shardUnlocks })
r.trace("hero_free_recruit", { count = st.shardUnlocks, source = "shard_unlock" })
end
st.shardUnlockTicks = 0
r.resetStagnation()
return
end
st.shardUnlockTicks = st.shardUnlockTicks + 1
r.heartbeat("hero_shard_unlock_anim")
if st.shardUnlockTicks == 2 or st.shardUnlockTicks == 4 then
if not st.shardUnlockRecorded then
st.shardUnlockRecorded = true
st.shardUnlocks = st.shardUnlocks + 1
if summary then
summary.heroFreeRecruited = (summary.heroFreeRecruited or 0) + 1
end
r.trace("hero_shard_unlock", { count = st.shardUnlocks })
r.trace("hero_free_recruit", { count = st.shardUnlocks, source = "shard_unlock" })
end
r.tap(720, 3110, { attach = "bottom", label = "dismiss_hero_unlock_reveal", afterMs = delay + 500 })
return
end
if st.shardUnlockTicks >= 6 then
st.pendingShardUnlock = false
st.shardUnlockRecorded = false
st.shardUnlockTicks = 0
else
return
end
end
end
if not recruitOnly and st.shardUnlocks < 3 and anchors.hero_card_recruitable_green then
local rx, ry, rm = r.find("hero_card_recruitable_green", { quiet = true })
if rx and not (tracker.isSameSpot("hero_card_recruitable_green", rx, ry) and tracker.streak >= 2) then
tracker.tapMatch(r, anchors, "hero_card_recruitable_green", rx, ry, rm, delay + 1100)
st.pendingShardUnlock = true
st.shardUnlockRecorded = false
st.shardUnlockTicks = 0
st.listWait = 0
r.resetStagnation()
r.trace("hero_shard_card_tapped", { x = rx, y = ry })
return
end
end
local recruitEmptyUntil = tonumber(nav.persistGet(r, "hero_recruit_empty_until_ts"))
local persistedRecruitCooling = type(recruitEmptyUntil) == "number" and os.time() < recruitEmptyUntil
local recruitCooling = ((tracker.heroRecruitSkipUntil or 0) > (tracker.totalRounds or 0))
or persistedRecruitCooling
or (type(isRecruitCoolingFn) == "function" and isRecruitCoolingFn() == true)
if not st.recruitDone and not recruitCooling then
if M.isOnRecruitScreen(r, anchors)
or r.exists("btn_recruit_free_green", { quiet = true }) then
st.recruitEntryMisses = 0
st.recruitAnimTicks = 0
return sRecruit
end
if tapRecruitEntry(r, delay + 650) then
st.listWait = 0
st.recruitEntryMisses = 0
st.recruitAnimTicks = 0
return sRecruit
end
if r.exists("hero_list_header", { quiet = true }) then
st.recruitEntryMisses = st.recruitEntryMisses + 1
if st.recruitEntryMisses >= 2 then
st.recruitDone = true
st.listWait = 0
r.trace("hero_recruit_entry_miss_fallback", { misses = st.recruitEntryMisses })
end
end
end
if st.recruitDone or recruitCooling then
st.recruitDone = true
if recruitOnly or st.levelUpDone then
st.exitTicks = 0
return sExit
end
local px, py, m = r.find("hero_list_red_dot", { quiet = true })
if px then
tracker.tapMatch(r, anchors, "hero_list_red_dot", px, py, m, delay + 550)
st.heroBrowseCount = 0
resetHeroDetailState()
return sDetail
end
if not st.topHeroInspected and (r.exists("hero_list_header", { quiet = true }) or hasRecruitEntry(r)) then
st.topHeroInspected = true
r.tap(210, 620, { attach = "top_left", label = "hero_list_top_card_inspect", afterMs = delay + 650 })
st.heroBrowseCount = 0
resetHeroDetailState()
r.trace("hero_list_inspect_top_card", {})
return sDetail
end
if r.exists("hero_list_header", { quiet = true }) or hasRecruitEntry(r) then
st.levelUpDone = true
r.trace("hero_levelup_none", { topHeroInspected = st.topHeroInspected == true })
st.exitTicks = 0
return sExit
end
end
st.listWait = st.listWait + 1
r.heartbeat("hero_list_wait")
if st.listWait >= 8 then
st.exitTicks = 0
return sExit
end
r.sleep(450)
end)
rt.state(sRecruit, function(r)
if st.pendingKeyConfirm then
local hasConfirmUi = (anchors.btn_hero_key_confirm_yellow and r.exists("btn_hero_key_confirm_yellow", { quiet = true }))
or (anchors.alliance_shop_confirm_header and r.exists("alliance_shop_confirm_header", { quiet = true }))
if hasConfirmUi then
if st.keyConfirmTries >= 2 then
if not r.tapAnchor("modal_close_x_mid", { quiet = true, afterMs = delay + 350 }) then
r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 })
end
st.pendingKeyConfirm = false
st.keyConfirmTries = 0
st.recruitDone = true
tracker.heroRecruitSkipUntil = (tracker.totalRounds or 0) + heroRecruitCooldownRounds
r.trace("hero_key_confirm_breaker", { attempts = 2, untilRound = tracker.heroRecruitSkipUntil })
if type(onRecruitEmpty) == "function" then
onRecruitEmpty(r)
end
st.exitTicks = 0
return sExit
end
if tryTapKeyConfirm(r, anchors, delay + 2000) then
st.keyConfirmTries = st.keyConfirmTries + 1
st.recruitAnimTicks = 0
r.resetStagnation()
r.trace("hero_key_recruit_confirmed", { count = st.keyRecruits, attempt = st.keyConfirmTries })
return
end
st.keyConfirmTries = st.keyConfirmTries + 1
r.heartbeat("hero_key_confirm_wait")
return
end
end
if st.freeRecruits < maxFreeRecruits and r.exists("btn_recruit_free_green", { quiet = true }) then
if r.tapAnchor("btn_recruit_free_green", { quiet = true, afterMs = delay + 1500 }) then
st.freeRecruits = st.freeRecruits + 1
st.pendingKeyConfirm = false
st.keyConfirmTries = 0
st.recruitAnimTicks = 0
r.resetStagnation()
if summary then
summary.heroFreeRecruited = st.freeRecruits
end
r.trace("hero_free_recruit", { count = st.freeRecruits })
return
end
end
local hasDiamondOverlay = anchors.btn_diamond_instant_yellow
and r.exists("btn_diamond_instant_yellow", { quiet = true })
if not hasDiamondOverlay and st.keyRecruits < maxKeyRecruits and M.isOnRecruitScreen(r, anchors) then
st.pendingKeyConfirm = false
st.keyConfirmTries = 0
for _, keyAnchor in ipairs({ "btn_recruit_silver_key_multi", "btn_recruit_gold_key_multi", "btn_recruit_silver_key_x2", "btn_recruit_silver_key_x1", "btn_recruit_gold_key_x1" }) do
if anchors[keyAnchor] and r.exists(keyAnchor, { quiet = true }) then
if r.tapAnchor(keyAnchor, { quiet = true, afterMs = delay + 1200 }) then
st.keyRecruits = st.keyRecruits + 1
st.pendingKeyConfirm = true
st.keyConfirmTries = 0
st.recruitAnimTicks = 0
r.resetStagnation()
if summary then
summary.heroFreeRecruited = (summary.heroFreeRecruited or 0) + 1
end
r.trace("hero_key_recruit", { anchor = keyAnchor, count = st.keyRecruits })
return
end
end
end
end
if M.isOnRecruitScreen(r, anchors) then
if st.freeRecruits == 0 and st.keyRecruits == 0 then
tracker.heroRecruitSkipUntil = (tracker.totalRounds or 0) + heroRecruitCooldownRounds
nav.persistSet(r, "hero_recruit_empty_until_ts", os.time() + 180)
r.trace("hero_recruit_cooldown_set", { untilRound = tracker.heroRecruitSkipUntil, cooldownSec = 180 })
if type(onRecruitEmpty) == "function" then
onRecruitEmpty(r)
end
end
st.recruitDone = true
st.pendingKeyConfirm = false
st.recruitAnimTicks = 0
if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 }) then
st.listWait = 0
return sList
end
st.exitTicks = 0
return sExit
end
if r.exists("hero_list_header", { quiet = true }) then
st.recruitDone = true
st.listWait = 0
return sList
end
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
tracker.inHeroDetail = true
if anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }) then
if anchors.modal_get_more_close_x
and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delay + 350 }) then
st.detailWait = 0
if not st.inSkillTab then
st.heroLevelShortage = true
st.heroLevelTaps = maxLevelUpsPerHero
r.trace("hero_detail_shortage_close", { reason = "hero_exp_shortage", heroTaps = st.heroLevelTaps })
else
st.skillSlotIdx = st.skillSlotIdx + 1
st.skillSlotTapped = false
st.skillSlotTaps = 0
r.trace("hero_detail_shortage_close", { reason = "skill_manual_shortage", slot = st.skillSlotIdx })
end
return
end
end
if anchors.modal_hero_story_close_x then
local sx, sy, sm = r.find("modal_hero_story_close_x", { quiet = true })
if sx then
st.detailWait = 0
r.resetStagnation()
if not st.storyBoxTapped then
st.storyBoxTapped = true
local scale = (sm and sm.scale) or 1
local boxX = math.floor(sx - 144 * scale + 0.5)
local boxY = math.floor(sy + 484 * scale + 0.5)
r.tap(boxX, boxY, { raw = true, label = "hero_story_box_claim", afterMs = delay + 650 })
st.storyClaimed = st.storyClaimed + 1
r.trace("hero_story_checked", { count = st.storyClaimed, tabSwitch = st.storyTabSwitches, boxX = boxX, boxY = boxY })
return
end
if st.storyTabSwitches < 4 and anchors.hero_story_tab_red_dot
and r.tapAnchor("hero_story_tab_red_dot", { quiet = true, afterMs = delay + 450 }) then
st.storyTabSwitches = st.storyTabSwitches + 1
st.storyBoxTapped = false
r.trace("hero_story_switch_tab", { tabSwitch = st.storyTabSwitches })
return
end
st.storyChecked = true
st.storyBoxTapped = false
st.storyTabSwitches = 0
tracker.tapMatch(r, anchors, "modal_hero_story_close_x", sx, sy, sm, delay + 550)
r.trace("hero_story_closed", { checks = st.storyChecks, claimed = st.storyClaimed })
return
end
end
if anchors.hero_starup_screen_header and r.exists("hero_starup_screen_header", { quiet = true }) then
st.starUpChecked = true
st.detailWait = 0
if st.heroStarUps < maxStarUpsPerHero and anchors.hero_starup_bar_full_green
and r.tapAnchor("hero_starup_bar_full_green", { quiet = true, afterMs = delay + 550 }) then
r.resetStagnation()
st.heroStarUps = st.heroStarUps + 1
st.totalStarUps = st.totalStarUps + 1
if summary then
summary.heroStarUps = (summary.heroStarUps or 0) + 1
end
r.trace("hero_star_up", { heroTaps = st.heroStarUps, total = st.totalStarUps })
return
end
if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 }) then
r.trace("hero_star_up_exit", { heroTaps = st.heroStarUps })
return
end
end
if st.inSkillTab or (anchors.hero_detail_tab_skill_active_red and r.exists("hero_detail_tab_skill_active_red", { quiet = true })) then
st.inSkillTab = true
st.skillChecked = true
st.detailWait = 0
local hasSkillRed = anchors.hero_detail_tab_skill_active_red
and r.exists("hero_detail_tab_skill_active_red", { quiet = true })
if hasSkillRed and st.heroSkillUps < maxSkillUpsPerHero and st.skillSlotIdx <= #SKILL_SLOTS then
if not st.skillSlotTapped then
local slot = SKILL_SLOTS[st.skillSlotIdx]
st.skillSlotTapped = true
st.skillSlotTaps = 0
r.resetStagnation()
r.tap(slot.x, slot.y, { attach = "center", label = slot.label, afterMs = delay + 350 })
return
end
if st.skillSlotTaps < 1 and anchors.btn_hero_skill_upgrade_blue
and r.tapAnchor("btn_hero_skill_upgrade_blue", { quiet = true, afterMs = delay + 420 }) then
r.resetStagnation()
st.skillSlotTaps = st.skillSlotTaps + 1
st.heroSkillUps = st.heroSkillUps + 1
st.totalSkillUps = st.totalSkillUps + 1
if summary then
summary.heroSkillUps = (summary.heroSkillUps or 0) + 1
end
r.trace("hero_skill_up", { slot = st.skillSlotIdx, heroTaps = st.heroSkillUps, total = st.totalSkillUps })
return
end
st.skillSlotIdx = st.skillSlotIdx + 1
st.skillSlotTapped = false
st.skillSlotTaps = 0
return
end
st.inSkillTab = false
r.resetStagnation()
r.tap(360, 3110, { attach = "bottom_left", label = "hero_return_attr_tab", afterMs = delay + 450 })
return
end
if st.pendingDetailShardReveal then
if (anchors.btn_confirm_blue and r.tapAnchor("btn_confirm_blue", { quiet = true, afterMs = delay + 900 }))
or (anchors.prompt_hero_continue_purple and r.tapAnchor("prompt_hero_continue_purple", { quiet = true, afterMs = delay + 600 }))
or (anchors.prompt_hero_continue_blue and r.tapAnchor("prompt_hero_continue_blue", { quiet = true, afterMs = delay + 600 }))
or (anchors.prompt_tap_to_exit and r.tapAnchor("prompt_tap_to_exit", { quiet = true, afterMs = delay + 600 })) then
st.detailShardRevealTicks = 0
r.resetStagnation()
return
end
if isHeroAttrTab(r)
and not (anchors.btn_hero_detail_recruit_blue and r.exists("btn_hero_detail_recruit_blue", { quiet = true })) then
st.pendingDetailShardReveal = false
st.detailShardRevealTicks = 0
resetHeroDetailState()
elseif r.exists("hero_list_header", { quiet = true }) then
st.pendingDetailShardReveal = false
st.detailShardRevealTicks = 0
st.listWait = 0
return sList
else
st.detailShardRevealTicks = st.detailShardRevealTicks + 1
r.heartbeat("hero_detail_shard_unlock_anim")
if st.detailShardRevealTicks == 2 or st.detailShardRevealTicks == 4 then
r.tap(720, 3110, { attach = "bottom", label = "dismiss_hero_detail_unlock_reveal", afterMs = delay + 500 })
return
end
if st.detailShardRevealTicks >= 6 then
st.pendingDetailShardReveal = false
st.detailShardRevealTicks = 0
else
return
end
end
end
if not nav.isOnCityOrWorldHud(r, anchors)
and not (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
and st.shardUnlocks < 3
and (isHeroAttrTab(r)
or (anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true })))
and anchors.btn_hero_detail_recruit_blue then
local rx, ry, rm = r.find("btn_hero_detail_recruit_blue", { quiet = true })
if rx and not (tracker.isSameSpot("btn_hero_detail_recruit_blue", rx, ry) and tracker.streak >= 2) then
tracker.tapMatch(r, anchors, "btn_hero_detail_recruit_blue", rx, ry, rm, delay + 1200)
st.shardUnlocks = st.shardUnlocks + 1
st.pendingDetailShardReveal = true
st.detailShardRevealTicks = 0
st.detailWait = 0
tracker.heroShardUnlocked = true
r.resetStagnation()
if summary then
summary.heroFreeRecruited = (summary.heroFreeRecruited or 0) + 1
end
r.trace("hero_shard_unlock", { count = st.shardUnlocks, source = "detail_recruit_btn", x = rx, y = ry })
r.trace("hero_free_recruit", { count = st.shardUnlocks, source = "detail_recruit_btn" })
return
end
end
local hasLevelUpRedDot = anchors.hero_levelup_red_dot
and r.exists("hero_levelup_red_dot", { quiet = true })
if hasLevelUpRedDot and not st.heroLevelShortage and st.heroLevelTaps < maxLevelUpsPerHero then
if (anchors.btn_hero_levelup_blue and r.tapAnchor("btn_hero_levelup_blue", { quiet = true, afterMs = delay }))
or r.tapAnchor("hero_levelup_red_dot", { quiet = true, afterMs = delay }) then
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
if not nav.isOnCityOrWorldHud(r, anchors) and isHeroAttrTab(r) then
local hasLevelUpBtn = anchors.btn_hero_levelup_blue
and r.exists("btn_hero_levelup_blue", { quiet = true })
if not hasLevelUpRedDot and not hasLevelUpBtn and st.detailFadeSettleTicks < 2 then
st.detailFadeSettleTicks = st.detailFadeSettleTicks + 1
st.detailWait = 0
r.heartbeat("hero_detail_fade_settle")
r.sleep(600)
return
end
if not st.starUpChecked and (not hasLevelUpRedDot or st.heroLevelShortage)
and ((anchors.hero_starup_btn_red_dot and r.tapAnchor("hero_starup_btn_red_dot", { quiet = true, afterMs = delay + 600 }))
or (anchors.hero_starup_btn_red_dot_720p and r.tapAnchor("hero_starup_btn_red_dot_720p", { quiet = true, afterMs = delay + 600 }))) then
st.starUpChecked = true
st.detailWait = 0
r.resetStagnation()
r.trace("hero_open_star_up", { source = "starup_btn_red_dot" })
return
end
if not st.skillChecked and anchors.hero_detail_tab_skill_red
and r.tapAnchor("hero_detail_tab_skill_red", { quiet = true, afterMs = delay + 550 }) then
st.skillChecked = true
st.inSkillTab = true
st.skillSlotIdx = 1
st.skillSlotTapped = false
st.skillSlotTaps = 0
st.detailWait = 0
r.resetStagnation()
r.trace("hero_open_skills", {})
return
end
if not st.storyChecked and st.storyChecks < 4
and anchors.btn_hero_story_red
and r.tapAnchor("btn_hero_story_red", { quiet = true, afterMs = delay + 650 }) then
st.storyChecked = true
st.storyBoxTapped = false
st.storyTabSwitches = 0
st.storyChecks = st.storyChecks + 1
st.detailWait = 0
r.resetStagnation()
r.trace("hero_open_story", { checks = st.storyChecks, browse = st.heroBrowseCount, source = "btn_hero_story_red" })
return
end
if st.heroBrowseCount < maxHeroBrowse
and (r.tapAnchor("hero_detail_next_arrow", { quiet = true, afterMs = delay + 450 })
or (anchors.hero_detail_next_arrow_720p
and r.tapAnchor("hero_detail_next_arrow_720p", { quiet = true, afterMs = delay + 450 }))) then
r.resetStagnation()
st.heroBrowseCount = st.heroBrowseCount + 1
resetHeroDetailState()
r.trace("hero_browse_next", { index = st.heroBrowseCount })
return
end
st.levelUpDone = true
r.trace("hero_detail_done", {
totalLevelUps = st.totalLevelUps,
totalStarUps = st.totalStarUps,
totalSkillUps = st.totalSkillUps,
storyChecks = st.storyChecks,
storyClaimed = st.storyClaimed,
browsed = st.heroBrowseCount,
})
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
if st.detailWait >= 9 then
st.levelUpDone = true
st.exitTicks = 0
return sExit
end
r.sleep(450)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return finishFlow(r, "hero_complete")
end
st.exitLoops = st.exitLoops + 1
if st.exitLoops >= 10 then
return finishFlow(r, "hero_exit_cap")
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
return finishFlow(r, "hero_complete")
end
end)
return sEnter
end
return M
end
package.loaded["whiteout.mod_intel"] = nil
package.preload["whiteout.mod_intel"] = function(...)
local nav = require("whiteout.common_nav")
local M = {}
local PIN_DISPATCH_ORDER = {
"intel_pin_green_tent",
"intel_pin_grey_tent",
"intel_pin_blue_skull",
"intel_pin_green_skull",
"intel_pin_grey_skull",
"intel_pin_green_swords",
"intel_pin_grey_swords",
}
function M.registerFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "intel"
local nextState = opts.nextState
local summary = opts.summary
local onEmptyVisit = opts.onEmptyVisit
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
skipCoords = {},
lastPinX = -1,
lastPinY = -1,
attempts = 0,
worldSwitches = 0,
worldTapWaitTicks = 0,
intelOpenSettleTicks = 0,
pinOpenSettleTicks = 0,
awaitingWorldCard = false,
postGotoViewWaitTicks = 0,
exitReason = nil,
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
st.skipCoords = {}
st.lastPinX = -1
st.lastPinY = -1
st.attempts = 0
st.worldSwitches = 0
st.worldTapWaitTicks = 0
st.intelOpenSettleTicks = 0
st.pinOpenSettleTicks = 0
st.awaitingWorldCard = false
st.postGotoViewWaitTicks = 0
st.exitReason = nil
tracker.inWildernessEntry = false
tracker.wildernessModalJustClosed = false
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
local function finishFlow(r, reason)
local wLockUntil = tonumber(nav.persistGet(r, "wilderness_locked_until_ts"))
local isWildernessLocked = reason == "wilderness_locked"
or st.exitReason == "wilderness_locked"
or tracker.wildernessLocked == true
or (type(wLockUntil) == "number" and os.time() < wLockUntil)
local finalReason = (st.claimed == 0 and st.dispatched == 0 and isWildernessLocked and "wilderness_locked")
or st.exitReason
or reason
or "intel_complete"
local wasEmpty = (st.claimed == 0 and st.dispatched == 0
and not isWildernessLocked
and not st.staminaLow)
r.trace("intel_done", {
reason = finalReason,
claimed = st.claimed,
dispatched = st.dispatched,
staminaLow = st.staminaLow,
})
if wasEmpty and type(onEmptyVisit) == "function" then
onEmptyVisit(r, finalReason)
end
resetFlow()
tracker.resetStreak()
if nextState then
return nextState
end
r.succeed(finalReason or "intel_complete")
end
local function hasActiveTaskUi(r)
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
if anchors[k] and r.exists(k, { quiet = true }) then
return true
end
end
return false
end
rt.state(sEnter, function(r)
local wLockUntil = tonumber(nav.persistGet(r, "wilderness_locked_until_ts"))
local wildernessLocked = tracker.wildernessLocked
or (type(wLockUntil) == "number" and os.time() < wLockUntil)
if wildernessLocked then
tracker.inWildernessEntry = false
if nav.isInCity(r, anchors) then
return finishFlow(r, "wilderness_locked")
end
st.exitTicks = 0
return sExit
end
if st.staminaLow or st.tasksDone >= maxTasks then
st.exitTicks = 0
return sExit
end
if nav.isIntelScreen(r, anchors) then
tracker.inWildernessEntry = false
tracker.lastWorldSwitchTs = nil
st.enterTicks = 0
st.mapMissTicks = 0
return sMap
end
if hasActiveTaskUi(r) then
tracker.inWildernessEntry = false
tracker.lastWorldSwitchTs = nil
st.enterTicks = 0
st.actTicks = 0
return sAct
end
if not nav.isInCity(r, anchors)
and anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true })
and anchors.hud_world_btn_intel and r.tapAnchor("hud_world_btn_intel", { quiet = true, afterMs = delay + 950 }) then
tracker.inWildernessEntry = false
tracker.lastWorldSwitchTs = nil
st.enterTicks = 0
st.mapMissTicks = 0
st.intelOpenSettleTicks = 0
r.trace("intel_open_from_world", {})
return sMap
end
if nav.isInCity(r, anchors) and anchors.hud_world_btn then
if st.worldSwitches >= 1 and st.worldTapWaitTicks < 2 then
st.worldTapWaitTicks = st.worldTapWaitTicks + 1
r.heartbeat("intel_world_tap_settle")
r.sleep(650)
return
end
if st.worldSwitches < 2
and r.tapAnchor("hud_world_btn", { quiet = true, afterMs = delay + 1450 }) then
tracker.inWildernessEntry = true
tracker.lastWorldSwitchTs = os.time()
st.worldSwitches = st.worldSwitches + 1
st.worldTapWaitTicks = 0
st.enterTicks = 0
r.trace("intel_switch_to_world", { attempt = st.worldSwitches })
return
end
tracker.inWildernessEntry = false
st.exitTicks = 0
return sExit
end
st.enterTicks = st.enterTicks + 1
if anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }) then
tracker.inWildernessEntry = false
tracker.lastWorldSwitchTs = nil
st.worldNoBtnTicks = st.worldNoBtnTicks + 1
if st.worldNoBtnTicks >= 2 then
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
if nav.tryBackOrClose(r, tracker, { anchors = anchors, inWorldEntry = st.worldSwitches >= 1 }) then
if tracker.wildernessModalJustClosed or tracker.wildernessLocked then
tracker.wildernessModalJustClosed = false
tracker.inWildernessEntry = false
st.exitReason = "wilderness_locked"
st.exitTicks = 0
return sExit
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
if st.staminaLow or st.tasksDone >= maxTasks or st.attempts >= (maxTasks * 2 + 2) then
st.exitTicks = 0
return sExit
end
if hasActiveTaskUi(r) then
st.actTicks = 0
st.mapMissTicks = 0
st.pinOpenSettleTicks = 0
return sAct
end
if nav.isIntelScreen(r, anchors) then
if anchors.intel_pin_completed_check then
local px, py, m = r.find("intel_pin_completed_check", { quiet = true })
if px and not (tracker.isSameSpot("intel_pin_completed_check", px, py) and tracker.streak >= 3) then
r.resetStagnation()
st.mapMissTicks = 0
tracker.intelEmptyUntilTs = nil
nav.persistDelete(r, "intel_empty_until_ts")
tracker.tapMatch(r, anchors, "intel_pin_completed_check", px, py, m, delay + 750)
st.claimed = st.claimed + 1
st.tasksDone = st.tasksDone + 1
tracker.speedupsExhausted = false
tracker.newSpeedupsHarvested = true
if summary then
summary.intelClaimed = (summary.intelClaimed or 0) + 1
end
r.trace("intel_claim_pin", { claimed = st.claimed, x = px, y = py })
return
end
end
for i = 1, #PIN_DISPATCH_ORDER do
local pinName = PIN_DISPATCH_ORDER[i]
if anchors[pinName] then
local px, py, m = r.find(pinName, { quiet = true })
if px and not isSkippedPin(px, py) then
if tracker.isSameSpot(pinName, px, py) and tracker.streak >= 2 then
st.skipCoords[#st.skipCoords + 1] = { px, py }
else
r.resetStagnation()
st.mapMissTicks = 0
tracker.intelEmptyUntilTs = nil
nav.persistDelete(r, "intel_empty_until_ts")
st.lastPinX = px
st.lastPinY = py
st.attempts = st.attempts + 1
st.pinOpenSettleTicks = 0
st.awaitingWorldCard = false
st.postGotoViewWaitTicks = 0
tracker.tapMatch(r, anchors, pinName, px, py, m, delay + 900)
st.actTicks = 0
r.trace("intel_open_pin", { pin = pinName, x = px, y = py })
return sAct
end
end
end
end
st.mapMissTicks = st.mapMissTicks + 1
if st.mapMissTicks >= 2 then
if st.claimed == 0 and st.dispatched == 0 then
local emptyUntil = os.time() + 300
tracker.intelEmptyUntilTs = emptyUntil
nav.persistSet(r, "intel_empty_until_ts", emptyUntil)
end
st.exitTicks = 0
return sExit
end
r.sleep(350)
return
end
if anchors.hud_world_btn_intel and r.exists("hud_world_btn_intel", { quiet = true }) then
if st.intelOpenSettleTicks < 4 then
st.intelOpenSettleTicks = st.intelOpenSettleTicks + 1
r.heartbeat("intel_map_open_settle")
r.sleep(500)
return
end
if st.tasksDone < maxTasks and not st.staminaLow then
st.intelOpenSettleTicks = 0
r.tapAnchor("hud_world_btn_intel", { quiet = true, afterMs = delay + 950 })
st.mapMissTicks = 0
return
end
st.exitTicks = 0
return sExit
end
st.mapMissTicks = st.mapMissTicks + 1
if st.mapMissTicks >= 4 then
st.exitTicks = 0
return sExit
end
r.sleep(450)
end)
rt.state(sAct, function(r)
if tracker.marchQueueFull then
tracker.marchQueueFull = false
nav.persistSet(r, "march_queue_full_until_ts", os.time() + 120)
st.staminaLow = true
r.trace("intel_march_queue_full_exit", { cooldownSec = 120 })
st.exitTicks = 0
return sExit
end
if (anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }))
or (not nav.isOnCityOrWorldHud(r, anchors)
and anchors.modal_shortage_close_x and r.exists("modal_shortage_close_x", { quiet = true })) then
st.staminaLow = true
nav.tryBackOrClose(r, tracker, { anchors = anchors })
r.trace("intel_stamina_guard_abort", {})
st.exitTicks = 0
return sExit
end
if not nav.isBagScreen(r, anchors) and not nav.isOnCityOrWorldHud(r, anchors) then
for _, gotoKey in ipairs({ "btn_intel_goto_view_blue", "btn_intel_goto_view_blue_720p", "modal_intel_card_header_720p" }) do
if anchors[gotoKey] then
local px, py, m = r.find(gotoKey, { quiet = true })
if px and not (tracker.isSameSpot(gotoKey, px, py) and tracker.streak >= 3) then
r.resetStagnation()
st.actTicks = 0
st.pinOpenSettleTicks = 0
st.awaitingWorldCard = true
st.postGotoViewWaitTicks = 0
tracker.tapMatch(r, anchors, gotoKey, px, py, m, delay + 1150)
r.trace("intel_goto_view", { anchor = gotoKey })
return
end
end
end
end
for _, rescueKey in ipairs({ "btn_intel_rescue_green", "btn_intel_rescue_green_720p" }) do
if anchors[rescueKey] then
local px, py, m = r.find(rescueKey, { quiet = true })
if px and not (tracker.isSameSpot(rescueKey, px, py) and tracker.streak >= 2) then
r.resetStagnation()
st.actTicks = 0
st.pinOpenSettleTicks = 0
st.awaitingWorldCard = false
st.postGotoViewWaitTicks = 0
st.lastPinX = -1
st.lastPinY = -1
tracker.tapMatch(r, anchors, rescueKey, px, py, m, delay + 1150)
st.dispatched = st.dispatched + 1
st.tasksDone = st.tasksDone + 1
if summary then
summary.intelDispatched = (summary.intelDispatched or 0) + 1
end
r.trace("intel_rescue_dispatched", { dispatched = st.dispatched, anchor = rescueKey })
return sMap
end
end
end
if anchors.btn_intel_explore_blue then
local px, py, m = r.find("btn_intel_explore_blue", { quiet = true })
if px and not (tracker.isSameSpot("btn_intel_explore_blue", px, py) and tracker.streak >= 2) then
r.resetStagnation()
st.actTicks = 0
st.awaitingWorldCard = false
st.postGotoViewWaitTicks = 0
st.lastPinX = -1
st.lastPinY = -1
tracker.tapMatch(r, anchors, "btn_intel_explore_blue", px, py, m, delay + 1000)
r.trace("intel_explore_open", {})
return
end
end
if anchors.btn_world_beast_attack_orange then
local px, py, m = r.find("btn_world_beast_attack_orange", { quiet = true })
if px and not (tracker.isSameSpot("btn_world_beast_attack_orange", px, py) and tracker.streak >= 2) then
r.resetStagnation()
st.actTicks = 0
st.awaitingWorldCard = false
st.postGotoViewWaitTicks = 0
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
st.awaitingWorldCard = false
st.postGotoViewWaitTicks = 0
tracker.tapMatch(r, anchors, "world_beast_card_cta", px, py, m, delay + 800)
r.trace("intel_world_card_cta", {})
return
end
end
if anchors.btn_world_march_deploy_blue and anchors.btn_top_left_back_arrow
and r.exists("btn_top_left_back_arrow", { quiet = true }) then
local px, py, m = r.find("btn_world_march_deploy_blue", { quiet = true })
if px and not (tracker.isSameSpot("btn_world_march_deploy_blue", px, py) and tracker.streak >= 2) then
r.resetStagnation()
st.actTicks = 0
st.awaitingWorldCard = false
st.postGotoViewWaitTicks = 0
tracker.tapMatch(r, anchors, "btn_world_march_deploy_blue", px, py, m, delay + 1100)
st.dispatched = st.dispatched + 1
st.tasksDone = st.tasksDone + 1
if summary then
summary.intelDispatched = (summary.intelDispatched or 0) + 1
summary.worldMarchesSent = (summary.worldMarchesSent or 0) + 1
end
r.trace("intel_march_deployed", { dispatched = st.dispatched })
return sMap
end
end
if anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }) then
st.combatWait = 0
st.actTicks = 0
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
if anchors.intel_battle_victory_banner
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
if nav.isIntelScreen(r, anchors) then
st.combatWait = 0
if st.lastPinX > 0 and st.pinOpenSettleTicks < 5 then
st.pinOpenSettleTicks = st.pinOpenSettleTicks + 1
r.heartbeat("intel_card_open_settle")
r.sleep(500)
return
end
st.pinOpenSettleTicks = 0
if st.actTicks >= 1 and st.lastPinX > 0 then
st.skipCoords[#st.skipCoords + 1] = { st.lastPinX, st.lastPinY }
st.lastPinX = -1
st.lastPinY = -1
end
return sMap
end
if anchors.hud_world_btn_intel and r.exists("hud_world_btn_intel", { quiet = true }) then
st.combatWait = 0
if st.awaitingWorldCard and st.postGotoViewWaitTicks < 6 then
st.postGotoViewWaitTicks = st.postGotoViewWaitTicks + 1
r.heartbeat("intel_world_card_wait")
r.sleep(500)
return
end
st.awaitingWorldCard = false
st.postGotoViewWaitTicks = 0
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
return finishFlow(r, st.exitReason or "intel_complete")
end
if nav.isIntelScreen(r, anchors)
and nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "exit_intel_back_arrow", verifiedBackArrow = true }) then
st.exitTicks = 0
return
end
if anchors.hud_city_btn and r.tapAnchor("hud_city_btn", { quiet = true, afterMs = delay + 1350 }) then
st.exitTicks = 0
return
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors, inWorldEntry = st.worldSwitches >= 1 }) then
if tracker.wildernessModalJustClosed or tracker.wildernessLocked then
tracker.wildernessModalJustClosed = false
st.exitReason = "wilderness_locked"
end
st.exitTicks = 0
return
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks == 2 then
r.trace("recovery", { reason = "dismiss_intel_modal_backdrop", exitTicks = st.exitTicks })
r.tap(720, 200, { attach = "top", label = "dismiss_intel_modal_backdrop", afterMs = delay + 450 })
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
return M
end
package.loaded["whiteout.shared_event_claim"] = nil
package.preload["whiteout.shared_event_claim"] = function(...)
local nav = require("whiteout.common_nav")
local M = {}
local DEFAULT_CLAIM_ANCHORS = {
"btn_event_claim_green_16x9",
"btn_event_claim_green",
"btn_claim_green",
"btn_mission_claim_green",
}
local DEFAULT_CHEST_ANCHORS = {
"event_milestone_chest_glow",
}
local DEFAULT_TAB_ANCHORS = {
"event_tab_inactive_red_dot",
"event_tab_inactive_red_dot_16x9",
}
local DEFAULT_PAID_HAZARD_ANCHORS = {
"modal_cash_shop_header",
"modal_first_topup_banner",
"modal_first_topup_close_x",
"modal_milestone_pack_close_x",
"btn_diamond_instant_yellow",
"btn_instant_finish_diamond_bottom",
"modal_hire_builder_queue",
}
function M.isEventHubScreen(r, anchors)
if not anchors then
return false
end
if nav.isOnCityOrWorldHud(r, anchors) then
return false
end
return (anchors.events_regular_screen_header and r.exists("events_regular_screen_header", { quiet = true }))
or (anchors.events_regular_screen_header_16x9 and r.exists("events_regular_screen_header_16x9", { quiet = true }))
or (anchors.btn_event_claim_green_16x9 and r.exists("btn_event_claim_green_16x9", { quiet = true }))
or false
end
function M.hasEventHudEntry(r, anchors)
if not anchors then
return false, nil
end
if anchors.signal_hud_events_regular_red and r.exists("signal_hud_events_regular_red", { quiet = true }) then
return true, "signal_hud_events_regular_red"
end
if anchors.signal_hud_events_regular_red_16x9 and r.exists("signal_hud_events_regular_red_16x9", { quiet = true }) then
return true, "signal_hud_events_regular_red_16x9"
end
return false, nil
end
function M.isPaidPassHazardPresent(r, anchors, opts)
if not anchors then
return false, nil
end
opts = opts or {}
local list = opts.paidHazardAnchors or DEFAULT_PAID_HAZARD_ANCHORS
for i = 1, #list do
local name = list[i]
if anchors[name] and r.exists(name, { quiet = true }) then
return true, name
end
end
return false, nil
end
local function pointToRectDist(px, py, rect)
local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
local dx = 0
if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
local dy = 0
if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
return math.sqrt(dx * dx + dy * dy)
end
local function isSafeClaimTarget(r, tx, ty, opts)
opts = opts or {}
local sx, sy = r.getScale()
sx = sx or 1.0
sy = sy or 1.0
local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)
if type(opts.freeColumnMaxX) == "number" then
local maxX = opts.freeColumnMaxX * sx
if tx > maxX then
return false, "paid_pass_right_column"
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
return true, nil
end
local function captureBeforeClaim(r, anchorName, tx, ty)
if type(r.captureEvidence) ~= "function" then
return
end
local shouldCapture = (type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
or (type(r.isDryCommit) == "function" and r.isDryCommit())
if shouldCapture then
r.captureEvidence("event_claim_before_commit", {
anchor = anchorName or "",
x = tx or 0,
y = ty or 0,
})
end
end
local function hasVisitedTab(visited, px, sx)
local tol = 85 * (sx or 1.0)
for i = 1, #visited do
if math.abs(visited[i] - px) <= tol then
return true
end
end
return false
end
function M.stepClaim(r, anchors, state, opts)
state = state or {}
opts = opts or {}
local tracker = opts.tracker
local summary = opts.summary
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
local maxClaims = tonumber(opts.maxClaims) or 12
local maxChestClaims = tonumber(opts.maxChestClaims) or 6
local maxTabSwitches = tonumber(opts.maxTabSwitches) or 4
local maxDurationSec = tonumber(opts.maxDurationSec) or 45
local labelPrefix = tostring(opts.labelPrefix or "event_claim")
local claimAnchors = opts.claimAnchors or DEFAULT_CLAIM_ANCHORS
local chestAnchors = opts.chestAnchors or DEFAULT_CHEST_ANCHORS
local tabAnchors = opts.tabAnchors or DEFAULT_TAB_ANCHORS
state.claimed = state.claimed or 0
state.chestClaims = state.chestClaims or 0
state.tabSwitches = state.tabSwitches or 0
state.visitedTabXs = state.visitedTabXs or {}
state.startedAt = state.startedAt or os.time()
local hazardHit, hazardName = M.isPaidPassHazardPresent(r, anchors, opts)
if hazardHit then
r.trace("event_claim_paid_hazard_skipped", { hazard = hazardName, claimed = state.claimed })
return "paid_hazard_skipped", hazardName
end
if maxDurationSec > 0 and (os.time() - state.startedAt) >= maxDurationSec then
local outStatus = state.claimed > 0 and "event_claim_done" or "event_claim_empty"
r.trace("event_claim_duration_cap", { elapsedSec = os.time() - state.startedAt, claimed = state.claimed })
return outStatus, "duration_cap"
end
if anchors.prompt_tap_to_exit and r.exists("prompt_tap_to_exit", { quiet = true }) then
r.tap(720, 3050, { attach = "bottom", label = labelPrefix .. "_dismiss_reward", afterMs = delayMs + 350 })
r.resetStagnation()
return "dismissed_banner", "prompt_tap_to_exit"
end
if anchors.banner_chapter_reward and r.exists("banner_chapter_reward", { quiet = true }) then
r.tap(720, 3050, { attach = "bottom", label = labelPrefix .. "_dismiss_banner", afterMs = delayMs + 350 })
r.resetStagnation()
return "dismissed_banner", "banner_chapter_reward"
end
if state.claimed < maxClaims then
for i = 1, #claimAnchors do
local anchorName = claimAnchors[i]
local spec = anchors[anchorName]
if spec then
local px, py, m = r.find(anchorName, { quiet = true })
if px then
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeClaimTarget(r, tx, ty, opts)
if not safeOk then
r.trace("event_claim_paid_hazard_skipped", {
anchor = anchorName,
reason = unsafeReason,
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
return "paid_hazard_skipped", unsafeReason
end
if not (tracker and tracker.isSameSpot(anchorName, px, py) and tracker.streak >= 2) then
captureBeforeClaim(r, anchorName, math.floor(tx + 0.5), math.floor(ty + 0.5))
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = anchorName,
label = labelPrefix .. "_" .. anchorName,
afterMs = delayMs + 700,
})
if ok then
if tracker and type(tracker.recordTap) == "function" then
tracker.recordTap(anchorName, px, py)
end
r.resetStagnation()
if tag == "dry_commit" then
r.trace("event_claim_dry_commit", { anchor = anchorName, x = math.floor(tx + 0.5), y = math.floor(ty + 0.5) })
return "dry_commit", anchorName
end
state.claimed = state.claimed + 1
if tracker then
tracker.speedupsExhausted = false
tracker.newSpeedupsHarvested = true
end
if summary then
summary.eventsClaimed = (summary.eventsClaimed or 0) + 1
end
r.trace("event_claim_claimed", { anchor = anchorName, count = state.claimed })
return "claimed", anchorName
end
end
end
end
end
end
if state.chestClaims < maxChestClaims and state.claimed < maxClaims then
for i = 1, #chestAnchors do
local chestName = chestAnchors[i]
local spec = anchors[chestName]
if spec then
local cx, cy, cm = r.find(chestName, { quiet = true })
if cx and not (tracker and tracker.isSameSpot(chestName, cx, cy) and tracker.streak >= 2) then
local sx = (cm and cm.scaleX) or select(1, r.getScale()) or 1.0
local sy = (cm and cm.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = cx + ox * sx, cy + oy * sy
local safeOk, unsafeReason = isSafeClaimTarget(r, tx, ty, opts)
if not safeOk then
r.trace("event_claim_paid_hazard_skipped", { anchor = chestName, reason = unsafeReason })
return "paid_hazard_skipped", unsafeReason
end
captureBeforeClaim(r, chestName, math.floor(tx + 0.5), math.floor(ty + 0.5))
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = chestName,
label = labelPrefix .. "_" .. chestName,
afterMs = delayMs + 800,
})
if ok then
if tracker and type(tracker.recordTap) == "function" then
tracker.recordTap(chestName, cx, cy)
end
r.resetStagnation()
if tag == "dry_commit" then
r.trace("event_claim_dry_commit", { anchor = chestName, x = math.floor(tx + 0.5), y = math.floor(ty + 0.5) })
return "dry_commit", chestName
end
state.chestClaims = state.chestClaims + 1
state.claimed = state.claimed + 1
if tracker then
tracker.speedupsExhausted = false
tracker.newSpeedupsHarvested = true
end
if summary then
summary.eventsClaimed = (summary.eventsClaimed or 0) + 1
end
r.trace("event_claim_chest_claimed", { anchor = chestName, count = state.chestClaims, x = cx, y = cy })
return "claimed", chestName
end
end
end
end
end
if state.tabSwitches < maxTabSwitches then
for i = 1, #tabAnchors do
local tabName = tabAnchors[i]
local spec = anchors[tabName]
if spec then
local px, py, m = r.find(tabName, { quiet = true })
if px then
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
if not hasVisitedTab(state.visitedTabXs, px, sx) then
state.visitedTabXs[#state.visitedTabXs + 1] = px
state.tabSwitches = state.tabSwitches + 1
if tracker then
tracker.tapMatch(r, anchors, tabName, px, py, m, delayMs + 700)
else
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
r.tap(px + ox * sx, py + oy * sy, { raw = true, anchor = tabName, label = tabName, afterMs = delayMs + 700 })
end
r.resetStagnation()
r.trace("event_claim_switch_tab", { anchor = tabName, tabSwitch = state.tabSwitches, x = px })
return "tab_switched", tabName
end
end
end
end
end
if opts.allowTabSwipe ~= false and not state.swipedTabs and state.tabSwitches < maxTabSwitches then
state.swipedTabs = true
state.visitedTabXs = {}
r.swipe(1200, 420, 300, 420, 350, { attach = "top" })
r.sleep(650)
r.trace("event_claim_swipe_tabs", {})
return "tab_swiped", "tab_bar"
end
if state.claimed > 0 then
if type(r.persistSet) == "function" then
r.persistSet("event_claim_last_done_ts", os.time())
end
return "event_claim_done", "all_tabs_claimed"
end
if type(r.persistSet) == "function" then
r.persistSet("event_claim_last_empty_ts", os.time())
end
return "event_claim_empty", "no_free_claims"
end
function M.exitEventHub(r, anchors, navMod, tracker, opts)
opts = opts or {}
local navLib = navMod or nav
local delayMs = (tracker and tracker.actionDelayMs) or tonumber(opts.delayMs) or 650
if navLib.isInCity(r, anchors) and not navLib.isQuickQueueOpen(r, anchors) then
return true, "city_hud"
end
if anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }) then
if navLib.tapBackArrowOrKey(r, tracker, anchors, {
reason = "exit_event_hub_back_arrow",
verifiedBackArrow = true,
}) then
return false, "back_arrow"
end
end
if navLib.tryBackOrClose(r, tracker, { anchors = anchors }) then
return false, "try_back_or_close"
end
r.sleep(math.min(delayMs, 400))
return false, "waiting"
end
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
opts = opts or {}
local delay = (tracker and tracker.actionDelayMs) or 650
local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
local sHoming = "homing_to_city"
local sEnter = "event_claim_solo_enter"
local sAct = "event_claim_solo_act"
local sExit = "event_claim_homing_exit"
local st = {
homingSteps = 0,
homingIdleSteps = 0,
enterTries = 0,
waitTicks = 0,
exitSteps = 0,
exitIdleSteps = 0,
outcome = "unknown",
claim = {
claimed = 0,
chestClaims = 0,
tabSwitches = 0,
swipedTabs = false,
visitedTabXs = {},
startedAt = nil,
},
}
local function resetSoloState()
st.homingSteps = 0
st.homingIdleSteps = 0
st.enterTries = 0
st.waitTicks = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.outcome = "unknown"
st.claim.claimed = 0
st.claim.chestClaims = 0
st.claim.tabSwitches = 0
st.claim.swipedTabs = false
st.claim.visitedTabXs = {}
st.claim.startedAt = nil
end
rt.state(sHoming, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
st.homingSteps = 0
st.homingIdleSteps = 0
st.enterTries = 0
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("event_claim_pre_homing_city", { phase = "phase0" })
end
r.trace("event_claim_homing_ready", {})
return sEnter
end
st.homingSteps = st.homingSteps + 1
if st.homingSteps > maxPreHomingSteps then
r.trace("event_claim_homing_failed", { steps = st.homingSteps })
r.fail("HOMING_FAILED")
return
end
local _, exitTag = M.exitEventHub(r, anchors, nav, tracker, { delayMs = delay })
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
if M.isEventHubScreen(r, anchors) then
st.waitTicks = 0
st.claim.startedAt = os.time()
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("event_claim_hub_entered", {})
end
return sAct
end
local hasEntry, entryAnchor = M.hasEventHudEntry(r, anchors)
if hasEntry and entryAnchor and st.enterTries < 2 then
if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 750 }) then
st.enterTries = st.enterTries + 1
st.waitTicks = 0
r.resetStagnation()
r.trace("event_claim_enter_regular_events", { anchor = entryAnchor })
return sAct
end
end
if nav.isInCity(r, anchors) then
st.outcome = "event_claim_empty"
if type(r.persistSet) == "function" then
r.persistSet("event_claim_last_empty_ts", os.time())
end
r.trace("event_claim_empty", { reason = "no_red_dot_on_hud" })
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "event_claim_empty"
r.trace("event_claim_empty", { reason = "entry_wait_timeout" })
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
if M.isEventHubScreen(r, anchors)
or (anchors.prompt_tap_to_exit and r.exists("prompt_tap_to_exit", { quiet = true }))
or (anchors.banner_chapter_reward and r.exists("banner_chapter_reward", { quiet = true }))
or select(1, M.isPaidPassHazardPresent(r, anchors, opts)) then
st.waitTicks = 0
local status, detail = M.stepClaim(r, anchors, st.claim, {
tracker = tracker,
commit = true,
delayMs = delay,
maxClaims = tonumber(opts.maxEventClaims) or 12,
maxTabSwitches = tonumber(opts.maxTabSwitches) or 4,
maxDurationSec = tonumber(opts.maxDurationSec) or 45,
freeColumnMaxX = opts.freeColumnMaxX,
paidHazardRects = opts.paidHazardRects,
allowTabSwipe = opts.allowTabSwipe,
labelPrefix = "event_claim_solo",
})
if status == "dry_commit" then
st.outcome = "dry_commit"
st.exitSteps = 0
return sExit
elseif status == "paid_hazard_skipped" then
st.outcome = "paid_hazard_skipped"
st.exitSteps = 0
return sExit
elseif status == "event_claim_done" or status == "event_claim_empty" then
st.outcome = status
r.trace(status, { claimed = st.claim.claimed, tabSwitches = st.claim.tabSwitches, detail = detail })
st.exitSteps = 0
return sExit
end
return
end
if nav.isInCity(r, anchors) then
st.outcome = st.claim.claimed > 0 and "event_claim_done" or "event_claim_empty"
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = st.claim.claimed > 0 and "event_claim_done" or "event_claim_empty"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
local finalOutcome = st.outcome
local claimedCount = st.claim.claimed
local tabCount = st.claim.tabSwitches
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("event_claim_post_homing_city", { outcome = finalOutcome, claimed = claimedCount })
end
r.trace("event_claim_solo_done", {
outcome = finalOutcome,
claimed = claimedCount,
tabSwitches = tabCount,
})
resetSoloState()
r.succeed("event_claim_solo_complete")
return
end
st.exitSteps = st.exitSteps + 1
if st.exitSteps > maxPostHomingSteps then
r.trace("event_claim_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
resetSoloState()
r.fail("POST_HOMING_FAILED")
return
end
local _, exitTag = M.exitEventHub(r, anchors, nav, tracker, { delayMs = delay })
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
end
package.loaded["whiteout.shared_shop"] = nil
package.preload["whiteout.shared_shop"] = function(...)
local nav = require("whiteout.common_nav")
local M = {}
local DEFAULT_CURRENCY_HAZARD_ANCHORS = {
"modal_cash_shop_header",
"modal_first_topup_banner",
"modal_first_topup_close_x",
"modal_milestone_pack_close_x",
"btn_diamond_instant_yellow",
"btn_instant_finish_diamond_bottom",
"modal_hire_builder_queue",
}
local DEFAULT_CONFIRM_HEADER_ANCHORS = {
"alliance_shop_confirm_header",
}
local DEFAULT_WHITELIST_BUY_ANCHORS = {
"btn_alliance_shop_buy_coin",
}
local DEFAULT_SHOP_ITEM_ANCHORS = {
"alliance_shop_item_5m_build",
"alliance_shop_item_1h_build",
"alliance_shop_item_1h_research",
}
function M.isShopScreen(r, anchors, opts)
if not anchors then
return false
end
if nav.isOnCityOrWorldHud(r, anchors) then
return false
end
opts = opts or {}
if type(opts.shopHeaderAnchors) == "table" then
for i = 1, #opts.shopHeaderAnchors do
local name = opts.shopHeaderAnchors[i]
if anchors[name] and r.exists(name, { quiet = true }) then
return true
end
end
return false
end
return nav.isAllianceShopScreen(r, anchors)
end
function M.isConfirmModalOpen(r, anchors, opts)
if not anchors then
return false, nil
end
opts = opts or {}
local list = opts.confirmHeaderAnchors or DEFAULT_CONFIRM_HEADER_ANCHORS
for i = 1, #list do
local name = list[i]
if anchors[name] and r.exists(name, { quiet = true }) then
return true, name
end
end
return false, nil
end
function M.isCurrencyHazardPresent(r, anchors, opts)
if not anchors then
return false, nil
end
opts = opts or {}
local list = opts.currencyHazardAnchors or DEFAULT_CURRENCY_HAZARD_ANCHORS
for i = 1, #list do
local name = list[i]
if anchors[name] and r.exists(name, { quiet = true }) then
return true, name
end
end
return false, nil
end
local function pointToRectDist(px, py, rect)
local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
local dx = 0
if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
local dy = 0
if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
return math.sqrt(dx * dx + dy * dy)
end
local function isSafeShopPoint(r, tx, ty, opts)
opts = opts or {}
local sx, sy = r.getScale()
sx = sx or 1.0
sy = sy or 1.0
local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)
if tx >= (1270 * sx) and ty <= (240 * sy) then
return false, "top_right_currency_plus_zone"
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
return true, nil
end
local function captureBeforeCommit(r, tag, anchorName, tx, ty, extra)
if type(r.captureEvidence) ~= "function" then
return
end
local shouldCapture = (type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
or (type(r.isDryCommit) == "function" and r.isDryCommit())
if shouldCapture then
local payload = {
anchor = anchorName or "",
x = tx or 0,
y = ty or 0,
}
if type(extra) == "table" then
for k, v in pairs(extra) do
if payload[k] == nil then
payload[k] = v
end
end
end
r.captureEvidence(tag or "shop_before_commit", payload)
end
end
function M.verifySlotCurrency(r, anchors, opts)
opts = opts or {}
local hazardHit, hazardName = M.isCurrencyHazardPresent(r, anchors, opts)
if hazardHit then
return nil, "currency_hazard_present", hazardName
end
if opts.requireConfirmHeader ~= false then
local hasConfirm = M.isConfirmModalOpen(r, anchors, opts)
if not hasConfirm then
return nil, "confirm_header_missing", nil
end
end
local buyAnchors = opts.buyAnchors or DEFAULT_WHITELIST_BUY_ANCHORS
for i = 1, #buyAnchors do
local anchorName = buyAnchors[i]
local spec = anchors and anchors[anchorName]
if spec then
local px, py, m = r.find(anchorName, { quiet = true })
if px then
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeShopPoint(r, tx, ty, opts)
if not safeOk then
return nil, unsafeReason, anchorName
end
return anchorName, tx, ty, px, py
end
end
end
return nil, "unverified_currency_fail_closed", nil
end
function M.tryFreeRefresh(r, anchors, state, opts)
state = state or {}
opts = opts or {}
local refreshAnchors = opts.freeRefreshAnchors
if type(refreshAnchors) ~= "table" or #refreshAnchors == 0 then
return "none", nil
end
local maxFreeRefreshes = tonumber(opts.maxFreeRefreshes) or 1
state.freeRefreshes = state.freeRefreshes or 0
if state.freeRefreshes >= maxFreeRefreshes then
return "none", "refresh_cap"
end
local hazardHit, hazardName = M.isCurrencyHazardPresent(r, anchors, opts)
if hazardHit then
r.trace("shop_hazard_blocked", { phase = "free_refresh", hazard = hazardName })
return "hazard_blocked", hazardName
end
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or 650
local labelPrefix = tostring(opts.labelPrefix or "shop")
for i = 1, #refreshAnchors do
local anchorName = refreshAnchors[i]
local spec = anchors and anchors[anchorName]
if spec then
local px, py, m = r.find(anchorName, { quiet = true })
if px then
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeShopPoint(r, tx, ty, opts)
if not safeOk then
r.trace("shop_hazard_blocked", { phase = "free_refresh", reason = unsafeReason, anchor = anchorName })
return "hazard_blocked", unsafeReason
end
captureBeforeCommit(r, "shop_before_free_refresh", anchorName, math.floor(tx + 0.5), math.floor(ty + 0.5))
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = anchorName,
label = labelPrefix .. "_free_refresh_" .. anchorName,
afterMs = delayMs + 700,
})
if ok then
r.resetStagnation()
if tag == "dry_commit" then
r.trace("shop_free_refresh_dry_commit", { anchor = anchorName })
return "dry_commit", anchorName
end
state.freeRefreshes = state.freeRefreshes + 1
r.trace("shop_free_refreshed", { anchor = anchorName, count = state.freeRefreshes })
return "refreshed", anchorName
end
end
end
end
return "none", nil
end
local function closeConfirmModal(r, anchors, delayMs)
if anchors.modal_close_x_mid and r.tapAnchor("modal_close_x_mid", { quiet = true, afterMs = delayMs + 400 }) then
return true
end
if anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delayMs + 400 }) then
return true
end
if anchors.chapter_dialog_close and not nav.isOnCityOrWorldHud(r, anchors)
and r.tapAnchor("chapter_dialog_close", { quiet = true, afterMs = delayMs + 400 }) then
return true
end
return false
end
function M.stepBuy(r, anchors, navMod, tracker, state, opts)
state = state or {}
opts = opts or {}
local navLib = navMod or nav
local summary = opts.summary
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
local maxBuys = tonumber(opts.maxBuys) or 3
local labelPrefix = tostring(opts.labelPrefix or "shop")
local itemAnchors = opts.itemAnchors or DEFAULT_SHOP_ITEM_ANCHORS
local secondaryTabAnchor = opts.secondaryTabAnchor
if secondaryTabAnchor == nil and opts.allowSecondaryTab ~= false then
secondaryTabAnchor = "alliance_shop_tab_weekly_inactive"
end
state.bought = state.bought or 0
state.itemIdx = state.itemIdx or 1
state.confirmTries = state.confirmTries or 0
state.secondaryTabChecked = state.secondaryTabChecked == true
state.opened = state.opened == true
state.insufficientTokens = state.insufficientTokens == true
local hazardHit, hazardName = M.isCurrencyHazardPresent(r, anchors, opts)
if hazardHit then
r.trace("shop_hazard_blocked", { hazard = hazardName, bought = state.bought })
return "shop_hazard_blocked", hazardName
end
if state.opened and anchors.modal_get_more_header
and r.exists("modal_get_more_header", { quiet = true }) then
if state.confirmTries > 0 and state.bought > 0 then
state.bought = state.bought - 1
if summary and (summary.allianceShopBought or 0) > 0 then
summary.allianceShopBought = summary.allianceShopBought - 1
end
end
state.confirmTries = 1
state.insufficientTokens = true
if anchors.modal_get_more_close_x
and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delayMs + 400 }) then
r.resetStagnation()
r.trace("shop_insufficient_tokens", {
bought = state.bought,
idx = state.itemIdx,
secondaryTab = state.secondaryTabChecked,
})
return "shop_insufficient_tokens", "modal_get_more_close_x"
end
r.key("back", { afterMs = delayMs + 400 })
r.trace("shop_insufficient_tokens", { bought = state.bought, via = "key_back" })
return "shop_insufficient_tokens", "key_back"
end
local hasConfirm, confirmHeader = M.isConfirmModalOpen(r, anchors, opts)
if hasConfirm then
state.opened = true
if state.confirmTries < 1 and state.bought < maxBuys and not state.insufficientTokens then
local buyAnchor, tx, ty, px, py = M.verifySlotCurrency(r, anchors, opts)
if buyAnchor then
captureBeforeCommit(r, "shop_before_commit", buyAnchor, math.floor(tx + 0.5), math.floor(ty + 0.5), {
item = state.lastItemKey or "",
confirmHeader = confirmHeader or "",
})
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = buyAnchor,
label = labelPrefix .. "_" .. buyAnchor,
afterMs = delayMs + 750,
})
if ok then
if tracker and type(tracker.recordTap) == "function" then
tracker.recordTap(buyAnchor, px, py)
end
r.resetStagnation()
if tag == "dry_commit" then
r.trace("shop_dry_commit", {
anchor = buyAnchor,
item = state.lastItemKey or "",
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
return "dry_commit", buyAnchor
end
state.confirmTries = state.confirmTries + 1
state.bought = state.bought + 1
if tracker then
tracker.speedupsExhausted = false
tracker.newSpeedupsHarvested = true
end
if summary then
summary.allianceShopBought = (summary.allianceShopBought or 0) + 1
end
r.trace("shop_bought_whitelisted", {
anchor = buyAnchor,
count = state.bought,
item = state.lastItemKey or "",
secondaryTab = state.secondaryTabChecked,
})
return "bought", buyAnchor
end
else
local errReason = tx
r.trace("shop_hazard_blocked", {
reason = errReason or "unverified_currency_fail_closed",
item = state.lastItemKey or "",
})
state.confirmTries = 0
state.itemIdx = state.itemIdx + 1
closeConfirmModal(r, anchors, delayMs)
return "shop_hazard_blocked", errReason or "unverified_currency_fail_closed"
end
end
state.confirmTries = 0
state.itemIdx = state.itemIdx + 1
if closeConfirmModal(r, anchors, delayMs) then
r.trace("shop_confirm_closed", {
bought = state.bought,
nextIdx = state.itemIdx,
insufficientTokens = state.insufficientTokens,
secondaryTab = state.secondaryTabChecked,
})
return "confirm_closed", state.insufficientTokens and "insufficient_tokens" or "next_item"
end
return "waiting", "confirm_close_wait"
end
if M.isShopScreen(r, anchors, opts) then
state.opened = true
state.confirmTries = 0
if not state.insufficientTokens then
while state.bought < maxBuys and state.itemIdx <= #itemAnchors do
local itemKey = itemAnchors[state.itemIdx]
local shouldSkip = (type(opts.skipItemFn) == "function" and opts.skipItemFn(itemKey, state))
if shouldSkip then
state.itemIdx = state.itemIdx + 1
elseif anchors[itemKey] then
local px, py, m = r.find(itemKey, { quiet = true })
if px then
local spec = anchors[itemKey]
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeShopPoint(r, tx, ty, opts)
if not safeOk then
r.trace("shop_hazard_blocked", { reason = unsafeReason, item = itemKey })
state.itemIdx = state.itemIdx + 1
else
state.lastItemKey = itemKey
r.tap(tx, ty, {
raw = true,
anchor = itemKey,
label = labelPrefix .. "_select_" .. itemKey,
afterMs = delayMs + 650,
})
r.resetStagnation()
r.trace("shop_select_item", {
item = itemKey,
bought = state.bought,
secondaryTab = state.secondaryTabChecked,
})
return "selected_item", itemKey
end
else
state.itemIdx = state.itemIdx + 1
end
else
state.itemIdx = state.itemIdx + 1
end
end
if not state.secondaryTabChecked and state.bought < maxBuys
and secondaryTabAnchor and anchors[secondaryTabAnchor]
and r.tapAnchor(secondaryTabAnchor, { quiet = true, afterMs = delayMs + 650 }) then
state.secondaryTabChecked = true
state.itemIdx = 1
r.resetStagnation()
r.trace("shop_switch_tab", { tab = secondaryTabAnchor, boughtSoFar = state.bought })
return "tab_switched", secondaryTabAnchor
end
local refStatus, refDetail = M.tryFreeRefresh(r, anchors, state, opts)
if refStatus == "dry_commit" or refStatus == "refreshed" then
if refStatus == "refreshed" then
state.itemIdx = 1
end
return refStatus, refDetail
elseif refStatus == "hazard_blocked" then
return "shop_hazard_blocked", refDetail
end
end
if state.bought > 0 then
if type(r.persistSet) == "function" then
r.persistSet("shop_last_done_ts", os.time())
end
return "shop_daily_done", "bought_complete"
end
if type(r.persistSet) == "function" then
r.persistSet("shop_last_empty_ts", os.time())
end
return "shop_empty", state.insufficientTokens and "insufficient_tokens" or "no_whitelisted_items"
end
if navLib.isInCity(r, anchors) then
return state.bought > 0 and "shop_daily_done" or "shop_empty", "returned_to_city"
end
return "waiting", "shop_not_visible"
end
function M.exitShop(r, anchors, navMod, tracker, opts)
opts = opts or {}
local navLib = navMod or nav
local delayMs = (tracker and tracker.actionDelayMs) or tonumber(opts.delayMs) or 650
if navLib.isInCity(r, anchors) and not navLib.isQuickQueueOpen(r, anchors) then
return true, "city_hud"
end
if anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }) then
if anchors.modal_get_more_close_x
and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delayMs + 400 }) then
return false, "close_get_more"
end
end
if select(1, M.isConfirmModalOpen(r, anchors, opts)) then
if closeConfirmModal(r, anchors, delayMs) then
return false, "close_confirm_modal"
end
end
if anchors.modal_alliance_switch_close_x
and navLib.dismissModalCloseX(r, tracker, anchors, "modal_alliance_switch_close_x", {
reason = "exit_shop_dismiss_alliance_switch",
afterMs = delayMs + 750,
}) then
return false, "close_alliance_switch"
end
if anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }) then
if navLib.tapBackArrowOrKey(r, tracker, anchors, {
reason = "exit_shop_back_arrow",
verifiedBackArrow = true,
}) then
return false, "back_arrow"
end
end
if navLib.tryBackOrClose(r, tracker, { anchors = anchors }) then
return false, "try_back_or_close"
end
r.sleep(math.min(delayMs, 400))
return false, "waiting"
end
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
opts = opts or {}
local delay = (tracker and tracker.actionDelayMs) or 650
local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
local sHoming = "homing_to_city"
local sEnter = "shop_solo_enter"
local sAct = "shop_solo_act"
local sExit = "shop_homing_exit"
local st = {
homingSteps = 0,
homingIdleSteps = 0,
enterTries = 0,
waitTicks = 0,
exitSteps = 0,
exitIdleSteps = 0,
outcome = "unknown",
shop = {
opened = false,
bought = 0,
itemIdx = 1,
confirmTries = 0,
secondaryTabChecked = false,
insufficientTokens = false,
freeRefreshes = 0,
lastItemKey = nil,
},
}
local function resetSoloState()
st.homingSteps = 0
st.homingIdleSteps = 0
st.enterTries = 0
st.waitTicks = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.outcome = "unknown"
st.shop.opened = false
st.shop.bought = 0
st.shop.itemIdx = 1
st.shop.confirmTries = 0
st.shop.secondaryTabChecked = false
st.shop.insufficientTokens = false
st.shop.freeRefreshes = 0
st.shop.lastItemKey = nil
end
rt.state(sHoming, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
st.homingSteps = 0
st.homingIdleSteps = 0
st.enterTries = 0
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("shop_pre_homing_city", { phase = "phase0" })
end
r.trace("shop_homing_ready", {})
return sEnter
end
st.homingSteps = st.homingSteps + 1
if st.homingSteps > maxPreHomingSteps then
r.trace("shop_homing_failed", { steps = st.homingSteps })
r.fail("HOMING_FAILED")
return
end
local _, exitTag = M.exitShop(r, anchors, nav, tracker, { delayMs = delay })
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
tracker.inAllianceFlow = true
if M.isShopScreen(r, anchors, opts) or select(1, M.isConfirmModalOpen(r, anchors, opts)) then
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("shop_screen_entered", {})
end
return sAct
end
if anchors.modal_alliance_switch_close_x
and nav.dismissModalCloseX(r, tracker, anchors, "modal_alliance_switch_close_x", {
reason = "shop_solo_dismiss_alliance_switch",
afterMs = delay + 750,
}) then
st.waitTicks = 0
return
end
if (anchors.alliance_join_screen_marker and r.exists("alliance_join_screen_marker", { quiet = true }))
or (anchors.modal_alliance_welcome_banner and r.exists("modal_alliance_welcome_banner", { quiet = true })) then
st.outcome = "no_alliance"
if type(r.persistSet) == "function" then
r.persistSet("shop_solo_no_alliance_ts", os.time())
end
r.trace("shop_locked", { reason = "no_alliance" })
st.exitSteps = 0
return sExit
end
if anchors.btn_alliance_shop_tile
and r.tapAnchor("btn_alliance_shop_tile", { quiet = true, afterMs = delay + 750 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("shop_enter_open_alliance_shop", {})
return sAct
end
if nav.isInCity(r, anchors) then
if st.enterTries >= 2 then
st.outcome = "shop_locked"
if type(r.persistSet) == "function" then
r.persistSet("shop_solo_locked_ts", os.time())
end
r.trace("shop_locked", { reason = "alliance_entry_unavailable" })
st.exitSteps = 0
return sExit
end
if anchors.hud_btn_alliance
and r.tapAnchor("hud_btn_alliance", { quiet = true, afterMs = delay + 850 }) then
st.enterTries = st.enterTries + 1
st.waitTicks = 0
r.resetStagnation()
r.trace("shop_enter_open_alliance_hub", {})
return
end
st.outcome = "shop_locked"
r.trace("shop_locked", { reason = "no_alliance_hud_btn" })
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "shop_locked"
r.trace("shop_locked", { reason = "entry_wait_timeout" })
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
tracker.inAllianceFlow = true
local status, detail = M.stepBuy(r, anchors, nav, tracker, st.shop, {
commit = true,
maxBuys = tonumber(opts.maxShopBuys) or 1,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
freeRefreshAnchors = opts.freeRefreshAnchors,
labelPrefix = "shop_solo",
})
if status == "dry_commit" or status == "bought" or status == "shop_hazard_blocked"
or status == "shop_daily_done" or status == "shop_empty" then
st.outcome = status
r.trace("shop_solo_act_finish", { outcome = status, detail = detail, bought = st.shop.bought })
st.exitSteps = 0
return sExit
end
if status == "shop_insufficient_tokens" then
st.outcome = "shop_insufficient_tokens"
st.exitSteps = 0
return sExit
end
if status == "selected_item" or status == "tab_switched" or status == "refreshed" or status == "confirm_closed" then
st.waitTicks = 0
return
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = st.shop.bought > 0 and "shop_daily_done" or "shop_empty"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
local finalOutcome = st.outcome
local boughtCount = st.shop.bought
tracker.inAllianceFlow = false
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("shop_post_homing_city", { outcome = finalOutcome, bought = boughtCount })
end
r.trace("shop_solo_done", { outcome = finalOutcome, bought = boughtCount })
resetSoloState()
r.succeed("shop_solo_complete")
return
end
st.exitSteps = st.exitSteps + 1
if st.exitSteps > maxPostHomingSteps then
tracker.inAllianceFlow = false
r.trace("shop_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
resetSoloState()
r.fail("POST_HOMING_FAILED")
return
end
local _, exitTag = M.exitShop(r, anchors, nav, tracker, { delayMs = delay })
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
end
package.loaded["whiteout.mod_alliance"] = nil
package.preload["whiteout.mod_alliance"] = function(...)
local nav = require("whiteout.common_nav")
local sharedShop = require("whiteout.shared_shop")
local M = {}
local SHOP_SPEEDUP_ITEMS = {
"alliance_shop_item_5m_build",
"alliance_shop_item_1h_build",
"alliance_shop_item_1h_research",
}
local WAREHOUSE_FREE_CLAIM_ANCHORS = {
"btn_alliance_chest_claim_all_green",
"btn_alliance_chest_claim_green",
"btn_event_claim_green",
"btn_claim_green",
}
local WAREHOUSE_COOLDOWN_SEC = 43200
local APPLY_COOLDOWN_SEC = 1800
local function recordSkip(r, summary, feature, reason)
if summary and type(summary.skippedFeatures) == "table" then
summary.skippedFeatures[feature] = reason or "not_unlocked"
end
r.trace("feature_skipped", { feature = feature, reason = reason or "not_unlocked" })
end
local function pointToRectDist(px, py, rect)
local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
local dx = 0
if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
local dy = 0
if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
return math.sqrt(dx * dx + dy * dy)
end
local function isSafeAllianceTap(r, tx, ty, opts)
opts = opts or {}
local sx, sy = r.getScale()
sx = sx or 1.0
sy = sy or 1.0
local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)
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
return true, nil
end
local function isOnAllianceHub(r, anchors)
if not anchors then return false end
return (anchors.btn_alliance_help_tile and r.exists("btn_alliance_help_tile", { quiet = true }))
or (anchors.btn_alliance_chest_tile and r.exists("btn_alliance_chest_tile", { quiet = true }))
or (anchors.btn_alliance_tech_tile and r.exists("btn_alliance_tech_tile", { quiet = true }))
or (anchors.btn_alliance_shop_tile and r.exists("btn_alliance_shop_tile", { quiet = true }))
or (anchors.btn_alliance_territory_tile and r.exists("btn_alliance_territory_tile", { quiet = true }))
or false
end
function M.isTerritoryScreen(r, anchors)
if not anchors or not anchors.alliance_territory_screen_marker then return false end
if nav.isOnCityOrWorldHud(r, anchors) then return false end
return r.exists("alliance_territory_screen_marker", { quiet = true })
end
function M.isWarehouseModalOpen(r, anchors)
if not anchors or not anchors.alliance_warehouse_modal_marker then return false end
if nav.isOnCityOrWorldHud(r, anchors) then return false end
return r.exists("alliance_warehouse_modal_marker", { quiet = true })
end
local function isWarehouseCooldownReady(r)
if type(r.persistGet) ~= "function" then
return true
end
local lastTs = tonumber(r.persistGet("alliance_warehouse_ts")) or 0
return (os.time() - lastTs) >= WAREHOUSE_COOLDOWN_SEC
end
local function isApplyCooldownReady(r)
if type(r.persistGet) ~= "function" then
return true
end
local lastTs = tonumber(r.persistGet("alliance_apply_ts")) or 0
return (os.time() - lastTs) >= APPLY_COOLDOWN_SEC
end
function M.stepTerritoryWarehouse(r, anchors, tracker, state, opts)
state = state or {}
opts = opts or {}
local summary = opts.summary
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
local labelPrefix = tostring(opts.labelPrefix or "alliance_wh")
local hazardHit, hazardName = sharedShop.isCurrencyHazardPresent(r, anchors, opts)
if hazardHit then
r.trace("alliance_hazard_blocked", { phase = "territory_warehouse", hazard = hazardName })
return "hazard_blocked", hazardName
end
local inWarehouse = M.isWarehouseModalOpen(r, anchors)
local onTerritory = M.isTerritoryScreen(r, anchors)
if inWarehouse or (onTerritory and state.warehouseOpened) then
local claimAnchors = opts.warehouseClaimAnchors or WAREHOUSE_FREE_CLAIM_ANCHORS
for i = 1, #claimAnchors do
local name = claimAnchors[i]
local spec = anchors and anchors[name]
if spec then
local px, py, m = r.find(name, { quiet = true })
if px then
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeAllianceTap(r, tx, ty, opts)
if not safeOk then
r.trace("alliance_hazard_blocked", { phase = "warehouse_claim", reason = unsafeReason, anchor = name })
return "hazard_blocked", unsafeReason
end
if type(r.captureEvidence) == "function"
and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
r.captureEvidence("alliance_before_warehouse_claim", {
anchor = name,
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
end
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = name,
label = labelPrefix .. "_" .. name,
afterMs = delayMs + 650,
})
if ok then
r.resetStagnation()
if tag == "dry_commit" then
r.trace("alliance_warehouse_dry_commit", { anchor = name })
return "dry_commit", name
end
state.warehouseClaimed = true
if summary then
summary.allianceWarehouseClaims = (summary.allianceWarehouseClaims or 0) + 1
end
if type(r.persistSet) == "function" then
r.persistSet("alliance_warehouse_ts", os.time())
end
r.trace("alliance_warehouse_claimed", {
anchor = name,
total = summary and summary.allianceWarehouseClaims or 1,
})
return "claimed", name
end
end
end
end
state.warehouseDone = true
if type(r.persistSet) == "function" then
r.persistSet("alliance_warehouse_ts", os.time())
end
r.trace("alliance_warehouse_empty", { inWarehouse = inWarehouse })
if inWarehouse and anchors.modal_upgrade_close_x then
r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delayMs + 400 })
end
return "empty", "warehouse_empty"
end
if onTerritory and not state.warehouseOpened then
if anchors.btn_alliance_territory_warehouse
and r.tapAnchor("btn_alliance_territory_warehouse", { quiet = true, afterMs = delayMs + 700 }) then
state.warehouseOpened = true
r.resetStagnation()
r.trace("alliance_open_warehouse", {})
return "opened_warehouse", "btn_alliance_territory_warehouse"
end
state.warehouseDone = true
if type(r.persistSet) == "function" then
r.persistSet("alliance_warehouse_ts", os.time())
end
r.trace("alliance_warehouse_locked", { reason = "warehouse_btn_absent" })
return "empty", "warehouse_locked"
end
return "waiting", "territory_not_visible"
end
function M.stepUnalliedAutoApply(r, anchors, tracker, state, opts)
state = state or {}
opts = opts or {}
local summary = opts.summary
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
local labelPrefix = tostring(opts.labelPrefix or "alliance_apply")
local hazardHit, hazardName = sharedShop.isCurrencyHazardPresent(r, anchors, opts)
if hazardHit then
r.trace("alliance_hazard_blocked", { phase = "unallied_apply", hazard = hazardName })
return "hazard_blocked", hazardName
end
if not isApplyCooldownReady(r) then
r.trace("alliance_apply_cooldown", { cooldownSec = APPLY_COOLDOWN_SEC })
return "cooldown", "apply_cooldown"
end
if anchors and anchors.btn_alliance_join_green then
local px, py, m = r.find("btn_alliance_join_green", { quiet = true })
if px then
local spec = anchors.btn_alliance_join_green
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeAllianceTap(r, tx, ty, opts)
if not safeOk then
r.trace("alliance_hazard_blocked", { phase = "unallied_apply", reason = unsafeReason })
return "hazard_blocked", unsafeReason
end
if type(r.captureEvidence) == "function"
and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
r.captureEvidence("alliance_before_apply", {
anchor = "btn_alliance_join_green",
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
end
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = "btn_alliance_join_green",
label = labelPrefix .. "_btn_alliance_join_green",
afterMs = delayMs + 900,
})
if ok then
r.resetStagnation()
if tag == "dry_commit" then
r.trace("alliance_apply_dry_commit", { anchor = "btn_alliance_join_green" })
return "dry_commit", "btn_alliance_join_green"
end
state.joinTapped = true
if summary then
summary.allianceStatus = "joined"
summary.allianceApplies = (summary.allianceApplies or 0) + 1
end
if type(r.persistSet) == "function" then
r.persistSet("alliance_apply_ts", os.time())
end
r.trace("alliance_apply_sent", { total = summary and summary.allianceApplies or 1 })
r.trace("daily_alliance_status", { status = "joined_open" })
return "applied", "btn_alliance_join_green"
end
end
end
if type(r.persistSet) == "function" then
r.persistSet("alliance_apply_ts", os.time())
end
return "empty", "no_join_button"
end
function M.registerAllianceFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "daily_alliance"
local nextState = opts.nextState
local summary = opts.summary
local onEmptyVisit = opts.onEmptyVisit
local autoJoinOpen = opts.autoJoinOpen ~= false
local maxTechDonations = tonumber(opts.maxTechDonations) or 25
local maxChestClaims = tonumber(opts.maxChestClaims) or 10
local maxShopBuys = tonumber(opts.maxShopBuys) or 6
local delay = (tracker and tracker.actionDelayMs) or 650
local sEnter = prefix .. "_enter"
local sAction = prefix .. "_action"
local sExit = prefix .. "_exit"
local st = {
enterMisses = 0,
waitTicks = 0,
exitTicks = 0,
exitLoops = 0,
welcomeJoinTapped = false,
joinTapped = false,
chestOpened = false,
chestGiftsChecked = false,
chestLootChecked = false,
chestClaims = 0,
territoryOpened = false,
warehouseOpened = false,
warehouseClaimed = false,
warehouseDone = false,
shopOpened = false,
shopDone = false,
shopWeeklyChecked = false,
shopBought = 0,
shop = {
opened = false,
bought = 0,
itemIdx = 1,
confirmTries = 0,
secondaryTabChecked = false,
insufficientTokens = false,
freeRefreshes = 0,
lastItemKey = nil,
},
techOpened = false,
techNodeTapped = false,
techDonated = 0,
helpOpened = false,
helpTapped = false,
}
local function resetFlow()
st.enterMisses = 0
st.waitTicks = 0
st.exitTicks = 0
st.exitLoops = 0
st.welcomeJoinTapped = false
st.joinTapped = false
st.chestOpened = false
st.chestGiftsChecked = false
st.chestLootChecked = false
st.chestClaims = 0
st.territoryOpened = false
st.warehouseOpened = false
st.warehouseClaimed = false
st.warehouseDone = false
st.shopOpened = false
st.shopDone = false
st.shopWeeklyChecked = false
st.shopBought = 0
st.shop.opened = false
st.shop.bought = 0
st.shop.itemIdx = 1
st.shop.confirmTries = 0
st.shop.secondaryTabChecked = false
st.shop.insufficientTokens = false
st.shop.freeRefreshes = 0
st.shop.lastItemKey = nil
st.techOpened = false
st.techNodeTapped = false
st.techDonated = 0
st.helpOpened = false
st.helpTapped = false
end
local function finishFlow(r, reason)
local wasEmpty = (not st.joinTapped and st.chestClaims == 0 and st.shopBought == 0
and st.techDonated == 0 and not st.helpTapped and not st.warehouseClaimed)
if wasEmpty and type(onEmptyVisit) == "function" then
onEmptyVisit(r, reason or "alliance_complete")
end
resetFlow()
tracker.inAllianceFlow = false
tracker.resetStreak()
if nextState then
return nextState
end
r.succeed(reason or "alliance_complete")
end
rt.state(sEnter, function(r)
tracker.inAllianceFlow = true
if (anchors.alliance_join_screen_marker and r.exists("alliance_join_screen_marker", { quiet = true }))
or (anchors.modal_alliance_welcome_banner and r.exists("modal_alliance_welcome_banner", { quiet = true }))
or isOnAllianceHub(r, anchors)
or M.isTerritoryScreen(r, anchors)
or M.isWarehouseModalOpen(r, anchors)
or nav.isAllianceHelpScreen(r, anchors)
or nav.isAllianceChestScreen(r, anchors)
or nav.isAllianceShopScreen(r, anchors)
or (anchors.alliance_shop_confirm_header and r.exists("alliance_shop_confirm_header", { quiet = true }))
or nav.isAllianceTechScreen(r, anchors)
or (anchors.btn_alliance_tech_donate_blue and r.exists("btn_alliance_tech_donate_blue", { quiet = true })) then
st.enterMisses = 0
st.waitTicks = 0
return sAction
end
if anchors.hud_btn_alliance and r.tapAnchor("hud_btn_alliance", { quiet = true, afterMs = delay + 600 }) then
st.enterMisses = 0
st.waitTicks = 0
r.trace("feature_unlocked", { feature = "alliance" })
return sAction
end
st.enterMisses = st.enterMisses + 1
if nav.isInCity(r, anchors) then
if summary then
summary.allianceStatus = "locked"
end
recordSkip(r, summary, "alliance", "locked_or_absent")
return finishFlow(r, "alliance_skipped")
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
return
end
if st.enterMisses >= 4 then
if summary then
summary.allianceStatus = "locked"
end
recordSkip(r, summary, "alliance", "entry_timeout")
return finishFlow(r, "alliance_skipped")
end
end)
rt.state(sAction, function(r)
tracker.inAllianceFlow = true
if anchors.btn_alliance_tech_donate_blue and r.exists("btn_alliance_tech_donate_blue", { quiet = true }) then
st.techOpened = true
st.techNodeTapped = true
st.waitTicks = 0
if st.techDonated < maxTechDonations and not tracker.needResourceRefill then
if r.tapAnchor("btn_alliance_tech_donate_blue", { quiet = true, afterMs = math.min(delay, 380) }) then
r.resetStagnation()
st.techDonated = st.techDonated + 1
if summary then
summary.allianceTechDonated = (summary.allianceTechDonated or 0) + 1
end
r.trace("daily_alliance_tech_donated", { count = st.techDonated })
return
end
end
if anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 350 }) then
r.trace("daily_alliance_tech_modal_close", { donated = st.techDonated })
return
end
end
if M.isWarehouseModalOpen(r, anchors) or M.isTerritoryScreen(r, anchors) then
st.territoryOpened = true
st.waitTicks = 0
if not st.warehouseDone then
local whStatus = M.stepTerritoryWarehouse(r, anchors, tracker, st, {
summary = summary,
commit = true,
delayMs = delay,
labelPrefix = "alliance_wh",
})
if whStatus == "opened_warehouse" or whStatus == "claimed" then
return
elseif whStatus == "dry_commit" or whStatus == "hazard_blocked" then
st.warehouseDone = true
elseif whStatus == "empty" then
st.warehouseDone = true
if M.isWarehouseModalOpen(r, anchors) then
return
end
end
end
if M.isWarehouseModalOpen(r, anchors) and anchors.modal_upgrade_close_x then
r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 400 })
return
end
if nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "alliance_territory_done" }) then
r.trace("alliance_territory_done", { claimed = st.warehouseClaimed == true })
return
end
end
if nav.isAllianceChestScreen(r, anchors) then
st.chestOpened = true
st.waitTicks = 0
if st.chestClaims < (maxChestClaims + 3)
and anchors.btn_alliance_chest_claim_all_green
and r.tapAnchor("btn_alliance_chest_claim_all_green", { quiet = true, afterMs = delay + 650 }) then
r.resetStagnation()
st.chestClaims = st.chestClaims + 1
tracker.speedupsExhausted = false
tracker.newSpeedupsHarvested = true
if summary then
summary.allianceChestsClaimed = (summary.allianceChestsClaimed or 0) + 1
end
r.trace("daily_alliance_chest_claim", { mode = "claim_all", count = st.chestClaims })
return
end
if st.chestClaims < maxChestClaims
and anchors.btn_alliance_chest_claim_green
and r.tapAnchor("btn_alliance_chest_claim_green", { quiet = true, afterMs = delay + 550 }) then
r.resetStagnation()
st.chestClaims = st.chestClaims + 1
tracker.speedupsExhausted = false
tracker.newSpeedupsHarvested = true
if summary then
summary.allianceChestsClaimed = (summary.allianceChestsClaimed or 0) + 1
end
r.trace("daily_alliance_chest_claim", { mode = "single", count = st.chestClaims })
return
end
if not st.chestGiftsChecked and anchors.alliance_chest_tab_gifts_inactive
and r.tapAnchor("alliance_chest_tab_gifts_inactive", { quiet = true, afterMs = delay + 550 }) then
st.chestGiftsChecked = true
r.trace("daily_alliance_chest_switch_gifts", {})
return
end
if not st.chestLootChecked and anchors.alliance_chest_tab_loot_inactive
and r.tapAnchor("alliance_chest_tab_loot_inactive", { quiet = true, afterMs = delay + 550 }) then
st.chestLootChecked = true
r.trace("daily_alliance_chest_switch_loot", {})
return
end
if nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "daily_alliance_chest_done" }) then
r.trace("daily_alliance_chest_done", { claimed = st.chestClaims })
return
end
end
local onAllianceShopCtx = nav.isAllianceShopScreen(r, anchors)
or select(1, sharedShop.isConfirmModalOpen(r, anchors))
or (st.shopOpened and anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }))
if onAllianceShopCtx then
st.shopOpened = true
st.shop.opened = true
local shopStatus, shopDetail = sharedShop.stepBuy(r, anchors, nav, tracker, st.shop, {
summary = summary,
commit = true,
delayMs = delay,
maxBuys = maxShopBuys,
itemAnchors = SHOP_SPEEDUP_ITEMS,
secondaryTabAnchor = "alliance_shop_tab_weekly_inactive",
labelPrefix = "daily_alliance_shop",
skipItemFn = function(itemKey, shopState)
return (not shopState.secondaryTabChecked) and itemKey == "alliance_shop_item_1h_research"
end,
})
st.shopBought = st.shop.bought
st.shopWeeklyChecked = st.shop.secondaryTabChecked
if shopStatus == "bought" then
st.waitTicks = 0
r.trace("daily_alliance_shop_bought_coin", { count = st.shopBought, idx = st.shop.itemIdx, weekly = st.shopWeeklyChecked })
return
elseif shopStatus == "shop_insufficient_tokens" then
st.waitTicks = 0
r.trace("daily_alliance_shop_insufficient_coins", { bought = st.shopBought, idx = st.shop.itemIdx, weekly = st.shopWeeklyChecked })
return
elseif shopStatus == "confirm_closed" then
st.waitTicks = 0
r.trace("daily_alliance_shop_modal_close", { bought = st.shopBought, nextIdx = st.shop.itemIdx, weekly = st.shopWeeklyChecked })
return
elseif shopStatus == "selected_item" then
st.waitTicks = 0
r.trace("daily_alliance_shop_tap_speedup", { item = shopDetail, bought = st.shopBought, weekly = st.shopWeeklyChecked })
return
elseif shopStatus == "tab_switched" then
st.waitTicks = 0
r.trace("daily_alliance_shop_switch_weekly", { boughtSoFar = st.shopBought })
return
elseif shopStatus == "waiting" then
return
end
st.waitTicks = 0
st.shopDone = true
if nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "daily_alliance_shop_done" }) then
r.trace("daily_alliance_shop_done", {
bought = st.shopBought,
weeklyChecked = st.shopWeeklyChecked,
status = shopStatus,
})
if st.chestOpened and st.helpOpened then
st.exitTicks = 0
return sExit
end
return
end
if st.chestOpened and st.helpOpened then
st.exitTicks = 0
return sExit
end
end
if nav.isAllianceTechScreen(r, anchors) then
st.techOpened = true
if not st.techNodeTapped and not tracker.needResourceRefill and maxTechDonations > 0 then
if anchors.alliance_tech_recommend_thumb
and r.tapAnchor("alliance_tech_recommend_thumb", { quiet = true, afterMs = delay + 600 }) then
st.techNodeTapped = true
st.waitTicks = 0
r.trace("daily_alliance_tech_open_recommended", {})
return
end
if st.waitTicks < 1 then
st.waitTicks = st.waitTicks + 1
r.sleep(350)
return
end
end
st.waitTicks = 0
if nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "daily_alliance_tech_done" }) then
r.trace("daily_alliance_tech_done", { donated = st.techDonated })
return
end
end
if nav.isAllianceHelpScreen(r, anchors) then
st.helpOpened = true
if not st.helpTapped and anchors.btn_alliance_help_all_green
and r.tapAnchor("btn_alliance_help_all_green", { quiet = true, afterMs = delay + 600 }) then
st.helpTapped = true
st.waitTicks = 0
r.resetStagnation()
if summary then
summary.allianceStatus = "helped"
end
r.trace("daily_alliance_status", { status = "helped_all" })
if not st.shopOpened then
return
end
st.exitTicks = 0
return sExit
end
if summary and summary.allianceStatus ~= "helped" then
summary.allianceStatus = "visited"
end
r.trace("daily_alliance_status", { status = st.helpTapped and "helped_all" or "no_pending_helps" })
if not st.shopOpened and nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "daily_alliance_help_done" }) then
st.waitTicks = 0
return
end
st.exitTicks = 0
return sExit
end
if isOnAllianceHub(r, anchors) then
if not st.chestOpened and anchors.btn_alliance_chest_tile
and r.tapAnchor("btn_alliance_chest_tile", { quiet = true, afterMs = delay + 600 }) then
st.chestOpened = true
st.waitTicks = 0
r.trace("daily_alliance_open_chests", {})
return
end
if not st.techOpened and not tracker.needResourceRefill and maxTechDonations > 0
and anchors.btn_alliance_tech_tile
and r.tapAnchor("btn_alliance_tech_tile", { quiet = true, afterMs = delay + 600 }) then
st.techOpened = true
st.waitTicks = 0
r.trace("daily_alliance_open_tech", {})
return
end
if not st.helpOpened and anchors.btn_alliance_help_tile
and r.tapAnchor("btn_alliance_help_tile", { quiet = true, afterMs = delay + 600 }) then
st.helpOpened = true
st.waitTicks = 0
r.trace("daily_alliance_open_help", {})
return
end
if not st.territoryOpened and isWarehouseCooldownReady(r)
and anchors.btn_alliance_territory_tile
and r.tapAnchor("btn_alliance_territory_tile", { quiet = true, afterMs = delay + 650 }) then
st.territoryOpened = true
st.waitTicks = 0
r.trace("alliance_open_territory", {})
return
end
if not st.shopOpened and maxShopBuys > 0
and anchors.btn_alliance_shop_tile
and anchors.btn_alliance_shop_buy_coin
and r.tapAnchor("btn_alliance_shop_tile", { quiet = true, afterMs = delay + 650 }) then
st.shopOpened = true
st.waitTicks = 0
r.trace("daily_alliance_open_shop", {})
return
end
if summary and summary.allianceStatus == "skipped" then
summary.allianceStatus = "visited"
end
st.exitTicks = 0
return sExit
end
if anchors.modal_alliance_welcome_banner
and r.exists("modal_alliance_welcome_banner", { quiet = true }) then
if not st.welcomeJoinTapped
and r.tapAnchor("modal_alliance_welcome_banner", { quiet = true, afterMs = delay + 900 }) then
st.welcomeJoinTapped = true
st.waitTicks = 0
r.resetStagnation()
r.trace("daily_alliance_welcome_open_list", {})
return
end
st.exitTicks = 0
return sExit
end
if anchors.alliance_join_screen_marker
and r.exists("alliance_join_screen_marker", { quiet = true }) then
if autoJoinOpen and not st.joinTapped then
local applyStatus = M.stepUnalliedAutoApply(r, anchors, tracker, st, {
summary = summary,
commit = true,
delayMs = delay,
labelPrefix = "daily_alliance_apply",
})
if applyStatus == "applied" then
st.waitTicks = 0
return
end
end
if summary then
summary.allianceStatus = "not_joined"
end
r.trace("daily_alliance_status", { status = "not_joined" })
st.exitTicks = 0
return sExit
end
if st.techOpened and anchors.modal_upgrade_close_x
and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 400 }) then
st.waitTicks = 0
return
end
if opts.allianceHelpAnchor and anchors[opts.allianceHelpAnchor]
and r.tapAnchor(opts.allianceHelpAnchor, { quiet = true, afterMs = delay + 500 }) then
if summary then
summary.allianceStatus = "helped"
end
r.trace("daily_alliance_status", { status = "helped" })
st.exitTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
r.heartbeat("daily_alliance_wait")
if st.waitTicks >= 7 then
if summary and summary.allianceStatus == "skipped" then
summary.allianceStatus = "visited"
end
r.trace("daily_alliance_status", { status = "visited" })
st.exitTicks = 0
return sExit
end
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return finishFlow(r, "alliance_complete")
end
st.exitLoops = st.exitLoops + 1
if st.exitLoops >= 12 then
return finishFlow(r, "alliance_exit_cap")
end
if st.exitLoops == 10 then
r.key("back", { afterMs = delay + 450 })
return
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
st.exitTicks = 0
return
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks == 3 then
r.trace("recovery", { reason = "alliance_exit_key_back", exitLoops = st.exitLoops })
r.key("back", { afterMs = delay + 450 })
return
end
if st.exitTicks >= 6 then
return finishFlow(r, "alliance_complete")
end
end)
return sEnter
end
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
opts = opts or {}
local delay = (tracker and tracker.actionDelayMs) or 650
local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
local sHoming = "homing_to_city"
local sEnter = "alliance_solo_enter"
local sAct = "alliance_solo_act"
local sExit = "alliance_homing_exit"
local st = {
homingSteps = 0,
homingIdleSteps = 0,
enterTries = 0,
waitTicks = 0,
exitSteps = 0,
exitIdleSteps = 0,
outcome = "unknown",
territoryTapped = false,
warehouseOpened = false,
warehouseClaimed = false,
warehouseDone = false,
joinTapped = false,
}
local function resetSoloState()
st.homingSteps = 0
st.homingIdleSteps = 0
st.enterTries = 0
st.waitTicks = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.outcome = "unknown"
st.territoryTapped = false
st.warehouseOpened = false
st.warehouseClaimed = false
st.warehouseDone = false
st.joinTapped = false
end
rt.state(sHoming, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
st.homingSteps = 0
st.homingIdleSteps = 0
st.enterTries = 0
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("alliance_pre_homing_city", { phase = "phase0" })
end
r.trace("alliance_homing_ready", {})
return sEnter
end
st.homingSteps = st.homingSteps + 1
if st.homingSteps > maxPreHomingSteps then
r.trace("alliance_homing_failed", { steps = st.homingSteps })
r.fail("HOMING_FAILED")
return
end
local _, exitTag = sharedShop.exitShop(r, anchors, nav, tracker, { delayMs = delay })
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
if anchors.modal_alliance_switch_close_x
and r.tapAnchor("modal_alliance_switch_close_x", { quiet = true, afterMs = delay + 550 }) then
r.resetStagnation()
r.trace("alliance_solo_dismiss_switch_modal", {})
return
end
if isOnAllianceHub(r, anchors)
or M.isTerritoryScreen(r, anchors)
or M.isWarehouseModalOpen(r, anchors)
or (anchors.alliance_join_screen_marker and r.exists("alliance_join_screen_marker", { quiet = true }))
or select(1, sharedShop.isCurrencyHazardPresent(r, anchors, opts)) then
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("alliance_entered", {})
end
return sAct
end
if anchors.modal_alliance_welcome_banner
and r.tapAnchor("modal_alliance_welcome_banner", { quiet = true, afterMs = delay + 900 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("alliance_solo_welcome_open_list", {})
return sAct
end
if nav.isInCity(r, anchors) then
if st.enterTries >= 2 then
st.outcome = "alliance_locked"
r.trace("alliance_solo_locked", { reason = "hud_alliance_unavailable" })
st.exitSteps = 0
return sExit
end
st.enterTries = st.enterTries + 1
if anchors.hud_btn_alliance
and r.tapAnchor("hud_btn_alliance", { quiet = true, afterMs = delay + 800 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("alliance_solo_tap_hud", { attempt = st.enterTries })
return
end
st.outcome = "alliance_locked"
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "alliance_locked"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
if anchors.modal_alliance_switch_close_x
and r.tapAnchor("modal_alliance_switch_close_x", { quiet = true, afterMs = delay + 550 }) then
r.resetStagnation()
return
end
local hazardHit, hazardName = sharedShop.isCurrencyHazardPresent(r, anchors, opts)
if hazardHit then
st.outcome = "hazard_blocked"
r.trace("alliance_hazard_blocked", { hazard = hazardName })
st.exitSteps = 0
return sExit
end
if anchors.alliance_join_screen_marker and r.exists("alliance_join_screen_marker", { quiet = true }) then
local applyStatus = M.stepUnalliedAutoApply(r, anchors, tracker, st, {
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "alliance_solo_apply",
})
st.outcome = applyStatus
st.exitSteps = 0
return sExit
end
if M.isWarehouseModalOpen(r, anchors) or M.isTerritoryScreen(r, anchors) then
local whStatus = M.stepTerritoryWarehouse(r, anchors, tracker, st, {
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "alliance_solo_wh",
})
if whStatus == "opened_warehouse" then
st.waitTicks = 0
return
end
st.outcome = whStatus
st.exitSteps = 0
return sExit
end
if isOnAllianceHub(r, anchors) then
if not st.territoryTapped and anchors.btn_alliance_territory_tile
and r.tapAnchor("btn_alliance_territory_tile", { quiet = true, afterMs = delay + 750 }) then
st.territoryTapped = true
st.waitTicks = 0
r.resetStagnation()
r.trace("alliance_solo_open_territory", {})
return
end
if anchors.btn_alliance_help_tile
and r.tapAnchor("btn_alliance_help_tile", { quiet = true, afterMs = delay + 650 }) then
st.waitTicks = 0
st.outcome = "alliance_help_checked"
st.exitSteps = 0
return sExit
end
st.outcome = "alliance_hub_empty"
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "alliance_empty"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
local finalOutcome = st.outcome
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("alliance_post_homing_city", { outcome = finalOutcome })
end
r.trace("alliance_solo_done", { outcome = finalOutcome })
resetSoloState()
r.succeed("alliance_solo_complete")
return
end
st.exitSteps = st.exitSteps + 1
if st.exitSteps > maxPostHomingSteps then
r.trace("alliance_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
resetSoloState()
r.fail("POST_HOMING_FAILED")
return
end
if M.isWarehouseModalOpen(r, anchors) and anchors.modal_upgrade_close_x
and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 450 }) then
return
end
local _, exitTag = sharedShop.exitShop(r, anchors, nav, tracker, { delayMs = delay })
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
end
package.loaded["whiteout.mod_daily"] = nil
package.preload["whiteout.mod_daily"] = function(...)
local nav = require("whiteout.common_nav")
local modExplore = require("whiteout.mod_exploration")
local modHero = require("whiteout.mod_hero")
local modIntel = require("whiteout.mod_intel")
local sharedEventClaim = require("whiteout.shared_event_claim")
local modAlliance = require("whiteout.mod_alliance")
local M = {}
local function recordSkip(r, summary, featureName, reason)
r.heartbeat("skip_" .. tostring(featureName))
r.trace("feature_skipped", { feature = featureName, reason = reason or "locked_or_absent" })
if summary and type(summary.skippedFeatures) == "table" then
summary.skippedFeatures[#summary.skippedFeatures + 1] = featureName
end
end
function M.registerMailFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "daily_mail"
local nextState = opts.nextState
local summary = opts.summary
local onEmptyVisit = opts.onEmptyVisit
local delay = tracker.actionDelayMs
local sEnter = prefix .. "_enter"
local sClaim = prefix .. "_claim"
local sExit = prefix .. "_exit"
local st = {
enterMisses = 0,
claimTapped = false,
anyClaimed = false,
tabSwitches = 0,
visitedTabXs = {},
waitTicks = 0,
exitTicks = 0,
exitLoops = 0,
}
local function resetFlow()
st.enterMisses = 0
st.claimTapped = false
st.anyClaimed = false
st.tabSwitches = 0
st.visitedTabXs = {}
st.waitTicks = 0
st.exitTicks = 0
st.exitLoops = 0
end
local function hasVisitedMailTab(px)
for i = 1, #st.visitedTabXs do
if math.abs(st.visitedTabXs[i] - px) <= 85 then
return true
end
end
return false
end
local function finishFlow(r, reason)
local wasEmpty = (not st.anyClaimed and reason ~= "mail_skipped")
resetFlow()
tracker.resetStreak()
if wasEmpty and type(onEmptyVisit) == "function" then
onEmptyVisit(r, reason or "mail_empty")
end
if nextState then
return nextState
end
r.succeed(reason or "mail_complete")
end
rt.state(sEnter, function(r)
if nav.isMailScreen(r, anchors) then
st.enterMisses = 0
st.waitTicks = 0
return sClaim
end
if r.tapAnchor("hud_btn_mail", { quiet = true, afterMs = delay + 550 }) then
st.enterMisses = 0
st.waitTicks = 0
return sClaim
end
st.enterMisses = st.enterMisses + 1
if nav.isInCity(r, anchors) and st.enterMisses >= 3 then
recordSkip(r, summary, "mail", "locked_or_absent")
return finishFlow(r, "mail_skipped")
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
return
end
if st.enterMisses >= 5 then
recordSkip(r, summary, "mail", "entry_timeout")
return finishFlow(r, "mail_skipped")
end
end)
rt.state(sClaim, function(r)
local onBagStats = anchors.bag_screen_stats_icon and r.exists("bag_screen_stats_icon", { quiet = true })
local inMailSubscreen = not nav.isOnCityOrWorldHud(r, anchors)
and not onBagStats
and not nav.isVipScreen(r, anchors)
and anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true })
local onMail = nav.isMailScreen(r, anchors)
or (inMailSubscreen and (r.exists("btn_mail_claim_all", { quiet = true })
or r.exists("mail_empty_text", { quiet = true })
or (anchors.mail_tab_inactive_red_dot and r.exists("mail_tab_inactive_red_dot", { quiet = true }))))
if onMail then
if not st.claimTapped and r.tapAnchor("btn_mail_claim_all", { quiet = true, afterMs = delay + 750 }) then
st.claimTapped = true
st.anyClaimed = true
st.waitTicks = 0
tracker.speedupsExhausted = false
tracker.newSpeedupsHarvested = true
if summary then
summary.mailClaimed = true
end
r.trace("daily_mail_claimed", { tabSwitches = st.tabSwitches })
return
end
if st.tabSwitches < 4 and anchors.mail_tab_inactive_red_dot then
local px, py, m = r.find("mail_tab_inactive_red_dot", { quiet = true })
if px and not hasVisitedMailTab(px) then
st.visitedTabXs[#st.visitedTabXs + 1] = px
st.tabSwitches = st.tabSwitches + 1
st.claimTapped = false
st.waitTicks = 0
r.resetStagnation()
tracker.tapMatch(r, anchors, "mail_tab_inactive_red_dot", px, py, m, delay + 600)
r.trace("daily_mail_switch_tab", { tabSwitch = st.tabSwitches, x = px })
return
end
end
if st.claimTapped
or r.exists("mail_empty_text", { quiet = true })
or not r.exists("btn_mail_claim_all", { quiet = true }) then
st.exitTicks = 0
return sExit
end
end
st.waitTicks = st.waitTicks + 1
r.heartbeat("daily_mail_wait")
if st.waitTicks >= 6 then
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return finishFlow(r, "mail_complete")
end
st.exitLoops = st.exitLoops + 1
if st.exitLoops >= 10 then
return finishFlow(r, "mail_exit_cap")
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
return finishFlow(r, "mail_complete")
end
end)
return sEnter
end
function M.registerCheckinFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "daily_checkin"
local nextState = opts.nextState
local summary = opts.summary
local delay = tracker.actionDelayMs
local sEnter = prefix .. "_enter"
local sClaim = prefix .. "_claim"
local sExit = prefix .. "_exit"
local st = {
enterMisses = 0,
claimTapped = false,
waitTicks = 0,
exitTicks = 0,
exitLoops = 0,
}
local function resetFlow()
st.enterMisses = 0
st.claimTapped = false
st.waitTicks = 0
st.exitTicks = 0
st.exitLoops = 0
end
local function finishFlow(r, reason)
resetFlow()
tracker.resetStreak()
if nextState then
return nextState
end
r.succeed(reason or "checkin_complete")
end
rt.state(sEnter, function(r)
if r.exists("checkin_7day_banner", { quiet = true })
or r.exists("btn_7day_claim_green", { quiet = true })
or (anchors.login_gifts_free_header and r.exists("login_gifts_free_header", { quiet = true })) then
st.enterMisses = 0
st.waitTicks = 0
return sClaim
end
if (anchors.hud_btn_7day_checkin and r.tapAnchor("hud_btn_7day_checkin", { quiet = true, afterMs = delay + 600 }))
or (anchors.signal_hud_7day_calendar_red and r.tapAnchor("signal_hud_7day_calendar_red", { quiet = true, afterMs = delay + 650 })) then
st.enterMisses = 0
st.waitTicks = 0
return sClaim
end
st.enterMisses = st.enterMisses + 1
if nav.isInCity(r, anchors) and st.enterMisses >= 2 then
recordSkip(r, summary, "7day_checkin", "locked_or_absent")
return finishFlow(r, "checkin_skipped")
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
return
end
if st.enterMisses >= 5 then
recordSkip(r, summary, "7day_checkin", "locked_or_absent")
return finishFlow(r, "checkin_skipped")
end
end)
rt.state(sClaim, function(r)
if anchors.login_gifts_free_header and r.exists("login_gifts_free_header", { quiet = true }) then
if not st.claimTapped
and ((anchors.btn_login_gift_free_glow
and r.tapAnchor("btn_login_gift_free_glow", { quiet = true, afterMs = delay + 750 }))
or (anchors.btn_login_gift_day1_free
and r.tapAnchor("btn_login_gift_day1_free", { quiet = true, afterMs = delay + 750 }))) then
st.claimTapped = true
st.waitTicks = 0
tracker.speedupsExhausted = false
tracker.newSpeedupsHarvested = true
if summary then
summary.checkinClaimed = true
end
r.trace("daily_checkin_claimed", { mode = "login_gifts_free" })
return
end
if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 }) then
st.exitTicks = 0
return sExit
end
end
if not st.claimTapped and r.tapAnchor("btn_7day_claim_green", { quiet = true, afterMs = delay + 750 }) then
st.claimTapped = true
st.waitTicks = 0
tracker.speedupsExhausted = false
tracker.newSpeedupsHarvested = true
if summary then
summary.checkinClaimed = true
end
r.trace("daily_checkin_claimed", { mode = "7day_banner" })
return
end
if r.exists("checkin_7day_banner", { quiet = true }) then
r.tapAnchor("checkin_7day_banner", { quiet = true, afterMs = delay + 450 })
st.exitTicks = 0
return sExit
end
if nav.isInCity(r, anchors) then
return finishFlow(r, "checkin_complete")
end
st.waitTicks = st.waitTicks + 1
r.heartbeat("daily_checkin_wait")
if st.waitTicks >= 4 then
st.exitTicks = 0
return sExit
end
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return finishFlow(r, "checkin_complete")
end
st.exitLoops = st.exitLoops + 1
if st.exitLoops >= 10 then
return finishFlow(r, "checkin_exit_cap")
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
if st.exitTicks >= 6 then
return finishFlow(r, "checkin_complete")
end
end)
return sEnter
end
function M.registerVipFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "daily_vip"
local nextState = opts.nextState
local summary = opts.summary
local onEmptyVisit = opts.onEmptyVisit
local delay = tracker.actionDelayMs
local sEnter = prefix .. "_enter"
local sClaim = prefix .. "_claim"
local sExit = prefix .. "_exit"
local st = {
enterMisses = 0,
claimTapped = false,
chestClaimed = false,
waitTicks = 0,
exitTicks = 0,
exitLoops = 0,
}
local function resetFlow()
st.enterMisses = 0
st.claimTapped = false
st.chestClaimed = false
st.waitTicks = 0
st.exitTicks = 0
st.exitLoops = 0
end
local function finishFlow(r, reason)
if not st.claimTapped and type(onEmptyVisit) == "function" then
onEmptyVisit(r, reason)
end
resetFlow()
tracker.resetStreak()
if nextState then
return nextState
end
r.succeed(reason or "vip_complete")
end
rt.state(sEnter, function(r)
if nav.isVipScreen(r, anchors) then
st.enterMisses = 0
st.waitTicks = 0
return sClaim
end
if anchors.hud_btn_vip and r.tapAnchor("hud_btn_vip", { quiet = true, afterMs = delay + 600 }) then
st.enterMisses = 0
st.waitTicks = 0
r.trace("feature_unlocked", { feature = "vip" })
return sClaim
end
st.enterMisses = st.enterMisses + 1
if nav.isInCity(r, anchors) and st.enterMisses >= 2 then
recordSkip(r, summary, "vip", "locked_or_absent")
return finishFlow(r, "vip_skipped")
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
return
end
if st.enterMisses >= 4 then
recordSkip(r, summary, "vip", "entry_timeout")
return finishFlow(r, "vip_skipped")
end
end)
rt.state(sClaim, function(r)
if anchors.modal_vip_login_days_close_x
and r.tapAnchor("modal_vip_login_days_close_x", { quiet = true, afterMs = delay + 350 }) then
st.waitTicks = 0
r.trace("daily_vip_dismiss_login_days_modal", {})
return
end
if anchors.modal_vip_login_close_x
and r.tapAnchor("modal_vip_login_close_x", { quiet = true, afterMs = delay + 350 }) then
st.waitTicks = 0
r.trace("daily_vip_dismiss_login_modal", {})
return
end
if nav.isVipScreen(r, anchors) then
if not st.claimTapped
and anchors.btn_vip_daily_points_red
and r.tapAnchor("btn_vip_daily_points_red", { quiet = true, afterMs = delay + 700 }) then
st.claimTapped = true
st.waitTicks = 0
if summary then
summary.vipClaimed = true
end
r.trace("daily_vip_claimed", {})
return
end
st.exitTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
r.heartbeat("daily_vip_wait")
if st.waitTicks >= 4 then
st.exitTicks = 0
return sExit
end
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return finishFlow(r, "vip_complete")
end
st.exitLoops = st.exitLoops + 1
if st.exitLoops >= 10 then
return finishFlow(r, "vip_exit_cap")
end
if st.exitLoops == 8 then
r.key("back", { afterMs = delay + 450 })
return
end
if anchors.modal_vip_login_days_close_x
and r.tapAnchor("modal_vip_login_days_close_x", { quiet = true, afterMs = delay + 350 }) then
st.exitTicks = 0
r.trace("daily_vip_exit_dismiss_login_days", {})
return
end
if anchors.modal_vip_login_close_x
and r.tapAnchor("modal_vip_login_close_x", { quiet = true, afterMs = delay + 350 }) then
st.exitTicks = 0
r.trace("daily_vip_exit_dismiss_login", {})
return
end
if nav.isVipScreen(r, anchors)
and not nav.tryTapSubscreenTutorialHand(r, tracker, anchors)
and nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "daily_vip_exit_back_arrow" }) then
st.exitTicks = 0
return
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
st.exitTicks = 0
return
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks >= 6 then
return finishFlow(r, "vip_complete")
end
end)
return sEnter
end
function M.registerAllianceFlow(rt, tracker, anchors, opts)
return modAlliance.registerAllianceFlow(rt, tracker, anchors, opts)
end
function M.registerMissionsFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "daily_missions"
local nextState = opts.nextState
local summary = opts.summary
local onEmptyVisit = opts.onEmptyVisit
local maxMissionClaims = tonumber(opts.maxMissionClaims) or 10
local delay = tracker.actionDelayMs
local sEnter = prefix .. "_enter"
local sClaim = prefix .. "_claim"
local sExit = prefix .. "_exit"
local st = {
enterMisses = 0,
waitTicks = 0,
claimed = 0,
activityChestsClaimed = 0,
tabSwitchTries = 0,
checkedGrowth = false,
chapterFadeSettleTicks = 0,
exitTicks = 0,
exitLoops = 0,
}
local function resetFlow()
st.enterMisses = 0
st.waitTicks = 0
st.claimed = 0
st.activityChestsClaimed = 0
st.tabSwitchTries = 0
st.checkedGrowth = false
st.chapterFadeSettleTicks = 0
st.exitTicks = 0
st.exitLoops = 0
end
local function finishFlow(r, reason)
local wasEmpty = (st.claimed == 0 and st.activityChestsClaimed == 0 and reason ~= "missions_skipped")
resetFlow()
tracker.resetStreak()
if wasEmpty and type(onEmptyVisit) == "function" then
onEmptyVisit(r, reason or "missions_empty")
end
if nextState then
return nextState
end
r.succeed(reason or "missions_complete")
end
rt.state(sEnter, function(r)
local hasWildernessModal = anchors.modal_wilderness_explore_close_x
and r.exists("modal_wilderness_explore_close_x", { quiet = true })
if not hasWildernessModal and ((anchors.missions_header_daily and r.exists("missions_header_daily", { quiet = true }))
or (anchors.missions_tab_daily_active and r.exists("missions_tab_daily_active", { quiet = true }))
or (not nav.isInCity(r, anchors) and anchors.missions_tab_daily_inactive and r.exists("missions_tab_daily_inactive", { quiet = true }))) then
st.enterMisses = 0
st.waitTicks = 0
return sClaim
end
if (anchors.hud_btn_missions and r.tapAnchor("hud_btn_missions", { quiet = true, afterMs = delay + 600 }))
or (anchors.signal_hud_missions_badge and r.tapAnchor("signal_hud_missions_badge", { quiet = true, afterMs = delay + 600 }))
or (anchors.signal_hud_missions_badge_v2 and r.tapAnchor("signal_hud_missions_badge_v2", { quiet = true, afterMs = delay + 600 })) then
st.enterMisses = 0
st.waitTicks = 0
return sClaim
end
st.enterMisses = st.enterMisses + 1
if nav.isInCity(r, anchors) then
recordSkip(r, summary, "daily_missions", "locked_or_absent")
return finishFlow(r, "missions_skipped")
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
return
end
if st.enterMisses >= 4 then
recordSkip(r, summary, "daily_missions", "entry_timeout")
return finishFlow(r, "missions_skipped")
end
end)
rt.state(sClaim, function(r)
if anchors.banner_chapter_reward
and r.tapAnchor("banner_chapter_reward", { quiet = true, afterMs = delay + 350 }) then
r.resetStagnation()
tracker.resetStreak()
st.activityChestsClaimed = st.activityChestsClaimed + 1
st.waitTicks = 0
r.trace("daily_mission_reward_dismissed", { source = "banner_chapter_reward", count = st.activityChestsClaimed })
return
end
if not nav.isOnCityOrWorldHud(r, anchors)
and not (anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }))
and anchors.prompt_tap_to_exit
and r.tapAnchor("prompt_tap_to_exit", { quiet = true, afterMs = delay + 350 }) then
r.resetStagnation()
tracker.resetStreak()
st.activityChestsClaimed = st.activityChestsClaimed + 1
st.waitTicks = 0
r.trace("daily_mission_reward_dismissed", { source = "prompt_tap_to_exit", count = st.activityChestsClaimed })
return
end
local hasWildernessModal = anchors.modal_wilderness_explore_close_x
and r.exists("modal_wilderness_explore_close_x", { quiet = true })
local onDailyTab = not hasWildernessModal
and ((anchors.missions_header_daily and r.exists("missions_header_daily", { quiet = true }))
or (anchors.missions_tab_daily_active and r.exists("missions_tab_daily_active", { quiet = true })))
if onDailyTab then
if st.claimed < maxMissionClaims
and ((anchors.btn_mission_claim_green and r.tapAnchor("btn_mission_claim_green", { quiet = true, afterMs = delay + 650 }))
or (anchors.btn_claim_green and r.tapAnchor("btn_claim_green", { quiet = true, afterMs = delay + 650 }))) then
r.resetStagnation()
st.claimed = st.claimed + 1
tracker.speedupsExhausted = false
tracker.newSpeedupsHarvested = true
if summary then
summary.missionsClaimed = (summary.missionsClaimed or 0) + 1
end
st.waitTicks = 0
r.trace("daily_mission_claimed", { count = st.claimed })
return
end
if not st.checkedGrowth and anchors.missions_tab_growth_inactive_red
and r.tapAnchor("missions_tab_growth_inactive_red", { quiet = true, afterMs = delay + 600 }) then
st.checkedGrowth = true
st.waitTicks = 0
r.trace("daily_missions_switch_growth", {})
return
end
r.trace("daily_missions_done", { claimed = st.claimed })
st.exitTicks = 0
return sExit
end
if not nav.isInCity(r, anchors) and anchors.missions_tab_daily_inactive then
if st.claimed < maxMissionClaims
and ((anchors.btn_mission_claim_green and r.tapAnchor("btn_mission_claim_green", { quiet = true, afterMs = delay + 600 }))
or (anchors.btn_claim_green and r.tapAnchor("btn_claim_green", { quiet = true, afterMs = delay + 600 }))) then
r.resetStagnation()
st.claimed = st.claimed + 1
tracker.speedupsExhausted = false
tracker.newSpeedupsHarvested = true
if summary then
summary.missionsClaimed = (summary.missionsClaimed or 0) + 1
end
st.waitTicks = 0
r.trace("growth_mission_claimed", { count = st.claimed })
return
end
if st.checkedGrowth then
r.trace("growth_missions_done", { claimed = st.claimed })
st.exitTicks = 0
return sExit
end
if st.tabSwitchTries < 2
and r.tapAnchor("missions_tab_daily_inactive", { quiet = true, afterMs = delay + 550 }) then
st.tabSwitchTries = st.tabSwitchTries + 1
st.waitTicks = 0
r.trace("feature_unlocked", { feature = "daily_missions" })
return
end
end
if r.exists("chapter_dialog_close", { quiet = true })
or (anchors.chapter_header_title and r.exists("chapter_header_title", { quiet = true })) then
if st.claimed < maxMissionClaims
and ((anchors.btn_claim_green and r.tapAnchor("btn_claim_green", { quiet = true, afterMs = delay + 650 }))
or (anchors.btn_mission_claim_green and r.tapAnchor("btn_mission_claim_green", { quiet = true, afterMs = delay + 650 }))) then
r.resetStagnation()
st.claimed = st.claimed + 1
st.waitTicks = 0
st.chapterFadeSettleTicks = 0
tracker.speedupsExhausted = false
tracker.newSpeedupsHarvested = true
if summary then
summary.missionsClaimed = (summary.missionsClaimed or 0) + 1
end
r.trace("chapter_task_claimed_in_missions", { count = st.claimed })
return
end
if st.chapterFadeSettleTicks < 1 then
st.chapterFadeSettleTicks = st.chapterFadeSettleTicks + 1
r.heartbeat("chapter_missions_fade_settle")
r.sleep(500)
return
end
if st.claimed > 0 then
r.trace("daily_missions_done", { claimed = st.claimed, mode = "chapter" })
else
recordSkip(r, summary, "daily_missions", "locked_or_absent")
end
st.exitTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
r.heartbeat("daily_missions_wait")
if st.waitTicks >= 9 then
recordSkip(r, summary, "daily_missions", "locked_or_absent")
st.exitTicks = 0
return sExit
end
r.sleep(450)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return finishFlow(r, "missions_complete")
end
st.exitLoops = st.exitLoops + 1
if st.exitLoops >= 10 then
return finishFlow(r, "missions_exit_cap")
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
if st.exitTicks >= 6 then
return finishFlow(r, "missions_complete")
end
end)
return sEnter
end
function M.registerEventsFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "daily_events"
local nextState = opts.nextState
local summary = opts.summary
local onEmptyVisit = opts.onEmptyVisit
local onClaimed = opts.onClaimed
local maxEventClaims = tonumber(opts.maxEventClaims) or 12
local maxTabSwitches = tonumber(opts.maxTabSwitches) or 4
local delay = tracker.actionDelayMs
local sEnter = prefix .. "_enter"
local sClaim = prefix .. "_claim"
local sExit = prefix .. "_exit"
local st = {
enterMisses = 0,
waitTicks = 0,
exitTicks = 0,
exitLoops = 0,
claim = {
claimed = 0,
chestClaims = 0,
tabSwitches = 0,
swipedTabs = false,
visitedTabXs = {},
startedAt = nil,
},
}
local function resetFlow()
st.enterMisses = 0
st.waitTicks = 0
st.exitTicks = 0
st.exitLoops = 0
st.claim.claimed = 0
st.claim.chestClaims = 0
st.claim.tabSwitches = 0
st.claim.swipedTabs = false
st.claim.visitedTabXs = {}
st.claim.startedAt = nil
end
local function finishFlow(r, reason)
local claimedCount = (st.claim and st.claim.claimed) or 0
local finalReason = reason or "events_complete"
if claimedCount == 0 and type(onEmptyVisit) == "function" then
onEmptyVisit(r, finalReason)
elseif claimedCount > 0 and type(onClaimed) == "function" then
onClaimed(r, claimedCount)
end
resetFlow()
tracker.resetStreak()
if nextState then
return nextState
end
r.succeed(finalReason)
end
rt.state(sEnter, function(r)
if sharedEventClaim.isEventHubScreen(r, anchors) then
st.enterMisses = 0
st.waitTicks = 0
st.claim.startedAt = os.time()
return sClaim
end
local hasEntry, entryAnchor = sharedEventClaim.hasEventHudEntry(r, anchors)
if hasEntry and entryAnchor
and r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 750 }) then
st.enterMisses = 0
st.waitTicks = 0
st.claim.startedAt = os.time()
r.trace("feature_unlocked", { feature = "regular_events", anchor = entryAnchor })
return sClaim
end
st.enterMisses = st.enterMisses + 1
if nav.isInCity(r, anchors) and st.enterMisses >= 2 then
recordSkip(r, summary, "events", "no_red_dot_or_absent")
return finishFlow(r, "events_skipped")
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
return
end
if st.enterMisses >= 4 then
recordSkip(r, summary, "events", "entry_timeout")
return finishFlow(r, "events_skipped")
end
end)
rt.state(sClaim, function(r)
if sharedEventClaim.isEventHubScreen(r, anchors)
or (anchors.prompt_tap_to_exit and r.exists("prompt_tap_to_exit", { quiet = true }))
or (anchors.banner_chapter_reward and r.exists("banner_chapter_reward", { quiet = true })) then
st.waitTicks = 0
local status, detail = sharedEventClaim.stepClaim(r, anchors, st.claim, {
tracker = tracker,
summary = summary,
commit = true,
delayMs = delay,
maxClaims = maxEventClaims,
maxTabSwitches = maxTabSwitches,
maxDurationSec = tonumber(opts.maxDurationSec) or 45,
labelPrefix = "daily_events",
})
if status == "claimed" then
r.trace("daily_event_claimed", { count = st.claim.claimed, anchor = detail })
return
elseif status == "tab_switched" then
r.trace("daily_event_switch_tab", { tabSwitch = st.claim.tabSwitches, anchor = detail })
return
elseif status == "tab_swiped" then
r.trace("daily_event_swipe_tabs", {})
return
elseif status == "dismissed_banner" then
return
end
r.trace("daily_events_done", {
claimed = st.claim.claimed,
tabSwitches = st.claim.tabSwitches,
status = status,
detail = detail,
})
nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "daily_events_done" })
st.exitTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
r.heartbeat("daily_events_wait")
if st.waitTicks >= 4 then
st.exitTicks = 0
return sExit
end
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return finishFlow(r, "events_complete")
end
st.exitLoops = st.exitLoops + 1
if st.exitLoops >= 10 then
return finishFlow(r, "events_exit_cap")
end
if st.exitLoops == 8 then
r.key("back", { afterMs = delay + 450 })
return
end
local reachedCity = sharedEventClaim.exitEventHub(r, anchors, nav, tracker, { delayMs = delay })
if reachedCity then
return finishFlow(r, "events_complete")
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks >= 6 then
return finishFlow(r, "events_complete")
end
end)
return sEnter
end
function M.registerHarvestFeastFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "daily_harvest_feast"
local nextState = opts.nextState
local summary = opts.summary
local maxClaims = tonumber(opts.maxClaims) or 16
local delay = tracker.actionDelayMs
local sEnter = prefix .. "_enter"
local sClaim = prefix .. "_claim"
local sExit = prefix .. "_exit"
local st = {
enterMisses = 0,
waitTicks = 0,
exitTicks = 0,
exitLoops = 0,
usedAll = false,
checkedMenu = false,
checkedPass = false,
checkedWishTab = false,
checkedCommissions = false,
returnedWishSubtab = false,
claimed = 0,
}
local function resetFlow()
st.enterMisses = 0
st.waitTicks = 0
st.exitTicks = 0
st.exitLoops = 0
st.usedAll = false
st.checkedMenu = false
st.checkedPass = false
st.checkedWishTab = false
st.checkedCommissions = false
st.returnedWishSubtab = false
st.claimed = 0
end
local function finishFlow(r, reason)
resetFlow()
tracker.resetStreak()
if nextState then
return nextState
end
r.succeed(reason or "harvest_feast_complete")
end
rt.state(sEnter, function(r)
if anchors.harvest_feast_screen_header and r.exists("harvest_feast_screen_header", { quiet = true }) then
st.enterMisses = 0
st.waitTicks = 0
return sClaim
end
if anchors.signal_hud_harvest_feast_red
and r.tapAnchor("signal_hud_harvest_feast_red", { quiet = true, afterMs = delay + 800 }) then
st.enterMisses = 0
st.waitTicks = 0
r.trace("feature_unlocked", { feature = "harvest_feast" })
return sClaim
end
st.enterMisses = st.enterMisses + 1
if nav.isInCity(r, anchors) and st.enterMisses >= 2 then
recordSkip(r, summary, "harvest_feast", "no_red_dot_or_absent")
return finishFlow(r, "harvest_feast_skipped")
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
return
end
if st.enterMisses >= 4 then
recordSkip(r, summary, "harvest_feast", "entry_timeout")
return finishFlow(r, "harvest_feast_skipped")
end
end)
rt.state(sClaim, function(r)
if anchors.harvest_feast_screen_header and r.exists("harvest_feast_screen_header", { quiet = true }) then
st.waitTicks = 0
if not st.usedAll and anchors.btn_harvest_feast_use_all
and r.tapAnchor("btn_harvest_feast_use_all", { quiet = true, afterMs = delay + 950 }) then
r.resetStagnation()
st.usedAll = true
st.checkedMenu = true
st.checkedPass = false
tracker.speedupsExhausted = false
tracker.newSpeedupsHarvested = true
if summary then
summary.harvestFeastClaimed = (summary.harvestFeastClaimed or 0) + 1
end
r.trace("daily_harvest_feast_use_all", {})
return
end
if st.claimed < maxClaims and anchors.harvest_feast_pass_free_glow
and r.tapAnchor("harvest_feast_pass_free_glow", { quiet = true, afterMs = delay + 750 }) then
r.resetStagnation()
st.claimed = st.claimed + 1
tracker.speedupsExhausted = false
tracker.newSpeedupsHarvested = true
if summary then
summary.harvestFeastClaimed = (summary.harvestFeastClaimed or 0) + 1
end
r.trace("daily_harvest_feast_free_claim", { count = st.claimed })
return
end
if st.claimed < maxClaims and anchors.hf_wish_milestone_10_ready
and r.tapAnchor("hf_wish_milestone_10_ready", { quiet = true, afterMs = delay + 900 }) then
r.resetStagnation()
st.claimed = st.claimed + 1
st.checkedWishTab = true
tracker.speedupsExhausted = false
tracker.newSpeedupsHarvested = true
if summary then
summary.harvestFeastClaimed = (summary.harvestFeastClaimed or 0) + 1
end
r.trace("daily_harvest_feast_wish_milestone_10", { count = st.claimed })
return
end
if st.claimed < maxClaims and anchors.btn_hf_wish_ticket_x1
and r.tapAnchor("btn_hf_wish_ticket_x1", { quiet = true, afterMs = delay + 1400 }) then
r.resetStagnation()
st.claimed = st.claimed + 1
st.checkedWishTab = true
tracker.speedupsExhausted = false
tracker.newSpeedupsHarvested = true
if summary then
summary.harvestFeastClaimed = (summary.harvestFeastClaimed or 0) + 1
end
r.trace("daily_harvest_feast_wish_free_ticket", { count = st.claimed })
return
end
if st.claimed < maxClaims and anchors.btn_hf_commission_claim_green
and r.tapAnchor("btn_hf_commission_claim_green", { quiet = true, afterMs = delay + 750 }) then
r.resetStagnation()
st.claimed = st.claimed + 1
st.checkedWishTab = true
st.checkedCommissions = true
tracker.speedupsExhausted = false
tracker.newSpeedupsHarvested = true
if summary then
summary.harvestFeastClaimed = (summary.harvestFeastClaimed or 0) + 1
end
r.trace("daily_harvest_feast_commission_claim", { count = st.claimed })
return
end
if not st.checkedCommissions and anchors.hf_subtab_commissions_red
and r.tapAnchor("hf_subtab_commissions_red", { quiet = true, afterMs = delay + 650 }) then
st.checkedWishTab = true
st.checkedCommissions = true
r.trace("daily_harvest_feast_open_commissions", {})
return
end
if st.checkedCommissions and not st.returnedWishSubtab and anchors.hf_subtab_wish_red
and r.tapAnchor("hf_subtab_wish_red", { quiet = true, afterMs = delay + 650 }) then
st.returnedWishSubtab = true
r.trace("daily_harvest_feast_return_wish_subtab", {})
return
end
if not st.checkedMenu and anchors.harvest_feast_tab_menu_inactive
and r.tapAnchor("harvest_feast_tab_menu_inactive", { quiet = true, afterMs = delay + 650 }) then
st.checkedMenu = true
r.trace("daily_harvest_feast_open_menu", {})
return
end
if not st.checkedPass and anchors.harvest_feast_tab_pass_red
and r.tapAnchor("harvest_feast_tab_pass_red", { quiet = true, afterMs = delay + 650 }) then
st.checkedPass = true
r.trace("daily_harvest_feast_open_pass", {})
return
end
if not st.checkedWishTab and anchors.hf_tab_wish_house_red
and r.tapAnchor("hf_tab_wish_house_red", { quiet = true, afterMs = delay + 650 }) then
st.checkedWishTab = true
r.trace("daily_harvest_feast_open_wish_tab", {})
return
end
if anchors.btn_harvest_feast_back
and r.tapAnchor("btn_harvest_feast_back", { quiet = true, afterMs = delay + 550 }) then
r.trace("daily_harvest_feast_done", { claimed = st.claimed, usedAll = st.usedAll })
st.exitTicks = 0
return sExit
end
end
if nav.isInCity(r, anchors) then
return finishFlow(r, "harvest_feast_complete")
end
st.waitTicks = st.waitTicks + 1
r.heartbeat("daily_harvest_feast_wait")
if st.waitTicks >= 4 then
st.exitTicks = 0
return sExit
end
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return finishFlow(r, "harvest_feast_complete")
end
st.exitLoops = st.exitLoops + 1
if st.exitLoops >= 10 then
return finishFlow(r, "harvest_feast_exit_cap")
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
if st.exitTicks >= 6 then
return finishFlow(r, "harvest_feast_complete")
end
end)
return sEnter
end
function M.registerRedPacketFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "daily_red_packet"
local nextState = opts.nextState
local summary = opts.summary
local delay = tracker.actionDelayMs
local sEnter = prefix .. "_enter"
local sClaim = prefix .. "_claim"
local sExit = prefix .. "_exit"
local st = {
enterMisses = 0,
waitTicks = 0,
exitTicks = 0,
exitLoops = 0,
openedCard = false,
claimed = false,
}
local function resetFlow()
st.enterMisses = 0
st.waitTicks = 0
st.exitTicks = 0
st.exitLoops = 0
st.openedCard = false
st.claimed = false
end
local function finishFlow(r, reason)
resetFlow()
tracker.resetStreak()
if nextState then
return nextState
end
r.succeed(reason or "red_packet_complete")
end
rt.state(sEnter, function(r)
if (anchors.btn_red_packet_open_orange and r.exists("btn_red_packet_open_orange", { quiet = true }))
or (anchors.chat_red_packet_card and r.exists("chat_red_packet_card", { quiet = true }))
or (anchors.modal_red_packet_close_x and r.exists("modal_red_packet_close_x", { quiet = true })) then
st.enterMisses = 0
st.waitTicks = 0
return sClaim
end
if anchors.signal_hud_red_packet
and r.tapAnchor("signal_hud_red_packet", { quiet = true, afterMs = delay + 750 }) then
st.enterMisses = 0
st.waitTicks = 0
r.trace("daily_red_packet_open_chat", {})
return sClaim
end
st.enterMisses = st.enterMisses + 1
if st.enterMisses >= 2 then
recordSkip(r, summary, "red_packet", "absent")
return finishFlow(r, "red_packet_absent")
end
end)
rt.state(sClaim, function(r)
if not st.claimed and anchors.btn_red_packet_open_orange
and r.tapAnchor("btn_red_packet_open_orange", { quiet = true, afterMs = delay + 950 }) then
r.resetStagnation()
st.claimed = true
st.waitTicks = 0
if summary then
summary.redPacketsClaimed = (summary.redPacketsClaimed or 0) + 1
end
r.trace("daily_red_packet_claimed", { count = summary and summary.redPacketsClaimed or 1 })
return
end
if st.claimed and anchors.modal_red_packet_close_x
and nav.dismissModalCloseX(r, tracker, anchors, "modal_red_packet_close_x", { reason = "close_red_packet_modal", afterMs = delay + 900 }) then
st.exitTicks = 0
return sExit
end
if not st.openedCard and anchors.chat_red_packet_card
and r.tapAnchor("chat_red_packet_card", { quiet = true, afterMs = delay + 750 }) then
r.resetStagnation()
st.openedCard = true
st.waitTicks = 0
r.trace("daily_red_packet_tap_card", {})
return
end
if anchors.modal_red_packet_close_x
and nav.dismissModalCloseX(r, tracker, anchors, "modal_red_packet_close_x", { reason = "close_red_packet_modal", afterMs = delay + 900 }) then
st.exitTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
r.heartbeat("daily_red_packet_wait")
if st.waitTicks >= 4 then
st.exitTicks = 0
return sExit
end
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return finishFlow(r, "red_packet_complete")
end
st.exitLoops = st.exitLoops + 1
if st.exitLoops >= 10 then
return finishFlow(r, "red_packet_exit_cap")
end
if st.exitLoops == 8 then
r.key("back", { afterMs = delay + 450 })
return
end
if anchors.modal_red_packet_close_x
and nav.dismissModalCloseX(r, tracker, anchors, "modal_red_packet_close_x", { reason = "close_red_packet_modal", afterMs = delay + 900 }) then
st.exitTicks = 0
return
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
st.exitTicks = 0
return
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks >= 6 then
return finishFlow(r, "red_packet_exit_timeout")
end
end)
return sEnter
end
function M.register(rt, tracker, anchors, opts)
opts = opts or {}
local maxFreeRecruits = tonumber(opts.maxFreeRecruits) or 2
local maxMissionClaims = tonumber(opts.maxMissionClaims) or 10
local summary = {
mailClaimed = false,
exploreChestClaimed = false,
heroFreeRecruited = 0,
checkinClaimed = false,
vipClaimed = false,
allianceStatus = "skipped",
allianceChestsClaimed = 0,
allianceShopBought = 0,
allianceTechDonated = 0,
eventsClaimed = 0,
harvestFeastClaimed = 0,
redPacketsClaimed = 0,
intelClaimed = 0,
intelDispatched = 0,
missionsClaimed = 0,
skippedFeatures = {},
}
local doneTicks = 0
rt.state("daily_done", function(r)
if nav.isInCity(r, anchors) or doneTicks >= 3 then
r.trace("daily_summary", {
mailClaimed = summary.mailClaimed,
exploreChestClaimed = summary.exploreChestClaimed,
heroFreeRecruited = summary.heroFreeRecruited,
checkinClaimed = summary.checkinClaimed,
vipClaimed = summary.vipClaimed,
allianceStatus = summary.allianceStatus,
allianceChestsClaimed = summary.allianceChestsClaimed,
allianceShopBought = summary.allianceShopBought,
allianceTechDonated = summary.allianceTechDonated,
eventsClaimed = summary.eventsClaimed,
harvestFeastClaimed = summary.harvestFeastClaimed,
redPacketsClaimed = summary.redPacketsClaimed,
intelClaimed = summary.intelClaimed,
intelDispatched = summary.intelDispatched,
missionsClaimed = summary.missionsClaimed,
skippedFeatures = summary.skippedFeatures,
})
r.succeed("daily_complete")
end
doneTicks = doneTicks + 1
nav.tryBackOrClose(r, tracker, { anchors = anchors })
end)
local sMissionsEnter = M.registerMissionsFlow(rt, tracker, anchors, {
prefix = "daily_missions",
maxMissionClaims = maxMissionClaims,
summary = summary,
nextState = "daily_done",
})
local sIntelEnter = modIntel.registerFlow(rt, tracker, anchors, {
prefix = "daily_intel",
maxTasks = tonumber(opts.maxIntelTasks) or 6,
summary = summary,
nextState = sMissionsEnter,
})
local afterRedPacket = opts.skipIntel and sMissionsEnter or sIntelEnter
local sRedPacketEnter = M.registerRedPacketFlow(rt, tracker, anchors, {
prefix = "daily_red_packet",
summary = summary,
nextState = afterRedPacket,
})
local sHarvestFeastEnter = M.registerHarvestFeastFlow(rt, tracker, anchors, {
prefix = "daily_harvest_feast",
summary = summary,
nextState = sRedPacketEnter,
})
local sEventsEnter = M.registerEventsFlow(rt, tracker, anchors, {
prefix = "daily_events",
summary = summary,
nextState = sHarvestFeastEnter,
})
local sAllianceEnter = M.registerAllianceFlow(rt, tracker, anchors, {
prefix = "daily_alliance",
allianceHelpAnchor = opts.allianceHelpAnchor,
summary = summary,
nextState = sEventsEnter,
})
local sVipEnter = M.registerVipFlow(rt, tracker, anchors, {
prefix = "daily_vip",
summary = summary,
nextState = sAllianceEnter,
})
local sCheckinEnter = M.registerCheckinFlow(rt, tracker, anchors, {
prefix = "daily_checkin",
summary = summary,
nextState = opts.skipVip and sAllianceEnter or sVipEnter,
})
local sHeroEnter = modHero.registerFlow(rt, tracker, anchors, {
prefix = "daily_hero",
recruitOnly = true,
maxFreeRecruits = maxFreeRecruits,
summary = summary,
nextState = sCheckinEnter,
})
local sExpEnter = modExplore.registerFlow(rt, tracker, anchors, {
prefix = "daily_exp",
chestOnly = true,
summary = summary,
nextState = sHeroEnter,
})
local sMailEnter = M.registerMailFlow(rt, tracker, anchors, {
prefix = "daily_mail",
summary = summary,
nextState = sExpEnter,
})
return sMailEnter
end
return M
end
package.loaded["whiteout.shared_queue"] = nil
package.preload["whiteout.shared_queue"] = function(...)
local nav = require("whiteout.common_nav")
local M = {}
local DEFAULT_HAZARD_ANCHORS = {
"modal_hire_builder_queue",
"modal_cash_shop_header",
"modal_first_topup_banner",
"modal_first_topup_close_x",
"modal_milestone_pack_close_x",
"btn_diamond_instant_yellow",
"btn_instant_finish_diamond_bottom",
}
function M.hasQuickQueueTab(r, anchors)
return nav.hasQuickQueueTab(r, anchors)
end
function M.isDrawerOpen(r, anchors)
return nav.isQuickQueueOpen(r, anchors)
end
function M.isQueueHazardPresent(r, anchors, opts)
if not anchors then
return false, nil
end
opts = opts or {}
local list = opts.hazardAnchors or DEFAULT_HAZARD_ANCHORS
for i = 1, #list do
local name = list[i]
if anchors[name] and r.exists(name, { quiet = true }) then
return true, name
end
end
return false, nil
end
local function pointToRectDist(px, py, rect)
local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
local dx = 0
if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
local dy = 0
if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
return math.sqrt(dx * dx + dy * dy)
end
local function isSafeQueueJumpTarget(r, tx, ty, opts)
opts = opts or {}
local sx, sy = r.getScale()
sx = sx or 1.0
sy = sy or 1.0
local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)
local hx1, hy1 = r.mapPoint(660, 1265, "left")
local hx2, hy2 = r.mapPoint(875, 1405, "left")
if pointToRectDist(tx, ty, { hx1, hy1, hx2, hy2 }) < safeMargin then
return false, "second_builder_hire_zone"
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
return true, nil
end
function M.openDrawer(r, anchors, navMod, tracker, opts)
opts = opts or {}
local navLib = navMod or nav
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
if navLib.isQuickQueueOpen(r, anchors) then
return true, "already_open"
end
if not navLib.hasQuickQueueTab(r, anchors) then
return false, "queue_not_unlocked"
end
if navLib.openQuickQueue(r, anchors, delayMs + 550) then
r.resetStagnation()
return true, "opened"
end
return false, "open_failed"
end
function M.closeDrawer(r, anchors, navMod, tracker, opts)
opts = opts or {}
local navLib = navMod or nav
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
if not navLib.isQuickQueueOpen(r, anchors) then
return true, "already_closed"
end
navLib.closeQuickQueue(r, anchors, delayMs + 350)
r.resetStagnation()
r.trace("dismiss_quick_queue_drawer", {})
return true, "closed"
end
function M.switchTab(r, anchors, tabName, opts)
opts = opts or {}
local delayMs = tonumber(opts.delayMs) or 650
if not anchors then
return false, "no_anchors"
end
if tabName == "city" then
if anchors.quick_queue_tab_city_active and r.exists("quick_queue_tab_city_active", { quiet = true }) then
return true, "already_city"
end
if anchors.quick_queue_tab_city_inactive
and r.tapAnchor("quick_queue_tab_city_inactive", { quiet = true, afterMs = delayMs + 450 }) then
r.resetStagnation()
return true, "switched_city"
end
r.tap(157, 910, { attach = "left", label = "quick_queue_tab_city", afterMs = delayMs + 450 })
r.resetStagnation()
return true, "switched_city_fallback"
end
if tabName == "daily" then
if anchors.quick_queue_tab_daily_active and r.exists("quick_queue_tab_daily_active", { quiet = true }) then
return true, "already_daily"
end
end
local tabAnchor = nil
if anchors.quick_queue_tab_city_active and r.exists("quick_queue_tab_city_active", { quiet = true }) then
tabAnchor = "quick_queue_tab_city_active"
elseif anchors.quick_queue_tab_city_inactive and r.exists("quick_queue_tab_city_inactive", { quiet = true }) then
tabAnchor = "quick_queue_tab_city_inactive"
end
local offsetX = (tabName == "wilderness") and 290 or 580
local label = (tabName == "wilderness") and "quick_queue_tab_wilderness" or "quick_queue_tab_daily"
if tabAnchor then
local px, py, m = r.find(tabAnchor, { quiet = true })
if px then
local sx, sy = r.getScale()
if m and m.scaleX and m.scaleY then
sx, sy = m.scaleX, m.scaleY
end
r.tap(px + offsetX * sx, py + 25 * sy, {
raw = true,
label = label,
afterMs = delayMs + 500,
})
r.resetStagnation()
return true, "switched_" .. tostring(tabName)
end
end
local fallbackX = (tabName == "wilderness") and 445 or 737
r.tap(fallbackX, 910, { attach = "left", label = label .. "_fallback", afterMs = delayMs + 500 })
r.resetStagnation()
return true, "switched_" .. tostring(tabName) .. "_fallback"
end
function M.readCitySnapshot(r, anchors)
local snap = {
tabActive = false,
builder1 = "unknown",
builder1Anchor = nil,
research = "unknown",
researchAnchor = nil,
troops = "unknown",
troopsAnchor = nil,
hospital = "idle",
hasHireQueueHazard = false,
}
if not anchors then
return snap
end
snap.tabActive = (anchors.quick_queue_tab_city_active and r.exists("quick_queue_tab_city_active", { quiet = true })) == true
if anchors.quick_queue_builder1_idle_go and r.exists("quick_queue_builder1_idle_go", { quiet = true }) then
snap.builder1 = "idle"
snap.builder1Anchor = "quick_queue_builder1_idle_go"
elseif anchors.quick_queue_builder1_idle_go_16x9 and r.exists("quick_queue_builder1_idle_go_16x9", { quiet = true }) then
snap.builder1 = "idle"
snap.builder1Anchor = "quick_queue_builder1_idle_go_16x9"
elseif anchors.quick_queue_builder1_busy_go and r.exists("quick_queue_builder1_busy_go", { quiet = true }) then
snap.builder1 = "busy"
snap.builder1Anchor = "quick_queue_builder1_busy_go"
end
if anchors.quick_queue_research_idle_go and r.exists("quick_queue_research_idle_go", { quiet = true }) then
snap.research = "idle"
snap.researchAnchor = "quick_queue_research_idle_go"
elseif anchors.quick_queue_research_busy_go and r.exists("quick_queue_research_busy_go", { quiet = true }) then
snap.research = "busy"
snap.researchAnchor = "quick_queue_research_busy_go"
elseif snap.tabActive then
snap.research = "busy"
end
if anchors.quick_queue_troop_done_check and r.exists("quick_queue_troop_done_check", { quiet = true }) then
snap.troops = "done"
snap.troopsAnchor = "quick_queue_troop_done_check"
elseif anchors.quick_queue_troop_idle_go and r.exists("quick_queue_troop_idle_go", { quiet = true }) then
snap.troops = "idle"
snap.troopsAnchor = "quick_queue_troop_idle_go"
elseif anchors.quick_queue_marksman_idle_go and r.exists("quick_queue_marksman_idle_go", { quiet = true }) then
snap.troops = "idle"
snap.troopsAnchor = "quick_queue_marksman_idle_go"
elseif anchors.quick_queue_troop_busy_go and r.exists("quick_queue_troop_busy_go", { quiet = true }) then
snap.troops = "busy"
snap.troopsAnchor = "quick_queue_troop_busy_go"
elseif snap.tabActive then
snap.troops = "busy"
end
if anchors.signal_city_hospital_wounded_bubble
and r.exists("signal_city_hospital_wounded_bubble", { quiet = true }) then
snap.hospital = "wounded"
elseif anchors.btn_hospital_cure_blue and r.exists("btn_hospital_cure_blue", { quiet = true }) then
snap.hospital = "wounded"
end
snap.hasHireQueueHazard = select(1, M.isQueueHazardPresent(r, anchors)) == true
return snap
end
function M.readWildernessSnapshot(r, anchors)
local snap = {
marchQueueFull = false,
hasGatherCta = false,
wildernessTabOpen = false,
}
if not anchors then
return snap
end
snap.wildernessTabOpen = M.isDrawerOpen(r, anchors)
and not (anchors.quick_queue_tab_city_active and r.exists("quick_queue_tab_city_active", { quiet = true }))
and not (anchors.quick_queue_tab_daily_active and r.exists("quick_queue_tab_daily_active", { quiet = true }))
snap.marchQueueFull = (anchors.modal_march_queue_full_header
and r.exists("modal_march_queue_full_header", { quiet = true })) == true
snap.hasGatherCta = (anchors.btn_world_gather_blue
and r.exists("btn_world_gather_blue", { quiet = true })) == true
return snap
end
function M.readDailySnapshot(r, anchors)
local snap = {
tabActive = false,
arena = "locked",
arenaAnchor = nil,
}
if not anchors then
return snap
end
snap.tabActive = (anchors.quick_queue_tab_daily_active
and r.exists("quick_queue_tab_daily_active", { quiet = true })) == true
if anchors.quick_queue_arena_go_red and r.exists("quick_queue_arena_go_red", { quiet = true }) then
snap.arena = "ready"
snap.arenaAnchor = "quick_queue_arena_go_red"
elseif anchors.quick_queue_arena_icon and r.exists("quick_queue_arena_icon", { quiet = true }) then
snap.arena = "done"
end
return snap
end
function M.jumpToQueueRow(r, anchors, targetAnchor, opts)
opts = opts or {}
local hazardHit, hazardName = M.isQueueHazardPresent(r, anchors, opts)
if hazardHit then
r.trace("queue_hazard_blocked", { hazard = hazardName, target = targetAnchor or "" })
return "hazard_blocked", hazardName
end
if not targetAnchor or not anchors or not anchors[targetAnchor] then
return "missing", targetAnchor
end
local px, py, m = r.find(targetAnchor, { quiet = true })
if not px then
return "missing", targetAnchor
end
local spec = anchors[targetAnchor]
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeQueueJumpTarget(r, tx, ty, opts)
if not safeOk then
r.trace("queue_hazard_blocked", {
reason = unsafeReason,
target = targetAnchor,
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
return "hazard_blocked", unsafeReason
end
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or 650
local labelPrefix = tostring(opts.labelPrefix or "queue")
if type(r.captureEvidence) == "function"
and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
r.captureEvidence("queue_before_commit", {
anchor = targetAnchor,
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
end
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = targetAnchor,
label = labelPrefix .. "_" .. targetAnchor,
afterMs = delayMs + 750,
})
if ok then
r.resetStagnation()
if tag == "dry_commit" then
r.trace("queue_jump_dry_commit", { anchor = targetAnchor, x = math.floor(tx + 0.5), y = math.floor(ty + 0.5) })
return "dry_commit", targetAnchor
end
r.trace("queue_jump_ok", { anchor = targetAnchor })
return "jumped", targetAnchor
end
return "missing", targetAnchor
end
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
opts = opts or {}
local delay = (tracker and tracker.actionDelayMs) or 650
local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
local sHoming = "homing_to_city"
local sEnter = "queue_solo_enter"
local sAct = "queue_solo_act"
local sExit = "queue_homing_exit"
local st = {
homingSteps = 0,
homingIdleSteps = 0,
openTries = 0,
cityRead = false,
dailyTapped = false,
dailyRead = false,
cityJumpAnchor = nil,
waitTicks = 0,
exitSteps = 0,
exitIdleSteps = 0,
outcome = "unknown",
}
local function resetSoloState()
st.homingSteps = 0
st.homingIdleSteps = 0
st.openTries = 0
st.cityRead = false
st.dailyTapped = false
st.dailyRead = false
st.cityJumpAnchor = nil
st.waitTicks = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.outcome = "unknown"
end
rt.state(sHoming, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
st.homingSteps = 0
st.homingIdleSteps = 0
st.openTries = 0
st.cityRead = false
st.dailyTapped = false
st.dailyRead = false
st.cityJumpAnchor = nil
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("queue_pre_homing_city", { phase = "phase0" })
end
r.trace("queue_homing_ready", {})
return sEnter
end
st.homingSteps = st.homingSteps + 1
if st.homingSteps > maxPreHomingSteps then
r.trace("queue_homing_failed", { steps = st.homingSteps })
r.fail("HOMING_FAILED")
return
end
if nav.isQuickQueueOpen(r, anchors) then
M.closeDrawer(r, anchors, nav, tracker, { delayMs = delay })
return
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
st.homingIdleSteps = 0
return
end
if not nav.isOnCityOrWorldHud(r, anchors) then
st.homingIdleSteps = st.homingIdleSteps + 1
if st.homingIdleSteps >= 1 then
r.key("back", { afterMs = delay + 550 })
r.resetStagnation()
r.trace("homing_key_back_fallback", { steps = st.homingSteps, phase = "pre_homing" })
end
end
end)
rt.state(sEnter, function(r)
if M.isDrawerOpen(r, anchors) or select(1, M.isQueueHazardPresent(r, anchors, opts)) then
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("queue_drawer_opened", {})
end
return sAct
end
if nav.isInCity(r, anchors) then
if not M.hasQuickQueueTab(r, anchors) then
st.outcome = "queue_not_unlocked"
if type(r.persistSet) == "function" then
r.persistSet("queue_not_unlocked_ts", os.time())
end
r.trace("queue_not_unlocked", { reason = "hud_quick_queue_tab_absent" })
st.exitSteps = 0
return sExit
end
if st.openTries >= 2 then
st.outcome = "queue_not_unlocked"
r.trace("queue_not_unlocked", { reason = "open_drawer_retries_exhausted" })
st.exitSteps = 0
return sExit
end
st.openTries = st.openTries + 1
local opened = M.openDrawer(r, anchors, nav, tracker, { delayMs = delay })
if opened then
st.waitTicks = 0
r.trace("queue_solo_open_drawer", { attempt = st.openTries })
return sAct
end
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "queue_not_unlocked"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local hazardHit, hazardName = M.isQueueHazardPresent(r, anchors, opts)
if hazardHit then
st.outcome = "queue_hazard_blocked"
r.trace("queue_hazard_blocked", { hazard = hazardName })
st.exitSteps = 0
return sExit
end
if not M.isDrawerOpen(r, anchors) then
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = st.cityRead and "queue_snapshot_done" or "queue_empty"
st.exitSteps = 0
return sExit
end
r.sleep(350)
return
end
st.waitTicks = 0
if not st.cityRead then
if anchors.quick_queue_tab_city_inactive and r.exists("quick_queue_tab_city_inactive", { quiet = true }) then
M.switchTab(r, anchors, "city", { delayMs = delay })
return
end
local citySnap = M.readCitySnapshot(r, anchors)
st.cityRead = true
st.cityJumpAnchor = citySnap.builder1Anchor or citySnap.researchAnchor or citySnap.troopsAnchor
r.trace("queue_snapshot_city", {
builder1 = citySnap.builder1,
research = citySnap.research,
troops = citySnap.troops,
hospital = citySnap.hospital,
hasHireQueueHazard = citySnap.hasHireQueueHazard,
})
M.switchTab(r, anchors, "daily", { delayMs = delay })
st.dailyTapped = true
return
end
if not st.dailyRead then
local dailySnap = M.readDailySnapshot(r, anchors)
if not dailySnap.tabActive and st.dailyTapped then
st.waitTicks = st.waitTicks + 1
if st.waitTicks < 2 then
r.sleep(350)
return
end
end
st.dailyRead = true
r.trace("queue_snapshot_daily", {
tabActive = dailySnap.tabActive,
arena = dailySnap.arena,
})
if dailySnap.arena == "ready" and dailySnap.arenaAnchor then
local jStatus = M.jumpToQueueRow(r, anchors, dailySnap.arenaAnchor, {
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "queue_solo",
})
st.outcome = (jStatus == "dry_commit") and "dry_commit" or jStatus
st.exitSteps = 0
return sExit
end
if st.cityJumpAnchor then
M.switchTab(r, anchors, "city", { delayMs = delay })
return
end
st.outcome = "queue_snapshot_done"
st.exitSteps = 0
return sExit
end
if st.cityJumpAnchor then
local jStatus = M.jumpToQueueRow(r, anchors, st.cityJumpAnchor, {
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "queue_solo",
})
st.outcome = (jStatus == "dry_commit") and "dry_commit" or ((jStatus == "missing") and "queue_snapshot_done" or jStatus)
st.exitSteps = 0
return sExit
end
st.outcome = "queue_snapshot_done"
st.exitSteps = 0
return sExit
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
local finalOutcome = st.outcome
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("queue_post_homing_city", { outcome = finalOutcome })
end
r.trace("queue_solo_done", { outcome = finalOutcome })
resetSoloState()
r.succeed("queue_solo_complete")
return
end
st.exitSteps = st.exitSteps + 1
if st.exitSteps > maxPostHomingSteps then
r.trace("queue_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
resetSoloState()
r.fail("POST_HOMING_FAILED")
return
end
if nav.isQuickQueueOpen(r, anchors) then
M.closeDrawer(r, anchors, nav, tracker, { delayMs = delay })
return
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
st.exitIdleSteps = 0
return
end
if not nav.isOnCityOrWorldHud(r, anchors) then
st.exitIdleSteps = st.exitIdleSteps + 1
if st.exitIdleSteps >= 1 then
r.key("back", { afterMs = delay + 550 })
r.resetStagnation()
r.trace("homing_key_back_fallback", { steps = st.exitSteps, phase = "post_homing" })
end
end
end)
return sHoming
end
return M
end
package.loaded["whiteout.shared_accel"] = nil
package.preload["whiteout.shared_accel"] = function(...)
local nav = require("whiteout.common_nav")
local sharedQueue = require("whiteout.shared_queue")
local M = {}
local DEFAULT_FREE_USE_ANCHORS = {
"btn_speedup_use_blue",
}
local DEFAULT_BLOCKING_HAZARD_ANCHORS = {
"modal_cash_shop_header",
"modal_first_topup_banner",
"modal_first_topup_close_x",
"modal_milestone_pack_close_x",
"modal_hire_builder_queue",
}
local BUSY_QUEUE_GO_ANCHORS = {
"quick_queue_builder1_busy_go",
}
local RADIAL_SPEEDUP_ANCHORS = {
"btn_building_radial_speedup",
"btn_furnace_speedup_bottom_right",
"btn_furnace_speedup_left_half",
}
function M.isAccelModalOpen(r, anchors, opts)
if not anchors then
return false, nil
end
if nav.isOnCityOrWorldHud(r, anchors) then
return false, nil
end
opts = opts or {}
if anchors.modal_speedup_empty_prompt and r.exists("modal_speedup_empty_prompt", { quiet = true }) then
return true, "empty_prompt"
end
if type(opts.modalHeaderAnchors) == "table" then
for i = 1, #opts.modalHeaderAnchors do
local name = opts.modalHeaderAnchors[i]
if anchors[name] and r.exists(name, { quiet = true }) then
return true, "speedup_modal"
end
end
end
if (anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }))
or (anchors.btn_speedup_use_blue and r.exists("btn_speedup_use_blue", { quiet = true }))
or (anchors.btn_speedup_oneclick_blue and r.exists("btn_speedup_oneclick_blue", { quiet = true })) then
return true, "speedup_modal"
end
return false, nil
end
function M.isDiamondSpeedupHazard(r, anchors, opts)
if not anchors then
return false, nil
end
opts = opts or {}
local list = opts.blockingHazardAnchors or DEFAULT_BLOCKING_HAZARD_ANCHORS
for i = 1, #list do
local name = list[i]
if anchors[name] and r.exists(name, { quiet = true }) then
return true, name
end
end
if anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }) then
return true, "btn_diamond_instant_yellow"
end
return false, nil
end
local function pointToRectDist(px, py, rect)
local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
local dx = 0
if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
local dy = 0
if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
return math.sqrt(dx * dx + dy * dy)
end
local function isSafeAccelTarget(r, tx, ty, anchors, opts)
opts = opts or {}
local sx, sy = r.getScale()
sx = sx or 1.0
sy = sy or 1.0
local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)
local _, yTop = r.mapPoint(140, 1810, "center")
local xRight, yBot = r.mapPoint(705, 2040, "center")
local xLeft = select(1, r.mapPoint(140, 1810, "center"))
if pointToRectDist(tx, ty, { xLeft, yTop, xRight, yBot }) < safeMargin then
return false, "left_diamond_instant_zone"
end
if anchors and anchors.btn_instant_finish_diamond_bottom then
local dx, dy = r.find("btn_instant_finish_diamond_bottom", { quiet = true })
if dx and math.sqrt((tx - dx) * (tx - dx) + (ty - dy) * (ty - dy)) < (safeMargin + 40 * math.min(sx, sy)) then
return false, "btn_instant_finish_diamond_proximity"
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
return true, nil
end
local function captureBeforeCommit(r, anchorName, tx, ty)
if type(r.captureEvidence) ~= "function" then
return
end
local shouldCapture = (type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
or (type(r.isDryCommit) == "function" and r.isDryCommit())
if shouldCapture then
r.captureEvidence("accel_before_commit", {
anchor = anchorName or "",
x = tx or 0,
y = ty or 0,
})
end
end
function M.stepAccelerate(r, anchors, navMod, tracker, state, opts)
state = state or {}
opts = opts or {}
local summary = opts.summary
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
local afterUseMs = tonumber(opts.afterUseMs) or math.min(delayMs, 420)
local maxUses = tonumber(opts.maxUses) or 1
local labelPrefix = tostring(opts.labelPrefix or "accel")
local freeUseAnchors = opts.freeUseAnchors or DEFAULT_FREE_USE_ANCHORS
state.uses = state.uses or 0
local hazardHit, hazardName = M.isDiamondSpeedupHazard(r, anchors, opts)
if hazardHit then
r.trace("accel_hazard_blocked", { hazard = hazardName, uses = state.uses })
return "accel_hazard_blocked", hazardName
end
local isOpen, kind = M.isAccelModalOpen(r, anchors, opts)
if not isOpen then
return "waiting", "accel_modal_not_visible"
end
if kind == "empty_prompt" then
if type(r.persistSet) == "function" then
r.persistSet("accel_last_empty_ts", os.time())
end
r.trace("accel_no_free_coupons", { reason = "empty_prompt", uses = state.uses })
return "accel_no_free_coupons", "empty_prompt"
end
if state.uses >= maxUses then
if type(r.persistSet) == "function" then
r.persistSet("accel_last_done_ts", os.time())
end
r.trace("accel_done", { uses = state.uses, reason = "max_uses_reached" })
return "accel_done", "max_uses_reached"
end
for i = 1, #freeUseAnchors do
local anchorName = freeUseAnchors[i]
local spec = anchors and anchors[anchorName]
if spec then
local px, py, m = r.find(anchorName, { quiet = true })
if px then
local streakCap = tonumber(opts.sameSpotStreakCap) or 80
if not (tracker and tracker.isSameSpot(anchorName, px, py) and tracker.streak >= streakCap) then
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeAccelTarget(r, tx, ty, anchors, opts)
if not safeOk then
r.trace("accel_hazard_blocked", {
anchor = anchorName,
reason = unsafeReason,
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
return "accel_hazard_blocked", unsafeReason
end
captureBeforeCommit(r, anchorName, math.floor(tx + 0.5), math.floor(ty + 0.5))
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = anchorName,
label = labelPrefix .. "_" .. anchorName,
afterMs = afterUseMs,
})
if ok then
if tracker and type(tracker.recordTap) == "function" then
tracker.recordTap(anchorName, px, py)
end
r.resetStagnation()
if tag == "dry_commit" then
r.trace("accel_dry_commit", {
anchor = anchorName,
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
return "dry_commit", anchorName
end
state.uses = state.uses + 1
if summary then
summary.speedupsUsed = (summary.speedupsUsed or 0) + 1
end
r.trace("accel_used_free_coupon", {
anchor = anchorName,
uses = state.uses,
total = summary and summary.speedupsUsed or state.uses,
})
return "used", anchorName
end
end
end
end
end
if type(r.persistSet) == "function" then
r.persistSet("accel_last_empty_ts", os.time())
end
r.trace("accel_no_free_coupons", { reason = "no_free_button", uses = state.uses })
return "accel_no_free_coupons", "no_free_button"
end
function M.exitAccelModal(r, anchors, navMod, tracker, opts)
opts = opts or {}
local navLib = navMod or nav
local delayMs = (tracker and tracker.actionDelayMs) or tonumber(opts.delayMs) or 650
if navLib.isInCity(r, anchors) and not navLib.isQuickQueueOpen(r, anchors) then
return true, "city_hud"
end
local isOpen, kind = M.isAccelModalOpen(r, anchors, opts)
if isOpen then
if anchors.modal_upgrade_close_x
and navLib.dismissModalCloseX(r, tracker, anchors, "modal_upgrade_close_x", {
reason = "exit_accel_modal_x",
afterMs = delayMs + 400,
}) then
return false, "close_accel_modal_x"
end
if kind == "empty_prompt" and anchors.modal_speedup_empty_prompt
and r.tapAnchor("modal_speedup_empty_prompt", { quiet = true, afterMs = delayMs + 400 }) then
return false, "close_empty_prompt_x"
end
r.key("back", { afterMs = delayMs + 450 })
return false, "key_back_accel_modal"
end
if navLib.isQuickQueueOpen(r, anchors) then
navLib.closeQuickQueue(r, anchors, delayMs + 350)
return false, "close_quick_queue"
end
if navLib.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true }) then
return false, "try_back_or_close"
end
r.sleep(math.min(delayMs, 400))
return false, "waiting"
end
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
opts = opts or {}
local delay = (tracker and tracker.actionDelayMs) or 650
local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
local sHoming = "homing_to_city"
local sEnter = "accel_solo_enter"
local sAct = "accel_solo_act"
local sExit = "accel_homing_exit"
local st = {
homingSteps = 0,
homingIdleSteps = 0,
qqOpenTries = 0,
busyQueueTapped = false,
centerBuildingTapped = false,
waitTicks = 0,
exitSteps = 0,
exitIdleSteps = 0,
outcome = "unknown",
accel = { uses = 0 },
}
local function resetSoloState()
st.homingSteps = 0
st.homingIdleSteps = 0
st.qqOpenTries = 0
st.busyQueueTapped = false
st.centerBuildingTapped = false
st.waitTicks = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.outcome = "unknown"
st.accel.uses = 0
end
rt.state(sHoming, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
st.homingSteps = 0
st.homingIdleSteps = 0
st.qqOpenTries = 0
st.busyQueueTapped = false
st.centerBuildingTapped = false
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("accel_pre_homing_city", { phase = "phase0" })
end
r.trace("accel_homing_ready", {})
return sEnter
end
st.homingSteps = st.homingSteps + 1
if st.homingSteps > maxPreHomingSteps then
r.trace("accel_homing_failed", { steps = st.homingSteps })
r.fail("HOMING_FAILED")
return
end
local _, exitTag = M.exitAccelModal(r, anchors, nav, tracker, { delayMs = delay })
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
if select(1, M.isAccelModalOpen(r, anchors, opts))
or select(1, M.isDiamondSpeedupHazard(r, anchors, opts)) then
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("accel_modal_entered", {})
end
return sAct
end
for i = 1, #RADIAL_SPEEDUP_ANCHORS do
local name = RADIAL_SPEEDUP_ANCHORS[i]
if anchors[name] and r.tapAnchor(name, { quiet = true, afterMs = delay + 750 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("accel_entry_open_speedup_modal", { anchor = name })
return sAct
end
end
if st.busyQueueTapped and not nav.isQuickQueueOpen(r, anchors) then
if anchors.tutorial_hand_dl
and r.tapAnchor("tutorial_hand_dl", { quiet = true, afterMs = delay + 650 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("accel_entry_radial_hand", {})
return
end
if not st.centerBuildingTapped then
st.centerBuildingTapped = true
st.waitTicks = 0
r.tap(720, 1560, {
attach = "center",
label = "accel_select_centered_building",
afterMs = delay + 600,
})
r.resetStagnation()
r.trace("accel_select_centered_building", { x = 720, y = 1560 })
return
end
end
if sharedQueue.isDrawerOpen(r, anchors) then
local citySnap = sharedQueue.readCitySnapshot(r, anchors)
if citySnap.builder1 == "busy" and citySnap.builder1Anchor then
local jStatus = sharedQueue.jumpToQueueRow(r, anchors, citySnap.builder1Anchor, {
commit = false,
delayMs = delay,
labelPrefix = "accel_entry",
})
if jStatus == "jumped" then
st.busyQueueTapped = true
st.waitTicks = 0
r.resetStagnation()
r.trace("accel_entry_goto_busy_queue", { anchor = citySnap.builder1Anchor })
return
end
end
for i = 1, #BUSY_QUEUE_GO_ANCHORS do
local name = BUSY_QUEUE_GO_ANCHORS[i]
if anchors[name] and r.tapAnchor(name, { quiet = true, afterMs = delay + 800 }) then
st.busyQueueTapped = true
st.waitTicks = 0
r.resetStagnation()
r.trace("accel_entry_goto_busy_queue", { anchor = name })
return
end
end
st.outcome = "accel_no_active_queue"
if type(r.persistSet) == "function" then
r.persistSet("accel_last_empty_ts", os.time())
end
r.trace("accel_no_active_queue", { reason = "no_busy_queue_in_drawer" })
sharedQueue.closeDrawer(r, anchors, nav, tracker, { delayMs = delay })
st.exitSteps = 0
return sExit
end
if nav.isInCity(r, anchors) and not st.busyQueueTapped then
if st.qqOpenTries >= 2 then
st.outcome = "accel_no_active_queue"
r.trace("accel_no_active_queue", { reason = "quick_queue_unavailable" })
st.exitSteps = 0
return sExit
end
st.qqOpenTries = st.qqOpenTries + 1
if sharedQueue.openDrawer(r, anchors, nav, tracker, { delayMs = delay }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("accel_entry_open_quick_queue", { attempt = st.qqOpenTries })
return
end
st.outcome = "accel_no_active_queue"
r.trace("accel_no_active_queue", { reason = "quick_queue_tab_missing" })
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "accel_no_active_queue"
r.trace("accel_no_active_queue", { reason = "entry_wait_timeout" })
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepAccelerate(r, anchors, nav, tracker, st.accel, {
commit = true,
maxUses = tonumber(opts.maxAccelUses) or 1,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "accel_solo",
})
if status == "dry_commit" or status == "used" or status == "accel_done"
or status == "accel_no_free_coupons" or status == "accel_hazard_blocked" then
st.outcome = status
r.trace("accel_solo_act_finish", { outcome = status, detail = detail, uses = st.accel.uses })
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "accel_no_free_coupons"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
local finalOutcome = st.outcome
local usesCount = st.accel.uses
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("accel_post_homing_city", { outcome = finalOutcome, uses = usesCount })
end
r.trace("accel_solo_done", { outcome = finalOutcome, uses = usesCount })
resetSoloState()
r.succeed("accel_solo_complete")
return
end
st.exitSteps = st.exitSteps + 1
if st.exitSteps > maxPostHomingSteps then
r.trace("accel_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
resetSoloState()
r.fail("POST_HOMING_FAILED")
return
end
local _, exitTag = M.exitAccelModal(r, anchors, nav, tracker, { delayMs = delay })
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
end
package.loaded["whiteout.shared_march"] = nil
package.preload["whiteout.shared_march"] = function(...)
local nav = require("whiteout.common_nav")
local sharedFormation = require("whiteout.shared_formation")
local sharedQueue = require("whiteout.shared_queue")
local M = {}
local DEFAULT_DEPLOY_ANCHORS = {
"btn_world_gather_deploy_blue",
"btn_world_march_deploy_blue",
}
local DEFAULT_HAZARD_ANCHORS = {
"btn_diamond_instant_yellow",
"modal_cash_shop_header",
"modal_first_topup_banner",
"modal_first_topup_close_x",
"modal_milestone_pack_close_x",
"modal_hire_builder_queue",
}
function M.isOnWorldMap(r, anchors)
return (anchors and anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true })) == true
end
function M.isBarracksScreen(r, anchors)
if not anchors then
return false
end
return (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
or (anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
or (anchors.btn_troop_train_blue and r.exists("btn_troop_train_blue", { quiet = true }))
or false
end
function M.isWildernessLocked(r, anchors, tracker)
if tracker and tracker.wildernessLocked == true then
return true
end
local wildernessLockUntil = tonumber(nav.persistGet(r, "wilderness_locked_until_ts"))
if type(wildernessLockUntil) == "number" and os.time() < wildernessLockUntil then
return true
end
if anchors and anchors.modal_wilderness_explore_close_x
and r.exists("modal_wilderness_explore_close_x", { quiet = true }) then
return true
end
return false
end
function M.isMarchQueueFull(r, anchors, tracker)
if tracker and tracker.marchQueueFull == true then
return true
end
if anchors and anchors.modal_march_queue_full_header
and r.exists("modal_march_queue_full_header", { quiet = true }) then
return true
end
local wSnap = sharedQueue.readWildernessSnapshot(r, anchors)
return wSnap.marchQueueFull == true
end
function M.isMarchDeployScreen(r, anchors)
if not anchors or M.isBarracksScreen(r, anchors) then
return false
end
if not (anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true })) then
return false
end
if sharedFormation.detectMode(r, anchors) == "march_deploy" then
return true
end
return (anchors.btn_world_gather_deploy_blue and r.exists("btn_world_gather_deploy_blue", { quiet = true }))
or (anchors.btn_world_march_deploy_blue and r.exists("btn_world_march_deploy_blue", { quiet = true }))
or false
end
function M.isMarchSpendHazard(r, anchors, opts)
if not anchors then
return false, nil
end
opts = opts or {}
local list = opts.hazardAnchors or DEFAULT_HAZARD_ANCHORS
for i = 1, #list do
local name = list[i]
if anchors[name] and r.exists(name, { quiet = true }) then
return true, name
end
end
if opts.allowGetMoreModal ~= true then
if anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }) then
return true, "modal_get_more_header"
end
if not nav.isOnCityOrWorldHud(r, anchors)
and anchors.modal_shortage_close_x and r.exists("modal_shortage_close_x", { quiet = true }) then
return true, "modal_shortage_close_x"
end
end
return false, nil
end
local function pointToRectDist(px, py, rect)
local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
local dx = 0
if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
local dy = 0
if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
return math.sqrt(dx * dx + dy * dy)
end
local function isSafeMarchTarget(r, tx, ty, opts)
opts = opts or {}
local sx, sy = r.getScale()
sx = sx or 1.0
sy = sy or 1.0
local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)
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
return true, nil
end
local function captureBeforeCommit(r, tag, anchorName, tx, ty)
if type(r.captureEvidence) ~= "function" then
return
end
local shouldCapture = (type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
or (type(r.isDryCommit) == "function" and r.isDryCommit())
if shouldCapture then
r.captureEvidence(tag or "march_before_commit", {
anchor = anchorName or "",
x = tx or 0,
y = ty or 0,
})
end
end
function M.tryFreeStaminaCan(r, anchors, state, opts)
state = state or {}
opts = opts or {}
local hazardHit, hazardName = M.isMarchSpendHazard(r, anchors, { allowGetMoreModal = true, hazardAnchors = opts.hazardAnchors })
if hazardHit then
r.trace("march_hazard_blocked", { phase = "stamina_can", hazard = hazardName })
return "hazard_blocked", hazardName
end
local freeAnchors = opts.freeStaminaAnchors
if type(freeAnchors) ~= "table" or #freeAnchors == 0 then
if type(r.persistSet) == "function" then
r.persistSet("march_stamina_low_ts", os.time())
end
r.trace("march_stamina_low_no_free", { reason = "no_free_can_whitelist" })
return "no_free_stamina", "no_free_can_whitelist"
end
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or 650
local labelPrefix = tostring(opts.labelPrefix or "march")
for i = 1, #freeAnchors do
local anchorName = freeAnchors[i]
local spec = anchors and anchors[anchorName]
if spec then
local px, py, m = r.find(anchorName, { quiet = true })
if px then
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeMarchTarget(r, tx, ty, opts)
if not safeOk then
r.trace("march_hazard_blocked", { phase = "stamina_can", reason = unsafeReason, anchor = anchorName })
return "hazard_blocked", unsafeReason
end
captureBeforeCommit(r, "march_before_stamina_can", anchorName, math.floor(tx + 0.5), math.floor(ty + 0.5))
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = anchorName,
label = labelPrefix .. "_free_stamina_" .. anchorName,
afterMs = delayMs + 650,
})
if ok then
r.resetStagnation()
if tag == "dry_commit" then
r.trace("march_stamina_dry_commit", { anchor = anchorName })
return "dry_commit", anchorName
end
state.staminaCansUsed = (state.staminaCansUsed or 0) + 1
r.trace("march_stamina_refilled_free", { anchor = anchorName, used = state.staminaCansUsed })
return "refilled", anchorName
end
end
end
end
if type(r.persistSet) == "function" then
r.persistSet("march_stamina_low_ts", os.time())
end
r.trace("march_stamina_low_no_free", { reason = "no_free_can_visible" })
return "no_free_stamina", "no_free_can_visible"
end
function M.stepMarchDeploy(r, anchors, navMod, tracker, state, opts)
state = state or {}
opts = opts or {}
local navLib = navMod or nav
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
local labelPrefix = tostring(opts.labelPrefix or "march")
local deployAnchors = opts.deployAnchors or DEFAULT_DEPLOY_ANCHORS
state.dispatched = state.dispatched or 0
if M.isWildernessLocked(r, anchors, tracker) then
if type(r.persistSet) == "function" then
r.persistSet("march_wilderness_locked_ts", os.time())
end
r.trace("march_wilderness_locked", {})
return "wilderness_locked", "wilderness_locked"
end
if M.isMarchQueueFull(r, anchors, tracker) then
if tracker then
tracker.marchQueueFull = false
end
local fullSec = tonumber(opts.queueFullCooldownSec) or 180
nav.persistSet(r, "march_queue_full_until_ts", os.time() + fullSec)
nav.persistSet(r, "march_queue_full_ts", os.time())
if anchors.modal_march_queue_full_header and r.exists("modal_march_queue_full_header", { quiet = true }) then
navLib.tryBackOrClose(r, tracker, { anchors = anchors })
end
r.trace("march_queue_full", { dispatched = state.dispatched, cooldownSec = fullSec })
return "march_queue_full", "queue_full"
end
local hazardHit, hazardName = M.isMarchSpendHazard(r, anchors, opts)
if hazardHit then
navLib.tryBackOrClose(r, tracker, { anchors = anchors })
r.trace("march_hazard_blocked", { hazard = hazardName, dispatched = state.dispatched })
return "hazard_blocked", hazardName
end
if M.isMarchDeployScreen(r, anchors) then
for i = 1, #deployAnchors do
local deployAnchor = deployAnchors[i]
local spec = anchors and anchors[deployAnchor]
if spec then
local px, py, m = r.find(deployAnchor, { quiet = true })
if px and not (tracker and tracker.isSameSpot(deployAnchor, px, py) and tracker.streak >= 2) then
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeMarchTarget(r, tx, ty, opts)
if not safeOk then
r.trace("march_hazard_blocked", { reason = unsafeReason, anchor = deployAnchor })
return "hazard_blocked", unsafeReason
end
captureBeforeCommit(r, "march_before_commit", deployAnchor, math.floor(tx + 0.5), math.floor(ty + 0.5))
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = deployAnchor,
label = labelPrefix .. "_" .. deployAnchor,
afterMs = delayMs + 1100,
})
if ok then
if tracker and type(tracker.recordTap) == "function" then
tracker.recordTap(deployAnchor, px, py)
end
r.resetStagnation()
if tag == "dry_commit" then
r.trace("march_deploy_dry_commit", {
anchor = deployAnchor,
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
return "dry_commit", deployAnchor
end
state.dispatched = state.dispatched + 1
r.trace("march_dispatched", { anchor = deployAnchor, count = state.dispatched })
return "dispatched", deployAnchor
end
end
end
end
end
return "waiting", "deploy_not_visible"
end
function M.stepRallyJoinOrSearch(r, anchors, navMod, tracker, state, opts)
state = state or {}
opts = opts or {}
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
if M.isWildernessLocked(r, anchors, tracker) then
return "wilderness_locked", "wilderness_locked"
end
if M.isMarchQueueFull(r, anchors, tracker) then
return "march_queue_full", "queue_full"
end
local hazardHit, hazardName = M.isMarchSpendHazard(r, anchors, opts)
if hazardHit then
return "hazard_blocked", hazardName
end
if M.isMarchDeployScreen(r, anchors) then
return "on_deploy", "march_deploy"
end
if opts.rallyJoinAnchor and anchors[opts.rallyJoinAnchor]
and r.tapAnchor(opts.rallyJoinAnchor, { quiet = true, afterMs = delayMs + 850 }) then
r.resetStagnation()
r.trace("march_rally_join_tap", { anchor = opts.rallyJoinAnchor })
return "rally_tapped", opts.rallyJoinAnchor
end
for _, nodeAnchor in ipairs({ "btn_world_gather_blue", "btn_world_beast_attack_orange", "world_beast_card_cta" }) do
if anchors[nodeAnchor] and r.tapAnchor(nodeAnchor, { quiet = true, afterMs = delayMs + 850 }) then
r.resetStagnation()
r.trace("march_node_cta_tap", { anchor = nodeAnchor })
return "node_tapped", nodeAnchor
end
end
for _, searchBtn in ipairs({ "world_search_drawer_search", "btn_world_search_blue" }) do
if anchors[searchBtn] and r.tapAnchor(searchBtn, { quiet = true, afterMs = delayMs + 1150 }) then
state.searched = true
r.resetStagnation()
r.trace("march_search_submit", { anchor = searchBtn })
return "search_submitted", searchBtn
end
end
if M.isOnWorldMap(r, anchors) and not state.searched then
for _, magAnchor in ipairs({ "world_btn_search_magnifier", "world_btn_search_magnifier_day" }) do
if anchors[magAnchor] and r.tapAnchor(magAnchor, { quiet = true, afterMs = delayMs + 750 }) then
r.resetStagnation()
r.trace("march_open_search_magnifier", { anchor = magAnchor })
return "search_opened", magAnchor
end
end
end
return "waiting", "search_waiting"
end
function M.exitToCity(r, anchors, navMod, tracker, opts)
opts = opts or {}
local navLib = navMod or nav
local delayMs = (tracker and tracker.actionDelayMs) or tonumber(opts.delayMs) or 650
if navLib.isInCity(r, anchors) and not navLib.isQuickQueueOpen(r, anchors) then
return true, "city_hud"
end
if anchors.modal_march_queue_full_header and r.exists("modal_march_queue_full_header", { quiet = true }) then
if navLib.tryBackOrClose(r, tracker, { anchors = anchors }) then
return false, "close_queue_full"
end
end
if M.isMarchDeployScreen(r, anchors) then
if navLib.tapBackArrowOrKey(r, tracker, anchors, {
reason = "exit_march_deploy_back_arrow",
verifiedBackArrow = true,
}) then
return false, "exit_march_deploy"
end
end
if M.isOnWorldMap(r, anchors) then
if (anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true }))
or (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true })) then
r.tap(720, 460, { attach = "top", label = "march_close_search_backdrop", afterMs = delayMs + 450 })
return false, "close_search_drawer"
end
if r.tapAnchor("hud_city_btn", { quiet = true, afterMs = delayMs + 950 }) then
r.resetStagnation()
return false, "return_to_city"
end
end
if navLib.tryBackOrClose(r, tracker, { anchors = anchors }) then
return false, "try_back_or_close"
end
r.sleep(math.min(delayMs, 400))
return false, "waiting"
end
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
opts = opts or {}
local delay = (tracker and tracker.actionDelayMs) or 650
local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
local sHoming = "homing_to_city"
local sEnter = "march_solo_enter"
local sAct = "march_solo_act"
local sExit = "march_homing_exit"
local st = {
homingSteps = 0,
homingIdleSteps = 0,
worldSwitches = 0,
waitTicks = 0,
exitSteps = 0,
exitIdleSteps = 0,
outcome = "unknown",
march = {
dispatched = 0,
searched = false,
staminaCansUsed = 0,
},
}
local function resetSoloState()
st.homingSteps = 0
st.homingIdleSteps = 0
st.worldSwitches = 0
st.waitTicks = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.outcome = "unknown"
st.march.dispatched = 0
st.march.searched = false
st.march.staminaCansUsed = 0
end
rt.state(sHoming, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
st.homingSteps = 0
st.homingIdleSteps = 0
st.worldSwitches = 0
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("march_pre_homing_city", { phase = "phase0" })
end
r.trace("march_homing_ready", {})
return sEnter
end
st.homingSteps = st.homingSteps + 1
if st.homingSteps > maxPreHomingSteps then
r.trace("march_homing_failed", { steps = st.homingSteps })
r.fail("HOMING_FAILED")
return
end
local _, exitTag = M.exitToCity(r, anchors, nav, tracker, { delayMs = delay })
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
if M.isWildernessLocked(r, anchors, tracker) then
st.outcome = "wilderness_locked"
st.exitSteps = 0
return sExit
end
if M.isMarchQueueFull(r, anchors, tracker) then
st.outcome = "march_queue_full"
return sAct
end
if select(1, M.isMarchSpendHazard(r, anchors, opts)) then
return sAct
end
if M.isMarchDeployScreen(r, anchors) then
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("march_deploy_entered", {})
end
return sAct
end
if nav.isInCity(r, anchors) then
if st.worldSwitches >= 2 then
st.outcome = "wilderness_locked"
r.trace("march_wilderness_locked", { reason = "world_switch_cap" })
st.exitSteps = 0
return sExit
end
if anchors.hud_world_btn
and r.tapAnchor("hud_world_btn", { quiet = true, afterMs = delay + 950 }) then
st.worldSwitches = st.worldSwitches + 1
st.waitTicks = 0
tracker.inWildernessEntry = true
tracker.lastWorldSwitchTs = os.time()
r.resetStagnation()
r.trace("march_enter_world_map", { attempt = st.worldSwitches })
return
end
st.outcome = "wilderness_locked"
st.exitSteps = 0
return sExit
end
local navStatus = M.stepRallyJoinOrSearch(r, anchors, nav, tracker, st.march, {
delayMs = delay,
rallyJoinAnchor = opts.rallyJoinAnchor,
})
if navStatus == "on_deploy" or navStatus == "march_queue_full" or navStatus == "hazard_blocked" then
st.waitTicks = 0
return sAct
elseif navStatus == "wilderness_locked" then
st.outcome = "wilderness_locked"
st.exitSteps = 0
return sExit
elseif navStatus == "node_tapped" or navStatus == "rally_tapped" then
st.waitTicks = 0
return sAct
elseif navStatus == "search_submitted" or navStatus == "search_opened" then
st.waitTicks = 0
return
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 5 then
st.outcome = "march_no_target"
r.trace("march_no_target", { reason = "enter_wait_timeout" })
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepMarchDeploy(r, anchors, nav, tracker, st.march, {
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "march_solo",
})
if status == "dry_commit" or status == "dispatched" or status == "march_queue_full"
or status == "wilderness_locked" or status == "hazard_blocked" then
st.outcome = status
r.trace("march_solo_act_finish", { outcome = status, detail = detail, dispatched = st.march.dispatched })
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "march_no_target"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
local finalOutcome = st.outcome
local dispatchedCount = st.march.dispatched
tracker.inWildernessEntry = false
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("march_post_homing_city", { outcome = finalOutcome, dispatched = dispatchedCount })
end
r.trace("march_solo_done", { outcome = finalOutcome, dispatched = dispatchedCount })
resetSoloState()
r.succeed("march_solo_complete")
return
end
st.exitSteps = st.exitSteps + 1
if st.exitSteps > maxPostHomingSteps then
tracker.inWildernessEntry = false
r.trace("march_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
resetSoloState()
r.fail("POST_HOMING_FAILED")
return
end
local _, exitTag = M.exitToCity(r, anchors, nav, tracker, { delayMs = delay })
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
end
package.loaded["whiteout.mod_gather"] = nil
package.preload["whiteout.mod_gather"] = function(...)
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
function M.isAutoHuntAvailable(r, anchors)
return (anchors and anchors.btn_world_auto_hunt_entry
and r.exists("btn_world_auto_hunt_entry", { quiet = true })) == true
end
function M.registerWorldGatherFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "world_gather"
local nextState = opts.nextState
local summary = opts.summary
local onEmptyVisit = opts.onEmptyVisit
local onQueueFull = opts.onQueueFull
local maxMarches = tonumber(opts.maxMarches) or 4
local searchMode = opts.searchMode or "resource"
local delay = (tracker and tracker.actionDelayMs) or 650
local sEnter = prefix .. "_enter"
local sSearch = prefix .. "_search"
local sAct = prefix .. "_act"
local sExit = prefix .. "_exit"
local st = {
enterTicks = 0,
worldNoBtnTicks = 0,
worldSwitches = 0,
worldTapWaitTicks = 0,
magnifierFallbackTapped = false,
swipedTabs = false,
swipeTries = 0,
tabOccludedTicks = 0,
resourceSelected = false,
selectedTab = nil,
selectedPrioritized = false,
beastSelected = false,
searched = false,
searchTicks = 0,
gatherTapped = false,
actTicks = 0,
dispatchedInVisit = 0,
exitTicks = 0,
exitLoops = 0,
cityReturnSettleTicks = 0,
dismissTries = 0,
exitReason = nil,
}
local function resetPerMarch()
st.swipedTabs = false
st.swipeTries = 0
st.tabOccludedTicks = 0
st.resourceSelected = false
st.selectedTab = nil
st.selectedPrioritized = false
st.beastSelected = false
st.searched = false
st.searchTicks = 0
st.gatherTapped = false
st.actTicks = 0
st.enterTicks = 0
st.worldNoBtnTicks = 0
st.worldTapWaitTicks = 0
st.magnifierFallbackTapped = false
end
local function resetFlow()
resetPerMarch()
st.worldSwitches = 0
st.dispatchedInVisit = 0
st.exitTicks = 0
st.exitLoops = 0
st.cityReturnSettleTicks = 0
st.dismissTries = 0
st.exitReason = nil
tracker.inWildernessEntry = false
tracker.wildernessModalJustClosed = false
end
local function finishFlow(r, reason)
local isWildernessLocked = reason == "wilderness_locked"
or st.exitReason == "wilderness_locked"
or sharedMarch.isWildernessLocked(r, anchors, tracker)
local finalReason = (st.dispatchedInVisit == 0 and isWildernessLocked and "wilderness_locked")
or st.exitReason
or reason
or "complete"
local isLegitBusy = isWildernessLocked or finalReason == "queue_full" or finalReason == "queue_busy"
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
if nav.isInCity(r, anchors) then
return finishFlow(r, "wilderness_locked")
end
st.exitTicks = 0
return sExit
end
if st.dispatchedInVisit >= maxMarches then
st.exitTicks = 0
return sExit
end
if (anchors.btn_world_gather_blue and r.exists("btn_world_gather_blue", { quiet = true }))
or (anchors.btn_world_beast_attack_orange and r.exists("btn_world_beast_attack_orange", { quiet = true }))
or sharedMarch.isMarchDeployScreen(r, anchors) then
tracker.inWildernessEntry = false
tracker.lastWorldSwitchTs = nil
st.actTicks = 0
return sAct
end
if (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))
or (anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true })) then
tracker.inWildernessEntry = false
tracker.lastWorldSwitchTs = nil
st.searchTicks = 0
return sSearch
end
for _, magAnchor in ipairs({ "world_btn_search_magnifier", "world_btn_search_magnifier_day" }) do
if anchors[magAnchor]
and r.tapAnchor(magAnchor, { quiet = true, afterMs = delay + 750 }) then
tracker.inWildernessEntry = false
tracker.lastWorldSwitchTs = nil
st.enterTicks = 0
st.searchTicks = 0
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
st.enterTicks = 0
r.trace("world_gather_switch_world", { attempt = st.worldSwitches })
return
end
tracker.inWildernessEntry = false
st.exitTicks = 0
return sExit
end
st.enterTicks = st.enterTicks + 1
if sharedMarch.isOnWorldMap(r, anchors) then
tracker.inWildernessEntry = false
tracker.lastWorldSwitchTs = nil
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
if nav.tryBackOrClose(r, tracker, { anchors = anchors, inWorldEntry = st.worldSwitches >= 1 }) then
if tracker.wildernessModalJustClosed or tracker.wildernessLocked then
tracker.wildernessModalJustClosed = false
tracker.inWildernessEntry = false
st.exitReason = "wilderness_locked"
st.exitTicks = 0
return sExit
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
r.heartbeat("world_gather_world_transition")
end
r.sleep(450)
end
end)
rt.state(sSearch, function(r)
if (anchors.btn_world_gather_blue and r.exists("btn_world_gather_blue", { quiet = true }))
or (anchors.btn_world_beast_attack_orange and r.exists("btn_world_beast_attack_orange", { quiet = true })) then
st.actTicks = 0
return sAct
end
local searchBtn = (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }) and "btn_world_search_blue")
or (anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true }) and "world_search_drawer_search")
or nil
if searchBtn then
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
local savedShortageRes = nav.persistGet(r, "last_shortage_resource")
local savedShortageTs = tonumber(nav.persistGet(r, "last_shortage_ts"))
local persistedShortage = (type(savedShortageRes) == "string"
and type(savedShortageTs) == "number"
and (os.time() - savedShortageTs) <= 1800) and savedShortageRes or nil
local shortageRes = tracker.lastShortageResource or persistedShortage
local preferredTab = nil
if st.dispatchedInVisit == 0 and type(shortageRes) == "string" then
preferredTab = SHORTAGE_TAB_MAP[shortageRes]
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
st.searchTicks = 0
r.trace("world_gather_select_resource", {
tab = tabKey,
prioritized = st.selectedPrioritized,
rotation = curRot,
})
return
end
end
st.resourceSelected = true
end
end
if not st.searched
and r.tapAnchor(searchBtn, { quiet = true, afterMs = delay + 1250 }) then
st.searched = true
st.actTicks = 0
r.trace("world_gather_search_submit", { marchIndex = st.dispatchedInVisit + 1, mode = searchMode })
return sAct
end
end
st.searchTicks = st.searchTicks + 1
if st.searchTicks >= 6 then
st.exitTicks = 0
return sExit
end
r.sleep(450)
end)
rt.state(sAct, function(r)
local wSnap = sharedQueue.readWildernessSnapshot(r, anchors)
if wSnap.marchQueueFull then
tracker.marchQueueFull = true
end
local marchState = { dispatched = st.dispatchedInVisit }
local mStatus, mDetail = sharedMarch.stepMarchDeploy(r, anchors, nav, tracker, marchState, {
commit = true,
delayMs = delay,
queueFullCooldownSec = 180,
labelPrefix = "world_gather",
})
if mStatus == "march_queue_full" then
st.exitReason = "queue_full"
if type(onQueueFull) == "function" then
onQueueFull(r, 180, "queue_full")
end
r.trace("world_gather_queue_full_dismissed", { dispatched = st.dispatchedInVisit, cooldownSec = 180 })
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
elseif mStatus == "dry_commit" then
st.exitTicks = 0
return sExit
elseif mStatus == "dispatched" then
local nextRot = (tonumber(nav.persistGet(r, "gather_rotation")) or tonumber(tracker.gatherRotation) or 0) + 1
tracker.gatherRotation = nextRot
nav.persistSet(r, "gather_rotation", nextRot)
if st.selectedPrioritized then
tracker.lastShortageResource = nil
nav.persistDelete(r, "last_shortage_resource")
nav.persistDelete(r, "last_shortage_ts")
end
st.dispatchedInVisit = st.dispatchedInVisit + 1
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
if st.dispatchedInVisit < maxMarches then
resetPerMarch()
return sEnter
end
st.exitTicks = 0
return sExit
end
if not st.gatherTapped then
for _, cardAnchor in ipairs({ "btn_world_gather_blue", "btn_world_beast_attack_orange", "world_beast_card_cta" }) do
if anchors[cardAnchor] then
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
st.actTicks = st.actTicks + 1
if st.gatherTapped and st.actTicks >= 2 then
local fullSec = 180
nav.persistSet(r, "march_queue_full_until_ts", os.time() + fullSec)
st.exitReason = "queue_busy"
if type(onQueueFull) == "function" then
onQueueFull(r, fullSec, "queue_busy")
end
r.trace("world_gather_queue_busy", { dispatched = st.dispatchedInVisit, cooldownSec = fullSec })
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
if nav.isInCity(r, anchors) then
return finishFlow(r, st.exitReason or "world_gather_complete")
end
st.exitLoops = st.exitLoops + 1
if st.exitLoops >= 18 then
return finishFlow(r, st.exitReason or "world_gather_exit_cap")
end
if st.dismissTries < 2
and not (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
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
if nav.tryBackOrClose(r, tracker, { anchors = anchors, inWorldEntry = st.worldSwitches >= 1 }) then
if tracker.wildernessModalJustClosed or tracker.wildernessLocked then
tracker.wildernessModalJustClosed = false
st.exitReason = "wilderness_locked"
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
st.searched = false
st.waitTicks = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.outcome = "unknown"
st.march.dispatched = 0
st.march.searched = false
end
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
if not st.tabSelected and ((anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))
or (anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true }))) then
for _, tk in ipairs({ "world_search_tab_coal", "world_search_tab_wood", "world_search_tab_meat", "world_search_tab_iron", "world_search_tab_beast" }) do
if anchors[tk] and r.tapAnchor(tk, { quiet = true, afterMs = delay + 500 }) then
st.tabSelected = true
st.waitTicks = 0
r.resetStagnation()
r.trace("gather_solo_select_tab", { tab = tk })
return
end
end
st.tabSelected = true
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
rt.state(sAct, function(r)
local status, detail = sharedMarch.stepMarchDeploy(r, anchors, nav, tracker, st.march, {
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "gather_solo",
})
if status == "dry_commit" or status == "dispatched" or status == "march_queue_full"
or status == "wilderness_locked" or status == "hazard_blocked" then
st.outcome = status
r.trace("gather_solo_act_finish", { outcome = status, detail = detail, dispatched = st.march.dispatched })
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
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
local finalOutcome = st.outcome
local dispatchedCount = st.march.dispatched
tracker.inWildernessEntry = false
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("gather_post_homing_city", { outcome = finalOutcome, dispatched = dispatchedCount })
end
r.trace("gather_solo_done", { outcome = finalOutcome, dispatched = dispatchedCount })
resetSoloState()
r.succeed("gather_solo_complete")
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
end
package.loaded["whiteout.mod_city_ops"] = nil
package.preload["whiteout.mod_city_ops"] = function(...)
local nav = require("whiteout.common_nav")
local sharedAccel = require("whiteout.shared_accel")
local sharedQueue = require("whiteout.shared_queue")
local modGather = require("whiteout.mod_gather")
local M = {}
function M.tryCityUpgradeStep(r, tracker, anchors, summary, opts)
local delay = tracker.actionDelayMs
local skipTrain = type(opts) == "table" and opts.skipTrain == true
tracker.lastCityOpsAction = nil
if anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }) then
if tracker._pendingUpgradeConfirm then
tracker._pendingUpgradeConfirm = false
if summary and (summary.cityUpgradesStarted or 0) > 0 then
summary.cityUpgradesStarted = summary.cityUpgradesStarted - 1
end
end
local detectedShortage = nil
if anchors.get_more_res_iron and r.exists("get_more_res_iron", { quiet = true }) then
detectedShortage = "iron"
elseif anchors.get_more_res_coal and r.exists("get_more_res_coal", { quiet = true }) then
detectedShortage = "coal"
end
if detectedShortage then
local changed = tracker.lastShortageResource ~= detectedShortage
or nav.persistGet(r, "last_shortage_resource") ~= detectedShortage
tracker.lastShortageResource = detectedShortage
nav.persistSet(r, "last_shortage_resource", detectedShortage)
nav.persistSet(r, "last_shortage_ts", os.time())
if changed then
r.trace("shortage_resource_detected", { resource = detectedShortage, source = "city_ops" })
end
end
local getMoreUses = tracker.getMoreUsesInVisit or 0
local batchUses = tracker.getMoreBatchUsesInVisit or 0
local hasYellowDiamondOverlay = anchors.btn_diamond_instant_yellow
and r.exists("btn_diamond_instant_yellow", { quiet = true })
if not hasYellowDiamondOverlay and batchUses < 4 then
for _, batchSpec in ipairs({
{ anchor = "btn_get_more_batch_green_large", tier = "large" },
{ anchor = "btn_get_more_batch_green", tier = "all" },
}) do
if anchors[batchSpec.anchor] then
local bx, by, bm = r.find(batchSpec.anchor, { quiet = true })
if bx and not (tracker.isSameSpot(batchSpec.anchor, bx, by) and tracker.streak >= 2) then
tracker.tapMatch(r, anchors, batchSpec.anchor, bx, by, bm, delay + 150)
r.resetStagnation()
tracker.getMoreBatchUsesInVisit = batchUses + 1
if summary then
summary.bagItemsUsed = (summary.bagItemsUsed or 0) + 1
end
r.trace("shortage_batch_refill", {
source = "city_ops",
anchor = batchSpec.anchor,
tier = batchSpec.tier,
batchUses = tracker.getMoreBatchUsesInVisit,
count = summary and summary.bagItemsUsed or 1,
})
tracker.lastCityOpsAction = "progress"
return true
end
end
end
end
if not hasYellowDiamondOverlay and getMoreUses < 6 and anchors.btn_get_more_use_green_large
and r.tapAnchor("btn_get_more_use_green_large", { quiet = true, afterMs = math.min(delay, 480) }) then
r.resetStagnation()
tracker.getMoreUsesInVisit = getMoreUses + 1
if summary then
summary.bagItemsUsed = (summary.bagItemsUsed or 0) + 1
end
r.trace("city_ops_get_more_use_green", { tier = "large", count = summary and summary.bagItemsUsed or 1 })
tracker.lastCityOpsAction = "progress"
return true
end
if not hasYellowDiamondOverlay and getMoreUses < 2 and anchors.btn_get_more_use_green
and r.tapAnchor("btn_get_more_use_green", { quiet = true, afterMs = math.min(delay, 480) }) then
r.resetStagnation()
tracker.getMoreUsesInVisit = getMoreUses + 1
if summary then
summary.bagItemsUsed = (summary.bagItemsUsed or 0) + 1
end
r.trace("city_ops_get_more_use_green", { tier = "small", count = summary and summary.bagItemsUsed or 1 })
tracker.lastCityOpsAction = "progress"
return true
end
if anchors.modal_get_more_close_x
and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delay + 300 }) then
r.trace("city_ops_get_more_close_empty", { usedInVisit = getMoreUses, batchUsesInVisit = batchUses })
tracker.getMoreUsesInVisit = 0
tracker.getMoreBatchUsesInVisit = 0
tracker.getMoreExhausted = true
tracker.needResourceRefill = true
tracker.resetStreak()
tracker.lastCityOpsAction = "get_more_close_empty"
return true
end
else
tracker._pendingUpgradeConfirm = false
tracker.getMoreUsesInVisit = 0
tracker.getMoreBatchUsesInVisit = 0
end
local isBarracksBusy = anchors.barracks_training_progress_bar
and r.exists("barracks_training_progress_bar", { quiet = true })
if isBarracksBusy or (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true })) then
if not isBarracksBusy and anchors.btn_troop_train_blue then
local px, py, m = r.find("btn_troop_train_blue", { quiet = true })
if px and not (tracker.isSameSpot("btn_troop_train_blue", px, py) and tracker.streak >= 2) then
tracker.tapMatch(r, anchors, "btn_troop_train_blue", px, py, m, delay + 550)
if summary then
summary.troopsTrained = (summary.troopsTrained or 0) + 1
end
r.trace("city_ops_troop_train", { count = summary and summary.troopsTrained or 1 })
tracker.lastCityOpsAction = "progress"
return true
end
end
if nav.tryTapSubscreenTutorialHand(r, tracker, anchors) then
tracker.lastCityOpsAction = "tutorial_hand"
return true
end
if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 350 }) then
tracker.troopTrainingBusy = true
r.trace("city_ops_barracks_busy_exit", { trainingBar = isBarracksBusy == true })
tracker.resetStreak()
tracker.lastCityOpsAction = "barracks_busy_exit"
return true
end
end
if anchors.modal_arena_list_header and r.exists("modal_arena_list_header", { quiet = true }) then
tracker.arenaCombatWait = 0
tracker.arenaQuickDeployed = false
local battles = (summary and summary.arenaBattles) or 0
if battles < 2 and (anchors.btn_arena_fight_swords or anchors.btn_arena_fight_swords_row4) then
local swordName = "btn_arena_fight_swords"
local px, py, m = nil, nil, nil
if anchors.btn_arena_fight_swords then
px, py, m = r.find("btn_arena_fight_swords", { quiet = true })
end
if not px and anchors.btn_arena_fight_swords_row4 then
swordName = "btn_arena_fight_swords_row4"
px, py, m = r.find("btn_arena_fight_swords_row4", { quiet = true })
end
if px and not (tracker.isSameSpot(swordName, px, py) and tracker.streak >= 2) then
tracker.inArenaFlow = true
tracker.tapMatch(r, anchors, swordName, px, py, m, delay + 750)
r.trace("city_ops_arena_pick_opponent", { battle = battles + 1, anchor = swordName })
return true
end
end
if anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 300 }) then
tracker.inArenaFlow = false
r.trace("city_ops_arena_list_close", { battles = battles })
tracker.resetStreak()
return true
end
end
if anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }) then
tracker.arenaCombatWait = 0
if not tracker.arenaQuickDeployed and anchors.btn_explore_quick_deploy
and r.tapAnchor("btn_explore_quick_deploy", { quiet = true, afterMs = delay + 450 }) then
tracker.arenaQuickDeployed = true
tracker.resetStreak()
r.trace("city_ops_arena_quick_deploy", {})
return true
end
local px, py, m = r.find("btn_explore_fight_start", { quiet = true })
if px and not (tracker.isSameSpot("btn_explore_fight_start", px, py) and tracker.streak >= 2) then
tracker.arenaQuickDeployed = false
tracker.arenaCombatWait = 20
tracker.tapMatch(r, anchors, "btn_explore_fight_start", px, py, m, delay + 1800)
if summary then
summary.arenaBattles = (summary.arenaBattles or 0) + 1
end
r.trace("city_ops_arena_fight_start", { count = summary and summary.arenaBattles or 1 })
return true
end
end
if nav.isArenaScreen(r, anchors) then
tracker.arenaCombatWait = 0
tracker.arenaQuickDeployed = false
local battles = (summary and summary.arenaBattles) or 0
if battles < 2 and anchors.btn_arena_challenge_blue then
local px, py, m = r.find("btn_arena_challenge_blue", { quiet = true })
if px and not (tracker.isSameSpot("btn_arena_challenge_blue", px, py) and tracker.streak >= 2) then
tracker.inArenaFlow = true
tracker.tapMatch(r, anchors, "btn_arena_challenge_blue", px, py, m, delay + 650)
r.trace("city_ops_arena_challenge_open", { battle = battles + 1 })
return true
end
end
if nav.tryTapSubscreenTutorialHand(r, tracker, anchors) then
return true
end
if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 450 }) then
tracker.inArenaFlow = false
r.trace("city_ops_arena_exit", { battles = battles })
tracker.resetStreak()
return true
end
end
if (tracker.arenaCombatWait or 0) > 0 then
if nav.isInCity(r, anchors) then
tracker.arenaCombatWait = 0
tracker.inArenaFlow = false
else
tracker.arenaCombatWait = tracker.arenaCombatWait - 1
r.heartbeat("arena_combat_wait")
r.sleep(1500)
return true
end
end
local isAccelOpen, accelKind = sharedAccel.isAccelModalOpen(r, anchors)
local isEmptySpeedupPrompt = (accelKind == "empty_prompt")
if isAccelOpen then
if tracker._pendingUpgradeConfirm then
tracker._pendingUpgradeConfirm = false
if summary and (summary.cityUpgradesStarted or 0) > 0 then
summary.cityUpgradesStarted = summary.cityUpgradesStarted - 1
end
end
local accelStatus = "overflow_abort"
if (tracker.speedupOverflowDismisses or 0) >= 1 then
tracker.speedupOverflowDismisses = 0
else
local accelState = { uses = 0 }
accelStatus = sharedAccel.stepAccelerate(r, anchors, nav, tracker, accelState, {
summary = summary,
commit = true,
maxUses = 1,
sameSpotStreakCap = 12,
delayMs = delay,
afterUseMs = math.min(delay, 420),
labelPrefix = "city_ops_speedup",
})
end
if accelStatus == "used" then
r.trace("city_ops_speedup_item_use", { count = summary and summary.speedupsUsed or 1 })
tracker.lastCityOpsAction = "progress"
return true
elseif accelStatus == "dry_commit" then
tracker.lastCityOpsAction = "progress"
return true
end
tracker.speedupsExhausted = true
tracker.speedupClosedEmpty = true
if isEmptySpeedupPrompt then
tracker.troopTrainingBusy = true
end
if (anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 300 }))
or (isEmptySpeedupPrompt and r.tapAnchor("modal_speedup_empty_prompt", { quiet = true, afterMs = delay + 300 })) then
r.trace("city_ops_speedup_close_empty", { emptyPrompt = isEmptySpeedupPrompt == true, status = accelStatus })
tracker.inSpeedupModal = false
tracker.resetStreak()
tracker.lastCityOpsAction = "speedup_close_empty"
return true
end
end
local inCityHud = anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true })
if inCityHud then
tracker.worldSearchTapCount = 0
tracker.worldSearchStuck = false
tracker.worldBeastStepDowns = 0
tracker.worldBeastSteppedDown = false
tracker.troopTrainingBusy = false
else
local hasSearchDrawer = (anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true }))
or (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))
if anchors.btn_world_beast_attack_orange then
local px, py, m = r.find("btn_world_beast_attack_orange", { quiet = true })
if px and not (tracker.isSameSpot("btn_world_beast_attack_orange", px, py) and tracker.streak >= 2) then
tracker.worldSearchTapCount = 0
tracker.worldSearchStuck = false
tracker.worldBeastStepDowns = 0
tracker.worldBeastSteppedDown = false
tracker.tapMatch(r, anchors, "btn_world_beast_attack_orange", px, py, m, delay + 750)
r.trace("city_ops_world_beast_attack", {})
return true
end
end
if not hasSearchDrawer and anchors.world_beast_card_cta then
local px, py, m = r.find("world_beast_card_cta", { quiet = true })
if px and not (tracker.isSameSpot("world_beast_card_cta", px, py) and tracker.streak >= 2) then
tracker.worldSearchTapCount = 0
tracker.worldSearchStuck = false
tracker.worldBeastStepDowns = 0
tracker.worldBeastSteppedDown = false
tracker.tapMatch(r, anchors, "world_beast_card_cta", px, py, m, delay + 750)
r.trace("city_ops_world_beast_cta", {})
return true
end
end
local searchKey, spx, spy, sm = nil, nil, nil, nil
for _, cand in ipairs({ "world_search_drawer_search", "btn_world_search_blue" }) do
if anchors[cand] then
local fx, fy, fm = r.find(cand, { quiet = true })
if fx then
searchKey, spx, spy, sm = cand, fx, fy, fm
break
end
end
end
if searchKey then
local taps = tracker.worldSearchTapCount or 0
local stepDowns = tracker.worldBeastStepDowns or 0
if taps >= 1 and not tracker.worldBeastSteppedDown and stepDowns < 3
and anchors.btn_world_search_level_minus
and r.tapAnchor("btn_world_search_level_minus", { quiet = true, afterMs = delay + 350 }) then
tracker.worldBeastStepDowns = stepDowns + 1
tracker.worldBeastSteppedDown = true
r.resetStagnation()
r.trace("world_beast_level_step_down", { step = tracker.worldBeastStepDowns, searchAttempt = taps })
return true
end
if (taps < 1 or tracker.worldBeastSteppedDown)
and taps < 5
and not (tracker.isSameSpot(searchKey, spx, spy) and tracker.streak >= 3) then
tracker.worldSearchTapCount = taps + 1
tracker.worldBeastSteppedDown = false
tracker.tapMatch(r, anchors, searchKey, spx, spy, sm, delay + 750)
r.trace("city_ops_world_search", { anchor = searchKey, attempt = tracker.worldSearchTapCount, stepDowns = tracker.worldBeastStepDowns or 0 })
return true
end
tracker.worldSearchStuck = true
end
end
if not tracker.getMoreExhausted and anchors.btn_upgrade_bottom_right_blue then
local px, py, m = r.find("btn_upgrade_bottom_right_blue", { quiet = true })
if px and not (tracker.isSameSpot("btn_upgrade_bottom_right_blue", px, py) and tracker.streak >= 2) then
tracker.tapMatch(r, anchors, "btn_upgrade_bottom_right_blue", px, py, m, delay + 750)
tracker._pendingUpgradeConfirm = true
if summary then
summary.cityUpgradesStarted = (summary.cityUpgradesStarted or 0) + 1
end
r.trace("city_ops_furnace_or_building_upgrade", { count = summary and summary.cityUpgradesStarted or 1 })
tracker.lastCityOpsAction = "progress"
return true
end
end
local onHeroOrBarracksSplit = (anchors.btn_hero_recruit_entry and r.exists("btn_hero_recruit_entry", { quiet = true }))
or (anchors.btn_hero_recruit_entry_right and r.exists("btn_hero_recruit_entry_right", { quiet = true }))
or (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
or (anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
or (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
or (anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }))
or (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
local hasActiveConstructionMarker = (anchors.icon_upgrade_cancel_red and r.exists("icon_upgrade_cancel_red", { quiet = true }))
or (anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
or (anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }))
local hasSplitSubscreenBack = anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true })
if not tracker.getMoreExhausted and not inCityHud and not hasSplitSubscreenBack
and not onHeroOrBarracksSplit and not hasActiveConstructionMarker
and anchors.btn_furnace_speedup_left_half then
local px, py, m = r.find("btn_furnace_speedup_left_half", { quiet = true })
if px and not (tracker.isSameSpot("btn_furnace_speedup_left_half", px, py) and tracker.streak >= 2) then
tracker.tapMatch(r, anchors, "btn_furnace_speedup_left_half", px, py, m, delay + 750)
tracker._pendingUpgradeConfirm = true
if summary then
summary.cityUpgradesStarted = (summary.cityUpgradesStarted or 0) + 1
end
r.trace("city_ops_furnace_or_building_upgrade", {
count = summary and summary.cityUpgradesStarted or 1,
anchor = "btn_furnace_speedup_left_half_720p",
})
tracker.lastCityOpsAction = "progress"
return true
end
end
local onBarracksOrTrainingInProgress = tracker.troopTrainingBusy == true
or (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
or (anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }))
or (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
or (anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
or (anchors.icon_upgrade_cancel_red and r.exists("icon_upgrade_cancel_red", { quiet = true }))
if not inCityHud and not onBarracksOrTrainingInProgress
and anchors.btn_world_march_deploy_blue and anchors.btn_top_left_back_arrow
and r.exists("btn_top_left_back_arrow", { quiet = true }) then
local px, py, m = r.find("btn_world_march_deploy_blue", { quiet = true })
if px and not (tracker.isSameSpot("btn_world_march_deploy_blue", px, py) and tracker.streak >= 2) then
tracker.tapMatch(r, anchors, "btn_world_march_deploy_blue", px, py, m, delay + 950)
if summary then
summary.worldMarchesSent = (summary.worldMarchesSent or 0) + 1
end
r.trace("city_ops_world_march_deploy", { count = summary and summary.worldMarchesSent or 1 })
tracker.lastCityOpsAction = "progress"
return true
end
end
local onResearchStartModal = anchors.btn_research_start_blue
and r.exists("btn_research_start_blue", { quiet = true })
if not tracker.getMoreExhausted and not onResearchStartModal and anchors.btn_modal_upgrade_blue then
local px, py, m = r.find("btn_modal_upgrade_blue", { quiet = true })
if px and not (tracker.isSameSpot("btn_modal_upgrade_blue", px, py) and tracker.streak >= 2) then
tracker.tapMatch(r, anchors, "btn_modal_upgrade_blue", px, py, m, delay + 650)
tracker._pendingUpgradeConfirm = true
if summary then
summary.cityUpgradesStarted = (summary.cityUpgradesStarted or 0) + 1
end
r.trace("city_ops_building_upgrade", { count = summary and summary.cityUpgradesStarted or 1 })
tracker.lastCityOpsAction = "progress"
return true
end
end
for _, prereqAnchor in ipairs({ "btn_prereq_goto_blue", "btn_prereq_goto_blue_720p" }) do
if anchors[prereqAnchor] then
local px, py, m = r.find(prereqAnchor, { quiet = true })
if px and not (tracker.isSameSpot(prereqAnchor, px, py) and tracker.streak >= 3) then
tracker.cameraCenteredOnFurnace = false
tracker.cameraCenteredOnBuilding = true
tracker.tapMatch(r, anchors, prereqAnchor, px, py, m, delay + 650)
r.trace("city_ops_prereq_goto", { anchor = prereqAnchor })
tracker.lastCityOpsAction = "progress"
return true
end
end
end
local inFurnitureDrawer = (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
local furnaceSheetSettling = tonumber(tracker._furnaceSheetSettleRound) ~= nil
and (tracker.totalRounds or 0) <= (tonumber(tracker._furnaceSheetSettleRound) + 1)
if not inFurnitureDrawer and not furnaceSheetSettling and anchors.btn_furnace_drawer_upgrade then
local px, py, m = r.find("btn_furnace_drawer_upgrade", { quiet = true })
if px and not (tracker.isSameSpot("btn_furnace_drawer_upgrade", px, py) and tracker.streak >= 2) then
tracker.cameraCenteredOnFurnace = true
tracker.cameraCenteredOnBuilding = false
tracker._furnaceSheetSettleRound = tracker.totalRounds or 0
tracker.tapMatch(r, anchors, "btn_furnace_drawer_upgrade", px, py, m, delay + 1150)
r.trace("city_ops_furnace_upgrade_open", {})
tracker.lastCityOpsAction = "furnace_upgrade_open"
return true
end
end
local hasTopBackArrow = anchors.btn_top_left_back_arrow
and r.exists("btn_top_left_back_arrow", { quiet = true })
if not hasTopBackArrow then
if anchors.btn_building_radial_upgrade then
local px, py, m = r.find("btn_building_radial_upgrade", { quiet = true })
if px and not (tracker.isSameSpot("btn_building_radial_upgrade", px, py) and tracker.streak >= 2) then
tracker.tapMatch(r, anchors, "btn_building_radial_upgrade", px, py, m, delay + 550)
r.trace("city_ops_radial_upgrade", {})
tracker.lastCityOpsAction = "radial_upgrade"
return true
end
end
local isBarracksTrainingRadial = skipTrain and not inCityHud and anchors.btn_building_radial_train
and r.exists("btn_building_radial_train", { quiet = true })
if not isBarracksTrainingRadial and not tracker.speedupsExhausted and anchors.btn_building_radial_speedup then
local px, py, m = r.find("btn_building_radial_speedup", { quiet = true })
if px and not (tracker.isSameSpot("btn_building_radial_speedup", px, py) and tracker.streak >= 2) then
tracker.inSpeedupModal = true
tracker.radialSpeedupJustTapped = true
tracker.tapMatch(r, anchors, "btn_building_radial_speedup", px, py, m, delay + 550)
r.trace("city_ops_radial_speedup", {})
tracker.lastCityOpsAction = "radial_speedup"
return true
end
end
if not skipTrain and not inCityHud and anchors.btn_building_radial_train then
local px, py, m = r.find("btn_building_radial_train", { quiet = true })
if px and not (tracker.isSameSpot("btn_building_radial_train", px, py) and tracker.streak >= 2) then
tracker.tapMatch(r, anchors, "btn_building_radial_train", px, py, m, delay + 600)
r.trace("city_ops_radial_train", {})
tracker.lastCityOpsAction = "radial_train"
return true
end
end
end
return false
end
function M.registerBarracksFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "barracks"
local nextState = opts.nextState
local summary = opts.summary
local delay = tracker.actionDelayMs
local sAct = prefix .. "_act"
local sExit = prefix .. "_exit"
local st = { ticks = 0, exitTicks = 0 }
local function done(r)
st.ticks = 0
st.exitTicks = 0
tracker.resetStreak()
if nextState then return nextState end
r.succeed("barracks_complete")
end
rt.state(sAct, function(r)
if nav.isConstructionSheet(r, anchors) then
st.exitTicks = 0
return sExit
end
if anchors.barracks_training_progress_bar
and r.exists("barracks_training_progress_bar", { quiet = true }) then
r.trace("barracks_already_training", { source = "training_progress_bar" })
st.exitTicks = 0
return sExit
end
if anchors.btn_troop_train_blue and r.tapAnchor("btn_troop_train_blue", { quiet = true, afterMs = delay + 600 }) then
if summary then
summary.troopsTrained = (summary.troopsTrained or 0) + 1
end
r.trace("barracks_train_started", { count = summary and summary.troopsTrained or 1 })
st.exitTicks = 0
return sExit
end
local hasTopBackArrow = anchors.btn_top_left_back_arrow
and r.exists("btn_top_left_back_arrow", { quiet = true })
local onCityHud = nav.isOnCityOrWorldHud(r, anchors)
if not hasTopBackArrow and not onCityHud and anchors.btn_building_radial_train
and r.tapAnchor("btn_building_radial_train", { quiet = true, afterMs = delay + 650 }) then
st.ticks = 0
return
end
if anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }) then
r.trace("barracks_already_training", {})
st.exitTicks = 0
return sExit
end
if nav.tryTapSubscreenTutorialHand(r, tracker, anchors) then
st.ticks = 0
return
end
st.ticks = st.ticks + 1
if st.ticks >= 4 then
st.exitTicks = 0
return sExit
end
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return done(r)
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
st.exitTicks = 0
return
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks >= 6 then
return done(r)
end
end)
return sAct
end
function M.registerBagFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "bag"
local nextState = opts.nextState
local summary = opts.summary
local onEmptyVisit = opts.onEmptyVisit
local maxUses = tonumber(opts.maxUses) or 8
local delay = tracker.actionDelayMs
local sEnter = prefix .. "_enter"
local sAct = prefix .. "_act"
local sExit = prefix .. "_exit"
local st = {
enterMisses = 0,
used = 0,
refillUsed = 0,
exitTicks = 0,
refillMode = false,
selectedResource = false,
maxTapped = false,
checkedOtherTab = false,
crateStep = 1,
idleTicks = 0,
markerMissTicks = 0,
}
local CRATE_ANCHORS = {
"bag_item_res_chest_10k",
"bag_item_res_chest_10k",
"bag_item_coal_10k",
"bag_item_iron_10k",
"bag_item_coal_1k",
"bag_item_iron_1k",
"bag_item_coal_100",
"bag_item_iron_100",
"bag_item_wood_10k",
"bag_item_meat_10k",
}
local function done(r)
local wasEmpty = (st.used == 0)
if st.refillUsed > 0 then
tracker.resourcesRefilled = true
end
tracker.getMoreExhausted = false
tracker.needResourceRefill = false
if wasEmpty and type(onEmptyVisit) == "function" then
onEmptyVisit(r, "bag_empty")
end
st.enterMisses = 0
st.used = 0
st.refillUsed = 0
st.exitTicks = 0
st.refillMode = false
st.selectedResource = false
st.maxTapped = false
st.checkedOtherTab = false
st.crateStep = 1
st.idleTicks = 0
st.markerMissTicks = 0
tracker.resetStreak()
if nextState then return nextState end
r.succeed("bag_complete")
end
rt.state(sEnter, function(r)
if tracker.needResourceRefill then
st.refillMode = true
end
if nav.isBagScreen(r, anchors)
or (anchors.modal_bag_res_limit_warn and r.exists("modal_bag_res_limit_warn", { quiet = true })) then
st.enterMisses = 0
st.idleTicks = 0
st.markerMissTicks = 0
return sAct
end
if (anchors.hud_btn_bag and r.tapAnchor("hud_btn_bag", { quiet = true, afterMs = delay + 650 }))
or (anchors.signal_hud_bag_red and r.tapAnchor("signal_hud_bag_red", { quiet = true, afterMs = delay + 650 })) then
st.enterMisses = 0
st.idleTicks = 0
st.markerMissTicks = 0
return sAct
end
st.enterMisses = st.enterMisses + 1
if st.enterMisses >= 3 then
return done(r)
end
end)
rt.state(sAct, function(r)
if anchors.modal_bag_res_limit_warn and r.exists("modal_bag_res_limit_warn", { quiet = true }) then
st.markerMissTicks = 0
if anchors.btn_bag_warn_proceed_blue
and r.tapAnchor("btn_bag_warn_proceed_blue", { quiet = true, afterMs = delay + 750 }) then
r.resetStagnation()
st.idleTicks = 0
tracker.resourcesRefilled = true
r.trace("bag_res_limit_warn_confirmed", { count = st.used, refillUsed = st.refillUsed })
return
end
r.sleep(700)
return
end
if not nav.isBagScreen(r, anchors) then
st.markerMissTicks = st.markerMissTicks + 1
if st.markerMissTicks < 2 then
r.sleep(450)
return
end
st.exitTicks = 0
return sExit
end
st.markerMissTicks = 0
if st.used >= maxUses or (st.refillMode and st.refillUsed >= 6) then
st.exitTicks = 0
return sExit
end
local inlineUseAnchor = nil
if anchors.btn_bag_inline_use_blue and r.exists("btn_bag_inline_use_blue", { quiet = true }) then
inlineUseAnchor = "btn_bag_inline_use_blue"
elseif st.selectedResource and anchors.btn_bag_inline_use_right_blue
and r.exists("btn_bag_inline_use_right_blue", { quiet = true }) then
inlineUseAnchor = "btn_bag_inline_use_right_blue"
end
if inlineUseAnchor then
if (not st.refillMode) or st.selectedResource then
if st.selectedResource and not st.maxTapped and anchors.btn_bag_inline_max_blue
and r.tapAnchor("btn_bag_inline_max_blue", { quiet = true, afterMs = delay + 350 }) then
st.maxTapped = true
r.resetStagnation()
r.trace("bag_resource_max_selected", {})
return
end
if r.tapAnchor(inlineUseAnchor, { quiet = true, afterMs = delay + 800 }) then
r.resetStagnation()
st.used = st.used + 1
if st.selectedResource then
st.refillUsed = st.refillUsed + 1
tracker.resourcesRefilled = true
end
st.selectedResource = false
st.maxTapped = false
st.idleTicks = 0
tracker.speedupsExhausted = false
if summary then
summary.bagItemsUsed = (summary.bagItemsUsed or 0) + 1
end
r.trace("bag_item_used", { count = st.used, refillUsed = st.refillUsed, mode = inlineUseAnchor })
return
end
end
end
if st.refillMode and opts.allowProactiveResourceCrates == true then
while st.crateStep <= #CRATE_ANCHORS do
local key = CRATE_ANCHORS[st.crateStep]
st.crateStep = st.crateStep + 1
if anchors[key] and r.tapAnchor(key, { quiet = true, afterMs = delay + 550 }) then
st.selectedResource = true
st.maxTapped = false
st.idleTicks = 0
r.resetStagnation()
r.trace("bag_select_resource_crate", { crate = key })
return
end
end
end
if not st.checkedOtherTab and not st.refillMode
and anchors.bag_tab_other_red
and r.tapAnchor("bag_tab_other_red", { quiet = true, afterMs = delay + 550 }) then
st.checkedOtherTab = true
st.idleTicks = 0
r.resetStagnation()
r.trace("bag_switch_other_tab", {})
return
end
if not st.refillMode and anchors.btn_bag_use_blue
and r.tapAnchor("btn_bag_use_blue", { quiet = true, afterMs = delay + 550 }) then
r.resetStagnation()
st.used = st.used + 1
tracker.speedupsExhausted = false
if summary then
summary.bagItemsUsed = (summary.bagItemsUsed or 0) + 1
end
r.trace("bag_item_used", { count = st.used, mode = "modal" })
return
end
st.idleTicks = st.idleTicks + 1
if st.idleTicks >= 2 then
st.exitTicks = 0
return sExit
end
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return done(r)
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
st.exitTicks = 0
return
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks >= 6 then
return done(r)
end
end)
return sEnter
end
function M.registerQuickTroopsFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "quick_troops"
local nextState = opts.nextState
local summary = opts.summary
local onEmptyVisit = opts.onEmptyVisit
local onResourceShortage = opts.onResourceShortage
local maxBarracks = tonumber(opts.maxBarracks) or 3
local delay = tracker.actionDelayMs
local sQueue = prefix .. "_queue"
local sTrain = prefix .. "_train"
local sExit = prefix .. "_exit"
local st = {
trainedThisVisit = 0,
ticks = 0,
exitTicks = 0,
skipTopUnbuilt = false,
triedMarksmanFallback = false,
trainTapped = false,
trainVerifyTicks = 0,
sawBusy = false,
shortageHit = false,
exitReason = nil,
}
local function finish(r, reason)
local finalReason = reason or st.exitReason or "exited_to_city"
local trained = st.trainedThisVisit
local wasBusy = st.sawBusy
or string.find(finalReason, "busy", 1, true) ~= nil
or string.find(finalReason, "already_training", 1, true) ~= nil
local wasShortage = st.shortageHit or finalReason == "resource_shortage"
st.trainedThisVisit = 0
st.ticks = 0
st.exitTicks = 0
st.skipTopUnbuilt = false
st.triedMarksmanFallback = false
st.trainTapped = false
st.trainVerifyTicks = 0
st.sawBusy = false
st.shortageHit = false
st.exitReason = nil
tracker.resetStreak()
r.trace("quick_troops_done", { reason = finalReason, trained = trained })
if trained == 0 then
if wasShortage and type(onResourceShortage) == "function" then
onResourceShortage(r, finalReason)
elseif not wasBusy and type(onEmptyVisit) == "function" then
onEmptyVisit(r, finalReason)
end
end
if nextState then return nextState end
r.succeed("quick_troops_complete")
end
rt.state(sQueue, function(r)
if st.trainedThisVisit >= maxBarracks then
st.exitTicks = 0
st.exitReason = "max_barracks_trained"
return sExit
end
local hasTopBackArrow = anchors.btn_top_left_back_arrow
and r.exists("btn_top_left_back_arrow", { quiet = true })
local onCityHud = nav.isOnCityOrWorldHud(r, anchors)
if (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
or (anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }))
or (not hasTopBackArrow and not onCityHud and anchors.btn_building_radial_train and r.exists("btn_building_radial_train", { quiet = true })) then
st.ticks = 0
st.trainTapped = false
st.trainVerifyTicks = 0
return sTrain
end
if nav.isQuickQueueOpen(r, anchors) then
if anchors.quick_queue_tab_city_inactive
and r.tapAnchor("quick_queue_tab_city_inactive", { quiet = true, afterMs = delay + 450 }) then
return
end
if anchors.quick_queue_tab_city_active and r.exists("quick_queue_tab_city_active", { quiet = true }) then
if anchors.quick_queue_troop_done_check
and r.tapAnchor("quick_queue_troop_done_check", { quiet = true, afterMs = delay + 800 }) then
st.ticks = 0
st.trainTapped = false
st.trainVerifyTicks = 0
tracker.cameraCenteredOnFurnace = false
r.trace("quick_troops_collect_done", { visit = st.trainedThisVisit + 1 })
return sTrain
end
if st.skipTopUnbuilt then
st.triedMarksmanFallback = true
if anchors.quick_queue_marksman_idle_go
and r.tapAnchor("quick_queue_marksman_idle_go", { quiet = true, afterMs = delay + 750 }) then
st.ticks = 0
st.trainTapped = false
st.trainVerifyTicks = 0
tracker.cameraCenteredOnFurnace = false
r.trace("quick_troops_jump_marksman_fallback", { visit = st.trainedThisVisit + 1 })
return sTrain
end
nav.closeQuickQueue(r, anchors, delay + 300)
st.sawBusy = true
return finish(r, "remaining_barracks_busy_or_unbuilt")
end
if anchors.quick_queue_troop_idle_go
and r.tapAnchor("quick_queue_troop_idle_go", { quiet = true, afterMs = delay + 750 }) then
st.ticks = 0
st.trainTapped = false
st.trainVerifyTicks = 0
tracker.cameraCenteredOnFurnace = false
r.trace("quick_troops_jump_idle", { visit = st.trainedThisVisit + 1 })
return sTrain
end
nav.closeQuickQueue(r, anchors, delay + 300)
st.sawBusy = true
return finish(r, "all_barracks_busy")
end
st.ticks = st.ticks + 1
if st.ticks >= 4 then
nav.closeQuickQueue(r, anchors, delay + 300)
return finish(r, "qq_timeout")
end
return
end
if nav.isInCity(r, anchors) and nav.hasQuickQueueTab(r, anchors) then
st.ticks = st.ticks + 1
if st.ticks <= 2 and nav.openQuickQueue(r, anchors, delay + 550) then
return
end
return finish(r, "qq_absent")
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
return
end
st.ticks = st.ticks + 1
if st.ticks >= 4 then
return finish(r, "orient_timeout")
end
end)
rt.state(sTrain, function(r)
if tracker.builderQueueFull then
tracker.builderQueueFull = false
st.skipTopUnbuilt = true
st.trainTapped = false
st.trainVerifyTicks = 0
st.exitTicks = 0
st.exitReason = "builder_queue_full"
return sExit
end
if anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }) then
st.trainTapped = false
st.trainVerifyTicks = 0
if M.tryCityUpgradeStep(r, tracker, anchors, summary, { skipTrain = true }) then
if tracker.lastCityOpsAction == "get_more_close_empty" then
tracker.getMoreExhausted = false
st.shortageHit = true
st.exitReason = "resource_shortage"
r.trace("quick_troops_resource_shortage", {
resource = tracker.lastShortageResource or nav.persistGet(r, "last_shortage_resource") or "unknown",
})
st.exitTicks = 0
return sExit
end
st.ticks = 0
return
end
end
if not nav.isOnCityOrWorldHud(r, anchors)
and anchors.modal_shortage_close_x and r.exists("modal_shortage_close_x", { quiet = true }) then
st.trainTapped = false
st.trainVerifyTicks = 0
st.shortageHit = true
st.exitReason = "resource_shortage"
tracker.needResourceRefill = true
r.tapAnchor("modal_shortage_close_x", { quiet = true, afterMs = delay + 350 })
r.trace("quick_troops_resource_shortage", { source = "modal_shortage_close_x" })
st.exitTicks = 0
return sExit
end
if anchors.barracks_training_progress_bar
and r.exists("barracks_training_progress_bar", { quiet = true }) then
if st.trainTapped then
st.trainTapped = false
st.trainVerifyTicks = 0
st.trainedThisVisit = st.trainedThisVisit + 1
if summary then
summary.troopsTrained = (summary.troopsTrained or 0) + 1
end
r.trace("quick_troops_started", { total = summary and summary.troopsTrained or 1, confirmed = "progress_bar" })
st.exitReason = "trained"
else
st.sawBusy = true
st.exitReason = "barracks_already_training"
r.trace("barracks_already_training", { source = "quick_troops", trained = st.trainedThisVisit })
r.trace("quick_troops_barracks_already_training", { trained = st.trainedThisVisit })
end
st.exitTicks = 0
return sExit
end
if st.trainTapped then
local trainBtnStillVisible = anchors.btn_troop_train_blue
and r.exists("btn_troop_train_blue", { quiet = true })
if not trainBtnStillVisible then
st.trainTapped = false
st.trainVerifyTicks = 0
st.trainedThisVisit = st.trainedThisVisit + 1
if summary then
summary.troopsTrained = (summary.troopsTrained or 0) + 1
end
r.trace("quick_troops_started", { total = summary and summary.troopsTrained or 1, confirmed = "btn_cleared" })
st.exitReason = "trained"
st.exitTicks = 0
return sExit
end
st.trainVerifyTicks = st.trainVerifyTicks + 1
if st.trainVerifyTicks >= 2 then
st.trainTapped = false
st.trainVerifyTicks = 0
st.exitReason = "barracks_train_no_change"
r.trace("quick_troops_train_no_change", { trained = st.trainedThisVisit })
st.exitTicks = 0
return sExit
end
r.sleep(400)
return
end
if anchors.btn_troop_train_blue and r.tapAnchor("btn_troop_train_blue", { quiet = true, afterMs = delay + 750 }) then
st.trainTapped = true
st.trainVerifyTicks = 0
st.ticks = 0
r.resetStagnation()
r.trace("quick_troops_train_tap", { visit = st.trainedThisVisit + 1 })
return
end
local hasTopBackArrow = anchors.btn_top_left_back_arrow
and r.exists("btn_top_left_back_arrow", { quiet = true })
if not hasTopBackArrow and anchors.btn_building_radial_train
and r.tapAnchor("btn_building_radial_train", { quiet = true, afterMs = delay + 650 }) then
st.ticks = 0
return
end
if anchors.btn_build_bottom and r.tapAnchor("btn_build_bottom", { quiet = true, afterMs = delay + 750 }) then
st.ticks = 0
r.trace("quick_troops_build_barracks", {})
return
end
for _, handName in ipairs({ "tutorial_hand_dl", "tutorial_hand_dr", "tutorial_hand_down", "tutorial_hand_ul" }) do
if anchors[handName] and r.tapAnchor(handName, { quiet = true, afterMs = delay + 750 }) then
st.ticks = 0
r.trace("quick_troops_tutorial_hand", { anchor = handName })
return
end
end
if anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }) then
st.ticks = st.ticks + 1
if st.ticks < 2 then
r.sleep(350)
return
end
r.trace("quick_troops_barracks_no_btn", { trained = st.trainedThisVisit })
st.exitReason = "barracks_no_btn"
st.exitTicks = 0
return sExit
end
st.ticks = st.ticks + 1
if (st.ticks == 1 or st.ticks == 2) and nav.isInCity(r, anchors) then
r.tap(720, 1540, { attach = "center", label = "barracks_collect_or_select", afterMs = delay + 600 })
return
end
if st.ticks >= 4 then
st.exitReason = st.exitReason or "barracks_enter_timeout"
st.exitTicks = 0
return sExit
end
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
if st.skipTopUnbuilt and not st.triedMarksmanFallback and not tracker.needResourceRefill then
st.ticks = 0
st.exitReason = nil
return sQueue
end
if st.trainedThisVisit > 0 and st.trainedThisVisit < maxBarracks and not tracker.needResourceRefill and not st.shortageHit then
st.ticks = 0
st.exitReason = nil
return sQueue
end
return finish(r, st.exitReason or "exited_to_city")
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
st.exitTicks = 0
return
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks >= 6 then
return finish(r, "exit_timeout")
end
end)
return sQueue
end
function M.registerFurnaceClimbFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "furnace_climb"
local nextState = opts.nextState
local summary = opts.summary
local onBusy = opts.onBusy
local onDone = opts.onDone
local maxSteps = tonumber(opts.maxSteps) or 65
local delay = tracker.actionDelayMs
local sOpen = prefix .. "_open"
local sAct = prefix .. "_act"
local sExit = prefix .. "_exit"
local st = {
steps = 0,
openPhase = 0,
missTicks = 0,
exitTicks = 0,
exitLoops = 0,
furnitureDrawerTaps = 0,
recoveryTries = 0,
consecutiveModalNoAction = 0,
speedupOpened = false,
radialSpeedupTried = false,
justStartedPrereqBuild = false,
justFinishedSpeedup = false,
jumpedViaQuickQueue = false,
jumpedBusyBuilder = false,
centeringFurnace = false,
furnaceCenterStage = 0,
furnaceCenterTicks = 0,
triedFurnaceFirst = false,
triedPreQqDirectTap = false,
triedTempBadge = false,
awaitingTempBadge = false,
tempBadgeWait = 0,
postFurnaceTapWait = 0,
triedPreQqCenter = false,
preQqPanSpec = nil,
clearedExitRadial = false,
speedupsExhaustedExit = false,
furnaceUpgradeOpenCount = 0,
onFurnaceUpgradeSheet = false,
furnaceUpgradeSheetWait = 0,
headerUpgradeSettleTicks = 0,
}
local PRE_QQ_PANS = {
{ name = "ne", x1 = 1100, y1 = 1040, x2 = 300, y2 = 2040 },
{ name = "se", x1 = 960, y1 = 2040, x2 = 440, y2 = 1040 },
{ name = "nw", x1 = 440, y1 = 1040, x2 = 960, y2 = 2040 },
{ name = "sw", x1 = 340, y1 = 2040, x2 = 1060, y2 = 1140 },
}
local function resetLocal()
st.steps = 0
st.openPhase = 0
st.missTicks = 0
st.exitTicks = 0
st.exitLoops = 0
st.furnitureDrawerTaps = 0
st.recoveryTries = 0
st.consecutiveModalNoAction = 0
st.speedupOpened = false
st.radialSpeedupTried = false
st.justStartedPrereqBuild = false
st.justFinishedSpeedup = false
st.jumpedViaQuickQueue = false
st.jumpedBusyBuilder = false
st.centeringFurnace = false
st.furnaceCenterStage = 0
st.furnaceCenterTicks = 0
st.triedFurnaceFirst = false
st.triedPreQqDirectTap = false
st.triedTempBadge = false
st.awaitingTempBadge = false
st.tempBadgeWait = 0
st.postFurnaceTapWait = 0
st.triedPreQqCenter = false
st.preQqPanSpec = nil
st.clearedExitRadial = false
st.speedupsExhaustedExit = false
st.furnaceUpgradeOpenCount = 0
st.onFurnaceUpgradeSheet = false
st.furnaceUpgradeSheetWait = 0
st.headerUpgradeSettleTicks = 0
st.quickQueueJumps = 0
st.emptySpeedupCloses = 0
st.startCityUpgrades = summary and (summary.cityUpgradesStarted or 0) or 0
end
local function finish(r, reason)
resetLocal()
tracker.resetStreak()
tracker.noActionRounds = 0
if type(onDone) == "function" then
onDone(r, reason)
end
r.trace("furnace_climb_done", { reason = reason })
if nextState then return nextState end
r.succeed("furnace_climb_complete")
end
local function isInFurnitureDrawer(r)
return (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
end
local function hasFurnaceUi(r)
local inFurnDrawer = isInFurnitureDrawer(r)
local keys = {
"modal_get_more_header",
"modal_speedup_header",
"btn_furnace_drawer_upgrade",
"btn_upgrade_bottom_right_blue",
"btn_furnace_speedup_bottom_right",
"btn_building_alliance_help_bubble_city",
"btn_building_alliance_help_bubble",
"btn_prereq_goto_blue",
"btn_prereq_goto_blue_720p",
"btn_instant_finish_diamond_bottom",
"icon_upgrade_cancel_red",
}
for i = 1, #keys do
local k = keys[i]
if (not inFurnDrawer or k ~= "btn_furnace_drawer_upgrade")
and anchors[k] and r.exists(k, { quiet = true }) then
return true
end
end
return false
end
local function findBuildTutorialHand(r)
for _, handName in ipairs({ "tutorial_hand_dl", "tutorial_hand_dr", "tutorial_hand_down", "tutorial_hand_ul" }) do
if anchors[handName] then
local px, py, m = r.find(handName, { quiet = true })
if px and not (px > 1050 and py > 2150) then
return handName, px, py, m
end
end
end
return nil
end
local function hasAnyBuildUi(r)
if hasFurnaceUi(r) then return true end
if findBuildTutorialHand(r) then return true end
local hasTopBackArrow = anchors.btn_top_left_back_arrow
and r.exists("btn_top_left_back_arrow", { quiet = true })
local isBarracksTraining = not hasTopBackArrow and not nav.isOnCityOrWorldHud(r, anchors)
and anchors.btn_building_radial_train
and r.exists("btn_building_radial_train", { quiet = true })
local keys = {
"btn_modal_upgrade_blue",
"btn_build_bottom",
"btn_upgrade_bottom",
"btn_building_header_upgrade",
}
if not hasTopBackArrow then
keys[#keys + 1] = "btn_building_radial_upgrade"
if not isBarracksTraining then
keys[#keys + 1] = "btn_building_radial_speedup"
end
end
for i = 1, #keys do
local k = keys[i]
if anchors[k] and r.exists(k, { quiet = true }) then
return true
end
end
return false
end
local function tryTapGuideHandOrRadialUpgrade(r, traceReason)
local hasTopBackArrow = anchors.btn_top_left_back_arrow
and r.exists("btn_top_left_back_arrow", { quiet = true })
if not hasTopBackArrow and anchors.btn_building_radial_upgrade then
local px, py, m = r.find("btn_building_radial_upgrade", { quiet = true })
if px and not (tracker.isSameSpot("btn_building_radial_upgrade", px, py) and tracker.streak >= 2) then
st.missTicks = 0
st.jumpedViaQuickQueue = false
st.jumpSettleTicks = 0
tracker.tapMatch(r, anchors, "btn_building_radial_upgrade", px, py, m, delay + 550)
r.trace(traceReason or "furnace_climb_radial_upgrade", { anchor = "btn_building_radial_upgrade" })
return true
end
end
for _, handName in ipairs({ "tutorial_hand_dl", "tutorial_hand_dr", "tutorial_hand_down", "tutorial_hand_ul" }) do
if anchors[handName] then
local px, py, m = r.find(handName, { quiet = true })
local isBottomRightHudHand = px and py and px > 1050 and py > 2150
if px and not isBottomRightHudHand and not (tracker.isSameSpot(handName, px, py) and tracker.streak >= 3) then
st.missTicks = 0
st.jumpedViaQuickQueue = false
st.jumpSettleTicks = 0
tracker.cameraCenteredOnFurnace = false
tracker.cameraCenteredOnBuilding = false
tracker.tapMatch(r, anchors, handName, px, py, m, delay + 500)
r.trace(traceReason or "furnace_climb_tutorial_hand", { anchor = handName })
return true
end
end
end
return false
end
rt.state(sOpen, function(r)
st.steps = st.steps + 1
if st.steps > maxSteps then
if type(onBusy) == "function" then
onBusy()
end
return finish(r, "budget_reached")
end
local readyForFurnaceUi = (not st.centeringFurnace) or (st.furnaceCenterStage >= 2)
local hasSimpleFurnaceDrawer = (not isInFurnitureDrawer(r))
and anchors.btn_furnace_drawer_upgrade
and r.exists("btn_furnace_drawer_upgrade", { quiet = true })
if (readyForFurnaceUi and hasFurnaceUi(r)) or hasSimpleFurnaceDrawer then
if hasSimpleFurnaceDrawer then
tracker.cameraCenteredOnFurnace = true
end
st.centeringFurnace = false
st.furnaceCenterStage = 0
st.furnaceCenterTicks = 0
st.postFurnaceTapWait = 0
st.awaitingTempBadge = false
st.tempBadgeWait = 0
st.openPhase = 0
st.missTicks = 0
return sAct
end
if not st.centeringFurnace and hasAnyBuildUi(r) then
st.centeringFurnace = false
st.furnaceCenterStage = 0
st.furnaceCenterTicks = 0
st.postFurnaceTapWait = 0
st.awaitingTempBadge = false
st.tempBadgeWait = 0
st.openPhase = 0
st.missTicks = 0
return sAct
end
if st.postFurnaceTapWait > 0 then
st.postFurnaceTapWait = st.postFurnaceTapWait - 1
r.heartbeat("furnace_drawer_settle")
r.sleep(550)
return
end
if st.awaitingTempBadge then
if nav.tryTapSubscreenTutorialHand(r, tracker, anchors) then
st.awaitingTempBadge = false
st.tempBadgeWait = 0
tracker.cameraCenteredOnFurnace = true
r.trace("furnace_climb_temp_badge_tutorial_jump", {})
return
end
if anchors.btn_temp_info_goto_furnace
and not (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true }))
and r.tapAnchor("btn_temp_info_goto_furnace", { quiet = true, afterMs = delay + 750 }) then
st.awaitingTempBadge = false
st.tempBadgeWait = 0
tracker.cameraCenteredOnFurnace = true
tracker.cameraCenteredOnBuilding = false
st.openPhase = 0
r.resetStagnation()
r.trace("furnace_climb_temp_info_goto_furnace", {})
return
end
if nav.isInCity(r, anchors) and st.tempBadgeWait < 1 then
st.tempBadgeWait = st.tempBadgeWait + 1
r.heartbeat("temp_badge_modal_settle")
r.sleep(550)
return
end
st.awaitingTempBadge = false
st.tempBadgeWait = 0
if not nav.isInCity(r, anchors) then
r.trace("furnace_climb_temp_badge_dismiss_modal", {})
nav.tryBackOrClose(r, tracker, { anchors = anchors })
return
end
end
if st.centeringFurnace then
if nav.isQuickQueueOpen(r, anchors) then
nav.closeQuickQueue(r, anchors, delay + 350)
return
end
if anchors.btn_recruit_free_green and r.exists("btn_recruit_free_green", { quiet = true }) then
st.furnaceCenterTicks = 0
r.tapAnchor("btn_recruit_free_green", { quiet = true, afterMs = delay + 1200 })
r.trace("furnace_climb_clear_free_hero_bubble", {})
st.furnaceCenterStage = 2
return
end
if anchors.hero_recruit_screen_marker and r.exists("hero_recruit_screen_marker", { quiet = true }) then
st.furnaceCenterTicks = 0
if anchors.btn_top_left_back_arrow
and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 600 }) then
r.trace("furnace_climb_exit_hero_recruit", {})
if st.furnaceCenterStage < 3 then
st.furnaceCenterStage = 3
end
return
end
end
if not nav.isInCity(r, anchors) and nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
st.furnaceCenterTicks = 0
return
end
if st.furnaceCenterStage == 1 then
if nav.isInCity(r, anchors) then
st.furnaceCenterStage = 2
st.furnaceCenterTicks = 0
r.trace("furnace_climb_pan_se", { attempt = 1 })
r.swipe(860, 2050, 560, 1100, 450, { attach = "center", label = "pan_se_to_furnace", afterMs = delay + 450 })
return
end
elseif st.furnaceCenterStage == 2 then
if nav.isInCity(r, anchors) then
if tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_open_direct_guide") then
st.centeringFurnace = false
st.furnaceCenterStage = 0
st.furnaceCenterTicks = 0
st.openPhase = 0
return sAct
end
st.furnaceCenterStage = 3
st.furnaceCenterTicks = 0
st.postFurnaceTapWait = 1
r.trace("furnace_climb_tap_furnace_direct", { attempt = 1 })
r.tap(720, 1500, { attach = "center", label = "tap_great_furnace_hearth", afterMs = delay + 750 })
return
end
elseif st.furnaceCenterStage == 3 then
if nav.isInCity(r, anchors) then
st.furnaceCenterStage = 4
st.furnaceCenterTicks = 0
local pan = st.preQqPanSpec
if pan then
r.trace("furnace_climb_pan_" .. pan.name, { attempt = 1, preQq = true })
r.swipe(pan.x1, pan.y1, pan.x2, pan.y2, 600, { attach = "center", label = "pan_" .. pan.name .. "_to_furnace", afterMs = delay + 600 })
else
r.trace("furnace_climb_pan_sw", { attempt = 2 })
r.swipe(460, 2050, 960, 1280, 450, { attach = "center", label = "pan_sw_to_furnace", afterMs = delay + 450 })
end
return
end
elseif st.furnaceCenterStage == 4 then
if nav.isInCity(r, anchors) then
if tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_open_direct_guide") then
st.centeringFurnace = false
st.furnaceCenterStage = 0
st.furnaceCenterTicks = 0
st.openPhase = 0
return sAct
end
st.furnaceCenterStage = st.preQqPanSpec and 5 or 7
st.furnaceCenterTicks = 0
st.postFurnaceTapWait = 1
r.trace("furnace_climb_tap_furnace_direct", { attempt = 2 })
r.tap(720, 1520, { attach = "center", label = "tap_great_furnace_sw_retry", afterMs = delay + 750 })
return
end
elseif st.furnaceCenterStage == 5 and st.preQqPanSpec then
if nav.isInCity(r, anchors) then
local pan = st.preQqPanSpec
st.furnaceCenterStage = 6
st.furnaceCenterTicks = 0
r.resetStagnation()
r.trace("furnace_climb_pan_" .. pan.name, { attempt = 2, preQq = true })
r.swipe(pan.x1, pan.y1, pan.x2, pan.y2, 600, { attach = "center", label = "pan_" .. pan.name .. "_to_furnace_2", afterMs = delay + 600 })
return
end
elseif st.furnaceCenterStage == 6 and st.preQqPanSpec then
if nav.isInCity(r, anchors) and tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_open_direct_guide") then
st.centeringFurnace = false
st.furnaceCenterStage = 0
st.furnaceCenterTicks = 0
st.openPhase = 0
return sAct
end
st.centeringFurnace = false
st.furnaceCenterStage = 0
st.furnaceCenterTicks = 0
st.preQqPanSpec = nil
tracker.cameraCenteredOnFurnace = false
tracker.cameraCenteredOnBuilding = false
r.resetStagnation()
if type(onBusy) == "function" then
onBusy()
end
return finish(r, "furnace_not_centered_yield")
else
st.centeringFurnace = false
st.furnaceCenterStage = 0
st.furnaceCenterTicks = 0
st.preQqPanSpec = nil
tracker.cameraCenteredOnFurnace = false
r.trace("furnace_climb_direct_fallback", {})
if nav.isInCity(r, anchors) and (hasAnyBuildUi(r) or not nav.hasQuickQueueTab(r, anchors)) then
r.tap(640, 520, { attach = "top", label = "clear_non_furnace_radial", afterMs = delay + 350 })
end
return
end
if not nav.isInCity(r, anchors) and nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
st.furnaceCenterTicks = 0
return
end
st.furnaceCenterTicks = st.furnaceCenterTicks + 1
if st.furnaceCenterTicks >= 4 then
st.centeringFurnace = false
st.furnaceCenterStage = 0
st.furnaceCenterTicks = 0
tracker.cameraCenteredOnFurnace = false
r.trace("furnace_climb_recenter_timeout_fallback", {})
else
r.sleep(400)
end
return
end
if nav.isQuickQueueOpen(r, anchors) then
if anchors.quick_queue_tab_city_inactive
and r.tapAnchor("quick_queue_tab_city_inactive", { quiet = true, afterMs = delay + 450 }) then
r.trace("furnace_climb_qq_switch_city", {})
return
end
if anchors.quick_queue_tab_city_active and r.exists("quick_queue_tab_city_active", { quiet = true }) then
local b1IdleKey = (anchors.quick_queue_builder1_idle_go
and r.exists("quick_queue_builder1_idle_go", { quiet = true }) and "quick_queue_builder1_idle_go")
or (anchors.quick_queue_builder1_idle_go_16x9
and r.exists("quick_queue_builder1_idle_go_16x9", { quiet = true }) and "quick_queue_builder1_idle_go_16x9")
or nil
if b1IdleKey then
if not st.triedFurnaceFirst then
st.triedFurnaceFirst = true
st.centeringFurnace = true
st.furnaceCenterTicks = 0
st.openPhase = 0
st.missTicks = 0
if tracker.cameraCenteredOnFurnace then
st.furnaceCenterStage = 2
else
st.furnaceCenterStage = 1
end
nav.closeQuickQueue(r, anchors, delay + 350)
r.trace("furnace_climb_qq_idle_route_furnace", {
cached = tracker.cameraCenteredOnFurnace == true,
})
return
end
local upgradesDelta = (summary and (summary.cityUpgradesStarted or 0) or 0) - (st.startCityUpgrades or 0)
if upgradesDelta <= 0 and ((st.emptySpeedupCloses or 0) >= 1 or (st.quickQueueJumps or 0) >= 2) then
nav.closeQuickQueue(r, anchors, delay + 300)
tracker.furnaceBusyWaitingSpeedup = true
r.trace("furnace_climb_speedup_empty_yield", {
reason = "qq_idle_jump_cap",
jumps = st.quickQueueJumps or 0,
closes = st.emptySpeedupCloses or 0,
})
r.trace("furnace_climb_queue_busy", { exhausted = true, reason = "speedup_empty_yield", source = "qq_idle_jump_cap" })
if type(onBusy) == "function" then
onBusy()
end
return finish(r, "furnace_climb_speedup_empty_yield")
end
if r.tapAnchor(b1IdleKey, { quiet = true, afterMs = delay + 1000 }) then
st.openPhase = 0
st.missTicks = 0
st.jumpedViaQuickQueue = true
st.jumpSettleTicks = 0
st.jumpedBusyBuilder = false
st.quickQueueJumps = (st.quickQueueJumps or 0) + 1
tracker.cameraCenteredOnFurnace = false
tracker.cameraCenteredOnBuilding = true
r.trace("furnace_climb_qq_builder1_idle", { anchor = b1IdleKey, jumps = st.quickQueueJumps })
return sAct
end
end
if not tracker.speedupsExhausted and not st.jumpedBusyBuilder then
st.openPhase = 0
st.missTicks = 0
st.jumpedBusyBuilder = true
st.jumpedViaQuickQueue = true
tracker.cameraCenteredOnFurnace = false
tracker.cameraCenteredOnBuilding = true
r.trace("furnace_climb_qq_builder1_speedup_check", {})
if not (anchors.quick_queue_builder1_busy_go
and r.tapAnchor("quick_queue_builder1_busy_go", { quiet = true, afterMs = delay + 750 })) then
r.tap(810, 1138, { attach = "left", label = "qq_builder1_busy_jump", afterMs = delay + 750 })
end
return sAct
end
nav.closeQuickQueue(r, anchors, delay + 300)
tracker.furnaceBusyWaitingSpeedup = true
if type(onBusy) == "function" then
onBusy()
end
return finish(r, "quick_queue_builder1_busy")
end
st.openPhase = st.openPhase + 1
if st.openPhase == 2 then
sharedQueue.switchTab(r, anchors, "city", { delayMs = delay })
r.trace("furnace_climb_qq_switch_city_fallback", {})
return
end
if st.openPhase >= 4 then
nav.closeQuickQueue(r, anchors, delay + 300)
return finish(r, "quick_queue_tab_timeout")
end
return
end
if not nav.isInCity(r, anchors) then
local openedWrongScreen = st.openPhase >= 1
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
if openedWrongScreen then
tracker.cameraCenteredOnFurnace = false
tracker.cameraCenteredOnBuilding = false
if not st.triedPreQqCenter and not nav.hasQuickQueueTab(r, anchors) then
st.openPhase = 0
r.trace("furnace_climb_wrong_screen_recenter", {
closeReason = tracker.lastBackOrCloseReason or "unknown",
})
return
end
if type(onBusy) == "function" then
onBusy()
end
return finish(r, "non_build_screen_yield")
end
return
end
st.openPhase = st.openPhase + 1
if st.openPhase >= 4 then
return finish(r, "cannot_orient_city")
end
return
end
st.openPhase = st.openPhase + 1
if st.openPhase <= 2 and nav.openQuickQueue(r, anchors, delay + 550) then
r.trace("furnace_climb_open_quick_queue", { phase = st.openPhase })
return
end
if st.triedFurnaceFirst and st.openPhase <= 2 then
r.trace("furnace_climb_qq_direct_fallback_tap", { phase = st.openPhase })
r.tap(24, 1495, { attach = "left", label = "qq_edge_fallback_tap", afterMs = delay + 650 })
return
end
if st.openPhase == 1 and tracker.cameraCenteredOnFurnace then
if tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_open_guide_before_center") then
return sAct
end
st.postFurnaceTapWait = 1
r.trace("furnace_climb_tap_center", { cached = "furnace" })
r.tap(720, 1480, { attach = "center", label = "tap_great_furnace_center", afterMs = delay + 600 })
return
end
if st.openPhase == 1 and tracker.cameraCenteredOnBuilding then
if tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_open_guide_before_center") then
return sAct
end
st.postFurnaceTapWait = 1
r.trace("furnace_climb_tap_center", { cached = "building" })
r.tap(720, 1560, { attach = "center", label = "tap_centered_building", afterMs = delay + 600 })
return
end
if not st.triedTempBadge and not nav.hasQuickQueueTab(r, anchors) then
local tempAnchor = nil
if anchors.hud_temp_badge and r.exists("hud_temp_badge", { quiet = true }) then
tempAnchor = "hud_temp_badge"
elseif anchors.hud_temp_badge_frost and r.exists("hud_temp_badge_frost", { quiet = true }) then
tempAnchor = "hud_temp_badge_frost"
elseif anchors.hud_temp_badge_blizzard and r.exists("hud_temp_badge_blizzard", { quiet = true }) then
tempAnchor = "hud_temp_badge_blizzard"
end
if tempAnchor and r.tapAnchor(tempAnchor, { quiet = true, afterMs = delay + 650 }) then
st.triedTempBadge = true
st.awaitingTempBadge = true
st.tempBadgeWait = 0
st.openPhase = 0
r.resetStagnation()
r.trace("furnace_climb_tap_temp_badge", { anchor = tempAnchor })
return
end
st.triedTempBadge = true
end
if not st.triedPreQqDirectTap and not tracker.cameraCenteredOnFurnace and not nav.hasQuickQueueTab(r, anchors) then
st.triedPreQqDirectTap = true
st.postFurnaceTapWait = 1
r.trace("furnace_climb_pre_qq_direct_tap", {})
r.tap(720, 1400, { attach = "center", label = "tap_great_furnace_preqq_direct", afterMs = delay + 750 })
return
end
if not st.triedPreQqCenter and not nav.hasQuickQueueTab(r, anchors) then
local panIdx = (tonumber(nav.persistGet(r, "pre_qq_pan_idx")) or 0) % #PRE_QQ_PANS
nav.persistSet(r, "pre_qq_pan_idx", (panIdx + 1) % #PRE_QQ_PANS)
local pan = PRE_QQ_PANS[panIdx + 1]
st.preQqPanSpec = pan
st.triedPreQqCenter = true
st.awaitingTempBadge = false
st.tempBadgeWait = 0
st.centeringFurnace = true
st.furnaceCenterStage = 4
st.furnaceCenterTicks = 0
st.openPhase = 0
r.trace("furnace_climb_pre_qq_recenter", { pan = pan.name })
r.trace("furnace_climb_pan_" .. pan.name, { attempt = 1, preQq = true })
r.swipe(pan.x1, pan.y1, pan.x2, pan.y2, 600, { attach = "center", label = "pan_" .. pan.name .. "_to_furnace", afterMs = delay + 600 })
return
end
tracker.cameraCenteredOnFurnace = false
tracker.cameraCenteredOnBuilding = false
if type(onBusy) == "function" then
onBusy()
end
return finish(r, "furnace_not_centered_yield")
end)
rt.state(sAct, function(r)
st.steps = st.steps + 1
if st.steps > maxSteps then
if type(onBusy) == "function" then
onBusy()
end
st.exitTicks = 0
return sExit
end
if tracker.builderQueueFull then
tracker.builderQueueFull = false
r.trace("furnace_climb_builder_queue_full", {})
if type(onBusy) == "function" then
onBusy()
end
st.exitTicks = 0
return sExit
end
if tracker.radialSpeedupJustTapped then
tracker.radialSpeedupJustTapped = false
st.radialSpeedupTried = true
end
if tracker.speedupClosedEmpty then
tracker.speedupClosedEmpty = false
tracker.speedupsExhausted = true
st.radialSpeedupTried = true
st.emptySpeedupCloses = (st.emptySpeedupCloses or 0) + 1
tracker.furnaceBusyWaitingSpeedup = true
r.trace("furnace_climb_speedup_empty_yield", {
reason = "speedup_closed_empty",
jumps = st.quickQueueJumps or 0,
closes = st.emptySpeedupCloses,
})
r.trace("furnace_climb_queue_busy", { exhausted = true, source = "speedup_closed_empty" })
if type(onBusy) == "function" then
onBusy()
end
st.exitTicks = 0
return sExit
end
if tracker.getMoreExhausted then
tracker.getMoreExhausted = false
tracker.furnaceBusyWaitingSpeedup = false
tracker.furnaceResourcesExhausted = true
r.trace("furnace_climb_resources_exhausted", {})
if type(onBusy) == "function" then
onBusy()
end
st.exitTicks = 0
return sExit
end
if anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }) then
if M.tryCityUpgradeStep(r, tracker, anchors, summary, { skipTrain = true }) then
if tracker.lastCityOpsAction == "get_more_close_empty" then
tracker.getMoreExhausted = false
tracker.furnaceBusyWaitingSpeedup = false
tracker.furnaceResourcesExhausted = true
r.trace("furnace_climb_resources_exhausted", { source = "get_more_close_empty" })
if type(onBusy) == "function" then
onBusy()
end
st.exitTicks = 0
return sExit
end
st.missTicks = 0
return
end
end
if not nav.isOnCityOrWorldHud(r, anchors)
and anchors.modal_shortage_close_x and r.exists("modal_shortage_close_x", { quiet = true }) then
tracker.needResourceRefill = true
r.tapAnchor("modal_shortage_close_x", { quiet = true, afterMs = delay + 400 })
r.trace("furnace_climb_resource_shortage", {})
st.exitTicks = 0
return sExit
end
if anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }) then
st.missTicks = 0
st.justStartedPrereqBuild = false
st.justFinishedSpeedup = true
tracker.cameraCenteredOnBuilding = true
local wasExhausted = tracker.speedupsExhausted == true
if M.tryCityUpgradeStep(r, tracker, anchors, summary, { skipTrain = true }) then
if tracker.speedupsExhausted and not wasExhausted then
r.trace("furnace_climb_speedups_exhausted", {})
st.speedupsExhaustedExit = true
if type(onBusy) == "function" then
onBusy()
end
st.exitTicks = 0
return sExit
end
return
end
end
if st.jumpedViaQuickQueue and not st.jumpedBusyBuilder then
if tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_qq_idle_direct_tap") then
return
end
end
for _, helpBubble in ipairs({ "btn_building_alliance_help_bubble_city", "btn_building_alliance_help_bubble" }) do
if anchors[helpBubble] then
local px, py, m = r.find(helpBubble, { quiet = true })
if px and not (tracker.isSameSpot(helpBubble, px, py) and tracker.streak >= 2) then
tracker.tapMatch(r, anchors, helpBubble, px, py, m, delay + 450)
st.missTicks = 0
r.trace("furnace_climb_alliance_help_requested", { anchor = helpBubble })
return
end
end
end
local hasTopBackArrow = anchors.btn_top_left_back_arrow
and r.exists("btn_top_left_back_arrow", { quiet = true })
local onBarracksInFurnace = (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
or (anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }))
local inProgress = (not onBarracksInFurnace and anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
or (anchors.icon_upgrade_cancel_red and r.exists("icon_upgrade_cancel_red", { quiet = true }))
or (not hasTopBackArrow and (tracker.speedupsExhausted or st.radialSpeedupTried)
and anchors.btn_building_radial_speedup and r.exists("btn_building_radial_speedup", { quiet = true }))
if inProgress then
if not tracker.speedupsExhausted and not st.speedupOpened
and ((anchors.btn_furnace_speedup_bottom_right and r.tapAnchor("btn_furnace_speedup_bottom_right", { quiet = true, afterMs = delay + 550 }))
or (anchors.btn_furnace_speedup_left_half and r.tapAnchor("btn_furnace_speedup_left_half", { quiet = true, afterMs = delay + 550 }))) then
st.speedupOpened = true
st.missTicks = 0
tracker.resetStreak()
r.trace("furnace_climb_open_speedup", {})
return
end
r.trace("furnace_climb_queue_busy", { exhausted = tracker.speedupsExhausted == true })
tracker.furnaceBusyWaitingSpeedup = true
if type(onBusy) == "function" then
onBusy()
end
st.exitTicks = 0
return sExit
end
if not tracker.speedupsExhausted and not st.speedupOpened
and anchors.btn_furnace_speedup_bottom_right
and r.tapAnchor("btn_furnace_speedup_bottom_right", { quiet = true, afterMs = delay + 550 }) then
st.speedupOpened = true
st.missTicks = 0
tracker.resetStreak()
r.trace("furnace_climb_open_speedup_sheet", {})
return
end
if tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_tutorial_hand") then
return
end
local wasModalUpgrade = (anchors.btn_modal_upgrade_blue and r.exists("btn_modal_upgrade_blue", { quiet = true }))
or (anchors.btn_upgrade_bottom_right_blue and r.exists("btn_upgrade_bottom_right_blue", { quiet = true }))
or (not inProgress and anchors.btn_furnace_speedup_left_half and r.exists("btn_furnace_speedup_left_half", { quiet = true }))
local wasPrereqGoto = (anchors.btn_prereq_goto_blue and r.exists("btn_prereq_goto_blue", { quiet = true }))
or (anchors.btn_prereq_goto_blue_720p and r.exists("btn_prereq_goto_blue_720p", { quiet = true }))
local furnaceSheetSettling = tonumber(tracker._furnaceSheetSettleRound) ~= nil
and (tracker.totalRounds or 0) <= (tonumber(tracker._furnaceSheetSettleRound) + 1)
local willReopenFurnaceDrawer = (not wasModalUpgrade) and (not wasPrereqGoto)
and (not isInFurnitureDrawer(r))
and (not furnaceSheetSettling)
and anchors.btn_furnace_drawer_upgrade
and r.exists("btn_furnace_drawer_upgrade", { quiet = true })
if willReopenFurnaceDrawer and st.furnaceUpgradeOpenCount >= 1 then
r.trace("furnace_climb_upgrade_sheet_no_action_break", {
opens = st.furnaceUpgradeOpenCount,
reason = "drawer_reopen_oscillation_guard",
})
st.onFurnaceUpgradeSheet = false
st.furnaceUpgradeSheetWait = 0
tracker.furnaceUpgradeSheetNoAction = true
if type(onBusy) == "function" then
onBusy()
end
st.exitTicks = 0
st.exitLoops = 0
return sExit
end
if M.tryCityUpgradeStep(r, tracker, anchors, summary, { skipTrain = true }) then
st.missTicks = 0
if tracker.lastCityOpsAction == "progress" then
st.consecutiveModalNoAction = 0
st.furnaceUpgradeOpenCount = 0
st.onFurnaceUpgradeSheet = false
st.furnaceUpgradeSheetWait = 0
elseif tracker.lastCityOpsAction == "furnace_upgrade_open" then
st.furnaceUpgradeOpenCount = st.furnaceUpgradeOpenCount + 1
st.onFurnaceUpgradeSheet = true
st.furnaceUpgradeSheetWait = 0
end
st.speedupOpened = false
st.justFinishedSpeedup = false
st.jumpedViaQuickQueue = false
if wasModalUpgrade or wasPrereqGoto then
st.justStartedPrereqBuild = true
st.triedFurnaceFirst = false
tracker.cameraCenteredOnBuilding = true
if wasPrereqGoto then
tracker.cameraCenteredOnFurnace = false
end
end
return
end
local inFurnDrawer = isInFurnitureDrawer(r)
local onFurnaceBackSheet = (st.onFurnaceUpgradeSheet == true)
or (not inFurnDrawer and anchors.btn_furnace_sheet_back and r.exists("btn_furnace_sheet_back", { quiet = true }))
or (not inFurnDrawer and anchors.btn_furnace_sheet_back_720p and r.exists("btn_furnace_sheet_back_720p", { quiet = true }))
local ctaList = { "btn_build_bottom", "btn_upgrade_bottom" }
if inFurnDrawer and not onFurnaceBackSheet then
ctaList[#ctaList + 1] = "btn_building_header_upgrade"
end
if not inFurnDrawer then
st.headerUpgradeSettleTicks = 0
elseif (st.headerUpgradeSettleTicks or 0) > 0 and (st.headerUpgradeSettleTicks or 0) < 3 then
st.headerUpgradeSettleTicks = st.headerUpgradeSettleTicks + 1
r.heartbeat("furnace_header_upgrade_settle")
r.sleep(650)
return
end
for _, ctaName in ipairs(ctaList) do
if anchors[ctaName] then
local px, py, m = r.find(ctaName, { quiet = true })
if px and not (tracker.isSameSpot(ctaName, px, py) and tracker.streak >= 2) then
st.missTicks = 0
st.recoveryTries = 0
st.furnitureDrawerTaps = 0
st.speedupOpened = false
st.justFinishedSpeedup = false
st.justStartedPrereqBuild = true
st.triedFurnaceFirst = false
st.jumpedViaQuickQueue = false
st.onFurnaceUpgradeSheet = false
st.furnaceUpgradeSheetWait = 0
if ctaName == "btn_building_header_upgrade" then
st.headerUpgradeSettleTicks = 1
else
st.headerUpgradeSettleTicks = 0
end
tracker.cameraCenteredOnBuilding = true
tracker.tapMatch(r, anchors, ctaName, px, py, m, delay + (ctaName == "btn_building_header_upgrade" and 950 or 550))
r.trace("furnace_climb_cta", { anchor = ctaName })
return
end
end
end
if st.onFurnaceUpgradeSheet and not inFurnDrawer then
if st.furnaceUpgradeSheetWait >= 1 and nav.isInCity(r, anchors) then
st.onFurnaceUpgradeSheet = false
st.furnaceUpgradeSheetWait = 0
st.missTicks = 0
st.openPhase = 0
r.trace("furnace_climb_sheet_returned_city_reopen", {})
return sOpen
end
st.furnaceUpgradeSheetWait = st.furnaceUpgradeSheetWait + 1
if st.furnaceUpgradeSheetWait >= 4 then
r.trace("furnace_climb_upgrade_sheet_no_action_break", {
opens = st.furnaceUpgradeOpenCount,
waitTicks = st.furnaceUpgradeSheetWait,
reason = "upgrade_sheet_no_actionable_cta",
})
st.onFurnaceUpgradeSheet = false
st.furnaceUpgradeSheetWait = 0
tracker.furnaceUpgradeSheetNoAction = true
if type(onBusy) == "function" then
onBusy()
end
st.exitTicks = 0
st.exitLoops = 0
return sExit
end
r.heartbeat("furnace_upgrade_sheet_wait")
r.sleep(450)
return
end
if st.furnitureDrawerTaps < 3 then
for _, furnCta in ipairs({
"btn_furniture_upgrade_blue",
"btn_furniture_build_blue",
"btn_furniture_next_blue",
}) do
if anchors[furnCta] then
local px, py, m = r.find(furnCta, { quiet = true })
if px and not (tracker.isSameSpot(furnCta, px, py) and tracker.streak >= 2) then
st.furnitureDrawerTaps = st.furnitureDrawerTaps + 1
st.missTicks = 0
st.recoveryTries = 0
st.speedupOpened = false
st.justFinishedSpeedup = false
st.justStartedPrereqBuild = true
st.triedFurnaceFirst = false
st.jumpedViaQuickQueue = false
tracker.cameraCenteredOnBuilding = true
tracker.tapMatch(r, anchors, furnCta, px, py, m, delay + 550)
r.trace("furnace_climb_cta", { anchor = furnCta, furnitureTaps = st.furnitureDrawerTaps })
return
end
end
end
end
if inFurnDrawer then
r.trace("furnace_climb_furniture_drawer_exit", { furnitureTaps = st.furnitureDrawerTaps })
if type(onBusy) == "function" then
onBusy()
end
st.exitTicks = 0
st.exitLoops = 0
return sExit
end
if (st.justStartedPrereqBuild or st.justFinishedSpeedup or st.jumpedViaQuickQueue)
and nav.isInCity(r, anchors) and not hasAnyBuildUi(r) then
if st.jumpedViaQuickQueue and (st.jumpSettleTicks or 0) < 1 then
st.jumpSettleTicks = (st.jumpSettleTicks or 0) + 1
r.sleep(450)
return
end
if tryTapGuideHandOrRadialUpgrade(r, "furnace_climb_pre_center_guide") then
return
end
local tapY = tracker.cameraCenteredOnFurnace and 1450 or 1560
local reason = st.jumpedViaQuickQueue and "select_after_quick_queue"
or (st.justFinishedSpeedup and "reselect_after_speedup" or "select_upgrading_prereq")
st.justStartedPrereqBuild = false
st.justFinishedSpeedup = false
st.jumpedViaQuickQueue = false
st.jumpSettleTicks = 0
st.missTicks = 0
r.trace("furnace_climb_select_building", { reason = reason, tapY = tapY })
r.tap(720, tapY, { attach = "center", label = reason, afterMs = delay + 550 })
return
end
if nav.isInCity(r, anchors) then
st.furnitureDrawerTaps = 0
st.recoveryTries = 0
st.missTicks = st.missTicks + 1
if st.missTicks >= 2 then
local upgradesDelta = (summary and (summary.cityUpgradesStarted or 0) or 0) - (st.startCityUpgrades or 0)
if upgradesDelta <= 0 and ((st.emptySpeedupCloses or 0) >= 1 or (st.quickQueueJumps or 0) >= 2) then
tracker.furnaceBusyWaitingSpeedup = true
r.trace("furnace_climb_speedup_empty_yield", {
reason = "reopen_suppressed",
jumps = st.quickQueueJumps or 0,
closes = st.emptySpeedupCloses or 0,
})
r.trace("furnace_climb_queue_busy", { exhausted = true, reason = "speedup_empty_yield", source = "reopen_suppressed" })
if type(onBusy) == "function" then
onBusy()
end
return finish(r, "furnace_climb_speedup_empty_yield")
end
st.missTicks = 0
st.openPhase = 0
st.speedupOpened = false
r.trace("furnace_climb_loop_reopen", { steps = st.steps })
return sOpen
end
return
end
st.missTicks = st.missTicks + 1
if st.missTicks >= 2 then
st.recoveryTries = st.recoveryTries + 1
if st.recoveryTries <= 2 and nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
st.missTicks = 0
local rsn = tracker.lastBackOrCloseReason
if rsn == "close_speedup_modal" then
st.emptySpeedupCloses = (st.emptySpeedupCloses or 0) + 1
tracker.furnaceBusyWaitingSpeedup = true
r.trace("furnace_climb_speedup_empty_yield", {
reason = "close_speedup_modal",
jumps = st.quickQueueJumps or 0,
closes = st.emptySpeedupCloses,
})
r.trace("furnace_climb_queue_busy", { exhausted = true, reason = "speedup_empty_yield", source = "close_speedup_modal" })
if type(onBusy) == "function" then
onBusy()
end
st.exitTicks = 0
return sExit
end
if rsn == "close_upgrade_modal" or rsn == "exit_subscreen_back_arrow" or rsn == "exit_intel_back_arrow" then
st.consecutiveModalNoAction = st.consecutiveModalNoAction + 1
if st.consecutiveModalNoAction >= 2 then
st.consecutiveModalNoAction = 0
r.resetStagnation()
if type(onBusy) == "function" then
onBusy()
end
r.trace("furnace_climb_done", { reason = "modal_no_action_yield", closeReason = rsn, steps = st.steps })
st.exitTicks = 0
return sExit
end
end
return
end
if type(onBusy) == "function" then
onBusy()
end
st.exitTicks = 0
st.exitLoops = 0
return sExit
end
if st.missTicks >= 4 then
st.exitTicks = 0
st.exitLoops = 0
return sExit
end
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
if not st.clearedExitRadial and not nav.hasQuickQueueTab(r, anchors) then
st.clearedExitRadial = true
r.tap(640, 520, { attach = "top", label = "furnace_exit_clear_radial", afterMs = delay + 350 })
return
end
local doneReason = (st.speedupsExhaustedExit and "furnace_climb_speedup_empty_yield")
or (tracker.furnaceResourcesExhausted and "resources_exhausted")
or (tracker.furnaceUpgradeSheetNoAction and "furnace_upgrade_sheet_no_action")
or "exited_to_city"
tracker.furnaceResourcesExhausted = false
return finish(r, doneReason)
end
st.exitLoops = st.exitLoops + 1
if st.exitLoops >= 10 then
return finish(r, "exit_loop_cap")
end
if st.exitLoops == 6 then
r.key("back", { afterMs = delay + 450 })
return
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
st.exitTicks = 0
return
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks >= 6 then
return finish(r, "exit_timeout")
end
end)
return sOpen
end
function M.registerWorldGatherFlow(rt, tracker, anchors, opts)
return modGather.registerWorldGatherFlow(rt, tracker, anchors, opts)
end
function M.registerChiefOrderFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "chief_order"
local nextState = opts.nextState
local summary = opts.summary
local onEmptyVisit = opts.onEmptyVisit
local maxEnacts = tonumber(opts.maxEnacts) or 4
local isConstructionBusyFn = opts.isConstructionBusy
local delay = tracker.actionDelayMs
local sEnter = prefix .. "_enter"
local sShelf = prefix .. "_shelf"
local sDetail = prefix .. "_detail"
local sExit = prefix .. "_exit"
local st = {
enterTicks = 0,
shelfTicks = 0,
detailTicks = 0,
exitTicks = 0,
backSettleTicks = 0,
triedRush = false,
triedInstantProd = false,
triedFestivities = false,
triedEfficientWork = false,
activeOrder = "",
enactedOnCurrent = false,
enactedCount = 0,
}
local function resetFlow()
st.enterTicks = 0
st.shelfTicks = 0
st.detailTicks = 0
st.exitTicks = 0
st.backSettleTicks = 0
st.triedRush = false
st.triedInstantProd = false
st.triedFestivities = false
st.triedEfficientWork = false
st.activeOrder = ""
st.enactedOnCurrent = false
st.enactedCount = 0
end
local function isConstructionBusy()
if type(isConstructionBusyFn) == "function" then
return isConstructionBusyFn() == true
end
return tracker.furnaceBusyWaitingSpeedup == true
end
local function hasOrderDetail(r)
return (anchors.chief_order_rush_build_detail and r.exists("chief_order_rush_build_detail", { quiet = true }))
or (anchors.chief_order_instant_prod_detail and r.exists("chief_order_instant_prod_detail", { quiet = true }))
or (anchors.chief_order_festivities_detail and r.exists("chief_order_festivities_detail", { quiet = true }))
or (anchors.chief_order_efficient_work_detail and r.exists("chief_order_efficient_work_detail", { quiet = true }))
end
local function finishFlow(r, reason)
local wasEmpty = (st.enactedCount == 0)
r.trace("chief_order_done", {
reason = reason or "complete",
enacted = st.enactedCount > 0,
enactedCount = st.enactedCount,
order = st.activeOrder,
})
if wasEmpty and type(onEmptyVisit) == "function" then
onEmptyVisit(r, reason or "complete")
end
resetFlow()
tracker.resetStreak()
if nextState then return nextState end
r.succeed(reason or "chief_order_complete")
end
rt.state(sEnter, function(r)
if hasOrderDetail(r) then
st.detailTicks = 0
return sDetail
end
if anchors.chief_orders_screen_marker and r.exists("chief_orders_screen_marker", { quiet = true }) then
st.shelfTicks = 0
return sShelf
end
if nav.isInCity(r, anchors)
and ((anchors.hud_btn_chief_orders_red and r.tapAnchor("hud_btn_chief_orders_red", { quiet = true, afterMs = delay + 750 }))
or (anchors.hud_btn_chief_orders and r.tapAnchor("hud_btn_chief_orders", { quiet = true, afterMs = delay + 750 }))) then
st.enterTicks = 0
st.shelfTicks = 0
r.trace("chief_order_open_shelf", {})
return sShelf
end
st.enterTicks = st.enterTicks + 1
if st.enterTicks >= 3 then
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sShelf, function(r)
if st.enactedCount >= maxEnacts then
st.exitTicks = 0
return sExit
end
if hasOrderDetail(r) then
st.detailTicks = 0
return sDetail
end
if anchors.chief_orders_screen_marker and r.exists("chief_orders_screen_marker", { quiet = true }) then
if not st.triedRush and not isConstructionBusy() and anchors.chief_order_rush_build_ready
and r.tapAnchor("chief_order_rush_build_ready", { quiet = true, afterMs = delay + 750 }) then
st.triedRush = true
st.activeOrder = "rush_build"
st.enactedOnCurrent = false
st.detailTicks = 0
r.resetStagnation()
r.trace("chief_order_select_rush_build", {})
return sDetail
end
if not st.triedInstantProd and anchors.chief_order_instant_prod_ready
and r.tapAnchor("chief_order_instant_prod_ready", { quiet = true, afterMs = delay + 750 }) then
st.triedInstantProd = true
st.activeOrder = "instant_prod"
st.enactedOnCurrent = false
st.detailTicks = 0
r.resetStagnation()
r.trace("chief_order_select_instant_prod", {})
return sDetail
end
if not st.triedEfficientWork and anchors.chief_order_efficient_work_ready
and r.tapAnchor("chief_order_efficient_work_ready", { quiet = true, afterMs = delay + 750 }) then
st.triedEfficientWork = true
st.activeOrder = "efficient_work"
st.enactedOnCurrent = false
st.detailTicks = 0
r.resetStagnation()
r.trace("chief_order_select_efficient_work", {})
return sDetail
end
if not st.triedFestivities and anchors.chief_order_festivities_ready
and r.tapAnchor("chief_order_festivities_ready", { quiet = true, afterMs = delay + 750 }) then
st.triedFestivities = true
st.activeOrder = "festivities"
st.enactedOnCurrent = false
st.detailTicks = 0
r.resetStagnation()
r.trace("chief_order_select_festivities", {})
return sDetail
end
r.trace("chief_order_none_ready", {
enactedCount = st.enactedCount,
constructionBusy = isConstructionBusy(),
triedRush = st.triedRush,
triedInstantProd = st.triedInstantProd,
triedFestivities = st.triedFestivities,
triedEfficientWork = st.triedEfficientWork,
})
st.exitTicks = 0
return sExit
end
st.shelfTicks = st.shelfTicks + 1
if st.shelfTicks >= 4 then
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sDetail, function(r)
if (anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }))
or (not nav.isOnCityOrWorldHud(r, anchors)
and anchors.modal_shortage_close_x and r.exists("modal_shortage_close_x", { quiet = true }))
or (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true })) then
nav.tryBackOrClose(r, tracker, { anchors = anchors })
r.trace("chief_order_zero_diamond_abort", {})
st.exitTicks = 0
return sExit
end
if anchors.chief_orders_screen_marker and r.exists("chief_orders_screen_marker", { quiet = true }) then
st.shelfTicks = 0
return sShelf
end
if hasOrderDetail(r) then
local enactedNow = false
if not st.enactedOnCurrent then
if anchors.btn_chief_order_enact_blue
and r.tapAnchor("btn_chief_order_enact_blue", { quiet = true, afterMs = delay + 1400 }) then
enactedNow = true
elseif anchors.btn_chief_order_enact_star_blue
and r.tapAnchor("btn_chief_order_enact_star_blue", { quiet = true, afterMs = delay + 1400 }) then
enactedNow = true
elseif anchors.btn_chief_order_enact_50k_star_blue
and r.tapAnchor("btn_chief_order_enact_50k_star_blue", { quiet = true, afterMs = delay + 1400 }) then
enactedNow = true
elseif anchors.btn_chief_order_enact_festivities_blue
and r.tapAnchor("btn_chief_order_enact_festivities_blue", { quiet = true, afterMs = delay + 1400 }) then
enactedNow = true
end
end
if enactedNow then
st.enactedOnCurrent = true
st.enactedCount = st.enactedCount + 1
r.resetStagnation()
if summary then
summary.chiefOrdersEnacted = (summary.chiefOrdersEnacted or 0) + 1
end
local orderTag = st.activeOrder ~= "" and st.activeOrder or "chief_order"
r.trace("chief_order_enacted", {
order = orderTag,
count = summary and summary.chiefOrdersEnacted or st.enactedCount,
visitCount = st.enactedCount,
})
if st.enactedCount >= maxEnacts then
st.exitTicks = 0
return sExit
end
st.detailTicks = 0
return
end
if not st.enactedOnCurrent then
r.trace("chief_order_enact_unavailable", { order = st.activeOrder, enactedCount = st.enactedCount })
end
if anchors.btn_top_left_back_arrow
and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 500 }) then
st.shelfTicks = 0
return sShelf
end
st.exitTicks = 0
return sExit
end
st.detailTicks = st.detailTicks + 1
if st.detailTicks >= 3 then
st.shelfTicks = 0
return sShelf
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return finishFlow(r, st.enactedCount > 0 and "chief_order_enacted" or "chief_order_checked")
end
if st.backSettleTicks > 0 and not nav.isOnCityOrWorldHud(r, anchors) then
st.backSettleTicks = st.backSettleTicks - 1
r.heartbeat("chief_order_city_return_settle")
r.sleep(450)
return
end
if nav.tryTapSubscreenTutorialHand(r, tracker, anchors) then
st.exitTicks = 0
return
end
if nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "chief_order_exit_back_arrow" }) then
st.backSettleTicks = 3
st.exitTicks = 0
return
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
st.backSettleTicks = 2
st.exitTicks = 0
return
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks == 4 or st.exitTicks == 7 then
r.key("back", { afterMs = delay + 550 })
r.resetStagnation()
st.backSettleTicks = 3
return
end
if st.exitTicks >= 10 then
return finishFlow(r, "chief_order_exit_timeout")
end
r.sleep(450)
end)
return sEnter
end
function M.registerSurvivorsFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "loop_survivors"
local nextState = opts.nextState
local summary = opts.summary
local onEmptyVisit = opts.onEmptyVisit
local onNoVacancy = opts.onNoVacancy
local onArrivalAccepted = opts.onArrivalAccepted
local delay = tracker.actionDelayMs
local sEnter = prefix .. "_enter"
local sArrive = prefix .. "_arrive"
local sAssign = prefix .. "_assign"
local sExit = prefix .. "_exit"
local PLUS_ROWS_PAGE1 = {
{ x = 1295, dy = 762, name = "coal_mine" },
{ x = 1295, dy = 1016, name = "hunter_hut" },
{ x = 1295, dy = 1265, name = "iron_mine" },
{ x = 1295, dy = 252, name = "cookhouse" },
{ x = 1295, dy = 508, name = "clinic" },
}
local PLUS_ROWS_PAGE2 = {
{ x = 1295, dy = 762, name = "lower_row_3" },
{ x = 1295, dy = 1016, name = "lower_row_4" },
{ x = 1295, dy = 1265, name = "lower_row_5" },
}
local st = {
enterTicks = 0,
waitTicks = 0,
arriveWaitTicks = 0,
arriveAcceptTapped = false,
acceptedArrival = false,
introDismissed = false,
rowIdx = 1,
rowTapCount = 0,
scrolled = false,
assignTaps = 0,
exitTicks = 0,
exitReason = nil,
}
local function resetFlow()
st.enterTicks = 0
st.waitTicks = 0
st.arriveWaitTicks = 0
st.arriveAcceptTapped = false
st.acceptedArrival = false
st.introDismissed = false
st.rowIdx = 1
st.rowTapCount = 0
st.scrolled = false
st.assignTaps = 0
st.exitTicks = 0
st.exitReason = nil
end
local function resolvePanelScale(r, m)
local ms = m and tonumber(m.scaleX)
if ms and ms > 0 then
return ms
end
local sx = select(1, r.getScale())
return (tonumber(sx) and sx > 0) and sx or 1.0
end
local function hasVacancyDot(r)
return (anchors.signal_hud_survivor_vacant_glow and r.exists("signal_hud_survivor_vacant_glow", { quiet = true }))
or (anchors.signal_hud_survivor_vacant and r.exists("signal_hud_survivor_vacant", { quiet = true }))
or false
end
local function hasArriveCard(r)
return (anchors.signal_hud_survivor_arrive_card and r.exists("signal_hud_survivor_arrive_card", { quiet = true }))
or false
end
local function finishFlow(r, reason, didProgress)
local finalReason = st.exitReason or reason or "survivors_complete"
local wasEmpty = (not didProgress and not st.acceptedArrival and finalReason ~= "survivors_full" and finalReason ~= "survivors_all_assigned")
resetFlow()
tracker.resetStreak()
if finalReason == "survivors_no_vacancy" and type(onNoVacancy) == "function" then
onNoVacancy(r, finalReason)
elseif wasEmpty and type(onEmptyVisit) == "function" then
onEmptyVisit(r, finalReason)
end
if nextState then
return nextState
end
r.succeed(finalReason)
end
rt.state(sEnter, function(r)
if anchors.modal_survivor_arrive_banner
and r.exists("modal_survivor_arrive_banner", { quiet = true }) then
st.enterTicks = 0
st.arriveWaitTicks = 0
return sArrive
end
if anchors.survivors_panel_overview_marker
and r.exists("survivors_panel_overview_marker", { quiet = true }) then
st.enterTicks = 0
st.waitTicks = 0
return sAssign
end
if nav.isInCity(r, anchors) then
if not st.acceptedArrival and anchors.signal_hud_survivor_arrive_card
and r.tapAnchor("signal_hud_survivor_arrive_card", { quiet = true, afterMs = delay + 750 }) then
r.resetStagnation()
st.enterTicks = 0
st.arriveWaitTicks = 0
st.arriveAcceptTapped = false
r.trace("hud_survivor_arrive_card", { anchor = "signal_hud_survivor_arrive_card" })
return sArrive
end
for _, sigKey in ipairs({ "signal_hud_survivor_vacant_glow", "signal_hud_survivor_vacant" }) do
if anchors[sigKey] and r.tapAnchor(sigKey, { quiet = true, afterMs = delay + 750 }) then
r.resetStagnation()
st.enterTicks = 0
st.waitTicks = 0
r.trace("hud_survivor_vacant_alert", { anchor = sigKey })
return sAssign
end
end
if st.acceptedArrival then
if not hasArriveCard(r) then
r.trace("hud_survivor_arrive_cleared", {})
end
return finishFlow(r, "survivors_arrival_accepted", true)
end
r.trace("hud_survivor_full_verified", {})
r.trace("survivors_all_assigned", { reason = "no_vacant_dot" })
return finishFlow(r, "survivors_all_assigned", false)
end
st.enterTicks = st.enterTicks + 1
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
return
end
if st.enterTicks >= 4 then
st.exitTicks = 0
return sExit
end
r.sleep(400)
end)
rt.state(sArrive, function(r)
local bx, by, bm = nil, nil, nil
if anchors.modal_survivor_arrive_banner then
bx, by, bm = r.find("modal_survivor_arrive_banner", { quiet = true })
end
if bx then
st.arriveWaitTicks = 0
if not st.arriveAcceptTapped then
local s = resolvePanelScale(r, bm)
local tapSource = "btn_welcome_survivors_blue"
local tapped = anchors.btn_welcome_survivors_blue
and r.tapAnchor("btn_welcome_survivors_blue", { quiet = true, afterMs = delay + 750 })
if not tapped then
tapSource = "arrive_banner_relative_accept"
r.tap(math.floor(720 * s + 0.5), math.floor(by + 1590 * s + 0.5), {
raw = true,
label = "survivors_arrival_accept_blue",
afterMs = delay + 750,
})
end
st.arriveAcceptTapped = true
st.acceptedArrival = true
r.resetStagnation()
if summary then
summary.survivorsAssigned = (summary.survivorsAssigned or 0) + 1
end
r.trace("survivor_accepted", { source = tapSource })
r.trace("survivors_arrival_accepted", { source = tapSource })
if type(onArrivalAccepted) == "function" then
onArrivalAccepted(r)
end
return
end
st.arriveWaitTicks = st.arriveWaitTicks + 1
if st.arriveWaitTicks >= 3 then
st.exitReason = "survivors_arrival_accepted"
st.exitTicks = 0
return sExit
end
r.sleep(450)
return
end
if tracker.survivorsJustAccepted then
tracker.survivorsJustAccepted = false
st.arriveAcceptTapped = true
st.acceptedArrival = true
if summary then
summary.survivorsAssigned = (summary.survivorsAssigned or 0) + 1
end
r.trace("survivors_arrival_accepted", { source = "welcome_modal_interrupt_sync" })
if type(onArrivalAccepted) == "function" then
onArrivalAccepted(r)
end
end
if st.arriveAcceptTapped and nav.isInCity(r, anchors) then
if not hasArriveCard(r) then
r.trace("hud_survivor_arrive_cleared", {})
end
if hasVacancyDot(r) then
st.enterTicks = 0
st.waitTicks = 0
return sEnter
end
return finishFlow(r, "survivors_arrival_accepted", true)
end
st.arriveWaitTicks = st.arriveWaitTicks + 1
r.heartbeat("survivors_arrive_wait")
if st.arriveWaitTicks >= 6 then
st.exitReason = st.acceptedArrival and "survivors_arrival_accepted" or "survivors_arrive_timeout"
st.exitTicks = 0
return sExit
end
r.sleep(450)
end)
rt.state(sAssign, function(r)
local mx, my, m = nil, nil, nil
if anchors.survivors_panel_overview_marker then
mx, my, m = r.find("survivors_panel_overview_marker", { quiet = true })
end
if not mx then
st.waitTicks = st.waitTicks + 1
r.heartbeat("survivors_panel_wait")
if st.waitTicks >= 6 then
st.exitReason = st.acceptedArrival and "survivors_arrival_accepted" or "survivors_panel_timeout"
st.exitTicks = 0
return sExit
end
r.sleep(450)
return
end
st.waitTicks = 0
local s = resolvePanelScale(r, m)
if not st.introDismissed then
st.introDismissed = true
r.tap(math.floor(720 * s + 0.5), math.floor(my + 0.5), {
raw = true,
label = "survivors_dismiss_intro_tip",
afterMs = delay + 350,
})
return
end
local rows = st.scrolled and PLUS_ROWS_PAGE2 or PLUS_ROWS_PAGE1
if st.rowIdx <= #rows then
local row = rows[st.rowIdx]
r.resetStagnation()
r.tap(math.floor(row.x * s + 0.5), math.floor(my + row.dy * s + 0.5), {
raw = true,
label = "survivors_assign_plus_" .. row.name,
afterMs = 320,
})
st.assignTaps = st.assignTaps + 1
st.rowTapCount = st.rowTapCount + 1
if st.rowTapCount >= 2 then
st.rowIdx = st.rowIdx + 1
st.rowTapCount = 0
end
return
end
if not st.scrolled then
st.scrolled = true
st.rowIdx = 1
st.rowTapCount = 0
r.swipe(
math.floor(720 * s + 0.5),
math.floor(my + 1080 * s + 0.5),
math.floor(720 * s + 0.5),
math.floor(my + 280 * s + 0.5),
500,
{ raw = true }
)
r.sleep(500)
r.trace("survivors_list_scrolled", { assignTaps = st.assignTaps })
return
end
if summary then
summary.survivorsAssigned = (summary.survivorsAssigned or 0) + 1
end
r.trace("survivors_assigned", { taps = st.assignTaps, pages = 2 })
st.exitReason = "survivors_assigned"
st.exitTicks = 0
return sExit
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
if st.acceptedArrival and not hasArriveCard(r) then
r.trace("hud_survivor_arrive_cleared", {})
end
local stillVacant = hasVacancyDot(r)
if not stillVacant then
r.trace("hud_survivor_full_verified", {})
r.trace("survivors_all_assigned", { afterAssign = st.assignTaps > 0 })
elseif st.assignTaps > 0 then
r.trace("survivors_no_vacancy", { taps = st.assignTaps })
st.exitReason = "survivors_no_vacancy"
end
return finishFlow(r, st.exitReason or "survivors_complete", st.assignTaps > 0 or st.acceptedArrival)
end
local bx, by, bm = nil, nil, nil
if anchors.modal_survivor_arrive_banner then
bx, by, bm = r.find("modal_survivor_arrive_banner", { quiet = true })
end
if bx then
local s = resolvePanelScale(r, bm)
st.exitTicks = st.exitTicks + 1
if st.exitTicks <= 2 then
r.tap(math.floor(720 * s + 0.5), math.floor(120 * s + 0.5), {
raw = true,
label = "survivors_arrive_dismiss_mask",
afterMs = delay + 450,
})
return
end
r.key("back", { afterMs = delay + 550 })
return
end
local mx, my, m = nil, nil, nil
if anchors.survivors_panel_overview_marker then
mx, my, m = r.find("survivors_panel_overview_marker", { quiet = true })
end
if mx then
local s = resolvePanelScale(r, m)
st.exitTicks = st.exitTicks + 1
if st.exitTicks <= 2 then
r.tap(math.floor(1372 * s + 0.5), math.floor(my - 314 * s + 0.5), {
raw = true,
label = "survivors_panel_close_x",
afterMs = delay + 450,
})
return
end
r.key("back", { afterMs = delay + 550 })
return
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
return
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks >= 6 then
return finishFlow(r, st.exitReason or "survivors_exit_timeout", st.assignTaps > 0 or st.acceptedArrival)
end
r.sleep(400)
end)
return sEnter
end
return M
end
package.loaded["whiteout.mod_guide"] = nil
package.preload["whiteout.mod_guide"] = function(...)
local nav = require("whiteout.common_nav")
local modHero = require("whiteout.mod_hero")
local modExplore = require("whiteout.mod_exploration")
local modCityOps = require("whiteout.mod_city_ops")
local M = {}
function M.register(rt, tracker, anchors, opts)
opts = opts or {}
local delay = tracker.actionDelayMs
local exploreState = opts.exploreState or "exploration_battle"
local returnState = opts.returnState
local summary = opts.summary
local onConstructionBusy = opts.onConstructionBusy
local onYield = opts.onYield
local budgetRounds = tonumber(opts.budgetRounds) or 12
local guideRounds = 0
local centerTapTries = 0
local headerUpgradeTries = 0
local headerUpgradeSettleTicks = 0
local chapterMissTicks = 0
local consecutiveRecoveryBounces = 0
local drawerHandTapped = false
local waitExiting = false
local waitExitTicks = 0
local speedupTried = false
local function maybeYield(r, reason)
if not returnState then
return nil
end
guideRounds = 0
centerTapTries = 0
headerUpgradeTries = 0
headerUpgradeSettleTicks = 0
chapterMissTicks = 0
consecutiveRecoveryBounces = 0
drawerHandTapped = false
waitExiting = false
waitExitTicks = 0
speedupTried = false
tracker.inSpeedupModal = false
tracker.guideKeyRecruits = 0
tracker.guidePendingKeyConfirm = false
tracker.worldSearchTapCount = 0
tracker.worldSearchStuck = false
tracker.worldOverlayDismissTries = 0
tracker._furnaceSheetSettleRound = nil
tracker.getMoreExhausted = false
tracker._pendingUpgradeConfirm = false
tracker.resetStreak()
tracker.noActionRounds = 0
if type(onYield) == "function" then
onYield(r, reason)
end
r.trace("guide_yield", { reason = reason, target = returnState })
return returnState
end
local function tryFurnitureAction(r, inFurnitureDrawer)
local px, py, m = r.find("btn_furniture_upgrade_blue", { quiet = true })
if px then
if not (tracker.isSameSpot("btn_furniture_upgrade_blue", px, py) and tracker.streak >= 5) then
drawerHandTapped = false
r.resetStagnation()
tracker.tapMatch(r, anchors, "btn_furniture_upgrade_blue", px, py, m, delay + 250)
return true
end
end
px, py, m = r.find("btn_furniture_build_blue", { quiet = true })
if px then
if not (tracker.isSameSpot("btn_furniture_build_blue", px, py) and tracker.streak >= 5) then
drawerHandTapped = false
r.resetStagnation()
tracker.tapMatch(r, anchors, "btn_furniture_build_blue", px, py, m, delay + 250)
return true
end
end
if inFurnitureDrawer and anchors.btn_furniture_build_blue_720p then
px, py, m = r.find("btn_furniture_build_blue_720p", { quiet = true })
if px then
if not (tracker.isSameSpot("btn_furniture_build_blue_720p", px, py) and tracker.streak >= 5) then
drawerHandTapped = false
r.resetStagnation()
tracker.tapMatch(r, anchors, "btn_furniture_build_blue_720p", px, py, m, delay + 250)
return true
end
end
end
px, py, m = r.find("btn_furniture_action_blue", { quiet = true })
if px then
if not (tracker.isSameSpot("btn_furniture_action_blue", px, py) and tracker.streak >= 4) then
drawerHandTapped = false
r.resetStagnation()
tracker.tapMatch(r, anchors, "btn_furniture_action_blue", px, py, m, delay + 200)
return true
end
end
px, py, m = r.find("btn_furniture_next_blue", { quiet = true })
if px then
if not (tracker.isSameSpot("btn_furniture_next_blue", px, py) and tracker.streak >= 3) then
drawerHandTapped = false
r.resetStagnation()
tracker.tapMatch(r, anchors, "btn_furniture_next_blue", px, py, m, delay + 150)
return true
end
end
return false
end
rt.state("follow_guide", function(r)
if returnState then
guideRounds = guideRounds + 1
end
if tracker.builderQueueFull then
tracker.builderQueueFull = false
nav.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true })
if type(onConstructionBusy) == "function" then
onConstructionBusy(r)
end
if returnState then
return maybeYield(r, "builder_queue_full")
end
return "wait_construction"
end
local onHeroList = (anchors.btn_hero_recruit_entry and r.exists("btn_hero_recruit_entry", { quiet = true }))
or (anchors.btn_hero_recruit_entry_right and r.exists("btn_hero_recruit_entry_right", { quiet = true }))
or (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
or (anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
or (anchors.hero_card_recruitable_green and r.exists("hero_card_recruitable_green", { quiet = true }))
local onBarracksScreen = (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
or (anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }))
or (anchors.btn_troop_train_blue and r.exists("btn_troop_train_blue", { quiet = true }))
local hasSpeedupOnlySheet = not onHeroList and not onBarracksScreen and not nav.isOnCityOrWorldHud(r, anchors)
and (anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }))
if not onBarracksScreen and (r.exists("btn_instant_finish_diamond_bottom", { quiet = true })
or r.exists("icon_upgrade_cancel_red", { quiet = true })
or hasSpeedupOnlySheet) then
waitExiting = false
waitExitTicks = 0
speedupTried = false
tracker.inSpeedupModal = false
tracker.resetStreak()
tracker.noActionRounds = 0
tracker.waitTicks = 0
return "wait_construction"
end
local isEmptySpeedupPrompt = anchors.modal_speedup_empty_prompt
and r.exists("modal_speedup_empty_prompt", { quiet = true })
local hasSpeedupModalOpen = not nav.isOnCityOrWorldHud(r, anchors)
and not onHeroList and not onBarracksScreen
and (isEmptySpeedupPrompt
or (((anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }))
or (anchors.btn_speedup_use_blue and r.exists("btn_speedup_use_blue", { quiet = true }))
or (anchors.btn_speedup_oneclick_blue and r.exists("btn_speedup_oneclick_blue", { quiet = true })))
and ((anchors.modal_upgrade_close_x and r.exists("modal_upgrade_close_x", { quiet = true }))
or (anchors.modal_wilderness_explore_close_x and r.exists("modal_wilderness_explore_close_x", { quiet = true })))))
if hasSpeedupModalOpen then
if nav.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true }) then
if tracker.lastBackOrCloseReason == "close_speedup_modal"
and tracker.lastBackOrCloseOutcome ~= "settle" then
if type(onConstructionBusy) == "function" then
onConstructionBusy(r)
end
r.resetStagnation()
if returnState then
return maybeYield(r, "construction_busy_speedup_modal")
end
waitExiting = false
waitExitTicks = 0
speedupTried = false
tracker.inSpeedupModal = false
tracker.resetStreak()
tracker.noActionRounds = 0
tracker.waitTicks = 0
return "wait_construction"
end
return
end
end
if not nav.isOnCityOrWorldHud(r, anchors)
and anchors.modal_shortage_close_x and r.exists("modal_shortage_close_x", { quiet = true }) then
tracker.needResourceRefill = true
r.tapAnchor("modal_shortage_close_x", { quiet = true, afterMs = delay + 400 })
r.trace("guide_resource_shortage", {})
if returnState then
return maybeYield(r, "resource_shortage_refill")
end
return
end
if tracker.getMoreExhausted then
tracker.getMoreExhausted = false
tracker.needResourceRefill = true
if not nav.isOnCityOrWorldHud(r, anchors) then
if anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 450 }) then
r.trace("recovery", { reason = "guide_shortage_close_upgrade_modal" })
elseif anchors.btn_furnace_sheet_back and r.tapAnchor("btn_furnace_sheet_back", { quiet = true, afterMs = delay + 450 }) then
r.trace("recovery", { reason = "guide_shortage_close_furnace_sheet" })
elseif anchors.btn_furnace_sheet_back_720p and r.tapAnchor("btn_furnace_sheet_back_720p", { quiet = true, afterMs = delay + 450 }) then
r.trace("recovery", { reason = "guide_shortage_close_furnace_sheet_720p" })
end
end
r.resetStagnation()
r.trace("guide_resource_shortage", { source = "get_more_exhausted" })
if returnState then
return maybeYield(r, "resource_shortage_refill")
end
return
end
if (anchors.explore_battle_defeat_banner and r.exists("explore_battle_defeat_banner", { quiet = true }))
or (anchors.explore_battle_defeat_return_city and r.exists("explore_battle_defeat_return_city", { quiet = true })) then
if not (anchors.explore_battle_defeat_banner and r.tapAnchor("explore_battle_defeat_banner", { quiet = true, afterMs = delay + 750 }))
and not (anchors.explore_battle_defeat_return_city and r.tapAnchor("explore_battle_defeat_return_city", { quiet = true, afterMs = delay + 750 })) then
r.tapAnchor("btn_confirm_blue", { quiet = true, afterMs = delay + 750 })
end
r.resetStagnation()
local targetUntil = os.time() + 300
local curDefeatUntil = tonumber(nav.persistGet(r, "explore_defeat_until_ts")) or 0
if curDefeatUntil < targetUntil then
nav.persistSet(r, "explore_defeat_until_ts", targetUntil)
curDefeatUntil = targetUntil
end
tracker.exploreDefeated = false
tracker.inExploreCombat = false
r.trace("guide_explore_defeat_cooldown", { source = "follow_guide_defeat_banner", cooldownSec = math.max(0, curDefeatUntil - os.time()) })
if returnState then
return maybeYield(r, "explore_defeat_cooldown")
end
return
end
local persistedDefeatUntil = tonumber(nav.persistGet(r, "explore_defeat_until_ts"))
local exploreDefeatCooling = type(persistedDefeatUntil) == "number"
and os.time() < persistedDefeatUntil
if tracker.exploreDefeated or exploreDefeatCooling then
local onExploreUi = (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
or (anchors.btn_explore_battle and r.exists("btn_explore_battle", { quiet = true }))
or (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
if onExploreUi then
r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 })
r.trace("guide_explore_defeat_exit", { remainingSec = exploreDefeatCooling and (persistedDefeatUntil - os.time()) or 300 })
if returnState then
return maybeYield(r, "explore_defeat_cooldown")
end
return
end
if returnState then
return maybeYield(r, "explore_defeat_cooldown")
end
end
if returnState and guideRounds > budgetRounds and (tracker.arenaCombatWait or 0) <= 0 then
local hasHand = r.exists("tutorial_hand_dl", { quiet = true })
or r.exists("tutorial_hand_dr", { quiet = true })
or (anchors.tutorial_hand_down and r.exists("tutorial_hand_down", { quiet = true }))
or (anchors.tutorial_hand_ul and r.exists("tutorial_hand_ul", { quiet = true }))
if not hasHand or guideRounds >= budgetRounds + 6 then
return maybeYield(r, "budget_expired")
end
end
if (tracker.troopTrainingBusy == true or tracker.speedupsExhausted == true)
and ((anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }))
or (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true })
and not (anchors.btn_troop_train_blue and r.exists("btn_troop_train_blue", { quiet = true })))) then
tracker.troopTrainingBusy = false
if anchors.btn_top_left_back_arrow then
r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 })
end
r.resetStagnation()
if returnState then
return maybeYield(r, "troop_training_busy")
end
return
end
local onWorldBeastSearchUi = (anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true }))
or (anchors.btn_world_beast_attack_orange and r.exists("btn_world_beast_attack_orange", { quiet = true }))
or (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))
local marchFullUntil = tonumber(nav.persistGet(r, "march_queue_full_until_ts"))
local marchFullCooling = type(marchFullUntil) == "number" and os.time() < marchFullUntil
if tracker.marchQueueFull or (marchFullCooling and onWorldBeastSearchUi) then
tracker.marchQueueFull = false
tracker.worldSearchTapCount = 0
tracker.worldSearchStuck = false
tracker.worldOverlayDismissTries = 0
r.resetStagnation()
r.trace("guide_march_queue_full_yield", { onWorldSearch = onWorldBeastSearchUi })
if anchors.hud_city_btn and r.tapAnchor("hud_city_btn", { quiet = true, afterMs = delay + 1350 }) then
if returnState then
return maybeYield(r, "march_queue_full")
end
return
end
if onWorldBeastSearchUi then
r.tap(720, 620, { attach = "top", label = "dismiss_world_overlay_march_full", afterMs = delay + 400 })
else
nav.tryBackOrClose(r, tracker, { anchors = anchors })
end
if returnState then
return maybeYield(r, "march_queue_full")
end
return
end
local inFurnitureDrawer = anchors.building_tab_furniture_active
and r.exists("building_tab_furniture_active", { quiet = true })
if inFurnitureDrawer then
tracker.cameraCenteredOnFurnace = false
tracker._furnaceSheetSettleRound = nil
if tryFurnitureAction(r, true) then
consecutiveRecoveryBounces = 0
return
end
else
drawerHandTapped = false
end
local onRegularEvents = anchors.events_regular_screen_header
and r.exists("events_regular_screen_header", { quiet = true })
local px, py, m = nil, nil, nil
if not onRegularEvents then
px, py, m = r.find("tutorial_hand_dl", { quiet = true })
if px then
if not (tracker.isSameSpot("tutorial_hand_dl", px, py) and tracker.streak >= 4) then
tracker.tapMatch(r, anchors, "tutorial_hand_dl", px, py, m, delay + 250)
return
end
end
if anchors.tutorial_hand_ul then
px, py, m = r.find("tutorial_hand_ul", { quiet = true })
if px and not (tracker.isSameSpot("tutorial_hand_ul", px, py) and tracker.streak >= 4) then
tracker.tapMatch(r, anchors, "tutorial_hand_ul", px, py, m, delay + 250)
return
end
end
px, py, m = r.find("tutorial_hand_dr", { quiet = true })
if px then
if inFurnitureDrawer and drawerHandTapped then
drawerHandTapped = false
r.trace("recovery", { reason = "furniture_drawer_hand_no_effect" })
nav.tryBackOrClose(r, tracker, { anchors = anchors })
if returnState then
return maybeYield(r, "furniture_drawer_blocked")
end
return
end
if not (tracker.isSameSpot("tutorial_hand_dr", px, py) and tracker.streak >= 4) then
if inFurnitureDrawer then
drawerHandTapped = true
end
tracker.tapMatch(r, anchors, "tutorial_hand_dr", px, py, m, delay + 250)
return
end
end
if anchors.tutorial_hand_down then
px, py, m = r.find("tutorial_hand_down", { quiet = true })
if px then
if not (tracker.isSameSpot("tutorial_hand_down", px, py) and tracker.streak >= 4) then
tracker.tapMatch(r, anchors, "tutorial_hand_down", px, py, m, delay + 250)
return
end
end
end
end
local onChapterBlockedDrawer = inFurnitureDrawer
or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
local hasCorroboratedChapter = not onChapterBlockedDrawer and (
r.exists("btn_claim_green", { quiet = true })
or r.exists("btn_claim_all_green", { quiet = true })
or (r.exists("chapter_header_title", { quiet = true })
and (r.exists("chapter_dialog_close", { quiet = true })
or r.exists("btn_goto_blue", { quiet = true })))
)
if hasCorroboratedChapter then
chapterMissTicks = 0
consecutiveRecoveryBounces = 0
tracker.resetStreak()
tracker.noActionRounds = 0
return "chapter_tasks"
end
if modExplore.isActive(r, anchors, tracker) then
consecutiveRecoveryBounces = 0
tracker.resetStreak()
tracker.noActionRounds = 0
return exploreState
end
if nav.isIntelScreen(r, anchors) then
local hasCompletedIntel = anchors.intel_pin_completed_check
and r.exists("intel_pin_completed_check", { quiet = true })
local intelEmptyTs = math.max(
tonumber(tracker.intelEmptyUntilTs) or 0,
tonumber(nav.persistGet(r, "intel_empty_until_ts")) or 0
)
local intelWaitingRefresh = (not hasCompletedIntel) and os.time() < intelEmptyTs
if returnState then
r.resetStagnation()
if intelWaitingRefresh then
r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 })
return maybeYield(r, "intel_waiting_refresh")
end
return maybeYield(r, "intel_handoff")
end
if hasCompletedIntel then
local ix, iy, im = r.find("intel_pin_completed_check", { quiet = true })
if ix and not (tracker.isSameSpot("intel_pin_completed_check", ix, iy) and tracker.streak >= 3) then
consecutiveRecoveryBounces = 0
r.resetStagnation()
tracker.tapMatch(r, anchors, "intel_pin_completed_check", ix, iy, im, delay + 750)
return
end
end
r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 })
return
end
if returnState and anchors.research_screen_marker
and r.exists("research_screen_marker", { quiet = true }) then
consecutiveRecoveryBounces = 0
r.resetStagnation()
tracker.resetStreak()
return maybeYield(r, "research_screen_handoff")
end
px, py, m = r.find("modal_survivor_arrival_goto", { quiet = true })
if px then
if not (tracker.isSameSpot("modal_survivor_arrival_goto", px, py) and tracker.streak >= 2) then
consecutiveRecoveryBounces = 0
r.trace("recovery", { reason = "shortage_goto_survivor_arrival" })
tracker.tapMatch(r, anchors, "modal_survivor_arrival_goto", px, py, m, delay + 450)
return
end
end
if modHero.tryFreeOrKeyRecruit(r, tracker, anchors, 2) then
consecutiveRecoveryBounces = 0
return
end
if modHero.isOnRecruitScreen(r, anchors) then
tracker.guidePendingKeyConfirm = false
r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 })
r.trace("guide_recruit_no_free_key", { keyRecruits = tracker.guideKeyRecruits or 0 })
if returnState then
return maybeYield(r, "recruit_no_free_key")
end
return
end
if modHero.tryLevelUpRedDot(r, tracker, anchors) then
consecutiveRecoveryBounces = 0
return
end
local onTeamSetup = (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
local onExploreOrHero = (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
or (anchors.btn_explore_battle and r.exists("btn_explore_battle", { quiet = true }))
or (anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true })
and anchors.hero_starup_screen_header and r.exists("hero_starup_screen_header", { quiet = true }))
or (anchors.btn_hero_recruit_entry and r.exists("btn_hero_recruit_entry", { quiet = true }))
or (anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
if not onTeamSetup and not onExploreOrHero then
px, py, m = r.find("btn_build_bottom", { quiet = true })
if px then
if not (tracker.isSameSpot("btn_build_bottom", px, py) and tracker.streak >= 3) then
consecutiveRecoveryBounces = 0
tracker.tapMatch(r, anchors, "btn_build_bottom", px, py, m, delay + 350)
return
end
end
if anchors.btn_build_bottom_v2 then
px, py, m = r.find("btn_build_bottom_v2", { quiet = true })
if px and not (tracker.isSameSpot("btn_build_bottom_v2", px, py) and tracker.streak >= 3) then
consecutiveRecoveryBounces = 0
tracker.tapMatch(r, anchors, "btn_build_bottom_v2", px, py, m, delay + 350)
return
end
end
px, py, m = r.find("btn_upgrade_bottom", { quiet = true })
if px then
if not (tracker.isSameSpot("btn_upgrade_bottom", px, py) and tracker.streak >= 3) then
consecutiveRecoveryBounces = 0
tracker.tapMatch(r, anchors, "btn_upgrade_bottom", px, py, m, delay + 350)
return
end
end
end
local onAnyFurnitureDrawer = inFurnitureDrawer
or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
if onAnyFurnitureDrawer then
tracker.cameraCenteredOnFurnace = false
end
local onFurnaceSheetBack = not onAnyFurnitureDrawer and (
(anchors.btn_furnace_sheet_back and r.exists("btn_furnace_sheet_back", { quiet = true }))
or (anchors.btn_furnace_sheet_back_720p and r.exists("btn_furnace_sheet_back_720p", { quiet = true }))
)
px, py, m = nil, nil, nil
if onAnyFurnitureDrawer and not onFurnaceSheetBack then
px, py, m = r.find("btn_building_header_upgrade", { quiet = true })
end
if px then
if headerUpgradeTries >= 1 and headerUpgradeSettleTicks < 2 then
headerUpgradeSettleTicks = headerUpgradeSettleTicks + 1
r.heartbeat("building_header_upgrade_settle")
r.sleep(650)
return
end
if headerUpgradeTries >= 2 then
headerUpgradeTries = 0
headerUpgradeSettleTicks = 0
if type(onConstructionBusy) == "function" then
onConstructionBusy(r)
end
r.resetStagnation()
if returnState then
return maybeYield(r, "header_upgrade_busy_yield")
end
waitExiting = false
waitExitTicks = 0
speedupTried = false
tracker.inSpeedupModal = false
return "wait_construction"
end
if not (tracker.isSameSpot("btn_building_header_upgrade", px, py) and tracker.streak >= 3) then
centerTapTries = 0
headerUpgradeTries = headerUpgradeTries + 1
headerUpgradeSettleTicks = 0
tracker.tapMatch(r, anchors, "btn_building_header_upgrade", px, py, m, delay + 950)
return
end
elseif not onAnyFurnitureDrawer then
headerUpgradeSettleTicks = 0
end
local onBusyBarracks = (anchors.barracks_training_progress_bar
and r.exists("barracks_training_progress_bar", { quiet = true }))
or (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true })
and not (anchors.btn_troop_train_blue and r.exists("btn_troop_train_blue", { quiet = true })))
or (tracker.troopTrainingBusy == true and anchors.btn_top_left_back_arrow
and r.exists("btn_top_left_back_arrow", { quiet = true }))
if onBusyBarracks then
tracker.troopTrainingBusy = false
if anchors.btn_top_left_back_arrow then
r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 })
end
r.resetStagnation()
if returnState then
return maybeYield(r, "troop_training_busy")
end
return
end
local marchesBeforeGuideStep = summary and (summary.worldMarchesSent or 0) or 0
if modCityOps.tryCityUpgradeStep(r, tracker, anchors, summary) then
if summary and (summary.worldMarchesSent or 0) > marchesBeforeGuideStep then
tracker._guideWorldMarchSent = true
end
if tracker.lastCityOpsAction == "get_more_close_empty" then
r.resetStagnation()
r.trace("guide_resource_shortage", { source = "get_more_close_empty" })
if returnState then
return maybeYield(r, "resource_shortage_refill")
end
return
end
if tracker.lastCityOpsAction == "progress" then
consecutiveRecoveryBounces = 0
tracker._furnaceSheetSettleRound = nil
end
return
end
if anchors.btn_modal_upgrade_blue then
local umx, umy = r.find("btn_modal_upgrade_blue", { quiet = true })
if umx and tracker.isSameSpot("btn_modal_upgrade_blue", umx, umy) and tracker.streak >= 2 then
local wasPending = tracker._pendingUpgradeConfirm == true
tracker._pendingUpgradeConfirm = false
if anchors.modal_upgrade_close_x
and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 650 }) then
r.trace("guide_unresponsive_upgrade_modal_close", { via = "modal_upgrade_close_x", busy = wasPending })
else
r.key("back", { afterMs = delay + 650 })
r.trace("guide_unresponsive_upgrade_modal_close", { via = "key_back", busy = wasPending })
end
if wasPending and type(onConstructionBusy) == "function" then
onConstructionBusy(r)
end
tracker.resetStreak()
tracker.noActionRounds = 0
r.resetStagnation()
if returnState then
return maybeYield(r, "upgrade_modal_no_action_yield")
end
return
end
end
if tracker.worldSearchStuck then
local hasSearchOverlay = (anchors.world_search_drawer_search and r.exists("world_search_drawer_search", { quiet = true }))
or (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))
if not hasSearchOverlay then
tracker.worldSearchStuck = false
tracker.worldSearchTapCount = 0
tracker.worldOverlayDismissTries = 0
elseif (tracker.worldOverlayDismissTries or 0) >= 3 then
tracker.worldSearchStuck = false
tracker.worldSearchTapCount = 0
tracker.worldOverlayDismissTries = 0
if returnState then
return maybeYield(r, "world_search_blocked")
end
r.key("back", { afterMs = delay + 450 })
return
else
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
return
end
end
end
if anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }) then
if tracker._guideAwaitingWorldCard and (tracker._guideWorldSettleTicks or 0) < 1 then
tracker._guideWorldSettleTicks = (tracker._guideWorldSettleTicks or 0) + 1
r.heartbeat("guide_world_card_settle")
r.sleep(600)
return
end
tracker._guideAwaitingWorldCard = false
tracker._guideWorldSettleTicks = 0
if r.tapAnchor("hud_city_btn", { quiet = true, afterMs = delay + 1350 }) then
local sentMarch = tracker._guideWorldMarchSent == true
tracker._guideWorldMarchSent = false
tracker.cameraCenteredOnFurnace = true
tracker.worldSearchTapCount = 0
tracker.worldSearchStuck = false
tracker.worldOverlayDismissTries = 0
tracker.resetStreak()
tracker.noActionRounds = 0
r.trace("guide_world_return_city", { sentMarch = sentMarch })
if returnState then
return maybeYield(r, sentMarch and "world_march_returned_city" or "world_returned_city")
end
return
end
end
if tryFurnitureAction(r, inFurnitureDrawer) then
consecutiveRecoveryBounces = 0
return
end
local hasWorldBtn = anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true })
if not hasWorldBtn and anchors.btn_survivor_assign_plus_green
and r.exists("building_tab_furniture_inactive", { quiet = true }) then
px, py, m = r.find("btn_survivor_assign_plus_green", { quiet = true })
if px and not (tracker.isSameSpot("btn_survivor_assign_plus_green", px, py) and tracker.streak >= 3) then
consecutiveRecoveryBounces = 0
r.resetStagnation()
r.trace("guide_assign_survivor", {})
tracker.tapMatch(r, anchors, "btn_survivor_assign_plus_green", px, py, m, delay + 450)
return
end
end
if not hasWorldBtn and r.exists("building_tab_furniture_inactive", { quiet = true })
and r.exists("btn_survivor_assigned_minus", { quiet = true }) then
r.trace("recovery", { reason = "exit_assigned_survivor_drawer" })
tracker.resetStreak()
tracker.noActionRounds = 0
r.tap(640, 520, {
attach = "top",
label = "exit_building_drawer_top",
afterMs = delay + 300,
})
return
end
local settleRound = tonumber(tracker._furnaceSheetSettleRound)
if settleRound and (tracker.totalRounds or 0) <= settleRound + 1 then
tracker._furnaceSheetSettleRound = nil
r.heartbeat("furnace_sheet_settle")
r.sleep(600)
return
end
tracker._furnaceSheetSettleRound = nil
px, py, m = r.find("quest_scroll_icon", { quiet = true })
if px then
if tracker.isSameSpot("quest_scroll_icon", px, py) and tracker.streak >= 2
and centerTapTries < 3
and anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }) then
centerTapTries = centerTapTries + 1
tracker.cameraCenteredOnFurnace = false
r.trace("guide_centered_building_tap", { streak = tracker.streak, attempt = centerTapTries })
tracker.resetStreak()
tracker.noActionRounds = 0
r.tap(720, 1450, {
attach = "center",
label = "guide_centered_building",
afterMs = delay + 450,
})
return
end
if not (tracker.isSameSpot("quest_scroll_icon", px, py) and tracker.streak >= 4) then
tracker.cameraCenteredOnFurnace = false
tracker._guideAwaitingWorldCard = true
tracker._guideWorldSettleTicks = 0
tracker._guideWorldMarchSent = false
tracker.tapMatch(r, anchors, "quest_scroll_icon", px, py, m, delay + 250)
return
end
end
px, py, m = r.find("quest_tracker_banner", { quiet = true })
if px then
if not (tracker.isSameSpot("quest_tracker_banner", px, py) and tracker.streak >= 3) then
tracker.cameraCenteredOnFurnace = false
tracker.tapMatch(r, anchors, "quest_tracker_banner", px, py, m, delay + 250)
return
end
end
tracker.noActionRounds = tracker.noActionRounds + 1
if returnState and tracker.noActionRounds >= 6 then
return maybeYield(r, "no_action_yield")
end
if tracker.streak >= 3 or tracker.noActionRounds >= 2 then
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
local closeReason = tracker.lastBackOrCloseReason or "unknown"
if closeReason == "close_speedup_modal" and tracker.lastBackOrCloseOutcome ~= "settle" then
if type(onConstructionBusy) == "function" then
onConstructionBusy(r)
end
r.resetStagnation()
if returnState then
return maybeYield(r, "construction_busy_speedup_modal")
end
waitExiting = false
waitExitTicks = 0
speedupTried = false
tracker.inSpeedupModal = false
tracker.resetStreak()
tracker.noActionRounds = 0
tracker.waitTicks = 0
return "wait_construction"
end
if tracker.lastBackOrCloseOutcome == "settle" or closeReason == "dismiss_settle" then
return
end
consecutiveRecoveryBounces = consecutiveRecoveryBounces + 1
if returnState and consecutiveRecoveryBounces >= 2 then
consecutiveRecoveryBounces = 0
r.resetStagnation()
local yieldReason = closeReason == "close_upgrade_modal"
and "upgrade_modal_no_action_yield"
or "guide_recovery_bounce_yield"
r.trace("guide_recovery_bounce_break", {
closeReason = closeReason,
yieldReason = yieldReason,
})
return maybeYield(r, yieldReason)
end
return
end
end
if tracker.noActionRounds >= 4 and nav.isInCity(r, anchors) then
local hasChatBar = anchors and anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true })
local nudgeY = hasChatBar and 2745 or 2885
r.trace("recovery", { reason = "hud_quest_tracker_nudge", noAction = tracker.noActionRounds, y = nudgeY })
tracker.resetStreak()
tracker.noActionRounds = 0
r.tap(260, nudgeY, {
attach = "bottom_left",
label = "quest_tracker_nudge",
afterMs = delay + 250,
})
return
end
end)
rt.state("chapter_tasks", function(r)
if (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true }))
or (anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true })) then
chapterMissTicks = 0
tracker.resetStreak()
r.trace("chapter_tasks_escape", { reason = "building_furniture_drawer_detected" })
return "follow_guide"
end
if anchors.banner_chapter_reward
and r.tapAnchor("banner_chapter_reward", { quiet = true, afterMs = delay + 300 }) then
chapterMissTicks = 0
r.resetStagnation()
tracker.resetStreak()
r.trace("chapter_reward_banner_dismissed", { source = "chapter_tasks" })
return
end
if not nav.isOnCityOrWorldHud(r, anchors)
and not (anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }))
and anchors.prompt_tap_to_exit
and r.tapAnchor("prompt_tap_to_exit", { quiet = true, afterMs = delay + 300 }) then
chapterMissTicks = 0
r.resetStagnation()
tracker.resetStreak()
r.trace("chapter_reward_banner_dismissed", { source = "chapter_tasks_tap_exit" })
return
end
if returnState and not (anchors.modal_wilderness_explore_close_x and r.exists("modal_wilderness_explore_close_x", { quiet = true }))
and ((anchors.missions_header_daily and r.exists("missions_header_daily", { quiet = true }))
or (anchors.missions_tab_daily_active and r.exists("missions_tab_daily_active", { quiet = true }))) then
chapterMissTicks = 0
tracker.resetStreak()
return maybeYield(r, "missions_modal_handoff")
end
local px, py, m = r.find("btn_claim_all_green", { quiet = true })
if px then
if not (tracker.isSameSpot("btn_claim_all_green", px, py) and tracker.streak >= 3) then
chapterMissTicks = 0
tracker.tapMatch(r, anchors, "btn_claim_all_green", px, py, m, delay + 350)
return
end
end
px, py, m = r.find("btn_claim_green", { quiet = true })
if px then
if not (tracker.isSameSpot("btn_claim_green", px, py) and tracker.streak >= 4) then
chapterMissTicks = 0
tracker.tapMatch(r, anchors, "btn_claim_green", px, py, m, delay)
return
end
end
px, py, m = r.find("btn_goto_blue", { quiet = true })
if px then
chapterMissTicks = 0
tracker.tapMatch(r, anchors, "btn_goto_blue", px, py, m, delay + 450)
tracker.resetStreak()
return "follow_guide"
end
if r.exists("chapter_header_title", { quiet = true }) then
if r.tapAnchor("chapter_dialog_close", { afterMs = delay }) then
chapterMissTicks = 0
tracker.resetStreak()
if returnState then
return maybeYield(r, "chapter_closed")
end
return "follow_guide"
end
chapterMissTicks = chapterMissTicks + 1
if chapterMissTicks >= 4 then
local ticks = chapterMissTicks
chapterMissTicks = 0
tracker.resetStreak()
r.trace("chapter_tasks_escape", { reason = "no_close_or_cta", ticks = ticks })
if returnState then
return maybeYield(r, "chapter_unresponsive")
end
return "follow_guide"
end
return
end
chapterMissTicks = 0
tracker.resetStreak()
return "follow_guide"
end)
rt.state("wait_construction", function(r)
if waitExiting then
if nav.isInCity(r, anchors) or waitExitTicks >= 5 then
waitExiting = false
waitExitTicks = 0
speedupTried = false
tracker.inSpeedupModal = false
tracker.waitTicks = 0
return maybeYield(r, "construction_background_yield")
end
waitExitTicks = waitExitTicks + 1
nav.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true })
return
end
local hasSpeedupModal = (anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }))
or (speedupTried and ((anchors.btn_speedup_use_blue and r.exists("btn_speedup_use_blue", { quiet = true }))
or (anchors.btn_speedup_oneclick_blue and r.exists("btn_speedup_oneclick_blue", { quiet = true }))))
if hasSpeedupModal then
tracker.inSpeedupModal = true
local wasExhausted = tracker.speedupsExhausted == true
if modCityOps.tryCityUpgradeStep(r, tracker, anchors, summary) then
if not tracker.speedupsExhausted or wasExhausted then
return
end
end
if type(onConstructionBusy) == "function" then
onConstructionBusy(r)
end
if returnState then
waitExiting = true
waitExitTicks = 1
nav.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true })
return
end
nav.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true })
return
end
local inProgress = r.exists("btn_instant_finish_diamond_bottom", { quiet = true })
or r.exists("icon_upgrade_cancel_red", { quiet = true })
or (anchors.btn_furnace_speedup_left_half and r.exists("btn_furnace_speedup_left_half", { quiet = true }))
or (anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }))
if not inProgress then
if speedupTried and not nav.isInCity(r, anchors) then
tracker.inSpeedupModal = true
if type(onConstructionBusy) == "function" then
onConstructionBusy(r)
end
if returnState then
waitExiting = true
waitExitTicks = 1
nav.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true })
return
end
speedupTried = false
nav.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true })
return
end
tracker.waitTicks = 0
speedupTried = false
tracker.inSpeedupModal = false
tracker.resetStreak()
if returnState then
return maybeYield(r, "construction_done")
end
return "follow_guide"
end
if not speedupTried
and ((anchors.btn_furnace_speedup_bottom_right and r.tapAnchor("btn_furnace_speedup_bottom_right", { quiet = true, afterMs = delay + 550 }))
or (anchors.btn_furnace_speedup_left_half and r.tapAnchor("btn_furnace_speedup_left_half", { quiet = true, afterMs = delay + 550 }))) then
speedupTried = true
tracker.inSpeedupModal = true
tracker.resetStreak()
r.trace("wait_construction_try_free_speedup", {})
return
end
tracker.waitTicks = tracker.waitTicks + 1
if returnState and tracker.waitTicks >= 2 then
waitExiting = true
waitExitTicks = 1
if type(onConstructionBusy) == "function" then
onConstructionBusy(r)
end
nav.tryBackOrClose(r, tracker, { anchors = anchors, suppressWildernessLock = true })
return
end
local sleepMs = tracker.waitTicks <= 4 and 3000 or 6000
r.heartbeat("wait_construction")
r.trace("wait_construction", { waitTicks = tracker.waitTicks, sleepMs = sleepMs })
r.sleep(sleepMs)
end)
return "follow_guide"
end
return M
end
package.loaded["whiteout.mod_research"] = nil
package.preload["whiteout.mod_research"] = function(...)
local nav = require("whiteout.common_nav")
local M = {}
local VISUAL_SCAN_BANDS = {
{ 100, 620, 520, 1260 },
{ 520, 620, 920, 1260 },
{ 920, 620, 1340, 1260 },
{ 100, 1220, 520, 1880 },
{ 520, 1220, 920, 1880 },
{ 920, 1220, 1340, 1880 },
{ 100, 1840, 520, 2500 },
{ 520, 1840, 920, 2500 },
{ 920, 1840, 1340, 2500 },
{ 100, 2460, 520, 2940 },
{ 520, 2460, 920, 2940 },
{ 920, 2460, 1340, 2940 },
}
local TAB_TAPS = {
[1] = { x = 265, y = 365, label = "research_tab_dev", name = "growth" },
[2] = { x = 720, y = 365, label = "research_tab_eco", name = "economy" },
[3] = { x = 1175, y = 365, label = "research_tab_battle", name = "battle" },
}
local MAX_SCROLLS_PER_TAB = 2
local MAX_FREE_RESEARCH_SPEEDUPS = 8
function M.registerFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "research"
local nextState = opts.nextState
local summary = opts.summary
local onNoEligibleTech = opts.onNoEligibleTech
local onAcademyPrereqJump = opts.onAcademyPrereqJump
local delay = tracker.actionDelayMs
local sEnter = prefix .. "_enter"
local sTree = prefix .. "_tree"
local sExit = prefix .. "_exit"
local st = {
phase = 0,
currentTab = 0,
scrollIdx = 0,
triedNodes = {},
triedCount = 0,
lastNode = nil,
modalTicks = 0,
exitTicks = 0,
jumpedToBuilding = false,
builder1Idle = false,
builder1Busy = false,
prereqLockedCount = 0,
prereqJumpTab = 0,
prereqJumpScroll = 0,
prereqJumpBand = 0,
prereqJumpX = 0,
prereqJumpY = 0,
jumpingToAcademy = false,
jumpRetries = 0,
startedAny = false,
startPending = false,
startAttempts = 0,
wasBusy = false,
getMoreUses = 0,
getMoreBatchUses = 0,
speedupsUsed = 0,
noEligible = false,
prereqLockedBuilderBusy = false,
}
local function resetLocal()
st.phase = 0
st.currentTab = 0
st.scrollIdx = 0
st.triedNodes = {}
st.triedCount = 0
st.lastNode = nil
st.modalTicks = 0
st.exitTicks = 0
st.jumpedToBuilding = false
st.builder1Idle = false
st.builder1Busy = false
st.prereqLockedCount = 0
st.prereqJumpTab = 0
st.prereqJumpScroll = 0
st.prereqJumpBand = 0
st.prereqJumpX = 0
st.prereqJumpY = 0
st.jumpingToAcademy = false
st.jumpRetries = 0
st.startedAny = false
st.startPending = false
st.startAttempts = 0
st.wasBusy = false
st.getMoreUses = 0
st.getMoreBatchUses = 0
st.speedupsUsed = 0
st.noEligible = false
st.prereqLockedBuilderBusy = false
end
local function finish(r, reason)
local triggeredCooldown = st.noEligible and not st.startedAny and not st.wasBusy
local jumpedAcademy = st.jumpingToAcademy
local started = st.startedAny
local busy = st.wasBusy
local prereqLockedBusy = st.prereqLockedBuilderBusy
local prereqLocked = st.prereqLockedCount
local tried = st.triedCount
local builder1Idle = st.builder1Idle
local builder1Busy = st.builder1Busy
local finalReason = jumpedAcademy and "academy_prereq_jump"
or (started and "started")
or (busy and "busy")
or (prereqLockedBusy and "prereq_locked_builder_busy")
or (triggeredCooldown and "no_eligible_tech")
or reason
resetLocal()
tracker.resetStreak()
tracker.noActionRounds = 0
if jumpedAcademy and type(onAcademyPrereqJump) == "function" then
onAcademyPrereqJump(r)
elseif triggeredCooldown and type(onNoEligibleTech) == "function" then
onNoEligibleTech(r, {
reason = finalReason,
prereqLocked = prereqLocked,
tried = tried,
builder1Idle = builder1Idle,
builder1Busy = builder1Busy,
})
end
r.trace("research_done", {
reason = finalReason,
tried = tried,
prereqLocked = prereqLocked,
})
if nextState then return nextState end
r.succeed("research_complete")
end
local function markResearchStarted(r, source)
if not st.startedAny then
st.startedAny = true
nav.persistDelete(r, "research_prereq_locked_until_ts")
if summary then
summary.researchStarted = (summary.researchStarted or 0) + 1
end
r.trace("research_started", {
count = summary and summary.researchStarted or 1,
source = source or "tree",
tab = st.currentTab,
scroll = st.scrollIdx,
tried = st.triedCount,
})
end
end
local function tapResearchTab(r, tabTap)
local mx, my, m = nil, nil, nil
if anchors and anchors.research_screen_marker then
mx, my, m = r.find("research_screen_marker", { quiet = true })
end
if mx then
local ms = m and tonumber(m.scaleX)
local sx = select(1, r.getScale())
local s = (ms and ms > 0) and ms or ((tonumber(sx) and sx > 0) and sx or 1.0)
local ty = math.max(40, math.floor(my - 197 * s + 0.5))
r.tap(math.floor(tabTap.x * s + 0.5), ty, { raw = true, label = tabTap.label, afterMs = delay + 550 })
return
end
r.tap(tabTap.x, tabTap.y, { attach = "top", label = tabTap.label, afterMs = delay + 550 })
end
local function findNextVisualUnmaxedNode(r)
if not (anchors and anchors.research_node_unmaxed) then
return nil
end
for bandIdx = 1, #VISUAL_SCAN_BANDS do
local px, py, m = r.find("research_node_unmaxed", {
quiet = true,
region = VISUAL_SCAN_BANDS[bandIdx],
})
if px then
local qx = math.floor(px / 90)
local qy = math.floor(py / 90)
local nodeKey = tostring(st.currentTab) .. ":" .. tostring(st.scrollIdx) .. ":" .. tostring(qx) .. ":" .. tostring(qy)
if not st.triedNodes[nodeKey] then
return px, py, m, bandIdx, nodeKey
end
end
end
return nil
end
rt.state(sEnter, function(r)
if anchors.research_screen_marker and r.exists("research_screen_marker", { quiet = true }) then
st.phase = 0
st.modalTicks = 0
return sTree
end
if st.jumpedToBuilding then
st.phase = st.phase + 1
if st.phase == 1 then
r.trace("research_tap_radial_open", {})
r.tap(975, 2085, { attach = "center", label = "research_radial_btn", afterMs = delay + 750 })
return
end
if st.phase == 2 then
r.tap(720, 1450, { attach = "center", label = "research_claim_bubble", afterMs = delay + 600 })
return
end
if st.phase == 3 then
r.tap(975, 2085, { attach = "center", label = "research_radial_retry", afterMs = delay + 750 })
return
end
st.exitTicks = 0
return sExit
end
if nav.isQuickQueueOpen(r, anchors) then
if anchors.quick_queue_tab_city_inactive
and r.tapAnchor("quick_queue_tab_city_inactive", { quiet = true, afterMs = delay + 450 }) then
r.trace("research_qq_switch_city", {})
return
end
if anchors.quick_queue_tab_city_active and r.exists("quick_queue_tab_city_active", { quiet = true }) then
st.builder1Idle = (anchors.quick_queue_builder1_idle_go
and r.exists("quick_queue_builder1_idle_go", { quiet = true }))
or (anchors.quick_queue_builder1_idle_go_16x9
and r.exists("quick_queue_builder1_idle_go_16x9", { quiet = true }))
or false
st.builder1Busy = (not st.builder1Idle)
and ((anchors.quick_queue_builder1_busy_go
and r.exists("quick_queue_builder1_busy_go", { quiet = true })) or false)
if st.builder1Idle then
nav.persistDelete(r, "research_prereq_locked_until_ts")
end
local prereqUntil = tonumber(nav.persistGet(r, "research_prereq_locked_until_ts"))
local prereqCacheActive = type(prereqUntil) == "number"
and os.time() < prereqUntil
if anchors.quick_queue_research_idle_go
and r.exists("quick_queue_research_idle_go", { quiet = true }) then
if prereqCacheActive and st.builder1Busy then
st.noEligible = true
st.prereqLockedBuilderBusy = true
r.trace("research_prereq_locked_builder_busy", {
source = "quick_queue_cached",
remainingSec = math.max(0, prereqUntil - os.time()),
builder1Busy = true,
})
nav.closeQuickQueue(r, anchors, delay + 300)
return finish(r, "prereq_locked_builder_busy")
end
if r.tapAnchor("quick_queue_research_idle_go", { quiet = true, afterMs = delay + 750 }) then
st.jumpedToBuilding = true
st.phase = 0
tracker.cameraCenteredOnFurnace = false
r.trace("research_qq_jump_idle", {
builder1Idle = st.builder1Idle,
builder1Busy = st.builder1Busy,
})
return
end
end
st.wasBusy = true
r.trace("research_busy", { source = "quick_queue" })
nav.closeQuickQueue(r, anchors, delay + 300)
return finish(r, "busy")
end
st.phase = st.phase + 1
if st.phase >= 4 then
nav.closeQuickQueue(r, anchors, delay + 300)
return finish(r, "research_qq_timeout")
end
return
end
if nav.isInCity(r, anchors) and nav.hasQuickQueueTab(r, anchors) then
st.phase = st.phase + 1
if st.phase <= 2 and nav.openQuickQueue(r, anchors, delay + 550) then
r.trace("research_open_quick_queue", {})
return
end
return finish(r, "quick_queue_unavailable")
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
return
end
st.phase = st.phase + 1
if st.phase >= 4 then
return finish(r, "research_enter_timeout")
end
end)
rt.state(sTree, function(r)
if anchors.modal_speedup_header and r.exists("modal_speedup_header", { quiet = true }) then
local hasYellowDiamondOverlay = anchors.btn_diamond_instant_yellow
and r.exists("btn_diamond_instant_yellow", { quiet = true })
if not hasYellowDiamondOverlay and st.speedupsUsed < MAX_FREE_RESEARCH_SPEEDUPS
and anchors.btn_speedup_use_blue
and r.tapAnchor("btn_speedup_use_blue", { quiet = true, afterMs = math.min(delay, 420) }) then
st.speedupsUsed = st.speedupsUsed + 1
r.resetStagnation()
if summary then
summary.speedupsUsed = (summary.speedupsUsed or 0) + 1
end
r.trace("speedup_item_used", { source = "research", count = st.speedupsUsed })
return
end
if anchors.modal_upgrade_close_x
and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 350 }) then
r.trace("research_speedup_close", { used = st.speedupsUsed })
st.exitTicks = 0
return sExit
end
end
if anchors.btn_research_alliance_help_blue
and r.tapAnchor("btn_research_alliance_help_blue", { quiet = true, afterMs = delay + 550 }) then
r.resetStagnation()
if st.startPending then
markResearchStarted(r, "alliance_help_confirm")
st.startPending = false
elseif not st.startedAny then
st.wasBusy = true
r.trace("research_busy", { source = "tree_alliance_help_bar" })
end
r.trace("research_alliance_help_requested", { count = summary and summary.researchStarted or 1 })
st.exitTicks = 0
return sExit
end
if anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }) then
st.startPending = false
local detectedRes = (anchors.get_more_res_iron and r.exists("get_more_res_iron", { quiet = true }) and "iron")
or (anchors.get_more_res_coal and r.exists("get_more_res_coal", { quiet = true }) and "coal")
or nil
if detectedRes then
tracker.lastShortageResource = detectedRes
nav.persistSet(r, "last_shortage_resource", detectedRes)
nav.persistSet(r, "last_shortage_ts", os.time())
r.trace("shortage_resource_detected", { resource = detectedRes, source = "research" })
end
local hasYellowDiamondOverlay = anchors.btn_diamond_instant_yellow
and r.exists("btn_diamond_instant_yellow", { quiet = true })
if not hasYellowDiamondOverlay and (st.getMoreBatchUses or 0) < 4 then
for _, batchSpec in ipairs({
{ anchor = "btn_get_more_batch_green_large", tier = "large" },
{ anchor = "btn_get_more_batch_green", tier = "all" },
}) do
if anchors[batchSpec.anchor] then
local bx, by, bm = r.find(batchSpec.anchor, { quiet = true })
if bx and not (tracker.isSameSpot(batchSpec.anchor, bx, by) and tracker.streak >= 2) then
tracker.tapMatch(r, anchors, batchSpec.anchor, bx, by, bm, delay + 150)
st.getMoreBatchUses = (st.getMoreBatchUses or 0) + 1
r.resetStagnation()
if summary then
summary.bagItemsUsed = (summary.bagItemsUsed or 0) + 1
end
r.trace("shortage_batch_refill", {
source = "research",
anchor = batchSpec.anchor,
tier = batchSpec.tier,
batchUses = st.getMoreBatchUses,
})
r.trace("research_get_more_use_green", { tier = "batch_" .. batchSpec.tier, uses = st.getMoreBatchUses })
return
end
end
end
end
if not hasYellowDiamondOverlay and st.getMoreUses < 6 and anchors.btn_get_more_use_green_large
and r.tapAnchor("btn_get_more_use_green_large", { quiet = true, afterMs = math.min(delay, 480) }) then
st.getMoreUses = st.getMoreUses + 1
r.resetStagnation()
r.trace("research_get_more_use_green", { tier = "large", uses = st.getMoreUses })
return
end
if not hasYellowDiamondOverlay and st.getMoreUses < 6 and anchors.btn_get_more_use_green
and r.tapAnchor("btn_get_more_use_green", { quiet = true, afterMs = math.min(delay, 480) }) then
st.getMoreUses = st.getMoreUses + 1
r.resetStagnation()
r.trace("research_get_more_use_green", { tier = "small", uses = st.getMoreUses })
return
end
if anchors.modal_get_more_close_x
and r.tapAnchor("modal_get_more_close_x", { quiet = true, afterMs = delay + 350 }) then
tracker.needResourceRefill = true
r.trace("research_resource_shortage", { usedInVisit = st.getMoreUses, batchUses = st.getMoreBatchUses or 0 })
st.exitTicks = 0
return sExit
end
end
if not nav.isOnCityOrWorldHud(r, anchors)
and anchors.modal_shortage_close_x and r.exists("modal_shortage_close_x", { quiet = true }) then
st.startPending = false
tracker.needResourceRefill = true
r.tapAnchor("modal_shortage_close_x", { quiet = true, afterMs = delay + 350 })
r.trace("research_resource_shortage", {})
st.exitTicks = 0
return sExit
end
local hasDiamondOverlay = anchors.btn_diamond_instant_yellow
and r.exists("btn_diamond_instant_yellow", { quiet = true })
local onTechDetailModal = anchors.modal_upgrade_close_x
and r.exists("modal_upgrade_close_x", { quiet = true })
if onTechDetailModal and not hasDiamondOverlay and anchors.btn_research_start_blue then
local px, py, m = r.find("btn_research_start_blue", { quiet = true })
if px and st.startAttempts < 3 and not (tracker.isSameSpot("btn_research_start_blue", px, py) and tracker.streak >= 3) then
tracker.tapMatch(r, anchors, "btn_research_start_blue", px, py, m, delay + 750)
st.startPending = true
st.startAttempts = st.startAttempts + 1
r.resetStagnation()
r.trace("research_start_tapped", {
attempt = st.startAttempts,
tab = st.currentTab,
scroll = st.scrollIdx,
})
return
end
end
if st.startPending and anchors.research_screen_marker and r.exists("research_screen_marker", { quiet = true }) then
st.startPending = false
markResearchStarted(r, "modal_closed")
st.exitTicks = 0
return sExit
end
local hasPrereqGoto = anchors.btn_research_prereq_goto_blue
and r.exists("btn_research_prereq_goto_blue", { quiet = true })
if hasPrereqGoto and st.builder1Idle and st.jumpingToAcademy
and r.tapAnchor("btn_research_prereq_goto_blue", { quiet = true, afterMs = delay + 800 }) then
st.jumpingToAcademy = true
r.resetStagnation()
r.trace("research_prereq_goto_academy", { lockedCount = st.prereqLockedCount + 1 })
return finish(r, "academy_prereq_jump")
end
if (anchors.modal_upgrade_close_x and r.exists("modal_upgrade_close_x", { quiet = true }))
or (anchors.modal_close_x_mid and r.exists("modal_close_x_mid", { quiet = true }))
or (anchors.chapter_dialog_close and r.exists("chapter_dialog_close", { quiet = true })) then
if hasPrereqGoto then
st.prereqLockedCount = st.prereqLockedCount + 1
if st.lastNode and (st.lastNode.scroll == 0 or st.prereqJumpTab == 0) then
st.prereqJumpTab = st.lastNode.tab
st.prereqJumpScroll = st.lastNode.scroll or 0
st.prereqJumpBand = st.lastNode.band or 0
st.prereqJumpX = st.lastNode.x
st.prereqJumpY = st.lastNode.y
end
r.trace("research_node_prereq_locked", {
count = st.prereqLockedCount,
tab = st.currentTab,
scroll = st.scrollIdx,
})
end
if (anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 400 }))
or (anchors.modal_close_x_mid and r.tapAnchor("modal_close_x_mid", { quiet = true, afterMs = delay + 400 }))
or (anchors.chapter_dialog_close and r.tapAnchor("chapter_dialog_close", { quiet = true, afterMs = delay + 400 })) then
r.resetStagnation()
st.modalTicks = 0
st.startPending = false
st.startAttempts = 0
st.getMoreUses = 0
st.getMoreBatchUses = 0
return
end
end
if anchors.research_screen_marker and r.exists("research_screen_marker", { quiet = true }) then
st.modalTicks = 0
if st.jumpingToAcademy then
st.jumpRetries = st.jumpRetries + 1
if st.jumpRetries > 5 then
st.jumpingToAcademy = false
st.noEligible = true
st.exitTicks = 0
return sExit
end
if st.prereqJumpTab ~= st.currentTab and TAB_TAPS[st.prereqJumpTab] then
local tabTap = TAB_TAPS[st.prereqJumpTab]
st.currentTab = st.prereqJumpTab
st.scrollIdx = 0
r.resetStagnation()
tapResearchTab(r, tabTap)
return
end
if st.scrollIdx < (st.prereqJumpScroll or 0) then
st.scrollIdx = st.scrollIdx + 1
r.resetStagnation()
r.swipe(720, 2250, 720, 1050, 450, {
attach = "center",
label = "research_prereq_scroll_" .. tostring(st.scrollIdx),
afterMs = delay + 550,
})
return
end
local jx, jy, jm = nil, nil, nil
if anchors.research_node_unmaxed then
if st.prereqJumpBand and VISUAL_SCAN_BANDS[st.prereqJumpBand] then
jx, jy, jm = r.find("research_node_unmaxed", {
quiet = true,
region = VISUAL_SCAN_BANDS[st.prereqJumpBand],
})
end
if not jx then
jx, jy, jm = r.find("research_node_unmaxed", { quiet = true })
end
end
r.resetStagnation()
if jx then
r.trace("research_reopen_prereq_for_jump", {
tab = st.currentTab,
scroll = st.scrollIdx,
band = st.prereqJumpBand,
x = jx,
y = jy,
retry = st.jumpRetries,
})
tracker.tapMatch(r, anchors, "research_node_unmaxed", jx, jy, jm, delay + 600)
else
r.trace("research_reopen_prereq_for_jump", {
tab = st.currentTab,
scroll = st.scrollIdx,
x = st.prereqJumpX,
y = st.prereqJumpY,
retry = st.jumpRetries,
fallback = true,
})
r.tap(st.prereqJumpX, st.prereqJumpY, { raw = true, label = "research_prereq_reopen", afterMs = delay + 600 })
end
return
end
if st.currentTab == 0 then
st.currentTab = 1
st.scrollIdx = 0
local tabTap = TAB_TAPS[1]
r.resetStagnation()
r.trace("research_switch_tab", { tab = 1, name = tabTap.name })
tapResearchTab(r, tabTap)
return
end
local nx, ny, nm, bandIdx, nodeKey = findNextVisualUnmaxedNode(r)
if nx then
st.triedNodes[nodeKey] = true
st.triedCount = st.triedCount + 1
st.lastNode = { tab = st.currentTab, scroll = st.scrollIdx, band = bandIdx, x = nx, y = ny, key = nodeKey }
st.startPending = false
st.startAttempts = 0
st.getMoreUses = 0
st.getMoreBatchUses = 0
r.resetStagnation()
tracker.tapMatch(r, anchors, "research_node_unmaxed", nx, ny, nm, delay + 600)
r.trace("research_visual_node_tap", {
tab = st.currentTab,
scroll = st.scrollIdx,
band = bandIdx,
x = nx,
y = ny,
tried = st.triedCount,
})
return
end
if st.scrollIdx < MAX_SCROLLS_PER_TAB then
st.scrollIdx = st.scrollIdx + 1
r.resetStagnation()
r.trace("research_scroll_tree", { tab = st.currentTab, scroll = st.scrollIdx })
r.swipe(720, 2250, 720, 1050, 450, {
attach = "center",
label = "research_scroll_down_" .. tostring(st.currentTab) .. "_" .. tostring(st.scrollIdx),
afterMs = delay + 550,
})
return
end
if st.currentTab < #TAB_TAPS then
st.currentTab = st.currentTab + 1
st.scrollIdx = 0
local tabTap = TAB_TAPS[st.currentTab]
r.resetStagnation()
r.trace("research_switch_tab", { tab = st.currentTab, name = tabTap.name })
tapResearchTab(r, tabTap)
return
end
if st.builder1Idle and st.prereqLockedCount >= 1 and st.prereqJumpTab > 0 then
st.jumpingToAcademy = true
st.jumpRetries = 0
r.resetStagnation()
r.trace("research_trigger_academy_upgrade", {
prereqLocked = st.prereqLockedCount,
tab = st.prereqJumpTab,
scroll = st.prereqJumpScroll,
})
if st.prereqJumpTab ~= st.currentTab and TAB_TAPS[st.prereqJumpTab] then
local tabTap = TAB_TAPS[st.prereqJumpTab]
st.currentTab = st.prereqJumpTab
st.scrollIdx = 0
tapResearchTab(r, tabTap)
return
end
if st.scrollIdx == (st.prereqJumpScroll or 0) and anchors.research_node_unmaxed then
local jx, jy, jm = nil, nil, nil
if st.prereqJumpBand and VISUAL_SCAN_BANDS[st.prereqJumpBand] then
jx, jy, jm = r.find("research_node_unmaxed", {
quiet = true,
region = VISUAL_SCAN_BANDS[st.prereqJumpBand],
})
end
if not jx then
jx, jy, jm = r.find("research_node_unmaxed", { quiet = true })
end
if jx then
tracker.tapMatch(r, anchors, "research_node_unmaxed", jx, jy, jm, delay + 600)
return
end
end
return
end
st.noEligible = true
local allPrereqLocked = ((st.prereqLockedCount >= 1 and st.prereqLockedCount >= st.triedCount)
or (st.triedCount >= 3 and not st.started))
and not st.builder1Idle
if allPrereqLocked then
st.prereqLockedBuilderBusy = true
nav.persistSet(r, "research_prereq_locked_until_ts", os.time() + (st.builder1Busy and 3600 or 1800))
r.trace("research_prereq_locked_builder_busy", {
source = "tree_scan",
tried = st.triedCount,
prereqLocked = st.prereqLockedCount,
builder1Busy = st.builder1Busy,
})
else
r.trace("research_no_eligible_tech", {
tried = st.triedCount,
prereqLocked = st.prereqLockedCount,
builder1Idle = st.builder1Idle,
builder1Busy = st.builder1Busy,
})
end
st.exitTicks = 0
return sExit
end
st.modalTicks = st.modalTicks + 1
if st.modalTicks == 2 then
if not (anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 400 })) then
r.tap(640, 520, { attach = "top", label = "research_dismiss_modal", afterMs = delay + 400 })
end
return
end
if st.modalTicks >= 4 then
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return finish(r, "exited_to_city")
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
st.exitTicks = 0
return
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks >= 6 then
return finish(r, "exit_timeout")
end
end)
return sEnter
end
return M
end
package.loaded["whiteout.mod_hospital"] = nil
package.preload["whiteout.mod_hospital"] = function(...)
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
if nav.isHospitalScreen(r, anchors) then
if anchors.btn_hospital_cure_blue
and r.tapAnchor("btn_hospital_cure_blue", { quiet = true, afterMs = delay + 800 }) then
st.cureTapped = true
st.cureVerifyTicks = 0
st.actTicks = 0
r.resetStagnation()
r.trace("hospital_cure_tap", { quickSelected = st.quickSelectTapped })
return
end
if not st.quickSelectTapped and anchors.btn_hospital_quick_select_blue
and r.tapAnchor("btn_hospital_quick_select_blue", { quiet = true, afterMs = delay + 600 }) then
st.quickSelectTapped = true
st.actTicks = 0
r.resetStagnation()
r.trace("hospital_quick_select", {})
return
end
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
st.exitReason = "no_wounded"
r.trace("hospital_no_wounded", { quickSelected = st.quickSelectTapped })
st.exitTicks = 0
return sExit
end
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
end
package.loaded["whiteout.mod_arena"] = nil
package.preload["whiteout.mod_arena"] = function(...)
local nav = require("whiteout.common_nav")
local sharedFormation = require("whiteout.shared_formation")
local sharedQueue = require("whiteout.shared_queue")
local M = {}
function M.registerArenaFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "arena"
local nextState = opts.nextState
local summary = opts.summary
local maxBattles = tonumber(opts.maxBattles) or 2
local onDailyDone = opts.onDailyDone
local onLocked = opts.onLocked
local onEmptyVisit = opts.onEmptyVisit
local delay = tracker.actionDelayMs
local sEnter = prefix .. "_enter"
local sHub = prefix .. "_hub"
local sPick = prefix .. "_pick"
local sCombat = prefix .. "_combat"
local sExit = prefix .. "_exit"
local st = {
enterTicks = 0,
dailyTabTapped = false,
dailyTabWaitTicks = 0,
dailyScanTicks = 0,
hubTicks = 0,
pickTicks = 0,
combatTicks = 0,
exitTicks = 0,
challengeTaps = 0,
battlesThisVisit = 0,
quickDeployed = false,
settingDefense = false,
inCombatCritical = false,
dailyDone = false,
locked = false,
exitReason = nil,
form = { quickDeployed = false, presetTapped = false, waitTicks = 0 },
}
local function enterCombatCritical(r)
if not st.inCombatCritical and r and type(r.beginCritical) == "function" then
st.inCombatCritical = true
r.beginCritical("arena_combat")
end
end
local function leaveCombatCritical(r)
if st.inCombatCritical and r and type(r.endCritical) == "function" then
st.inCombatCritical = false
r.endCritical("arena_combat")
end
end
local function resetFlow(r)
leaveCombatCritical(r)
st.enterTicks = 0
st.dailyTabTapped = false
st.dailyTabWaitTicks = 0
st.dailyScanTicks = 0
st.hubTicks = 0
st.pickTicks = 0
st.combatTicks = 0
st.exitTicks = 0
st.challengeTaps = 0
st.battlesThisVisit = 0
st.quickDeployed = false
st.settingDefense = false
st.inCombatCritical = false
st.dailyDone = false
st.locked = false
st.exitReason = nil
st.form.quickDeployed = false
st.form.presetTapped = false
st.form.waitTicks = 0
end
local function finish(r, reason)
local finalReason = reason or st.exitReason or "arena_complete"
local battles = st.battlesThisVisit
local wasDailyDone = st.dailyDone or finalReason == "daily_done"
local wasLocked = st.locked or finalReason == "arena_locked"
resetFlow(r)
tracker.inArenaFlow = false
tracker.arenaQuickDeployed = false
tracker.arenaDefenseSaveTapped = false
tracker.resetStreak()
r.trace("arena_done", {
reason = finalReason,
battles = battles,
dailyDone = wasDailyDone,
locked = wasLocked,
})
if wasLocked and type(onLocked) == "function" then
onLocked(r, finalReason)
elseif wasDailyDone and type(onDailyDone) == "function" then
onDailyDone(r, finalReason)
elseif battles == 0 and type(onEmptyVisit) == "function" then
onEmptyVisit(r, finalReason)
end
if nextState then
return nextState
end
r.succeed("arena_complete")
end
local function dismissDiamondBuyGuard(r, source)
if not (anchors.btn_diamond_instant_yellow and r.exists("btn_diamond_instant_yellow", { quiet = true })) then
return false
end
if not nav.dismissModalCloseX(r, tracker, anchors, "modal_close_x_mid", {
reason = "arena_dismiss_diamond_modal",
afterMs = delay + 750,
}) and not (anchors.modal_upgrade_close_x and nav.dismissModalCloseX(r, tracker, anchors, "modal_upgrade_close_x", {
reason = "arena_dismiss_diamond_modal",
afterMs = delay + 750,
})) then
r.key("back", { afterMs = delay + 750 })
end
st.dailyDone = true
st.exitReason = "daily_done"
r.trace("arena_daily_done", { source = source or "diamond_buy_guard", battles = st.battlesThisVisit })
return true
end
local function tapQuickQueueDailyTab(r)
return sharedQueue.switchTab(r, anchors, "daily", { delayMs = delay })
end
rt.state(sEnter, function(r)
tracker.inArenaFlow = true
if nav.isArenaScreen(r, anchors)
or (anchors.modal_arena_list_header and r.exists("modal_arena_list_header", { quiet = true })) then
st.enterTicks = 0
st.hubTicks = 0
return sHub
end
local formMode = sharedFormation.detectMode(r, anchors)
if formMode == "slg_formation" or formMode == "hero_pick" then
st.enterTicks = 0
st.pickTicks = 0
return sPick
end
if sharedQueue.isDrawerOpen(r, anchors) then
local dailySnap = sharedQueue.readDailySnapshot(r, anchors)
if dailySnap.tabActive then
if dailySnap.arena == "ready" and dailySnap.arenaAnchor then
if r.tapAnchor(dailySnap.arenaAnchor, { quiet = true, afterMs = delay + 950 }) then
nav.persistSet(r, "arena_ever_unlocked", true)
st.enterTicks = 0
st.hubTicks = 0
r.resetStagnation()
r.trace("arena_enter_qq_daily", {})
return sHub
end
elseif dailySnap.arena == "done" then
nav.persistSet(r, "arena_ever_unlocked", true)
st.dailyDone = true
st.exitReason = "daily_done"
r.trace("arena_daily_done", { source = "qq_daily_no_red_dot" })
sharedQueue.closeDrawer(r, anchors, nav, tracker, { delayMs = delay })
st.exitTicks = 0
return sExit
else
st.dailyScanTicks = st.dailyScanTicks + 1
if st.dailyScanTicks < 2 then
r.sleep(350)
return
end
if nav.persistGet(r, "arena_ever_unlocked") == true then
st.dailyDone = true
st.exitReason = "daily_done"
r.trace("arena_daily_done", { source = "qq_daily_hidden" })
else
st.locked = true
st.exitReason = "arena_locked"
r.trace("arena_locked", { source = "qq_daily_absent" })
end
sharedQueue.closeDrawer(r, anchors, nav, tracker, { delayMs = delay })
st.exitTicks = 0
return sExit
end
else
if st.dailyTabTapped then
st.dailyTabWaitTicks = st.dailyTabWaitTicks + 1
if st.dailyTabWaitTicks >= 2 then
st.locked = true
st.exitReason = "arena_locked"
r.trace("arena_locked", { source = "qq_daily_tab_unavailable" })
sharedQueue.closeDrawer(r, anchors, nav, tracker, { delayMs = delay })
st.exitTicks = 0
return sExit
end
r.sleep(350)
return
end
tapQuickQueueDailyTab(r)
st.dailyTabTapped = true
st.dailyTabWaitTicks = 0
r.resetStagnation()
r.trace("arena_qq_tap_daily_tab", {})
return
end
end
if nav.isInCity(r, anchors) then
if sharedQueue.hasQuickQueueTab(r, anchors) then
if sharedQueue.openDrawer(r, anchors, nav, tracker, { delayMs = delay }) then
st.enterTicks = 0
st.dailyTabTapped = false
st.dailyTabWaitTicks = 0
r.resetStagnation()
r.trace("arena_open_qq", {})
return
end
else
st.locked = true
st.exitReason = "arena_locked"
r.trace("arena_locked", { source = "no_quick_queue" })
return finish(r, "arena_locked")
end
end
st.enterTicks = st.enterTicks + 1
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
return
end
if st.enterTicks >= 4 then
return finish(r, "enter_timeout")
end
end)
rt.state(sHub, function(r)
tracker.inArenaFlow = true
if dismissDiamondBuyGuard(r, "hub_diamond_guard") then
st.exitTicks = 0
return sExit
end
if nav.isArenaScreen(r, anchors)
and anchors.dialogue_next_arrow and r.tapAnchor("dialogue_next_arrow", { quiet = true, afterMs = delay + 350 }) then
st.hubTicks = 0
r.resetStagnation()
r.trace("arena_intro_dialogue_skip", {})
return
end
if anchors.arena_result_vs_badge and r.exists("arena_result_vs_badge", { quiet = true }) then
r.tap(720, 3085, { attach = "bottom", label = "arena_result_exit", afterMs = delay + 650 })
st.hubTicks = 0
r.resetStagnation()
r.trace("arena_battle_done", { source = "hub_result_dismiss", battles = st.battlesThisVisit })
if st.battlesThisVisit >= maxBattles then
st.exitReason = "battles_complete"
st.exitTicks = 0
return sExit
end
return
end
if anchors.modal_arena_list_header and r.exists("modal_arena_list_header", { quiet = true }) then
nav.persistSet(r, "arena_ever_unlocked", true)
st.challengeTaps = 0
if st.battlesThisVisit >= maxBattles then
if anchors.modal_upgrade_close_x then
nav.dismissModalCloseX(r, tracker, anchors, "modal_upgrade_close_x", {
reason = "arena_close_challenge_list",
afterMs = delay + 600,
})
else
r.key("back", { afterMs = delay + 600 })
end
st.exitReason = "battles_complete"
st.exitTicks = 0
return sExit
end
local swordAnchor = nil
local px, py, m = nil, nil, nil
for _, cand in ipairs({ "btn_arena_fight_swords_row5", "btn_arena_fight_swords", "btn_arena_fight_swords_row4" }) do
if anchors[cand] then
px, py, m = r.find(cand, { quiet = true })
if px then
swordAnchor = cand
break
end
end
end
if px and swordAnchor and not (tracker.isSameSpot(swordAnchor, px, py) and tracker.streak >= 2) then
st.settingDefense = false
st.quickDeployed = false
st.pickTicks = 0
st.hubTicks = 0
tracker.tapMatch(r, anchors, swordAnchor, px, py, m, delay + 800)
r.resetStagnation()
r.trace("arena_pick_opponent", {
battle = st.battlesThisVisit + 1,
anchor = swordAnchor,
})
return sPick
end
st.hubTicks = st.hubTicks + 1
if st.hubTicks >= 2 then
if anchors.modal_upgrade_close_x then
nav.dismissModalCloseX(r, tracker, anchors, "modal_upgrade_close_x", {
reason = "arena_close_challenge_list_empty",
afterMs = delay + 600,
})
else
r.key("back", { afterMs = delay + 600 })
end
st.exitReason = st.battlesThisVisit > 0 and "battles_complete" or "opponent_not_found"
st.exitTicks = 0
return sExit
end
r.sleep(350)
return
end
local hubFormMode = sharedFormation.detectMode(r, anchors)
if hubFormMode == "slg_formation" or hubFormMode == "hero_pick" then
st.pickTicks = 0
return sPick
end
if nav.isArenaScreen(r, anchors) then
nav.persistSet(r, "arena_ever_unlocked", true)
if st.battlesThisVisit >= maxBattles then
st.exitReason = "battles_complete"
st.exitTicks = 0
return sExit
end
if nav.tryTapSubscreenTutorialHand(r, tracker, anchors, { allowBottomRight = true }) then
st.settingDefense = true
st.quickDeployed = false
st.hubTicks = 0
r.resetStagnation()
r.trace("arena_defense_tutorial_tap", {})
return sPick
end
if anchors.btn_arena_challenge_blue and st.challengeTaps < 2 then
local px, py, m = r.find("btn_arena_challenge_blue", { quiet = true })
if px and not (tracker.isSameSpot("btn_arena_challenge_blue", px, py) and tracker.streak >= 2) then
st.challengeTaps = st.challengeTaps + 1
st.hubTicks = 0
tracker.tapMatch(r, anchors, "btn_arena_challenge_blue", px, py, m, delay + 750)
r.resetStagnation()
r.trace("arena_challenge_open", { battle = st.battlesThisVisit + 1 })
return
end
end
st.hubTicks = st.hubTicks + 1
if st.hubTicks >= 3 or st.challengeTaps >= 2 then
st.exitReason = st.battlesThisVisit > 0 and "battles_complete" or "challenge_unavailable"
st.exitTicks = 0
return sExit
end
r.sleep(350)
return
end
if nav.isInCity(r, anchors) then
return finish(r, st.battlesThisVisit > 0 and "battles_complete" or "returned_to_city")
end
st.hubTicks = st.hubTicks + 1
if st.hubTicks >= 5 then
st.exitReason = st.exitReason or "hub_timeout"
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sPick, function(r)
tracker.inArenaFlow = true
if dismissDiamondBuyGuard(r, "pick_diamond_guard") then
st.exitTicks = 0
return sExit
end
if anchors.arena_result_vs_badge and r.exists("arena_result_vs_badge", { quiet = true }) then
return sCombat
end
if (anchors.explore_combat_pause_btn and r.exists("explore_combat_pause_btn", { quiet = true }))
or (anchors.explore_combat_auto_btn and r.exists("explore_combat_auto_btn", { quiet = true })) then
enterCombatCritical(r)
st.combatTicks = 0
return sCombat
end
st.form.quickDeployed = st.quickDeployed
local status, mode, anchorName = sharedFormation.stepDeployAndCommit(r, anchors, st.form, {
commit = true,
delayMs = delay,
defenseMode = st.settingDefense,
maxWaitTicks = 5,
labelPrefix = "arena",
})
st.quickDeployed = st.form.quickDeployed == true
if status == "quick_deployed" then
st.pickTicks = 0
r.resetStagnation()
r.trace("arena_quick_deploy", { mode = mode, anchor = anchorName, defense = st.settingDefense })
return
end
if status == "dry_commit" then
st.quickDeployed = false
st.pickTicks = 0
r.resetStagnation()
r.trace("arena_dry_commit", {
battle = st.battlesThisVisit + 1,
mode = mode,
anchor = anchorName,
})
st.exitReason = "dry_commit"
st.exitTicks = 0
return sExit
end
if status == "committed" then
st.quickDeployed = false
st.pickTicks = 0
r.resetStagnation()
if st.settingDefense or mode == "defense_save" then
st.settingDefense = false
st.hubTicks = 0
r.trace("arena_defense_saved", { via = anchorName or mode })
return sHub
end
st.battlesThisVisit = st.battlesThisVisit + 1
if summary then
summary.arenaBattles = (summary.arenaBattles or 0) + 1
end
st.combatTicks = 0
st.challengeTaps = 0
enterCombatCritical(r)
r.trace("arena_battle_start", {
battle = st.battlesThisVisit,
total = summary and summary.arenaBattles or st.battlesThisVisit,
mode = mode or "hero_pick",
})
return sCombat
end
if nav.isArenaScreen(r, anchors)
or (anchors.modal_arena_list_header and r.exists("modal_arena_list_header", { quiet = true })) then
st.hubTicks = 0
return sHub
end
if nav.isInCity(r, anchors) then
return finish(r, st.battlesThisVisit > 0 and "battles_complete" or "returned_to_city")
end
st.pickTicks = st.pickTicks + 1
if st.pickTicks >= 5 then
st.exitReason = "pick_timeout"
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sCombat, function(r)
tracker.inArenaFlow = true
if anchors.arena_result_vs_badge and r.exists("arena_result_vs_badge", { quiet = true }) then
leaveCombatCritical(r)
r.tap(720, 3085, { attach = "bottom", label = "arena_result_exit", afterMs = delay + 650 })
st.combatTicks = 0
st.hubTicks = 0
st.quickDeployed = false
r.resetStagnation()
r.trace("arena_battle_done", {
battle = st.battlesThisVisit,
total = summary and summary.arenaBattles or st.battlesThisVisit,
})
if st.battlesThisVisit >= maxBattles then
st.exitReason = "battles_complete"
st.exitTicks = 0
return sExit
end
return sHub
end
if nav.isArenaScreen(r, anchors)
or (anchors.modal_arena_list_header and r.exists("modal_arena_list_header", { quiet = true })) then
leaveCombatCritical(r)
st.combatTicks = 0
st.hubTicks = 0
st.quickDeployed = false
r.trace("arena_battle_done", {
battle = st.battlesThisVisit,
source = "returned_to_hub",
total = summary and summary.arenaBattles or st.battlesThisVisit,
})
if st.battlesThisVisit >= maxBattles then
st.exitReason = "battles_complete"
st.exitTicks = 0
return sExit
end
return sHub
end
if nav.isInCity(r, anchors) then
leaveCombatCritical(r)
return finish(r, st.battlesThisVisit > 0 and "battles_complete" or "returned_to_city")
end
if st.combatTicks < 24 then
st.combatTicks = st.combatTicks + 1
r.heartbeat("arena_combat")
r.sleep(1500)
return
end
leaveCombatCritical(r)
r.trace("arena_combat_timeout", { combatTicks = st.combatTicks, battles = st.battlesThisVisit })
st.exitReason = "combat_timeout"
st.exitTicks = 0
return sExit
end)
rt.state(sExit, function(r)
leaveCombatCritical(r)
if nav.isInCity(r, anchors) then
return finish(r, st.exitReason or "exited_to_city")
end
if anchors.arena_result_vs_badge and r.exists("arena_result_vs_badge", { quiet = true }) then
r.tap(720, 3085, { attach = "bottom", label = "arena_result_exit", afterMs = delay + 550 })
st.exitTicks = 0
r.resetStagnation()
return
end
if anchors.modal_arena_list_header and r.exists("modal_arena_list_header", { quiet = true }) then
if anchors.modal_upgrade_close_x and nav.dismissModalCloseX(r, tracker, anchors, "modal_upgrade_close_x", {
reason = "arena_close_challenge_list",
afterMs = delay + 600,
}) then
st.exitTicks = 0
return
end
r.key("back", { afterMs = delay + 600 })
st.exitTicks = 0
return
end
if nav.isQuickQueueOpen(r, anchors) then
nav.closeQuickQueue(r, anchors, delay + 400)
st.exitTicks = 0
return
end
if nav.isArenaScreen(r, anchors)
and anchors.btn_top_left_back_arrow
and nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "exit_arena_back_arrow", verifiedBackArrow = true }) then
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
return sEnter, sHub
end
return M
end
package.loaded["whiteout.mod_store"] = nil
package.preload["whiteout.mod_store"] = function(...)
local nav = require("whiteout.common_nav")
local sharedShop = require("whiteout.shared_shop")
local M = {}
local SAFE_RESOURCE_SLOT_ANCHORS = {
"store_vendor_price_meat_safe",
}
local FREE_REFRESH_ANCHORS = {
"btn_store_vendor_free_refresh",
}
local function pointToRectDist(px, py, rect)
local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
local dx = 0
if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
local dy = 0
if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
return math.sqrt(dx * dx + dy * dy)
end
local function isSafeStoreTap(r, tx, ty, opts)
opts = opts or {}
local sx, sy = r.getScale()
sx = sx or 1.0
sy = sy or 1.0
local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)
if tx >= (1040 * sx) and ty <= (260 * sy) then
return false, "top_right_diamond_plus_zone"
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
return true, nil
end
local function tapCityHudStoreEntry(r, anchors, delayMs)
if anchors and anchors.hud_btn_bag and anchors.hud_btn_alliance then
local bx, by = r.find("hud_btn_bag", { quiet = true })
local ax, ay = r.find("hud_btn_alliance", { quiet = true })
if bx and ax and math.abs(by - ay) <= 90 then
local mx = math.floor((bx + ax) / 2 + 0.5)
local my = math.floor((by + ay) / 2 + 0.5)
r.tap(mx, my, {
raw = true,
label = "store_open_nomadic_merchant",
afterMs = delayMs + 900,
})
return true
end
end
r.tap(841, 3072, {
attach = "bottom",
label = "store_open_nomadic_merchant",
afterMs = delayMs + 900,
})
return true
end
function M.stepVendorStore(r, anchors, tracker, state, opts)
state = state or {}
opts = opts or {}
local summary = opts.summary
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
local maxTrades = tonumber(opts.maxTrades) or 6
local maxFreeRefreshes = tonumber(opts.maxFreeRefreshes) or 2
local labelPrefix = tostring(opts.labelPrefix or "store")
state.trades = state.trades or 0
state.freeRefreshes = state.freeRefreshes or 0
local hazardHit, hazardName = sharedShop.isCurrencyHazardPresent(r, anchors, opts)
if hazardHit then
r.trace("shop_hazard_blocked", { module = "store", hazard = hazardName, trades = state.trades })
return "hazard_blocked", hazardName
end
if not nav.isStoreScreen(r, anchors) then
return "waiting", "vendor_screen_not_visible"
end
if state.trades < maxTrades then
local slotAnchors = opts.safeResourceSlotAnchors or SAFE_RESOURCE_SLOT_ANCHORS
for i = 1, #slotAnchors do
local slotAnchor = slotAnchors[i]
local spec = anchors and anchors[slotAnchor]
if spec then
local px, py, m = r.find(slotAnchor, { quiet = true })
if px then
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeStoreTap(r, tx, ty, opts)
if not safeOk then
r.trace("shop_hazard_blocked", {
module = "store",
reason = unsafeReason,
anchor = slotAnchor,
})
return "hazard_blocked", unsafeReason
end
if type(r.captureEvidence) == "function"
and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
r.captureEvidence("store_before_commit", {
anchor = slotAnchor,
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
end
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = slotAnchor,
label = labelPrefix .. "_" .. slotAnchor,
afterMs = delayMs + 950,
})
if ok then
if tracker and type(tracker.recordTap) == "function" then
tracker.recordTap(slotAnchor, px, py)
end
r.resetStagnation()
if tag == "dry_commit" then
r.trace("store_trade_dry_commit", {
anchor = slotAnchor,
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
return "dry_commit", slotAnchor
end
state.trades = state.trades + 1
if summary then
summary.storeTrades = (summary.storeTrades or 0) + 1
end
r.trace("store_trade_resource_ok", {
anchor = slotAnchor,
trades = state.trades,
total = summary and summary.storeTrades or state.trades,
})
return "bought_resource_slot", slotAnchor
end
end
end
end
end
if state.trades < maxTrades and state.freeRefreshes < maxFreeRefreshes then
local refStatus, refDetail = sharedShop.tryFreeRefresh(r, anchors, state, {
freeRefreshAnchors = opts.freeRefreshAnchors or FREE_REFRESH_ANCHORS,
maxFreeRefreshes = maxFreeRefreshes,
commit = commitFlag,
delayMs = delayMs,
paidHazardRects = opts.paidHazardRects,
labelPrefix = labelPrefix,
})
if refStatus == "dry_commit" then
return "dry_commit", refDetail
elseif refStatus == "refreshed" then
if summary then
summary.storeFreeRefreshes = (summary.storeFreeRefreshes or 0) + 1
end
r.trace("store_free_refreshed", { count = state.freeRefreshes })
return "free_refreshed", refDetail
elseif refStatus == "hazard_blocked" then
return "hazard_blocked", refDetail
end
end
if type(r.persistSet) == "function" then
r.persistSet("store_last_done_ts", os.time())
end
if state.trades > 0 or state.freeRefreshes > 0 then
return "store_done", "trades_or_refresh_complete"
end
return "store_empty", "no_safe_resource_slots"
end
function M.registerStoreFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "loop_store"
local nextState = opts.nextState
local summary = opts.summary
local onDone = opts.onDone
local delay = (tracker and tracker.actionDelayMs) or 650
local maxTrades = tonumber(opts.maxStoreTrades) or 6
local maxFreeRefreshes = tonumber(opts.maxStoreFreeRefreshes) or 2
local sEnter = prefix .. "_enter"
local sAct = prefix .. "_act"
local sExit = prefix .. "_exit"
local st = {
enterTries = 0,
waitTicks = 0,
exitTicks = 0,
outcome = "unknown",
vendor = { trades = 0, freeRefreshes = 0 },
}
local function resetFlow()
st.enterTries = 0
st.waitTicks = 0
st.exitTicks = 0
st.outcome = "unknown"
st.vendor.trades = 0
st.vendor.freeRefreshes = 0
end
local function finish(r, reason)
local finalReason = reason or st.outcome or "store_done"
local trades = st.vendor.trades
local refreshes = st.vendor.freeRefreshes
nav.persistSet(r, "store_last_done_ts", os.time())
r.trace("store_done", { reason = finalReason, trades = trades, freeRefreshes = refreshes })
if type(onDone) == "function" then
onDone(r, finalReason, trades, refreshes)
end
resetFlow()
tracker.resetStreak()
if nextState then return nextState end
r.succeed("store_complete")
end
rt.state(sEnter, function(r)
if nav.isStoreScreen(r, anchors) then
st.waitTicks = 0
return sAct
end
if select(1, sharedShop.isCurrencyHazardPresent(r, anchors, opts)) then
st.outcome = "hazard_blocked"
nav.persistSet(r, "store_last_done_ts", os.time())
st.exitTicks = 0
return sExit
end
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
local lastStoreTs = tonumber(nav.persistGet(r, "store_last_done_ts")) or 0
if lastStoreTs > 0 and (os.time() - lastStoreTs) < 14400 then
st.outcome = "store_cooldown_skip"
return finish(r, "store_cooldown_skip")
end
if st.enterTries >= 1 then
st.outcome = "store_not_unlocked"
nav.persistSet(r, "store_last_done_ts", os.time())
return finish(r, "store_not_unlocked")
end
st.enterTries = st.enterTries + 1
st.waitTicks = 0
tapCityHudStoreEntry(r, anchors, delay)
r.resetStagnation()
r.trace("store_enter_tap_hud", { attempt = st.enterTries })
return
end
st.waitTicks = st.waitTicks + 1
local maxWait = (st.enterTries >= 1) and 8 or 3
if st.waitTicks >= maxWait then
st.outcome = "store_non_vendor_abort"
nav.persistSet(r, "store_last_done_ts", os.time())
st.exitTicks = 0
return sExit
end
if st.enterTries >= 1 and st.waitTicks == 4 then
r.heartbeat("store_open_transition")
end
r.sleep(450)
end)
rt.state(sAct, function(r)
local status, detail = M.stepVendorStore(r, anchors, tracker, st.vendor, {
summary = summary,
commit = true,
delayMs = delay,
maxTrades = maxTrades,
maxFreeRefreshes = maxFreeRefreshes,
labelPrefix = "store",
})
if status == "bought_resource_slot" or status == "free_refreshed" then
st.waitTicks = 0
return
end
if status == "dry_commit" or status == "store_done" or status == "store_empty" or status == "hazard_blocked" then
st.outcome = status
r.trace("store_act_finish", { outcome = status, detail = detail, trades = st.vendor.trades, freeRefreshes = st.vendor.freeRefreshes })
st.exitTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = st.vendor.trades > 0 and "store_done" or "store_empty"
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
return finish(r, st.outcome)
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks > 8 then
return finish(r, st.outcome or "exit_timeout")
end
sharedShop.exitShop(r, anchors, nav, tracker, { delayMs = delay })
end)
return sEnter
end
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
opts = opts or {}
local delay = (tracker and tracker.actionDelayMs) or 650
local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
local sHoming = "homing_to_city"
local sEnter = "store_solo_enter"
local sAct = "store_solo_act"
local sExit = "store_homing_exit"
local st = {
homingSteps = 0,
homingIdleSteps = 0,
enterTries = 0,
waitTicks = 0,
exitSteps = 0,
exitIdleSteps = 0,
outcome = "unknown",
vendor = { trades = 0, freeRefreshes = 0 },
}
local function resetSoloState()
st.homingSteps = 0
st.homingIdleSteps = 0
st.enterTries = 0
st.waitTicks = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.outcome = "unknown"
st.vendor.trades = 0
st.vendor.freeRefreshes = 0
end
rt.state(sHoming, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
st.homingSteps = 0
st.homingIdleSteps = 0
st.enterTries = 0
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("store_pre_homing_city", { phase = "phase0" })
end
r.trace("store_homing_ready", {})
return sEnter
end
st.homingSteps = st.homingSteps + 1
if st.homingSteps > maxPreHomingSteps then
r.trace("store_homing_failed", { steps = st.homingSteps })
r.fail("HOMING_FAILED")
return
end
local _, exitTag = sharedShop.exitShop(r, anchors, nav, tracker, { delayMs = delay })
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
if nav.isStoreScreen(r, anchors)
or select(1, sharedShop.isCurrencyHazardPresent(r, anchors, opts)) then
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("store_vendor_entered", {})
end
return sAct
end
if nav.isInCity(r, anchors) then
if st.enterTries >= 1 then
st.outcome = "store_not_unlocked"
if type(r.persistSet) == "function" then
r.persistSet("store_last_done_ts", os.time())
end
r.trace("store_not_unlocked", { reason = "vendor_screen_did_not_open" })
st.exitSteps = 0
return sExit
end
st.enterTries = st.enterTries + 1
st.waitTicks = 0
tapCityHudStoreEntry(r, anchors, delay)
r.resetStagnation()
r.trace("store_solo_open_hud", { attempt = st.enterTries })
return
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "store_non_vendor_abort"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepVendorStore(r, anchors, tracker, st.vendor, {
commit = true,
delayMs = delay,
maxTrades = tonumber(opts.maxStoreTrades) or 1,
maxFreeRefreshes = tonumber(opts.maxStoreFreeRefreshes) or 1,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "store_solo",
})
if status == "dry_commit" or status == "bought_resource_slot" or status == "free_refreshed"
or status == "store_done" or status == "store_empty" or status == "hazard_blocked" then
st.outcome = status
r.trace("store_solo_act_finish", { outcome = status, detail = detail, trades = st.vendor.trades, freeRefreshes = st.vendor.freeRefreshes })
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "store_empty"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
local finalOutcome = st.outcome
local trades = st.vendor.trades
local refreshes = st.vendor.freeRefreshes
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("store_post_homing_city", { outcome = finalOutcome, trades = trades, freeRefreshes = refreshes })
end
r.trace("store_solo_done", { outcome = finalOutcome, trades = trades, freeRefreshes = refreshes })
resetSoloState()
r.succeed("store_solo_complete")
return
end
st.exitSteps = st.exitSteps + 1
if st.exitSteps > maxPostHomingSteps then
r.trace("store_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
resetSoloState()
r.fail("POST_HOMING_FAILED")
return
end
local _, exitTag = sharedShop.exitShop(r, anchors, nav, tracker, { delayMs = delay })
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
end
package.loaded["whiteout.mod_hero_equip"] = nil
package.preload["whiteout.mod_hero_equip"] = function(...)
local nav = require("whiteout.common_nav")
local M = {}
local DRILL_COOLDOWN_SEC = 14400
local EQUIP_COOLDOWN_SEC = 14400
local HERO_SPEND_HAZARDS = {
"modal_cash_shop_header",
"modal_first_topup_header",
"modal_milestone_pack_close_x",
"btn_diamond_instant_yellow",
"btn_instant_finish_diamond_bottom",
"btn_buy_use_yellow",
"modal_get_more_header",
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
function M.isSpendHazardPresent(r, anchors, opts)
opts = opts or {}
if not anchors then return false, nil end
local list = opts.hazardAnchors or HERO_SPEND_HAZARDS
for i = 1, #list do
local name = list[i]
if anchors[name] and r.exists(name, { quiet = true }) then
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
if tx >= (1040 * sx) and ty <= (260 * sy) then
return false, "top_right_diamond_plus_zone"
end
if opts.inDrillCamp and ty >= (2600 * sy) then
return false, "drill_locked_padlock_row"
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
local function isCooldownReady(r, key, sec)
if type(r.persistGet) ~= "function" then return true end
local lastTs = tonumber(r.persistGet(key)) or 0
return (os.time() - lastTs) >= sec
end
function M.stepDrillOrEquip(r, anchors, tracker, state, opts)
state = state or {}
opts = opts or {}
local summary = opts.summary
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
local labelPrefix = tostring(opts.labelPrefix or "hero_equip")
local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
if hazardHit then
r.trace("hero_equip_hazard_blocked", { hazard = hazardName })
return "hazard_blocked", hazardName
end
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
state.drillAssigned = (state.drillAssigned or 0) + 1
if summary then
summary.heroDrillAssigned = (summary.heroDrillAssigned or 0) + 1
end
r.trace("hero_drill_assigned", { count = state.drillAssigned })
return "drill_assigned", "btn_hero_drill_empty_plus"
end
end
end
if type(r.persistSet) == "function" then
r.persistSet("hero_drill_ts", os.time())
end
r.trace("drill_slots_full", { assigned = state.drillAssigned or 0 })
return "drill_slots_full", "row1_full"
end
if M.isHeroDetailScreen(r, anchors) then
if M.isEquipTabLocked(r, anchors) then
if type(r.persistSet) == "function" then
r.persistSet("hero_equip_ts", os.time())
end
r.trace("hero_equip_not_unlocked", { reason = "equip_tab_padlock_lv15" })
return "equip_locked", "equip_tab_padlock_lv15"
end
local gearAnchors = opts.safeGearAnchors or { "btn_confirm_blue" }
for i = 1, #gearAnchors do
local ga = gearAnchors[i]
local spec = anchors and anchors[ga]
if spec then
local px, py, m = r.find(ga, { quiet = true })
if px then
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeHeroEquipTap(r, tx, ty, opts)
if not safeOk then
r.trace("hero_equip_hazard_blocked", { reason = unsafeReason, anchor = ga })
return "hazard_blocked", unsafeReason
end
if type(r.captureEvidence) == "function"
and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
r.captureEvidence("hero_equip_before_commit", {
anchor = ga,
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
end
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = ga,
label = labelPrefix .. "_" .. ga,
afterMs = delayMs + 700,
})
if ok then
r.resetStagnation()
if tag == "dry_commit" then
r.trace("hero_equip_dry_commit", { anchor = ga })
return "dry_commit", ga
end
state.gearEquipped = (state.gearEquipped or 0) + 1
if summary then
summary.heroGearEquipped = (summary.heroGearEquipped or 0) + 1
end
r.trace("hero_gear_equipped", { anchor = ga, count = state.gearEquipped })
return "gear_equipped", ga
end
end
end
end
if type(r.persistSet) == "function" then
r.persistSet("hero_equip_ts", os.time())
end
r.trace("hero_equip_empty", {})
return "equip_locked", "no_free_gear_action"
end
return "waiting", "not_on_drill_or_detail"
end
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
drillTapped = false,
waitTicks = 0,
exitTicks = 0,
outcome = "unknown",
work = { drillAssigned = 0, gearEquipped = 0 },
}
local function resetFlow()
st.enterTries = 0
st.drillTapped = false
st.waitTicks = 0
st.exitTicks = 0
st.outcome = "unknown"
st.work.drillAssigned = 0
st.work.gearEquipped = 0
end
local function finish(r, reason)
local finalReason = reason or st.outcome or "hero_equip_done"
r.trace("hero_equip_done", {
reason = finalReason,
drillAssigned = st.work.drillAssigned,
gearEquipped = st.work.gearEquipped,
})
if type(onDone) == "function" then
onDone(r, finalReason, st.work.drillAssigned, st.work.gearEquipped)
end
resetFlow()
tracker.resetStreak()
if nextState then return nextState end
r.succeed("hero_equip_complete")
end
rt.state(sEnter, function(r)
if M.isDrillCampScreen(r, anchors) or M.isHeroDetailScreen(r, anchors) then
st.waitTicks = 0
return sAct
end
if anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }) then
if not st.drillTapped and isCooldownReady(r, "hero_drill_ts", DRILL_COOLDOWN_SEC)
and anchors.btn_hero_drill_camp_entry
and r.tapAnchor("btn_hero_drill_camp_entry", { quiet = true, afterMs = delay + 750 }) then
st.drillTapped = true
st.waitTicks = 0
r.resetStagnation()
r.trace("hero_equip_open_drill_camp", {})
return sAct
end
st.outcome = "drill_not_unlocked"
if type(r.persistSet) == "function" then
r.persistSet("hero_drill_ts", os.time())
end
st.exitTicks = 0
return sExit
end
if nav.isInCity(r, anchors) and anchors.hud_btn_hero then
if st.enterTries >= 2 then
return finish(r, "hero_locked")
end
st.enterTries = st.enterTries + 1
if r.tapAnchor("hud_btn_hero", { quiet = true, afterMs = delay + 800 }) then
st.waitTicks = 0
return
end
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepDrillOrEquip(r, anchors, tracker, st.work, {
summary = summary,
commit = true,
delayMs = delay,
labelPrefix = "hero_equip",
})
if status == "drill_assigned" then
st.outcome = "drill_assigned"
st.exitTicks = 0
return sExit
end
if status == "dry_commit" or status == "gear_equipped" or status == "drill_slots_full"
or status == "equip_locked" or status == "hazard_blocked" then
st.outcome = status
r.trace("hero_equip_act_finish", { outcome = status, detail = detail })
st.exitTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "hero_equip_empty"
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return finish(r, st.outcome)
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks > 8 then
return finish(r, st.outcome or "exit_timeout")
end
if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "hero_equip_exit" }) then
if not nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
r.key("back", { afterMs = delay + 450 })
end
end
end)
return sEnter
end
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
opts = opts or {}
local delay = (tracker and tracker.actionDelayMs) or 650
local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
local sHoming = "homing_to_city"
local sEnter = "hero_equip_solo_enter"
local sAct = "hero_equip_solo_act"
local sExit = "hero_equip_homing_exit"
local st = {
homingSteps = 0,
homingIdleSteps = 0,
enterTries = 0,
drillTapped = false,
waitTicks = 0,
exitSteps = 0,
exitIdleSteps = 0,
outcome = "unknown",
work = { drillAssigned = 0, gearEquipped = 0 },
}
local function resetSoloState()
st.homingSteps = 0
st.homingIdleSteps = 0
st.enterTries = 0
st.drillTapped = false
st.waitTicks = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.outcome = "unknown"
st.work.drillAssigned = 0
st.work.gearEquipped = 0
end
local function exitOneStep(r)
if anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 450 }) then
return true, "close_x"
end
if anchors.btn_top_left_back_arrow and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 550 }) then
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
st.drillTapped = false
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("hero_equip_pre_homing_city", { phase = "phase0" })
end
r.trace("hero_equip_homing_ready", {})
return sEnter
end
st.homingSteps = st.homingSteps + 1
if st.homingSteps > maxPreHomingSteps then
r.trace("hero_equip_homing_failed", { steps = st.homingSteps })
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
if M.isDrillCampScreen(r, anchors)
or M.isHeroDetailScreen(r, anchors)
or select(1, M.isSpendHazardPresent(r, anchors, opts)) then
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("hero_equip_entered", {})
end
return sAct
end
if anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }) then
if not st.drillTapped and anchors.btn_hero_drill_camp_entry
and r.tapAnchor("btn_hero_drill_camp_entry", { quiet = true, afterMs = delay + 750 }) then
st.drillTapped = true
st.waitTicks = 0
r.resetStagnation()
r.trace("hero_equip_solo_open_drill", {})
return
end
st.outcome = "drill_not_unlocked"
if type(r.persistSet) == "function" then
r.persistSet("hero_drill_ts", os.time())
end
st.exitSteps = 0
return sExit
end
if nav.isInCity(r, anchors) then
if st.enterTries >= 2 then
st.outcome = "hero_locked"
st.exitSteps = 0
return sExit
end
st.enterTries = st.enterTries + 1
if anchors.hud_btn_hero
and r.tapAnchor("hud_btn_hero", { quiet = true, afterMs = delay + 800 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("hero_equip_solo_open_hall", { attempt = st.enterTries })
return
end
st.outcome = "hero_locked"
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "drill_not_unlocked"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepDrillOrEquip(r, anchors, tracker, st.work, {
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "hero_equip_solo",
})
if status == "dry_commit" or status == "drill_assigned" or status == "gear_equipped"
or status == "drill_slots_full" or status == "equip_locked" or status == "hazard_blocked" then
st.outcome = status
r.trace("hero_equip_solo_act_finish", { outcome = status, detail = detail })
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "hero_equip_empty"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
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
st.exitSteps = st.exitSteps + 1
if st.exitSteps > maxPostHomingSteps then
r.trace("hero_equip_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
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
end
package.loaded["whiteout.mod_ranked_events"] = nil
package.preload["whiteout.mod_ranked_events"] = function(...)
local nav = require("whiteout.common_nav")
local sharedEventClaim = require("whiteout.shared_event_claim")
local M = {}
local RANKED_EVENTS_COOLDOWN_SEC = 10800
local RANKED_CLAIM_ANCHORS = {
"btn_event_claim_green_16x9",
"btn_event_claim_green",
"btn_claim_green",
"btn_mission_claim_green",
}
local RANKED_CHEST_ANCHORS = {
"event_milestone_chest_glow",
}
local RANKED_TAB_ANCHORS = {
"event_tab_inactive_red_dot",
"event_tab_inactive_red_dot_16x9",
}
local RANKED_PAID_HAZARD_ANCHORS = {
"modal_cash_shop_header",
"modal_first_topup_banner",
"modal_first_topup_close_x",
"modal_milestone_pack_close_x",
"btn_diamond_instant_yellow",
"btn_instant_finish_diamond_bottom",
"btn_buy_use_yellow",
"modal_hire_builder_queue",
}
local DEFAULT_RANKED_HAZARD_RECTS = {
{ 1040, 10, 1440, 260 },
{ 1210, 670, 1410, 840 },
{ 60, 760, 290, 990 },
{ 90, 2935, 1350, 3160 },
}
function M.isRankedEventScreen(r, anchors)
if not anchors then return false end
if nav.isOnCityOrWorldHud(r, anchors) then return false end
return sharedEventClaim.isEventHubScreen(r, anchors)
or (anchors.ranked_event_svs_stage_marker and r.exists("ranked_event_svs_stage_marker", { quiet = true }))
or (anchors.ranked_event_turntable_marker and r.exists("ranked_event_turntable_marker", { quiet = true }))
or false
end
function M.isTurntablePaidSpinPresent(r, anchors)
if not anchors then return false end
return (anchors.hazard_turntable_paid_spin_yellow
and r.exists("hazard_turntable_paid_spin_yellow", { quiet = true })) == true
end
local function mergeHazardRects(extraRects)
local out = {}
for i = 1, #DEFAULT_RANKED_HAZARD_RECTS do
out[#out + 1] = DEFAULT_RANKED_HAZARD_RECTS[i]
end
if type(extraRects) == "table" then
for i = 1, #extraRects do
out[#out + 1] = extraRects[i]
end
end
return out
end
function M.stepRankedEventClaim(r, anchors, state, opts)
state = state or {}
opts = opts or {}
local summary = opts.summary
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or 650
local maxClaims = tonumber(opts.maxClaims) or 10
local maxChestClaims = tonumber(opts.maxChestClaims) or 6
local maxTabSwitches = tonumber(opts.maxTabSwitches) or 5
local labelPrefix = tostring(opts.labelPrefix or "ranked_events")
state.claims = state.claims or 0
state.chestClaims = state.chestClaims or 0
state.tabSwitches = state.tabSwitches or 0
state.paidTabsSkipped = state.paidTabsSkipped or 0
local hazardHit, hazardName = sharedEventClaim.isPaidPassHazardPresent(r, anchors, {
paidHazardAnchors = opts.paidHazardAnchors or RANKED_PAID_HAZARD_ANCHORS,
})
if hazardHit then
r.trace("ranked_events_paid_tab_skipped", { reason = hazardName, claims = state.claims })
return "hazard_blocked", hazardName
end
if M.isTurntablePaidSpinPresent(r, anchors) then
state.paidTabsSkipped = state.paidTabsSkipped + 1
r.trace("ranked_events_paid_tab_skipped", {
reason = "turntable_paid_spin_blocked",
skipped = state.paidTabsSkipped,
})
if state.paidTabsSkipped <= 2 and state.tabSwitches < maxTabSwitches then
for i = 1, #RANKED_TAB_ANCHORS do
local ta = RANKED_TAB_ANCHORS[i]
if anchors[ta] and r.tapAnchor(ta, { quiet = true, afterMs = delayMs + 600 }) then
state.tabSwitches = state.tabSwitches + 1
r.resetStagnation()
return "paid_tab_skipped", ta
end
end
end
return "hazard_blocked", "turntable_paid_spin_blocked"
end
if not M.isRankedEventScreen(r, anchors) then
return "waiting", "not_on_ranked_events_screen"
end
local status, detail = sharedEventClaim.stepClaim(r, anchors, state, {
summary = summary,
commit = commitFlag,
delayMs = delayMs,
maxClaims = maxClaims,
maxChestClaims = maxChestClaims,
maxTabSwitches = maxTabSwitches,
claimAnchors = opts.claimAnchors or RANKED_CLAIM_ANCHORS,
chestAnchors = opts.chestAnchors or RANKED_CHEST_ANCHORS,
tabAnchors = opts.tabAnchors or RANKED_TAB_ANCHORS,
paidHazardAnchors = opts.paidHazardAnchors or RANKED_PAID_HAZARD_ANCHORS,
paidHazardRects = mergeHazardRects(opts.paidHazardRects),
minSafeMarginPx = tonumber(opts.minSafeMarginPx) or 24,
labelPrefix = labelPrefix,
})
if status == "dry_commit" then
if type(r.captureEvidence) == "function" then
r.captureEvidence("ranked_events_before_commit", { anchor = detail })
end
r.trace("ranked_event_dry_commit", { anchor = detail })
return "dry_commit", detail
elseif status == "claimed" then
if summary then
summary.rankedEventClaims = (summary.rankedEventClaims or 0) + 1
end
r.trace("ranked_event_claimed", {
anchor = detail,
count = state.claims,
total = summary and summary.rankedEventClaims or state.claims,
})
return "claimed", detail
elseif status == "claimed_chest" then
if summary then
summary.rankedEventClaims = (summary.rankedEventClaims or 0) + 1
end
r.trace("milestone_chest_claimed", {
anchor = detail,
count = state.chestClaims,
total = summary and summary.rankedEventClaims or state.chestClaims,
})
return "claimed_chest", detail
elseif status == "switched_tab" then
return "switched_tab", detail
elseif status == "hazard_blocked" then
r.trace("ranked_events_paid_tab_skipped", { reason = detail })
return "hazard_blocked", detail
elseif status == "done" then
if type(r.persistSet) == "function" then
r.persistSet("ranked_events_done_ts", os.time())
end
if (state.claims + state.chestClaims) > 0 then
r.trace("ranked_events_all_claimed", { claims = state.claims, chests = state.chestClaims })
else
r.trace("ranked_events_none_active", { tabSwitches = state.tabSwitches })
end
return "all_claimed", detail
end
return "waiting", detail
end
function M.registerRankedEventsFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "loop_ranked_events"
local nextState = opts.nextState
local summary = opts.summary
local onDone = opts.onDone
local delay = (tracker and tracker.actionDelayMs) or 650
local sEnter = prefix .. "_enter"
local sAct = prefix .. "_act"
local sExit = prefix .. "_exit"
local st = {
enterTries = 0,
waitTicks = 0,
exitTicks = 0,
outcome = "unknown",
claim = { claims = 0, chestClaims = 0, tabSwitches = 0, paidTabsSkipped = 0 },
}
local function resetFlow()
st.enterTries = 0
st.waitTicks = 0
st.exitTicks = 0
st.outcome = "unknown"
st.claim.claims = 0
st.claim.chestClaims = 0
st.claim.tabSwitches = 0
st.claim.paidTabsSkipped = 0
end
local function finish(r, reason)
local finalReason = reason or st.outcome or "ranked_events_done"
local total = st.claim.claims + st.claim.chestClaims
r.trace("ranked_events_done", { reason = finalReason, claimed = total })
if type(onDone) == "function" then
onDone(r, finalReason, total)
end
resetFlow()
tracker.resetStreak()
if nextState then return nextState end
r.succeed("ranked_events_complete")
end
rt.state(sEnter, function(r)
if M.isRankedEventScreen(r, anchors) or M.isTurntablePaidSpinPresent(r, anchors) then
st.waitTicks = 0
return sAct
end
if nav.isInCity(r, anchors) then
local hasEntry, entryAnchor = sharedEventClaim.hasEventHudEntry(r, anchors)
if hasEntry and entryAnchor and st.enterTries < 2 then
st.enterTries = st.enterTries + 1
if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 900 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("ranked_events_open_hub", { anchor = entryAnchor })
return
end
end
if type(r.persistSet) == "function" then
r.persistSet("ranked_events_done_ts", os.time())
end
r.trace("ranked_events_none_active", { reason = "no_hud_red_dot" })
return finish(r, "ranked_events_none_active")
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepRankedEventClaim(r, anchors, st.claim, {
summary = summary,
commit = true,
delayMs = delay,
maxClaims = tonumber(opts.maxRankedEventClaims) or 10,
maxChestClaims = tonumber(opts.maxRankedChestClaims) or 6,
maxTabSwitches = tonumber(opts.maxRankedTabSwitches) or 5,
labelPrefix = "ranked_events",
})
if status == "claimed" or status == "claimed_chest" or status == "switched_tab" or status == "paid_tab_skipped" then
st.waitTicks = 0
return
end
if status == "dry_commit" or status == "all_claimed" or status == "hazard_blocked" then
st.outcome = status
r.trace("ranked_events_act_finish", { outcome = status, detail = detail })
st.exitTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "ranked_events_none_active"
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return finish(r, st.outcome)
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks > 8 then
return finish(r, st.outcome or "exit_timeout")
end
sharedEventClaim.exitEventHub(r, anchors, nav, tracker, { delayMs = delay })
end)
return sEnter
end
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
opts = opts or {}
local delay = (tracker and tracker.actionDelayMs) or 650
local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
local sHoming = "homing_to_city"
local sEnter = "ranked_events_solo_enter"
local sAct = "ranked_events_solo_act"
local sExit = "ranked_events_homing_exit"
local st = {
homingSteps = 0,
homingIdleSteps = 0,
enterTries = 0,
waitTicks = 0,
exitSteps = 0,
exitIdleSteps = 0,
outcome = "unknown",
claim = { claims = 0, chestClaims = 0, tabSwitches = 0, paidTabsSkipped = 0 },
}
local function resetSoloState()
st.homingSteps = 0
st.homingIdleSteps = 0
st.enterTries = 0
st.waitTicks = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.outcome = "unknown"
st.claim.claims = 0
st.claim.chestClaims = 0
st.claim.tabSwitches = 0
st.claim.paidTabsSkipped = 0
end
rt.state(sHoming, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
st.homingSteps = 0
st.homingIdleSteps = 0
st.enterTries = 0
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("ranked_events_pre_homing_city", { phase = "phase0" })
end
r.trace("ranked_events_homing_ready", {})
return sEnter
end
st.homingSteps = st.homingSteps + 1
if st.homingSteps > maxPreHomingSteps then
r.trace("ranked_events_homing_failed", { steps = st.homingSteps })
r.fail("HOMING_FAILED")
return
end
local _, exitTag = sharedEventClaim.exitEventHub(r, anchors, nav, tracker, { delayMs = delay })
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
if M.isRankedEventScreen(r, anchors)
or M.isTurntablePaidSpinPresent(r, anchors)
or select(1, sharedEventClaim.isPaidPassHazardPresent(r, anchors, { paidHazardAnchors = RANKED_PAID_HAZARD_ANCHORS })) then
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("ranked_events_entered", {})
end
return sAct
end
if nav.isInCity(r, anchors) then
local hasEntry, entryAnchor = sharedEventClaim.hasEventHudEntry(r, anchors)
if hasEntry and entryAnchor and st.enterTries < 2 then
st.enterTries = st.enterTries + 1
if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 900 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("ranked_events_solo_open_hub", { anchor = entryAnchor })
return
end
end
st.outcome = "ranked_events_none_active"
if type(r.persistSet) == "function" then
r.persistSet("ranked_events_done_ts", os.time())
end
r.trace("ranked_events_none_active", { reason = "no_hud_red_dot" })
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "ranked_events_none_active"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepRankedEventClaim(r, anchors, st.claim, {
commit = true,
delayMs = delay,
maxClaims = tonumber(opts.maxRankedEventClaims) or 1,
maxChestClaims = tonumber(opts.maxRankedChestClaims) or 1,
maxTabSwitches = tonumber(opts.maxRankedTabSwitches) or 2,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "ranked_events_solo",
})
if status == "switched_tab" or status == "paid_tab_skipped" then
st.waitTicks = 0
return
end
if status == "dry_commit" or status == "claimed" or status == "claimed_chest"
or status == "all_claimed" or status == "hazard_blocked" then
st.outcome = status
r.trace("ranked_events_solo_act_finish", { outcome = status, detail = detail })
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "ranked_events_none_active"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
local finalOutcome = st.outcome
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("ranked_events_post_homing_city", { outcome = finalOutcome })
end
r.trace("ranked_events_solo_done", { outcome = finalOutcome })
resetSoloState()
r.succeed("ranked_events_solo_complete")
return
end
st.exitSteps = st.exitSteps + 1
if st.exitSteps > maxPostHomingSteps then
r.trace("ranked_events_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
resetSoloState()
r.fail("POST_HOMING_FAILED")
return
end
local _, exitTag = sharedEventClaim.exitEventHub(r, anchors, nav, tracker, { delayMs = delay })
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
end
package.loaded["whiteout.mod_auto_rally"] = nil
package.preload["whiteout.mod_auto_rally"] = function(...)
local nav = require("whiteout.common_nav")
local sharedMarch = require("whiteout.shared_march")
local M = {}
local AUTO_RALLY_RENEW_SEC = 27000
local AUTO_RALLY_HAZARD_ANCHORS = {
"modal_cash_shop_header",
"modal_first_topup_banner",
"modal_first_topup_close_x",
"modal_milestone_pack_close_x",
"btn_diamond_instant_yellow",
"btn_instant_finish_diamond_bottom",
"btn_buy_use_yellow",
"modal_hire_builder_queue",
"modal_march_queue_full_header",
}
local function pointToRectDist(px, py, rect)
local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
local dx = 0
if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
local dy = 0
if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
return math.sqrt(dx * dx + dy * dy)
end
function M.isSpendHazardPresent(r, anchors, opts)
opts = opts or {}
if not anchors then return false, nil end
local list = opts.hazardAnchors or AUTO_RALLY_HAZARD_ANCHORS
for i = 1, #list do
local name = list[i]
if anchors[name] and r.exists(name, { quiet = true }) then
return true, name
end
end
return sharedMarch.isMarchSpendHazard(r, anchors, opts)
end
local function isSafeAutoRallyTap(r, tx, ty, opts)
opts = opts or {}
local sx, sy = r.getScale()
sx = sx or 1.0
sy = sy or 1.0
local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)
if tx >= (1040 * sx) and ty <= (260 * sy) then
return false, "top_right_diamond_plus_zone"
end
if opts.inSettingPopup and tx <= (645 * sx) and ty >= (2470 * sy) then
return false, "left_stop_disable_button_guard"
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
return true, nil
end
function M.isAllianceWarScreen(r, anchors)
if not anchors or not anchors.alliance_war_screen_marker then return false end
if nav.isOnCityOrWorldHud(r, anchors) then return false end
return r.exists("alliance_war_screen_marker", { quiet = true })
end
function M.isAutoRallySettingOpen(r, anchors)
if not anchors or not anchors.auto_rally_setting_marker then return false end
if nav.isOnCityOrWorldHud(r, anchors) then return false end
return r.exists("auto_rally_setting_marker", { quiet = true })
end
local function isOnAllianceHub(r, anchors)
if not anchors then return false end
return (anchors.btn_alliance_war_tile and r.exists("btn_alliance_war_tile", { quiet = true }))
or (anchors.btn_alliance_territory_tile and r.exists("btn_alliance_territory_tile", { quiet = true }))
or (anchors.btn_alliance_help_tile and r.exists("btn_alliance_help_tile", { quiet = true }))
or (anchors.btn_alliance_chest_tile and r.exists("btn_alliance_chest_tile", { quiet = true }))
or false
end
local function isUnalliedScreen(r, anchors)
if not anchors then return false end
return (anchors.alliance_join_screen_marker and r.exists("alliance_join_screen_marker", { quiet = true }))
or (anchors.modal_alliance_welcome_banner and r.exists("modal_alliance_welcome_banner", { quiet = true }))
or false
end
function M.stepAutoRally(r, anchors, tracker, state, opts)
state = state or {}
opts = opts or {}
local summary = opts.summary
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
local labelPrefix = tostring(opts.labelPrefix or "auto_rally")
local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
if hazardHit then
r.trace("auto_rally_hazard_blocked", { hazard = hazardName })
return "hazard_blocked", hazardName
end
if isUnalliedScreen(r, anchors) then
if type(r.persistSet) == "function" then
r.persistSet("auto_rally_enabled_ts", os.time())
end
r.trace("auto_rally_no_alliance", {})
return "no_alliance", "unallied"
end
if M.isAutoRallySettingOpen(r, anchors) then
if anchors.btn_auto_rally_enable_blue then
local px, py, m = r.find("btn_auto_rally_enable_blue", { quiet = true })
if px then
local spec = anchors.btn_auto_rally_enable_blue
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeAutoRallyTap(r, tx, ty, {
inSettingPopup = true,
minSafeMarginPx = opts.minSafeMarginPx,
paidHazardRects = opts.paidHazardRects,
})
if not safeOk then
r.trace("auto_rally_hazard_blocked", { reason = unsafeReason, anchor = "btn_auto_rally_enable_blue" })
return "hazard_blocked", unsafeReason
end
if type(r.captureEvidence) == "function"
and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
r.captureEvidence("auto_rally_before_commit", {
anchor = "btn_auto_rally_enable_blue",
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
end
local prevTs = (type(r.persistGet) == "function") and (tonumber(r.persistGet("auto_rally_enabled_ts")) or 0) or 0
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = "btn_auto_rally_enable_blue",
label = labelPrefix .. "_btn_auto_rally_enable_blue",
afterMs = delayMs + 800,
})
if ok then
r.resetStagnation()
if tag == "dry_commit" then
r.trace("auto_rally_dry_commit", {
anchor = "btn_auto_rally_enable_blue",
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
return "dry_commit", "btn_auto_rally_enable_blue"
end
state.activations = (state.activations or 0) + 1
if summary then
summary.autoRallyActivations = (summary.autoRallyActivations or 0) + 1
end
if type(r.persistSet) == "function" then
r.persistSet("auto_rally_enabled_ts", os.time())
end
local evt = prevTs > 0 and "auto_rally_renewed" or "auto_rally_enabled"
r.trace(evt, {
count = state.activations,
cooldownSec = AUTO_RALLY_RENEW_SEC,
})
return "enabled", evt
end
end
end
if type(r.persistSet) == "function" then
r.persistSet("auto_rally_enabled_ts", os.time())
end
r.trace("auto_rally_already_active", { cooldownSec = AUTO_RALLY_RENEW_SEC })
return "already_active", "enable_btn_inactive"
end
if M.isAllianceWarScreen(r, anchors) then
if not state.autoJoinTapped and anchors.btn_alliance_war_auto_join
and r.tapAnchor("btn_alliance_war_auto_join", { quiet = true, afterMs = delayMs + 750 }) then
state.autoJoinTapped = true
r.resetStagnation()
r.trace("auto_rally_open_setting", {})
return "opened_setting", "btn_alliance_war_auto_join"
end
if type(r.persistSet) == "function" then
r.persistSet("auto_rally_enabled_ts", os.time())
end
r.trace("auto_rally_locked", { reason = "auto_join_btn_absent" })
return "locked", "auto_join_btn_absent"
end
return "waiting", "not_on_war_or_setting"
end
function M.registerAutoRallyFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "loop_auto_rally"
local nextState = opts.nextState
local summary = opts.summary
local onDone = opts.onDone
local delay = (tracker and tracker.actionDelayMs) or 650
local sEnter = prefix .. "_enter"
local sAct = prefix .. "_act"
local sExit = prefix .. "_exit"
local st = {
enterTries = 0,
warTapped = false,
waitTicks = 0,
exitTicks = 0,
outcome = "unknown",
work = { activations = 0, autoJoinTapped = false },
}
local function resetFlow()
st.enterTries = 0
st.warTapped = false
st.waitTicks = 0
st.exitTicks = 0
st.outcome = "unknown"
st.work.activations = 0
st.work.autoJoinTapped = false
end
local function finish(r, reason)
local finalReason = reason or st.outcome or "auto_rally_done"
r.trace("auto_rally_done", { reason = finalReason, activations = st.work.activations })
if type(onDone) == "function" then
onDone(r, finalReason, st.work.activations)
end
resetFlow()
tracker.resetStreak()
if nextState then return nextState end
r.succeed("auto_rally_complete")
end
rt.state(sEnter, function(r)
if M.isAutoRallySettingOpen(r, anchors) or M.isAllianceWarScreen(r, anchors) or isUnalliedScreen(r, anchors) then
st.waitTicks = 0
return sAct
end
if isOnAllianceHub(r, anchors) then
if not st.warTapped and anchors.btn_alliance_war_tile
and r.tapAnchor("btn_alliance_war_tile", { quiet = true, afterMs = delay + 750 }) then
st.warTapped = true
st.waitTicks = 0
r.resetStagnation()
r.trace("auto_rally_open_war", {})
return sAct
end
st.outcome = "auto_rally_locked"
st.exitTicks = 0
return sExit
end
if nav.isInCity(r, anchors) and anchors.hud_btn_alliance then
if st.enterTries >= 2 then
return finish(r, "auto_rally_locked")
end
st.enterTries = st.enterTries + 1
if r.tapAnchor("hud_btn_alliance", { quiet = true, afterMs = delay + 800 }) then
st.waitTicks = 0
return
end
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepAutoRally(r, anchors, tracker, st.work, {
summary = summary,
commit = true,
delayMs = delay,
labelPrefix = "auto_rally",
})
if status == "opened_setting" then
st.waitTicks = 0
return
end
if status == "enabled" or status == "already_active" or status == "dry_commit"
or status == "no_alliance" or status == "locked" or status == "hazard_blocked" then
st.outcome = status
r.trace("auto_rally_act_finish", { outcome = status, detail = detail })
st.exitTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "auto_rally_locked"
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return finish(r, st.outcome)
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks > 8 then
return finish(r, st.outcome or "exit_timeout")
end
if M.isAutoRallySettingOpen(r, anchors) and anchors.modal_upgrade_close_x
and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 450 }) then
return
end
if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "auto_rally_exit" }) then
if not nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
r.key("back", { afterMs = delay + 450 })
end
end
end)
return sEnter
end
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
opts = opts or {}
local delay = (tracker and tracker.actionDelayMs) or 650
local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
local sHoming = "homing_to_city"
local sEnter = "auto_rally_solo_enter"
local sAct = "auto_rally_solo_act"
local sExit = "auto_rally_homing_exit"
local st = {
homingSteps = 0,
homingIdleSteps = 0,
enterTries = 0,
warTapped = false,
waitTicks = 0,
exitSteps = 0,
exitIdleSteps = 0,
outcome = "unknown",
work = { activations = 0, autoJoinTapped = false },
}
local function resetSoloState()
st.homingSteps = 0
st.homingIdleSteps = 0
st.enterTries = 0
st.warTapped = false
st.waitTicks = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.outcome = "unknown"
st.work.activations = 0
st.work.autoJoinTapped = false
end
local function exitOneStep(r)
if anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 450 }) then
return true, "close_x"
end
if anchors.btn_top_left_back_arrow and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 550 }) then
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
st.warTapped = false
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("auto_rally_pre_homing_city", { phase = "phase0" })
end
r.trace("auto_rally_homing_ready", {})
return sEnter
end
st.homingSteps = st.homingSteps + 1
if st.homingSteps > maxPreHomingSteps then
r.trace("auto_rally_homing_failed", { steps = st.homingSteps })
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
if anchors.modal_alliance_switch_close_x
and r.tapAnchor("modal_alliance_switch_close_x", { quiet = true, afterMs = delay + 550 }) then
r.resetStagnation()
return
end
if M.isAutoRallySettingOpen(r, anchors)
or M.isAllianceWarScreen(r, anchors)
or isUnalliedScreen(r, anchors)
or select(1, M.isSpendHazardPresent(r, anchors, opts)) then
st.waitTicks = 0
return sAct
end
if isOnAllianceHub(r, anchors) then
if not st.warTapped and anchors.btn_alliance_war_tile
and r.tapAnchor("btn_alliance_war_tile", { quiet = true, afterMs = delay + 750 }) then
st.warTapped = true
st.waitTicks = 0
r.resetStagnation()
r.trace("auto_rally_solo_open_war", {})
return
end
st.outcome = "auto_rally_locked"
st.exitSteps = 0
return sExit
end
if nav.isInCity(r, anchors) then
if st.enterTries >= 2 then
st.outcome = "auto_rally_locked"
st.exitSteps = 0
return sExit
end
st.enterTries = st.enterTries + 1
if anchors.hud_btn_alliance
and r.tapAnchor("hud_btn_alliance", { quiet = true, afterMs = delay + 800 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("auto_rally_solo_open_alliance", { attempt = st.enterTries })
return
end
st.outcome = "auto_rally_locked"
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "auto_rally_locked"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepAutoRally(r, anchors, tracker, st.work, {
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "auto_rally_solo",
})
if status == "opened_setting" then
st.waitTicks = 0
return
end
if status == "dry_commit" or status == "enabled" or status == "already_active"
or status == "no_alliance" or status == "locked" or status == "hazard_blocked" then
st.outcome = status
r.trace("auto_rally_solo_act_finish", { outcome = status, detail = detail })
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "auto_rally_locked"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
local finalOutcome = st.outcome
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("auto_rally_post_homing_city", { outcome = finalOutcome })
end
r.trace("auto_rally_solo_done", { outcome = finalOutcome })
resetSoloState()
r.succeed("auto_rally_solo_complete")
return
end
st.exitSteps = st.exitSteps + 1
if st.exitSteps > maxPostHomingSteps then
r.trace("auto_rally_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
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
end
package.loaded["whiteout.mod_bank_embassy"] = nil
package.preload["whiteout.mod_bank_embassy"] = function(...)
local nav = require("whiteout.common_nav")
local sharedQueue = require("whiteout.shared_queue")
local M = {}
local BANK_EMBASSY_COOLDOWN_SEC = 14400
local DOMESTIC_HAZARD_ANCHORS = {
"modal_cash_shop_header",
"modal_first_topup_banner",
"modal_first_topup_close_x",
"modal_milestone_pack_close_x",
"btn_diamond_instant_yellow",
"btn_instant_finish_diamond_bottom",
"btn_buy_use_yellow",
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
function M.isSpendHazardPresent(r, anchors, opts)
opts = opts or {}
if not anchors then return false, nil end
local list = opts.hazardAnchors or DOMESTIC_HAZARD_ANCHORS
for i = 1, #list do
local name = list[i]
if anchors[name] and r.exists(name, { quiet = true }) then
return true, name
end
end
return false, nil
end
local function isSafeDomesticTap(r, tx, ty, opts)
opts = opts or {}
local sx, sy = r.getScale()
sx = sx or 1.0
sy = sy or 1.0
local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)
if tx >= (1040 * sx) and ty <= (340 * sy) then
return false, "top_right_cash_or_diamond_zone"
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
return true, nil
end
function M.isCityBuffScreen(r, anchors)
if not anchors or not anchors.city_buff_screen_marker then return false end
if nav.isOnCityOrWorldHud(r, anchors) then return false end
return r.exists("city_buff_screen_marker", { quiet = true })
end
function M.isDailyTodoOpen(r, anchors)
if not anchors then return false end
return (anchors.quick_queue_tab_daily_active and r.exists("quick_queue_tab_daily_active", { quiet = true }))
or (anchors.btn_qq_daily_todo_claim_green and r.exists("btn_qq_daily_todo_claim_green", { quiet = true }))
or false
end
local function tapWhitelistedCommit(r, anchors, anchorName, labelPrefix, delayMs, opts)
local spec = anchors and anchors[anchorName]
if not spec then return false, "missing_anchor" end
local px, py, m = r.find(anchorName, { quiet = true })
if not px then return false, "not_found" end
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeDomesticTap(r, tx, ty, opts)
if not safeOk then
r.trace("bank_embassy_hazard_blocked", { reason = unsafeReason, anchor = anchorName })
return false, "hazard_blocked"
end
if type(r.captureEvidence) == "function"
and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
r.captureEvidence("bank_embassy_before_commit", {
anchor = anchorName,
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
end
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = opts.commit ~= false,
anchor = anchorName,
label = labelPrefix .. "_" .. anchorName,
afterMs = delayMs + 700,
})
if ok then
r.resetStagnation()
if tag == "dry_commit" then
return true, "dry_commit"
end
return true, "committed"
end
return false, "tap_failed"
end
function M.stepBankEmbassy(r, anchors, tracker, state, opts)
state = state or {}
opts = opts or {}
local summary = opts.summary
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
local labelPrefix = tostring(opts.labelPrefix or "bank_embassy")
local allowBankDeposit = opts.allowBankDeposit == true
local maxTodoClaims = tonumber(opts.maxTodoClaims) or 3
state.embassyHelps = state.embassyHelps or 0
state.todoClaims = state.todoClaims or 0
local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
if hazardHit then
r.trace("bank_embassy_hazard_blocked", { hazard = hazardName })
return "hazard_blocked", hazardName
end
if M.isCityBuffScreen(r, anchors) then
if type(r.persistSet) == "function" then
r.persistSet("bank_embassy_done_ts", os.time())
end
r.trace("buff_overview_inspected", { allowBankDeposit = allowBankDeposit })
return "buff_inspected", "city_buff_readonly"
end
if state.embassyHelps < 1 and anchors.btn_city_embassy_help_bubble
and r.exists("btn_city_embassy_help_bubble", { quiet = true }) then
local ok, tag = tapWhitelistedCommit(r, anchors, "btn_city_embassy_help_bubble", labelPrefix, delayMs, opts)
if tag == "hazard_blocked" then
return "hazard_blocked", "btn_city_embassy_help_bubble"
elseif ok and tag == "dry_commit" then
r.trace("embassy_help_dry_commit", { anchor = "btn_city_embassy_help_bubble" })
return "dry_commit", "btn_city_embassy_help_bubble"
elseif ok then
state.embassyHelps = state.embassyHelps + 1
if summary then
summary.bankEmbassyActions = (summary.bankEmbassyActions or 0) + 1
end
r.trace("embassy_helped", { count = state.embassyHelps })
return "embassy_helped", "btn_city_embassy_help_bubble"
end
end
if M.isDailyTodoOpen(r, anchors) then
if state.todoClaims < maxTodoClaims and anchors.btn_qq_daily_todo_claim_green
and r.exists("btn_qq_daily_todo_claim_green", { quiet = true }) then
local ok, tag = tapWhitelistedCommit(r, anchors, "btn_qq_daily_todo_claim_green", labelPrefix, delayMs, opts)
if tag == "hazard_blocked" then
return "hazard_blocked", "btn_qq_daily_todo_claim_green"
elseif ok and tag == "dry_commit" then
r.trace("todo_daily_dry_commit", { anchor = "btn_qq_daily_todo_claim_green" })
return "dry_commit", "btn_qq_daily_todo_claim_green"
elseif ok then
state.todoClaims = state.todoClaims + 1
if summary then
summary.bankEmbassyActions = (summary.bankEmbassyActions or 0) + 1
end
r.trace("todo_daily_claimed", { count = state.todoClaims })
return "todo_claimed", "btn_qq_daily_todo_claim_green"
end
end
if type(r.persistSet) == "function" then
r.persistSet("bank_embassy_done_ts", os.time())
end
if not allowBankDeposit then
r.trace("bank_deposit_blocked_zero_spend", { reason = "allowBankDeposit_false_default" })
end
r.trace("bank_locked", { embassyHelps = state.embassyHelps, todoClaims = state.todoClaims })
return "idle_done", "daily_todo_checked"
end
return "waiting", "not_on_daily_todo_or_buff"
end
function M.registerBankEmbassyFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "loop_bank_embassy"
local nextState = opts.nextState
local summary = opts.summary
local onDone = opts.onDone
local delay = (tracker and tracker.actionDelayMs) or 650
local sEnter = prefix .. "_enter"
local sAct = prefix .. "_act"
local sExit = prefix .. "_exit"
local st = {
qqOpened = false,
dailySwitched = false,
waitTicks = 0,
exitTicks = 0,
outcome = "unknown",
work = { embassyHelps = 0, todoClaims = 0 },
}
local function resetFlow()
st.qqOpened = false
st.dailySwitched = false
st.waitTicks = 0
st.exitTicks = 0
st.outcome = "unknown"
st.work.embassyHelps = 0
st.work.todoClaims = 0
end
local function finish(r, reason)
local finalReason = reason or st.outcome or "bank_embassy_done"
local total = st.work.embassyHelps + st.work.todoClaims
r.trace("bank_embassy_done", { reason = finalReason, actions = total })
if type(onDone) == "function" then
onDone(r, finalReason, total)
end
resetFlow()
tracker.resetStreak()
if nextState then return nextState end
r.succeed("bank_embassy_complete")
end
rt.state(sEnter, function(r)
if M.isCityBuffScreen(r, anchors)
or M.isDailyTodoOpen(r, anchors)
or (anchors.btn_city_embassy_help_bubble and r.exists("btn_city_embassy_help_bubble", { quiet = true })) then
st.waitTicks = 0
return sAct
end
if sharedQueue.isDrawerOpen(r, anchors) then
if not st.dailySwitched then
st.dailySwitched = true
sharedQueue.switchTab(r, anchors, "daily", { delayMs = delay })
st.waitTicks = 0
return
end
st.waitTicks = 0
return sAct
end
if nav.isInCity(r, anchors) and not st.qqOpened then
local ok = sharedQueue.openDrawer(r, anchors, nav, tracker, { delayMs = delay })
if ok then
st.qqOpened = true
st.waitTicks = 0
return
end
st.outcome = "bank_locked"
return finish(r, "bank_locked")
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepBankEmbassy(r, anchors, tracker, st.work, {
summary = summary,
commit = true,
allowBankDeposit = false,
delayMs = delay,
maxTodoClaims = 3,
labelPrefix = "bank_embassy",
})
if status == "embassy_helped" then
if not st.qqOpened then
st.waitTicks = 0
return sEnter
end
st.outcome = "embassy_helped"
st.exitTicks = 0
return sExit
elseif status == "todo_claimed" then
st.waitTicks = 0
return
elseif status == "dry_commit" or status == "buff_inspected" or status == "idle_done" or status == "hazard_blocked" then
st.outcome = status
r.trace("bank_embassy_act_finish", { outcome = status, detail = detail })
st.exitTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "bank_locked"
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not sharedQueue.isDrawerOpen(r, anchors) then
return finish(r, st.outcome)
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks > 8 then
return finish(r, st.outcome or "exit_timeout")
end
if sharedQueue.isDrawerOpen(r, anchors) then
sharedQueue.closeDrawer(r, anchors, nav, tracker, { delayMs = delay })
return
end
if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "bank_embassy_exit" }) then
if not nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
r.key("back", { afterMs = delay + 450 })
end
end
end)
return sEnter
end
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
opts = opts or {}
local delay = (tracker and tracker.actionDelayMs) or 650
local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
local sHoming = "homing_to_city"
local sEnter = "bank_embassy_solo_enter"
local sAct = "bank_embassy_solo_act"
local sExit = "bank_embassy_homing_exit"
local st = {
homingSteps = 0,
homingIdleSteps = 0,
qqOpened = false,
dailySwitched = false,
waitTicks = 0,
exitSteps = 0,
exitIdleSteps = 0,
outcome = "unknown",
work = { embassyHelps = 0, todoClaims = 0 },
}
local function resetSoloState()
st.homingSteps = 0
st.homingIdleSteps = 0
st.qqOpened = false
st.dailySwitched = false
st.waitTicks = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.outcome = "unknown"
st.work.embassyHelps = 0
st.work.todoClaims = 0
end
local function exitOneStep(r)
if sharedQueue.isDrawerOpen(r, anchors) then
sharedQueue.closeDrawer(r, anchors, nav, tracker, { delayMs = delay })
return true, "close_qq"
end
if anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 450 }) then
return true, "close_x"
end
if anchors.btn_top_left_back_arrow and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 550 }) then
return true, "back_arrow"
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
return true, "nav_back"
end
return false, "waiting"
end
rt.state(sHoming, function(r)
if nav.isInCity(r, anchors) and not sharedQueue.isDrawerOpen(r, anchors) then
st.homingSteps = 0
st.homingIdleSteps = 0
st.qqOpened = false
st.dailySwitched = false
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("bank_embassy_pre_homing_city", { phase = "phase0" })
end
r.trace("bank_embassy_homing_ready", {})
return sEnter
end
st.homingSteps = st.homingSteps + 1
if st.homingSteps > maxPreHomingSteps then
r.trace("bank_embassy_homing_failed", { steps = st.homingSteps })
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
if M.isCityBuffScreen(r, anchors)
or M.isDailyTodoOpen(r, anchors)
or (anchors.btn_city_embassy_help_bubble and r.exists("btn_city_embassy_help_bubble", { quiet = true }))
or select(1, M.isSpendHazardPresent(r, anchors, opts)) then
st.waitTicks = 0
return sAct
end
if sharedQueue.isDrawerOpen(r, anchors) then
if not st.dailySwitched then
st.dailySwitched = true
sharedQueue.switchTab(r, anchors, "daily", { delayMs = delay })
st.waitTicks = 0
r.resetStagnation()
r.trace("bank_embassy_solo_switch_daily", {})
return
end
st.waitTicks = 0
return sAct
end
if nav.isInCity(r, anchors) and not st.qqOpened then
local ok = sharedQueue.openDrawer(r, anchors, nav, tracker, { delayMs = delay })
if ok then
st.qqOpened = true
st.waitTicks = 0
r.resetStagnation()
r.trace("bank_embassy_solo_open_qq", {})
return
end
st.outcome = "bank_locked"
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "bank_locked"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepBankEmbassy(r, anchors, tracker, st.work, {
commit = true,
allowBankDeposit = false,
delayMs = delay,
maxTodoClaims = 1,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "bank_embassy_solo",
})
if status == "dry_commit" or status == "embassy_helped" or status == "todo_claimed"
or status == "buff_inspected" or status == "idle_done" or status == "hazard_blocked" then
st.outcome = status
r.trace("bank_embassy_solo_act_finish", { outcome = status, detail = detail })
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "bank_locked"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not sharedQueue.isDrawerOpen(r, anchors) then
local finalOutcome = st.outcome
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("bank_embassy_post_homing_city", { outcome = finalOutcome })
end
r.trace("bank_embassy_solo_done", { outcome = finalOutcome })
resetSoloState()
r.succeed("bank_embassy_solo_complete")
return
end
st.exitSteps = st.exitSteps + 1
if st.exitSteps > maxPostHomingSteps then
r.trace("bank_embassy_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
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
end
package.loaded["whiteout.mod_player"] = nil
package.preload["whiteout.mod_player"] = function(...)
local nav = require("whiteout.common_nav")
local M = {}
local PLAYER_COOLDOWN_SEC = 21600
local PLAYER_HAZARD_ANCHORS = {
"modal_cash_shop_header",
"modal_first_topup_banner",
"modal_first_topup_close_x",
"modal_milestone_pack_close_x",
"btn_diamond_instant_yellow",
"btn_instant_finish_diamond_bottom",
"btn_buy_use_yellow",
"modal_get_more_header",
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
function M.isSpendHazardPresent(r, anchors, opts)
opts = opts or {}
if not anchors then return false, nil end
local list = opts.hazardAnchors or PLAYER_HAZARD_ANCHORS
for i = 1, #list do
local name = list[i]
if anchors[name] and r.exists(name, { quiet = true }) then
return true, name
end
end
return false, nil
end
local function isSafePlayerTap(r, tx, ty, opts)
opts = opts or {}
local sx, sy = r.getScale()
sx = sx or 1.0
sy = sy or 1.0
local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)
if tx >= (1040 * sx) and ty <= (340 * sy) then
return false, "top_right_diamond_plus_zone"
end
local renameRect = { 1180 * sx, 1765 * sy, 1340 * sx, 1920 * sy }
if pointToRectDist(tx, ty, renameRect) < safeMargin then
return false, "btn_rename_diamond_guard"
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
return true, nil
end
function M.isPlayerProfileScreen(r, anchors)
if not anchors then return false end
if nav.isOnCityOrWorldHud(r, anchors) then return false end
return (anchors.player_main_screen_marker and r.exists("player_main_screen_marker", { quiet = true }))
or (anchors.player_troops_overview_marker and r.exists("player_troops_overview_marker", { quiet = true }))
or false
end
function M.stepPlayerProfile(r, anchors, tracker, state, opts)
state = state or {}
opts = opts or {}
local summary = opts.summary
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
local labelPrefix = tostring(opts.labelPrefix or "player")
state.upgrades = state.upgrades or 0
local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
if hazardHit then
r.trace("player_hazard_blocked", { hazard = hazardName })
return "hazard_blocked", hazardName
end
if not M.isPlayerProfileScreen(r, anchors) then
return "waiting", "not_on_player_profile"
end
local safeActionAnchors = opts.safeActionAnchors or { "btn_claim_green" }
for i = 1, #safeActionAnchors do
local name = safeActionAnchors[i]
local spec = anchors and anchors[name]
if spec then
local px, py, m = r.find(name, { quiet = true })
if px then
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafePlayerTap(r, tx, ty, opts)
if not safeOk then
r.trace("player_hazard_blocked", { reason = unsafeReason, anchor = name })
return "hazard_blocked", unsafeReason
end
if type(r.captureEvidence) == "function"
and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
r.captureEvidence("player_before_commit", {
anchor = name,
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
end
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = name,
label = labelPrefix .. "_" .. name,
afterMs = delayMs + 750,
})
if ok then
r.resetStagnation()
if tag == "dry_commit" then
r.trace("player_dry_commit", { anchor = name, x = math.floor(tx + 0.5), y = math.floor(ty + 0.5) })
return "dry_commit", name
end
state.upgrades = state.upgrades + 1
if summary then
summary.playerUpgrades = (summary.playerUpgrades or 0) + 1
end
r.trace("player_gear_upgraded", { anchor = name, count = state.upgrades })
return "upgraded", name
end
end
end
end
if type(r.persistSet) == "function" then
r.persistSet("player_done_ts", os.time())
end
r.trace("player_profile_checked", { upgrades = state.upgrades })
r.trace("player_gear_locked", { cooldownSec = PLAYER_COOLDOWN_SEC })
return "gear_locked", "pre_f22_or_capped"
end
function M.registerPlayerFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "loop_player"
local nextState = opts.nextState
local summary = opts.summary
local onDone = opts.onDone
local delay = (tracker and tracker.actionDelayMs) or 650
local sEnter = prefix .. "_enter"
local sAct = prefix .. "_act"
local sExit = prefix .. "_exit"
local st = {
enterTries = 0,
waitTicks = 0,
exitTicks = 0,
outcome = "unknown",
work = { upgrades = 0 },
}
local function resetFlow()
st.enterTries = 0
st.waitTicks = 0
st.exitTicks = 0
st.outcome = "unknown"
st.work.upgrades = 0
end
local function finish(r, reason)
local finalReason = reason or st.outcome or "player_done"
r.trace("player_done", { reason = finalReason, upgrades = st.work.upgrades })
if type(onDone) == "function" then
onDone(r, finalReason, st.work.upgrades)
end
resetFlow()
tracker.resetStreak()
if nextState then return nextState end
r.succeed("player_complete")
end
rt.state(sEnter, function(r)
if M.isPlayerProfileScreen(r, anchors) then
st.waitTicks = 0
return sAct
end
if nav.isInCity(r, anchors) and anchors.hud_chief_avatar_top_left then
if st.enterTries >= 2 then
return finish(r, "player_avatar_unavailable")
end
st.enterTries = st.enterTries + 1
if r.tapAnchor("hud_chief_avatar_top_left", { quiet = true, afterMs = delay + 800 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("player_open_profile", { attempt = st.enterTries })
return
end
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepPlayerProfile(r, anchors, tracker, st.work, {
summary = summary,
commit = true,
delayMs = delay,
labelPrefix = "player",
})
if status == "dry_commit" or status == "upgraded" or status == "gear_locked" or status == "hazard_blocked" then
st.outcome = status
r.trace("player_act_finish", { outcome = status, detail = detail })
st.exitTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "gear_locked"
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return finish(r, st.outcome)
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks > 8 then
return finish(r, st.outcome or "exit_timeout")
end
if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "player_exit" }) then
if not nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
r.key("back", { afterMs = delay + 450 })
end
end
end)
return sEnter
end
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
opts = opts or {}
local delay = (tracker and tracker.actionDelayMs) or 650
local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
local sHoming = "homing_to_city"
local sEnter = "player_solo_enter"
local sAct = "player_solo_act"
local sExit = "player_homing_exit"
local st = {
homingSteps = 0,
homingIdleSteps = 0,
enterTries = 0,
waitTicks = 0,
exitSteps = 0,
exitIdleSteps = 0,
outcome = "unknown",
work = { upgrades = 0 },
}
local function resetSoloState()
st.homingSteps = 0
st.homingIdleSteps = 0
st.enterTries = 0
st.waitTicks = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.outcome = "unknown"
st.work.upgrades = 0
end
local function exitOneStep(r)
if anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 450 }) then
return true, "close_x"
end
if anchors.btn_top_left_back_arrow and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 550 }) then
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
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("player_pre_homing_city", { phase = "phase0" })
end
r.trace("player_homing_ready", {})
return sEnter
end
st.homingSteps = st.homingSteps + 1
if st.homingSteps > maxPreHomingSteps then
r.trace("player_homing_failed", { steps = st.homingSteps })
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
if M.isPlayerProfileScreen(r, anchors)
or select(1, M.isSpendHazardPresent(r, anchors, opts)) then
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("player_profile_entered", {})
end
return sAct
end
if nav.isInCity(r, anchors) then
if st.enterTries >= 2 then
st.outcome = "gear_locked"
st.exitSteps = 0
return sExit
end
st.enterTries = st.enterTries + 1
if anchors.hud_chief_avatar_top_left
and r.tapAnchor("hud_chief_avatar_top_left", { quiet = true, afterMs = delay + 800 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("player_solo_open_profile", { attempt = st.enterTries })
return
end
st.outcome = "gear_locked"
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "gear_locked"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepPlayerProfile(r, anchors, tracker, st.work, {
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "player_solo",
})
if status == "dry_commit" or status == "upgraded" or status == "gear_locked" or status == "hazard_blocked" then
st.outcome = status
r.trace("player_solo_act_finish", { outcome = status, detail = detail })
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "gear_locked"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
local finalOutcome = st.outcome
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("player_post_homing_city", { outcome = finalOutcome })
end
r.trace("player_solo_done", { outcome = finalOutcome })
resetSoloState()
r.succeed("player_solo_complete")
return
end
st.exitSteps = st.exitSteps + 1
if st.exitSteps > maxPostHomingSteps then
r.trace("player_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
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
end
package.loaded["whiteout.mod_trap_joy"] = nil
package.preload["whiteout.mod_trap_joy"] = function(...)
local nav = require("whiteout.common_nav")
local sharedMarch = require("whiteout.shared_march")
local sharedEventClaim = require("whiteout.shared_event_claim")
local M = {}
local TRAP_JOY_COOLDOWN_SEC = 10800
local TRAP_JOY_HAZARD_ANCHORS = {
"modal_cash_shop_header",
"modal_first_topup_banner",
"modal_first_topup_close_x",
"modal_milestone_pack_close_x",
"btn_diamond_instant_yellow",
"btn_instant_finish_diamond_bottom",
"btn_buy_use_yellow",
"modal_get_more_header",
"modal_hire_builder_queue",
}
local TRAP_SAFE_CLAIM_ANCHORS = {
"btn_event_claim_green_16x9",
"btn_event_claim_green",
"btn_claim_green",
"event_milestone_chest_glow",
}
local function pointToRectDist(px, py, rect)
local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
local dx = 0
if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
local dy = 0
if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
return math.sqrt(dx * dx + dy * dy)
end
function M.isSpendHazardPresent(r, anchors, opts)
opts = opts or {}
if not anchors then return false, nil end
local list = opts.hazardAnchors or TRAP_JOY_HAZARD_ANCHORS
for i = 1, #list do
local name = list[i]
if anchors[name] and r.exists(name, { quiet = true }) then
return true, name
end
end
local marchHit, marchName = sharedMarch.isMarchSpendHazard(r, anchors, opts)
if marchHit then return true, marchName end
return sharedEventClaim.isPaidPassHazardPresent(r, anchors, { paidHazardAnchors = list })
end
local function isSafeTrapJoyTap(r, tx, ty, opts)
opts = opts or {}
local sx, sy = r.getScale()
sx = sx or 1.0
sy = sy or 1.0
local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)
if tx >= (1040 * sx) and ty <= (340 * sy) then
return false, "top_right_event_shop_or_diamond_zone"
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
return true, nil
end
function M.isTrapJoyScreen(r, anchors)
if not anchors then return false end
if nav.isOnCityOrWorldHud(r, anchors) then return false end
return (anchors.trap_special_building_icon and r.exists("trap_special_building_icon", { quiet = true }))
or (anchors.trap_cooldown_timer_marker and r.exists("trap_cooldown_timer_marker", { quiet = true }))
or false
end
local function isOnAllianceTerritoryOverview(r, anchors)
if not anchors or not anchors.alliance_territory_screen_marker then return false end
if nav.isOnCityOrWorldHud(r, anchors) then return false end
return r.exists("alliance_territory_screen_marker", { quiet = true })
end
local function isOnAllianceHub(r, anchors)
if not anchors then return false end
return (anchors.btn_alliance_territory_tile and r.exists("btn_alliance_territory_tile", { quiet = true }))
or (anchors.btn_alliance_war_tile and r.exists("btn_alliance_war_tile", { quiet = true }))
or (anchors.btn_alliance_help_tile and r.exists("btn_alliance_help_tile", { quiet = true }))
or (anchors.btn_alliance_chest_tile and r.exists("btn_alliance_chest_tile", { quiet = true }))
or false
end
local function isUnalliedScreen(r, anchors)
if not anchors then return false end
return (anchors.alliance_join_screen_marker and r.exists("alliance_join_screen_marker", { quiet = true }))
or (anchors.modal_alliance_welcome_banner and r.exists("modal_alliance_welcome_banner", { quiet = true }))
or false
end
function M.stepTrapJoy(r, anchors, tracker, state, opts)
state = state or {}
opts = opts or {}
local summary = opts.summary
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
local labelPrefix = tostring(opts.labelPrefix or "trap_joy")
state.actions = state.actions or 0
local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
if hazardHit then
r.trace("trap_joy_hazard_blocked", { hazard = hazardName })
return "hazard_blocked", hazardName
end
if isUnalliedScreen(r, anchors) then
nav.persistSet(r, "trap_joy_done_ts", os.time())
r.trace("trap_joy_locked", { reason = "unallied" })
return "locked", "unallied"
end
if not M.isTrapJoyScreen(r, anchors) then
return "waiting", "not_on_trap_joy_screen"
end
local safeAnchors = opts.safeClaimAnchors or TRAP_SAFE_CLAIM_ANCHORS
for i = 1, #safeAnchors do
local name = safeAnchors[i]
local spec = anchors and anchors[name]
if spec then
local px, py, m = r.find(name, { quiet = true })
if px then
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeTrapJoyTap(r, tx, ty, opts)
if not safeOk then
r.trace("trap_joy_hazard_blocked", { reason = unsafeReason, anchor = name })
return "hazard_blocked", unsafeReason
end
if type(r.captureEvidence) == "function"
and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
r.captureEvidence("trap_joy_before_commit", {
anchor = name,
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
end
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = name,
label = labelPrefix .. "_" .. name,
afterMs = delayMs + 750,
})
if ok then
r.resetStagnation()
if tag == "dry_commit" then
r.trace("trap_joy_dry_commit", { anchor = name, x = math.floor(tx + 0.5), y = math.floor(ty + 0.5) })
return "dry_commit", name
end
state.actions = state.actions + 1
if summary then
summary.trapJoyActions = (summary.trapJoyActions or 0) + 1
end
r.trace("trap_reward_claimed", { anchor = name, count = state.actions })
return "claimed", name
end
end
end
end
nav.persistSet(r, "trap_joy_done_ts", os.time())
r.trace("trap_not_open", { actions = state.actions, cooldownSec = TRAP_JOY_COOLDOWN_SEC })
r.trace("joy_not_open", { actions = state.actions, cooldownSec = TRAP_JOY_COOLDOWN_SEC })
return "not_open", "outside_event_window"
end
function M.registerTrapJoyFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "loop_trap_joy"
local nextState = opts.nextState
local summary = opts.summary
local onDone = opts.onDone
local delay = (tracker and tracker.actionDelayMs) or 650
local sEnter = prefix .. "_enter"
local sAct = prefix .. "_act"
local sExit = prefix .. "_exit"
local st = {
enterTries = 0,
territoryTapped = false,
specialTabTapped = false,
waitTicks = 0,
exitTicks = 0,
outcome = "unknown",
work = { actions = 0 },
}
local function resetFlow()
st.enterTries = 0
st.territoryTapped = false
st.specialTabTapped = false
st.waitTicks = 0
st.exitTicks = 0
st.outcome = "unknown"
st.work.actions = 0
end
local function finish(r, reason)
local finalReason = reason or st.outcome or "trap_joy_done"
r.trace("trap_joy_done", { reason = finalReason, actions = st.work.actions })
if type(onDone) == "function" then
onDone(r, finalReason, st.work.actions)
end
resetFlow()
tracker.resetStreak()
if nextState then return nextState end
r.succeed("trap_joy_complete")
end
rt.state(sEnter, function(r)
if anchors.modal_alliance_switch_close_x
and r.tapAnchor("modal_alliance_switch_close_x", { quiet = true, afterMs = delay + 550 }) then
r.resetStagnation()
return
end
if M.isTrapJoyScreen(r, anchors) or isUnalliedScreen(r, anchors) then
st.waitTicks = 0
return sAct
end
if isOnAllianceTerritoryOverview(r, anchors) then
if not st.specialTabTapped then
st.specialTabTapped = true
r.tap(1015, 365, { attach = "top_right", label = "trap_joy_open_special_tab", afterMs = delay + 700 })
st.waitTicks = 0
r.resetStagnation()
r.trace("trap_joy_open_special_tab", {})
return sAct
end
st.outcome = "trap_not_open"
st.exitTicks = 0
return sExit
end
if isOnAllianceHub(r, anchors) then
if not st.territoryTapped and anchors.btn_alliance_territory_tile
and r.tapAnchor("btn_alliance_territory_tile", { quiet = true, afterMs = delay + 750 }) then
st.territoryTapped = true
st.waitTicks = 0
r.resetStagnation()
r.trace("trap_joy_open_territory", {})
return
end
st.outcome = "trap_joy_locked"
st.exitTicks = 0
return sExit
end
if nav.isInCity(r, anchors) and anchors.hud_btn_alliance then
if st.enterTries >= 2 then
return finish(r, "trap_joy_locked")
end
st.enterTries = st.enterTries + 1
if r.tapAnchor("hud_btn_alliance", { quiet = true, afterMs = delay + 800 }) then
st.waitTicks = 0
return
end
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepTrapJoy(r, anchors, tracker, st.work, {
summary = summary,
commit = true,
delayMs = delay,
labelPrefix = "trap_joy",
})
if status == "dry_commit" or status == "claimed" or status == "not_open"
or status == "locked" or status == "hazard_blocked" then
st.outcome = status
r.trace("trap_joy_act_finish", { outcome = status, detail = detail })
st.exitTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "trap_not_open"
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return finish(r, st.outcome)
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks > 8 then
return finish(r, st.outcome or "exit_timeout")
end
if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "trap_joy_exit" }) then
if not nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
r.key("back", { afterMs = delay + 450 })
end
end
end)
return sEnter
end
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
opts = opts or {}
local delay = (tracker and tracker.actionDelayMs) or 650
local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
local sHoming = "homing_to_city"
local sEnter = "trap_joy_solo_enter"
local sAct = "trap_joy_solo_act"
local sExit = "trap_joy_homing_exit"
local st = {
homingSteps = 0,
homingIdleSteps = 0,
enterTries = 0,
territoryTapped = false,
specialTabTapped = false,
waitTicks = 0,
exitSteps = 0,
exitIdleSteps = 0,
outcome = "unknown",
work = { actions = 0 },
}
local function resetSoloState()
st.homingSteps = 0
st.homingIdleSteps = 0
st.enterTries = 0
st.territoryTapped = false
st.specialTabTapped = false
st.waitTicks = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.outcome = "unknown"
st.work.actions = 0
end
local function exitOneStep(r)
local onIntelMap = anchors.intel_screen_marker and r.exists("intel_screen_marker", { quiet = true })
if onIntelMap and anchors.btn_top_left_back_arrow
and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 550 }) then
tracker._closeXStreak = 0
return true, "back_arrow_intel"
end
if not onIntelMap and (tracker._closeXStreak or 0) < 2
and anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 450 }) then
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
st.territoryTapped = false
st.specialTabTapped = false
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("trap_joy_pre_homing_city", { phase = "phase0" })
end
r.trace("trap_joy_homing_ready", {})
return sEnter
end
st.homingSteps = st.homingSteps + 1
if st.homingSteps > maxPreHomingSteps then
r.trace("trap_joy_homing_failed", { steps = st.homingSteps })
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
if anchors.modal_alliance_switch_close_x
and r.tapAnchor("modal_alliance_switch_close_x", { quiet = true, afterMs = delay + 550 }) then
r.resetStagnation()
return
end
if M.isTrapJoyScreen(r, anchors)
or isUnalliedScreen(r, anchors)
or select(1, M.isSpendHazardPresent(r, anchors, opts)) then
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("trap_joy_entered", {})
end
return sAct
end
if isOnAllianceTerritoryOverview(r, anchors) then
if not st.specialTabTapped then
st.specialTabTapped = true
r.tap(1015, 365, { attach = "top_right", label = "trap_joy_solo_open_special", afterMs = delay + 700 })
st.waitTicks = 0
r.resetStagnation()
r.trace("trap_joy_solo_open_special", {})
return
end
st.outcome = "trap_not_open"
st.exitSteps = 0
return sExit
end
if isOnAllianceHub(r, anchors) then
if not st.territoryTapped and anchors.btn_alliance_territory_tile
and r.tapAnchor("btn_alliance_territory_tile", { quiet = true, afterMs = delay + 750 }) then
st.territoryTapped = true
st.waitTicks = 0
r.resetStagnation()
r.trace("trap_joy_solo_open_territory", {})
return
end
st.outcome = "trap_joy_locked"
st.exitSteps = 0
return sExit
end
if nav.isInCity(r, anchors) then
if st.enterTries >= 2 then
st.outcome = "trap_joy_locked"
st.exitSteps = 0
return sExit
end
st.enterTries = st.enterTries + 1
if anchors.hud_btn_alliance
and r.tapAnchor("hud_btn_alliance", { quiet = true, afterMs = delay + 800 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("trap_joy_solo_open_alliance", { attempt = st.enterTries })
return
end
st.outcome = "trap_joy_locked"
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "trap_not_open"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepTrapJoy(r, anchors, tracker, st.work, {
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "trap_joy_solo",
})
if status == "dry_commit" or status == "claimed" or status == "not_open"
or status == "locked" or status == "hazard_blocked" then
st.outcome = status
r.trace("trap_joy_solo_act_finish", { outcome = status, detail = detail })
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "trap_not_open"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
local finalOutcome = st.outcome
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("trap_joy_post_homing_city", { outcome = finalOutcome })
end
r.trace("trap_joy_solo_done", { outcome = finalOutcome })
resetSoloState()
r.succeed("trap_joy_solo_complete")
return
end
st.exitSteps = st.exitSteps + 1
if st.exitSteps > maxPostHomingSteps then
r.trace("trap_joy_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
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
end
package.loaded["whiteout.mod_merc_duel"] = nil
package.preload["whiteout.mod_merc_duel"] = function(...)
local nav = require("whiteout.common_nav")
local sharedMarch = require("whiteout.shared_march")
local sharedEventClaim = require("whiteout.shared_event_claim")
local M = {}
local MERC_DUEL_COOLDOWN_SEC = 10800
local MERC_DUEL_HAZARD_ANCHORS = {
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
local MERC_DUEL_SAFE_CLAIM_ANCHORS = {
"btn_event_claim_green_16x9",
"btn_event_claim_green",
"btn_claim_green",
"event_milestone_chest_glow",
}
local function pointToRectDist(px, py, rect)
local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
local dx = 0
if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
local dy = 0
if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
return math.sqrt(dx * dx + dy * dy)
end
function M.isSpendHazardPresent(r, anchors, opts)
opts = opts or {}
if not anchors then return false, nil end
local list = opts.hazardAnchors or MERC_DUEL_HAZARD_ANCHORS
for i = 1, #list do
local name = list[i]
if anchors[name] and r.exists(name, { quiet = true }) then
return true, name
end
end
local marchHit, marchName = sharedMarch.isMarchSpendHazard(r, anchors, opts)
if marchHit then return true, marchName end
return sharedEventClaim.isPaidPassHazardPresent(r, anchors, { paidHazardAnchors = list })
end
local function isSafeMercDuelTap(r, tx, ty, opts)
opts = opts or {}
local sx, sy = r.getScale()
sx = sx or 1.0
sy = sy or 1.0
local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)
if tx >= (1040 * sx) and ty <= (340 * sy) then
return false, "top_right_shop_or_diamond_zone"
end
local shopCartRect = { 100 * sx, 2240 * sy, 255 * sx, 2410 * sy }
if pointToRectDist(tx, ty, shopCartRect) < safeMargin then
return false, "alliance_duel_shop_cart_guard"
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
return true, nil
end
function M.isMercDuelScreen(r, anchors)
if not anchors then return false end
if nav.isOnCityOrWorldHud(r, anchors) then return false end
return (anchors.alliance_duel_screen_marker and r.exists("alliance_duel_screen_marker", { quiet = true }))
or false
end
local function isOnEventCenterWithDuelTab(r, anchors)
if not anchors or not anchors.alliance_duel_tab_icon then return false end
if nav.isOnCityOrWorldHud(r, anchors) then return false end
return r.exists("alliance_duel_tab_icon", { quiet = true })
end
local function isUnalliedScreen(r, anchors)
if not anchors then return false end
return (anchors.alliance_join_screen_marker and r.exists("alliance_join_screen_marker", { quiet = true }))
or (anchors.modal_alliance_welcome_banner and r.exists("modal_alliance_welcome_banner", { quiet = true }))
or false
end
function M.stepMercDuel(r, anchors, tracker, state, opts)
state = state or {}
opts = opts or {}
local summary = opts.summary
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
local labelPrefix = tostring(opts.labelPrefix or "merc_duel")
state.actions = state.actions or 0
local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
if hazardHit then
r.trace("merc_duel_hazard_blocked", { hazard = hazardName })
return "hazard_blocked", hazardName
end
if isUnalliedScreen(r, anchors) then
nav.persistSet(r, "merc_duel_done_ts", os.time())
r.trace("merc_duel_locked", { reason = "unallied" })
return "locked", "unallied"
end
if not M.isMercDuelScreen(r, anchors) then
return "waiting", "not_on_merc_duel_screen"
end
local safeAnchors = opts.safeClaimAnchors or MERC_DUEL_SAFE_CLAIM_ANCHORS
for i = 1, #safeAnchors do
local name = safeAnchors[i]
local spec = anchors and anchors[name]
if spec then
local px, py, m = r.find(name, { quiet = true })
if px then
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeMercDuelTap(r, tx, ty, opts)
if not safeOk then
r.trace("merc_duel_hazard_blocked", { reason = unsafeReason, anchor = name })
return "hazard_blocked", unsafeReason
end
if type(r.captureEvidence) == "function"
and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
r.captureEvidence("merc_duel_before_commit", {
anchor = name,
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
end
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = name,
label = labelPrefix .. "_" .. name,
afterMs = delayMs + 750,
})
if ok then
r.resetStagnation()
if tag == "dry_commit" then
r.trace("merc_duel_dry_commit", { anchor = name, x = math.floor(tx + 0.5), y = math.floor(ty + 0.5) })
return "dry_commit", name
end
state.actions = state.actions + 1
if summary then
summary.mercDuelActions = (summary.mercDuelActions or 0) + 1
end
r.trace("duel_reward_claimed", { anchor = name, count = state.actions })
return "claimed", name
end
end
end
end
nav.persistSet(r, "merc_duel_done_ts", os.time())
r.trace("merc_not_open", { actions = state.actions, cooldownSec = MERC_DUEL_COOLDOWN_SEC })
r.trace("duel_not_open", { actions = state.actions, cooldownSec = MERC_DUEL_COOLDOWN_SEC })
return "not_open", "outside_event_window"
end
function M.registerMercDuelFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "loop_merc_duel"
local nextState = opts.nextState
local summary = opts.summary
local onDone = opts.onDone
local delay = (tracker and tracker.actionDelayMs) or 650
local sEnter = prefix .. "_enter"
local sAct = prefix .. "_act"
local sExit = prefix .. "_exit"
local st = {
enterTries = 0,
duelTabTapped = false,
waitTicks = 0,
exitTicks = 0,
outcome = "unknown",
work = { actions = 0 },
}
local function resetFlow()
st.enterTries = 0
st.duelTabTapped = false
st.waitTicks = 0
st.exitTicks = 0
st.outcome = "unknown"
st.work.actions = 0
end
local function finish(r, reason)
local finalReason = reason or st.outcome or "merc_duel_done"
r.trace("merc_duel_done", { reason = finalReason, actions = st.work.actions })
if type(onDone) == "function" then
onDone(r, finalReason, st.work.actions)
end
resetFlow()
tracker.resetStreak()
if nextState then return nextState end
r.succeed("merc_duel_complete")
end
rt.state(sEnter, function(r)
if M.isMercDuelScreen(r, anchors) or isUnalliedScreen(r, anchors) then
st.waitTicks = 0
return sAct
end
if isOnEventCenterWithDuelTab(r, anchors) then
if not st.duelTabTapped and r.tapAnchor("alliance_duel_tab_icon", { quiet = true, afterMs = delay + 750 }) then
st.duelTabTapped = true
st.waitTicks = 0
r.resetStagnation()
r.trace("merc_duel_open_tab", {})
return
end
st.outcome = "merc_not_open"
st.exitTicks = 0
return sExit
end
if nav.isInCity(r, anchors) then
local hasEntry, entryAnchor = sharedEventClaim.hasEventHudEntry(r, anchors)
if hasEntry and entryAnchor and st.enterTries < 2 then
st.enterTries = st.enterTries + 1
if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 800 }) then
st.waitTicks = 0
return
end
else
return finish(r, "merc_not_open")
end
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "merc_not_open"
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepMercDuel(r, anchors, tracker, st.work, {
summary = summary,
commit = true,
delayMs = delay,
labelPrefix = "merc_duel",
})
if status == "dry_commit" or status == "claimed" or status == "not_open"
or status == "locked" or status == "hazard_blocked" then
st.outcome = status
r.trace("merc_duel_act_finish", { outcome = status, detail = detail })
st.exitTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "merc_not_open"
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) then
return finish(r, st.outcome)
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks > 8 then
return finish(r, st.outcome or "exit_timeout")
end
if not nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "merc_duel_exit" }) then
if not nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
r.key("back", { afterMs = delay + 450 })
end
end
end)
return sEnter
end
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
opts = opts or {}
local delay = (tracker and tracker.actionDelayMs) or 650
local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
local sHoming = "homing_to_city"
local sEnter = "merc_duel_solo_enter"
local sAct = "merc_duel_solo_act"
local sExit = "merc_duel_homing_exit"
local st = {
homingSteps = 0,
homingIdleSteps = 0,
enterTries = 0,
duelTabTapped = false,
waitTicks = 0,
exitSteps = 0,
exitIdleSteps = 0,
outcome = "unknown",
work = { actions = 0 },
}
local function resetSoloState()
st.homingSteps = 0
st.homingIdleSteps = 0
st.enterTries = 0
st.duelTabTapped = false
st.waitTicks = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.outcome = "unknown"
st.work.actions = 0
end
local function exitOneStep(r)
local onIntelMap = anchors.intel_screen_marker and r.exists("intel_screen_marker", { quiet = true })
if onIntelMap and anchors.btn_top_left_back_arrow
and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 550 }) then
tracker._closeXStreak = 0
return true, "back_arrow_intel"
end
if not onIntelMap and (tracker._closeXStreak or 0) < 2
and anchors.modal_upgrade_close_x and r.tapAnchor("modal_upgrade_close_x", { quiet = true, afterMs = delay + 450 }) then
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
st.duelTabTapped = false
st.waitTicks = 0
tracker._closeXStreak = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("merc_duel_pre_homing_city", { phase = "phase0" })
end
r.trace("merc_duel_homing_ready", {})
return sEnter
end
st.homingSteps = st.homingSteps + 1
if st.homingSteps > maxPreHomingSteps then
r.trace("merc_duel_homing_failed", { steps = st.homingSteps })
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
if M.isMercDuelScreen(r, anchors)
or isUnalliedScreen(r, anchors)
or select(1, M.isSpendHazardPresent(r, anchors, opts)) then
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("merc_duel_entered", {})
end
return sAct
end
if isOnEventCenterWithDuelTab(r, anchors) then
if not st.duelTabTapped and r.tapAnchor("alliance_duel_tab_icon", { quiet = true, afterMs = delay + 750 }) then
st.duelTabTapped = true
st.waitTicks = 0
r.resetStagnation()
r.trace("merc_duel_solo_open_tab", {})
return
end
st.outcome = "merc_not_open"
st.exitSteps = 0
return sExit
end
if nav.isInCity(r, anchors) then
local hasEntry, entryAnchor = sharedEventClaim.hasEventHudEntry(r, anchors)
if hasEntry and entryAnchor and st.enterTries < 2 then
st.enterTries = st.enterTries + 1
if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 800 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("merc_duel_solo_open_events", { attempt = st.enterTries, anchor = entryAnchor })
return
end
end
st.outcome = "merc_not_open"
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "merc_not_open"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepMercDuel(r, anchors, tracker, st.work, {
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "merc_duel_solo",
})
if status == "dry_commit" or status == "claimed" or status == "not_open"
or status == "locked" or status == "hazard_blocked" then
st.outcome = status
r.trace("merc_duel_solo_act_finish", { outcome = status, detail = detail })
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "merc_not_open"
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
local finalOutcome = st.outcome
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("merc_duel_post_homing_city", { outcome = finalOutcome })
end
r.trace("merc_duel_solo_done", { outcome = finalOutcome })
resetSoloState()
r.succeed("merc_duel_solo_complete")
return
end
st.exitSteps = st.exitSteps + 1
if st.exitSteps > maxPostHomingSteps then
r.trace("merc_duel_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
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
end
package.loaded["whiteout.mod_macro_plan"] = nil
package.preload["whiteout.mod_macro_plan"] = function(...)
local nav = require("whiteout.common_nav")
local sharedEventClaim = require("whiteout.shared_event_claim")
local M = {}
local MACRO_PLAN_COOLDOWN_SEC = 2700
local MACRO_PLAN_LOCKED_COOLDOWN_SEC = 3600
local MACRO_PLAN_MAX_POLICY_AGE_SEC = 43200
local MACRO_PLAN_HAZARD_ANCHORS = {
"modal_cash_shop_header",
"modal_first_topup_banner",
"modal_first_topup_close_x",
"modal_milestone_pack_close_x",
"btn_diamond_instant_yellow",
"btn_instant_finish_diamond_bottom",
"btn_buy_use_yellow",
"modal_get_more_header",
"modal_hire_builder_queue",
"hazard_turntable_paid_spin_yellow",
}
local function utcDayKey()
if type(os) == "table" and type(os.date) == "function" then
local ok, s = pcall(os.date, "!%Y-%m-%d")
if ok and type(s) == "string" and s ~= "" then
return s
end
end
return "unknown_day"
end
local function csvToList(csv)
local out = {}
if type(csv) ~= "string" or csv == "" then
return out
end
for item in string.gmatch(csv, "([^,]+)") do
local trimmed = string.gsub(item, "^%s*(.-)%s*$", "%1")
if trimmed ~= "" then
out[#out + 1] = trimmed
end
end
return out
end
local function listToCsv(list)
if type(list) ~= "table" then return "" end
local out = {}
for i = 1, #list do
if type(list[i]) == "string" and list[i] ~= "" then
out[#out + 1] = list[i]
end
end
return table.concat(out, ",")
end
local function pointToRectDist(px, py, rect)
local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
local dx = 0
if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
local dy = 0
if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
return math.sqrt(dx * dx + dy * dy)
end
function M.getStrategy(r)
local nowTs = os.time()
local today = utcDayKey()
local mode = nav.persistGet(r, "macro_plan_mode", "normal_growth")
local theme = nav.persistGet(r, "macro_plan_theme", "normal_growth")
local dayKey = nav.persistGet(r, "macro_plan_day_key", today)
local lastProbeAt = tonumber(nav.persistGet(r, "macro_plan_last_probe_ts", 0)) or 0
local hoardRaw = nav.persistGet(r, "macro_plan_hoard_speedups", false)
local pushCsv = nav.persistGet(r, "macro_plan_push_targets", "furnace,research,troops,gather")
if mode ~= "normal_growth" and mode ~= "hoard" and mode ~= "push" then
mode = "normal_growth"
end
if type(theme) ~= "string" or theme == "" then
theme = "normal_growth"
end
local ageSec = (lastProbeAt > 0 and nowTs >= lastProbeAt) and (nowTs - lastProbeAt) or -1
local stale = (lastProbeAt <= 0) or (dayKey ~= today) or (ageSec > MACRO_PLAN_MAX_POLICY_AGE_SEC)
local hoardSpeedups = (not stale) and (mode == "hoard") and (hoardRaw == true or hoardRaw == "true")
return {
mode = stale and "normal_growth" or mode,
theme = stale and "normal_growth" or theme,
dayKey = dayKey,
lastProbeAt = lastProbeAt,
ageSec = ageSec,
stale = stale,
hoardSpeedups = hoardSpeedups,
pushTargetsCsv = type(pushCsv) == "string" and pushCsv or "",
pushTargets = csvToList(pushCsv),
}
end
function M.shouldHoardSpeedups(r, line)
if line == "hospital" then
return false
end
local strat = M.getStrategy(r)
return strat.hoardSpeedups == true
end
function M.isPushTarget(r, target)
if type(target) ~= "string" or target == "" then
return false
end
local strat = M.getStrategy(r)
for i = 1, #strat.pushTargets do
if strat.pushTargets[i] == target then
return true
end
end
return false
end
function M.getPolicySnapshot(r)
local s = M.getStrategy(r)
return {
mode = s.mode,
theme = s.theme,
dayKey = s.dayKey,
lastProbeAt = s.lastProbeAt,
hoardSpeedups = s.hoardSpeedups,
pushTargets = s.pushTargetsCsv,
stale = s.stale,
}
end
function M.isWithinProbeCooldown(r, cooldownSec)
local cd = tonumber(cooldownSec) or MACRO_PLAN_COOLDOWN_SEC
if cd <= 0 then return false, 0 end
local lastTs = tonumber(nav.persistGet(r, "macro_plan_last_probe_ts", 0)) or 0
if lastTs <= 0 then return false, 0 end
local rem = (lastTs + cd) - os.time()
if rem > 0 then
return true, rem
end
return false, 0
end
local function persistStrategy(r, policy)
local nowTs = os.time()
local today = utcDayKey()
local mode = policy.mode or "normal_growth"
local theme = policy.theme or "normal_growth"
local hoardSpeedups = (mode == "hoard") and (policy.hoardSpeedups == true) or false
local pushCsv = type(policy.pushTargets) == "table" and listToCsv(policy.pushTargets)
or (type(policy.pushTargetsCsv) == "string" and policy.pushTargetsCsv or "furnace,research,troops,gather")
nav.persistSet(r, "macro_plan_mode", mode)
nav.persistSet(r, "macro_plan_theme", theme)
nav.persistSet(r, "macro_plan_day_key", today)
nav.persistSet(r, "macro_plan_last_probe_ts", nowTs)
nav.persistSet(r, "macro_plan_hoard_speedups", hoardSpeedups)
nav.persistSet(r, "macro_plan_push_targets", pushCsv)
nav.persistSet(r, "macro_plan_done_ts", nowTs)
return {
mode = mode,
theme = theme,
dayKey = today,
lastProbeAt = nowTs,
hoardSpeedups = hoardSpeedups,
pushTargets = pushCsv,
}
end
function M.isSpendHazardPresent(r, anchors, opts)
opts = opts or {}
if not anchors then return false, nil end
local list = opts.hazardAnchors or MACRO_PLAN_HAZARD_ANCHORS
for i = 1, #list do
local name = list[i]
if anchors[name] and r.exists(name, { quiet = true }) then
return true, name
end
end
return false, nil
end
local function isSafeMacroPlanTap(r, tx, ty, opts)
opts = opts or {}
local sx, sy = r.getScale()
sx = sx or 1.0
sy = sy or 1.0
local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)
local cx1, cy1 = r.mapPoint(1040, 0, "top_right")
local cx2, cy2 = r.mapPoint(1440, 255, "top_right")
if pointToRectDist(tx, ty, { cx1, cy1, cx2, cy2 }) < safeMargin then
return false, "top_right_diamond_shop_zone"
end
if opts.onCityHud == true then
local vx1, vy1 = r.mapPoint(1210, 540, "top_right")
local vx2, vy2 = r.mapPoint(1435, 735, "top_right")
if pointToRectDist(tx, ty, { vx1, vy1, vx2, vy2 }) < safeMargin then
return false, "city_hud_value_pack_guard"
end
end
local sx1, sy1 = r.mapPoint(1210, 670, "top_right")
local sx2, sy2 = r.mapPoint(1410, 840, "top_right")
if pointToRectDist(tx, ty, { sx1, sy1, sx2, sy2 }) < safeMargin then
return false, "event_shop_cart_guard"
end
local bx1, by1 = r.mapPoint(90, 2935, "bottom")
local bx2, by2 = r.mapPoint(1350, 3160, "bottom")
if pointToRectDist(tx, ty, { bx1, by1, bx2, by2 }) < safeMargin then
return false, "bottom_paid_spin_or_complete_now_guard"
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
return true, nil
end
function M.hasEventCenterEntry(r, anchors)
if not anchors then return false, nil end
if anchors.hud_btn_events_regular and r.exists("hud_btn_events_regular", { quiet = true }) then
return true, "hud_btn_events_regular"
end
return sharedEventClaim.hasEventHudEntry(r, anchors)
end
function M.isEventCenterOrCalendarOpen(r, anchors)
if not anchors then return false end
if nav.isOnCityOrWorldHud(r, anchors) then return false end
return sharedEventClaim.isEventHubScreen(r, anchors)
or (anchors.events_regular_title_3res and r.exists("events_regular_title_3res", { quiet = true }))
or (anchors.mostlords_hall_screen_marker and r.exists("mostlords_hall_screen_marker", { quiet = true }))
or (anchors.event_calendar_tab_icon and r.exists("event_calendar_tab_icon", { quiet = true }))
or (anchors.event_calendar_today_pill_marker and r.exists("event_calendar_today_pill_marker", { quiet = true }))
or (anchors.ranked_event_svs_stage_marker and r.exists("ranked_event_svs_stage_marker", { quiet = true }))
or (anchors.alliance_duel_screen_marker and r.exists("alliance_duel_screen_marker", { quiet = true }))
or (anchors.alliance_duel_tab_icon and r.exists("alliance_duel_tab_icon", { quiet = true }))
or (anchors.ranked_event_turntable_marker and r.exists("ranked_event_turntable_marker", { quiet = true }))
or false
end
function M.detectActiveTheme(r, anchors, prevPolicy)
if anchors then
if anchors.ranked_event_svs_stage_marker and r.exists("ranked_event_svs_stage_marker", { quiet = true }) then
return {
theme = "mostlords_svs",
mode = "push",
hoardSpeedups = false,
pushTargets = { "furnace", "research", "troops", "ranked_events" },
}
end
if anchors.mostlords_hall_screen_marker and r.exists("mostlords_hall_screen_marker", { quiet = true }) then
return {
theme = "mostlords_hall",
mode = "push",
hoardSpeedups = false,
pushTargets = { "furnace", "research", "troops", "hero", "ranked_events" },
}
end
if (anchors.alliance_duel_screen_marker and r.exists("alliance_duel_screen_marker", { quiet = true }))
or (anchors.alliance_duel_tab_icon and r.exists("alliance_duel_tab_icon", { quiet = true })) then
return {
theme = "alliance_duel",
mode = "push",
hoardSpeedups = false,
pushTargets = { "furnace", "research", "troops", "alliance", "merc_duel" },
}
end
if anchors.ranked_event_turntable_marker and r.exists("ranked_event_turntable_marker", { quiet = true }) then
return {
theme = "hero_wheel",
mode = "push",
hoardSpeedups = false,
pushTargets = { "hero", "hero_equip", "ranked_events" },
}
end
end
if type(prevPolicy) == "table" and prevPolicy.theme and prevPolicy.theme ~= "normal_growth" then
return prevPolicy
end
return {
theme = "normal_growth",
mode = "normal_growth",
hoardSpeedups = false,
pushTargets = { "furnace", "research", "troops", "gather" },
}
end
function M.stepMacroPlan(r, anchors, tracker, state, opts)
state = state or {}
opts = opts or {}
local summary = opts.summary
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
local labelPrefix = tostring(opts.labelPrefix or "macro_plan")
state.synced = state.synced or 0
state.tabSwipes = state.tabSwipes or 0
local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
if hazardHit then
r.trace("macro_plan_hazard_blocked", { hazard = hazardName })
return "hazard_blocked", hazardName
end
if not M.isEventCenterOrCalendarOpen(r, anchors) then
return "waiting", "not_on_event_center"
end
local policy = M.detectActiveTheme(r, anchors, state.detectedPolicy)
state.detectedPolicy = policy
if not state.calendarTapped then
local tabAnchor = nil
if anchors.event_calendar_tab_icon and r.exists("event_calendar_tab_icon", { quiet = true }) then
tabAnchor = "event_calendar_tab_icon"
elseif anchors.events_regular_screen_header_16x9 and r.exists("events_regular_screen_header_16x9", { quiet = true }) then
tabAnchor = "events_regular_screen_header_16x9"
end
if tabAnchor then
local spec = anchors[tabAnchor]
local px, py, m = r.find(tabAnchor, { quiet = true })
if px then
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeMacroPlanTap(r, tx, ty, opts)
if not safeOk then
r.trace("macro_plan_hazard_blocked", {
reason = unsafeReason,
anchor = tabAnchor,
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
return "hazard_blocked", unsafeReason
end
if type(r.captureEvidence) == "function"
and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
r.captureEvidence("macro_plan_before_commit", {
anchor = tabAnchor,
theme = policy.theme,
mode = policy.mode,
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
end
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = tabAnchor,
label = labelPrefix .. "_sync_calendar",
afterMs = delayMs + 850,
})
if ok then
r.resetStagnation()
if tag == "dry_commit" then
r.trace("macro_plan_dry_commit", {
anchor = tabAnchor,
theme = policy.theme,
mode = policy.mode,
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
return "dry_commit", tabAnchor
end
state.calendarTapped = true
state.synced = state.synced + 1
local snap = persistStrategy(r, policy)
if summary then
summary.macroPlanDispatches = (summary.macroPlanDispatches or 0) + 1
end
r.trace("macro_plan_theme_applied", snap)
r.trace("macro_plan_dispatched", {
theme = snap.theme,
mode = snap.mode,
dayKey = snap.dayKey,
hoardSpeedups = snap.hoardSpeedups,
pushTargets = snap.pushTargets,
anchor = tabAnchor,
count = state.synced,
})
return "dispatched", snap.theme
end
end
end
local onCalendarBody = anchors.event_calendar_today_pill_marker
and r.exists("event_calendar_today_pill_marker", { quiet = true })
local maxTabSwipes = tonumber(opts.maxTabSwipes) or 3
if not onCalendarBody and state.tabSwipes < maxTabSwipes then
local devW, devH = 1440, 3200
if type(getScreenSize) == "function" then
local gw, gh = getScreenSize()
if type(gw) == "number" and type(gh) == "number" and gw > 0 and gh > 0 then
devW, devH = gw, gh
end
end
local tabSwipeY = ((devH / devW) >= 2.0) and 408 or 290
state.tabSwipes = state.tabSwipes + 1
r.swipe(220, tabSwipeY, 990, tabSwipeY, 380, { attach = "top" })
r.sleep(550)
r.resetStagnation()
r.trace("macro_plan_swipe_tabs_right", {
swipe = state.tabSwipes,
y = tabSwipeY,
theme = policy.theme,
})
return "swiped_tabs", "swipe_" .. tostring(state.tabSwipes)
end
end
local snap = persistStrategy(r, policy)
r.trace("macro_plan_theme_applied", snap)
r.trace("macro_plan_standby", {
reason = "calendar_already_synced",
theme = snap.theme,
mode = snap.mode,
cooldownSec = MACRO_PLAN_COOLDOWN_SEC,
})
return "standby", snap.theme
end
local function exitMacroPlanStep(r, anchors, tracker, delay)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
return true, "city_hud"
end
if anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }) then
if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 }) then
tracker._closeXStreak = 0
r.resetStagnation()
return false, "back_arrow_events"
end
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
return false, "try_back_or_close"
end
return false, "waiting"
end
function M.registerMacroPlanFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "loop_macro_plan"
local nextState = opts.nextState
local summary = opts.summary
local onDone = opts.onDone
local probeCooldownSec = tonumber(opts.probeCooldownSec) or MACRO_PLAN_COOLDOWN_SEC
local delay = (tracker and tracker.actionDelayMs) or 650
local sEnter = prefix .. "_enter"
local sAct = prefix .. "_act"
local sExit = prefix .. "_exit"
local st = {
enterTries = 0,
waitTicks = 0,
exitTicks = 0,
exitIdleSteps = 0,
backSettleTicks = 0,
outcome = "unknown",
work = { synced = 0, calendarTapped = false, tabSwipes = 0, detectedPolicy = nil },
}
local function resetFlow()
st.enterTries = 0
st.waitTicks = 0
st.exitTicks = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
st.outcome = "unknown"
st.work.synced = 0
st.work.calendarTapped = false
st.work.tabSwipes = 0
st.work.detectedPolicy = nil
end
local function finish(r, reason)
local finalReason = reason or st.outcome or "macro_plan_done"
local syncedCount = st.work.synced or 0
local cdSec = (finalReason == "locked" or finalReason == "standby")
and MACRO_PLAN_LOCKED_COOLDOWN_SEC or MACRO_PLAN_COOLDOWN_SEC
r.trace("macro_plan_done", {
reason = finalReason,
synced = syncedCount,
cooldownSec = cdSec,
policy = M.getPolicySnapshot(r),
})
if type(onDone) == "function" then
onDone(r, finalReason, syncedCount, cdSec)
end
resetFlow()
tracker.resetStreak()
if nextState then return nextState end
r.succeed("macro_plan_complete")
end
rt.state(sEnter, function(r)
local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
if hazardHit then
st.outcome = "hazard_blocked"
r.trace("macro_plan_hazard_blocked", { phase = "enter", hazard = hazardName })
st.exitTicks = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
if M.isEventCenterOrCalendarOpen(r, anchors) then
st.waitTicks = 0
return sAct
end
if nav.isInCity(r, anchors) then
local inCd, remSec = M.isWithinProbeCooldown(r, probeCooldownSec)
if inCd then
st.outcome = "standby"
r.trace("macro_plan_standby", {
reason = "within_probe_cooldown",
remainingSec = remSec,
policy = M.getPolicySnapshot(r),
})
return finish(r, "standby")
end
local hasEntry, entryAnchor = M.hasEventCenterEntry(r, anchors)
if hasEntry and entryAnchor and st.enterTries < 2 then
st.enterTries = st.enterTries + 1
if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 1100 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("macro_plan_open_events", { anchor = entryAnchor, attempt = st.enterTries })
return
end
end
st.outcome = "locked"
nav.persistSet(r, "macro_plan_done_ts", os.time())
r.trace("macro_plan_locked", { reason = "event_center_unavailable", cooldownSec = MACRO_PLAN_LOCKED_COOLDOWN_SEC })
return finish(r, "locked")
end
st.waitTicks = st.waitTicks + 1
local maxEnterWait = (st.enterTries >= 1) and 12 or 5
local waitSleepMs = (st.enterTries >= 1) and 500 or 400
if st.waitTicks >= maxEnterWait then
st.outcome = "locked"
nav.persistSet(r, "macro_plan_done_ts", os.time())
r.trace("macro_plan_locked", { reason = "enter_timeout", cooldownSec = MACRO_PLAN_LOCKED_COOLDOWN_SEC })
st.exitTicks = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
if st.enterTries >= 1 and (st.waitTicks == 4 or st.waitTicks == 8) then
r.heartbeat("macro_plan_events_transition")
end
r.sleep(waitSleepMs)
end)
rt.state(sAct, function(r)
local status, detail = M.stepMacroPlan(r, anchors, tracker, st.work, {
summary = summary,
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "macro_plan",
})
if status == "swiped_tabs" then
st.waitTicks = 0
return
end
if status == "dry_commit" or status == "dispatched" or status == "standby" or status == "hazard_blocked" then
st.outcome = status
r.trace("macro_plan_act_finish", { outcome = status, detail = detail, synced = st.work.synced })
st.exitTicks = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "standby"
nav.persistSet(r, "macro_plan_done_ts", os.time())
r.trace("macro_plan_standby", { reason = "act_wait_timeout", cooldownSec = MACRO_PLAN_COOLDOWN_SEC })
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
r.heartbeat("macro_plan_city_return_settle")
r.sleep(500)
return
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks > 14 then
return finish(r, st.outcome or "exit_timeout")
end
local _, exitTag = exitMacroPlanStep(r, anchors, tracker, delay)
if exitTag == "back_arrow_events" then
st.backSettleTicks = 4
st.exitIdleSteps = 0
elseif exitTag == "waiting" and not nav.isOnCityOrWorldHud(r, anchors) then
st.exitIdleSteps = st.exitIdleSteps + 1
if st.exitIdleSteps >= 4 then
st.exitIdleSteps = 0
r.key("back", { afterMs = delay + 550 })
r.resetStagnation()
else
r.sleep(500)
end
else
st.exitIdleSteps = 0
end
end)
return sEnter
end
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
opts = opts or {}
local delay = (tracker and tracker.actionDelayMs) or 650
local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 14
local probeCooldownSec = tonumber(opts.probeCooldownSec) or MACRO_PLAN_COOLDOWN_SEC
local sHoming = "homing_to_city"
local sEnter = "macro_plan_solo_enter"
local sAct = "macro_plan_solo_act"
local sExit = "macro_plan_homing_exit"
local st = {
homingSteps = 0,
homingIdleSteps = 0,
enterTries = 0,
waitTicks = 0,
exitSteps = 0,
exitIdleSteps = 0,
backSettleTicks = 0,
outcome = "unknown",
work = { synced = 0, calendarTapped = false, tabSwipes = 0, detectedPolicy = nil },
}
local function resetSoloState()
st.homingSteps = 0
st.homingIdleSteps = 0
st.enterTries = 0
st.waitTicks = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
st.outcome = "unknown"
st.work.synced = 0
st.work.calendarTapped = false
st.work.tabSwipes = 0
st.work.detectedPolicy = nil
end
rt.state(sHoming, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
st.homingSteps = 0
st.homingIdleSteps = 0
st.enterTries = 0
st.waitTicks = 0
tracker._closeXStreak = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("macro_plan_pre_homing_city", { phase = "phase0" })
end
r.trace("macro_plan_homing_ready", {})
return sEnter
end
st.homingSteps = st.homingSteps + 1
if st.homingSteps > maxPreHomingSteps then
r.trace("macro_plan_homing_failed", { steps = st.homingSteps })
r.fail("HOMING_FAILED")
return
end
local _, exitTag = exitMacroPlanStep(r, anchors, tracker, delay)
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
if select(1, M.isSpendHazardPresent(r, anchors, opts)) then
st.waitTicks = 0
return sAct
end
if M.isEventCenterOrCalendarOpen(r, anchors) then
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("macro_plan_events_entered", {})
end
return sAct
end
if nav.isInCity(r, anchors) then
local inCd, remSec = M.isWithinProbeCooldown(r, probeCooldownSec)
if inCd then
st.outcome = "standby"
r.trace("macro_plan_standby", { reason = "within_probe_cooldown", remainingSec = remSec })
st.exitSteps = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
local hasEntry, entryAnchor = M.hasEventCenterEntry(r, anchors)
if hasEntry and entryAnchor and st.enterTries < 2 then
st.enterTries = st.enterTries + 1
if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 1100 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("macro_plan_solo_open_events", { anchor = entryAnchor, attempt = st.enterTries })
return
end
end
st.outcome = "locked"
nav.persistSet(r, "macro_plan_done_ts", os.time())
r.trace("macro_plan_locked", { reason = "event_center_unavailable", cooldownSec = MACRO_PLAN_LOCKED_COOLDOWN_SEC })
st.exitSteps = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
local maxEnterWait = (st.enterTries >= 1) and 12 or 5
local waitSleepMs = (st.enterTries >= 1) and 500 or 350
if st.waitTicks >= maxEnterWait then
st.outcome = "locked"
nav.persistSet(r, "macro_plan_done_ts", os.time())
r.trace("macro_plan_locked", { reason = "solo_enter_timeout", cooldownSec = MACRO_PLAN_LOCKED_COOLDOWN_SEC })
st.exitSteps = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
if st.enterTries >= 1 and (st.waitTicks == 4 or st.waitTicks == 8) then
r.heartbeat("macro_plan_events_transition")
end
r.sleep(waitSleepMs)
end)
rt.state(sAct, function(r)
local status, detail = M.stepMacroPlan(r, anchors, tracker, st.work, {
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "macro_plan_solo",
})
if status == "swiped_tabs" then
st.waitTicks = 0
return
end
if status == "dry_commit" or status == "dispatched" or status == "standby" or status == "hazard_blocked" then
st.outcome = status
r.trace("macro_plan_solo_act_finish", { outcome = status, detail = detail, synced = st.work.synced })
st.exitSteps = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "standby"
nav.persistSet(r, "macro_plan_done_ts", os.time())
r.trace("macro_plan_standby", { reason = "solo_act_timeout", cooldownSec = MACRO_PLAN_COOLDOWN_SEC })
st.exitSteps = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
local finalOutcome = st.outcome
local syncedCount = st.work.synced
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("macro_plan_post_homing_city", { outcome = finalOutcome, synced = syncedCount })
end
r.trace("macro_plan_solo_done", {
outcome = finalOutcome,
synced = syncedCount,
policy = M.getPolicySnapshot(r),
})
resetSoloState()
r.succeed("macro_plan_solo_complete")
return
end
if st.backSettleTicks > 0 and not nav.isOnCityOrWorldHud(r, anchors) then
st.backSettleTicks = st.backSettleTicks - 1
r.heartbeat("macro_plan_city_return_settle")
r.sleep(500)
return
end
st.exitSteps = st.exitSteps + 1
if st.exitSteps > maxPostHomingSteps then
r.trace("macro_plan_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
resetSoloState()
r.fail("POST_HOMING_FAILED")
return
end
local _, exitTag = exitMacroPlanStep(r, anchors, tracker, delay)
if exitTag == "back_arrow_events" then
st.backSettleTicks = 4
st.exitIdleSteps = 0
elseif exitTag == "waiting" and not nav.isOnCityOrWorldHud(r, anchors) then
st.exitIdleSteps = st.exitIdleSteps + 1
if st.exitIdleSteps >= 4 then
st.exitIdleSteps = 0
r.key("back", { afterMs = delay + 550 })
r.resetStagnation()
r.trace("homing_key_back_fallback", { steps = st.exitSteps, phase = "post_homing" })
else
r.sleep(500)
end
else
st.exitIdleSteps = 0
end
end)
return sHoming
end
return M
end
package.loaded["whiteout.mod_accel_ops"] = nil
package.preload["whiteout.mod_accel_ops"] = function(...)
local nav = require("whiteout.common_nav")
local sharedQueue = require("whiteout.shared_queue")
local sharedAccel = require("whiteout.shared_accel")
local modMacroPlan = require("whiteout.mod_macro_plan")
local M = {}
local ACCEL_OPS_ACTIVE_COOLDOWN_SEC = 1800
local ACCEL_OPS_EMPTY_COOLDOWN_SEC = 3600
local DEFAULT_MAX_SPEEDUPS_PER_VISIT = 6
local ACCEL_OPS_BLOCKING_HAZARDS = {
"modal_cash_shop_header",
"modal_first_topup_banner",
"modal_first_topup_close_x",
"modal_milestone_pack_close_x",
"modal_hire_builder_queue",
"modal_get_more_header",
"btn_diamond_instant_yellow",
"btn_buy_use_yellow",
}
local RADIAL_SPEEDUP_ANCHORS = {
"btn_building_radial_speedup",
"btn_furnace_speedup_bottom_right",
"btn_furnace_speedup_left_half",
}
local LINE_BOOST_EVENT = {
hospital = "accel_ops_hospital_boosted",
build = "accel_ops_build_boosted",
research = "accel_ops_research_boosted",
troops = "accel_ops_troops_boosted",
}
local function pointToRectDist(px, py, rect)
local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
local dx = 0
if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
local dy = 0
if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
return math.sqrt(dx * dx + dy * dy)
end
function M.isSpendHazardPresent(r, anchors, opts)
opts = opts or {}
if not anchors then
return false, nil
end
local list = opts.blockingHazardAnchors or ACCEL_OPS_BLOCKING_HAZARDS
for i = 1, #list do
local name = list[i]
if anchors[name] and r.exists(name, { quiet = true }) then
return true, name
end
end
local accelHit, accelName = sharedAccel.isDiamondSpeedupHazard(r, anchors, opts)
if accelHit then
return true, accelName
end
if anchors.btn_instant_finish_diamond_bottom
and r.exists("btn_instant_finish_diamond_bottom", { quiet = true })
and not (anchors.btn_speedup_use_blue and r.exists("btn_speedup_use_blue", { quiet = true }))
and not (anchors.btn_building_radial_speedup and r.exists("btn_building_radial_speedup", { quiet = true }))
and not (anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }))
and not (anchors.btn_furnace_speedup_left_half and r.exists("btn_furnace_speedup_left_half", { quiet = true })) then
return true, "btn_instant_finish_diamond_bottom"
end
return false, nil
end
local function isSafeRadialOrSheetTarget(r, tx, ty, opts)
opts = opts or {}
local sx, sy = r.getScale()
sx = sx or 1.0
sy = sy or 1.0
local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)
local rx1, ry1 = r.mapPoint(490, 2020, "center")
local rx2, ry2 = r.mapPoint(700, 2260, "center")
if pointToRectDist(tx, ty, { rx1, ry1, rx2, ry2 }) < safeMargin then
return false, "radial_diamond_instant_zone"
end
local hx1, hy1 = r.mapPoint(323, 2966, "bottom")
local hx2, hy2 = r.mapPoint(843, 3146, "bottom")
if pointToRectDist(tx, ty, { hx1, hy1, hx2, hy2 }) < safeMargin then
return false, "hospital_diamond_complete_now_zone"
end
local bx1, by1 = r.mapPoint(660, 1265, "left")
local bx2, by2 = r.mapPoint(875, 1405, "left")
if pointToRectDist(tx, ty, { bx1, by1, bx2, by2 }) < safeMargin then
return false, "second_builder_hire_zone"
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
return true, nil
end
local function tryOpenSpeedupModalFromBuilding(r, anchors, delayMs, opts)
for i = 1, #RADIAL_SPEEDUP_ANCHORS do
local name = RADIAL_SPEEDUP_ANCHORS[i]
local spec = anchors and anchors[name]
if spec then
local px, py, m = r.find(name, { quiet = true })
if px then
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeRadialOrSheetTarget(r, tx, ty, opts)
if safeOk then
if r.tap(tx, ty, {
raw = true,
anchor = name,
label = "accel_ops_open_" .. name,
afterMs = delayMs + 750,
}) then
r.resetStagnation()
return true, name
end
else
r.trace("accel_ops_hazard_blocked", {
anchor = name,
reason = unsafeReason,
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
return false, "hazard_blocked"
end
end
end
end
if anchors and anchors.tutorial_hand_dl then
local px, py, m = r.find("tutorial_hand_dl", { quiet = true })
if px then
local spec = anchors.tutorial_hand_dl
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or 0
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local minX, minY = r.mapPoint(745, 2010, "center")
local maxX, maxY = r.mapPoint(945, 2260, "center")
if tx >= minX and tx <= maxX and ty >= minY and ty <= maxY then
local safeOk = select(1, isSafeRadialOrSheetTarget(r, tx, ty, opts))
if safeOk and r.tap(tx, ty, {
raw = true,
anchor = "tutorial_hand_dl",
label = "accel_ops_radial_hand_speedup",
afterMs = delayMs + 750,
}) then
r.resetStagnation()
return true, "tutorial_hand_dl_speedup"
end
end
end
end
return false, nil
end
local function isHospitalHealingActive(r, anchors)
if not anchors or not nav.isHospitalScreen(r, anchors) then
return false
end
if anchors.btn_furnace_speedup_bottom_right and r.exists("btn_furnace_speedup_bottom_right", { quiet = true }) then
return true
end
if anchors.btn_furnace_speedup_left_half and r.exists("btn_furnace_speedup_left_half", { quiet = true }) then
return true
end
if anchors.barracks_training_progress_bar and r.exists("barracks_training_progress_bar", { quiet = true }) then
return true
end
return false
end
function M.selectQuickQueueCandidate(r, anchors, tried)
tried = tried or {}
local snap = sharedQueue.readCitySnapshot(r, anchors)
if not tried.build and snap.builder1 == "busy" and snap.builder1Anchor then
return "build", snap.builder1Anchor, snap
end
if not tried.research and snap.research == "busy" and snap.researchAnchor == "quick_queue_research_busy_go" then
return "research", "quick_queue_research_busy_go", snap
end
if not tried.troops and snap.troops == "busy" and snap.troopsAnchor == "quick_queue_troop_busy_go" then
return "troops", "quick_queue_troop_busy_go", snap
end
return nil, nil, snap
end
function M.stepAccelOps(r, anchors, tracker, state, opts)
state = state or {}
opts = opts or {}
local summary = opts.summary
local queueLine = tostring(state.activeQueue or opts.queueLine or "build")
local maxUses = tonumber(opts.maxSpeedupsPerVisit) or DEFAULT_MAX_SPEEDUPS_PER_VISIT
local macroStrategy = modMacroPlan.getStrategy(r)
if modMacroPlan.shouldHoardSpeedups(r, queueLine) and maxUses > 1 then
maxUses = 1
end
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
state.uses = state.uses or 0
state.accel = state.accel or { uses = state.uses }
state.accel.uses = state.uses
local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
if hazardHit then
r.trace("accel_ops_hazard_blocked", {
queue = queueLine,
hazard = hazardName,
uses = state.uses,
})
return "hazard_blocked", hazardName
end
if tracker and (tracker.speedupOverflowDismisses or 0) >= 1 then
tracker.speedupOverflowDismisses = 0
nav.persistSet(r, "accel_ops_done_ts", os.time())
r.trace("accel_ops_overflow_stop", { queue = queueLine, uses = state.uses })
return (state.uses > 0) and "done" or "no_speedups", "overflow_stop"
end
local isOpen, modalKind = sharedAccel.isAccelModalOpen(r, anchors, opts)
if not isOpen then
return "waiting", "accel_modal_not_visible"
end
if modalKind == "empty_prompt" then
nav.persistSet(r, "accel_ops_done_ts", os.time())
if state.uses == 0 then
r.trace("accel_ops_no_speedups", {
queue = queueLine,
reason = "empty_prompt",
cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC,
})
return "no_speedups", "empty_prompt"
end
return "done", "empty_after_boost"
end
if state.uses >= maxUses then
nav.persistSet(r, "accel_ops_done_ts", os.time())
return "done", "max_speedups_reached"
end
if type(r.captureEvidence) == "function"
and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
r.captureEvidence("accel_ops_before_commit", {
queue = queueLine,
uses = state.uses,
})
end
local status, detail = sharedAccel.stepAccelerate(r, anchors, nav, tracker, state.accel, {
summary = summary,
commit = commitFlag,
maxUses = maxUses,
delayMs = delayMs,
afterUseMs = math.min(delayMs, 420),
sameSpotStreakCap = 12,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "accel_ops_" .. queueLine,
})
if status == "dry_commit" then
r.trace("accel_ops_dry_commit", {
queue = queueLine,
anchor = detail or "btn_speedup_use_blue",
})
return "dry_commit", detail
end
if status == "used" then
state.uses = state.accel.uses or (state.uses + 1)
if summary then
summary.accelOpsBoosts = (summary.accelOpsBoosts or 0) + 1
end
nav.persistSet(r, "accel_ops_done_ts", os.time())
r.trace("accel_ops_speedup_used", {
queue = queueLine,
anchor = detail or "btn_speedup_use_blue",
uses = state.uses,
total = summary and summary.accelOpsBoosts or state.uses,
macroPlanMode = macroStrategy and macroStrategy.mode or "normal_growth",
})
local lineEvent = LINE_BOOST_EVENT[queueLine] or "accel_ops_build_boosted"
r.trace(lineEvent, {
queue = queueLine,
anchor = detail or "btn_speedup_use_blue",
uses = state.uses,
})
if state.uses >= maxUses then
return "done", "max_speedups_reached"
end
return "used", detail
end
if status == "accel_hazard_blocked" then
r.trace("accel_ops_hazard_blocked", {
queue = queueLine,
hazard = detail or "shared_accel_hazard",
uses = state.uses,
})
return "hazard_blocked", detail
end
if status == "accel_no_free_coupons" then
nav.persistSet(r, "accel_ops_done_ts", os.time())
if state.uses == 0 then
r.trace("accel_ops_no_speedups", {
queue = queueLine,
reason = detail or "no_free_button",
cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC,
})
return "no_speedups", detail
end
return "done", "coupons_exhausted_after_boost"
end
if status == "accel_done" then
nav.persistSet(r, "accel_ops_done_ts", os.time())
return "done", detail
end
return "waiting", detail
end
function M.registerAccelOpsFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "loop_accel_ops"
local nextState = opts.nextState
local summary = opts.summary
local onDone = opts.onDone
local delay = (tracker and tracker.actionDelayMs) or 650
local maxSpeedupsPerVisit = tonumber(opts.maxSpeedupsPerVisit) or DEFAULT_MAX_SPEEDUPS_PER_VISIT
local sEnter = prefix .. "_enter"
local sAct = prefix .. "_act"
local sExit = prefix .. "_exit"
local st = {
qqOpenTries = 0,
hospitalBubbleTapped = false,
tried = {},
activeQueue = nil,
jumpedQueue = false,
centerBuildingTapped = false,
waitTicks = 0,
exitTicks = 0,
outcome = "unknown",
work = { uses = 0, activeQueue = nil, accel = { uses = 0 } },
}
local function resetFlow()
st.qqOpenTries = 0
st.hospitalBubbleTapped = false
st.tried = {}
st.activeQueue = nil
st.jumpedQueue = false
st.centerBuildingTapped = false
st.waitTicks = 0
st.exitTicks = 0
st.outcome = "unknown"
st.work.uses = 0
st.work.activeQueue = nil
st.work.accel.uses = 0
end
local function finish(r, reason)
local finalReason = reason or st.outcome or "accel_ops_done"
local usesCount = st.work.uses or 0
local line = st.activeQueue or "none"
nav.persistSet(r, "accel_ops_done_ts", os.time())
r.trace("accel_ops_done", {
reason = finalReason,
queue = line,
uses = usesCount,
})
if type(onDone) == "function" then
onDone(r, finalReason, usesCount)
end
resetFlow()
tracker.resetStreak()
if nextState then return nextState end
r.succeed("accel_ops_complete")
end
rt.state(sEnter, function(r)
local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
if hazardHit then
st.outcome = "hazard_blocked"
r.trace("accel_ops_hazard_blocked", { phase = "enter", hazard = hazardName })
st.exitTicks = 0
return sExit
end
if select(1, sharedAccel.isAccelModalOpen(r, anchors, opts)) then
st.work.activeQueue = st.activeQueue or "build"
st.waitTicks = 0
return sAct
end
if nav.isHospitalScreen(r, anchors) then
if isHospitalHealingActive(r, anchors) then
st.activeQueue = "hospital"
st.work.activeQueue = "hospital"
local opened, tag = tryOpenSpeedupModalFromBuilding(r, anchors, delay, opts)
if opened then
st.waitTicks = 0
r.trace("accel_ops_open_speedup", { queue = "hospital", anchor = tag })
return sAct
elseif tag == "hazard_blocked" then
st.outcome = "hazard_blocked"
st.exitTicks = 0
return sExit
end
end
st.tried.hospital = true
nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "accel_ops_hospital_not_healing" })
return
end
if st.jumpedQueue then
local opened, tag = tryOpenSpeedupModalFromBuilding(r, anchors, delay, opts)
if opened then
st.waitTicks = 0
r.trace("accel_ops_open_speedup", { queue = st.activeQueue or "build", anchor = tag })
return sAct
elseif tag == "hazard_blocked" then
st.outcome = "hazard_blocked"
st.exitTicks = 0
return sExit
end
if not sharedQueue.isDrawerOpen(r, anchors) and not st.centerBuildingTapped then
st.centerBuildingTapped = true
st.waitTicks = 0
r.tap(720, 1560, {
attach = "center",
label = "accel_ops_select_centered_building",
afterMs = delay + 600,
})
r.resetStagnation()
return
end
end
if sharedQueue.isDrawerOpen(r, anchors) then
if anchors.quick_queue_tab_city_inactive
and r.exists("quick_queue_tab_city_inactive", { quiet = true }) then
sharedQueue.switchTab(r, anchors, "city", { delayMs = delay })
return
end
local line, rowAnchor = M.selectQuickQueueCandidate(r, anchors, st.tried)
if line and rowAnchor then
local jStatus = sharedQueue.jumpToQueueRow(r, anchors, rowAnchor, {
commit = false,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "accel_ops_" .. line,
})
if jStatus == "jumped" then
st.activeQueue = line
st.work.activeQueue = line
st.tried[line] = true
st.jumpedQueue = true
st.centerBuildingTapped = false
st.waitTicks = 0
r.trace("accel_ops_select_queue", { queue = line, anchor = rowAnchor })
return
elseif jStatus == "hazard_blocked" then
st.outcome = "hazard_blocked"
r.trace("accel_ops_hazard_blocked", { phase = "queue_jump", queue = line, anchor = rowAnchor })
st.exitTicks = 0
return sExit
end
end
st.outcome = "no_active_queue"
nav.persistSet(r, "accel_ops_done_ts", os.time())
r.trace("accel_ops_no_active_queue", { cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC })
sharedQueue.closeDrawer(r, anchors, nav, tracker, { delayMs = delay })
st.exitTicks = 0
return sExit
end
if nav.isInCity(r, anchors) and not st.jumpedQueue then
if not st.tried.hospital and not st.hospitalBubbleTapped
and anchors.signal_city_hospital_wounded_bubble
and r.tapAnchor("signal_city_hospital_wounded_bubble", { quiet = true, afterMs = delay + 750 }) then
st.hospitalBubbleTapped = true
st.activeQueue = "hospital"
st.work.activeQueue = "hospital"
st.waitTicks = 0
r.resetStagnation()
r.trace("accel_ops_check_hospital", {})
return
end
if not sharedQueue.hasQuickQueueTab(r, anchors) then
st.outcome = "locked"
nav.persistSet(r, "accel_ops_done_ts", os.time())
r.trace("accel_ops_locked", { reason = "quick_queue_not_unlocked", cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC })
return finish(r, "accel_ops_locked")
end
if st.qqOpenTries >= 2 then
st.outcome = "no_active_queue"
nav.persistSet(r, "accel_ops_done_ts", os.time())
r.trace("accel_ops_no_active_queue", { reason = "quick_queue_open_failed", cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC })
return finish(r, "accel_ops_no_active_queue")
end
st.qqOpenTries = st.qqOpenTries + 1
if sharedQueue.openDrawer(r, anchors, nav, tracker, { delayMs = delay }) then
st.waitTicks = 0
r.trace("accel_ops_open_quick_queue", { attempt = st.qqOpenTries })
return
end
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "no_active_queue"
nav.persistSet(r, "accel_ops_done_ts", os.time())
r.trace("accel_ops_no_active_queue", { reason = "enter_wait_timeout", cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC })
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepAccelOps(r, anchors, tracker, st.work, {
summary = summary,
queueLine = st.activeQueue,
maxSpeedupsPerVisit = maxSpeedupsPerVisit,
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
})
if status == "used" then
st.waitTicks = 0
return
end
if status == "dry_commit" or status == "done" or status == "no_speedups" or status == "hazard_blocked" then
st.outcome = status
r.trace("accel_ops_act_finish", {
queue = st.activeQueue or "unknown",
outcome = status,
detail = detail,
uses = st.work.uses,
})
st.exitTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = (st.work.uses > 0) and "done" or "no_speedups"
if st.work.uses == 0 then
nav.persistSet(r, "accel_ops_done_ts", os.time())
r.trace("accel_ops_no_speedups", {
queue = st.activeQueue or "unknown",
reason = "act_wait_timeout",
cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC,
})
end
st.exitTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not sharedQueue.isDrawerOpen(r, anchors) then
return finish(r, st.outcome)
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks > 8 then
return finish(r, st.outcome or "exit_timeout")
end
sharedAccel.exitAccelModal(r, anchors, nav, tracker, { delayMs = delay })
end)
return sEnter
end
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
opts = opts or {}
local delay = (tracker and tracker.actionDelayMs) or 650
local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 10
local maxSoloSpeedups = tonumber(opts.maxSoloSpeedups) or 1
local sHoming = "homing_to_city"
local sEnter = "accel_ops_solo_enter"
local sAct = "accel_ops_solo_act"
local sExit = "accel_ops_homing_exit"
local st = {
homingSteps = 0,
homingIdleSteps = 0,
qqOpenTries = 0,
hospitalBubbleTapped = false,
tried = {},
activeQueue = nil,
jumpedQueue = false,
centerBuildingTapped = false,
waitTicks = 0,
exitSteps = 0,
exitIdleSteps = 0,
outcome = "unknown",
work = { uses = 0, activeQueue = nil, accel = { uses = 0 } },
}
local function resetSoloState()
st.homingSteps = 0
st.homingIdleSteps = 0
st.qqOpenTries = 0
st.hospitalBubbleTapped = false
st.tried = {}
st.activeQueue = nil
st.jumpedQueue = false
st.centerBuildingTapped = false
st.waitTicks = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.outcome = "unknown"
st.work.uses = 0
st.work.activeQueue = nil
st.work.accel.uses = 0
end
local function exitOneStep(r)
local onIntelMap = anchors.intel_screen_marker and r.exists("intel_screen_marker", { quiet = true })
if onIntelMap and anchors.btn_top_left_back_arrow
and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 550 }) then
tracker._closeXStreak = 0
return false, "back_arrow_intel"
end
return sharedAccel.exitAccelModal(r, anchors, nav, tracker, { delayMs = delay })
end
rt.state(sHoming, function(r)
if nav.isInCity(r, anchors) and not sharedQueue.isDrawerOpen(r, anchors) then
st.homingSteps = 0
st.homingIdleSteps = 0
st.qqOpenTries = 0
st.hospitalBubbleTapped = false
st.tried = {}
st.activeQueue = nil
st.jumpedQueue = false
st.centerBuildingTapped = false
st.waitTicks = 0
tracker._closeXStreak = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("accel_ops_pre_homing_city", { phase = "phase0" })
end
r.trace("accel_ops_homing_ready", {})
return sEnter
end
st.homingSteps = st.homingSteps + 1
if st.homingSteps > maxPreHomingSteps then
r.trace("accel_ops_homing_failed", { steps = st.homingSteps })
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
if select(1, M.isSpendHazardPresent(r, anchors, opts))
or select(1, sharedAccel.isAccelModalOpen(r, anchors, opts)) then
st.work.activeQueue = st.activeQueue or "build"
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("accel_ops_modal_entered", { queue = st.work.activeQueue })
end
return sAct
end
if nav.isHospitalScreen(r, anchors) then
if isHospitalHealingActive(r, anchors) then
st.activeQueue = "hospital"
st.work.activeQueue = "hospital"
local opened, tag = tryOpenSpeedupModalFromBuilding(r, anchors, delay, opts)
if opened then
st.waitTicks = 0
r.trace("accel_ops_solo_open_speedup", { queue = "hospital", anchor = tag })
return sAct
elseif tag == "hazard_blocked" then
st.outcome = "hazard_blocked"
st.exitSteps = 0
return sExit
end
end
st.tried.hospital = true
nav.tapBackArrowOrKey(r, tracker, anchors, { reason = "accel_ops_solo_hospital_not_healing" })
return
end
if st.jumpedQueue then
local opened, tag = tryOpenSpeedupModalFromBuilding(r, anchors, delay, opts)
if opened then
st.waitTicks = 0
r.trace("accel_ops_solo_open_speedup", { queue = st.activeQueue or "build", anchor = tag })
return sAct
elseif tag == "hazard_blocked" then
st.outcome = "hazard_blocked"
st.exitSteps = 0
return sExit
end
if not sharedQueue.isDrawerOpen(r, anchors) and not st.centerBuildingTapped then
st.centerBuildingTapped = true
st.waitTicks = 0
r.tap(720, 1560, {
attach = "center",
label = "accel_ops_solo_select_building",
afterMs = delay + 600,
})
r.resetStagnation()
return
end
end
if sharedQueue.isDrawerOpen(r, anchors) then
if anchors.quick_queue_tab_city_inactive
and r.exists("quick_queue_tab_city_inactive", { quiet = true }) then
sharedQueue.switchTab(r, anchors, "city", { delayMs = delay })
return
end
local line, rowAnchor = M.selectQuickQueueCandidate(r, anchors, st.tried)
if line and rowAnchor then
local jStatus = sharedQueue.jumpToQueueRow(r, anchors, rowAnchor, {
commit = false,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "accel_ops_solo_" .. line,
})
if jStatus == "jumped" then
st.activeQueue = line
st.work.activeQueue = line
st.tried[line] = true
st.jumpedQueue = true
st.centerBuildingTapped = false
st.waitTicks = 0
r.trace("accel_ops_solo_select_queue", { queue = line, anchor = rowAnchor })
return
elseif jStatus == "hazard_blocked" then
st.outcome = "hazard_blocked"
r.trace("accel_ops_hazard_blocked", { phase = "solo_queue_jump", queue = line, anchor = rowAnchor })
st.exitSteps = 0
return sExit
end
end
st.outcome = "no_active_queue"
nav.persistSet(r, "accel_ops_done_ts", os.time())
r.trace("accel_ops_no_active_queue", { reason = "all_4_queues_idle", cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC })
sharedQueue.closeDrawer(r, anchors, nav, tracker, { delayMs = delay })
st.exitSteps = 0
return sExit
end
if nav.isInCity(r, anchors) and not st.jumpedQueue then
if not st.tried.hospital and not st.hospitalBubbleTapped
and anchors.signal_city_hospital_wounded_bubble
and r.tapAnchor("signal_city_hospital_wounded_bubble", { quiet = true, afterMs = delay + 750 }) then
st.hospitalBubbleTapped = true
st.activeQueue = "hospital"
st.work.activeQueue = "hospital"
st.waitTicks = 0
r.resetStagnation()
r.trace("accel_ops_solo_check_hospital", {})
return
end
if not sharedQueue.hasQuickQueueTab(r, anchors) then
st.outcome = "locked"
nav.persistSet(r, "accel_ops_done_ts", os.time())
r.trace("accel_ops_locked", { reason = "quick_queue_not_unlocked", cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC })
st.exitSteps = 0
return sExit
end
if st.qqOpenTries >= 2 then
st.outcome = "no_active_queue"
nav.persistSet(r, "accel_ops_done_ts", os.time())
r.trace("accel_ops_no_active_queue", { reason = "quick_queue_unavailable", cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC })
st.exitSteps = 0
return sExit
end
st.qqOpenTries = st.qqOpenTries + 1
if sharedQueue.openDrawer(r, anchors, nav, tracker, { delayMs = delay }) then
st.waitTicks = 0
r.trace("accel_ops_solo_open_quick_queue", { attempt = st.qqOpenTries })
return
end
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "no_active_queue"
nav.persistSet(r, "accel_ops_done_ts", os.time())
r.trace("accel_ops_no_active_queue", { reason = "solo_enter_timeout", cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC })
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sAct, function(r)
local status, detail = M.stepAccelOps(r, anchors, tracker, st.work, {
queueLine = st.activeQueue or "build",
maxSpeedupsPerVisit = maxSoloSpeedups,
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
})
if status == "dry_commit" or status == "used" or status == "done"
or status == "no_speedups" or status == "hazard_blocked" then
st.outcome = status
r.trace("accel_ops_solo_act_finish", {
queue = st.activeQueue or "build",
outcome = status,
detail = detail,
uses = st.work.uses,
})
st.exitSteps = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "no_speedups"
nav.persistSet(r, "accel_ops_done_ts", os.time())
r.trace("accel_ops_no_speedups", {
queue = st.activeQueue or "build",
reason = "solo_act_timeout",
cooldownSec = ACCEL_OPS_EMPTY_COOLDOWN_SEC,
})
st.exitSteps = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not sharedQueue.isDrawerOpen(r, anchors) then
local finalOutcome = st.outcome
local usesCount = st.work.uses
local line = st.activeQueue or "none"
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("accel_ops_post_homing_city", {
outcome = finalOutcome,
queue = line,
uses = usesCount,
})
end
r.trace("accel_ops_solo_done", {
outcome = finalOutcome,
queue = line,
uses = usesCount,
})
resetSoloState()
r.succeed("accel_ops_solo_complete")
return
end
st.exitSteps = st.exitSteps + 1
if st.exitSteps > maxPostHomingSteps then
r.trace("accel_ops_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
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
end
package.loaded["whiteout.mod_favorites"] = nil
package.preload["whiteout.mod_favorites"] = function(...)
local nav = require("whiteout.common_nav")
local sharedMarch = require("whiteout.shared_march")
local M = {}
local FAVORITES_COOLDOWN_SEC = 14400
local FAVORITES_HAZARD_ANCHORS = {
"modal_cash_shop_header",
"modal_first_topup_banner",
"modal_first_topup_close_x",
"modal_milestone_pack_close_x",
"btn_diamond_instant_yellow",
"btn_instant_finish_diamond_bottom",
"btn_buy_use_yellow",
"modal_get_more_header",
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
function M.isSpendHazardPresent(r, anchors, opts)
opts = opts or {}
if not anchors then return false, nil end
local list = opts.hazardAnchors or FAVORITES_HAZARD_ANCHORS
for i = 1, #list do
local name = list[i]
if anchors[name] and r.exists(name, { quiet = true }) then
return true, name
end
end
return false, nil
end
local function isSafeFavoritesTap(r, tx, ty, opts)
opts = opts or {}
local sx, sy = r.getScale()
sx = sx or 1.0
sy = sy or 1.0
local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)
if tx >= (1040 * sx) and ty <= (340 * sy) then
return false, "top_right_diamond_shop_zone"
end
local rightActionRail = { 850 * sx, 460 * sy, 1440 * sx, 2900 * sy }
if pointToRectDist(tx, ty, rightActionRail) < safeMargin then
return false, "favorites_row_destructive_or_action_rail"
end
local dx1, dy1 = r.mapPoint(428, 2957, "bottom")
local dx2, dy2 = r.mapPoint(1013, 3146, "bottom")
if pointToRectDist(tx, ty, { dx1, dy1, dx2, dy2 }) < safeMargin then
return false, "favorites_btn_delete_bottom_guard"
end
local tx1, ty1 = r.mapPoint(1314, 3000, "bottom_right")
local tx2, ty2 = r.mapPoint(1404, 3090, "bottom_right")
if pointToRectDist(tx, ty, { tx1, ty1, tx2, ty2 }) < safeMargin then
return false, "favorites_btn_tick_bottom_guard"
end
local trx1, try1 = r.mapPoint(1160, 1700, "right")
local trx2, try2 = r.mapPoint(1340, 1860, "right")
if pointToRectDist(tx, ty, { trx1, try1, trx2, try2 }) < safeMargin then
return false, "favorites_btn_tran_teleport_guard"
end
if opts.onDetailPopup == true then
local dlx1, dly1 = r.mapPoint(280, 1900, "left")
local dlx2, dly2 = r.mapPoint(540, 2080, "left")
if pointToRectDist(tx, ty, { dlx1, dly1, dlx2, dly2 }) < safeMargin then
return false, "favorites_detail_btn_del_guard"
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
return true, nil
end
function M.isFavoritesPanel(r, anchors)
if not anchors then return false end
if nav.isOnCityOrWorldHud(r, anchors) then return false end
return (anchors.favorites_panel_screen_marker and r.exists("favorites_panel_screen_marker", { quiet = true }))
or (anchors.favorites_bookmark_row_jump and r.exists("favorites_bookmark_row_jump", { quiet = true }))
or (anchors.favorites_empty_marker and r.exists("favorites_empty_marker", { quiet = true }))
or false
end
function M.isFavoritesEmpty(r, anchors)
if not anchors then return false end
if anchors.favorites_bookmark_row_jump and r.exists("favorites_bookmark_row_jump", { quiet = true }) then
return false
end
return (anchors.favorites_empty_marker and r.exists("favorites_empty_marker", { quiet = true })) or false
end
function M.hasWorldFavoritesButton(r, anchors)
if not anchors then return false end
return (anchors.world_btn_favorites_star and r.exists("world_btn_favorites_star", { quiet = true })) == true
end
function M.stepFavorites(r, anchors, tracker, state, opts)
state = state or {}
opts = opts or {}
local summary = opts.summary
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
local labelPrefix = tostring(opts.labelPrefix or "favorites")
state.jumps = state.jumps or 0
local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
if hazardHit then
r.trace("favorites_hazard_blocked", { hazard = hazardName })
return "hazard_blocked", hazardName
end
if not M.isFavoritesPanel(r, anchors) then
return "waiting", "not_on_favorites_panel"
end
if anchors.favorites_bookmark_row_jump then
local spec = anchors.favorites_bookmark_row_jump
local px, py, m = r.find("favorites_bookmark_row_jump", { quiet = true })
if px then
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or -768
local oy = (spec.tapOffset and spec.tapOffset[2]) or 15
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeFavoritesTap(r, tx, ty, opts)
if not safeOk then
r.trace("favorites_hazard_blocked", {
reason = unsafeReason,
anchor = "favorites_bookmark_row_jump",
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
return "hazard_blocked", unsafeReason
end
if type(r.captureEvidence) == "function"
and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
r.captureEvidence("favorites_before_commit", {
anchor = "favorites_bookmark_row_jump",
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
end
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = "favorites_bookmark_row_jump",
label = labelPrefix .. "_jump_bookmark",
afterMs = delayMs + 950,
})
if ok then
r.resetStagnation()
if tag == "dry_commit" then
r.trace("favorites_dry_commit", {
anchor = "favorites_bookmark_row_jump",
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
return "dry_commit", "favorites_bookmark_row_jump"
end
state.jumps = state.jumps + 1
if summary then
summary.favoritesJumps = (summary.favoritesJumps or 0) + 1
end
nav.persistSet(r, "favorites_done_ts", os.time())
r.trace("favorites_jumped", {
anchor = "favorites_bookmark_row_jump",
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
count = state.jumps,
})
return "jumped", "favorites_bookmark_row_jump"
end
end
end
local emptyReason = M.isFavoritesEmpty(r, anchors) and "empty_marker_visible" or "no_bookmark_rows"
nav.persistSet(r, "favorites_done_ts", os.time())
r.trace("favorites_empty", { reason = emptyReason, cooldownSec = FAVORITES_COOLDOWN_SEC })
return "empty", emptyReason
end
local function exitFavoritesToCityStep(r, anchors, tracker, delay)
local onIntelMap = anchors.intel_screen_marker and r.exists("intel_screen_marker", { quiet = true })
if onIntelMap and anchors.btn_top_left_back_arrow
and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 550 }) then
tracker._closeXStreak = 0
return true, "back_arrow_intel"
end
if M.isFavoritesPanel(r, anchors) and anchors.btn_top_left_back_arrow
and r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 650 }) then
tracker._closeXStreak = 0
return true, "back_arrow_favorites"
end
return sharedMarch.exitToCity(r, anchors, nav, tracker, { delayMs = delay })
end
function M.registerFavoritesFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "loop_favorites"
local nextState = opts.nextState
local summary = opts.summary
local onDone = opts.onDone
local delay = (tracker and tracker.actionDelayMs) or 650
local sEnter = prefix .. "_enter"
local sAct = prefix .. "_act"
local sExit = prefix .. "_exit"
local st = {
worldSwitches = 0,
worldTapWaitTicks = 0,
starTries = 0,
waitTicks = 0,
exitTicks = 0,
exitIdleSteps = 0,
citySwitchSettleTicks = 0,
outcome = "unknown",
work = { jumps = 0 },
}
local function resetFlow()
st.worldSwitches = 0
st.worldTapWaitTicks = 0
st.starTries = 0
st.waitTicks = 0
st.exitTicks = 0
st.exitIdleSteps = 0
st.citySwitchSettleTicks = 0
st.outcome = "unknown"
st.work.jumps = 0
tracker.inWildernessEntry = false
tracker.wildernessModalJustClosed = false
end
local function finish(r, reason)
local finalReason = reason or st.outcome or "favorites_done"
local jumpCount = st.work.jumps or 0
nav.persistSet(r, "favorites_done_ts", os.time())
r.trace("favorites_done", { reason = finalReason, jumps = jumpCount })
if type(onDone) == "function" then
onDone(r, finalReason, jumpCount)
end
resetFlow()
tracker.resetStreak()
if nextState then return nextState end
r.succeed("favorites_complete")
end
rt.state(sEnter, function(r)
local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
if hazardHit then
st.outcome = "hazard_blocked"
r.trace("favorites_hazard_blocked", { phase = "enter", hazard = hazardName })
st.exitTicks = 0
return sExit
end
if sharedMarch.isWildernessLocked(r, anchors, tracker) then
st.outcome = "locked"
nav.persistSet(r, "favorites_done_ts", os.time())
r.trace("favorites_locked", { reason = "wilderness_locked", cooldownSec = FAVORITES_COOLDOWN_SEC })
if nav.isInCity(r, anchors) then
return finish(r, "favorites_locked")
end
st.exitTicks = 0
return sExit
end
if M.isFavoritesPanel(r, anchors) then
tracker.inWildernessEntry = false
tracker.lastWorldSwitchTs = nil
st.waitTicks = 0
return sAct
end
if sharedMarch.isOnWorldMap(r, anchors) then
tracker.inWildernessEntry = false
tracker.lastWorldSwitchTs = nil
if M.hasWorldFavoritesButton(r, anchors) and st.starTries < 2 then
st.starTries = st.starTries + 1
if r.tapAnchor("world_btn_favorites_star", { quiet = true, afterMs = delay + 950 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("favorites_open_panel", { attempt = st.starTries })
return
end
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 or st.starTries >= 2 then
st.outcome = "locked"
nav.persistSet(r, "favorites_done_ts", os.time())
r.trace("favorites_locked", { reason = "world_star_unavailable", cooldownSec = FAVORITES_COOLDOWN_SEC })
st.exitTicks = 0
return sExit
end
r.sleep(350)
return
end
if nav.isInCity(r, anchors) and anchors.hud_world_btn then
if st.worldSwitches >= 1 and st.worldTapWaitTicks < 2 then
st.worldTapWaitTicks = st.worldTapWaitTicks + 1
r.heartbeat("favorites_world_tap_settle")
r.sleep(650)
return
end
if st.worldSwitches < 2
and r.tapAnchor("hud_world_btn", { quiet = true, afterMs = delay + 1450 }) then
tracker.inWildernessEntry = true
tracker.lastWorldSwitchTs = os.time()
st.worldSwitches = st.worldSwitches + 1
st.worldTapWaitTicks = 0
st.waitTicks = 0
r.resetStagnation()
r.trace("favorites_switch_world", { attempt = st.worldSwitches })
return
end
st.outcome = "locked"
nav.persistSet(r, "favorites_done_ts", os.time())
r.trace("favorites_locked", { reason = "world_switch_failed", cooldownSec = FAVORITES_COOLDOWN_SEC })
return finish(r, "favorites_locked")
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors, inWorldEntry = st.worldSwitches >= 1 }) then
if tracker.wildernessModalJustClosed or tracker.wildernessLocked then
tracker.wildernessModalJustClosed = false
tracker.inWildernessEntry = false
st.outcome = "locked"
nav.persistSet(r, "favorites_done_ts", os.time())
r.trace("favorites_locked", { reason = "wilderness_modal_locked", cooldownSec = FAVORITES_COOLDOWN_SEC })
st.exitTicks = 0
return sExit
end
return
end
st.waitTicks = st.waitTicks + 1
local maxEnterWait = (st.worldSwitches >= 1) and 12 or 5
local waitSleepMs = (st.worldSwitches >= 1) and 500 or 400
if st.waitTicks >= maxEnterWait then
st.outcome = "locked"
nav.persistSet(r, "favorites_done_ts", os.time())
r.trace("favorites_locked", { reason = "enter_timeout", cooldownSec = FAVORITES_COOLDOWN_SEC })
st.exitTicks = 0
st.exitIdleSteps = 0
st.citySwitchSettleTicks = 0
return sExit
end
if st.worldSwitches >= 1 and (st.waitTicks == 4 or st.waitTicks == 8) then
r.heartbeat("favorites_world_transition")
end
r.sleep(waitSleepMs)
end)
rt.state(sAct, function(r)
local status, detail = M.stepFavorites(r, anchors, tracker, st.work, {
summary = summary,
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "favorites",
})
if status == "dry_commit" or status == "jumped" or status == "empty" or status == "hazard_blocked" then
st.outcome = status
r.trace("favorites_act_finish", { outcome = status, detail = detail, jumps = st.work.jumps })
st.exitTicks = 0
st.exitIdleSteps = 0
st.citySwitchSettleTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "empty"
nav.persistSet(r, "favorites_done_ts", os.time())
r.trace("favorites_empty", { reason = "act_wait_timeout", cooldownSec = FAVORITES_COOLDOWN_SEC })
st.exitTicks = 0
st.exitIdleSteps = 0
st.citySwitchSettleTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
return finish(r, st.outcome)
end
if st.citySwitchSettleTicks > 0 and not nav.isOnCityOrWorldHud(r, anchors) then
st.citySwitchSettleTicks = st.citySwitchSettleTicks - 1
r.heartbeat("favorites_city_return_settle")
r.sleep(500)
return
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks > 14 then
return finish(r, st.outcome or "exit_timeout")
end
local _, exitTag = exitFavoritesToCityStep(r, anchors, tracker, delay)
if exitTag == "return_to_city" then
st.citySwitchSettleTicks = 4
st.exitIdleSteps = 0
elseif exitTag == "waiting" and not nav.isOnCityOrWorldHud(r, anchors) then
st.exitIdleSteps = st.exitIdleSteps + 1
if st.exitIdleSteps >= 4 then
st.exitIdleSteps = 0
r.key("back", { afterMs = delay + 550 })
r.resetStagnation()
else
r.sleep(500)
end
else
st.exitIdleSteps = 0
end
end)
return sEnter
end
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
opts = opts or {}
local delay = (tracker and tracker.actionDelayMs) or 650
local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 14
local sHoming = "homing_to_city"
local sEnter = "favorites_solo_enter"
local sAct = "favorites_solo_act"
local sExit = "favorites_homing_exit"
local st = {
homingSteps = 0,
homingIdleSteps = 0,
worldSwitches = 0,
starTries = 0,
waitTicks = 0,
exitSteps = 0,
exitIdleSteps = 0,
citySwitchSettleTicks = 0,
outcome = "unknown",
work = { jumps = 0 },
}
local function resetSoloState()
st.homingSteps = 0
st.homingIdleSteps = 0
st.worldSwitches = 0
st.starTries = 0
st.waitTicks = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.citySwitchSettleTicks = 0
st.outcome = "unknown"
st.work.jumps = 0
tracker.inWildernessEntry = false
tracker.wildernessModalJustClosed = false
end
rt.state(sHoming, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
st.homingSteps = 0
st.homingIdleSteps = 0
st.worldSwitches = 0
st.starTries = 0
st.waitTicks = 0
tracker._closeXStreak = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("favorites_pre_homing_city", { phase = "phase0" })
end
r.trace("favorites_homing_ready", {})
return sEnter
end
st.homingSteps = st.homingSteps + 1
if st.homingSteps > maxPreHomingSteps then
r.trace("favorites_homing_failed", { steps = st.homingSteps })
r.fail("HOMING_FAILED")
return
end
local _, exitTag = exitFavoritesToCityStep(r, anchors, tracker, delay)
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
if select(1, M.isSpendHazardPresent(r, anchors, opts)) then
st.waitTicks = 0
return sAct
end
if sharedMarch.isWildernessLocked(r, anchors, tracker) then
st.outcome = "locked"
nav.persistSet(r, "favorites_done_ts", os.time())
r.trace("favorites_locked", { reason = "wilderness_locked", cooldownSec = FAVORITES_COOLDOWN_SEC })
st.exitSteps = 0
return sExit
end
if M.isFavoritesPanel(r, anchors) then
tracker.inWildernessEntry = false
tracker.lastWorldSwitchTs = nil
st.waitTicks = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("favorites_panel_entered", {})
end
return sAct
end
if sharedMarch.isOnWorldMap(r, anchors) then
tracker.inWildernessEntry = false
tracker.lastWorldSwitchTs = nil
if M.hasWorldFavoritesButton(r, anchors) and st.starTries < 2 then
st.starTries = st.starTries + 1
if r.tapAnchor("world_btn_favorites_star", { quiet = true, afterMs = delay + 950 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("favorites_solo_open_panel", { attempt = st.starTries })
return
end
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 or st.starTries >= 2 then
st.outcome = "locked"
nav.persistSet(r, "favorites_done_ts", os.time())
r.trace("favorites_locked", { reason = "world_star_unavailable", cooldownSec = FAVORITES_COOLDOWN_SEC })
st.exitSteps = 0
return sExit
end
r.sleep(350)
return
end
if nav.isInCity(r, anchors) then
if st.worldSwitches >= 2 then
st.outcome = "locked"
nav.persistSet(r, "favorites_done_ts", os.time())
r.trace("favorites_locked", { reason = "world_switch_failed", cooldownSec = FAVORITES_COOLDOWN_SEC })
st.exitSteps = 0
return sExit
end
if anchors.hud_world_btn
and r.tapAnchor("hud_world_btn", { quiet = true, afterMs = delay + 1450 }) then
st.worldSwitches = st.worldSwitches + 1
st.waitTicks = 0
tracker.inWildernessEntry = true
tracker.lastWorldSwitchTs = os.time()
r.resetStagnation()
r.trace("favorites_solo_enter_world", { attempt = st.worldSwitches })
return
end
st.outcome = "locked"
nav.persistSet(r, "favorites_done_ts", os.time())
r.trace("favorites_locked", { reason = "hud_world_unavailable", cooldownSec = FAVORITES_COOLDOWN_SEC })
st.exitSteps = 0
st.exitIdleSteps = 0
st.citySwitchSettleTicks = 0
return sExit
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors, inWorldEntry = st.worldSwitches >= 1 }) then
if tracker.wildernessModalJustClosed or tracker.wildernessLocked then
tracker.wildernessModalJustClosed = false
tracker.inWildernessEntry = false
st.outcome = "locked"
nav.persistSet(r, "favorites_done_ts", os.time())
r.trace("favorites_locked", { reason = "wilderness_modal_locked", cooldownSec = FAVORITES_COOLDOWN_SEC })
st.exitSteps = 0
st.exitIdleSteps = 0
st.citySwitchSettleTicks = 0
return sExit
end
return
end
st.waitTicks = st.waitTicks + 1
local maxEnterWait = (st.worldSwitches >= 1) and 12 or 5
local waitSleepMs = (st.worldSwitches >= 1) and 500 or 350
if st.waitTicks >= maxEnterWait then
st.outcome = "locked"
nav.persistSet(r, "favorites_done_ts", os.time())
r.trace("favorites_locked", { reason = "solo_enter_timeout", cooldownSec = FAVORITES_COOLDOWN_SEC })
st.exitSteps = 0
st.exitIdleSteps = 0
st.citySwitchSettleTicks = 0
return sExit
end
if st.worldSwitches >= 1 and (st.waitTicks == 4 or st.waitTicks == 8) then
r.heartbeat("favorites_world_transition")
end
r.sleep(waitSleepMs)
end)
rt.state(sAct, function(r)
local status, detail = M.stepFavorites(r, anchors, tracker, st.work, {
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "favorites_solo",
})
if status == "dry_commit" or status == "jumped" or status == "empty" or status == "hazard_blocked" then
st.outcome = status
r.trace("favorites_solo_act_finish", { outcome = status, detail = detail, jumps = st.work.jumps })
st.exitSteps = 0
st.exitIdleSteps = 0
st.citySwitchSettleTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 3 then
st.outcome = "empty"
nav.persistSet(r, "favorites_done_ts", os.time())
r.trace("favorites_empty", { reason = "solo_act_timeout", cooldownSec = FAVORITES_COOLDOWN_SEC })
st.exitSteps = 0
st.exitIdleSteps = 0
st.citySwitchSettleTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
local finalOutcome = st.outcome
local jumpsCount = st.work.jumps
tracker.inWildernessEntry = false
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("favorites_post_homing_city", { outcome = finalOutcome, jumps = jumpsCount })
end
r.trace("favorites_solo_done", { outcome = finalOutcome, jumps = jumpsCount })
resetSoloState()
r.succeed("favorites_solo_complete")
return
end
if st.citySwitchSettleTicks > 0 and not nav.isOnCityOrWorldHud(r, anchors) then
st.citySwitchSettleTicks = st.citySwitchSettleTicks - 1
r.heartbeat("favorites_city_return_settle")
r.sleep(500)
return
end
st.exitSteps = st.exitSteps + 1
if st.exitSteps > maxPostHomingSteps then
tracker.inWildernessEntry = false
r.trace("favorites_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
resetSoloState()
r.fail("POST_HOMING_FAILED")
return
end
local _, exitTag = exitFavoritesToCityStep(r, anchors, tracker, delay)
if exitTag == "return_to_city" then
st.citySwitchSettleTicks = 4
st.exitIdleSteps = 0
elseif exitTag == "waiting" and not nav.isOnCityOrWorldHud(r, anchors) then
st.exitIdleSteps = st.exitIdleSteps + 1
if st.exitIdleSteps >= 4 then
st.exitIdleSteps = 0
r.key("back", { afterMs = delay + 550 })
r.resetStagnation()
r.trace("homing_key_back_fallback", { steps = st.exitSteps, phase = "post_homing" })
else
r.sleep(500)
end
else
st.exitIdleSteps = 0
end
end)
return sHoming
end
return M
end
package.loaded["whiteout.mod_trials"] = nil
package.preload["whiteout.mod_trials"] = function(...)
local nav = require("whiteout.common_nav")
local sharedFormation = require("whiteout.shared_formation")
local sharedEventClaim = require("whiteout.shared_event_claim")
local M = {}
local TRIALS_COOLDOWN_SEC = 14400
local TRIALS_HAZARD_ANCHORS = {
"modal_cash_shop_header",
"modal_first_topup_banner",
"modal_first_topup_close_x",
"modal_milestone_pack_close_x",
"btn_diamond_instant_yellow",
"btn_instant_finish_diamond_bottom",
"btn_buy_use_yellow",
"modal_get_more_header",
"modal_hire_builder_queue",
"hazard_turntable_paid_spin_yellow",
}
local TRIALS_POPUP_HAZARD_ANCHORS = {
"modal_cash_shop_header",
"modal_first_topup_banner",
"modal_first_topup_close_x",
"modal_milestone_pack_close_x",
"btn_diamond_instant_yellow",
"btn_instant_finish_diamond_bottom",
"btn_buy_use_yellow",
"modal_hire_builder_queue",
"hazard_turntable_paid_spin_yellow",
}
local TRIALS_CLAIM_ANCHORS = {
"btn_event_claim_green_16x9",
"btn_event_claim_green",
"btn_claim_green",
"btn_mission_claim_green",
}
local function pointToRectDist(px, py, rect)
local x1, y1, x2, y2 = rect[1], rect[2], rect[3], rect[4]
local dx = 0
if px < x1 then dx = x1 - px elseif px > x2 then dx = px - x2 end
local dy = 0
if py < y1 then dy = y1 - py elseif py > y2 then dy = py - y2 end
return math.sqrt(dx * dx + dy * dy)
end
local function computeSafeTabSwipeY()
local devW, devH = 1440, 3200
if type(getScreenSize) == "function" then
local gw, gh = getScreenSize()
if type(gw) == "number" and type(gh) == "number" and gw > 0 and gh > 0 then
devW, devH = gw, gh
end
end
return ((devH / devW) >= 2.0) and 408 or 290
end
local function tryUnblockTrialsTutorialHand(r, tracker, anchors, delay)
if not anchors or nav.isOnCityOrWorldHud(r, anchors) then
return false
end
if nav.tryTapSubscreenTutorialHand(r, tracker, anchors, { afterMs = delay + 750 }) then
r.resetStagnation()
r.trace("trials_tutorial_hand_unblocked", {})
return true
end
return false
end
function M.isSpendHazardPresent(r, anchors, opts)
opts = opts or {}
if not anchors then return false, nil end
local onTrialsPopup = select(1, M.isTrialsPopupOpen(r, anchors))
local list = opts.hazardAnchors or (onTrialsPopup and TRIALS_POPUP_HAZARD_ANCHORS or TRIALS_HAZARD_ANCHORS)
for i = 1, #list do
local name = list[i]
if not (onTrialsPopup and name == "modal_get_more_header")
and anchors[name] and r.exists(name, { quiet = true }) then
return true, name
end
end
return false, nil
end
local function isSafeTrialsTap(r, tx, ty, opts)
opts = opts or {}
local sx, sy = r.getScale()
sx = sx or 1.0
sy = sy or 1.0
local safeMargin = (tonumber(opts.minSafeMarginPx) or 24) * math.min(sx, sy)
local cx1, cy1 = r.mapPoint(1040, 0, "top_right")
local cx2, cy2 = r.mapPoint(1440, 255, "top_right")
if pointToRectDist(tx, ty, { cx1, cy1, cx2, cy2 }) < safeMargin then
return false, "top_right_diamond_shop_zone"
end
if opts.onCityHud == true then
local vx1, vy1 = r.mapPoint(1210, 540, "top_right")
local vx2, vy2 = r.mapPoint(1435, 735, "top_right")
if pointToRectDist(tx, ty, { vx1, vy1, vx2, vy2 }) < safeMargin then
return false, "city_hud_value_pack_guard"
end
end
local sx1, sy1 = r.mapPoint(1210, 670, "top_right")
local sx2, sy2 = r.mapPoint(1410, 840, "top_right")
if pointToRectDist(tx, ty, { sx1, sy1, sx2, sy2 }) < safeMargin then
return false, "event_shop_cart_guard"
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
return true, nil
end
function M.hasEventCenterEntry(r, anchors)
if not anchors then return false, nil end
if anchors.hud_btn_events_regular and r.exists("hud_btn_events_regular", { quiet = true }) then
return true, "hud_btn_events_regular"
end
return sharedEventClaim.hasEventHudEntry(r, anchors)
end
function M.isEventCenterOpen(r, anchors)
if not anchors then return false end
if nav.isOnCityOrWorldHud(r, anchors) then return false end
return sharedEventClaim.isEventHubScreen(r, anchors)
or (anchors.events_regular_title_3res and r.exists("events_regular_title_3res", { quiet = true }))
or (anchors.trials_tab_icon and r.exists("trials_tab_icon", { quiet = true }))
or (anchors.event_calendar_tab_icon and r.exists("event_calendar_tab_icon", { quiet = true }))
or false
end
function M.isTrialsSubpanelOpen(r, anchors)
if not anchors then return false end
if nav.isOnCityOrWorldHud(r, anchors) then return false end
return (anchors.trials_subpanel_achievement_trophy and r.exists("trials_subpanel_achievement_trophy", { quiet = true }))
or (anchors.trials_btn_daily_task and r.exists("trials_btn_daily_task", { quiet = true }))
or false
end
function M.isTrialsPopupOpen(r, anchors)
if not anchors then return false, nil end
if anchors.trials_task_popup_marker and r.exists("trials_task_popup_marker", { quiet = true }) then
return true, "trials_task_popup_marker"
end
if anchors.trials_achievement_popup_marker and r.exists("trials_achievement_popup_marker", { quiet = true }) then
return true, "trials_achievement_popup_marker"
end
return false, nil
end
function M.isTrialsAnyScreen(r, anchors)
return M.isTrialsSubpanelOpen(r, anchors) or select(1, M.isTrialsPopupOpen(r, anchors))
end
function M.stepTrials(r, anchors, tracker, state, opts)
state = state or {}
opts = opts or {}
local summary = opts.summary
local commitFlag = opts.commit ~= false
local delayMs = tonumber(opts.delayMs) or (tracker and tracker.actionDelayMs) or 650
local labelPrefix = tostring(opts.labelPrefix or "trials")
state.claims = state.claims or 0
state.battles = state.battles or 0
state.claimWork = state.claimWork or { claimed = 0, chestClaims = 0, tabSwitches = 0 }
state.formationWork = state.formationWork or { deploys = 0 }
local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
if hazardHit then
r.trace("trials_hazard_blocked", { hazard = hazardName })
return "hazard_blocked", hazardName
end
if (not M.isEventCenterOpen(r, anchors)) and sharedFormation.detectMode(r, anchors) ~= nil then
local fStatus, fMode, fDetail = sharedFormation.stepDeployAndCommit(r, anchors, state.formationWork, {
commit = commitFlag,
delayMs = delayMs,
paidHazardRects = opts.paidHazardRects,
labelPrefix = labelPrefix,
})
if fStatus == "dry_commit" then
r.trace("trials_dry_commit", { anchor = fDetail or fMode or "formation_deploy" })
return "dry_commit", fDetail or fMode
elseif fStatus == "committed" then
state.battles = state.battles + 1
if summary then
summary.trialRunsCompleted = (summary.trialRunsCompleted or 0) + 1
end
nav.persistSet(r, "trials_done_ts", os.time())
r.trace("trial_battle_started", { anchor = fDetail or fMode, count = state.battles })
return "battle_started", fDetail or fMode
elseif fStatus == "quick_deployed" then
return "popup_opened", fDetail or fMode
end
end
local popupOpen, popupAnchor = M.isTrialsPopupOpen(r, anchors)
if popupOpen and popupAnchor then
local cStatus, cDetail = sharedEventClaim.stepClaim(r, anchors, state.claimWork, {
tracker = tracker,
summary = summary,
commit = commitFlag,
delayMs = delayMs,
maxClaims = 6,
maxChestClaims = 0,
maxTabSwitches = 0,
allowTabSwipe = false,
claimAnchors = TRIALS_CLAIM_ANCHORS,
chestAnchors = {},
tabAnchors = {},
paidHazardAnchors = TRIALS_POPUP_HAZARD_ANCHORS,
paidHazardRects = opts.paidHazardRects,
labelPrefix = labelPrefix,
})
if cStatus == "dry_commit" then
r.trace("trials_dry_commit", { anchor = cDetail or "btn_event_claim_green", popup = popupAnchor })
return "dry_commit", cDetail
elseif cStatus == "claimed" then
state.claims = state.claims + 1
if summary then
summary.trialRunsCompleted = (summary.trialRunsCompleted or 0) + 1
end
nav.persistSet(r, "trials_done_ts", os.time())
r.trace("trial_reward_claimed", { anchor = cDetail, popup = popupAnchor, count = state.claims })
return "reward_claimed", cDetail
elseif cStatus == "paid_hazard_skipped" then
r.trace("trials_hazard_blocked", { hazard = cDetail, popup = popupAnchor })
return "hazard_blocked", cDetail
elseif cStatus == "dismissed_banner" then
return "popup_opened", cDetail
end
if popupAnchor == "trials_task_popup_marker" then
state.taskChecked = true
else
state.achievementChecked = true
end
if r.tapAnchor(popupAnchor, { quiet = true, afterMs = delayMs + 550 }) then
r.resetStagnation()
r.trace("trials_popup_closed", { popup = popupAnchor, claims = state.claims })
return "popup_closed", popupAnchor
end
r.key("back", { afterMs = delayMs + 550 })
r.resetStagnation()
return "popup_closed", "key_back"
end
if not M.isTrialsSubpanelOpen(r, anchors) then
return "waiting", "not_on_trials_subpanel"
end
if not state.taskChecked and anchors.trials_btn_daily_task then
local spec = anchors.trials_btn_daily_task
local px, py, m = r.find("trials_btn_daily_task", { quiet = true })
if px then
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or -45
local oy = (spec.tapOffset and spec.tapOffset[2]) or 0
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeTrialsTap(r, tx, ty, opts)
if not safeOk then
r.trace("trials_hazard_blocked", { reason = unsafeReason, anchor = "trials_btn_daily_task" })
return "hazard_blocked", unsafeReason
end
if type(r.captureEvidence) == "function"
and ((type(r.isCaptureOnStep) == "function" and r.isCaptureOnStep())
or (type(r.isDryCommit) == "function" and r.isDryCommit())) then
r.captureEvidence("trials_before_commit", {
anchor = "trials_btn_daily_task",
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
end
local ok, tag = r.tap(tx, ty, {
raw = true,
commit = commitFlag,
anchor = "trials_btn_daily_task",
label = labelPrefix .. "_open_daily_task",
afterMs = delayMs + 850,
})
if ok then
r.resetStagnation()
if tag == "dry_commit" then
r.trace("trials_dry_commit", {
anchor = "trials_btn_daily_task",
x = math.floor(tx + 0.5),
y = math.floor(ty + 0.5),
})
return "dry_commit", "trials_btn_daily_task"
end
state.taskOpened = true
r.trace("trials_open_daily_task", { x = math.floor(tx + 0.5), y = math.floor(ty + 0.5) })
return "popup_opened", "trials_btn_daily_task"
end
end
end
if state.taskChecked and not state.achievementChecked and anchors.trials_subpanel_achievement_trophy then
local spec = anchors.trials_subpanel_achievement_trophy
local px, py, m = r.find("trials_subpanel_achievement_trophy", { quiet = true })
if px then
local sx = (m and m.scaleX) or select(1, r.getScale()) or 1.0
local sy = (m and m.scaleY) or select(2, r.getScale()) or 1.0
local ox = (spec.tapOffset and spec.tapOffset[1]) or -26
local oy = (spec.tapOffset and spec.tapOffset[2]) or -15
local tx, ty = px + ox * sx, py + oy * sy
local safeOk, unsafeReason = isSafeTrialsTap(r, tx, ty, opts)
if not safeOk then
r.trace("trials_hazard_blocked", { reason = unsafeReason, anchor = "trials_subpanel_achievement_trophy" })
return "hazard_blocked", unsafeReason
end
if r.tap(tx, ty, {
raw = true,
anchor = "trials_subpanel_achievement_trophy",
label = labelPrefix .. "_open_achievement",
afterMs = delayMs + 850,
}) then
r.resetStagnation()
state.achievementOpened = true
r.trace("trials_open_achievement", { x = math.floor(tx + 0.5), y = math.floor(ty + 0.5) })
return "popup_opened", "trials_subpanel_achievement_trophy"
end
end
end
nav.persistSet(r, "trials_done_ts", os.time())
if (state.claims + state.battles) > 0 then
r.trace("trials_attempts_done", {
claims = state.claims,
battles = state.battles,
cooldownSec = TRIALS_COOLDOWN_SEC,
})
return "attempts_done", "rewards_or_battles_done"
end
r.trace("trials_not_open", {
reason = "no_free_claims_or_fc2_gate",
cooldownSec = TRIALS_COOLDOWN_SEC,
})
return "not_open", "no_free_claims_or_fc2_gate"
end
local function exitTrialsStep(r, anchors, tracker, delay)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
return true, "city_hud"
end
if tryUnblockTrialsTutorialHand(r, tracker, anchors, delay) then
return false, "tutorial_hand_unblocked"
end
if anchors and anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true }) then
if r.tapAnchor("hud_city_btn", { quiet = true, afterMs = delay + 950 }) then
tracker._closeXStreak = 0
r.resetStagnation()
return false, "return_from_world_map"
end
end
local popupOpen, popupAnchor = M.isTrialsPopupOpen(r, anchors)
if popupOpen and popupAnchor and r.tapAnchor(popupAnchor, { quiet = true, afterMs = delay + 550 }) then
tracker._closeXStreak = 0
r.resetStagnation()
return false, "close_trials_popup"
end
if anchors.btn_top_left_back_arrow and r.exists("btn_top_left_back_arrow", { quiet = true }) then
if r.tapAnchor("btn_top_left_back_arrow", { quiet = true, afterMs = delay + 750 }) then
tracker._closeXStreak = 0
r.resetStagnation()
return false, "back_arrow_events"
end
end
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
return false, "try_back_or_close"
end
return false, "waiting"
end
local function navigateToTrialsTab(r, anchors, st, delay, labelPrefix)
if anchors.trials_tab_icon and r.exists("trials_tab_icon", { quiet = true }) then
if st.tabTaps < 2 and r.tapAnchor("trials_tab_icon", { quiet = true, afterMs = delay + 1000 }) then
st.tabTaps = st.tabTaps + 1
st.waitTicks = 0
r.resetStagnation()
r.trace(labelPrefix .. "_tap_tab", { attempt = st.tabTaps })
return "tapped"
end
return "exhausted"
end
if st.tabSwipes < 4 then
local tabSwipeY = computeSafeTabSwipeY()
st.tabSwipes = st.tabSwipes + 1
local dir = (st.tabSwipes <= 2) and "left" or "right"
if dir == "left" then
r.swipe(990, tabSwipeY, 220, tabSwipeY, 380, { attach = "top" })
else
r.swipe(220, tabSwipeY, 990, tabSwipeY, 380, { attach = "top" })
end
r.sleep(550)
r.resetStagnation()
r.trace(labelPrefix .. "_swipe_tabs", { swipe = st.tabSwipes, direction = dir, y = tabSwipeY })
return "swiped"
end
return "not_found"
end
function M.registerTrialsFlow(rt, tracker, anchors, opts)
opts = opts or {}
local prefix = opts.prefix or "loop_trials"
local nextState = opts.nextState
local summary = opts.summary
local onDone = opts.onDone
local delay = (tracker and tracker.actionDelayMs) or 650
local sEnter = prefix .. "_enter"
local sAct = prefix .. "_act"
local sExit = prefix .. "_exit"
local st = {
enterTries = 0,
tabSwipes = 0,
tabTaps = 0,
waitTicks = 0,
actSteps = 0,
exitTicks = 0,
exitIdleSteps = 0,
backSettleTicks = 0,
outcome = "unknown",
work = {
claims = 0,
battles = 0,
taskChecked = false,
achievementChecked = false,
claimWork = { claimed = 0, chestClaims = 0, tabSwitches = 0 },
formationWork = { deploys = 0 },
},
}
local function resetFlow()
st.enterTries = 0
st.tabSwipes = 0
st.tabTaps = 0
st.waitTicks = 0
st.actSteps = 0
st.exitTicks = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
st.outcome = "unknown"
st.work.claims = 0
st.work.battles = 0
st.work.taskChecked = false
st.work.achievementChecked = false
st.work.claimWork = { claimed = 0, chestClaims = 0, tabSwitches = 0 }
st.work.formationWork = { deploys = 0 }
end
local function finish(r, reason)
local finalReason = reason or st.outcome or "trials_done"
local totalActions = (st.work.claims or 0) + (st.work.battles or 0)
nav.persistSet(r, "trials_done_ts", os.time())
r.trace("trials_done", {
reason = finalReason,
claims = st.work.claims or 0,
battles = st.work.battles or 0,
cooldownSec = TRIALS_COOLDOWN_SEC,
})
if type(onDone) == "function" then
onDone(r, finalReason, totalActions)
end
resetFlow()
tracker.resetStreak()
if nextState then return nextState end
r.succeed("trials_complete")
end
rt.state(sEnter, function(r)
local hazardHit, hazardName = M.isSpendHazardPresent(r, anchors, opts)
if hazardHit then
st.outcome = "hazard_blocked"
r.trace("trials_hazard_blocked", { phase = "enter", hazard = hazardName })
st.exitTicks = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
if tryUnblockTrialsTutorialHand(r, tracker, anchors, delay) then
st.waitTicks = 0
return
end
if M.isTrialsAnyScreen(r, anchors)
or ((not M.isEventCenterOpen(r, anchors)) and sharedFormation.detectMode(r, anchors) ~= nil) then
st.waitTicks = 0
st.actSteps = 0
return sAct
end
if M.isEventCenterOpen(r, anchors) then
local navRes = navigateToTrialsTab(r, anchors, st, delay, "trials")
if navRes == "tapped" or navRes == "swiped" then
return
end
st.outcome = "locked"
nav.persistSet(r, "trials_done_ts", os.time())
r.trace("trials_locked", { reason = "trials_tab_not_found", cooldownSec = TRIALS_COOLDOWN_SEC })
st.exitTicks = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
if nav.isInCity(r, anchors) then
local hasEntry, entryAnchor = M.hasEventCenterEntry(r, anchors)
if hasEntry and entryAnchor and st.enterTries < 2 then
st.enterTries = st.enterTries + 1
if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 1100 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("trials_open_events", { anchor = entryAnchor, attempt = st.enterTries })
return
end
end
st.outcome = "locked"
nav.persistSet(r, "trials_done_ts", os.time())
r.trace("trials_locked", { reason = "event_center_unavailable", cooldownSec = TRIALS_COOLDOWN_SEC })
return finish(r, "locked")
end
st.waitTicks = st.waitTicks + 1
local maxEnterWait = (st.enterTries >= 1) and 12 or 5
local waitSleepMs = (st.enterTries >= 1) and 500 or 400
if st.waitTicks >= maxEnterWait then
st.outcome = "locked"
nav.persistSet(r, "trials_done_ts", os.time())
r.trace("trials_locked", { reason = "enter_timeout", cooldownSec = TRIALS_COOLDOWN_SEC })
st.exitTicks = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
if st.enterTries >= 1 and (st.waitTicks == 4 or st.waitTicks == 8) then
r.heartbeat("trials_events_transition")
end
r.sleep(waitSleepMs)
end)
rt.state(sAct, function(r)
if tryUnblockTrialsTutorialHand(r, tracker, anchors, delay) then
st.waitTicks = 0
return
end
st.actSteps = st.actSteps + 1
if st.actSteps > 12 then
st.outcome = (st.work.claims + st.work.battles) > 0 and "attempts_done" or "not_open"
nav.persistSet(r, "trials_done_ts", os.time())
r.trace(st.outcome == "attempts_done" and "trials_attempts_done" or "trials_not_open", {
reason = "act_step_cap",
cooldownSec = TRIALS_COOLDOWN_SEC,
})
st.exitTicks = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
local status, detail = M.stepTrials(r, anchors, tracker, st.work, {
summary = summary,
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "trials",
})
if status == "reward_claimed" or status == "popup_opened" or status == "popup_closed" then
st.waitTicks = 0
return
end
if status == "dry_commit" or status == "battle_started" or status == "attempts_done" or status == "not_open" or status == "hazard_blocked" then
st.outcome = status
r.trace("trials_act_finish", { outcome = status, detail = detail, claims = st.work.claims, battles = st.work.battles })
st.exitTicks = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "not_open"
nav.persistSet(r, "trials_done_ts", os.time())
r.trace("trials_not_open", { reason = "act_wait_timeout", cooldownSec = TRIALS_COOLDOWN_SEC })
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
r.heartbeat("trials_city_return_settle")
r.sleep(500)
return
end
st.exitTicks = st.exitTicks + 1
if st.exitTicks > 14 then
return finish(r, st.outcome or "exit_timeout")
end
local _, exitTag = exitTrialsStep(r, anchors, tracker, delay)
if exitTag == "back_arrow_events" or exitTag == "return_from_world_map" then
st.backSettleTicks = 4
st.exitIdleSteps = 0
elseif exitTag == "waiting" and not nav.isOnCityOrWorldHud(r, anchors) then
st.exitIdleSteps = st.exitIdleSteps + 1
if st.exitIdleSteps >= 4 then
st.exitIdleSteps = 0
r.key("back", { afterMs = delay + 550 })
r.resetStagnation()
else
r.sleep(500)
end
else
st.exitIdleSteps = 0
end
end)
return sEnter
end
function M.registerSoloTestFlow(rt, tracker, anchors, opts)
opts = opts or {}
local delay = (tracker and tracker.actionDelayMs) or 650
local maxPreHomingSteps = tonumber(opts.maxPreHomingSteps) or 8
local maxPostHomingSteps = tonumber(opts.maxPostHomingSteps) or 14
local sHoming = "homing_to_city"
local sEnter = "trials_solo_enter"
local sAct = "trials_solo_act"
local sExit = "trials_homing_exit"
local st = {
homingSteps = 0,
homingIdleSteps = 0,
homingSettleTicks = 0,
enterTries = 0,
tabSwipes = 0,
tabTaps = 0,
waitTicks = 0,
actSteps = 0,
exitSteps = 0,
exitIdleSteps = 0,
backSettleTicks = 0,
outcome = "unknown",
work = {
claims = 0,
battles = 0,
taskChecked = false,
achievementChecked = false,
claimWork = { claimed = 0, chestClaims = 0, tabSwitches = 0 },
formationWork = { deploys = 0 },
},
}
local function resetSoloState()
st.homingSteps = 0
st.homingIdleSteps = 0
st.homingSettleTicks = 0
st.enterTries = 0
st.tabSwipes = 0
st.tabTaps = 0
st.waitTicks = 0
st.actSteps = 0
st.exitSteps = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
st.outcome = "unknown"
st.work.claims = 0
st.work.battles = 0
st.work.taskChecked = false
st.work.achievementChecked = false
st.work.claimWork = { claimed = 0, chestClaims = 0, tabSwitches = 0 }
st.work.formationWork = { deploys = 0 }
end
rt.state(sHoming, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
st.homingSteps = 0
st.homingIdleSteps = 0
st.homingSettleTicks = 0
st.enterTries = 0
st.tabSwipes = 0
st.tabTaps = 0
st.waitTicks = 0
tracker._closeXStreak = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("trials_pre_homing_city", { phase = "phase0" })
end
r.trace("trials_homing_ready", {})
return sEnter
end
if st.homingSettleTicks > 0 and not nav.isOnCityOrWorldHud(r, anchors) then
st.homingSettleTicks = st.homingSettleTicks - 1
r.heartbeat("trials_pre_homing_settle")
r.sleep(500)
return
end
st.homingSteps = st.homingSteps + 1
if st.homingSteps > maxPreHomingSteps then
r.trace("trials_homing_failed", { steps = st.homingSteps })
r.fail("HOMING_FAILED")
return
end
local _, exitTag = exitTrialsStep(r, anchors, tracker, delay)
if exitTag == "return_from_world_map" or exitTag == "back_arrow_events" then
st.homingSettleTicks = 4
st.homingIdleSteps = 0
elseif exitTag == "waiting" and not nav.isOnCityOrWorldHud(r, anchors) then
st.homingIdleSteps = st.homingIdleSteps + 1
if st.homingIdleSteps >= 3 then
st.homingIdleSteps = 0
r.key("back", { afterMs = delay + 550 })
r.resetStagnation()
r.trace("homing_key_back_fallback", { steps = st.homingSteps, phase = "pre_homing" })
else
r.sleep(500)
end
else
st.homingIdleSteps = 0
end
end)
rt.state(sEnter, function(r)
if select(1, M.isSpendHazardPresent(r, anchors, opts)) then
st.waitTicks = 0
return sAct
end
if tryUnblockTrialsTutorialHand(r, tracker, anchors, delay) then
st.waitTicks = 0
return
end
if M.isTrialsAnyScreen(r, anchors)
or ((not M.isEventCenterOpen(r, anchors)) and sharedFormation.detectMode(r, anchors) ~= nil) then
st.waitTicks = 0
st.actSteps = 0
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("trials_subpanel_entered", {})
end
return sAct
end
if M.isEventCenterOpen(r, anchors) then
local navRes = navigateToTrialsTab(r, anchors, st, delay, "trials_solo")
if navRes == "tapped" or navRes == "swiped" then
return
end
st.outcome = "locked"
nav.persistSet(r, "trials_done_ts", os.time())
r.trace("trials_locked", { reason = "trials_tab_not_found", cooldownSec = TRIALS_COOLDOWN_SEC })
st.exitSteps = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
if nav.isInCity(r, anchors) then
local hasEntry, entryAnchor = M.hasEventCenterEntry(r, anchors)
if hasEntry and entryAnchor and st.enterTries < 2 then
st.enterTries = st.enterTries + 1
if r.tapAnchor(entryAnchor, { quiet = true, afterMs = delay + 1100 }) then
st.waitTicks = 0
r.resetStagnation()
r.trace("trials_solo_open_events", { anchor = entryAnchor, attempt = st.enterTries })
return
end
end
st.outcome = "locked"
nav.persistSet(r, "trials_done_ts", os.time())
r.trace("trials_locked", { reason = "event_center_unavailable", cooldownSec = TRIALS_COOLDOWN_SEC })
st.exitSteps = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
local maxEnterWait = (st.enterTries >= 1) and 12 or 5
local waitSleepMs = (st.enterTries >= 1) and 500 or 350
if st.waitTicks >= maxEnterWait then
st.outcome = "locked"
nav.persistSet(r, "trials_done_ts", os.time())
r.trace("trials_locked", { reason = "solo_enter_timeout", cooldownSec = TRIALS_COOLDOWN_SEC })
st.exitSteps = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
if st.enterTries >= 1 and (st.waitTicks == 4 or st.waitTicks == 8) then
r.heartbeat("trials_events_transition")
end
r.sleep(waitSleepMs)
end)
rt.state(sAct, function(r)
if tryUnblockTrialsTutorialHand(r, tracker, anchors, delay) then
st.waitTicks = 0
return
end
st.actSteps = st.actSteps + 1
if st.actSteps > 12 then
st.outcome = (st.work.claims + st.work.battles) > 0 and "attempts_done" or "not_open"
nav.persistSet(r, "trials_done_ts", os.time())
r.trace(st.outcome == "attempts_done" and "trials_attempts_done" or "trials_not_open", {
reason = "solo_act_step_cap",
cooldownSec = TRIALS_COOLDOWN_SEC,
})
st.exitSteps = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
local status, detail = M.stepTrials(r, anchors, tracker, st.work, {
commit = true,
delayMs = delay,
paidHazardRects = opts.paidHazardRects,
labelPrefix = "trials_solo",
})
if status == "reward_claimed" or status == "popup_opened" or status == "popup_closed" then
st.waitTicks = 0
return
end
if status == "dry_commit" or status == "battle_started" or status == "attempts_done" or status == "not_open" or status == "hazard_blocked" then
st.outcome = status
r.trace("trials_solo_act_finish", { outcome = status, detail = detail, claims = st.work.claims, battles = st.work.battles })
st.exitSteps = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
st.waitTicks = st.waitTicks + 1
if st.waitTicks >= 4 then
st.outcome = "not_open"
nav.persistSet(r, "trials_done_ts", os.time())
r.trace("trials_not_open", { reason = "solo_act_timeout", cooldownSec = TRIALS_COOLDOWN_SEC })
st.exitSteps = 0
st.exitIdleSteps = 0
st.backSettleTicks = 0
return sExit
end
r.sleep(350)
end)
rt.state(sExit, function(r)
if nav.isInCity(r, anchors) and not nav.isQuickQueueOpen(r, anchors) then
local finalOutcome = st.outcome
local claimsCount = st.work.claims
local battlesCount = st.work.battles
if type(r.captureEvidence) == "function" and r.isCaptureOnStep() then
r.captureEvidence("trials_post_homing_city", { outcome = finalOutcome, claims = claimsCount, battles = battlesCount })
end
r.trace("trials_solo_done", { outcome = finalOutcome, claims = claimsCount, battles = battlesCount })
resetSoloState()
r.succeed("trials_solo_complete")
return
end
if st.backSettleTicks > 0 and not nav.isOnCityOrWorldHud(r, anchors) then
st.backSettleTicks = st.backSettleTicks - 1
r.heartbeat("trials_city_return_settle")
r.sleep(500)
return
end
st.exitSteps = st.exitSteps + 1
if st.exitSteps > maxPostHomingSteps then
r.trace("trials_post_homing_failed", { steps = st.exitSteps, outcome = st.outcome })
resetSoloState()
r.fail("POST_HOMING_FAILED")
return
end
local _, exitTag = exitTrialsStep(r, anchors, tracker, delay)
if exitTag == "back_arrow_events" or exitTag == "return_from_world_map" then
st.backSettleTicks = 4
st.exitIdleSteps = 0
elseif exitTag == "waiting" and not nav.isOnCityOrWorldHud(r, anchors) then
st.exitIdleSteps = st.exitIdleSteps + 1
if st.exitIdleSteps >= 4 then
st.exitIdleSteps = 0
r.key("back", { afterMs = delay + 550 })
r.resetStagnation()
r.trace("homing_key_back_fallback", { steps = st.exitSteps, phase = "post_homing" })
else
r.sleep(500)
end
else
st.exitIdleSteps = 0
end
end)
return sHoming
end
return M
end
package.loaded["whiteout.mod_autoloop"] = nil
package.preload["whiteout.mod_autoloop"] = function(...)
local nav = require("whiteout.common_nav")
local modExplore = require("whiteout.mod_exploration")
local modHero = require("whiteout.mod_hero")
local modDaily = require("whiteout.mod_daily")
local modGuide = require("whiteout.mod_guide")
local modCityOps = require("whiteout.mod_city_ops")
local modResearch = require("whiteout.mod_research")
local modIntel = require("whiteout.mod_intel")
local modHospital = require("whiteout.mod_hospital")
local modArena = require("whiteout.mod_arena")
local modStore = require("whiteout.mod_store")
local modAlliance = require("whiteout.mod_alliance")
local modGather = require("whiteout.mod_gather")
local modHeroEquip = require("whiteout.mod_hero_equip")
local modRankedEvents = require("whiteout.mod_ranked_events")
local modAutoRally = require("whiteout.mod_auto_rally")
local modBankEmbassy = require("whiteout.mod_bank_embassy")
local modPlayer = require("whiteout.mod_player")
local modTrapJoy = require("whiteout.mod_trap_joy")
local modMercDuel = require("whiteout.mod_merc_duel")
local modAccelOps = require("whiteout.mod_accel_ops")
local modFavorites = require("whiteout.mod_favorites")
local modMacroPlan = require("whiteout.mod_macro_plan")
local modTrials = require("whiteout.mod_trials")
local sharedFormation = require("whiteout.shared_formation")
local sharedEventClaim = require("whiteout.shared_event_claim")
local sharedShop = require("whiteout.shared_shop")
local sharedAccel = require("whiteout.shared_accel")
local sharedQueue = require("whiteout.shared_queue")
local sharedMarch = require("whiteout.shared_march")
local M = {}
local INTEL_SUBSCREEN_ANCHORS = {
"btn_intel_goto_view_blue",
"btn_intel_goto_view_blue_720p",
"modal_intel_card_header_720p",
"btn_intel_rescue_green",
"btn_intel_rescue_green_720p",
"btn_intel_explore_blue",
}
local FURNACE_SUBSCREEN_ANCHORS = {
"modal_get_more_header",
"btn_furnace_drawer_upgrade",
"btn_upgrade_bottom_right_blue",
"btn_furnace_speedup_bottom_right",
"btn_building_alliance_help_bubble_city",
"btn_building_alliance_help_bubble",
"icon_upgrade_cancel_red",
"btn_prereq_goto_blue",
"btn_prereq_goto_blue_720p",
"modal_speedup_header",
"btn_modal_upgrade_blue",
"btn_building_radial_upgrade",
"btn_building_radial_speedup",
}
local RESEARCH_SUBSCREEN_ANCHORS = {
"research_screen_marker",
}
local GUIDE_SUBSCREEN_ANCHORS = {
"tutorial_hand_dl",
"tutorial_hand_dr",
"tutorial_hand_down",
"tutorial_hand_ul",
"chapter_header_title",
"btn_claim_green",
"btn_claim_all_green",
"modal_survivor_arrival_goto",
"btn_build_bottom",
"btn_build_bottom_v2",
"btn_survivor_assign_plus_green",
"btn_upgrade_bottom",
"btn_building_header_upgrade",
"btn_furnace_drawer_upgrade",
"btn_upgrade_bottom_right_blue",
"btn_prereq_goto_blue",
"btn_prereq_goto_blue_720p",
"btn_building_radial_upgrade",
"btn_modal_upgrade_blue",
"modal_speedup_header",
"arena_screen_header",
"arena_screen_header_16x9",
"modal_arena_list_header",
"btn_world_march_deploy_blue",
"btn_world_beast_attack_orange",
"world_beast_card_cta",
"world_search_drawer_search",
"btn_furniture_upgrade_blue",
"btn_furniture_build_blue",
"btn_furniture_build_blue_720p",
"btn_furniture_action_blue",
"btn_furniture_next_blue",
"btn_instant_finish_diamond_bottom",
"icon_upgrade_cancel_red",
"btn_recruit_free_green",
"hero_levelup_red_dot",
}
local BARRACKS_SUBSCREEN_ANCHORS = {
"barracks_screen_marker",
"btn_troop_train_blue",
"btn_building_radial_train",
}
local EXPLORE_SUBSCREEN_ANCHORS = {
"explore_hub_header",
"explore_hub_header_720p",
"explore_idle_chest_720p",
"btn_explore_battle",
"btn_explore_quick_deploy",
"btn_explore_fight_start",
"btn_explore_next_stage",
"btn_explore_return_city",
"explore_battle_defeat_banner",
"explore_battle_defeat_return_city",
"explore_skill_tutorial_tip",
"explore_combat_pause_btn",
"explore_combat_auto_btn",
}
local HERO_SUBSCREEN_ANCHORS = {
"hero_list_header",
"btn_hero_recruit_entry",
"btn_hero_recruit_entry_right",
"hero_card_recruitable_green",
"hero_recruit_screen_marker",
"hero_recruit_screen_marker_v2",
"btn_recruit_free_green",
"btn_recruit_gold_key_x1",
"hero_detail_tab_attr",
"hero_detail_tab_attr_3tab",
"modal_hero_story_close_x",
"hero_starup_btn_red_dot",
"hero_detail_tab_skill_active_red",
}
local RADIAL_ANCHORS = {
btn_building_radial_upgrade = true,
btn_building_radial_speedup = true,
btn_building_radial_train = true,
}
local WORLD_MAP_ONLY_ANCHORS = {
btn_world_march_deploy_blue = true,
btn_world_beast_attack_orange = true,
world_beast_card_cta = true,
world_search_drawer_search = true,
}
local function anyExists(r, anchors, names, skipRadial, skipWorldMap)
for i = 1, #names do
local name = names[i]
if (not skipRadial or not RADIAL_ANCHORS[name])
and (not skipWorldMap or not WORLD_MAP_ONLY_ANCHORS[name])
and anchors[name] and r.exists(name, { quiet = true }) then
return true
end
end
return false
end
function M.register(rt, tracker, anchors, opts)
opts = opts or {}
local cooldownRounds = tonumber(opts.cooldownRounds) or 90
local guideCooldownRounds = tonumber(opts.guideCooldownRounds) or 12
local guideBudgetRounds = tonumber(opts.guideBudgetRounds) or 18
local maxCycles = tonumber(opts.maxCycles) or 0
local stopWhenIdle = (opts.stopWhenIdle == true) or (opts.allowExit == true)
local soloMod = (type(rt.getSoloModule) == "function" and rt.getSoloModule()) or nil
if soloMod == "" then soloMod = nil end
if soloMod == "formation" or soloMod == "shared_formation" then
return sharedFormation.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "event_claim" or soloMod == "shared_event_claim" then
return sharedEventClaim.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "shop" or soloMod == "shared_shop" then
return sharedShop.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "accel" or soloMod == "shared_accel" then
return sharedAccel.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "queue" or soloMod == "shared_queue" then
return sharedQueue.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "march" or soloMod == "shared_march" then
return sharedMarch.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "store" or soloMod == "nomadic_merchant" or soloMod == "mysterious_store" then
return modStore.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "alliance" or soloMod == "mod_alliance" then
return modAlliance.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "gather" or soloMod == "world_gather" or soloMod == "mod_gather" then
return modGather.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "hero_equip" or soloMod == "mod_hero_equip" then
return modHeroEquip.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "ranked_events" or soloMod == "mod_ranked_events" then
return modRankedEvents.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "auto_rally" or soloMod == "mod_auto_rally" then
return modAutoRally.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "bank_embassy" or soloMod == "mod_bank_embassy" then
return modBankEmbassy.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "player" or soloMod == "mod_player" then
return modPlayer.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "trap_joy" or soloMod == "mod_trap_joy" then
return modTrapJoy.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "merc_duel" or soloMod == "mod_merc_duel" then
return modMercDuel.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "accel_ops" or soloMod == "mod_accel_ops" then
return modAccelOps.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "favorites" or soloMod == "world_favorites" or soloMod == "mod_favorites" then
return modFavorites.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "macro_plan" or soloMod == "mod_macro_plan" then
return modMacroPlan.registerSoloTestFlow(rt, tracker, anchors, opts)
end
if soloMod == "trials" or soloMod == "endlesstrial" or soloMod == "mod_trials" then
return modTrials.registerSoloTestFlow(rt, tracker, anchors, opts)
end
local function allowModule(name, optVal)
if soloMod then
return soloMod == name
end
return optVal ~= false
end
local furnaceOpt = (opts.allowFurnaceClimb ~= nil) and opts.allowFurnaceClimb or opts.allowFurnace
local allowGuide = allowModule("guide", opts.allowGuide)
local allowFurnaceClimb = allowModule("furnace", furnaceOpt)
local allowChiefOrders = allowModule("chief_orders", opts.allowChiefOrders)
local allowResearch = allowModule("research", opts.allowResearch)
local allowTroops = allowModule("troops", opts.allowTroops)
local allowHospital = allowModule("hospital", opts.allowHospital)
local allowArena = allowModule("arena", opts.allowArena)
local allowStore = allowModule("store", opts.allowStore)
local allowExplore = allowModule("explore", opts.allowExplore)
local allowHero = allowModule("hero", opts.allowHero)
local allowHeroEquip = allowModule("hero_equip", opts.allowHeroEquip)
local allowRankedEvents = allowModule("ranked_events", opts.allowRankedEvents)
local allowAutoRally = allowModule("auto_rally", opts.allowAutoRally)
local allowBankEmbassy = allowModule("bank_embassy", opts.allowBankEmbassy)
local allowPlayer = allowModule("player", opts.allowPlayer)
local allowTrapJoy = allowModule("trap_joy", opts.allowTrapJoy)
local allowMercDuel = allowModule("merc_duel", opts.allowMercDuel)
local allowAccelOps = allowModule("accel_ops", opts.allowAccelOps)
local allowFavorites = allowModule("favorites", opts.allowFavorites)
local allowMacroPlan = allowModule("macro_plan", opts.allowMacroPlan)
local allowTrials = allowModule("trials", opts.allowTrials)
local allowDaily = allowModule("daily", opts.allowDaily)
local allowBag = (soloMod == "bag") or ((not soloMod) and opts.allowBag == true)
local allowSurvivors = allowModule("survivors", opts.allowSurvivors)
local allowIntel = allowModule("intel", opts.allowIntel)
local allowGather = allowModule("gather", opts.allowGather)
local furnaceClimbSteps = tonumber(opts.furnaceClimbSteps) or 65
local summary = {
mailClaimed = false,
exploreChestClaimed = false,
survivorsAssigned = 0,
exploreBattlesWon = 0,
exploreDefeats = 0,
heroFreeRecruited = 0,
heroLevelUps = 0,
heroStarUps = 0,
heroSkillUps = 0,
checkinClaimed = false,
vipClaimed = false,
allianceStatus = "skipped",
allianceChestsClaimed = 0,
allianceShopBought = 0,
allianceTechDonated = 0,
eventsClaimed = 0,
harvestFeastClaimed = 0,
redPacketsClaimed = 0,
intelClaimed = 0,
intelDispatched = 0,
gatherDispatched = 0,
chiefOrdersEnacted = 0,
missionsClaimed = 0,
cityUpgradesStarted = 0,
researchStarted = 0,
speedupsUsed = 0,
worldMarchesSent = 0,
worldBeastHunts = 0,
troopsTrained = 0,
hospitalHealsStarted = 0,
arenaBattles = 0,
arenaRewardsClaimed = 0,
storeTrades = 0,
storeFreeRefreshes = 0,
allianceWarehouseClaims = 0,
allianceApplies = 0,
heroDrillAssigned = 0,
heroGearEquipped = 0,
rankedEventClaims = 0,
autoRallyActivations = 0,
bankEmbassyActions = 0,
playerUpgrades = 0,
trapJoyActions = 0,
mercDuelActions = 0,
accelOpsBoosts = 0,
favoritesJumps = 0,
macroPlanDispatches = 0,
trialRunsCompleted = 0,
bagItemsUsed = 0,
skippedFeatures = {},
dispatched = {
chief_orders = 0,
furnace = 0,
research = 0,
troops = 0,
hospital = 0,
arena = 0,
store = 0,
hero_equip = 0,
ranked_events = 0,
auto_rally = 0,
bank_embassy = 0,
player = 0,
trap_joy = 0,
merc_duel = 0,
accel_ops = 0,
favorites = 0,
macro_plan = 0,
trials = 0,
guide = 0,
barracks = 0,
bag = 0,
vip = 0,
mail = 0,
missions = 0,
checkin = 0,
hero = 0,
explore = 0,
alliance = 0,
events = 0,
harvest_feast = 0,
red_packet = 0,
intel = 0,
gather = 0,
},
cycles = 0,
}
local hubState = "autoloop_hub"
local cooldowns = {}
local subscreenMisses = 0
local subscreenEscapeCycles = 0
local unknownScreenSettleTicks = 0
local unknownFinalBackSent = false
local lastSeenInterruptRound = 0
local standbyTicks = 0
local lastStandbyWakeKey = nil
local cycleCount = 0
local sliceStartHits = tonumber(_G.GM_HIT_COUNT) or 0
tracker.sliceStartHits = sliceStartHits
tracker.reconnectTapsInSlice = 0
tracker.onSliceYield = function(r)
summary.cycles = cycleCount
r.trace("autoloop_summary", summary)
end
local persistCooldowns = opts.persistCooldowns ~= false
local PERSIST_TTL_SEC = {
furnace = 210,
bag_refill = 210,
bag = 180,
chief_orders = 900,
research = 210,
troops = 180,
hospital = 300,
store = 14400,
hero_equip = 14400,
ranked_events = 10800,
auto_rally = 27000,
bank_embassy = 14400,
player = 21600,
trap_joy = 10800,
merc_duel = 10800,
accel_ops = 1800,
favorites = 14400,
macro_plan = 2700,
trials = 14400,
missions = 180,
red_packet = 120,
mail = 180,
vip = 240,
checkin = 240,
harvest_feast = 240,
alliance = 180,
hero = 180,
hero_recruit = 180,
events = 300,
intel = 1500,
gather = 180,
explore = 180,
arena = 3600,
}
local persistedCooldowns = {}
local emptyUntilTs = {}
local emptyStreak = {}
local EMPTY_BACKOFF_SCHEDULE = {
intel = { 1500, 2700, 3600 },
events = { 2700, 3600, 5400 },
guide = { 300, 900, 1800 },
research = { 600, 1200, 1800 },
hospital = { 600, 1200, 1800 },
arena = { 3600, 10800, 21600 },
alliance = { 360, 720, 1440 },
vip = { 360, 720, 1440 },
furnace = { 300, 600, 1200 },
troops = { 300, 600, 1200 },
gather = { 300, 600, 1200 },
hero = { 300, 600, 1200 },
chief_orders = { 3600, 5400, 7200 },
bag = { 300, 600, 1200 },
missions = { 300, 600, 1200 },
explore = { 300, 600, 1200 },
}
local function setPersistedCooldown(key, ts)
persistedCooldowns[key] = ts
if persistCooldowns then
if ts == nil then
nav.persistDelete(rt, "al_cd_" .. tostring(key))
else
nav.persistSet(rt, "al_cd_" .. tostring(key), ts)
end
end
end
local function setEmptyUntil(key, ts)
emptyUntilTs[key] = ts
if persistCooldowns then
if ts == nil then
nav.persistDelete(rt, "al_eu_" .. tostring(key))
else
nav.persistSet(rt, "al_eu_" .. tostring(key), ts)
end
end
end
local function setEmptyStreak(key, n)
emptyStreak[key] = n
if persistCooldowns then
if n == nil or n == 0 then
nav.persistDelete(rt, "al_es_" .. tostring(key))
else
nav.persistSet(rt, "al_es_" .. tostring(key), n)
end
end
end
if persistCooldowns then
local allSaved = nav.persistAll(rt)
if type(allSaved) == "table" then
for k, v in pairs(allSaved) do
if type(k) == "string" then
if string.sub(k, 1, 6) == "al_cd_" then
persistedCooldowns[string.sub(k, 7)] = tonumber(v)
elseif string.sub(k, 1, 6) == "al_eu_" then
emptyUntilTs[string.sub(k, 7)] = tonumber(v)
elseif string.sub(k, 1, 6) == "al_es_" then
emptyStreak[string.sub(k, 7)] = tonumber(v)
end
end
end
end
local intelEmptySaved = tonumber(nav.persistGet(rt, "intel_empty_until_ts"))
if type(intelEmptySaved) == "number" then
if os.time() < intelEmptySaved then
tracker.intelEmptyUntilTs = intelEmptySaved
setEmptyUntil("intel", math.max(tonumber(emptyUntilTs["intel"]) or 0, intelEmptySaved))
else
nav.persistDelete(rt, "intel_empty_until_ts")
end
end
local storeDoneSaved = tonumber(nav.persistGet(rt, "store_last_done_ts"))
if type(storeDoneSaved) == "number" and storeDoneSaved > 0 then
local storeUntil = storeDoneSaved + 14400
if os.time() < storeUntil then
setEmptyUntil("store", math.max(tonumber(emptyUntilTs["store"]) or 0, storeUntil))
end
end
end
local function currentRound()
return tracker.totalRounds or 0
end
local function getPersistCooldownRemaining(key)
if not persistCooldowns then
return 0
end
local untilTs = tonumber(persistedCooldowns[key])
if not untilTs then
return 0
end
local rem = untilTs - os.time()
if rem <= 0 then
setPersistedCooldown(key, nil)
return 0
end
return rem
end
local function isEmptyLocked(key)
local untilTs = tonumber(emptyUntilTs[key])
if not untilTs then
return false
end
if os.time() >= untilTs then
setEmptyUntil(key, nil)
return false
end
return true
end
local function clearEmptyLock(key, resetStreak)
setEmptyUntil(key, nil)
if resetStreak ~= false then
setEmptyStreak(key, 0)
end
end
local function isMarchQueueFullLocked()
local untilTs = tonumber(nav.persistGet(rt, "march_queue_full_until_ts"))
if type(untilTs) == "number" then
if os.time() < untilTs then
return true
end
nav.persistDelete(rt, "march_queue_full_until_ts")
end
return false
end
local function isReady(key)
if isEmptyLocked(key) then
return false
end
local untilRound = cooldowns[key]
if untilRound and currentRound() < untilRound then
return false
end
if getPersistCooldownRemaining(key) > 0 then
return false
end
return true
end
local function clearCooldown(key)
cooldowns[key] = 0
if persistCooldowns then
setPersistedCooldown(key, nil)
end
end
local function markCooldown(key, duration, persistSec)
cooldowns[key] = currentRound() + (duration or cooldownRounds)
if persistCooldowns then
local ttl = persistSec
if ttl == nil then
ttl = PERSIST_TTL_SEC[key]
end
if type(ttl) == "number" and ttl > 0 then
local targetTs = os.time() + ttl
local prevTs = tonumber(persistedCooldowns[key]) or 0
if targetTs > prevTs then
setPersistedCooldown(key, targetTs)
end
end
end
end
local restoredPersistedSummary = nil
if persistCooldowns then
local nowTs = os.time()
local active = {}
local expired = {}
for k, ts in pairs(persistedCooldowns) do
local n = tonumber(ts)
if n and n > nowTs then
active[k] = n - nowTs
else
expired[#expired + 1] = k
end
end
for i = 1, #expired do
setPersistedCooldown(expired[i], nil)
end
if next(active) ~= nil then
restoredPersistedSummary = active
end
end
local function isWildernessLocked()
local untilTs = tonumber(nav.persistGet(rt, "wilderness_locked_until_ts"))
if type(untilTs) == "number" then
if os.time() < untilTs then
return true
end
nav.persistDelete(rt, "wilderness_locked_until_ts")
tracker.wildernessLocked = false
return false
end
return tracker.wildernessLocked == true
end
local restoredWildernessLock = isWildernessLocked()
local constructionBusyCooldownSec = tonumber(opts.constructionBusyCooldownSec) or 180
local function isConstructionBusyLocked()
local untilTs = tonumber(nav.persistGet(rt, "construction_busy_until_ts"))
if type(untilTs) == "number" then
if os.time() < untilTs then
return true
end
nav.persistDelete(rt, "construction_busy_until_ts")
end
return false
end
local restoredConstructionBusy = false
if constructionBusyCooldownSec > 0 and isConstructionBusyLocked() then
local busyUntil = tonumber(nav.persistGet(rt, "construction_busy_until_ts")) or os.time()
local remSec = math.max(1, busyUntil - os.time())
markCooldown("guide", 75, remSec)
markCooldown("furnace", 75, remSec)
restoredConstructionBusy = true
end
local function markConstructionBusy(r, source)
local targetUntil = constructionBusyCooldownSec > 0 and (os.time() + constructionBusyCooldownSec) or 0
local curUntil = tonumber(nav.persistGet(rt, "construction_busy_until_ts")) or 0
if targetUntil > curUntil then
nav.persistSet(rt, "construction_busy_until_ts", targetUntil)
curUntil = targetUntil
end
local remSec = isConstructionBusyLocked()
and math.max(1, curUntil - os.time())
or constructionBusyCooldownSec
markCooldown("guide", 75, remSec)
markCooldown("furnace", tracker.speedupsExhausted and 75 or 30, math.max(remSec, 240))
if r then
r.trace("construction_busy_cooldown", {
source = source or "unknown",
cooldownSec = remSec,
round = currentRound(),
})
end
end
local exploreDefeatCooldownRounds = tonumber(opts.exploreDefeatCooldownRounds) or 200
local guideDefeatCooldownRounds = tonumber(opts.guideDefeatCooldownRounds) or math.max(guideCooldownRounds, 120)
local exploreDefeatCooldownSec = opts.exploreDefeatCooldownSec ~= nil
and tonumber(opts.exploreDefeatCooldownSec)
or 300
local function isExploreDefeatLocked()
local untilTs = tonumber(nav.persistGet(rt, "explore_defeat_until_ts"))
if type(untilTs) == "number" then
if os.time() < untilTs then
return true
end
nav.persistDelete(rt, "explore_defeat_until_ts")
nav.persistDelete(rt, "post_defeat_hero_checked_ts")
end
return false
end
local function armPostDefeatHeroCheck()
if isEmptyLocked("hero") then
return false
end
local defeatTs = tonumber(nav.persistGet(rt, "explore_defeat_until_ts"))
local checkedTs = tonumber(nav.persistGet(rt, "post_defeat_hero_checked_ts"))
if defeatTs ~= nil and checkedTs == defeatTs then
return false
end
clearCooldown("hero")
tracker.postDefeatHeroCheck = true
return true
end
local restoredDefeatCooldown = false
if exploreDefeatCooldownSec > 0 and isExploreDefeatLocked() then
local defeatUntil = tonumber(nav.persistGet(rt, "explore_defeat_until_ts")) or os.time()
local remSec = math.max(1, defeatUntil - os.time())
markCooldown("explore", exploreDefeatCooldownRounds, remSec)
markCooldown("guide", guideDefeatCooldownRounds, math.max(180, remSec))
armPostDefeatHeroCheck()
restoredDefeatCooldown = true
end
local function clearExploreDefeatCooldown()
nav.persistDelete(rt, "explore_defeat_until_ts")
nav.persistDelete(rt, "post_defeat_hero_checked_ts")
tracker.postDefeatHeroCheck = false
end
local function recordExploreDefeat(r, source)
local targetUntil = exploreDefeatCooldownSec > 0 and (os.time() + exploreDefeatCooldownSec) or 0
local curUntil = tonumber(nav.persistGet(rt, "explore_defeat_until_ts")) or 0
if targetUntil > curUntil then
nav.persistSet(rt, "explore_defeat_until_ts", targetUntil)
curUntil = targetUntil
end
local remSec = isExploreDefeatLocked()
and math.max(1, curUntil - os.time())
or exploreDefeatCooldownSec
markCooldown("explore", exploreDefeatCooldownRounds, remSec)
markCooldown("guide", guideDefeatCooldownRounds, math.max(180, remSec))
armPostDefeatHeroCheck()
summary.exploreDefeats = (summary.exploreDefeats or 0) + 1
tracker.exploreDefeated = false
tracker.inExploreCombat = false
r.trace("explore_defeat_cooldown", {
source = source or "unknown",
cooldownRounds = exploreDefeatCooldownRounds,
guideCooldownRounds = guideDefeatCooldownRounds,
cooldownSec = remSec,
defeats = summary.exploreDefeats,
round = currentRound(),
})
end
local function markEmptyBackoff(key, baseRounds, baseSec, customSchedule)
local streak = (tonumber(emptyStreak[key]) or 0) + 1
setEmptyStreak(key, streak)
local sched = customSchedule or EMPTY_BACKOFF_SCHEDULE[key]
local sec = tonumber(baseSec) or 300
if sched and #sched > 0 then
sec = sched[math.min(streak, #sched)]
elseif streak >= 3 then
sec = math.min(1800, sec * 4)
elseif streak == 2 then
sec = math.min(1800, sec * 2)
end
local rounds = math.max(tonumber(baseRounds) or 120, math.floor(sec / 2))
markCooldown(key, rounds, sec)
local nextEmptyTs = os.time() + sec
setEmptyUntil(key, nextEmptyTs)
if key == "intel" then
nav.persistSet(rt, "intel_empty_until_ts", nextEmptyTs)
tracker.intelEmptyUntilTs = nextEmptyTs
end
return sec, streak
end
local sVipEnter = modDaily.registerVipFlow(rt, tracker, anchors, {
prefix = "loop_vip",
nextState = hubState,
summary = summary,
onEmptyVisit = function(r, reason)
local sec, streak = markEmptyBackoff("vip", 180, 360)
r.trace("vip_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
end,
})
local sMailEnter = modDaily.registerMailFlow(rt, tracker, anchors, {
prefix = "loop_mail",
onEmptyVisit = function(r, reason)
local sec, streak = markEmptyBackoff("mail", 150, 300)
r.trace("mail_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
end,
nextState = hubState,
summary = summary,
})
local sCheckinEnter = modDaily.registerCheckinFlow(rt, tracker, anchors, {
prefix = "loop_checkin",
nextState = hubState,
summary = summary,
})
local sAllianceEnter = modAlliance.registerAllianceFlow(rt, tracker, anchors, {
prefix = "loop_alliance",
autoJoinOpen = opts.autoJoinAlliance ~= false,
onEmptyVisit = function(r, reason)
local sec, streak = markEmptyBackoff("alliance", 180, 360)
r.trace("alliance_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
end,
nextState = hubState,
summary = summary,
})
local sEventsEnter = modDaily.registerEventsFlow(rt, tracker, anchors, {
prefix = "loop_events",
onEmptyVisit = function(r, reason)
local sec, streak = markEmptyBackoff("events", 1350, 2700)
r.trace("events_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
end,
onClaimed = function(r, claimedCount)
clearEmptyLock("events", true)
r.trace("events_claimed_backoff_reset", { claimed = claimedCount or 0 })
end,
nextState = hubState,
summary = summary,
})
local sHarvestFeastEnter = modDaily.registerHarvestFeastFlow(rt, tracker, anchors, {
prefix = "loop_harvest_feast",
nextState = hubState,
summary = summary,
})
local sRedPacketEnter = modDaily.registerRedPacketFlow(rt, tracker, anchors, {
prefix = "loop_red_packet",
nextState = hubState,
summary = summary,
})
local sIntelEnter = modIntel.registerFlow(rt, tracker, anchors, {
prefix = "loop_intel",
maxTasks = tonumber(opts.maxIntelTasks) or 6,
onEmptyVisit = function(r, reason)
local sec, streak = markEmptyBackoff("intel", 750, 1500)
r.trace("intel_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
local handoffTs = tonumber(nav.persistGet(r, "guide_intel_handoff_ts"))
if type(handoffTs) == "number" and (os.time() - handoffTs) <= 90 then
nav.persistDelete(r, "guide_intel_handoff_ts")
local gSec, gStreak = markEmptyBackoff("guide", 150, 300)
r.trace("guide_intel_empty_backoff", { reason = "intel_empty_after_handoff", cooldownSec = gSec, streak = gStreak })
end
end,
nextState = hubState,
summary = summary,
})
local sMissionsEnter = modDaily.registerMissionsFlow(rt, tracker, anchors, {
prefix = "loop_missions",
maxMissionClaims = tonumber(opts.maxMissionClaims) or 10,
onEmptyVisit = function(r, reason)
local sec, streak = markEmptyBackoff("missions", 150, 300)
r.trace("missions_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
end,
nextState = hubState,
summary = summary,
})
local sHeroEnter = modHero.registerFlow(rt, tracker, anchors, {
prefix = "loop_hero",
recruitOnly = false,
maxFreeRecruits = tonumber(opts.maxFreeRecruits) or 3,
heroRecruitCooldownRounds = tonumber(opts.heroRecruitCooldownRounds) or 15,
isRecruitCooling = function()
return not isReady("hero_recruit")
end,
onRecruitEmpty = function()
markCooldown("hero_recruit", tonumber(opts.heroRecruitCooldownRounds) or 15)
end,
onEmptyVisit = function(r, reason)
local sec, streak = markEmptyBackoff("hero", 600, 1200, { 900, 1800, 3600 })
tracker.postDefeatHeroCheck = false
local defeatTs = tonumber(nav.persistGet(r, "explore_defeat_until_ts"))
if type(defeatTs) == "number" then
nav.persistSet(r, "post_defeat_hero_checked_ts", defeatTs)
end
r.trace("hero_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
end,
nextState = hubState,
summary = summary,
})
local sHeroEquipEnter = modHeroEquip.registerHeroEquipFlow(rt, tracker, anchors, {
prefix = "loop_hero_equip",
onDone = function(r, reason)
markCooldown("hero_equip", 1800, 14400)
setEmptyUntil("hero_equip", os.time() + 14400)
r.trace("hero_equip_cooldown_set", { reason = reason, cooldownSec = 14400 })
end,
nextState = hubState,
summary = summary,
})
local sRankedEventsEnter = modRankedEvents.registerRankedEventsFlow(rt, tracker, anchors, {
prefix = "loop_ranked_events",
onDone = function(r, reason)
markCooldown("ranked_events", 1200, 10800)
setEmptyUntil("ranked_events", os.time() + 10800)
r.trace("ranked_events_cooldown_set", { reason = reason, cooldownSec = 10800 })
end,
nextState = hubState,
summary = summary,
})
local sAutoRallyEnter = modAutoRally.registerAutoRallyFlow(rt, tracker, anchors, {
prefix = "loop_auto_rally",
onDone = function(r, reason)
markCooldown("auto_rally", 2400, 27000)
setEmptyUntil("auto_rally", os.time() + 27000)
r.trace("auto_rally_cooldown_set", { reason = reason, cooldownSec = 27000 })
end,
nextState = hubState,
summary = summary,
})
local sBankEmbassyEnter = modBankEmbassy.registerBankEmbassyFlow(rt, tracker, anchors, {
prefix = "loop_bank_embassy",
onDone = function(r, reason)
markCooldown("bank_embassy", 1800, 14400)
setEmptyUntil("bank_embassy", os.time() + 14400)
r.trace("bank_embassy_cooldown_set", { reason = reason, cooldownSec = 14400 })
end,
nextState = hubState,
summary = summary,
})
local sPlayerEnter = modPlayer.registerPlayerFlow(rt, tracker, anchors, {
prefix = "loop_player",
onDone = function(r, reason)
markCooldown("player", 2400, 21600)
setEmptyUntil("player", os.time() + 21600)
r.trace("player_cooldown_set", { reason = reason, cooldownSec = 21600 })
end,
nextState = hubState,
summary = summary,
})
local sTrapJoyEnter = modTrapJoy.registerTrapJoyFlow(rt, tracker, anchors, {
prefix = "loop_trap_joy",
onDone = function(r, reason)
markCooldown("trap_joy", 1200, 10800)
setEmptyUntil("trap_joy", os.time() + 10800)
r.trace("trap_joy_cooldown_set", { reason = reason, cooldownSec = 10800 })
end,
nextState = hubState,
summary = summary,
})
local sMercDuelEnter = modMercDuel.registerMercDuelFlow(rt, tracker, anchors, {
prefix = "loop_merc_duel",
onDone = function(r, reason)
markCooldown("merc_duel", 1200, 10800)
setEmptyUntil("merc_duel", os.time() + 10800)
r.trace("merc_duel_cooldown_set", { reason = reason, cooldownSec = 10800 })
end,
nextState = hubState,
summary = summary,
})
local sAccelOpsEnter = modAccelOps.registerAccelOpsFlow(rt, tracker, anchors, {
prefix = "loop_accel_ops",
maxSpeedupsPerVisit = tonumber(opts.maxAccelOpsSpeedups) or 6,
onDone = function(r, reason, uses)
local cdSec = ((tonumber(uses) or 0) > 0) and 1800 or 3600
local cdRounds = ((tonumber(uses) or 0) > 0) and 900 or 1800
markCooldown("accel_ops", cdRounds, cdSec)
setEmptyUntil("accel_ops", os.time() + cdSec)
r.trace("accel_ops_cooldown_set", { reason = reason, uses = uses or 0, cooldownSec = cdSec })
end,
nextState = hubState,
summary = summary,
})
local sFavoritesEnter = modFavorites.registerFavoritesFlow(rt, tracker, anchors, {
prefix = "loop_favorites",
onDone = function(r, reason, jumps)
markCooldown("favorites", 1800, 14400)
setEmptyUntil("favorites", os.time() + 14400)
r.trace("favorites_cooldown_set", { reason = reason, jumps = jumps or 0, cooldownSec = 14400 })
end,
nextState = hubState,
summary = summary,
})
local sMacroPlanEnter = modMacroPlan.registerMacroPlanFlow(rt, tracker, anchors, {
prefix = "loop_macro_plan",
probeCooldownSec = tonumber(opts.macroPlanCooldownSec) or 2700,
onDone = function(r, reason, synced, cdSec)
local ttl = tonumber(cdSec) or 2700
local cdRounds = math.max(900, math.floor(ttl / 2))
markCooldown("macro_plan", cdRounds, ttl)
setEmptyUntil("macro_plan", os.time() + ttl)
summary.macroPlanPolicy = modMacroPlan.getPolicySnapshot(r)
r.trace("macro_plan_cooldown_set", { reason = reason, synced = synced or 0, cooldownSec = ttl })
end,
nextState = hubState,
summary = summary,
})
local sTrialsEnter = modTrials.registerTrialsFlow(rt, tracker, anchors, {
prefix = "loop_trials",
onDone = function(r, reason, actions)
markCooldown("trials", 1800, 14400)
setEmptyUntil("trials", os.time() + 14400)
r.trace("trials_cooldown_set", { reason = reason, actions = actions or 0, cooldownSec = 14400 })
end,
nextState = hubState,
summary = summary,
})
local sExpEnter, sExpCombat = modExplore.registerFlow(rt, tracker, anchors, {
prefix = "loop_exp",
chestOnly = false,
maxBattles = tonumber(opts.maxExploreBattles) or 1,
onDefeat = function(r)
recordExploreDefeat(r, "exploration_flow")
end,
onVictory = function()
clearExploreDefeatCooldown()
clearEmptyLock("explore", true)
end,
onBlocked = function(r, reason)
if reason == "hub_wait_timeout" then
local sec, streak = markEmptyBackoff("explore", 150, 300)
r.trace("explore_blocked_cooldown", {
reason = reason,
cooldownRounds = math.max(150, math.floor(sec / 2)),
cooldownSec = sec,
streak = streak,
round = currentRound(),
})
return
end
markCooldown("explore", exploreDefeatCooldownRounds, 240)
r.trace("explore_blocked_cooldown", {
reason = reason or "blocked",
cooldownRounds = exploreDefeatCooldownRounds,
cooldownSec = 240,
round = currentRound(),
})
end,
nextState = hubState,
summary = summary,
})
modExplore.register(rt, tracker, anchors, {
stateName = "exploration_battle",
returnState = "follow_guide",
defeatReturnState = hubState,
onDefeat = function(r)
recordExploreDefeat(r, "guide_explore_hook")
end,
onVictory = function()
clearExploreDefeatCooldown()
end,
})
local sBarracksAct = modCityOps.registerBarracksFlow(rt, tracker, anchors, {
prefix = "loop_barracks",
nextState = hubState,
summary = summary,
})
local sBagAct = modCityOps.registerBagFlow(rt, tracker, anchors, {
prefix = "loop_bag",
onEmptyVisit = function(r, reason)
local sec, streak = markEmptyBackoff("bag", 150, 300)
r.trace("bag_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
end,
nextState = hubState,
summary = summary,
})
local sSurvivorsEnter = modCityOps.registerSurvivorsFlow(rt, tracker, anchors, {
prefix = "loop_survivors",
onEmptyVisit = function(r, reason)
local sec, streak = markEmptyBackoff("survivors", 150, 300)
r.trace("survivors_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
end,
onNoVacancy = function(r, reason)
markCooldown("survivors", 300, 900)
r.trace("survivors_no_vacancy_cooldown", { reason = reason or "survivors_no_vacancy", cooldownSec = 900 })
end,
onArrivalAccepted = function()
clearEmptyLock("survivors", true)
clearCooldown("survivors")
markCooldown("survivors_arrive", 60, 180)
end,
nextState = hubState,
summary = summary,
})
local sQuickTroopsEnter = modCityOps.registerQuickTroopsFlow(rt, tracker, anchors, {
prefix = "loop_quick_troops",
onEmptyVisit = function(r, reason)
local sec, streak = markEmptyBackoff("troops", 120, 300)
r.trace("troops_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
end,
onResourceShortage = function(r, reason)
local sec, streak = markEmptyBackoff("troops", 120, 300)
r.trace("troops_resource_shortage_cooldown", { reason = reason or "resource_shortage", cooldownSec = sec, streak = streak })
if allowGather and not isWildernessLocked() and not isMarchQueueFullLocked() then
clearEmptyLock("gather", true)
clearCooldown("gather")
r.trace("shortage_wake_gather", {
source = "troops_resource_shortage",
resource = tracker.lastShortageResource or nav.persistGet(r, "last_shortage_resource") or "rotation",
})
end
end,
nextState = hubState,
summary = summary,
})
local sHospitalEnter, sHospitalAct = modHospital.registerHospitalFlow(rt, tracker, anchors, {
prefix = "loop_hospital",
onEmptyVisit = function(r, reason)
local sec, streak = markEmptyBackoff("hospital", 180, 600)
r.trace("hospital_empty_visit_backoff", { reason = reason or "no_wounded", cooldownSec = sec, streak = streak })
end,
onResourceShortage = function(r, reason)
local sec, streak = markEmptyBackoff("hospital", 180, 600)
r.trace("hospital_resource_shortage_cooldown", { reason = reason or "resource_shortage", cooldownSec = sec, streak = streak })
if allowGather and not isWildernessLocked() and not isMarchQueueFullLocked() then
clearEmptyLock("gather", true)
clearCooldown("gather")
r.trace("shortage_wake_gather", {
source = "hospital_resource_shortage",
resource = tracker.lastShortageResource or nav.persistGet(r, "last_shortage_resource") or "rotation",
})
end
end,
nextState = hubState,
summary = summary,
})
local sArenaEnter, sArenaHub = modArena.registerArenaFlow(rt, tracker, anchors, {
prefix = "loop_arena",
maxBattles = tonumber(opts.maxArenaBattles) or 2,
onDailyDone = function(r, reason)
markCooldown("arena", 3600, 21600)
setEmptyUntil("arena", os.time() + 21600)
r.trace("arena_daily_done_cooldown", { reason = reason or "daily_done", cooldownSec = 21600 })
end,
onLocked = function(r, reason)
markCooldown("arena", 3600, 21600)
setEmptyUntil("arena", os.time() + 21600)
r.trace("arena_locked_cooldown", { reason = reason or "arena_locked", cooldownSec = 21600 })
end,
onEmptyVisit = function(r, reason)
local sec, streak = markEmptyBackoff("arena", 1800, 3600)
r.trace("arena_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
end,
nextState = hubState,
summary = summary,
})
local sStoreEnter = modStore.registerStoreFlow(rt, tracker, anchors, {
prefix = "loop_store",
maxStoreTrades = tonumber(opts.maxStoreTrades) or 6,
maxStoreFreeRefreshes = tonumber(opts.maxStoreFreeRefreshes) or 2,
onDone = function(r, reason)
markCooldown("store", 1800, 14400)
setEmptyUntil("store", os.time() + 14400)
r.trace("store_cooldown_set", { reason = reason, cooldownSec = 14400 })
end,
nextState = hubState,
summary = summary,
})
local sWorldGatherEnter = modGather.registerWorldGatherFlow(rt, tracker, anchors, {
prefix = "loop_gather",
onEmptyVisit = function(r, reason)
local sec, streak = markEmptyBackoff("gather", 120, 300)
r.trace("gather_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
end,
onQueueFull = function(r, sec, reason)
local cdSec = tonumber(sec) or 180
markCooldown("gather", math.max(90, math.floor(cdSec / 2)), cdSec)
r.trace("gather_march_queue_full_cooldown", { reason = reason or "queue_full", cooldownSec = cdSec })
end,
nextState = hubState,
summary = summary,
})
local sChiefOrdersEnter = modCityOps.registerChiefOrderFlow(rt, tracker, anchors, {
prefix = "loop_chief_orders",
nextState = hubState,
summary = summary,
maxEnacts = 4,
onEmptyVisit = function(r, reason)
local sec, streak = markEmptyBackoff("chief_orders", 1800, 3600)
r.trace("chief_orders_empty_visit_backoff", { reason = reason or "empty", cooldownSec = sec, streak = streak })
end,
isConstructionBusy = function()
return tracker.furnaceBusyWaitingSpeedup == true or not isReady("furnace")
end,
})
local sResearchEnter = modResearch.registerFlow(rt, tracker, anchors, {
prefix = "loop_research",
nextState = hubState,
summary = summary,
onNoEligibleTech = function(r, info)
local reason = (type(info) == "table" and info.reason) or "no_eligible_tech"
local sec, streak = markEmptyBackoff("research", 150, 600)
if reason == "prereq_locked_builder_busy" then
tracker.researchPrereqLocked = true
end
if r then
r.trace("research_empty_visit_backoff", {
reason = reason,
cooldownSec = sec,
streak = streak,
prereqLocked = type(info) == "table" and info.prereqLocked or 0,
tried = type(info) == "table" and info.tried or 0,
builder1Busy = type(info) == "table" and info.builder1Busy == true or false,
})
end
end,
onAcademyPrereqJump = function()
tracker.cameraCenteredOnBuilding = true
tracker.researchPrereqLocked = false
nav.persistDelete(rt, "research_prereq_locked_until_ts")
clearEmptyLock("research", true)
clearCooldown("furnace")
markCooldown("research", 15, 60)
end,
})
local sFurnaceClimb = modCityOps.registerFurnaceClimbFlow(rt, tracker, anchors, {
prefix = "loop_furnace",
nextState = hubState,
summary = summary,
maxSteps = furnaceClimbSteps,
tapCenterOnOpen = not allowGuide,
onBusy = function()
markCooldown("furnace", tracker.speedupsExhausted and 75 or 30, 240)
end,
onDone = function(r, reason)
tracker.furnaceUpgradeSheetNoAction = false
if reason == "furnace_climb_speedup_empty_yield" or reason == "quick_queue_tab_timeout" then
local fSec, fStreak = markEmptyBackoff("furnace", 150, 300, { 300, 600, 1200 })
r.trace("furnace_empty_visit_backoff", { reason = reason, cooldownSec = fSec, streak = fStreak })
return
end
if reason == "furnace_not_centered_yield"
or reason == "non_build_screen_yield"
or reason == "furnace_upgrade_sheet_no_action" then
local sec, streak = markEmptyBackoff("furnace", 120, 300)
r.trace("furnace_empty_visit_backoff", { reason = reason, cooldownSec = sec, streak = streak })
elseif reason == "resources_exhausted" then
if allowBag and isReady("bag_refill") and not isEmptyLocked("bag") then
markCooldown("furnace", 35, 90)
r.trace("furnace_resource_shortage_cooldown", { mode = "await_bag_refill", cooldownSec = 90 })
else
tracker.needResourceRefill = false
local sec, streak = markEmptyBackoff("furnace", 120, 300)
r.trace("furnace_resource_shortage_cooldown", { mode = "bag_exhausted_backoff", cooldownSec = sec, streak = streak })
if allowGather and not isWildernessLocked() and not isMarchQueueFullLocked() then
clearEmptyLock("gather", true)
clearCooldown("gather")
r.trace("shortage_wake_gather", {
source = "furnace_resources_exhausted",
resource = tracker.lastShortageResource or nav.persistGet(r, "last_shortage_resource") or "rotation",
})
end
end
else
markCooldown("furnace", 25, 180)
end
end,
})
modGuide.register(rt, tracker, anchors, {
exploreState = "exploration_battle",
returnState = hubState,
budgetRounds = guideBudgetRounds,
summary = summary,
onConstructionBusy = function(r)
markConstructionBusy(r, "guide_construction_busy")
end,
onYield = function(r, reason)
if reason == "explore_defeat_cooldown" or reason == "explore_defeat_yield" then
if not isExploreDefeatLocked() and exploreDefeatCooldownSec > 0 then
nav.persistSet(r, "explore_defeat_until_ts", os.time() + exploreDefeatCooldownSec)
end
local defeatUntil = tonumber(nav.persistGet(r, "explore_defeat_until_ts")) or os.time()
local remSec = isExploreDefeatLocked()
and math.max(180, defeatUntil - os.time())
or exploreDefeatCooldownSec
markCooldown("explore", exploreDefeatCooldownRounds, remSec)
markCooldown("guide", guideDefeatCooldownRounds, remSec)
armPostDefeatHeroCheck()
return
end
if reason == "troop_training_busy" then
markCooldown("troops", 45, 180)
markCooldown("guide", 15, 60)
r.trace("guide_troop_training_busy_cooldown", {})
return
end
if reason == "march_queue_full" then
nav.persistSet(r, "march_queue_full_until_ts", os.time() + 120)
markCooldown("guide", 45, 120)
markCooldown("gather", 45, 120)
markCooldown("intel", 45, 120)
r.trace("march_queue_full_cooldown", { cooldownSec = 120 })
return
end
if reason == "intel_handoff" then
local intelEmptySaved = tonumber(nav.persistGet(r, "intel_empty_until_ts"))
local intelEmptyLocked = isEmptyLocked("intel")
or (type(intelEmptySaved) == "number" and os.time() < intelEmptySaved)
if intelEmptyLocked then
local gSec, gStreak = markEmptyBackoff("guide", 150, 300)
r.trace("guide_intel_waiting_refresh_cooldown", { source = "handoff_blocked_empty", cooldownSec = gSec, streak = gStreak })
return
end
nav.persistSet(r, "guide_intel_handoff_ts", os.time())
markCooldown("guide", 25, 75)
if allowIntel and not isWildernessLocked() then
clearCooldown("intel")
end
r.trace("guide_intel_handoff_dispatch", { allowIntel = allowIntel, wildernessLocked = isWildernessLocked() })
return
end
if reason == "intel_waiting_refresh" then
local gSec, gStreak = markEmptyBackoff("guide", 150, 300)
r.trace("guide_intel_waiting_refresh_cooldown", { cooldownSec = gSec, streak = gStreak })
return
end
if reason == "missions_modal_handoff" then
clearCooldown("missions")
r.trace("guide_missions_modal_handoff", {})
return
end
if reason == "research_screen_handoff" then
local prereqUntil = tonumber(nav.persistGet(r, "research_prereq_locked_until_ts"))
local prereqLocked = type(prereqUntil) == "number"
and os.time() < prereqUntil
local researchReady = isReady("research")
local gSec, gStreak = markEmptyBackoff("guide", 150, 300, { 300, 600, 1200 })
if allowResearch and not prereqLocked then
clearEmptyLock("research", true)
clearCooldown("research")
end
r.trace("guide_research_screen_handoff", {
allowResearch = allowResearch,
prereqLocked = prereqLocked,
researchReady = researchReady,
backoffSec = gSec,
streak = gStreak,
})
r.trace("guide_empty_visit_backoff", {
reason = "research_screen_handoff",
cooldownSec = gSec,
streak = gStreak,
})
return
end
if reason == "upgrade_modal_no_action_yield" or reason == "guide_recovery_bounce_yield"
or reason == "world_returned_city" or reason == "no_action_yield" then
local gSec, gStreak = markEmptyBackoff("guide", 150, 300, { 300, 600, 1200 })
r.trace("guide_empty_visit_backoff", { reason = reason, cooldownSec = gSec, streak = gStreak })
return
end
if reason == "construction_background_yield" or reason == "builder_queue_full"
or reason == "header_upgrade_busy_yield" or reason == "construction_busy_speedup_modal" then
markConstructionBusy(r, reason)
return
end
if reason == "resource_shortage_refill" then
if allowBag and isReady("bag_refill") and not isEmptyLocked("bag") then
tracker.needResourceRefill = true
markCooldown("guide", 35, 90)
markCooldown("furnace", 35, 90)
r.trace("guide_resource_shortage_cooldown", { mode = "await_bag_refill", cooldownSec = 90 })
else
tracker.needResourceRefill = false
local gSec, gStreak = markEmptyBackoff("guide", 150, 300, { 300, 600, 1200 })
markCooldown("furnace", 90, math.min(gSec, 300))
r.trace("guide_resource_shortage_cooldown", { mode = "bag_exhausted_backoff", cooldownSec = gSec, streak = gStreak })
if allowGather and not isWildernessLocked() and not isMarchQueueFullLocked() then
clearEmptyLock("gather", true)
clearCooldown("gather")
r.trace("shortage_wake_gather", {
source = "guide_resource_shortage",
resource = tracker.lastShortageResource or nav.persistGet(r, "last_shortage_resource") or "rotation",
})
end
end
return
end
local hasQQ = nav.hasQuickQueueTab(r, anchors)
local cd = hasQQ and math.max(guideCooldownRounds, 55) or guideCooldownRounds
local persistSec = (hasQQ or reason == "world_search_blocked") and 180 or 0
if reason == "recruit_no_free_key" then
cd = math.max(cd, 45)
persistSec = math.max(persistSec, 120)
markCooldown("hero_recruit", 30, 120)
elseif reason == "furniture_drawer_blocked" then
cd = math.max(cd, 35)
persistSec = math.max(persistSec, 90)
end
markCooldown("guide", cd, persistSec)
end,
})
local function dispatchTo(r, key, targetState, countKey, customCooldown, customPersistSec)
subscreenMisses = 0
subscreenEscapeCycles = 0
unknownScreenSettleTicks = 0
unknownFinalBackSent = false
standbyTicks = 0
tracker.resetStreak()
tracker.noActionRounds = 0
if type(r.resetStagnation) == "function" then
r.resetStagnation()
end
if customCooldown ~= false then
markCooldown(countKey or key, customCooldown, customPersistSec)
end
if countKey and summary.dispatched[countKey] ~= nil then
summary.dispatched[countKey] = summary.dispatched[countKey] + 1
end
r.trace("autoloop_dispatch", { module = key, group = countKey or key, target = targetState, round = currentRound() })
return targetState
end
rt.state(hubState, function(r)
if restoredPersistedSummary then
local restored = restoredPersistedSummary
restoredPersistedSummary = nil
r.trace("autoloop_cooldowns_restored", restored)
end
if restoredWildernessLock then
restoredWildernessLock = false
local wUntil = tonumber(nav.persistGet(r, "wilderness_locked_until_ts"))
local remSec = type(wUntil) == "number"
and math.max(0, wUntil - os.time())
or 0
r.trace("wilderness_locked_restored", { remainingSec = remSec })
end
if restoredDefeatCooldown then
restoredDefeatCooldown = false
local dUntil = tonumber(nav.persistGet(r, "explore_defeat_until_ts"))
local remSec = type(dUntil) == "number"
and math.max(0, dUntil - os.time())
or 0
r.trace("explore_defeat_cooldown_restored", {
remainingSec = remSec,
cooldownRounds = exploreDefeatCooldownRounds,
guideCooldownRounds = guideDefeatCooldownRounds,
postDefeatHeroCheck = tracker.postDefeatHeroCheck == true,
})
end
if restoredConstructionBusy then
restoredConstructionBusy = false
local cUntil = tonumber(nav.persistGet(r, "construction_busy_until_ts"))
local remSec = type(cUntil) == "number"
and math.max(0, cUntil - os.time())
or 0
r.trace("construction_busy_restored", { remainingSec = remSec })
end
if tracker.exploreDefeated then
recordExploreDefeat(r, "global_interrupt")
end
local curIntelYield = (summary.intelClaimed or 0) + (summary.intelDispatched or 0)
if curIntelYield > (tracker._prevIntelYield or 0) then
tracker._prevIntelYield = curIntelYield
clearEmptyLock("intel", true)
clearEmptyLock("guide", true)
nav.persistDelete(r, "intel_empty_until_ts")
tracker.intelEmptyUntilTs = nil
end
if summary.vipClaimed and not tracker._prevVipClaimed then
tracker._prevVipClaimed = true
clearEmptyLock("vip", true)
end
local curAllianceYield = (summary.allianceChestsClaimed or 0) + (summary.allianceShopBought or 0)
+ (summary.allianceTechDonated or 0) + ((summary.allianceStatus == "helped" or summary.allianceStatus == "joined") and 1 or 0)
if curAllianceYield > (tracker._prevAllianceYield or 0) then
tracker._prevAllianceYield = curAllianceYield
clearEmptyLock("alliance", true)
end
local curFurnaceYield = (summary.cityUpgradesStarted or 0) + (summary.speedupsUsed or 0)
if curFurnaceYield > (tracker._prevFurnaceYield or 0) then
tracker._prevFurnaceYield = curFurnaceYield
clearEmptyLock("furnace", true)
clearEmptyLock("guide", true)
end
local curCityUpgrades = summary.cityUpgradesStarted or 0
if curCityUpgrades > (tracker._prevCityUpgradesStarted or 0) then
tracker._prevCityUpgradesStarted = curCityUpgrades
clearEmptyLock("research", true)
tracker.researchPrereqLocked = false
nav.persistDelete(r, "research_prereq_locked_until_ts")
end
local curResearchYield = summary.researchStarted or 0
if curResearchYield > (tracker._prevResearchYield or 0) then
tracker._prevResearchYield = curResearchYield
clearEmptyLock("research", true)
tracker.researchPrereqLocked = false
nav.persistDelete(r, "research_prereq_locked_until_ts")
end
local curGatherYield = summary.gatherDispatched or 0
if curGatherYield > (tracker._prevGatherYield or 0) then
tracker._prevGatherYield = curGatherYield
clearEmptyLock("gather", true)
end
local curTroopsYield = summary.troopsTrained or 0
if curTroopsYield > (tracker._prevTroopsYield or 0) then
tracker._prevTroopsYield = curTroopsYield
clearEmptyLock("troops", true)
end
local curBagYield = summary.bagItemsUsed or 0
if curBagYield > (tracker._prevBagYield or 0) then
tracker._prevBagYield = curBagYield
clearEmptyLock("bag", true)
end
if tracker.needResourceRefill and isReady("bag_refill") then
clearEmptyLock("bag", false)
end
if tracker.resourcesRefilled then
tracker.getMoreExhausted = false
clearEmptyLock("guide", true)
clearEmptyLock("furnace", true)
end
local curMissionsYield = summary.missionsClaimed or 0
if curMissionsYield > (tracker._prevMissionsYield or 0) then
tracker._prevMissionsYield = curMissionsYield
clearEmptyLock("missions", true)
end
local curExploreYield = (summary.exploreBattlesWon or 0) + (summary.exploreChestClaimed and 1 or 0)
if curExploreYield > (tracker._prevExploreYield or 0) then
tracker._prevExploreYield = curExploreYield
clearEmptyLock("explore", true)
end
local curGuideProgress = (summary.missionsClaimed or 0)
if curGuideProgress > (tracker._prevGuideProgress or 0) then
tracker._prevGuideProgress = curGuideProgress
if not isEmptyLocked("intel") then
clearEmptyLock("guide", true)
end
end
if tracker.newSpeedupsHarvested and not isEmptyLocked("intel") then
clearEmptyLock("guide", true)
end
local curHeroYield = (summary.heroFreeRecruited or 0) + (summary.heroLevelUps or 0)
+ (summary.heroStarUps or 0) + (summary.heroSkillUps or 0)
if curHeroYield > (tracker._prevHeroYield or 0) then
tracker._prevHeroYield = curHeroYield
clearEmptyLock("hero", true)
end
local curChiefOrdersYield = summary.chiefOrdersEnacted or 0
if curChiefOrdersYield > (tracker._prevChiefOrdersYield or 0) then
tracker._prevChiefOrdersYield = curChiefOrdersYield
clearEmptyLock("chief_orders", true)
end
if ((summary.heroLevelUps or 0) > 0
or (summary.heroStarUps or 0) > 0
or (summary.heroSkillUps or 0) > 0
or tracker.heroShardUnlocked == true) then
if tracker.heroShardUnlocked then
tracker.heroShardUnlocked = false
clearEmptyLock("hero", true)
end
if type(tonumber(nav.persistGet(r, "explore_defeat_until_ts"))) == "number" then
clearExploreDefeatCooldown()
r.trace("explore_defeat_cooldown_cleared", { reason = "hero_upgraded" })
end
end
if maxCycles > 0 and cycleCount >= maxCycles then
summary.cycles = cycleCount
r.trace("autoloop_summary", summary)
r.succeed("autoloop_cycle_complete")
end
local exploreDefeatLocked = isExploreDefeatLocked()
local marchQueueFullLocked = isMarchQueueFullLocked()
local inCity = nav.isInCity(r, anchors)
local cityHudVisible = inCity
or (anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
or false
local onExploreDefeat = (anchors.explore_battle_defeat_banner
and r.exists("explore_battle_defeat_banner", { quiet = true }))
or (anchors.explore_battle_defeat_return_city
and r.exists("explore_battle_defeat_return_city", { quiet = true }))
local onRegularEventsQuick = not cityHudVisible
and sharedEventClaim.isEventHubScreen(r, anchors)
local onArenaScreenQuick = not cityHudVisible and nav.isArenaScreen(r, anchors)
if onArenaScreenQuick then
tracker.inArenaFlow = true
elseif not cityHudVisible and tracker.inArenaFlow
and ((anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))) then
tracker.inArenaFlow = false
tracker.arenaQuickDeployed = false
tracker.arenaDefenseSaveTapped = false
end
local inArenaTutorial = onArenaScreenQuick or tracker.inArenaFlow == true
local onExploreUiQuick = not cityHudVisible and not inArenaTutorial and (
modExplore.isInLiveCombat(r, anchors)
or (anchors.explore_hub_header and r.exists("explore_hub_header", { quiet = true }))
or (anchors.explore_hub_header_720p and r.exists("explore_hub_header_720p", { quiet = true }))
or (anchors.btn_explore_battle and r.exists("btn_explore_battle", { quiet = true }))
or (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
)
local hasTopBackArrow = anchors.btn_top_left_back_arrow
and r.exists("btn_top_left_back_arrow", { quiet = true })
local hasTutorialHand = not onExploreDefeat and not onRegularEventsQuick and not (exploreDefeatLocked and onExploreUiQuick)
and ((anchors.tutorial_hand_dl and r.exists("tutorial_hand_dl", { quiet = true }))
or (anchors.tutorial_hand_dr and r.exists("tutorial_hand_dr", { quiet = true }))
or (anchors.tutorial_hand_down and r.exists("tutorial_hand_down", { quiet = true }))
or (anchors.tutorial_hand_ul and r.exists("tutorial_hand_ul", { quiet = true })))
if hasTutorialHand then
if allowGuide and not exploreDefeatLocked and isReady("guide") and not inArenaTutorial then
return dispatchTo(r, "guide_tutorial_hand", "follow_guide", "guide", false)
elseif not allowGuide and allowFurnaceClimb and isReady("furnace") and not inArenaTutorial then
return dispatchTo(r, "furnace_tutorial_hand", sFurnaceClimb, "furnace", false)
elseif not cityHudVisible then
local maxHandUnblock = inArenaTutorial and 4 or 2
if ((tracker.subscreenHandUnblockTries or 0) < maxHandUnblock)
and (inArenaTutorial or (not hasTopBackArrow) or ((tracker.subscreenBackArrowTries or 0) >= 1))
and nav.tryTapSubscreenTutorialHand(r, tracker, anchors, { allowBottomRight = inArenaTutorial }) then
tracker.subscreenHandUnblockTries = (tracker.subscreenHandUnblockTries or 0) + 1
tracker.subscreenBackArrowTries = 0
return
end
end
end
local inLiveExploreCombat = not cityHudVisible and not tracker.inArenaFlow
and modExplore.isInLiveCombat(r, anchors)
local onExploreVictoryModal = not cityHudVisible and not tracker.inArenaFlow and not inLiveExploreCombat
and ((anchors.btn_explore_return_city and r.exists("btn_explore_return_city", { quiet = true }))
or (anchors.btn_explore_next_stage and r.exists("btn_explore_next_stage", { quiet = true })))
if inLiveExploreCombat or onExploreVictoryModal then
tracker.inExploreCombat = true
return dispatchTo(r, onExploreVictoryModal and "explore_victory_resume" or "explore_live_combat_resume", sExpCombat, "explore", false)
end
if not cityHudVisible and allowChiefOrders and isReady("chief_orders")
and ((anchors.chief_orders_screen_marker and r.exists("chief_orders_screen_marker", { quiet = true }))
or (hasTopBackArrow
and ((anchors.chief_order_rush_build_detail and r.exists("chief_order_rush_build_detail", { quiet = true }))
or (anchors.chief_order_instant_prod_detail and r.exists("chief_order_instant_prod_detail", { quiet = true }))
or (anchors.chief_order_festivities_detail and r.exists("chief_order_festivities_detail", { quiet = true }))
or (anchors.chief_order_efficient_work_detail and r.exists("chief_order_efficient_work_detail", { quiet = true }))))) then
return dispatchTo(r, "chief_orders_resume", sChiefOrdersEnter, "chief_orders", 360)
end
local onVipScreen = not cityHudVisible and nav.isVipScreen(r, anchors)
local onBagScreen = not cityHudVisible and nav.isBagScreen(r, anchors)
local inBuildingDrawer = not cityHudVisible
and ((anchors.building_tab_furniture_inactive and r.exists("building_tab_furniture_inactive", { quiet = true }))
or (anchors.building_tab_furniture_active and r.exists("building_tab_furniture_active", { quiet = true })))
local onConstructionOrUpgradeSheet = not cityHudVisible and (
nav.isConstructionSheet(r, anchors)
or (anchors.modal_upgrade_close_x and r.exists("modal_upgrade_close_x", { quiet = true }))
or (anchors.btn_modal_upgrade_blue and r.exists("btn_modal_upgrade_blue", { quiet = true }))
or (anchors.btn_building_header_upgrade and r.exists("btn_building_header_upgrade", { quiet = true }))
or (anchors.btn_prereq_goto_blue and r.exists("btn_prereq_goto_blue", { quiet = true }))
or (anchors.btn_prereq_goto_blue_720p and r.exists("btn_prereq_goto_blue_720p", { quiet = true }))
)
local onHeroScreen = not cityHudVisible and not inCity and not inBuildingDrawer
and not onConstructionOrUpgradeSheet and (
(anchors.btn_hero_recruit_entry and r.exists("btn_hero_recruit_entry", { quiet = true }))
or (hasTopBackArrow and anchors.hero_starup_screen_header and r.exists("hero_starup_screen_header", { quiet = true }))
or anyExists(r, anchors, HERO_SUBSCREEN_ANCHORS)
)
local onConstructionSheet = not cityHudVisible and not onHeroScreen
and nav.isConstructionSheet(r, anchors)
local onHeroDetailGetMore = (anchors.modal_get_more_header and r.exists("modal_get_more_header", { quiet = true }))
and (tracker.inHeroDetail == true
or (anchors.hero_detail_tab_attr and r.exists("hero_detail_tab_attr", { quiet = true }))
or (anchors.hero_detail_tab_attr_3tab and r.exists("hero_detail_tab_attr_3tab", { quiet = true }))
or (anchors.modal_hero_story_close_x and r.exists("modal_hero_story_close_x", { quiet = true })))
local onResearchModal = anchors.research_screen_marker
and r.exists("research_screen_marker", { quiet = true })
and anchors.btn_research_start_blue
and r.exists("btn_research_start_blue", { quiet = true })
if not onVipScreen and not onBagScreen and not onHeroScreen and not onHeroDetailGetMore and not inBuildingDrawer
and not onResearchModal and not tracker.needResourceRefill
and allowFurnaceClimb and isReady("furnace")
and anyExists(r, anchors, FURNACE_SUBSCREEN_ANCHORS, hasTopBackArrow) then
return dispatchTo(r, "furnace_resume", sFurnaceClimb, "furnace", false)
end
local onChatScreen = not cityHudVisible
and not nav.isMailScreen(r, anchors)
and not nav.isAllianceHelpScreen(r, anchors)
and not nav.isAllianceChestScreen(r, anchors)
and anchors.btn_chat_close_x
and r.exists("btn_chat_close_x", { quiet = true })
local onCoolingHeroRecruit = modHero.isOnRecruitScreen(r, anchors)
and not isReady("hero_recruit")
and not (anchors.btn_recruit_free_green and r.exists("btn_recruit_free_green", { quiet = true }))
if onHeroScreen and not onChatScreen and not inBuildingDrawer and not onCoolingHeroRecruit and allowHero and isReady("hero") then
local defeatTs = tonumber(nav.persistGet(r, "explore_defeat_until_ts"))
if tracker.postDefeatHeroCheck and type(defeatTs) == "number" then
nav.persistSet(r, "post_defeat_hero_checked_ts", defeatTs)
end
tracker.postDefeatHeroCheck = false
return dispatchTo(r, "hero_resume", sHeroEnter, "hero")
end
local wildernessLocked = isWildernessLocked()
local onBarracksForGather = (anchors.barracks_screen_marker and r.exists("barracks_screen_marker", { quiet = true }))
or (anchors.btn_instant_finish_diamond_bottom and r.exists("btn_instant_finish_diamond_bottom", { quiet = true }))
or (anchors.btn_troop_train_blue and r.exists("btn_troop_train_blue", { quiet = true }))
if not cityHudVisible and not onVipScreen and not onBarracksForGather and not wildernessLocked and not marchQueueFullLocked and allowGather and isReady("gather")
and not (anchors.hero_list_header and r.exists("hero_list_header", { quiet = true }))
and ((anchors.hud_city_btn and r.exists("hud_city_btn", { quiet = true })
and ((anchors.btn_world_gather_blue and r.exists("btn_world_gather_blue", { quiet = true }))
or (anchors.btn_world_search_blue and r.exists("btn_world_search_blue", { quiet = true }))))
or (anchors.btn_world_gather_deploy_blue and hasTopBackArrow
and r.exists("btn_world_gather_deploy_blue", { quiet = true }))) then
return dispatchTo(r, "gather_resume", sWorldGatherEnter, "gather", 120)
end
local onTeamSetup = (anchors.btn_explore_fight_start and r.exists("btn_explore_fight_start", { quiet = true }))
or (anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }))
local onExploreScreen = not cityHudVisible and not onChatScreen
and anyExists(r, anchors, EXPLORE_SUBSCREEN_ANCHORS)
if tracker.inArenaFlow and not cityHudVisible and not onChatScreen
and anchors.btn_explore_quick_deploy and r.exists("btn_explore_quick_deploy", { quiet = true }) then
if not tracker.arenaQuickDeployed
and r.tapAnchor("btn_explore_quick_deploy", { quiet = true, afterMs = tracker.actionDelayMs + 550 }) then
tracker.arenaQuickDeployed = true
r.resetStagnation()
r.trace("arena_defense_quick_deploy", {})
return
end
if anchors.btn_explore_fight_start
and r.tapAnchor("btn_explore_fight_start", { quiet = true, afterMs = tracker.actionDelayMs + 750 }) then
tracker.arenaDefenseSaveTapped = true
r.resetStagnation()
r.trace("arena_defense_confirm", { via = "btn_explore_fight_start" })
return
end
if tracker.arenaQuickDeployed and not tracker.arenaDefenseSaveTapped then
tracker.arenaDefenseSaveTapped = true
r.resetStagnation()
r.trace("arena_defense_confirm", { via = "arena_pick_btn_save" })
r.tap(1055, 3037, { attach = "bottom_right", label = "arena_defense_save_confirm", afterMs = tracker.actionDelayMs + 750 })
return
end
end
if onTeamSetup and not cityHudVisible and not onChatScreen and not tracker.inArenaFlow
and allowExplore and not exploreDefeatLocked then
r.resetStagnation()
return dispatchTo(r, "explore_resume", sExpEnter, "explore")
end
local hasWildernessModalEarly = anchors.modal_wilderness_explore_close_x
and r.exists("modal_wilderness_explore_close_x", { quiet = true })
local onDailyMissionsModal = not cityHudVisible and not hasWildernessModalEarly
and ((anchors.missions_header_daily and r.exists("missions_header_daily", { quiet = true }))
or (anchors.missions_tab_daily_active and r.exists("missions_tab_daily_active", { quiet = true })))
if onDailyMissionsModal and allowDaily and isReady("missions") then
r.resetStagnation()
return dispatchTo(r, "missions_resume", sMissionsEnter, "missions")
end
local onArenaSubscreen = not cityHudVisible and (
nav.isArenaScreen(r, anchors)
or (anchors.modal_arena_list_header and r.exists("modal_arena_list_header", { quiet = true }))
or (anchors.arena_slg_formation_marker and r.exists("arena_slg_formation_marker", { quiet = true }))
)
if onArenaSubscreen and allowArena and isReady("arena") then
r.resetStagnation()
return dispatchTo(r, "arena_resume", sArenaHub, "arena", 1800, 3600)
end
if not cityHudVisible and allowStore and isReady("store") and nav.isStoreScreen(r, anchors) then
r.resetStagnation()
return dispatchTo(r, "store_resume", sStoreEnter, "store", 1800, 14400)
end
if not cityHudVisible and allowHeroEquip and isReady("hero_equip") and modHeroEquip.isDrillCampScreen(r, anchors) then
r.resetStagnation()
return dispatchTo(r, "hero_equip_resume", sHeroEquipEnter, "hero_equip", 1800, 14400)
end
if not cityHudVisible and allowRankedEvents and isReady("ranked_events") and modRankedEvents.isRankedEventScreen(r, anchors) then
r.resetStagnation()
return dispatchTo(r, "ranked_events_resume", sRankedEventsEnter, "ranked_events", 1200, 10800)
end
if not cityHudVisible and allowAutoRally and isReady("auto_rally")
and (modAutoRally.isAutoRallySettingOpen(r, anchors) or modAutoRally.isAllianceWarScreen(r, anchors)) then
r.resetStagnation()
return dispatchTo(r, "auto_rally_resume", sAutoRallyEnter, "auto_rally", 2400, 27000)
end
if not cityHudVisible and allowBankEmbassy and isReady("bank_embassy") and modBankEmbassy.isCityBuffScreen(r, anchors) then
r.resetStagnation()
return dispatchTo(r, "bank_embassy_resume", sBankEmbassyEnter, "bank_embassy", 1800, 14400)
end
if not cityHudVisible and allowPlayer and isReady("player") and modPlayer.isPlayerProfileScreen(r, anchors) then
r.resetStagnation()
return dispatchTo(r, "player_resume", sPlayerEnter, "player", 2400, 21600)
end
if not cityHudVisible and allowTrapJoy and isReady("trap_joy") and modTrapJoy.isTrapJoyScreen(r, anchors) then
r.resetStagnation()
return dispatchTo(r, "trap_joy_resume", sTrapJoyEnter, "trap_joy", 1200, 10800)
end
if not cityHudVisible and allowMercDuel and isReady("merc_duel") and modMercDuel.isMercDuelScreen(r, anchors) then
r.resetStagnation()
return dispatchTo(r, "merc_duel_resume", sMercDuelEnter, "merc_duel", 1200, 10800)
end
if not cityHudVisible and allowFavorites and isReady("favorites") and modFavorites.isFavoritesPanel(r, anchors) then
r.resetStagnation()
return dispatchTo(r, "favorites_resume", sFavoritesEnter, "favorites", 1800, 14400)
end
if (not onTeamSetup or tracker.inArenaFlow)
and (not onExploreScreen or tracker.inArenaFlow)
and not onArenaSubscreen
and not onHeroScreen and not onBagScreen and not onConstructionSheet and not onDailyMissionsModal
and not tracker.needResourceRefill
and allowGuide and not exploreDefeatLocked and not isConstructionBusyLocked() and isReady("guide")
and anyExists(r, anchors, GUIDE_SUBSCREEN_ANCHORS, hasTopBackArrow, cityHudVisible) then
return dispatchTo(r, "guide_resume", "follow_guide", "guide", false)
end
if not cityHudVisible and allowHospital and nav.isHospitalScreen(r, anchors) then
r.resetStagnation()
return dispatchTo(r, "hospital_resume", sHospitalAct, "hospital", 45, 300)
end
if not cityHudVisible and not onVipScreen and not onChatScreen and not inBuildingDrawer
and not onConstructionSheet and not onConstructionOrUpgradeSheet
and not nav.isHospitalScreen(r, anchors)
and allowGuide and isReady("barracks")
and anyExists(r, anchors, BARRACKS_SUBSCREEN_ANCHORS, hasTopBackArrow) then
return dispatchTo(r, "barracks_resume", sBarracksAct, "barracks", 6, 0)
end
local onResearchTree = anchors.research_screen_marker and r.exists("research_screen_marker", { quiet = true })
if not cityHudVisible and allowResearch and isReady("research") and onResearchTree then
return dispatchTo(r, "research_resume", sResearchEnter, "research", 25)
end
if not cityHudVisible and not inBuildingDrawer and allowDaily and isReady("alliance")
and ((anchors.modal_alliance_welcome_banner and r.exists("modal_alliance_welcome_banner", { quiet = true }))
or (anchors.btn_alliance_help_tile and r.exists("btn_alliance_help_tile", { quiet = true }))
or (anchors.btn_alliance_chest_tile and r.exists("btn_alliance_chest_tile", { quiet = true }))
or (anchors.btn_alliance_tech_tile and r.exists("btn_alliance_tech_tile", { quiet = true }))
or (anchors.btn_alliance_territory_tile and r.exists("btn_alliance_territory_tile", { quiet = true }))
or modAlliance.isTerritoryScreen(r, anchors)
or modAlliance.isWarehouseModalOpen(r, anchors)
or nav.isAllianceHelpScreen(r, anchors)
or nav.isAllianceChestScreen(r, anchors)
or nav.isAllianceShopScreen(r, anchors)
or (anchors.alliance_shop_confirm_header and r.exists("alliance_shop_confirm_header", { quiet = true }))
or nav.isAllianceTechScreen(r, anchors)
or (anchors.btn_alliance_tech_donate_blue and r.exists("btn_alliance_tech_donate_blue", { quiet = true }))) then
return dispatchTo(r, "alliance_resume", sAllianceEnter, "alliance", 120)
end
if not cityHudVisible and allowDaily and isReady("events")
and sharedEventClaim.isEventHubScreen(r, anchors) then
return dispatchTo(r, "events_resume", sEventsEnter, "events", 120)
end
if not cityHudVisible and allowDaily and isReady("harvest_feast")
and anchors.harvest_feast_screen_header and r.exists("harvest_feast_screen_header", { quiet = true }) then
return dispatchTo(r, "harvest_feast_resume", sHarvestFeastEnter, "harvest_feast", 120)
end
if allowDaily and isReady("red_packet")
and ((anchors.btn_red_packet_open_orange and r.exists("btn_red_packet_open_orange", { quiet = true }))
or (anchors.chat_red_packet_card and r.exists("chat_red_packet_card", { quiet = true }))
or (anchors.modal_red_packet_close_x and r.exists("modal_red_packet_close_x", { quiet = true }))) then
return dispatchTo(r, "red_packet_resume", sRedPacketEnter, "red_packet", 90)
end
local onIntelScreen = not cityHudVisible and nav.isIntelScreen(r, anchors)
local hasCompletedIntelPin = onIntelScreen
and anchors.intel_pin_completed_check
and r.exists("intel_pin_completed_check", { quiet = true })
if not cityHudVisible and not onBagScreen and not wildernessLocked and allowIntel
and (hasCompletedIntelPin or (not marchQueueFullLocked and isReady("intel")))
and (onIntelScreen
or anyExists(r, anchors, INTEL_SUBSCREEN_ANCHORS)
or (anchors.hud_world_btn_intel and r.exists("hud_world_btn_intel", { quiet = true }))) then
return dispatchTo(r, "intel_resume", sIntelEnter, "intel", 150)
end
if not cityHudVisible and not onChatScreen and allowExplore and not exploreDefeatLocked and isReady("explore") and anyExists(r, anchors, EXPLORE_SUBSCREEN_ANCHORS) then
r.resetStagnation()
return dispatchTo(r, "explore_resume", sExpEnter, "explore")
elseif not cityHudVisible and not onChatScreen and allowGuide and not exploreDefeatLocked and isReady("guide") and modExplore.isActive(r, anchors, tracker) then
return dispatchTo(r, "guide_explore_resume", "follow_guide", "guide", false)
end
if not cityHudVisible and not onBagScreen and not onVipScreen and not onHeroScreen
and allowDaily and isReady("mail") and nav.isMailScreen(r, anchors) then
return dispatchTo(r, "mail_resume", sMailEnter, "mail")
end
if not cityHudVisible and allowDaily and isReady("vip") and nav.isVipScreen(r, anchors) then
return dispatchTo(r, "vip_resume", sVipEnter, "vip")
end
if not cityHudVisible and allowDaily and isReady("checkin")
and ((anchors.login_gifts_free_header and r.exists("login_gifts_free_header", { quiet = true }))
or (anchors.checkin_7day_banner and r.exists("checkin_7day_banner", { quiet = true }))) then
return dispatchTo(r, "checkin_resume", sCheckinEnter, "checkin")
end
local hasWildernessModal = anchors.modal_wilderness_explore_close_x
and r.exists("modal_wilderness_explore_close_x", { quiet = true })
if not cityHudVisible and not hasWildernessModal and allowDaily and isReady("missions")
and anchors.missions_header_daily and r.exists("missions_header_daily", { quiet = true }) then
return dispatchTo(r, "missions_resume", sMissionsEnter, "missions")
end
if not cityHudVisible and allowSurvivors
and anchors.modal_survivor_arrive_banner
and r.exists("modal_survivor_arrive_banner", { quiet = true }) then
return dispatchTo(r, "survivors_arrival_resume", sSurvivorsEnter, "survivors", 30, 120)
end
if not cityHudVisible and allowSurvivors and isReady("survivors")
and anchors.survivors_panel_overview_marker
and r.exists("survivors_panel_overview_marker", { quiet = true }) then
return dispatchTo(r, "survivors_resume", sSurvivorsEnter, "survivors", 90, 180)
end
if not cityHudVisible and allowBag and allowDaily and isReady("bag")
and (onBagScreen
or (anchors.modal_bag_res_limit_warn and r.exists("modal_bag_res_limit_warn", { quiet = true }))) then
return dispatchTo(r, "bag_resume", sBagAct, "bag", 10)
end
if not inCity then
standbyTicks = 0
if nav.tryBackOrClose(r, tracker, { anchors = anchors }) then
subscreenMisses = 0
subscreenEscapeCycles = 0
unknownScreenSettleTicks = 0
unknownFinalBackSent = false
return
end
if subscreenEscapeCycles >= 2 then
local curInterruptRound = tonumber(tracker.lastInterruptActionRound) or 0
if curInterruptRound > lastSeenInterruptRound then
lastSeenInterruptRound = curInterruptRound
unknownScreenSettleTicks = 0
end
unknownScreenSettleTicks = unknownScreenSettleTicks + 1
if unknownScreenSettleTicks == 1 or (unknownScreenSettleTicks % 5 == 0) then
r.trace("autoloop_unknown_screen_wait", {
escapeCycles = subscreenEscapeCycles,
settleTicks = unknownScreenSettleTicks,
})
end
if unknownScreenSettleTicks == 8 and not unknownFinalBackSent then
unknownFinalBackSent = true
r.trace("recovery", {
reason = "autoloop_unknown_screen_final_back",
escapeCycles = subscreenEscapeCycles,
})
r.key("back", { afterMs = tracker.actionDelayMs + 600 })
return
end
if unknownScreenSettleTicks <= 14 then
r.heartbeat("autoloop_unknown_screen_settle")
r.sleep(2500)
return
end
r.fail("autoloop_unknown_screen_stuck (after " .. tostring(subscreenEscapeCycles) .. " escape cycles)", { screenshot = true })
return
end
subscreenMisses = subscreenMisses + 1
if allowGuide and not exploreDefeatLocked and isReady("guide") and ((anchors.quest_scroll_icon and r.exists("quest_scroll_icon", { quiet = true }))
or (anchors.quest_tracker_banner and r.exists("quest_tracker_banner", { quiet = true }))
or (anchors.hud_temp_badge and r.exists("hud_temp_badge", { quiet = true }))
or (anchors.hud_temp_badge_frost and r.exists("hud_temp_badge_frost", { quiet = true }))) then
return dispatchTo(r, "guide_day0_intro", "follow_guide", "guide", false)
end
if subscreenMisses == 2 then
local anyHudMarker = nav.isOnCityOrWorldHud(r, anchors)
or (anchors.hud_temp_badge and r.exists("hud_temp_badge", { quiet = true }))
or (anchors.hud_temp_badge_frost and r.exists("hud_temp_badge_frost", { quiet = true }))
or (anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
or (anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true }))
or (anchors.hud_btn_hero and r.exists("hud_btn_hero", { quiet = true }))
or (anchors.hud_btn_mail and r.exists("hud_btn_mail", { quiet = true }))
if not anyHudMarker then
local devW, devH = 0, 0
if type(getScreenSize) == "function" then
devW, devH = getScreenSize()
end
local shortSide = math.min(tonumber(devW) or 0, tonumber(devH) or 0)
local longSide = math.max(tonumber(devW) or 0, tonumber(devH) or 0)
local isTall20x9 = (shortSide > 0 and (longSide / shortSide) >= 1.9)
local backY = isTall20x9 and 205 or 80
r.trace("recovery", { reason = "autoloop_themed_back_arrow_tap", backY = backY, cycle = subscreenEscapeCycles + 1 })
r.tap(92, backY, { attach = "top_left", label = "dismiss_themed_subscreen", afterMs = tracker.actionDelayMs + 450 })
return
end
end
if subscreenMisses == 3 then
r.trace("recovery", { reason = "autoloop_subscreen_fallback_tap", cycle = subscreenEscapeCycles + 1 })
r.tap(640, 520, { attach = "top", label = "dismiss_unknown_drawer", afterMs = tracker.actionDelayMs + 250 })
return
end
if subscreenMisses >= 4 then
subscreenMisses = 0
subscreenEscapeCycles = subscreenEscapeCycles + 1
r.trace("recovery", { reason = "autoloop_subscreen_key_back", cycle = subscreenEscapeCycles })
r.key("back", { afterMs = tracker.actionDelayMs + 500 })
end
return
end
subscreenMisses = 0
subscreenEscapeCycles = 0
unknownScreenSettleTicks = 0
unknownFinalBackSent = false
lastSeenInterruptRound = tonumber(tracker.lastInterruptActionRound) or lastSeenInterruptRound
tracker.inArenaFlow = false
tracker.inAllianceFlow = false
tracker.inHospitalFlow = false
tracker.arenaQuickDeployed = false
tracker.arenaDefenseSaveTapped = false
tracker.subscreenBackArrowTries = 0
tracker.subscreenHandUnblockTries = 0
tracker.buildingDrawerDismissTries = 0
tracker.worldOverlayDismissTries = 0
tracker.worldExitTries = 0
if tracker.newSpeedupsHarvested then
tracker.newSpeedupsHarvested = false
tracker.speedupsExhausted = false
clearEmptyLock("furnace")
if nav.persistGet(r, "construction_busy_until_ts") ~= nil then
nav.persistDelete(r, "construction_busy_until_ts")
r.trace("construction_busy_cleared", { reason = "new_speedups_harvested" })
end
if not isExploreDefeatLocked() and not isEmptyLocked("intel") then
clearEmptyLock("guide")
clearCooldown("guide")
end
if tracker.furnaceBusyWaitingSpeedup then
tracker.furnaceBusyWaitingSpeedup = false
clearCooldown("furnace")
end
end
if tracker.resourcesRefilled then
tracker.resourcesRefilled = false
clearEmptyLock("furnace")
clearCooldown("furnace")
local prereqUntil = tonumber(nav.persistGet(r, "research_prereq_locked_until_ts"))
local researchPrereqCached = type(prereqUntil) == "number"
and os.time() < prereqUntil
if not tracker.researchPrereqLocked and not researchPrereqCached then
clearEmptyLock("research")
clearCooldown("research")
end
clearCooldown("troops")
end
if allowGuide and not exploreDefeatLocked and ((anchors.modal_survivor_arrival_goto and r.exists("modal_survivor_arrival_goto", { quiet = true }))
or (isReady("guide")
and ((anchors.tutorial_hand_dl and r.exists("tutorial_hand_dl", { quiet = true }))
or (anchors.tutorial_hand_dr and r.exists("tutorial_hand_dr", { quiet = true }))
or (anchors.tutorial_hand_ul and r.exists("tutorial_hand_ul", { quiet = true }))))) then
return dispatchTo(r, "guide_urgent", "follow_guide", "guide", 2, 0)
end
if allowBag and tracker.needResourceRefill and isReady("bag_refill") then
markCooldown("bag_refill", 25, 210)
return dispatchTo(r, "bag_resource_refill", sBagAct, "bag", 10, 180)
end
if not allowBag and tracker.needResourceRefill then
tracker.needResourceRefill = false
end
if allowChiefOrders and allowFurnaceClimb and isReady("chief_orders")
and anchors.hud_btn_chief_orders_red and r.exists("hud_btn_chief_orders_red", { quiet = true }) then
return dispatchTo(r, "chief_orders_rush_build", sChiefOrdersEnter, "chief_orders", 360)
end
if allowFurnaceClimb and isReady("furnace")
and (tracker.cameraCenteredOnFurnace or tracker.cameraCenteredOnBuilding
or nav.hasQuickQueueTab(r, anchors)
or not allowGuide) then
return dispatchTo(r, "furnace_climb", sFurnaceClimb, "furnace", 25)
end
if allowResearch and isReady("research") and nav.hasQuickQueueTab(r, anchors) then
return dispatchTo(r, "research", sResearchEnter, "research", 60)
end
if allowTroops and isReady("troops") and nav.hasQuickQueueTab(r, anchors) then
return dispatchTo(r, "quick_troops", sQuickTroopsEnter, "troops", 45)
end
if allowHospital and isReady("hospital")
and anchors.signal_city_hospital_wounded_bubble
and r.exists("signal_city_hospital_wounded_bubble", { quiet = true }) then
return dispatchTo(r, "hospital_heal", sHospitalEnter, "hospital", 60, 300)
end
if allowGuide and not exploreDefeatLocked and isReady("guide")
and ((anchors.quest_scroll_icon and r.exists("quest_scroll_icon", { quiet = true }))
or (not nav.hasQuickQueueTab(r, anchors)
and anchors.quest_tracker_banner and r.exists("quest_tracker_banner", { quiet = true }))) then
return dispatchTo(r, "guide_chapter_priority", "follow_guide", "guide", guideCooldownRounds, 0)
end
if allowDaily and isReady("missions")
and ((anchors.signal_hud_missions_badge and r.exists("signal_hud_missions_badge", { quiet = true }))
or (anchors.signal_hud_missions_badge_v2 and r.exists("signal_hud_missions_badge_v2", { quiet = true }))) then
tracker.speedupsExhausted = false
return dispatchTo(r, "missions", sMissionsEnter, "missions")
end
if allowDaily and isReady("red_packet")
and anchors.signal_hud_red_packet and r.exists("signal_hud_red_packet", { quiet = true }) then
return dispatchTo(r, "red_packet", sRedPacketEnter, "red_packet", 90)
end
local hasSurvivorArriveCard = anchors.signal_hud_survivor_arrive_card
and r.exists("signal_hud_survivor_arrive_card", { quiet = true })
if allowSurvivors and hasSurvivorArriveCard and isReady("survivors_arrive") then
markCooldown("survivors_arrive", 60, 180)
clearCooldown("survivors")
return dispatchTo(r, "survivors_arrival", sSurvivorsEnter, "survivors", 60, 180)
end
if allowSurvivors and isReady("survivors")
and ((anchors.signal_hud_survivor_vacant_glow and r.exists("signal_hud_survivor_vacant_glow", { quiet = true }))
or (anchors.signal_hud_survivor_vacant and r.exists("signal_hud_survivor_vacant", { quiet = true }))) then
return dispatchTo(r, "survivors", sSurvivorsEnter, "survivors", 90, 240)
end
if allowDaily and isReady("mail")
and ((anchors.signal_hud_mail_badge and r.exists("signal_hud_mail_badge", { quiet = true }))
or (anchors.signal_hud_mail_badge_v2 and r.exists("signal_hud_mail_badge_v2", { quiet = true }))
or (anchors.signal_hud_mail_badge_v3 and r.exists("signal_hud_mail_badge_v3", { quiet = true }))) then
tracker.speedupsExhausted = false
return dispatchTo(r, "mail", sMailEnter, "mail", 120)
end
if allowDaily and isReady("vip")
and anchors.signal_hud_vip_red and r.exists("signal_hud_vip_red", { quiet = true }) then
return dispatchTo(r, "vip", sVipEnter, "vip")
end
if allowDaily and isReady("checkin")
and ((anchors.signal_hud_7day_red and r.exists("signal_hud_7day_red", { quiet = true }))
or (anchors.signal_hud_7day_calendar_red and r.exists("signal_hud_7day_calendar_red", { quiet = true }))) then
tracker.speedupsExhausted = false
return dispatchTo(r, "checkin", sCheckinEnter, "checkin")
end
if allowDaily and isReady("harvest_feast")
and anchors.signal_hud_harvest_feast_red and r.exists("signal_hud_harvest_feast_red", { quiet = true }) then
tracker.speedupsExhausted = false
return dispatchTo(r, "harvest_feast", sHarvestFeastEnter, "harvest_feast", 120)
end
if allowDaily and isReady("alliance")
and anchors.hud_btn_alliance and r.exists("hud_btn_alliance", { quiet = true }) then
return dispatchTo(r, "alliance", sAllianceEnter, "alliance", 120)
end
if allowHero and isReady("hero")
and ((anchors.signal_hud_hero_red and r.exists("signal_hud_hero_red", { quiet = true }))
or (tracker.postDefeatHeroCheck and anchors.hud_btn_hero and r.exists("hud_btn_hero", { quiet = true }))) then
local defeatTs = tonumber(nav.persistGet(r, "explore_defeat_until_ts"))
if tracker.postDefeatHeroCheck and type(defeatTs) == "number" then
nav.persistSet(r, "post_defeat_hero_checked_ts", defeatTs)
end
tracker.postDefeatHeroCheck = false
return dispatchTo(r, "hero", sHeroEnter, "hero", 120)
end
if allowDaily and isReady("events")
and select(1, sharedEventClaim.hasEventHudEntry(r, anchors)) then
return dispatchTo(r, "events", sEventsEnter, "events", 120)
end
if allowBag and allowDaily and isReady("bag")
and anchors.signal_hud_bag_red and r.exists("signal_hud_bag_red", { quiet = true }) then
tracker.speedupsExhausted = false
return dispatchTo(r, "bag", sBagAct, "bag")
end
local worldUnlocked = (anchors.hud_world_btn and r.exists("hud_world_btn", { quiet = true }))
and ((anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true }))
or (anchors.hud_btn_hero and r.exists("hud_btn_hero", { quiet = true }))
or (anchors.hud_btn_alliance and r.exists("hud_btn_alliance", { quiet = true })))
if allowIntel and isReady("intel") and worldUnlocked and not wildernessLocked then
return dispatchTo(r, "intel", sIntelEnter, "intel", 150)
end
if allowGather and isReady("gather") and worldUnlocked and not wildernessLocked and not marchQueueFullLocked then
return dispatchTo(r, "world_gather", sWorldGatherEnter, "gather", 120)
end
if allowGuide and not exploreDefeatLocked and isReady("guide") then
return dispatchTo(r, "guide_progress", "follow_guide", "guide", guideCooldownRounds, 0)
end
if allowExplore and not exploreDefeatLocked and isReady("explore")
and anchors.signal_hud_explore_red and r.exists("signal_hud_explore_red", { quiet = true }) then
return dispatchTo(r, "explore_red", sExpEnter, "explore")
end
if allowExplore and not exploreDefeatLocked and isReady("explore")
and anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true }) then
return dispatchTo(r, "explore", sExpEnter, "explore")
end
if allowFurnaceClimb and isReady("furnace") and (exploreDefeatLocked or (not isReady("guide") and not isReady("explore"))) then
return dispatchTo(r, "furnace_post_defeat_growth", sFurnaceClimb, "furnace", 25)
end
if allowArena and isReady("arena") and nav.hasQuickQueueTab(r, anchors) then
return dispatchTo(r, "arena", sArenaEnter, "arena", 1800, 3600)
end
if allowStore and isReady("store") and nav.hasQuickQueueTab(r, anchors) then
return dispatchTo(r, "store", sStoreEnter, "store", 1800, 14400)
end
if allowHeroEquip and isReady("hero_equip") and nav.hasQuickQueueTab(r, anchors) then
return dispatchTo(r, "hero_equip", sHeroEquipEnter, "hero_equip", 1800, 14400)
end
if allowRankedEvents and isReady("ranked_events") and nav.hasQuickQueueTab(r, anchors) then
return dispatchTo(r, "ranked_events", sRankedEventsEnter, "ranked_events", 1200, 10800)
end
if allowAutoRally and isReady("auto_rally") and nav.hasQuickQueueTab(r, anchors) then
return dispatchTo(r, "auto_rally", sAutoRallyEnter, "auto_rally", 2400, 27000)
end
if allowBankEmbassy and isReady("bank_embassy") and nav.hasQuickQueueTab(r, anchors) then
return dispatchTo(r, "bank_embassy", sBankEmbassyEnter, "bank_embassy", 1800, 14400)
end
if allowPlayer and isReady("player") and nav.hasQuickQueueTab(r, anchors) then
return dispatchTo(r, "player", sPlayerEnter, "player", 2400, 21600)
end
if allowTrapJoy and isReady("trap_joy") and nav.hasQuickQueueTab(r, anchors) then
return dispatchTo(r, "trap_joy", sTrapJoyEnter, "trap_joy", 1200, 10800)
end
if allowMercDuel and isReady("merc_duel") and nav.hasQuickQueueTab(r, anchors) then
return dispatchTo(r, "merc_duel", sMercDuelEnter, "merc_duel", 1200, 10800)
end
if allowAccelOps and isReady("accel_ops") and nav.hasQuickQueueTab(r, anchors) then
return dispatchTo(r, "accel_ops", sAccelOpsEnter, "accel_ops", 900, 1800)
end
if allowFavorites and isReady("favorites") and worldUnlocked and not wildernessLocked and nav.hasQuickQueueTab(r, anchors) then
return dispatchTo(r, "favorites", sFavoritesEnter, "favorites", 1800, 14400)
end
if allowMacroPlan and isReady("macro_plan") and nav.hasQuickQueueTab(r, anchors) then
return dispatchTo(r, "macro_plan", sMacroPlanEnter, "macro_plan", 1350, 2700)
end
if allowTrials and isReady("trials") and nav.hasQuickQueueTab(r, anchors) then
return dispatchTo(r, "trials", sTrialsEnter, "trials", 1800, 14400)
end
cycleCount = cycleCount + 1
summary.cycles = cycleCount
if stopWhenIdle or (maxCycles > 0 and cycleCount >= maxCycles) then
r.trace("autoloop_summary", summary)
r.succeed("autoloop_cycle_complete")
end
standbyTicks = standbyTicks + 1
if standbyTicks >= 6 then
local constructionBusyLocked = isConstructionBusyLocked()
local hasQQ = nav.hasQuickQueueTab(r, anchors)
local candidates = {}
local function consider(key, allowed, eligible)
if allowed and eligible and not isReady(key) and not isEmptyLocked(key) then
local remSec = getPersistCooldownRemaining(key)
local remRounds = math.max(0, (cooldowns[key] or 0) - currentRound())
local score = remSec > 0 and remSec or (remRounds * 2)
candidates[#candidates + 1] = {
key = key,
score = score,
remSec = remSec,
remRounds = remRounds,
}
end
end
local guideEligible = (anchors.quest_scroll_icon and r.exists("quest_scroll_icon", { quiet = true }))
or (anchors.quest_tracker_banner and r.exists("quest_tracker_banner", { quiet = true }))
or not hasQQ
local furnaceEligible = hasQQ or tracker.cameraCenteredOnFurnace or tracker.cameraCenteredOnBuilding
or not allowGuide or exploreDefeatLocked
consider("guide", allowGuide and not exploreDefeatLocked and not constructionBusyLocked, guideEligible)
consider("furnace", allowFurnaceClimb and not constructionBusyLocked, furnaceEligible)
consider("research", allowResearch, hasQQ)
consider("troops", allowTroops, hasQQ)
consider("missions", allowDaily,
(anchors.signal_hud_missions_badge and r.exists("signal_hud_missions_badge", { quiet = true }))
or (anchors.signal_hud_missions_badge_v2 and r.exists("signal_hud_missions_badge_v2", { quiet = true })))
consider("survivors", allowSurvivors,
(anchors.signal_hud_survivor_arrive_card and r.exists("signal_hud_survivor_arrive_card", { quiet = true }))
or (anchors.signal_hud_survivor_vacant_glow and r.exists("signal_hud_survivor_vacant_glow", { quiet = true }))
or (anchors.signal_hud_survivor_vacant and r.exists("signal_hud_survivor_vacant", { quiet = true })))
consider("mail", allowDaily,
(anchors.signal_hud_mail_badge and r.exists("signal_hud_mail_badge", { quiet = true }))
or (anchors.signal_hud_mail_badge_v2 and r.exists("signal_hud_mail_badge_v2", { quiet = true }))
or (anchors.signal_hud_mail_badge_v3 and r.exists("signal_hud_mail_badge_v3", { quiet = true })))
consider("vip", allowDaily,
anchors.signal_hud_vip_red and r.exists("signal_hud_vip_red", { quiet = true }))
consider("checkin", allowDaily,
(anchors.signal_hud_7day_red and r.exists("signal_hud_7day_red", { quiet = true }))
or (anchors.signal_hud_7day_calendar_red and r.exists("signal_hud_7day_calendar_red", { quiet = true })))
consider("events", allowDaily,
select(1, sharedEventClaim.hasEventHudEntry(r, anchors)))
consider("bag", allowBag and allowDaily,
anchors.signal_hud_bag_red and r.exists("signal_hud_bag_red", { quiet = true }))
consider("alliance", allowDaily,
anchors.hud_btn_alliance and r.exists("hud_btn_alliance", { quiet = true }))
consider("hero", allowHero,
anchors.signal_hud_hero_red and r.exists("signal_hud_hero_red", { quiet = true }))
consider("explore", allowExplore and not exploreDefeatLocked,
anchors.hud_btn_explore and r.exists("hud_btn_explore", { quiet = true }))
if not wildernessLocked and worldUnlocked then
consider("intel", allowIntel and not marchQueueFullLocked, true)
consider("gather", allowGather and not marchQueueFullLocked, true)
end
if #candidates == 0 and constructionBusyLocked and standbyTicks >= 12 then
consider("furnace", allowFurnaceClimb, furnaceEligible)
consider("guide", allowGuide and not exploreDefeatLocked, guideEligible)
end
if #candidates > 0 then
table.sort(candidates, function(a, b)
local pa = (a.key == lastStandbyWakeKey) and 1 or 0
local pb = (b.key == lastStandbyWakeKey) and 1 or 0
if pa ~= pb then
return pa < pb
end
if a.score ~= b.score then
return a.score < b.score
end
return a.key < b.key
end)
local pick = candidates[1]
local ticksWaited = standbyTicks
clearCooldown(pick.key)
lastStandbyWakeKey = pick.key
standbyTicks = 0
r.trace("autoloop_standby_wake", {
module = pick.key,
prevRemSec = pick.remSec,
prevRemRounds = pick.remRounds,
standbyTicks = ticksWaited,
constructionBusy = constructionBusyLocked,
})
return
end
local sliceHits = math.max(0, (tonumber(_G.GM_HIT_COUNT) or 0) - sliceStartHits)
if #candidates == 0 and standbyTicks >= 24 and sliceHits > 0 then
summary.cycles = cycleCount
if type(r.checkpoint) == "function" then
r.checkpoint("standby_idle", { safe = true })
end
r.trace("autoloop_standby_slice_complete", {
standbyTicks = standbyTicks,
sliceHits = sliceHits,
cycles = cycleCount,
})
r.trace("autoloop_summary", summary)
r.succeed("autoloop_standby_all_cooldown")
end
end
r.heartbeat("autoloop_standby")
r.sleep(2500)
end)
return hubState
end
return M
end
local A = require("whiteout.common_anchors")
local nav = require("whiteout.common_nav")
local modAutoloop = require("whiteout.mod_autoloop")
local ANCHORS = A.ALL
local PARAMS = type(_G.SKILL_PARAMS) == "table" and _G.SKILL_PARAMS or {}
local MAX_ROUNDS = PARAMS.maxRounds ~= nil and tonumber(PARAMS.maxRounds) or 180
local MAX_IDLE_ROUNDS = PARAMS.maxIdleRounds ~= nil and tonumber(PARAMS.maxIdleRounds) or 18
local ACTION_DELAY_MS = PARAMS.actionDelayMs ~= nil and tonumber(PARAMS.actionDelayMs) or 650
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
soloModule = PARAMS.soloModule,
dryCommit = PARAMS.dryCommit,
captureOnStep = PARAMS.captureOnStep,
})
local tracker = nav.createTracker({ actionDelayMs = ACTION_DELAY_MS })
nav.installGlobalInterrupts(rt, tracker, { anchors = ANCHORS })
local entryState = modAutoloop.register(rt, tracker, ANCHORS, {
maxCycles = PARAMS.maxCycles,
cooldownRounds = PARAMS.cooldownRounds,
persistCooldowns = PARAMS.persistCooldowns,
guideBudgetRounds = PARAMS.guideBudgetRounds,
furnaceClimbSteps = PARAMS.furnaceClimbSteps,
maxExploreBattles = PARAMS.maxExploreBattles,
maxArenaBattles = PARAMS.maxArenaBattles,
maxStoreTrades = PARAMS.maxStoreTrades,
maxStoreFreeRefreshes = PARAMS.maxStoreFreeRefreshes,
maxAccelOpsSpeedups = PARAMS.maxAccelOpsSpeedups,
macroPlanCooldownSec = PARAMS.macroPlanCooldownSec,
exploreDefeatCooldownRounds = PARAMS.exploreDefeatCooldownRounds,
guideDefeatCooldownRounds = PARAMS.guideDefeatCooldownRounds,
exploreDefeatCooldownSec = PARAMS.exploreDefeatCooldownSec,
allowFurnace = PARAMS.allowFurnace,
allowFurnaceClimb = PARAMS.allowFurnaceClimb,
allowChiefOrders = PARAMS.allowChiefOrders,
allowResearch = PARAMS.allowResearch,
allowTroops = PARAMS.allowTroops,
allowHospital = PARAMS.allowHospital,
allowArena = PARAMS.allowArena,
allowStore = PARAMS.allowStore,
allowGuide = PARAMS.allowGuide,
allowExplore = PARAMS.allowExplore,
allowHero = PARAMS.allowHero,
allowHeroEquip = PARAMS.allowHeroEquip,
allowRankedEvents = PARAMS.allowRankedEvents,
allowAutoRally = PARAMS.allowAutoRally,
allowBankEmbassy = PARAMS.allowBankEmbassy,
allowPlayer = PARAMS.allowPlayer,
allowTrapJoy = PARAMS.allowTrapJoy,
allowMercDuel = PARAMS.allowMercDuel,
allowAccelOps = PARAMS.allowAccelOps,
allowFavorites = PARAMS.allowFavorites,
allowMacroPlan = PARAMS.allowMacroPlan,
allowTrials = PARAMS.allowTrials,
allowDaily = PARAMS.allowDaily,
allowBag = PARAMS.allowBag == true,
allowSurvivors = PARAMS.allowSurvivors,
allowIntel = PARAMS.allowIntel,
allowGather = PARAMS.allowGather,
maxIntelTasks = PARAMS.maxIntelTasks,
stopWhenIdle = PARAMS.stopWhenIdle,
allowExit = PARAMS.allowExit,
})
rt.run(entryState)
