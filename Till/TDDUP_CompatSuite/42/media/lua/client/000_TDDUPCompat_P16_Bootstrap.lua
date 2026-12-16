-- B42.23-safe bootstrap for the optional compatibility suite.
-- Keep each integration isolated: one missing external API must not prevent
-- unrelated adapters from loading.
local report = (TDDUP and TDDUP.Console and TDDUP.Console.originalPrint) or print
local VERSION = "0.16.20"
report("[CompatSuite " .. VERSION .. "] BOOTSTRAP START")

local function loadModule(name, required)
    local ok, result = pcall(require, name)
    if not ok then
        report("[CompatSuite " .. VERSION .. "] MODULE FAILED: " .. name .. ": " .. tostring(result))
        return false
    end
    report("[CompatSuite " .. VERSION .. "] MODULE READY: " .. name)
    return true
end

-- Core protection and the interaction menu are the only required entry points.
-- NPC protection is isolated so its provider-specific hooks cannot abort startup.
loadModule("TDDUPCompat/05_NPCProtection", true)
loadModule("TDDUPCompat/90_Menu", true)

-- Optional bridges must never prevent the core suite from loading.
loadModule("TDDUPCompat/85_RVInterior", false)
loadModule("TDDUPCompat/86_LivingWorldDialogue", false)
loadModule("TDDUPCompat/87_CivilianLife", false)
loadModule("TDDUPCompat/88_LivingWorldSocial", false)
loadModule("TDDUPCompat/89_LivingWorldContinuity", false)

local function verify()
    local wheel = WolfCompanion and WolfCompanion.CommandWheel or nil
    report("[CompatSuite " .. VERSION .. "] VERIFY"
        .. " core=" .. tostring(TDDUPCompat ~= nil)
        .. " protection=" .. tostring(TDDUPCompat and TDDUPCompat.NPCProtection ~= nil)
        .. " menu=" .. tostring(TDDUPCompat and TDDUPCompat.__P7LoadedModules
            and TDDUPCompat.__P7LoadedModules["90_Menu"] == true)
        .. " wheel=" .. tostring(wheel and type(wheel.openFarm) == "function"
            and type(wheel.openHousehold) == "function")
        .. " modDataAPI=" .. tostring(type(ModData) == "table" and type(ModData.getOrCreate) == "function")
        .. " javaContactAPI=" .. tostring(type(TDDUPContactBegin) == "function"
            and type(TDDUPContactInclude) == "function"
            and type(TDDUPContactCommit) == "function"
            and type(TDDUPContactClear) == "function"))
    local e = WolfBond and WolfBond.DialogueExtension
    report("[CompatSuite " .. VERSION .. "] PROVIDERS"
        .. " livingWorld=" .. tostring(e and e.livingWorldInstalled == true)
        .. " civilian=" .. tostring(e and e.civilianInstalled == true)
        .. " BTF=" .. tostring(BTF ~= nil))
end

if Events and Events.OnGameStart then
    Events.OnGameStart.Add(verify)
end
