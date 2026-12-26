require "CamRecorderHandModels"
require "CamRecorderDevices"
require "CamRecorderPlayback"
require "CamRecorderPower"
require "ISUI/ISPanel"
require "CamRecorderViewfinder"
require "CamRecorderEscape"

-- The viewfinder never takes focus or consumes the flashlight hand.
CamRecorderPortable={}
local C=CamRecorderPortable
local hud,item,left,wasRaised,lastPose,lastHand,targetFov,currentFov,lastTick
local activeVehicle,activeSeat
local alifeOverlay,alifeMenuEnabled
local peers={}
local Finder=ISPanel:derive("CamRecorderPortableFinder")
local function clock() return getTimestampMs()/1000 end
local function mapVisible() return ISWorldMap_instance and ISWorldMap_instance:isVisible() end
local function cursorFree() return PortableInput and PortableInput.cursorFree and PortableInput.cursorFree() end
local function inViewpoint3D()
    local view=Viewpoint and Viewpoint.View
    if not view or not view.next then return false end
    -- The next view from isometric is first person. Both other values start in 3D.
    local nextView=view.next()
    return nextView=="third" or nextView=="isometric"
end
local function setFinderVisible(visible)
    PortableInput.setFinderVisible(visible)
    if visible then
        local compat=ViewpointALifeCompat
        if compat and type(compat.npcInteract)=="boolean" then
            alifeOverlay,alifeMenuEnabled=compat,compat.npcInteract
            compat.npcInteract=false
        end
    elseif alifeOverlay then
        alifeOverlay.npcInteract=alifeMenuEnabled
        alifeOverlay,alifeMenuEnabled=nil,nil
    end
end
local function updateLens()
    -- The digital lens has a narrower wide end at the same zoom position.
    local degrees=currentFov
    if item:getFullType()==PZVideoDevices.itemType or item:getFullType()=="CamRecorder.VideoCameraVHSCPreview" then degrees=20+(currentFov-20)*42/55 end
    FixedProbe.setPortableFov(math.floor(degrees+.5))
end
local function pose(player,hand)
    if not player then return end
    player:setVariable("CamRecorderRaisedRight",hand==1)
    player:setVariable("CamRecorderRaisedLeft",false)
    if CamRecorderHandModels then CamRecorderHandModels.update(player) end
end
local function publish(player,hand,vaulting)
    pose(player,vaulting and 0 or hand)
    if hand==0 and (lastHand==nil or lastHand==0) then return end
    local now=clock()
    if isClient() and (hand~=lastHand or now-(lastPose or 0)>1) then
        sendClientCommand(player,"CamRecorderPortable","pose",{hand=hand,itemId=item and item:getID() or -1})
        lastPose=now;lastHand=hand
    end
end
function Finder:render() end
function Finder:onRightMouseDown()
    if mapVisible() or not inViewpoint3D() or cursorFree() then return false end
    -- A visible finder receives the click before the world's OnRightMouseDown event.
    self.closeOnRightUp=true
    return true
end
function Finder:onRightMouseUp()
    if mapVisible() or not inViewpoint3D() or cursorFree() then self.closeOnRightUp=false;return false end
    -- Consume the release too. Vanilla opens the world context menu on release.
    if self.closeOnRightUp then
        self.closeOnRightUp=false
        PortableInput.lower()
    end
    return true
end
function Finder:onRightMouseUpOutside() return self:onRightMouseUp() end
local guardedRightClick
local function guardWorldRightClick()
    local handler=ISObjectClickHandler
    if not handler or not handler.doRClick or handler.doRClick==guardedRightClick then return end
    local worldRightClick=handler.doRClick
    guardedRightClick=function(object,x,y)
        if inViewpoint3D() and not cursorFree() and (wasRaised or PortableInput and PortableInput.raised()) then return end
        return worldRightClick(object,x,y)
    end
    handler.doRClick=guardedRightClick
end
local function held(player,seat)
    if not player or seat < -1 then return nil end
    for _,candidate in ipairs({player:getPrimaryHandItem() or false}) do
        if candidate and PZVideoDevices.isCamera(candidate) and not PZVideoDevices.usesGrid(candidate) then return candidate end
    end
