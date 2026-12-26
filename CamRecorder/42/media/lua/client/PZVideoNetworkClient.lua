require "PZVideoNetwork"

local N = CamRecorderNet
N.devices = N.devices or {}
N.recordings = N.recordings or {}
N.mediaRevision=N.mediaRevision or {}
N.memorySync=N.memorySync or {}
local downloadWanted={}
local deferredDownloads={}
N.leases = N.leases or {}
N.ready = not isClient()
local upload, downloads, tick = nil, {}, 0
local published = {}
local deferredUploads={}
local tvUploads={}
function N.requestTVUploads(ids)
 if not RecordingTransfer or not RecordingTransfer.requestUpload or type(ids)~="string" then return end
 local count=0
 for id in ids:gmatch("[^,]+") do
  count=count+1;if count>64 then break end
  if N.validId(id) and RecordingTransfer.requestUpload(id) then
   if not tvUploads[id] then print("[CamRecorder TV upload] queued "..id) end
   tvUploads[id]=getTimestampMs()+15000;deferredUploads[id]=nil
  end
 end
end
function N.traceAim(message)
    pcall(function()
        local writer
        if ModStorage and ModStorage.writer then writer=ModStorage.writer("CamRecorder-mp-control-client.log",true,true)
        else writer=getFileWriter("CamRecorder-mp-control-client.log",true,true) end
        if writer then writer:write(tostring(getTimestampMs and getTimestampMs() or 0).." "..message.."\n");writer:close() end
    end)
