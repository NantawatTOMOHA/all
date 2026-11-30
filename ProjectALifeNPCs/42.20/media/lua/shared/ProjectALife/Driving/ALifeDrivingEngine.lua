require "ProjectALife/Driving/ALifeCarsFx"
require "ProjectALife/Driving/ALifeCarHullGuard"

ProjectALife = ProjectALife or {}

local Engine = {}
ProjectALife.DrivingEngine = Engine

function Engine.hasKey(npc, v)
    local inventory = npc:getInventory()
    return inventory and inventory:haveThisKeyId(v:getKeyId()) ~= nil or false
end

function Engine.check(npc, v)
    local guard = ProjectALife.CarHullGuard
    if guard then guard.observe(v) end
    local hull = ProjectALife.CarHullHealth
    local pool = hull and hull.read(v)
    if pool and pool.current <= 0 then return "Car HP is depleted; repair the car before starting it." end
    if v:isEngineRunning() then return end
    local easy = SandboxVars.VehicleEasyUse == true
    if not isClient() and not (easy or v:isKeysInIgnition() or v:isHotwired() or Engine.hasKey(npc,v)) then
        return "NPC needs the car key, a key left in the ignition, or a hotwired car."
    end
    local battery = v:getPartById("Battery")
    if not battery or not battery:getInventoryItem() or v:getBatteryCharge() <= 0.1 then return "Car battery is missing or too low." end
    if not v:isEngineWorking() then return "The engine cannot run; check engine condition and fuel." end
end

function Engine.ignite(s)
    local fx = ProjectALife.CarsFx
    if fx ~= nil and fx.quietStart(s) then return end
    s.vehicle:tryStartEngine(Engine.hasKey(s.npc,s.vehicle))
end

function Engine.start(s)
    local reason = Engine.check(s.npc, s.vehicle)
    if reason then return reason end
    if not s.vehicle:isEngineRunning() then
        Engine.ignite(s)
        s.engineRequestedAt = getTimestampMs()
        s.engineAttempts = 1
    end
end

function Engine.poll(s,now)
    if isClient() or s.vehicle:isEngineRunning() then return end
    local reason=Engine.check(s.npc,s.vehicle)
    if reason then return reason end
    if s.engineRequestedAt and now-s.engineRequestedAt>=2000 and (s.engineAttempts or 1)<4
            and not s.vehicle:isEngineStarted() then
        Engine.ignite(s)
        s.engineRequestedAt=now
        s.engineAttempts=(s.engineAttempts or 1)+1
        ProjectALife.DrivingLog.add("Car "..s.vehicle:getId()..": retrying ignition (attempt "..s.engineAttempts.."/4).")
    end
end

function Engine.park(s,reason)
    Engine.cancel(s)
    s.phase,s.entryComplete,s.seated="seated",true,true
    s.engineAt,s.localEngineAt,s.waitAt,s.ack=nil,nil,nil,nil
    s.driveAt,s.drivePending,s.boardingDepart,s.braking=nil,nil,nil,nil
    s.resumeIntent,s.targetSpeed=false,0
    s.stopRequested=true
    s.escapeUntil,s.escapeActive,s.escapeSuppressedUntil=nil,false,getTimestampMs()+10000
    s.stopReason=reason.." Crew stays in the car; route kept. Press Start drive to retry."
    s.status=s.stopReason
    ProjectALife.DrivingCrew.phase(s,"seated")
end

function Engine.shutDown(s)
    local v = s ~= nil and s.vehicle or nil
    if v == nil or isClient() then return false end
    if type(v.isEngineRunning) ~= "function" or not v:isEngineRunning() then return false end
    if type(v.getDriver) == "function" and v:getDriver() ~= nil then return false end
    if type(v.shutOff) ~= "function" then return false end
    v:shutOff()
    s.engineRequestedAt = nil
    return true
end

function Engine.cancel(s)
    if s.engineRequestedAt and not isClient() then
        s.vehicle:shutOff()
        s.engineRequestedAt = nil
    end
end

return Engine
