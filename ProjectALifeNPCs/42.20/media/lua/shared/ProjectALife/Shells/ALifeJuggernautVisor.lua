require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeFeatures"
require "ProjectALife/Shells/ALifeAIFence"

ProjectALife = ProjectALife or {}

local Visor = {
    settings = {
        variant = "breacher",
        faceplate = 0.045,
        glass = 0.035,
        bareHeadScale = 8,
        faceplateSound = "ArmourBreakMetal",
        glassSound = "SmashWindow",
    },
    stages = { "faceplate", "glass" },
    fields = { faceplate = "ProjectALifeVisorFaceplate", glass = "ProjectALifeVisorGlass" },
    barks = { faceplate = "visor1", glass = "visor2" },
    metrics = { soaked = 0, broken = 0, bare = 0 },
    adapters = {},
    installed = false,
}
ProjectALife.JuggernautVisor = Visor

function Visor.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("jugg_class") == true
        and lab.enabled("juggfix_visor") == true and (ProjectALife.Features == nil or ProjectALife.Features.on("Juggernauts"))
end

function Visor.fits(data)
    return type(data) == "table" and data.ProjectALifeJuggernaut == true
        and data.ProjectALifeJuggernautVariant == Visor.settings.variant
end

function Visor.pool(data, stage, maximum)
    local field = Visor.fields[stage]
    local value = tonumber(data[field])
    if value == nil then
        value = math.max(0, (tonumber(Visor.settings[stage]) or 0) * math.max(1, tonumber(maximum) or 1))
        data[field] = value
    end
    return value
end

function Visor.cue(shell, stage)
    if type(Visor.adapters.cue) == "function" then return Visor.adapters.cue(shell, stage) end
    local sound = Visor.settings[stage .. "Sound"]
    local cues = ProjectALife.HeavyCues
    local data = shell ~= nil and type(shell.getModData) == "function" and shell:getModData() or nil
    if type(data) == "table" then data.ProjectALifeVisorStage = stage end
    if type(sound) == "string" and cues ~= nil and type(cues.playAt) == "function" then
        pcall(cues.playAt, shell, sound, { uid = type(data) == "table" and data.ProjectALifeUID or nil, visor = stage })
    end
    local voice = ProjectALife.JuggernautVoice
    if voice ~= nil and type(voice.event) == "function" then pcall(voice.event, shell, Visor.barks[stage], nil, true) end
    return true
end

function Visor.guard(shell, data, before, target, maximum)
    if not Visor.on() or not Visor.fits(data) then return target end
    before, target = tonumber(before) or 0, tonumber(target) or 0
    local damage = before - target
    if damage <= 0 then return target end
    for _, stage in ipairs(Visor.stages) do
        local left = Visor.pool(data, stage, maximum)
        if left > 0 then
            local soaked = math.min(left, damage)
            data[Visor.fields[stage]] = left - soaked
            damage = damage - soaked
            Visor.metrics.soaked = Visor.metrics.soaked + 1
            if left - soaked <= 0 then
                Visor.metrics.broken = Visor.metrics.broken + 1
                Visor.cue(shell, stage)
            end
            if damage <= 0 then return before end
        end
    end
    Visor.metrics.bare = Visor.metrics.bare + 1
    return before - damage * math.max(1, tonumber(Visor.settings.bareHeadScale) or 1)
end

function Visor.install()
    if Visor.installed then return true end
    local fence = ProjectALife.AIFence
    if fence == nil then return false end
    fence.headGuard = Visor.guard
    Visor.installed = true
    return true
end

Visor.install()

return Visor
