-- WolfBond spouse firearm/ammo maintenance handling.
--
-- Purpose:
--   Allow the spouse to carry firearms/ammo, make firearms safe, load/unload magazines,
--   and prepare loaded weapons to hand back without equipping or firing them.
--
-- Safety:
--   No spouse firearm equip/firing bridge. Public build is Lua inventory + animation only.
--   No firing authority. No combat authority. No pathing.
--   v28cc queues contained cosmetic reload/hand-off timed actions before the inventory work.
--   v28cd routes spouse firearm speech through tokenized immersive variants.
--   v28ce fixes repeated magazine-load callback crash and broadens magazine type matching.
--   v28cf makes spouse Reloading skill visibly affect cosmetic reload duration.
--   v28cg plans magazine insert/remove visual duration from the actual round count.
--   v28ct removes direct-fire/firearm-authority bridge integration; animations remain Lua-only.
--   All inventory/firearm mutations remain guarded by nearby spouse checks.

WolfBond = WolfBond or {}
WolfCompanion = WolfCompanion or {}
WolfBond.SpouseFirearmSafety = WolfBond.SpouseFirearmSafety or {}

pcall(require, "TimedActions/WolfBond_SpouseFirearmWorkAction")
pcall(require, "WolfBond/WolfBond_FirearmMaintenanceDialogue")

local F = WolfBond.SpouseFirearmSafety
F.version = "0.1.36bj-v28ct-firearm-lua-only-no-direct-fire"
F.stats = F.stats or {
    opened = 0,
    carried = 0,
    safed = 0,
    loaded = 0,
    unloaded = 0,
    returned = 0,
    chambered = 0,
    blocked = 0,
    failed = 0,
    last = "none",
}
F.stats.animQueued = F.stats.animQueued or 0
F.stats.animCompleted = F.stats.animCompleted or 0
F.stats.xpGranted = F.stats.xpGranted or 0

WolfBond.Config = WolfBond.Config or {}
if WolfBond.Config.spouseFirearmAnimationsEnabled == nil then WolfBond.Config.spouseFirearmAnimationsEnabled = true end
if WolfBond.Config.spouseFirearmReloadXpEnabled == nil then WolfBond.Config.spouseFirearmReloadXpEnabled = true end
if WolfBond.Config.spouseFirearmAnimationFallbackInstant == nil then WolfBond.Config.spouseFirearmAnimationFallbackInstant = true end
if WolfBond.Config.spouseFirearmManualReloadTimer == nil then WolfBond.Config.spouseFirearmManualReloadTimer = true end
if WolfBond.Config.spouseFirearmDurationScale == nil then WolfBond.Config.spouseFirearmDurationScale = 1.25 end
if WolfBond.Config.spouseFirearmTicksPerMagazineRound == nil then WolfBond.Config.spouseFirearmTicksPerMagazineRound = 96 end
if WolfBond.Config.spouseFirearmMagazinePrepBaseTicks == nil then WolfBond.Config.spouseFirearmMagazinePrepBaseTicks = 45 end
if WolfBond.Config.spouseFirearmMaxDurationTicks == nil then WolfBond.Config.spouseFirearmMaxDurationTicks = 4200 end
if WolfBond.Config.spouseFirearmDeterministicMagazineCycles == nil then WolfBond.Config.spouseFirearmDeterministicMagazineCycles = true end

local AMMO_BOXES = {
    ["Base.Bullets9mmBox"] = { ammo = "Base.Bullets9mm", count = 50 },
    ["Base.Bullets45Box"] = { ammo = "Base.Bullets45", count = 50 },
    ["Base.Bullets38Box"] = { ammo = "Base.Bullets38", count = 50 },
    ["Base.Bullets357Box"] = { ammo = "Base.Bullets357", count = 50 },
    ["Base.Bullets44Box"] = { ammo = "Base.Bullets44", count = 50 },
    ["Base.308Box"] = { ammo = "Base.308Bullets", count = 20 },
    ["Base.556Box"] = { ammo = "Base.556Bullets", count = 20 },
    ["Base.3030Box"] = { ammo = "Base.3030Bullets", count = 20 },
    ["Base.ShotgunShellsBox"] = { ammo = "Base.ShotgunShells", count = 24 },

    -- Cartons are treated as opened supply bundles. This keeps spouse prep useful
    -- without invoking craft recipes or timed actions.
    ["Base.Bullets9mmCarton"] = { ammo = "Base.Bullets9mm", count = 600 },
    ["Base.Bullets45Carton"] = { ammo = "Base.Bullets45", count = 600 },
    ["Base.Bullets38Carton"] = { ammo = "Base.Bullets38", count = 600 },
    ["Base.Bullets357Carton"] = { ammo = "Base.Bullets357", count = 600 },
    ["Base.Bullets44Carton"] = { ammo = "Base.Bullets44", count = 600 },
    ["Base.308Carton"] = { ammo = "Base.308Bullets", count = 240 },
    ["Base.556Carton"] = { ammo = "Base.556Bullets", count = 240 },
    ["Base.3030Carton"] = { ammo = "Base.3030Bullets", count = 240 },
    ["Base.ShotgunShellsCarton"] = { ammo = "Base.ShotgunShells", count = 288 },
}

local function log(msg)
    print("[WolfBondSpouseFirearmSafety] " .. tostring(msg))
end

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback, b, c end
        return a, b, c
    end
    F.stats.failed = (F.stats.failed or 0) + 1
    F.stats.last = "error:" .. tostring(label) .. ":" .. tostring(a)
    log("safe failed " .. tostring(label) .. " err=" .. tostring(a))
    return fallback
end

local function asNumber(value, fallback)
    if value == nil then return fallback or 0 end
    if type(value) == "number" then return value end
    if type(value) == "string" then return tonumber(value) or fallback or 0 end
    local ok, s = pcall(tostring, value)
    if ok and s then
        return tonumber(s) or fallback or 0
    end
    return fallback or 0
end

local function asInt(value, fallback)
    return math.floor(asNumber(value, fallback or 0))
end

local function fullType(item)
    return safe("fullType", function()
        if item and item.getFullType then return item:getFullType() end
        return nil
    end, "")
end

local function itemName(item)
    return safe("displayName", function()
        if item and item.getDisplayName then return item:getDisplayName() end
        if item and item.getName then return item:getName() end
        return fullType(item)
    end, fullType(item) or "item")
end

local function lowerText(item)
    local parts = {}
    local function add(v)
        if v and tostring(v) ~= "" then table.insert(parts, string.lower(tostring(v))) end
    end
    add(fullType(item))
    add(itemName(item))
    add(safe("cat", function() if item and item.getCategory then return item:getCategory() end end, nil))
    add(safe("displayCategory", function() if item and item.getDisplayCategory then return item:getDisplayCategory() end end, nil))
    return table.concat(parts, " ")
end

