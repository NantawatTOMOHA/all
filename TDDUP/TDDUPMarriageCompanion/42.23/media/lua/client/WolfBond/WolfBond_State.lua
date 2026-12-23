-- polished: load banner removed

require "WolfBond/WolfBond_DialogueExtension"
WolfBond = WolfBond or {}
WolfBond.State = WolfBond.State or {}
WolfBond.State.loaded = true
WolfBond.State.version = "v27a-passive-bond-state-tracker"
WolfBond.State.tick = WolfBond.State.tick or 0
WolfBond.State.lastSummary = WolfBond.State.lastSummary or nil

WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.debug = WolfBond.Config.debug == true
WolfBond.Config.consumeWIFSignals = WolfBond.Config.consumeWIFSignals == true
WolfBond.Config.bondStateTrackerEnabled = WolfBond.Config.bondStateTrackerEnabled ~= false
WolfBond.Config.bondStateContext = WolfBond.Config.bondStateContext ~= false
WolfBond.Config.bondStateDebug = WolfBond.Config.bondStateDebug == true
WolfBond.Config.bondStateTickInterval = WolfBond.Config.bondStateTickInterval or 300

local function log(msg)
    if WolfBond.Config.debug == true or WolfBond.Config.bondStateDebug == true then
        print("WolfBond_State: " .. tostring(msg))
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

function WolfBond.safe(label, fn)
    local ok, a, b, c, d = pcall(fn)
    if not ok then
        print("WolfBond ERROR [" .. tostring(label) .. "]: " .. tostring(a))
        return false, nil
    end
    return true, a, b, c, d
end

function WolfBond.getModData(character)
    if not character or not character.getModData then return nil end
    local ok, md = pcall(function() return character:getModData() end)
    if ok then return md end
    return nil
end

function WolfBond.ensureState(character)
    local md = WolfBond.getModData(character)
    if not md then return nil end

    md.WolfBondState = md.WolfBondState or {}
    local state = md.WolfBondState
    state.version = WolfBond.State.version
    state.lastUpdatedHours = state.lastUpdatedHours or 0
    state.wif = state.wif or {}
    state.conditions = state.conditions or {}
    state.effects = state.effects or {}
    state.bondEffects = state.bondEffects or {}
    state.dialogueHints = state.dialogueHints or {}
    state.policy = state.policy or {}

    -- v27a passive married-survival state.  These values are observed only.
    -- No moodles, stats, movement, combat, Relax, or provider values are changed here.
    state.bond = state.bond or {}
    state.bond.version = WolfBond.State.version
    state.bond.warmth = tonumber(state.bond.warmth) or 0
    state.bond.affection = tonumber(state.bond.affection) or 0
    state.bond.comfort = tonumber(state.bond.comfort) or 0
    state.bond.separationStress = tonumber(state.bond.separationStress) or 0
    state.bond.panicBond = tonumber(state.bond.panicBond) or 0
    state.bond.stressBond = tonumber(state.bond.stressBond) or 0
    state.bond.protectionDrive = tonumber(state.bond.protectionDrive) or 0
    state.bond.ringComfort = tonumber(state.bond.ringComfort) or 0
    state.bond.sharedExhaustion = tonumber(state.bond.sharedExhaustion) or 0
    state.bond.lastTogetherHours = tonumber(state.bond.lastTogetherHours) or 0
    state.bond.lastSeparatedHours = tonumber(state.bond.lastSeparatedHours) or 0
    state.bond.lastReunionHours = tonumber(state.bond.lastReunionHours) or 0
    state.bond.reunionPulse = tonumber(state.bond.reunionPulse) or 0

    return state
end

function WolfBond.getDisplayName(character)
    if not character then return "Unknown" end

    if character.getFullName then
        local ok, value = pcall(function() return character:getFullName() end)
        if ok and value and tostring(value) ~= "" then return tostring(value) end
    end

    local desc = character.getDescriptor and character:getDescriptor() or nil
    if desc then
        local first = desc.getForename and desc:getForename() or "Wolf"
        local last = desc.getSurname and desc:getSurname() or "Bond"
        return tostring(first) .. " " .. tostring(last)
    end

    return "Unknown"
