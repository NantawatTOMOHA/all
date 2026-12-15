-- TDDUP Mood Arc Integration
-- v0.3-hf23-integrated-family-arc
--
-- Purpose:
--   Restore a clean, modern ledger for the old pre-strip relationship / desire /
--   affection / comfort systems without reloading stale dialogue UI, animations,
--   radio creator flows, or private content.
--
-- Safe by design:
--   no pathing, no timed actions, no animations, no direct actor:Say(), no UI ownership.

TDDUP = TDDUP or {}
TDDUP.MoodArc = TDDUP.MoodArc or {}
local M = TDDUP.MoodArc

M.VERSION = "0.5-hf52-recovered-relationship-gameplay"
M.loaded = true
M.historyLimit = tonumber(M.historyLimit) or 36
M.lastUpdateHours = tonumber(M.lastUpdateHours) or 0
M.lastStatus = M.lastStatus or {}

M.DEFAULT_AXES = M.DEFAULT_AXES or {
    trust = 50,
    affection = 50,
    friendship = 20,
    romance = 0,
    attraction = 50,
    desire = 0,
    comfort = 50,
    longing = 0,
    security = 50,
    resentment = 0,
    fear = 0,
    grief = 0,
    gratitude = 0,
    protectiveness = 50,
    jealousy = 0,
    intimacyComfort = 50,
    familyStress = 0,
    caregiverBond = 0,
    recoveryComfort = 0,
    survivalReliance = 20
}

M.STAGES = M.STAGES or {
    stranger = true,
    survivor = true,
    acquaintance = true,
    friend = true,
    close_friend = true,
    romantic_interest = true,
    lover = true,
    spouse = true,
    estranged = true
}

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback, b, c end
        return a, b, c
    end
    if M.Debug == true then
        print("[TDDUPMoodArc] " .. tostring(label or "safe") .. " failed: " .. tostring(a))
    end
    return fallback
end

local function clamp(v, low, high)
    v = tonumber(v) or 0
    low = tonumber(low) or 0
    high = tonumber(high) or 100
    if v < low then return low end
    if v > high then return high end
    return v
end

local rawTonumber = tonumber
local function numberValue(v, fallback)
    if v == nil then return fallback end
    if type(v) == "number" then return v end
    local n = rawTonumber(tostring(v))
    if n ~= nil then return n end
    return fallback
end

local function nowHours()
    if getGameTime then
        return safe("worldAgeHours", function() return getGameTime():getWorldAgeHours() end, 0) or 0
    end
    return 0
end

function M.IsFeatureEnabled(id, fallback)
    fallback = fallback ~= false

    if TDDUPFamilyControls and TDDUPFamilyControls.IsEnabled then
        local ok, value = pcall(function() return TDDUPFamilyControls.IsEnabled(id) end)
        if ok and value ~= nil then return value == true end
    end

    if SandboxVars and SandboxVars.TDDUPFamilyControls and SandboxVars.TDDUPFamilyControls[id] ~= nil then
        return SandboxVars.TDDUPFamilyControls[id] == true
    end

    if SandboxVars and SandboxVars.TDDUP and SandboxVars.TDDUP["Family_" .. tostring(id)] ~= nil then
        return SandboxVars.TDDUP["Family_" .. tostring(id)] == true
    end

    return fallback
end

function M.Enabled()
    return M.IsFeatureEnabled("FamilyMoodEffectsEnabled", true)
end

function M.DesireAttractionEnabled()
    return M.IsFeatureEnabled("DesireAttractionSignalsEnabled", true)
end

local function primitive(value)
    local t = type(value)
    return t == "nil" or t == "number" or t == "string" or t == "boolean"
end

local function characterId(character)
    if not character then return "unknown" end

    local username = safe("getUsername", function()
        if character.getUsername then return character:getUsername() end
        return nil
    end, nil)
    if username and tostring(username) ~= "" then return "username:" .. tostring(username) end

    local onlineId = safe("getOnlineID", function()
        if character.getOnlineID then return character:getOnlineID() end
        return nil
    end, nil)
    if onlineId ~= nil then return "online:" .. tostring(onlineId) end

    local mdId = safe("mdId", function()
        local md = character.getModData and character:getModData() or nil
        if md then
            return md.TDDUPCharacterId or md.WolfCompanionId or md.companionId or md.id
        end
        return nil
    end, nil)
    if mdId and tostring(mdId) ~= "" then return "md:" .. tostring(mdId) end

    local name = M.Name(character)
    local x = safe("x", function() return character.getX and character:getX() or 0 end, 0)
    local y = safe("y", function() return character.getY and character:getY() or 0 end, 0)
    return "local:" .. tostring(name) .. ":" .. tostring(math.floor(tonumber(x) or 0)) .. ":" .. tostring(math.floor(tonumber(y) or 0))
