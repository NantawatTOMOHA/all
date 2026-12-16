-- WolfBond Family State Hub
-- WolfForge consolidation pass v0.9
--
-- Purpose:
--   Read existing WolfBond/Till Death systems and publish one shared spouse/family
--   snapshot. This file is intentionally non-invasive:
--     * no movement ownership
--     * no animation ownership
--     * no forced pregnancy/birth mutations
--     * no timed actions
--     * no provider dependency
--
-- Other systems can read:
--   WolfBond.FamilyStateHub.GetSnapshot()
--   WolfBond.FamilyStateHub.GetActorSignals(actor)
--   actor:getModData().WolfBondFamilySignals
--   actor:getModData().WolfBondFamilySnapshot

require "WolfBond/WolfBond_DialogueExtension"
WolfBond = WolfBond or {}
WolfBond.FamilyStateHub = WolfBond.FamilyStateHub or {}

local Hub = WolfBond.FamilyStateHub
Hub.version = "v1.4b-family-state-hub-filtered-threats"
Hub.tick = Hub.tick or 0
Hub.lastSnapshot = Hub.lastSnapshot or nil

WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.familyStateHubEnabled = WolfBond.Config.familyStateHubEnabled ~= false
WolfBond.Config.familyStateHubTickInterval = WolfBond.Config.familyStateHubTickInterval or 300
WolfBond.Config.familyStateHubContext = WolfBond.Config.familyStateHubContext == true
WolfBond.Config.familyStateHubDebug = WolfBond.Config.familyStateHubDebug == true

local function log(msg)
    if WolfBond.Config and WolfBond.Config.familyStateHubDebug == true then
        print("[WolfBondFamilyStateHub] " .. tostring(msg))
    end
end

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback end
        return a, b, c
    end
    if WolfBond.Config and WolfBond.Config.familyStateHubDebug == true then
        print("[WolfBondFamilyStateHub] safe failed " .. tostring(label) .. " err=" .. tostring(a))
    end
    return fallback
end

local function safeNumber(value, fallback)
    if type(value) == "number" then return value end
    if type(value) == "string" then
        local n = tonumber(value)
        if n ~= nil then return n end
        local first = value:match("[-+]?%d+%.?%d*")
        if first then
            local parsed = tonumber(first)
            if parsed ~= nil then return parsed end
        end
        return fallback
    end

    -- Build 42 Java userdata can throw if passed directly to tonumber().
    -- Convert through tostring(), then parse the first numeric fragment.
    local ok, text = pcall(function() return tostring(value) end)
    if ok and type(text) == "string" then
        local first = text:match("[-+]?%d+%.?%d*")
        if first then
            local parsed = tonumber(first)
            if parsed ~= nil then return parsed end
        end
    end
    return fallback
end

local function requireOptional(path)
    local ok, module = pcall(require, path)
    if ok then return module end
    return nil
end

local function nowHours()
    if WolfBond and WolfBond.nowHours then return WolfBond.nowHours() end
    if getGameTime then
        local gt = getGameTime()
        if gt and gt.getWorldAgeHours then
            return safe("worldAgeHours", function() return gt:getWorldAgeHours() end, 0) or 0
        end
    end
    return 0
end

local function clamp(value, low, high)
    value = safeNumber(value) or 0
    if value < low then return low end
    if value > high then return high end
    return value
end

local function round2(value)
    value = safeNumber(value) or 0
    return math.floor(value * 100 + 0.5) / 100
end

local function md(actor)
    if WolfBond and WolfBond.getModData then return WolfBond.getModData(actor) end
    if actor and actor.getModData then
        return safe("getModData", function() return actor:getModData() end, nil)
    end
    return nil
end

local function actorName(actor)
    if WolfBond and WolfBond.getDisplayName then return WolfBond.getDisplayName(actor) end
    if not actor then return "Unknown" end
    if actor.getFullName then
        local v = safe("getFullName", function() return actor:getFullName() end, nil)
        if v and tostring(v) ~= "" then return tostring(v) end
    end
    return tostring(actor)
end

local function actorKey(actor)
    if WolfBond and WolfBond.getCharacterKey then return WolfBond.getCharacterKey(actor) end
    local d = md(actor) or {}
    if d.wolfCompanionId then return tostring(d.wolfCompanionId) end
    if d.WolfCompanionId then return tostring(d.WolfCompanionId) end
    return "name:" .. tostring(actorName(actor))
end

local function distance2d(a, b)
    if not a or not b or not a.getX or not b.getX then return 9999 end
    local ax = safe("aX", function() return a:getX() end, 0) or 0
    local ay = safe("aY", function() return a:getY() end, 0) or 0
    local az = safe("aZ", function() return a:getZ() end, 0) or 0
    local bx = safe("bX", function() return b:getX() end, 0) or 0
    local by = safe("bY", function() return b:getY() end, 0) or 0
    local bz = safe("bZ", function() return b:getZ() end, 0) or 0
    if math.abs((safeNumber(az) or 0) - (safeNumber(bz) or 0)) > 0 then return 9999 end
    local dx = (safeNumber(ax) or 0) - (safeNumber(bx) or 0)
    local dy = (safeNumber(ay) or 0) - (safeNumber(by) or 0)
    return math.sqrt(dx * dx + dy * dy)
end

local function square(actor)
    if not actor or not actor.getSquare then return nil end
    return safe("getSquare", function() return actor:getSquare() end, nil)
end

local function room(actor)
    local sq = square(actor)
    if sq and sq.getRoom then return safe("getRoom", function() return sq:getRoom() end, nil) end
    return nil
end

local function building(actor)
    local sq = square(actor)
    if sq and sq.getBuilding then return safe("getBuilding", function() return sq:getBuilding() end, nil) end
    return nil
end

local function sameRoom(a, b)
    local ra, rb = room(a), room(b)
    return ra ~= nil and rb ~= nil and ra == rb
end

local function sameBuilding(a, b)
    local ba, bb = building(a), building(b)
    return ba ~= nil and bb ~= nil and ba == bb
end

local function isOutside(actor)
    local sq = square(actor)
    if sq and sq.isOutside then
        return safe("isOutside", function() return sq:isOutside() end, false) == true
    end
    return false
end

local function zombieCountNear(actor, radius)
    radius = safeNumber(radius) or 12
    if not actor or not actor.getX then return 0 end
    local cell = getCell and getCell() or nil
    if not cell or not cell.getZombieList then return 0 end
    local zombies = safe("getZombieList", function() return cell:getZombieList() end, nil)
    if not zombies then return 0 end
    local count = 0
    local size = safe("zombieListSize", function() return zombies:size() end, 0) or 0
    local ax = safe("actorX", function() return actor:getX() end, 0) or 0
    local ay = safe("actorY", function() return actor:getY() end, 0) or 0
    local az = safe("actorZ", function() return actor:getZ() end, 0) or 0
    for i = 0, (safeNumber(size) or 0) - 1 do
        local zed = safe("zombieGet", function() return zombies:get(i) end, nil)
        if zed and zed.getX and WolfBond.DialogueExtension.isThreatActor(zed) then
            local zx = safe("zedX", function() return zed:getX() end, 9999) or 9999
            local zy = safe("zedY", function() return zed:getY() end, 9999) or 9999
            local zz = safe("zedZ", function() return zed:getZ() end, az) or az
            if math.abs((safeNumber(zz) or 0) - (safeNumber(az) or 0)) <= 0 then
                local dx = (safeNumber(zx) or 9999) - (safeNumber(ax) or 0)
                local dy = (safeNumber(zy) or 9999) - (safeNumber(ay) or 0)
                if (dx * dx + dy * dy) <= (radius * radius) then count = count + 1 end
            end
        end
    end
    return count
end