local function say(actor, text, key)
    if not actor or not text or tostring(text) == "" then return end
    local rawKey = tostring(key or "line")
    local cooldownKey = "firearmSafety." .. rawKey
    local line = tostring(text or "")

    if WolfBond and WolfBond.SpouseFirearmDialogue and type(WolfBond.SpouseFirearmDialogue.render) == "function" then
        line = safe("firearmDialogueRender", function()
            return WolfBond.SpouseFirearmDialogue.render(actor, rawKey, text)
        end, line) or line
    elseif WolfBond and WolfBond.PetNames and type(WolfBond.PetNames.renderForCharacter) == "function" then
        line = safe("petNameRender", function()
            return WolfBond.PetNames.renderForCharacter(actor, line)
        end, line) or line
    end

    if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
        local ok = safe("pairedDialogue", function()
            return WolfBond.PairedDialogue.say(actor, tostring(line), nil)
        end, false)
        if ok ~= false then return end
    end
    if WolfCompanion and WolfCompanion.sayDialogue then
        safe("sayDialogue", function()
            WolfCompanion.sayDialogue(actor, cooldownKey, tostring(line), { cooldownKey = cooldownKey, cooldownTicks = 90 })
            return true
        end, nil)
    else
        print("[WolfBondSpouseFirearmSafety][subtitle-missing] " .. tostring(line))
    end
end

local function getPlayerObj(playerIndex)
    if getSpecificPlayer then
        local p = safe("getSpecificPlayer", function() return getSpecificPlayer(playerIndex or 0) end, nil)
        if p then return p end
    end
    if getPlayer then return safe("getPlayer", function() return getPlayer() end, nil) end
    return nil
end

local function isDead(actor)
    if not actor then return true end
    return safe("isDead", function()
        if actor.isDead then return actor:isDead() end
        if actor.isAlive then return not actor:isAlive() end
        return false
    end, false) == true
end

local function distSq(a, b)
    if not a or not b then return 999999 end
    return safe("distSq", function()
        local dz = math.abs((a:getZ() or 0) - (b:getZ() or 0))
        if dz > 0.1 then return 999999 end
        local dx = (a:getX() or 0) - (b:getX() or 0)
        local dy = (a:getY() or 0) - (b:getY() or 0)
        return dx * dx + dy * dy
    end, 999999)
end

local function sameCar(a, b)
    if not a or not b then return false end
    return safe("sameCar", function()
        return a:isSeatedInVehicle() and b:isSeatedInVehicle() and a:getVehicle() == b:getVehicle()
    end, false) == true
end

local function collectCompanions()
    local out = {}
    if WolfCompanion and WolfCompanion.members then
        for i = 1, #WolfCompanion.members do
            local m = WolfCompanion.members[i]
            if m then table.insert(out, m) end
        end
    end
    if #out <= 0 and WolfCompanion then
        local p = getPlayerObj(0)
        if WolfCompanion.GetInactiveSpouse then
            local s = safe("GetInactiveSpouse", function() return WolfCompanion.GetInactiveSpouse(p) end, nil)
            if s then table.insert(out, s) end
        elseif WolfCompanion.getInactiveSpouse then
            local s = safe("getInactiveSpouse", function() return WolfCompanion.getInactiveSpouse(p) end, nil)
            if s then table.insert(out, s) end
        end
    end
    return out
end

local function getNearbySpouse(playerIndex, range)
    local player = getPlayerObj(playerIndex or 0)
    if not player then return nil, nil, "no_player" end
    range = asNumber(range, 4.0)
    local rangeSq = range * range
    local best, bestSq = nil, 999999
    for _, spouse in ipairs(collectCompanions()) do
        if spouse and spouse ~= player and not isDead(spouse) then
            local d = distSq(player, spouse)
            if (d <= rangeSq or sameCar(player, spouse)) and d < bestSq then
                best, bestSq = spouse, d
            end
        end
    end
    if best then return player, best, "nearby:" .. tostring(bestSq) end
    return player, nil, "no_spouse_in_range"
end

local function normalizeItems(items)
    local out, seen = {}, {}
    local function add(it)
        if it and not seen[it] then
            seen[it] = true
            table.insert(out, it)
        end
    end
    if not items then return out end
    for _, entry in ipairs(items) do
        if entry then
            if instanceof and instanceof(entry, "InventoryItem") then
                add(entry)
            elseif entry.items then
                for _, it in ipairs(entry.items) do add(it) end
            elseif entry.item then
                add(entry.item)
            end
        end
    end
    return out
end

local function isHandWeapon(item)
    return item and instanceof and instanceof(item, "HandWeapon")
end

local function isFirearm(item)
    if not item or not isHandWeapon(item) then return false end
    if safe("isAimedFirearm", function() if item.isAimedFirearm then return item:isAimedFirearm() end end, false) == true then return true end
    if safe("isRanged", function() if item.isRanged then return item:isRanged() end end, false) == true then return true end
    if safe("getAmmoType", function() return item:getAmmoType() end, nil) ~= nil then return true end
    local text = lowerText(item)
    return string.find(text, "firearm", 1, true) ~= nil or string.find(text, "gun", 1, true) ~= nil
end

local function ammoTypeKey(item)
    if not item or not item.getAmmoType then return nil end
    return safe("ammoType", function()
        local ammo = item:getAmmoType()
        if not ammo then return nil end
        if ammo.getItemKey then return ammo:getItemKey() end
        return tostring(ammo)
    end, nil)
end

local function isMagazine(item)
    if not item or isHandWeapon(item) then return false end
    if not item.getAmmoType or not item.getMaxAmmo or not item.getCurrentAmmoCount then return false end
    local key = ammoTypeKey(item)
    local max = asNumber(safe("maxAmmo", function() return item:getMaxAmmo() end, 0), 0)
    return key ~= nil and max > 0
end

local function isAmmoBox(item)
    return AMMO_BOXES[fullType(item)] ~= nil
end

local function isLooseAmmo(item)
    if not item then return false end
    local ft = fullType(item)
    for _, data in pairs(AMMO_BOXES) do
        if data.ammo == ft then return true end
    end
    local text = lowerText(item)
    return string.find(text, "ammo", 1, true) ~= nil and not isAmmoBox(item) and not isMagazine(item)
end

local function isSupported(item)
    return isFirearm(item) or isMagazine(item) or isAmmoBox(item) or isLooseAmmo(item)
end

local function stripFromHands(actor, item)
    if not actor or not item then return end
    safe("stripHands", function()
        if actor.isPrimaryHandItem and actor:isPrimaryHandItem(item) and actor.setPrimaryHandItem then actor:setPrimaryHandItem(nil) end
        if actor.isSecondaryHandItem and actor:isSecondaryHandItem(item) and actor.setSecondaryHandItem then actor:setSecondaryHandItem(nil) end
        return true
    end, nil)
end

local function keepSpouseUnarmed(spouse)
    if not spouse then return end
    safe("keepSpouseUnarmed", function()
        local primary = spouse.getPrimaryHandItem and spouse:getPrimaryHandItem() or nil
        local secondary = spouse.getSecondaryHandItem and spouse:getSecondaryHandItem() or nil
        if primary and isFirearm(primary) and spouse.setPrimaryHandItem then spouse:setPrimaryHandItem(nil) end
        if secondary and isFirearm(secondary) and spouse.setSecondaryHandItem then spouse:setSecondaryHandItem(nil) end
        if spouse.clearVariable then
            spouse:clearVariable("isLoading")
            spouse:clearVariable("WeaponReloadType")
        end
        return true
    end, nil)
end

local function moveItemToInventory(owner, targetInv, item)
    if not item or not targetInv then return false, "missing" end
    stripFromHands(owner, item)
    local container = safe("itemContainer", function() return item:getContainer() end, nil)
    local alreadyThere = container == targetInv
    local removed = false
    if container and not alreadyThere then
        removed = safe("containerRemove", function()
            if container.Remove then container:Remove(item); return true end
            if container.removeItemWithID and item.getID then container:removeItemWithID(item:getID()); return true end
            return false
        end, false) == true
    end
    local added = true
    if not alreadyThere then
        added = safe("inventoryAdd", function()
            if targetInv.AddItem then targetInv:AddItem(item); return true end
            return false
        end, false) == true
    end
    if added then return true, "moved:removed=" .. tostring(removed) end
    return false, "add_failed"
