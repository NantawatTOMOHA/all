require "ProjectALife/Driving/ALifeVehicleList"
require "ProjectALife/Driving/ALifeCarSpawnCondition"
require "ProjectALife/Driving/ALifeCarHullHealth"
require "ProjectALife/Driving/ALifeCarHullGuard"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Driving/ALifeCarOffline"
require "ProjectALife/Driving/ALifeVehicleArrivals"
require "ProjectALife/Offline/ALifeSquadLedger"
require "ProjectALife/Driving/ALifeCarBaseGuard"
require "ProjectALife/Driving/ALifeCarPowerGuard"

local CO = ProjectALife.CarOffline
local W = CO.world

function W.nowMs()
    return getTimestampMs()
end

function W.hours()
    local hours = 0
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return hours
end

function W.ledger()
    return ProjectALife.SquadLedger
end

function W.owner()
    return ProjectALife.VehicleArrivals.owner()
end

function W.car(id, squad)
    if id == nil or type(getVehicleById) ~= "function" then return nil end
    local ok, car = pcall(getVehicleById, id)
    if ok and car ~= nil then
        if squad ~= nil then
            local tag = car:getModData().ProjectALifeCarOffline
            if type(tag) ~= "table" or tag.squad ~= squad.id or tag.gen ~= CO.lock(squad).gen then return nil end
        end
        return car
    end
    return nil
end

function W.id(car)
    return car:getId()
end

function W.position(car)
    return car:getX(), car:getY()
end

function W.squareLoaded(x, y)
    if type(getCell) ~= "function" then return false end
    local cell = getCell()
    return cell ~= nil and cell:getGridSquare(math.floor(x), math.floor(y), 0) ~= nil
end

