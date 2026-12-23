-- WolfBondChildhood Status Card Extension
-- v1.0a profile-only salvage build from d18p5h baseline.
-- Wraps the existing v0.2 status card without replacing WBC_Core.

require "WolfBondChildhood/WBC_DevelopmentProfile"

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.StatusCardProfileOnly = WolfBondChildhood.StatusCardProfileOnly or {}
WolfBondChildhood.StatusCardProfileOnly.VERSION = "v1.0a-profile-only-status-card-extension"

local WBC = WolfBondChildhood

if not WBC._v1_0a_ProfileOnlyStatusWrapped then
    WBC._v1_0a_ProfileOnlyStatusWrapped = true

    WBC._baseGetChildCardText_v1_0a = WBC.GetChildCardText
    WBC.GetChildCardText = function(record)
        if record and WBC.EnsureDevelopmentProfile then
            pcall(function() WBC.EnsureDevelopmentProfile(record, { reason = "status_card" }) end)
        end

        local base = "Child Card: no base card."
        if WBC._baseGetChildCardText_v1_0a then
            local ok, result = pcall(function() return WBC._baseGetChildCardText_v1_0a(record) end)
            if ok and result then base = tostring(result) end
        end

        if record and WBC.GetDevelopmentProfileSummary then
            local ok, extra = pcall(function() return WBC.GetDevelopmentProfileSummary(record) end)
            if ok and extra then
                return base .. " | " .. tostring(extra)
            end
        end

        return base
    end

    WBC._baseFormatRecordDiagnostic_v1_0a = WBC.FormatRecordDiagnostic
    WBC.FormatRecordDiagnostic = function(record)
        if record and WBC.EnsureDevelopmentProfile then
            pcall(function() WBC.EnsureDevelopmentProfile(record, { reason = "diagnostic" }) end)
        end

        local base = "record=nil"
        if WBC._baseFormatRecordDiagnostic_v1_0a then
            local ok, result = pcall(function() return WBC._baseFormatRecordDiagnostic_v1_0a(record) end)
            if ok and result then base = tostring(result) end
        end

        if record and WBC.GetDevelopmentProfileSummary then
            local ok, extra = pcall(function() return WBC.GetDevelopmentProfileSummary(record) end)
            if ok and extra then
                return base .. " | " .. tostring(extra)
            end
        end

        return base
    end

    WBC._baseGetPipelineStatus_v1_0a = WBC.GetPipelineStatus
    WBC.GetPipelineStatus = function()
        local status = {}
        if WBC._baseGetPipelineStatus_v1_0a then
            local ok, result = pcall(function() return WBC._baseGetPipelineStatus_v1_0a() end)
            if ok and type(result) == "table" then status = result end
        end
        status.childDevelopmentProfileOnly = true
        status.childDevelopmentVersion = "v1.0a"
        status.actorSpawningEnabled = false
        status.pathingEnabled = false
        status.animationEnabled = false
        status.combatEnabled = false
        status.adultHandoffAutomatic = false
        status.notes = tostring(status.notes or "") .. " + v1.0a profile-only needs/education/attachment/skills/hygiene/adult-summary."
        return status
    end
end

return WBC.StatusCardProfileOnly
