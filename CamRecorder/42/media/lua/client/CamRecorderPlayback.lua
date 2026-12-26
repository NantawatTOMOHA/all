require "CamRecorderAudio"
require "CamRecorderMotion"
require "CamRecorderEscape"
require "ISUI/ISPanel"
require "CamRecorderZoomSlider"
require "CamRecorderViewfinder"
require "CamRecorderDeviceSkin"
require "CamRecorderSecurityCameraUI"
require "CamRecorderImekagiUI"
require "CamRecorderFamilyUI"
require "ISUI/ISButton"
require "ISUI/ISTextBox"
require "ISUI/ISScrollingListBox"
require "ISUI/ISModalDialog"
require "ISUI/ISContextMenu"
require "RadioCom/ISUIRadio/ISItemDropBox"
require "CamRecorderMemory"
require "PZVideoLocale"

PZVideoPlaybackUI={}
local U=PZVideoPlaybackUI
local Skin=CamRecorderDeviceSkin
local SecurityUI=CamRecorderSecurityCameraUI
local ImekagiUI=CamRecorderImekagiUI
local panel
function U.visible() return panel~=nil and panel:getIsVisible() end
function U.remoteVisible() return U.visible() and panel.remoteTerminal~=nil end
local PlayerPanel=ISPanel:derive("PZVideoPlaybackPanel")
local MemorySlot=ISItemDropBox:derive("PZVideoMemorySlot")
local SeekBar=ISPanel:derive("PZVideoSeekBar")
local fovs={45,60,75}
local function playback(p)
    if not p.remoteTerminal then return VideoPlayer end
    local function state() return CamRecorderScreens and CamRecorderScreens.state(p.remoteTerminal,p.remoteSlot) end
    local function key() return CamRecorderScreens and CamRecorderScreens.displayKey(p.remoteTerminal,p.remoteSlot) end
    local function publish(position,playing)
        local current=state();local ids=current and current.ids or p.sharedIds
        if not ids or ids=="" then return false end
        return CamRecorderScreens.send(p.remoteTerminal,p.remoteSlot,p.camera,ids,position,playing)
    end
    local function pendingSeek(s)
        local seek=p.sharedSeek
        if seek and (seek.ids~=(s and s.ids or p.sharedIds) or getTimestampMs()>=seek.expires
            or (seek.sent and s and s~=seek.previous and math.abs((s.position or 0)-seek.position)<.01)) then
            p.sharedSeek=nil;return nil
        end
        return seek
    end
    local function time(s)
        local seek=pendingSeek(s)
        return seek and seek.position or CamRecorderScreens.position(s)
    end
    local function seekTo(position,s)
        local ids=s and s.ids or p.sharedIds
        if not ids or ids=="" then return end
        local now=getTimestampMs()
        p.sharedSeek={position=math.max(0,math.min(s and s.duration or VideoPlayer.duration(),position)),
            ids=ids,due=now+45,expires=now+1500}
    end
    return {
        texture=function() local k=key();return k and SharedScreenPlayer and SharedScreenPlayer.texture(k) end,
        time=function() return time(state()) end,
        duration=function() local s=state();return s and s.duration or VideoPlayer.duration() end,
        playing=function() local s=state();return s and s.playing==true or false end,
        gameDate=function() return "" end,
        tick=function()
            local s=state();local seek=pendingSeek(s)
            if seek and not seek.sent and getTimestampMs()>=seek.due then
                seek.previous=s
                seek.sent=publish(seek.position,s and s.playing==true)
                if not seek.sent then p.sharedSeek=nil end
            end
            key()
        end,
        toggle=function() local s=state();local at=time(s);p.sharedSeek=nil;publish(at,not(s and s.playing)) end,
        seek=function(delta) local s=state();seekTo(time(s)+delta,s) end,
        seekTo=function(position) seekTo(position,state()) end,
        stop=function() p.sharedSeek=nil;publish(0,false) end
    }
end

local function powered(p) if p.remoteTerminal then return PZVideoSecurityTerminal.powered(p.remoteTerminal) end;return PZVideoPower and PZVideoPower.on(p.camera) or not PZVideoPower and p.camera:getModData().pzVideoCamera.powered==true end
local function review(p) return p.remoteTerminal~=nil or p.outputTV~=nil or PZVideoDevices.canPlayback(p.camera) end
local function inHand(p) return not p.remoteTerminal and not p.outputTV and PZVideoDevices.heldSide(p.camera,p.playerNum)~=nil end
local function portable(p) return p.camera:getModData().pzVideoCamera.portable==true end
local function analogMode(camera,outputTV,remoteTerminal)
    if remoteTerminal or camera:getFullType()~="CamRecorder.VideoCameraVHSPreview" then return end
    if outputTV then return "rca" end
    return (PZVideoDevices.isFixture(camera) or camera:getWorldItem()) and "live" or "hand"
end
local hubIcons={}
local function hubIcon(name)
    if hubIcons[name]==nil then hubIcons[name]=getTexture("media/ui/CamRecorderHub/"..name..".png") or false end
    return hubIcons[name] or nil
end
local function batteryTexture()
    local icon="Battery"
    local manager=getScriptManager and getScriptManager()
    local script=manager and manager:getItem("Base.Battery")
    if script and script:getIcon() then icon=script:getIcon() end
    return getTexture("Item_"..icon) or hubIcon("battery")
end
local function sandbox()
    if not SandboxVars then return nil end
    -- Old worlds keep their saved technical table; new worlds use the public CamRecorder id.
    return SandboxVars.CamRecorder or SandboxVars.CamRecorder
end
local frameRates={2,5,8,10,15}
local camcorderFrameRates={10,15,20,30,60}
local resolutions={240,480,720,960,1440}
local function handheld(camera)
    return camera and not PZVideoDevices.usesGrid(camera)
end
function U.frameRate(camera)
    local values=sandbox() or {}
    if handheld(camera) or camera and PZVideoDevices.isNative(camera) then return camcorderFrameRates[values.CamcorderCaptureFps or 4] or 30 end
    return frameRates[values.FrameRate or 4] or 10
end
function U.monitorFrameRate() local values=sandbox();return ({1,3,5})[values and values.MonitorFrameRate or 1] or 1 end
function U.resolution(camera)
    local values=sandbox() or {}
    if handheld(camera) then return resolutions[values.CamcorderResolution or 5] or 1440 end
    local value=values.Resolution or 2
    return value==5 and 480 or resolutions[value] or 480
end
function U.compressionIndex(camera)
    local values=sandbox() or {}
    local value=values.Compression
    if handheld(camera) then value=values.CamcorderCompression end
    if value==1 or value==2 then return value end
    return 3
end
function U.applyImageStyle()
    if CamcorderStyle then CamcorderStyle.setProfile(3) end
end
function U.applySandbox(camera)
    local settings=sandbox() or {}
    if FixedProbe and FixedProbe.setRange then FixedProbe.setRange((CamRecorderNet and CamRecorderNet.captureRange and CamRecorderNet.captureRange() or 40)) end
    if RecordingSettings and RecordingSettings.setSecurityRecordAudio then
        RecordingSettings.setSecurityRecordAudio(settings.CctvRecordAudio~=false)
    end
    if PerformancePolicy then PerformancePolicy.configure(({0,15,25,40})[settings.CaptureBudget or 1] or 0,settings.AdaptiveCapture==true) end
    if PerformancePolicy and PerformancePolicy.setDiagnostics then PerformancePolicy.setDiagnostics(settings.PerformanceDiagnostics==true) end
    if EncodeGate then EncodeGate.setLimit(settings.ConcurrentEncoders or 2) end
    if SharedScreenPlayer and SharedScreenPlayer.setDecoderLimit then SharedScreenPlayer.setDecoderLimit(({2,4,8})[settings.ConcurrentPlayback or 3] or 8) end
    U.applyImageStyle()
    local liveUI=(PZVideoSecurityTerminal and PZVideoSecurityTerminal.interfaceVisible and PZVideoSecurityTerminal.interfaceVisible()) or (U.remoteVisible and U.remoteVisible()) or (PZVideoSecurityTV and PZVideoSecurityTV.connected())
    if FixedProbe and FixedProbe.setMonitorCaptureRate then FixedProbe.setMonitorCaptureRate(liveUI and U.frameRate() or U.monitorFrameRate()) end
    if FixedProbe and FixedProbe.setPhysicalFrameRate then FixedProbe.setPhysicalFrameRate(U.monitorFrameRate()) end
    if FixedProbe and FixedProbe.setMonitorFrameRate then FixedProbe.setMonitorFrameRate(U.frameRate()) end
    if FixedProbe and FixedProbe.setBrightness then FixedProbe.setBrightness(100) end
    if RecordingSettings and RecordingSettings.setSecurityCompressionIndex then
        RecordingSettings.setSecurityCompressionIndex(U.compressionIndex())
    end
    if camera then
        if FixedProbe and FixedProbe.setResolution then FixedProbe.setResolution(U.resolution(camera)) end
        if RecordingSettings and RecordingSettings.setDeviceCompressionIndex then
            RecordingSettings.setDeviceCompressionIndex(U.compressionIndex(camera))
        end
    end
end
function U.usageRatio(text)
    local used,capacity=tostring(text):match("([%d%.]+)%s*/%s*([%d%.]+)")
    used,capacity=tonumber(used),tonumber(capacity)
    if not used or not capacity or capacity<=0 then return 0,0,0 end
    return math.max(0,math.min(1,used/capacity)),used,capacity
end
local function timer(seconds)
    seconds=math.max(0,math.floor(seconds or 0))
    return string.format("%02d:%02d:%02d",math.floor(seconds/3600),math.floor(seconds/60)%60,seconds%60)
end

local function accessible(camera,playerNum)
    if PZVideoDevices and PZVideoDevices.isFixture(camera) then return PZVideoFixtures.accessible(camera,playerNum,3) end
    local player=getSpecificPlayer(playerNum)
    if not player or not camera then return false end
    if player:getInventory():contains(camera,true) then return true end
    local world=camera:getWorldItem();local square=world and world:getSquare()
    return square and getCell():getGridSquare(square:getX(),square:getY(),square:getZ())==square
        and square:getWorldObjects():contains(world) and math.abs(player:getZ()-square:getZ())<1
        and (player:getX()-world:getWorldPosX())^2+(player:getY()-world:getWorldPosY())^2<=4
end
function PlayerPanel:close()
    if self.accessPanel then self.accessPanel:close() end
    if not self.outputTV or not PZVideoRCA.isLinked(self.outputTV,self.camera) then VideoPlayer.clear() end
    if self.tab=="aim" or self.tab=="place" then
        PZVideoDevices.savePose()
        if FixedProbe.releaseInspection and FixedProbe.inspecting and FixedProbe.inspecting() then FixedProbe.releaseInspection() end
        FixedProbe.stopLivePreview()
    end
    self:setVisible(false);self.slot:deactivateToolTip();self.batterySlot:deactivateToolTip()
    if PZVideoSecurityTerminal and PZVideoSecurityTerminal.syncWorld then PZVideoSecurityTerminal.syncWorld() end
