require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeOptions"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Driving/ALifeCarBaseGuard"
ProjectALife=ProjectALife or {}
local A={plans={},active={},journeys={},nextTick=0,minSiteTiles=28,
    auth={pending={},retryMs=2000,tries=3,metrics={failed=0,recovered=0,gaveUp=0}}}
ProjectALife.VehicleArrivals=A

function A.siteGap(site,target)
    return math.sqrt((site.x-target.x)^2+(site.y-target.y)^2)
end

function A.authority(car,player)
    if car==nil or player==nil or type(car.authorizationServerOnSeat)~="function" then return false end
    local ok=pcall(function()
        car:authorizationServerOnSeat(player,false)
        car:authorizationServerOnSeat(player,true)
    end)
    if not ok then return false end
    return type(car.isLocalPhysicSim)~="function" or car:isLocalPhysicSim()==true
end

function A.authOn()
    local lab=ProjectALife.Experiments
    return lab~=nil and type(lab.enabled)=="function" and lab.enabled("carsnat_authority")==true
end

function A.guard(car,player,source)
    if A.authority(car,player) then return true end
    local auth=A.auth
    auth.metrics.failed=auth.metrics.failed+1
    if not A.authOn() or car==nil or type(car.getId)~="function" then return false end
    local id=car:getId()
    if auth.pending[id]==nil then
        auth.pending[id]={car=car,player=player,source=source,tries=1,nextAt=getTimestampMs()+auth.retryMs}
    end
    ProjectALife.DrivingLog.add("Car "..tostring(id).." physics authority refused ("..tostring(source).."), retrying.")
    return false
end

function A.authorityFailed(id)
    return A.auth.pending[id]~=nil
end

function A.giveUp(id,row)
    local auth=A.auth
    auth.pending[id]=nil
    auth.metrics.gaveUp=auth.metrics.gaveUp+1
    ProjectALife.DrivingLog.add("Car "..tostring(id).." never got physics authority ("..tostring(row.source).."), recovering.")
    if row.source=="offline" then
        local offline=ProjectALife.CarOffline
        if offline~=nil and type(offline.authorityLost)=="function" then pcall(offline.authorityLost,id) end
        return
    end
    local owner=A.owner()
    local s=owner and owner.sessions and owner.sessions[id]
    if s and type(owner.arrivalWalk)=="function" then pcall(owner.arrivalWalk,s) end
end

function A.authorityRetry(now)
    local auth=A.auth
    for id,row in pairs(auth.pending) do
        if now>=row.nextAt then
            if getVehicleById(id)~=row.car then
                auth.pending[id]=nil
            elseif A.authority(row.car,row.player) then
                auth.pending[id]=nil
                auth.metrics.recovered=auth.metrics.recovered+1
            else
                row.tries=row.tries+1
                row.nextAt=now+auth.retryMs
                if row.tries>auth.tries then A.giveUp(id,row) end
            end
        end
    end
end

function A.enabled(args)
    local options=SandboxVars and SandboxVars.ALifeDriving
    local on=(not options or options.VehicleArrivals~=false) and ProjectALife.DrivingDemo
        and ProjectALife.DrivingDemo.enabled() and ProjectALife.DrivingDemo.sessionAllowed()
    if on and A.carsOff(args) then return false end
    return on
end

-- vehoff_master_gate: the NPC cars switch closes every car arrival; aircraft keep their own switches
function A.carsOff(args)
    local lab=ProjectALife.Experiments
    if lab==nil or type(lab.enabled)~="function" or lab.enabled("vehoff_master_gate")~=true then return false end
    if args~=nil and ProjectALife.HeliArrival and ProjectALife.HeliArrival.kindFor(args) then return false end
    local options=ProjectALife.Options
    return options~=nil and type(options.carsEnabled)=="function" and options.carsEnabled()==false
end

function A.noDriveOff()
    local lab=ProjectALife.Experiments
    if lab==nil or type(lab.enabled)~="function" or lab.enabled("vehoff_unseat")~=true then return false end
    local options=ProjectALife.Options
    return options~=nil and type(options.carsEnabled)=="function" and options.carsEnabled()==false
end

function A.owner()
    local owner=isServer() and ProjectALife.DrivingDemoServer or ProjectALife.DrivingDemoClient
    if owner then
        owner.tunings=owner.tunings or {}
        owner.allowRiders=owner.allowRiders or {}
        owner.carModes=owner.carModes or {}
    end
    return owner
end

function A.cancel(plan,reason)
    if not plan or plan.cancelled then return end
    plan.cancelled=reason or "Arrival cancelled."
    if plan.pursuit and ProjectALife.PursuitServer then ProjectALife.PursuitServer.cancel(plan.pursuit,reason) end
    if plan.aircraft and ProjectALife.HeliArrival then
        ProjectALife.HeliArrival.cancel(plan,reason)
        A.plans[plan.id]=nil
        ProjectALife.DrivingLog.add("Helicopter arrival cancelled: "..tostring(reason))
        return
    end
    local D,L=ProjectALife.DrivingDemo,ProjectALife.DrivingLifecycle
    local owner=A.owner()
    for _,car in ipairs(plan.cars) do
        local id=car.vehicle:getId()
        if ProjectALife.CarOffline then ProjectALife.CarOffline.forgetNatural(id,"arrival_cancelled") end
        local actions=ProjectALife.CarActionServer
        if actions and actions.records[id] then actions.finish(actions.records[id],"arrival_cancelled") end
        if ProjectALife.Cars2 then ProjectALife.Cars2.pending[id]=nil end
        local s=owner.sessions[id]
        if s then D.release(s) owner.sessions[id]=nil end
        local sleeping=owner.sleeping and owner.sleeping[id]
        if sleeping then
            if sleeping.restored then D.release(sleeping.restored) end
            D.release(sleeping.session)
            if L and L.carseatRelease then L.carseatRelease(sleeping) end
            owner.sleeping[id]=nil
        end
        for _,member in pairs(car.held) do D.release(member) L.forget(member) end
        owner.bindings[id]=nil
        owner.tunings[id],owner.allowRiders[id],owner.carModes[id]=nil,nil,nil
        if owner.departures then owner.departures[id]=nil end
        A.active[id]=nil
        A.journeys[id]=nil
        ProjectALife.VehicleArrivalVehicle.remove(car.vehicle)
    end
    A.plans[plan.id]=nil
    ProjectALife.DrivingLog.add("Vehicle arrival cancelled: "..tostring(reason))
end

function A.fixOn()
    return ProjectALife.Experiments~=nil and ProjectALife.Experiments.enabled("cars_day_fix")
end

function A.findSite(context,target,plan,minGap,fix)
    local Sites=ProjectALife.VehicleArrivalSites
    context.unseen=plan.backup==true
    context.skip=fix and A.refusedSites or nil
    context.minGap=minGap>0 and minGap or nil
    local site,why=Sites.find(context,target)
    if not site and context.unseen then
        context.unseen=false
        site,why=Sites.find(context,target)
    end
    if not site and minGap>0 then
        context.minGap=nil
        context.unseen=true
        site,why=Sites.find(context,target)
        if site then return site,why,true end
    end
    return site,why,false
end

function A.siteBegin(context,target,plan,minGap,fix)
    return {context=context,target=target,plan=plan,minGap=minGap,fix=fix,n=0}
end

function A.siteNext(job)
    local context=job.context
    if job.n==0 then
        context.unseen=job.plan.backup==true
        context.skip=job.fix and A.refusedSites or nil
        context.minGap=job.minGap>0 and job.minGap or nil
        job.n=1
        return true
    end
    if job.n==1 and not job.site and context.unseen then
        context.unseen=false
        job.n=2
        return true
    end
    if job.n<=2 and not job.site and job.minGap>0 then
        context.minGap=nil
        context.unseen=true
        job.n=3
        return true
    end
    return false
end

