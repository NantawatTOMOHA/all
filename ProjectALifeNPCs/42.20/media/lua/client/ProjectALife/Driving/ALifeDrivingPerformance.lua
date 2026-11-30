ProjectALife=ProjectALife or {}
local P={duration=120000,maxCars=8,maxBytes=524288,sections={"fleet","navigation","search","plan_setup","collision","scene","control","identity","map","overview","tuning","logs","recorder"}}
ProjectALife.DrivingPerformance=P
local byteStrings=#"é"==2

function P.bytes(text)
    if byteStrings or not text:find("[^\1-\127]") then return #text end
    local bytes,i=0,1
    while i<=#text do
        local c=string.byte(text,i)
        if c>=55296 and c<=56319 and i<#text then
            local nextCode=string.byte(text,i+1)
            if nextCode>=56320 and nextCode<=57343 then bytes=bytes+4 i=i+2
            else bytes=bytes+3 i=i+1 end
        else bytes=bytes+(c>=2048 and 3 or c>=128 and 2 or 1) i=i+1 end
    end
    return bytes
end

local function clean(value)
    return tostring(value or ""):gsub("[\r\n\t,]"," "):sub(1,220)
end

local function reading(fn)
    if type(fn)~="function" then return "" end
    local ok,value=pcall(fn)
    return ok and type(value)=="number" and value==value and value or ""
end

function P.bucket(record,now)
    local index=math.min(120,math.max(1,math.floor((now-record.started)/1000)+1))
    local bucket=record.buckets[index]
    if not bucket then
        bucket={second=index-1,metrics={},ticks=0,tickMs=0,tickMax=0,hist={0,0,0,0,0,0,0,0},nodes=0,impulses=0,searches=0}
        record.buckets[index]=bucket
    end
    return bucket
end

function P.finish(record,bucket,name,began,...)
    local elapsed=math.max(0,getTimestampMs()-began)
    local metric=bucket.metrics[name]
    if not metric then metric={count=0,ms=0,max=0} bucket.metrics[name]=metric end
    metric.count,metric.ms,metric.max=metric.count+1,metric.ms+elapsed,math.max(metric.max,elapsed)
    return ...
end