end
function PlayerPanel:refresh()
    self.familySelected=nil;self.tapeTime=nil
    self.list:clear()
    local memory=self.camera:getModData().pzVideoCamera.memory
    if memory and CamRecorderNet and CamRecorderNet.requestMemory then CamRecorderNet.requestMemory(memory.id) end
    self.memoryId=memory and memory.id or ""
    self.mediaRevision=memory and CamRecorderNet and CamRecorderNet.mediaRevision and CamRecorderNet.mediaRevision[memory.id] or 0
    if memory then
        self.usage=VideoMemory.status(memory.id,memory.capacity)
        self.tapeTime=PZVideoDevices.isTapeMode(self.camera) and VideoMemory.tapeSeconds(memory.id) or nil
        if review(self) then
            if not self.outputTV or VideoPlayer.memoryId()~=memory.id then VideoPlayer.load(memory.id,memory.capacity) end
            for i=0,VideoPlayer.count()-1 do self.list:addItem(VideoPlayer.label(i),i) end
        else VideoPlayer.clear() end
    else self.usage=CamRecorderText("DeviceNoCard");VideoPlayer.clear() end
end
function PlayerPanel:verify(item)
    local id=self.camera:getModData().pzVideoCamera.id
    return accessible(self.camera,self.playerNum) and not (FixedProbe.recordingActive and FixedProbe.recordingActive(id))
        and not self.camera:getModData().pzVideoCamera.memory
        and PZVideoMemoryItems.accepts(self.camera,item)
        and getSpecificPlayer(self.playerNum):getInventory():contains(item,true)
end
function PlayerPanel:insert(items)
    for _,item in ipairs(items) do
        if self:verify(item) and PZVideoMemoryItems.insert(self.camera,item,self.playerNum) then
            ISMouseDrag.dragging=nil;ISMouseDrag.draggingFocus=nil;self:refresh();return
        end
    end
end
function PlayerPanel:eject(drag)
    if not accessible(self.camera,self.playerNum) then return end
    local ok,item=PZVideoMemoryItems.remove(self.camera,self.playerNum)
    if ok then
        self:refresh()
        if drag and item then ISMouseDrag.dragging={item};ISMouseDrag.draggingFocus=self.slot
        elseif drag and CamRecorderNet and CamRecorderNet.dragReturnedMemory then CamRecorderNet.dragReturnedMemory(self.camera:getModData().pzVideoCamera.id) end
    end
end
function PlayerPanel:verifyBattery(item)
    return PZVideoPower and not self.outputTV and not PZVideoDevices.usesGrid(self.camera)
        and accessible(self.camera,self.playerNum) and not (PZVideoPower.recording and PZVideoPower.recording(self.camera))
        and not (PZVideoPower.busy and PZVideoPower.busy(self.camera))
        and not self.camera:getModData().pzVideoCamera.battery
        and item:getFullType()=="Base.Battery" and item:getCurrentUsesFloat()>0
        and getSpecificPlayer(self.playerNum):getInventory():contains(item,true)
end
function PlayerPanel:insertBattery(items)
    for _,item in ipairs(items) do
        if self:verifyBattery(item) and PZVideoPower.insert(self.camera,item,self.playerNum) then
            ISMouseDrag.dragging=nil;ISMouseDrag.draggingFocus=nil;self.notice=nil
            if powered(self) then self.powerWasOn=true;self:startLive() end
            return
        end
    end
end
function PlayerPanel:ejectBattery(drag)
    if not PZVideoPower or not accessible(self.camera,self.playerNum) then return end
    local ok,item=PZVideoPower.remove(self.camera,self.playerNum)
    if ok and drag and item then ISMouseDrag.dragging={item};ISMouseDrag.draggingFocus=self.batterySlot
    elseif ok and drag and PZVideoPower.dragReturned then PZVideoPower.dragReturned(self.camera) end
end
function CamRecorderSlotMenu(slot,x,y)
    if slot.isLocked then return false end
    local owner=slot.functionTarget;local player=slot.player or getSpecificPlayer(owner.playerNum)
    if not player then return false end
    local menu=ISContextMenu.get(owner.playerNum,slot:getAbsoluteX()+x,slot:getAbsoluteY()+y)
    if slot.boxOccupied then
        if slot.onItemRemove then menu:addOption(CamRecorderText((slot.camRecorderTape or slot~=owner.batterySlot and PZVideoDevices.isTapeMode(owner.camera)) and "RemoveTape" or "DeviceEject"),owner,slot.onItemRemove) end
        if owner.layout and owner.layout.analog and slot==owner.slot then
            menu:addOption((PZVideoDevices.isTapeMode(owner.camera) and "Borrar cinta" or CamRecorderText("DeviceFormat")),owner,PlayerPanel.formatMemory)
        end
    else
        local kinds=slot.camRecorderTypes or (slot.ejectMethod=="ejectBattery" and {"Base.Battery"} or {"CamRecorder.VideoMemoryPrototype","CamRecorder.VideoMemory32","CamRecorder.VideoMemory64"})
        local count=0
        for _,kind in ipairs(kinds) do
            local items=player:getInventory():getAllTypeRecurse(kind)
            for i=0,items:size()-1 do local item=items:get(i)
                if slot.onVerifyItem(owner,item) then
                    count=count+1
                    local label=item:getName()
                    if kind=="Base.Battery" then label=label.." ("..math.floor(item:getCurrentUsesFloat()*100).."%)" end
                    menu:addOption(CamRecorderText("SlotInsert",label),slot,function(target,selected)
                        if not target.isLocked and target.onVerifyItem(target.functionTarget,selected) then target.onItemDropped(target.functionTarget,{selected}) end
                    end,item)
                end
            end
        end
        if count==0 then local option=menu:addOption(CamRecorderText("SlotNoItems"),nil,nil);option.notAvailable=true end
    end
    return true
end
function MemorySlot:onRightMouseUp(x,y) return CamRecorderSlotMenu(self,x,y) end
function MemorySlot:onMouseDown(x,y)
    if self.boxOccupied and not self.isLocked then self.dragStartX=x;self.dragStartY=y end
    return true
end
function MemorySlot:onMouseMove(dx,dy)
    ISItemDropBox.onMouseMove(self,dx,dy)
    if self.dragStartX and isMouseButtonDown(0) and not self.isLocked
        and (math.abs(self:getMouseX()-self.dragStartX)+math.abs(self:getMouseY()-self.dragStartY)>5) then
        self.dragStartX=nil;self.functionTarget[self.ejectMethod or "eject"](self.functionTarget,true)
    end
end
function MemorySlot:onMouseMoveOutside(dx,dy)
    self:onMouseMove(dx,dy);ISItemDropBox.onMouseMoveOutside(self,dx,dy)
end
function MemorySlot:onMouseUp(x,y)
    self.dragStartX=nil
    ISItemDropBox.onMouseUp(self,x,y)
end
function MemorySlot:onMouseUpOutside(x,y)
    self.dragStartX=nil
    -- Extracted item already belongs to the inventory, including a cancelled drag.
    if ISMouseDrag.draggingFocus==self then ISMouseDrag.dragging=nil;ISMouseDrag.draggingFocus=nil end
end
function MemorySlot:render()
    if self.familySlot then CamRecorderFamilyUI.slotRender(self);return end
    ISItemDropBox.render(self)
    if self.boxOccupied and not self.storedItemTex then
        local art=self.ejectMethod=="ejectBattery" and hubIcon("battery")
        if art then self:drawTextureScaled(art,8,8,48,48,1,1,1,1)
        else
            self:drawRect(13,5,38,54,1,.12,.16,.18)
            self:drawRectBorder(13,5,38,54,1,.65,.72,.75)
            for x=18,42,6 do self:drawRect(x,10,4,12,1,.85,.68,.27) end
            self:drawText("PZ",23,28,.95,.95,.95,1,UIFont.Small)
        end
    end
end
function U.readerSlot(owner,x,y,size,insert,eject,verify)
    local slot=MemorySlot:new(x,y,size,size,false,owner,insert,eject,verify,nil)
    slot:initialise();slot.player=getSpecificPlayer(owner.playerNum)
    slot:setToolTip(true,CamRecorderText("DeviceCardTip"))
    slot.doInvalidHighlight=false
    owner:addChild(slot)
    return slot
end
function PlayerPanel:choose(index)
    self.seekBar.dragTime=nil;self.sharedSeek=nil
    if self.remoteTerminal then if VideoPlayer.prepare and VideoPlayer.prepare(index) then self.sharedIds=VideoPlayer.sourceIds();CamRecorderScreens.send(self.remoteTerminal,self.remoteSlot,self.camera,self.sharedIds,0,false) end;return end
    if self.tab=="recordings" and powered(self) and review(self) then VideoPlayer.select(index) end
end
function PlayerPanel:confirmDelete(button)
    if CamRecorderAccess and not CamRecorderAccess.can(self.camera,"admin",self.playerNum) then return end
    if button.internal~="YES" then return end
    if PZVideoDevices.isTapeMode(self.camera) then self:confirmFormat(button);return end
    if VideoPlayer.deleteSelected and VideoPlayer.deleteSelected() then
        self.notice=CamRecorderText("DeviceDeleted");self:refresh()
    else self.notice=CamRecorderText("DeviceDeleteFailed") end
end
function PlayerPanel:deleteRecording()
    if CamRecorderAccess and not CamRecorderAccess.can(self.camera,"admin",self.playerNum) then return end
    local row=self.list.items and self.list.items[self.list.selected]
    if not row then self.notice=CamRecorderText("DeviceSelectRecording");return end
    local dialog=ISModalDialog:new(0,0,360,130,(PZVideoDevices.isTapeMode(self.camera) and CamRecorderFamilyUI.text("¿Borrar todo el vídeo de esta cinta?","Erase all video on this tape?") or CamRecorderText("DeviceDeleteConfirm")),true,self,PlayerPanel.confirmDelete,self.playerNum)
    dialog:initialise();CamRecorderEscape.attach(dialog,CamRecorderEscape.cancelDialog);dialog:addToUIManager()
end
function PlayerPanel:confirmFormat(button)
    if CamRecorderAccess and not CamRecorderAccess.can(self.camera,"admin",self.playerNum) then return end
    if button.internal~="YES" then return end
    local d=self.camera:getModData().pzVideoCamera
    if not accessible(self.camera,self.playerNum) or self.outputTV or not d.memory or FixedProbe.recordingActive(d.id) then return end
    if PZVideoDevices.isTapeMode(self.camera) and isClient() then CamRecorderNet.memoryAction(self.camera,"format",nil,self.playerNum);return end
    -- Devices without playback still format their own inserted card, never a stale player source.
    if VideoPlayer.memoryId()~=d.memory.id then VideoPlayer.load(d.memory.id,d.memory.capacity) end
    if VideoPlayer.formatCard and VideoPlayer.formatCard() then
        self.notice=CamRecorderText("DeviceFormatted");self:refresh()
    else self.notice=CamRecorderText("DeviceFormatFailed") end