local function getActivePair()
    if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord then
        local pair = safe("getActivePairRecord", function()
            local p = WolfBond.BondIdentity.getActivePairRecord()
            return p
        end, nil)
        if pair then
            local a, b = nil, nil
            if WolfBond.BondIdentity.findCharacterByKey then
                a = safe("findSpouseA", function() return WolfBond.BondIdentity.findCharacterByKey(pair.spouseAKey) end, nil)
                b = safe("findSpouseB", function() return WolfBond.BondIdentity.findCharacterByKey(pair.spouseBKey) end, nil)
            end
            return pair, a, b
        end
    end
    return nil, nil, nil
end

local function statValue(actor, name, fallback)
    if not actor or not actor.getStats or not CharacterStat then return fallback end
    local enum = CharacterStat[name]
    if not enum then return fallback end
    local stats = safe("getStats", function() return actor:getStats() end, nil)
    if not stats or not stats.get then return fallback end
    return safe("stat:" .. tostring(name), function() return stats:get(enum) end, fallback)
end

local function moodValue(actor, name)
    return statValue(actor, name, 0) or 0
end

local function bodyDamage(actor)
    if not actor or not actor.getBodyDamage then return nil end
    return safe("getBodyDamage", function() return actor:getBodyDamage() end, nil)
end


local function bodyHealth(actor)
    local bd = bodyDamage(actor)
    if not bd then return 100 end
    if bd.getOverallBodyHealth then
        local v = safe("overallHealth", function() return bd:getOverallBodyHealth() end, nil)
        if safeNumber(v) then return safeNumber(v) end
    end
    if bd.getHealth then
        local v = safe("health", function() return bd:getHealth() end, nil)
        if safeNumber(v) then return safeNumber(v) end
    end
    return 100
end

local function bleedingParts(actor)
    local bd = bodyDamage(actor)
    if not bd then return 0 end
    if bd.getNumPartsBleeding then return safeNumber(safe("bleedingParts", function() return bd:getNumPartsBleeding() end, 0)) or 0 end
    return 0
end

local function bittenParts(actor)
    local bd = bodyDamage(actor)
    if not bd then return 0 end
    if bd.getNumPartsBitten then return safeNumber(safe("bittenParts", function() return bd:getNumPartsBitten() end, 0)) or 0 end
    return 0
end

local function woundParts(actor)
    local bd = bodyDamage(actor)
    if not bd then return 0 end

    -- Build 42 exposes several wound types at BodyPart level.  Pain and reduced
    -- overall health can happen without a treatable body-part wound, so the
    -- family prompt layer needs this explicit current-wound signal before saying
    -- "first aid" or asking for a first-aid switch.
    local parts = nil
    if bd.getBodyParts then
        parts = safe("bodyDamage.getBodyParts", function() return bd:getBodyParts() end, nil)
    end

    if parts and parts.size and parts.get then
        local count = 0
        local size = safeNumber(safe("bodyParts.size", function() return parts:size() end, 0)) or 0
        for i = 0, size - 1 do
            local part = safe("bodyParts.get", function() return parts:get(i) end, nil)
            if part then
                local has = false
                if part.HasInjury and safe("part.HasInjury", function() return part:HasInjury() end, false) == true then has = true end
                if part.scratched and safe("part.scratched", function() return part:scratched() end, false) == true then has = true end
                if part.isCut and safe("part.isCut", function() return part:isCut() end, false) == true then has = true end
                if part.deepWounded and safe("part.deepWounded", function() return part:deepWounded() end, false) == true then has = true end
                if part.isDeepWounded and safe("part.isDeepWounded", function() return part:isDeepWounded() end, false) == true then has = true end
                if part.haveGlass and safe("part.haveGlass", function() return part:haveGlass() end, false) == true then has = true end
                if part.haveBullet and safe("part.haveBullet", function() return part:haveBullet() end, false) == true then has = true end
                if part.isBurnt and safe("part.isBurnt", function() return part:isBurnt() end, false) == true then has = true end

                local fractureTime = safeNumber(part.getFractureTime and safe("part.getFractureTime", function() return part:getFractureTime() end, 0) or 0) or 0
                local burnTime = safeNumber(part.getBurnTime and safe("part.getBurnTime", function() return part:getBurnTime() end, 0) or 0) or 0
                local cutTime = safeNumber(part.getCutTime and safe("part.getCutTime", function() return part:getCutTime() end, 0) or 0) or 0
                local scratchTime = safeNumber(part.getScratchTime and safe("part.getScratchTime", function() return part:getScratchTime() end, 0) or 0) or 0
                local deepTime = safeNumber(part.getDeepWoundTime and safe("part.getDeepWoundTime", function() return part:getDeepWoundTime() end, 0) or 0) or 0

                if fractureTime > 0 or burnTime > 0 or cutTime > 0 or scratchTime > 0 or deepTime > 0 then has = true end
                if has == true then count = count + 1 end
            end
        end
        return count
    end

    -- Fallback if body-part list is unavailable.
    if bd.getNumPartsScratched then
        return safeNumber(safe("scratchedParts", function() return bd:getNumPartsScratched() end, 0)) or 0
    end
    return 0
end


local function bodyPartBool(part, names)
    if not part then return false end
    for i = 1, #names do
        local fn = part[names[i]]
        if type(fn) == "function" then
            local ok, value = pcall(fn, part)
            if ok and value == true then return true end
        end
    end
    return false
end

local function bodyPartNumber(part, names)
    if not part then return 0 end
    for i = 1, #names do
        local fn = part[names[i]]
        if type(fn) == "function" then
            local ok, value = pcall(fn, part)
            value = ok and safeNumber(value, nil) or nil
            if value and value > 0 then return value end
        end
    end
    return 0
end

local function bodyPartBandageType(part)
    if not part then return "" end
    local names = { "getBandageType", "getBandageItem", "getBandageName" }
    for i = 1, #names do
        local fn = part[names[i]]
        if type(fn) == "function" then
            local ok, value = pcall(fn, part)
            if ok and value ~= nil and tostring(value) ~= "" and tostring(value) ~= "nil" then
                return tostring(value)
            end
        end
    end
    return ""
end

local function bodyPartManagedCare(part)
    if not part then return false, false end
    local managed = bodyPartBool(part, { "bandaged", "Bandaged", "isBandaged", "IsBandaged", "HasBandage", "hasBandage" })
        or bodyPartBool(part, { "stitched", "Stitched", "isStitched", "IsStitched", "HasStitches", "hasStitches" })
        or bodyPartBool(part, { "splint", "Splint", "isSplint", "IsSplint", "isSplinted", "IsSplinted", "HasSplint", "hasSplint" })
    if bodyPartNumber(part, { "getBandageLife", "getBandagePower", "getBandageHealth", "getStitchTime", "getStitchLife", "getSplintFactor", "getSplintTime", "getSplintLife" }) > 0 then managed = true end
    if bodyPartBandageType(part) ~= "" then managed = true end

    local followup = bodyPartBool(part, { "isBandageDirty", "IsBandageDirty", "bandageIsDirty", "BandageIsDirty", "isDirtyBandage", "IsDirtyBandage" })
    if bodyPartNumber(part, { "getBandageDirtyness", "getBandageDirtiness" }) > 0 then followup = true end
    return managed, followup
end

