PZVideoMemoryItems={itemType="CamRecorder.VideoMemoryPrototype",largeType="CamRecorder.VideoMemory32",extraType="CamRecorder.VideoMemory64",capacity=16777216,largeCapacity=33554432,extraCapacity=67108864}
require "PZVideoLocale"
local M=PZVideoMemoryItems
M.tapeType="CamRecorder.BlankVHS";M.tapeCapacity=268435456
function M.accepts(camera,item) return M.isCard(item) and ((PZVideoDevices.isVHS(camera) and item:getFullType()==M.tapeType) or (not PZVideoDevices.isVHS(camera) and item:getFullType()~=M.tapeType)) end
local function allowed() return VideoLab and VideoLab.labProfile() and not isServer() end
local function copy(d) return {version=1,id=d.id,capacity=d.capacity,name=d.name} end
function M.isCard(item)
    local kind=item and item.getFullType and item:getFullType()
    return kind==M.tapeType or kind==M.itemType or kind==M.largeType or kind==M.extraType
end
function M.capacityOf(item)
    local kind=item and item:getFullType()
    return kind==M.tapeType and M.tapeCapacity or kind==M.extraType and M.extraCapacity or kind==M.largeType and M.largeCapacity or M.capacity
end
function M.itemFor(capacity) if capacity==M.tapeCapacity then return M.tapeType end;return capacity>M.largeCapacity and M.extraType or capacity>M.capacity and M.largeType or M.itemType end
function M.textureFor(capacity)
    if capacity==M.tapeCapacity then return "media/textures/Item_CamRecorder_BlankVHS.png" end
    return "media/textures/Item_CamRecorder_VideoMemory"..(capacity and capacity>M.largeCapacity and "64" or capacity and capacity>M.capacity and "32" or "")..".png"
end
function M.data(item)
    local md=item:getModData()
    if not md.pzVideoMemory then md.pzVideoMemory={version=1,id=getRandomUUID(),capacity=M.capacityOf(item)} end
    if not (item.isCustomName and item:isCustomName()) and item.getName and item.setName and item:getName():find("CamRecorder",1,true) then
        local d=md.pzVideoMemory
        item:setName(CamRecorderText("MemoryLabel",math.floor((d.capacity or M.capacity)/1048576),d.id:sub(1,6)))
    end
    if item.isCustomName and item:isCustomName() then md.pzVideoMemory.name=item:getName() end
    return md.pzVideoMemory
end
local function cameraData(camera) return camera:getModData().pzVideoCamera end
local function recordingThis(camera)
    local c=cameraData(camera)
    return c and FixedProbe.recordingActive and FixedProbe.recordingActive(c.id) or false
end
local function label(item,d) if d.capacity==M.tapeCapacity then item:setName(d.name or "VHS - 1:30");if d.name and item.setCustomName then item:setCustomName(true) end;return end;item:setName(d.name or CamRecorderText("MemoryLabel",math.floor((d.capacity or M.capacity)/1048576),d.id:sub(1,6)));if d.name and item.setCustomName then item:setCustomName(true) end end
function M.insertConsole(computer,card,player)
    if not CamRecorderConsole.canUse(computer,player) or CamRecorderConsole.memory(computer)
        or not M.isCard(card) or not player:getInventory():contains(card,true) then return false end
    local container=card:getContainer()
    if not container then return false end
    local d=copy(M.data(card));d.capacity=M.capacityOf(card)
    if not VideoMemory.register(d.id,d.capacity) then return false end
    container:Remove(card)
    if player:getInventory():contains(card,true) then return false end
    CamRecorderConsole.setMemory(computer,d)
    computer:transmitModData()
    return true
end

function M.removeConsole(computer,player)
    if not CamRecorderConsole.canRead(computer,player) then return end
    local d=CamRecorderConsole.memory(computer)
    local item=player:getInventory():AddItem(M.itemFor(d.capacity))
    if not item then return end
    item:getModData().pzVideoMemory=copy(d);label(item,d)
    CamRecorderConsole.setMemory(computer,nil);computer:transmitModData()
    return item
end

function M.spawn(playerNum,large)
    if not allowed() then return end
    local kind=large==64 and M.extraType or (large==true or large==32) and M.largeType or M.itemType
    local player=getSpecificPlayer(playerNum);local item=player and player:getInventory():AddItem(kind)
    if item then local d=M.data(item);label(item,d);VideoMemory.register(d.id,d.capacity) end
