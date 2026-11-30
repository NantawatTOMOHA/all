require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/GunLoot/ALifeJs5ZombieData"
require "Definitions/AttachedWeaponDefinitions"

ProjectALife = ProjectALife or {}
if ProjectALife.Js5Zombie ~= nil then return ProjectALife.Js5Zombie end

local Zed = { metrics = { added = 0, removed = 0, mags = 0, skippedOurs = 0, applied = 0 } }
ProjectALife.Js5Zombie = Zed

function Zed.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled("js5_police_zombie") == true
end

function Zed.defId(outfit)
    return ProjectALife.Js5ZombieData.idPrefix .. tostring(outfit)
end

function Zed.defChance(outfitChance)
    local percent = tonumber(ProjectALife.Js5ZombieData.chance) or 0
    local base = tonumber(outfitChance) or 0
    if percent <= 0 or base <= 0 then return 0 end
    local value = math.floor(percent * 100 / base + 0.5)
    if value > 100 then value = 100 end
    return value
end

function Zed.strip(entry, id)
    local removed = 0
    local list = entry.weapons
    for index = #list, 1, -1 do
        local def = list[index]
        if type(def) == "table" and def.id == id then
            table.remove(list, index)
            removed = removed + 1
        end
    end
    return removed
end

function Zed.apply(definitions)
    local defs = definitions
    if defs == nil then defs = AttachedWeaponDefinitions end
    if type(defs) ~= "table" or type(defs.attachedWeaponCustomOutfit) ~= "table" then return 0 end
    local data = ProjectALife.Js5ZombieData
    local enabled = Zed.on()
    local count = 0
    for _, outfit in ipairs(data.outfits) do
        local entry = defs.attachedWeaponCustomOutfit[outfit]
        if type(entry) == "table" and type(entry.weapons) == "table" then
            local id = Zed.defId(outfit)
            Zed.metrics.removed = Zed.metrics.removed + Zed.strip(entry, id)
            defs[id] = nil
            local chance = enabled and Zed.defChance(entry.chance) or 0
            if chance > 0 then
                local def = {
                    id = id,
                    chance = chance,
                    outfit = { outfit },
                    weaponLocation = { data.location },
                    bloodLocations = nil,
                    addHoles = false,
                    daySurvived = data.dayFrom,
                    weapons = { data.item },
                }
                defs[id] = def
                entry.weapons[#entry.weapons + 1] = def
                Zed.metrics.added = Zed.metrics.added + 1
                count = count + 1
            end
        end
    end
    Zed.metrics.applied = Zed.metrics.applied + 1
    return count
end

function Zed.cheap()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled("audfix_a16_deathcheap") == true
end

function Zed.isOurs(zombie)
    local data = type(zombie.getModData) == "function" and zombie:getModData() or nil
    if type(data) == "table" and (data.ProjectALifeOwned == true or data.ProjectALifeActor == true or data.ProjectALifeUID ~= nil) then
        return true
    end
    if type(zombie.getVariableString) == "function" then
        local uid = zombie:getVariableString("ALifeUID")
        if uid ~= nil and uid ~= "" then return true end
    end
    return false
end

function Zed.carriesJs5(zombie)
    if type(zombie.getAttachedItems) ~= "function" then return false end
    local list = zombie:getAttachedItems()
    if list == nil or type(list.size) ~= "function" or type(list.get) ~= "function" then return false end
    local item = ProjectALife.Js5ZombieData.item
    for index = 0, list:size() - 1 do
        local entry = list:get(index)
        local held = entry ~= nil and type(entry.getItem) == "function" and entry:getItem() or nil
        if held ~= nil and type(held.getFullType) == "function" and held:getFullType() == item then return true end
    end
    return false
end

function Zed.onDead(zombie)
    if zombie == nil or not Zed.on() then return false end
    if type(isClient) == "function" and isClient() then return false end
    if Zed.cheap() and not Zed.carriesJs5(zombie) then return false end
    if Zed.isOurs(zombie) then
        Zed.metrics.skippedOurs = Zed.metrics.skippedOurs + 1
        return false
    end
    if not Zed.carriesJs5(zombie) then return false end
    local data = ProjectALife.Js5ZombieData
    if ZombRand(100) >= data.magChance then return false end
    local inventory = zombie:getInventory()
    if inventory == nil or type(InventoryItemFactory) ~= "table" then return false end
    local magazine = InventoryItemFactory.CreateItem(data.magazine)
    if magazine == nil then return false end
    local low, high = data.magRounds[1], data.magRounds[2]
    if type(magazine.setCurrentAmmoCount) == "function" then
        magazine:setCurrentAmmoCount(low + ZombRand(high - low + 1))
    end
    inventory:AddItem(magazine)
    Zed.metrics.mags = Zed.metrics.mags + 1
    return true
end

function Zed.qaLine()
    local m = Zed.metrics
    return "added=" .. m.added .. " removed=" .. m.removed .. " mags=" .. m.mags .. " skippedOurs=" .. m.skippedOurs
end

Zed.apply()

if type(Events) == "table" then
    if Events.OnGameTimeLoaded ~= nil and type(Events.OnGameTimeLoaded.Add) == "function" then
        Events.OnGameTimeLoaded.Add(function() Zed.apply() end)
    end
    if Events.OnServerStarted ~= nil and type(Events.OnServerStarted.Add) == "function" then
        Events.OnServerStarted.Add(function() Zed.apply() end)
    end
    if Events.OnZombieDead ~= nil and type(Events.OnZombieDead.Add) == "function" then
        Events.OnZombieDead.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnZombieDead:Zed.onDead", Zed.onDead) or Zed.onDead)
    end
end

return Zed