local function managedWoundStatus(actor)
    local status = { managed = 0, followup = 0, untreated = 0, source = "none" }
    local bd = bodyDamage(actor)
    local bpList = bd and bd.getBodyParts and safe("managedWoundStatus.bodyParts", function() return bd:getBodyParts() end, nil) or nil
    if bpList and bpList.size and bpList.get then
        local size = safeNumber(safe("managedWoundStatus.size", function() return bpList:size() end, 0)) or 0
        for i = 0, size - 1 do
            local part = safe("managedWoundStatus.get", function() return bpList:get(i) end, nil)
            if part then
                local managedCare, followup = bodyPartManagedCare(part)
                if managedCare then
                    if followup then
                        status.followup = status.followup + 1
                        status.source = status.source == "none" and "bodypart_followup" or status.source
                    else
                        status.managed = status.managed + 1
                        status.source = status.source == "none" and "bodypart_managed" or status.source
                    end
                end
            end
        end
    end
    return status
end

local function inventoryItems(actor)
    local out = {}
    if not actor or not actor.getInventory then return out end
    local inv = safe("getInventory", function() return actor:getInventory() end, nil)
    if not inv or not inv.getItems then return out end
    local items = safe("getItems", function() return inv:getItems() end, nil)
    if not items or not items.size or not items.get then return out end
    local size = safeNumber(safe("itemsSize", function() return items:size() end, 0)) or 0
    for i = 0, size - 1 do
        local item = safe("itemGet", function() return items:get(i) end, nil)
        if item then out[#out + 1] = item end
    end
    return out
end

local function itemType(item)
    if not item or not item.getFullType then return "" end
    return tostring(safe("itemFullType", function() return item:getFullType() end, "") or "")
end

local function itemMD(item)
    if not item or not item.getModData then return nil end
    return safe("itemModData", function() return item:getModData() end, nil)
end

local function copyPrimitiveTable(src, maxDepth, depth)
    if type(src) ~= "table" then return src end
    depth = depth or 0
    maxDepth = maxDepth or 2
    if depth >= maxDepth then return nil end
    local out, count = {}, 0
    for k, v in pairs(src) do
        count = count + 1
        if count > 48 then
            out.__truncated = true
            break
        end
        local kt = type(k)
        local key = (kt == "string" or kt == "number") and k or tostring(k)
        local vt = type(v)
        if vt == "number" or vt == "string" or vt == "boolean" then
            out[key] = v
        elseif vt == "table" then
            out[key] = copyPrimitiveTable(v, maxDepth, depth + 1)
        end
    end
    return out
end

local function scanHygiene(actor)
    local d = md(actor) or {}
    local h = nil
    if WolfBondHygieneCore and WolfBondHygieneCore.GetState then
        h = safe("HygieneCore.GetState", function() return WolfBondHygieneCore.GetState(actor) end, nil)
    end
    h = h or d
    local private = d.WolfBondPrivate or {}
    local bodyDirt = safeNumber(d.WolfBondBodyDirt or d.WolfBondBodyGrime or private.bodyGrime or private.bodyDirt or 0) or 0
    local bodyBlood = safeNumber(d.WolfBondBodyBlood or private.bodyBlood or 0) or 0
    local handDirt = safeNumber(h.WolfBondHandDirt or d.WolfBondDirtyHands or d.WolfBondHandDirt or 0) or 0
    local handBlood = safeNumber(h.WolfBondHandBlood or d.WolfBondHandBlood or 0) or 0
    local oral = safeNumber(h.WolfBondOralHygiene or d.WolfBondOralHygiene or 70) or 70
    local needsBrush = d.WolfBondNeedBrushTeeth == true or (private.needBrushTeeth == true)
    local needsCleanup = private.needsSceneShower == true or private.needsTABASCleanup == true
    local pressure = 0
    if WolfBondNails and WolfBondNails.getHygienePressure then
        pressure = safeNumber(safe("Nails.getHygienePressure", function() return WolfBondNails.getHygienePressure(actor) end, 0)) or 0
    end
    return {
        bodyDirt = round2(bodyDirt),
        bodyBlood = round2(bodyBlood),
        handDirt = round2(handDirt),
        handBlood = round2(handBlood),
        oralHygiene = round2(oral),
        needsBrushTeeth = needsBrush,
        needsCleanup = needsCleanup,
        nailsPressure = round2(pressure),
        needsHygiene = needsCleanup or needsBrush or bodyDirt >= 50 or bodyBlood >= 25 or handDirt >= 50 or handBlood >= 25 or oral <= 35 or pressure >= 35
    }
end

local function scanHealth(actor)
    local rawBleeding = bleedingParts(actor)
    local bitten = bittenParts(actor)
    local rawWounds = woundParts(actor)
    local managedStatus = managedWoundStatus(actor)
    local managedCount = safeNumber(managedStatus.managed, 0) or 0
    local followupCount = safeNumber(managedStatus.followup, 0) or 0
    local untreatedFromRecords = safeNumber(managedStatus.untreated, 0) or 0
    local rawTreatable = rawBleeding + rawWounds + untreatedFromRecords
    local unmanagedNonBite = rawTreatable
    if managedCount > 0 or followupCount > 0 then
        unmanagedNonBite = math.max(0, rawTreatable - managedCount - followupCount)
    end
    local bleeding = (unmanagedNonBite > 0 and rawBleeding > 0) and rawBleeding or 0
    local wounds = math.max(0, unmanagedNonBite - bleeding)
    local currentWounds = bleeding + bitten + wounds
    local health = bodyHealth(actor)
    local pain = moodValue(actor, "PAIN")
    local sickness = moodValue(actor, "SICKNESS")
    local fatigue = moodValue(actor, "FATIGUE")
    local endurance = moodValue(actor, "ENDURANCE")
    local thirst = moodValue(actor, "THIRST")
    local hunger = moodValue(actor, "HUNGER")

    -- v1.1 streamlined: no custom health-state authority. These fields remain
    -- shape-compatible for relationship/status consumers and reflect vanilla state only.
    local medicalNeedLevel = 0
    if currentWounds > 0 then
        medicalNeedLevel = 1.0
    elseif followupCount > 0 then
        medicalNeedLevel = 0.50
    elseif managedCount > 0 then
        medicalNeedLevel = 0.20
    elseif health > 0 and health < 55 then
        medicalNeedLevel = 0.65
    elseif pain >= 3 or pain >= 0.75 or sickness >= 3 or sickness >= 0.75 then
        medicalNeedLevel = 0.65
    elseif health > 0 and health < 70 then
        medicalNeedLevel = 0.35
    elseif pain > 0.55 or sickness > 0.45 then
        medicalNeedLevel = 0.35
    end

    return {
        overallHealth = round2(health),
        bleedingParts = bleeding,
        rawBleedingParts = rawBleeding,
        bittenParts = bitten,
        woundParts = wounds,
        rawWoundParts = rawWounds,
        currentWounds = currentWounds,
        unmanagedWoundParts = currentWounds,
        managedWoundParts = managedCount,
        woundFollowupParts = followupCount,
        woundCareSource = managedStatus.source,
        hasCurrentWound = currentWounds > 0,
        hasManagedWound = managedCount > 0,
        hasWoundFollowup = followupCount > 0,
        pain = round2(pain),
        sickness = round2(sickness),
        fatigue = round2(fatigue),
        endurance = round2(endurance),
        thirst = round2(thirst),
        hunger = round2(hunger),
        respiratoryExposure = 0,
        giSymptomLevel = 0,
        wellnessSymptomLevel = 0,
        bloodLossWeakness = 0,
        activeLimbLimits = {},
        hasUrgentBodyPart = false,
        medicalNeedLevel = round2(medicalNeedLevel),
        needsMedical = medicalNeedLevel > 0,
        needsRest = fatigue > 0.65 or endurance < 0.25
    }
end

local function isFemalePregnancyCarrier(actor)
    if not actor then return false end
    if WolfBondPregnancyCore and WolfBondPregnancyCore.IsFemaleCarrier then
        local female = safe("PregnancyCore.IsFemaleCarrier", function() return WolfBondPregnancyCore.IsFemaleCarrier(actor) end, nil)
        if female ~= nil then return female == true end
    end
    if actor.isFemale then
        local female = safe("pregnancy actor:isFemale", function() return actor:isFemale() end, nil)
        if female ~= nil then return female == true end
    end
    if actor.getDescriptor then
        local desc = safe("pregnancy descriptor", function() return actor:getDescriptor() end, nil)
        if desc and desc.isFemale then
            local female = safe("pregnancy descriptor:isFemale", function() return desc:isFemale() end, nil)
            if female ~= nil then return female == true end
        end
    end
    return false
end

local function inactivePregnancyState()
    return {
        active = false,
        source = "female_carrier_required",
        month = nil,
        trimester = nil,
        progress01 = 0,
        stage = "none",
        laborPending = false,
        postpartum = false,
        postpartumDay = 0,
        birthCompleted = false,
        babyCareHandoffReady = false,
        lastSymptom = nil,
        currentCraving = nil,
        restCare = nil,
        prenatalCareScore = 0,
        lactationActive = false,
        lactationLevel = 0,
        morph = {}
    }
end

local function scanPregnancy(actor)
    if isFemalePregnancyCarrier(actor) ~= true then
        return inactivePregnancyState()
    end
    if WolfBondPregnancyCore and WolfBondPregnancyCore.WriteUnifiedState then
        local unified = safe("PregnancyCore.WriteUnifiedState", function() return WolfBondPregnancyCore.WriteUnifiedState(actor) end, nil)
        if unified then return unified end
    elseif WolfBondPregnancyCore and WolfBondPregnancyCore.GetUnifiedState then
        local unified = safe("PregnancyCore.GetUnifiedState", function() return WolfBondPregnancyCore.GetUnifiedState(actor) end, nil)
        if unified then return unified end
    end

    local d = md(actor) or {}
    local core = d.WolfBondPregnancyState or {}
    local private = d.WolfBondPrivatePregnancy or {}
    local feature = d.WolfBondPregnancyFeatureBridge or {}
    local morph = d.WolfBondPregnancyMorphBridge or d.WolfBondPregnancyMorph or {}
    local lactation = d.WolfBondLactationState or {}
    local active = core.active == true or private.pregnant == true or feature.pregnant == true
    local clockProgress = nil
    if core.active == true and core.startedWorldAgeHours and core.gestationHours and safeNumber(core.gestationHours, 0) > 0 then
        clockProgress = clamp((nowHours() - (safeNumber(core.startedWorldAgeHours, nowHours()) or nowHours())) / (safeNumber(core.gestationHours, 1) or 1), 0, 1)
    end
    local source = nil
    if feature.pregnant == true or feature.postpartum == true or feature.birthCompleted == true then
        source = "PregnancyFeatureBridge"
    elseif core.active == true or core.postpartum == true then
        source = "PregnancyCore"
    elseif private.pregnant == true or private.stage == "born" then
        source = "PrivatePlatform"
    end
    local featureProgress = safeNumber(feature.progress01, nil)
    local progress = featureProgress or safeNumber(core.progress or 0) or 0
    if clockProgress and clockProgress > progress then progress = clockProgress end
    local month = safeNumber(feature.month or feature.debugMonth or nil)
    if (not month or (clockProgress and clockProgress > (featureProgress or 0))) and progress > 0 then
        month = clamp(math.floor(progress * 9) + 1, 1, 9)
    end
    local trimester = safeNumber(core.trimester or nil)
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
        active = active,
        source = source,
        month = month,
        trimester = trimester,
        progress01 = round2(progress),
        stage = stage,
        laborPending = feature.laborPending == true or core.inLabor == true or private.birthPending == true or clockLabor == true,
        postpartum = feature.postpartum == true or core.postpartum == true or private.stage == "born",
        postpartumDay = safeNumber(feature.postpartumDay or 0) or 0,
        birthCompleted = feature.birthCompleted == true or private.stage == "born" or core.lastBirthSucceeded == true,
        babyCareHandoffReady = feature.babyCareHandoffReady == true or private.birthNeedsBabyCareHandoff == true,
        lastSymptom = feature.lastSymptomKey,
        currentCraving = feature.currentCravingKey,
        restCare = feature.lastRestCareLabel,
        prenatalCareScore = safeNumber(feature.prenatalCareScore or 0) or 0,
        lactationActive = lactation.active == true,
        lactationLevel = safeNumber(lactation.level or 0) or 0,
        morph = copyPrimitiveTable(morph, 2)
    }
