require "ProjectALife/Driving/ALifeVehicleProfiles"

ProjectALife = ProjectALife or {}
if ProjectALife.CarCrewMatch then return ProjectALife.CarCrewMatch end

local M = {
    data = {
        mixFor = { law = "law_strict", military = "military_strict", elite = "military_strict", crime = "beater", raider = "beater",
            gang = "beater", club = "beater", prison = "beater", federation = "military_strict" },
        mixes = {
            law_strict = { { "police", 1 } },
            military_strict = { { "military", 6 }, { "heavy", 2 } },
            beater = { { "civilian", 4 }, { "truck", 2 }, { "van", 2 } },
        },
        names = { raider = { "raider", "band" .. "it", "marauder", "looter" }, gang = { "gang", "kettle", "biker" }, crime = { "crime", "mob", "cartel" },
            prison = { "prison", "convict", "escape" } },
        area = {
            town = { law = 3, civilian = 3, family = 3, worker = 2, rescue = 1.5, default = 0.6 },
            highway = { civilian = 2, family = 2, worker = 2, crime = 1, raider = 1, gang = 1, default = 1 },
            military = { military = 6, elite = 4, federation = 2, default = 0.25 },
        },
        traffic = { perDay = 16, maxActive = 8, maxNear = 3, intervalHours = 0.5 },
    },
    trafficCache = nil,
    trafficBase = nil,
    metrics = { strictPicks = 0, areaRolls = 0, town = 0, highway = 0, military = 0, rural = 0 },
}
ProjectALife.CarCrewMatch = M

function M.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function M.install()
    local profiles = ProjectALife.VehicleProfiles
    if profiles == nil or type(profiles.mixes) ~= "table" then return false end
    for name, mix in pairs(M.data.mixes) do
        if profiles.mixes[name] == nil then profiles.mixes[name] = mix end
    end
    return true
end
M.install()

function M.blocOfFaction(factionId)
    local catalog, third = ProjectALife.Catalog, ProjectALife.Factions3
    local faction = catalog ~= nil and type(catalog.faction) == "function" and factionId ~= nil and catalog.faction(factionId) or nil
    if faction ~= nil and third ~= nil and type(third.blocOf) == "function" then
        local bloc = third.blocOf(faction)
        if type(bloc) == "string" and bloc ~= "" then return bloc end
    end
    local id = string.lower(tostring(factionId or ""))
    for bloc, words in pairs(M.data.names) do
        for _, word in ipairs(words) do
            if string.find(id, word, 1, true) ~= nil then return bloc end
        end
    end
    return nil
end

function M.mixFor(factionId, current)
    if not M.on("cars2_crew_match") then return current end
    local bloc = M.blocOfFaction(factionId)
    local strict = bloc ~= nil and M.data.mixFor[bloc] or nil
    if strict == nil and current == "law" then strict = "law_strict" end
    if strict == nil and current == "military" then strict = "military_strict" end
    if strict == nil then return current end
    M.install()
    M.metrics.strictPicks = M.metrics.strictPicks + 1
    return strict
end

function M.zoneKind(zone)
    local kind = tostring(zone:getType())
    local name = type(zone.getName) == "function" and tostring(zone:getName()) or ""
    if kind == "Military" or (kind == "ZombiesType" and name == "Army") then return "military" end
    if kind == "TownZone" or kind == "TrailerPark" then return "town" end
    if kind == "Nav" then return "highway" end
    return nil
end

function M.areaAt(x, y)
    if x == nil or y == nil or type(getWorld) ~= "function" then return "rural" end
    local found = "rural"
    local ok = pcall(function()
        local zones = getWorld():getMetaGrid():getZonesAt(math.floor(x), math.floor(y), 0)
        if zones == nil then return end
        for index = 0, zones:size() - 1 do
            local kind = M.zoneKind(zones:get(index))
            if kind == "military" then
                found = kind
                return
            end
            if kind == "town" then found = kind
            elseif kind == "highway" and found == "rural" then found = kind end
        end
    end)
    if not ok then return "rural" end
    return found
end

function M.weightFor(kind, bloc)
    local table_ = M.data.area[kind]
    if table_ == nil then return 1 end
    local value = bloc ~= nil and table_[bloc] or nil
    if value == nil then value = table_.default or 1 end
    return value
end

function M.areaRows(rows, point)
    if not M.on("cars2_traffic_mix") or type(rows) ~= "table" or type(point) ~= "table" then return rows end
    local kind = M.areaAt(point.x, point.y)
    M.metrics.areaRolls = M.metrics.areaRolls + 1
    M.metrics[kind] = (M.metrics[kind] or 0) + 1
    if kind == "rural" then return rows end
    local out = {}
    for _, row in ipairs(rows) do
        local faction = row.faction
        local bloc = faction ~= nil and M.blocOfFaction(faction.id) or nil
        out[#out + 1] = { faction = faction, weight = (tonumber(row.weight) or 0) * M.weightFor(kind, bloc) }
    end
    return out
end

function M.trafficScaled(caps)
    local options = ProjectALife.Options
    if options == nil or type(options.carTrafficCount) ~= "function" then return caps end
    local out = {}
    for key, value in pairs(caps) do out[key] = value end
    for _, key in ipairs({ "perDay", "maxActive", "maxNear" }) do
        if type(out[key]) == "number" then out[key] = options.carTrafficCount(out[key]) end
    end
    if type(options.carCap) == "function" and type(out.maxActive) == "number" then out.maxActive = options.carCap("real", out.maxActive) end
    if type(options.carTrafficInterval) == "function" and type(out.intervalHours) == "number" then
        out.intervalHours = options.carTrafficInterval(out.intervalHours)
    end
    return out
end

function M.traffic(base)
    if type(base) ~= "table" then return base end
    if not M.on("cars2_traffic_mix") then return M.trafficScaled(base) end
    if M.trafficCache == nil or M.trafficBase ~= base then
        local out = {}
        for key, value in pairs(base) do out[key] = value end
        for key, value in pairs(M.data.traffic) do out[key] = value end
        M.trafficCache, M.trafficBase = out, base
    end
    return M.trafficScaled(M.trafficCache)
end

function M.qaLine()
    local m = M.metrics
    return "[ALIFE-QA] CarCrewMatch: match=" .. tostring(M.on("cars2_crew_match")) .. " mix=" .. tostring(M.on("cars2_traffic_mix"))
        .. " strict=" .. m.strictPicks .. " areaRolls=" .. m.areaRolls .. " town=" .. m.town .. " highway=" .. m.highway
        .. " military=" .. m.military .. " rural=" .. m.rural
end

return M
