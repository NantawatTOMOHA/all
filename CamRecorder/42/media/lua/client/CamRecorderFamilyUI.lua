require "CamRecorderDeviceSkin"
CamRecorderFamilyUI={}
local F=CamRecorderFamilyUI
local S=CamRecorderDeviceSkin
local kinds={
    ["CamRecorder.VideoCameraPrototype"]="Silver",
    ["CamRecorder.VideoCameraNormal"]="Blue",
    ["CamRecorder.VideoCameraVHSPreview"]="Shoulder",
    ["CamRecorder.VideoCameraVHSCPreview"]="VHSC"
}
function F.kind(camera) return camera and kinds[camera:getFullType()] end
local function tr(es,en) return Translator and Translator.getLanguage():name()=="ES" and es or en end
F.text=tr
local function clock(seconds) seconds=math.max(0,math.floor(seconds or 0));return string.format("%02d:%02d",math.floor(seconds/60),seconds%60) end
function F.layout(screenW,screenH,kind,mode)
    local hand=kind=="Shoulder" and mode=="hand"
    local w,h=hand and 780 or 1048,hand and 300 or 800
    local scale=math.min(1,(screenW-24)/w,(screenH-24)/h)
    local function px(n) return math.floor(n*scale+.5) end
    local xp=hand and px or S.compactX(px,24,952,522)
    return {skin=true,family=kind,tape=kind=="Shoulder" or kind=="VHSC",analog=kind=="Shoulder" and mode or nil,
        hand=hand,pixel=px,xPixel=xp,width=px(w),height=px(h),shellBounds=not hand and {24,952,1280,800} or nil,
        x=xp(24),y=px(88),w=px(522)*4/3,h=px(522),side=xp(980),sideW=px(276),transport=px(624),hardware=px(690)}
end
local function slot(L,widget,x,y,w,h)
    S.place(L,widget,x,y,w,h);widget.layout=L;widget.background=false;widget.backgroundColor.a=0;widget.borderColor.a=0
end
function F.configure(p,c)
    local L=p.layout
    c.close.camcorderGlyph="close";c.close:setTitle("")
    if L.hand then
        S.button(L,p.renameButton,460,24,40,36)
        S.button(L,p.powerButton,648,22,46,38);S.button(L,c.close,706,22,42,38)
        slot(L,p.slot,38,106,390,138);slot(L,p.batterySlot,582,144,78,72)
        S.button(L,p.ejectButton,518,174,44,42);S.button(L,p.memoryButton,688,174,44,42)
    else
        S.button(L,p.renameButton,1074,24,40,36)
        S.button(L,p.powerButton,1128,22,54,40);S.button(L,c.close,1194,22,46,40)
        S.button(L,p.liveTab,328,22,160,40);S.button(L,p.recordTab,498,22,210,40)
        p.liveTab.camcorderTab="aim";p.recordTab.camcorderTab="recordings"
        p.liveTab.camcorderTextSize=21;p.recordTab.camcorderTextSize=21
        if L.tape then p.recordTab:setTitle(tr("Cinta","Tape")) end
        S.button(L,c.up,1087,145,62,58);S.button(L,c.left,1017,212,62,58)
        S.button(L,c.right,1157,212,62,58);S.button(L,c.down,1087,279,62,58)
        S.place(L,p.zoomSlider,1002,389,232,44)
        S.button(L,c.reset,1002,458,232,50)
        S.button(L,p.recordButton,1002,536,232,54,true);S.button(L,p.stopRecordButton,1002,536,232,54,true)
        S.place(L,p.list,990,151,256,444);p.list.itemheight=math.max(48,L.pixel(82));p.list.camcorderLayout=L;p.list.backgroundColor.a=0
        S.button(L,p.deleteButton,1200,103,38,36)
        for i,b in ipairs(p.playbackControls) do
            b.tooltip=b.title;b.camcorderGlyph=({"rewind","play","stop","forward"})[i];b:setTitle("")
            S.button(L,b,28+(i-1)*140,694,124,68)
        end
        S.place(L,p.seekBar,288,633,648,23)
        S.button(L,p.installationButton,256,697,280,62)
        if L.tape then
            slot(L,p.slot,38,700,334,60)
            S.button(L,p.ejectButton,762,704,52,50);S.button(L,p.memoryButton,828,704,52,50)
            -- Tape transport sits above the hardware, not on top of the cassette drop target.
            for i,b in ipairs(p.playbackControls) do S.button(L,b,1000+(i-1)%2*124,280+math.floor((i-1)/2)*70,112,54) end
            S.button(L,p.deleteButton,1002,510,232,52);p.deleteButton:setTitle(tr("Borrar cinta","Erase tape"));p.deleteButton.camcorderGlyph="trash"
        else
            slot(L,p.slot,608,696,68,68)
            S.button(L,p.ejectButton,878,700,40,32);S.button(L,p.memoryButton,878,738,40,30)
        end
        slot(L,p.batterySlot,982,696,68,68)
    end
    p.slot.familySlot=true;p.batterySlot.familySlot=true
    if L.digitalRca then p.slot:setVisible(false);p.batterySlot:setVisible(false) end
    if L.tape then
        p.slot.camRecorderTypes={"CamRecorder.BlankVHS"}
        p.slot:setToolTip(true,tr("Arrastra una cinta VHS aquí. Clic derecho para insertar o expulsar.","Drag a VHS tape here. Right-click to insert or eject."))
        p.slot.toolTipTextLocked=tr("Cinta ocupada","Tape busy")
        p.memoryButton.tooltip=tr("Opciones de cinta","Tape options")
        p.ejectButton.tooltip=CamRecorderText("RemoveTape")
    end
