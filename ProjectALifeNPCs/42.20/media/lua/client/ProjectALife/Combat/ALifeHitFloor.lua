require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeOptions"

ProjectALife = ProjectALife or {}

if ProjectALife.HitFloor ~= nil then return ProjectALife.HitFloor end

local M = { optionName = "FirearmUseDamageChance", adapters = {}, queue = {}, ticks = 0, shot = nil, base = nil, toggled = false,
    lines = 0, maxLines = 400, loggedMp = false,
    metrics = { shots = 0, boosted = 0, hits = 0, fallbacks = 0, applied = 0, kills = 0, engineDamaged = 0, engineDead = 0,
        skippedOwned = 0, skippedMp = 0, failed = 0, swings = 0, toppedUp = 0, claims = 0, claimFailed = 0 }, bound = {} }
ProjectALife.HitFloor = M

function M.client()
    if type(M.adapters.client) == "function" then return M.adapters.client() end
    return type(isClient) == "function" and isClient() == true
end

-- A multiplayer client rolls the to-hit for zombies itself (CombatManager.isHitRolledByClient), so with row mp_hit_floor
-- it boosts its own shots; damage it cannot own goes to the server as a claim.
function M.mp()
    if type(M.adapters.mp) == "function" then return M.adapters.mp() end
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("mp_hit_floor") == true
end

function M.out(text)
    if type(M.adapters.out) == "function" then return M.adapters.out(text) end
    print(text)
end

function M.call(object, method, ...)
    if object == nil or type(object[method]) ~= "function" then return nil end
    local ok, value = pcall(object[method], object, ...)
    if not ok then return nil end
    return value
end

function M.floor()
    local options = ProjectALife.Options
    if options == nil or type(options.zombieHitFloor) ~= "function" then return 0 end
    return tonumber(options.zombieHitFloor()) or 0
end

function M.minimum()
    local options = ProjectALife.Options
    if options == nil or type(options.zombieMinBulletDamage) ~= "function" then return 0 end
    return tonumber(options.zombieMinBulletDamage()) or 0
end

function M.option()
    if type(M.adapters.option) == "function" then return M.adapters.option() end
    if type(getSandboxOptions) ~= "function" then return nil end
    local options = getSandboxOptions()
    if options == nil or type(options.getOptionByName) ~= "function" then return nil end
    local option = options:getOptionByName(M.optionName)
    if option == nil or type(option.getValue) ~= "function" or type(option.setValue) ~= "function" then return nil end
    return option
end

function M.write(option, value)
    local ok = pcall(option.setValue, option, value)
    if not ok or tonumber(option:getValue()) ~= value then
        M.metrics.failed = M.metrics.failed + 1
        return false
    end
    if type(SandboxVars) == "table" then SandboxVars[M.optionName] = value end
    return true
end

function M.roll(percent)
    if type(M.adapters.roll) == "function" then return M.adapters.roll(percent) end
    if percent >= 100 then return true end
    if type(ZombRand) ~= "function" then return false end
    return ZombRand(100) < percent
end

function M.randFloat(low, high)
    if type(M.adapters.randFloat) == "function" then return M.adapters.randFloat(low, high) end
    if high <= low or type(ZombRandFloat) ~= "function" then return low end
    return ZombRandFloat(low, high)
end

function M.isLocalPlayer(who)
    if who == nil or type(instanceof) ~= "function" or not instanceof(who, "IsoPlayer") then return false end
    return M.call(who, "isLocalPlayer") == true
end

function M.isGun(weapon)
    return weapon ~= nil and M.call(weapon, "isRanged") == true
end

function M.health(zombie)
    return tonumber(M.call(zombie, "getHealth"))
end

function M.owned(zombie)
    local fence = ProjectALife.AIFence
    if fence ~= nil and type(fence.owned) == "table" and fence.owned[zombie] == true then return true end
    if M.client() then
        local uid = M.call(zombie, "GetVariable", "ALifeUID")
        if type(uid) == "string" and uid ~= "" then return true end
    end
    local data = M.call(zombie, "getModData")
    if type(data) ~= "table" then return false end
    for key in pairs(data) do
        if type(key) == "string" and string.sub(key, 1, 12) == "ProjectALife" then return true end
    end
    return false
end

function M.idOf(zombie)
    local id = M.call(zombie, "getID")
    if id == nil then return "?" end
    return tostring(id)
end

function M.restore()
    if not M.toggled then return end
    M.toggled = false
    local option = M.option()
    if option ~= nil and M.base ~= nil and tonumber(option:getValue()) ~= M.base then M.write(option, M.base) end
end

