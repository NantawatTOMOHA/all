require "PZVideoNetwork"
require "PZVideoAccessServer"
CamRecorderMemoryServer={}
local S=CamRecorderMemoryServer
local N=CamRecorderNet
local capacities={ ["CamRecorder.VideoMemoryPrototype"]=16777216,["CamRecorder.VideoMemory32"]=33554432,["CamRecorder.VideoMemory64"]=67108864,["CamRecorder.BlankVHS"]=268435456 }
local cameras={ ["CamRecorder.VideoCameraPrototype"]=true,["CamRecorder.VideoCameraNormal"]=true,["CamRecorder.SecurityCamera"]=true,["CamRecorder.VideoCameraVHSPreview"]=true,["CamRecorder.VideoCameraVHSCPreview"]=true }
local function memoryCopy(d) return d and {version=1,id=d.id,capacity=d.capacity,name=d.name} or nil end
local function near(player,x,y,z,range) return math.abs(player:getZ()-z)<1 and (player:getX()-x)^2+(player:getY()-y)^2<=range*range end
local function carried(player,id)
    id=N.integer(id,-9007199254740991,9007199254740991);if not id then return nil end
    local inv=player:getInventory()
    local item=inv.getItemById and inv:getItemById(id)
    return item and inv:contains(item,true) and item or nil
end
local function resolve(player,args)
    if args.source=="inventory" then
        local item=carried(player,args.cameraItemId)
        if item and cameras[item:getFullType()] then return item,nil,nil end
        return nil
    end
    local x,y,z=N.integer(args.x,-1000000,1000000),N.integer(args.y,-1000000,1000000),N.integer(args.z,-32,32)
    if not x or not y or not z or not near(player,x+.5,y+.5,z,3) then return nil end
    local sq=getCell():getGridSquare(x,y,z);if not sq then return nil end
    if args.source=="fixture" then
        local index=N.integer(args.index,0,4096);local list=sq:getObjects()
        local object=index and index<list:size() and list:get(index) or nil
        local indexed=object and object:getModData().pzVideoCamera
        if not indexed or indexed.id~=args.cameraId then
            object=nil
            for i=0,list:size()-1 do
                local candidate=list:get(i);local data=candidate:getModData().pzVideoCamera
                if data and data.id==args.cameraId then object=candidate;break end
            end
        end
        local sprite=object and object:getSprite();local name=sprite and sprite:getName() or ""
        if object and object.getSpriteName and object:getSpriteName()=="media/textures/Item_CamRecorder_SecurityCamera.png" then name=object:getSpriteName() end
        if name~="media/textures/Item_CamRecorder_SecurityCamera.png" and not name:match("^appliances_com_01_4[4-7]$") then return nil end
        local mount=object:getModData().pzVideoMount
        if not near(player,x+(mount and mount.x or .5),y+(mount and mount.y or .5),z,2) then return nil end
        return object,sq,nil
    elseif args.source=="world" then
        local list=sq:getWorldObjects()
        for i=0,list:size()-1 do
            local world=list:get(i);local item=world:getItem()
            if item and item:getID()==args.cameraItemId and cameras[item:getFullType()] and near(player,x+.5,y+.5,z,2) then return item,sq,world end
        end
    end
end
S.resolveCamera=resolve

-- An existing ground item must never be sent with AddItemToMap again.
-- SyncItemModData only addresses container items, so ground cameras use an
-- identity-checked state update. Unloaded clients get the saved state on load.
function S.syncWorldCamera(camera,square,field)
    local d=camera:getModData().pzVideoCamera
    if not d or not square then return end
    sendServerCommand(N.module,"worldCameraState",{x=square:getX(),y=square:getY(),z=square:getZ(),
        cameraItemId=camera:getID(),cameraId=d.id,field=field,
        memory=field=="memory" and memoryCopy(d.memory) or nil,
        battery=field=="power" and d.battery and N.copy(d.battery) or nil,
        powered=field=="power" and d.powered==true})
end

