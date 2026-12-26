require "CamRecorder"
require "ISUI/ISInventoryPaneContextMenu"
require "CamRecorderMemory"
require "CamRecorderPlayback"
require "PZVideoNetworkClient"
require "PZVideoLocale"
require "CamRecorderAccess"

PZVideoDevices={}
local D=PZVideoDevices
D.itemType="CamRecorder.VideoCameraPrototype"
D.types={D.itemType,"CamRecorder.VideoCameraNormal","CamRecorder.SecurityCamera","CamRecorder.VideoCameraVHSPreview","CamRecorder.VideoCameraVHSCPreview"}
function D.isVHS(item) local k=item and item.getFullType and item:getFullType();return D.isNative(item) or k=="CamRecorder.VideoCameraVHSPreview" or k=="CamRecorder.VideoCameraVHSCPreview" end
-- Old inserted Imekagi cards remain readable/ejectable; never convert their identity or contents.
function D.isTapeMode(item)
    local d=item and item:getModData().pzVideoCamera
    return D.isVHS(item) and (not D.isNative(item) or not d or not d.memory or d.memory.capacity==268435456)
end
function D.isNative(item) return type(item)=="table" and item.pzNativeImekagi==true end
function D.usesGrid(item) return D.isSecurity(item) or D.isNative(item) end
function D.persist(item)
    if D.isNative(item) and item.pzObject.transmitModData then item.pzObject:transmitModData() end
end
function D.isCamera(item)
    if not item then return false end
    if D.isNative(item) then return true end
    for _,name in ipairs(D.types) do if item:getFullType()==name then return true end end
    return false
end
function D.isSecurity(item) return item and item:getFullType()=="CamRecorder.SecurityCamera" end
function D.canPlayback(item) return item and (D.isNative(item) or item:getFullType()==D.itemType or item:getFullType()=="CamRecorder.VideoCameraNormal" or item:getFullType()=="CamRecorder.VideoCameraVHSCPreview") end
local modelNames={
    ["CamRecorder.VideoCameraPrototype"]="CR D-200 Silver",
    ["CamRecorder.VideoCameraNormal"]="CR D-100 Compact",
    ["CamRecorder.VideoCameraVHSPreview"]="CR V-100 Classic",
    ["CamRecorder.VideoCameraVHSCPreview"]="CR VC-200 LCD",
}
function D.label(item)
    if D.isNative(item) then return "Imekagi HK533P" end
    return modelNames[item:getFullType()] or CamRecorderText("SecurityCamera")
end
function D.isFixture(item) return type(item)=="table" and item.pzObject~=nil end
function D.cameraName(item)
    local d=item and item:getModData().pzVideoCamera
    return d and (d.name or "#"..d.id:sub(1,6)) or "?"
end
function D.itemName(item)
    local d=item:getModData().pzVideoCamera
    local label=D.label(item)
    if not D.isSecurity(item) then
        label=CamRecorderText(D.isNative(item) and "BroadcastCamera" or "Camcorder").." - "..label
    end
    return d.name and (label.." - "..d.name) or (label.." #"..d.id:sub(1,6))
end
function D.rename(item,name)
    if D.isSecurity(item) and CamRecorderAccess then
        if not CamRecorderAccess.can(item,"admin",0) then return false end
        if isClient() then return CamRecorderAccess.edit(item,"name",{name=tostring(name or "")},0) end
    end
    local d=item and item:getModData().pzVideoCamera;if not d then return false end
    name=tostring(name or ""):gsub("^%s+",""):gsub("%s+$","")
    d.name=name~="" and name:sub(1,24) or nil
    if not D.isFixture(item) and item.setName then item:setName(D.itemName(item)) end
    D.persist(item)
    return true
end
function D.heldSide(item,playerNum)
    local player=getSpecificPlayer(playerNum or 0)
    if not player or D.usesGrid(item) then return nil end
    if player:getPrimaryHandItem()==item then return 1 end
    if player:getSecondaryHandItem()==item then return -1 end
    return nil
