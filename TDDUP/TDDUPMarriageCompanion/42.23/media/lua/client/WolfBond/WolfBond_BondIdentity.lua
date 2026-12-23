-- polished: load banner removed

WolfBond = WolfBond or {}
WolfBond.BondIdentity = WolfBond.BondIdentity or {
    loaded = true,
    version = "v26d1-hf55-marriage-progression",
    tick = 0,
    inWIFRefresh = false
}

WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.bondIdentityContext = WolfBond.Config.bondIdentityContext ~= false
WolfBond.Config.bondIdentityDebug = WolfBond.Config.bondIdentityDebug == true
WolfBond.Config.bondIdentityRefreshTicks = WolfBond.Config.bondIdentityRefreshTicks or 120

require "WolfBond/WolfBond_State"
require "WolfBond/WolfBond_AddressBook"

local STORE_KEY = "WolfBond_Pairs"

local function log(msg)
    if WolfBond.Config.bondIdentityDebug == true then
        print("WolfBond_BondIdentity: " .. tostring(msg))
    end
end

local function say(character, text)
    if not character or not text then return false end
    text = tostring(text)
    if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
        local ok, result = pcall(function() return WolfBond.PairedDialogue.say(character, text, nil) end)
        if ok and result ~= false then return true end
    end
    print("[WolfBond][subtitle-missing] " .. text)
    return false
end

local function safeNumber(v, fallback)
    v = tonumber(v)
    if v == nil then return fallback end
    return v
end

local function getItemFullType(item)
    if not item then return "nil" end
    if item.getFullType then
        local ok, value = pcall(function() return item:getFullType() end)
        if ok and value then return tostring(value) end
    end
    if item.getType then
        local ok, value = pcall(function() return item:getType() end)
        if ok and value then return tostring(value) end
    end
    return "unknown_item"
end

function WolfBond.BondIdentity.getStore()
    local data = nil
    if ModData and ModData.getOrCreate then
        local ok, result = pcall(function() return ModData.getOrCreate(STORE_KEY) end)
        if ok and type(result) == "table" then data = result end
    end

    if not data then
        WolfBond.__PairStoreFallback = WolfBond.__PairStoreFallback or {}
        data = WolfBond.__PairStoreFallback
    end

    data.version = data.version or WolfBond.BondIdentity.version
    data.nextPair = tonumber(data.nextPair) or 1
    data.activePairId = data.activePairId
    data.pairs = data.pairs or {}
    return data
end

function WolfBond.BondIdentity.transmitStore()
    if ModData and ModData.transmit then
        pcall(function() ModData.transmit(STORE_KEY) end)
    end
end

function WolfBond.BondIdentity.makePairId()
    local data = WolfBond.BondIdentity.getStore()
    local id = "wolfbond_pair_" .. tostring(data.nextPair or 1)
    data.nextPair = (tonumber(data.nextPair) or 1) + 1
    return id
end

function WolfBond.BondIdentity.getIdentity(character)
    local md = WolfBond.getModData(character)
    if not md then return nil end
    if type(md.WolfBondIdentity) == "table" then return md.WolfBondIdentity end
    return nil
end

function WolfBond.BondIdentity.getActivePairRecord()
    local data = WolfBond.BondIdentity.getStore()
    if not data.activePairId then return nil, nil end
    return data.pairs[data.activePairId], data.activePairId
end

function WolfBond.BondIdentity.findPairRecord(pairId)
    if not pairId then return nil end
    local data = WolfBond.BondIdentity.getStore()
    return data.pairs[tostring(pairId)]
end

function WolfBond.BondIdentity.findCharacterByKey(key)
    if not key then return nil end
    local list = WolfBond.getLocalPlayers and WolfBond.getLocalPlayers() or {}
    for _, character in ipairs(list) do
        if WolfBond.getCharacterKey(character) == tostring(key) then
            return character
        end
    end
    return nil
end

function WolfBond.BondIdentity.findPartnerFor(character)
    local identity = WolfBond.BondIdentity.getIdentity(character)
    if not identity or not identity.bondedPartnerKey then return nil end
    return WolfBond.BondIdentity.findCharacterByKey(identity.bondedPartnerKey)
end

