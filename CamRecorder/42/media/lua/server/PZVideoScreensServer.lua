require "PZVideoNetwork"
require "CamRecorderTVInput"
CamRecorderScreenServer={}
local S=CamRecorderScreenServer
local N=CamRecorderNet
local uploadRequests={}
local function target(args)
    local x,y,z=N.integer(args.x,-1000000,1000000),N.integer(args.y,-1000000,1000000),N.integer(args.z,-32,32)
    local index=N.integer(args.index,0,1024)
    if not x or not y or not z or not index then return end
    local sq=getCell():getGridSquare(x,y,z);local list=sq and sq:getObjects();local found;local matches=0
    if list then for i=0,list:size()-1 do local v=list:get(i);local sp=v:getSprite();local name=sp and sp:getName() or "";if name==args.sprite then if i==index then return v end;matches=matches+1;found=v end end end
    return matches==1 and found or nil
end
local function kind(object)
    local sp=object and object:getSprite();local name=sp and sp:getName() or "";local number=tonumber(name:match("^security_01_([0-5])$"))
    if number then return number<4 and 2 or 4,name end
    if object and instanceof(object,"IsoTelevision") then return 1,name end
end
local function near(player,object,range)
    local sq=object and object:getSquare();return sq and player and math.abs(player:getZ()-sq:getZ())<16 and (player:getX()-sq:getX()-.5)^2+(player:getY()-sq:getY()-.5)^2<=range*range
end
local function powered(object)
    local sq=object and object:getSquare()
    if not sq or not (sq:haveElectricity() or sq:hasGridPower()) then return false end
    if instanceof(object,"IsoTelevision") then
        local d=object:getDeviceData()
        return d and d:getIsTurnedOn() and not d:isPlayingMedia()
    end
    local settings=object:getModData().pzVideoTerminal
    return not settings or settings.enabled~=false
