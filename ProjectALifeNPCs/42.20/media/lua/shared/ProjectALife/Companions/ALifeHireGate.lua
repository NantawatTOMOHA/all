require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Records/ALifeRepLevels"

ProjectALife = ProjectALife or {}

local Gate = {
    data = { minLevel = 1, profiles = {} },
    row = "earlyfix_hirerep",
    noRepRow = "companionfollow_norep",
    metrics = { asked = 0, refused = 0 },
}
ProjectALife.HireGate = Gate

function Gate.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(Gate.row) == true
end

function Gate.noRep()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(Gate.noRepRow) == true
end

function Gate.need(profileId)
    if Gate.noRep() then return 0 end
    local own = Gate.data.profiles[tostring(profileId)]
    if tonumber(own) ~= nil then return tonumber(own) end
    return tonumber(Gate.data.minLevel) or 0
end

function Gate.level(player)
    local checks = ProjectALife.TalkChecks
    if checks == nil or type(checks.repLevel) ~= "function" then return 0 end
    local ok, level = pcall(checks.repLevel, player, nil)
    if ok and tonumber(level) ~= nil then return tonumber(level) end
    return 0
end

function Gate.check(player, profileId)
    local need = Gate.need(profileId)
    if not Gate.on() or Gate.noRep() then return true, 0, need end
    Gate.metrics.asked = Gate.metrics.asked + 1
    local level = Gate.level(player)
    if level >= need then return true, level, need end
    Gate.metrics.refused = Gate.metrics.refused + 1
    return false, level, need
end

function Gate.tag(need)
    return "REP " .. tostring(need)
end

return Gate
