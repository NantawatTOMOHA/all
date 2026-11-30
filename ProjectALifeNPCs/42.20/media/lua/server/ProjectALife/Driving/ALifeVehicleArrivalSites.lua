require "ProjectALife/World/ALifeRoads"
require "ProjectALife/Driving/ALifeDrivingRoute"

local Sites={}
ProjectALife.VehicleArrivalSites=Sites
local R=ProjectALife.DrivingRoute

function Sites.context(player)
    local scene={squares={},edges={},bodies={},z=0,players={},reserved={}}
    local cars=getCell():getVehicles():iterator()
    while cars:hasNext() do
        local v=cars:next()
        if math.abs(v:getZ())<0.5 then
            local w,l=R.dimensions(v,0.5)
            scene.bodies[#scene.bodies+1]={x=v:getX(),y=v:getY(),radius=math.sqrt(w*w+l*l)+3.5}
        end
    end
    local players=getOnlinePlayers()
    for i=0,players:size()-1 do
        local p=players:get(i)
        scene.players[#scene.players+1]={x=p:getX(),y=p:getY()}
    end
    if #scene.players==0 and player then scene.players[1]={x=player:getX(),y=player:getY()} end
    return scene
end

-- #405: queued searches give their scene a roadMemo so the 1-3 relaxation passes
-- and the route extension reuse the road answers instead of asking the world again.
-- The memo keeps the exact return value (nil is stored as a marker) because
-- extendPast treats nil and false differently.
local NO_ROAD={}

function Sites.road(scene,x,y)
    local memo=scene.roadMemo
    if memo==nil then return Sites.roadNow(scene,x,y) end
    local column=memo[x]
    if column==nil then column={} memo[x]=column end
    local value=column[y]
    if value==nil then
        value=Sites.roadNow(scene,x,y)
        if value==nil then value=NO_ROAD end
        column[y]=value
    end
    if value==NO_ROAD then return nil end
    return value
end

function Sites.roadNow(scene,x,y)
    local tile=R.square(scene,x,y)
    return tile.sq and not tile.reason and not tile.roadside
        and tile.sq:isOutside() and ProjectALife.Road.isPavedSurface(tile.sq) and Sites.street(x,y)
end

function Sites.street(x,y)
    local lane=ProjectALife.Cars9
    if lane==nil or type(lane.streetSite)~="function" then return true end
    return lane.streetSite(x,y)
end

function Sites.rimClear(x,y)
    local lab=ProjectALife.Experiments
    if lab==nil or type(lab.enabled)~="function" or lab.enabled("cars8_site_rim")~=true then return true end
    local policy=ProjectALife.SpawnPolicy
    if policy==nil or type(policy.clearOfRim)~="function" then return true end
    local now=type(policy.claimNowMs)=="function" and policy.claimNowMs() or nil
    local ok,clear=pcall(policy.clearOfRim,{x=x,y=y,z=0},now)
    return not ok or clear~=false
end

function Sites.space(scene,x,y,spawn)
    for _,body in ipairs(scene.bodies) do
        if (x-body.x)^2+(y-body.y)^2<body.radius^2 then return false end
    end
    for _,body in ipairs(scene.reserved) do
        if (x-body.x)^2+(y-body.y)^2<100 then return false end
    end
    local keep=spawn and math.max(30,tonumber(scene.minGap) or 0) or 6
    for _,p in ipairs(scene.players) do
        if (x-p.x)^2+(y-p.y)^2<keep^2 then return false end
    end
    for _,s in ipairs(scene.skip or {}) do
        if (x-s.x)^2+(y-s.y)^2<400 then return false end
    end
    if spawn and not Sites.rimClear(x,y) then return false end
    local goal=scene.target
    if spawn and goal and (x-goal.x)^2+(y-goal.y)^2<28^2 then return false end
    return R.openFootprint(scene,x,y,1,0,3,3)
end

function Sites.hidden(scene,x,y)
    if not scene.unseen then return true end
    local fair=ProjectALife.SpawnFairness
    if fair==nil or type(fair.seen)~="function" then return true end
    local ok,seen=pcall(fair.seen,x,y,0,nil,true)
    return not (ok and seen==true)
end

function Sites.link(scene,a,b)
    local previous=R.square(scene,a.x,a.y)
    for i=1,4 do
        local x,y=a.x+(b.x-a.x)*i/4,a.y+(b.y-a.y)*i/4
        if not Sites.road(scene,x,y) then return false end
        local tile=R.square(scene,x,y)
        if R.edge(scene,previous,tile) then return false end
        previous=tile
    end
    return true
end

Sites.heads={{1,0},{0.7071,0.7071},{0,1},{-0.7071,0.7071},{-1,0},{-0.7071,-0.7071},{0,-1},{0.7071,-0.7071}}
Sites.ahead={3,6}

function Sites.clearOn()
    local lab=ProjectALife.Experiments
    return lab~=nil and type(lab.enabled)=="function" and lab.enabled("cars_spawn_clearance")==true
end

function Sites.fineOn()
    local lab=ProjectALife.Experiments
    return lab~=nil and type(lab.enabled)=="function" and lab.enabled("perf30_seed_place_slice")==true
end

-- cars_spawn_clearance: the first 6 tiles along the car's starting heading (snapped to 8 ways, as V.create places it) are open on both sides
function Sites.clearAhead(scene,node,route)
    if not Sites.clearOn() then return true end
    local first=route[1]
    if first==nil then return true end
    local dx,dy=first.x-node.x,first.y-node.y
    if dx==0 and dy==0 then return true end
    local fx,fy,best=1,0,nil
    for _,h in ipairs(Sites.heads) do
        local dot=h[1]*dx+h[2]*dy
        if best==nil or dot>best then best,fx,fy=dot,h[1],h[2] end
    end
    for _,d in ipairs(Sites.ahead) do
        if not R.openFootprint(scene,node.x+fx*d,node.y+fy*d,fx,fy,1,1.5) then
            scene.cramped=(scene.cramped or 0)+1
            return false
        end
    end
    return true
end

function Sites.route(node,staySeated)
    local route,previous,current={},node,node.parent
    local anchor=node
    while current do
        local following=current.parent
        local bend=following and ((current.x-previous.x)*(following.y-current.y)
            ~=(current.y-previous.y)*(following.x-current.x))
        if not following or bend or (current.x-anchor.x)^2+(current.y-anchor.y)^2>=144 then
            route[#route+1]={x=current.x,y=current.y}
            anchor=current
        end
        previous,current=current,following
    end
    if #route>0 and not staySeated then route[#route].kind="dismount" end
    return route
end

Sites.steps={{4,0},{0,4},{-4,0},{0,-4}}

function Sites.keyOn()
    local lab=ProjectALife.Experiments
    return lab~=nil and type(lab.enabled)=="function" and lab.enabled("perfm_arrival_bfs_keys")==true
end

function Sites.key(numeric,x,y)
    if numeric then return (x*2)*200000+y*2 end
    return x..":"..y
end

function Sites.connected(scene,destination,budget)
    local numeric=Sites.keyOn()
    local queue,seen={destination},{[Sites.key(numeric,destination.x,destination.y)]=true}
    local index=1
    local limit=scene.minGap and 512 or 256
    local depth=scene.minGap and 30 or 18
    while index<=#queue and index<=limit and budget.remaining>0 do
        budget.remaining=budget.remaining-1
        local node=queue[index]
        index=index+1
        local distance=(node.x-destination.x)^2+(node.y-destination.y)^2
        if distance>=36^2 and Sites.space(scene,node.x,node.y,true) and Sites.hidden(scene,node.x,node.y) then
            local route=Sites.route(node,scene.staySeated)
            if #route<=R.maxPoints and Sites.clearAhead(scene,node,route) then
                scene.reserved[#scene.reserved+1]={x=node.x,y=node.y}
                scene.reserved[#scene.reserved+1]={x=destination.x,y=destination.y}
                return {x=node.x,y=node.y,z=0,route=route}
            end
        end
        if (node.depth or 0)<depth then
            for _,d in ipairs(Sites.steps) do
                local n={x=node.x+d[1],y=node.y+d[2],parent=node,depth=(node.depth or 0)+1}
                local key=Sites.key(numeric,n.x,n.y)
                if not seen[key] then
                    seen[key]=true
                    if Sites.link(scene,node,n) then queue[#queue+1]=n end
                end
            end
        end
    end
end

function Sites.find(scene,target)
    scene.target=target
    local candidates={}
    local cx,cy=math.floor(target.x)+0.5,math.floor(target.y)+0.5
    for dx=-44,44,2 do
        for dy=-44,44,2 do
            local x,y=cx+dx,cy+dy
            local distance=(x-target.x)^2+(y-target.y)^2
            if distance>=36 and distance<=44^2 and Sites.road(scene,x,y) then
                candidates[#candidates+1]={x=x,y=y,distance=distance}
            end
        end
    end
    table.sort(candidates,function(a,b)
        if a.distance~=b.distance then return a.distance<b.distance end
        if a.x~=b.x then return a.x<b.x end
        return a.y<b.y
    end)
    local budget={remaining=1024}
    for _,destination in ipairs(candidates) do
        if budget.remaining<=0 then break end
        if Sites.space(scene,destination.x,destination.y,false) then
            local site=Sites.connected(scene,destination,budget)
            if site then return site end
        end
    end
    return nil,"No clear connected loaded road within 44 tiles of the arrival target."
end

function Sites.begin(scene,target)
    scene.target=target
    return {scene=scene,target=target,stage="scan",dx=-44,candidates={},
        cx=math.floor(target.x)+0.5,cy=math.floor(target.y)+0.5}
end

function Sites.bfsBegin(scene,destination)
    local numeric=Sites.keyOn()
    return {destination=destination,queue={destination},seen={[Sites.key(numeric,destination.x,destination.y)]=true},index=1,numeric=numeric,
        limit=scene.minGap and 512 or 256,depth=scene.minGap and 30 or 18}
end

function Sites.bfsStep(scene,b,budget,deadline,clock)
    local queue,seen,destination=b.queue,b.seen,b.destination
    while b.index<=#queue and b.index<=b.limit and budget.remaining>0 do
        budget.remaining=budget.remaining-1
        local node=queue[b.index]
        b.index=b.index+1
        local distance=(node.x-destination.x)^2+(node.y-destination.y)^2
        if distance>=36^2 and Sites.space(scene,node.x,node.y,true) and Sites.hidden(scene,node.x,node.y) then
            local route=Sites.route(node,scene.staySeated)
            if #route<=R.maxPoints and Sites.clearAhead(scene,node,route) then
                scene.reserved[#scene.reserved+1]={x=node.x,y=node.y}
                scene.reserved[#scene.reserved+1]={x=destination.x,y=destination.y}
                return {x=node.x,y=node.y,z=0,route=route}
            end
        end
        if (node.depth or 0)<b.depth then
            for _,d in ipairs(Sites.steps) do
                local n={x=node.x+d[1],y=node.y+d[2],parent=node,depth=(node.depth or 0)+1}
                local key=Sites.key(b.numeric,n.x,n.y)
                if not seen[key] then
                    seen[key]=true
                    if Sites.link(scene,node,n) then queue[#queue+1]=n end
                end
            end
        end
        if deadline~=nil and clock()>=deadline then return false end
    end
    return nil
end

function Sites.advance(job,deadline,clock)
    local scene,target=job.scene,job.target
    if job.stage=="scan" then
        local candidates=job.candidates
        local fine=deadline~=nil and Sites.fineOn()
        while job.dx<=44 do
            local dx=job.dx
            local dy=job.dy or -44
            while dy<=44 do
                local x,y=job.cx+dx,job.cy+dy
                local distance=(x-target.x)^2+(y-target.y)^2
                if distance>=36 and distance<=44^2 and Sites.road(scene,x,y) then
                    candidates[#candidates+1]={x=x,y=y,distance=distance}
                end
                dy=dy+2
                if fine and dy<=44 and dy%16==0 and clock()>=deadline then
                    job.dy=dy
                    return false
                end
            end
            job.dy=nil
            job.dx=dx+2
            if deadline~=nil and job.dx<=44 and clock()>=deadline then return false end
        end
        table.sort(candidates,function(a,b)
            if a.distance~=b.distance then return a.distance<b.distance end
            if a.x~=b.x then return a.x<b.x end
            return a.y<b.y
        end)
        job.budget={remaining=1024}
        job.ci=1
        job.stage="match"
        if deadline~=nil and clock()>=deadline then return false end
    end
    while job.stage=="match" do
        if job.bfs==nil then
            local destination=job.candidates[job.ci]
            if destination==nil or job.budget.remaining<=0 then
                job.stage="done"
                return true,nil,"No clear connected loaded road within 44 tiles of the arrival target."
            end
            if Sites.space(scene,destination.x,destination.y,false) then
                job.bfs=Sites.bfsBegin(scene,destination)
            else
                job.ci=job.ci+1
            end
        else
            local site=Sites.bfsStep(scene,job.bfs,job.budget,deadline,clock)
            if site==false then return false end
            job.bfs=nil
            job.ci=job.ci+1
            if site then
                job.stage="done"
                return true,site
            end
        end
        if deadline~=nil and clock()>=deadline then return false end
    end
    return true,nil,"No clear connected loaded road within 44 tiles of the arrival target."
end

return Sites
