require "ProjectALife/Ending/ALifeEndingData"
require "ProjectALife/Ending/ALifeEndingRules"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingFlight ~= nil then return ProjectALife.EndingFlight end

local Flight = {
    adapters = {},
    maxStepMs = 250,
    metrics = { advanced = 0, landed = 0, lifted = 0, finished = 0 },
}
ProjectALife.EndingFlight = Flight

function Flight.clock()
    if type(Flight.adapters.clock) == "function" then return Flight.adapters.clock() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Flight.wall(flight)
    local now = Flight.clock()
    local last = flight.endingLastMs or now
    flight.endingLastMs = now
    local step = now - last
    if step < 0 then step = 0 end
    if step > Flight.maxStepMs then step = Flight.maxStepMs end
    return step / 1000
end

function Flight.wrap(angle)
    while angle > math.pi do angle = angle - math.pi * 2 end
    while angle < -math.pi do angle = angle + math.pi * 2 end
    return angle
end

function Flight.approach(value, target, step)
    if value < target then return math.min(target, value + step) end
    return math.max(target, value - step)
end

function Flight.arm(flight, spec)
    flight.kind = "ending"
    flight.phase = "arriving"
    flight.hold = nil
    flight.ending = spec
    flight.endingLastMs = nil
    flight.cutMs = 0
    flight.speed = 0
    flight.tilt = 0
    flight.pitch = 0
    flight.yawRate = 0
    flight.heading = math.atan2(spec.pad.y - flight.y, spec.pad.x - flight.x)
    return flight
end

function Flight.turn(flight, wanted, step, dt)
    local delta = Flight.wrap(wanted - flight.heading)
    if delta > step then delta = step end
    if delta < -step then delta = -step end
    flight.heading = Flight.wrap(flight.heading + delta)
    flight.yawRate = step > 0 and delta / step or 0
    local bank = flight.yawRate * 0.25
    if bank > 0.3 then bank = 0.3 end
    if bank < -0.3 then bank = -0.3 end
    if dt ~= nil and dt > 0 and ProjectALife.EndingRules.on("helipolish_smooth") then
        flight.tilt = Flight.approach(flight.tilt or 0, bank, 0.35 * dt)
        return
    end
    flight.tilt = bank
end

function Flight.paceNow(flight, dt)
    local target = flight.pace or 1
    if not ProjectALife.EndingRules.on("helipolish_smooth") then return target end
    local use = flight.paceUse
    if use == nil then use = target end
    use = Flight.approach(use, target, 0.5 * dt)
    flight.paceUse = use
    return use
end

function Flight.arrive(flight, dt)
    local spec = flight.ending
    local n = ProjectALife.EndingData.numbers
    local dx, dy = spec.pad.x - flight.x, spec.pad.y - flight.y
    local span = math.sqrt(dx * dx + dy * dy)
    local wanted = math.max(1.5, math.min(n.approachSpeedMs, math.sqrt(8 * span)))
    flight.speed = Flight.approach(flight.speed, wanted, (wanted > flight.speed and 6 or 8) * dt)
    local step = flight.speed * dt
    if span <= math.max(step, 0.6) then
        flight.x, flight.y, flight.speed = spec.pad.x, spec.pad.y, 0
        flight.phase = "landing"
        return
    end
    Flight.turn(flight, math.atan2(dy, dx), n.turnRate * dt, dt)
    flight.x = flight.x + dx / span * step
    flight.y = flight.y + dy / span * step
end

function Flight.land(flight, dt)
    local spec = flight.ending
    local n = ProjectALife.EndingData.numbers
    Flight.turn(flight, spec.pad.heading or 0, n.turnRate * dt, dt)
    local gap = flight.heightM - spec.pad.heightM
    local rate = gap < 3 and 1.2 or n.descendMs
    flight.heightM = flight.heightM - rate * dt
    flight.tilt = Flight.approach(flight.tilt or 0, 0, dt)
    if flight.heightM <= spec.pad.heightM then
        flight.heightM = spec.pad.heightM
        flight.phase = "landed"
        flight.landedAtMs = Flight.clock()
        Flight.metrics.landed = Flight.metrics.landed + 1
    end
end

function Flight.lift(flight, dt)
    local spec = flight.ending
    local n = ProjectALife.EndingData.numbers
    local target = spec.liftTo or spec.cruiseM
    flight.heightM = flight.heightM + (spec.liftMs or n.liftMs) * dt
    if flight.heightM >= target then
        flight.heightM = target
        flight.phase = "cutscene"
        flight.cutMs = 0
        Flight.metrics.lifted = Flight.metrics.lifted + 1
    end