end



-- v0.8: Family inventory items can represent the same child in different ways:
--   * WolfBondBabyCare physical/pacifier item = holdable infant care object
--   * WolfBond.ChildProfile notebook item = save-safe/logical child profile marker
-- Count by childId where possible so a pacifier baby + notebook profile does not
-- become two babies/two children in the Family State Hub.
local function childhoodItemRole(item)
    if WolfBondChildhood and WolfBondChildhood.GetItemRole then
        local role = safe("Childhood.GetItemRole", function() return WolfBondChildhood.GetItemRole(item) end, nil)
        if role then return tostring(role) end
    end
    local imd = itemMD(item) or {}
    if imd.WolfBondChildhoodRecordRole then return tostring(imd.WolfBondChildhoodRecordRole) end
    local ft = itemType(item)
    if ft == "WolfBond.ChildProfile" then return "child_profile_marker" end
    if imd.WolfBondChildhoodRetiredBabyCarrier == true then return "retired_baby_carrier" end
    if imd.WolfBondBabyCare and imd.WolfBondBabyCare.childId then return "physical_baby_carrier" end
    if imd.WolfBondChildhood then return "childhood_record_item" end
    return "unknown"
end

local function isChildProfileLike(item, role)
    local ft = itemType(item)
    role = tostring(role or childhoodItemRole(item) or "")
    return ft == "WolfBond.ChildProfile"
        or role == "child_profile_marker"
        or role == "childhood_memory"
        or role == "retired_duplicate_child_profile"
end

local function isRetiredDuplicateChildItem(role)
    role = tostring(role or "")
    return role == "retired_duplicate_child_profile"
        or role == "duplicate_child_profile"
        or role == "retired_duplicate_child_record"
end

local function childIdFromRecordOrItem(record, item)
    if record then
        if record.childId ~= nil and tostring(record.childId) ~= "" then return tostring(record.childId) end
        if record.id ~= nil and tostring(record.id) ~= "" then return tostring(record.id) end
    end
    local imd = itemMD(item) or {}
    if imd.WolfBondChildID ~= nil and tostring(imd.WolfBondChildID) ~= "" then return tostring(imd.WolfBondChildID) end
    if imd.WolfBondBabyCare and imd.WolfBondBabyCare.childId ~= nil and tostring(imd.WolfBondBabyCare.childId) ~= "" then
        return tostring(imd.WolfBondBabyCare.childId)
    end
    if imd.WolfBondChildhood and imd.WolfBondChildhood.childId ~= nil and tostring(imd.WolfBondChildhood.childId) ~= "" then
        return tostring(imd.WolfBondChildhood.childId)
    end
    return nil
end

