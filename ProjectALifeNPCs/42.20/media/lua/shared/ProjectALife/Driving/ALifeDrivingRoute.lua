local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
ProjectALife = ProjectALife or {}
local T=require "ProjectALife/Driving/ALifeDrivingTuning"
require "ProjectALife/Driving/ALifeCarsObstacle"

local Route = { maxPoints = 20, maxGeneratedPoints = 60, maxSpeed = 90, peopleRange = 48, zombiePassUntil = 0, carPass = {} }

function Route.passing(v, now)
    if Route.zombiePassUntil >= now then return true end
    local untilMs = Route.carPass[v:getId()]
    return untilMs ~= nil and untilMs >= now
end
ProjectALife.DrivingRoute = Route

function Route.wrap(angle)
    local circle=2*math.pi
    return angle-circle*math.floor((angle+math.pi)/circle)
end

function Route.finite(n)
    return type(n) == "number" and n == n and math.abs(n) < 100000
end

function Route.copy(points, generated)
    local limit = generated == true and Route.maxGeneratedPoints or Route.maxPoints
    if type(points) ~= "table" or #points < 1 or #points > limit then return nil, "Add 1 to " .. limit .. " waypoints." end
    local out = {}
    for i, p in ipairs(points) do
        if type(p) ~= "table" or not Route.finite(p.x) or not Route.finite(p.y) then return nil, "Invalid waypoint coordinates." end
        if p.kind~=nil and p.kind~="drive" and p.kind~="dismount" then return nil,"Invalid waypoint type." end
        out[i] = Route.point(p)
    end
    return out
end

function Route.point(p)
    return {x=p.x,y=p.y,kind=p.kind=="dismount" and "dismount" or nil}
end

