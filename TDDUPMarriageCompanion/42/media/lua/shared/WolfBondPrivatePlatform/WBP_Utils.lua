require "WolfBondPrivatePlatform/WBP_Config"

WolfBondPrivatePlatform = WolfBondPrivatePlatform or {}
local WBP = WolfBondPrivatePlatform
local U = {}

function U.log(msg)
    if WBP.Config and WBP.Config.Debug == true then
        print("[WolfBondPrivatePlatform] " .. tostring(msg))
    end
end

function U.warn(msg)
    print("[WolfBondPrivatePlatform] " .. tostring(msg))
end

function U.safe(fn, ...)
    if not fn then return false, nil end
    local ok, result = pcall(fn, ...)
    if ok then return true, result end
    if WBP.Config and WBP.Config.Debug then
        print("[WolfBondPrivatePlatform] safe call failed: " .. tostring(result))
    end
    return false, nil
end

-- Numeric values returned from B42 Java methods may be boxed Doubles.
local rawTonumber = tonumber
function U.numberValue(value, fallback)
    if value == nil then return fallback end
    if type(value) == "number" then return value end
    local ok, n = pcall(function() return value + 0 end)
    if ok and n ~= nil then return n end
    ok, n = pcall(function() return rawTonumber(tostring(value)) end)
    if ok and n ~= nil then return n end
    return fallback
end

function U.nowMs()
    if getTimestampMs then
        local ok, value = pcall(getTimestampMs)
        if ok then
            local n = U.numberValue(value)
            if n ~= nil then return n end
        end
    end
    if getTimestamp then
        local ok, value = pcall(getTimestamp)
        if ok then
            local n = U.numberValue(value)
            if n ~= nil then return n * 1000 end
        end
    end
    if os and os.time then return os.time() * 1000 end
    return 0
end

function U.rand(max)
    max = U.numberValue(max, 1)
    if max <= 1 then return 1 end
    if ZombRand then
        local ok, value = pcall(function() return ZombRand(max) end)
        if ok then
            local n = U.numberValue(value)
            if n ~= nil then return n + 1 end
        end
    end
    return math.random(1, max)
end

function U.randomBetween(lo, hi)
    lo = U.numberValue(lo, 1)
    hi = U.numberValue(hi, lo)
    if hi < lo then hi = lo end
    return lo + U.rand(hi - lo + 1) - 1
end

function U.actorKey(actor)
    if not actor then return "nil" end
    local ok, v = U.safe(function() if actor.getOnlineID then return actor:getOnlineID() end end)
    if ok and v ~= nil then return "online:" .. tostring(v) end
    ok, v = U.safe(function() if actor.getID then return actor:getID() end end)
    if ok and v ~= nil then return "id:" .. tostring(v) end
    return tostring(actor)
end

function U.actorName(actor, fallback)
    fallback = fallback or "love"
    if not actor then return fallback end
    if actor.getDescriptor then
        local ok, desc = U.safe(function() return actor:getDescriptor() end)
        if ok and desc then
            local ok2, name = U.safe(function() if desc.getForename then return desc:getForename() end end)
            if ok2 and name and tostring(name) ~= "" then return tostring(name) end
        end
    end
    if actor.getUsername then
        local ok, name = U.safe(function() return actor:getUsername() end)
        if ok and name and tostring(name) ~= "" then return tostring(name) end
    end
    return fallback
end

function U.md(actor)
    if actor and actor.getModData then
        local ok, data = U.safe(function() return actor:getModData() end)
        if ok then return data end
    end
    return nil
end

function U.fullType(item)
    if not item then return "" end
    if item.getFullType then
        local ok, ft = U.safe(function() return item:getFullType() end)
        if ok and ft then return tostring(ft) end
    end
    return ""
end

function U.itemType(item)
    if not item then return "" end
    if item.getType then
        local ok, t = U.safe(function() return item:getType() end)
        if ok and t then return tostring(t) end
    end
    local ft = U.fullType(item)
    local dot = string.find(ft, "%.")
    if dot then return string.sub(ft, dot + 1) end
    return ft
end

function U.itemName(item)
    if not item then return "item" end
    if item.getDisplayName then
        local ok, n = U.safe(function() return item:getDisplayName() end)
        if ok and n then return tostring(n) end
    end
    if item.getName then
        local ok, n = U.safe(function() return item:getName() end)
        if ok and n then return tostring(n) end
    end
    local ft = U.fullType(item)
    if ft ~= "" then return ft end
    return "item"
end

function U.isFemale(actor)
    if actor and actor.isFemale then
        local ok, v = U.safe(function() return actor:isFemale() end)
        if ok then return v == true end
    end
    return false
end

function U.say(actor, text)
    if not actor or not text or text == "" then return false end
    text = tostring(text)
    -- v0.2: prefer WolfBond paired-dialogue subtitles/chatterbox renderer.
    -- Direct Say() can appear over the active player instead of the intended spouse.
    if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
        local ok, result = pcall(function() return WolfBond.PairedDialogue.say(actor, text, nil) end)
        if ok and result ~= false then return true end
    end
    if actor.Say then
        local ok = pcall(function() actor:Say(text) end)
        return ok == true
    end
    return false
end

function U.getSceneActions(action)
    local result = {}
    if action and action.otherActions and #action.otherActions > 0 then
        for i = 1, #action.otherActions do
            if action.otherActions[i] then result[#result + 1] = action.otherActions[i] end
        end
    elseif action then
        result[1] = action
    end
    return result
end

function U.getActors(action)
    local actors, seen = {}, {}
    local actions = U.getSceneActions(action)
    for i=1,#actions do
        local actor = actions[i] and actions[i].character
        if actor then
            local key = U.actorKey(actor)
            if not seen[key] then
                seen[key] = true
                actors[#actors + 1] = actor
            end
        end
    end
    return actors
end

function U.firstMale(actors)
    for i=1,#(actors or {}) do
        if not U.isFemale(actors[i]) then return actors[i] end
    end
    return nil
end

function U.firstFemale(actors)
    for i=1,#(actors or {}) do
        if U.isFemale(actors[i]) then return actors[i] end
    end
    return nil
end

WBP.Utils = U
return U