end

function Flight.descend(flight, dt)
    local spec = flight.ending
    if spec.descendRate ~= nil and flight.heightM > spec.cruiseM then
        flight.heightM = math.max(spec.cruiseM, flight.heightM - spec.descendRate * dt)
    end
end

function Flight.event(flight, name)
    flight.events = flight.events or {}
    flight.events[#flight.events + 1] = name
end

function Flight.finishCruise(flight, spec)
    if spec.talk == true then
        flight.phase = "talk"
        flight.talkMs = 0
        return "talk", "talk_start"
    end
    flight.phase = "done"
    Flight.metrics.finished = Flight.metrics.finished + 1
    return "done", "cut_end"
end

function Flight.cutStep(flight, spec, seg, into, dt, n2)
    local advance = true
    flight.speed = 0
    if flight.cutStage < 1 then
        flight.cutStage = 1
        Flight.event(flight, "out")
    end
    if into >= n2.cutOutMs and flight.cutStage < 2 then
        flight.cutStage = 2
        local nextLeg = spec.legs[seg.index + 1]
        local ride = ProjectALife.HeliRide
        if ride == nil or not ride.carrying(flight) or not ride.softJump(flight, spec, seg) then
            flight.x, flight.y, flight.heading = nextLeg.from.x, nextLeg.from.y, nextLeg.heading
        end
        flight.legMs, flight.leg, flight.tilt = 0, seg.index + 1, 0
        Flight.event(flight, "jump")
    end
    if into >= n2.cutOutMs + n2.cutHoldMs then
        if flight.holdBlack == true and (flight.holdMs or 0) < n2.cutHoldMaxMs then
            flight.holdMs = (flight.holdMs or 0) + dt * 1000
            advance = false
        elseif flight.cutStage < 3 then
            flight.cutStage = 3
            Flight.event(flight, "in")
        end
    end
    return advance
end

function Flight.seamless(flight)
    local rules, ride = ProjectALife.EndingRules, ProjectALife.HeliRide
    if rules == nil or not rules.on("heliend_flight_fix") then return false end
    return ride ~= nil and type(ride.carrying) == "function" and ride.carrying(flight) == true
end

function Flight.seamStep(flight, dt)
    local speed, heading = tonumber(flight.seamSpeed) or 0, tonumber(flight.heading) or 0
    flight.speed = speed
    flight.x = flight.x + math.cos(heading) * speed * dt
    flight.y = flight.y + math.sin(heading) * speed * dt
end

function Flight.seamJoin(flight, spec, seg)
    flight.seamless = nil
    local ride = ProjectALife.HeliRide
    if ride == nil or type(ride.softJump) ~= "function" or not ride.softJump(flight, spec, { index = seg.leg - 1 }) then
        local leg = spec.legs[seg.leg]
        leg.from = { x = flight.x, y = flight.y }
    end
    flight.tilt = 0
    Flight.metrics.seamless = (Flight.metrics.seamless or 0) + 1
    Flight.event(flight, "jump")
end

function Flight.cruiseLegs(flight, dt)
    local spec = flight.ending
    local n2 = ProjectALife.EndingData.n2
    local seg = ProjectALife.EndingRules.segAt(spec.segs, flight.cutMs)
    local advance = true
    if seg.kind == "cut" then
        local into = flight.cutMs - seg.startMs
        if flight.cutIndex ~= seg.index then
            flight.cutIndex, flight.cutStage, flight.holdMs = seg.index, 0, 0
            flight.seamless = Flight.seamless(flight)
            if flight.seamless then flight.cutStage, flight.seamSpeed = 3, tonumber(flight.speed) or 0 end
        end
        if flight.seamless then
            Flight.seamStep(flight, dt)
        else
            advance = Flight.cutStep(flight, spec, seg, into, dt, n2)
        end
    else
        local leg = spec.legs[seg.leg]
        if flight.leg ~= seg.leg then
            if flight.seamless then Flight.seamJoin(flight, spec, seg) end
            flight.leg, flight.legMs = seg.leg, 0
            flight.heading = flight.heading or leg.heading
        end
        local pace = Flight.paceNow(flight, dt) * ProjectALife.EndingRules.ramp(flight.cutMs)
        flight.legMs = flight.legMs + dt * 1000 * pace
        local share = math.min(1, flight.legMs / seg.ms)
        flight.x = leg.from.x + (leg.to.x - leg.from.x) * share
        flight.y = leg.from.y + (leg.to.y - leg.from.y) * share
        Flight.turn(flight, leg.heading, ProjectALife.EndingData.numbers.turnRate * dt * 2, dt)
        flight.speed = leg.len / (seg.ms / 1000) * pace
    end
    Flight.descend(flight, dt)
    if advance then flight.cutMs = flight.cutMs + dt * 1000 end
    if flight.cutMs >= spec.durationMs then return Flight.finishCruise(flight, spec) end
    return "cutscene", "flying"
end

function Flight.cruise(flight, dt)
    local spec = flight.ending
    if spec.segs ~= nil then return Flight.cruiseLegs(flight, dt) end
    Flight.descend(flight, dt)
    flight.cutMs = flight.cutMs + dt * 1000
    local share = flight.cutMs / spec.durationMs
    local reach = spec.flown or spec.total
    if share >= 1 then
        local x, y = ProjectALife.EndingRules.pathAt(spec.points, spec.lens, reach)
        flight.x, flight.y = x, y
        if spec.talk == true then
            flight.phase = "talk"
            flight.talkMs = 0
            return "talk", "talk_start"
        end
        flight.phase = "done"
        Flight.metrics.finished = Flight.metrics.finished + 1
        return "done", "cut_end"
    end
    local x, y, heading = ProjectALife.EndingRules.pathAt(spec.points, spec.lens, share * reach)
    flight.x, flight.y = x, y
    Flight.turn(flight, heading, ProjectALife.EndingData.numbers.turnRate * dt * 2, dt)
    flight.speed = reach / (spec.durationMs / 1000)
    return "cutscene", "flying"
end

function Flight.talk(flight, dt)
    local n2 = ProjectALife.EndingData.n2
    flight.talkMs = (flight.talkMs or 0) + dt * 1000
    if flight.talkDone == true and (flight.closeMs or 0) > 0 then flight.closeMs = flight.closeMs - dt * 1000 end
    if (flight.talkDone == true and (flight.closeMs or 0) <= 0) or flight.talkMs > (n2.talkMaxSeconds + 15) * 1000 then
        flight.phase = "done"
        Flight.metrics.finished = Flight.metrics.finished + 1
        return "done", "talk_end"
    end
    flight.speed = Flight.approach(flight.speed or 0, n2.talkSpeedMs, 6 * dt)
    flight.tilt = Flight.approach(flight.tilt or 0, 0, dt)
    flight.x = flight.x + math.cos(flight.heading) * flight.speed * dt
    flight.y = flight.y + math.sin(flight.heading) * flight.speed * dt
    return "talk", "drifting"
end

function Flight.depart(flight, dt)
    local n = ProjectALife.EndingData.numbers
    flight.heightM = flight.heightM + n.liftMs * dt
    flight.speed = Flight.approach(flight.speed, n.approachSpeedMs, 5 * dt)
    flight.x = flight.x + math.cos(flight.heading) * flight.speed * dt
    flight.y = flight.y + math.sin(flight.heading) * flight.speed * dt
    flight.leftTiles = (flight.leftTiles or 0) + flight.speed * dt
    if flight.leftTiles >= n.approachTiles * 1.5 then
        flight.phase = "done"
        return "done", "left"
    end
    return "departing", "outbound"
end

function Flight.advance(flight, dt)
    Flight.metrics.advanced = Flight.metrics.advanced + 1
    local step = Flight.wall(flight)
    if (tonumber(dt) or 0) <= 0 then return flight.phase, "paused" end
    local phase = flight.phase
    if phase == "done" then return "done", "finished" end
    if flight.leave == true and phase ~= "cutscene" and phase ~= "departing" and phase ~= "lifting" and phase ~= "talk" then
        flight.phase = "departing"
        phase = "departing"
    end
    if phase == "arriving" then Flight.arrive(flight, step)
    elseif phase == "landing" then Flight.land(flight, step)
    elseif phase == "landed" then
        flight.speed = 0
        if flight.takeoff == true then flight.phase = "lifting" end
    elseif phase == "lifting" then Flight.lift(flight, step)
    elseif phase == "cutscene" then return Flight.cruise(flight, step)
    elseif phase == "talk" then return Flight.talk(flight, step)
    elseif phase == "departing" then return Flight.depart(flight, step)
    end
    return flight.phase, "moving"
end

return Flight
