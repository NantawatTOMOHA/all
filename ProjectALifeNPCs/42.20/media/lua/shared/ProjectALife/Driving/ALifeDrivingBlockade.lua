ProjectALife = ProjectALife or {}

local Blockade = {
    settings = {
        stuckMs = 12000,
        stuckTiles = 2.5,
        clearTiles = 6,
        reverseLimit = 4,
        ramMs = 4500,
        ramKmh = 14,
        ramReach = 4,
        ramTiles = 10,
        ramClearTiles = 3,
        giveUpDefaultS = 45,
        giveUpMinS = 15,
        giveUpMaxS = 300,
    },
    light = { ["roadside object"] = true, ["vehicle"] = true },
    metrics = { stuck = 0, cleared = 0, rams = 0, rammed = 0, ramFailed = 0, dismounts = 0, timeouts = 0 },
}
ProjectALife.DrivingBlockade = Blockade

function Blockade.reset()
    Blockade.metrics = { stuck = 0, cleared = 0, rams = 0, rammed = 0, ramFailed = 0, dismounts = 0, timeouts = 0 }
end

function Blockade.log(line)
    local log = ProjectALife.DrivingLog
    if log ~= nil and type(log.add) == "function" and pcall(log.add, tostring(line)) then return end
    print("[ALIFE-CAR] " .. tostring(line))
end

function Blockade.flag(name, fallback)
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) ~= "table" then return fallback end
    local value = vars[name]
    if value == nil then return fallback end
    return value == true
end

function Blockade.enabled()
    return Blockade.flag("Car_Blockade", true)
end

function Blockade.ramAllowed()
    return Blockade.flag("Car_PursuitRam", false)
end

function Blockade.giveUpMs()
    local s = Blockade.settings
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    local value = type(vars) == "table" and tonumber(vars.Car_BlockadeSeconds) or nil
    if value == nil or value ~= value then value = s.giveUpDefaultS end
    return math.max(s.giveUpMinS, math.min(s.giveUpMaxS, math.floor(value))) * 1000
end

function Blockade.readId(vehicle)
    return tostring(vehicle:getId())
end

function Blockade.idOf(s)
    local read, id = pcall(Blockade.readId, s.vehicle)
    if read then return id end
    return "?"
end

function Blockade.readXy(vehicle)
    return vehicle:getX(), vehicle:getY()
end

function Blockade.where(s)
    local read, x, y = pcall(Blockade.readXy, s.vehicle)
    if not read then return nil, nil end
    return x, y
end

function Blockade.skip(s)
    return s.braking or s.exitAt or s.exitRequested or s.terrainWaiting or (s.manual and s.systemArrival ~= true and s.carAction ~= true
        and not (ProjectALife.Cars6 ~= nil and ProjectALife.Cars6.npcCar(s))) or s.detaching
        or s.started == nil or (s.route == nil and s.straightGoal == nil) or s.bail ~= nil or s.drivePending or s.parkPending
        or (s.phase ~= nil and s.phase ~= "driving")
end

function Blockade.dismount(s, why, kind, now)
    if s.bail ~= nil then return false end
    local x, y = Blockade.where(s)
    if x == nil then return false end
    s.bail = { why = tostring(why), kind = tostring(kind or "blockade"), at = now }
    s.ram, s.ramCap = nil, nil
    if type(s.pursuit) == "table" then
        s.pursuit.over, s.pursuit.why = true, "bail"
    end
    s.route, s.waypoint = { { x = x, y = y, kind = "dismount" } }, 1
    local n = s.navigation
    if type(n) == "table" then
        n.path, n.search, n.reverse = nil, nil, nil
        n.offPath, n.retryAt, n.scanAt = true, 0, 0
        n.obstacle, n.clearDistance = nil, math.huge
    end
    s.reversing, s.plannedReverse = nil, nil
    Blockade.metrics.dismounts = Blockade.metrics.dismounts + 1
    return true
end

function Blockade.obstacleOf(s)
    local n = s.navigation
    local o = type(n) == "table" and n.obstacle or s.obstacle
    if type(o) ~= "table" then return nil end
    return o
end

function Blockade.describe(s)
    local o = Blockade.obstacleOf(s)
    local n = s.navigation
    if o == nil then return "none", -1, type(n) == "table" and tonumber(n.reverseTotal) or 0 end
    return tostring(o.reason), tonumber(o.distance) or -1, type(n) == "table" and tonumber(n.reverseTotal) or 0
end

function Blockade.startRam(s, now)
    local car = s.vehicle
    local heading = tonumber(s.heading)
    local x, y = Blockade.where(s)
    if heading == nil or x == nil then return false end
    local settings = Blockade.settings
    s.ram = { untilMs = now + settings.ramMs, x = x, y = y, heading = heading }
    s.ramCap = settings.ramKmh / 3.6
    s.speedGuard = math.max(s.speedGuard or 0, s.ramCap)
    Blockade.metrics.rams = Blockade.metrics.rams + 1
    return true
end

