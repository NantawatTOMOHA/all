require "ProjectALife/World/ALifeHeliOrbit"

ProjectALife = ProjectALife or {}

local C = {
    adapters = {},
    tags = {},
    rows = { core = "helicombat_core", fx = "helicombat_fx", heat = "helicombat_overheat", raid = "helicombat_raid_helis",
        livery = "helicombat_liveries", crate = "helicombat_crash_crate", boom = "helicombat_explosive_kill", audio = "helicombat_crash_audio",
        insertion = "helicombat_real_insertion", first = "helicombat_first_pass", hpBoost = "blackhawk_hp_boost", cont = "heligun_continuous" },
    data = {
        bands = { { from = 0, percent = 0 }, { from = 14, percent = 10 }, { from = 30, percent = 15 }, { from = 45, percent = 20 }, { from = 60, percent = 25 } },
        neverKinds = { passby = true, drop = true, ending = true, ride = true },
        neverEvenProvoked = true,
        provokedFires = true,
        armedPercent = { blackhawk = 100, uh1 = 35 },
        damagePercent = 6,
        hpScale = { blackhawk = 6.0, uh1 = 4.0 },
        hpBoost = { blackhawk = 12.0 },
        coolPerS = 1.5,
        lockMs = 10000,
        guns = {
            blackhawk = { name = "gatling", burstRounds = 14, roundMs = 55, gapMinMs = 1800, gapMaxMs = 3200, heatPerRound = 1, heatMax = 70,
                spread = 3.4, whizPerBurst = 6, flashEvery = 2, puffEvery = 2, lampEvery = 3,
                cont = { burstRounds = 36, gapMinMs = 400, gapMaxMs = 800 } },
            uh1 = { name = "m249", burstRounds = 6, roundMs = 110, gapMinMs = 2600, gapMaxMs = 4600, heatPerRound = 1.6, heatMax = 30,
                spread = 2.8, whizPerBurst = 2, flashEvery = 2, puffEvery = 3, lampEvery = 3, seats = { left = 6, right = 7 } },
        },
        raid = { from = 3, firstPercent = 50, sure = 4, surePercent = 90, delayMs = 45000, stayMinS = 180, stayMaxS = 240,
            hawkPercent = 70, countAdmin = true, retryMs = 15000, tries = 4 },
        explosive = { throwReachTiles = 14, throwMaxHeightM = 14, throwDelayMs = 1500 },
        crate = {
            sprite = "carpentry_01_19", delayMs = 15000, retryMs = 5000, giveUpMs = 600000,
            offsets = { { 5, 3 }, { -5, 3 }, { 4, -5 }, { -4, -5 }, { 6, 0 }, { -6, 0 } },
            ammo = { "Base.556Box", "Base.308Box", "Base.Bullets9mmBox", "Base.ShotgunShellsBox", "Base.Bullets45Box", "Base.Bullets38Box" },
            ammoMin = 3, ammoMax = 4,
            meds = { "Base.FirstAidKit_Military", "Base.Bandage", "Base.AlcoholBandage", "Base.Antibiotics", "Base.PillsBeta", "Base.SutureNeedle", "Base.Disinfectant" },
            medsCount = 2,
            food = { "Base.TinnedBeans", "Base.CannedChili", "Base.CannedCorn", "Base.TinnedSoup", "Base.WaterBottle" },
            foodCount = 2,
            tools = { "Base.Hammer", "Base.Screwdriver", "Base.Wrench", "Base.Crowbar", "Base.DuctTape" },
            toolCount = 1,
            parts = { "Base.RedDot", "Base.x2Scope", "Base.Laser", "Base.GunLight", "Base.RecoilPad" },
            partPercent = 40,
        },
        liveries = {
            blackhawk = { defund = 4, military = 0, militarySummer = 2, police = 3, rescue = 3, civil = 3 },
            uh1 = {
                defund = { h = 0.0, s = 0.0, v = 0.12 }, military = { h = 0.22, s = 0.45, v = 0.32 }, militarySummer = { h = 0.11, s = 0.35, v = 0.55 },
                police = { h = 0.62, s = 0.55, v = 0.28 }, rescue = { h = 0.0, s = 0.75, v = 0.6 }, civil = { h = 0.0, s = 0.0, v = 0.85 },
            },
        },
        blocLivery = { crime = "defund", club = "defund", gang = "defund", raider = "defund", prison = "defund",
            military = "military", elite = "military", law = "police", rescue = "rescue" },
        markingsPart = "ALifeBHMarkings",
        markingsModel = "Defund",
        crewFactions = {
            blackhawk = { { id = "alife_guard", weight = 60 }, { id = "alife_cordon", weight = 40 } },
            uh1 = { { id = "alife_police", weight = 40 }, { id = "alife_guard", weight = 35 }, { id = "alife_fire", weight = 25 } },
        },
        crashSounds = { "ALifeHeliCrashBoom", "VehicleCrash" },
        fallCue = "ALifeHeliFallLoop",
        boomCue = "ALifeHeliCrashBoom",
        hissCue = "ALifeHeliGunHiss",
        summerMonths = { [5] = true, [6] = true, [7] = true, [8] = true },
        firstPass = { fromHours = 2, toHours = 3, newCharacterHours = 1, checkMs = 5000, retryMs = 60000, giveUpHours = 6,
            encounter = "heli_pass", crew = 3, music = { "music1", "music2", "music3" } },
    },
    metrics = { decided = 0, armed = 0, rolled = 0, raid = 0, provoked = 0, overheats = 0, explosiveKills = 0, crates = 0, liveries = 0, cues = 0 },
}
ProjectALife.HeliCombat = C

