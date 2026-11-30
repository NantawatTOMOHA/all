require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}
if ProjectALife.VehicleProfiles ~= nil then return ProjectALife.VehicleProfiles end

local P = {
    entries = {},
    byId = {},
    pools = {},
    scriptCount = -1,
    scanned = false,
    metrics = { scans = 0, scripts = 0, eligible = 0, rejected = 0, modded = 0, picks = 0, fallbacks = 0, guarded = 0,
        police = 0, fire = 0, ems = 0, military = 0, heavy = 0, civilian = 0, van = 0, truck = 0, utility = 0 },
    limits = { compact = 4.0, standard = 5.2, long = 6.4, sceneLength = 6.4, barrierLength = 8.6 },
    reasons = {},
    words = {
        reserved = { "heli", "blackhawk", "alife", "boat", "plane", "aircraft", "airplane", "drone" },
        wreck = { "burnt", "smashed", "burned", "destroyed" },
        trailer = { "trailer", "container", "semitrailer", "lowbed", "isobox" },
        utility = { "tractor", "golf", "clubcar", "sweeper", "cf8000", "forklift", "mower", "ford8n" },
        camper = { "camper", "motorhome", "caravanhome", "trailerhome" },
        cart = { "clubman", "golfcart", "buggy" },
        ems = { "ambulance", "paramedic", "medic" },
        emsEnd = { "med", "ems" },
        fire = { "firetruck", "pumper", "ladder", "lightsfire", "pierce", "fireengine", "frtr" },
        fireEnd = { "fd", "fdchief", "kyfd" },
        police = { "police", "sheriff", "interceptor", "swat", "unmarked", "lightspolice", "lightsranger", "lightsairport", "cvpi", "fordfalconps", "mustangssp" },
        policeEnd = { "pd", "pdu", "so", "sup", "ksp", "kspst", "kspcol", "fbi", "prison", "airport", "security", "pdunmarked" },
        military = { "army", "military", "amgeneral", "oshkosh", "cucv", "humvee", "hmmwv", "bushmaster", "usmc", "ferret",
            "m577", "m540", "m113", "lav300", "apc", "camo" },
        armoured = { "bushmaster", "lav300", "m577", "m540", "m113", "ferret", "apc", "armor", "armour", "tank" },
        taxi = { "taxi" },
        truck = { "f700", "bus", "box", "stepvan", "wrecker", "flatbed", "m35", "m49", "m50", "m62", "m911", "m923", "bank" },
        van = { "van", "e150", "type2", "shuttle", "caravan" },
    },
    vanilla = { CarNormal = true, CarStationWagon = true, CarStationWagon2 = true, CarTaxi = true, CarTaxi2 = true,
        CarLights = true, CarLightsPolice = true, CarLightsRanger = true, PickUpTruck = true, PickUpVan = true, SUV = true,
        OffRoad = true, SmallCar = true, SmallCar02 = true, ModernCar = true, ModernCar02 = true, Van = true, VanSpecial = true,
        VanAmbulance = true, StepVan = true, PickUpTruck_Camo = true, PickUpVan_Camo = true, PickUpTruckLightsFire = true,
        PickUpVanLightsFire = true, PickUpTruckLightsRanger = true, PickUpVanLightsRanger = true, PickUpVanLightsPolice = true,
        PickUpTruckMccoy = true, PickUpVanMccoy = true, VanRadio = true, StepVan_Heralds = true, StepVan_Scarlet = true,
        StepVan_Lundys = true },
    mixes = {
        law = { { "police", 8 }, { "civilian", 1 } },
        military = { { "military", 6 }, { "heavy", 2 }, { "truck", 1 } },
        elite = { { "military", 8 }, { "heavy", 1 } },
        fire = { { "fire", 8 }, { "truck", 1 } },
        ems = { { "ems", 8 }, { "van", 1 } },
        rescue = { { "ems", 3 }, { "fire", 3 }, { "civilian", 2 } },
        worker = { { "truck", 3 }, { "van", 3 }, { "civilian", 2 } },
        civilian = { { "civilian", 6 }, { "van", 2 } },
        default = { { "civilian", 5 }, { "van", 2 }, { "truck", 1 } },
    },
    blocMix = { law = "law", military = "military", elite = "elite", rescue = "rescue", worker = "worker",
        family = "civilian", civilian = "civilian" },
    -- The stock military car for NPC crews: a plain green four-seat 4x4. It stands in for the base
    -- game's two camouflage pickups; military vehicles added by other mods are left as they are.
    standard = { military = { script = "Base.SUV", color = { h = 0.33, s = 0.6, v = 0.35 },
        replaces = { PickUpTruck_Camo = true, PickUpVan_Camo = true } } },
}
ProjectALife.VehicleProfiles = P

