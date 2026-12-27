require "PZVideoCameraAim"
require "PZVideoNetwork"
require "PZVideoMemoryServer"
require "PZVideoPowerServer"
require "PZVideoRCASocket"
require "PZVideoAccessServer"
require "PZVideoTransferBudget"

local N = CamRecorderNet
local Access=CamRecorderAccessServer
local FIXTURE_SPRITE = "media/textures/Item_CamRecorder_SecurityCamera.png"
local STATE_KEY = "CamRecorder.Server.v1"
local state
-- The Java storage bridge keeps bytes under the active profile's CamRecorder folder.
-- Preserve native file IO for dedicated installations that do not load Java mods.
local function storageReader(name,create)
    if ModStorage and ModStorage.reader then return ModStorage.reader(name) end
    return getFileReader(name,create)
end
local function storageWriter(name,create,append)
    if ModStorage and ModStorage.writer then return ModStorage.writer(name,create,append) end
    return getFileWriter(name,create,append)
end
local function traceAim(message)
    pcall(function()
        local writer=storageWriter("CamRecorder-mp-control-server.log",true,true)
        if writer then writer:write(tostring(getTimestampMs and getTimestampMs() or 0).." "..message.."\n");writer:close() end
    end)
end

local function now()
    local time = getGameTime and getGameTime()
    return time and time:getWorldAgeHours() * 3600 or 0
end

local function username(player)
    return player and player:getUsername() or ""
end

local function near(player, x, y, z, range)
    x = N.number(x, -1000000, 1000000)
    y = N.number(y, -1000000, 1000000)
    z = N.number(z, -32, 32)
    if not player or not x or not y or not z then return false end
    return math.abs(player:getZ() - z) < 1
        and (player:getX() - x) ^ 2 + (player:getY() - y) ^ 2 <= range * range
end

local function initialize()
    state = ModData.getOrCreate(STATE_KEY)
    state.protocol = N.protocol
    state.devices = type(state.devices) == "table" and state.devices or {}
    state.memories = type(state.memories) == "table" and state.memories or {}
    state.recordings = type(state.recordings) == "table" and state.recordings or {}
    state.leases = type(state.leases) == "table" and state.leases or {}
end

local function reply(player, command, args)
    sendServerCommand(player, N.module, command, args or {})
end

local reconciledUploads={}
local finishRecording
local transfers=CamRecorderTransferBudget.new(function() return getTimestampMs() end)
local function configureTransfers()
    local v=SandboxVars and (SandboxVars.CamRecorder or SandboxVars.PZVideoLab) or {}
    local rates={128,256,512,1024,2048,4096}
    transfers:configure((rates[v.ServerUploadRate or 4] or 1024)*1024,(rates[v.ServerDownloadRate or 5] or 2048)*1024,({1,2,3,4,8,16})[v.UploadClients or 4] or 4)
end
local function transferGroup(recording)
    return CamRecorderTransferBudget.group(state,recording,function(owner)
        if not Faction or not Faction.getPlayerFaction then return nil end
        local ok,faction=pcall(Faction.getPlayerFaction,owner)
        return ok and faction and faction:getName() or nil
    end)
end

local function grantUpload(player,recording,command)
    configureTransfers()
    local name=username(player);local key=name.."|"..recording.id
    local nextIndex=recording.received
    if nextIndex>=recording.chunks then if not recording.complete and not finishRecording(recording) then return end;reply(player,"uploadAck",{id=recording.id,next=nextIndex});return end
    local bytes=math.ceil(math.min(N.maxChunk,recording.bytes-nextIndex*N.maxChunk)/3)*4
    if not transfers:enqueue("up",key,transferGroup(recording),name,bytes,function()
        reply(player,command or "uploadReady",{id=recording.id,next=recording.received})
    end) then reply(player,"uploadRejected",{id=recording.id,reason="queue_busy"}) end
    transfers:pump()
end

local function retireCoverage(memoryId,lease)
    state.detachedUploads=state.detachedUploads or {}
    state.detachedUploads[lease.cameraId.."|"..memoryId.."|"..lease.owner]={
        owner=lease.owner,cameraId=lease.cameraId,expires=getTimestampMs()/1000+300
    }
    state.leases[memoryId]=nil
    sendServerCommand(N.module,"securityCapture",{cameraId=lease.cameraId,active=false})
end

local function cleanLeases()
    for memoryId, lease in pairs(state.leases) do
        if type(lease) ~= "table" or (tonumber(lease.expires) or 0) <= now() then
            if type(lease)=="table" and lease.owner and state.security and state.security[lease.cameraId] then retireCoverage(memoryId,lease)
            else state.leases[memoryId] = nil end
        end
    end
end

local function devicePacket(device)
    return {
        id = device.id, x = device.x, y = device.y, z = device.z,
        rotation = device.rotation, yaw = device.yaw, pitch = device.pitch,
        height = device.height, fov = device.fov, powered = device.powered,
        memoryId = device.memoryId, memoryCapacity = device.memoryCapacity,
        updated = device.updated
    }
end

local function snapshot(player)
    cleanLeases()
    for _, device in pairs(state.devices) do reply(player, "device", devicePacket(device)) end
    for _, recording in pairs(state.recordings) do
        if Access.readMemory(state,player,recording.memoryId,recording.cameraId) then reply(player, "recording", {
            id = recording.id, memoryId = recording.memoryId, cameraId = recording.cameraId,
            bytes = recording.bytes, chunks = recording.chunks, sha256 = recording.sha256,
            tapeOrder=recording.tapeOrder, capturedMs=recording.capturedMs, gameDate=recording.gameDate, securitySession=recording.securitySession,
            seconds = recording.seconds, frames = recording.frames, cctvOverlay = recording.cctvOverlay==true,
            capacity = recording.capacity, complete = recording.complete == true, created = recording.created
        })
    end
    end
    for id in pairs(state.security or {}) do Access.send(state,player,id) end
    reply(player, "ready", { protocol = N.protocol, transferScheduling=true, downloadWindow=8 })
end

