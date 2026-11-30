require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/GunLoot/ALifeGunLoot"
require "ProjectALife/Records/ALifeClothingMaster"
require "ProjectALife/Visitors/ALifeVisitorClothing"

ProjectALife = ProjectALife or {}

local Master = ProjectALife.ClothingMaster
local GunLoot = ProjectALife.GunLoot

local Gear = {
    gunChance = 35,
    armorChance = 45,
    styleChance = 40,
    mags = 2,
    metrics = { dressed = 0, armor = 0, style = 0, armed = 0 },
}
ProjectALife.VisitorGear = Gear

Gear.guns = {
    ["Base.Pistol"] = 24, ["Base.Revolver"] = 16, ["Base.Pistol2"] = 10, ["Base.Shotgun"] = 14,
    ["Base.HuntingRifle"] = 14, ["Base.VarmintRifle"] = 12, ["Base.DoubleBarrelShotgun"] = 10, ["Base.JS5_SMG"] = 6,
}

Gear.armor = {
    ["Base.Vest_BulletCivilian"] = 3, ["Base.Jacket_LeatherBlack"] = 3, ["Base.Jacket_LeatherBrown"] = 3,
    ["Base.Jacket_Padded"] = 2, ["Base.Gloves_LeatherGloves"] = 2, ["Base.Gloves_LeatherGlovesBlack"] = 2,
}

Gear.warm = { ["Base.Jacket_LeatherBlack"] = true, ["Base.Jacket_LeatherBrown"] = true, ["Base.Jacket_Padded"] = true }

function Gear.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled("visitcomp_gear") == true
end

function Gear.known(itemType)
    local hydrator = ProjectALife.ProfileHydrator
    if hydrator == nil or type(hydrator.itemKnown) ~= "function" then return true end
    return hydrator.itemKnown(itemType) == true
end

function Gear.seedOf(ctx)
    return tostring(ctx.id or "") .. ":" .. tostring(ctx.seed or 0)
end

function Gear.addArmor(entries, ctx)
    local seed = Gear.seedOf(ctx)
    if not GunLoot.roll(seed, "vc_armor", Gear.armorChance) then return false end
    local itemType = GunLoot.pick(Gear.armor, seed, "vc_armor_pick", function(key)
        if ctx.season == "summer" and Gear.warm[key] == true then return false end
        return Gear.known(key)
    end)
    if itemType == nil then return false end
    local info = Master.layerOf(itemType)
    local ok, replaced = Master.accepts(entries, itemType)
    if info == nil or not ok or #replaced > 0 then return false end
    entries[#entries + 1] = { slot = info.name or "item", itemType = itemType, tint = "" }
    Gear.metrics.armor = Gear.metrics.armor + 1
    return true
end

function Gear.addStyle(entries, ctx)
    local seed = Gear.seedOf(ctx)
    if not GunLoot.roll(seed, "vc_style", Gear.styleChance) then return false end
    local kinds = { "hat" }
    if ctx.season == "winter" then kinds = { "hat", "scarf", "gloves" } elseif ctx.season ~= "summer" then kinds = { "hat", "gloves" } end
    local roll = Master.rng(GunLoot.hash(seed, "vc_style_rng"))
    local category = kinds[roll(#kinds)]
    local pool = Master.candidates(ctx.season, Master.roleKey(ctx.role), category, ctx.sex == "f" and "f" or "m", {})
    local item = Master.pickFrom(pool, roll)
    if item == nil or not Gear.known(item.id) then return false end
    local ok, replaced = Master.accepts(entries, item.id)
    if not ok or #replaced > 0 then return false end
    entries[#entries + 1] = { slot = Master.locationName(item.location) or "Hat", itemType = item.id, tint = "" }
    Gear.metrics.style = Gear.metrics.style + 1
    return true
end

function Gear.dress(entries, ctx)
    if not Gear.on() or type(entries) ~= "table" or type(ctx) ~= "table" then return entries end
    if ctx.band == "teen" or ctx.band == "child" then return entries end
    local added = Gear.addArmor(entries, ctx)
    local styled = Gear.addStyle(entries, ctx)
    if added or styled then
        Gear.metrics.dressed = Gear.metrics.dressed + 1
        if type(Master.ordered) == "function" then return Master.ordered(entries) end
    end
    return entries
end

function Gear.arm(plan, ctx)
    if not Gear.on() or type(plan) ~= "table" or type(plan.weapons) ~= "table" or type(ctx) ~= "table" then return plan end
    if ctx.band == "teen" or ctx.band == "child" then return plan end
    if GunLoot.hasGun(plan.weapons.primary) then return plan end
    local seed = Gear.seedOf(ctx)
    if not GunLoot.roll(seed, "vc_has", Gear.gunChance) then return plan end
    local gun = GunLoot.pick(Gear.guns, seed, "vc_gun", GunLoot.usable)
    if gun == nil then return plan end
    plan.weapons.primary = gun
    if type(plan.ammo) ~= "table" then plan.ammo = { primary = 0, secondary = 0 } end
    plan.ammo.primary = Gear.mags
    plan.ammoMode = type(plan.ammoMode) == "table" and plan.ammoMode or {}
    plan.ammoMode.primary = "magazines"
    plan.firearmsAuthored = true
    Gear.metrics.armed = Gear.metrics.armed + 1
    return plan
end

function Gear.qaLine()
    local m = Gear.metrics
    return "[ALIFE-QA] VisitorGear dressed=" .. tostring(m.dressed) .. " armor=" .. tostring(m.armor) .. " style=" .. tostring(m.style)
        .. " armed=" .. tostring(m.armed)
end

return Gear