end
N.memoryPending={}
N.retiredUploads={}
local memoryDrags={}
local erased={}
local returnedIdentities={}
function N.restoreReturnedMemory(playerNum,itemId,memory)
    if not itemId or not memory or not N.validId(memory.id) then return end
    returnedIdentities[#returnedIdentities+1]={playerNum=playerNum or 0,itemId=itemId,memory=N.copy(memory),left=600}
end

function N.queueReturnedMemory(playerNum,itemId)
    memoryDrags[#memoryDrags+1]={playerNum=playerNum,itemId=itemId,left=120}
end
function N.memoryBusy(cameraId) return N.memoryPending[cameraId]~=nil end
function N.memoryAction(camera,action,card,playerNum)
    local d=camera and camera:getModData().pzVideoCamera
    local player=getSpecificPlayer(playerNum or 0)
    if not isClient() or not d or not player or N.memoryBusy(d.id) then return false end
    local args={requestId=getRandomUUID(),cameraId=d.id,action=action,memoryId=card and PZVideoMemoryItems.data(card).id or d.memory and d.memory.id or ""}
    if card then args.cardItemId=card:getID() end
    local object=camera.pzObject
    if object then
        local sq=object:getSquare();if not sq then return false end
        args.source="fixture";args.x=sq:getX();args.y=sq:getY();args.z=sq:getZ();args.index=object:getObjectIndex()
    else
        args.cameraItemId=camera:getID()
        local world=camera:getWorldItem()
        if world then
            local sq=world:getSquare();if not sq then return false end
            args.source="world";args.x=sq:getX();args.y=sq:getY();args.z=sq:getZ()
        elseif player:getInventory():contains(camera,true) then args.source="inventory"
        else return false end
    end
    N.memoryPending[d.id]={requestId=args.requestId,camera=camera,playerNum=playerNum or 0,action=action,memoryId=args.memoryId}
    sendClientCommand(player,N.module,"memoryAction",args)
    return true
end
function N.dragReturnedMemory(cameraId)
    local pending=N.memoryPending[cameraId];if pending then pending.drag=true end
end

local transferQueue={}
local transferAt=0
local transferTokens=65536
local downloadWindow=1
local function transferRate()
    local v=SandboxVars and (SandboxVars.CamRecorder or SandboxVars.PZVideoLab) or {}
    return (({128,256,512,1024})[v.TransferRate or 3] or 512)*1024
end
local function pumpTransfers()
    local now=getTimestampMs()
    if transferAt==0 then transferAt=now end
    transferTokens=math.min(65536,transferTokens+math.max(0,now-transferAt)*transferRate()/1000);transferAt=now
    local player=getPlayer();if not player then return end
    -- Small bounded bursts use accrued bandwidth even on low-FPS clients.
    -- Download requests are charged for the response, not their tiny request.
    for i=1,4 do
        local item=transferQueue[1];if not item then break end
        local bytes=item.command=="upload" and #(item.args.payload or "") or 16384
        if bytes>transferTokens then break end
        table.remove(transferQueue,1);transferTokens=transferTokens-bytes
        sendClientCommand(player,N.module,item.command,item.args)
    end
end
local function send(command, args)
    if not isClient() then return false end
    local player = getPlayer()
    if not player then return false end
    if command=="upload" or command=="download" then
        transferQueue[#transferQueue+1]={command=command,args=args or {}};pumpTransfers()
    else sendClientCommand(player, N.module, command, args or {}) end
    return true
end

local function split(value)
    local fields = {}
    for field in tostring(value or ""):gmatch("[^|]+") do fields[#fields + 1] = field end
    return fields
end

function N.publish(camera,force)
    if not isClient() or not camera or not camera.getModData then return end
    local d = camera:getModData().pzVideoCamera
    local p
    if camera.pzObject or (PZVideoDevices and PZVideoDevices.isNative(camera)) then
        p=PZVideoFixtures and PZVideoFixtures.position(camera)
    else
        local world=camera.getWorldItem and camera:getWorldItem()
        if world and world:getSquare() then
            p={x=world:getWorldPosX(),y=world:getWorldPosY(),z=world:getWorldPosZ(),rotation=camera:getWorldZRotation()}
        else
            local player=getPlayer()
            if player and player:getInventory():contains(camera,true) then
                p={x=player:getX(),y=player:getY(),z=player:getZ(),rotation=0}
            end
        end
    end
    if not d or not p then return end
    local stamp = getTimestampMs and getTimestampMs() or 0
    if not force and published[d.id] and stamp - published[d.id] < 5000 then return end
    published[d.id] = stamp
    send("device", {
        id = d.id, x = p.x, y = p.y, z = p.z, rotation = p.rotation,
        sx=camera.pzObject and camera.pzObject:getSquare():getX(),sy=camera.pzObject and camera.pzObject:getSquare():getY(),sz=camera.pzObject and camera.pzObject:getSquare():getZ(),
        yaw = d.yaw or 0, pitch = d.pitch or 0, height = d.height or 0,
        fov = d.fov or 60, powered = PZVideoPower and PZVideoPower.on(camera) or false,
        memoryId = d.memory and d.memory.id or "",
        memoryCapacity = d.memory and d.memory.capacity or 0
    })
end

function N.acquire(camera)
    if not isClient() then return true end
    local d = camera and camera:getModData().pzVideoCamera
    if not d or not d.memory then return false end
    local lease = N.leases[d.memory.id]
    if lease and lease.cameraId == d.id and lease.granted then return true end
    local stamp=getTimestampMs()
    if lease and lease.cameraId==d.id and lease.requestedAt and stamp-lease.requestedAt<1000 then return false end
    N.publish(camera,true)
    N.leases[d.memory.id] = { cameraId = d.id, granted = false, requestedAt=stamp }
    send("acquire", { cameraId = d.id, memoryId = d.memory.id })
    return false
end

function N.release(camera)
    if not isClient() then return end
    local d = camera and camera:getModData().pzVideoCamera
    if not d or not d.memory then return end
    send("release", { cameraId = d.id, memoryId = d.memory.id })
    N.leases[d.memory.id] = nil
end

function N.releaseCoverage(cameraId,memoryId)
    if not isClient() or not memoryId then return end
    local lease=N.leases[memoryId]
    if not lease or lease.cameraId~=cameraId then return end
    if lease.granted then N.retiredUploads[memoryId]={cameraId=cameraId,expires=getTimestampMs()+300000} end
    N.leases[memoryId]=nil
    send("release",{cameraId=cameraId,memoryId=memoryId,coverage=true})
end

function N.leaseMessage(memoryId)
    local lease = N.leases[memoryId]
    return lease and lease.reason or ""
end

function N.aimTerminal(object,slot,camera,yaw,pitch,action,zoom,computer)
    if not isClient() then return false end
    local square=object and object:getSquare()
    local body=camera and camera.pzObject;local cameraSquare=body and body:getSquare()
    if not square or not cameraSquare then return false end
    N.traceAim("send camera="..tostring(camera:getModData().pzVideoCamera.id).." slot="..tostring(slot).." action="..tostring(action).." yaw="..tostring(yaw).." pitch="..tostring(pitch).." zoom="..tostring(zoom))
    if not computer then N.assignTerminal(object,slot,camera:getModData().pzVideoCamera.id) end
    local args={consoleCamera=CamRecorderConsole.matches(object),terminalSprite=object:getSprite():getName(),x=square:getX(),y=square:getY(),z=square:getZ(),index=object:getObjectIndex(),slot=slot,
        cx=cameraSquare:getX(),cy=cameraSquare:getY(),cz=cameraSquare:getZ(),cameraIndex=body:getObjectIndex(),cameraId=camera:getModData().pzVideoCamera.id,yaw=yaw,pitch=pitch,action=action or "turn",zoom=zoom or 0}
    return send("aimTerminal",computer and CamRecorderConsole.packet(args,computer) or args)
end
function N.assignTerminal(object, slot, cameraId, computer)
    if not isClient() then return false end
    local square = object and object:getSquare()
    if not square then return true end
    local args={
        x = square:getX(), y = square:getY(), z = square:getZ(), terminalSprite=object:getSprite():getName(),
        index = object:getObjectIndex(), slot = slot, cameraId = cameraId or ""
    }
    send("terminal",computer and CamRecorderConsole.packet(args,computer) or args)
    return true
end

local memoryRequests={}
function N.requestMemory(id,computer,playerNum)
    if not isClient() or not N.validId(id) then return end
    local now=getTimestampMs();if memoryRequests[id] and now-memoryRequests[id]<3000 then return end
    memoryRequests[id]=now
    local args={memoryId=id}
    if computer then
        local player=getSpecificPlayer(playerNum or 0)
        if player then sendClientCommand(player,N.module,"memoryList",CamRecorderConsole.packet(args,computer)) end
    else send("memoryList",args) end
end
local function nextUpload()
    if upload or not RecordingTransfer or not N.ready then return end
    local excluded={};local now=getTimestampMs()
    for id,untilTime in pairs(deferredUploads) do if untilTime>now then excluded[#excluded+1]=id else deferredUploads[id]=nil end end
    local memories,records={},{}
    for id,lease in pairs(N.leases) do if lease.granted then memories[#memories+1]=id end end
    for id,receipt in pairs(N.retiredUploads) do if receipt.expires>now then memories[#memories+1]=id end end
    for id,expires in pairs(tvUploads) do if expires>now then records[#records+1]=id else tvUploads[id]=nil end end
    for id,record in pairs(N.recordings) do if record.complete==false then records[#records+1]=id end end
    if #memories==0 and #records==0 then return end
    local manifest=RecordingTransfer.nextUploadAuthorized and RecordingTransfer.nextUploadAuthorized(table.concat(excluded,","),table.concat(memories,","),table.concat(records,",")) or (RecordingTransfer.nextUploadExcluding and RecordingTransfer.nextUploadExcluding(table.concat(excluded,",")) or RecordingTransfer.nextUpload())
    local fields = split(manifest)
    if #fields ~= 8 then return end
    local lease = N.leases[fields[2]]
    local retired=N.retiredUploads[fields[2]]
    if not tvUploads[fields[1]] and not N.recordings[fields[1]] and (not lease or not lease.granted or lease.cameraId ~= fields[3]) and (not retired or retired.cameraId~=fields[3] or retired.expires<=getTimestampMs()) then return end
    local capture=RecordingTransfer.uploadCapture and RecordingTransfer.uploadCapture(fields[1]) or ""
    local capturedMs,gameDate=capture:match("^(%d+)|(.*)$")
    upload = {
        id = fields[1], memoryId = fields[2], cameraId = fields[3],
        bytes = tonumber(fields[4]), chunks = tonumber(fields[5]),
        seconds = tonumber(fields[6]), frames = tonumber(fields[7]), sha256 = fields[8],
        tapeOrder=RecordingTransfer.uploadOrder and RecordingTransfer.uploadOrder(fields[1]) or nil,
        capturedMs=tonumber(capturedMs),gameDate=gameDate,
        securitySession=RecordingTransfer.uploadSecuritySession and RecordingTransfer.uploadSecuritySession(fields[1]) or nil,
        touched=getTimestampMs(), cctvOverlay = RecordingTransfer.uploadHasOverlay and RecordingTransfer.uploadHasOverlay(fields[1]) or false, announced = true
    }
    send("announce", upload)
end

local function clearDownload(id)
    downloads[id]=nil
    for i=#transferQueue,1,-1 do
        if transferQueue[i].command=="download" and transferQueue[i].args.id==id then table.remove(transferQueue,i) end
    end
end
local function fillDownload(current)
    while current.requested<current.chunks and current.requested<current.next+downloadWindow do
        local index=current.requested;current.requested=index+1
        send("download",{id=current.recording.id,index=index,screenId=current.screenId})
    end
end
local function requestDownload(recording,screenId)
    if not RecordingTransfer then return end
    if (not screenId and recording.complete~=true) or (deferredDownloads[recording.id] or 0)>getTimestampMs() then return end
    if RecordingTransfer.hasDownload(recording.id) then downloadWanted[recording.id]=nil;return end
    downloadWanted[recording.id]=recording.memoryId
    if downloads[recording.id] then return end
    local active=0;for _ in pairs(downloads) do active=active+1 end
    if active>=2 then return end
    if not RecordingTransfer.beginDownload(recording.id, recording.bytes, recording.sha256) then return end
    local chunks=math.ceil(recording.bytes/N.maxChunk)
    downloads[recording.id] = {recording=recording,next=0,requested=0,chunks=chunks,pending={},screenId=screenId,touched=getTimestampMs()}
    fillDownload(downloads[recording.id])
end

function N.requestScreenRecording(recording,screenId) requestDownload(recording,screenId) end
local handlers = {}
function N.memorySyncing(id)
    if not isClient() then return false end
    if not N.ready or memoryRequests[id] and not N.memorySync[id] then return true end
    local status=N.memorySync[id];if status and (tonumber(status.pending) or 0)>0 then return true end
    for _,memory in pairs(downloadWanted) do if memory==id then return true end end
    return false
end
function handlers.memorySync(args) if N.validId(args.memoryId) then N.memorySync[args.memoryId]=args end end
function handlers.downloadDenied(args)
    if not downloads[args.id] then return end
    clearDownload(args.id);downloadWanted[args.id]=nil
    deferredDownloads[args.id]=getTimestampMs()+15000
end
function handlers.memoryDetached(args)
    if not N.validId(args.cameraId) or not N.validId(args.memoryId) then return end
    local lease=N.leases[args.memoryId]
    if lease and lease.granted and lease.cameraId==args.cameraId then N.retiredUploads[args.memoryId]={cameraId=args.cameraId,expires=getTimestampMs()+300000} end
    if lease and lease.cameraId==args.cameraId then N.leases[args.memoryId]=nil end
    local device=N.devices[args.cameraId]
    if device and device.memoryId==args.memoryId then device.memoryId="";device.memoryCapacity=0 end
    if PZVideoDevices and PZVideoDevices.memoryDetached then PZVideoDevices.memoryDetached(args.cameraId,args.memoryId)
    elseif FixedProbe and FixedProbe.unregisterAutomaticSecurity then FixedProbe.unregisterAutomaticSecurity(args.cameraId) end
end
function N.applyConsoleErase(memory,capacity,ids,format)
    if not N.validId(memory) or not tonumber(capacity) or type(ids)~="string" then return false end
    local changes={}
    for id in ids:gmatch("[^,]+") do
        if not N.validId(id) then return false end
        if not erased[id] then changes[#changes+1]=id end
        downloads[id]=nil;downloadWanted[id]=nil;N.recordings[id]=nil
        if upload and upload.id==id then upload=nil end
        for i=#transferQueue,1,-1 do if transferQueue[i].args.id==id then table.remove(transferQueue,i) end end
    end
    if #changes==0 and not format then return true end
    if CamRecorderCctvUI then
        local changed={}
        for _,id in ipairs(changes) do changed[id]=true end
        CamRecorderCctvUI.invalidateErased(memory,changed)
    end
    if not RecordingTransfer.eraseCard(memory,capacity,table.concat(changes,","),format) then return false end
    for _,id in ipairs(changes) do erased[id]=true end
    N.mediaRevision[memory]=(N.mediaRevision[memory] or 0)+1
    return true
end
function handlers.consoleErased(args)
    N.applyConsoleErase(args.memoryId,args.capacity,args.ids,false)
end
function handlers.rcaSocketResult(args)
    if PZVideoRCA then PZVideoRCA.socketResult(args) end
end
function handlers.consoleMemoryResult(args)
    if CamRecorderCctvUI then CamRecorderCctvUI.memoryResult(args) end
end
function handlers.worldCameraState(args)
    local x,y,z=N.integer(args.x,-1000000,1000000),N.integer(args.y,-1000000,1000000),N.integer(args.z,-32,32)
    if not x or not y or not z or not N.validId(args.cameraId) then return end
    local square=getCell():getGridSquare(x,y,z)
    if not square then return end
    local worlds=square:getWorldObjects()
    for i=0,worlds:size()-1 do
        local item=worlds:get(i):getItem()
        local d=item and item:getModData().pzVideoCamera
        if item and item:getID()==args.cameraItemId and d and d.id==args.cameraId then
            if args.field=="memory" then
                d.memory=args.memory and N.copy(args.memory) or nil
                if FixedProbe and FixedProbe.deviceId()==d.id then FixedProbe.bindMemory(d.id,d.memory and d.memory.id or "",d.memory and d.memory.capacity or 0) end
            elseif args.field=="power" then
                d.battery=args.battery and N.copy(args.battery) or nil
                d.powered=args.powered==true and d.battery~=nil and d.battery.charge>0
            end
            return
        end
    end
end
function handlers.memoryResult(args)
    local pending=N.memoryPending[args.cameraId]
    if not pending or pending.requestId~=args.requestId then return end
    N.memoryPending[args.cameraId]=nil
    local camera=pending.camera;local d=camera:getModData().pzVideoCamera
    if not d or d.id~=args.cameraId then return end
    if args.success and pending.action=="remove" then N.leases[pending.memoryId]=nil end
    if args.success and args.discardClientCardId and pending.action=="insert" then
        local player=getSpecificPlayer(pending.playerNum);local inventory=player and player:getInventory()
        local orphan=inventory and inventory.getItemById and inventory:getItemById(args.discardClientCardId)
        local stored=orphan and orphan:getModData().pzVideoMemory
        if stored and stored.id==pending.memoryId then local container=orphan:getContainer();if container then container:Remove(orphan) end end
    end
    if args.cameraKnown then
        local memory=args.memory
        d.memory=memory and N.validId(memory.id) and {version=1,id=memory.id,capacity=tonumber(memory.capacity),name=memory.name} or nil
        if d.memory and VideoMemory then VideoMemory.register(d.memory.id,d.memory.capacity) end
        if FixedProbe and FixedProbe.deviceId()==d.id then FixedProbe.bindMemory(d.id,d.memory and d.memory.id or "",d.memory and d.memory.capacity or 0) end
    end
    if args.success and pending.action=="format" and d.memory then
        VideoPlayer.load(d.memory.id,d.memory.capacity);VideoPlayer.formatCard()
        N.mediaRevision[d.memory.id]=(N.mediaRevision[d.memory.id] or 0)+1
        N.requestMemory(d.memory.id)
    end
    if args.success and pending.action=="remove" then N.restoreReturnedMemory(pending.playerNum,args.cardItemId,args.returnedMemory) end
    if args.success and args.cardItemId and pending.drag then memoryDrags[#memoryDrags+1]={playerNum=pending.playerNum,itemId=args.cardItemId,left=120} end
    if not args.success then
        print("[CamRecorder memory] Server rejected "..tostring(args.cameraId)..": "..tostring(args.reason))
        local player=getSpecificPlayer(pending.playerNum)
        if player and player.Say and CamRecorderText then player:Say(CamRecorderText("MemoryServerRejected")) end
    end
end
local function pollMemoryDrags()
    for i=#returnedIdentities,1,-1 do
        local p=returnedIdentities[i];local player=getSpecificPlayer(p.playerNum);local inv=player and player:getInventory()
        local item=inv and inv:getItemById(p.itemId)
        if item then
            item:getModData().pzVideoMemory=N.copy(p.memory)
            table.remove(returnedIdentities,i)
        else p.left=p.left-1;if p.left<=0 then print("[CamRecorder memory] Awaiting missing returned item "..tostring(p.itemId));table.remove(returnedIdentities,i) end end
    end
    for i=#memoryDrags,1,-1 do
        local pending=memoryDrags[i];local player=getSpecificPlayer(pending.playerNum)
        local inv=player and player:getInventory();local item=inv and inv.getItemById and inv:getItemById(pending.itemId)
        if item then
            if ISMouseDrag and not ISMouseDrag.dragging then ISMouseDrag.dragging={item};ISMouseDrag.draggingFocus=nil end
            table.remove(memoryDrags,i)
        else pending.left=pending.left-1;if pending.left<=0 then table.remove(memoryDrags,i) end end
    end
end
function handlers.device(args)
    if N.validId(args.id) then N.devices[args.id] = N.copy(args) end
end
function handlers.aimRejected(args)
    N.traceAim("rejected camera="..tostring(args.cameraId).." reason="..tostring(args.reason))
    print("[CamRecorder remote aim] Server rejected "..tostring(args.cameraId)..": "..tostring(args.reason))
    local player=getPlayer()
    if player and player.Say and CamRecorderText then player:Say(CamRecorderText("RemoteAimRejected")) end
end
function handlers.cameraAim(args)
    N.traceAim("received camera="..tostring(args.cameraId).." yaw="..tostring(args.yaw).." pitch="..tostring(args.pitch).." fov="..tostring(args.fov))
    if not N.validId(args.cameraId) or not N.number(args.yaw,-180,180) or not N.number(args.pitch,-80,80) or not N.integer(args.fov,20,75) then return end
    local x,y,z=N.integer(args.x,-1000000,1000000),N.integer(args.y,-1000000,1000000),N.integer(args.z,-32,32)
    if not x or not y or not z then return end
    local sq=getCell():getGridSquare(x,y,z);local objects=sq and sq:getObjects()
    if not objects then return end
    for i=0,objects:size()-1 do
        local object=objects:get(i);local md=object:getModData();local d=md and md.pzVideoCamera
        if d and d.id==args.cameraId then
            N.traceAim("apply-local camera="..d.id)
            d.yaw=args.yaw;d.pitch=args.pitch;d.fov=args.fov
            object:invalidateRenderChunkLevel(256)
            if PZVideoDevices and PZVideoDevices.maintainWatch then PZVideoDevices.maintainWatch() end
            if PZVideoSecurityTerminal then PZVideoSecurityTerminal.syncWorld() end
            return
        end
    end
end
function handlers.recording(args)
    if not N.validId(args.id) or erased[args.id] then return end
    N.recordings[args.id] = N.copy(args)
    if args.complete == true and memoryRequests[args.memoryId] and getTimestampMs()-memoryRequests[args.memoryId]<30000 then requestDownload(N.recordings[args.id]) end
end
function handlers.ready(args)
    if not N.ready then print("[CamRecorder network] Server handshake received") end
    N.ready = tonumber(args.protocol) == N.protocol
    N.transferScheduling=args.transferScheduling==true
    downloadWindow=N.ready and N.integer(args.downloadWindow,1,8) or 1
    downloadWindow=downloadWindow or 1
end
function handlers.lease(args)
    if not N.validId(args.memoryId) then return end
    if args.reason=="outside_coverage" then N.releaseCoverage(args.cameraId,args.memoryId);return end
    local lease=N.leases[args.memoryId]
    if not lease then
        if args.granted==true and N.validId(args.cameraId) then
            send("release",{cameraId=args.cameraId,memoryId=args.memoryId,coverage=true})
        end
        return
    end
    local fixture=PZVideoFixtures and PZVideoFixtures.loaded and PZVideoFixtures.loaded[args.cameraId]
    local data=fixture and fixture:getModData().pzVideoCamera
    if args.granted==true and data and (not data.memory or data.memory.id~=args.memoryId) then
        -- A reply queued before physical ejection must not renew a retired writer forever.
        N.leases[args.memoryId]=nil
        send("release",{cameraId=args.cameraId,memoryId=args.memoryId})
        return
    end
    lease.cameraId = args.cameraId or lease.cameraId
    lease.granted = args.granted == true
    lease.reason = args.reason or ""
    N.leases[args.memoryId] = lease
end
function handlers.uploadRejected(args)
    if upload and upload.id==args.id then
        print("[CamRecorder upload rejected] "..tostring(args.id)..": "..tostring(args.reason))
        deferredUploads[args.id]=getTimestampMs()+30000
        for i=#transferQueue,1,-1 do local item=transferQueue[i];if item.command=="upload" and item.args.id==args.id then table.remove(transferQueue,i) end end
        upload=nil
    end
end
function handlers.uploadReady(args)
    if not upload or upload.id~=args.id then return end
    upload.touched=getTimestampMs()
    local index=tonumber(args.next) or 0
    if index>=upload.chunks then RecordingTransfer.markUploaded(upload.id);upload=nil;return end
    if index<0 or index~=math.floor(index) then return end
    local payload=RecordingTransfer.readChunk(upload.id,index)
    if payload~="" then send("upload",{id=upload.id,index=index,payload=payload}) else handlers.uploadRejected({id=upload.id,reason="local_unit_expired"}) end
end
function handlers.uploadAck(args)
    if not upload or upload.id ~= args.id then return end
    upload.touched=getTimestampMs()
    local nextIndex = tonumber(args.next)
    if nextIndex and nextIndex >= upload.chunks then
        RecordingTransfer.markUploaded(upload.id)
        upload = nil
        return
    end
    if nextIndex then
        local payload = RecordingTransfer.readChunk(upload.id, nextIndex)
        if payload ~= "" then send("upload", { id = upload.id, index = nextIndex, payload = payload }) else handlers.uploadRejected({id=upload.id,reason="local_unit_expired"}) end
    end
end
function handlers.downloadChunk(args)
    local current = downloads[args.id]
    if not current then return end
    local index=N.integer(args.index,current.next,current.requested-1)
    if not index or tonumber(args.chunks)~=current.chunks or type(args.payload)~="string" or #args.payload>16384 then return end
    if current.pending[index] then return end
    current.pending[index]=args.payload
    -- Out-of-order responses stay in a bounded window; the file/checksum still
    -- receives exactly the original byte sequence.
    while current.pending[current.next] do
        if not RecordingTransfer.appendDownload(args.id,current.next,current.pending[current.next]) then clearDownload(args.id);return end
        current.pending[current.next]=nil;current.next=current.next+1;current.touched=getTimestampMs()
    end
    if current.next >= current.chunks then
        local r = current.recording
        local ok
        if RecordingTransfer.finishGroupedDownload then ok=RecordingTransfer.finishGroupedDownload(r.id,r.memoryId,tonumber(r.capacity),r.cameraId,tonumber(r.seconds),tonumber(r.frames),r.cctvOverlay==true,r.tapeOrder or "",tonumber(r.capturedMs) or 0,r.gameDate or "",r.securitySession or "")
        elseif RecordingTransfer.finishTimedDownload then ok=RecordingTransfer.finishTimedDownload(r.id,r.memoryId,tonumber(r.capacity),r.cameraId,tonumber(r.seconds),tonumber(r.frames),r.cctvOverlay==true,r.tapeOrder or "",tonumber(r.capturedMs) or 0,r.gameDate or "")
        elseif RecordingTransfer.finishOrderedDownload then ok=RecordingTransfer.finishOrderedDownload(r.id,r.memoryId,tonumber(r.capacity),r.cameraId,tonumber(r.seconds),tonumber(r.frames),r.cctvOverlay==true,r.tapeOrder or "")
        elseif RecordingTransfer.finishStyledDownload then ok=RecordingTransfer.finishStyledDownload(r.id,r.memoryId,tonumber(r.capacity),r.cameraId,tonumber(r.seconds),tonumber(r.frames),r.cctvOverlay==true)
        else ok=RecordingTransfer.finishDownload(r.id,r.memoryId,tonumber(r.capacity),r.cameraId,tonumber(r.seconds),tonumber(r.frames)) end
        if ok then downloadWanted[r.id]=nil;N.mediaRevision[r.memoryId]=(N.mediaRevision[r.memoryId] or 0)+1
        else print("[CamRecorder download] Validation failed for "..tostring(r.id)) end
        clearDownload(args.id)
    else fillDownload(current) end
end

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= N.module then return end
    local handler = handlers[command]
    if handler and type(args) == "table" then handler(args) end
end)

Events.OnGameStart.Add(function()
    N.devices = {};N.recordings = {};N.mediaRevision={};N.memorySync={};downloadWanted={};N.leases = {};N.ready = not isClient()
    deferredUploads={};deferredDownloads={};tvUploads={};N.transferScheduling=false;transferQueue={};transferAt=0;transferTokens=65536;downloadWindow=1;upload = nil;downloads = {};published = {};tick = 0;N.memoryPending={}
    N.retiredUploads={};memoryDrags={};returnedIdentities={};erased={};memoryRequests={}
    if isClient() then N.traceAim("client-ready remote-aim-v3");send("hello", { protocol = N.protocol }) end
end)

Events.OnTick.Add(function()
    if not isClient() then return end
    pollMemoryDrags()
    pumpTransfers()
    tick = tick + 1
    if tick < 300 then return end
    tick = 0
    if not N.ready then send("hello",{protocol=N.protocol});return end
    for memoryId, lease in pairs(N.leases) do
        if lease.granted then send("touch", { memoryId = memoryId, cameraId = lease.cameraId }) end
    end
    local now=getTimestampMs()
    for id,current in pairs(downloads) do
        if now-current.touched>15000 then
            if current.retry==current.next then
                handlers.downloadDenied({id=id})
            else
                current.retry=current.next;current.touched=now
                send("download",{id=id,index=current.next,screenId=current.screenId})
            end
        end
    end
    for id,untilTime in pairs(deferredDownloads) do if untilTime<=now then deferredDownloads[id]=nil end end
    if upload and getTimestampMs()-(upload.touched or 0)>15000 then upload.touched=getTimestampMs();send("announce",upload) end
    nextUpload()
    for _,record in pairs(N.recordings) do if record.complete==true and memoryRequests[record.memoryId] and now-memoryRequests[record.memoryId]<30000 then requestDownload(record) end end
end)