end

M.CharacterId = characterId

function M.Name(character)
    if not character then return "Unknown" end
    if WolfBond and WolfBond.getDisplayName then
        local ok, result = pcall(function() return WolfBond.getDisplayName(character) end)
        if ok and result and tostring(result) ~= "" then return tostring(result) end
    end
    local desc = safe("descriptor", function()
        if character.getDescriptor then return character:getDescriptor() end
        return nil
    end, nil)
    if desc then
        local first = safe("forename", function() return desc.getForename and desc:getForename() or "" end, "") or ""
        local last = safe("surname", function() return desc.getSurname and desc:getSurname() or "" end, "") or ""
        local full = tostring(first) .. " " .. tostring(last)
        full = full:gsub("^%s+", ""):gsub("%s+$", "")
        if full ~= "" then return full end
    end
    return tostring(character)
end

function M.GetRoot(character)
    if not character or not character.getModData then return nil end
    local md = safe("getModData", function() return character:getModData() end, nil)
    if type(md) ~= "table" then return nil end
    md.TDDUPMoodArc = md.TDDUPMoodArc or {}
    local root = md.TDDUPMoodArc
    root.version = M.VERSION
    root.characterId = root.characterId or characterId(character)
    root.characterName = M.Name(character)
    root.axes = root.axes or {}
    for key, value in pairs(M.DEFAULT_AXES) do
        if root.axes[key] == nil then root.axes[key] = value end
    end
    root.flags = root.flags or {}
    root.relationships = root.relationships or {}
    root.history = root.history or {}
    root.lastUpdatedHours = nowHours()
    return root
end

function M.GetPairRoot(character, partner)
    local root = M.GetRoot(character)
    if not root then return nil end
    local pid = characterId(partner)
    root.relationships[pid] = root.relationships[pid] or {
        partnerId = pid,
        partnerName = M.Name(partner),
        axes = {},
        flags = {},
        stage = "survivor",
        history = {}
    }
    local pair = root.relationships[pid]
    pair.partnerName = M.Name(partner)
    pair.flags = pair.flags or {}
    pair.axes = pair.axes or {}

    -- HF50 existing-save migration: older relationship-start presets persisted
    -- stageOverride=true forever. Unlock those preset-created pairs once so
    -- gameplay progression can resume. Numeric axes are deliberately preserved.
    if pair.stageOverride == true
        and pair.flags.relationshipStartStage ~= nil
        and pair.flags.hf50PresetUnlockMigrated ~= true
    then
        pair.stageOverride = false
        pair.flags.hf50PresetUnlockMigrated = true
        pair.flags.hf50PresetUnlockHours = nowHours()
    end

    pair.lastUpdatedHours = nowHours()
    for key, value in pairs(M.DEFAULT_AXES) do
        if pair.axes[key] == nil then pair.axes[key] = value end
    end
    return pair
end