function WolfBond.BondIdentity.isFamilyOrProtectedEntity(character)
    local md = WolfBond.getModData(character) or {}

    local p = md.WIFFamilyProfile or md.WolfBondFamilyProfile or md.WIFBodyProfile or {}
    if type(p) == "table" then
        local lifeStage = tostring(p.lifeStage or p.ageStage or p.stage or ""):lower()
        if lifeStage == "baby" or lifeStage == "child" or lifeStage == "teen" or lifeStage == "minor" or lifeStage == "toddler" then
            return true, "protected_life_stage_" .. lifeStage
        end
        if p.dependent == true or p.familyCareOnly == true or p.neverIntimacy == true then
            return true, "protected_dependent_or_family_care"
        end
    end

    local id = md.WolfBondIdentity or {}
    if type(id) == "table" then
        if id.familyCareLane == true or id.dependent == true then
            return true, "identity_family_care_lane"
        end
        local relation = tostring(id.relationToPlayer or id.relation or ""):lower()
        if relation == "parent" or relation == "sibling" or relation == "child" or relation == "descendant" or relation == "ancestor" then
            return true, "blocked_family_relation_" .. relation
        end
    end

    return false, nil
end

function WolfBond.BondIdentity.canBindAsAdultPartner(a, b)
    if not a or not b then return false, "missing_character" end
    if a == b then return false, "same_character" end

    local aBlocked, aReason = WolfBond.BondIdentity.isFamilyOrProtectedEntity(a)
    if aBlocked then return false, "player_" .. tostring(aReason) end

    local bBlocked, bReason = WolfBond.BondIdentity.isFamilyOrProtectedEntity(b)
    if bBlocked then return false, "partner_" .. tostring(bReason) end

    return true, "adult_partner_lane"
end

local function distanceBetween(a, b)
    if not a or not b then return nil end
    local dx = safeNumber(a:getX(), 0) - safeNumber(b:getX(), 0)
    local dy = safeNumber(a:getY(), 0) - safeNumber(b:getY(), 0)
    local dz = math.abs(safeNumber(a:getZ(), 0) - safeNumber(b:getZ(), 0))
    if dz > 0 then return nil end
    return math.sqrt(dx * dx + dy * dy)
end

local function sameBuilding(a, b)
    if WIF and WIF.sameBuilding then
        local ok, result = pcall(function() return WIF.sameBuilding(a, b) end)
        if ok then return result and true or false end
    end

    local function buildingOf(c)
        if not c or not c.getSquare then return nil end
        local ok, sq = pcall(function() return c:getSquare() end)
        if not ok or not sq then return nil end
        if sq.getBuilding then
            local ok2, building = pcall(function() return sq:getBuilding() end)
            if ok2 then return building end
        end
        return nil
    end

    local ba = buildingOf(a)
    local bb = buildingOf(b)
    return ba ~= nil and ba == bb
end

function WolfBond.BondIdentity.findWolfBondRing(character, pairId, ownerKey)
    local inv = character and character.getInventory and character:getInventory() or nil
    if not inv then return nil end

    local found = nil
    local seen = {}
    local function walk(container)
        if found or not container or seen[container] then return end
        seen[container] = true
        local items = nil
        if container.getItems then
            local ok, value = pcall(function() return container:getItems() end)
            if ok then items = value end
        end
        if not items then return end
        local size = 0
        pcall(function() size = items:size() end)
        for i = 0, size - 1 do
            local item = nil
            pcall(function() item = items:get(i) end)
            if item and item.getModData then
                local md = item:getModData()
                if md and md.WolfBondRing == true then
                    local pairMatch = (not pairId) or tostring(md.pairId or "") == tostring(pairId)
                    local ownerMatch = (not ownerKey) or tostring(md.ownerKey or "") == tostring(ownerKey)
                    if pairMatch and ownerMatch then found = item; return end
                end
            end
            local sub = nil
            if item and item.getInventory then pcall(function() sub = item:getInventory() end) end
            if sub then walk(sub) end
            if found then return end
        end
    end
    walk(inv)
    return found
end

function WolfBond.BondIdentity.describeRingItem(item)
    if not item then return { present = false } end
    local md = item.getModData and item:getModData() or {}
    local name = nil
    if item.getName then
        local ok, value = pcall(function() return item:getName() end)
        if ok then name = value end
    end
    return {
        present = true,
        name = name,
        pairId = md and md.pairId or nil,
        ownerName = md and md.ownerName or nil,
        spouseName = md and md.spouseName or nil,
        inscription = md and md.inscription or nil
    }
end

local function tryAddItem(inv, typeName)
    if not inv or not inv.AddItem then return nil end
    local ok, item = pcall(function() return inv:AddItem(typeName) end)
    if ok and item then return item end
    return nil
end


