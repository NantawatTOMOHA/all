-- WolfBondChildhood Baby -> Child Profile Handoff
-- WolfForge p8: converts one BabyCare newborn item into one age-3 child profile.
--
-- Safety contract:
--   * profile/status-card only
--   * no child IsoPlayer
--   * no child actor spawn
--   * no movement/pathing
--   * no animation ownership
--   * no combat
--   * keeps existing WBC_Core.ConvertBabyToChildProfile as the authoritative converter

require "WolfBondChildhood/WBC_Core"
pcall(require, "WolfBondChildhood/WBC_DevelopmentProfile")
pcall(require, "WolfBondChildhood/WBC_InheritanceProfile")
pcall(require, "WolfBondChildhood/WBC_ChildCreationProfilePrompt")
pcall(require, "WolfBondChildhood/WBC_ChildOutfit")

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.BabyToChildHandoff = WolfBondChildhood.BabyToChildHandoff or {}

local H = WolfBondChildhood.BabyToChildHandoff
H.VERSION = "v1_10d18p8-hf67e-java-number-safe-newborn-child-handoff"

local function log(msg)
    if H.debug == true or (WolfBond and WolfBond.Config and WolfBond.Config.familyNewbornChildDebug == true) then
        print("[WolfBondBabyToChildHandoff] " .. tostring(msg))
    end
end

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback end
        return a, b, c
    end
    print("[WolfBondBabyToChildHandoff] safe failed " .. tostring(label) .. " err=" .. tostring(a))
    return fallback
end

local rawTonumber = tonumber
local function numberValue(value, fallback)
    if value == nil then return fallback end
    if type(value) == "number" then return value end
    local ok, result = pcall(function() return value + 0 end)
    if ok and result ~= nil then return result end
    ok, result = pcall(function() return rawTonumber(tostring(value)) end)
    if ok and result ~= nil then return result end
    return fallback
end

local function nowHours()
    if WolfBondChildhood and WolfBondChildhood._GetWorldHours then
        local v = safe("WolfBondChildhood._GetWorldHours", function() return WolfBondChildhood._GetWorldHours() end, nil)
        local n = numberValue(v, nil); if n ~= nil then return n end
    end
    if WolfBond and WolfBond.FamilyLifecycleRegistry and WolfBond.FamilyLifecycleRegistry.NowHours then
        local v = safe("FamilyLifecycleRegistry.NowHours", function() return WolfBond.FamilyLifecycleRegistry.NowHours() end, nil)
        local n = numberValue(v, nil); if n ~= nil then return n end
    end
    if getGameTime then
        local gt = getGameTime()
        if gt and gt.getWorldAgeHours then
            local v = safe("getWorldAgeHours", function() return gt:getWorldAgeHours() end, 0)
            local n = numberValue(v, nil); if n ~= nil then return n end
        end
    end
    return 0
end

local function getModDataSafe(obj)
    if not obj or not obj.getModData then return nil end
    return safe("obj:getModData", function() return obj:getModData() end, nil)
end

local function getFullType(item)
    if not item then return "" end
    if item.getFullType then
        local ft = safe("item:getFullType", function() return item:getFullType() end, nil)
        if ft then return tostring(ft) end
    end
    return tostring(item)
end

local function getDisplayName(item)
    if not item then return "item" end
    if item.getName then
        local name = safe("item:getName", function() return item:getName() end, nil)
        if name and tostring(name) ~= "" then return tostring(name) end
    end
    if item.getDisplayName then
        local name = safe("item:getDisplayName", function() return item:getDisplayName() end, nil)
        if name and tostring(name) ~= "" then return tostring(name) end
    end
    return getFullType(item)
end

