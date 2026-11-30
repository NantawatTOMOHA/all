-- Project RPG 1.10.00: right-click a locked door/vehicle, or the key itself.
local K=require 'RPG_Shared_SkeletonKey'
local Client={}
local pending={}
local nextVehicleCheck={}
local function seconds()
    if getTimestampMs then return getTimestampMs()/1000 end
    return 0
end
local function tr(key,ko,en)
    if type(getText)=='function' then
        local s=getText(key)
        if s and s~=key then return s end
    end
    return en
end
local function message(player,msg)
    if player and player.Say then player:Say(msg) end
end
local function request(player,item,target)
    if not player or not item or not target or (player.isDead and player:isDead()) then return end
    local id=item.getID and item:getID()
    if not K.validId(id) then return end
    if pending[id] and seconds()<pending[id] then return end
    local key=K.findKey(player,id)
    if key~=item or K.uses(item)<=0 then return end
    pending[id]=seconds()+2
    local args={keyId=id,kind=target.kind,x=target.x,y=target.y,z=target.z,
        index=target.index,vehicleId=target.vehicleId}
    if not K.isMultiplayer() then
        if not RPG_SP_SkeletonKeyUnlock then pcall(require,'RPG_Server_SkeletonKey') end
        if RPG_SP_SkeletonKeyUnlock then RPG_SP_SkeletonKeyUnlock(player,args)
        else pending[id]=nil end
    elseif sendClientCommand then
        sendClientCommand(player,K.MODULE,'Unlock',args)
    else pending[id]=nil end
end
-- The vanilla vehicle menu can insert a key with a matching KeyId.
-- Rebind to the car the player is actually driving; the server validates the same seat.
local function firstCarKey(player)
    local inv=player and player.getInventory and player:getInventory()
    local function scan(container,depth)
        if not container or depth>5 or not container.getItems then return nil end
        local arr=container:getItems()
        if not arr then return nil end
        for i=0,arr:size()-1 do
            local it=arr:get(i)
            if K.isKey(it) and K.uses(it)>0 then return it end
            if it and it.getInventory then
                local child=it:getInventory()
                if child and child~=container then
                    local nested=scan(child,depth+1)
                    if nested then return nested end
                end
            end
        end
        return nil
    end
    return scan(inv,0)
end
local function bindVehicleKey(player,item,vehicle)
    if not player or not item or not vehicle or not vehicle.getId or not vehicle.getKeyId then return end
    if not vehicle.isDriver or not vehicle:isDriver(player) then return end
    if not item.getID or not K.validId(item:getID()) or K.uses(item)<=0 then return end
    if K.findKey(player,item:getID())~=item then return end
    local keyId=tonumber(vehicle:getKeyId())
    if not keyId or keyId<=0 or not item.getKeyId then return end
    if item:getKeyId()==keyId then return end
    local args={keyId=item:getID(),vehicleId=vehicle:getId()}
    if not K.isMultiplayer() then
        if not RPG_SP_SkeletonKeyBind then pcall(require,'RPG_Server_SkeletonKey') end
        if RPG_SP_SkeletonKeyBind then RPG_SP_SkeletonKeyBind(player,args) end
    elseif sendClientCommand then
        sendClientCommand(player,K.MODULE,'BindVehicleKey',args)
    end
end
local function onPlayerUpdate(player)
    if not player or not player.getVehicle or (player.isDead and player:isDead()) then return end
    local vehicle=player:getVehicle()
    if not vehicle or not vehicle.isDriver or not vehicle:isDriver(player) then return end
    local slot=player.getPlayerNum and player:getPlayerNum() or 0
    local now=seconds()
    if now>0 and now<(nextVehicleCheck[slot] or 0) then return end
    nextVehicleCheck[slot]=now+1.0
    local item=firstCarKey(player)
    if item then bindVehicleKey(player,item,vehicle) end
end