function A.siteAdvance(job,deadline,clock)
    local Sites=ProjectALife.VehicleArrivalSites
    while true do
        if job.find==nil then
            if not A.siteNext(job) then return true,job.site,job.why,job.n==3 and job.site~=nil end
            job.find=Sites.begin(job.context,job.target)
        end
        local done,site,why=Sites.advance(job.find,deadline,clock)
        if not done then return false end
        job.find=nil
        job.site,job.why=site,why
    end
end

function A.minGapFor(args,plan,fix)
    local guard0=ProjectALife.CarBaseGuard
    if fix and plan.natural==true and args.encounterId=="traveler" and guard0~=nil and type(guard0.spawnDistance)=="function" then
        return guard0.spawnDistance()
    end
    return 0
end

function A.presolveOn()
    local lab=ProjectALife.Experiments
    return lab~=nil and type(lab.enabled)=="function" and lab.enabled("perfc_arrival_slice")==true
end

function A.presolveBegin(player,args,requestId)
    A.presolved=nil
    if not A.presolveOn() or not A.enabled() or not A.fixOn() or player==nil then return nil end
    if args.objectiveX~=nil or args.carAnchorX~=nil or args.outpostId~=nil or args.carScript~=nil then return nil end
    if ProjectALife.HeliArrival and ProjectALife.HeliArrival.kindFor(args) then return nil end
    require "ProjectALife/Driving/ALifeVehicleArrivalSites"
    local plan={backup=args.supportRole=="backup",natural=args.origin=="director"}
    local minGap=A.minGapFor(args,plan,true)
    local context=ProjectALife.VehicleArrivalSites.context(player)
    context.staySeated=A.staySeated(args)
    local target={x=player:getX(),y=player:getY()}
    local job={requestId=requestId,player=player,plan=plan,minGap=minGap,context=context,target=target,
        search=A.siteBegin(context,target,plan,minGap,true)}
    A.presolved=job
    return job
end

function A.presolveStep(job,deadline,clock)
    if job.ready then return true end
    local done,site,why,relaxed=A.siteAdvance(job.search,deadline,clock)
    if done and site~=nil and A.passRefused(job,site) then return job.ready==true end
    if done then job.ready,job.site,job.why,job.relaxed=true,site,why,relaxed end
    return job.ready==true
end

function A.presolveTake(requestId,player,args,plan,target)
    local job=A.sliceTake(requestId)
    if job==nil then
        job=A.presolved
        A.presolved=nil
    end
    if job==nil or not job.ready or job.requestId~=requestId or job.player~=player or not A.presolveOn() then return nil end
    if not A.fixOn() or A.minGapFor(args,plan,true)~=job.minGap or plan.backup~=job.plan.backup or plan.natural~=job.plan.natural then return nil end
    if (player:getX()-job.target.x)^2+(player:getY()-job.target.y)^2>9 and not A.staleOk(job) then return nil end
    target.x,target.y=job.target.x,job.target.y
    return job
end

function A.place30On()
    local lab=ProjectALife.Experiments
    return lab~=nil and type(lab.enabled)=="function" and lab.enabled("perf30_seed_place_slice")==true
end

function A.siteClear(site,player,keep)
    local list=type(getOnlinePlayers)=="function" and getOnlinePlayers() or nil
    local n=list~=nil and list:size() or 0
    for i=0,n-1 do
        local p=list:get(i)
        if p~=nil and (p:getX()-site.x)^2+(p:getY()-site.y)^2<keep*keep then return false end
    end
    if n==0 and player~=nil and (player:getX()-site.x)^2+(player:getY()-site.y)^2<keep*keep then return false end
    return true
end

-- perf30: a sliced traveler keeps its finished search after the player moved, if the site is still clear of every player
function A.staleOk(job)
    if not A.staleSiteOk(job) then return false end
    A.slice17m.staleKept=(A.slice17m.staleKept or 0)+1
    return true
end

-- postfixb_car_stale_all: the traveler rule for every sliced car crew
function A.staleAllOn()
    local lab=ProjectALife.Experiments
    return lab~=nil and type(lab.enabled)=="function" and lab.enabled("postfixb_car_stale_all")==true
end

function A.staleSiteOk(job)
    if not A.place30On() or type(job.args)~="table" or job.args.carSlice~=true then return false end
    if job.args.encounterId~="traveler" and not A.staleAllOn() then return false end
    local site=job.site
    if site~=nil then
        if not A.siteClear(site,job.player,math.max(30,tonumber(job.minGap) or 0)) then return false end
        local Sites=ProjectALife.VehicleArrivalSites
        if Sites~=nil and type(Sites.hidden)=="function" and not Sites.hidden({unseen=true},site.x,site.y) then return false end
    end
    return true
end

A.staleCap={ms=6000}

-- postfixb_car_stale_all: a stale site that is not clear searches again (sliced) until staleCap.ms after the request
function A.staleRetry(job,now)
    if not A.staleAllOn() or not A.place30On() then return false end
    now=tonumber(now) or A.sliceClock()()
    if now-(tonumber(job.bornAt) or now)>=A.staleCap.ms then return false end
    return not A.staleSiteOk(job)
end

-- perf30: the first car of a sliced crew whose search was taken, dropped or aged is refused, never searched inside the spawn frame
function A.lapsed(args,requestId,plan)
    if not A.place30On() or args.carSlice~=true or not A.slice17On() then return false end
    if (plan.builds or 0)>1 or #plan.cars>0 or not A.sliceWasDone(requestId) then return false end
    A.slice17m.lapsed=(A.slice17m.lapsed or 0)+1
    return true
end

A.passCheck={tries=3}

-- seed_pass_precheck: a traveler whose road does not run on past the player is refused inside the sliced search, which goes on without that road
function A.passRefused(job,site)
    local lab=ProjectALife.Experiments
    if lab==nil or type(lab.enabled)~="function" or lab.enabled("seed_pass_precheck")~=true then return false end
    local args=job.args
    if type(args)~="table" or args.encounterId~="traveler" then return false end
    local Car,cars2=ProjectALife.CarActionServer,ProjectALife.Cars2
    if ProjectALife.Cars2Server==nil or Car==nil or cars2==nil or not cars2.on("cars2_destination") then return false end
    local pass,refused=Car.extendPast(ProjectALife.VehicleArrivalSites,job.context,site.route,Car.exitExtendTiles)
    if pass then return false end
    A.slice17m.passRefused=(A.slice17m.passRefused or 0)+1
    A.rememberRefused(site)
    job.passTries=(job.passTries or 0)+1
    if job.passTries>=A.passCheck.tries then
        job.ready,job.site,job.why,job.relaxed=true,nil,"No road runs on past you for a traveler: "..tostring(refused),nil
        return true
    end
    job.search=A.siteBegin(job.context,job.target,job.plan,job.minGap,true)
    return true
end

A.slice17={frameMs=8,floorMs=1,restarts=3,maxAgeMs=60000,pending="car_site_pending"}
A.slice17jobs={}
A.slice17n=0
A.slice17done={}
A.slice17m={begun=0,taken=0,restarts=0,stale=0,aged=0,dropped=0,frames=0,steps=0,workMs=0,maxFrameMs=0}

function A.slice17On()
    local lab=ProjectALife.Experiments
    return lab~=nil and type(lab.enabled)=="function" and lab.enabled("perf17_spawn_slice")==true
end

function A.sliceClock()
    local slice=ProjectALife.TickSlice
    if slice~=nil and type(slice.clock)=="function" then return slice.clock end
    return getTimestampMs
end

function A.sliceJob(requestId)
    if A.slice17n<=0 or requestId==nil then return nil end
    for _,job in ipairs(A.slice17jobs) do
        if job.requestId==requestId then return job end
    end
    return nil
end

-- same 3 tile rule as presolveTake
function A.sliceFresh(job)
    local p=job.player
    if p==nil or type(p.getX)~="function" then return false end
    return (p:getX()-job.target.x)^2+(p:getY()-job.target.y)^2<=9
end