end

local function moveToSpouse(player, spouse, item)
    if not player or not spouse or not item then return false, "missing" end
    local inv = safe("spouseInv", function() return spouse:getInventory() end, nil)
    if not inv then return false, "no_spouse_inventory" end
    local ok, why = moveItemToInventory(player, inv, item)
    keepSpouseUnarmed(spouse)
    return ok, why
end

local function moveToPlayer(spouse, player, item)
    if not player or not spouse or not item then return false, "missing" end
    local inv = safe("playerInv", function() return player:getInventory() end, nil)
    if not inv then return false, "no_player_inventory" end
    local ok, why = moveItemToInventory(spouse, inv, item)
    return ok, why
end

local function addItems(inv, fullTypeName, count)
    count = asInt(count, 0)
    if count <= 0 or not inv or not fullTypeName then return 0 end
    local added = safe("AddItems", function()
        if inv.AddItems then inv:AddItems(fullTypeName, count); return count end
        if inv.AddItem then
            for i = 1, count do inv:AddItem(fullTypeName) end
            return count
        end
        return 0
    end, 0) or 0
    return asNumber(added, 0)
end

local function removeItemObject(item)
    if not item then return false end
    local container = safe("itemContainer", function() return item:getContainer() end, nil)
    if not container then return false end
    return safe("removeItemObject", function()
        if container.Remove then container:Remove(item); return true end
        if container.removeItemWithID and item.getID then container:removeItemWithID(item:getID()); return true end
        return false
    end, false) == true
end

local function getCount(inv, fullTypeName)
    return asNumber(safe("itemCount", function()
        if inv and inv.getItemCountRecurse then return inv:getItemCountRecurse(fullTypeName) end
        return 0
    end, 0), 0)
end

local function getOne(inv, fullTypeName)
    return safe("getOne", function()
        if not inv then return nil end
        if inv.getFirstTypeRecurse then return inv:getFirstTypeRecurse(fullTypeName) end
        if inv.getSomeTypeRecurse then
            local list = inv:getSomeTypeRecurse(fullTypeName, 1)
            if list and list.size and list:size() > 0 then return list:get(0) end
        end
        return nil
    end, nil)
end

local function consumeOne(inv, fullTypeName)
    local item = getOne(inv, fullTypeName)
    if item and removeItemObject(item) then return true end
    return false
end

local function openOneAmmoBoxFor(inv, ammoFullType, needed)
    if not inv or not ammoFullType then return 0, "no_inventory" end
    for boxType, data in pairs(AMMO_BOXES) do
        if data.ammo == ammoFullType and getCount(inv, boxType) > 0 then
            local box = getOne(inv, boxType)
            if box and removeItemObject(box) then
                local count = asNumber(data.count or needed or 0, 0)
                local added = addItems(inv, ammoFullType, count)
                return added, "opened:" .. tostring(boxType)
            end
        end
    end
    return 0, "no_box"
end

local function removeLooseAmmo(inv, ammoFullType, count)
    count = asInt(count, 0)
    local removed = 0
    for i = 1, count do
        if consumeOne(inv, ammoFullType) then
            removed = removed + 1
        else
            break
        end
    end
    return removed
end

local function loadMagazine(spouse, mag, returnDetails)
    if not spouse or not mag then return false, "missing" end
    local inv = safe("spouseInv", function() return spouse:getInventory() end, nil)
    if not inv then return false, "no_inventory" end
    local ammo = ammoTypeKey(mag)
    if not ammo then return false, "no_ammo_type" end
    local maxAmmo = asNumber(safe("maxAmmo", function() return mag:getMaxAmmo() end, 0), 0)
    local current = asNumber(safe("curAmmo", function() return mag:getCurrentAmmoCount() end, 0), 0)
    local needed = math.max(0, maxAmmo - current)
    if needed <= 0 then return true, "already_full" end

    local opened, removed = 0, 0
    while needed > 0 do
        local available = getCount(inv, ammo)
        if available <= 0 then
            local added = openOneAmmoBoxFor(inv, ammo, needed)
            opened = opened + asNumber(added, 0)
            available = getCount(inv, ammo)
        end
        if available <= 0 then break end
        local take = math.min(available, needed)
        local got = removeLooseAmmo(inv, ammo, take)
        if got <= 0 then break end
        removed = removed + got
        current = current + got
        needed = maxAmmo - current
        safe("setMagazineAmmo", function() mag:setCurrentAmmoCount(current); return true end, nil)
    end

    if removed > 0 then
        safe("syncMag", function() if sendItemStats then sendItemStats(mag) end return true end, nil)
        return true, "loaded:" .. tostring(removed) .. ";opened=" .. tostring(opened)
    end
    return false, "no_ammo"
end

local function unloadMagazine(spouse, mag)
    if not spouse or not mag then return false, "missing" end
    local inv = safe("spouseInv", function() return spouse:getInventory() end, nil)
    if not inv then return false, "no_inventory" end
    local ammo = ammoTypeKey(mag)
    local current = asNumber(safe("curAmmo", function() return mag:getCurrentAmmoCount() end, 0), 0)
    if not ammo or current <= 0 then return false, "empty" end
    safe("setMagEmpty", function() mag:setCurrentAmmoCount(0); return true end, nil)
    addItems(inv, ammo, current)
    return true, "unloaded:" .. tostring(current)
end

local function makeFirearmSafe(spouse, gun)
    if not spouse or not gun or not isFirearm(gun) then return false, "not_firearm" end
    local inv = safe("spouseInv", function() return spouse:getInventory() end, nil)
    if not inv then return false, "no_inventory" end
    local ammo = ammoTypeKey(gun)
    local returnedRounds = 0
    local ejectedMag = false

    safe("unjam", function() if gun.setJammed then gun:setJammed(false) end return true end, nil)

    local current = asNumber(safe("gunCurrentAmmo", function() return gun:getCurrentAmmoCount() end, 0), 0)
    local hasMag = safe("gunContainsClip", function() if gun.isContainsClip then return gun:isContainsClip() end return false end, false) == true
    local magType = safe("magType", function() if gun.getMagazineType then return gun:getMagazineType() end end, nil)

    if hasMag and magType and tostring(magType) ~= "" then
        local mag = safe("instanceMag", function() if instanceItem then return instanceItem(magType) end return nil end, nil)
        if mag then
            safe("setMagAmmo", function() if mag.setCurrentAmmoCount then mag:setCurrentAmmoCount(current) end return true end, nil)
            safe("addEjectedMag", function() inv:AddItem(mag); return true end, nil)
            ejectedMag = true
        elseif ammo and current > 0 then
            returnedRounds = returnedRounds + addItems(inv, ammo, current)
        end
        safe("clearGunClip", function() gun:setContainsClip(false); gun:setCurrentAmmoCount(0); return true end, nil)
    elseif current > 0 and ammo then
        returnedRounds = returnedRounds + addItems(inv, ammo, current)
        safe("clearGunAmmo", function() gun:setCurrentAmmoCount(0); return true end, nil)
    end

    if safe("roundChambered", function() if gun.isRoundChambered then return gun:isRoundChambered() end return false end, false) == true then
        if ammo then returnedRounds = returnedRounds + addItems(inv, ammo, 1) end
        safe("clearChamber", function() if gun.setRoundChambered then gun:setRoundChambered(false) end return true end, nil)
    end
    safe("clearSpent", function() if gun.setSpentRoundChambered then gun:setSpentRoundChambered(false) end return true end, nil)

    keepSpouseUnarmed(spouse)
    safe("syncGun", function() if syncHandWeaponFields then syncHandWeaponFields(spouse, gun) end return true end, nil)
    return true, "safe:ejectedMag=" .. tostring(ejectedMag) .. ";rounds=" .. tostring(returnedRounds)
