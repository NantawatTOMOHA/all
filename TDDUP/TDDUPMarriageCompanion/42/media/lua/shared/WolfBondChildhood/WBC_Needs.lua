-- WolfBondChildhood Needs
-- v1.0a profile-only salvage build from d18p5h baseline.
-- Logical profile values only. Does not touch vanilla moodles.

require "WolfBondChildhood/WBC_AgeStages"

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.Needs = WolfBondChildhood.Needs or {}
WolfBondChildhood.Needs.VERSION = "v1.0a-profile-only-needs"

local WBC = WolfBondChildhood
local Needs = WBC.Needs

local function clamp(v, lo, hi)
    v = tonumber(v) or 0
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function round(v)
    return math.floor((tonumber(v) or 0) + 0.5)
end

Needs.Defaults = Needs.Defaults or {
    hunger = 0,
    thirst = 0,
    fatigue = 0,
    comfort = 50,
    attachment = 50,
    hygiene = 65,
    sickness = 0,
    boredom = 10,
    fear = 0,
    education = 0,
    safety = 100,
    stress = 0,
    happiness = 50,
}

Needs.RatesByStage = Needs.RatesByStage or {
    baby =        { hunger = 1.8, thirst = 1.6, fatigue = 1.5, hygiene = -1.2, boredom = 0.5, comfort = -0.6 },
    toddler =     { hunger = 1.4, thirst = 1.3, fatigue = 1.2, hygiene = -1.0, boredom = 0.8, comfort = -0.5 },
    young_child = { hunger = 1.1, thirst = 1.1, fatigue = 1.0, hygiene = -0.8, boredom = 0.9, comfort = -0.4 },
    older_child = { hunger = 1.0, thirst = 1.0, fatigue = 0.9, hygiene = -0.7, boredom = 0.8, comfort = -0.3 },
    young_teen =  { hunger = 0.9, thirst = 0.9, fatigue = 0.8, hygiene = -0.6, boredom = 0.7, comfort = -0.25 },
    older_teen =  { hunger = 0.8, thirst = 0.8, fatigue = 0.7, hygiene = -0.5, boredom = 0.6, comfort = -0.2 },
    adult_ready = { hunger = 0.6, thirst = 0.6, fatigue = 0.5, hygiene = -0.4, boredom = 0.4, comfort = -0.1 },
}

function Needs.Ensure(record)
    if not record then return nil end
    if WBC.AgeStages and WBC.AgeStages.ApplyToRecord then WBC.AgeStages.ApplyToRecord(record) end

    record.needs = record.needs or {}
    record.needs.version = "v1.0a"
    for k, v in pairs(Needs.Defaults) do
        if record.needs[k] == nil then record.needs[k] = v end
        record.needs[k] = clamp(record.needs[k], 0, 100)
    end
    return record.needs
end

function Needs.ApplyDelta(record, deltas, reason)
    local needs = Needs.Ensure(record)
    if not needs or type(deltas) ~= "table" then return needs end

    for k, delta in pairs(deltas) do
        if Needs.Defaults[k] ~= nil then
            needs[k] = clamp((tonumber(needs[k]) or 0) + (tonumber(delta) or 0), 0, 100)
        end
    end

    needs.lastReason = tostring(reason or "delta")
    if WBC._GetWorldHours then
        needs.lastUpdatedHour = WBC._GetWorldHours()
    end
    return needs
end

function Needs.Advance(record, hours, context)
    local needs = Needs.Ensure(record)
    if not needs then return nil end

    hours = clamp(hours, 0, 72)
    if hours <= 0 then return needs end

    local stage = (WBC.AgeStages and WBC.AgeStages.Resolve and WBC.AgeStages.Resolve(record)) or { id = "older_child" }
    local rates = Needs.RatesByStage[stage.id] or Needs.RatesByStage.older_child

    needs.hunger = clamp(needs.hunger + hours * rates.hunger, 0, 100)
    needs.thirst = clamp(needs.thirst + hours * rates.thirst, 0, 100)
    needs.fatigue = clamp(needs.fatigue + hours * rates.fatigue, 0, 100)
    needs.hygiene = clamp(needs.hygiene + hours * rates.hygiene, 0, 100)
    needs.boredom = clamp(needs.boredom + hours * rates.boredom, 0, 100)
    needs.comfort = clamp(needs.comfort + hours * rates.comfort, 0, 100)

    if needs.safety < 50 then
        needs.fear = clamp(needs.fear + hours * ((50 - needs.safety) / 50.0), 0, 100)
        needs.stress = clamp(needs.stress + hours * 0.7, 0, 100)
    else
        needs.fear = clamp(needs.fear - hours * 0.5, 0, 100)
        needs.stress = clamp(needs.stress - hours * 0.3, 0, 100)
    end

    local strain = 0
    if needs.hunger > 70 then strain = strain + 0.5 end
    if needs.thirst > 70 then strain = strain + 0.8 end
    if needs.fatigue > 80 then strain = strain + 0.4 end
    if needs.hygiene < 25 then strain = strain + 0.5 end
    if strain > 0 then
        needs.sickness = clamp(needs.sickness + hours * strain, 0, 100)
    else
        needs.sickness = clamp(needs.sickness - hours * 0.25, 0, 100)
    end

    needs.happiness = clamp(50 + (needs.comfort - 50) * 0.4 + (needs.attachment - 50) * 0.3 - needs.fear * 0.2 - needs.boredom * 0.1, 0, 100)
    needs.lastReason = context and context.reason or "profile_tick"
    return needs
end

function Needs.GetHighestNeed(record)
    local needs = Needs.Ensure(record)
    if not needs then return "none", 0 end

    local scores = {
        hunger = needs.hunger,
        thirst = needs.thirst,
        fatigue = needs.fatigue,
        sickness = needs.sickness,
        fear = needs.fear,
        boredom = needs.boredom,
        hygiene = 100 - needs.hygiene,
        comfort = 100 - needs.comfort,
        attachment = 100 - needs.attachment,
    }

    local bestKey = "none"
    local bestScore = -1
    for k, v in pairs(scores) do
        if (tonumber(v) or 0) > bestScore then
            bestKey = k
            bestScore = tonumber(v) or 0
        end
    end
    return bestKey, round(bestScore)
end

function Needs.Summarize(record)
    local needs = Needs.Ensure(record)
    if not needs then return "needs=missing" end
    local need, score = Needs.GetHighestNeed(record)
    return "needs[hunger=" .. tostring(round(needs.hunger))
        .. " thirst=" .. tostring(round(needs.thirst))
        .. " fatigue=" .. tostring(round(needs.fatigue))
        .. " comfort=" .. tostring(round(needs.comfort))
        .. " attach=" .. tostring(round(needs.attachment))
        .. " hygiene=" .. tostring(round(needs.hygiene))
        .. " sickness=" .. tostring(round(needs.sickness))
        .. " fear=" .. tostring(round(needs.fear))
        .. " top=" .. tostring(need) .. ":" .. tostring(score) .. "]"
end

return Needs
