require "PZVideoCameraAim"
require "PZVideoConsole"
require "CamRecorderDevices"
require "CamRecorderScreens"
require "ISUI/ISPanel"
require "CamRecorderZoomSlider"
require "ISUI/ISButton"
require "ISUI/ISScrollingListBox"
require "ISUI/ISContextMenu"
require "PZVideoLocale"

PZVideoSecurityTerminal={}
local T=PZVideoSecurityTerminal
local Console=CamRecorderConsole
local Panel=ISPanel:derive("PZVideoSecurityTerminalPanel")
local panel
T.loaded={}
T.activeIds={}
-- Viewing distance from this client to the display, independent of camera coverage.
T.displayRange=6
local worldTick=0
local initialScan=true
local alarmLights={}
local screenLights={}
local computers={}
local nextAlarmUpdate=0

local function allowed() return VideoLab and VideoLab.labProfile() and not isServer() end
local function spriteIndex(object)
    local sprite=object and object.getSprite and object:getSprite()
    local name=sprite and sprite:getName() or ""
    local index=tonumber(name:match("^security_01_(%d+)$"))
    return index and index>=0 and index<=5 and index or nil
end
local function slotsFor(object)
    local index=spriteIndex(object)
    return index and (index<=3 and 2 or 4) or 0
end
local function position(object)
    local square=object and object:getSquare()
    return square and getCell():getGridSquare(square:getX(),square:getY(),square:getZ())==square
        and square:getObjects():contains(object) and square or nil
end
local function near(player,square,range)
    return player and square and math.abs(player:getZ()-square:getZ())<1
        and (player:getX()-square:getX()-.5)^2+(player:getY()-square:getY()-.5)^2<=range*range
end
local function powered(object)
    local square=position(object)
    if not square or not (square:haveElectricity() or square:hasGridPower()) then return false end
    if Console.matches(object) then return Console.enabled(object) end
    local settings=object:getModData().pzVideoTerminal
    return not settings or settings.enabled~=false
end
T.powered=powered
local function data(object)
    if Console.matches(object) then return Console.cameras(object) end
    local md=object:getModData()
    if type(md.pzVideoTerminal)~="table" then md.pzVideoTerminal={version=1,assignments={}} end
    if type(md.pzVideoTerminal.assignments)~="table" then md.pzVideoTerminal.assignments={} end
    return md.pzVideoTerminal
end

local function removeLight(lights,object)
    local lamp=lights[object]
    if not lamp then return end
    lamp.source:setActive(false)
    lamp.cell:removeLamppost(lamp.source)
    lights[object]=nil
end

local function clearAlarmLights()
    for object in pairs(alarmLights) do removeLight(alarmLights,object) end
    nextAlarmUpdate=0
end

local function pulseAlarmLight(candidate,cell,now)
    local object,square=candidate.object,candidate.square
    local lamp=alarmLights[object]
    if lamp and lamp.square~=square then removeLight(alarmLights,object);lamp=nil end
    if not lamp then
        local source=cell:addLamppost(square:getX(),square:getY(),square:getZ(),.175,.02125,.0125,8)
        lamp={cell=cell,square=square,source=source,started=now}
        alarmLights[object]=lamp
    end
    local on=(now-lamp.started)%1000<500
    if lamp.source:isActive()~=on then lamp.source:setActive(on) end
end

local function hasAlarm(motion)
    if not motion then return false end
    for _ in pairs(motion.moving) do return true end
    for id in pairs(motion.alerts) do
        if motion.active(id) then return true end
    end
    return false
end

