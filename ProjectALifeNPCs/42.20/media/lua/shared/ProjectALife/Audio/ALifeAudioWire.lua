require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Audio/ALifeMetaSoundPolicy"
require "ProjectALife/Audio/ALifeAudioSource"

ProjectALife = ProjectALife or {}

if ProjectALife.AudioWire ~= nil then return ProjectALife.AudioWire end

local Wire = {
    adapters = {},
    n = {
        firstDays = 7,
        townRadius = 60,
        pointTries = 6,
        pointMin = 150,
        pointMax = 400,
        checkMs = 45000,
        homePhone = { checkMs = 25000, chancePct = 0.5, cooldownMs = 10800000, dailyCap = 1, phoneReach = 12,
            nearTiles = 8, volume = 0.8 },
        policeRadio = { scanMs = 10000, nearTiles = 14, chancePct = 8.75, cooldownMs = 600000, volume = 0.6 },
        corpsePhone = { chancePct = 0, minGapHours = 32, scanRadius = 16, ringEveryMs = 9000, durationHours = 0.25,
            noiseRadius = 10, noiseVolume = 25, maxActive = 1, volume = 0.45, reach = 3 },
        shots = { chancePct = 1.25, minGapHours = 12, volume = 1 },
        screams = { chancePct = 1, minGapHours = 16, volume = 1 },
        church = { chancePct = 0.25, cooldownDays = 16, searchBox = 450, rangeMin = 120, rangeMax = 450,
            pullRadius = 220, pullVolume = 100, volume = 1, maxRooms = 4000 },
        ocean = { checkMs = 20000, chancePct = 6.25, cooldownMs = 600000, hits = 3, rings = 2, volume = 0.5 },
        forest = { checkMs = 30000, chancePct = 1.25, cooldownMs = 2400000, volume = 0.4 },
        heli = { burstGapMs = 1500, volume = 0.9, graceMs = 1200, maxEmitters = 4,
            clipMs = { PALWireGauSummer = 10050, PALWireGauYuma = 6800, PALWireM240Burst = 6100, PALWireM240Door = 3150 } },
        numbers = { checkMs = 10000, chancePct = 7.5, firstDelayMs = 15000, cooldownMs = 600000,
            gongChancePct = 3, gongGapDays = 12, scanMs = 8000, scanTiles = 4, volume = 0.4 },
        talk = { tickEvery = 2, minGapMs = 70, volume = 0.5 },
        typewriter = { cps = 26 },
    },
    banks = {
        siren = { "PALWorldAirRaidSiren", "PALWireSirenB", "PALWireSirenC" },
        police = { "PALWirePolice1", "PALWirePolice2", "PALWirePolice3", "PALWirePolice4", "PALWirePolice5", "PALWirePolice6" },
        phoneHome = { "PALWirePhoneDynatac", "PALWirePhoneNokia" },
        phoneMobile = { "PALWirePhoneDynatac", "PALWirePhoneMicrotac", "PALWirePhoneI3200", "PALWirePhoneNokia" },
        shots = { "PALWireShotgun5", "PALWireMachinegun" },
        screamFemale = { "PALWireScreamF", "PALWireScreamF2", "PALWireScreamX" },
        screamMale = { "PALWireScreamM", "PALWireScreamM2" },
        church = { "PALWireChurchOne", "PALWireChurchFour" },
        ocean = { "PALWireOceanCliff", "PALWireOceanSmall" },
        forest = { "PALWireForest" },
        gau = { "PALWireGauSummer", "PALWireGauYuma" },
        m240 = { "PALWireM240Burst", "PALWireM240Door" },
    },
    townOnly = { PALWorldPoliceSiren = true, PALWorldSirensServices = true, PALWorldScream = true },
    vanillaCues = { VehicleDoorOpen = true, VehicleDoorClose = true },
    homeRooms = { "livingroom", "bedroom", "kitchen", "bathroom", "hall" },
    policeScripts = { "police", "sheriff", "ranger" },
    forestTypes = { Forest = true, DeepForest = true, PHForest = true, BirchForest = true,
        PRForest = true, OrganicForest = true },
    state = { stamps = {} },
}
ProjectALife.AudioWire = Wire

function Wire.on(name)
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" then return false end
    if lab.enabled("audiowire") ~= true then return false end
    if name == nil or name == "audiowire" then return true end
    return lab.enabled(name) == true
end

function Wire.roll()
    if type(Wire.adapters.random) == "function" then
        return math.max(0, math.min(0.999999, tonumber(Wire.adapters.random()) or 0))
    end
    if type(ZombRandFloat) == "function" then return ZombRandFloat(0, 1) end
    return 0.5
end

function Wire.chance(pct)
    return Wire.roll() * 100 < (tonumber(pct) or 0)
end

function Wire.nowMs()
    if type(Wire.adapters.nowMs) == "function" then return tonumber(Wire.adapters.nowMs()) or 0 end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Wire.hours()
    if type(Wire.adapters.hours) == "function" then return tonumber(Wire.adapters.hours()) or 0 end
    local hours = 0
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return tonumber(hours) or 0
end

function Wire.isClientRealm()
    if type(Wire.adapters.isClient) == "function" then return Wire.adapters.isClient() == true end
    return type(isClient) == "function" and isClient() == true
