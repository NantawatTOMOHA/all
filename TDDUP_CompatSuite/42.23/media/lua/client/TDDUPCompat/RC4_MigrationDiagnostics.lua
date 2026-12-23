-- 42.23 release: read-only availability test; never creates characters, items, or modifies saves.
require "TDDUPCompat/00_Core"
local C = TDDUPCompat
if C.RC4MigrationDiagnostics then return end
local D = {}; C.RC4MigrationDiagnostics = D
local function log(message) C.trace("RC4 MIGRATION "..message) end
function D.run()
    local counts = {PASS=0, FAIL=0, SKIP=0}
    local function check(name, status, detail)
        counts[status] = counts[status]+1
        log(status.." "..name..": "..detail)
    end
    local function available(name, value)
        check(name, value and "PASS" or "FAIL", value and "interface present" or "interface missing")
    end
    available("core dependency", WolfBond and WolfBond.BondIdentity)
    available("NPC protection", C.NPCProtection and type(C.NPCProtection.protected)=="function")
    available("care lane", C.CareCycle and type(C.CareCycle.begin)=="function")
    available("childcare diagnostics", C.ChildCareDiagnostics and type(C.ChildCareDiagnostics.start)=="function")
    available("radial API", ISRadialMenu and type(ISRadialMenu.addSlice)=="function")
    if not C.isSP() then
        check("Java contact bridge", "SKIP", "singleplayer only")
    elseif C.RC4ContactReady == true then
        check("Java contact bridge", "PASS", "Lua binding and startup clear succeeded; collision behavior untested")
    else
        check("Java contact bridge", "SKIP", "optional Java binding not ready; verify ZombieBuddy and loader log")
    end
    if C.hasMod("Theodore") then
        available("Theodore bridge", Theodore and C.TheodoreCareAdapter)
    else check("Theodore bridge", "SKIP", "provider absent") end
    if C.hasMod("PlayerGreetings") then
        available("Greetings provider", PlayerGreetings and PlayerGreetings.KINDS)
    else check("Greetings provider", "SKIP", "provider absent") end
    log("SUMMARY availability-only pass="..counts.PASS.." fail="..counts.FAIL.." skip="..counts.SKIP)
    return counts
end
function TDDUP_Compat_RC4_TestMigration() return D.run() end
if Events and Events.OnFillWorldObjectContextMenu then
    Events.OnFillWorldObjectContextMenu.Add(function(player,context,objects,test)
        if test or not C.isSP() or type(getDebug)~="function" or not getDebug() then return end
        context:addOption("Activate Test Build (Compat RC4)",nil,D.run)
    end)
end
