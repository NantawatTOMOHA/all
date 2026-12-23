-- weapon profiles, inventory/equipment, spawn/adoption, public controls
TDDUPCompanionCore = TDDUPCompanionCore or {}
TDDUPCompanionCore.Private = TDDUPCompanionCore.Private or {}
local P = TDDUPCompanionCore.Private

-- v28dy: Marriage-owned ranged intent gates. These prevent melee re-equip from
-- stealing hands while the integrated firearm authority is aiming/staging a shot.
local function TDDUP_v28dyMarriageRangedIntentActive(npc)
    -- v28en: TDDUP no longer owns firearm/ranged intent; NPCFW owns firearms.
    return false
end

P.FIREARM_PROFILES = {
    ["Base.Pistol"] = {
        label = "m9_pistol",
        itemTypes = { "Base.Pistol" },
        ammoItems = { "Base.Bullets9mm", "Base.Bullets9mmBox", "Base.9mmClip" },
        clipSize = 15,
        twoHand = false,
        range = 15.0,
        holdTicks = 50,
        damageDelayTicks = 28,
        cooldownTicks = 96,
        worldSoundRadius = 30,
        soundNames = { "M9Shoot", "PistolShot", "Gunshot" }
    },
    ["Base.Pistol2"] = {
        label = "m1911_pistol",
        itemTypes = { "Base.Pistol2" },
        ammoItems = { "Base.Bullets45", "Base.Bullets45Box", "Base.45Clip" },
        clipSize = 15,
        twoHand = false,
        range = 12.0,
        holdTicks = 52,
        damageDelayTicks = 30,
        cooldownTicks = 102,
        worldSoundRadius = 50,
        soundNames = { "M1911Shoot", "M9Shoot", "PistolShot" }
    },
    ["Base.Pistol3"] = {
        label = "desert_eagle",
        itemTypes = { "Base.Pistol3" },
        ammoItems = { "Base.Bullets44", "Base.Bullets44Box", "Base.44Clip" },
        clipSize = 15,
        twoHand = false,
        range = 17.0,
        holdTicks = 56,
        damageDelayTicks = 32,
        cooldownTicks = 116,
        worldSoundRadius = 75,
        soundNames = { "DesertEagleShoot", "M9Shoot", "PistolShot" }
    },
    ["Base.Revolver"] = {
        label = "m625_revolver",
        itemTypes = { "Base.Revolver" },
        ammoItems = { "Base.Bullets357", "Base.Bullets357Box" },
        clipSize = 6,
        twoHand = false,
        range = 12.0,
        holdTicks = 56,
        damageDelayTicks = 32,
        cooldownTicks = 118,
        worldSoundRadius = 65,
        soundNames = { "M625Shoot", "PistolShot", "Gunshot" }
    },
    ["Base.Revolver_Long"] = {
        label = "magnum_revolver",
        itemTypes = { "Base.Revolver_Long" },
        ammoItems = { "Base.Bullets44", "Base.Bullets44Box" },
        clipSize = 6,
        twoHand = false,
        range = 18.0,
        holdTicks = 60,
        damageDelayTicks = 34,
        cooldownTicks = 128,
        worldSoundRadius = 75,
        soundNames = { "MagnumShoot", "M625Shoot", "PistolShot" }
    },
    ["Base.Revolver_Short"] = {
        label = "m36_revolver",
        itemTypes = { "Base.Revolver_Short" },
        ammoItems = { "Base.Bullets38", "Base.Bullets38Box" },
        clipSize = 6,
        twoHand = false,
        range = 8.0,
        holdTicks = 52,
        damageDelayTicks = 30,
        cooldownTicks = 108,
        worldSoundRadius = 25,
        soundNames = { "M36Shoot", "PistolShot", "Gunshot" }
    },
    ["Base.Shotgun"] = {
        label = "js2000_shotgun",
        itemTypes = { "Base.Shotgun", "Base.JS3T_Shotgun" },
        ammoItems = { "Base.ShotgunShells", "Base.ShotgunShellsBox" },
        clipSize = 6,
        twoHand = true,
        range = 12.0,
        holdTicks = 78,
        damageDelayTicks = 48,
        cooldownTicks = 172,
        worldSoundRadius = 200,
        soundNames = { "JS2000ShotgunShoot", "ShotgunShot", "ShotgunFire" }
    },
    ["Base.DoubleBarrelShotgun"] = {
        label = "double_barrel",
        itemTypes = { "Base.DoubleBarrelShotgun" },
        ammoItems = { "Base.ShotgunShells", "Base.ShotgunShellsBox" },
        clipSize = 2,
        twoHand = true,
        range = 15.0,
        holdTicks = 84,
        damageDelayTicks = 52,
        cooldownTicks = 192,
        worldSoundRadius = 200,
        soundNames = { "DoubleBarrelShotgunShoot", "ShotgunShot", "ShotgunFire" }
    },
    ["Base.ShotgunSawnoff"] = {
        label = "sawn_off_shotgun",
        itemTypes = { "Base.ShotgunSawnoff", "Base.DoubleBarrelShotgunSawnoff" },
        ammoItems = { "Base.ShotgunShells", "Base.ShotgunShellsBox" },
        clipSize = 2,
        twoHand = true,
        range = 9.0,
        holdTicks = 74,
        damageDelayTicks = 46,
        cooldownTicks = 166,
        worldSoundRadius = 200,
        soundNames = { "SawnOffJS2000ShotgunShoot", "SawnOffDoubleBarrelShotgunShoot", "ShotgunShot" }
    },
    ["Base.VarmintRifle"] = {
        label = "msr700_varmint",
        itemTypes = { "Base.VarmintRifle" },
        ammoItems = { "Base.556Bullets", "Base.556Box" },
        clipSize = 5,
        twoHand = true,
        range = 30.0,
        holdTicks = 68,
        damageDelayTicks = 40,
        cooldownTicks = 136,
        worldSoundRadius = 200,
        soundNames = { "MSR700Shoot", "RifleShot" }
    },
    ["Base.HuntingRifle"] = {
        label = "msr788_hunting",
        itemTypes = { "Base.HuntingRifle", "Base.MSR7T_Rifle" },
        ammoItems = { "Base.308Bullets", "Base.308Box" },
        clipSize = 5,
        twoHand = true,
        range = 30.0,
        holdTicks = 76,
        damageDelayTicks = 46,
        cooldownTicks = 156,
        worldSoundRadius = 200,
        soundNames = { "MSR788Shoot", "M14Shoot", "RifleShot" }
    },
    ["Base.AssaultRifle"] = {
        label = "m16_assault",
        itemTypes = { "Base.AssaultRifle" },
        ammoItems = { "Base.556Clip", "Base.556Bullets", "Base.556Box" },
        clipSize = 30,
        twoHand = true,
        range = 30.0,
        holdTicks = 60,
        damageDelayTicks = 34,
        cooldownTicks = 112,
        worldSoundRadius = 35,
        soundNames = { "M16Shoot", "RifleShot" }
    },
    ["Base.AssaultRifle2"] = {
        label = "m14_rifle",
        itemTypes = { "Base.AssaultRifle2" },
        ammoItems = { "Base.M14Clip", "Base.308Bullets", "Base.308Box" },
        clipSize = 20,
        twoHand = true,
        range = 30.0,
        holdTicks = 72,
        damageDelayTicks = 44,
        cooldownTicks = 150,
        worldSoundRadius = 30,
        soundNames = { "M14Shoot", "RifleShot" }
    },
    ["Base.JS14_Rifle"] = {
        label = "js14_rifle",
        itemTypes = { "Base.JS14_Rifle" },
        ammoItems = { "Base.JS14_Clip", "Base.556Bullets", "Base.556Box" },
        clipSize = 5,
        twoHand = true,
        range = 30.0,
        holdTicks = 68,
        damageDelayTicks = 40,
        cooldownTicks = 136,
        worldSoundRadius = 35,
        soundNames = { "JS14Shoot", "RifleShot" }
    },
    ["Base.L92_Carbine"] = {
        label = "l92_carbine",
        itemTypes = { "Base.L92_Carbine" },
        ammoItems = { "Base.Bullets357", "Base.Bullets357Box" },
        clipSize = 6,
        twoHand = true,
        range = 24.0,
        holdTicks = 64,
        damageDelayTicks = 38,
        cooldownTicks = 126,
        worldSoundRadius = 75,
        soundNames = { "L92Shoot", "RifleShot" }
    },
    ["Base.L94_Rifle"] = {
        label = "l94_rifle",
        itemTypes = { "Base.L94_Rifle" },
        ammoItems = { "Base.3030Bullets", "Base.3030Box" },
        clipSize = 6,
        twoHand = true,
        range = 30.0,
        holdTicks = 72,
        damageDelayTicks = 44,
        cooldownTicks = 150,
        worldSoundRadius = 200,
        soundNames = { "L94Shoot", "RifleShot" }
    },
    ["Base.TrapperCarbine"] = {
        label = "trapper_carbine",
        itemTypes = { "Base.TrapperCarbine" },
        ammoItems = { "Base.Bullets45", "Base.Bullets45Box" },
        clipSize = 8,
        twoHand = true,
        range = 20.0,
        holdTicks = 64,
        damageDelayTicks = 38,
        cooldownTicks = 126,
        worldSoundRadius = 50,
        soundNames = { "RifleShot", "M1911Shoot" }
    }
}

function P.firearmProfile(itemType)
    itemType = tostring(itemType or TDDUPCompanionCore.state.firearmItemType or "Base.Pistol")
    if P.FIREARM_PROFILES[itemType] then return P.FIREARM_PROFILES[itemType] end

    local lower = string.lower(itemType)
    if lower:find("doublebarrel") then return P.FIREARM_PROFILES["Base.DoubleBarrelShotgun"] end
    if lower:find("sawnoff") then return P.FIREARM_PROFILES["Base.ShotgunSawnoff"] end
    if lower:find("shotgun") then return P.FIREARM_PROFILES["Base.Shotgun"] end
    if lower:find("assaultrifle2", 1, true) or lower:find("m14", 1, true) then return P.FIREARM_PROFILES["Base.AssaultRifle2"] end
    if lower:find("assault", 1, true) or lower:find("m16", 1, true) then return P.FIREARM_PROFILES["Base.AssaultRifle"] end
    if lower:find("hunting") or lower:find("msr788") then return P.FIREARM_PROFILES["Base.HuntingRifle"] end
    if lower:find("varmint") or lower:find("msr700") then return P.FIREARM_PROFILES["Base.VarmintRifle"] end
    if lower:find("revolver_long") or lower:find("magnum") then return P.FIREARM_PROFILES["Base.Revolver_Long"] end
    if lower:find("revolver_short") or lower:find("m36") then return P.FIREARM_PROFILES["Base.Revolver_Short"] end
    if lower:find("revolver") then return P.FIREARM_PROFILES["Base.Revolver"] end
    if lower:find("pistol2") or lower:find("1911") then return P.FIREARM_PROFILES["Base.Pistol2"] end
    if lower:find("pistol3") or lower:find("eagle") then return P.FIREARM_PROFILES["Base.Pistol3"] end

    return P.FIREARM_PROFILES["Base.Pistol"]
