-- Dual Companion Social & Relationship Core (B42.23)
-- Pure data/controller layer. Deliberately does not write Bridge.body or stock AI globals.
DualCompanion = DualCompanion or {}
local D = DualCompanion
local S = D.Social or {}
D.Social = S
S.VERSION = 1
S.MAX_VALUE = 100
S.DAILY_EVENT_CAP = 12
S.DUPLICATE_WINDOW_MS = 60000
S.DIALOGUE_COOLDOWN_MS = 180000
S.MAX_DIALOGUE_QUEUE = 24

local function cleanId(value)
    if value == nil then return nil end
    local s = tostring(value)
    if s == "" or #s > 128 then return nil end
    return s
end

local function clamp(value)
    value = tonumber(value) or 0
    if value < 0 then return 0 end
    if value > S.MAX_VALUE then return S.MAX_VALUE end
    return math.floor(value + 0.5)
end

local function now()
    if type(getTimestampMs) == "function" then
        local ok, value = pcall(getTimestampMs)
        if ok and type(value) == "number" then return value end
    end
    return 0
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
    if type(edge.eventHistory) ~= "table" then edge.eventHistory = {} end
    return edge
end

local function root()
    local bridge = rawget(_G, "Bridge")
    if type(bridge) ~= "table" then return nil, "Stay With Me is not initialized" end
    if type(bridge.store) ~= "table" then bridge.store = {} end
    local saved = bridge.store.dualCompanionSocial
    if type(saved) ~= "table" or saved.version ~= S.VERSION then
        -- Preserve unknown/corrupt data for diagnosis; never reset the companion identity.
        saved = { version = S.VERSION, edges = {}, dialogue = {}, migration = 1 }
        bridge.store.dualCompanionSocial = saved
    end
    if type(saved.edges) ~= "table" then saved.edges = {} end
    if type(saved.dialogue) ~= "table" then saved.dialogue = {} end
    if type(saved.dialogueQueue) ~= "table" then saved.dialogueQueue = {} end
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

local function validPlayerPair(fromId, toId, playerId, companionIds)
    return fromId == playerId and (toId == companionIds[1] or toId == companionIds[2])
end

local function ids()
    local bridge = rawget(_G, "Bridge")
    local store = type(bridge) == "table" and type(bridge.store) == "table" and bridge.store or nil
    local playerId = store and cleanId(store.dualCompanionPlayerSocialId) or "player:0"
    local one = store and cleanId(store.dualCompanionSlot1SocialId) or nil
    local two = store and cleanId(store.dualCompanionSlot2SocialId) or cleanId(store and store.dualCompanionBodyId)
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

function S.getRelationship(fromId, toId)
    fromId, toId = cleanId(fromId), cleanId(toId)
    if not fromId or not toId or fromId == toId then return nil, "invalid relationship identities" end
    local saved, err = root()
    if not saved then return nil, err end
    local edge = getEdge(saved, fromId, toId, true)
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
    local saved, err = root()
    if not saved then return false, err end
    local edge = getEdge(saved, fromId, toId, true)
    local tick = now()
    local day = math.floor(tick / 86400000)
    if edge.dailyDay ~= day then edge.dailyDay, edge.dailyCount = day, 0 end
    if edge.dailyCount >= S.DAILY_EVENT_CAP then return false, "daily relationship event cap reached" end
    if edge.lastEvent == eventName and tick - (tonumber(edge.lastEventAt) or 0) < S.DUPLICATE_WINDOW_MS then
        return false, "duplicate event cooldown"
    end
    local allowed = { trust=true, friendship=true, affection=true, romance=true, respect=true, tension=true, jealousy=true }
    for field, amount in pairs(delta) do
        if not allowed[field] or type(amount) ~= "number" or amount ~= amount then
            return false, "invalid relationship delta"
        end
    end
    -- Companion-to-companion is strictly friendship. No romance/affection/jealousy
    -- can be written to that edge, regardless of caller or dialogue content.
    local playerId, c1, c2 = ids()
    local isCompanionPair = (fromId == c1 and toId == c2) or (fromId == c2 and toId == c1)
    if isCompanionPair and (delta.romance ~= nil or delta.affection ~= nil or delta.jealousy ~= nil) then
        return false, "Companion-to-companion relationship is friendship-only"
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
    local edge = getEdge(saved, playerId, companionId, true)
    if edge.romanceState == "accepted" then return false, "romance already accepted" end
    if edge.friendship < 35 or edge.trust < 25 or edge.affection < 20 then
        return false, "not ready: build friendship, trust, and affection first"
    end
    edge.romanceState, edge.consent = "proposed", "unknown"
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
    local edge = getEdge(saved, playerId, companionId, true)
    if edge.romanceState ~= "proposed" then return false, "no active romance proposal" end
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
    return ab.tension < 60 and ba.tension < 60
end

function S.enqueueDialogue(speakerId, targetId, sceneKey, line)
    speakerId, targetId = cleanId(speakerId), cleanId(targetId)
    if not speakerId or not targetId or speakerId == targetId or type(sceneKey) ~= "string"
            or type(line) ~= "string" or #line == 0 or #line > 500 then
        return false, "invalid dialogue turn"
    end
    local saved, err = root()
    if not saved then return false, err end
    local tick = now()
    local key = pairKey(speakerId, targetId) .. ":" .. sceneKey
    local previous = saved.dialogue[key]
    if type(previous) == "table" and tick - (tonumber(previous.at) or 0) < S.DIALOGUE_COOLDOWN_MS then
        return false, "dialogue cooldown"
    end
    if #saved.dialogueQueue >= S.MAX_DIALOGUE_QUEUE then return false, "dialogue queue full" end
    saved.dialogue[key] = { at = tick }
    saved.dialogueQueue[#saved.dialogueQueue + 1] = {
        speakerId = speakerId, targetId = targetId, sceneKey = sceneKey, line = line, queuedAt = tick
    }
    return true
end

function S.popDialogue()
    local saved, err = root()
    if not saved then return nil, err end
    saved.dialogueQueue = saved.dialogueQueue or {}
    if #saved.dialogueQueue == 0 then return nil end
    return table.remove(saved.dialogueQueue, 1)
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

print("[DualCompanion] Social core loaded (v" .. tostring(S.VERSION) .. ")")
