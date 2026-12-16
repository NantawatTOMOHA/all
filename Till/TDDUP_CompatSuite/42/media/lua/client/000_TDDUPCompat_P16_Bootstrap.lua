-- B42.23 compatibility test bootstrap.
-- Each integration is isolated so a missing optional provider cannot abort startup.
local report = (TDDUP and TDDUP.Console and TDDUP.Console.originalPrint) or print
local VERSION = "0.16.22"
report("[CompatSuite " .. VERSION .. "] BOOTSTRAP START")

local function loadModule(name, required)
    local ok, err = pcall(require, name)
    if not ok then
        report("[CompatSuite " .. VERSION .. "] MODULE FAILED: " .. name
            .. " required=" .. tostring(required == true) .. ": " .. tostring(err))
        return false
    end
    report("[CompatSuite " .. VERSION .. "] MODULE READY: " .. name
        .. " required=" .. tostring(required == true))
    return true
end

loadModule("TDDUPCompat/05_NPCProtection", true)
loadModule("TDDUPCompat/90_Menu", true)
loadModule("TDDUPCompat/85_RVInterior", false)
loadModule("TDDUPCompat/86_LivingWorldDialogue", false)
loadModule("TDDUPCompat/87_CivilianLife", false)
loadModule("TDDUPCompat/88_LivingWorldSocial", false)
loadModule("TDDUPCompat/89_LivingWorldContinuity", false)

local function verify()
    local wheel = WolfCompanion and WolfCompanion.CommandWheel or nil
    local zb = rawget(_G, "ZombieBuddy")
    local zbVersion = "missing"
    local zbStatus = "unavailable"
    if zb and type(zb.getVersion) == "function" then
        local ok, value = pcall(zb.getVersion)
        if ok then zbVersion = tostring(value) else zbVersion = "error:" .. tostring(value) end
    end
    -- ZombieBuddy 2.3.4 source exposes getActiveJavaMods(), not the newer
    -- getJavaModStatus() name found in some API documentation.
    if zb and type(zb.getActiveJavaMods) == "function" then
        local ok, active = pcall(zb.getActiveJavaMods)
        if ok and active then
            local entry = active["TDDUP_CompatSuite"]
            if entry then
                zbStatus = "loaded=true,jar=" .. tostring(entry.jarPath)
            else
                zbStatus = "loaded=false"
                report("[CompatSuite " .. VERSION .. "] WARNING: TDDUP Java bridge is not in ZombieBuddy active mods")
            end
        elseif ok then
            zbStatus = "active-list-unavailable"
        else
            zbStatus = "error:" .. tostring(active)
        end
    end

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
    report("[CompatSuite " .. VERSION .. "] ZOMBIEBUDDY version=" .. zbVersion
        .. " javaStatus=" .. zbStatus)

    local e = WolfBond and WolfBond.DialogueExtension
    report("[CompatSuite " .. VERSION .. "] PROVIDERS"
        .. " livingWorld=" .. tostring(e and e.livingWorldInstalled == true)
        .. " civilian=" .. tostring(e and e.civilianInstalled == true)
        .. " BTF=" .. tostring(BTF ~= nil))
end

if Events and Events.OnGameStart then
    Events.OnGameStart.Add(verify)
end
