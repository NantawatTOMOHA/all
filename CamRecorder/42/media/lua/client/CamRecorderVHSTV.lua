require "CamRecorderAudio"
require "CamRecorderVHSSlot"
require "CamRecorderSecurityTV"
require "CamRecorderDeviceSkin"
require "CamRecorderPlayback"
require "CamRecorderEscape"
require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISModalDialog"
local S=CamRecorderVHSSlot
CamRecorderVHSTV={}
local V=CamRecorderVHSTV
local panel,link,pending,control
function V.connected() return link~=nil end
local Reader=ISPanel:derive("CamRecorderVHSReader")
local function text(es,en) return Translator and Translator.getLanguage():name()=="ES" and es or en end
local function clock(sec) sec=math.max(0,math.floor(sec or 0));return string.format("%02d:%02d",math.floor(sec/60),sec%60) end
local function shared(tv)
    local m=S.memory(tv);local p=CamRecorderScreens.state(tv,1)
    return S.connected(tv) and m and p and p.tvMedia and not p.socketId and p.memoryId==m.id and p or nil
end
local function transmitControl(c)
    c.sent=getTimestampMs();c.retry=nil
    sendClientCommand(getSpecificPlayer(c.playerNum),"CamRecorder","screen",c.args)
end
local function playback(p,operation,delta)
    local m=S.memory(p.tv);if (not m and operation~="disconnect") or pending or control or not CamRecorderTVInput.allows(p.tv,"vhs") then return end
    if operation~="connect" and operation~="disconnect" and not S.connected(p.tv) then return end
    local state=shared(p.tv)
    if operation=="toggle" then operation=state and state.playing and CamRecorderScreens.position(state)<state.duration and "pause" or "play" end
    local args=PZVideoRCASocket.packet({action="vhsPlayback",requestId=getRandomUUID(),memoryId=m and m.id,operation=operation,delta=delta,
        revision=CamRecorderScreens.revision(p.tv),ids=""},p.tv,p.tv:getSquare())
    if (operation=="play" or operation=="connect") and not state then args.ids=RecordingTransfer.tapeSourceIds(m.id,m.capacity) end
    control={tv=p.tv,playerNum=p.playerNum,args=args,at=getTimestampMs()};p.message=nil;transmitControl(control)
end
function V.stop()
    if link then
        if TVScreen.connectedTo(link.tv) then VideoPlayer.clear();TVScreen.disconnect() end
        if PZVideoRCA then PZVideoRCA.unsilence(link.tv) end
    end
    link=nil
end
local function action(tv,playerNum,kind,item,expectedMemory)
    if pending or not CamRecorderTVInput.allows(tv,"vhs") then return end
    if kind=="insert" and PZVideoRCASocket.get(tv) then return end
    local player=getSpecificPlayer(playerNum);if not S.near(tv,player,3) then return end
    local m=item and PZVideoMemoryItems.data(item) or S.memory(tv);if not m then return end
    if expectedMemory and m.id~=expectedMemory then return end
    local args=PZVideoRCASocket.packet({action=kind,requestId=getRandomUUID(),memoryId=m.id,itemId=item and item:getID()},tv,tv:getSquare())
    control=nil
    if kind~="insert" then V.stop() end
    if isClient() then
        pending={id=args.requestId,tv=tv,playerNum=playerNum,action=kind,memory=m,at=getTimestampMs()}
        sendClientCommand(player,"CamRecorder","vhsMemory",args)
    elseif kind=="format" then
        if VideoPlayer.load(m.id,m.capacity) then VideoPlayer.formatCard() end
    else S.slot(player,args,false) end
end
function Reader:close() self:setVisible(false);self:removeFromUIManager();if panel==self then panel=nil end end
local function start(p)
    if not S.connected(p.tv) then return false end
    local m=S.memory(p.tv);local data=p.tv:getDeviceData()
    if not CamRecorderTVInput.allows(p.tv,"vhs") or PZVideoRCASocket.get(p.tv) or not m or not data or not data:getIsTurnedOn() or data:isPlayingMedia() or FixedProbe.busy() then return false end
    if link and link.tv==p.tv and link.id==m.id and TVScreen.connectedTo(p.tv) and VideoPlayer.memoryId()==m.id then return true end
    if CamRecorderNet then
        CamRecorderNet.requestMemory(m.id)
        if CamRecorderNet.memorySyncing(m.id) then return false end
    end
    V.stop()
    if PZVideoPlaybackUI.visible() then return false end
    if PZVideoRCA and PZVideoRCA.connected() then PZVideoRCA.disconnect() end
    if PZVideoSecurityTV then if PZVideoSecurityTV.connected() then PZVideoSecurityTV.disconnect() end end
    if not VideoPlayer.load(m.id,m.capacity) or VideoPlayer.count()==0 then return false end
    if not TVScreen.connect(p.tv) then return false end
    if not VideoPlayer.select(0) then TVScreen.disconnect();return false end
    PZVideoRCA.silence(p.tv);link={tv=p.tv,id=m.id,playerNum=p.playerNum}
    return true