end
local selected,placement,lastMissing
function D.current() return selected end
local function allowed()
    return VideoLab and VideoLab.labProfile() and not isServer()
end
local function isCamera(item) return D.isCamera(item) end
local function data(item)
    local md=item:getModData()
    if type(md.pzVideoCamera)~="table" then md.pzVideoCamera={} end
    local d=md.pzVideoCamera
    if type(d.id)~="string" or d.id=="" then d.id=getRandomUUID() end
    if d.version==nil then d.version=1 end
    if d.yaw==nil then d.yaw=0 end
    if d.pitch==nil then d.pitch=0 end
    if d.height==nil then d.height=0 end
    if d.fov==nil then d.fov=60 end
    if d.portable==nil then d.portable=false end
    if d.powered==nil then d.powered=false end
    if not D.isFixture(item) and item.getName and item.setName then
        local name=item:getName()
        if name and name:find("CamRecorder",1,true) then item:setName(D.itemName(item)) end
    end
    if PZVideoPower then PZVideoPower.track(item) end
    return d
end
function D.ensureData(item)
    if not D.isCamera(item) then return nil end
    return data(item)
end
local function physicalWorldPosition(item)
    if D.isFixture(item) then return PZVideoFixtures.position(item) end
    local world=item:getWorldItem()
    if not world then return nil,"sin objeto en el mundo" end
    if not world:getSquare() then return nil,"sin casilla" end
    local square=world:getSquare()
    if getCell():getGridSquare(square:getX(),square:getY(),square:getZ())~=square then return nil,"casilla no cargada" end
    if not square:getWorldObjects():contains(world) then return nil,"objeto no listado en la casilla" end
    return {x=world:getWorldPosX(),y=world:getWorldPosY(),z=world:getWorldPosZ(),rotation=item:getWorldZRotation()}
end
-- Optical origin only: never move the saved fixture or its model.
local function worldPosition(item)
    local p,reason=physicalWorldPosition(item)
    if p and item:getFullType()=="CamRecorder.VideoCameraVHSPreview" then
        local a=math.rad(p.rotation or 0)
        p={x=p.x-math.sin(a)*.16,y=p.y+math.cos(a)*.16,z=p.z,rotation=p.rotation}
    end
    return p,reason
end
function D.savePose()
    if not selected or not FixedProbe or data(selected).id~=FixedProbe.deviceId() then return end
    if D.isSecurity(selected) and CamRecorderAccess and not CamRecorderAccess.can(selected,"control",0) then return end
    if not D.usesGrid(selected) and D.heldSide(selected,0) and not selected:getWorldItem() then
        data(selected).portable=true return end
    local d=data(selected)
    local oldYaw,oldPitch=d.yaw,d.pitch
    d.yaw=FixedProbe.aimYaw();d.pitch=FixedProbe.aimPitch();d.height=FixedProbe.aimHeight();d.fov=FixedProbe.selectedFov()
    if D.isFixture(selected) then
        if D.isSecurity(selected) and isClient() then CamRecorderAccess.edit(selected,"aim",{yaw=d.yaw,pitch=d.pitch,fov=d.fov},0);return end
        d.height=0
        local p=worldPosition(selected);if p then placement=p end
        if selected.pzObject.invalidateRenderChunkLevel and (d.yaw~=oldYaw or D.isSecurity(selected) and d.pitch~=oldPitch) then
            selected.pzObject:invalidateRenderChunkLevel(256)
        end
        if selected.pzObject.transmitModData then selected.pzObject:transmitModData() end
        if CamRecorderNet then CamRecorderNet.publish(selected) end
    elseif selected:getFullType()=="CamRecorder.VideoCameraVHSPreview" and d.yaw~=oldYaw then
        local world=selected:getWorldItem()
        if world and world.invalidateRenderChunkLevel then world:invalidateRenderChunkLevel(256) end
    end
