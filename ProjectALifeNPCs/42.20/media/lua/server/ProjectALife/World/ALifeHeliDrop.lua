require "ProjectALife/World/ALifeHeliOrbit"
require "ProjectALife/World/ALifeHeliBody"
require "ProjectALife/Anim/ALifeRappel2"

ProjectALife = ProjectALife or {}

local Orbit = ProjectALife.HeliOrbit

local Drop = {
    adapters = {},
    settings = {
        gapMs = 1300,
        ropeMs = 3,
        sideTiles = 1.5,
        objectiveMs = 300000,
        landTiles = 0.4,
        ropeTimeoutS = 14,
        pullFloors = 0.8,
        hideAfterPulls = 6,
        spotSearch = 2,
        waterRadius = 12,
    },
    metrics = { begun = 0, landed = 0, lost = 0, forced = 0, finished = 0, timeouts = 0, pulls = 0, hidden = 0, respotted = 0 },
}
ProjectALife.HeliDrop = Drop

function Drop.reset()
    Drop.adapters = {}
    Drop.noLandSeen = {}
    Drop.metrics = { begun = 0, landed = 0, lost = 0, forced = 0, finished = 0, timeouts = 0, pulls = 0, hidden = 0, respotted = 0 }
end

function Drop.log(line)
    if type(Drop.adapters.log) == "function" then return Drop.adapters.log(line) end
    print("[ALIFE-HELI] " .. tostring(line))
end

function Drop.alive(member)
    if type(Drop.adapters.alive) == "function" then return Drop.adapters.alive(member) end
    local npc = member ~= nil and member.npc or nil
    if npc == nil then return false end
    local ok, dead = pcall(function() return npc:isDead() end)
    return ok and dead ~= true
end

function Drop.leave(member, flight)
    if type(Drop.adapters.leave) == "function" then return Drop.adapters.leave(member, flight) end
    local npc, car = member.npc, member.vehicle
    pcall(function()
        if car ~= nil and npc:getVehicle() == car then car:exitRSync(npc) end
        npc:setCollidable(false)
        npc:setVariable("ALifeRappel", true)
        if ProjectALife.Anim3 ~= nil then ProjectALife.Anim3.rappel(npc, true) end
        if ProjectALife.Rappel2 ~= nil then ProjectALife.Rappel2.start(npc) end
    end)
end

function Drop.pose(member, kind)
    if type(Drop.adapters.pose) == "function" then return Drop.adapters.pose(member, kind) end
    local npc = member.npc
    local rope = ProjectALife.HeliRope
    local throwVar = rope ~= nil and rope.data.throwVar or "ALifeRopeThrow"
    pcall(function()
        if kind == "throw" then
            npc:clearVariable("ALifeRappel")
            if ProjectALife.Anim3 ~= nil then ProjectALife.Anim3.rappel(npc, false) end
            if ProjectALife.Rappel2 ~= nil then ProjectALife.Rappel2.stop(npc) end
            npc:setVariable(throwVar, true)
            if ProjectALife.RappelNet ~= nil then ProjectALife.RappelNet.push(npc) end
        else
            npc:clearVariable(throwVar)
            npc:setVariable("ALifeRappel", true)
            if ProjectALife.Anim3 ~= nil then ProjectALife.Anim3.rappel(npc, true) end
            if ProjectALife.Rappel2 ~= nil then ProjectALife.Rappel2.start(npc) end
        end
    end)
end

function Drop.place(member, x, y, floors)
    if type(Drop.adapters.place) == "function" then return Drop.adapters.place(member, x, y, floors) end
    local npc = member.npc
    pcall(function()
        npc:setX(x) npc:setY(y) npc:setZ(floors)
        if type(npc.setNextX) == "function" then npc:setNextX(x) npc:setNextY(y) end
        if type(npc.setLastX) == "function" then npc:setLastX(x) npc:setLastY(y) end
        if type(npc.setLastZ) == "function" then npc:setLastZ(floors) end
        if type(npc.setFallTime) == "function" then npc:setFallTime(0) end
        if type(npc.setLastFallSpeed) == "function" then npc:setLastFallSpeed(0) end
    end)
