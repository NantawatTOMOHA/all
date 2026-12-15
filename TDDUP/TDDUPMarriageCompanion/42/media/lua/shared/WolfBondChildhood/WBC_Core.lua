-- WolfBondChildhood Core v0.2 standalone cleanup
-- Clean family/childhood bridge. No adult-content logic lives here.
-- Owns birth creation, child DOB/profile stamping, safety tags, yearly growth presets, and safe debug/profile conversion.

require "WolfBondChildhood/WBC_GrowthPresets"

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.VERSION = "v0.2d-standalone-toy-comfort-status-card+v1.0a-profile-only-dev"
WolfBondChildhood.MODID = "WolfBondChildhood"
WolfBondChildhood.ITEM_MODULE = "WolfBond"
WolfBondChildhood.PROFILE_ITEM = "WolfBond.ChildProfile"
WolfBondChildhood.MEMORY_ITEM = "WolfBond.ChildProfile" -- Memory item disabled in standalone cleanup
WolfBondChildhood.TOY_MODULE = "WolfBond"
WolfBondChildhood.GrowthPresets = require("WolfBondChildhood/WBC_GrowthPresets")

local function p(msg)
    print("[WolfBondChildhood] " .. tostring(msg))
end

local function safeCall(fn, ...)
    if not fn then return false, nil end
    return pcall(fn, ...)
end

local function getWorldHours()
    if getGameTime then
        local gt = getGameTime()
        if gt then
            if gt.getWorldAgeHours then
                local ok, v = pcall(function() return gt:getWorldAgeHours() end)
                if ok and tonumber(v) then return tonumber(v) end
            end
            if gt.getWorldAgeHours and type(gt.getWorldAgeHours) == "function" then
                local ok, v = pcall(gt.getWorldAgeHours, gt)
                if ok and tonumber(v) then return tonumber(v) end
            end
        end
    end
    if getGametimeTimestamp then
        local ok, v = pcall(getGametimeTimestamp)
        if ok and tonumber(v) then return tonumber(v) / 60.0 end
    end
    return 0
end

local function getCalendarDate()
    local result = {
        year = 1,
        month = 1,
        day = 1,
        worldAgeHours = getWorldHours(),
    }
    if getGameTime then
        local gt = getGameTime()
        if gt then
            if gt.getYear then local ok,v=pcall(function() return gt:getYear() end); if ok and tonumber(v) then result.year = tonumber(v) end end
            if gt.getMonth then local ok,v=pcall(function() return gt:getMonth() end); if ok and tonumber(v) then result.month = tonumber(v) + 1 end end
            if gt.getDay then local ok,v=pcall(function() return gt:getDay() end); if ok and tonumber(v) then result.day = tonumber(v) end end
            if gt.getDayOfMonth then local ok,v=pcall(function() return gt:getDayOfMonth() end); if ok and tonumber(v) then result.day = tonumber(v) end end
        end
    end
    return result
end

local function getNameSafe(obj, fallback)
    fallback = fallback or "Unknown"
    if not obj then return fallback end
    if obj.getFullName then
        local ok, v = pcall(function() return obj:getFullName() end)
        if ok and v and tostring(v) ~= "" then return tostring(v) end
    end
    if obj.getUsername then
        local ok, v = pcall(function() return obj:getUsername() end)
        if ok and v and tostring(v) ~= "" then return tostring(v) end
    end
    if obj.getDescriptor then
        local ok, desc = pcall(function() return obj:getDescriptor() end)
        if ok and desc then
            if desc.getForename and desc.getSurname then
                local ok2, first, last = pcall(function() return desc:getForename(), desc:getSurname() end)
                if ok2 and first then return tostring(first) .. " " .. tostring(last or "") end
            end
        end
    end
    return fallback
end

local function getIdSafe(obj, fallback)
    fallback = fallback or getNameSafe(obj, "unknown")
    if not obj then return fallback end
    if obj.getOnlineID then
        local ok, v = pcall(function() return obj:getOnlineID() end)
        if ok and v ~= nil then return "online:" .. tostring(v) end
    end
    if obj.getUsername then
        local ok, v = pcall(function() return obj:getUsername() end)
        if ok and v and tostring(v) ~= "" then return "user:" .. tostring(v) end
    end
    return "name:" .. tostring(fallback)
end


local function getItemFullTypeSafe(obj)
    if not obj or not obj.getFullType then return "unknown" end
    local ok, value = pcall(function() return obj:getFullType() end)
    if ok and value then return tostring(value) end
    return "unknown"
end

local function setItemNameSafe(obj, name)
    if obj and obj.setName then
        pcall(function() obj:setName(tostring(name)) end)
    end
end

