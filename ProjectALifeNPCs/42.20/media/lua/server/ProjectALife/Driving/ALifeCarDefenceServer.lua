require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifePlayerLocator"
require "ProjectALife/Driving/ALifeCarFireServer"
require "ProjectALife/Driving/ALifeDrivingSeats"

local Fire = ProjectALife.CarFireServer
local Seats = ProjectALife.DrivingSeats
local D = { cars = {}, reports = setmetatable({}, { __mode = "k" }), nextAt = 0, cursor = 0,
    memoryMs = 2500, contactTiles = 8, scanCap = 300 }
ProjectALife.CarDefenceServer = D

function D.near(car, zombie)
    return car ~= nil and zombie ~= nil and not zombie:isDead() and not Fire.marked(zombie)
        and math.abs(car:getZ() - zombie:getZ()) < 0.5
        and (car:getX() - zombie:getX()) ^ 2 + (car:getY() - zombie:getY()) ^ 2 <= D.contactTiles ^ 2
end

function D.observe(car, zombie, now)
    if not D.near(car, zombie) or getVehicleById(car:getId()) ~= car then return false end
    local id = car:getId()
    local state = D.cars[id]
    if state and state.car ~= car then Fire.cease(id) state = nil end
    if not state then state = { car = car, threats = {} } D.cars[id] = state end
    state.threats[zombie] = now
    return true
end

function D.findZombie(args)
    local cell = getCell()
    for x = math.floor(args.x) - 1, math.floor(args.x) + 1 do
        for y = math.floor(args.y) - 1, math.floor(args.y) + 1 do
            local square = cell:getGridSquare(x, y, math.floor(args.z))
            local list = square and square:getMovingObjects()
            for i = 0, list and list:size() - 1 or -1 do
                local body = list:get(i)
                if instanceof(body, "IsoZombie") and body:getOnlineID() == args.zombieId then return body end
            end
        end
    end
end

function D.report(player, args)
    local route = ProjectALife.DrivingRoute
    if not player or type(args) ~= "table" or not route then return false end
    for _, key in ipairs({ "vehicleId", "zombieId", "generation", "x", "y", "z" }) do
        if not route.finite(args[key]) then return false end
    end
    if args.vehicleId ~= math.floor(args.vehicleId) or args.zombieId ~= math.floor(args.zombieId)
            or args.zombieId < 0 or type(args.uid) ~= "string" or #args.uid > 128
            or type(args.vehicleIdentity) ~= "string" then return false end
    local now = Fire.now()
    local rate = D.reports[player]
    if not rate or now - rate.at >= 1000 then rate = { at = now, count = 0 } D.reports[player] = rate end
    if rate.count >= 24 then return false end
    rate.count = rate.count + 1
    local car = getVehicleById(args.vehicleId)
    local fleet, demo = ProjectALife.DrivingFleet, ProjectALife.DrivingDemo
    if not car or not fleet or not demo or fleet.vehicleIdentity(car) ~= args.vehicleIdentity
            or demo.distance(player, car) > 80
            or (args.x - car:getX()) ^ 2 + (args.y - car:getY()) ^ 2 > D.contactTiles ^ 2 then return false end
    local victim = demo.findNpc(args.uid, args.generation)
    if not victim or victim:isDead() or Seats.vehicle(victim) ~= car then return false end
    local zombie = D.findZombie(args)
    if not D.near(car, zombie) then return false end
    local owner = ProjectALife.CarActionServer and ProjectALife.CarActionServer.owner()
    local session = owner and owner.sessions[car:getId()]
    local npcOwner = type(victim.getOwnerPlayer) == "function" and victim:getOwnerPlayer()
    local zombieOwner = type(zombie.getOwnerPlayer) == "function" and zombie:getOwnerPlayer()
    if npcOwner ~= player and zombieOwner ~= player and not (session and session.player == player) then return false end
    return D.observe(car, zombie, now)
end

