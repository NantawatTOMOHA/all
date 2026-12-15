require 'NPCs/BodyLocations'

-- WolfBondIntimacyPlatform B42-safe scene overlay body locations.
-- The original ZomboWin-era file passed raw strings into group:getOrCreateLocation().
-- Build 42 expects ItemBodyLocation objects, so registries.lua pre-registers the IDs.

local Regs = WolfBondIntimacyRegistries

local overlayIds = {
    "Bukkake_CenteredBreast1",
    "Bukkake_CenteredBreast2",
    "Bukkake_CenteredBreast3",
    "Bukkake_CenteredBreast4",
    "Bukkake_CenteredBreast5",
    "Bukkake_CenteredBreast6",
    "Bukkake_CenteredBreast7",
    "Bukkake_CenteredBreast8",
    "Bukkake_CenteredBreast9",
    "Bukkake_CenteredBreast10",
    "Bukkake_CenteredBreast11",
    "Bukkake_CenteredBreast12",
    "Bukkake_CenteredBreast13",
    "Bukkake_CenteredBreast14",
    "Bukkake_CenteredBreast15",
    "Bukkake_CenteredBreast16",
    "Bukkake_CenteredBreast17",
    "Bukkake_CenteredBreast18",
    "Bukkake_CenteredBreast19",
    "Bukkake_CenteredBreast20",
    "Bukkake_CenteredButt1",
    "Bukkake_CenteredButt2",
    "Bukkake_CenteredButt3",
    "Bukkake_CenteredButt4",
    "Bukkake_CenteredButt5",
    "Bukkake_CenteredButt6",
    "Bukkake_CenteredButt7",
    "Bukkake_CenteredButt8",
    "Bukkake_CenteredButt9",
    "Bukkake_CenteredButt10",
    "Bukkake_CenteredButt11",
    "Bukkake_CenteredButt12",
    "Bukkake_CenteredButt13",
    "Bukkake_CenteredButt14",
    "Bukkake_CenteredButt15",
    "Bukkake_CenteredButt16",
    "Bukkake_CenteredButt17",
    "Bukkake_CenteredButt18",
    "Bukkake_CenteredButt19",
    "Bukkake_CenteredButt20",
    "Bukkake_CenteredMouth1",
    "Bukkake_CenteredMouth2",
    "Bukkake_CenteredMouth3",
    "Bukkake_CenteredMouth4",
    "Bukkake_CenteredMouth5",
    "Bukkake_CenteredMouth6",
    "Bukkake_CenteredMouth7",
    "Bukkake_CenteredMouth8",
    "Bukkake_CenteredMouth9",
    "Bukkake_CenteredMouth10",
    "Bukkake_CenteredMouth11",
    "Bukkake_CenteredMouth12",
    "Bukkake_CenteredMouth13",
    "Bukkake_CenteredMouth14",
    "Bukkake_CenteredMouth15",
    "Bukkake_CenteredMouth16",
    "Bukkake_CenteredMouth17",
    "Bukkake_CenteredMouth18",
    "Bukkake_CenteredMouth19",
    "Bukkake_CenteredMouth20",
    "Bukkake_CenteredPussy1",
    "Bukkake_CenteredPussy2",
    "Bukkake_CenteredPussy3",
    "Bukkake_CenteredPussy4",
    "Bukkake_CenteredPussy5",
    "Bukkake_CenteredPussy6",
    "Bukkake_CenteredPussy7",
    "Bukkake_CenteredPussy8",
    "Bukkake_CenteredPussy9",
    "Bukkake_CenteredPussy10",
    "Bukkake_CenteredPussy11",
    "Bukkake_CenteredPussy12",
    "Bukkake_CenteredPussy13",
    "Bukkake_CenteredPussy14",
    "Bukkake_CenteredPussy15",
    "Bukkake_CenteredPussy16",
    "Bukkake_CenteredPussy17",
    "Bukkake_CenteredPussy18",
    "Bukkake_CenteredPussy19",
    "Bukkake_CenteredPussy20",
    "Bukkake_FullBack1",
    "Bukkake_FullBack2",
    "Bukkake_FullBack3",
    "Bukkake_FullBack4",
    "Bukkake_FullBack5",
    "Bukkake_FullBack6",
    "Bukkake_FullBack7",
    "Bukkake_FullBack8",
    "Bukkake_FullBack9",
    "Bukkake_FullBack10",
    "Bukkake_FullBack11",
    "Bukkake_FullBack12",
    "Bukkake_FullBack13",
    "Bukkake_FullBack14",
    "Bukkake_FullBack15",
    "Bukkake_FullBack16",
    "Bukkake_FullBack17",
    "Bukkake_FullBack18",
    "Bukkake_FullBack19",
    "Bukkake_FullBack20",
    "Bukkake_FullChest1",
    "Bukkake_FullChest2",
    "Bukkake_FullChest3",
    "Bukkake_FullChest4",
    "Bukkake_FullChest5",
    "Bukkake_FullChest6",
    "Bukkake_FullChest7",
    "Bukkake_FullChest8",
    "Bukkake_FullChest9",
    "Bukkake_FullChest10",
    "Bukkake_FullChest11",
    "Bukkake_FullChest12",
    "Bukkake_FullChest13",
    "Bukkake_FullChest14",
    "Bukkake_FullChest15",
    "Bukkake_FullChest16",
    "Bukkake_FullChest17",
    "Bukkake_FullChest18",
    "Bukkake_FullChest19",
    "Bukkake_FullChest20",
    "Bukkake_FullFace1",
    "Bukkake_FullFace2",
    "Bukkake_FullFace3",
    "Bukkake_FullFace4",
    "Bukkake_FullFace5",
    "Bukkake_FullFace6",
    "Bukkake_FullFace7",
    "Bukkake_FullFace8",
    "Bukkake_FullFace9",
    "Bukkake_FullFace10",
    "Bukkake_FullFace11",
    "Bukkake_FullFace12",
    "Bukkake_FullFace13",
    "Bukkake_FullFace14",
    "Bukkake_FullFace15",
    "Bukkake_FullFace16",
    "Bukkake_FullFace17",
    "Bukkake_FullFace18",
    "Bukkake_FullFace19",
    "Bukkake_FullFace20",
    "Bukkake_Miscellaneous1",
    "Bukkake_Miscellaneous2",
    "Bukkake_Miscellaneous3",
    "Bukkake_Miscellaneous4",
    "Bukkake_Miscellaneous5",
    "Bukkake_Miscellaneous6",
    "Bukkake_Miscellaneous7",
    "Bukkake_Miscellaneous8",
    "Bukkake_Miscellaneous9",
    "Bukkake_Miscellaneous10",
    "Bukkake_Miscellaneous11",
    "Bukkake_Miscellaneous12",
    "Bukkake_Miscellaneous13",
    "Bukkake_Miscellaneous14",
    "Bukkake_Miscellaneous15",
    "Bukkake_Miscellaneous16",
    "Bukkake_Miscellaneous17",
    "Bukkake_Miscellaneous18",
    "Bukkake_Miscellaneous19",
    "Bukkake_Miscellaneous20",
    "Bukkake_UpperLegs1",
    "Bukkake_UpperLegs2",
    "Bukkake_UpperLegs3",
    "Bukkake_UpperLegs4",
    "Bukkake_UpperLegs5",
    "Bukkake_UpperLegs6",
    "Bukkake_UpperLegs7",
    "Bukkake_UpperLegs8",
    "Bukkake_UpperLegs9",
    "Bukkake_UpperLegs10",
    "Bukkake_UpperLegs11",
    "Bukkake_UpperLegs12",
    "Bukkake_UpperLegs13",
    "Bukkake_UpperLegs14",
    "Bukkake_UpperLegs15",
    "Bukkake_UpperLegs16",
    "Bukkake_UpperLegs17",
    "Bukkake_UpperLegs18",
    "Bukkake_UpperLegs19",
    "Bukkake_UpperLegs20",
    "Bukkake_UpperThigh1",
    "Bukkake_UpperThigh2",
    "Bukkake_UpperThigh3",
    "Bukkake_UpperThigh4",
    "Bukkake_UpperThigh5",
    "Bukkake_UpperThigh6",
    "Bukkake_UpperThigh7",
    "Bukkake_UpperThigh8",
    "Bukkake_UpperThigh9",
    "Bukkake_UpperThigh10",
    "Bukkake_UpperThigh11",
    "Bukkake_UpperThigh12",
    "Bukkake_UpperThigh13",
    "Bukkake_UpperThigh14",
    "Bukkake_UpperThigh15",
    "Bukkake_UpperThigh16",
    "Bukkake_UpperThigh17",
    "Bukkake_UpperThigh18",
    "Bukkake_UpperThigh19",
    "Bukkake_UpperThigh20",
}