end
function F.widgets(p)
    local L=p.layout
    if not L.tape or L.hand then return end
    -- There is exactly one continuous video on a tape, never a clip catalogue.
    p.list:setVisible(false)
    if p.tab=="recordings" and #p.list.items>0 then
        if not p.list.selected or p.list.selected<1 then p.list.selected=1 end
        if not p.familySelected then p:choose(0);p.familySelected=true end
    else p.familySelected=nil end
    p.deleteButton:setVisible(p.tab=="recordings")
end
function F.slotRender(widget)
    local p=widget.functionTarget;local L=p.layout
    local battery=widget.ejectMethod=="ejectBattery"
    local state=widget.mouseOverState or 0
    if state>0 then
        local valid=state~=3 and not widget.isLocked
        widget:drawRectBorder(1,1,widget.width-2,widget.height-2,.9,valid and .50 or .85,valid and .74 or .26,.25)
    end
    local tex=widget.storedItemTex
    if widget.boxOccupied and tex then
        local size=math.min(widget.height-8,widget.width-8)
        widget:drawTextureScaled(tex,(widget.width-size)/2,(widget.height-size)/2,size,size,1,1,1,1)
    elseif widget.boxOccupied then
        S.centerText(widget,battery and "AA" or L.tape and "VHS" or "SD",8,(widget.height-20)/2,widget.width-16,math.min(20,L.pixel(20)),.84,.72,.48)
    elseif not widget.boxOccupied then
        local inset=6;local w,h=widget.width-12,widget.height-12
        widget:drawRectBorder(inset,inset,w,h,.65,.53,.56,.54)
        local label=battery and tr("PILA","BATTERY") or L.tape and tr("ARRASTRAR CINTA AQUÍ","DROP TAPE HERE") or tr("MEMORIA","CARD")
        S.centerText(widget,label,8,math.max(8,(widget.height-16)/2),widget.width-16,math.min(16,L.pixel(16)),.70,.72,.67)
    end