local function getInventoryItems(player)
    local out = {}
    if not player or not player.getInventory then return out end
    local inv = safe("player:getInventory", function() return player:getInventory() end, nil)
    local items = inv and inv.getItems and safe("inv:getItems", function() return inv:getItems() end, nil) or nil
    if not items then return out end
    local size = safe("items:size", function() return items:size() end, 0) or 0
    for i = 0, (numberValue(size, 0) or 0) - 1 do
        local item = safe("items:get", function() return items:get(i) end, nil)
        if item then out[#out + 1] = item end
    end
    return out
end

local function actorName(actor, fallback)
    fallback = fallback or "Parent"
    if WolfBond and WolfBond.FamilyLifecycleRegistry and WolfBond.FamilyLifecycleRegistry.ActorName then
        local name = safe("FamilyLifecycleRegistry.ActorName", function()
            return WolfBond.FamilyLifecycleRegistry.ActorName(actor)
        end, nil)
        if name and tostring(name) ~= "" then return tostring(name) end
    end
    if actor and actor.getDescriptor then
        local desc = safe("actor:getDescriptor", function() return actor:getDescriptor() end, nil)
        if desc then
            local fn = desc.getForename and safe("desc:getForename", function() return desc:getForename() end, nil) or nil
            local ln = desc.getSurname and safe("desc:getSurname", function() return desc:getSurname() end, nil) or nil
            local combined = tostring(fn or "") .. ((ln and tostring(ln) ~= "") and (" " .. tostring(ln)) or "")
            combined = combined:gsub("^%s+", ""):gsub("%s+$", "")
            if combined ~= "" then return combined end
        end
    end
    return tostring(fallback)
end

local function actorKey(actor, fallback)
    if WolfBond and WolfBond.FamilyLifecycleRegistry and WolfBond.FamilyLifecycleRegistry.ActorKey then
        local key = safe("FamilyLifecycleRegistry.ActorKey", function()
            return WolfBond.FamilyLifecycleRegistry.ActorKey(actor)
        end, nil)
        if key and tostring(key) ~= "" then return tostring(key) end
    end
    return tostring(fallback or actorName(actor, "parent"))
end

local function clampAge(age)
    age = numberValue(age, 3) or 3
    if age < 3 then age = 3 end
    if age > 17 then age = 17 end
    return math.floor(age)
end

function H.GetFullType(item)
    return getFullType(item)
end

function H.GetInventoryItems(player)
    return getInventoryItems(player)
end

function H.IsRetiredBabyCarrier(item)
    local md = getModDataSafe(item)
    if not md then return false end
    if md.WolfBondChildhoodRecordRole == "retired_baby_carrier" then return true end
    if md.WolfBondChildhoodRetiredBabyCarrier == true then return true end
    if md.WolfBondBabyCare and md.WolfBondBabyCare.retiredByChildhood == true then return true end
    local rec = md.WolfBondChildhood
    if rec and (rec.physicalBabyRetired == true or rec.convertedToProfile == true) then return true end
    if rec and (numberValue(rec.ageYears or rec.debugAgeYears, 0) or 0) >= 3 then return true end
    return false
end

function H.IsNewbornBabyItem(item)
    if not item then return false end
    if H.IsRetiredBabyCarrier(item) then return false end

    local md = getModDataSafe(item) or {}
    local ft = getFullType(item)

    if md.WolfBondBabyCare and md.WolfBondBabyCare.isBaby == true then return true end
    if md.WolfBondBaby == true then return true end
    if md.WolfBondFamilyLifecycle and md.WolfBondFamilyLifecycle.babyCreated == true then return true end

    if WolfBondBabyCare and WolfBondBabyCare.IsBabyItem then
        local ok = safe("WolfBondBabyCare.IsBabyItem", function() return WolfBondBabyCare.IsBabyItem(item) end, false)
        if ok == true then return true end
    end

    if ft == "WolfBond.BabyWrapped" or ft:find("BabyWrapped", 1, true) then return true end
    return false
end

function H.FindNewborns(player)
    local out = {}
    for _, item in ipairs(getInventoryItems(player)) do
        if H.IsNewbornBabyItem(item) then out[#out + 1] = item end
    end
    return out
end

function H.GetReadyInfo(item)
    local md = getModDataSafe(item) or {}
    if md.WolfBondNewbornChildConverted == true then
        return false, 3, nil
    end

    local rec = WolfBondChildhood.GetRecord and WolfBondChildhood.GetRecord(item) or nil
    if rec then
        if rec.convertedToProfile == true or rec.childProfileCreated == true then
            return false, 3, nil
        end
        if WolfBondChildhood.UpdateRecordAging then
            safe("UpdateRecordAging.readyInfo", function() return WolfBondChildhood.UpdateRecordAging(rec) end, rec)
        end
    end

    local ready = md.WolfBondNewbornChildAgeReady
    if type(ready) == "table" then
        return ready.ready == true, numberValue(ready.targetAgeYears, 3) or 3, ready
    end
    if ready == true or md.WolfBondChildhoodAgeReady == true then
        return true, numberValue(md.WolfBondNewbornChildTargetAgeYears, 3) or 3, ready
    end
    if rec and (numberValue(rec.ageYears or rec.debugAgeYears, 0) or 0) >= 3 then
        return true, clampAge(rec.ageYears or rec.debugAgeYears or 3), {
            ready = true,
            targetAgeYears = clampAge(rec.ageYears or rec.debugAgeYears or 3),
            markedBy = "natural_age",
            profileOnly = true,
        }
    end
    return false, 3, ready
end

function H.IsAgeReady(item)
    local ready = H.GetReadyInfo(item)
    return ready == true
end

function H.FindAgeReadyNewborns(player)
    local out = {}
    for _, item in ipairs(getInventoryItems(player)) do
        if (H.IsNewbornBabyItem(item) or H.IsRetiredBabyCarrier(item)) and H.IsAgeReady(item) then
            out[#out + 1] = item
        end
    end
    return out
end

function H.MarkAgeReady(player, baby, ageYears, opts)
    if not baby then return false, "missing baby" end
    if not H.IsNewbornBabyItem(baby) then return false, "not active newborn" end
    opts = opts or {}
    ageYears = clampAge(ageYears or 3)

    local md = getModDataSafe(baby)
    if not md then return false, "missing item modData" end

    md.WolfBondNewbornChildAgeReady = {
        ready = true,
        targetAgeYears = ageYears,
        markedBy = tostring(opts.source or "p8_manual_mark_ready"),
        markedWorldAgeHours = nowHours(),
        profileOnly = true,
    }
    md.WolfBondNewbornChildTargetAgeYears = ageYears

    -- Keep age-3 stamping out of MarkReady.  The actual age change happens only
    -- inside ConvertBabyToChildProfile, so the baby remains a newborn until the
    -- one-time conversion succeeds.
    local rec = WolfBondChildhood.GetRecord and WolfBondChildhood.GetRecord(baby) or nil
    if rec then
        rec.newbornChildReady = true
        rec.newbornChildReadyTargetAgeYears = ageYears
        rec.newbornChildReadySource = tostring(opts.source or "p8_manual_mark_ready")
        rec.childActorCreated = false
        rec.pendingControllableCharacter = true
        rec.noAdultContent = true
        rec.descendant = true
        rec.familyRole = "child"
        rec.childSafetyCensor = true
    end

    log("marked newborn age-ready item=" .. tostring(getDisplayName(baby)) .. " targetAge=" .. tostring(ageYears))
    return true, baby
end

function H.EnsureBabyRecord(player, baby, partner, life, ageYears, opts)
    if not player or not baby then return nil, "missing player or baby" end
    opts = opts or {}
    ageYears = clampAge(ageYears or 3)

    local record = WolfBondChildhood.GetRecord and WolfBondChildhood.GetRecord(baby) or nil
    if not record then
        local childId = life and life.childId or nil
        record = WolfBondChildhood.MakeRecord(player, partner, {
            childId = childId,
            name = opts.childName,
            source = tostring(opts.source or "p8_newborn_child_handoff"),
            parentAName = actorName(player, "Mother"),
            parentBName = actorName(partner, "Father"),
            parentA = actorKey(player, "mother"),
            parentB = actorKey(partner, "father"),
        })
        WolfBondChildhood.StampObject(baby, record)
        if WolfBondChildhood.MarkItemRole then
            WolfBondChildhood.MarkItemRole(baby, "physical_baby_carrier")
        end
    end

    if life and life.childId and (not record.childId or tostring(record.childId) == "") then
        record.childId = life.childId
    end
    if life and life.pregnancyId then record.lifecyclePregnancyId = life.pregnancyId end
    if life and life.childId then record.lifecycleChildId = life.childId end

    record.source = record.source or tostring(opts.source or "p8_newborn_child_handoff")
    record.newbornToChildHandoffVersion = H.VERSION
    record.newbornToChildHandoffSource = tostring(opts.source or "p8_newborn_child_handoff")
    record.noAdultContent = true
    record.descendant = true
    record.familyRole = "child"
    record.role = "child"
    record.childSafetyCensor = true
    record.censor = true
    record.noAdult = true
    record.childActorCreated = false
    record.pendingControllableCharacter = true

    local md = getModDataSafe(baby)
    if md then
        md.WolfBondChildhood = record
        md.WolfBondChildhoodRecordRole = md.WolfBondChildhoodRecordRole or "physical_baby_carrier"
        md.WolfBondNoAdultContent = true
        md.WolfBondDescendant = true
        md.WolfBondFamilyRole = "child"
        md.WolfBondChildSafetyCensor = true
    end

    if WolfBondChildhood.ApplyInheritanceProfile then
        safe("ApplyInheritanceProfile", function()
            return WolfBondChildhood.ApplyInheritanceProfile(record, player, partner, {
                source = tostring(opts.source or "p8_newborn_child_handoff"),
                motherName = actorName(player, "Mother"),
                fatherName = actorName(partner, "Father"),
                motherKey = actorKey(player, "mother"),
                fatherKey = actorKey(partner, "father"),
            })
        end, nil)
    end

    if WolfBondChildhood.ApplyChildCreationProfileDefaults then
        safe("ApplyChildCreationProfileDefaults", function()
            return WolfBondChildhood.ApplyChildCreationProfileDefaults(record, {
                ageYears = ageYears,
                name = opts.childName,
                reason = tostring(opts.source or "p8_newborn_child_handoff"),
            })
        end, nil)
    end

    if WolfBondChildhood.ApplyChildOutfitDefaults then
        safe("ApplyChildOutfitDefaults.record", function()
            return WolfBondChildhood.ApplyChildOutfitDefaults(record, {
                ageYears = ageYears,
                reason = tostring(opts.source or "p13_newborn_child_outfit_seed"),
            })
        end, nil)
    end

    return record
end

local function stampLifecycleOnItem(item, life, record, source)
    local md = getModDataSafe(item)
    if not md then return false end
    md.WolfBondFamilyLifecycle = md.WolfBondFamilyLifecycle or {}
    local ilife = md.WolfBondFamilyLifecycle
    ilife.version = H.VERSION
    ilife.pregnancyId = (life and life.pregnancyId) or ilife.pregnancyId
    ilife.childId = (record and record.childId) or (life and life.childId) or ilife.childId
    ilife.birthCompleted = true
    ilife.babyCreated = true
    ilife.childProfileCreated = true
    ilife.childActorCreated = false
    ilife.currentPhase = "child"
    ilife.source = tostring(source or "p8_newborn_child_handoff")
    return true
end

function H.ConvertBabyToChildProfile(player, baby, ageYears, opts)
    if not player or not baby then return nil, nil, "missing player or baby" end
    if not H.IsNewbornBabyItem(baby) and not H.IsRetiredBabyCarrier(baby) then
        return nil, nil, "not a recognized newborn"
    end

    opts = opts or {}
    ageYears = clampAge(ageYears or 3)
    local life = opts.life
    local partner = opts.partner

    local existingRecord = WolfBondChildhood.GetRecord and WolfBondChildhood.GetRecord(baby) or nil
    local existingChildId = existingRecord and existingRecord.childId or (life and life.childId)
    if existingChildId and WolfBondChildhood.FindChildProfileById then
        local existingProfile, profileRecord = WolfBondChildhood.FindChildProfileById(player, existingChildId)
        if existingProfile and profileRecord and profileRecord.convertedToProfile == true then
            stampLifecycleOnItem(existingProfile, life, profileRecord, opts.source or "p8_existing_profile")
            return existingProfile, profileRecord, "already_converted"
        end
    end

    local record, why = H.EnsureBabyRecord(player, baby, partner, life, ageYears, opts)
    if not record then return nil, nil, why or "record failed" end

    record.debugAgeYears = ageYears
    record.childActorCreated = false
    record.pendingControllableCharacter = true
    record.noAdultContent = true
    record.descendant = true
    record.familyRole = "child"
    record.role = "child"
    record.childSafetyCensor = true
    record.censor = true
    record.noAdult = true

    if WolfBondChildhood.UpdateRecordAging then
        safe("UpdateRecordAging", function() return WolfBondChildhood.UpdateRecordAging(record) end, record)
    end
    if WolfBondChildhood.NormalizeRecordSafety then
        safe("NormalizeRecordSafety", function() return WolfBondChildhood.NormalizeRecordSafety(record) end, record)
    end

    if WolfBondChildhood.MarkItemRole then
        WolfBondChildhood.MarkItemRole(baby, "physical_baby_carrier")
    end

    local profile, convertedRecord = safe("WBC.ConvertBabyToChildProfile", function()
        return WolfBondChildhood.ConvertBabyToChildProfile(player, baby, ageYears)
    end, nil)

    if not profile then
        return nil, record, "ConvertBabyToChildProfile returned nil"
    end

    convertedRecord = convertedRecord or record
    convertedRecord.newbornToChildHandoffVersion = H.VERSION
    convertedRecord.childProfileCreated = true
    convertedRecord.childActorCreated = false
    convertedRecord.pendingControllableCharacter = true
    convertedRecord.profileOnly = true
    convertedRecord.noAdultContent = true
    convertedRecord.descendant = true
    convertedRecord.familyRole = "child"
    convertedRecord.role = "child"
    convertedRecord.childSafetyCensor = true
    convertedRecord.censor = true
    convertedRecord.noAdult = true

    if WolfBondChildhood.ApplyChildOutfitDefaults then
        safe("ApplyChildOutfitDefaults.convertedRecord", function()
            return WolfBondChildhood.ApplyChildOutfitDefaults(convertedRecord, {
                ageYears = ageYears,
                reason = tostring(opts.source or "p13_newborn_child_outfit_seed"),
            })
        end, nil)
    end

    if WolfBondChildhood.EnsureDevelopmentProfile then
        safe("EnsureDevelopmentProfile", function()
            return WolfBondChildhood.EnsureDevelopmentProfile(convertedRecord, {
                advance = false,
                reason = tostring(opts.source or "p8_newborn_child_handoff"),
            })
        end, nil)
    end

    if WolfBondChildhood.StampObject then
        safe("StampObject.profile", function() return WolfBondChildhood.StampObject(profile, convertedRecord) end, nil)
        safe("StampObject.baby", function() return WolfBondChildhood.StampObject(baby, convertedRecord) end, nil)
    end

    if WolfBondChildhood.MarkItemRole then
        WolfBondChildhood.MarkItemRole(profile, "child_profile_marker")
    end

    local md = getModDataSafe(baby)
    if md then
        md.WolfBondNewbornChildAgeReady = nil
        md.WolfBondNewbornChildConverted = true
        md.WolfBondNewbornChildConvertedWorldAgeHours = nowHours()
        md.WolfBondChildhoodRecordRole = "retired_baby_carrier"
        md.WolfBondChildhoodRetiredBabyCarrier = true
        if md.WolfBondBabyCare then
            md.WolfBondBabyCare.isBaby = false
            md.WolfBondBabyCare.retiredByChildhood = true
            md.WolfBondBabyCare.childhoodItemRole = "retired_baby_carrier"
            md.WolfBondBabyCare.childId = convertedRecord.childId
        end
    end

    stampLifecycleOnItem(profile, life, convertedRecord, opts.source or "p8_newborn_child_handoff")
    stampLifecycleOnItem(baby, life, convertedRecord, opts.source or "p8_newborn_child_handoff")

    if triggerEvent then
        safe("triggerEvent.WolfBond_NewbornChildProfileCreated", function()
            return triggerEvent("WolfBond_NewbornChildProfileCreated", player, baby, profile, convertedRecord)
        end, nil)
    end

    log("converted newborn to child profile childId=" .. tostring(convertedRecord.childId) .. " age=" .. tostring(convertedRecord.ageYears))
    return profile, convertedRecord, "converted"
end

function H.CountChildProfiles(player, childId)
    if not player or not childId then return 0, {} end
    local out = {}
    for _, item in ipairs(getInventoryItems(player)) do
        local rec = WolfBondChildhood.GetRecord and WolfBondChildhood.GetRecord(item) or nil
        local role = item and item.getModData and item:getModData().WolfBondChildhoodRecordRole or nil
        if rec and tostring(rec.childId) == tostring(childId) and role == "child_profile_marker" then
            out[#out + 1] = item
        end
    end
    return #out, out
end

print("[WolfBondBabyToChildHandoff] loaded " .. tostring(H.VERSION) .. " actorSpawn=false")
return H
