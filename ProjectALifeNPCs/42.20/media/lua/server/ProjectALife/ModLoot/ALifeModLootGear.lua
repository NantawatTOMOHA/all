require "ProjectALife/ModLoot/ALifeModLoot"

ProjectALife = ProjectALife or {}
if ProjectALife.ModLootGear ~= nil then return ProjectALife.ModLootGear end

local Data = ProjectALife.ModLootData
local ModLoot = ProjectALife.ModLoot
local Gear = { adapters = {}, roles = {}, approved = setmetatable({}, { __mode = "k" }), carriedAt = setmetatable({}, { __mode = "k" }) }
ProjectALife.ModLootGear = Gear

function Gear.roleOf(profile)
    local general = type(profile) == "table" and type(profile.general) == "table" and profile.general or {}
    local key = tostring(profile ~= nil and profile.id or general.faction or "")
    local cached = Gear.roles[key]
    if cached ~= nil then return cached[1], cached[2] end
    local role, style = "default", "civilian"
    local progression = ProjectALife.LoadoutProgression
    if type(profile) == "table" and progression ~= nil and type(progression.classify) == "function" then
        local ok, _, bloc, tag = pcall(progression.classify, profile)
        if ok then
            tag = tostring(tag or "")
            role = Data.tagRole[tag] or Data.blocRole[tostring(bloc)] or "default"
            style = Data.tagStyle[tag] or Data.blocStyle[tostring(bloc)] or "civilian"
        end
    end
    Gear.roles[key] = { role, style }
    return role, style
end

function Gear.actorOf(shell)
    if type(Gear.adapters.actorOf) == "function" then return Gear.adapters.actorOf(shell) end
    local loot = ProjectALife.EvolutionLoot
    if loot ~= nil and type(loot.actorOf) == "function" then
        local ok, actor = pcall(loot.actorOf, shell)
        if ok then return actor end
    end
    return nil
end

function Gear.profileOf(actor)
    local catalog = ProjectALife.Catalog
    if type(actor) ~= "table" or type(actor.profileId) ~= "string" or catalog == nil or type(catalog.npc) ~= "function" then return nil end
    local ok, profile = pcall(catalog.npc, actor.profileId)
    if ok then return profile end
    return nil
end

function Gear.roleOfActor(actor)
    return Gear.roleOf(Gear.profileOf(actor))
end

function Gear.audOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("audfix_a16_gearcap") == true
end

function Gear.approve(item)
    if Gear.audOn() then
        Gear.approvedCount = (Gear.approvedCount or 0) + 1
        if Gear.approvedCount > 128 then Gear.approved, Gear.approvedCount = {}, 1 end
    end
    Gear.approved[item] = true
end

function Gear.forget(shell)
    Gear.carriedAt[shell] = nil
    if Gear.slot ~= nil and Gear.slot.shell == shell then Gear.slot = nil end
end

function Gear.carried(shell)
    local scavenging = ProjectALife.Scavenging
    if scavenging == nil or type(scavenging.carried) ~= "function" then return {} end
    local now = ModLoot.nowMs()
    if Gear.audOn() then
        local slot = Gear.slot
        if slot ~= nil and slot.shell == shell and now - slot.at < 400 then return slot.list end
        local fresh = scavenging.carried(shell)
        Gear.slot = { shell = shell, at = now, list = fresh }
        return fresh
    end
    local row = Gear.carriedAt[shell]
    if row ~= nil and now - row.at < 400 then return row.list end
    local list = scavenging.carried(shell)
    Gear.carriedAt[shell] = { at = now, list = list }
    return list
end

function Gear.fullOf(item)
    local full = ModLoot.ask(item, "getFullType")
    if type(full) == "string" then return full end
    return nil
end

function Gear.rawRounds(item, row)
    if row == nil then return 0 end
    return ModLoot.rowRounds(row, item)
end