local function updateAlarmLights()
    local motion=CamRecorderMotion
    if not hasAlarm(motion) then
        clearAlarmLights()
        return
    end
    local now=getTimestampMs()
    if now<nextAlarmUpdate then return end
    nextAlarmUpdate=now+100
    local player=allowed() and getSpecificPlayer(0)
    local cell=player and getCell()
    local nearest,second
    if cell then
        for object in pairs(T.loaded) do
            local square=position(object)
            if near(player,square,8) and (square:haveElectricity() or square:hasGridPower()) then
                local settings=object:getModData().pzVideoTerminal
                local assignments=settings and settings.assignments
                for slot=1,(settings and settings.enabled~=false and settings.alarmVisual~=false) and slotsFor(object) or 0 do
                    if assignments and motion.active(assignments[slot]) then
                        local dx=player:getX()-square:getX()-.5
                        local dy=player:getY()-square:getY()-.5
                        local distance=dx*dx+dy*dy
                        if not nearest or distance<nearest.distance then
                            second=nearest
                            nearest={object=object,square=square,distance=distance}
                        elseif not second or distance<second.distance then
                            second={object=object,square=square,distance=distance}
                        end
                        break
                    end
                end
            end
        end
    end
    for object in pairs(alarmLights) do
        if (not nearest or object~=nearest.object) and (not second or object~=second.object) then removeLight(alarmLights,object) end
    end
    if nearest then pulseAlarmLight(nearest,cell,now) end
    if second then pulseAlarmLight(second,cell,now) end
end

local function cameraId(camera)
    local d=camera and camera:getModData().pzVideoCamera
    return d and d.id or ""
end
local function cameraName(camera,index)
    local d=camera:getModData().pzVideoCamera
    return d.name or CamRecorderText("CameraNumber",index)
end
function T.candidates(object,playerNum)
    local result,terminalSquare={},position(object)
    if not terminalSquare or not PZVideoFixtures then return result end
    for id,camera in pairs(PZVideoFixtures.loaded) do
        local p=PZVideoFixtures.position(camera)
        if p and PZVideoDevices.isSecurity(camera) and (not CamRecorderAccess or CamRecorderAccess.can(camera,"view",playerNum or 0))
            and (p.x-terminalSquare:getX()-.5)^2+(p.y-terminalSquare:getY()-.5)^2<=40*40 then
            table.insert(result,camera)
        elseif not p then PZVideoFixtures.loaded[id]=nil end
    end
    table.sort(result,function(a,b) return cameraId(a)<cameraId(b) end)
    return result
end
local function findCamera(cameras,id)
    for index,camera in ipairs(cameras) do if cameraId(camera)==id then return camera,index end end
end
local function remember(object)
    if slotsFor(object)>0 and position(object) then T.loaded[object]=true;if not isClient() and CamRecorderMotionServer then CamRecorderMotionServer.track(object) end;return true end
    if Console.matches(object) and position(object) then
        if computers[object]==nil then computers[object]=false end
        return true
    end
    return false
end
local function discoverInitialDisplays()
    local player=getSpecificPlayer(0);if not player then return false end
    local x,y,z=math.floor(player:getX()),math.floor(player:getY()),math.floor(player:getZ())
    if not getCell():getGridSquare(x,y,z) then return false end
    local seen={};local count=0
    for dx=-T.displayRange,T.displayRange do for dy=-T.displayRange,T.displayRange do
        local sq=getCell():getGridSquare(x+dx,y+dy,z)
        local objects=sq and sq:getObjects()
        if objects then for i=0,objects:size()-1 do local object=objects:get(i)
            if not seen[object] and remember(object) then seen[object]=true;count=count+1 end
        end end
    end end
    print("[CamRecorder monitors] Initial nearby display scan: "..count)
    return true