local function pushHistory(root, entry)
    if not root or type(root) ~= "table" then return end
    root.history = root.history or {}
    root.history[#root.history + 1] = entry
    local limit = tonumber(M.historyLimit) or 36
    while #root.history > limit do table.remove(root.history, 1) end
end

function M.AddSignal(character, axis, amount, reason, source)
    if not M.Enabled() then return false, "family_mood_effects_disabled" end
    if (axis == "desire" or axis == "attraction" or axis == "intimacyComfort") and not M.DesireAttractionEnabled() then
        return false, "desire_attraction_disabled"
    end
    axis = tostring(axis or "")
    if axis == "" then return false, "missing_axis" end
    local root = M.GetRoot(character)
    if not root then return false, "missing_root" end

    root.axes = root.axes or {}
    local before = tonumber(root.axes[axis])
    if before == nil then before = tonumber(M.DEFAULT_AXES[axis]) or 0 end
    local after = clamp(before + (tonumber(amount) or 0), 0, 100)
    root.axes[axis] = after
    root.lastUpdatedHours = nowHours()
    pushHistory(root, {
        hour = root.lastUpdatedHours,
        axis = axis,
        before = before,
        after = after,
        amount = tonumber(amount) or 0,
        reason = tostring(reason or "unspecified"),
        source = tostring(source or "TDDUPMoodArc")
    })
    return true, after
end

function M.AddPairSignal(character, partner, axis, amount, reason, source)
    if not M.Enabled() then return false, "family_mood_effects_disabled" end
    if (axis == "desire" or axis == "attraction" or axis == "intimacyComfort") and not M.DesireAttractionEnabled() then
        return false, "desire_attraction_disabled"
    end
    local pair = M.GetPairRoot(character, partner)
    if not pair then return false, "missing_pair" end

    axis = tostring(axis or "")
    if axis == "" then return false, "missing_axis" end
    pair.axes = pair.axes or {}
    local before = tonumber(pair.axes[axis])
    if before == nil then before = tonumber(M.DEFAULT_AXES[axis]) or 0 end
    local after = clamp(before + (tonumber(amount) or 0), 0, 100)
    pair.axes[axis] = after
    pair.lastUpdatedHours = nowHours()
    pair.history = pair.history or {}
    pair.history[#pair.history + 1] = {
        hour = pair.lastUpdatedHours,
        axis = axis,
        before = before,
        after = after,
        amount = tonumber(amount) or 0,
        reason = tostring(reason or "unspecified"),
        source = tostring(source or "TDDUPMoodArc")
    }
    while #pair.history > (tonumber(M.historyLimit) or 36) do table.remove(pair.history, 1) end
    pair.stage = M.DetermineStage(character, partner, pair)
    return true, after
end

function M.MarkSeen(character, partner, reason)
    local pair = M.GetPairRoot(character, partner)
    if not pair then return false end
    pair.flags = pair.flags or {}
    local firstSeen = pair.flags.seen ~= true
    pair.flags.seen = true
    pair.flags.lastSeenReason = tostring(reason or "seen")
    pair.lastSeenHours = nowHours()
    if pair.stage == nil or pair.stage == "survivor" then pair.stage = "acquaintance" end

    -- HF50: seeing the same partner is not a friendship farm. The +2 signal is
    -- strictly a first-recognition event; recurring proximity is handled by
    -- comfort/longing/security systems instead.
    if firstSeen then
        pair.flags.firstSeenHours = pair.lastSeenHours
        M.AddPairSignal(character, partner, "friendship", 2, reason or "first_seen", "TDDUPMoodArc")
        return true, "first_seen"
    end
    pair.stage = M.DetermineStage(character, partner, pair)
    return true, "already_seen"
end

function M.SetStage(character, partner, stage, reason, lockStage)
    stage = tostring(stage or "")
    if not M.STAGES[stage] then return false, "invalid_stage" end
    local pair = M.GetPairRoot(character, partner)
    if not pair then return false, "missing_pair" end
    local before = pair.stage
    pair.stage = stage
    -- HF52 compatibility: historical callers pass either a boolean or
    -- { lock = true/false }. Manual/debug SetStage still locks by default;
    -- relationship-start presets explicitly pass false and remain organic.
    if type(lockStage) == "table" then lockStage = lockStage.lock end
    if lockStage == nil then lockStage = true end
    pair.stageOverride = lockStage == true
    pair.stageReason = tostring(reason or "manual")
    pair.lastUpdatedHours = nowHours()
    pushHistory(pair, { hour = pair.lastUpdatedHours, event = "stage", before = before, after = stage, reason = pair.stageReason, locked = pair.stageOverride == true })
    return true, stage
end

local function hasActivePair()
    if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord then
        local ok, pair = pcall(function() return WolfBond.BondIdentity.getActivePairRecord() end)
        if ok and pair then return true, pair end
    end
    return false, nil
end

local CORE_STAGE_RANK = {
    survivor = 1, stranger = 1, acquaintance = 2, friend = 3,
    close_friend = 4, romantic_interest = 5, lover = 6, spouse = 7,
    estranged = 0
}

local function rankOf(stage)
    if M.StageRank then
        local ok, rank = pcall(M.StageRank, stage)
        if ok and rank ~= nil then return numberValue(rank, 0) or 0 end
    end
    return CORE_STAGE_RANK[tostring(stage or "")] or 0
end

function M.DetermineRelationshipCondition(character, partner, pair)
    pair = pair or M.GetPairRoot(character, partner)
    if not pair then return "unknown" end
    local axes = pair.axes or {}
    local trust = numberValue(axes.trust, 50) or 50
    local affection = numberValue(axes.affection, 50) or 50
    local security = numberValue(axes.security, 50) or 50
    local comfort = numberValue(axes.comfort, 50) or 50
    local resentment = numberValue(axes.resentment, 0) or 0

    local condition
    if resentment >= 80 and trust <= 25 then
        condition = "estranged"
    elseif resentment >= 65 or trust < 30 or security < 25 then
        condition = "distressed"
    elseif resentment >= 45 or trust < 45 or security < 40 then
        condition = "strained"
    elseif trust >= 70 and affection >= 65 and security >= 60 and comfort >= 55 and resentment < 25 then
        condition = "secure"
    else
        condition = "connected"
    end
    pair.relationshipCondition = condition
    pair.relationshipConditionUpdatedHours = nowHours()
    return condition
end

-- HF52 compatibility for HF51 wheel/event callers.
M.UpdateRelationshipCondition = M.DetermineRelationshipCondition

local function rawStageFromAxes(pair)
    local axes = pair.axes or {}
    local affection = numberValue(axes.affection, 50) or 50
    local friendship = numberValue(axes.friendship, 20) or 20
    local romance = numberValue(axes.romance, 0) or 0
    local desire = numberValue(axes.desire, 0) or 0
    local trust = numberValue(axes.trust, 50) or 50
    local resentment = numberValue(axes.resentment, 0) or 0

    if resentment >= 80 and trust <= 25 then return "estranged" end
    if romance >= 75 and affection >= 70 and trust >= 55 then return "lover" end
    if romance >= 45 or (desire >= 60 and affection >= 60 and trust >= 55) then return "romantic_interest" end
    if friendship >= 70 and affection >= 65 and trust >= 55 then return "close_friend" end
    if friendship >= 35 and trust >= 30 then return "friend" end
    if pair.flags and pair.flags.seen == true then return "acquaintance" end
    return "survivor"
end

function M.DetermineStage(character, partner, pair)
    pair = pair or M.GetPairRoot(character, partner)
    if not pair then return "survivor" end
    pair.flags = pair.flags or {}
    M.DetermineRelationshipCondition(character, partner, pair)

    if pair.stageOverride == true and M.STAGES[pair.stage] then return pair.stage end

    -- Legal/family spouse status is stable. Relationship quality is represented
    -- separately by pair.relationshipCondition instead of demoting a spouse to friend.
    local active, activePair = hasActivePair()
    if active then
        local cid = characterId(character)
        local pid = characterId(partner)
        local text = tostring(activePair.spouseAKey or "") .. "|" .. tostring(activePair.spouseBKey or "") .. "|" .. tostring(activePair.pairId or "")
        if text:find(cid, 1, true) or text:find(pid, 1, true) or pair.flags.spouse == true then
            pair.flags.spouse = true
            pair.flags.stageDropCandidate = nil
            pair.flags.stageDropCandidateSinceHours = nil
            return "spouse"
        end
    end

    local raw = rawStageFromAxes(pair)
    local current = tostring(pair.stage or "survivor")
    if not M.STAGES[current] then current = "survivor" end

    -- Severe estrangement is allowed immediately for non-spouse relationships.
    if raw == "estranged" then
        pair.flags.stageDropCandidate = nil
        pair.flags.stageDropCandidateSinceHours = nil
        return raw
    end

    local currentRank = rankOf(current)
    local rawRank = rankOf(raw)
    if rawRank >= currentRank then
        pair.flags.stageDropCandidate = nil
        pair.flags.stageDropCandidateSinceHours = nil
        return raw
    end

    -- Demotion requires the lower tier to remain valid for one in-game day.
    -- This hysteresis prevents 64/65 threshold oscillation from changing labels.
    local now = nowHours()
    if pair.flags.stageDropCandidate ~= raw then
        pair.flags.stageDropCandidate = raw
        pair.flags.stageDropCandidateSinceHours = now
        return current
    end
    local since = numberValue(pair.flags.stageDropCandidateSinceHours, now) or now
    if now - since >= 24 then
        pair.flags.stageDropCandidate = nil
        pair.flags.stageDropCandidateSinceHours = nil
        return raw
    end
    return current
end

function M.ReevaluatePair(character, partner, reason)
    local pair = M.GetPairRoot(character, partner)
    if not pair then return false, "missing_pair" end
    local before = tostring(pair.stage or "survivor")
    local after = M.DetermineStage(character, partner, pair)
    pair.stage = after
    pair.stageReason = tostring(reason or "reevaluate")
    pair.lastUpdatedHours = nowHours()
    if before ~= after then
        pushHistory(pair, { hour = pair.lastUpdatedHours, event = "stage_auto", before = before, after = after, reason = pair.stageReason })
    end
    return true, after
end

function M.ImportWolfBondBond(character)
    local root = M.GetRoot(character)
    if not root then return false, "missing_root" end
    local md = character.getModData and character:getModData() or nil
    if not md or type(md.WolfBondState) ~= "table" or type(md.WolfBondState.bond) ~= "table" then
        return false, "no_wolfbond_state"
    end

    local bond = md.WolfBondState.bond
    local map = {
        affection = "affection",
        comfort = "comfort",
        longing = "separationStress",
        security = "ringComfort",
        protectiveness = "protectionDrive",
        survivalReliance = "warmth"
    }

    for axis, legacy in pairs(map) do
        local value = tonumber(bond[legacy])
        if value ~= nil then
            root.axes[axis] = clamp(value, 0, 100)
        end
    end
    root.flags.importedWolfBondState = true
    root.lastImportedWolfBondHours = nowHours()
    return true, "imported"
end

function M.ImportRelationshipPair(character, partner)
    local pair = M.GetPairRoot(character, partner)
    if not pair then return false, "missing_pair" end

    if WolfBondRelationship and WolfBondRelationship.State and WolfBondRelationship.State.GetPair then
        local ok, rel = pcall(function() return WolfBondRelationship.State.GetPair(character, partner) end)
        if ok and type(rel) == "table" then
            if rel.affinity ~= nil then pair.axes.affection = clamp(rel.affinity, 0, 100) end
            if rel.longing ~= nil then pair.axes.longing = clamp(rel.longing, 0, 100) end
            if rel.lastIntimacyHour and tonumber(rel.lastIntimacyHour) and tonumber(rel.lastIntimacyHour) > 0 then
                pair.flags.hasIntimacyHistory = true
                pair.axes.romance = math.max(tonumber(pair.axes.romance) or 0, 65)
            end
            pair.stage = M.DetermineStage(character, partner, pair)
            return true, "imported_relationship"
        end
    end
    return false, "relationship_state_missing"
end

function M.GetActiveSpouse()
    local player = (getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer()) or nil
    if not player then return nil end

    local md = player.getModData and player:getModData() or nil
    if md and md.WolfBond and md.WolfBond.ActiveSpouseObject then
        return md.WolfBond.ActiveSpouseObject
    end

    if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord and WolfBond.BondIdentity.findCharacterByKey then
        local ok, pair = pcall(function() return WolfBond.BondIdentity.getActivePairRecord() end)
        if ok and pair then
            local key = pair.spouseBKey or pair.spouseAKey
            local ok2, actor = pcall(function() return WolfBond.BondIdentity.findCharacterByKey(key) end)
            if ok2 and actor then return actor end
        end
    end

    if TDDUPCompanionCore and TDDUPCompanionCore.GetPrimaryCompanion then
        local ok, actor = pcall(function() return TDDUPCompanionCore.GetPrimaryCompanion() end)
        if ok and actor then return actor end
    end

    return nil
end

local function distance2(a, b)
    if not a or not b then return nil end
    local ax = safe("ax", function() return a.getX and a:getX() or nil end, nil)
    local ay = safe("ay", function() return a.getY and a:getY() or nil end, nil)
    local bx = safe("bx", function() return b.getX and b:getX() or nil end, nil)
    local by = safe("by", function() return b.getY and b:getY() or nil end, nil)
    if ax == nil or ay == nil or bx == nil or by == nil then return nil end
    local dx, dy = (numberValue(ax, 0) or 0) - (numberValue(bx, 0) or 0), (numberValue(ay, 0) or 0) - (numberValue(by, 0) or 0)
    return dx * dx + dy * dy
end

function M.UpdateActivePair(reason)
    if not M.Enabled() then return false, "family_mood_effects_disabled" end
    local player = (getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer()) or nil
    local spouse = M.GetActiveSpouse()
    if not player or not spouse then return false, "missing_active_pair" end

    M.MarkSeen(player, spouse, reason or "active_pair_update")
    M.MarkSeen(spouse, player, reason or "active_pair_update")
    M.ImportWolfBondBond(player)
    M.ImportWolfBondBond(spouse)
    M.ImportRelationshipPair(player, spouse)
    M.ImportRelationshipPair(spouse, player)

    local d2 = distance2(player, spouse)
    if d2 ~= nil then
        if d2 <= 16 then
            M.AddPairSignal(player, spouse, "comfort", 0.25, "near_partner", reason)
            M.AddPairSignal(spouse, player, "comfort", 0.25, "near_partner", reason)
            M.AddPairSignal(player, spouse, "longing", -0.35, "near_partner", reason)
            M.AddPairSignal(spouse, player, "longing", -0.35, "near_partner", reason)
        elseif d2 >= 144 then
            M.AddPairSignal(player, spouse, "longing", 0.25, "separated", reason)
            M.AddPairSignal(spouse, player, "longing", 0.25, "separated", reason)
            M.AddPairSignal(player, spouse, "security", -0.10, "separated", reason)
            M.AddPairSignal(spouse, player, "security", -0.10, "separated", reason)
        end
    end

    M.lastUpdateHours = nowHours()
    return true, "updated"
end

function M.StatusTable()
    local player = (getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer()) or nil
    local spouse = M.GetActiveSpouse()
    local pair = nil
    if player and spouse then pair = M.GetPairRoot(player, spouse) end

    local st = {
        version = M.VERSION,
        enabled = M.Enabled(),
        desireAttractionEnabled = M.DesireAttractionEnabled(),
        player = player and M.Name(player) or "nil",
        spouse = spouse and M.Name(spouse) or "nil",
        stage = pair and M.DetermineStage(player, spouse, pair) or "none",
        condition = pair and M.DetermineRelationshipCondition(player, spouse, pair) or "none",
        axes = pair and pair.axes or nil,
        familyControls = TDDUPFamilyControls ~= nil,
        wolfBondRelationship = WolfBondRelationship ~= nil,
        hygieneCore = WolfBondHygieneCore ~= nil,
        wellnessCore = WolfBondWellnessCore ~= nil
    }
    M.lastStatus = st
    return st
end

function M.PrintStatus()
    local st = M.StatusTable()
    print("[TDDUPMoodArc] version=" .. tostring(st.version)
        .. " enabled=" .. tostring(st.enabled)
        .. " desireAttraction=" .. tostring(st.desireAttractionEnabled)
        .. " player=" .. tostring(st.player)
        .. " spouse=" .. tostring(st.spouse)
        .. " stage=" .. tostring(st.stage)
        .. " condition=" .. tostring(st.condition)
        .. " familyControls=" .. tostring(st.familyControls)
        .. " relationshipShim=" .. tostring(st.wolfBondRelationship)
        .. " hygieneCore=" .. tostring(st.hygieneCore)
        .. " wellnessCore=" .. tostring(st.wellnessCore))
    if st.axes then
        print("[TDDUPMoodArc] axes trust=" .. tostring(st.axes.trust)
            .. " affection=" .. tostring(st.axes.affection)
            .. " friendship=" .. tostring(st.axes.friendship)
            .. " romance=" .. tostring(st.axes.romance)
            .. " attraction=" .. tostring(st.axes.attraction)
            .. " desire=" .. tostring(st.axes.desire)
            .. " comfort=" .. tostring(st.axes.comfort)
            .. " longing=" .. tostring(st.axes.longing)
            .. " security=" .. tostring(st.axes.security)
            .. " resentment=" .. tostring(st.axes.resentment)
            .. " familyStress=" .. tostring(st.axes.familyStress)
            .. " caregiverBond=" .. tostring(st.axes.caregiverBond))
    end
    return st
end

function M.DebugAdd(axis, amount, reason)
    local player = (getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer()) or nil
    local spouse = M.GetActiveSpouse()
    if not player or not spouse then
        print("[TDDUPMoodArc] DebugAdd failed: missing active pair")
        return false
    end
    local ok, result = M.AddPairSignal(player, spouse, axis, tonumber(amount) or 1, reason or "debug", "debug")
    print("[TDDUPMoodArc] DebugAdd axis=" .. tostring(axis) .. " amount=" .. tostring(amount) .. " ok=" .. tostring(ok) .. " result=" .. tostring(result))
    return ok, result
end

function TDDUP_MoodArc_Status()
    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.UpdateActivePair then
        TDDUP.MoodArc.UpdateActivePair("console_status")
    end
    return TDDUP.MoodArc.PrintStatus()
end

function TDDUP_MoodArc_AuditPair()
    return TDDUP_MoodArc_Status()
end

function TDDUP_MoodArc_DebugAdd(axis, amount, reason)
    return TDDUP.MoodArc.DebugAdd(axis, amount, reason)
end

print("[TDDUPMoodArc] core loaded " .. tostring(M.VERSION) .. " safeLedger=true noDialogueSurfaceOwnership=true")
return M
