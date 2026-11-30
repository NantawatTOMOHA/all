require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/World/ALifeHeliCalm"
require "ProjectALife/Core/ALifeOptions"

ProjectALife = ProjectALife or {}

local Mix = {
    adapters = {},
    groups = {},
    groupOrder = {},
    groupLimit = 8,
    counts = { normal = 0, music1 = 0, music2 = 0, music3 = 0, music4 = 0, music5 = 0, music6 = 0 },
    variants = {
        { id = "normal", weight = 2, opt = "Heli_Music_NoneWeight" },
        { id = "music1", weight = 1, opt = "Heli_Music_Song1Weight", sound = "ALifeHeli_FlybyMusic1", volume = 1.0, seconds = 25 },
        { id = "music2", weight = 1, opt = "Heli_Music_Song2Weight", sound = "ALifeHeli_FlybyMusic2", volume = 1.0, seconds = 25 },
        { id = "music3", weight = 1, opt = "Heli_Music_Song3Weight", sound = "ALifeHeli_FlybyMusic3", volume = 1.0, seconds = 25 },
        { id = "music4", weight = 1, opt = "Heli_Music_Song4Weight", sound = "ALifeHeli_FlybyMusic4", volume = 1.0, seconds = 41 },
        { id = "music5", weight = 1, opt = "Heli_Music_Song5Weight", sound = "ALifeHeli_FlybyMusic5", volume = 1.0, seconds = 41 },
        { id = "music6", weight = 1, opt = "Heli_Music_Song6Weight", sound = "ALifeHeli_FlybyMusic6", volume = 1.0, seconds = 41 },
    },
}
ProjectALife.HeliSoundMix = Mix

function Mix.enabled()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("helisounds_variants") == true
end

function Mix.roll()
    if type(Mix.adapters.roll) == "function" then return Mix.adapters.roll() end
    if type(ZombRandFloat) == "function" then return ZombRandFloat(0, 1) end
    return 0.5
end

function Mix.byId(id)
    for _, variant in ipairs(Mix.variants) do
        if variant.id == id then return variant end
    end
    return nil
end

function Mix.weightsOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("heli_music_weights") == true
end

function Mix.weightOf(variant)
    if variant.opt ~= nil and Mix.weightsOn() then
        local options = ProjectALife.Options
        if options ~= nil and type(options.number) == "function" then
            return math.floor(options.number(variant.opt, nil, 0, 100))
        end
    end
    return variant.weight
end

function Mix.pick(value)
    local total = 0
    for _, variant in ipairs(Mix.variants) do total = total + Mix.weightOf(variant) end
    if total <= 0 then return "normal" end
    local at, mark, last = (tonumber(value) or 0) * total, 0, "normal"
    for _, variant in ipairs(Mix.variants) do
        local weight = Mix.weightOf(variant)
        if weight > 0 then
            mark = mark + weight
            last = variant.id
            if at < mark then return variant.id end
        end
    end
    return last
end