end


local function canChamberFirearm(gun)
    if not gun or not gun.setRoundChambered then return false, "no_chamber_method" end
    local have = safe("haveChamber", function()
        if gun.haveChamber then return gun:haveChamber() end
        return true
    end, true)
    if have == false then return false, "no_chamber" end
    return true, "ok"
end

local function chamberLoadedFirearm(spouse, gun, reason)
    if not spouse or not gun or not isFirearm(gun) then return false, "not_firearm" end

    local okChamber, chamberWhy = canChamberFirearm(gun)
    if not okChamber then
        return false, chamberWhy
    end

    local already = safe("alreadyChambered", function()
        if gun.isRoundChambered then return gun:isRoundChambered() end
        return false
    end, false) == true

    safe("clearSpentBeforeChamber", function()
        if gun.setSpentRoundChambered then gun:setSpentRoundChambered(false) end
        return true
    end, nil)

    if already then
        safe("syncAlreadyChambered", function() if syncHandWeaponFields then syncHandWeaponFields(spouse, gun) end return true end, nil)
        return true, "already_chambered"
    end

    local current = asInt(safe("chamberCurrentAmmo", function()
        if gun.getCurrentAmmoCount then return gun:getCurrentAmmoCount() end
        return 0
    end, 0), 0)

    if current <= 0 then
        return false, "no_round_to_chamber"
    end

    local ok = safe("rackChamberRound", function()
        if gun.setCurrentAmmoCount then gun:setCurrentAmmoCount(math.max(0, current - 1)) end
        if gun.setRoundChambered then gun:setRoundChambered(true) end
        if gun.setSpentRoundChambered then gun:setSpentRoundChambered(false) end
        return true
    end, false) == true

    safe("syncChamberedGun", function() if syncHandWeaponFields then syncHandWeaponFields(spouse, gun) end return true end, nil)

    if ok then
        F.stats.chambered = (F.stats.chambered or 0) + 1
        log("chambered firearm item=" .. tostring(fullType(gun)) .. " reason=" .. tostring(reason or "load-return") .. " ammoBefore=" .. tostring(current) .. " ammoAfter=" .. tostring(math.max(0, current - 1)))
        return true, "chambered"
    end
    return false, "chamber_failed"
end

local function typeSuffix(value)
    local s = tostring(value or "")
    if s == "" then return "" end
    local suffix = string.match(s, "%.([^%.]+)$")
    return suffix or s
end

local function itemTypeText(item)
    return safe("itemTypeText", function()
        if item and item.getType then return item:getType() end
        return nil
    end, "")
end

local function itemMatchesScriptType(item, wantedType)
    if not item or not wantedType then return false end
    local wanted = tostring(wantedType or "")
    if wanted == "" then return false end

    local itemFull = tostring(fullType(item) or "")
    local itemType = tostring(itemTypeText(item) or "")
    if itemFull == wanted or itemType == wanted then return true end
    if itemFull == "Base." .. wanted or wanted == "Base." .. itemType then return true end

    local wantedSuffix = typeSuffix(wanted)
    if wantedSuffix ~= "" and (typeSuffix(itemFull) == wantedSuffix or itemType == wantedSuffix) then return true end
    return false
end

local function findBestMagazineForGun(inv, gun)
    if not inv or not gun or not gun.getMagazineType then return nil end
    local magType = safe("gunMagType", function() return gun:getMagazineType() end, nil)
    if not magType or tostring(magType) == "" then return nil end
    local best, bestAmmo = nil, -1
    safe("scanMags", function()
        local items = inv:getItems()
        for i = 0, items:size() - 1 do
            local item = items:get(i)
            if item and itemMatchesScriptType(item, magType) then
                local c = asNumber(item.getCurrentAmmoCount and item:getCurrentAmmoCount() or 0, 0)
                if c > bestAmmo then best, bestAmmo = item, c end
            end
        end
        return true
    end, nil)
    return best
end

local function loadFirearm(spouse, gun, chamberAfterLoad)
    if not spouse or not gun or not isFirearm(gun) then return false, "not_firearm" end
    local inv = safe("spouseInv", function() return spouse:getInventory() end, nil)
    if not inv then return false, "no_inventory" end

    local loadedStatus = "loaded"
    local magType = safe("magType", function() if gun.getMagazineType then return gun:getMagazineType() end end, nil)
    local currentGun = asInt(safe("gunCurrentExisting", function() if gun.getCurrentAmmoCount then return gun:getCurrentAmmoCount() end return 0 end, 0), 0)
    local hasClip = safe("gunContainsClipExisting", function() if gun.isContainsClip then return gun:isContainsClip() end return false end, false) == true

    if magType and tostring(magType) ~= "" then
        -- If the firearm already has a magazine and rounds, do not require another spare magazine.
        -- This lets "Load and Return" finish/rack a previously loaded-but-unchambered M16.
        if hasClip and currentGun > 0 then
            loadedStatus = "already_loaded_clip"
        else
            local mag = findBestMagazineForGun(inv, gun)
            if not mag then return false, "no_magazine" end
            if asNumber(safe("magCurrent", function() return mag:getCurrentAmmoCount() end, 0), 0) <= 0 then
                local ok = loadMagazine(spouse, mag)
                if not ok then return false, "no_ammo_for_magazine" end
            end
            local count = asInt(safe("magCount", function() return mag:getCurrentAmmoCount() end, 0), 0)
            if count <= 0 then return false, "empty_magazine" end
            removeItemObject(mag)
            safe("loadGunFromMag", function()
                gun:setCurrentAmmoCount(count)
                gun:setContainsClip(true)
                return true
            end, nil)
            loadedStatus = "loaded_clip:" .. tostring(count)
        end

        if not chamberAfterLoad then
            safe("ensureUnchambered", function() if gun.setRoundChambered then gun:setRoundChambered(false) end return true end, nil)
        end
    else
        local ammo = ammoTypeKey(gun)
        if not ammo then return false, "no_ammo_type" end
        local current = asInt(safe("gunCurrent", function() return gun:getCurrentAmmoCount() end, 0), 0)
        local max = asInt(safe("gunMax", function() return gun:getMaxAmmo() end, 0), 0)

        if current > 0 then
            loadedStatus = "already_loaded_internal:" .. tostring(current)
        else
            local needed = math.max(0, max - current)
            if needed <= 0 then
                loadedStatus = "already_full"
            else
                local opened, loaded = 0, 0
                while needed > 0 do
                    local available = getCount(inv, ammo)
                    if available <= 0 then
                        local added = openOneAmmoBoxFor(inv, ammo, needed)
                        opened = opened + asNumber(added, 0)
                        available = getCount(inv, ammo)
                    end
                    if available <= 0 then break end
                    local take = math.min(available, needed)
                    local got = removeLooseAmmo(inv, ammo, take)
                    if got <= 0 then break end
                    loaded = loaded + got
                    current = current + got
                    needed = max - current
                    safe("setGunAmmo", function() gun:setCurrentAmmoCount(current); return true end, nil)
                end
                if loaded <= 0 then return false, "no_ammo" end
                loadedStatus = "loaded_internal:" .. tostring(loaded) .. ";opened=" .. tostring(opened)
            end
        end

        if not chamberAfterLoad then
            safe("ensureUnchamberedNoMag", function() if gun.setRoundChambered then gun:setRoundChambered(false) end return true end, nil)
        end
    end

    local chambered, chamberWhy = false, "not_requested"
    if chamberAfterLoad then
        chambered, chamberWhy = chamberLoadedFirearm(spouse, gun, "load-return")
    end

    keepSpouseUnarmed(spouse)
    safe("syncGun", function() if syncHandWeaponFields then syncHandWeaponFields(spouse, gun) end return true end, nil)

    if chamberAfterLoad and chambered then
        return true, loadedStatus .. ";chambered=true"
    elseif chamberAfterLoad then
        return true, loadedStatus .. ";chambered=false:" .. tostring(chamberWhy)
    end
    return true, loadedStatus .. ";chambered=false:not_requested"