end

function WolfBond.getCharacterKey(character)
    local md = WolfBond.getModData(character) or {}

    if md.wolfCompanionId then return tostring(md.wolfCompanionId) end
    if md.WolfCompanionId then return tostring(md.WolfCompanionId) end
    if md.WIFIdentity and md.WIFIdentity.key then return tostring(md.WIFIdentity.key) end

    local username = nil
    if character and character.getUsername then
        local ok, value = pcall(function() return character:getUsername() end)
        if ok and value and tostring(value) ~= "" then username = tostring(value) end
    end

    if username then return "username:" .. username end
    return "name:" .. WolfBond.getDisplayName(character)
end

function WolfBond.getWolfBondMatureSignals(character)
    local md = WolfBond.getModData(character)
    if not md or type(md.WolfBondMatureSignals) ~= "table" then return nil end
    return md.WolfBondMatureSignals
end

function WolfBond.getWIFInputs(character)
    if WolfBond.Config.consumeWIFSignals ~= true then return nil end
    if TDDUPMarriageCompanion and TDDUPMarriageCompanion.Config and TDDUPMarriageCompanion.Config.AllowPrivateRuntime ~= true then return nil end
    local signals = WolfBond.getWolfBondMatureSignals(character)
    if not signals or type(signals.currentWIFBondInputs) ~= "table" then return nil end
    return signals.currentWIFBondInputs
end

function WolfBond.getLocalPlayers()
    local list = {}
    local seen = {}

    for i = 0, 3 do
        local player = getSpecificPlayer and getSpecificPlayer(i) or nil
        if player then
            local key = WolfBond.getCharacterKey(player)
            if not seen[key] then
                seen[key] = true
                table.insert(list, player)
            end
        end
    end

    if WolfCompanion and type(WolfCompanion.members) == "table" then
        for i = 1, #WolfCompanion.members do
            local member = WolfCompanion.members[i]
            if member then
                local key = WolfBond.getCharacterKey(member)
                if not seen[key] then
                    seen[key] = true
                    table.insert(list, member)
                end
            end
        end
    end

    return list
end

function WolfBond.nowHours()
    if getGameTime then
        local gt = getGameTime()
        if gt and gt.getWorldAgeHours then
            local ok, value = pcall(function() return gt:getWorldAgeHours() end)
            if ok and tonumber(value) then return tonumber(value) end
        end
    end
    return 0
end

function WolfBond.clamp01(value)
    value = tonumber(value) or 0
    if value < 0 then return 0 end
    if value > 1 then return 1 end
    return value
end

function WolfBond.round3(value)
    value = tonumber(value) or 0
    return math.floor(value * 1000 + 0.5) / 1000
end

function WolfBond.writeSnapshot(character, key, value)
    local state = WolfBond.ensureState(character)
    if not state then return end
    state[key] = value
    state.lastUpdatedHours = WolfBond.nowHours()
    state.characterKey = WolfBond.getCharacterKey(character)
    state.characterName = WolfBond.getDisplayName(character)
end

local function clamp(value, low, high)
    value = tonumber(value) or 0
    if value < low then return low end
    if value > high then return high end
    return value
end

local function safeNumber(v, fallback)
    v = tonumber(v)
    if v == nil then return fallback end
    return v
end

local function dist2d(a, b)
    if not a or not b or not a.getX or not b.getX then return nil end
    local ax, ay, az = 0, 0, 0
    local bx, by, bz = 0, 0, 0
    pcall(function() ax = a:getX() end)
    pcall(function() ay = a:getY() end)
    pcall(function() az = a:getZ() end)
    pcall(function() bx = b:getX() end)
    pcall(function() by = b:getY() end)
    pcall(function() bz = b:getZ() end)
    if math.abs(safeNumber(az, 0) - safeNumber(bz, 0)) > 0 then return nil end
    local dx = safeNumber(ax, 0) - safeNumber(bx, 0)
    local dy = safeNumber(ay, 0) - safeNumber(by, 0)
    return math.sqrt(dx * dx + dy * dy)
