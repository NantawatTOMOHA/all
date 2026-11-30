require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeFeatures"
require "ProjectALife/Core/ALifeOptions"
require "ProjectALife/Records/ALifeFactionSpawnRules"
require "ProjectALife/Combat/ALifeSuppression"

ProjectALife = ProjectALife or {}

local Jugg = {
    settings = {
        raidJuggernauts = 1,
        raidJuggernautsMany = 2,
        raidManyWaves = 4,
        variantWeights = {
            military = { ironclad = 2, trooper = 5, breacher = 2 },
            elite = { ironclad = 2, trooper = 4, breacher = 3 },
            law = { ironclad = 1, trooper = 2, breacher = 5 },
            crime = { ironclad = 5, trooper = 2, breacher = 2 },
            raider = { ironclad = 5, trooper = 2, breacher = 2 },
            default = { ironclad = 1, trooper = 1, breacher = 1 },
        },
        healthScale = 25,
        playerFireToughness = 25,
        damageReduction = 45,
        walkOnly = true,
        uncappedAmmo = true,
        hipFlashLift = -0.15,
        hipMuzzle = 1.0,
        damageOutput = 35,
        aimPlayerPercent = 30,
        aimZombiePercent = 45,
        reloadMs = 4000,
        pace = 0.8,
        magazines = 8,
        weapons = { "Base.ALifeM60", "Base.AssaultRifle" },
        reloadByWeapon = { ["Base.ALifeM60"] = 8000 },
        m60 = "Base.ALifeM60",
        m60Belt = "Base.ALifeM60Belt",
        m60BurstHuman = 24,
        m60BurstZombie = 8,
        m60ConditionMin = 5,
        m60ConditionMax = 10,
        m60RepairCapPercent = 30,
    },
    variantOrder = { "ironclad", "trooper", "breacher" },
    variants = {
        ironclad = {
            wear = {
                Hat = "Base.Hat_MetalHelmet", Gorget = "Base.Gorget_Metal", Cuirass = "Base.Cuirass_Metal",
                Tshirt = "Base.Tshirt_Metal", Hands = "Base.Gloves_MetalArmour", Shoes = "Base.Shoes_ArmyBoots",
                LeftShoulder = "Base.Shoulderpad_Articulated_L_Metal", RightShoulder = "Base.Shoulderpad_Articulated_R_Metal",
                LeftForearm = "Base.Vambrace_FullMetal_Left", RightForearm = "Base.Vambrace_FullMetal_Right",
                LeftThigh = "Base.ThighMetal_L", RightThigh = "Base.ThighMetal_R",
                LeftGreave = "Base.ShinKneeGuard_L_Metal", RightGreave = "Base.ShinKneeGuard_R_Metal",
            },
            fill = { Jacket = "Base.Jacket_Black", Pants = "Base.Trousers_Black" },
            drop = { "Mask", "Eyes" },
        },
        trooper = {
            wear = {
                Hat = "Base.Hat_Army", Mask = "Base.Hat_GasMask", Vest = "Base.Vest_BulletArmy",
                Hands = "Base.Gloves_LeatherGlovesBlack", Shoes = "Base.Shoes_ArmyBoots",
                LeftElbow = "Base.ElbowPad_Left_Military", RightElbow = "Base.ElbowPad_Right_Military",
                LeftForearm = "Base.Vambrace_BodyArmour_Left_Army", RightForearm = "Base.Vambrace_BodyArmour_Right_Army",
                LeftThigh = "Base.ThighBodyArmour_L_Army", RightThigh = "Base.ThighBodyArmour_R_Army",
                LeftKnee = "Base.Kneepad_Left_Military", RightKnee = "Base.Kneepad_Right_Military",
                LeftGreave = "Base.GreaveBodyArmour_Left_Army", RightGreave = "Base.GreaveBodyArmour_Right_Army",
            },
            fill = { Jacket = "Base.Jacket_Black", Pants = "Base.Trousers_Black" },
            drop = { "Eyes" },
        },
        breacher = {
            wear = {
                Hat = "Base.Hat_RiotHelmet", Top = "Base.Boilersuit_SWAT", Vest = "Base.Vest_BulletSWAT",
                Hands = "Base.Gloves_LeatherGlovesBlack", Shoes = "Base.Shoes_BlackBoots",
                LeftElbow = "Base.ElbowPad_Left_Tactical", RightElbow = "Base.ElbowPad_Right_Tactical",
                LeftForearm = "Base.Vambrace_BodyArmour_Left_SWAT", RightForearm = "Base.Vambrace_BodyArmour_Right_SWAT",
                LeftThigh = "Base.ThighBodyArmour_L_SWAT", RightThigh = "Base.ThighBodyArmour_R_SWAT",
                LeftKnee = "Base.Kneepad_Left_Tactical", RightKnee = "Base.Kneepad_Right_Tactical",
                LeftGreave = "Base.GreaveBodyArmour_Left_SWAT", RightGreave = "Base.GreaveBodyArmour_Right_SWAT",
            },
            drop = { "Pants", "Jacket", "Mask", "Eyes" },
        },
    },
    installed = false,
    metrics = { raid = 0, geared = 0, unpinned = 0, m60 = 0, m60Bursts = 0, m60Worn = 0,
        variants = { ironclad = 0, trooper = 0, breacher = 0 } },
}
ProjectALife.Juggernaut = Jugg

