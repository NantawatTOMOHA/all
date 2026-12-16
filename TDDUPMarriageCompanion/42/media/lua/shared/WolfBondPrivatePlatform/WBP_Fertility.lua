require "WolfBondPrivatePlatform/WBP_Config"
local U = require "WolfBondPrivatePlatform/WBP_Utils"
local ScenePolicy = require "WolfBondPrivatePlatform/WBP_ScenePolicy"
local Protection = require "WolfBondPrivatePlatform/WBP_Protection"

WolfBondPrivatePlatform = WolfBondPrivatePlatform or {}
local WBP = WolfBondPrivatePlatform
local F = {}

F.VERSION = "hf73-java-number-safe-scene-fertility"
F.CLOCK_VERSION = "hf56-single-clock-v1"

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

local function nowHours(actor)
    if actor and actor.getHoursSurvived then
        local ok, h = pcall(function() return actor:getHoursSurvived() end)
        if ok then
            local n = numberValue(h, nil)
            if n ~= nil then return n end
        end
    end
    if getGameTime and getGameTime() and getGameTime().getWorldAgeHours then
        local ok, h = pcall(function() return getGameTime():getWorldAgeHours() end)
        if ok then
            local n = numberValue(h, nil)
            if n ~= nil then return n end
        end
    end
    return 0
end

local function configuredGestationHours()
    local days = math.max(9, numberValue(WBP.Config.PregnancyDurationDays) or 90)
    WBP.Config.PregnancyGestationHours = days * 24
    WBP.Config.PregnancyDaysPerMonth = days / 9
    return days * 24
end

local function pregnancyData(actor)
    local md = U.md(actor)
    if not md then return nil end
    md.WolfBondPrivatePregnancy = md.WolfBondPrivatePregnancy or {}
    return md.WolfBondPrivatePregnancy
end

local function normalizePhase(value)
    value = tostring(value or "none")
    if value == "" then value = "none" end
    return value
end

local function isOvulationPhase(phase)
    phase = string.lower(tostring(phase or ""))
    return phase == "ovulationphase" or phase == "ovulation" or string.find(phase, "ovulat", 1, true) ~= nil
end

local function isRedPhase(phase)
    phase = string.lower(tostring(phase or ""))
    return phase == "redphase" or phase == "period" or phase == "menstruation" or string.find(phase, "red", 1, true) ~= nil
end

local function getRedDaysBridge()
    if WBP.Config.RedDaysBridgeEnabled ~= true then return nil end
    if WolfBondRelationship and WolfBondRelationship.RedDaysBridge then
        return WolfBondRelationship.RedDaysBridge
    end
    local ok, bridge = pcall(require, "WolfBondRelationship/WBR_RedDaysBridge")
    if ok and bridge then return bridge end
    return nil
end

function F.GetCycleStatus(female)
    local status = {
        loaded = false,
        phase = "none",
        ovulating = false,
        redPhase = false,
        leak = false,
        pmsSeverity = 0,
        multiplier = 1.0,
        source = "none",
    }

    local bridge = getRedDaysBridge()
    if bridge and bridge.GetStatus then
        local ok, rd = pcall(function() return bridge.GetStatus(female) end)
        if ok and type(rd) == "table" then
            status.loaded = rd.loaded == true
            status.phase = normalizePhase(rd.phase)
            status.ovulating = rd.ovulating == true or isOvulationPhase(rd.phase)
            status.redPhase = rd.redPhase == true or isRedPhase(rd.phase)
            status.leak = rd.leak == true
            status.pmsSeverity = numberValue(rd.pmsSeverity or 0) or 0
            status.multiplier = numberValue(rd.multiplier or 1.0) or 1.0
            status.source = "WBR_RedDaysBridge"
        end
    end

    local md = U.md(female) or {}
    local modPhase = md.WolfBondRedDaysPhase or md.RedDaysPhase or md.WolfBondCyclePhase
    if modPhase then
        status.phase = normalizePhase(modPhase)
        status.loaded = true
        status.source = status.source ~= "none" and status.source or "modData"
    end

    if md.WolfBondRedDaysOvulating == true or md.RedDaysOvulating == true or md.WolfBondOvulationWindow == true then
        status.ovulating = true
        status.loaded = true
    end
    if md.WolfBondRedDayActive == true or md.RedDaysActive == true or md.WolfBondRedDaysActive == true then
        status.redPhase = true
        status.loaded = true
    end
    if md.WolfBondRedDaysLeak == true or md.RedDaysLeak == true then
        status.leak = true
        status.loaded = true
    end

    if isOvulationPhase(status.phase) then status.ovulating = true end
    if isRedPhase(status.phase) then status.redPhase = true end

    return status