function WolfBond.BondIdentity.applyWeddingBandPresentation(item, pairRecord, ownerRole, source)
    if not item or not pairRecord then return nil end

    local ownerKey, ownerName, spouseKey, spouseName, ringId
    if ownerRole == "A" then
        ownerKey = pairRecord.spouseAKey
        ownerName = pairRecord.spouseAName
        spouseKey = pairRecord.spouseBKey
        spouseName = pairRecord.spouseBName
        ringId = pairRecord.ringAId
    else
        ownerKey = pairRecord.spouseBKey
        ownerName = pairRecord.spouseBName
        spouseKey = pairRecord.spouseAKey
        spouseName = pairRecord.spouseAName
        ringId = pairRecord.ringBId
    end

    local displayName = "Wedding ring - " .. tostring(ownerName or "Spouse")
    local inscription = "Till death do us part. Married to " .. tostring(spouseName or "their spouse") .. "."

    if item.setName then pcall(function() item:setName(displayName) end) end
    if item.setCustomName then pcall(function() item:setCustomName(true) end) end
    if item.setFavorite then pcall(function() item:setFavorite(true) end) end

    local md = item.getModData and item:getModData() or nil
    if md then
        md.WolfBondEngagementRing = false
        md.engagementConvertedAtHours = md.engagementConvertedAtHours or WolfBond.nowHours()
        md.WolfBondRing = true
        md.TillDeathWeddingBand = true
        md.WolfBondRingBenefit = "attack_together"
        md.WolfBondCombatSynergy = true
        md.version = WolfBond.BondIdentity.version
        md.pairId = pairRecord.pairId
        md.ringId = ringId
        md.ownerKey = ownerKey
        md.ownerName = ownerName
        md.spouseKey = spouseKey
        md.spouseName = spouseName
        md.inscription = inscription
        md.relationship = "spouse"
        md.noFamilyCareLane = true
        md.adultPartnerLane = true
        md.createdBy = md.createdBy or pairRecord.establishedBy
        md.createdAtHours = md.createdAtHours or WolfBond.nowHours()
        md.upgradedBy = source or "applyWeddingBandPresentation"
        md.upgradedAtHours = WolfBond.nowHours()
    end

    return item
end

function WolfBond.BondIdentity.createWeddingBandFor(character, pairRecord, ownerRole)
    if not character or not pairRecord then return nil end

    local ownerKey, ownerName, spouseKey, spouseName, ringId
    if ownerRole == "A" then
        ownerKey = pairRecord.spouseAKey
        ownerName = pairRecord.spouseAName
        spouseKey = pairRecord.spouseBKey
        spouseName = pairRecord.spouseBName
        ringId = pairRecord.ringAId
    else
        ownerKey = pairRecord.spouseBKey
        ownerName = pairRecord.spouseBName
        spouseKey = pairRecord.spouseAKey
        spouseName = pairRecord.spouseAName
        ringId = pairRecord.ringBId
    end

    local existing = WolfBond.BondIdentity.findWolfBondRing(character, pairRecord.pairId, ownerKey)
    if existing then
        WolfBond.BondIdentity.applyWeddingBandPresentation(existing, pairRecord, ownerRole, "existing_ring_upgrade")
        return existing
    end

    local inv = character.getInventory and character:getInventory() or nil
    if not inv then return nil end

    local candidates = {
        "Base.Ring_Left_RingFinger_Gold",
        "Base.Ring_Right_RingFinger_Gold",
        "Base.Ring_Left_MiddleFinger_Gold",
        "Base.Ring_Right_MiddleFinger_Gold",
        "Base.Ring_Left_RingFinger_Silver",
        "Base.Ring_Right_RingFinger_Silver"
    }

    local item = nil
    for _, typeName in ipairs(candidates) do
        item = tryAddItem(inv, typeName)
        if item then break end
    end

    if not item then
        print("WolfBond_BondIdentity: could not create wedding band item; no vanilla ring candidate resolved")
        return nil
    end

    WolfBond.BondIdentity.applyWeddingBandPresentation(item, pairRecord, ownerRole, "new_ring_create")

    print("WolfBond_BondIdentity: ring created " .. tostring(ownerName) .. " -> " .. tostring(spouseName) .. " item=" .. getItemFullType(item) .. " ringId=" .. tostring(ringId))
    return item
end

function WolfBond.BondIdentity.ensureWeddingBands(pairRecord, spouseA, spouseB)
    if not pairRecord then return end
    if spouseA then WolfBond.BondIdentity.createWeddingBandFor(spouseA, pairRecord, "A") end
    if spouseB then WolfBond.BondIdentity.createWeddingBandFor(spouseB, pairRecord, "B") end
end

