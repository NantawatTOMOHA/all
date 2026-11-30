require "ProjectALife/Audio/ALifeSoundVolume"
require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeMpGate"
require "ProjectALife/World/ALifeHeliOrbit"
require "ProjectALife/World/ALifeHeliBody"

ProjectALife = ProjectALife or {}

local Orbit = ProjectALife.HeliOrbit

local Damage = {
    adapters = {},
    settings = {
        perWeaponPoint = 8,
        npcDamage = 6,
        npcRange = 38,
        npcMaxHeightM = 40,
        npcGapMs = 1500,
        hitBase = 0.85,
        hitPerMetre = 0.01,
        hitFloor = 0.1,
        radiusBase = 2.5,
        radiusPerTile = 0.08,
        screenAim = true,
        screenShift = 3,
        aimedChance = 0.85,
        blastPointPerPower = 0.5,
        blastMinPoints = 60,
        dustPlumes = 4,
        rangeFloor = 80,
        logTiles = 150,
        rejectLogMs = 500,
        maxElevation = 80,
        damagedShare = 0.66,
        failingShare = 0.33,
        pilotSurvivorPercent = 20,
        fireEnergy = 800,
        fires = 3,
        shotGapMs = 120,
        lootCount = 3,
        sweepMs = 30000,
        wreckClearTiles = 120,
        wreckClearTilesPolish = 50,
        smokeGapMs = 1500,
        smokeMax = 14,
        smokeEnergy = 60,
        smokeLife = 500,
        blastPower = 30,
        blastClearTiles = 6,
        bigFireEnergy = 1500,
        soundRadius = 90,
        noiseRadius = 120,
        noiseVolume = 100,
    },
    sounds = { "ALifeHeli_Explosion", "VehicleCrash" },
    lootTable = { "Base.ScrapMetal", "Base.ElectronicsScrap", "Base.Battery", "Base.Wire", "Base.Bandage", "Base.Disinfectant",
        "Base.AluminumFragments", "Base.MetalBar", "Base.Screws", "Base.DuctTape" },
    lastShot = {},
    lastRejectMs = -1e9,
    nextSweepMs = 0,
    metrics = { shots = 0, hits = 0, npcHits = 0, downed = 0, crashed = 0, survivors = 0, dead = 0, wrecksRemoved = 0, smoke = 0, blasts = 0, provoked = 0, credited = 0 },
}
ProjectALife.HeliDamage = Damage

function Damage.reset()
    Damage.adapters = {}
    Damage.lastShot = {}
    Damage.lastRejectMs = -1e9
    Damage.nextSweepMs = 0
    Damage.metrics = { shots = 0, hits = 0, npcHits = 0, downed = 0, crashed = 0, survivors = 0, dead = 0, wrecksRemoved = 0, smoke = 0, blasts = 0, provoked = 0, credited = 0 }
end

function Damage.log(line)
    if type(Damage.adapters.log) == "function" then return Damage.adapters.log(line) end
    print("[ALIFE-HELI] " .. tostring(line))
end

function Damage.flag(name, fallback)
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) ~= "table" then return fallback end
    local value = vars[name]
    if value == nil then return fallback end
    return value == true
end

function Damage.enabled()
    return Damage.flag("Helicopter_ShootDown", true)
end

function Damage.maxHp()
    return Orbit.sandboxNumber("Helicopter_Health", 120, 20, 1000)
end

function Damage.arm(flight)
    if type(flight) ~= "table" or flight.vehicleId == nil then return false end
    flight.hpMax = Damage.maxHp()
    if ProjectALife.HeliCombat ~= nil then flight.hpMax = flight.hpMax * ProjectALife.HeliCombat.hpScale(flight) end
    flight.hp = flight.hpMax
    flight.damage = flight.damage or 0
    flight.shots = 0
    return true
end

function Damage.live(flight)
    return type(flight) == "table" and flight.hp ~= nil and flight.phase ~= "crashing" and flight.phase ~= "crashed" and flight.phase ~= "done"
end

function Damage.keyOf(player)
    if type(player) == "string" then return player end
    local ok, name = pcall(function() return player:getUsername() end)
    if ok and name ~= nil then return tostring(name) end
    return tostring(player)
end