end
local function selectCamera(item,playerNum)
    if D.isSecurity(item) and CamRecorderAccess and not CamRecorderAccess.can(item,"view",playerNum) then return false end
    if not allowed() or not isCamera(item) then return false end
    local d=data(item)
    if CctvStyle then CctvStyle.configure(d.id,D.cameraName(item),D.isSecurity(item),1) end
    local p=worldPosition(item)
    if FixedProbe.busy() then
        local owns=FixedProbe.recordingActive and FixedProbe.recordingActive(d.id)
        if owns then
            D.savePose()
            if FixedProbe.releaseInspection then FixedProbe.releaseInspection() end
            selected=item;if p then placement=p end;FixedProbe.touchDevice(d.id);return true
        end
        if p and FixedProbe.inspectDevice and FixedProbe.inspectDevice(d.id,p.x,p.y,p.z+.025,p.rotation,d.yaw or 0,d.pitch or 0,d.height or 0,d.fov or 60) then
            selected=item;placement=p;FixedProbe.touchDevice(d.id);return true
        end
        return false
    end
    if p then d.portable=false end
    if d.portable and not D.isSecurity(item) then
        local player=getSpecificPlayer(playerNum or 0)
        local hand=D.heldSide(item,playerNum)
        if not player or not hand or not player:getInventory():contains(item,true) or not FixedProbe.selectPlayerDevice(d.id,d.fov or 60) then return false end
        FixedProbe.touchPlayerDevice(d.id,player:getX(),player:getY(),player:getZ(),hand)
    elseif not p then return false
    -- Original camera model faces -Z. Native placement rotation seeds the view;
    -- yaw/pitch are then independent optical aiming offsets, saved on this item.
    elseif not FixedProbe.selectDevice(d.id,p.x,p.y,p.z+.025,p.rotation,d.yaw or 0,d.pitch or 0,d.height or 0,d.fov or 60) then return false end
    -- Installed security always belongs to the automatic recorder, including
    -- the short interval before its job has registered. Binding its card to
    -- the legacy manual recorder here makes the automatic reservation reject
    -- that same card as busy.
    local automatic=D.isSecurity(item) and D.isFixture(item) and FixedProbe.registerAutomaticSecurity~=nil
    if d.memory and not automatic then
        if not FixedProbe.bindMemory(d.id,d.memory.id,d.memory.capacity) then return false end
    elseif not automatic then FixedProbe.bindMemory(d.id,"",0) end
    selected=item;placement=p;lastMissing=nil
    FixedProbe.touchDevice(d.id)
    if CamcorderStyle then
        if D.isNative(item) then CamcorderStyle.selectStudio(d.id)
        elseif D.isVHS(item) and CamcorderStyle.selectVHS then
            if item:getFullType()=="CamRecorder.VideoCameraVHSCPreview" and CamcorderStyle.selectVHSC then CamcorderStyle.selectVHSC(d.id) else CamcorderStyle.selectVHS(d.id) end
        elseif item:getFullType()=="CamRecorder.VideoCameraNormal" and CamcorderStyle.selectBasicDigital then CamcorderStyle.selectBasicDigital(d.id)
        else CamcorderStyle.selectCamera(not D.usesGrid(item) and d.id or "",(item:getFullType()==D.itemType or item:getFullType()=="CamRecorder.VideoCameraNormal")) end
    end
    if PZVideoPlaybackUI.applySandbox then PZVideoPlaybackUI.applySandbox(item) end
    return true
end
function D.selectForDevice(item,playerNum) return selectCamera(item,playerNum) end
function D.setMode(item,portable,playerNum)
    if not isCamera(item) or FixedProbe.busy() or (portable and D.usesGrid(item)) then return false end
    D.savePose();FixedProbe.stopLivePreview();data(item).portable=portable==true
    return selectCamera(item,playerNum)
end
local function aim(item,playerNum)
    PZVideoPlaybackUI.open(item,playerNum or 0,"aim")
