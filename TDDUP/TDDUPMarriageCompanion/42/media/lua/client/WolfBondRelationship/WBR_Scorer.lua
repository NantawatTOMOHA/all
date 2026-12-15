pcall(require, "WolfBondRelationship/WBR_Config")
pcall(require, "WolfBondRelationship/WBR_State")
local Scanner = require "WolfBondRelationship/WBR_ContextScanner"

local WBR = WolfBondRelationship
WBR.Scorer = WBR.Scorer or {}
local Scorer = WBR.Scorer

local function safe(fn, fallback)
    local ok, result = pcall(fn)
    if ok and result ~= nil then return result end
    return fallback
end

local function clamp(v,a,b)
    return WBR.Clamp(tonumber(v) or 0, a or 0, b or 100)
end

function Scorer.ScorePhysical(character)
    local ctx = Scanner.Scan(character)
    local health = tonumber(ctx.health) or 100
    local fatiguePenalty = (tonumber(ctx.fatigue) or 0) * 35
    return clamp(health - fatiguePenalty, 0, 100)
end

function Scorer.ScoreHealth(character)
    return clamp((Scanner.Scan(character).health or 100), 0, 100)
end

function Scorer.ScoreHygiene(character)
    return clamp(Scanner.Scan(character).hygieneScore or 70, 0, 100)
end

function Scorer.ScoreBodyHygiene(character) return Scanner.BodyHygieneScore(character) end
function Scorer.ScoreHandHygiene(character) return Scanner.HandHygieneScore(character) end
function Scorer.ScoreOralHygiene(character) return Scanner.OralHygieneScore(character) end

function Scorer.ScoreMood(character)
    local ctx = Scanner.Scan(character)
    local penalty = ((tonumber(ctx.stress) or 0) * 30) + ((tonumber(ctx.panic) or 0) * 0.25) + ((tonumber(ctx.unhappiness) or 0) * 0.25) + ((tonumber(ctx.boredom) or 0) * 0.10)
    return clamp(100 - penalty, 0, 100)
end

function Scorer.ScoreLongingValue(longing)
    longing = tonumber(longing) or 0
    if longing < 15 then return 45 + longing end
    if longing <= 65 then return 70 end
    return clamp(100 - (longing - 65), 0, 100)
end

local function relationshipCondition(pair, character, partner)
    if pair and pair.relationshipCondition then return tostring(pair.relationshipCondition) end
    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.DetermineRelationshipCondition and pair then
        local ok, value = pcall(TDDUP.MoodArc.DetermineRelationshipCondition, character, partner, pair)
        if ok and value then return tostring(value) end
    end
    return "connected"
end

local function conditionModifier(condition)
    condition = tostring(condition or "connected")
    if condition == "secure" then return 5 end
    if condition == "strained" then return -10 end
    if condition == "distressed" then return -25 end
    if condition == "estranged" then return -45 end
    return 0
end

