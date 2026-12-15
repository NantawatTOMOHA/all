-- WolfBondChildhood Adult Handoff
-- v1.0a profile-only salvage build from d18p5h baseline.
-- Prepares a handoff summary only. Does not enter adult systems.

require "WolfBondChildhood/WBC_Skills"
require "WolfBondChildhood/WBC_ActorPolicy"

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.AdultHandoff = WolfBondChildhood.AdultHandoff or {}
WolfBondChildhood.AdultHandoff.VERSION = "v1.0a-profile-only-adult-handoff"

local WBC = WolfBondChildhood
local AH = WBC.AdultHandoff

function AH.GetReadiness(record)
    if not record then
        return { ready = false, reason = "missing_record" }
    end

    if WBC.AgeStages and WBC.AgeStages.ApplyToRecord then WBC.AgeStages.ApplyToRecord(record) end
    local age = WBC.AgeStages and WBC.AgeStages.GetAgeFromRecord and WBC.AgeStages.GetAgeFromRecord(record) or tonumber(record.ageYears) or 0
    local ready = age >= 18

    record.adultReady = ready
    record.adultHandoffPending = ready
    record.adultSystemsEntered = false
    record.adultHandoffProfileOnly = true

    if ready then
        return { ready = true, reason = "age18_summary_ready_profile_only" }
    end
    return { ready = false, reason = "under_18", yearsRemaining = 18 - age }
end

function AH.BuildSummary(record)
    local readiness = AH.GetReadiness(record)
    if not record then return nil, readiness.reason end

    local seed = nil
    if WBC.Skills and WBC.Skills.BuildAdultSeed then
        seed = WBC.Skills.BuildAdultSeed(record)
    end

    local summary = {
        version = "v1.0a-profile-only",
        childId = record.childId,
        name = record.name,
        gender = record.gender,
        ageYears = record.ageYears,
        stage = record.stage,
        ready = readiness.ready,
        reason = readiness.reason,
        adultSystemsEntered = false,
        actorCreated = false,
        noAdultContentStillTrue = true,
        adultSeed = seed,
    }

    record.adultHandoffSummary = summary
    return summary, readiness.reason
end

function AH.Finalize(record)
    AH.BuildSummary(record)
    if record then
        record.adultSystemsEntered = false
        record.noAdult = true
        record.noAdultContent = true
        record.childSafetyCensor = true
        record.censor = true
    end
    return false, "adult_handoff_finalization_disabled_in_profile_only_build"
end

function AH.Summarize(record)
    local summary, reason = AH.BuildSummary(record)
    if not summary then return "adultHandoff=missing" end
    return "adultHandoff[ready=" .. tostring(summary.ready)
        .. " reason=" .. tostring(reason)
        .. " entered=false]"
end

return AH
