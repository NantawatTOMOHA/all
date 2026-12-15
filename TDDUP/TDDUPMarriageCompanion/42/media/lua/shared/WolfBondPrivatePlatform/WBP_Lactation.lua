-- WolfBondPrivatePlatform lactation supply bridge v1.10d18p5
-- Re-implements the useful ZLBF Being Female lactation mechanics in WolfBond-owned state.
-- Scope: postpartum/aid activation, hourly milk production, hand expression, pumping,
-- direct nursing, expressed milk bottles, and BabyCare feed handoff.
-- No UI panel, no auto pathing, no autonomous timed actions.

require "WolfBondPrivatePlatform/WBP_Config"

WolfBondPrivatePlatform = WolfBondPrivatePlatform or {}
WolfBondPrivatePlatform.Lactation = WolfBondPrivatePlatform.Lactation or {}
local L = WolfBondPrivatePlatform.Lactation

L.version = "v1.10d18p5a-hf67g3m30-java-number-safe-clock"

local function log(msg)
    print("[WolfBondPrivatePlatform] lactation bridge " .. tostring(msg))
end

local function safe(fn, default)
    local ok, result = pcall(fn)
    if ok and result ~= nil then return result end
    return default
end

local rawTonumber = tonumber
local function numberValue(v, fallback)
    if v == nil then return fallback end
    if type(v) == "number" then return v end
    local ok, n = pcall(function() return v + 0 end)
    if ok and n ~= nil then return n end
    ok, n = pcall(function() return rawTonumber(tostring(v)) end)
    if ok and n ~= nil then return n end
    return fallback
end

function L.NowHours(actor)
    if actor and actor.getHoursSurvived then
        local h = safe(function() return actor:getHoursSurvived() end, nil)
        local n = numberValue(h, nil)
        if n ~= nil then return n end
    end
    if getGameTime and getGameTime() and getGameTime().getWorldAgeHours then
        local h = safe(function() return getGameTime():getWorldAgeHours() end, nil)
        local n = numberValue(h, nil)
        if n ~= nil then return n end
    end
    return 0
end

local function md(actor)
    if actor and actor.getModData then
        return safe(function() return actor:getModData() end, nil)
    end
    return nil
end

local function cfgNumber(key, fallback)
    local cfg = WolfBondPrivatePlatform and WolfBondPrivatePlatform.Config or {}
    local n = tonumber(cfg[key])
    if n == nil then return fallback end
    return n
end

local function cfgBool(key, fallback)
    local cfg = WolfBondPrivatePlatform and WolfBondPrivatePlatform.Config or {}
    local v = cfg[key]
    if v == nil then return fallback end
    return v == true
end

local function clamp(n, lo, hi)
    n = tonumber(n) or lo
    if n < lo then return lo end
    if n > hi then return hi end
    return n
end

function L.Ensure(actor)
    local d = md(actor)
    if not d then return nil end

    d.WolfBondLactationState = d.WolfBondLactationState or {}
    local s = d.WolfBondLactationState

    s.capacityUnits = tonumber(s.capacityUnits) or cfgNumber("LactationCapacityUnits", 5.0)
    s.bottleUnits = tonumber(s.bottleUnits) or cfgNumber("LactationBottleUnits", 1.0)
    s.milkAmount = clamp(tonumber(s.milkAmount) or tonumber(s.level) or 0, 0, s.capacityUnits)
    s.multiplier = math.max(0, tonumber(s.multiplier) or 0)
    s.lastUpdateWorldAgeHours = tonumber(s.lastUpdateWorldAgeHours) or L.NowHours(actor)
    s.expiresAtWorldAgeHours = tonumber(s.expiresAtWorldAgeHours) or 0
    s.active = s.active == true

    -- Mirror for older PrivatePlatform audit/debug code.
    d.WolfBondPrivateLactation = d.WolfBondPrivateLactation or {}
    d.WolfBondPrivateLactation.active = s.active
    d.WolfBondPrivateLactation.milkAmount = s.milkAmount
    d.WolfBondPrivateLactation.capacityUnits = s.capacityUnits
    d.WolfBondPrivateLactation.bottleUnits = s.bottleUnits
    d.WolfBondPrivateLactation.percentage = s.capacityUnits > 0 and math.floor((s.milkAmount / s.capacityUnits) * 100 + 0.5) or 0

    return s