function WolfBond.BondIdentity.repairWeddingBands(pairRecord, spouseA, spouseB, source)
    pairRecord = pairRecord or WolfBond.BondIdentity.getActivePairRecord()
    if not pairRecord then
        print("WolfBond_BondIdentity: repair wedding bands failed - no active pair")
        return false, "no_active_pair"
    end

    spouseA = spouseA or WolfBond.BondIdentity.findCharacterByKey(pairRecord.spouseAKey)
    spouseB = spouseB or WolfBond.BondIdentity.findCharacterByKey(pairRecord.spouseBKey)

    if spouseA then WolfBond.BondIdentity.createWeddingBandFor(spouseA, pairRecord, "A") end
    if spouseB then WolfBond.BondIdentity.createWeddingBandFor(spouseB, pairRecord, "B") end

    WolfBond.BondIdentity.refreshPairSignals(pairRecord, spouseA, spouseB, source or "repairWeddingBands")
    print("WolfBond_BondIdentity: wedding bands repaired/refreshed for " .. tostring(pairRecord.pairId))
    return true, "repaired"
end

function WolfBond.BondIdentity.writeIdentity(character, pairRecord, role, partnerKey, partnerName)
    local md = WolfBond.getModData(character)
    if not md or not pairRecord then return end

    md.WolfBondIdentity = md.WolfBondIdentity or {}
    md.WolfBondIdentity.version = WolfBond.BondIdentity.version
    md.WolfBondIdentity.pairId = pairRecord.pairId
    md.WolfBondIdentity.role = role
    md.WolfBondIdentity.relationship = "spouse"
    md.WolfBondIdentity.bondedPartnerKey = partnerKey
    md.WolfBondIdentity.bondedPartnerName = partnerName
    md.WolfBondIdentity.adultPartnerLane = true
    md.WolfBondIdentity.familyCareLane = false
    md.WolfBondIdentity.dependent = false
    md.WolfBondIdentity.establishedBy = pairRecord.establishedBy
    md.WolfBondIdentity.establishedAtHours = pairRecord.establishedAtHours
    md.WolfBondIdentity.marriageOrigin = pairRecord.marriageOrigin
    md.WolfBondIdentity.marriedAtHours = pairRecord.marriedAtHours
    md.WolfBondIdentity.marriageEstablishedBy = pairRecord.marriageEstablishedBy
end

function WolfBond.BondIdentity.bindPair(spouseA, spouseB, source)
    local ok, reason = WolfBond.BondIdentity.canBindAsAdultPartner(spouseA, spouseB)
    if not ok then
        print("WolfBond_BondIdentity: bind blocked - " .. tostring(reason))
        say(spouseA, "Bind blocked - " .. tostring(reason))
        return nil, reason
    end

    local data = WolfBond.BondIdentity.getStore()
    local pairId = WolfBond.BondIdentity.makePairId()

    local aKey = WolfBond.getCharacterKey(spouseA)
    local bKey = WolfBond.getCharacterKey(spouseB)
    local aName = WolfBond.getDisplayName(spouseA)
    local bName = WolfBond.getDisplayName(spouseB)

    local pairRecord = {
        version = WolfBond.BondIdentity.version,
        pairId = pairId,
        spouseAKey = aKey,
        spouseBKey = bKey,
        spouseAName = aName,
        spouseBName = bName,
        ringAId = pairId .. "_ring_A",
        ringBId = pairId .. "_ring_B",
        relationship = "spouse",
        adultPartnerLane = true,
        familyCareLane = false,
        establishedBy = source or "manual_bind",
        establishedAtHours = WolfBond.nowHours(),
        marriageOrigin = ((tostring(source or ""):find("mood_arc_start", 1, true) or tostring(source or "") == "new_save_onboarding") and "pre_game_start" or "pre_existing_or_manual"),
        marriedAtHours = ((tostring(source or ""):find("mood_arc_start", 1, true) or tostring(source or "") == "new_save_onboarding") and 0 or WolfBond.nowHours()),
        marriageEstablishedBy = source or "manual_bind",
        safetyPolicyVersion = "adult_partner_only_v1"
    }

    if WolfBond.AddressBook and WolfBond.AddressBook.defaultAddressBookForPair then
        pairRecord.addressBook = WolfBond.AddressBook.defaultAddressBookForPair(pairRecord)
    end

    data.pairs[pairId] = pairRecord
    data.activePairId = pairId
    data.version = WolfBond.BondIdentity.version

    WolfBond.BondIdentity.writeIdentity(spouseA, pairRecord, "spouseA", bKey, bName)
    WolfBond.BondIdentity.writeIdentity(spouseB, pairRecord, "spouseB", aKey, aName)
    WolfBond.BondIdentity.ensureWeddingBands(pairRecord, spouseA, spouseB)
    WolfBond.BondIdentity.refreshPairSignals(pairRecord, spouseA, spouseB, "bindPair")
    WolfBond.BondIdentity.transmitStore()

    print("WolfBond_BondIdentity: bonded pair established " .. tostring(pairId) .. " :: " .. tostring(aName) .. " + " .. tostring(bName))

    if tostring(source or "") ~= "new_save_onboarding" then
        say(spouseA, "No matter what happens, we face it together.")
        say(spouseB, "Together.")
    end

    return pairRecord, "bound"
