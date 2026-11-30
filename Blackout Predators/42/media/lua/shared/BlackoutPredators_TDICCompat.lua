-- The Darkness Is Coming 2: optionally keep volatiles to its darkness event only.
local BP = BlackoutPredators
if not BP or type(BP.IsNight) ~= "function" then return end
if not getActivatedMods():contains("TheDarknessIsComing2") then return end

local baseIsNight = BP.IsNight
local clientState

local function eventPhase()
    if isClient() then
        if clientState == nil then
            local ok, m = pcall(require, "TDIC_MainClient")
            clientState = ok and type(m) == "table" and m.clientState or false
        end
        return clientState and clientState.EventPhase
    end
    local md = ModData.get("TDIC_Main")
    return md and md.EventPhase
end

function BP.IsNight()
    local sandbox = SandboxVars and SandboxVars.BlackoutPredators
    if sandbox and sandbox.DarknessEventOnly == true then
        return eventPhase() == "Active"
    end
    return baseIsNight()
end
