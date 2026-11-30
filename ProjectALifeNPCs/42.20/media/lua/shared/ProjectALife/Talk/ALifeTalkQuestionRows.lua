require "ProjectALife/Talk/ALifeTalkIntents"

ProjectALife = ProjectALife or {}
local Intents = ProjectALife.TalkIntents
local Rows = {
    row = "npcask_more",
    base = { "NPC_ASKS_COPING", "NPC_ASKS_DESTINATION", "NPC_ASKS_ROAD" },
    events = { "NPC_ASKS_COPING", "NPC_ASKS_DESTINATION", "NPC_ASKS_ROAD", "NPC_ASKS_SLEEP", "NPC_ASKS_ORIGIN",
        "NPC_ASKS_EATING", "NPC_ASKS_SURVIVORS", "NPC_ASKS_BEFORE", "NPC_ASKS_COMPANY", "NPC_ASKS_TIME",
        "NPC_ASKS_HURT", "NPC_ASKS_FAMILY", "NPC_ASKS_PROTECTION" },
    answers = {
        { id = "NPC_ANSWER_COPING_GOOD", text = "I'm holding up, thanks for asking", ask = "NPC_ASKS_COPING", kind = true,
            variants = { "I'm holding up, thanks for asking", "Getting by.. most days", "Okay, all things considered" } },
        { id = "NPC_ANSWER_COPING_BAD", text = "Not great, to be honest", ask = "NPC_ASKS_COPING", kind = true,
            variants = { "Not great, to be honest", "Honestly? Pretty rough", "Not good.. not good at all" } },
        { id = "NPC_ANSWER_COPING_PRIVATE", text = "I'd rather not get into it", ask = "NPC_ASKS_COPING",
            variants = { "I'd rather not get into it", "Let's not go there", "Ask me another time" } },
        { id = "NPC_ANSWER_DESTINATION_HOME", text = "Back to where I'm staying", ask = "NPC_ASKS_DESTINATION",
            variants = { "Back to where I'm staying", "Heading back to my place", "Back where I sleep" } },
        { id = "NPC_ANSWER_DESTINATION_SUPPLIES", text = "Looking for supplies", ask = "NPC_ASKS_DESTINATION",
            variants = { "Looking for supplies", "Wherever there's food left", "Out scrounging, same as always" } },
        { id = "NPC_ANSWER_DESTINATION_PRIVATE", text = "I'd rather keep that to myself", ask = "NPC_ASKS_DESTINATION",
            variants = { "I'd rather keep that to myself", "Somewhere, that's all you get", "Wherever I end up, really" } },
        { id = "NPC_ANSWER_ROAD_CLEAR", text = "Nothing worth mentioning where I've been", ask = "NPC_ASKS_ROAD", kind = true,
            variants = { "Nothing worth mentioning where I've been", "Quiet, mostly, nothing big", "Pretty clear, as far as I saw" } },
        { id = "NPC_ANSWER_ROAD_DEAD", text = "I've seen dead people on the road, be careful", ask = "NPC_ASKS_ROAD", kind = true,
            variants = { "I've seen dead people on the road, be careful", "Plenty of the dead, watch yourself", "It's crawling with them back there" } },
        { id = "NPC_ANSWER_ROAD_UNKNOWN", text = "I haven't been far, I can't tell you much", ask = "NPC_ASKS_ROAD",
            variants = { "I haven't been far, I can't tell you much", "Couldn't tell you, I kept my head down", "No idea, I haven't looked around much" } },
        { id = "NPC_ANSWER_SLEEP_GOOD", text = "Some, enough to keep going", ask = "NPC_ASKS_SLEEP", kind = true,
            variants = { "Some, enough to keep going", "A few hours, it's enough", "More than you'd think, actually" } },
        { id = "NPC_ANSWER_SLEEP_BAD", text = "Barely, I keep waking up", ask = "NPC_ASKS_SLEEP", kind = true,
            variants = { "Barely, I keep waking up", "Hardly at all, honestly", "Not much, my head won't shut up" } },
        { id = "NPC_ANSWER_SLEEP_PRIVATE", text = "Don't worry about my sleep", ask = "NPC_ASKS_SLEEP",
            variants = { "Don't worry about my sleep", "It's fine, don't fuss over me", "I manage, leave it there" } },
        { id = "NPC_ANSWER_ORIGIN_NEAR", text = "Not far, I'm from around here", ask = "NPC_ASKS_ORIGIN", kind = true,
            variants = { "Not far, I'm from around here", "Close by, I know this area", "Local, more or less" } },
        { id = "NPC_ANSWER_ORIGIN_GONE", text = "Somewhere that's gone now", ask = "NPC_ASKS_ORIGIN", kind = true,
            variants = { "Somewhere that's gone now", "Doesn't exist anymore, not really", "A place I can't go back to" } },
        { id = "NPC_ANSWER_ORIGIN_PRIVATE", text = "Doesn't matter where I'm from", ask = "NPC_ASKS_ORIGIN",
            variants = { "Doesn't matter where I'm from", "Here and there, let's leave it", "I'd rather not say" } },
        { id = "NPC_ANSWER_EATING_OKAY", text = "Enough, I'm getting by", ask = "NPC_ASKS_EATING", kind = true,
            variants = { "Enough, I'm getting by", "I eat when I can, it's alright", "I've found enough so far" } },
        { id = "NPC_ANSWER_EATING_LEAN", text = "Not really, it's been lean", ask = "NPC_ASKS_EATING", kind = true,
            variants = { "Not really, it's been lean", "Not enough, no", "Barely, I'm rationing hard" } },
        { id = "NPC_ANSWER_EATING_PRIVATE", text = "I'm managing, don't worry about it", ask = "NPC_ASKS_EATING",
            variants = { "I'm managing, don't worry about it", "That's my problem, not yours", "Let's not talk food" } },
        { id = "NPC_ANSWER_SURVIVORS_SOME", text = "A few, they kept to themselves", ask = "NPC_ASKS_SURVIVORS", kind = true,
            variants = { "A few, they kept to themselves", "Some, nobody I really talked to", "Yeah, a couple, from a distance" } },
        { id = "NPC_ANSWER_SURVIVORS_NONE", text = "Nobody living, just the dead", ask = "NPC_ASKS_SURVIVORS", kind = true,
            variants = { "Nobody living, just the dead", "Not a soul, it's been empty", "No, you're the first in a while" } },
        { id = "NPC_ANSWER_SURVIVORS_PRIVATE", text = "I'd rather not say who I've seen", ask = "NPC_ASKS_SURVIVORS",
            variants = { "I'd rather not say who I've seen", "Nobody I'd point you to", "That's not mine to tell" } },
        { id = "NPC_ANSWER_BEFORE_WORK", text = "Just worked, paid bills, the usual", ask = "NPC_ASKS_BEFORE", kind = true,
            variants = { "Just worked, paid bills, the usual", "Regular job, nothing special", "Normal stuff, a job, a routine" } },
        { id = "NPC_ANSWER_BEFORE_NOTHING", text = "None of it matters now", ask = "NPC_ASKS_BEFORE", kind = true,
            variants = { "None of it matters now", "Doesn't count for much anymore", "Feels like someone else's life" } },
        { id = "NPC_ANSWER_BEFORE_PRIVATE", text = "I'd rather leave that behind", ask = "NPC_ASKS_BEFORE",
            variants = { "I'd rather leave that behind", "Let's not dig that up", "That's nobody's business now" } },
        { id = "NPC_ANSWER_COMPANY_PEOPLE", text = "I've got a few people", ask = "NPC_ASKS_COMPANY", kind = true,
            variants = { "I've got a few people", "There's others, I'm not alone", "A small group of us" } },
        { id = "NPC_ANSWER_COMPANY_ALONE", text = "Just me, nobody else", ask = "NPC_ASKS_COMPANY", kind = true,
            variants = { "Just me, nobody else", "On my own, for a while now", "Alone.. it's just me now" } },
        { id = "NPC_ANSWER_COMPANY_PRIVATE", text = "That's not something I share", ask = "NPC_ASKS_COMPANY",
            variants = { "That's not something I share", "Wouldn't you like to know", "Better if I keep that quiet" } },
        { id = "NPC_ANSWER_TIME_START", text = "Since the very first day", ask = "NPC_ASKS_TIME", kind = true,
            variants = { "Since the very first day", "From the start, pretty much", "Since it all began" } },
        { id = "NPC_ANSWER_TIME_LONG", text = "Too long, I've lost count", ask = "NPC_ASKS_TIME", kind = true,
            variants = { "Too long, I've lost count", "Feels like years, honestly", "Long enough to stop counting" } },
        { id = "NPC_ANSWER_TIME_PRIVATE", text = "Doesn't matter how long", ask = "NPC_ASKS_TIME",
            variants = { "Doesn't matter how long", "Let's not count it", "Ask me something else" } },
        { id = "NPC_ANSWER_HURT_FINE", text = "I'm okay, nothing's hurt", ask = "NPC_ASKS_HURT", kind = true,
            variants = { "I'm okay, nothing's hurt", "Not a scratch, I've been lucky", "All in one piece, honestly" } },
        { id = "NPC_ANSWER_HURT_SCRAPES", text = "A few scrapes, nothing serious", ask = "NPC_ASKS_HURT", kind = true,
            variants = { "A few scrapes, nothing serious", "Cuts and bruises, I'll live", "Banged up, nothing bad" } },
        { id = "NPC_ANSWER_HURT_PRIVATE", text = "I can look after myself", ask = "NPC_ASKS_HURT",
            variants = { "I can look after myself", "That's for me to worry about", "I'm handling it, leave it" } },
        { id = "NPC_ANSWER_FAMILY_HOPE", text = "Yes, and I hope they're safe", ask = "NPC_ASKS_FAMILY", kind = true,
            variants = { "Yes, and I hope they're safe", "Yeah, out there somewhere, I hope", "Someone, yeah, I'm still looking" } },
        { id = "NPC_ANSWER_FAMILY_GONE", text = "Not anymore", ask = "NPC_ASKS_FAMILY", kind = true,
            variants = { "Not anymore", "No, I lost them", "Nobody left, no" } },
        { id = "NPC_ANSWER_FAMILY_PRIVATE", text = "I don't talk about family", ask = "NPC_ASKS_FAMILY",
            variants = { "I don't talk about family", "Please, not that one", "Let's leave them out of it" } },
        { id = "NPC_ANSWER_PROTECTION_ENOUGH", text = "Enough to look after myself", ask = "NPC_ASKS_PROTECTION", kind = true,
            variants = { "Enough to look after myself", "I can handle myself, don't worry", "I've got what I need" } },
        { id = "NPC_ANSWER_PROTECTION_LITTLE", text = "Not nearly enough, honestly", ask = "NPC_ASKS_PROTECTION", kind = true,
            variants = { "Not nearly enough, honestly", "Hardly anything, if I'm honest", "Not much, I just stay quiet" } },
        { id = "NPC_ANSWER_PROTECTION_PRIVATE", text = "That stays with me", ask = "NPC_ASKS_PROTECTION",
            variants = { "That stays with me", "Wouldn't tell you if I did", "Not saying, sorry" } },
    },
    open = {
        YES = { variants = { "Yeah, I'm doing alright", "I'm okay, I'm okay", "Getting by, yeah", "Better than most days", "I'm fine, honest" } },
        NO = { variants = { "No.. not really", "Honestly? Not great", "Not good, no", "I've been better..", "Rough, really rough" } },
    },
}
ProjectALife.TalkQuestionRows = Rows