end

-- v28ct: direct-fire/firearm-authority bridge integration intentionally removed.
-- The public Workshop build now requires only the core combat/render Java agents.
-- Spouse firearm work below remains Lua inventory handling with cosmetic timed actions.
local function firearmFiringBridgeRemoved()
    return true
end


local function carrySelected(playerIndex, selected)
    local player, spouse, reason = getNearbySpouse(playerIndex, 4.25)
    if not player or not spouse then F.stats.blocked = F.stats.blocked + 1; return false, reason end
    local moved = 0
    for _, item in ipairs(selected or {}) do
        if isSupported(item) then
            local ok = moveToSpouse(player, spouse, item)
            if ok then moved = moved + 1 end
        end
    end
    keepSpouseUnarmed(spouse)
    if moved > 0 then
        F.stats.carried = F.stats.carried + moved
        say(spouse, "I can carry it.", "carry")
        return true, "carried:" .. tostring(moved)
    end
    return false, "nothing_carried"
end

local function safetySelected(playerIndex, selected)
    local player, spouse, reason = getNearbySpouse(playerIndex, 4.25)
    if not player or not spouse then F.stats.blocked = F.stats.blocked + 1; return false, reason end
    local count = 0
    for _, item in ipairs(selected or {}) do
        if isFirearm(item) then
            moveToSpouse(player, spouse, item)
            local ok = makeFirearmSafe(spouse, item)
            if ok then count = count + 1 end
        end
    end
    if count > 0 then
        F.stats.safed = F.stats.safed + count
        say(spouse, "I will make this safe.", "safe")
        return true, "safed:" .. tostring(count)
    end
    return false, "no_firearm"
end

local function loadSelected(playerIndex, selected, returnToPlayer)
    local player, spouse, reason = getNearbySpouse(playerIndex, 4.25)
    if not player or not spouse then F.stats.blocked = F.stats.blocked + 1; return false, reason end

    local loaded, returned, chambered, chamberFailed = 0, 0, 0, 0
    local selectedHasFirearm = false

    -- Move selected work items to spouse first.
    for _, item in ipairs(selected or {}) do
        if isFirearm(item) then selectedHasFirearm = true end
        if isSupported(item) then moveToSpouse(player, spouse, item) end
    end

    -- First load selected magazines.
    for _, item in ipairs(selected or {}) do
        if isMagazine(item) then
            local ok, why = loadMagazine(spouse, item)
            if ok then
                loaded = loaded + 1
                log("loaded magazine item=" .. tostring(fullType(item)) .. " result=" .. tostring(why))
            end
        end
    end

    -- Then load selected firearms from spouse-held magazines/ammo.
    -- "Load and Return" now chambers/racks one round when possible before hand-back.
    for _, item in ipairs(selected or {}) do
        if isFirearm(item) then
            local ok, why = loadFirearm(spouse, item, returnToPlayer == true)
            if ok then
                loaded = loaded + 1
                local whyText = tostring(why or "")
                if string.find(whyText, "chambered=true", 1, true) then
                    chambered = chambered + 1
                elseif returnToPlayer and string.find(whyText, "chambered=false", 1, true) then
                    chamberFailed = chamberFailed + 1
                end
                log("loaded firearm item=" .. tostring(fullType(item)) .. " return=" .. tostring(returnToPlayer == true) .. " result=" .. whyText)
                if returnToPlayer then
                    moveToPlayer(spouse, player, item)
                    returned = returned + 1
                end
            else
                log("load firearm failed item=" .. tostring(fullType(item)) .. " return=" .. tostring(returnToPlayer == true) .. " why=" .. tostring(why))
            end
        end
    end

    keepSpouseUnarmed(spouse)
    if loaded > 0 then
        F.stats.loaded = F.stats.loaded + loaded
        F.stats.returned = F.stats.returned + returned
        F.stats.chambered = (F.stats.chambered or 0) + chambered
        if returnToPlayer then
            if chambered > 0 then
                say(spouse, "Reloading. I chambered a round and will hand it back.", "loadReturnChambered")
            elseif chamberFailed > 0 then
                say(spouse, "Reloading. I loaded it, but I could not chamber a round.", "loadReturnNoChamber")
            else
                say(spouse, "Reloading. I will hand it back.", "loadReturn")
            end
        else
            if selectedHasFirearm then
                say(spouse, "On it. Reloading.", "load")
            else
                say(spouse, "On it. Reloading.", "loadAmmo")
            end
        end
        return true, "loaded:" .. tostring(loaded) .. ";returned=" .. tostring(returned) .. ";chambered=" .. tostring(chambered) .. ";chamberFailed=" .. tostring(chamberFailed)
    end

    -- If only ammo/boxes were selected, attempt to fill spouse-held matching magazines.
    local inv = safe("spouseInv", function() return spouse:getInventory() end, nil)
    if inv then
        safe("fillHeldMags", function()
            local items = inv:getItems()
            for i = 0, items:size() - 1 do
                local mag = items:get(i)
                if isMagazine(mag) then
                    local ok, why = loadMagazine(spouse, mag)
                    if ok then
                        loaded = loaded + 1
                        log("loaded held magazine item=" .. tostring(fullType(mag)) .. " result=" .. tostring(why))
                    end
                end
            end
            return true
        end, nil)
    end
    if loaded > 0 then
        F.stats.loaded = F.stats.loaded + loaded
        say(spouse, "On it. Reloading.", "loadAmmo")
        return true, "loaded_held_mags:" .. tostring(loaded)
    end

    return false, "nothing_loaded"
end

local function unloadSelected(playerIndex, selected)
    local player, spouse, reason = getNearbySpouse(playerIndex, 4.25)
    if not player or not spouse then F.stats.blocked = F.stats.blocked + 1; return false, reason end
    local count = 0
    for _, item in ipairs(selected or {}) do
        if isSupported(item) then moveToSpouse(player, spouse, item) end
        if isMagazine(item) then
            local ok = unloadMagazine(spouse, item)
            if ok then count = count + 1 end
        elseif isFirearm(item) then
            local ok = makeFirearmSafe(spouse, item)
            if ok then count = count + 1 end
        end
    end
    keepSpouseUnarmed(spouse)
    if count > 0 then
        F.stats.unloaded = F.stats.unloaded + count
        say(spouse, "I will make this safe.", "unload")
        return true, "unloaded:" .. tostring(count)
    end
    return false, "nothing_unloaded"