end

function L.IsAidActive(actor)
    local d = md(actor)
    if not d then return false end
    local untilHour = tonumber(d.WolfBondPrivateLactationAidUntilHour or 0) or 0
    return untilHour > L.NowHours(actor)
end

function L.Activate(actor, opts)
    opts = opts or {}
    local s = L.Ensure(actor)
    if not s then return nil end

    local now = L.NowHours(actor)
    s.active = true
    s.source = opts.source or s.source or "WolfBondLactation"
    s.startedWorldAgeHours = tonumber(s.startedWorldAgeHours) or now
    s.lastUpdateWorldAgeHours = tonumber(s.lastUpdateWorldAgeHours) or now
    s.expiresAtWorldAgeHours = math.max(
        tonumber(s.expiresAtWorldAgeHours) or 0,
        now + cfgNumber("LactationExpirationHours", 168)
    )

    local initial = tonumber(opts.initialMilkUnits)
    if initial then
        s.milkAmount = clamp(math.max(tonumber(s.milkAmount) or 0, initial), 0, tonumber(s.capacityUnits) or 5.0)
    end
    if tonumber(opts.multiplier) then
        s.multiplier = math.max(tonumber(s.multiplier) or 0, tonumber(opts.multiplier) or 0)
    end

    L.Ensure(actor)
    return s
end

function L.OnBirth(actor, opts)
    opts = opts or {}
    local s = L.Activate(actor, {
        source = opts.source or "birth_postpartum",
        initialMilkUnits = opts.initialMilkUnits or cfgNumber("LactationPostpartumInitialMilkUnits", 1.5),
        multiplier = opts.multiplier or cfgNumber("LactationPostpartumInitialMultiplier", 0.35),
    })
    if s then
        s.postpartum = true
        s.lastBirthWorldAgeHours = L.NowHours(actor)
        s.expiresAtWorldAgeHours = math.max(
            tonumber(s.expiresAtWorldAgeHours) or 0,
            L.NowHours(actor) + cfgNumber("LactationPostpartumMinimumHours", 240)
        )
    end
    return s ~= nil, s
end

function L.Update(actor)
    local s = L.Ensure(actor)
    if not s then return nil end
    local now = L.NowHours(actor)
    local last = tonumber(s.lastUpdateWorldAgeHours) or now
    local delta = math.max(0, math.min(24, now - last))
    s.lastUpdateWorldAgeHours = now

    if s.active ~= true then
        L.Ensure(actor)
        return s
    end

    if (tonumber(s.expiresAtWorldAgeHours) or 0) > 0 and now > tonumber(s.expiresAtWorldAgeHours) then
        s.active = false
        s.milkAmount = 0
        s.multiplier = 0
        s.expired = true
        L.Ensure(actor)
        return s
    end

    if delta > 0 then
        local base = cfgNumber("LactationBaseProductionUnitsPerHour", 0.35)
        local aidBonus = L.IsAidActive(actor) and cfgNumber("LactationAidProductionMultiplier", 0.65) or 0
        local multiplier = 1 + math.max(0, tonumber(s.multiplier) or 0) + aidBonus
        local produced = base * delta * multiplier
        s.milkAmount = clamp((tonumber(s.milkAmount) or 0) + produced, 0, tonumber(s.capacityUnits) or 5.0)
        s.multiplier = math.max(0, (tonumber(s.multiplier) or 0) - (cfgNumber("LactationMultiplierDecayPerHour", 0.10) * delta))
    end

    s.engorgementPercent = (tonumber(s.capacityUnits) or 0) > 0 and math.floor(((tonumber(s.milkAmount) or 0) / tonumber(s.capacityUnits)) * 100 + 0.5) or 0
    L.Ensure(actor)
    return s
end

function L.CanUseMilk(actor, amount)
    local s = L.Update(actor)
    if not s or s.active ~= true then return false, "not_lactating" end
    amount = tonumber(amount) or tonumber(s.bottleUnits) or 1
    if (tonumber(s.milkAmount) or 0) < amount then return false, "not_enough_milk" end
    return true, s
end