local function upsertDevice(player, args)
    if not N.validId(args.id) then return end
    local canonical=Access.find(state,args.id,args)
    if canonical then
        local e=Access.discover(state,canonical);local md=canonical:getModData();local d,m=md.pzVideoCamera,md.pzVideoMount;local sq=canonical:getSquare()
        if not near(player,sq:getX()+(m.x or .5),sq:getY()+(m.y or .5),sq:getZ(),N.captureRange()) then return end
        args={id=d.id,x=sq:getX()+(m.x or .5),y=sq:getY()+(m.y or .5),z=sq:getZ()+(m.height or 0),rotation=m.yaw or 0,yaw=d.yaw,pitch=d.pitch,height=0,fov=d.fov,
            powered=sq:haveElectricity() or sq:hasGridPower(),memoryId=d.memory and d.memory.id or "",memoryCapacity=d.memory and d.memory.capacity or 0}
    elseif state.security and state.security[args.id] then return
    elseif not near(player,args.x,args.y,args.z,6) then return end
    local device = {
        id = args.id,
        x = N.number(args.x, -1000000, 1000000),
        y = N.number(args.y, -1000000, 1000000),
        z = N.number(args.z, -32, 32),
        rotation = N.number(args.rotation, -360, 360) or 0,
        yaw = N.number(args.yaw, -180, 180) or 0,
        pitch = N.number(args.pitch, -90, 90) or 0,
        height = N.number(args.height, -2, 2) or 0,
        fov = N.integer(args.fov, 20, 75) or 60,
        powered = args.powered == true,
        memoryId = N.validId(args.memoryId) and args.memoryId or "",
        memoryCapacity = N.integer(args.memoryCapacity, 4096, N.maxRecordingBytes) or 0,
        updated = now(),
        owner = username(player)
    }
    state.devices[device.id] = device
    if device.memoryId ~= "" then
        local memory = state.memories[device.memoryId]
        if not memory then
            state.memories[device.memoryId] = {
                id = device.memoryId, capacity = device.memoryCapacity, used = 0, recordings = {}
            }
        end
    end
    sendServerCommand(N.module, "device", devicePacket(device))
end

local function acquire(player, args)
    cleanLeases()
    local device = state.devices[args.cameraId]
    local memoryId = N.validId(args.memoryId) and args.memoryId or nil
    local coverageZ=state.security and state.security[args.cameraId] and state.security[args.cameraId].z or device and device.z
    if not device or not memoryId or device.memoryId ~= memoryId
        or not near(player, device.x, device.y, coverageZ, N.captureRange()) then
        reply(player, "lease", { memoryId = memoryId or "", granted = false, reason = "invalid" })
        return
    end
    local current = state.leases[memoryId]
    if state.security and state.security[device.id] then
        local camera=Access.find(state,device.id)
        if not camera or camera:getModData().pzVideoCamera.recordingEnabled~=true then
            reply(player,"lease",{memoryId=memoryId,cameraId=device.id,granted=false,reason="stopped"});return
        end
    end
    local owner = username(player)
    if current and current.cameraId==device.id and current.owner~=owner and state.security and state.security[device.id] and getOnlinePlayers then
        local players=getOnlinePlayers()
        local holder
        for i=0,players:size()-1 do local candidate=players:get(i);if username(candidate)==current.owner then holder=candidate;break end end
        if not near(holder,device.x,device.y,coverageZ,N.captureRange()) then
            retireCoverage(memoryId,current)
            if holder then reply(holder,"lease",{memoryId=memoryId,cameraId=device.id,granted=false,reason="outside_coverage"}) end
            current=nil
        end
    end
    if current and (current.owner ~= owner or current.cameraId ~= device.id) then
        reply(player, "lease", { memoryId = memoryId, granted = false, reason = "busy" })
        return
    end
    if not current and state.security and state.security[device.id] then
        local held=0
        for _,lease in pairs(state.leases) do if lease.owner==owner and state.security[lease.cameraId] then held=held+1 end end
        if held>=4 then reply(player,"lease",{memoryId=memoryId,cameraId=device.id,granted=false,reason="client_capacity"});return end
    end
    state.leases[memoryId] = {
        memoryId = memoryId, cameraId = device.id, owner = owner,
        expires = now() + N.leaseSeconds
    }
    reply(player, "lease", { memoryId = memoryId, cameraId = device.id, granted = true })
    if state.security and state.security[device.id] then sendServerCommand(N.module,"securityCapture",{cameraId=device.id,active=true}) end
end

local function touchLease(player, args)
    local lease = state.leases[args.memoryId]
    if lease and lease.owner == username(player) and lease.cameraId == args.cameraId then
        local fixture=state.security and state.security[lease.cameraId]
        local device=state.devices[lease.cameraId]
        if fixture and (not device or not near(player,device.x,device.y,fixture.z,N.captureRange())) then
            retireCoverage(args.memoryId,lease)
            reply(player,"lease",{memoryId=args.memoryId,cameraId=lease.cameraId,granted=false,reason="outside_coverage"})
            return
        end
        lease.expires = now() + N.leaseSeconds
    elseif state.security and state.security[args.cameraId] and N.validId(args.memoryId) then
        reply(player,"lease",{memoryId=args.memoryId,cameraId=args.cameraId,granted=false,reason="outside_coverage"})
    end
end

local function releaseLease(player, args)
    local lease = state.leases[args.memoryId]
    if lease and lease.owner == username(player)
        and (not args.cameraId or lease.cameraId == args.cameraId) then
        if args.coverage==true and state.security and state.security[lease.cameraId] then retireCoverage(args.memoryId,lease)
        else state.leases[args.memoryId] = nil end
    end
end

-- Client-only roof/tile props can change object indices. Resolve a uniquely matching
-- native terminal sprite instead of trusting an index that points at another object.
local function terminalObject(square,index,name)
    local objects=square and square:getObjects();if not objects then return nil end
    if type(name)~="string" or not name:match("^security_01_[0-5]$") then
        local object=index<objects:size() and objects:get(index) or nil
        local sprite=object and object:getSprite();local actual=sprite and sprite:getName() or ""
        return actual:match("^security_01_[0-5]$") and object or nil
    end
    local found
    for i=0,objects:size()-1 do
        local object=objects:get(i);local sprite=object:getSprite()
        if sprite and sprite:getName()==name then if found then return nil end;found=object end
    end
    return found
