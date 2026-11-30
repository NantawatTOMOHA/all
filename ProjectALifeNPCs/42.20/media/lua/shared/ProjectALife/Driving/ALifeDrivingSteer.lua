ProjectALife=ProjectALife or {}
local T=require "ProjectALife/Driving/ALifeDrivingTuning"
local Modes=require "ProjectALife/Driving/ALifeDrivingModes"
local Steer={minLook=6,lookTime=1,lookCap=16,sharpCurve=0.08,bendAngle=0.25,bendInto=2.5,sharpFloor=2.5,deadband=0.03,smooth=0.2,slew=1.1,
    straightKmh=25,floorKmh=12,straightCurve=0.04,straightError=0.8,persistMs=2500,hardFactor=2.5,clearFactor=0.6,cornerStep=2,yawFactor=0.9}
ProjectALife.DrivingSteer=Steer

function Steer.bendStart(n,reach)
    local path=n.path
    local from=n.projection or path[n.index]
    local h0=path[n.index].h
    local walked,x,y=0,from.x,from.y
    for i=n.index+1,n.gearEnd do
        local p=path[i]
        walked=walked+math.sqrt((p.x-x)^2+(p.y-y)^2)
        x,y=p.x,p.y
        if walked>reach then return nil end
        if math.abs(ProjectALife.DrivingRoute.wrap(p.h-h0))>Steer.bendAngle then return walked end
    end
    return nil
end

function Steer.lookahead(n,speed)
    local reach=math.max(Steer.minLook,math.min(Steer.lookCap,speed*Steer.lookTime))
    local curve=Modes.preview(n,reach)
    if curve>=Steer.sharpCurve then
        reach=math.max(Steer.sharpFloor,math.min(reach,0.9/curve))
        local start=Steer.bendStart(n,reach)
        if start then reach=math.max(Steer.sharpFloor,math.min(reach,start+Steer.bendInto)) end
    end
    return reach
end

function Steer.rate(s,target,dt,active)
    if not active then s.steerRate=nil return target end
    local previous=s.steerRate or target
    if math.abs(target)<Steer.deadband then target=0 end
    local filtered=previous+(target-previous)*math.min(1,dt/Steer.smooth)
    local step=Steer.slew*dt
    filtered=previous+math.max(-step,math.min(step,filtered-previous))
    s.steerRate=filtered
    return filtered
end

function Steer.limit(s,cruise,error)
    local magnitude=math.abs(error)
    local style=ProjectALife.DrivingStyle
    local reference=style and style.steerBase(s,cruise) or cruise
    local limit=reference/(1+magnitude*T.value(s,"steeringSlow"))
    local floor=(s.straightRun and magnitude<Steer.straightError) and Steer.straightKmh or Steer.floorKmh
    return math.max(limit,math.min(cruise,floor/3.6))
end

function Steer.deviation(s,n,distance,now)
    local limit=T.value(s,"offPathDistance")
    if distance<=limit*Steer.clearFactor then
        n.devSince,n.devActive=nil,false
    elseif distance>limit then
        n.devSince=n.devSince or now
        if distance>limit*Steer.hardFactor or now-n.devSince>=Steer.persistMs then n.devActive=true end
    end
    return n.devActive==true
end

function Steer.cornerSpeed(s,n,speed)
    local path=n.path
    local from=n.projection or path[n.index]
    local horizon=math.max(16,speed*4+speed*speed/4+6)
    local step=Steer.cornerStep
    local points={{x=from.x,y=from.y,at=0}}
    local x,y,walked,mark=from.x,from.y,0,step
    for i=n.index+1,n.gearEnd do
        local p=path[i]
        local dx,dy=p.x-x,p.y-y
        local length=math.sqrt(dx*dx+dy*dy)
        while walked+length>=mark and mark<=horizon do
            local used=mark-walked
            local f=used/length
            x,y=x+dx*f,y+dy*f
            points[#points+1]={x=x,y=y,at=mark}
            walked,mark=mark,mark+step
            dx,dy=p.x-x,p.y-y
            length=length-used
        end
        if mark>horizon then break end
        walked=walked+length
        x,y=p.x,p.y
    end
    local cornering=T.value(s,"cornering")
    local yawRate=T.value(s,"yawRate")*Steer.yawFactor
    local style=ProjectALife.DrivingStyle
    if style then cornering,yawRate=style.cornering(s,cornering),style.yawLimit(s,yawRate) end
    local best=math.huge
    for k=1,#points-2 do
        local a,b,c=points[k],points[k+1],points[k+2]
        local abx,aby,bcx,bcy=b.x-a.x,b.y-a.y,c.x-b.x,c.y-b.y
        local acx,acy=c.x-a.x,c.y-a.y
        local denominator=math.sqrt(abx*abx+aby*aby)*math.sqrt(bcx*bcx+bcy*bcy)*math.sqrt(acx*acx+acy*acy)
        local curvature=denominator>0.001 and 2*math.abs(abx*bcy-aby*bcx)/denominator or 0
        if curvature>0.01 then
            local turning=math.sqrt(cornering/curvature)
            if not s.damageCorner then turning=math.max(turning,Steer.floorKmh/3.6) end
            turning=math.min(turning,yawRate/curvature)
            best=math.min(best,math.sqrt(turning*turning+4*math.max(0,b.at-4-speed*0.3)))
        end
    end
    return best
end

return Steer
