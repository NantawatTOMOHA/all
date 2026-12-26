require "CamRecorderRCA"
require "CamRecorderVHSSlot"
require "CamRecorderSecurityTerminal"
require "CamRecorderEscape"
require "CamRecorderDeviceSkin"
require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISScrollingListBox"
require "PZVideoLocale"
PZVideoSecurityTV={range=40}
local S=PZVideoSecurityTV
local link,panel
local publicTVs={};local publicObject
function PZVideoSecurityTV.trackTV(tv) publicTVs[tv]=true end
local Screen=ISPanel:derive("PZVideoSecurityMonitor")
local function allowed() return VideoLab and VideoLab.labProfile() and not isServer() end
local function position(tv)
    local sq=tv and tv:getSquare()
    return sq and getCell():getGridSquare(sq:getX(),sq:getY(),sq:getZ())==sq and sq:getObjects():contains(tv) and sq or nil
end
local function near(player,sq,range)
    return player and sq and math.abs(player:getZ()-sq:getZ())<1 and (player:getX()-sq:getX()-.5)^2+(player:getY()-sq:getY()-.5)^2<=range*range
end
local function sourceFree(tv)
    return CamRecorderTVInput.allows(tv,"circuit")
end
local function tvPowered(tv)
    local sq=position(tv);local d=tv and tv:getDeviceData()
    return sq and d and d:getIsTurnedOn() and not d:isPlayingMedia() and (sq:haveElectricity() or sq:hasGridPower())
end
local function tvOn(tv)
    -- CCTV requires a free input. Recorded RCA/VHS playback requires the opposite.
    return sourceFree(tv) and tvPowered(tv)
end
function S.inRange(tv,camera)
    local sq=position(tv);local p=camera and PZVideoFixtures.position(camera)
    return sq and p and (p.x-sq:getX()-.5)^2+(p.y-sq:getY()-.5)^2<=S.range*S.range
end
function S.candidates(tv,playerNum)
    local result={}
    for id,camera in pairs(PZVideoFixtures.loaded) do
        if PZVideoDevices.isSecurity(camera) and (not CamRecorderAccess or CamRecorderAccess.can(camera,"view",playerNum or 0)) and S.inRange(tv,camera) then table.insert(result,camera)
        elseif not PZVideoFixtures.position(camera) then PZVideoFixtures.loaded[id]=nil end
    end
    table.sort(result,function(a,b) return a:getModData().pzVideoCamera.id<b:getModData().pzVideoCamera.id end)
    return result
end
function S.connected() return link~=nil end
function S.visible() return link~=nil and panel~=nil and panel.tv==link.tv and panel:getIsVisible() end
function S.cameraId() return link and link.id or "" end
function S.disconnect()
    if FixedProbe and FixedProbe.setLiveVertical then FixedProbe.setLiveVertical(1.5) end
    if not link then return end
    local tv=link.tv
    link=nil;FixedProbe.stopLivePreview();TVScreen.disconnect()
    if PZVideoRCA and PZVideoRCA.unsilence then PZVideoRCA.unsilence(tv) end
    if panel and panel.tv==tv then panel:setVisible(false) end
end
function S.select(camera)
    if CamRecorderAccess and not CamRecorderAccess.can(camera,"view",link and link.playerNum or 0) then return false end
    if not link or not tvOn(link.tv) or not S.inRange(link.tv,camera) or not PZVideoPower.on(camera) then return false end
    if CamRecorderAccess and not CamRecorderAccess.ensureLink(link.tv,camera,link.playerNum,function() if link then S.select(camera) end end) then return false end
    local id=camera:getModData().pzVideoCamera.id
    if FixedProbe.busy() and FixedProbe.deviceId()~=id then link.message="Deten la grabacion actual antes de cambiar de camara";return false end
    if FixedProbe.setLiveVertical then FixedProbe.setLiveVertical(16) end
    if not FixedProbe.busy() then FixedProbe.setRange((CamRecorderNet and CamRecorderNet.captureRange and CamRecorderNet.captureRange() or 40));if not PZVideoDevices.selectForDevice(camera,link.playerNum) then return false end end
    if not FixedProbe.startLivePreview(PZVideoPlaybackUI.frameRate()) then return false end
    link.camera=camera;link.id=id;link.waiting=false;S.publish(link.tv,id,link.playerNum);link.message="EN DIRECTO  #"..id:sub(1,8);TVScreen.clearLive();return true