local function isPhysicalBabyCareItem(item, role)
    if isChildProfileLike(item, role) then return false end

    local imd = itemMD(item) or {}
    local childhoodRecord = imd.WolfBondChildhood

    -- v0.8a:
    -- A converted BabyCare item can remain as a WolfBondBabyCare.Baby_03 inventory record
    -- after Childhood has aged it into a toddler/child profile. That record is no longer
    -- a holdable infant, even if BabyCare still recognizes the item type.
    --
    -- Keep counting true infants/newborn carriers, but do not count converted toddler/child
    -- records as physical babies. This prevents the pacifier/notebook pair from displaying as
    -- babyCount=1 AND childCount=1 for the same non-infant child.
    if childhoodRecord then
        local recAge = safeNumber(childhoodRecord.age or childhoodRecord.ageYears or 0) or 0
        local recStage = tostring(childhoodRecord.stage or "")
        local recConverted = childhoodRecord.converted == true
            or childhoodRecord.pendingActor == true
            or childhoodRecord.role == "child"
            or childhoodRecord.familyRole == "child"

        if recConverted or recAge >= 1 or (recStage ~= "" and recStage ~= "baby" and recStage ~= "newborn" and recStage ~= "infant") then
            return false
        end
    end

    local isBaby = false
    local isCarrier = false
    if WolfBondBabyCare and WolfBondBabyCare.IsBabyItem then
        isBaby = safe("BabyCare.IsBabyItem", function() return WolfBondBabyCare.IsBabyItem(item) end, false) == true
    end
    if WolfBondBabyCare and WolfBondBabyCare.IsCarrierItem then
        isCarrier = safe("BabyCare.IsCarrierItem", function() return WolfBondBabyCare.IsCarrierItem(item) end, false) == true
    end

    if isBaby then return true end
    if isCarrier and imd.WolfBondBabyCare then return true end
    if imd.WolfBondBaby == true then return true end
    if imd.WolfBondBabyState and not imd.WolfBondChildhood then return true end
    if imd.WolfBondBabyCare and imd.WolfBondBabyCare.isBaby == true and not imd.WolfBondChildhood then return true end
    return false
end

local function scanBabyCare(actor)
    local count, hungry, diaper, cold, crying = 0, 0, 0, 0, 0
    local worstReason = nil
    local latestName = nil
    local skippedProfileMarkers = 0
    local duplicatePhysicalItems = 0
    local seen = {}
    local items = inventoryItems(actor)

    for i = 1, #items do
        local item = items[i]
        local role = childhoodItemRole(item)

        if isChildProfileLike(item, role) then
            skippedProfileMarkers = skippedProfileMarkers + 1
        elseif isPhysicalBabyCareItem(item, role) then
            local imd = itemMD(item) or {}
            local state = nil
            if WolfBondBabyCare and WolfBondBabyCare.GetBabyState then
                state = safe("BabyCare.GetBabyState", function() return WolfBondBabyCare.GetBabyState(item) end, nil)
            end
            state = state or imd.WolfBondBabyCare or imd.WolfBondBabyState or {}

            local childId = childIdFromRecordOrItem(imd.WolfBondChildhood, item)
            local key = childId and ("child:" .. tostring(childId)) or ("physical:" .. itemType(item) .. ":" .. tostring(item))

            if seen[key] then
                duplicatePhysicalItems = duplicatePhysicalItems + 1
            else
                seen[key] = true
                count = count + 1

                local reason = state.cryingReason
                if WolfBondBabyCare and WolfBondBabyCare.DecideCryingReason then
                    reason = safe("BabyCare.DecideCryingReason", function() return WolfBondBabyCare.DecideCryingReason(state) end, reason)
                end
                if reason and reason ~= "none" then
                    crying = crying + 1
                    worstReason = worstReason or tostring(reason)
                end

                local feedH = 0
                if WolfBondBabyCare and WolfBondBabyCare.HoursSinceFed then
                    feedH = safeNumber(safe("BabyCare.HoursSinceFed", function() return WolfBondBabyCare.HoursSinceFed(item) end, 0)) or 0
                else
                    feedH = safeNumber(state.hoursSinceFed or 0) or 0
                end

                if feedH >= 4 or state.hunger == true or reason == "hungry" then hungry = hungry + 1 end
                if state.diaperDirty == true or state.needsDiaper == true or reason == "diaper" then diaper = diaper + 1 end
                if state.temperatureState == "cold" or state.temperatureState == "hot" or state.warmthIssue == true or reason == "cold" or reason == "hot" then cold = cold + 1 end

                latestName = latestName
                    or (WolfBondBabyCare and WolfBondBabyCare.GetBabyDisplayName and safe("BabyCare.GetBabyDisplayName", function() return WolfBondBabyCare.GetBabyDisplayName(item) end, nil))
                    or state.babyName
                    or state.name
            end
        end
    end

    return {
        count = count,
        hasBaby = count > 0,
        hungryCount = hungry,
        diaperNeedCount = diaper,
        temperatureNeedCount = cold,
        cryingCount = crying,
        worstCryingReason = worstReason,
        latestName = latestName,
        skippedProfileMarkers = skippedProfileMarkers,
        duplicatePhysicalItems = duplicatePhysicalItems,
        careNeed = clamp((hungry * 0.35) + (diaper * 0.25) + (cold * 0.25) + (crying * 0.15), 0, 1)
    }
end

local function scanChildhood(actor)
    local count = 0
    local youngestAge = nil
    local youngestStage = nil
    local maxStress = 0
    local maxComfort = 0
    local latestName = nil
    local profileMarkerCount = 0
    local physicalBabyCarrierCount = 0
    local duplicateRecordCount = 0
    local retiredDuplicateCount = 0
    local seen = {}
    local items = inventoryItems(actor)

    for i = 1, #items do
        local item = items[i]
        local role = childhoodItemRole(item)
        local record = nil

        if WolfBondChildhood and WolfBondChildhood.GetRecord then
            record = safe("Childhood.GetRecord", function() return WolfBondChildhood.GetRecord(item) end, nil)
        end

        local imd = itemMD(item) or {}
        record = record or imd.WolfBondChildhood

        if isRetiredDuplicateChildItem(role) then
            retiredDuplicateCount = retiredDuplicateCount + 1
        elseif record and (record.familyRole == "child" or record.noAdultContent == true or record.childId ~= nil) then
            local childId = childIdFromRecordOrItem(record, item)
            local key = childId and ("child:" .. tostring(childId)) or ("record:" .. itemType(item) .. ":" .. tostring(item))

            if role == "child_profile_marker" or itemType(item) == "WolfBond.ChildProfile" then
                profileMarkerCount = profileMarkerCount + 1
            elseif role == "physical_baby_carrier" or role == "retired_baby_carrier" then
                physicalBabyCarrierCount = physicalBabyCarrierCount + 1
            end

            if seen[key] then
                duplicateRecordCount = duplicateRecordCount + 1
            else
                seen[key] = true
                count = count + 1

                if WolfBondChildhood and WolfBondChildhood.UpdateRecordAging then
                    safe("Childhood.UpdateRecordAging", function() WolfBondChildhood.UpdateRecordAging(record) end, nil)
                end

                local age = nil
                if WolfBondChildhood and WolfBondChildhood.CalculateAge then
                    age = safeNumber(safe("Childhood.CalculateAge", function() return WolfBondChildhood.CalculateAge(record) end, nil))
                end
                age = age or safeNumber(record.age or record.ageYears or 0) or 0

                local stage = record.stage
                if WolfBondChildhood and WolfBondChildhood.GetChildStage then
                    stage = safe("Childhood.GetChildStage", function() return WolfBondChildhood.GetChildStage(age) end, stage)
                end

                if youngestAge == nil or age < youngestAge then
                    youngestAge = age
                    youngestStage = stage
                end

                maxStress = math.max(maxStress, safeNumber(record.stress or record.familyStress or 0) or 0)
                maxComfort = math.max(maxComfort, safeNumber(record.comfort or record.toyComfort or 0) or 0)
                latestName = latestName or record.name or record.childName
            end
        end
    end

    return {
        count = count,
        hasChildProfile = count > 0,
        youngestAge = youngestAge,
        youngestStage = youngestStage,
        highestStress = round2(maxStress),
        highestComfort = round2(maxComfort),
        latestName = latestName,
        profileMarkerCount = profileMarkerCount,
        physicalBabyCarrierCount = physicalBabyCarrierCount,
        duplicateRecordCount = duplicateRecordCount,
        retiredDuplicateCount = retiredDuplicateCount,
        careNeed = clamp((count > 0 and 0.15 or 0) + (maxStress / 100.0) - (maxComfort / 200.0), 0, 1)
    }