end

function P.firearmProfileForWeapon(weapon)
    return P.firearmProfile(P.itemFullType(weapon) or TDDUPCompanionCore.state.firearmItemType or "Base.Pistol")
end

function P.shouldEquipBothHands(item)
    if not item then return false end
    local result = false
    pcall(function()
        if item.isTwoHandWeapon and item:isTwoHandWeapon() then result = true end
    end)
    pcall(function()
        if item.isRequiresEquippedBothHands and item:isRequiresEquippedBothHands() then result = true end
    end)
    pcall(function()
        if item.getRequiresEquippedBothHands and item:getRequiresEquippedBothHands() then result = true end
    end)
    local text = P.itemDisplayText(item)
    if text:find("rifle", 1, true) or text:find("shotgun", 1, true) or text:find("spear", 1, true)
        or text:find("bat", 1, true) or text:find("crowbar", 1, true) or text:find("shovel", 1, true)
        or text:find("axe", 1, true) then
        result = true
    end
    return result
end

function P.looksLikeMeleeWeapon(item)
    if not item or P.isRangedWeapon(item) then return false end
    local text = P.itemDisplayText(item)
    if text:find("weapon", 1, true) or text:find("melee", 1, true) or text:find("knife", 1, true)
        or text:find("blade", 1, true) or text:find("axe", 1, true) or text:find("hatchet", 1, true)
        or text:find("spear", 1, true) or text:find("bat", 1, true) or text:find("crowbar", 1, true)
        or text:find("hammer", 1, true) or text:find("wrench", 1, true) or text:find("pipe", 1, true)
        or text:find("club", 1, true) or text:find("nightstick", 1, true) or text:find("machete", 1, true)
        or text:find("katana", 1, true) or text:find("cleaver", 1, true) or text:find("shovel", 1, true) then
        return true
    end
    local maxDamage = P.tryItemNumber(item, "getMaxDamage", 0) or 0
    local maxRange = P.tryItemNumber(item, "getMaxRange", 0) or 0
    return maxDamage > 0 or maxRange > 0
end

function P.weaponKind(item)
    if not item then return "barehand" end
    if P.isRangedWeapon(item) then
        if TDDUPCompanionCore.state and TDDUPCompanionCore.state.firearmSystemsEnabled == true then
            return "firearm"
        end
        return "retired_firearm"
    end
    if P.looksLikeMeleeWeapon(item) then return "melee" end
    return "other"
end

function P.weaponAttackRange(weapon)
    if P.isRangedWeapon(weapon) and TDDUPCompanionCore.state.firearmSystemsEnabled == true then
        local profile = P.firearmProfileForWeapon(weapon)
        local maxRange = P.tryItemNumber(weapon, "getMaxRange", profile and profile.range or TDDUPCompanionCore.DEFAULTS.firearmAttackRange)
        maxRange = tonumber(maxRange or 0) or 0
        if maxRange <= 0 then maxRange = profile and profile.range or TDDUPCompanionCore.DEFAULTS.firearmAttackRange end
        return math.min(maxRange, TDDUPCompanionCore.DEFAULTS.firearmMaxRange or 30.0)
    end

    if weapon then
        local maxRange = P.tryItemNumber(weapon, "getMaxRange", TDDUPCompanionCore.DEFAULTS.attackRange) or TDDUPCompanionCore.DEFAULTS.attackRange
        maxRange = math.max(maxRange, TDDUPCompanionCore.DEFAULTS.attackRange or 1.45)
        return math.min(maxRange + 0.35, TDDUPCompanionCore.DEFAULTS.meleeWeaponAttackRange or 2.50)
    end

    return TDDUPCompanionCore.DEFAULTS.attackRange or 1.45
end

function P.attackCooldownForWeapon(weapon)
    if P.isRangedWeapon(weapon) and TDDUPCompanionCore.state.firearmSystemsEnabled == true then
        local profile = P.firearmProfileForWeapon(weapon)
        return profile and profile.cooldownTicks or TDDUPCompanionCore.state.firearmDefaultCooldownTicks or 42
    end
    return TDDUPCompanionCore.DEFAULTS.attackCooldownTicks or 45
end

function P.attackHoldTicksForWeapon(weapon)
    if P.isRangedWeapon(weapon) and TDDUPCompanionCore.state.firearmSystemsEnabled == true then
        local profile = P.firearmProfileForWeapon(weapon)
        local holdTicks = profile and profile.holdTicks or TDDUPCompanionCore.state.firearmHoldAttackTicks or 30
        if TDDUPCompanionCore.state.firearmAimHoldMode == "long" then
            holdTicks = math.max(holdTicks, 56)
        end
        return holdTicks
    end
    return TDDUPCompanionCore.state.holdAttackTicks or 18
end

function P.damageDelayTicksForWeapon(weapon)
    if P.isRangedWeapon(weapon) and TDDUPCompanionCore.state.firearmSystemsEnabled == true then
        local profile = P.firearmProfileForWeapon(weapon)
        return profile and profile.damageDelayTicks or TDDUPCompanionCore.state.firearmDamageDelayTicks or 9
    end
    return TDDUPCompanionCore.state.damageDelayTicks or 8
end

function P.scoreInventoryWeapon(npc, item, desiredMode)
    if not item then return -999999, "nil" end
    local kind = P.weaponKind(item)
    if desiredMode == "firearm" and kind ~= "firearm" then return -999999, "notFirearm" end
    if desiredMode == "melee" and kind ~= "melee" then return -999999, "notMelee" end
    if kind == "retired_firearm" then return -999999, "firearmRetired" end
    if kind == "other" then return -999999, "notWeapon" end

    local minD = P.tryItemNumber(item, "getMinDamage", 0) or 0
    local maxD = P.tryItemNumber(item, "getMaxDamage", 0) or 0
    local maxRange = P.tryItemNumber(item, "getMaxRange", 0) or 0
    local condition = P.tryItemNumber(item, "getCondition", 10) or 10
    local conditionMax = P.tryItemNumber(item, "getConditionMax", 10) or 10
    local condRatio = 1.0
    if conditionMax > 0 then condRatio = math.max(0.1, math.min(1.0, condition / conditionMax)) end

    local skill = 0
    local text = P.itemDisplayText(item)
    if kind == "firearm" then
        skill = P.tryPerkLevel(npc, { "Aiming", "Aim" }) + (P.tryPerkLevel(npc, { "Reloading" }) * 0.25)
    elseif text:find("axe", 1, true) then
        skill = P.tryPerkLevel(npc, { "Axe" })
    elseif text:find("spear", 1, true) then
        skill = P.tryPerkLevel(npc, { "Spear" })
    elseif text:find("katana", 1, true) or text:find("machete", 1, true) or text:find("longblade", 1, true) or text:find("long blade", 1, true) then
        skill = P.tryPerkLevel(npc, { "LongBlade", "Long Blade" })
    elseif text:find("knife", 1, true) or text:find("screwdriver", 1, true) or text:find("smallblade", 1, true) or text:find("small blade", 1, true) then
        skill = P.tryPerkLevel(npc, { "SmallBlade", "Small Blade" })
    elseif text:find("hammer", 1, true) or text:find("wrench", 1, true) or text:find("smallblunt", 1, true) or text:find("small blunt", 1, true) then
        skill = P.tryPerkLevel(npc, { "SmallBlunt", "Small Blunt" })
    else
        skill = P.tryPerkLevel(npc, { "Blunt" })
    end

    local damage = ((minD or 0) + ((maxD or 0) * 2.0)) / 3.0
    if kind == "firearm" and damage <= 0 then damage = 0.65 end
    if kind == "melee" and damage <= 0 then damage = 0.15 end

    local score = (skill * 10000.0) + (damage * 100.0) + (maxRange * 2.0) + (condRatio * 15.0)
    if text:find("broken", 1, true) then score = score - 2000 end
    return score, tostring(kind) .. ":skill=" .. tostring(skill) .. ":damage=" .. tostring(damage) .. ":range=" .. tostring(maxRange)
end

function P.findBestInventoryWeapon(npc, mode)
    if not npc then return nil, -999999, "noNpc" end

    local inv = nil
    pcall(function() inv = npc:getInventory() end)
    if not inv then return nil, -999999, "noInventory" end

    local items = nil
    pcall(function() if inv.getItems then items = inv:getItems() end end)
    if not items then return nil, -999999, "noItems" end

    local best = nil
    local bestScore = -999999
    local bestReason = "none"
    local size = 0
    pcall(function() size = items:size() end)
    for i = 0, (size or 0) - 1 do
        local item = nil
        pcall(function() item = items:get(i) end)
        local score, reason = P.scoreInventoryWeapon(npc, item, mode)
        if score > bestScore then
            best = item
            bestScore = score
            bestReason = reason
        end
    end

    return best, bestScore, bestReason
end

local function TDDUP_v28gkSetRangedIntent(npc, active, status, weapon, zombie, distance)
    local md = nil
    pcall(function() if npc and npc.getModData then md = npc:getModData() end end)
    if not md then return end
    if TDDUPCompanionCore.state and TDDUPCompanionCore.state.firearmSystemsEnabled ~= true then
        active = false
        status = status or "firearms-retired"
    end
    md.TDDUPMarriageRangedIntentActive = active == true
    md.TDDUPFirearmAutoSwapStatus = tostring(status or (active and "active" or "inactive"))
    md.TDDUPFirearmAutoSwapDistance = tonumber(distance or 999999) or 999999
    md.TDDUPFirearmAutoSwapWeapon = P.itemFullType and P.itemFullType(weapon) or nil
    md.TDDUPFirearmAutoSwapTargetId = P.objectIdSafe and P.objectIdSafe(zombie) or nil
end