function Jugg.on()
    local lab = ProjectALife.Experiments
    if not (lab ~= nil and type(lab.enabled) == "function" and lab.enabled("jugg_class") == true) then return false end
    return ProjectALife.Features == nil or ProjectALife.Features.on("Juggernauts")
end

function Jugg.fixOn(row)
    local lab = ProjectALife.Experiments
    return Jugg.on() and type(lab.enabled) == "function" and lab.enabled(row) == true
end

function Jugg.roll(key)
    local hash = 0
    key = tostring(key)
    for index = 1, #key do hash = (hash * 31 + string.byte(key, index)) % 1000003 end
    return hash % 100
end

function Jugg.blocOf(faction)
    local rules = ProjectALife.FactionSpawnRules
    if rules == nil or type(rules.blocOf) ~= "function" then return nil end
    local ok, bloc = pcall(rules.blocOf, faction)
    if ok then return bloc end
    return nil
end

function Jugg.raidCount(wavesTotal)
    if not Jugg.on() then return 0 end
    local s, total = Jugg.settings, math.floor(tonumber(wavesTotal) or 0)
    if total <= 0 then return 0 end
    if total >= (tonumber(s.raidManyWaves) or 4) then return math.max(0, tonumber(s.raidJuggernautsMany) or 0) end
    return math.max(0, tonumber(s.raidJuggernauts) or 0)
end

function Jugg.raidConducts(state, waveNumber, offset, count, size)
    local conducts = { "leader", "medic" }
    if type(state) ~= "table" or tonumber(waveNumber) ~= tonumber(state.wavesTotal) then return conducts end
    size, offset, count = math.floor(tonumber(size) or 0), math.floor(tonumber(offset) or 0), math.floor(tonumber(count) or 0)
    local wanted = math.min(Jugg.raidCount(state.wavesTotal), math.max(0, size - 1))
    if Jugg.fixOn("juggfix2_single") and state.juggernautsPerCrew == nil then wanted = math.min(wanted, 1)
    elseif tonumber(state.juggernautsPerCrew) ~= nil then wanted = math.min(wanted, math.floor(tonumber(state.juggernautsPerCrew))) end
    if wanted <= 0 then return conducts end
    local first = size - wanted + 1
    for index = 1, count do
        if offset + index >= first then
            conducts[index] = "juggernaut"
            Jugg.metrics.raid = Jugg.metrics.raid + 1
        elseif conducts[index] == nil then
            conducts[index] = ""
        end
    end
    return conducts
end

function Jugg.factionOf(plan, actor)
    local id = type(plan) == "table" and plan.factionId or nil
    if id == nil and type(actor) == "table" then id = actor.factionId end
    local catalog = ProjectALife.Catalog
    if id == nil or catalog == nil or type(catalog.faction) ~= "function" then return nil end
    local ok, faction = pcall(catalog.faction, id)
    return ok and type(faction) == "table" and faction or nil
end