end
function S.connect(tv,camera,playerNum)
    if not allowed() or not near(getSpecificPlayer(playerNum),position(tv),3) or not tvOn(tv) or not S.inRange(tv,camera) or not PZVideoPower.on(camera) then return false end
    if CamRecorderAccess and not CamRecorderAccess.ensureLink(tv,camera,playerNum,function() S.connect(tv,camera,playerNum) end) then return false end
    if FixedProbe.busy() and FixedProbe.deviceId()~=camera:getModData().pzVideoCamera.id then return false end
    local keepPanel=panel and panel.tv==tv and panel:getIsVisible()
    S.disconnect()
    if PZVideoRCA.connected() then PZVideoRCA.disconnect() end
    if keepPanel then panel:setVisible(true) end
    if not TVScreen.connect(tv) then return false end
    if PZVideoRCA and PZVideoRCA.silence then PZVideoRCA.silence(tv) end
    TVScreen.liveInput(true)
    link={tv=tv,camera=camera,id=camera:getModData().pzVideoCamera.id,playerNum=playerNum,message=CamRecorderText("PreparingLive")}
    if not S.select(camera) then
        S.disconnect()
        if keepPanel then panel:setVisible(true) end
        return false
    end
    if not panel or panel.tv~=tv or not panel:getIsVisible() then S.open(tv,playerNum) end
    return true
end
function S.publish(tv,id,playerNum)
    local sq=position(tv);if not sq then return end
    if isClient() then sendClientCommand(getSpecificPlayer(playerNum or 0),"CamRecorder","screen",{action=id and "tvChannel" or "tvOff",cameraId=id,x=sq:getX(),y=sq:getY(),z=sq:getZ(),index=tv:getObjectIndex(),sprite=tv:getSprite():getName()})
    else tv:getModData().pzVideoTV=id and {cameraId=id,enabled=true} or nil;if tv.transmitModData then tv:transmitModData() end end
    publicTVs[tv]=true
end
function S.disconnectTV(tv,playerNum)
    if not near(getSpecificPlayer(playerNum or 0),position(tv),3) then return end
    S.publish(tv,nil,playerNum)
    if link and link.tv==tv then S.disconnect() end
    if publicObject==tv then
        if TVScreen.connectedTo(tv) then TVScreen.disconnect() end
        publicObject=nil
    end
end
function S.disable()
    if link then S.publish(link.tv,nil,link.playerNum) elseif publicObject then S.publish(publicObject,nil,0) end
    S.disconnect()
end
local function publicMedia(tv)
    local p=CamRecorderScreens and CamRecorderScreens.state(tv,1)
    if not p or not p.tvMedia then return nil end
    if p.socketId then local plug=PZVideoRCASocket.get(tv);if not plug or plug.id~=p.socketId then return nil end
    else
        if not CamRecorderVHSSlot or not CamRecorderVHSSlot.connected(tv) then return nil end
        local tape
        if CamRecorderVHSSlot then tape=CamRecorderVHSSlot.memory(tv)
        else local md=tv:getModData().movableData;tape=md and md.camRecorderTape end
        if not tape or tape.id~=p.memoryId then return nil end
    end
    return p
end
local function publicSource(tv)
    local d=tv:getModData().pzVideoTV
    return publicMedia(tv) or (sourceFree(tv) and d and d.enabled)
