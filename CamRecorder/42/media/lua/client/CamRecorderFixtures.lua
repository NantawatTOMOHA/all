require "CamRecorderDevices"
require "PZVideoLocale"
require "PZVideoNetwork"
PZVideoFixtures={sprite="media/textures/Item_CamRecorder_SecurityCamera.png"}
local F=PZVideoFixtures
local wrappers=setmetatable({},{__mode="kv"})
F.loaded={}
local function allowed() return VideoLab and VideoLab.labProfile() and not isServer() end
local REACH=2
local function near(square,x,y,playerNum,reach)
    local player=getSpecificPlayer(playerNum)
    return player and square and getCell():getGridSquare(square:getX(),square:getY(),square:getZ())==square
        and math.abs(player:getZ()-square:getZ())<1 and (player:getX()-square:getX()-x)^2+(player:getY()-square:getY()-y)^2<=(reach or REACH)^2
end
function F.canInstallAt(square,x,y,playerNum) return near(square,x,y,playerNum,3) end
function F.canPreviewAt(square,x,y,playerNum) return near(square,x,y,playerNum,6) end
local function component(playerNum)
    local player=getSpecificPlayer(playerNum);if not player then return nil end
    local items=player:getInventory():getAllTypeRecurse("CamRecorder.SecurityCamera")
    for i=0,items:size()-1 do local item=items:get(i);if not item:getWorldItem() and (not CamRecorderAccess or CamRecorderAccess.can(item,"ownerAccess",playerNum)) then return item end end
    return nil
end
local function props(object) local sprite=object and object:getSprite();return sprite and sprite:getProperties() end
local function movingLeaf(object)
    return instanceof(object,"IsoDoor") or instanceof(object,"IsoWindow") or (instanceof(object,"IsoThumpable") and object:isDoor())
end
local function walls(square)
    local n,w=square:getWall(true),square:getWall(false)
    if n and movingLeaf(n) then n=nil end;if w and movingLeaf(w) then w=nil end
    local objects=square:getObjects()
    for i=0,objects:size()-1 do
        local object=objects:get(i);local p=not object:getModData().pzVideoMount and props(object) or nil
        if p and not movingLeaf(object) and not object:getModData().pzVideoMount and not (object.isWallSE and object:isWallSE()) then
            if not n and (p:has(IsoFlagType.cutN) or p:has(IsoFlagType.DoorWallN)) then n=object end
            if not w and (p:has(IsoFlagType.cutW) or p:has(IsoFlagType.DoorWallW)) then w=object end
        end
    end
    return n,w
end
function F.resolveSupport(square,clicked)
    local p=props(clicked);if not p or clicked:getModData().pzVideoMount then return nil end
    local n,w=walls(square)
    if clicked==n then return n,"N" end;if clicked==w then return w,"W" end
    if p:has(IsoFlagType.attachedW) and w then return w,"W" end
    if p:has(IsoFlagType.attachedN) and n then return n,"N" end
    -- Decorations in a structural wall's tile must never become a centre-of-tile "post".
    if n then return n,"N" end;if w then return w,"W" end
    if movingLeaf(clicked) or p:has(IsoFlagType.solidfloor) or p:has(IsoFlagType.attachedN) or p:has(IsoFlagType.attachedW)
        or p:has(IsoFlagType.attachedS) or p:has(IsoFlagType.attachedE) or instanceof(clicked,"IsoWorldInventoryObject") then return nil end
    return clicked,nil
end
local function doorFrame(object)
    local p=props(object);return p and (p:has(IsoFlagType.DoorWallN) or p:has(IsoFlagType.DoorWallW))
end
local function repairDecoration(camera)
    if FixedProbe.busy() then return end
    local square=camera:getSquare();if not square then return end
    local md=camera:getModData();local mount=md.pzVideoMount;local objects=square:getObjects()
    for i=0,objects:size()-1 do
        local old=objects:get(i);local p=old~=camera.pzObject and props(old) or nil
        if old~=camera.pzObject and p and old:getSprite():getName()==mount.support
            and (p:has(IsoFlagType.attachedN) or p:has(IsoFlagType.attachedW) or p:has(IsoFlagType.attachedS) or p:has(IsoFlagType.attachedE)) then
            local support,side=F.resolveSupport(square,old)
            if support and support~=old and side then
                local facing=mount.yaw+(md.pzVideoCamera.yaw or 0)
                mount.x=side=="W" and .02 or .5;mount.y=side=="N" and .02 or .5
                mount.yaw=side=="N" and 0 or -90;mount.edge=side;mount.version=2;mount.support=support:getSprite():getName()
                if mount.height>.95 or (doorFrame(support) and mount.height<.85) then mount.height=.9 end
                md.pzVideoCamera.yaw=(facing-mount.yaw+180)%360-180
                camera.pzObject:invalidateRenderChunkLevel(256)
                print("[CamRecorder] Anclaje reparado: decoracion sustituida por pared estructural; camara "..md.pzVideoCamera.id)
            end
            return
        end
    end
