require "PZVideoNetwork"
require "PZVideoConsole"
require "CamRecorderEscape"
require "PZVideoAccessPolicy"
require "PZVideoLocale"
CamRecorderAccess={cache={},requests={},pending={},captures={}}
local A=CamRecorderAccess
local function security(camera) return camera and camera.getFullType and camera:getFullType()=="CamRecorder.SecurityCamera" end
local function id(camera) local d=camera and camera:getModData().pzVideoCamera;return d and d.id end
function A.request(camera,playerNum)
    local key=type(camera)=="string" and camera or id(camera)
    local player=getSpecificPlayer(playerNum or 0)
    if not key or not player or not isClient() then return end
    local stamp=getTimestampMs();if A.cache[key] and stamp-(A.cache[key].received or 0)<15000 then return end
    if A.requests[key] and stamp-A.requests[key]<1500 then return end
    A.requests[key]=stamp
    local sq
    if type(camera)~="string" and camera.pzObject then sq=camera.pzObject:getSquare() end
    sendClientCommand(player,"CamRecorder","access",{action="status",cameraId=key,sx=sq and sq:getX(),sy=sq and sq:getY(),sz=sq and sq:getZ()})
end
function A.status(camera,playerNum)
    local key=id(camera);if not security(camera) then return {view=true,control=true,admin=true,ownerAccess=true} end
    if not isClient() then
        local md=camera:getModData();local saved=md.pzVideoAccess or {};local player=getSpecificPlayer(playerNum or 0)
        return {cameraId=key,owner=saved.owner or (player.getUsername and player:getUsername() or "singleplayer"),circuit=saved.circuit or "singleplayer",view=true,control=true,admin=true,ownerAccess=true,serverAdmin=true,members=saved.members or {},faction=saved.faction,public=saved.public,pinEnabled=false}
    end
    A.request(camera,playerNum);return A.cache[key]
end
function A.can(camera,role,playerNum)
    if not security(camera) then return true end
    local player=getSpecificPlayer(playerNum or 0)
    if not camera.pzObject and player and player:getInventory():contains(camera,true) and not camera:getModData().pzVideoAccess then return true end
    local info=A.status(camera,playerNum);return info and info[role]==true or false
end
function A.recording(camera)
    local key=id(camera);local d=camera and camera:getModData().pzVideoCamera
    if not key or not d or d.recordingEnabled~=true then return false end
    if FixedProbe and FixedProbe.recordingActive and FixedProbe.recordingActive(key) then return true end
    if A.captures[key]~=nil then return A.captures[key] end
    return A.cache[key] and A.cache[key].recordingActive==true or false
end
function A.send(camera,action,values,playerNum,callback)
    local player=getSpecificPlayer(playerNum or 0);local key=id(camera);if not player or not key then return false end
    if not isClient() then
        local md=camera:getModData();md.pzVideoAccess=md.pzVideoAccess or {owner=player.getUsername and player:getUsername() or "singleplayer",circuit="singleplayer",members={}}
        local data=md.pzVideoAccess;data.members=data.members or {};values=values or {}
        if action=="invite" then data.members[values.user]=values.role elseif action=="revoke" then data.members[values.user]=nil
        elseif action=="faction" then data.faction=values.enabled elseif action=="public" then data.public=values.enabled
        elseif action=="transfer" then data.owner=values.user end
        if callback then callback(true) end;return true
    end
    local sq=camera.pzObject and camera.pzObject:getSquare();local args=values or {}
    args.cameraId=key;args.action=action;args.requestId=getRandomUUID();args.sx=sq and sq:getX();args.sy=sq and sq:getY();args.sz=sq and sq:getZ()
    A.pending[args.requestId]={camera=camera,callback=callback}
    sendClientCommand(player,"CamRecorder","access",args);return true
end
function A.edit(camera,kind,values,playerNum)
    if not A.can(camera,(kind=="aim" or kind=="record") and "control" or "admin",playerNum) then return false end
    values=values or {};values.kind=kind;return A.send(camera,"edit",values,playerNum)