function Scorer.ScoreCharacter(character, partner)
    local pair = WBR.State and WBR.State.GetPair and WBR.State.GetPair(character, partner) or nil
    local affinity = pair and tonumber(pair.affinity) or WBR.Config.StartingAffinity
    local longing = pair and tonumber(pair.longing) or 0
    local weights = WBR.Config.DesireWeights or {}

    local physical = Scorer.ScorePhysical(character)
    local health = Scorer.ScoreHealth(character)
    local mood = Scorer.ScoreMood(character)
    local hygiene = Scorer.ScoreHygiene(character)
    local body = Scorer.ScoreBodyHygiene(character)
    local hand = Scorer.ScoreHandHygiene(character)
    local oral = Scorer.ScoreOralHygiene(character)
    local longingScore = Scorer.ScoreLongingValue(longing)
    local trust = pair and pair.axes and tonumber(pair.axes.trust) or 50
    local resentment = pair and pair.axes and tonumber(pair.axes.resentment) or 0
    local condition = relationshipCondition(pair, character, partner)
    local relationshipModifier = conditionModifier(condition) - math.max(0, resentment - 25) * 0.12

    local desire =
        physical * (weights.Physical or 0.10) +
        health * (weights.Health or 0.15) +
        mood * (weights.Mood or 0.15) +
        body * (weights.BodyHygiene or 0.10) +
        hand * (weights.HandHygiene or 0.05) +
        oral * (weights.OralHygiene or 0.05) +
        affinity * (weights.Affection or 0.20) +
        longingScore * (weights.Longing or 0.10) +
        trust * (weights.Trust or 0.10) +
        relationshipModifier

    local score = {
        physical = clamp(physical,0,100),
        health = clamp(health,0,100),
        mood = clamp(mood,0,100),
        hygiene = clamp(hygiene,0,100),
        bodyHygiene = clamp(body,0,100),
        handHygiene = clamp(hand,0,100),
        oralHygiene = clamp(oral,0,100),
        affinity = clamp(affinity,0,100),
        longing = clamp(longing,0,100),
        desire = clamp(desire,0,100),
        resentment = clamp(resentment,0,100),
        relationshipCondition = condition,
        relationshipModifier = relationshipModifier,
        total = clamp(desire,0,100),
        longingScore = clamp(longingScore,0,100),
        context = Scanner.Scan(character),
        source = "TDDUPMoodArcShim_hf56_gate_contract"
    }

    if WBR.State and WBR.State.StoreScore then WBR.State.StoreScore(character, score) end
    return score
end

function Scorer.ContextSafety(initiator, target)
    local a = Scanner.Scan(initiator)
    local b = Scanner.Scan(target)
    local score = 100
    if a.health < 35 or b.health < 35 then score = score - 35 end
    if a.panic > 60 or b.panic > 60 then score = score - 25 end
    if a.stress > 0.75 or b.stress > 0.75 then score = score - 15 end
    if Scanner.HasHardPersonalSoilage(a) or Scanner.HasHardPersonalSoilage(b) then score = score - 20 end
    return clamp(score,0,100)
end

function Scorer.ConsentChance(initiator, target, context)
    local t = Scorer.ScoreCharacter(target, initiator)
    local i = Scorer.ScoreCharacter(initiator, target)
    local pair = WBR.State and WBR.State.GetPair and WBR.State.GetPair(target, initiator) or nil
    local weights = WBR.Config.ConsentWeights or {}
    local contextSafety = context and tonumber(context.safety) or Scorer.ContextSafety(initiator, target)
    local affinity = pair and tonumber(pair.affinity) or 50
    local trust = pair and pair.axes and tonumber(pair.axes.trust) or 50
    local condition = relationshipCondition(pair, target, initiator)
    local relationshipModifier = conditionModifier(condition)

    local chance =
        (t.desire or t.total or 0) * (weights.TargetDesire or 0.25) +
        trust * (weights.InitiatorTrust or 0.20) +
        affinity * (weights.TargetAffinity or 0.20) +
        (t.mood or 0) * (weights.TargetMood or 0.15) +
        contextSafety * (weights.ContextSafety or 0.20) +
        relationshipModifier

    chance = clamp(chance,0,100)
    return {
        chance = chance,
        target = t,
        initiator = i,
        safety = contextSafety,
        affinity = affinity,
        trust = trust,
        condition = condition,
        reason = "relationship_desire_hygiene_context",
    }
end

function Scorer.WouldConsent(initiator, target, context)
    local result = Scorer.ConsentChance(initiator, target, context)
    local chance = type(result) == "table" and tonumber(result.chance) or tonumber(result) or 0
    return chance >= 55, chance, result
end

function Scorer.MaleConceptionPotential(character)
    local score = Scorer.ScoreCharacter(character, nil)
    return clamp(((score.health or 50) + (score.physical or 50)) / 2, 0, 100)
end

return Scorer