end
function S.publicTick()
    if not TVScreen or not TVScreen.sourceCamera then return end
    if CamRecorderVHSTV and CamRecorderVHSTV.connected() then return end
    if SecurityMonitorOverlay and SecurityMonitorOverlay.physicalPaused and SecurityMonitorOverlay.physicalPaused() and not link then return end
    local displayRange=PZVideoSecurityTerminal and PZVideoSecurityTerminal.displayRange or 6
    local player=getSpecificPlayer(0);local selected=publicObject and position(publicObject) and publicSource(publicObject) and tvPowered(publicObject) and near(player,position(publicObject),displayRange) and publicObject or nil
    for tv in pairs(publicTVs) do
        if not position(tv) then publicTVs[tv]=nil
        elseif publicSource(tv) and tvPowered(tv) and near(player,position(tv),displayRange) then if link and link.tv==tv then selected=tv;break elseif not selected then selected=tv end end
    end
    if not selected then if publicObject and TVScreen.connectedTo(publicObject) and not (PZVideoRCA and PZVideoRCA.connected()) then TVScreen.disconnect() end;publicObject=nil;return end
    if PZVideoRCA and PZVideoRCA.connected() then return end
    if publicMedia(selected) then
        local key=CamRecorderScreens.displayKey(selected,1)
        if key and (TVScreen.connectedTo(selected) or TVScreen.connect(selected)) then
            TVScreen.liveInput(false);TVScreen.setRecordedInRange(true);TVScreen.sourceCamera(key);publicObject=selected
            if PZVideoRCA then PZVideoRCA.silence(selected) end
        end
        return
    end
    local id=selected:getModData().pzVideoTV.cameraId;local camera=PZVideoFixtures.loaded[id]
    if not camera or not PZVideoPower.on(camera) then if TVScreen.connectedTo(selected) then TVScreen.clearLive() end;return end
    local p=PZVideoFixtures.position(camera);local d=camera:getModData().pzVideoCamera
    if p then
        if CctvStyle then CctvStyle.configure(id,PZVideoDevices.cameraName(camera),true,1) end
        FixedProbe.registerMonitorSecurity(id,p.x,p.y,p.z+.025,p.rotation,d.yaw or 0,d.pitch or 0,d.height or 0,d.fov or 60,(CamRecorderNet and CamRecorderNet.captureRange and CamRecorderNet.captureRange() or 40))
    end
    if not TVScreen.connectedTo(selected) and not TVScreen.connect(selected) then return end
    PZVideoRCA.silence(selected)
    TVScreen.liveInput(true);TVScreen.sourceCamera(id);publicObject=selected
end
function S.tick()
    if not link then return end
    if not allowed() or not tvOn(link.tv) or not near(getSpecificPlayer(link.playerNum),position(link.tv),40) then S.disconnect();return end
    if PZVideoRCA and PZVideoRCA.silence then PZVideoRCA.silence(link.tv) end
    local current=PZVideoFixtures.loaded[link.id] or link.camera
    if CamRecorderAccess and not CamRecorderAccess.can(current,"view",link.playerNum) then S.disconnect();return end
    if not S.visible() then return end
    if not S.inRange(link.tv,current) or not PZVideoPower.on(current) then
        if not link.waiting then FixedProbe.stopLivePreview();TVScreen.clearLive() end
        link.waiting=true;link.message="SIN SENAL: camara apagada, sin corriente o zona no cargada";return
    end
    if link.waiting or current~=link.camera or FixedProbe.deviceId()~=link.id or not FixedProbe.livePreviewEnabled() then
        if not S.select(current) then link.message="SIN SENAL: grabador ocupado";return end
    end
    FixedProbe.touchLivePreview()
    if FixedProbe.liveFrameAge()>2 then link.message=CamRecorderText("WaitingViewpoint")
    else link.message=CamRecorderText("Live").."  #"..link.id:sub(1,8) end
end
local function channelName(camera,index)
    local d=camera:getModData().pzVideoCamera
    return d.name or CamRecorderText("CameraNumber",index)
