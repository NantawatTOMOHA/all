ProjectALife = ProjectALife or {}
require "ProjectALife/Core/ALifeLogGate"
local Log={lines={},limit=180}
ProjectALife.DrivingLog=Log
function Log.add(text)
    local owner=isServer() and ProjectALife.DrivingDemoServer or ProjectALife.DrivingDemoClient
    if owner and owner.active and owner.active.manual then text="[Car "..owner.active.vehicle:getId().."] "..text end
    local line=string.format("[%s] %s",tostring(getTimestampMs()),tostring(text))
    Log.lines[#Log.lines+1]=line
    while #Log.lines>Log.limit do table.remove(Log.lines,1) end
    local gate = ProjectALife.LogGate
    if gate ~= nil and not gate.admit(gate.shape(text), 2000) then return end
    Log.out("[ALifeDrivingDemo] " .. line)
end
function Log.out(line)
    local sd = ProjectALife.ServerDiag
    if sd ~= nil and type(sd.route) == "function" then return sd.route("DRIVE", line, Log.asked == true) end
    print(line)
end
function Log.snapshot(s)
    if not s then return "No active drive." end
    local v,n=s.vehicle,s.npc
    local p=ProjectALife.DrivingEntry.point(v,s.phase=="approach" and s.entrySeat or s.seat)
    return string.format("phase=%s uid=%s car=%s npc=%.2f,%.2f,%.2f carpos=%.2f,%.2f door=%.2f,%.2f doorDist=%.2f speed=%.2f km/h waypoint=%s detour=%s",
        tostring(s.phase),tostring(s.uid),tostring(v:getId()),n:getX(),n:getY(),n:getZ(),v:getX(),v:getY(),
        p and p.x or -1,p and p.y or -1,p and math.sqrt((n:getX()-p.x)^2+(n:getY()-p.y)^2) or -1,
        ProjectALife.DrivingDemo.speed(v)*3.6,tostring(s.waypoint or 1),tostring(s.detourIndex or "none"))
        .." queued="..tostring(s.route and #s.route or 0).." terrainWait="..tostring(s.terrainWaiting==true)
        .." escaping="..tostring(s.escapeActive==true).." boardingExtra="..tostring(s.joining and #s.joining.members or 0)
        .." stopReason="..tostring(s.stopReason or "none")
        .." motion={"..ProjectALife.DrivingMotion.describe(v).."}"
        ..Log.brakes(v,s)
        ..Log.chassis(v)
        ..Log.navigation(s)
end
function Log.chassis(v)
    local dump=ProjectALife.CarDump
    return dump and dump.chassis and " "..dump.chassis(v) or ""
end
function Log.brakes(v,s)
    local probe=ProjectALife.DrivingProbe
    if not probe or not probe.read then return "" end
    local read=probe.read
    local driver=read(v,"getDriver")
    local data=read(driver,"getModData")
    local uid=data and data.ProjectALifeUID
    local pending=s and s.brakeRelease
    return string.format(" brakes={flag=%s configuredForce=%s pedal=%s nativeDriver=%s preparation=%s preparationMs=%d nativeFrames=%d parkGuard=%s savedForce=%s}",
        tostring(read(v,"isBraking")),tostring(read(v,"getBrakingForce")),tostring(read(v,"isBrakePedalPressed")),
        tostring(uid or (driver and "other occupant" or "empty")),tostring(s and s.brakeReleaseState or "none"),
        pending and math.max(0,getTimestampMs()-pending.at) or 0,pending and pending.ticks or 0,
        tostring(s and s.brakeGuardIdentity~=nil or false),tostring(s and s.originalBrakeForce or "none"))
end
function Log.navigation(s)
    local n=s.navigation
    if not n then return s.lastNavigation and " last="..s.lastNavigation or "" end
    local o=n.obstacle
    return string.format(" nav={mode=%s modeReason=%s tight=%s index=%d/%d crossTrack=%.2f look=%.2f previewCurve=%.4f steerCurve=%.4f headingError=%.3f yaw=%.3f/%.3f speed=%.1f/%.1f reason=%s clearance=%s obstacle=%s@%s,%s recovery=%d}",
        tostring(s.driveMode or "pending"),tostring(s.driveModeReason or "pending"),n.tightObstacle and n.tightObstacle.reason or "none",
        n.index or 0,n.path and #n.path or 0,n.crossTrack or 0,n.lookahead or 0,n.previewCurve or 0,
        s.pathCurvature or 0,s.headingError or 0,n.observedYaw or 0,s.targetYawRate or 0,(s.targetSpeed or 0)*3.6,(s.cruiseSpeed or 0)*3.6,
        tostring(s.speedReason),tostring(n.clearDistance),o and o.reason or "none",o and tostring(o.x) or "-",o and tostring(o.y) or "-",n.reverseTotal or 0)
        ..Log.motion(s)
end
function Log.motion(s)
    local n=s.navigation or {}
    local tight=n.tightObstacle
    local margin=tight and string.format("%s@%.2f,%.2f moving=%s",tight.reason or "unknown",tight.x or 0,tight.y or 0,tostring(tight.moving==true)) or "none"
    return string.format(" motion={margin=%s marginDistance=%.2f stall=%.2fs driveAccel=%.2f compensation=%.2f}",
            margin,n.tightDistance or -1,(n.driveStallMs or 0)/1000,s.driveAcceleration or 0,s.speedIntegral or 0)
end
function Log.safeSnapshot(s)
    local ok,text=pcall(Log.snapshot,s)
    return ok and text or ("Snapshot unavailable: " .. tostring(text))
end
function Log.noClipText()
    local sd = ProjectALife.ServerDiag
    if sd ~= nil and type(sd.dev) == "function" and sd.dev() ~= nil then return "Clipboard unavailable, the driving log was not copied" end
    return "Clipboard unavailable. Driving entries are in console.txt."
end
function Log.copy(diagnosticsReady)
    local M=ProjectALife.DrivingMultiplayer
    if diagnosticsReady~=true and isClient() and M and M.requestDiagnostics
            and M.requestDiagnostics(function() Log.copy(true) end) then return true end
    local D=ProjectALife.DrivingDemo
    local C=ProjectALife.DrivingDemoClient
    local panel=ProjectALife.DrivingPanel
    local selected=panel and panel.active and panel.active() or C and C.active
    local snapshot=Log.safeSnapshot(selected)
    local car=panel and panel.vehicleId and getVehicleById(panel.vehicleId)
    if car then
        snapshot=snapshot.."\nSelected car "..car:getId()..": "..ProjectALife.DrivingMotion.describe(car)
        snapshot=snapshot..Log.brakes(car,selected)
        snapshot=snapshot..Log.chassis(car)
        snapshot=snapshot.."\n"..ProjectALife.DrivingRiders.describe(getSpecificPlayer(0),car)
    end
    for _,s in pairs(C and C.sessions or {}) do
        if s~=selected then snapshot=snapshot.."\n"..Log.safeSnapshot(s) end
    end
    local T=ProjectALife.DrivingTuning
    if T and C and C.tuningValues and panel and panel.vehicleId then
        snapshot=snapshot.."\nTuning car "..panel.vehicleId..": "..T.describe(C.tuningValues(panel.vehicleId))
    end
    local header="A-Life driving lab " .. D.version .. " | game=" .. tostring(getCore():getVersionNumber())
        .. " | client=" .. tostring(isClient()) .. " | solo=" .. tostring(D.solo())
        .. "\n" .. tostring(snapshot)
    local handoff=ProjectALife.DrivingHandoff
    if handoff and handoff.auditLines then
        local lines={}
        handoff.auditLines(lines)
        header=header.."\n"..table.concat(lines,"\n")
    end
    local history=table.concat(Log.lines,"\n")
    if #header>12000 then header=header:sub(1,12000).."\n[additional vehicle snapshots trimmed]" end
    local budget=30000-#header-40
    if #history>budget then history="[older entries trimmed]\n"..history:sub(-budget) end
    local text=header.."\n"..history
    local copied=Clipboard and type(Clipboard.setClipboard)=="function" and pcall(Clipboard.setClipboard,text)
    if C then C.message(copied and "Driving log copied. Paste it into your feedback with Ctrl+V." or Log.noClipText()) end
    return copied,text
end
return Log