function Jugg.variantFor(uid, faction)
    local s = Jugg.settings
    local bloc = Jugg.blocOf(faction)
    local weights = (bloc ~= nil and s.variantWeights[bloc]) or s.variantWeights.default
    local total = 0
    for _, name in ipairs(Jugg.variantOrder) do total = total + math.max(0, tonumber(weights[name]) or 0) end
    if total <= 0 then return Jugg.variantOrder[1] end
    local point = Jugg.roll(tostring(uid) .. ":jugg_variant") % total
    for _, name in ipairs(Jugg.variantOrder) do
        point = point - math.max(0, tonumber(weights[name]) or 0)
        if point < 0 then return name end
    end
    return Jugg.variantOrder[#Jugg.variantOrder]
end

function Jugg.itemOk(item)
    local hydrator = ProjectALife.ProfileHydrator
    if hydrator == nil or type(hydrator.itemKnown) ~= "function" then return true end
    local ok, known = pcall(hydrator.itemKnown, item)
    return not ok or known == true
end

function Jugg.m60On()
    local lab = ProjectALife.Experiments
    return Jugg.on() and type(lab.enabled) == "function" and lab.enabled("jugg_m60") == true
        and (ProjectALife.Features == nil or ProjectALife.Features.on("SpecialWeapons"))
end

function Jugg.m60Allowed()
    local options = ProjectALife.Options
    return options == nil or type(options.m60Enabled) ~= "function" or options.m60Enabled() ~= false
end

function Jugg.m60Ready()
    if not Jugg.m60On() or not Jugg.m60Allowed() then return false end
    local hydrator = ProjectALife.ProfileHydrator
    if hydrator == nil or type(hydrator.itemKnown) ~= "function" then return false end
    local gunOk, gunKnown = pcall(hydrator.itemKnown, Jugg.settings.m60)
    local beltOk, beltKnown = pcall(hydrator.itemKnown, Jugg.settings.m60Belt)
    return gunOk and gunKnown == true and beltOk and beltKnown == true
end

function Jugg.weaponFor()
    for _, item in ipairs(Jugg.settings.weapons) do
        if item == Jugg.settings.m60 then
            if Jugg.m60Ready() then return item end
        elseif Jugg.itemOk(item) then
            return item
        end
    end
    return nil
end

function Jugg.m60Percent(roll)
    local s = Jugg.settings
    local low = math.max(1, math.min(100, tonumber(s.m60ConditionMin) or 5))
    local high = math.max(low, math.min(100, tonumber(s.m60ConditionMax) or low))
    local steps = math.floor((high - low) * 10 + 0.5)
    local pick = tonumber(roll)
    if pick == nil then pick = (type(ZombRand) == "function" and steps > 0) and ZombRand(steps + 1) or math.floor(steps / 2) end
    return low + math.max(0, math.min(steps, pick)) / 10
end

function Jugg.m60Rating()
    return math.max(0.1, math.min(10, Jugg.m60Percent() / 10))
end

function Jugg.isM60(item)
    if item == nil or type(item.getFullType) ~= "function" then return false end
    local ok, fullType = pcall(item.getFullType, item)
    return ok and tostring(fullType) == Jugg.settings.m60
end

function Jugg.wearOut(item, roll)
    if not Jugg.isM60(item) or type(item.setCondition) ~= "function" or type(item.getConditionMax) ~= "function" then
        return false
    end
    local data
    if type(item.getModData) == "function" then
        local okData, value = pcall(item.getModData, item)
        if okData and type(value) == "table" then data = value end
    end
    local okMax, current = pcall(item.getConditionMax, item)
    current = okMax and tonumber(current) or 0
    local maximum = data ~= nil and tonumber(data.ProjectALifeScriptConditionMax) or current
    if maximum <= 0 then return false end
    local s = Jugg.settings
    local target = data ~= nil and tonumber(data.ProjectALifeJuggM60Condition) or nil
    if target == nil then target = math.max(1, math.floor(maximum * Jugg.m60Percent(roll) / 100 + 0.5)) end
    local cap = math.max(target, math.floor(maximum * math.max(1, tonumber(s.m60RepairCapPercent) or 30) / 100 + 0.5))
    if cap < current and type(item.setConditionMax) == "function" then pcall(item.setConditionMax, item, cap) end
    pcall(item.setCondition, item, math.min(maximum, target))
    if data ~= nil then
        data.ProjectALifeWorn = true
        data.ProjectALifeJuggM60 = true
        data.ProjectALifeScriptConditionMax = maximum
        data.ProjectALifeJuggM60Condition = target
    end
    Jugg.metrics.m60Worn = Jugg.metrics.m60Worn + 1
    return true
end

function Jugg.wearOutList(list)
    local count = 0
    if list == nil or type(list.size) ~= "function" or type(list.get) ~= "function" then return 0 end
    for index = 0, list:size() - 1 do
        local entry = list:get(index)
        if entry ~= nil and type(entry.getItem) == "function" and type(entry.getFullType) ~= "function" then
            local okItem, item = pcall(entry.getItem, entry)
            entry = okItem and item or nil
        end
        if Jugg.wearOut(entry) then count = count + 1 end
    end
    return count
end

function Jugg.releaseShell(shell)
    if shell == nil then return 0 end
    local count = 0
    if type(shell.getInventory) == "function" then
        local ok, inventory = pcall(shell.getInventory, shell)
        if ok and inventory ~= nil and type(inventory.getItems) == "function" then
            local okItems, items = pcall(inventory.getItems, inventory)
            if okItems then count = count + Jugg.wearOutList(items) end
        end
    end
    for _, getter in ipairs({ "getPrimaryHandItem", "getSecondaryHandItem" }) do
        if type(shell[getter]) == "function" then
            local ok, held = pcall(shell[getter], shell)
            if ok and Jugg.wearOut(held) then count = count + 1 end
        end
    end
    if type(shell.getAttachedItems) == "function" then
        local ok, attached = pcall(shell.getAttachedItems, shell)
        if ok then count = count + Jugg.wearOutList(attached) end
    end
    return count
end

function Jugg.m60Burst(shell, weapon, zombieTarget)
    if not Jugg.m60On() or not Jugg.isM60(weapon) or not Jugg.heavyBody(shell) then return nil end
    Jugg.metrics.m60Bursts = Jugg.metrics.m60Bursts + 1
    if zombieTarget == true then return Jugg.settings.m60BurstZombie end
    return Jugg.settings.m60BurstHuman
end

function Jugg.dress(plan, name)
    local variant = Jugg.variants[tostring(name)]
    if variant == nil then return nil end
    local want, slots, dropped, present, kept = {}, {}, {}, {}, {}
    for slot, item in pairs(variant.wear) do
        if Jugg.itemOk(item) then want[slot] = item; slots[#slots + 1] = slot end
    end
    for _, slot in ipairs(variant.drop or {}) do dropped[slot] = true end
    for _, entry in ipairs(plan.clothing) do
        local slot = type(entry) == "table" and entry.slot or nil
        if slot == nil or (want[slot] == nil and dropped[slot] ~= true) then
            kept[#kept + 1] = entry
            if slot ~= nil then present[slot] = true end
        end
    end
    for slot, item in pairs(variant.fill or {}) do
        if present[slot] ~= true and want[slot] == nil and Jugg.itemOk(item) then
            want[slot] = item; slots[#slots + 1] = slot
        end
    end
    table.sort(slots)
    for _, slot in ipairs(slots) do kept[#kept + 1] = { slot = slot, itemType = want[slot] } end
    plan.clothing = kept
    plan.juggernautVariant = tostring(name)
    Jugg.metrics.variants[tostring(name)] = (Jugg.metrics.variants[tostring(name)] or 0) + 1
    local hydrator = ProjectALife.ProfileHydrator
    if hydrator ~= nil and type(hydrator.renderOrder) == "function" then pcall(hydrator.renderOrder, plan.clothing) end
    return variant
end

function Jugg.gearPlan(plan, profile, actor)
    if type(plan) ~= "table" or type(plan.clothing) ~= "table" or not Jugg.on() then return false end
    local memory = type(actor) == "table" and actor.memory or nil
    if type(memory) ~= "table" or memory.juggernaut ~= true then return false end
    local s = Jugg.settings
    local name = memory.juggernautVariant
    if Jugg.variants[tostring(name)] == nil then
        name = Jugg.variantFor(actor.uid or plan.appearanceSeed or plan.actorUid, Jugg.factionOf(plan, actor))
    end
    Jugg.dress(plan, name)
    local weapon = Jugg.weaponFor()
    if weapon ~= nil then
        plan.weapons = type(plan.weapons) == "table" and plan.weapons or {}
        plan.weapons.primary = weapon
        plan.ammo = type(plan.ammo) == "table" and plan.ammo or {}
        plan.ammoMode = type(plan.ammoMode) == "table" and plan.ammoMode or {}
        plan.ammo.primary = math.max(tonumber(plan.ammo.primary) or 0, s.magazines)
        plan.ammoMode.primary = "magazines"
        if Jugg.fixOn("juggfix_m60fire") then plan.firearmsAuthored = true end
        if weapon == s.m60 then
            plan.drop = type(plan.drop) == "table" and plan.drop or {}
            plan.drop.weaponConditionBy = type(plan.drop.weaponConditionBy) == "table" and plan.drop.weaponConditionBy or {}
            plan.drop.weaponConditionBy[weapon] = Jugg.m60Rating()
            Jugg.metrics.m60 = Jugg.metrics.m60 + 1
        end
    end
    plan.health = math.max(1, (tonumber(plan.health) or 100) * s.healthScale)
    plan.damageReduction = math.min(90, math.max(tonumber(plan.damageReduction) or 0, s.damageReduction))
    plan.damageOutput = math.max(1, math.min(tonumber(plan.damageOutput) or 100, s.damageOutput))
    plan.aimPlayerPercent = s.aimPlayerPercent
    plan.aimZombiePercent = s.aimZombiePercent
    plan.juggernaut = true
    Jugg.metrics.geared = Jugg.metrics.geared + 1
    return true
end

function Jugg.heavyBody(shell)
    if shell == nil or type(shell.getModData) ~= "function" or not Jugg.on() then return false end
    local ok, data = pcall(shell.getModData, shell)
    return ok and type(data) == "table" and data.ProjectALifeJuggernaut == true
end

function Jugg.uncappedAmmo(shell, item)
    if Jugg.settings.uncappedAmmo ~= true or not Jugg.fixOn("juggfix_m60fire") then return false end
    return Jugg.heavyBody(shell) or (Jugg.m60On() and Jugg.isM60(item))
end

function Jugg.variantOfBody(shell)
    if not Jugg.heavyBody(shell) then return nil end
    local ok, data = pcall(shell.getModData, shell)
    return ok and type(data) == "table" and data.ProjectALifeJuggernautVariant or nil
end

function Jugg.hipPose(shell)
    local animations = ProjectALife.Animations
    local current = animations ~= nil and type(animations.current) == "table" and animations.current[shell] or nil
    return type(current) == "string" and string.sub(current, 1, 8) == "heavy_hi"
end

function Jugg.shotOrigin(shell, event)
    if type(event) ~= "table" or not Jugg.fixOn("juggfix_hipfx") or not Jugg.heavyBody(shell) or not Jugg.hipPose(shell) then
        return false
    end
    local s = Jugg.settings
    event.hz = math.floor((tonumber(s.hipFlashLift) or 0) * 100 + 0.5)
    event.mz = math.floor((tonumber(s.hipMuzzle) or 0.6) * 100 + 0.5)
    return true
end

function Jugg.reloadMs(shell)
    if not Jugg.heavyBody(shell) then return nil end
    local ok, fullType = pcall(function() return shell:getPrimaryHandItem():getFullType() end)
    local byWeapon = ok and Jugg.settings.reloadByWeapon[tostring(fullType)] or nil
    return tonumber(byWeapon) or Jugg.settings.reloadMs
end

function Jugg.install()
    if Jugg.installed then return true end
    local suppression = ProjectALife.Suppression
    if suppression ~= nil and type(suppression.pinned) == "function" and type(suppression.aimScale) == "function" then
        local pinned, aimScale = suppression.pinned, suppression.aimScale
        suppression.pinned = function(shell, now)
            if Jugg.heavyBody(shell) then
                Jugg.metrics.unpinned = Jugg.metrics.unpinned + 1
                return false
            end
            return pinned(shell, now)
        end
        suppression.aimScale = function(shell, now)
            if Jugg.heavyBody(shell) then return 1 end
            return aimScale(shell, now)
        end
    end
    local fence = ProjectALife.AIFence
    if fence ~= nil then
        fence.juggernautPace = Jugg.settings.pace
        fence.juggernautWalkOnly = Jugg.settings.walkOnly == true
        fence.juggernautToughness = Jugg.settings.playerFireToughness
    end
    Jugg.installed = true
    return true
end

Jugg.install()

return Jugg