function Blockade.holdRam(s, now)
    local n = s.navigation
    local ram = s.ram
    if type(n) ~= "table" or ram == nil then return end
    local x, y = Blockade.where(s)
    if x == nil then return end
    local heading = tonumber(s.heading) or ram.heading
    local reach = Blockade.settings.ramTiles
    n.path = { { x = x, y = y, h = heading, dir = 1 }, { x = x + math.cos(heading) * reach, y = y + math.sin(heading) * reach, h = heading, dir = 1 } }
    n.index, n.complete, n.hasManeuver, n.search = 1, false, false, nil
    n.goalIndex = s.waypoint
    n.retryAt = now + 1000
    n.offPath, n.obstacle, n.clearDistance, n.tight = false, nil, math.huge, false
end

function Blockade.endRam(s, now)
    s.ram, s.ramCap = nil, nil
    local n = s.navigation
    if type(n) == "table" then n.path, n.search, n.retryAt, n.scanAt = nil, nil, 0, 0 end
end

function Blockade.clear(s, now)
    local b = s.blockade
    if b ~= nil and b.active then
        Blockade.metrics.cleared = Blockade.metrics.cleared + 1
        Blockade.log(string.format("blockade cleared: car=%s after %.0f s", Blockade.idOf(s), (now - b.since) / 1000))
    end
    s.blockade = nil
end

function Blockade.decide(s, now, b, trigger)
    local reason, distance, reverses = Blockade.describe(s)
    local o = Blockade.obstacleOf(s)
    local light = o ~= nil and o.moving ~= true and Blockade.light[reason] == true and distance >= 0 and distance <= Blockade.settings.ramReach
    if Blockade.ramAllowed() and light then
        if Blockade.startRam(s, now) then
            b.ramming = true
            Blockade.log(string.format("blockade: ram begins car=%s obstacle=%s distance=%.1f trigger=%s", Blockade.idOf(s), reason, distance, tostring(trigger)))
            return "ram"
        end
    end
    Blockade.log(string.format("blockade: giving up the road car=%s obstacle=%s distance=%.1f reverses=%d trigger=%s ram=%s -> crew dismounts",
        Blockade.idOf(s), reason, distance, reverses, tostring(trigger), Blockade.ramAllowed() and (light and "refused" or "obstacle not light") or "off"))
    Blockade.dismount(s, "blocked_" .. reason:gsub(" ", "_"), "blockade", now)
    return "dismount"
end

function Blockade.tick(s, now, speed)
    if type(s) ~= "table" or not Blockade.enabled() then return nil end
    local settings = Blockade.settings
    if s.ram ~= nil then
        local x, y = Blockade.where(s)
        local ram = s.ram
        local moved = x ~= nil and math.sqrt((x - ram.x) ^ 2 + (y - ram.y) ^ 2) or 0
        if moved >= settings.ramClearTiles then
            Blockade.metrics.rammed = Blockade.metrics.rammed + 1
            Blockade.log(string.format("blockade: ram cleared car=%s after %.1f tiles", Blockade.idOf(s), moved))
            Blockade.endRam(s, now)
            s.blockade = nil
            return "rammed"
        end
        if now >= ram.untilMs then
            Blockade.metrics.ramFailed = Blockade.metrics.ramFailed + 1
            Blockade.log(string.format("blockade: ram failed car=%s moved %.1f tiles -> crew dismounts", Blockade.idOf(s), moved))
            Blockade.dismount(s, "ram_failed", "blockade", now)
            return "dismount"
        end
        Blockade.holdRam(s, now)
        return "ramming"
    end
    if Blockade.skip(s) then
        s.blockade = nil
        return nil
    end
    local x, y = Blockade.where(s)
    if x == nil then return nil end
    local b = s.blockade
    if b == nil then
        b = { mark = { x = x, y = y, at = now } }
        s.blockade = b
        return nil
    end
    local mark = b.mark
    local moved = math.sqrt((x - mark.x) ^ 2 + (y - mark.y) ^ 2)
    if moved >= settings.stuckTiles and not (b.active and moved < settings.clearTiles) then
        Blockade.clear(s, now)
        s.blockade = { mark = { x = x, y = y, at = now } }
        return "moving"
    end
    local stuckFor = now - mark.at
    if stuckFor < settings.stuckMs then return nil end
    if not b.active then
        b.active, b.since = true, mark.at
        local reason, distance, reverses = Blockade.describe(s)
        b.reverses = reverses
        Blockade.metrics.stuck = Blockade.metrics.stuck + 1
        Blockade.log(string.format("blockade: car=%s has not moved %.1f tiles in %.0f s obstacle=%s distance=%.1f reverses=%d",
            Blockade.idOf(s), moved, stuckFor / 1000, reason, distance, reverses))
    end
    local n = s.navigation
    local noRoom = type(n) == "table" and n.noReverseSpace == true
    local _, _, reverses = Blockade.describe(s)
    local timeUp = now - b.since >= Blockade.giveUpMs()
    if timeUp or noRoom or reverses - (b.reverses or 0) >= settings.reverseLimit then
        if not b.decided then
            b.decided = true
            if timeUp then Blockade.metrics.timeouts = Blockade.metrics.timeouts + 1 end
            return Blockade.decide(s, now, b, timeUp and "time" or noRoom and "no_room" or "reverse_limit")
        end
    end
    return "blocked"
end

return Blockade
