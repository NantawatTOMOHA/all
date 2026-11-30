ProjectALife = ProjectALife or {}
require "ProjectALife/Core/ALifeLogGate"
local T=require "ProjectALife/Driving/ALifeDrivingTuning"
local Steer=require "ProjectALife/Driving/ALifeDrivingSteer"
local Control={}
ProjectALife.DrivingControl=Control
function Control.step(s,heading,target,yawRate,vx,vy,cruise,remaining,final,braking,dt)
    local D=ProjectALife.DrivingDemo
    local fx,fy=math.cos(heading),math.sin(heading)
    local forward=vx*fx+vy*fy
    local lateral=-vx*fy+vy*fx
    local error=D.wrap(target-heading)
    local speed=cruise
    if math.abs(error)>T.value(s,"steeringThreshold") then
        local limit=Steer.limit(s,cruise,error)
        if limit<speed then speed,s.speedReason=limit,"steering correction" end
    end
    if final and remaining then
        local limit=D.straightSpeed(math.max(0,remaining-0.05),cruise,s)
        if limit<speed then speed,s.speedReason=limit,"destination braking" end
    end
    if s.reversing then speed=-math.min(speed,T.value(s,"reverseKmh")/3.6) s.speedReason="reverse manoeuvre" end
    if braking then speed=0 s.speedReason="braking" end
    local yawLimit=T.value(s,"yawRate")
    local targetRate=braking and 0 or D.clamp(error*1.2,math.min(yawLimit,math.max(0,forward)*0.22))
    if s.plannedReverse and not braking then targetRate=D.clamp(math.min(0,forward)*s.pathCurvature,yawLimit)
    elseif s.reversing and not braking then targetRate=D.clamp(error*1.2,0.25)
    elseif s.pathCurvature and not braking then targetRate=D.clamp(math.max(0,forward)*s.pathCurvature,yawLimit) end
    targetRate=Steer.rate(s,targetRate,dt,not braking and not s.reversing and not s.plannedReverse and s.pathCurvature~=nil)
    local assist=not braking and (not s.reversing or s.plannedReverse) and math.max(0,math.min(1,(5.5-math.abs(forward))/3.5)) or 0
    local gain=T.value(s,"turnGain")+assist*(T.value(s,"lowTurnGain")-T.value(s,"turnGain"))
    local limit=4+assist*4
    local rateError=targetRate-yawRate
    local integral=s.turnIntegral or 0
    local accumulate=not braking and math.abs(forward)>=0.15 and math.abs(targetRate)>=0.005
    if not accumulate or integral*targetRate<0 then integral=0 end
    if accumulate then
        local nextIntegral=D.clamp(integral+rateError*dt*(3+assist*3),3+assist*2)
        local output=rateError*gain+nextIntegral
        if math.abs(output)<=limit or output*rateError<0 then integral=nextIntegral end
    end
    s.turnIntegral=integral
    local alpha=D.clamp(rateError*gain+integral,limit)
    local boost=T.accelBoost()
    local acceleration=T.value(s,"acceleration")*boost
    if s.escapeActive then acceleration=8*boost end
    local slowing=braking or math.abs(speed)<math.abs(forward)
    local speedGain=(slowing and math.max(3,T.value(s,"speedGain")) or T.value(s,"speedGain"))*(slowing and 1 or boost)
    local speedError=speed-forward
    local driveIntegral=s.speedIntegral or 0
    local previous=s.integralTarget or 0
    local compensate=not braking and math.abs(speed)>=0.1 and math.abs(speed)<=5
    if not compensate or speed*previous<=0 or math.abs(speed)<math.abs(previous)-0.1 then driveIntegral=0 end
    if compensate then
        local bound=math.min(2,acceleration*0.5)
        local nextIntegral=D.clamp(driveIntegral+speedError*math.min(dt,0.1)*0.8,bound)
        if nextIntegral*speed<0 then nextIntegral=0 end
        local output=speedError*speedGain+nextIntegral
        if math.abs(output)<=acceleration or output*speedError<0 then driveIntegral=nextIntegral end
    end
    s.speedIntegral,s.integralTarget=driveIntegral,speed
    local along=D.clamp(speedError*speedGain+driveIntegral,braking and 4 or acceleration)
    if not braking and speed~=0 then
        local sign=speed<0 and -1 or 1
        along=sign*math.min(along*sign,math.max(0,(math.abs(speed)-forward*sign)/math.max(0.01,dt)))
    end
    s.driveAcceleration=along
    local side=D.clamp(-lateral*5+forward*yawRate,3)
    if braking then side=D.clamp(-lateral*5,4) end
    s.targetYawRate,s.headingError,s.targetSpeed=targetRate,error,speed
    return fx*along-fy*side,fy*along+fx*side,alpha