end
local function origin(camera)
    local md=camera:getModData();local mount=md.pzVideoMount
    if mount.version~=2 then return mount.x,mount.y end
    local yaw=math.rad(mount.yaw+(md.pzVideoCamera.yaw or 0))
    if mount.body~="digital" and mount.body~="normal" then
        local base=math.rad(mount.yaw);local rear=mount.kind=="floor" and 0 or .084
        return mount.x+math.sin(base)*(.028-rear)-math.sin(yaw)*.028,mount.y-math.cos(base)*(.028-rear)+math.cos(yaw)*.028
    end
    if mount.kind=="floor" then return mount.x,mount.y end
    return mount.x-math.sin(yaw)*.084,mount.y+math.cos(yaw)*.084
end
local rebuilt=setmetatable({},{__mode="k"})
local waiting={}
local function ownSprite()
    local sprite=IsoSpriteManager.instance:getOrAddSpriteCache(F.sprite)
    if sprite:getName()~=F.sprite then sprite:setName(F.sprite) end
    return sprite
end
function F.restore(object)
    if not object or not object.getModData then return nil end
    local md=object:getModData();if not md or not md.pzVideoMount or not md.pzVideoCamera or not md.pzVideoCamera.id then return nil end
    local mount=md.pzVideoMount
    if mount.kind=="wall" then
        if (mount.y or 1)<=.08 and (mount.x or 0)>.08 then mount.edge="N"
        elseif (mount.x or 1)<=.08 and (mount.y or 0)>.08 then mount.edge="W" end
    end
    local ready=FixtureModels.prepare()
    local sprite=ownSprite();local current=object:getSprite()
    if current~=sprite then object:setSprite(sprite) end
    object:setRenderYOffset(0)
    if ready and (current~=sprite or not rebuilt[object]) then object:invalidateRenderChunkLevel(256);rebuilt[object]=true
    elseif not ready then rebuilt[object]=nil;local sq=object:getSquare();if sq then waiting[sq]=true end end
    return F.wrap(object)
end
local function restoreSquare(square)
    if not square or not square.getObjects then return end
    local objects=square:getObjects();if not objects then return end
    for i=0,objects:size()-1 do
        local object=objects:get(i)
        -- getModData creates a Lua table even when the object has no stored data.
        if object:hasModData() and object:getModData().pzVideoMount then F.restore(object) end
    end
end
function F.wrap(object)
    if not object or not object.getModData then return nil end
    local stored=object:getModData();if not stored or not stored.pzVideoMount then return nil end
    if wrappers[object] then local camera=wrappers[object];repairDecoration(camera);F.loaded[camera:getModData().pzVideoCamera.id]=camera;if PZVideoPower then PZVideoPower.track(camera) end;return camera end
    local camera={pzObject=object}
    function camera:getFullType()
        local body=self:getModData().pzVideoMount.body
        if body=="digital" then return "CamRecorder.VideoCameraPrototype" end
        if body=="normal" then return "CamRecorder.VideoCameraNormal" end
        return "CamRecorder.SecurityCamera"
    end
    function camera:getModData() return self.pzObject:getModData() end
    function camera:getContainer() return nil end
    function camera:getWorldItem() return self end
    function camera:getSquare() return self.pzObject:getSquare() end
    function camera:getWorldPosX() local x=origin(self);return self:getSquare():getX()+x end
    function camera:getWorldPosY() local _,y=origin(self);return self:getSquare():getY()+y end
    function camera:getWorldPosZ() return self:getSquare():getZ()+self:getModData().pzVideoMount.height end
    function camera:getWorldZRotation() return self:getModData().pzVideoMount.yaw end
    if not isClient() and CamRecorderMotionServer then CamRecorderMotionServer.track(object) end
    repairDecoration(camera);wrappers[object]=camera;F.loaded[camera:getModData().pzVideoCamera.id]=camera
    if PZVideoPower then PZVideoPower.track(camera) end
    return camera
end
function F.position(camera)
    if PZVideoDevices.isNative(camera) then return PZVideoImekagi.position(camera) end
    local square=camera:getSquare()
    if not square or getCell():getGridSquare(square:getX(),square:getY(),square:getZ())~=square
        or not square:getObjects():contains(camera.pzObject) then return nil,"instalacion no cargada" end
    local mount=camera:getModData().pzVideoMount
    if mount.kind=="floor" then return {x=camera:getWorldPosX(),y=camera:getWorldPosY(),z=camera:getWorldPosZ(),rotation=mount.yaw} end
    local supported=false
    local objects=square:getObjects()
    for i=0,objects:size()-1 do
        local object=objects:get(i);local sprite=object:getSprite()
        if object~=camera.pzObject and sprite and sprite:getName()==mount.support then supported=true;break end
    end
    if not supported then return nil,"soporte retirado; desmonta la camara para recuperarla" end
    return {x=camera:getWorldPosX(),y=camera:getWorldPosY(),z=camera:getWorldPosZ(),rotation=mount.yaw}
