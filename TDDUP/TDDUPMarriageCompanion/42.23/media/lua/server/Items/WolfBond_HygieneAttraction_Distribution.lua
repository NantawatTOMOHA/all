-- WolfBond v1.10d18n mouthwash distribution
-- Safe additive distribution. If table names change in B42, this file silently skips them.

local function addProc(tableName, item, weight)
    if not ProceduralDistributions or not ProceduralDistributions.list then return end
    local t = ProceduralDistributions.list[tableName]
    if not t then return end
    t.items = t.items or {}
    table.insert(t.items, item)
    table.insert(t.items, weight)
end

Events.OnInitGlobalModData.Add(function()
    addProc("BathroomCounter", "Base.WolfBondMouthwash", 3)
    addProc("BathroomShelf", "Base.WolfBondMouthwash", 3)
    addProc("BathroomCabinet", "Base.WolfBondMouthwash", 3)
    addProc("MedicineCabinet", "Base.WolfBondMouthwash", 2)
    addProc("MedicalClinicDrugs", "Base.WolfBondMouthwash", 1)
    addProc("WardrobeMan", "Base.WolfBondMouthwash", 0.5)
    addProc("WardrobeWoman", "Base.WolfBondMouthwash", 0.5)
    print("[WolfBondHygieneAttractionDistribution] registered Base.WolfBondMouthwash additive procedural entries v1.10d18n")
end)