-- OnWeaponSwingHitPoint runs at the top of CombatManager.attackCollisionCheck, before the engine rolls to-hit
-- (getHitData reads SandboxOptions.firearmUseDamageChance on every roll). A boosted shot lets a failed roll through as
-- a zero-damage hit (value 2); every other shot keeps the base value, so a failed roll there stays what the world says.
function M.onSwing(player, weapon)
    if M.client() and not M.mp() then
        M.metrics.skippedMp = M.metrics.skippedMp + 1
        return false
    end
    local floor = M.floor()
    if floor <= 0 then
        M.restore()
        M.shot = nil
        return false
    end
    if not M.isLocalPlayer(player) or not M.isGun(weapon) then return false end
    local option = M.option()
    if option == nil then
        M.metrics.failed = M.metrics.failed + 1
        return false
    end
    local current = tonumber(option:getValue())
    if not M.toggled then M.base = current end
    if M.base == nil or current == nil then return false end
    local boost = M.roll(floor) == true
    M.metrics.shots = M.metrics.shots + 1
    local value = M.base
    if boost then
        M.metrics.boosted = M.metrics.boosted + 1
        if value < 2 then value = 2 end
    end
    if current ~= value then M.write(option, value) end
    M.toggled = value ~= M.base
    M.shot = { boost = boost, born = M.ticks }
    return boost
end

-- OnHitZombie fires inside IsoZombie.Hit before any damage. A hit of a boosted shot, and with a minimum bullet damage
-- every local firearm hit, is remembered and judged on the next tick.
function M.onHit(zombie, attacker, bodyPart, weapon)
    if zombie == nil or M.client() and not M.mp() then return false end
    local shot = M.shot
    local boosted = shot ~= nil and shot.boost == true and M.floor() > 0
    local minimum = M.minimum()
    if not boosted and minimum <= 0 then return false end
    if not M.isLocalPlayer(attacker) or not M.isGun(weapon) then return false end
    if M.call(zombie, "isDead") == true then return false end
    if M.owned(zombie) then
        M.metrics.skippedOwned = M.metrics.skippedOwned + 1
        return false
    end
    M.metrics.hits = M.metrics.hits + 1
    for index = 1, #M.queue do
        local entry = M.queue[index]
        if entry.zombie == zombie and entry.shot == shot then
            entry.hits = entry.hits + 1
            if boosted then entry.boost = true end
            return true
        end
    end
    M.queue[#M.queue + 1] = { zombie = zombie, attacker = attacker, weapon = weapon, shot = shot, boost = boosted,
        minimum = minimum, before = M.health(zombie), hits = 1 }
    return true
end

function M.damage(weapon)
    local low = tonumber(M.call(weapon, "getMinDamage")) or 0
    local high = tonumber(M.call(weapon, "getMaxDamage")) or low
    if high < low then high = low end
    local damage = M.randFloat(low, high)
    local chance = tonumber(M.call(weapon, "getCriticalChance")) or 0
    local multiplier = tonumber(M.call(weapon, "getCriticalDamageMultiplier")) or 1
    if chance > 0 and multiplier > 1 and M.roll(chance) then damage = damage * multiplier end
    return damage
end

-- hitConsequences is the engine's own tail of a hit: damage, kill counts, Kill(weapon, attacker). Its last flag skips the
-- hit reaction, which the failed roll already played.
function M.apply(zombie, attacker, weapon, damage)
    if type(zombie.hitConsequences) == "function" then
        local ok = pcall(zombie.hitConsequences, zombie, weapon, attacker, false, damage, true)
        if ok then return true end
    end
    local health = M.health(zombie)
    if health == nil or type(zombie.setHealth) ~= "function" then return false end
    zombie:setHealth(math.max(0, health - damage))
    if health - damage <= 0 and type(zombie.Kill) == "function" then pcall(zombie.Kill, zombie, attacker) end
    return true
end

-- A real bullet hit removes at least the minimum per hit, so arm and leg hits (x0.05 in the engine) still count.
function M.topUp(entry, delta)
    if M.client() then return "server" end
    local minimum = (tonumber(entry.minimum) or 0) * (tonumber(entry.hits) or 1)
    if minimum <= 0 or delta >= minimum then return "engine" end
    if M.call(entry.zombie, "isInvulnerable") == true then return "engine" end
    local extra = minimum - delta
    local applied = M.apply(entry.zombie, entry.attacker, entry.weapon, extra)
    if applied then
        M.metrics.toppedUp = M.metrics.toppedUp + 1
        if M.call(entry.zombie, "isDead") == true then M.metrics.kills = M.metrics.kills + 1 end
    end
    if M.lines < M.maxLines then
        M.lines = M.lines + 1
        M.out("[ALIFE-JS5HIT] topup id=" .. M.idOf(entry.zombie) .. " delta=" .. string.format("%.3f", delta)
            .. " extra=" .. string.format("%.3f", extra) .. " applied=" .. tostring(applied))
    end
    return "topup"