local function TDDUP_v28gkFirearmSwapLog(status)
    local state = TDDUPCompanionCore.state
    local tick = tonumber(state.tick or 0) or 0
    local text = tostring(status or "unknown")
    local key = text:match("^[^ ]+") or text
    local every = tonumber(state.firearmAutoSwapLogEveryTicks or 90) or 90
    if state.lastFirearmAutoSwapStatusKey ~= key
            or (tick - (state.lastFirearmAutoSwapLogTick or -9999)) >= every then
        state.lastFirearmAutoSwapStatusKey = key
        state.lastFirearmAutoSwapStatus = text
        state.lastFirearmAutoSwapLogTick = tick
        print("[TDDUP v28gk] firearm-auto-swap:" .. text)
    end
end

function P.findNearestFirearmSwapThreat(npc, player, radius)
    if not npc or not npc.getSquare or not npc:getSquare() then return nil, 999999, 0, 999999, 0 end
    radius = tonumber(radius or TDDUPCompanionCore.DEFAULTS.firearmAttackRange or 15.0) or 15.0
    if radius <= 0 then return nil, 999999, 0, 999999, 0 end

    local state = TDDUPCompanionCore.state or {}
    local minDistance = tonumber(state.firearmAutoSwapMinDistance or 5.25) or 5.25
    local clearanceDistance = tonumber(state.firearmAutoSwapClearanceDistance or minDistance) or minDistance
    if clearanceDistance > minDistance then clearanceDistance = minDistance end
    local preferredMin = tonumber(state.firearmAutoSwapPreferredMinDistance or minDistance) or minDistance
    if preferredMin < minDistance then preferredMin = minDistance end
    local preferredMax = tonumber(state.firearmAutoSwapPreferredMaxDistance or radius) or radius
    if preferredMax < preferredMin then preferredMax = preferredMin end
    preferredMax = math.min(preferredMax, radius)
    local sweetSpot = (preferredMin + preferredMax) * 0.5

    local zombies = P.getZombieListSafe and P.getZombieListSafe() or nil
    local size = P.listSizeSafe and P.listSizeSafe(zombies) or 0
    local maxScan = tonumber(state.firearmAutoSwapMaxScanZombies or TDDUPCompanionCore.DEFAULTS.maxZombiesPerCombatScan or 48) or 48
    if size <= 0 then return nil, 999999, 0, 999999, 0 end
    if size > maxScan then size = maxScan end

    local best, bestDist, bestScore = nil, 999999, 999999
    local nearestDist = 999999
    local count = 0
    local safeCount = 0
    for i = 0, size - 1 do
        local zombie = P.listGetSafe and P.listGetSafe(zombies, i) or nil
        if P.zombieIsValid and P.zombieIsValid(zombie) then
            local dz = 999
            pcall(function() dz = math.abs((zombie:getZ() or 0) - (npc:getZ() or 0)) end)
            if dz <= 0.1 then
                local dn = P.dist2(npc, zombie)
                local dp = 999999
                if player then
                    local pdz = 999
                    pcall(function() pdz = math.abs((zombie:getZ() or 0) - (player:getZ() or 0)) end)
                    if pdz <= 0.1 then dp = P.dist2(player, zombie) end
                end
                local d = math.min(dn or 999999, dp or 999999)
                if d <= radius then
                    count = count + 1
                    if dn < nearestDist then
                        nearestDist = dn
                    end
                    if dn >= minDistance and dn <= radius then
                        local inPreferredBand = dn >= preferredMin and dn <= preferredMax
                        local score = math.abs(dn - sweetSpot)
                        if inPreferredBand then
                            safeCount = safeCount + 1
                        else
                            score = score + 100.0
                        end
                        if score < bestScore or (score == bestScore and dn < bestDist) then
                            bestScore = score
                            bestDist = dn
                            best = zombie
                        end
                    elseif dn < bestDist and best == nil then
                        best = zombie
                        bestDist = dn
                    end
                end
            end
        end
    end
    if nearestDist < clearanceDistance then
        return nil, 999999, count, nearestDist, safeCount
    end
    if best and bestDist >= minDistance then
        return best, bestDist, count, nearestDist, safeCount
    end
    return nil, 999999, count, nearestDist, safeCount
end

function P._retiredAutoEquipFirearmForThreat_v28gk(npc, brain, player)
    local state = TDDUPCompanionCore.state
    local tick = tonumber(state.tick or 0) or 0
    if state.firearmSystemsEnabled ~= true or state.firearmAutoSwapEnabled ~= true then
        TDDUP_v28gkSetRangedIntent(npc, false, "firearms-retired")
        return false, "firearms-retired"
    end
    if state.firearmAutoSwapEnabled == false then
        TDDUP_v28gkSetRangedIntent(npc, false, "disabled")
        return false, "disabled"
    end
    if tick < (tonumber(state.firearmAutoSwapMeleeLockUntil or -9999) or -9999) then
        TDDUP_v28gkSetRangedIntent(npc, false, "melee-lock")
        TDDUP_v28gkFirearmSwapLog("melee-lock until=" .. tostring(state.firearmAutoSwapMeleeLockUntil))
        return false, "melee-lock"
    end
    if P.currentROE and P.currentROE() == "passive" then
        TDDUP_v28gkSetRangedIntent(npc, false, "passive")
        return false, "passive"
    end

    local held = nil
    pcall(function() if npc and npc.getPrimaryHandItem then held = npc:getPrimaryHandItem() end end)
    local heldIsRanged = P.isRangedWeapon(held)
    local scanStride = tonumber((heldIsRanged and state.firearmAutoSwapHeldScanStrideTicks) or state.firearmAutoSwapScanStrideTicks or 18) or 18
    if scanStride < 1 then scanStride = 1 end
    local nextScanTick = tonumber(state.firearmAutoSwapNextScanTick or -9999) or -9999
    if tick < nextScanTick then
        if heldIsRanged then
            TDDUP_v28gkSetRangedIntent(npc, true, "scan-cooldown-ranged", held)
            return true, "scan-cooldown-ranged:until=" .. tostring(nextScanTick)
        end
        TDDUP_v28gkSetRangedIntent(npc, false, "scan-cooldown", held)
        return false, "scan-cooldown:until=" .. tostring(nextScanTick)
    end
    state.firearmAutoSwapNextScanTick = tick + scanStride

    if heldIsRanged then
        local range = P.weaponAttackRange(held)
        local target, distance, count, nearestDist, safeCount = P.findNearestFirearmSwapThreat(npc, player, range)
        if target then
            TDDUP_v28gkSetRangedIntent(npc, true, "already-ranged-safe", held, target, distance)
            return true, "already-ranged-safe:count=" .. tostring(count) .. ":safe=" .. tostring(safeCount) .. ":dist=" .. tostring(distance) .. ":nearest=" .. tostring(nearestDist)
        end
        local minDistance = tonumber(state.firearmAutoSwapMinDistance or 5.25) or 5.25
        if nearestDist < minDistance then
            TDDUP_v28gkSetRangedIntent(npc, false, "held-ranged-too-close", held, nil, nearestDist)
            TDDUP_v28gkFirearmSwapLog("held-ranged-too-close nearest=" .. tostring(nearestDist) .. " count=" .. tostring(count))
            return false, "held-ranged-too-close:count=" .. tostring(count) .. ":nearest=" .. tostring(nearestDist)
        end
        TDDUP_v28gkSetRangedIntent(npc, false, "held-ranged-no-threat", held)
        return false, "held-ranged-no-threat"
    end

    local firearm, _, reason = P.findBestInventoryWeapon(npc, "firearm")
    if not firearm then
        TDDUP_v28gkSetRangedIntent(npc, false, "no-firearm")
        TDDUP_v28gkFirearmSwapLog("no-firearm")
        return false, "no-firearm"
    end

    local range = tonumber(P.weaponAttackRange(firearm) or TDDUPCompanionCore.DEFAULTS.firearmAttackRange or 15.0) or 15.0
    range = math.min(math.max(range, 3.0), TDDUPCompanionCore.DEFAULTS.firearmMaxRange or 30.0)
    local target, distance, count, nearestDist, safeCount = P.findNearestFirearmSwapThreat(npc, player, range)
    if not target then
        local minDistance = tonumber(state.firearmAutoSwapMinDistance or 5.25) or 5.25
        if nearestDist < minDistance then
            TDDUP_v28gkSetRangedIntent(npc, false, "too-close", firearm, nil, nearestDist)
            TDDUP_v28gkFirearmSwapLog("too-close nearest=" .. tostring(nearestDist) .. " count=" .. tostring(count))
            return false, "too-close:count=" .. tostring(count) .. ":nearest=" .. tostring(nearestDist)
        end
        TDDUP_v28gkSetRangedIntent(npc, false, "no-threat", firearm)
        TDDUP_v28gkFirearmSwapLog("no-threat range=" .. tostring(range) .. " nearest=" .. tostring(nearestDist))
        return false, "no-threat:range=" .. tostring(range)
    end

    local equipped, equipStatus = P.equipItemObject(npc, firearm, "v28gk-auto-firearm-threat:" .. tostring(reason or "firearm"))
    if equipped then
        TDDUP_v28gkSetRangedIntent(npc, true, "equip-safe-clear", equipped, target, distance)
        state.firearmAutoSwapLastTick = state.tick
        state.firearmAutoSwapLastWeapon = P.itemFullType(equipped)
        if brain then
            brain.lastAction = "firearm-auto-swap:equip-safe-clear"
            brain.relaxStatus = "firearm-auto-swap:equip-safe-clear"
        end
        TDDUP_v28gkFirearmSwapLog("equip-safe-clear weapon=" .. tostring(P.itemFullType(equipped) or equipped)
            .. " targetDist=" .. tostring(distance)
            .. " nearest=" .. tostring(nearestDist)
            .. " hordeCount=" .. tostring(count)
            .. " safeCount=" .. tostring(safeCount)
            .. " reason=" .. tostring(reason or "firearm"))
        return true, "equip-safe-clear:" .. tostring(equipStatus)
    end

    TDDUP_v28gkSetRangedIntent(npc, false, tostring(equipStatus or "equip-failed"), firearm, target, distance)
    TDDUP_v28gkFirearmSwapLog("equip-failed status=" .. tostring(equipStatus))
    return false, "equip-failed:" .. tostring(equipStatus)
end

