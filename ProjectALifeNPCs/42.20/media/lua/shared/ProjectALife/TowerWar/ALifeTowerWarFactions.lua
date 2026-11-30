require "ProjectALife/Records/ALifeCatalog"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeOptions"
require "ProjectALife/TowerWar/ALifeTowerWarData"
require "ProjectALife/TowerWar/ALifeTowerWarEdge"
require "ProjectALife/TowerWar/ALifeTowerWarLooks"

local Catalog = ProjectALife.Catalog
local Data = ProjectALife.TowerWarData
local Factions = { data = Data, devIds = { ProjectALifeDevBuildUI2 = true, ProjectALifeDevBuild2 = true, ProjectALifeDevBuild = true } }
ProjectALife.TowerWarFactions = Factions

function Factions.enabled()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("towerwar_master") == true
        and experiments.enabled("towerwar_factions") == true
end

Factions.releaseIds = { ProjectALifeNPCs = true, ProjectALifeReconstructed = true }

function Factions.devBuild()
    if Factions.devIds[Catalog.MOD_ID] == true then return true end
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("towerlook_release_ids") == true and Factions.releaseIds[Catalog.MOD_ID] == true
end

function Factions.active()
    return Factions.enabled() and Factions.devBuild()
end

function Factions.isTowerId(id)
    return Data.isTowerId(id)
end

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = copy(item) end
    return result
end
Factions.copy = copy

function Factions.buildFaction(spec, source)
    local faction = copy(source)
    faction.id = Data.factionId(spec.key)
    faction.general = { name = spec.name, category = Data.category, description = spec.about }
    local relations = type(faction.relations) == "table" and faction.relations or {}
    relations.player = "hostile"
    relations.bloc = spec.bloc
    for _, other in ipairs(Data.specs) do
        if other.key ~= spec.key then relations[Data.factionId(other.key)] = "hostile" end
    end
    faction.relations = relations
    local spawn = copy(type(source.spawn) == "table" and source.spawn or {})
    for key, value in pairs(Data.defaults.spawn) do spawn[key] = value end
    spawn.program = "guard"
    spawn.programPool = "guard"
    spawn.encounterPool = "roamer"
    spawn.fewest = 3
    spawn.most = spec.role == "raider" and 8 or 5
    spawn.hiddenFromSpawn = nil
    spawn.visitorOnly = nil
    faction.spawn = spawn
    faction.support = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" }
    local habits = type(faction.memberModules) == "table" and faction.memberModules or {}
    for key, value in pairs(spec.habits) do habits[key] = value end
    for key, value in pairs(Data.formations[spec.formation] or {}) do habits[key] = value end
    faction.memberModules = habits
    local looks = ProjectALife.TowerWarLooks
    if looks ~= nil and looks.active() then
        for _, section in ipairs({ "outfitA", "outfitB", "outfitC", "outfitD", "tintA", "tintB", "tintC", "tintD", "outfitSeason", "outfitNames" }) do
            faction[section] = nil
        end
        local row = looks.factions[spec.key]
        if row ~= nil then faction.general.description = row.about end
    end
    return faction
end

function Factions.looksOn()
    local looks = ProjectALife.TowerWarLooks
    return looks ~= nil and looks.active() and true or false
end

function Factions.wanted(spec)
    local looks = ProjectALife.TowerWarLooks
    if looks == nil or not looks.late() then return true end
    return looks.inSix(spec.key)
end

function Factions.baseFaction(loaded, spec)
    local source = loaded.factions[spec.base]
    if source ~= nil or not Factions.looksOn() then return source end
    local shipped = Catalog.shipped
    if type(shipped) == "table" and type(shipped.factions) == "table" and shipped.factions[spec.base] ~= nil then
        return shipped.factions[spec.base]
    end
    for _, other in ipairs(Data.specs) do
        if loaded.factions[other.base] ~= nil then return loaded.factions[other.base] end
    end
    return nil
end

function Factions.rows(spec)
    local looks = ProjectALife.TowerWarLooks
    if Factions.looksOn() and looks.presets(spec.key) ~= nil then return looks.presets(spec.key) end
    return spec.members