end

-- HF55: Promote an existing Mood Arc social pair into legal spouse identity
-- without allocating a new pairId or reseeding relationship axes/history.
function WolfBond.BondIdentity.promoteSocialPairToSpouse(pairRecord, spouseA, spouseB, source, ringA, ringB)
    if type(pairRecord) ~= "table" or not pairRecord.pairId then return nil, "missing_social_pair" end
    local ok, reason = WolfBond.BondIdentity.canBindAsAdultPartner(spouseA, spouseB)
    if not ok then return nil, reason end

    local aKey = WolfBond.getCharacterKey(spouseA)
    local bKey = WolfBond.getCharacterKey(spouseB)
    local expectedA = tostring(pairRecord.spouseAKey or "")
    local expectedB = tostring(pairRecord.spouseBKey or "")
    if expectedA ~= "" and expectedB ~= "" then
        if tostring(aKey) == expectedB and tostring(bKey) == expectedA then
            spouseA, spouseB = spouseB, spouseA
            aKey, bKey = bKey, aKey
            ringA, ringB = ringB, ringA
        elseif tostring(aKey) ~= expectedA or tostring(bKey) ~= expectedB then
            return nil, "social_pair_character_mismatch"
        end
    end

    local data = WolfBond.BondIdentity.getStore()
    pairRecord.version = WolfBond.BondIdentity.version
    pairRecord.spouseAKey = aKey
    pairRecord.spouseBKey = bKey
    pairRecord.spouseAName = WolfBond.getDisplayName(spouseA)
    pairRecord.spouseBName = WolfBond.getDisplayName(spouseB)
    pairRecord.ringAId = pairRecord.ringAId or (tostring(pairRecord.pairId) .. "_ring_A")
    pairRecord.ringBId = pairRecord.ringBId or (tostring(pairRecord.pairId) .. "_ring_B")
    pairRecord.relationship = "spouse"
    pairRecord.relationshipStage = "spouse"
    pairRecord.stage = "spouse"
    pairRecord.noWeddingBands = false
    pairRecord.adultPartnerLane = true
    pairRecord.familyCareLane = false
    pairRecord.engaged = false
    pairRecord.engagementCompletedAtHours = WolfBond.nowHours()
    pairRecord.marriageOrigin = "gameplay"
    pairRecord.preGameMarriage = false
    pairRecord.marriedAtHours = WolfBond.nowHours()
    pairRecord.marriageEstablishedBy = source or "gameplay_marriage"
    pairRecord.safetyPolicyVersion = pairRecord.safetyPolicyVersion or "adult_partner_only_v1"

    data.pairs[tostring(pairRecord.pairId)] = pairRecord
    data.activePairId = tostring(pairRecord.pairId)
    data.version = WolfBond.BondIdentity.version

    WolfBond.BondIdentity.writeIdentity(spouseA, pairRecord, "spouseA", pairRecord.spouseBKey, pairRecord.spouseBName)
    WolfBond.BondIdentity.writeIdentity(spouseB, pairRecord, "spouseB", pairRecord.spouseAKey, pairRecord.spouseAName)

    local M = TDDUP and TDDUP.MoodArc or nil
    if M and type(M.SetStage) == "function" then
        pcall(M.SetStage, spouseA, spouseB, "spouse", "gameplay_marriage", false)
        pcall(M.SetStage, spouseB, spouseA, "spouse", "gameplay_marriage", false)
        local pairA = M.GetPairRoot and M.GetPairRoot(spouseA, spouseB) or nil
        local pairB = M.GetPairRoot and M.GetPairRoot(spouseB, spouseA) or nil
        for _, pr in ipairs({pairA, pairB}) do
            if pr then
                pr.flags = pr.flags or {}
                pr.flags.spouse = true
                pr.flags.engaged = false
                pr.flags.petNamesUnlocked = true
                pr.flags.marriedAtHours = pairRecord.marriedAtHours
                pr.flags.marriageOrigin = "gameplay"
                pr.stage = "spouse"
                pr.stageOverride = false
            end
        end
    end

    if ringA then WolfBond.BondIdentity.applyWeddingBandPresentation(ringA, pairRecord, "A", "gameplay_vows") end
    if ringB then WolfBond.BondIdentity.applyWeddingBandPresentation(ringB, pairRecord, "B", "gameplay_vows") end
    WolfBond.BondIdentity.ensureWeddingBands(pairRecord, spouseA, spouseB)
    WolfBond.BondIdentity.refreshPairSignals(pairRecord, spouseA, spouseB, "gameplay_marriage")
    WolfBond.BondIdentity.transmitStore()

    print("WolfBond_BondIdentity: social pair promoted to spouse pair=" .. tostring(pairRecord.pairId)
        .. " origin=gameplay axesPreserved=true")
    return pairRecord, "promoted"