function P.findFirearmOnlyDiagnosticThreat(npc, player, radius)
    if not npc or not npc.getSquare or not npc:getSquare() then return nil, 999999, 0, 999999 end
    radius = tonumber(radius or TDDUPCompanionCore.DEFAULTS.firearmAttackRange or 15.0) or 15.0
    if radius <= 0 then return nil, 999999, 0, 999999 end

    local state = TDDUPCompanionCore.state or {}
    local preferredMin = tonumber(state.firearmAutoSwapPreferredMinDistance or 6.25) or 6.25
    local preferredMax = tonumber(state.firearmAutoSwapPreferredMaxDistance or radius) or radius
    if preferredMax < preferredMin then preferredMax = preferredMin end
    preferredMax = math.min(preferredMax, radius)
    local sweetSpot = (preferredMin + preferredMax) * 0.5

    local zombies = P.getZombieListSafe and P.getZombieListSafe() or nil
    local size = P.listSizeSafe and P.listSizeSafe(zombies) or 0
    local maxScan = tonumber(state.firearmOnlyTargetMaxScanZombies or state.firearmAutoSwapMaxScanZombies or 48) or 48
    if size <= 0 then return nil, 999999, 0, 999999 end
    if size > maxScan then size = maxScan end

    local best, bestDist, bestScore = nil, 999999, 999999
    local nearestDist = 999999
    local count = 0
    for i = 0, size - 1 do
        local zombie = P.listGetSafe and P.listGetSafe(zombies, i) or nil
        if P.zombieIsValid and P.zombieIsValid(zombie) then
            local dz = 999
            pcall(function() dz = math.abs((zombie:getZ() or 0) - (npc:getZ() or 0)) end)
            if dz <= 0.1 then
                local dn = P.dist2(npc, zombie)
                local dp = 999999
                if player then
                    local pdz = 999
                    pcall(function() pdz = math.abs((zombie:getZ() or 0) - (player:getZ() or 0)) end)
                    if pdz <= 0.1 then dp = P.dist2(player, zombie) end
                end
                local d = math.min(dn or 999999, dp or 999999)
                if d <= radius then
                    count = count + 1
                    if dn < nearestDist then nearestDist = dn end
                    local score = math.abs((dn or 999999) - sweetSpot)
                    if dn < preferredMin or dn > preferredMax then score = score + 40.0 end
                    if score < bestScore or (score == bestScore and dn < bestDist) then
                        best = zombie
                        bestDist = dn
                        bestScore = score
                    end
                end
            end
        end
    end
    return best, bestDist, count, nearestDist
end

local function TDDUP_v28gkFirearmOnlyLog(status)
    local state = TDDUPCompanionCore.state
    local tick = tonumber(state.tick or 0) or 0
    local text = tostring(status or "unknown")
    local key = text:match("^[^:]+") or text
    local every = tonumber(state.firearmOnlyLogEveryTicks or 120) or 120
    if state.lastFirearmOnlyStatusKey ~= key
            or (tick - (state.lastFirearmOnlyLogTick or -9999)) >= every then
        state.lastFirearmOnlyStatusKey = key
        state.lastFirearmOnlyStatus = text
        state.lastFirearmOnlyLogTick = tick
        print("[TDDUP v28gk] firearm-only:" .. text)
    end
end

function P._retiredFirearmOnlyDiagnosticTick_v28gk(npc, brain, player)
    local state = TDDUPCompanionCore.state
    if state.firearmSystemsEnabled ~= true then return false, "firearm-only-retired" end
    if state.firearmOnlyDiagnosticEnabled ~= true then return false, "firearm-only-disabled" end
    if not npc then return true, "firearm-only-no-npc" end

    local tick = tonumber(state.tick or 0) or 0
    local nextScan = tonumber(state.firearmOnlyNextScanTick or -9999) or -9999
    if tick < nextScan then
        return false, "firearm-only-idle-backoff"
    end

    local held = nil
    pcall(function() if npc.getPrimaryHandItem then held = npc:getPrimaryHandItem() end end)
    local firearm = held
    local reason = "held"
    if not P.isRangedWeapon(firearm) then
        firearm, _, reason = P.findBestInventoryWeapon(npc, "firearm")
        if not firearm then
            state.firearmOnlyNextScanTick = tick + (tonumber(state.firearmOnlyNoFirearmBackoffTicks or 360) or 360)
            TDDUP_v28gkSetRangedIntent(npc, false, "firearm-only-no-firearm")
            TDDUP_v28gkFirearmOnlyLog("no-firearm backoffUntil=" .. tostring(state.firearmOnlyNextScanTick))
            return false, "firearm-only-no-firearm"
        end
        local equipped = nil
        equipped = P.equipItemObject and P.equipItemObject(npc, firearm, "v28gk-firearm-only-equip:" .. tostring(reason or "firearm")) or nil
        if equipped then firearm = equipped end
    end

    local stride = tonumber(state.firearmOnlyDirectTickStride or 9) or 9
    if stride < 1 then stride = 1 end
    if stride > 1 and (tick % stride) ~= 0 then
        state.firearmOnlyNextScanTick = tick + 1
        return false, "firearm-only-cadence"
    end

    local range = tonumber(P.weaponAttackRange(firearm) or TDDUPCompanionCore.DEFAULTS.firearmAttackRange or 18.0) or 18.0
    range = math.min(math.max(range, 3.0), TDDUPCompanionCore.DEFAULTS.firearmMaxRange or 30.0)
    local target, distance, count, nearestDist = P.findFirearmOnlyDiagnosticThreat(npc, player, range)
    if not target then
        state.firearmOnlyNextScanTick = tick + (tonumber(state.firearmOnlyNoTargetBackoffTicks or 240) or 240)
        TDDUP_v28gkSetRangedIntent(npc, false, "firearm-only-no-target", firearm, nil, nearestDist)
        TDDUP_v28gkFirearmOnlyLog("no-target range=" .. tostring(range) .. " nearest=" .. tostring(nearestDist) .. " count=" .. tostring(count) .. " backoffUntil=" .. tostring(state.firearmOnlyNextScanTick))
        return false, "firearm-only-no-target"
    end

    state.firearmOnlyNextScanTick = tick + (tonumber(state.firearmOnlyTargetBackoffTicks or 18) or 18)
    TDDUP_v28gkSetRangedIntent(npc, true, "firearm-only-direct", firearm, target, distance)
    local ok, status = P.javaCombatTick(npc, brain, target, firearm, distance)
    local statusText = tostring(status or "no-status")
    if ok ~= true then statusText = "java-failed:" .. statusText end

    if statusText:find("melee", 1, true) or statusText:find("dlock=melee", 1, true) then
        if P.clearHeldAttackState then P.clearHeldAttackState(npc) end
        if P.equipItemObject then
            pcall(function() P.equipItemObject(npc, firearm, "v28gk-firearm-only-reassert") end)
        end
        statusText = "melee-suppressed:" .. statusText
    end

    if brain then
        brain.lastAction = "firearm-only:" .. statusText
        brain.relaxStatus = "firearm-only:" .. statusText
        brain.targetZombie = nil
        brain.attackConfirmed = false
    end
    TDDUP_v28gkFirearmOnlyLog(statusText .. ":d=" .. tostring(distance) .. ":nearest=" .. tostring(nearestDist) .. ":count=" .. tostring(count) .. ":next=" .. tostring(state.firearmOnlyNextScanTick))
    return true, "firearm-only:" .. statusText
end

-- v28go hard override: active firearm combat is removed. Keep these names only
-- so stale debug/menu paths cannot reawaken auto-swap or firearm-only diagnostics.
function P.findNearestFirearmSwapThreat(_npc, _player, _radius)
    return nil, 999999, 0, 999999, 0
end

function P.autoEquipFirearmForThreat(npc, _brain, _player)
    TDDUP_v28gkSetRangedIntent(npc, false, "maintenance-only-v28go")
    return false, "maintenance-only-v28go"
end

function P.findFirearmOnlyDiagnosticThreat(_npc, _player, _radius)
    return nil, 999999, 0, 999999
end

function P.firearmOnlyDiagnosticTick(npc, brain, _player)
    TDDUP_v28gkSetRangedIntent(npc, false, "maintenance-only-v28go")
    if brain then
        brain.attackConfirmed = false
        brain.targetZombie = nil
    end
    return false, "maintenance-only-v28go"
end

function P.soundNamesForFirearm(weapon)
    local profileName = TDDUPCompanionCore.state.firearmSoundProfile or "auto"
    local fullType = P.itemFullType(weapon)

    if profileName == "off" then return {} end
    if profileName == "suppressed" then
        return { "SilencedShot", "PistolSilenced", "GunSilenced" }
    end

    local profile = P.firearmProfile(fullType or TDDUPCompanionCore.state.firearmItemType or "Base.Pistol")
    local out = {}
    local function add(name)
        if name and tostring(name) ~= "" then table.insert(out, tostring(name)) end
    end

    if profileName == "auto" and profile and profile.soundNames then
        for _, name in ipairs(profile.soundNames) do add(name) end
    elseif profileName == "shotgun" then
        add("JS2000ShotgunShoot")
        add("DoubleBarrelShotgunShoot")
        add("ShotgunShot")
        add("ShotgunFire")
    elseif profileName == "pistol" then
        add("M9Shoot")
        add("M1911Shoot")
        add("PistolShot")
        add("Gunshot")
    else
        if profile and profile.soundNames then
            for _, name in ipairs(profile.soundNames) do add(name) end
        end
    end

    if #out <= 0 then
        return { "M9Shoot", "PistolShot", "Gunshot" }
    end

    return out
end

function P.getWeaponSoundName(weapon)
    if not weapon then return nil end
    local candidates = { "getSwingSound", "getSound", "getFireSound" }
    for _, methodName in ipairs(candidates) do
        local okLookup, fn = pcall(function() return weapon[methodName] end)
        if okLookup and type(fn) == "function" then
            local ok, result = pcall(function() return fn(weapon) end)
            if ok and result and tostring(result) ~= "" then
                return tostring(result)
            end
        end
    end
    return nil
end

