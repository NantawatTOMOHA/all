-- Project RPG 1.10.00: server-authoritative 3-use Skeleton Key.
local K=require 'RPG_Shared_SkeletonKey'
local Service={}

local function sendResult(player,args)
    args.playerNum=player and player.getPlayerNum and player:getPlayerNum() or 0
    if not K.isMultiplayer() then
        if triggerEvent then triggerEvent('OnServerCommand',K.MODULE,'Result',args) end
    elseif sendServerCommand then
        sendServerCommand(player,K.MODULE,'Result',args)
    end
end
local function fail(player,keyId,code)
    sendResult(player,{ok=false,keyId=keyId,reason=code})
    return false
end
local function removeSync(player,inv,item)
    if not K.isMultiplayer() then return end
    if player.sendRemoveItemFromContainer then
        pcall(function() player:sendRemoveItemFromContainer(inv,item) end)
    elseif sendRemoveItemFromContainer then
        pcall(function() sendRemoveItemFromContainer(inv,item) end)
    end
end
local function updateSync(player,item)
    if not K.isMultiplayer() then return end
    if player.syncItemModData then pcall(function() player:syncItemModData(item) end) end
    if item.transmitModData then pcall(function() item:transmitModData() end) end
end
local function unlockDoor(obj)
    if not K.isDoorLocked(obj) then return false end
    -- Barricades are never bypassed or destroyed by this key.
    -- Do not consume if the object does not support changing its lock.
    local ok=pcall(function()
        if obj.setLockedByKey then obj:setLockedByKey(false,true) end
        if obj.setLockedByPadlock then obj:setLockedByPadlock(false) end
        if obj.setLockedByCode then obj:setLockedByCode(0) end
        if obj.setLocked then obj:setLocked(false)
        elseif obj.setIsLocked then obj:setIsLocked(false) end
        if obj.syncIsoThumpable then obj:syncIsoThumpable() end
    end)
    if not ok then return false end
    return not K.isDoorLocked(obj)
end
local function unlockVehicle(vehicle)
    if not K.vehicleLocked(vehicle) then return false end
    -- A vehicle is one target; opening all of its locked doors costs one use.
    local changed=0
    for i=0,vehicle:getPartCount()-1 do
        local part=vehicle:getPartByIndex(i)
        local door=part and part.getDoor and part:getDoor()
        if door and door.isLocked and door:isLocked() then
            local success=pcall(function() door:setLocked(false) end)
            if success and not door:isLocked() then
                changed=changed+1
                if vehicle.transmitPartDoor then
                    pcall(function() vehicle:transmitPartDoor(part) end)
                end
            end
        end
    end
    return changed>0
end
function Service.use(player,args)
    if isClient and isClient() and not (isServer and isServer()) then return false end
    if not player or type(args)~='table' or not K.validId(args.keyId) then return false end
    if player.isDead and player:isDead() then return fail(player,args.keyId,'Dead') end
    local item,container=K.findKey(player,args.keyId)
    if not item or not container then return fail(player,args.keyId,'Missing') end
    local remaining=K.uses(item)
    if remaining<=0 then return fail(player,args.keyId,'Empty') end
    local valid=false
    local target=nil
    if args.kind=='door' then
        local x,y,z=tonumber(args.x),tonumber(args.y),tonumber(args.z)
        local idx=tonumber(args.index)
        if x and y and z and idx and x==math.floor(x) and y==math.floor(y)
           and z==math.floor(z) and K.within(player,x+0.5,y+0.5,z,K.DOOR_RADIUS) then
            target=K.doorAt(x,y,z,idx)
            valid=target and K.isDoorLocked(target)
        end
    elseif args.kind=='vehicle' then
        target=K.vehicleById(args.vehicleId)
        valid=target and target.getX and target.getY and target.getZ
           and K.within(player,target:getX(),target:getY(),target:getZ(),K.CAR_RADIUS)
           and K.vehicleLocked(target)
    end
    if not valid then return fail(player,args.keyId,'NotLockedOrTooFar') end
    -- Mutate only a validated and currently locked target.
    local success=false
    if args.kind=='door' then success=unlockDoor(target)
    else success=unlockVehicle(target) end
    if not success then return fail(player,args.keyId,'Failed') end
    -- B42 IsoDoor can have two independent lock flags; sync both states to
    -- clients which have already loaded the square. Server stays authoritative.
    if args.kind=='door' and K.isMultiplayer() and getOnlinePlayers and sendServerCommand then
        local ref=K.doorRef(target)
        local players=getOnlinePlayers()
        if ref and players then
            for i=0,players:size()-1 do
                local watcher=players:get(i)
                if watcher then sendServerCommand(watcher,K.MODULE,'DoorUnlocked',ref) end
            end
        end
    end
    remaining=remaining-1
    if remaining<=0 then
        -- The third success consumes the key completely.
        local removed=pcall(function() container:Remove(item) end)
        if removed then removeSync(player,container,item)
        else
            -- Defensive fallback: mark spent if a container refuses removal.
            item:getModData()[K.KEY_FIELD]=0
            updateSync(player,item)
        end
    else
        item:getModData()[K.KEY_FIELD]=remaining
        updateSync(player,item)
    end
    sendResult(player,{ok=true,keyId=args.keyId,remaining=remaining,kind=args.kind})
    return true
end

-- Bind the EXISTING skeleton key to the vehicle's native ignition key ID.
-- This is not hotwiring: only the authenticated driver holding the real item can bind it.
-- No charges are consumed here; the 3-use lock-unlock path above is unchanged.
function Service.bindVehicleKey(player,args)
    if isClient and isClient() and not (isServer and isServer()) then return false end
    if not player or type(args)~='table' or not K.validId(args.keyId) then return false end
    if player.isDead and player:isDead() then return false end
    local vehicle=player.getVehicle and player:getVehicle()
    if not vehicle or not vehicle.getId or not vehicle.getKeyId or not vehicle.isDriver then return false end
    if tonumber(args.vehicleId)~=vehicle:getId() or not vehicle:isDriver(player) then return false end
    local item=K.findKey(player,args.keyId)
    if not item or K.uses(item)<=0 or not item.setKeyId then return false end
    local vehicleKeyId=tonumber(vehicle:getKeyId())
    if not vehicleKeyId or vehicleKeyId<=0 or vehicleKeyId~=math.floor(vehicleKeyId) then return false end
    -- Never alter the lock/hotwire state or create duplicate car keys.
    local ok=pcall(function() item:setKeyId(vehicleKeyId) end)
    if not ok then return false end
    updateSync(player,item)
    local reply={keyId=args.keyId,vehicleId=vehicle:getId(),vehicleKeyId=vehicleKeyId,
                 playerNum=player.getPlayerNum and player:getPlayerNum() or 0}
    if not K.isMultiplayer() then
        if triggerEvent then triggerEvent('OnServerCommand',K.MODULE,'KeyBound',reply) end
    elseif sendServerCommand then
        sendServerCommand(player,K.MODULE,'KeyBound',reply)
    end
    return true
end

Events.OnClientCommand.Add(function(module,command,player,args)
    if module~=K.MODULE then return end
    if command=='Unlock' then Service.use(player,args)
    elseif command=='BindVehicleKey' then Service.bindVehicleKey(player,args) end
end)

RPG_SP_SkeletonKeyUnlock=function(player,args)
    if K.isMultiplayer() then return false end
    return Service.use(player,args)
end
RPG_SP_SkeletonKeyBind=function(player,args)
    if K.isMultiplayer() then return false end
    return Service.bindVehicleKey(player,args)
end
return Service
