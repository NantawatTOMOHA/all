-- Calm at a safe base (shared, A-Life 1.4 only: on the machine running the NPC). A-Life 1.4's room sweep
-- (ProjectALife.RoomSweep, run from AIFence every beat) raises the weapon of every armed NPC walking in or towards a
-- building, aims a gun as it walks, slows down, pauses at doors and glances at room corners - no threat needed. Its only
-- switch is the world's (sandbox Combat_RoomSweep). Residents walk indoors all day (to posts, the store, their room), so a
-- safe base looked like a battle. Here a resident inside their own base (the bounds the retag gives them, jimmySite) with
-- no base alarm or lead from it (R.alarmed, R.alarmLead) and no threat A-Life holds or remembers (Perception.engagements,
-- lastKnownFor) doesn't sweep: a sweep already on is released, and RoomSweep.tick answers false. Everywhere else
-- (missions, outside the fence, an alarm, a raid) A-Life's sweep runs as ever. The answer is kept per resident for
-- cacheMs (the tick runs every beat; a registry read copies the record).
-- FriendlyAim.lua's idle-startle scan asks this file too: at a safe base (C.quiet) a noise of their own side
-- (C.ownNoise: a player of theirs, one of their crew) doesn't stand a sitting resident up gun raised.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local C = R.calm or {}
R.calm = C
C.cacheMs = 1000
C.margin = 1            -- tiles past the base's bounds that still count as inside
C.cache = C.cache or {} -- uid -> { atMs, quiet }
C.metrics = C.metrics or { calmed = 0, released = 0 }

-- Inside their own base's bounds (memory.jimmySite: relayed, so the NPC's machine has it).
function C.inBase(memory, x, y)
    local b = type(memory.jimmySite) == "table" and memory.jimmySite or nil
    if b == nil or tonumber(x) == nil or tonumber(b.x1) == nil then return false end
    return x >= b.x1 - C.margin and x <= b.x2 + 1 + C.margin and y >= b.y1 - C.margin and y <= b.y2 + 1 + C.margin
end

-- How far (tiles, straight line) (x, y) is outside their base's bounds: 0 inside them, nil with no bounds.
function C.outsideBy(memory, x, y)
    local b = type(memory) == "table" and type(memory.jimmySite) == "table" and memory.jimmySite or nil
    x, y = tonumber(x), tonumber(y)
    if b == nil or x == nil or y == nil or tonumber(b.x1) == nil then return nil end
    local dx = math.max(b.x1 - x, 0, x - (b.x2 + 1))
    local dy = math.max(b.y1 - y, 0, y - (b.y2 + 1))
    return math.sqrt(dx * dx + dy * dy)
end

-- Belongs at home here: a resident with no player's order, mission or job (jimmyOrder, jimmyMission, jimmyJob: nothing
-- sent them out) standing inside their base or no more than C.belongTiles outside it - pulled out by a fight or a chase,
-- not gone anywhere. HomeCalm counts them as at home, and the base edge (BaseEdge.lua) keeps their fighting inside.
C.belongTiles = 8
function C.belongs(memory, x, y)
    if type(memory) ~= "table" or type(memory.jimmyResident) ~= "table" or memory.jimmyMission ~= nil
            or type(memory.jimmyOrder) == "table" or memory.jimmyJob ~= nil or J.alifeCompanion(memory) then return false end
    local out = C.outsideBy(memory, x, y)
    return out ~= nil and out <= C.belongTiles
end

-- No sweep for this resident now? (see above)
function C.quiet(record, shell, now)
    local m = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if m == nil or R.residentOf(record) == nil or m.jimmyMission ~= nil or R.companionAway(record) then return false end
    if R.alarmed(record) or R.alarmLead(record) ~= nil then return false end
    local perception = ProjectALife and ProjectALife.Perception
    if perception ~= nil then
        if type(perception.engagements) == "table" and perception.engagements[record.uid] ~= nil then return false end
        if type(perception.lastKnownFor) == "function" then
            local ok, lead = pcall(perception.lastKnownFor, record, now)
            if ok and lead ~= nil then return false end
        end
    end
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    return C.inBase(m, x, y)
end

