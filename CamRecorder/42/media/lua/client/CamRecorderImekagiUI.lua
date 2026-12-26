require "CamRecorderDeviceSkin"

CamRecorderImekagiUI={}
local I=CamRecorderImekagiUI
local Skin=CamRecorderDeviceSkin
local corners={{73,110,1,1},{1162,110,-1,1},{73,703,1,-1},{1162,703,-1,-1}}
local cornerBands={{0,8,2},{2,4,3},{5,2,3}}

function I.layout(screenW,screenH)
    local scale=math.min(1,(screenW-24)/1430.6667,(screenH-24)/910)
    local function px(n) return math.floor(n*scale+.5) end
    local xp=Skin.compactX(px,73,1162,593)
    return {skin=true,imekagi=true,pixel=px,xPixel=xp,width=xp(1729),shellBounds={73,1162,1729,910},height=px(910),
        x=xp(73),y=px(110),w=px(593)*4/3,h=px(593),side=xp(1216),sideW=px(469),
        transport=px(746),hardware=px(753)}
end

function I.configure(panel,controls)
    local L=panel.layout
    controls.close.camcorderGlyph="close"
    Skin.button(L,panel.renameButton,1467,23,48,46)
    Skin.button(L,panel.powerButton,1528,23,61,46)
    Skin.button(L,controls.close,1602,23,53,46)
    panel.liveTab.camcorderTab="aim"
    panel.recordTab.camcorderTab="recordings"
    Skin.button(L,panel.liveTab,1237,133,184,49)
    Skin.button(L,panel.recordTab,1434,133,229,49)
    Skin.button(L,controls.up,1396,206,108,73)
    Skin.button(L,controls.left,1284,283,108,73)
    Skin.button(L,controls.right,1508,283,108,73)
    Skin.button(L,controls.down,1396,360,108,73)
    Skin.place(L,panel.zoomSlider,1251,494,399,41)
    Skin.button(L,controls.reset,1245,585,225,63)
    Skin.button(L,panel.recordButton,1485,585,171,63,true):setTitle("REC")
    Skin.button(L,panel.stopRecordButton,1485,585,171,63,true)

    Skin.place(L,panel.list,1234,248,434,430)
    panel.list.itemheight=math.max(37,L.pixel(67))
    panel.list.backgroundColor={r=.053,g=.079,b=.036,a=0}
    panel.list.camcorderLayout=L
    Skin.button(L,panel.deleteButton,1615,191,49,47)
    panel.playbackControls[1].camcorderGlyph="rewind"
    panel.playbackControls[4].camcorderGlyph="forward"
    panel.playbackControls[1].tooltip=panel.playbackControls[1].title
    panel.playbackControls[4].tooltip=panel.playbackControls[4].title
    panel.playbackControls[1]:setTitle("")
    panel.playbackControls[4]:setTitle("")
    for index,control in ipairs(panel.playbackControls) do
        Skin.button(L,control,131+(index-1)*251,794,147,51)
    end
    Skin.place(L,panel.seekBar,416,754,704,29)
    Skin.place(L,panel.slot,1242,762,101,95)
    panel.slot.background=false
    panel.slot.backgroundColor={r=0,g=0,b=0,a=0}
    panel.slot.borderColor={r=0,g=0,b=0,a=0}
    panel.slot.camRecorderTypes={"CamRecorder.BlankVHS"}
    panel.slot:setToolTip(true,CamRecorderText("InsertTapeNeed"))
    Skin.button(L,panel.ejectButton,1566,739,40,41)
    Skin.button(L,panel.memoryButton,1613,739,42,41)
end

local function clock(seconds)
    seconds=math.max(0,math.floor(seconds or 0))
    return string.format("%02d:%02d:%02d",math.floor(seconds/3600),math.floor(seconds/60)%60,seconds%60)
end

local function drawPicture(panel,texture)
    local L=panel.layout
    local x,y,w,h=L.x,L.y,L.w,L.h
    if panel.setStencilRect and panel.clearStencilRect then
        local videoHeight=w*3/4
        panel:setStencilRect(x,y,w,h)
        panel:drawTextureScaled(texture,x,y+(h-videoHeight)/2,w,videoHeight,1,1,1,1)
        panel:clearStencilRect()
    else
        panel:drawTextureScaled(texture,x,y,w,h,1,1,1,1)
    end
    -- Cover the square video corners with the matching parts of the rubber bezel.
    if panel.drawSubTexture then
        local px,xp=L.pixel,L.xPixel
        for _,corner in ipairs(corners) do
            for _,band in ipairs(cornerBands) do
                local offset,width,height=band[1],band[2],band[3]
                local cx=corner[1]+(corner[3]<0 and -width or 0)
                local cy=corner[2]+(corner[4]<0 and -offset-height or offset)
                local cw,ch=xp(cx+width)-xp(cx),px(cy+height)-px(cy)
                if cw>0 and ch>0 then
                    panel:drawSubTexture(L.shell,cx,cy,width,height,xp(cx),px(cy),cw,ch,1,1,1,1)
                end
            end
        end
    end