end
local function loadedCamera(id)
    if not id or not PZVideoFixtures then return nil end
    for _,camera in pairs(PZVideoFixtures.loaded) do
        if cameraId(camera)==id and PZVideoFixtures.position(camera) then return camera end
    end
    -- Object modData can arrive after LoadGridsquare in MP. Reconcile only the
    -- known source square; displaying a public picture never requires an ACL query.
    local device=CamRecorderNet and CamRecorderNet.devices and CamRecorderNet.devices[id]
    local sq=device and type(device.x)=="number" and type(device.y)=="number" and type(device.z)=="number"
        and getCell():getGridSquare(math.floor(device.x),math.floor(device.y),math.floor(device.z))
    local objects=sq and sq:getObjects()
    if objects then for i=0,objects:size()-1 do
        local object=objects:get(i);local md=object:getModData()
        if md and md.pzVideoMount and md.pzVideoCamera and md.pzVideoCamera.id==id then
            return PZVideoFixtures.restore(object)
        end
    end end
end
function T.canUse(object,playerNum)
    local any=false;for _,id in pairs(data(object).assignments) do any=true;local camera=loadedCamera(id);if camera and (not CamRecorderAccess or CamRecorderAccess.can(camera,"view",playerNum)) then return true end end
    return not any and #T.candidates(object,playerNum)>0
end

local function canReach(object,playerNum,computer)
    local player=getSpecificPlayer(playerNum or 0)
    if computer then return Console.canUse(computer,player) and (computer==object or Console.linked(computer,object)) end
    return near(player,position(object),3)
end

local function canConfigure(object,playerNum,computer,pairing)
    if not allowed() or slotsFor(object)==0 then return false end
    if pairing then
        if not Console.canUse(computer,getSpecificPlayer(playerNum)) or not Console.closeEnough(computer,object) then return false end
    elseif not canReach(object,playerNum,computer) then return false end
    if not isClient() then return true end
    if not CamRecorderAccess then return false end
    local permitted=true
    for _,id in pairs(data(object).assignments) do
        CamRecorderAccess.request(id,playerNum)
        local access=CamRecorderAccess.cache[id]
        if not access or access.control~=true then permitted=false end
    end
    return permitted
end

function T.setOption(object,playerNum,key,enabled,deferSync,computer)
    local pairing=key=="consoleLink"
    if not canConfigure(object,playerNum,computer,pairing) or type(enabled)~="boolean"
        or (not pairing and key~="enabled" and key~="alarmSound" and key~="alarmVisual") then return false end
    if isClient() then
        local square=position(object)
        sendClientCommand(getSpecificPlayer(playerNum),"CamRecorder","terminal",Console.packet({
            x=square:getX(),y=square:getY(),z=square:getZ(),index=object:getObjectIndex(),
            terminalSprite=object:getSprite():getName(),setting=key,enabled=enabled
        },computer))
    else
        if pairing then
            if not Console.setLink(computer,object,enabled) then return false end
        else
            data(object)[key]=enabled
            Console.rememberOutput(computer,key,enabled)
            if object.transmitModData then object:transmitModData() end
        end
        if not deferSync then T.syncWorld() end
    end
    return true
end
function T.toggleComputer(computer,playerNum)
    local player=getSpecificPlayer(playerNum)
    if not Console.available(computer,player) then return end
    local enabled=not Console.enabled(computer)
    if isClient() then
        sendClientCommand(player,"CamRecorder","consolePower",Console.packet({enabled=enabled},computer))
    else
        Console.setPower(computer,enabled)
        T.syncWorld()
    end
end
function T.canAim(object,slot,playerNum,computer,alarmSetting)
    if not allowed() or (not alarmSetting and not powered(object)) or not canReach(object,playerNum,computer)
        or type(slot)~="number" or slot<1 or slot>(Console.matches(object) and Console.maxCameras or slotsFor(object)) or math.floor(slot)~=slot then return false end
    local camera=loadedCamera(data(object).assignments[slot])
    if not camera or not PZVideoDevices.isSecurity(camera) or (not alarmSetting and not PZVideoPower.on(camera)) then return false end
    if CamRecorderAccess and not CamRecorderAccess.can(camera,"control",playerNum) then return false end
    local p=PZVideoFixtures.position(camera);local sq=position(object)
    if not p or (p.x-sq:getX()-.5)^2+(p.y-sq:getY()-.5)^2>40*40 then return false end
    return true,camera
