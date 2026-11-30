local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
local H={leaseMs=2500,presenceMs=2200,offerMs=6000,settleMs=1000,retryMs=2000,maxRetryMs=8000}
ProjectALife.DrivingHandoff=H

function H.enabled()
    return ProjectALife.DrivingMultiplayer.enabled() and (isClient() or isServer())
end

function H.owner(npc,player)
    local owner=npc and npc:getOwnerPlayer()
    return owner and player and owner:getOnlineID()==player:getOnlineID()
end

function H.inSeat(car,npc,seat)
    return npc and car and not npc:isDead() and Seats.vehicle(npc)==car and car:getCharacter(seat or 0)==npc
end

function H.carried(session,member)
    if not session or not member or not member.npc or not session.vehicle or member.npc:isDead() then return false end
    return H.inSeat(session.vehicle,member.npc,member.seat or 0)
end

function H.boarding(s)
    return s and s.manual and not s.entryComplete and (s.phase=="approach" or s.phase=="boarding")
end

function H.clearSeats(s,preserve)
    local D,L,E=ProjectALife.DrivingDemo,ProjectALife.DrivingLifecycle,ProjectALife.DrivingEntry
    for _,member in ipairs(D.members(s)) do
        local npc=member.npc
        if L.identity(npc,member.uid,member.generation) then
            if not preserve then
                ProjectALife.DrivingProtection.release(member)
            elseif not (s.distributedCrew and member.boarded and not npc:isDead())
                    and Seats.vehicle(npc)==member.vehicle and member.vehicle:getCharacter(member.seat or 0)==npc then
                Seats.exit(member.vehicle,npc)
            end
            if preserve and member.boarded and not npc:isDead() and not Seats.vehicle(npc) then
                member.observer=true
                local protection=ProjectALife.DrivingProtection
                if protection then protection.sync(member) end
                npc:setCollidable(false)
            elseif not Seats.vehicle(npc) then
                ProjectALife.DrivingProtection.clearObserver(member)
                E.clear(npc) npc:setCollidable(true)
            end
        end
    end
    if not preserve then L.forget(s) end
end

function H.guard(owner,s)
    if not H.enabled() or not s.manual or not s.entryComplete and not H.boarding(s)
            or s.exitAt or s.parkedAt or s.emptyCrew or s.braking and H.boarding(s) then return false end
    local now=getTimestampMs()
    if ProjectALife.DrivingCrew and ProjectALife.DrivingCrew.dropDead then ProjectALife.DrivingCrew.dropDead(s) end
    if isClient() and not s.player then s.player=getSpecificPlayer(0) end
    local lost=not s.player and "controller missing" or nil
    for _,member in ipairs(ProjectALife.DrivingDemo.members(s)) do
        local seated=H.inSeat(s.vehicle,member.npc,member.seat or 0)
        if s.distributedCrew~=true and not seated and not H.owner(member.npc,s.player) then lost=lost or "NPC owner changed"
        elseif seated and not H.owner(member.npc,s.player) and s.ownerCarryAt~=s.player then
            s.ownerCarryAt=s.player
            H.event(s.vehicle:getId(),"retained",s.player,"native owner changed while the crew stayed seated",s)
        end
    end
    if isClient() then
        if not H.boarding(s) and not H.departing(s) and (not s.vehicle:isLocalPhysicSim() or not s.player or s.vehicle:getNetPlayerId()~=s.player:getOnlineID()) then
            lost=lost or "vehicle authority changed"
        end
        if s.reloadWaiting then
            if now-(s.created or now)>H.offerMs then lost="server crew confirmation timed out" end
        elseif now-(s.alive or now)>H.leaseMs then lost="server heartbeat expired" end
    elseif now-(s.heartbeat or now)>H.leaseMs then lost="client heartbeat expired"
    elseif s.controlFaultAt then lost=lost or s.controlReason or "controller not capable" end
    if not lost then
        if s.ownerMismatchAt then s.last=now s.measuredYaw=nil end
        if s.ownerMismatchAt then H.event(s.vehicle:getId(),"retained",s.player,"capability recovered",s) end
        s.ownerMismatchAt=nil
        return false
    end
    s.ownerMismatchAt=s.ownerMismatchAt or now
    s.last=now
    if s.player and (lost=="vehicle authority changed" or lost=="NPC owner changed" or s.controlFaultAt)
            and now-s.ownerMismatchAt<H.settleMs then return true end
    H.event(s.vehicle:getId(),"suspend",s.player,lost,s)
    local record=ProjectALife.DrivingLifecycle.suspend(owner,s,true,lost)
    if record then
        record.handoff=true
    end
    return record~=nil
end

function H.assigned(s,player)
    return H.enabled() and s and s.handoffAssigned==true and s.player==player
end

function H.deadCrew(binding)
    local found=false
    local registry=ProjectALife.ActorRegistry
    local read=registry and (registry.peek or registry.read)
    local D=ProjectALife.DrivingDemo
    for _,spec in ipairs(binding and binding.crew or {}) do
        local actor=read and read(spec.uid)
        local npc=D.findNpc(spec.uid,spec.generation)
        if spec.deathGeneration==spec.generation or actor and actor.lifecycle=="dead" and actor.generation>=spec.generation
                or npc and npc:isDead() then
            spec.deathGeneration=spec.generation
            found=true
        end
    end
    return found
end

require "ProjectALife/Driving/ALifeDrivingTerrainHandoff"
require "ProjectALife/Driving/ALifeDrivingHandoffHealth"
ProjectALife.installDrivingHandoffHealth()
return H
