local A={}

local function text(value,limit)
    return tostring(value==nil and "unknown" or value):gsub("[%c]"," "):sub(1,limit or 160)
end

local function call(object,name,...)
    if not object or type(object[name])~="function" then return nil end
    local ok,value=pcall(object[name],object,...)
    if ok then return value end
end

local function age(now,at)
    return type(at)=="number" and math.max(0,math.min(86400000,now-at)) or -1
end

local function playerLabel(player)
    return text(call(player,"getOnlineID") or -1,16)..":"..text(call(player,"getUsername"),80)
end

function A.state(binding,session,record,now)
    now=now or getTimestampMs()
    local M=ProjectALife.DrivingMultiplayer
    local s=session or record and (record.restored or record.session)
    local car=s and s.vehicle or binding and getVehicleById(binding.vehicleId)
    local result={token=text(s and s.token or record and record.token,160),trip=s and s.trip or 0,
        health=text(s and s.controlReason or "not reported",120),healthAgeMs=age(now,s and s.controlReportAt),
        restoreReason=text(record and record.restoreReason or "none",160),cleanupPending=record and record.cleanupPending==true or false,
        physics=call(car,"getNetPlayerId") or -1,crew={},peers={}}
    local point=session and session.terrainProbe or record and record.resume and (record.terrainProbe or record.session.terrainProbe)
    result.terrainProbe=point and (point.x..","..point.y..","..point.z) or "none"
    if record then result.resume=record.resume elseif s then result.resume=s.resumeIntent end
    local members={}
    for _,member in ipairs(s and ProjectALife.DrivingDemo.members(s) or {}) do members[member.uid]=member end
    local L=ProjectALife.DrivingLifecycle
    for i,spec in ipairs(binding and binding.crew or {}) do
        if i>16 then break end
        local npc=call(car,"getCharacter",spec.seat)
        if not L.identity(npc,spec.uid,spec.generation) then npc=members[spec.uid] and members[spec.uid].npc end
        if not L.identity(npc,spec.uid,spec.generation) then
            local watchdog=ProjectALife.Watchdog
            local known=watchdog and watchdog.bindings and watchdog.bindings[spec.uid]
            npc=known and known.generation==spec.generation and known.shell or nil
        end
        if not L.identity(npc,spec.uid,spec.generation) then npc=nil end
        local native=call(npc,"getOwnerPlayer")
        local data=call(npc,"getModData") or {}
        result.crew[#result.crew+1]={seat=spec.seat,body=call(npc,"getOnlineID") or -1,
            native=call(native,"getOnlineID") or -1,generation=data.ProjectALifeGeneration or -1,
            alive=npc~=nil and call(npc,"isDead")==false,square=call(npc,"getCurrentSquare")~=nil}
    end
    local peers={}
    for player,peer in pairs(M and M.peers or {}) do
        local presence=peer.cars and binding and peer.cars[binding.vehicleId]
        if presence then peers[#peers+1]={player=player,presence=presence} end
    end
    table.sort(peers,function(a,b) return (call(a.player,"getOnlineID") or -1)<(call(b.player,"getOnlineID") or -1) end)
    for i=1,math.min(#peers,8) do
        local entry=peers[i]
        local p=entry.presence
        result.peers[#result.peers+1]={id=call(entry.player,"getOnlineID") or -1,name=text(call(entry.player,"getUsername"),80),
            ageMs=age(now,p.at),ready=p.ready==true,loaded=p.loaded==true,reason=text(p.reason,120),
            terrainLoaded=point~=nil and p.terrainKey==point.key and p.terrainLoaded==true or false,
            terrainReported=point~=nil and p.terrainKey==point.key,
            restoreReason=text(p.restoreReason or "none",120)}
    end
    return result
end

local function number(value)
    return type(value)=="number" and value==value and value>-math.huge and value<math.huge
end

local function stringField(value,limit)
    return value==nil or type(value)=="string" and #value<=limit
end

function A.valid(value)
    if type(value)~="table" or not stringField(value.token,160) or not stringField(value.health,120)
            or not stringField(value.restoreReason,160) or not stringField(value.terrainProbe,80) or not number(value.trip) or not number(value.healthAgeMs)
            or not number(value.physics) or value.resume~=nil and type(value.resume)~="boolean"
            or type(value.cleanupPending)~="boolean" or type(value.crew)~="table" or #value.crew>16
            or type(value.peers)~="table" or #value.peers>8 then return false end
    for _,spec in ipairs(value.crew) do
        if type(spec)~="table" or not number(spec.seat) or not number(spec.body) or not number(spec.native)
                or not number(spec.generation) or type(spec.alive)~="boolean" or type(spec.square)~="boolean" then return false end
    end
    for _,peer in ipairs(value.peers) do
        if type(peer)~="table" or not number(peer.id) or not number(peer.ageMs) or not stringField(peer.name,80)
                or not stringField(peer.reason,120) or not stringField(peer.restoreReason,120)
                or peer.terrainLoaded~=nil and type(peer.terrainLoaded)~="boolean"
                or peer.terrainReported~=nil and type(peer.terrainReported)~="boolean"
                or type(peer.ready)~="boolean" or type(peer.loaded)~="boolean" then return false end
    end
    return true
end

function A.localCrew(car,spec,remote,host)
    local D=ProjectALife.DrivingDemo
    local npc=D.findNpc(spec.uid,spec.generation)
    local member=remote and remote.members and remote.members[spec.uid] or D.member and D.member(spec.uid)
    local source="lookup"
    if not npc and member then npc=member.npc source="held reference" end
    local native=call(npc,"getOwnerPlayer")
    local data=call(npc,"getModData") or {}
    local occupant=call(car,"getCharacter",spec.seat)
    local nativeVehicle=call(npc,"getVehicle")
    local seats=ProjectALife.DrivingSeats
    local carried=seats and npc and seats.record(npc)
    local vehicle=nativeVehicle or carried and carried.vehicle
    local line="    seat="..text(spec.seat,8).." uid="..text(spec.uid,160).." expectedGen="..text(spec.generation,12)
        .." body="..text(call(npc,"getOnlineID") or -1,16).." bodyGen="..text(data.ProjectALifeGeneration,12)
        .." alive="..text(npc and call(npc,"isDead")==false or false,8).." square="..text(call(npc,"getCurrentSquare")~=nil,8)
        .." native="..playerLabel(native).." nativeLocal="..text(native~=nil and native==getSpecificPlayer(0),8)
        .." seated="..text(npc~=nil and occupant==npc and vehicle==car,8).." observer="..text(member and member.observer==true or false,8)
        .." bodyCar="..text(call(vehicle,"getId") or -1,12).." occupant="..text(call(occupant,"getOnlineID") or -1,16)
        .." source="..source.." seatGuard="..text(carried~=nil,8)
        .." nativeCar="..text(call(nativeVehicle,"getId") or -1,12)
        .." poseCorrections="..text(carried and carried.positionCorrections or 0,12)
        .." seatRepairs="..text(carried and carried.repairs or 0,12)
    if host then
        line=line.." hostBody="..text(host.body,16).." hostNative="..text(host.native,16)
            .." hostAlive="..text(host.alive,8).." hostSquare="..text(host.square,8)
    end
    return line
end

function A.audit(lines)
    local server=isServer()
    local owner=server and ProjectALife.DrivingDemoServer or ProjectALife.DrivingDemoClient
    if not owner then return end
    local M,H=ProjectALife.DrivingMultiplayer,ProjectALife.DrivingHandoff
    local now=getTimestampMs()
    local size,full=0,false
    local function add(line)
        if full then return false end
        line=text(line,700)
        if size+#line+1>9000 then
            lines[#lines+1]="[Additional controller diagnostics trimmed; select a car before copying to prioritize it.]"
            full=true
            return false
        end
        size=size+#line+1
        lines[#lines+1]=line
        return true
    end
    add("Driving controller diagnostics | source="..(server and "server" or "client").." | localPlayer="..playerLabel(getSpecificPlayer(0)))
    add("  network accepted="..text(M and M.accepted,8).." epoch="..text(M and (M.epoch or M.serverEpoch),80)
        .." snapshot="..text(M and (server and M.serial or M.lastSerial),16).." snapshotAgeMs="..age(now,M and M.receivedAt))
    if M and M.lastRejection then
        add("  rejectedUpdates="..text(M.rejections,16).." lastRejectedAgeMs="..age(now,M.lastRejectionAt).." "..text(M.lastRejection,400))
    end
    local panel=ProjectALife.DrivingPanel
    local selected=panel and panel.vehicleId
    local ids,seen={},{}
    for id in pairs(owner.bindings or {}) do ids[#ids+1]=id seen[id]=true end
    for id in pairs(not server and M and M.remote or {}) do if not seen[id] then ids[#ids+1]=id seen[id]=true end end
    table.sort(ids,function(a,b) if a==selected then return b~=selected elseif b==selected then return false end return a<b end)
    for i=1,math.min(#ids,32) do
        if full then break end
        local id=ids[i]
        local binding=owner.bindings and owner.bindings[id] or {}
        local Q=ProjectALife.DrivingPassengers
        local remote=not server and (M and M.remote[id] or Q and Q.state and Q.state(id))
        local record=owner.sleeping and owner.sleeping[id]
        local s=owner.sessions and owner.sessions[id] or record and (record.restored or record.session)
        local state=remote or binding
        local player=s and s.player or binding.player
        local controller=remote and remote.controller or call(player,"getOnlineID") or -1
        local name=remote and remote.controllerName or call(player,"getUsername") or "unassigned"
        local phase=remote and remote.phase or record and "reconnecting" or s and s.phase or "attached"
        local cached=not server and M and M.diagnosticCache and M.diagnosticCache[id]
        local diagnostic=cached and cached.vehicleIdentity==state.vehicleIdentity and cached.revision==state.revision
            and now-cached.at<=10000 and cached.value or not remote and A.state(binding,s,record,now)
        local car=getVehicleById(id)
        add("  car="..id..(id==selected and " SELECTED" or "").." stateSource="..(remote and "server snapshot" or server and "server" or "local session/binding")
            .." controller="..text(controller,16)..":"..text(name,80).." revision="..text(state.revision,16)
            .." identity="..text(state.vehicleIdentity,160).." phase="..text(phase,40))
        if diagnostic then
            add("    token="..text(diagnostic.token,160).." trip="..text(diagnostic.trip,12).." health="..text(diagnostic.health,120)
                .." healthAgeMs="..text(diagnostic.healthAgeMs,16).." restore="..text(diagnostic.restoreReason,160)
                .." missingRoad="..text(diagnostic.terrainProbe or "none",80).." resume="..text(diagnostic.resume,8).." cleanupPending="..text(diagnostic.cleanupPending,8).." hostPhysics="..text(diagnostic.physics,16))
        else add("    Host controller detail unavailable; local diagnostics retained.") end
        add("    local loaded="..text(car~=nil,8).." square="..text(call(car,"getCurrentSquare")~=nil,8)
            .." physics="..text(call(car,"getNetPlayerId"),16).." localPhysics="..text(call(car,"isLocalPhysicSim"),8)
            .." bindingRevision="..text(binding.revision,16).." localPhase="..text(s and s.phase or record and "sleeping" or "no local session",40)
            .." status="..text(state.status or "none",180))
        for n,spec in ipairs(state.crew or {}) do
            if n>16 or full then break end
            local host
            for _,entry in ipairs(diagnostic and diagnostic.crew or {}) do if entry.seat==spec.seat then host=entry break end end
            local ok,line=pcall(A.localCrew,car,spec,remote,host)
            add(ok and line or "    seat="..text(spec.seat,8).." crew diagnostic unavailable: "..text(line,160))
        end
        for _,peer in ipairs(diagnostic and diagnostic.peers or {}) do
            add("    peer="..text(peer.id,16)..":"..text(peer.name,80).." ageMs="..text(peer.ageMs,16)
                .." loaded="..text(peer.loaded,8).." nextRoad="..(peer.terrainReported and text(peer.terrainLoaded,8) or "not requested").." ready="..text(peer.ready,8).." reason="..text(peer.reason,120).." restore="..text(peer.restoreReason,120))
        end
    end
    for i=math.max(1,#(H.events or {})-7),#(H.events or {}) do
        local event=H.events[i]
        if not add("  event "..text(event.at,24).." "..text(event.detail,400)) then break end
    end
end

return A