end
local function record(item,fps)
    if not data(item).memory then print("[CamRecorder] Inserta una memoria en la videocamara antes de grabar");return false end
    if selectCamera(item) then
        CamRecorderUI.openDevice(data(item).fov or 60,false)
        CamRecorderUI.recordDevice(fps)
    end
end
local function stop(item)
    if not allowed() then return end
    local d=data(item);d.watch=nil
    if FixedProbe.deviceId()==d.id then FixedProbe.stop() end
end
local function recordings(item)
    if not allowed() then return end
    print("[CamRecorder] Grabaciones de "..data(item).id..": "..FixedProbe.deviceRecordings(data(item).id).." (se crea al finalizar la primera grabacion)")
end
local function spawn(playerNum,itemType)
    if not allowed() then return end
    local player=getSpecificPlayer(playerNum)
    local item=player and player:getInventory():AddItem(itemType or D.itemType)
    if item then
        local d=data(item);item:setName(D.itemName(item))
        print("[CamRecorder] Videocamara propia creada en inventario: "..d.id)
    else print("[CamRecorder] No se pudo crear el item propio; revisar carga del script") end
end
local automaticSecurity={}
function D.memoryDetached(cameraId,memoryId)
    local camera=automaticSecurity[cameraId] or (PZVideoFixtures and PZVideoFixtures.loaded[cameraId])
    if not camera and selected and data(selected).id==cameraId then camera=selected end
    if FixedProbe and FixedProbe.unregisterAutomaticSecurity then FixedProbe.unregisterAutomaticSecurity(cameraId) end
    automaticSecurity[cameraId]=nil
    local function clear(item)
        local d=item and item:getModData().pzVideoCamera
        if d and d.id==cameraId and d.memory and d.memory.id==memoryId then
            d.memory=nil;d.watch=nil;d.autoStatus="Sin memoria"
        end
    end
    clear(camera);clear(selected)
    if FixedProbe and FixedProbe.deviceId()==cameraId then FixedProbe.bindMemory(cameraId,"",0) end
end
function D.setSecurityRecording(camera,enabled,playerNum,remote)
    if not D.isSecurity(camera) or not D.isFixture(camera) or type(enabled)~="boolean" then return false end
    if CamRecorderAccess and not CamRecorderAccess.can(camera,"control",playerNum or 0) then return false end
    if not remote and not PZVideoFixtures.accessible(camera,playerNum or 0,3) then return false end
    local d=data(camera)
    if enabled and (not d.memory or not PZVideoPower.on(camera)) then return false end
    if isClient() then return CamRecorderAccess.edit(camera,"record",{enabled=enabled},playerNum or 0) end
    if enabled and (d.recordingEnabled~=true or not d.recordingSession) then d.recordingSession=getRandomUUID() end
    d.recordingEnabled=enabled
    if camera.pzObject.transmitModData then camera.pzObject:transmitModData() end
    D.maintainWatch();return true
