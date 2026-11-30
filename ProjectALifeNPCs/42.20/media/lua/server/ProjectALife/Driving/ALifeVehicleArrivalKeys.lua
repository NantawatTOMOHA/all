require "ProjectALife/Compat/ALifeInterop"
require "ProjectALife/Shells/ALifeDeathInventory"

local K={}
ProjectALife.VehicleArrivalKeys=K

function K.restore(npc,actor)
    if isClient() or not npc or not actor then return end
    local spec=actor.memory and actor.memory.arrivalCarKey
    if type(spec)~="table" or type(spec.keyId)~="number" or type(spec.itemType)~="string" then return end
    local data=npc:getModData()
    if data.ProjectALifeUID~=actor.uid or data.ProjectALifeGeneration~=actor.generation then return end
    local inventory=npc:getInventory()
    if not inventory then return end
    local key=inventory:haveThisKeyId(spec.keyId)
    if not key then
        key=instanceItem(spec.itemType)
        if not key then return end
        key:setKeyId(spec.keyId)
        if spec.name then key:setName(spec.name) end
        inventory:AddItem(key)
    end
    return key
end

function K.grant(car,npc,actor)
    local inventory=npc:getInventory()
    if not inventory then return false,"Arrival driver inventory is unavailable." end
    local key=inventory:haveThisKeyId(car:getKeyId())
    if not key then key=car:createVehicleKey() end
    if not key then return false,"Arrival driver could not receive the car key." end
    local registry=ProjectALife.ActorRegistry
    local updated,reason=registry.update(actor.uid,actor.revision,function(record)
        record.memory.arrivalCarKey={keyId=car:getKeyId(),itemType=key:getFullType(),name=key:getName()}
    end)
    if not updated then return false,"Arrival car key could not be saved: "..tostring(reason) end
    if not inventory:contains(key) then inventory:AddItem(key) end
    return true
end

function K.spawned(npc,uid)
    if isClient() then return end
    local registry=ProjectALife.ActorRegistry
    K.restore(npc,registry and registry.read(uid))
end

function K.looted(npc,actor)
    local key=K.restore(npc,actor)
    if key then ProjectALife.DeathInventory.add(npc,key) end
end

ProjectALife.Interop.on("loot.corpse",K.looted)
if Events and Events.ProjectALife_NpcSpawned then Events.ProjectALife_NpcSpawned.Add(K.spawned) end
return K