end

local function getSquare(character)
    if not character or not character.getSquare then return nil end
    local ok, sq = pcall(function() return character:getSquare() end)
    if ok then return sq end
    return nil
end

local function getBuilding(character)
    local sq = getSquare(character)
    if not sq or not sq.getBuilding then return nil end
    local ok, building = pcall(function() return sq:getBuilding() end)
    if ok then return building end
    return nil
end

local function sameBuilding(a, b)
    if WIF and WIF.sameBuilding then
        local ok, result = pcall(function() return WIF.sameBuilding(a, b) end)
        if ok then return result and true or false end
    end
    local ba = getBuilding(a)
    local bb = getBuilding(b)
    return ba ~= nil and ba == bb
end

local function sameRoom(a, b)
    local sa = getSquare(a)
    local sb = getSquare(b)
    if not sa or not sb or not sa.getRoom or not sb.getRoom then return false end
    local okA, ra = pcall(function() return sa:getRoom() end)
    local okB, rb = pcall(function() return sb:getRoom() end)
    return okA and okB and ra ~= nil and ra == rb
end

local function isOutside(character)
    local sq = getSquare(character)
    if not sq then return false end
    if sq.isOutside then
        local ok, result = pcall(function() return sq:isOutside() end)
        if ok then return result and true or false end
    end
    if sq.getRoom then
        local ok, room = pcall(function() return sq:getRoom() end)
        if ok then return room == nil end
    end
    return false
end

local function safeBoolCall(obj, name)
    if obj and obj[name] then
        local ok, result = pcall(function() return obj[name](obj) end)
        if ok then return result and true or false end
    end
    return false
end

local function bodyDamage(character)
    if not character or not character.getBodyDamage then return nil end
    local ok, bd = pcall(function() return character:getBodyDamage() end)
    if ok then return bd end
    return nil
end

local function getOverallBodyHealth(character)
    local bd = bodyDamage(character)
    if not bd then return nil end
    if bd.getOverallBodyHealth then
        local ok, value = pcall(function() return bd:getOverallBodyHealth() end)
        if ok and tonumber(value) then return tonumber(value) end
    end
    if bd.getHealth then
        local ok, value = pcall(function() return bd:getHealth() end)
        if ok and tonumber(value) then return tonumber(value) end
    end
    return nil
end

local function bodyPartCount(character)
    local bd = bodyDamage(character)
    if not bd or not bd.getBodyParts then return 0, false, false, false end

    local ok, parts = pcall(function() return bd:getBodyParts() end)
    if not ok or not parts then return 0, false, false, false end

    local size = 0
    pcall(function() size = parts:size() end)

    local wounds = 0
    local bleeding = false
    local deep = false
    local bitten = false

    for i = 0, size - 1 do
        local part = nil
        pcall(function() part = parts:get(i) end)
        if part then
            local hasWound = false

            if safeBoolCall(part, "bleeding") or safeBoolCall(part, "isBleeding") then
                bleeding = true
                hasWound = true
            end
            if safeBoolCall(part, "deepWounded") or safeBoolCall(part, "isDeepWounded") then
                deep = true
                hasWound = true
            end
            if safeBoolCall(part, "bitten") or safeBoolCall(part, "isBitten") then
                bitten = true
                hasWound = true
            end
            if safeBoolCall(part, "scratched") or safeBoolCall(part, "isScratched") then
                hasWound = true
            end
            if safeBoolCall(part, "burnt") or safeBoolCall(part, "isBurnt") then
                hasWound = true
            end
            if safeBoolCall(part, "cut") or safeBoolCall(part, "isCut") then
                hasWound = true
            end

            if hasWound then wounds = wounds + 1 end
        end
    end

    return wounds, bleeding, deep, bitten
end

