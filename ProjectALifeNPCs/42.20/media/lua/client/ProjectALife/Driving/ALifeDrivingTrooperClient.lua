require "ProjectALife/Driving/ALifeDrivingDemoClient"
require "ProjectALife/Driving/ALifeDrivingDemo"
require "ProjectALife/Driving/ALifeDrivingEntry"
local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
local C=ProjectALife.DrivingDemoClient
local D=ProjectALife.DrivingDemo
local E=ProjectALife.DrivingEntry

function C.cancelLeash()
    if C.leashReturn then D.release(C.leashReturn) C.leashReturn=nil end
end

function C.leashTick()
    local now=getTimestampMs()
    if now<(C.leashAt or 0) then return end
    C.leashAt=now+250
    local anchor=C.testAnchor
    if not anchor or not anchor.vehicleId or C.active then C.cancelLeash() return end
    local npc=D.findNpc(anchor.uid,anchor.generation)
    local car=getVehicleById(anchor.vehicleId)
    local player=getSpecificPlayer(0)
    local member=npc and D.member(npc)
    if member and member~=C.leashReturn then C.cancelLeash() return end
    if not npc or not car or npc:isDead() or Seats.vehicle(npc) or not D.enabled() or not D.solo()
            or not ProjectALife.DrivingProbe.admin(player) or D.speed(car)>0.3 then C.cancelLeash() return end
    if isClient() then
        local owner=npc:getOwnerPlayer()
        if not owner or owner:getOnlineID()~=player:getOnlineID() then C.cancelLeash() return end
    end
    local separation=D.distance(npc,car)
    if C.leashReturn then
        local s=C.leashReturn
        if separation<8 then C.cancelLeash() return end
        if now-s.created>20000 then
            C.cancelLeash() C.leashAt=now+5000
            C.message("Test trooper cannot walk back to the car yet. Clear its walking path.") return
        end
        local arrived,reason=E.walked(s)
        if arrived or reason then
            C.cancelLeash() C.leashAt=now+3000
            if reason then C.message("Test trooper return: "..reason) end
        end
    elseif separation>10 then
        local s={npc=npc,vehicle=car,uid=anchor.uid,generation=anchor.generation,phase="walkaway",created=now}
        C.leashReturn=s
        D.hold(s)
        E.walk(s,E.away(s))
        C.message("Test trooper is walking back within 10 tiles of its car.")
    end
end

Events.OnDisconnect.Add(C.cancelLeash)
