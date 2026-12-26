require "CamRecorderDeviceSkin"

CamRecorderSecurityCameraUI={}
local S=CamRecorderSecurityCameraUI
local Skin=CamRecorderDeviceSkin

function S.layout(screenW,screenH)
    local scale=math.min(1.25,(screenW-28)/1115.6667,(screenH-28)/683)
    local function px(n) return math.floor(n*scale+.5) end
    local xp=Skin.compactX(px,44,763,416)
    return {security=true,width=xp(1280),height=px(683),pixel=px,xPixel=xp,shellBounds={44,763,1280,683},shellSourceWidth=1717,shellSourceHeight=916,
        x=xp(44),y=px(96),w=(px(512)-px(96))*4/3,h=px(512)-px(96),radius=px(16),side=xp(803),sideW=px(437),
        transport=px(520),hardware=px(555),accessY=px(91),accessH=px(535)}
end

local function canInstall(panel)
    local camera=panel.camera
    return PZVideoDevices.isFixture(camera) and PZVideoFixtures.kind(camera)~="floor"
        and PZVideoFixtures.accessible(camera,panel.playerNum,2)
        and (not CamRecorderAccess or CamRecorderAccess.can(camera,"admin",panel.playerNum))
        and not (FixedProbe.recordingActive and FixedProbe.recordingActive(camera:getModData().pzVideoCamera.id))
end

function S.toggleAccess(panel)
    if panel.accessPanel then panel.accessPanel:close();return end
    require "CamRecorderAccessUI"
    CamRecorderAccessUI.open(panel.camera,panel.playerNum,panel)
end

function S.configure(panel,button,controls)
    local L=panel.layout
    Skin.button(L,panel.renameButton,415,28,39,33)
    if panel.accessButton then
        panel.settingsButton=button(panel,0,0,130,33,CamRecorderText("SecuritySettings"),function(p)
            if p.accessPanel then p.accessPanel:close() end
        end)
        Skin.button(L,panel.settingsButton,894,28,145,33)
        Skin.button(L,panel.accessButton,1045,28,148,33)
    end
    if L.atlas then controls.close.camcorderGlyph="close";controls.close:setTitle("") end
    Skin.button(L,controls.close,1199,28,37,33)
    Skin.button(L,controls.up,1003,151,49,35)
    Skin.button(L,controls.left,949,192,49,35)
    Skin.button(L,controls.right,1057,192,49,35)
    Skin.button(L,controls.down,1003,233,49,35)
    Skin.place(L,panel.zoomSlider,875,275,303,31)
    Skin.button(L,controls.reset,911,313,233,35)
    Skin.place(L,panel.slot,54,558,62,62)
    Skin.button(L,panel.ejectButton,307,573,34,32)
    Skin.button(L,panel.memoryButton,347,573,34,32)
    Skin.button(L,panel.recordButton,750,28,42,33)
    Skin.button(L,panel.stopRecordButton,800,28,42,33)
    panel.recordButton:setTitle("");panel.recordButton.camcorderGlyph="rec"
    panel.stopRecordButton:setTitle("");panel.stopRecordButton.camcorderGlyph="stop"
    panel.recordButton.tooltip=CamRecorderText("DeviceRecord")
    panel.stopRecordButton.tooltip=CamRecorderText("DeviceStop")
    if panel.motionSlot then
        panel.motionSlot.camcorderCompact=true
        Skin.place(L,panel.motionSlot,446,558,62,62)
    end
    panel.mountWidgets={}
    local rows={
        {y=450,minus="down",plus="up"},
        {y=503,minus="left",plus="right"},
        {y=556}
    }
    for _,row in ipairs(rows) do
        local function step(axis,depth)
            return function(p)
                if not canInstall(p) then return end
                if axis then PZVideoFixtures.nudge(p.camera,axis,p.playerNum)
                else PZVideoFixtures.adjustDepth(p.camera,depth,p.playerNum) end
            end
        end
        local minus=button(panel,0,0,42,33,"-",step(row.minus,-.02),panel.mountWidgets)
        local plus=button(panel,0,0,42,33,"+",step(row.plus,.02),panel.mountWidgets)
        Skin.button(L,minus,1100,row.y,53,34)
        Skin.button(L,plus,1161,row.y,53,34)
        for _,control in ipairs({minus,plus}) do
            control.backgroundColor={r=.18,g=.145,b=.09,a=1}
            control.backgroundColorMouseOver={r=.30,g=.24,b=.13,a=1}
            control.borderColor={r=.57,g=.42,b=.23,a=1}
        end
    end
end

function S.showControls(panel,visible)
    for _,widget in ipairs(panel.aimWidgets) do widget:setVisible(visible) end
    panel.zoomOut:setVisible(false);panel.zoomIn:setVisible(false)
    panel.installationButton:setVisible(false)
    for _,widget in ipairs(panel.mountWidgets) do widget:setVisible(visible) end
end

function S.refresh(panel)
    local d=panel.camera:getModData().pzVideoCamera
    local can=not CamRecorderAccess or CamRecorderAccess.can(panel.camera,"control",panel.playerNum)
    panel.recordButton:setVisible(true);panel.stopRecordButton:setVisible(true)
    panel.recordButton:setEnable(can and PZVideoPower and PZVideoPower.on(panel.camera) and d.memory~=nil and d.recordingEnabled~=true or false)
    panel.stopRecordButton:setEnable(can and d.recordingEnabled==true)
    if panel.accessPanel and not CamRecorderAccess.can(panel.camera,"ownerAccess",panel.playerNum) then panel.accessPanel:close() end
    S.showControls(panel,panel.accessPanel==nil)
    local editable=canInstall(panel)
    for _,widget in ipairs(panel.mountWidgets) do widget:setEnable(editable) end
    if panel.accessButton then
        panel.settingsButton:setVisible(panel.accessButton:getIsVisible())
        panel.settingsButton.camcorderLit=panel.accessPanel==nil
        panel.accessButton.camcorderLit=panel.accessPanel~=nil
    end
