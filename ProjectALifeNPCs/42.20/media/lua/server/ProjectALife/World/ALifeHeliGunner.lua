require "ProjectALife/World/ALifeHeliOrbit"
require "ProjectALife/World/ALifeHeliBody"
require "ProjectALife/World/ALifeHeliModels"
require "ProjectALife/World/ALifeHeliSpot"

ProjectALife = ProjectALife or {}

local Orbit = ProjectALife.HeliOrbit

local Gunner = {
    adapters = {},
    settings = {
        settleMs = 2500,
        gapMinMs = 2200,
        gapMaxMs = 4200,
        burstRounds = 5,
        roundMs = 140,
        spreadPlayer = 3,
        spreadZombie = 1.6,
        sprayRadius = 9,
        sprayShare = 30,
        zombieHitPercent = 35,
        scopeMs = 3000,
        scanMs = 1500,
        scanCap = 600,
        maxHeightM = 70,
        falloff = 0.85,
        whizzPercent = 30,
        soundEvery = 3,
        logBursts = 3,
        logEvery = 10,
        fallbackWeapon = "Base.AssaultRifle",
        skyRoofCheck = 4,
        skyWindowTiles = 6,
        skyChestM = 1.2,
        skyOpeningM = 1.0,
    },
    metrics = { bursts = 0, rounds = 0, playerRounds = 0, playerHits = 0, zombieRounds = 0, zombieHits = 0, held = 0, noGunner = 0 },
}
ProjectALife.HeliGunner = Gunner

function Gunner.reset()
    Gunner.adapters = {}
    Gunner.fallback = nil
    Gunner.metrics = { bursts = 0, rounds = 0, playerRounds = 0, playerHits = 0, zombieRounds = 0, zombieHits = 0, held = 0, noGunner = 0 }
end

function Gunner.log(line)
    if type(Gunner.adapters.log) == "function" then return Gunner.adapters.log(line) end
    print("[ALIFE-HELI] " .. tostring(line))
end

function Gunner.flag(name, fallback)
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) ~= "table" then return fallback end
    local value = vars[name]
    if value == nil then return fallback end
    return value == true
end

function Gunner.enabled()
    return Gunner.flag("Helicopter2_Gunner", true)
end

function Gunner.hitPercent()
    return Orbit.sandboxNumber("Helicopter2_GunnerHitPercent", 8, 1, 50)
end

function Gunner.damageScale()
    local scale = Orbit.sandboxNumber("Helicopter2_GunnerDamagePercent", 25, 5, 100) / 100
    if Gunner.combat() ~= nil then scale = Gunner.combat().damageScale(scale) end
    return scale
end

function Gunner.range()
    return Orbit.sandboxNumber("Helicopter2_GunnerRangeTiles", 40, 10, 80)
end

function Gunner.roll(flight, tag)
    if type(Gunner.adapters.roll) == "function" then return Gunner.adapters.roll(flight, tag) end
    if type(ZombRand) == "function" then return ZombRand(10000) / 10000 end
    flight.gunN = (flight.gunN or 0) + 1
    return Orbit.seedOf(tostring(flight.id) .. ":gun:" .. tostring(tag) .. ":" .. flight.gunN)
end

function Gunner.alive(member)
    if type(Gunner.adapters.alive) == "function" then return Gunner.adapters.alive(member) == true end
    local npc = member ~= nil and member.npc or nil
    if npc == nil or type(npc.isDead) ~= "function" then return false end
    return npc:isDead() ~= true
end

function Gunner.record(uid)
    if uid == nil then return nil end
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.read) ~= "function" then return nil end
    local ok, record = pcall(registry.read, uid)
    if ok then return record end
    return nil
end