end
local function refresh(p,cameras)
    p.cameras=cameras or S.candidates(p.tv,p.playerNum);p.channels:clear();p.channels.selected=0
    for i,camera in ipairs(p.cameras) do
        p.channels:addItem(channelName(camera,i),camera)
        if link and link.tv==p.tv and camera:getModData().pzVideoCamera.id==link.id then p.channels.selected=i end
    end
end
local Skin=CamRecorderDeviceSkin
local artRoot="media/textures/CamRecorder/"

function Screen:selectCamera(camera)
    local ok
    if link and link.tv==self.tv then ok=S.select(camera)
    else ok=S.connect(self.tv,camera,self.playerNum) end
    if ok then self.channels:setVisible(false);self.unavailable=false
    else self.unavailable=true end
    return ok
end

function Screen:close()
    if link and link.tv==self.tv and FixedProbe.deviceId()==link.id then FixedProbe.stopLivePreview() end
    self:setVisible(false)
end

local function glassLayout(px,xp)
    xp=xp or Skin.compactX(px,65,944,571)
    local left,right=65,944
    local width=right-left
    local strips={}
    local offset=0
    while offset<width do
        local nearEdge=math.min(offset,width-offset)<42
        local nextOffset=math.min(width,offset+(nearEdge and 3 or 16))
        if offset<width-42 then nextOffset=math.min(nextOffset,width-42) end
        local center=(offset+nextOffset)/2
        local edge=math.min(center,width-center)
        local corner=math.max(0,1-edge/42)
        local rounded=36*(1-math.sqrt(1-corner*corner))
        local bow=9*(1-2*edge/width)^4
        local y=px(73+rounded+bow)
        local bottom=px(644-rounded-bow)
        local x=xp(left+offset)
        strips[#strips+1]={x=x,y=y,w=xp(left+nextOffset)-x,h=bottom-y,
            start=offset/width,span=(nextOffset-offset)/width}
        offset=nextOffset
    end
    return strips
end

local function drawGlass(panel,texture)
    local tw=texture and texture.getWidth and texture:getWidth() or 480
    local th=texture and texture.getHeight and texture:getHeight() or 360
    for _,strip in ipairs(panel.glass) do
        if texture then
            panel:drawSubTexture(texture,tw*strip.start,0,tw*strip.span,th,strip.x,strip.y,strip.w,strip.h,1,1,1,1)
        else panel:drawRect(strip.x,strip.y,strip.w,strip.h,1,.024,.024,.025) end
    end
end

S.glassLayout=glassLayout
S.drawGlass=drawGlass