local function injuryLevel(character)
    local wounds, bleeding, deep, bitten = bodyPartCount(character)
    local health = getOverallBodyHealth(character)
    local level = 0

    if wounds > 0 then level = 1 end
    if bleeding then level = math.max(level, 2) end
    if deep or bitten then level = math.max(level, 3) end
    if health and health < 80 then level = math.max(level, 1) end
    if health and health < 55 then level = math.max(level, 2) end
    if health and health < 30 then level = math.max(level, 3) end

    return level, wounds, bleeding, deep, bitten, health
end


local function fatigueLevel(character)
    local stats = character and character.getStats and character:getStats() or nil
    if not stats then return 0 end

    if CharacterStat and CharacterStat.FATIGUE and stats.get then
        local ok, value = pcall(function() return stats:get(CharacterStat.FATIGUE) end)
        if ok and tonumber(value) then return tonumber(value) end
    end

    if stats.getFatigue then
        local ok, value = pcall(function() return stats:getFatigue() end)
        if ok and tonumber(value) then return tonumber(value) end
    end
    return 0
end

local function nearbyZombieCount(character, radius)
    radius = tonumber(radius) or 12
    local cell = getCell and getCell() or nil
    if not character or not cell or not cell.getZombieList then return 0 end

    local zombies = nil
    local ok = pcall(function() zombies = cell:getZombieList() end)
    if not ok or not zombies then return 0 end

    local size = 0
    pcall(function() size = zombies:size() end)

    local cx, cy, cz = 0, 0, 0
    pcall(function() cx = character:getX() end)
    pcall(function() cy = character:getY() end)
    pcall(function() cz = character:getZ() end)

    local r2 = radius * radius
    local count = 0

    for i = 0, size - 1 do
        local z = nil
        pcall(function() z = zombies:get(i) end)
        if z and WolfBond.DialogueExtension.isThreatActor(z) then
            local zx, zy, zz = 0, 0, 0
            pcall(function() zx = z:getX() end)
            pcall(function() zy = z:getY() end)
            pcall(function() zz = z:getZ() end)
            if math.abs(safeNumber(zz, 0) - safeNumber(cz, 0)) <= 0 then
                local dx = safeNumber(zx, 0) - safeNumber(cx, 0)
                local dy = safeNumber(zy, 0) - safeNumber(cy, 0)
                if dx * dx + dy * dy <= r2 then
                    count = count + 1
                end
            end
        end
    end

    return count
end

local function hasWolfBondRing(character, pairId, ownerKey)
    if WolfBond.BondIdentity and WolfBond.BondIdentity.findWolfBondRing then
        local ok, item = pcall(function() return WolfBond.BondIdentity.findWolfBondRing(character, pairId, ownerKey) end)
        if ok and item then return true end
    end

    local inv = character and character.getInventory and character:getInventory() or nil
    if not inv or not inv.getItems then return false end
    local items = nil
    local ok = pcall(function() items = inv:getItems() end)
    if not ok or not items then return false end
    local size = 0
    pcall(function() size = items:size() end)
    for i = 0, size - 1 do
        local item = nil
        pcall(function() item = items:get(i) end)
        if item and item.getModData then
            local md = item:getModData()
            if md and md.WolfBondRing == true then
                local pairOk = (not pairId) or tostring(md.pairId or "") == tostring(pairId)
                local ownerOk = (not ownerKey) or tostring(md.ownerKey or "") == tostring(ownerKey)
                if pairOk and ownerOk then return true end
            end
        end
    end
    return false
end

local function getActivePairCharacters()
    if not WolfBond.BondIdentity or not WolfBond.BondIdentity.getActivePairRecord then
        return nil, nil, nil
    end

    local pair = nil
    local pairId = nil
    local ok = pcall(function()
        pair, pairId = WolfBond.BondIdentity.getActivePairRecord()
    end)
    if not ok or not pair then return nil, nil, nil end

    local a = nil
    local b = nil
    if WolfBond.BondIdentity.findCharacterByKey then
        pcall(function() a = WolfBond.BondIdentity.findCharacterByKey(pair.spouseAKey) end)
        pcall(function() b = WolfBond.BondIdentity.findCharacterByKey(pair.spouseBKey) end)
    end

    return pair, a, b
end

