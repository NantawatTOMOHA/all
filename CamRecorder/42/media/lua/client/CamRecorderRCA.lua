require "CamRecorderAudio"
require "CamRecorderMemory"
require "PZVideoConsole"
require "PZVideoRCASocket"
require "CamRecorderPlayback"
require "PZVideoLocale"
local Socket=PZVideoRCASocket
PZVideoRCA={cableType=Socket.cableType}
local R=PZVideoRCA
local link
local pending={}
local function allowed() return VideoLab and VideoLab.labProfile() and not isServer() end
local function position(tv)
    local square=tv and tv:getSquare()
    if not square or getCell():getGridSquare(square:getX(),square:getY(),square:getZ())~=square or not square:getObjects():contains(tv) then return nil end
    return square
end
local function near(player,square,range)
    return player and square and math.abs(player:getZ()-square:getZ())<1 and (player:getX()-(square:getX()+.5))^2+(player:getY()-(square:getY()+.5))^2<=range*range
end
local function sourceNear(camera,player,square)
    if PZVideoDevices.isFixture(camera) then
        local p=PZVideoFixtures.position(camera)
        return p and camera:getSquare():getZ()==square:getZ() and (p.x-square:getX()-.5)^2+(p.y-square:getY()-.5)^2<=4
    end
    if player:getInventory():contains(camera,true) then return near(player,square,2) end
    local world=camera:getWorldItem();local cell=world and world:getSquare()
    return cell and getCell():getGridSquare(cell:getX(),cell:getY(),cell:getZ())==cell and cell:getWorldObjects():contains(world)
        and cell:getZ()==square:getZ() and (world:getWorldPosX()-(square:getX()+.5))^2+(world:getWorldPosY()-(square:getY()+.5))^2<=4
end
local function tvOn(tv)
    local device=tv:getDeviceData()
    return device and device:getIsTurnedOn() and not device:isPlayingMedia()
end
function R.connected() return link~=nil end
function R.canControl(tv,playerNum) return allowed() and CamRecorderTVInput.allows(tv,"rca") and near(getSpecificPlayer(playerNum),position(tv),3) end
function R.isLinked(tv,camera) return link and link.tv==tv and link.camera==camera end
function R.silence(tv)
    if not tv or not tv.getModData then return end
    local data=tv.getDeviceData and tv:getDeviceData()
    if not data or not data.setDeviceVolume or not data.getDeviceVolume then return end
    local md=tv:getModData()
    -- Restore the legacy forced mute once, then leave the user volume alone.
    if md.pzVideoMutedVolume~=nil then data:setDeviceVolume(md.pzVideoMutedVolume);md.pzVideoMutedVolume=nil end
    local emitter=data.getEmitter and data:getEmitter()
    if emitter and emitter.stopAll then emitter:stopAll() end
end
function R.unsilence(tv)
    local data=tv and tv.getDeviceData and tv:getDeviceData()
    local md=tv and tv.getModData and tv:getModData()
    if data and md and md.pzVideoMutedVolume~=nil and data.setDeviceVolume then data:setDeviceVolume(md.pzVideoMutedVolume) end
    if md then md.pzVideoMutedVolume=nil end
end
function R.disconnect(reason)
    local tv=link and link.tv
    link=nil
    if tv then R.unsilence(tv) end
    if TVScreen then TVScreen.disconnect() end
    if VideoPlayer then VideoPlayer.clear() end
    if reason then print("[CamRecorder RCA] "..reason) end
end
function R.valid()
    if not link or not allowed() then return false end
    if CamRecorderAccess and not CamRecorderAccess.can(link.camera,"view",link.playerNum) then return false end
    local player=getSpecificPlayer(link.playerNum);local square=position(link.tv)
    local d=link.camera:getModData().pzVideoCamera
    local plug=Socket.get(link.tv)
    if not square or not Socket.owned(plug,player) or plug.id~=link.socketId then return false end
    local held=player:getInventory():contains(link.camera,true)
    return (held or sourceNear(link.camera,player,square))
        and d and d.powered==true and (not PZVideoPower or PZVideoPower.on(link.camera)) and d.memory and d.memory.id==link.memoryId and CamRecorderTVInput.allows(link.tv,"rca") and not FixedProbe.busy()