end

function Drop.read(member)
    if type(Drop.adapters.read) == "function" then return Drop.adapters.read(member) end
    local value
    pcall(function() value = tonumber(member.npc:getZ()) end)
    return value
end

function Drop.hide(member, on)
    if type(Drop.adapters.hide) == "function" then return Drop.adapters.hide(member, on) end
    pcall(function()
        local count = 1
        if type(getNumActivePlayers) == "function" then count = math.max(1, math.min(4, tonumber(getNumActivePlayers()) or 1)) end
        for index = 0, count - 1 do
            member.npc:setAlpha(index, on and 0 or 1)
            member.npc:setTargetAlpha(index, on and 0 or 1)
        end
    end)
end

function Drop.waterGuard()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("drop_water_guard") == true
end

function Drop.isWater(x, y)
    if type(Drop.adapters.water) == "function" then return Drop.adapters.water(x, y) == true end
    if type(getCell) ~= "function" then return false end
    local water = false
    pcall(function()
        local square = getCell():getGridSquare(math.floor(x), math.floor(y), 0)
        local policy = ProjectALife.SpawnPolicy
        if square ~= nil and policy ~= nil and type(policy.squareIsWater) == "function" then
            water = policy.squareIsWater(square) == true
        end
    end)
    return water
end

function Drop.freeSquare(x, y)
    local free = false
    if type(Drop.adapters.free) == "function" then
        free = Drop.adapters.free(x, y)
    elseif type(getCell) ~= "function" then
        return true
    else
        pcall(function()
            local square = getCell():getGridSquare(math.floor(x), math.floor(y), 0)
            free = square ~= nil and square:isFree(false) == true
        end)
    end
    if free and Drop.waterGuard() and Drop.isWater(x, y) then return false end
    return free
end

function Drop.landNear(x, y, radius, from, nearest)
    for ring = from or 0, radius do
        local bx, by, best
        for dx = -ring, ring do
            for dy = -ring, ring do
                if math.max(math.abs(dx), math.abs(dy)) == ring and Drop.freeSquare(x + dx, y + dy) then
                    if nearest ~= true then return x + dx, y + dy end
                    local d = dx * dx + dy * dy
                    if best == nil or d < best then bx, by, best = x + dx, y + dy, d end
                end
            end
        end
        if best ~= nil then return bx, by end
    end
    return nil
end

function Drop.noLand(flight, x, y)
    local key = flight ~= nil and tostring(flight.id) or "?"
    Drop.metrics.noLand = (Drop.metrics.noLand or 0) + 1
    Drop.noLandSeen = Drop.noLandSeen or {}
    if Drop.noLandSeen[key] then return end
    Drop.noLandSeen[key] = true
    Drop.log("drop_no_land flight=" .. key .. " at " .. math.floor(x or 0) .. "," .. math.floor(y or 0))
end

function Drop.spot(x, y)
    if Drop.freeSquare(x, y) then return x, y end
    local reach = Drop.settings.spotSearch
    local lx, ly = Drop.landNear(x, y, reach, 1)
    if lx ~= nil then
        Drop.metrics.respotted = Drop.metrics.respotted + 1
        return lx, ly
    end
    if Drop.waterGuard() and Drop.isWater(x, y) then
        lx, ly = Drop.landNear(x, y, Drop.settings.waterRadius + 2, reach + 1, true)
        if lx ~= nil then
            Drop.metrics.relocated = (Drop.metrics.relocated or 0) + 1
            return lx, ly
        end
    end
    return x, y
end

function Drop.land(member, x, y)
    if type(Drop.adapters.land) == "function" then return Drop.adapters.land(member, x, y) end
    local npc = member.npc
    pcall(function()
        npc:setCollidable(true)
        npc:clearVariable("ALifeRappel")
        npc:clearVariable("ALifeRopeThrow")
        if ProjectALife.Anim3 ~= nil then ProjectALife.Anim3.rappel(npc, false) end
        if ProjectALife.Rappel2 ~= nil then ProjectALife.Rappel2.land(npc) end
    end)
    local arrival = ProjectALife.HeliArrival
    if arrival ~= nil and type(arrival.releaseMember) == "function" then arrival.releaseMember(member) end
