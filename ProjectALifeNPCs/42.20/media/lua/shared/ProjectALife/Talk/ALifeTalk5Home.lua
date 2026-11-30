require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Talk/ALifeFactionTalkData"
require "ProjectALife/Talk/ALifeFactionTalk"
require "ProjectALife/Talk/ALifeFactionTalkLines"
require "ProjectALife/World/ALifeTownRegions"

ProjectALife = ProjectALife or {}

local T5 = { metrics = { told = 0, refused = 0, cant = 0, none = 0, stall = 0, again = 0, longTalk = 0, promoted = 0 } }
ProjectALife.Talk5Home = T5

T5.numbers = {
    minLevel = { civ = 0, work = 0, rescue = 0, law = 2, mil = 3, out = 4, raid = 99 },
    warmLevel = 3,
    longTalkCount = 6,
    longTalkLevel = 1,
    ackMs = 7000,
}

T5.ui = {
    added = { text = "Contact added" },
    updated = { text = "Contact updated" },
    home = { impact = "Saves a contact and marks their home", risk = "Only if they trust you" },
}

T5.poolSwaps = { { pool = "police", from = "ASK_JOB_BEFORE", to = "ASK_HOME" }, { pool = "soldier", from = "ASK_FORT_KNOX", to = "ASK_HOME" } }

function T5.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(name)
end

function T5.patchPools()
    local Data = ProjectALife.FactionTalkData
    if not T5.on("talk5_pool") or Data == nil then return 0 end
    local swapped = 0
    for _, swap in ipairs(T5.poolSwaps) do
        local ids = Data.pools[swap.pool]
        if type(ids) == "table" then
            local has = false
            for _, id in ipairs(ids) do if id == swap.to then has = true end end
            if not has then
                for index, id in ipairs(ids) do
                    if id == swap.from then ids[index] = swap.to; swapped = swapped + 1 end
                end
            end
        end
    end
    local slot = (Data.limits.visible or 4)
    for _, ids in pairs(Data.pools) do
        local at = nil
        for index, id in ipairs(ids) do if id == "ASK_HOME" then at = index end end
        if at ~= nil and at > slot then
            ids[at], ids[slot] = ids[slot], ids[at]
            T5.metrics.promoted = T5.metrics.promoted + 1
        end
    end
    local impacts = Data.impacts
    if type(impacts) == "table" and type(impacts.ASK_HOME) == "table" then
        impacts.ASK_HOME = { impact = T5.ui.home.impact, risk = T5.ui.home.risk }
    end
    return swapped
end

function T5.verdict(info, ctx)
    local group = type(info) == "table" and info.group or "civ"
    if ctx.stance == "hostile" or ctx.stance == "careful" then return "refuse" end
    if group == "raid" then return "refuse" end
    if ctx.trader == true then return "stall" end
    local minimum = T5.numbers.minLevel[group] or 0
    if (tonumber(ctx.level) or 0) < minimum then
        if group == "law" or group == "mil" then return "cant" end
        return "refuse"
    end
    if ctx.hasHome ~= true then return "none" end
    if (tonumber(ctx.level) or 0) >= T5.numbers.warmLevel then return "warm" end
    return "tell"
end

function T5.areaOf(x, y)
    local regions = ProjectALife.TownRegions
    x, y = tonumber(x), tonumber(y)
    if regions == nil or x == nil or y == nil then return nil, nil end
    local town = regions.at({ x = x, y = y })
    if town ~= nil then
        local fx = (x - town.minX) / math.max(1, town.maxX - town.minX)
        local fy = (y - town.minY) / math.max(1, town.maxY - town.minY)
        local north = fy < 0.33 and "north" or (fy > 0.67 and "south" or nil)
        local side = fx < 0.33 and "west" or (fx > 0.67 and "east" or nil)
        local part = "the middle of "
        if north ~= nil and side ~= nil then part = "the " .. north .. side .. " side of "
        elseif north ~= nil then part = "the " .. north .. " end of "
        elseif side ~= nil then part = "the " .. side .. " side of " end
        return town.label, "in " .. part .. town.label
    end
    local distance, near = regions.distanceToTown({ x = x, y = y })
    if near == nil or tonumber(distance) == nil then return nil, nil end
    if distance <= 300 then return near.label, "on the edge of " .. near.label end
    return near.label, "out past " .. near.label
end

function T5.kindWord(kind)
    if kind == "camp" or kind == "house" or kind == "outpost" or kind == "post" or kind == "stall" then return kind end
    return "place"
end

function T5.pick(key, info)
    local Lines = ProjectALife.FactionTalkLines
    local set = Lines ~= nil and Lines.sets[key] or nil
    if type(set) ~= "table" then return nil end
    local profession = type(info) == "table" and info.profession or nil
    local group = type(info) == "table" and info.group or nil
    local list = set[profession]
    if type(list) ~= "table" then list = set[group] end
    if type(list) ~= "table" then list = set.any end
    if type(list) ~= "table" then return nil end
    local records = {}
    for index = 1, #list do records[index] = { t = list[index], w = 1 } end
    return records
