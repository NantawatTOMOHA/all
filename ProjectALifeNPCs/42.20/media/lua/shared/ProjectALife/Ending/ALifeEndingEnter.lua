require "ProjectALife/Ending/ALifeEndingData"
require "ProjectALife/Ending/ALifeEndingRules"
require "ProjectALife/Ending/ALifeEndingFive"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingEnter ~= nil then return ProjectALife.EndingEnter end

local Enter = {
    metrics = { routed = 0, hints = 0, opened = 0, closed = 0, guards = 0, last = "none", guard = "none" },
}
ProjectALife.EndingEnter = Enter

function Enter.n() return ProjectALife.EndingData.nh end

function Enter.on(name) return ProjectALife.EndingRules.on(name) end

function Enter.tagOf(car)
    if car == nil or type(car.getModData) ~= "function" then return nil end
    local data = car:getModData()
    if type(data) ~= "table" then return nil end
    return data[Enter.n().tag]
end

function Enter.scriptName(car)
    if car == nil or type(car.getScript) ~= "function" then return nil end
    local script = car:getScript()
    if script == nil or type(script.getFullName) ~= "function" then return nil end
    return script:getFullName()
end

function Enter.isEnding(car)
    return Enter.tagOf(car) == Enter.n().endingId
end

function Enter.isAircraft(car)
    if car == nil then return false end
    if Enter.tagOf(car) ~= nil then return true end
    local name = Enter.scriptName(car)
    for _, known in ipairs(Enter.n().scripts) do
        if name == known then return true end
    end
    return false
end

function Enter.passes(car)
    if car == nil or not Enter.on("helienter2_simple") or not Enter.isEnding(car) or type(car.getPartById) ~= "function" then return false end
    for _, name in ipairs(Enter.n().allDoors) do
        local part = car:getPartById(name)
        local door = part ~= nil and type(part.getDoor) == "function" and part:getDoor() or nil
        if door ~= nil and type(door.isLocked) == "function" and door:isLocked() ~= true then return true end
    end
    return false
end

function Enter.blockedSeat(seat)
    for _, taken in ipairs(Enter.n().seats.occupied) do
        if taken == seat then return true end
    end
    return false
end

function Enter.freeSeat(car)
    for _, seat in ipairs(Enter.n().seats.passenger) do
        local taken = type(car.isSeatOccupied) == "function" and car:isSeatOccupied(seat) == true
        local there = type(car.isSeatInstalled) ~= "function" or car:isSeatInstalled(seat) == true
        if there and not taken then return seat end
    end
    return nil
end

function Enter.redirect(car, seat)
    if type(seat) ~= "number" or not Enter.on("helienter3_seats") or not Enter.isEnding(car) or not Enter.blockedSeat(seat) then return seat end
    return Enter.freeSeat(car) or seat
end

function Enter.phase(info)
    local stage = info.stage
    if stage == "boarded" then return "inside" end
    if stage ~= "extraction" then return "none" end
    local flight = info.flightPhase
    if flight == "landed" and info.leaving ~= true then
        if info.boardable == true then return "open" end
        return "far"
    end
    if flight ~= nil then
        if info.leaving == true then return "gone" end
        return "coming"
    end
    local landAt, hours = tonumber(info.landAt), tonumber(info.hours) or 0
    if landAt ~= nil and hours < landAt then return "wait" end
    if landAt ~= nil then return "coming" end
    return "none"
end

function Enter.hint(phase, info)
    local text = Enter.n().hints[phase]
    if text == nil then return nil end
    return ProjectALife.EndingRules.fill(text, ProjectALife.EndingFive.vars(info))
end

function Enter.doorsOpen(stage, flightPhase, leaving)
    if flightPhase ~= "landed" or leaving == true then return false end
    return stage == "extraction" or stage == "boarded"
end

function Enter.newGuard()
    return { blackSince = nil, strayAt = nil, unseatedAt = nil, deadAt = nil, voidAt = nil, movedAt = nil, last = nil }
end

function Enter.noteFade(g, to, now)
    if g == nil then return end
    if (tonumber(to) or 0) >= 0.99 then
        if g.blackSince == nil then g.blackSince = now end
    else
        g.blackSince = nil
    end
end

function Enter.moved(g, pos, now, tiles)
    local last = g.last
    if pos == nil then return true end
    if last == nil or math.abs(pos.x - last.x) + math.abs(pos.y - last.y) > tiles or math.abs((pos.h or 0) - (last.h or 0)) > tiles then
        g.last = { x = pos.x, y = pos.y, h = pos.h }
        g.movedAt = now
        return true
    end
    return false
end

function Enter.guardStep(g, s, now, cfg)
    local owns = s.stage == "boarded" or s.stage == "cutscene" or s.crew == true
    if s.vehicle == "other" or (s.vehicle == "ending" and not owns and s.entryOpen ~= true) then
        g.strayAt = g.strayAt or now
        if now - g.strayAt >= cfg.strayMs then
            g.strayAt = nil
            return "stray_vehicle", "hard"
        end
    else
        g.strayAt = nil
    end
    local flowing = s.stage == "boarded" or s.stage == "cutscene"
    if s.manual == true and s.stage == "cutscene" and s.vehicle == "none" then
        g.leftAt = g.leftAt or now
        if now - g.leftAt >= cfg.leftMs then
            g.leftAt = nil
            return "left_seat", "hard"
        end
    else
        g.leftAt = nil
    end
    if g.blackSince ~= nil and s.stage ~= "ending" then
        local limit = (s.busy == true or flowing) and cfg.busyBlackMs or cfg.blackMs
        if now - g.blackSince >= limit then
            g.blackSince = now
            return "black_stuck", "soft"
        end
    end
    if s.stage == "cutscene" and s.expectView == true and s.busy ~= true and s.walking ~= true and s.seated ~= true and s.rig ~= true then
        g.unseatedAt = g.unseatedAt or now
        if now - g.unseatedAt >= cfg.unseatedMs then
            g.unseatedAt = nil
            return "unseated_view", "hard"
        end
    else
        g.unseatedAt = nil
    end
    if flowing and s.flight == true and s.flightLive ~= true then
        g.deadAt = g.deadAt or now
        if now - g.deadAt >= cfg.deadMs then
            g.deadAt = nil
            return "flight_dead", "hard"
        end
    else
        g.deadAt = nil
    end
    if s.stage == "cutscene" and s.flightLive == true and s.phase ~= "talk" and s.phase ~= "done" and s.pos ~= nil then
        Enter.moved(g, s.pos, now, cfg.stallTiles)
        if g.movedAt == nil then g.movedAt = now end
        if now - g.movedAt >= cfg.stallMs then
            g.movedAt = now
            return "flight_stalled", "hard"
        end
    else
        g.movedAt = nil
        g.last = nil
    end
    if s.stage == "cutscene" and s.squareOk == false and s.busy ~= true then
        g.voidAt = g.voidAt or now
        if now - g.voidAt >= cfg.viewVoidMs then
            g.voidAt = now
            return "view_void", "soft"
        end
    else
        g.voidAt = nil
    end
    return nil
end

function Enter.qa()
    local m = Enter.metrics
    return string.format(" enter=route%d hint%d door%d/%d guard%d:%s", m.routed, m.hints, m.opened, m.closed, m.guards, tostring(m.guard))
end

return Enter