end

function WolfBond.BondIdentity.clearCharacterPairData(character, pairId, source)
    if not character then return end
    local md = WolfBond.getModData(character)
    if not md then return end

    md.WolfBondIdentity = nil
    md.WIFPartnerComfortOverride = nil
    md.WIFReadinessOverride = nil

    -- Remove WolfBond's passive consumer mirror so diagnostics cannot show stale pair-owned effects.
    md.WolfBondWIFConsumer = {
        version = WolfBond.BondIdentity.version,
        active = false,
        clearedBy = source or "clear_pair",
        clearedAtHours = WolfBond.nowHours()
    }

    -- Push an explicit no-partner state into WIF if it is present. This is still passive:
    -- no actions, animations, moodles, stats, or orders are changed.
    if WIF then
        pcall(function()
            if WIF.setSeparationSupportState then
                WIF.setSeparationSupportState(character, "WolfBondPairCleared", {
                    known = false,
                    reason = "bond_pair_cleared"
                })
            end
            if WIF.setComfortState then
                WIF.setComfortState(character, "WolfBondPairCleared", {
                    known = false,
                    score = 0,
                    reason = "bond_pair_cleared",
                    warmthBonus = 0,
                    stressRelief = 0
                })
            end
            if WIF.setPartnerComfortState then
                WIF.setPartnerComfortState(character, "WolfBondPairCleared", {
                    known = true,
                    partnerKey = nil,
                    partnerName = nil,
                    distance = nil,
                    sameBuilding = false,
                    safety = 0.85,
                    privacy = 0,
                    cleanliness = nil,
                    restedness = 0.65,
                    injuryPenalty = 0,
                    stressPenalty = 0,
                    panicPenalty = 0,
                    separationPenalty = 0,
                    cycleDiscomfortPenalty = 0,
                    hygienePenalty = 0,
                    pregnancySupportNeed = 0,
                    lactationComfortNeed = 0,
                    familyCarePriority = 0,
                    familyCareBlock = false,
                    finalComfort = 0.0,
                    readinessAllowed = false,
                    blockReason = "no_partner_detected",
                    blockDetails = { clearedPairId = pairId },
                    policyEligible = false,
                    policyReason = "bond_pair_cleared",
                    notes = "Passive clear; no actions, animations, moodles, or stats changed."
                })
            end
            if WIF.BondSignals and WIF.BondSignals.writeAggregate then
                WIF.BondSignals.writeAggregate(character)
            end
        end)
    end

    if md.WolfBondMatureSignals and type(md.WolfBondMatureSignals.currentWIFBondInputs) == "table" then
        md.WolfBondMatureSignals.currentWIFBondInputs.bondPairClearedAtHours = WolfBond.nowHours()
    end
end

function WolfBond.BondIdentity.clearActivePair(source)
    local data = WolfBond.BondIdentity.getStore()
    local pairId = data.activePairId
    local pair = pairId and data.pairs[pairId] or nil

    if pair then
        local a = WolfBond.BondIdentity.findCharacterByKey(pair.spouseAKey)
        local b = WolfBond.BondIdentity.findCharacterByKey(pair.spouseBKey)
        WolfBond.BondIdentity.clearCharacterPairData(a, pairId, source or "manual_clear")
        WolfBond.BondIdentity.clearCharacterPairData(b, pairId, source or "manual_clear")
    end

    data.activePairId = nil
    data.clearArmedUntil = nil
    data.clearArmedBy = nil
    data.clearedBy = source or "manual_clear"
    data.clearedAtHours = WolfBond.nowHours()
    WolfBond.BondIdentity.transmitStore()
    print("WolfBond_BondIdentity: active bonded pair cleared and WIF pair-owned mirrors reset")
end

function WolfBond.BondIdentity.armClearActivePair(player, source)
    local data = WolfBond.BondIdentity.getStore()
    if not data.activePairId then
        print("WolfBond_BondIdentity: clear not armed - no active pair")
        if player then say(player, "No active bonded pair.") end
        return false, "no_active_pair"
    end

    data.clearArmedUntil = WolfBond.nowHours() + 0.05 -- roughly three in-game minutes
    data.clearArmedBy = source or "context_arm_clear"
    WolfBond.BondIdentity.transmitStore()
    print("WolfBond_BondIdentity: clear armed; right-click again and choose CONFIRM Clear Bonded Partner")
    if player then say(player, "Clear armed. Right-click again to confirm.") end
    return true, "armed"