end

function F.IsPregnant(actor)
    if U.isFemale(actor) ~= true then return false end
    local p = pregnancyData(actor)
    if p and p.pregnant == true then return true end
    if WolfBondPregnancyCore and WolfBondPregnancyCore.IsPregnant then
        local ok, result = pcall(function() return WolfBondPregnancyCore.IsPregnant(actor) end)
        if ok and result == true then return true end
    end
    return false
end

function F.GetPregnancy(actor)
    return pregnancyData(actor)
end

local function resolveChance(male, female, bucket, policy, sceneToken)
    local chance = numberValue(bucket and bucket.pregnancyChance) or numberValue(WBP.Config.PregnancyBaseChancePercent) or 8
    local mdata = U.md(male) or {}
    local fdata = U.md(female) or {}

    -- Use existing WolfBond desire/insemination scores when present, but never require them.
    local maleScore = numberValue(mdata.WolfBondInseminationScore or mdata.WolfBondDesireScore or 60) or 60
    local femaleHealth = numberValue(fdata.WolfBondFertilityScore or fdata.WolfBondDesireScore or 60) or 60
    local modifier = ((maleScore + femaleHealth) / 120.0)

    chance = chance * modifier

    local cycle = F.GetCycleStatus(female)
    if cycle.redPhase == true then
        chance = chance * (numberValue(WBP.Config.RedDaysPhasePregnancyMultiplier) or 0.35)
    end
    if cycle.ovulating == true then
        chance = chance * (numberValue(WBP.Config.RedDaysOvulationPregnancyMultiplier) or 1.65)
    end
    if cycle.leak == true then chance = chance * 0.75 end
    if (numberValue(cycle.pmsSeverity or 0) or 0) > 0 then
        chance = chance * math.max(0.65, 1.0 - ((math.min(100, cycle.pmsSeverity) / 100.0) * 0.20))
    end

    if fdata.WolfBondPrivatePregnancy and fdata.WolfBondPrivatePregnancy.pregnant == true then chance = 0 end

    -- WolfBond-owned fertility-control items. These replace hard dependencies on older provider backends.
    local now = nowHours(female)
    if (not policy or ScenePolicy.ContraceptiveApplies(policy)) and numberValue(fdata.WolfBondPrivateContraceptiveUntilHour, 0) > now then
        chance = chance * (numberValue(WBP.Config.ContraceptiveChanceMultiplier) or 0.15)
    end
    local condomReady = false
    if policy then
        condomReady = select(1,
            Protection.AvailableForPair(
                male, female, policy, sceneToken)) == true
    end
    if condomReady and (not policy or ScenePolicy.CondomApplies(policy)) then
        chance = chance * (numberValue(WBP.Config.CondomChanceMultiplier) or 0.08)
    end

    local minC = numberValue(WBP.Config.PregnancyMinChancePercent) or 0
    local maxC = numberValue(WBP.Config.PregnancyMaxChancePercent) or 38
    if chance < minC then chance = minC end
    if chance > maxC then chance = maxC end
    return chance, cycle
end

local function scriptItemExists(fullType)
    if not fullType or fullType == "" then return false end
    local sm = getScriptManager and getScriptManager() or nil
    if not sm then return true end
    if sm.FindItem then
        local ok, result = pcall(function() return sm:FindItem(fullType) end)
        if ok and result ~= nil then return true end
    end
    if sm.getItem then
        local ok, result = pcall(function() return sm:getItem(fullType) end)
        if ok and result ~= nil then return true end
    end
    return false
end

local function consumePreparedProtection(male, female, policy, sceneToken)
    return Protection.ConsumeForPair(
        male, female, policy, sceneToken, "fertility_insemination")
end

local function getPregnancyCore()
    local okCore, Core = pcall(require, "WolfBondPregnancyCore/WBPregnancyCore")
    if not okCore and WolfBondPregnancyCore then Core = WolfBondPregnancyCore end
    return Core
end

