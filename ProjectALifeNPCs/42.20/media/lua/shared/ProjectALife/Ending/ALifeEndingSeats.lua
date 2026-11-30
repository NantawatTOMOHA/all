require "ProjectALife/Ending/ALifeEndingData"
require "ProjectALife/Ending/ALifeEndingRules"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingSeats ~= nil then return ProjectALife.EndingSeats end

local Seats = {
    metrics = { begun = 0, requested = 0, seated = 0, refused = 0, lost = 0, fallback = 0, cameraBad = 0, locked = 0,
        pilotAsked = 0, pilotSeated = 0, pilotProp = 0, pilotFailed = 0, placed = 0, unplaced = 0, released = 0, last = "none" },
}
ProjectALife.EndingSeats = Seats

function Seats.n3() return ProjectALife.EndingData.n3 end

function Seats.on(name) return ProjectALife.EndingRules.on(name) end

function Seats.log(ctx, text)
    Seats.metrics.last = text
    if ctx ~= nil and ctx.api ~= nil and type(ctx.api.log) == "function" then ctx.api.log("[ALIFE-ENDING] " .. text) return end
    print("[ALIFE-ENDING] " .. text)
end

function Seats.new(now)
    return {
        startedMs = now, locked = false, released = false, nextCamMs = now, nextHoldMs = now, camBadMs = nil,
        player = { status = "idle", tries = 0, nextMs = now, reason = nil, lost = 0 },
        pilot = { status = "idle", tries = 0, nextMs = now, id = nil, uid = nil, askedMs = nil, reason = nil, placed = 0 },
    }
end

function Seats.begin(state, ctx)
    local api = ctx.api
    Seats.metrics.begun = Seats.metrics.begun + 1
    state.player.status = "want"
    if not Seats.on("ending3_seat") or type(api.seatPlayer) ~= "function" then state.player.status = "off" end
    state.pilot.status = "want"
    if not Seats.on("ending3_pilot") or type(api.crewSpawn) ~= "function" or type(api.crewBody) ~= "function" then state.pilot.status = "off" end
    if Seats.on("ending3_lock") and type(api.lockSeats) == "function" then
        state.locked = api.lockSeats(ctx.flight, true) == true
        if state.locked then Seats.metrics.locked = Seats.metrics.locked + 1 end
    end
    Seats.log(ctx, "seats begin player=" .. state.player.status .. " pilot=" .. state.pilot.status .. " locked=" .. tostring(state.locked))
    return state
end

function Seats.cut(state, now)
    if state == nil then return false end
    state.graceUntil, state.cutLost, state.camBadMs = now + Seats.n3().cutGraceMs, 0, nil
    Seats.metrics.cuts = (Seats.metrics.cuts or 0) + 1
    return true
end

function Seats.settled(state)
    return state == nil or (state.player.status ~= "want" and state.player.status ~= "idle")
end

function Seats.worldSeat(n3, flight, seat)
    local row = n3.seats[seat]
    if row == nil then return nil end
    local heading = tonumber(flight.heading) or 0
    local cosH, sinH = math.cos(heading), math.sin(heading)
    local x = flight.x + row.z * cosH + row.x * sinH
    local y = flight.y + row.z * sinH - row.x * cosH
    local floors = (tonumber(flight.heightM) or 0) / 2.44949 + row.y / 2.44949
    return x, y, floors, heading + math.rad(row.turn or 0)
end

function Seats.propPoint(n3, flight, seat, roofZ)
    local x, y, floors, facing = Seats.worldSeat(n3, flight, seat)
    if x == nil then return nil end
    if math.abs(floors - (tonumber(roofZ) or 0)) <= n3.roofSlackFloors then return x, y, tonumber(roofZ) or 0, facing, false end
    local shift = n3.shiftPerFloor * floors
    return x - shift, y - shift, 0, facing, true
end

function Seats.pilotDown(state, ctx, reason)
    local p = state.pilot
    p.status, p.reason = "failed", tostring(reason)
    Seats.metrics.pilotFailed = Seats.metrics.pilotFailed + 1
    Seats.log(ctx, "pilot gone: " .. p.reason)
end

function Seats.pilotProp(state, ctx, reason)
    local p = state.pilot
    p.status, p.reason = "prop", tostring(reason)
    Seats.metrics.pilotProp = Seats.metrics.pilotProp + 1
    Seats.log(ctx, "pilot seat refused (" .. p.reason .. "), the pilot is placed by hand")
end

function Seats.propStep(state, ctx, body)
    local api, n3, p = ctx.api, Seats.n3(), state.pilot
    if type(api.propPlace) ~= "function" then return false end
    local roofZ = ProjectALife.EndingRules.pad().z
    local x, y, z, facing = Seats.propPoint(n3, ctx.flight, n3.pilotSeat, roofZ)
    if x == nil then return false end
    if api.propPlace(body, x, y, z, facing) == true then
        p.placed = p.placed + 1
        Seats.metrics.placed = Seats.metrics.placed + 1
        return true
    end
    Seats.metrics.unplaced = Seats.metrics.unplaced + 1
    return false
