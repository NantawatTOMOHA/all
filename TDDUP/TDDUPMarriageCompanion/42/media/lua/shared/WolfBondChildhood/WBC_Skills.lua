-- WolfBondChildhood Skills
-- v1.0a profile-only salvage build from d18p5h baseline.
-- Logical childhood aptitude only. Does not grant vanilla XP.

require "WolfBondChildhood/WBC_AgeStages"

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.Skills = WolfBondChildhood.Skills or {}
WolfBondChildhood.Skills.VERSION = "v1.0a-profile-only-skills"

local WBC = WolfBondChildhood
local Skills = WBC.Skills

local function clamp(v, lo, hi)
    v = tonumber(v) or 0
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

Skills.Defaults = Skills.Defaults or {
    bonding = 0,
    comfortMemory = 0,
    hygieneCompliance = 0,
    reading = 0,
    chores = 0,
    safehouseAwareness = 0,
    emotionalResilience = 0,
    cookingPrep = 0,
    gardening = 0,
    tailoringBasics = 0,
    firstAidAwareness = 0,
    scavengingJudgment = 0,
    maintenanceAwareness = 0,
    foragingJudgment = 0,
    stressDiscipline = 0,
}

Skills.MaxByStage = Skills.MaxByStage or {
    baby = 10,
    toddler = 20,
    young_child = 35,
    older_child = 55,
    young_teen = 75,
    older_teen = 90,
    adult_ready = 100,
}

function Skills.Ensure(record)
    if not record then return nil end
    if WBC.AgeStages and WBC.AgeStages.ApplyToRecord then WBC.AgeStages.ApplyToRecord(record) end

    record.skills = record.skills or {}
    record.skills.version = "v1.0a"
    for k, v in pairs(Skills.Defaults) do
        if record.skills[k] == nil then record.skills[k] = v end
        record.skills[k] = clamp(record.skills[k], 0, 100)
    end

    record.traits = record.traits or {}
    return record.skills
end

function Skills.GetStageCap(record)
    local stage = WBC.AgeStages and WBC.AgeStages.Resolve and WBC.AgeStages.Resolve(record) or { id = "older_child" }
    return Skills.MaxByStage[stage.id] or 50
end

function Skills.RecordPractice(record, skillName, amount, reason)
    local skills = Skills.Ensure(record)
    if not skills then return nil, "missing_record" end

    skillName = tostring(skillName or "")
    if Skills.Defaults[skillName] == nil then
        return skills, "unknown_skill"
    end

    local cap = Skills.GetStageCap(record)
    amount = tonumber(amount) or 1
    skills[skillName] = clamp((skills[skillName] or 0) + amount, 0, cap)
    skills.lastSkill = skillName
    skills.lastReason = tostring(reason or "practice")

    if record.development then
        record.development.aptitudes = record.development.aptitudes or {}
        record.development.aptitudes[skillName] = skills[skillName]
    end

    Skills.UpdateEarnedTraits(record)
    return skills, "ok"
end

function Skills.UpdateEarnedTraits(record)
    local skills = Skills.Ensure(record)
    if not skills then return nil end
    record.traits = record.traits or {}

    local earned = {
        careful_helper = (skills.chores >= 35 and skills.safehouseAwareness >= 25),
        gentle_hands = (skills.firstAidAwareness >= 30 or skills.hygieneCompliance >= 40),
        bookish = (skills.reading >= 45),
        steady_nerves = (skills.emotionalResilience >= 35 and skills.stressDiscipline >= 25),
        garden_helper = (skills.gardening >= 35),
        practical_eye = (skills.maintenanceAwareness >= 35 or skills.scavengingJudgment >= 35),
    }

    for trait, hasIt in pairs(earned) do
        if hasIt then record.traits[trait] = true end
    end
    return record.traits
end

function Skills.BuildAdultSeed(record)
    local skills = Skills.Ensure(record)
    if not skills then return nil end

    local seed = {
        version = "v1.0a-profile-only",
        childId = record.childId,
        name = record.name,
        source = "WolfBondChildhood childhood history",
        vanillaXpGranted = false,
        combatGranted = false,
        skills = {},
        traits = {},
    }

    local map = {
        cooking = "cookingPrep",
        farming = "gardening",
        firstAid = "firstAidAwareness",
        tailoring = "tailoringBasics",
        maintenance = "maintenanceAwareness",
        foraging = "foragingJudgment",
        reading = "reading",
    }

    for adultName, childName in pairs(map) do
        local value = tonumber(skills[childName]) or 0
        seed.skills[adultName] = math.floor(value / 25)
        if seed.skills[adultName] > 3 then seed.skills[adultName] = 3 end
    end

    for trait, hasIt in pairs(record.traits or {}) do
        if hasIt == true then seed.traits[#seed.traits + 1] = trait end
    end

    return seed
end

function Skills.GetTopSkills(record, limit)
    local skills = Skills.Ensure(record)
    local out = {}
    if not skills then return out end
    for k, _ in pairs(Skills.Defaults) do
        out[#out + 1] = { key = k, value = tonumber(skills[k]) or 0 }
    end
    table.sort(out, function(a, b) return a.value > b.value end)

    local trimmed = {}
    limit = tonumber(limit) or 3
    for i = 1, math.min(limit, #out) do trimmed[#trimmed + 1] = out[i] end
    return trimmed
end

function Skills.Summarize(record)
    Skills.UpdateEarnedTraits(record)
    local top = Skills.GetTopSkills(record, 3)
    local parts = {}
    for _, entry in ipairs(top) do
        parts[#parts + 1] = tostring(entry.key) .. "=" .. tostring(math.floor(entry.value + 0.5))
    end
    return "skills[" .. table.concat(parts, " ") .. "]"
end

return Skills