end
Control.hold={accel=0.06,alpha=0.03,skipAccel=0.005,skipAlpha=0.003,every=3,trimAccel=0.01,trimAlpha=0.012}
Control.stats={calls=0,sent=0,skipped=0,summed=0}

function Control.gate(s,ax,ay,alpha)
    local lab=ProjectALife.Experiments
    if lab==nil or lab.enabled("perferr_impulse")~=true then return true,ax,ay,alpha end
    local hold=Control.hold
    local sumX,sumY,sumA=(s.impulseAx or 0)+ax,(s.impulseAy or 0)+ay,(s.impulseAlpha or 0)+alpha
    if math.sqrt(ax*ax+ay*ay)>=hold.accel or math.abs(alpha)>=hold.alpha then
        s.impulseHold,s.impulseAx,s.impulseAy,s.impulseAlpha=0,nil,nil,nil
        return true,sumX,sumY,sumA
    end
    local count=(s.impulseHold or 0)+1
    if count<hold.every then
        s.impulseHold,s.impulseAx,s.impulseAy,s.impulseAlpha=count,sumX,sumY,sumA
        return false
    end
    s.impulseHold,s.impulseAx,s.impulseAy,s.impulseAlpha=0,nil,nil,nil
    if math.sqrt(sumX*sumX+sumY*sumY)<hold.skipAccel and math.abs(sumA)<hold.skipAlpha then return false end
    return true,sumX,sumY,sumA
end

function Control.apply(s,heading,ax,ay,alpha,impulse)
    local v=s.vehicle
    local mass=v:getFudgedMass()
    local halfWidth,halfLength=ProjectALife.DrivingRoute.dimensions(v,0.4)
    local inertia=mass*((halfWidth*2)^2+(halfLength*2)^2)/12
    local lever=math.max(1,halfLength-0.4)
    local stats=Control.stats
    stats.calls=stats.calls+1
    s.turnTorque=inertia*alpha
    local send,gx,gy,ga=Control.gate(s,ax,ay,alpha)
    if not send then stats.skipped=stats.skipped+1 return end
    if gx~=ax or gy~=ay or ga~=alpha then stats.summed=stats.summed+1 end
    stats.sent=stats.sent+1
    local quiet=ProjectALife.LogGate
    if quiet~=nil then quiet.engineQuiet() end
    local acceleration=math.sqrt(gx*gx+gy*gy)
    local lab=ProjectALife.Experiments
    local trim=lab~=nil and lab.enabled("perfheavy_impulse_trim")==true
    if not (trim and acceleration<Control.hold.trimAccel) then
        impulse(v,v:getX(),v:getY(),gx,gy,mass*acceleration/30)
    else
        stats.trimmed=(stats.trimmed or 0)+1
    end
    if trim and math.abs(ga)<Control.hold.trimAlpha then
        stats.trimmed=(stats.trimmed or 0)+1
        return
    end
    local fx,fy=math.cos(heading),math.sin(heading)
    local sign=ga<0 and -1 or 1
    local strength=inertia*math.abs(ga)/(2*lever*30)
    impulse(v,v:getX()+fx*lever,v:getY()+fy*lever,-fy*sign,fx*sign,strength)
    impulse(v,v:getX()-fx*lever,v:getY()-fy*lever,fy*sign,-fx*sign,strength)
end
return Control
