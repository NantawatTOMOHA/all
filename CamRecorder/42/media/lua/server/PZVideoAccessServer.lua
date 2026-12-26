require "PZVideoNetwork"
require "PZVideoConsole"
require "PZVideoAccessPolicy"
require "PZVideoSHA256"
CamRecorderAccessServer={}
local A=CamRecorderAccessServer
local N,P=CamRecorderNet,CamRecorderAccessPolicy
local attempts={}
local spriteName="media/textures/Item_CamRecorder_SecurityCamera.png"
local function tables(s)
    s.security=s.security or {};s.circuits=s.circuits or {};s.defaultCircuits=s.defaultCircuits or {};s.attachedMemories=s.attachedMemories or {}
end
local function sprite(object)
    local name=object and object.getSpriteName and object:getSpriteName()
    if name==spriteName then return name end
    local image=object and object.getSprite and object:getSprite();return image and image:getName() or ""
end
function A.protected(object)
    if not object then return false end
    if object.getFullType and object:getFullType()=="CamRecorder.SecurityCamera" then return true end
    local md=object.getModData and object:getModData();local mount=md and md.pzVideoMount
    return sprite(object)==spriteName and (not mount or mount.body==nil or mount.body=="security")
end
local function entry(s,id) tables(s);return s.security[id] end
local function circuit(s,id) local e=entry(s,id);return e and s.circuits[e.circuit] end
local function ownerCircuit(s,owner)
    tables(s);local id=s.defaultCircuits[owner]
    if not id or not s.circuits[id] then id=getRandomUUID();s.defaultCircuits[owner]=id;s.circuits[id]={id=id,owner=owner,members={},faction=false,factionRole="view",public=false} end
    return s.circuits[id]
end
function A.find(s,id,args)
    local e=entry(s,id);local x=e and e.x or N.integer(args and (args.sx or args.x),-1000000,1000000)
    local y=e and e.y or N.integer(args and (args.sy or args.y),-1000000,1000000)
    local z=e and e.z or N.integer(args and (args.sz or args.z),-32,32)
    if not x or not y or not z then return nil end
    local sq=getCell():getGridSquare(x,y,z);local objects=sq and sq:getObjects();if not objects then return nil end
    for i=0,objects:size()-1 do local object=objects:get(i);local d=object:getModData().pzVideoCamera;if d and d.id==id and A.protected(object) then return object end end
end
function A.discover(s,object)
    if not A.protected(object) then return nil end
    local md=object:getModData();local d=md.pzVideoCamera;if not d or not N.validId(d.id) then return nil end
    tables(s);local e=s.security[d.id]
    if not e then
        local sq=object.getSquare and object:getSquare()
        e={id=d.id,owner="",circuit="",x=sq and sq:getX(),y=sq and sq:getY(),z=sq and sq:getZ()};s.security[d.id]=e
    end
    if d.memory then s.attachedMemories[d.memory.id]=d.id;e.memoryId=d.memory.id end
    return e
end
function A.install(s,object,owner,transfer)
    tables(s);local md=object:getModData();local d=md.pzVideoCamera;local sq=object:getSquare();local previous=s.security[d.id]
    if previous and previous.owner~="" and not transfer then owner=previous.owner end
    local c=previous and previous.owner~="" and not transfer and s.circuits[previous.circuit] or ownerCircuit(s,owner)
    local e={id=d.id,owner=owner,circuit=c.id,x=sq:getX(),y=sq:getY(),z=sq:getZ(),memoryId=d.memory and d.memory.id}
    s.security[d.id]=e;md.pzVideoAccess={version=1,owner=owner,circuit=c.id}
    if d.memory then s.attachedMemories[d.memory.id]=d.id end
    return e
end
function A.rank(s,player,id) return P.rank(player,circuit(s,id)) end
function A.can(s,player,id,role)
    if not entry(s,id) then return true end
    return A.rank(s,player,id)>=(P[role] or 1)