end

local function drawGlass(panel,texture,L)
    local tw=texture.getWidth and texture:getWidth() or 480
    local th=texture.getHeight and texture:getHeight() or 360
    local sw=math.min(tw,th*L.w/L.h)
    local sh=math.min(th,tw*L.h/L.w)
    local sx,sy=(tw-sw)/2,(th-sh)/2
    local radius=L.radius
    local function band(y,bottom,inset)
        local width=L.w-2*inset
        panel:drawSubTexture(texture,sx+sw*inset/L.w,sy+sh*y/L.h,sw*width/L.w,sh*(bottom-y)/L.h,
            L.x+inset,L.y+y,width,bottom-y,1,1,1,1)
    end
    for y=0,radius-1,2 do
        local bottom=math.min(y+2,radius)
        local dy=radius-(y+bottom)/2
        local inset=math.floor(radius-math.sqrt(radius*radius-dy*dy)+.5)
        band(y,bottom,inset)
        band(L.h-bottom,L.h-y,inset)
    end
    band(radius,L.h-radius,0)
end

function S.draw(panel,d,on,own,busy)
    local U=PZVideoPlaybackUI
    local L=panel.layout
    local px,xp=L.pixel,L.xPixel
    local T=CamRecorderText
    local function label(value,x,y,w,color,font)
        local r,g,b=.87,.89,.84
        if color=="green" then r,g,b=.66,.85,.57
        elseif color=="amber" then r,g,b=.99,.75,.39
        elseif color=="dim" then r,g,b=.65,.72,.72 end
        if L.atlas and font==UIFont.Medium then
            Skin.text(panel,L.atlas,value,xp(x),px(y),xp(x+w)-xp(x),math.max(10,px(17)),r,g,b,1)
        else panel:drawText(U.fit(value,xp(x+w)-xp(x),font),xp(x),px(y),r,g,b,1,font or UIFont.Small) end
    end
    local function box(x,y,w,h,r,g,b)
        panel:drawRect(xp(x),px(y),xp(x+w)-xp(x),px(h),.88,.062,.087,.105)
        panel:drawRectBorder(xp(x),px(y),xp(x+w)-xp(x),px(h),1,r,g,b)
    end
    if L.shell then Skin.drawShell(panel,L)
    else box(0,0,1280,683,.36,.44,.48) end
    if L.cameraIcon then panel:drawTextureScaled(L.cameraIcon,xp(55),px(29),xp(55+(26))-xp(55),px(26),1,1,1,1) end
    label(U.name(panel.camera),94,35,307,"text",UIFont.Medium)
    panel:drawRect(xp(594),px(33),xp(621)-xp(594),px(24),1,.20,.19,.14)
    panel:drawRect(xp(599),px(38),xp(616)-xp(599),px(14),1,on and .47 or .18,on and .83 or .21,.14)
    if on then panel:drawRect(xp(602),px(40),xp(613)-xp(602),px(4),.90,.79,1,.44) end
    local memory=d.memory
    local texture=on and FixedProbe.previewTexture()
    if texture then drawGlass(panel,texture,L)
    else label(T(on and "DeviceWaiting" or "DeviceNoPower"),66,295,644,"dim") end
    if d.recordingEnabled==true and on and (own or CamRecorderAccess and CamRecorderAccess.recording(panel.camera)) then
        panel:drawRect(xp(66),px(112),px(7),px(7),1,.95,.12,.08)
        label("REC",80,107,55,"text")
    end
    if panel.notice then label(panel.notice,165,640,565,"dim") end
    local usage=memory and (busy and VideoMemory.cachedStatus(memory.id) or panel.usage) or ""
    local _,used,capacity=U.usageRatio(usage)
    label(memory and memory.name or T("DeviceMemory"),129,564,169,"text",UIFont.Medium)
    label(capacity>0 and string.format(T("DeviceCapacity"),used,capacity)
        or T(memory and "DeviceReadingCard" or "DeviceNoCard"),129,592,169,"dim")
    label(T("MotionLabel"),523,564,235,"text",UIFont.Medium)
    label(T(d.motionSensor and "MotionPresent" or "MotionEmpty"),523,592,235,d.motionSensor and "green" or "dim")
    if panel.accessPanel then return end
    box(808,94,426,269,.39,.55,.57)
    label(T("SecurityFraming"),828,108,390,"text",UIFont.Medium)
    label(T("SecurityFramingHelp"),828,130,390,"dim")
    label("Zoom",830,283,43,"dim")
    box(808,380,426,246,.60,.45,.25)
    label(T("SecurityMount"),828,395,385,"amber",UIFont.Medium)
    label(T("SecurityMountHelp"),828,419,385,"dim")
    local mount=panel.camera:getModData().pzVideoMount
    local post=mount and mount.kind=="post"
    label(T("SecurityMountHeight"),828,460,174)
    label(T(post and "SecurityMountRotation" or "SecurityMountLateral"),828,513,174)
    label(T("SecurityMountDepth"),828,566,174)
    if mount then
        label(string.format("%.2f",mount.height or 0),1004,460,88,"dim")
        local edge=mount.edge or mount.side
        local lateral=edge=="N" and mount.x or mount.y
        label(post and string.format("%+.0f\194\176",mount.yaw or 0)
            or string.format("%+.2f",(lateral or .5)-.5),1004,513,88,"dim")
        label(string.format("%+.2f",mount.depth or 0),1004,566,88,"dim")
    end
end
