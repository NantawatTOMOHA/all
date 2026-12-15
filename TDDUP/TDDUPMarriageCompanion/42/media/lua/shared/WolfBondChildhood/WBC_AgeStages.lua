-- WolfBondChildhood Age Stages
-- v1.0a profile-only salvage build from d18p5h baseline.
-- Data-only: no actors, no pathing, no animations, no combat.

require "WolfBondChildhood/WBC_Core"

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.AgeStages = WolfBondChildhood.AgeStages or {}
WolfBondChildhood.AgeStages.VERSION = "v1.0a-profile-only-age-stages"

local WBC = WolfBondChildhood

local function clampAge(age)
    age = tonumber(age) or 0
    if age < 0 then return 0 end
    if age > 120 then return 120 end
    return math.floor(age)
end

local function copyList(src)
    local out = {}
    if type(src) ~= "table" then return out end
    for i, v in ipairs(src) do out[i] = v end
    return out
end

local function copyStage(src)
    local out = {}
    if type(src) ~= "table" then return out end
    for k, v in pairs(src) do
        if type(v) == "table" then
            out[k] = copyList(v)
        else
            out[k] = v
        end
    end
    return out
end

WBC.AgeStages.Definitions = WBC.AgeStages.Definitions or {
    {
        id = "baby",
        label = "BabyCare item stage",
        minAge = 0,
        maxAge = 2,
        presetAge = nil,
        education = "Care only",
        toyFocus = "soft comfort only",
        allowed = { "feeding", "hygiene", "warmth", "naming", "held comfort" },
        blocked = { "actor orders", "tools", "chores", "combat", "adult systems" },
        skillHints = { "bonding", "comfort memory", "sickness resistance" },
    },
    {
        id = "toddler",
        label = "Toddler",
        minAge = 3,
        maxAge = 5,
        presetAge = 3,
        education = "picture books, letters with parent help",
        toyFocus = "plush, blocks, picture book, doll",
        allowed = { "play", "nap", "simple chatter", "toy comfort", "parent-guided books" },
        blocked = { "weapons", "tools", "cooking", "medical", "corpses", "outside alone", "adult systems" },
        skillHints = { "toy comfort", "speech", "hygiene compliance" },
    },
    {
        id = "young_child",
        label = "Young Child",
        minAge = 6,
        maxAge = 8,
        presetAge = 6,
        education = "beginner books with parent help",
        toyFocus = "plush, blocks, ball, drawing, toy tools",
        allowed = { "toys", "light tidy", "water plants", "feed animals", "children books" },
        blocked = { "sharp tools", "stove", "guns", "driving", "corpse handling", "advanced medical", "far travel alone", "adult systems" },
        skillHints = { "reading", "simple chores", "safehouse awareness", "emotional resilience" },
    },
    {
        id = "older_child",
        label = "Older Child",
        minAge = 9,
        maxAge = 12,
        presetAge = 9,
        education = "beginner books alone, normal books slowly",
        toyFocus = "ball, drawing, toy tools, toy medical kit",
        allowed = { "sorting supplies", "safe crops", "parent-near forage", "cold food prep", "supervised bandaging" },
        blocked = { "firearms", "driving", "dangerous tools", "generators", "advanced medicine", "combat role", "adult systems" },
        skillHints = { "cooking prep", "garden familiarity", "tailoring basics", "first aid familiarity", "scavenging judgment" },
    },
    {
        id = "young_teen",
        label = "Young Teen",
        minAge = 13,
        maxAge = 15,
        presetAge = 13,
        education = "normal skill books with slower progress",
        toyFocus = "hobbies, journaling, practice kits",
        allowed = { "light cooking", "gardening", "repair observation", "basic medical support", "stress discipline" },
        blocked = { "firearms role", "front-line combat", "driving", "adult systems" },
        skillHints = { "light cooking", "gardening", "repair observation", "basic medical support", "stress discipline" },
    },
    {
        id = "older_teen",
        label = "Older Teen",
        minAge = 16,
        maxAge = 17,
        presetAge = 16,
        education = "apprentice helper learning",
        toyFocus = "none required",
        allowed = { "apprentice helper", "safehouse support", "advanced chores", "supervised field support" },
        blocked = { "adult systems", "romance", "pregnancy", "attraction", "adult dialogue", "front-line combat role" },
        skillHints = { "cooking", "farming", "first aid", "tailoring", "maintenance", "foraging" },
    },
    {
        id = "adult_ready",
        label = "Adult handoff ready",
        minAge = 18,
        maxAge = 120,
        presetAge = 18,
        education = "adult seed summary pending",
        toyFocus = "none",
        allowed = { "adult handoff summary generation only" },
        blocked = { "automatic adult system entry", "automatic actor conversion", "adult systems until handoff is explicitly implemented" },
        skillHints = { "adult skill seed generated from childhood history" },
    },
}

function WBC.AgeStages.GetAgeFromRecord(record)
    if type(record) == "table" then
        local age = tonumber(record.ageYears or record.debugAgeYears)
        if not age and WBC.CalculateAge then
            local ok, result = pcall(function() return WBC.CalculateAge(record) end)
            if ok then age = tonumber(result) end
        end
        return clampAge(age or 0)
    end
    return clampAge(record)
end

function WBC.AgeStages.Resolve(ageOrRecord)
    local age = WBC.AgeStages.GetAgeFromRecord(ageOrRecord)
    local selected = nil
    for _, stage in ipairs(WBC.AgeStages.Definitions) do
        if age >= stage.minAge and age <= stage.maxAge then
            selected = stage
            break
        end
    end
    selected = selected or WBC.AgeStages.Definitions[#WBC.AgeStages.Definitions]
    local out = copyStage(selected)
    out.age = age
    out.presetKey = nil
    out.growthPreset = nil

    local presetAge = tonumber(out.presetAge or age)
    if presetAge and presetAge >= 3 and WBC.GetGrowthPreset then
        local ok, preset = pcall(function() return WBC.GetGrowthPreset(presetAge) end)
        if ok and preset then
            out.growthPreset = preset
            out.presetKey = preset.id
        end
    end

    return out
end

function WBC.ResolveAgeStage(ageOrRecord)
    return WBC.AgeStages.Resolve(ageOrRecord)
end

function WBC.AgeStages.ApplyToRecord(record)
    if not record then return nil end
    if WBC.UpdateRecordAging then pcall(function() WBC.UpdateRecordAging(record) end) end

    local stage = WBC.AgeStages.Resolve(record)
    record.stage = stage.id
    record.ageStageLabel = stage.label
    record.ageStageEducation = stage.education
    record.ageStageAllowed = copyList(stage.allowed)
    record.ageStageBlocked = copyList(stage.blocked)
    record.ageStageSkillHints = copyList(stage.skillHints)
    record.currentGrowthPresetId = stage.presetKey or record.currentGrowthPresetId

    -- Hard profile-only safety tags. These deliberately stay true until a future,
    -- explicitly tested adult handoff replaces this profile.
    record.role = "child"
    record.familyRole = "child"
    record.descendant = true
    record.noAdult = true
    record.noAdultContent = true
    record.censor = true
    record.childSafetyCensor = true
    record.actorLayer = record.actorLayer or "profile_only"
    record.childActorCreated = false
    if record.pendingControllableCharacter == nil then
        record.pendingControllableCharacter = true
    end

    return stage
end

function WBC.GetChildAgeStage(record)
    return WBC.AgeStages.ApplyToRecord(record)
end

return WBC.AgeStages
