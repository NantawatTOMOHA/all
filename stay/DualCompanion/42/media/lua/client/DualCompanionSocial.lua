-- Dual Companion Social & Relationship Core (B42.23)
-- Pure data/controller layer. Deliberately does not write Bridge.body or stock AI globals.
DualCompanion = DualCompanion or {}
local D = DualCompanion
local S = D.Social or {}
D.Social = S
S.VERSION = 2
S.MAX_VALUE = 100
S.DAILY_EVENT_CAP = 12
S.DUPLICATE_WINDOW_MS = 60000
S.DIALOGUE_COOLDOWN_MS = 180000
S.MAX_DIALOGUE_QUEUE = 24
S.CLOSE_FRIENDSHIP_THRESHOLD = 35
S.CLOSE_FRIEND_TRUST_THRESHOLD = 20
S.SHARED_LIFE_MAX_TENSION = 60
if type(S._dialogueQueue) ~= "table" then S._dialogueQueue = {} end

local function finiteNumber(value)
    local number = tonumber(value)
    if number == nil or number ~= number or number == math.huge or number == -math.huge then
        return nil
    end
    return number
end

local function cleanId(value)
    local kind = type(value)
    if kind ~= "string" and kind ~= "number" then return nil end
    if kind == "number" and finiteNumber(value) == nil then return nil end
    local s = tostring(value)
    if s == "" or #s > 128 then return nil end
    return s
end

local function clamp(value)
    value = finiteNumber(value) or 0
    if value < 0 then return 0 end
    if value > S.MAX_VALUE then return S.MAX_VALUE end
    return math.floor(value + 0.5)
end

local function now()
    if type(getTimestampMs) == "function" then
        local ok, value = pcall(getTimestampMs)
        local timestamp = ok and finiteNumber(value) or nil
        if timestamp ~= nil and timestamp >= 0 then return timestamp end
    end
    local bridge = rawget(_G, "Bridge")
    local tick = type(bridge) == "table" and finiteNumber(bridge.tick) or nil
    if tick ~= nil and tick >= 0 then return tick * 16 end
    return nil
end

