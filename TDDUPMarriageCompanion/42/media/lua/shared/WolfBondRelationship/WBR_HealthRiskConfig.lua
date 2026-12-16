require "WolfBondRelationship/WBR_Config"

local WBR = WolfBondRelationship
WBR.HealthRiskConfig = WBR.HealthRiskConfig or {}

function WBR.HealthRiskConfig.GetUTIRisk(category)
    local t = WBR.Config.HealthRisk.BaseUTI[category] or WBR.Config.HealthRisk.BaseUTI.Unknown
    return { receiver = t.receiver or 0, initiator = t.initiator or 0 }
end

function WBR.HealthRiskConfig.GetSepsisRisk(category)
    local t = WBR.Config.HealthRisk.BaseSepsisFemale or {}
    return t[category] or t.Unknown or 0
end

function WBR.HealthRiskConfig.GetHygieneImpact(category)
    return WBR.Config.HealthRisk.HygieneImpact[category] or WBR.Config.HealthRisk.HygieneImpact.Unknown
end

return WBR.HealthRiskConfig