end
function D.maintainWatch()
    if not PZVideoFixtures or not FixedProbe or not FixedProbe.registerAutomaticSecurity then return end
    if PZVideoPlaybackUI.applySandbox then PZVideoPlaybackUI.applySandbox() end
    local seen={}
    local client=isClient()
    local player=client and getSpecificPlayer(0) or nil
    local range=(CamRecorderNet and CamRecorderNet.captureRange and CamRecorderNet.captureRange() or 40)
    for id,camera in pairs(PZVideoFixtures.loaded) do
        local d=camera:getModData().pzVideoCamera
        if d and D.isSecurity(camera) then
            if CctvStyle then CctvStyle.configure(id,D.cameraName(camera),true,1) end
            seen[id]=true
            local p=PZVideoFixtures.position(camera)
            local supplied=p and d.memory and PZVideoPower and PZVideoPower.on(camera)
            local square=p and camera:getSquare()
            local covered=not client or (player and square and math.abs(player:getZ()-square:getZ())<1
                and (player:getX()-p.x)^2+(player:getY()-p.y)^2<=range*range)
            if d.recordingEnabled~=true then
                if automaticSecurity[id] then FixedProbe.unregisterAutomaticSecurity(id);automaticSecurity[id]=nil end
                if d.memory and CamRecorderNet then CamRecorderNet.releaseCoverage(id,d.memory.id) end
                d.watch=nil;d.autoStatus="Detenida"
            elseif client and d.memory and (not covered or not supplied) then
                if automaticSecurity[id] then FixedProbe.unregisterAutomaticSecurity(id);automaticSecurity[id]=nil end
                if CamRecorderNet then CamRecorderNet.releaseCoverage(id,d.memory.id) end
                d.watch=nil;d.autoStatus=covered and "Sin corriente" or "Fuera de alcance"
            elseif p and d.memory then
                if not client and not d.recordingSession then d.recordingSession=getRandomUUID() end
                if FixedProbe.setSecuritySession then FixedProbe.setSecuritySession(id,d.recordingSession or "") end
                if CamRecorderNet then CamRecorderNet.publish(camera) end
                d.watch=true
                local updated=automaticSecurity[id] and FixedProbe.updateAutomaticSecurity(id,p.x,p.y,p.z+.025,p.rotation,d.yaw or 0,d.pitch or 0,d.height or 0,d.fov or 60,PZVideoPlaybackUI.frameRate(),PZVideoPlaybackUI.resolution(),range,100)
                if automaticSecurity[id] and not updated then
                    FixedProbe.unregisterAutomaticSecurity(id);automaticSecurity[id]=nil
                end
                local authorized=not CamRecorderNet or CamRecorderNet.acquire(camera)
                if client and not authorized and automaticSecurity[id] then
                    FixedProbe.unregisterAutomaticSecurity(id);automaticSecurity[id]=nil
                end
                if not automaticSecurity[id] and supplied and authorized then
                    automaticSecurity[id]=FixedProbe.registerAutomaticSecurity(id,d.memory.id,d.memory.capacity,p.x,p.y,p.z+.025,p.rotation,d.yaw or 0,d.pitch or 0,d.height or 0,d.fov or 60,PZVideoPlaybackUI.frameRate(),PZVideoPlaybackUI.resolution(),range,100) and camera or nil
                end
                if automaticSecurity[id] then
                    if supplied then FixedProbe.touchAutomaticSecurity(id)
                    else FixedProbe.automaticSecurityUnavailable(id,"sin corriente") end
                end
                d.autoStatus=automaticSecurity[id] and (FixedProbe.automaticSecurityStatus and FixedProbe.automaticSecurityStatus(id) or "iniciando")
                    or supplied and not authorized and "Esperando autorizacion del servidor"
                    or supplied and "En espera: limite de 4 camaras o memoria ocupada" or "Sin corriente"
            else
                d.watch=nil
                if not p then d.autoStatus="Instalacion no cargada"
                elseif not d.memory then d.autoStatus="Sin memoria"
                else d.autoStatus="Sin corriente" end
                if automaticSecurity[id] then
                    if not d.memory then
                        FixedProbe.unregisterAutomaticSecurity(id);automaticSecurity[id]=nil
                        if CamRecorderNet then CamRecorderNet.release(camera) end
                    else FixedProbe.automaticSecurityUnavailable(id,d.autoStatus) end
                end
            end
        end
    end
    for id,camera in pairs(automaticSecurity) do
        if not seen[id] then
            local d=camera:getModData().pzVideoCamera
            if client then
                FixedProbe.unregisterAutomaticSecurity(id);automaticSecurity[id]=nil
                if d and d.memory and CamRecorderNet then CamRecorderNet.releaseCoverage(id,d.memory.id) end
            else FixedProbe.automaticSecurityUnavailable(id,"zona no cargada") end
            if d then d.autoStatus="Zona no cargada" end
        end
    end