function C.reset()
    C.adapters, C.tags = {}, {}
    for key in pairs(C.metrics) do C.metrics[key] = 0 end
end

function C.row(key)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(C.rows[key]) == true
end

function C.on()
    return C.row("core")
end

function C.fxOn()
    return C.on() and C.row("fx")
end

function C.log(line)
    if type(C.adapters.log) == "function" then return C.adapters.log(line) end
    print("[ALIFE-HELI] " .. tostring(line))
end

function C.seed(text)
    return ProjectALife.HeliOrbit.seedOf(text)
end

function C.day()
    if type(C.adapters.day) == "function" then return tonumber(C.adapters.day()) or 0 end
    local hours = 0
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return (tonumber(hours) or 0) / 24
end

function C.percentFor(day)
    day = tonumber(day) or 0
    local percent = 0
    for _, band in ipairs(C.data.bands) do
        if day >= band.from then percent = band.percent end
    end
    return percent
end

function C.modelOf(flight)
    if type(flight) == "table" and (flight.profileId == "blackhawk" or flight.model == "Base.ALifeBlackHawk") then return "blackhawk" end
    return "uh1"
end

function C.gun(flight)
    return C.data.guns[C.modelOf(flight)]
end

function C.faction(id)
    if id == nil then return nil end
    if type(C.adapters.faction) == "function" then return C.adapters.faction(id) end
    local catalog = ProjectALife.Catalog
    if catalog == nil or type(catalog.faction) ~= "function" then return nil end
    local ok, faction = pcall(catalog.faction, id)
    if ok then return faction end
    return nil
end

function C.blocOf(factionId)
    local rules = ProjectALife.FactionSpawnRules
    local faction = C.faction(factionId)
    if faction == nil or rules == nil or type(rules.blocOf) ~= "function" then return nil end
    return rules.blocOf(faction)
end

function C.liveryName(bloc, raid)
    local name = C.data.blocLivery[tostring(bloc or "")]
    if name == nil and raid == true then name = "defund" end
    return name or "civil"
end

function C.summer()
    if type(C.adapters.summer) == "function" then return C.adapters.summer() == true end
    local month
    pcall(function() month = getGameTime():getMonth() end)
    return C.data.summerMonths[tonumber(month)] == true
end

function C.livery(model, bloc, raid)
    local name = C.liveryName(bloc, raid)
    if name == "military" and C.summer() then name = "militarySummer" end
    local row = C.data.liveries[model] or C.data.liveries.uh1
    return name, row[name] or row.civil
