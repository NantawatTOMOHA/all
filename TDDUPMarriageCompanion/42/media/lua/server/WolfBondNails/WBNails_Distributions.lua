-- Adds nail clippers to sensible hygiene/household containers.
-- This file is intentionally small and standalone; deleting it disables loot injection.

local function WBNails_AddToProc(containerName, itemFullType, weight)
    if not ProceduralDistributions or not ProceduralDistributions.list then return end
    local container = ProceduralDistributions.list[containerName]
    if not container or not container.items then return end

    table.insert(container.items, itemFullType)
    table.insert(container.items, weight)
end

local function WBNails_AddDistributions()
    WBNails_AddToProc("BathroomCabinet", "WolfBondNails.NailClippers", 6)
    WBNails_AddToProc("CrateSalonSupplies", "WolfBondNails.NailClippers", 12)
    WBNails_AddToProc("MedicalClinicTools", "WolfBondNails.NailClippers", 3)
    WBNails_AddToProc("WardrobeRedneck", "WolfBondNails.NailClippers", 1)
end

Events.OnInitGlobalModData.Add(WBNails_AddDistributions)
