require "WolfBondRelationship/WBR_Config"

local WBR = WolfBondRelationship
WBR.AnimationTaxonomy = WBR.AnimationTaxonomy or {}
local Taxonomy = WBR.AnimationTaxonomy

Taxonomy.Categories = {
    AffectionComfort = "AffectionComfort",
    SoftInternal = "SoftInternal",
    ContactHeavy = "ContactHeavy",
    RoughInternal = "RoughInternal",
    RearRoute = "RearRoute",
    SoloPrivate = "SoloPrivate",
    Unknown = "Unknown",
}

local byId = {
    Bond_Cowgirl = { category = "SoftInternal", internal = true, conception = true, risk = "low" },
    Bond_Doggy = { category = "SoftInternal", internal = true, conception = true, risk = "low" },
    Bond_Missionary = { category = "SoftInternal", internal = true, conception = true, risk = "low" },
    Bond_SidePaired = { category = "SoftInternal", internal = true, conception = true, risk = "low" },
    Bond_Tower = { category = "SoftInternal", internal = true, conception = true, risk = "low" },

    Bond_BJ = { category = "ContactHeavy", contactHeavy = true, conception = false, risk = "hygiene" },
    Bond_OralDomination = { category = "ContactHeavy", contactHeavy = true, conception = false, risk = "hygiene" },
    RoughBond_KneeBJ = { category = "ContactHeavy", rough = true, contactHeavy = true, conception = false, risk = "hygiene" },
    RoughBond_all_holes_filled_Tone_High = { category = "ContactHeavy", rough = true, contactHeavy = true, conception = false, risk = "hygiene" },
    RoughBond_all_holes_filled_Tone_Inter = { category = "ContactHeavy", rough = true, contactHeavy = true, conception = false, risk = "hygiene" },
    RoughBond_all_holes_filled_Tone_Low = { category = "ContactHeavy", rough = true, contactHeavy = true, conception = false, risk = "hygiene" },

    RoughBond_Doggy = { category = "RoughInternal", rough = true, internal = true, conception = true, risk = "moderate" },
    RoughBond_DoggyDomination = { category = "RoughInternal", rough = true, internal = true, conception = true, risk = "moderate" },
    RoughBond_Stand_Paired = { category = "RoughInternal", rough = true, internal = true, conception = true, risk = "moderate" },
    RoughBond_chokedoggy = { category = "RoughInternal", rough = true, internal = true, conception = true, risk = "moderate" },
    RoughBond_faceplant = { category = "RoughInternal", rough = true, internal = true, conception = true, risk = "moderate" },
    RoughBond_hands = { category = "RoughInternal", rough = true, internal = true, conception = true, risk = "moderate" },
    RoughBond_headz = { category = "RoughInternal", rough = true, internal = true, conception = true, risk = "moderate" },
    RoughBond_ontheground = { category = "RoughInternal", rough = true, internal = true, conception = true, risk = "moderate" },
    RoughBond_Stand_Paired_Tone_Deep = { category = "RoughInternal", rough = true, internal = true, conception = true, risk = "moderate" },
    RoughBond_Stand_Paired_Tone_High = { category = "RoughInternal", rough = true, internal = true, conception = true, risk = "moderate" },
    RoughBond_Stand_Paired_Tone_Inter = { category = "RoughInternal", rough = true, internal = true, conception = true, risk = "moderate" },
    RoughBond_Stand_Paired_Tone_Low = { category = "RoughInternal", rough = true, internal = true, conception = true, risk = "moderate" },
    RoughBond_Stand_Paired_Tone_Yonchi = { category = "RoughInternal", rough = true, internal = true, conception = true, risk = "moderate" },

    RoughBond_Acrobat_Tone_High = { category = "RearRoute", rough = true, rearRoute = true, conception = false, risk = "high" },
    RoughBond_Acrobat_Tone_Inter = { category = "RearRoute", rough = true, rearRoute = true, conception = false, risk = "high" },
    RoughBond_Acrobat_Tone_Low = { category = "RearRoute", rough = true, rearRoute = true, conception = false, risk = "high" },
}

local function hasTag(animationData, tag)
    if not animationData or not animationData.tags then return false end
    for _, t in ipairs(animationData.tags) do
        if tostring(t) == tag then return true end
    end
    return false
end

function Taxonomy.HasTag(animationData, tag)
    return hasTag(animationData, tag)
end

local function copy(src)
    local out = {}
    if src then
        for k, v in pairs(src) do out[k] = v end
    end
    return out
end

function Taxonomy.Get(animationDataOrId)
    local id = animationDataOrId
    local data = nil
    if type(animationDataOrId) == "table" then
        data = animationDataOrId
        id = animationDataOrId.id or animationDataOrId.sourceId
    end

    local info = copy(byId[tostring(id or "")])
    info.id = tostring(id or "unknown")

    if not info.category then
        if data and hasTag(data, "Solo") then
            info.category = "SoloPrivate"
            info.solo = true
            info.conception = false
        elseif data and hasTag(data, "Oral") then
            info.category = "ContactHeavy"
            info.contactHeavy = true
            info.conception = false
        elseif data and (hasTag(data, "Anal") or hasTag(data, "RearRoute")) then
            info.category = "RearRoute"
            info.rearRoute = true
            info.conception = false
        elseif data and hasTag(data, "Rough") then
            info.category = "RoughInternal"
            info.rough = true
            info.internal = true
            info.conception = true
        elseif data and hasTag(data, "Paired") then
            info.category = "SoftInternal"
            info.internal = true
            info.conception = true
        else
            info.category = "Unknown"
            info.conception = false
        end
    end

    local gates = WBR.Config.AnimationGate.Categories[info.category] or WBR.Config.AnimationGate.Categories.Unknown
    info.minReceiverDesire = gates.minReceiverDesire
    info.minAffinity = gates.minAffinity
    info.minChance = gates.minChance
    return info
end

function Taxonomy.IsPair(animationData)
    return Taxonomy.HasTag(animationData, "Paired")
end

function Taxonomy.IsRough(animationData)
    local info = Taxonomy.Get(animationData)
    return info.rough == true or info.category == "RoughInternal" or info.category == "RearRoute"
end

return Taxonomy
