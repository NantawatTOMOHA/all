BridgeAnimalScan = BridgeAnimalScan or {}
local S = BridgeAnimalScan

S.enabled = true
S.TTL = 300
S.MAX_ANIMALS = 64
S.SNAP_MAX = 512
S.DEFAULT_MAX = 8
S.TAG_AGE = {
    default = 300,
    fastforward = 15,
    npcCalm = 10,
    tickPass = 30,
    care = 300,
    combat = 3,
    server = 300,
}

S.stats = {
    builds = 0, hits = 0, misses = 0, evictions = 0,
    queries = 0, lastMs = 0, maxMs = 0, lastError = nil, lastTag = nil,
}

local snap = nil
local snapTick = nil
local snapCell = nil
local memo = {}

local function nowMs()
    local f = getTimestampMs
    if type(f) ~= "function" then return 0 end
    local t = f()
    if type(t) == "number" then return t end
    return 0
end

local function tickNow()
    if Bridge ~= nil and tonumber(Bridge.tick) ~= nil then return tonumber(Bridge.tick) end
    if BridgeServer ~= nil and tonumber(BridgeServer.tick) ~= nil then return tonumber(BridgeServer.tick) end
    if Bridge ~= nil and tonumber(Bridge.time) ~= nil then return tonumber(Bridge.time) end
    return 0
end

local function cellNow()
    if type(getCell) ~= "function" then return nil end
    local cell = nil
    pcall(function() cell = getCell() end)
    return cell
end

local function readAnimalPos(a)
    return a:getX(), a:getY(), a:getZ()
end

local function readAnimalSquarePos(a)
    local sq = a:getCurrentSquare()
    if sq ~= nil then return sq:getX(), sq:getY(), sq:getZ() end
    return nil, nil, nil
end

local function posOf(a)
    local x, y, z = nil, nil, nil
    local ok, rx, ry, rz = pcall(readAnimalPos, a)
    if ok then x, y, z = rx, ry, rz end
    if x == nil then
        local ok2, sx, sy, sz = pcall(readAnimalSquarePos, a)
        if ok2 then x, y, z = sx, sy, sz end
    end
    return x, y, z
end

