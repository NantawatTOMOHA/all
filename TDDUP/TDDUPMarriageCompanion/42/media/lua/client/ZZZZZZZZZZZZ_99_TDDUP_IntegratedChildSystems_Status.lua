-- HF67G3L11 integrated child-system consolidation status.
local function _active(id)
    if not getActivatedMods then return false end
    local ok, mods = pcall(getActivatedMods)
    if not ok or not mods or not mods.contains then return false end
    local ok2, has = pcall(function() return mods:contains(id) end)
    return ok2 and has == true
end

function TDDUP_IntegratedChildSystems_Status()
    local standalones = {
        TDDUPGrowthMorph = _active("TDDUPGrowthMorph"),
        TDDUPChildLocomotion = _active("TDDUPChildLocomotion"),
        TDDUPDialogueFloatFix = _active("TDDUPDialogueFloatFix"),
        TDDUPModelBridge = _active("TDDUPModelBridge"),
    }

    local backendAvailable, backendStatus = false, "adapter missing"
    if TDDUPModelBridge and type(TDDUPModelBridge.Available) == "function" then
        backendAvailable, backendStatus = TDDUPModelBridge.Available()
    end

    print("[TDDUP HF67G3L11] INTEGRATED STATUS"
        .. " growth=" .. tostring(TDDUPMorph and TDDUPMorph.VERSION or "missing")
        .. " locomotion=" .. tostring(TDDUPChildLocomotion and TDDUPChildLocomotion.VERSION or "missing")
        .. " modelBridge=" .. tostring(TDDUPModelBridge and TDDUPModelBridge.VERSION or "missing")
        .. " javaBackend=" .. tostring(backendAvailable)
        .. " dialogueFloat=source-fixed childPortrait=three-role childHousehold=true childFacialHairMinAge=14 childPortraitNameFix=true childRetention=true javaNumberSafe=true socialProgression=true childZombieAvoidance=true relaxHomeDefense=true"
        .. " standaloneGrowth=" .. tostring(standalones.TDDUPGrowthMorph)
        .. " standaloneLocomotion=" .. tostring(standalones.TDDUPChildLocomotion)
        .. " standaloneFloatFix=" .. tostring(standalones.TDDUPDialogueFloatFix)
        .. " standaloneModelBridge=" .. tostring(standalones.TDDUPModelBridge)
        .. " backendStatus=" .. tostring(backendStatus))

    return {
        growth = TDDUPMorph and TDDUPMorph.VERSION or nil,
        locomotion = TDDUPChildLocomotion and TDDUPChildLocomotion.VERSION or nil,
        modelBridge = TDDUPModelBridge and TDDUPModelBridge.VERSION or nil,
        javaBackend = backendAvailable,
        javaStatus = backendStatus,
        dialogueFloatIntegrated = true,
        standalone = standalones,
    }
end

if Events and Events.OnGameStart then
    Events.OnGameStart.Add(function()
        local s = TDDUP_IntegratedChildSystems_Status()
        local duplicate = s and s.standalone and (
            s.standalone.TDDUPGrowthMorph
            or s.standalone.TDDUPChildLocomotion
            or s.standalone.TDDUPDialogueFloatFix
            or s.standalone.TDDUPModelBridge
        )
        if duplicate then
            print("[TDDUP HF67G3L11] WARNING: standalone child-support modules are still enabled."
                .. " Disable/delete them; these systems are now built into TDDUPMarriageCompanion.")
        end
    end)
end

print("[TDDUP HF67G3L11] integrated child systems loaded"
    .. " GrowthMorph=M2.7"
    .. " ChildLocomotion=M5"
    .. " ModelBridge=M2"
    .. " DialogueFloat=source-fix ChildHousehold=HF67G3L11")
