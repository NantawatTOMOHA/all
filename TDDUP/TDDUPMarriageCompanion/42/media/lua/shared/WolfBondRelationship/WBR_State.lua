pcall(require, "WolfBondRelationship/WBR_Config")
pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_Core")

local WBR = WolfBondRelationship
WBR.State = WBR.State or {}
local State = WBR.State

local function safe(fn, fallback)
    local ok, result = pcall(fn)
    if ok and result ~= nil then return result end
    return fallback
end

function State.CharacterId(character)
    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.CharacterId then
        return TDDUP.MoodArc.CharacterId(character)
    end
    if not character then return "unknown" end
    return tostring(character)
end

local function root(character)
    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.GetRoot then
        return TDDUP.MoodArc.GetRoot(character)
    end
    if not character or not character.getModData then return nil end
    local md = safe(function() return character:getModData() end, nil)
    if type(md) ~= "table" then return nil end
    md.WolfBondRelationship = md.WolfBondRelationship or { pairs = {} }
    return md.WolfBondRelationship
end

function State.GetRoot(character)
    local r = root(character)
    if r then
        r.version = WBR.Config.Version
        r.pairs = r.pairs or {}
    end
    return r
end

function State.GetPair(character, partner)
    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.GetPairRoot then
        local pair = TDDUP.MoodArc.GetPairRoot(character, partner)
        if pair then
            pair.affinity = tonumber(pair.axes and pair.axes.affection) or tonumber(pair.affinity) or WBR.Config.StartingAffinity
            pair.longing = tonumber(pair.axes and pair.axes.longing) or tonumber(pair.longing) or 0
            pair.seen = pair.flags and pair.flags.seen == true or pair.seen == true
            pair.lastPositiveHour = pair.lastPositiveHour or 0
            pair.lastNegativeHour = pair.lastNegativeHour or 0
            pair.lastIntimacyHour = pair.lastIntimacyHour or 0
            return pair
        end
    end

    local r = State.GetRoot(character)
    if not r then return nil end
    local id = State.CharacterId(partner)
    r.pairs[id] = r.pairs[id] or {
        affinity = WBR.Config.StartingAffinity,
        longing = 0,
        seen = false,
        lastPositiveHour = 0,
        lastNegativeHour = 0,
        lastIntimacyHour = 0,
        history = {}
    }
    return r.pairs[id]
end

local function hours()
    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.StatusTable then
        return safe(function() return getGameTime():getWorldAgeHours() end, 0) or 0
    end
    return 0
end

function State.AdjustAffinity(character, partner, amount, reason)
    local pair = State.GetPair(character, partner)
    if not pair then return nil end
    local delta = tonumber(amount) or 0

    -- HF50: MoodArc is authoritative. The old shim wrote affection once directly
    -- and then AddPairSignal applied the same delta a second time.
    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.AddPairSignal then
        local ok = pcall(function()
            TDDUP.MoodArc.AddPairSignal(character, partner, "affection", delta,
                reason or "affinity", "WolfBondRelationshipShim")
        end)
        if ok then
            local refreshed = State.GetPair(character, partner)
            if refreshed and refreshed.axes then
                refreshed.affinity = tonumber(refreshed.axes.affection)
                    or tonumber(refreshed.affinity) or WBR.Config.StartingAffinity
                return refreshed.affinity
            end
        end
    end

    local before = tonumber(pair.affinity) or WBR.Config.StartingAffinity
    pair.affinity = WBR.Clamp(before + delta, WBR.Config.MinAffinity, WBR.Config.MaxAffinity)
    if pair.axes then pair.axes.affection = pair.affinity end
    return pair.affinity
end

function State.SetAffinity(character, partner, value, reason)
    local pair = State.GetPair(character, partner)
    if not pair then return nil end
    pair.affinity = WBR.Clamp(value or WBR.Config.StartingAffinity, WBR.Config.MinAffinity, WBR.Config.MaxAffinity)
    if pair.axes then pair.axes.affection = pair.affinity end
    pair.lastAffinityReason = reason
    return pair.affinity
