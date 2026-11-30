ProjectALife = ProjectALife or {}

local Cars = {
    resultCommand = "adminCarsResult",
    metrics = { away = 0, options = 0, refused = 0 },
}
ProjectALife.CarsToolServer = Cars

function Cars.tool()
    require "ProjectALife/Driving/ALifeCarsTool"
    return ProjectALife.CarsTool
end

function Cars.reply(Service, player, payload)
    if payload.ok ~= true then Cars.metrics.refused = Cars.metrics.refused + 1 end
    Service.sendReply(player, Cars.resultCommand, payload)
    return payload.ok == true
end

function Cars.escape(id, car)
    local leave = ProjectALife.CarLeaveServer
    if leave == nil or type(leave.use) ~= "function" then return nil, "drive_off_unavailable" end
    local route, why = leave.use("escapeRoute", { id = id }, car, nil)
    if route == nil then return nil, why or "no_escape_road" end
    local out = {}
    for index = 1, math.min(#route, Cars.tool().maxRoute) do
        out[#out + 1] = { x = route[index].x, y = route[index].y }
    end
    return out, nil
end

function Cars.driveAway(Service, player, args)
    local id = tonumber(args.vehicleId)
    local car = id ~= nil and getVehicleById(id) or nil
    if car == nil then
        return Cars.reply(Service, player, { ok = false, action = "driveAway", vehicleId = id, reason = "not_loaded" })
    end
    local route, why = Cars.escape(id, car)
    if route == nil then
        return Cars.reply(Service, player, { ok = false, action = "driveAway", vehicleId = id, reason = tostring(why) })
    end
    Cars.metrics.away = Cars.metrics.away + 1
    return Cars.reply(Service, player, { ok = true, action = "driveAway", vehicleId = id, route = route })
end

function Cars.option(Service, player, args)
    local ok, value = Cars.tool().applyOption(args.key, args.value)
    if not ok then
        return Cars.reply(Service, player, { ok = false, action = "option", key = args.key, reason = tostring(value) })
    end
    Cars.metrics.options = Cars.metrics.options + 1
    return Cars.reply(Service, player, { ok = true, action = "option", key = args.key, value = value })
end

function Cars.handle(Service, player, args)
    local action = type(args) == "table" and args.action or nil
    if action == "driveAway" then return Cars.driveAway(Service, player, args) end
    if action == "option" then return Cars.option(Service, player, args) end
    return Cars.reply(Service, player, { ok = false, action = tostring(action), reason = "cars_action_unknown" })
end

return Cars