function P.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function P.discoveryOn() return P.on("vehcompat_discovery") end

function P.poolsOn() return P.on("vehcompat_discovery") and P.on("vehcompat_pools") end

function P.capsOn() return P.on("ki5_vehicle_compat") end

function P.lightbarPolice(script)
    local profile = P.profile(script)
    if profile == nil and P.capsOn() then return true end
    return type(profile) == "table" and type(profile.pools) == "table" and profile.pools.police == true
end

function P.has(text, list)
    for index = 1, #list do
        if string.find(text, list[index], 1, true) ~= nil then return true end
    end
    return false
end

function P.ends(text, list)
    for index = 1, #list do
        local word = list[index]
        if #text >= #word and string.sub(text, -#word) == word then return true end
    end
    return false
end

function P.full(id)
    local name = string.lower(tostring(id or ""))
    local dot = string.find(name, ".", 1, true)
    if dot ~= nil then name = string.sub(name, dot + 1) end
    return name
end

function P.stem(full)
    local stem = string.gsub(full, "%d+$", "")
    return stem
end

function P.sizeClass(length)
    local value = tonumber(length)
    if value == nil then return "standard" end
    local limits = P.limits
    if value < limits.compact then return "compact" end
    if value < limits.standard then return "standard" end
    if value < limits.long then return "long" end
    return "heavy"
end

function P.roleOf(full, stem, raw)
    local words = P.words
    if P.has(full, words.ems) or P.ends(stem, words.emsEnd) then return "ems" end
    if P.has(full, words.fire) or P.ends(stem, words.fireEnd) then return "fire" end
    if P.has(full, words.taxi) then return "taxi" end
    local ranger = P.ends(stem, { "ranger" }) and not P.ends(stem, { "fordranger" })
    if P.has(full, words.police) or P.ends(stem, words.policeEnd) or ranger then return "police" end
    if P.has(full, words.military) or string.find(full, "m%d%d%d") ~= nil then return "military" end
    return "civilian"
end

function P.classify(raw)
    local words = P.words
    local full = P.full(raw.id)
    local stem = P.stem(full)
    local profile = { id = tostring(raw.id), seats = tonumber(raw.passengers) or 0, length = tonumber(raw.length),
        trunk = raw.trunk == true, engine = raw.hasEngine ~= false, siren = raw.siren == true, pools = {} }
    profile.size = P.sizeClass(profile.length)
    profile.driver = profile.seats >= 1
    profile.key = profile.engine and raw.gas ~= false
    profile.vanilla = P.vanilla[string.sub(tostring(raw.id), (string.find(tostring(raw.id), ".", 1, true) or 0) + 1)] == true
    local reason
    if P.has(full, words.reserved) then reason = "reserved"
    elseif P.has(full, words.wreck) or (string.find(full, "wreck", 1, true) ~= nil and string.find(full, "wrecker", 1, true) == nil) then
        reason = "wreck"
    elseif P.has(full, words.trailer) or string.sub(full, 1, 5) == "trail" then reason = "trailer"
    elseif not profile.driver then reason = "no_driver_seat"
    elseif not profile.engine then reason = "no_engine"
    elseif P.capsOn() and tonumber(raw.wheels) ~= nil and tonumber(raw.wheels) < 2 then reason = "no_wheels"
    end
    profile.trailer = reason == "trailer" or (not profile.engine and not profile.driver)
    if reason ~= nil then
        profile.ok = false
        profile.reason = reason
        return profile
    end
    profile.ok = true
    local role = P.roleOf(full, stem, raw)
    if role == "civilian" and profile.siren and not profile.vanilla and not P.has(full, words.truck) and P.capsOn() then
        role = "police"
    end
    profile.role = role
    profile.armoured = P.has(full, words.armoured)
    profile.heavy = profile.size == "heavy"
    profile.camper = P.has(full, words.camper)
    profile.utility = P.has(full, words.utility) or profile.camper
        or (P.capsOn() and P.has(full, words.cart))
    local pools = profile.pools
    if profile.utility then
        pools.utility = true
        return profile
    end
    if role == "ems" or role == "fire" or role == "police" then
        pools[role] = true
    elseif role == "military" then
        if profile.armoured or profile.heavy then pools.heavy = true else pools.military = true end
    else
        if profile.heavy or P.has(full, words.truck) then pools.truck = true
        elseif P.has(full, words.van) then pools.van = true
        else pools.civilian = true end
    end
    if pools.civilian or pools.van or pools.truck then
        pools.wreck = true
        pools.barrier = true
    end
    if role == "taxi" then pools.civilian = true end
    return profile
