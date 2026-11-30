require "ProjectALife/Driving/ALifeDrivingRoute"
require "ProjectALife/World/ALifeRoads"
require "ProjectALife/Driving/ALifeDrivingRecovery"
require "ProjectALife/Driving/ALifeDrivingManeuver"

local R=ProjectALife.DrivingRoute
require "ProjectALife/Driving/ALifeDrivingTuning"
local T=ProjectALife.DrivingTuning
local M=ProjectALife.DrivingManeuver
local Nav={waypointRadius=5,maxNodes=4500,nodesPerTick=24,horizon=36,turnRadius=6.5,partialMs=1500,maxSearchMs=6000,turnaroundAngle=2.09,turnaroundReach=2.5,turnaroundNodes=150,startGrace=8,startMissShare=0.5}
ProjectALife.DrivingNavigation=Nav
local pi=math.pi
local wrap=R.wrap
local function distance(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2) end
local function key(p)
    local cell=p.fine and 0.75 or 1.2
    local bins=p.fine and 32 or 64
    return math.floor(p.x/cell)..":"..math.floor(p.y/cell)..":"..(math.floor((wrap(p.h)+pi)*bins/(pi*2)+0.5)%bins)..":"..(p.dir or 1)
end
local function push(heap,node)
    local i=#heap+1
    while i>1 do
        local parent=math.floor(i/2)
        if heap[parent].f<=node.f then break end
        heap[i]=heap[parent] i=parent
    end
    heap[i]=node
end
local function pop(heap)
    local first,last=heap[1],table.remove(heap)
    if #heap>0 then
        local i=1
        while i*2<=#heap do
            local child=i*2
            if child<#heap and heap[child+1].f<heap[child].f then child=child+1 end
            if heap[child].f>=last.f then break end
            heap[i]=heap[child] i=child
        end
        heap[i]=last
    end
    return first
end

function Nav.arc(p,curvature,length)
    local h=p.h+curvature*length
    if math.abs(curvature)<0.0001 then return {x=p.x+math.cos(h)*length,y=p.y+math.sin(h)*length,h=h} end
    return {x=p.x+(math.sin(h)-math.sin(p.h))/curvature,y=p.y+(math.cos(p.h)-math.cos(h))/curvature,h=h}
end

Nav.perf={reads=true}
Nav.perfAt=-1e12

function Nav.refreshSwitches(now)
    Nav.perfAt=now or 0
    local lab=ProjectALife.Experiments
    Nav.perf.reads=lab==nil or type(lab.enabled)~="function" or lab.enabled("drive_reads_reuse")
end

-- called once per planner slice and per obstacle scan, not per sample
function Nav.refreshDue(now)
    if now-Nav.perfAt>=3000 or now<Nav.perfAt then Nav.refreshSwitches(now) end
end

function Nav.readsOn()
    return Nav.perf.reads==true and Nav.surfaceCost==Nav.baseSurfaceCost and R.square==Nav.baseSquare
end

-- The surface cost a tile already has in this scene, read straight from the scene's tile table; nil when
-- Nav.surfaceCost would have to ask the engine (tile not read yet, or a shared tile that is stale for this scene).
local function knownCost(scene,x,y)
    local column=scene.squares[math.floor(x)]
    local tile=column and column[math.floor(y)]
    if tile==nil then return nil end
    if tile.sq==nil and scene.shared==true and tile.seen~=scene.serial then return nil end
    return tile.driveCost
end

function Nav.surfaceCost(scene,x,y)
    local tile=R.square(scene,x,y)
    if tile.driveCost==nil then
        local road=ProjectALife.Road
        tile.driveCost=not tile.sq and math.huge or road.isRoadSquare(tile.sq) and 1
            or road.isPavedSurface(tile.sq) and T.value(scene,"pavedCost") or T.value(scene,"offroadCost")
    end
    return tile.driveCost
end
Nav.baseSurfaceCost=Nav.surfaceCost
Nav.baseSquare=R.square

function Nav.poseCost(search,pose)
    local total=0
    local fx,fy=math.cos(pose.h),math.sin(pose.h)
    if Nav.readsOn() then
        local scene,width=search.scene,search.width
        for offset=-1,1 do
            local side=offset*width
            local x,y=pose.x-fy*side,pose.y+fx*side
            local cost=knownCost(scene,x,y)
            if cost==nil then cost=Nav.surfaceCost(scene,x,y) end
            total=total+cost
        end
        return total/3
    end
    for offset=-1,1 do
        local side=offset*search.width
        total=total+Nav.surfaceCost(search.scene,pose.x-fy*side,pose.y+fx*side)
    end
    return total/3
end

function Nav.roadMisses(search,pose)
    local fx,fy=math.cos(pose.h),math.sin(pose.h)
    local rows,columns=math.ceil(search.length*2),math.ceil(search.width*2)
    local limit=T.value(search,"pavedCost")
    local misses,spot=0,nil
    for row=0,rows do
        local along=-search.length+search.length*2*row/rows
        for column=0,columns do
            local side=-search.width+search.width*2*column/columns
            local x,y=pose.x+fx*along-fy*side,pose.y+fy*along+fx*side
            if Nav.surfaceCost(search.scene,x,y)>limit then
                misses=misses+1
                if not spot then
                    local tile=R.square(search.scene,x,y)
                    local road=ProjectALife.Road
                    local name=tile.sq and type(road.surfaceOf)=="function" and road.surfaceOf(tile.sq) or nil
                    spot={x=math.floor(x),y=math.floor(y),name=name}
                end
            end
        end
    end
    return misses,spot,(rows+1)*(columns+1)
end