end



--------------------------------------------------
-- ANIMATED FIREARM WORK QUEUE + RELOADING XP
--------------------------------------------------

local function parseFirstNumber(textValue, key)
    local s = tostring(textValue or "")
    local pattern = tostring(key or "") .. "[:=](%d+)"
    local n1 = tonumber(string.match(s, pattern))
    if n1 then return n1 end
    return tonumber(string.match(s, "(%d+)")) or 1
end

local function grantReloadXp(spouse, operation, resultText)
    if WolfBond.Config.spouseFirearmReloadXpEnabled ~= true then return 0 end
    if not spouse or not addXp or not Perks or not Perks.Reloading then return 0 end

    local op = tostring(operation or "")
    local xp = 0
    local count = math.max(1, parseFirstNumber(resultText, "loaded"))

    if op == "load" or op == "load_mag" then
        xp = 1.25 * count
    elseif op == "load_return" then
        xp = 1.75 * count
    elseif op == "unload" or op == "safe" then
        xp = 0.50 * count
    else
        return 0
    end

    local level = safe("reloadXpLevel", function()
        if spouse.getPerkLevel then return spouse:getPerkLevel(Perks.Reloading) end
        return 0
    end, 0) or 0
    if level < 5 then xp = xp * 2.0 end
    if xp > 8 then xp = 8 end

    local ok = safe("addReloadXp", function()
        addXp(spouse, Perks.Reloading, xp)
        return true
    end, false) == true

    if ok then
        F.stats.xpGranted = (F.stats.xpGranted or 0) + xp
        log("reload xp granted spouse=" .. tostring(itemName(spouse)) .. " op=" .. tostring(op) .. " xp=" .. tostring(xp) .. " result=" .. tostring(resultText))
        return xp
    end
    return 0
end

local function firstSelected(selected, predicate)
    for _, item in ipairs(selected or {}) do
        local ok, yes = pcall(predicate, item)
        if ok and yes then return item end
    end
    return nil
end

local function selectionHas(selected, predicate)
    return firstSelected(selected, predicate) ~= nil
end

local function reloadTypeOf(gun)
    return safe("reloadTypeOf", function()
        if gun and gun.getWeaponReloadType then return tostring(gun:getWeaponReloadType()) end
        return ""
    end, "")
end

local function displayItemForSelection(selected)
    local firearm = firstSelected(selected, isFirearm)
    if firearm then return firearm end
    local mag = firstSelected(selected, isMagazine)
    if mag then return mag end
    for _, item in ipairs(selected or {}) do
        if item then return item end
    end
    return nil
end