end

function I.draw(panel,d,on,supplied,own,busy,player)
    local U=PZVideoPlaybackUI
    local T=CamRecorderText
    local L=panel.layout
    local px,xp=L.pixel,L.xPixel
    local function label(value,x,y,w,color,font)
        U.text(panel,value,xp(x),px(y),xp(x+w)-xp(x),color,font)
    end
    Skin.drawShell(panel,L)
    panel:drawRect(xp(1413),px(36),xp(1413+(27))-xp(1413),px(24),1,.20,.19,.14)
    panel:drawRect(xp(1418),px(41),xp(1418+(17))-xp(1418),px(14),1,supplied and .47 or .18,supplied and .83 or .21,.14)
    if supplied then panel:drawRect(xp(1421),px(43),xp(1421+(11))-xp(1421),px(4),.90,.79,1,.44) end

    local replay=panel.tab=="recordings"
    local memory=d.memory
    local tape=PZVideoDevices.isTapeMode(panel.camera)
    local texture=on and (replay and player.texture() or not replay and FixedProbe.previewTexture())
    local seconds=own and FixedProbe.recordingSeconds(d.id) or 0
    if texture then
        drawPicture(panel,texture)
        local stamp=replay and player.gameDate() or nil
        local time=not replay and getGameTime and getGameTime()
        if time and time.getYear and time.getMonth and time.getDayPlusOne and time.getHour and time.getMinutes then
            stamp=string.format("%04d-%02d-%02d  %02d:%02d",time:getYear(),time:getMonth()+1,time:getDayPlusOne(),time:getHour(),time:getMinutes())
        end
        local baked=replay and VideoPlayer.hasRecordedOverlay and VideoPlayer.hasRecordedOverlay()
        if not baked and stamp and stamp~="" then label(stamp,97,132,380,"amber",UIFont.Medium) end
        if not baked and (own or replay) then
            if own then Skin.icon(panel,L.atlas,"rec",xp(1040),px(130),xp(1040+(26))-xp(1040),1,.94,.30,.23) end
            label(own and "REC" or player.playing() and "PLAY" or "PAUSE",1072,132,83,"amber",UIFont.Medium)
        end
    else
        local syncing=memory and CamRecorderNet and CamRecorderNet.memorySyncing and CamRecorderNet.memorySyncing(memory.id)
        local message=not supplied and "DeviceNoPower" or not on and "DeviceTurnOn" or not replay and "DeviceWaiting"
            or not memory and "InsertTapeNeed" or syncing and "DeviceSyncingRecordings" or "DeviceSelectRecording"
        label(T(message),110,393,1010,"dim")
    end

    if replay then
        label(tape and "VHS / SP" or T("DeviceRecordings"),1248,204,345,"green",UIFont.Medium)
        panel:drawRect(xp(1234),px(248),xp(1234+(434))-xp(1234),px(430),1,.053,.079,.036)
        panel:drawRectBorder(xp(1234),px(248),xp(1234+(434))-xp(1234),px(430),1,.26,.31,.16)
        if #panel.list.items==0 then
            label(T(memory and "DeviceNoRecordings" or "InsertTapeNeed"),1250,265,397,"dim")
        end
        local duration=player.duration()
        local at=math.min(duration,panel.seekBar.dragTime or player.time())
        label(clock(at):sub(duration<3600 and 4 or 1).." / "..clock(duration):sub(duration<3600 and 4 or 1),103,758,296,"amber")
        Skin.track(panel,panel.seekBar.x,panel.seekBar.y,panel.seekBar.width,panel.seekBar.height,
            duration>0 and at/duration or 0,on and duration>0,panel.seekBar.dragTime~=nil)
    else
        label("ZOOM",1252,459,399,"text",UIFont.Medium)
        label(panel.notice or (memory and not tape and T("ImekagiLegacyCard")) or (own and T("DeviceRecordingPrefix")..clock(seconds)
            or not supplied and T("DeviceNoPower") or not on and T("DeviceTurnOn") or T("DeviceReady")),105,787,735,"amber",UIFont.Medium)
        if d.name then label(d.name,854,788,265,"dim") end
    end

    local usage=memory and (busy and VideoMemory.cachedStatus(memory.id) or panel.usage) or ""
    local _,used,capacity=U.usageRatio(usage)
    Skin.centerText(panel,tape and "VHS / SP" or T("DeviceMemory"),xp(1388),px(752),xp(1388+(171))-xp(1388),
        Skin.textSize(L,false),.22,.19,.14)
    Skin.centerText(panel,tape and (clock(panel.tapeTime):sub(4).." / 01:30") or capacity>0 and string.format("%.1f / %.0f MiB",used,capacity) or "-- / -- MiB",
        xp(1389),px(805),xp(1389+(266))-xp(1389),Skin.textSize(L,true),.96,.64,.23)
end
