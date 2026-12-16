-- TDDUP HF55 - gameplay marriage progression.
-- Lover -> proposal/engagement -> exchange vows -> spouse.
-- Uses the existing MoodArc pair and BondIdentity system; no polling or OnTick.

pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_Core")
pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_StageHelpers")
pcall(require, "WolfBond/WolfBond_BondIdentity")
pcall(require, "WolfBond/WolfBond_PairedDialogue")
pcall(require, "TDDUPMoodArc/TDDUP_RelationshipEvents")

WolfBond = WolfBond or {}
WolfBond.MarriageProgression = WolfBond.MarriageProgression or {}
local MP = WolfBond.MarriageProgression
MP.loaded = true
MP.version = "0.1-hf55-gameplay-marriage-progression"
MP.proposalRetryHours = 24
MP.proposalLeaseOwner = "manual.relationship.marriage"

local SOCIAL_STORE_KEY = "TDDUPMoodArc_SocialPairs"

local function nowHours()
    if WolfBond and WolfBond.nowHours then
        local ok, value = pcall(WolfBond.nowHours)
        if ok and tonumber(value) then return tonumber(value) end
    end
    if getGameTime then
        local ok, gt = pcall(getGameTime)
        if ok and gt and gt.getWorldAgeHours then
            local ok2, value = pcall(function() return gt:getWorldAgeHours() end)
            if ok2 and tonumber(tostring(value)) then return tonumber(tostring(value)) end
        end
    end
    return 0
end

local function characterKey(character)
    if character and WolfBond and WolfBond.getCharacterKey then
        local ok, value = pcall(function() return WolfBond.getCharacterKey(character) end)
        if ok and value then return tostring(value) end
    end
    return tostring(character or "unknown")
end

local function characterName(character, fallback)
    if character and WolfBond and WolfBond.getDisplayName then
        local ok, value = pcall(function() return WolfBond.getDisplayName(character) end)
        if ok and value and tostring(value) ~= "" then return tostring(value) end
    end
    return tostring(fallback or "partner")
end

local function getSocialStore()
    local data = nil
    if ModData and ModData.getOrCreate then
        local ok, value = pcall(function() return ModData.getOrCreate(SOCIAL_STORE_KEY) end)
        if ok and type(value) == "table" then data = value end
    end
    MP.__socialFallback = MP.__socialFallback or { pairs = {} }
    data = data or MP.__socialFallback
    data.pairs = data.pairs or {}
    return data
end

local function transmitSocialStore()
    if ModData and ModData.transmit then pcall(function() ModData.transmit(SOCIAL_STORE_KEY) end) end
end

local function moodPair(a, b)
    local M = TDDUP and TDDUP.MoodArc or nil
    if M and type(M.GetPairRoot) == "function" then
        local ok, pair = pcall(M.GetPairRoot, a, b)
        if ok then return pair end
    end
    return nil
end

local function stageAndCondition(a, b)
    local M = TDDUP and TDDUP.MoodArc or nil
    local pair = moodPair(a, b)
    local stage = pair and pair.stage or "stranger"
    if M and pair and type(M.DetermineStage) == "function" then
        local ok, value = pcall(M.DetermineStage, a, b, pair)
        if ok and value then stage = value end
    end
    local condition = pair and pair.relationshipCondition or "secure"
    if M and pair and type(M.UpdateRelationshipCondition) == "function" then
        local ok, value = pcall(M.UpdateRelationshipCondition, a, b, pair)
        if ok and value then condition = value end
    end
    return tostring(stage or "stranger"), tostring(condition or "secure"), pair
end

local function pairAxis(pair, axis, fallback)
    local value = pair and pair.axes and pair.axes[axis] or nil
    value = tonumber(tostring(value or ""))
    if value == nil then return fallback or 0 end
    return value
end

local function isEligibleVanillaRing(item)
    if not item then return false end
    if item.isEquipped then
        local ok, equipped = pcall(function() return item:isEquipped() end)
        if ok and equipped == true then return false end
    end
    local md = item.getModData and item:getModData() or nil
    if md and (md.WolfBondRing == true or md.WolfBondEngagementRing == true or md.TillDeathWeddingBand == true) then return false end
    local full = ""
    if item.getFullType then
        local ok, value = pcall(function() return item:getFullType() end)
        if ok and value then full = tostring(value) end
    end
    if full == "" and item.getType then
        local ok, value = pcall(function() return item:getType() end)
        if ok and value then full = "Base." .. tostring(value) end
    end
    if full:find("^Base%.Ring_") then return true end
    return false
end