end
function A.allow(s,player,object,role)
    if not A.protected(object) then return true end
    local d=object:getModData().pzVideoCamera
    if object.getFullType and object:getFullType()=="CamRecorder.SecurityCamera" and not entry(s,d and d.id) and player:getInventory():contains(object,true) then return true end
    local e=A.discover(s,object);return e and A.can(s,player,e.id,role) or false
end
function A.near(player,object,range)
    local sq=object and object:getSquare();if not sq or not player then return false end
    local m=object:getModData().pzVideoMount or {};local x,y=sq:getX()+(m.x or .5),sq:getY()+(m.y or .5)
    return math.abs(player:getZ()-sq:getZ())<1 and (player:getX()-x)^2+(player:getY()-y)^2<=range*range
end
function A.status(s,player,id)
    local e=entry(s,id);if not e then return {cameraId=id,protected=false,view=true,control=true,admin=true} end
    local c=circuit(s,id);local rank=A.rank(s,player,id)
    local packet={cameraId=id,protected=true,owner=e.owner,circuit=e.circuit,view=rank>=1,control=rank>=2,admin=rank>=3,ownerAccess=rank>=4,
        unclaimed=e.owner=="",serverAdmin=P.isAdmin(player),pinEnabled=c and c.pinHash~=nil or false,faction=c and c.faction or false,factionRole=c and c.factionRole or "view",public=c and c.public or false}
    local lease=e.memoryId and s.leases and s.leases[e.memoryId]
    packet.recordingActive=rank>=1 and lease~=nil and (lease.expires or 0)>getGameTime():getWorldAgeHours()*3600
    if rank>=4 and c then packet.members={};for user,role in pairs(c.members) do packet.members[user]=role end end
    return packet
end
function A.send(s,player,id) sendServerCommand(player,N.module,"accessState",A.status(s,player,id)) end
function A.changed(s,id)
    local e=entry(s,id);sendServerCommand(N.module,"accessChanged",{cameraId=id,circuit=e and e.circuit or ""})
end
function A.memoryChanged(s,object,oldId)
    if not A.protected(object) then return end
    local e=A.discover(s,object);if not e then return end
    if oldId then s.attachedMemories[oldId]=nil end
    local d=object:getModData().pzVideoCamera;e.memoryId=d.memory and d.memory.id or nil
    if e.memoryId then s.attachedMemories[e.memoryId]=e.id end
end
local function heldMemory(player,id)
    local inv=player and player:getInventory();if not inv or not inv.getAllTypeRecurse then return false end
    for _,kind in ipairs({"CamRecorder.VideoMemoryPrototype","CamRecorder.VideoMemory32","CamRecorder.VideoMemory64","CamRecorder.BlankVHS","CamRecorder.VideoCameraVHSPreview","CamRecorder.VideoCameraVHSCPreview","CamRecorder.VideoCameraPrototype","CamRecorder.VideoCameraNormal"}) do
        local found=inv:getAllTypeRecurse(kind)
        for i=0,found:size()-1 do local md=found:get(i):getModData();if md.pzVideoMemory and md.pzVideoMemory.id==id or md.pzVideoCamera and md.pzVideoCamera.memory and md.pzVideoCamera.memory.id==id then return true end end
    end
    return false
end
local consoleReaders={}
function A.consoleReader(player,computer,id)
    if computer and CamRecorderConsole.canRead(computer,player,CamRecorderConsole.displayRange())
        and CamRecorderConsole.memory(computer).id==id then
        consoleReaders[player:getUsername()]=computer
    end