local function build()
    if not S.enabled then return nil end
    local cell = cellNow()
    if cell == nil then
        S.stats.lastError = "no cell"
        return nil
    end
    if BridgeAnimals == nil or type(BridgeAnimals.eachAnimal) ~= "function" then
        S.stats.lastError = "no BridgeAnimals"
        return nil
    end

    local t0 = nowMs()
    local entries = {}
    local ok, err = pcall(function()
        BridgeAnimals.eachAnimal(function(a)
            if #entries >= S.SNAP_MAX then return end
            if a == nil then return end
            local x, y, z = posOf(a)
            if x == nil or y == nil then return end
            entries[#entries + 1] = { a = a, x = x, y = y, z = math.floor(z or 0) }
        end)
    end)
    if not ok then
        S.stats.lastError = "build failed: " .. tostring(err)
        return nil
    end

    snap = entries
    snapTick = tickNow()
    snapCell = cell
    memo = {}
    S.stats.builds = S.stats.builds + 1
    local ms = nowMs() - t0
    S.stats.lastMs = ms
    if ms > S.stats.maxMs then S.stats.maxMs = ms end
    return snap
end

local function refresh(maxAge)
    local cell = cellNow()
    if snap == nil or snapCell ~= cell then return build() end
    local tick = tickNow()
    maxAge = tonumber(maxAge) or S.TTL
    if maxAge < 1 then maxAge = 1 end
    if snapTick == nil or tick - snapTick >= maxAge then return build() end
    return snap
end

local function tagOf(opts)
    if type(opts) ~= "table" then return nil end
    local tag = opts.tag
    if type(tag) == "string" then return tag end
    return nil
end

local function ageOf(opts)
    if type(opts) ~= "table" then return S.TTL end
    local age = tonumber(opts.age)
    if age ~= nil and age >= 1 then return math.floor(age) end
    local tag = tagOf(opts)
    if tag ~= nil and S.TAG_AGE[tag] ~= nil then return S.TAG_AGE[tag] end
    return S.TTL
end

local function markQuery(opts)
    S.stats.queries = S.stats.queries + 1
    S.stats.lastTag = tagOf(opts) or "default"
end

function S.near(x, y, z, radius, opts)
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return {} end
    z = math.floor(tonumber(z) or 0)
    radius = tonumber(radius) or 10
    local max = S.DEFAULT_MAX
    if type(opts) == "table" and tonumber(opts.max) ~= nil then max = math.floor(tonumber(opts.max)) end
    S.stats.lastTag = tagOf(opts) or "default"

    local key = string.format("%.1f|%.1f|%d|%.1f|%d", x, y, z, radius, max)
    local tick = tickNow()
    local list = refresh(ageOf(opts))
    if list == nil then return {} end
    local rec = memo[key]
    if rec ~= nil and rec.tick == tick then
        S.stats.hits = S.stats.hits + 1
        return rec.out
    end
    S.stats.queries = S.stats.queries + 1
    S.stats.misses = S.stats.misses + 1

    local r2 = radius * radius
    local found = {}
    for i = 1, #list do
        local e = list[i]
        if e.z == z then
            local d2 = (e.x - x) ^ 2 + (e.y - y) ^ 2
            if d2 <= r2 then found[#found + 1] = { a = e.a, d2 = d2 } end
        end
    end
    table.sort(found, function(a, b) return a.d2 < b.d2 end)

    local out = {}
    for i = 1, math.min(max, #found) do
        out[#out + 1] = { a = found[i].a, d = math.sqrt(found[i].d2) }
    end

    if #memo > 32 then memo = {} end
    memo[key] = { tick = tick, out = out }
    return out
end

function S.count(x, y, z, radius, opts)
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return 0 end
    z = math.floor(tonumber(z) or 0)
    radius = tonumber(radius) or 10
    S.stats.lastTag = tagOf(opts) or "default"
    local list = refresh(ageOf(opts))
    if list == nil then return 0 end
    markQuery(opts)
    local r2 = radius * radius
    local n = 0
    for i = 1, #list do
        local e = list[i]
        if e.z == z then
            local d2 = (e.x - x) ^ 2 + (e.y - y) ^ 2
            if d2 <= r2 then n = n + 1 end
        end
    end
    return n
end

function S.find(pred, maxN, opts)
    S.stats.lastTag = tagOf(opts) or "default"
    local list = refresh(ageOf(opts))
    if list == nil then return {} end
    markQuery(opts)
    maxN = tonumber(maxN)
    local out = {}
    for i = 1, #list do
        local e = list[i]
        local pass = true
        if pred ~= nil then
            local ok, v = pcall(pred, e)
            pass = ok and v == true
        end
        if pass then
            out[#out + 1] = e
            if maxN ~= nil and maxN >= 1 and #out >= maxN then break end
        end
    end
    return out
end

function S.each(fn, opts)
    if type(fn) ~= "function" then return end
    S.stats.lastTag = tagOf(opts) or "default"
    local list = refresh(ageOf(opts))
    if list == nil then return end
    markQuery(opts)
    for i = 1, #list do fn(list[i]) end
end

function S.byOnlineId(id, opts)
    if id == nil then return nil end
    S.stats.lastTag = tagOf(opts) or "default"
    local list = refresh(ageOf(opts))
    if list == nil then return nil end
    markQuery(opts)
    for i = 1, #list do
        local a = list[i].a
        if a ~= nil then
            local v = nil
            pcall(function() v = a:getOnlineID() end)
            if v == id then return a end
        end
    end
    return nil
end

function S.byAnimalId(id, opts)
    if id == nil then return nil end
    S.stats.lastTag = tagOf(opts) or "default"
    local list = refresh(ageOf(opts))
    if list == nil then return nil end
    markQuery(opts)
    for i = 1, #list do
        local a = list[i].a
        if a ~= nil then
            local v = nil
            pcall(function() v = a:getAnimalID() end)
            if v == id then return a end
        end
    end
    return nil
end

function S.invalidate(reason)
    snap = nil
    snapTick = nil
    snapCell = nil
    memo = {}
end

function S.statsText()
    local s = S.stats
    return string.format("snap=%d tag=%s builds=%d hits=%d miss=%d q=%d ms=%.2f/%.2f err=%s",
        snap ~= nil and #snap or 0, tostring(s.lastTag or "none"), s.builds, s.hits, s.misses, s.queries,
        s.lastMs, s.maxMs, tostring(s.lastError or "none"))
end

function S.diagLine()
    local s = S.stats
    return string.format("animal scan snap=%d tag=%s builds=%d q=%d ms=%.2f/%.2f",
        snap ~= nil and #snap or 0, tostring(s.lastTag or "none"), s.builds, s.queries, s.lastMs, s.maxMs)
end

if Events ~= nil and Events.OnGameStart ~= nil then
    pcall(function() Events.OnGameStart.Add(function() S.invalidate("start") end) end)
end

if Events ~= nil and Events.OnCreatePlayer ~= nil then
    pcall(function() Events.OnCreatePlayer.Add(function() S.invalidate("start") end) end)
end