end

local function scanRelationship(actor, partner)
    local result = {
        available = false,
        desireScore = nil,
        affinity = nil,
        longing = nil,
        longingScore = nil,
        consentChance = nil,
        contextSafety = nil,
        readinessReason = nil,
        lastOutcomeCategory = nil,
        intimacyLayerEnabled = false,
        intimacyLayerReason = "not_loaded"
    }

    local WBR = rawget(_G, "WolfBondRelationship")
    if not WBR then
        WBR = requireOptional("WolfBondRelationship/WBR_Config")
    end
    local State = WBR and WBR.State or requireOptional("WolfBondRelationship/WBR_State")
    local Scorer = WBR and WBR.Scorer or requireOptional("WolfBondRelationship/WBR_Scorer")
    if State or Scorer then result.available = true end

    local score = nil
    if Scorer and Scorer.ScoreCharacter then
        score = safe("WBR.ScoreCharacter", function() return Scorer.ScoreCharacter(actor, partner) end, nil)
    elseif State and State.GetScore then
        score = safe("WBR.GetScore", function() return State.GetScore(actor) end, nil)
    end

    if score then
        result.desireScore = round2(score.total or 0)
        result.affinity = round2(score.affinity or 0)
        result.longing = round2(score.longing or 0)
        result.longingScore = round2(score.longingScore or 0)
        result.contextSafety = score.context and round2(score.context.safety or 0) or nil
    end

    if State and partner and State.GetPair then
        local pair = safe("WBR.GetPair", function() return State.GetPair(actor, partner) end, nil)
        if pair then
            result.affinity = round2(pair.affinity or result.affinity or 0)
            result.longing = round2(pair.longing or result.longing or 0)
            if pair.outcomes and pair.outcomes.last then
                result.lastOutcomeCategory = pair.outcomes.last.category
            end
        end
    end

    if Scorer and Scorer.ConsentChance and partner then
        local consent = safe("WBR.ConsentChance", function() return Scorer.ConsentChance(actor, partner, nil) end, nil)
        if consent then
            result.consentChance = round2(consent.chance or 0)
            result.readinessReason = consent.reason
            result.contextSafety = result.contextSafety or round2(consent.safety or 0)
        end
    end

    local WBI = rawget(_G, "WolfBondIntimacy")
    if not WBI then WBI = requireOptional("WolfBondIntimacy/WBI_Init") end
    if WBI then
        result.intimacyLayerEnabled = WBI.IsEnabled and WBI.IsEnabled() == true or false
        result.intimacyLayerReason = (WBI.GetStatus and safe("WBI.GetStatus", function()
            local st = WBI.GetStatus()
            return st and st.reason or nil
        end, nil)) or (WBI.API_ONLY and "api_only_baseline" or "unknown")
    end

    return result
end

local function scanBond(actor)
    local st = WolfBond and WolfBond.ensureState and WolfBond.ensureState(actor) or nil
    local b = st and st.bond or {}
    return {
        warmth = round2(b.warmth or 0),
        affection = round2(b.affection or 0),
        comfort = round2(b.comfort or 0),
        separationStress = round2(b.separationStress or 0),
        panicBond = round2(b.panicBond or 0),
        stressBond = round2(b.stressBond or 0),
        protectionDrive = round2(b.protectionDrive or 0),
        ringComfort = round2(b.ringComfort or 0),
        sharedExhaustion = round2(b.sharedExhaustion or 0)
    }
end

local function scanWeatherSituation(spouseA, spouseB)
    local rain = false
    if RainManager and RainManager.isRaining then
        rain = safe("RainManager.isRaining", function() return RainManager.isRaining() end, false) == true
    end
    local temperature = nil
    if getClimateManager then
        local cm = safe("getClimateManager", function() return getClimateManager() end, nil)
        if cm and cm.getAirTemperatureForCharacter then
            temperature = safeNumber(safe("airTempA", function() return cm:getAirTemperatureForCharacter(spouseA) end, nil), nil)
        elseif cm and cm.getTemperature then
            temperature = safeNumber(safe("temperature", function() return cm:getTemperature() end, nil), nil)
        end
    end
    local hour = nil
    if getGameTime and getGameTime() and getGameTime().getTimeOfDay then
        hour = safeNumber(safe("timeOfDay", function() return getGameTime():getTimeOfDay() end, nil), nil)
    end
    local dark = hour ~= nil and (hour < 6.0 or hour > 20.5) or false
    local za = zombieCountNear(spouseA, 12)
    local zb = zombieCountNear(spouseB, 12)
    local outsideA = isOutside(spouseA)
    local outsideB = isOutside(spouseB)
    local cold = temperature ~= nil and temperature <= 5
    local hot = temperature ~= nil and temperature >= 30
    local exposedWeather = (rain or cold or hot) and (outsideA or outsideB)
    return {
        raining = rain,
        temperatureC = temperature and round2(temperature) or nil,
        cold = cold,
        hot = hot,
        dark = dark,
        outsideA = outsideA,
        outsideB = outsideB,
        exposedWeather = exposedWeather,
        zombiesNearA = za,
        zombiesNearB = zb,
        breachDanger = za > 0 or zb > 0,
        environmentStress = clamp((exposedWeather and 0.25 or 0) + (dark and 0.10 or 0) + ((za + zb) * 0.12), 0, 1)
    }
end

local function actorSnapshot(actor, partner, role)
    local health = scanHealth(actor)
    local hygiene = scanHygiene(actor)
    local pregnancy = scanPregnancy(actor)
    local baby = scanBabyCare(actor)
    local child = scanChildhood(actor)
    local relationship = scanRelationship(actor, partner)
    local bond = scanBond(actor)

    local familyCareNeed = clamp((baby.careNeed or 0) + (child.careNeed or 0) + (pregnancy.active and 0.20 or 0) + (pregnancy.postpartum and 0.25 or 0), 0, 1)
    local medicalNeed = safeNumber(health.medicalNeedLevel or nil)
    if medicalNeed == nil then
        medicalNeed = health.needsMedical == true and 1 or 0
    end
    local hygieneNeed = hygiene.needsHygiene == true and 1 or 0
    local restNeed = health.needsRest == true and 1 or 0

    return {
        role = role,
        key = actorKey(actor),
        name = actorName(actor),
        partnerKey = partner and actorKey(partner) or nil,
        partnerName = partner and actorName(partner) or nil,
        bond = bond,
        relationship = relationship,
        health = health,
        hygiene = hygiene,
        pregnancy = pregnancy,
        baby = baby,
        child = child,
        needs = {
            medical = medicalNeed,
            hygiene = hygieneNeed,
            rest = restNeed,
            familyCare = round2(familyCareNeed),
            hunger = health.hunger,
            thirst = health.thirst
        }
    }
end

