require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Companions/ALifeCompanions"
require "ProjectALife/Talk/ALifeTalkRowHook"
require "ProjectALife/Talk/ALifeFactionTalkLines"

ProjectALife = ProjectALife or {}

local CT = { handlers = {}, metrics = { rows = 0, comeAsked = 0, orderAsked = 0, refused = 0 } }
ProjectALife.CompanionTalk = CT

local Hook = ProjectALife.TalkRowHook
local Lines = ProjectALife.FactionTalkLines

CT.experiment = "companionfix_talk"
CT.doorReach = 3

CT.rows = {
    { id = "CMP_COME", tab = "Personal", priority = 1, order = nil, text = "Come with me",
        impact = "They join you and follow your lead", risk = "You can part ways any time" },
    { id = "CMP_FOLLOW", tab = "Orders", priority = 1, order = "follow", text = "Follow me",
        impact = "They fall in behind you" },
    { id = "CMP_HOLD", tab = "Orders", priority = 2, order = "hold", text = "Hold here",
        impact = "They stay put and watch" },
    { id = "CMP_STACK", tab = "Orders", priority = 3, order = "stack_door", text = "Stack up on this door",
        impact = "They line up beside the nearest door and wait", risk = "Needs a door close by" },
}

CT.lines = {
    ["CMP_COME.ok"] = { any = { "Yeah, I'm in, lead the way", "Alright, I'll stick with you", "Okay, I'm with you, don't lose me",
        "Hell yes, I was hoping you'd ask", "Okay.. okay, let me grab my stuff" } },
    ["CMP_COME.rep"] = { any = { "I don't know you well enough yet", "Give it time, I don't follow strangers",
        "Maybe later, I gotta see how you handle yourself first" } },
    ["CMP_COME.no"] = { any = { "Not right now, sorry", "I can't go anywhere just yet", "Can't, I got people counting on me here" } },
    ["CMP_FOLLOW.ok"] = { any = { "Right behind you", "On you", "Moving, go", "Yep, lead on", "Stay close, I'm right here" } },
    ["CMP_HOLD.ok"] = { any = { "Holding here", "I'll keep watch right here", "Okay, I'm not moving", "Got it, I'll sit tight",
        "Here? Fine, I'll hold it" } },
    ["CMP_STACK.ok"] = { any = { "On the door, say when", "Stacking up, give me the word", "Ready on the door.. say go" } },
    ["CMP_STACK.no"] = { any = { "I don't see a door to stack on", "Nothing to stack on here", "What door? There's nothing here" } },
    ["CMP_ORDER.no"] = { any = { "Can't do that right now", "Not now", "Not happening right now, sorry", "Give me a sec, I can't" } },
}

function CT.mine(ctx)
    local C = ProjectALife.Companions
    local record = ctx.record
    local memory = type(record) == "table" and record.memory or nil
    local entry = type(memory) == "table" and memory.companion or nil
    if type(entry) ~= "table" or entry.owner == nil then return false end
    return entry.owner == C.playerKey(ctx.player)
end

function CT.doorBeside(player)
    local cqb = ProjectALife.CompanionCqb
    if cqb == nil or type(cqb.doorNear) ~= "function" or player == nil then return nil end
    local ok, door = pcall(function()
        return cqb.doorNear({ x = player:getX(), y = player:getY(), z = player:getZ() }, nil, CT.doorReach)
    end)
    if ok then return door end
    return nil
end

function CT.eligible(ctx)
    local C = ProjectALife.Companions
    local record = ctx.record
    if C == nil or not C.enabled() or type(record) ~= "table" or not C.isCandidate(record) then return false, "candidate" end
    local memory = type(record.memory) == "table" and record.memory or nil
    local held = memory ~= nil and memory.companion or nil
    if type(held) == "table" and held.owner ~= nil and held.owner ~= "" then return false, "owned" end
    local hire = ProjectALife.HireGate
    if hire ~= nil and not hire.check(ctx.player, record.profileId) then return false, "rep" end
    local key = C.playerKey(ctx.player)
    if key == nil or #C.roster(key) >= C.rules().maxPerPlayer then return false, "full" end
    return true
end

function CT.gateFor(row)
    return function(ctx)
        if row.id == "CMP_COME" then return CT.eligible(ctx) end
        if not CT.mine(ctx) then return false, "not_mine" end
        if row.id == "CMP_STACK" and CT.doorBeside(ctx.player) == nil then return false, "no_door" end
        return true
    end
end

function CT.handle(def, record, shell, player, ctx, now)
    local handler = CT.handlers[def.id]
    if type(handler) ~= "function" then return nil end
    return handler(def, record, shell, player, ctx, now)
end

function CT.slots(rows, slots)
    local experiments = ProjectALife.Experiments
    if experiments == nil or experiments.enabled(CT.experiment) ~= true then return slots end
    local crew = 0
    for _, row in ipairs(rows) do
        local def = Hook.rows[row.id]
        if def ~= nil and def.crew == true then crew = crew + 1 end
    end
    if crew > slots then return crew end
    return slots
end

function CT.merge()
    for key, set in pairs(CT.lines) do Lines.sets[key] = set end
end

function CT.register()
    CT.merge()
    for _, row in ipairs(CT.rows) do
        local def = { id = row.id, text = row.text, impact = row.impact, risk = row.risk, tab = row.tab, priority = row.priority,
            experiment = CT.experiment, group = row.id, cooldownHours = 0,
            crew = row.tab == "Orders" or nil, order = row.order, gate = CT.gateFor(row),
            handler = function(...) return CT.handle(...) end }
        if Hook.register(def) then CT.metrics.rows = CT.metrics.rows + 1 end
    end
end

CT.register()

return CT
