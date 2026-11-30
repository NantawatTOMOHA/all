ProjectALife=ProjectALife or {}
local T={fields={},byKey={}}
ProjectALife.DrivingTuning=T
local function field(group,key,label,default,min,max,help,plan,integer)
    local f={group=group,key=key,label=label,default=default,min=min,max=max,help=help,plan=plan,integer=integer}
    T.fields[#T.fields+1]=f T.byKey[key]=f
end
field("Motion","speedKmh","Top speed (km/h)",60,1,90,"Speed limit for this car, including escapes. Apply changes live; bends and obstacles can reduce actual speed.")
field("Motion","acceleration","Acceleration (m/s2)",6,0.5,6,"Higher values reach the requested speed more quickly. Attack escape uses 8 m/s2 within the selected top speed.")
field("Motion","speedGain","Speed response gain",6,1,6,"Higher values accelerate toward the requested speed more strongly; too high can surge. Braking retains a minimum response of 3.")
field("Motion","cornering","Cornering allowance (m/s2)",5.5,0.4,6,"Higher values allow faster bends; lower values give the chassis more time to turn.")
field("Motion","arrivalDecel","Arrival deceleration (m/s2)",2.5,0.5,2.5,"Higher values brake later at destinations and partial path ends.")
field("Motion","precisionKmh","Precision clearance speed (km/h)",12,3,18,"Speed through a clear narrow gap. Turning uses up to 60% of this value; collisions, people, reverse and stopping can reduce it further.")
field("Steering","steeringSlow","Steering slowdown multiplier",0.7,0,4,"Lower values retain more speed during heading corrections.")
field("Steering","steeringThreshold","Slowdown threshold (radians)",0.3,0.03,0.5,"Heading error above this threshold activates steering slowdown.")
field("Steering","lookMin","Minimum lookahead (tiles)",1.6,1,4,"Nearby steering target at low speed; smaller follows tighter curves.")
field("Steering","lookMax","Bend lookahead limit (tiles)",4,4,12,"Steering preview around bends. Open straight roads can use the longer road preview below.")
field("Steering","roadLookTime","Open-road preview (seconds)",0.8,0,1.5,"Extra speed-based preview on gentle paths. Zero keeps the bend lookahead at all speeds.")
field("Steering","roadLookMax","Open-road preview limit (tiles)",16,4,24,"Maximum preview on clear gentle paths. Tight bends, reversing and narrow gaps keep the shorter target.")
field("Steering","offPathDistance","Off-path threshold (tiles)",3,1,6,"Distance from the path that triggers replanning and recovery speed.")
field("Steering","returnKmh","Return-to-path speed (km/h)",12,1,12,"Speed cap while returning to the planned path; lower values give more steering time.")
field("Steering","yawRate","Maximum turning rate (rad/s)",0.65,0.2,0.8,"Upper requested rotation rate; the chassis still needs to follow it.")
field("Steering","turnGain","Normal turning feedback gain",10,3,16,"Higher values push harder toward the requested turning rate.")
field("Steering","lowTurnGain","Low-speed turning feedback gain",18,7,24,"Extra turning response at low speed; too high may oscillate.")
field("Pathfinding","turnRadius","Minimum turn radius (tiles)",2.5,2.5,12,"Smaller permits tighter junction turns. Tight bends still reduce speed to let the car follow.",true)
field("Pathfinding","waypointRadius","Waypoint reach radius (tiles)",5,1,10,"A route point clears within this distance. Dismount points still stop the car before the crew gets out.",true)
field("Pathfinding","pavedCost","Paved surface cost",1,1,4,"Road cost stays 1. Larger values prefer road tiles over other pavement.",true)
field("Pathfinding","offroadCost","Off-road cost",10,1,15,"Larger values avoid grass more strongly; checked verge detours remain possible.",true)
field("Pathfinding","horizon","Minimum planning horizon (tiles)",48,20,80,"Planning range grows with speed between this minimum and the maximum.",true)
field("Pathfinding","maxHorizon","Maximum planning horizon (tiles)",190,80,240,"Only loaded collision data can be searched, regardless of this value.",true)
field("Pathfinding","maxNodes","Search node limit",6000,1000,12000,"Higher values can solve harder routes but use more memory and CPU.",true,true)
field("Pathfinding","nodesPerTick","Expansions per update",32,8,64,"Search work per car per update, also bounded by the time budget.",true,true)
field("Pathfinding","searchBudgetMs","Search time budget (ms)",4,2,8,"Soft budget per car per update; multiple cars multiply the work.",true,true)
field("Pathfinding","partialMs","Partial-path delay (ms)",1000,500,3000,"Lower values return usable segments sooner, possibly with more path-end braking.",true,true)
field("Pathfinding","maxSearchMs","Search timeout (ms)",6000,2000,10000,"Maximum search duration before returning a partial path or retrying.",true,true)
field("Pathfinding","retryMs","Failed-search retry (ms)",250,250,3000,"Lower values react sooner when a blockage changes.",false,true)
field("Obstacles / recovery","bodyPadding","Vehicle body padding (tiles)",0.05,0.05,0.6,"Collision margin around each vehicle. Smaller values permit closer passes.",true)
field("Obstacles / recovery","plannerPadding","Extra planner clearance (tiles)",0.1,0,0.75,"Additional margin on the driven car during path search.",true)
field("Obstacles / recovery","scanMs","Obstacle scan interval (ms)",75,75,500,"Lower values refresh obstacle and bend checks more often.",false,true)
field("Obstacles / recovery","reverseDelay","Blocked delay before reverse (ms)",250,250,2000,"Delay after stopping for an eligible blocker and finding clear space behind.",false,true)
field("Obstacles / recovery","reverseRetryMs","Delay between reverse attempts (ms)",1500,500,6000,"Give forward replanning time before backing up again at the same blockage.",false,true)
field("Obstacles / recovery","reverseDistance","Maximum reverse distance (tiles)",5,2,8,"Reverse distance is shortened by rear obstacles.")
field("Obstacles / recovery","reverseKmh","Reverse speed (km/h)",7,1,12,"Maximum reverse speed, still reduced for rear clearance and stopping.")

function T.option(key,fallback,min,max)
    local vars=type(SandboxVars)=="table" and SandboxVars.ALife or nil
    local value=type(vars)=="table" and tonumber(vars[key]) or nil
    if value==nil or value~=value then value=fallback end
    return math.max(min,math.min(max,value))
end

function T.cruiseKmh()
    return T.option("Car_CruiseKmh",60,20,90)
end

function T.accelBoost()
    return T.option("Car_AccelBoost",150,100,300)/100
end

function T.default(f)
    local c5=ProjectALife.Cars5
    if c5 then
        local value=c5.tuningDefault(f.key)
        if value~=nil then return value end
    end
    if f.key=="speedKmh" then
        local style=ProjectALife.DrivingStyle
        if style then return style.scaleKmh(T.cruiseKmh(),style.baseId()) end
        return T.cruiseKmh()
    end
    return f.default
end

function T.copy(values)
    local out={}
    for _,f in ipairs(T.fields) do out[f.key]=values and values[f.key] or T.default(f) end
    return out
end

function T.value(s,key,fallback)
    local value=s and s.tuning and s.tuning[key]
    if value~=nil then
        if key=="cornering" and s.damageCorner then return value*s.damageCorner end
        return value
    end
    if fallback~=nil then return fallback end
    return T.default(T.byKey[key])
end

function T.maxOf(f)
    local fx=ProjectALife.CarsFx
    if fx and f.key=="speedKmh" then return fx.ceiling(f.max) end
    return f.max
end

function T.validate(values)
    if type(values)~="table" then return nil,"Missing tuning values." end
    for key in pairs(values) do if not T.byKey[key] and key~="reverseAttempts" then return nil,"Unknown tuning setting: "..tostring(key) end end
    local out={}
    for _,f in ipairs(T.fields) do
        local n=values[f.key]
        local top=T.maxOf(f)
        if type(n)~="number" or n~=n or n<f.min or n>top or f.integer and n~=math.floor(n) then
            return nil,f.label..": enter "..f.min.." to "..top..(f.integer and " (whole numbers)." or "."),f.key
        end
        out[f.key]=n
    end
    for _,pair in ipairs({{"lookMin","lookMax"},{"turnGain","lowTurnGain"},{"pavedCost","offroadCost"},{"horizon","maxHorizon"},{"partialMs","maxSearchMs"}}) do
        if out[pair[1]]>out[pair[2]] then return nil,T.byKey[pair[2]].label.." must be at least "..T.byKey[pair[1]].label..".",pair[2] end
    end
    return out
end

function T.apply(s,values)
    local replan=false
    for _,f in ipairs(T.fields) do if f.plan and T.value(s,f.key)~=values[f.key] then replan=true end end
    local oldSpeed=s.cruiseSpeed or (s.speedKmh or T.cruiseKmh())/3.6
    s.tuning=T.copy(values)
    s.speedKmh,s.cruiseSpeed=values.speedKmh,values.speedKmh/3.6
    s.speedGuard=math.max(s.speedGuard or 0,oldSpeed,s.cruiseSpeed)
    s.turnIntegral=0
    s.timeout=math.max(s.timeout or 0,ProjectALife.DrivingRoute.timeBudget(s.routeLength or 0,s.speedKmh))
    local n=s.navigation
    if n then
        n.scanAt,n.retryAt=0,0
        if replan then
            s.navigation={retryAt=0,index=1,reverse=n.reverse,reverseCount=n.reverseCount,lastReverseObstacle=n.lastReverseObstacle,
                reverseTotal=n.reverseTotal,reverseEnd=n.reverseEnd,reverseFinishedAt=n.reverseFinishedAt}
            s.detourPoints,s.detourIndex=nil,nil
            s.navigationStatus="Tuning applied; rebuilding the path with the new settings."
        end
    end
    return replan
end

function T.describe(values)
    local out={}
    for _,f in ipairs(T.fields) do out[#out+1]=f.key.."="..tostring(values[f.key]) end
    return table.concat(out,", ")
end

function T.applyRemote(s,args)
    local R=ProjectALife.DrivingRoute
    if s==nil or type(args)~="table" or s.token~=args.token or (s.trip or 0)~=args.trip
            or s.vehicle:getId()~=args.vehicleId or not R.finite(args.serial)
            or args.serial<=(s.paceSerial or 0) or s.braking or s.stopRequested or s.resumeIntent==false
            or s.bail or s.exitRequested or s.exitAt or s.detaching then return false end
    local values=T.validate(args.tuning)
    if values==nil then return false end
    s.paceSerial=args.serial
    T.apply(s,values)
    local style=ProjectALife.DrivingStyle
    if style and style.index(args.style) then s.style=args.style end
    return true
end

return T
