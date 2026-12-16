require "WolfBondRelationship/WBR_Config"

local WBR = WolfBondRelationship
WBR.RedDaysBridge = WBR.RedDaysBridge or {}

local Bridge = WBR.RedDaysBridge
Bridge.VERSION = "v0.6-reddays-rd-cycle-manager-schema"

local function safe(fn, default)
    local ok, result = pcall(fn)
    if ok and result ~= nil then return result end
    return default
end

local function asNumber(v, fallback)
    fallback = fallback or 0
    if v == nil then return fallback end
    if type(v) == "number" then return v end
    local ok, n = pcall(function() return tonumber(tostring(v)) end)
    if ok and n ~= nil then return n end
    return fallback
end

local function md(character)
    if character and character.getModData then
        local ok, data = pcall(function() return character:getModData() end)
        if ok then return data end
    end
    return nil
end

local function activated(id)
    if not id or not getActivatedMods then return false end
    local mods = getActivatedMods()
    if not mods or not mods.contains then return false end
    local ok, active = pcall(function() return mods:contains(id) end)
    return ok and active == true
end

local function getCycleManager()
    if RD_CycleManager ~= nil then return RD_CycleManager, "RD_CycleManager" end
    if RDCycleManager ~= nil then return RDCycleManager, "RDCycleManager" end
    if CycleManager ~= nil then return CycleManager, "CycleManager" end
    return nil, "none"
end

function Bridge.IsLoaded()
    if WBR.Config.RedDays and WBR.Config.RedDays.Enabled == false then return false end
    if getCycleManager() ~= nil then return true end
    if RD_modData ~= nil or RD_zapi ~= nil then return true end
    local known = { "3516166810", "RedDays", "Red Days" }
    for i=1,#known do
        if activated(known[i]) then return true end
    end
    return false
end

local function getCharacterCycleData(character)
    local data = md(character)

    -- Red Days v42.13 writes current player data into player:getModData().ICdata.
    if data and data.ICdata then return data.ICdata, "playerModData.ICdata" end
    if data and data.RedDays and data.RedDays.ICdata then return data.RedDays.ICdata, "playerModData.RedDays.ICdata" end
    if data and data.RedDaysCycle then return data.RedDaysCycle, "playerModData.RedDaysCycle" end

    -- Red Days v42.13 also keeps RD_modData as a global pointing at player modData.
    if getPlayer and character == getPlayer() and RD_modData and RD_modData.ICdata then return RD_modData.ICdata, "RD_modData.ICdata" end

    -- Backward compatibility for older builds or local test branches.
    if getPlayer and character == getPlayer() and modData and modData.ICdata then return modData.ICdata, "modData.ICdata" end

    if getPlayer and character == getPlayer() and RD_zapi and RD_zapi.getModData then
        local zdata = safe(function() return RD_zapi.getModData() end, nil)
        if zdata and zdata.ICdata then return zdata.ICdata, "RD_zapi.getModData().ICdata" end
    end

    return nil, "none"
end

local function applyPhaseBooleans(status)
    local phase = tostring(status.phase or "none")
    local lower = string.lower(phase)
    status.redPhase = lower == "redphase" or lower == "period" or lower == "menstruation" or string.find(lower, "red", 1, true) ~= nil
    status.ovulating = lower == "ovulationphase" or lower == "ovulation" or string.find(lower, "ovulat", 1, true) ~= nil
    status.follicularPhase = lower == "follicularphase" or string.find(lower, "follicular", 1, true) ~= nil
    status.lutealPhase = lower == "lutealphase" or string.find(lower, "luteal", 1, true) ~= nil
end

function Bridge.ExportToModData(character, status)
    local data = md(character)
    if not data or type(status) ~= "table" then return false end
    applyPhaseBooleans(status)

    data.WolfBondRedDaysLoaded = status.loaded == true
    data.WolfBondRedDaysPhase = tostring(status.phase or "none")
    data.WolfBondRedDaysPhaseSource = tostring(status.source or "")
    data.WolfBondRedDayActive = status.redPhase == true
    data.RedDaysActive = status.redPhase == true
    data.WolfBondRedDaysActive = status.redPhase == true
    data.WolfBondRedDaysOvulating = status.ovulating == true
    data.WolfBondOvulationWindow = status.ovulating == true
    data.WolfBondRedDaysFollicular = status.follicularPhase == true
    data.WolfBondRedDaysLuteal = status.lutealPhase == true
    data.WolfBondRedDaysLeak = status.leak == true
    data.WolfBondRedDaysLeakLevel = asNumber(status.leakLevel, 0.42)
    data.WolfBondRedDaysPMSSeverity = asNumber(status.pmsSeverity, 0)
    data.WolfBondRedDaysMultiplier = asNumber(status.multiplier, 1.0)
    data.WolfBondRedDaysLastNote = tostring(status.note or "")
    return true
