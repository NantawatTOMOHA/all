local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
ProjectALife=ProjectALife or {}
local R={}
ProjectALife.DrivingRiders=R

function R.owner()
    return isServer() and ProjectALife.DrivingDemoServer or ProjectALife.DrivingDemoClient
end

function R.allowed(id)
    local owner=R.owner()
    return owner and owner.allowRiders and owner.allowRiders[id]==true or false
end

function R.player(character)
    return character and instanceof(character,"IsoPlayer")
end

function R.managed(car)
    local owner=R.owner()
    if not car or not owner then return false end
    local binding=owner.bindings[car:getId()]
    return binding and #binding.crew>0 or owner.sessions[car:getId()]~=nil
end

function R.seatIssue(car,seat)
    if type(seat)~="number" or seat~=math.floor(seat) or seat<0 or seat>=car:getMaxPassengers() then return "Invalid seat." end
    local label="Seat "..(seat+1)..": "
    local U=ProjectALife.DrivingCarMode
    if seat==0 and not (U and U.player(car:getId())) then return label.."NPC driver seat." end
    local request=R.owner().modeRequests and R.owner().modeRequests[car:getId()]
    if seat==0 and request and request.mode~="player" then return label.."reserved for the pending NPC mode." end
    if not car:isSeatInstalled(seat) then return label.."seat is missing." end
    local owner=R.owner()
    for _,spec in ipairs(owner.bindings[car:getId()] and owner.bindings[car:getId()].crew or {}) do
        if spec.seat==seat then return label..(spec.detaching and "NPC is still exiting." or "reserved for an NPC attached to this car.") end
    end
    if car:getCharacter(seat) then return label.."occupied." end
    if car:isSeatOccupied(seat) then return label.."items must be moved off this seat." end
end

function R.issue(player,car,seat)
    local aircraft=R.aircraftIssue(player,car)
    if aircraft then return aircraft end
    local owner=R.owner()
    if not car or not owner then return "Select a loaded NPC car." end
    local id=car:getId()
    if not R.managed(car) then return end
    if not R.allowed(id) and Seats.vehicle(player)~=car then return R.closedText("This car is in NPC only mode; new player boarding is disabled.") end
    local seatIssue=R.seatIssue(car,seat)
    if seatIssue then return seatIssue end
    local mp=ProjectALife.DrivingMultiplayer
    local remote=mp and mp.remote[id]
    if remote and remote.busy and not (ProjectALife.DrivingCarMode and ProjectALife.DrivingCarMode.player(id)) then return "The controlling player must park the NPC car and finish crew operations before boarding." end
    local s=owner.sessions[id]
    if s and (s.phase~="seated" or s.detaching or s.joining or s.joinPending or s.drivePending or s.exitAt or s.exitRequested) then
        return "Park the NPC car and finish crew operations before boarding."
    end
    if ProjectALife.DrivingDemo.speed(car)>0.15 then return "Wait for the car to stop before boarding." end
end

function R.aircraftIssue(player,car)
    if not car or not R.player(player) then return end
    local enter=ProjectALife.EndingEnter
    if enter and enter.passes(car) then return end
    local script=car:getScript()
    local name=script and script:getFullName()
    if name=="Base.ALifeHeli" or name=="Base.ALifeBlackHawk" then return "NPC aircraft cannot be boarded." end
end

function R.boardIssue(player,car,seat)
    local aircraft=R.aircraftIssue(player,car)
    if aircraft then return aircraft end
    if not car then return "Select a loaded NPC car." end
    if Seats.vehicle(player) then return "Get out of your current car first." end
    if not R.allowed(car:getId()) then return R.closedText("Choose Player drives or NPC drives / riders for this car first.") end
    if ProjectALife.DrivingDemo.distance(player,car)>10 or math.floor(player:getZ())~=math.floor(car:getZ()) then return "Move within 10 tiles of this car on the same floor." end
    if seat==nil then return end
    local issue=R.seatIssue(car,seat) or R.issue(player,car,seat)
    if issue then return issue end
    if not ProjectALife.DrivingEntry.point(car,seat) then return "Seat "..(seat+1)..": no direct entry door; use another accessible seat." end
    if car:isEnterBlocked(player,seat) then return "Seat "..(seat+1)..": entry door is obstructed. Move the car to clear it." end
end

