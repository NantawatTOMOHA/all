-- Viewpoint Mod Diagnostic 1.1
-- Read-only companion. Does not patch Viewpoint.jar or alter zombie/NPC/A-Life behavior.
-- Best-effort console monitor: captures Viewpoint Java crash evidence while the game is
-- still running. It cannot catch a JVM/process crash after the process has already exited.

ViewpointModDiagnostic = ViewpointModDiagnostic or {}
local D = ViewpointModDiagnostic
D.VERSION = "1.1.0"
D._written = false
D._crashCaptured = false
D._ticks = 0
D.SCAN_INTERVAL_TICKS = 900 -- 15 seconds at 60 ticks/sec; avoids per-frame file I/O
D.MAX_LOG_LINES = 30000
D.CONTEXT_LINES = 24

local function safeString(value)
    local ok, result = pcall(tostring, value)
    return ok and result or "<unprintable>"
end

local function writeReport(lines, filename)
    filename = filename or "ViewpointModDiagnostic.txt"
    local ok, writer = pcall(getFileWriter, filename, true, false)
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

local function appendModsAndOwners(lines)
    lines[#lines + 1] = ""
    lines[#lines + 1] = "=== Activated Mods (IDs; not Workshop IDs) ==="
    local mods = getModIds()
    lines[#lines + 1] = "Count: " .. #mods
    for _, id in ipairs(mods) do lines[#lines + 1] = id end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "=== Current Lua Global Function Owners ==="
    local owners = getLuaOwners()
    lines[#lines + 1] = "Count: " .. #owners
    for _, owner in ipairs(owners) do lines[#lines + 1] = owner end
end

function D.run(reason)
    local coreVersion = "unknown"
    pcall(function()
        local core = getCore()
        if core and core.getVersionNumber then coreVersion = core:getVersionNumber() end
    end)

    local lines = {
        "=== Viewpoint Mod Diagnostic " .. D.VERSION .. " ===",
        "Reason: " .. safeString(reason or "manual/startup"),
        "Timestamp: " .. safeString(os and os.date and os.date("%Y-%m-%d %H:%M:%S") or "unavailable"),
        "Game build: " .. safeString(coreVersion),
        "Mode: " .. safeString(isServer and (isServer() and "server" or "client/single-player") or "unknown")
    }
    appendModsAndOwners(lines)
    lines[#lines + 1] = ""
    lines[#lines + 1] = "=== Attribution Limits ==="
    lines[#lines + 1] = "An active mod is not automatically a culprit."
    lines[#lines + 1] = "Exact asset ownership requires a matching asset path/override record."
    lines[#lines + 1] = "Lua cannot inspect private Java fields such as BakedPoses.skins/modelData."
    lines[#lines + 1] = "No zombie, NPC, animation, or A-Life systems are disabled or modified."
    local ok = writeReport(lines)
    if ok then print("[ViewpointModDiagnostic] Startup report written.") end
    return ok
end

local function containsViewpointCrash(line)
    if not line then return false end
    local s = string.lower(line)
    return (s:find("bakedposes", 1, true) ~= nil)
        or (s:find("viewpoint.models", 1, true) ~= nil)
        or (s:find("characterrate", 1, true) ~= nil)
        or (s:find("modelcapture", 1, true) ~= nil)
end

local function extractWorkshopIds(lines)
    local found, seen = {}, {}
    for _, line in ipairs(lines) do
        for id in line:gmatch("[Ww]orkshop[/\\]content[/\\]108600[/\\](%d+)") do
            if not seen[id] then
                seen[id] = true
                found[#found + 1] = id
            end
        end
        for id in line:gmatch("workshop.content.108600.(%d+)") do
            if not seen[id] then
                seen[id] = true
                found[#found + 1] = id
            end
        end
    end
    table.sort(found)
    return found
end

local function scanConsole()
    if D._crashCaptured or type(getFileReader) ~= "function" then return end
    local ok, reader = pcall(getFileReader, "console.txt", false)
    if not ok or not reader then return end

    local lines, hitAt = {}, nil
    local readOK = pcall(function()
        local n = 0
        while n < D.MAX_LOG_LINES do
            local line = reader:readLine()
            if line == nil then break end
            n = n + 1
            lines[#lines + 1] = safeString(line)
            if containsViewpointCrash(line) then hitAt = #lines end
        end
    end)
    pcall(function() reader:close() end)
    if not readOK or not hitAt then return end

    -- Require a Java/Lua exception marker as well as a Viewpoint stack marker to reduce
    -- false positives from ordinary log messages mentioning these class names.
    local hasException = false
    for _, line in ipairs(lines) do
        local s = string.lower(line)
        if s:find("exception", 1, true) or s:find("error", 1, true)
            or s:find("attempted index", 1, true) then
            hasException = true
            break
        end
    end
    if not hasException then return end

    local first = math.max(1, hitAt - D.CONTEXT_LINES)
    local last = math.min(#lines, hitAt + D.CONTEXT_LINES)
    local evidence = {}
    for i = first, last do evidence[#evidence + 1] = lines[i] end

    local report = {
        "=== Viewpoint Crash Capture " .. D.VERSION .. " ===",
        "Timestamp: " .. safeString(os and os.date and os.date("%Y-%m-%d %H:%M:%S") or "unavailable"),
        "Detected in console.txt while game was running.",
        "Detection is best-effort; a hard JVM/process termination may prevent capture.",
        "",
        "=== Relevant Console Context ==="
    }
    for _, line in ipairs(evidence) do report[#report + 1] = line end

    local ids = extractWorkshopIds(evidence)
    report[#report + 1] = ""
    report[#report + 1] = "=== Workshop IDs explicitly present in captured stack/path ==="
    if #ids == 0 then
        report[#report + 1] = "None found. No mod can be attributed from this stack alone."
    else
        for _, id in ipairs(ids) do report[#report + 1] = id end
    end
    report[#report + 1] = ""
    report[#report + 1] = "=== Active Mods at capture time (IDs, not proven culprits) ==="
    for _, id in ipairs(getModIds()) do report[#report + 1] = id end
    report[#report + 1] = ""
    report[#report + 1] = "Attribution: UNCONFIRMED unless a Workshop path is explicitly present above."
    report[#report + 1] = "A BakedPoses array-bounds failure does not by itself identify the asset owner."
    report[#report + 1] = "Private Java state and asset override provenance are not accessible to this Lua companion."

    if writeReport(report, "ViewpointCrashReport.txt") then
        D._crashCaptured = true
        print("[ViewpointModDiagnostic] Viewpoint-related exception captured: ViewpointCrashReport.txt")
    end
end

local function onGameStart()
    if not D._written then
        D._written = true
        D.run("OnGameStart")
    end
end

local function onTick()
    if D._crashCaptured then return end
    D._ticks = D._ticks + 1
    if D._ticks >= D.SCAN_INTERVAL_TICKS then
        D._ticks = 0
        local ok, err = pcall(scanConsole)
        if not ok then print("[ViewpointModDiagnostic] console scan failed: " .. safeString(err)) end
    end
end

Events.OnGameStart.Add(onGameStart)
Events.OnTick.Add(onTick)
print("[ViewpointModDiagnostic] Loaded. Startup audit + best-effort Viewpoint console crash monitor enabled.")
