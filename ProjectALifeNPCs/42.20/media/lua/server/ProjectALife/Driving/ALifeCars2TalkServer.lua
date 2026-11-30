require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Talk/ALifeTalkRowHookServer"
require "ProjectALife/Talk/ALifeTalkRowHook"
require "ProjectALife/Talk/ALifeFactionTalkServer"
require "ProjectALife/Driving/ALifeCars2"
require "ProjectALife/Driving/ALifeCars2Talk"
require "ProjectALife/Driving/ALifeCars2Server"
require "ProjectALife/Driving/ALifeCars2Plus"
require "ProjectALife/Behaviours/ALifeModuleCarRide"
require "ProjectALife/Driving/ALifeVehicleList"
require "ProjectALife/Talk/ALifeTalkOrders"
require "ProjectALife/Driving/ALifeDrivingRiders"

ProjectALife = ProjectALife or {}

local Hook = ProjectALife.TalkRowHook
local HS = ProjectALife.TalkRowHookServer
local FS = ProjectALife.FactionTalkServer
local C2 = ProjectALife.Cars2
local CT = ProjectALife.Cars2Talk

local CS = { W = {}, metrics = { fuelGiven = 0, siphoned = 0, refused = 0, jumps = 0, repairs = 0, rides = 0, trades = 0, directions = 0, litres = 0 } }
ProjectALife.Cars2TalkServer = CS

local W = CS.W

