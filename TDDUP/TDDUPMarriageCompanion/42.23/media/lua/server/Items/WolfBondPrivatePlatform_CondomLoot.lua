require "Items/ProceduralDistributions"

WolfBondPrivatePlatform_CondomLoot =
    WolfBondPrivatePlatform_CondomLoot or {}

local ITEM = "WolfBondPrivatePlatform.Condom"

local function addToProc(name, weight)
    if not ProceduralDistributions
        or not ProceduralDistributions.list then return false end

    local proc = ProceduralDistributions.list[name]
    if not proc or not proc.items then return false end

    for i=1,#proc.items do
        if proc.items[i] == ITEM then return true end
    end

    table.insert(proc.items, ITEM)
    table.insert(proc.items, tonumber(weight) or 0.5)

    print("[WolfBond CondomLoot] added table="
        .. tostring(name) .. " weight=" .. tostring(weight))
    return true
end

function WolfBondPrivatePlatform_CondomLoot.inject()
    local added = 0
    if addToProc("BathroomCounter", 1.25) then added=added+1 end
    if addToProc("BedroomDresser", 0.85) then added=added+1 end
    if addToProc("WardrobeMan", 0.40) then added=added+1 end
    if addToProc("WardrobeWoman", 0.40) then added=added+1 end
    if addToProc("StoreShelfMedical", 1.10) then added=added+1 end
    if addToProc("MedicalClinicDrugs", 0.55) then added=added+1 end
    if addToProc("MedicalStorageDrugs", 0.45) then added=added+1 end

    print("[WolfBond CondomLoot] injection complete tables="
        .. tostring(added))
end

if Events and Events.OnPreDistributionMerge
    and Events.OnPreDistributionMerge.Add then
    Events.OnPreDistributionMerge.Add(
        WolfBondPrivatePlatform_CondomLoot.inject)
end

WolfBondPrivatePlatform_CondomLoot.inject()