function Nav.roadPose(search,pose)
    local grace=search.startMisses
    if grace and (pose.x-search.start.x)^2+(pose.y-search.start.y)^2<=Nav.startGrace^2 then
        return Nav.roadMisses(search,pose)<=grace
    end
    if Nav.readsOn() then return Nav.roadPoseLean(search,pose) end
    local fx,fy=math.cos(pose.h),math.sin(pose.h)
    for row=0,math.ceil(search.length*2) do
        local along=-search.length+search.length*2*row/math.ceil(search.length*2)
        for column=0,math.ceil(search.width*2) do
            local side=-search.width+search.width*2*column/math.ceil(search.width*2)
            if Nav.surfaceCost(search.scene,pose.x+fx*along-fy*side,pose.y+fy*along+fx*side)>T.value(search,"pavedCost") then return false end
        end
    end
    return true
end

-- Nav.roadPose with the loop bounds and the paved cost read once per pose and known tile costs read in place:
-- the same samples in the same order, so the same answer.
function Nav.roadPoseLean(search,pose)
    local fx,fy=math.cos(pose.h),math.sin(pose.h)
    local scene,length,width=search.scene,search.length,search.width
    local rows,columns=math.ceil(length*2),math.ceil(width*2)
    local limit=T.value(search,"pavedCost")
    local surface=Nav.surfaceCost
    local squares,stale=scene.squares,scene.shared==true
    local floor=math.floor
    -- the tile box round the four corner samples (every sample lies inside it); if this scene already found every tile
    -- of that box paved, every sample is paved
    local a0,a1=-length+length*2*0/rows,-length+length*2*rows/rows
    local s0,s1=-width+width*2*0/columns,-width+width*2*columns/columns
    local px,py=pose.x,pose.y
    local cx1,cx2,cx3,cx4=px+fx*a0-fy*s0,px+fx*a0-fy*s1,px+fx*a1-fy*s0,px+fx*a1-fy*s1
    local cy1,cy2,cy3,cy4=py+fy*a0+fx*s0,py+fy*a0+fx*s1,py+fy*a1+fx*s0,py+fy*a1+fx*s1
    local x0,x1=floor(math.min(cx1,cx2,cx3,cx4)-0.000001),floor(math.max(cx1,cx2,cx3,cx4)+0.000001)
    local y0,y1=floor(math.min(cy1,cy2,cy3,cy4)-0.000001),floor(math.max(cy1,cy2,cy3,cy4)+0.000001)
    local key=R.boxKey(x0,x1,y0,y1)
    local boxes=scene.pavedBoxes
    if boxes~=nil and scene.pavedLimit~=limit then boxes=nil end
    if key~=nil and boxes~=nil and boxes[key] then return true end
    for row=0,rows do
        local along=-length+length*2*row/rows
        for column=0,columns do
            local side=-width+width*2*column/columns
            local x,y=pose.x+fx*along-fy*side,pose.y+fy*along+fx*side
            -- knownCost inlined: the cost of a tile this scene already holds, else Nav.surfaceCost
            local tiles=squares[floor(x)]
            local tile=tiles and tiles[floor(y)]
            local cost=tile and tile.driveCost
            if cost==nil or (tile.sq==nil and stale and tile.seen~=scene.serial) then cost=surface(scene,x,y) end
            if cost>limit then return false end
        end
    end
    if key~=nil and not stale then
        -- remember the box only when every one of its tiles is already known and paved (no new engine reads)
        for x=x0,x1 do
            local tiles=squares[x]
            if tiles==nil then return true end
            for y=y0,y1 do
                local tile=tiles[y]
                local cost=tile and tile.driveCost
                if cost==nil or cost>limit then return true end
            end
        end
        if boxes==nil then
            boxes={}
            scene.pavedBoxes,scene.pavedLimit=boxes,limit
        end
        boxes[key]=true
    end
    return true
end

function Nav.failedApproach(search,pose)
    if pose.dir==-1 then return false end
    for _,p in ipairs(search.failedApproaches or {}) do
        if (pose.x-p.x)^2+(pose.y-p.y)^2<2.25 and math.abs(wrap(pose.h-p.h))<math.pi/3 then return true end
    end
    return false
end

function Nav.begin(vehicle,heading,goal,cruise,origin,tuning,arrivalRadius)
    Nav.refreshDue(getTimestampMs())
    local start={x=origin and origin.x or vehicle:getX(),y=origin and origin.y or vehicle:getY(),h=heading,g=0,dir=origin and origin.dir or 1}
    start.f=distance(start,goal)
    local config={tuning=tuning}
    local mark=Nav.mark()
    local scene=R.scene(vehicle,tuning)
    mark=Nav.span("nav_scene",mark)
    if Nav.readsOn() and T.value(config,"pavedCost")==T.default(T.byKey.pavedCost) and T.value(config,"offroadCost")==T.default(T.byKey.offroadCost) then
        R.lendTiles(scene)
    end
    scene.padding=T.value(config,"plannerPadding")
    local horizon=math.max(T.value(config,"horizon",Nav.horizon),math.min(T.value(config,"maxHorizon"),(cruise or 0)^2/2+(cruise or 0)*2+15))
    local width,length=R.dimensions(vehicle,scene.bodyPadding)
    local goalCost=Nav.surfaceCost(scene,goal.x,goal.y)
    local roadOnly=Nav.surfaceCost(scene,start.x,start.y)<=T.value(config,"pavedCost") and (goalCost<=T.value(config,"pavedCost") or goalCost==math.huge)
    local front=R.scan(vehicle,heading,0,start,6,scene)
    mark=Nav.span("nav_scan",mark)
    local search={vehicle=vehicle,tuning=tuning and T.copy(tuning),width=width,length=length,roadOnly=roadOnly,horizon=horizon,goal={x=goal.x,y=goal.y},start=start,open={start},cost={[key(start)]=0},
        scene=scene,expanded=0,best=start,bestDistance=start.f,initialDistance=start.f,started=getTimestampMs(),
        forwardOnly=front and front.moving,arrivalRadius=arrivalRadius or 2.6,goalLoaded=R.square(scene,goal.x,goal.y).sq~=nil}
    if search.roadOnly then
        local misses,spot,total=Nav.roadMisses(search,start)
        mark=Nav.span("nav_misses",mark)
        if misses>0 and misses<=total*Nav.startMissShare and Nav.surfaceCost(scene,start.x,start.y)<=T.value(config,"pavedCost") then
            search.startMisses=misses
        elseif misses>0 then
            search.roadOnly=false search.offroadFallback=true
            search.fallbackWhy=string.format("start footprint %.0f of %.0f samples off the road near %.0f,%.0f over %s",misses,total,spot.x,spot.y,tostring(spot.name or "no square"))
        end
    end
    search.offroadStart=Nav.surfaceCost(scene,start.x,start.y)>T.value(config,"pavedCost")
    search.turnaround=search.roadOnly and not search.forwardOnly and Nav.turnaround(search,heading)
    Nav.span("nav_begin_rest",mark)
    return search
