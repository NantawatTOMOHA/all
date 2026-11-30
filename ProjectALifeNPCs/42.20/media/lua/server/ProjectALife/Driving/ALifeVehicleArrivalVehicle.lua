require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Driving/ALifeVehicleProfiles"
require "ProjectALife/Driving/ALifeCarSpawnCondition"
require "ProjectALife/Driving/ALifeVehicleList"
require "ProjectALife/Driving/ALifeCarPowerGuard"
require "ProjectALife/Core/ALifeOptions"

local V={script="Base.CarNormal"}
ProjectALife.VehicleArrivalVehicle=V

function V.night()
    local hour=getGameTime():getTimeOfDay()
    return hour>=20 or hour<6
end

function V.condition(car,roll)
    car:repair()
    for index=0,car:getPartCount()-1 do
        local part=car:getPartByIndex(index)
        local id=part:getId()
        local cosmetic=id:find("Door") or id:find("Window") or id=="EngineDoor" or id=="TruckBed"
        local condition=(id=="Engine" or id=="Battery") and 100 or (cosmetic and roll(35,86) or roll(65,96))
        part:setCondition(condition)
        local item=part:getInventoryItem()
        if item then
            item:setCondition(condition)
            part:doInventoryItemStats(item,part:getMechanicSkillInstaller())
        end
        if id=="Battery" and item then item:setUsedDelta(1) end
        local door=part:getDoor()
        if door then door:setOpen(false) door:setLocked(true) car:transmitPartDoor(part) end
        local window=part:getWindow()
        if window then window:setOpen(false) car:transmitPartWindow(part) end
        car:transmitPartCondition(part)
        car:transmitPartItem(part)
        car:transmitPartModData(part)
    end
    local tank=car:getPartById("GasTank")
    if not tank or tank:getContainerCapacity()<=0 then return false,"Arrival car has no usable fuel tank." end
    tank:setContainerContentAmount(tank:getContainerCapacity()*roll(25,66)/100)
    car:transmitPartModData(tank)
    ProjectALife.CarPowerGuard.write(car,100,{owned=true,power=car:getScript():getEngineForce()})
    car:setHotwired(false)
    car:setRust(roll(10,66)/100)
    car:transmitRust()
    local worn=ProjectALife.Cars2Server
    if worn~=nil and type(worn.applyState)=="function" then pcall(worn.applyState,car,function() return roll(0,1000)/1000 end) end
    local ready,why=ProjectALife.CarSpawnCondition.prepare(car)
    if not ready then return false,why end
    car:setHeadlightsOn(V.night())
    return true
end

function V.park(car)
    if not car or car:getDriver()~=nil then return false end
    if car:isEngineRunning() then car:shutOff() end
    car:setHeadlightsOn(false)
    local demo=ProjectALife.DrivingDemo
    if demo and type(demo.restoreWheels)=="function" then pcall(demo.restoreWheels,car) end
    return true
end

V.wrecked={engine=5,fuelLow=1,fuelHigh=4,battery=0.1}

function V.wreck(car,roll)
    if not car then return false end
    roll=roll or function(a,b) return ZombRand(a,b) end
    local engine=car:getPartById("Engine")
    if engine then
        engine:setCondition(V.wrecked.engine)
        local item=engine:getInventoryItem()
        if item then
            item:setCondition(V.wrecked.engine)
            engine:doInventoryItemStats(item,engine:getMechanicSkillInstaller())
        end
        car:transmitPartCondition(engine)
        car:transmitPartItem(engine)
    end
    ProjectALife.CarPowerGuard.write(car,V.wrecked.engine,{owned=true,power=car:getScript():getEngineForce()})
    local tank=car:getPartById("GasTank")
    if tank and tank:getContainerCapacity()>0 then
        tank:setContainerContentAmount(tank:getContainerCapacity()*roll(V.wrecked.fuelLow,V.wrecked.fuelHigh)/100)
        car:transmitPartModData(tank)
    end
    local battery=car:getPartById("Battery")
    local cell=battery and battery:getInventoryItem()
    if cell then
        cell:setUsedDelta(V.wrecked.battery)
        car:transmitPartItem(battery)
    end
    if car:isEngineRunning() then car:shutOff() end
    car:setHeadlightsOn(false)
    car:updatePartStats()
    return true