local function getPregnancyClock(actor, privatePregnancy)
    local now = nowHours(actor)
    local conception = numberValue(privatePregnancy and privatePregnancy.conceptionHour) or now
    local gestation = configuredGestationHours()
    if privatePregnancy then
        if privatePregnancy.pregnancyClockVersion ~= F.CLOCK_VERSION
            or numberValue(privatePregnancy.gestationHours) ~= gestation
            or numberValue(privatePregnancy.dueHour) == nil then
            privatePregnancy.gestationHours = gestation
            privatePregnancy.dueHour = conception + gestation
            privatePregnancy.pregnancyClockVersion = F.CLOCK_VERSION
            privatePregnancy.pregnancyDurationDays = gestation / 24
            if now < privatePregnancy.dueHour then privatePregnancy.birthPending = false end
        end
    end
    local due = numberValue(privatePregnancy and privatePregnancy.dueHour) or (conception + gestation)

    local progress = (now - conception) / gestation
    if progress < 0.01 then progress = 0.01 end
    if progress > 1.0 then progress = 1.0 end

    local month = math.floor(progress * 9) + 1
    if month < 1 then month = 1 end
    if month > 9 then month = 9 end

    local trimester = 1
    if month >= 7 then trimester = 3 elseif month >= 4 then trimester = 2 end

    return {
        now = now,
        conception = conception,
        due = due or (conception + gestation),
        gestation = gestation,
        progress = progress,
        month = month,
        trimester = trimester,
        labor = progress >= 1.0 or (privatePregnancy and privatePregnancy.birthPending == true),
    }
end

local function syncPregnancyFeatureBridge(female, male, privatePregnancy, source)
    local d = U.md(female)
    if not d or not privatePregnancy then return false end

    local clock = getPregnancyClock(female, privatePregnancy)
    d.WolfBondPregnancyFeatureBridge = d.WolfBondPregnancyFeatureBridge or {}
    local f = d.WolfBondPregnancyFeatureBridge

    f.pregnant = privatePregnancy.pregnant == true
    f.conceptionWorldAgeHours = clock.conception
    f.durationDays = math.max(clock.gestation / 24.0, 1)
    f.daysPerMonth = math.max((clock.gestation / 24.0) / 9.0, 0.25)
    f.progress01 = clock.progress
    f.month = clock.month
    f.stage = clock.labor and "labor" or ("trimester_" .. tostring(clock.trimester))
    f.laborPending = clock.labor == true
    f.babyCareHandoffReady = false -- HF56: labor is not birth/newborn-handoff completion
    f.postpartum = false
    f.birthCompleted = false
    f.source = tostring(source or "WolfBondPrivatePlatform")
    f.privatePregnancySource = tostring(privatePregnancy.source or "WolfBondPrivatePlatform")
    f.fatherName = privatePregnancy.fatherName or U.actorName(male, "Partner")
    f.lastPrivatePregnancySyncHour = clock.now
    f.startedReason = f.startedReason or "private_platform_conception"

    local WBF = rawget(_G, "WolfBondPregnancyFeatureBridge")
    if type(WBF) == "table" and type(WBF.updatePlayer) == "function" then
        local last = numberValue(privatePregnancy.featureBridgeLastUpdateHour) or -99999
        if clock.now - last >= (10 / 60) or clock.labor == true or privatePregnancy.featureBridgeStarted ~= true then
            privatePregnancy.featureBridgeStarted = true
            privatePregnancy.featureBridgeLastUpdateHour = clock.now
            pcall(function() WBF.updatePlayer(female, "private_platform_clock_sync") end)
        end
    end

    return true
end

local function markFeaturePostpartum(actor, privatePregnancy, source)
    local d = U.md(actor)
    if not d then return false end
    d.WolfBondPregnancyFeatureBridge = d.WolfBondPregnancyFeatureBridge or {}
    local f = d.WolfBondPregnancyFeatureBridge
    f.pregnant = false
    f.progress01 = 1.0
    f.month = 9
    f.stage = "postpartum"
    f.laborPending = false
    f.babyCareHandoffReady = false
    f.postpartum = true
    f.birthCompleted = true
    f.postpartumDay = f.postpartumDay or 1
    f.birthWorldAgeHours = (privatePregnancy and privatePregnancy.birthHour) or nowHours(actor)
    f.source = tostring(source or "WolfBondPrivatePlatform_birth")
    return true
end