end

function Seats.pilotStep(state, ctx)
    local p, api, now, n3 = state.pilot, ctx.api, ctx.now, Seats.n3()
    if p.status == "want" then
        if p.id == nil then
            local id, why = api.crewSpawn({ id = "ending_pilot", seat = n3.pilotSeat, flight = ctx.flight, now = now })
            Seats.metrics.pilotAsked = Seats.metrics.pilotAsked + 1
            if id == nil then return Seats.pilotDown(state, ctx, why or "spawn_refused") end
            p.id, p.askedMs = id, now
            return
        end
        if now < p.nextMs then return end
        local body, uid = api.crewBody(p.id)
        if body == nil then
            p.nextMs = now + n3.seatAttemptMs
            if now - p.askedMs > n3.pilotSpawnWaitMs then Seats.pilotDown(state, ctx, "no_body") end
            return
        end
        p.uid = p.uid or uid
        p.tries = p.tries + 1
        p.nextMs = now + n3.seatAttemptMs
        local ok, why = false, "no_adapter"
        if type(api.seatNpc) == "function" then ok, why = api.seatNpc(body, ctx.flight, n3.pilotSeat, p.tries) end
        if ok == true then
            p.status = "seated"
            Seats.metrics.pilotSeated = Seats.metrics.pilotSeated + 1
            Seats.log(ctx, "pilot seated in seat " .. tostring(n3.pilotSeat) .. " after " .. p.tries .. " tries")
        else
            p.reason = tostring(why or "refused")
            if p.tries >= n3.pilotAttempts then
                if Seats.on("ending3_prop") then Seats.pilotProp(state, ctx, p.reason) else Seats.pilotDown(state, ctx, p.reason) end
            end
        end
    elseif p.status == "seated" then
        Seats.pilotHold(state, ctx)
    elseif p.status == "prop" then
        local body = api.crewBody(p.id)
        if body ~= nil then Seats.propStep(state, ctx, body) end
    end
end

function Seats.pilotHold(state, ctx)
    local p, api, now, n3 = state.pilot, ctx.api, ctx.now, Seats.n3()
    if now < (p.nextHoldMs or 0) or type(api.seatIndex) ~= "function" then return end
    p.nextHoldMs = now + n3.holdEveryMs
    local body = api.crewBody(p.id)
    if body == nil or api.seatIndex(body, ctx.flight) == n3.pilotSeat then return end
    p.lost = (p.lost or 0) + 1
    Seats.metrics.pilotLost = (Seats.metrics.pilotLost or 0) + 1
    if p.lost > n3.reseatMax then
        Seats.pilotProp(state, ctx, "seat_lost")
        return
    end
    p.status, p.tries, p.nextMs = "want", 0, now
    Seats.log(ctx, "pilot left the seat, seating him again (" .. p.lost .. ")")
end

