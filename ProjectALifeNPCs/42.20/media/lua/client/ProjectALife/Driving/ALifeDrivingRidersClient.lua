require "ProjectALife/Driving/ALifeDrivingRiders"
require "ProjectALife/Driving/ALifeDrivingDemoClient"
local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
local R=ProjectALife.DrivingRiders
local C=ProjectALife.DrivingDemoClient
C.allowRiders=C.allowRiders or {}

function C.setAllowRiders(id,value)
    if not id or not getVehicleById(id) or C.pending[id] then return end
    if C.setCarMode then return C.setCarMode(id,value and "mixed" or "npc") end
    if isClient() then C.vehicleRequest(id,"allowRiders",{enabled=value==true})
    else C.allowRiders[id]=value==true C.message(value and "Players may use unreserved passenger seats." or "New player boarding disabled. Seated players can still leave.",id) end
end

function C.ride(id,preferred)
    if C.pending[id] then return end
    local player,car=getSpecificPlayer(0),getVehicleById(id)
    local seat,reason=R.seat(player,car,preferred)
    if not seat then C.message(reason,id) return end
    if isClient() then C.vehicleRequest(id,"ride",{seat=seat})
    else R.unlock(car,seat) R.enter(player,car,seat) end
end

function R.enter(player,car,seat)
    R.install()
    local reason=R.boardIssue(player,car,seat)
    if reason then C.message(reason,car:getId()) return end
    R.unlock(car,seat)
    if getPlayerRadialMenu and player.getPlayerNum then
        local radial=getPlayerRadialMenu(player:getPlayerNum())
        if radial and radial:isReallyVisible() then radial:undisplay() end
    end
    C.message("Walking to "..(seat==0 and "the driver seat" or "passenger seat "..(seat+1)).." in car "..car:getId()..".",car:getId())
    ISVehicleMenu.onEnterAux(player,car,seat)
end

function R.install()
    if R.installed then return end
    require "Vehicles/TimedActions/ISEnterVehicle"
    require "Vehicles/TimedActions/ISSwitchVehicleSeat"
    require "Vehicles/ISUI/ISVehicleMenu"
    R.installed=true
    local enterValid=ISEnterVehicle.isValid
    ISEnterVehicle.isValid=function(action)
        local aircraft=R.aircraftIssue(action.character,action.vehicle)
        if aircraft then C.message(aircraft,action.vehicle:getId()) return false end
        if not action.started and R.issue(action.character,action.vehicle,action.seat) then return false end
        return enterValid(action)
    end
    local enterStart=ISEnterVehicle.start
    ISEnterVehicle.start=function(action)
        local aircraft=R.aircraftIssue(action.character,action.vehicle)
        if aircraft then C.message(aircraft,action.vehicle:getId()) action:forceStop() return end
        return enterStart(action)
    end
    local switchValid=ISSwitchVehicleSeat.isValid
    ISSwitchVehicleSeat.isValid=function(action)
        if R.issue(action.character,Seats.vehicle(action.character),action.seatTo) then return false end
        return switchValid(action)
    end
    for _,name in ipairs({"onEnter","onEnter2"}) do
        local original=ISVehicleMenu[name]
        if original then
            ISVehicleMenu[name]=function(player,car,seat)
                if R.managed(car) and player==getSpecificPlayer(0) and not Seats.vehicle(player) then
                    return C.ride(car:getId(),seat)
                end
                local reason=R.issue(player,car,seat)
                if reason then C.message(reason,car:getId()) return end
                return original(player,car,seat)
            end
        end
    end
    local enter=ProjectALife.EndingEnterClient
    if enter and enter.install then enter.install() end
end

if Events.OnGameStart then Events.OnGameStart.Add(R.install) end