local function syncPregnancyCoreProgress(female, male, privatePregnancy, source)
    local Core = getPregnancyCore()
    if not Core then return false end

    local clock = getPregnancyClock(female, privatePregnancy)
    local s = nil
    if Core.GetState then
        local ok, result = pcall(function() return Core.GetState(female) end)
        if ok then s = result end
    end
    if not s then
        local d = U.md(female)
        if d then
            d.WolfBondPregnancyState = d.WolfBondPregnancyState or {}
            s = d.WolfBondPregnancyState
        end
    end
    if s then
        s.active = privatePregnancy and privatePregnancy.pregnant == true
        s.source = tostring(source or "WolfBondPrivatePlatform")
        s.startedWorldAgeHours = clock.conception
        s.gestationHours = clock.gestation
        s.progress = clock.progress
        s.trimester = clock.trimester
        s.inLabor = clock.labor == true
        s.lastUpdateWorldAgeHours = clock.now
    end

    syncPregnancyFeatureBridge(female, male, privatePregnancy, source)

    if Core.WriteUnifiedState then
        pcall(function() Core.WriteUnifiedState(female) end)
    else
        pcall(function() require "WolfBondPregnancyCore/WBPregnancyUnifiedState" end)
        if WolfBondPregnancyCore and WolfBondPregnancyCore.WriteUnifiedState then
            pcall(function() WolfBondPregnancyCore.WriteUnifiedState(female) end)
        end
    end
    return true
end

local function syncPregnancyCore(female, male, privatePregnancy)
    local Core = getPregnancyCore()
    if not Core then return false end

    local opts = {
        source = "WolfBondPrivatePlatform",
        startedWorldAgeHours = privatePregnancy and privatePregnancy.conceptionHour or nowHours(female),
        gestationHours = configuredGestationHours(),
        progress = 0.01,
        trimester = 1,
        fatherName = privatePregnancy and privatePregnancy.fatherName or U.actorName(male, "Partner"),
    }
    local ok = false
    if Core.ForcePregnancy then
        ok = pcall(function() return Core.ForcePregnancy(female, opts) end)
    end
    syncPregnancyCoreProgress(female, male, privatePregnancy, "WolfBondPrivatePlatform")
    if Core.WriteUnifiedState then
        pcall(function() Core.WriteUnifiedState(female) end)
    else
        pcall(function() require "WolfBondPregnancyCore/WBPregnancyUnifiedState" end)
        if WolfBondPregnancyCore and WolfBondPregnancyCore.WriteUnifiedState then
            pcall(function() WolfBondPregnancyCore.WriteUnifiedState(female) end)
        end
    end
    return ok == true
end


local function recordInseminationEvent(female, male, bucketName, bucket, policy, chance, cycle, condomWasReady)
    local p = pregnancyData(female)
    if not p then return nil end
    local now = nowHours(female)
    p.inseminationEvents = p.inseminationEvents or {}
    local viable = (condomWasReady ~= true) and (policy and policy.inseminationPayload == true)
    local event = {
        hour = now,
        expiresHour = now + (numberValue(WBP.Config.InseminationViabilityHours) or 72),
        route = policy and policy.route or "unknown",
        bucket = bucketName,
        animationPolicy = policy and policy.label or nil,
        fatherName = U.actorName(male, "Partner"),
        motherName = U.actorName(female, "Partner"),
        condomUsed = condomWasReady == true,
        viable = viable == true,
        chanceAtScene = chance,
        redDaysLoaded = cycle and cycle.loaded == true,
        cyclePhase = cycle and cycle.phase or "none",
        ovulationWindow = cycle and cycle.ovulating == true,
        redPhase = cycle and cycle.redPhase == true,
        source = "WolfBondPrivatePlatform.ScenePolicy",
    }
    table.insert(p.inseminationEvents, event)
    p.lastInsemination = event
    p.inseminated = viable == true
    p.inseminationExpiresHour = event.expiresHour
    p.inseminationRoute = event.route
    p.inseminationCondomUsed = event.condomUsed
    return event
end

