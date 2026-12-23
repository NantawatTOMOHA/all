WolfBondRelationship = WolfBondRelationship or {}
WolfBondRelationship.OptionalModBridge = WolfBondRelationship.OptionalModBridge or {}
local O = WolfBondRelationship.OptionalModBridge

function O.IsModActive(id)
    if not id then return false end
    if getActivatedMods then
        local ok, mods = pcall(getActivatedMods)
        if ok and mods then
            for i = 0, mods:size() - 1 do
                if tostring(mods:get(i)) == tostring(id) then return true end
            end
        end
    end
    return false
end

function O.Status()
    return { loaded = true, version = "TDDUPMoodArcIntegration-v0.1", safe = true }
end

return O