local function namespacedId(id)
    id = tostring(id or ""):gsub("%s+", "")
    return "wolfbondintimacy:" .. string.lower(id)
end

local function getRegisteredLocation(id)
    if Regs and Regs.LegacyOverlayLocations then
        if Regs.LegacyOverlayLocations[id] then
            return Regs.LegacyOverlayLocations[id]
        end
        local fullId = (Regs.LegacyOverlayNamespacedIds and Regs.LegacyOverlayNamespacedIds[id]) or namespacedId(id)
        if Regs.LegacyOverlayLocations[fullId] then
            return Regs.LegacyOverlayLocations[fullId]
        end
    end

    -- Fallback for unusual load orders. Always use our mod namespace; B42 rejects base: for mod-added locations.
    local fullId = namespacedId(id)
    local ok, location = pcall(function() return ItemBodyLocation.register(fullId) end)
    if ok and location then
        WolfBondIntimacyRegistries = WolfBondIntimacyRegistries or {}
        WolfBondIntimacyRegistries.LegacyOverlayLocations = WolfBondIntimacyRegistries.LegacyOverlayLocations or {}
        WolfBondIntimacyRegistries.LegacyOverlayNamespacedIds = WolfBondIntimacyRegistries.LegacyOverlayNamespacedIds or {}
        WolfBondIntimacyRegistries.LegacyOverlayLocations[id] = location
        WolfBondIntimacyRegistries.LegacyOverlayLocations[fullId] = location
        WolfBondIntimacyRegistries.LegacyOverlayNamespacedIds[id] = fullId
        return location
    end
    return nil
end

local function registerLocations()
    local group = BodyLocations and BodyLocations.getGroup and BodyLocations.getGroup('Human')
    if not group then
        print('[WolfBondIntimacy] Human BodyLocations group unavailable; scene overlays skipped.')
        return
    end

    local registered = 0
    for _, id in ipairs(overlayIds) do
        local location = getRegisteredLocation(id)
        if location then
            local ok = pcall(function() group:getOrCreateLocation(location) end)
            if ok then registered = registered + 1 end
        end
    end

    print('[WolfBondIntimacy] scene overlay body locations registered=' .. tostring(registered))
end

if Events and Events.OnGameBoot then Events.OnGameBoot.Add(registerLocations) else registerLocations() end