function Route.transfer(points)
    if type(points)=="table" and #points==0 then return {} end
    local route,reason=Route.copy(points,true)
    if not route then return nil,"route ("..(type(points)=="table" and #points or "invalid").." waypoints): "..reason end
    return route
end

function Route.length(points, x, y)
    local length = 0
    for _, p in ipairs(points) do
        local d = math.sqrt((p.x - x)^2 + (p.y - y)^2)
        if d < 1 then return nil, "Space waypoints at least one tile apart." end
        length, x, y = length + d, p.x, p.y
    end
    return length
end

function Route.timeBudget(length,speedKmh)
    return 15000+math.max(300,length)*math.max(2000,7200/speedKmh)
end

function Route.consume(s)
    if not s.route or #s.route==0 then return end
    local point=table.remove(s.route,1)
    s.completed=(s.completed or 0)+1
    s.waypoint=1
    return point
end

function Route.progress(s,completed)
    if not Route.finite(completed) or completed~=math.floor(completed) or completed<0
            or completed>(s.completed or 0)+#s.route then return false end
    while (s.completed or 0)<completed do Route.consume(s) end
    return true
end

function Route.append(s,points)
    if not s.route or s.phase~="driving" or s.braking or s.exitAt then return nil,"The car must still be driving to extend its route." end
    local additions,err=Route.copy(points)
    if not additions then return nil,err end
    if #s.route+#additions>Route.maxPoints then return nil,"Maximum 20 pending waypoints." end
    local x,y=s.vehicle:getX(),s.vehicle:getY()
    local tail=s.route[#s.route]
    if tail then x,y=tail.x,tail.y end
    local extra=0
    for _,p in ipairs(additions) do
        local d=math.sqrt((p.x-x)^2+(p.y-y)^2)
        if d<1 then return nil,"Space waypoints at least one tile apart." end
        extra=extra+d x,y=p.x,p.y
    end
    return additions,extra
end

function Route.extend(s,points,extra)
    for _,p in ipairs(points) do s.route[#s.route+1]=Route.point(p) end
    s.routeLength=(s.routeLength or 0)+extra
    s.timeout=s.timeout+extra*math.max(2000,2000/(s.speedKmh/3.6))
end

function Route.dimensions(v,padding)
    local ext = v:getScript():getExtents()
    padding=padding or 0.15
    return math.max(0.6, ext:x()/2) + padding, math.max(1, ext:z()/2) + padding
end

Route.perf={census=true,alloc=true,store=true,zombies=true,lean=true}
Route.world,Route.sceneStamp,Route.sceneRuns=nil,nil,0
Route.storeMs=1000
Route.store={z=nil,at=0,squares=nil,edges=nil}
Route.storeStats={resets=0,reused=0,serial=0}

function Route.refreshSwitches()
    local lab=ProjectALife.Experiments
    Route.perf.census=lab==nil or type(lab.enabled)~="function" or lab.enabled("perf_drive_census")
    Route.perf.alloc=lab==nil or type(lab.enabled)~="function" or lab.enabled("perf3_route_alloc")
    Route.perf.store=lab==nil or type(lab.enabled)~="function" or lab.enabled("perfg_route_squares")
    Route.perf.zombies=lab==nil or type(lab.enabled)~="function" or lab.enabled("perfg_route_zombie_scan")
    Route.perf.lean=lab==nil or type(lab.enabled)~="function" or lab.enabled("drive_reads_reuse")
end

function Route.shareTiles(scene)
    if Route.perf.store~=true or type(getTimestampMs)~="function" then return false end
    local now=getTimestampMs()
    local store=Route.store
    if store.squares==nil or store.z~=scene.z or now<store.at or now-store.at>=Route.storeMs then
        store.squares,store.edges,store.z,store.at={},{},scene.z,now
        Route.storeStats.resets=Route.storeStats.resets+1
    else
        Route.storeStats.reused=Route.storeStats.reused+1
    end
    Route.storeStats.serial=Route.storeStats.serial+1
    scene.squares,scene.edges,scene.shared,scene.serial=store.squares,store.edges,true,Route.storeStats.serial
    return true
end

function Route.sharedWorld()
    local handlers=ProjectALife.Handlers
    local stamp=handlers~=nil and handlers.frameMs or nil
    if stamp==nil then return nil end
    local world=Route.world
    if world~=nil and world.stamp==stamp and world.cell==getCell() then return world end
    if Route.sceneStamp~=stamp then
        Route.sceneStamp,Route.sceneRuns=stamp,Route.sceneRuns+1
        if Route.sceneRuns%128==1 then Route.refreshSwitches() end
        return nil
    end
    if Route.perf.census~=true then return nil end
    return Route.buildWorld(stamp)
end

function Route.buildWorld(stamp)
    local cell=getCell()
    local world=Route.world
    if world==nil then world={vehicles={},zombies={},vehicleCount=0,zombieCount=0} Route.world=world end
    world.stamp,world.cell=stamp,cell
    local vehicles,count=world.vehicles,0
    local it=cell:getVehicles():iterator()
    while it:hasNext() do
        local other=it:next()
        count=count+1
        local row=vehicles[count]
        if row==nil then row={} vehicles[count]=row end
        local ext=other:getScript():getExtents()
        row.obj,row.extX,row.extZ=other,ext:x(),ext:z()
        local speed=ProjectALife.DrivingProbe.read(other,"getCurrentSpeedKmHour")
        row.moving=speed==nil or math.abs(speed)>0.5
        row.x,row.y,row.z=other:getX(),other:getY(),other:getZ()
        row.vehicleOf=other.getVehicle and Seats.vehicle(other) or nil
        row.heading=nil
        if other.getForwardVector then
            local f=other:getForwardVector(Vector3f.new())
            row.heading=math.atan2(f:z(),f:x())
        end
    end
    for index=#vehicles,count+1,-1 do vehicles[index]=nil end
    world.vehicleCount=count
    local zombies=cell:getZombieList()
    local total=zombies:size()
    local rows=world.zombies
    for index=0,total-1 do
        local actor=zombies:get(index)
        local row=rows[index+1]
        if row==nil then row={} rows[index+1]=row end
        row.obj,row.x,row.y,row.classified=actor,actor:getX(),actor:getY(),false
    end
    for index=#rows,total+1,-1 do rows[index]=nil end
    world.zombieCount=total
    return world
end

function Route.classify(row)
    local actor=row.obj
    local data=nil
    if type(actor.hasModData)~="function" or actor:hasModData()==true then data=actor:getModData() end
    row.owned=data~=nil and (data.ProjectALifeOwned or data.ProjectALifeActor or data.ProjectALifeUID) and true or false
    row.dead=not row.owned and actor:isDead()==true
    row.z=actor:getZ()
    row.vehicleOf=actor.getVehicle and Seats.vehicle(actor) or nil
    row.classified=true
end

function Route.fillFromWorld(scene,v,world)
    local bodies,padding=scene.bodies,scene.bodyPadding
    local vz,vx,vy=v:getZ(),v:getX(),v:getY()
    for index=1,world.vehicleCount do
        local row=world.vehicles[index]
        if row.obj~=v and not (math.abs(row.z-vz)>0.5) and row.vehicleOf~=v
                and not (ProjectALife.CarAttack and ProjectALife.CarAttack.ignores(v,row.obj)) then
            local w,l=math.max(0.6,row.extX/2)+padding,math.max(1,row.extZ/2)+padding
            local radius=math.sqrt(w*w+l*l)
            local b={x=row.x,y=row.y,radius=radius,label="vehicle",moving=row.moving}
            if row.heading~=nil then b.heading,b.w,b.l=row.heading,w,l end
            b.boundRadius=b.heading and radius or radius*1.4142135623730951
            bodies[#bodies+1]=b
        end
    end
    local range=Route.peopleRange*Route.peopleRange
    local now=getTimestampMs()
    for index=1,world.zombieCount do
        local row=world.zombies[index]
        local dx,dy=row.x-vx,row.y-vy
        if dx*dx+dy*dy<=range then
            if not row.classified then Route.classify(row) end
            local label=nil
            if row.owned then label="A-Life NPC" end
            if label~=nil and not (math.abs(row.z-vz)>0.5) and row.vehicleOf~=v then
                bodies[#bodies+1]={x=row.x,y=row.y,radius=0.5,label=label,moving=true,boundRadius=0.5*1.4142135623730951}
            end
        end
    end
end

function Route.scene(v,tuning,share)
    local scene={squares={},edges={},bodies={},z=math.floor(v:getZ()),padding=0,tuning=tuning}
    if share==true then Route.shareTiles(scene) end
    scene.bodyPadding=T.value(scene,"bodyPadding")
    scene.vehicle=v
    scene.halfWidth,scene.halfLength=Route.dimensions(v,scene.bodyPadding)
    local function body(obj,radius,label,dynamic)
        if ProjectALife.CarAttack and ProjectALife.CarAttack.ignores(v,obj) then return end
        if obj==v or math.abs(obj:getZ()-v:getZ())>0.5 or (obj.getVehicle and Seats.vehicle(obj)==v) then return end
        local b={x=obj:getX(),y=obj:getY(),radius=radius,label=label,moving=dynamic}
        if label=="vehicle" and obj.getForwardVector then
            local f=obj:getForwardVector(Vector3f.new())
            b.heading=math.atan2(f:z(),f:x())
            b.w,b.l=Route.dimensions(obj,scene.bodyPadding)
        end
        b.boundRadius=b.heading and radius or radius*1.4142135623730951
        scene.bodies[#scene.bodies+1]=b
    end
    local world=Route.sharedWorld()
    if world~=nil then
        Route.fillFromWorld(scene,v,world)
    else
        local cell=getCell()
        local it=cell:getVehicles():iterator()
        while it:hasNext() do
            local other=it:next()
            if other~=v then
                local w,l=Route.dimensions(other,scene.bodyPadding)
                local speed=ProjectALife.DrivingProbe.read(other,"getCurrentSpeedKmHour")
                body(other,math.sqrt(w*w+l*l),"vehicle",speed==nil or math.abs(speed)>0.5)
            end
        end
        local zombies=cell:getZombieList()
        if Route.perf.zombies==true then
            local vx,vy,range=v:getX(),v:getY(),Route.peopleRange*Route.peopleRange
            for i=0,zombies:size()-1 do
                local actor=zombies:get(i)
                local dx=actor:getX()-vx
                if dx*dx<=range then
                    local dy=actor:getY()-vy
                    if dx*dx+dy*dy<=range then
                        local data=actor:getModData()
                        if data and (data.ProjectALifeOwned or data.ProjectALifeActor or data.ProjectALifeUID) then
                            body(actor,0.5,"A-Life NPC",true)
                        end
                    end
                end
            end
        else
            for i=0,zombies:size()-1 do
                local actor=zombies:get(i)
                local dx,dy=actor:getX()-v:getX(),actor:getY()-v:getY()
                if dx*dx+dy*dy<=Route.peopleRange*Route.peopleRange then
                    local data=actor:getModData()
                    if data and (data.ProjectALifeOwned or data.ProjectALifeActor or data.ProjectALifeUID) then
                        body(actor,0.5,"A-Life NPC",true)
                    end
                end
            end
        end
    end
    local players=getOnlinePlayers()
    for i=0,players:size()-1 do body(players:get(i),0.5,"player",true) end
    if not isClient() and not isServer() then
        local p=getSpecificPlayer(0)
        if p then body(p,0.5,"player",true) end
    end
    return scene
end

-- A planner scene keeps its own tile table for the whole search (so a square that was unloaded stays unloaded for
-- that search), but a loaded square another scan read in the last second is taken from the shared tile store instead of
-- asking the engine again, and the loaded squares the planner reads go into the store for the other scans.
function Route.lendTiles(scene)
    if Route.perf.store~=true or scene.shared==true then return false end
    scene.lend=Route.store
    return true
end

function Route.lent(scene,x,y)
    local store=scene.lend
    local handlers=ProjectALife.Handlers
    local now=handlers~=nil and handlers.frameMs or nil
    if now==nil or store.squares==nil or store.z~=scene.z or now<store.at or now-store.at>=Route.storeMs then return nil end
    local column=store.squares[x]
    local value=column and column[y]
    if value~=nil and value.sq~=nil then return value end
    return nil
end

function Route.lendBack(scene,x,y,value)
    local store=scene.lend
    if store.squares==nil or store.z~=scene.z then return end
    local column=store.squares[x]
    if not column then column={} store.squares[x]=column end
    if column[y]==nil then column[y]=value end
end

function Route.lentEdge(scene,a,b)
    local store=scene.lend
    local handlers=ProjectALife.Handlers
    local now=handlers~=nil and handlers.frameMs or nil
    if now==nil or store.edges==nil or store.z~=scene.z or now<store.at or now-store.at>=Route.storeMs then return nil end
    local row=store.edges[a]
    if row==nil then return nil end
    return row[b]
end

function Route.lendEdge(scene,a,b,blocked)
    local store=scene.lend
    if store.edges==nil or store.z~=scene.z then return end
    local row=store.edges[a]
    if row==nil then row={} store.edges[a]=row end
    local back=store.edges[b]
    if back==nil then back={} store.edges[b]=back end
    if row[b]==nil then row[b]=blocked end
    if back[a]==nil then back[a]=blocked end
end

function Route.square(scene,x,y)
    x,y=math.floor(x),math.floor(y)
    local column=scene.squares[x]
    if not column then column={} scene.squares[x]=column end
    local value=column[y]
    if value and value.sq==nil and scene.shared==true and value.seen~=scene.serial then value=nil end
    if not value and scene.lend~=nil then
        value=Route.lent(scene,x,y)
        if value then
            column[y]=value
            return value
        end
    end
    if not value then
        local sq=getCell():getGridSquare(x,y,scene.z)
        value={sq=sq,key=x..":"..y}
        value.reason=not sq and "unloaded road" or
            (sq:isSolid() or sq:isSolidTrans() or sq:HasTree()) and "solid obstacle" or nil
        if sq and not value.reason and type(sq.getObjects)=="function" then
            local objects=sq:getObjects()
            for i=0,objects:size()-1 do
                local object=objects:get(i)
                local props=object:getProperties()
                if props and (props:has("StopCar") or props:has("HitByCar") or props:has("CarSlowFactor")) then
                    value.roadside={x=x+0.5,y=y+0.5}
                    break
                end
            end
        end
        if value.sq and not value.reason and ProjectALife.CarsObstacle then ProjectALife.CarsObstacle.mark(value) end
        if scene.shared==true then value.seen=scene.serial end
        column[y]=value
        if scene.lend~=nil and value.sq~=nil then Route.lendBack(scene,x,y,value) end
    end
    return value
end

Route.baseSquare=Route.square

function Route.edge(scene,a,b)
    if not a or not b or not a.sq or not b.sq or a==b then return false end
    local edges=scene.edges[a]
    if not edges then edges={} scene.edges[a]=edges end
    if edges[b]==nil then
        local known=nil
        if scene.lend~=nil then known=Route.lentEdge(scene,a,b) end
        if known~=nil then edges[b]=known
        else
            edges[b]=a.sq:isBlockedTo(b.sq) or b.sq:isBlockedTo(a.sq)
            if scene.lend~=nil then Route.lendEdge(scene,a,b,edges[b]) end
        end
        local reverse=scene.edges[b]
        if not reverse then reverse={} scene.edges[b]=reverse end
        reverse[a]=edges[b]
    end
    return edges[b]
end

function Route.openTile(scene,x,y)
    local tile=Route.square(scene,x,y)
    if tile.open~=nil then return tile.open end
    if tile.reason or tile.roadside then tile.open=false return false end
    for dx=-1,1 do
        for dy=-1,1 do
            if (dx~=0 or dy~=0) and Route.edge(scene,tile,Route.square(scene,x+dx,y+dy)) then
                tile.open=false
                return false
            end
        end
    end
    tile.open=true
    return true
end

function Route.openFootprint(scene,cx,cy,fx,fy,halfWidth,halfLength)
    local bx=math.abs(fx)*halfLength+math.abs(fy)*halfWidth+0.000001
    local by=math.abs(fy)*halfLength+math.abs(fx)*halfWidth+0.000001
    local x0,x1=math.floor(cx-bx),math.floor(cx+bx)
    local y0,y1=math.floor(cy-by),math.floor(cy+by)
    local area=scene.openArea
    if area and x0>=area.x0 and x1<=area.x1 and y0>=area.y0 and y1<=area.y1 then return true end
    -- a tile box this scene already found open stays open (open tiles are loaded and keep their answer)
    local key=Route.perf.lean==true and Route.boxKey(x0,x1,y0,y1) or nil
    local known=key~=nil and scene.openBoxes
    if known and known[key] then return true end
    for x=x0,x1 do
        local column=scene.squares[x]
        for y=y0,y1 do
            local tile=column and column[y]
            if not (tile and tile.open) and not Route.openTile(scene,x,y) then return false end
        end
    end
    scene.openArea={x0=x0,x1=x1,y0=y0,y1=y1}
    if key~=nil then
        if not known then known={} scene.openBoxes=known end
        known[key]=true
    end
    return true
end

-- one number per small tile box (corners within +-65536 tiles, sides under 64 tiles)
function Route.boxKey(x0,x1,y0,y1)
    if x1-x0>=64 or y1-y0>=64 then return nil end
    return (((x0+65536)*131072+(y0+65536))*64+(x1-x0))*64+(y1-y0)
end

local function sweepInterval(first,last,offset,rate,radius)
    if math.abs(rate)<0.000001 then
        if math.abs(offset)>radius then return end
        return first,last
    end
    local a,b=(offset-radius)/rate,(offset+radius)/rate
    if a>b then a,b=b,a end
    first,last=math.max(first,a),math.min(last,b)
    if first<=last then return first,last end
end

function Route.departure(scene,v,heading,direction)
    local w,l=Route.dimensions(v,scene.bodyPadding)
    scene.departure={x=v:getX(),y=v:getY(),fx=math.cos(heading),fy=math.sin(heading),w=w,l=l,dir=direction}
    return scene
end

function Route.separating(scene,obj,cx,cy,heading,reach)
    local start=scene.departure
    if not start or not obj.heading or obj.moving or scene.padding>0 then return false end
    local ox,oy=math.cos(obj.heading),math.sin(obj.heading)
    local dx,dy=obj.x-start.x,obj.y-start.y
    local depth,nx,ny,initial=math.huge
    local lean=Route.perf.alloc==true
    local legacy=nil
    if not lean then legacy={{start.fx,start.fy},{-start.fy,start.fx},{ox,oy},{-oy,ox}} end
    for index=1,4 do
        local ax,ay
        if lean then
            if index==1 then ax,ay=start.fx,start.fy
            elseif index==2 then ax,ay=-start.fy,start.fx
            elseif index==3 then ax,ay=ox,oy
            else ax,ay=-oy,ox end
        else
            ax,ay=legacy[index][1],legacy[index][2]
        end
        local offset=dx*ax+dy*ay
        local a=start.l*math.abs(start.fx*ax+start.fy*ay)+start.w*math.abs(-start.fy*ax+start.fx*ay)
        local b=obj.l*math.abs(ox*ax+oy*ay)+obj.w*math.abs(-oy*ax+ox*ay)
        local overlap=a+b-math.abs(offset)
        if overlap<depth then
            local sign=offset<0 and -1 or 1
            depth,nx,ny,initial=overlap,ax*sign,ay*sign,b
        end
    end
    if depth< -0.001 or depth>0.35 or (start.fx*nx+start.fy*ny)*start.dir>=-0.1 then return false end
    local fx,fy=math.cos(heading),math.sin(heading)
    if reach>0 and fx*nx+fy*ny>=-0.1 then return false end
    local radius=start.l*math.abs(fx*nx+fy*ny)+start.w*math.abs(-fy*nx+fx*ny)
    local overlap=radius+initial-((obj.x-cx)*nx+(obj.y-cy)*ny)
    return overlap<=depth+0.01
end

function Route.propSeparating(scene,prop,cx,cy,heading,reach)
    local start=scene.departure
    if not start or scene.padding>0 then return false end
    local dx,dy=prop.x-start.x,prop.y-start.y
    local along,across=dx*start.fx+dy*start.fy,-dx*start.fy+dy*start.fx
    local depth,nx,ny=start.l+0.3-math.abs(along),start.fx,start.fy
    if along<0 then nx,ny=-nx,-ny end
    local side=start.w+0.3-math.abs(across)
    if side<depth then
        depth,nx,ny=side,-start.fy,start.fx
        if across<0 then nx,ny=-nx,-ny end
    end
    if depth< -0.001 or depth>0.35 or (start.fx*nx+start.fy*ny)*start.dir>=-0.1 then return false end
    local fx,fy=math.cos(heading),math.sin(heading)
    if reach>0 and fx*nx+fy*ny>=-0.1 then return false end
    local radius=start.l*math.abs(fx*nx+fy*ny)+start.w*math.abs(-fy*nx+fx*ny)+0.3
    return radius-((prop.x-cx)*nx+(prop.y-cy)*ny)<=depth+0.01
end

Route.scratch={state={},rows={},props={},rowsUsed=0,dirty=true}
Route.noBodies={}
Route.bodyCell=8

-- Which 8-tile cells any body of the scene can reach (its x/y +- bound, the same box the scan tests), built once per
-- scene and again if bodies were added. A scan box that touches none of those cells cannot hit any body, so the body
-- loop is skipped; otherwise the full loop runs in the usual order.
function Route.bodiesNear(scene,minX,maxX,minY,maxY)
    local bodies=scene.bodies
    local grid=scene.bodyGrid
    if grid==nil or scene.bodyGridCount~=#bodies or scene.bodyGridOf~=bodies then
        grid={}
        local size=Route.bodyCell
        for _,obj in ipairs(bodies) do
            local bound=obj.boundRadius or (obj.heading and obj.radius or obj.radius*1.4142135623730951)
            for gx=math.floor((obj.x-bound)/size),math.floor((obj.x+bound)/size) do
                local column=grid[gx]
                if column==nil then column={} grid[gx]=column end
                for gy=math.floor((obj.y-bound)/size),math.floor((obj.y+bound)/size) do column[gy]=true end
            end
        end
        scene.bodyGrid,scene.bodyGridCount,scene.bodyGridOf=grid,#bodies,bodies
    end
    if #bodies==0 then return false end
    local size=Route.bodyCell
    local y0,y1=math.floor(minY/size),math.floor(maxY/size)
    for gx=math.floor(minX/size),math.floor(maxX/size) do
        local column=grid[gx]
        if column~=nil then
            for gy=y0,y1 do if column[gy] then return true end end
        end
    end
    return false
end

function Route.hitAt(state,scene,distance,why,x,y,dynamic)
    local forward=scene.clearanceForward
    if forward and not dynamic and (x-forward.x)*forward.fx+(y-forward.y)*forward.fy < -0.25 then return end
    distance = math.max(0, distance)
    if distance <= state.nearest then state.nearest, state.reason, state.hitX, state.hitY, state.moving = distance, why, x, y, dynamic == true end
end

function Route.clearScratch()
    local scratch=Route.scratch
    scratch.dirty=false
    local rows,used=scratch.rows,scratch.rowsUsed
    for i=1,used do rows[i]=nil end
    scratch.rowsUsed=0
    local props=scratch.props
    for key in pairs(props) do props[key]=nil end
    local state=scratch.state
    state.reason,state.hitX,state.hitY=nil,nil,nil
end

function Route.scan(v, heading, speed, origin, reachLimit, scene)
    if Route.perf.alloc~=true then return Route.scanLegacy(v, heading, speed, origin, reachLimit, scene) end
    scene=scene or Route.scene(v)
    local halfWidth,halfLength=scene.halfWidth,scene.halfLength
    if scene.vehicle~=v or not halfWidth or not halfLength then halfWidth,halfLength=Route.dimensions(v,scene.bodyPadding) end
    halfWidth,halfLength=halfWidth+scene.padding,halfLength+scene.padding
    local reach = reachLimit or math.max(10, speed*0.8 + speed*speed/2 + 5)
    local cx,cy=origin and origin.x or v:getX(),origin and origin.y or v:getY()
    local fx, fy = math.cos(heading), math.sin(heading)
    local state=Route.scratch.state
    local lean=Route.perf.lean==true and Route.square==Route.baseSquare
    if lean and reach==0 and not scene.rearOnly and Route.openFootprint(scene,cx,cy,fx,fy,halfWidth,halfLength) then
        -- a pose check whose footprint is open and whose box no body can reach finds nothing; anything else takes the
        -- full scan below (which finds the footprint open again from its cache)
        local boundX=math.abs(fx)*halfLength+math.abs(fy)*halfWidth+0.000001
        local boundY=math.abs(fy)*halfLength+math.abs(fx)*halfWidth+0.000001
        local minX,maxX=cx+math.min(0,fx*reach)-boundX,cx+math.max(0,fx*reach)+boundX
        local minY,maxY=cy+math.min(0,fy*reach)-boundY,cy+math.max(0,fy*reach)+boundY
        if not Route.bodiesNear(scene,minX,maxX,minY,maxY) then return nil end
    end
    if lean and Route.scratch.dirty==false then state.reason,state.hitX,state.hitY=nil,nil,nil
    else Route.clearScratch() end
    state.nearest, state.moving = reach, false
    local hitAt=Route.hitAt
    if reach~=0 or scene.rearOnly or not Route.openFootprint(scene,cx,cy,fx,fy,halfWidth,halfLength) then
        local scratch=Route.scratch
        scratch.dirty=true
        local rows,checkedProps = scratch.rows,scratch.props
        local squares,shared,serial=scene.squares,scene.shared==true,scene.serial
        local span=scene.rearOnly and reach or halfLength*2+reach
        local start=scene.rearOnly and halfLength or -halfLength
        local longitudinal,lateral=math.ceil(span/0.5),math.ceil(halfWidth*2/0.4)
        for row=0,longitudinal do
            local d=start+(longitudinal>0 and span*row/longitudinal or 0)
            local rowX,rowY=cx+fx*d,cy+fy*d
            local previous = nil
            local index = 0
            for column=0,lateral do
                local side=-halfWidth+halfWidth*2*column/lateral
                index = index + 1
                local x, y = rowX-fy*side,rowY+fx*side
                local sq
                if lean then
                    -- a tile this scene already holds, read in place; anything else goes through Route.square
                    local tiles=squares[math.floor(x)]
                    sq=tiles and tiles[math.floor(y)]
                    if sq==nil or (sq.sq==nil and shared and sq.seen~=serial) then sq=Route.square(scene,x,y) end
                else sq = Route.square(scene,x,y) end
                if sq.roadside and not checkedProps[sq.key] then
                    checkedProps[sq.key]=true
                    local prop=sq.roadside
                    local dx,dy=prop.x-cx,prop.y-cy
                    local along,across=dx*fx+dy*fy,-dx*fy+dy*fx
                    if math.abs(across)<=halfWidth+0.3 and along+0.3>=(scene.rearOnly and halfLength or -halfLength)
                            and along-0.3<=halfLength+reach and not Route.propSeparating(scene,prop,cx,cy,heading,reach) then
                        hitAt(state,scene,along-0.3-halfLength,"roadside object",prop.x,prop.y)
                    end
                end
                if sq.reason then hitAt(state,scene,d-halfLength,sq.reason,x,y)
                elseif lean then
                    -- Route.edge answers false without any work for a missing, unloaded or identical neighbour
                    local above=rows[index]
                    if sq.sq~=nil and ((previous~=nil and previous~=sq and previous.sq~=nil and Route.edge(scene,previous,sq))
                            or (above~=nil and above~=sq and above.sq~=nil and Route.edge(scene,above,sq))) then
                        hitAt(state,scene,d-halfLength, "wall or fence", x, y)
                    end
                elseif Route.edge(scene,previous,sq) or Route.edge(scene,rows[index],sq) then
                    hitAt(state,scene,d-halfLength, "wall or fence", x, y)
                end
                previous, rows[index] = sq, sq
                if index>scratch.rowsUsed then scratch.rowsUsed=index end
            end
        end
    end
    local boundX=math.abs(fx)*halfLength+math.abs(fy)*halfWidth+0.000001
    local boundY=math.abs(fy)*halfLength+math.abs(fx)*halfWidth+0.000001
    local minX,maxX=cx+math.min(0,fx*reach)-boundX,cx+math.max(0,fx*reach)+boundX
    local minY,maxY=cy+math.min(0,fy*reach)-boundY,cy+math.max(0,fy*reach)+boundY
    local bodyLength=scene.rearOnly and 0 or halfLength
    local bodies=scene.bodies
    if lean and not Route.bodiesNear(scene,minX,maxX,minY,maxY) then bodies=Route.noBodies end
    for _,obj in ipairs(bodies) do
        local bound=obj.boundRadius or (obj.heading and obj.radius or obj.radius*1.4142135623730951)
        if obj.x+bound>=minX and obj.x-bound<=maxX and obj.y+bound>=minY and obj.y-bound<=maxY then
            local dx, dy = obj.x-cx, obj.y-cy
            local along, across = dx*fx+dy*fy, -dx*fy+dy*fx
            if scene.rearOnly then along=along-halfLength end
            local radius,acrossRadius=obj.radius,obj.radius
            local c,t
            if obj.heading then
                c,t=math.cos(obj.heading-heading),math.sin(obj.heading-heading)
                radius,acrossRadius=obj.l*math.abs(c)+obj.w*math.abs(t),obj.l*math.abs(t)+obj.w*math.abs(c)
            end
            if along+radius>=-bodyLength and along-radius<=bodyLength+reach and math.abs(across)<=halfWidth+acrossRadius then
                local first,last=math.max(0,along-radius-bodyLength),math.min(reach,along+radius+bodyLength)
                if obj.heading then
                    first,last=sweepInterval(first,last,along*c+across*t,c,obj.l+bodyLength*math.abs(c)+halfWidth*math.abs(t))
                    if first then
                        first,last=sweepInterval(first,last,-along*t+across*c,-t,obj.w+bodyLength*math.abs(t)+halfWidth*math.abs(c))
                    end
                end
                if first and not Route.separating(scene,obj,cx,cy,heading,reach) then hitAt(state,scene,first,obj.label,obj.x,obj.y,obj.moving) end
            end
        end
    end
    local result=state.reason and { distance=state.nearest, reason=state.reason, x=state.hitX, y=state.hitY, moving=state.moving } or nil
    if lean and Route.scratch.dirty==false then state.reason,state.hitX,state.hitY=nil,nil,nil
    else Route.clearScratch() end
    return result
end

function Route.scanLegacy(v, heading, speed, origin, reachLimit, scene)
    scene=scene or Route.scene(v)
    local halfWidth,halfLength=scene.halfWidth,scene.halfLength
    if scene.vehicle~=v or not halfWidth or not halfLength then halfWidth,halfLength=Route.dimensions(v,scene.bodyPadding) end
    halfWidth,halfLength=halfWidth+scene.padding,halfLength+scene.padding
    local reach = reachLimit or math.max(10, speed*0.8 + speed*speed/2 + 5)
    local cx,cy=origin and origin.x or v:getX(),origin and origin.y or v:getY()
    local fx, fy = math.cos(heading), math.sin(heading)
    local nearest, reason, hitX, hitY, moving = reach, nil, nil, nil, false
    local function hit(distance, why, x, y, dynamic)
        local forward=scene.clearanceForward
        if forward and not dynamic and (x-forward.x)*forward.fx+(y-forward.y)*forward.fy < -0.25 then return end
        distance = math.max(0, distance)
        if distance <= nearest then nearest, reason, hitX, hitY, moving = distance, why, x, y, dynamic == true end
    end
    if reach~=0 or scene.rearOnly or not Route.openFootprint(scene,cx,cy,fx,fy,halfWidth,halfLength) then
        local rows,checkedProps = {},{}
        local span=scene.rearOnly and reach or halfLength*2+reach
        local start=scene.rearOnly and halfLength or -halfLength
        local longitudinal,lateral=math.ceil(span/0.5),math.ceil(halfWidth*2/0.4)
        for row=0,longitudinal do
            local d=start+(longitudinal>0 and span*row/longitudinal or 0)
            local rowX,rowY=cx+fx*d,cy+fy*d
            local previous = nil
            local index = 0
            for column=0,lateral do
                local side=-halfWidth+halfWidth*2*column/lateral
                index = index + 1
                local x, y = rowX-fy*side,rowY+fx*side
                local sq = Route.square(scene,x,y)
                if sq.roadside and not checkedProps[sq.key] then
                    checkedProps[sq.key]=true
                    local prop=sq.roadside
                    local dx,dy=prop.x-cx,prop.y-cy
                    local along,across=dx*fx+dy*fy,-dx*fy+dy*fx
                    if math.abs(across)<=halfWidth+0.3 and along+0.3>=(scene.rearOnly and halfLength or -halfLength)
                            and along-0.3<=halfLength+reach and not Route.propSeparating(scene,prop,cx,cy,heading,reach) then
                        hit(along-0.3-halfLength,"roadside object",prop.x,prop.y)
                    end
                end
                if sq.reason then hit(d-halfLength,sq.reason,x,y)
                elseif Route.edge(scene,previous,sq) or Route.edge(scene,rows[index],sq) then
                    hit(d-halfLength, "wall or fence", x, y)
                end
                previous, rows[index] = sq, sq
            end
        end
    end
    local boundX=math.abs(fx)*halfLength+math.abs(fy)*halfWidth+0.000001
    local boundY=math.abs(fy)*halfLength+math.abs(fx)*halfWidth+0.000001
    local minX,maxX=cx+math.min(0,fx*reach)-boundX,cx+math.max(0,fx*reach)+boundX
    local minY,maxY=cy+math.min(0,fy*reach)-boundY,cy+math.max(0,fy*reach)+boundY
    local bodyLength=scene.rearOnly and 0 or halfLength
    for _,obj in ipairs(scene.bodies) do
        local bound=obj.boundRadius or (obj.heading and obj.radius or obj.radius*1.4142135623730951)
        if obj.x+bound>=minX and obj.x-bound<=maxX and obj.y+bound>=minY and obj.y-bound<=maxY then
            local dx, dy = obj.x-cx, obj.y-cy
            local along, across = dx*fx+dy*fy, -dx*fy+dy*fx
            if scene.rearOnly then along=along-halfLength end
            local radius,acrossRadius=obj.radius,obj.radius
            local c,t
            if obj.heading then
                c,t=math.cos(obj.heading-heading),math.sin(obj.heading-heading)
                radius,acrossRadius=obj.l*math.abs(c)+obj.w*math.abs(t),obj.l*math.abs(t)+obj.w*math.abs(c)
            end
            if along+radius>=-bodyLength and along-radius<=bodyLength+reach and math.abs(across)<=halfWidth+acrossRadius then
                local first,last=math.max(0,along-radius-bodyLength),math.min(reach,along+radius+bodyLength)
                if obj.heading then
                    first,last=sweepInterval(first,last,along*c+across*t,c,obj.l+bodyLength*math.abs(c)+halfWidth*math.abs(t))
                    if first then
                        first,last=sweepInterval(first,last,-along*t+across*c,-t,obj.w+bodyLength*math.abs(t)+halfWidth*math.abs(c))
                    end
                end
                if first and not Route.separating(scene,obj,cx,cy,heading,reach) then hit(first,obj.label,obj.x,obj.y,obj.moving) end
            end
        end
    end
    return reason and { distance=nearest, reason=reason, x=hitX, y=hitY, moving=moving } or nil
end

function Route.rear(v,heading,speed,reach,scene)
    scene=scene or Route.scene(v)
    local previous=scene.rearOnly
    scene.rearOnly=true
    local hit=Route.scan(v,heading+math.pi,speed,nil,reach,scene)
    scene.rearOnly=previous
    return hit
end

return Route