function S.consoleSlot(player,args,state,pc)
    local Console=CamRecorderConsole
    local memory=Console.memory(pc)
    if args.action=="insert" then
        if memory then return false,"occupied" end
        local card=carried(player,args.cardItemId)
        local capacity=card and capacities[card:getFullType()]
        if not capacity or not N.validId(args.memoryId) then return false,"card_missing" end
        local d=card:getModData().pzVideoMemory or {id=args.memoryId}
        if d.id~=args.memoryId then return false,"memory_changed" end
        if card.isCustomName and card:isCustomName() then d.name=card:getName() end
        local container=card:getContainer()
        if not container then return false,"card_missing" end
        container:Remove(card)
        if player:getInventory():contains(card,true) then return false,"card_missing" end
        sendRemoveItemFromContainer(container,card)
        d.capacity=capacity
        memory=memoryCopy(d);memory.owner=player:getUsername()
        Console.setMemory(pc,memory)
        if not state.memories[d.id] then state.memories[d.id]={id=d.id,capacity=capacity,used=0,recordings={}} end
    elseif args.action=="remove" then
        if not Console.canRead(pc,player) or memory.id~=args.memoryId then return false,"memory_changed" end
        local kind=memory.capacity==16777216 and "CamRecorder.VideoMemoryPrototype" or memory.capacity==33554432 and "CamRecorder.VideoMemory32" or memory.capacity==67108864 and "CamRecorder.VideoMemory64" or memory.capacity==268435456 and "CamRecorder.BlankVHS"
        if not kind then return false,"invalid_memory" end
        local item=player:getInventory():AddItem(kind)
        if not item then return false,"inventory_failed" end
        item:getModData().pzVideoMemory=memoryCopy(memory)
        if memory.name then item:setName(memory.name);item:setCustomName(true) end
        sendAddItemToContainer(player:getInventory(),item)
        Console.setMemory(pc,nil)
        pc:transmitModData()
        return true,"",item:getID()
    else return false,"invalid_action" end
    pc:transmitModData()
    return true