end
function PlayerPanel:formatMemory()
    if CamRecorderAccess and not CamRecorderAccess.can(self.camera,"admin",self.playerNum) then return end
    local memory=self.camera:getModData().pzVideoCamera.memory
    if memory and CamRecorderNet and CamRecorderNet.requestMemory then CamRecorderNet.requestMemory(memory.id) end
    if not memory then self.notice=CamRecorderText("DeviceMissingCard");return end
    local dialog=ISModalDialog:new(0,0,390,130,(PZVideoDevices.isTapeMode(self.camera) and CamRecorderFamilyUI.text("¿Borrar todo el vídeo de esta cinta?","Erase all video on this tape?") or CamRecorderText("DeviceFormatConfirm")),true,self,PlayerPanel.confirmFormat,self.playerNum)
    dialog:initialise();CamRecorderEscape.attach(dialog,CamRecorderEscape.cancelDialog);dialog:addToUIManager()
end
function SeekBar:targetAt(x)
    local p=self.owner
    if self.reader then
        if not p.readerSeekEnabled then return end
        local duration=self.reader.duration()
        if self.width>0 and duration>0 then return math.max(0,math.min(1,x/self.width))*duration,self.reader end
        return
    end
    if p.tab~="recordings" or not powered(p) or self.width<=0 then return end
    if not p.remoteTerminal and FixedProbe.recordingActive(p.camera:getModData().pzVideoCamera.id) then return end
    local player=playback(p);local duration=player.duration()
    if duration>0 then return math.max(0,math.min(1,x/self.width))*duration,player end
end
function SeekBar:onMouseDown(x,y)
    self.dragTime=self:targetAt(x);self.lastPreview=nil;self.lastTarget=nil
    return self.dragTime~=nil
end
function SeekBar:onMouseMove(dx,dy)
    if not self.dragTime then return end
    local target,player=self:targetAt(self:getMouseX())
    self.dragTime=target
    if not target or self.owner.remoteTerminal then return end
    local now=getTimestampMs()
    if player.seekTo and target~=self.lastTarget and (not self.lastPreview or now-self.lastPreview>=180) then
        player.seekTo(target);self.lastPreview=now;self.lastTarget=target
    end
end
function SeekBar:onMouseMoveOutside(dx,dy) self:onMouseMove(dx,dy) end
function SeekBar:onMouseUp(x,y)
    local target,player=self:targetAt(x)
    self.dragTime=nil
    if target then
        if player.seekTo then player.seekTo(target) else player.seek(target-player.time()) end
    end
    return true
end
function SeekBar:onMouseUpOutside(x,y)
    if self.dragTime then return self:onMouseUp(x,y) end
end
function U.readerSeek(owner,x,y,width,height,player)
    local bar=SeekBar:new(x,y,width,height)
    bar:initialise();bar.owner=owner;bar.reader=player;bar.background=false
    owner:addChild(bar)
    return bar
end
function PlayerPanel:startLive()
    if not powered(self) or (self.tab~="aim" and self.tab~="place") then return false end
    local id=self.camera:getModData().pzVideoCamera.id
    local other=FixedProbe.busy() and FixedProbe.recordingActive and not FixedProbe.recordingActive(id)
    if FixedProbe.deviceId()~=id or not FixedProbe.busy() or other then
        if not PZVideoDevices.selectForDevice(self.camera,self.playerNum) then self.notice=CamRecorderText("DeviceEquip");return false end
    end
    if other then self.notice=CamRecorderText("DeviceOtherRecording") end
    return FixedProbe.startLivePreview(U.frameRate(self.camera))
end
-- Held in either hand means player view; lying in the world means fixed view.
function PlayerPanel:syncMode()
    if self.remoteTerminal then return end
    if self.outputTV or PZVideoDevices.isSecurity(self.camera) or PZVideoDevices.isFixture(self.camera) then return end
    local want=nil
    if PZVideoDevices.heldSide(self.camera,self.playerNum) then want=true elseif self.camera:getWorldItem() then want=false end
    if want==nil or FixedProbe.busy() then self.modeTried=nil;return end
    if portable(self)==want and (not FixedProbe.playerView or FixedProbe.playerView()==want) then self.modeTried=nil;return end
    self.modeTried=want
    if PZVideoDevices.setMode(self.camera,want,self.playerNum) then self.modeTried=nil;self.notice=nil;self:startLive() end
end
function PlayerPanel:togglePower()
    local d=self.camera:getModData().pzVideoCamera
    if PZVideoDevices.isSecurity(self.camera) then
        self.notice=PZVideoPower.hasSupply(self.camera) and CamRecorderText("DeviceAutoPower") or CamRecorderText("DeviceNoPower")
        return
    end
    if not d.powered and PZVideoPower and not PZVideoPower.hasSupply(self.camera) then self.notice=PZVideoPower.status(self.camera);return end
    if not d.powered and FixedProbe.busy() and FixedProbe.deviceId()~=d.id then
        d.powered=true;self.powerWasOn=true
        if PZVideoPower and PZVideoPower.persist then PZVideoPower.persist(self.camera,self.playerNum) end;self.notice=CamRecorderText("DeviceOtherPower");return
    end
    d.powered=not d.powered;self.notice=nil
    self.powerWasOn=d.powered
    if PZVideoPower and PZVideoPower.persist then PZVideoPower.persist(self.camera,self.playerNum) end
    PZVideoDevices.persist(self.camera)
    if d.powered then self:startLive()
    else
        d.watch=nil
        if FixedProbe.deviceId()==d.id then FixedProbe.stop() end
        FixedProbe.stopLivePreview();VideoPlayer.stop();PZVideoDevices.savePose()
    end
end
function PlayerPanel:switchTab(tab)
    local fixture=PZVideoDevices.isFixture(self.camera) and PZVideoFixtures
    local mounted=fixture and not PZVideoDevices.isNative(self.camera) and PZVideoFixtures.kind(self.camera)~="floor"
    if self.layout.analog=="hand" then tab="hardware"
    elseif inHand(self) then tab=review(self) and "recordings" or "hardware"
    elseif self.outputTV or self.remoteTerminal then tab="recordings"
    elseif tab=="recordings" and review(self) then tab="recordings"
    else tab="aim" end
    if (self.tab=="aim" or self.tab=="place") and tab~=self.tab then FixedProbe.stopLivePreview();PZVideoDevices.savePose() end
    self.tab=tab;self.notice=nil
    if tab=="aim" or tab=="place" then VideoPlayer.stop();self:startLive() end
    for _,widget in ipairs(self.recordWidgets) do widget:setVisible(tab=="recordings" and review(self)) end
    for _,widget in ipairs(self.aimWidgets) do widget:setVisible(tab=="aim") end
    local automatic=PZVideoDevices.isSecurity(self.camera)
    for _,widget in ipairs(self.captureWidgets) do widget:setVisible(tab~="hardware" and tab~="recordings" and not self.outputTV and not automatic) end
    local post=fixture and PZVideoFixtures.kind(self.camera)=="post"
    for _,widget in ipairs(self.placeWidgets) do widget:setVisible(tab=="place" and (not widget.cardinal or post)) end
    self.liveTab:setVisible(not self.layout.security and (not self.layout.analog or self.layout.family and not self.layout.hand) and not inHand(self) and not self.outputTV and not self.remoteTerminal)
    self.recordTab:setVisible(not self.layout.analog and review(self))
    if not self.layout.skin then self.recordTab:setX(inHand(self) and 14 or 154) end
    self.aimTab:setVisible(false);self.placeTab:setVisible(false)
    self.installationButton:setVisible(not self.layout.security and tab=="aim" and mounted and not self.outputTV or false)
    local function tabColor(on) return {r=on and .3 or .12,g=on and .36 or .14,b=on and .2 or .11,a=1} end
    self.aimTab.backgroundColor=tabColor(tab=="aim");self.placeTab.backgroundColor=tabColor(tab=="place")
    self.liveTab.backgroundColor=tabColor(tab=="aim");self.recordTab.backgroundColor=tabColor(tab=="recordings")
    if self.accessButton then self.accessButton:setVisible(not self.remoteTerminal and CamRecorderAccess.can(self.camera,"ownerAccess",self.playerNum));self.accessButton.backgroundColor=tabColor(tab=="access") end
end
function PlayerPanel:adjust(yaw,pitch)
    if CamRecorderAccess and not CamRecorderAccess.can(self.camera,"control",self.playerNum) then return end
    if powered(self) and self.tab=="aim" and FixedProbe.deviceId()==self.camera:getModData().pzVideoCamera.id and FixedProbe.adjustAim(yaw,pitch,0) then PZVideoDevices.savePose() end
end
function PlayerPanel:fovIndex()
    local fov=self.camera:getModData().pzVideoCamera.fov or 60
    return fov<=45 and 1 or fov>=75 and 3 or 2
