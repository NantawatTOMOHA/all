-- Project RPG 1.10.00 WIP: one Skeleton Key opens up to 3 locked targets.
-- Server checks every request: actual item instance, position and lock state.
local K={}
K.MODULE='ProjectRPGSkeletonKey'
K.TYPE='RPGSkillTree.SkeletonKey_Normal'
K.MAX_USES=3
K.KEY_FIELD='RPGSkeletonKeyUses'
K.DOOR_RADIUS=3.1
K.CAR_RADIUS=5.5

function K.validId(id)
    local n=tonumber(id)
    return n and n==math.floor(n) and n>=0 and n<2147483648
end
function K.isMultiplayer()
    return type(isMultiplayer)=='function' and isMultiplayer()
end
function K.uses(item)
    if not item or not item.getModData then return 0 end
    local d=item:getModData()
    local n=d and tonumber(d[K.KEY_FIELD])
    if n==nil then return K.MAX_USES end
    if n~=n or n~=math.floor(n) then return 0 end
    return math.max(0,math.min(K.MAX_USES,n))
end
function K.isKey(item)
    return item and item.getFullType and item:getFullType()==K.TYPE
end
function K.findKey(player,requestedId)
    local inv=player and player.getInventory and player:getInventory()
    local number=tonumber(requestedId)
    if not inv or not K.validId(number) then return nil end
    local function scan(container,depth)
        if not container or depth>5 or not container.getItems then return nil end
        local arr=container:getItems()
        if not arr or not arr.size then return nil end
        for i=0,arr:size()-1 do
            local it=arr:get(i)
            if it and K.isKey(it) and it.getID and it:getID()==number then
                return it,container
            end
            if it and it.getInventory then
                local child=it:getInventory()
                if child and child~=container then
                    local a,b=scan(child,depth+1)
                    if a then return a,b end
                end
            end
        end
        return nil
    end
    return scan(inv,0)
end
function K.isDoor(obj)
    if not obj then return false end
    if type(instanceof)=='function' then
        if instanceof(obj,'IsoDoor') then return true end
        if instanceof(obj,'IsoThumpable') and obj.isDoor then
            return obj:isDoor() == true
        end
    end
    -- Fallback to the exposed Java methods for test engines.
    return obj.isDoor and obj.isLocked and obj.isLockedByKey and obj:isDoor()==true
end
function K.isDoorLocked(obj)
    if not K.isDoor(obj) then return false end
    if obj.isBarricaded and obj:isBarricaded() then return false end
    return (obj.isLocked and obj:isLocked())
        or (obj.isLockedByKey and obj:isLockedByKey())
        or (obj.isLockedByPadlock and obj:isLockedByPadlock())
        or (obj.getLockedByCode and (tonumber(obj:getLockedByCode()) or 0)>0)
        or false
end
function K.doorAt(x,y,z,index)
    if not getCell then return nil end
    local cell=getCell()
    local sq=cell and cell.getGridSquare and cell:getGridSquare(x,y,z)
    local objs=sq and sq.getObjects and sq:getObjects()
    if not objs then return nil end
    if index~=nil then
        local idx=tonumber(index)
        if not idx or idx~=math.floor(idx) or idx<0 or idx>=objs:size() then return nil end
        local obj=objs:get(idx)
        return K.isDoor(obj) and obj or nil
    end
    for i=0,objs:size()-1 do
        local obj=objs:get(i)
        if K.isDoorLocked(obj) then return obj,i end
    end
    return nil
end
function K.doorRef(obj)
    if not K.isDoor(obj) or not obj.getSquare then return nil end
    local sq=obj:getSquare()
    if not sq then return nil end
    local arr=sq:getObjects()
    if not arr then return nil end
    for i=0,arr:size()-1 do
        if arr:get(i)==obj then
            return {kind='door',x=sq:getX(),y=sq:getY(),z=sq:getZ(),index=i}
        end
    end
    return nil
end
function K.vehicleLocked(vehicle)
    if not vehicle or not vehicle.getPartCount or not vehicle.getPartByIndex then return false end
    for i=0,vehicle:getPartCount()-1 do
        local part=vehicle:getPartByIndex(i)
        local door=part and part.getDoor and part:getDoor()
        if door and door.isLocked and door:isLocked() then return true end
    end
    return false
end
-- B42.21 returns a Java Set, not an indexed ArrayList.
function K.eachVehicle(visit)
    local cell=getCell and getCell()
    local vehicles=cell and cell.getVehicles and cell:getVehicles()
    if not vehicles then return end
    if vehicles.iterator then
        local it=vehicles:iterator()
        while it:hasNext() do
            if visit(it:next()) then return end
        end
    elseif vehicles.size and vehicles.get then
        for i=0,vehicles:size()-1 do
            if visit(vehicles:get(i)) then return end
        end
    end
end
function K.vehicleById(id)
    local number=tonumber(id)
    if not number then return nil end
    local found
    K.eachVehicle(function(vehicle)
        if vehicle and vehicle.getId and vehicle:getId()==number then
            found=vehicle
            return true
        end
    end)
    return found
end
function K.within(player,x,y,z,radius)
    if not player or not player.getX or not x or not y or not z then return false end
    if math.abs(player:getZ()-z)>1 then return false end
    local dx=player:getX()-x
    local dy=player:getY()-y
    return dx*dx+dy*dy<=radius*radius
end
return K
