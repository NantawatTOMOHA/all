require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeOptions"

ProjectALife = ProjectALife or {}

if ProjectALife.HitFloorServer ~= nil then return ProjectALife.HitFloorServer end

local S = { module = "ProjectALifeHitFloor", adapters = {}, entries = {}, credits = {}, pending = {}, rates = {}, bound = {},
    creditMs = 1500, claimMs = 1000, maxPerSecond = 30, maxPending = 64, maxCredits = 256, rangeSlack = 2,
    lines = 0, maxLines = 400,
    metrics = { hits = 0, credits = 0, claims = 0, rescued = 0, toppedUp = 0, kills = 0, refused = 0, expired = 0, refusedBy = {} } }
ProjectALife.HitFloorServer = S

function S.server()
    if type(S.adapters.server) == "function" then return S.adapters.server() == true end
    return type(isServer) == "function" and isServer() == true
end

function S.active()
    if not S.server() then return false end
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("mp_hit_floor") == true
end

function S.now()
    if type(S.adapters.now) == "function" then return S.adapters.now() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return os.time() * 1000
end

function S.out(text)
    if type(S.adapters.out) == "function" then return S.adapters.out(text) end
    print(text)
end

function S.log(text)
    if S.lines >= S.maxLines then return end
    S.lines = S.lines + 1
    S.out("[ALIFE-MPHIT] " .. text)
end

function S.call(object, method, ...)
    if object == nil or type(object[method]) ~= "function" then return nil end
    local ok, value = pcall(object[method], object, ...)
    if not ok then return nil end
    return value
end

function S.floor()
    local options = ProjectALife.Options
    if options == nil or type(options.zombieHitFloor) ~= "function" then return 0 end
    return tonumber(options.zombieHitFloor()) or 0
end

function S.minimum()
    local options = ProjectALife.Options
    if options == nil or type(options.zombieMinBulletDamage) ~= "function" then return 0 end
    return tonumber(options.zombieMinBulletDamage()) or 0
end

function S.roll(percent)
    if type(S.adapters.roll) == "function" then return S.adapters.roll(percent) end
    if percent >= 100 then return true end
    if type(ZombRand) ~= "function" then return false end
    return ZombRand(100) < percent
end

function S.randFloat(low, high)
    if type(S.adapters.randFloat) == "function" then return S.adapters.randFloat(low, high) end
    if high <= low or type(ZombRandFloat) ~= "function" then return low end
    return ZombRandFloat(low, high)
end

function S.is(object, name)
    return object ~= nil and type(instanceof) == "function" and instanceof(object, name) == true
end

-- Players are never a target here: a PvP hit stays fully vanilla and server rolled.
function S.isZombie(object)
    return S.is(object, "IsoZombie") and not S.is(object, "IsoPlayer")
end

function S.isGun(weapon)
    return weapon ~= nil and S.call(weapon, "isRanged") == true
end

function S.health(zombie)
    return tonumber(S.call(zombie, "getHealth"))
end

function S.onlineId(object)
    local id = tonumber(S.call(object, "getOnlineID"))
    if id == nil or id < 0 then return nil end
    return id
end

-- NPC shells take player hits through the shellHit command and their own health; the floor only lets the hit through.
function S.shell(zombie)
    local fence = ProjectALife.AIFence
    if fence ~= nil and type(fence.owned) == "table" and fence.owned[zombie] == true then return true end
    local uid = S.call(zombie, "GetVariable", "ALifeUID")
    if type(uid) == "string" and uid ~= "" then return true end
    local data = S.call(zombie, "getModData")
    if type(data) ~= "table" then return false end
    for key in pairs(data) do
        if type(key) == "string" and string.sub(key, 1, 12) == "ProjectALife" then return true end
    end
    return false
end

function S.refuse(reason, id)
    S.metrics.refused = S.metrics.refused + 1
    S.metrics.refusedBy[reason] = (S.metrics.refusedBy[reason] or 0) + 1
    S.log("refused reason=" .. reason .. " id=" .. tostring(id))
    return false, reason
end

function S.damage(weapon)
    local low = tonumber(S.call(weapon, "getMinDamage")) or 0
    local high = tonumber(S.call(weapon, "getMaxDamage")) or low
    if high < low then high = low end
    local damage = S.randFloat(low, high)
    local chance = tonumber(S.call(weapon, "getCriticalChance")) or 0
    local multiplier = tonumber(S.call(weapon, "getCriticalDamageMultiplier")) or 1
    if chance > 0 and multiplier > 1 and S.roll(chance) then damage = damage * multiplier end
    return damage
end

