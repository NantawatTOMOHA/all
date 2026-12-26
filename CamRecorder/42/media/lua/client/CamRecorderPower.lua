require "CamRecorderDevices"
require "PZVideoLocale"
require "PZVideoNetwork"
PZVideoPower={hoursPerBattery=40}
local P=PZVideoPower
local tracked={}
local pending,drags={},{}
local function allowed() return VideoLab and VideoLab.labProfile() and not isServer() end
local function state(camera) return camera:getModData().pzVideoCamera end
local function hours() return getGameTime():getWorldAgeHours() end
local function stopDevice(id)
    if FixedProbe.recordingActive and FixedProbe.recordingActive(id) then
        FixedProbe.stop()
    elseif FixedProbe.deviceId()==id and FixedProbe.stopLivePreview then
        FixedProbe.stopLivePreview()
    end
end
local function square(camera)
    if PZVideoDevices.isFixture(camera) then return camera:getSquare() end
    local world=camera:getWorldItem();return world and world:getSquare()
end
function P.track(camera)
    local d=state(camera);if d and (not tracked[d.id] or tracked[d.id].camera~=camera) then tracked[d.id]={camera=camera,last=hours()} end
end
function P.hasSupply(camera)
    if PZVideoDevices.usesGrid(camera) then
        local sq=square(camera)
        return sq and getCell():getGridSquare(sq:getX(),sq:getY(),sq:getZ())==sq and (sq:haveElectricity() or sq:hasGridPower()) or false
    end
    local d=state(camera);return d and d.battery and d.battery.charge>0 or false
end
function P.on(camera)
    if PZVideoDevices.isSecurity(camera) then return P.hasSupply(camera) end
    local d=state(camera);return d and d.powered==true and P.hasSupply(camera)
end
function P.status(camera)
    if PZVideoDevices.usesGrid(camera) then return P.hasSupply(camera) and CamRecorderText("GridPower") or CamRecorderText("NoPower") end
    local d=state(camera);return d and d.battery and CamRecorderText("Battery",d.battery.charge*100) or CamRecorderText("NoBattery")
end
function P.recording(camera)
    local d=state(camera)
    if not d then return false end
    if FixedProbe.recordingActive then return FixedProbe.recordingActive(d.id) end
    return FixedProbe.busy() and FixedProbe.deviceId()==d.id or false
end
function P.busy(camera)
    local d=camera and state(camera);return d and pending[d.id]~=nil or false
end
local function request(camera,action,battery,playerNum)
    local d=camera and state(camera);local player=getSpecificPlayer(playerNum or 0)
    if not isClient() or not d or not player or P.busy(camera) then return false end
    local args={requestId=getRandomUUID(),cameraId=d.id,action=action,batteryId=d.battery and d.battery.id or "",charge=d.battery and d.battery.charge or 0,powered=d.powered==true}
    args.cameraItemId=camera:getID()
    if battery then args.batteryItemId=battery:getID() end
    local world=camera:getWorldItem()
    if world then
        local sq=world:getSquare();if not sq then return false end
        args.source="world";args.x=sq:getX();args.y=sq:getY();args.z=sq:getZ()
    elseif player:getInventory():contains(camera,true) then args.source="inventory"
    else return false end
    pending[d.id]={requestId=args.requestId,camera=camera,playerNum=playerNum or 0,action=action,batteryId=args.batteryId}
    sendClientCommand(player,CamRecorderNet.module,"powerAction",args)
    return true
end
function P.persist(camera,playerNum)
    if not camera or PZVideoDevices.usesGrid(camera) then return false end
    if isClient() then
        local d=state(camera);if not d or not d.battery then return false end
        local wait=pending[d.id]
        if wait and wait.action=="sync" then wait.nextPower=d.powered==true;wait.nextCharge=d.battery.charge;return true end
        return request(camera,"sync",nil,playerNum)
    end
    if PZVideoDevices.persist then PZVideoDevices.persist(camera) end
    return true
end
function P.dragReturned(camera)
    local d=camera and state(camera);local wait=d and pending[d.id];if wait then wait.drag=true end
