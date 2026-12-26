require "CamRecorderAudio"
require "CamRecorderDeviceSkin"
require "CamRecorderZoomSlider"
require "CamRecorderEscape"
require "ISUI/ISModalDialog"

CamRecorderCctvUI={}
local UI=CamRecorderCctvUI
local Skin=CamRecorderDeviceSkin
local artRoot="media/textures/CamRecorder/"
local reader
local tabs=setmetatable({},{__mode="k"})
local pending={}
local replies={}

local function updateWorldPlayback(session,object)
    if not ConsoleScreen3D or not ConsoleScreen3D.setPlayback then return end
    ConsoleScreen3D.setPlayback(object)
    local ready=object~=nil and ConsoleScreen3D.playbackReady(object)
    if ready~=session.worldReady or object~=session.worldTarget then
        session.worldReady=ready;session.worldTarget=object
        if session.computer.invalidateRenderChunkLevel then session.computer:invalidateRenderChunkLevel(256) end
    end
end

function UI.releaseReader()
    if not reader then return end
    updateWorldPlayback(reader,nil)
    ConsolePlayer.clear()
    reader=nil
end

function UI.resetReader()
    UI.releaseReader()
    tabs=setmetatable({},{__mode="k"});pending={};replies={}
end

local function ensureReader(computer,playerNum)
    local player=getSpecificPlayer(playerNum)
    if not CamRecorderConsole.canRead(computer,player) then return end
    local card=CamRecorderConsole.memory(computer)
    if reader and reader.computer==computer and reader.data.id==card.id then return reader end
    UI.releaseReader()
    reader={computer=computer,playerNum=playerNum,data=card,revision=-1,index=0,libraryRevision=0}
    return reader
end

function UI.tickReader()
    if not reader then return end
    local pc=reader.computer
    local square=CamRecorderConsole.square(pc)
    local data=square and CamRecorderConsole.memory(pc)
    if not data or data.id~=reader.data.id or not CamRecorderConsole.enabled(pc)
        or not (square:haveElectricity() or square:hasGridPower()) then UI.releaseReader();return end
    local player=getSpecificPlayer(reader.playerNum)
    local inRange=CamRecorderConsole.canRead(pc,player,CamRecorderConsole.displayRange())
    if not inRange then
        if ConsolePlayer.playing() then ConsolePlayer.toggle();reader.resume=true end
        updateWorldPlayback(reader,nil)
        return
    end
    if reader.resume then reader.resume=nil;ConsolePlayer.toggle() end
    if CamRecorderNet and CamRecorderNet.requestMemory then CamRecorderNet.requestMemory(data.id,pc,reader.playerNum) end
    local revision=CamRecorderNet and CamRecorderNet.mediaRevision and CamRecorderNet.mediaRevision[data.id] or 0
    if revision~=reader.revision and ConsolePlayer.duration()==0 then
        ConsolePlayer.load(data.id,data.capacity)
        reader.revision=revision;reader.index=0;reader.libraryRevision=reader.libraryRevision+1
    end
    updateWorldPlayback(reader,ConsolePlayer.duration()>0 and pc or nil)
    CamRecorderAudio.update(ConsolePlayer,pc,reader.playerNum,true)
    ConsolePlayer.tick()
end

local function setReader(panel,T,open)
    if open and not CamRecorderConsole.canUse(panel.computer,getSpecificPlayer(panel.playerNum)) then return end
    tabs[panel.computer]=open
    panel.readerOpen=open
    if open and ConsolePlayer then ensureReader(panel.computer,panel.playerNum);UI.tickReader() end
    T.syncWorld()
end

local function busy(computer)
    local entry=pending[computer]
    if entry and getTimestampMs()-entry.at>10000 then
        pending[computer]=nil;replies[entry.id]=nil;entry=nil
    end
    return entry~=nil
end

local function request(panel,action,memory,card,ids,drag)
    local computer=panel.computer
    if busy(computer) then return false end
    local id=getRandomUUID()
    local args={requestId=id,action=action,memoryId=memory.id,cardItemId=card and card:getID(),ids=ids}
    pending[computer]={id=id,at=getTimestampMs()}
    replies[id]={panel=panel,computer=computer,action=action,data=memory,ids=ids,drag=drag}
    sendClientCommand(getSpecificPlayer(panel.playerNum),"CamRecorder","consoleMemory",CamRecorderConsole.packet(args,computer))
    return true
end

function UI.invalidateErased(memory,ids)
    if not reader or reader.data.id~=memory then return end
    local selected=ConsolePlayer.sourceIds()
    for id in selected:gmatch("[^,]+") do
        if ids[id] then UI.releaseReader();return end
    end
end

function UI.memoryResult(args)
    local entry=replies[args.requestId]
    if not entry then return end
    replies[args.requestId]=nil;pending[entry.computer]=nil
    if not args.success then entry.panel.readerNotice=CamRecorderText("MemoryServerRejected");return end
    if entry.action=="delete" or entry.action=="format" then
        if reader and reader.data.id==entry.data.id then UI.releaseReader() end
        local ok=CamRecorderNet.applyConsoleErase(entry.data.id,entry.data.capacity,entry.ids or "",entry.action=="format")
        entry.panel.readerNotice=CamRecorderText(entry.action=="format" and (ok and "DeviceFormatted" or "DeviceFormatFailed")
            or (ok and "DeviceDeleted" or "DeviceDeleteFailed"))
    else
        CamRecorderConsole.setMemory(entry.computer,args.memory)
        if entry.action=="remove" and reader and reader.computer==entry.computer then UI.releaseReader() end
        if entry.drag and args.cardItemId then CamRecorderNet.queueReturnedMemory(entry.panel.playerNum,args.cardItemId) end
    end
end

local function insertCard(panel,items)
    local computer=panel.computer
    local player=getSpecificPlayer(panel.playerNum)
    if not CamRecorderConsole.canUse(computer,player) or CamRecorderConsole.memory(computer) then return end
    for _,item in ipairs(items) do
        if PZVideoMemoryItems.isCard(item) and player:getInventory():contains(item,true) then
            local ok
            if isClient() then ok=request(panel,"insert",PZVideoMemoryItems.data(item),item)
            else ok=PZVideoMemoryItems.insertConsole(computer,item,player) end
            if ok then ISMouseDrag.dragging=nil;ISMouseDrag.draggingFocus=nil;panel.readerNotice=nil end
            return
        end
    end
end

local function ejectCard(panel,drag)
    local computer=panel.computer
    local player=getSpecificPlayer(panel.playerNum)
    if not CamRecorderConsole.canRead(computer,player) then return end
    if isClient() then request(panel,"remove",CamRecorderConsole.memory(computer),nil,nil,drag);return end
    local item=PZVideoMemoryItems.removeConsole(computer,player)
    if item and reader and reader.computer==computer then UI.releaseReader() end
    if item and drag then ISMouseDrag.dragging={item};ISMouseDrag.draggingFocus=panel.readerSlot end
