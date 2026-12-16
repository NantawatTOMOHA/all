pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_Core")

WolfBondWellnessCore = WolfBondWellnessCore or {}
local W = WolfBondWellnessCore
W.VERSION = W.VERSION or "v0.3-tdddup-mood-arc-safe-shim"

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
    md.WolfBondWellness = md.WolfBondWellness or {}
    return md.WolfBondWellness
end

function W.RecordCalm(actor, amount, reason)
    local r = root(actor)
    if not r then return false end
    r.calm = clamp((tonumber(r.calm) or 50) + (tonumber(amount) or 1), 0, 100)
    r.lastReason = tostring(reason or "calm")
    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.AddSignal then
        pcall(function() TDDUP.MoodArc.AddSignal(actor, "comfort", tonumber(amount) or 1, reason or "wellness_calm", "WolfBondWellnessCoreShim") end)
    end
    return true, r.calm
end

function W.RecordStress(actor, amount, reason)
    local r = root(actor)
    if not r then return false end
    r.stress = clamp((tonumber(r.stress) or 0) + (tonumber(amount) or 1), 0, 100)
    r.lastReason = tostring(reason or "stress")
    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.AddSignal then
        pcall(function() TDDUP.MoodArc.AddSignal(actor, "familyStress", tonumber(amount) or 1, reason or "wellness_stress", "WolfBondWellnessCoreShim") end)
    end
    return true, r.stress
end

function W.Status(actor)
    local r = root(actor)
    return { loaded = true, version = W.VERSION, calm = r and r.calm or nil, stress = r and r.stress or nil }
end

print("[WolfBondWellnessCore] safe shim loaded " .. tostring(W.VERSION))
return W
