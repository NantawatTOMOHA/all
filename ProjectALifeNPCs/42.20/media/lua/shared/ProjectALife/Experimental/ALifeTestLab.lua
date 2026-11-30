require "ProjectALife/Records/ALifeCatalog"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Experimental/ALifeTestLabData"

local Catalog = ProjectALife.Catalog
local Data = ProjectALife.TestLabData
local Lab = { data = Data, devIds = { ProjectALifeDevBuildUI2 = true, ProjectALifeDevBuild2 = true, ProjectALifeDevBuild = true } }
ProjectALife.TestLab = Lab

function Lab.enabled()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("factest_lab") == true
end

function Lab.devBuild()
    return Lab.devIds[Catalog.MOD_ID] == true
end

function Lab.active()
    return Lab.enabled() and Lab.devBuild()
end

function Lab.isTestId(id)
    return type(id) == "string" and string.sub(id, 1, #Data.prefix) == Data.prefix
end

function Lab.factionId(key)
    return Data.prefix .. tostring(key)
end

function Lab.profileId(key, index)
    return Data.prefix .. tostring(key) .. "_" .. tostring(index)
end

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = copy(item) end
    return result
end

function Lab.buildFaction(spec, source, versus, data)
    data = data or Data
    local faction = copy(source)
    faction.id = Lab.factionId(spec.key)
    faction.test = true
    faction.general = { name = spec.name, category = data.category, description = spec.about }
    local relations = type(faction.relations) == "table" and faction.relations or {}
    relations.player = spec.player
    relations.bloc = spec.bloc
    for _, other in ipairs(data.specs) do
        if other.key ~= spec.key then relations[Lab.factionId(other.key)] = "neutral" end
    end
    if versus ~= nil then relations[Lab.factionId(versus)] = "hostile" end
    faction.relations = relations
    local spawn = copy(type(source.spawn) == "table" and source.spawn or {})
    for key, value in pairs(data.defaults.spawn) do spawn[key] = value end
    for key, value in pairs(spec.spawn) do spawn[key] = value end
    spawn.hiddenFromSpawn = nil
    spawn.visitorOnly = nil
    faction.spawn = spawn
    faction.support = copy(spec.support)
    local habits = type(faction.memberModules) == "table" and faction.memberModules or {}
    for key, value in pairs(spec.habits) do habits[key] = value end
    faction.memberModules = habits
    return faction
end

function Lab.buildProfile(spec, faction, row, index, loaded, data)
    data = data or Data
    local kit = data.members[row[1]]
    local source = loaded.npcs[kit.src]
    if source == nil then return nil end
    local profile = copy(source)
    profile.id = Lab.profileId(spec.key, index)
    profile.test = true
    profile.shippedProgression = false
    profile.general.faction = faction.id
    profile.general.name = row[2]
    profile.general.spawnWeight = 1
    if kit.main ~= nil then
        profile.weapons.primary = kit.main
        profile.weapons.secondary = "none"
        profile.ammo.primary = kit.rounds or profile.ammo.primary or data.defaults.memberRounds
        profile.ammo.secondary = 0
        if kit.ammoStyle ~= nil then profile.general.ammoMode = kit.ammoStyle end
        if kit.mags ~= nil then
            profile.general.primaryMagazines = kit.mags
        elseif profile.general.primaryMagazines == nil or profile.general.primaryMagazines < 1 then
            profile.general.primaryMagazines = data.defaults.memberMags
        end
        if kit.attach ~= nil then profile.weaponAttachments = copy(kit.attach) end
    elseif kit.bare == true then
        profile.weapons.primary = "none"
        profile.weapons.secondary = "none"
        profile.ammo.primary = 0
        profile.ammo.secondary = 0
        profile.general.primaryMagazines = 0
    end
    if kit.melee ~= nil then profile.weapons.melee = kit.melee end
    if kit.health ~= nil then profile.general.healthHP = kit.health end
    if kit.reduction ~= nil then profile.general.damageReduction = kit.reduction end
    if kit.clothing ~= nil then
        profile.clothing = copy(kit.clothing)
        profile.outfitA = copy(kit.clothing)
        profile.outfitB, profile.outfitC, profile.outfitD, profile.outfitE, profile.outfitF = nil, nil, nil, nil, nil
        profile.outfitEnabled = { A = true, B = false, C = false, D = false, E = false, F = false }
        profile.outfitSeason = { A = "random" }
    end
    profile.general.supportCaller = row.caller == true
    local overrides = type(profile.moduleOverrides) == "table" and profile.moduleOverrides or {}
    for key, value in pairs(spec.habits) do overrides[key] = value end
    profile.moduleOverrides = overrides
    return profile
end

function Lab.enrich(loaded)
    if not Lab.active() or type(loaded) ~= "table" or type(loaded.factions) ~= "table" then return false end
    if loaded.testLabEnriched == true then return true end
    loaded.testLabEnriched = true
    for _, spec in ipairs(Data.specs) do
        local source = loaded.factions[spec.base]
        if source ~= nil then
            local faction = Lab.buildFaction(spec, source, spec.versus)
            local profiles = {}
            for index, row in ipairs(spec.members) do
                local profile = Lab.buildProfile(spec, faction, row, index, loaded)
                if profile ~= nil then profiles[#profiles + 1] = profile end
            end
            if #profiles > 0 then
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

function Lab.install()
    if Lab.installed or not Lab.active() then return false end
    for _, name in ipairs({ "load", "loadFromText" }) do
        local original = Catalog[name]
        Catalog[name] = function(a, b)
            local loaded, reason = original(a, b)
            if loaded ~= nil then Lab.enrich(loaded); Catalog.keepCustom(loaded, Lab.isTestId) end
            return loaded, reason
        end
    end
    if Catalog.current ~= nil then Lab.enrich(Catalog.current); Catalog.keepCustom(Catalog.current, Lab.isTestId) end
    Lab.installed = true
    return true
end

Lab.install()

if type(Events) == "table" then
    if Events.OnGameBoot ~= nil then Events.OnGameBoot.Add(Lab.install) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Lab.install) end
end

return Lab