end
function A.linked(object,circuit) local d=object and object:getModData().pzVideoCircuit;return d and (d.id==circuit or d.ids and d.ids[circuit]) or false end
function A.ensureLink(object,camera,playerNum,callback,computer)
    if not object or not camera or not object.getModData then return false end
    if not A.can(camera,"view",playerNum) then return false end
    local info=A.status(camera,playerNum);local linked=object:getModData().pzVideoCircuit
    if info and A.linked(object,info.circuit) then return true end
    if not isClient() then local ids=linked and linked.ids or {};if linked and linked.id then ids[linked.id]=true end;ids[info.circuit]=true;object:getModData().pzVideoCircuit={version=2,id=linked and linked.id or info.circuit,ids=ids};return true end
    local function submit(pin)
        local sq=object:getSquare();if not sq then return end
        local args={dx=sq:getX(),dy=sq:getY(),dz=sq:getZ(),deviceIndex=object:getObjectIndex(),deviceSprite=object:getSprite():getName(),pin=pin}
        if computer then CamRecorderConsole.packet(args,computer) end
        A.send(camera,"link",args,playerNum,function(ok)
            if ok then local current=A.cache[id(camera)];local d=object:getModData().pzVideoCircuit or {};d.ids=d.ids or {};if d.id then d.ids[d.id]=true end;if current then d.ids[current.circuit]=true;d.id=d.id or current.circuit end;d.version=2;object:getModData().pzVideoCircuit=d;if callback then callback() end end
        end)
    end
    if info.pinEnabled and not info.admin then
        require "ISUI/ISTextBox"
        local box=ISTextBox:new(0,0,320,160,CamRecorderText("AccessEnterPIN"),"",nil,function(_,button) if button.internal=="OK" then submit(button.parent.entry:getText()) end end)
        box:initialise();CamRecorderEscape.attach(box,CamRecorderEscape.cancelDialog);box:addToUIManager()
        if box.entry.setMasked then box.entry:setMasked(true) end
    else submit(nil) end
    return false
end
function A.open(camera,playerNum) require "CamRecorderAccessUI";CamRecorderAccessUI.open(camera,playerNum or 0) end
Events.OnServerCommand.Add(function(module,command,args)
    if module~="CamRecorder" or type(args)~="table" then return end
    if command=="accessState" then
        args.received=getTimestampMs();A.cache[args.cameraId]=args
        local camera=PZVideoFixtures and PZVideoFixtures.loaded[args.cameraId]
        if camera then camera:getModData().pzVideoAccess={version=1,owner=args.owner,circuit=args.circuit} end
    elseif command=="accessChanged" then
        for key,value in pairs(A.cache) do if key==args.cameraId or value.circuit==args.circuit then A.cache[key]=nil;A.requests[key]=nil end end
    elseif command=="accessResult" then
        local wait=A.pending[args.requestId];A.pending[args.requestId]=nil
        if wait and wait.callback then wait.callback(args.success==true,args.reason) end
        if not args.success then print("[CamRecorder access] "..tostring(args.reason)) end
    elseif command=="securityCapture" then
        A.captures[args.cameraId]=args.active==true
    elseif command=="securityRecording" then
        if args.enabled~=true then A.captures[args.cameraId]=false end
        local camera=PZVideoFixtures and PZVideoFixtures.loaded[args.cameraId]
        if camera then local d=camera:getModData().pzVideoCamera;d.recordingEnabled=args.enabled==true;d.recordingSession=args.recordingSession;PZVideoDevices.maintainWatch() end
    elseif command=="securityPose" then
        local camera=PZVideoFixtures and PZVideoFixtures.loaded[args.cameraId]
        if camera then
            local md=camera:getModData();local d=md.pzVideoCamera
            d.yaw=args.yaw;d.pitch=args.pitch;d.fov=args.fov;d.name=args.name
            if args.mount then md.pzVideoMount=args.mount end
            camera.pzObject:invalidateRenderChunkLevel(256)
            if FixedProbe.deviceId()==d.id then
                local live=FixedProbe.livePreviewEnabled();PZVideoDevices.selectForDevice(camera,0)
                if live then FixedProbe.startLivePreview(PZVideoPlaybackUI.frameRate()) end
            end
        end
    end
end)
Events.OnGameStart.Add(function() A.cache={};A.requests={};A.pending={};A.captures={} end)
