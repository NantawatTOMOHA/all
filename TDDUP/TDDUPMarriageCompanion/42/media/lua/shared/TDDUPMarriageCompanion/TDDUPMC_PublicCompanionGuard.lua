TDDUPMarriageCompanion = TDDUPMarriageCompanion or {}
TDDUPMarriageCompanion.Config = TDDUPMarriageCompanion.Config or {
    PublicModule = true,
    AllowPregnancy = false,
    AllowChildren = false,
    AllowPrivateRuntime = false,
    AllowExplicitContent = false,
    AllowPublicImplied = true,
}

function TDDUPMarriageCompanion.ApplyPublicGuards(reason)
    WolfBond = WolfBond or {}
    WolfBond.Config = WolfBond.Config or {}

    WolfBond.Config.familyLifecycleEnabled = false
    WolfBond.Config.familyLifecycleAutoBirthFromHub = false
    WolfBond.Config.familyLifecycleAutoCreateNewborn = false
    WolfBond.Config.familyProvideBridgeEnabled = false
    WolfBond.Config.pregnancySupportAdvisorContext = false
    WolfBond.Config.consumeWIFSignals = false

    if WolfBondRelationship and WolfBondRelationship.Config then
        WolfBondRelationship.Config.EnableDebugContextMenu = false
        if WolfBondRelationship.Config.PregnancyBridge then
            WolfBondRelationship.Config.PregnancyBridge.Enabled = false
        end
    end

    if WolfBondAffectionBridge and WolfBondAffectionBridge.Config then
        WolfBondAffectionBridge.Config.ContextMenuEnabled = true
        WolfBondAffectionBridge.Config.UseAnimations = false
    end

    if WolfCompanion and WolfCompanion.Config then
        WolfCompanion.Config.showDebugContextOptions = false
        WolfCompanion.Config.gearCareBlockWeaponEquipWhileHoldingBaby = false
    end

    TDDUPMarriageCompanion.lastGuardReason = tostring(reason or "public_guard")
    return true
end

if Events and Events.OnGameBoot then
    Events.OnGameBoot.Add(function() TDDUPMarriageCompanion.ApplyPublicGuards("OnGameBoot") end)
end

return TDDUPMarriageCompanion