function Damage.provoke(flight, player, now)
    if not Damage.flag("Helicopter_ShotReputation", true) then return false end
    flight.provoked = flight.provoked or {}
    local key = Damage.keyOf(player)
    flight.shooters = flight.shooters or {}
    if flight.provoked[key] then return false end
    flight.provoked[key] = true
    flight.shooters[key] = player
    local leader = Damage.recordOf(Damage.crewLeader(flight))
    if leader == nil then return false end
    local reputation, relations = ProjectALife.Reputation, ProjectALife.Relations
    if reputation ~= nil and type(reputation.onPlayerDamagedActor) == "function" then pcall(reputation.onPlayerDamagedActor, player, leader) end
    if relations ~= nil and type(relations.noteAggression) == "function" then pcall(relations.noteAggression, player, leader, now) end
    Damage.metrics.provoked = Damage.metrics.provoked + 1
    Damage.log("helicopter fired on: flight=" .. tostring(flight.id) .. " by " .. key)
    return true
end

function Damage.credit(flight, deadUids, now)
    if not Damage.flag("Helicopter_ShotReputation", true) then return 0 end
    local reputation = ProjectALife.Reputation
    if reputation == nil or type(reputation.onPlayerKilledActor) ~= "function" then return 0 end
    local credited = 0
    for key, player in pairs(flight.shooters or {}) do
        local leader = Damage.recordOf(flight.crashLeader or Damage.crewLeader(flight) or deadUids[1])
        if leader ~= nil then
            pcall(reputation.onPlayerKilledActor, player, leader, nil)
            credited = credited + 1
        end
        for _, uid in ipairs(deadUids) do
            local record = Damage.recordOf(uid)
            if record ~= nil then
                pcall(reputation.onPlayerKilledActor, player, record, nil)
                credited = credited + 1
            end
        end
    end
    Damage.metrics.credited = Damage.metrics.credited + credited
    return credited
end

function Damage.stageOf(flight)
    local share = flight.hp / flight.hpMax
    if flight.hp <= 0 then return 3 end
    if share < Damage.settings.failingShare then return 2 end
    if share < Damage.settings.damagedShare then return 1 end
    return 0
end

function Damage.hit(flight, amount, source, now, shooter, detail)
    if not Damage.enabled() or not Damage.live(flight) then return false end
    amount = tonumber(amount)
    if amount == nil or amount <= 0 then return false end
    local safe = ProjectALife.HeliSafe
    if safe ~= nil and safe.spare(flight, source, detail, now) then return false end
    if safe ~= nil then safe.noteHit(flight, source, detail, amount) end
    flight.hp = flight.hp - amount
    if shooter ~= nil then Damage.provoke(flight, shooter, now) end
    if shooter ~= nil and ProjectALife.HeliCombat ~= nil then ProjectALife.HeliCombat.provoke(flight, shooter, now) end
    Damage.metrics.hits = Damage.metrics.hits + 1
    local before = flight.damage or 0
    local stage = Damage.stageOf(flight)
    if stage > before then
        flight.damage = stage
        local who = safe ~= nil and safe.who(flight) or ""
        if stage == 1 then Damage.log("helicopter damaged: flight=" .. tostring(flight.id) .. " hp=" .. string.format("%.0f", flight.hp) .. " by " .. tostring(source) .. who) end
        if stage == 2 then Damage.log("helicopter failing: flight=" .. tostring(flight.id) .. " hp=" .. string.format("%.0f", flight.hp) .. who) end
        if stage == 3 then
            Damage.metrics.downed = Damage.metrics.downed + 1
            Damage.log("helicopter shot down: flight=" .. tostring(flight.id) .. " by " .. tostring(source) .. who)
            Orbit.crash(flight, "shot_down")
        end
    end
    return true
end

function Damage.weaponRange(weapon)
    local range = 20
    pcall(function()
        local value = type(weapon.getMaxRange) == "function" and tonumber(weapon:getMaxRange()) or nil
        if value ~= nil and value > 0 then range = value end
    end)
    return math.max(Damage.settings.rangeFloor, math.max(4, math.min(60, range)) * 1.3)
end

function Damage.weaponName(weapon)
    local name = "?"
    pcall(function() name = tostring(weapon:getFullType()) end)
    return name
end

function Damage.weaponDamage(weapon)
    local damage = 1
    pcall(function()
        local value = type(weapon.getMaxDamage) == "function" and tonumber(weapon:getMaxDamage()) or nil
        if value ~= nil and value > 0 then damage = value end
    end)
    return damage
end

function Damage.flights()
    if type(Damage.adapters.flights) == "function" then return Damage.adapters.flights() end
    local director = ProjectALife.HeliOrbitDirector
    return director ~= nil and director.flights or {}
