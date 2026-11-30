ProjectALife = ProjectALife or {}
local P = { server = setmetatable({}, { __mode = "k" }), active = {}, pending = {}, seen = {}, serial = 0,
    leaseMs = 3500, refreshMs = 1000, targetRefreshMs = 250, targetMs = 2500, range = 160, nextTick = 0, sent = 0, applied = 0 }
ProjectALife.CarFirePresentation = P

local function finite(n)
    return type(n) == "number" and n == n and n > -math.huge and n < math.huge
end

local function text(value, limit)
    return type(value) == "string" and #value > 0 and #value <= limit
end

function P.on()
    local lab = ProjectALife.Experiments
    return ProjectALife.CarWindowPose ~= nil
        or lab ~= nil and type(lab.enabled) == "function" and lab.enabled("cars9_aim_sync") == true
end

function P.identityOf(car)
    local fleet = ProjectALife.DrivingFleet
    if not fleet or type(fleet.vehicleIdentity) ~= "function" then return nil end
    local ok, identity = pcall(fleet.vehicleIdentity, car)
    if ok and type(identity) == "string" then return identity end
end

function P.valid(message)
    return type(message) == "table" and text(message.uid, 128) and finite(message.generation)
        and finite(message.vehicleId) and message.vehicleId == math.floor(message.vehicleId)
        and text(message.vehicleIdentity, 256) and finite(message.seat) and message.seat == math.floor(message.seat)
        and message.seat >= 1 and message.seat < 16 and finite(message.serial) and message.serial > 0
        and (message.aimX == nil and message.aimY == nil and message.aimZ == nil
            or finite(message.aimX) and finite(message.aimY) and finite(message.aimZ)
                and math.abs(message.aimX) <= 1000000 and math.abs(message.aimY) <= 1000000 and math.abs(message.aimZ) <= 64)
        and (message.action == "relax" or (message.action == "aim" or message.action == "shot")
            and (message.kind == "sidearm" or message.kind == "longarm") and text(message.weapon, 128))
end

function P.same(shell, state)
    if not shell or shell:isDead() then return false end
    local data = shell:getModData()
    return data.ProjectALifeUID == state.uid and data.ProjectALifeGeneration == state.generation
end

function P.resolve(state)
    if type(state.seat) ~= "number" or state.seat < 1 then return end
    local car = getVehicleById(state.vehicleId)
    local seats = ProjectALife.DrivingSeats
    if not car or P.identityOf(car) ~= state.vehicleIdentity then return end
    local shell = car:getCharacter(state.seat)
    if not P.same(shell, state) or not seats or seats.vehicle(shell) ~= car then return end
    return shell, car
end

function P.broadcast(state, action)
    if not isServer() then return false end
    local car = getVehicleById(state.vehicleId)
    if not car then return false end
    P.serial = P.serial + 1
    local message = { uid = state.uid, generation = state.generation, vehicleId = state.vehicleId,
        vehicleIdentity = state.vehicleIdentity, seat = state.seat, kind = state.kind, weapon = state.weapon,
        action = action, serial = P.serial, aimX = state.aimX, aimY = state.aimY, aimZ = state.aimZ }
    local players = getOnlinePlayers()
    for index = 0, players:size() - 1 do
        local player = players:get(index)
        if (player:getX() - car:getX()) ^ 2 + (player:getY() - car:getY()) ^ 2 <= P.range ^ 2 then
            sendServerCommand(player, "ProjectALife", "carFirePose", message)
        end
    end
    P.sent = P.sent + 1
    -- Diagnostic for pose reports, off by default: set P.trace = true to log one line whenever a
    -- seat's pose order changes kind.
    if P.trace == true then
        local tag = action .. (state.aimX and ":target" or ":none")
        P.traced = P.traced or {}
        if action ~= "aim" or P.traced[state.uid] ~= tag then
            print("[ALIFE-POSE] car=" .. tostring(state.vehicleId) .. " seat=" .. tostring(state.seat) .. " " .. tag
                .. " was=" .. tostring(P.traced[state.uid]) .. " t=" .. tostring(getTimestampMs()))
        end
        P.traced[state.uid] = tag
    end
    if ProjectALife.Cars9 and type(ProjectALife.Cars9.count) == "function" then ProjectALife.Cars9.count("aimSent") end
    state.sentAt = getTimestampMs()
    state.sentAimX, state.sentAimY, state.sentAimZ = state.aimX, state.aimY, state.aimZ
    return true