end
function F.accessible(camera,playerNum,range)
    if PZVideoDevices.isNative(camera) then return PZVideoImekagi.accessible(camera,playerNum,range) end
    local player=getSpecificPlayer(playerNum);local p=F.position(camera)
    local mount=camera:getModData().pzVideoMount;local sq=camera:getSquare()
    return player and p and math.abs(player:getZ()-camera:getSquare():getZ())<1
        and (player:getX()-sq:getX()-mount.x)^2+(player:getY()-sq:getY()-mount.y)^2<=math.min(range or REACH,REACH)^2
end
function F.outwardYaw(square,edge,player)
    if not square or not player then return nil end
    -- The wall belongs to the tile on its interior side. Look toward the player, away from the house when they stand outside.
    if edge=="N" then return player:getY()<square:getY() and 180 or 0 end
    if edge=="W" then return player:getX()<square:getX() and 90 or -90 end
end
function F.postYaw(square,player)
    if not square or not player then return nil end
    local dx=player:getX()-(square:getX()+.5);local dy=player:getY()-(square:getY()+.5)
    if math.abs(dx)>=math.abs(dy) then return dx>=0 and -90 or 90 end
    return dy>=0 and 0 or 180
end
function F.placePost(mount,yaw)
    yaw=(yaw+180)%360-180
    local rad=math.rad(yaw)
    mount.yaw=yaw;mount.x=.5-math.sin(rad)*.07;mount.y=.5+math.cos(rad)*.07
end
function F.kind(camera)
    local mount=camera and camera:getModData().pzVideoMount
    if not mount then return nil end
    if mount.kind=="floor" or mount.kind=="wall" or mount.kind=="post" then return mount.kind end
    local square=camera:getSquare()
    if square then
        local n,w=walls(square)
        if n and n:getSprite() and n:getSprite():getName()==mount.support then return "wall" end
        if w and w:getSprite() and w:getSprite():getName()==mount.support then return "wall" end
    end
    if (mount.y or 1)<=.08 or (mount.x or 1)<=.08 then return "wall" end
    return "post"
end
local function supportObject(camera)
    local mount=camera:getModData().pzVideoMount;local square=camera:getSquare();if not mount or not square then return nil end
    local objects=square:getObjects()
    for i=0,objects:size()-1 do
        local object=objects:get(i);local sprite=object:getSprite()
        if object~=camera.pzObject and sprite and sprite:getName()==mount.support then return object end
    end
end
local function supportTop(support)
    if not support then return nil end
    local p=props(support);local top=FixtureModels.supportHeight and FixtureModels.supportHeight(support) or nil
    if not top and p then
        if p:has(IsoFlagType.HoppableN) or p:has(IsoFlagType.HoppableW) then top=.45
        elseif p.val then local surface=tonumber(p:val("Surface"));if surface and surface>0 then top=surface/96 end end
    end
    return top
end
local function postHeightLimit(top)
    return top and math.max(.1,math.min(CamRecorderNet.postHeightMax,math.floor((top-.05)*20+.0001)/20)) or 1.25
end
function F.postHeightLimit(support) return postHeightLimit(supportTop(support)) end
function F.heightLimits(camera)
    local kind=F.kind(camera)
    if kind=="wall" and doorFrame(supportObject(camera)) then return .85,.95 end
    if kind=="wall" then return .1,1 end
    if kind=="post" then return .1,F.postHeightLimit(supportObject(camera)) end
    return .1,1.25
end
function F.suggestHeight(support,side,hitHeight)
    local top=supportTop(support)
    local high=math.max(.1,math.min(side and .95 or postHeightLimit(top),(top or (side and 1 or .65))-.05))
    if doorFrame(support) then return .9 end
    return math.max(.1,math.min(high,hitHeight or high))
end
local function resume(camera,playerNum,selected,live)
    camera.pzObject:invalidateRenderChunkLevel(256)
    if camera.pzObject.transmitModData then camera.pzObject:transmitModData() end
    if CamRecorderNet then CamRecorderNet.publish(camera) end
    if selected and PZVideoDevices.selectForDevice(camera,playerNum) and live then FixedProbe.startLivePreview(PZVideoPlaybackUI.frameRate()) end
end
local function recording(camera)
    local id=camera and camera:getModData().pzVideoCamera and camera:getModData().pzVideoCamera.id
    return id and FixedProbe.recordingActive and FixedProbe.recordingActive(id) or false
