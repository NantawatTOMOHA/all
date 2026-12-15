-- WolfBondChildhood Education
-- v1.0a profile-only salvage build from d18p5h baseline.
-- Records learning history and aptitude. Does not grant vanilla XP.

require "WolfBondChildhood/WBC_Needs"
require "WolfBondChildhood/WBC_Skills"

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.Education = WolfBondChildhood.Education or {}
WolfBondChildhood.Education.VERSION = "v1.0a-profile-only-education"

local WBC = WolfBondChildhood
local Education = WBC.Education

local function clamp(v, lo, hi)
    v = tonumber(v) or 0
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

Education.Activities = Education.Activities or {
    picture_book = { minAge = 3, maxAge = 8, skill = "reading", education = 4, comfort = 3 },
    letters = { minAge = 4, maxAge = 8, skill = "reading", education = 5, comfort = 1 },
    beginner_reading = { minAge = 6, maxAge = 12, skill = "reading", education = 6, comfort = 1 },
    drawing = { minAge = 3, maxAge = 12, skill = "emotionalResilience", education = 3, comfort = 4 },
    simple_chores = { minAge = 6, maxAge = 17, skill = "chores", education = 3, comfort = -1 },
    safehouse_sorting = { minAge = 9, maxAge = 17, skill = "safehouseAwareness", education = 4, comfort = -1 },
    garden_help = { minAge = 9, maxAge = 17, skill = "gardening", education = 5, comfort = 1 },
    cold_food_prep = { minAge = 9, maxAge = 17, skill = "cookingPrep", education = 4, comfort = 0 },
    supervised_bandage = { minAge = 9, maxAge = 17, skill = "firstAidAwareness", education = 5, comfort = -1 },
    tailoring_basics = { minAge = 9, maxAge = 17, skill = "tailoringBasics", education = 4, comfort = 0 },
    repair_observation = { minAge = 13, maxAge = 17, skill = "maintenanceAwareness", education = 4, comfort = 0 },
    parent_near_forage = { minAge = 9, maxAge = 17, skill = "foragingJudgment", education = 4, comfort = 0 },
    stress_routine = { minAge = 6, maxAge = 17, skill = "stressDiscipline", education = 3, comfort = 4 },
}

function Education.Ensure(record)
    if not record then return nil end
    if WBC.Needs and WBC.Needs.Ensure then WBC.Needs.Ensure(record) end
    if WBC.Skills and WBC.Skills.Ensure then WBC.Skills.Ensure(record) end

    record.education = record.education or {}
    record.education.version = "v1.0a"
    record.education.progress = clamp(record.education.progress or (record.needs and record.needs.education) or 0, 0, 100)
    record.education.sessions = tonumber(record.education.sessions) or 0
    record.education.lastActivity = record.education.lastActivity or "none"
    record.education.activityTotals = record.education.activityTotals or {}
    return record.education
end

function Education.CanDo(record, activityId)
    local age = 0
    if WBC.AgeStages and WBC.AgeStages.GetAgeFromRecord then age = WBC.AgeStages.GetAgeFromRecord(record) end
    local activity = Education.Activities[tostring(activityId or "")]
    if not activity then return false, "unknown_activity" end
    if age < activity.minAge then return false, "too_young" end
    if age > activity.maxAge then return false, "too_old" end
    return true, "ok"
end

function Education.RecordActivity(record, activityId, amount, source)
    local edu = Education.Ensure(record)
    if not edu then return nil, "missing_record" end

    activityId = tostring(activityId or "")
    local ok, reason = Education.CanDo(record, activityId)
    if not ok then return edu, reason end

    local activity = Education.Activities[activityId]
    amount = tonumber(amount) or 1
    local gain = amount * (activity.education or 1)

    edu.progress = clamp(edu.progress + gain, 0, 100)
    edu.sessions = edu.sessions + 1
    edu.lastActivity = activityId
    edu.lastSource = tostring(source or "profile")
    edu.activityTotals[activityId] = (tonumber(edu.activityTotals[activityId]) or 0) + amount

    if record.needs and WBC.Needs and WBC.Needs.ApplyDelta then
        WBC.Needs.ApplyDelta(record, {
            education = gain,
            comfort = activity.comfort or 0,
            boredom = -gain * 0.5,
        }, "education_" .. activityId)
    end

    if WBC.Skills and WBC.Skills.RecordPractice then
        WBC.Skills.RecordPractice(record, activity.skill, gain, "education_" .. activityId)
    end

    return edu, "ok"
end

function Education.GetAvailableActivities(record)
    local out = {}
    for id, _ in pairs(Education.Activities) do
        local ok = Education.CanDo(record, id)
        if ok then out[#out + 1] = id end
    end
    table.sort(out)
    return out
end

function Education.Summarize(record)
    local edu = Education.Ensure(record)
    if not edu then return "education=missing" end
    return "education[progress=" .. tostring(math.floor(edu.progress + 0.5))
        .. " sessions=" .. tostring(edu.sessions)
        .. " last=" .. tostring(edu.lastActivity or "none") .. "]"
end

return Education