end
function T.aim(object,slot,yaw,pitch,playerNum,action,zoom,computer)
    local valid,camera=T.canAim(object,slot,playerNum,computer)
    if not valid then return false end
    local d=camera:getModData().pzVideoCamera
    local nextYaw,nextPitch,nextFov=PZVideoCameraAim.apply(d,action,yaw,pitch,zoom)
    if nextYaw==nil then return false end
    if isClient() then
        return CamRecorderNet and CamRecorderNet.aimTerminal and CamRecorderNet.aimTerminal(object,slot,camera,yaw,pitch,action,zoom,computer) or false
    end
    d.yaw=nextYaw;d.pitch=nextPitch;d.fov=nextFov
    camera.pzObject:invalidateRenderChunkLevel(256)
    if camera.pzObject.transmitModData then camera.pzObject:transmitModData() end
    -- Update jobs in place: never select another recorder, stop it, or split its session.
    if PZVideoDevices.maintainWatch then PZVideoDevices.maintainWatch() end
    T.syncWorld()
    return true
end
function T.record(object,slot,playerNum,enabled,computer)
    if type(enabled)~="boolean" then return false end
    local valid,camera=T.canAim(object,slot,playerNum,computer,not enabled)
    if not valid then return false end
    if enabled and not camera:getModData().pzVideoCamera.memory then return false end
    if isClient() then return CamRecorderNet.aimTerminal(object,slot,camera,0,0,enabled and "recordStart" or "recordStop",0,computer) end
    return PZVideoDevices.setSecurityRecording(camera,enabled,playerNum,true)
end
function T.motion(object,slot,playerNum,action,computer)
    local valid,camera=T.canAim(object,slot,playerNum,computer,computer~=nil and action~="test")
    if not valid then return false end
    local d=camera:getModData().pzVideoCamera;if not d.motionSensor then return false end
    local enabled=action=="on" or action==nil and d.motionEnabled==false
    if isClient() then return CamRecorderNet.aimTerminal(object,slot,camera,0,0,action=="test" and "motionTest" or enabled and "motionOn" or "motionOff",0,computer) end
    require "PZVideoMotionServer"
    if action=="test" then return CamRecorderMotionServer.test(camera.pzObject) end
    return CamRecorderMotionServer.setEnabled(camera.pzObject,enabled)
end
function T.disarmAssigned(object,playerNum)
    local changed=0
    for slot=1,slotsFor(object) do
        local valid,camera=T.canAim(object,slot,playerNum)
        local d=valid and camera:getModData().pzVideoCamera
        if d and d.motionSensor and d.motionEnabled~=false and T.motion(object,slot,playerNum,"off") then changed=changed+1 end
    end
    return changed
end
function T.interfaceVisible()
    return panel~=nil and panel:getIsVisible() and (panel.computer and not panel.readerOpen and panel.terminal~=nil and Console.canUse(panel.computer,getSpecificPlayer(panel.playerNum))
        or not panel.computer and powered(panel.terminal))
end
function T.updatePhysicalPause()
    local paused=(PZVideoSecurityTV and PZVideoSecurityTV.visible()) or T.interfaceVisible() or (PZVideoPlaybackUI and PZVideoPlaybackUI.remoteVisible and PZVideoPlaybackUI.remoteVisible()) or false
    if SecurityMonitorOverlay and SecurityMonitorOverlay.setPhysicalPaused then SecurityMonitorOverlay.setPhysicalPaused(paused) end
    return paused
