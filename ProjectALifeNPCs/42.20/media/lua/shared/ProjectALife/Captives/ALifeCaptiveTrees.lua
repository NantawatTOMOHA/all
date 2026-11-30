require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Captives/ALifeCaptivesData"
require "ProjectALife/Captives/ALifeCaptiveTreesData"
require "ProjectALife/Talk/ALifeDialogueTrees"

ProjectALife = ProjectALife or {}

if ProjectALife.CaptiveTrees ~= nil then return ProjectALife.CaptiveTrees end

local CT = {
    option = "dialogue_hostage_hook",
    order = { "civ", "work", "rescue", "law", "mil", "out", "raid" },
    days = 5,
    metrics = { trees = 0, rows = 0, merged = 0 },
    asks = {
        "Ask who they are and how they're holding up",
        "Ask what they were doing out here",
        "Ask who they run with",
        "Ask where their people sleep",
        "Ask what it would take to win them over",
    },
    impacts = {
        "Their first answer, short and wary",
        "What they were doing out here",
        "Who they run with and who gives orders",
        "Where the group sleeps and how it keeps watch",
        "What they would trade for a way out",
    },
    merges = {
        ["CAP_FORCE.hit"] = "strength_ok",
        ["CAP_FORCE.miss"] = "strength_fail",
        ["CAP_INTEL.hit"] = "talk_ok",
        ["CAP_INTEL.miss"] = "talk_fail",
        ["CAP_INTEL.cold"] = "silent",
    },
}
ProjectALife.CaptiveTrees = CT

function CT.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(CT.option) == true
end

function CT.copyJoin(first, second)
    local out = {}
    if type(first) == "table" then
        for _, text in ipairs(first) do out[#out + 1] = text end
    end
    if type(second) == "table" then
        for _, text in ipairs(second) do out[#out + 1] = text end
    end
    return out
end

function CT.register()
    local trees = ProjectALife.DialogueTrees
    local data = ProjectALife.CaptiveTreesData
    for _, group in ipairs(CT.order) do
        local tree = data[group]
        local days = {}
        for day = 1, CT.days do
            days[day] = { { id = "cap_" .. group .. "_" .. day, ask = tree.days[day].ask, lines = tree.days[day].lines } }
        end
        if trees.register({ id = "cap_" .. group, kind = "captive", groups = { group }, days = days }) then CT.metrics.trees = CT.metrics.trees + 1 end
        if trees.register({ id = "int_" .. group, kind = "interrogation", groups = { group }, outcomes = tree.outcomes }) then
            CT.metrics.trees = CT.metrics.trees + 1
        end
    end
end

function CT.install()
    if CT.installed == true or not CT.on() then return CT end
    CT.installed = true
    local D = ProjectALife.CaptivesData
    local data = ProjectALife.CaptiveTreesData
    CT.register()
    for day = 1, CT.days do
        local set = {}
        for _, group in ipairs(CT.order) do set[group] = data[group].days[day].lines end
        set.any = data.civ.days[day].lines
        D.lines["CAP_Q" .. day] = set
        D.rows[#D.rows + 1] = { id = "CAP_Q" .. day, tab = "Personal", priority = 5 + day, text = CT.asks[day], impact = CT.impacts[day], min = day - 1 }
        CT.metrics.rows = CT.metrics.rows + 1
    end
    local silent = {}
    for _, group in ipairs(CT.order) do silent[group] = data[group].outcomes.silent end
    silent.any = data.civ.outcomes.silent
    D.lines["CAP_Q.silent"] = silent
    for key, outcome in pairs(CT.merges) do
        local set = D.lines[key]
        if type(set) == "table" then
            local merged = {}
            for _, group in ipairs(CT.order) do merged[group] = CT.copyJoin(set[group], data[group].outcomes[outcome]) end
            merged.any = CT.copyJoin(set.any, data.civ.outcomes[outcome])
            D.lines[key] = merged
            CT.metrics.merged = CT.metrics.merged + 1
        end
    end
    return CT
end

CT.install()

return CT
