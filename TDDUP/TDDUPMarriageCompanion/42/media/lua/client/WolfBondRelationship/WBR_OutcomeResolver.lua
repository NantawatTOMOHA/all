require "WolfBondRelationship/WBR_Config"
require "WolfBondRelationship/WBR_State"
require "WolfBondRelationship/WBR_AnimationTaxonomy"
require "WolfBondRelationship/WBR_HealthRiskConfig"

local WBR = WolfBondRelationship
local State = WBR.State
local Taxonomy = require "WolfBondRelationship/WBR_AnimationTaxonomy"
local Risk = require "WolfBondRelationship/WBR_HealthRiskConfig"
local Scanner = require "WolfBondRelationship/WBR_ContextScanner"
local Knox = require "WolfBondRelationship/WBR_KnoxDiseaseBridge"
local BeingFemale = require "WolfBondRelationship/WBR_BeingFemaleBridge"

WBR.OutcomeResolver = WBR.OutcomeResolver or {}
local Resolver = WBR.OutcomeResolver

local function safe(fn, default)
    local ok, result = pcall(fn)
    if ok and result ~= nil then return result end
    return default
end

local function collectActors(action)
    local actors, seen = {}, {}
    if not action then return actors end
    if action.character then
        table.insert(actors, action.character)
        seen[tostring(action.character)] = true
    end
    if action.otherActions then
        for _, other in ipairs(action.otherActions) do
            if other and other.character and not seen[tostring(other.character)] then
                table.insert(actors, other.character)
                seen[tostring(other.character)] = true
            end
        end
    end
    return actors
end

local function findMaleFemale(actors)
    local male, female = nil, nil
    for i = 1, #actors do
        local a = actors[i]
        if a and a.isFemale and a:isFemale() then
            female = female or a
        else
            male = male or a
        end
    end
    return male, female
end

local function riskMultiplier(ctx, category, forFemale)
    local mult = 1.0
    if not ctx then return mult end

    if ctx.dirtyHands >= 70 then mult = mult * 2.5
    elseif ctx.dirtyHands >= 40 then mult = mult * 1.5 end

    if ctx.zombieHands > 0 then mult = mult * 2.0 end

    if ctx.bodyGrime >= 70 then mult = mult * 2.5
    elseif ctx.bodyGrime >= 40 then mult = mult * 1.5 end

    if forFemale and ctx.redDays then
        if ctx.redDays.phase == "redPhase" then mult = mult * (WBR.Config.RedDays.RedPhaseUTIMultiplier or 1.5) end
        if ctx.redDays.leak then mult = mult * (WBR.Config.RedDays.LeakUTIMultiplier or 2.0) end
    end

    if category == "RearRoute" then mult = mult * 1.2 end
    return mult
end

local function append(list, value)
    if value ~= nil then table.insert(list, value) end
end

local function tryUTI(target, baseChance, ctx, category, role)
    if not target or baseChance <= 0 then return nil end
    if Knox.HasDisease(target, "uti") then return { applied = false, reason = "already_has_uti" } end
    local isFemale = target.isFemale and target:isFemale()
    local chance = baseChance * riskMultiplier(ctx, category, isFemale == true)
    local success, roll = WBR.RollPercent(chance)
    if success then
        Knox.ApplyDisease(target, "uti", 1, "wolfbond_" .. tostring(category) .. "_" .. tostring(role))
    end
    return { applied = success, chance = chance, roll = roll, disease = "uti" }
end

local function trySepsis(target, baseChance, ctx, category)
    if not target or baseChance <= 0 then return nil end
    if not (target.isFemale and target:isFemale()) then return nil end
    if Knox.HasDisease(target, "sepsis_initial") then return { applied = false, reason = "already_has_sepsis" } end

    local chance = baseChance
    if ctx then
        if ctx.dirtyHands >= 80 then chance = chance + 0.25 end
        if ctx.bodyGrime >= 70 then chance = chance + 0.25 end
        if ctx.zombieHands > 0 then chance = chance + 0.35 end
        if category == "RearRoute" and (ctx.dirtyHands >= 80 or ctx.bodyGrime >= 70) then chance = math.max(chance, 0.50) end
    end

    chance = WBR.Clamp(chance, 0, 1.0)
    local success, roll = WBR.RollPercent(chance)
    if success then
        Knox.ApplyDisease(target, "sepsis_initial", 1, "wolfbond_high_hygiene_risk")
    end
    return { applied = success, chance = chance, roll = roll, disease = "sepsis_initial" }
end

function Resolver.ResolveCompletedScene(action)
    if not action then return nil end
    action.options = action.options or {}
    if action.options.WBR_outcomesResolved then return action.options.WBR_outcomeResult end
    action.options.WBR_outcomesResolved = true

    local actors = collectActors(action)
    if #actors < 1 then return nil end

    local taxonomy = Taxonomy.Get(action.animationData)
    local category = taxonomy.category or "Unknown"
    local impact = Risk.GetHygieneImpact(category)
    local result = {
        category = category,
        animationId = taxonomy.id,
        diseaseRolls = {},
        pregnancy = nil,
    }

    for i = 1, #actors do
        Scanner.ApplyHygieneImpact(actors[i], impact)
    end

    if #actors >= 2 then
        local initiator = actors[1]
        local receiver = actors[2]
        local initCtx = Scanner.Scan(initiator)
        local recvCtx = Scanner.Scan(receiver)
        local risks = Risk.GetUTIRisk(category)

        append(result.diseaseRolls, tryUTI(receiver, risks.receiver or 0, recvCtx, category, "receiver"))
        append(result.diseaseRolls, tryUTI(initiator, risks.initiator or 0, initCtx, category, "initiator"))

        local sepsisBase = Risk.GetSepsisRisk(category)
        append(result.diseaseRolls, trySepsis(receiver, sepsisBase, recvCtx, category))
        append(result.diseaseRolls, trySepsis(initiator, sepsisBase * 0.25, initCtx, category))

        local male, female = findMaleFemale(actors)
        if male and female and taxonomy.conception == true then
            result.pregnancy = BeingFemale.TryTrigger(male, female, taxonomy, Scanner.Scan(female))
        end

        State.RecordOutcome(initiator, receiver, result)
        State.RecordOutcome(receiver, initiator, result)
    end

    action.options.WBR_outcomeResult = result
    return result
end

return Resolver