end
function PlayerPanel:zoom(step)
    if CamRecorderAccess and not CamRecorderAccess.can(self.camera,"control",self.playerNum) then return end
    local id=self.camera:getModData().pzVideoCamera.id
    if not powered(self) or (FixedProbe.recordingActive and FixedProbe.recordingActive(id)) or self.tab~="aim" or FixedProbe.deviceId()~=id then return end
    local index=math.max(1,math.min(#fovs,self:fovIndex()-step))
    if FixedProbe.setFov(fovs[index]) then self.camera:getModData().pzVideoCamera.fov=fovs[index];PZVideoDevices.savePose() end
end
function PlayerPanel:setLens(fov)
    if inHand(self) or not powered(self) or self.tab~="aim" then return end
    if CamRecorderAccess and not CamRecorderAccess.can(self.camera,"control",self.playerNum) then return end
    local d=self.camera:getModData().pzVideoCamera
    if FixedProbe.deviceId()~=d.id then return end
    if FixedProbe.setFov(fov) then d.fov=fov;PZVideoDevices.savePose() end
end
function PlayerPanel:resetView()
    if CamRecorderAccess and not CamRecorderAccess.can(self.camera,"control",self.playerNum) then return end
    local id=self.camera:getModData().pzVideoCamera.id
    if not powered(self) or (FixedProbe.recordingActive and FixedProbe.recordingActive(id)) or FixedProbe.deviceId()~=id then return end
    if not FixedProbe.resetAim() and self.layout.skin then return end
    if FixedProbe.setFov(60) then
        self.camera:getModData().pzVideoCamera.fov=60
        local slider=self.zoomSlider
        slider.dragging=false;slider.moving=false;slider.sent=60
        slider:setValue(60)
    end
    PZVideoDevices.savePose()
end
function U.vhsReady(camera)
    if not PZVideoDevices.isTapeMode(camera) or not CamRecorderNet or not isClient() then return true end
    local d=camera:getModData().pzVideoCamera
    if not d or not d.memory then return false end
    CamRecorderNet.requestMemory(d.memory.id)
    return not CamRecorderNet.memorySyncing(d.memory.id) and CamRecorderNet.acquire(camera)
end
function PlayerPanel:record()
    local d=self.camera:getModData().pzVideoCamera
    if PZVideoDevices.isNative(self.camera) and d.memory and d.memory.capacity~=268435456 then
        self.notice=CamRecorderText("ImekagiLegacyCard");return
    end
    if PZVideoDevices.isSecurity(self.camera) then PZVideoDevices.setSecurityRecording(self.camera,true,self.playerNum);return end
    if not powered(self) or (self.tab~="aim" and self.tab~="place") or not d.memory then self.notice=CamRecorderText("DeviceRecordCard");return end
    if not U.vhsReady(self.camera) then self.notice=CamRecorderText("ServerLease");return end
    if FixedProbe.deviceId()==d.id then
        local security=PZVideoDevices.isSecurity(self.camera) and PZVideoDevices.isFixture(self.camera)
        d.watch=security or nil
        if FixedProbe.setOverwrite then FixedProbe.setOverwrite(security and true or false) end
        if security and FixedProbe.setRange then FixedProbe.setRange((CamRecorderNet and CamRecorderNet.captureRange and CamRecorderNet.captureRange() or 40)) end
        U.applySandbox(self.camera);self.notice=nil;FixedProbe.recordManual(getGameTime():getWorldAgeHours(),U.frameRate(self.camera))
    end
end
function PlayerPanel:stopRecord()
    local d=self.camera:getModData().pzVideoCamera
    if PZVideoDevices.isSecurity(self.camera) then PZVideoDevices.setSecurityRecording(self.camera,false,self.playerNum);return end
    d.watch=nil
    if FixedProbe.deviceId()==d.id then FixedProbe.stop() end
end
function PlayerPanel:rename()
    local core=getCore and getCore()
    local x=core and math.floor(core:getScreenWidth()/2-150) or 200
    local y=core and math.floor(core:getScreenHeight()/2-75) or 200
    local box=ISTextBox:new(x,y,300,150,CamRecorderText("DeviceRenameTitle"),self.camera:getModData().pzVideoCamera.name or "",self,PlayerPanel.onRename,self.playerNum)
    box:initialise();CamRecorderEscape.attach(box,CamRecorderEscape.cancelDialog);box:addToUIManager()
end
function PlayerPanel:onRename(button)
    if button.internal=="OK" then PZVideoDevices.rename(self.camera,button.parent.entry:getText()) end
end
-- Shared device palette and bounded text, also used by the TV channel controller.
U.colors={text={.86,.87,.75},dim={.59,.63,.52},line={.39,.43,.32},green={.60,.78,.40},amber={.96,.64,.23}}
function U.fit(text,width,font)
    text=tostring(text or "");font=font or UIFont.Small
    local manager=getTextManager()
    local function measure(s) return manager:MeasureStringX(font,s) end
    if measure(text)<=width then return text end
    -- Kahlua's gsub can loop forever on the previous UTF-8 end-of-string
    -- pattern. Remove exactly one complete codepoint with byte operations.
    while #text>0 and measure(text.."...")>width do
        local first=#text
        while first>1 do
            local byte=string.byte(text,first)
            if not byte or byte<128 or byte>=192 then break end
            first=first-1
        end
        text=string.sub(text,1,first-1)
    end
    return text.."..."
end
function U.text(p,text,x,y,width,color,font)
    local c=U.colors[color or "text"]
    local L=p.camcorderLayout or p.layout
    if L and L.skin and Skin.text(p,L.atlas,tostring(text or ""),x,y,width,Skin.textSize(L,font==UIFont.Medium),c[1],c[2],c[3],1) then return end
    p:drawText(U.fit(text,width,font),x,y,c[1],c[2],c[3],1,font or UIFont.Small)
end
function U.name(camera)
    local d=camera:getModData().pzVideoCamera
    return d.name or PZVideoDevices.label(camera)
end
local function frame(p,x,y,w,h)
    p:drawRect(x,y,w,h,1,.075,.085,.067);p:drawRectBorder(x,y,w,h,1,.39,.43,.32)
end
local function bar(p,x,y,w,fill)
    p:drawRect(x,y,w,12,1,.055,.065,.045);p:drawRectBorder(x,y,w,12,1,.39,.43,.32)
    if fill>0 then p:drawRect(x+2,y+2,math.floor((w-4)*math.min(1,fill)),8,1,.48,.65,.29) end
end
-- One immutable viewport per panel: switching tabs never resizes/moves the image.
function U.layout(screenW,screenH)
    local w=math.min(1020,screenW-32);local h=math.min(690,screenH-32)
    local sw=math.floor(math.min(w-280,(h-266)*4/3)/16)*16
    local sh=sw*3/4
    return {width=w,height=h,x=14,y=88,w=sw,h=sh,side=sw+26,sideW=w-sw-40,transport=88+sh+10,hardware=h-100}
end
function PlayerPanel:memoryMenu()
    if self.remoteTerminal or CamRecorderAccess and not CamRecorderAccess.can(self.camera,"admin",self.playerNum) then return end
    if self.outputTV then return end
    local menu=ISContextMenu.get(self.playerNum,self:getAbsoluteX()+self.memoryButton.x,self:getAbsoluteY()+self.memoryButton.y+self.memoryButton.height)
    local memory=self.camera:getModData().pzVideoCamera.memory
    if memory and CamRecorderNet and CamRecorderNet.requestMemory then CamRecorderNet.requestMemory(memory.id) end
    local eject=menu:addOption(CamRecorderText(PZVideoDevices.isTapeMode(self.camera) and "RemoveTape" or "DeviceEject"),self,function(p) p:eject(false) end)
    eject.notAvailable=not memory or self.slot.isLocked
    local format=menu:addOption((PZVideoDevices.isTapeMode(self.camera) and "Borrar cinta" or CamRecorderText("DeviceFormat")),self,PlayerPanel.formatMemory)
    format.notAvailable=not memory or FixedProbe.recordingActive(self.camera:getModData().pzVideoCamera.id)
end

function PlayerPanel:drawAnalog(d,on,own,busy,player)
    local L=self.layout
    local px,xp=L.pixel,L.xPixel
    local live=L.analog=="live"
    local rca=L.analog=="rca"
    local memory=d.memory
    if live or rca then
        local x,y,w,h=L.x,L.y,L.w,L.h
        local texture=on and (rca and player.texture() or live and FixedProbe.previewTexture())
        self:drawRect(x-2,y-2,w+4,h+4,1,.027,.028,.028)
        if texture then
            local videoHeight=w*3/4
            self:drawTextureScaled(texture,x,y+(h-videoHeight)/2,w,videoHeight,1,1,1,1)
        end
        Skin.drawShell(self,L)
        if not texture then
            local syncing=memory and CamRecorderNet and CamRecorderNet.memorySyncing and CamRecorderNet.memorySyncing(memory.id)
            local message=not on and "DeviceTurnOn" or live and "DeviceWaiting"
                or not memory and "DeviceInsertCard" or syncing and "DeviceSyncingRecordings" or "DeviceSelectRecording"
            U.text(self,CamRecorderText(message),x+px(24),y+math.floor(h/2),w-px(48),"dim")
        end
        local heading=CamRecorderText(rca and "AnalogPlayback" or "CamcorderLiveTab")
        Skin.centerText(self,heading,xp(530),px(28),xp(530+(605))-xp(530),px(37),.94,.88,.76)
        if rca then
            U.text(self,"AV IN",x+px(28),y+px(22),px(140),"green",UIFont.Medium)
            U.text(self,CamRecorderText("DeviceRecordings"),xp(1323),px(145),xp(1323+(298))-xp(1323),"text",UIFont.Medium)
            if not memory or #self.list.items==0 then
                U.text(self,CamRecorderText(memory and "DeviceNoRecordings" or "DeviceInsertCard"),xp(1323),px(206),xp(1323+(298))-xp(1323),"dim")
            end
            local duration=player.duration()
            local at=math.min(duration,self.seekBar.dragTime or player.time())
            U.text(self,timer(at).." / "..timer(duration),x+w-px(325),y+h-px(48),px(306),"amber",UIFont.Medium)
            Skin.track(self,self.seekBar.x,self.seekBar.y,self.seekBar.width,self.seekBar.height,
                duration>0 and at/duration or 0,duration>0 and on,self.seekBar.dragTime~=nil,true)
            if L.ports then self:drawTextureScaled(L.ports,xp(1252),px(770),xp(1252+(290))-xp(1252),px(129),1,1,1,1) end
            U.text(self,self.notice or d.name or "",xp(405),px(34),xp(405+(270))-xp(405),"dim")
            return
        end
        U.text(self,CamRecorderText("CamcorderDirection").." / "..CamRecorderText("CamcorderTilt"),
            xp(1326),px(340),xp(1326+(286))-xp(1326),"text")
        if texture then
            CamRecorderViewfinder.drawAnalog(self,{x=x,y=y,w=w,h=h,scale=w>=900 and 3 or 2},
                own,own and FixedProbe.recordingSeconds(d.id) or 0,getGameTime and getGameTime())
        end
        U.text(self,self.notice or d.name or "",xp(403),px(34),xp(403+(270))-xp(403),"dim")
    else
        Skin.drawShell(self,L)
        U.text(self,self.notice or d.name or "",xp(449),px(42),xp(449+(109))-xp(449),"dim")
    end
    local usage=memory and (busy and VideoMemory.cachedStatus(memory.id) or self.usage) or ""
    local _,used,capacity=U.usageRatio(usage)
    local memValue=capacity>0 and string.format("%.1f / %.0f MiB",used,capacity) or "-- / -- MiB"
    if self.tapeTime then local sec=math.max(0,math.floor(self.tapeTime));memValue=string.format("%02d:%02d / 01:30",math.floor(sec/60),sec%60) end
    local charge=d.battery and string.format("%.0f %%",d.battery.charge*100) or "-- %"
    if live then
        for _,well in ipairs({{849,408},{1277,298}}) do
            if L.wells and self.drawSubTexture then
                self:drawSubTexture(L.wells,107,98,255,138,xp(well[1]),px(773),xp(well[1]+well[2])-xp(well[1]),px(132),1,1,1,1)
            else
                self:drawRect(xp(well[1]),px(773),xp(well[1]+well[2])-xp(well[1]),px(132),1,.048,.047,.043)
            end
        end
        U.text(self,(PZVideoDevices.isTapeMode(self.camera) and "VHS / 1:30" or CamRecorderText("DeviceMemory")),xp(869),px(875),xp(869+(144))-xp(869))
        U.text(self,CamRecorderText("AnalogBattery"),xp(1293),px(875),xp(1293+(130))-xp(1293))
        Skin.analogReadout(self,1009,806,220,47,memValue)
        Skin.analogReadout(self,1410,806,140,47,charge)
    else
        Skin.centerText(self,(PZVideoDevices.isTapeMode(self.camera) and "VHS / 1:30" or CamRecorderText("DeviceMemory")),xp(112),px(244),xp(112+(245))-xp(112),px(28),.94,.88,.76)
        Skin.centerText(self,CamRecorderText("AnalogBattery"),xp(426),px(244),xp(426+(245))-xp(426),px(28),.94,.88,.76)
        Skin.analogReadout(self,202,145,146,40,memValue)
        Skin.analogReadout(self,526,145,131,40,charge)
    end
end

function PlayerPanel:prerender()
    if CamRecorderAccess and not CamRecorderAccess.can(self.camera,"view",self.playerNum) then self:close();VideoPlayer.stop();return end
    if self.remoteTerminal and (not powered(self) or not PZVideoSecurityTerminal.canUse(self.remoteTerminal,self.playerNum)) then self:close();return end
    if self.outputTV and not PZVideoRCA.isLinked(self.outputTV,self.camera) then self:close();return end
    if self.outputTV then
        if not PZVideoRCA.canControl(self.outputTV,self.playerNum) then self:close();return end
    elseif self.remoteTerminal then
        local player=getSpecificPlayer(self.playerNum);local sq=self.remoteTerminal:getSquare();if not player or not sq or math.abs(player:getZ()-sq:getZ())>=1 or (player:getX()-sq:getX()-.5)^2+(player:getY()-sq:getY()-.5)^2>9 then self:close();return end
    elseif not accessible(self.camera,self.playerNum) then self:close();return end
    local analog=self.layout.analog
    if analog and not self.outputTV and analog~=analogMode(self.camera,nil,nil) then
        U.open(self.camera,self.playerNum)
        return
    end
    if self.accessButton then self.accessButton:setVisible(not self.remoteTerminal and CamRecorderAccess.can(self.camera,"ownerAccess",self.playerNum)) end
    U.applySandbox();self:syncMode()
    if self.tab=="aim" and portable(self) and powered(self) then
        local player=getSpecificPlayer(self.playerNum);local hand=PZVideoDevices.heldSide(self.camera,self.playerNum)
        if player and hand and FixedProbe.touchPlayerDevice then FixedProbe.touchPlayerDevice(self.camera:getModData().pzVideoCamera.id,player:getX(),player:getY(),player:getZ(),hand);if FixedProbe.livePreviewEnabled and not FixedProbe.livePreviewEnabled() then self:startLive() end end
    end
    local d=self.camera:getModData().pzVideoCamera;local memory=d.memory
    local busy,on=FixedProbe.busy(),powered(self);local id=d.id
    local own=not self.remoteTerminal and FixedProbe.recordingActive and FixedProbe.recordingActive(id)
    local grid=PZVideoDevices.usesGrid(self.camera)
    local supplied=PZVideoPower and PZVideoPower.hasSupply(self.camera) or not PZVideoPower and on
    local security=PZVideoDevices.isSecurity(self.camera);local isPlayback=self.tab=="recordings"
    local player=playback(self)
    if (not grid or self.layout.imekagi) and not self.outputTV and not self.remoteTerminal then
        if on and self.powerWasOn==false then self:startLive()
        elseif not on and self.powerWasOn and isPlayback then player.stop() end
        self.powerWasOn=on==true
    end
    if (memory and memory.id or "")~=self.memoryId or (self.wasBusy and not busy) then self:refresh() end
    if memory and CamRecorderNet then
        if CamRecorderNet.requestMemory then CamRecorderNet.requestMemory(memory.id) end
        local revision=CamRecorderNet.mediaRevision and CamRecorderNet.mediaRevision[memory.id] or 0
        if revision~=(self.mediaRevision or 0) and not player.playing() and player.duration()==0 then self:refresh() end
    end
    if self.remoteTerminal and CamRecorderScreens.errors[self.camera:getModData().pzVideoCamera.id] then self.notice=CamRecorderText("ScreenPendingUpload") end
    if self.remoteTerminal and not self.sharedIds and getTimestampMs and (not self.remoteRefresh or getTimestampMs()-self.remoteRefresh>1500) then self.remoteRefresh=getTimestampMs();self:refresh() end
    self.wasBusy=busy
    local canAdmin=not CamRecorderAccess or CamRecorderAccess.can(self.camera,"admin",self.playerNum)
    local canControl=not CamRecorderAccess or CamRecorderAccess.can(self.camera,"control",self.playerNum)
    self.slot.boxOccupied=memory~=nil;self.slot.storedItemTex=memory and getTexture(PZVideoMemoryItems.textureFor(memory.capacity)) or nil
    self.slot.isLocked=self.remoteTerminal~=nil or not canAdmin or (own and not security) or self.outputTV~=nil or (CamRecorderNet and CamRecorderNet.memoryBusy and CamRecorderNet.memoryBusy(id)) or false
    self.batterySlot.boxOccupied=d.battery~=nil;self.batterySlot.storedItemTex=d.battery and self.batteryTexture or nil
    self.batterySlot.isLocked=own or self.outputTV~=nil or (PZVideoPower and PZVideoPower.busy and PZVideoPower.busy(self.camera)) or false
    for _,widget in ipairs(self.aimWidgets) do widget:setEnable(canControl and on and not own and not portable(self)) end
    for _,widget in ipairs(self.placeWidgets) do widget:setEnable(not own) end
    self.installationButton:setVisible(not self.layout.security and not self.remoteTerminal and canAdmin and self.tab=="aim"
        and PZVideoDevices.isFixture(self.camera) and not PZVideoDevices.isNative(self.camera) and not self.outputTV)
    self.installationButton:setEnable(canAdmin and not own)
    self.zoomIn:setVisible(analog=="live" and not self.layout.family);self.zoomSlider:setEnable(canControl and on and not portable(self));self.zoomSlider:setValue(d.fov or 60)
    self.zoomOut:setVisible(analog=="live" and not self.layout.family)
    if analog and not self.layout.family then self.zoomSlider:setVisible(false) end
    self.recordButton:setEnable(not security and on and memory~=nil and not busy)
    self.stopRecordButton:setEnable(not security and own)
    self.recordButton:setVisible(analog~="hand" and not inHand(self) and not isPlayback and not security and not self.outputTV and not own)
    self.stopRecordButton:setVisible(analog~="hand" and not inHand(self) and not isPlayback and not security and not self.outputTV and own)
    self.deleteButton:setVisible(not self.remoteTerminal and self.tab=="recordings");self.deleteButton:setEnable(canAdmin and on and memory~=nil and not own and self.list.selected and self.list.selected>0 or false)
    local memoryActions=(not analog or self.layout.family) and not self.outputTV and canAdmin and not self.remoteTerminal
    self.ejectButton:setVisible(memoryActions);self.memoryButton:setVisible(memoryActions);self.ejectButton:setEnable(memory~=nil and not self.slot.isLocked)
    self.powerButton:setTitle(self.outputTV and not self.layout.skin and CamRecorderText("DeviceDisconnect") or "")
    self.powerButton.camcorderLit=on==true
    self.powerButton.tooltip=self.outputTV and CamRecorderText("RcaDisconnect") or d.powered and CamRecorderText("DevicePowerOff") or CamRecorderText("DevicePowerOn")
    self.powerButton:setVisible(not self.remoteTerminal and (self.outputTV~=nil or not security))
    self.renameButton:setVisible(not self.remoteTerminal and not self.outputTV);self.renameButton:setEnable(canAdmin and not self.outputTV)
    for _,widget in ipairs(self.playbackControls) do widget:setEnable(on and memory~=nil and not own) end
    self.list:setEnabled(on and not own)
    local playing=player.playing and player.playing()
    local playbackIcon=playing and "pause" or "play"
    if self.layout.atlas then self.playButton.camcorderGlyph=playbackIcon
    else self.playButton:setImage(hubIcon(playbackIcon)) end
    self.playButton.tooltip=playing and CamRecorderText("DevicePause") or CamRecorderText("DevicePlay")
    self.recordTab:setEnable(not own)
    if isPlayback and on then
        if not self.remoteTerminal then CamRecorderAudio.update(player,self.outputTV,self.playerNum,self.outputTV~=nil) end
        player.tick()
    else
        self.seekBar.dragTime=nil;self.sharedSeek=nil
        if on and analog~="hand" then FixedProbe.touchLivePreview() end
    end
    ISPanel.prerender(self)
    if self.layout.security then
        SecurityUI.refresh(self)
        SecurityUI.draw(self,d,on,own,busy)
        return
    end
    if self.layout.imekagi then ImekagiUI.draw(self,d,on,supplied,own,busy,player);return end
    if self.layout.family then CamRecorderFamilyUI.draw(self,d,on,own,busy,player);return end
    if analog then self:drawAnalog(d,on,own,busy,player);return end
    local L=self.layout;local sx,sy,sw,sh=L.x,L.y,L.w,L.h
    if L.skin then
        -- The shell's rounded opening sits over the video and this idle screen.
        self:drawRect(sx-2,sy-2,sw+4,sh+4,1,.025,.035,.035)
    else
    self:drawRect(0,0,self.width,44,1,.075,.08,.064);self:drawRect(0,44,self.width,1,1,.39,.43,.32)
    local icon=hubIcon("camera");if icon then self:drawTextureScaled(icon,14,10,24,24,1,1,1,1) end
    U.text(self,self.outputTV and ("Televisor - "..U.name(self.camera)) or U.name(self.camera),48,11,self.width-470,"text",UIFont.Medium)
    if self.renameButton.setX then
        local name=U.fit(U.name(self.camera),self.width-470,UIFont.Medium);local tm=getTextManager()
        local nameWidth=tm:MeasureStringX(UIFont.Medium,name)
        self.renameButton:setX(math.min(self.width-(self.accessButton and 466 or 396),48+nameWidth+16))
    end
    if grid and not self.outputTV then
        local plug=hubIcon("plug");if plug then self:drawTextureScaled(plug,self.width-268,12,22,22,1,1,1,1) end
        U.text(self,supplied and CamRecorderText("DevicePowered") or CamRecorderText("DeviceNoPower"),self.width-238,14,150,on and "text" or "dim")
    elseif not self.outputTV then
        local charge=d.battery and d.battery.charge or 0
        bar(self,self.width-252,16,44,charge)
        U.text(self,d.battery and string.format("%.0f %%",charge*100) or CamRecorderText("DeviceNoBattery"),self.width-194,13,88)
    end
    frame(self,sx-2,sy-2,sw+4,sh+4);self:drawRect(sx,sy,sw,sh,1,0,0,0)
    end
    local texture
    if on and (not inHand(self) or (isPlayback and review(self))) then
        if isPlayback then texture=player.texture()
        else texture=FixedProbe.previewTexture() end
    end
    if texture then self:drawTextureScaled(texture,sx,sy,sw,sh,1,1,1,1) end
    local stamp=isPlayback and player.gameDate() or ""
    local time=not isPlayback and getGameTime and getGameTime()
    if not L.skin and not isPlayback then
        if time and time.getHour and time.getYear and time.getDayPlusOne and time.getMonth and time.getMinutes then
            stamp=string.format("%02d/%02d/%04d  %02d:%02d",time:getDayPlusOne(),time:getMonth()+1,time:getYear(),time:getHour(),time:getMinutes())
        end
    end
    local baked=self.remoteTerminal~=nil or isPlayback and VideoPlayer.hasRecordedOverlay and VideoPlayer.hasRecordedOverlay() or not isPlayback and security and CctvStyle and CctvStyle.stamped(id)
    local finderOverlay=texture and isPlayback and not baked and not grid and PZVideoDevices.canPlayback(self.camera)
        and CamRecorderViewfinder.drawPlayback(self,{x=sx,y=sy,w=sw,h=sh,scale=sw>=680 and 2 or 1},
            stamp,timer(player.time()),playing)
    if L.skin and not isPlayback and texture and time and time.getDay then
        CamRecorderViewfinder.draw(self,{x=sx,y=sy,w=sw,h=sh,scale=sw>=680 and 2 or 1},
            d,own,own and math.floor(FixedProbe.recordingSeconds(id)) or 0,not PZVideoDevices.isTapeMode(self.camera),d.fov,time)
    elseif not baked and not finderOverlay and not L.skin then
        if stamp~="" then self:drawRect(sx+8,sy+8,220,24,.72,.03,.04,.025);U.text(self,stamp,sx+16,sy+11,204) end
        self:drawRect(sx+8,sy+sh-32,math.min(sw-16,260),24,.72,.03,.04,.025);U.text(self,U.name(self.camera),sx+16,sy+sh-29,244)
    end
    local syncing=memory and CamRecorderNet and CamRecorderNet.memorySyncing and CamRecorderNet.memorySyncing(memory.id)
    if not texture then
        local message=not on and (grid and not supplied and CamRecorderText("DeviceNoPower") or CamRecorderText("DeviceTurnOn")) or isPlayback and (memory and CamRecorderText(syncing and "DeviceSyncingRecordings" or "DeviceSelectRecording") or CamRecorderText("DeviceInsertCard")) or CamRecorderText("DeviceWaiting")
        U.text(self,message,sx+24,sy+math.floor(sh/2),sw-48,"dim")
        if inHand(self) and not review(self) then U.text(self,CamRecorderText("PortableControls"),sx+24,sy+math.floor(sh/2)+28,sw-48,"text") end
    end
    if L.skin then
        local px,py=L.xPixel,L.pixel
        Skin.drawShell(self,L)
        local title=self.notice or d.name or L.digitalRca and U.name(self.camera)
        if title then U.text(self,title,px(956),py(21),px(1347)-px(956),self.notice and "dim" or "text") end
        if isPlayback then
            U.text(self,"CLIPS",px(1340),py(102),py(236),"green",UIFont.Medium)
            self:drawRect(px(1331),py(146),px(1640)-px(1331),1,.75,.45,.59,.28)
        elseif self.tab=="aim" then
            U.text(self,CamRecorderText("CamcorderDirection"),px(1340),py(107),py(285),"green",UIFont.Medium)
            U.text(self,CamRecorderText("CamcorderTilt"),px(1340),py(270),py(285),"green",UIFont.Medium)
            U.text(self,"Zoom",px(1340),py(426),py(285),"green",UIFont.Medium)
            for _,line in ipairs({249,407,538}) do self:drawRect(px(1337),py(line),py(293),1,.5,.43,.54,.27) end
        end
    else
        frame(self,L.side,sy-2,L.sideW,sh+4)
        U.text(self,isPlayback and CamRecorderText("DeviceRecordings") or CamRecorderText("DeviceAdjust"),L.side+12,sy+10,L.sideW-60,"text",UIFont.Medium)
    end
    if not isPlayback then
        if portable(self) then U.text(self,CamRecorderText("DeviceLens"),L.side+12,sy+sh-28,L.sideW-24,"dim")
        elseif self.tab=="aim" and not L.skin then U.text(self,"Zoom",L.side+math.floor(L.sideW/2)-22,sy+238,72) end
    elseif not memory or #self.list.items==0 then
        U.text(self,memory and CamRecorderText(syncing and "DeviceSyncingRecordings" or "DeviceNoRecordings") or CamRecorderText("DeviceInsertCard"),L.side+12,L.skin and L.pixel(165) or sy+60,L.sideW-24,"dim")
    end
    local ty=L.transport
    if isPlayback then
        local duration=player.duration()
        local at=math.min(duration,self.seekBar.dragTime or player.time())
        local clockStart=L.skin and duration<3600 and 4 or 1
        local clock=timer(at):sub(clockStart).." / "..timer(duration):sub(clockStart)
        local faceWidth=L.atlas and Skin.textWidth(clock,Skin.textSize(L,false))
        local clockWidth=(faceWidth or getTextManager():MeasureStringX(UIFont.Small,clock))+12
        local fraction=duration>0 and at/duration or 0
        if L.skin then
            local clockX=L.xPixel(42)
            local trackX=clockX+clockWidth+L.pixel(16)
            local trackWidth=L.xPixel(1285)-trackX
            local trackY=ty+L.pixel(4)
            local trackHeight=L.pixel(31)
            self.seekBar:setX(trackX);self.seekBar:setY(trackY)
            self.seekBar:setWidth(trackWidth);self.seekBar:setHeight(trackHeight)
            Skin.track(self,trackX,trackY,trackWidth,trackHeight,fraction,duration>0 and on,self.seekBar.dragTime~=nil)
            U.text(self,clock,clockX,ty+L.pixel(9),clockWidth)
        else
            local progressWidth=sw-clockWidth-20
            self.seekBar:setWidth(progressWidth)
            bar(self,sx+4,ty+6,progressWidth,fraction)
            if duration>0 then self:drawRect(sx+4+math.floor((progressWidth-8)*fraction),ty+3,8,18,1,.86,.87,.75) end
            U.text(self,clock,sx+sw-clockWidth,ty+2,clockWidth)
        end
    else
        local label=own and (CamRecorderText("DeviceRecordingPrefix")..timer(FixedProbe.recordingSeconds(id))) or security and (not on and CamRecorderText("DeviceNoPower") or not memory and CamRecorderText("DeviceWatchCard") or CamRecorderText("DeviceAuto")) or CamRecorderText("DeviceReady")
        local tx=(security or L.skin) and sx+10 or sx+170
        if own then
            if L.atlas then Skin.icon(self,L.atlas,"rec",tx,ty+9,20,1,.94,.30,.23)
            else local rec=hubIcon("rec");if rec then self:drawTextureScaled(rec,tx,ty+10,20,20,1,1,1,1) end end
            tx=tx+28
        end
        U.text(self,label,tx,ty+12,sw-(tx-sx)-12,own and "text" or "dim")
    end
    -- Hardware stays in the same place for every tab and mode.
    if self.remoteTerminal then
        U.text(self,CamRecorderText("SharedScreenHint"),20,L.hardware+20,self.width-40,"dim");return
    end
    if L.skin then
        local px,py=L.xPixel,L.pixel
        local usage=memory and (busy and VideoMemory.cachedStatus(memory.id) or self.usage) or ""
        local _,used,capacity=U.usageRatio(usage)
        U.text(self,memory and memory.name or (PZVideoDevices.isTapeMode(self.camera) and "VHS / 1:30" or CamRecorderText("DeviceMemory")),px(956),py(842),px(1114)-px(956))
        U.text(self,memory and self.tapeTime and string.format("%02d:%02d / 01:30",math.floor(math.max(0,self.tapeTime)/60),math.floor(math.max(0,self.tapeTime))%60) or memory and capacity>0 and string.format(CamRecorderText("DeviceCapacity"),used,capacity)
            or memory and CamRecorderText("DeviceReadingCard") or CamRecorderText("DeviceDropCard"),px(956),py(881),px(1200)-px(956),"dim")
        if L.digitalRca then
            -- The digital shell already has a recessed bay. Sample just the three jacks.
            if L.ports and self.drawSubTexture then
                self:drawSubTexture(L.ports,44,22,207,55,px(1296),py(864),py(101),py(27),1,1,1,1)
            end
            U.text(self,"AV IN / RCA",px(1430),py(866),px(1625)-px(1430),"green",UIFont.Medium)
        else
            U.text(self,CamRecorderText("DeviceBattery"),px(1430),py(842),py(200))
            U.text(self,d.battery and string.format("%.0f %%",d.battery.charge*100)
                or CamRecorderText("DeviceDropBattery"),px(1430),py(881),py(210),"dim")
        end
        return
    end
    local hy=L.hardware;frame(self,12,hy,self.width-24,70)
    U.text(self,memory and memory.name or (PZVideoDevices.isTapeMode(self.camera) and "VHS / 1:30" or CamRecorderText("DeviceMemory")),88,hy+10,260)
    local usage=memory and (busy and VideoMemory.cachedStatus(memory.id) or self.usage) or ""
    local ratio,used,capacity=U.usageRatio(usage)
    bar(self,88,hy+37,160,ratio)
    U.text(self,memory and capacity>0 and string.format(CamRecorderText("DeviceCapacity"),used,capacity) or memory and CamRecorderText("DeviceReadingCard") or CamRecorderText("DeviceDropCard"),264,hy+34,144,"dim")
    if not grid and not self.outputTV then
        self:drawRect(510,hy+12,1,46,1,.39,.43,.32)
        U.text(self,CamRecorderText("DeviceBattery"),594,hy+10,100)
        bar(self,594,hy+37,140,d.battery and d.battery.charge or 0)
        U.text(self,d.battery and string.format("%.0f %%",d.battery.charge*100) or CamRecorderText("DeviceDropBattery"),748,hy+34,self.width-820,"dim")
    elseif grid then
        U.text(self,CamRecorderText("DeviceMains"),550,hy+12,self.width-620)
        U.text(self,on and CamRecorderText("DeviceGrid") or CamRecorderText("DeviceNoPower"),550,hy+36,self.width-620,"dim")
    end
    if self.notice then U.text(self,self.notice,14,self.height-23,self.width-28,"dim") end
end
local function button(p,x,y,width,height,label,callback,group,red)
    local b=ISButton:new(x,y,width,height,label,p,callback);b:initialise();p:addChild(b)
    b.deviceWidth=width
    b.backgroundColor=red and {r=.42,g=.11,b=.08,a=1} or {r=.14,g=.16,b=.115,a=1}
    b.backgroundColorMouseOver=red and {r=.54,g=.16,b=.12,a=1} or {r=.25,g=.30,b=.19,a=1}
    b.borderColor={r=.40,g=.45,b=.32,a=1};b.textColor={r=.86,g=.87,b=.75,a=1}
    if group then table.insert(group,b) end;return b
end
local function paint(b,name,imageOnly,size)
    b.camcorderGlyph=name
    local tex=hubIcon(name);if not tex then return b end
    if imageOnly and b.setImage then
        b:setImage(tex);if b.forceImageSize then b:forceImageSize(size or 24,size or 24) end;b:setTitle("")
        -- ISButton:new expands to its initial caption; clear that minimum for icon-only controls.
        b.originalWidth=b.deviceWidth;b:setWidth(b.deviceWidth)
    else b.iconTexture=tex;b.joypadTextureWH=size or 18 end
    return b
end
function U.close()
    if U.visible() then panel:close() end
end
function U.open(camera,playerNum,tab,outputTV,remoteTerminal,remoteSlot)
    if CamRecorderAccess and not CamRecorderAccess.can(camera,"view",playerNum) then return end
    if not VideoPlayer or not VideoLab.labProfile() or isServer() then return end
    if outputTV then if not PZVideoRCA.canControl(outputTV,playerNum) then return end
    elseif remoteTerminal then if not PZVideoSecurityTerminal.canUse(remoteTerminal,playerNum) then return end
    elseif not accessible(camera,playerNum) then return end
    -- Inventory/debug/loot cameras may not have passed through our laboratory spawn helper.
    if not PZVideoDevices.ensureData(camera) then return end
    -- The desktop reader has its own decoder and survives device-window changes.
    if not outputTV and PZVideoRCA and PZVideoRCA.connected() then PZVideoRCA.disconnect("Reproductor transferido a la videocamara") end
    if not outputTV and PZVideoSecurityTV and PZVideoSecurityTV.connected() then PZVideoSecurityTV.disconnect() end
    if panel then panel:close();panel:removeFromUIManager() end
    local core=getCore and getCore();local screenW=core and core:getScreenWidth() or 1280;local screenH=core and core:getScreenHeight() or 768
    local analog=analogMode(camera,outputTV,remoteTerminal)
    local imekagi=not outputTV and not remoteTerminal and PZVideoDevices.isNative(camera)
    local textureRoot="media/textures/CamRecorder/"
    local family=not remoteTerminal and CamRecorderFamilyUI.kind(camera)
    local shell
    if family then
        shell=getTexture(textureRoot.."Family"..family..(analog=="hand" and "Hand" or "")..".png")
    elseif imekagi then
        shell=getTexture(textureRoot.."ImekagiShell.png")
    end
    local security=not outputTV and not remoteTerminal and PZVideoDevices.isSecurity(camera)
    local L=family and shell and CamRecorderFamilyUI.layout(screenW,screenH,family,analog)
        or security and SecurityUI.layout(screenW,screenH)
        or not shell and U.layout(screenW,screenH)
        or imekagi and ImekagiUI.layout(screenW,screenH)
        or analog and Skin.analogLayout(screenW,screenH,analog) or Skin.layout(screenW,screenH)
    if security then
        L.cameraIcon=hubIcon("camera")
        shell=getTexture(textureRoot.."SecurityCameraShell.png")
    end
    if shell then
        L.shell=shell
        L.atlas=getTexture(textureRoot.."DeviceAtlas.png")
        L.caps=getTexture(textureRoot.."DeviceButtons.png")
        L.digitalRca=outputTV~=nil and not analog
        if analog=="rca" or L.digitalRca then L.ports=getTexture(textureRoot.."AnalogRca.png") end
    end
    panel=PlayerPanel:new(math.floor((screenW-L.width)/2),math.floor((screenH-L.height)/2),L.width,L.height);panel:initialise();panel.moveWithMouse=true
    if L.skin or L.security then panel.background=false end
    panel.layout=L;panel.backgroundColor={r=.105,g=.115,b=.09,a=1};panel.borderColor={r=.46,g=.50,b=.36,a=1}
    panel.camera=camera;panel.playerNum=playerNum;panel.outputTV=outputTV;panel.remoteTerminal=remoteTerminal;panel.remoteSlot=remoteSlot
    panel.powerWasOn=powered(panel)==true
    panel.recordWidgets={};panel.aimWidgets={};panel.placeWidgets={};panel.captureWidgets={};panel.playbackControls={};panel.fps=U.frameRate(camera)
    panel.cardTexture=getTexture("media/textures/Item_CamRecorder_VideoMemory.png");panel.batteryTexture=batteryTexture()
    local player=getSpecificPlayer(playerNum);local hy=L.hardware
    if CamRecorderMotion and PZVideoDevices.isSecurity(camera) and camera.pzObject and not remoteTerminal then panel.motionSlot=CamRecorderMotion.addSlot(panel,820,hy+12) end
    panel.slot=MemorySlot:new(24,hy+7,56,56,false,panel,PlayerPanel.insert,function(p) p:eject(false) end,PlayerPanel.verify,nil)
    panel.slot:initialise();panel.slot.player=player;panel.slot:setToolTip(true,CamRecorderText("DeviceCardTip"));panel.slot.toolTipTextLocked=CamRecorderText("DeviceCardBusy");panel:addChild(panel.slot)
    panel.batterySlot=MemorySlot:new(528,hy+7,56,56,false,panel,PlayerPanel.insertBattery,function(p) p:ejectBattery(false) end,PlayerPanel.verifyBattery,nil)
    panel.batterySlot.ejectMethod="ejectBattery";panel.batterySlot:initialise();panel.batterySlot.player=player
    panel.batterySlot:setToolTip(true,CamRecorderText("DeviceBatteryTip"));panel.batterySlot.toolTipTextLocked=CamRecorderText("DeviceBatteryBusy");panel:addChild(panel.batterySlot)
    if outputTV then panel.slot.doInvalidHighlight=false;panel.slot.toolTipTextLocked=CamRecorderText("DeviceLinkedCard") end
    panel.slot.doInvalidHighlight=false;panel.batterySlot.doInvalidHighlight=false
    if outputTV or PZVideoDevices.usesGrid(camera) then panel.batterySlot:setVisible(false) end
    if L.analog=="rca" then panel.slot:setVisible(false) end
    panel.powerButton=paint(button(panel,L.width-(outputTV and 178 or 92),8,outputTV and 122 or 36,28,"",function(p)
        if p.outputTV then
            if PZVideoRCA.unplug(p.outputTV,p.playerNum) then p:close() end
        else p:togglePower() end
    end),outputTV and not L.skin and "live" or "power",not outputTV or L.skin==true,22)
    if CamRecorderAccess and PZVideoDevices.isSecurity(camera) then
        panel.accessButton=button(panel,L.width-370,8,82,28,CamRecorderText("AccessShort"),
            L.security and SecurityUI.toggleAccess or function(p) CamRecorderAccess.open(p.camera,p.playerNum) end)
    end
    panel.renameButton=paint(button(panel,L.width-396,8,34,28,CamRecorderText("DeviceEdit"),PlayerPanel.rename),"pencil",true,20)
    panel.renameButton.tooltip=CamRecorderText("DeviceRenameHint")
    if outputTV then panel.renameButton:setVisible(false) end
    local closeButton=button(panel,L.width-46,8,32,28,"X",function(p) p:close() end)
    panel.liveTab=button(panel,14,52,136,28,CamRecorderText(L.skin and "CamcorderLiveTab" or "DeviceLive"),function(p) p:switchTab("aim") end)
    panel.recordTab=button(panel,154,52,146,28,CamRecorderText("DeviceRecordings"),function(p) p:switchTab("recordings") end)
    local rx,ry,rw=L.side,L.y,L.sideW
    panel.aimTab=button(panel,rx+10,ry+42,math.floor((rw-24)/2),28,"Direcci\195\179n",function(p) p:switchTab("aim") end)
    panel.placeTab=button(panel,rx+14+math.floor((rw-24)/2),ry+42,math.floor((rw-24)/2),28,"Posici\195\179n",function(p) p:switchTab("place") end)
    panel.installationButton=button(panel,rx+10,ry+42,rw-20,28,CamRecorderText("AdjustInstallation"),function(p)
        PZVideoFixtures.openInstallation(p.camera,p.playerNum)
    end)
    local cx=rx+math.floor(rw/2)-24
    local function aim(x,y,glyph,callback) return paint(button(panel,x,y,48,42,"",callback,panel.aimWidgets),glyph,true,26) end
    local tiltUp=aim(cx,ry+86,"up",function(p) p:adjust(0,2.5) end)
    local turnLeft=aim(cx-56,ry+134,"left",function(p) p:adjust(-2.5,0) end)
    if not L.skin and not L.security then
        aim(cx,ry+134,"reset",function(p) if powered(p) and FixedProbe.resetAim() then PZVideoDevices.savePose() end end)
    end
    local turnRight=aim(cx+56,ry+134,"right",function(p) p:adjust(2.5,0) end)
    local tiltDown=aim(cx,ry+182,"down",function(p) p:adjust(0,-2.5) end)
    panel.zoomSlider=CamRecorderZoomSlider:new(rx+12,ry+260,rw-24,28,panel,PlayerPanel.setLens);panel.zoomSlider:initialise();panel:addChild(panel.zoomSlider);table.insert(panel.aimWidgets,panel.zoomSlider)
    panel.zoomOut=button(panel,rx+12,ry+250,48,34,"-",function(p) p:zoom(-1) end,panel.aimWidgets)
    panel.zoomIn=button(panel,rx+rw-60,ry+250,48,34,"+",function(p) p:zoom(1) end,panel.aimWidgets)
    local resetView=button(panel,rx+12,ry+296,rw-24,34,CamRecorderText("DeviceReset"),PlayerPanel.resetView,panel.aimWidgets)
    panel.recordButton=paint(button(panel,14,L.transport+4,148,38,CamRecorderText("DeviceRecord"),PlayerPanel.record,panel.captureWidgets,true),"rec",false,20)
    panel.stopRecordButton=paint(button(panel,14,L.transport+4,148,38,CamRecorderText("DeviceStop"),PlayerPanel.stopRecord,panel.captureWidgets,true),"stop",false,20)
    panel.list=ISScrollingListBox:new(rx+2,ry+44,rw-4,L.h-46);panel.list:initialise();panel.list.itemheight=64
    panel.list.backgroundColor={r=.065,g=.075,b=.05,a=1};panel.list.borderColor={r=.25,g=.29,b=.20,a=0}
    function panel.list:doDrawItem(y,item,alt)
        local h=self.itemheight;item.height=h;local selected=self.selected==item.index
        local date,seconds=item.text:match("^(.-)%s*|%s*([%d%.]+)%s*s")
        date=date or item.text:match("^(.-)%s*|") or item.text
        local length=math.floor(tonumber(seconds) or 0)
        local interrupted=item.text:find("interrumpida",1,true) and CamRecorderText("DeviceInterrupted") or ""
        if L.skin then
            local px=L.pixel
            local amber=L.analog=="rca"
            local accent=amber and "amber" or "green"
            local inset=px(8)
            local rowWidth=self.width-inset-px(18)
            local top=y+px(5)
            local rowHeight=h-px(10)
            if selected then
                self:drawRect(inset,top,rowWidth,rowHeight,.86,amber and .24 or .22,amber and .16 or .36,amber and .09 or .13)
                self:drawRectBorder(inset,top,rowWidth,rowHeight,.95,amber and .90 or .57,amber and .59 or .72,amber and .25 or .35)
                self:drawRect(inset,top,px(3),rowHeight,1,amber and 1 or .70,amber and .69 or .84,amber and .32 or .46)
            else
                self:drawRect(inset,top,rowWidth,rowHeight,.38,.03,amber and .03 or .07,.025)
                self:drawRect(inset,top+rowHeight-1,rowWidth,1,.52,.27,amber and .25 or .38,.17)
            end
            local split=inset+px(57)
            self:drawRect(split,top+px(10),1,rowHeight-px(20),.64,.47,.60,.28)
            U.text(self,string.format("%02d",item.index),inset+px(11),top+math.floor((rowHeight-Skin.textSize(L,true))/2),px(42),accent,UIFont.Medium)
            local textX=split+px(11)
            local textWidth=inset+rowWidth-textX-px(8)
            local day,capturedTime=date:match("^(%d+/%d+/%d+)%s+(%d+:%d+)")
            U.text(self,day or date,textX,top+px(9),textWidth)
            local timecode=timer(length):sub(length<3600 and 4 or 1)
            local detail=seconds and (timecode..interrupted) or CamRecorderText("DeviceRecording")
            if capturedTime and seconds then detail=capturedTime.."  "..detail end
            U.text(self,detail,textX,top+px(36),textWidth,selected and accent or "dim")
            return y+h
        end
        if selected then
            self:drawRect(0,y,self.width,h,1,.26,.34,.18)
        end
        self:drawRect(0,y+h-1,self.width,1,1,.25,.29,.20)
        local art=hubIcon("camera");if art then self:drawTextureScaled(art,10,y+13,22,22,1,1,1,1) end
        U.text(self,date,40,y+10,self.width-62)
        U.text(self,seconds and string.format("%d min %02d s%s",math.floor(length/60),length%60,interrupted)
            or CamRecorderText("DeviceRecording"),40,y+34,self.width-62,"dim")
        return y+h
    end
    panel.list:setOnMouseDownFunction(panel,PlayerPanel.choose);panel:addChild(panel.list);table.insert(panel.recordWidgets,panel.list)
    panel.deleteButton=paint(button(panel,rx+rw-44,ry+6,32,28,CamRecorderText("DeviceDelete"),PlayerPanel.deleteRecording,panel.recordWidgets),"trash",true,20);panel.deleteButton.tooltip=CamRecorderText("DeviceDeleteHint")
    local function transport(x,label,callback,glyph)
        local b=button(panel,x,L.transport+30,58,34,label,callback,panel.recordWidgets)
        table.insert(panel.playbackControls,b);return glyph and paint(b,glyph,true,22) or b
    end
    transport(24,"-10 s",function(p) playback(p).seek(-10) end)
    panel.playButton=transport(92,"",function(p) playback(p).toggle() end,"play")
    panel.pauseButton=panel.playButton
    transport(160,"",function(p) playback(p).stop() end,"stop")
    transport(228,"+10 s",function(p) playback(p).seek(10) end)
    panel.seekBar=SeekBar:new(18,L.transport,L.w-170,24);panel.seekBar:initialise();panel.seekBar.owner=panel
    panel.seekBar.backgroundColor={r=0,g=0,b=0,a=0};panel.seekBar.borderColor={r=0,g=0,b=0,a=0};panel:addChild(panel.seekBar);table.insert(panel.recordWidgets,panel.seekBar)
    panel.ejectButton=paint(button(panel,420,hy+22,32,30,"Sacar",function(p) p:eject(false) end),"eject",true,20);panel.ejectButton.tooltip=CamRecorderText("DeviceEject")
    panel.memoryButton=paint(button(panel,464,hy+22,32,30,"...",PlayerPanel.memoryMenu),"menu",true,20);panel.memoryButton.tooltip=CamRecorderText("DeviceCardOptions")
    if L.security then
        SecurityUI.configure(panel,button,{close=closeButton,left=turnLeft,right=turnRight,up=tiltUp,down=tiltDown,reset=resetView})
    elseif L.imekagi then
        ImekagiUI.configure(panel,{close=closeButton,left=turnLeft,right=turnRight,up=tiltUp,down=tiltDown,reset=resetView})
    elseif L.family then
        CamRecorderFamilyUI.configure(panel,{close=closeButton,left=turnLeft,right=turnRight,up=tiltUp,down=tiltDown,reset=resetView})
    elseif L.analog then
        local function slot(widget,x,y,w,h)
            Skin.place(L,widget,x,y,w,h)
            widget.background=false
            widget.backgroundColor.a=0
            widget.borderColor.a=0
        end
        closeButton.camcorderGlyph="close";closeButton:setTitle("")
        if L.analog=="hand" then
            slot(panel.slot,124,119,72,91);slot(panel.batterySlot,444,119,72,91)
            Skin.button(L,panel.renameButton,399,18,44,50)
            Skin.button(L,panel.powerButton,575,18,80,50)
            Skin.button(L,closeButton,662,18,39,50)
        else
            Skin.button(L,panel.powerButton,1422,26,123,57)
            Skin.button(L,closeButton,1550,31,43,47)
            if L.analog=="live" then
                Skin.button(L,panel.renameButton,1367,31,43,47)
                slot(panel.slot,876,783,102,85);slot(panel.batterySlot,1297,783,92,85)
                Skin.button(L,tiltUp,1423,119,94,70)
                Skin.button(L,turnLeft,1345,191,120,70);Skin.button(L,turnRight,1475,191,120,70)
                Skin.button(L,tiltDown,1423,263,94,69)
                panel.zoomOut:setTitle("W");panel.zoomIn:setTitle("T")
                Skin.button(L,panel.zoomOut,1328,408,143,70);Skin.button(L,panel.zoomIn,1471,408,143,70)
                Skin.button(L,resetView,1365,521,210,62)
                Skin.button(L,panel.recordButton,1342,616,263,105,true)
                Skin.button(L,panel.stopRecordButton,1342,616,263,105,true)
            else
                Skin.place(L,panel.list,1313,197,315,514);panel.list.itemheight=math.max(46,L.pixel(78))
                panel.list.camcorderLayout=L;panel.list.backgroundColor.a=0
                Skin.button(L,panel.deleteButton,1573,130,43,46)
                for index,control in ipairs(panel.playbackControls) do Skin.button(L,control,319+(index-1)*128,804,112,62) end
                panel.playbackControls[1].camcorderGlyph="rewind";panel.playbackControls[1].tooltip="-10 s";panel.playbackControls[1]:setTitle("")
                panel.playbackControls[4].camcorderGlyph="forward";panel.playbackControls[4].tooltip="+10 s";panel.playbackControls[4]:setTitle("")
                Skin.place(L,panel.seekBar,855,818,349,36)
            end
        end
    elseif L.skin then
        Skin.slot(L,panel.slot,832);Skin.slot(L,panel.batterySlot,1303)
        if L.atlas then closeButton.camcorderGlyph="close";closeButton:setTitle("") end
        Skin.button(L,closeButton,1593,12,61,43)
        Skin.button(L,panel.powerButton,1501,12,66,43)
        Skin.button(L,panel.renameButton,1361,10,42,48)
        Skin.button(L,panel.liveTab,407,11,245,44)
        if L.digitalRca then Skin.button(L,panel.recordTab,407,11,521,44)
        else Skin.button(L,panel.recordTab,658,11,270,44) end
        panel.liveTab.camcorderTab="aim";panel.recordTab.camcorderTab="recordings"
        Skin.button(L,turnLeft,1341,151,134,75);Skin.button(L,turnRight,1490,151,134,75)
        Skin.button(L,tiltUp,1341,314,134,75);Skin.button(L,tiltDown,1490,314,134,75)
        Skin.button(L,resetView,1341,552,290,54)
        Skin.place(L,panel.zoomSlider,1341,483,285,48)
        Skin.button(L,panel.installationButton,445,838,285,74)
        Skin.button(L,panel.recordButton,1340,637,291,87,true)
        Skin.button(L,panel.stopRecordButton,1340,637,291,87,true)
        Skin.place(L,panel.list,1323,148,324,595);panel.list.itemheight=math.max(46,L.pixel(78))
        panel.list.camcorderLayout=L
        panel.list.backgroundColor={r=.05,g=.10,b=.04,a=0}
        Skin.button(L,panel.deleteButton,1590,99,45,42)
        for index,control in ipairs(panel.playbackControls) do Skin.button(L,control,46+(index-1)*177,833,159,76) end
        panel.seekBar:setX(L.x+4);panel.seekBar:setY(L.transport)
        Skin.button(L,panel.ejectButton,1114,833,42,41)
        Skin.button(L,panel.memoryButton,1158,833,42,41)
    end
    panel.ejectButton:setVisible((not L.analog or L.family) and not outputTV);panel.memoryButton:setVisible((not L.analog or L.family) and not outputTV)
    if remoteTerminal then panel.slot:setVisible(false);panel.batterySlot:setVisible(false);panel.ejectButton:setVisible(false);panel.memoryButton:setVisible(false) end
    if remoteTerminal then
        button(panel,14,52,136,28,CamRecorderText("DeviceLive"),function(p) CamRecorderScreens.send(p.remoteTerminal,p.remoteSlot,p.camera,nil);PZVideoSecurityTerminal.open(p.remoteTerminal,p.playerNum);p:close() end)
    end
    CamRecorderEscape.attach(panel,PlayerPanel.close)
    panel:syncMode();panel:refresh();panel:switchTab(tab);panel:addToUIManager()
end
function U.openRemote(camera,playerNum,object,slot) U.open(camera,playerNum,"recordings",nil,object,slot);if PZVideoSecurityTerminal and PZVideoSecurityTerminal.syncWorld then PZVideoSecurityTerminal.syncWorld() end end
function U.openTV(camera,playerNum,tv) U.open(camera,playerNum,"recordings",tv) end
Events.OnGameStart.Add(function() if panel then panel:close();panel:removeFromUIManager();panel=nil end end)