function D.nativeThreats(now)
    local cell = getCell()
    local list = cell and cell:getZombieList()
    local count = list and list:size() or 0
    if count == 0 then D.cursor = 0 return end
    for i = 1, math.min(count, D.scanCap) do
        D.cursor = D.cursor % count
        local zombie = list:get(D.cursor)
        D.cursor = D.cursor + 1
        if zombie and not zombie:isDead() and not Fire.marked(zombie)
                and type(zombie.isAttacking) == "function" and zombie:isAttacking()
                and type(zombie.getTarget) == "function" then
            local target = zombie:getTarget()
            local car = target and type(target.getVehicle) == "function" and Seats.vehicle(target)
            if car then D.observe(car, zombie, now) end
        end
    end
end

function D.rows(car)
    local registry, fleet = ProjectALife.ActorRegistry, ProjectALife.DrivingFleet
    local owner = ProjectALife.CarActionServer and ProjectALife.CarActionServer.owner()
    local binding = owner and owner.bindings[car:getId()]
    local session = owner and owner.sessions[car:getId()]
    if not registry or session and (session.exitRequested or session.exitAt or session.bail or session.detaching)
            or owner and owner.sleeping and owner.sleeping[car:getId()] then return {} end
    local rows = {}
    for seat = 1, math.min(15, car:getMaxPassengers() - 1) do
        local shell = car:getCharacter(seat)
        local data = shell and shell:getModData()
        local actor = data and data.ProjectALifeUID and registry.read(data.ProjectALifeUID)
        if shell and not shell:isDead() and actor and actor.lifecycle == "active" and actor.generation == data.ProjectALifeGeneration then
            local spec = { uid = actor.uid, generation = actor.generation, seat = seat }
            local exiting = false
            for _, linked in ipairs(binding and binding.crew or {}) do
                if linked.uid == actor.uid then
                    exiting = linked.detaching or linked.passengerPhase == "exit_pending" or linked.passengerPhase == "walkaway"
                        or linked.passengerPhase == "outside"
                end
            end
            if not exiting and fleet and fleet.occupant(car, spec, shell) then
                rows[#rows + 1] = { uid = actor.uid, actor = actor, shell = shell, seat = seat }
            end
        end
    end
    return rows
end

-- Players on foot near the car. Seated occupants are left out: the car body is between
-- them and the shooter, and they sit closer together than the friendly radius.
function D.outside(car, except)
    local out = {}
    local locator = ProjectALife.PlayerLocator
    if not locator or type(locator.list) ~= "function" then return out end
    local reach = D.contactTiles + ProjectALife.CarFire.settings.zombieReach
    for _, player in ipairs(locator.list() or {}) do
        local ok, x, y, z, seated = pcall(function()
            return player:getX(), player:getY(), player:getZ(), player:isDead() or player:getVehicle() == car
        end)
        if ok and x and y and not seated and player ~= except and math.abs((z or 0) - car:getZ()) < 0.5
                and (x - car:getX()) ^ 2 + (y - car:getY()) ^ 2 <= reach ^ 2 then
            out[#out + 1] = { x = x, y = y }
        end
    end
    return out
end

function D.step(id, state, now)
    local car = state.car
    if getVehicleById(id) ~= car then Fire.cease(id) D.cars[id] = nil return end
    local targets = {}
    for zombie, at in pairs(state.threats) do
        if now < at or now - at > D.memoryMs or not D.near(car, zombie) then state.threats[zombie] = nil
        else targets[#targets + 1] = { kind = "zombie", x = zombie:getX(), y = zombie:getY(), z = zombie:getZ(), ref = zombie } end
    end
    local rows = D.rows(car)
    if #targets == 0 or #rows == 0 then Fire.cease(id) D.cars[id] = nil return end
    Fire.beat({ vehicleId = id, car = car, rows = rows, targets = targets, protected = D.outside(car), now = now })
end

function D.tick()
    if type(isClient) == "function" and isClient() then return end
    local now = Fire.now()
    if now < D.nextAt then return end
    D.nextAt = now + ProjectALife.CarFire.settings.beatMs
    D.nativeThreats(now)
    for id, state in pairs(D.cars) do D.step(id, state, now) end
end

function D.command(module, command, player, args)
    if module == "ProjectALife" and command == "carDefenceThreat" and isServer() then D.report(player, args) end
end

if Events and Events.OnTick then ProjectALife.Handlers.add("OnTick", "ALifeCarDefenceServer", D.tick) end
if Events and Events.OnClientCommand then Events.OnClientCommand.Add(D.command) end
return D
