require "PZVideoNetwork"
require "CamRecorderAudio"
CamRecorderScreens={states={},observed={},errors={}}
local S=CamRecorderScreens
local function applyDisplayPacket(args)
    if not args.x or not args.y or not args.z or not args.sprite then return end
    local sq=getCell():getGridSquare(args.x,args.y,args.z);local objects=sq and sq:getObjects()
    if not objects then return end
    local found;local matches=0;local indexed=false
    for i=0,objects:size()-1 do
        local object=objects:get(i);local sprite=object:getSprite()
        if sprite and sprite:getName()==args.sprite then
            if i==args.index then found=object;indexed=true;break end
            matches=matches+1;found=object
        end
    end
    if found and (indexed or matches==1) then
        if PZVideoSecurityTV and PZVideoSecurityTV.trackTV and instanceof(found,"IsoTelevision") then PZVideoSecurityTV.trackTV(found) end
        local md=found:getModData();md.pzVideoDisplayId=args.screenId
        md.pzVideoPlayback=md.pzVideoPlayback or {};md.pzVideoPlayback[args.slot]=args.playback
        md.pzVideoPlaybackRevision=args.revision or 0
        if args.vhsSlot then
            md.movableData=md.movableData or {};md.movableData.camRecorderTape=args.tape
            md.pzVideoVHSConnected=args.vhsConnected==true
        end
    end
end
function S.revision(object)
    local md=object:getModData();local p=md.pzVideoDisplayId and S.states[md.pzVideoDisplayId..":1"]
    return p and p.revision or md.pzVideoPlaybackRevision or 0
end
local function target(object)
    local sq=object and object:getSquare();local sp=object and object:getSprite()
    if not sq or not sp then return end
    return {x=sq:getX(),y=sq:getY(),z=sq:getZ(),index=object:getObjectIndex(),sprite=sp:getName()}
end
function S.observe(object,playerNum)
    local args=target(object);if not args or not isClient() then return end
    args.action="observe";sendClientCommand(getSpecificPlayer(playerNum or 0),"CamRecorder","screen",args)
end
function S.state(object,slot)
    local md=object:getModData();local id=md.pzVideoDisplayId
    local packet=id and S.states[id..":"..slot];if packet then return packet.playback end;return md.pzVideoPlayback and md.pzVideoPlayback[slot]
end
function S.position(p)
    if not p then return 0 end
    return math.min(p.duration or 86400,(p.position or 0)+(p.playing and math.max(0,getTimestampMs()-(p.localEpoch or p.epoch or getTimestampMs()))/1000 or 0))
end
function S.send(object,slot,camera,ids,position,playing)
    if CamRecorderAccess and not CamRecorderAccess.can(camera,"view",0) then return false end
    local args=target(object);if not args then return false end
    args.slot=slot;args.action=ids and "playback" or "live";args.ids=ids;args.position=position or 0;args.playing=playing==true
    if isClient() then
        args.cameraId=camera:getModData().pzVideoCamera.id
        print("[CamRecorder screen request] slot="..tostring(slot).." action="..args.action.." playing="..tostring(args.playing).." sources="..tostring(ids))
        sendClientCommand(getSpecificPlayer(0),"CamRecorder","screen",args)
    else
        local md=object:getModData();md.pzVideoDisplayId=md.pzVideoDisplayId or getRandomUUID();md.pzVideoPlayback=md.pzVideoPlayback or {}
        local m=camera:getModData().pzVideoCamera.memory
        md.pzVideoPlayback[slot]=ids and m and {ids=ids,memoryId=m.id,capacity=m.capacity,position=position or 0,playing=playing==true,epoch=getTimestampMs(),serial=getRandomUUID(),duration=VideoPlayer.duration(),cameraId=camera:getModData().pzVideoCamera.id} or nil
        if object.transmitModData then object:transmitModData() end
    end
    return true