end
function F.nudge(camera,axis,playerNum)
    if CamRecorderAccess and not CamRecorderAccess.can(camera,"admin",playerNum) then return false end
    if not allowed() or recording(camera) or not F.accessible(camera,playerNum) then return false end
    if axis~="left" and axis~="right" and axis~="up" and axis~="down" then return false end
    local md=camera:getModData();local mount=md.pzVideoMount
    local nextHeight
    if axis=="up" or axis=="down" then
        local lo,hi=F.heightLimits(camera);local step=axis=="up" and .05 or -.05
        hi=math.max(hi,mount.height)
        nextHeight=math.max(lo,math.min(hi,math.floor((mount.height+step)*20+.5)/20))
        if math.abs(nextHeight-mount.height)<.001 then return false end
    end
    if isClient() and CamRecorderAccess and PZVideoDevices.isSecurity(camera) then return CamRecorderAccess.edit(camera,"mount",{axis=axis},playerNum) end
    local selected=FixedProbe.deviceId()==md.pzVideoCamera.id
    local live=selected and FixedProbe.livePreviewEnabled and FixedProbe.livePreviewEnabled()
    if selected then FixedProbe.stopLivePreview() end
    if nextHeight then
        mount.height=nextHeight;camera.pzObject:setRenderYOffset(0)
    elseif F.kind(camera)=="post" then F.placePost(mount,mount.yaw+(axis=="left" and -15 or 15))
    else
        local edge=mount.edge=="W" and "W" or "N"
        local sign=(axis=="left" and 1 or -1)*.05
        if edge=="N" then mount.x=math.max(.12,math.min(.88,mount.x+math.cos(math.rad(mount.yaw))*sign))
        else mount.y=math.max(.12,math.min(.88,mount.y+math.sin(math.rad(mount.yaw))*sign)) end
    end
    resume(camera,playerNum,selected,live)
    return true
end
function F.adjustDepth(camera,delta,playerNum)
    if isClient() and CamRecorderAccess and PZVideoDevices.isSecurity(camera) then return CamRecorderAccess.edit(camera,"mount",{axis="depth",delta=delta},playerNum) end
    if CamRecorderAccess and not CamRecorderAccess.can(camera,"admin",playerNum) then return false end
    if not allowed() or recording(camera) or not F.accessible(camera,playerNum) or (delta~=.02 and delta~=-.02) then return false end
    local mount=camera:getModData().pzVideoMount;local limit=F.kind(camera)=="wall" and .12 or .35
    local old=mount.depth or 0;local nextDepth=math.max(-limit,math.min(limit,math.floor((old+delta)*100+.5)/100))
    if math.abs(nextDepth-old)<.001 then return false end
    local selected=FixedProbe.deviceId()==camera:getModData().pzVideoCamera.id
    local live=selected and FixedProbe.livePreviewEnabled and FixedProbe.livePreviewEnabled()
    if selected then FixedProbe.stopLivePreview() end
    local rad=math.rad(mount.yaw);mount.x=mount.x-math.sin(rad)*(nextDepth-old);mount.y=mount.y+math.cos(rad)*(nextDepth-old);mount.depth=nextDepth
    resume(camera,playerNum,selected,live);return true
end
function F.openInstallation(camera,playerNum)
    if CamRecorderAccess and not CamRecorderAccess.can(camera,"admin",playerNum) then return false end
    require "CamRecorderInstallationUI"
    return CamRecorderInstallationUI.open(camera,playerNum)
end
function F.face(camera,yaw,playerNum)
    if isClient() and CamRecorderAccess and PZVideoDevices.isSecurity(camera) then return CamRecorderAccess.edit(camera,"mount",{axis="face",yaw=yaw},playerNum) end
    if CamRecorderAccess and not CamRecorderAccess.can(camera,"admin",playerNum) then return false end
    if not allowed() or recording(camera) or F.kind(camera)~="post" or not F.accessible(camera,playerNum) then return false end
    if yaw~=0 and yaw~=90 and yaw~=-90 and yaw~=180 then return false end
    local md=camera:getModData()
    local selected=FixedProbe.deviceId()==md.pzVideoCamera.id
    local live=selected and FixedProbe.livePreviewEnabled and FixedProbe.livePreviewEnabled()
    if selected then FixedProbe.stopLivePreview() end
    F.placePost(md.pzVideoMount,yaw)
    md.pzVideoCamera.yaw=0;md.pzVideoCamera.pitch=0
    resume(camera,playerNum,selected,live)
    return true
end
local function plain(value,depth)
    if depth>4 then return nil end
    local kind=type(value)
    if kind=="number" or kind=="string" or kind=="boolean" then return value end
    if kind~="table" then return nil end
    local copy={}
    for key,inner in pairs(value) do
        if type(key)=="string" or type(key)=="number" then
            local stored=plain(inner,depth+1)
            if stored~=nil then copy[key]=stored end
        end
    end
    return copy
end
local function sendFixture(item,square,mount,camera)
    local player=getPlayer()
    if not player or not item or not item.getID or not square then return false end
    sendClientCommand(player,"CamRecorder","placeFixture",{
        itemId=item:getID(),x=square:getX(),y=square:getY(),z=square:getZ(),
        mount=plain(mount,0),camera=plain(camera,0)
    })
    return true
