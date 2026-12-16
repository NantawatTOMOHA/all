-- Optional dialogue provider interface. Defaults preserve the standalone game.
WolfBond = WolfBond or {}
local E = WolfBond.DialogueExtension or {}
WolfBond.DialogueExtension = E
local defaults = {
    restrictLegacy=function() return false end,
    allowed=function() return true end,
    opening=function(scene) return scene end,
    candidates=function() return {} end,
    idleOptions=function(options) return options end,
    neighborhood=function() return nil end,
    excludeFromMemories=function() return false end,
    radioText=function(text) return text end,
    lockboxText=function() return nil end,
    memoryLines=function() return nil end,
    locationLines=function() return nil end,
    protectedActor=function(z)
        if not z then return false end
        local ok,dragged=pcall(function() return z:isReanimatedForGrappleOnly() end)
        if ok and dragged==true then return true end
        local g=TDDUPCompat and TDDUPCompat.NPCProtection
        local fn=g and (g.protected or g.isStayWithMe)
        if type(fn)=="function" then
            local success,protected=pcall(fn,z)
            return success and protected==true
        end
        return false
    end,
}
for k,v in pairs(defaults) do if E[k]==nil then E[k]=v end end
-- Shared read-only threat predicate for family and relationship state scans.
-- Resolve the optional provider dynamically, rather than capturing its default.
function E.isThreatActor(z)
    if not z then return false end
    local ok,dead=pcall(function() return z:isDead() end)
    if ok and dead==true then return false end
    local checked,dragged=pcall(function() return z:isReanimatedForGrappleOnly() end)
    if checked and dragged==true then return false end
    return not E.protectedActor(z)
end
E.interfaceVersion=1
local report=TDDUP and TDDUP.Console and TDDUP.Console.originalPrint or print
report("[TDDUP HF94 R5] Dialogue interface ready; unified family threat predicate")
return E