end
function Finder:prerender()
    if not item then return end
    local w,h=getCore():getScreenWidth(),getCore():getScreenHeight()
    self:setWidth(w);self:setHeight(h)
    local now=clock()
    local V=CamRecorderViewfinder
    local digital=item:getFullType()==PZVideoDevices.itemType
    local L=V.layout(w,h,digital)
    local texture=FixedProbe.previewTexture()
    if not self.signalAt then
        -- The texture cache may still hold a frame from the last zoom position.
        if texture and FixedProbe.previewCurrent() then self.signalAt=math.max(now,self.enteredAt+.05)
        else texture=nil end
    end
    local opacity=V.transitionAlpha(now,self.enteredAt)
    local opened,osd=1,opacity
    if digital then
        opacity,opened,osd=V.digitalEntry(now,self.enteredAt,self.signalAt)
    end
    self:drawRect(0,0,w,h,opacity,0,0,0)
    local d=item:getModData().pzVideoCamera
    local active=FixedProbe.recordingActive(d.id)
    local ccd=digital and CamcorderStyle and CamcorderStyle.profile()==3
    if texture then
        if digital then
            V.drawDigitalImage(self,texture,L,opened,1,ccd and 1 or .99,ccd and 1 or .96)
        else
            self:drawTextureScaled(texture,L.x,L.y,L.w,L.h,opacity,1,1,1)
        end
    end
    local panel=self
    if osd>0 then
        local overlay={drawRect=function(_,x,y,w,h,a,r,g,b) panel:drawRect(x,y,w,h,a*osd,r,g,b) end,drawRectBorder=function(_,x,y,w,h,a,r,g,b) panel:drawRectBorder(x,y,w,h,a*osd,r,g,b) end}
        V.draw(overlay,L,d,active,math.floor(FixedProbe.recordingSeconds(d.id)),digital,currentFov,getGameTime(),item:getFullType())
    end
    V.roundedLens(self,L,opacity)
    if not texture then self:drawText(CamRecorderText("DeviceWaiting"),L.x+28,L.y+L.h/2,1,1,1,opacity,UIFont.Medium) end
    if C.notice then self:drawText(C.notice,L.x+28,L.y+L.h-110,1,.8,.35,1,UIFont.Medium) end
end
local function hide()
    if hud then hud.closeOnRightUp=false;hud:setVisible(false) end
    if wasRaised then setFinderVisible(false) end
    if wasRaised and FixedProbe then
        local d=item and item:getModData().pzVideoCamera
        if d and FixedProbe.recordingActive(d.id) then FixedProbe.stop() else FixedProbe.stopLivePreview() end
    end
    wasRaised=false
    activeVehicle,activeSeat=nil,nil
end
local function tick()
    if not PortableInput or not FixedProbe or not VideoLab or not VideoLab.labProfile() then return end
    local player=getSpecificPlayer(0)
    local seat=PortableInput.seat(player)
    local vehicle=player and player:getVehicle()
    local nextItem=held(player,seat)
    local ui=not inViewpoint3D() or mapVisible() or cursorFree() or (PZVideoPlaybackUI.visible and PZVideoPlaybackUI.visible())
    PortableInput.suspend(ui==true)
    if wasRaised and (vehicle~=activeVehicle or seat~=activeSeat) then
        PortableInput.lower()
        hide()
    end
    if item and item~=nextItem then
        local d=item:getModData().pzVideoCamera
        if d and FixedProbe.recordingActive(d.id) then FixedProbe.stop() end
        hide();pose(player,0)
    end
    item=nextItem
    local enabled=PortableInput.raised()
    local raised=item and not ui and enabled
    if not raised then
        hide();if player then publish(player,0) end
        left=PortableInput.left();return
    end
    local d=PZVideoDevices.ensureData(item)
    local hand=PZVideoDevices.heldSide(item,0)
    if not PZVideoPower.on(item) then
        C.notice=PZVideoPower.status(item);PortableInput.lower();hide();publish(player,0);left=PortableInput.left();return
    end
    if not wasRaised then
        C.notice=nil
        if FixedProbe.busy() and not FixedProbe.recordingActive(d.id) then return end
        d.portable=true
        if not PZVideoDevices.selectForDevice(item,0) then return end
        targetFov=75;currentFov=targetFov
        PZVideoPlaybackUI.applySandbox(item)
        updateLens()
        FixedProbe.startLivePreview(PZVideoPlaybackUI.frameRate(item))
        if not hud then
            hud=Finder:new(0,0,getCore():getScreenWidth(),getCore():getScreenHeight())