end
function F.placeStand(item,square,playerNum)
    local player=getSpecificPlayer(playerNum)
    if not allowed() or FixedProbe.busy() or not player or not square or not item or PZVideoDevices.isSecurity(item) or PZVideoDevices.isFixture(item) then return false end
    if not player:getInventory():contains(item,true) or not FixtureModels.prepare() then return false end
    if getCell():getGridSquare(square:getX(),square:getY(),square:getZ())~=square or math.abs(player:getZ()-square:getZ())>=1
        or (player:getX()-square:getX()-.5)^2+(player:getY()-square:getY()-.5)^2>4 then return false end
    local objects=square:getObjects()
    for i=0,objects:size()-1 do
        local mount=objects:get(i):getModData().pzVideoMount
        if mount and mount.kind=="floor" then return false end
    end
    local yaw=F.postYaw(square,player) or 0
    local cameraData=plain(item:getModData().pzVideoCamera,0) or {version=1,id=getRandomUUID(),yaw=0,pitch=0,height=0,fov=60,powered=false}
    cameraData.portable=false;cameraData.powered=false;cameraData.height=0;cameraData.watch=nil;cameraData.yaw=0;cameraData.pitch=0;cameraData.fov=60
    local mount={version=2,x=.5,y=.5,height=.2,yaw=yaw,kind="floor",body=(item:getFullType()==PZVideoDevices.itemType or item:getFullType()=="CamRecorder.VideoCameraVHSCPreview") and "digital" or "normal"}
    if isClient() then return sendFixture(item,square,mount,cameraData) end
    ownSprite()
    local object=IsoObject.new(square,F.sprite,PZVideoDevices.label(item))
    object:getSprite():setName(F.sprite);object:setRenderYOffset(0)
    local md=object:getModData()
    md.pzVideoMount=mount
    md.pzVideoCamera=cameraData
    if kit and kit:getFullType()=="CamRecorder.SecurityCamera" then md.pzVideoAccess=kit:getModData().pzVideoAccess or {version=1,owner=player.getUsername and player:getUsername() or "singleplayer",circuit="singleplayer"} end
    square:AddSpecialObject(object)
    if not square:getObjects():contains(object) then return false end
    if player:getPrimaryHandItem()==item then player:setPrimaryHandItem(nil) end
    if player:getSecondaryHandItem()==item then player:setSecondaryHandItem(nil) end
    item:getContainer():Remove(item)
    F.wrap(object);object:invalidateRenderChunkLevel(256)
    return true
end
local adopting,adoptedItems={},{}
local function copyData(source)
    local saved={}
    for key,value in pairs(source) do
        if type(value)=="table" then local inner={}; for innerKey,innerValue in pairs(value) do inner[innerKey]=innerValue end; saved[key]=inner
        else saved[key]=value end
    end
    return saved
end
function F.adoptPlaced(item,world)
    if adoptedItems[item] then return true end
    if not allowed() or adopting[item] or not item or not world or PZVideoDevices.isSecurity(item) or PZVideoDevices.isFixture(item) then return false end
    if not item.getModData or not item:getModData().pzVideoCamera or not world.getSquare then return false end
    local square=world:getSquare()
    if not square or getCell():getGridSquare(square:getX(),square:getY(),square:getZ())~=square or not FixtureModels or not FixtureModels.prepare() then return false end
    adopting[item]=true
    local saved=copyData(item:getModData().pzVideoCamera)
    local x=world.getOffX and world:getOffX() or (world:getWorldPosX()-square:getX())
    local y=world.getOffY and world:getOffY() or (world:getWorldPosY()-square:getY())
    local height=world.getOffZ and world:getOffZ() or (world:getWorldPosZ()-square:getZ())
    x=math.max(0,math.min(1,x));y=math.max(0,math.min(1,y))
    if height<0 then height=0 elseif height>1.25 then height=1.25 end
    local yaw=item.getWorldZRotation and item:getWorldZRotation() or 0
    saved.portable=false;saved.height=0;saved.watch=nil;saved.yaw=0;saved.pitch=0;saved.fov=60
    local placedMount={version=2,x=x,y=y,height=height,yaw=yaw,kind="floor",body=(item:getFullType()==PZVideoDevices.itemType or item:getFullType()=="CamRecorder.VideoCameraVHSCPreview") and "digital" or "normal"}
    if isClient() then adopting[item]=nil;return sendFixture(item,square,placedMount,saved) end
    ownSprite()
    local object=IsoObject.new(square,F.sprite,PZVideoDevices.label(item))
    object:getSprite():setName(F.sprite);object:setRenderYOffset(0)
    local md=object:getModData()
    md.pzVideoMount=placedMount
    md.pzVideoCamera=saved
    square:AddSpecialObject(object)
    if not square:getObjects():contains(object) then adopting[item]=nil;return false end
    local container=item.getContainer and item:getContainer()
    if container and container.Remove then container:Remove(item) end
    if square.transmitRemoveItemFromSquare then square:transmitRemoveItemFromSquare(world) end
    if world.removeFromWorld then world:removeFromWorld() end
    if world.removeFromSquare then world:removeFromSquare() end
    if world.setSquare then world:setSquare(nil) end
    if item.setWorldItem then item:setWorldItem(nil) end
    F.wrap(object);object:invalidateRenderChunkLevel(256)
    adopting[item]=nil;adoptedItems[item]=true
    return true