end

local function erase(panel,action)
    local computer=panel.computer
    local player=getSpecificPlayer(panel.playerNum)
    if not reader or reader.computer~=computer or not CamRecorderConsole.canRead(computer,player) or busy(computer) then return end
    local memory=reader.data
    local ids=action=="delete" and ConsolePlayer.sourceIds() or ""
    if action=="delete" and ids=="" then return end
    local dialog=ISModalDialog:new(0,0,390,130,CamRecorderText(action=="format" and "DeviceFormatConfirm" or "DeviceDeleteConfirm"),
        true,panel,function(p,button)
            if button.internal~="YES" or not reader or reader.data.id~=memory.id or reader.computer~=computer
                or not CamRecorderConsole.canRead(computer,player) then return end
            if isClient() then request(p,action,memory,nil,ids);return end
            UI.releaseReader()
            local ok=RecordingTransfer.eraseCard(memory.id,memory.capacity,ids,action=="format")
            p.readerNotice=CamRecorderText(action=="format" and (ok and "DeviceFormatted" or "DeviceFormatFailed")
                or (ok and "DeviceDeleted" or "DeviceDeleteFailed"))
        end,panel.playerNum)
    dialog:initialise();CamRecorderEscape.attach(dialog,CamRecorderEscape.cancelDialog);dialog:addToUIManager()
end