end
local function fixtureSpriteName(object)
    if not object then return "" end
    local sprite=object:getSprite();local name=sprite and sprite:getName() or ""
    if name==FIXTURE_SPRITE then return name end
    -- Runtime sprite ids are not in the dedicated server's sprite cache after reload.
    if object.getSpriteName then local saved=object:getSpriteName();if saved==FIXTURE_SPRITE then return saved end end
    return name
end
local function cameraObject(square,id)
    local objects=square and square:getObjects();if not objects then return nil end
    for i=0,objects:size()-1 do
        local object=objects:get(i);local d=object:getModData().pzVideoCamera
        if d and d.id==id then return object end
    end
end
require "PZVideoConsole"
local Console=CamRecorderConsole
local function consoleCamera(player,args)
    if type(args.enabled)~="boolean" or not N.validId(args.cameraId) then return end
    local pc=Console.resolve(player,nil,args)
    if not pc or not Console.canUse(pc,player) then return end
    if not args.enabled then
        -- Removing a local viewing binding cannot grant access to the camera.
        Console.bindCamera(pc,args.cameraId,false);return
    end
    local cx,cy,cz=N.integer(args.cx,-1000000,1000000),N.integer(args.cy,-1000000,1000000),N.integer(args.cz,-32,32)
    if not cx or not cy or not cz then return end
    local camera=cameraObject(getCell():getGridSquare(cx,cy,cz),args.cameraId)
    if fixtureSpriteName(camera)~=FIXTURE_SPRITE then return end
    local md=camera:getModData();local mount=md.pzVideoMount
    if not mount or mount.body=="digital" or mount.body=="normal" then return end
    local sq=pc:getSquare()
    if (cx+(tonumber(mount.x) or .5)-sq:getX()-.5)^2+(cy+(tonumber(mount.y) or .5)-sq:getY()-.5)^2>1600 then return end
    if not Access.allow(state,player,camera,"view") or not Access.link(state,player,pc,args.cameraId,args.pin) then return end
    Console.bindCamera(pc,args.cameraId,true)
end
local function consolePower(player,args)
    if type(args.enabled)~="boolean" then return end
    local pc=Console.resolve(player,nil,args)
    if not pc then return end
    local allowed=true
    Console.scan(pc,function(display)
        if not Console.linked(pc,display) then return end
        for _,id in pairs(display:getModData().pzVideoTerminal.assignments or {}) do
            if N.validId(id) and not Access.can(state,player,id,"control") then allowed=false;return end
        end
    end)
    if allowed then Console.setPower(pc,args.enabled) end