function Gear.feedFor(shell, cal, body)
    local total, mags = 0, 0
    local function count(item)
        local full = Gear.fullOf(item)
        if full == nil then return end
        local row = ModLoot.ammoItems[full] or ModLoot.magazines[full]
        if row ~= nil and row.cal == cal then
            total = total + Gear.rawRounds(item, row)
            if ModLoot.magazines[full] ~= nil then mags = mags + 1 end
        end
    end
    for _, item in ipairs(Gear.carried(shell)) do count(item) end
    if body ~= nil then
        local container = ModLoot.ask(body, "getContainer")
        local items = container ~= nil and ModLoot.ask(container, "getItems") or nil
        local size = items ~= nil and math.min(tonumber(ModLoot.ask(items, "size")) or 0, 96) or 0
        for index = 0, size - 1 do count(ModLoot.ask(items, "get", index)) end
    end
    local magazines = ProjectALife.MagazineState
    if magazines ~= nil then
        for _, item in ipairs(Gear.carried(shell)) do
            local info = ModLoot.weapons[Gear.fullOf(item) or ""]
            if info ~= nil and info.ranged and info.cal == cal then
                local slot = ProjectALife.Weapons ~= nil and ProjectALife.Weapons.slot(item) or nil
                if slot ~= nil then total = total + magazines.reserve(shell, slot, item) + magazines.current(item) end
            end
        end
    end
    return total, mags
end

function Gear.bestOwned(shell, family, role, skip)
    local best, bestItem = 0, nil
    for _, item in ipairs(Gear.carried(shell)) do
        if item ~= skip then
            local info = ModLoot.weapons[Gear.fullOf(item) or ""]
            if info ~= nil and info.family == family then
                local broken = (tonumber(ModLoot.ask(item, "getConditionMax")) or 0) > 0 and (tonumber(ModLoot.ask(item, "getCondition")) or 1) <= 0
                local score = broken and 0 or ModLoot.weaponScore(info, role)
                if score > best then best, bestItem = score, item end
            end
        end
    end
    return best, bestItem
end

function Gear.weaponValue(actor, shell, item, info, body)
    local broken = (tonumber(ModLoot.ask(item, "getConditionMax")) or 0) > 0 and (tonumber(ModLoot.ask(item, "getCondition")) or 1) <= 0
    if broken then return 0 end
    local weapons = ProjectALife.Weapons
    if info.ranged and weapons ~= nil and type(weapons.firearmsAllowed) == "function" and weapons.firearmsAllowed(shell) == false then return 0 end
    local role = Gear.roleOfActor(actor)
    local candidate = ModLoot.weaponScore(info, role)
    if candidate <= 0 then return 0 end
    local best = Gear.bestOwned(shell, info.family, role, item)
    if best > 0 and candidate < best * Data.upgradeMargin then return 0 end
    if info.ranged then
        local fed = Gear.feedFor(shell, info.cal, body)
        if fed < Data.minSwapRounds and best > 0 then return 0 end
        if fed <= 0 then return 0 end
    end
    Gear.approve(item)
    local bonus = best > 0 and math.min(60, math.floor((candidate / best - 1) * 100)) or 40
    return 100 + math.max(0, bonus)
end

function Gear.ammoValue(actor, shell, item, row, body)
    local rounds = Gear.rawRounds(item, row)
    if rounds <= 0 then return 0 end
    local fits = false
    for _, held in ipairs(Gear.carried(shell)) do
        local info = ModLoot.weapons[Gear.fullOf(held) or ""]
        if info ~= nil and info.ranged and info.cal == row.cal then fits = true break end
    end
    if not fits then return 0 end
    if ModLoot.magazines[row.id] ~= nil then
        local have = 0
        for _, held in ipairs(Gear.carried(shell)) do
            if Gear.fullOf(held) == row.id then have = have + 1 end
        end
        if have >= Data.spareMagazines then return 0 end
        return 92
    end
    return 95
end

function Gear.wornGroups(shell)
    local groups = {}
    local worn = ModLoot.ask(shell, "getWornItems")
    local size = worn ~= nil and math.min(tonumber(ModLoot.ask(worn, "size")) or 0, 40) or 0
    for index = 0, size - 1 do
        local entry = ModLoot.ask(worn, "get", index)
        local item = entry ~= nil and ModLoot.ask(entry, "getItem") or nil
        local info = item ~= nil and ModLoot.clothing[Gear.fullOf(item) or ""] or nil
        if info == nil and item ~= nil then
            local group = ModLoot.groupOf(ModLoot.ask(item, "getBodyLocation"))
            if group ~= nil then groups[group] = groups[group] or item end
        elseif info ~= nil then
            groups[info.group] = groups[info.group] or item
        end
    end
    return groups
