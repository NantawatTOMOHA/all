require "ProjectALife/Admin/ALifeSquadMapGeometry"

ProjectALife = ProjectALife or {}
if ProjectALife.SquadMapState then return ProjectALife.SquadMapState end

local State = {
    reach = 60,
    metrics = { vehicles = 0, routes = 0, passes = 0 },
}
ProjectALife.SquadMapState = State

function State.aircraft(car)
    if car == nil or type(car.getModData) ~= "function" then return false end
    local ok, data = pcall(car.getModData, car)
    return ok and type(data) == "table" and data.ProjectALifeAircraft ~= nil
end

function State.carAt(car)
    if car == nil or type(car.getX) ~= "function" or type(car.getY) ~= "function" then return nil end
    local ok, x, y = pcall(function() return car:getX(), car:getY() end)
    if not ok then return nil end
    x, y = ProjectALife.SquadMapGeometry.finite(x), ProjectALife.SquadMapGeometry.finite(y)
    if x == nil or y == nil then return nil end
    return x, y
end

function State.aboard(shell)
    if shell == nil or type(shell.getVehicle) ~= "function" then return nil end
    local ok, car = pcall(shell.getVehicle, shell)
    if ok then return car end
    return nil
end

function State.linked(actor)
    local memory = type(actor) == "table" and actor.memory or nil
    local link = type(memory) == "table" and memory.vehicleCrew or nil
    if type(link) ~= "table" or link.vehicleId == nil then return nil end
    if type(getVehicleById) ~= "function" then return nil end
    local ok, car = pcall(getVehicleById, link.vehicleId)
    if ok and car ~= nil then return car, link.vehicleId end
    return nil
end

function State.probe(actor, shell, position)
    local car = State.aboard(shell)
    if car ~= nil then
        local kind = State.aircraft(car) and "heli" or "car"
        local id
        pcall(function() id = car:getId() end)
        return { state = kind, id = id }
    end
    local parked, id = State.linked(actor)
    if parked == nil then return nil end
    local x, y = State.carAt(parked)
    if x == nil then return nil end
    local state = "parked"
    if type(position) == "table" and tonumber(position.x) ~= nil and tonumber(position.y) ~= nil then
        local dx, dy = position.x - x, position.y - y
        if dx * dx + dy * dy > State.reach * State.reach then state = "abandoned" end
    end
    return { state = state, id = id, x = x, y = y }
end

function State.note(group, actor, shell, position)
    if type(group) ~= "table" then return nil end
    State.noteLife(group, actor)
    local ok, info = pcall(State.probe, actor, shell, position)
    if not ok or info == nil then return nil end
    local best = group.vehicle
    if best == nil or ProjectALife.SquadMapGeometry.better(info.state, best.state) then
        group.vehicle = info
    end
    return info
end

function State.noteLife(group, actor)
    if type(group) ~= "table" or group.carLife ~= nil or type(actor) ~= "table" then return end
    local memory = actor.memory
    if type(memory) == "table" and type(memory.carLife) == "table" then group.carLife = memory.carLife end
end

function State.carLifeFields(row, life)
    local life_ = ProjectALife.CarLife
    if life_ == nil or type(life) ~= "table" then return row end
    local info = life_.mapRow(life)
    if info == nil then return row end
    row.cl = info.label
    local ditch = life.ditch
    if row.veh == nil and info.veh == "parked" and type(ditch) == "table" and tonumber(ditch.x) ~= nil and tonumber(ditch.y) ~= nil then
        row.veh, row.vx, row.vy = "parked", math.floor(ditch.x), math.floor(ditch.y)
    end
    return row
end

function State.vehicleFields(row, info)
    if type(row) ~= "table" or type(info) ~= "table" then return row end
    row.veh = info.state
    if tonumber(info.id) ~= nil then row.vid = info.id end
    if info.x ~= nil and info.y ~= nil then
        row.vx, row.vy = math.floor(info.x), math.floor(info.y)
    end
    State.metrics.vehicles = State.metrics.vehicles + 1
    return row
end

function State.routeFields(row, squad, nodes, fromX, fromY, moving)
    local legs = type(squad) == "table" and squad.route or nil
    if type(legs) ~= "table" or #legs == 0 or type(nodes) ~= "table" then return row end
    local Geometry = ProjectALife.SquadMapGeometry
    local flat = { math.floor(fromX), math.floor(fromY) }
    for index = 1, math.min(#legs, 64) do
        local node = nodes[legs[index]]
        if type(node) == "table" and Geometry.finite(node.x) ~= nil and Geometry.finite(node.y) ~= nil then
            flat[#flat + 1] = math.floor(node.x)
            flat[#flat + 1] = math.floor(node.y)
        end
    end
    if #flat < 4 then return row end
    local simple = Geometry.simplify(flat, Geometry.maxPoints)
    if simple == nil then return row end
    row.route = simple
    row.dx, row.dy = simple[#simple - 1], simple[#simple]
    row.moving = moving == true
    State.metrics.routes = State.metrics.routes + 1
    return row
end

function State.offlineMoving(squad)
    if type(squad) ~= "table" or squad.state ~= "offline" then return false end
    if type(squad.route) ~= "table" or #squad.route == 0 then return false end
    return squad.legStartedHours ~= nil
end

function State.decorateOffline(row, squad, nodes)
    if type(row) ~= "table" or type(squad) ~= "table" then return row end
    pcall(State.routeFields, row, squad, nodes, row.x, row.y, State.offlineMoving(squad))
    if squad.vehicle ~= nil and ProjectALife.CarOffline ~= nil then pcall(ProjectALife.CarOffline.decorate, row, squad) end
    return row
end

function State.decorateLive(row, group, nodes)
    if type(row) ~= "table" or type(group) ~= "table" then return row end
    State.metrics.passes = State.metrics.passes + 1
    if group.vehicle ~= nil then pcall(State.vehicleFields, row, group.vehicle) end
    if group.carLife ~= nil then pcall(State.carLifeFields, row, group.carLife) end
    if group.rank == 4 then row.fight = true end
    if group.ledgerSquad ~= nil then
        pcall(State.routeFields, row, group.ledgerSquad, nodes, row.x, row.y, group.rank == 2)
    end
    return row
end

return State
