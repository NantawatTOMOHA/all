require "CamRecorderDevices"
require "CamRecorderFixtures"
require "CamRecorderPower"

-- Adapter only: keep the vanilla sprite/model, moveable and world object intact.
PZVideoImekagi={}
local I=PZVideoImekagi
local wrappers=setmetatable({},{__mode="k"})
local rotations={appliances_com_01_44=0,appliances_com_01_45=-90,appliances_com_01_46=90,appliances_com_01_47=180}
local offsets={appliances_com_01_44={.0054,.1045},appliances_com_01_45={.0712,.0161},appliances_com_01_46={.0508,.0975},appliances_com_01_47={-.0397,.0391}}
local function allowed() return VideoLab and VideoLab.labProfile() and not isServer() end
local function spriteName(object)
    local sprite=object and object.getSprite and object:getSprite()
    return sprite and sprite:getName()
end
function I.matches(object) return rotations[spriteName(object)]~=nil end
function I.position(camera)
    local object=camera and camera.pzObject
    local square=object and object:getSquare()
    local name=spriteName(object);local rotation=rotations[name]
    if not square or rotation==nil or getCell():getGridSquare(square:getX(),square:getY(),square:getZ())~=square
        or not square:getObjects():contains(object) then return nil,"Imekagi no cargada o retirada" end
    local radians=math.rad(rotation);local offset=offsets[name]
    -- Voxel model: lens at about 1.7 tile units above its tripod; convert to PZ floors.
    -- The backend adds another .12 forward and .025 vertically.
    return {x=square:getX()+.5+offset[1]-math.sin(radians)*.58,
        y=square:getY()+.5+offset[2]+math.cos(radians)*.58,
        z=square:getZ()+1.7/2.4494895935058594-.025,rotation=rotation}
end
function I.accessible(camera,playerNum,range)
    if not I.position(camera) then return false end
    local player=getSpecificPlayer(playerNum or 0);local square=camera:getSquare()
    local reach=math.min(range or 2,2)
    return player and math.abs(player:getZ()-square:getZ())<1
        and (player:getX()-square:getX()-.5)^2+(player:getY()-square:getY()-.5)^2<=reach*reach or false
end
function I.wrap(object)
    if not I.matches(object) then return nil end
    if wrappers[object] then return wrappers[object] end
    local camera={pzObject=object,pzNativeImekagi=true}
    function camera:getFullType() return "Base.Mov_TVCamera" end
    function camera:getModData() return self.pzObject:getModData() end
    function camera:getSquare() return self.pzObject:getSquare() end
    function camera:getContainer() return nil end
    function camera:getWorldItem() return self end
    function camera:getWorldPosX() local p=I.position(self);return p and p.x or 0 end
    function camera:getWorldPosY() local p=I.position(self);return p and p.y or 0 end
    function camera:getWorldPosZ() local p=I.position(self);return p and p.z or 0 end
    function camera:getWorldZRotation() return rotations[spriteName(self.pzObject)] or 0 end
    local md=object:getModData()
    if not md.pzVideoCamera and type(md.movableData)=="table" and type(md.movableData.camRecorder)=="table" then
        md.pzVideoCamera=md.movableData.camRecorder
        -- Placing carried furniture reconnects its supply, not its power switch.
        -- Existing world objects keep their root state when a chunk is reloaded.
        md.pzVideoCamera.powered=false
    end
    wrappers[object]=camera
    local data=PZVideoDevices.ensureData(camera);data.portable=false
    -- Vanilla moveables preserve movableData on pickup/place, not arbitrary root data.
    if type(md.movableData)~="table" then md.movableData={} end
    md.movableData.camRecorder=data
    return camera
end
function I.fillContext(playerNum,context,objects)
    if not allowed() or not objects then return false end
    local seen,any={},false
    for _,clicked in ipairs(objects) do
        local square=clicked and clicked.getSquare and clicked:getSquare()
        if square and not seen[square] and PZVideoFixtures.playerNearSquare(square,playerNum,2) then
            seen[square]=true
            local all=square:getObjects()
            for n=0,all:size()-1 do
                local object=all:get(n)
                if I.matches(object) then
                    any=true
                    if context then
                        local camera=I.wrap(object)
                        context:addOption(getText("IGUI_DeviceOptions")..": Imekagi HK533P",camera,PZVideoPlaybackUI.open,playerNum)
                        PZVideoMemoryItems.addCameraMenu(context,camera,playerNum)
                    end
                end
            end
        end
    end
    return any
end
Events.OnFillWorldObjectContextMenu.Add(function(playerNum,context,objects,test)
    if not test then I.fillContext(playerNum,context,objects) end
end)
-- Register existing devices after a reload without creating data on every decorative camera.
Events.LoadGridsquare.Add(function(square)
    if not VideoLab or isServer() or not VideoLab.worldProfile() then return end
    local objects=square:getObjects()
    for n=0,objects:size()-1 do
        local object=objects:get(n)
        if I.matches(object) then
            local md=object:getModData()
            if md.pzVideoCamera or (type(md.movableData)=="table" and md.movableData.camRecorder) then I.wrap(object) end
        end
    end
end)
-- Viewpoint can omit the vanilla menu for objects without vanilla actions.
if ISWorldObjectContextMenu and not ISWorldObjectContextMenu.camRecorderImekagiMenu then
    ISWorldObjectContextMenu.camRecorderImekagiMenu=true
    local previous=ISWorldObjectContextMenu.createMenu
    function ISWorldObjectContextMenu.createMenu(player,objects,x,y,test)
        local context=previous(player,objects,x,y,test)
        if context then return context end
        if not I.fillContext(player,nil,objects) then return context end
        if test then
            if ISWorldObjectContextMenu.setTest then ISWorldObjectContextMenu.setTest() end
            return true
        end
        context=ISContextMenu.get(player,x,y)
        I.fillContext(player,context,objects)
        return context
    end
end
