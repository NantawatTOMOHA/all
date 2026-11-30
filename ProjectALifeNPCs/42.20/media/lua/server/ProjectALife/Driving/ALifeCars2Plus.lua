require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Driving/ALifeCars2"
require "ProjectALife/Driving/ALifeCars2Server"

ProjectALife = ProjectALife or {}

local C2 = ProjectALife.Cars2
local S = ProjectALife.Cars2Server

local P = {
    data = {
        buildReach = 70,
        buildPerTick = 1,
        lightTries = 3,
        hornReach = 150,
        stash = { "Base.TinnedBeans", "Base.TinnedBeans", "Base.Bandage", "Base.WaterBottle" },
        barricade = { { item = "Base.Plank", dx = 2, dy = 0 }, { item = "Base.Plank", dx = 2, dy = 1 }, { item = "Base.Nails", dx = 3, dy = 0 } },
        bed = { { item = "Base.Sheet", dx = -2, dy = 0 }, { item = "Base.Pillow", dx = -2, dy = 1 } },
        candle = { { item = "Base.Candle", dx = 0, dy = 2 } },
    },
    metrics = { built = 0, stash = 0, props = 0, lights = 0, lightFailed = 0, removed = 0, horns = 0, hornRefused = 0, flagsSent = 0 },
}
ProjectALife.Cars2Plus = P

function P.on(name)
    return C2.on(name)
end

function P.eggs() return ProjectALife.EggWorld end

function P.plain(handles)
    local rows = {}
    for _, handle in ipairs(handles or {}) do
        rows[#rows + 1] = { item = handle.item, x = handle.x, y = handle.y, z = handle.z }
    end
    return rows
end

function P.placeProps(camp, list)
    local eggs = P.eggs()
    if eggs == nil or type(eggs.placeProps) ~= "function" then return 0 end
    local handles = eggs.placeProps({ x = camp.x, y = camp.y }, { props = list })
    camp.props = type(camp.props) == "table" and camp.props or {}
    for _, row in ipairs(P.plain(handles)) do camp.props[#camp.props + 1] = row end
    P.metrics.props = P.metrics.props + #handles
    return #handles
end

function P.buildStash(camp)
    local havens = ProjectALife.Havens
    if havens == nil or camp.haven == nil then return false end
    local haven = havens.of(camp.haven)
    local stash = haven ~= nil and havens.stashOf(haven) or nil
    if stash == nil then return false end
    for _, item in ipairs(P.data.stash) do stash.items[#stash.items + 1] = item end
    havens.dirty()
    P.metrics.stash = P.metrics.stash + 1
    return true
end

function P.buildLight(camp, hours)
    local lights = ProjectALife.OutpostLights
    local eggs = P.eggs()
    local square = eggs ~= nil and eggs.squareAt(camp.x + 1, camp.y + 1, 0) or nil
    camp.lightTries = (camp.lightTries or 0) + 1
    if lights ~= nil and square ~= nil and type(lights.campfireAt) == "function" then
        local ok, status = pcall(lights.campfireAt, square, "cars2:" .. tostring(camp.id), hours, nil)
        if ok and (status == "lit" or status == "kept") then
            P.metrics.lights = P.metrics.lights + 1
            return true
        end
    end
    P.metrics.lightFailed = P.metrics.lightFailed + 1
    if camp.lightTries >= P.data.lightTries then
        P.placeProps(camp, P.data.candle)
        return true
    end
    return false
end

function P.build(camp, id, hours)
    if id == "stash" then return P.buildStash(camp) end
    if id == "barricade" then return P.placeProps(camp, P.data.barricade) > 0 end
    if id == "bed" then return P.placeProps(camp, P.data.bed) > 0 end
    if id == "light" then return P.buildLight(camp, hours) end
    return true
end

function P.step(camp, hours)
    if not P.on("followa_cars_camp_build") or camp.state ~= "active" or type(camp.features) ~= "table" then return false end
    camp.built = type(camp.built) == "table" and camp.built or {}
    local near = S.nearestTiles(camp.x, camp.y)
    if near == nil or near > P.data.buildReach or not S.use("squareLoaded", camp.x, camp.y) then return false end
    for _, id in ipairs(C2.data.camp.levels) do
        if camp.features[id] ~= nil and camp.built[id] ~= true then
            if P.build(camp, id, hours) then
                camp.built[id] = true
                P.metrics.built = P.metrics.built + 1
                S.dirty()
                S.log("camp " .. tostring(camp.id) .. " built: " .. id)
                return true
            end
        end
    end
    return false
end

function P.removeAll(camp)
    local eggs = P.eggs()
    local count = 0
    for _, handle in ipairs(type(camp.props) == "table" and camp.props or {}) do
        if eggs ~= nil and eggs.removeHandle(handle) then count = count + 1 end
    end
    camp.props, camp.built = {}, {}
    P.metrics.removed = P.metrics.removed + count
    return count
end

function P.relayFlag(carId, flag, drop)
    if not P.on("followa_cars_horn_relay") or type(isServer) ~= "function" or isServer() ~= true or type(sendServerCommand) ~= "function" then return false end
    local dest = type(flag) == "table" and type(flag.dest) == "table" and flag.dest or nil
    local ok = pcall(sendServerCommand, "ProjectALife", "cars2Flag", { vehicleId = carId, day1 = type(flag) == "table" and flag.day1 == true,
        drop = drop == true, destX = dest ~= nil and dest.x or nil, destY = dest ~= nil and dest.y or nil })
    if ok then P.metrics.flagsSent = P.metrics.flagsSent + 1 end
    return ok
end

function P.onHorn(player, args)
    if not P.on("followa_cars_horn_relay") or player == nil or type(args) ~= "table" or tonumber(args.vehicleId) == nil then return false end
    local id = tonumber(args.vehicleId)
    local car = type(getVehicleById) == "function" and getVehicleById(id) or nil
    if car == nil or S.flags[id] == nil or (args.state ~= "start" and args.state ~= "stop") then
        P.metrics.hornRefused = P.metrics.hornRefused + 1
        return false
    end
    local dx, dy = car:getX() - player:getX(), car:getY() - player:getY()
    if dx * dx + dy * dy > P.data.hornReach * P.data.hornReach then
        P.metrics.hornRefused = P.metrics.hornRefused + 1
        return false
    end
    if args.state == "start" and type(car.onHornStart) == "function" then car:onHornStart()
    elseif args.state == "stop" and type(car.onHornStop) == "function" then car:onHornStop() end
    P.metrics.horns = P.metrics.horns + 1
    return true
end

function P.onCommand(module, command, player, args)
    if module == "ProjectALife" and command == "cars2Horn" then P.onHorn(player, args) end
end

if type(Events) == "table" and Events.OnClientCommand ~= nil then Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:P.onCommand", P.onCommand) or P.onCommand) end

return P