function Seats.playerStep(state, ctx, events)
    local s, api, now, n3 = state.player, ctx.api, ctx.now, Seats.n3()
    if s.status == "want" then
        if now < s.nextMs then return end
        s.tries = s.tries + 1
        s.nextMs = now + n3.seatAttemptMs
        Seats.metrics.requested = Seats.metrics.requested + 1
        local ok, why = api.seatPlayer(ctx.player, ctx.flight, n3.playerSeat, s.tries)
        if ok == true then
            s.status, s.reason = "seated", nil
            Seats.metrics.seated = Seats.metrics.seated + 1
            events[#events + 1] = "player_seated"
            Seats.log(ctx, "seat taken: seat " .. tostring(n3.playerSeat) .. " after " .. s.tries .. " tries")
        else
            s.reason = tostring(why or "refused")
            if s.tries >= n3.seatAttempts then
                s.status = "refused"
                Seats.metrics.refused = Seats.metrics.refused + 1
                events[#events + 1] = "player_refused"
                Seats.log(ctx, "seat refused after " .. s.tries .. " tries: " .. s.reason .. ", the body stays hidden")
            end
        end
    elseif s.status == "seated" then
        Seats.hold(state, ctx, events)
        Seats.camera(state, ctx, events)
    end
end

function Seats.hold(state, ctx, events)
    local s, api, now, n3 = state.player, ctx.api, ctx.now, Seats.n3()
    if now < state.nextHoldMs or type(api.seatIndex) ~= "function" then return end
    state.nextHoldMs = now + n3.holdEveryMs
    if api.seatIndex(ctx.player, ctx.flight) == n3.playerSeat then return end
    local moved = now < (state.graceUntil or 0)
    if moved then
        state.cutLost = (state.cutLost or 0) + 1
    else
        s.lost = s.lost + 1
    end
    Seats.metrics.lost = Seats.metrics.lost + 1
    if (moved and state.cutLost > n3.reseatMax) or s.lost > n3.reseatMax then
        s.status = "refused"
        events[#events + 1] = "player_lost"
        Seats.log(ctx, "seat lost " .. s.lost .. " times, the hidden body takes over")
        return
    end
    s.status, s.tries, s.nextMs = "want", 0, now
    events[#events + 1] = "player_unseated"
    Seats.log(ctx, "player left the seat, taking it again (" .. s.lost .. ")")
end

function Seats.camera(state, ctx, events)
    local api, now, n3 = ctx.api, ctx.now, Seats.n3()
    if not Seats.on("ending3_camera") or type(api.playerPose) ~= "function" or now < state.nextCamMs then return end
    state.nextCamMs = now + n3.camCheckMs
    if now < (state.graceUntil or 0) then
        state.camBadMs = nil
        return
    end
    local flight = ctx.flight
    if (tonumber(flight.heightM) or 0) < n3.camMinAboveM or flight.phase == "landed" then
        state.camBadMs = nil
        return
    end
    local pose = api.playerPose(ctx.player)
    if type(pose) ~= "table" then return end
    if Seats.on("ending5_symptom") and ProjectALife.EndingFive ~= nil then return Seats.symptom(state, ctx, events, pose) end
    local floors = (tonumber(flight.heightM) or 0) / 2.44949
    local dz = floors - (tonumber(pose.z) or 0)
    local dxy = math.sqrt((pose.x - flight.x) ^ 2 + (pose.y - flight.y) ^ 2)
    if dz > n3.camZSlackFloors or dxy > n3.camXYSlackTiles then
        state.camBadMs = state.camBadMs or now
        if now - state.camBadMs >= n3.camGraceMs then
            state.player.status, state.player.reason = "refused", string.format("camera dz=%.1f dxy=%.1f", dz, dxy)
            Seats.metrics.cameraBad = Seats.metrics.cameraBad + 1
            events[#events + 1] = "camera_bad"
            Seats.log(ctx, "seated player does not follow the heli (" .. state.player.reason .. "), the hidden body takes over")
        end
    else
        state.camBadMs = nil
    end
end

function Seats.symptom(state, ctx, events, pose)
    local five, now = ProjectALife.EndingFive, ctx.now
    local n5 = five.n5()
    local name, dz, dxy = five.symptom(state, pose, ctx.flight, n5)
    if name == nil then
        state.camBadMs = nil
        return
    end
    state.camBadMs = state.camBadMs or now
    if now - state.camBadMs < n5.symptomGraceMs then return end
    state.player.status, state.player.reason = "refused", string.format("camera dz=%.1f dxy=%.1f", dz, dxy)
    Seats.metrics.cameraBad = Seats.metrics.cameraBad + 1
    five.metrics.symptoms = five.metrics.symptoms + 1
    five.metrics.symptom = name
    events[#events + 1] = "camera_bad"
    Seats.log(ctx, "seated player does not follow the heli (" .. state.player.reason .. ") symptom=" .. name .. ", the hidden body takes over")
end

function Seats.leave(state, ctx, why)
    if state == nil then return false end
    state.player.status = "left"
    Seats.metrics.left = (Seats.metrics.left or 0) + 1
    Seats.log(ctx, "seat left behind the black cut (" .. tostring(why) .. "), the camera body flies the cutscene")
    return true
end

function Seats.step(state, ctx)
    local events = {}
    if state == nil or state.released then return events end
    local pilot = state.pilot.status
    if pilot == "want" or pilot == "prop" or pilot == "seated" then Seats.pilotStep(state, ctx) end
    Seats.playerStep(state, ctx, events)
    return events
end

function Seats.fallback(state, ctx, why)
    Seats.metrics.fallback = Seats.metrics.fallback + 1
    state.player.status = "refused"
    Seats.log(ctx, "seat fallback: " .. tostring(why))
end

function Seats.release(state, ctx)
    local api = ctx.api
    Seats.metrics.released = Seats.metrics.released + 1
    if type(api.unseatPlayer) == "function" and ctx.player ~= nil then api.unseatPlayer(ctx.player, ctx.flight) end
    if state ~= nil then
        local p = state.pilot
        if p.id ~= nil then
            local body = type(api.crewBody) == "function" and api.crewBody(p.id) or nil
            if body ~= nil and type(api.unseatNpc) == "function" then api.unseatNpc(body, ctx.flight) end
            if type(api.crewRetire) == "function" then api.crewRetire(p.id) end
        end
        state.released, state.player.status, p.status = true, "idle", "idle"
    end
    if type(api.lockSeats) == "function" then api.lockSeats(ctx.flight, false) end
end

function Seats.qa(state)
    local m = Seats.metrics
    local mode = "none"
    if state ~= nil then mode = "p=" .. state.player.status .. "/pi=" .. state.pilot.status end
    return string.format(" seat=%d/%d/%d/%d/%d cam=%d pilot=%d/%d/%d/%d prop=%d/%d lock=%d %s", m.requested, m.seated, m.refused, m.lost,
        m.fallback, m.cameraBad, m.pilotAsked, m.pilotSeated, m.pilotProp, m.pilotFailed, m.placed, m.unplaced, m.locked, mode)
end

return Seats