end
local function terminal(player, args)
    local x = N.integer(args.x, -1000000, 1000000)
    local y = N.integer(args.y, -1000000, 1000000)
    local z = N.integer(args.z, -32, 32)
    local index = N.integer(args.index, 0, 1024)
    local slot = N.integer(args.slot, 1, 4)
    if not x or not y or not z or not index then return end
    local square = getCell():getGridSquare(x, y, z)
    local objects = square and square:getObjects()
    local object = terminalObject(square,index,args.terminalSprite)
    local sprite = object and object:getSprite()
    local spriteName = sprite and sprite:getName() or ""
    local kind=tonumber(spriteName:match("^security_01_([0-5])$"))
    if not kind then return end
    local pc=args.pcX~=nil and Console.resolve(player,object,args,args.setting~="consoleLink")
    if args.pcX~=nil then if not pc then return end
    elseif not near(player,x+.5,y+.5,z,args.setting and 3 or 4) then return end
    local md = object:getModData()
    md.pzVideoTerminal = type(md.pzVideoTerminal) == "table" and md.pzVideoTerminal or { version = 1, assignments = {} }
    md.pzVideoTerminal.assignments = type(md.pzVideoTerminal.assignments) == "table" and md.pzVideoTerminal.assignments or {}
    local settings=md.pzVideoTerminal
    if args.setting~=nil then
        local key=args.setting
        if type(args.enabled)~="boolean" or (key~="enabled" and key~="alarmSound" and key~="alarmVisual" and key~="consoleLink") then return end
        for _,id in pairs(settings.assignments) do
            if N.validId(id) and not Access.can(state,player,id,"control") then return end
        end
        if key=="consoleLink" then if pc then Console.setLink(pc,object,args.enabled) end;return end
        if pc and (key=="alarmSound" or key=="alarmVisual") then
            local displays={}
            local allowed=true
            Console.scan(pc,function(display)
                local sprite=display:getSprite()
                local name=sprite and sprite:getName() or ""
                if not name:match("^security_01_[0-5]$") or not Console.linked(pc,display) then return end
                local options=display:getModData().pzVideoTerminal
                for _,id in pairs(options.assignments or {}) do
                    if N.validId(id) and not Access.can(state,player,id,"control") then allowed=false;return end
                end
                displays[#displays+1]=display
            end)
            if not allowed then return end
            Console.rememberOutput(pc,key,args.enabled)
            for _,display in ipairs(displays) do
                display:getModData().pzVideoTerminal[key]=args.enabled
                display:transmitModData()
            end
            return
        end
        settings[key]=args.enabled
        object:transmitModData()
        return
    end
    if not slot or slot>(kind<4 and 2 or 4) or settings.enabled==false then return end
    local id = N.validId(args.cameraId) and args.cameraId or nil
    local previous=md.pzVideoTerminal.assignments[slot];if previous and not Access.can(state,player,previous,"view") then return end
    if id then
        if not state.security or not state.security[id] or not Access.can(state,player,id,"view") then return end
        if not Access.link(state,player,object,id,args.pin) then return end
        for current = 1, 4 do if md.pzVideoTerminal.assignments[current] == id then md.pzVideoTerminal.assignments[current] = nil end end
    end
    md.pzVideoTerminal.assignments[slot] = id
    if CamRecorderMotionServer then CamRecorderMotionServer.track(object) end
    if CamRecorderScreenServer then CamRecorderScreenServer.clear(state,object,slot) end
    object:transmitModData()
end

local function storageName(recordingId)
    return "CamRecorder-server-" .. recordingId .. ".chunks.txt"
end

local function announce(player, args)
    local id=N.validId(args.id) and args.id or nil
    local memoryId=N.validId(args.memoryId) and args.memoryId or nil
    local cameraId=N.validId(args.cameraId) and args.cameraId or nil
    local bytes=N.integer(args.bytes,1,N.maxRecordingBytes)
    local chunks=N.integer(args.chunks,1,math.ceil(N.maxRecordingBytes/N.maxChunk)+1)
    local seconds=N.number(args.seconds,0.001,86400)
    local frames=N.integer(args.frames,1,1000000)
    local sha=type(args.sha256)=="string" and args.sha256:match("^[a-f0-9]+$") and #args.sha256==64 and args.sha256 or nil
    if not id or not memoryId or not cameraId or not bytes or not chunks or not seconds or not frames or not sha or chunks~=math.ceil(bytes/N.maxChunk) then return end
    local removed=state.memories[memoryId]
    if removed and removed.removed and removed.removed[id] then
        reply(player,"uploadRejected",{id=id,reason="erased"});return
    end
    local prior=state.recordings[id]
    if prior then
        if prior.owner~=username(player) or prior.memoryId~=memoryId or prior.cameraId~=cameraId or prior.sha256~=sha or prior.bytes~=bytes or prior.chunks~=chunks then
            reply(player,"uploadRejected",{id=id,reason="identity_mismatch"});return
        end
        if not prior.complete and not reconciledUploads[id] then
            -- Reconcile saved metadata with the durable sequential file after a server restart.
            local reader=storageReader(storageName(id),false);local received=0
            if reader then
                for _=1,prior.chunks do local line=reader:readLine();if not line then break end
                    local index,payload=line:match("^(%d+):(.+)$")
                    if tonumber(index)~=received or #payload>16384 then break end
                    received=received+1
                end
                reader:close()
            end
            prior.received=received;reconciledUploads[id]=true
        end
        -- A persisted, server-issued receipt authorizes continuation of this exact unit only.
        grantUpload(player,prior,"uploadReady");return
    end
    cleanLeases()
    local lease=state.leases[memoryId]
    if not lease or lease.owner~=username(player) or lease.cameraId~=cameraId then
        local retired=state.detachedUploads and state.detachedUploads[cameraId.."|"..memoryId.."|"..username(player)]
        lease=retired and retired.expires>getTimestampMs()/1000 and retired or nil
    end
    local displayMemory=CamRecorderScreenServer.uploadMemory(player,id,memoryId)
    local memory=state.memories[memoryId]
    if not memory and displayMemory then
        memory={id=memoryId,capacity=displayMemory.capacity,used=0,recordings={}};state.memories[memoryId]=memory
    end
    if (not lease and not displayMemory) or not memory or bytes>memory.capacity then reply(player,"uploadRejected",{id=id,reason="no_receipt_or_lease"});return end
    if memory.capacity==268435456 then
        local total=0
        for _,r in pairs(state.recordings) do if r.memoryId==memoryId then total=total+r.seconds end end
        if total+seconds>301 then reply(player,"uploadRejected",{id=id,reason="tape_full"});return end
    end
    -- Use a whitelisted .txt extension and truncate only when first creating a new unit.
    local writer=storageWriter(storageName(id),true,false)
    if not writer then reply(player,"uploadRejected",{id=id,reason="storage_unavailable"});return end
    writer:close()
    local recording={tapeOrder=type(args.tapeOrder)=="string" and #args.tapeOrder<100 and args.tapeOrder:match("^session%-%d+%-%x+%-unit%-%d+%.mp4$") or nil,id=id,memoryId=memoryId,cameraId=cameraId,bytes=bytes,chunks=chunks,sha256=sha,seconds=seconds,frames=frames,cctvOverlay=args.cctvOverlay==true,capacity=memory.capacity,received=0,complete=false,owner=username(player),created=now(),storageVersion=2}
    recording.capturedMs=N.integer(args.capturedMs,1,9007199254740991)
    if recording.cctvOverlay and N.validId(args.securitySession) then recording.securitySession=args.securitySession end
    if recording.capturedMs and type(args.gameDate)=="string" and args.gameDate:match("^%d%d/%d%d/%d%d%d%d %d%d:%d%d$") then
        recording.gameDate=args.gameDate
    end
    state.recordings[id]=recording;reconciledUploads[id]=true
    grantUpload(player,recording,"uploadReady")
end

finishRecording=function(recording)
    if recording.complete then return true end
        local memory = state.memories[recording.memoryId]
        if not memory then return false end
        recording.complete = true
        memory.used = math.min(memory.capacity, (tonumber(memory.used) or 0) + recording.bytes)
        memory.recordings[recording.id] = true
        sendServerCommand(N.module, "recording", {
            id = recording.id, memoryId = recording.memoryId, cameraId = recording.cameraId,
            bytes = recording.bytes, chunks = recording.chunks, sha256 = recording.sha256,
            tapeOrder=recording.tapeOrder, capturedMs=recording.capturedMs, gameDate=recording.gameDate, securitySession=recording.securitySession,
            seconds = recording.seconds, frames = recording.frames, cctvOverlay = recording.cctvOverlay==true, capacity = recording.capacity,
            complete = true, created = recording.created
        })
    return true
end

local function upload(player, args)
    local recording = state.recordings[args.id]
    local index = N.integer(args.index, 0, recording and recording.chunks - 1 or -1)
    local payload = type(args.payload) == "string" and args.payload or nil
    if not recording or recording.owner ~= username(player) or recording.complete
        or not index or not payload or #payload > math.ceil(N.maxChunk * 4 / 3) + 8
        or index ~= recording.received then return end
    local clean=payload:gsub("=+$","");local padding=#payload-#clean
    local expected=math.min(N.maxChunk,recording.bytes-index*N.maxChunk)
    if #payload%4~=0 or padding>2 or clean:find("[^A-Za-z0-9+/]") or #payload/4*3-padding~=expected then return end
    local creditKey=username(player).."|"..recording.id
    if not transfers:authorized(creditKey,username(player)) then grantUpload(player,recording,"uploadReady");return end
    local writer = storageWriter(storageName(recording.id), true, true)
    if not writer then return end
    writer:write(index .. ":" .. payload .. "\n")
    writer:close()
    transfers:release(creditKey,username(player))
    recording.received = recording.received + 1
    if recording.received>=recording.chunks then finishRecording(recording) end
    grantUpload(player,recording,"uploadAck")
end

local downloadReaders={}
local function closeDownloadReaders()
    for key,item in pairs(downloadReaders) do item.reader:close();downloadReaders[key]=nil end
end
local function readDownload(player, args)
    local recording = state.recordings[args.id]
    local wanted = N.integer(args.index, 0, recording and recording.chunks - 1 or -1)
    if not recording or not recording.complete or not wanted then return end
    if not Access.readMemory(state,player,recording.memoryId,recording.cameraId) and not CamRecorderScreenServer.canDownload(state,player,recording,args) then reply(player,"downloadDenied",{id=args.id});return end
    local now=getTimestampMs()
    local key=username(player).."|"..recording.id
    local cursor=downloadReaders[key]
    if cursor and (cursor.next~=wanted or now-cursor.touched>10000) then cursor.reader:close();downloadReaders[key]=nil;cursor=nil end
    if not cursor then
        local count=0;local oldestKey,oldest
        for k,item in pairs(downloadReaders) do count=count+1;if not oldest or item.touched<oldest then oldestKey=k;oldest=item.touched end end
        if count>=8 then downloadReaders[oldestKey].reader:close();downloadReaders[oldestKey]=nil end
        local reader=storageReader(storageName(recording.id),false);if not reader then reply(player,"downloadDenied",{id=args.id,reason="storage_unavailable"});return end
        cursor={reader=reader,next=0,touched=now};downloadReaders[key]=cursor
    end
    local reader=cursor.reader;cursor.touched=now
    local line = reader:readLine()
    while line do
        local index, payload = line:match("^(%d+):(.+)$")
        if tonumber(index) == wanted then
            reply(player, "downloadChunk", {
                id = recording.id, index = wanted, payload = payload,
                chunks = recording.chunks, bytes = recording.bytes, sha256 = recording.sha256,
                memoryId = recording.memoryId, cameraId = recording.cameraId,
                capacity = recording.capacity, tapeOrder=recording.tapeOrder, capturedMs=recording.capturedMs, gameDate=recording.gameDate, securitySession=recording.securitySession,
                seconds = recording.seconds, frames = recording.frames, cctvOverlay = recording.cctvOverlay==true
            })
            break
        end
        line = reader:readLine()
    end
    if not line then reply(player,"downloadDenied",{id=args.id,reason="missing_fragment"}) end
    cursor.next=wanted+1
    if not line or cursor.next>=recording.chunks then reader:close();downloadReaders[key]=nil end
end

local function download(player,args)
    local recording=state.recordings[args.id]
    local wanted=N.integer(args.index,0,recording and recording.chunks-1 or -1)
    if not recording or not recording.complete or not wanted then return end
    if not Access.readMemory(state,player,recording.memoryId,recording.cameraId) and not CamRecorderScreenServer.canDownload(state,player,recording,args) then reply(player,"downloadDenied",{id=args.id});return end
    configureTransfers()
    local name=username(player);local key=name.."|"..recording.id.."|"..string.format("%010d",wanted)
    local bytes=math.ceil(math.min(N.maxChunk,recording.bytes-wanted*N.maxChunk)/3)*4
    if not transfers:enqueue("down",key,transferGroup(recording),name,bytes,function() readDownload(player,args) end) then reply(player,"downloadDenied",{id=args.id,reason="queue_busy"}) end
    transfers:pump()
end

local function fixtureType(mount)
    if mount.body == "digital" then return "CamRecorder.VideoCameraPrototype" end
    if mount.body == "normal" then return "CamRecorder.VideoCameraNormal" end
    return "CamRecorder.SecurityCamera"
end
local function findCarried(player, square, itemId)
    local inventory = player:getInventory()
    local item = inventory.getItemById and inventory:getItemById(itemId) or nil
    if item then return item, nil, inventory end
    local worlds = square:getWorldObjects()
    for i = 0, worlds:size() - 1 do
        local world = worlds:get(i)
        local held = world:getItem()
        if held and held:getID() == itemId then return held, world, nil end
    end
end
local function placeFixture(player, args)
    local x = N.integer(args.x, -1000000, 1000000)
    local y = N.integer(args.y, -1000000, 1000000)
    local z = N.integer(args.z, -32, 32)
    if not x or not y or not z or not near(player, x + .5, y + .5, z, 4) then return end
    if type(args.mount) ~= "table" or type(args.camera) ~= "table" or not N.validId(args.camera.id) then return end
    local square = getCell():getGridSquare(x, y, z)
    if not square then return end
    local item, world = findCarried(player, square, args.itemId)
    if not item then return end
    if item:getFullType()=="CamRecorder.SecurityCamera" then
        local mx,my=N.number(args.mount.x,-.15,1.15),N.number(args.mount.y,-.15,1.15)
        if not mx or not my or not near(player,x+mx,y+my,z,3) then return end
    end
    local mount=args.mount
    local post=mount.kind=="post" and item:getFullType()=="CamRecorder.SecurityCamera"
    local height=N.number(mount.height,.1,post and N.postHeightMax or 1.25)
    if not N.number(mount.x,-.15,1.15) or not N.number(mount.y,-.15,1.15) or not height
        or not N.number(mount.yaw,-180,180) or (mount.kind~="wall" and mount.kind~="post" and mount.kind~="floor") then return end
    if post and height>1.25 then
        if type(mount.support)~="string" or mount.support=="" then return end
        local objects=square:getObjects()
        local found=false
        for i=0,objects:size()-1 do
            if fixtureSpriteName(objects:get(i))==mount.support then found=true;break end
        end
        if not found then return end
    end
    args.mount={version=2,x=mount.x,y=mount.y,height=height,yaw=mount.yaw,kind=mount.kind,edge=mount.edge=="W" and "W" or "N",depth=N.number(mount.depth or 0,-.35,.35) or 0,support=type(mount.support)=="string" and mount.support:sub(1,256) or nil}
    local object = IsoObject.new(square, FIXTURE_SPRITE, "CamRecorder")
    if object:getSprite() then object:getSprite():setName(FIXTURE_SPRITE) end
    object:setRenderYOffset(0)
    local md = object:getModData()
    local kind=item:getFullType()
    if kind~="CamRecorder.SecurityCamera" and kind~="CamRecorder.VideoCameraPrototype" and kind~="CamRecorder.VideoCameraNormal" then return end
    local saved=item:getModData().pzVideoCamera
    local cameraData=saved or {version=1,id=getRandomUUID()}
    if not N.validId(cameraData.id) then return end
    if state.security and state.security[cameraData.id] then
        if state.security[cameraData.id].x~=nil or not Access.can(state,player,cameraData.id,"owner") then return end
    end
    cameraData.yaw=0;cameraData.pitch=0;cameraData.height=0;cameraData.fov=60;cameraData.powered=false;cameraData.portable=false;cameraData.watch=nil
    args.mount.body=kind=="CamRecorder.SecurityCamera" and "security" or kind=="CamRecorder.VideoCameraPrototype" and "digital" or "normal"
    md.pzVideoMount = args.mount
    md.pzVideoCamera = cameraData
    square:AddSpecialObject(object)
    if not square:getObjects():contains(object) then return end
    if kind=="CamRecorder.SecurityCamera" then Access.install(state,object,username(player));Access.send(state,player,cameraData.id) end
    if player:getPrimaryHandItem() == item then player:setPrimaryHandItem(nil) end
    if player:getSecondaryHandItem() == item then player:setSecondaryHandItem(nil) end
    if world then
        square:transmitRemoveItemFromSquare(world)
    else
        local container = item:getContainer() or player:getInventory()
        container:Remove(item)
        sendRemoveItemFromContainer(container, item)
    end
    object:transmitCompleteItemToClients()
    if CamRecorderMotionServer then CamRecorderMotionServer.track(object) end
end
local function removeFixture(player, args)
    local x = N.integer(args.x, -1000000, 1000000)
    local y = N.integer(args.y, -1000000, 1000000)
    local z = N.integer(args.z, -32, 32)
    local index = N.integer(args.index, 0, 1024)
    if not x or not y or not z or not index or not near(player, x + .5, y + .5, z, 3) then return end
    if not N.validId(args.cameraId) then return end
    local square = getCell():getGridSquare(x, y, z)
    local objects = square and square:getObjects()
    local object = objects and index < objects:size() and objects:get(index) or nil
    local camera = object and object:getModData().pzVideoCamera
    if not camera or camera.id ~= args.cameraId then object=cameraObject(square,args.cameraId);camera=object and object:getModData().pzVideoCamera end
    if not camera then return end
    if not Access.allow(state,player,object,"owner") then return end
    local item = player:getInventory():AddItem(fixtureType(object:getModData().pzVideoMount or {}))
    if not item then return end
    item:getModData().pzVideoCamera = camera
    local acl=state.security and state.security[camera.id];if acl then item:getModData().pzVideoAccess={owner=acl.owner,circuit=acl.circuit};if acl.memoryId then state.attachedMemories[acl.memoryId]=nil end;acl.x=nil;acl.y=nil;acl.z=nil end
    sendAddItemToContainer(player:getInventory(), item)
    square:transmitRemoveItemFromSquare(object)
end
local function aimTerminal(player,args)
    traceAim("receive camera="..tostring(args.cameraId).." slot="..tostring(args.slot).." action="..tostring(args.action).." player="..username(player))
    local function reject(reason) traceAim("reject camera="..tostring(args.cameraId).." reason="..reason);reply(player,"aimRejected",{cameraId=args.cameraId,reason=reason}) end
    local x,y,z=N.integer(args.x,-1000000,1000000),N.integer(args.y,-1000000,1000000),N.integer(args.z,-32,32)
    local direct=args.consoleCamera==true
    local index,slot=N.integer(args.index,0,1024),N.integer(args.slot,1,direct and Console.maxCameras or 4)
    local cx,cy,cz=N.integer(args.cx,-1000000,1000000),N.integer(args.cy,-1000000,1000000),N.integer(args.cz,-32,32)
    local cameraIndex=N.integer(args.cameraIndex,0,1024)
    if not x or not y or not z or not cx or not cy or not cz or not index or not slot or not cameraIndex
        or not N.validId(args.cameraId) then reject("terminal_unavailable");return end
    local sq=getCell():getGridSquare(x,y,z);local list=sq and sq:getObjects()
    local object
    if direct then object=list and index<list:size() and list:get(index) or nil
    else object=terminalObject(sq,index,args.terminalSprite) end
    local sprite=object and object:getSprite();local name=sprite and sprite:getName() or ""
    local number=tonumber(name:match("^security_01_([0-5])$"))
    if direct then
        local pc=Console.resolve(player,nil,args)
        if not pc or pc~=object or not Console.canUse(pc,player) then reject("terminal_unavailable");return end
    elseif not number or slot>(number<4 and 2 or 4) then reject("terminal_changed");return end
    if direct then
        -- The PC controls its own bindings, not a monitor's channel assignment.
    elseif args.pcX~=nil then
        if not Console.resolve(player,object,args,true) then reject("terminal_unavailable");return end
    elseif not near(player,x+.5,y+.5,z,3) then reject("terminal_unavailable");return end
    local alarmSetting=args.action=="recordStop" or args.pcX~=nil and (args.action=="motionOn" or args.action=="motionOff")
    if not alarmSetting and not (sq:haveElectricity() or sq:hasGridPower()) then reject("terminal_unpowered");return end
    local terminal=direct and Console.cameras(object) or object:getModData().pzVideoTerminal
    if not alarmSetting and type(terminal)=="table" and terminal.enabled==false then reject("terminal_unpowered");return end
    if type(terminal)~="table" or type(terminal.assignments)~="table" or terminal.assignments[slot]~=args.cameraId then reject("unassigned");return end
    local cs=getCell():getGridSquare(cx,cy,cz);local cl=cs and cs:getObjects()
    local camera=cameraObject(cs,args.cameraId)
    local cameraSprite=camera and camera:getSprite()
    if fixtureSpriteName(camera)~=FIXTURE_SPRITE then reject("camera_changed");return end
    if not alarmSetting and not (cs:haveElectricity() or cs:hasGridPower()) then reject("camera_unpowered");return end
    if not Access.allow(state,player,camera,"control") then reject("denied");return end
    if not Access.link(state,player,object,args.cameraId,nil) then reject("circuit");return end
    local md=camera:getModData();local d,mount=md.pzVideoCamera,md.pzVideoMount
    if type(d)~="table" or type(mount)~="table" or d.id~=args.cameraId or mount.body=="digital" or mount.body=="normal" then reject("camera_changed");return end
    local px,py=cx+(tonumber(mount.x) or .5),cy+(tonumber(mount.y) or .5)
    if (px-x-.5)^2+(py-y-.5)^2>40*40 then reject("out_of_range");return end
    if args.action=="recordStart" or args.action=="recordStop" then
        local ok,reason=Access.setRecording(state,player,camera,args.action=="recordStart")
        if not ok then reject(reason) end;return
    end
    if args.action=="motionTest" then CamRecorderMotionServer.test(camera);return end
    if args.action=="motionOn" or args.action=="motionOff" then
        CamRecorderMotionServer.setEnabled(camera,args.action=="motionOn");return
    end
    local yaw,pitch,fov=PZVideoCameraAim.apply(d,args.action,args.yaw,args.pitch,args.zoom)
    if yaw==nil then reject("invalid_action");return end
    d.yaw=yaw;d.pitch=pitch;d.fov=fov;camera:transmitModData()
    local registered=state.devices[d.id];if registered then registered.yaw=yaw;registered.pitch=pitch;registered.fov=fov end
    traceAim("applied camera="..d.id.." yaw="..yaw.." pitch="..pitch.." fov="..fov)
    sendServerCommand(N.module,"cameraAim",{cameraId=d.id,x=cx,y=cy,z=cz,yaw=yaw,pitch=pitch,fov=fov})
end
local function memoryList(player,args)
    if not N.validId(args.memoryId) then return end
    local pc=CamRecorderConsole and args.pcX and CamRecorderConsole.resolve(player,nil,args,false,CamRecorderConsole.displayRange())
    if pc then Access.consoleReader(player,pc,args.memoryId) end
    local memory=state.memories[args.memoryId]
    if memory and memory.removed and Access.canReadErased(state,player,args.memoryId) then
        local ids={}
        for id in pairs(memory.removed) do
            ids[#ids+1]=id
            if #ids==48 then reply(player,"consoleErased",{memoryId=args.memoryId,capacity=memory.capacity,ids=table.concat(ids,",")});ids={} end
        end
        if #ids>0 then reply(player,"consoleErased",{memoryId=args.memoryId,capacity=memory.capacity,ids=table.concat(ids,",")}) end
    end
    local complete,pending,available=0,0,{}
    for _,recording in pairs(state.recordings) do
        if recording.memoryId==args.memoryId and Access.readMemory(state,player,recording.memoryId,recording.cameraId) then
            if recording.complete then complete=complete+1 else pending=pending+1 end
            available[#available+1]=recording
        end
    end
    table.sort(available,function(a,b)
        if a.complete~=b.complete then return a.complete==true end
        local first,second=tonumber(a.capturedMs) or tonumber(a.created) or 0,tonumber(b.capturedMs) or tonumber(b.created) or 0
        return first>second or first==second and a.id>b.id
    end)
    for _,recording in ipairs(available) do reply(player,"recording",N.copy(recording)) end
    reply(player,"memorySync",{memoryId=args.memoryId,complete=complete,pending=pending})
end

local function consoleMemory(player,args)
    if not N.validId(args.requestId) or not N.validId(args.memoryId) then return end
    local pc=CamRecorderConsole.resolve(player,nil,args)
    local function result(ok,reason,itemId)
        reply(player,"consoleMemoryResult",{requestId=args.requestId,success=ok,reason=reason or "",
            memory=pc and CamRecorderConsole.memory(pc),cardItemId=itemId})
    end
    if not pc or not CamRecorderConsole.canUse(pc,player) then result(false,"unavailable");return end
    if args.action=="insert" or args.action=="remove" then
        result(CamRecorderMemoryServer.consoleSlot(player,args,state,pc))
        return
    end
    local card=CamRecorderConsole.memory(pc)
    if not CamRecorderConsole.canRead(pc,player) or card.id~=args.memoryId then result(false,"denied");return end
    if args.action~="delete" and args.action~="format" then result(false,"invalid_action");return end
    local lease=state.leases[card.id]
    if lease and (lease.expires or 0)>now() then result(false,"busy");return end
    local memory=state.memories[card.id]
    if not memory then result(false,"invalid_memory");return end
    local wanted={}
    if args.action=="delete" then
        if type(args.ids)~="string" or #args.ids>4096 then result(false,"invalid_recording");return end
        local count=0
        for id in args.ids:gmatch("[^,]+") do
            count=count+1
            local recording=state.recordings[id]
            if count>64 or not N.validId(id) or recording and recording.memoryId~=card.id then result(false,"invalid_recording");return end
            wanted[id]=true
        end
        if count==0 then result(false,"invalid_recording");return end
    else
        for id,recording in pairs(state.recordings) do if recording.memoryId==card.id then wanted[id]=true end end
        for key,entry in pairs(state.detachedUploads or {}) do
            if key==entry.cameraId.."|"..card.id.."|"..entry.owner then state.detachedUploads[key]=nil end
        end
    end
    memory.removed=memory.removed or {}
    for id in pairs(wanted) do
        local recording=state.recordings[id]
        if recording then
            for key,cursor in pairs(downloadReaders) do
                if key:sub(-#id-1)=="|"..id then cursor.reader:close();downloadReaders[key]=nil end
            end
            local writer=storageWriter(storageName(id),true,false)
            if writer then writer:close() end
            if recording.complete then memory.used=math.max(0,(tonumber(memory.used) or 0)-recording.bytes) end
            memory.recordings[id]=nil;state.recordings[id]=nil;reconciledUploads[id]=nil
        end
        memory.removed[id]=true
    end
    result(true)
end

require "CamRecorderVHSSlot"
local function vhsMemory(player,args)
    if not N.validId(args.requestId) or not N.validId(args.memoryId) then return end
    local camera=args.source and CamRecorderMemoryServer.resolveCamera(player,args)
    local cd=camera and camera:getModData().pzVideoCamera
    local kind=camera and camera.getFullType and camera:getFullType()
    local cameraOK=cd and cd.id==args.cameraId and (kind=="CamRecorder.VideoCameraVHSPreview" or kind=="CamRecorder.VideoCameraVHSCPreview") and args.action=="format"
    local pc=not args.source and CamRecorderVHSSlot.resolve(player,args)
    local function memory() return cameraOK and cd.memory or pc and CamRecorderVHSSlot.memory(pc) end
    local function result(ok,reason,itemId,returnedMemory)
        reply(player,args.source and "memoryResult" or "vhsMemoryResult",{requestId=args.requestId,cameraId=args.cameraId,cameraKnown=cameraOK==true,success=ok,reason=reason or "",
            memory=memory(),cardItemId=itemId,returnedMemory=returnedMemory})
    end
    if not cameraOK and (not pc or not CamRecorderVHSSlot.near(pc,player,3)) then result(false,"unavailable");return end
    if pc and not CamRecorderTVInput.allows(pc,"vhs") then result(false,"display_occupied_or_off");return end
    if args.action=="insert" or args.action=="remove" then
        local ok,reason,itemId,returnedMemory=CamRecorderVHSSlot.slot(player,args,true)
        if ok then CamRecorderScreenServer.clear(state,pc,1) end
        result(ok,reason,itemId,returnedMemory)
        return
    end
    local card=memory()
    if not card or card.id~=args.memoryId then result(false,"denied");return end
    if args.action~="delete" and args.action~="format" then result(false,"invalid_action");return end
    local lease=state.leases[card.id]
    if lease and (lease.expires or 0)>now() then result(false,"busy");return end
    if pc then CamRecorderScreenServer.clear(state,pc,1) end
    local memory=state.memories[card.id]
    if not memory then result(true);return end
    local wanted={}
    if args.action=="delete" then
        if type(args.ids)~="string" or #args.ids>4096 then result(false,"invalid_recording");return end
        local count=0
        for id in args.ids:gmatch("[^,]+") do
            count=count+1
            local recording=state.recordings[id]
            if count>64 or not N.validId(id) or recording and recording.memoryId~=card.id then result(false,"invalid_recording");return end
            wanted[id]=true
        end
        if count==0 then result(false,"invalid_recording");return end
    else
        for id,recording in pairs(state.recordings) do if recording.memoryId==card.id then wanted[id]=true end end
        for key,entry in pairs(state.detachedUploads or {}) do
            if key==entry.cameraId.."|"..card.id.."|"..entry.owner then state.detachedUploads[key]=nil end
        end
    end
    memory.removed=memory.removed or {}
    for id in pairs(wanted) do
        local recording=state.recordings[id]
        if recording then
            for key,cursor in pairs(downloadReaders) do
                if key:sub(-#id-1)=="|"..id then cursor.reader:close();downloadReaders[key]=nil end
            end
            local writer=storageWriter(storageName(id),true,false)
            if writer then writer:close() end
            if recording.complete then memory.used=math.max(0,(tonumber(memory.used) or 0)-recording.bytes) end
            memory.recordings[id]=nil;state.recordings[id]=nil;reconciledUploads[id]=nil
        end
        memory.removed[id]=true
    end
    result(true)
end

require "PZVideoScreensServer"
require "PZVideoMotionServer"
local handlers = {
    motionSensor = function(player,args) CamRecorderMotionServer.command(state,player,args) end,
    screen = function(player,args) CamRecorderScreenServer.command(state,player,args) end,
    access = function(player,args) Access.command(state,player,args) end,
    memoryList = memoryList,
    powerAction = function(player,args) CamRecorderPowerServer.command(player,args,state) end,
    memoryAction = function(player,args) if args.action=="format" then vhsMemory(player,args) else CamRecorderMemoryServer.command(player,args,state) end end,
    aimTerminal = aimTerminal,
    rcaSocket = function(player,args)
        local ok,plug=PZVideoRCASocket.command(player,args)
        reply(player,"rcaSocketResult",{requestId=args.requestId,success=ok,plug=plug})
    end,
    consolePower = consolePower,
    consoleCamera = consoleCamera,
    consoleMemory = consoleMemory,
    vhsMemory = vhsMemory,
    hello = function(player,args) snapshot(player,args);CamRecorderScreenServer.snapshot(state,player) end,
    device = upsertDevice,
    acquire = acquire,
    touch = touchLease,
    release = releaseLease,
    terminal = terminal,
    placeFixture = placeFixture,
    removeFixture = removeFixture,
    announce = announce,
    upload = upload,
    download = download
}

local function onClientCommand(module, command, player, args)
    if command=="aimTerminal" then traceAim("dispatch module="..tostring(module).." expected="..tostring(N.module).." args="..type(args)) end
    if module ~= N.module or type(args) ~= "table" then return end
    local handler = handlers[command]
    if handler then handler(player, args) end
end

Events.OnInitGlobalModData.Add(function(...) closeDownloadReaders();transfers:reset();reconciledUploads={};initialize(...) end)
Events.OnClientCommand.Add(onClientCommand)
Events.OnTick.Add(function() if state then configureTransfers();transfers:pump() end end)

if isServer() then traceAim("server-ready remote-aim-v3") end