end
function A.canReadErased(s,player,id)
    if heldMemory(player,id) then return true end
    local pc=consoleReaders[player:getUsername()]
    if pc and CamRecorderConsole and CamRecorderConsole.canRead(pc,player,CamRecorderConsole.displayRange())
        and CamRecorderConsole.memory(pc).id==id then return true end
    if CamRecorderVHSSlot and getCell then
        local x,y,z=math.floor(player:getX()),math.floor(player:getY()),math.floor(player:getZ())
        for dx=-3,3 do for dy=-3,3 do
            local sq=getCell():getGridSquare(x+dx,y+dy,z);local objects=sq and sq:getObjects()
            if objects then for i=0,objects:size()-1 do
                local tv=objects:get(i);local tape=CamRecorderVHSSlot.memory(tv)
                if tape and tape.id==id and CamRecorderVHSSlot.near(tv,player,3) then return true end
            end end
        end end
    end
    local attached=s.attachedMemories and s.attachedMemories[id]
    return attached and A.can(s,player,attached,"view") or false
end
function A.readMemory(s,player,id,cameraId)
    tables(s);local attached=s.attachedMemories[id]
    if attached then return A.can(s,player,attached,"view") end
    -- Portable recordings retain their existing behavior; detached security media needs possession.
    if not s.security[cameraId] then return true end
    if A.canReadErased(s,player,id) then return true end
    local x,y,z=math.floor(player:getX()),math.floor(player:getY()),math.floor(player:getZ())
    for dx=-2,2 do for dy=-2,2 do
        local sq=getCell():getGridSquare(x+dx,y+dy,z);local objects=sq and sq:getWorldObjects()
        if objects then for i=0,objects:size()-1 do local world=objects:get(i);local item=world:getItem();local md=item and item:getModData();local d=md and md.pzVideoCamera
            if d and d.memory and d.memory.id==id and item:getFullType()~="CamRecorder.SecurityCamera" then return true end
        end end
    end end
    return false
end
local function pinAllowed(player,c,pin)
    if not c.pinHash then return true end
    local key=player:getUsername().."|"..c.id;local now=getTimestampMs()/1000;local limit=attempts[key]
    if not limit or now-limit.since>=60 then limit={since=now,count=0};attempts[key]=limit end
    if limit.count>=5 then return false end
    limit.count=limit.count+1
    if type(pin)~="string" or #pin>12 then return false end
    local correct=CamRecorderSHA256.equal(CamRecorderSHA256.hash(c.pinSalt..":"..pin),c.pinHash)
    if correct then limit.count=0 end
    return correct
end
function A.link(s,player,object,cameraId,pin)
    if not A.can(s,player,cameraId,"view") then return false,"denied" end
    local c=circuit(s,cameraId);if not c then return true end
    local md=object:getModData();local linked=md.pzVideoCircuit
    if linked and (linked.id==c.id or linked.ids and linked.ids[c.id]) then return true end
    if linked and s.circuits[linked.id] and P.rank(player,s.circuits[linked.id])<1 then return false,"device_owned" end
    if A.rank(s,player,cameraId)<3 and not pinAllowed(player,c,pin) then return false,"pin" end
    local ids=linked and linked.ids or {};if linked and linked.id then ids[linked.id]=true end;ids[c.id]=true;md.pzVideoCircuit={version=2,id=linked and linked.id or c.id,ids=ids};object:transmitModData();return true
end
function A.setRecording(s,player,object,enabled)
    if type(enabled)~="boolean" or not A.allow(s,player,object,"control") then return false,"denied" end
    local d=object:getModData().pzVideoCamera;local sq=object:getSquare()
    if enabled and (not d.memory or not (sq:haveElectricity() or sq:hasGridPower())) then return false,"unavailable" end
    if enabled and (d.recordingEnabled~=true or not d.recordingSession) then d.recordingSession=getRandomUUID() end
    d.recordingEnabled=enabled;object:transmitModData()
    if not enabled and d.memory then
        local lease=s.leases and s.leases[d.memory.id]
        if lease and lease.cameraId==d.id then
            s.detachedUploads=s.detachedUploads or {}
            s.detachedUploads[d.id.."|"..d.memory.id.."|"..lease.owner]={owner=lease.owner,cameraId=d.id,expires=getTimestampMs()/1000+300}
            s.leases[d.memory.id]=nil
        end
    end
    sendServerCommand(N.module,"securityRecording",{cameraId=d.id,enabled=enabled,recordingSession=d.recordingSession})
    return true