end

function WolfBond.BondIdentity.isClearArmed()
    local data = WolfBond.BondIdentity.getStore()
    local untilHour = tonumber(data.clearArmedUntil)
    return untilHour ~= nil and WolfBond.nowHours() <= untilHour
end

function WolfBond.BondIdentity.confirmClearActivePair(source)
    if not WolfBond.BondIdentity.isClearArmed() then
        print("WolfBond_BondIdentity: clear blocked - not armed")
        return false, "not_armed"
    end
    WolfBond.BondIdentity.clearActivePair(source or "context_confirm_clear")
    return true, "cleared"
end

function WolfBond.BondIdentity.getRingStatus(character)
    local identity = WolfBond.BondIdentity.getIdentity(character)
    if not identity or not identity.pairId then return { hasIdentity = false, ringPresent = false } end

    local ring = WolfBond.BondIdentity.findWolfBondRing(character, identity.pairId, WolfBond.getCharacterKey(character))
    local info = WolfBond.BondIdentity.describeRingItem(ring)
    info.hasIdentity = true
    info.pairId = identity.pairId
    info.role = identity.role
    info.partnerKey = identity.bondedPartnerKey
    info.partnerName = identity.bondedPartnerName
    return info
end

function WolfBond.BondIdentity.applyWIFOverrideFor(character, partner, source)
    if not character or not partner then return nil end
    local md = WolfBond.getModData(character)
    if not md then return nil end

    local partnerKey = WolfBond.getCharacterKey(partner)
    local partnerName = WolfBond.getDisplayName(partner)
    local dist = distanceBetween(character, partner) or 999
    local same = sameBuilding(character, partner)
    local proximityComfort = math.max(0, math.min(1, 1.0 - (dist / 24.0)))
    if same then proximityComfort = math.min(1, proximityComfort + 0.10) end
    local separationStress = 0
    if dist > 12 then separationStress = math.max(0, math.min(1, (dist - 12) / 88)) end

    md.WIFPartnerComfortOverride = {
        source = source or "WolfBondExplicitPair",
        partnerPresent = true,
        partnerKey = partnerKey,
        partnerName = partnerName,
        distance = dist,
        sameBuilding = same,
        relationData = {
            relationship = "spouse",
            adultPartnerLane = true,
            familyCareLane = false
        }
    }

    if WIF and WIF.setSeparationSupportState and WIF.setComfortState then
        WolfBond.BondIdentity.inWIFRefresh = true
        pcall(function()
            WIF.setSeparationSupportState(character, "WolfBondExplicitPair", {
                known = true,
                partnerKey = partnerKey,
                partnerName = partnerName,
                distance = dist,
                sameBuilding = same,
                proximityComfort = proximityComfort,
                separationStress = separationStress,
                pregnancySensitivity = 0
            })
            WIF.setComfortState(character, "WolfBondExplicitPair", {
                known = true,
                score = proximityComfort,
                reason = same and "bonded_spouse_same_building" or "bonded_spouse_proximity",
                warmthBonus = proximityComfort * 0.12,
                stressRelief = proximityComfort * 0.08
            })
            if WIF.PartnerComfort and WIF.PartnerComfort.scanPlayer then
                WIF.PartnerComfort.scanPlayer(character, { character, partner })
            end
            if WIF.BondSignals and WIF.BondSignals.writeAggregate then
                WIF.BondSignals.writeAggregate(character)
            end
        end)
        WolfBond.BondIdentity.inWIFRefresh = false
    end

    return md.WIFPartnerComfortOverride
end

function WolfBond.BondIdentity.refreshPairSignals(pairRecord, spouseA, spouseB, source)
    pairRecord = pairRecord or WolfBond.BondIdentity.getActivePairRecord()
    if not pairRecord then return nil end

    spouseA = spouseA or WolfBond.BondIdentity.findCharacterByKey(pairRecord.spouseAKey)
    spouseB = spouseB or WolfBond.BondIdentity.findCharacterByKey(pairRecord.spouseBKey)

    if spouseA and spouseB then
        WolfBond.BondIdentity.writeIdentity(spouseA, pairRecord, "spouseA", pairRecord.spouseBKey, pairRecord.spouseBName)
        WolfBond.BondIdentity.writeIdentity(spouseB, pairRecord, "spouseB", pairRecord.spouseAKey, pairRecord.spouseAName)
        WolfBond.BondIdentity.ensureWeddingBands(pairRecord, spouseA, spouseB)
        WolfBond.BondIdentity.applyWIFOverrideFor(spouseA, spouseB, source or "refreshPair")
        WolfBond.BondIdentity.applyWIFOverrideFor(spouseB, spouseA, source or "refreshPair")
        return true
    end

    return false