function L.UseMilk(actor, amount, stimulus, source)
    local ok, sOrReason = L.CanUseMilk(actor, amount)
    if not ok then return false, sOrReason end
    local s = sOrReason
    amount = tonumber(amount) or tonumber(s.bottleUnits) or 1
    s.milkAmount = clamp((tonumber(s.milkAmount) or 0) - amount, 0, tonumber(s.capacityUnits) or 5.0)
    s.multiplier = math.max(tonumber(s.multiplier) or 0, tonumber(stimulus) or 0)
    s.expiresAtWorldAgeHours = math.max(
        tonumber(s.expiresAtWorldAgeHours) or 0,
        L.NowHours(actor) + cfgNumber("LactationExpirationHours", 168)
    )
    s.lastUseWorldAgeHours = L.NowHours(actor)
    s.lastUseSource = source or "use"
    L.Ensure(actor)
    return true, s
end

function L.TakeAid(actor)
    local d = md(actor)
    if not d then return false, "no_moddata" end
    local hours = cfgNumber("LactationAidDurationHours", 24)
    d.WolfBondPrivateLactationAidUntilHour = L.NowHours(actor) + hours

    local allowInduced = cfgBool("AllowLactationAidInduction", true)
    local s = L.Ensure(actor)
    if s and (s.active == true or allowInduced) then
        L.Activate(actor, {
            source = "lactation_aid",
            initialMilkUnits = cfgNumber("LactationAidInitialMilkUnits", 0.25),
            multiplier = cfgNumber("LactationAidStimulusMultiplier", 0.75),
        })
        s = L.Update(actor)
        if s then
            s.supported = true
            s.lastAidWorldAgeHours = L.NowHours(actor)
        end
    end
    return true, s
end

function L.MarkBottle(item, amountUnits, source)
    if not item then return end
    if item.setName then pcall(function() item:setName("Expressed Milk Bottle") end) end
    if item.getModData then
        local imd = item:getModData()
        imd.WolfBondHumanMilk = true
        imd.WolfBondBabyFood = true
        imd.WolfBondMilkAmount = tonumber(amountUnits) or cfgNumber("LactationBottleUnits", 1.0)
        imd.WolfBondMilkSource = source or "expressed"
        imd.WolfBondMilkCreatedWorldAgeHours = getGameTime and getGameTime():getWorldAgeHours() or 0
    end
end

function L.GetStatus(actor)
    local s = L.Update(actor)
    if not s then return nil end
    return {
        version = L.version,
        active = s.active == true,
        milkAmount = tonumber(s.milkAmount) or 0,
        capacityUnits = tonumber(s.capacityUnits) or 0,
        bottleUnits = tonumber(s.bottleUnits) or 0,
        engorgementPercent = tonumber(s.engorgementPercent) or 0,
        aidActive = L.IsAidActive(actor),
        expiresAtWorldAgeHours = tonumber(s.expiresAtWorldAgeHours) or 0,
        lastUseSource = s.lastUseSource,
    }
end

function L.PrintStatus(actor)
    actor = actor or (getPlayer and getPlayer() or nil)
    local s = L.GetStatus(actor)
    if not s then
        log("status unavailable")
        return nil
    end
    log("status active=" .. tostring(s.active)
        .. " milk=" .. tostring(math.floor((s.milkAmount or 0) * 100) / 100)
        .. "/" .. tostring(s.capacityUnits)
        .. " bottle=" .. tostring(s.bottleUnits)
        .. " engorgement=" .. tostring(s.engorgementPercent)
        .. "% aid=" .. tostring(s.aidActive)
        .. " last=" .. tostring(s.lastUseSource))
    return s
end

WolfBondPrivatePlatform.GetLactationStatus = L.GetStatus
WolfBondPrivatePlatform.PrintLactationStatus = L.PrintStatus
WolfBond_PrintLactationStatus = function() return L.PrintStatus(getPlayer and getPlayer() or nil) end

if Events and Events.OnCreatePlayer then
    Events.OnCreatePlayer.Add(function(_index, player)
        L.Ensure(player)
    end)
end

if Events and Events.EveryHours then
    Events.EveryHours.Add(function()
        local p = getPlayer and getPlayer() or nil
        if p then L.Update(p) end
    end)
end

log("loaded " .. tostring(L.version))
return L