end

function Wire.mayRoll()
    return not Wire.isClientRealm()
end

function Wire.firstDays(hours)
    hours = tonumber(hours)
    if hours == nil then hours = Wire.hours() end
    return hours < Wire.n.firstDays * 24
end

function Wire.pick(bank, roll)
    local list = type(bank) == "string" and Wire.banks[bank] or bank
    if type(list) ~= "table" or #list == 0 then return nil end
    local index = 1 + math.floor((tonumber(roll) or Wire.roll()) * #list)
    if index > #list then index = #list end
    return list[index]
end

function Wire.screamPick(roll)
    local all = {}
    for _, name in ipairs(Wire.banks.screamFemale) do all[#all + 1] = name end
    for _, name in ipairs(Wire.banks.screamMale) do all[#all + 1] = name end
    return Wire.pick(all, roll)
end

function Wire.airRaidName(roll)
    if not Wire.on("audiowire_airraid") then return "PALWorldAirRaidSiren" end
    return Wire.pick("siren", roll)
end

function Wire.cueAllowed(name)
    if type(name) ~= "string" then return false end
    if Wire.vanillaCues[name] == true then return true end
    return string.sub(name, 1, 7) == "PALWire"
end

function Wire.townNear(x, y, radius)
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return false end
    if type(Wire.adapters.townNear) == "function" then return Wire.adapters.townNear(x, y, radius) == true end
    local regions = ProjectALife.TownRegions
    if regions == nil or type(regions.distanceToTown) ~= "function" then return true end
    local distance = regions.distanceToTown({ x = x, y = y })
    if distance == nil then return false end
    return distance <= (tonumber(radius) or Wire.n.townRadius)
end

function Wire.townGate(x, y)
    if not Wire.on("audiowire_towngate") then return true end
    return Wire.townNear(x, y, Wire.n.townRadius)
end

function Wire.townOnlyCue(name)
    return Wire.townOnly[tostring(name or "")] == true
end

function Wire.stamp(key, now, gap)
    local stamps = Wire.state.stamps
    local last = stamps[key]
    if last ~= nil and now >= last and now - last < gap then return false end
    stamps[key] = now
    return true
end

function Wire.ready(key, now, gap)
    local last = Wire.state.stamps[key]
    return last == nil or now < last or now - last >= gap
end

function Wire.nameHas(name, words)
    name = string.lower(tostring(name or ""))
    for _, word in ipairs(words) do
        if string.find(name, word, 1, true) ~= nil then return true end
    end
    return false
end

function Wire.isChurchName(name)
    return Wire.nameHas(name, { "church", "chapel", "cathedral" })
end

function Wire.isHomeRoom(name)
    return Wire.nameHas(name, Wire.homeRooms)
end

function Wire.policeScript(name)
    return Wire.nameHas(name, Wire.policeScripts)
end

function Wire.waterVerdict(hits, rings)
    local n = Wire.n.ocean
    return (tonumber(hits) or 0) >= n.hits and (tonumber(rings) or 0) >= n.rings
end

function Wire.forestVerdict(types)
    if type(types) ~= "table" then return false end
    for _, name in ipairs(types) do
        if Wire.forestTypes[tostring(name)] == true then return true end
    end
    return false
end

function Wire.heliBank(model)
    local text = string.lower(tostring(model or ""))
    if string.find(text, "blackhawk", 1, true) ~= nil then return "gau" end
    if text ~= "" then return "m240" end
    return nil
end

function Wire.heliCue(model, roll)
    if not Wire.on("audiowire_heli_guns") then return nil end
    local bank = Wire.heliBank(model)
    if bank == nil then return nil end
    return Wire.pick(bank, roll)
end

function Wire.gongDue(lastDay, day, roll)
    if not Wire.on("audiowire_numbers_gong") then return false end
    local n = Wire.n.numbers
    if lastDay ~= nil and day - lastDay < n.gongGapDays then return false end
    return (tonumber(roll) or Wire.roll()) * 100 < n.gongChancePct
end

function Wire.reservedChannel(channel)
    local freq = ProjectALife.RadioFreq
    if freq == nil or type(freq.reservedRow) ~= "function" then return false end
    local ok, row = pcall(freq.reservedRow, channel)
    return ok and row ~= nil
end

function Wire.numbersChannelOk(channel)
    return not Wire.reservedChannel(channel)
end

function Wire.sounds()
    local list, seen = {}, {}
    for _, bank in pairs(Wire.banks) do
        for _, name in ipairs(bank) do
            if string.sub(name, 1, 7) == "PALWire" and not seen[name] then
                seen[name] = true
                list[#list + 1] = name
            end
        end
    end
    local extra = { "PALWireNumbers", "PALWireGong", "PALWireCreatorTick", "PALWireCreatorScroll",
        "PALWireCreatorSelect", "PALWireCreatorSwitch", "PALWireTypeBurst", "PALWireTypeKey", "PALWireTypeBell" }
    for _, name in ipairs(extra) do
        if not seen[name] then
            seen[name] = true
            list[#list + 1] = name
        end
    end
    table.sort(list)
    return list
end

return Wire
