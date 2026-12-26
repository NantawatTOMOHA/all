-- Grid LOS is height-blind within a floor. Override known low fences and open metalwork.
CamRecorderMotionOcclusion={}
local O=CamRecorderMotionOcclusion
local function clear(value) local s=tostring(value);return s=="Clear" or s=="ClearThroughWindow" end
local function openMetal(p,side)
    local trans=p:has(IsoFlagType["Wall"..side.."Trans"]) or p:has("WallNWTrans") or p:has(IsoFlagType["transparent"..side])
    if not trans then return false end
    local material=p:get("Material")
    return material=="MetalBars" or material=="MetalWire"
end
local function passable(p,side,z,rayHeight)
    if p:has(IsoFlagType["DoorWall"..side]) or p:has(IsoFlagType["Window"..side]) or p:has(IsoFlagType["door"..side]) then return false end
    if openMetal(p,side) then return true end
    return p:has(IsoFlagType["Hoppable"..side]) and not p:has(IsoFlagType["TallHoppable"..side]) and rayHeight>z+.55
end
-- Confirmed map pieces: open construction rails and the decorative frame above them.
-- Keep this narrow: DoorWall alone does not mean a doorway is visually open.
local openNorth={construction_01_46=true,construction_01_47=true,industry_railroad_05_30=true,industry_railroad_05_31=true}
local function lowEdge(cell,ax,ay,bx,by,z,rayHeight)
    local north=ay~=by
    local owner=cell:getGridSquare(north and ax or math.max(ax,bx),north and math.max(ay,by) or ay,z)
    if not owner then return false end
    local p=owner:getProperties();local side=north and "N" or "W"
    -- Decide per object: aggregate DoorWall/Material may belong to a decorative frame.
    local objects=owner:getObjects()
    local barriers=0
    for i=0,objects:size()-1 do
        local object=objects:get(i)
        if (instanceof(object,"IsoDoor") or instanceof(object,"IsoThumpable") and object:isDoor())
            and object:getNorth()==north and not object:IsOpen() then return false end
        local sprite=object:getSprite();local op=sprite and sprite:getProperties()
        if op and (op:has(IsoFlagType["Wall"..side]) or op:has(IsoFlagType.WallNW)
            or op:has(IsoFlagType["Wall"..side.."Trans"]) or op:has("WallNWTrans")
            or op:has(IsoFlagType["DoorWall"..side]) or op:has(IsoFlagType["Window"..side])
            or op:has(IsoFlagType["collide"..side]) or op:has(IsoFlagType["door"..side])) then
            barriers=barriers+1
            local knownOpen=north and openNorth[sprite:getName()]
            if not knownOpen and not passable(op,side,z,rayHeight) then return false end
        end
    end
    if barriers==0 and not passable(p,side,z,rayHeight) then return false end
    local a,b=cell:getGridSquare(ax,ay,z),cell:getGridSquare(bx,by,z)
    if not a or not b or a:getProperties():has(IsoFlagType.solid) or b:getProperties():has(IsoFlagType.solid) then return false end
    return true
end
function O.describeEdge(cell,ax,ay,bx,by,z)
    local result={"edge="..ax..","..ay.."->"..bx..","..by..","..z}
    for _,xy in ipairs({{ax,ay},{bx,by}}) do
        local q=cell:getGridSquare(xy[1],xy[2],z)
        if q then
            result[#result+1]="tile="..xy[1]..","..xy[2].." solid="..tostring(q:getProperties():has(IsoFlagType.solid))
            local objects=q:getObjects()
            for i=0,math.min(objects:size()-1,11) do
                local sprite=objects:get(i):getSprite();local p=sprite and sprite:getProperties()
                if p then
                    local flags={};local list=p:getFlagsList()
                    for j=0,list:size()-1 do flags[#flags+1]=tostring(list:get(j)) end
                    result[#result+1]=tostring(sprite:getName()).."["..table.concat(flags,",")..";Material="..tostring(p:get("Material"))..";Type="..tostring(p:get("MaterialType")).."]"
                end
            end
        else result[#result+1]="unloaded" end
    end
    return table.concat(result," | ")
end
function O.visible(cell,x,y,height,tx,ty,targetHeight,floor,report)
    local ax,ay,bx,by=math.floor(x),math.floor(y),math.floor(tx),math.floor(ty)
    if clear(LosUtil.lineClear(cell,ax,ay,floor,bx,by,floor,false)) then return true end
    if ax==bx and ay==by then return false end
    local dx,dy=tx-x,ty-y;local sx=dx>=0 and 1 or -1;local sy=dy>=0 and 1 or -1
    local stepX=dx==0 and math.huge or math.abs(1/dx)
    local stepY=dy==0 and math.huge or math.abs(1/dy)
    local nextX=dx==0 and math.huge or ((sx>0 and ax+1 or ax)-x)/dx
    local nextY=dy==0 and math.huge or ((sy>0 and ay+1 or ay)-y)/dy
    -- At 10 tiles there are at most 22 crossed boundaries, including diagonal corners.
    for i=1,24 do
        if ax==bx and ay==by then return true end
        local crossX=nextX<=nextY;local t=crossX and nextX or nextY
        local nx,ny=ax+(crossX and sx or 0),ay+(crossX and 0 or sy)
        if not cell:getGridSquare(nx,ny,floor) then return false end
        if not clear(LosUtil.lineClear(cell,ax,ay,floor,nx,ny,floor,false))
            and not lowEdge(cell,ax,ay,nx,ny,floor,height+(targetHeight-height)*math.max(0,math.min(1,t))) then
            if report then report(O.describeEdge(cell,ax,ay,nx,ny,floor)) end
            return false
        end
        ax,ay=nx,ny
        if crossX then nextX=nextX+stepX else nextY=nextY+stepY end
    end
    return false
end