function R.seat(player,car,preferred)
    if not car then return nil,"Select a loaded NPC car." end
    local context=R.boardIssue(player,car)
    if context then return nil,context end
    if preferred==0 and ProjectALife.DrivingCarMode and ProjectALife.DrivingCarMode.player(car:getId()) then
        local reason=R.boardIssue(player,car,0)
        if reason then return nil,reason end
        return 0
    end
    local best,distance,reasons=nil,math.huge,{}
    for seat=ProjectALife.DrivingCarMode and ProjectALife.DrivingCarMode.player(car:getId()) and 0 or 1,car:getMaxPassengers()-1 do
        local issue=R.boardIssue(player,car,seat)
        local point=ProjectALife.DrivingEntry.point(car,seat)
        if not issue then
            if seat==preferred then return seat end
            local d=(player:getX()-point.x)^2+(player:getY()-point.y)^2
            if d<distance then best,distance=seat,d end
        else reasons[#reasons+1]=issue end
    end
    if best then return best end
    return nil,"No usable player seat. "..table.concat(reasons," ")
end

function R.describe(player,car)
    local seats={}
    for seat=0,car:getMaxPassengers()-1 do
        seats[#seats+1]=R.seatIssue(car,seat) or ("Seat "..(seat+1)..": empty and unreserved.")
    end
    local seat,reason=R.seat(player,car)
    return "Player boarding: "..(seat and ("ready for seat "..(seat+1)) or reason).." | "..table.concat(seats," ")
end

function R.unlock(car,seat)
    local part=car:getPassengerDoor(seat)
    local door=part and part:getDoor()
    if door and door:isLocked() then
        door:setLocked(false)
        if isServer() then car:transmitPartDoor(part) end
    end
end

R.lift={holdMinutes=1,lifts={},metrics={granted=0,extended=0,expired=0,held=0,open=0}}

function R.liftOn()
    local E=ProjectALife.Experiments
    return E~=nil and type(E.enabled)=="function" and E.enabled("npc_car_lift")==true
end

function R.closedText(text)
    if R.liftOn() then return text.." Talk to the crew and ask for a ride" end
    return text
end

function R.playerAboard(car)
    for seat=0,car:getMaxPassengers()-1 do
        if R.player(car:getCharacter(seat)) then return true end
    end
    return false
end

function R.freeSeat(car)
    for seat=1,car:getMaxPassengers()-1 do
        if not R.seatIssue(car,seat) then return seat end
    end
    return nil
end

function R.sessionBusy(s)
    if not s then return false end
    if s.phase~="seated" then return true end
    return (s.detaching or s.joining or s.joinPending or s.drivePending or s.exitAt or s.exitRequested) and true or false
end

function R.grantLift(id,untilH,uid)
    local o=R.owner()
    if not o or type(id)~="number" or type(untilH)~="number" then return false end
    o.allowRiders=o.allowRiders or {}
    local row=R.lift.lifts[id]
    if not row then
        if o.allowRiders[id]==true then
            R.lift.metrics.open=R.lift.metrics.open+1
            return true,"open"
        end
        row={riders=o.allowRiders[id]}
        R.lift.lifts[id]=row
        R.lift.metrics.granted=R.lift.metrics.granted+1
    else R.lift.metrics.extended=R.lift.metrics.extended+1 end
    row.untilH,row.uid=untilH,uid
    o.allowRiders[id]=true
    if ProjectALife.DrivingMultiplayer then ProjectALife.DrivingMultiplayer.broadcastAt=0 end
    return true,"lift"
end

function R.endLift(o,id,row)
    R.lift.lifts[id]=nil
    R.lift.metrics.expired=R.lift.metrics.expired+1
    local mode=o.carModes and o.carModes[id]
    if not o.allowRiders or o.allowRiders[id]~=true or mode=="mixed" or mode=="player" then return false end
    o.allowRiders[id]=row.riders
    return true
end

function R.liftTick(nowH)
    local o=R.owner()
    if not o or type(nowH)~="number" then return 0 end
    local due={}
    for id,row in pairs(R.lift.lifts) do
        if nowH>=row.untilH then due[#due+1]=id end
    end
    local ended=0
    for _,id in ipairs(due) do
        local row=R.lift.lifts[id]
        local car=getVehicleById(id)
        if car and R.playerAboard(car) then
            row.untilH=nowH+R.lift.holdMinutes/60
            R.lift.metrics.held=R.lift.metrics.held+1
        elseif R.endLift(o,id,row) then ended=ended+1 end
    end
    if ended>0 and ProjectALife.DrivingMultiplayer then ProjectALife.DrivingMultiplayer.broadcastAt=0 end
    return ended
end

return R