end

function M.resolve(entry)
    local zombie = entry.zombie
    if M.call(zombie, "isDead") == true then
        M.metrics.engineDead = M.metrics.engineDead + 1
        return "dead"
    end
    local health = M.health(zombie)
    if health == nil or entry.before == nil then return "unknown" end
    if health < entry.before - 0.0005 then
        M.metrics.engineDamaged = M.metrics.engineDamaged + 1
        return M.topUp(entry, entry.before - health)
    end
    if entry.boost ~= true then return "miss" end
    if M.call(zombie, "isInvulnerable") == true then return "invulnerable" end
    if M.client() then return M.claim(entry) end
    M.metrics.fallbacks = M.metrics.fallbacks + 1
    local damage = M.damage(entry.weapon)
    local applied = M.apply(zombie, entry.attacker, entry.weapon, damage)
    if applied then
        M.metrics.applied = M.metrics.applied + 1
        if M.call(zombie, "isDead") == true then M.metrics.kills = M.metrics.kills + 1 end
    end
    if M.lines < M.maxLines then
        M.lines = M.lines + 1
        M.out("[ALIFE-ZHP5] fallback id=" .. M.idOf(zombie) .. " chance=" .. tostring(M.floor()) .. " applied=" .. tostring(applied)
            .. " dmg=" .. string.format("%.2f", damage))
    end
    return "fallback"
end

-- On a multiplayer client the server owns zombie health: a rescue is claimed and the server pays it only for a
-- zero-damage hit of this player that it saw itself (ALifeHitFloorServer).
function M.send(player, args)
    if type(M.adapters.send) == "function" then return M.adapters.send(player, args) == true end
    if type(sendClientCommand) ~= "function" then return false end
    return pcall(sendClientCommand, player, "ProjectALifeHitFloor", "claim", args) == true
end

function M.claim(entry)
    local id = tonumber(M.call(entry.zombie, "getOnlineID"))
    local weapon = M.call(entry.weapon, "getFullType")
    local sent = false
    if id ~= nil and id >= 0 and type(weapon) == "string" and #weapon <= 128 then
        sent = M.send(entry.attacker, { id = id, weapon = weapon })
    end
    if sent then M.metrics.claims = M.metrics.claims + 1 else M.metrics.claimFailed = M.metrics.claimFailed + 1 end
    if M.lines < M.maxLines then
        M.lines = M.lines + 1
        M.out("[ALIFE-ZHP5] claim id=" .. tostring(id) .. " sent=" .. tostring(sent))
    end
    if sent then return "claim" end
    return "claim_failed"
end

function M.tick()
    M.ticks = M.ticks + 1
    if #M.queue > 0 then
        local queue = M.queue
        M.queue = {}
        for index = 1, #queue do M.resolve(queue[index]) end
    end
    if M.shot ~= nil and M.shot.born < M.ticks then
        M.restore()
        M.shot = nil
    end
end

function M.swingEvent(player, weapon)
    M.metrics.swings = M.metrics.swings + 1
    return M.onSwing(player, weapon)
end

function M.hitEvent(zombie, attacker, bodyPart, weapon)
    return M.onHit(zombie, attacker, bodyPart, weapon)
end

-- ProjectALife.Handlers calls its handlers with one argument; OnWeaponSwingHitPoint carries two and OnHitZombie four,
-- so with js5hit_floor_events both go straight to the engine events.
function M.register()
    local handlers = ProjectALife.Handlers
    if type(Events) ~= "table" or handlers == nil or type(handlers.add) ~= "function" then return false end
    handlers.add("OnTick", "ALifeHitFloorTick", M.tick)
    local lab = ProjectALife.Experiments
    if lab == nil or lab.enabled("js5hit_floor_events") ~= true then
        handlers.add("OnWeaponSwingHitPoint", "ALifeHitFloorSwing", M.onSwing)
        handlers.add("OnHitZombie", "ALifeHitFloorHit", M.onHit)
        return true
    end
    local swing, hit = Events.OnWeaponSwingHitPoint, Events.OnHitZombie
    if M.bound.swing ~= true and swing ~= nil and type(swing.Add) == "function" then
        swing.Add(M.swingEvent)
        M.bound.swing = true
    end
    if M.bound.hit ~= true and hit ~= nil and type(hit.Add) == "function" then
        hit.Add(M.hitEvent)
        M.bound.hit = true
    end
    return true
end

M.register()

return M