function Mix.remember(key, id)
    Mix.groups[key] = id
    Mix.groupOrder[#Mix.groupOrder + 1] = key
    while #Mix.groupOrder > Mix.groupLimit do
        Mix.groups[table.remove(Mix.groupOrder, 1)] = nil
    end
end

function Mix.allPasses()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("heli_music_all_passes") == true
end

function Mix.volumeFor(variant)
    local sv = ProjectALife.SoundVolume
    if variant == nil or variant.sound == nil or sv == nil then return 0 end
    return sv.factor(sv.musicCategory(variant.sound))
end

function Mix.assign(flight, groupKey)
    if type(flight) ~= "table" or flight.kind ~= "passby" or not Mix.enabled() then return nil end
    local preset = Mix.takePreset(flight.id)
    local id = preset or (groupKey ~= nil and Mix.groups[groupKey] or nil)
    local lead = id == nil or preset ~= nil
    local rolled, allowed = nil, true
    if lead and preset == nil then
        rolled = Mix.roll()
        id = Mix.pick(rolled)
        Mix.counts[id] = (Mix.counts[id] or 0) + 1
        if groupKey ~= nil then Mix.remember(groupKey, id) end
    end
    local variant = Mix.byId(id)
    if variant ~= nil and variant.sound ~= nil and not Mix.musicOn() then
        id = "normal"
        if groupKey ~= nil then Mix.groups[groupKey] = id end
        variant = Mix.byId(id)
    end
    local calm = ProjectALife.HeliCalm
    local free = Mix.devSpawn == true and Mix.allPasses()
    if lead and variant ~= nil and variant.sound ~= nil and calm ~= nil and calm.on() and not Mix.streamer() and not free then
        allowed = calm.musicAllowed(flight.targetKey)
        if allowed then
            calm.musicUsed(flight.targetKey)
        else
            id = "normal"
            if groupKey ~= nil then Mix.groups[groupKey] = id end
            variant = Mix.byId(id)
        end
    end
    if variant ~= nil and variant.sound ~= nil then
        flight.soundMix = id
        Mix.fitPace(flight, variant)
        flight.soundLead = lead or nil
    end
    if lead and Mix.allPasses() then
        print("[ALIFE-HELI-ORBIT] music roll=" .. tostring(rolled) .. " pick=" .. tostring(id) .. " allowed=" .. tostring(allowed)
            .. " volume=" .. ((variant ~= nil and variant.sound ~= nil) and tostring(Mix.volumeFor(variant)) or "n/a"))
    end
    return id
end

function Mix.timingOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("heli151_music") == true
end

function Mix.fitPace(flight, variant)
    if Mix.timingOn() then return false end
    local seconds = tonumber(variant.seconds)
    if seconds == nil or seconds <= 0 or flight.kind ~= "passby" or flight.hold == true then return false end
    if flight.entryX == nil or flight.centreX == nil then return false end
    local director = ProjectALife.HeliOrbitDirector
    local vanish = director ~= nil and tonumber(director.vanishTiles) or 80
    if director ~= nil and type(director.vanish) == "function" then vanish = tonumber(director.vanish()) or vanish end
    local dx, dy = flight.entryX - flight.centreX, flight.entryY - flight.centreY
    local inbound = math.sqrt(dx * dx + dy * dy)
    local options = ProjectALife.HeliOrbit and ProjectALife.HeliOrbit.settings or nil
    local fast = options ~= nil and tonumber(options.passSpeedMs) or 7
    local left = seconds - inbound / fast
    if left < 4 then left = 4 end
    local out = vanish / left
    if out < 2 then out = 2 elseif out > fast then out = fast end
    flight.speedMs = fast
    flight.paceOut = out
    return true
end

function Mix.musicOn()
    local options = ProjectALife.Options
    return options == nil or type(options.heliMusic) ~= "function" or options.heliMusic() == true
end

function Mix.musicFor(flight)
    if type(flight) ~= "table" or flight.soundMix == nil or flight.soundLead ~= true or not Mix.enabled() then return nil end
    if not Mix.musicOn() then return nil end
    if Mix.streamer() then return nil end
    local variant = Mix.byId(flight.soundMix)
    if variant == nil or variant.sound == nil then return nil end
    local streamer = ProjectALife.StreamerMode
    if streamer ~= nil and streamer.blocks(variant.sound) then return nil end
    return variant
end

Mix.presets = {}

function Mix.preset(flightId, id)
    Mix.presets[tostring(flightId)] = id
end

function Mix.takePreset(flightId)
    local key = tostring(flightId)
    local id = Mix.presets[key]
    Mix.presets[key] = nil
    if id ~= nil and Mix.byId(id) == nil then return nil end
    return id
end

function Mix.streamer()
    if type(Mix.adapters.streamer) == "function" then return Mix.adapters.streamer() == true end
    local settings = ProjectALife.Settings
    if settings ~= nil and type(settings.current) == "table" and settings.current.streamerMode == true then return true end
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    return type(vars) == "table" and vars.Streamer_Mode == true
end

function Mix.qaLine()
    local c = Mix.counts
    return string.format("[ALIFE-QA] HeliSoundMix on=%s rolls normal=%d music1=%d music2=%d music3=%d music4=%d music5=%d music6=%d",
        tostring(Mix.enabled()), c.normal, c.music1, c.music2, c.music3, c.music4, c.music5, c.music6)
end

return Mix