function P.emitFirearmSoundProbe(npc, weapon, zombie)
    if not TDDUPCompanionCore.state.firearmManualSound then return false end
    if not npc then return false end

    local square = nil
    pcall(function() square = npc:getSquare() end)
    local x, y, z = 0, 0, 0
    pcall(function() x = npc:getX(); y = npc:getY(); z = npc:getZ() end)

    local names = {}
    local weaponSound = P.getWeaponSoundName(weapon)
    if weaponSound then table.insert(names, weaponSound) end
    for _, name in ipairs(P.soundNamesForFirearm(weapon)) do
        table.insert(names, name)
    end

    local didSomething = false
    local successfulNames = {}

    for _, soundName in ipairs(names) do
        if soundName and tostring(soundName) ~= "" then
            local okNpc = pcall(function() npc:playSound(tostring(soundName)) end)
            if okNpc then
                didSomething = true
                table.insert(successfulNames, "npc:playSound(" .. tostring(soundName) .. ")")
                break
            end

            local okWorld = pcall(function()
                local sm = getSoundManager()
                if sm and square then
                    sm:PlayWorldSound(tostring(soundName), square, 0, 25, 1.0, true)
                end
            end)
            if okWorld then
                didSomething = true
                table.insert(successfulNames, "PlayWorldSound(" .. tostring(soundName) .. ")")
                break
            end
        end
    end

    -- Even if no audio event name is accepted, create a world sound stimulus so zombies react.
    local okAddSound = pcall(function()
        if addSound then
            local profile = P.firearmProfileForWeapon(weapon)
            local radius = (profile and profile.worldSoundRadius) or 60
            addSound(npc, x, y, z, radius, radius)
        end
    end)
    if okAddSound then
        didSomething = true
        table.insert(successfulNames, "addSound(profileRadius)")
    end

    if TDDUPCompanionCore.state.tick - (TDDUPCompanionCore.state.firearmSoundDebugTick or -9999) >= 120 then
        TDDUPCompanionCore.state.firearmSoundDebugTick = TDDUPCompanionCore.state.tick
        P.log("Firearm sound probe manual=" .. tostring(TDDUPCompanionCore.state.firearmManualSound)
            .. " profile=" .. tostring(TDDUPCompanionCore.state.firearmSoundProfile)
            .. " weaponSound=" .. tostring(weaponSound)
            .. " result=" .. table.concat(successfulNames, ","))
    else
        P.once("firearm_sound_probe_once", "Firearm sound probe active. Check audible shot and zombie attraction.")
    end

    return didSomething
end


function P.prepareFirearm(npc, item, profile)
    if not npc or not item then return end
    local inv = npc:getInventory()
    profile = profile or P.firearmProfile(TDDUPCompanionCore.state.firearmItemType or "Base.Pistol")

    -- Keep ammunition setup aggressive for the test. The goal is to test render/animation/shot
    -- behavior, not reload simulation yet.
    for _, ammoType in ipairs(profile.ammoItems or {}) do
        for i = 1, 3 do
            local ammo = nil
            local okCreate, created = pcall(function() return P.createItemSafe(ammoType) end)
            if okCreate and created then ammo = created end
            if not ammo then
                pcall(function() ammo = inv:AddItem(ammoType) end)
            else
                pcall(function() inv:AddItem(ammo) end)
            end
            if ammo then
                pcall(function()
                    if ammo.setCurrentAmmoCount and ammo.getMaxAmmo then
                        ammo:setCurrentAmmoCount(ammo:getMaxAmmo())
                    end
                end)
            end
        end
    end

    pcall(function()
        local clipSize = item:getClipSize()
        if clipSize and clipSize > 0 then
            item:setCurrentAmmoCount(clipSize)
        else
            item:setCurrentAmmoCount(profile.clipSize or 15)
        end
    end)
    pcall(function() item:setContainsClip(true) end)
    pcall(function() item:setRoundChambered(true) end)
    pcall(function() item:setSpentRoundChambered(false) end)
    pcall(function() item:setJammed(false) end)
    pcall(function() item:setFireMode("single") end)
    pcall(function() npc:setRangedWeaponEmpty(false) end)
end



-- v28ed: equipment hand swaps must never "rescue" arbitrary InventoryItem
-- objects by AddItem() during a combat/radial hand change.  In B42, re-adding an
-- existing held object can desync or appear to wipe the item.  Only equip items
-- that are already owned by the spouse inventory/hand slots; otherwise refuse
-- and let the transfer UI move the item first.
function P.inventoryContainsIdentity28ed(inv, item)
    if not inv or not item then return false end
    local items = nil
    pcall(function() if inv.getItems then items = inv:getItems() end end)
    if not items then return false end
    local size = 0
    pcall(function() if items.size then size = items:size() end end)
    for i = 0, (tonumber(size) or 0) - 1 do
        local existing = nil
        pcall(function() existing = items:get(i) end)
        if existing == item then return true end
    end
    return false
end

function P.itemContainer28ed(item)
    local c = nil
    pcall(function() if item and item.getContainer then c = item:getContainer() end end)
    return c
end

function P.characterHandItems28ed(npc)
    local primary, secondary = nil, nil
    pcall(function() if npc and npc.getPrimaryHandItem then primary = npc:getPrimaryHandItem() end end)
    pcall(function() if npc and npc.getSecondaryHandItem then secondary = npc:getSecondaryHandItem() end end)
    return primary, secondary
end

function P.itemIsHeldByCharacter28ed(npc, item)
    local primary, secondary = P.characterHandItems28ed(npc)
    return item ~= nil and (item == primary or item == secondary)
end

function P.safeVaultHeldItem28ed(npc, inv, item, reason)
    if not npc or not inv or not item then return true, "vault:none" end
    if P.inventoryContainsIdentity28ed(inv, item) then return true, "vault:already-owned" end
    local container = P.itemContainer28ed(item)
    if container == inv then return true, "vault:container-owned" end
    if container == nil then
        local ok = pcall(function() if inv.AddItem then inv:AddItem(item) end end)
        if ok and P.inventoryContainsIdentity28ed(inv, item) then
            return true, "vault:detached-held-restored:" .. tostring(reason or "")
        end
        return false, "vault:detached-held-refused:" .. tostring(reason or "")
    end
    return false, "vault:foreign-container-refused:" .. tostring(reason or "")
end

function P.validateEquipOwnedItem28ed(npc, inv, item, reason)
    if not npc or not inv or not item then return false, "equip:owned-check-missing" end
    if P.itemIsHeldByCharacter28ed(npc, item) then return true, "equip:owned-held" end
    if P.inventoryContainsIdentity28ed(inv, item) then return true, "equip:owned-inventory" end
    local container = P.itemContainer28ed(item)
    if container == inv then return true, "equip:owned-container" end
    if container == nil then
        return false, "equip:refuse-detached-item:" .. tostring(reason or "")
    end
    return false, "equip:refuse-foreign-container:" .. tostring(reason or "")
end

function P.equipItemObject(npc, item, reason)
    if not npc or not item then return nil, "equip:noNpcOrItem" end
    local inv = nil
    pcall(function() inv = npc:getInventory() end)
    if not inv then return nil, "equip:noInventory" end

    local ft = P.itemFullType(item)
    local ranged = P.isRangedWeapon(item)
    if ranged and TDDUPCompanionCore.state.firearmSystemsEnabled ~= true then
        return nil, "equip:firearms-retired"
    end
    local profile = ranged and P.firearmProfile(ft or TDDUPCompanionCore.state.firearmItemType or "Base.Pistol") or nil
    local alreadyHeld28ed = P.itemIsHeldByCharacter28ed and P.itemIsHeldByCharacter28ed(npc, item) == true

    local ownedOk, ownedReason = P.validateEquipOwnedItem28ed(npc, inv, item, reason)
    if ownedOk ~= true then
        return nil, tostring(ownedReason or "equip:refuse-unowned-item")
    end

    -- Preserve the previously held weapon objects before switching hands.  This
    -- is intentionally conservative: it only vaults detached held references,
    -- and refuses to pull items from a foreign container.
    local oldPrimary, oldSecondary = P.characterHandItems28ed(npc)
    if oldPrimary and oldPrimary ~= item then
        P.safeVaultHeldItem28ed(npc, inv, oldPrimary, "pre-equip-primary:" .. tostring(reason or ""))
    end
    if oldSecondary and oldSecondary ~= item and oldSecondary ~= oldPrimary then
        P.safeVaultHeldItem28ed(npc, inv, oldSecondary, "pre-equip-secondary:" .. tostring(reason or ""))
    end

    if ranged and not alreadyHeld28ed then
        -- Do not refill/reset ammo every scan while the same rifle is already
        -- held.  v28ec+ Java resolver owns shot/ammo accounting; equip only
        -- prepares a newly selected firearm.
        P.prepareFirearm(npc, item, profile)
    end

    pcall(function() npc:setPrimaryHandItem(item) end)
    if P.shouldEquipBothHands(item) then
        pcall(function() npc:setSecondaryHandItem(item) end)
    else
        pcall(function() npc:setSecondaryHandItem(nil) end)
    end
    pcall(function() npc:setUseHandWeapon(item) end)
    pcall(function() if npc.updateHandEquips then npc:updateHandEquips() end end)

    TDDUPCompanionCore.state.weapon = item
    TDDUPCompanionCore.state.weaponFullType = ft
    TDDUPCompanionCore.state.weaponMode = ranged and "firearm" or "melee"
    if ranged and ft then
        TDDUPCompanionCore.state.firearmItemType = ft
    end
    TDDUPCompanionCore.state.weaponSource = tostring(reason or "equipItemObject")
    return item, "equip:ok:" .. tostring(ft or item) .. ":" .. tostring(reason or "manual")
end