end
function T.syncWorld()
    T.displayRange=Console.displayRange()
    if PZVideoPlaybackUI and PZVideoPlaybackUI.applySandbox then PZVideoPlaybackUI.applySandbox() end
    if not allowed() or not FixedProbe or not SecurityMonitorOverlay then return end
    if panel and panel:getIsVisible() then panel:refreshFeeds() end
    local paused=T.updatePhysicalPause()
    local active=T.interfaceVisible()
    local uiObject=active and panel.terminal or nil
    local uiSlots={}
    if uiObject then
        for _,feed in ipairs(panel:demand()) do
            local slots=uiSlots[feed.object] or {}
            slots[feed.slot]=true;uiSlots[feed.object]=slots
        end
    end
    if CameraFrameCache then
        local id=uiObject and panel:feed(uiObject,panel.selectedSlot) or ""
        if CameraFrameCache.setFocus then CameraFrameCache.setFocus(active,id) end
        if CameraFrameCache.setFullSize and PZVideoPlaybackUI then
            local enlarged=uiObject and (panel.computer or panel.expanded)
            CameraFrameCache.setFullSize(enlarged and id or "",PZVideoPlaybackUI.resolution())
        end
    end
    local wanted={}
    if active and panel.computer then
        local demand=panel:demand()
        local requested={}
        for _,feed in ipairs(demand) do local id=panel:feed(feed.object,feed.slot);if id then requested[id]=true end end
        -- Release scrolled-out previews before allocating replacements in the bounded cache.
        for id in pairs(T.activeIds) do if not requested[id] then FixedProbe.unregisterMonitorSecurity(id) end end
        for _,feed in ipairs(demand) do
            local id=panel:feed(feed.object,feed.slot)
            local camera=id and loadedCamera(id)
            local p=camera and PZVideoFixtures.position(camera)
            if p then
                local d=camera:getModData().pzVideoCamera
                if CctvStyle then CctvStyle.configure(id,PZVideoDevices.cameraName(camera),true,1) end
                if FixedProbe.registerMonitorSecurity(id,p.x,p.y,p.z+.025,p.rotation,d.yaw or 0,d.pitch or 0,d.height or 0,d.fov or 60,(CamRecorderNet and CamRecorderNet.captureRange and CamRecorderNet.captureRange() or 40)) then wanted[id]=true end
            end
        end
    end
    local glowCandidates={}
    local nearestComputer
    local player=getSpecificPlayer(0)
    for computer,wasOn in pairs(computers) do
        local square=position(computer)
        local md=square and computer:getModData()
        local on=md and (md.pzVideoConsoleEnabled==true or md.pzVideoConsoleId and Console.enabled(computer)
            or panel and panel.readerOpen and panel.computer==computer and Console.enabled(computer))
            and near(player,square,T.displayRange) and (square:haveElectricity() or square:hasGridPower()) or false
        if on~=wasOn and ConsoleScreen3D then
            ConsoleScreen3D.setPowered(computer,on)
            if computer.invalidateRenderChunkLevel then computer:invalidateRenderChunkLevel(256) end
        end
        computers[computer]=square and on
        if on then
            local dx,dy=player:getX()-square:getX()-.5,player:getY()-square:getY()-.5
            local distance=dx*dx+dy*dy
            if not nearestComputer or distance<nearestComputer.distance then
                nearestComputer={object=computer,square=square,distance=distance,computer=true}
            end
        end
    end
    for object in pairs(T.loaded) do
        local index=spriteIndex(object)
        if not index or not position(object) then
            SecurityMonitorOverlay.untrack(object);T.loaded[object]=nil
        elseif not uiSlots[object] and not near(getSpecificPlayer(0),position(object),T.displayRange) then
            -- Keep assignments/body intact. Stop this client's screen-only demand;
            -- automatic security recording uses the configured capture range.
            SecurityMonitorOverlay.untrack(object)
        else
            local assignments=data(object).assignments
            local ids={assignments[1] or "",assignments[2] or "",assignments[3] or "",assignments[4] or ""}
            local hasPower=powered(object)
            local slots=uiSlots[object]
            if hasPower and (not paused or slots) then
                for slot=1,slotsFor(object) do
                    if not paused or slots[slot] then
                        local key=CamRecorderScreens and CamRecorderScreens.displayKey(object,slot)
                        if key then ids[slot]=key end
                    end
                end
            end
            SecurityMonitorOverlay.track(object,index,ids[1],ids[2],ids[3],ids[4],hasPower)
            if SecurityMonitorOverlay.setMotionSources then
                local motionSources=data(object).alarmVisual~=false and assignments or {}
                SecurityMonitorOverlay.setMotionSources(object,motionSources[1] or "",motionSources[2] or "",motionSources[3] or "",motionSources[4] or "")
            end
            if hasPower then
                for slot=1,slotsFor(object) do
                    if ids[slot]~="" then
                        local square=position(object)
                        local dx,dy=player:getX()-square:getX()-.5,player:getY()-square:getY()-.5
                        glowCandidates[#glowCandidates+1]={object=object,square=square,distance=dx*dx+dy*dy}
                        break
                    end
                end
            end
            if hasPower and (not paused or slots) then
                for slot=1,slotsFor(object) do
                    local id=(not paused or slots[slot]) and ids[slot] or ""
                    local camera=id~="" and loadedCamera(id) or nil
                    if camera and PZVideoPower.on(camera) and not wanted[id] then
                        local p=PZVideoFixtures.position(camera);local d=camera:getModData().pzVideoCamera
                        if CctvStyle then CctvStyle.configure(id,PZVideoDevices.cameraName(camera),true,1) end
                        if p and FixedProbe.registerMonitorSecurity(id,p.x,p.y,p.z+.025,p.rotation,d.yaw or 0,d.pitch or 0,d.height or 0,d.fov or 60,(CamRecorderNet and CamRecorderNet.captureRange and CamRecorderNet.captureRange() or 40)) then wanted[id]=true end
                    end
                end
            end
        end
    end
    for id in pairs(T.activeIds) do if not wanted[id] then FixedProbe.unregisterMonitorSecurity(id) end end
    T.activeIds=wanted
    table.sort(glowCandidates,function(a,b) return a.distance<b.distance end)
    local glowCount=math.min(2,#glowCandidates)
    if nearestComputer then glowCount=glowCount+1;glowCandidates[glowCount]=nearestComputer end
    local glow={}
    for index=1,glowCount do
        local candidate=glowCandidates[index]
        local object,square=candidate.object,candidate.square
        glow[object]=true
        local lamp=screenLights[object]
        if lamp and lamp.square~=square then removeLight(screenLights,object);lamp=nil end
        if not lamp then
            local cell=getCell()
            local source=cell.addLamppost and cell:addLamppost(square:getX(),square:getY(),square:getZ(),
                candidate.computer and .055 or .075,candidate.computer and .080 or .086,candidate.computer and .125 or .10,3)
            if source then screenLights[object]={cell=cell,source=source,square=square} end
        end
    end
    for object in pairs(screenLights) do
        if not glow[object] then removeLight(screenLights,object) end
    end
end
function Panel:close()
    if self.readerSlot then self.readerSlot:deactivateToolTip() end
    self:setVisible(false)
    T.syncWorld()
end
function Panel:assign(camera,object,slot)
    object,slot=object or self.terminal,slot or self.selectedSlot
    if not camera or not powered(object) or not canReach(object,self.playerNum,self.computer)
        or slot<1 or slot>slotsFor(object) then return end
    local assignments=data(object).assignments
    local previous=loadedCamera(assignments[slot])
    if assignments[slot] and isClient() and not previous then return end
    if previous and CamRecorderAccess and not CamRecorderAccess.can(previous,"view",self.playerNum) then return end
    if CamRecorderAccess and not CamRecorderAccess.ensureLink(object,camera,self.playerNum,function()
        if self:getIsVisible() then self:assign(camera,object,slot) end
    end,self.computer) then return end
    local id=cameraId(camera)
    for channel=1,slotsFor(object) do
        if assignments[channel]==id and channel~=slot then
            if not isClient() and CamRecorderScreens then CamRecorderScreens.send(object,channel,camera,nil) end
            assignments[channel]=nil
        end
    end
    if not isClient() and previous and previous~=camera and CamRecorderScreens then CamRecorderScreens.send(object,slot,previous,nil) end
    assignments[slot]=id
    if isClient() and CamRecorderNet then CamRecorderNet.assignTerminal(object,slot,id,self.computer)
    elseif object.transmitModData then object:transmitModData() end
    T.syncWorld()
end

function Panel:clearSlot(object,slot)
    object,slot=object or self.terminal,slot or self.selectedSlot
    if not powered(object) or not canReach(object,self.playerNum,self.computer) or slot<1 or slot>slotsFor(object) then return end
    local assignments=data(object).assignments
    local camera=loadedCamera(assignments[slot])
    if assignments[slot] and isClient() and not camera then return end
    if camera and CamRecorderAccess and not CamRecorderAccess.can(camera,"view",self.playerNum) then return end
    if not isClient() and camera and CamRecorderScreens then CamRecorderScreens.send(object,slot,camera,nil) end
    assignments[slot]=nil
    if isClient() and CamRecorderNet then CamRecorderNet.assignTerminal(object,slot,nil,self.computer)
    elseif object.transmitModData then object:transmitModData() end
    T.syncWorld()
end

function T.nearbyEquipment(playerNum,computer,skipScan)
    local devices={}
    local player=getSpecificPlayer(playerNum)
    local anchor=computer and position(computer)
    if anchor and not skipScan then Console.scan(computer,remember) end
    for object in pairs(T.loaded) do
        local square=position(object)
        local slots=slotsFor(object)
        if slots>0 and square and (computer and Console.closeEnough(computer,object) or not computer and near(player,square,3)) then
            local count=0
            for slot=1,slots do if data(object).assignments[slot] then count=count+1 end end
            if computer and (canConfigure(object,playerNum,computer,true) or Console.linked(computer,object) and T.canUse(object,playerNum))
                or not computer and count>0 and T.canUse(object,playerNum) then
                local x,y=square:getX(),square:getY()
                local distance=anchor and (x-anchor:getX())^2+(y-anchor:getY())^2 or (x+.5-player:getX())^2+(y+.5-player:getY())^2
                devices[#devices+1]={object=object,slots=slots,count=count,x=x,y=y,distance=distance}
            end
        end
    end
    table.sort(devices,function(a,b)
        if a.distance~=b.distance then return a.distance<b.distance end
        if a.x~=b.x then return a.x<b.x end
        if a.y~=b.y then return a.y<b.y end
        if a.slots~=b.slots then return a.slots>b.slots end
        return a.object.getObjectIndex and b.object.getObjectIndex and a.object:getObjectIndex()<b.object:getObjectIndex() or false
    end)
    return devices
end

T.slotsFor=slotsFor
T.data=data
T.loadedCamera=loadedCamera
T.cameraName=cameraName
T.canReach=canReach
T.canConfigure=canConfigure
T.allowed=allowed

-- The TV uses the original single-channel dimensions and fits its own controls around them.
function T.layout(screenW,screenH,slots)
    local w,h=math.min(2200,screenW-40),math.min(1260,screenH-64)
    local sideW=math.min(240,math.max(180,math.floor(w*.19)))
    local gap,columns=14,slots==2 and 1 or 2
    local maxW=(w-36-sideW-gap*columns)/columns
    local maxH=(h-80-gap)/2
    local cellW=math.floor(math.min(maxW,maxH*4/3)*.8/16)*16
    local cellH=cellW*3/4
    local rectangles={}
    for slot=1,slots do
        rectangles[slot]={x=18+((slot-1)%columns)*(cellW+gap),y=62+math.floor((slot-1)/columns)*(cellH+gap),w=cellW,h=cellH}
    end
    local sideX=18+columns*(cellW+gap)
    h=math.min(h,math.max(math.min(h,540),80+2*cellH+gap))
    return {width=sideX+sideW+18,height=h,sideX=sideX,sideW=sideW,rects=rectangles,listH=h-482,aimY=h-386}
end

require "CamRecorderCctvUI"
CamRecorderCctvUI.install(Panel,T)

local function open(object,playerNum,computer)
    if not allowed() then return end
    if computer then
        if not Console.available(object,getSpecificPlayer(playerNum)) then return end
        remember(object)
        local md=object:getModData()
        if md.pzVideoConsoleEnabled==nil and not md.pzVideoConsoleId then
            if isClient() then
                sendClientCommand(getSpecificPlayer(playerNum),"CamRecorder","consolePower",Console.packet({enabled=true},object))
            else Console.setPower(object,true) end
        end
    else
        if slotsFor(object)==0 or not canReach(object,playerNum) then return end
        if not T.canUse(object,playerNum) and not canConfigure(object,playerNum) then return end
        remember(object)
    end
    if panel then panel:close();panel:removeFromUIManager() end
    if PZVideoSecurityTV and PZVideoSecurityTV.connected and PZVideoSecurityTV.connected() then PZVideoSecurityTV.disconnect() end
    panel=CamRecorderCctvUI.open(Panel,T,object,playerNum,computer)
    T.syncWorld()
end

function T.open(object,playerNum) open(object,playerNum,false) end
function T.openComputer(object,playerNum) open(object,playerNum,true) end


Events.OnFillWorldObjectContextMenu.Add(function(playerNum,context,objects,test)
    if test or not allowed() then return end
    local seen={}
    for _,clicked in ipairs(objects) do
        local square=clicked:getSquare()
        if square then
            local all=square:getObjects()
            for index=0,all:size()-1 do
                local object=all:get(index)
                if not seen[object] and near(getSpecificPlayer(playerNum),square,3) then
                    seen[object]=true
                    if slotsFor(object)>0 then
                        remember(object)
                        if T.canUse(object,playerNum) or canConfigure(object,playerNum) then
                            context:addOption(slotsFor(object)==2 and CamRecorderText("SecurityTerminal") or CamRecorderText("SecurityMonitor"),object,T.open,playerNum)
                        end
                    elseif Console.matches(object) then
                        local option=context:addOption("CamRecorder Surveillance",object,T.openComputer,playerNum)
                        option.notAvailable=not Console.available(object,getSpecificPlayer(playerNum))
                    end
                end
            end
        end
    end
end)
Events.LoadGridsquare.Add(function(square)
    if not square or not VideoLab or isServer() or not VideoLab.worldProfile() then return end
    local objects=square:getObjects()
    for index=0,objects:size()-1 do remember(objects:get(index)) end
end)
Events.OnTick.Add(function()
    worldTick=worldTick+1
    if worldTick>=10 then
        worldTick=0
        if initialScan and allowed() then initialScan=not discoverInitialDisplays() end
        T.syncWorld()
    end
    updateAlarmLights()
    CamRecorderCctvUI.tickReader()
end)
Events.OnGameStart.Add(function()
    clearAlarmLights()
    for object in pairs(screenLights) do removeLight(screenLights,object) end
    if panel then panel:close();panel:removeFromUIManager();panel=nil end
    if FixedProbe and FixedProbe.unregisterAllMonitorSecurity then FixedProbe.unregisterAllMonitorSecurity() end
    if SecurityMonitorOverlay then SecurityMonitorOverlay.clearAll() end
    CamRecorderCctvUI.resetReader()
    if ConsoleScreen3D then ConsoleScreen3D.clear() end
    for object in pairs(computers) do computers[object]=false end
    -- LoadGridsquare may already have registered this world's furniture before
    -- OnGameStart. Keep it; syncWorld prunes stale objects from previous worlds.
    T.activeIds={};worldTick=0;initialScan=true
end)
