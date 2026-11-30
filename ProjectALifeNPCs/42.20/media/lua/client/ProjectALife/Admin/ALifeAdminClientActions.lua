require "ProjectALife/Admin/ALifeAdminConsole"
require "ProjectALife/Driving/ALifeCarsTool"

ProjectALife = ProjectALife or {}

local Client = { handlers = {}, metaLocal = { gunfire = true, heli = true, ambience = true, military = true, opener = true, trainer = true } }
ProjectALife.AdminClientActions = Client

function Client.say(playerNum, text)
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(playerNum or 0) or nil
    if player ~= nil and ProjectALife.Notice ~= nil and ProjectALife.Notice.line("system", text, "info") then return end
    if player ~= nil and type(player.Say) == "function" then player:Say(text) end
end

function Client.position(playerNum)
    local state = ProjectALife.AdminConsole.player(playerNum)
    if state.target ~= nil then return state.target end
    return ProjectALife.AdminConsole.playerOrigin(playerNum)
end

function Client.run(spec, playerNum, window)
    local console = ProjectALife.AdminConsole
    local name, argument = string.match(tostring(spec.client), "^([%w_]+):?(.*)$")
    local handler = name ~= nil and Client.handlers[name] or nil
    if handler == nil then
        console.log(playerNum, "No client handler for " .. tostring(spec.client), "error")
        return false
    end
    local ok, result = pcall(handler, playerNum, window, argument, spec)
    if not ok then
        console.metrics.errors = console.metrics.errors + 1
        console.log(playerNum, spec.label .. " failed: " .. tostring(result), "error")
        return false
    end
    return result ~= false
end

function Client.metaFallback(arguments)
    if type(arguments) ~= "table" or arguments.ok == true then return false end
    local kind = arguments.kind
    if Client.metaLocal[kind] ~= true then return false end
    local meta = ProjectALife.MetaClient
    if meta == nil or type(meta.debugPlay) ~= "function" then return false end
    return meta.debugPlay(kind) == true
end

Client.handlers.spawnNow = function(playerNum)
    ProjectALife.AdminConsole.spawn(playerNum)
end

Client.handlers.spawnPreview = function(playerNum)
    ProjectALife.AdminConsole.preview(playerNum)
end

Client.handlers.spawnUndoLast = function(playerNum)
    ProjectALife.AdminConsole.undo(playerNum)
end

Client.handlers.spawnUndoAll = function(playerNum)
    ProjectALife.AdminConsole.undoAll(playerNum)
end

Client.handlers.spawnPreset = function(playerNum, window, argument)
    local console = ProjectALife.AdminConsole
    local state = console.player(playerNum)
    local spec = ProjectALife.SpawnPlan.quick(argument, state.spec, console.planContext(playerNum, state))
    if spec == nil then
        console.log(playerNum, "Unknown preset " .. tostring(argument), "error")
        return false
    end
    state.spec = spec
    state.preview = nil
    console.markDirty(playerNum)
    if window ~= nil and type(window.showTab) == "function" then window:showTab("spawn") end
    if window ~= nil and type(window.refreshSpawn) == "function" then window:refreshSpawn() end
    console.log(playerNum, "Preset loaded: " .. ProjectALife.SpawnPlan.summary(spec, nil))
    return true
end

Client.handlers.openClassic = function(playerNum)
    local console = ProjectALife.AdminConsole
    local state = console.player(playerNum)
    console.openClassic(playerNum, state.target, nil, nil)
end

Client.handlers.quickSpawn = function(playerNum)
    local quick = ProjectALife.UI2QuickSpawn
    if quick == nil then
        ProjectALife.AdminConsole.log(playerNum, "The quick spawn window is not part of this build.", "error")
        return false
    end
    local state = ProjectALife.AdminConsole.player(playerNum)
    return quick.open(playerNum, state.target) ~= nil
end

Client.handlers.openSquadMap = function(playerNum)
    local squadMap = ProjectALife.SquadMap
    if squadMap ~= nil and type(squadMap.show) == "function" then squadMap.show(playerNum) end
end

Client.handlers.toggleArrows = function(playerNum)
    local compass = ProjectALife.EncounterCompass
    if compass ~= nil and type(compass.toggle) == "function" then compass.toggle(playerNum) end
end

