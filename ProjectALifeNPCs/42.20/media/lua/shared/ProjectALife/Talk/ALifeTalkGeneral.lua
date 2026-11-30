require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Talk/ALifeTalkIntents"
require "ProjectALife/Talk/ALifeFactionTalkData"
require "ProjectALife/Talk/ALifeFactionTalk"
require "ProjectALife/Talk/ALifeFactionTalkLines"

ProjectALife = ProjectALife or {}

local TG = { metrics = { rows = 0, lines = 0 } }
ProjectALife.TalkGeneral = TG

TG.row = "dialogue4_general"
TG.topic = "World"

TG.ids = { "GQ_STORY", "ASK_HOME", "ASK_NEWS", "ASK_LOOT_SPOT", "GQ_GROUPS", "GQ_HOWLONG", "GQ_RUMOUR" }
TG.set = {}
for _, id in ipairs(TG.ids) do TG.set[id] = true end

TG.rows = {
    { id = "GQ_STORY", text = "So what's your story?", words = "what is your story",
        variants = { "So what's your story?", "How'd you end up out here?", "Who are you, anyway?" } },
    { id = "GQ_GROUPS", text = "Who's trouble around here, who's alright?", words = "who should i avoid",
        variants = { "Who's trouble around here, who's alright?", "Anyone I should steer clear of?", "Who can I trust out here?" } },
    { id = "GQ_HOWLONG", text = "How long you been out here?", words = "how long have you been out here",
        variants = { "How long you been out here?", "You been on your own long?", "How long you been surviving this?" } },
    { id = "GQ_RUMOUR", text = "Heard any rumours?", words = "heard any rumours",
        variants = { "Heard any rumours?", "What are people saying?", "Anything going around? Talk, rumours, whatever" } },
}

TG.impacts = {
    GQ_STORY = { impact = "Who they are and what they did before", risk = "Strangers keep it short" },
    GQ_GROUPS = { impact = "Real groups nearby, marked if they trust you", risk = "Wary people may steer you wrong" },
    GQ_HOWLONG = { impact = "How long they've lasted, how they're holding up" },
    GQ_RUMOUR = { impact = "Raids, helicopters, shootings they heard about", risk = "Strangers only give you scraps" },
    ASK_NEWS = { impact = "Local threats and what happened lately" },
    ASK_LOOT_SPOT = { impact = "Places nobody has been into lately", risk = "Only if they trust you" },
}

function TG.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(TG.row) == true
end

function TG.visitor(record)
    local memory = type(record) == "table" and record.memory or nil
    if type(memory) ~= "table" then return false end
    return type(memory.person) == "table" or type(memory.guest) == "table" or type(memory.visit) == "table"
end

function TG.willing(view)
    if not TG.on() or type(view) ~= "table" then return false end
    if view.surrendered == true or view.stance == "hostile" then return false end
    if TG.visitor(view.record) then return false end
    return true
end

function TG.show(view)
    return TG.willing(view)
end

function TG.register()
    local Intents = ProjectALife.TalkIntents
    local Data = ProjectALife.FactionTalkData
    for _, row in ipairs(TG.rows) do
        local added = Intents.addChoice({ id = row.id, text = row.text, words = row.words, topic = TG.topic, variants = row.variants,
            show = TG.show, general = true })
        if added then TG.metrics.rows = TG.metrics.rows + 1 end
    end
    if type(Data.impacts) == "table" then
        for id, meta in pairs(TG.impacts) do Data.impacts[id] = meta end
    end
end

