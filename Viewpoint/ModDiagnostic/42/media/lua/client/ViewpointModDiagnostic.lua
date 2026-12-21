-- Viewpoint Mod Diagnostic 1.0
-- Read-only companion. Does not patch Viewpoint.jar or modify NPC/A-Life behavior.

ViewpointModDiagnostic = ViewpointModDiagnostic or {}
local D = ViewpointModDiagnostic
D.VERSION = "1.0.0"
D._written = false

local function safeString(value)
    local ok, result = pcall(tostring, value)
    return ok and result or "<unprintable>"
end

local function writeReport(lines)
    local ok, writer = pcall(getFileWriter, "ViewpointModDiagnostic.txt", true, false)
    if not ok or not writer then
        print("[ViewpointModDiagnostic] ERROR: cannot open report writer: " .. safeString(writer))
        return false
    end
    for _, line in ipairs(lines) do
        pcall(function() writer:write(line .. "\n") end)
    end
    pcall(function() writer:close() end)
    return true
end

local function getModIds()
    local rows = {}
    local ok, active = pcall(getActivatedMods)
    if not ok or not active then
        rows[#rows + 1] = "Activated mod list unavailable: " .. safeString(active)
        return rows
    end
    local ok2, mods = pcall(function() return active:getMods() end)
    if not ok2 or not mods then
        rows[#rows + 1] = "Activated mod collection unavailable: " .. safeString(mods)
        return rows
    end
    local ok3, count = pcall(function() return mods:size() end)
    if not ok3 then
        rows[#rows + 1] = "Could not read activated mod count: " .. safeString(count)
        return rows
    end
    for i = 0, math.min(count - 1, 5000) do
        local got, id = pcall(function() return mods:get(i) end)
        if got then rows[#rows + 1] = safeString(id) end
    end
    table.sort(rows)
    return rows
end

local function getLuaOwners()
    local owners = {}
    if not debug or not debug.getinfo then
        return { "Lua debug.getinfo unavailable; function ownership scan skipped." }
    end
    for name, value in pairs(_G) do
        if type(value) == "function" then
            local ok, info = pcall(debug.getinfo, value, "S")
            if ok and info and info.source then
                local source = tostring(info.source)
                if source:find("Viewpoint", 1, true)
                    or source:find("mods/", 1, true)
                    or source:find("workshop", 1, true) then
                    owners[#owners + 1] = safeString(name) .. " <- " .. source
                end
            end
        end
    end
    table.sort(owners)
    return owners
end

function D.run(reason)
    local lines = {
        "=== Viewpoint Mod Diagnostic " .. D.VERSION .. " ===",
        "Reason: " .. safeString(reason or "manual/startup"),
        "Timestamp: " .. safeString(os and os.date and os.date("%Y-%m-%d %H:%M:%S") or "unavailable"),
        "Game build: " .. safeString(getCore and getCore().getVersionNumber and getCore():getVersionNumber() or "unknown"),
        "Mode: " .. safeString(isServer and (isServer() and "server" or "client/single-player") or "unknown"),
        "",
        "=== Activated Mods (IDs) ==="
    }

    local mods = getModIds()
    lines[#lines + 1] = "Count: " .. #mods
    for _, id in ipairs(mods) do lines[#lines + 1] = id end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "=== Current Lua Global Function Owners ==="
    local owners = getLuaOwners()
    lines[#lines + 1] = "Count: " .. #owners
    for _, owner in ipairs(owners) do lines[#lines + 1] = owner end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "=== Runtime Safety ==="
    lines[#lines + 1] = "Diagnostic is read-only; no NPC, zombie, animation, or A-Life systems are disabled."
    lines[#lines + 1] = "This Lua report cannot inspect private Java fields inside Viewpoint.jar."
    lines[#lines + 1] = "BakedPoses.skins/modelData bounds require matching Java instrumentation/source and are NOT claimed as tested."

    local ok = writeReport(lines)
    if ok then
        print("[ViewpointModDiagnostic] Report written: Zomboid/ Lua output file ViewpointModDiagnostic.txt")
    end
    return ok
end

local function onGameStart()
    if D._written then return end
    D._written = true
    D.run("OnGameStart")
end

Events.OnGameStart.Add(onGameStart)
print("[ViewpointModDiagnostic] Loaded. Read-only startup report will be generated.")
