-- polished: load banner removed

WolfBond = WolfBond or {}
WolfBond.Conditions = WolfBond.Conditions or {
    loaded = true,
    version = "v25c-wif-passive-consumer"
}

require "WolfBond/WolfBond_State"

function WolfBond.Conditions.fromWIFInputs(inputs)
    local c = {
        hasWIF = type(inputs) == "table",
        version = inputs and inputs.version or nil,
        comfortKnown = false,
        comfortScore = 0,
        partnerComfortKnown = false,
        finalComfort = 0,
        readinessAllowed = false,
        readinessBlocked = false,
        readinessBlockReason = nil,
        pregnancyActive = false,
        pregnancySupportNeed = 0,
        lactationActive = false,
        lactationComfortNeed = 0,
        familyCareActive = false,
        familyCareNeed = 0,
        familyProtectionNeed = 0,
        hygieneNeed = false,
        hygieneSupportNeed = 0,
        cycleDiscomfort = 0,
        separationStress = 0,
        proximityComfort = 0,
        policyFamilyCareOnly = false,
        neverIntimacyFamilyLane = false
    }

    if type(inputs) ~= "table" then return c end
    if TDDUPMarriageCompanion and TDDUPMarriageCompanion.Config and TDDUPMarriageCompanion.Config.AllowPrivateRuntime ~= true then
        return c
    end

    local comfort = inputs.comfort or {}
    c.comfortKnown = comfort.known and true or false
    c.comfortScore = WolfBond.clamp01(comfort.score or 0)

    local pc = inputs.partnerComfort or {}
    c.partnerComfortKnown = pc.known and true or false
    c.finalComfort = WolfBond.clamp01(pc.finalComfort or 0)
    c.readinessAllowed = pc.readinessAllowed and true or false
    c.readinessBlocked = c.partnerComfortKnown and not c.readinessAllowed
    c.readinessBlockReason = pc.blockReason

    local preg = inputs.pregnancy or {}
    c.pregnancyActive = preg.validatedActive and true or false
    c.pregnancySupportNeed = WolfBond.clamp01((preg.restSupportBonus or 0) + (preg.hungerSupportBonus or 0) + (pc.pregnancySupportNeed or 0))

    local lact = inputs.lactation or {}
    c.lactationActive = lact.active and true or false
    c.lactationComfortNeed = WolfBond.clamp01((lact.comfortNeed or 0) + (pc.lactationComfortNeed or 0))

    local fam = inputs.familyCare or {}
    c.familyCareActive = (fam.childPresent or fam.babyPresent or fam.toddlerPresent) and true or false
    c.familyCareNeed = WolfBond.clamp01(fam.careNeed or pc.familyCarePriority or 0)
    c.familyProtectionNeed = WolfBond.clamp01((fam.protectionDriveBonus or 0) + (fam.safehouseNeed or 0) * 0.35 + (fam.resourcePressure or 0) * 0.20)
    c.neverIntimacyFamilyLane = fam.neverIntimacy and true or false

    local cycle = inputs.cycle or {}
    c.hygieneNeed = cycle.hygieneNeed and true or false
    c.hygieneSupportNeed = WolfBond.clamp01(cycle.hygieneSupportNeed or 0)
    c.cycleDiscomfort = WolfBond.clamp01(cycle.discomfort or cycle.comfortSupportNeed or 0)

    local sep = inputs.separation or {}
    c.separationStress = WolfBond.clamp01((sep.separationStress or 0) + ((c.pregnancyActive and (sep.pregnancySensitivity or 0)) or 0))
    c.proximityComfort = WolfBond.clamp01(sep.proximityComfort or 0)

    local policy = inputs.policy or {}
    c.policyFamilyCareOnly = policy.familyCareOnly and true or false

    return c
end

function WolfBond.Conditions.update(character, inputs)
    local state = WolfBond.ensureState(character)
    if not state then return nil end

    local conditions = WolfBond.Conditions.fromWIFInputs(inputs)
    state.conditions = conditions
    return conditions
end