end

function Damage.chance(height, along)
    local s = Damage.settings
    return math.max(s.hitFloor, math.min(0.95, s.hitBase - s.hitPerMetre * height - 0.002 * along))
end

function Damage.logShot(flight, weapon, range, d, why, roll, chance)
    local height = tonumber(flight.heightM) or 0
    Damage.log(string.format("player shot: flight=%s weapon=%s result=%s along=%.1f perp=%.1f tol=%.1f range=%.0f height=%.0f elev=%.0f chance=%s roll=%s hp=%s",
        tostring(flight.id), Damage.weaponName(weapon), tostring(why), d.along, d.perp, d.tol, range, height, d.elev,
        chance ~= nil and string.format("%.2f", chance) or "-", roll ~= nil and string.format("%.2f", roll) or "-",
        flight.hp ~= nil and string.format("%.0f", flight.hp) or "-"))
end

function Damage.weaponBlast(weapon)
    local range, power = 0, 0
    pcall(function()
        if type(weapon.getExplosionRange) == "function" then range = tonumber(weapon:getExplosionRange()) or 0 end
        if type(weapon.getExplosionPower) == "function" then power = tonumber(weapon:getExplosionPower()) or 0 end
    end)
    if range < 0 then range = 0 end
    if power < 0 then power = 0 end
    return range, power
end

function Damage.screenPoint(flight, height)
    local floors = height / ProjectALife.HeliBody.metresPerFloor
    return flight.x - Damage.settings.screenShift * floors, flight.y - Damage.settings.screenShift * floors
end

function Damage.shotAt(flight, sx, sy, fx, fy, range, dmg, now, player, weapon)
    local dx, dy = flight.x - sx, flight.y - sy
    local s = Damage.settings
    local along = dx * fx + dy * fy
    local height = tonumber(flight.heightM) or 0
    local blastRange, blastPower = Damage.weaponBlast(weapon)
    local plane = math.sqrt(dx * dx + dy * dy)
    local d = { along = along, perp = math.abs(dx * fy - dy * fx), tol = s.radiusBase + s.radiusPerTile * math.max(along, 0) + blastRange,
        elev = math.atan2(height, math.max(along, 0.01)) * 180 / math.pi }
    local screen = false
    if s.screenAim then
        local px, py = Damage.screenPoint(flight, height)
        local ax, ay = px - sx, py - sy
        local sAlong = ax * fx + ay * fy
        local sPerp = math.abs(ax * fy - ay * fx)
        if sAlong > 1 and sPerp <= s.radiusBase + s.radiusPerTile * sAlong + blastRange and d.perp > d.tol then
            screen = true
            d.perp, d.along = sPerp, plane
            d.elev = math.atan2(height, math.max(plane, 0.01)) * 180 / math.pi
        end
    end
    local why, roll, chance
    if d.along <= 1 then why = "behind"
    elseif d.along > range then why = "range"
    elseif d.perp > d.tol and not screen then why = "aim"
    elseif d.elev > s.maxElevation then why = "elevation" end
    if why == nil then
        flight.shots = (flight.shots or 0) + 1
        roll = Orbit.seedOf(tostring(flight.id) .. ":shot:" .. flight.shots)
        chance = math.max(Damage.chance(height, d.along), s.aimedChance)
        if blastRange > 0 then chance = 1 end
        if roll >= chance then why = "roll" end
    end
    if why == nil then why = screen and "hit_screen" or "hit" end
    if plane <= s.logTiles then Damage.logShot(flight, weapon, range, d, why, roll, chance) end
    if why ~= "hit" and why ~= "hit_screen" then return false, why end
    local points = dmg * s.perWeaponPoint
    if blastRange > 0 then points = math.max(points, blastPower * s.blastPointPerPower, s.blastMinPoints) end
    if ProjectALife.HeliCombat ~= nil then points = ProjectALife.HeliCombat.killPoints(flight, points, blastRange) end
    return Damage.hit(flight, points, "player", now, player), why
end

function Damage.watching()
    for _, flight in pairs(Damage.flights()) do
        if Damage.live(flight) then return true end
    end
    return false
end

function Damage.reject(why, weapon, now)
    if now - Damage.lastRejectMs < Damage.settings.rejectLogMs or not Damage.watching() then return 0 end
    Damage.lastRejectMs = now
    Damage.log("player shot ignored: " .. why .. " weapon=" .. Damage.weaponName(weapon))
    return 0
end

