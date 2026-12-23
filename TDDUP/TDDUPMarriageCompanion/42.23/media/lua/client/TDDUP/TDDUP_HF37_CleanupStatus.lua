function TDDUP_HF37_CleanupStatus()
    local legacy = {
        simCombat = WolfCompanion and WolfCompanion.updateSimCombatTick ~= nil,
        gearCare = WolfCompanion and WolfCompanion.updateGearCareTick ~= nil,
        oldTraversal = WolfCompanion and WolfCompanion.updateMovingFollow ~= nil,
        oldRadio = WolfCompanion and WolfCompanion.RadioCommands ~= nil,
        careSwitch = (WolfBond and WolfBond.CareSwitchCore ~= nil) or rawget(_G, "WolfBondCareSwitchCore") ~= nil,
        mmz = rawget(_G, "MMZ") ~= nil or rawget(_G, "MarriageModelZ") ~= nil,
        mgt = rawget(_G, "MGT") ~= nil or rawget(_G, "MarriageGrowthTuner") ~= nil,
    }
    print("[TDDUP HF37 Cleanup]"
        .. " simCombat=" .. tostring(legacy.simCombat)
        .. " gearCare=" .. tostring(legacy.gearCare)
        .. " oldTraversal=" .. tostring(legacy.oldTraversal)
        .. " oldRadio=" .. tostring(legacy.oldRadio)
        .. " careSwitch=" .. tostring(legacy.careSwitch)
        .. " MMZ=" .. tostring(legacy.mmz)
        .. " MGT=" .. tostring(legacy.mgt)
        .. " childMorph=" .. tostring(WolfBondChildhood and WolfBondChildhood.ChildMorph ~= nil)
        .. " attraction=" .. tostring(WolfBond and WolfBond.AttractionSystem ~= nil)
        .. " expectedLegacyAllFalse=true")
end

function TDDUP_HF37_Status()
    TDDUP_HF37_CleanupStatus()
    if TDDUP_VisibilityStatus then pcall(TDDUP_VisibilityStatus) end
    if TDDUP_Attraction_Status then pcall(TDDUP_Attraction_Status) end
end

print("[TDDUP HF37] family-only cleanup diagnostic loaded")
