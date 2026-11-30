require "ProjectALife/Companions/ALifeCompanions"

ProjectALife = ProjectALife or {}

local Ride = {
    riding = {},
    retryAt = {},
    manual = {},
    waiting = {},
    metrics = { seated = 0, left = 0, refused = 0, walked = 0, noApi = 0, waited = 0, ordered = 0, skipped = 0 },
    lastReason = nil,
}
ProjectALife.CompanionRide = Ride

function Ride.carOf(character)
    if character == nil or type(character.getVehicle) ~= "function" then return nil end
    local ok, car = pcall(character.getVehicle, character)
    if ok then return car end
    return nil
end

function Ride.rowOn()
    local x = ProjectALife.Experiments
    return x ~= nil and type(x.enabled) == "function" and x.enabled("companion_autoboard") == true
end

function Ride.autoOn()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) == "table" and vars.Companions_AutoBoard == false then return false end
    return true
end

function Ride.modeOf(uid)
    if not Ride.rowOn() then return nil end
    return Ride.manual[uid]
end

function Ride.order(player, key, targets, mode, now)
    local C = ProjectALife.Companions
    if not Ride.rowOn() then return C.refuse(player, "unknown_order") end
    if mode == "in" and Ride.carOf(player) == nil then return C.refuse(player, "no_car") end
    local done = 0
    for _, uid in ipairs(targets) do
        local entry = nil
        local actors = ProjectALife.ActorRegistry
        local record = nil
        if actors ~= nil and type(actors.read) == "function" then record = actors.read(uid) end
        if record ~= nil then entry = C.entry(record) end
        if entry ~= nil and entry.owner == key then
            Ride.manual[uid] = mode
            Ride.retryAt[uid] = nil
            Ride.waiting[uid] = nil
            if mode == "out" and Ride.riding[uid] ~= nil then
                Ride.release(uid, "order")
                Ride.manual[uid] = mode
            end
            if mode == "in" and type(entry.state) == "table" and entry.state.move ~= "follow" then
                C.write(uid, function(r)
                    local inner = r.memory.companion
                    if type(inner) == "table" and inner.owner == key and type(inner.state) == "table" then
                        C.rules().applyOrder(inner.state, "follow", nil, now)
                    end
                end)
            end
            done = done + 1
        end
    end
    if done == 0 then return C.refuse(player, "not_yours") end
    Ride.metrics.ordered = Ride.metrics.ordered + done
    C.reply(player, "companionResult", { ok = true, action = "order", order = mode == "in" and "ride_in" or "ride_out", count = done })
    return true
end

function Ride.speedOf(car)
    if car == nil or type(car.getCurrentSpeedKmHour) ~= "function" then return 0 end
    local ok, speed = pcall(car.getCurrentSpeedKmHour, car)
    return ok and tonumber(speed) or 0
end

function Ride.api()
    local boarding = ProjectALife.DrivingBoarding
    if boarding ~= nil and type(boarding.seatNpc) == "function" then return boarding end
    return nil
end

function Ride.release(uid, why)
    local member = Ride.riding[uid]
    Ride.riding[uid] = nil
    Ride.retryAt[uid] = nil
    Ride.waiting[uid] = nil
    if why ~= "order" then Ride.manual[uid] = nil end
    if member == nil then return false end
    local boarding = ProjectALife.DrivingBoarding
    if why ~= "gone" and boarding ~= nil and type(boarding.unseat) == "function" then pcall(boarding.unseat, member) end
    Ride.metrics.left = Ride.metrics.left + 1
    local companions = ProjectALife.Companions
    if companions ~= nil then companions.emit("companion_ride_left", { uid = uid, why = why }) end
    return true
end

function Ride.flat(shell, car)
    local dx, dy = shell:getX() - car:getX(), shell:getY() - car:getY()
    return math.sqrt(dx * dx + dy * dy)
end