function P.equipCoreWeapon(npc)
    if not npc or not npc:getInventory() then return nil end

    local desiredMode = TDDUPCompanionCore.state.weaponMode or "melee"
    local desiredFullType = TDDUPCompanionCore.state.weaponFullType
    if TDDUPCompanionCore.state.firearmSystemsEnabled ~= true and desiredMode == "firearm" then
        desiredMode = "melee"
        desiredFullType = nil
        TDDUPCompanionCore.state.weaponMode = "melee"
        TDDUPCompanionCore.state.weaponFullType = nil
        if TDDUPCompanionCore.state.weapon and P.isRangedWeapon(TDDUPCompanionCore.state.weapon) then
            TDDUPCompanionCore.state.weapon = nil
        end
    end
    if TDDUPCompanionCore.state.firearmSystemsEnabled ~= true and desiredFullType then
        local lowerDesired = tostring(desiredFullType):lower()
        if lowerDesired:find("firearm", 1, true) or lowerDesired:find("pistol", 1, true)
                or lowerDesired:find("revolver", 1, true) or lowerDesired:find("shotgun", 1, true)
                or lowerDesired:find("rifle", 1, true) or lowerDesired:find("assault", 1, true)
                or lowerDesired:find("carbine", 1, true) then
            desiredFullType = nil
            TDDUPCompanionCore.state.weaponFullType = nil
        end
    end
    if TDDUPCompanionCore.state.weapon then
        local cached = TDDUPCompanionCore.state.weapon
        if desiredMode == "firearm" and P.isRangedWeapon(cached) then
            P.prepareFirearm(npc, cached, P.firearmProfileForWeapon(cached))
            return cached
        elseif desiredMode ~= "firearm" and not P.isRangedWeapon(cached) then
            return cached
        end
    end

    -- If the follower already owns a suitable weapon, use it before creating a test weapon.
    if desiredFullType then
        local inv = npc:getInventory()
        local items = nil
        pcall(function() if inv.getItems then items = inv:getItems() end end)
        local size = 0
        pcall(function() if items then size = items:size() end end)
        for i = 0, (size or 0) - 1 do
            local existing = nil
            pcall(function() existing = items:get(i) end)
            if P.itemFullType(existing) == desiredFullType then
                local equipped = P.equipItemObject(npc, existing, "ownedExact")
                return equipped or existing
            end
        end
    end

    local best, _, reason = P.findBestInventoryWeapon(npc, desiredMode)
    if best then
        local equipped, result = P.equipItemObject(npc, best, "ownedBest:" .. tostring(reason or desiredMode))
        P.log("Equipped owned " .. tostring(desiredMode) .. " weapon " .. tostring(result))
        return equipped or best
    end

    P.once("weapon_missing_" .. tostring(desiredMode), "No owned " .. tostring(desiredMode) .. " weapon found; companion remains inventory-dependent.")
    return nil
end


function P.hardenNPC(npc)
    if not npc then return end

    -- Arm the inactive-IsoPlayer death guard before normal companion hardening.
    -- This is engine shell safety only; there is no custom gameplay health-state layer.
    if TDDUPCompanionCore.state.deathGuardEnabled == true and P.armSpouseDeathGuard then
        P.armSpouseDeathGuard(npc, "harden-npc")
    end

    -- Keep this list conservative; several B41-era calls have different B42 signatures.
    pcall(function() npc:setSceneCulled(false) end)
    -- Keep God Mode off so native hunger/thirst/fatigue continue to advance.
    -- Invulnerability is only to keep the inactive IsoPlayer shell from corpse conversion.
    pcall(function() npc:setGodMod(false) end)
    pcall(function() npc:setInvulnerable(true) end)
    pcall(function() npc:setInvisible(false) end)
    pcall(function() npc:setGhostMode(false) end)
    pcall(function() npc:setNoClip(false) end)
    pcall(function() npc:setCollidable(true) end)
    pcall(function() npc:setCanSeeAll(false) end)
    pcall(function() npc:setZombiesDontAttack(false) end)

    -- Do NOT call setSafety(true). In B42 setSafety expects a Safety object, not a boolean.
    -- Do NOT call obsolete NPCSet* methods here.

    pcall(function() npc:setVariable("TDDUP_IsoPlayerCompanion", true) end)
    pcall(function() npc:setVariable("isNPC", true) end)

    -- Shell protection is owned centrally by TDDUPCompanionCore_25_ShellSafety.lua.
end

function P.buildBrain(npc, player)
    local uuid = "TDDUPNPC_" .. tostring(os.time()) .. "_" .. tostring(ZombRand(100000, 999999))
    local mdExisting = npc and npc.getModData and npc:getModData() or nil
    if mdExisting then
        uuid = tostring(mdExisting.wolfCompanionId or mdExisting.tddupCompanionId or mdExisting.TDDUP_UUID or uuid)
    end
    local brainId = "TDDUPBrain_" .. tostring(uuid)
    local brainName = P.frameworkCharacterFirstName(npc)
    local brain = {
        uuid = uuid,
        brainId = brainId,
        sourceCompanionId = uuid,
        name = brainName,
        state = "follow",
        order = "follow",
        targetPlayer = player,
        targetZombie = nil,
        createdTick = TDDUPCompanionCore.state.tick,
        lastKnownPlayerSquare = nil,
        lastAction = "spawned",
        relaxStatus = "idle",
        currentTask = nil,
        interruptedTask = nil,
        relaxAnchorX = player and player:getX() or nil,
        relaxAnchorY = player and player:getY() or nil,
        relaxAnchorZ = player and player:getZ() or 0,
        needs = {
            -- Lightweight non-medical needs mirror retained for dialogue/relationship systems.
            hunger = 18,
            thirst = 18,
            hygiene = 18,
            fatigue = 12,
            stress = 10
        },
        combatMode = "protect",
        aiSteerConfirmed = false,
        pathConfirmed = false,
        attackConfirmed = false,
        setNPCConfirmed = false
    }

    local md = npc:getModData()
    md.TDDUP_IsPartnerNPC = true
    md.TDDUP_UUID = uuid
    md.TDDUP_BrainId = brain.brainId
    md.TDDUP_SourceCompanionId = brain.sourceCompanionId
    md.TDDUP_Name = brain.name
    md.TDDUP_Order = brain.order
    md.TDDUP_ROE = TDDUPCompanionCore.state.rulesOfEngagement or "defensive"

    -- TDDUP-owned identity tags for future overlay modules.
    md.tddupCompanionMember = true
    md.tddupCompanionId = uuid
    md.tddupCompanionOriginalPlayer = false
    md.tddupCompanionROE = TDDUPCompanionCore.state.rulesOfEngagement or "defensive"
    md.tddupCompanionSimCombatDisabled = true
    md.TDDUP_CompanionActor = true

    return brain
end


function P.syncCombatPerksFromPlayer(npc, player)
    if not npc or not player or not Perks then return false end

    -- 10g: keep traits/attributes/skills in play by giving the spouse a real vanilla
    -- combat/stat sheet instead of compensating with scripted zombie damage.
    local perkNames = {
        "Fitness", "Strength",
        "Blunt", "SmallBlunt", "Axe", "LongBlade", "SmallBlade", "Spear",
        "Maintenance", "Nimble", "Sprinting", "Lightfoot", "Sneak"
    }

    local copied = 0
    for _, name in ipairs(perkNames) do
        local perk = nil
        pcall(function() perk = Perks[name] end)
        if perk then
            local level = 0
            pcall(function()
                if player.getPerkLevel then level = tonumber(player:getPerkLevel(perk)) or 0 end
            end)

            -- Do not make the spouse superhuman by default, but avoid a level-0 weak shell.
            local floor = 0
            if name == "Fitness" or name == "Strength" then floor = 5 end
            if name == "Blunt" or name == "SmallBlunt" or name == "Maintenance" then floor = 3 end
            level = math.max(level or 0, floor)

            pcall(function()
                if npc.setPerkLevelDebug then npc:setPerkLevelDebug(perk, level) end
            end)
            copied = copied + 1
        end
    end

    pcall(function()
        local md = npc:getModData()
        md.TDDUP_CombatPerksSynced = true
        md.TDDUP_CombatPerksSyncedCount = copied
    end)

    P.log("Synced spouse vanilla combat perks from player/floors. count=" .. tostring(copied))
    return copied > 0
end

function TDDUPCompanionCore.Spawn(playerNum)
    if TDDUPCompanionCore.state.allowDebugTestSpawner ~= true then
        local player = P.getPlayerSafe(playerNum)
        if player and TDDUPCompanionCore.state.showFrameworkDebugContext == true then
            P.say(player, "Framework test spawner is disabled. Create the spouse through TDDUPMarriageCompanion.")
        end
        return false, "debug_spawner_disabled"
    end
    TDDUPCompanionCore.state.spawnRequestSerial = (TDDUPCompanionCore.state.spawnRequestSerial or 0) + 1
    P.log("Spawn request received serial=" .. tostring(TDDUPCompanionCore.state.spawnRequestSerial)
        .. " playerNum=" .. tostring(playerNum)
        .. " existingNpc=" .. tostring(TDDUPCompanionCore.state.npc ~= nil))
    P.reportJavaBridgeStatus("spawn-request")

    local player = P.getPlayerSafe(playerNum)
    if not player then
        P.log("No player found; cannot spawn core.")
        return
    end

    if TDDUPCompanionCore.state.npc then
        P.say(player, "Core already exists. Use Dismiss first.")
        return
    end

    local sq = P.getFreeSpawnSquare(player)
    if not sq then
        P.say(player, "Could not find spawn square.")
        return
    end

    local desc = P.createDescriptor()
    if not desc then
        P.say(player, "SurvivorFactory failed; cannot create IsoPlayer descriptor.")
        return
    end

    local npc = nil
    local ok, err = pcall(function()
        npc = IsoPlayer.new(getWorld():getCell(), desc, sq:getX(), sq:getY(), sq:getZ())
    end)
    if not ok or not npc then
        P.say(player, "IsoPlayer.new failed: " .. tostring(err))
        return
    end

    local flagOK = false
    local flagName = nil
    flagOK, flagName = P.setNPCMode(npc, true)

    P.hardenNPC(npc)
    pcall(function()
        local md = npc:getModData()
        md.TDDUP_FrameworkTestNPC = true
        md.TDDUP_SpawnedByFrameworkTest = true
        md.TDDUP_AdoptionSource = "framework_debug_spawn"
    end)
    -- CompanionCore050: persistent tag used by the Java patch layer.
    -- Combat-specific permission is still controlled by TDDUP_JavaCombat during attack windows.
    pcall(function() npc:setVariable("TDDUP_CompanionActor", true) end)
    pcall(function() npc:setVariable("TDDUP_JavaPatchLayer", true) end)
    pcall(function() npc:faceThisObject(player) end)
    TDDUPCompanionCore.state.weapon = nil
    TDDUPCompanionCore.state.weaponMode = "melee"
    TDDUPCompanionCore.state.weaponFullType = nil
    P.equipCoreWeapon(npc)
    P.syncCombatPerksFromPlayer(npc, player)

    local brain = P.buildBrain(npc, player)
    brain.setNPCConfirmed = flagOK
    brain.setNPCMethod = flagName or "none"

    TDDUPCompanionCore.state.npc = npc
    TDDUPCompanionCore.state.brain = brain
    if P.syncSpouseSurvivalFromNative then
        P.syncSpouseSurvivalFromNative("spawn-native-survival-seed")
    end
    TDDUPCompanionCore.state.lastPathTick = -9999
    TDDUPCompanionCore.state.lastAttackTick = -9999
    TDDUPCompanionCore.state.printed = {}

    local isNpc = P.isNPCMode(npc)
    local ai = P.getAIComponent(npc)
    local vars = P.getAIControlVars(npc)

    P.log("Spawned spouse companion at " .. tostring(sq:getX()) .. "," .. tostring(sq:getY()) .. "," .. tostring(sq:getZ()))
    P.log("NPC flag confirmed by getter: " .. tostring(isNpc))
    P.log("AIComponent reachable: " .. tostring(ai ~= nil))
    P.log("AI vars reachable: " .. tostring(vars ~= nil))
    P.say(player, "Spawned spouse companion. setNPC=" .. tostring(flagOK) .. " getter=" .. tostring(isNpc) .. " aiVars=" .. tostring(vars ~= nil))
