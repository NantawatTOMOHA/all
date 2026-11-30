ProjectALife = ProjectALife or {}
local T={range=64,lead=48,margin=8}
ProjectALife.DrivingTerrainHandoff=T

function T.valid(point,keyed)
    local finite=ProjectALife.DrivingRoute.finite
    if type(point)~="table" then return false end
    for _,axis in ipairs({"x","y","z"}) do
        local value=point[axis]
        if not finite(value) or value~=math.floor(value) or math.abs(value)>1000000 then return false end
    end
    return not keyed or type(point.key)=="string" and #point.key>0 and #point.key<=320
end

function T.active(s)
    return s and s.manual and s.entryComplete and s.phase=="driving" and s.resumeIntent~=false
        and not s.braking and not s.exitRequested and not s.exitAt and not s.detaching and not s.joining
        and (s.route and s.route[s.waypoint or 1]~=nil or s.straightGoal~=nil)
end

function T.near(car,point,range)
    if not car or not T.valid(point) or point.z~=math.floor(car:getZ()) then return false end
    local dx,dy=point.x+0.5-car:getX(),point.y+0.5-car:getY()
    return dx*dx+dy*dy<=(range or T.range)^2
end

function T.capture(s)
    if not T.active(s) then return end
    local n=s.navigation
    if not n then return end
    local hit=n.obstacle
    if hit and hit.reason~="unloaded road" then return end
    local extension=n.terrainExtension
    local tile=hit or extension and extension.basePath==n.path and extension.unloadedTile
        or s.terrainWaiting and n.unloadedTile
    if not tile or not ProjectALife.DrivingRoute.finite(tile.x) or not ProjectALife.DrivingRoute.finite(tile.y) then return end
    local point={x=math.floor(tile.x),y=math.floor(tile.y),z=math.floor(s.vehicle:getZ())}
    if T.near(s.vehicle,point,T.lead) and not getCell():getGridSquare(point.x,point.y,point.z) then return point end
end

function T.challenge(s,binding,point)
    if not T.active(s) or not T.near(s.vehicle,point) then return end
    return {x=point.x,y=point.y,z=point.z,
        key=s.token..":"..(s.trip or 0)..":"..binding.revision..":"..point.x..":"..point.y..":"..point.z}
end

function T.current(s,binding)
    local point=s and s.terrainProbe
    local expected=point and T.challenge(s,binding,point)
    if expected and point.key==expected.key then return point end
end

function T.pending(record,binding)
    if not record or not record.terrainHandoff or not record.resume or not binding
            or record.revision~=nil and record.revision~=binding.revision then return end
    local point=record.terrainProbe or T.current(record.session,binding)
    if T.valid(point,true) and T.near(record.session.vehicle,point) then return point end
end

function T.covered(car,point)
    if not T.valid(point,true) or not T.near(car,point) then return false end
    local cell=getCell()
    if not cell:getGridSquare(point.x,point.y,point.z) then return false end
    local x,y=car:getX(),car:getY()
    local dx,dy=point.x+0.5-x,point.y+0.5-y
    local distance=math.sqrt(dx*dx+dy*dy)
    if distance<0.01 then dx,dy=1,0 else dx,dy=dx/distance,dy/distance end
    local steps=math.ceil((distance+T.margin)/4)
    for i=0,steps do
        local along=(distance+T.margin)*i/steps
        for side=-1,1 do
            local sx=math.floor(x+dx*along-dy*side*3)
            local sy=math.floor(y+dy*along+dx*side*3)
            if not cell:getGridSquare(sx,sy,point.z) then return false end
        end
    end
    return true
end

function T.matches(presence,point)
    return presence and T.valid(point,true) and presence.terrainKey==point.key and presence.terrainLoaded==true
end

return T