end
function S.command(player,args,state)
    if state.detachedUploads then for key,entry in pairs(state.detachedUploads) do if entry.expires<=getTimestampMs()/1000 then state.detachedUploads[key]=nil end end end
    local camera,square,world=resolve(player,args)
    local discarded,returnedMemory
    local function result(ok,reason,d,cardId)
        sendServerCommand(player,N.module,"memoryResult",{requestId=args.requestId,cameraId=args.cameraId,success=ok,reason=reason or "",cameraKnown=d~=nil,memory=memoryCopy(d and d.memory),cardItemId=cardId,returnedMemory=returnedMemory,discardClientCardId=discarded})
    end
    if not camera or not N.validId(args.cameraId) or not N.validId(args.requestId) then result(false,"camera_unavailable");return end
    local md=camera:getModData();local d=md.pzVideoCamera
    if not d and args.source=="inventory" then d={version=1,id=args.cameraId,yaw=0,pitch=0,height=0,fov=60,powered=false};md.pzVideoCamera=d end
    if not d or d.id~=args.cameraId then result(false,"camera_changed");return end
    if not CamRecorderAccessServer.allow(state,player,camera,"admin") then result(false,"denied",d);return end
    local memoryId=d.memory and d.memory.id
    local lease=memoryId and state.leases[memoryId]
    local sprite=camera.getSpriteName and camera:getSpriteName() or nil
    if not sprite and camera.getSprite then local image=camera:getSprite();sprite=image and image:getName() end
    local securityRemoval=args.action=="remove" and args.source=="fixture"
        and sprite=="media/textures/Item_CamRecorder_SecurityCamera.png" and lease and lease.cameraId==d.id
    -- A writer lease chooses which client captures video; it does not lock the physical card slot.
    -- The already-validated close-range interaction may stop that security-camera writer.
    if lease and (lease.expires or 0)>getGameTime():getWorldAgeHours()*3600 and lease.owner~=player:getUsername()
        and not securityRemoval then result(false,"busy",d);return end
    local returned
    if args.action=="insert" then
        if d.memory then result(false,"occupied",d);return end
        local card=carried(player,args.cardItemId);local capacity=card and capacities[card:getFullType()]
        local k=camera.getFullType and camera:getFullType()
        local tapeCamera=k=="CamRecorder.VideoCameraVHSPreview" or k=="CamRecorder.VideoCameraVHSCPreview"
            or (args.source=="fixture" and sprite~=nil and sprite:match("^appliances_com_01_4[4-7]$")~=nil)
        if tapeCamera~=(capacity==268435456) then result(false,"wrong_media",d);return end
        if not capacity then
            -- Repair a legacy client-only ejected card only by returning the server-known
            -- memory to its original camera, for the player recorded by that server.
            local old=state.devices[d.id];local known=state.memories[args.memoryId]
            local legacyId=N.integer(args.cardItemId,-9007199254740991,9007199254740991)
            if card or not legacyId or not old or old.owner~=player:getUsername() or old.memoryId~=args.memoryId or not known
                or (known.capacity~=16777216 and known.capacity~=33554432 and known.capacity~=67108864) then result(false,"card_missing",d);return end
            d.memory={version=1,id=args.memoryId,capacity=known.capacity};discarded=legacyId
        else
            local data=card:getModData().pzVideoMemory
            if not data then
                if not N.validId(args.memoryId) then result(false,"invalid_memory",d);return end
                data={version=1,id=args.memoryId,capacity=capacity};card:getModData().pzVideoMemory=data
            end
            if not N.validId(data.id) or data.id~=args.memoryId then result(false,"memory_changed",d);return end
            if card.isCustomName and card:isCustomName() then data.name=card:getName() end
            data.capacity=capacity
            local container=card:getContainer();if not container then result(false,"card_missing",d);return end
            container:Remove(card);sendRemoveItemFromContainer(container,card)
            d.memory=memoryCopy(data)
        end
    elseif args.action=="remove" then
        -- Older clients stored the memory only in their local object. Recover solely
        -- from the server's existing device record owned by this player, never from capacity supplied by the client.
        if not d.memory then
            local old=state.devices[d.id]
            if old and old.owner==player:getUsername() and old.memoryId==args.memoryId and state.memories[old.memoryId] then
                local cap=state.memories[old.memoryId].capacity
                if cap==16777216 or cap==33554432 or cap==67108864 then d.memory={version=1,id=old.memoryId,capacity=cap} end
            end
        end
        local memory=d.memory
        if not memory or not N.validId(memory.id) or memory.id~=args.memoryId then result(false,"memory_changed",d);return end
        local kind=memory.capacity==16777216 and "CamRecorder.VideoMemoryPrototype" or memory.capacity==33554432 and "CamRecorder.VideoMemory32" or memory.capacity==67108864 and "CamRecorder.VideoMemory64" or memory.capacity==268435456 and "CamRecorder.BlankVHS"
        if not kind then result(false,"invalid_memory",d);return end
        local item=player:getInventory():AddItem(kind)
        if not item then result(false,"inventory_failed",d);return end
        item:getModData().pzVideoMemory=memoryCopy(memory)
        if memory.name then item:setName(memory.name);item:setCustomName(true) end
        sendAddItemToContainer(player:getInventory(),item)
        returned=item:getID();returnedMemory=memoryCopy(memory);d.memory=nil;d.recordingEnabled=false
        local active=state.leases[memory.id]
        if active and active.cameraId==d.id then
            -- Releasing the card must not discard the last clip still being compressed/uploaded.
            state.detachedUploads=state.detachedUploads or {}
            state.detachedUploads[d.id.."|"..memory.id.."|"..active.owner]={owner=active.owner,cameraId=d.id,expires=(getTimestampMs()/1000)+300}
        end
        state.leases[memory.id]=nil
        sendServerCommand(N.module,"memoryDetached",{cameraId=d.id,memoryId=memory.id})
    else result(false,"invalid_action",d);return end
    if square and args.source=="fixture" then
        if md.movableData and md.movableData.camRecorder then md.movableData.camRecorder=d end
        camera:transmitModData()
    elseif world then S.syncWorldCamera(camera,square,"memory")
    elseif syncItemModData then syncItemModData(player,camera) end
    CamRecorderAccessServer.memoryChanged(state,camera,memoryId)
    local registered=state.devices[d.id]
    if registered then registered.memoryId=d.memory and d.memory.id or "";registered.memoryCapacity=d.memory and d.memory.capacity or 0 end
    if d.memory and not state.memories[d.memory.id] then state.memories[d.memory.id]={id=d.memory.id,capacity=d.memory.capacity,used=0,recordings={}} end
    result(true,"",d,returned)
end
