require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}
if ProjectALife.ModGuns ~= nil then return ProjectALife.ModGuns end

local Guns = {
    settings = {
        burstRounds = 3,
        burstRoundsMax = 4,
        cacheMax = 256,
    },
    metrics = { modes = 0, selected = 0, bursts = 0, missingSounds = 0, freeEmitters = 0,
        spritesRepaired = 0, unresolvedModels = 0 },
    sounds = {}, soundCount = 0,
    models = {}, modelCount = 0,
}
ProjectALife.ModGuns = Guns

function Guns.row()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("compat_modguns") == true
end

function Guns.ask(object, method, argument)
    if object == nil then return nil end
    local getter = object[method]
    if type(getter) ~= "function" then return nil end
    local ok, value
    if argument ~= nil then ok, value = pcall(getter, object, argument)
    else ok, value = pcall(getter, object) end
    if ok then return value end
    return nil
end

function Guns.modeKind(text)
    if text == nil then return nil end
    local s = string.gsub(string.lower(tostring(text)), "[^a-z]", "")
    if s == "" or s == "null" then return nil end
    if string.find(s, "safe", 1, true) then return "safe" end
    if string.find(s, "burst", 1, true) then return "burst" end
    if string.find(s, "semi", 1, true) or string.find(s, "single", 1, true) then return "single" end
    if string.find(s, "auto", 1, true) or string.find(s, "full", 1, true) then return "auto" end
    return "single"
end

function Guns.kind(item)
    return Guns.modeKind(Guns.ask(item, "getFireMode"))
end