end

function V.remove(car)
    if not car then return end
    for seat=0,car:getMaxPassengers()-1 do
        if car:getCharacter(seat) then return false end
    end
    local demo=ProjectALife.DrivingDemo
    if demo~=nil and type(demo.restoreWheels)=="function" then pcall(demo.restoreWheels,car) end
    car:permanentlyRemove()
    return true
end

function V.choice(factionId,count)
    local Custom=ProjectALife.CustomFactions
    local Catalog=ProjectALife.Catalog
    local faction=factionId and Catalog and Catalog.faction(factionId)
    local arrival=faction and faction.arrival or {}
    local choice={script=V.script,color=Custom and Custom.arrivalColor(tostring(arrival.color or ""))}
    local wanted=tostring(arrival.vehicle or "")
    local profiles=ProjectALife.VehicleProfiles
    local minSeats=math.max(2,math.ceil((tonumber(count) or 1)/2))
    local function pooled()
        if not profiles or not profiles.poolsOn() then return nil end
        local seed=ZombRand(1000000)+1
        local picked,_,paint=profiles.forFaction(factionId,seed,{minSeats=minSeats,maxLength=profiles.limits.sceneLength})
        if picked then choice.script=picked end
        if picked and paint and not choice.color then choice.color=paint end
        return picked
    end
    if wanted=="" then pooled() return choice end
    local script=Custom and Custom.vehicleScript(wanted)
    if not script then
        pooled()
        return choice,"Faction vehicle "..wanted.." is not installed; using "..choice.script.."."
    end
    local seats=script:getPassengerCount()
    local why=profiles and profiles.discoveryOn() and profiles.refusal(wanted) or nil
    if why then
        pooled()
        return choice,"Faction vehicle "..wanted.." is not drivable ("..why.."); using "..choice.script.."."
    end
    if seats*2<count then
        pooled()
        return choice,"Faction vehicle "..wanted.." has "..seats.." seats, too few for "..count.." NPCs in two cars; using "..choice.script.."."
    end
    choice.script=wanted
    return choice
end

function V.paint(car,color)
    if not color then return end
    car:setColorHSV(color.h,color.s,color.v)
    car:transmitColorHSV()
end

function V.create(site,requestId,script,color)
    local nextPoint=site.route[1]
    local angle=math.atan2(-(nextPoint.y-site.y),nextPoint.x-site.x)
    local index=math.floor(angle/(math.pi/4)+0.5)
    if index<0 then index=index+8 end
    if index>=8 then index=index-8 end
    local directions={[0]=6,[1]=7,[2]=0,[3]=1,[4]=2,[5]=3,[6]=4,[7]=5}
    local lane=ProjectALife.Cars9
    if lane~=nil and lane.on("place_road") then
        local refusal=lane.placementRefusal(site.x,site.y,math.atan2(nextPoint.y-site.y,nextPoint.x-site.x))
        if refusal~=nil then
            lane.count("refused")
            return nil,"The arrival site is not on a road ("..refusal..")."
        end
        lane.count("placed")
    end
    local car=addVehicleDebug(script or V.script,IsoDirections.fromIndex(directions[index]),-1,
        getCell():getGridSquare(math.floor(site.x),math.floor(site.y),0))
    if not car then return nil,"Vehicle creation was refused." end
    local seats={}
    local ok,refusal=pcall(V.fit,car,requestId,seats)
    if not ok or refusal~=nil then V.remove(car) return nil,tostring(refusal) end
    if color then pcall(V.paint,car,color) end
    local demo=ProjectALife.DrivingDemo
    if demo~=nil and type(demo.freeWheels)=="function" then
        local freed,why=pcall(demo.freeWheels,car,getTimestampMs())
        ProjectALife.DrivingLog.add("Arrival wheels: car="..tostring(car:getId()).." "..(freed and ("brake released while empty, field now "..tostring(car:getBrakingForce())) or ("release failed: "..tostring(why))))
    end
    return car,seats
end

function V.roll(a,b) return ZombRand(a,b) end

V.doors={everyMs=2000,nearTiles=15,awhileMs=60000,lastMs=0,away={},metrics={scans=0,unlocked=0,dead=0,bailed=0,away=0,empty=0,keyed=0}}