end

function Gear.seasonOf(actor)
    local hydrator = ProjectALife.ProfileHydrator
    if hydrator ~= nil and type(hydrator.seasonFor) == "function" and actor ~= nil then
        local ok, season = pcall(hydrator.seasonFor, actor)
        if ok then return season end
    end
    return nil
end

function Gear.clothValue(actor, shell, item, info, body)
    if info.bag and info.group ~= "Back" then return nil end
    local _, style = Gear.roleOfActor(actor)
    local row = Data.styles[style]
    local groups = Gear.wornGroups(shell)
    local fills = groups[info.group] == nil
    if info.group == "Top" or info.group == "Tshirt" or info.group == "Sweater" then
        fills = groups.Top == nil and groups.Tshirt == nil and groups.Sweater == nil and groups.FullSuit == nil
    elseif info.group == "Pants" then
        fills = groups.Pants == nil and groups.FullSuit == nil
    end
    if not fills then return nil end
    local required = info.group == "Top" or info.group == "Tshirt" or info.group == "Pants" or info.group == "Shoes"
    if not required then
        if row == nil or row.groups[info.group] == nil then return 0 end
        if not ModLoot.seasonFits(info, Gear.seasonOf(actor)) then return 0 end
    end
    Gear.approve(item)
    return required and 80 or 70
end

function Gear.valueOf(actor, shell, item, body)
    if ModLoot.state ~= "done" or item == nil then return nil end
    local full = Gear.fullOf(item)
    if full == nil then return nil end
    local weapon = ModLoot.weapons[full]
    if weapon ~= nil then
        if ModLoot.isVanilla(weapon.mod) or not ModLoot.on("weapons") then return nil end
        return Gear.weaponValue(actor, shell, item, weapon, body)
    end
    local ammo = ModLoot.ammoItems[full] or ModLoot.magazines[full]
    if ammo ~= nil then
        if ModLoot.isVanilla(ammo.mod) or not ModLoot.on("weapons") then return nil end
        return Gear.ammoValue(actor, shell, item, ammo, body)
    end
    local cloth = ModLoot.clothing[full]
    if cloth ~= nil then
        if ModLoot.isVanilla(cloth.mod) or not ModLoot.on("clothing") then return nil end
        return Gear.clothValue(actor, shell, item, cloth, body)
    end
    local reason = ModLoot.excluded[full]
    if reason ~= nil and Data.neutralReasons[reason] ~= true and ModLoot.excludedMod[full] ~= nil and not ModLoot.isVanilla(ModLoot.excludedMod[full]) then return 0 end
    return nil
end

function Gear.setSlot(item, slot)
    local data = ModLoot.ask(item, "getModData")
    if type(data) == "table" then data.ProjectALifeWeaponSlot = slot end
end

function Gear.adopt(shell, actor, item, info)
    local weapons, scavenging = ProjectALife.Weapons, ProjectALife.Scavenging
    if weapons == nil or scavenging == nil or not info.ranged then return false end
    local slot = Data.slotOfFamily[info.family]
    if slot == nil then return false end
    local inventory = ModLoot.ask(shell, "getInventory")
    local container = ModLoot.ask(item, "getContainer")
    if inventory == nil then return false end
    if container ~= inventory then
        if type(scavenging.moveItem) ~= "function" or container == nil then return false end
        local ok, moved = pcall(scavenging.moveItem, container, inventory, item, shell)
        if not ok or moved ~= true then return false end
    end
    local role = Gear.roleOfActor(actor)
    local replaced, replacedInfo = nil, nil
    local items = ModLoot.ask(inventory, "getItems")
    local size = items ~= nil and tonumber(ModLoot.ask(items, "size")) or 0
    for index = 0, size - 1 do
        local other = ModLoot.ask(items, "get", index)
        if other ~= nil and other ~= item and ModLoot.ask(other, "IsWeapon") == true and weapons.slot(other) == slot then
            replaced, replacedInfo = other, ModLoot.weapons[Gear.fullOf(other) or ""]
        end
    end
    if replaced ~= nil then
        if replacedInfo ~= nil and ModLoot.weaponScore(info, role) < ModLoot.weaponScore(replacedInfo, role) * Data.upgradeMargin then
            return false
        end
        if replacedInfo == nil then return false end
        Gear.setSlot(replaced, nil)
        local data = ModLoot.ask(shell, "getModData")
        if type(data) == "table" and replacedInfo.cal ~= info.cal then
            data[slot == "secondary" and "ProjectALifeSecondaryAmmoUnits" or "ProjectALifePrimaryAmmoUnits"] = 0
        end
        ModLoot.stats.swaps = ModLoot.stats.swaps + 1
    end
    Gear.setSlot(item, slot)
    if slot == "primary" or replaced ~= nil then pcall(weapons.select, shell, item, slot) end
    ModLoot.stats.equips = ModLoot.stats.equips + 1
    return true
