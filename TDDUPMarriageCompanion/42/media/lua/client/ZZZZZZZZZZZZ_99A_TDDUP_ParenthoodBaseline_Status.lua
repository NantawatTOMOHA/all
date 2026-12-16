-- HF67G3M0 consolidated parenthood baseline status.
-- Read-only. No pathing, combat, animation, actor creation or model ownership.

local VERSION = "HF67G3M0-consolidated-parenthood-baseline"

local function field(tbl, key)
    if type(tbl) ~= "table" then return nil end
    return tbl[key]
end

function TDDUP_ParenthoodBaseline_Status()
    local J = WolfBondChildhood
        and WolfBondChildhood.P35JPartyStyleChildCreatorAdoptionProbe or nil
    local L = WolfBondChildhood
        and WolfBondChildhood.P35LPartyChildOnlyBirthdayBaseline or nil
    local locomotion = rawget(_G, "TDDUPChildLocomotion")
    local retention = rawget(_G, "TDDUPChildRetention")
    local identity = rawget(_G, "TDDUPChildIdentityNames")
    local chatter = WolfBond and WolfBond.FamilyDialogueAugmenter or nil
    local child = nil

    if locomotion and type(locomotion.ResolveChild) == "function" then
        local ok, actor = pcall(function()
            return select(1, locomotion.ResolveChild())
        end)
        if ok then child = actor end
    end

    print("[TDDUP ParenthoodBaseline] STATUS"
        .. " version=" .. VERSION
        .. " p35J=" .. tostring(J ~= nil)
        .. " p35L=" .. tostring(L ~= nil)
        .. " modelBridgeIntegrated=" .. tostring(rawget(_G, "TDDUPModelBridge") ~= nil)
        .. " growthMorphM27=" .. tostring(rawget(_G, "TDDUPMorph") ~= nil)
        .. " childLocomotion=" .. tostring(field(locomotion, "VERSION"))
        .. " retention=" .. tostring(field(retention, "VERSION"))
        .. " identityNames=" .. tostring(field(identity, "VERSION"))
        .. " familyChatter=" .. tostring(field(chatter, "VERSION"))
        .. " childLive=" .. tostring(child ~= nil)
        .. " legacyFamilyP14toP29=false"
        .. " legacyWBCP29toP34=false"
        .. " publishedFollowProtected=true"
        .. " publishedTraversalProtected=true")
    return child
end

print("[TDDUP ParenthoodBaseline] loaded " .. VERSION
    .. " readOnly=true"
    .. " legacyFamilyP14toP29=false"
    .. " legacyWBCP29toP34=false")
