-- HF96 RC4: native actor binary serialization via mod-owned streams.
-- Never call the zero-argument IsoPlayer:save() (it targets map_p.bin).
TDDUP_RC4ActorPersistence = TDDUP_RC4ActorPersistence or {}
local P = TDDUP_RC4ActorPersistence
local STORE = "TDDUP_RC4ActorFiles"
local warnings = {}
local function log(s)
    local p = TDDUP and TDDUP.Console and TDDUP.Console.originalPrint
    if p then p(s) else print(s) end
end
local function warn(key, reason)
    local message = tostring(reason)
    if warnings[key] ~= message then
        warnings[key] = message
        log("[TDDUP HF96 ActorStorage] FAIL " .. tostring(key) .. " reason=" .. message)
    end
    return false, message
end
-- Encode unsafe bytes including dots and percent; no absolute paths/traversal.
-- Escape unsafe bytes and uppercase, including underscore, for Windows-safe distinct names.
local function encode(s)
    return (tostring(s):gsub("[^a-z0-9%-]", function(c) return string.format("_%02x", string.byte(c)) end))
end
local function context(key, create)
    assert(type(key) == "string" and key ~= "", "actor key missing")
    local w = getWorld()
    assert(w and w:getWorld() and w:getWorld() ~= "", "world unavailable")
    local data = ModData.getOrCreate(STORE)
    data.slots = data.slots or {}
    if not data.namespace and create then
        -- Distinguish new games reusing the same save name. Persist with world ModData.
        data.namespace = tostring(getTimestampMs()) .. "-" .. tostring(ZombRand(1000000000))
    end
    if not data.namespace then return nil, nil, nil end
    local path = "actors/" .. encode(w:getGameMode()) .. "/" .. encode(w:getWorld()) .. "/" .. encode(data.namespace) .. "/" .. encode(key)
    local storage = getModStorage("TDDUPMarriageCompanion")
    assert(storage, "mod storage unavailable")
    return storage, data, path
end
local function withStream(stream, fn)
    if not stream then return false, "stream unavailable" end
    local ok, result = pcall(fn, stream)
    local closed, err = pcall(function() stream:close() end)
    if not ok then return false, tostring(result) end
    if not closed then return false, tostring(err) end
    return true, result
end
local function header(storage, path)
    local ok, version = withStream(storage:dataInput(path), function(s) return s:readInt() end)
    -- RC4 IsoPlayer.save(OutputStream) starts with world serialization version 253.
    return ok and tonumber(tostring(version)) == 253, version
end
function P.save(actor, key)
    local ok, result, detail = pcall(function()
        assert(actor and actor.save, "actor save unavailable")
        local storage, data, path = context(key, true)
        local previous = data.slots[key]
        local slot = previous == "a" and "b" or "a"
        local target = path .. "_" .. slot .. ".bin"
        local saved, err = withStream(storage:dataOutput(target), function(s) actor:save(s) end)
        if not saved then return false, err end
        local valid, version = header(storage, target)
        if not valid then return false, "invalid serialized header: " .. tostring(version) end
        data.slots[key] = slot -- Only commit after successful write, close and header readback.
        if not previous then log("[TDDUP HF96 ActorStorage] SAVE PASS key=" .. key .. " version=" .. tostring(version)) end
        return true
    end)
    if not ok or result ~= true then return warn(key, ok and detail or result) end
    warnings[key] = nil
    return true
end
function P.available(key)
    local ok, exists, why = pcall(function()
        local storage, data, path = context(key, false)
        if not storage or not data.slots[key] then return false, "no RC4 actor file recorded" end
        local slot = data.slots[key]
        if slot ~= "a" and slot ~= "b" then return false, "invalid recorded slot" end
        local target = path .. "_" .. slot .. ".bin"
        if not storage:exists(target) then return false, "recorded actor file missing" end
        local valid, version = header(storage, target)
        return valid, valid and nil or "invalid actor header: " .. tostring(version)
    end)
    return ok and exists == true, ok and why or exists
end
function P.load(actor, key)
    local ok, result, detail = pcall(function()
        local available, why = P.available(key)
        if not available then return false, why end
        local storage, data, path = context(key, false)
        local loaded, err = withStream(storage:dataInput(path .. "_" .. data.slots[key] .. ".bin"), function(s) actor:load(s) end)
        if not loaded then return false, err end
        log("[TDDUP HF96 ActorStorage] LOAD PASS key=" .. key)
        return true
    end)
    if not ok or result ~= true then return warn(key, ok and detail or result) end
    warnings[key] = nil
    return true
end
-- Check the actual native spouse file, not just the existence of an API.
function P.testLiveSpouse()
    local wc = WolfCompanion
    local count, pass = 0, true
    for _, actor in ipairs(wc and wc.members or {}) do
        local md = actor:getModData()
        if md and md.wolfCompanionId and not md.wolfCompanionOriginalPlayer then
            count = count + 1
            local ok = P.save(actor, md.wolfCompanionId)
            local available = ok and P.available(md.wolfCompanionId)
            if not available then pass = false end
            log("[TDDUP HF96 TEST] NativeActorSave=" .. (available and "PASS" or "FAIL") .. " id=" .. tostring(md.wolfCompanionId))
        end
    end
    if count == 0 then log("[TDDUP HF96 TEST] NativeActorSave=SKIP no live spouse"); return false end
    return pass
end
TDDUP_HF96_TestActorPersistence = P.testLiveSpouse
if Events and Events.OnFillWorldObjectContextMenu and not P.menuInstalled then
    P.menuInstalled = true
    Events.OnFillWorldObjectContextMenu.Add(function(player, context, worldobjects, test)
        if test or not getDebug or not getDebug() or not context then return end
        context:addOption("Activate Test Build (HF96 Actor Save)", nil, P.testLiveSpouse)
    end)
end
return P