end

local function managerPhase(manager, cycle)
    if not manager or not cycle then return nil end
    local data = safe(function()
        if manager.getPhaseStatus then return manager.getPhaseStatus(cycle) end
        return nil
    end, nil)
    if type(data) == "table" and data.phase then return data.phase, data end
    local phase = safe(function()
        if manager.getCurrentCyclePhase then return manager.getCurrentCyclePhase(cycle) end
        return nil
    end, nil)
    return phase, data
end

function Bridge.GetStatus(character)
    local status = {
        loaded = Bridge.IsLoaded(),
        phase = "none",
        pmsSeverity = 0,
        leak = false,
        leakLevel = 0.42,
        multiplier = 1.0,
        redPhase = false,
        ovulating = false,
        follicularPhase = false,
        lutealPhase = false,
        source = "none",
        note = "Red Days inactive",
    }

    if not status.loaded or not character then
        Bridge.ExportToModData(character, status)
        return status
    end

    if WBR.Config.RedDays.ApplyOnlyToFemalesUnlessRedDaysAffectsAllGenders then
        local affectsAll = SandboxVars and SandboxVars.RedDays and SandboxVars.RedDays.affectsAllGenders
        if not affectsAll and character.isFemale and not character:isFemale() then
            status.note = "Red Days loaded, character not affected"
            Bridge.ExportToModData(character, status)
            return status
        end
    end

    local ic, source = getCharacterCycleData(character)
    local cycle = ic and (ic.currentCycle or ic.cycle or ic.CurrentCycle) or nil
    if not cycle then
        status.note = "Red Days loaded, no cycle data"
        status.source = source or "none"
        Bridge.ExportToModData(character, status)
        return status
    end

    local manager, managerName = getCycleManager()
    local phase = nil
    local phaseData = nil
    if manager then
        phase, phaseData = managerPhase(manager, cycle)
    end

    if not phase and type(cycle) == "table" then
        phase = cycle.current_phase or cycle.phase or cycle.currentPhase or cycle.Phase
    end

    local severity = safe(function()
        if manager and manager.getPMSseverity then return manager.getPMSseverity() end
        if ic and ic.PMSseverity then return ic.PMSseverity end
        if ic and ic.pmsSeverity then return ic.pmsSeverity end
        return 0
    end, 0)

    status.phase = tostring(phase or "unknown")
    status.pmsSeverity = asNumber(severity, 0)
    status.leakLevel = asNumber(ic.LeakLevel or ic.leakLevel, 0.42)
    status.leak = ic.LeakSwitchState == true or ic.leak == true or ic.leaking == true or status.leakLevel < 0.42
    status.source = tostring(source or "cycleData") .. "/" .. tostring(managerName or "noManager")
    status.note = "Red Days active"
    applyPhaseBooleans(status)

    if type(phaseData) == "table" then
        status.phasePercent = asNumber(phaseData.percent_complete, 0)
        status.phaseDaysRemaining = asNumber(phaseData.time_remaining, 0)
    end

    if status.redPhase then
        status.multiplier = status.multiplier * (tonumber(WBR.Config.RedDays.RedPhaseMultiplier) or 0.65)
    elseif status.ovulating then
        status.multiplier = status.multiplier + (tonumber(WBR.Config.RedDays.OvulationBonus) or 0.05)
    end

    if status.pmsSeverity > 0 then
        local penalty = (math.min(status.pmsSeverity, 100) / 100.0) * (tonumber(WBR.Config.RedDays.PMSMaxPenalty) or 0.15)
        status.multiplier = status.multiplier - penalty
    end

    if status.leak then
        status.multiplier = status.multiplier - (tonumber(WBR.Config.RedDays.LeakPenalty) or 0.20)
    end

    status.multiplier = WBR.Clamp(status.multiplier, 0.45, 1.10)
    Bridge.ExportToModData(character, status)
    return status
end

local tick = 0
local function onTenMinutes()
    if getPlayer then
        local ok, player = pcall(getPlayer)
        if ok and player then Bridge.GetStatus(player) end
    end
end

if Events and Events.EveryTenMinutes then Events.EveryTenMinutes.Add(onTenMinutes) end

print("[WolfBondRelationship] RedDays bridge loaded " .. tostring(Bridge.VERSION))
return Bridge