end

function Drop.objective(flight, member, now)
    if type(Drop.adapters.objective) == "function" then return Drop.adapters.objective(flight, member, now) end
    local registry = ProjectALife.ActorRegistry
    if registry == nil or member.uid == nil then return false end
    local actor = registry.read(member.uid)
    if actor == nil or actor.lifecycle == "dead" then return false end
    local x, y = flight.objectiveX or flight.centreX, flight.objectiveY or flight.centreY
    registry.updateTransient(actor.uid, actor.revision, function(record)
        record.memory.arrivalObjective = { x = x, y = y, z = 0, untilMs = now + Drop.settings.objectiveMs }
        record.memory.rappelLandedAtMs = now
    end)
    return true
end

function Drop.side(flight, index)
    local turn = index % 2 == 1 and 1 or -1
    local heading = flight.heading or 0
    local reach = Drop.settings.sideTiles * turn
    return math.cos(heading + math.pi / 2) * reach, math.sin(heading + math.pi / 2) * reach
end

function Drop.begin(flight, now)
    local queue = {}
    for _, member in ipairs(flight.held or {}) do
        if tonumber(member.seat) ~= 0 and member.npc ~= nil then queue[#queue + 1] = member end
    end
    table.sort(queue, function(a, b) return (tonumber(a.seat) or 0) > (tonumber(b.seat) or 0) end)
    local state = { queue = queue, active = {}, nextAt = now, started = now, count = #queue, landed = 0, index = 0 }
    flight.drop = state
    Drop.metrics.begun = Drop.metrics.begun + 1
    Drop.log("rappel begins: flight=" .. tostring(flight.id) .. " men=" .. #queue)
    if ProjectALife.AudioWireServer ~= nil then ProjectALife.AudioWireServer.heliDoor(flight, true) end
    return state
end

function Drop.forget(flight, member)
    for index = #(flight.held or {}), 1, -1 do
        if flight.held[index] == member then table.remove(flight.held, index) end
    end
    for index = #(flight.crew or {}), 1, -1 do
        if flight.crew[index].uid == member.uid then table.remove(flight.crew, index) end
    end
end

function Drop.touchdown(flight, entry, now)
    local member = entry.member
    local ox, oy = Drop.side(flight, entry.index)
    local x, y = Drop.spot(flight.x + ox, flight.y + oy)
    Drop.place(member, x, y, 0)
    if flight.drop ~= nil and flight.drop.hidden then Drop.hide(member, false) end
    Drop.land(member, x, y)
    Drop.forget(flight, member)
    Drop.objective(flight, member, now)
    flight.drop.landed = flight.drop.landed + 1
    Drop.metrics.landed = Drop.metrics.landed + 1
end

function Drop.lose(flight, entry)
    Drop.forget(flight, entry.member)
    Drop.metrics.lost = Drop.metrics.lost + 1
end

function Drop.floors(metres)
    return metres / (ProjectALife.HeliBody ~= nil and ProjectALife.HeliBody.metresPerFloor or 2.44949)
end

function Drop.step(flight, now, dt)
    if ProjectALife.Rappel2 ~= nil then ProjectALife.Rappel2.tick(now) end
    if type(flight) ~= "table" or flight.kind ~= "drop" then return false end
    local state = flight.drop
    if flight.phase == "leaving" or flight.phase == "done" then
        if state ~= nil and #state.active > 0 then Drop.forceLand(flight, now) end
        return false
    end
    if flight.phase ~= "hovering" or flight.rope ~= true then return false end
    if state == nil and Drop.waterGuard() and Drop.isWater(flight.x, flight.y)
            and Drop.landNear(flight.x, flight.y, Drop.settings.waterRadius, 0) == nil then
        Drop.noLand(flight, flight.x, flight.y)
        flight.dropDone = true
        return false
    end
    state = state or Drop.begin(flight, now)
    dt = tonumber(dt) or 0
    local cleared = {}
    for index, entry in ipairs(state.active) do
        if not Drop.alive(entry.member) then
            Drop.lose(flight, entry)
            cleared[#cleared + 1] = index
        else
            if entry.throwUntil ~= nil and now >= entry.throwUntil then
                entry.throwUntil = nil
                Drop.pose(entry.member, "descend")
            end
            if entry.throwUntil == nil then
                entry.metres = math.max(0, entry.metres - Drop.settings.ropeMs * dt)
                entry.age = (entry.age or 0) + dt
            end
            local seen = Drop.read(entry.member)
            if state.hidden ~= true and seen ~= nil and entry.floors ~= nil and seen < entry.floors - Drop.settings.pullFloors then
                state.pulls = (state.pulls or 0) + 1
                Drop.metrics.pulls = Drop.metrics.pulls + 1
                if state.pulls >= Drop.settings.hideAfterPulls then
                    state.hidden = true
                    Drop.metrics.hidden = Drop.metrics.hidden + 1
                    Drop.log("rappel falls back to a hidden descent: the engine keeps pulling the men down, flight=" .. tostring(flight.id))
                    for _, other in ipairs(state.active) do Drop.hide(other.member, true) end
                end
            end
            local x, y = Drop.side(flight, entry.index)
            entry.floors = state.hidden and 0 or Drop.floors(entry.metres)
            Drop.place(entry.member, flight.x + x, flight.y + y, entry.floors)
            if entry.age >= Drop.settings.ropeTimeoutS then
                Drop.metrics.timeouts = Drop.metrics.timeouts + 1
                Drop.log("rappel timeout, the man is put on the ground: flight=" .. tostring(flight.id) .. " uid=" .. tostring(entry.member.uid))
                entry.metres = 0
            end
            if entry.metres <= Drop.settings.landTiles then
                Drop.touchdown(flight, entry, now)
                cleared[#cleared + 1] = index
            end
        end
    end
    for position = #cleared, 1, -1 do table.remove(state.active, cleared[position]) end
    if #state.queue > 0 and now >= state.nextAt and #state.active < 2 then
        local member = table.remove(state.queue, 1)
        if Drop.alive(member) then
            state.index = state.index + 1
            Drop.leave(member, flight)
            if state.hidden then Drop.hide(member, true) end
            local entry = { member = member, index = state.index, metres = flight.heightM, age = 0 }
            state.active[#state.active + 1] = entry
            state.nextAt = now + Drop.settings.gapMs
            local rope = ProjectALife.HeliRope
            if rope ~= nil and state.thrown ~= true and rope.throwOn() then
                state.thrown = true
                entry.throwUntil = now + rope.data.throwMs
                state.nextAt = entry.throwUntil + Drop.settings.gapMs
                Drop.pose(member, "throw")
                rope.noteThrow()
            end
        else
            Drop.lose(flight, { member = member })
        end
    end
    if #state.queue == 0 and #state.active == 0 and not flight.dropDone then
        flight.dropDone = true
        Drop.metrics.finished = Drop.metrics.finished + 1
        Drop.log("rappel done: flight=" .. tostring(flight.id) .. " landed=" .. state.landed .. "/" .. state.count)
        if ProjectALife.AudioWireServer ~= nil then ProjectALife.AudioWireServer.heliDoor(flight, false) end
        if ProjectALife.HeliRope ~= nil then Drop.log(ProjectALife.HeliRope.qa()) end
        if ProjectALife.HeliSafe ~= nil and ProjectALife.HeliSafe.on("helifix3_diag") then Drop.log(ProjectALife.HeliSafe.qa()) end
    end
    return true
end

function Drop.forceLand(flight, now)
    local state = flight.drop
    if state == nil then return 0 end
    local count = 0
    for _, entry in ipairs(state.active) do
        if Drop.alive(entry.member) then
            Drop.touchdown(flight, entry, now)
            count = count + 1
        else
            Drop.lose(flight, entry)
        end
    end
    state.active = {}
    Drop.metrics.forced = Drop.metrics.forced + count
    return count
end

return Drop