local function selectedKeys(items)
    local result={}
    local function visit(value)
        if value and type(instanceof)=='function' and instanceof(value,'InventoryItem') then
            if K.isKey(value) then result[#result+1]=value end
        elseif type(value)=='table' then
            if value.item then visit(value.item) end
            if value.items then
                if type(value.items)=='table' then
                    for _,it in ipairs(value.items) do visit(it) end
                elseif value.items.size then
                    for i=0,value.items:size()-1 do visit(value.items:get(i)) end
                end
            end
        end
    end
    if not items then return result end
    if type(items)=='table' then
        for _,value in ipairs(items) do visit(value) end
    elseif items.size then
        for i=0,items:size()-1 do visit(items:get(i)) end
    end
    return result
end
local function nearestTargets(player)
    local doorRef,carRef
    local dDist,cDist=math.huge,math.huge
    local cell=getCell and getCell() or nil
    if not cell then return nil,nil end
    local px,py,pz=player:getX(),player:getY(),player:getZ()
    for z=math.floor(pz),math.floor(pz) do
        for x=math.floor(px)-3,math.floor(px)+3 do
            for y=math.floor(py)-3,math.floor(py)+3 do
                if K.within(player,x+0.5,y+0.5,z,K.DOOR_RADIUS) then
                    local obj,idx=K.doorAt(x,y,z)
                    if obj and idx then
                        local dist=(px-(x+0.5))^2+(py-(y+0.5))^2
                        if dist<dDist then
                            dDist=dist
                            doorRef={kind='door',x=x,y=y,z=z,index=idx}
                        end
                    end
                end
            end
        end
    end
    K.eachVehicle(function(vehicle)
        if vehicle and K.vehicleLocked(vehicle) and vehicle.getId
          and K.within(player,vehicle:getX(),vehicle:getY(),vehicle:getZ(),K.CAR_RADIUS) then
            local dist=(px-vehicle:getX())^2+(py-vehicle:getY())^2
            if dist<cDist then
                cDist=dist
                carRef={kind='vehicle',vehicleId=vehicle:getId()}
            end
        end
    end)
    return doorRef,carRef
end
local function label(item,base)
    return base..' ('..tostring(K.uses(item))..'/'..K.MAX_USES..')'
end
function Client.onInventoryMenu(playerNum,context,items)
    local player=getSpecificPlayer and getSpecificPlayer(playerNum)
    if not player or not context or (player.isDead and player:isDead()) then return end
    for _,item in ipairs(selectedKeys(items)) do
        if K.findKey(player,item:getID())==item then
            local currentVehicle=player.getVehicle and player:getVehicle()
            local inDriverSeat=currentVehicle and currentVehicle.isDriver and currentVehicle:isDriver(player)
            if inDriverSeat then
                context:addOption(tr('UI_RPG_SkeletonKey_Ignition','현재 차량 시동키로 맞추기','Match skeleton key to ignition'),
                    player,bindVehicleKey,item,currentVehicle)
            end
            local door,car=nearestTargets(player)
            if door then context:addOption(label(item,tr('UI_RPG_SkeletonKey_Door','잠긴 문 해제','Unlock nearby door')),
                    player,request,item,door) end
            if car then context:addOption(label(item,tr('UI_RPG_SkeletonKey_Vehicle','잠긴 차량 해제','Unlock nearby vehicle')),
                    player,request,item,car) end
            if not door and not car and not inDriverSeat then
                local opt=context:addOption(label(item,tr('UI_RPG_SkeletonKey_NoTarget','근처에 잠긴 문/차량이 없습니다','No locked door/vehicle nearby')))
                opt.notAvailable=true
            end
            return
        end
    end
end
function Client.onWorldMenu(playerNum,context,worldobjects,test)
    if test or not context or not worldobjects then return end
    local player=getSpecificPlayer and getSpecificPlayer(playerNum)
    if not player or (player.isDead and player:isDead()) then return end
    local inv=player:getInventory()
    if not inv then return end
    -- Find one available key from the actual inventory, including carried bags.
    local function first(container,depth)
        if not container or depth>5 then return nil end
        local arr=container:getItems()
        if not arr then return nil end
        for i=0,arr:size()-1 do
            local item=arr:get(i)
            if K.isKey(item) and K.uses(item)>0 then return item end
            if item and item.getInventory then
                local child=item:getInventory()
                if child and child~=container then
                    local nested=first(child,depth+1)
                    if nested then return nested end
                end
            end
        end
    end
    local item=first(inv,0)
    if not item then return end
    local shownDoor,shownCar={},{ }
    for _,obj in ipairs(worldobjects) do
        if K.isDoorLocked(obj) then
            local target=K.doorRef(obj)
            if target and K.within(player,target.x+0.5,target.y+0.5,target.z,K.DOOR_RADIUS) then
                local tag=target.x..':'..target.y..':'..target.index
                if not shownDoor[tag] then
                    context:addOption(label(item,tr('UI_RPG_SkeletonKey_Door','잠긴 문 해제','Unlock locked door')),
                        player,request,item,target)
                    shownDoor[tag]=true
                end
            end
        end
        local sq=obj and obj.getSquare and obj:getSquare()
        local vehicle=sq and sq.getVehicle and sq:getVehicle()
        if vehicle and K.vehicleLocked(vehicle) and vehicle.getId
           and K.within(player,vehicle:getX(),vehicle:getY(),vehicle:getZ(),K.CAR_RADIUS) then
            local id=vehicle:getId()
            if not shownCar[id] then
                context:addOption(label(item,tr('UI_RPG_SkeletonKey_Vehicle','잠긴 차량 해제','Unlock locked vehicle')),
                    player,request,item,{kind='vehicle',vehicleId=id})
                shownCar[id]=true
            end
        end
    end
end
function Client.onResult(module,cmd,args)
    if module~=K.MODULE or type(args)~='table' then return end
    if cmd=='DoorUnlocked' then
        -- Visual/network reconciliation for other players near an unlocked door.
        local obj=K.doorAt(args.x,args.y,args.z,args.index)
        if obj and K.isDoor(obj) then
            if obj.setLockedByKey then pcall(function() obj:setLockedByKey(false,false) end) end
            if obj.setLockedByPadlock then pcall(function() obj:setLockedByPadlock(false) end) end
            if obj.setLockedByCode then pcall(function() obj:setLockedByCode(0) end) end
            if obj.setLocked then pcall(function() obj:setLocked(false) end)
            elseif obj.setIsLocked then pcall(function() obj:setIsLocked(false) end) end
        end
        return
    end
    if cmd=='KeyBound' then
        local p=getSpecificPlayer and getSpecificPlayer(tonumber(args.playerNum) or 0)
        local item=p and K.findKey(p,args.keyId)
        if item and item.setKeyId and tonumber(args.vehicleKeyId) then
            pcall(function() item:setKeyId(tonumber(args.vehicleKeyId)) end)
        end
        return
    end
    if cmd~='Result' then return end
    pending[args.keyId]=nil
    local p=getSpecificPlayer and getSpecificPlayer(tonumber(args.playerNum) or 0)
    if not p then return end
    if args.ok then
        -- MP: make the local context count match the server response immediately;
        -- server still owns the authoritative change and inventory deletion.
        if K.isMultiplayer() and (tonumber(args.remaining) or 0)>0 then
            local item=K.findKey(p,args.keyId)
            if item then item:getModData()[K.KEY_FIELD]=args.remaining end
        end
        message(p,tr('UI_RPG_SkeletonKey_Success','잠금 해제 성공! 남은 사용 횟수: ','Unlocked! Uses left: ')..tostring(args.remaining))
    else
        message(p,tr('UI_RPG_SkeletonKey_Failed','해제 실패 (잠금 상태/거리/열쇠 확인)','Could not unlock (check lock/distance/key)'))
    end
end
Events.OnFillInventoryObjectContextMenu.Add(Client.onInventoryMenu)
Events.OnFillWorldObjectContextMenu.Add(Client.onWorldMenu)
Events.OnServerCommand.Add(Client.onResult)
require('PRPGE_Tick').AddPlayer(onPlayerUpdate,1,'SkeletonKey')
Events.OnGameStart.Add(function() pending={} nextVehicleCheck={} end)
return Client