end
local function sourceReady(tv,camera,playerNum)
    if not CamRecorderTVInput.allows(tv,"rca") then return end
    local md=tv:getModData().movableData;local device=tv:getDeviceData()
    if device and device.hasMedia and device:hasMedia() then return end
    if not allowed() or not camera or PZVideoDevices.isVHS(camera) or FixedProbe.busy() then return end
    if CamRecorderAccess and not CamRecorderAccess.can(camera,"view",playerNum) then return end
    local player=getSpecificPlayer(playerNum)
    local square=position(tv)
    if not near(player,square,3) or not sourceNear(camera,player,square) or not tvOn(tv) then return end
    local data=camera:getModData().pzVideoCamera
    if not data or not data.powered or not data.memory or PZVideoPower and not PZVideoPower.on(camera) then return end
    return player,square,data.memory.id
end

local function startLinked(tv,camera,playerNum)
    local player,_,memoryId=sourceReady(tv,camera,playerNum)
    local plug=Socket.get(tv)
    if not Socket.owned(plug,player) then return false end
    if PZVideoSecurityTV then PZVideoSecurityTV.disconnect() end
    R.disconnect()
    if not TVScreen.connect(tv) then print("[CamRecorder RCA] "..TVScreen.status());return false end
    R.silence(tv)
    link={tv=tv,camera=camera,playerNum=playerNum,socketId=plug.id,memoryId=memoryId}
    PZVideoPlaybackUI.openTV(camera,playerNum,tv)
    return true
end

local function socketBusy(tv)
    local entry=pending[tv]
    if entry and getTimestampMs()-entry.at>10000 then pending[tv]=nil;return false end
    return entry~=nil
end

local function request(tv,playerNum,square,action,camera,item,plug)
    if socketBusy(tv) then return false end
    local id=getRandomUUID()
    pending[tv]={id=id,at=getTimestampMs(),playerNum=playerNum,camera=camera,action=action}
    local args=Socket.packet({requestId=id,action=action,itemId=item and item:getID(),socketId=plug and plug.id},tv,square)
    sendClientCommand(getSpecificPlayer(playerNum),"CamRecorder","rcaSocket",args)
    return true
end

function R.socketResult(args)
    for tv,entry in pairs(pending) do
        if entry.id==args.requestId then
            pending[tv]=nil
            if args.success then
                if position(tv) then Socket.set(tv,args.plug) end
                if entry.action=="attach" then startLinked(tv,entry.camera,entry.playerNum)
                elseif link and link.tv==tv then R.disconnect() end
            else
                local player=getSpecificPlayer(entry.playerNum)
                if player and player.Say then player:Say(CamRecorderText("RcaSocketRejected")) end
            end
            return
        end
    end
end

function R.connect(tv,camera,playerNum)
    local player,square=sourceReady(tv,camera,playerNum)
    if not player or socketBusy(tv) then return false end
    local plug=Socket.get(tv)
    if plug then return startLinked(tv,camera,playerNum) end
    local cables=player:getInventory():getAllTypeRecurse(R.cableType)
    if cables:isEmpty() then return false end
    local cable=cables:get(0)
    if isClient() then return request(tv,playerNum,square,"attach",camera,cable) end
    if not Socket.attach(tv,player,cable,false) then return false end
    if startLinked(tv,camera,playerNum) then return true end
    Socket.detach(tv,player,Socket.get(tv).id,false)
    return false
end

function R.unplug(tv,playerNum)
    if not R.canControl(tv,playerNum) or socketBusy(tv) then return false end
    local player=getSpecificPlayer(playerNum)
    local plug=Socket.get(tv)
    if not Socket.owned(plug,player) then return false end
    if isClient() then return request(tv,playerNum,position(tv),"detach",nil,nil,plug) end
    if not Socket.detach(tv,player,plug.id,false) then return false end
    if link and link.tv==tv then R.disconnect() end
    return true
end
function R.open(tv,playerNum)
    if link and link.tv==tv and R.valid() then PZVideoPlaybackUI.openTV(link.camera,playerNum,tv) end
end
local function spawn(playerNum)
    if allowed() then getSpecificPlayer(playerNum):getInventory():AddItem(R.cableType) end
