require "WolfBondRelationship/WBR_Config"

local WBR = WolfBondRelationship
local Optional = require "WolfBondRelationship/WBR_OptionalModBridge"
local Scorer = require "WolfBondRelationship/WBR_Scorer"

WBR.BeingFemaleBridge = WBR.BeingFemaleBridge or {}
local Bridge = WBR.BeingFemaleBridge

local function safe(fn, default)
    local ok, result = pcall(fn)
    if ok and result ~= nil then return result end
    return default
end

function Bridge.IsLoaded()
    return Optional.IsModActive("ZomboLustBeingFemale") or ZLBF ~= nil or ZLBFPregnancy ~= nil or ZLBFWomb ~= nil
end

function Bridge.IsFemale(character)
    return character and character.isFemale and safe(function() return character:isFemale() end, false) == true
end

function Bridge.IsPregnant(character)
    local md = Optional.ModData(character)
    if not md then return false end
    local p = md.ZLBFPregnancy
    if type(p) == "table" then
        if p.isPregnant == true or p.progress ~= nil or p.current ~= nil then return true end
    end
    local w = md.ZLBFWomb
    if type(w) == "table" and w.pregnancy then return true end
    return false
end

function Bridge.CanReceivePregnancyEvent(character)
    if not WBR.Config.PregnancyBridge.Enabled then return false end
    if not Bridge.IsLoaded() then return false end
    if not Bridge.IsFemale(character) then return false end
    if Bridge.IsPregnant(character) then return false end
    return true
end

local function receiverHealthFactor(receiver)
    local score = Scorer.ScoreCharacter(receiver, nil)
    local factor = 1.0
    if score.health < 40 then factor = factor * 0.50 end
    if score.mood < 35 then factor = factor * 0.75 end
    if score.context and score.context.hasSepsis then factor = 0 end
    return WBR.Clamp(factor, 0, 1)
end

function Bridge.CalculateAttemptChance(male, receiver, taxonomy, receiverContext)
    if not taxonomy or taxonomy.conception ~= true then return 0 end
    if not Bridge.CanReceivePregnancyEvent(receiver) then return 0 end
    local category = taxonomy.category or "Unknown"
    local animationFactor = WBR.Config.PregnancyBridge.AnimationFactor[category] or 0
    if animationFactor <= 0 then return 0 end

    local potential = Scorer.MaleConceptionPotential(male)
    if potential < WBR.Config.PregnancyBridge.MalePotentialMinimum then return 0 end

    local healthFactor = receiverHealthFactor(receiver)
    local redMult = 1.0
    if receiverContext and receiverContext.redDays and receiverContext.redDays.phase == "ovulationPhase" then
        redMult = WBR.Config.RedDays.OvulationPregnancyAttemptMultiplier or 1.0
    end

    -- This is not the final pregnancy chance. It is only WolfBond's decision to pass
    -- a pregnancy-capable event to Being Female. Being Female then does its own cycle/fertility roll.
    return WBR.Clamp(animationFactor * potential * healthFactor * redMult * 100, 0, 100)
end

function Bridge.TryTrigger(male, receiver, taxonomy, receiverContext)
    local chance = Bridge.CalculateAttemptChance(male, receiver, taxonomy, receiverContext)
    if chance <= 0 then return { attempted = false, chance = 0, reason = "not_eligible" } end

    local success, roll = WBR.RollPercent(chance)
    local result = { attempted = success, chance = chance, roll = roll, reason = success and "passed_to_being_female" or "wolfbond_roll_failed" }

    local md = Optional.ModData(receiver)
    if md then
        md.WolfBondRelationshipBridge = md.WolfBondRelationshipBridge or {}
        md.WolfBondRelationshipBridge.LastConceptionBridgeRoll = {
            chance = chance,
            roll = roll,
            success = success,
            hour = WBR.WorldAgeHours(),
            category = taxonomy and taxonomy.category or "Unknown",
        }
    end

    if not success then return result end

    -- ZomboLust Being Female's event is player-centric. If the receiver is not the local player,
    -- record the pass for future companion-specific pregnancy code instead of firing the wrong womb.
    local player = getPlayer and getPlayer() or nil
    if player ~= nil and receiver ~= player then
        result.reason = "non_player_receiver_recorded"
        if md then
            md.WolfBondRelationshipBridge.PendingBeingFemaleEvent = md.WolfBondRelationshipBridge.LastConceptionBridgeRoll
        end
        return result
    end

    local animationFactor = 0
    if taxonomy and taxonomy.category then
        animationFactor = WBR.Config.PregnancyBridge.AnimationFactor[taxonomy.category] or 0
    end
    local malePotential = Scorer.MaleConceptionPotential(male)
    local amountML = math.floor(5 + (45 * WBR.Clamp(malePotential, 0, 1) * WBR.Clamp(animationFactor, 0, 1)))
    if amountML < 1 then amountML = 1 end
    if amountML > 50 then amountML = 50 end

    local payload = {
        source = "WolfBond",
        amountML = amountML,
        malePotential = malePotential,
        sceneFactor = animationFactor,
        wolfBondAttemptChance = chance,
        wolfBondRoll = roll,
        category = taxonomy and taxonomy.category or "Unknown",
        beingFemaleFertilityMultiplier = 1.0,
    }

    if md then
        md.WolfBondRelationshipBridge.LastBeingFemalePayload = {
            amountML = amountML,
            malePotential = malePotential,
            sceneFactor = animationFactor,
            category = payload.category,
            hour = WBR.WorldAgeHours(),
        }
    end

    safe(function() triggerEvent(WBR.Config.PregnancyBridge.EventName, payload) end, nil)
    return result
end

return Bridge