-- The answer for the NPC whose shell data this is, from the cache or asked now. nil: not one of ours.
function C.quietFor(shell, data, now)
    local uid = type(data) == "table" and data.ProjectALifeUID or nil
    if uid == nil then return nil end
    now = tonumber(now) or J.nowMs()
    local hit = C.cache[uid]
    if hit ~= nil and now >= hit.atMs and now - hit.atMs < C.cacheMs then return hit.quiet end
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local record = actors and type(actors.read) == "function" and actors.read(uid) or nil
    local quiet = record ~= nil and C.quiet(record, shell, now) == true
    C.cache[uid] = { atMs = now, quiet = quiet }
    return quiet
end

-- RoomSweep.tick for a resident at a safe base: any sweep on is released (its raised weapon and aim-walk put back), and
-- nothing starts. Returns true when it answered for A-Life.
function C.calm(shell, data, now)
    if not C.quietFor(shell, data, now) then return false end
    local sweep = ProjectALife and ProjectALife.RoomSweep
    local state = sweep and type(sweep.state) == "table" and sweep.state[shell] or nil
    if state ~= nil and type(sweep.release) == "function" then
        pcall(sweep.release, shell, data, state)
        C.metrics.released = C.metrics.released + 1
    end
    C.metrics.calmed = C.metrics.calmed + 1
    return true
end

-- A running generator's noise? An activated generator sounds on every update (IsoGenerator.update ->
-- WorldSoundManager.addSoundRepeating on its own tile; its SoundRadius, 20 by default, halved in a room) and A-Life keeps
-- no source that isn't a character (Investigation.onWorldSound), so each pulse is a fresh "noise" mark, like a stranger's
-- shot. A "noise" mark with no source on the tile of an activated generator is that generator. Marks come and go many
-- times a second there, so the answer is kept by tile for C.machineMs, not by mark.
C.machineMs = 1000
C.machines = C.machines or {}   -- "x:y:z" -> { atMs, yes }

local function runningGenerator(x, y, z)
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return false end
    local _, sq = J.call(cell, "getGridSquare", x, y, z)
    local _, objects = J.call(sq, "getObjects")
    local _, n = J.call(objects, "size")
    for i = 0, (tonumber(n) or 0) - 1 do
        local _, o = J.call(objects, "get", i)
        if J.isa(o, "IsoGenerator") then
            local _, on = J.call(o, "isActivated")
            if on == true then return true end
        end
    end
    return false
end

function C.machineNoise(mark, now)
    if type(mark) ~= "table" or mark.source ~= nil or mark.kind ~= "noise" then return false end
    local x, y = tonumber(mark.x), tonumber(mark.y)
    if x == nil or y == nil then return false end
    x, y = math.floor(x), math.floor(y)
    local z = math.floor(tonumber(mark.z) or 0)
    local key = x .. ":" .. y .. ":" .. z
    now = tonumber(now) or J.nowMs()
    local hit = C.machines[key]
    if hit ~= nil and now >= hit.atMs and now - hit.atMs < C.machineMs then return hit.yes end
    local yes = runningGenerator(x, y, z)
    if hit == nil then   -- (a new tile: the stale ones go)
        for k, v in pairs(C.machines) do if now < v.atMs or now - v.atMs >= C.machineMs then C.machines[k] = nil end end
    end
    C.machines[key] = { atMs = now, yes = yes }
    return yes
end

-- Was this noise made by the resident's own side: a player of theirs (J.isOwnSide), someone of their own crew (the
-- mark's group, A-Life's ProjectALifeGroupId of whoever made it), or a running generator (C.machineNoise: nobody's noise
-- to go and look at)? Never a contact mark: that is their crew calling them to a fight (Investigation.reportContact),
-- with the crew's group on it.
function C.ownNoise(record, mark, now)
    if mark.kind == "contact" then return false end
    if C.machineNoise(mark) then return true end
    local memory = type(record.memory) == "table" and record.memory or {}
    if mark.group ~= nil and memory.groupId ~= nil and mark.group == memory.groupId then return true end
    local source = mark.source
    if source == nil or not J.isa(source, "IsoPlayer") then return false end
    return J.isOwnSide(record, source, now) == true
end

function C.install()
    local sweep = ProjectALife and ProjectALife.RoomSweep
    if type(sweep) ~= "table" then return end
    J.wrap("residents", "ProjectALife.RoomSweep", "tick", function(original)
        return function(shell, data, now, ...)
            if J.enabled("residents") then
                local ok, calmed = pcall(C.calm, shell, data, now)
                if ok and calmed then return false end
            end
            return original(shell, data, now, ...)
        end
    end)
end

return C
