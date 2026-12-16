-- WolfBondBabyCare low-rate distribution v1.8
-- No-provider family item stand-ins. Spawns WolfBond-owned family items instead of old provider-style baby supply IDs.

require 'Items/SuburbsDistributions'
require 'Items/ProceduralDistributions'

local function addProc(container, fullType, weight)
    if not ProceduralDistributions or not ProceduralDistributions.list then return end
    local def = ProceduralDistributions.list[container]
    if not def or not def.items then return end
    table.insert(def.items, fullType)
    table.insert(def.items, weight)
end

local babyFood = {
    "WolfBond.BabyFoodJar",
}

local babySupplies = {
    "WolfBond.Formula",
    "WolfBond.BottleEmpty",
    "WolfBond.BottleMilk",
    "WolfBond.Diaper",
    "WolfBond.DiaperPack",
    "WolfBond.BabyWipesPack",
}

local childSupplies = {
    "WolfBond.PlushToy",
    "WolfBond.BuildingBlocks",
    "WolfBond.ToyCar",
    "WolfBond.DrawingSupplies",
    "WolfBond.BallToy",
    "WolfBond.PictureBook",
    "WolfBond.ToyTools",
    "WolfBond.ToyMedicalKit",
    "WolfBond.DollFigure",
}

-- Child/daycare/medical-family spaces.
for _, item in ipairs(babyFood) do
    addProc("DaycareCounter", item, 2.0)
    addProc("DaycareShelves", item, 2.0)
    addProc("CrateCannedFood", item, 0.30)
    addProc("KitchenCannedFood", item, 0.15)
    addProc("GigamartCannedFood", item, 0.30)
end

for _, item in ipairs(babySupplies) do
    addProc("DaycareCounter", item, 2.0)
    addProc("DaycareShelves", item, 2.0)
    addProc("WardrobeChild", item, 1.0)
    addProc("BathroomCabinet", item, 0.25)
    addProc("MedicalStorageDrugs", item, 0.15)
end

for _, item in ipairs(childSupplies) do
    addProc("CrateToys", item, 1.0)
    addProc("WardrobeChild", item, 0.65)
    addProc("DaycareShelves", item, 0.85)
end

addProc("BathroomCabinet", "WolfBond.BabyWipesPack", 0.45)
addProc("MedicalStorageDrugs", "WolfBond.BabyWipesPack", 0.35)
addProc("WardrobeChild", "WolfBond.DiaperPack", 0.45)
addProc("DaycareCounter", "WolfBond.DiaperPack", 0.75)
addProc("DaycareShelves", "WolfBond.DiaperPack", 0.75)

print("[WolfBondBabyCare] low-rate baby-care distribution loaded v1.8-item-recipe-distribution-polish")