end
function F.collectPlaced() end
function F.mountPlan(square,support,side,height,playerNum,along,depth)
    local player=getSpecificPlayer(playerNum)
    if not player then return nil end
    local actual,wallSide=F.resolveSupport(square,support)
    if not actual or (wallSide and side~=wallSide) then return nil end
    if type(height)~="number" or height~=height or height<.1
        or height>(wallSide and .95 or F.postHeightLimit(actual)) then return nil end
    depth=depth or 0
    if type(depth)~="number" or depth~=depth or math.abs(depth)>(wallSide and .12 or .35) then return nil end
    if along~=nil and (type(along)~="number" or along~=along or along<.12 or along>.88) then return nil end
    if wallSide and height>.95 then return nil end
    if doorFrame(actual) and height<.85 then return nil end
    local yaw=wallSide and F.outwardYaw(square,side,player) or F.postYaw(square,player)
    if not yaw then return nil end
    local x,y
    if wallSide then x=side=="W" and .02 or (along or .5);y=side=="N" and .02 or (along or .5)
    else local rad=math.rad(yaw);x=.5-math.sin(rad)*.07;y=.5+math.cos(rad)*.07 end
    x=x-math.sin(math.rad(yaw))*depth;y=y+math.cos(math.rad(yaw))*depth
    return {version=2,x=x,y=y,height=height,yaw=yaw,support=actual:getSprite():getName(),kind=wallSide and "wall" or "post",edge=wallSide,depth=depth}
end
function F.install(square,support,side,height,playerNum,along,selectedKit,depth)
    local player=getSpecificPlayer(playerNum)
    if not allowed() or FixedProbe.busy() or not player or not square or not support or not support:getSprite() then return false end
    local actual,wallSide=F.resolveSupport(square,support);if not actual then return false end
    support=actual;if wallSide and side~=wallSide then return false end
    local kit=selectedKit or component(playerNum);if not PZVideoDevices.isSecurity(kit) or not kit or not player:getInventory():contains(kit,true) then return false end
    if support:getSprite():getProperties():has(IsoFlagType.solidfloor) or support:getModData().pzVideoMount or instanceof(support,"IsoWorldInventoryObject") then return false end
    if along~=nil and (type(along)~="number" or along~=along or along<.12 or along>.88) then return false end
    if getCell():getGridSquare(square:getX(),square:getY(),square:getZ())~=square or not square:getObjects():contains(support)
        then return false end
    if not FixtureModels.prepare() then return false end
    local wall=wallSide~=nil
    if wall and (side~="N" and side~="W") then return false end
    local mount=F.mountPlan(square,support,side,height,playerNum,along,depth)
    if not mount or not F.canInstallAt(square,mount.x,mount.y,playerNum) then return false end
    local cameraData=plain(kit:getModData().pzVideoCamera,0) or {version=1,id=getRandomUUID(),yaw=0,pitch=0,height=0,fov=60,powered=false}
    cameraData.portable=false;cameraData.powered=false;cameraData.height=0
    cameraData.yaw=0;cameraData.pitch=0;cameraData.fov=60;cameraData.watch=nil
    if isClient() then return sendFixture(kit,square,mount,cameraData) end
    ownSprite()
    local object=IsoObject.new(square,F.sprite,"Camara de seguridad")
    object:getSprite():setName(F.sprite);object:setRenderYOffset(0)
    local md=object:getModData()
    md.pzVideoMount=mount
    md.pzVideoCamera=cameraData
    if kit and kit:getFullType()=="CamRecorder.SecurityCamera" then md.pzVideoAccess=kit:getModData().pzVideoAccess or {version=1,owner=player.getUsername and player:getUsername() or "singleplayer",circuit="singleplayer"} end
    square:AddSpecialObject(object)
    if not square:getObjects():contains(object) then return false end
    if player:getPrimaryHandItem()==kit then player:setPrimaryHandItem(nil) end
    if player:getSecondaryHandItem()==kit then player:setSecondaryHandItem(nil) end
    kit:getContainer():Remove(kit)
    F.wrap(object)
    object:invalidateRenderChunkLevel(256)
    return true