local pcExtra=844*3/4-475
local function makeReader(panel,button,px)
    local U=PZVideoPlaybackUI
    local list=ISScrollingListBox:new(px(881),px(98),px(367),px(526+pcExtra))
    list:initialise();list.itemheight=px(39);list.font=UIFont.Small
    list.backgroundColor={r=.93,g=.93,b=.93,a=1}
    list:setOnMouseDownFunction(panel,function(p,index)
        if not busy(p.computer) and ensureReader(p.computer,p.playerNum) and ConsolePlayer.select(index) then reader.index=index+1 end
    end)
    function list:doDrawItem(y,item)
        local selected=self.selected==item.index
        item.height=self.itemheight
        self:drawRect(0,y,self.width,item.height,1,selected and .035 or .93,selected and .065 or .93,selected and .38 or .93)
        local value=U.fit(item.text,self.width-px(22),UIFont.Small)
        local c=selected and .98 or .10
        self:drawText(value,px(9),y+px(9),c,c,c,1,UIFont.Small)
        self:drawRect(0,y+item.height-1,self.width,1,.50,.57,.58,.61)
        return y+item.height
    end
    panel.readerList=list;panel:addChild(list)
    panel.readerSlot=U.readerSlot(panel,px(898),px(680+pcExtra),px(53),insertCard,function(p) ejectCard(p,false) end,function(p,item)
        local player=getSpecificPlayer(p.playerNum)
        return not busy(p.computer) and CamRecorderConsole.canUse(p.computer,player) and not CamRecorderConsole.memory(p.computer)
            and PZVideoMemoryItems.isCard(item) and player:getInventory():contains(item,true)
    end)
    panel.eject=ejectCard
    panel.readerEject=button({1143,688,92,32},CamRecorderText("DeviceEject"),function(p) ejectCard(p,false) end)
    panel.readerDelete=button({895,636,158,32},CamRecorderText("DeviceDelete"),function(p) erase(p,"delete") end)
    panel.readerFormat=button({1065,636,169,32},CamRecorderText("DeviceFormat"),function(p) erase(p,"format") end)
    panel.readerSeek=U.readerSeek(panel,px(29),px(617+pcExtra),px(655),px(29),ConsolePlayer)
    local play=button({134,671,127,38},CamRecorderText("DevicePlay"),function() ConsolePlayer.toggle() end)
    panel.readerPlay=play
    panel.readerTransport={
        button({30,671,91,38},"-10 s",function() ConsolePlayer.seek(-10) end),
        play,
        button({275,671,127,38},CamRecorderText("DeviceStop"),function() ConsolePlayer.stop();if reader then reader.index=0 end end),
        button({416,671,91,38},"+10 s",function() ConsolePlayer.seek(10) end)
    }
    panel.readerWidgets={list,panel.readerSlot,panel.readerEject,panel.readerSeek,panel.readerDelete,panel.readerFormat}
    for _,widget in ipairs(panel.readerTransport) do panel.readerWidgets[#panel.readerWidgets+1]=widget end
    for _,widget in ipairs(panel.readerWidgets) do widget:setVisible(false) end
end
local rack={
    monitor={asset="CctvMonitorShell.png",w=1586,h=1313,title={550,65,490},close={1454,55,45,45},power={1400,55,45,45},
        bands={{146,146},{299,459.5625},{120,120},{301,461.5625},{126,126}},
        screens={{135,147,611,458.25},{841,147,611,458.25},{135,726.5625,611,458.25},{841,726.5625,611,458.25}},
        labels={{174,650.5625,204},{888,650.5625,195},{174,1235.125,204},{888,1235.125,195}},
        assign={{522,644.5625,195,33},{1250,644.5625,197,33},{522,1227.125,195,34},{1250,1227.125,197,34}},
        leds={{105,139,13},{1482,139,13},{105,719.5625,13},{1482,719.5625,13}},
        screws={{81,76},{1509,76},{82,654.5625},{1505,654.5625},{82,1247.125},{1505,1247.125},{793,662.5625},{793,1243.125}}},
    terminal={asset="CctvTerminalShell.png",w=1922,h=1011.1875,title={580,53,762},close={1761,44,51,51},power={1691,44,52,51},
        bands={{169,169},{374,567.1875},{275,275}},
        screens={{144,170,753,564.75},{1022,170,753,564.75}},
        labels={{164,840.1875,496},{1053,840.1875,496}},
        assign={{722,823.1875,166,80},{1608,823.1875,166,80}},
        leds={{960,273,20},{960,495,20}}}
}

local function rect(px,s)
    return {x=px(s[1]),y=px(s[2]),w=px(s[3]),h=px(s[4])}
end

local function caption(slot,name)
    return string.format("CH %02d  %s",slot,name)
end

local function frame(panel,x,y,w,h,raised)
    panel:drawRect(x,y,w,h,1,.75,.75,.75)
    local a,b=raised and .99 or .34,raised and .34 or .99
    panel:drawRect(x,y,w,2,1,a,a,a);panel:drawRect(x,y,2,h,1,a,a,a)
    panel:drawRect(x,y+h-2,w,2,1,b,b,b);panel:drawRect(x+w-2,y,2,h,1,b,b,b)
end

local function pcText(panel,value,x,y,w,bright,font,disabled)
    local c=disabled and .35 or bright and 1 or .08
    panel:drawText(PZVideoPlaybackUI.fit(value,w,font),x,y,c,c,c,1,font or UIFont.Small)
end

local function winButton(button)
    local enabled=button.enable~=false
    frame(button,0,0,button.width,button.height,not button.pressed or not enabled)
    if button.mouseOver and enabled then button:drawRectBorder(3,3,button.width-6,button.height-6,1,.30,.30,.30) end
    local label=button.title or ""
    if button.consoleLabelKey then
        button.tooltip=label
        label=CamRecorderText(button.consoleLabelKey)
    end
    if button.consolePower then
        local size=math.max(12,math.floor(button.height*.62))
        local x,y=math.floor((button.width-size)/2),math.floor((button.height-size)/2)
        Skin.icon(button,button.consoleAtlas,"power",x,y,size,1,button.consoleLit and .03 or .30,button.consoleLit and .38 or .30,.12)
        return
    elseif button.consoleRecord then
        local size=math.max(12,math.floor(button.height*.60))
        Skin.icon(button,button.consoleAtlas,button.consoleRecord,math.floor((button.width-size)/2),math.floor((button.height-size)/2),size,1,enabled and .8 or .4,.12,.10)
        return
    elseif button.consoleChecked~=nil then
        local y=math.floor((button.height-14)/2)
        frame(button,7,y,14,14,false)
        if button.consoleChecked then button:drawText("X",9,y-1,.09,.09,.09,1,UIFont.Small) end
        pcText(button,label,27,y-1,button.width-31,false,nil,not enabled)
        return
    elseif button.consoleArrow then
        local x,y=math.floor(button.width/2),math.floor(button.height/2)
        local dx,dy=button.consoleArrow[1],button.consoleArrow[2]
        local shade=enabled and .08 or .52
        local alpha=1
        for depth=0,5 do
            local spread=depth*2+1
            if dx~=0 then button:drawRect(x+dx*(5-depth),y-depth,1,spread,alpha,shade,shade,shade)
            else button:drawRect(x-depth,y+dy*(5-depth),spread,1,alpha,shade,shade,shade) end
        end
        if dx~=0 then button:drawRect(x+(dx>0 and -5 or 0),y-2,6,5,alpha,shade,shade,shade)
        else button:drawRect(x-2,y+(dy>0 and -5 or 0),5,6,alpha,shade,shade,shade) end
        return
    end
    local width=getTextManager():MeasureStringX(UIFont.Small,label)
    pcText(button,label,math.max(4,math.floor((button.width-width)/2)),math.floor((button.height-14)/2),button.width-8,false,nil,not enabled)
end

local function box(panel,px,x,y,w,h,label)
    panel:drawRectBorder(px(x),px(y),px(w),px(h),1,.39,.39,.39)
    panel:drawRectBorder(px(x+1),px(y+1),px(w-2),px(h-2),1,.95,.95,.95)
    local width=getTextManager():MeasureStringX(UIFont.Small,label)+12
    panel:drawRect(px(x+9),px(y)-6,width,15,1,.75,.75,.75)
    pcText(panel,label,px(x+9)+6,px(y)-7,px(w-20))
end

function UI.install(Panel,T)
    function Panel:valid()
        if self.computer then return CamRecorderConsole.available(self.computer,getSpecificPlayer(self.playerNum)) end
        return T.canReach(self.origin,self.playerNum) and (T.canUse(self.origin,self.playerNum) or T.canConfigure(self.origin,self.playerNum))
    end

    function Panel:selectFeed(feed)
        self.terminal=feed.object;self.selectedSlot=feed.slot;self.slotCount=self.computer and CamRecorderConsole.maxCameras or T.slotsFor(feed.object)
        if self.channels then self.channels.selected=feed.row end
        T.syncWorld()
    end

    function Panel:refreshFeeds()
        if not self.computer then return end
        local group,feeds={},{}
        local selected
        local on=CamRecorderConsole.enabled(self.computer)
        local equipment=on and T.nearbyEquipment(self.playerNum,self.computer,true) or {}
        for _,device in ipairs(equipment) do
            if CamRecorderConsole.linked(self.computer,device.object) then group[#group+1]=device.object end
        end
        local assignments=CamRecorderConsole.cameras(self.computer).assignments
        for slot=1,on and CamRecorderConsole.maxCameras or 0 do
            local id=assignments[slot]
            if id then
                feeds[#feeds+1]={object=self.computer,slot=slot,id=id,row=#feeds+1}
                if self.terminal==self.computer and self.selectedSlot==slot then selected=#feeds end
            end
        end
        local changed=#feeds~=#self.feeds
        if not changed then
            for i,feed in ipairs(feeds) do
                if feed.slot~=self.feeds[i].slot or feed.id~=self.feeds[i].id then changed=true;break end
            end
        end
        self.group=group
        if not changed then return end
        self.feeds=feeds;self.channels:clear()
        local top=0
        for _,feed in ipairs(feeds) do
            local item=self.channels:addItem("CH "..feed.slot,feed)
            feed.top=top
            feed.height=self.channels.itemheight
            item.height=feed.height
            top=top+feed.height
        end
        self.channels:setScrollHeight(top)
        selected=selected or (#feeds>0 and 1 or 0)
        self.channels.selected=selected
        local feed=feeds[selected]
        self.terminal=feed and feed.object
        self.selectedSlot=feed and feed.slot or 1
        self.slotCount=feed and CamRecorderConsole.maxCameras or 0
    end

    function Panel:feed(object,slot)
        local settings=T.data(object)
        local id=settings.assignments[slot]
        local camera=T.loadedCamera(id)
        local info=camera and CamRecorderAccess and CamRecorderAccess.status(camera,self.playerNum)
        local source=camera and PZVideoFixtures.position(camera)
        local square=object and object:getSquare()
        local inRange=not self.computer or source and square
            and (source.x-square:getX()-.5)^2+(source.y-square:getY()-.5)^2<=1600
        local visible=camera and inRange and PZVideoPower.on(camera)
            and (not CamRecorderAccess or info and info.view and CamRecorderAccess.linked(object,info.circuit))
        local hasPower=T.powered(object)
        local name=not id and CamRecorderText("Unassigned") or not visible and CamRecorderText(camera and "AccessRestricted" or "CameraUnavailable")
            or T.cameraName(camera,slot)
        return visible and hasPower and id or nil,name,hasPower and visible and settings.alarmVisual~=false
            and CamRecorderMotion and CamRecorderMotion.active(id),id~=nil,hasPower
    end

    function Panel:demand()
        local result,seen={},{}
        local function add(feed)
            if not feed or #result>=8 then return end
            local id=self:feed(feed.object,feed.slot)
            if id and not seen[id] then result[#result+1]=feed;seen[id]=true end
        end
        if self.computer then
            if self.readerOpen then return result end
            local list=self.channels
            local top=-(list.getYScroll and list:getYScroll() or 0)
            add(self.feeds[list.selected])
            for _,feed in ipairs(self.feeds) do
                if feed.top+feed.height>top and feed.top<top+list.height then add(feed) end
            end
        elseif self.expanded then add(self.feeds[self.selectedSlot])
        else for _,feed in ipairs(self.feeds) do add(feed) end end
        return result
    end

    function Panel:picture(object,slot,screen,keepGlass,fullSize)
        local id,name,alarm,assigned,hasPower=self:feed(object,slot)
        local key=id and not self.computer and CamRecorderScreens and CamRecorderScreens.displayKey(object,slot) or id
        local texture
        if key and CameraFrameCache then
            local lookup=fullSize and key==id and CameraFrameCache.focusedTexture or CameraFrameCache.texture
            texture=lookup(key)
        end
        local x,y,w,h=screen.x,screen.y,screen.w,screen.h
        if not keepGlass then self:drawRect(x,y,w,h,1,.025,.027,.025) end
        if texture then
            local width=math.min(w,h*4/3)
            local height=width*3/4
            self:drawTextureScaled(texture,x+(w-width)/2,y+(h-height)/2,width,height,1,1,1,1)
        else
            local status=not hasPower and (T.data(object).enabled==false and "TerminalOff" or "NoPower")
                or not assigned and "Unassigned" or not id and "CameraUnavailable" or "WaitingImage"
            PZVideoPlaybackUI.text(self,CamRecorderText(status),x+12,y+math.floor(h/2)-7,w-24,"dim")
        end
        return name,alarm
    end

    function Panel:openAssignment(object,slot,button)
        if not self:valid() or not T.powered(object) or not T.canReach(object,self.playerNum,self.computer) then return end
        local menu=ISContextMenu.get(self.playerNum,self:getAbsoluteX()+button.x,self:getAbsoluteY()+button.y+button.height)
        local current=T.data(object).assignments[slot]
        for i,camera in ipairs(T.candidates(object,self.playerNum)) do
            local name=T.cameraName(camera,i)
            local selected=camera:getModData().pzVideoCamera.id==current
            local option=menu:addOption(selected and ("* "..name) or name,self,function(p) p:assign(camera,object,slot) end)
            option.notAvailable=selected
        end
        if #menu.options==0 then menu:addOption(CamRecorderText("NoLoadedCameras")).notAvailable=true end
        if current then menu:addOption(CamRecorderText("ClearChannel"),self,function(p) p:clearSlot(object,slot) end) end
    end

    function Panel:connectCamera(camera,enabled,id)
        local pc=self.computer
        if not pc or not CamRecorderConsole.canUse(pc,getSpecificPlayer(self.playerNum)) then return end
        id=id or camera and camera:getModData().pzVideoCamera.id
        if not id then return end
        if enabled and CamRecorderAccess and not CamRecorderAccess.ensureLink(pc,camera,self.playerNum,function()
            if self:getIsVisible() then self:connectCamera(camera,true,id) end
        end) then return end
        if isClient() then
            local sq=camera and camera.pzObject and camera.pzObject:getSquare()
            sendClientCommand(getSpecificPlayer(self.playerNum),"CamRecorder","consoleCamera",CamRecorderConsole.packet({
                cameraId=id,enabled=enabled,cx=sq and sq:getX(),cy=sq and sq:getY(),cz=sq and sq:getZ()
            },pc))
        else CamRecorderConsole.bindCamera(pc,id,enabled);T.syncWorld() end
    end

    function Panel:cameraMenu()
        local button=self.assignSelected
        local menu=ISContextMenu.get(self.playerNum,self:getAbsoluteX()+button.x,self:getAbsoluteY()+button.y+button.height)
        for i,camera in ipairs(T.candidates(self.computer,self.playerNum)) do
            local id=camera:getModData().pzVideoCamera.id
            if not CamRecorderConsole.cameraSlot(self.computer,id) then
                menu:addOption(CamRecorderText("ConsoleConnectCamera",T.cameraName(camera,i)),self,function(p) p:connectCamera(camera,true) end)
            end
        end
        local feed=self.feeds[self.channels.selected]
        if feed then
            menu:addOption(CamRecorderText("ConsoleDisconnectCamera"),self,function(p) p:connectCamera(nil,false,feed.id) end)
        end
        if #menu.options==0 then menu:addOption(CamRecorderText("NoLoadedCameras")).notAvailable=true end
    end

    function Panel:equipment()
        local button=self.equipmentButton
        local menu=ISContextMenu.get(self.playerNum,self:getAbsoluteX()+button.x,self:getAbsoluteY()+button.y+button.height)
        local devices=T.nearbyEquipment(self.playerNum,self.computer)
        for _,device in ipairs(devices) do
            local object=device.object
            local linked=CamRecorderConsole.linked(self.computer,object)
            local kind=CamRecorderText(device.slots==2 and "SecurityTerminal" or "SecurityMonitor")
            local label=CamRecorderText(linked and "ConsoleUnlink" or "ConsoleLink",kind,device.x,device.y)
            local option=menu:addOption(label,self,function(p) T.setOption(object,p.playerNum,"consoleLink",not linked,false,p.computer) end)
            option.notAvailable=not T.canConfigure(object,self.playerNum,self.computer,true)
        end
        if #devices==0 then menu:addOption(CamRecorderText("NoNearbyEquipment")).notAvailable=true end
    end

    function Panel:groupOptionEnabled(key)
        for _,object in ipairs(self.group) do if T.data(object)[key]~=false then return true end end
        return false
    end

    function Panel:canConfigureGroup()
        if #self.group==0 then return false end
        for _,object in ipairs(self.group) do if not T.canConfigure(object,self.playerNum,self.computer) then return false end end
        return true
    end

    function Panel:toggleGroupOption(key)
        self:refreshFeeds()
        if not self:canConfigureGroup() then return end
        local enabled=not self:groupOptionEnabled(key)
        if isClient() then
            T.setOption(self.group[1],self.playerNum,key,enabled,true,self.computer)
        else
            for _,object in ipairs(self.group) do T.setOption(object,self.playerNum,key,enabled,true,self.computer) end
        end
        T.syncWorld()
    end

    function Panel:canConfigureCameras()
        for _,feed in ipairs(self.feeds) do
            if T.canAim(feed.object,feed.slot,self.playerNum,self.computer,true) then return true end
        end
        return false
    end

    function Panel:setAllAlarms(enabled)
        self:refreshFeeds()
        for _,feed in ipairs(self.feeds) do
            local valid,camera=T.canAim(feed.object,feed.slot,self.playerNum,self.computer,true)
            local d=valid and camera:getModData().pzVideoCamera
            if d and d.motionSensor and (d.motionEnabled~=false)~=enabled then
                T.motion(feed.object,feed.slot,self.playerNum,enabled and "on" or "off",self.computer)
            end
        end
    end

    function Panel:remoteAim(yaw,pitch,action,zoom)
        if self.terminal then T.aim(self.terminal,self.selectedSlot,yaw,pitch,self.playerNum,action,zoom,self.computer) end
    end

    local function hit(r,x,y) return x>=r.x and x<r.x+r.w and y>=r.y and y<r.y+r.h end
    function Panel:setExpanded(enabled)
        local L=self.layout
        local px,spec=L.pixel,L.spec
        self.expanded=enabled
        if enabled then
            L.savedX,L.savedY=self.x,self.y
            local videoH=math.floor(math.min(self.height-px(134),(self.width-px(54))*3/4))
            local videoW=math.floor(videoH*4/3+.5)
            self.focusRect={x=px(22),y=px(62),w=videoW,h=videoH}
            local w,h=videoW+px(44),videoH+px(120)
            self:setX(self.x+math.floor((self.width-w)/2));self:setY(self.y+math.floor((self.height-h)/2))
            self:setWidth(w);self:setHeight(h)
            self.options.enabled:setX(w-px(126));self.options.enabled:setY(px(10))
            self.closeControl:setX(w-px(68));self.closeControl:setY(px(10))
        else
            self:setX(L.savedX);self:setY(L.savedY)
            self:setWidth(px(spec.w));self:setHeight(px(spec.h))
            Skin.place(L,self.options.enabled,spec.power[1],spec.power[2],spec.power[3],spec.power[4])
            Skin.place(L,self.closeControl,spec.close[1],spec.close[2],spec.close[3],spec.close[4])
        end
        for _,button in ipairs(self.assignButtons) do button:setVisible(not enabled) end
    end
    function Panel:onMouseDown(x,y)
        if not self.computer then
            if self.expanded and y>=self.focusRect.y then
                self:setExpanded(false);T.syncWorld();return true
            elseif not self.expanded then
                for slot,screen in ipairs(self.slotRects) do
                    if hit(screen,x,y) then
                        self:setExpanded(true);self:selectFeed(self.feeds[slot]);return true
                    end
                end
            end
        end
        return ISPanel.onMouseDown and ISPanel.onMouseDown(self,x,y) or true
    end

    function Panel:onRightMouseUp(x,y)
        if self.computer then return false end
        local selected
        if self.expanded then
            if hit(self.focusRect,x,y) then selected=self.selectedSlot end
        else
            for i,r in ipairs(self.slotRects) do if hit(r,x,y) then selected=i;break end end
        end
        if not selected then return false end
        local camera=T.loadedCamera(T.data(self.terminal).assignments[selected])
        if not camera or CamRecorderAccess and not CamRecorderAccess.can(camera,"view",self.playerNum) then return false end
        local menu=ISContextMenu.get(self.playerNum,self:getAbsoluteX()+x,self:getAbsoluteY()+y)
        menu:addOption(CamRecorderText("DeviceRecordings"),self,function(p)
            PZVideoPlaybackUI.openRemote(camera,p.playerNum,p.terminal,selected);p:close()
        end)
        return true
    end

    function Panel:prerender()
        if not T.allowed() or not self:valid() then self:close();return end
        ISPanel.prerender(self)
        if self.computer then UI.drawComputer(self,T)
        else UI.drawDisplay(self,T) end
    end
end

local function casing(panel,L)
    local px,spec=L.pixel,L.spec
    if not L.shell then panel:drawRect(0,0,panel.width,panel.height,1,.24,.24,.23);return end
    local sy,dy=0,0
    for _,band in ipairs(spec.bands) do
        panel:drawSubTexture(L.shell,0,sy,spec.w,band[1],0,px(dy),panel.width,px(dy+band[2])-px(dy),1,1,1,1)
        sy=sy+band[1];dy=dy+band[2]
    end
    for _,point in ipairs(spec.screws or {}) do
        local x,y,r=px(point[1]),px(point[2]),math.max(4,px(7))
        panel:drawRect(x-r,y-r+1,2*r,2*r-2,.92,.08,.09,.10)
        panel:drawRect(x-r+2,y-r,2*r-4,2*r,.92,.08,.09,.10)
        panel:drawRect(x-r+2,y-r+2,2*r-4,2*r-4,1,.33,.36,.39)
        panel:drawRect(x-r+3,y-1,2*r-6,2,1,.09,.10,.12)
        panel:drawRect(x-1,y-r+3,2,2*r-6,1,.09,.10,.12)
    end
end

function UI.drawDisplay(panel,T)
    local L=panel.layout
    local px,spec=L.pixel,L.spec
    local on=T.powered(panel.origin)
    panel.options.enabled.tooltip=CamRecorderText(T.data(panel.origin).enabled==false and "TerminalTurnOn" or "TerminalTurnOff")
    panel.options.enabled.camcorderLit=on==true
    panel.options.enabled:setEnable(T.canConfigure(panel.origin,panel.playerNum))
    if panel.expanded then
        local r=panel.focusRect
        local silver=panel.slotCount==2
        local face=silver and .51 or .18
        panel:drawRect(0,0,panel.width,panel.height,1,face,face+.012,face+.024)
        panel:drawRectBorder(0,0,panel.width,panel.height,1,face+.19,face+.20,face+.21)
        panel:drawRect(px(4),px(4),panel.width-px(8),px(47),1,face+.08,face+.09,face+.10)
        local edge=px(8)
        panel:drawRect(r.x-edge,r.y-edge,r.w+2*edge,r.h+2*edge,1,.065,.070,.076)
        panel:drawRectBorder(r.x-edge,r.y-edge,r.w+2*edge,r.h+2*edge,1,.22,.23,.25)
        local name,alarm=panel:picture(panel.origin,panel.selectedSlot,r,false,true)
        Skin.centerText(panel,caption(panel.selectedSlot,name),px(55),px(17),panel.width-px(232),
            math.max(13,px(23)),silver and .13 or .83,silver and .13 or .86,silver and .14 or .88)
        panel:drawRect(px(16),px(14),px(29),px(29),1,alarm and .95 or .25,alarm and .10 or .12,.06)
        if alarm then Skin.centerText(panel,"!",px(16),px(16),px(29),math.max(16,px(25)),1,.97,.82) end
        Skin.centerText(panel,CamRecorderText("ConsoleBackToGrid"),r.x,r.y+r.h+px(16),r.w,math.max(12,px(18)),
            silver and .13 or .83,silver and .13 or .86,silver and .14 or .88)
        return
    end
    local label=spec.title
    casing(panel,L)
    Skin.centerText(panel,CamRecorderText(panel.slotCount==2 and "SecurityTerminal" or "SecurityMonitor"),
        px(label[1]),px(label[2]),px(label[3]),math.max(14,px(27)),panel.slotCount==2 and .11 or .77,
        panel.slotCount==2 and .10 or .80,panel.slotCount==2 and .09 or .82)
    for slot,button in ipairs(panel.assignButtons) do
        button:setVisible(not panel.expanded);button:setEnable(on)
        if not panel.expanded then
            local name,alarm=panel:picture(panel.origin,slot,panel.slotRects[slot],L.shell~=nil)
            local channel=spec.labels[slot]
            local size=panel.slotCount==4 and 18 or 22
            Skin.centerText(panel,caption(slot,name),px(channel[1]),px(channel[2]),px(channel[3]),math.max(10,px(size)),.12,.10,.08)
            local led=spec.leds[slot];local size=px(led[3])
            local x,y=px(led[1]),px(led[2])
            if alarm then
                panel:drawRect(x-size-2,y-size-2,2*size+4,2*size+4,.30,.90,.10,.045)
                panel:drawRect(x-size,y-size,2*size,2*size,1,.95,.12,.05)
                panel:drawRect(x-size+2,y-size+2,2*size-4,2,1,1,.58,.32)
            elseif panel.slotCount==4 then
                panel:drawRect(x-size,y-size,2*size,2*size,.54,.13,.025,.018)
            end
        end
    end
end

local function drawReader(panel,r,px)
    local memory=CamRecorderConsole.memory(panel.computer)
    local session=ConsolePlayer and ensureReader(panel.computer,panel.playerNum)
    if session then UI.tickReader() end
    if panel.renderedSession~=session or panel.renderedLibrary~=(session and session.libraryRevision) then
        panel.readerList:clear()
        if session then for i=0,ConsolePlayer.count()-1 do panel.readerList:addItem(ConsolePlayer.label(i),i) end end
        panel.renderedSession=session;panel.renderedLibrary=session and session.libraryRevision
    end
    panel.readerList.selected=session and session.index or 0
    local locked=busy(panel.computer) or memory~=nil and session==nil
    panel:drawRect(r.x,r.y,r.w,r.h,1,.043,.046,.047)
    local texture=session and ConsolePlayer.texture()
    if texture then panel:drawTextureScaled(texture,r.x,r.y,r.w,r.h,1,1,1,1)
    else
        local message=not memory and "ConsoleInsertMemory" or not session and "AccessRestricted"
            or ConsolePlayer.count()==0 and "ConsoleNoRecordings" or "ConsoleChooseRecording"
        PZVideoPlaybackUI.text(panel,CamRecorderText(message),r.x+px(20),r.y+math.floor(r.h/2),r.w-px(40),"text",UIFont.Medium)
    end
    frame(panel,px(877),px(55),px(375),px(687+pcExtra),false)
    panel:drawRect(px(881),px(60),px(367),px(33),1,.035,.065,.38)
    pcText(panel,CamRecorderText("DeviceRecordings"),px(891),px(66),px(350),true,UIFont.Medium)
    panel.readerSlot.boxOccupied=memory~=nil
    panel.readerSlot.isLocked=locked
    panel.readerSlot.storedItemTex=memory and getTexture(PZVideoMemoryItems.textureFor(memory.capacity)) or nil
    panel.readerEject:setEnable(memory~=nil and not locked)
    panel.readerDelete:setEnable(session~=nil and session.index>0 and not locked)
    panel.readerFormat:setEnable(session~=nil and not locked)
    local cardLabel=memory and (memory.name or CamRecorderText("MemoryLabel",math.floor(memory.capacity/1048576),memory.id:sub(1,6)))
        or CamRecorderText("DeviceNoCard")
    pcText(panel,CamRecorderText("DeviceMemory"),px(959),px(684+pcExtra),px(175))
    pcText(panel,cardLabel,px(959),px(707+pcExtra),px(175))
    box(panel,px,20,603+pcExtra,841,139,CamRecorderText("DeviceRecordings"))
    local at=session and (panel.readerSeek.dragTime or ConsolePlayer.time()) or 0
    local duration=session and ConsolePlayer.duration() or 0
    panel.readerSeekEnabled=duration>0 and not locked
    Skin.track(panel,px(29),px(617+pcExtra),px(655),px(29),duration>0 and at/duration or 0,panel.readerSeekEnabled,panel.readerSeek.dragTime~=nil)
    local function stamp(seconds) return string.format("%02d:%02d",math.floor(seconds/60),math.floor(seconds%60)) end
    pcText(panel,stamp(at).." / "..stamp(duration),px(704),px(623+pcExtra),px(143))
    for _,control in ipairs(panel.readerTransport) do control:setEnable(panel.readerSeekEnabled) end
    panel.readerPlay:setTitle(CamRecorderText(session and ConsolePlayer.playing() and "DevicePause" or "DevicePlay"))
    frame(panel,px(12),px(755+pcExtra),px(1235),px(29),false)
    pcText(panel,panel.readerNotice or CamRecorderText("ConsoleReaderLocal"),px(22),px(761+pcExtra),px(1200))
end

function UI.drawComputer(panel,T)
    local px=panel.layout.pixel
    local on=CamRecorderConsole.enabled(panel.computer)
    frame(panel,0,0,panel.width,panel.height,true)
    panel:drawRect(px(5),px(5),panel.width-px(10),px(38),1,.035,.065,.38)
    panel:drawRect(px(5),px(42),panel.width-px(10),1,1,.64,.65,.76)
    if panel.appIcon then panel:drawTextureScaled(panel.appIcon,px(15),px(11),px(25),px(25),1,1,1,1) end
    pcText(panel,"CamRecorder Surveillance",px(47),px(13),px(900),true,UIFont.Medium)
    frame(panel,px(12),px(51),px(852),px(43),true)
    panel.computerPower.consoleLit=on
    panel.computerPower.tooltip=CamRecorderText(on and "ConsolePowerOff" or "ConsolePowerOn")
    local playback=on and panel.readerOpen==true
    panel.equipmentButton:setVisible(not playback);panel.equipmentButton:setEnable(on)
    panel.readerTab:setEnable(on)
    panel.readerTab:setTitle(CamRecorderText(playback and "ConsoleBackCircuit" or "DeviceRecordings"))
    for _,widget in ipairs(panel.readerWidgets) do widget:setVisible(playback) end
    for _,widget in ipairs(panel.circuitWidgets) do widget:setVisible(not playback and on) end
    local r=panel.focusRect
    frame(panel,r.x-3,r.y-3,r.w+6,r.h+6,false)
    if playback then drawReader(panel,r,px);return end
    if panel.terminal then
        local name,alarm=panel:picture(panel.terminal,panel.selectedSlot,r,false,true)
        frame(panel,px(338),px(56),px(414),px(33),false)
        if alarm then panel:drawRect(px(349),px(66),px(12),px(12),1,.88,.08,.035) end
        local captionText=name
        pcText(panel,captionText,px(alarm and 370 or 351),px(63),px(alarm and 370 or 389),false)
    else
        panel:drawRect(r.x,r.y,r.w,r.h,1,.065,.066,.063)
        local status=not on and "ConsoleOff" or "ConsoleNoCameras"
        PZVideoPlaybackUI.text(panel,CamRecorderText(status),r.x+16,r.y+math.floor(r.h/2),r.w-32,"text",UIFont.Medium)
    end
    frame(panel,px(877),px(55),px(375),px(687+pcExtra),false)
    panel:drawRect(px(881),px(60),px(367),px(33),1,.035,.065,.38)
    pcText(panel,CamRecorderText("ConsoleChannels"),px(891),px(66),px(350),true,UIFont.Medium)
    panel.channels:setVisible(on)
    box(panel,px,20,603+pcExtra,175,139,CamRecorderText("CamcorderDirection"))
    box(panel,px,210,603+pcExtra,205,139,"Zoom")
    box(panel,px,430,603+pcExtra,431,139,CamRecorderText("ConsoleAlarms"))
    frame(panel,px(12),px(755+pcExtra),px(1235),px(29),false)
    pcText(panel,on and CamRecorderText("ConsoleConnectionCount",#panel.feeds,#panel.group) or CamRecorderText("ConsoleOff"),px(22),px(761+pcExtra),px(1200))
    local canAim,camera=false,nil
    if panel.terminal then canAim,camera=T.canAim(panel.terminal,panel.selectedSlot,panel.playerNum,panel.computer) end
    local d=camera and camera:getModData().pzVideoCamera
    for _,button in ipairs(panel.aimButtons) do button:setEnable(canAim) end
    panel.zoomSlider:setEnable(canAim);panel.zoomSlider:setValue(d and d.fov or 60)
    panel.resetButton:setEnable(canAim)
    local function check(control,active,key)
        control.consoleChecked=active==true
        control.title=CamRecorderText(key)
    end
    local canArm,alarmCamera=false,nil
    if panel.terminal then canArm,alarmCamera=T.canAim(panel.terminal,panel.selectedSlot,panel.playerNum,panel.computer,true) end
    local alarmData=alarmCamera and alarmCamera:getModData().pzVideoCamera
    panel.recordCamera:setEnable(canAim and d and d.memory~=nil and d.recordingEnabled~=true)
    panel.stopCamera:setEnable(canArm and alarmData and alarmData.recordingEnabled==true)
    local viewId=panel.terminal and panel:feed(panel.terminal,panel.selectedSlot)
    local viewCamera=viewId and T.loadedCamera(viewId)
    if viewCamera and CamRecorderAccess and CamRecorderAccess.recording(viewCamera) then
        pcText(panel,"REC",r.x+px(12),r.y+px(12),px(55),false)
    end
    check(panel.alarmOne,alarmData and alarmData.motionSensor and alarmData.motionEnabled~=false,"ConsoleAlarmCamera")
    panel.alarmOne:setEnable(canArm and alarmData and alarmData.motionSensor and true or false)
    panel.testAlarm:setEnable(canAim and d and d.motionSensor and true or false)
    local canGroup=panel:canConfigureGroup()
    for key,button in pairs(panel.options) do
        check(button,panel:groupOptionEnabled(key),key=="alarmSound" and "ConsoleSound" or "ConsoleLight")
        button:setEnable(canGroup)
    end
    panel.armAll:setEnable(panel:canConfigureCameras());panel.disarmAll:setEnable(panel:canConfigureCameras())
    panel.assignSelected:setEnable(on)
end

function UI.open(Panel,T,object,playerNum,computer)
    local core=getCore and getCore()
    local screenW,screenH=core and core:getScreenWidth() or 1280,core and core:getScreenHeight() or 768
    local count=not computer and T.slotsFor(object) or 0
    local spec=not computer and (count==2 and rack.terminal or rack.monitor) or nil
    local dims=spec or {w=1260,h=796+pcExtra}
    local scale=math.min(1,(screenW-28)/dims.w,(screenH-28)/dims.h)
    local function px(n) return math.floor(n*scale+.5) end
    local width,height=px(dims.w),px(dims.h)
    local panel=Panel:new(math.floor((screenW-width)/2),math.floor((screenH-height)/2),width,height)
    panel:initialise();panel.moveWithMouse=true;panel.background=false
    panel.origin=object;panel.playerNum=playerNum;panel.computer=computer and object or nil
    panel.terminal=not computer and object or nil;panel.slotCount=count;panel.selectedSlot=1
    panel.feeds={};panel.group=computer and {} or {object};panel.options={}
    panel.layout={pixel=px,xPixel=px,spec=spec}
    local L=panel.layout
    local function button(bounds,label,callback)
        local b=ISButton:new(0,0,px(bounds[3]),px(bounds[4]),label,panel,callback)
        b:initialise();panel:addChild(b)
        if computer then
            Skin.place(L,b,bounds[1],bounds[2]+(bounds[2]>=603 and pcExtra or 0),bounds[3],bounds[4]);b.render=winButton;b.displayBackground=false
        else Skin.button(L,b,bounds[1],bounds[2],bounds[3],bounds[4]) end
        return b
    end
    if not computer then
        L.atlas=getTexture(artRoot.."DeviceAtlas.png");L.caps=getTexture(artRoot.."DeviceButtons.png")
        L.shell=getTexture(artRoot..spec.asset)
        panel.slotRects={};panel.assignButtons={}
        for slot=1,count do
            local channel=slot
            panel.slotRects[slot]=rect(px,spec.screens[slot])
            panel.feeds[slot]={object=object,slot=slot}
            panel.assignButtons[slot]=button(spec.assign[slot],CamRecorderText("ConsoleAssign"),function(p)
                p:openAssignment(object,channel,p.assignButtons[channel])
            end)
        end
        panel.options.enabled=button(spec.power,"",function(p) T.setOption(object,p.playerNum,"enabled",T.data(object).enabled==false) end)
        panel.options.enabled.camcorderGlyph="power"
        local close=button(spec.close,"",Panel.close);close.camcorderGlyph="close";close:setTitle(L.atlas and "" or "X")
        panel.closeControl=close
    else
        T.nearbyEquipment(playerNum,object)
        panel.focusRect=rect(px,{16,107,844,844*3/4})
        local list=ISScrollingListBox:new(px(881),px(98),px(367),px(585+pcExtra))
        -- Six full rows plus one partially visible row and the selected feed fit
        -- in the eight-camera cache, even when the selected row is scrolled away.
        list:initialise();list.itemheight=list.height/6;list.drawBorder=false
        list.backgroundColor={r=.94,g=.94,b=.94,a=1}
        function list:doDrawItem(y,item)
            local f=item.item;local h=item.height
            local header=0
            local top=y
            local selected=self.selected==item.index
            self:drawRect(0,top,self.width,h-header,1,selected and .04 or .91,selected and .06 or .91,selected and .42 or .91)
            local id,name,alarm=panel:feed(f.object,f.slot)
            local key=id
            local tex=key and CameraFrameCache and CameraFrameCache.texture(key)
            self:drawRect(px(14),top,1,h-header,1,.48,.49,.53)
            self:drawRect(px(14),top+h/2,px(13),1,1,.48,.49,.53)
            self:drawRect(px(43),top+(h-px(72))/2,px(96),px(72),1,.11,.12,.14)
            if tex then self:drawTextureScaled(tex,px(43),top+(h-px(72))/2,px(96),px(72),1,1,1,1) end
            pcText(self,name,px(151),top+h/2-px(8),self.width-px(174),selected)
            if alarm then self:drawRect(self.width-px(23),top+h/2-px(5),px(10),px(10),1,.93,.1,.04) end
            self:drawRect(0,y+h-1,self.width,1,.35,.62,.64,.68)
            return y+h
        end
        list:setOnMouseDownFunction(panel,Panel.selectFeed);panel.channels=list;panel:addChild(list)
        panel.appIcon=getTexture("media/ui/CamRecorderHub/camera.png")
        panel.equipmentButton=button({18,55,151,34},CamRecorderText("ConsoleAlarmOutputs"),Panel.equipment)
        panel.readerTab=button({18,55,151,34},CamRecorderText("DeviceRecordings"),function(p) setReader(p,T,not p.readerOpen) end)
        panel.equipmentButton:setX(px(177))
        panel.computerPower=button({1163,8,35,30},"",function(p) T.toggleComputer(p.computer,p.playerNum) end)
        panel.computerPower.consolePower=true;panel.computerPower.consoleAtlas=getTexture(artRoot.."DeviceAtlas.png")
        button({1207,8,35,30},"X",Panel.close)
        panel.assignSelected=button({908,696,304,36},CamRecorderText("ConsoleManageCameras"),Panel.cameraMenu)
        panel.aimButtons={}
        for _,key in ipairs({{86,616,0,1,"AimUp"},{43,652,-1,0,"AimLeft"},{129,652,1,0,"AimRight"},{86,688,0,-1,"AimDown"}}) do
            local yaw,pitch=key[3],key[4]
            local aim=button({key[1],key[2],40,33},"",function(p) p:remoteAim(yaw*2.5,pitch*2.5,"turn",0) end)
            aim.consoleArrow={yaw,-pitch};aim.tooltip=CamRecorderText(key[5])
            panel.aimButtons[#panel.aimButtons+1]=aim
        end
        panel.zoomSlider=CamRecorderZoomSlider:new(px(229),px(627+pcExtra),px(168),px(37),panel,function(p,fov) p:remoteAim(0,0,"lens",fov) end)
        panel.zoomSlider.consoleStyle=true;panel.zoomSlider:initialise();panel:addChild(panel.zoomSlider)
        panel.resetButton=button({229,681,168,37},CamRecorderText("DeviceReset"),function(p) p:remoteAim(0,0,"reset",0) end)
        panel.recordCamera=button({766,56,42,33},"",function(p) if p.terminal then T.record(p.terminal,p.selectedSlot,p.playerNum,true,p.computer) end end)
        panel.stopCamera=button({818,56,42,33},"",function(p) if p.terminal then T.record(p.terminal,p.selectedSlot,p.playerNum,false,p.computer) end end)
        panel.recordCamera.consoleRecord="rec";panel.stopCamera.consoleRecord="stop"
        for _,control in ipairs({panel.recordCamera,panel.stopCamera}) do control.consoleAtlas=getTexture(artRoot.."DeviceAtlas.png") end
        panel.recordCamera.tooltip=CamRecorderText("DeviceRecord");panel.stopCamera.tooltip=CamRecorderText("DeviceStop")
        panel.alarmOne=button({445,614,241,34},"",function(p)
            if p.terminal then T.motion(p.terminal,p.selectedSlot,p.playerNum,nil,p.computer) end
        end)
        panel.testAlarm=button({694,614,152,34},CamRecorderText("MotionTest"),function(p)
            if p.terminal then T.motion(p.terminal,p.selectedSlot,p.playerNum,"test",p.computer) end
        end)
        panel.options.alarmSound=button({445,654,188,34},"",function(p) p:toggleGroupOption("alarmSound") end)
        panel.options.alarmVisual=button({642,654,204,34},"",function(p) p:toggleGroupOption("alarmVisual") end)
        panel.armAll=button({445,695,188,34},CamRecorderText("ConsoleArmAll"),function(p) p:setAllAlarms(true) end)
        panel.disarmAll=button({642,695,204,34},CamRecorderText("ConsoleDisarmAll"),function(p) p:setAllAlarms(false) end)
        panel.circuitWidgets={panel.channels,panel.assignSelected,panel.zoomSlider,panel.resetButton,panel.alarmOne,
            panel.testAlarm,panel.options.alarmSound,panel.options.alarmVisual,panel.armAll,panel.disarmAll}
        panel.circuitWidgets[#panel.circuitWidgets+1]=panel.recordCamera;panel.circuitWidgets[#panel.circuitWidgets+1]=panel.stopCamera
        for _,widget in ipairs(panel.aimButtons) do panel.circuitWidgets[#panel.circuitWidgets+1]=widget end
        makeReader(panel,button,px)
        -- Short face labels stay legible on 720p desktops; tooltips keep the full action.
        for _,entry in ipairs({{panel.equipmentButton,"Outputs"},{panel.assignSelected,"Cameras"},
            {panel.alarmOne,"CameraAlarm"},{panel.testAlarm,"Test"},{panel.options.alarmSound,"Sound"},
            {panel.options.alarmVisual,"Light"},{panel.disarmAll,"Disarm"},
            {panel.readerFormat,"Format"},{panel.readerEject,"Eject"}}) do
            entry[1].consoleLabelKey="ConsoleShort"..entry[2]
        end
        local savedTab=tabs[object]
        local hasVideo=reader and reader.computer==object and ConsolePlayer.duration()>0
        panel.readerOpen=hasVideo or savedTab==true or savedTab==nil and CamRecorderConsole.memory(object)~=nil
    end
    CamRecorderEscape.attach(panel,Panel.close)
    panel:refreshFeeds();panel:addToUIManager()
    return panel
end
