-- WolfBond Pregnancy unified read-only state bridge
-- Lets PregnancyCore, FeatureBridge, PrivatePlatform, MorphBridge, BabyCare, and
-- the Family State Hub agree on "what pregnancy state do we see?" without
-- changing authority or forcing birth.

require "WolfBondPregnancyCore/WBPregnancyCore"

WolfBondPregnancyCore.UnifiedState = WolfBondPregnancyCore.UnifiedState or {}
local U = WolfBondPregnancyCore.UnifiedState
U.version = "v0.2b-hf67a-female-only-readonly-state"

local function md(actor)
    if actor and actor.getModData then return actor:getModData() end
    return nil
end

local function isFemaleCarrier(actor)
    if not actor then return false end
    if WolfBondPregnancyCore and WolfBondPregnancyCore.IsFemaleCarrier then
        local ok, value = pcall(function() return WolfBondPregnancyCore.IsFemaleCarrier(actor) end)
        if ok then return value == true end
    end
    if actor.isFemale then
        local ok, value = pcall(function() return actor:isFemale() end)
        if ok and value ~= nil then return value == true end
    end
    if actor.getDescriptor then
        local ok, desc = pcall(function() return actor:getDescriptor() end)
        if ok and desc and desc.isFemale then
            local ok2, value = pcall(function() return desc:isFemale() end)
            if ok2 and value ~= nil then return value == true end
        end
    end
    return false
end

local function round2(n)
    n = tonumber(n) or 0
    return math.floor(n * 100 + 0.5) / 100
end

local function clamp(n, lo, hi)
    n = tonumber(n) or lo
    if n < lo then return lo end
    if n > hi then return hi end
    return n
end

local function nowHours()
    if getGameTime then
        local gt = getGameTime()
        if gt and gt.getWorldAgeHours then
            local ok, h = pcall(function() return gt:getWorldAgeHours() end)
            if ok and tonumber(h) then return tonumber(h) end
        end
    end
    if getGametimeTimestamp then
        local ok, h = pcall(getGametimeTimestamp)
        if ok and tonumber(h) then return tonumber(h) / 3600.0 end
    end
    return 0
end

local function timedCoreProgress(core)
    if type(core) ~= "table" or core.active ~= true then return nil end
    local started = tonumber(core.startedWorldAgeHours)
    local gestation = tonumber(core.gestationHours)
    if not started or not gestation or gestation <= 0 then return nil end
    return clamp((nowHours() - started) / gestation, 0, 1)
end

local function shallow(src)
    if type(src) ~= "table" then return nil end
    local out, count = {}, 0
    for k, v in pairs(src) do
        count = count + 1
        if count > 48 then out.__truncated = true; break end
        local tv = type(v)
        if tv == "number" or tv == "string" or tv == "boolean" then out[k] = v end
    end
    return out
end

