require "ProjectALife/Behaviours/ALifeModuleRegistry"
require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Registry = ProjectALife.ModuleRegistry

local M = {
    data = { seatReach = 6, stopKmh = 2, retryMs = 6000, idleMs = 400, walkTimeoutMs = 6000, apiRetryMs = 30000 },
    riding = {},
    retryAt = {},
    metrics = { seated = 0, left = 0, refused = 0, walked = 0, expired = 0, noApi = 0 },
    lastReason = nil,
}
ProjectALife.ModuleCarRide = M

function M.on()
    local x = ProjectALife.Experiments
    return x ~= nil and type(x.enabled) == "function" and x.enabled("followa_cars_ride") == true
end

function M.carOf(character)
    if character == nil or type(character.getVehicle) ~= "function" then return nil end
    local ok, car = pcall(character.getVehicle, character)
    if ok then return car end
    return nil
end

function M.speedOf(car)
    if car == nil or type(car.getCurrentSpeedKmHour) ~= "function" then return 0 end
    local ok, speed = pcall(car.getCurrentSpeedKmHour, car)
    return ok and tonumber(speed) or 0
end

function M.owner(key)
    local speech = ProjectALife.Speech
    local list = {}
    pcall(function()
        local online = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
        if online ~= nil and online:size() > 0 then
            for index = 0, online:size() - 1 do list[#list + 1] = online:get(index) end
        elseif type(getSpecificPlayer) == "function" and getSpecificPlayer(0) ~= nil then
            list[1] = getSpecificPlayer(0)
        end
    end)
    for _, player in ipairs(list) do
        if speech ~= nil and speech.playerKey(player) == key then return player end
    end
    return nil
end

function M.clear(actor)
    local talk = ProjectALife.Talk
    if talk ~= nil and type(talk.writeMemory) == "function" then
        talk.writeMemory(actor.uid, function(memory) memory.talk2Ride = nil end)
    end
end

function M.release(actor, why)
    local member = M.riding[actor.uid]
    M.riding[actor.uid] = nil
    M.retryAt[actor.uid] = nil
    if member ~= nil and why ~= "gone" then
        local boarding = ProjectALife.DrivingBoarding
        if boarding ~= nil and type(boarding.unseat) == "function" then pcall(boarding.unseat, member) end
    end
    if member ~= nil then M.metrics.left = M.metrics.left + 1 end
    M.clear(actor)
    return member ~= nil
end

function M.idle(actor, context)
    if type(context.setActivity) == "function" then context.setActivity(actor, "idle", "cars2_ride") end
    return { kind = "idle", intent = "cars2_ride", cooldownUntilMs = context.now + M.data.idleMs }
end

function M.evaluate(actor, shell, context)
    local ride = type(actor.memory) == "table" and actor.memory.talk2Ride or nil
    if type(ride) ~= "table" or shell == nil then return nil end
    local uid, now = actor.uid, context.now
    local member = M.riding[uid]
    if not M.on() then
        if member ~= nil then M.release(actor, "off") end
        return nil
    end
    local owner = M.owner(ride.key)
    local car = M.carOf(owner)
    if member ~= nil then
        if M.carOf(shell) ~= member.vehicle or car ~= member.vehicle then
            M.release(actor, M.carOf(shell) ~= member.vehicle and "gone" or "order")
            return nil
        end
        return M.idle(actor, context)
    end
    if now > (tonumber(ride.untilMs) or 0) or owner == nil then
        M.metrics.expired = M.metrics.expired + 1
        M.clear(actor)
        return nil
    end
    if car == nil or M.speedOf(car) > M.data.stopKmh or now < (M.retryAt[uid] or 0) then return nil end
    local boarding = ProjectALife.DrivingBoarding
    if boarding == nil or type(boarding.seatNpc) ~= "function" then
        M.metrics.noApi = M.metrics.noApi + 1
        M.retryAt[uid] = now + M.data.apiRetryMs
        return nil
    end
    local dx, dy = shell:getX() - car:getX(), shell:getY() - car:getY()
    if math.sqrt(dx * dx + dy * dy) > M.data.seatReach then
        if type(context.startMovement) ~= "function" then return nil end
        local moving = context.startMovement(actor, shell, { x = car:getX(), y = car:getY(), z = car:getZ() }, "cars2_board",
            { pace = "run", timeoutMs = M.data.walkTimeoutMs, tolerance = M.data.seatReach - 1 })
        if moving ~= nil then M.metrics.walked = M.metrics.walked + 1 end
        return moving
    end
    local ok, seated, seat = pcall(boarding.seatNpc, shell, car, { reach = M.data.seatReach + 2 })
    if ok and seated ~= nil then
        M.riding[uid] = seated
        M.metrics.seated = M.metrics.seated + 1
        return M.idle(actor, context)
    end
    M.metrics.refused = M.metrics.refused + 1
    M.lastReason = ok and tostring(seat) or tostring(seated)
    M.retryAt[uid] = now + M.data.retryMs
    return nil
end

if Registry ~= nil and type(Registry.register) == "function" then
    Registry.register({
        id = "cars2_ride",
        label = "Car ride",
        summary = "Walks a crew you offered a ride to your car and seats them.",
        kind = "orders",
        priority = 7,
        evaluate = function(actor, shell, context) return M.evaluate(actor, shell, context) end,
    })
end

return M