function F.TryConceive(female, male, bucketName, bucket, policy, sceneToken)
    if WBP.Config.FertilityEnabled ~= true or WBP.Config.PregnancyEnabled ~= true then return false end
    if not female or not male then return false end
    if U.isFemale(female) ~= true then
        print("[WolfBondPrivatePlatform] conception blocked: pregnancy carrier is not confirmed female")
        return false
    end
    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.GameplayBridge
        and TDDUP.MoodArc.GameplayBridge.CanConceivePair then
        local allowed, relationshipStage = TDDUP.MoodArc.GameplayBridge.CanConceivePair(female, male)
        if allowed ~= true then
            if WBP.Config.PregnancyDebug == true then
                print("[WolfBondPrivatePlatform] conception blocked relationship=" .. tostring(relationshipStage))
            end
            return false
        end
    end
    policy = policy or (ScenePolicy and ScenePolicy.Get(bucketName)) or nil
    if policy and ScenePolicy.PregnancyApplies(policy) ~= true then return false end
    if (not policy) and bucket and bucket.pregnancyPayload ~= true then return false end
    if F.IsPregnant(female) then return false end

    local chance, cycle = resolveChance(male, female, bucket, policy, sceneToken)
    local roll = U.rand(100)

    -- One physical condom is consumed for the committed insemination-capable
    -- scene. A duplicate callback with the same scene token stays protected
    -- without consuming another item.
    local condomWasReady, condomSource =
        consumePreparedProtection(male, female, policy, sceneToken)
    recordInseminationEvent(female, male, bucketName, bucket, policy, chance, cycle, condomWasReady)

    if WBP.Config.PregnancyDebug == true then
        print("[WolfBondPrivatePlatform] pregnancy roll chance=" .. tostring(chance)
            .. " roll=" .. tostring(roll)
            .. " condomReady=" .. tostring(condomWasReady)
            .. " condomSource=" .. tostring(condomSource)
            .. " sceneToken=" .. tostring(sceneToken)
            .. " cyclePhase=" .. tostring(cycle and cycle.phase)
            .. " ovulating=" .. tostring(cycle and cycle.ovulating))
    end
    if roll > chance then return false end

    local p = pregnancyData(female)
    if not p then return false end
    local now = nowHours(female)
    p.pregnant = true
    p.conceptionHour = now
    p.gestationHours = configuredGestationHours()
    p.pregnancyDurationDays = p.gestationHours / 24
    p.pregnancyClockVersion = F.CLOCK_VERSION
    p.dueHour = now + p.gestationHours
    p.bucket = bucketName
    p.fatherName = U.actorName(male, "Partner")
    p.motherName = U.actorName(female, "Partner")
    p.stage = "early"
    p.version = WBP.VERSION
    p.fertilityVersion = F.VERSION
    p.conceptionChance = chance
    p.condomConsumed = condomWasReady == true
    p.redDaysLoaded = cycle and cycle.loaded == true
    p.cyclePhase = cycle and cycle.phase or "none"
    p.ovulationWindow = cycle and cycle.ovulating == true
    p.redPhase = cycle and cycle.redPhase == true
    p.redDaysLeak = cycle and cycle.leak == true
    p.inseminationPayload = (policy and policy.inseminationPayload == true) or (bucket and bucket.pregnancyPayload == true)
    p.sceneRoute = policy and policy.route or p.sceneRoute
    p.scenePolicy = policy and policy.label or nil

    syncPregnancyCore(female, male, p)

    U.say(female, "I feel different...")
    print("[WolfBondPrivatePlatform] pregnancy started mother=" .. tostring(p.motherName)
        .. " father=" .. tostring(p.fatherName)
        .. " dueHour=" .. tostring(p.dueHour)
        .. " cyclePhase=" .. tostring(p.cyclePhase))
    return true
end

function F.HandlePregnancyScene(action, bucketName, bucket, policy)
    local actors = U.getActors(action)
    local female = U.firstFemale(actors)
    local male = U.firstMale(actors)
    policy = policy or (ScenePolicy and ScenePolicy.GetForAction and ScenePolicy.GetForAction(action)) or nil
    local sceneToken = action and ("fertility:" .. tostring(action)) or nil
    if female and male then
        F.TryConceive(
            female, male, bucketName, bucket, policy, sceneToken)
    end
end