function V.doorsOn()
    local lab=ProjectALife.Experiments
    return lab~=nil and type(lab.enabled)=="function" and lab.enabled("npccar_doors")==true
end

function V.openWhenEmpty()
    local options=ProjectALife.Options
    return options~=nil and type(options.flag)=="function" and options.flag("Car_ArrivalDoorsOpenWhenEmpty")==true
end

function V.noteCrew(car,uid)
    if not car or uid==nil then return end
    local data=car:getModData()
    local crew=type(data.ProjectALifeArrivalCrew)=="table" and data.ProjectALifeArrivalCrew or {}
    for _,known in ipairs(crew) do if known==tostring(uid) then return end end
    crew[#crew+1]=tostring(uid)
    data.ProjectALifeArrivalCrew=crew
    V.noteGroup(data,uid)
end

function V.noteBail(car)
    if car then car:getModData().ProjectALifeArrivalBailed=true end
end

function V.keyedOn()
    local lab=ProjectALife.Experiments
    return lab~=nil and type(lab.enabled)=="function" and lab.enabled("relfix_doors_keyed")==true
end

function V.keyed(car,data)
    if not V.keyedOn() then return false end
    if data.ProjectALifePlayerTouched==true or data.ProjectALifeCarClaimed==true then return true end
    local sweep=ProjectALife.CarSweep
    return sweep~=nil and type(sweep.keyHeld)=="function" and sweep.keyHeld(car)==true
end

function V.noteGroup(data,uid)
    if data.ProjectALifeArrivalGroup~=nil or not V.keyedOn() then return end
    local registry=ProjectALife.ActorRegistry
    local actor=registry~=nil and type(registry.read)=="function" and registry.read(uid) or nil
    local memory=actor~=nil and type(actor.memory)=="table" and actor.memory or nil
    if memory~=nil and memory.groupId~=nil then data.ProjectALifeArrivalGroup=tostring(memory.groupId) end
end

function V.partyGroup(group)
    local party=ProjectALife.Party
    if party==nil or type(party.store)~="function" then return false end
    local store=party.store()
    local entry=type(store)=="table" and type(store.byGroup)=="table" and store.byGroup[group] or nil
    if type(entry)~="table" or type(entry.members)~="table" then return false end
    for _ in pairs(entry.members) do return true end
    return false
end

-- a companion, a crew in a player party or one that left the arrival group no longer guards the car
function V.leftCrew(car,actor)
    if not V.keyedOn() then return false end
    local memory=type(actor.memory)=="table" and actor.memory or nil
    if memory==nil then return false end
    if type(memory.companion)=="table" then return true end
    if memory.groupId~=nil and V.partyGroup(memory.groupId) then return true end
    local known=car:getModData().ProjectALifeArrivalGroup
    return known~=nil and tostring(memory.groupId)~=known
end

function V.unlockDoors(car)
    local count=0
    for index=0,car:getPartCount()-1 do
        local part=car:getPartByIndex(index)
        local door=part and part:getDoor()
        if door and door:isLocked() then
            door:setLocked(false)
            car:transmitPartDoor(part)
            count=count+1
        end
    end
    return count
end

function V.crewState(car,crew)
    for seat=0,car:getMaxPassengers()-1 do
        local body=car:getCharacter(seat)
        if body and not body:isDead() then return "seated" end
    end
    local registry,demo=ProjectALife.ActorRegistry,ProjectALife.DrivingDemo
    local living=false
    local cx,cy,reach=car:getX(),car:getY(),V.doors.nearTiles
    for _,uid in ipairs(crew) do
        local actor=registry and registry.read(uid)
        if actor and actor.lifecycle~="dead" then
            living=true
            local npc=demo and type(demo.findNpc)=="function" and demo.findNpc(uid,actor.generation) or nil
            if npc and not npc:isDead() and math.abs(npc:getX()-cx)<=reach and math.abs(npc:getY()-cy)<=reach and not V.leftCrew(car,actor) then return "near" end
        end
    end
    if #crew>0 and not living then return "dead" end
    return "away"
end

V.doors.still={}
V.doors.stillN=0
V.doors.stuckMs=600000
V.doors.stuckTiles=6

function V.offOpen()
    local arrivals=ProjectALife.VehicleArrivals
    return arrivals~=nil and type(arrivals.carsOff)=="function" and arrivals.carsOff(nil)==true
end

function V.stuckOn()
    local lab=ProjectALife.Experiments
    return lab~=nil and type(lab.enabled)=="function" and lab.enabled("veh_doors_stuck")==true
end

-- veh_doors_stuck: a car that has not left a 6 tile spot for 10 minutes with its crew seated opens its doors
function V.stuck(car,id,state,now)
    local d=V.doors
    if state~="seated" or not V.stuckOn() then
        d.still[id]=nil
        return nil
    end
    local x,y=car:getX(),car:getY()
    local s=d.still[id]
    if s==nil or (x-s.x)^2+(y-s.y)^2>d.stuckTiles^2 then
        if s==nil then
            d.stillN=d.stillN+1
            if d.stillN>64 then d.still,d.stillN={},1 end
        end
        d.still[id]={x=x,y=y,at=now}
        return nil
    end
    if now-s.at<d.stuckMs then return nil end
    d.still[id]=nil
    return "stuck"
end

function V.doorsCheck(car,now)
    if type(car.hasModData)=="function" and car:hasModData()~=true then return nil end
    local data=car:getModData()
    if data.ProjectALifeVehicleArrival==nil or data.ProjectALifeArrivalOpen==true then return nil end
    local crew=type(data.ProjectALifeArrivalCrew)=="table" and data.ProjectALifeArrivalCrew or {}
    local state=V.crewState(car,crew)
    local id=car:getId()
    local why=nil
    if V.offOpen() then why="cars_off"
    elseif state=="dead" then why="dead"
    elseif state~="seated" and data.ProjectALifeArrivalBailed==true then why="bailed"
    elseif state~="seated" and #crew>0 and V.openWhenEmpty() then why="empty"
    elseif state=="away" then
        V.doors.away[id]=V.doors.away[id] or now
        if now-V.doors.away[id]>=V.doors.awhileMs then why="away" end
    else V.doors.away[id]=nil end
    if why==nil and V.keyed(car,data) then why="keyed" end
    if why==nil then why=V.stuck(car,id,state,now) end
    if why==nil then return nil end
    V.doors.away[id]=nil
    data.ProjectALifeArrivalOpen=true
    V.unlockDoors(car)
    local m=V.doors.metrics
    m.unlocked=m.unlocked+1
    m[why]=(m[why] or 0)+1
    if ProjectALife.DrivingLog then ProjectALife.DrivingLog.add("Arrival car "..tostring(id).." doors unlocked: "..why..".") end
    return why
end

function V.doorsTick()
    if isClient() or not V.doorsOn() then return end
    local now=getTimestampMs()
    if now-V.doors.lastMs<V.doors.everyMs then return end
    V.doors.lastMs=now
    V.doors.metrics.scans=V.doors.metrics.scans+1
    local list=ProjectALife.VehicleList
    if not list or type(getCell)~="function" then return end
    list.each(getCell(),function(car) if car then V.doorsCheck(car,now) end end)
end

function V.fit(car,requestId,seats)
    local fitted,why=V.condition(car,V.roll)
    if not fitted then return why or "Arrival car failed its condition check." end
    for seat=0,math.min(15,car:getMaxPassengers()-1) do
        if car:isSeatInstalled(seat) and ProjectALife.DrivingEntry.point(car,seat) then seats[#seats+1]=seat end
    end
    if seats[1]~=0 then return "Arrival car has no usable driver seat." end
    local data=car:getModData()
    data.ProjectALifeVehicleArrival=requestId
    local R=ProjectALife.DrivingRoute
    local f=car:getForwardVector(Vector3f.new())
    local blocker=R.scan(car,math.atan2(f:z(),f:x()),0,nil,0)
    if blocker then return "Arrival car space is blocked: "..tostring(blocker.reason) end
    return nil
end

if Events and Events.OnTick then
    if ProjectALife.Handlers~=nil then ProjectALife.Handlers.add("OnTick", "ALifeVehicleArrivalDoors", ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:ALifeVehicleArrivalDoors", V.doorsTick) or V.doorsTick) else Events.OnTick.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:V.doorsTick", V.doorsTick) or V.doorsTick) end
end

return V
