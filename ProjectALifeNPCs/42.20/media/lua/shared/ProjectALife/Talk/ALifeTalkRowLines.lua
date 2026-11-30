require "ProjectALife/Talk/ALifeFactionTalkLines"

ProjectALife = ProjectALife or {}

local Lines = ProjectALife.FactionTalkLines
local Extra = {}
ProjectALife.TalkRowLines = Extra

Extra.sets = {
    ["T2_GATE.again"] = {
        any = { "We just did that, give it a minute", "Already covered that, don't push it" },
        out = { "You asked already, don't make me repeat myself", "Been there, done that, move on" },
        raid = { "Again, really, get lost", "I said what I said" },
    },
    ["T2_GATE.again.low"] = {
        any = { "Back again, I'm not doing you any favors twice", "We're done, and I'm not in the mood" },
    },
    ["T2_GATE.cold"] = {
        any = { "I don't know you well enough for that", "Earn that first, then ask" },
        out = { "We're not that close, pal", "Not for you, not yet" },
        raid = { "Why would I do anything for you", "Mind your own business" },
    },
    ["T2_GATE.cold.low"] = {
        any = { "After what you've done, no way", "Nobody here owes you anything" },
    },
    ["T2_GATE.gone"] = {
        any = { "Never mind, that's not how it is anymore", "Forget it, things changed" },
    },
    ["T2_CAR_FUEL_GIVE.ok"] = {
        any = { "Bless you, that gets us moving", "That'll do it, I owe you one" },
        civ = { "Oh thank God, we were about to walk, I owe you", "You don't know what this means, thank you" },
        out = { "Huh, you're alright, I'll remember this", "Fine, that's a fair favor, we're square" },
        raid = { "About time, don't think this makes us friends", "Tank's full, now get lost" },
    },
    ["T2_CAR_FUEL_SIPHON.ok"] = {
        any = { "Easy, don't spill it, thanks", "Slow, I don't want to burn it, thanks" },
        civ = { "That's kind of you, I'll leave you enough to get home", "I'll take a little, not all of it, thank you" },
        out = { "From your own tank, huh, ballsy, thanks", "You're giving up your own fuel, I won't forget it" },
        raid = { "Leaving yourself short for me, fool, fine, thanks", "Keep pouring, and keep your mouth shut" },
    },
    ["T2_CAR_FUEL_REFUSE.ok"] = {
        any = { "Yeah, I figured, everybody's short", "Okay, we'll find something else" },
        civ = { "Can't blame you, we're all scraping", "I get it, I'd probably say the same" },
        out = { "Cold, I'll remember you said that", "Fine, but next time I won't ask nicely" },
        raid = { "Keep it then, you'll regret it", "Greedy, we'll take it next time" },
    },
    ["T2_CAR_FUEL_REFUSE.ok.low"] = {
        any = { "Of course, and you wonder why nobody likes you", "Typical, rot with your tank" },
    },
    ["T2_CAR_RIDE.ok"] = {
        any = { "Okay, lead the way, I'll stick close", "Sure, I'm right behind you" },
        civ = { "Thanks, I've had enough walking for one lifetime", "Bless you, lead on, I'll keep up" },
        out = { "A ride, sure, don't try anything", "Lead on, and keep your hands where I can see them" },
        raid = { "Fine, but you drive where I say", "Don't get cute, just drive" },
    },
    ["T2_CAR_JUMP.ok"] = {
        any = { "Clamps on, give it a second", "Hold it, hold it, there she goes" },
        civ = { "Lord, it's catching, thank you", "She turned over, I could kiss you" },
        out = { "She's alive, nice work", "Good, the engine's turning, I owe you" },
        raid = { "Don't touch anything else, but thanks", "Runs, good, now back off" },
    },
    ["T2_CAR_JUMP.no"] = {
        any = { "Battery's fine, it's something else", "Nothing to charge, it's not that" },
    },
    ["T2_CAR_REPAIR.ok"] = {
        any = { "Sounds better already, thanks for looking", "That's a lot smoother, thanks" },
        civ = { "You know your way around an engine, thank you", "She sounds almost healthy, bless you" },
        out = { "Alright, she runs smoother, I'll owe you", "Not bad, you've got hands" },
        raid = { "Hands off the rest of it, but nice work", "Good enough, we're done here" },
    },
    ["T2_CAR_REPAIR.no"] = {
        any = { "Nothing more you can do, it's just old", "That's as good as she gets" },
    },
    ["T2_RADIO_MET.ok"] = {
        any = { "Yeah, {what}", "Funny you ask, {what}", "Word on the band, {what}" },
        civ = { "I keep the set on low, {what}", "Just this, {what}, that's all I caught" },
        out = { "{what}, that's what's going round", "Heard it myself, {what}" },
        raid = { "{what}, now get lost", "{what}, and that's all you get from me" },
    },
    ["T2_CAR_DIRECTIONS.ok"] = {
        any = { "{where}, then, that's the way, thanks", "{where}, got it, thanks for the push" },
        civ = { "{where}, that helps a lot, thank you", "{where}, I'd have gone the wrong way, thanks" },
        out = { "{where}, huh, good to know", "{where}, I'll find it from there" },
        raid = { "{where}, and don't follow us", "{where}, fine, now scram" },
    },
    ["T2_CAR_TRADE.ok"] = {
        any = { "Fair trade, here, take this for the fuel", "Deal, this is for the fuel" },
        civ = { "Here, it isn't much, but it's honest", "Thank you, take this, it's all I can spare" },
        out = { "Fuel for goods, fine, count it", "Deal, and it's a good one" },
        raid = { "Take it and don't come back", "There, we're even, beat it" },
    },
    ["T2_CAR_TRADE.no"] = {
        any = { "Come back when you've got something to pour", "No fuel, no deal" },
    },
    ["T2_TASK_OFFER.man_building"] = {
        any = { "I need someone on the windows of the place nearby, a few hours, and I'll make it worth your while", "Somebody has to watch that building from a window, take the job and I'll pay up" },
        civ = { "Could you watch that house from a window for a while, I'd feel better, and I'll pay you back", "I need a pair of eyes on that building, a few hours, I'll thank you properly" },
        out = { "There's a building that needs watching, sit at a window, and I'll pay you for it", "Watch that place from a window and I'll cut you in" },
        raid = { "Sit at a window over there and watch, do it right and you get paid", "Watch that building, screw it up and you don't" },
    },
    ["T2_TASK_OFFER.lookout"] = {
        any = { "I need someone up high with a view, watch the road and shout if anything moves, I'll pay", "Get upstairs and keep a lookout, a few hours, and you'll get something for it" },
        civ = { "Could you go up high and keep an eye on the road for a while, I'd really appreciate it", "I need a lookout upstairs, I can't be everywhere, I'll make it up to you" },
        out = { "I need eyes upstairs, watch the street, and there's something in it for you", "Take the high ground over there and watch, I pay good" },
        raid = { "Get up high and watch the road, do it right and you get paid", "Go upstairs and keep your eyes open, don't wander off" },
    },
    ["T2_TASK_OFFER.link"] = {
        any = { "I can't pay you myself, but Dell Tolliver is looking for somebody to run a bag, ask around", "Dell Tolliver needs a courier, that's worth your time more than mine" },
        civ = { "I don't have work, but Dell Tolliver needs someone to run a bag for him, ask around", "Dell Tolliver is looking for help with a bag run, try him" },
        out = { "No work from me, but Dell Tolliver wants a bag moved, ask around", "Try Dell Tolliver, he needs a runner" },
        raid = { "Not my problem, Dell Tolliver needs a runner, go bother him", "Go find Dell Tolliver, he wants a bag moved" },
    },
    ["T2_TASK_OFFER.have"] = {
        any = { "You've got a job from me already, finish that first", "One thing at a time, the job's still open" },
    },
    ["T2_TASK_OFFER.none"] = {
        any = { "Nothing right now, ask me later", "No work today, come back another time" },
        out = { "Nothing for you today", "Slow day, ask again later" },
        raid = { "Nothing for you", "Scram, no work" },
    },
    ["T2_TASK_OFFER.none.low"] = {
        any = { "Not for you, nobody here trusts you with it", "After your record, I wouldn't give you a spoon to hold" },
    },
    ["T2_TASK_DONE.ok"] = {
        any = { "Good work, here, you earned it", "That's done right, take this" },
        out = { "Nice, you came through, here's your cut", "You did it, here's what I promised" },
        raid = { "Fine, here, don't make a habit of it", "Not bad, here's your pay" },
    },
    ["T2_ORD_CREW.ok"] = {
        any = { "Windows, everyone, move", "You heard it, take your posts and keep watch" },
        out = { "Alright, spread out, windows and doors, eyes open", "Positions, now, watch the street" },
        raid = { "Take a window each and don't screw it up", "Get to the windows, move it" },
    },
    ["T2_ORD_CREW.no_post"] = {
        any = { "There's no window worth holding here", "Nothing to hold in this place" },
    },
    ["T2_ORD_CREW.refuse"] = {
        any = { "I don't take orders from you for that", "Earn that kind of trust first" },
        out = { "You don't give the orders here", "Say please, then we talk" },
        raid = { "Who do you think you are", "Give your own orders" },
    },
    ["T2_ORD_CREW.alone"] = {
        any = { "It's only me here, ask me to watch the building", "Just me, one window is all I can hold" },
    },
}

function Extra.merge()
    for key, set in pairs(Extra.sets) do Lines.sets[key] = set end
end

Extra.merge()

return Extra
