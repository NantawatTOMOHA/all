-- WolfBondChildhood Development Profile
-- v1.0a profile-only salvage build from d18p5h baseline.
-- Coordinates age stages, logical needs, attachment, education, skills, hygiene/sickness,
-- actor policy, and adult handoff summary without spawning actors or touching adult systems.

require "WolfBondChildhood/WBC_AgeStages"
require "WolfBondChildhood/WBC_Needs"
require "WolfBondChildhood/WBC_Attachment"
require "WolfBondChildhood/WBC_Education"
require "WolfBondChildhood/WBC_Skills"
require "WolfBondChildhood/WBC_HygieneSickness"
require "WolfBondChildhood/WBC_ActorPolicy"
require "WolfBondChildhood/WBC_AdultHandoff"

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.DevelopmentProfile = WolfBondChildhood.DevelopmentProfile or {}
WolfBondChildhood.DevelopmentProfile.VERSION = "v1.0a-profile-only-development-profile"

local WBC = WolfBondChildhood
local DP = WBC.DevelopmentProfile

local function nowHours()
    if getGameTime then
        local ok, gt = pcall(getGameTime)
        if ok and gt and gt.getWorldAgeHours then
            local ok2, v = pcall(function() return gt:getWorldAgeHours() end)
            if ok2 and tonumber(v) then return tonumber(v) end
        end
    end
    if getGametimeTimestamp then
        local ok, v = pcall(getGametimeTimestamp)
        if ok and tonumber(v) then return tonumber(v) / 60.0 end
    end
    return 0
end

WBC._GetWorldHours = WBC._GetWorldHours or nowHours

local function clampHours(v)
    v = tonumber(v) or 0
    if v < 0 then return 0 end
    if v > 72 then return 72 end
    return v
end

function DP.Ensure(record, opts)
    if not record then return nil end
    opts = opts or {}

    local stage = WBC.AgeStages.ApplyToRecord(record)
    local needs = WBC.Needs.Ensure(record)
    local attachment = WBC.Attachment.Ensure(record)
    local education = WBC.Education.Ensure(record)
    local skills = WBC.Skills.Ensure(record)
    local health = WBC.HygieneSickness.Ensure(record)
    WBC.ActorPolicy.NormalizeRecord(record)
    local adult = WBC.AdultHandoff.GetReadiness(record)

    record.development = record.development or {}
    record.development.version = "v1.0a-profile-only"
    record.development.ageGate = stage and stage.id or record.stage
    record.development.education = stage and stage.education or record.development.education
    record.development.profileOnly = true
    record.development.actorSpawningEnabled = false
    record.development.pathingEnabled = false
    record.development.animationEnabled = false
    record.development.combatEnabled = false

    local currentHour = nowHours()
    if opts.advance ~= false then
        if not record.development.lastProfileTickHour then
            record.development.lastProfileTickHour = currentHour
        else
            local delta = clampHours(currentHour - (tonumber(record.development.lastProfileTickHour) or currentHour))
            if delta > 0.01 then
                DP.Advance(record, delta, { reason = opts.reason or "ensure_tick" })
                record.development.lastProfileTickHour = currentHour
            end
        end
    end

    return {
        stage = stage,
        needs = needs,
        attachment = attachment,
        education = education,
        skills = skills,
        health = health,
        adult = adult,
    }
end

function DP.Advance(record, hours, context)
    if not record then return nil end
    hours = clampHours(hours)
    context = context or {}

    WBC.AgeStages.ApplyToRecord(record)
    WBC.Needs.Advance(record, hours, context)
    WBC.Attachment.Advance(record, hours, context)
    WBC.HygieneSickness.Advance(record, hours, context)
    WBC.Skills.UpdateEarnedTraits(record)
    WBC.ActorPolicy.NormalizeRecord(record)
    WBC.AdultHandoff.GetReadiness(record)

    record.development = record.development or {}
    record.development.lastAdvanceHours = hours
    record.development.lastAdvanceReason = tostring(context.reason or "advance")
    return record.development
end

function DP.ApplyParentSupport(record, kind, amount, parent)
    DP.Ensure(record, { advance = false, reason = "parent_support" })
    WBC.Attachment.NoteSupport(record, kind, amount, parent)
    if kind == "teach" and WBC.Education then
        WBC.Education.RecordActivity(record, "letters", amount or 1, "parent_support")
    elseif kind == "wash" and WBC.HygieneSickness then
        WBC.HygieneSickness.ApplyCare(record, "wash", amount or 10)
    elseif kind == "rest" and WBC.HygieneSickness then
        WBC.HygieneSickness.ApplyCare(record, "rest", amount or 10)
    end
    return DP.Ensure(record, { advance = false, reason = "parent_support_done" })
end

function DP.RecordLearning(record, activityId, amount, source)
    DP.Ensure(record, { advance = false, reason = "learning" })
    return WBC.Education.RecordActivity(record, activityId, amount, source)
end

function DP.GetSummary(record)
    if not record then return "development=missing" end
    DP.Ensure(record, { advance = false, reason = "summary" })
    local stage = WBC.AgeStages.Resolve(record)
    return "development[v1.0a profile-only stage=" .. tostring(stage.id)
        .. " preset=" .. tostring(stage.presetKey or "none")
        .. " actor=false path=false anim=false combat=false] "
        .. WBC.Needs.Summarize(record) .. " "
        .. WBC.Attachment.Summarize(record) .. " "
        .. WBC.Education.Summarize(record) .. " "
        .. WBC.Skills.Summarize(record) .. " "
        .. WBC.HygieneSickness.Summarize(record) .. " "
        .. WBC.AdultHandoff.Summarize(record)
end

function WBC.EnsureDevelopmentProfile(record, opts)
    return DP.Ensure(record, opts)
end

function WBC.AdvanceDevelopmentProfile(record, hours, context)
    return DP.Advance(record, hours, context)
end

function WBC.GetDevelopmentProfileSummary(record)
    return DP.GetSummary(record)
end

return DP