end

function TDDUPCompanionCore.Dismiss(playerNum)
    local player = P.getPlayerSafe(playerNum)
    local npc = TDDUPCompanionCore.state.npc
    if not npc then
        if player then P.say(player, "No core NPC exists.") end
        return
    end

    local md = npc.getModData and npc:getModData() or nil
    if md and md.TDDUP_AdoptedExternalSpouse == true and TDDUPCompanionCore.state.allowDismissAdoptedSpouse ~= true then
        if player then P.say(player, "Framework dismiss is blocked for an adopted TDDUP spouse. Use TDDUP spouse lifecycle tools instead.") end
        return false
    end

    P.clearAIControls(npc)
    pcall(function() npc:setInvisible(true) end)
    pcall(function() npc:removeFromSquare() end)
    pcall(function() npc:removeFromWorld() end)

    TDDUPCompanionCore.state.npc = nil
    TDDUPCompanionCore.state.brain = nil
    if player then P.say(player, "Dismissed spouse companion.") end
end

function TDDUPCompanionCore.AdoptIsoPlayer(playerNum, spouse, source, options)
    options = options or {}
    local player = P.getPlayerSafe(playerNum)
    if not spouse then
        if player then P.say(player, "Adoption failed: no spouse IsoPlayer was supplied.") end
        return false, "missing_spouse"
    end
    if not player then
        player = P.getPlayerSafe(0)
    end
    if not player then
        return false, "missing_player"
    end

    local old = TDDUPCompanionCore.state.npc
    if old and old ~= spouse then
        local oldMd = old.getModData and old:getModData() or nil
        if oldMd and (oldMd.TDDUP_FrameworkTestNPC == true or oldMd.TDDUP_SpawnedByFrameworkTest == true) then
            P.frameworkRemoveWorldActor(old, "replace debug test NPC with TDDUP spouse")
            TDDUPCompanionCore.state.npc = nil
            TDDUPCompanionCore.state.brain = nil
        else
            P.log("AdoptIsoPlayer refused: existing non-test framework actor is already active.")
            return false, "existing_non_test_actor"
        end
    end

    local md = spouse.getModData and spouse:getModData() or nil
    if not md then
        return false, "missing_moddata"
    end

    local requestedOrder = P.frameworkNormalizeOrder(options.order or P.frameworkInferOrderFromModData(spouse, "follow"))
    local flagOK, flagName = P.setNPCMode(spouse, true)

    P.hardenNPC(spouse)
    -- The framework, not TDDUPMarriageCompanion, owns movement locks after adoption.
    pcall(function() if spouse.setBlockMovement then spouse:setBlockMovement(false) end end)
    pcall(function() if spouse.setIgnoreMovement then spouse:setIgnoreMovement(false) end end)
    pcall(function() if spouse.setAutoWalk then spouse:setAutoWalk(false) end end)
    pcall(function() spouse:setVariable("TDDUP_CompanionActor", true) end)
    pcall(function() spouse:setVariable("TDDUP_JavaPatchLayer", true) end)
    pcall(function() spouse:setVariable("TDDUP_AdoptedExternalSpouse", true) end)
    pcall(function() spouse:faceThisObject(player) end)

    md.TDDUP_FrameworkTestNPC = false
    md.TDDUP_SpawnedByFrameworkTest = false
    md.TDDUP_AdoptedExternalSpouse = true
    md.TDDUP_FrameworkOwnsAI = true
    md.TDDUP_AdoptionSource = tostring(source or options.source or "TDDUPMarriageCompanion")
    md.TDDUP_IsPartnerNPC = true
    md.TDDUP_CompanionActor = true
    md.TDDUP_IsoPlayerCompanion = true
    md.tddupCompanionMember = true
    md.tddupCompanionOriginalPlayer = false
    md.tddupCompanionSimCombatDisabled = true
    md.wolfCompanionFrameworkAdopted = true
    md.wolfCompanionFrameworkActor = true
    md.wolfCompanionFrameworkRequestedOrder = requestedOrder
    md.wolfCompanionFrameworkLastAdoptSource = tostring(source or "adopt")
    md.TDDUP_Order = requestedOrder
    if md.wolfCompanionId then
        md.TDDUP_UUID = tostring(md.wolfCompanionId)
        md.tddupCompanionId = tostring(md.wolfCompanionId)
    end
    md.TDDUP_Name = P.frameworkCharacterFirstName(spouse)
    md.TDDUP_BrainId = md.TDDUP_BrainId or ("TDDUPBrain_" .. tostring(md.TDDUP_UUID or md.tddupCompanionId or md.wolfCompanionId or P.frameworkCharacterFirstName(spouse)))
    md.TDDUP_SourceCompanionId = tostring(md.TDDUP_UUID or md.tddupCompanionId or md.wolfCompanionId or md.TDDUP_BrainId)
    if options.legacyMigration == true then
        md.TDDUP_LegacySaveMigrated = true
        md.TDDUP_LegacySaveMigratedSource = tostring(source or options.source or "legacy_migration")
    end

    TDDUPCompanionCore.state.weapon = nil
    TDDUPCompanionCore.state.weaponMode = tostring(options.weaponMode or TDDUPCompanionCore.state.weaponMode or "melee")
    TDDUPCompanionCore.state.weaponFullType = nil
    if options.skipAutoEquip ~= true then
        P.equipCoreWeapon(spouse)
    end
    P.syncCombatPerksFromPlayer(spouse, player)

    local brain = P.buildBrain(spouse, player)
    brain.brainId = md.TDDUP_BrainId or brain.brainId
    brain.sourceCompanionId = md.TDDUP_SourceCompanionId or brain.sourceCompanionId
    brain.legacyMigration = options.legacyMigration == true
    brain.setNPCConfirmed = flagOK
    brain.setNPCMethod = flagName or "none"
    brain.order = requestedOrder
    brain.state = requestedOrder
    brain.lastAction = "adopted:" .. tostring(source or "unknown")
    brain.relaxStatus = "adopted:" .. requestedOrder
    brain.targetPlayer = player

    TDDUPCompanionCore.state.npc = spouse
    TDDUPCompanionCore.state.brain = brain
    if P.syncSpouseSurvivalFromNative then
        P.syncSpouseSurvivalFromNative("adopt-native-survival-seed")
    end
    TDDUPCompanionCore.state.lastPathTick = -9999
    TDDUPCompanionCore.state.lastAttackTick = -9999
    TDDUPCompanionCore.state.printed = {}
    TDDUPCompanionCore.state.autoSpawnAttempted = true
    TDDUPCompanionCore.state.autoSpawnDone = false

    P.log("Adopted TDDUP spouse IsoPlayer into framework brain. order=" .. tostring(requestedOrder)
        .. " name=" .. tostring(P.frameworkCharacterDisplayName(spouse))
        .. " setNPC=" .. tostring(flagOK)
        .. " method=" .. tostring(flagName or "none"))
    return true, "adopted"
end

function TDDUPCompanionCore.IsAdoptedActor(character)
    if not character then return false end
    if TDDUPCompanionCore.state.npc == character then return true end
    local md = character.getModData and character:getModData() or nil
    return md ~= nil and md.TDDUP_AdoptedExternalSpouse == true
end

function TDDUPCompanionCore.SetMode(playerNum, mode)
    local player = P.getPlayerSafe(playerNum)
    mode = P.frameworkNormalizeOrder(mode)
    local brain = TDDUPCompanionCore.state.brain
    if not brain then
        if player then P.say(player, "No core NPC exists.") end
        return
    end

    brain.order = mode
    brain.state = mode
    brain.currentTask = nil
    brain.relaxStatus = "order=" .. tostring(mode)
    local npc = TDDUPCompanionCore.state.npc
    if npc then
        local md = npc:getModData()
        md.TDDUP_Order = mode
        md.wolfCompanionFrameworkRequestedOrder = mode
    end
    if player and TDDUPCompanionCore.state.showFrameworkDebugContext == true then P.say(player, "Core order=" .. tostring(mode)) end
end

function TDDUPCompanionCore.ToggleAISteer(playerNum)
    TDDUPCompanionCore.state.useAISteer = not TDDUPCompanionCore.state.useAISteer
    local player = P.getPlayerSafe(playerNum)
    if player then P.say(player, "AI steer writes=" .. tostring(TDDUPCompanionCore.state.useAISteer)) end
end

function TDDUPCompanionCore.TogglePathActions(playerNum)
    TDDUPCompanionCore.state.usePathActions = not TDDUPCompanionCore.state.usePathActions
    local player = P.getPlayerSafe(playerNum)
    if player then P.say(player, "Path actions=" .. tostring(TDDUPCompanionCore.state.usePathActions)) end
end

function TDDUPCompanionCore.ToggleSimDamage(playerNum)
    TDDUPCompanionCore.state.simulateDamage = false
    TDDUPCompanionCore.state.scriptedCombatDamageDisabled = true
    TDDUPCompanionCore.state.nativeCombatOnly = true
    TDDUPCompanionCore.state.combatMode = "vanilla_melee_bridge"
    local player = P.getPlayerSafe(playerNum)
    if player then P.say(player, "Scripted damage is locked OFF in CompanionCore050. AIComponent/engine combat only; no manual attack calls.") end
end