function U.Get(actor)
    local d = md(actor)
    if not d then return nil end

    if isFemaleCarrier(actor) ~= true then
        return {
            version = U.version,
            active = false,
            source = "female_only_guard",
            month = nil,
            trimester = nil,
            progress01 = 0,
            stage = "none",
            laborPending = false,
            postpartum = false,
            postpartumDay = 0,
            birthCompleted = false,
            cyclePhase = "none",
            ovulationWindow = false,
            redPhase = false,
            redDaysLeak = false,
            conceptionBucket = nil,
            inseminationPayload = false,
            babyCareHandoffReady = false,
            lactationActive = false,
            lactationLevel = 0,
            lactationMilkAmount = 0,
            lactationCapacityUnits = 0,
            lactationBottleUnits = 0,
            lactationEngorgementPercent = 0,
            lactationAidActive = false,
            core = shallow(d.WolfBondPregnancyState or {}),
            private = shallow(d.WolfBondPrivatePregnancy or {}),
            feature = shallow(d.WolfBondPregnancyFeatureBridge or {}),
            morph = shallow(d.WolfBondPregnancyMorphBridge or d.WolfBondPregnancyMorph or {}),
        }
    end

    local core = d.WolfBondPregnancyState or {}
    local private = d.WolfBondPrivatePregnancy or {}
    local feature = d.WolfBondPregnancyFeatureBridge or {}
    local morph = d.WolfBondPregnancyMorphBridge or d.WolfBondPregnancyMorph or {}
    local lactation = d.WolfBondLactationState or {}

    local active = core.active == true or private.pregnant == true or feature.pregnant == true
    local source = nil
    if feature.pregnant == true or feature.postpartum == true or feature.birthCompleted == true then
        source = "PregnancyFeatureBridge"
    elseif core.active == true or core.postpartum == true then
        source = "PregnancyCore"
    elseif private.pregnant == true or private.stage == "born" then
        source = "PrivatePlatform"
    end

    local featureProgress = tonumber(feature.progress01)
    local coreProgress = tonumber(core.progress)
    local clockProgress = timedCoreProgress(core)
    local progress = featureProgress or coreProgress or 0
    if clockProgress and clockProgress > progress then progress = clockProgress end
    local month = tonumber(feature.month or nil)
    if (not month or (clockProgress and clockProgress > (featureProgress or 0))) and progress > 0 then
        month = clamp(math.floor(progress * 9) + 1, 1, 9)
    end

    local trimester = tonumber(core.trimester or nil)
    if not trimester and month then
        if month >= 7 then trimester = 3 elseif month >= 4 then trimester = 2 else trimester = 1 end
    end

    local clockLabor = clockProgress ~= nil and clockProgress >= 1
    local stage = (feature.laborPending or clockLabor) and "labor"
        or feature.postpartum and "postpartum"
        or private.stage
        or (core.inLabor and "labor")
        or (active and ("trimester_" .. tostring(trimester or "?")) or "none")

    return {
        version = U.version,
        active = active,
        source = source,
        month = month,
        trimester = trimester,
        progress01 = round2(progress),
        stage = stage,
        laborPending = feature.laborPending == true or core.inLabor == true or private.birthPending == true or clockLabor == true,
        postpartum = feature.postpartum == true or core.postpartum == true or private.stage == "born",
        postpartumDay = tonumber(feature.postpartumDay or 0) or 0,
        birthCompleted = feature.birthCompleted == true or private.stage == "born" or core.lastBirthSucceeded == true,
        cyclePhase = private.cyclePhase or d.WolfBondRedDaysPhase or "none",
        ovulationWindow = private.ovulationWindow == true or d.WolfBondRedDaysOvulating == true or d.WolfBondOvulationWindow == true,
        redPhase = private.redPhase == true or d.WolfBondRedDayActive == true or d.RedDaysActive == true,
        redDaysLeak = private.redDaysLeak == true or d.WolfBondRedDaysLeak == true,
        conceptionBucket = private.bucket,
        inseminationPayload = private.inseminationPayload == true,
        babyCareHandoffReady = feature.babyCareHandoffReady == true or private.birthNeedsBabyCareHandoff == true,
        lactationActive = lactation.active == true,
        lactationLevel = tonumber(lactation.level or lactation.milkAmount or 0) or 0,
        lactationMilkAmount = tonumber(lactation.milkAmount or 0) or 0,
        lactationCapacityUnits = tonumber(lactation.capacityUnits or 0) or 0,
        lactationBottleUnits = tonumber(lactation.bottleUnits or 0) or 0,
        lactationEngorgementPercent = tonumber(lactation.engorgementPercent or 0) or 0,
        lactationAidActive = (tonumber((d.WolfBondPrivateLactationAidUntilHour or 0)) or 0) > ((getGameTime and getGameTime():getWorldAgeHours()) or 0),
        core = shallow(core),
        private = shallow(private),
        feature = shallow(feature),
        morph = shallow(morph),
    }
end

function U.Write(actor)
    local data = U.Get(actor)
    local d = md(actor)
    if d then d.WolfBondPregnancyUnifiedState = data end
    return data
end

WolfBondPregnancyCore.GetUnifiedState = U.Get
WolfBondPregnancyCore.WriteUnifiedState = U.Write

print("[WolfBondPregnancyCore] unified read-only pregnancy state bridge loaded " .. tostring(U.version))
return U