function Rows.more()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(Rows.row) == true
end

function Rows.active()
    if Rows.more() then return Rows.events end
    return Rows.base
end

function Rows.mark(context)
    if not Rows.more() then return context end
    local facts = {}
    for key, value in pairs(type(context.facts) == "table" and context.facts or {}) do facts[key] = value end
    facts.npcask_more = true
    context.facts = facts
    return context
end

function Intents.pendingLabel(choice, pending, turn)
    if type(choice) ~= "table" or type(pending) ~= "string" or not Rows.more() then return nil end
    local list = nil
    if pending == "NPC_OPEN" then
        local open = Rows.open[choice.id]
        if open ~= nil then list = open.variants end
    elseif type(choice.answerTo) == "table" and choice.answerTo[pending] == true then
        list = choice.labels
    end
    if type(list) ~= "table" or #list == 0 then return nil end
    return list[(math.floor(math.max(0, tonumber(turn) or 0)) % #list) + 1]
end

for _, event in ipairs(Rows.events) do Intents.exclusiveAnswers[event] = true end
for _, row in ipairs(Rows.answers) do
    Intents.addChoice({ id = row.id, text = row.text, words = row.text, answer = true,
        answerTo = { [row.ask] = true }, npcAnswer = true, kind = row.kind, labels = row.variants })
end
return Rows