end

function P.readInto(script, raw)
    raw.id = script:getFullName()
    raw.passengers = script:getPassengerCount()
    if type(script.getWheelCount) == "function" then raw.wheels = script:getWheelCount() end
    if type(script.getPartById) == "function" then
        raw.hasEngine = script:getPartById("Engine") ~= nil
        raw.gas = script:getPartById("GasTank") ~= nil
        raw.trunk = script:getPartById("TruckBed") ~= nil or script:getPartById("TrunkDoor") ~= nil
    end
    if type(script.getExtents) == "function" then
        local extents = script:getExtents()
        if extents ~= nil then raw.length = extents:z() end
    end
    if type(script.getHasSiren) == "function" then raw.siren = script:getHasSiren() == true end
end

function P.build(raws)
    local entries, byId, pools = {}, {}, {}
    local metrics = P.metrics
    metrics.scripts, metrics.eligible, metrics.rejected, metrics.modded = 0, 0, 0, 0
    for _, name in ipairs({ "police", "fire", "ems", "military", "heavy", "civilian", "van", "truck", "utility" }) do
        metrics[name] = 0
    end
    P.reasons = {}
    for _, raw in ipairs(raws) do
        local profile = P.classify(raw)
        metrics.scripts = metrics.scripts + 1
        byId[profile.id] = profile
        if profile.ok then
            entries[#entries + 1] = profile
            metrics.eligible = metrics.eligible + 1
            if not profile.vanilla then metrics.modded = metrics.modded + 1 end
            for pool in pairs(profile.pools) do
                pools[pool] = pools[pool] or {}
                pools[pool][#pools[pool] + 1] = profile
                if metrics[pool] ~= nil then metrics[pool] = metrics[pool] + 1 end
            end
        else
            metrics.rejected = metrics.rejected + 1
            P.reasons[profile.reason] = (P.reasons[profile.reason] or 0) + 1
        end
    end
    local function byName(a, b) return a.id < b.id end
    table.sort(entries, byName)
    for _, list in pairs(pools) do table.sort(list, byName) end
    P.entries, P.byId, P.pools = entries, byId, pools
    P.scanned = true
    metrics.scans = metrics.scans + 1
    return entries
end

function P.scriptList()
    if type(getScriptManager) ~= "function" then return nil end
    local manager = getScriptManager()
    if manager == nil or type(manager.getAllVehicleScripts) ~= "function" then return nil end
    return manager:getAllVehicleScripts()
end

function P.scan(force)
    if not P.discoveryOn() then return false end
    local list = P.scriptList()
    if list == nil then return false end
    local count = list:size()
    if P.scanned and not force and count == P.scriptCount then return true end
    local raws = {}
    for index = 0, count - 1 do
        local script = list:get(index)
        if script ~= nil then
            local raw = {}
            local read = pcall(P.readInto, script, raw)
            if read and raw.id ~= nil then raws[#raws + 1] = raw end
        end
    end
    P.scriptCount = count
    P.build(raws)
    P.announce()
    return true
end

function P.ensure()
    if not P.discoveryOn() then return false end
    if P.scanned and P.scriptCount >= 0 then return true end
    return P.scan(false)
end

function P.announce()
    local gate = ProjectALife.LogGate
    if gate ~= nil and type(gate.admit) == "function" and not gate.admit("vehcompat_scan", 600000) then return end
    local m = P.metrics
    print("[ALIFE-VEH] scanned=" .. m.scripts .. " usable=" .. m.eligible .. " refused=" .. m.rejected .. " modded=" .. m.modded
        .. " police=" .. m.police .. " fire=" .. m.fire .. " ems=" .. m.ems .. " military=" .. m.military .. " heavy=" .. m.heavy
        .. " civilian=" .. m.civilian .. " van=" .. m.van .. " truck=" .. m.truck .. " utility=" .. m.utility)
    local shown, parts = 0, {}
    for _, profile in ipairs(P.entries) do
        if not profile.vanilla and shown < 24 then
            local names = {}
            for pool in pairs(profile.pools) do names[#names + 1] = pool end
            table.sort(names)
            parts[#parts + 1] = profile.id .. ">" .. table.concat(names, "+")
            shown = shown + 1
        end
    end
    if shown > 0 then
        print("[ALIFE-VEH] recognised " .. shown .. " of " .. m.modded .. " non-vanilla: " .. table.concat(parts, " "))
    end
end

function P.profile(id)
    if not P.ensure() then return nil end
    return P.byId[tostring(id or "")]
end

function P.refusal(id)
    local profile = P.profile(id)
    if profile == nil or profile.ok then return nil end
    P.metrics.guarded = P.metrics.guarded + 1
    return profile.reason
end

function P.lengthOf(id)
    local profile = P.profile(id)
    return profile ~= nil and profile.length or nil
end

-- The stock vehicle that stands in for a picked script, or nil when the pick is used as it is.
function P.standardFor(picked, pool)
    local row = P.standard[tostring(pool or "")]
    if row == nil or picked == nil then return nil end
    local id = tostring(picked)
    local name = string.sub(id, (string.find(id, ".", 1, true) or 0) + 1)
    if row.replaces[name] ~= true then return nil end
    local profile = P.byId[row.script]
    if profile == nil or profile.ok ~= true then return nil end
    return row, profile
end

function P.pick(pool, seed, opts)
    if not P.poolsOn() or not P.ensure() then return nil end
    local list = P.pools[tostring(pool or "")]
    if list == nil then return nil end
    opts = opts or {}
    local minSeats = tonumber(opts.minSeats) or 0
    local maxLength = tonumber(opts.maxLength)
    local chosen = {}
    for index = 1, #list do
        local profile = list[index]
        local _, stand = P.standardFor(profile.id, pool)
        local fits = (stand or profile).seats >= minSeats
        if fits and maxLength ~= nil and profile.length ~= nil and profile.length > maxLength then fits = false end
        if fits and opts.exclude ~= nil and opts.exclude[profile.id] then fits = false end
        if fits then chosen[#chosen + 1] = profile end
    end
    if #chosen == 0 then return nil end
    local number = math.floor(math.abs(tonumber(seed) or 0))
    P.metrics.picks = P.metrics.picks + 1
    return chosen[number % #chosen + 1].id
end

function P.blocOfFaction(factionId)
    local id = string.lower(tostring(factionId or ""))
    if id == "" then return "default" end
    if string.find(id, "fire", 1, true) ~= nil then return "fire" end
    if string.find(id, "ems", 1, true) ~= nil or string.find(id, "hospital", 1, true) ~= nil
            or string.find(id, "red_cross", 1, true) ~= nil then
        return "ems"
    end
    local catalog = ProjectALife.Catalog
    local third = ProjectALife.Factions3
    local faction = catalog ~= nil and type(catalog.faction) == "function" and catalog.faction(factionId) or nil
    if faction ~= nil and third ~= nil and type(third.blocOf) == "function" then
        local bloc = third.blocOf(faction)
        if bloc ~= nil and P.blocMix[bloc] ~= nil then return P.blocMix[bloc] end
    end
    if string.find(id, "police", 1, true) ~= nil or string.find(id, "sheriff", 1, true) ~= nil
            or string.find(id, "law", 1, true) ~= nil then
        return "law"
    end
    if string.find(id, "guard", 1, true) ~= nil or string.find(id, "army", 1, true) ~= nil
            or string.find(id, "sf_", 1, true) ~= nil or string.find(id, "cordon", 1, true) ~= nil then
        return "military"
    end
    return "default"
end

function P.pickMix(mixName, seed, opts)
    local mix = P.mixes[mixName] or P.mixes.default
    local total = 0
    for _, row in ipairs(mix) do total = total + row[2] end
    local number = math.floor(math.abs(tonumber(seed) or 0))
    local needle = number % total
    local first = 1
    for index, row in ipairs(mix) do
        if needle < row[2] then first = index break end
        needle = needle - row[2]
    end
    for step = 0, #mix - 1 do
        local row = mix[(first - 1 + step) % #mix + 1]
        local picked = P.pick(row[1], math.floor(number / total), opts)
        if picked ~= nil then return picked, row[1] end
    end
    if opts ~= nil and (tonumber(opts.minSeats) or 0) > 4 then
        for _, name in ipairs({ "van", "truck", "heavy" }) do
            local picked = P.pick(name, number, opts)
            if picked ~= nil then return picked, name end
        end
    end
    return nil
end

function P.forFaction(factionId, seed, opts)
    if not P.poolsOn() then return nil end
    local mixName = P.blocOfFaction(factionId)
    local match = ProjectALife.CarCrewMatch
    if match ~= nil and type(match.mixFor) == "function" then mixName = match.mixFor(factionId, mixName) end
    local picked, pool = P.pickMix(mixName, seed, opts)
    if picked == nil then P.metrics.fallbacks = P.metrics.fallbacks + 1 end
    local standard = P.standardFor(picked, pool)
    if standard ~= nil then return standard.script, pool, standard.color end
    return picked, pool
end

function P.blockadeMode()
    if not P.on("blockade_vehicle_mode") then return 1 end
    local options = ProjectALife.Options
    if options == nil or type(options.choice) ~= "function" then return 1 end
    return options.choice("Blockade_Vehicles", nil, 3)
end

function P.sceneVehicle(seed, kind, factionId, index)
    if not P.poolsOn() then return nil end
    local opts = { maxLength = P.limits.sceneLength }
    local number = math.floor(math.abs(tonumber(seed) or 0)) + math.max(0, (tonumber(index) or 1) - 1)
    local picked
    if kind == "blockade" then
        local bloc = P.blocOfFaction(factionId)
        local mode = P.blockadeMode()
        if mode == 2 then bloc = "law" elseif mode == 3 then bloc = "civilian" end
        opts.maxLength = P.limits.barrierLength
        if bloc == "law" then
            picked = P.pick("police", number, opts)
        elseif bloc == "military" or bloc == "elite" then
            picked = P.pick(number % 3 == 0 and "heavy" or "military", number, opts) or P.pick("military", number, opts)
        end
        picked = picked or P.pick("barrier", number, opts)
    else
        picked = P.pick("wreck", number, opts)
    end
    if picked == nil then P.metrics.fallbacks = P.metrics.fallbacks + 1 end
    return picked
end

function P.qaLine()
    local m = P.metrics
    local reasons = {}
    for reason, count in pairs(P.reasons) do reasons[#reasons + 1] = reason .. "=" .. count end
    table.sort(reasons)
    return "[ALIFE-QA] VehicleProfiles: scripts=" .. m.scripts .. " usable=" .. m.eligible .. " refused=" .. m.rejected
        .. " modded=" .. m.modded .. " police=" .. m.police .. " fire=" .. m.fire .. " ems=" .. m.ems .. " military=" .. m.military
        .. " heavy=" .. m.heavy .. " civilian=" .. m.civilian .. " van=" .. m.van .. " truck=" .. m.truck .. " utility=" .. m.utility
        .. " picks=" .. m.picks .. " fallbacks=" .. m.fallbacks .. " guarded=" .. m.guarded
        .. " why{" .. table.concat(reasons, ",") .. "}"
end

return P