end

function Gear.wear(shell, actor, item, info)
    local orders = ProjectALife.TalkOrders
    if orders == nil or type(orders.wearArmor) ~= "function" then return false end
    local collisions = ProjectALife.OutfitCollisions
    if collisions ~= nil and type(collisions.group) == "function" then
        local group = collisions.group()
        if group ~= nil then
            local entries = {}
            local worn = ModLoot.ask(shell, "getWornItems")
            local size = worn ~= nil and math.min(tonumber(ModLoot.ask(worn, "size")) or 0, 40) or 0
            for index = 0, size - 1 do
                local entry = ModLoot.ask(worn, "get", index)
                local other = entry ~= nil and ModLoot.ask(entry, "getItem") or nil
                local full = other ~= nil and Gear.fullOf(other) or nil
                if full ~= nil then entries[#entries + 1] = { itemType = full, slot = "x" } end
            end
            local ok, clash = pcall(collisions.itemCollides, group, info.id, entries)
            if ok and clash == true then return false end
        end
    end
    local ok, worn = pcall(orders.wearArmor, shell, item)
    if ok and worn == true then
        ModLoot.stats.sets = ModLoot.stats.sets + 1
        return true
    end
    return false
end

function Gear.afterTake(shell, item, credited)
    if ModLoot.state ~= "done" or item == nil or shell == nil then return false end
    local full = Gear.fullOf(item)
    if full == nil then return false end
    local actor = Gear.actorOf(shell)
    local weapon = ModLoot.weapons[full]
    if weapon ~= nil and not ModLoot.isVanilla(weapon.mod) and ModLoot.on("weapons") then
        ModLoot.stats.pickups = ModLoot.stats.pickups + 1
        Gear.forget(shell)
        if Gear.approved[item] == true then Gear.adopt(shell, actor, item, weapon) end
        return true
    end
    local ammo = ModLoot.ammoItems[full] or ModLoot.magazines[full]
    if ammo ~= nil and not ModLoot.isVanilla(ammo.mod) and ModLoot.on("weapons") then
        ModLoot.stats.pickups = ModLoot.stats.pickups + 1
        if credited == true then ModLoot.stats.ammoCredits = ModLoot.stats.ammoCredits + 1 end
        Gear.forget(shell)
        return true
    end
    local cloth = ModLoot.clothing[full]
    if cloth ~= nil and not ModLoot.isVanilla(cloth.mod) and ModLoot.on("clothing") then
        ModLoot.stats.pickups = ModLoot.stats.pickups + 1
        Gear.forget(shell)
        if Gear.approved[item] == true and ModLoot.on("sets") then Gear.wear(shell, actor, item, cloth) end
        return true
    end
    return false
end

function Gear.applyPlan(plan, profile, actor)
    if ModLoot.state ~= "done" or type(plan) ~= "table" then return plan end
    local sets = ProjectALife.ModLootSets
    if sets == nil or type(sets.apply) ~= "function" then return plan end
    local role, style = Gear.roleOf(profile)
    sets.apply(plan, profile, actor, role, style)
    return plan
end

return Gear