local function setBondSnapshot(character, partner, snapshot)
    local st = WolfBond.ensureState(character)
    if not st then return end
    local bond = st.bond
    local hours = WolfBond.nowHours()

    bond.version = WolfBond.State.version
    bond.pairId = snapshot.pairId
    bond.characterKey = WolfBond.getCharacterKey(character)
    bond.partnerKey = partner and WolfBond.getCharacterKey(partner) or nil
    bond.partnerName = partner and WolfBond.getDisplayName(partner) or nil
    bond.distance = snapshot.distance
    bond.proximityBand = snapshot.proximityBand
    bond.sameRoom = snapshot.sameRoom
    bond.sameBuilding = snapshot.sameBuilding
    bond.bothOutside = snapshot.bothOutside
    bond.ringsA = snapshot.ringsA
    bond.ringsB = snapshot.ringsB
    bond.ringsBoth = snapshot.ringsBoth
    bond.zombiesNearLead = snapshot.zombiesNearLead
    bond.zombiesNearPartner = snapshot.zombiesNearPartner
    bond.safeTogether = snapshot.safeTogether
    bond.leadInjuryLevel = snapshot.leadInjuryLevel
    bond.partnerInjuryLevel = snapshot.partnerInjuryLevel
    bond.leadBleeding = snapshot.leadBleeding
    bond.partnerBleeding = snapshot.partnerBleeding
    bond.leadFatigue = snapshot.leadFatigue
    bond.partnerFatigue = snapshot.partnerFatigue
    bond.lastUpdatedHours = hours

    st.lastUpdatedHours = hours
    st.characterKey = bond.characterKey
    st.characterName = WolfBond.getDisplayName(character)
end