end

function C.liveryValue(model, name)
    local row = C.data.liveries[model]
    if row == nil or name == nil then return nil end
    return row[name]
end

function C.pick(list, roll)
    local total = 0
    for _, entry in ipairs(list or {}) do total = total + (tonumber(entry.weight) or 0) end
    if total <= 0 then return nil end
    local aim, run = (tonumber(roll) or 0) * total, 0
    for _, entry in ipairs(list) do
        run = run + (tonumber(entry.weight) or 0)
        if aim < run then return entry.id end
    end
    return list[#list].id
end

function C.crewFaction(variant, roll)
    if not C.on() then return nil end
    local model = variant == "blackhawk" and "blackhawk" or "uh1"
    return C.pick(C.data.crewFactions[model], roll)
end

function C.decide(flight, plan, kind, requestId, car)
    if type(flight) ~= "table" or not C.on() then return nil end
    local key = tostring(requestId or "")
    local tag = C.tags[key]
    C.tags[key] = nil
    local d = C.data
    local model = C.modelOf(flight)
    local info = { model = model, kind = kind or flight.kind or "orbit", raid = tag ~= nil and tag.raid == true or nil }
    info.factionId = (tag ~= nil and tag.factionId) or (type(plan) == "table" and plan.factionId) or nil
    info.backup = type(plan) == "table" and plan.backup == true or nil
    info.firstPass = tag ~= nil and tag.firstPass == true or nil
    info.bloc = C.blocOf(info.factionId)
    local seed = tostring(flight.id)
    local never = d.neverKinds[info.kind] == true
    if info.raid then
        info.armed = true
        flight.durationS = d.raid.stayMinS + (d.raid.stayMaxS - d.raid.stayMinS) * C.seed(seed .. ":stay")
        C.metrics.raid = C.metrics.raid + 1
    else
        info.armed = C.seed(seed .. ":armed") * 100 < (d.armedPercent[model] or 0)
    end
    if not info.raid and not never then
        info.day = C.day()
        info.percent = C.percentFor(info.day)
        info.rolled = C.hostileAllowed() and C.seed(seed .. ":hostile") * 100 < info.percent or nil
        if info.rolled then C.metrics.rolled = C.metrics.rolled + 1 end
    end
    if info.armed and not never then
        flight.gunner = true
        C.metrics.armed = C.metrics.armed + 1
    else
        flight.gunner = nil
    end
    flight.combat = info
    C.metrics.decided = C.metrics.decided + 1
    local server = ProjectALife.HeliCombatServer
    if car ~= nil and server ~= nil and type(server.livery) == "function" then info.livery = server.livery(car, info) end
    C.log("heli combat: flight=" .. seed .. " model=" .. model .. " kind=" .. tostring(info.kind) .. " armed=" .. tostring(info.armed == true)
        .. " raid=" .. tostring(info.raid == true) .. " rolled=" .. tostring(info.rolled == true) .. " percent=" .. tostring(info.percent or "-")
        .. " faction=" .. tostring(info.factionId) .. " livery=" .. tostring(info.livery))
    return info
end

function C.keyOf(player)
    if type(player) == "string" then return player end
    if player == nil then return "?" end
    local ok, name = pcall(function() return player:getUsername() end)
    if ok and name ~= nil then return tostring(name) end
    return tostring(player)
end

function C.provoke(flight, shooter, now)
    if type(flight) ~= "table" or shooter == nil or not C.on() then return false end
    flight.combatProvoked = flight.combatProvoked or {}
    local key = C.keyOf(shooter)
    if flight.combatProvoked[key] then return false end
    flight.combatProvoked[key] = true
    flight.gunScope = nil
    C.metrics.provoked = C.metrics.provoked + 1
    return true
end

function C.hostile(flight, player, now)
    local d = C.data
    if not C.hostileAllowed() then return false, "toggle_off" end
    local info = type(flight) == "table" and flight.combat or nil
    local kind = (info ~= nil and info.kind) or (type(flight) == "table" and flight.kind) or "orbit"
    if d.neverKinds[kind] == true and d.neverEvenProvoked then return false, "never_" .. tostring(kind) end
    if info ~= nil and info.raid == true then return true, "raid" end
    if d.neverKinds[kind] == true then return false, "never_" .. tostring(kind) end
    if info ~= nil and info.rolled == true then return true, "rolled" end
    local provoked = type(flight) == "table" and flight.combatProvoked or nil
    if d.provokedFires and provoked ~= nil and provoked[C.keyOf(player)] == true then return true, "provoked" end
    return false, "passive"
end

function C.damageScale(base)
    local cap = C.data.damagePercent / 100
    base = tonumber(base) or cap
    if base < cap then return base end
    return cap
end

function C.hpScale(flight)
    if not C.on() then return 1 end
    local model = C.modelOf(flight)
    if C.row("hpBoost") and C.data.hpBoost[model] ~= nil then return C.data.hpBoost[model] end
    return C.data.hpScale[model] or 1
end

function C.seats(flight)
    local gun = C.gun(flight)
    return gun ~= nil and gun.seats or nil
end

function C.rounds(flight, fallback)
    local gun = C.gun(flight)
    if gun == nil then return fallback end
    if gun.cont ~= nil and C.row("cont") then return gun.cont.burstRounds end
    return gun.burstRounds or fallback
end

function C.roundMs(flight, fallback)
    local gun = C.gun(flight)
    return gun ~= nil and gun.roundMs or fallback
end

function C.gap(flight, low, high)
    local gun = C.gun(flight)
    if gun == nil then return low, high end
    if gun.cont ~= nil and C.row("cont") then return gun.cont.gapMinMs, gun.cont.gapMaxMs end
    return gun.gapMinMs, gun.gapMaxMs
end

function C.heatOf(flight)
    local heat = flight.heat
    if heat == nil then
        heat = { value = 0 }
        flight.heat = heat
    end
    return heat
end

function C.cool(heat, now)
    if heat.at ~= nil and now > heat.at then
        heat.value = math.max(0, heat.value - C.data.coolPerS * (now - heat.at) / 1000)
    end
    heat.at = now
end

function C.ready(flight, now)
    if not C.row("heat") then return true, "off" end
    local heat = C.heatOf(flight)
    if heat.lockedUntil ~= nil then
        if now < heat.lockedUntil then return false, "cooling" end
        heat.lockedUntil, heat.value, heat.at = nil, 0, now
        return true, "cooled"
    end
    C.cool(heat, now)
    return true, "ok"
end

function C.addHeat(flight, now)
    if not C.row("heat") then return false end
    local gun = C.gun(flight)
    local heat = C.heatOf(flight)
    if heat.lockedUntil ~= nil then return true end
    C.cool(heat, now)
    heat.value = heat.value + gun.heatPerRound
    if heat.value < gun.heatMax then return false end
    heat.value = gun.heatMax
    heat.lockedUntil = now + C.data.lockMs
    C.metrics.overheats = C.metrics.overheats + 1
    C.log("door gun overheated: flight=" .. tostring(flight.id) .. " gun=" .. tostring(gun.name) .. " coolMs=" .. tostring(C.data.lockMs))
    C.cue(flight, { what = "heat", side = flight.gun ~= nil and flight.gun.side or nil })
    return true
end

function C.cue(flight, payload)
    if not C.fxOn() then return false end
    local server = ProjectALife.HeliCombatServer
    if server == nil or type(server.send) ~= "function" then return false end
    payload.id = tostring(flight.id)
    payload.gun = C.modelOf(flight)
    payload.x, payload.y, payload.h = tonumber(flight.x) or 0, tonumber(flight.y) or 0, tonumber(flight.heightM) or 0
    payload.hd = tonumber(flight.heading) or 0
    C.metrics.cues = C.metrics.cues + 1
    return server.send(payload)
end

function C.burst(flight, state, now)
    if type(state) ~= "table" or state.body == nil then return false end
    local gun = C.gun(flight)
    local tx, ty, tz = 0, 0, 0
    pcall(function()
        tx, ty = tonumber(state.body:getX()) or 0, tonumber(state.body:getY()) or 0
        tz = type(state.body.getZ) == "function" and (tonumber(state.body:getZ()) or 0) or 0
    end)
    local key
    if state.kind == "player" then key = C.keyOf(state.player) end
    return C.cue(flight, { what = "burst", side = state.side, n = state.left, ms = gun.roundMs, spread = gun.spread,
        tx = tx, ty = ty, tz = tz, key = key, whiz = state.kind == "player" and gun.whizPerBurst or 0, seq = flight.gunBursts or 0 })
end

function C.explosive(weapon)
    if weapon == nil then return false end
    local range, power = 0, 0
    pcall(function()
        if type(weapon.getExplosionRange) == "function" then range = tonumber(weapon:getExplosionRange()) or 0 end
        if type(weapon.getExplosionPower) == "function" then power = tonumber(weapon:getExplosionPower()) or 0 end
    end)
    return range > 0 or power > 0
end

function C.killPoints(flight, points, blastRange)
    if not C.on() or not C.row("boom") or (tonumber(blastRange) or 0) <= 0 then return points end
    C.metrics.explosiveKills = C.metrics.explosiveKills + 1
    return math.max(points, (tonumber(flight.hp) or 0) + 1)
end

function C.crashSounds(list)
    if C.on() and C.row("audio") then return C.data.crashSounds end
    return list
end

function C.hostileAllowed()
    local options = ProjectALife.Options
    return options == nil or type(options.heliHostile) ~= "function" or options.heliHostile() == true
end

function C.raidChance(count)
    local r = C.data.raid
    if not C.hostileAllowed() then return 0 end
    count = tonumber(count) or 0
    if count < r.from then return 0 end
    if count >= r.sure then return r.surePercent end
    return r.firstPercent
end

function C.draw(list, count, seed, out)
    local pool = {}
    for index, id in ipairs(list) do pool[index] = id end
    for step = 1, math.min(count, #pool) do
        local at = math.floor(C.seed(seed .. ":" .. step) * #pool) + 1
        if at > #pool then at = #pool end
        out[#out + 1] = pool[at]
        table.remove(pool, at)
    end
    return out
end

function C.crateItems(seed, known)
    local c = C.data.crate
    seed = tostring(seed)
    local out = {}
    local ammo = c.ammoMin + math.floor(C.seed(seed .. ":ammo") * (c.ammoMax - c.ammoMin + 1))
    if ammo > c.ammoMax then ammo = c.ammoMax end
    C.draw(c.ammo, ammo, seed .. ":a", out)
    C.draw(c.meds, c.medsCount, seed .. ":m", out)
    C.draw(c.food, c.foodCount, seed .. ":f", out)
    C.draw(c.tools, c.toolCount, seed .. ":t", out)
    if C.seed(seed .. ":part") * 100 < c.partPercent then C.draw(c.parts, 1, seed .. ":p", out) end
    if type(known) ~= "function" then return out end
    local kept = {}
    for _, id in ipairs(out) do
        if known(id) then kept[#kept + 1] = id end
    end
    return kept
end

function C.firstPassDue(name, startHour)
    local f = C.data.firstPass
    local roll = C.seed(tostring(name) .. ":first:" .. tostring(math.floor((tonumber(startHour) or 0) * 60)))
    return (tonumber(startHour) or 0) + f.fromHours + (f.toHours - f.fromHours) * roll
end

function C.firstPassMusic(name)
    local list = C.data.firstPass.music
    local at = math.floor(C.seed(tostring(name) .. ":song") * #list) + 1
    if at > #list then at = #list end
    return list[at]
end

function C.markingsShown(vehicle)
    local skin = -1
    if vehicle ~= nil and type(vehicle.getSkinIndex) == "function" then skin = tonumber(vehicle:getSkinIndex()) or -1 end
    return skin == C.data.liveries.blackhawk.defund
end

return C
