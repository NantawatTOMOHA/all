ProjectALife = ProjectALife or {}

local Skill = {
    settings = {
        speedLow = 0.65,
        cornerLow = 0.65,
        accuracyBase = 0.25,
        accuracySpan = 0.6,
        accuracySpeedKmh = 150,
        accuracyFloor = 0.08,
        accuracyCeiling = 0.9,
    },
}
ProjectALife.DriverSkill = Skill

function Skill.hash(text)
    local hash = 17
    local key = tostring(text)
    for index = 1, #key do
        hash = (hash * 131 + string.byte(key, index) + 1) % 1000003
        hash = (hash * hash + 7) % 1000003
    end
    return hash / 1000003
end

function Skill.of(uid)
    if uid == nil then return 0.5 end
    return Skill.hash(tostring(uid) .. "|driver")
end

function Skill.clamp(value, low, high)
    if value ~= value then return low end
    if value < low then return low end
    if value > high then return high end
    return value
end

function Skill.speedMultiplier(skill)
    skill = Skill.clamp(tonumber(skill) or 0.5, 0, 1)
    local low = ProjectALife.Cars5 and ProjectALife.Cars5.skillLow(Skill.settings.speedLow) or Skill.settings.speedLow
    return low + (1 - low) * skill
end

function Skill.cornerMultiplier(skill)
    skill = Skill.clamp(tonumber(skill) or 0.5, 0, 1)
    local low = ProjectALife.Cars5 and ProjectALife.Cars5.skillLow(Skill.settings.cornerLow) or Skill.settings.cornerLow
    return low + (1 - low) * skill
end

function Skill.apply(values, skill)
    if type(values) ~= "table" then return values end
    local speed, corner = Skill.speedMultiplier(skill), Skill.cornerMultiplier(skill)
    if tonumber(values.speedKmh) ~= nil then values.speedKmh = values.speedKmh * speed end
    if tonumber(values.cornering) ~= nil then values.cornering = values.cornering * corner end
    return values
end

function Skill.accuracy(skill, speedKmh)
    local s = Skill.settings
    skill = Skill.clamp(tonumber(skill) or 0.5, 0, 1)
    local speed = Skill.clamp(tonumber(speedKmh) or 0, 0, 400)
    return Skill.clamp(s.accuracyBase + s.accuracySpan * skill - speed / s.accuracySpeedKmh, s.accuracyFloor, s.accuracyCeiling)
end

function Skill.hits(skill, speedKmh, seedText)
    return Skill.hash(tostring(seedText)) < Skill.accuracy(skill, speedKmh)
end

return Skill