local function pairKey(fromId, toId)
    return tostring(#fromId) .. ":" .. fromId .. tostring(#toId) .. ":" .. toId
end

local function newEdge()
    return {
        trust = 0, friendship = 0, affection = 0, romance = 0,
        respect = 0, tension = 0, jealousy = 0,
        romanceState = "none", consent = "unknown",
        lastEvent = nil, lastEventAt = 0, dailyDay = -1, dailyCount = 0,
        eventHistory = {}, lastDialogueAt = 0, lastDialogueKey = nil,
    }
end

local function normalizeEdge(edge)
    if type(edge) ~= "table" then edge = newEdge() end
    for _, field in ipairs({"trust","friendship","affection","romance","respect","tension","jealousy"}) do
        edge[field] = clamp(edge[field])
    end
    if edge.romanceState ~= "none" and edge.romanceState ~= "proposed"
            and edge.romanceState ~= "accepted" and edge.romanceState ~= "declined" then
        edge.romanceState = "none"
    end
    if edge.consent ~= "unknown" and edge.consent ~= "yes" and edge.consent ~= "no"
            and edge.consent ~= "later" then edge.consent = "unknown" end
    if edge.romanceState == "accepted" and edge.consent ~= "yes" then
        -- Never restore an accepted romance without an explicit persisted yes.
        edge.romanceState, edge.romance = "proposed", 0
    elseif edge.romanceState ~= "accepted" then
        edge.romance = 0
    end
    edge.dailyDay = finiteNumber(edge.dailyDay) or -1
    edge.dailyCount = math.max(0, math.floor(finiteNumber(edge.dailyCount) or 0))
    edge.lastEventAt = finiteNumber(edge.lastEventAt) or 0
    edge.lastDialogueAt = finiteNumber(edge.lastDialogueAt) or 0
    if type(edge.eventHistory) ~= "table" then edge.eventHistory = {} end
    while #edge.eventHistory > 32 do table.remove(edge.eventHistory, 1) end
    return edge
end

local function root()
    local bridge = rawget(_G, "Bridge")
    if type(bridge) ~= "table" then return nil, "Stay With Me is not initialized" end
    if type(bridge.store) ~= "table" then bridge.store = {} end
    local saved = bridge.store.dualCompanionSocial
    if saved == nil then
        saved = { version = S.VERSION, edges = {}, dialogue = {}, migration = S.VERSION }
        bridge.store.dualCompanionSocial = saved
    elseif type(saved) ~= "table" then
        -- Preserve an invalid legacy payload for diagnosis; never silently discard it.
        if bridge.store.dualCompanionSocial_corruptBackup == nil then
            bridge.store.dualCompanionSocial_corruptBackup = saved
        end
        saved = { version = S.VERSION, edges = {}, dialogue = {}, migration = S.VERSION }
        bridge.store.dualCompanionSocial = saved
    else
        local version = tonumber(saved.version) or 0
        if version > S.VERSION then return nil, "social save version is newer than this addon" end
        -- v1 -> v2 is an additive migration. Preserve all known edge/cooldown data.
        if version < 1 then
            if type(saved.edges) ~= "table" then saved.edges = {} end
            if type(saved.dialogue) ~= "table" then saved.dialogue = {} end
        end
        if type(saved.edges) ~= "table" then
            if saved.edges ~= nil and saved.edgesCorruptBackup == nil then saved.edgesCorruptBackup = saved.edges end
            saved.edges = {}
        end
        if type(saved.dialogue) ~= "table" then
            if saved.dialogue ~= nil and saved.dialogueCorruptBackup == nil then saved.dialogueCorruptBackup = saved.dialogue end
            saved.dialogue = {}
        end
        saved.version = S.VERSION
        saved.migration = S.VERSION
        saved.dialogueQueue = nil -- queued lines are transient; never replay stale dialogue after reload.
    end
    if type(saved.edges) ~= "table" then saved.edges = {} end
    if type(saved.dialogue) ~= "table" then saved.dialogue = {} end
    return saved
end

local function getEdge(saved, fromId, toId, create)
    local key = pairKey(fromId, toId)
    local edge = saved.edges[key]
    if edge == nil and create then
        edge = newEdge()
        saved.edges[key] = edge
    end
    if edge ~= nil then edge = normalizeEdge(edge); saved.edges[key] = edge end
    return edge, key
end

local function ids()
    local bridge = rawget(_G, "Bridge")
    local store = type(bridge) == "table" and type(bridge.store) == "table" and bridge.store or nil
    local playerId
    if store == nil or store.dualCompanionPlayerSocialId == nil then
        playerId = "player:0"
    else
        playerId = cleanId(store.dualCompanionPlayerSocialId)
    end
    local one, two
    if store ~= nil then
        one = store.dualCompanionSlot1SocialId ~= nil
            and cleanId(store.dualCompanionSlot1SocialId) or nil
        if store.dualCompanionSlot1SocialId == nil then one = cleanId(store.bodyId) end
        two = store.dualCompanionSlot2SocialId ~= nil
            and cleanId(store.dualCompanionSlot2SocialId) or nil
        if store.dualCompanionSlot2SocialId == nil then two = cleanId(store.dualCompanionBodyId) end
    end
    -- Corrupt/missing save identities must not merge relationship routes or
    -- silently fall back from an explicitly present but invalid slot ID.
    if not playerId or not one or not two or playerId == one or playerId == two or one == two then
        return nil, nil, nil
    end
    return playerId, one, two
end

function S.configureIdentities(playerId, companion1Id, companion2Id)
    playerId, companion1Id, companion2Id = cleanId(playerId), cleanId(companion1Id), cleanId(companion2Id)
    if not playerId or not companion1Id or not companion2Id or companion1Id == companion2Id
            or playerId == companion1Id or playerId == companion2Id then
        return false, "three distinct stable persistent identities are required"
    end
    local saved, err = root()
    if not saved then return false, err end
    local bridge = rawget(_G, "Bridge")
    bridge.store.dualCompanionPlayerSocialId = playerId
    bridge.store.dualCompanionSlot1SocialId = companion1Id
    bridge.store.dualCompanionSlot2SocialId = companion2Id
    saved.identities = { player = playerId, companion1 = companion1Id, companion2 = companion2Id }
    return true
end


local function knownParticipant(value)
    local playerId, c1, c2 = ids()
    return value == playerId or value == c1 or value == c2
end

local function validDialogueTurn(turn)
    if type(turn) ~= "table" then return false end
    local speakerId, targetId = cleanId(turn.speakerId), cleanId(turn.targetId)
    local queuedAt = finiteNumber(turn.queuedAt)
    return speakerId ~= nil and targetId ~= nil and speakerId ~= targetId
        and speakerId == turn.speakerId and targetId == turn.targetId
        and knownParticipant(speakerId) and knownParticipant(targetId)
        and type(turn.sceneKey) == "string" and #turn.sceneKey > 0 and #turn.sceneKey <= 64
        and type(turn.line) == "string" and #turn.line > 0 and #turn.line <= 500
        and queuedAt ~= nil and queuedAt >= 0
end

local function dialogueQueue()
    local source = type(S._dialogueQueue) == "table" and S._dialogueQueue or {}
    local out = {}
    local limit = math.min(#source, S.MAX_DIALOGUE_QUEUE * 4)
    for index = 1, limit do
        local turn = source[index]
        if validDialogueTurn(turn) then out[#out + 1] = turn end
    end
    while #out > S.MAX_DIALOGUE_QUEUE do table.remove(out, 1) end
    S._dialogueQueue = out
    return out
end

function S.syncIdentities()
    local bridge = rawget(_G, "Bridge")
    local store = type(bridge) == "table" and type(bridge.store) == "table" and bridge.store or nil
    if not store then return false, "Stay With Me persistent store unavailable" end
    local playerId = cleanId(store.dualCompanionPlayerSocialId) or "player:0"
    local companion1Id = cleanId(store.dualCompanionSlot1SocialId) or cleanId(store.bodyId)
    local companion2Id = cleanId(store.dualCompanionSlot2SocialId) or cleanId(store.dualCompanionBodyId)
    if not companion1Id or not companion2Id then
        return false, "both persistent companion identities are not available yet"
    end
    return S.configureIdentities(playerId, companion1Id, companion2Id)
end

function S.getRelationship(fromId, toId)
    fromId, toId = cleanId(fromId), cleanId(toId)
    if not fromId or not toId or fromId == toId then return nil, "invalid relationship identities" end
    local saved, err = root()
    if not saved then return nil, err end
    local edge = getEdge(saved, fromId, toId, false) or newEdge()
    local copy = {}
    for k, v in pairs(edge) do
        if k ~= "eventHistory" then copy[k] = v end
    end
    copy.eventHistoryCount = #edge.eventHistory
    return copy
end

function S.recordEvent(fromId, toId, eventName, delta)
    fromId, toId = cleanId(fromId), cleanId(toId)
    if not fromId or not toId or fromId == toId or type(eventName) ~= "string"
            or #eventName == 0 or #eventName > 48 or type(delta) ~= "table" then
        return false, "invalid social event"
    end
    local allowed = { trust=true, friendship=true, affection=true, respect=true, tension=true, jealousy=true }
    for field, amount in pairs(delta) do
        if not allowed[field] or type(amount) ~= "number" or amount ~= amount
                or amount == math.huge or amount == -math.huge then
            return false, "invalid relationship delta"
        end
    end
    local playerId, c1, c2 = ids()
    local isCompanionPair = (fromId == c1 and toId == c2) or (fromId == c2 and toId == c1)
    -- Player relationships are directed in both directions: Player->NPC records
    -- the player's actions, while NPC->Player records the companion's response.
    -- Romance state remains exclusively on the Player->NPC edge and cannot be
    -- changed through generic events in either direction.
    local isPlayerRoute = (fromId == playerId and (toId == c1 or toId == c2))
        or (toId == playerId and (fromId == c1 or fromId == c2))
    if not isCompanionPair and not isPlayerRoute then return false, "relationship edge is not configured" end
    if isCompanionPair and (delta.affection ~= nil or delta.jealousy ~= nil) then
        return false, "Companion-to-companion relationship is friendship-only"
    end
    local tick = now()
    if tick == nil then return false, "social clock unavailable" end
    local saved, err = root()
    if not saved then return false, err end
    local edge = getEdge(saved, fromId, toId, true)
    local day = math.floor(tick / 86400000)
    if edge.dailyDay ~= day then edge.dailyDay, edge.dailyCount = day, 0 end
    if edge.dailyCount >= S.DAILY_EVENT_CAP then return false, "daily relationship event cap reached" end
    if edge.lastEvent == eventName and tick - (finiteNumber(edge.lastEventAt) or 0) < S.DUPLICATE_WINDOW_MS then
        return false, "duplicate event cooldown"
    end
    for field, amount in pairs(delta) do edge[field] = clamp(edge[field] + amount) end
    edge.lastEvent, edge.lastEventAt = eventName, tick
    edge.dailyCount = edge.dailyCount + 1
    edge.eventHistory[#edge.eventHistory + 1] = { event = eventName, at = tick }
    while #edge.eventHistory > 32 do table.remove(edge.eventHistory, 1) end
    return true
end

function S.proposeRomance(companionId)
    companionId = cleanId(companionId)
    local playerId, c1, c2 = ids()
    if not companionId or (companionId ~= c1 and companionId ~= c2) then
        return false, "romance can only be proposed to a configured companion"
    end
    local saved, err = root()
    if not saved then return false, err end
    local edge, key = getEdge(saved, playerId, companionId, false)
    if edge == nil then edge = newEdge() end
    if edge.romanceState == "accepted" then return false, "romance already accepted" end
    if edge.romanceState == "proposed" then return false, "a romance proposal is already pending" end
    if edge.romanceState == "declined" then return false, "respect the previous refusal" end
    if edge.friendship < 35 or edge.trust < 25 or edge.affection < 20 then
        return false, "not ready: build friendship, trust, and affection first"
    end
    edge.romanceState, edge.consent = "proposed", "unknown"
    saved.edges[key] = edge
    return true, "proposal recorded; companion response required"
end

function S.respondRomance(companionId, answer)
    companionId = cleanId(companionId)
    if answer ~= "yes" and answer ~= "no" and answer ~= "later" then
        return false, "answer must be yes, no, or later"
    end
    local playerId, c1, c2 = ids()
    if not companionId or (companionId ~= c1 and companionId ~= c2) then
        return false, "unknown companion identity"
    end
    local saved, err = root()
    if not saved then return false, err end
    local edge = getEdge(saved, playerId, companionId, false)
    if edge == nil or edge.romanceState ~= "proposed" then
        return false, "no active romance proposal"
    end
    edge.consent = answer
    if answer == "yes" then
        edge.romanceState, edge.romance = "accepted", math.max(edge.romance, 1)
    elseif answer == "no" then
        edge.romanceState = "declined"
    end
    return true, answer == "yes" and "romance accepted" or (answer == "later" and "companion needs time" or "romance declined")
end

function S.isSharedLifeUnlocked()
    local playerId, c1, c2 = ids()
    if not c1 or not c2 then return false end
    local saved = root()
    if not saved then return false end
    local a = getEdge(saved, playerId, c1, false)
    local b = getEdge(saved, playerId, c2, false)
    if not a or not b or a.romanceState ~= "accepted" or b.romanceState ~= "accepted" then return false end
    local ab = getEdge(saved, c1, c2, false)
    local ba = getEdge(saved, c2, c1, false)
    if not ab or not ba then return false end
    return ab.friendship >= S.CLOSE_FRIENDSHIP_THRESHOLD
        and ba.friendship >= S.CLOSE_FRIENDSHIP_THRESHOLD
        and ab.trust >= S.CLOSE_FRIEND_TRUST_THRESHOLD
        and ba.trust >= S.CLOSE_FRIEND_TRUST_THRESHOLD
        and ab.tension < S.SHARED_LIFE_MAX_TENSION
        and ba.tension < S.SHARED_LIFE_MAX_TENSION
end

function S.enqueueDialogue(speakerId, targetId, sceneKey, line)
    speakerId, targetId = cleanId(speakerId), cleanId(targetId)
    if not speakerId or not targetId or speakerId == targetId or type(sceneKey) ~= "string"
            or #sceneKey == 0 or #sceneKey > 64 or type(line) ~= "string" or #line == 0 or #line > 500 then
        return false, "invalid dialogue turn"
    end
    if not knownParticipant(speakerId) or not knownParticipant(targetId) then
        return false, "dialogue participants must be configured identities"
    end
    local saved, err = root()
    if not saved then return false, err end
    local tick = now()
    if tick == nil then return false, "social clock unavailable" end
    local key = pairKey(speakerId, targetId) .. ":" .. sceneKey
    local previous = saved.dialogue[key]
    if previous ~= nil then
        local previousAt = type(previous) == "table" and finiteNumber(previous.at) or nil
        if previousAt == nil then return false, "dialogue cooldown state is invalid" end
        if tick - previousAt < S.DIALOGUE_COOLDOWN_MS then return false, "dialogue cooldown" end
    end
    local queue = dialogueQueue()
    if #queue >= S.MAX_DIALOGUE_QUEUE then return false, "dialogue queue full" end
    saved.dialogue[key] = { at = tick }
    queue[#queue + 1] = {
        speakerId = speakerId, targetId = targetId, sceneKey = sceneKey, line = line, queuedAt = tick
    }
    return true
end

function S.popDialogue()
    local saved, err = root()
    if not saved then return nil, err end
    local queue = dialogueQueue()
    if #queue == 0 then return nil end
    return table.remove(queue, 1)
end

function S.getCourtshipGuide()
    return {
        { step="Build trust", detail="Keep promises, rescue the companion, share supplies fairly, and avoid abandoning them in danger." },
        { step="Build friendship", detail="Talk regularly, cooperate on different jobs, help with injuries, and spend safe downtime together." },
        { step="Show personal interest", detail="Use a romantic compliment or choose the 'Tell them how you feel' interaction; ordinary friendliness never starts romance." },
        { step="Ask, then respect the answer", detail="A proposal can be accepted, declined, or postponed. No answer is not consent; wait and continue as friends." },
        { step="Repeat for the other companion", detail="Companion 1 and Companion 2 have separate trust, friendship, affection, proposal, and consent records." },
        { step="Unlock Shared Life", detail="Both companions must independently accept romance. Shared scenes also require low unresolved tension between the companions." },
    }
end


-- Identity synchronization waits for Stay With Me's save store and both exact body IDs.
-- It never spawns bodies and never rewrites the upstream primary identity.
if Events ~= nil then
    if Events.OnGameStart ~= nil then
        Events.OnGameStart.Add(function()
            S._dialogueQueue = {}
            S._lastIdentitySyncAt = nil
            pcall(S.syncIdentities)
        end)
    end
    if Events.OnTick ~= nil then
        Events.OnTick.Add(function()
            local tick = now()
            if tick - (tonumber(S._lastIdentitySyncAt) or -1e12) < 2000 then return end
            S._lastIdentitySyncAt = tick
            pcall(S.syncIdentities)
        end)
    end
end

print("[DualCompanion] Social core loaded (v" .. tostring(S.VERSION) .. ")")
