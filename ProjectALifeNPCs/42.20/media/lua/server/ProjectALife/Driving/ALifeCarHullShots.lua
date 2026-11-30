require "ProjectALife/Core/ALifeHandlers"
local Hull = require "ProjectALife/Driving/ALifeCarHullHealth"
local Guard = require "ProjectALife/Driving/ALifeCarHullGuard"
local Vehicles = require "ProjectALife/Driving/ALifeVehicleList"

ProjectALife = ProjectALife or {}
local Shots = { last = setmetatable({}, { __mode = "k" }), rates = setmetatable({}, { __mode = "k" }),
    pending = {}, ratePerSecond = 20, burst = 6, expireMs = 500 }
ProjectALife.CarHullShots = Shots

local function invoke(object, name, ...)
    if not object or type(object[name]) ~= "function" then return nil end
    return object[name](object, ...)
end

local function call(object, name, ...)
    local ok, value = pcall(invoke, object, name, ...)
    if ok then return value end
end

local function finite(value)
    return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function authority()
    return type(isClient) == "function" and not isClient()
end

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

local function ammoKey(weapon)
    local ammo = call(weapon, "getAmmoType")
    return tostring(call(ammo, "getItemKey") or ammo or ""):lower():gsub("^base[%.:]", ""):gsub("_", "")
end

function Shots.damage(weapon, distance)
    if not weapon or call(weapon, "IsWeapon") ~= true then return 0 end
    local fullType = tostring(call(weapon, "getFullType") or "")
    if fullType == "Base.BareHands" then return 0 end
    local maximum = call(weapon, "getMaxDamage")
    if not finite(maximum) or maximum <= 0 then return 0 end
    if not ProjectALife.CarCombatHealth.firearm(weapon) then return clamp(maximum * 6, 2, 12) end
    local ammo = ammoKey(weapon)
    if ammo == "shotgunshells" then
        local far = finite(distance) and distance or 0
        return 100 - 60 * clamp((far - 8) / 12, 0, 1)
    end
    local damage = { bullets9mm = 20, bullets38 = 16, bullets45 = 26, bullets357 = 29,
        bullets44 = 32, bullets556 = 40, bullets308 = 50, ["556bullets"] = 40, ["308bullets"] = 50 }
    return damage[ammo] or clamp(maximum * 25, 15, 60)
end

local function validPlayer(player, weapon)
    if type(instanceof) ~= "function" or not instanceof(player, "IsoPlayer") or call(player, "isDead") ~= false then return false end
    if call(player, "getPrimaryHandItem") ~= weapon or call(weapon, "IsWeapon") ~= true then return false end
    if call(player, "isDoShove") == true or call(player, "isDoStomp") == true or call(player, "isDoGrapple") == true
            or call(player, "isPerformingShoveAnimation") == true or call(player, "isPerformingStompAnimation") == true
            or call(player, "isPerformingGrappleGrabAnimation") == true or call(player, "getVariableBoolean", "PistolWhipAnim") == true then return false end
    local condition = call(weapon, "getCondition")
    if finite(condition) and condition <= 0 then return false end
    if not (type(isServer) == "function" and isServer()) and ProjectALife.CarCombatHealth.firearm(weapon)
            and (call(player, "isRangedWeaponEmpty") == true or call(weapon, "isJammed") == true) then return false end
    return Shots.damage(weapon, 0) > 0
end

local function vector(x, y, z)
    local value = Vector3f.new()
    value:set(x, y, z)
    return value
end

local function clearRay(shot, x, y, z)
    if not LosUtil or type(LosUtil.lineClear) ~= "function" then return false end
    local ok, result = pcall(LosUtil.lineClear, getCell(), math.floor(shot.x), math.floor(shot.y), math.floor(shot.z),
        math.floor(x), math.floor(y), math.floor(z), false)
    if not ok or result == nil then return false end
    local values = LosUtil.TestResults
    if values and (result == values.Blocked or result == values.ClearThroughClosedDoor) then return false end
    local text = tostring(result)
    return text ~= "Blocked" and text ~= "ClearThroughClosedDoor"
end

function Shots.nearest(shot, dx, dy, range)
    if not Vector3f or type(Vector3f.new) ~= "function" or type(getCell) ~= "function" then return nil end
    local start = vector(shot.x, shot.y, shot.z)
    local finish = vector(shot.x + dx * range, shot.y + dy * range, shot.z)
    local result, nearest = Vector3f.new(), nil
    Vehicles.each(getCell(), function(car)
        if call(car, "getId") == nil or getVehicleById(car:getId()) ~= car then return end
        local point = call(car, "getIntersectPoint", start, finish, result)
        if not point then return end
        local x, y, z = call(point, "x"), call(point, "y"), call(point, "z")
        if not finite(x) or not finite(y) or not finite(z) then return end
        local distance = math.sqrt((x - shot.x)^2 + (y - shot.y)^2)
        if distance <= range + 0.01 and (not nearest or distance < nearest.distance) then
            nearest = { car = car, x = x, y = y, z = z, distance = distance }
        end
    end)
    return nearest
end

local function candidate(shot, hit)
    return hit and Hull.eligible(hit.car) and clearRay(shot, hit.x, hit.y, hit.z)
end

local function damageAt(shot, distance)
    if shot.shotgun then return 100 - 60 * clamp((distance - 8) / 12, 0, 1) end
    return shot.baseDamage
end