end
function S.publishTV(tv,camera,playerNum,tracker)
    if not isClient() then return end
    local now=getTimestampMs();if tracker.nextPublish and now<tracker.nextPublish then return end
    tracker.nextPublish=now+250
    local ids=VideoPlayer.sourceIds();local pos=VideoPlayer.time();local playing=VideoPlayer.playing()
    local expected=(tracker.pos or 0)+(tracker.playing and (now-(tracker.at or now))/1000 or 0)
    local p=S.state(tv,1)
    local changed=ids~=tracker.ids or playing~=tracker.playing or math.abs(pos-expected)>.75
    if not changed and (p and p.ids==ids or now-(tracker.sent or 0)<2000) then return end
    local args=target(tv);if not args then return end
    args.action="tvPlayback";args.slot=1;args.ids=ids;args.position=pos;args.playing=playing
    if camera then
        local d=camera:getModData().pzVideoCamera;local source={cameraId=d.id,cameraItemId=camera:getID()}
        local world=camera:getWorldItem()
        if world then local q=world:getSquare();source.source="world";source.x=q:getX();source.y=q:getY();source.z=q:getZ()
        else source.source="inventory" end
        args.camera=source;args.cameraId=d.id
        local plug=PZVideoRCASocket.get(tv);args.socketId=plug and plug.id
    end
    sendClientCommand(getSpecificPlayer(playerNum or 0),"CamRecorder","screen",args)
    tracker.ids=ids;tracker.pos=pos;tracker.playing=playing;tracker.at=now;tracker.sent=now
end
function S.displayKey(object,slot)
    local md=object:getModData();local p=S.state(object,slot)
    if not p or not md.pzVideoDisplayId or not SharedScreenPlayer then return nil end
    local id=md.pzVideoDisplayId;local key="screen-"..id.."-"..slot;local now=getTimestampMs()
    local packet=S.states[id..":"..slot]
    if packet and (not S.observed[key.."-download"] or now-S.observed[key.."-download"]>1000) then S.observed[key.."-download"]=now;for _,record in ipairs(packet.recordings or {}) do if CamRecorderNet and CamRecorderNet.requestScreenRecording then CamRecorderNet.requestScreenRecording(record,id) end end
    elseif not packet and isClient() and (not S.observed[id] or now-S.observed[id]>2000) then
        local args=target(object);if args then args.action="observe";sendClientCommand(getSpecificPlayer(0),"CamRecorder","screen",args);S.observed[id]=now end
    end
    local retry=S.observed[key] or 0
    if now>=retry then
        local ok=SharedScreenPlayer.update(key,p.memoryId,p.capacity,p.ids,S.position(p),p.playing==true,p.serial)
        S.observed[key]=ok and now or now+500
    end
    CamRecorderAudio.update(SharedScreenPlayer,object,0,true,key)
    return key
end
Events.OnServerCommand.Add(function(module,command,args)
    if module~="CamRecorder" or type(args)~="table" then return end
    if command=="screenState" then
        local previous=S.states[args.screenId..":"..args.slot]
        if previous and (args.revision or 0)<(previous.revision or 0) then return end
        print("[CamRecorder screen state] display="..tostring(args.screenId).." slot="..tostring(args.slot).." playback="..tostring(args.playback~=nil))
        if args.playback then
            args.playback.localEpoch=getTimestampMs()-math.max(0,(args.serverNow or args.playback.epoch)-args.playback.epoch)
        end
        S.states[args.screenId..":"..args.slot]=args;if args.playback then S.errors[args.playback.cameraId]=nil end
        local key="screen-"..args.screenId.."-"..args.slot
        S.observed[key]=nil
        if SharedScreenPlayer and (not previous or not previous.playback or not args.playback or previous.playback.serial~=args.playback.serial) then
            if not args.playback then SharedScreenPlayer.release(key) else SharedScreenPlayer.silence(key) end
        end
        -- The command and native object-modData use separate network paths.
        -- Bind the canonical state immediately instead of waiting for their order.
        applyDisplayPacket(args)
    elseif command=="screenError" then
        if args.missingIds and CamRecorderNet.requestTVUploads then CamRecorderNet.requestTVUploads(args.missingIds) end
        S.errors[args.cameraId or ""]=args.reason;print("[CamRecorder screen rejected] "..tostring(args.reason)) end
end)
Events.OnPreUIDraw.Add(function() if SharedScreenPlayer then SharedScreenPlayer.tick() end end)
Events.OnGameStart.Add(function() S.states={};S.observed={};S.errors={};if SharedScreenPlayer then SharedScreenPlayer.clear() end end)
