-- A-Life 1.4: one reputation. What players do in this mod also counts in A-Life's own reputation, so its screens (an
-- NPC's opinion in the talk window, the player's personal reputation, its faction standing when that is on) show it.
-- Our standing keeps its own points beside it (Services/Standing); this only records the same act in A-Life.
--
-- A deed comes in as an `act` on a standingDeed event (gifts, treating, a resident trade run, donations) or on an
-- alifeDeed event (acts our standing doesn't score: a finished trade, robbing a captive), plus captiveReleased. D.map
-- says what each act is in A-Life's terms:
--   opinion   NpcOpinion.note(kind, uid, player) for the NPC directly involved; A-Life spreads it to their group (and
--             a share to their faction for its public kinds), and credits PersonalRep itself for its opinion kinds
--             (PersonalRep.opinionKinds: robbery, threat_failed, walk, party_*, betrayal), so those rows have no
--             `personal` of their own.
--   personal  PersonalRep.onDeed(kind, key, factionId, uid, token): its deed kinds, daily caps and token dedupe.
--   standing  Standing.onDeed(kind, key, factionId, uid, token), only while its faction standing is on
--             (Reputation_Mode 2, Standing.enabledHere).
-- Acts A-Life records itself aren't fed: hits and kills (its Health / Lifecycle), ignoring a warning (its escalate),
-- helping in a fight (its Talk.onHelped notes help_fight and the safehouse deed), rumours (hearsay: its spread does
-- that). Numbers and reasons: docs/tuning.md, "A-Life 1.4: one reputation".
--
-- Server and single player only (A-Life's reputation writes are authoritative there; NpcOpinion.enabled is false on an
-- MP client). Recorded a tick later, not inside the caller: NpcOpinion writes the NPC's record, and a caller may still
-- hold that record's revision to write with.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Standing"
local J = ProjectALifeJimmy

local D = {
    map = {
        gift          = { opinion = "gift", everyHours = 1 },
        gift_food     = { opinion = "gift", personal = "gave_food", standing = "gave_food", everyHours = 1 },
        trade         = { opinion = "trade", personal = "fair_trade", standing = "fair_trade", everyHours = 1 },
        treat         = { opinion = "medicine", personal = "treated_wounded", standing = "treated_wounded", everyHours = 1 },
        rob           = { opinion = "robbery", everyHours = 24 },
        release       = { opinion = "promise" },
        mission_trade = { personal = "fair_trade", standing = "fair_trade" },
        donation_food = { personal = "gave_food", standing = "gave_food" },
    },
    queue = {}, last = {}, seq = 0, tokenMax = 160,
    -- Standing.onDeed keeps every token it takes (row.counted, never trimmed, even when the deed gains nothing) and
    -- refuses all deeds for that player and faction once it holds countedCap. So: one Standing deed per kind, faction
    -- and day (`sentDay`), none once the day's gain cap or the top score is reached, and none in the last
    -- `ledgerReserve` places, which stay for A-Life's own deeds.
    sentDay = {}, ledgerReserve = 64,
    metrics = { queued = 0, opinion = 0, personal = 0, standing = 0, refused = 0, missing = 0, failed = 0, held = 0, spared = 0 },
}
J.AlifeDeeds = D

local function livePlayer(key)
    if type(getPlayerFromUsername) == "function" and J.isMultiplayer() then
        local ok, p = pcall(getPlayerFromUsername, key)
        if ok and p ~= nil then return p end
    end
    if type(getSpecificPlayer) == "function" then
        for i = 0, 3 do
            local ok, p = pcall(getSpecificPlayer, i)
            if ok and p ~= nil and J.playerKey(p) == key then return p end
        end
    end
    return nil
end

-- A token for this one deed (uid or faction, the act, the player, the time, a counter): A-Life's PersonalRep and
-- Standing count a token once, and both get the same one.
function D.token(act, key, uid, factionId)
    D.seq = D.seq + 1
    local token = string.format("jimmy:%s:%s:%s:%.0f:%d", tostring(act), tostring(uid or factionId or "-"), tostring(key),
        J.nowMs(), D.seq)
    return string.sub(token, 1, D.tokenMax)
end

-- Queue an act for A-Life. Returns true when queued: on 1.4, on the authority, a mapped act with a player, and not
-- the same act with the same NPC within its everyHours.
function D.note(act, key, uid, factionId)
    if not J.isAuthority() then return false end
    local row = D.map[act]
    if row == nil or type(key) ~= "string" or key == "" then return false end
    -- Your own people (your residents, your faction): nothing to earn there.
    if factionId ~= nil and J.StandingService.isOwn(key, factionId) then return false end
    if row.everyHours ~= nil and uid ~= nil then
        local slot = tostring(uid) .. "|" .. key .. "|" .. act
        local now = J.worldHours()
        if now - (tonumber(D.last[slot]) or -math.huge) < row.everyHours then
            D.metrics.held = D.metrics.held + 1
            return false
        end
        D.last[slot] = now
    end
    D.queue[#D.queue + 1] = { act = act, key = key, uid = uid, factionId = factionId, token = D.token(act, key, uid, factionId) }
    D.metrics.queued = D.metrics.queued + 1
    return true
end

local function standingDay(standing)
    local ok, hours = false, nil
    if type(standing.hours) == "function" then ok, hours = pcall(standing.hours) end
    return math.floor((ok and tonumber(hours) or J.worldHours()) / 24)
end

-- Would this Standing deed still add something, without crowding A-Life's own out of the row's ledger?
function D.standingRoom(standing, kind, key, factionId)
    local day = standingDay(standing)
    local slot = key .. "|" .. tostring(factionId) .. "|" .. kind
    if D.sentDay[slot] == day then return false, slot, day end
    if type(standing.row) ~= "function" then return true, slot, day end
    local ok, row = pcall(standing.row, key, factionId, false)
    if not ok then return false, slot, day end
    if type(row) ~= "table" then return true, slot, day end
    local settings = type(standing.settings) == "table" and standing.settings or {}
    local cap, size = tonumber(settings.gainCapPerDay) or 15, tonumber(settings.countedCap) or 256
    if tonumber(row.day) == day and (tonumber(row.gain) or 0) >= cap then return false, slot, day end
    if (tonumber(row.score) or 0) >= 100 then return false, slot, day end
    if type(row.counted) == "table" and #row.counted >= size - D.ledgerReserve then return false, slot, day end
    return true, slot, day
end

local function call(fn, ...)
    local ok, accepted = pcall(fn, ...)
    if not ok then D.metrics.failed = D.metrics.failed + 1 return false end
    if accepted ~= true then D.metrics.refused = D.metrics.refused + 1 return false end
    return true
end

-- One queued act into each layer its row names. A layer whose function is missing is skipped (counted).
function D.record(item)
    local row = D.map[item.act]
    if row == nil then return end
    local alife = ProjectALife or {}
    if row.opinion ~= nil and item.uid ~= nil then
        local opinion = alife.NpcOpinion
        if type(opinion) ~= "table" or type(opinion.note) ~= "function" then
            D.metrics.missing = D.metrics.missing + 1
        elseif call(opinion.note, row.opinion, item.uid, livePlayer(item.key) or item.key) then
            D.metrics.opinion = D.metrics.opinion + 1
        end
    end
    if row.personal ~= nil then
        local personal = alife.PersonalRep
        if type(personal) ~= "table" or type(personal.onDeed) ~= "function" then
            D.metrics.missing = D.metrics.missing + 1
        elseif call(personal.onDeed, row.personal, item.key, item.factionId, item.uid, item.token) then
            D.metrics.personal = D.metrics.personal + 1
        end
    end
    if row.standing ~= nil and item.factionId ~= nil then
        local standing = alife.Standing
        if type(standing) ~= "table" or type(standing.onDeed) ~= "function" or type(standing.enabledHere) ~= "function" then
            D.metrics.missing = D.metrics.missing + 1
        else
            local okOn, on = pcall(standing.enabledHere)
            if okOn and on == true then
                local room, slot, day = D.standingRoom(standing, row.standing, item.key, item.factionId)
                if not room then
                    D.metrics.spared = D.metrics.spared + 1
                elseif call(standing.onDeed, row.standing, item.key, item.factionId, item.uid, item.token) then
                    D.sentDay[slot] = day
                    D.metrics.standing = D.metrics.standing + 1
                end
            end
        end
    end
end

function D.flush()
    if #D.queue == 0 then return 0 end
    local list = D.queue
    D.queue = {}
    if not J.isAuthority() then return 0 end
    for _, item in ipairs(list) do D.record(item) end
    return #list
end

-- The cooldown memory only needs the last few hours.
function D.prune(hours)
    local now = tonumber(hours) or J.worldHours()
    local drop = {}
    for slot, at in pairs(D.last) do if now - (tonumber(at) or 0) >= 24 then drop[#drop + 1] = slot end end
    for _, slot in ipairs(drop) do D.last[slot] = nil end
    local today = math.floor(now / 24)
    drop = {}
    for slot, day in pairs(D.sentDay) do if (tonumber(day) or 0) < today - 1 then drop[#drop + 1] = slot end end
    for _, slot in ipairs(drop) do D.sentDay[slot] = nil end
end

local function fromEvent(event)
    if type(event) ~= "table" or event.act == nil or event.rumor then return end
    D.note(event.act, event.key, event.uid, event.factionId)
end
J.on("standingDeed", fromEvent)
J.on("alifeDeed", fromEvent)
-- Let go unharmed and with their things: you kept your word. Disarmed or robbed (counted as a robbery already) or
-- hurt: nothing.
J.on("captiveReleased", function(event)
    if type(event) ~= "table" or event.disarmed or event.robbed or event.hurt then return end
    D.note("release", event.key, event.uid, event.factionId)
end)

J.feature{
    id = "alife_deeds",
    diag = function(delta, side)
        if side ~= "world" then return nil end
        local m = D.metrics
        return { alife_deeds_queued = delta("alife_deeds_queued", m.queued), alife_deeds_opinion = delta("alife_deeds_opinion", m.opinion),
            alife_deeds_personal = delta("alife_deeds_personal", m.personal), alife_deeds_standing = delta("alife_deeds_standing", m.standing),
            alife_deeds_refused = delta("alife_deeds_refused", m.refused), alife_deeds_missing = delta("alife_deeds_missing", m.missing),
            alife_deeds_failed = delta("alife_deeds_failed", m.failed), alife_deeds_spared = delta("alife_deeds_spared", m.spared) }
    end,
}

if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function()
        if #D.queue > 0 then pcall(D.flush) end
    end)
end
if Events ~= nil and Events.EveryHours then
    Events.EveryHours.Add(function() pcall(D.prune) end)
end

return D
