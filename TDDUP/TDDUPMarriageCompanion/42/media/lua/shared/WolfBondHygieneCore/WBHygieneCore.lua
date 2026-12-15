pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_Core")

WolfBondHygieneCore = WolfBondHygieneCore or {}
local H = WolfBondHygieneCore
H.VERSION = H.VERSION or "v0.3-tdddup-mood-arc-safe-shim"

local function safe(fn, fallback)
    local ok, result = pcall(fn)
    if ok and result ~= nil then return result end
    return fallback
end

local function clamp(v,a,b)
    v = tonumber(v) or 0
    if v < (a or 0) then return a or 0 end
    if v > (b or 100) then return b or 100 end
    return v
end

local function root(actor)
    local md = actor and actor.getModData and safe(function() return actor:getModData() end, nil) or nil
    if type(md) ~= "table" then return nil end
    md.WolfBondHygiene = md.WolfBondHygiene or {}
    return md.WolfBondHygiene
end

function H.Get(actor)
    local r = root(actor)
    if not r then return { body = 70, hands = 70, oral = 70 } end
    r.body = clamp(r.body or r.bodyHygiene or 70, 0, 100)
    r.hands = clamp(r.hands or r.handHygiene or 70, 0, 100)
    r.oral = clamp(r.oral or r.oralHygiene or 70, 0, 100)
    return r
end

function H.Apply(actor, delta, reason)
    local r = H.Get(actor)
    delta = delta or {}
    if delta.body then r.body = clamp(r.body + tonumber(delta.body), 0, 100) end
    if delta.hands then r.hands = clamp(r.hands + tonumber(delta.hands), 0, 100) end
    if delta.oral then r.oral = clamp(r.oral + tonumber(delta.oral), 0, 100) end
    r.lastReason = tostring(reason or "apply")
    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.AddSignal then
        local avg = (r.body + r.hands + r.oral) / 3
        pcall(function() TDDUP.MoodArc.AddSignal(actor, "attraction", (avg - 70) * 0.02, "hygiene_refresh", "WolfBondHygieneCoreShim") end)
    end
    return r
end

function H.Status(actor)
    local r = actor and H.Get(actor) or nil
    return { loaded = true, version = H.VERSION, body = r and r.body or nil, hands = r and r.hands or nil, oral = r and r.oral or nil }
end

print("[WolfBondHygieneCore] safe shim loaded " .. tostring(H.VERSION))
return H
