-- TDDUP Mood Arc - Relationship stage helpers
-- v0.2f readable-sandbox-proven-tdddup-namespace
pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_Core")

TDDUP = TDDUP or {}
TDDUP.MoodArc = TDDUP.MoodArc or {}
local M = TDDUP.MoodArc

M.VERSION = "0.3-hf50-evolving-start-presets"
M.STAGES = M.STAGES or {}
M.STAGES.stranger = true
M.STAGES.survivor = true
M.STAGES.acquaintance = true
M.STAGES.friend = true
M.STAGES.close_friend = true
M.STAGES.romantic_interest = true
M.STAGES.lover = true
M.STAGES.spouse = true
M.STAGES.estranged = true

M.STAGE_ORDER = {
    none = 0,
    stranger = 1,
    survivor = 1,
    acquaintance = 2,
    friend = 3,
    close_friend = 4,
    romantic_interest = 5,
    lover = 6,
    spouse = 7,
    estranged = 0
}

M.STAGE_LABELS = {
    none = "No one",
    stranger = "Stranger",
    survivor = "Stranger",
    acquaintance = "Acquaintance",
    friend = "Friend",
    close_friend = "Close friend",
    romantic_interest = "Romantic interest",
    lover = "Lover",
    spouse = "Spouse",
    estranged = "Estranged"
}

M.STAGE_PRESETS = {
    stranger = {
        trust = 20, affection = 5, friendship = 0, romance = 0, attraction = 35, desire = 0,
        comfort = 20, longing = 0, security = 20, resentment = 0, fear = 10, protectiveness = 5, survivalReliance = 10
    },
    acquaintance = {
        trust = 35, affection = 15, friendship = 15, romance = 0, attraction = 40, desire = 0,
        comfort = 35, longing = 0, security = 35, resentment = 0, fear = 5, protectiveness = 15, survivalReliance = 20
    },
    friend = {
        trust = 55, affection = 40, friendship = 55, romance = 0, attraction = 45, desire = 0,
        comfort = 55, longing = 10, security = 55, resentment = 0, fear = 0, protectiveness = 40, survivalReliance = 45
    },
    close_friend = {
        trust = 70, affection = 60, friendship = 78, romance = 10, attraction = 50, desire = 5,
        comfort = 72, longing = 20, security = 70, resentment = 0, fear = 0, protectiveness = 65, survivalReliance = 65
    },
    romantic_interest = {
        trust = 70, affection = 70, friendship = 70, romance = 55, attraction = 65, desire = 35,
        comfort = 68, longing = 35, security = 65, resentment = 0, fear = 0, protectiveness = 60, intimacyComfort = 45, survivalReliance = 60
    },
    lover = {
        trust = 78, affection = 82, friendship = 75, romance = 82, attraction = 75, desire = 60,
        comfort = 78, longing = 45, security = 74, resentment = 0, fear = 0, protectiveness = 75, intimacyComfort = 70, survivalReliance = 70
    },
    spouse = {
        trust = 85, affection = 88, friendship = 78, romance = 88, attraction = 78, desire = 58,
        comfort = 85, longing = 50, security = 82, resentment = 0, fear = 0, gratitude = 25, protectiveness = 86, intimacyComfort = 80, survivalReliance = 78
    }
}

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback, b, c end
        return a, b, c
    end
    print("[TDDUPMoodArcStage] " .. tostring(label) .. " failed: " .. tostring(a))
    return fallback
end

local function norm(stage)
    stage = tostring(stage or ""):lower()
    stage = stage:gsub("%s+", "_"):gsub("-", "_")
    if stage == "" or stage == "no" or stage == "alone" or stage == "none" then return "none" end
    if stage == "stranger" or stage == "unknown" then return "stranger" end
    if stage == "survivor" then return "stranger" end
    if stage == "closefriend" then return "close_friend" end
    if stage == "romantic" or stage == "crush" or stage == "romanticinterest" then return "romantic_interest" end
    if M.STAGES and M.STAGES[stage] then return stage end
    return "none"
end

function M.NormalizeStage(stage)
    return norm(stage)
end

function M.StageRank(stage)
    return tonumber(M.STAGE_ORDER[norm(stage)]) or 0
end

function M.StageLabel(stage)
    return M.STAGE_LABELS[norm(stage)] or tostring(stage or "Unknown")
end

function M.IsStageAtLeast(stage, minimum)
    return M.StageRank(stage) >= M.StageRank(minimum)
end

function M.GetStageFromPairRecord(pairRecord)
    if type(pairRecord) ~= "table" then return "none" end
    return norm(pairRecord.relationshipStage or pairRecord.stage or pairRecord.relationship or "none")
end

function M.GetPairStage(character, partner)
    local pair = M.GetPairRoot and M.GetPairRoot(character, partner) or nil
    if pair and pair.stage then return norm(pair.stage) end
    return "none"
end

local function copyPreset(stage)
    local src = M.STAGE_PRESETS[norm(stage)] or M.STAGE_PRESETS.stranger or {}
    local out = {}
    for k, v in pairs(src) do out[k] = tonumber(v) or v end
    return out
end

function M.ApplyStagePreset(character, partner, stage, reason)
    stage = norm(stage)
    if stage == "none" then return false, "none" end
    local pair = M.GetPairRoot and M.GetPairRoot(character, partner) or nil
    if not pair then return false, "missing_pair" end
    pair.axes = pair.axes or {}
    local preset = copyPreset(stage)
    for axis, value in pairs(preset) do
        pair.axes[axis] = value
    end
    pair.stage = stage
    -- HF50: stage presets seed the starting relationship but do not permanently
    -- lock it. Gameplay can promote/demote non-spouse tiers; spouse legal status
    -- remains stable and uses relationshipCondition for strain.
    pair.stageOverride = false
    pair.stageReason = tostring(reason or "stage_preset")
    pair.flags = pair.flags or {}
    pair.flags.seen = true
    pair.flags.relationshipStartStage = stage
    if stage == "spouse" then pair.flags.spouse = true end
    pair.flags.relationshipStartPresetHours = safe("worldAgeHours", function() return getGameTime():getWorldAgeHours() end, 0) or 0
    pair.flags.stageDropCandidate = nil
    pair.flags.stageDropCandidateSinceHours = nil
    pair.flags.petNamesUnlocked = M.IsStageAtLeast(stage, M.GetPetNameUnlockStage and M.GetPetNameUnlockStage() or "lover")
    pair.lastUpdatedHours = pair.flags.relationshipStartPresetHours
    if M.DetermineRelationshipCondition then
        pcall(function() M.DetermineRelationshipCondition(character, partner, pair) end)
    end
    return true, stage
end

function M.ApplyRelationshipStageBothWays(player, partner, stage, reason)
    local a, ar = M.ApplyStagePreset(player, partner, stage, reason)
    local b, br = M.ApplyStagePreset(partner, player, stage, reason)
    return (a == true and b == true), ar or br
end

print("[TDDUPMoodArcStage] loaded v0.3-hf50 evolving relationship tiers; presets seed state without permanent lock")
return M
