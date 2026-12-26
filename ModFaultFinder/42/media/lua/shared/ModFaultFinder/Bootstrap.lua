-- Mod Fault Finder - B42.22.2
-- Read-only startup inventory. Does not patch callbacks, alter saves, or change gameplay.
local MFF = {}

local function log(message)
    print("[ModFaultFinder] " .. tostring(message))
end

local function dumpActiveMods()
    log("BEGIN_ACTIVE_MODS")
    if type(getActivatedMods) ~= "function" then
        log("ACTIVE_MOD_API_UNAVAILABLE")
        log("END_ACTIVE_MODS")
        return
    end

    local ok, mods = pcall(getActivatedMods)
    if not ok or mods == nil then
        log("ACTIVE_MOD_ENUMERATION_FAILED: " .. tostring(mods))
        log("END_ACTIVE_MODS")
        return
    end

    local count = 0
    local sizeOk, size = pcall(function() return mods:size() end)
    if sizeOk and type(size) == "number" then
        for i = 0, size - 1 do
            local itemOk, modId = pcall(function() return mods:get(i) end)
            if itemOk and modId ~= nil then
                count = count + 1
                log("ACTIVE_MOD id=" .. tostring(modId))
            end
        end
    else
        log("ACTIVE_MOD_LIST_FORMAT_UNKNOWN")
    end

    log("ACTIVE_MOD_COUNT=" .. tostring(count))
    log("END_ACTIVE_MODS")
end

MFF.dumpActiveMods = dumpActiveMods
_G.ModFaultFinder = MFF

local function onGameBoot()
    local version = "unknown"
    if getCore then
        local ok, core = pcall(getCore)
        if ok and core then
            local vOk, v = pcall(function() return core:getVersion() end)
            if vOk and v then version = tostring(v) end
        end
    end
    log("BOOT gameVersion=" .. version)
    dumpActiveMods()
    log("LOG_ANALYZER=tools/Find-PZModFaults.ps1")
end

if Events and Events.OnGameBoot and Events.OnGameBoot.Add then
    Events.OnGameBoot.Add(onGameBoot)
else
    log("OnGameBoot_EVENT_UNAVAILABLE")
end
