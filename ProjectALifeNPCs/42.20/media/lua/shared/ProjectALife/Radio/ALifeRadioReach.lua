require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

if ProjectALife.RadioReach ~= nil then return ProjectALife.RadioReach end

local Reach = {
    numbers = {
        placedRadius = 4,
        placedLevels = 1,
        tolerance = 0,
        minVolume = 0,
        hintCooldownHours = 24,
    },
    rank = { no_radio = 0, far = 1, not_set = 1, not_ham = 1, television = 1, out_of_range = 2, no_power = 3, off = 4,
        muted_volume = 5, wrong_channel = 6 },
    hintable = { off = true, muted_volume = true, wrong_channel = true },
}
ProjectALife.RadioReach = Reach

function Reach.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(name) == true
end

function Reach.refuse(facts, frequency)
    local n = Reach.numbers
    if Reach.on("radio2_hamonly") and facts.kind ~= "ham" then return "not_ham" end
    if not Reach.on("radio2_tuned") then return nil end
    if facts.kind ~= "walkie" and facts.kind ~= "ham" then return "not_set" end
    if facts.where == "world" then
        if (tonumber(facts.dist) or 0) > n.placedRadius or math.abs(tonumber(facts.dz) or 0) > n.placedLevels then return "far" end
    end
    local channel = tonumber(facts.channel)
    local retune = false
    if channel == nil or math.abs(channel - frequency) > n.tolerance then
        local radio3 = ProjectALife.Radio3
        if channel == nil or radio3 == nil or not radio3.retunable(facts) then return "wrong_channel" end
        retune = true
    end
    local volume = tonumber(facts.volume)
    if volume ~= nil and volume <= n.minVolume then return "muted_volume" end
    return nil, retune
end

function Reach.better(why, current)
    return (Reach.rank[why] or 0) >= (Reach.rank[current] or 0)
end

function Reach.hintDue(row, hours)
    return hours - (tonumber(row.hintAt) or -1000) >= Reach.numbers.hintCooldownHours
end

return Reach