end
function D.mount(item,square,height,playerNum)
    local player=getSpecificPlayer(playerNum)
    if not allowed() or FixedProbe.busy() or not D.isSecurity(item) or not player or not square then return false end
    if height~=.35 and height~=.65 and height~=.95 then return false end
    if getCell():getGridSquare(square:getX(),square:getY(),square:getZ())~=square or math.abs(player:getZ()-square:getZ())>=1
        or (player:getX()-square:getX()-.5)^2+(player:getY()-square:getY()-.5)^2>9 or not player:getInventory():contains(item,true) then return false end
    local container=item:getContainer();if not container then return false end
    container:Remove(item)
    local ok,world=pcall(function() return square:AddWorldInventoryItem(item,.5,.5,height) end)
    if not ok or not world then container:AddItem(item);return false end
    local d=data(item);d.portable=false;d.mounted=true;d.mountHeight=height
    return true
end
Events.OnFillInventoryObjectContextMenu.Add(function(playerNum,context,items)
    if not allowed() then return end
    local seen={}
    for _,entry in ipairs(items) do
        local item=instanceof(entry,"InventoryItem") and entry or entry.items and entry.items[1]
        if isCamera(item) and not seen[item] and (not CamRecorderAccess or CamRecorderAccess.can(item,"view",playerNum)) then
            seen[item]=true
            context:addOption(getText("IGUI_DeviceOptions"),item,PZVideoPlaybackUI.open,playerNum)
            if D.isSecurity(item) and not item:getWorldItem() and (not CamRecorderAccess or CamRecorderAccess.can(item,"ownerAccess",playerNum)) then
                context:addOption(CamRecorderText("MountTitle"),item,function(kit,pn) PZVideoFixtures.beginInstall(kit,pn) end,playerNum)
            end
            PZVideoMemoryItems.addCameraMenu(context,item,playerNum)
            if PZVideoPower and PZVideoPower.addMenu then PZVideoPower.addMenu(context,item,playerNum) end
        end
    end
end)
Events.OnFillWorldObjectContextMenu.Add(function(playerNum,context,objects,test)
    if test or not allowed() then return end
    local squares,found={},{}
    for _,object in ipairs(objects) do
        local square=object:getSquare();if square then squares[square]=true end
    end
    local player=getSpecificPlayer(playerNum)
    for square in pairs(squares) do
        local worlds=square:getWorldObjects()
        for i=0,worlds:size()-1 do
            local world=worlds:get(i);local item=world:getItem()
            if isCamera(item) and not found[item] and (not CamRecorderAccess or CamRecorderAccess.can(item,"view",playerNum)) and player and math.abs(player:getZ()-square:getZ())<1 and (player:getX()-world:getWorldPosX())^2+(player:getY()-world:getWorldPosY())^2<=4 then
                found[item]=true
                context:addOption(getText("IGUI_DeviceOptions"),item,PZVideoPlaybackUI.open,playerNum)
            if D.isSecurity(item) and not item:getWorldItem() and (not CamRecorderAccess or CamRecorderAccess.can(item,"ownerAccess",playerNum)) then
                context:addOption(CamRecorderText("MountTitle"),item,function(kit,pn) PZVideoFixtures.beginInstall(kit,pn) end,playerNum)
            end
                PZVideoMemoryItems.addCameraMenu(context,item,playerNum)
                if PZVideoPower and PZVideoPower.addMenu then PZVideoPower.addMenu(context,item,playerNum) end
            end
        end
    end
end)
Events.OnTick.Add(function()
    if FixedProbe and FixedProbe.deviceId and PZVideoFixtures and PZVideoFixtures.loaded and FixedProbe.deviceId()~="" then
        local liveCamera=PZVideoFixtures.loaded[FixedProbe.deviceId()]
        if liveCamera and selected~=liveCamera and PZVideoFixtures.position(liveCamera) then
            selected=liveCamera;FixedProbe.touchDevice(FixedProbe.deviceId())
        end
    end
    if FixedProbe then D.maintainWatch() end
    if not selected or not FixedProbe then return end
    if D.isFixture(selected) and PZVideoFixtures then
        local reloaded=PZVideoFixtures.loaded[data(selected).id]
        if reloaded then selected=reloaded end
    end
    if data(selected).id~=FixedProbe.deviceId() then selected=nil;placement=nil;return end
    if PZVideoPower and not PZVideoPower.on(selected) then
        FixedProbe.deviceUnavailable(data(selected).id,"sin alimentacion")
        return
    end
    if not D.usesGrid(selected) and D.heldSide(selected,0) and not selected:getWorldItem() then
        data(selected).portable=true
        local player=getSpecificPlayer(0)
        local hand=D.heldSide(selected,0)
        if player and hand and player:getInventory():contains(selected,true) and not selected:getWorldItem() then FixedProbe.touchPlayerDevice(data(selected).id,player:getX(),player:getY(),player:getZ(),hand)
        else FixedProbe.stop();selected=nil;placement=nil end
        return
    end
    local p,reason=worldPosition(selected)
    local container=selected:getContainer()
    local containerType=container and container:getType() or "none"
    -- The loot UI can assign a virtual floor container to a placed world item.
    -- A valid loaded world object takes priority over that inventory presentation.
    local pickedUp=not p and container and containerType~="floor"
    -- A reloaded installation can come back with a new wrapper. That is not the camera being picked up.
    local moved=p and placement and not D.isFixture(selected) and (math.abs(p.x-placement.x)>.05 or math.abs(p.y-placement.y)>.05 or math.abs(p.z-placement.z)>.05 or math.abs(p.rotation-placement.rotation)>.5)
    if pickedUp or moved then
        local id=data(selected).id
        local owns=FixedProbe.recordingActive and FixedProbe.recordingActive(id)
        if FixedProbe.busy() and not owns then
            if FixedProbe.releaseInspection then FixedProbe.releaseInspection() end
            selected=nil;placement=nil
        else
            D.savePose();FixedProbe.stop();selected=nil;placement=nil
            print("[CamRecorder] Grabacion detenida: "..(pickedUp and "videocamara recogida; contenedor="..containerType or "videocamara movida/rotada"))
        end
        return
    end
    if p then
        FixedProbe.touchDevice(data(selected).id)
        lastMissing=nil
    else
        FixedProbe.deviceUnavailable(data(selected).id,reason)
        if reason~=lastMissing then
            print("[CamRecorder] Presencia de camara en espera: "..tostring(reason).."; contenedor="..containerType)
            lastMissing=reason
        end
    end
end)
Events.OnGameStart.Add(function()
    selected=nil;placement=nil;automaticSecurity={}
    local player=getSpecificPlayer(0)
    if player then
        for _,kind in ipairs(D.types) do
            local items=player:getInventory():getAllTypeRecurse(kind)
            for i=0,items:size()-1 do D.ensureData(items:get(i)) end
        end
    end
    if player and PZVideoMemoryItems then
        for _,kind in ipairs({PZVideoMemoryItems.itemType,PZVideoMemoryItems.largeType,PZVideoMemoryItems.extraType}) do
            local cards=player:getInventory():getAllTypeRecurse(kind)
            for i=0,cards:size()-1 do PZVideoMemoryItems.data(cards:get(i)) end
        end
        local cables=player:getInventory():getAllTypeRecurse("CamRecorder.RcaCablePrototype")
        for i=0,cables:size()-1 do
            local cable=cables:get(i)
            if cable.getName and cable.setName then
                local name=cable:getName()
                if name and name:find("CamRecorder",1,true) then cable:setName((name:gsub("CamRecorder%s*", ""):gsub("%s+$", ""))) end
            end
        end
    end
    if FixedProbe and FixedProbe.resetAutomaticSecurity then FixedProbe.resetAutomaticSecurity() end
    if FixedProbe and FixedProbe.deviceId()~="" then FixedProbe.stop() end
end)

require "CamRecorderInventoryPolish"