function Ride.leaveIfNeeded(actor, shell, state, owner, now)
    local uid = actor.uid
    local member = Ride.riding[uid]
    if member == nil then return false end
    local C = ProjectALife.Companions
    local why = nil
    if Ride.carOf(shell) ~= member.vehicle then
        why = "gone"
    elseif owner == nil or Ride.carOf(owner) ~= member.vehicle or state.move ~= "follow"
            or C.rules().rideBusy(state, now, C.settings.targetMs) or Ride.modeOf(uid) == "out" then
        why = "order"
    end
    if why == nil then return false end
    if Ride.rowOn() and why == "order" and Ride.carOf(owner) == nil then Ride.manual[uid] = nil end
    Ride.release(uid, why)
    Ride.retryAt[uid] = now + C.rules().RIDE.retryMs
    return true
end

function Ride.idle(context, actor)
    if type(context.setActivity) == "function" then context.setActivity(actor, "idle", "companion_ride") end
    return { kind = "idle", intent = "companion_ride", cooldownUntilMs = context.now + 400 }
end

function Ride.wait(context, actor)
    if type(context.setActivity) == "function" then context.setActivity(actor, "idle", "companion_ride_wait") end
    return { kind = "idle", intent = "companion_ride_wait", cooldownUntilMs = context.now + 400 }
end

function Ride.wants(uid)
    if not Ride.rowOn() then return true end
    local mode = Ride.manual[uid]
    if mode == "out" then return false end
    if mode == "in" then return true end
    if Ride.autoOn() then return true end
    Ride.metrics.skipped = Ride.metrics.skipped + 1
    return false
end

function Ride.step(actor, shell, context, state, owner)
    local C = ProjectALife.Companions
    local rules = C.rules()
    local uid = actor.uid
    local car = Ride.carOf(owner)
    local member = Ride.riding[uid]
    local busy = rules.rideBusy(state, context.now, C.settings.targetMs)
    if member ~= nil then return Ride.idle(context, actor) end
    if car == nil then
        Ride.manual[uid] = nil
        Ride.waiting[uid] = nil
        return nil
    end
    if not Ride.wants(uid) then return nil end
    local now = context.now
    local gap = Ride.flat(shell, car)
    if now < (Ride.retryAt[uid] or 0) then
        if Ride.waiting[uid] == car and gap <= rules.RIDE.seatReach + 2 then return Ride.wait(context, actor) end
        return nil
    end
    if not rules.rideWanted(state, Ride.speedOf(car), gap, busy) then return nil end
    local boarding = Ride.api()
    if boarding == nil then
        Ride.metrics.noApi = Ride.metrics.noApi + 1
        Ride.retryAt[uid] = now + rules.RIDE.apiRetryMs
        return nil
    end
    if gap > rules.RIDE.seatReach then
        if type(context.startMovement) ~= "function" then return nil end
        local moving = context.startMovement(actor, shell, { x = car:getX(), y = car:getY(), z = car:getZ() }, "companion_board",
            { pace = "run", timeoutMs = 6000, tolerance = rules.RIDE.seatReach - 1 })
        if moving ~= nil then Ride.metrics.walked = Ride.metrics.walked + 1 end
        return moving
    end
    local ok, seated, seat = pcall(boarding.seatNpc, shell, car, { reach = rules.RIDE.seatReach + 2 })
    if ok and seated ~= nil then
        Ride.riding[uid] = seated
        Ride.metrics.seated = Ride.metrics.seated + 1
        C.emit("companion_ride", { uid = uid, seat = seat })
        return Ride.idle(context, actor)
    end
    Ride.metrics.refused = Ride.metrics.refused + 1
    Ride.lastReason = ok and tostring(seat) or tostring(seated)
    Ride.retryAt[uid] = now + rules.RIDE.retryMs
    if Ride.rowOn() then
        Ride.waiting[uid] = car
        Ride.metrics.waited = Ride.metrics.waited + 1
        return Ride.wait(context, actor)
    end
    return nil
end

return Ride
