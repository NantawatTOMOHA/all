require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeFeatures"
require "ProjectALife/Radio/ALifeRadioReserved"

ProjectALife = ProjectALife or {}

if ProjectALife.Radio3 ~= nil then return ProjectALife.Radio3 end

local R3 = {
    numbers = {
        gridStep = 200,
        candidates = ProjectALife.RadioReserved.sequence("field"),
        legacyCandidates = { 143500, 141700, 139900, 137300 },
        firstCallHours = 5,
        firstCallJitter = 2,
        firstEventDay = 2,
        chatterMinMinutes = 15,
        chatterMaxMinutes = 40,
        chatterRetryMinutes = 20,
        chatterRecent = 6,
        tipCooldownHours = 72,
        tipMax = 3,
        restoreSeconds = 90,
        presetEveryMinutes = 2,
    },
}
ProjectALife.Radio3 = R3

function R3.on(name)
    if (ProjectALife.Features ~= nil and not ProjectALife.Features.on("Radio")) then return false end
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(name) == true
end

function R3.onGrid(frequency)
    local freq = tonumber(frequency)
    return freq ~= nil and freq % R3.numbers.gridStep == 0
end

function R3.candidates()
    if R3.on("radio3_grid") then return R3.numbers.candidates end
    return R3.numbers.legacyCandidates
end

function R3.fieldFrequency()
    return R3.candidates()[1]
end

function R3.firstDue(hours, rand)
    local n = R3.numbers
    return hours + n.firstCallHours + ((tonumber(rand) or 0.5) * 2 - 1) * n.firstCallJitter
end

function R3.pickDay(day, seen)
    if not R3.on("radio3_early") then return day end
    for _ in pairs(seen or {}) do return day end
    return math.max(day, R3.numbers.firstEventDay)
end

function R3.retunable(facts)
    return R3.on("radio3_autocall") and facts.where ~= "world"
end

function R3.mhz(frequency)
    return tostring(math.floor((tonumber(frequency) or R3.fieldFrequency()) / 100 + 0.5) / 10)
end

return R3