-- Server side hitConsequences: damage, kill count and die() on death, which the engine sends to every client.
function S.apply(zombie, attacker, weapon, damage)
    if type(zombie.hitConsequences) == "function" then
        local ok = pcall(zombie.hitConsequences, zombie, weapon, attacker, false, damage, true)
        if ok then return true end
    end
    local health = S.health(zombie)
    if health == nil or type(zombie.setHealth) ~= "function" then return false end
    zombie:setHealth(math.max(0, health - damage))
    if health - damage <= 0 and type(zombie.Kill) == "function" then pcall(zombie.Kill, zombie, attacker) end
    return true
end

-- OnHitZombie runs inside the server's own IsoZombie.Hit for every player hit packet, before its damage.
function S.onHit(zombie, attacker, bodyPart, weapon)
    if not S.active() or not S.isZombie(zombie) or not S.is(attacker, "IsoPlayer") or not S.isGun(weapon) then return false end
    if S.call(zombie, "isDead") == true or S.shell(zombie) then return false end
    local before = S.health(zombie)
    if before == nil then return false end
    S.metrics.hits = S.metrics.hits + 1
    for index = 1, #S.entries do
        local entry = S.entries[index]
        if entry.zombie == zombie and entry.player == attacker then
            entry.befores[#entry.befores + 1] = before
            return true
        end
    end
    S.entries[#S.entries + 1] = { zombie = zombie, player = attacker, weapon = weapon, befores = { before } }
    return true
end

-- Each hit is measured against the health before the next one (or after the tick): a zero-damage hit becomes a credit
-- the shooter may claim once, a real hit under the minimum damage is topped up here.
function S.resolve(entry, now)
    local zombie = entry.zombie
    if S.call(zombie, "isDead") == true then return "dead" end
    local health = S.health(zombie)
    if health == nil then return "unknown" end
    local zero, realHits, realDelta = 0, 0, 0
    local count = #entry.befores
    for index = 1, count do
        local after = health
        if index < count then after = entry.befores[index + 1] end
        local delta = entry.befores[index] - after
        if delta >= 0.0005 then
            realHits = realHits + 1
            realDelta = realDelta + delta
        else
            zero = zero + 1
        end
    end
    local minimum = S.minimum()
    if realHits > 0 and minimum > 0 and realDelta < minimum * realHits and S.call(zombie, "isInvulnerable") ~= true then
        local extra = minimum * realHits - realDelta
        if S.apply(zombie, entry.player, entry.weapon, extra) then
            S.metrics.toppedUp = S.metrics.toppedUp + 1
            if S.call(zombie, "isDead") == true then S.metrics.kills = S.metrics.kills + 1 end
        end
        S.log("topup id=" .. tostring(S.onlineId(zombie)) .. " delta=" .. string.format("%.3f", realDelta)
            .. " extra=" .. string.format("%.3f", extra))
    end
    if zero > 0 and S.floor() > 0 and #S.credits < S.maxCredits and S.call(zombie, "isDead") ~= true then
        S.credits[#S.credits + 1] = { zombie = zombie, player = entry.player, weapon = entry.weapon,
            fullType = S.call(entry.weapon, "getFullType"), id = S.onlineId(zombie), count = zero, atMs = now }
        S.metrics.credits = S.metrics.credits + zero
        return "credit"
    end
    return "engine"
end

function S.rate(player, now)
    local key = S.onlineId(player) or -1
    local slot = S.rates[key]
    if slot == nil or now - slot.start >= 1000 then
        slot = { start = now, count = 0 }
        S.rates[key] = slot
    end
    slot.count = slot.count + 1
    return slot.count <= S.maxPerSecond
end

function S.inReach(player, zombie, weapon)
    local px, py, pz = tonumber(S.call(player, "getX")), tonumber(S.call(player, "getY")), tonumber(S.call(player, "getZ"))
    local zx, zy, zz = tonumber(S.call(zombie, "getX")), tonumber(S.call(zombie, "getY")), tonumber(S.call(zombie, "getZ"))
    if px == nil or py == nil or zx == nil or zy == nil then return false end
    local reach = tonumber(S.call(weapon, "getMaxRange", player)) or tonumber(S.call(weapon, "getMaxRange")) or 0
    reach = math.min(100, math.max(1, reach)) + S.rangeSlack
    if math.abs((pz or 0) - (zz or 0)) > 3 then return false end
    return (px - zx) * (px - zx) + (py - zy) * (py - zy) <= reach * reach
end

-- A claim pays one rescue for one zero-damage hit of the same player, zombie and weapon that this server saw itself.
function S.settle(claim)
    for index = 1, #S.credits do
        local credit = S.credits[index]
        if credit.count > 0 and credit.player == claim.player and credit.id == claim.id then
            if credit.fullType ~= claim.weapon then return "refused", "weapon" end
            local zombie = credit.zombie
            if not S.isZombie(zombie) or S.shell(zombie) then return "refused", "target" end
            if S.call(zombie, "isDead") == true then return "refused", "dead" end
            if S.call(zombie, "isInvulnerable") == true then return "refused", "invulnerable" end
            if S.call(claim.player, "isDead") == true then return "refused", "shooter_dead" end
            if S.call(S.call(claim.player, "getPrimaryHandItem"), "getFullType") ~= credit.fullType then return "refused", "not_held" end
            if not S.inReach(claim.player, zombie, credit.weapon) then return "refused", "out_of_range" end
            credit.count = credit.count - 1
            local damage = S.damage(credit.weapon)
            local applied = S.apply(zombie, claim.player, credit.weapon, damage)
            if applied then
                S.metrics.rescued = S.metrics.rescued + 1
                if S.call(zombie, "isDead") == true then S.metrics.kills = S.metrics.kills + 1 end
            end
            S.log("rescue id=" .. tostring(claim.id) .. " chance=" .. tostring(S.floor()) .. " applied=" .. tostring(applied)
                .. " dmg=" .. string.format("%.2f", damage))
            return "rescued"
        end
    end
    return "wait"
end

function S.match(now)
    if #S.pending == 0 then return end
    local keep = {}
    for index = 1, #S.pending do
        local claim = S.pending[index]
        local state, reason = S.settle(claim)
        if state == "refused" then
            S.refuse(reason, claim.id)
        elseif state == "wait" then
            if now - claim.atMs > S.claimMs then S.refuse("no_server_hit", claim.id) else keep[#keep + 1] = claim end
        end
    end
    S.pending = keep
end

function S.onClientCommand(module, command, player, args)
    if module ~= S.module then return false end
    if not S.active() then return S.refuse("off", nil) end
    if command ~= "claim" then return S.refuse("bad_command", nil) end
    if not S.is(player, "IsoPlayer") or type(args) ~= "table" then return S.refuse("bad_message", nil) end
    local id = tonumber(args.id)
    if id == nil or id ~= id or id < 0 or id > 65535 or id ~= math.floor(id)
            or type(args.weapon) ~= "string" or #args.weapon > 128 then
        return S.refuse("bad_message", args.id)
    end
    if S.floor() <= 0 then return S.refuse("floor_off", id) end
    local now = S.now()
    if not S.rate(player, now) then return S.refuse("rate", id) end
    if #S.pending >= S.maxPending then return S.refuse("queue_full", id) end
    S.metrics.claims = S.metrics.claims + 1
    S.pending[#S.pending + 1] = { player = player, id = id, weapon = args.weapon, atMs = now }
    S.match(now)
    return true
end

function S.tick()
    if not S.active() then
        if #S.entries > 0 or #S.credits > 0 or #S.pending > 0 then S.entries, S.credits, S.pending = {}, {}, {} end
        return
    end
    local now = S.now()
    if #S.entries > 0 then
        local entries = S.entries
        S.entries = {}
        for index = 1, #entries do S.resolve(entries[index], now) end
    end
    S.match(now)
    if #S.credits > 0 then
        local keep = {}
        for index = 1, #S.credits do
            local credit = S.credits[index]
            if credit.count > 0 and now - credit.atMs <= S.creditMs then
                keep[#keep + 1] = credit
            elseif credit.count > 0 then
                S.metrics.expired = S.metrics.expired + credit.count
            end
        end
        S.credits = keep
    end
end

function S.hitEvent(zombie, attacker, bodyPart, weapon)
    return S.onHit(zombie, attacker, bodyPart, weapon)
end

function S.commandEvent(module, command, player, args)
    if module ~= S.module then return end
    S.onClientCommand(module, command, player, args)
end

function S.wrap(key, fn)
    local safe = ProjectALife.SafeCall
    if safe ~= nil and type(safe.wrap) == "function" then return safe.wrap(key, fn) end
    return fn
end

-- Only a server process binds: single player keeps the client-side floor alone.
function S.register()
    if not S.server() or type(Events) ~= "table" then return false end
    local handlers = ProjectALife.Handlers
    if S.bound.tick ~= true and handlers ~= nil and type(handlers.add) == "function" then
        handlers.add("OnTick", "ALifeHitFloorServerTick", S.tick)
        S.bound.tick = true
    end
    local hit, command = Events.OnHitZombie, Events.OnClientCommand
    if S.bound.hit ~= true and hit ~= nil and type(hit.Add) == "function" then
        hit.Add(S.wrap("OnHitZombie:HitFloorServer.hitEvent", S.hitEvent))
        S.bound.hit = true
    end
    if S.bound.command ~= true and command ~= nil and type(command.Add) == "function" then
        command.Add(S.wrap("OnClientCommand:HitFloorServer.commandEvent", S.commandEvent))
        S.bound.command = true
    end
    return true
end

S.register()

return S