end
function F.remove(camera,playerNum)
    if CamRecorderAccess and not CamRecorderAccess.can(camera,"ownerAccess",playerNum) then return false end
    if not allowed() or recording(camera) then return false end
    local player=getSpecificPlayer(playerNum);local square=camera:getSquare()
    if not player or not square or not square:getObjects():contains(camera.pzObject) or math.abs(player:getZ()-square:getZ())>=1
        or not near(square,camera:getModData().pzVideoMount.x,camera:getModData().pzVideoMount.y,playerNum) then return false end
    camera:getModData().pzVideoCamera.watch=nil
    if isClient() then
        local object=camera.pzObject
        sendClientCommand(player,"CamRecorder","removeFixture",{
            x=square:getX(),y=square:getY(),z=square:getZ(),index=object:getObjectIndex(),
            cameraId=camera:getModData().pzVideoCamera.id
        })
        F.loaded[camera:getModData().pzVideoCamera.id]=nil
        return true
    end
    local item=player:getInventory():AddItem(camera:getFullType());if not item then return false end
    item:getModData().pzVideoCamera=camera:getModData().pzVideoCamera;item:getModData().pzVideoAccess=camera:getModData().pzVideoAccess
    if FixedProbe.recordingActive and FixedProbe.recordingActive(item:getModData().pzVideoCamera.id) then FixedProbe.stop()
    elseif FixedProbe.releaseInspection and FixedProbe.deviceId()==item:getModData().pzVideoCamera.id then FixedProbe.releaseInspection() end
    square:transmitRemoveItemFromSquare(camera.pzObject)
    F.loaded[camera:getModData().pzVideoCamera.id]=nil
    return true
end
function F.rotate(camera,delta,playerNum)
    if isClient() and CamRecorderAccess and PZVideoDevices.isSecurity(camera) then local d=camera:getModData().pzVideoCamera;return CamRecorderAccess.edit(camera,"aim",{yaw=((d.yaw or 0)+delta+180)%360-180,pitch=d.pitch or 0,fov=d.fov or 60},playerNum) end
    if CamRecorderAccess and not CamRecorderAccess.can(camera,"admin",playerNum) then return false end
    if not allowed() or recording(camera) or not F.accessible(camera,playerNum) or (delta~=-15 and delta~=15) then return false end
    local md=camera:getModData();local mount=md.pzVideoMount;local selected=FixedProbe.deviceId()==md.pzVideoCamera.id
    local wasLive=selected and FixedProbe.livePreviewEnabled()
    if selected then PZVideoDevices.savePose();FixedProbe.stopLivePreview() end
    if mount.version~=2 then
        local square=camera:getSquare();local n,w=square:getWall(true),square:getWall(false)
        if n and n:getSprite():getName()==mount.support then mount.x=.5;mount.y=.02
        elseif w and w:getSprite():getName()==mount.support then mount.x=.02;mount.y=.5
        else local yaw=math.rad(mount.yaw);mount.x=mount.x+math.sin(yaw)*.084;mount.y=mount.y-math.cos(yaw)*.084 end
        mount.version=2
    end
    md.pzVideoCamera.yaw=((md.pzVideoCamera.yaw or 0)+delta+180)%360-180
    camera.pzObject:invalidateRenderChunkLevel(256)
    if selected and PZVideoDevices.selectForDevice(camera,playerNum) and wasLive then FixedProbe.startLivePreview(PZVideoPlaybackUI.frameRate()) end
    return true
end
function F.playerNearSquare(square,playerNum,reach)
    local player=getSpecificPlayer(playerNum)
    if not player or not square or getCell():getGridSquare(square:getX(),square:getY(),square:getZ())~=square then return false end
    if math.abs(player:getZ()-square:getZ())>=1 then return false end
    return (player:getX()-square:getX()-.5)^2+(player:getY()-square:getY()-.5)^2<=reach*reach
end
function F.addCameraOptions(context,camera,playerNum)
    local mount=camera:getModData().pzVideoMount;local data=camera:getModData().pzVideoCamera
    if not mount or not data then return end
    if CamRecorderAccess and PZVideoDevices.isSecurity(camera) then CamRecorderAccess.request(camera,playerNum);if not CamRecorderAccess.can(camera,"view",playerNum) then return end end
    local recording=FixedProbe.recordingActive and FixedProbe.recordingActive(data.id) or false
    local body=camera.pzObject
    if mount.kind=="floor" then
        context:addOption(getText("IGUI_DeviceOptions"),camera,PZVideoPlaybackUI.open,playerNum,body)
        if PZVideoMemoryItems and PZVideoMemoryItems.addCameraMenu then PZVideoMemoryItems.addCameraMenu(context,camera,playerNum) end
        if PZVideoPower and PZVideoPower.addMenu then PZVideoPower.addMenu(context,camera,playerNum) end
        if not CamRecorderAccess or CamRecorderAccess.can(camera,"ownerAccess",playerNum) then local take=context:addOption(CamRecorderText("PickUpCamcorder"),camera,F.remove,playerNum,body);take.notAvailable=recording end
        return
    end
    local option=context:addOption(CamRecorderText("InstalledSecurity",PZVideoDevices.cameraName(camera)),body,nil)
    local menu=ISContextMenu:getNew(context);context:addSubMenu(option,menu)
    context:addOption(getText("IGUI_DeviceOptions"),camera,PZVideoPlaybackUI.open,playerNum,body)
    if not CamRecorderAccess or CamRecorderAccess.can(camera,"admin",playerNum) then
        context:addOption(CamRecorderText("AdjustInstallation"),camera,PZVideoPlaybackUI.open,playerNum,"aim")
    end
    if PZVideoMemoryItems and PZVideoMemoryItems.addCameraMenu then PZVideoMemoryItems.addCameraMenu(menu,camera,playerNum) end
    if data.watch then
        local armed=menu:addOption(FixedProbe.recordingActive(data.id) and CamRecorderText("WatchRecording") or CamRecorderText("WatchResume"),body,nil);armed.notAvailable=true
    end
    if not CamRecorderAccess or CamRecorderAccess.can(camera,"ownerAccess",playerNum) then local remove=menu:addOption(CamRecorderText("Unmount"),camera,F.remove,playerNum,body);remove.notAvailable=recording end