end
function Reader:verify(item)
    local data=self.tv:getDeviceData()
    return not pending and CamRecorderTVInput.allows(self.tv,"vhs") and not PZVideoRCASocket.get(self.tv) and not S.memory(self.tv) and item and item:getFullType()==S.itemType
        and not (data and (data:isPlayingMedia() or data.hasMedia and data:hasMedia()))
        and getSpecificPlayer(self.playerNum):getInventory():contains(item,true)
end
function Reader:insert(items)
    for _,item in ipairs(items) do
        if self:verify(item) then
            action(self.tv,self.playerNum,"insert",item)
            ISMouseDrag.dragging=nil;ISMouseDrag.draggingFocus=nil;return
        end
    end
end
function Reader:eject() action(self.tv,self.playerNum,"remove") end
function V.open(tv,playerNum)
    if not S.near(tv,getSpecificPlayer(playerNum),3) or not CamRecorderTVInput.allows(tv,"vhs") then return end
    if panel then panel:close() end
    PZVideoPlaybackUI.close()
    local sw,sh=getCore():getScreenWidth(),getCore():getScreenHeight()
    local layout=CamRecorderDeviceSkin.tvLayout(sw,sh)
    local px,xp=layout.pixel,layout.xPixel
    local w,h=layout.width,layout.height
    panel=Reader:new((sw-w)/2,(sh-h)/2,w,h);panel:initialise()
    panel.tv=tv;panel.playerNum=playerNum;panel.moveWithMouse=true;panel.background=false
    panel.layout={pixel=px,xPixel=xp,width=w,height=h,shellBounds=layout.shellBounds,shellSourceWidth=1672,shellSourceHeight=941,shell=getTexture("media/textures/CamRecorder/CctvTvShell.png"),atlas=getTexture("media/textures/CamRecorder/DeviceAtlas.png"),caps=getTexture("media/textures/CamRecorder/DeviceButtons.png")}
    panel.glass=PZVideoSecurityTV.glassLayout(px,xp)
    local function button(x,y,bw,label,fn)
        local b=ISButton:new(0,0,px(bw),px(40),label,panel,fn);b:initialise();panel:addChild(b)
        return CamRecorderDeviceSkin.button(panel.layout,b,x,y,bw,40)
    end
    local close=button(1196,12,39,"X",Reader.close);close.camcorderGlyph="close";close:setTitle("")
    panel.connectionButton=button(1019,244,199,"",function(p)
        local connected=S.connected(p.tv)
        if isClient() then playback(p,connected and "disconnect" or "connect");return end
        if not connected and not S.memory(p.tv) then return end
        p.tv:getModData().pzVideoVHSConnected=not connected;p.tv:transmitModData()
        if connected then V.stop() else start(p) end
    end)
    panel.connectionButton.camcorderTextSize=18
    panel.playButton=button(1019,296,94,"",function(p) if isClient() then playback(p,"toggle") elseif start(p) then VideoPlayer.toggle() end end);panel.playButton.camcorderGlyph="play";panel.playButton.tooltip=text("Reproducir / Pausar","Play / Pause")
    panel.stopButton=button(1124,296,94,"",function(p) if isClient() then playback(p,"stop") elseif link and link.tv==p.tv then V.stop() end end)
    panel.stopButton.camcorderGlyph="stop";panel.stopButton.tooltip="STOP"
    button(1019,346,94,"-10 S",function(p) if isClient() then playback(p,"seek",-10) elseif start(p) then VideoPlayer.seek(-10) end end)
    button(1124,346,94,"+10 S",function(p) if isClient() then playback(p,"seek",10) elseif start(p) then VideoPlayer.seek(10) end end)
    panel.slot=PZVideoPlaybackUI.readerSlot(panel,xp(1019),px(400),px(70),Reader.insert,Reader.eject,Reader.verify)
    panel.slot.camRecorderTypes={S.itemType};panel.slot.camRecorderTape=true
    panel.slot:setToolTip(true,text("Arrastra una cinta VHS aquí. Clic derecho para insertar o expulsar.","Drop a VHS tape here. Right-click to insert or eject."))
    panel.slot.toolTipTextLocked=text("Esperando al servidor","Waiting for server")
    local eject=button(1118,414,46,"",Reader.eject);eject.camcorderGlyph="eject";eject.tooltip=text("Expulsar VHS","Eject VHS")
    panel.ejectButton=eject
    local erase=button(1172,414,46,"",function(p)
        local tape=S.memory(p.tv);if not tape then return end
        local expected=tape.id
        local dialog=ISModalDialog:new(0,0,380,135,text("¿Borrar toda la grabación de esta cinta?","Erase the entire recording on this tape?"),true,p,function(owner,b) if b.internal=="YES" then action(owner.tv,owner.playerNum,"format",nil,expected) end end,p.playerNum)
        dialog:initialise();CamRecorderEscape.attach(dialog,CamRecorderEscape.cancelDialog);dialog:addToUIManager()
    end)
    erase.camcorderGlyph="trash";erase.tooltip=text("Borrar cinta","Erase tape");panel.eraseButton=erase
    CamRecorderEscape.attach(panel,Reader.close);panel:addToUIManager()
    local m=S.memory(tv);if isClient() then CamRecorderScreens.observe(tv,playerNum) elseif m and CamRecorderNet then CamRecorderNet.requestMemory(m.id) end