local function applyPassiveBondMath(character, partner, isA, snapshot)
    local st = WolfBond.ensureState(character)
    if not st then return end
    local bond = st.bond
    local hours = WolfBond.nowHours()

    local dist = tonumber(snapshot.distance) or 999
    local close = dist <= 3.0
    local together = dist <= 8.0
    local separated = dist >= 18.0 or (not snapshot.sameBuilding and dist >= 10.0)
    local safeTogether = snapshot.safeTogether == true
    local ringsBoth = snapshot.ringsBoth == true
    local partnerInjury = tonumber(isA and snapshot.partnerInjuryLevel or snapshot.leadInjuryLevel) or 0
    local selfFatigue = tonumber(isA and snapshot.leadFatigue or snapshot.partnerFatigue) or 0
    local partnerFatigue = tonumber(isA and snapshot.partnerFatigue or snapshot.leadFatigue) or 0

    local comfortGain = 0
    if close then comfortGain = comfortGain + 0.55 end
    if snapshot.sameRoom then comfortGain = comfortGain + 0.35 end
    if snapshot.sameBuilding then comfortGain = comfortGain + 0.20 end
    if safeTogether then comfortGain = comfortGain + 0.25 end
    if ringsBoth then comfortGain = comfortGain + 0.30 end

    local comfortDrain = 0.20
    if separated then comfortDrain = comfortDrain + 0.30 end

    bond.comfort = clamp((tonumber(bond.comfort) or 0) + comfortGain - comfortDrain, 0, 100)

    local warmthTarget = 0
    if close then warmthTarget = warmthTarget + 0.50 end
    if snapshot.sameRoom then warmthTarget = warmthTarget + 0.25 end
    if ringsBoth then warmthTarget = warmthTarget + 0.20 end
    if snapshot.bothOutside then warmthTarget = warmthTarget - 0.10 end
    warmthTarget = clamp(warmthTarget * 100, 0, 100)
    bond.warmth = clamp((tonumber(bond.warmth) or 0) * 0.92 + warmthTarget * 0.08, 0, 100)

    local ringTarget = ringsBoth and 100 or (snapshot.ringsA or snapshot.ringsB) and 45 or 0
    bond.ringComfort = clamp((tonumber(bond.ringComfort) or 0) * 0.90 + ringTarget * 0.10, 0, 100)

    if safeTogether and ringsBoth then
        bond.affection = clamp((tonumber(bond.affection) or 0) + 0.10, 0, 100)
    elseif together then
        bond.affection = clamp((tonumber(bond.affection) or 0) + 0.03, 0, 100)
    end

    if separated then
        bond.separationStress = clamp((tonumber(bond.separationStress) or 0) + (dist >= 35 and 0.85 or 0.45), 0, 100)
        bond.stressBond = clamp((tonumber(bond.stressBond) or 0) + 0.30, 0, 100)
        if dist >= 35 or snapshot.zombiesNearLead > 0 or snapshot.zombiesNearPartner > 0 then
            bond.panicBond = clamp((tonumber(bond.panicBond) or 0) + 0.18, 0, 100)
        end
        bond.lastSeparatedHours = hours
    elseif close or safeTogether then
        local oldSep = tonumber(bond.separationStress) or 0
        bond.separationStress = clamp(oldSep - (ringsBoth and 0.75 or 0.45), 0, 100)
        bond.stressBond = clamp((tonumber(bond.stressBond) or 0) - 0.25, 0, 100)
        bond.panicBond = clamp((tonumber(bond.panicBond) or 0) - 0.15, 0, 100)
        bond.lastTogetherHours = hours

        if oldSep >= 10 and bond.separationStress < oldSep then
            bond.lastReunionHours = hours
            bond.reunionPulse = clamp((tonumber(bond.reunionPulse) or 0) + 10, 0, 100)
        else
            bond.reunionPulse = clamp((tonumber(bond.reunionPulse) or 0) - 0.20, 0, 100)
        end
    else
        bond.separationStress = clamp((tonumber(bond.separationStress) or 0) - 0.08, 0, 100)
        bond.stressBond = clamp((tonumber(bond.stressBond) or 0) - 0.05, 0, 100)
        bond.panicBond = clamp((tonumber(bond.panicBond) or 0) - 0.05, 0, 100)
        bond.reunionPulse = clamp((tonumber(bond.reunionPulse) or 0) - 0.10, 0, 100)
    end

    if partnerInjury > 0 then
        bond.protectionDrive = clamp((tonumber(bond.protectionDrive) or 0) + (partnerInjury * 0.45), 0, 100)
    else
        bond.protectionDrive = clamp((tonumber(bond.protectionDrive) or 0) - 0.12, 0, 100)
    end

    local exhaustionTarget = 0
    if selfFatigue >= 0.45 and partnerFatigue >= 0.45 then exhaustionTarget = 55 end
    if selfFatigue >= 0.70 and partnerFatigue >= 0.70 then exhaustionTarget = 85 end
    if close and exhaustionTarget > 0 then exhaustionTarget = exhaustionTarget + 10 end
    bond.sharedExhaustion = clamp((tonumber(bond.sharedExhaustion) or 0) * 0.90 + exhaustionTarget * 0.10, 0, 100)

    setBondSnapshot(character, partner, snapshot)
end