function W.players()
    local out = {}
    local locator = ProjectALife.PlayerLocator
    if locator == nil then return out end
    pcall(function()
        for _, player in ipairs(locator.list()) do
            local position = locator.position(player)
            if position ~= nil then out[#out + 1] = { x = position.x, y = position.y, player = player } end
        end
    end)
    return out
end

function W.nearestPlayer(x, y)
    local best, bestD
    for _, p in ipairs(W.players()) do
        local d = CO.dist(p.x, p.y, x, y)
        if bestD == nil or d < bestD then best, bestD = p.player, d end
    end
    return best
end

function W.faction(uid)
    local registry = ProjectALife.ActorRegistry
    local actor = registry ~= nil and (registry.peek or registry.read)(uid) or nil
    return actor ~= nil and actor.factionId or nil
end

function W.snapshot(car)
    local rec = { script = car:getScriptName(), x = car:getX(), y = car:getY(), parts = {} }
    rec.carHealth = ProjectALife.CarHullHealth.snapshot(car)
    local data = type(car.getModData) == "function" and car:getModData() or nil
    rec.retainCrew = type(data) == "table" and data.ProjectALifeRetainCrew == true or nil
    for index = 0, car:getPartCount() - 1 do
        local part = car:getPartByIndex(index)
        rec.parts[part:getId()] = part:getCondition()
    end
    -- A live NPC car holds its engine at 100; save the engine's own condition instead.
    local guard = ProjectALife.CarHullGuard
    rec.engineNative = guard and guard.native(car) or nil
    if rec.engineNative ~= nil and (rec.parts.Engine or 0) > 0 then rec.parts.Engine = rec.engineNative end
    local tank = car:getPartById("GasTank")
    if tank ~= nil and tank:getContainerCapacity() > 0 then
        rec.fuel = tank:getContainerContentAmount() / tank:getContainerCapacity()
    end
    rec.engine = car:isEngineRunning() == true
    rec.engineQuality = car:getEngineQuality()
    rec.batteryCharge = car:getBatteryCharge()
    local battery = car:getPartById("Battery")
    rec.batteryInstalled = battery ~= nil and battery:getInventoryItem() ~= nil
    pcall(function() rec.skin = car:getSkinIndex() end)
    pcall(function() rec.hue, rec.sat, rec.val = car.colorHue, car.colorSaturation, car.colorValue end)
    pcall(function() rec.rust = car:getRust() end)
    return rec
end

function W.restore(car, rec)
    if rec.carHealth ~= nil and not ProjectALife.CarHullHealth.restore(car, rec.carHealth) then
        return false, "Invalid saved car HP."
    end
    local battery = car:getPartById("Battery")
    if battery ~= nil then
        if rec.batteryInstalled == true and battery:getInventoryItem() == nil then battery:repair() end
        if rec.batteryInstalled == false and battery:getInventoryItem() ~= nil then
            battery:setInventoryItem(nil)
            car:transmitPartItem(battery)
        end
    end
    for index = 0, car:getPartCount() - 1 do
        local part = car:getPartByIndex(index)
        local condition = rec.parts ~= nil and rec.parts[part:getId()] or nil
        if condition ~= nil then
            part:setCondition(condition)
            local item = part:getInventoryItem()
            if item ~= nil then
                item:setCondition(condition)
                part:doInventoryItemStats(item, part:getMechanicSkillInstaller())
            end
            car:transmitPartCondition(part)
            car:transmitPartItem(part)
        end
    end
    local tank = car:getPartById("GasTank")
    if tank ~= nil and rec.fuel ~= nil and tank:getContainerCapacity() > 0 then
        tank:setContainerContentAmount(tank:getContainerCapacity() * rec.fuel)
        car:transmitPartModData(tank)
    end
    local cell = battery ~= nil and battery:getInventoryItem() or nil
    if cell ~= nil and rec.batteryCharge ~= nil then
        cell:setUsedDelta(math.max(0, math.min(1, rec.batteryCharge)))
        car:transmitPartUsedDelta(battery)
    end
    if rec.hue ~= nil and rec.sat ~= nil and rec.val ~= nil then
        pcall(function() car:setColorHSV(rec.hue, rec.sat, rec.val) car:transmitColorHSV() end)
    end
    if rec.rust ~= nil then pcall(function() car:setRust(rec.rust) car:transmitRust() end) end
    local engine = rec.engineQuality or (rec.parts ~= nil and rec.parts.Engine) or 100
    ProjectALife.CarPowerGuard.write(car, engine, { owned = true, power = car:getScript():getEngineForce() })
    car:transmitEngine()
    car:setHotwired(false)
    car:updatePartStats()
    car:updateBulletStats()
    if rec.newCar == true then
        local ready, why = ProjectALife.CarSpawnCondition.prepare(car)
        if not ready then return false, why end
    end
    -- An exhausted pool keeps the engine dead. With HP left the engine keeps its own saved
    -- condition; the hull guard raises it only while an NPC drives.
    local pool = ProjectALife.CarHullHealth.read(car)
    if pool and pool.current <= 0 then
        local enginePart = car:getPartById("Engine")
        if enginePart and enginePart:getCondition() ~= 0 then
            enginePart:setCondition(0)
            car:transmitPartCondition(enginePart)
        end
        local guard = ProjectALife.CarHullGuard
        if guard then guard.remember(car, rec.engineNative) end
    end
    car:setHeadlightsOn(ProjectALife.VehicleArrivalVehicle.night())
    if type(car.getModData) == "function" then
        local data = car:getModData()
        if type(data) == "table" then data.ProjectALifeRetainCrew = rec.retainCrew == true or nil end
    end
    return true
end

function W.direction(heading)
    local angle = -heading
    local index = math.floor(angle / (math.pi / 4) + 0.5)
    if index < 0 then index = index + 8 end
    if index >= 8 then index = index - 8 end
    local directions = { [0] = 6, [1] = 7, [2] = 0, [3] = 1, [4] = 2, [5] = 3, [6] = 4, [7] = 5 }
    return directions[index]
end

function W.tag(car, squad, gen)
    local data = car:getModData()
    data.ProjectALifeCarOffline = { squad = squad, gen = gen }
end

function W.untag(car)
    car:getModData().ProjectALifeCarOffline = nil
end

function W.taggedCars()
    local out = {}
    if type(getCell) ~= "function" then return out end
    local cell = getCell()
    local list = cell ~= nil and cell:getVehicles() or nil
    if list == nil then return out end
    ProjectALife.VehicleList.eachIn(list, function(car)
        if car == nil or car.getModData == nil then return end
        local ok, data = pcall(car.getModData, car)
        local tag = ok and type(data) == "table" and data.ProjectALifeCarOffline or nil
        if type(tag) == "table" and tag.squad ~= nil then
            out[#out + 1] = { car = car, id = car:getId(), squad = tag.squad, gen = tonumber(tag.gen) or 0 }
        end
    end)
    return out
end

function W.createCar(rec, x, y, heading, squad, gen)
    if not ProjectALife.Options.carsEnabled() then return nil, "off" end
    if type(addVehicleDebug) ~= "function" then return nil, "no_spawn_api" end
    local guard = ProjectALife.CarBaseGuard
    if guard ~= nil and guard.refuses(x, y) then return nil, "near_base" end
    if guard ~= nil and type(guard.ambientRefusal) == "function" then
        local close = guard.ambientRefusal(x, y)
        if close ~= nil then
            local lab = ProjectALife.Experiments
            if lab == nil or not lab.enabled("cars_day_fix") then return nil, close end
            local cs = ProjectALife.CarsStart
            W.distFails = W.distFails or {}
            local n = (W.distFails[squad] or 0) + 1
            W.distFails[squad] = n
            local released = cs ~= nil and type(cs.state) == "table" and type(cs.state.relaxed) == "table" and cs.state.relaxed[squad] == true
            if not (released or n >= 3) or type(guard.viewRefusal) ~= "function" or guard.viewRefusal(x, y) ~= nil then return nil, close end
        end
    end
    if W.distFails ~= nil then W.distFails[squad] = nil end
    local lane = ProjectALife.Cars9
    if lane ~= nil then
        local px, py, why = lane.placeAt(x, y, heading)
        if px == nil then return nil, why end
        x, y = px, py
    end
    local square = getCell():getGridSquare(math.floor(x), math.floor(y), 0)
    if square == nil then return nil, "unloaded" end
    local skin = tonumber(rec.skin)
    local car = addVehicleDebug(rec.script, IsoDirections.fromIndex(W.direction(heading or 0)), skin ~= nil and skin or -1, square)
    if car == nil then return nil, "refused" end
    local ok, restored, why = pcall(W.restore, car, rec)
    if not ok or restored == false then
        pcall(car.permanentlyRemove, car)
        return nil, "restore:" .. tostring(ok and (why or "failed") or restored)
    end
    W.tag(car, squad, gen)
    local seatOk = car:isSeatInstalled(0) and ProjectALife.DrivingEntry.point(car, 0) ~= nil
    if not seatOk then
        pcall(car.permanentlyRemove, car)
        return nil, "no_driver_seat"
    end
    local demo = ProjectALife.DrivingDemo
    if demo ~= nil and type(demo.freeWheels) == "function" then
        pcall(demo.freeWheels, car, getTimestampMs())
    end
    return car
end

function W.clientSide()
    return type(isClient) == "function" and isClient() == true and not (type(isServer) == "function" and isServer() == true)
end

function W.playerSeated(car)
    if type(car.getMaxPassengers) ~= "function" then return false end
    for seat = 0, car:getMaxPassengers() - 1 do
        local who = car:getCharacter(seat)
        if who ~= nil and instanceof(who, "IsoPlayer") then return true end
    end
    return false
end

function W.claimed(car)
    local ok, data = pcall(car.getModData, car)
    return ok and type(data) == "table" and data.ProjectALifeCarClaimed == true
end

function W.claim(car)
    car:getModData().ProjectALifeCarClaimed = true
end

function W.usableSeats(car)
    local out = {}
    for seat = 0, car:getMaxPassengers() - 1 do
        if car:isSeatInstalled(seat) and car:getCharacter(seat) == nil and ProjectALife.DrivingEntry.point(car, seat) ~= nil then
            out[#out + 1] = seat
        end
    end
    return out
end

function W.installSeat(car, seat)
    if seat == nil or seat < 0 or seat >= car:getMaxPassengers() then return false end
    if car:isSeatInstalled(seat) then return true end
    local part = car:getPartForSeatContainer(seat)
    if part == nil or part:getInventoryItem() ~= nil or VehicleUtils == nil or type(VehicleUtils.createPartInventoryItem) ~= "function" then
        return false
    end
    local ok = pcall(VehicleUtils.createPartInventoryItem, part)
    if not ok or part:getInventoryItem() == nil then return false end
    car:transmitPartItem(part)
    car:transmitPartCondition(part)
    return car:isSeatInstalled(seat)
end

function W.playerKeeps(car, quiet)
    local sweep = ProjectALife.CarSweep
    return sweep ~= nil and type(sweep.keepWhy) == "function" and sweep.keepWhy(car, quiet) ~= nil
end

function W.removeCar(car)
    if car == nil then return false end
    for seat = 0, car:getMaxPassengers() - 1 do
        if car:getCharacter(seat) then return false end
    end
    if CO.guardOn() and (W.playerSeated(car) or W.claimed(car)) then return false end
    if W.playerKeeps(car) then return false end
    local demo = ProjectALife.DrivingDemo
    if demo ~= nil and type(demo.restoreWheels) == "function" then pcall(demo.restoreWheels, car) end
    local ok = pcall(car.permanentlyRemove, car)
    return ok
end

function W.actor(uid)
    local registry = ProjectALife.ActorRegistry
    return registry ~= nil and (registry.peek or registry.read)(uid) or nil
end

function W.crewState(spec)
    local actor = W.actor(spec.uid)
    if actor == nil then return "missing" end
    if actor.lifecycle == "dead" or spec.deathGeneration ~= nil then return "dead" end
    return "ok"
end

function W.crewBody(spec)
    local actor = W.actor(spec.uid)
    local demo = ProjectALife.DrivingDemo
    if actor == nil or actor.lifecycle ~= "active" then return nil end
    local npc = demo.findNpc(spec.uid, actor.generation)
    if npc == nil or npc:isDead() then return nil end
    return npc, actor.generation
end

function W.bodyReady(spec)
    return W.crewBody(spec) ~= nil
end

function W.stow(car, spec, squad, x, y)
    local registry = ProjectALife.ActorRegistry
    local npc = W.crewBody(spec)
    if npc ~= nil and car ~= nil then
        pcall(function()
            local seats = ProjectALife.DrivingSeats
            if (seats and seats.vehicle(npc) or npc:getVehicle()) == car then
                if seats then seats.exit(car, npc) else car:exitRSync(npc) end
            end
            ProjectALife.DrivingEntry.clear(npc)
            npc:setCollidable(true)
        end)
    end
    local actor = registry.read(spec.uid)
    if actor == nil then return false end
    if actor.lifecycle == "active" then
        local ok, done, why = pcall(ProjectALife.SpawnService.dehydrate, spec.uid, "render_out")
        if ok and done ~= true and why == "actor_persistent" then
            registry.update(spec.uid, actor.revision, function(record)
                record.memory.admin.persistent = false
                record.memory.carCrewAdmin = true
            end)
            pcall(ProjectALife.SpawnService.dehydrate, spec.uid, "render_out")
        end
        actor = registry.read(spec.uid)
        if actor == nil or actor.lifecycle ~= "dormant" then return false end
    end
    registry.update(spec.uid, actor.revision, function(record)
        record.worldPosition = { x = x, y = y, z = 0 }
        record.memory.persistent = true
        record.memory.squadId = squad
        record.memory.carCrew = { squad = squad, seat = spec.seat }
    end)
    return true
end

function W.unstow(spec, squad)
    local registry = ProjectALife.ActorRegistry
    local actor = registry.read(spec.uid)
    if actor == nil then return false end
    local claim = actor.memory.carCrew
    if claim == nil and actor.memory.carCrewPrevious == nil then return true end
    if squad ~= nil and (claim == nil or claim.squad ~= squad) then return true end
    registry.update(spec.uid, actor.revision, function(record)
        local previous = record.memory.carCrewPrevious
        record.memory.squadId = type(previous) == "table" and previous.squadId or nil
        if type(previous) == "table" then record.memory.persistent = previous.persistent end
        record.memory.carCrewPrevious = nil
        record.memory.carCrew = nil
    end)
    return true
end

function W.claimCrew(crew, squad)
    local registry = ProjectALife.ActorRegistry
    for _, spec in ipairs(crew) do
        local actor = W.actor(spec.uid)
        if actor == nil or actor.lifecycle == "dead"
                or actor.memory.carCrew and actor.memory.carCrew.squad ~= squad then return false end
    end
    for _, spec in ipairs(crew) do
        local actor = W.actor(spec.uid)
        if actor == nil or actor.lifecycle == "dead" then return false end
        local changed = registry.update(spec.uid, actor.revision, function(record)
            local memory = record.memory
            if memory.carCrewPrevious == nil then memory.carCrewPrevious = { persistent = memory.persistent, squadId = memory.squadId } end
            memory.persistent, memory.squadId = true, squad
            memory.carCrew = { squad = squad, seat = spec.seat }
        end)
        if changed == nil then return false end
    end
    return true
end

function W.retireNatural(crew)
    local service = ProjectALife.DebugService
    if service == nil or type(service.purgeActor) ~= "function" then return false end
    for _, spec in ipairs(crew or {}) do
        local actor = W.actor(spec.uid)
        if actor and actor.lifecycle == "active" then return false end
    end
    local complete = true
    for _, spec in ipairs(crew or {}) do
        local actor = W.actor(spec.uid)
        if actor then
            local ok, done = pcall(service.purgeActor, actor, "natural_vehicle_expired")
            if not ok or done ~= true then complete = false end
        end
    end
    return complete
end

function W.wake(car, spec, x, y, squad, gen)
    local registry = ProjectALife.ActorRegistry
    local actor = registry.read(spec.uid)
    if actor == nil then return false end
    local door = ProjectALife.DrivingEntry.point(car, spec.seat) or { x = x, y = y }
    registry.update(spec.uid, actor.revision, function(record)
        record.worldPosition = { x = door.x, y = door.y, z = 0 }
        if record.memory.carCrewAdmin == true and type(record.memory.admin) == "table" then
            record.memory.admin.persistent = true
            record.memory.carCrewAdmin = nil
        end
    end)
    ProjectALife.SpawnService.request(spec.uid, "car-offline:" .. tostring(squad) .. ":" .. tostring(gen) .. ":" .. spec.uid,
        spec.uid .. ":" .. tostring(gen), 5000)
    return true
end

function W.dropBinding(id)
    local owner = W.owner()
    local D = ProjectALife.DrivingDemo
    if owner == nil then return end
    local arrivals = ProjectALife.VehicleArrivals
    if arrivals then arrivals.active[id], arrivals.journeys[id] = nil, nil end
    local actions = ProjectALife.CarActionServer
    local action = actions and actions.records[id]
    if action then actions.finish(action, "offline") end
    local s = owner.sessions[id]
    if s ~= nil then
        pcall(D.release, s)
        if owner.releaseAuthority then pcall(owner.releaseAuthority, s) end
        owner.sessions[id] = nil
    end
    local sleeping = owner.sleeping ~= nil and owner.sleeping[id] or nil
    if sleeping ~= nil then
        if sleeping.restored then pcall(D.release, sleeping.restored) end
        pcall(D.release, sleeping.session)
        local lifecycle = ProjectALife.DrivingLifecycle
        if lifecycle ~= nil and type(lifecycle.carseatRelease) == "function" then pcall(lifecycle.carseatRelease, sleeping) end
        owner.sleeping[id] = nil
    end
    owner.bindings[id] = nil
    for _, key in ipairs({ "tunings", "allowRiders", "carModes", "departures", "modeRequests" }) do
        if type(owner[key]) == "table" then owner[key][id] = nil end
    end
end

function W.tagSquad(car)
    local ok, data = pcall(car.getModData, car)
    local tag = ok and type(data) == "table" and data.ProjectALifeCarOffline or nil
    if type(tag) == "table" then return tag.squad end
    return nil
end

function W.occupied(car)
    if car == nil or type(car.getMaxPassengers) ~= "function" then return false end
    for seat = 0, car:getMaxPassengers() - 1 do
        if car:getCharacter(seat) ~= nil then return true end
    end
    return false
end

function W.keepBinding(id, car)
    local mode = ProjectALife.DrivingCarMode
    if mode ~= nil and type(mode.player) == "function" and mode.player(id) == true then return true end
    if car == nil then return false end
    return W.occupied(car) or W.claimed(car) or W.playerSeated(car)
end

-- one crew, one car: other bindings naming any of these NPCs are released
function W.dropCrewElsewhere(id, crew)
    local owner = W.owner()
    if owner == nil or type(owner.bindings) ~= "table" then return 0 end
    local uids = {}
    for _, spec in ipairs(crew or {}) do
        if type(spec) == "table" and spec.uid ~= nil then uids[spec.uid] = true end
    end
    local stale = {}
    for otherId, binding in pairs(owner.bindings) do
        if otherId ~= id and type(binding) == "table" and type(binding.crew) == "table" then
            for _, spec in ipairs(binding.crew) do
                if type(spec) == "table" and spec.uid ~= nil and uids[spec.uid] then stale[#stale + 1] = otherId break end
            end
        end
    end
    local dropped = 0
    for _, otherId in ipairs(stale) do
        if W.keepBinding(otherId, W.car(otherId)) then
            CO.metrics.staleKept = (CO.metrics.staleKept or 0) + 1
        else
            W.dropBinding(otherId)
            dropped = dropped + 1
            CO.metrics.staleBindings = (CO.metrics.staleBindings or 0) + 1
            CO.anomaly("crew_two_cars", nil, "binding released, crew now in car " .. tostring(id), otherId)
            CO.log("offline_stale_binding", otherId, "car=" .. tostring(otherId) .. " now=" .. tostring(id)
                .. "; the crew was bound to two cars, the old binding is released", true)
        end
    end
    return dropped
end

-- liveWatch: a bound car whose crew belongs to another car record gets no record of its own
function W.staleCrewBinding(id, car, crew)
    local foreign = CO.holdersFor(crew, id)
    if foreign == nil then return false end
    if W.keepBinding(id, car) then
        CO.metrics.staleKept = (CO.metrics.staleKept or 0) + 1
        return true
    end
    W.dropBinding(id)
    CO.metrics.staleBindings = (CO.metrics.staleBindings or 0) + 1
    CO.anomaly("crew_two_cars", foreign, "binding released, crew belongs to record " .. tostring(foreign.id), id)
    CO.log("offline_stale_binding", id, "car=" .. tostring(id) .. " holder=" .. tostring(foreign.id)
        .. "; the crew belongs to another car record, no second record made", true)
    return true
end

function W.reclaimCrew(crew, squad)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.update) ~= "function" then return false end
    local changed = false
    for _, spec in ipairs(crew or {}) do
        local actor = W.actor(spec.uid)
        local claim = actor ~= nil and type(actor.memory) == "table" and actor.memory.carCrew or nil
        if actor ~= nil and actor.lifecycle ~= "dead" and type(claim) == "table" and claim.squad ~= squad then
            local done = registry.update(spec.uid, actor.revision, function(record)
                record.memory.squadId = squad
                record.memory.carCrew = { squad = squad, seat = spec.seat }
            end)
            if done ~= nil then changed = true end
        end
    end
    return changed
end

function W.restoreNatural(q, car)
    local natural, owner = q.natural, W.owner()
    if natural == nil or natural.keep or owner == nil then return end
    local id, arrivals = car:getId(), ProjectALife.VehicleArrivals
    arrivals.active[id] = car
    local deadline = q.carTrip.paused and math.huge or (natural.pursuit or q.carTrip.done) and 0 or W.nowMs() + 300000
    arrivals.journeys[id] = { deadline = deadline, target = natural.target,
        carAction = natural.carAction, pursuitEnded = natural.pursuit ~= nil, followPlayer = false }
    local sleeping = owner.sleeping and owner.sleeping[id]
    local session = owner.sessions[id] or sleeping and sleeping.session
    if session then session.systemArrival = true end
    if natural.pursuit then
        if sleeping then sleeping.resume = false end
        if session then session.resumeIntent, session.stopRequested = false, true end
    end
end

function W.remaining(car)
    local owner = W.owner()
    local s = owner ~= nil and owner.sessions[car:getId()] or nil
    local sleeping = owner ~= nil and owner.sleeping ~= nil and owner.sleeping[car:getId()] or nil
    s = s or (sleeping ~= nil and sleeping.session or nil)
    if s == nil then return nil end
    local out = {}
    if type(s.route) == "table" then
        for index = math.max(1, tonumber(s.waypoint) or 1), #s.route do out[#out + 1] = CO.copy(s.route[index]) end
    end
    return out
end

function W.paused(car)
    local owner = W.owner()
    local id = car:getId()
    local s = owner ~= nil and owner.sessions[id] or nil
    local sleeping = owner ~= nil and owner.sleeping ~= nil and owner.sleeping[id] or nil
    if sleeping ~= nil then return sleeping.resume ~= true end
    if s == nil then return nil end
    return s.stopRequested == true or s.resumeIntent == false or s.braking == true or s.exitRequested == true
end

function W.managed(car, squad)
    local owner = W.owner()
    if owner == nil then return false end
    local id = car:getId()
    if owner.sessions[id] ~= nil or owner.sleeping ~= nil and owner.sleeping[id] ~= nil
            or owner.modeRequests and owner.modeRequests[id] or owner.departures and owner.departures[id] then return true end
    local binding = owner.bindings[id]
    if binding == nil then return false end
    if not binding.restoredCrew or squad == nil or W.car(id, squad) ~= car
            or #(binding.crew or {}) ~= #(squad.crew or {}) then return true end
    for _, spec in ipairs(binding.crew) do
        local matched = false
        for _, saved in ipairs(squad.crew) do
            if spec.uid == saved.uid and spec.seat == saved.seat then matched = true break end
        end
        if not matched then return true end
    end
    return false
end

function W.canRestore(car, crew)
    local mode = ProjectALife.DrivingCarMode
    if mode ~= nil and mode.player(car:getId()) then return false, "player_car" end
    local L = ProjectALife.DrivingLifecycle
    for seat = 0, car:getMaxPassengers() - 1 do
        local npc = car:getCharacter(seat)
        if npc ~= nil then
            local ours = false
            for _, spec in ipairs(crew) do
                local actor = W.actor(spec.uid)
                local generation = actor ~= nil and actor.generation or spec.generation
                if spec.seat == seat and L.identity(npc, spec.uid, generation) then ours = true break end
            end
            if not ours then return false, "occupied_seat:" .. tostring(seat) end
        end
    end
    return true
end

function W.seatRefusal(car, crew)
    local seats, brakes = ProjectALife.DrivingSeats, ProjectALife.DrivingBrakeRelease
    for _, spec in ipairs(crew) do
        local npc = W.crewBody(spec)
        local seat = tonumber(spec.seat) or 0
        local held = npc ~= nil and brakes ~= nil and type(brakes.holding) == "function" and brakes.holding(car, npc)
        if npc ~= nil and not held then
            if not car:isSeatInstalled(seat) then return "seat_missing:" .. tostring(seat) end
            local occupant = car:getCharacter(seat)
            if occupant ~= nil and occupant ~= npc then return "seat_taken:" .. tostring(seat) end
            local inside = seats ~= nil and type(seats.vehicle) == "function" and seats.vehicle(npc) or nil
            if inside ~= nil and (inside ~= car or occupant ~= npc) then return "crew_seated_elsewhere:" .. tostring(seat) end
        end
    end
    return nil
end

function W.liveBindings()
    local owner = W.owner()
    local out = {}
    if owner == nil or type(owner.bindings) ~= "table" then return out end
    local arrivals = ProjectALife.VehicleArrivals
    for id, binding in pairs(owner.bindings) do
        local car = W.car(id)
        local s = owner.sessions[id]
        local system = (arrivals.active ~= nil and arrivals.active[id] ~= nil) or (s ~= nil and (s.systemArrival == true or s.carAction == true))
            or binding.arrivalPreparing == true
        local playerCar = ProjectALife.DrivingCarMode ~= nil and ProjectALife.DrivingCarMode.player(id) == true
        if car ~= nil and not system and not playerCar and type(binding.crew) == "table" and #binding.crew > 0 and binding.crew[1].seat == 0 then
            local route = W.remaining(car)
            local last = route ~= nil and route[#route] or nil
            local tuning = owner.tunings ~= nil and owner.tunings[id] or nil
            local journey = ProjectALife.Cars2Server
            if journey ~= nil then last = journey.destFor(id) or last end
            out[#out + 1] = { carId = id, crew = binding.crew, dest = last, tuning = tuning,
                speedKmh = tuning ~= nil and tuning.speedKmh or nil, command = "park" }
        end
    end
    return out
end

function W.seat(car, crew, route, trip, tuning, natural)
    local D, L, T = ProjectALife.DrivingDemo, ProjectALife.DrivingLifecycle, ProjectALife.DrivingTuning
    local F = ProjectALife.DrivingFleet
    local owner = W.owner()
    local safe, refusal = W.canRestore(car, crew)
    if not safe then return false, refusal end
    local lab = ProjectALife.Experiments
    if lab ~= nil and type(lab.enabled) == "function" and lab.enabled("crash_seat_preflight") == true then
        local blocked = W.seatRefusal(car, crew)
        if blocked ~= nil then
            CO.metrics.seatPreflightRefused = (CO.metrics.seatPreflightRefused or 0) + 1
            return false, blocked
        end
    end
    local id = car:getId()
    local now = getTimestampMs()
    local specs = {}
    for _, spec in ipairs(crew) do
        local npc, generation = W.crewBody(spec)
        if npc == nil then return false, "crew_body_missing" end
        local entry = { uid = spec.uid, generation = generation, seat = spec.seat, name = spec.name }
        F.name(entry, npc)
        specs[#specs + 1] = entry
        if spec.seat == 0 then
            local actor = W.actor(spec.uid)
            local keys = require "ProjectALife/Driving/ALifeVehicleArrivalKeys"
            local granted, reason = keys.grant(car, npc, actor)
            if not granted then return false, reason end
        end
    end
    local player = W.nearestPlayer(car:getX(), car:getY())
    if player == nil then return false, "no_controller_nearby" end
    local revision = (owner.bindings[id] and owner.bindings[id].revision or 0) + 1
    local binding = { vehicleId = id, player = player, crew = specs, revision = revision, status = "Crew back with the car after an offline trip." }
    local seated = #route > 0 or trip.command == "stop" or trip.paused == true or natural ~= nil and not natural.keep
    if not seated then
        if CO.cardupOn() then W.dropCrewElsewhere(id, specs) end
        owner.bindings[id] = binding
        F.rememberVehicle(binding, car)
        owner.tunings[id] = T.copy(tuning)
        owner.allowRiders[id], owner.carModes[id] = false, "npc"
        return true
    end
    local copy = T.copy(tuning)
    if tuning == nil and ProjectALife.CarsFx ~= nil then ProjectALife.CarsFx.cruise(copy) end
    local resume = trip.paused ~= true and #route > 0
    local old = { player = player, systemArrival = false, distributedCrew = isServer() and ProjectALife.DrivingMultiplayer.enabled(),
        tuning = copy, speedKmh = copy.speedKmh, cruiseSpeed = copy.speedKmh / 3.6,
        route = route, boardingDepart = resume, onWaypointReached = not isServer() and owner.waypointReached or nil }
    local s, why = L.create(owner, old, car, specs, L.operation("car-offline", id, now), old.route)
    if not s then return false, why end
    if CO.cardupOn() then W.dropCrewElsewhere(id, specs) end
    owner.bindings[id] = binding
    F.rememberVehicle(binding, car)
    owner.tunings[id] = copy
    owner.allowRiders[id], owner.carModes[id] = false, "npc"
    if s.distributedCrew then ProjectALife.DrivingPassengers.begin(owner, car, s, "board") end
    if isServer() then
        local record = L.suspend(owner, s, false)
        if not record then return false, "controller" end
        record.resume, record.handoff = resume, true
    else
        if resume then owner.departures[id] = { revision = revision, options = { route = old.route, speedKmh = copy.speedKmh } } end
        ProjectALife.VehicleArrivals.guard(car, player, "offline")
    end
    return true
end

function CO.saveLive()
    for _, q in ipairs((CO.vehicleSquads())) do
        if CO.lock(q).state == "live" and q.stage == nil then
            local car = W.car(q.vehicle.id, q)
            if car ~= nil then
                local ok, why = pcall(CO.checkpoint, q, car, W.nowMs())
                if not ok then CO.log("offline_save_error", q.id, tostring(why)) end
            end
        end
    end
end

function CO.serverOrder(player, car, binding, args)
    local route = args.route
    local dest = type(route) == "table" and route[#route] or nil
    if type(dest) ~= "table" or tonumber(dest.x) == nil or tonumber(dest.y) == nil then return CO.reason("too_close") end
    local specs = binding ~= nil and binding.crew or {}
    local id, reason = CO.begin({ carId = car:getId(), crew = specs, dest = { x = tonumber(dest.x), y = tonumber(dest.y) },
        command = args.command or "park", speedKmh = tonumber(args.speedKmh), tuning = W.owner().tunings and W.owner().tunings[car:getId()] })
    if id == nil then return reason end
    return nil
end

function CO.liveWatch(now)
    local players = W.players()
    local count = 0
    for _, entry in ipairs(W.liveBindings()) do
        local car = W.car(entry.carId)
        if car ~= nil and CO.byVehicle(entry.carId) == nil then
            local x, y = W.position(car)
            if (#players == 0 or CO.nearest(players, x, y) > CO.settings.leave) and not CO.keptCar(car, true) then
                if not (CO.cardupOn() and W.staleCrewBinding(entry.carId, car, entry.crew)) then
                    local id = CO.begin({ carId = entry.carId, crew = entry.crew, dest = entry.dest, command = entry.command,
                        speedKmh = entry.speedKmh, tuning = entry.tuning, parked = entry.dest == nil })
                    if id ~= nil then count = count + 1 end
                end
            end
        end
    end
    return count
end

function CO.gateIdle(now)
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("perf14_tick_gates") ~= true then return false end
    return now < (CO.nextScanMs or 0) and now < (CO.nextWatchMs or 0)
end

function CO.serverTick()
    if CO.guardOn() and W.clientSide() then return end
    local now = getTimestampMs()
    if CO.gateIdle(now) then return end
    local handlers = ProjectALife.Handlers
    local ok, err
    if handlers ~= nil and type(handlers.latchedCall) == "function" then
        ok, err = handlers.latchedCall("ALifeCarOfflineServer.tick", CO.tick, now)
    else
        ok, err = pcall(CO.tick, now)
    end
    if not ok then CO.log("offline_tick_error", "tick", tostring(err)) return end
    if now >= (CO.nextWatchMs or 0) then
        CO.nextWatchMs = now + 2000
        local watched, why = pcall(CO.liveWatch, now)
        if not watched then CO.log("offline_watch_error", "watch", tostring(why)) end
    end
end

if ProjectALife.Handlers ~= nil then
    ProjectALife.Handlers.add("OnTick", "ALifeCarOfflineServer", CO.serverTick, { safe = true })
    ProjectALife.Handlers.add("OnSave", "ALifeCarOfflineSave", CO.saveLive, { safe = true })
else
    Events.OnTick.Add(CO.serverTick)
    if Events.OnSave ~= nil then Events.OnSave.Add(CO.saveLive) end
end