local function getTraitListSafe(actor)
    local out = {}
    if not actor or not actor.getTraits then return out end
    local ok, traits = pcall(function() return actor:getTraits() end)
    if not ok or not traits then return out end
    if traits.size then
        local ok2, size = pcall(function() return traits:size() end)
        if ok2 and tonumber(size) then
            for i=0, size-1 do
                local ok3, t = pcall(function() return traits:get(i) end)
                if ok3 and t then out[#out+1] = tostring(t) end
            end
        end
    end
    return out
end

local function pickOne(list)
    if not list or #list == 0 then return nil end
    if ZombRand then
        local idx = ZombRand(#list) + 1
        return list[idx]
    end
    return list[1]
end

local function getAppearanceSafe(actor)
    local a = {}
    if not actor then return a end
    if actor.isFemale then local ok,v=pcall(function() return actor:isFemale() end); if ok then a.female = v == true end end
    if actor.getDescriptor then
        local ok, desc = pcall(function() return actor:getDescriptor() end)
        if ok and desc then
            if desc.getHairColor then
                local ok2, c = pcall(function() return desc:getHairColor() end)
                if ok2 and c then a.hairColor = tostring(c) end
            end
            if desc.getSkinColor then
                local ok2, c = pcall(function() return desc:getSkinColor() end)
                if ok2 and c then a.skinColor = tostring(c) end
            end
        end
    end
    return a
end

function WolfBondChildhood.GetChildStage(age)
    age = tonumber(age) or 0
    if age < 3 then return "baby" end
    if age <= 4 then return "toddler" end
    if age <= 7 then return "young_child" end
    if age <= 10 then return "child" end
    if age <= 12 then return "preteen" end
    if age <= 15 then return "teen" end
    if age <= 17 then return "older_teen" end
    return "adult_family_member"
end

function WolfBondChildhood.GetGrowthPreset(age)
    age = tonumber(age) or 0
    if age < 3 then return nil end
    if age > 18 then age = 18 end
    local key = "age" .. tostring(math.floor(age))
    local gp = WolfBondChildhood.GrowthPresets
    if gp and gp.stages then return gp.stages[key] end
    return nil
end

function WolfBondChildhood.IsChildRecord(record)
    return record and record.noAdultContent == true and record.familyRole == "child"
end

function WolfBondChildhood.IsNoAdultContent(actorOrItem)
    if not actorOrItem or not actorOrItem.getModData then return false end
    local md = actorOrItem:getModData()
    if not md then return false end
    if md.WolfBondNoAdultContent == true or md.WolfBondDescendant == true then return true end
    local c = md.WolfBondChildhood
    return c and c.noAdultContent == true
end

function WolfBondChildhood.GetRecord(obj)
    if not obj or not obj.getModData then return nil end
    local md = obj:getModData()
    return md and md.WolfBondChildhood or nil
end

-- v0.2c: BabyCare/Babies use several item ids beginning with "Baby" for supplies
-- such as BabyWipesPack, Baby_formula, and Baby_carrier_blue_floor. Those
-- are not children and must not be counted as logical child records.
local function isRealBabyCareBabyType(fullType)
    fullType = tostring(fullType or "")
    -- v0.2 standalone cleanup: only the WolfBond-owned inventory/profile marker is a baby.
    -- Legacy BabyCare/Babies asset IDs are intentionally not claimed unless they already carry WolfBond metadata.
    return fullType == "WolfBond.BabyWrapped"
end

-- v0.2 standalone cleanup: Babies provider bridge disabled.
-- Babies remains the canonical asset/supply provider. WolfBondChildhood only
-- claims items that carry WolfBond child metadata, and scrubs "wild child" loot.
WolfBondChildhood.BabiesCanonical = WolfBondChildhood.BabiesCanonical or {
    childBodies = {},
    filledCarriers = {},
    emptyCarriers = {},
    supplies = {},
    blockedLoot = {},
}

local function activeModContains(modId)
    modId = tostring(modId or "")
    if modId == "" then return false end
    if isModActive then
        local ok, active = pcall(function() return isModActive(modId) end)
        if ok and active == true then return true end
    end
    if getActivatedMods then
        local ok, mods = pcall(getActivatedMods)
        if ok and mods then
            if mods.contains then
                local okContains, contains = pcall(function() return mods:contains(modId) end)
                if okContains and contains == true then return true end
            end
            if mods.size and mods.get then
                local okSize, size = pcall(function() return mods:size() end)
                if okSize and tonumber(size) then
                    for i = 0, tonumber(size) - 1 do
                        local okGet, value = pcall(function() return mods:get(i) end)
                        if okGet and tostring(value) == modId then return true end
                    end
                end
            end
            if type(mods) == "table" then
                for _, value in pairs(mods) do
                    if tostring(value) == modId then return true end
                end
            end
        end
    end
    return false
end

function WolfBondChildhood.IsBabiesRequirementSatisfied()
    return false
end

function WolfBondChildhood.IsBabiesChildBodyFullType(fullType)
    return WolfBondChildhood.BabiesCanonical.childBodies[tostring(fullType or "")] == true
end

function WolfBondChildhood.IsBabiesFilledCarrierFullType(fullType)
    return WolfBondChildhood.BabiesCanonical.filledCarriers[tostring(fullType or "")] == true
end

function WolfBondChildhood.IsBabiesEmptyCarrierFullType(fullType)
    return WolfBondChildhood.BabiesCanonical.emptyCarriers[tostring(fullType or "")] == true
end

function WolfBondChildhood.IsBabiesSupplyFullType(fullType)
    return WolfBondChildhood.BabiesCanonical.supplies[tostring(fullType or "")] == true
end

function WolfBondChildhood.IsBabiesBlockedLootFullType(fullType)
    return WolfBondChildhood.BabiesCanonical.blockedLoot[tostring(fullType or "")] == true
end

function WolfBondChildhood.IsBabiesChildAssetFullType(fullType)
    return WolfBondChildhood.IsBabiesChildBodyFullType(fullType) or WolfBondChildhood.IsBabiesFilledCarrierFullType(fullType)
end


local function getModDataTableSafe(obj)
    if not obj or not obj.getModData then return nil end
    local ok, md = pcall(function() return obj:getModData() end)
    if ok then return md end
    return nil
end

function WolfBondChildhood.IsBabiesClaimedChildCarrier(obj)
    if not obj then return false end
    local ft = getItemFullTypeSafe(obj)
    if not WolfBondChildhood.IsBabiesChildAssetFullType(ft) then return false end
    local md = getModDataTableSafe(obj)
    if md and md.WolfBondChildhood then return true end
    if md and md.WolfBondChildhoodRetiredBabyCarrier == true then return true end
    if md and md.WolfBondBabyCare and md.WolfBondBabyCare.childId and md.WolfBondChildhood then return true end
    return false
end

function WolfBondChildhood.IsUnclaimedBabiesChildProp(obj)
    if not obj then return false end
    local ft = getItemFullTypeSafe(obj)
    if not WolfBondChildhood.IsBabiesChildAssetFullType(ft) then return false end
    local md = getModDataTableSafe(obj)
    if md and (md.WolfBondChildhood or md.WolfBondChildhoodRetiredBabyCarrier == true) then return false end
    return true
end

function WolfBondChildhood.IsBabiesCareSupply(obj)
    if not obj then return false end
    return WolfBondChildhood.IsBabiesSupplyFullType(getItemFullTypeSafe(obj))
end

function WolfBondChildhood.IsBabyCareChildCarrier(obj)
    if not obj then return false end
    local ft = getItemFullTypeSafe(obj)
    local md = getModDataTableSafe(obj)

    if not isRealBabyCareBabyType(ft) then return false end
    if md and md.WolfBondChildhood then return true end
    if md and md.WolfBondChildhoodRetiredBabyCarrier == true then return true end
    if md and md.WolfBondBabyCare and md.WolfBondBabyCare.childId then return true end
    return false
end

function WolfBondChildhood.IsScannableChildItem(obj)
    if not obj then return false end
    local ft = getItemFullTypeSafe(obj)
    local md = getModDataTableSafe(obj)

    if ft == WolfBondChildhood.PROFILE_ITEM then return true end
    if ft == WolfBondChildhood.MEMORY_ITEM then return true end
    if md and md.WolfBondChildhood then return true end
    if md and md.WolfBondChildhoodRetiredBabyCarrier == true then return true end
    if WolfBondChildhood.IsBabyCareChildCarrier(obj) then return true end
    if WolfBondChildhood.IsBabiesClaimedChildCarrier(obj) then return true end

    return false
end


function WolfBondChildhood.GetItemRole(obj)
    if not obj then return "unknown" end
    local ft = getItemFullTypeSafe(obj)
    local md = getModDataTableSafe(obj)

    if ft == WolfBondChildhood.PROFILE_ITEM then return "child_profile_marker" end
    if ft == WolfBondChildhood.MEMORY_ITEM then return "childhood_memory" end

    if md and md.WolfBondChildhoodRecordRole then
        local role = tostring(md.WolfBondChildhoodRecordRole)
        if role == "physical_baby_carrier" or role == "retired_baby_carrier" then
            if md.WolfBondChildhoodRetiredBabyCarrier == true then return "retired_baby_carrier" end
            if md.WolfBondChildhood or WolfBondChildhood.IsBabyCareChildCarrier(obj) then return role end
            return "unknown"
        end
        return role
    end

    if md and md.WolfBondChildhoodRetiredBabyCarrier == true then return "retired_baby_carrier" end

    if WolfBondChildhood.IsBabyCareChildCarrier(obj) then
        return "physical_baby_carrier"
    end

    if WolfBondChildhood.IsBabiesClaimedChildCarrier(obj) then
        return "physical_baby_carrier"
    end

    if WolfBondChildhood.IsUnclaimedBabiesChildProp(obj) then
        return "unclaimed_babies_prop"
    end

    if WolfBondChildhood.IsBabiesCareSupply(obj) then
        return "babies_supply"
    end

    if md and md.WolfBondChildhood then return "childhood_record_item" end
    return "unknown"
end

function WolfBondChildhood.IsPhysicalBabyCarrier(obj)
    local role = WolfBondChildhood.GetItemRole(obj)
    return role == "physical_baby_carrier" or role == "retired_baby_carrier"
end

function WolfBondChildhood.IsChildProfileMarker(obj)
    return WolfBondChildhood.GetItemRole(obj) == "child_profile_marker"
end

function WolfBondChildhood.MarkItemRole(obj, role)
    if not obj or not obj.getModData then return false end
    local md = obj:getModData()
    md.WolfBondChildhoodRecordRole = tostring(role or "childhood_record_item")
    return true
end

function WolfBondChildhood.GetRecordChildId(obj)
    local rec = WolfBondChildhood.GetRecord(obj)
    return rec and rec.childId or nil
end


function WolfBondChildhood.CalculateAge(record)
    if not record then return 0 end
    if record.debugAgeYears ~= nil then return tonumber(record.debugAgeYears) or 0 end
    local dobHours = tonumber(record.dobWorldAgeHours or (record.dob and record.dob.worldAgeHours)) or getWorldHours()
    local diff = math.max(0, getWorldHours() - dobHours)
    return math.floor(diff / (24 * 365))
end

function WolfBondChildhood.UpdateRecordAging(record)
    if not record then return nil end
    local age = WolfBondChildhood.CalculateAge(record)
    record.ageYears = age
    record.stage = WolfBondChildhood.GetChildStage(age)
    local preset = WolfBondChildhood.GetGrowthPreset(age)
    record.currentGrowthPresetId = preset and preset.id or nil
    record.currentGrowthHeightMeters = preset and preset.heightMeters or nil
    record.childSafetyCensor = true
    record.noAdultContent = true
    record.descendant = true
    record.familyRole = "child"
    return record
end

local function stampActorSafety(actor, record)
    if not actor or not actor.getModData then return end
    local md = actor:getModData()
    md.WolfBondNoAdultContent = true
    md.WolfBondDescendant = true
    md.WolfBondFamilyRole = "child"
    md.WolfBondChildSafetyCensor = true
end

function WolfBondChildhood.MakeRecord(mother, father, opts)
    opts = opts or {}
    local dob = opts.dob or getCalendarDate()
    local gender = opts.gender
    if gender ~= "boy" and gender ~= "girl" then
        gender = (ZombRand and ZombRand(2) == 0) and "boy" or "girl"
    end
    local motherTraits = getTraitListSafe(mother)
    local fatherTraits = getTraitListSafe(father)
    local motherAppearance = getAppearanceSafe(mother)
    local fatherAppearance = getAppearanceSafe(father)
    local inheritedSkinFrom = (ZombRand and ZombRand(2) == 0) and "mother" or "father"
    local inheritedHairFrom = (ZombRand and ZombRand(2) == 0) and "mother" or "father"

    local rec = {
        schema = 1,
        childId = opts.childId or ("wolfbond_child_" .. tostring(math.floor(getWorldHours() * 100)) .. "_" .. tostring(ZombRand and ZombRand(100000) or 0)),
        name = opts.name or "Baby",
        petName1 = opts.petName1,
        petName2 = opts.petName2,
        gender = gender,
        dob = dob,
        dobWorldAgeHours = dob.worldAgeHours,
        parentA = opts.parentA or getIdSafe(mother, "mother"),
        parentB = opts.parentB or getIdSafe(father, "father"),
        parentAName = opts.parentAName or getNameSafe(mother, "Mother"),
        parentBName = opts.parentBName or getNameSafe(father, "Father"),
        inherited = {
            motherTrait = opts.motherTrait or pickOne(motherTraits),
            fatherTrait = opts.fatherTrait or pickOne(fatherTraits),
            skinSource = inheritedSkinFrom,
            hairSource = inheritedHairFrom,
            skinColor = opts.skinColor or ((inheritedSkinFrom == "mother") and motherAppearance.skinColor or fatherAppearance.skinColor),
            hairColor = opts.hairColor or ((inheritedHairFrom == "mother") and motherAppearance.hairColor or fatherAppearance.hairColor),
        },
        noAdultContent = true,
        descendant = true,
        familyRole = "child",
        childSafetyCensor = true,
        stage = "baby",
        ageYears = 0,
        source = opts.source or "WolfBondChildhood",
        convertedToProfile = false,
        childActorCreated = false,
        notes = "WolfBondChildhood profile. Adult-content locked permanently.",
    }
    return WolfBondChildhood.UpdateRecordAging(rec)
end

function WolfBondChildhood.StampObject(obj, record)
    if not obj or not obj.getModData or not record then return nil end
    WolfBondChildhood.UpdateRecordAging(record)
    WolfBondChildhood.NormalizeRecordSafety(record)
    local md = obj:getModData()
    md.WolfBondChildhood = record
    md.WolfBondNoAdultContent = true
    md.WolfBondDescendant = true
    md.WolfBondFamilyRole = "child"
    md.WolfBondChildSafetyCensor = true
    md.WolfBondChildID = record.childId

    local ft = getItemFullTypeSafe(obj)
    if not md.WolfBondChildhoodRecordRole then
        if ft == WolfBondChildhood.PROFILE_ITEM then
            md.WolfBondChildhoodRecordRole = "child_profile_marker"
        elseif ft == WolfBondChildhood.MEMORY_ITEM then
            md.WolfBondChildhoodRecordRole = "childhood_memory"
        elseif isRealBabyCareBabyType(ft) or WolfBondChildhood.IsBabiesChildAssetFullType(ft) or (md.WolfBondBabyCare and md.WolfBondBabyCare.childId) then
            md.WolfBondChildhoodRecordRole = "physical_baby_carrier"
        else
            md.WolfBondChildhoodRecordRole = "childhood_record_item"
        end
    end

    -- Mirror into BabyCare state if present, without replacing its needs/hygiene system.
    md.WolfBondBabyCare = md.WolfBondBabyCare or {}
    md.WolfBondBabyCare.childId = record.childId
    md.WolfBondBabyCare.dateOfBirth = record.dob
    md.WolfBondBabyCare.noAdultContent = true
    md.WolfBondBabyCare.childSafetyCensor = true
    md.WolfBondBabyCare.descendant = true
    md.WolfBondBabyCare.childhoodStage = record.stage
    md.WolfBondBabyCare.childhoodItemRole = md.WolfBondChildhoodRecordRole
    return record
end

function WolfBondChildhood.CreateNewborn(mother, father, opts)
    opts = opts or {}
    opts.source = opts.source or "WolfBondChildhood_birth"
    local baby = nil

    if WolfBondBabyCare and WolfBondBabyCare.CreateNewborn then
        local ok, result = pcall(function()
            return WolfBondBabyCare.CreateNewborn(mother, father, {
                source = opts.source,
                promptName = opts.promptName ~= false,
                needsNaming = opts.needsNaming ~= false,
                gender = opts.gender,
                name = opts.name,
                petName1 = opts.petName1,
                petName2 = opts.petName2,
                parentA = opts.parentA,
                parentB = opts.parentB,
            })
        end)
        if ok then
            baby = result
        else
            p("BabyCare CreateNewborn failed; falling back to profile-only baby item reason=" .. tostring(result))
        end
    end

    if not baby and mother and mother.getInventory then
        local inv = mother:getInventory()
        if inv then
            local itemType = opts.itemType or "WolfBond.BabyWrapped"
            local ok, result = pcall(function() return inv:AddItem(itemType) end)
            if ok then baby = result end
        end
    end

    if baby then
        -- BabyCare may fire WolfBondBabyCare_NewbornCreated before returning.
        -- Reuse that record if it already exists so debug birth tests do not create competing child IDs.
        local record = WolfBondChildhood.GetRecord(baby)
        if not record then
            record = WolfBondChildhood.MakeRecord(mother, father, opts)
        end
        WolfBondChildhood.StampObject(baby, record)
        if opts.name and baby.setName then pcall(function() baby:setName(opts.name) end) end
        p("newborn stamped childId=" .. tostring(record.childId) .. " gender=" .. tostring(record.gender) .. " dobHour=" .. tostring(record.dobWorldAgeHours))
        if triggerEvent then
            pcall(function() triggerEvent("WolfBondChildhood_NewbornCreated", mother, father, baby, record) end)
        end
        return baby, record
    end

    p("CreateNewborn failed: no BabyCare and no fallback item")
    return nil, nil
end

function WolfBondChildhood.OnPregnancyBirth(mother, father, opts)
    opts = opts or {}
    opts.source = opts.source or "pregnancy_birth_neutral_event"
    return WolfBondChildhood.CreateNewborn(mother, father, opts)
end


local function getInventoryItemsSafe(player)
    local out = {}
    if not player or not player.getInventory then return out end
    local okInv, inv = pcall(function() return player:getInventory() end)
    if not okInv or not inv or not inv.getItems then return out end
    local okList, list = pcall(function() return inv:getItems() end)
    if not okList or not list or not list.size then return out end
    local okSize, size = pcall(function() return list:size() end)
    if not okSize or not tonumber(size) then return out end
    for i = 0, tonumber(size) - 1 do
        local okItem, item = pcall(function() return list:get(i) end)
        if okItem and item then out[#out + 1] = item end
    end
    return out
end

function WolfBondChildhood.FindChildItemsById(player, childId)
    local out = {}
    if not childId then return out end
    for _, item in ipairs(getInventoryItemsSafe(player)) do
        local rec = WolfBondChildhood.GetRecord(item)
        if rec and tostring(rec.childId) == tostring(childId) then
            out[#out + 1] = item
        end
    end
    return out
end

function WolfBondChildhood.FindChildProfileMarkersById(player, childId)
    local out = {}
    for _, item in ipairs(WolfBondChildhood.FindChildItemsById(player, childId)) do
        local role = WolfBondChildhood.GetItemRole(item)
        if role == "child_profile_marker" then
            out[#out + 1] = item
        end
    end
    return out
end

function WolfBondChildhood.FindChildProfileById(player, childId)
    local markers = WolfBondChildhood.FindChildProfileMarkersById(player, childId)
    if #markers > 0 then
        return markers[1], WolfBondChildhood.GetRecord(markers[1])
    end
    return nil, nil
end

function WolfBondChildhood.RetireDuplicateProfileMarker(item, canonicalRecord)
    if not item or not item.getModData then return false end
    local md = item:getModData()
    local rec = WolfBondChildhood.GetRecord(item) or canonicalRecord
    if canonicalRecord then
        rec = canonicalRecord
        WolfBondChildhood.StampObject(item, canonicalRecord)
        md = item:getModData()
    end
    md.WolfBondChildhoodRecordRole = "retired_duplicate_child_profile"
    md.WolfBondChildhoodDuplicateProfileRetired = true
    if md.WolfBondChildhood then
        md.WolfBondChildhood.profileDuplicateRetired = true
        md.WolfBondChildhood.profileCleanupVersion = "v0.2d"
    end
    if item.setName then
        local childName = (rec and rec.name) or "Child"
        pcall(function() item:setName("Retired Duplicate Child Profile - " .. tostring(childName)) end)
    end
    return true
end

function WolfBondChildhood.FindPhysicalBabyCarrierById(player, childId)
    for _, item in ipairs(WolfBondChildhood.FindChildItemsById(player, childId)) do
        local role = WolfBondChildhood.GetItemRole(item)
        if role == "physical_baby_carrier" or role == "retired_baby_carrier" then
            return item, WolfBondChildhood.GetRecord(item)
        end
    end
    return nil, nil
end

function WolfBondChildhood.RetireBabyCarrier(player, baby, record)
    if not baby or not baby.getModData then return false, "missing baby item" end
    record = record or WolfBondChildhood.GetRecord(baby)
    if not record then return false, "missing child record" end
    WolfBondChildhood.UpdateRecordAging(record)
    WolfBondChildhood.NormalizeRecordSafety(record)
    record.physicalBabyRetired = true
    record.physicalBabyRetiredAtAge = record.ageYears
    record.physicalBabyRetiredAtHour = getWorldHours()
    record.profileCleanupVersion = "v0.2-standalone"

    local md = baby:getModData()
    md.WolfBondChildhood = record
    md.WolfBondChildhoodRetiredBabyCarrier = true
    md.WolfBondChildhoodRecordRole = "retired_baby_carrier"
    md.WolfBondNoAdultContent = true
    md.WolfBondDescendant = true
    md.WolfBondFamilyRole = "child"
    md.WolfBondChildSafetyCensor = true

    if md.WolfBondBabyCare then
        md.WolfBondBabyCare.retiredByChildhood = true
        md.WolfBondBabyCare.childhoodItemRole = "retired_baby_carrier"
        md.WolfBondBabyCare.childId = record.childId
    end

    setItemNameSafe(baby, "Retired Baby Carrier - " .. tostring(record.name or "Child"))
    p("retired physical baby carrier childId=" .. tostring(record.childId) .. " age=" .. tostring(record.ageYears))
    return true, "retired_marked_not_deleted"
end


function WolfBondChildhood.RetireAgeReadyBabyCarriers(player)
    local checked = 0
    local retired = 0
    local skippedUnderage = 0
    local skippedNoRecord = 0
    local failed = 0

    if not player then
        return false, checked, retired, skippedUnderage, skippedNoRecord, failed
    end

    for _, item in ipairs(getInventoryItemsSafe(player)) do
        local role = WolfBondChildhood.GetItemRole(item)
        if role == "physical_baby_carrier" then
            checked = checked + 1
            local rec = WolfBondChildhood.GetRecord(item)
            if rec then
                WolfBondChildhood.UpdateRecordAging(rec)
                WolfBondChildhood.NormalizeRecordSafety(rec)
                if (tonumber(rec.ageYears) or 0) >= 3 then
                    local ok, reason = WolfBondChildhood.RetireBabyCarrier(player, item, rec)
                    if ok then
                        retired = retired + 1
                    else
                        failed = failed + 1
                        p("age-ready carrier retire failed childId=" .. tostring(rec.childId) .. " reason=" .. tostring(reason))
                    end
                else
                    skippedUnderage = skippedUnderage + 1
                end
            else
                skippedNoRecord = skippedNoRecord + 1
            end
        end
    end

    WolfBondChildhood.RepairDuplicateInventoryRecords(player)
    p("age-ready carrier sweep checked=" .. tostring(checked)
        .. " retired=" .. tostring(retired)
        .. " skippedUnderage=" .. tostring(skippedUnderage)
        .. " skippedNoRecord=" .. tostring(skippedNoRecord)
        .. " failed=" .. tostring(failed))
    return failed == 0, checked, retired, skippedUnderage, skippedNoRecord, failed
end

function WolfBondChildhood.RepairDuplicateInventoryRecords(player)
    local groups = {}
    local repaired = 0
    local retiredDuplicateProfiles = 0

    for _, item in ipairs(getInventoryItemsSafe(player)) do
        local rec = WolfBondChildhood.GetRecord(item)
        if rec then
            if not rec.childId or tostring(rec.childId) == "" then
                rec.childId = "child-" .. tostring(getWorldHours()) .. "-" .. tostring(ZombRand and ZombRand(1000000) or os.time())
                repaired = repaired + 1
            end

            local id = tostring(rec.childId)
            groups[id] = groups[id] or {
                items = {},
                canonical = nil,
                profile = nil,
                profiles = {},
                retiredProfiles = {},
                baby = nil,
            }

            local role = WolfBondChildhood.GetItemRole(item)
            groups[id].items[#groups[id].items + 1] = { item = item, record = rec, role = role }

            if role == "child_profile_marker" then
                groups[id].profiles[#groups[id].profiles + 1] = item
                if not groups[id].profile then groups[id].profile = item end
            elseif role == "retired_duplicate_child_profile" then
                groups[id].retiredProfiles[#groups[id].retiredProfiles + 1] = item
            elseif role == "physical_baby_carrier" or role == "retired_baby_carrier" then
                groups[id].baby = item
            end
        end
    end

    local groupCount = 0
    for childId, group in pairs(groups) do
        groupCount = groupCount + 1

        local canonicalProfile = group.profile
        local canonicalRecord = nil
        if canonicalProfile then canonicalRecord = WolfBondChildhood.GetRecord(canonicalProfile) end
        if not canonicalRecord and group.baby then canonicalRecord = WolfBondChildhood.GetRecord(group.baby) end
        if not canonicalRecord and group.items[1] then canonicalRecord = group.items[1].record end

        if canonicalRecord then
            canonicalRecord.childId = childId
            WolfBondChildhood.UpdateRecordAging(canonicalRecord)
            WolfBondChildhood.NormalizeRecordSafety(canonicalRecord)
            canonicalRecord.profileCleanupVersion = "v0.2d"
            canonicalRecord.logicalItemCount = #group.items
            canonicalRecord.hasProfileMarker = canonicalProfile ~= nil
            canonicalRecord.hasPhysicalBabyCarrier = group.baby ~= nil

            -- v0.1e: only one active ChildProfile marker is allowed for a childId.
            -- Extra profile markers are preserved but retired/ignored so repeated tests are idempotent.
            if #group.profiles > 1 then
                for i = 2, #group.profiles do
                    if WolfBondChildhood.RetireDuplicateProfileMarker(group.profiles[i], canonicalRecord) then
                        retiredDuplicateProfiles = retiredDuplicateProfiles + 1
                        repaired = repaired + 1
                    end
                end
            end

            for _, entry in ipairs(group.items) do
                local role = WolfBondChildhood.GetItemRole(entry.item)
                if role ~= "retired_duplicate_child_profile" then
                    local before = entry.record
                    WolfBondChildhood.StampObject(entry.item, canonicalRecord)
                    if before ~= canonicalRecord then repaired = repaired + 1 end
                end
            end
        end
    end

    p("duplicate repair complete logicalChildren=" .. tostring(groupCount)
        .. " repaired=" .. tostring(repaired)
        .. " retiredDuplicateProfiles=" .. tostring(retiredDuplicateProfiles))
    return true, groupCount, repaired, retiredDuplicateProfiles
end


function WolfBondChildhood.ConvertBabyToChildProfile(player, baby, forcedAge)
    -- HF67G1: when age-up is creating a real child actor, do not let the older
    -- profile-only lane retire/convert the physical baby first.
    if baby and baby.getModData then
        local okMD, bmd = pcall(function() return baby:getModData() end)
        if okMD and bmd and bmd.TDDUPHF67GChildSpawnPending == true then
            p("deferred child profile conversion while direct child actor is pending")
            return nil, nil
        end
    end
    if not player or not baby then
        return nil, "missing player or baby"
    end
    local record = WolfBondChildhood.GetRecord(baby)
    if not record then
        record = WolfBondChildhood.MakeRecord(player, nil, { source = "manual_register_v0_2_standalone" })
        WolfBondChildhood.StampObject(baby, record)
    end
    record.debugAgeYears = forcedAge or math.max(3, WolfBondChildhood.CalculateAge(record))
    WolfBondChildhood.UpdateRecordAging(record)
    WolfBondChildhood.NormalizeRecordSafety(record)
    record.convertedToProfile = true
    record.childActorCreated = false
    record.pendingControllableCharacter = true
    record.profileCleanupVersion = "v0.2-standalone"

    -- v0.1e: clean existing duplicate profile markers before deciding whether to create a new marker.
    if record.childId then
        WolfBondChildhood.RepairDuplicateInventoryRecords(player)
    end

    local existingProfile = nil
    if record.childId then
        existingProfile = WolfBondChildhood.FindChildProfileById(player, record.childId)
    end

    local profile = existingProfile
    if profile then
        WolfBondChildhood.StampObject(profile, record)
        if profile.setName then pcall(function() profile:setName((record.name or "Child") .. " - " .. tostring(record.stage)) end) end
        p("reused existing child profile marker childId=" .. tostring(record.childId) .. " age=" .. tostring(record.ageYears) .. " stage=" .. tostring(record.stage))
    elseif player.getInventory then
        local inv = player:getInventory()
        if inv then
            local ok, item = pcall(function() return inv:AddItem(WolfBondChildhood.PROFILE_ITEM) end)
            if ok and item then
                profile = item
                WolfBondChildhood.StampObject(profile, record)
                WolfBondChildhood.MarkItemRole(profile, "child_profile_marker")
                if item.setName then pcall(function() item:setName((record.name or "Child") .. " - " .. tostring(record.stage)) end) end
            end
        end
    end

    -- v0.2c: after age-3 conversion, the BabyCare carrier becomes a retired physical carrier.
    -- It is preserved in inventory for history/safety, but future systems no longer treat it as an active baby.
    if baby and baby.getModData then
        local role = WolfBondChildhood.GetItemRole(baby)
        if role == "physical_baby_carrier" and (tonumber(record.ageYears) or 0) >= 3 then
            local okRetire, retireReason = WolfBondChildhood.RetireBabyCarrier(player, baby, record)
            p("auto-retire carrier after child profile conversion childId=" .. tostring(record.childId)
                .. " ok=" .. tostring(okRetire) .. " reason=" .. tostring(retireReason))
        else
            local md = baby:getModData()
            md.WolfBondChildhood = record
            md.WolfBondChildhoodRecordRole = md.WolfBondChildhoodRecordRole or "physical_baby_carrier"
        end
    end
    WolfBondChildhood.RepairDuplicateInventoryRecords(player)
    p("converted to child profile childId=" .. tostring(record.childId) .. " age=" .. tostring(record.ageYears) .. " stage=" .. tostring(record.stage) .. " profileReused=" .. tostring(existingProfile ~= nil))
    if triggerEvent then
        pcall(function() triggerEvent("WolfBondChildhood_ChildProfileCreated", player, baby, profile, record) end)
    end
    return profile, record
end

function WolfBondChildhood.ApplyGrowthPresetToActor(actor, ageOrRecord)
    if not actor then return false, "missing actor" end
    local record = type(ageOrRecord) == "table" and ageOrRecord or nil
    local age = record and record.ageYears or tonumber(ageOrRecord) or 18
    local preset = WolfBondChildhood.GetGrowthPreset(age)
    if not preset then return false, "no preset for age " .. tostring(age) end
    stampActorSafety(actor, record or {ageYears=age})

    local md = actor:getModData()
    md.WolfBondChildhoodAppliedGrowth = {
        age = age,
        presetId = preset.id,
        heightMeters = preset.heightMeters,
        pelvisIdx = preset.pelvisIdx,
        scales = preset.scales,
        appliedBy = "WolfBondChildhood",
    }

    -- HF35 direct child morph owner. Growth data is frozen in WBC_GrowthPresets;
    -- no MarriageModelZ/MarriageGrowthTuner runtime bridge is required.
    local morph = WolfBondChildhood.ChildMorph
    if morph and type(morph.Apply) == "function" then
        local ok, applied, why = pcall(function()
            return morph.Apply(actor, age, "WBC_Core.ApplyGrowthPresetToActor")
        end)
        if ok and applied == true then return true, tostring(why or "direct_child_morph") end
        md.WolfBondChildhoodGrowthBridgeError = tostring(why or applied or "direct_child_morph_failed")
    end
    return true, "preset_stored_direct_morph_not_ready"
end


-- v0.2 child development, age gates, and toy comfort.
-- Data-only: no actor spawning, no adult hooks, no animations.
WolfBondChildhood.ToyCatalog = WolfBondChildhood.ToyCatalog or {
    ["WolfBond.PlushToy"] = {
        id = "plush",
        label = "Plush Toy",
        comfort = 18,
        boredom = -8,
        fear = -12,
        aptitude = "comfort",
        minAge = 3,
        maxAge = 17,
    },
    ["WolfBond.BuildingBlocks"] = {
        id = "blocks",
        label = "Building Blocks",
        comfort = 10,
        boredom = -12,
        fear = -3,
        aptitude = "creativity",
        minAge = 3,
        maxAge = 10,
    },
    ["WolfBond.ToyCar"] = {
        id = "toy_car",
        label = "Toy Car",
        comfort = 8,
        boredom = -10,
        fear = -2,
        aptitude = "mechanics_curiosity",
        minAge = 3,
        maxAge = 10,
    },
    ["WolfBond.DollFigure"] = {
        id = "doll_figure",
        label = "Doll / Action Figure",
        comfort = 10,
        boredom = -9,
        fear = -4,
        aptitude = "empathy",
        minAge = 3,
        maxAge = 12,
    },
    ["WolfBond.BallToy"] = {
        id = "ball",
        label = "Ball",
        comfort = 8,
        boredom = -12,
        fear = -2,
        aptitude = "fitness_play",
        minAge = 5,
        maxAge = 15,
    },
    ["WolfBond.DrawingSupplies"] = {
        id = "drawing",
        label = "Drawing Supplies",
        comfort = 12,
        boredom = -14,
        fear = -4,
        aptitude = "creative_stress_relief",
        minAge = 4,
        maxAge = 17,
    },
    ["WolfBond.PictureBook"] = {
        id = "picture_book",
        label = "Picture Book",
        comfort = 10,
        boredom = -10,
        fear = -3,
        aptitude = "reading_readiness",
        minAge = 3,
        maxAge = 8,
    },
    ["WolfBond.ToyTools"] = {
        id = "toy_tools",
        label = "Toy Tools",
        comfort = 7,
        boredom = -11,
        fear = -2,
        aptitude = "tinkering_curiosity",
        minAge = 5,
        maxAge = 12,
    },
    ["WolfBond.ToyMedicalKit"] = {
        id = "toy_medical",
        label = "Toy Medical Kit",
        comfort = 7,
        boredom = -9,
        fear = -2,
        aptitude = "gentle_hands",
        minAge = 5,
        maxAge = 12,
    },
}

function WolfBondChildhood.GetAgeGate(ageOrRecord)
    local age = tonumber(ageOrRecord) or 0
    if type(ageOrRecord) == "table" then
        age = tonumber(ageOrRecord.ageYears or ageOrRecord.debugAgeYears) or WolfBondChildhood.CalculateAge(ageOrRecord)
    end

    if age < 3 then
        return {
            id = "baby",
            label = "BabyCare item stage",
            education = "Care only",
            allowed = "BabyCare feeding, hygiene, warmth, naming",
            blocked = "No actor orders, no tools, no chores, no adult systems",
            toyFocus = "soft comfort only",
        }
    elseif age <= 4 then
        return {
            id = "toddler",
            label = "Toddler",
            education = (age >= 4) and "letters with parent help" or "picture books only",
            allowed = "follow/stay/play/nap/simple chatter",
            blocked = "weapons, tools, cooking, medical, corpses, heavy carry, generators, ladders/ropes, outside alone",
            toyFocus = "plush, blocks, picture book, doll",
        }
    elseif age <= 7 then
        return {
            id = "young_child",
            label = "Young Child",
            education = "beginner books with parent help",
            allowed = "toys, clean small messes, light items, water plants, feed animals, children books",
            blocked = "sharp tools, stove/oven, guns, driving, corpse handling, advanced medical, far travel alone",
            toyFocus = "plush, blocks, ball, drawing, toy tools",
        }
    elseif age <= 10 then
        return {
            id = "child",
            label = "Child",
            education = (age >= 10) and "intermediate books slowly" or "beginner books alone",
            allowed = "chores, sorting supplies, safe crops, parent-near forage, cold food prep, supervised bandaging",
            blocked = "firearms, driving, dangerous tools, generators, advanced medicine, combat role",
            toyFocus = "ball, drawing, toy tools, toy medical kit",
        }
    elseif age <= 12 then
        return {
            id = "preteen",
            label = "Preteen",
            education = "normal books with slower progress",
            allowed = "simple tools, helper carpentry, supervised hot cooking, basic first aid, sibling care",
            blocked = "driving, firearms, high-risk combat, generators/explosives, advanced medicine",
            toyFocus = "drawing, toy tools, toy medical kit",
        }
    elseif age <= 15 then
        return {
            id = "teen",
            label = "Early Teen",
            education = "most normal books",
            allowed = "real chores, basic melee defense training, simple cooking, farming/carpentry/first aid learning",
            blocked = "adult systems, pregnancy, romance, unrestricted firearms/driving",
            toyFocus = "drawing, ball, hobby comfort",
        }
    elseif age <= 17 then
        return {
            id = "older_teen",
            label = "Older Teen",
            education = "advanced books, slower unless bookish/fast learner",
            allowed = "most chores, guard home, nearby scavenging, cooking, repair, farming, fishing, basic medical, radios",
            blocked = "adult content, pregnancy, marriage/romance systems",
            toyFocus = "stress-relief/hobby comfort",
        }
    end

    return {
        id = "adult_family_member",
        label = "Adult Family Member",
        education = "full survivor education",
        allowed = "full playable survivor family member",
        blocked = "still excluded from WolfBond adult intimacy systems as descendant",
        toyFocus = "none required",
    }
end

function WolfBondChildhood.EnsureDevelopmentState(record)
    if not record then return nil end
    WolfBondChildhood.UpdateRecordAging(record)
    WolfBondChildhood.NormalizeRecordSafety(record)
    record.development = record.development or {}
    record.development.version = "v0.2"
    record.development.ageGate = WolfBondChildhood.GetAgeGate(record).id
    record.development.education = WolfBondChildhood.GetAgeGate(record).education
    record.development.toyComfort = record.development.toyComfort or {
        level = 0,
        lastToyId = nil,
        lastToyLabel = nil,
        lastAptitude = nil,
        updatedHour = nil,
        totalToyUses = 0,
    }
    record.development.aptitudes = record.development.aptitudes or {}
    return record.development
end

local function getItemFullTypeForToy(item)
    if not item or not item.getFullType then return nil end
    local ok, ft = pcall(function() return item:getFullType() end)
    if ok and ft then return tostring(ft) end
    return nil
end

function WolfBondChildhood.GetToyProfileForItem(itemOrFullType)
    local ft = itemOrFullType
    if type(itemOrFullType) ~= "string" then
        ft = getItemFullTypeForToy(itemOrFullType)
    end
    if not ft then return nil end
    return WolfBondChildhood.ToyCatalog[ft]
end

function WolfBondChildhood.IsToyItem(item)
    return WolfBondChildhood.GetToyProfileForItem(item) ~= nil
end

function WolfBondChildhood.IsToyAllowedForAge(toyProfile, age)
    if not toyProfile then return false end
    age = tonumber(age) or 0
    if toyProfile.minAge and age < tonumber(toyProfile.minAge) then return false end
    if toyProfile.maxAge and age > tonumber(toyProfile.maxAge) then return false end
    return true
end

function WolfBondChildhood.GetToyItemsInInventory(player)
    local toys = {}
    for _, item in ipairs(getInventoryItemsSafe(player)) do
        local profile = WolfBondChildhood.GetToyProfileForItem(item)
        if profile then
            toys[#toys + 1] = { item = item, profile = profile, fullType = getItemFullTypeForToy(item) }
        end
    end
    return toys
end

function WolfBondChildhood.FindBestToyForRecord(player, record)
    if not record then return nil, "missing_record" end
    WolfBondChildhood.UpdateRecordAging(record)
    local age = tonumber(record.ageYears) or 0
    local toys = WolfBondChildhood.GetToyItemsInInventory(player)
    local best = nil
    local bestScore = -999999

    for _, entry in ipairs(toys) do
        local allowed = WolfBondChildhood.IsToyAllowedForAge(entry.profile, age)
        local score = tonumber(entry.profile.comfort or 0) + math.abs(tonumber(entry.profile.boredom or 0))
        if not allowed then score = score - 1000 end
        if score > bestScore then
            best = entry
            bestScore = score
        end
    end

    if not best then return nil, "no_toys_found" end
    if not WolfBondChildhood.IsToyAllowedForAge(best.profile, age) then
        return nil, "no_age_appropriate_toys"
    end
    return best, "ok"
end

function WolfBondChildhood.ApplyToyComfort(record, toyProfile, source)
    if not record then return false, "missing_record" end
    if not toyProfile then return false, "missing_toy_profile" end
    WolfBondChildhood.UpdateRecordAging(record)
    WolfBondChildhood.NormalizeRecordSafety(record)

    if not WolfBondChildhood.IsToyAllowedForAge(toyProfile, record.ageYears) then
        return false, "toy_not_age_appropriate"
    end

    local dev = WolfBondChildhood.EnsureDevelopmentState(record)
    local comfort = dev.toyComfort
    local added = tonumber(toyProfile.comfort or 0)
    comfort.level = math.min(100, math.max(0, tonumber(comfort.level or 0) + added))
    comfort.lastToyId = tostring(toyProfile.id or "toy")
    comfort.lastToyLabel = tostring(toyProfile.label or "Toy")
    comfort.lastAptitude = tostring(toyProfile.aptitude or "comfort")
    comfort.lastBoredomDelta = tonumber(toyProfile.boredom or 0)
    comfort.lastFearDelta = tonumber(toyProfile.fear or 0)
    comfort.updatedHour = getWorldHours()
    comfort.totalToyUses = (tonumber(comfort.totalToyUses) or 0) + 1
    comfort.source = tostring(source or "toy_comfort")

    dev.aptitudes[comfort.lastAptitude] = math.min(100, (tonumber(dev.aptitudes[comfort.lastAptitude]) or 0) + 1)
    record.lastChildhoodInteraction = "toy_comfort:" .. tostring(comfort.lastToyId)
    record.childhoodPhaseVersion = "v0.2"
    return true, "toy_comfort_applied"
end

function WolfBondChildhood.ScanAndApplyToyComfort(player, record)
    if not record then return false, "missing_record" end
    local best, reason = WolfBondChildhood.FindBestToyForRecord(player, record)
    if not best then return false, reason end
    local ok, applyReason = WolfBondChildhood.ApplyToyComfort(record, best.profile, "inventory_scan")
    if not ok then return false, applyReason end
    return true, best
end

function WolfBondChildhood.GetChildCardText(record)
    if not record then return "Child Card: no record." end
    WolfBondChildhood.UpdateRecordAging(record)
    WolfBondChildhood.NormalizeRecordSafety(record)
    local dev = WolfBondChildhood.EnsureDevelopmentState(record)
    local gate = WolfBondChildhood.GetAgeGate(record)
    local toy = dev.toyComfort or {}
    local ok, problems = WolfBondChildhood.ValidateRecord(record)
    local problemText = "none"
    if problems and #problems > 0 then problemText = table.concat(problems, ",") end

    return "Child Card: " .. tostring(record.name or "Child")
        .. " | age=" .. tostring(record.ageYears)
        .. " " .. tostring(gate.label)
        .. " | education=" .. tostring(gate.education)
        .. " | toyComfort=" .. tostring(toy.level or 0)
        .. " lastToy=" .. tostring(toy.lastToyLabel or "none")
        .. " aptitude=" .. tostring(toy.lastAptitude or "none")
        .. " | noAdult=" .. tostring(record.noAdultContent)
        .. " censor=" .. tostring(record.childSafetyCensor)
        .. " valid=" .. tostring(ok)
        .. " toyComfort=" .. tostring(record.development and record.development.toyComfort and record.development.toyComfort.level or 0)
        .. " problems=" .. tostring(problemText)
end


function WolfBondChildhood.SummarizeRecord(record)
    if not record then return "No WolfBondChildhood record." end
    WolfBondChildhood.UpdateRecordAging(record)
    local preset = WolfBondChildhood.GetGrowthPreset(record.ageYears)
    local txt = "Child " .. tostring(record.name or "Baby")
        .. " | gender=" .. tostring(record.gender)
        .. " | age=" .. tostring(record.ageYears)
        .. " | stage=" .. tostring(record.stage)
        .. " | DOB day=" .. tostring(record.dob and record.dob.day or "?")
        .. "/" .. tostring(record.dob and record.dob.month or "?")
        .. "/" .. tostring(record.dob and record.dob.year or "?")
        .. " | preset=" .. tostring(preset and preset.id or "none")
        .. " | toyComfort=" .. tostring(record.development and record.development.toyComfort and record.development.toyComfort.level or 0)
        .. " | noAdultContent=true"
    return txt
end


-- v0.1a public safety/diagnostic helpers.
-- These are intentionally data-only. They do not spawn actors, drive animations, or touch adult modules.
function WolfBondChildhood.NormalizeRecordSafety(record)
    if not record then return nil end
    record.noAdultContent = true
    record.descendant = true
    record.familyRole = "child"
    local age = tonumber(record.ageYears or record.debugAgeYears) or WolfBondChildhood.CalculateAge(record)
    record.childSafetyCensor = true
    return record
end

function WolfBondChildhood.IsRecordAdultBlocked(record)
    if not record then return false end
    return record.noAdultContent == true or record.descendant == true or record.familyRole == "child"
end

function WolfBondChildhood.CanEnterAdultSystems(actorOrItemOrRecord)
    if actorOrItemOrRecord and type(actorOrItemOrRecord) == "table" and actorOrItemOrRecord.familyRole then
        return not WolfBondChildhood.IsRecordAdultBlocked(actorOrItemOrRecord)
    end
    return not WolfBondChildhood.IsNoAdultContent(actorOrItemOrRecord)
end

function WolfBondChildhood.ValidateRecord(record)
    local problems = {}
    if not record then
        problems[#problems+1] = "missing_record"
        return false, problems
    end

    WolfBondChildhood.UpdateRecordAging(record)
    WolfBondChildhood.NormalizeRecordSafety(record)

    if not record.childId or tostring(record.childId) == "" then problems[#problems+1] = "missing_childId" end
    if record.noAdultContent ~= true then problems[#problems+1] = "noAdultContent_not_true" end
    if record.descendant ~= true then problems[#problems+1] = "descendant_not_true" end
    if record.familyRole ~= "child" then problems[#problems+1] = "familyRole_not_child" end
    if (tonumber(record.ageYears) or 0) < 18 and record.childSafetyCensor ~= true then problems[#problems+1] = "minor_censor_not_true" end
    if not record.dob and not record.dobWorldAgeHours then problems[#problems+1] = "missing_dob" end
    if not record.stage then problems[#problems+1] = "missing_stage" end

    return #problems == 0, problems
end

function WolfBondChildhood.FormatRecordDiagnostic(record)
    if not record then return "record=nil" end
    WolfBondChildhood.UpdateRecordAging(record)
    WolfBondChildhood.NormalizeRecordSafety(record)
    local ok, problems = WolfBondChildhood.ValidateRecord(record)
    local problemText = "none"
    if problems and #problems > 0 then problemText = table.concat(problems, ",") end
    return "childId=" .. tostring(record.childId)
        .. " name=" .. tostring(record.name or "Baby")
        .. " gender=" .. tostring(record.gender)
        .. " age=" .. tostring(record.ageYears)
        .. " stage=" .. tostring(record.stage)
        .. " source=" .. tostring(record.source)
        .. " preset=" .. tostring(record.currentGrowthPresetId or "none")
        .. " noAdult=" .. tostring(record.noAdultContent)
        .. " descendant=" .. tostring(record.descendant)
        .. " role=" .. tostring(record.familyRole)
        .. " censor=" .. tostring(record.childSafetyCensor)
        .. " converted=" .. tostring(record.convertedToProfile)
        .. " actorCreated=" .. tostring(record.childActorCreated)
        .. " pendingActor=" .. tostring(record.pendingControllableCharacter)
        .. " valid=" .. tostring(ok)
        .. " toyComfort=" .. tostring(record.development and record.development.toyComfort and record.development.toyComfort.level or 0)
        .. " problems=" .. tostring(problemText)
end

function WolfBondChildhood.GetPipelineStatus()
    local status = {
        version = WolfBondChildhood.VERSION,
        modId = WolfBondChildhood.MODID,
        babyCareGlobal = WolfBondBabyCare ~= nil,
        babyCareCreateNewborn = WolfBondBabyCare and WolfBondBabyCare.CreateNewborn ~= nil or false,
        childhoodBirthEvent = Events and Events.WolfBondChildhood_NewbornCreated ~= nil or false,
        childhoodProfileEvent = Events and Events.WolfBondChildhood_ChildProfileCreated ~= nil or false,
        babyCareBirthEvent = Events and Events.WolfBondBabyCare_NewbornCreated ~= nil or false,
        adultBackendRequired = false,
        actorSpawningEnabled = false,
        toyComfortEnabled = true,
        childStatusCardEnabled = true,
        babiesRequirementSatisfied = WolfBondChildhood.IsBabiesRequirementSatisfied(),
        babiesProviderScrubEnabled = false,
        babiesMetadataBridgeEnabled = false,
        notes = "v0.2 standalone toy comfort + child status card; no Babies requirement; no child actor spawning.",
    }
    return status
end

function WolfBondChildhood.PrintPipelineStatus()
    local s = WolfBondChildhood.GetPipelineStatus()
    p("status version=" .. tostring(s.version)
        .. " BabyCare=" .. tostring(s.babyCareGlobal)
        .. " BabyCareCreateNewborn=" .. tostring(s.babyCareCreateNewborn)
        .. " events childhoodBirth=" .. tostring(s.childhoodBirthEvent)
        .. " childhoodProfile=" .. tostring(s.childhoodProfileEvent)
        .. " babyCareBirth=" .. tostring(s.babyCareBirthEvent)
        .. " adultBackendRequired=false actorSpawningEnabled=false toyComfort=true statusCard=true"
        .. " Babies=" .. tostring(s.babiesRequirementSatisfied)
        .. " BabiesScrub=" .. tostring(s.babiesProviderScrubEnabled))
    return s
end



local function shallowCopyTable(src)
    if type(src) ~= "table" then return src end
    local out = {}
    for k, v in pairs(src) do
        if type(v) == "table" then
            local nested = {}
            for nk, nv in pairs(v) do nested[nk] = nv end
            out[k] = nested
        else
            out[k] = v
        end
    end
    return out
end

local function getJavaListSize(list)
    if not list or not list.size then return 0 end
    local ok, size = pcall(function() return list:size() end)
    if ok and tonumber(size) then return tonumber(size) end
    return 0
end

local function collectJavaItems(list, out)
    out = out or {}
    local size = getJavaListSize(list)
    for i = 0, size - 1 do
        local ok, item = pcall(function() return list:get(i) end)
        if ok and item and item.getModData then out[#out + 1] = item end
    end
    return out
end

local function collectCraftRecipeItems(craftRecipeData)
    local items = {}
    if not craftRecipeData then return items end
    local getters = {
        "getAllConsumedItems",
        "getAllCreatedItems",
        "getAllKeepInputItems",
    }
    for _, method in ipairs(getters) do
        if craftRecipeData[method] then
            local ok, list = pcall(function() return craftRecipeData[method](craftRecipeData) end)
            if ok and list then collectJavaItems(list, items) end
        end
    end
    return items
end

local function getCreatedCraftRecipeItems(craftRecipeData)
    local items = {}
    if not craftRecipeData or not craftRecipeData.getAllCreatedItems then return items end
    local ok, list = pcall(function() return craftRecipeData:getAllCreatedItems() end)
    if ok and list then collectJavaItems(list, items) end
    return items
end

local function findWolfBondRecordSource(items)
    for _, item in ipairs(items or {}) do
        local rec = WolfBondChildhood.GetRecord(item)
        if rec and rec.childId then return item, rec end
    end
    return nil, nil
end

function WolfBondChildhood.RepairBabiesRecipeMetadata(craftRecipeData)
    local allItems = collectCraftRecipeItems(craftRecipeData)
    local sourceItem, record = findWolfBondRecordSource(allItems)
    if not sourceItem or not record then return false, "no_wolfbond_source" end

    local created = getCreatedCraftRecipeItems(craftRecipeData)
    local repaired = 0
    for _, target in ipairs(created) do
        local ft = getItemFullTypeSafe(target)
        if WolfBondChildhood.IsBabiesChildAssetFullType(ft) or isRealBabyCareBabyType(ft) then
            local recCopy = shallowCopyTable(record)
            WolfBondChildhood.StampObject(target, recCopy)
            WolfBondChildhood.MarkItemRole(target, "physical_baby_carrier")
            local md = getModDataTableSafe(target)
            if md then
                md.WolfBondChildID = recCopy.childId
                md.WolfBondBabyCare = md.WolfBondBabyCare or {}
                md.WolfBondBabyCare.childId = recCopy.childId
                md.WolfBondBabyCare.childhoodItemRole = "physical_baby_carrier"
            end
            repaired = repaired + 1
        end
    end
    return true, repaired
end

local function packResults(...)
    return { n = select("#", ...), ... }
end

local function unpackResults(t)
    local f = unpack or table.unpack
    return f(t, 1, t.n or #t)
end

function WolfBondChildhood.InstallBabiesMetadataBridge()
    if not BabiesRecipe or type(BabiesRecipe) ~= "table" or type(BabiesRecipe.OnCreate) ~= "table" then
        return true, "pending_babies_recipe_not_loaded", 0
    end
    if BabiesRecipe.OnCreate.__WolfBondChildhoodWrapped == true then
        return true, "already_installed", 0
    end

    local wrapped = 0
    for name, fn in pairs(BabiesRecipe.OnCreate) do
        if type(fn) == "function" then
            local original = fn
            BabiesRecipe.OnCreate[name] = function(...)
                local args = { n = select("#", ...), ... }
                local results = packResults(original(unpackResults(args)))
                pcall(function()
                    WolfBondChildhood.RepairBabiesRecipeMetadata(unpackResults(args))
                end)
                return unpackResults(results)
            end
            wrapped = wrapped + 1
        end
    end

    BabiesRecipe.OnCreate.__WolfBondChildhoodWrapped = true
    p("Babies metadata bridge installed wrappers=" .. tostring(wrapped))
    return true, "installed", wrapped
end

local function scrubItemList(items, blocked)
    if type(items) ~= "table" then return 0 end
    local removed = 0
    local i = 1
    while i <= #items do
        local value = items[i]
        if type(value) == "string" and blocked[value] == true then
            table.remove(items, i)
            if i <= #items and type(items[i]) == "number" then
                table.remove(items, i)
            end
            removed = removed + 1
        else
            i = i + 1
        end
    end
    return removed
end

local function scanDistributionTable(tbl, blocked, seen, depth)
    if type(tbl) ~= "table" then return 0, 0 end
    if seen[tbl] then return 0, 0 end
    if depth and depth > 8 then return 0, 0 end
    seen[tbl] = true

    local removed = 0
    local touched = 0
    if type(tbl.items) == "table" then
        local r = scrubItemList(tbl.items, blocked)
        if r > 0 then
            removed = removed + r
            touched = touched + 1
        end
    end

    for _, value in pairs(tbl) do
        if type(value) == "table" then
            local r, t = scanDistributionTable(value, blocked, seen, (depth or 0) + 1)
            removed = removed + r
            touched = touched + t
        end
    end

    return removed, touched
end

function WolfBondChildhood.ScrubBabiesDistributionTables()
    local blocked = WolfBondChildhood.BabiesCanonical and WolfBondChildhood.BabiesCanonical.blockedLoot or {}
    local removed = 0
    local touched = 0
    local seen = {}

    local roots = {
        Procedural = ProceduralDistributions,
        Suburbs = SuburbsDistributions,
        Vehicle = VehicleDistributions,
        DistributionRoot = Distributions,
    }

    for _, root in pairs(roots) do
        local r, t = scanDistributionTable(root, blocked, seen, 0)
        removed = removed + r
        touched = touched + t
    end

    WolfBondChildhood.__BabiesLootScrubLastRemoved = removed
    WolfBondChildhood.__BabiesLootScrubLastTouched = touched
    if removed > 0 then
        p("Babies provider loot scrub removed blocked entries=" .. tostring(removed) .. " touchedLists=" .. tostring(touched))
    else
        p("Babies provider loot scrub checked; no blocked wild-child entries present.")
    end
    return true, removed, touched
end

local function countBlockedInItemList(items, blocked)
    local count = 0
    if type(items) ~= "table" then return count end
    for i = 1, #items do
        if type(items[i]) == "string" and blocked[items[i]] == true then
            count = count + 1
        end
    end
    return count
end

local function countBlockedDistributionTable(tbl, blocked, seen, depth)
    if type(tbl) ~= "table" then return 0 end
    if seen[tbl] then return 0 end
    if depth and depth > 8 then return 0 end
    seen[tbl] = true

    local count = 0
    if type(tbl.items) == "table" then
        count = count + countBlockedInItemList(tbl.items, blocked)
    end
    for _, value in pairs(tbl) do
        if type(value) == "table" then
            count = count + countBlockedDistributionTable(value, blocked, seen, (depth or 0) + 1)
        end
    end
    return count
end

function WolfBondChildhood.CountBlockedBabiesDistributionEntries()
    local blocked = WolfBondChildhood.BabiesCanonical and WolfBondChildhood.BabiesCanonical.blockedLoot or {}
    local seen = {}
    local count = 0
    local roots = {
        Procedural = ProceduralDistributions,
        Suburbs = SuburbsDistributions,
        Vehicle = VehicleDistributions,
        DistributionRoot = Distributions,
    }
    for _, root in pairs(roots) do
        count = count + countBlockedDistributionTable(root, blocked, seen, 0)
    end
    return count
end

function WolfBondChildhood.DebugBabiesProviderScrub()
    local active = WolfBondChildhood.IsBabiesRequirementSatisfied()
    local okScrub, removed, touched = WolfBondChildhood.ScrubBabiesDistributionTables()
    local remaining = WolfBondChildhood.CountBlockedBabiesDistributionEntries()
    local okBridge, bridgeState, wrappers = WolfBondChildhood.InstallBabiesMetadataBridge()

    local status = {
        active = active,
        scrubOk = okScrub == true,
        removed = removed or 0,
        touched = touched or 0,
        blockedRemaining = remaining or 0,
        metadataBridgeOk = okBridge == true,
        metadataBridgeState = bridgeState,
        metadataWrappers = wrappers or 0,
    }
    status.ok = status.active == true and status.scrubOk == true and status.blockedRemaining == 0 and status.metadataBridgeOk == true

    p("Babies provider status active=" .. tostring(status.active)
        .. " scrubOk=" .. tostring(status.scrubOk)
        .. " removed=" .. tostring(status.removed)
        .. " touched=" .. tostring(status.touched)
        .. " blockedRemaining=" .. tostring(status.blockedRemaining)
        .. " metadataBridge=" .. tostring(status.metadataBridgeState)
        .. " wrappers=" .. tostring(status.metadataWrappers)
        .. " ok=" .. tostring(status.ok))

    return status.ok, status
end

local function onBabiesProviderBootScrub()
    pcall(function()
        WolfBondChildhood.DebugBabiesProviderScrub()
    end)
end

if Events and Events.OnGameBoot then
    Events.OnGameBoot.Add(onBabiesProviderBootScrub)
end
if Events and Events.OnGameStart then
    Events.OnGameStart.Add(onBabiesProviderBootScrub)
end


-- Stamp BabyCare babies created outside Childhood, including debug-spawned newborns.
local function onBabyCareNewbornCreated(parent, partner, baby, babyState)
    if not baby or not baby.getModData then return end
    local md = baby:getModData()
    if md and md.WolfBondChildhood then return end
    local opts = {
        source = "BabyCare_event_stamp",
        gender = babyState and babyState.gender or nil,
        name = babyState and babyState.name or nil,
        petName1 = babyState and babyState.petName1 or nil,
        petName2 = babyState and babyState.petName2 or nil,
    }
    local rec = WolfBondChildhood.MakeRecord(parent, partner, opts)
    WolfBondChildhood.StampObject(baby, rec)
    p("stamped BabyCare newborn event childId=" .. tostring(rec.childId))
end

if Events and Events.WolfBondBabyCare_NewbornCreated then
    Events.WolfBondBabyCare_NewbornCreated.Add(onBabyCareNewbornCreated)
elseif LuaEventManager and LuaEventManager.AddEvent then
    pcall(function() LuaEventManager.AddEvent("WolfBondBabyCare_NewbornCreated") end)
    if Events and Events.WolfBondBabyCare_NewbornCreated then
        Events.WolfBondBabyCare_NewbornCreated.Add(onBabyCareNewbornCreated)
    end
end

if LuaEventManager and LuaEventManager.AddEvent then
    pcall(function() LuaEventManager.AddEvent("WolfBondChildhood_NewbornCreated") end)
    pcall(function() LuaEventManager.AddEvent("WolfBondChildhood_ChildProfileCreated") end)
end

p("core loaded " .. tostring(WolfBondChildhood.VERSION))


-- WolfForge standalone cleanup overrides: keep any leftover Babies-provider debug helpers inert.
-- v0.2d: return the same tuple shape as the old provider branch so debug tests do not crash
-- when Babies is intentionally absent.
function WolfBondChildhood.RepairBabiesRecipeMetadata()
    return 0
end

function WolfBondChildhood.InstallBabiesMetadataBridge()
    print("[WolfBondChildhood] Babies metadata bridge disabled in standalone cleanup.")
    return true, "disabled_standalone", 0
end

function WolfBondChildhood.ScrubBabiesDistributionTables()
    return true, 0, 0
end

function WolfBondChildhood.CountBlockedBabiesDistributionEntries()
    return 0
end

function WolfBondChildhood.DebugBabiesProviderScrub()
    local status = {
        active = false,
        scrubOk = true,
        removed = 0,
        touched = 0,
        blockedRemaining = 0,
        metadataBridgeOk = true,
        metadataBridgeState = "disabled_standalone",
        metadataWrappers = 0,
        disabled = true,
        ok = true,
    }
    print("[WolfBondChildhood] Babies provider scrub disabled; standalone cleanup uses WolfBond-owned profile markers only.")
    return true, status
end
