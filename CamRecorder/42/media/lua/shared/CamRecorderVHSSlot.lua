require "PZVideoRCASocket"
CamRecorderVHSSlot={capacity=268435456,itemType="CamRecorder.BlankVHS"}
local S=CamRecorderVHSSlot
function S.connected(tv)
    local md=tv and tv:getModData();if not md then return false end
    local p=isClient() and CamRecorderScreens and md.pzVideoDisplayId and CamRecorderScreens.states[md.pzVideoDisplayId..":1"]
    if p and p.vhsSlot and (p.revision or 0)>=(md.pzVideoPlaybackRevision or 0) then return p.vhsConnected==true end
    return md.pzVideoVHSConnected==true
end
function S.memory(tv)
    local md=tv and tv:getModData();if not md then return end
    -- Native modData and screen commands may arrive in a different order.
    local p=isClient() and CamRecorderScreens and md.pzVideoDisplayId and CamRecorderScreens.states[md.pzVideoDisplayId..":1"]
    if p and p.vhsSlot and (p.revision or 0)>=(md.pzVideoPlaybackRevision or 0) then return p.tape end
    local d=md.movableData;return d and d.camRecorderTape
end
function S.set(tv,m) local d=tv:getModData();d.movableData=d.movableData or {};d.movableData.camRecorderTape=m;tv:transmitModData() end
function S.near(tv,player,range)
    local q=tv and tv:getSquare()
    return q and player and math.abs(player:getZ()-q:getZ())<1 and (player:getX()-q:getX()-.5)^2+(player:getY()-q:getY()-.5)^2<=range*range
        and q:getObjects():contains(tv)
end
function S.resolve(player,args)
    local N=CamRecorderNet
    local x,y,z=N.integer(args.x,-1000000,1000000),N.integer(args.y,-1000000,1000000),N.integer(args.z,-32,32)
    local i=N.integer(args.index,0,4096)
    if not x or not y or not z or not i then return end
    local q=getCell():getGridSquare(x,y,z);local list=q and q:getObjects();local tv=list and i<list:size() and list:get(i)
    if tv and instanceof(tv,"IsoTelevision") and S.near(tv,player,3) and tv:getSprite() and tv:getSprite():getName()==args.sprite then return tv end
end
function S.slot(player,args,networked)
    local tv=S.resolve(player,args);if not tv then return false,"unavailable" end
    if not CamRecorderTVInput.allows(tv,"vhs") then return false,"display_occupied_or_off" end
    local memory=S.memory(tv);local inv=player:getInventory()
    if args.action=="insert" then
        local data=tv:getDeviceData()
        if PZVideoRCASocket.get(tv) or memory or data and (data:isPlayingMedia() or data.hasMedia and data:hasMedia()) then return false,"occupied" end
        local id=CamRecorderNet.integer(args.itemId,-9007199254740991,9007199254740991)
        local item=id and inv:getItemById(id)
        if not item or not inv:contains(item,true) or item:getFullType()~=S.itemType then return false,"tape_missing" end
        local d=item:getModData().pzVideoMemory
        if not d then
            if not CamRecorderNet.validId(args.memoryId) then return false,"invalid_tape" end
            d={id=args.memoryId}
        end
        if d.id~=args.memoryId then return false,"tape_changed" end
        local container=item:getContainer();if not container then return false,"tape_missing" end
        container:Remove(item);if inv:contains(item,true) then return false,"tape_missing" end
        if networked then sendRemoveItemFromContainer(container,item) end
        S.set(tv,{version=1,id=d.id,capacity=S.capacity,name=d.name})
    elseif args.action=="remove" then
        if not memory or memory.id~=args.memoryId then return false,"tape_changed" end
        local item=inv:AddItem(S.itemType);if not item then return false,"inventory_failed" end
        item:getModData().pzVideoMemory={version=1,id=memory.id,capacity=S.capacity,name=memory.name}
        item:setName(memory.name or ("VHS - 1:30 #"..memory.id:sub(1,6)))
        if memory.name then item:setCustomName(true) end
        print("[CamRecorder VHS] Ejected tape id="..memory.id.."; recordings retained")
        if networked then sendAddItemToContainer(inv,item) end
        S.set(tv,nil)
        return true,"",item:getID(),item:getModData().pzVideoMemory
    else return false,"invalid_action" end
    return true
end
