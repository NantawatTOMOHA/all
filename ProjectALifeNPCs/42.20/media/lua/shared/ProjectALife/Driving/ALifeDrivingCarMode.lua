local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
local Attack=require "ProjectALife/Driving/ALifeCarAttack"
local U={labels={player="Player drives",mixed="NPC drives / riders",npc="NPC only",attack="Attack mode"}}
ProjectALife.DrivingCarMode=U

function U.owner()
    local o=isServer() and ProjectALife.DrivingDemoServer or ProjectALife.DrivingDemoClient
    if o then o.carModes=o.carModes or {} o.modeRequests=o.modeRequests or {} end
    return o
end

function U.get(id)
    local o=U.owner()
    return o and (o.carModes[id] or (o.allowRiders and o.allowRiders[id] and "mixed" or "npc")) or "npc"
end

function U.player(id) return U.get(id)=="player" end

function U.plan(car,binding,mode)
    local E=ProjectALife.DrivingEntry
    local own={} for _,spec in ipairs(binding and binding.crew or {}) do own[spec.uid]=true end
    local seats={}
    for seat=mode=="player" and 1 or 0,math.min(15,car:getMaxPassengers()-1) do
        local n=car:getCharacter(seat)
        local data=n and n:getModData()
        if car:isSeatInstalled(seat) and E.point(car,seat) and (not n and not car:isSeatOccupied(seat) or data and own[data.ProjectALifeUID]) then seats[#seats+1]=seat end
    end
    if mode~="player" and seats[1]~=0 then return nil,"Leave the driver's seat before switching to NPC driving." end
    if #(binding and binding.crew or {})>#seats then return nil,"Not enough passenger seats. Detach an NPC or free a seat before changing mode." end
    return seats
end

function U.apply(o,id,mode,seats)
    o.carModes=o.carModes or {} o.allowRiders=o.allowRiders or {} o.modeRequests=o.modeRequests or {}
    o.carModes[id],o.allowRiders[id],o.modeRequests[id]=mode,mode=="mixed" or mode=="player",nil
    local b=o.bindings[id]
    if b then
        for i,spec in ipairs(b.crew) do spec.seat=seats[i] spec.passengerPhase=nil spec.detaching=nil end
        b.revision=b.revision+1
        b.status="Mode: "..U.labels[mode]..". Crew links and route kept. Press Get in car when ready."
    end
    ProjectALife.DrivingMultiplayer.broadcastAt=0
end

function U.request(o,car,mode,player)
    local id=car:getId()
    o.carModes=o.carModes or {} o.modeRequests=o.modeRequests or {} o.allowRiders=o.allowRiders or {}
    if mode=="cancel" then
        local request=o.modeRequests[id]
        o.modeRequests[id]=nil
        local s=o.sessions[id]
        if request and request.stage=="reboard" and s and s.modeToken==request.token and not s.entryComplete then
            ProjectALife.DrivingFleet.focus(o,s,o.finish,"Automatic reboarding cancelled; route and attachments kept.")
        end
        local record=o.sleeping and o.sleeping[id]
        if request and request.stage=="reboard" and record and record.session.modeToken==request.token then
            if record.restored then
                ProjectALife.DrivingDemo.release(record.restored)
                if o.releaseAuthority then pcall(o.releaseAuthority,record.restored) end
            end
            ProjectALife.DrivingLifecycle.cancel(o,id)
            local binding=o.bindings[id]
            binding.revision=binding.revision+1
            binding.cleanupRevision=binding.revision
            binding.status="Automatic reboarding cancelled during handover. Route and attachments kept."
        end
        ProjectALife.DrivingMultiplayer.broadcastAt=0
        return
    end
    if not U.labels[mode] then return "Invalid car mode." end
    if mode=="attack" and not Attack.eligible(o,car,player or (not isServer() and getSpecificPlayer(0))) then return Attack.tooltip end
    if mode=="attack" and o.sessions[id] and o.sessions[id].phase=="seated" then
        local s=o.sessions[id]
        s.stopRequested,s.braking,s.resumeIntent=nil,nil,true
    end
    local current=U.get(id)
    if mode=="attack" then
        local attack=ProjectALife.CarAttackServer
        if attack then attack.suppressed[id]=nil end
        if current~="attack" and o.sessions[id] then o.sessions[id].attackPreviousMode=current end
    end
    if current==mode then o.modeRequests[id]=nil return end
    if current~="player" and mode~="player" then
        o.carModes[id]=mode o.allowRiders[id]=mode=="mixed" o.modeRequests[id]=nil
        return
    end
    local b=o.bindings[id]
    if mode=="player" then
        local _,err=U.plan(car,b,mode)
        if err then return err end
    end
    U.serial=(U.serial or 0)+1
    o.modeRequests[id]={mode=mode,stage="exit",token=U.serial,status="Waiting for a safe stop and crew exit. Route and attachments are kept."}
end

function U.advance(o,id,car)
    local request=o.modeRequests and o.modeRequests[id]
    if not request or not ProjectALife.DrivingLifecycle.loaded(car) then return end
    local D=ProjectALife.DrivingDemo
    if request.stage=="reboard" then
        local s=o.sessions[id]
        if s and s.entryComplete then
            o.modeRequests[id]=nil
            o.bindings[id].status="Crew seated. Press Start drive when ready; route kept."
            ProjectALife.DrivingMultiplayer.broadcastAt=0
        elseif s then request.status="NPC crew is boarding automatically. The car will stay parked."
        else request.status="Waiting for loaded crew and their controlling client; boarding retries automatically. Cancel to stop waiting." end
        return
    end
    if D.speed(car)>0.15 then request.status=U.player(id) and "Stop the car to change driver mode. Passengers stay seated until then."
        or "Stopping the NPC car before changing driver mode." return end
    if o.sessions[id] or o.sleeping and o.sleeping[id] then request.status="Waiting for NPC crew to exit; seat assignments will then change." return end
    local b=o.bindings[id]
    for _,spec in ipairs(b and b.crew or {}) do
        if ProjectALife.DrivingFleet.dead(spec) then request.status="A linked NPC is dead. Cancel the mode change, detach that NPC, then retry." return end
        if spec.passengerPhase and spec.passengerPhase~="outside" then request.status="Passengers are exiting before the mode change." return end
        local npc=D.findNpc(spec.uid,spec.generation)
        if npc and Seats.vehicle(npc)==car then request.status="Waiting for the NPC's seat to be released before changing mode." return end
    end
    local seats,reason=U.plan(car,b,request.mode)
    if not seats then request.status=reason return end
    U.apply(o,id,request.mode,seats)
    if request.mode~="player" and b and #b.crew>0 then
        request.stage="reboard"
        request.status="Driver seat is free. NPC crew will board automatically and stay parked."
        o.modeRequests[id]=request
    end
end

function U.tick(o)
    for id in pairs(o.modeRequests or {}) do U.advance(o,id,getVehicleById(id)) end
end

return U
