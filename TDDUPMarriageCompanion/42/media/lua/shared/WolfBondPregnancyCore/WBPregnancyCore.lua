-- WolfBondPregnancyCore v0.1 standalone
-- Profile/state core only. No third-party dependency.

WolfBondPregnancyCore = WolfBondPregnancyCore or {}
local P = WolfBondPregnancyCore
P.VERSION = "v0.1c-hf67a-female-carrier-invariant"

local function log(msg) print("[WolfBondPregnancyCore] " .. tostring(msg)) end

local function safe(fn, default)
    local ok, result = pcall(fn)
    if ok and result ~= nil then return result end
    return default
end

local function nowHours()
    if getGameTime then
        local gt = getGameTime()
        if gt and gt.getWorldAgeHours then
            return safe(function() return gt:getWorldAgeHours() end, 0) or 0
        end
    end
    if getGametimeTimestamp then return (safe(getGametimeTimestamp, 0) or 0) / 60.0 end
    return 0
end


local function configuredGestationHours()
    local ok, WBP = pcall(require, "WolfBondPrivatePlatform/WBP_Config")
    local cfg = ok and WBP and WBP.Config or (WolfBondPrivatePlatform and WolfBondPrivatePlatform.Config) or nil
    local days = cfg and tonumber(cfg.PregnancyDurationDays) or 90
    days = math.max(9, days or 90)
    return days * 24
end

local function md(actor)
    if actor and actor.getModData then return actor:getModData() end
    return nil
end

local function isFemaleCarrier(actor)
    if not actor then return false, "no actor" end
    if actor.isFemale then
        local ok, value = pcall(function() return actor:isFemale() end)
        if ok and value ~= nil then
            return value == true, value == true and "female" or "not female"
        end
    end
    if actor.getDescriptor then
        local ok, desc = pcall(function() return actor:getDescriptor() end)
        if ok and desc and desc.isFemale then
            local ok2, value = pcall(function() return desc:isFemale() end)
            if ok2 and value ~= nil then
                return value == true, value == true and "female descriptor" or "not female descriptor"
            end
        end
    end
    return false, "female sex could not be confirmed"
end

function P.IsFemaleCarrier(actor)
    return isFemaleCarrier(actor)
end

local function rejectNonFemale(actor, operation)
    local ok, why = isFemaleCarrier(actor)
    if ok then return false end
    local d = md(actor)
    if d then
        local core = d.WolfBondPregnancyState
        if core then
            core.active = false
            core.inLabor = false
            core.postpartum = false
            core.progress = 0
            core.trimester = nil
            core.source = "female_only_guard:" .. tostring(operation or "pregnancy")
        end
    end
    log("female-only pregnancy guard blocked " .. tostring(operation or "pregnancy") .. ": " .. tostring(why))
    return true, why
end

function P.GetState(actor)
    local d = md(actor)
    if not d then return nil end
    d.WolfBondPregnancyState = d.WolfBondPregnancyState or {}
    return d.WolfBondPregnancyState
end

function P.IsPregnant(actor)
    local female = isFemaleCarrier(actor)
    if female ~= true then return false end
    local s = P.GetState(actor)
    return s and s.active == true
end

function P.ForcePregnancy(actor, opts)
    opts = opts or {}
    local blocked, why = rejectNonFemale(actor, "ForcePregnancy")
    if blocked then return false, "female-only carrier: " .. tostring(why) end
    local s = P.GetState(actor)
    if not s then return false, "no modData" end
    s.active = true
    s.source = opts.source or "WolfBondPregnancyCore"
    s.startedWorldAgeHours = opts.startedWorldAgeHours or nowHours()
    s.gestationHours = opts.gestationHours or configuredGestationHours()
    s.progress = tonumber(opts.progress or s.progress or 0.01) or 0.01
    s.trimester = tonumber(opts.trimester or s.trimester or 1) or 1
    s.inLabor = false
    s.lastUpdateWorldAgeHours = nowHours()
    return true, "pregnancy forced"
end