end

function WolfBond.BondIdentity.refreshForCharacter(character, source)
    local identity = WolfBond.BondIdentity.getIdentity(character)
    if identity and identity.pairId then
        local pair = WolfBond.BondIdentity.findPairRecord(identity.pairId)
        if pair then
            return WolfBond.BondIdentity.refreshPairSignals(pair, nil, nil, source or "refreshForCharacter")
        end
    end

    local pair = WolfBond.BondIdentity.getActivePairRecord()
    if pair then
        return WolfBond.BondIdentity.refreshPairSignals(pair, nil, nil, source or "refreshActivePair")
    end

    return nil
end

function WolfBond.BondIdentity.bindNearbyCompanion(playerIndex)
    playerIndex = tonumber(playerIndex) or 0
    local player = getSpecificPlayer and getSpecificPlayer(playerIndex) or getPlayer()
    if not player then return nil, "no_player" end

    local member = nil
    if WolfCompanion and WolfCompanion.findNearbyInactiveMember then
        member = WolfCompanion.findNearbyInactiveMember(playerIndex)
    end

    if not member then
        print("WolfBond_BondIdentity: no nearby companion to bind")
        say(player, "No nearby companion to bind.")
        return nil, "no_nearby_companion"
    end

    return WolfBond.BondIdentity.bindPair(player, member, "manual_context_bind")
end

function WolfBond.BondIdentity.printActivePair()
    local pair, pairId = WolfBond.BondIdentity.getActivePairRecord()
    print("===== WolfBond Active Pair =====")
    if not pair then
        print("No active pair")
        print("===== End Pair =====")
        return
    end

    print("pairId=" .. tostring(pairId))
    print("spouseA=" .. tostring(pair.spouseAName) .. " key=" .. tostring(pair.spouseAKey))
    print("spouseB=" .. tostring(pair.spouseBName) .. " key=" .. tostring(pair.spouseBKey))
    print("establishedBy=" .. tostring(pair.establishedBy) .. " atHours=" .. tostring(pair.establishedAtHours))
    print("ringAId=" .. tostring(pair.ringAId))
    print("ringBId=" .. tostring(pair.ringBId))
    if WolfBond.AddressBook and WolfBond.AddressBook.describe then
        WolfBond.AddressBook.describe(pair)
    end
    print("===== End Pair =====")
end

function WolfBond.BondIdentity.onFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if WolfBond.Config.bondIdentityContext ~= true then return end
    if not context or not context.addOption then return end

    local player = getSpecificPlayer and getSpecificPlayer(playerIndex) or getPlayer()
    if not player then return end

    local activePair = WolfBond.BondIdentity.getActivePairRecord()
    local nearby = WolfCompanion and WolfCompanion.findNearbyInactiveMember and WolfCompanion.findNearbyInactiveMember(playerIndex) or nil

    if nearby and not activePair then
        local label = "Bind Nearby Companion as Spouse"
        context:addOption(label, nil, function()
            WolfBond.BondIdentity.bindNearbyCompanion(playerIndex)
        end)
    elseif activePair then
        -- 0.1.23 polished menu cleanup:
        -- Bond identity maintenance stays automatic; no public debug options.
        return
    end
end

function WolfBond.BondIdentity.onMinute()
    WolfBond.BondIdentity.refreshPairSignals(nil, nil, nil, "EveryOneMinute")
end

function WolfBond.BondIdentity.onGameStart()
    local pair = WolfBond.BondIdentity.getActivePairRecord()
    if pair then
        WolfBond.BondIdentity.repairWeddingBands(pair, nil, nil, "OnGameStart_ring_upgrade")
    else
        WolfBond.BondIdentity.refreshPairSignals(nil, nil, nil, "OnGameStart")
    end
end

if Events and Events.OnFillWorldObjectContextMenu and not WolfBond.BondIdentity.contextRegistered then
    Events.OnFillWorldObjectContextMenu.Add(WolfBond.BondIdentity.onFillWorldObjectContextMenu)
    WolfBond.BondIdentity.contextRegistered = true
end

if Events and Events.EveryOneMinute and not WolfBond.BondIdentity.minuteRegistered then
    Events.EveryOneMinute.Add(WolfBond.BondIdentity.onMinute)
    WolfBond.BondIdentity.minuteRegistered = true
end

if Events and Events.OnGameStart and not WolfBond.BondIdentity.gameStartRegistered then
    Events.OnGameStart.Add(WolfBond.BondIdentity.onGameStart)
    WolfBond.BondIdentity.gameStartRegistered = true
end