end
local function result(module,command,args)
    if module~=CamRecorderNet.module or command~="powerResult" or type(args)~="table" then return end
    local wait=pending[args.cameraId]
    if not wait or wait.requestId~=args.requestId then return end
    pending[args.cameraId]=nil
    local d=state(wait.camera);if not d or d.id~=args.cameraId then return end
    local wasOn=d.powered
    if args.cameraKnown then
        local b=args.battery
        d.battery=b and {version=2,id=b.id,charge=b.charge,condition=b.condition} or nil
        d.powered=args.powered==true and b~=nil and b.charge>0
        P.track(wait.camera)
        if tracked[d.id] then tracked[d.id].last=hours();tracked[d.id].lastSync=getTimestampMs and getTimestampMs() or 0;tracked[d.id].savedCharge=d.battery and d.battery.charge;tracked[d.id].savedPower=d.powered end
    end
    if wait.nextPower~=nil and d.battery and (not wait.batteryId or wait.batteryId=="" or wait.batteryId==d.battery.id) then
        local charge=math.min(d.battery.charge,wait.nextCharge or d.battery.charge)
        local wanted=wait.nextPower and charge>0
        if d.powered~=wanted or d.battery.charge~=charge then
            d.powered=wanted;d.battery.charge=charge;P.persist(wait.camera,wait.playerNum)
        end
    end
    if (args.success and wait.action=="remove") or (wasOn and not d.powered) then stopDevice(d.id) end
    if args.success and args.batteryItemId and wait.drag then drags[#drags+1]={playerNum=wait.playerNum,itemId=args.batteryItemId,left=120} end
    if not args.success then print("[CamRecorder battery] Server rejected "..tostring(args.cameraId)..": "..tostring(args.reason)) end
end
Events.OnServerCommand.Add(result)
function P.insert(camera,battery,playerNum)
    if not allowed() or P.busy(camera) or P.recording(camera) or PZVideoDevices.usesGrid(camera) then return false end
    local d=state(camera);local player=getSpecificPlayer(playerNum)
    if not d or d.battery or not player or not battery or battery:getFullType()~="Base.Battery" or not player:getInventory():contains(battery,true) then return false end
    local charge=battery:getCurrentUsesFloat();if charge<=0 then return false end
    local container=battery:getContainer();if not container then return false end
    if isClient() then return request(camera,"insert",battery,playerNum) end
    local condition=battery:getCondition();container:Remove(battery)
    d.battery={version=1,charge=math.min(1,charge),condition=condition};d.powered=false;P.track(camera)
    if tracked[d.id] then tracked[d.id].last=hours() end
    P.persist(camera,playerNum)
    return true
end
function P.insertFirst(camera,playerNum)
    local items=getSpecificPlayer(playerNum):getInventory():getAllTypeRecurse("Base.Battery")
    for i=0,items:size()-1 do if P.insert(camera,items:get(i),playerNum) then return true end end
    return false
end
function P.addMenu(menu,camera,playerNum)
    if not camera or PZVideoDevices.usesGrid(camera) then return end
    local d=state(camera);if not d then return end
    local player=getSpecificPlayer(playerNum);if not player then return end
    if d.battery then
        local option=menu:addOption(CamRecorderText("RemoveBattery",d.battery.charge*100),camera,P.remove,playerNum)
        option.notAvailable=P.busy(camera) or P.recording(camera)
        return
    end
    local items=player:getInventory():getAllTypeRecurse("Base.Battery")
    local added=false
    for i=0,items:size()-1 do
        local battery=items:get(i)
        if battery:getCurrentUsesFloat()>0 then
            menu:addOption(CamRecorderText("InsertBattery",battery:getCurrentUsesFloat()*100),camera,P.insert,battery,playerNum)
            added=true
        end
    end
    if not added then local option=menu:addOption(CamRecorderText("InsertBatteryNeed"),nil,nil);option.notAvailable=true end
end
function P.remove(camera,playerNum)
    if not allowed() or P.busy(camera) or P.recording(camera) or PZVideoDevices.usesGrid(camera) then return false end
    local d=state(camera);local player=getSpecificPlayer(playerNum)
    if not d or not d.battery or not player then return false end
    if isClient() then return request(camera,"remove",nil,playerNum) end
    local item=player:getInventory():AddItem("Base.Battery");if not item then return false end
    item:setCurrentUsesFloat(d.battery.charge);item:setCondition(d.battery.condition or 10);d.battery=nil;d.powered=false
    P.persist(camera,playerNum)
    stopDevice(d.id)
    return true,item
end
function P.update()
    if not allowed() then return end
    local now=hours();local player=getSpecificPlayer(0)
    for id,entry in pairs(tracked) do
        local camera=entry.camera;local d=state(camera);local sq=square(camera)
        local present=sq and getCell():getGridSquare(sq:getX(),sq:getY(),sq:getZ())==sq
        if not sq and not PZVideoDevices.isFixture(camera) then present=player and player:getInventory():contains(camera,true) end
        local delta=math.max(0,now-entry.last);entry.last=now
        if not present then tracked[id]=nil;if PZVideoDevices.isFixture(camera) and PZVideoFixtures then PZVideoFixtures.loaded[id]=nil end
        elseif d and d.powered and not PZVideoDevices.usesGrid(camera) then
            if d.battery then d.battery.charge=math.max(0,d.battery.charge-delta/P.hoursPerBattery) end
            if not d.battery or d.battery.charge<=0 then
                d.powered=false
                stopDevice(id)
                if d.battery and P.persist(camera,0) then entry.lastSync=getTimestampMs and getTimestampMs() or 0 end
            end
        end
        if isClient() and present and d and d.battery then
            local stamp=getTimestampMs and getTimestampMs() or 0
            if stamp-(entry.lastSync or 0)>=5000 and (entry.savedCharge~=d.battery.charge or entry.savedPower~=d.powered) and P.persist(camera,0) then entry.lastSync=stamp end
        end
    end
    for i=#drags,1,-1 do
        local wait=drags[i];local owner=getSpecificPlayer(wait.playerNum);local inv=owner and owner:getInventory()
        local item=inv and inv.getItemById and inv:getItemById(wait.itemId)
        if item then
            if ISMouseDrag and not ISMouseDrag.dragging then ISMouseDrag.dragging={item};ISMouseDrag.draggingFocus=nil end
            table.remove(drags,i)
        else wait.left=wait.left-1;if wait.left<=0 then table.remove(drags,i) end end
    end
end
Events.OnTick.Add(P.update)
Events.OnSave.Add(function()
    if not allowed() then return end
    for _,entry in pairs(tracked) do local d=state(entry.camera);if d and d.battery then P.persist(entry.camera,0) end end
end)
Events.LoadGridsquare.Add(function(sq)
    if not VideoLab or isServer() or not VideoLab.worldProfile() then return end
    local items=sq:getWorldObjects()
    for i=0,items:size()-1 do local item=items:get(i):getItem();if PZVideoDevices.isCamera(item) then P.track(item) end end
end)
Events.OnGameStart.Add(function()
    if not allowed() then return end
    pending={};drags={}
    for _,entry in pairs(tracked) do entry.last=hours() end
    local player=getSpecificPlayer(0);if not player then return end
    for _,kind in ipairs(PZVideoDevices.types) do
        local items=player:getInventory():getAllTypeRecurse(kind);for i=0,items:size()-1 do P.track(items:get(i)) end
    end
end)
