ProjectALife=ProjectALife or {}
local M={client=setmetatable({},{__mode="k"}),server=setmetatable({},{__mode="k"})}
ProjectALife.DrivingMotion=M

function M.cache()
    return isServer() and M.server or M.client
end

function M.scratch(name)
    local vector=M[name]
    if vector==nil then vector=Vector3f.new() M[name]=vector end
    return vector
end

function M.sample(car)
    local velocity=car:getLinearVelocity(M.scratch("velocityScratch"))
    local raw=math.sqrt(velocity:x()^2+velocity:z()^2)
    local active
    if type(car.isPhysicsActive)=="function" then active=car:isPhysicsActive() end
    local native=type(car.getCurrentSpeedKmHour)=="function" and math.abs(car:getCurrentSpeedKmHour()) or nil
    local controller=type(car.getNetPlayerId)=="function" and car:getNetPlayerId() or nil
    local driver=type(car.getDriver)=="function" and car:getDriver() or nil
    local human=driver and (type(instanceof)~="function" or instanceof(driver,"IsoPlayer"))
    local unowned=active==false and controller==-1 and not human
    local cache=M.cache()
    if active~=false or native==nil or native>0.18 and not unowned then
        cache[car]=nil
        return raw,raw,native,active,0
    end
    local now=getTimestampMs()
    local x,y,z=car:getX(),car:getY(),car:getZ()
    local forward=car:getForwardVector(M.scratch("forwardScratch"))
    local fx,fy=forward:x(),forward:z()
    local sample=cache[car]
    if not sample or sample.controller~=controller or now<sample.last or now-sample.last>500
            or (x-sample.x)^2+(y-sample.y)^2>0.0004 or math.abs(z-sample.z)>0.01
            or (fx-sample.fx)^2+(fy-sample.fy)^2>0.0001 then
        sample={x=x,y=y,z=z,fx=fx,fy=fy,since=now,controller=controller}
        cache[car]=sample
    end
    sample.last=now
    local stable=now-sample.since
    local delay=native>0.18 and 2000 or 1000
    return stable>=delay and 0 or raw,raw,native,active,stable
end

function M.track(bindings)
    local cache=M.cache()
    for car in pairs(cache) do
        if getVehicleById(car:getId())~=car then cache[car]=nil end
    end
    for id in pairs(bindings or {}) do
        local car=getVehicleById(id)
        if car and (not ProjectALife.DrivingLifecycle or ProjectALife.DrivingLifecycle.loaded(car)) then M.sample(car) end
    end
end

function M.describe(car)
    local speed,raw,native,active,stable=M.sample(car)
    return string.format("speed=%.2f raw=%.2f native=%s km/h physics=%s still=%.1fs",speed*3.6,raw*3.6,
        native and string.format("%.2f",native) or "unknown",active==false and "asleep" or "active/unknown",stable/1000)
end

function M.stopIssue(car)
    local speed,raw,native,active=M.sample(car)
    if speed<=0.15 then return end
    if active==false and native and native<=0.18 then
        return "Car "..car:getId()..": checking that it has stopped. Get in car will unlock automatically."
    end
    return string.format("Car %s is moving at %.1f km/h. Wait until the car stops.",tostring(car:getId()),raw*3.6)
end

return M