end
function Reader:prerender()
    ISPanel.prerender(self)
    if not S.near(self.tv,getSpecificPlayer(self.playerNum),3) or not CamRecorderTVInput.allows(self.tv,"vhs") then self:close();return end
    local px,xp=self.layout.pixel,self.layout.xPixel;local skin=CamRecorderDeviceSkin
    skin.drawShell(self,self.layout)
    local image=link and link.tv==self.tv and VideoPlayer.texture()
    local state=isClient() and shared(self.tv)
    local device=self.tv:getDeviceData();local on=device and device:getIsTurnedOn() and not device:isPlayingMedia()
    if isClient() and state and on then local key=CamRecorderScreens.displayKey(self.tv,1);image=key and SharedScreenPlayer.texture(key) end
    PZVideoSecurityTV.drawGlass(self,image)
    skin.centerText(self,"CAMRECORDER / VHS",xp(410),px(21),xp(410+(417))-xp(410),math.max(10,px(15)),.90,.88,.78)
    if not image then PZVideoPlaybackUI.text(self,text("Inserta una cinta y conecta la entrada VHS.","Insert a tape and connect the VHS input."),xp(95),px(350),xp(95+(800))-xp(95),"dim") end
    local m=S.memory(self.tv)
    local connected=S.connected(self.tv)
    self.connectionButton:setTitle(text(connected and "Desconectar" or "Conectar VHS",connected and "Disconnect" or "Connect VHS"))
    self.connectionButton:setEnable(not pending and not control and (connected or m~=nil))
    self.stopButton:setEnable(connected and m~=nil and not pending and not control)
    self.playButton:setEnable(connected and m~=nil and on and not pending and not control)
    local playing=isClient() and state and state.playing and CamRecorderScreens.position(state)<state.duration or not isClient() and link and link.tv==self.tv and VideoPlayer.playing()
    self.playButton.camcorderGlyph=playing and "pause" or "play"
    skin.centerText(self,"VHS",xp(1019),px(474),xp(1019+(70))-xp(1019),math.max(10,px(14)),.70,.72,.64)
    self.slot.boxOccupied=m~=nil
    self.slot.storedItemTex=m and getTexture(PZVideoMemoryItems.textureFor(S.capacity)) or nil
    self.slot.isLocked=pending~=nil
    self.ejectButton:setEnable(m~=nil and not pending)
    self.eraseButton:setEnable(m~=nil and not pending)
    local at=link and link.tv==self.tv and VideoPlayer.time() or 0
    local duration=link and link.tv==self.tv and VideoPlayer.duration() or 0
    if isClient() then at=CamRecorderScreens.position(state);duration=state and state.duration or 0 end
    local function display(value,y,size) skin.centerText(self,value,xp(1021),px(y),px(186),math.max(10,px(size)),.68,.84,.48) end
    display("VHS / SP",104,24)
    display(m and (m.name or "VHS / 1:30") or text("Sin cinta","No tape"),143,14)
    display(clock(at).." / "..clock(duration),174,15)
    if pending or control and control.tv==self.tv or state and on and not image then display(text("Cargando...","Loading..."),205,14)
    elseif self.message then display(self.message,205,14)
    elseif state then display(state.stopped and "STOP" or playing and "PLAY" or at>=duration and "END" or "PAUSE",205,14) end