end

function P.setTarget(state, target, now)
    local window = ProjectALife.CarWindowPose
    local x, y, z
    if window and type(window.point) == "function" then x, y, z = window.point(target) end
    if x then
        state.aimX, state.aimY, state.aimZ, state.targetUntil = x, y, z, now + P.targetMs
        return true
    end
    return false
end

function P.target(shell, target)
    if not isServer() then return false end
    local state = P.server[shell]
    if not state or P.resolve(state) ~= shell or not P.setTarget(state, target, getTimestampMs()) then return false end
    return P.broadcast(state, "aim")
end

function P.aim(shell, weapon, kind, target)
    if not P.on() or not isServer() or not shell or not weapon or (kind ~= "sidearm" and kind ~= "longarm") then return false end
    local seats, fleet = ProjectALife.DrivingSeats, ProjectALife.DrivingFleet
    local car = seats and seats.vehicle(shell)
    if not car or not fleet then return false end
    local data, seat = shell:getModData(), car:getSeat(shell)
    local state = { uid = data.ProjectALifeUID, generation = data.ProjectALifeGeneration, vehicleId = car:getId(),
        vehicleIdentity = P.identityOf(car), seat = seat, kind = kind, weapon = weapon:getFullType(),
        action = "aim", serial = 1 }
    if not P.valid(state) or P.resolve(state) ~= shell then return false end
    local now, previous = getTimestampMs(), P.server[shell]
    P.setTarget(state, target, now)
    if previous and previous.uid == state.uid and previous.generation == state.generation
            and previous.vehicleIdentity == state.vehicleIdentity and previous.vehicleId == state.vehicleId
            and previous.seat == state.seat and previous.kind == kind and previous.weapon == state.weapon then
        if not target and previous.targetUntil and now < previous.targetUntil then
            state.aimX, state.aimY, state.aimZ, state.targetUntil = previous.aimX, previous.aimY, previous.aimZ, previous.targetUntil
        end
        local changed = state.aimX ~= previous.sentAimX or state.aimY ~= previous.sentAimY or state.aimZ ~= previous.sentAimZ
        state.sentAt = previous.sentAt
        state.sentAimX, state.sentAimY, state.sentAimZ = previous.sentAimX, previous.sentAimY, previous.sentAimZ
        P.server[shell] = state
        if now - previous.sentAt < (changed and P.targetRefreshMs or P.refreshMs) then return true end
    end
    P.server[shell] = state
    return P.broadcast(state, "aim")
end

function P.shot(shell)
    if not P.on() or not isServer() then return false end
    local state = P.server[shell]
    if not state or P.resolve(state) ~= shell then return false end
    return P.broadcast(state, "shot")
end

function P.relax(shell)
    if not isServer() then return false end
    local state = P.server[shell]
    if not state then return false end
    P.server[shell] = nil
    if P.resolve(state) ~= shell then return false end
    return P.broadcast(state, "relax")
end

function P.clear(uid, immediate)
    local state = P.active[uid]
    P.active[uid] = nil
    if not state or not P.same(state.shell, state) then return end
    local hands = ProjectALife.DrivingHands
    local window = ProjectALife.CarWindowPose
    if immediate and window then window.clear(state.shell) end
    if hands then
        if immediate then hands.relaxNow(state.shell) else hands.relax(state.shell) end
    end
    state.shell:setVariable("ALifeDrivingShot", false)
end

function P.release(shell)
    if not shell then return end
    local data = shell:getModData()
    local state = P.active[data.ProjectALifeUID]
    if state and state.shell == shell and state.generation == data.ProjectALifeGeneration then
        P.clear(data.ProjectALifeUID, true)
    end
    local pending = P.pending[data.ProjectALifeUID]
    if pending and pending.message.generation == data.ProjectALifeGeneration then P.pending[data.ProjectALifeUID] = nil end
end

