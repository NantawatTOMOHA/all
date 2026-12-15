-- WolfBond Pregnancy Feature Bridge
-- v1.0 pregnancy test + prenatal vitamins + cravings/hydration + rest + birth prep/postpartum loot injection
--
-- The pregnancy test intentionally reuses the vanilla/blacksmith forged needle world model
-- because it reads well as a small stick-shaped home test in-world.

require "Items/ProceduralDistributions"

WolfBondPregnancyFeatureBridge_Loot = WolfBondPregnancyFeatureBridge_Loot or {}

local function log(msg)
    print("[WolfBondPregnancyFeatureBridge Loot] " .. tostring(msg))
end

local function addToProc(name, item, chance)
    if not ProceduralDistributions or not ProceduralDistributions.list then return false end
    local proc = ProceduralDistributions.list[name]
    if not proc or not proc.items then return false end

    -- Avoid duplicates on reload.
    for i = 1, #proc.items do
        if proc.items[i] == item then
            return true
        end
    end

    table.insert(proc.items, item)
    table.insert(proc.items, chance)
    log("Added " .. tostring(item) .. " to " .. tostring(name) .. " chance=" .. tostring(chance))
    return true
end

function WolfBondPregnancyFeatureBridge_Loot.inject()
    local testItem = "Base.WolfBondPregnancyTest"
    local vitaminItem = "Base.WolfBondPrenatalVitamins"
    local snackItem = "Base.WolfBondPregnancySnackPack"
    local drinkItem = "Base.WolfBondElectrolyteDrink"
    local pillowItem = "Base.WolfBondPregnancySupportPillow"
    local birthKitItem = "Base.WolfBondBirthKit"
    local towelsItem = "Base.WolfBondCleanTowels"
    local blanketItem = "Base.WolfBondReceivingBlanket"
    local postpartumPackItem = "Base.WolfBondPostpartumRecoveryPack"

    local added = 0

    -- Tests and prenatal supplies.
    if addToProc("StoreShelfMedical", testItem, 2.0) then added = added + 1 end
    if addToProc("MedicalClinicDrugs", testItem, 1.5) then added = added + 1 end
    if addToProc("MedicalStorageDrugs", testItem, 1.0) then added = added + 1 end
    if addToProc("BathroomCounter", testItem, 0.25) then added = added + 1 end

    if addToProc("StoreShelfMedical", vitaminItem, 1.5) then added = added + 1 end
    if addToProc("MedicalClinicDrugs", vitaminItem, 1.5) then added = added + 1 end
    if addToProc("MedicalStorageDrugs", vitaminItem, 1.0) then added = added + 1 end
    if addToProc("BathroomCounter", vitaminItem, 0.15) then added = added + 1 end

    -- Craving/hydration supports.
    if addToProc("StoreShelfSnacks", snackItem, 0.8) then added = added + 1 end
    if addToProc("KitchenDryFood", snackItem, 0.35) then added = added + 1 end
    if addToProc("StoreShelfDrinks", drinkItem, 0.8) then added = added + 1 end
    if addToProc("FridgeGeneric", drinkItem, 0.25) then added = added + 1 end
    if addToProc("StoreShelfMedical", drinkItem, 0.25) then added = added + 1 end

    -- Rest/strain support.
    if addToProc("BedroomDresser", pillowItem, 0.35) then added = added + 1 end
    if addToProc("WardrobeMan", pillowItem, 0.15) then added = added + 1 end
    if addToProc("WardrobeWoman", pillowItem, 0.15) then added = added + 1 end
    if addToProc("StoreShelfMedical", pillowItem, 0.20) then added = added + 1 end

    -- Birth/postpartum prep. Kept uncommon so debug remains the reliable test path.
    if addToProc("StoreShelfMedical", birthKitItem, 0.35) then added = added + 1 end
    if addToProc("MedicalStorageDrugs", birthKitItem, 0.25) then added = added + 1 end
    if addToProc("MedicalClinicDrugs", birthKitItem, 0.25) then added = added + 1 end

    if addToProc("BathroomCounter", towelsItem, 0.30) then added = added + 1 end
    if addToProc("BedroomDresser", towelsItem, 0.30) then added = added + 1 end
    if addToProc("LaundryLoad1", towelsItem, 0.20) then added = added + 1 end

    if addToProc("BedroomDresser", blanketItem, 0.25) then added = added + 1 end
    if addToProc("WardrobeWoman", blanketItem, 0.15) then added = added + 1 end

    if addToProc("StoreShelfMedical", postpartumPackItem, 0.40) then added = added + 1 end
    if addToProc("MedicalStorageDrugs", postpartumPackItem, 0.30) then added = added + 1 end
    if addToProc("BathroomCounter", postpartumPackItem, 0.15) then added = added + 1 end

    log("Pregnancy feature loot injection complete tables=" .. tostring(added))
end

if Events and Events.OnPreDistributionMerge and Events.OnPreDistributionMerge.Add then
    Events.OnPreDistributionMerge.Add(WolfBondPregnancyFeatureBridge_Loot.inject)
end

-- Also try immediately for reload/test sessions where procedural tables already exist.
WolfBondPregnancyFeatureBridge_Loot.inject()