end

function State.MarkSeen(character, partner)
    local pair = State.GetPair(character, partner)
    if pair then
        -- Let MoodArc observe the pre-seen state first so its one-time
        -- friendship recognition can fire exactly once.
        if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.MarkSeen then
            pcall(function() TDDUP.MoodArc.MarkSeen(character, partner, "relationship_seen") end)
        end
        pair.seen = true
        pair.flags = pair.flags or {}
        pair.flags.seen = true
    end
    return pair
end

function State.MarkPositiveInteraction(character, partner, amount, reason)
    local pair = State.GetPair(character, partner)
    if pair then
        pair.lastPositiveHour = hours()
        State.AdjustAffinity(character, partner, amount or 2, reason or "positive")
    end
    return pair
end

function State.MarkNegativeInteraction(character, partner, amount, reason)
    local pair = State.GetPair(character, partner)
    if pair then
        pair.lastNegativeHour = hours()
        State.AdjustAffinity(character, partner, -(math.abs(tonumber(amount) or 2)), reason or "negative")
        if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.AddPairSignal then
            pcall(function() TDDUP.MoodArc.AddPairSignal(character, partner, "resentment", math.abs(tonumber(amount) or 2), reason or "negative", "WolfBondRelationshipShim") end)
        end
    end
    return pair
end

function State.MarkConsentRefused(character, partner, respected)
    local pair = State.GetPair(character, partner)
    if pair then
        pair.lastRefusalHour = hours()
        if respected == true then
            State.MarkPositiveInteraction(character, partner, 1, "consent_respected")
        else
            State.MarkNegativeInteraction(character, partner, 6, "consent_not_respected")
        end
    end
    return pair
end

function State.MarkIntimacyCompleted(character, partner, rough)
    local pair = State.GetPair(character, partner)
    if pair then
        pair.lastIntimacyHour = hours()
        pair.flags = pair.flags or {}
        pair.flags.hasIntimacyHistory = true
        State.MarkPositiveInteraction(character, partner, rough and 1 or 3, "intimacy_completed")
        if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.AddPairSignal then
            pcall(function() TDDUP.MoodArc.AddPairSignal(character, partner, "romance", rough and 1 or 3, "intimacy_completed", "WolfBondRelationshipShim") end)
            pcall(function() TDDUP.MoodArc.AddPairSignal(character, partner, "intimacyComfort", rough and -2 or 2, "intimacy_completed", "WolfBondRelationshipShim") end)
        end
    end
    return pair
end

function State.MarkIntimacyInterrupted(character, partner)
    local pair = State.GetPair(character, partner)
    if pair then
        pair.lastInterruptedHour = hours()
        State.MarkNegativeInteraction(character, partner, 2, "intimacy_interrupted")
    end
    return pair
end

function State.UpdateLonging(character, partner, isNear)
    local pair = State.GetPair(character, partner)
    if not pair then return nil end
    local delta = isNear and -(WBR.Config.LongingDecayPerHourTogether or 0.2) or (WBR.Config.LongingGainPerHourSeparated or 0.02)
    pair.longing = WBR.Clamp((tonumber(pair.longing) or 0) + delta, 0, 100)
    if pair.axes then pair.axes.longing = pair.longing end
    return pair.longing
end

function State.RecordOutcome(character, partner, outcome)
    local pair = State.GetPair(character, partner)
    if pair then
        pair.lastOutcome = outcome
        pair.history = pair.history or {}
        pair.history[#pair.history + 1] = outcome
    end
    return pair
end

function State.StoreScore(character, score)
    local r = State.GetRoot(character)
    if r then r.lastScore = score end
    return score
end

function State.GetScore(character)
    local r = State.GetRoot(character)
    return r and r.lastScore or nil
end

return State
