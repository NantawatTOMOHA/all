require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/World/ALifeHeliBody"

ProjectALife = ProjectALife or {}

local Rotors = {
    adapters = {},
    data = { everyMs = 2000, logGapMs = 8000, qaGapMs = 30000, quiet = { timer = true, state = true } },
    seen = {},
    at = {},
    sig = {},
    logged = {},
    metrics = { keeps = 0, restarts = 0, reasons = {} },
    qaAt = nil,
}
ProjectALife.HeliRotors = Rotors

function Rotors.reset()
    Rotors.seen, Rotors.at, Rotors.sig, Rotors.logged = {}, {}, {}, {}
    Rotors.metrics = { keeps = 0, restarts = 0, reasons = {} }
    Rotors.qaAt = nil
end

function Rotors.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("helifix4_rotors") == true
end

function Rotors.log(line)
    if type(Rotors.adapters.log) == "function" then return Rotors.adapters.log(line) end
    print("[ALIFE-HELI] " .. tostring(line))
end

function Rotors.live(flight)
    if type(flight) ~= "table" then return false end
    return flight.damage ~= 3 and flight.phase ~= "crashing" and flight.phase ~= "crashed" and flight.phase ~= "done"
end

function Rotors.signature(flight)
    return tostring(flight.phase) .. "|" .. tostring(flight.damage) .. "|" .. (flight.rope == true and "r" or "-")
end

function Rotors.blurParts(car)
    local Body = ProjectALife.HeliBody
    local profile = Body.profileOf(car)
    local count = 0
    if type(car.getPartById) ~= "function" then return 0 end
    for _, rotor in ipairs(profile ~= nil and profile.rotors or Body.rotors) do
        if car:getPartById(rotor.blur) ~= nil then count = count + 1 end
    end
    return count
end

function Rotors.reasonFor(car, key, flight, now)
    local Body = ProjectALife.HeliBody
    if Body.stalled[key] == true then return "stalled_live" end
    local known = Rotors.seen[key]
    if known == nil then return "first" end
    if known ~= car then return "replaced" end
    if Rotors.sig[key] ~= Rotors.signature(flight) then return "state" end
    local last = Rotors.at[key]
    if last == nil or now < last then return "clock" end
    if now - last >= Rotors.data.everyMs then return "timer" end
    return nil
end

function Rotors.keep(car, flight, now)
    if car == nil or not Rotors.on() or not Rotors.live(flight) then return nil end
    local Body = ProjectALife.HeliBody
    if Body == nil or type(car.getPartById) ~= "function" or Body.headless() then return nil end
    now = tonumber(now) or 0
    local key = Body.keyOf(car)
    local reason = Rotors.reasonFor(car, key, flight, now)
    if reason == nil then return nil end
    if reason == "stalled_live" then Body.stall(car, false, now) end
    Rotors.seen[key], Rotors.at[key], Rotors.sig[key] = car, now, Rotors.signature(flight)
    Body.spun[key] = nil
    local started = Body.spin(car, now)
    if started and Rotors.blurParts(car) == 0 then
        started, reason = false, "no_part"
    elseif not started then
        reason = "no_api"
    end
    local metrics = Rotors.metrics
    metrics.keeps = metrics.keeps + 1
    metrics.reasons[reason] = (metrics.reasons[reason] or 0) + 1
    if not started or Rotors.data.quiet[reason] ~= true then
        metrics.restarts = metrics.restarts + 1
        local tag = tostring(key) .. ":" .. reason
        local last = Rotors.logged[tag]
        if last == nil or now < last or now - last >= Rotors.data.logGapMs then
            Rotors.logged[tag] = now
            Rotors.log(string.format("rotors restarted: car=%s reason=%s flight=%s phase=%s damage=%s",
                tostring(key), reason, tostring(flight.id), tostring(flight.phase), tostring(flight.damage)))
        end
    end
    return reason
end

function Rotors.qaLine()
    local metrics = Rotors.metrics
    local names = {}
    for name in pairs(metrics.reasons) do names[#names + 1] = name end
    table.sort(names)
    local parts = {}
    for index = 1, #names do parts[index] = names[index] .. "=" .. tostring(metrics.reasons[names[index]]) end
    return "heli rotors qa: keeps=" .. tostring(metrics.keeps) .. " restarts=" .. tostring(metrics.restarts)
        .. (#parts > 0 and " " .. table.concat(parts, " ") or "")
end

function Rotors.release(key, now)
    if key == nil then return false end
    Rotors.seen[key], Rotors.at[key], Rotors.sig[key] = nil, nil, nil
    for tag in pairs(Rotors.logged) do
        if string.sub(tag, 1, #tostring(key) + 1) == tostring(key) .. ":" then Rotors.logged[tag] = nil end
    end
    if Rotors.metrics.keeps == 0 then return false end
    now = tonumber(now)
    if now == nil and type(getTimestampMs) == "function" then now = tonumber(getTimestampMs()) end
    now = now or 0
    if Rotors.qaAt ~= nil and now >= Rotors.qaAt and now - Rotors.qaAt < Rotors.data.qaGapMs then return false end
    Rotors.qaAt = now
    Rotors.log(Rotors.qaLine())
    return true
end

return Rotors