end
local function packet(state,e,slot)
    local p=e.slots[slot];local records={}
    if p then for id in p.ids:gmatch("[^,]+") do local record=state.recordings[id];if record and record.complete then records[#records+1]=N.copy(record) end end end
    local object=target(e);local tv=object and instanceof(object,"IsoTelevision")
    local tape=tv and CamRecorderVHSSlot.memory(object)
    return {screenId=e.id,x=e.x,y=e.y,z=e.z,index=e.index,sprite=e.sprite,slot=slot,playback=p,recordings=records,serverNow=getTimestampMs(),
        revision=e.revision or 0,vhsSlot=tv==true,vhsConnected=tv and CamRecorderVHSSlot.connected(object) or false,tape=tape and N.copy(tape) or nil}
end
local function screen(state,object)
    state.screens=state.screens or {}
    local md=object:getModData();local id=md.pzVideoDisplayId
    if not N.validId(id) then id=getRandomUUID() end
    local e=state.screens[id] or {id=id,slots={}}
    local sq=object:getSquare();local _,sprite=kind(object)
    e.x=sq:getX();e.y=sq:getY();e.z=sq:getZ();e.index=object:getObjectIndex();e.sprite=sprite
    state.screens[id]=e;md.pzVideoDisplayId=id
    return e
end
local function broadcast(state,object,e,slot)
    e.revision=(e.revision or 0)+1
    local md=object:getModData();md.pzVideoPlayback=e.slots;md.pzVideoPlaybackRevision=e.revision
    object:transmitModData();sendServerCommand(N.module,"screenState",packet(state,e,slot))
end
-- A VHS belongs to the physical TV, not to the client that pressed PLAY.
-- Only explicit, revision-checked controls may change this shared clock.
local function vhsControl(state,player,object,args)
    if not N.validId(args.requestId) then return end
    local function reply(ok,reason,missing)
        sendServerCommand(player,N.module,"vhsPlaybackResult",{requestId=args.requestId,success=ok,reason=reason,missingIds=missing})
    end
    if not instanceof(object,"IsoTelevision") or not CamRecorderVHSSlot.near(object,player,3) then reply(false,"display_range");return end
    local op=args.operation
    local tape=CamRecorderVHSSlot.memory(object)
    if op~="disconnect" and (not tape or tape.id~=args.memoryId or PZVideoRCASocket.get(object)) then reply(false,"memory_missing");return end
    if not powered(object) then reply(false,"display_power");return end
    if not CamRecorderTVInput.allows(object,"vhs") then reply(false,"display_occupied");return end
    if op~="connect" and op~="disconnect" and op~="play" and op~="pause" and op~="stop" and op~="seek" then reply(false,"invalid_action");return end
    local e=screen(state,object)
    if args.revision~=(e.revision or 0) then
        sendServerCommand(player,N.module,"screenState",packet(state,e,1));reply(false,"state_changed");return
    end
    e.vhsShared=true
    if op=="disconnect" then
        object:getModData().pzVideoVHSConnected=false;e.slots[1]=nil
        broadcast(state,object,e,1);reply(true);return
    end
    if op~="connect" and not CamRecorderVHSSlot.connected(object) then reply(false,"input_disconnected");return end
    local old=e.slots[1]
    if old and (not old.tvMedia or old.socketId or old.memoryId~=tape.id) then old=nil end
    if op=="stop" then
        if old then old=N.copy(old);old.position=0;old.playing=false;old.stopped=true;old.epoch=getTimestampMs();old.serial=getRandomUUID();e.slots[1]=old
        else e.slots[1]=nil end
        broadcast(state,object,e,1);reply(true);return
    end
    local p=old and N.copy(old)
    if not p then
        if op~="play" and op~="connect" then reply(false,"not_playing");return end
        local records,seen,missing={},{},{}
        local function add(id)
            if seen[id] then return true end
            if not N.validId(id) then return false end
            local r=state.recordings[id]
            if r and r.memoryId~=tape.id then return false end
            local memory=state.memories[tape.id]
            if memory and memory.removed and memory.removed[id] then return true end
            seen[id]=true
            if not r or not r.complete then missing[#missing+1]=id else records[#records+1]=r end
            return #records+#missing<=64
        end
        if type(args.ids)~="string" or #args.ids>4096 then reply(false,"invalid_recordings");return end
        for id in args.ids:gmatch("[^,]+") do if not add(id) then reply(false,"invalid_recordings");return end end
        for id,r in pairs(state.recordings) do if r.memoryId==tape.id and r.complete and not add(id) then reply(false,"invalid_recordings");return end end
        if #missing>0 then
            for user,r in pairs(uploadRequests) do if r.expires<getTimestampMs() then uploadRequests[user]=nil end end
            local wanted={};for _,id in ipairs(missing) do wanted[id]=true end
            uploadRequests[player:getUsername()]={ids=wanted,memory=tape,object=object,expires=getTimestampMs()+15000}
            reply(false,"not_uploaded",table.concat(missing,","));return
        end
        if #records==0 then
            if op=="connect" then object:getModData().pzVideoVHSConnected=true;e.slots[1]=nil;broadcast(state,object,e,1);reply(true)
            else reply(false,"empty_tape") end
            return
        end
        table.sort(records,function(a,b)
            local ak=a.tapeOrder or string.format("session-%013d",a.created or 0)
            local bk=b.tapeOrder or string.format("session-%013d",b.created or 0)
            if ak==bk then return a.id<b.id end;return ak<bk
        end)
        local ids,duration={},0
        for _,r in ipairs(records) do ids[#ids+1]=r.id;duration=duration+r.seconds end
        p={ids=table.concat(ids,","),memoryId=tape.id,capacity=tape.capacity,duration=duration,position=0,playing=false,cameraId="tv-vhs-tape",tvMedia=true}
    end
    local now=getTimestampMs();local position=math.min(p.duration,p.position+(p.playing and math.max(0,now-(p.epoch or now))/1000 or 0))
    local playing=p.playing and position<p.duration
    if op=="connect" then object:getModData().pzVideoVHSConnected=true;position=0;playing=false
    elseif op=="play" then if position>=p.duration then position=0 end;playing=true
    elseif op=="pause" then playing=false
    elseif op=="seek" then local delta=N.number(args.delta,-10,10);if not delta then reply(false,"invalid_seek");return end;position=math.max(0,math.min(p.duration,position+delta)) end
    p.position=position;p.playing=playing;p.stopped=false;p.epoch=now;p.serial=getRandomUUID();e.slots[1]=p
    broadcast(state,object,e,1);reply(true)
end
function S.command(state,player,args)
    local function reject(reason,cameraId)
        if args.action=="observe" then return end
        print("[CamRecorder screen server] rejected="..reason.." slot="..tostring(args.slot).." sprite="..tostring(args.sprite))
        sendServerCommand(player,N.module,"screenError",{cameraId=cameraId or args.cameraId or "",reason=reason})
    end
    local object=target(args);local count,sprite=kind(object)
    if not count then reject("display_missing");return end
    if args.action=="vhsPlayback" then vhsControl(state,player,object,args);return end
    if not near(player,object,args.action=="observe" and 40 or 4) then reject("display_range");return end
    if args.action=="observe" then local e=screen(state,object);for slot=1,count do sendServerCommand(player,N.module,"screenState",packet(state,e,slot)) end;return end
    if not powered(object) then reject("display_power");return end
    if args.action=="tvChannel" or args.action=="tvOff" then
        if not instanceof(object,"IsoTelevision") then return end
        local md=object:getModData().movableData;local device=object:getDeviceData()
        if args.action=="tvChannel" and not CamRecorderTVInput.allows(object,"circuit") then reject("display_occupied");return end
        local id=args.action=="tvOff" and object:getModData().pzVideoTV and object:getModData().pzVideoTV.cameraId or args.cameraId
        if not N.validId(id) or not CamRecorderAccessServer.can(state,player,id,"view") then return end
        if args.action=="tvChannel" and not CamRecorderAccessServer.link(state,player,object,id,args.pin) then return end
        object:getModData().pzVideoTV=args.action=="tvChannel" and {cameraId=id,enabled=true} or nil;object:transmitModData();return
    end
    local tvMemory,tvCamera
    if args.action=="tvPlayback" then
        if not instanceof(object,"IsoTelevision") then return end
        if not CamRecorderTVInput.allows(object,type(args.camera)=="table" and "rca" or "vhs") then reject("display_occupied");return end
        local plug=PZVideoRCASocket.get(object)
        if type(args.camera)=="table" then
            if not PZVideoRCASocket.owned(plug,player) or plug.id~=args.socketId then reject("rca_missing");return end
            tvCamera=CamRecorderMemoryServer.resolveCamera(player,args.camera)
            local d=tvCamera and tvCamera:getModData().pzVideoCamera
            local kind=tvCamera and tvCamera:getFullType()
            if not d or d.id~=args.camera.cameraId or (kind~="CamRecorder.VideoCameraPrototype" and kind~="CamRecorder.VideoCameraNormal") or not d.powered then reject("camera_missing");return end
            tvMemory=d.memory;args.cameraId=d.id
        else
            -- Legacy clients must not overwrite a clock already controlled jointly.
            if not CamRecorderVHSSlot.connected(object) then reject("vhs_disconnected");return end
            local eid=object:getModData().pzVideoDisplayId;local existing=eid and state.screens and state.screens[eid]
            if existing and (existing.revision or 0)>0 and existing.vhsShared then reject("shared_vhs_controls");return end
            if plug then reject("display_occupied");return end
            tvMemory=CamRecorderVHSSlot.memory(object)
            args.cameraId="tv-vhs-tape"
        end
        if not tvMemory then reject("memory_missing");return end
        args.action=args.ids=="" and "live" or "playback"
    end
    local slot=N.integer(args.slot,1,count);if not slot then return end
    local md=object:getModData();local cameraId=tvMemory and args.cameraId or md.pzVideoTerminal and md.pzVideoTerminal.assignments and md.pzVideoTerminal.assignments[slot] or md.pzVideoTV and md.pzVideoTV.cameraId
    if not N.validId(cameraId) or not CamRecorderAccessServer.can(state,player,cameraId,"view") then reject("camera_access",cameraId);return end
    state.screens=state.screens or {}
    local id=md.pzVideoDisplayId;if not N.validId(id) then id=getRandomUUID() end
    local sq=object:getSquare();local e=state.screens[id] or {id=id,slots={}}
    if args.action=="live" then e.slots[slot]=nil
    elseif args.action=="playback" then
        if type(args.ids)~="string" or #args.ids<1 or #args.ids>4096 or args.ids:find(",,") or args.ids:sub(1,1)=="," or args.ids:sub(-1)=="," then return end
        local count,seen,duration,capacity,memory=0,{},0,0,nil
        local camera=CamRecorderAccessServer.find(state,cameraId);local data=tvMemory and {memory=tvMemory} or camera and camera:getModData().pzVideoCamera
        if not data or not data.memory then reject("memory_missing",cameraId);return end
        local missing={}
        for rid in args.ids:gmatch("[^,]+") do
            local r=state.recordings[rid];count=count+1
            if count>64 or seen[rid] or not N.validId(rid) then reject("invalid_recordings",cameraId);return end
            seen[rid]=true
            if r and (r.memoryId~=data.memory.id or not CamRecorderAccessServer.readMemory(state,player,r.memoryId,r.cameraId)) then reject("memory_access",cameraId);return end
            if not r or not r.complete then missing[#missing+1]=rid
            else memory=r.memoryId;capacity=r.capacity;duration=duration+r.seconds end
        end
        if #missing>0 then
            -- Only the physically validated TV source may offer its missing local units.
            if tvMemory then
                for user,request in pairs(uploadRequests) do if request.expires<getTimestampMs() then uploadRequests[user]=nil end end
                local wanted={};for _,rid in ipairs(missing) do wanted[rid]=true end
                uploadRequests[player:getUsername()]={ids=wanted,memory=tvMemory,object=object,camera=tvCamera,socketId=args.socketId,expires=getTimestampMs()+15000}
            end
            sendServerCommand(player,N.module,"screenError",{cameraId=cameraId,reason="not_uploaded",missingIds=tvMemory and table.concat(missing,",") or nil})
            return
        end
        local pos=N.number(args.position or 0,0,86400);if count==0 or not pos then return end
        e.slots[slot]={ids=args.ids,memoryId=memory,capacity=capacity,position=math.min(pos,duration),duration=duration,playing=args.playing==true,epoch=getTimestampMs(),serial=getRandomUUID(),cameraId=cameraId,tvMedia=tvMemory~=nil,socketId=tvMemory and args.socketId or nil}
    else return end
    e.x=sq:getX();e.y=sq:getY();e.z=sq:getZ();e.index=object:getObjectIndex();e.sprite=sprite
    state.screens[id]=e;md.pzVideoDisplayId=id;broadcast(state,object,e,slot)
    print("[CamRecorder screen server] accepted display="..id.." slot="..slot.." action="..tostring(args.action))
end
function S.clear(state,object,slot)
    local e=screen(state,object);e.slots[slot]=nil;e.vhsShared=true;broadcast(state,object,e,slot)
end
function S.snapshot(state,player)
    for _,e in pairs(state.screens or {}) do local object=target(e);if object and near(player,object,40) then for slot in pairs(e.slots) do sendServerCommand(player,N.module,"screenState",packet(state,e,slot)) end end end
end
function S.tvMediaValid(object,p)
    if not p or not p.tvMedia then return true end
    if p.socketId then local plug=PZVideoRCASocket.get(object);return plug and plug.id==p.socketId end
    local tape=CamRecorderVHSSlot.memory(object);return CamRecorderVHSSlot.connected(object) and tape and tape.id==p.memoryId
end
function S.canDownload(state,player,record,args)
    if not N.validId(args.screenId) then return false end
    local e=state.screens and state.screens[args.screenId];local object=e and target(e)
    if not object or not powered(object) or not near(player,object,40) or object:getModData().pzVideoDisplayId~=args.screenId then return false end
    for _,p in pairs(e.slots) do if S.tvMediaValid(object,p) then for id in p.ids:gmatch("[^,]+") do if id==record.id then return true end end end end
    return false
end

-- Short-lived read/upload permission; it never grants a recording lease.
function S.uploadMemory(player,id,memoryId)
 local r=uploadRequests[player:getUsername()]
 if not r or r.expires<getTimestampMs() or not r.ids[id] or r.memory.id~=memoryId or not near(player,r.object,4) or not powered(r.object) then return nil end
 if r.camera then
  local plug=PZVideoRCASocket.get(r.object);local d=r.camera:getModData().pzVideoCamera
  if not PZVideoRCASocket.owned(plug,player) or plug.id~=r.socketId or not d or not d.memory or d.memory.id~=memoryId then return nil end
 else
  local m=CamRecorderVHSSlot.memory(r.object);if not m or m.id~=memoryId or PZVideoRCASocket.get(r.object) then return nil end
 end
 return r.memory
end
