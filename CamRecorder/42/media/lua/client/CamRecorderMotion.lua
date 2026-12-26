require "PZVideoLocale"
require "RadioCom/ISUIRadio/ISItemDropBox"
CamRecorderMotion={}
local M=CamRecorderMotion
M.alerts={}
M.moving={}
function M.active(id) return id and (M.moving[id]==true or (M.alerts[id] or 0)>getTimestampMs()) end
function M.setActive(id,enabled)
    M.moving[id]=enabled and true or nil
    if SecurityMonitorOverlay and SecurityMonitorOverlay.setMotion then SecurityMonitorOverlay.setMotion(id,M.active(id)==true) end
end
function M.notify(square,id,test,sound)
    if test then M.alerts[id]=getTimestampMs()+4000;M.setActive(id,M.moving[id]==true) end
    if sound~=false then square:playSound("CamRecorderMotionBeep") end
end
local function can(panel)
    return not panel.remoteTerminal and PZVideoDevices.isSecurity(panel.camera) and panel.camera.pzObject
        and PZVideoFixtures.accessible(panel.camera,panel.playerNum,2)
        and (not CamRecorderAccess or CamRecorderAccess.can(panel.camera,"admin",panel.playerNum))
end
function M.action(panel,action,item)
    if not can(panel) then return false end
    local o=panel.camera.pzObject;local q=o:getSquare();local d=o:getModData().pzVideoCamera
    if isClient() then
        sendClientCommand(getSpecificPlayer(panel.playerNum),"CamRecorder","motionSensor",{source="fixture",cameraId=d.id,x=q:getX(),y=q:getY(),z=q:getZ(),index=o:getObjectIndex(),action=action,itemId=item and item:getID()})
    else require "PZVideoMotionServer";CamRecorderMotionServer.change(getSpecificPlayer(panel.playerNum),o,item,action) end
    return true
end
function M.addSlot(panel,x,y)
    local slot=ISItemDropBox:new(x,y,44,44,false,panel,
        function(p,items) return M.action(p,"insert",items and items[1]) end,
        function(p) return M.action(p,"remove") end,
        function(p,item) return can(p) and not p.camera:getModData().pzVideoCamera.motionSensor and item and item:getFullType()=="Base.MotionSensor" end,nil)
    slot:initialise();slot.player=getSpecificPlayer(panel.playerNum);panel:addChild(slot)
    slot.camRecorderTypes={"Base.MotionSensor"}
    function slot:onRightMouseUp(mx,my)
        if not can(panel) then return false end
        return CamRecorderSlotMenu(self,mx,my)
    end
    local base=slot.prerender
    function slot:prerender()
        local d=panel.camera:getModData().pzVideoCamera
        self:setVisible(PZVideoDevices.isSecurity(panel.camera) and panel.camera.pzObject~=nil and not panel.remoteTerminal)
        self.boxOccupied=d.motionSensor==true;self.isLocked=not can(panel)
        self.storedItemTex=d.motionSensor and getTexture("media/textures/Item_MotionSensor.png") or nil
        self:setToolTip(true,CamRecorderText(d.motionSensor and "MotionInstalled" or "MotionInsert"))
        if not self.camcorderCompact then
            self:drawText(CamRecorderText("MotionLabel"),54,2,.8,.85,.7,1,UIFont.Small)
            self:drawText(CamRecorderText(d.motionSensor and "MotionPresent" or "MotionEmpty"),54,23,.65,.70,.57,1,UIFont.Small)
        end
        base(self)
    end
    return slot
end
Events.OnServerCommand.Add(function(module,command,args)
    if module~="CamRecorder" then return end
    if command=="motionState" then
        if type(args.cameraId)=="string" and type(args.active)=="boolean" then M.setActive(args.cameraId,args.active) end
        return
    end
    if command~="motionAlert" then return end
    local player=getSpecificPlayer(0);if not player or type(args.x)~="number" or type(args.y)~="number" or type(args.z)~="number" then return end
    if (player:getX()-args.x)^2+(player:getY()-args.y)^2>400 then return end
    local q=getCell():getGridSquare(args.x,args.y,args.z)
    if q then M.notify(q,args.cameraId,args.test==true,args.sound) end
end)
Events.OnGameStart.Add(function() M.alerts={};M.moving={} end)
Events.OnTick.Add(function()
    local now=getTimestampMs()
    for id,untilTime in pairs(M.alerts) do
        if now>=untilTime then M.alerts[id]=nil;M.setActive(id,M.moving[id]==true) end
    end
end)