local function writeActorSnapshot(actor, partner, snapshot, actorBlock)
    local d = md(actor)
    if not d then return end

    local partnerBlock = nil
    if actorBlock and snapshot and snapshot.spouseA and actorBlock.role == "spouseB" then
        partnerBlock = snapshot.spouseA
    elseif actorBlock and snapshot and snapshot.spouseB and actorBlock.role == "spouseA" then
        partnerBlock = snapshot.spouseB
    end

    local signals = {
        version = Hub.version,
        updatedHours = snapshot.updatedHours,
        pairId = snapshot.pair and snapshot.pair.pairId or nil,
        selfRole = actorBlock and actorBlock.role or nil,
        selfKey = actorBlock and actorBlock.key or nil,
        selfName = actorBlock and actorBlock.name or nil,
        spouseKey = actorBlock and actorBlock.partnerKey or nil,
        spouseName = actorBlock and actorBlock.partnerName or nil,
        distance = snapshot.pair and snapshot.pair.distance or nil,
        sameRoom = snapshot.pair and snapshot.pair.sameRoom or false,
        sameBuilding = snapshot.pair and snapshot.pair.sameBuilding or false,
        breachDanger = snapshot.situation and snapshot.situation.breachDanger or false,

        desireScore = actorBlock and actorBlock.relationship and actorBlock.relationship.desireScore or nil,
        affinity = actorBlock and actorBlock.relationship and actorBlock.relationship.affinity or nil,
        longing = actorBlock and actorBlock.relationship and actorBlock.relationship.longing or nil,
        consentChance = actorBlock and actorBlock.relationship and actorBlock.relationship.consentChance or nil,
        intimacyLayerEnabled = actorBlock and actorBlock.relationship and actorBlock.relationship.intimacyLayerEnabled or false,
        intimacyLayerReason = actorBlock and actorBlock.relationship and actorBlock.relationship.intimacyLayerReason or "unknown",

        pregnant = actorBlock and actorBlock.pregnancy and actorBlock.pregnancy.active or false,
        pregnancyMonth = actorBlock and actorBlock.pregnancy and actorBlock.pregnancy.month or nil,
        pregnancyStage = actorBlock and actorBlock.pregnancy and actorBlock.pregnancy.stage or "none",
        postpartum = actorBlock and actorBlock.pregnancy and actorBlock.pregnancy.postpartum or false,

        partnerPregnant = partnerBlock and partnerBlock.pregnancy and partnerBlock.pregnancy.active or false,
        partnerPregnancyMonth = partnerBlock and partnerBlock.pregnancy and partnerBlock.pregnancy.month or nil,
        partnerPostpartum = partnerBlock and partnerBlock.pregnancy and partnerBlock.pregnancy.postpartum or false,

        hasBaby = actorBlock and actorBlock.baby and actorBlock.baby.hasBaby or false,
        babyCount = actorBlock and actorBlock.baby and actorBlock.baby.count or 0,
        babyCareNeed = actorBlock and actorBlock.baby and actorBlock.baby.careNeed or 0,
        childCount = actorBlock and actorBlock.child and actorBlock.child.count or 0,
        childCareNeed = actorBlock and actorBlock.child and actorBlock.child.careNeed or 0,

        familyCareNeed = actorBlock and actorBlock.needs and actorBlock.needs.familyCare or 0,
        medicalNeed = actorBlock and actorBlock.needs and actorBlock.needs.medical or 0,
        hygieneNeed = actorBlock and actorBlock.needs and actorBlock.needs.hygiene or 0,
        restNeed = actorBlock and actorBlock.needs and actorBlock.needs.rest or 0,

        partnerFamilyCareNeed = partnerBlock and partnerBlock.needs and partnerBlock.needs.familyCare or 0,
        partnerMedicalNeed = partnerBlock and partnerBlock.needs and partnerBlock.needs.medical or 0,
        partnerHygieneNeed = partnerBlock and partnerBlock.needs and partnerBlock.needs.hygiene or 0,
        partnerRestNeed = partnerBlock and partnerBlock.needs and partnerBlock.needs.rest or 0,

        protectionDrive = actorBlock and actorBlock.bond and actorBlock.bond.protectionDrive or 0,
        separationStress = actorBlock and actorBlock.bond and actorBlock.bond.separationStress or 0,
        sharedExhaustion = actorBlock and actorBlock.bond and actorBlock.bond.sharedExhaustion or 0,
        environmentStress = snapshot.situation and snapshot.situation.environmentStress or 0
    }

    d.WolfBondFamilySignals = signals
    d.WolfBondFamilySnapshot = {
        version = Hub.version,
        updatedHours = snapshot.updatedHours,
        pair = snapshot.pair,
        situation = snapshot.situation,
        self = actorBlock,
        partner = partnerBlock,
        family = snapshot.family
    }

    local st = WolfBond and WolfBond.ensureState and WolfBond.ensureState(actor) or nil
    if st then
        st.family = d.WolfBondFamilySnapshot
        st.familySignals = signals
        st.lastUpdatedHours = snapshot.updatedHours
    end

    -- Read-only cross-module mirrors. These give old modules one place to look
    -- without being allowed to own animation, birth, movement, or Relax.
    d.WolfBondMatureSignals = d.WolfBondMatureSignals or {}
    d.WolfBondMatureSignals.familyState = signals
end

local function callRelationshipUpdater(spouseA, spouseB)
    local WBR = rawget(_G, "WolfBondRelationship")
    local Updater = WBR and WBR.PassiveUpdater or requireOptional("WolfBondRelationship/WBR_PassiveUpdater")
    if Updater and Updater.UpdatePair then
        safe("WBR.PassiveUpdater.UpdatePair", function() Updater.UpdatePair(spouseA, spouseB) end, nil)
    end
end

function Hub.BuildSnapshot(source)
    local pair, spouseA, spouseB = getActivePair()
    if not pair then return nil, "no_active_pair" end
    if not spouseA or not spouseB then return nil, "pair_characters_not_available" end

    -- Let the old passive bond tracker refresh first. It only changes WolfBond bond numbers.
    if WolfBond and WolfBond.State and WolfBond.State.evaluatePair then
        safe("WolfBond.State.evaluatePair", function() WolfBond.State.evaluatePair("FamilyStateHub:" .. tostring(source or "update")) end, nil)
    end

    -- Let RelationshipCore update longing/desire against the real spouse object.
    callRelationshipUpdater(spouseA, spouseB)

    local dist = distance2d(spouseA, spouseB)
    local situation = scanWeatherSituation(spouseA, spouseB)

    local snapshot = {
        version = Hub.version,
        source = tostring(source or "manual"),
        updatedHours = nowHours(),
        pair = {
            pairId = pair.pairId,
            spouseAKey = pair.spouseAKey,
            spouseBKey = pair.spouseBKey,
            spouseAName = pair.spouseAName,
            spouseBName = pair.spouseBName,
            distance = round2(dist),
            sameRoom = sameRoom(spouseA, spouseB),
            sameBuilding = sameBuilding(spouseA, spouseB),
            proximityBand = dist <= 2.5 and "close" or dist <= 8 and "near" or dist <= 18 and "spaced" or "separated"
        },
        situation = situation,
        spouseA = nil,
        spouseB = nil,
        family = {}
    }

    snapshot.spouseA = actorSnapshot(spouseA, spouseB, "spouseA")
    snapshot.spouseB = actorSnapshot(spouseB, spouseA, "spouseB")

    local a = snapshot.spouseA
    local b = snapshot.spouseB
    snapshot.family = {
        hasPregnancy = (a.pregnancy and a.pregnancy.active) or (b.pregnancy and b.pregnancy.active) or false,
        hasPostpartum = (a.pregnancy and a.pregnancy.postpartum) or (b.pregnancy and b.pregnancy.postpartum) or false,
        hasBaby = (a.baby and a.baby.hasBaby) or (b.baby and b.baby.hasBaby) or false,
        babyCount = (a.baby and a.baby.count or 0) + (b.baby and b.baby.count or 0),
        childCount = (a.child and a.child.count or 0) + (b.child and b.child.count or 0),
        careNeed = round2(clamp((a.needs.familyCare or 0) + (b.needs.familyCare or 0), 0, 1)),
        medicalNeed = round2(clamp((a.needs.medical or 0) + (b.needs.medical or 0), 0, 1)),
        hygieneNeed = round2(clamp((a.needs.hygiene or 0) + (b.needs.hygiene or 0), 0, 1)),
        restNeed = round2(clamp((a.needs.rest or 0) + (b.needs.rest or 0), 0, 1)),
        protectionNeed = round2(clamp((situation.breachDanger and 0.55 or 0) + ((a.needs.medical or 0) + (b.needs.medical or 0)) * 0.25 + ((a.needs.familyCare or 0) + (b.needs.familyCare or 0)) * 0.20, 0, 1)),
        relaxRecommendation = "hold"
    }

    if situation.breachDanger then
        snapshot.family.relaxRecommendation = "defend"
    elseif snapshot.family.medicalNeed >= 0.5 then
        snapshot.family.relaxRecommendation = "medical_or_rest"
    elseif snapshot.family.careNeed >= 0.45 then
        snapshot.family.relaxRecommendation = "family_care"
    elseif snapshot.family.hygieneNeed >= 0.5 then
        snapshot.family.relaxRecommendation = "hygiene"
    elseif snapshot.family.restNeed >= 0.5 then
        snapshot.family.relaxRecommendation = "rest"
    end

    Hub.lastSnapshot = snapshot
    writeActorSnapshot(spouseA, spouseB, snapshot, snapshot.spouseA)
    writeActorSnapshot(spouseB, spouseA, snapshot, snapshot.spouseB)

    log("updated source=" .. tostring(source) .. " band=" .. tostring(snapshot.pair.proximityBand) .. " familyCare=" .. tostring(snapshot.family.careNeed) .. " relax=" .. tostring(snapshot.family.relaxRecommendation))
    return snapshot, "updated"
