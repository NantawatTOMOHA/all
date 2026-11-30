require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingPolish ~= nil then return ProjectALife.EndingPolish end

local Polish = { settings = { maxRows = 5, helpedMin = 1 } }
ProjectALife.EndingPolish = Polish

Polish.story = {
    leader = {
        lines = {
            "First shelters in a quiet valley. You helped raise them",
            "Then roofs. Then a wall. The camp turned into a town",
            "Years on, the lights still burn behind those walls",
        },
    },
    soldier = {
        lines = {
            "A uniform and a rifle on the desk. You signed",
            "Next patrol, you marched out with them. Surviving was the job now",
            "The dead kept coming. You kept watch",
        },
    },
    low_profile = {
        lines = {
            "You walked off the airstrip alone. Nothing left to stay for",
            "Past the fence the road was quiet. You kept walking",
            "A cabin far from anyone, the radio on. For now that's enough",
        },
    },
    mixed = {
        lines = {
            "The flight was over. Knox stays with you",
            "The airstrip fell behind. Still road ahead",
            "A cabin, a radio, a long night. What comes next is yours",
        },
    },
    execution = {
        lines = {
            "They marched you through the base under guard. Word of your killings got there first",
            "Eight soldiers in the courtyard. They walked you to the wall",
            "One volley. By morning the courtyard was empty again",
        },
    },
    detention = {
        lines = {
            "At the base they locked you up while they checked who you were",
            "Reports trickled in. Nobody said how long the checks would take",
            "The cell door stayed shut. You're still waiting on their call",
        },
    },
}

function Polish.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("ending_polish") == true
end

function Polish.count(value)
    local number = tonumber(value)
    if number == nil or number ~= number or number < 0 or number >= 1000000000000000 then return nil end
    return math.floor(number)
end

function Polish.rows(stats)
    if not Polish.on() then return nil end
    stats = type(stats) == "table" and stats or {}
    local rows, limit = {}, Polish.settings.maxRows
    local function add(key, value)
        if value == nil or #rows >= limit then return end
        local text = tostring(value)
        if text ~= "" then rows[#rows + 1] = { key = key, value = text } end
    end
    add("days", Polish.count(stats.days))
    add("zombies", Polish.count(stats.zombies))
    add("humans", Polish.count(stats.humans))
    if type(stats.reputation) == "string" then add("known", stats.reputation) end
    local facts = type(stats.ending) == "table" and type(stats.ending.vars) == "table" and stats.ending.vars or {}
    local helped = Polish.count(facts.helpRecipients)
    if helped ~= nil and helped >= Polish.settings.helpedMin then add("helped", helped) end
    return rows
end

function Polish.storyLines(variant)
    if not Polish.on() then return nil end
    local entry = Polish.story[variant]
    return entry ~= nil and entry.lines or nil
end

function Polish.statsOnScene(index, count)
    if not Polish.on() then return true end
    return index == count
end

function Polish.recap(lines)
    if not Polish.on() then return lines end
    return {}
end

return Polish