end
function F.beginInstall(kit,playerNum)
    require "CamRecorderMountCursor"
    return F.startMount(kit,playerNum)
end
-- The quick interaction overlay harvests the ordinary right-click menu. Hide only
-- the installation entry during that harvest; installed-device actions stay intact.
function F.hookQuickMenu()
    if not ViewpointInteract or not ViewpointInteract.build or F.quickBuild==ViewpointInteract.build then return end
    local original=ViewpointInteract.build
    local function build(...)
        local previous=F.quickContext;F.quickContext=true
        local success,ok,result=pcall(original,...)
        F.quickContext=previous
        if not success then error(ok) end
        return ok,result
    end
    F.quickBuild=build;ViewpointInteract.build=build
end
function F.fillContext(playerNum,context,objects)
    if not allowed() or not objects then return false end
    local seen,any={},false
    for _,clicked in ipairs(objects) do
        local square=clicked and clicked.getSquare and clicked:getSquare()
        if square and not seen[square] then
            seen[square]=true
            local highlighted=F.wrap(clicked)
            local all=square:getObjects()
            for n=0,all:size()-1 do
                local ok,camera=pcall(F.wrap,all:get(n))
                local mount=ok and camera and camera:getModData().pzVideoMount
                if mount and (near(square,mount.x,mount.y,playerNum) or near(square,.5,.5,playerNum) or (highlighted and F.playerNearSquare(square,playerNum,4))) then
                    if context then F.addCameraOptions(context,camera,playerNum) end
                    any=true
                end
            end
            if not F.quickContext then
                local anchor=clicked
                local clickedMount=clicked:getModData().pzVideoMount
                if clickedMount and clickedMount.support and clickedMount.kind~="floor" then
                    for n=0,all:size()-1 do
                        local object=all:get(n);local sprite=object:getSprite()
                        if sprite and not object:getModData().pzVideoMount and sprite:getName()==clickedMount.support then anchor=object;break end
                    end
                end
                local support,wallSide=F.resolveSupport(square,anchor)
                local occupied=false
                if support then
                    for n=0,all:size()-1 do
                        local mount=all:get(n):getModData().pzVideoMount
                        if mount and mount.support==support:getSprite():getName() and mount.kind~="floor" then occupied=true;break end
                    end
                end
                local kit=component(playerNum)
                local x=wallSide=="W" and .02 or .5;local y=wallSide=="N" and .02 or .5
                if support and kit and F.canInstallAt(square,x,y,playerNum) then
                    if context then
                        local entry=context:addOption(CamRecorderText(occupied and "InstallAnother" or "MountTitle"),kit,F.beginInstall,playerNum)
                        entry.notAvailable=FixedProbe.busy()
                    end
                    any=true
                end
            end
        end
    end
    return any
end
Events.OnFillWorldObjectContextMenu.Add(function(playerNum,context,objects,test)
    if test or not allowed() then return end
    F.fillContext(playerNum,context,objects)
end)
if ISWorldObjectContextMenu and not ISWorldObjectContextMenu.pzVideoMenuWrapped then
    ISWorldObjectContextMenu.pzVideoMenuWrapped=true
    F.vanillaWorldMenu=ISWorldObjectContextMenu.createMenu
    function ISWorldObjectContextMenu.createMenu(player,worldobjects,x,y,test)
        local context=F.vanillaWorldMenu(player,worldobjects,x,y,test)
        if context then return context end
        if test then
            if F.fillContext(player,nil,worldobjects) then
                if ISWorldObjectContextMenu.setTest then ISWorldObjectContextMenu.setTest() end
                return true
            end
            return context
        end
        if not F.fillContext(player,nil,worldobjects) then return context end
        context=ISContextMenu.get(player,x,y)
        F.fillContext(player,context,worldobjects)
        return context
    end
end
Events.OnGameStart.Add(function()
    if not allowed() then return end
    F.hookQuickMenu()
    FixtureModels.prepare()
    for square in pairs(waiting) do waiting[square]=nil;restoreSquare(square) end
end)
Events.OnObjectAdded.Add(function(object)
    if not object or not VideoLab or isServer() or not VideoLab.worldProfile() then return end
    if object:hasModData() and object:getModData().pzVideoMount then F.restore(object) end
end)
Events.LoadGridsquare.Add(function(square)
    if not VideoLab or isServer() or not VideoLab.worldProfile() then return end
    restoreSquare(square)
end)
Events.OnGameBoot.Add(function()
    if allowed() then ownSprite() end
end)