local function addStep(steps, step)
    if step then steps[#steps + 1] = step end
end

local function selectedCountByFullType(selected, fullTypeName)
    if not selected or not fullTypeName then return 0 end
    local count = 0
    for _, item in ipairs(selected or {}) do
        if item and fullType(item) == fullTypeName then
            count = count + 1
        end
    end
    return count
end

local function selectedAmmoBoxRounds(selected, ammoFullType)
    if not selected or not ammoFullType then return 0 end
    local count = 0
    for _, item in ipairs(selected or {}) do
        local data = item and AMMO_BOXES[fullType(item)] or nil
        if data and data.ammo == ammoFullType then
            count = count + asInt(data.count or 0, 0)
        end
    end
    return count
end

local function inventoryAmmoBoxRounds(inv, ammoFullType)
    if not inv or not ammoFullType then return 0 end
    local count = 0
    for boxType, data in pairs(AMMO_BOXES) do
        if data and data.ammo == ammoFullType then
            count = count + (getCount(inv, boxType) * asInt(data.count or 0, 0))
        end
    end
    return count
end

local function plannedMagazineRoundCount(spouse, selected, mag)
    if not mag then return 0 end
    local ammo = ammoTypeKey(mag)
    if not ammo then return 0 end
    local maxAmmo = asNumber(safe("plannedMagMax", function() return mag:getMaxAmmo() end, 0), 0)
    local current = asNumber(safe("plannedMagCur", function() return mag:getCurrentAmmoCount() end, 0), 0)
    local needed = math.max(0, maxAmmo - current)
    if needed <= 0 then return 0 end

    local inv = safe("plannedSpouseInv", function()
        if spouse and spouse.getInventory then return spouse:getInventory() end
        return nil
    end, nil)
    local available = 0
    available = available + selectedCountByFullType(selected, ammo)
    available = available + selectedAmmoBoxRounds(selected, ammo)
    if inv then
        available = available + getCount(inv, ammo)
        available = available + inventoryAmmoBoxRounds(inv, ammo)
    end

    if available <= 0 then return 0 end
    return math.min(needed, available)
end

local function magazineLoopDuration(rounds, fallback)
    rounds = asInt(rounds, 0)
    fallback = asInt(fallback or 95, 95)
    if rounds <= 0 then return fallback end

    local perRound = asNumber(WolfBond and WolfBond.Config and WolfBond.Config.spouseFirearmTicksPerMagazineRound, 38)
    if perRound < 12 then perRound = 12 end
    if perRound > 120 then perRound = 120 end

    local overhead = asNumber(WolfBond and WolfBond.Config and WolfBond.Config.spouseFirearmMagazinePrepBaseTicks, 45)
    if overhead < 0 then overhead = 0 end
    if overhead > 240 then overhead = 240 end

    local raw = math.floor(overhead + (rounds * perRound))
    if raw < fallback then raw = fallback end
    return raw
end

local function buildVisualSteps(operation, selected, spouse)
    local op = tostring(operation or "")
    local steps = {}
    local gun = firstSelected(selected, isFirearm)
    local mag = firstSelected(selected, isMagazine)
    local handItem = displayItemForSelection(selected)
    local hasMag = mag ~= nil
    local hasFirearm = gun ~= nil
    local hasAmmoish = selectionHas(selected, function(item) return isLooseAmmo(item) or isAmmoBox(item) end)
    local plannedMagRounds = plannedMagazineRoundCount(spouse, selected, mag)

    if op == "carry" then
        addStep(steps, {
            visual = "handoff_carry",
            actionAnim = "AnimalLure",
            primaryItem = handItem,
            duration = 65,
            reportEvent = false,
            maxRange = 4.75,
        })
        return steps
    end


    if op == "safe" then
        addStep(steps, {
            visual = "make_safe_unload",
            actionAnim = "Reload",
            gun = gun,
            primaryItem = gun,
            weaponReloadType = reloadTypeOf(gun),
            isUnloading = true,
            duration = 95,
            maxRange = 4.75,
        })
        return steps
    end

    if op == "unload" then
        if hasMag and not hasFirearm then
            addStep(steps, {
                visual = "remove_bullets_from_magazine",
                actionAnim = "RemoveBullets",
                secondaryModel = "GunMagazine",
                loadingLoop = true,
                plannedRounds = asNumber(safe("plannedUnloadMagCur", function() return mag:getCurrentAmmoCount() end, 0), 0),
                duration = magazineLoopDuration(asNumber(safe("plannedUnloadMagCur", function() return mag:getCurrentAmmoCount() end, 0), 0), 95),
                maxRange = 4.75,
            })
        else
            addStep(steps, {
                visual = "unload_firearm",
                actionAnim = "Reload",
                gun = gun,
                primaryItem = gun or handItem,
                weaponReloadType = reloadTypeOf(gun),
                isUnloading = true,
                duration = 95,
                maxRange = 4.75,
            })
        end
        return steps
    end

    if op == "load_mag" or (op == "load" and hasMag and not hasFirearm) or (op == "load" and hasAmmoish and not hasFirearm) then
        addStep(steps, {
            visual = "insert_bullets_in_magazine",
            actionAnim = "InsertBullets",
            secondaryModel = "GunMagazine",
            loadingLoop = true,
            plannedRounds = plannedMagRounds,
            duration = magazineLoopDuration(plannedMagRounds, 125),
            maxRange = 4.75,
        })
        return steps
    end

    if op == "load" then
        if hasMag or hasAmmoish then
            addStep(steps, {
                visual = "prep_magazine",
                actionAnim = "InsertBullets",
                secondaryModel = "GunMagazine",
                loadingLoop = true,
                plannedRounds = plannedMagRounds,
                duration = magazineLoopDuration(plannedMagRounds, 95),
                maxRange = 4.75,
            })
        end
        addStep(steps, {
            visual = "insert_magazine_or_rounds",
            actionAnim = "Reload",
            gun = gun,
            primaryItem = gun or handItem,
            weaponReloadType = reloadTypeOf(gun),
            isLoading = true,
            duration = 115,
            maxRange = 4.75,
        })
        return steps
    end

    if op == "load_return" then
        if hasMag or hasAmmoish then
            addStep(steps, {
                visual = "prep_magazine",
                actionAnim = "InsertBullets",
                secondaryModel = "GunMagazine",
                loadingLoop = true,
                plannedRounds = plannedMagRounds,
                duration = magazineLoopDuration(plannedMagRounds, 95),
                maxRange = 4.75,
            })
        end
        addStep(steps, {
            visual = "insert_magazine_or_rounds",
            actionAnim = "Reload",
            gun = gun,
            primaryItem = gun or handItem,
            weaponReloadType = reloadTypeOf(gun),
            isLoading = true,
            duration = 110,
            maxRange = 4.75,
        })
        addStep(steps, {
            visual = "rack_chamber",
            actionAnim = "Reload",
            gun = gun,
            primaryItem = gun or handItem,
            weaponReloadType = reloadTypeOf(gun),
            isRacking = true,
            duration = 75,
            maxRange = 4.75,
        })
        addStep(steps, {
            visual = "handoff_return",
            actionAnim = "AnimalLure",
            primaryItem = gun or handItem,
            duration = 60,
            reportEvent = false,
            maxRange = 4.75,
        })
        return steps
    end

    return steps
end

local function runFirearmWorkNow(spouse, operation, runner, selected)
    local ok, result = false, "missing_runner"
    if type(runner) == "function" then
        ok, result = runner(selected)
    end
    if ok == true then
        F.stats.animCompleted = (F.stats.animCompleted or 0) + 1
        grantReloadXp(spouse, operation, result)
    end
    return ok, result
end

local function queueFirearmWork(playerIndex, selected, operation, runner)
    local player, spouse, reason = getNearbySpouse(playerIndex, 4.25)
    if not player or not spouse then
        F.stats.blocked = (F.stats.blocked or 0) + 1
        return false, reason
    end

    if WolfBond.Config.spouseFirearmAnimationsEnabled ~= true
        or not ISTimedActionQueue
        or not ISTimedActionQueue.add
        or not WolfBondSpouseFirearmWorkAction then
        if WolfBond.Config.spouseFirearmAnimationFallbackInstant == false then
            return false, "animation_unavailable"
        end
        return runFirearmWorkNow(spouse, operation, runner, selected)
    end

    local steps = buildVisualSteps(operation, selected, spouse)
    if #steps <= 0 then
        return runFirearmWorkNow(spouse, operation, runner, selected)
    end

    local seq = { cancelled = false, operation = tostring(operation or "firearm_work") }
    local finalIndex = #steps
    for i, step in ipairs(steps) do
        step.operation = tostring(operation or "firearm_work")
        step.index = i
        step.count = finalIndex
        step.onCancel = function(action)
            if seq then
                seq.cancelled = true
                seq.cancelReason = tostring(operation or "firearm_work") .. "_cancelled"
            end
        end
        if i == finalIndex then
            step.onComplete = function(action)
                if seq and seq.cancelled == true then return false, seq.cancelReason or "cancelled" end
                return runFirearmWorkNow(spouse, operation, runner, selected)
            end
        end
        ISTimedActionQueue.add(WolfBondSpouseFirearmWorkAction:new(spouse, step, player, seq))
    end

    local plannedRounds = 0
    for _, st in ipairs(steps) do
        plannedRounds = plannedRounds + asInt(st.plannedRounds or 0, 0)
    end

    F.stats.animQueued = (F.stats.animQueued or 0) + #steps
    F.stats.last = "queued_animation:" .. tostring(operation) .. ":steps=" .. tostring(#steps) .. ":plannedRounds=" .. tostring(plannedRounds)
        .. ":deterministicCycles=" .. tostring(WolfBond and WolfBond.Config and WolfBond.Config.spouseFirearmDeterministicMagazineCycles)
    log(F.stats.last)
    return true, F.stats.last
end

local function addTooltip(opt, text)
    if not opt or not ISToolTip then return end
    opt.toolTip = ISToolTip:new()
    opt.toolTip:initialise()
    opt.toolTip.description = tostring(text or "")
end

function F.OnFillInventoryObjectContextMenu(playerIndex, context, items)
    if not context or not items then return end
    local list = normalizeItems(items)
    if #list <= 0 then return end

    local supported, firearms, mags, ammoish = {}, 0, 0, 0
    for _, item in ipairs(list) do
        local okSupported, yesSupported = pcall(isSupported, item)
        if okSupported and yesSupported then
            table.insert(supported, item)
            local okFirearm, yesFirearm = pcall(isFirearm, item)
            local okMag, yesMag = pcall(isMagazine, item)
            local okLoose, yesLoose = pcall(isLooseAmmo, item)
            local okBox, yesBox = pcall(isAmmoBox, item)
            if okFirearm and yesFirearm then firearms = firearms + 1
            elseif okMag and yesMag then mags = mags + 1
            elseif (okLoose and yesLoose) or (okBox and yesBox) then ammoish = ammoish + 1 end
        elseif not okSupported then
            F.stats.failed = (F.stats.failed or 0) + 1
            F.stats.last = "context_scan_error:" .. tostring(yesSupported)
            log("context scan skipped unsupported item err=" .. tostring(yesSupported))
        end
    end
    if #supported <= 0 then return end

    local player, spouse, reason = getNearbySpouse(playerIndex, 4.25)
    local near = player and spouse
    local spouseName = spouse and itemName(spouse) or "spouse"

    local rootOpt = context:addOption("Spouse Firearm / Ammo")
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(rootOpt, sub)

    local carry = sub:addOption("Carry selected", supported, function(sel) queueFirearmWork(playerIndex, sel, "carry", function(s) return carrySelected(playerIndex, s) end) end)
    if not near then carry.notAvailable = true; addTooltip(carry, "Move closer to your spouse to hand over firearms or ammunition.")
    else addTooltip(carry, "Ask your spouse to carry the selected firearm, magazine, ammunition, or ammo box without equipping it.") end

    if firearms > 0 then
        local safeOpt = sub:addOption("Make firearm safe", supported, function(sel) queueFirearmWork(playerIndex, sel, "safe", function(s) return safetySelected(playerIndex, s) end) end)
        if not near then safeOpt.notAvailable = true; addTooltip(safeOpt, "Move closer to your spouse.")
        else addTooltip(safeOpt, "Ask your spouse to unload and clear the selected firearm, then keep it stowed.") end

        local loadOpt = sub:addOption("Load", supported, function(sel) queueFirearmWork(playerIndex, sel, "load", function(s) return loadSelected(playerIndex, s, false) end) end)
        if not near then loadOpt.notAvailable = true; addTooltip(loadOpt, "Move closer to your spouse.")
        else addTooltip(loadOpt, "Ask your spouse to prepare the firearm and keep it stowed.") end

        local loadReturn = sub:addOption("Load and Return", supported, function(sel) queueFirearmWork(playerIndex, sel, "load_return", function(s) return loadSelected(playerIndex, s, true) end) end)
        if not near then loadReturn.notAvailable = true; addTooltip(loadReturn, "Move closer to your spouse.")
        else addTooltip(loadReturn, "Ask your spouse to load, chamber if possible, and hand the firearm back.") end

    end

    if mags > 0 or ammoish > 0 then
        local loadMag = sub:addOption("Load magazine(s)", supported, function(sel) queueFirearmWork(playerIndex, sel, "load_mag", function(s) return loadSelected(playerIndex, s, false) end) end)
        if not near then loadMag.notAvailable = true; addTooltip(loadMag, "Move closer to your spouse.")
        else addTooltip(loadMag, "Ask your spouse to fill magazines and open ammo boxes as needed.") end
    end

    if mags > 0 then
        local unloadMag = sub:addOption("Unload magazine(s)", supported, function(sel) queueFirearmWork(playerIndex, sel, "unload", function(s) return unloadSelected(playerIndex, s) end) end)
        if not near then unloadMag.notAvailable = true; addTooltip(unloadMag, "Move closer to your spouse.")
        else addTooltip(unloadMag, "Ask your spouse to unload selected magazines into their inventory as loose rounds.") end
    end

    F.stats.opened = (F.stats.opened or 0) + 1
    F.stats.last = "menu:firearms=" .. tostring(firearms) .. ";mags=" .. tostring(mags) .. ";ammo=" .. tostring(ammoish) .. ";near=" .. tostring(near)
end

function F.PrintState()
    print("===== WolfBond Spouse Firearm Safety =====")
    print("version=" .. tostring(F.version))
    print("stats opened=" .. tostring(F.stats.opened)
        .. " carried=" .. tostring(F.stats.carried)
        .. " safed=" .. tostring(F.stats.safed)
        .. " loaded=" .. tostring(F.stats.loaded)
        .. " unloaded=" .. tostring(F.stats.unloaded)
        .. " returned=" .. tostring(F.stats.returned)
        .. " chambered=" .. tostring(F.stats.chambered)
        .. " blocked=" .. tostring(F.stats.blocked)
        .. " failed=" .. tostring(F.stats.failed)
        .. " animQueued=" .. tostring(F.stats.animQueued)
        .. " animCompleted=" .. tostring(F.stats.animCompleted)
        .. " xpGranted=" .. tostring(F.stats.xpGranted)
        .. " last=" .. tostring(F.stats.last))
    print("policy=carry/safe/load/unload allowed; cosmetic reload/rack/handoff animations queued before mutation; Reloading XP granted to spouse on completed firearm work; firearm firing/equip bridge removed for public two-JAR profile")
    print("publicJarProfile=core_combat_plus_render_only firearmJarRequired=false firearmFiringBridgeRemoved=" .. tostring(firearmFiringBridgeRemoved()))
    print("animationManualTimer=" .. tostring(WolfBond and WolfBond.Config and WolfBond.Config.spouseFirearmManualReloadTimer)
        .. " durationScale=" .. tostring(WolfBond and WolfBond.Config and WolfBond.Config.spouseFirearmDurationScale)
        .. " magRoundTicks=" .. tostring(WolfBond and WolfBond.Config and WolfBond.Config.spouseFirearmTicksPerMagazineRound)
        .. " maxDurationTicks=" .. tostring(WolfBond and WolfBond.Config and WolfBond.Config.spouseFirearmMaxDurationTicks)
        .. " deterministicMagazineCycles=" .. tostring(WolfBond and WolfBond.Config and WolfBond.Config.spouseFirearmDeterministicMagazineCycles))
    local p0, s0 = getNearbySpouse(0, 8.0)
    if s0 then
        local lvl = safe("printReloadLevel", function()
            if s0.getPerkLevel and Perks and Perks.Reloading then return s0:getPerkLevel(Perks.Reloading) end
            return 0
        end, 0) or 0
        local md = s0.getModData and s0:getModData() or nil
        local a = md and md.WolfBondLastFirearmWorkAnim or nil
        if a then
            print("spouseReloadingLevel=" .. tostring(lvl)
                .. " lastAnim=" .. tostring(a.operation) .. "/" .. tostring(a.visual)
                .. " step=" .. tostring(a.index) .. "/" .. tostring(a.count)
                .. " durationTicks=" .. tostring(a.durationTicks)
                .. " plannedRounds=" .. tostring(a.plannedRounds)
                .. " visualCycles=" .. tostring(a.visualCyclesCompleted)
                .. " visualCycleTicks=" .. tostring(a.visualCycleTicks)
                .. " deterministicCycles=" .. tostring(a.deterministicCycles)
                .. " elapsedTicks=" .. tostring(a.elapsedTicks)
                .. " speed=" .. tostring(a.reloadSkillSpeed)
                .. " skillStep=" .. tostring(a.skillStep)
                .. " completed=" .. tostring(a.completed))
        else
            print("spouseReloadingLevel=" .. tostring(lvl) .. " lastAnim=none")
        end
    else
        print("spouseReloadingLevel=unknown nearbySpouse=false")
    end
    print("===== End WolfBond Spouse Firearm Safety =====")
end

_G.WolfBond_PrintSpouseFirearmSafetyState = F.PrintState

if Events and Events.OnFillInventoryObjectContextMenu and F.eventRegistered ~= true then
    Events.OnFillInventoryObjectContextMenu.Add(F.OnFillInventoryObjectContextMenu)
    F.eventRegistered = true
end

print("[WolfBondSpouseFirearmSafety] loaded 0.1.36bj-v28ct-firearm-lua-only-no-direct-fire carry=true safe=true load=true loadReturn=true loadReturnChambers=true magazines=true ammoBoxes=true reloadRackHandoffAnimations=true spouseReloadingXP=true tokenizedFirearmDialogue=true hardcodedPetNames=false repeatedMagazineLoadCrashFix=true magazineTypeSuffixMatch=true manualReloadTimer=true visibleReloadSkillCurve=true magazineRoundVisualTiming=true deterministicMagazineCycles=true durationScaleDefault=1.25 magRoundTicksDefault=96 maxDurationTicksDefault=4200 animationFallbackInstant=true safeJavaNumbers=true contextCrashGuard=true firearmJarRequired=false firearmFiringBridgeRemoved=true publicJarProfile=coreCombatPlusRenderOnly noSpouseFirearmEquipOrFiring=true")