end

function Nav.turnaround(search,heading)
    local start,goal=search.start,search.goal
    if distance(start,goal)<T.value(search,"turnRadius",Nav.turnRadius)*Nav.turnaroundReach then return false end
    local bearing=math.atan2(goal.y-start.y,goal.x-start.x)
    return math.abs(wrap(bearing-heading))>=Nav.turnaroundAngle
end

function Nav.connect(search,node,target,maxDistance,arrivalRadius)
    if node.dir==-1 then return end
    local goal=target or search.goal
    local d=distance(node,goal)
    local h=math.atan2(goal.y-node.y,goal.x-node.x)
    if d<0.05 or d>(maxDistance or 45) or math.abs(wrap(h-node.h))>0.6 then return end
    local endHeading=goal.h or h
    if math.abs(wrap(endHeading-h))>0.6 then return end
    local a={x=node.x+math.cos(node.h)*d/3,y=node.y+math.sin(node.h)*d/3}
    local b={x=goal.x-math.cos(endHeading)*d/3,y=goal.y-math.sin(endHeading)*d/3}
    local points,cost,previous={},0,node
    local steps=math.ceil(d/0.4)
    for i=1,steps do
        if i%4==1 then Nav.checkBudget(search) end
        local t=i/steps
        local u=1-t
        local dx=3*u*u*(a.x-node.x)+6*u*t*(b.x-a.x)+3*t*t*(goal.x-b.x)
        local dy=3*u*u*(a.y-node.y)+6*u*t*(b.y-a.y)+3*t*t*(goal.y-b.y)
        local ddx=6*u*(b.x-2*a.x+node.x)+6*t*(goal.x-2*b.x+a.x)
        local ddy=6*u*(b.y-2*a.y+node.y)+6*t*(goal.y-2*b.y+a.y)
        local derivative=math.sqrt(dx*dx+dy*dy)
        if derivative<0.01 or math.abs(dx*ddy-dy*ddx)/derivative^3>1/T.value(search,"turnRadius",Nav.turnRadius) then return end
        local p={x=u^3*node.x+3*u*u*t*a.x+3*u*t*t*b.x+t^3*goal.x,
            y=u^3*node.y+3*u*u*t*a.y+3*u*t*t*b.y+t^3*goal.y,h=math.atan2(dy,dx),dir=1}
        local length=distance(previous,p)
        if length>0.5 or math.abs(wrap(p.h-previous.h))/math.max(0.001,length)>1/T.value(search,"turnRadius",Nav.turnRadius)
                or Nav.failedApproach(search,p) or R.scan(search.vehicle,p.h,0,p,0,search.scene)
                or search.roadOnly and not Nav.roadPose(search,p) then return end
        cost=cost+Nav.poseCost(search,p)*length
        points[#points+1],previous=p,p
        if distance(p,goal)<=(arrivalRadius or search.arrivalRadius) then return points,cost end
    end
    return points,cost
end

function Nav.refinement(search,points)
    if #points<25 then return end
    for _,p in ipairs(points) do if p.dir==-1 then return end end
    local work={points=points,cost={0},length={0},index=1,result={points[1]},whole=true}
    for i=2,#points do
        if i%16==0 then Nav.checkBudget(search) end
        local length=distance(points[i-1],points[i])
        work.length[i]=work.length[i-1]+length
        work.cost[i]=work.cost[i-1]+Nav.poseCost(search,points[i])*length
    end
    return work
end

function Nav.roadConnector(search,node,reach)
    local h=math.atan2(search.goal.y-node.y,search.goal.x-node.x)
    local lead=math.min(30,reach)
    local target={x=node.x+math.cos(h)*lead,y=node.y+math.sin(h)*lead,h=h}
    local points=Nav.connect(search,node,target,lead+0.01,0)
    if not points then return end
    if reach>lead+0.01 then
        target={x=node.x+math.cos(h)*reach,y=node.y+math.sin(h)*reach,h=h}
        local rest=Nav.connect(search,points[#points],target,reach+0.01,0)
        if not rest then return end
        for _,p in ipairs(rest) do points[#points+1]=p end
    end
    return points
end

function Nav.refine(search,work)
    local points,first=work.points,work.index
    if first>=#points then work.done=true return end
    local last=work.last
    if not last then
        last=first+1
        while last<#points and work.length[last+1]-work.length[first]<=32 do last=last+1 end
        if work.whole then last=#points
        else
            local best,score=last,math.huge
            for i=first+1,last do
                local span=work.length[i]-work.length[first]
                if span>=16 then
                    local p,q=points[first],points[i]
                    local bearing=math.atan2(q.y-p.y,q.x-p.x)
                    local value=math.abs(wrap(q.h-p.h))+2*math.abs(wrap(bearing-p.h))+(32-span)*0.001
                    if value<score then best,score=i,value end
                end
            end
            last=best
        end
    end
    local connector,cost=Nav.connect(search,points[first],points[last],work.whole and search.horizon+30 or 36,0)
    local length,previous=0,points[first]
    for _,p in ipairs(connector or {}) do length=length+distance(previous,p) previous=p end
    if connector and cost<=work.cost[last]-work.cost[first]+0.01 and length<=work.length[last]-work.length[first]+0.01 then
        for _,p in ipairs(connector) do work.result[#work.result+1]=p end
        work.index,work.last,work.changed=last,nil,true
    elseif work.whole then work.last=nil
    elseif last>first+16 then work.last=last-12
    else
        local ending=math.min(#points,first+6)
        for i=first+1,ending do work.result[#work.result+1]=points[i] end
        work.index,work.last=ending,nil
    end
    work.whole=false
    work.done=work.index>=#points
end

function Nav.smooth(search,points)
    local work=Nav.refinement(search,points)
    if not work then return points end
    while not work.done do Nav.refine(search,work) end
    return work.changed and work.result or points
end

function Nav.path(search,node,goal,connector)
    local chain={}
    while node.parent do table.insert(chain,1,node) node=node.parent end
    local points={{x=search.start.x,y=search.start.y,h=search.start.h,dir=search.start.dir}}
    for _,child in ipairs(chain) do
        for i=1,child.steps or 6 do
            local p=Nav.arc(child.parent,child.curvature,i*0.5*(child.dir or 1))
            p.dir=child.dir or 1
            points[#points+1]=p
        end
    end
    if connector then
        for _,p in ipairs(connector) do points[#points+1]=p end
    elseif goal then
        local last=points[#points]
        local steps=math.max(1,math.ceil(distance(last,goal)/0.5))
        for i=1,steps do
            points[#points+1]={x=last.x+(goal.x-last.x)*i/steps,y=last.y+(goal.y-last.y)*i/steps,h=goal.h}
        end
    end
    search.complete=goal~=nil or distance(points[#points],search.goal)<=search.arrivalRadius
    search.smoothing=#chain>0 and Nav.refinement(search,points) or nil
    search.path=points
    search.done=search.smoothing==nil
end

function Nav.children(search,node)
    for dirIndex=1,search.maneuver and 2 or 1 do
        local dir=dirIndex==1 and 1 or -1
        local switched=node.parent and node.dir~=dir
        local switches=(node.switches or 0)+(switched and 1 or 0)
        local steps=search.maneuver and 3 or 6
        local reverseRun=dir==-1 and ((node.dir==-1 and node.reverseRun or 0) or 0)+steps*0.5 or 0
        local reverseTotal=(node.reverseTotal or 0)+(dir==-1 and steps*0.5 or 0)
        local reverseLegs=(node.reverseLegs or 0)+(dir==-1 and (not node.parent or node.dir~=-1) and 1 or 0)
        if reverseRun<=T.value(search,"reverseDistance") then
            local gentle=math.min(0.25,T.value(search,"turnRadius",Nav.turnRadius)*pi/(32*steps*0.5))
            local turns=search.maneuver and {0,-0.5,0.5,-1,1} or {0,-gentle,gentle,-0.25,0.25,-0.5,0.5,-1,1}
            for _,turn in ipairs(turns) do
                Nav.checkBudget(search)
                local curvature=turn/T.value(search,"turnRadius",Nav.turnRadius)
                local child=Nav.arc(node,curvature,steps*0.5*dir)
                if distance(child,search.start)<=search.horizon+30 then
                    local clear,cost=true,0
                    for step=1,steps do
                        local pose=Nav.arc(node,curvature,step*0.5*dir)
                        pose.dir=dir
                        local hit=R.scan(search.vehicle,pose.h,0,pose,0,search.scene)
                        if hit or Nav.failedApproach(search,pose) then
                            if hit and hit.reason=="unloaded road" then
                                search.unloaded=true
                                search.unloadedTile=search.unloadedTile or {x=math.floor(hit.x),y=math.floor(hit.y)}
                            end
                            clear=false break
                        end
                        if search.roadOnly and not Nav.roadPose(search,pose) then clear=false break end
                        cost=cost+Nav.poseCost(search,pose)*0.5
                    end
                    if clear then
                        child.dir=dir
                        child.fine=search.maneuver
                        local g=node.g+cost*(dir==-1 and 1.7 or 1)+math.abs(turn)*0.22+(switched and 3 or 0)
                        local k=key(child)
                        if not search.cost[k] or g<search.cost[k] then
                            child.g,child.parent,child.curvature,child.steps=g,node,curvature,steps
                            child.reverseRun,child.reverseTotal,child.switches=reverseRun,reverseTotal,switches
                            child.reverseLegs=reverseLegs
                            local angle=math.abs(wrap(math.atan2(search.goal.y-child.y,search.goal.x-child.x)-child.h))
                            child.f=g+math.max(0,distance(child,search.goal)-search.arrivalRadius)*1.35+angle*2
                            search.cost[k]=g
                            push(search.open,child)
                            if distance(child,search.goal)<search.initialDistance-2.5
                                    and (not search.loadedFrontier or child.f<search.loadedFrontier.f) then search.loadedFrontier=child end
                        end
                    end
                end
            end
        end
    end
end

Nav.frameCapMs=6
Nav.minSliceMs=1
Nav.retryCapMs=1000
Nav.creditShare=0.9
Nav.pullArrival=1
Nav.frame={spent=0}
Nav.frameStats={shortSlices=0,cappedFrames=0,boosts=0,searches=0,partials=0,backoffs=0,credits=0}

function Nav.rowOn(name)
    local lab=ProjectALife.Experiments
    return lab~=nil and type(lab.enabled)=="function" and lab.enabled(name)==true
end

function Nav.mark()
    local probe=ProjectALife.Profiler
    if probe~=nil and probe.on then return probe.nowMs() end
    return nil
end

function Nav.span(name,began)
    if began==nil then return nil end
    local probe=ProjectALife.Profiler
    probe.tickSpan("drive",name,began)
    return probe.nowMs()
end

-- shared per-frame search time: each search gets at least minSliceMs; once per frame the search cut short the longest
-- (oldest shortSince seen last frame) gets its full budget, so turns rotate without reordering the callers
function Nav.frameSlice(search,now)
    local handlers=ProjectALife.Handlers
    local stamp=handlers~=nil and handlers.frameMs or nil
    if stamp==nil or not Nav.rowOn("perf_nav_frame_cap") then return nil end
    local f,st=Nav.frame,Nav.frameStats
    if f.stamp~=stamp then f.prev,f.stamp,f.spent,f.boosted,f.capped,f.turn,f.oldest=f.stamp,stamp,0,false,false,f.oldest,nil end
    local budget=T.value(search,"searchBudgetMs")
    local slice=math.max(Nav.minSliceMs,math.min(budget,Nav.frameCapMs-f.spent))
    if slice>=budget then
        search.shortSince=nil
    elseif search.shortAt~=nil and search.shortAt==f.prev and search.shortSince==f.turn and not f.boosted then
        f.boosted,slice=true,budget
        search.shortSince=nil
        st.boosts=st.boosts+1
    else
        if search.shortAt~=f.prev or search.shortSince==nil then search.shortSince=stamp end
        search.shortAt=stamp
        if f.oldest==nil or search.shortSince<f.oldest then f.oldest=search.shortSince end
        st.shortSlices=st.shortSlices+1
        if not f.capped then f.capped=true st.cappedFrames=st.cappedFrames+1 end
    end
    f.at=now
    return slice
end

function Nav.frameSpend(now)
    local f=Nav.frame
    local used=now-(f.at or now)
    if used>0 then f.spent=f.spent+used end
end

-- a slice cut by the cap moves the pass clock on by the cut share of the budget times the wall gap since the last
-- slice, so partialMs, maxSearchMs and the road-only fallback fire after about the node count of an uncapped search;
-- search.started (accept reach, unloaded recheck) is left alone
function Nav.frameCredit(search,began,slice,pass)
    local budget=T.value(search,"searchBudgetMs")
    local last=search.creditAt
    search.creditAt=began
    if slice>=budget or last==nil or search.done or search.passStarted~=pass or getTimestampMs()<search.sliceDeadline then return end
    local from=search.passStarted or search.started
    if from==nil then return end
    local share=math.min(Nav.creditShare,1-slice/budget)
    search.passStarted=math.min(began,from+(began-last)*share)
    Nav.frameStats.credits=Nav.frameStats.credits+1
end

-- failed-search retry: doubles at the same static blocker, never above retryCapMs nor below retryMs
function Nav.retryDelay(s,n,search,now)
    local base=T.value(s,"retryMs")
    local st=Nav.frameStats
    st.searches=st.searches+1
    if search.budgetLimited then st.partials=st.partials+1 end
    if not Nav.rowOn("perf_nav_retry_backoff") then return base end
    local o=n.obstacle
    local static=o~=nil and not o.moving and (o.reason=="solid obstacle" or o.reason=="wall or fence" or o.reason=="roadside object")
    if (search.path and #search.path>1) or search.unloaded or search.unloadedTile or not static or s.vehicle==nil then
        s.navBackoff=nil
        return base
    end
    local here={x=s.vehicle:getX(),y=s.vehicle:getY()}
    local ox,oy=math.floor(tonumber(o.x) or 0),math.floor(tonumber(o.y) or 0)
    local b=s.navBackoff
    if b==nil or b.reason~=o.reason or b.ox~=ox or b.oy~=oy or distance(b,here)>1.5 then
        b={x=here.x,y=here.y,reason=o.reason,ox=ox,oy=oy,streak=0}
        s.navBackoff=b
    end
    b.streak=b.streak+1
    if b.streak>1 then st.backoffs=st.backoffs+1 end
    return math.max(base,math.min(Nav.retryCapMs,base*2^(b.streak-1)))
end

-- a return pull plans onto its road point: the route radius (waypointRadius-0.4) would end the search at its start
function Nav.goalRadius(s,goal)
    local pull=s.cars9Pull
    if pull~=nil and goal==pull and pull.kind=="return" and Nav.rowOn("perf_cars9_return_road") then return Nav.pullArrival end
    return Nav.arrivalRadius(s)
end

-- a return-pull search that found no path ends the pull as before, so the car resumes its route
function Nav.pullFailed(s,search)
    local pull,goal=s.cars9Pull,search.goal
    if pull~=nil and pull.kind=="return" and goal~=nil and goal.x==pull.x and goal.y==pull.y and Nav.rowOn("perf_cars9_return_road") then
        pull.noPath=true
    end
end

-- a return pull ends on the road, at its road point or once the planner found no way there; otherwise it is kept
function Nav.pullReady(s,pos)
    local pull,c9=s.cars9Pull,ProjectALife.Cars9
    if pull==nil or pull.kind~="return" or c9==nil or type(c9.roadAt)~="function" or not Nav.rowOn("perf_cars9_return_road") then return true end
    if pull.noPath==true or distance(pos,pull)<=Nav.pullArrival+0.5 then return true end
    return c9.roadAt(pos.x,pos.y)~=false
end

function Nav.checkBudget(search)
    if search.worker and getTimestampMs()>=search.sliceDeadline then coroutine.yield() end
end

function Nav.expand(search,budget)
    if search.done then search.worker=nil return end
    local now=getTimestampMs()
    local slice=Nav.frameSlice(search,now)
    search.sliceDeadline=now+(slice or T.value(search,"searchBudgetMs"))
    Nav.refreshDue(search.sliceDeadline)
    if not search.worker then
        search.worker=coroutine.create(function() Nav.expandWork(search,budget) end)
    end
    local pass=search.passStarted
    local ok,err=coroutine.resume(search.worker)
    if slice then Nav.frameSpend(getTimestampMs()) end
    if slice then Nav.frameCredit(search,now,slice,pass) end
    if not ok then search.worker=nil error(err) end
    if coroutine.status(search.worker)=="dead" then search.worker=nil end
end

function Nav.expandWork(search,budget)
    local began=getTimestampMs()
    if search.smoothing then
        for _=1,2 do
            local work=search.smoothing
            Nav.refine(search,work)
            if work.done then
                search.path=work.changed and work.result or work.points
                search.smoothing,search.done=nil,true
                return
            end
            if getTimestampMs()>=(search.sliceDeadline or began+T.value(search,"searchBudgetMs")) then return end
        end
        return
    end
    for _=1,budget or T.value(search,"nodesPerTick",Nav.nodesPerTick) do
        if search.done then return end
        local elapsed=getTimestampMs()-(search.passStarted or search.started)
        if search.solution and (#search.open==0 or elapsed>=T.value(search,"partialMs",Nav.partialMs)
                or search.expanded>=T.value(search,"maxNodes",Nav.maxNodes)) then
            local solution=search.solution
            search.budgetLimited=true
            local finish=not solution.partial and solution.finish or nil
            Nav.path(search,solution.from,finish,solution.connector)
            return
        end
        local turning=search.turnaround and search.roadOnly
        if (not search.roadOnly or turning) and not search.maneuver and not search.forwardOnly and not search.frontier and not search.unloaded
                and (#search.open==0 or (turning and search.expanded>=Nav.turnaroundNodes or not turning and elapsed>=T.value(search,"partialMs",Nav.partialMs))) then
            if turning then search.expanded=0 end
            search.maneuver=true search.passStarted=getTimestampMs()
            search.start.fine=true
            search.open={search.start} search.cost={[key(search.start)]=0}
            search.best,search.bestDistance=search.start,search.initialDistance
            elapsed=0
        end
        if search.roadOnly and (#search.open==0 or elapsed>=T.value(search,"partialMs",Nav.partialMs) and not search.frontier) and not search.unloaded then
            if search.cars9 and not ProjectALife.Cars9.fallbackAllowed(search) then
                search.done=true
                search.reason="No road-only path; holding on the road instead of crossing open ground."
                return
            end
            search.roadOnly=false search.offroadFallback=true search.passStarted=getTimestampMs()
            search.fallbackWhy=#search.open==0 and string.format("no road-only path after %.0f nodes",search.expanded)
                or string.format("no road-only progress in %.0f ms after %.0f nodes",elapsed,search.expanded)
            search.open={search.start} search.cost={[key(search.start)]=0}
            search.best,search.bestDistance=search.start,search.initialDistance
            elapsed=0
        end
        if search.unloaded and not search.goalLoaded then
            if search.loadedFrontier then Nav.path(search,search.loadedFrontier)
            else
                search.done=true
                search.reason="Next section is outside loaded terrain; waiting for more road to load."
            end
            return
        end
        if search.frontier and elapsed>=T.value(search,"partialMs",Nav.partialMs) then
            search.budgetLimited=true
            Nav.path(search,search.frontier)
            return
        end
        if #search.open==0 or search.expanded>=T.value(search,"maxNodes",Nav.maxNodes) or elapsed>=T.value(search,"maxSearchMs",Nav.maxSearchMs) then
            if (search.expanded>=T.value(search,"maxNodes",Nav.maxNodes) or elapsed>=T.value(search,"maxSearchMs",Nav.maxSearchMs)) and search.frontier then
                search.budgetLimited=true
                Nav.path(search,search.frontier)
            elseif search.unloaded and search.bestDistance<search.initialDistance-12 then
                Nav.path(search,search.best)
            else
                search.done=true
                search.reason=search.unloaded and "Next section is outside loaded terrain; stay near the car to load it."
                    or "No driveable route found in the local search area; waiting and retrying."
            end
            return
        end
        local node=pop(search.open)
        if node.finish then Nav.path(search,node.from,not node.partial and node.finish or nil,node.connector) return end
        if node.g<=search.cost[key(node)]+0.001 then
            search.expanded=search.expanded+1
            local remaining=distance(node,search.goal)
            if remaining<search.initialDistance-2.5 and (not search.loadedFrontier or node.f<search.loadedFrontier.f) then
                search.loadedFrontier=node
            end
            if remaining<search.initialDistance-12 and (not search.frontier or node.f<search.frontier.f) then search.frontier=node end
            if remaining<search.bestDistance then search.bestDistance,search.best=remaining,node end
            if remaining<=search.arrivalRadius then Nav.path(search,node) return end
            if not node.parent and search.offroadStart and remaining>45 then
                local reach=math.min(30,search.horizon)
                local h=math.atan2(search.goal.y-node.y,search.goal.x-node.x)
                local target={x=node.x+math.cos(h)*reach,y=node.y+math.sin(h)*reach,h=h}
                local connector,cost=Nav.connect(search,node,target,reach+0.01,0)
                if connector then search.solution={from=node,finish=target,connector=connector,f=cost,partial=true} end
            end
            if not node.parent and search.roadOnly and remaining>45 then
                local reach=math.min(search.horizon,remaining)
                local connector=Nav.roadConnector(search,node,reach)
                if connector then
                    Nav.path(search,node,reach>=remaining and connector[#connector] or nil,connector)
                    return
                end
            end
            if not node.parent or search.expanded%6==0 or remaining<6 then
                local connector,cost=Nav.connect(search,node)
                if connector then
                    local solution={f=node.g+cost,from=node,finish=connector[#connector],connector=connector}
                    push(search.open,solution)
                    if not search.solution or search.solution.partial or solution.f<search.solution.f then search.solution=solution end
                end
            end
            if search.initialDistance>search.horizon+10 and distance(node,search.start)>=search.horizon
                    and remaining<search.initialDistance-20 then Nav.path(search,node) return end
            Nav.children(search,node)
        end
        if getTimestampMs()>=(search.sliceDeadline or began+T.value(search,"searchBudgetMs")) then return end
    end
end

function Nav.goal(s)
    s.waypoint=s.waypoint or 1
    if s.cars9Pull then return s.cars9Pull end
    return s.route and s.route[s.waypoint] or s.straightGoal
end

function Nav.arrivalRadius(s)
    return s.route and math.max(0.05,T.value(s,"waypointRadius",Nav.waypointRadius)-0.4) or 0.05
end

function Nav.reached(s)
    local n=s.navigation
    local point=R.consume(s)
    if not point then return end
    if point.kind=="dismount" then
        s.braking,s.exitRequested=true,true
        s.stopReason="Dismount waypoint reached; stopping to let the crew out."
    end
    if n then
        n.goalIndex=n.goalIndex and n.goalIndex-1
        if n.search then n.search.goalIndex=n.search.goalIndex-1 end
        local trim=n.path and n.index>64 and n.index-2 or 0
        if trim>0 then
            local count=#n.path
            for i=1,count do n.path[i]=i+trim<=count and n.path[i+trim] or nil end
            n.index=n.index-trim
            if n.gearEnd then n.gearEnd=n.gearEnd-trim end
            s.detourPoints,s.detourIndex=n.path,n.index
        end
        local markers={}
        for i,index in pairs(n.markers or {}) do if i>1 then markers[i-1]=index-trim end end
        n.markers=markers
    end
    if s.onWaypointReached then s.onWaypointReached(s,point) end
end

function Nav.report(s,text)
    if s.navigationStatus==text then return end
    s.navigationStatus=text
    ProjectALife.DrivingLog.add(text)
end

function Nav.accept(s,n,search,heading,now)
    if search.basePath then
        if n.path~=search.basePath then return end
        for i=2,#search.path do n.path[#n.path+1]=search.path[i] end
    else
        local pos={x=s.vehicle:getX(),y=s.vehicle:getY()}
        local best,bestDist,travelled=1,math.huge,0
        local reach=math.max(12,(now-search.started)/1000*s.cruiseSpeed+6)
        for i,p in ipairs(search.path) do
            if i>2 and (p.dir or 1)~=(search.path[i-1].dir or 1) then break end
            if i>1 then travelled=travelled+distance(search.path[i-1],p) end
            if travelled>reach then break end
            local d=distance(pos,p)
            if d<bestDist and math.abs(wrap(p.h-heading))<pi/2 then best,bestDist=i,d end
        end
        if bestDist>T.value(s,"offPathDistance") then return false end
        n.path,n.index,n.markers=search.path,best,{}
        n.offPath=false
    end
    n.complete,n.goalIndex=search.complete,search.goalIndex
    n.hasManeuver=false
    for _,p in ipairs(n.path) do if p.dir==-1 then n.hasManeuver=true break end end
    n.roadMode=search.roadOnly and "paved" or "mixed"
    if search.complete and s.route and not s.cars9Pull then n.markers[search.goalIndex]=#n.path end
    if ProjectALife.Cars9 then ProjectALife.Cars9.accepted(s,search,now) end
    n.scanAt,n.retryAt=0,now+(n.obstacle and T.value(s,"retryMs") or 0)
    if search.unloadedTile and not search.complete and not search.goalLoaded then
        n.terrainExtension={basePath=n.path,goal=search.goal,unloadedTile=search.unloadedTile,z=search.scene.z}
    end
    n.failedAt,n.deadEndPath=nil,nil
    s.detourPoints,s.detourIndex=n.path,n.index
    Nav.report(s,n.hasManeuver and "Following a checked forward/reverse turning path; stopping at each direction change."
        or search.offroadFallback and "Road route blocked or unavailable ("..tostring(search.fallbackWhy or "reason unknown").."); using a checked verge detour."
        or search.complete and "Following road-preferred path; steering around obstacles."
        or search.unloaded and "Following loaded terrain; stay near the car to load the next section."
        or "Following a clear local segment; continuing the road search as the car advances.")
    return true
end

function Nav.search(s,n,heading,remaining,now)
    local deadEnd=n.deadEndPath~=nil and n.deadEndPath==n.path
    local blocked=n.offPath or n.obstacle~=nil or deadEnd or not n.complete and remaining<3 and n.failedAt~=nil
    if n.search and n.search.goalIndex<s.waypoint then n.search=nil n.retryAt=0 end
    if blocked and n.search and n.search.basePath then n.search=nil n.retryAt=0 end
    local extension=n.terrainExtension
    if extension then
        local index=math.max(s.waypoint,n.goalIndex+(n.complete and 1 or 0))
        local goal=s.route and s.route[index] or not n.complete and s.straightGoal
        local tile=extension.unloadedTile
        if not n.search and extension.basePath==n.path and not n.offPath
                and (not n.obstacle or n.obstacle.reason=="unloaded road")
                and goal and goal.x==extension.goal.x and goal.y==extension.goal.y
                and not getCell():getGridSquare(tile.x,tile.y,extension.z) then
            Nav.report(s,s.terrainWaiting and "Waiting for road to load; crew and waypoints retained."
                or "Following loaded path; the next section has not loaded yet.")
            return
        end
        n.terrainExtension=nil n.retryAt=0
    end
    if not n.search and now>=n.retryAt then
        if not n.path or blocked then
            n.search=Nav.begin(s.vehicle,heading,Nav.goal(s),s.cruiseSpeed,nil,s.tuning,Nav.goalRadius(s,Nav.goal(s)))
            if ProjectALife.Cars9 then ProjectALife.Cars9.tagSearch(s,n.search,n) end
            ProjectALife.DrivingRecovery.applyMemory(n,n.search,now)
            n.search.goalIndex=s.waypoint
            Nav.report(s,deadEnd and "Replanning before a blocked route continuation."
                or n.path and "Replanning around obstruction or deviation." or "Finding a driveable path to the destination.")
        elseif remaining<math.max(24,s.cruiseSpeed*3+s.cruiseSpeed*s.cruiseSpeed/3)
                and not (n.complete and s.route and s.route[n.goalIndex] and s.route[n.goalIndex].kind=="dismount") then
            local index=math.max(s.waypoint,n.goalIndex+(n.complete and 1 or 0))
            local goal=s.route and s.route[index] or not n.complete and s.straightGoal
            if goal then
                local tail=n.path[#n.path]
                n.search=Nav.begin(s.vehicle,tail.h,goal,s.cruiseSpeed,tail,s.tuning,Nav.arrivalRadius(s))
                if ProjectALife.Cars9 then ProjectALife.Cars9.tagSearch(s,n.search,n) end
                ProjectALife.DrivingRecovery.applyMemory(n,n.search,now)
                n.search.forwardOnly=true
                n.search.goalIndex,n.search.basePath=index,n.path
                Nav.report(s,"Planning the next section while following the current path.")
            end
        end
    end
    if not n.search then return end
    local pending=n.search
    if pending.unloadedTile and now>=(pending.recheckAt or pending.started+250) then
        pending.recheckAt=now+250
        if getCell():getGridSquare(pending.unloadedTile.x,pending.unloadedTile.y,pending.scene.z) then
            local origin=pending.basePath and pending.basePath[#pending.basePath]
            n.search=Nav.begin(s.vehicle,origin and origin.h or heading,pending.goal,s.cruiseSpeed,origin,s.tuning,pending.arrivalRadius)
            n.search.cars9=pending.cars9
            ProjectALife.DrivingRecovery.applyMemory(n,n.search,now)
            n.search.goalIndex,n.search.basePath=pending.goalIndex,pending.basePath
            if pending.basePath then n.search.forwardOnly=true end
        end
    end
    local sliceAt=Nav.mark()
    Nav.expand(n.search)
    Nav.span("nav_slice",sliceAt)
    if n.search.unloadedTile then n.unloadedTile=n.search.unloadedTile end
    if not n.search.done then return end
    local search=n.search
    n.unloadedTile=search.unloadedTile
    n.search=nil n.retryAt=now+Nav.retryDelay(s,n,search,now)
    if search.holdRoad then n.retryAt=now+(ProjectALife.Cars9 and ProjectALife.Cars9.holdDelay(s,now) or 2000) end
    s.plannedNodes=search.expanded
    if search.path and #search.path>1 then
        local acceptAt=Nav.mark()
        local accepted=Nav.accept(s,n,search,heading,now)
        Nav.span("nav_accept",acceptAt)
        if not accepted then
            n.retryAt=0
            Nav.report(s,"Car moved away from the replacement path; searching from its current position.")
        end
    else
        n.failedAt=now
        Nav.pullFailed(s,search)
        if search.basePath==n.path and not search.unloaded then n.deadEndPath=n.path end
        if search.basePath and search.basePath==n.path and search.unloadedTile then
            n.terrainExtension={basePath=n.path,goal=search.goal,unloadedTile=search.unloadedTile,z=search.scene.z}
            n.failedAt=nil
            Nav.report(s,s.terrainWaiting and "Waiting for road to load; crew and waypoints retained."
                or "Following loaded path; the next section has not loaded yet.")
        else Nav.report(s,search.reason or "No clear continuation yet; waiting and retrying.") end
    end
end

function Nav.update(s,heading,speed,now)
    local v=s.vehicle
    local pos={x=v:getX(),y=v:getY()}
    local n=s.navigation or {retryAt=0,index=1}
    s.navigation=n
    local frontier=n.unloadedTile
    if s.terrainWaiting and frontier and getCell():getGridSquare(frontier.x,frontier.y,math.floor(v:getZ())) then
        n.search,n.unloadedTile=nil,nil
        n.retryAt,n.scanAt=0,0
        s.navBackoff=nil
        Nav.report(s,"Terrain loaded; resuming the queued route automatically.")
    end
    if s.terrainWaiting and not s.braking and speed<0.15 then
        n.terrainRecheckAt=n.terrainRecheckAt or now+5000
        if now>=n.terrainRecheckAt and not n.search and not n.reverse then
            n={retryAt=0,index=1,failedApproaches=n.failedApproaches,reverseTotal=n.reverseTotal,
                terrainRecheckAt=now+5000,terrainRechecks=(n.terrainRechecks or 0)+1}
            s.navigation=n
            s.detourPoints,s.detourIndex,s.pathCurvature,s.reversing,s.plannedReverse=nil,nil,0,nil,nil
            Nav.report(s,"Rechecking a loaded route from the stopped car; crew and waypoints retained.")
        end
    else n.terrainRecheckAt=nil end
    local goal=Nav.goal(s)
    if s.cars9Pull and goal==s.cars9Pull and distance(pos,goal)<=T.value(s,"waypointRadius",Nav.waypointRadius) then
        if Nav.pullReady(s,pos) then ProjectALife.Cars9.pullDone(s,n,now) end
        goal=Nav.goal(s)
    end
    while not s.braking and s.route and goal and goal~=s.cars9Pull and distance(pos,goal)<=T.value(s,"waypointRadius",Nav.waypointRadius) do
        Nav.reached(s) goal=Nav.goal(s)
        if not n.path then n.search=nil n.retryAt=0 end
    end
    if s.braking then return heading,0,false,0 end
    if not goal then return heading,0,s.route~=nil,0 end
    local reverseHeading,reverseRemaining,reverseFinal,reverseSpeed=ProjectALife.DrivingRecovery.update(s,n,heading,speed,now)
    if reverseHeading then return reverseHeading,reverseRemaining,reverseFinal,reverseSpeed end
    local followAt=Nav.mark()
    local h,r,f,v2=M.follow(s,n,heading,speed,now)
    Nav.span("nav_follow",followAt)
    return h,r,f,v2
end

function Nav.waitingForTerrain(s,cap)
    if s.braking or not cap or cap>=0.05 then return false end
    local n=s.navigation
    if not n then return false end
    if n.obstacle then return n.obstacle.reason=="unloaded road" end
    local tile=n.unloadedTile
    return tile~=nil and getCell():getGridSquare(tile.x,tile.y,math.floor(s.vehicle:getZ()))==nil
end

return Nav