end

local sets = {
    ["T5_HOME.tell"] = {
        any = { "Our {kind} is {at}, {where}", "Got a {kind} {at}, {where}, knock before you come in", "I sleep {at}, {where}, don't make me regret saying so",
            "Home's a {kind} {at}, {where}, it isn't much", "We've been holed up {at}, {where}", "{where}, a {kind} {at}, you'll find it if you look" },
        civ = { "Same roof since this started, {at}, {where}", "Our {kind} is {at}, {where}, come by if you need a bed", "{At}, {where}, we keep the lights low" },
        work = { "Set up a {kind} {at}, {where}, bring your own tools", "{where}, {at}, behind the old yard if you're asking", "We bunk {at}, {where}, nothing fancy" },
        rescue = { "Our {kind} is {at}, {where}, there's always a cot for someone hurt", "We're {at}, {where}, ask for the medic first", "Look {at}, {where}, we keep a light in the window" },
        medic = { "I patch people up {at}, {where}, come early if you're bleeding", "My {kind} is {at}, {where}, clean bandages inside" },
        farmer = { "Got a plot and a {kind} {at}, {where}, mind the rows", "I'm out {at}, {where}, follow the smell of the garden" },
        mechanic = { "The shop and my cot are {at}, {where}, bring a wrench", "I live over the garage {at}, {where}, listen for the generator" },
        builder = { "Built the place myself {at}, {where}, check the walls and tell me what you think", "{At}, {where}, the one with the boarded windows" },
        clergy = { "We keep a quiet {kind} {at}, {where}, everyone is welcome", "Come and sit with us {at}, {where}, the door is open" },
        firefighter = { "Station crew sleeps {at}, {where}, look for the red door", "We're {at}, {where}, easy to spot, we kept the truck" },
        law = { "Post is {at}, {where}, check in at the desk", "We run out of a {kind} {at}, {where}, don't come armed and loud" },
        mil = { "Position is {at}, {where}, approach with hands visible", "{At}, {where}, you didn't get this from me" },
    },
    ["T5_HOME.warm"] = {
        any = { "You're one of us now, {at}, {where}, there's a bunk if you need it", "Come by any time, {at}, {where}, I'll tell them you're good",
            "I trust you, so here it is, {at}, {where}, ask for me by name", "My door is open to you, {at}, {where}" },
        law = { "You've earned it, post is {at}, {where}, I'll tell the desk to expect you" },
        mil = { "Cleared to tell you, {at}, {where}, keep it to yourself" },
        out = { "Not many hear this, {at}, {where}, don't bring anyone" },
    },
    ["T5_HOME.stall"] = {
        any = { "I set up most days {at}, {where}, bring something worth swapping", "Find my stall {at}, {where}, I'm there till dark",
            "{At}, {where}, look for the table with the tarp over it", "My stall moves, but lately it's {at}, {where}" },
    },
    ["T5_HOME.again"] = {
        any = { "Told you already, {at}, {where}", "Same place as before, {at}, {where}", "Still {at}, {where}, nothing changed", "You forgot already, {at}, {where}" },
        civ = { "Short memory, huh, {at}, {where}" },
        work = { "Write it down this time, {at}, {where}" },
        rescue = { "It's {at}, {where}, same as I said" },
    },
    ["T5_HOME.refuse"] = {
        any = { "Not telling you where I sleep", "That's my business", "Ask me something else" },
        civ = { "I don't know you well enough for that", "Not a chance, not to a stranger" },
        work = { "Where I bunk stays mine", "Nope, find your own place" },
        rescue = { "I want to trust you, but not with that yet", "People who know where we are get hurt, sorry" },
        law = { "Not for civilians", "Can't help you with that" },
        mil = { "Negative, not for civilians", "Not for you to know" },
        out = { "Why, you want to rob me", "You don't need to know that, pal" },
        raid = { "Get lost", "What's it to you", "Ask again and see what happens" },
    },
    ["T5_HOME.cant"] = {
        law = { "Can't say, you know how it is", "That's not something I give out, sorry", "Come back when I know you better" },
        mil = { "Can't say", "That's classified, move along", "Need to know and you don't" },
        out = { "Can't say, not yet", "Ask me when we're friends" },
        any = { "I can't say", "Not allowed to tell you" },
    },
    ["T5_HOME.none"] = {
        any = { "No place of my own, we move around", "Wherever there's a roof for the night", "Don't have one right now", "Nowhere you could find me" },
        civ = { "Lost my house, sleeping where I can" },
        work = { "Bunk changes every week" },
        rescue = { "We sleep in the van mostly" },
    },
}

function T5.mergeLines()
    local Lines = ProjectALife.FactionTalkLines
    if Lines == nil then return 0 end
    local count = 0
    for key, set in pairs(sets) do
        Lines.sets[key] = set
        count = count + 1
    end
    return count
end

T5.sets = sets
T5.mergeLines()
T5.patchPools()

return T5
