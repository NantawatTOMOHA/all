-- HF95: 42.23 RC4 storage boundary. No game-file writes or cross-mod storage access.
local S = {}
local warned = {}
local function diagnostic(message)
    local original = TDDUP and TDDUP.Console and TDDUP.Console.originalPrint
    if original then original(message) else print(message) end
end
local function warn(key, err)
    if not warned[key] then
        warned[key] = true
        diagnostic("[TDDUP HF95 Storage] WARN " .. key .. ": " .. tostring(err))
    end
end

-- Vanilla PZAPI.ModOptions:load uses this same read-only GameFile endpoint.
-- Keep the HF94 early parsers (including old option IDs and Sandbox precedence).
-- Never call ModOptions:load/save for other mods, or try to bypass access restrictions.
function S.openOptionsReader()
    local ok, lines = pcall(function()
        if not GameFile or not GameFile.MOD_OPTIONS then return nil end
        local source = GameFile.MOD_OPTIONS:lines()
        if not source then return nil end
        local copy = {}
        for i = 0, source:size() - 1 do
            copy[#copy + 1] = tostring(source:get(i))
        end
        return copy
    end)
    if not ok or not lines then
        warn("ModOptions read unavailable; using existing defaults", lines)
        return nil
    end
    local cursor = 0
    return {
        readLine = function(self) cursor = cursor + 1; return lines[cursor] end,
        close = function(self) end,
    }
end

-- Only diagnostic reports belong here; gameplay save data stays in ModData.
function S.openReportWriter(name)
    local ok, writer = pcall(function()
        if not getModStorage then return nil end
        local storage = getModStorage()
        if not storage then return nil end
        return storage:writer(name)
    end)
    if not ok or not writer then
        warn("Report writer unavailable", writer)
        return nil
    end
    return writer
end

-- Opt-in, disposable storage smoke test. No save data is changed.
function S.testStorage()
    local name = "TDDUP_HF95_RC4_storage_probe.txt"
    local storage, created
    local ok, result = pcall(function()
        storage = getModStorage()
        if not storage then return "storage unavailable" end
        if storage:exists(name) then return "probe exists; remove manually before retry" end
        local w = storage:writer(name)
        if not w then return "writer unavailable" end
        created = true
        local wrote, writeError = pcall(function() w:write("HF95-RC4-storage-probe\n") end)
        local closed, closeError = pcall(function() w:close() end)
        if not wrote or not closed then return tostring(writeError or closeError) end
        local r = storage:reader(name)
        if not r then return "reader unavailable" end
        local read, value = pcall(function() return r:readLine() end)
        local readClosed = pcall(function() r:close() end)
        if not read or not readClosed or value ~= "HF95-RC4-storage-probe" then return "round trip mismatch" end
        return true
    end)
    local cleaned = true
    if created then
        cleaned = pcall(function() storage:delete(name); assert(not storage:exists(name), "probe cleanup failed") end)
    end
    local pass = ok and result == true and cleaned
    diagnostic("[TDDUP HF95 TEST] StorageRoundTrip=" .. (pass and "PASS" or "FAIL") .. " result=" .. tostring(result) .. " cleanup=" .. tostring(cleaned))
    return pass
end

function S.testOptions()
    local reader = S.openOptionsReader()
    if not reader then
        diagnostic("[TDDUP HF95 TEST] ModOptionsRead=FAIL")
        return false
    end
    local count = 0
    while reader:readLine() ~= nil do count = count + 1 end
    reader:close()
    diagnostic("[TDDUP HF95 TEST] ModOptionsRead=PASS lines=" .. tostring(count) .. " (zero may be a fresh profile)")
    return true
end

_G.TDDUP_HF95_TestMigration = function()
    local storageOK = S.testStorage()
    local optionsOK = S.testOptions()
    diagnostic("[TDDUP HF95 TEST] migration smoke test=" .. (storageOK and optionsOK and "PASS" or "FAIL"))
    return storageOK and optionsOK
end
-- Debug-only context option: no persistent tick, no new gameplay action.
if Events and Events.OnFillWorldObjectContextMenu and not S.contextInstalled then
    S.contextInstalled = true
    Events.OnFillWorldObjectContextMenu.Add(function(player, context, worldobjects, test)
        if test or not getDebug or not getDebug() or not context then return end
        context:addOption("Activate Test Build (HF95 Storage)", nil, function()
            TDDUP_HF95_TestMigration()
        end)
    end)
end
return S