function Damage.notePlayerShot(player, weapon, now)
    if player == nil or weapon == nil or not Damage.enabled() then return 0 end
    if ProjectALife.HeliCombatServer ~= nil and ProjectALife.HeliCombatServer.thrown(player, weapon, now) > 0 then return 0 end
    if type(weapon.isRanged) ~= "function" or weapon:isRanged() ~= true then return Damage.reject("not_ranged", weapon, now) end
    if type(player.getForwardDirectionX) ~= "function" or type(player.getForwardDirectionY) ~= "function" then return Damage.reject("no_direction", weapon, now) end
    local key = type(player.getUsername) == "function" and tostring(player:getUsername()) or tostring(player)
    local last = Damage.lastShot[key]
    if last ~= nil and now >= last and now - last < Damage.settings.shotGapMs then return 0 end
    Damage.lastShot[key] = now
    local sx, sy = tonumber(player:getX()), tonumber(player:getY())
    local fx, fy = tonumber(player:getForwardDirectionX()), tonumber(player:getForwardDirectionY())
    if sx == nil or sy == nil or fx == nil or fy == nil then return Damage.reject("no_position", weapon, now) end
    local length = math.sqrt(fx * fx + fy * fy)
    if length < 0.001 then return Damage.reject("no_direction", weapon, now) end
    fx, fy = fx / length, fy / length
    Damage.metrics.shots = Damage.metrics.shots + 1
    local range, dmg, hits = Damage.weaponRange(weapon), Damage.weaponDamage(weapon), 0
    for _, flight in pairs(Damage.flights()) do
        if Damage.live(flight) and Damage.shotAt(flight, sx, sy, fx, fy, range, dmg, now, player, weapon) then hits = hits + 1 end
    end
    return hits
end

function Damage.nowMs()
    if type(Damage.adapters.now) == "function" then return Damage.adapters.now() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Damage.onWeaponSwing(character, weapon)
    if type(instanceof) ~= "function" or character == nil or instanceof(character, "IsoPlayer") ~= true then return end
    Damage.notePlayerShot(character, weapon, Damage.nowMs())
end

function Damage.onClientCommand(module, command, player)
    if module ~= "ProjectALife" or command ~= "weaponNoise" or player == nil then return end
    if not (type(isServer) == "function" and isServer() == true) then return end
    if type(player.getPrimaryHandItem) ~= "function" then return end
    Damage.notePlayerShot(player, player:getPrimaryHandItem(), Damage.nowMs())
end

function Damage.crewLeader(flight)
    local list = flight.crew
    if type(list) == "table" and list[1] ~= nil then return list[1].uid end
    local held = flight.held
    if type(held) == "table" and held[1] ~= nil then return held[1].uid end
    return nil
end

function Damage.recordOf(uid)
    if uid == nil then return nil end
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.read) ~= "function" then return nil end
    local ok, record = pcall(registry.read, uid)
    return ok and record or nil
end