end

function Factions.buildLook(spec, faction, index)
    local looks = ProjectALife.TowerWarLooks
    local profile = looks.profile(spec, faction, index)
    if profile == nil then return nil end
    local edge = ProjectALife.TowerWarEdge
    if edge ~= nil then edge.dress(profile, spec, index) end
    if looks.on("towerwar_unlimited_ammo") then profile.general.infiniteAmmo = true end
    for key, value in pairs(spec.habits) do profile.moduleOverrides[key] = value end
    for key, value in pairs(Data.formations[spec.formation] or {}) do profile.moduleOverrides[key] = value end
    return profile
end

Factions.migrated = {}
Factions.LOOK_FIELDS = { "clothing", "outfitA", "outfitB", "outfitC", "outfitD", "outfitE", "outfitF", "tintA", "tintB", "tintC", "tintD",
    "tintE", "tintF", "outfitEnabled", "outfitSeason", "outfitNames", "weapons", "ammo", "weaponAttachments" }
Factions.KIT_FIELDS = { "ammoMode", "primaryMagazines", "secondaryMagazines", "infiniteAmmo", "towerKit", "outfitPinned", "towerLook", "towerPreset" }

function Factions.towerSlot(record)
    if type(record) ~= "table" or type(record.id) ~= "string" or type(record.general) ~= "table" then return nil end
    local key, slot = string.match(record.id, "^alife_tw_(%a+)_(%d+)$")
    if key == nil then return nil end
    return key, tonumber(slot)
end

function Factions.itemsOf(record)
    local items = {}
    for _, field in ipairs({ "clothing", "outfitA", "outfitB", "outfitC", "outfitD", "outfitE", "outfitF" }) do
        if type(record[field]) == "table" then
            for _, value in pairs(record[field]) do
                for item in string.gmatch(tostring(value), "[^|]+") do
                    if item ~= "none" then items[item] = true end
                end
            end
        end
    end
    return items
end

function Factions.oldLook(record, key, slot)
    local preset = ProjectALife.TowerWarLooks.preset(key, slot)
    if preset == nil then return true end
    local mine = Factions.itemsOf(record)
    for _, letter in ipairs({ "A", "B" }) do
        for _, item in pairs(preset[letter] or {}) do
            if mine[item] then return false end
        end
    end
    return true
end

function Factions.note(id, text)
    if Factions.migrated[id] == true then return end
    Factions.migrated[id] = true
    print("[ALIFE-TOWERWAR] migrate " .. tostring(id) .. ": " .. text)
end

function Factions.carry(record, fresh, spec, slot)
    local out = copy(record)
    for _, field in ipairs(Factions.LOOK_FIELDS) do out[field] = copy(fresh[field]) end
    for _, field in ipairs(Factions.KIT_FIELDS) do out.general[field] = fresh.general[field] end
    local reduction = tonumber(fresh.general.damageReduction) or 0
    if (tonumber(out.general.damageReduction) or 0) < reduction then out.general.damageReduction = reduction end
    local member = spec.members[slot]
    local oldName = member ~= nil and member[2] or nil
    if out.general.name == nil or out.general.name == "" or out.general.name == oldName then out.general.name = fresh.general.name end
    out.general.towerMigrated = true
    out.moduleOverrides = type(out.moduleOverrides) == "table" and out.moduleOverrides or {}
    for name, value in pairs(fresh.moduleOverrides or {}) do out.moduleOverrides[name] = value end
    return out
end