function F.GiveBirth(actor)
    if U.isFemale(actor) ~= true then
        print("[WolfBondPrivatePlatform] birth blocked: pregnancy carrier is not confirmed female")
        return false
    end
    local p = pregnancyData(actor)
    if not p or p.pregnant ~= true then return false end
    p.pregnant = false
    p.birthHour = nowHours(actor)
    p.stage = "born"
    p.birthPending = false
    markFeaturePostpartum(actor, p, "WolfBondPrivatePlatform_birth")

    -- If Family Core's lifecycle actuator is available but has not wrapped this
    -- function yet, still route the birth through the one-newborn handoff.
    if WolfBond and WolfBond.FamilyBirthActuator and WolfBond.FamilyBirthActuator.PerformBirth
        and F._WolfBondFamilyLifecycleGiveBirthWrapped ~= true then
        local ok, birthOk = pcall(function()
            return WolfBond.FamilyBirthActuator.PerformBirth(actor, nil, "WolfBondPrivatePlatform_birth", {
                source = "WolfBondPrivatePlatform_birth",
            })
        end)
        if ok and birthOk == true then
            U.say(actor, "The baby is here.")
            print("[WolfBondPrivatePlatform] birth completed through FamilyBirthActuator mother=" .. tostring(p.motherName))
            return true
        end
        p.birthNeedsBabyCareHandoff = true
    end

    -- Prefer WolfBondBabyCare if present; otherwise record birth and leave item handoff pending.
    local inv = actor and actor.getInventory and actor:getInventory() or nil
    local babyType = "WolfBond.BabyWrapped"
    local babyCreated = false
    if inv and scriptItemExists(babyType) then
        local ok, item = pcall(function() return inv:AddItem(babyType) end)
        if ok and item then
            babyCreated = true
            if WolfBondBabyCare and WolfBondBabyCare.InitBabyState then
                pcall(function() WolfBondBabyCare.InitBabyState(item, { source = "wolfbond_private_birth" }) end)
            end
            if item.getModData then
                item:getModData().WolfBondBabyCare = item:getModData().WolfBondBabyCare or {}
                item:getModData().WolfBondBabyCare.motherName = p.motherName
                item:getModData().WolfBondBabyCare.fatherName = p.fatherName
            end
        end
    else
        p.birthNeedsBabyCareHandoff = true
    end

    if WolfBondPregnancyCore and WolfBondPregnancyCore.TriggerBirth and babyCreated ~= true then
        pcall(function() WolfBondPregnancyCore.TriggerBirth(actor, nil, { source = "WolfBondPrivatePlatform_birth" }) end)
    elseif WolfBondPregnancyCore and WolfBondPregnancyCore.GetState then
        local ok, s = pcall(function() return WolfBondPregnancyCore.GetState(actor) end)
        if ok and s then
            s.active = false
            s.inLabor = false
            s.postpartum = true
            s.lastBirthWorldAgeHours = p.birthHour
            s.lastBirthSucceeded = babyCreated == true
        end
        if WolfBondPregnancyCore.WriteUnifiedState then
            pcall(function() WolfBondPregnancyCore.WriteUnifiedState(actor) end)
        end
    end

    U.say(actor, "The baby is here.")
    print("[WolfBondPrivatePlatform] birth completed mother=" .. tostring(p.motherName))
    return true
end

function F.UpdateActor(actor)
    local p = pregnancyData(actor)
    if not p or p.pregnant ~= true then return end
    if U.isFemale(actor) ~= true then
        p.pregnant = false
        p.birthPending = false
        p.birthNeedsBabyCareHandoff = false
        p.stage = "none"
        p.source = "female_only_guard"
        print("[WolfBondPrivatePlatform] cleared invalid non-female pregnancy state actor=" .. tostring(U.actorName(actor, "Unknown")))
        return
    end
    local clock = getPregnancyClock(actor, p)
    local now = clock.now
    local due = clock.due

    if now >= due then
        p.birthPending = true
        p.stage = "labor"
        syncPregnancyCoreProgress(actor, nil, p, "WolfBondPrivatePlatform_due_labor")

        -- HF56 ownership: reaching term starts/maintains labor. It does NOT directly
        -- create a newborn. PregnancyFeatureBridge owns labor gameplay and its
        -- completion hands exactly one birth to BabyCare/FamilyBirthActuator.
        local WBF = rawget(_G, "WolfBondPregnancyFeatureBridge")
        if type(WBF) == "table" and type(WBF.startLabor) == "function" then
            local d = U.md(actor)
            local feature = d and d.WolfBondPregnancyFeatureBridge or nil
            if not feature or numberValue(feature.laborStage or 0) <= 0 then
                pcall(function() WBF.startLabor(actor, "auto_due_date") end)
            end
        end
    else
        local progress = clock.progress
        if progress >= (2/3) then p.stage = "late"
        elseif progress >= (1/3) then p.stage = "middle"
        else p.stage = "early" end
        syncPregnancyCoreProgress(actor, nil, p, "WolfBondPrivatePlatform_progress")
    end
end

local function onMinute()
    if getPlayer then
        local ok, p = pcall(getPlayer)
        if ok and p then F.UpdateActor(p) end
    end
    if WolfCompanion and WolfCompanion.getInactiveMember then
        local ok, m = pcall(function() return WolfCompanion.getInactiveMember() end)
        if ok and m then F.UpdateActor(m) end
    end
end

if Events and Events.EveryOneMinute then Events.EveryOneMinute.Add(onMinute) end

WBP.Fertility = F
print("[WolfBondPrivatePlatform] fertility backend loaded " .. tostring(F.VERSION))
return F