function Gunner.crew(flight)
    local out = {}
    for _, member in ipairs(flight.held or {}) do
        if member.npc ~= nil and Gunner.alive(member) then out[#out + 1] = member end
    end
    return out
end

function Gunner.member(flight, side)
    local profile = ProjectALife.HeliModels.get(flight.profileId)
    local seats = profile ~= nil and profile.gunner ~= nil and profile.gunner.seats or nil
    if seats == nil and Gunner.combat() ~= nil then seats = Gunner.combat().seats(flight) end
    if seats == nil then return nil, nil end
    local other = side == "left" and "right" or "left"
    local crew = Gunner.crew(flight)
    for _, wanted in ipairs({ side, other }) do
        for _, member in ipairs(crew) do
            if tonumber(member.seat) == seats[wanted] then return member, wanted end
        end
    end
    return nil, nil
end

function Gunner.sideOf(flight, x, y)
    local heading = tonumber(flight.heading) or 0
    local dx, dy = x - flight.x, y - flight.y
    local cross = dx * -math.sin(heading) + dy * math.cos(heading)
    if cross >= 0 then return "right" end
    return "left"
end

function Gunner.hostile(flight, player, now)
    local cache = flight.gunScope
    if cache ~= nil and now - cache.at < Gunner.settings.scopeMs then return cache.hostile end
    local arrival = ProjectALife.HeliArrival
    if arrival ~= nil and type(arrival.ambient) == "table" and arrival.ambient[flight.id] == true then
        flight.gunScope = { at = now, hostile = false, why = "ambient" }
        return false
    end
    local hostile, why = false, "no_relations"
    if type(Gunner.adapters.hostile) == "function" then
        hostile, why = Gunner.adapters.hostile(flight, player)
    elseif Gunner.combat() ~= nil then
        hostile, why = Gunner.combat().hostile(flight, player, now)
    else
        local relations, warning = ProjectALife.Relations, ProjectALife.ModuleWarning
        if relations ~= nil and type(relations.hostileToPlayer) == "function" then
            local leader
            for _, member in ipairs(flight.held or {}) do
                local record = Gunner.record(member.uid)
                if record ~= nil then
                    leader = leader or record
                    local ok, answer = pcall(relations.hostileToPlayer, record, player)
                    if ok and answer == true then hostile = true end
                end
            end
            why = hostile and "hostile" or "not_hostile"
            if hostile and warning ~= nil and type(warning.kosFor) == "function" and leader ~= nil then
                local ok, kos, _, raid = pcall(warning.kosFor, leader, player)
                if ok and kos ~= true and raid ~= true then
                    hostile, why = false, "warns_first"
                end
            end
        end
    end
    hostile = hostile == true
    if cache == nil or cache.hostile ~= hostile or cache.why ~= why then
        Gunner.log("door gunner " .. (hostile and "fires" or "holds fire") .. ": flight=" .. tostring(flight.id) .. " reason=" .. tostring(why))
    end
    flight.gunScope = { at = now, hostile = hostile, why = why }
    return hostile
end

function Gunner.player(flight)
    if type(Gunner.adapters.player) == "function" then return Gunner.adapters.player(flight) end
    local director = ProjectALife.HeliOrbitDirector
    if director == nil or type(director.playerOf) ~= "function" then return nil end
    return director.playerOf(flight)
end

function Gunner.marked(body)
    if type(body.hasModData) == "function" and body:hasModData() ~= true then return false end
    if type(body.getModData) ~= "function" then return false end
    local data = body:getModData()
    return type(data) == "table" and (data.ProjectALifeOwned == true or data.ProjectALifeActor == true
        or type(data.ProjectALifeUID) == "string")
end

function Gunner.zombies()
    if type(Gunner.adapters.zombies) == "function" then return Gunner.adapters.zombies() end
    if type(getCell) ~= "function" then return nil end
    local cell = getCell()
    if cell == nil or type(cell.getZombieList) ~= "function" then return nil end
    return cell:getZombieList()
end

function Gunner.zombieNear(flight, state, px, py, range, now)
    local s = Gunner.settings
    if state.scanAt == nil or now - state.scanAt >= s.scanMs then
        state.scanAt = now
        local found = {}
        local list = Gunner.zombies()
        if list ~= nil then
            local top = math.min(list:size(), s.scanCap)
            for index = 0, top - 1 do
                local body = list:get(index)
                if body ~= nil and type(body.isDead) == "function" and body:isDead() ~= true and not Gunner.marked(body) then
                    local bx, by = tonumber(body:getX()), tonumber(body:getY())
                    if bx ~= nil and by ~= nil and Orbit.dist(bx, by, px, py) <= s.sprayRadius
                            and Orbit.dist(bx, by, flight.x, flight.y) <= range then
                        found[#found + 1] = body
                    end
                end
            end
        end
        state.near = found
    end
    local near = state.near or {}
    if #near == 0 then return nil end
    local pick = math.floor(Gunner.roll(flight, "zombie") * #near) + 1
    if pick > #near then pick = #near end
    return near[pick]
end

function Gunner.weapon(member)
    local npc = member.npc
    local held
    if type(npc.getPrimaryHandItem) == "function" then held = npc:getPrimaryHandItem() end
    if held ~= nil and type(held.isRanged) == "function" and held:isRanged() == true then return held end
    if Gunner.fallback == nil and type(instanceItem) == "function" then
        Gunner.fallback = instanceItem(Gunner.settings.fallbackWeapon)
    end
    return Gunner.fallback
end

function Gunner.show(member, weapon, x, y, withSound)
    if type(Gunner.adapters.show) == "function" then return Gunner.adapters.show(member, weapon, x, y, withSound) end
    local combat = ProjectALife.Combat
    if combat == nil or type(combat.presentShot) ~= "function" or weapon == nil then return false end
    local aim = { x = x, y = y }
    function aim.getX() return aim.x end
    function aim.getY() return aim.y end
    function aim.getZ() return 0 end
    return pcall(combat.presentShot, member.npc, weapon, aim, withSound)
end

function Gunner.gun(flight, side)
    if type(Gunner.adapters.gun) == "function" then return Gunner.adapters.gun(flight, side) end
    local body = ProjectALife.HeliBody
    local car = body.vehicle(flight.vehicleId)
    if car == nil then return false end
    return body.gun(car, side, "fire")
end

function Gunner.hurt(flight, member, weapon, player, distance, now)
    if type(Gunner.adapters.hurt) == "function" then return Gunner.adapters.hurt(flight, member, weapon, player, distance, now) end
    local wounds, combat = ProjectALife.Wounds, ProjectALife.Combat
    if wounds == nil or type(wounds.damagePlayer) ~= "function" or weapon == nil then return false end
    if type(player.getBodyDamage) ~= "function" then return false end
    local bodyDamage = player:getBodyDamage()
    if bodyDamage == nil then return false end
    local healths
    if type(wounds.partHealths) == "function" then
        local read, value = pcall(wounds.partHealths, bodyDamage)
        if read then healths = value end
    end
    local part = -1
    if combat ~= nil and type(combat.hitPartIndex) == "function" then part = combat.hitPartIndex(distance) end
    local ok, applied = pcall(wounds.damagePlayer, bodyDamage, weapon, part)
    if not ok or applied ~= true then return false end
    local scale = Gunner.damageScale()
    if healths ~= nil and scale < 1 and type(wounds.scaleDamage) == "function" then pcall(wounds.scaleDamage, bodyDamage, healths, scale) end
    if type(isServer) == "function" and isServer() and type(sendDamage) == "function" then pcall(sendDamage, player) end
    local relations = ProjectALife.Relations
    if relations ~= nil and type(relations.noteAggression) == "function" then pcall(relations.noteAggression, member.npc, player, now) end
    return true
end

function Gunner.hitZombie(member, weapon, body)
    if type(Gunner.adapters.hitZombie) == "function" then return Gunner.adapters.hitZombie(member, weapon, body) end
    local module = ProjectALife.ModuleGunner
    if module == nil or type(module.hitZombie) ~= "function" or weapon == nil then return false end
    local ok, result = pcall(module.hitZombie, member.npc, weapon, body)
    return ok and result ~= false
end

function Gunner.whizz(player, shooter, aim)
    if type(Gunner.adapters.whizz) == "function" then return Gunner.adapters.whizz(player, shooter, aim) end
    local module = ProjectALife.ModuleGunner
    if module == nil or type(module.whizz) ~= "function" then return false end
    return pcall(module.whizz, player, shooter, aim)
end

function Gunner.chance(distance, boost)
    local s = Gunner.settings
    local reach = Gunner.range()
    local share = 1 - s.falloff * math.min(1, math.max(0, distance) / reach)
    local value = Gunner.hitPercent() / 100 * share * (tonumber(boost) or 1)
    if value > 1 then value = 1 end
    return value
end

function Gunner.active(flight)
    if flight.gunner ~= true or flight.hold == true then return false end
    local phase = flight.phase
    return phase ~= "crashing" and phase ~= "crashed" and phase ~= "done" and flight.damage ~= 3
end

function Gunner.noteBurst(flight, side, kind, distance)
    Gunner.metrics.bursts = Gunner.metrics.bursts + 1
    flight.gunBursts = (flight.gunBursts or 0) + 1
    local s = Gunner.settings
    if flight.gunBursts <= s.logBursts or flight.gunBursts % s.logEvery == 0 then
        Gunner.log(string.format("door gunner burst %d: flight=%s side=%s target=%s dist=%.0f height=%.0f", flight.gunBursts,
            tostring(flight.id), tostring(side), tostring(kind), distance, tonumber(flight.heightM) or 0))
    end
end

function Gunner.begin(flight, state, now)
    local s = Gunner.settings
    local combat = Gunner.combat()
    local gapMin, gapMax = s.gapMinMs, s.gapMaxMs
    if combat ~= nil then gapMin, gapMax = combat.gap(flight, gapMin, gapMax) end
    state.nextBurstAt = now + gapMin + (gapMax - gapMin) * Gunner.roll(flight, "gap")
    if combat ~= nil and not combat.ready(flight, now) then return 0 end
    local seen = flight.targetSeen
    if seen == nil or seen.dead == true then return 0 end
    if (tonumber(flight.heightM) or 0) > s.maxHeightM then return 0 end
    local range = Gunner.range()
    local rangeBoost = ProjectALife.HeliSpot ~= nil and ProjectALife.HeliSpot.gunBoost(flight) or 1
    if rangeBoost > 1 then
        range = range * rangeBoost
        ProjectALife.HeliSpot.metrics.rangeBoosts = ProjectALife.HeliSpot.metrics.rangeBoosts + 1
    end
    local distance = Orbit.dist(flight.x, flight.y, seen.x, seen.y)
    if distance > range then return 0 end
    local player = Gunner.player(flight)
    if player == nil then return 0 end
    if not Gunner.hostile(flight, player, now) then
        Gunner.metrics.held = Gunner.metrics.held + 1
        return 0
    end
    local kind, body = "player", player
    if Gunner.flag("Helicopter2_GunnerZombies", true) and Gunner.roll(flight, "share") * 100 < s.sprayShare then
        local zombie = Gunner.zombieNear(flight, state, seen.x, seen.y, range, now)
        if zombie ~= nil then kind, body = "zombie", zombie end
    end
    local tx, ty = seen.x, seen.y
    if kind == "zombie" then tx, ty = tonumber(body:getX()), tonumber(body:getY()) end
    local member, side = Gunner.member(flight, Gunner.sideOf(flight, tx, ty))
    if member == nil then
        Gunner.metrics.noGunner = Gunner.metrics.noGunner + 1
        return 0
    end
    state.left = combat ~= nil and combat.rounds(flight, s.burstRounds) or s.burstRounds
    state.nextRoundAt = now
    state.kind, state.body, state.member, state.side, state.player = kind, body, member, side, player
    state.fired, state.hits = 0, 0
    Gunner.noteBurst(flight, side, kind, Orbit.dist(flight.x, flight.y, tx, ty))
    local wire = ProjectALife.AudioWireServer
    if wire ~= nil then wire.heliBurst(flight) end
    if combat ~= nil then combat.burst(flight, state, now) end
    return 0
end

function Gunner.roofed(cell, x, y, z, square)
    if type(square.isOutside) ~= "function" or square:isOutside() ~= true then return true end
    for above = z + 1, z + Gunner.settings.skyRoofCheck do
        local upper = cell:getGridSquare(x, y, above)
        if upper ~= nil and type(upper.getFloor) == "function" and upper:getFloor() ~= nil then return true end
    end
    return false
end

function Gunner.skyLine(flight, body)
    local ex = ProjectALife.Experiments
    if ex ~= nil and type(ex.enabled) == "function" and not ex.enabled("npc_shot_los") then return true end
    if body == nil or type(body.getX) ~= "function" or type(getCell) ~= "function" then return false end
    local cell = getCell()
    local bx, by, bz = tonumber(body:getX()), tonumber(body:getY()), 0
    if type(body.getZ) == "function" then bz = tonumber(body:getZ()) or 0 end
    local fx, fy = tonumber(flight.x), tonumber(flight.y)
    if cell == nil or bx == nil or by == nil or fx == nil or fy == nil then return false end
    local x, y, z = math.floor(bx), math.floor(by), math.floor(bz)
    local square = cell:getGridSquare(x, y, z)
    if square == nil then return false end
    if not Gunner.roofed(cell, x, y, z, square) then return true end
    local s = Gunner.settings
    local dx, dy = fx - bx, fy - by
    local horizontal = math.sqrt(dx * dx + dy * dy)
    local lineOfFire = ProjectALife.LineOfFire
    if horizontal < 0.5 or lineOfFire == nil or type(lineOfFire.engineRayOpaque) ~= "function" then return false end
    local rise = math.max(0, (tonumber(flight.heightM) or 0) - s.skyChestM) / horizontal
    local cx, cy, current = x, y, square
    for step = 1, s.skyWindowTiles * 4 do
        local d = step * 0.25
        local nx, ny = math.floor(bx + dx / horizontal * d), math.floor(by + dy / horizontal * d)
        if nx ~= cx or ny ~= cy then
            if nx ~= cx and ny ~= cy then
                local side = cell:getGridSquare(nx, cy, z)
                if side == nil or lineOfFire.engineRayOpaque(current, side) ~= false then return false end
                current, cx = side, nx
                if not Gunner.roofed(cell, cx, cy, z, current) then return d * rise <= s.skyOpeningM end
            end
            local nextSquare = cell:getGridSquare(nx, ny, z)
            if nextSquare == nil or lineOfFire.engineRayOpaque(current, nextSquare) ~= false then return false end
            current, cx, cy = nextSquare, nx, ny
            if not Gunner.roofed(cell, cx, cy, z, current) then return d * rise <= s.skyOpeningM end
        end
    end
    return false
end

function Gunner.fire(flight, state, now)
    local s = Gunner.settings
    local combat = Gunner.combat()
    state.left = state.left - 1
    state.nextRoundAt = now + (combat ~= nil and combat.roundMs(flight, s.roundMs) or s.roundMs)
    state.fired = state.fired + 1
    if combat ~= nil and combat.addHeat(flight, now) then state.left = 0 end
    local member, body, kind = state.member, state.body, state.kind
    if not Gunner.alive(member) then
        state.left = 0
        return 0
    end
    if kind == "zombie" and type(body.isDead) == "function" and body:isDead() == true then
        state.left = 0
        return 0
    end
    local tx, ty = tonumber(body:getX()), tonumber(body:getY())
    if tx == nil or ty == nil then
        state.left = 0
        return 0
    end
    local spread = kind == "zombie" and s.spreadZombie or s.spreadPlayer
    local ax = tx + (Gunner.roll(flight, "ax") * 2 - 1) * spread
    local ay = ty + (Gunner.roll(flight, "ay") * 2 - 1) * spread
    local weapon = Gunner.weapon(member)
    local fx = combat ~= nil and combat.fxOn()
    if not fx then Gunner.show(member, weapon, ax, ay, state.fired % s.soundEvery == 1) end
    Gunner.gun(flight, state.side)
    Gunner.metrics.rounds = Gunner.metrics.rounds + 1
    local distance = Orbit.dist(flight.x, flight.y, tx, ty)
    if not Gunner.skyLine(flight, body) then
        Gunner.metrics.losHeld = (Gunner.metrics.losHeld or 0) + 1
        return 1
    end
    if kind == "zombie" then
        Gunner.metrics.zombieRounds = Gunner.metrics.zombieRounds + 1
        if Gunner.roll(flight, "zombieHit") * 100 < s.zombieHitPercent and Gunner.hitZombie(member, weapon, body) then
            Gunner.metrics.zombieHits = Gunner.metrics.zombieHits + 1
            state.hits = (state.hits or 0) + 1
        end
        return 1
    end
    Gunner.metrics.playerRounds = Gunner.metrics.playerRounds + 1
    local chanceBoost = 1
    if ProjectALife.HeliSpot ~= nil then _, chanceBoost = ProjectALife.HeliSpot.gunBoost(flight) end
    if chanceBoost > 1 then ProjectALife.HeliSpot.metrics.chanceBoosts = ProjectALife.HeliSpot.metrics.chanceBoosts + 1 end
    if Gunner.roll(flight, "hit") < Gunner.chance(distance, chanceBoost) then
        if Gunner.hurt(flight, member, weapon, state.player, distance, now) then
            Gunner.metrics.playerHits = Gunner.metrics.playerHits + 1
            state.hits = (state.hits or 0) + 1
            Gunner.log("door gunner hit: flight=" .. tostring(flight.id) .. " player=" .. tostring(state.player.getUsername ~= nil and state.player:getUsername() or "?"))
        end
    elseif not fx and Gunner.roll(flight, "whizz") * 100 < s.whizzPercent then
        Gunner.whizz(state.player, { x = flight.x, y = flight.y, id = flight.id }, { x = ax, y = ay })
    end
    return 1
end

function Gunner.round(flight, state, now)
    local result = Gunner.fire(flight, state, now)
    if state.left <= 0 and (flight.gunBursts or 0) <= Gunner.settings.logBursts then
        Gunner.log(string.format("door gunner burst %d done: flight=%s target=%s rounds=%d hits=%d", flight.gunBursts or 0,
            tostring(flight.id), tostring(state.kind), state.fired, state.hits or 0))
    end
    return result
end

function Gunner.step(flight, now, dt)
    if type(flight) ~= "table" or flight.gunner ~= true or not Gunner.enabled() then return 0 end
    if not Gunner.active(flight) then
        flight.gun = nil
        return 0
    end
    local state = flight.gun
    if state == nil then
        state = { nextBurstAt = now + Gunner.settings.settleMs, left = 0 }
        flight.gun = state
    end
    if state.left > 0 then
        if now < state.nextRoundAt then return 0 end
        return Gunner.round(flight, state, now)
    end
    if now < state.nextBurstAt then return 0 end
    return Gunner.begin(flight, state, now)
end

function Gunner.combat()
    local combat = ProjectALife.HeliCombat
    if combat == nil or type(combat.on) ~= "function" or not combat.on() then return nil end
    return combat
end

return Gunner
