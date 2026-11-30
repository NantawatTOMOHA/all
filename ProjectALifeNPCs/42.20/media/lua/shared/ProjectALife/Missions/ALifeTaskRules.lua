ProjectALife = ProjectALife or {}

local Rules = {}
ProjectALife.TaskRules = Rules

Rules.defaults = {
    baseShare = 0.20,
    curve = {
        { -1000, 0.00 }, { -350, 0.05 }, { -60, 0.20 }, { 59, 0.20 }, { 350, 0.30 }, { 1000, 0.40 },
    },
    giverHpFactor = 4,
    holdHours = 3,
    offerHours = 6,
    searchTiles = 30,
    giverTiles = 25,
    tickMs = 4000,
    perTick = 6,
    retryMs = 60000,
    retries = 3,
    mannedTiles = 1.6,
    claimCap = 64,
    giverMode = "receivers",
    receiverTiles = 25,
    receiverTries = 3,
}

Rules.modes = { receivers = true, givers = true }

function Rules.mode(settings)
    local mode = type(settings) == "table" and settings.giverMode or nil
    if type(mode) == "string" and Rules.modes[mode] == true then return mode end
    return "receivers"
end

Rules.kinds = {
    man_building = { act = "man_building", weight = 60, upper = false },
    lookout = { act = "man_building", weight = 40, upper = true },
    left_behind = { existing = "left_behind", weight = 0 },
}

Rules.kindOrder = { "man_building", "lookout", "left_behind" }

function Rules.hash(text)
    local seed = 11
    text = tostring(text or "")
    for index = 1, #text do seed = (seed * 31 + string.byte(text, index)) % 2147483629 end
    for _ = 1, 4 do seed = (seed * 1664525 + 1013904223) % 2147483648 end
    return seed
end

function Rules.stableRoll(key)
    return Rules.hash(key) / 2147483648
end

function Rules.chance(score, settings)
    settings = settings or Rules.defaults
    local curve = settings.curve or Rules.defaults.curve
    local value = tonumber(score)
    if value == nil then value = 0 end
    local odds = curve[#curve][2]
    if value <= curve[1][1] then
        odds = curve[1][2]
    elseif value < curve[#curve][1] then
        for index = 2, #curve do
            local low, high = curve[index - 1], curve[index]
            if value <= high[1] then
                local span = high[1] - low[1]
                local along = span > 0 and (value - low[1]) / span or 1
                odds = low[2] + (high[2] - low[2]) * along
                break
            end
        end
    end
    local share = tonumber(settings.baseShare) or Rules.defaults.baseShare
    return math.max(0, math.min(1, odds * share / Rules.defaults.baseShare))
end

function Rules.hasTask(uid, score, settings)
    return Rules.stableRoll("task:" .. tostring(uid)) < Rules.chance(score, settings)
end

function Rules.pickKind(uid)
    local total = 0
    for _, id in ipairs(Rules.kindOrder) do total = total + (Rules.kinds[id].weight or 0) end
    if total <= 0 then return nil end
    local pick = Rules.stableRoll("kind:" .. tostring(uid)) * total
    for _, id in ipairs(Rules.kindOrder) do
        pick = pick - (Rules.kinds[id].weight or 0)
        if pick < 0 then return id, Rules.kinds[id] end
    end
    return Rules.kindOrder[1], Rules.kinds[Rules.kindOrder[1]]
end

function Rules.poolFor(base, factor)
    base, factor = tonumber(base), tonumber(factor)
    if base == nil or base <= 0 or factor == nil or factor < 1 then return nil end
    return base * factor
end

return Rules