end
Events.OnServerCommand.Add(function(module,cmd,args)
    if module=="CamRecorder" and cmd=="screenState" then
        if panel and panel.tv:getModData().pzVideoDisplayId==args.screenId then panel.message=nil end
        if control and control.tv:getModData().pzVideoDisplayId==args.screenId and CamRecorderScreens.revision(control.tv)~=control.args.revision then control=nil end
        return
    end
    if module~="CamRecorder" or cmd~="vhsPlaybackResult" or not control or control.args.requestId~=args.requestId then return end
    if args.reason=="not_uploaded" then
        if args.missingIds then CamRecorderNet.requestTVUploads(args.missingIds) end
        control.retry=getTimestampMs()+2000;return
    end
    if panel and panel.tv==control.tv and not args.success then
        panel.message=args.reason=="empty_tape" and text("Cinta vacía","Empty tape") or args.reason=="state_changed" and text("Estado actualizado","State updated") or text("No disponible","Unavailable")
    end
    control=nil
end)
Events.OnServerCommand.Add(function(module,cmd,args)
    if module~="CamRecorder" or cmd~="vhsMemoryResult" or not pending or pending.id~=args.requestId then return end
    if args.success and pending.action=="format" then
        VideoPlayer.load(pending.memory.id,pending.memory.capacity);VideoPlayer.formatCard()
        CamRecorderNet.requestMemory(pending.memory.id)
    end
    if args.success and pending.action=="remove" then CamRecorderNet.restoreReturnedMemory(pending.playerNum,args.cardItemId,args.returnedMemory) end
    if not args.success then print("[CamRecorder VHS] "..tostring(args.reason)) end
    pending=nil
end)
Events.OnFillWorldObjectContextMenu.Add(function(playerNum,context,objects,test)
    if test then return end
    local seen={};local player=getSpecificPlayer(playerNum)
    for _,object in ipairs(objects) do
        local q=object:getSquare();local all=q and q:getObjects()
        if all then for i=0,all:size()-1 do local tv=all:get(i)
            if not seen[tv] and instanceof(tv,"IsoTelevision") and S.near(tv,player,3) and CamRecorderTVInput.allows(tv,"vhs") then
                seen[tv]=true;context:addOption(text("VHS grabable — opciones","Recorded VHS — options"),tv,V.open,playerNum)
            end
        end end
    end
end)
Events.OnPreUIDraw.Add(function()
    if pending and getTimestampMs()-pending.at>10000 then pending=nil end
    if control then
        local m=S.memory(control.tv);local now=getTimestampMs()
        if (control.args.operation~="disconnect" and (not m or m.id~=control.args.memoryId)) or not S.near(control.tv,getSpecificPlayer(control.playerNum),3) or CamRecorderScreens.revision(control.tv)~=control.args.revision then control=nil
        elseif now-control.at>300000 or not control.retry and now-control.sent>10000 then
            CamRecorderScreens.observe(control.tv,control.playerNum);if panel and panel.tv==control.tv then panel.message=text("Sin respuesta","No response") end;control=nil
        elseif control.retry and now>=control.retry then transmitControl(control) end
    end
    if isClient() then return end
    if not link then return end
    local m=S.memory(link.tv);local data=link.tv:getDeviceData()
    if not S.connected(link.tv) or not m or m.id~=link.id or not data or not data:getIsTurnedOn() or data:isPlayingMedia() or not TVScreen.connectedTo(link.tv) or VideoPlayer.memoryId()~=link.id then V.stop();return end
    local near=S.near(link.tv,getSpecificPlayer(link.playerNum),CamRecorderConsole and CamRecorderConsole.displayRange() or 6)
    TVScreen.setRecordedInRange(near)
    if near then
        if link.resume then link.resume=nil;VideoPlayer.toggle() end
        CamRecorderAudio.update(VideoPlayer,link.tv,link.playerNum,true)
        PZVideoRCA.silence(link.tv)
        VideoPlayer.tick()
        if CamRecorderScreens then CamRecorderScreens.publishTV(link.tv,nil,link.playerNum,link) end
    elseif VideoPlayer.playing() then VideoPlayer.toggle();link.resume=true end
end)
Events.OnGameStart.Add(function() V.stop();pending=nil;control=nil end)

