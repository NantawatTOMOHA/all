RealLimbsWrap = RealLimbsWrap or {}
local W = RealLimbsWrap
W.every = 5000
W.maxErrors = 5
W.maxWraps = 10

W.ours = W.ours or setmetatable({}, { __mode = "k" })
local ours = W.ours
local entries = {}
W.entries = entries
local nextLook, ticking

local function say(e, what)
    print("[RealLimbs] " .. e.name .. ": " .. what)
end

local function fail(e, err)
    e.errors = e.errors + 1
    if e.errors == 1 then say(e, "an error in our part, theirs runs on: " .. tostring(err)) end
    if e.errors >= W.maxErrors and not e.off then
        e.off = true
        say(e, "our part is off for this session after " .. e.errors .. " errors")
    end
end

local function finish(e, a1, a2, a3, ...)
    e.inside = false
    if not e.after or e.off then return ... end
    local ok, first = pcall(e.after, a1, a2, a3, ...)
    if not ok then
        fail(e, first)
        return ...
    end
    if first == nil and select("#", ...) == 0 then return end
    return first, select(2, ...)
end

local function wrapperOf(e, theirs)
    local w
    w = function(...)

        if e.off or (e.inside and w ~= e.current) then return theirs(...) end
        if e.before then
            local ok, err = pcall(e.before, ...)
            if not ok then fail(e, err) end
        end
        e.inside = true
        local a1, a2, a3 = ...
        return finish(e, a1, a2, a3, theirs(...))
    end
    return w
end

local function look(e)
    if e.wraps >= W.maxWraps then return end
    local ok, t = pcall(e.get)
    if not ok or type(t) ~= "table" then return end
    local f = t[e.key]
    if type(f) ~= "function" or ours[f] then return end
    if e.ready and not e.ready() then return end
    local w = wrapperOf(e, f)
    ours[w] = true
    e.current = w
    e.wraps = e.wraps + 1
    t[e.key] = w
    if e.wraps == W.maxWraps then say(e, "wrapped " .. e.wraps .. " times (another mod keeps replacing it): left as it is from now on") end
end

local function lookAll()
    for i = 1, #entries do look(entries[i]) end
end

local function tick()
    local now = getTimestampMs()
    if nextLook and now < nextLook then return end
    nextLook = now + W.every
    lookAll()
end

function W.keep(spec)
    local e = { name = spec.name, get = spec.get, key = spec.key, ready = spec.ready, before = spec.before, after = spec.after,
        errors = 0, wraps = 0, off = false, inside = false }
    entries[#entries + 1] = e
    if not ticking then
        ticking = true
        Events.OnGameStart.Add(lookAll)
        Events.OnTick.Add(tick)
    end
    return e
end

function W.lookNow()
    lookAll()
end