local function consume(player, now)
    local rate = Shots.rates[player]
    if not rate then rate = { at = now, tokens = Shots.burst } Shots.rates[player] = rate end
    rate.tokens = math.min(Shots.burst, rate.tokens + math.max(0, now - rate.at) * Shots.ratePerSecond / 1000)
    rate.at = now
    if rate.tokens < 1 then return false end
    rate.tokens = rate.tokens - 1
    return true
end

function Shots.onWeaponHitPoint(player, weapon)
    if not authority() then return false end
    if player then Shots.last[player] = nil end
    if not validPlayer(player, weapon) then return false end
    local now = getTimestampMs()
    if #Shots.pending >= 256 then return false end
    local x, y, z = call(player, "getX"), call(player, "getY"), call(player, "getZ")
    local angle, range = call(player, "getLookAngleRadians"), call(weapon, "getMaxRange", player)
    if not finite(x) or not finite(y) or not finite(z) or not finite(angle) or not finite(range) or range <= 0 then return false end
    if not consume(player, now) then return false end
    local shot = { player = player, weapon = weapon, at = now, x = x, y = y, z = z, range = math.min(100, range),
        firearm = ProjectALife.CarCombatHealth.firearm(weapon), baseDamage = Shots.damage(weapon, 0),
        shotgun = ammoKey(weapon) == "shotgunshells" }
    shot.nearest = Shots.nearest(shot, math.cos(angle), math.sin(angle), shot.range)
    if candidate(shot, shot.nearest) then
        shot.hit = shot.nearest
        shot.damage = damageAt(shot, shot.hit.distance)
        if shot.firearm then Guard.noteShot(shot.hit.car, shot.damage, now) end
        Guard.prepare(shot.hit.car)
    end
    Shots.last[player] = shot
    Shots.pending[#Shots.pending + 1] = shot
    return true
end

function Shots.blocked(shell, player, weapon)
    if not authority() then return false end
    local shot = Shots.last[player]
    local now = getTimestampMs()
    if not shot or shot.done or shot.weapon ~= weapon or not shot.firearm or now < shot.at or now - shot.at > Shots.expireMs then return false end
    local context = ProjectALife.CarCombatHealth.context(shell)
    if not context or not Hull.eligible(context.car) then return false end
    local x, y, z = call(shell, "getX"), call(shell, "getY"), call(shell, "getZ")
    if not finite(x) or not finite(y) or not finite(z) or math.floor(z) ~= math.floor(shot.z) then return false end
    local dx, dy = x - shot.x, y - shot.y
    local distance = math.sqrt(dx * dx + dy * dy)
    if distance > shot.range + 0.25 or distance < 0.001 or not clearRay(shot, x, y, z) then return false end
    local front = Shots.nearest(shot, dx / distance, dy / distance, distance + 0.25)
    if front and front.car ~= context.car and front.distance < distance then return false end
    if not shot.confirmed or distance < shot.confirmed.distance then
        shot.confirmed = { car = context.car, x = x, y = y, z = z, distance = distance, shell = shell }
        shot.hit, shot.damage = shot.confirmed, damageAt(shot, distance)
        Guard.noteShot(context.car, shot.damage, now)
        Guard.prepare(context.car)
    end
    return true
end

local function provoke(shot, car)
    local fence, health = ProjectALife.AIFence, ProjectALife.Health
    if not fence or not health or type(health.onEngineHit) ~= "function" then return end
    local shell = shot.confirmed and shot.confirmed.shell or call(car, "getCharacter", 0)
    if not ProjectALife.CarCombatHealth.npc(shell, false) then return end
    if type(fence.companionSpared) == "function" and fence.companionSpared(shell, shot.player) then return end
    local forgiven = type(fence.friendForgives) == "function" and fence.friendForgives(shell, shot.player, shot.at) == true
    health.onEngineHit(shell, shot.player, "torso", shot.at, nil, forgiven, shot.weapon, true)
end

function Shots.commit(shot, now)
    if shot.done then return false end
    shot.done = true
    local hit = shot.hit
    if not authority() or now < shot.at or now - shot.at > Shots.expireMs or not hit or not Hull.eligible(hit.car) then return false end
    local state = Hull.ensure(hit.car)
    if not state or state.current <= 0 then return false end
    local applied = Hull.apply(hit.car, shot.damage)
    if not finite(applied) or applied <= 0 then return false end
    pcall(provoke, shot, hit.car)
    return true
end

function Shots.tick()
    local pending = Shots.pending
    Shots.pending = {}
    if not authority() then Shots.reset() return end
    local now = getTimestampMs()
    for _, shot in ipairs(pending) do pcall(Shots.commit, shot, now) end
end

function Shots.reset()
    Shots.pending, Shots.last = {}, setmetatable({}, { __mode = "k" })
    Shots.rates = setmetatable({}, { __mode = "k" })
end

if Events then
    for event, fn in pairs({ OnWeaponSwingHitPoint = Shots.onWeaponHitPoint, OnTick = Shots.tick, OnGameStart = Shots.reset, OnDisconnect = Shots.reset }) do
        if Events[event] and type(Events[event].Add) == "function" then
            if event == "OnWeaponSwingHitPoint" then Events[event].Add(fn)
            elseif ProjectALife.Handlers and type(ProjectALife.Handlers.add) == "function" then
                ProjectALife.Handlers.add(event, "ALifeCarHullShots", fn)
            else Events[event].Add(fn) end
        end
    end
end

return Shots