function WolfBond.State.evaluatePair(source)
    if WolfBond.Config.bondStateTrackerEnabled ~= true then return false, "disabled" end

    local pair, spouseA, spouseB = getActivePairCharacters()
    if not pair then return false, "no_active_pair" end
    if not spouseA or not spouseB then return false, "pair_characters_not_available" end

    local distance = dist2d(spouseA, spouseB)
    if distance == nil then distance = 999 end

    local ringsA = hasWolfBondRing(spouseA, pair.pairId, pair.spouseAKey)
    local ringsB = hasWolfBondRing(spouseB, pair.pairId, pair.spouseBKey)

    local aInjury, aWounds, aBleed = injuryLevel(spouseA)
    local bInjury, bWounds, bBleed = injuryLevel(spouseB)

    local snapshot = {
        pairId = pair.pairId,
        source = source or "tick",
        distance = WolfBond.round3(distance),
        proximityBand = "far",
        sameRoom = sameRoom(spouseA, spouseB),
        sameBuilding = sameBuilding(spouseA, spouseB),
        bothOutside = isOutside(spouseA) and isOutside(spouseB),
        ringsA = ringsA,
        ringsB = ringsB,
        ringsBoth = ringsA and ringsB,
        zombiesNearLead = nearbyZombieCount(spouseA, 12),
        zombiesNearPartner = nearbyZombieCount(spouseB, 12),
        leadInjuryLevel = aInjury,
        partnerInjuryLevel = bInjury,
        leadWounds = aWounds,
        partnerWounds = bWounds,
        leadBleeding = aBleed,
        partnerBleeding = bBleed,
        leadFatigue = WolfBond.round3(fatigueLevel(spouseA)),
        partnerFatigue = WolfBond.round3(fatigueLevel(spouseB))
    }

    if distance <= 2.5 then
        snapshot.proximityBand = "close"
    elseif distance <= 8 then
        snapshot.proximityBand = "near"
    elseif distance <= 18 then
        snapshot.proximityBand = "spaced"
    else
        snapshot.proximityBand = "separated"
    end

    snapshot.safeTogether = (distance <= 8 and snapshot.zombiesNearLead <= 0 and snapshot.zombiesNearPartner <= 0)

    local previousBand = WolfBond.State.lastSummary and WolfBond.State.lastSummary.proximityBand or nil

    applyPassiveBondMath(spouseA, spouseB, true, snapshot)
    applyPassiveBondMath(spouseB, spouseA, false, snapshot)

    if previousBand ~= nil
        and TDDUP and TDDUP.RelationshipEvents and TDDUP.RelationshipEvents.Emit
    then
        if previousBand == "separated"
            and (snapshot.proximityBand == "close" or snapshot.proximityBand == "near")
        then
            pcall(TDDUP.RelationshipEvents.Emit, "reunion", spouseA, spouseB, {
                cooldownKey = "distance_reunion",
                reason = "reunited_after_separation",
                detail = "distance=" .. tostring(snapshot.distance),
            })
        elseif previousBand ~= "separated" and snapshot.proximityBand == "separated" then
            pcall(TDDUP.RelationshipEvents.Emit, "separation_sustained", spouseA, spouseB, {
                cooldownKey = "distance_separation",
                reason = "meaningful_separation",
                detail = "distance=" .. tostring(snapshot.distance),
            })
        end
    end

    WolfBond.State.lastSummary = snapshot

    if source == "context_print" then
        WolfBond.State.printBondState()
    else
        log("proximity=" .. tostring(snapshot.proximityBand)
            .. " distance=" .. tostring(snapshot.distance)
            .. " sameBuilding=" .. tostring(snapshot.sameBuilding)
            .. " rings=" .. tostring(snapshot.ringsBoth)
            .. " safeTogether=" .. tostring(snapshot.safeTogether))
    end

    return true, "updated"
end

local function readBond(character)
    local st = WolfBond.ensureState(character)
    if not st then return nil end
    return st.bond
end

local function lineFor(character, label)
    local bond = readBond(character)
    if not bond then
        print(label .. ": no bond state")
        return
    end

    print(label .. " name=" .. tostring(WolfBond.getDisplayName(character))
        .. " comfort=" .. tostring(WolfBond.round3(bond.comfort))
        .. " warmth=" .. tostring(WolfBond.round3(bond.warmth))
        .. " affection=" .. tostring(WolfBond.round3(bond.affection))
        .. " separationStress=" .. tostring(WolfBond.round3(bond.separationStress))
        .. " stressBond=" .. tostring(WolfBond.round3(bond.stressBond))
        .. " panicBond=" .. tostring(WolfBond.round3(bond.panicBond))
        .. " protectionDrive=" .. tostring(WolfBond.round3(bond.protectionDrive))
        .. " ringComfort=" .. tostring(WolfBond.round3(bond.ringComfort))
        .. " sharedExhaustion=" .. tostring(WolfBond.round3(bond.sharedExhaustion)))
end