function W.dist(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

function W.vehicles()
    local list = {}
    local lister = ProjectALife.VehicleList
    if lister == nil or type(getCell) ~= "function" then return list end
    lister.each(getCell(), function(vehicle) list[#list + 1] = vehicle end)
    return list
end

function W.pos(thing)
    return thing:getX(), thing:getY()
end

function W.drivenBy(player)
    if type(player.getVehicle) ~= "function" then return nil end
    return player:getVehicle()
end

function W.tank(car)
    local part = car:getPartById("GasTank")
    if part == nil then return nil end
    return { litres = part:getContainerContentAmount(), capacity = part:getContainerCapacity(), part = part }
end

function W.addFuel(car, litres)
    local tank = W.tank(car)
    if tank == nil then return false end
    local target = math.max(0, math.min(tank.capacity, tank.litres + litres))
    tank.part:setContainerContentAmount(target)
    car:transmitPartModData(tank.part)
    return true
end

function W.battery(car)
    local part = car:getPartById("Battery")
    local item = part ~= nil and part:getInventoryItem() or nil
    if item == nil then return nil end
    return item:getCurrentUsesFloat()
end

function W.setBattery(car, value)
    local part = car:getPartById("Battery")
    local item = part ~= nil and part:getInventoryItem() or nil
    if item == nil then return false end
    item:setUsedDelta(value)
    car:transmitPartUsedDelta(part)
    return true
end

function W.engine(car)
    local part = car:getPartById("Engine")
    if part == nil then return nil end
    return part:getCondition()
end

function W.setEngine(car, value)
    local part = car:getPartById("Engine")
    if part == nil then return false end
    part:setCondition(value)
    car:transmitPartCondition(part)
    return true
end

function W.isPetrol(item)
    local fluid = item:getFluidContainer()
    return fluid ~= nil and Fluid ~= nil and fluid:contains(Fluid.Petrol) and fluid:getAmount() > 0
end

function W.can(player)
    local inventory = type(player.getInventory) == "function" and player:getInventory() or nil
    if inventory == nil or type(inventory.getAllEvalRecurse) ~= "function" then return nil end
    local found = inventory:getAllEvalRecurse(W.isPetrol)
    local best, bestLitres = nil, 0
    for index = 0, found:size() - 1 do
        local item = found:get(index)
        local litres = item:getFluidContainer():getAmount()
        if litres > bestLitres then best, bestLitres = item, litres end
    end
    if best == nil then return nil end
    return { item = best, litres = bestLitres }
end

function W.takeFromCan(can, litres)
    can.item:getFluidContainer():adjustAmount(can.litres - litres)
    can.item:syncItemFields()
    return true
end

function W.give(player, list)
    local missions = ProjectALife.MissionService
    if missions == nil or type(missions.give) ~= "function" then return false end
    missions.give(player, list)
    return true
end

function W.destOf(car)
    local server = ProjectALife.Cars2Server
    local flags = server ~= nil and type(server.flags) == "table" and server.flags or nil
    local row = flags ~= nil and flags[car:getId()] or nil
    if type(row) == "table" and type(row.dest) == "table" and tonumber(row.dest.x) ~= nil then return row.dest end
    return nil
end

function W.roll(n)
    if type(ZombRand) == "function" then return ZombRand(n) end
    return 0
end

function CS.crewMember(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    return memory ~= nil and (memory.carCrew ~= nil or memory.cars2Camp ~= nil)
end

function CS.pick(list, x, y, range, skip)
    local best, bestD
    for _, car in ipairs(list) do
        if car ~= skip then
            local cx, cy = W.pos(car)
            local d = W.dist(cx, cy, x, y)
            if d <= range and (bestD == nil or d < bestD) then best, bestD = car, d end
        end
    end
    return best, bestD
end

function CS.facts(ctx)
    local shell, player, record = ctx.shell, ctx.player, ctx.record
    if shell == nil or player == nil or not CS.crewMember(record) then return nil end
    local sx, sy = W.pos(shell)
    local px, py = W.pos(player)
    local list = W.vehicles()
    local mine = W.drivenBy(player)
    local crew = CS.pick(list, sx, sy, CT.data.carRange, mine)
    local playerCar = mine
    if playerCar == nil then playerCar = CS.pick(list, px, py, CT.data.playerCarRange, crew) end
    if crew == nil then return nil end
    local tank = W.tank(crew)
    if tank == nil then return nil end
    local f = { car = crew, fuel = tank.litres / math.max(1, tank.capacity), litres = tank.litres, capacity = tank.capacity,
        battery = W.battery(crew), engine = W.engine(crew), playerCar = playerCar, playerCarFuel = 0, canLitres = 0 }
    local cx, cy = W.pos(crew)
    f.carNearPlayer = W.dist(cx, cy, px, py) <= CT.data.playerCarRange
    if playerCar ~= nil then
        local own = W.tank(playerCar)
        f.playerCarFuel = own ~= nil and own.litres / math.max(1, own.capacity) * 100 or 0
        f.playerTank = own
    end
    local can = W.can(player)
    if can ~= nil then f.can, f.canLitres = can, can.litres end
    local dest = W.destOf(crew)
    if dest ~= nil then f.dest = { x = dest.x, y = dest.y, dx = dest.x - sx, dy = dest.y - sy } end
    return f
end

Hook.provider("cars", CS.facts)

function CS.compass(dx, dy)
    local names = { "east", "southeast", "south", "southwest", "west", "northwest", "north", "northeast" }
    local angle = math.atan(dy / (dx == 0 and 0.000001 or dx))
    if dx < 0 then angle = angle + math.pi end
    if angle < 0 then angle = angle + 2 * math.pi end
    local index = math.floor(angle / (math.pi / 4) + 0.5) % 8 + 1
    return names[index]
end

function CS.facts4(ctx, extra)
    local f = Hook.facts(ctx, "cars")
    local out = CT.askFacts(ctx, f)
    for key, value in pairs(extra or {}) do out[key] = value end
    return out
end

function CS.wanted(f)
    return f.capacity * C2.data.ask.giveFuelPct / 100
end

function CS.finish(ctx, def, key, delta, why, vars)
    local text = HS.say(ctx, key, vars)
    if text == nil then return nil end
    FS.bump(ctx.record, ctx.player, delta, why)
    return text, "answered"
end

CT.handlers.T2_CAR_FUEL_GIVE = function(def, record, shell, player, ctx)
    local f = Hook.facts(ctx, "cars")
    local out = C2.askOutcome("fuel", CS.facts4(ctx, { hasCan = true, carNear = false }), 0)
    if out.result ~= "give" then return nil end
    local litres = math.min(f.canLitres, CS.wanted(f), f.capacity - f.litres)
    if litres < 0.4 then return HS.say(ctx, "T2_GATE.gone"), "answered" end
    W.takeFromCan(f.can, litres)
    W.addFuel(f.car, litres)
    CS.metrics.fuelGiven = CS.metrics.fuelGiven + 1
    CS.metrics.litres = CS.metrics.litres + litres
    return CS.finish(ctx, def, "T2_CAR_FUEL_GIVE.ok", out.rep, "You fueled their car")
end

CT.handlers.T2_CAR_FUEL_SIPHON = function(def, record, shell, player, ctx)
    local f = Hook.facts(ctx, "cars")
    local out = C2.askOutcome("fuel", CS.facts4(ctx, { hasCan = false, carNear = true }), 0)
    if out.result ~= "siphon" or f.playerTank == nil then return nil end
    local keep = f.playerTank.capacity * CT.data.siphonKeepPct / 100
    local litres = math.min(f.playerTank.litres - keep, CS.wanted(f), f.capacity - f.litres)
    if litres < 0.4 then return HS.say(ctx, "T2_GATE.gone"), "answered" end
    W.addFuel(f.playerCar, -litres)
    W.addFuel(f.car, litres)
    CS.metrics.siphoned = CS.metrics.siphoned + 1
    CS.metrics.litres = CS.metrics.litres + litres
    return CS.finish(ctx, def, "T2_CAR_FUEL_SIPHON.ok", out.rep, "You fueled their car")
end

CT.handlers.T2_CAR_FUEL_REFUSE = function(def, record, shell, player, ctx)
    local out = C2.askOutcome("fuel", CS.facts4(ctx, { hasCan = false, carNear = false }), 0)
    CS.metrics.refused = CS.metrics.refused + 1
    return CS.finish(ctx, def, "T2_CAR_FUEL_REFUSE.ok", out.rep, "You turned them away")
end

CT.handlers.T2_CAR_JUMP = function(def, record, shell, player, ctx)
    local f = Hook.facts(ctx, "cars")
    local out = C2.askOutcome("jump", CS.facts4(ctx, { carNear = f.carNearPlayer }), 0)
    if out.result ~= "task" then return HS.say(ctx, "T2_CAR_JUMP.no"), "answered" end
    W.setBattery(f.car, math.max(f.battery or 0, CT.data.jumpCharge))
    CS.metrics.jumps = CS.metrics.jumps + 1
    return CS.finish(ctx, def, "T2_CAR_JUMP.ok", out.rep, "You jump-started their car")
end

CT.handlers.T2_CAR_REPAIR = function(def, record, shell, player, ctx)
    local f = Hook.facts(ctx, "cars")
    local out = C2.askOutcome("repair", CS.facts4(ctx), 0)
    if out.result ~= "task" then return nil end
    local target = math.min(CT.data.repairCap, f.engine + CT.data.repairGain)
    if target <= f.engine then return HS.say(ctx, "T2_CAR_REPAIR.no"), "answered" end
    W.setEngine(f.car, target)
    CS.metrics.repairs = CS.metrics.repairs + 1
    return CS.finish(ctx, def, "T2_CAR_REPAIR.ok", out.rep, "You repaired their car")
end

CT.handlers.T2_CAR_RIDE = function(def, record, shell, player, ctx, now)
    local out = C2.askOutcome("ride", CS.facts4(ctx), 0)
    local orders = ProjectALife.TalkOrders
    if out.result ~= "task" or orders == nil or type(orders.followMe) ~= "function" then return nil end
    orders.followMe(record, shell, player, now)
    local key = ProjectALife.Speech.playerKey(player)
    FS.write(record.uid, function(memory) memory.talk2Ride = { at = ctx.hours, key = key, untilMs = now + CT.data.rideMs } end)
    CS.metrics.rides = CS.metrics.rides + 1
    return CS.finish(ctx, def, "T2_CAR_RIDE.ok", out.rep, "You gave them a ride")
end

CT.handlers.T2_CAR_TRADE = function(def, record, shell, player, ctx)
    local f = Hook.facts(ctx, "cars")
    local out = C2.askOutcome("trade", CS.facts4(ctx), 0)
    if out.result ~= "trade" then return nil end
    local litres = math.min(f.canLitres, CT.data.tradeLitres, f.capacity - f.litres)
    if litres < 0.4 then return HS.say(ctx, "T2_CAR_TRADE.no"), "answered" end
    local item = CT.data.items[W.roll(#CT.data.items) + 1]
    W.takeFromCan(f.can, litres)
    W.addFuel(f.car, litres)
    W.give(player, { item })
    CS.metrics.trades = CS.metrics.trades + 1
    CS.metrics.litres = CS.metrics.litres + litres
    return CS.finish(ctx, def, "T2_CAR_TRADE.ok", CT.data.tradeRep, "You traded fuel for supplies")
end

CT.handlers.T2_CAR_DIRECTIONS = function(def, record, shell, player, ctx)
    local f = Hook.facts(ctx, "cars")
    local out = C2.askOutcome("directions", CS.facts4(ctx), 0)
    if out.result ~= "info" or f.dest == nil then return nil end
    CS.metrics.directions = CS.metrics.directions + 1
    return CS.finish(ctx, def, "T2_CAR_DIRECTIONS.ok", CT.data.directionsRep, "You pointed them down the road",
        { where = "To the " .. CS.compass(f.dest.dx, f.dest.dy) })
end

CS.metrics.lifts, CS.metrics.liftRefused = 0, 0

function CS.liftCrewCar(o, uid)
    for id, binding in pairs(o.bindings) do
        if type(binding) == "table" and type(binding.crew) == "table" then
            for _, spec in ipairs(binding.crew) do
                if tostring(spec.uid) == uid then return id end
            end
        end
    end
    return nil
end

function CS.liftFacts(ctx)
    local R = ProjectALife.DrivingRiders
    local record, shell = ctx.record, ctx.shell
    if R == nil or shell == nil or type(record) ~= "table" or record.uid == nil then return nil end
    local o = R.owner()
    if o == nil or type(o.bindings) ~= "table" then return nil end
    local id = CS.liftCrewCar(o, tostring(record.uid))
    if id == nil then return nil end
    local f = { id = id }
    local car = getVehicleById(id)
    if car == nil then f.issue = "nocar" return f end
    local sx, sy = W.pos(shell)
    local cx, cy = W.pos(car)
    if W.dist(sx, sy, cx, cy) > CT.lift.range then f.issue = "nocar" return f end
    f.car = car
    local demo = ProjectALife.DrivingDemo
    local speed = 0
    if demo ~= nil and type(demo.speed) == "function" then speed = tonumber(demo.speed(car)) or 0 end
    local session = nil
    if type(o.sessions) == "table" then session = o.sessions[id] end
    if speed > CT.lift.speed or R.sessionBusy(session) then f.issue = "moving" return f end
    if R.freeSeat(car) == nil then f.issue = "full" end
    return f
end

Hook.provider("lift", CS.liftFacts)

function CS.liftOpinionOn()
    local opinion = ProjectALife.NpcOpinion
    return opinion ~= nil and type(opinion.enabled) == "function" and opinion.enabled() == true
end

function CS.liftStance(ctx)
    if ctx.stance ~= nil then return ctx.stance end
    local talk = ProjectALife.Talk
    if talk ~= nil and type(talk.stance) == "function" then return talk.stance(ctx.record, ctx.player) end
    return nil
end

function CS.liftIssue(ctx, f)
    local stance = CS.liftStance(ctx)
    if stance ~= nil and stance ~= "friendly" and stance ~= "neutral" then return "hostile" end
    if CS.liftOpinionOn() and (tonumber(ctx.opinion) or 0) < CT.lift.opinion then return "opinion" end
    if f == nil then return "nocar" end
    return f.issue
end

CT.handlers.T2_CAR_LIFT = function(def, record, shell, player, ctx)
    local f = Hook.facts(ctx, "lift")
    local why = CS.liftIssue(ctx, f)
    if why == nil and not ProjectALife.DrivingRiders.grantLift(f.id, FS.hours() + CT.lift.minutes / 60, record.uid) then why = "nocar" end
    if why ~= nil then
        CS.metrics.liftRefused = CS.metrics.liftRefused + 1
        return HS.say(ctx, "T2_CAR_LIFT." .. why), "answered"
    end
    CS.metrics.lifts = CS.metrics.lifts + 1
    return HS.say(ctx, "T2_CAR_LIFT.ok"), "answered"
end

function CS.liftTick()
    local R = ProjectALife.DrivingRiders
    if R == nil or type(R.liftTick) ~= "function" then return 0 end
    return R.liftTick(FS.hours())
end

if Events ~= nil and Events.EveryOneMinute ~= nil then
    Events.EveryOneMinute.Add(ProjectALife.SafeCall.wrap("Cars2TalkServer.liftTick", function() return CS.liftTick() end))
end

return CS