Client.handlers.openStatus = function(playerNum)
    if type(ALifeStatusWindow) == "table" and type(ALifeStatusWindow.toggle) == "function" then
        ALifeStatusWindow.toggle(playerNum)
    end
end

Client.handlers.doctorRun = function(playerNum)
    local console, doctor = ProjectALife.AdminConsole, ProjectALife.SpawnDoctor
    if doctor == nil then
        console.log(playerNum, "The NPC check is not part of this build.", "error")
        return
    end
    local store = ProjectALife.StatusStore
    if store ~= nil and type(getSpecificPlayer) == "function" then store.request(getSpecificPlayer(playerNum or 0)) end
    local findings = doctor.run()
    if #findings == 0 then console.log(playerNum, "NPC check: nothing blocks spawns.") end
    for _, finding in ipairs(findings) do
        local kind = finding.level == "blocker" and "error" or (finding.level == "limit" and "warning" or nil)
        console.log(playerNum, "NPC check: " .. finding.text .. ". " .. finding.fix, kind)
    end
    if type(ALifeStatusWindow) == "table" and ALifeStatusWindow.instance == nil then Client.handlers.openStatus(playerNum) end
end

Client.handlers.meta = function(playerNum, window, kind)
    ProjectALife.AdminConsole.send(playerNum, "debugMetaEvent", { kind = kind })
    ProjectALife.AdminConsole.log(playerNum, "Meta event " .. tostring(kind) .. " requested.")
end

Client.handlers.whizTest = function(playerNum)
    local whiz = ProjectALife.Whiz
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(playerNum or 0) or nil
    if whiz == nil or type(whiz.testCue) ~= "function" then
        ProjectALife.AdminConsole.log(playerNum, "The whiz module is not part of this build.", "error")
        return false
    end
    local ok, text = whiz.testCue(player)
    if ok then ProjectALife.AdminConsole.log(playerNum, text)
    else ProjectALife.AdminConsole.log(playerNum, text, "error") end
    return ok
end

Client.handlers.silenceAudio = function(playerNum)
    local stopped = 0
    local meta = ProjectALife.MetaClient
    if meta ~= nil and type(meta.reset) == "function" then
        stopped = stopped + #(meta.active or {})
        meta.reset()
    end
    local support = ProjectALife.SupportClient
    if support ~= nil then
        if support.heli ~= nil then stopped = stopped + 1 end
        if type(support.reset) == "function" then support.reset()
        elseif type(support.stopHeli) == "function" then support.stopHeli() end
    end
    local raid = ProjectALife.RaidClient
    if raid ~= nil and type(raid.reset) == "function" then raid.reset() end
    ProjectALife.AdminConsole.log(playerNum, "World audio silenced (" .. tostring(stopped) .. ").")
end

Client.handlers.deleteOutpost = function(playerNum)
    local at = Client.position(playerNum)
    if at == nil then return false end
    ProjectALife.AdminConsole.send(playerNum, "debugOutpostDelete", { x = at.x, y = at.y, reach = 60 })
    ProjectALife.AdminConsole.log(playerNum, "Deleting the nearest outpost...")
end

Client.handlers.purgeRadius = function(playerNum, window, argument)
    local at = Client.position(playerNum)
    local radius = tonumber(argument)
    if at == nil or radius == nil then return false end
    ProjectALife.AdminConsole.send(playerNum, "debugPurgeActors", { radius = radius, x = at.x, y = at.y })
    ProjectALife.AdminConsole.log(playerNum, "Removing NPCs within " .. tostring(radius) .. " tiles...")
end

Client.handlers.visitTrigger = function(playerNum)
    local console = ProjectALife.AdminConsole
    local state = console.player(playerNum)
    if type(state.visitEvent) ~= "string" then
        console.log(playerNum, "Pick a visit type in the WORLD tab first.", "warning")
        return false
    end
    local at = Client.position(playerNum)
    console.send(playerNum, "debugSafehouse", { action = "trigger", event = state.visitEvent,
        at = at ~= nil and { x = at.x, y = at.y, z = at.z } or nil })
    console.log(playerNum, "Triggering " .. state.visitEvent .. "...")
end

