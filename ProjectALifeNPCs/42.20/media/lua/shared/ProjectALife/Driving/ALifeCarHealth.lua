require "ProjectALife/Driving/ALifeCarCombatHealth"
require "ProjectALife/Driving/ALifeCarDamage"
require "ProjectALife/Driving/ALifeCarBreakdown"
require "ProjectALife/Driving/ALifeCarHullHealth"
require "ProjectALife/Driving/ALifeCarHullGuard"
require "ProjectALife/Driving/ALifeDrivingBlockade"

ProjectALife = ProjectALife or {}
local Health = {}
ProjectALife.CarHealth = Health

function Health.condition(car)
    if not car or type(car.getPartById) ~= "function" then return nil end
    local part = car:getPartById("Engine")
    if not part or type(part.getCondition) ~= "function" then return nil end
    local value = tonumber(part:getCondition())
    if not value or value ~= value or math.abs(value) == math.huge then return nil end
    return math.max(0, math.min(100, value))
end

function Health.critical(condition)
    if condition == nil then return false end
    return condition <= 0 or ProjectALife.CarDamage.enabled() and condition < ProjectALife.CarDamage.settings.engineCritical
end

function Health.exhaust(car)
    if isClient() or not ProjectALife.CarCombatHealth.loaded(car) then return false end
    local pool = ProjectALife.CarHullHealth.read(car)
    if not pool or pool.current > 0 then return false end
    local part = car:getPartById("Engine")
    if not part then return false end
    local breakdown = ProjectALife.CarBreakdown
    if breakdown and type(breakdown.mark) == "function" then pcall(breakdown.mark, car) end
    if type(car.isEngineRunning) == "function" and car:isEngineRunning() then
        local stopped = type(car.engineDoShuttingDown) == "function"
            and pcall(car.engineDoShuttingDown, car, "VehicleEngineFailureDamage")
        if not stopped and type(car.shutOff) == "function" then car:shutOff() end
    end
    if part:getCondition() ~= 0 then part:setCondition(0) car:transmitPartCondition(part) end
    return true
end

function Health.repaired(car)
    if isClient() or not ProjectALife.CarCombatHealth.loaded(car) then return false end
    local pool = ProjectALife.CarHullHealth.read(car)
    if not pool or pool.current <= 0 then return false end
    local part = car:getPartById("Engine")
    if not part then return false end
    if part:getCondition() ~= 100 then part:setCondition(100) car:transmitPartCondition(part) end
    -- An explicit repair is a full repair: the condition saved from before NPC driving no longer applies.
    ProjectALife.CarHullGuard.forget(car)
    if ProjectALife.CarBreakdown then ProjectALife.CarBreakdown.clear(car) end
    return true
end

function Health.hold(s)
    if s.engineBail then s.route, s.waypoint = s.engineBail.route, s.engineBail.waypoint end
    s.braking, s.stopRequested, s.resumeIntent, s.exitRequested = true, true, false, true
    s.boardingDepart, s.reloadResume, s.resumeAfterHandoff = nil, false, nil
    s.engineRequestedAt = nil
    s.escapeUntil, s.escapeActive, s.targetSpeed = nil, false, 0
    s.ram, s.ramCap, s.reversing, s.plannedReverse = nil, nil, nil, nil
    s.finishReason, s.stopReason = "Engine disabled; crew continuing on foot.", "Engine disabled; stopping for the crew to get out."
    if s.phase == "starting" or s.phase == "readywait" and s.manual then
        s.phase, s.entryComplete, s.seated = "seated", true, true
        if ProjectALife.DrivingCrew then ProjectALife.DrivingCrew.phase(s, "seated") end
    end
end

function Health.disable(owner, s, condition, now, sleeping)
    local car, id = s.vehicle, s.vehicle:getId()
    local authority = not isClient()
    if authority then Health.exhaust(car) end
    if not s.engineBail then
        local attack = ProjectALife.CarAttackServer
        if authority and attack and attack.records[id] then attack.cancel(owner, id, "engine disabled", true) end
        ProjectALife.DrivingBlockade.dismount(s, "damage_engine", "damage", now)
        if authority then
            local actions = ProjectALife.CarActionServer
            local record = actions and actions.records[id]
            if record and record.fireRows and ProjectALife.CarFireServer then ProjectALife.CarFireServer.settleRows(record.fireRows, now, true) end
            if actions then actions.bailed(id, s) end
            local arrivals = ProjectALife.VehicleArrivals
            local journey = arrivals and arrivals.journeys[id]
            if journey then journey.pursuitEnded, journey.deadline = true, math.huge end
        end
        s.engineBail = { route = s.route, waypoint = s.waypoint, bail = s.bail }
        s.stopSerial = (s.stopSerial or 0) + 1
        ProjectALife.CarDamage.log("damage: car HP=" .. condition .. " car=" .. id .. " -> stopping for safe crew exit")
    end
    Health.hold(s)
    if owner.departures then owner.departures[id] = nil end
    if sleeping then
        local changed = sleeping.resume ~= false or sleeping.restored and not sleeping.restored.exitRequested
        sleeping.resume = false
        if sleeping.restored and sleeping.restored ~= s then Health.hold(sleeping.restored) end
        if sleeping.preparing and sleeping.preparing ~= s then Health.hold(sleeping.preparing) end
        if changed and ProjectALife.DrivingLifecycle then ProjectALife.DrivingLifecycle.offerChanged(sleeping) end
    end
end

function Health.observe(owner, s, now, sleeping)
    if not s or s.exitAt or s.detaching or not ProjectALife.CarCombatHealth.npcDriven(s.vehicle) then return end
    local hull = ProjectALife.CarHullHealth
    local pool = isClient() and hull.read(s.vehicle) or hull.ensure(s.vehicle)
    if not pool then return end
    if pool.current > 0 then
        ProjectALife.CarHullGuard.prepare(s.vehicle, s)
        if s.engineBail then
            if s.bail == s.engineBail.bail then s.bail = nil end
            s.engineBail = nil
        end
        return
    end
    Health.disable(owner, s, pool.current, now, sleeping)
end

function Health.tick(owner)
    if not owner then return end
    local now = getTimestampMs()
    if now < (owner.engineHealthAt or 0) then return end
    owner.engineHealthAt = now + ProjectALife.CarDamage.settings.scanMs
    local seen = {}
    local function observe(s, sleeping)
        if not s or seen[s] then return end
        seen[s] = true
        local ok, reason = pcall(Health.observe, owner, s, now, sleeping)
        if not ok and now >= (owner.engineHealthErrorAt or 0) then
            owner.engineHealthErrorAt = now + 2000
            ProjectALife.CarDamage.log("Engine health check deferred: " .. tostring(reason))
        end
    end
    for _, s in pairs(owner.sessions or {}) do observe(s) end
    for _, sleeping in pairs(owner.sleeping or {}) do observe(sleeping.session, sleeping) end
    observe(owner.active)
end

return Health
