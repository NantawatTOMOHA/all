ProjectALife = ProjectALife or {}
if ProjectALife.ShotFallback ~= nil then return ProjectALife.ShotFallback end

local Fallback = {
    sounds = { handgun = "M9Shoot", revolver = "M625Shoot", smg = "M16Shoot", rifle = "M16Shoot",
        shotgun = "JS2000ShotgunShoot", sniper = "MSR788Shoot" },
    shellWords = { "shell", "gauge", "buckshot", "slug" },
    quietWords = { "silenc", "suppress", "muffl" },
    metrics = { sounds = 0, flashes = 0 },
}
ProjectALife.ShotFallback = Fallback

function Fallback.row()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("compat_shot_fallback") == true
end

function Fallback.ask(object, method)
    if object == nil or type(object[method]) ~= "function" then return nil end
    local ok, value = pcall(object[method], object)
    if ok then return value end
    return nil
end

function Fallback.firearm(weapon)
    if weapon == nil then return false end
    return Fallback.ask(weapon, "isAimedFirearm") == true
end

function Fallback.classOf(weapon)
    local full = Fallback.ask(weapon, "getFullType")
    local loot = ProjectALife.ModLoot
    local info = type(full) == "string" and loot ~= nil and type(loot.weaponInfo) == "function" and loot.weaponInfo(full) or nil
    if info ~= nil and Fallback.sounds[info.class] ~= nil then return info.class end
    local kind = Fallback.ask(weapon, "getAmmoType")
    local ammo = string.lower(tostring(Fallback.ask(kind, "getItemKey") or kind or ""))
    for index = 1, #Fallback.shellWords do
        if string.find(ammo, Fallback.shellWords[index], 1, true) ~= nil then return "shotgun" end
    end
    if Fallback.ask(weapon, "isTwoHandWeapon") == true then return "rifle" end
    return "handgun"
end

function Fallback.named(text)
    for index = 1, #Fallback.quietWords do
        if string.find(text, Fallback.quietWords[index], 1, true) ~= nil then return true end
    end
    return false
end

function Fallback.quiet(weapon)
    if Fallback.named(string.lower(tostring(Fallback.ask(weapon, "getFullType") or ""))) then return true end
    local parts = Fallback.ask(weapon, "getAllWeaponParts")
    local count = tonumber(Fallback.ask(parts, "size")) or 0
    for index = 0, count - 1 do
        local ok, part = pcall(parts.get, parts, index)
        if ok and Fallback.named(string.lower(tostring(Fallback.ask(part, "getFullType") or ""))) then return true end
    end
    local current = tonumber(Fallback.ask(weapon, "getSoundRadius"))
    local base = tonumber(Fallback.ask(Fallback.ask(weapon, "getScriptItem"), "getSoundRadius"))
    return current ~= nil and base ~= nil and base > 0 and current <= base * 0.5
end

function Fallback.visible(weapon)
    return Fallback.row() and Fallback.firearm(weapon)
end

function Fallback.sound(weapon)
    if not Fallback.visible(weapon) then return nil end
    Fallback.metrics.sounds = Fallback.metrics.sounds + 1
    return Fallback.sounds[Fallback.classOf(weapon)]
end

return Fallback