function Screen:prerender()
    if not tvOn(self.tv) or not near(getSpecificPlayer(self.playerNum),position(self.tv),3) then self:close();return end
    local now=getTimestampMs and getTimestampMs() or 0
    if not self.nextRefresh or now>=self.nextRefresh then
        self.nextRefresh=now+600
        local cams=S.candidates(self.tv,self.playerNum)
        local changed=not self.cameras or #cams~=#self.cameras
        if not changed then for i,camera in ipairs(cams) do if camera~=self.cameras[i] then changed=true;break end end end
        if changed then refresh(self,cams) end
    end
    ISPanel.prerender(self)
    local U=PZVideoPlaybackUI
    local px,xp=self.layout.pixel,self.layout.xPixel
    local r=self.video
    local active=link and link.tv==self.tv and link
    local live=active and not active.waiting and FixedProbe.liveFrameAge()<=2
    local texture=live and FixedProbe.previewTexture()
    Skin.drawShell(self,self.layout)
    drawGlass(self,texture)
    if not texture then U.text(self,CamRecorderText(active and "WaitingImage" or #self.cameras==0 and "NoCameras" or "TvSelectCamera"),
        r.x+px(20),r.y+math.floor(r.h/2),r.w-px(40),"dim",UIFont.Medium) end
    Skin.centerText(self,CamRecorderText("SurveillanceCircuit"),xp(410),px(21),xp(410+(417))-xp(410),math.max(10,px(15)),.90,.88,.78)
    local name,index
    for i,camera in ipairs(self.cameras) do
        if active and camera:getModData().pzVideoCamera.id==active.id then name,index=channelName(camera,i),i;break end
    end
    local function display(value,y,size)
        Skin.centerText(self,value,xp(1021),px(y),px(186),math.max(10,px(size)),.68,.84,.48)
    end
    display(index and string.format("CH %02d",index) or "AV",104,26)
    display(name or CamRecorderText("Unassigned"),143,15)
    display(CamRecorderText(self.unavailable and "CameraUnavailable" or live and "Live" or "NoSignal"),171,13)
    self.previous:setEnable(#self.cameras>0)
    self.next:setEnable(#self.cameras>0)
    local connected=active~=nil or (self.tv:getModData().pzVideoTV or {}).enabled==true
    self.disconnect:setTitle(CamRecorderText(connected and "Disconnect" or "Connect"))
    local available=false
    for _,camera in ipairs(self.cameras) do if PZVideoPower.on(camera) then available=true;break end end
    self.disconnect:setEnable(connected or available)
end

function S.open(tv,playerNum)
    if not allowed() or not tvOn(tv) or not near(getSpecificPlayer(playerNum),position(tv),3) then return end
    if panel then
        if panel:getIsVisible() then panel:close() end
        panel:removeFromUIManager()
    end
    local sw,sh=getCore():getScreenWidth(),getCore():getScreenHeight()
    local layout=Skin.tvLayout(sw,sh)
    local px,xp=layout.pixel,layout.xPixel
    local pw,ph=layout.width,layout.height
    panel=Screen:new(math.floor((sw-pw)/2),math.floor((sh-ph)/2),pw,ph);panel:initialise()
    panel.tv=tv;panel.playerNum=playerNum;panel.moveWithMouse=true;panel.background=false
    panel.layout={pixel=px,xPixel=xp,width=pw,height=ph,shellBounds=layout.shellBounds,shellSourceWidth=1672,shellSourceHeight=941,shell=getTexture(artRoot.."CctvTvShell.png"),
        atlas=getTexture(artRoot.."DeviceAtlas.png"),caps=getTexture(artRoot.."DeviceButtons.png")}
    panel.video={x=xp(65),y=px(73),w=px(571)*4/3,h=px(571)}
    panel.glass=glassLayout(px,xp)
    panel.channels=ISScrollingListBox:new(xp(647),px(177),xp(930)-xp(647),px(262))
    panel.channels:initialise();panel.channels.itemheight=px(53)
    panel.channels.backgroundColor={r=.06,g=.075,b=.05,a=.99};panel.channels.borderColor={r=.46,g=.49,b=.34,a=1}
    function panel.channels:doDrawItem(y,item)
        local h=self.itemheight
        item.height=h
        local camera=item.item
        local selected=link and link.tv==panel.tv and camera:getModData().pzVideoCamera.id==link.id
        local on=PZVideoPower.on(camera)
        if selected then self:drawRect(0,y,self.width,h,1,.26,.34,.18) end
        self:drawRect(0,y+h-1,self.width,1,1,.25,.29,.20)
        self:drawRect(px(12),y+px(16),px(8),px(8),1,on and .60 or .55,on and .78 or .31,on and .40 or .18)
        PZVideoPlaybackUI.text(self,channelName(camera,item.index),px(28),y+px(7),self.width-px(48),"text",UIFont.Medium)
        PZVideoPlaybackUI.text(self,on and CamRecorderText("Available") or CamRecorderText("NoSignal"),px(28),y+px(29),self.width-px(48),"dim")
        return y+h
    end
    panel.channels:setOnMouseDownFunction(panel,Screen.selectCamera)
    panel:addChild(panel.channels);panel.channels:setVisible(false);refresh(panel)
    local function add(x,y,w,h,title,fn)
        local b=ISButton:new(0,0,px(w),px(h),title,panel,fn)
        b:initialise();panel:addChild(b)
        return Skin.button(panel.layout,b,x,y,w,h)
    end
    local function step(delta)
        return function(p)
            local n=#p.cameras
            if n==0 then return end
            local current=delta>0 and 0 or 1
            for i,camera in ipairs(p.cameras) do
                if link and link.tv==p.tv and camera:getModData().pzVideoCamera.id==link.id then current=i;break end
            end
            for offset=1,n do
                local camera=p.cameras[(current-1+delta*offset+n)%n+1]
                if PZVideoPower.on(camera) then p:selectCamera(camera);return end
            end
        end
    end
    local close=add(1196,12,39,32,"X",Screen.close)
    if panel.layout.atlas then close.camcorderGlyph="close";close:setTitle("") end
    add(1019,244,199,43,CamRecorderText("TvCameras"),function(p) p.channels:setVisible(not p.channels:getIsVisible()) end)
    panel.previous=add(1019,308,94,44,"<",step(-1));panel.previous.tooltip=CamRecorderText("Previous")
    panel.next=add(1123,308,95,44,">",step(1));panel.next.tooltip=CamRecorderText("Next")
    if panel.layout.atlas then
        panel.previous.camcorderGlyph="left";panel.previous:setTitle("")
        panel.next.camcorderGlyph="right";panel.next:setTitle("")
    end
    panel.disconnect=add(1019,375,199,45,CamRecorderText("Connect"),function(p)
        if not tvOn(p.tv) then return end
        if not (link and link.tv==p.tv) and not (p.tv:getModData().pzVideoTV or {}).enabled then
            refresh(p)
            for _,camera in ipairs(p.cameras) do
                if PZVideoPower.on(camera) then p:selectCamera(camera);return end
            end
            p.unavailable=true;return
        end
        S.publish(p.tv,nil,p.playerNum)
        if link and link.tv==p.tv then S.disconnect();p:setVisible(true)
        elseif publicObject==p.tv and TVScreen.connectedTo(p.tv) then TVScreen.disconnect();publicObject=nil end
        p.unavailable=false;refresh(p)
    end)
    CamRecorderEscape.attach(panel,Screen.close)
    panel:addToUIManager()
    local saved=tv:getModData().pzVideoTV
    local camera=saved and saved.enabled and PZVideoFixtures.loaded[saved.cameraId]
    if camera and (not link or link.tv~=tv) then panel:selectCamera(camera) end
end

Events.OnPreUIDraw.Add(function() S.tick();S.publicTick() end)
Events.OnGameStart.Add(S.disconnect)
Events.OnFillWorldObjectContextMenu.Add(function(playerNum,context,objects,test)
    if test or not allowed() then return end
    local seen={}
    for _,object in ipairs(objects) do
        local sq=object:getSquare()
        if sq then local all=sq:getObjects();for i=0,all:size()-1 do
            local tv=all:get(i)
            if instanceof(tv,"IsoTelevision") and not seen[tv] and near(getSpecificPlayer(playerNum),sq,3) and tvOn(tv) then
                seen[tv]=true;publicTVs[tv]=true
                local cameras=S.candidates(tv,playerNum)
                if (tv:getModData().pzVideoTV or {}).enabled or link and link.tv==tv then
                    context:addOption(CamRecorderText("DisableCircuit"),tv,S.disconnectTV,playerNum)
                end
                if #cameras>0 or (tv:getModData().pzVideoTV or {}).enabled then
                    if link and link.tv==tv then
                        context:addOption(CamRecorderText("SurveillanceCircuit"),tv,S.open,playerNum)
                    else
                        local entry=context:addOption(CamRecorderText("SurveillanceCircuit"),tv,S.open,playerNum)
                        entry.notAvailable=not tvOn(tv)
                    end
                end
            end
        end end
    end
end)

Events.LoadGridsquare.Add(function(square)
    if not square or not VideoLab or isServer() or not VideoLab.worldProfile() then return end
    local objects=square:getObjects();for i=0,objects:size()-1 do local object=objects:get(i);if instanceof(object,"IsoTelevision") then publicTVs[object]=true end end
end)
Events.OnGameStart.Add(function() publicTVs={};publicObject=nil end)
