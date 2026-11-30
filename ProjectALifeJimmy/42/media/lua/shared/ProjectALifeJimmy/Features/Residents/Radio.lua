-- The radio (Residents, sandbox Radio_Enabled, on by default): a player with a working two-way radio (a walkie-talkie
-- in their inventory, or a placed two-way radio such as a ham radio within RA.worldReach tiles) calls their bases'
-- people from anywhere in range: a status check, "come to me", hold the base, sound the alarm, stand down, head home.
-- This file is the part both sides need: is the radio usable, how far it reaches, how far a base is. The calls run on
-- the server (server/.../Residents/RadioCalls.lua), the menu on the client (client/.../Residents/RadioMenu.lua).
-- Range: the call goes through when the base is within the smaller of the player's radio's transmit range (the game's
-- own TransmitRange, in tiles: 750 for the cheapest walkie-talkie up to 20000 for a military or high-end ham radio)
-- and the base's own range. Every base keeps a radio of its own (sandbox Radio_BaseRange, 4000 tiles by default), twice
-- as far with a radioman (A-Life's specialty) at home. Every number is in docs/tuning.md ("The radio").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local RA = R.radio or {}
R.radio = RA

RA.baseRangeDefault = 4000     -- a base's own radio reaches this far (tiles), sandbox Radio_BaseRange
RA.radiomanFactor = 2          -- ... times this with a radioman at home
RA.worldReach = 3              -- a placed radio is used from this close (tiles)
RA.comeMax = 4                 -- at most this many sent at once (the missions' party size)
RA.tilesPerHour = 400          -- how fast people sent to you travel while nobody can see them (tiles per game hour)
RA.minTravelHours = 0.25       -- ... never quicker than this
RA.holdHours = 1               -- "hold the base": everyone at home up and alert this long (game hours)
RA.alarmHours = 0.25           -- "sound the alarm": as long as the base alarm's own (BaseAlarm.lua A.hours)
RA.approachFrom, RA.approachMin = 48, 32   -- they come on screen this far from you, out of sight (R.approach's numbers)
RA.spread = 2                  -- ... a few tiles apart from each other
RA.moveBeyond = 60             -- ... when stored farther than this from you (past A-Life's spawn distance: nearer, it brings them on)
RA.chatterGapMs = 2500         -- the client shows one line of chatter every this many ms
RA.ops = { status = true, come = true, hold = true, alarm = true, standDown = true, home = true }

function RA.on() return J.opt("Radio_Enabled", true) == true and J.enabled("residents") end

-- A base's own range (tiles): the option, at least 1.
function RA.baseRange()
    local v = tonumber(J.opt("Radio_BaseRange", RA.baseRangeDefault)) or RA.baseRangeDefault
    return math.max(1, v)
end

-- Is this radio (its DeviceData) usable for a call? Returns its transmit range (tiles), or nil and why:
-- "no_radio", "not_two_way", "off", "no_power". full = false skips on and power: a multiplayer server's copy of an
-- item in a player's inventory doesn't follow its switch or battery, so there the client's check is the one.
function RA.device(dd, full)
    if dd == nil then return nil, "no_radio" end
    local okTwo, twoWay = J.call(dd, "getIsTwoWay")
    if not okTwo or twoWay ~= true then return nil, "not_two_way" end
    if full ~= false then
        local _, on = J.call(dd, "getIsTurnedOn")
        if on ~= true then return nil, "off" end
        local _, battery = J.call(dd, "getIsBatteryPowered")
        if battery == true then
            local _, has = J.call(dd, "getHasBattery")
            local _, power = J.call(dd, "getPower")
            if has ~= true or (tonumber(power) or 0) <= 0 then return nil, "no_power" end
        else
            local _, grid = J.call(dd, "canBePoweredHere")
            if grid ~= true then return nil, "no_power" end
        end
    end
    local _, range = J.call(dd, "getTransmitRange")
    range = tonumber(range) or 0
    if range <= 0 then return nil, "not_two_way" end
    return range
end
RA.deviceKeys = { no_radio = "IGUI_ALJ_Radio_NoRadio", not_two_way = "IGUI_ALJ_Radio_NotTwoWay", off = "IGUI_ALJ_Radio_Off",
    no_power = "IGUI_ALJ_Radio_NoPower", too_far = "IGUI_ALJ_Radio_TooFarFromRadio" }

-- The DeviceData of an inventory item, or nil.
function RA.itemDevice(item)
    local ok, dd = J.call(item, "getDeviceData")
    return ok and dd or nil
end

-- Tiles from (x, y) to the base's grounds (0 inside), or nil with no areas.
function RA.distance(baseId, x, y)
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return nil end
    local best
    for _, a in ipairs(J.BaseAreas.areasOf(baseId)) do
        local dx = math.max(a.x1 - x, 0, x - (a.x2 + 1))
        local dy = math.max(a.y1 - y, 0, y - (a.y2 + 1))
        local d = math.sqrt(dx * dx + dy * dy)
        if best == nil or d < best then best = d end
    end
    return best
end

-- How far a call reaches: the player's radio, and the base's own (doubled with a radioman at home).
function RA.reach(playerRange, radioman)
    local base = RA.baseRange() * (radioman and RA.radiomanFactor or 1)
    return math.min(tonumber(playerRange) or 0, base), base
end

-- How long people sent from d tiles away take to get to you while nobody sees them (game hours).
function RA.travelHours(d) return math.max(RA.minTravelHours, (tonumber(d) or 0) / RA.tilesPerHour) end

return RA