function Guns.possible(item)
    local list = {}
    local modes = Guns.ask(item, "getFireModePossibilities")
    local count = tonumber(Guns.ask(modes, "size")) or 0
    for index = 0, count - 1 do
        local raw = Guns.ask(modes, "get", index)
        if raw ~= nil then
            local kind = Guns.modeKind(raw)
            if kind ~= nil then list[#list + 1] = { raw = tostring(raw), kind = kind } end
        end
    end
    return list
end

function Guns.can(item, kind)
    for _, mode in ipairs(Guns.possible(item)) do
        if mode.kind == kind then return mode.raw end
    end
    return nil
end

function Guns.isAutomatic(item)
    if item == nil or Guns.kind(item) ~= "auto" then return false end
    if #Guns.possible(item) == 0 then return true end
    return Guns.can(item, "auto") ~= nil
end

function Guns.isBurst(item)
    return item ~= nil and Guns.kind(item) == "burst"
end

function Guns.burstRounds(item)
    local s = Guns.settings
    local most = math.max(2, math.floor(tonumber(s.burstRoundsMax) or 4))
    local perShot = math.floor(tonumber(Guns.ask(item, "getAmmoPerShoot")) or 0)
    if perShot >= 2 then return math.min(most, perShot) end
    return math.max(2, math.min(most, math.floor(tonumber(s.burstRounds) or 3)))
end

function Guns.select(item, wanted)
    if item == nil or type(wanted) ~= "string" then return nil end
    local kind = Guns.modeKind(wanted)
    if kind == nil then return nil end
    local current = Guns.ask(item, "getFireMode")
    if Guns.modeKind(current) == kind then return tostring(current) end
    local raw = Guns.can(item, kind)
    if raw == nil then return nil end
    if type(item.setFireMode) ~= "function" or type(item.setAmmoPerShoot) ~= "function" then return nil end
    local rounds = kind == "burst" and Guns.burstRounds(item) or 1
    if not pcall(item.setFireMode, item, raw) then return nil end
    pcall(item.setAmmoPerShoot, item, rounds)
    Guns.metrics.selected = Guns.metrics.selected + 1
    return raw
end

function Guns.doctrine(item, sniper)
    if sniper == true then return Guns.select(item, "single") end
    local raw = Guns.select(item, "auto") or Guns.select(item, "burst")
    if raw == nil and Guns.kind(item) == "safe" then raw = Guns.select(item, "single") end
    return raw
end

function Guns.remember(field, countField, key, value)
    if Guns[countField] >= Guns.settings.cacheMax then
        Guns[field] = {}
        Guns[countField] = 0
    end
    local cache = Guns[field]
    if cache[key] == nil then Guns[countField] = Guns[countField] + 1 end
    cache[key] = value
    return value
end

function Guns.soundKnown(name)
    if type(name) ~= "string" or name == "" then return false end
    local cached = Guns.sounds[name]
    if cached ~= nil then return cached end
    if type(getScriptManager) ~= "function" then return true end
    local manager = getScriptManager()
    if manager == nil or type(manager.getGameSound) ~= "function" then return true end
    local ok, sound = pcall(manager.getGameSound, manager, name)
    if not ok then return true end
    return Guns.remember("sounds", "soundCount", name, sound ~= nil)
end

function Guns.reportSound(weapon, report)
    if not Guns.row() or report == nil or Guns.soundKnown(report) then return report end
    Guns.metrics.missingSounds = Guns.metrics.missingSounds + 1
    local fallback = ProjectALife.ShotFallback
    if fallback == nil or type(fallback.classOf) ~= "function" or type(fallback.sounds) ~= "table" then return report end
    local ok, class = pcall(fallback.classOf, weapon)
    if ok and fallback.sounds[class] ~= nil then return fallback.sounds[class] end
    return report
end

function Guns.shotEmitter(shell)
    if not Guns.row() or shell == nil or type(getWorld) ~= "function" then return nil end
    local x, y, z = Guns.ask(shell, "getX"), Guns.ask(shell, "getY"), Guns.ask(shell, "getZ")
    if tonumber(x) == nil or tonumber(y) == nil then return nil end
    local world = getWorld()
    if world == nil or type(world.getFreeEmitter) ~= "function" then return nil end
    local ok, emitter = pcall(world.getFreeEmitter, world, x, y, tonumber(z) or 0)
    if not ok or emitter == nil then return nil end
    Guns.metrics.freeEmitters = Guns.metrics.freeEmitters + 1
    return emitter
end

function Guns.modelResolves(name, module)
    if type(name) ~= "string" or name == "" then return false end
    local key = tostring(module or "") .. "|" .. name
    local cached = Guns.models[key]
    if cached ~= nil then return cached end
    if type(getScriptManager) ~= "function" then return true end
    local manager = getScriptManager()
    if manager == nil or type(manager.getModelScript) ~= "function" then return true end
    local found = false
    local ok, model = pcall(manager.getModelScript, manager, name)
    if ok and model ~= nil then found = true end
    if not found and type(module) == "string" and module ~= "" and not string.find(name, ".", 1, true) then
        ok, model = pcall(manager.getModelScript, manager, module .. "." .. name)
        found = ok and model ~= nil
    end
    return Guns.remember("models", "modelCount", key, found)
end

function Guns.spriteCandidates(item)
    local names, seen = {}, {}
    local function add(name)
        if type(name) == "string" and name ~= "" and name ~= "null" and not seen[name] then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    local list = Guns.ask(item, "getWeaponSpritesByIndex")
    local count = tonumber(Guns.ask(list, "size")) or 0
    local index = tonumber(Guns.ask(item, "getModelIndex")) or -1
    if index >= 0 and index < count then add(Guns.ask(list, "get", index)) end
    for at = 0, count - 1 do add(Guns.ask(list, "get", at)) end
    add(Guns.ask(Guns.ask(item, "getScriptItem"), "getWeaponSprite"))
    add(Guns.ask(Guns.ask(item, "getScriptItem"), "getStaticModel"))
    return names
end

function Guns.ensureModel(item)
    if not Guns.row() or item == nil or Guns.ask(item, "isAimedFirearm") ~= true then return false end
    local module = Guns.ask(item, "getModule")
    local current = Guns.ask(item, "getStaticModel")
    if type(current) == "string" and current ~= "" and Guns.modelResolves(current, module) then return true end
    if type(item.setWeaponSprite) ~= "function" then return false end
    for _, name in ipairs(Guns.spriteCandidates(item)) do
        if name ~= current and Guns.modelResolves(name, module) and pcall(item.setWeaponSprite, item, name) then
            Guns.metrics.spritesRepaired = Guns.metrics.spritesRepaired + 1
            return true
        end
    end
    Guns.metrics.unresolvedModels = Guns.metrics.unresolvedModels + 1
    return false
end

return Guns