function WolfBond.State.printBondState()
    local pair, spouseA, spouseB = getActivePairCharacters()
    print("===== WolfBond Passive Bond State v27a =====")
    if not pair then
        print("No active bonded pair.")
        print("===== End WolfBond Passive Bond State =====")
        return
    end

    WolfBond.State.evaluatePair("context_print_internal")

    local s = WolfBond.State.lastSummary or {}
    print("pairId=" .. tostring(pair.pairId)
        .. " distance=" .. tostring(s.distance)
        .. " band=" .. tostring(s.proximityBand)
        .. " sameRoom=" .. tostring(s.sameRoom)
        .. " sameBuilding=" .. tostring(s.sameBuilding)
        .. " outside=" .. tostring(s.bothOutside)
        .. " ringsBoth=" .. tostring(s.ringsBoth)
        .. " zombiesA=" .. tostring(s.zombiesNearLead)
        .. " zombiesB=" .. tostring(s.zombiesNearPartner)
        .. " safeTogether=" .. tostring(s.safeTogether))

    if spouseA then lineFor(spouseA, "SpouseA") end
    if spouseB then lineFor(spouseB, "SpouseB") end

    print("Note: WolfBond_State still tracks only. WolfBond_Effects v28 may gently adjust stress/panic/mood if enabled; it does not own movement, combat, Relax, provider data, or animations.")
    print("===== End WolfBond Passive Bond State =====")
end

function WolfBond.State.resetBondStateFor(character)
    local st = WolfBond.ensureState(character)
    if not st then return false end
    st.bond = nil
    WolfBond.ensureState(character)
    return true
end

function WolfBond.State.resetActivePairBondState(source)
    local pair, spouseA, spouseB = getActivePairCharacters()
    if spouseA then WolfBond.State.resetBondStateFor(spouseA) end
    if spouseB then WolfBond.State.resetBondStateFor(spouseB) end
    print("WolfBond_State: passive bond state reset source=" .. tostring(source or "unknown"))
    return spouseA ~= nil or spouseB ~= nil
end

function WolfBond.State.onTenMinutes()
    if WolfBond.Config.bondStateTrackerEnabled ~= true then return end
    WolfBond.State.evaluatePair("EveryTenMinutes")
end

function WolfBond.State.onGameStart()
    WolfBond.State.tick = 0
    WolfBond.State.evaluatePair("OnGameStart")
end

function WolfBond.State.onFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if WolfBond.Config.bondStateContext ~= true then return end
    if not context or not context.addOption then return end
    if not WolfBond.BondIdentity or not WolfBond.BondIdentity.getActivePairRecord then return end
    local pair = WolfBond.BondIdentity.getActivePairRecord()
    if not pair then return end

    local player = getSpecificPlayer and getSpecificPlayer(playerIndex) or getPlayer()

    local root = context:addOption("Relationship Status", nil, nil)
    if root and ISContextMenu and ISContextMenu.getNew and context.addSubMenu then
        local sub = ISContextMenu:getNew(context)
        context:addSubMenu(root, sub)
        sub:addOption("Print Passive Bond State", nil, function()
            WolfBond.State.evaluatePair("context_print")
        end)
        sub:addOption("Reset Passive Bond State", nil, function()
            WolfBond.State.resetActivePairBondState("context_reset")
            say(player, "Passive bond state reset.")
        end)
    else
        context:addOption("Print Relationship State", nil, function()
            WolfBond.State.evaluatePair("context_print")
        end)
        context:addOption("Reset Relationship State", nil, function()
            WolfBond.State.resetActivePairBondState("context_reset")
            say(player, "Passive bond state reset.")
        end)
    end
end

if Events and Events.EveryTenMinutes and not WolfBond.State.v27aTenMinuteRegistered then
    Events.EveryTenMinutes.Add(WolfBond.State.onTenMinutes)
    WolfBond.State.v27aTenMinuteRegistered = true
end

if Events and Events.OnGameStart and not WolfBond.State.v27aGameStartRegistered then
    Events.OnGameStart.Add(WolfBond.State.onGameStart)
    WolfBond.State.v27aGameStartRegistered = true
end

if Events and Events.OnFillWorldObjectContextMenu and not WolfBond.State.v27aContextRegistered then
    -- polished: debug/test context menu registration removed
    WolfBond.State.v27aContextRegistered = true
end

log("passive bond state tracker ready")