end
function M.insert(camera,card,playerNum)
    if CamRecorderAccess and not CamRecorderAccess.can(camera,"admin",playerNum) then return false end
    if not allowed() or recordingThis(camera) then return false end
    local c=cameraData(camera);local player=getSpecificPlayer(playerNum)
    if not c or c.memory or not player or not M.accepts(camera,card) or not player:getInventory():contains(card,true) then return false end
    local d=M.data(card);if not VideoMemory.register(d.id,d.capacity) then return false end
    if isClient() then return CamRecorderNet and CamRecorderNet.memoryAction(camera,"insert",card,playerNum) or false end
    local container=card:getContainer();if not container then return false end
    container:Remove(card)
    if player:getInventory():contains(card,true) then return false end
    c.memory=copy(d)
    if PZVideoDevices and PZVideoDevices.persist then PZVideoDevices.persist(camera) end
    if FixedProbe.deviceId()==c.id then FixedProbe.bindMemory(c.id,d.id,d.capacity) end
    print("[CamRecorder] Memoria #"..d.id:sub(1,6).." insertada en camara #"..c.id:sub(1,6))
    return true
end
function M.remove(camera,playerNum)
    if CamRecorderAccess and not CamRecorderAccess.can(camera,"admin",playerNum) then return false end
    if not allowed() then return false end
    if recordingThis(camera) then
        local c=cameraData(camera)
        if not (PZVideoDevices.isSecurity(camera) and PZVideoDevices.isFixture(camera)
            and FixedProbe.unregisterAutomaticSecurity and FixedProbe.unregisterAutomaticSecurity(c.id)) then return false end
    end
    local c=cameraData(camera);local player=getSpecificPlayer(playerNum)
    if not c or not c.memory or not player then return false end
    if isClient() then return CamRecorderNet and CamRecorderNet.memoryAction(camera,"remove",nil,playerNum) or false end
    local item=player:getInventory():AddItem(M.itemFor(c.memory.capacity))
    if not item then return false end
    item:getModData().pzVideoMemory=copy(c.memory);label(item,c.memory)
    local id=c.memory.id;c.memory=nil;c.recordingEnabled=false
    if PZVideoDevices and PZVideoDevices.persist then PZVideoDevices.persist(camera) end
    if FixedProbe.deviceId()==c.id then FixedProbe.bindMemory(c.id,"",0) end
    print("[CamRecorder] Memoria #"..id:sub(1,6).." retirada; grabaciones conservadas")
    return true,item
end
function M.recordings(camera)
    local c=cameraData(camera)
    if allowed() and c and c.memory then print("[CamRecorder] Grabaciones de memoria #"..c.memory.id:sub(1,6)..": "..VideoMemory.recordings(c.memory.id,c.memory.capacity)) end
end
function M.cardRecordings(item)
    if allowed() then local d=M.data(item);print("[CamRecorder] "..VideoMemory.status(d.id,d.capacity));print("[CamRecorder] Grabaciones de memoria: "..VideoMemory.recordings(d.id,d.capacity)) end
end
function M.addCameraMenu(menu,camera,playerNum)
    if CamRecorderAccess and not CamRecorderAccess.can(camera,"admin",playerNum) then return end
    local c=cameraData(camera);if not c then return end
    local automatic=PZVideoDevices.isSecurity(camera) and PZVideoDevices.isFixture(camera)
    local busy=(recordingThis(camera) and not automatic) or (CamRecorderAccess and not CamRecorderAccess.can(camera,"admin",playerNum))
    if c.memory then
        local info=menu:addOption(VideoMemory.status(c.memory.id,c.memory.capacity),nil,nil);info.notAvailable=true
        local remove=menu:addOption(CamRecorderText(PZVideoDevices.isTapeMode(camera) and "RemoveTape" or "RemoveMemory"),camera,M.remove,playerNum);remove.notAvailable=busy
    else
        local cards={}
        local inventory=getSpecificPlayer(playerNum):getInventory()
        for _,kind in ipairs(PZVideoDevices.isVHS(camera) and {M.tapeType} or {M.itemType,M.largeType,M.extraType}) do
            local found=inventory:getAllTypeRecurse(kind)
            for i=0,found:size()-1 do table.insert(cards,found:get(i)) end
        end
        if #cards==0 then local option=menu:addOption(CamRecorderText(PZVideoDevices.isVHS(camera) and "InsertTapeNeed" or "InsertMemoryNeed"),nil,nil);option.notAvailable=true end
        for _,card in ipairs(cards) do
            local d=M.data(card)
            local option=menu:addOption((PZVideoDevices.isVHS(camera) and CamRecorderText("InsertTape",card:getName()) or CamRecorderText("InsertMemory",math.floor(d.capacity/1048576),d.id:sub(1,6))),camera,M.insert,card,playerNum);option.notAvailable=busy
        end
    end
end