-- true when the held caller may spawn again: no search for it, or its search is done near the player (or out of restarts)
function A.sliceReady(requestId)
    local job=A.sliceJob(requestId)
    if job==nil or job.taken then return true end
    if job.ready==true and job.restarts>=A.slice17.restarts and not A.sliceFresh(job) and A.staleRetry(job) then return false end
    return job.ready==true and (A.sliceFresh(job) or job.restarts>=A.slice17.restarts)
end

function A.sliceWasDone(requestId)
    for _,id in ipairs(A.slice17done) do
        if id==requestId then return true end
    end
    return false
end

function A.sliceMarkDone(requestId)
    local done=A.slice17done
    done[#done+1]=requestId
    if #done>8 then table.remove(done,1) end
end

-- prepare holds an opted-in crew (args.carSlice) while its first car site is searched by A.slicePump
function A.sliceHold(player,args,requestId,plan,target)
    if args.carSlice~=true or not A.slice17On() or not plan.followPlayer or player==nil then return false end
    local job=A.sliceJob(requestId)
    if job~=nil then return not A.sliceReady(requestId) end
    if A.sliceWasDone(requestId) or A.routeBlocked(plan,target)~=nil then return false end
    local saved=A.presolved
    job=A.presolveBegin(player,args,requestId)
    A.presolved=saved
    if job==nil then return false end
    job.args,job.restarts,job.bornAt=args,0,A.sliceClock()()
    A.slice17jobs[#A.slice17jobs+1]=job
    A.slice17n=#A.slice17jobs
    A.slice17m.begun=A.slice17m.begun+1
    return true
end

function A.sliceTake(requestId)
    if not A.slice17On() then return nil end
    local job=A.sliceJob(requestId)
    if job==nil or job.taken then return nil end
    job.taken=true
    A.sliceMarkDone(requestId)
    local m=A.slice17m
    m.taken=m.taken+1
    if job.ready and not A.sliceFresh(job) then m.stale=m.stale+1 end
    return job
end

function A.sliceDrop(requestId)
    local job=A.sliceJob(requestId)
    if job==nil or job.taken then return false end
    job.taken=true
    A.sliceMarkDone(requestId)
    A.slice17m.dropped=A.slice17m.dropped+1
    return true
end

-- the pump failed: the held callers spawn on the old path instead of holding again
function A.sliceReset()
    for _,job in ipairs(A.slice17jobs) do A.sliceMarkDone(job.requestId) end
    A.slice17jobs,A.slice17n={},0
end

function A.sliceRestart(job)
    local p=job.player
    job.context=ProjectALife.VehicleArrivalSites.context(p)
    job.target={x=p:getX(),y=p:getY()}
    job.minGap=A.minGapFor(job.args,job.plan,true)
    job.search=A.siteBegin(job.context,job.target,job.plan,job.minGap,true)
    job.ready,job.site,job.why,job.relaxed=nil,nil,nil,nil
    job.restarts=job.restarts+1
    A.slice17m.restarts=A.slice17m.restarts+1
end

-- one frame of the held searches: frameMs from the frame start, at least floorMs, oldest first
function A.slicePump(frameAt)
    if not A.slice17On() then
        A.slice17jobs,A.slice17n={},0
        return 0
    end
    local list,s,m=A.slice17jobs,A.slice17,A.slice17m
    local clock=A.sliceClock()
    local began=clock()
    local i=1
    while i<=#list do
        local job=list[i]
        if job.taken or began-(job.bornAt or began)>s.maxAgeMs then
            if not job.taken then
                m.aged=m.aged+1
                A.sliceMarkDone(job.requestId)
            end
            table.remove(list,i)
        else
            i=i+1
        end
    end
    A.slice17n=#list
    local deadline=math.max((tonumber(frameAt) or began)+s.frameMs,began+s.floorMs)
    local stepped=0
    for _,job in ipairs(list) do
        if job.ready and job.restarts<s.restarts and not A.sliceFresh(job) then
            A.sliceRestart(job)
        elseif job.ready and job.restarts>=s.restarts and not A.sliceFresh(job) and A.staleRetry(job,began) then
            m.staleRetries=(m.staleRetries or 0)+1
            A.sliceRestart(job)
        end
        if not job.ready then
            if stepped>0 and clock()>=deadline then break end
            A.presolveStep(job,deadline,clock)
            stepped=stepped+1
        end
    end
    if stepped>0 then
        local spent=clock()-began
        m.frames,m.steps,m.workMs=m.frames+1,m.steps+stepped,m.workMs+spent
        if spent>m.maxFrameMs then m.maxFrameMs=spent end
    end
    return stepped
end

function A.sliceQa()
    local m=A.slice17m
    return "SpawnSlice: row="..tostring(A.slice17On()).." jobs="..tostring(A.slice17n).." begun="..m.begun.." taken="..m.taken
        .." restarts="..m.restarts.." stale="..m.stale.." aged="..m.aged.." dropped="..m.dropped.." frames="..m.frames
        .." steps="..m.steps.." workMs="..m.workMs.." maxFrameMs="..m.maxFrameMs.." frameMs="..A.slice17.frameMs
end

-- #405: queued arrival site searches (switch perf16_arrival_queue).
-- A caller that can wait hands its spawn over as a continuation. The search for the
-- first car (and the second car when the crew may need one) runs a few ms per tick,
-- one job at a time in request order, on a scene built when the job reaches the head.
-- When it is done the found spots are checked again against the live players, then the
-- continuation runs and prepare() takes the result instead of searching.
A.aheadJobs={}
A.aheadMetrics={queued=0,landed=0,restarts=0,stale=0,timeouts=0,sync=0,steps=0,maxStepMs=0,maxLandMs=0,lastMs=0}
A.aheadSettings={maxJobs=6,restarts=2,timeoutMs=30000,frameMs=5,frameMaxMs=25}

function A.aheadOn()
    local lab=ProjectALife.Experiments
    return lab~=nil and type(lab.enabled)=="function" and lab.enabled("perf16_arrival_queue")==true
end

function A.targetFor(player,args,origin)
    origin=origin or {}
    local target={x=tonumber(args.carAnchorX) or tonumber(args.objectiveX) or tonumber(origin.x) or 0,
        y=tonumber(args.carAnchorY) or tonumber(args.objectiveY) or tonumber(origin.y) or 0}
    local follow=args.objectiveX==nil
    if follow and player then target.x,target.y=player:getX(),player:getY() end
    return target,follow
end

function A.siteCopy(site)
    if site==nil then return nil end
    local route={}
    for i,p in ipairs(site.route or {}) do route[i]={x=p.x,y=p.y,kind=p.kind} end
    return {x=site.x,y=site.y,z=site.z,route=route}
end

-- The cheap refusals prepare() makes before any search. When one applies the caller
-- runs at once and prepare() refuses as before, so nothing waits for nothing.
function A.aheadSkip(player,args,count,origin,scene)
    if not A.enabled() or not A.fixOn() then return true end
    if scene or args.outpostId then return true end
    if ProjectALife.HeliArrival and ProjectALife.HeliArrival.kindFor(args) then return true end
    local lock=ProjectALife.CleanupLock
    if lock and type(lock.locked)=="function" and lock.locked() then return true end
    local active,cars=0,0
    for _,plan in pairs(A.plans) do active=active+1 cars=cars+#plan.cars end
    for _ in pairs(A.active) do cars=cars+1 end
    local pursuit=args.origin=="director" and args.pursuit and ProjectALife.PursuitServer
        and ProjectALife.PursuitServer.reserved(args.pursuit) and args.pursuit or nil
    if active>=4 or cars+math.ceil((tonumber(count) or 1)/(pursuit and 2 or 4))>8 then return true end
    local target=A.targetFor(player,args,origin)
    if A.routeBlocked({encounterId=args.encounterId},target)~=nil then return true end
    return false
end

-- A crew that prepare() holds for the sliced search of perf17_spawn_slice (args.carSlice)
-- already has its road search off the spawn frame; queueing it here as well would search twice.
function A.aheadYields(player,args)
    return args.carSlice==true and A.slice17On() and args.objectiveX==nil and player~=nil
end

function A.queue(player,args,count,requestId,origin,scene,run)
    if not A.aheadOn() or type(run)~="function" or type(args)~="table" then return false end
    if A.aheadYields(player,args) then return false end
    if #A.aheadJobs>=A.aheadSettings.maxJobs then return false end
    for _,job in ipairs(A.aheadJobs) do
        if job.requestId==requestId then return false end
    end
    if A.aheadSkip(player,args,count,origin,scene) then return false end
    require "ProjectALife/Driving/ALifeVehicleArrivalSites"
    local plan={backup=args.supportRole=="backup",natural=args.origin=="director"}
    local job={requestId=requestId,player=player,args=args,count=tonumber(count) or 1,origin=origin,run=run,plan=plan,
        minGap=A.minGapFor(args,plan,true),queuedAt=getTimestampMs(),restarts=0,stage="wait",ticks=0}
    A.aheadJobs[#A.aheadJobs+1]=job
    A.aheadMetrics.queued=A.aheadMetrics.queued+1
    return true
end

function A.aheadStart(job)
    local Sites=ProjectALife.VehicleArrivalSites
    local target,follow=A.targetFor(job.player,job.args,job.origin)
    local context=Sites.context(job.player)
    context.roadMemo={}
    -- The queued search builds the route too, so it must know a seated arrival has no dismount stop.
    context.staySeated=A.staySeated(job.args)
    job.target,job.follow,job.context=target,follow,context
    job.firstDone,job.second,job.failed=nil,nil,nil
    job.skipSerial=A.refusedSerial or 0
    job.search=A.siteBegin(context,target,job.plan,job.minGap,true)
    job.stage="first"
end

-- Pursuit drive-bys and crews over two can need a second car; the search for it runs
-- on the same scene right after the first one, exactly as prepare() would run it.
function A.aheadWantsSecond(job)
    return job.count>2
end

function A.aheadStep(job,deadline,clock)
    if job.stage=="wait" then A.aheadStart(job) end
    if job.stage=="first" then
        local done,site,why,relaxed=A.siteAdvance(job.search,deadline,clock)
        if not done then return false end
        local context=job.context
        job.firstDone={site=A.siteCopy(site),why=why,relaxed=relaxed==true,unseen=context.unseen,minGap=context.minGap}
        if site~=nil and A.aheadWantsSecond(job) then
            job.search=A.siteBegin(context,job.target,job.plan,job.minGap,true)
            job.stage="second"
            if clock()>=deadline then return false end
        else
            job.search=nil
            job.stage="ready"
        end
    end
    if job.stage=="second" then
        local done,site,why,relaxed=A.siteAdvance(job.search,deadline,clock)
        if not done then return false end
        local context=job.context
        job.second={site=A.siteCopy(site),why=why,relaxed=relaxed==true,unseen=context.unseen,minGap=context.minGap}
        job.search=nil
        job.stage="ready"
    end
    return job.stage=="ready"
end

-- The spot was picked on the scene of a few ticks ago. Check it again against the
-- live players and cars (same keep-out, same sight test) before the car is placed.
function A.aheadFresh(job)
    local Sites=ProjectALife.VehicleArrivalSites
    local fresh=Sites.context(job.player)
    local function clear(found)
        if found==nil or found.site==nil then return true end
        fresh.target,fresh.unseen,fresh.minGap,fresh.skip=job.target,found.unseen,found.minGap,A.refusedSites
        fresh.reserved={}
        return Sites.space(fresh,found.site.x,found.site.y,true) and Sites.hidden(fresh,found.site.x,found.site.y)
    end
    if not clear(job.firstDone) or not clear(job.second) then return false end
    job.context.players,job.context.bodies=fresh.players,fresh.bodies
    return true
end

function A.aheadLive(job)
    local player=job.player
    if player==nil then return not job.follow end
    local ok,alive=pcall(function() return player:isDead()~=true end)
    return ok and alive==true
end

function A.aheadLand(job)
    local metrics=A.aheadMetrics
    metrics.landed=metrics.landed+1
    local first=job.firstDone and job.firstDone.site
    print("[ALIFE-CARS] arrival_search: "..tostring(job.requestId).." ticks="..tostring(job.ticks)
        .." waitMs="..tostring(getTimestampMs()-job.queuedAt).." restarts="..tostring(job.restarts)
        .." site="..(first and (math.floor(first.x)..","..math.floor(first.y)) or "none")
        .." second="..tostring(job.second~=nil).." failed="..tostring(job.failed or (job.firstDone and job.firstDone.why) or "no"))
    A.aheadCurrent=job
    local ok,err=pcall(job.run,job)
    A.aheadCurrent=nil
    if not ok then print("[ALIFE-CARS] queued arrival "..tostring(job.requestId).." failed to land: "..tostring(err)) end
end

function A.aheadClock()
    local slice=ProjectALife.TickSlice
    if slice~=nil and type(slice.clock)=="function" then return slice.clock end
    return getTimestampMs
end

function A.aheadBudgetMs()
    local slice=ProjectALife.TickSlice
    local budget=slice~=nil and type(slice.budgetMs)=="function" and tonumber(slice.budgetMs()) or 8
    return math.max(2,math.min(16,budget or 8))
end

-- Search progress runs from the per-frame OnTick (A.tick) with a small budget so a
-- search finishes in a fraction of a second; the A-Life runtime tick only runs about
-- ten times a second and would leave the spot seconds old. The runtime tick still
-- steps a job nobody stepped lately, and it is where a finished job is placed.
function A.aheadSearchTick(budgetMs)
    local job=A.aheadJobs[1]
    if job==nil or job.stage=="ready" then return 0 end
    local clock=A.aheadClock()
    local began=clock()
    local metrics=A.aheadMetrics
    if began-job.queuedAt>A.aheadSettings.timeoutMs then
        metrics.timeouts=metrics.timeouts+1
        job.failed="The arrival road search ran out of time."
        job.stage="ready"
        return 0
    end
    if not A.aheadLive(job) then
        job.failed="The player is gone; arrival cancelled."
        job.stage="ready"
        return 0
    end
    job.ticks=job.ticks+1
    job.steppedAt=began
    local ok,done=pcall(A.aheadStep,job,began+(budgetMs or A.aheadBudgetMs()),clock)
    local spent=clock()-began
    metrics.steps=metrics.steps+1
    metrics.lastMs=spent
    if spent>metrics.maxStepMs then metrics.maxStepMs=spent end
    if not ok then
        job.failed="The arrival road search failed: "..tostring(done)
        job.stage="ready"
    end
    return 1
end

-- A quarter of the time since the last frame, 5 to 25 ms: about 5 ms at the 100+ fps
-- of single player, about 25 ms on a dedicated server whose OnTick runs ~10 times a second.
function A.aheadFrameBudget(gap)
    gap=tonumber(gap) or 0
    return math.max(A.aheadSettings.frameMs,math.min(A.aheadSettings.frameMaxMs,gap*0.25))
end

function A.aheadTick()
    local jobs=A.aheadJobs
    local job=jobs[1]
    if job==nil then return 0 end
    if job.stage~="ready" then
        local clock=A.aheadClock()
        if job.steppedAt==nil or clock()-job.steppedAt>250 then A.aheadSearchTick() end
        -- The car is placed on a later tick so the search and the placement
        -- never share one tick.
        return 1
    end
    local clock=A.aheadClock()
    local began=clock()
    local metrics=A.aheadMetrics
    table.remove(jobs,1)
    if job.failed==nil then
        local ok,fresh=pcall(A.aheadFresh,job)
        if not ok or fresh~=true then
            if job.restarts<A.aheadSettings.restarts then
                job.restarts=job.restarts+1
                metrics.restarts=metrics.restarts+1
                job.stage="wait"
                table.insert(jobs,1,job)
                return 1
            end
            metrics.stale=metrics.stale+1
            job.failed="The arrival road spot stopped being clear while it was searched."
        end
    end
    A.aheadLand(job)
    local spent=clock()-began
    if spent>metrics.maxLandMs then metrics.maxLandMs=spent end
    return 1
end

function A.aheadTake(requestId,player,args,plan,target)
    local job=A.aheadCurrent
    if job==nil or job.requestId~=requestId then return nil end
    if job.player~=player or not A.fixOn() then return nil end
    if plan.backup~=job.plan.backup or plan.natural~=job.plan.natural or A.minGapFor(args,plan,true)~=job.minGap then return nil end
    if job.target~=nil and job.follow then target.x,target.y=job.target.x,job.target.y end
    return job
end

function A.aheadLine()
    local m=A.aheadMetrics
    return "[ALIFE-QA] ArrivalQueue: on="..tostring(A.aheadOn()).." waiting="..#A.aheadJobs.." queued="..m.queued
        .." landed="..m.landed.." restarts="..m.restarts.." stale="..m.stale.." timeouts="..m.timeouts
        .." sync="..m.sync.." steps="..m.steps.." maxStepMs="..m.maxStepMs.." maxLandMs="..m.maxLandMs
end

function A.rememberRefused(site)
    A.refusedSites=A.refusedSites or {}
    local list=A.refusedSites
    list[#list+1]={x=site.x,y=site.y}
    if #list>8 then table.remove(list,1) end
    A.refusedSerial=(A.refusedSerial or 0)+1
end

function A.singleCar(args,pursuit)
    if pursuit or type(args)~="table" or args.encounterId~="drive_by" then return false end
    local lab=ProjectALife.Experiments
    return lab~=nil and type(lab.enabled)=="function" and lab.enabled("cars7_driveby_single")==true
end

function A.staySeated(args)
    return args.carKeep==nil and args.origin~="director" and args.encounterId==nil and args.supportRole==nil
        and (args.kind==nil or args.kind=="squad" or args.kind=="member" or args.kind=="roster")
end

function A.encOn()
    local lab=ProjectALife.Experiments
    return lab~=nil and type(lab.enabled)=="function" and lab.enabled("perf6_horde_enc")==true
end

function A.siteOnceOn()
    local lab=ProjectALife.Experiments
    return lab~=nil and type(lab.enabled)=="function" and lab.enabled("arrival_site_once")==true
end

function A.routeKey(plan,target)
    return tostring(plan.encounterId).."@"..math.floor(target.x/8)..","..math.floor(target.y/8)
end

function A.routeBlocked(plan,target)
    local memo=A.routeFail
    if memo==nil or not A.encOn() then return nil end
    local key=A.routeKey(plan,target)
    local hit=memo[key]
    if hit==nil then return nil end
    local now=getTimestampMs()
    if now<hit.at or now-hit.at>=8000 then memo[key]=nil return nil end
    return hit.reason
end

function A.routeNote(plan,target,reason)
    if not A.encOn() or A.routeBlocked(plan,target)~=nil then return end
    A.routeFail=A.routeFail or {}
    local count=0
    for _ in pairs(A.routeFail) do count=count+1 end
    if count>=32 then A.routeFail={} end
    A.routeFail[A.routeKey(plan,target)]={at=getTimestampMs(),reason=reason}
end

function A.prepare(player,args,count,requestId,origin,scene)
    if not A.enabled(args) then
        if A.carsOff(args) then return nil,"NPC cars are switched off" end
        return nil,"NPC vehicle arrivals are disabled in A-Life vehicle settings."
    end
    if scene or args.outpostId then return nil,"By car is for mobile encounters; fixed scenes and staffed outposts arrive on foot." end
    local lock=ProjectALife.CleanupLock
    if lock and lock.refuse("vehicle") then return nil,"World cleanup is in progress." end
    local active,cars=0,0
    for _,plan in pairs(A.plans) do active=active+1 cars=cars+#plan.cars end
    for _ in pairs(A.active) do cars=cars+1 end
    if active>=4 then return nil,"Four vehicle arrivals are already preparing. Wait for a crew to depart." end
    local pursuit=args.origin=="director" and args.pursuit and ProjectALife.PursuitServer
        and ProjectALife.PursuitServer.reserved(args.pursuit) and args.pursuit or nil
    if cars+math.ceil(count/(pursuit and 2 or 4))>8 then return nil,"Eight arrival cars are already reserved or travelling. Wait for an arrival to finish." end
    require "ProjectALife/Driving/ALifeVehicleArrivalSites"
    require "ProjectALife/Driving/ALifeVehicleArrivalVehicle"
    require "ProjectALife/Driving/ALifeCarsTool"
    local script=nil
    if args.carScript~=nil then
        script=ProjectALife.CarsTool.script(args.carScript)
        if not script then return nil,"Unknown arrival car type." end
    end
    local staySeated=A.staySeated(args)
    local plan={id=requestId,player=player,cars={},slots={},assignments={},created=getTimestampMs(),
        announce=args.supportRole~="backup",script=script,keep=args.carKeep==true or staySeated,staySeated=staySeated,
        pursuit=pursuit,natural=args.origin=="director"}
    local target=A.targetFor(nil,args,origin)
    plan.target=target
    plan.encounterId=args.encounterId
    plan.factionId=args.factionId
    plan.hostile=args.hostileOverride==true
    plan.backup=args.supportRole=="backup"
    plan.followPlayer=args.objectiveX==nil
    if plan.followPlayer and player then
        target.x,target.y=player:getX(),player:getY()
    end
    if not (ProjectALife.HeliArrival and ProjectALife.HeliArrival.kindFor(args)) and A.sliceHold(player,args,requestId,plan,target) then
        return nil,A.slice17.pending
    end
    local refusal
    local V=ProjectALife.VehicleArrivalVehicle
    local factionDefault=false
    local routeRefused=false
    local aheadFailed=false
    local aircraftKind=ProjectALife.HeliArrival and ProjectALife.HeliArrival.kindFor(args)
    if plan.script==nil and not aircraftKind then
        local factionId=args.factionId
        if not factionId and type(args.profileIds)=="table" and ProjectALife.Catalog then
            local leader=ProjectALife.Catalog.npc(args.profileIds[1])
            factionId=leader and leader.general and leader.general.faction
        end
        local choice,note=V.choice(factionId,A.singleCar(args,pursuit) and count*2 or count)
        if note then ProjectALife.DrivingLog.add(note) end
        plan.color=choice.color
        if choice.script~=V.script then plan.script,factionDefault=choice.script,true end
    end
    local function build()
        local aircraft=ProjectALife.HeliArrival and ProjectALife.HeliArrival.kindFor(args)
        local pre=nil
        plan.builds=(plan.builds or 0)+1
        local ahead=nil
        if A.aheadCurrent~=nil and not aircraft then
            ahead=A.aheadTake(requestId,player,args,plan,target)
            if ahead~=nil then
                ahead.builds=(ahead.builds or 0)+1
                -- The faction-default rebuild searches a fresh scene. The queued answer
                -- still matches it unless a spot was refused in between (skip list changed).
                if ahead.builds>1 and (A.refusedSerial or 0)~=ahead.skipSerial then
                    ahead=nil
                    A.aheadMetrics.sync=A.aheadMetrics.sync+1
                end
            end
        end
        if ahead==nil and (A.presolved~=nil or A.sliceJob(requestId)~=nil) and not aircraft and plan.followPlayer and player then
            pre=A.presolveTake(requestId,player,args,plan,target)
        end
        local context=(ahead and ahead.context) or (pre and pre.context) or ProjectALife.VehicleArrivalSites.context(player)
        context.staySeated=plan.staySeated
        if aircraft then
            local entry,why=ProjectALife.HeliArrival.prepare(plan,context,target,count,requestId,aircraft)
            if entry==nil then refusal=tostring(why) end
            return
        end
        local assigned=0
        plan.crewCap=nil
        local blocked=not aircraft and A.routeBlocked(plan,target) or nil
        if blocked~=nil then routeRefused=true refusal=blocked return end
        if ahead~=nil and ahead.failed~=nil then routeRefused=true aheadFailed=true refusal=ahead.failed return end
        while assigned<count do
            if #plan.cars>=1 and A.singleCar(args,pursuit) then plan.crewCap=assigned break end
            if #plan.cars>=2 then refusal="Arrival crew exceeds the usable seats in two cars." return end
            local site,why,relaxed
            local fix=A.fixOn()
            local minGap=0
            minGap=A.minGapFor(args,plan,fix)
            local queued=fix and ahead~=nil and (#plan.cars==0 and ahead.firstDone or #plan.cars==1 and ahead.second) or nil
            if queued then
                site,why,relaxed=A.siteCopy(queued.site),queued.why,queued.relaxed==true
            elseif fix and pre~=nil then
                site,why,relaxed=pre.site,pre.why,pre.relaxed==true
                pre=nil
            elseif fix and A.lapsed(args,requestId,plan) then
                refusal="car_site_lapsed" plan.siteRefused=true return
            elseif fix then
                if ahead~=nil then A.aheadMetrics.sync=A.aheadMetrics.sync+1 end
                site,why,relaxed=A.findSite(context,target,plan,minGap,true)
            else
                context.unseen=plan.backup==true
                site,why=ProjectALife.VehicleArrivalSites.find(context,target)
                if not site and context.unseen then
                    context.unseen=false
                    site,why=ProjectALife.VehicleArrivalSites.find(context,target)
                end
            end
            if not site then routeRefused=true refusal=tostring(why) return end
            local gap=A.siteGap(site,target)
            ProjectALife.DrivingLog.add(string.format("Arrival site: car appears at %.0f,%.0f, %.0f tiles from %.0f,%.0f; route %d points.",
                site.x,site.y,gap,target.x,target.y,#site.route))
            if fix and minGap>0 then
                local near=1e9
                for _,p in ipairs(context.players) do near=math.min(near,math.sqrt((p.x-site.x)^2+(p.y-site.y)^2)) end
                ProjectALife.DrivingLog.add(string.format("Arrival distance: %.0f tiles from the nearest player, minimum %d%s.",near,minGap,relaxed and " (relaxed, site out of sight)" or ""))
            end
            if gap<A.minSiteTiles then refusal="The arrival car would appear "..math.floor(gap).." tiles from you." plan.siteRefused=true return end
            if args.encounterId=="drive_by" and ProjectALife.CarActionServer then
                local Car=ProjectALife.CarActionServer
                local pass,refused=Car.extendPast(ProjectALife.VehicleArrivalSites,context,site.route,Car.exitExtendTiles)
                if not pass then routeRefused=true refusal="No road runs past you for a drive-by: "..tostring(refused) return end
                site.route=pass
                local weave=ProjectALife.CarActionServer.driveByWeave()
                if weave>0 then site.route=ProjectALife.CarActionServer.weaveRoute(ProjectALife.VehicleArrivalSites,context,site.route,target,weave) end
                plan.carAction="drive_by"
            end
            if args.encounterId=="pull_up" and ProjectALife.CarActionServer then
                local beside=ProjectALife.CarActionServer.besideRoute(ProjectALife.VehicleArrivalSites,context,site.route,target)
                if beside then site.route=beside end
                plan.carAction="pull_up"
            end
            if args.encounterId=="traveler" and ProjectALife.Cars2Server and ProjectALife.CarActionServer and ProjectALife.Cars2.on("cars2_destination") then
                local Car=ProjectALife.CarActionServer
                local pass,refused=Car.extendPast(ProjectALife.VehicleArrivalSites,context,site.route,Car.exitExtendTiles)
                if not pass then routeRefused=true refusal="No road runs on past you for a traveler: "..tostring(refused) return end
                site.route=pass
                plan.cars2=true
                plan.keep=true
            end
            local spawnGuard=ProjectALife.CarBaseGuard
            if plan.natural==true and spawnGuard~=nil and type(spawnGuard.spawnRefusal)=="function" and not (fix and relaxed) then
                local seen=spawnGuard.spawnRefusal(site.x,site.y,args.encounterId=="traveler" and "ambient" or "event")
                if seen~=nil then
                    if fix then A.rememberRefused(site) end
                    refusal="The arrival car would appear too close to a player ("..seen..")." plan.siteRefused=true return
                end
            end
            local guard=ProjectALife.CarBaseGuard
            if guard~=nil and guard.on() then
                if guard.refuses(site.x,site.y) then refusal="The arrival car would appear inside a player base keep-out." plan.siteRefused=true return end
                if plan.carAction=="drive_by" or plan.cars2==true then
                    if guard.routeEnters(site.route) then guard.metrics.passRefused=guard.metrics.passRefused+1 refusal="The arrival road runs through a player base." plan.siteRefused=true return end
                else
                    local trimmed,cut=guard.trimRoute(site.route,site.x,site.y)
                    if cut then
                        if #trimmed==0 then refusal="The arrival car could not stop outside the player base keep-out." plan.siteRefused=true return end
                        site.route=trimmed
                        ProjectALife.DrivingLog.add("Arrival route stops outside the base keep-out after "..#trimmed.." points.")
                    end
                end
            end
            local vehicle,seats=V.create(site,requestId,plan.script,plan.color)
            if not vehicle then refusal=tostring(seats) return end
            local car={vehicle=vehicle,site=site,crew={},held={}}
            plan.cars[#plan.cars+1]=car
            if pursuit and #seats<2 then refusal="A pursuit car needs a driver and a gunner seat." return end
            for index,seat in ipairs(seats) do
                if assigned>=count then break end
                if pursuit and index>2 then break end
                assigned=assigned+1
                local door=ProjectALife.DrivingEntry.point(vehicle,seat)
                plan.slots[assigned]={x=door.x,y=door.y,z=0}
                plan.assignments[assigned]={car=car,seat=seat}
            end
        end
    end
    plan.siteRefused=nil
    local ok,reason=pcall(build)
    if ok and refusal~=nil then ok,reason=false,refusal end
    if not ok and factionDefault and not (routeRefused and A.encOn()) and not (plan.siteRefused==true and A.siteOnceOn()) then
        ProjectALife.DrivingLog.add("Faction vehicle "..tostring(plan.script).." could not carry the crew ("..tostring(reason).."); using "..V.script..".")
        for _,car in ipairs(plan.cars) do V.remove(car.vehicle) end
        plan.cars,plan.slots,plan.assignments={},{},{}
        plan.script,refusal=nil,nil
        ok,reason=pcall(build)
        if ok and refusal~=nil then ok,reason=false,refusal end
    end
    if not ok then
        if routeRefused and not aircraftKind and not aheadFailed then A.routeNote(plan,target,tostring(reason)) end
        A.cancel(plan,reason) return nil,tostring(reason)
    end
    A.plans[requestId]=plan
    return plan
end

function A.noteSpawn(plan,index,uid,npc,stage,reason,profileId)
    local assignment=plan and plan.assignments[index]
    if not assignment or stage~="created" and stage~="seated" and stage~="failed" then return end
    assignment.noted=assignment.noted or {}
    if assignment.noted[stage] then return end
    assignment.noted[stage]=true
    if stage=="failed" and string.sub(tostring(plan.id),1,12)=="trafficseed:" then
        local lab=ProjectALife.Experiments
        if lab~=nil and lab.enabled("perfd_seed_log_throttle") then
            local now=type(getTimestampMs)=="function" and getTimestampMs() or 0
            if A.seedFailLogAt~=nil and now-A.seedFailLogAt<30000 then
                A.seedFailQuiet=(A.seedFailQuiet or 0)+1
                return
            end
            A.seedFailLogAt=now
        end
    end
    local function read(object,name)
        if not object then return nil end
        local ok,value=pcall(function() return object[name](object) end)
        if ok then return value end
        return nil
    end
    local actor=uid and ProjectALife.ActorRegistry.read(uid)
    local data=read(npc,"getModData")
    local car=read(npc,"getVehicle")
    local attacker=read(npc,"getAttackedBy")
    local fields={"Arrival NPC "..stage,"request="..tostring(plan.id),"uid="..tostring(uid),
        "profile="..tostring(profileId or actor and actor.profileId),
        "faction="..tostring(actor and actor.factionId),"car="..tostring(assignment.car.vehicle:getId()),
        "seat="..tostring(assignment.seat),"health="..tostring(read(npc,"getHealth")),
        "dead="..tostring(read(npc,"isDead")),"killDone="..tostring(read(npc,"isOnKillDone")),
        "deathDone="..tostring(read(npc,"isOnDeathDone")),"grappleCorpse="..tostring(read(npc,"isReanimatedForGrappleOnly")),
        "bodyUid="..tostring(data and data.ProjectALifeUID),"corpseOf="..tostring(data and data.ProjectALifeCorpseOf),
        "onlineId="..tostring(read(npc,"getOnlineID")),"inCar="..tostring(read(car,"getId")),
        "x="..tostring(read(npc,"getX")),"y="..tostring(read(npc,"getY")),"z="..tostring(read(npc,"getZ")),
        "attacker="..tostring(attacker),"hit="..tostring(read(npc,"getHitReaction")),
        "reason="..tostring(reason or "none"):gsub("[\r\n]"," "):sub(1,160)}
    ProjectALife.DrivingLog.add(table.concat(fields," | "))
end

function A.actorReady(plan,index,uid)
    if A.plans[plan.id]~=plan then return false,"Vehicle arrival was cancelled." end
    local D=ProjectALife.DrivingDemo
    local actor=ProjectALife.ActorRegistry.read(uid)
    local npc=actor and D.findNpc(uid,actor.generation)
    if not npc or npc:isDead() then return false,"Arrival NPC body is not ready." end
    local assignment=plan.assignments[index]
    if not assignment then return false,"Arrival seat assignment is missing." end
    local car,seat=assignment.car,assignment.seat
    ProjectALife.DrivingFleet.checkVehicle(A.owner(),car.vehicle:getId(),car.vehicle)
    if seat==0 and not plan.aircraft then
        local keys=require "ProjectALife/Driving/ALifeVehicleArrivalKeys"
        local granted,reason=keys.grant(car.vehicle,npc,actor)
        if not granted then return false,reason end
    end
    local member={npc=npc,uid=uid,generation=actor.generation,vehicle=car.vehicle,seat=seat,phase="seated",riders={}}
    car.held[#car.held+1]=member
    local ok,reason=pcall(function() D.hold(member) ProjectALife.DrivingBoarding.seat(member) end)
    if not ok then return false,tostring(reason) end
    local spec={uid=uid,generation=actor.generation,seat=seat}
    ProjectALife.DrivingFleet.name(spec,npc)
    car.crew[#car.crew+1]=spec
    local arrivalCar=ProjectALife.VehicleArrivalVehicle
    if arrivalCar and type(arrivalCar.noteCrew)=="function" then arrivalCar.noteCrew(car.vehicle,uid) end
    if isServer() and not plan.aircraft then
        local owner=A.owner()
        local id=car.vehicle:getId()
        local previous=owner.bindings[id]
        owner.bindings[id]={vehicleId=id,crew=car.crew,revision=(previous and previous.revision or 0)+1,
            arrivalPreparing=true,status="Crew spawning into reserved seats."}
        ProjectALife.DrivingFleet.rememberVehicle(owner.bindings[id],car.vehicle)
        ProjectALife.DrivingMultiplayer.broadcastAt=0
    end
    return true
end

function A.start(plan)
    if A.plans[plan.id]~=plan then return false,plan.cancelled or "Arrival expired." end
    if plan.aircraft and ProjectALife.HeliArrival then
        local started,why=ProjectALife.HeliArrival.start(plan)
        if not started then A.cancel(plan,why) return false,why end
        A.plans[plan.id]=nil
        ProjectALife.DrivingLog.add("Helicopter arrival ready: crew aboard, flight "..tostring(plan.flightId)..".")
        return true
    end
    local owner=A.owner()
    local D,L,T=ProjectALife.DrivingDemo,ProjectALife.DrivingLifecycle,ProjectALife.DrivingTuning
    local failed
    local ok,reason=pcall(function()
        for _,car in ipairs(plan.cars) do
            table.sort(car.crew,function(a,b) return a.seat<b.seat end)
            local id,now=car.vehicle:getId(),getTimestampMs()
            local tuning=T.copy()
            if ProjectALife.CarActionServer and ProjectALife.CarActionServer.skillOn() and car.crew[1] then ProjectALife.DriverSkill.apply(tuning,ProjectALife.DriverSkill.of(car.crew[1].uid)) end
            if ProjectALife.CarsFx then ProjectALife.CarsFx.cruise(tuning,plan.carAction) end
            local route=car.site.route
            if plan.keep and not plan.staySeated then
                route={}
                for index,point in ipairs(car.site.route) do route[index]={x=point.x,y=point.y} end
            end
            local retain=plan.staySeated==true or plan.keep==true and not plan.natural and plan.carAction==nil and not plan.cars2
            if type(car.vehicle.getModData)=="function" then
                car.vehicle:getModData().ProjectALifeRetainCrew=retain or nil
                if isServer() and type(car.vehicle.transmitModData)=="function" then car.vehicle:transmitModData() end
            end
            local old={player=plan.player,systemArrival=not plan.keep,retainCrew=retain,distributedCrew=isServer() and ProjectALife.DrivingMultiplayer.enabled(),tuning=tuning,speedKmh=tuning.speedKmh,cruiseSpeed=tuning.speedKmh/3.6,
                route=route,boardingDepart=true,onWaypointReached=not isServer() and owner.waypointReached or nil}
            local s,why=L.create(owner,old,car.vehicle,car.crew,L.operation("vehicle-arrival",id,now),old.route)
            if not s then failed=tostring(why) return end
            local revision=(owner.bindings[id] and owner.bindings[id].revision or 0)+1
            owner.bindings[id]={vehicleId=id,player=plan.player,crew=car.crew,revision=revision,retainCrew=retain,status="Crew arriving by car."}
            ProjectALife.DrivingFleet.rememberVehicle(owner.bindings[id],car.vehicle)
            owner.tunings[id]=tuning
            owner.allowRiders[id]=false
            owner.carModes[id]="npc"
            if plan.cars2 and ProjectALife.Cars2Server then pcall(ProjectALife.Cars2Server.adopt,id,car.crew,{x=car.vehicle:getX(),y=car.vehicle:getY()}) end
            local offline=ProjectALife.CarOffline
            if plan.natural and offline and offline.enabled() then
                local tracked,refused=offline.trackLive(car.vehicle,car.crew,tuning,{request=plan.id,encounter=plan.encounterId,
                    carAction=plan.carAction,target=plan.target,keep=plan.keep,pursuit=plan.pursuit})
                if not tracked then failed="Could not preserve the natural vehicle crew: "..tostring(refused) return end
            end
            if s.distributedCrew then ProjectALife.DrivingPassengers.begin(owner,car.vehicle,s,"board") end
            for _,member in ipairs(car.held) do L.forget(member) end
            car.held={}
            if not plan.keep then
                A.active[id]=car.vehicle
                A.journeys[id]={deadline=now+300000,player=plan.player,target=plan.target,followPlayer=plan.followPlayer,
                    carAction=plan.carAction,backup=plan.backup}
                if plan.carAction and ProjectALife.CarActionServer then
                    ProjectALife.CarActionServer.adopt(plan.carAction,id,{target={player=plan.player,x=plan.target.x,y=plan.target.y},pursuit=plan.pursuit})
                end
                if plan.carAction and ProjectALife.CarWatchdog then ProjectALife.CarWatchdog.markCar(car.vehicle,plan.carAction) end
                if plan.backup and ProjectALife.PoliceResponse then ProjectALife.PoliceResponse.backup(car.vehicle) end
            end
            if (not plan.keep or plan.staySeated) and plan.carAction~="drive_by" and not plan.backup and ProjectALife.CarReinforceServer then
                ProjectALife.CarReinforceServer.watch(id,car.crew,plan)
            end
            if isServer() then
                local record=L.suspend(owner,s,false)
                if not record then failed="Could not assign the arrival controller." return end
                record.resume,record.handoff=true,true
            else
                owner.departures[id]={revision=revision,options={route=old.route,speedKmh=tuning.speedKmh}}
                if not A.guard(car.vehicle,plan.player,"arrival") then
                    ProjectALife.DrivingLog.add("Arrival car "..tostring(id).." could not take physics authority; its drive will end at once.")
                end
            end
        end
    end)
    if ok and failed~=nil then ok,reason=false,failed end
    if not ok then A.cancel(plan,reason) return false,tostring(reason) end
    A.plans[plan.id]=nil
    if plan.announce and ProjectALife.DebugService then
        local announced,err=pcall(ProjectALife.DebugService.announceArrival,"ground",plan.cars[1].site,nil,true)
        if not announced then ProjectALife.DrivingLog.add("Vehicle arrival sound failed: "..tostring(err)) end
    end
    ProjectALife.DrivingLog.add("Vehicle arrival ready: "..#plan.cars.." car(s), seated crew and "
        ..(plan.keep and "a waypoint destination." or "a dismount destination."))
    return true
end

function A.finished(owner,s)
    local id=s.vehicle:getId()
    if A.active[id]~=s.vehicle then return end
    if ProjectALife.CarOffline then ProjectALife.CarOffline.forgetNatural(id,"arrival_complete") end
    local journey=A.journeys[id]
    local binding=owner.bindings[id]
    local contact=s.contact==true and ProjectALife.CarActionServer and ProjectALife.CarActionServer.chaseDone(id)
    local bailed=s.bail~=nil and ProjectALife.CarActionServer and ProjectALife.CarActionServer.bailed(id,s)
    if bailed and type(ProjectALife.VehicleArrivalVehicle.noteBail)=="function" then ProjectALife.VehicleArrivalVehicle.noteBail(s.vehicle) end
    if journey and journey.carAction=="drive_by" and not journey.pursuitEnded and ProjectALife.CarActionServer and not contact and not bailed then
        A.active[id]=nil
        A.journeys[id]=nil
        owner.bindings[id]=nil
        ProjectALife.CarActionServer.finishDriveBy(id,s.vehicle,binding and binding.crew or {})
        return
    end
    local driverSpec,kept
    local leave=ProjectALife.CarLeaveServer
    if A.noDriveOff() then leave=nil end
    if journey and journey.backup and binding and leave and #binding.crew>=2 and not contact and not bailed and s.vehicle:getDriver()==nil then
        for _,spec in ipairs(binding.crew) do
            if tonumber(spec.seat)==0 then driverSpec=spec end
        end
        if driverSpec then
            kept=leave.defer(id,s.vehicle,{crew={{uid=driverSpec.uid,generation=driverSpec.generation,seat=0}},mission="drop"})
            ProjectALife.DrivingLog.add("Backup car "..id..": squad dropped, driver "..(kept and "goes back to the wheel to drive off" or "stays on foot (drive-off refused)")..".")
            if not kept then driverSpec=nil end
        end
    end
    if binding then
        binding.status="Crew continuing on foot; still attached to car "..id.."."
        binding.route=ProjectALife.DrivingRoute.transfer(s.route or {}) or {}
        local target=journey and journey.target
        if journey and journey.followPlayer and journey.player then
            local ok,x,y,z=pcall(function() return journey.player:getX(),journey.player:getY(),journey.player:getZ() end)
            if ok then target={x=x,y=y,z=z} end
        end
        if bailed then
            local outcome,point=ProjectALife.CarActionServer.bailOutcome(binding,s,s.vehicle)
            if outcome=="flee" and point then target=point end
        end
        local held=journey and journey.carAction=="pull_up" and ProjectALife.CarPullUpServer
            and ProjectALife.CarPullUpServer.arrived(id,s.vehicle,binding.crew)
        if target and not held then
            local registry=ProjectALife.ActorRegistry
            for _,spec in ipairs(binding.crew) do
                local actor=spec~=driverSpec and registry.read(spec.uid) or nil
                if actor and actor.lifecycle~="dead" then
                    registry.updateTransient(actor.uid,actor.revision,function(record)
                        record.memory.arrivalObjective={x=target.x,y=target.y,z=target.z or 0,untilMs=getTimestampMs()+300000}
                    end)
                end
            end
        end
    end
    A.active[id]=nil
    A.journeys[id]=nil
    if s.vehicle:getDriver()==nil then
        s.vehicle:setHeadlightsOn(false)
        if s.vehicle:isEngineRunning() then s.vehicle:shutOff() end
        local arrival=ProjectALife.VehicleArrivalVehicle
        kept=kept or leave and leave.defer(id,s.vehicle)
        if arrival and type(arrival.park)=="function" and not kept then
            pcall(arrival.park,s.vehicle)
        end
    end
end

function A.fallback(owner,id,s,now)
    local journey=A.journeys[id]
    if not journey or now<journey.deadline or not s or not s.systemArrival or s.exitAt then return end
    if isServer() then
        if s.phase=="driving" or s.phase=="seated" then
            owner.send(s.player,"arrivalWalk",{token=s.token,trip=s.trip or 0})
        end
    else
        owner.arrivalWalk(s)
    end
end

function A.tick()
    local probe = ProjectALife.Profiler
    local mark = probe ~= nil and probe.on and probe.nowMs() or nil
    local frameAt=getTimestampMs()
    local gap=A.aheadLastFrame~=nil and frameAt-A.aheadLastFrame or 0
    A.aheadLastFrame=frameAt
    if A.aheadJobs[1]~=nil and not isClient() then pcall(A.aheadSearchTick,A.aheadFrameBudget(gap)) end
    local result = A.tickBody()
    if mark ~= nil then probe.tickSpan("car", "arrivals", mark) end
    return result
end

function A.tickBody()
    if isClient() then return end
    local now=getTimestampMs()
    if now<A.nextTick then return end
    A.nextTick=now+2000
    A.authorityRetry(now)
    for _,plan in pairs(A.plans) do
        if now-plan.created>60000 then A.cancel(plan,"NPC spawn preparation timed out.") end
    end
    if not ProjectALife.Options.carsEnabled() then
        for _,plan in pairs(A.plans) do A.cancel(plan,"NPC vehicles are switched off.") end
        for _,journey in pairs(A.journeys) do journey.deadline=0 end
    end
    local owner=A.owner()
    if not owner then return end
    for id,car in pairs(A.active) do
        if getVehicleById(id)==car then
            local s=owner.sessions[id]
            A.fallback(owner,id,s,now)
            if s and car:getHeadlightsOn()~=ProjectALife.VehicleArrivalVehicle.night() then
                car:setHeadlightsOn(ProjectALife.VehicleArrivalVehicle.night())
            end
            if not s and not (owner.sleeping and owner.sleeping[id]) then A.active[id]=nil A.journeys[id]=nil end
        end
    end
end

if Events and Events.OnTick then if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeVehicleArrivals", ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:ALifeVehicleArrivals", A.tick) or A.tick) else Events.OnTick.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:A.tick", A.tick) or A.tick) end end
A.drain={everyMs=2000,nextMs=0,runs=0}

-- vehoff_master_gate: the arrivals and doors ticks are muted while NPC cars are off; this beat ends leftover plans and journeys and opens leftover doors
function A.drainTick()
    local now=getTimestampMs()
    if now<A.drain.nextMs then return end
    A.drain.nextMs=now+A.drain.everyMs
    if isClient() or not A.carsOff(nil) then return end
    A.drain.runs=A.drain.runs+1
    A.tickBody()
    local V=ProjectALife.VehicleArrivalVehicle
    if V~=nil and type(V.doorsTick)=="function" then V.doorsTick() end
end

if Events and Events.OnTick then if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeVehicleArrivalsDrain", ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:ALifeVehicleArrivalsDrain", A.drainTick) or A.drainTick) else Events.OnTick.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:A.drainTick", A.drainTick) or A.drainTick) end end
return A