function P.Advance(actor, hours)
    local blocked, why = rejectNonFemale(actor, "Advance")
    if blocked then return false, "female-only carrier: " .. tostring(why) end
    local s = P.GetState(actor)
    if not s or s.active ~= true then return false, "not pregnant" end
    local gestationHours = tonumber(s.gestationHours) or configuredGestationHours()
    local elapsed = math.max(0, (nowHours() - (tonumber(s.startedWorldAgeHours) or nowHours())) + (tonumber(hours) or 0))
    s.progress = math.min(1.0, elapsed / gestationHours)
    if s.progress >= 0.66 then s.trimester = 3 elseif s.progress >= 0.33 then s.trimester = 2 else s.trimester = 1 end
    s.inLabor = s.progress >= 1.0
    s.lastUpdateWorldAgeHours = nowHours()
    return true, "progress=" .. tostring(s.progress)
end

function P.TriggerBirth(actor, father, opts)
    opts = opts or {}
    local blocked, why = rejectNonFemale(actor, "TriggerBirth")
    if blocked then return false, "female-only carrier: " .. tostring(why) end
    local s = P.GetState(actor)
    local baby = nil
    if WolfBondBabyCare and WolfBondBabyCare.CreateNewborn then
        baby = safe(function()
            return WolfBondBabyCare.CreateNewborn(actor, father, {
                source = opts.source or "WolfBondPregnancyCore_birth",
                name = opts.name,
                gender = opts.gender,
                childId = opts.childId,
            })
        end, nil)
    end
    if s then
        s.active = false
        s.inLabor = false
        s.postpartum = true
        s.lastBirthWorldAgeHours = nowHours()
        s.lastBirthSucceeded = baby ~= nil
    end
    local d = md(actor)
    if d then
        d.WolfBondLactationState = d.WolfBondLactationState or {}
        local lact = d.WolfBondLactationState
        lact.active = true
        lact.postpartum = true
        lact.startedWorldAgeHours = lact.startedWorldAgeHours or nowHours()
        lact.lastBirthWorldAgeHours = nowHours()
        lact.capacityUnits = lact.capacityUnits or 5.0
        lact.bottleUnits = lact.bottleUnits or 1.0
        lact.milkAmount = math.max(tonumber(lact.milkAmount or 0) or 0, 1.5)
        lact.multiplier = math.max(tonumber(lact.multiplier or 0) or 0, 0.35)
        lact.expiresAtWorldAgeHours = math.max(tonumber(lact.expiresAtWorldAgeHours or 0) or 0, nowHours() + 240)
        lact.source = "PregnancyCore_birth"
    end
    if WolfBondPrivatePlatform and WolfBondPrivatePlatform.Lactation and WolfBondPrivatePlatform.Lactation.OnBirth then
        pcall(function() WolfBondPrivatePlatform.Lactation.OnBirth(actor, { source = "PregnancyCore_birth" }) end)
    end
    return baby ~= nil, baby or "BabyCare API not ready"
end

function P.OnConceptionSignal(payload)
    payload = payload or {}
    local actor = payload.receiver or payload.character or (getPlayer and getPlayer() or nil)
    if not actor then return false end
    local blocked, why = rejectNonFemale(actor, "OnConceptionSignal")
    if blocked then return false, "female-only carrier: " .. tostring(why) end
    local force = payload.forcePregnancy == true or payload.wolfBondRoll == 0
    if force then
        return P.ForcePregnancy(actor, { source = payload.source or "WolfBond_ConceptionSignal", progress = 0.01 })
    end
    local chance = tonumber(payload.wolfBondAttemptChance) or 0
    local roll = ZombRand and (ZombRand(10000) / 100) or 100
    if roll <= chance then
        return P.ForcePregnancy(actor, { source = payload.source or "WolfBond_ConceptionSignal", progress = 0.01 })
    end
    return false, "roll failed"
end

function P.DebugStatus(actor)
    actor = actor or (getPlayer and getPlayer() or nil)
    local s = P.GetState(actor) or {}
    log("status active=" .. tostring(s.active) .. " trimester=" .. tostring(s.trimester) .. " progress=" .. tostring(s.progress) .. " labor=" .. tostring(s.inLabor))
    return s
end

if LuaEventManager and LuaEventManager.AddEvent then
    pcall(function() LuaEventManager.AddEvent("WolfBond_ConceptionSignal") end)
end
if Events and Events.WolfBond_ConceptionSignal then
    Events.WolfBond_ConceptionSignal.Add(function(payload) P.OnConceptionSignal(payload) end)
end

log("loaded " .. tostring(P.VERSION))
return P