function Damage.scan(flight)
    local found = {}
    local leader = Damage.recordOf(Damage.crewLeader(flight))
    local relations = ProjectALife.Relations
    if leader == nil or relations == nil or type(relations.hostile) ~= "function" or type(getCell) ~= "function" then return found end
    pcall(function()
        local list = getCell():getZombieList()
        for index = 0, list:size() - 1 do
            local shell = list:get(index)
            local data = shell ~= nil and shell:getModData() or nil
            if type(data) == "table" and (data.ProjectALifeOwned == true or data.ProjectALifeActor == true) and data.ProjectALifeUID ~= nil and not shell:isDead() then
                local gap = Orbit.dist(shell:getX(), shell:getY(), flight.x, flight.y)
                local weapon = gap <= Damage.settings.npcRange and shell:getPrimaryHandItem() or nil
                if weapon ~= nil and type(weapon.isRanged) == "function" and weapon:isRanged() == true then
                    local record = Damage.recordOf(data.ProjectALifeUID)
                    local ok, hostile = pcall(relations.hostile, record, leader)
                    if record ~= nil and ok and hostile == true then found[#found + 1] = { uid = data.ProjectALifeUID, gap = gap } end
                end
            end
        end
    end)
    return found
end

function Damage.shooters(flight)
    if type(Damage.adapters.shooters) == "function" then return Damage.adapters.shooters(flight) end
    return Damage.scan(flight)
end

function Damage.step(flight, now, dt)
    if not Damage.live(flight) or not Damage.enabled() then return 0 end
    local s = Damage.settings
    if (tonumber(flight.heightM) or 0) > s.npcMaxHeightM then return 0 end
    if flight.npcAt ~= nil and now - flight.npcAt < s.npcGapMs then return 0 end
    flight.npcAt = now
    local hits = 0
    for _, shooter in ipairs(Damage.shooters(flight)) do
        flight.shots = (flight.shots or 0) + 1
        local roll = Orbit.seedOf(tostring(flight.id) .. ":npc:" .. flight.shots)
        if roll < Damage.chance(tonumber(flight.heightM) or 0, tonumber(shooter.gap) or 20) then
            if Damage.hit(flight, s.npcDamage, "npc", now, nil, shooter) then
                hits = hits + 1
                Damage.metrics.npcHits = Damage.metrics.npcHits + 1
            end
        end
        if not Damage.live(flight) then break end
    end
    return hits
end

function Damage.square(x, y)
    if type(Damage.adapters.square) == "function" then return Damage.adapters.square(x, y) end
    if type(getCell) ~= "function" then return nil end
    local square
    pcall(function() square = getCell():getGridSquare(math.floor(x), math.floor(y), 0) end)
    return square
end

function Damage.fire(x, y)
    if type(Damage.adapters.fire) == "function" then return Damage.adapters.fire(x, y) end
    if not Damage.flag("Helicopter_CrashFire", true) then return 0 end
    local started = 0
    local offsets = { { 0, 0 }, { 2, 0 }, { -2, 1 }, { 0, -2 } }
    for index = 1, math.min(Damage.settings.fires, #offsets) do
        local square = Damage.square(x + offsets[index][1], y + offsets[index][2])
        if square ~= nil and type(IsoFireManager) == "table" then
            local ok = pcall(function() IsoFireManager.StartFire(getCell(), square, true, Damage.settings.fireEnergy) end)
            if ok then started = started + 1 end
        end
    end
    return started
end

function Damage.itemKnown(kind)
    if type(Damage.adapters.itemKnown) == "function" then return Damage.adapters.itemKnown(kind) end
    local known = false
    pcall(function() known = getScriptManager():FindItem(kind) ~= nil end)
    return known
end

function Damage.loot(flight, x, y)
    if type(Damage.adapters.loot) == "function" then return Damage.adapters.loot(flight, x, y) end
    local square = Damage.square(x, y)
    if square == nil then return 0 end
    local placed = 0
    for index = 1, Damage.settings.lootCount do
        local pick = math.floor(Orbit.seedOf(tostring(flight.id) .. ":loot:" .. index) * #Damage.lootTable) + 1
        local kind = Damage.lootTable[math.min(pick, #Damage.lootTable)]
        if Damage.itemKnown(kind) then
            local ox, oy = 0.2 + 0.6 * Orbit.seedOf(tostring(flight.id) .. ":ox:" .. index), 0.2 + 0.6 * Orbit.seedOf(tostring(flight.id) .. ":oy:" .. index)
            if pcall(function() square:AddWorldInventoryItem(kind, ox, oy, 0) end) then placed = placed + 1 end
        end
    end
    return placed
end

function Damage.playersNear(x, y, tiles)
    if type(Damage.adapters.playersNear) == "function" then return Damage.adapters.playersNear(x, y, tiles) end
    for _, player in ipairs(Damage.players()) do
        local px, py = tonumber(player:getX()), tonumber(player:getY())
        if px ~= nil and Orbit.dist(px, py, x, y) <= tiles then return true end
    end
    return false
end

function Damage.blast(x, y)
    if type(Damage.adapters.blast) == "function" then return Damage.adapters.blast(x, y) end
    if not Damage.flag("Helicopter_CrashExplosion", true) then return 0 end
    local s = Damage.settings
    if Damage.playersNear(x, y, s.blastClearTiles) then return 0 end
    local square = Damage.square(x, y)
    if square == nil or type(IsoFireManager) ~= "table" then return 0 end
    local done = 0
    if pcall(function() IsoFireManager.explode(getCell(), square, s.blastPower) end) then done = done + 1 end
    if pcall(function() IsoFireManager.StartFire(getCell(), square, true, s.bigFireEnergy) end) then done = done + 1 end
    Damage.metrics.blasts = Damage.metrics.blasts + done
    return done
end

function Damage.sound(x, y)
    if type(Damage.adapters.sound) == "function" then return Damage.adapters.sound(x, y) end
    local s = Damage.settings
    local played = 0
    local square = Damage.square(x, y)
    local names = {}
    for _, name in ipairs(names) do
        if square ~= nil and ProjectALife.SoundVolume.playSquare("heli", name, square, s.soundRadius, 1) then
            played = played + 1
        end
    end
    pcall(function() addSound(nil, math.floor(x), math.floor(y), 0, s.noiseRadius, s.noiseVolume) end)
    return played
end

function Damage.smoke(x, y)
    if type(Damage.adapters.smoke) == "function" then return Damage.adapters.smoke(x, y) end
    local s = Damage.settings
    local square = Damage.square(x, y)
    if square == nil or type(IsoFireManager) ~= "table" then return false end
    return pcall(function() IsoFireManager.StartSmoke(getCell(), square, true, s.smokeEnergy, s.smokeLife) end)
end

function Damage.dust(x, y)
    if type(Damage.adapters.dust) == "function" then return Damage.adapters.dust(x, y) end
    local offsets = { { 3, 2 }, { -3, 2 }, { 2, -3 }, { -2, -2 }, { 4, -1 }, { -4, 0 } }
    local made = 0
    for index = 1, math.min(Damage.settings.dustPlumes, #offsets) do
        if Damage.smoke(x + offsets[index][1], y + offsets[index][2]) ~= false then made = made + 1 end
    end
    return made
end

function Damage.trail(flight, now)
    if type(flight) ~= "table" or flight.hp == nil then return false end
    if flight.damage ~= 2 and flight.phase ~= "crashing" then return false end
    if not Damage.flag("Helicopter_DamageSmoke", true) then return false end
    local s = Damage.settings
    if (flight.plumes or 0) >= s.smokeMax then return false end
    if flight.smokeAt ~= nil and now - flight.smokeAt < s.smokeGapMs then return false end
    flight.smokeAt = now
    flight.plumes = (flight.plumes or 0) + 1
    Damage.metrics.smoke = Damage.metrics.smoke + 1
    return Damage.smoke(flight.x, flight.y) ~= false
end

function Damage.place(member, x, y)
    if type(Damage.adapters.place) == "function" then return Damage.adapters.place(member, x, y) end
    local npc = member.npc
    pcall(function()
        npc:setX(x) npc:setY(y) npc:setZ(0)
        if type(npc.setLastZ) == "function" then npc:setLastZ(0) end
        if type(npc.setFallTime) == "function" then npc:setFallTime(0) end
    end)
end

function Damage.release(member)
    if type(Damage.adapters.release) == "function" then return Damage.adapters.release(member) end
    local arrival = ProjectALife.HeliArrival
    if arrival ~= nil and type(arrival.releaseMember) == "function" then arrival.releaseMember(member) end
    pcall(function()
        member.npc:setCollidable(true)
        member.npc:clearVariable("ALifeRappel")
        member.npc:clearVariable("ALifeRopeThrow")
        if ProjectALife.Anim3 ~= nil then ProjectALife.Anim3.rappel(member.npc, false) end
        if ProjectALife.Rappel2 ~= nil then ProjectALife.Rappel2.stop(member.npc) end
    end)
end

function Damage.kill(member)
    if type(Damage.adapters.kill) == "function" then return Damage.adapters.kill(member) end
    local simulation = ProjectALife.ShellSimulation
    if simulation ~= nil then simulation.setHealth(member.npc, 0)
    else member.npc:setHealth(0) end
    pcall(function() member.npc:Kill(member.npc) end)
end

function Damage.hurt(member)
    if type(Damage.adapters.hurt) == "function" then return Damage.adapters.hurt(member) end
    local simulation = ProjectALife.ShellSimulation
    if simulation ~= nil then simulation.setHealth(member.npc, math.max(0.05, simulation.trueHealth(member.npc) * 0.4))
    else member.npc:setHealth(math.max(0.05, member.npc:getHealth() * 0.4)) end
end

function Damage.objective(flight, member, now)
    if type(Damage.adapters.objective) == "function" then return Damage.adapters.objective(flight, member, now) end
    local drop = ProjectALife.HeliDrop
    if drop ~= nil and type(drop.objective) == "function" then return drop.objective(flight, member, now) end
    return false
end

function Damage.survives(flight, member)
    local percent = Orbit.sandboxNumber("Helicopter_CrashSurvivorPercent", 35, 0, 100)
    if tonumber(member.seat) == 0 then percent = math.min(percent, Damage.settings.pilotSurvivorPercent) end
    return Orbit.seedOf(tostring(flight.id) .. ":fate:" .. tostring(member.uid)) * 100 < percent
end

function Damage.forget(flight, member)
    for index = #(flight.held or {}), 1, -1 do
        if flight.held[index] == member then table.remove(flight.held, index) end
    end
    for index = #(flight.crew or {}), 1, -1 do
        if flight.crew[index].uid == member.uid then table.remove(flight.crew, index) end
    end
end

function Damage.crew(flight, now)
    local members, deadUids = {}, {}
    flight.crashLeader = Damage.crewLeader(flight)
    for _, member in ipairs(flight.held or {}) do members[#members + 1] = member end
    local survived, dead = 0, 0
    for index, member in ipairs(members) do
        local ox, oy = 1.5 * math.cos(index * 2.1), 1.5 * math.sin(index * 2.1)
        Damage.release(member)
        Damage.place(member, flight.x + ox, flight.y + oy)
        Damage.forget(flight, member)
        if Damage.survives(flight, member) then
            Damage.hurt(member)
            Damage.objective(flight, member, now)
            survived = survived + 1
        else
            Damage.kill(member)
            deadUids[#deadUids + 1] = member.uid
            dead = dead + 1
        end
    end
    Damage.metrics.survivors = Damage.metrics.survivors + survived
    Damage.metrics.dead = Damage.metrics.dead + dead
    flight.deadUids = deadUids
    return survived, dead
end

function Damage.hours()
    if type(Damage.adapters.hours) == "function" then return Damage.adapters.hours() end
    local hours = 0
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return hours
end

function Damage.wreck(car, flight, now)
    if type(Damage.adapters.wreck) == "function" then return Damage.adapters.wreck(car, flight) end
    if car == nil then return false end
    pcall(function()
        local data = car:getModData()
        data.ProjectALifeAircraft = nil
        data.ProjectALifeWreck = true
        data.ProjectALifeWreckAt = Damage.hours()
        data.ProjectALifeWreckPose = Orbit.snapshot(flight)
        if type(car.shutOff) == "function" then car:shutOff() end
        local engine = type(car.getPartById) == "function" and car:getPartById("Engine") or nil
        if engine ~= nil and type(engine.setCondition) == "function" then engine:setCondition(0) end
        if engine ~= nil and type(isServer) == "function" and isServer() == true and ProjectALife.MpGate.row("mpqa_item_sync")
                and type(car.transmitPartCondition) == "function" then car:transmitPartCondition(engine) end
        if type(car.setPhysicsActive) == "function" then car:setPhysicsActive(false) end
    end)
    local body = ProjectALife.HeliBody
    if body ~= nil then
        if type(body.stall) == "function" then body.stall(car, true, now) end
        if type(body.rope) == "function" then body.rope(car, false, nil, true) end
        if car ~= nil and type(body.brake) == "function" then body.brake(body.keyOf(car), now) end
    end
    return true
end

function Damage.impact(flight, now)
    if type(flight) ~= "table" or flight.impactHandled == true then return false end
    if type(isClient) == "function" and isClient() then return false end
    flight.impactHandled = true
    local body = ProjectALife.HeliBody
    local car = body ~= nil and body.vehicle(flight.vehicleId) or nil
    flight.heightM, flight.speed = 0, 0
    if car ~= nil and body ~= nil then body.place(car, flight, now) end
    Damage.wreck(car, flight, now)
    Damage.metrics.crashed = Damage.metrics.crashed + 1
    local fires = Damage.fire(flight.x, flight.y)
    local loot = Damage.loot(flight, flight.x, flight.y)
    if ProjectALife.HeliCombatServer ~= nil then ProjectALife.HeliCombatServer.crate(flight, flight.x, flight.y) end
    local blasts = Damage.blast(flight.x, flight.y)
    Damage.smoke(flight.x, flight.y)
    Damage.dust(flight.x, flight.y)
    Damage.sound(flight.x, flight.y)
    local survived, dead = Damage.crew(flight, now)
    Damage.credit(flight, flight.deadUids or {}, now)
    if body ~= nil then body.release(flight.vehicleId) end
    flight.finished = true
    Damage.log("helicopter crashed: flight=" .. tostring(flight.id) .. " at " .. math.floor(flight.x) .. "," .. math.floor(flight.y)
        .. " why=" .. tostring(flight.crashWhy) .. " fires=" .. fires .. " loot=" .. loot .. " survivors=" .. survived .. " dead=" .. dead
        .. (ProjectALife.HeliSafe ~= nil and ProjectALife.HeliSafe.who(flight) or ""))
    return true
end

function Damage.players()
    if type(Damage.adapters.players) == "function" then return Damage.adapters.players() end
    local out = {}
    pcall(function()
        local list = getOnlinePlayers()
        if list ~= nil and list:size() > 0 then
            for index = 0, list:size() - 1 do out[#out + 1] = list:get(index) end
        elseif type(getPlayer) == "function" and getPlayer() ~= nil then
            out[1] = getPlayer()
        end
    end)
    return out
end

function Damage.wrecks()
    if type(Damage.adapters.wrecks) == "function" then return Damage.adapters.wrecks() end
    local found = {}
    pcall(function()
        local iterator = getCell():getVehicles():iterator()
        while iterator:hasNext() do
            local car = iterator:next()
            local data = car:getModData()
            if type(data) == "table" and data.ProjectALifeWreck == true then found[#found + 1] = car end
        end
    end)
    return found
end

function Damage.wreckPolish()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("helipolish_wreck") == true
end

function Damage.clearTiles()
    if Damage.wreckPolish() then return Damage.settings.wreckClearTilesPolish end
    return Damage.settings.wreckClearTiles
end

function Damage.sweep(now)
    if now < Damage.nextSweepMs then return 0 end
    Damage.nextSweepMs = now + Damage.settings.sweepMs
    local limit = Orbit.sandboxNumber("Helicopter_WreckHours", 48, 1, 720)
    local hours = Damage.hours()
    local players = Damage.players()
    local removed = 0
    for _, car in ipairs(Damage.wrecks()) do
        local data = car:getModData()
        local pose = data.ProjectALifeWreckPose
        if type(pose) == "table" then
            pose.vehicleId = car:getId()
            local body, director = ProjectALife.HeliBody, ProjectALife.HeliOrbitDirector
            if body then body.place(car, pose, now) body.stall(car, true, now, true) end
            if director then director.send("alifeHeliOrbitSync", pose) end
        end
        if tonumber(data.ProjectALifeWreckAt) == nil and Damage.wreckPolish() then data.ProjectALifeWreckAt = hours end
        local age = hours - (tonumber(data.ProjectALifeWreckAt) or hours)
        if age >= limit then
            local near = false
            for _, player in ipairs(players) do
                local x, y = tonumber(player:getX()), tonumber(player:getY())
                if x ~= nil and Orbit.dist(x, y, car:getX(), car:getY()) < Damage.clearTiles() then near = true end
            end
            if not near then
                if ProjectALife.HeliBody ~= nil then ProjectALife.HeliBody.forget(ProjectALife.HeliBody.keyOf(car)) end
                if type(Damage.adapters.remove) == "function" then Damage.adapters.remove(car)
                else pcall(function() car:permanentlyRemove() end) end
                removed = removed + 1
                if type(pose) == "table" and ProjectALife.HeliOrbitDirector then
                    ProjectALife.HeliOrbitDirector.send("alifeHeliOrbitEnd", {id=pose.id,reason="wreck removed"})
                end
                Damage.metrics.wrecksRemoved = Damage.metrics.wrecksRemoved + 1
            end
        end
    end
    return removed
end

function Damage.tick()
    if type(isClient) == "function" and isClient() and not ProjectALife.MpGate.hostRuns() then return end
    Damage.sweep(Damage.nowMs())
end

if Events ~= nil then
    print("[ALIFE-HELI] shot hooks: swing=" .. tostring(Events.OnWeaponSwing ~= nil) .. " hitPoint=" .. tostring(Events.OnWeaponSwingHitPoint ~= nil) .. " command=" .. tostring(Events.OnClientCommand ~= nil))
    if Events.OnWeaponSwing ~= nil and type(Events.OnWeaponSwing.Add) == "function" then Events.OnWeaponSwing.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnWeaponSwing:Damage.onWeaponSwing", Damage.onWeaponSwing) or Damage.onWeaponSwing) end
    if Events.OnWeaponSwingHitPoint ~= nil and type(Events.OnWeaponSwingHitPoint.Add) == "function" then Events.OnWeaponSwingHitPoint.Add(Damage.onWeaponSwing) end
    if Events.OnClientCommand ~= nil and type(Events.OnClientCommand.Add) == "function" then Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:Damage.onClientCommand", Damage.onClientCommand) or Damage.onClientCommand) end
    if Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeHeliDamage", Damage.tick) else Events.OnTick.Add(Damage.tick) end end
end

return Damage