function P.hook(owner,key,name,kind)
    if not owner or type(owner[key])~="function" then return end
    local original=owner[key]
    local wrapped=function(...)
        local record=P.active
        if not record then return original(...) end
        local now=getTimestampMs()
        local bucket=P.bucket(record,now)
        if kind=="scan" then
            local n=select(2,...)
            if now<(n.scanAt or 0) then return original(...) end
        end
        if kind=="begin" then bucket.searches=bucket.searches+1 end
        if kind=="impulse" then bucket.impulses=bucket.impulses+1 return original(...) end
        if kind=="expand" then
            local search=...
            local before=search.expanded or 0
            original(...)
            bucket.nodes=bucket.nodes+math.max(0,(search.expanded or 0)-before)
            return P.finish(record,bucket,name,now)
        end
        if kind=="event" then P.event(...) return original(...) end
        return P.finish(record,bucket,name,now,original(...))
    end
    owner[key]=wrapped
    P.hooks[#P.hooks+1]={owner=owner,key=key,original=original,wrapped=wrapped}
end

function P.event(text)
    local r=P.active
    if not r then return end
    r.events[#r.events+1]={ms=getTimestampMs()-r.started,text=clean(text)}
    if #r.events>80 then table.remove(r.events,1) r.droppedEvents=r.droppedEvents+1 end
end

function P.install()
    P.hooks={}
    local A=ProjectALife
    P.hook(A.DrivingNavigation,"update","navigation")
    P.hook(A.DrivingNavigation,"expand","search","expand")
    P.hook(A.DrivingNavigation,"begin","plan_setup","begin")
    P.hook(A.DrivingManeuver,"scan","collision","scan")
    P.hook(A.DrivingRoute,"scene","scene")
    P.hook(A.DrivingControl,"apply","control")
    P.hook(A.DrivingDemo,"findNpc","identity")
    P.hook(A.DrivingDemoClient,"impulse",nil,"impulse")
    P.hook(A.DrivingLog,"add",nil,"event")
    local ui=A.DrivingPanel
    if ui then
        P.hook(ui.canvas,"render","map")
        P.hook(ui,"updateOverview","overview")
        P.hook(ui,"updateTuning","tuning")
        P.hook(ui,"updateLogs","logs")
    end
end

function P.start()
    if P.active then return end
    local now=getTimestampMs()
    local core=type(getCore)=="function" and getCore()
    P.record={started=now,buckets={},cars={},carOrder={},events={},samples={},droppedEvents=0,omittedCars=0,
        version=ProjectALife.DrivingDemo.version,game=core and type(core.getVersionNumber)=="function" and core:getVersionNumber() or "unknown",
        resolution=core and core:getScreenWidth().."x"..core:getScreenHeight() or "unknown",
        client=isClient(),server=isServer(),lastSample=now-1000}
    P.active=P.record
    P.install()
    P.event("Recording started. All controlled cars; maximum 8 cars, 120 seconds, one sample per second.")
    return true
end

function P.stop(reason)
    local record=P.active
    if not record then return end
    P.event(reason or "Recording stopped manually.")
    record.finished=getTimestampMs()
    P.active=nil
    for _,hook in ipairs(P.hooks or {}) do
        if hook.owner[hook.key]==hook.wrapped then hook.owner[hook.key]=hook.original end
    end
    P.hooks={}
end

function P.sample(record,bucket,now)
    bucket.fps=reading(getAverageFPS)
    bucket.cpu=reading(getCPUTime) bucket.gpu=reading(getGPUTime)
    bucket.cpuWait=reading(getCPUWait) bucket.gpuWait=reading(getGPUWait)
    local panel=ProjectALife.DrivingPanel
    bucket.tab=panel and panel.window and panel.window:isVisible() and not panel.window.isCollapsed and panel.tab or "closed"
    local cell=getCell()
    bucket.vehicles=cell:getVehicles():size() bucket.zombies=cell:getZombieList():size()
    local sessions=ProjectALife.DrivingDemoClient.sessions or {}
    bucket.cars=0
    for id,s in pairs(sessions) do
        bucket.cars=bucket.cars+1
        local car=record.cars[id]
        if not car and #record.carOrder<P.maxCars then
            car={id=id,tuning=ProjectALife.DrivingTuning.copy(s.tuning),route={}}
            for i,p in ipairs(s.route or {}) do if i>20 then break end car.route[#car.route+1]={x=p.x,y=p.y,kind=p.kind} end
            record.cars[id]=car record.carOrder[#record.carOrder+1]=id
        end
        if car and car.second~=bucket.second then
            car.second=bucket.second
            local n=s.navigation or {}
            local search=n.search
            local obstacle=n.obstacle or n.tightObstacle
            record.samples[#record.samples+1]={bucket.second,id,s.phase,s.vehicle:getX(),s.vehicle:getY(),
                ProjectALife.DrivingDemo.speed(s.vehicle)*3.6,(s.targetSpeed or 0)*3.6,s.driveMode or "",s.speedReason or "",
                n.crossTrack or 0,n.path and #n.path or 0,n.index or 0,search and search.expanded or 0,
                search and now-search.started or 0,n.reverseTotal or 0,s.terrainWaiting and 1 or 0,#(s.route or {}),
                obstacle and obstacle.reason or "",obstacle and obstacle.x or "",obstacle and obstacle.y or "",
                n.driveStallMs or 0,s.headingError or 0,s.driveAcceleration or 0,
                search and (search.roadOnly and "paved" or "mixed") or n.roadMode or "",
                n.failedApproaches and #n.failedApproaches or 0}
        end
    end
    record.omittedCars=math.max(record.omittedCars,math.max(0,bucket.cars-P.maxCars))
end

function P.tick(fn)
    local r=P.active
    if not r then return fn() end
    local now=getTimestampMs()
    if now<r.started or now-r.started>=P.duration then P.stop("Recording completed; duration limit reached.") return fn() end
    local bucket=P.bucket(r,now)
    if r.lastTick then
        local dt=math.max(0,now-r.lastTick)
        bucket.ticks=bucket.ticks+1 bucket.tickMs=bucket.tickMs+dt bucket.tickMax=math.max(bucket.tickMax,dt)
        local bin=dt<=4 and 1 or dt<=8 and 2 or dt<=17 and 3 or dt<=34 and 4 or dt<=50 and 5 or dt<=100 and 6 or dt<=250 and 7 or 8
        bucket.hist[bin]=bucket.hist[bin]+1
    end
    r.lastTick=now
    P.finish(r,bucket,"fleet",now,fn())
    if now-r.lastSample>=1000 then
        r.lastSample=now
        local began=getTimestampMs()
        local ok,err=pcall(P.sample,r,bucket,now)
        P.finish(r,bucket,"recorder",began)
        if not ok then P.event("Sampler error: "..tostring(err)) end
    end
end

function P.report()
    local r=P.record
    if not r then return nil,"Record a drive first." end
    local lines,bytes={},0
    local function add(line,footer)
        local length=P.bytes(line)+1
        if bytes+length>P.maxBytes-(footer and 0 or 80) then return false end
        lines[#lines+1]=line bytes=bytes+length return true
    end
    local function row(values)
        local out={}
        for i,value in ipairs(values) do out[i]=type(value)=="number" and string.format("%.3f",value) or clean(value) end
        return add(table.concat(out,","))
    end
    add("A-Life driving performance report | lab="..r.version.." | game="..r.game)
    add("Client="..tostring(r.client).." server="..tostring(r.server).." resolution="..r.resolution.." started="..r.started)
    add("Duration seconds="..string.format("%.1f",((r.finished or getTimestampMs())-r.started)/1000).." omitted cars="..r.omittedCars.." older events dropped="..r.droppedEvents)
    add("TIMING: milliseconds, integer clock resolution. Nested section totals overlap; do not add them. Fleet includes navigation; collision/search include scene. Zero may mean under clock resolution.")
    add("FPS/CPU/GPU are game-provided readings. Tick intervals measure Lua updates, not render frame times. This capture cannot attribute native engine, GC or host-server cost.")
    add("REPORT BOUNDS: 120 seconds; 8 cars; 80 recent events; 512 KiB. No continuous disk writes, network upload or forced garbage collection.")
    add("BUCKETS: second,fps,cpu_ms,gpu_ms,cpu_wait_ms,gpu_wait_ms,ticks,mean_tick_ms,max_tick_ms,over50ms,active_cars,loaded_cars,loaded_zombies,tab,new_searches,nodes,impulses,gap_le4,gap_le8,gap_le17,gap_le34,gap_le50,gap_le100,gap_le250,gap_gt250")
    for i=1,120 do
        local b=r.buckets[i]
        if b then
            row({b.second,b.fps or "",b.cpu or "",b.gpu or "",b.cpuWait or "",b.gpuWait or "",b.ticks,b.ticks>0 and b.tickMs/b.ticks or 0,b.tickMax,b.hist[6]+b.hist[7]+b.hist[8],b.cars or "",b.vehicles or "",b.zombies or "",b.tab or "",b.searches,b.nodes,b.impulses,b.hist[1],b.hist[2],b.hist[3],b.hist[4],b.hist[5],b.hist[6],b.hist[7],b.hist[8]})
        end
    end
    add("SECTIONS: second,name,calls,total_ms,max_call_ms")
    for i=1,120 do
        local b=r.buckets[i]
        if b then for _,name in ipairs(P.sections) do local m=b.metrics[name] if m then row({b.second,name,m.count,m.ms,m.max}) end end end
    end
    add("CARS: initial route and tuning; positions are game coordinates")
    for _,id in ipairs(r.carOrder) do
        local car=r.cars[id]
        add("Car "..id)
        for _,f in ipairs(ProjectALife.DrivingTuning.fields) do add(f.key.."="..tostring(car.tuning[f.key])) end
        for _,p in ipairs(car.route) do row({"point",p.x,p.y,p.kind or "drive"}) end
    end
    add("SAMPLES: second,car,phase,x,y,actual_kmh,target_kmh,mode,speed_reason,cross_track,path_points,path_index,search_nodes,search_age_ms,reverses,terrain_wait,waypoints,blocker,blocker_x,blocker_y,stall_ms,heading_error,acceleration,surface_mode,failed_approaches")
    for _,sample in ipairs(r.samples) do if not row(sample) then add("TRUNCATED: export size limit reached.",true) break end end
    add("EVENTS: elapsed_ms,message (most recent 80)")
    for _,event in ipairs(r.events) do if not row({event.ms,event.text}) then break end end
    add("END REPORT",true)
    return table.concat(lines,"\n").."\n"
end

function P.export()
    if P.active then return nil,"Stop the recording before exporting." end
    local report,err=P.report()
    if not report then return nil,err end
    local file="alife_driving_perf_"..tostring(P.record.started)..".txt"
    local writer,reader
    local ok,reason=pcall(function()
        writer=getFileWriter(file,true,false)
        if not writer then error("File writer unavailable") end
        writer:write(report) writer:close() writer=nil
        reader=getFileReader(file,false)
        if not reader then error("Could not verify saved report") end
        local parts,total={},0
        while true do
            local line=reader:readLine()
            if line==nil then break end
            total=total+P.bytes(line)+1
            if total>P.maxBytes then error("Saved report exceeds size limit") end
            parts[#parts+1]=line
        end
        reader:close() reader=nil
        if table.concat(parts,"\n").."\n"~=report then error("Saved report verification failed") end
    end)
    if writer then pcall(function() writer:close() end) end
    if reader then pcall(function() reader:close() end) end
    if not ok then return nil,"Could not export report: "..clean(reason) end
    P.record.file=file P.record.bytes=P.bytes(report)
    return file
end

return P
