-- Escorts ride along (AI side). A resident escorting a player (memory.jimmyOrder: follow, source "mission") gets into the
-- player's vehicle once it stands still and they're within ER.reach of it, through A-Life 1.5's own seating call
-- (DrivingBoarding.seatNpc, as its companions board: a free passenger seat, never the driver's). While seated A-Life's
-- decision loop leaves them be (DrivingDemo.hold skips their think), so their follow order waits until they're out.
-- They get out (DrivingBoarding.unseat) when the player is out of that vehicle, the escort ends or turns into a hold,
-- or this machine stops running them, but only once the vehicle is at ER.stopKmh or slower: unseated at speed they'd be
-- left on the road (till then they ride on, still noted). A body that left the seat some other way (a crash, A-Life's own
-- recovery) is only forgotten. Where they sit is read as A-Life reads it (DrivingSeats.vehicle): on a multiplayer client
-- A-Life clears a seated NPC's own vehicle field and keeps the seat in its own records (DrivingSeats.retain).
--   memory.jimmyRide = { car = <the vehicle's id> } while seated, written here with A-Life's transient update (as
--   jimmyKit, Kit.lua) and carried to the server with the client's reports (Relay.clientKeys). The server's escort check
--   (Missions.lua M.escortCar) reads it: an escort seated in the player's moving vehicle isn't one left behind.
-- Someone who can't get in (no free seat, still walking up, in a fight) keeps following on foot; once the vehicle drives
-- off without them the server's check has them wait where they stand. With no seating call (A-Life without its driving
-- code) none of this runs, and the server holds escorts as soon as the player is in a vehicle. Numbers: docs/tuning.md
-- ("Escorts in a vehicle").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy

local ER = J.EscortRide or {}
J.EscortRide = ER
ER.checkMs = 500    -- (how often this machine looks at its escorts)
ER.reach = 6        -- (tiles from the vehicle's centre an escort may be seated from: A-Life's companions use 6)
ER.stopKmh = 2      -- (the vehicle must be this slow for anyone to get in)
ER.retryMs = 3000   -- (after a refused seat: no free seat, the wheels still settling)
ER.riding = ER.riding or {}
ER.retryAt = ER.retryAt or {}
ER.metrics = ER.metrics or { seated = 0, left = 0, gone = 0, refused = 0, written = 0 }
ER.lastReason = ER.lastReason or nil

function ER.boarding()
    local b = ProjectALife and ProjectALife.DrivingBoarding
    if type(b) == "table" and type(b.seatNpc) == "function" and type(b.unseat) == "function" then return b end
    return nil
end

function ER.on() return ER.boarding() ~= nil end

function ER.carOf(character)
    if character == nil then return nil end
    local ok, car = J.call(character, "getVehicle")
    if ok then return car end
    return nil
end

-- The vehicle they sit in, A-Life's way first (its seat records on a multiplayer client), else the body's own field.
function ER.seatOf(shell)
    if shell == nil then return nil end
    local seats = ProjectALife and ProjectALife.DrivingSeats
    if type(seats) == "table" and type(seats.vehicle) == "function" then
        local ok, car = pcall(seats.vehicle, shell)
        if ok then return car end
    end
    return ER.carOf(shell)
end

function ER.carId(car)
    local ok, id = J.call(car, "getId")
    if ok then return tonumber(id) end
    return nil
end

function ER.speedOf(car)
    local ok, kmh = J.call(car, "getCurrentSpeedKmHour")
    return ok and math.abs(tonumber(kmh) or 0) or 0
end

-- Their escort order while it lasts, else nil.
function ER.escortOrder(record, hours)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    local o = memory and memory.jimmyOrder or nil
    if type(o) ~= "table" or o.kind ~= "follow" or o.source ~= "mission" then return nil end
    if (tonumber(hours) or 0) >= (tonumber(o.untilHours) or 0) or record.lifecycle == "dead" then return nil end
    if J.alifeCompanion(memory) then return nil end
    return o
end

function ER.fighting(uid)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and decisions.states[uid] or nil
    return type(state) == "table" and state.kind == "combat"
end

function ER.near(shell, car)
    local okX, x = J.call(shell, "getX")
    local okY, y = J.call(shell, "getY")
    local okZ, z = J.call(shell, "getZ")
    local okCx, cx = J.call(car, "getX")
    local okCy, cy = J.call(car, "getY")
    local okCz, cz = J.call(car, "getZ")
    if not (okX and okY and okCx and okCy) then return false end
    if okZ and okCz and math.abs((tonumber(z) or 0) - (tonumber(cz) or 0)) > 1 then return false end
    local dx, dy = (tonumber(x) or 0) - (tonumber(cx) or 0), (tonumber(y) or 0) - (tonumber(cy) or 0)
    return dx * dx + dy * dy <= ER.reach * ER.reach
end

-- Out of the seat: unseated unless the body already left it ("gone").
function ER.release(uid, why)
    local member = ER.riding[uid]
    ER.riding[uid] = nil
    if member == nil then return false end
    local boarding = ER.boarding()
    if why ~= "gone" and boarding ~= nil then pcall(boarding.unseat, member) end
    if why == "gone" then ER.metrics.gone = ER.metrics.gone + 1 else ER.metrics.left = ER.metrics.left + 1 end
    ER.retryAt[uid] = J.nowMs() + ER.retryMs
    J.log(string.format("escort ride: %s out of the vehicle (%s)", tostring(uid), tostring(why)))
    return true
end

-- memory.jimmyRide to match what this machine knows; false when A-Life's revision check turned it away (next pass).
function ER.note(uid, record, carId)
    local memory = type(record.memory) == "table" and record.memory or {}
    local have = type(memory.jimmyRide) == "table" and tonumber(memory.jimmyRide.car) or nil
    if have == carId and (carId ~= nil or memory.jimmyRide == nil) then return true end
    local registry = ProjectALife and ProjectALife.ActorRegistry
    if registry == nil or type(registry.updateTransient) ~= "function" then return false end
    local ok = registry.updateTransient(uid, record.revision, function(r)
        r.memory = r.memory or {}
        r.memory.jimmyRide = carId ~= nil and { car = carId } or nil
    end, true)
    if ok == nil then return false end
    ER.metrics.written = ER.metrics.written + 1
    return true
end

-- One escort this machine runs.
function ER.step(uid, record, now, hours, boarding)
    local o = ER.escortOrder(record, hours)
    local shell = J.shellOf(uid)
    local player = o and J.playerByKey(o.player) or nil
    local car = player and ER.carOf(player) or nil
    local member = ER.riding[uid]
    if member ~= nil then
        if shell == nil or ER.seatOf(shell) ~= member.vehicle then
            ER.release(uid, "gone")
        elseif (o == nil or car ~= member.vehicle) and ER.speedOf(member.vehicle) <= ER.stopKmh then
            ER.release(uid, o == nil and "order" or "player_out")
        end
    elseif o ~= nil and car ~= nil and shell ~= nil and now >= (ER.retryAt[uid] or 0) and ER.seatOf(shell) == nil
            and not ER.fighting(uid) and ER.speedOf(car) <= ER.stopKmh and ER.near(shell, car) then
        local ok, seated, seat = pcall(boarding.seatNpc, shell, car, { reach = ER.reach + 2 })
        if ok and seated ~= nil then
            ER.riding[uid] = seated
            ER.metrics.seated = ER.metrics.seated + 1
            J.log(string.format("escort ride: %s seated in %s's vehicle (seat %s)", J.nameOf(record, tostring(uid)), tostring(o.player), tostring(seat)))
        else
            ER.metrics.refused = ER.metrics.refused + 1
            ER.lastReason = ok and tostring(seat) or tostring(seated)
            ER.retryAt[uid] = now + ER.retryMs
        end
    end
    member = ER.riding[uid]
    ER.note(uid, record, member ~= nil and ER.carId(member.vehicle) or nil)
end

function ER.sync(now)
    local boarding = ER.boarding()
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if boarding == nil or actors == nil or type(actors.read) ~= "function" then return 0 end
    local hours, live = J.worldHours(), {}
    for _, uid in ipairs(J.aiUids()) do
        live[uid] = true
        local record = actors.read(uid)
        if type(record) == "table" and (ER.riding[uid] ~= nil or ER.escortOrder(record, hours) ~= nil
                or (type(record.memory) == "table" and record.memory.jimmyRide ~= nil)) then
            ER.step(uid, record, now, hours, boarding)
        end
    end
    -- someone this machine no longer runs: out of the seat here once the vehicle is slow (their new machine seats them again
    -- if it may)
    for uid, member in pairs(ER.riding) do
        if not live[uid] and ER.speedOf(member.vehicle) <= ER.stopKmh then ER.release(uid, "handoff") end
    end
    for uid in pairs(ER.retryAt) do if not live[uid] then ER.retryAt[uid] = nil end end
    local n = 0
    for _ in pairs(ER.riding) do n = n + 1 end
    return n
end

ER.nextMs = 0
function ER.onTick()
    local now = J.nowMs()
    if now < ER.nextMs then return end
    ER.nextMs = now + ER.checkMs
    if not J.enabled("residents") then return end
    local ok, err = pcall(ER.sync, now)
    if not ok then J.log("escort ride failed: " .. tostring(err)) end
end

if Events ~= nil and Events.OnTick and not ER.hooked then
    ER.hooked = true
    Events.OnTick.Add(function() ER.onTick() end)
end

return ER
