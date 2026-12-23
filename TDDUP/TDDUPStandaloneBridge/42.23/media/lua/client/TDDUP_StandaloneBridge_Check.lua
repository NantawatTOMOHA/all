-- HF90 B42.22.2 release: bridge verification, not a readiness guarantee.
local PREFIX = "[TDDUP HF90 Bridge Check] "
local expected = "standalone"
local ticks = 0
local function check()
    ticks = ticks + 1
    if ticks < 120 then return end
    if Events and Events.OnTick then Events.OnTick.Remove(check) end
    local ready = type(_G.TDDUPCompanionJavaBridgeReady) == "function"
    local combat = type(_G.TDDUPCompanionCombatTick) == "function"
    local morph = type(_G.TDDUPRenderMorphAvailable) == "function"
    local build = "unknown"
    pcall(function() if getCore and getCore() and getCore():getVersion() then build = tostring(getCore():getVersion()) end end)
    print(PREFIX .. "mode="..expected.." build="..tostring(build).." javaReadyFunction="..tostring(ready).." combatFunction="..tostring(combat).." morphFunction="..tostring(morph))
    if not ready or not combat then
        print(PREFIX .. "Java bridge not yet usable; inspect Java startup and host selection before testing NPC actions")
    end
end
if Events and Events.OnTick then Events.OnTick.Add(check) end
