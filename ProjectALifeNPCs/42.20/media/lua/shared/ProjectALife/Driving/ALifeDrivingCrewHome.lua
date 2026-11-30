ProjectALife=ProjectALife or {}
local H={known=setmetatable({},{__mode="k"}),nextAt=setmetatable({},{__mode="k"})}
ProjectALife.DrivingCrewHome=H

function H.persistent(actor)
    local m=actor and actor.memory or {}
    if m.sessionOnly==true or m.outpostSquadId~=nil then return false end
    return m.squadId~=nil or m.outpostId~=nil or m.persistent==true
        or type(m.admin)=="table" and m.admin.persistent==true
end

function H.key(car)
    local f=ProjectALife.DrivingFleet
    local identity=f and f.vehicleIdentity(car)
    if not identity then return end
    local sql=type(car.getSqlId)=="function" and car:getSqlId() or -1
    return identity..":"..tostring(sql),identity,sql
end

function H.signature(saved)
    local rows={}
    for key,row in pairs(saved) do
        local members={}
        for _,spec in ipairs(row.crew or {}) do members[#members+1]=spec.uid..":"..spec.seat end
        rows[#rows+1]=key..":"..tostring(row.mode)..":"..tostring(row.owner)..":"..table.concat(members,",")
    end
    table.sort(rows)
    return table.concat(rows,"|")
end

function H.player(name)
    if type(isServer)=="function" and isServer() then
        local players=type(getOnlinePlayers)=="function" and getOnlinePlayers()
        if players then
            for i=0,players:size()-1 do
                local player=players:get(i)
                if player:getUsername()==name then return player end
            end
        end
    elseif type(getSpecificPlayer)=="function" then return getSpecificPlayer(0) end
end

function H.restore(owner,car,row)
    local R=ProjectALife.ActorRegistry
    local read=R and (R.peek or R.read)
    if not read then return end
    local crew,driver={},false
    for _,spec in ipairs(row.crew or {}) do
        local actor=read(spec.uid)
        if actor and actor.lifecycle~="dead" and H.persistent(actor) then
            crew[#crew+1]={uid=actor.uid,generation=actor.generation,seat=spec.seat}
            driver=driver or spec.seat==0
        end
    end
    if #crew==0 then return end
    local id=car:getId()
    owner.bindings[id]={vehicleId=id,crew=crew,revision=1,player=H.player(row.owner),restoredCrew=true,
        status="Persistent crew restored; parked car is their regroup point."}
    owner.carModes=owner.carModes or {}
    owner.allowRiders=owner.allowRiders or {}
    owner.carModes[id]=driver and (row.mode=="attack" and "npc" or row.mode or "npc") or "player"
    owner.allowRiders[id]=owner.carModes[id]~="npc"
    ProjectALife.DrivingFleet.rememberVehicle(owner.bindings[id],car)
    if ProjectALife.DrivingMultiplayer then ProjectALife.DrivingMultiplayer.broadcastAt=0 end
end

function H.writeLink(actor,link)
    local previous=actor.memory and actor.memory.vehicleCrew
    if previous==nil and link==nil then return end
    if previous and link and previous.vehicleId==link.vehicleId and previous.identity==link.identity
            and previous.sqlId==link.sqlId and previous.seat==link.seat then return end
    local R=ProjectALife.ActorRegistry
    R.updateTransient(actor.uid,actor.revision,function(record)
        record.memory=record.memory or {}
        record.memory.vehicleCrew=link
    end)
end

function H.tick(owner,force)
    if type(isClient)=="function" and isClient() then return end
    local R=ProjectALife.ActorRegistry
    if not R or not R.getWorldValue or not R.setWorldValue or not R.updateTransient then return end
    local now=getTimestampMs()
    if not force and now<(H.nextAt[owner] or 0) then return end
    H.nextAt[owner]=now+1000
    local read=R.peek or R.read
    local saved=R.getWorldValue("drivingCrews") or {}
    local before=H.signature(saved)
    local previous=H.known[owner] or {}
    for id,old in pairs(previous) do
        if not owner.bindings[id] then
            if old.key then saved[old.key]=nil end
            for uid in pairs(old.members) do
                local actor=read(uid)
                local link=actor and actor.memory and actor.memory.vehicleCrew
                if link and link.vehicleId==id then H.writeLink(actor,nil) end
            end
        end
    end
    local cell=type(getCell)=="function" and getCell()
    local cars=before~="" and cell and type(cell.getVehicles)=="function" and cell:getVehicles()
    if cars then
        local it=cars:iterator()
        while it:hasNext() do
            local car=it:next()
            local key=H.key(car)
            if key and saved[key] and not owner.bindings[car:getId()] then H.restore(owner,car,saved[key]) end
        end
    end
    local known={}
    for id,binding in pairs(owner.bindings) do
        local car=getVehicleById(id)
        local key,identity,sql=H.key(car)
        if not car or not key then known[id]=previous[id]
        else
            local mode=owner.carModes and owner.carModes[id] or "npc"
            local row={identity=identity,sqlId=sql,crew={},mode=mode=="attack" and "npc" or mode}
            local idle=not (owner.sessions and owner.sessions[id]) and not (owner.sleeping and owner.sleeping[id])
            if binding.restoredCrew and idle and not binding.player then binding.player=H.player(saved[key] and saved[key].owner) end
            if binding.player and type(binding.player.getUsername)=="function" then row.owner=binding.player:getUsername() end
            row.owner=row.owner or (saved[key] and saved[key].owner)
            local members={}
            local previousRevision=binding.revision
            for _,spec in ipairs(binding.crew or {}) do
                local actor=read(spec.uid)
                if actor and actor.lifecycle~="dead" then
                    if binding.restoredCrew and idle and actor.lifecycle=="active" and spec.generation~=actor.generation then
                        spec.generation=actor.generation
                        binding.revision=(binding.revision or 0)+1
                        if ProjectALife.DrivingMultiplayer then ProjectALife.DrivingMultiplayer.broadcastAt=0 end
                    end
                    members[spec.uid]=true
                    H.writeLink(actor,{vehicleId=id,identity=identity,sqlId=sql,seat=spec.seat})
                    if H.persistent(actor) then row.crew[#row.crew+1]={uid=actor.uid,seat=spec.seat} end
                end
            end
            local passengers=ProjectALife.DrivingPassengers
            if binding.revision~=previousRevision and binding.distributedCrew and passengers and passengers.rebind then
                passengers.rebind(owner,car,{token=binding.crewOperation})
            end
            for uid in pairs(previous[id] and previous[id].members or {}) do
                if not members[uid] then
                    local actor=read(uid)
                    local link=actor and actor.memory and actor.memory.vehicleCrew
                    if link and link.vehicleId==id then H.writeLink(actor,nil) end
                end
            end
            known[id]={key=key,members=members}
            if previous[id] and previous[id].key~=key then saved[previous[id].key]=nil end
            saved[key]=#row.crew>0 and row or nil
        end
    end
    if H.signature(saved)~=before and not R.setWorldValue("drivingCrews",saved) then return end
    H.known[owner]=known
end

function H.anchor(actor,shell)
    local link=actor and actor.memory and actor.memory.vehicleCrew
    if not link or type(getVehicleById)~="function" then return end
    local D,F=ProjectALife.DrivingDemo,ProjectALife.DrivingFleet
    if not D or not F or not D.enabled() or D.member(actor.uid) then return end
    local car=getVehicleById(link.vehicleId)
    if not car or F.vehicleIdentity(car)~=link.identity or D.speed(car)>0.3 then return end
    if not isClient() and link.sqlId and link.sqlId>=0 and type(car.getSqlId)=="function"
            and car:getSqlId()~=link.sqlId then return end
    if type(car.getCurrentSquare)=="function" and not car:getCurrentSquare() then return end
    if type(car.isEngineWorking)=="function" and not car:isEngineWorking() then return end
    local at=shell and {x=shell:getX(),y=shell:getY(),z=shell:getZ()} or actor.worldPosition
    if not at or math.abs(at.z-car:getZ())>0.5 or (at.x-car:getX())^2+(at.y-car:getY())^2>F.attachRadius^2 then return end
    local combat=ProjectALife.Combat
    local radius=combat and combat.stanceLeash and combat.stanceLeash.defend or 14
    return {x=car:getX(),y=car:getY(),z=car:getZ()},radius
end

function H.destination(actor,shell,now)
    local anchor,radius=H.anchor(actor,shell)
    if not anchor then return nil,false end
    local dx,dy=shell:getX()-anchor.x,shell:getY()-anchor.y
    local distance=math.sqrt(dx*dx+dy*dy)
    if distance<=radius-4 then return nil,true end
    local point={x=anchor.x+dx/distance*(radius-6),y=anchor.y+dy/distance*(radius-6),z=anchor.z}
    local movement=ProjectALife.Movement
    if movement and movement.goalRefused and movement.goalRefused(actor.uid,point,now or getTimestampMs()) then return nil,true end
    return point,true
end

function H.limit(actor,shell,target)
    local anchor,radius=H.anchor(actor,shell)
    if not anchor then return target end
    if (target.x-shell:getX())^2+(target.y-shell:getY())^2<=4 then return target end
    local dx,dy=target.x-anchor.x,target.y-anchor.y
    local distance=math.sqrt(dx*dx+dy*dy)
    if distance<=radius then return target end
    return {x=anchor.x+dx/distance*radius,y=anchor.y+dy/distance*radius,z=anchor.z}
end

if Events and Events.OnSave then
    Events.OnSave.Add(function()
        if isClient() then return end
        local owner=isServer() and ProjectALife.DrivingDemoServer or ProjectALife.DrivingDemoClient
        if owner then H.tick(owner,true) end
    end)
end

return H