function Factions.migrate(loaded)
    local looks = ProjectALife.TowerWarLooks
    if looks == nil or not looks.active() or not looks.on("towerlook_migrate") then return 0 end
    if type(loaded) ~= "table" or type(loaded.npcOrder) ~= "table" or type(loaded.npcs) ~= "table" then return 0 end
    local changed = 0
    for index = #loaded.npcOrder, 1, -1 do
        local record = loaded.npcOrder[index]
        local key, slot = Factions.towerSlot(record)
        local spec = key ~= nil and Data.spec(key) or nil
        local faction = key ~= nil and loaded.factions[Data.factionId(key)] or nil
        if spec ~= nil and faction ~= nil and looks.inSix(key) and record.general.towerLook ~= true then
            if slot > looks.count(key) then
                Catalog.dropRecord(loaded.npcOrder, loaded.npcs, record.id)
                Factions.note(record.id, "old preset slot retired from the roster")
                changed = changed + 1
            elseif Factions.oldLook(record, key, slot) then
                local fresh = Factions.buildLook(spec, faction, slot)
                if fresh ~= nil then
                    Catalog.placeRecord(loaded.npcOrder, loaded.npcs, Factions.carry(record, fresh, spec, slot))
                    Factions.note(record.id, "old look and weapons replaced by " .. tostring(fresh.general.name))
                    changed = changed + 1
                end
            end
        end
    end
    return changed
end

function Factions.buildProfile(spec, faction, row, index, loaded)
    if Factions.looksOn() then return Factions.buildLook(spec, faction, index) end
    local kit = Data.kits[row[1]]
    local source = kit ~= nil and loaded.npcs[kit.src] or nil
    if source == nil then return nil end
    local profile = copy(source)
    profile.id = Data.profileId(spec.key, index)
    profile.shippedProgression = false
    profile.general.faction = faction.id
    profile.general.name = row[2]
    profile.general.spawnWeight = 1
    profile.general.aimPlayerPercent = Data.damage.aim[spec.key]
    if kit.main ~= nil then
        profile.weapons.primary = ProjectALife.Options.weaponFor(kit.main)
        profile.weapons.secondary = "none"
        profile.ammo.primary = kit.rounds or profile.ammo.primary
        profile.ammo.secondary = 0
        if kit.ammoStyle ~= nil and profile.weapons.primary == kit.main then profile.general.ammoStyle = kit.ammoStyle end
        if profile.general.primaryMagazines == nil or profile.general.primaryMagazines < 1 then
            profile.general.primaryMagazines = Data.defaults.memberMags
        end
    end
    if kit.melee ~= nil then profile.weapons.melee = kit.melee end
    local edge = ProjectALife.TowerWarEdge
    if edge ~= nil then edge.dress(profile, spec, index) end
    local overrides = type(profile.moduleOverrides) == "table" and profile.moduleOverrides or {}
    for key, value in pairs(spec.habits) do overrides[key] = value end
    for key, value in pairs(Data.formations[spec.formation] or {}) do overrides[key] = value end
    profile.moduleOverrides = overrides
    return profile
end

function Factions.enrich(loaded)
    if not Factions.active() or type(loaded) ~= "table" or type(loaded.factions) ~= "table" then return false end
    if loaded.towerWarEnriched == true then return true end
    loaded.towerWarEnriched = true
    for _, spec in ipairs(Data.specs) do
        local source = Factions.wanted(spec) and Factions.baseFaction(loaded, spec) or nil
        if source ~= nil then
            local faction = Factions.buildFaction(spec, source)
            local profiles = {}
            for index, row in ipairs(Factions.rows(spec)) do
                local profile = Factions.buildProfile(spec, faction, row, index, loaded)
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

function Factions.install()
    if Factions.installed or not Factions.active() then return false end
    for _, name in ipairs({ "load", "loadFromText" }) do
        local original = Catalog[name]
        Catalog[name] = function(a, b)
            local loaded, reason = original(a, b)
            if loaded ~= nil then Factions.enrich(loaded); Catalog.keepCustom(loaded, Factions.isTowerId); Factions.migrate(loaded) end
            return loaded, reason
        end
    end
    if Catalog.current ~= nil then
        Factions.enrich(Catalog.current); Catalog.keepCustom(Catalog.current, Factions.isTowerId); Factions.migrate(Catalog.current)
    end
    Factions.installed = true
    return true
end

Factions.install()

if type(Events) == "table" then
    if Events.OnGameBoot ~= nil then Events.OnGameBoot.Add(Factions.install) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Factions.install) end
end

return Factions