end
local function edit(s,player,object,args)
    local d=object:getModData().pzVideoCamera;local mount=object:getModData().pzVideoMount
    local physical=args.kind=="mount" or args.kind=="name"
    if not A.allow(s,player,object,physical and "admin" or "control") or not A.near(player,object,3) then return false,"denied" end
    if args.kind=="record" then return A.setRecording(s,player,object,args.enabled)
    elseif args.kind=="aim" then
        local yaw,pitch,fov=N.number(args.yaw,-180,180),N.number(args.pitch,-90,90),N.integer(args.fov,20,75)
        if not yaw or not pitch or (not fov or fov<20 or fov>75) then return false,"invalid" end
        d.yaw=yaw;d.pitch=pitch;d.fov=fov
    elseif args.kind=="name" then
        if type(args.name)~="string" or #args.name>96 or args.name:find("[%c]") then return false,"invalid" end
        d.name=args.name:sub(1,24)
    elseif args.kind=="mount" then
        if not mount then return false,"invalid" end
        local lease=d.memory and s.leases[d.memory.id]
        if lease and (lease.expires or 0)>getGameTime():getWorldAgeHours()*3600 then return false,"recording" end
        if args.axis=="up" or args.axis=="down" then
            local limit=mount.kind=="post" and N.postHeightMax or mount.kind=="wall" and 1 or 1.25
            local step=args.axis=="up" and .05 or -.05
            mount.height=math.max(.1,math.min(limit,math.floor(((mount.height or .9)+step)*20+.5)/20))
        elseif args.axis=="depth" then
            local delta=N.number(args.delta,-.02,.02);if delta~=.02 and delta~=-.02 then return false,"invalid" end
            local limit=mount.kind=="wall" and .12 or .35;local before=mount.depth or 0;local after=math.max(-limit,math.min(limit,before+delta));local rad=math.rad(mount.yaw or 0)
            mount.x=mount.x-math.sin(rad)*(after-before);mount.y=mount.y+math.cos(rad)*(after-before);mount.depth=after
        elseif args.axis=="face" then
            local yaw=N.number(args.yaw,-180,180);if mount.kind~="post" or (yaw~=0 and yaw~=90 and yaw~=-90 and yaw~=180) then return false,"invalid" end
            mount.yaw=yaw;mount.x=.5-math.sin(math.rad(yaw))*.07;mount.y=.5+math.cos(math.rad(yaw))*.07;d.yaw=0;d.pitch=0
        elseif args.axis=="left" or args.axis=="right" then
            if mount.kind=="post" then local yaw=((mount.yaw or 0)+(args.axis=="left" and -15 or 15)+180)%360-180;mount.yaw=yaw;mount.x=.5-math.sin(math.rad(yaw))*.07;mount.y=.5+math.cos(math.rad(yaw))*.07
            else local sign=args.axis=="left" and .05 or -.05;local rad=math.rad(mount.yaw or 0)
                if mount.edge=="W" then mount.y=math.max(.12,math.min(.88,mount.y+math.sin(rad)*sign)) else mount.x=math.max(.12,math.min(.88,mount.x+math.cos(rad)*sign)) end
            end
        else return false,"invalid" end
    else return false,"invalid" end
    local device=s.devices[d.id];if device then device.yaw=d.yaw;device.pitch=d.pitch;device.fov=d.fov end
    object:transmitModData();sendServerCommand(N.module,"securityPose",{cameraId=d.id,yaw=d.yaw,pitch=d.pitch,fov=d.fov,name=d.name,mount=mount})
    return true