Client.handlers.toggleRecorder = function(playerNum)
    local prefs = ProjectALife.MenuPrefs
    if prefs == nil then return false end
    local on = prefs.toggleRecorder()
    local rules = ProjectALife.MenuRules
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(playerNum) or nil
    if rules ~= nil and type(rules.apply) == "function" then rules.apply(player) end
    ProjectALife.AdminConsole.log(playerNum, "Flight recorder " .. (on and "on" or "off") .. ".")
end

Client.handlers.perfReport = function(playerNum)
    local console = ProjectALife.AdminConsole
    local profiler = ProjectALife.Profiler
    if profiler == nil or type(profiler.dump) ~= "function" then
        console.log(playerNum, "The profiler is not part of this build.", "warning")
        return false
    end
    local wasOn = profiler.on == true
    profiler.hold("report", 125000)
    local extra = {}
    local snapshot = console.snapshot
    local diagnostics = type(snapshot) == "table" and snapshot.diagnostics or nil
    local server = type(diagnostics) == "table" and diagnostics.perf or nil
    if type(server) == "table" and server.side == "server" then
        extra[#extra + 1] = "server profiler " .. (server.on == true and "on" or "off") .. " (last Refresh): "
            .. tostring(server.text or "no full window yet")
    end
    profiler.dump(extra)
    console.requestSnapshot(playerNum, "diagnostics", true)
    console.log(playerNum, "Performance report written to console.txt. "
        .. (wasOn and "Send that file." or "Timing started: press again in about a minute, then send console.txt."))
    return true
end

Client.handlers.cycleVerbosity = function(playerNum)
    local name = ProjectALife.AdminPrefs.cycleVerbosity()
    ProjectALife.AdminConsole.log(playerNum, "Log verbosity: " .. name)
end

Client.handlers.copyReport = function(playerNum, window)
    local text = window ~= nil and type(window.reportText) == "function" and window:reportText() or ""
    if text == "" then
        ProjectALife.AdminConsole.log(playerNum, "This tab has no report to copy.", "warning")
        return false
    end
    if type(Clipboard) ~= "table" or type(Clipboard.setClipboard) ~= "function" then
        ProjectALife.AdminConsole.log(playerNum, "The clipboard is not available.", "error")
        return false
    end
    Clipboard.setClipboard(text)
    ProjectALife.AdminConsole.log(playerNum, "Copied " .. tostring(#text) .. " characters.")
end

Client.handlers.diagnosticsOff = function(playerNum)
    local prefs = ProjectALife.MenuPrefs
    if prefs == nil then return false end
    prefs.setDiagnostics(false)
    local rules = ProjectALife.MenuRules
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(playerNum) or nil
    if rules ~= nil and type(rules.apply) == "function" then rules.apply(player) end
    ProjectALife.AdminConsole.closeAll()
end

Client.handlers.copySettings = function(playerNum, window)
    local tab = ProjectALife.AdminSettingsTab
    if tab == nil or type(tab.changedText) ~= "function" then return false end
    local text = tab.changedText(playerNum)
    if type(Clipboard) ~= "table" or type(Clipboard.setClipboard) ~= "function" then
        ProjectALife.AdminConsole.log(playerNum, "The clipboard is not available.", "error")
        return false
    end
    Clipboard.setClipboard(text)
    ProjectALife.AdminConsole.log(playerNum, "Copied the changed settings (" .. tostring(#text) .. " characters).")
end

Client.handlers.refreshSettings = function(playerNum, window)
    local tab = ProjectALife.AdminSettingsTab
    if tab ~= nil and type(tab.refresh) == "function" then tab.refresh(window) end
end

Client.handlers.cleanupOpen = function(playerNum, window)
    local console = ProjectALife.AdminConsole
    local tab = console.tab("cleanup")
    if tab == nil or type(tab.launcher) ~= "function" then
        console.log(playerNum, "The cleanup tool is not installed in this build.", "warning")
        return false
    end
    tab.launcher(playerNum, window)
end

function Client.carDone(playerNum, ok, detail, text)
    local console = ProjectALife.AdminConsole
    local tab = ProjectALife.AdminCarsTab
    if ok then
        console.log(playerNum, text)
    else
        local why = tab ~= nil and tab.why(detail) or tostring(detail)
        console.log(playerNum, "Cars: " .. why, "error")
    end
    if tab ~= nil then tab.refresh(playerNum) end
    return ok == true
end

function Client.carName(entry)
    return "Car " .. tostring(entry.id) .. " (" .. tostring(entry.name) .. ")"
end

Client.handlers.carSpawn = function(playerNum)
    local tool = ProjectALife.CarsTool
    local built = ProjectALife.AdminConsole.spawn(playerNum, tool.spec(playerNum))
    if type(built) == "table" and built.ok == true then tool.metrics.spawned = tool.metrics.spawned + 1 end
    return type(built) == "table" and built.ok == true
end

Client.handlers.carToMe = function(playerNum)
    local ok, entry = ProjectALife.CarsTool.toMe(playerNum)
    return Client.carDone(playerNum, ok, entry, ok and (Client.carName(entry) .. " is driving to you.") or nil)
end

Client.handlers.carToSpot = function(playerNum)
    local armed = ProjectALife.CarsTool.arm(playerNum)
    ProjectALife.AdminConsole.log(playerNum, armed and "Right-click a square on the ground and choose Send the car here."
        or "Pick cancelled.")
    if ProjectALife.AdminCarsTab ~= nil then ProjectALife.AdminCarsTab.refresh(playerNum) end
    return true
end

Client.handlers.carLoop = function(playerNum)
    local ok, entry, points = ProjectALife.CarsTool.loop(playerNum)
    return Client.carDone(playerNum, ok, entry, ok and (Client.carName(entry) .. " is driving a lap of " .. tostring(points) .. " waypoints.") or nil)
end

Client.handlers.carStop = function(playerNum)
    local ok, entry = ProjectALife.CarsTool.stop(playerNum)
    return Client.carDone(playerNum, ok, entry, ok and (Client.carName(entry) .. " is stopping.") or nil)
end

Client.handlers.carPark = function(playerNum)
    local ok, entry = ProjectALife.CarsTool.park(playerNum)
    return Client.carDone(playerNum, ok, entry, ok and (Client.carName(entry) .. " is parking; the crew will get out.") or nil)
end

Client.handlers.carAway = function(playerNum)
    local ok, entry, args = ProjectALife.CarsTool.awayRequest(playerNum)
    if ok then
        ok = ProjectALife.AdminConsole.send(playerNum, "adminCars", args)
        if not ok then entry = "not_loaded" end
    end
    return Client.carDone(playerNum, ok, entry, ok and "Asked the server for a road away from the car." or nil)
end

Client.handlers.carNext = function(playerNum)
    local entry = ProjectALife.CarsTool.next(playerNum, ProjectALife.CarsTool.player(playerNum), nil)
    return Client.carDone(playerNum, entry ~= nil, "no_car", entry ~= nil and ("Selected " .. Client.carName(entry) .. ".") or nil)
end

Client.handlers.carLog = function(playerNum)
    local tool = ProjectALife.CarsTool
    local ok, detail = tool.writeLog(playerNum, tool.player(playerNum), nil)
    return Client.carDone(playerNum, ok, detail, "Wrote one [ALifeDrivingDemo] status line to console.txt.")
end

Client.handlers.carCopy = function(playerNum)
    local log = ProjectALife.DrivingLog
    local copied = log ~= nil and type(log.copy) == "function" and log.copy()
    return Client.carDone(playerNum, copied == true, "clipboard", "Copied the driving log.")
end

Client.handlers.carDump = function(playerNum)
    local dump = ProjectALife.CarDump
    if dump == nil then return Client.carDone(playerNum, false, "no_dump", nil) end
    local ok, count, path = pcall(dump.snapshot, "admin button")
    if not ok then return Client.carDone(playerNum, false, count, nil) end
    return Client.carDone(playerNum, true, nil, "Wrote " .. tostring(count) .. " cars to " .. tostring(path) .. ".")
end

Client.handlers.carScripted = function(playerNum, window, argument)
    local ok, value = ProjectALife.CarsTool.setOption(playerNum, "Car_ScriptedDrive", tonumber(argument))
    return Client.carDone(playerNum, ok, value, "Scripted drive: " .. tostring(ProjectALife.CarsTool.scriptedNames[value])
        .. " until the game restarts.")
end

Client.handlers.carDriveOff = function(playerNum, window, argument)
    local ok, value = ProjectALife.CarsTool.setOption(playerNum, "Car_DriveOff", argument == "on")
    return Client.carDone(playerNum, ok, value, "NPC drive-off: " .. (value == true and "on" or "off") .. " until the game restarts.")
end

return Client
