-- WolfBondChildhood Hygiene + Sickness
-- v1.0a profile-only salvage build from d18p5h baseline.
-- Logical risk state only. Does not infect, damage, or heal vanilla bodies.

require "WolfBondChildhood/WBC_Needs"
require "WolfBondChildhood/WBC_Skills"

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.HygieneSickness = WolfBondChildhood.HygieneSickness or {}
WolfBondChildhood.HygieneSickness.VERSION = "v1.0a-profile-only-hygiene-sickness"

local WBC = WolfBondChildhood
local HS = WBC.HygieneSickness

local function clamp(v, lo, hi)
    v = tonumber(v) or 0
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function HS.Ensure(record)
    if not record then return nil end
    if WBC.Needs and WBC.Needs.Ensure then WBC.Needs.Ensure(record) end

    record.healthProfile = record.healthProfile or {}
    record.healthProfile.version = "v1.0a"
    record.healthProfile.sicknessRisk = clamp(record.healthProfile.sicknessRisk or 0, 0, 100)
    record.healthProfile.sicknessLevel = clamp(record.healthProfile.sicknessLevel or (record.needs and record.needs.sickness) or 0, 0, 100)
    record.healthProfile.hygieneMemory = clamp(record.healthProfile.hygieneMemory or 50, 0, 100)
    record.healthProfile.restMemory = clamp(record.healthProfile.restMemory or 50, 0, 100)
    record.healthProfile.lastCare = record.healthProfile.lastCare or "none"
    record.sicknessHistory = record.sicknessHistory or {}
    return record.healthProfile
end

function HS.Advance(record, hours, context)
    local hp = HS.Ensure(record)
    if not hp then return nil end
    hours = clamp(hours, 0, 72)

    local needs = record.needs or {}
    local risk = 0
    if (needs.hygiene or 50) < 30 then risk = risk + (30 - (needs.hygiene or 50)) * 0.08 end
    if (needs.comfort or 50) < 25 then risk = risk + 0.5 end
    if (needs.fatigue or 0) > 80 then risk = risk + 0.5 end
    if (needs.hunger or 0) > 80 then risk = risk + 0.35 end
    if (needs.thirst or 0) > 80 then risk = risk + 0.45 end
    if context and context.exposedToCold == true then risk = risk + 0.6 end
    if context and context.safehouseClean == true then risk = risk - 0.35 end

    hp.sicknessRisk = clamp(hp.sicknessRisk + hours * risk - hours * 0.2, 0, 100)
    if hp.sicknessRisk > 60 then
        hp.sicknessLevel = clamp(hp.sicknessLevel + hours * ((hp.sicknessRisk - 55) / 100.0), 0, 100)
    else
        hp.sicknessLevel = clamp(hp.sicknessLevel - hours * 0.25, 0, 100)
    end

    hp.hygieneMemory = clamp((hp.hygieneMemory * 0.95) + ((needs.hygiene or 50) * 0.05), 0, 100)
    hp.restMemory = clamp((hp.restMemory * 0.95) + ((100 - (needs.fatigue or 0)) * 0.05), 0, 100)
    if record.needs then record.needs.sickness = hp.sicknessLevel end
    return hp
end

function HS.ApplyCare(record, careKind, amount)
    local hp = HS.Ensure(record)
    if not hp then return nil end

    careKind = tostring(careKind or "comfort")
    amount = tonumber(amount) or 10
    hp.lastCare = careKind

    if careKind == "wash" or careKind == "bath" or careKind == "shower" then
        if WBC.Needs then WBC.Needs.ApplyDelta(record, { hygiene = amount, comfort = amount * 0.2 }, "hygiene_" .. careKind) end
        hp.sicknessRisk = clamp(hp.sicknessRisk - amount * 0.4, 0, 100)
        if WBC.Skills then WBC.Skills.RecordPractice(record, "hygieneCompliance", amount * 0.25, "hygiene_care") end
    elseif careKind == "rest" or careKind == "nap" then
        if WBC.Needs then WBC.Needs.ApplyDelta(record, { fatigue = -amount, comfort = amount * 0.3, stress = -amount * 0.2 }, "rest_" .. careKind) end
        hp.sicknessRisk = clamp(hp.sicknessRisk - amount * 0.2, 0, 100)
    elseif careKind == "medicine" then
        hp.sicknessLevel = clamp(hp.sicknessLevel - amount * 0.35, 0, 100)
        hp.sicknessRisk = clamp(hp.sicknessRisk - amount * 0.2, 0, 100)
    end

    return hp
end

function HS.Summarize(record)
    local hp = HS.Ensure(record)
    if not hp then return "health=missing" end
    return "health[hygiene=" .. tostring(math.floor((record.needs and record.needs.hygiene or 0) + 0.5))
        .. " risk=" .. tostring(math.floor(hp.sicknessRisk + 0.5))
        .. " sickness=" .. tostring(math.floor(hp.sicknessLevel + 0.5))
        .. " care=" .. tostring(hp.lastCare or "none") .. "]"
end

return HS
