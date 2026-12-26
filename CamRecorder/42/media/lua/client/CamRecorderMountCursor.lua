require "CamRecorderEscape"
-- ISBuildingObject belongs to the later server-Lua phase, also on MP clients.
require "ISUI/ISPanel"
require "ISUI/ISButton"
require "CamRecorderFixtures"

-- Uses Viewpoint's native building bridge: crosshair hit, including hidden wall faces.
local function initialize()
if CamRecorderMountCursor then return true end
if not ISBuildingObject then return false end
CamRecorderMountCursor=ISBuildingObject:derive("CamRecorderMountCursor")
local C=CamRecorderMountCursor
function C:getSprite() return PZVideoFixtures.sprite end
function C:rotateMouse() end
function C:supportTarget(square)
    if not square then return nil end
    local objects=square:getObjects();local candidates={}
    for i=0,objects:size()-1 do
        local support,side=PZVideoFixtures.resolveSupport(square,objects:get(i))
        if support and not side then candidates[#candidates+1]=support end
    end
    if #candidates==0 then return nil end
    return {square=square,support=candidates[((self.supportIndex or 1)-1)%#candidates+1],side="N",supportMode=true}
end
function C:wallTarget(square,edge)
    if not square then return nil end
    local x,y,z=square:getX(),square:getY(),square:getZ()
    if edge==3 then x=x+1 elseif edge==4 then y=y+1 end
    local sq=getCell():getGridSquare(x,y,z)
    if not sq then return nil end
    local side=(edge==1 or edge==3) and "W" or "N"
    local wall=sq:getWall(side=="N")
    local actual,actualSide
    if wall then actual,actualSide=PZVideoFixtures.resolveSupport(sq,wall) end
    if not actual or actualSide~=side then return nil end
    local along=side=="N" and (self.joypadPositionX or .5) or (self.joypadPositionY or .5)
    along=math.max(.12,math.min(.88,along))
    return {square=sq,support=actual,side=side,along=along,supportMode=false}
end
function C:target(square)
    if self.locked and self.lockedTarget then return self.lockedTarget end
    local edge=self.nSprite or 2
    local mouse=Viewpoint and Viewpoint.Mouse
    local wx=mouse and mouse.worldX();local wy=mouse and mouse.worldY()
    if wx and wy then
        local player=getSpecificPlayer(self.player)
        square=getCell():getGridSquare(math.floor(wx),math.floor(wy),math.floor(player:getZ()))
        local fx,fy=wx-math.floor(wx),wy-math.floor(wy)
        self.joypadPositionX=fx;self.joypadPositionY=fy
        local nearest=math.min(fx,fy,1-fx,1-fy)
        edge=nearest==fy and 2 or nearest==fx and 1 or nearest==1-fx and 3 or 4
    end
    local t
    if self.mode=="support" then t=self:supportTarget(square)
    elseif self.mode=="wall" then t=self:wallTarget(square,edge)
    else t=self:wallTarget(square,edge) or self:supportTarget(square) end
        if t then
        self.supportMode=t.supportMode
        if self.heightSupport~=t.support then self.heightManual=false;self.heightSupport=t.support end
        if not self.heightManual then
            local absolute=FixtureModels.placementHeight and FixtureModels.placementHeight() or nil
            self.height=PZVideoFixtures.suggestHeight(t.support,t.supportMode==false and t.side or nil,absolute and absolute-t.square:getZ() or nil)
        end
    end
    return t
end
function C:plan(t)
    if not t then return nil end
    return PZVideoFixtures.mountPlan(t.square,t.support,t.side,self.height,self.player,t.along,self.depth or 0)
end
function C:isValidTarget(t)
    local p=getSpecificPlayer(self.player)
    if not t or not p or FixedProbe.busy() or not p:getInventory():contains(self.item,true) or self.item:getWorldItem() then return false end
    local sq=t.square;local mount=self:plan(t);if not mount then return false end
    if not PZVideoFixtures.canInstallAt(sq,mount.x,mount.y,self.player) then return false end
    local prop=t.support:getSprite():getProperties()
    if (prop:has(IsoFlagType.DoorWallN) or prop:has(IsoFlagType.DoorWallW)) and self.height<.85 then return false end
    return true
end
function C:isValid(square) return self:isValidTarget(self:target(square)) end
function C:showTarget(t,valid)
    local mount=self:plan(t)
    if mount and not PZVideoFixtures.canPreviewAt(t.square,mount.x,mount.y,self.player) then mount=nil end
    if mount then
        if not self.ghost or self.ghost:getSquare()~=t.square then
            self.ghost=IsoObject.new(t.square,PZVideoFixtures.sprite,"CamRecorder preview")
            self.ghost:getSprite():setName(PZVideoFixtures.sprite);self.ghost:setRenderYOffset(0)
        end
        local md=self.ghost:getModData();md.pzVideoMount=mount
        md.pzVideoCamera={yaw=0,pitch=0}
        if FixtureModels.setPreview then FixtureModels.setPreview(self.ghost,valid) end
        local inView=Viewpoint and Viewpoint.Loot and Viewpoint.Loot.viewOn()
        if not inView then
            local rad=math.rad(mount.yaw)
            Render3DItem(self.item,t.square,t.square:getX()+mount.x-math.sin(rad)*.084,t.square:getY()+mount.y+math.cos(rad)*.084,t.square:getZ()+mount.height,mount.yaw)
        end
    elseif FixtureModels.clearPreview then FixtureModels.clearPreview() end
    if self.panel then self.panel.valid=valid end
end
function C:render(x,y,z,square)
    self.lastSquare=square
    local t=self:target(square)
    if t then self.lastTarget=t end
    self:showTarget(t,self:isValid(square))
end
function C:tryBuild(x,y,z)
    local square=getCell():getGridSquare(x,y,z)
    if not self:isValid(square) then return end
    local t=self:target(square)
    if PZVideoFixtures.install(t.square,t.support,t.side,self.height,self.player,t.along,self.item,self.depth or 0) then self:cancel() end
end
function C:cancel()
    if FixtureModels.clearPreview then FixtureModels.clearPreview() end
    if getCell():getDrag(self.player)==self then getCell():setDrag(nil,self.player) end
    if self.panel then self.panel:removeFromUIManager();self.panel=nil end
end
function C:adjustHeight(step)
    local target=self.lockedTarget or self.lastTarget
    local limit=self.supportMode and PZVideoFixtures.postHeightLimit(target and target.support) or .95
    self.heightManual=true
    self.height=math.max(.1,math.min(limit,math.floor((self.height+step)*20+.5)/20))
end
function C:adjustDepth(step) local limit=self.supportMode and .35 or .12;self.depth=math.max(-limit,math.min(limit,math.floor(((self.depth or 0)+step)*100+.5)/100)) end
function C:toggleLock()
    self.locked=not self.locked and self.lastTarget~=nil
    self.lockedTarget=self.locked and self.lastTarget or nil
end
function C:toggleMode()
    self.mode=self.mode==nil and "wall" or self.mode=="wall" and "support" or nil
    self.supportMode=self.mode=="support";self.locked=false;self.lockedTarget=nil;self.depth=0
    self.height=math.min(self.height,self.supportMode and PZVideoFixtures.postHeightLimit() or .95)
    self.isWallLike=self.mode~="support"
end
function C:rotateKey(key)
    if key==Keyboard.KEY_ESCAPE then self:cancel();return end
    if key==Keyboard.KEY_PRIOR then self:adjustHeight(.05);return end
    if key==Keyboard.KEY_NEXT then self:adjustHeight(-.05);return end
    if key==Keyboard.KEY_HOME then self:adjustDepth(.02);return end
    if key==Keyboard.KEY_END then self:adjustDepth(-.02);return end
    if key==Keyboard.KEY_F6 then self:toggleLock();return end
    if key==Keyboard.KEY_F7 then self:toggleMode();return end
    if self.supportMode then
        if getCore():isKey(KeybindId.ROTATE_BUILDING,key) then self.supportIndex=(self.supportIndex or 1)+1 end
    else ISBuildingObject.rotateKey(self,key) end
end
function C.start(item,playerNum)
    local p=getSpecificPlayer(playerNum)
    if not p or not p:getInventory():contains(item,true) or item:getWorldItem() or FixedProbe.busy() then return false end
    local o=setmetatable({},C);C.__index=C;o:init()
    o.player=playerNum;o.character=p;o.item=item;o.height=.9;o.nSprite=2
    o.isWallLike=true;o.eastSprite=PZVideoFixtures.sprite;o.southSprite=PZVideoFixtures.sprite
    o.joypadPositionX=.5;o.joypadPositionY=.5;o.skipBuildAction=true;o.dragNilAfterPlace=true
    local panel=ISPanel:new(24,90,480,134);panel:initialise();panel.backgroundColor={r=.06,g=.07,b=.05,a=.94}
    function panel:prerender()
        ISPanel.prerender(self)
        self:drawText(CamRecorderText("MountTitle"),12,10,.86,.87,.75,1,UIFont.Medium)
        self:drawText(CamRecorderText("MountHelp"),12,36,.8,.82,.7,1,UIFont.Small)
        self:drawText(CamRecorderText(self.valid and "MountReady" or "MountInvalid"),12,57,self.valid and .6 or 1,self.valid and .8 or .5,.4,1,UIFont.Small)
        self:drawText(CamRecorderText("MountHeight",o.height),12,80,.86,.87,.75,1,UIFont.Small)
        self:drawText(CamRecorderText("MountDepth",o.depth or 0),190,80,.86,.87,.75,1,UIFont.Small)
        self:drawText(CamRecorderText(o.mode==nil and "MountAutoMode" or o.mode=="support" and "MountSupportMode" or "MountWallMode"),12,99,.86,.87,.75,1,UIFont.Small)
        self:drawText(CamRecorderText("MountKeys"),12,116,.8,.82,.7,1,UIFont.Small)
    end
    local cancel=ISButton:new(440,8,28,26,"X",o,function() o:cancel() end)
    cancel:initialise();cancel.tooltip=CamRecorderText("MountCancel");panel:addChild(cancel)
    CamRecorderEscape.attach(panel,function() o:cancel() end,false)
    panel:addToUIManager();o.panel=panel
    function panel:update()
        ISPanel.update(self)
        if getCell():getDrag(playerNum)~=o then if FixtureModels.clearPreview then FixtureModels.clearPreview() end;self:removeFromUIManager() end
        if getCell():getDrag(playerNum)==o and o.lastTarget then
            if o.locked or self:isMouseOver() then o:showTarget(o.lastTarget,o:isValidTarget(o.lastTarget))
            else o:render(0,0,0,o.lastSquare) end
        end
    end
    getCell():setDrag(o,playerNum)
    return true
end

return true
end
Events.OnGameStart.Add(initialize)
if ISBuildingObject then initialize() end
function PZVideoFixtures.startMount(item,playerNum)
    if CamRecorderAccess and not CamRecorderAccess.can(item,"ownerAccess",playerNum) then return false end
    if not initialize() then
        local player=getSpecificPlayer(playerNum)
        if player then player:Say(CamRecorderText("MountUnavailable")) end
        print("[CamRecorder] Install cursor unavailable: native ISBuildingObject not loaded")
        return false
    end
    return CamRecorderMountCursor.start(item,playerNum)
end