local sets = {
    ["GQ_STORY.full"] = {
        any = { "{who}, I was a {job} before all this.. now I just try to wake up tomorrow", "Name's {who}, I was a {job} back when that meant something",
            "{who}, used to be a {job}.. {span} ago that was my whole life", "Me? {who}.. a {job} once, now I'm whatever keeps me breathing" },
        civ = { "I'm {who}, I was a {job}, had a normal life, bills, all of it.. gone", "{who}, I was a {job}.. feels like somebody else's life now" },
        work = { "{who}, I was a {job}, still got the hands for it, just no paycheck", "Name's {who}, worked as a {job} right up till it all fell apart" },
        rescue = { "{who}, I was a {job}, still am, someone has to be", "I'm {who}, a {job}, kept people alive for a living and I'm still trying" },
        law = { "{who}, I was a {job}, the badge doesn't mean much now but I still wear it", "Name's {who}, worked as a {job} and I still act like one" },
        mil = { "{who}, I was a {job}, that's all you need", "Name's {who}, a {job}.. orders stopped coming, I didn't stop" },
        out = { "{who}, was a {job} if you believe that, ha!", "They call me {who}.. a {job} once, different rules now" },
        raid = { "{who}, why the hell you wanna know?", "{who}, that's all you're getting" },
    },
    ["GQ_STORY.name"] = {
        any = { "{who}, been out here {span}, that's my story", "I'm {who}, not much else to say.. still breathing", "{who}, just another one who didn't get bit" },
        civ = { "{who}, normal person, normal life.. then this", "I'm {who}, I had a house, a job, payments.. you know" },
        rescue = { "{who}, I help where I can, that's all" },
        law = { "{who}, keeping the peace, what's left of it" },
        mil = { "{who}, that's all I'm saying" },
        raid = { "{who}, now back off" },
    },
    ["GQ_STORY.vague"] = {
        any = { "Just someone who made it this far", "Nobody special, still alive, that's the story", "Long story, I don't tell it to strangers",
            "I'm here, you're here.. that's enough for now" },
        law = { "Somebody who keeps an eye on things, that's enough" },
        mil = { "Not your business, friend" },
        out = { "Ha, nice try, buy me a drink first" },
        raid = { "None of your damn business" },
    },
    ["GQ_STORY.refuse"] = {
        any = { "I don't do the life story thing", "Nope, next question", "Why? You writing a book?" },
        raid = { "Keep asking and see what happens" },
    },
    ["GQ_HOWLONG.tell"] = {
        any = { "Since it all went to hell.. so {span}, {season}", "Since day one, that's {span} now, I stopped counting", "Out here? {span}, every single one of them, {season}" },
        civ = { "God.. {span}, has it really been that long.. {season}" },
        work = { "Been {span}, give or take, {season}" },
        rescue = { "It's been {span}, every day somebody new needs patching, {season}" },
        law = { "Since the first night, so {span}, {season}" },
        mil = { "Since the first call-up, so {span}, {season}" },
        out = { "Been {span}, and I'm still the one standing, {season}" },
        raid = { "Long enough, like {span}, {season}" },
    },
    ["GQ_HOWLONG.lie"] = {
        any = { "Just got here.. don't know a thing", "Couple days, I'm just passing through" },
    },
    ["GQ_HOWLONG.refuse"] = {
        any = { "Long enough to not answer that", "What does it matter?" },
    },
    ["GQ_GROUPS.exact"] = {
        any = { "Stay the hell away from {bad} {badat}.. but {good} {goodat} are alright", "Avoid {bad} {badat}, and {good} {goodat}? Them I'd trust",
            "I marked it for you, {bad} {badat}, bad news, and {good} {goodat} won't shoot you on sight" },
        law = { "We've had trouble with {bad} {badat}.. {good} {goodat} are clean" },
        mil = { "Hostiles, {bad}, {badat}.. friendlies, {good}, {goodat}, both marked" },
        out = { "{bad} {badat}? Assholes! But {good} {goodat} pay their debts" },
    },
    ["GQ_GROUPS.bad"] = {
        any = { "There's {bad} {badat}, stay away from there, I mean it", "Don't go near {badat}, there's {bad}.. they'll take everything you've got",
            "I marked it, {bad} {badat}.. stay clear" },
        mil = { "Hostiles {badat}, {bad}, avoid" },
        raid = { "Even I stay away from {bad} {badat}" },
    },
    ["GQ_GROUPS.good"] = {
        any = { "There's {good} {goodat}, they're alright, tell them I sent you", "If you need people, {good} {goodat}.. decent folks",
            "{good} {goodat}, good people, as far as that goes now" },
        law = { "There's {good} {goodat}, they don't cause trouble" },
    },
    ["GQ_GROUPS.vague"] = {
        any = { "There's a rough crew out around {town}, that's all I'll say", "Some people near {town} you don't wanna meet",
            "Watch yourself near {town}.. that's all you get from me" },
        mil = { "Hostile activity near {town}, that's all" },
    },
    ["GQ_GROUPS.vaguegood"] = {
        any = { "There's decent people out near {town}, that's all I know", "Folks near {town} are alright.. mostly" },
    },
    ["GQ_GROUPS.none"] = {
        any = { "Haven't seen anyone else in a while.. just the dead", "Nobody around here but us and them", "Honestly? Haven't run into anybody, it's quiet" },
    },
    ["GQ_GROUPS.lie"] = {
        any = { "Everyone's friendly around here, go knock on some doors", "Nobody to worry about.. trust me", "Nah, it's all safe, go wherever you want" },
    },
    ["GQ_GROUPS.refuse"] = {
        any = { "Not telling you who's where", "Find out yourself", "That kind of thing gets people killed" },
        law = { "Can't share that with you" },
        mil = { "Nope, not telling you that" },
    },
    ["GQ_GROUPS.contact"] = {
        any = { "You know {contact}, {contactat}? Yeah, I know of them", "You met {contact}? Lives {contactat}.. huh, small world" },
    },
    ["GQ_RUMOUR.tell"] = {
        any = { "{event}.. that's what I heard anyway", "People are saying {event}", "Heard {event}, scary stuff", "Word is {event}.. keep your head down" },
        civ = { "Oh God, haven't you heard.. {event}" },
        law = { "Got word {event}" },
        mil = { "Reports say {event}" },
        out = { "Word going round is {event}" },
        raid = { "{event}.. ha, better them than me" },
    },
    ["GQ_RUMOUR.contact"] = {
        any = { "You know {contact}, right? Lives {contactat}.. heard you two talked", "{contact}, from {contactat}, mentioned someone like you" },
    },
    ["GQ_RUMOUR.vague"] = {
        any = { "Something happened near {town}, don't know what", "Heard shooting out by {town} a while back", "Bad stuff near {town}, that's all I know" },
    },
    ["GQ_RUMOUR.none"] = {
        any = { "Nothing new.. same dead, same quiet", "Haven't heard a thing, honestly", "Quiet lately.. too quiet, if you ask me" },
    },
    ["GQ_RUMOUR.lie"] = {
        any = { "Heard the army's coming back, any day now", "People say it's safe up north.. who knows" },
    },
    ["GQ_RUMOUR.refuse"] = {
        any = { "I don't gossip with strangers", "Ask someone else" },
    },
    ["GQ_NEWS.tell"] = {
        any = { "{event}.. and there's {bad} {badat}, so watch it", "Around here? {event}, keep your eyes open", "{event}.. it's getting worse, not better" },
        mil = { "Situation, {event}, stay alert" },
        raid = { "{event}.. not my problem" },
    },
    ["GQ_NEWS.threat"] = {
        any = { "There's {bad} {badat}, don't go poking around", "Watch it {badat}, people there aren't friendly", "Main thing? Stay away from {bad} {badat}" },
        mil = { "Hostiles holed up {badat}, avoid" },
    },
    ["GQ_LOOT.tell"] = {
        any = { "Haven't seen a soul go near {place} {placeat}, could be worth a look", "Nobody's been in {place} {placeat}, not that I've seen",
            "Try {place} {placeat}, looked untouched last I passed" },
        work = { "Nobody's picked over {place} {placeat} yet, far as I know" },
    },
    ["GQ_LOOT.safe"] = {
        any = { "If you need a safe spot, {good} {goodat} won't turn you away", "Safest place I know? {good}, {goodat}" },
    },
}

function TG.mergeLines()
    local Lines = ProjectALife.FactionTalkLines
    if Lines == nil or type(Lines.sets) ~= "table" then return 0 end
    local count = 0
    for key, set in pairs(sets) do
        Lines.sets[key] = set
        count = count + 1
    end
    TG.metrics.lines = count
    return count
end

TG.sets = sets
TG.register()
TG.mergeLines()

return TG