end
local function disabled(menu,text)
    local option=menu:addOption(text,nil,nil);option.notAvailable=true
end
Events.OnFillWorldObjectContextMenu.Add(function(playerNum,context,objects,test)
    if test or not allowed() then return end
    local squares,seen={},{}
    for _,object in ipairs(objects) do local square=object:getSquare();if square then squares[square]=true end end
    local player=getSpecificPlayer(playerNum)
    for square in pairs(squares) do
        local all=square:getObjects()
        for i=0,all:size()-1 do
            local tv=all:get(i)
            if instanceof(tv,"IsoTelevision") and not seen[tv] and near(player,square,3) and CamRecorderTVInput.allows(tv,"rca") then
                seen[tv]=true
                local option=context:addOption(CamRecorderText("RcaOptions"))
                local menu=ISContextMenu:getNew(context);context:addSubMenu(option,menu)
                local plug=Socket.get(tv)
                local owned=Socket.owned(plug,player)
                if owned then
                    local option=menu:addOption(CamRecorderText("RcaDisconnect"),tv,R.unplug,playerNum)
                    option.notAvailable=socketBusy(tv)
                end
                if link and link.tv==tv then
                    menu:addOption(CamRecorderText("RcaRecordings"),tv,R.open,playerNum)
                elseif plug and not owned then disabled(menu,CamRecorderText("RcaSocketOccupied"))
                elseif not tvOn(tv) then disabled(menu,CamRecorderText("RcaNeedTv"))
                elseif not plug and player:getInventory():getAllTypeRecurse(R.cableType):isEmpty() then disabled(menu,CamRecorderText("RcaNeedCable"))
                else
                    local cameras,found={},{}
                    local function add(camera)
                        if PZVideoDevices.isCamera(camera) and not PZVideoDevices.isVHS(camera) and not found[camera] then found[camera]=true;table.insert(cameras,camera) end
                    end
                    for _,kind in ipairs(PZVideoDevices.types) do
                        local inv=player:getInventory():getAllTypeRecurse(kind)
                        for n=0,inv:size()-1 do add(inv:get(n)) end
                    end
                    for x=square:getX()-2,square:getX()+2 do for y=square:getY()-2,square:getY()+2 do
                        local cell=getCell():getGridSquare(x,y,square:getZ())
                        if cell then local items=cell:getWorldObjects();for n=0,items:size()-1 do add(items:get(n):getItem()) end end
                        if cell and PZVideoFixtures then local objects=cell:getObjects();for n=0,objects:size()-1 do add(PZVideoFixtures.wrap(objects:get(n))) end end
                    end end
                    local count=0
                    for _,camera in ipairs(cameras) do
                        local d=camera:getModData().pzVideoCamera
                        if d and d.powered and d.memory and sourceNear(camera,player,square) then
                            local entry=menu:addOption(CamRecorderText("RcaConnect",PZVideoDevices.cameraName(camera)),tv,R.connect,camera,playerNum);entry.notAvailable=FixedProbe.busy() or socketBusy(tv);count=count+1
                        end
                    end
                    if count==0 then disabled(menu,CamRecorderText("RcaNeedCamera")) end
                end
            end
        end
    end
end)
Events.OnPreUIDraw.Add(function()
    if not link then return end
    if not R.valid() then R.disconnect("Conexion interrumpida: TV/camara/cable/cobertura no disponibles");return end
    R.silence(link.tv)
    local range=CamRecorderConsole and CamRecorderConsole.displayRange() or 6
    local inRange=near(getSpecificPlayer(link.playerNum),position(link.tv),range)
    if TVScreen.setRecordedInRange then TVScreen.setRecordedInRange(inRange) end
    if not inRange then
        if VideoPlayer.playing() then VideoPlayer.toggle();link.resume=true end
        return
    end
    if link.resume then link.resume=nil;VideoPlayer.toggle() end
    CamRecorderAudio.update(VideoPlayer,link.tv,link.playerNum,true)
    VideoPlayer.tick()
    if CamRecorderScreens then CamRecorderScreens.publishTV(link.tv,link.camera,link.playerNum,link) end
end)
Events.OnGameStart.Add(function() pending={};R.disconnect() end)