hud:initialise();hud:setWantMouseEvents(false)
            CamRecorderEscape.attach(hud,function() PortableInput.lower();hide();publish(getSpecificPlayer(0),0) end,false)
            hud:addToUIManager()
        end
        local context=getPlayerContextMenu and getPlayerContextMenu(0)
        if context and context:getIsVisible() then context:hideAndChildren() end
        hud.enteredAt=clock();hud.signalAt=nil
        hud:setVisible(true);wasRaised=true;setFinderVisible(true);lastTick=clock()
        activeVehicle,activeSeat=vehicle,seat
    end
    if PZVideoPlaybackUI.applyImageStyle then PZVideoPlaybackUI.applyImageStyle() end
    local vaulting=seat==-1 and PortableInput.vaulting(player)
    publish(player,hand,vaulting)
    if seat>0 then FixedProbe.touchPassengerDevice(d.id,player:getX(),player:getY(),player:getZ(),hand)
    else FixedProbe.touchPortableDevice(d.id,player:getX(),player:getY(),player:getZ(),hand,vaulting) end
    if not FixedProbe.livePreviewEnabled() then FixedProbe.startLivePreview(PZVideoPlaybackUI.frameRate(item)) end
    FixedProbe.touchLivePreview()
    local wheel=PortableInput.takeWheel()
    if wheel~=0 then targetFov=math.max(20,math.min(75,targetFov-(wheel>0 and 5 or -5))) end
    local now=clock();local dt=math.max(0,math.min(.1,now-(lastTick or now)));lastTick=now
    currentFov=currentFov+(targetFov-currentFov)*math.min(1,dt*12)
    updateLens()
    local pressed=PortableInput.left()
    if pressed and not left then
        if FixedProbe.recordingActive(d.id) then FixedProbe.stop()
        elseif not d.memory then C.notice=CamRecorderText("DeviceRecordCard")
        elseif not PZVideoPlaybackUI.vhsReady(item) then C.notice=CamRecorderText("ServerLease")
        elseif not FixedProbe.busy() then
            FixedProbe.setOverwrite(false)
            PZVideoPlaybackUI.applySandbox(item)
            if not FixedProbe.recordManual(getGameTime():getWorldAgeHours(),PZVideoPlaybackUI.frameRate(item)) then C.notice=FixedProbe.status() else C.notice=nil end
        end
    end
    left=pressed
end
-- Zomboid dispatches this once for a right press that was not consumed by the UI.
Events.OnRightMouseDown.Add(function()
    if not PortableInput or not VideoLab or not VideoLab.labProfile() or not inViewpoint3D() or PZVideoPlaybackUI.visible() or mapVisible() or cursorFree() then return end
    local player=getSpecificPlayer(0)
    local camera=held(player,PortableInput.seat(player))
    if not camera or not PZVideoPower.on(camera) then return end
    PortableInput.suspend(false)
    PortableInput.toggle()
end)
Events.OnTick.Add(function()
    tick()
    local now=clock()
    for id,peer in pairs(peers) do
        local player=getPlayerByOnlineID(id)
        if now-peer.time>3 then pose(player,0);peers[id]=nil
        elseif player then pose(player,peer.hand) end
    end
end)
Events.OnServerCommand.Add(function(module,command,args)
    if module~="CamRecorderPortable" or command~="pose" or not args then return end
    local id=tonumber(args.id);local hand=tonumber(args.hand)
    local localPlayer=getSpecificPlayer(0)
    if localPlayer and localPlayer:getOnlineID()==id then return end
    if id and (hand==0 or hand==1) then peers[id]={hand=hand,time=clock()} end
end)
Events.OnGameStart.Add(function()
    item=nil;left=false;wasRaised=false;peers={};lastHand=nil
    activeVehicle,activeSeat=nil,nil
    if hud then hud.closeOnRightUp=false;hud:setVisible(false) end
    if PortableInput then PortableInput.lower();PortableInput.suspend(false);setFinderVisible(false) end
    guardWorldRightClick()
end)