end
function F.draw(p,d,on,own,busy,player)
    local L=p.layout;local px,xp=L.pixel,L.xPixel;local U=PZVideoPlaybackUI;local memory=d.memory
    local isPlayback=p.tab=="recordings"
    F.widgets(p)
    if not L.hand then
        local tex
        if on then if isPlayback then tex=player.texture() else tex=FixedProbe.previewTexture() end end
        p:drawRect(L.x-1,L.y-1,L.w+2,L.h+2,1,.015,.018,.019)
        if tex then
            p:drawTextureScaled(tex,L.x,L.y,L.w,L.h,1,1,1,1)
            if not isPlayback and getGameTime and getGameTime().getDay then
                CamRecorderViewfinder.draw(p,{x=L.x,y=L.y,w=L.w,h=L.h,scale=L.w>=680 and 2 or 1},d,own,own and FixedProbe.recordingSeconds(d.id) or 0,not L.tape,d.fov,getGameTime(),p.camera:getFullType())
            elseif isPlayback and not (VideoPlayer.hasRecordedOverlay and VideoPlayer.hasRecordedOverlay()) then
                CamRecorderViewfinder.drawPlayback(p,{x=L.x,y=L.y,w=L.w,h=L.h,scale=L.w>=680 and 2 or 1},player.gameDate(),clock(player.time()),player.playing())
                if L.tape then
                    local V=CamRecorderViewfinder;local box={x=L.x,y=L.y,w=L.w,h=L.h,scale=L.w>=680 and 2 or 1}
                    V.text(p,p.camera:getFullType()=="CamRecorder.VideoCameraVHSCPreview" and "VHS-C SP" or "VHS SP",L.x+30,L.y+60,box.scale,.9,.93,.82)
                    V.signalOverlay(p,box,p.camera:getFullType())
                end
            end
        else
            U.text(p,not on and CamRecorderText("DeviceTurnOn") or isPlayback and (memory and CamRecorderText("DeviceSelectRecording") or (L.tape and tr("Inserta una cinta VHS","Insert a VHS tape") or CamRecorderText("DeviceNoCard"))) or CamRecorderText("DeviceWaiting"),L.x+px(22),L.y+L.h/2,L.w-px(44),"dim")
        end
    end
    -- Real alpha aperture: shell covers scene corners without resizing/cropping the recording.
    S.drawShell(p,L)
    if p.notice then U.text(p,p.notice,xp(740),px(38),xp(740+(320))-xp(740),"amber") end
    if not L.hand then
        if isPlayback then
            U.text(p,L.tape and tr("CINTA VHS","VHS TAPE") or "CLIPS",xp(1000),px(109),xp(1000+(L.tape and 230 or 190))-xp(1000),L.tape and "amber" or "green")
            local duration=player.duration();local at=math.min(duration,p.seekBar.dragTime or player.time())
            U.text(p,clock(at).." / "..clock(duration),xp(34),px(636),px(180),L.tape and "amber" or "text")
            S.track(p,p.seekBar.x,p.seekBar.y,p.seekBar.width,p.seekBar.height,duration>0 and at/duration or 0,on and duration>0,p.seekBar.dragTime~=nil,L.tape)
            if L.tape then
                U.text(p,tr("Vídeo continuo","Continuous tape"),xp(1002),px(166),xp(1002+(232))-xp(1002),"dim")
                U.text(p,clock(duration).." / 01:30",xp(1002),px(210),xp(1002+(232))-xp(1002),"amber")
            end
        else
            U.text(p,CamRecorderText("CamcorderDirection"),xp(1004),px(108),xp(1004+(230))-xp(1004),L.tape and "amber" or "green")
            U.text(p,"ZOOM",xp(1002),px(357),xp(1002+(220))-xp(1002),L.tape and "amber" or "green")
            U.text(p,p.notice or (own and CamRecorderText("DeviceRecordingPrefix")..clock(FixedProbe.recordingSeconds(d.id)) or CamRecorderText("DeviceReady")),xp(34),px(636),xp(34+(900))-xp(34),"dim")
        end
    end
    local usage=memory and (busy and VideoMemory.cachedStatus(memory.id) or p.usage) or ""
    local _,used,capacity=U.usageRatio(usage)
    local battery=d.battery and string.format("%.0f %%",d.battery.charge*100) or "-- %"
    if L.hand then
        U.text(p,d.name or tr("VHS DE HOMBRO","SHOULDER VHS"),xp(235),px(35),xp(235+(212))-xp(235))
        U.text(p,clock(p.tapeTime).." / 01:30",xp(478),px(109),xp(478+(252))-xp(478),"amber")
        U.text(p,tr("PILA","BATTERY").." "..battery,xp(574),px(239),xp(574+(155))-xp(574))
    elseif L.tape then
        U.text(p,memory and memory.name or tr("CINTA VHS","VHS TAPE"),xp(436),px(703),xp(436+(278))-xp(436),"amber")
        U.text(p,clock(p.tapeTime).." / 01:30",xp(436),px(739),xp(436+(278))-xp(436),"amber")
    else
        U.text(p,memory and memory.name or CamRecorderText("DeviceMemory"),xp(706),px(705),xp(706+(165))-xp(706))
        S.centerText(p,memory and capacity>0 and string.format("%.1f / %.0f MiB",used,capacity) or "-- / -- MiB",xp(706),px(741),xp(872)-xp(706),math.max(10,px(15)),.70,.72,.67)
    end
    if not L.hand then
        if L.digitalRca then
            -- One complete socket panel covers both former battery wells and their divider.
            if L.ports then p:drawTextureScaled(L.ports,xp(970),px(686),xp(970+(282))-xp(970),px(94),1,1,1,1) end

        else U.text(p,tr("PILA","BATTERY"),xp(1082),px(705),xp(1082+(150))-xp(1082));U.text(p,battery,xp(1082),px(741),xp(1082+(150))-xp(1082),"dim") end
    end
end
