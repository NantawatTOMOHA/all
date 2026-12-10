-- Read-only startup inventory. Error attribution is performed by the companion
-- analyzer because engine-reported callback failures are outside this mod's
-- protected callback boundary.

local function pzMPRLog(message)
    print("[PZModProblemReporter] " .. tostring(message))
end

local function pzMPRRecordActiveMods()
    pzMPRLog("STARTUP_INVENTORY_BEGIN")
    local ok, activeMods = pcall(function() return getActivatedMods() end)

    if not ok or activeMods == nil then
        pzMPRLog("ACTIVE_MOD_INVENTORY_UNAVAILABLE")
        pzMPRLog("STARTUP_INVENTORY_END")
        return
    end

    local countOk, count = pcall(function() return activeMods:size() end)
    if not countOk or type(count) ~= "number" then
        pzMPRLog("ACTIVE_MOD_INVENTORY_UNAVAILABLE_COLLECTION_API")
        pzMPRLog("STARTUP_INVENTORY_END")
        return
    end

    pzMPRLog("ACTIVE_MOD_COUNT=" .. tostring(count))
    for index = 0, count - 1 do
        local itemOk, modId = pcall(function() return activeMods:get(index) end)
        if itemOk and modId ~= nil then
            pzMPRLog("ACTIVE_MOD_ID=" .. tostring(modId))
        else
            pzMPRLog("ACTIVE_MOD_ID_READ_FAILED_INDEX=" .. tostring(index))
        end
    end
    pzMPRLog("STARTUP_INVENTORY_END")
end

if Events and Events.OnGameStart then
    Events.OnGameStart.Add(pzMPRRecordActiveMods)
else
    pzMPRLog("OnGameStart_EVENT_UNAVAILABLE")
end