function P.weapon(shell, weaponType)
    local function matching(item)
        return item and type(item.getFullType) == "function" and item:getFullType() == weaponType and item or nil
    end
    local item = matching(shell:getPrimaryHandItem()) or matching(shell:getSecondaryHandItem())
    local hands = ProjectALife.DrivingHands
    local entry = hands and hands.entries[shell]
    if not item and entry and P.same(shell, entry) then item = matching(entry.primary) or matching(entry.secondary) end
    local inventory = not item and type(shell.getInventory) == "function" and shell:getInventory()
    local items = inventory and inventory:getItems()
    if items then
        for index = 0, items:size() - 1 do
            item = matching(items:get(index))
            if item then break end
        end
    end
    return item or instanceItem(weaponType)
end

function P.apply(message, now)
    if not P.valid(message) then return false end
    local shell = P.resolve(message)
    if not shell then return false end
    local previous = P.active[message.uid]
    if previous and (previous.shell ~= shell or previous.generation ~= message.generation
            or previous.vehicleId ~= message.vehicleId or previous.vehicleIdentity ~= message.vehicleIdentity
            or previous.seat ~= message.seat) then
        P.clear(message.uid, true)
        previous = nil
    end
    if message.action == "relax" then P.clear(message.uid) return true end
    local hands = ProjectALife.DrivingHands
    if not hands then return false end
    local item = previous and previous.weapon == message.weapon and previous.item or nil
    if not item then item = P.weapon(shell, message.weapon) end
    if not item or type(item.isRanged) ~= "function" or not item:isRanged() then return false end
    if not hands.aim(shell, item, message.kind) then return false end
    local window = ProjectALife.CarWindowPose
    if window then
        if message.aimX then window.target(shell, { x = message.aimX, y = message.aimY, z = message.aimZ })
        else window.clearTarget(shell) end
    end
    P.active[message.uid] = { uid = message.uid, generation = message.generation, shell = shell, item = item,
        weapon = message.weapon, vehicleId = message.vehicleId, vehicleIdentity = message.vehicleIdentity,
        seat = message.seat, untilMs = now + P.leaseMs }
    if message.action == "shot" then
        local window = ProjectALife.CarWindowPose
        if not window or not window.shot(shell) then shell:setVariable("ALifeDrivingShot", true) end
    end
    P.applied = P.applied + 1
    return true
end

function P.receive(module, command, message)
    if module ~= "ProjectALife" or command ~= "carFirePose" or not isClient() or isServer() or not P.valid(message) then return end
    local now, previous = getTimestampMs(), P.seen[message.uid]
    if previous and message.serial <= previous.serial then return end
    P.seen[message.uid] = { serial = message.serial, at = now }
    P.pending[message.uid] = nil
    if P.apply(message, now) then return end
    local count = 0
    for _ in pairs(P.pending) do count = count + 1 end
    if count < 128 then P.pending[message.uid] = { message = message, untilMs = now + P.refreshMs } end
end

function P.keys(map)
    local out = {}
    for key in pairs(map) do out[#out + 1] = key end
    return out
end

function P.tick()
    if not isClient() or isServer() then return end
    local now = getTimestampMs()
    if now < P.nextTick then return end
    P.nextTick = now + 100
    for _, uid in ipairs(P.keys(P.active)) do
        local state = P.active[uid]
        local same = P.resolve(state) == state.shell
        if now >= state.untilMs or not same then P.clear(uid, not same) end
    end
    for _, uid in ipairs(P.keys(P.pending)) do
        local state = P.pending[uid]
        if state and (now >= state.untilMs or P.apply(state.message, now)) then P.pending[uid] = nil end
    end
    for _, uid in ipairs(P.keys(P.seen)) do
        local state = P.seen[uid]
        if state and now - state.at > 60000 and not P.active[uid] and not P.pending[uid] then P.seen[uid] = nil end
    end
end

function P.reset()
    for _, uid in ipairs(P.keys(P.active)) do P.clear(uid, true) end
    P.active, P.pending, P.seen, P.nextTick = {}, {}, {}, 0
end

if type(Events) == "table" then
    if Events.OnServerCommand then Events.OnServerCommand.Add(P.receive) end
    if Events.OnTick then Events.OnTick.Add(P.tick) end
    if Events.OnDisconnect then Events.OnDisconnect.Add(P.reset) end
end
return P