function TDDUPCompanionCore.SetWeaponMode(playerNum, mode, firearmType)
    local player = P.getPlayerSafe(playerNum)
    local npc = TDDUPCompanionCore.state.npc
    if mode == "firearm" and TDDUPCompanionCore.state.firearmSystemsEnabled ~= true then
        mode = "melee"
        firearmType = nil
    end
    TDDUPCompanionCore.state.weaponMode = mode or "melee"
    if firearmType then
        TDDUPCompanionCore.state.firearmItemType = firearmType
        TDDUPCompanionCore.state.weaponFullType = firearmType
    elseif mode == "melee" then
        TDDUPCompanionCore.state.weaponFullType = nil
    end
    TDDUPCompanionCore.state.weapon = nil

    if npc then
        P.equipCoreWeapon(npc)
    end

    if player then
        P.say(player, "Weapon mode=" .. tostring(TDDUPCompanionCore.state.weaponMode) .. " weapon=" .. tostring(TDDUPCompanionCore.state.weaponFullType or TDDUPCompanionCore.state.firearmItemType))
    end
end

function TDDUPCompanionCore.CycleFirearmType(playerNum)
    if TDDUPCompanionCore.state.firearmSystemsEnabled ~= true then
        local player = P.getPlayerSafe(playerNum)
        if player then P.say(player, "Firearms are retired in this stability branch.") end
        TDDUPCompanionCore.SetWeaponMode(playerNum, "melee", nil)
        return false
    end
    local types = {
        "Base.Pistol",
        "Base.Pistol2",
        "Base.Pistol3",
        "Base.Revolver",
        "Base.Revolver_Long",
        "Base.Revolver_Short",
        "Base.Shotgun",
        "Base.DoubleBarrelShotgun",
        "Base.VarmintRifle",
        "Base.HuntingRifle",
        "Base.AssaultRifle",
        "Base.AssaultRifle2"
    }
    local cur = TDDUPCompanionCore.state.firearmItemType or types[1]
    local nextType = types[1]
    for i, t in ipairs(types) do
        if t == cur then
            nextType = types[(i % #types) + 1]
            break
        end
    end
    TDDUPCompanionCore.SetWeaponMode(playerNum, "firearm", nextType)
end



function TDDUPCompanionCore.SetWeaponFullType(playerNum, fullType)
    local player = P.getPlayerSafe(playerNum)
    if not fullType then
        if player then P.say(player, "No weapon type supplied.") end
        return false
    end

    TDDUPCompanionCore.state.weaponFullType = tostring(fullType)
    TDDUPCompanionCore.state.weaponMode = (P.firearmProfile(tostring(fullType)) and tostring(fullType):lower():find("pistol", 1, true)) and "firearm" or TDDUPCompanionCore.state.weaponMode

    -- Text detection handles firearm names that are not pistol.
    local lower = tostring(fullType):lower()
    if lower:find("firearm", 1, true) or lower:find("pistol", 1, true) or lower:find("revolver", 1, true)
        or lower:find("shotgun", 1, true) or lower:find("rifle", 1, true) or lower:find("assault", 1, true)
        or lower:find("carbine", 1, true) then
        if TDDUPCompanionCore.state.firearmSystemsEnabled ~= true then
            TDDUPCompanionCore.state.weaponMode = "melee"
            TDDUPCompanionCore.state.weaponFullType = nil
            TDDUPCompanionCore.state.weapon = nil
            if player then P.say(player, "Firearms are retired in this stability branch.") end
            return false
        end
        TDDUPCompanionCore.state.weaponMode = "firearm"
        TDDUPCompanionCore.state.firearmItemType = tostring(fullType)
    else
        TDDUPCompanionCore.state.weaponMode = "melee"
    end

    TDDUPCompanionCore.state.weapon = nil
    local npc = TDDUPCompanionCore.state.npc
    if npc then P.equipCoreWeapon(npc) end
    if player then P.say(player, "Equipped weapon type=" .. tostring(fullType)) end
    return true
end

function TDDUPCompanionCore.EquipExistingItem(playerNum, item, reason)
    local player = P.getPlayerSafe(playerNum)
    local npc = TDDUPCompanionCore.state.npc
    if not npc then
        if player then P.say(player, "No spouse exists.") end
        return false
    end
    if not item then
        if player then P.say(player, "No item selected.") end
        return false
    end

    local equipped, result = P.equipItemObject(npc, item, reason or "manualExisting")
    if player then P.say(player, tostring(result)) end
    return equipped ~= nil
end

function TDDUPCompanionCore.EquipBestWeapon(playerNum, mode)
    local player = P.getPlayerSafe(playerNum)
    local npc = TDDUPCompanionCore.state.npc
    if not npc then
        if player then P.say(player, "No spouse exists.") end
        return false
    end

    local item, score, reason = P.findBestInventoryWeapon(npc, mode)
    if not item then
        if player then P.say(player, "No suitable " .. tostring(mode or "weapon") .. " found.") end
        return false
    end

    local equipped, result = P.equipItemObject(npc, item, "best:" .. tostring(mode or "any") .. ":" .. tostring(reason))
    if player then P.say(player, tostring(result) .. " score=" .. tostring(score)) end
    return equipped ~= nil
end

function TDDUPCompanionCore.SetROE(playerNum, roe)
    local player = P.getPlayerSafe(playerNum)
    roe = tostring(roe or "defensive"):lower()
    if roe ~= "passive" and roe ~= "defensive" and roe ~= "aggressive" then roe = "defensive" end
    TDDUPCompanionCore.state.rulesOfEngagement = roe

    local npc = TDDUPCompanionCore.state.npc
    if npc and npc.getModData then
        local md = npc:getModData()
        md.TDDUP_ROE = roe
        md.tddupCompanionROE = roe
    end

    if player then P.say(player, "Rules of engagement=" .. tostring(roe)) end
    return roe
end

function TDDUPCompanionCore.CycleROE(playerNum)
    local roe = P.currentROE()
    if roe == "passive" then
        return TDDUPCompanionCore.SetROE(playerNum, "defensive")
    elseif roe == "defensive" then
        return TDDUPCompanionCore.SetROE(playerNum, "aggressive")
    else
        return TDDUPCompanionCore.SetROE(playerNum, "passive")
    end
end

P.WEAPON_PRESETS = {
    { label = "Crowbar", fullType = "Base.Crowbar" },
    { label = "Baseball Bat", fullType = "Base.BaseballBat" },
    { label = "Hand Axe", fullType = "Base.HandAxe" },
    { label = "Axe", fullType = "Base.Axe" },
    { label = "Machete", fullType = "Base.Machete" }
}

function TDDUPCompanionCore.CycleWeaponPreset(playerNum)
    TDDUPCompanionCore.state.weaponPresetIndex = (tonumber(TDDUPCompanionCore.state.weaponPresetIndex or 0) or 0) + 1
    if TDDUPCompanionCore.state.weaponPresetIndex > #P.WEAPON_PRESETS then TDDUPCompanionCore.state.weaponPresetIndex = 1 end
    local preset = P.WEAPON_PRESETS[TDDUPCompanionCore.state.weaponPresetIndex]
    if preset then
        return TDDUPCompanionCore.SetWeaponFullType(playerNum, preset.fullType)
    end
    return false
end


function TDDUPCompanionCore.ToggleFirearmManualSound(playerNum)
    TDDUPCompanionCore.state.firearmManualSound = not TDDUPCompanionCore.state.firearmManualSound
    local player = P.getPlayerSafe(playerNum)
    if player then P.say(player, "Firearm manual sound probe=" .. tostring(TDDUPCompanionCore.state.firearmManualSound)) end
end

function TDDUPCompanionCore.CycleFirearmSoundProfile(playerNum)
    local profiles = { "auto", "pistol", "shotgun", "suppressed", "off" }
    local cur = TDDUPCompanionCore.state.firearmSoundProfile or profiles[1]
    local nextProfile = profiles[1]
    for i, p in ipairs(profiles) do
        if p == cur then
            nextProfile = profiles[(i % #profiles) + 1]
            break
        end
    end
    TDDUPCompanionCore.state.firearmSoundProfile = nextProfile
    TDDUPCompanionCore.state.printed.firearm_sound_probe_once = nil
    local player = P.getPlayerSafe(playerNum)
    if player then P.say(player, "Firearm sound profile=" .. tostring(nextProfile)) end
end

function TDDUPCompanionCore.CycleFirearmAimHoldMode(playerNum)
    if TDDUPCompanionCore.state.firearmAimHoldMode == "long" then
        TDDUPCompanionCore.state.firearmAimHoldMode = "normal"
    else
        TDDUPCompanionCore.state.firearmAimHoldMode = "long"
    end
    local player = P.getPlayerSafe(playerNum)
    if player then P.say(player, "Firearm aim hold mode=" .. tostring(TDDUPCompanionCore.state.firearmAimHoldMode)) end
end

function TDDUPCompanionCore.Debug(playerNum)
    local player = P.getPlayerSafe(playerNum)
    local npc = TDDUPCompanionCore.state.npc
    local brain = TDDUPCompanionCore.state.brain
    if not npc or not brain then
        if player then P.say(player, "No core NPC exists.") end
        return
    end

    local isNpc = P.isNPCMode(npc)
    local ai = P.getAIComponent(npc)
    local vars = P.getAIControlVars(npc)
    local msg = "Core debug: uuid=" .. tostring(brain.uuid)
        .. " order=" .. tostring(brain.order)
        .. " isNpc=" .. tostring(isNpc)
        .. " ai=" .. tostring(ai ~= nil)
        .. " vars=" .. tostring(vars ~= nil)
        .. " weaponMode=" .. tostring(TDDUPCompanionCore.state.weaponMode)
        .. " firearm=" .. tostring(TDDUPCompanionCore.state.firearmItemType)
        .. " combatMode=" .. tostring(TDDUPCompanionCore.state.combatMode)
        .. " driver=" .. tostring(TDDUPCompanionCore.state.combatDriver)
        .. " task=" .. tostring(brain.currentTask and brain.currentTask.kind or "none")
        .. " relax=" .. tostring(brain.relaxStatus)
        .. " needs H/T/Hy/F/S/I="
        .. tostring(math.floor((brain.needs.hunger or 0))) .. "/"
        .. tostring(math.floor((brain.needs.thirst or 0))) .. "/"
        .. tostring(math.floor((brain.needs.hygiene or 0))) .. "/"
        .. tostring(math.floor((brain.needs.fatigue or 0))) .. "/"
        .. tostring(math.floor((brain.needs.stress or 0)))
        .. " firewall=" .. tostring(TDDUPCompanionCore.state.healthFirewallEnabled)
        .. " finalizeAfterHit=" .. tostring(TDDUPCompanionCore.state.finalizeDeadZombies)
        .. " x=" .. tostring(math.floor(npc:getX() * 10) / 10)
        .. " y=" .. tostring(math.floor(npc:getY() * 10) / 10)
    P.say(player, msg)
end