end
function A.command(s,player,args)
    tables(s);local id=args.cameraId
    if not N.validId(id) then return end
    local object=A.find(s,id,args)
    if object then A.discover(s,object) end
    local function result(ok,reason) A.send(s,player,id);sendServerCommand(player,N.module,"accessResult",{cameraId=id,requestId=args.requestId,success=ok,reason=reason or "",action=args.action}) end
    if args.action=="status" then A.send(s,player,id);return end
    if not object then result(false,"unavailable");return end
    local e=entry(s,id)
    if args.action=="link" then
        local x,y,z=N.integer(args.dx,-1000000,1000000),N.integer(args.dy,-1000000,1000000),N.integer(args.dz,-32,32)
        if not x or not y or not z then result(false,"invalid");return end
        local sq=getCell():getGridSquare(x,y,z);local list=sq and sq:getObjects();local target
        if list then for i=0,list:size()-1 do local v=list:get(i);local sp=sprite(v);if i==args.deviceIndex and sp==args.deviceSprite then target=v end end end
        if not target and list then local candidate;for i=0,list:size()-1 do local v=list:get(i);if sprite(v)==args.deviceSprite then if candidate then candidate=nil;break end;candidate=v end end;target=candidate end
        if not target or (args.pcX~=nil and not CamRecorderConsole.resolve(player,target,args,true))
            or (args.pcX==nil and not A.near(player,target,4)) then result(false,"range");return end
        local sp=sprite(target)
        if not sp:match("^security_01_[0-5]$") and not (instanceof and instanceof(target,"IsoTelevision"))
            and not (CamRecorderConsole and CamRecorderConsole.canUse(target,player)) then result(false,"device");return end
        local cs=object:getSquare();if (cs:getX()-x)^2+(cs:getY()-y)^2>1600 then result(false,"range");return end
        local ok,reason=A.link(s,player,target,id,args.pin);result(ok,reason);return
    end
    if not A.near(player,object,3) then result(false,"range");return end
    if args.action=="claim" then
        if not P.isAdmin(player) or e.owner~="" then result(false,"denied");return end
        A.install(s,object,player:getUsername());object:transmitModData();A.changed(s,id);result(true);return
    end
    if args.action=="edit" then local ok,why=edit(s,player,object,args);result(ok,why);return end
    if A.rank(s,player,id)<4 then result(false,"denied");return end
    local c=circuit(s,id);if not c then result(false,"unclaimed");return end
    if args.action=="invite" then
        if not P.username(args.user) or not P.role(args.role) or args.user==c.owner then result(false,"invalid");return end
        local count=0;for _ in pairs(c.members) do count=count+1 end;if count>=64 and not c.members[args.user] then result(false,"limit");return end
        c.members[args.user]=args.role
    elseif args.action=="revoke" then if not P.username(args.user) or args.user==c.owner then result(false,"invalid");return end;c.members[args.user]=nil
    elseif args.action=="faction" then c.faction=args.enabled==true;c.factionRole=P.role(args.role) and args.role or "view"
    elseif args.action=="public" then
        if args.enabled and not (SandboxVars and SandboxVars.CamRecorder and SandboxVars.CamRecorder.AllowPublic==true) then result(false,"sandbox");return end
        c.public=args.enabled==true
    elseif args.action=="pin" then
        if args.pin=="" then c.pinHash=nil;c.pinSalt=nil
        elseif type(args.pin)=="string" and #args.pin>=6 and #args.pin<=12 and args.pin:match("^%d+$") then c.pinSalt=getRandomUUID();c.pinHash=CamRecorderSHA256.hash(c.pinSalt..":"..args.pin)
        else result(false,"pin_format");return end
    elseif args.action=="transfer" then
        if A.rank(s,player,id)<4 or not P.username(args.user) then result(false,"denied");return end
        A.install(s,object,args.user,true);object:transmitModData()
    else result(false,"invalid");return end
    A.changed(s,id);result(true)
end
