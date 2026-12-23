if isClient() then return end

local function register()
    if not isServer() then return end
    if BridgeServer == nil or BridgeServer.Commands == nil then return end
    if BridgeAnimals == nil then return end
    if BridgeServer.Commands.animalHit ~= nil then return end

    BridgeServer.Commands.animalHit = function(player, args)
        if player == nil or args == nil then return end
        local who = nil
        pcall(function() who = player:getUsername() end)
        if who == nil then return end
        local body = BridgeServer.bodies[who]
        if body == nil then return end
        local id = tonumber(args.id)
        if id == nil then return end

        local target = nil
        if BridgeAnimalScan ~= nil and type(BridgeAnimalScan.byOnlineId) == "function" then
            target = BridgeAnimalScan.byOnlineId(id, { tag = "server" })
        end
        if target == nil then return end
        if not BridgeAnimals.hostile(target) then return end

        BridgeAnimals.apply(target, tonumber(args.dmg) or 0, body)
    end
end

Events.OnGameStart.Add(register)
Events.OnServerStarted.Add(register)

local NPC_CALM_RADIUS = 10
local NPC_CALM_TICK = 10
local FLEE_TILES = 6
local COOLDOWN_MS = 2000
local calmTick = 0
local nextFleeAt = setmetatable({}, { __mode = "k" })
local mountsModule = nil
local mountsTried = false

local function noFear()
    local mod = rawget(_G, "BridgeAnimalsNoFear")
    if type(mod) ~= "table" or mod.npcCalm ~= true then return nil end
    return mod
end

local function ridden(a)
    if not mountsTried then
        mountsTried = true
        local ok, m = pcall(require, "HorseMod/Mounts")
        if ok and type(m) == "table" and type(m.hasRider) == "function" then mountsModule = m end
    end
    if mountsModule == nil then return false end
    local ok, yes = pcall(mountsModule.hasRider, a)
    return ok and yes == true
end

local function eligible(a)
    local dead, hook, veh = false, false, false
    pcall(function() dead = a:isDead() == true end)
    if dead then return false end
    pcall(function() hook = a:isOnHook() == true end)
    if hook then return false end
    pcall(function() veh = a:getVehicle() ~= nil end)
    if veh then return false end
    if ridden(a) then return false end
    return true
end

local function nearestReal(a, mod)
    local nearest, nearestD2 = nil, nil
    local ax, ay, az = a:getX(), a:getY(), a:getZ()
    local r2 = NPC_CALM_RADIUS * NPC_CALM_RADIUS
    pcall(function()
        local list = nil
        if BridgeZScan ~= nil and type(BridgeZScan.near) == "function" then
            list = BridgeZScan.near(ax, ay, NPC_CALM_RADIUS + 0.01, { z = az, zTol = 1, tag = "animals.threat" })
        end
        if list == nil then list = getCell():getZombieList() end
        if list == nil then return end
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= nil and not z:isDead() and not mod.isCompanionZombie(z) then
                local dx, dy = z:getX() - ax, z:getY() - ay
                if math.abs(z:getZ() - az) < 1 and dx * dx + dy * dy <= r2 then
                    local d2 = dx * dx + dy * dy
                    if nearestD2 == nil or d2 < nearestD2 then
                        nearest, nearestD2 = z, d2
                    end
                end
            end
        end
    end)
    if nearest == nil then return nil, nil end
    return nearest, math.sqrt(nearestD2)
end

local function react(a, z, dist, now)
    local stress = 0
    pcall(function() stress = a:getStress() end)
    if type(stress) == "number" then
        pcall(function() a:setDebugStress(math.min(100, stress + 7.0e-5 * NPC_CALM_TICK / (14 - dist))) end)
    end
    if dist > FLEE_TILES then return end
    local moving, attacking = false, false
    pcall(function() moving = a:isAnimalMoving() == true end)
    pcall(function() attacking = a:isAnimalAttacking() == true end)
    if moving or attacking then return end
    local at = nextFleeAt[a]
    if at ~= nil and now < at then return end
    nextFleeAt[a] = now + COOLDOWN_MS
    pcall(function() a:getBehavior():forceFleeFromChr(z) end)
end

local function npcCalmTick(force)
    local mod = noFear()
    if mod == nil then return end
    if BridgeAnimalScan == nil or type(BridgeAnimalScan.each) ~= "function" then return end
    if force ~= true then
        calmTick = calmTick + 1
        if calmTick % NPC_CALM_TICK ~= 0 then return end
    end
    local now = getTimestampMs()
    BridgeAnimalScan.each(function(e)
        local a = e.a
        if a ~= nil and mod.isProtectedAnimal(a) and eligible(a) then
            local z, dist = nearestReal(a, mod)
            if z ~= nil then pcall(react, a, z, dist, now) end
        end
    end, { tag = "npcCalm" })
end

Events.OnTick.Add(function() pcall(npcCalmTick) end)
if Events.EveryOneMinute ~= nil then
    Events.EveryOneMinute.Add(function() pcall(npcCalmTick, true) end)
end