end

function Hub.Update(source)
    if WolfBond.Config and WolfBond.Config.familyStateHubEnabled ~= true then return nil, "disabled" end
    return Hub.BuildSnapshot(source or "Update")
end

function Hub.GetSnapshot()
    if not Hub.lastSnapshot then Hub.Update("GetSnapshot") end
    return Hub.lastSnapshot
end

function Hub.GetActorSignals(actor)
    local d = md(actor)
    return d and d.WolfBondFamilySignals or nil
end

function Hub.GetActorSnapshot(actor)
    local d = md(actor)
    return d and d.WolfBondFamilySnapshot or nil
end

function Hub.GetRelaxRecommendation(actor)
    local signals = Hub.GetActorSignals(actor)
    if not signals then
        Hub.Update("GetRelaxRecommendation")
        signals = Hub.GetActorSignals(actor)
    end
    local snap = Hub.GetActorSnapshot(actor)
    if snap and snap.family and snap.family.relaxRecommendation then return snap.family.relaxRecommendation, snap.family end
    return "hold", nil
end

local function printActorBlock(label, block)
    if not block then
        print(label .. ": nil")
        return
    end
    local rel = block.relationship or {}
    local preg = block.pregnancy or {}
    local baby = block.baby or {}
    local child = block.child or {}
    local needs = block.needs or {}
    local bond = block.bond or {}
    print(label .. " " .. tostring(block.name)
        .. " desire=" .. tostring(rel.desireScore)
        .. " affinity=" .. tostring(rel.affinity)
        .. " longing=" .. tostring(rel.longing)
        .. " comfort=" .. tostring(bond.comfort)
        .. " protection=" .. tostring(bond.protectionDrive)
        .. " pregnant=" .. tostring(preg.active)
        .. " stage=" .. tostring(preg.stage)
        .. " babyCount=" .. tostring(baby.count)
        .. " childCount=" .. tostring(child.count)
        .. " babySkipProfiles=" .. tostring(baby.skippedProfileMarkers)
        .. " childProfiles=" .. tostring(child.profileMarkerCount)
        .. " childDupes=" .. tostring(child.duplicateRecordCount)
        .. " needs[med/hyg/rest/family]=" .. tostring(needs.medical) .. "/" .. tostring(needs.hygiene) .. "/" .. tostring(needs.rest) .. "/" .. tostring(needs.familyCare))
end

function Hub.PrintSnapshot(source)
    local snapshot, reason = Hub.Update(source or "context_print")
    print("===== WolfBond Family State Hub " .. tostring(Hub.version) .. " =====")
    if not snapshot then
        print("No snapshot: " .. tostring(reason))
        print("===== End WolfBond Family State Hub =====")
        return false
    end
    print("pair=" .. tostring(snapshot.pair.pairId)
        .. " distance=" .. tostring(snapshot.pair.distance)
        .. " band=" .. tostring(snapshot.pair.proximityBand)
        .. " sameRoom=" .. tostring(snapshot.pair.sameRoom)
        .. " sameBuilding=" .. tostring(snapshot.pair.sameBuilding))
    print("situation rain=" .. tostring(snapshot.situation.raining)
        .. " tempC=" .. tostring(snapshot.situation.temperatureC)
        .. " dark=" .. tostring(snapshot.situation.dark)
        .. " breach=" .. tostring(snapshot.situation.breachDanger)
        .. " envStress=" .. tostring(snapshot.situation.environmentStress))
    printActorBlock("SpouseA", snapshot.spouseA)
    printActorBlock("SpouseB", snapshot.spouseB)
    print("family care=" .. tostring(snapshot.family.careNeed)
        .. " medical=" .. tostring(snapshot.family.medicalNeed)
        .. " hygiene=" .. tostring(snapshot.family.hygieneNeed)
        .. " rest=" .. tostring(snapshot.family.restNeed)
        .. " protect=" .. tostring(snapshot.family.protectionNeed)
        .. " relax=" .. tostring(snapshot.family.relaxRecommendation))
    print("Note: Hub v0.8a is read-only. It separates active infant carriers from converted child/profile records, publishes shared signals, and does not move companions, start animations, force birth, or override Relax.")
    print("===== End WolfBond Family State Hub =====")
    return true
end

function Hub.OnMinute()
    if WolfBond.Config and WolfBond.Config.familyStateHubEnabled ~= true then return end
    Hub.Update("EveryOneMinute")
end

function Hub.OnGameStart()
    Hub.tick = 0
    Hub.Update("OnGameStart")
end

function Hub.OnFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if not (WolfBond.Config and WolfBond.Config.familyStateHubContext == true) then return end
    if not context or not context.addOption then return end
    if not (WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord and WolfBond.BondIdentity.getActivePairRecord()) then return end

    local root = context:addOption("Family State", nil, nil)
    if root and ISContextMenu and ISContextMenu.getNew and context.addSubMenu then
        local sub = ISContextMenu:getNew(context)
        context:addSubMenu(root, sub)
        sub:addOption("Print Family State Snapshot", nil, function() Hub.PrintSnapshot("context") end)
        sub:addOption("Refresh Family State Signals", nil, function()
            local _, reason = Hub.Update("context_refresh")
            print("[WolfBondFamilyStateHub] refresh=" .. tostring(reason))
        end)
    else
        context:addOption("Print Family State", nil, function() Hub.PrintSnapshot("context") end)
    end
end

if Events and Events.EveryOneMinute and not Hub.onMinuteRegistered then
    Events.EveryOneMinute.Add(Hub.OnMinute)
    Hub.onMinuteRegistered = true
end

if Events and Events.OnGameStart and not Hub.onGameStartRegistered then
    Events.OnGameStart.Add(Hub.OnGameStart)
    Hub.onGameStartRegistered = true
end

if Events and Events.OnFillWorldObjectContextMenu and not Hub.onContextRegistered then
    Events.OnFillWorldObjectContextMenu.Add(Hub.OnFillWorldObjectContextMenu)
    Hub.onContextRegistered = true
end

print("[WolfBondFamilyStateHub] loaded " .. tostring(Hub.version) .. " read-only consolidation; managed/bandaged wounds separated from untreated wounds")
return Hub