local function ringScore(item)
    local text = ""
    if item and item.getFullType then pcall(function() text = text .. " " .. tostring(item:getFullType() or "") end) end
    if item and item.getName then pcall(function() text = text .. " " .. tostring(item:getName() or "") end) end
    text = text:lower()
    if text:find("diamond", 1, true) then return 30 end
    if text:find("gold", 1, true) then return 20 end
    if text:find("silver", 1, true) then return 10 end
    return 1
end

local function scanInventory(inv, found, seen)
    found = found or {}
    seen = seen or {}
    if not inv or seen[inv] then return found end
    seen[inv] = true
    local items = nil
    if inv.getItems then pcall(function() items = inv:getItems() end) end
    if not items then return found end
    local size = 0
    pcall(function() size = items:size() end)
    for i = 0, size - 1 do
        local item = nil
        pcall(function() item = items:get(i) end)
        if item then
            if isEligibleVanillaRing(item) then found[#found + 1] = item end
            local sub = nil
            if item.getInventory then pcall(function() sub = item:getInventory() end) end
            if sub then scanInventory(sub, found, seen) end
        end
    end
    return found
end

function MP.FindEligibleRing(character)
    local inv = character and character.getInventory and character:getInventory() or nil
    if not inv then return nil end
    local found = scanInventory(inv)
    table.sort(found, function(a, b) return ringScore(a) > ringScore(b) end)
    return found[1]
end

local function findEngagementRing(character, pairId)
    local inv = character and character.getInventory and character:getInventory() or nil
    if not inv then return nil end
    local found = nil
    local function walk(container, seen)
        if found or not container then return end
        seen = seen or {}
        if seen[container] then return end
        seen[container] = true
        local items = nil
        if container.getItems then pcall(function() items = container:getItems() end) end
        if not items then return end
        local size = 0
        pcall(function() size = items:size() end)
        for i = 0, size - 1 do
            local item = nil
            pcall(function() item = items:get(i) end)
            if item then
                local md = item.getModData and item:getModData() or nil
                if md and md.WolfBondEngagementRing == true and tostring(md.pairId or "") == tostring(pairId or "") then
                    found = item
                    return
                end
                local sub = nil
                if item.getInventory then pcall(function() sub = item:getInventory() end) end
                if sub then walk(sub, seen) end
                if found then return end
            end
        end
    end
    walk(inv, {})
    return found
end

local function moveItem(item, targetCharacter)
    if not item or not targetCharacter or not targetCharacter.getInventory then return false, "missing_inventory" end
    local targetInv = targetCharacter:getInventory()
    if not targetInv or not targetInv.AddItem then return false, "target_inventory_missing" end
    local source = nil
    if item.getContainer then pcall(function() source = item:getContainer() end) end
    local ok, err = pcall(function()
        if source and source.Remove then source:Remove(item) end
        targetInv:AddItem(item)
    end)
    return ok == true, ok and "moved" or tostring(err)
end

local function markEngagementRing(item, pairRecord, giver, recipient)
    if not item or not pairRecord then return false end
    local recipientName = characterName(recipient, pairRecord.spouseBName)
    if item.setName then pcall(function() item:setName("Engagement ring - " .. recipientName) end) end
    if item.setCustomName then pcall(function() item:setCustomName(true) end) end
    if item.setFavorite then pcall(function() item:setFavorite(true) end) end
    local md = item.getModData and item:getModData() or nil
    if md then
        md.WolfBondEngagementRing = true
        md.WolfBondRing = false
        md.TillDeathWeddingBand = false
        md.pairId = pairRecord.pairId
        md.givenByKey = characterKey(giver)
        md.givenByName = characterName(giver, pairRecord.spouseAName)
        md.givenToKey = characterKey(recipient)
        md.givenToName = recipientName
        md.engagedAtHours = nowHours()
        md.relationship = "lover"
        md.createdBy = "gameplay_proposal"
    end
    return true
end

local function queueExchange(player, partner, firstLine, secondLine, source)
    local PD = WolfBond and WolfBond.PairedDialogue or nil
    if not PD or type(PD.say) ~= "function" then return false, "dialogue_unavailable" end
    local owner = MP.proposalLeaseOwner
    if type(PD.acquireDialogueLease) == "function" then
        local ok, why = PD.acquireDialogueLease(owner, 520)
        if ok ~= true then return false, tostring(why or "dialogue_busy") end
    end
    local ok1, r1 = PD.say(player, firstLine, "spouseA", {
        priority = 120, source = source, leaseOwner = owner,
    })
    if ok1 == false then
        if type(PD.releaseDialogueLease) == "function" then pcall(PD.releaseDialogueLease, owner, 0) end
        return false, tostring(r1 or "player_line_failed")
    end
    local ok2, r2 = PD.say(partner, secondLine, "spouseB", {
        priority = 120, source = source, leaseOwner = owner, deferTicks = 105,
        releaseLeaseAfter = true, releaseLeaseGraceTicks = 55,
    })
    if ok2 == false then
        if type(PD.releaseDialogueLease) == "function" then pcall(PD.releaseDialogueLease, owner, 0) end
        return false, tostring(r2 or "partner_line_failed")
    end
    return true, "queued"
end

local function activeFlexiblePair(player, partner)
    local M = TDDUP and TDDUP.MoodArc or nil
    if M and type(M.FindPairForCharactersFlexible) == "function" then
        local ok, pair = pcall(M.FindPairForCharactersFlexible, player, partner)
        if ok and pair then return pair end
    end
    if M and type(M.GetActivePairRecordFlexible) == "function" then
        local ok, pair = pcall(M.GetActivePairRecordFlexible)
        if ok and pair then return pair end
    end
    return nil
end

function MP.GetStatus(player, partner)
    local stage, condition, root = stageAndCondition(player, partner)
    local pair = activeFlexiblePair(player, partner)
    local engaged = pair and pair.engaged == true or (root and root.flags and root.flags.engaged == true) or false
    local pairId = pair and pair.pairId or nil
    local engagementRing = engaged and findEngagementRing(partner, pairId) or nil
    return {
        stage = stage,
        condition = condition,
        pair = pair,
        pairRoot = root,
        engaged = engaged,
        pairId = pairId,
        engagementRing = engagementRing,
        proposalRing = MP.FindEligibleRing(player),
        married = stage == "spouse",
    }
end

function MP.CanPropose(player, partner)
    if not player or not partner then return false, "missing_pair" end
    local status = MP.GetStatus(player, partner)
    if status.stage ~= "lover" then return false, "requires_lover" end
    if status.engaged then return false, "already_engaged" end
    if not status.pair then return false, "missing_social_pair" end
    local lastDeclined = tonumber(tostring(status.pair.proposalDeclinedAtHours or ""))
    if lastDeclined and nowHours() - lastDeclined < MP.proposalRetryHours then
        return false, "proposal_cooldown"
    end
    if not status.proposalRing then return false, "ring_required" end
    return true, "ready", status
end

local function emotionallyReady(status)
    if not status or not status.pairRoot then return false, "missing_relationship_state" end
    if status.condition == "distressed" or status.condition == "estranged" then
        return false, "relationship_condition_" .. tostring(status.condition)
    end
    local trust = pairAxis(status.pairRoot, "trust", 0)
    local affection = pairAxis(status.pairRoot, "affection", 0)
    local romance = pairAxis(status.pairRoot, "romance", 0)
    local resentment = pairAxis(status.pairRoot, "resentment", 0)
    if trust < 65 then return false, "trust_low" end
    if affection < 75 then return false, "affection_low" end
    if romance < 75 then return false, "romance_low" end
    if resentment > 40 then return false, "resentment_high" end
    return true, "ready"
end

function MP.Propose(player, partner)
    local can, reason, status = MP.CanPropose(player, partner)
    if can ~= true then return false, reason end
    local ready, readyReason = emotionallyReady(status)
    if ready ~= true then
        status.pair.proposalDeclinedAtHours = nowHours()
        status.pair.proposalDeclinedReason = readyReason
        transmitSocialStore()
        queueExchange(player, partner,
            "After everything we've been through... I want a future with you. Marry me?",
            "I love you. I'm just not ready for that yet.", "manual.relationship.proposal_declined")
        return false, "proposal_declined:" .. tostring(readyReason)
    end

    local ring = status.proposalRing
    local moved, moveReason = moveItem(ring, partner)
    if moved ~= true then return false, "ring_transfer_failed:" .. tostring(moveReason) end
    markEngagementRing(ring, status.pair, player, partner)

    status.pair.engaged = true
    status.pair.engagedAtHours = nowHours()
    status.pair.proposedByKey = characterKey(player)
    status.pair.proposedToKey = characterKey(partner)
    status.pair.engagementRingOwnerKey = characterKey(partner)
    status.pair.engagementSource = "gameplay_proposal"
    local rootA = moodPair(player, partner)
    local rootB = moodPair(partner, player)
    for _, root in ipairs({rootA, rootB}) do
        if root then
            root.flags = root.flags or {}
            root.flags.engaged = true
            root.flags.engagedAtHours = status.pair.engagedAtHours
        end
    end
    transmitSocialStore()

    if TDDUPRelationshipEvents and type(TDDUPRelationshipEvents.Emit) == "function" then
        pcall(TDDUPRelationshipEvents.Emit, "proposal_accepted", player, partner, { reason = "gameplay_proposal" })
    end
    queueExchange(player, partner,
        "After everything we've been through... I want a future with you. Marry me?",
        "Yes. Of course I will.", "manual.relationship.proposal_accepted")
    print("[TDDUPMarriage] proposal accepted pair=" .. tostring(status.pairId))
    return true, "engaged"
end

function MP.CanMarry(player, partner)
    if not player or not partner then return false, "missing_pair" end
    local status = MP.GetStatus(player, partner)
    if status.stage ~= "lover" then return false, "requires_lover" end
    if status.engaged ~= true then return false, "not_engaged" end
    if not status.pair then return false, "missing_social_pair" end
    local engagementRing = status.engagementRing or findEngagementRing(partner, status.pairId)
    if not engagementRing then return false, "engagement_ring_missing" end
    local playerRing = MP.FindEligibleRing(player)
    if not playerRing then return false, "second_ring_required" end
    return true, "ready", status, playerRing, engagementRing
end

local function markSocialPairPromoted(pairRecord)
    if not pairRecord or not pairRecord.pairId then return end
    local social = getSocialStore()
    local rec = social.pairs[tostring(pairRecord.pairId)]
    if rec then
        rec.promotedToBondIdentity = true
        rec.promotedAtHours = nowHours()
        rec.promotedStage = "spouse"
    end
    if tostring(social.activePairId or "") == tostring(pairRecord.pairId) then
        social.activePairId = nil
    end
    social.pairs[tostring(pairRecord.pairId)] = nil
    transmitSocialStore()
end

function MP.ExchangeVows(player, partner)
    local can, reason, status, playerRing, engagementRing = MP.CanMarry(player, partner)
    if can ~= true then return false, reason end
    if not WolfBond or not WolfBond.BondIdentity or type(WolfBond.BondIdentity.promoteSocialPairToSpouse) ~= "function" then
        return false, "bond_promotion_unavailable"
    end

    local queued, dialogueReason = queueExchange(player, partner,
        "No old world left to do this for us. So I'll say it here: I choose you. Marry me, and keep choosing me.",
        "I choose you too. Whatever comes next, we're married from this moment on.",
        "manual.relationship.exchange_vows")
    if queued ~= true then return false, dialogueReason end

    local pair, promoteReason = WolfBond.BondIdentity.promoteSocialPairToSpouse(
        status.pair, player, partner, "gameplay_marriage", playerRing, engagementRing)
    if not pair then return false, tostring(promoteReason or "promotion_failed") end

    markSocialPairPromoted(pair)
    if TDDUPRelationshipEvents and type(TDDUPRelationshipEvents.Emit) == "function" then
        pcall(TDDUPRelationshipEvents.Emit, "marriage_completed", player, partner, { reason = "exchange_vows" })
    end
    print("[TDDUPMarriage] vows completed pair=" .. tostring(pair.pairId)
        .. " marriageOrigin=" .. tostring(pair.marriageOrigin)
        .. " lockboxEligible=" .. tostring(pair.marriageOrigin == "pre_game_start"))
    return true, "married"
end

function TDDUP_HF55_MarriageStatus()
    local player = getPlayer and getPlayer() or nil
    local partner = nil
    if player and WolfCompanion and WolfCompanion.members then
        for i = 1, #WolfCompanion.members do
            local member = WolfCompanion.members[i]
            if member and member ~= player then partner = member; break end
        end
    end
    if not player or not partner then
        print("[TDDUP HF55] marriage progression status: missing player/partner")
        return false
    end
    local s = MP.GetStatus(player, partner)
    local canPropose, proposeWhy = MP.CanPropose(player, partner)
    local emotionallyReadyNow, readyWhy = emotionallyReady(s)
    local canMarry, marryWhy = MP.CanMarry(player, partner)
    print("[TDDUP HF55] stage=" .. tostring(s.stage)
        .. " condition=" .. tostring(s.condition)
        .. " pair=" .. tostring(s.pairId or "none")
        .. " engaged=" .. tostring(s.engaged)
        .. " proposalRing=" .. tostring(s.proposalRing ~= nil)
        .. " engagementRing=" .. tostring(s.engagementRing ~= nil)
        .. " canPropose=" .. tostring(canPropose) .. ":" .. tostring(proposeWhy)
        .. " emotionallyReady=" .. tostring(emotionallyReadyNow) .. ":" .. tostring(readyWhy)
        .. " canMarry=" .. tostring(canMarry) .. ":" .. tostring(marryWhy)
        .. " marriageOrigin=" .. tostring(s.pair and s.pair.marriageOrigin or "none"))
    return s
end

print("[TDDUPMarriage] loaded " .. tostring(MP.version)
    .. " loverProposal=true engagementFlag=true physicalRings=true pairPromotion=true noOnTick=true")
return MP
