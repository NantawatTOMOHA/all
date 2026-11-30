ProjectALife = ProjectALife or {}
local Modes={}
ProjectALife.DrivingModes=Modes

function Modes.physical(hit)
    return hit~=nil and hit.reason~=nil and hit.reason~="unloaded road"
end

function Modes.preview(n,reach)
    local R=ProjectALife.DrivingRoute
    local p,q=n.path[n.index],n.path[math.min(n.gearEnd,n.index+1)]
    local length=math.sqrt((q.x-p.x)^2+(q.y-p.y)^2)
    local t=length>0.001 and math.min(1,(n.trackAlong or 0)/length) or 0
    local x,y=p.x+(q.x-p.x)*t,p.y+(q.y-p.y)*t
    local anchorX,anchorY=x,y
    local left,travelled,curve=2,0,0
    local previousHeading,previousLength,firstHeading
    local function sample(px,py)
        local dx,dy=px-anchorX,py-anchorY
        local span=math.sqrt(dx*dx+dy*dy)
        if span<0.5 then return end
        local h=math.atan2(dy,dx)
        firstHeading=firstHeading or h
        if previousHeading then
            local bend=math.abs(R.wrap(h-previousHeading))
            curve=math.max(curve,bend/math.max(1,(span+previousLength)*0.5))
        end
        previousHeading,previousLength,anchorX,anchorY=h,span,px,py
    end
    for i=n.index+1,math.min(n.gearEnd,n.index+160) do
        local point=n.path[i]
        local dx,dy=point.x-x,point.y-y
        local span=math.sqrt(dx*dx+dy*dy)
        while span>0.001 and travelled<reach do
            local step=math.min(span,left,reach-travelled)
            x,y=x+dx*step/span,y+dy*step/span
            travelled,left=travelled+step,left-step
            if left<0.001 then sample(x,y) left=2 end
            dx,dy=point.x-x,point.y-y
            span=math.sqrt(dx*dx+dy*dy)
        end
        if travelled>=reach then break end
    end
    if left<=1 then sample(x,y) end
    return curve,firstHeading
end

function Modes.choose(s,n,heading,preview,now)
    local curve,pathHeading=Modes.preview(n,math.max(6,preview))
    local error=pathHeading and math.abs(ProjectALife.DrivingRoute.wrap(pathHeading-heading)) or 0
    local reason
    if n.gearHold then reason="changing direction"
    elseif n.pathDirection==-1 then reason="reversing"
    elseif n.offPath then reason="returning to path"
    elseif n.tight then reason="narrow clearance"
    elseif Modes.physical(n.obstacle) and (n.clearDistance or math.huge)<8 then reason="close "..n.obstacle.reason
    elseif curve>=0.08 then reason="sharp bend"
    elseif error>=0.7 then reason="aligning with path" end
    if reason then
        n.driveMode,n.cruiseClearSince="precision",nil
    else
        n.cruiseClearSince=n.cruiseClearSince or now
        if not n.driveMode or now<n.cruiseClearSince or now-n.cruiseClearSince>=750 then n.driveMode="road" end
        reason=n.driveMode=="precision" and "returning to cruise" or "clear route"
    end
    n.previewCurve,n.modeAlignment,n.driveModeReason=curve,error,reason
    s.driveMode=n.driveMode=="road" and "Road cruise" or "Precision manoeuvre"
    s.driveModeReason=reason
    return curve
end

return Modes
