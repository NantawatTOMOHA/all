require "ProjectALife/Records/ALifeCatalog"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Experimental/ALifeTestLabData"
require "ProjectALife/Experimental/ALifeTestLab"
require "ProjectALife/Experimental/ALifeTestFacData"
require "ProjectALife/Admin/ALifeSpawnPlan"

ProjectALife = ProjectALife or {}

local Catalog = ProjectALife.Catalog
local Lab = ProjectALife.TestLab
local Data = ProjectALife.TestFacData
local Fac = { data = Data, place = Data.defaultPlace, metrics = { spawned = 0, refused = 0 } }
ProjectALife.TestFac = Fac

function Fac.enabled()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(Data.row) == true
end

function Fac.active()
    return Fac.enabled() and Lab.devBuild()
end

function Fac.factionId(key)
    return Lab.factionId(key)
end

function Fac.spec(key)
    for _, spec in ipairs(Data.specs) do
        if spec.key == key then return spec end
    end
    return nil
end

function Fac.isFacId(id)
    if type(id) ~= "string" then return false end
    for _, spec in ipairs(Data.specs) do
        if Lab.factionId(spec.key) == id or string.sub(id, 1, #Lab.factionId(spec.key) + 1) == Lab.factionId(spec.key) .. "_" then
            return true
        end
    end
    return false
end

function Fac.profileIds(key)
    local spec = Fac.spec(key)
    local ids = {}
    if spec == nil then return ids end
    for index = 1, #spec.members do ids[#ids + 1] = Lab.profileId(spec.key, index) end
    return ids
end

function Fac.placeOf(id)
    for _, place in ipairs(Data.places) do
        if place.id == id then return place end
    end
    return nil
end

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = copy(item) end
    return result
end

function Fac.enrich(loaded)
    if not Fac.active() or type(loaded) ~= "table" or type(loaded.factions) ~= "table" then return false end
    if loaded.factions[Lab.factionId(Data.specs[1].key)] ~= nil then return true end
    for _, spec in ipairs(Data.specs) do
        local source = loaded.factions[spec.base]
        if source ~= nil then
            local faction = Lab.buildFaction(spec, source, spec.versus, Data)
            for _, other in ipairs(ProjectALife.TestLabData.specs) do
                faction.relations[Lab.factionId(other.key)] = "neutral"
            end
            local profiles = {}
            for index, row in ipairs(spec.members) do
                local profile = Lab.buildProfile(spec, faction, row, index, loaded, Data)
                if profile ~= nil then profiles[#profiles + 1] = profile end
            end
            if #profiles == #spec.members then
                loaded.factions[faction.id] = faction
                loaded.factionOrder[#loaded.factionOrder + 1] = faction
                for _, profile in ipairs(profiles) do
                    loaded.npcs[profile.id] = profile
                    loaded.npcOrder[#loaded.npcOrder + 1] = profile
                end
            end
        end
    end
    return true
end

function Fac.install()
    if Fac.installed or not Fac.active() then return false end
    for _, name in ipairs({ "load", "loadFromText" }) do
        local original = Catalog[name]
        Catalog[name] = function(a, b)
            local loaded, reason = original(a, b)
            if loaded ~= nil then Fac.enrich(loaded) end
            return loaded, reason
        end
    end
    if Catalog.current ~= nil then Fac.enrich(Catalog.current) end
    Fac.installed = true
    return true
end

function Fac.roster(key)
    local roster = {}
    for _, id in ipairs(Fac.profileIds(key)) do roster[#roster + 1] = { id = id, count = 1 } end
    return roster
end

function Fac.spawnSpec(key, placeId, target)
    local spec = Fac.spec(key)
    local plan = ProjectALife.SpawnPlan
    if spec == nil or plan == nil then return nil end
    local result = plan.defaultSpec()
    result.kind, result.roster, result.count = "roster", Fac.roster(key), #spec.members
    result.stance, result.mode = "profile", spec.mode or "patrol"
    local place = Fac.placeOf(placeId) or Fac.placeOf(Data.defaultPlace)
    if place.id == "cursor" and type(target) == "table" then
        result.where, result.x, result.y, result.z = "coords", target.x, target.y, target.z or 0
    else
        result.where, result.distance, result.heading = "player", place.distance, "ahead"
    end
    return plan.normalize(result)
end

function Fac.presetId(key)
    return "testfac_" .. key
end

function Fac.registerPresets()
    local plan = ProjectALife.SpawnPlan
    if plan == nil or type(plan.QUICK) ~= "table" then return 0 end
    local added = 0
    for _, spec in ipairs(Data.specs) do
        local id = Fac.presetId(spec.key)
        local known = false
        for _, row in ipairs(plan.QUICK) do
            if row.id == id then known = true end
        end
        if not known then
            local key = spec.key
            plan.QUICK[#plan.QUICK + 1] = {
                id = id, label = spec.name, tip = spec.about,
                make = function(target)
                    local made = Fac.spawnSpec(key, Fac.place, nil)
                    for field, value in pairs(made) do target[field] = value end
                    target.adv = {}
                end,
            }
            added = added + 1
        end
    end
    return added
end

if Fac.active() then
    Fac.install()
    Fac.registerPresets()
end

if type(Events) == "table" then
    if Events.OnGameBoot ~= nil then Events.OnGameBoot.Add(Fac.install) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Fac.install) end
end

return Fac
