ProjectALife = ProjectALife or {}

if ProjectALife.EndingCallData ~= nil then return ProjectALife.EndingCallData end

local Data = {}
ProjectALife.EndingCallData = Data

Data.numbers = {
    askSeconds = 90,
    resumeMinutes = 4,
    noticeTtlMs = 20000,
    cutHoursAfter = 24,
    cooldownHours = { refuse = 24, defy = 48, hostile = 72, silent = 2 },
    maxOptions = 4,
    minHistory = 1,
    repHigh = 350,
    repLow = -350,
    place = "Oris Tower",
    startNode = "open",
}

Data.who = {
    op = { name = "US Military", color = 1 },
    off = { name = "Captain Ruiz", color = 2 },
    player = { color = 3 },
}

Data.notice = {
    title = "Warning",
    text = "Completing this mission may end your playthrough, make sure to save, or cancel the mission by not completing it",
    impactTitle = "Impact",
    impactTtlMs = 9000,
}

Data.quiet = {
    name = "Static",
    lines = { "Only static answers", "Whoever called is not listening right now" },
}

Data.facts = {
    milFactions = { "alife_guard_infantry" },
    items = { "Base.Map" },
    perks = { "Aiming" },
}

Data.outcomes = {
    accept = { answer = true, notice = true, flags = { accepted = true } },
    bargain = { answer = true, notice = true, flags = { accepted = true, bargained = true } },
    delay = { cutToday = true, flags = { delayed = true } },
    refuse = { cool = "refuse", flags = { declined = true } },
    defy = { cool = "defy", flags = { defied = true, openChannelHeard = true }, consequence = { militaryRep = -150, note = "data only, no reputation call is wired" } },
    hostile = { cool = "hostile", flags = { militaryHostile = true, defied = true, openChannelHeard = true }, consequence = { militaryRep = -400, note = "data only, no reputation call is wired" } },
    silent = { cool = "silent", flags = { hungUp = true } },
}

Data.reactions = {
    start = { "survivors", "raiders", "factions" },
    accept = { "raiders", "survivors" },
    bargain = { "raiders", "survivors" },
    defy = { "military", "survivors", "raiders" },
    hostile = { "military", "raiders" },
}

Data.cut = {
    lines = {
        "Comms are going dark, this is the last call from the US military on this band today",
        "Whoever is out there, we will try again",
    },
}

Data.reminders = {
    {
        id = "day",
        beforeHours = 24,
        who = "op",
        lines = {
            "Reminder for {name}, extraction is tomorrow",
            "Roof of the {place}, {time}, one day left",
            "This is still an open channel, watch who is listening",
        },
    },
    {
        id = "hour",
        beforeHours = 1,
        who = "off",
        lines = {
            "{name}, it's Ruiz, one hour to the window",
            "If you're not near the {place} yet, MOVE",
        },
    },
    {
        id = "now",
        beforeHours = 0,
        who = "op",
        lines = {
            "{name}, the bird is coming in now",
            "Get on the roof of the {place}, we hold {minutes} minutes",
        },
    },
}

Data.failure = {
    {
        who = "op",
        lines = {
            "Extraction window is closed, nobody on the roof",
            "We try again in {days} days, same roof, {time}",
        },
    },
    {
        who = "off",
        lines = {
            "{name}, it's Ruiz.. you missed it again",
            "We keep trying, same roof, {time}, {days} days from now, don't make me say it again",
        },
    },
    {
        who = "op",
        lines = {
            "No contact on the roof, window closed",
            "Next attempt in {days} days, {time}, that is all the fuel we can burn",
        },
    },
}

Data.arrival = {
    overhead = {
        who = "op",
        lines = {
            "{name}, bird is inbound, we have eyes on the {place}",
            "Stay on the roof, stay low",
        },
    },
    onRoof = {
        who = "off",
        lines = {
            "I see you on the roof, {name}",
            "Get in, quick, the whole band can hear the rotors!",
        },
    },
    offRoof = {
        who = "off",
        lines = {
            "{name}, the bird's down and you're not on the roof!",
            "Climb, we hold {minutes} minutes",
        },
    },
}

Data.nodes = {
    open = {
        who = "op",
        lines = {
            "Attention survivor on this channel",
            "We are looking for one person in the Knox zone",
            "State your name, we need to know who we are talking to",
        },
        alt = {
            {
                gate = { flag = "returning" },
                lines = {
                    "This is the US military again",
                    "The offer is still open, state your name",
                },
            },
        },
        opts = {
            { id = "name", label = "{name}, that's me", to = "found", tone = "important" },
            { id = "who", label = "Who is asking", to = "who" },
            { id = "insult", label = "Fuck you military scum", to = "defy1", tone = "risky", impact = "Everyone on the channel hears it" },
            { id = "listen", label = "Say nothing, listen", to = "listen" },
        },
    },
    who = {
        who = "op",
        lines = {
            "Who we are is not your concern",
            "Name first, then I answer anything you want",
        },
        opts = {
            { id = "name", label = "{name}, now talk", to = "found", tone = "important" },
            { id = "officer", label = "Put your officer on", to = "officer_intro" },
            { id = "proof", label = "Prove you are military", to = "proof" },
            { id = "bye", label = "Forget it", leaf = "silent_hangup", anchor = true },
        },
    },
    proof = {
        who = "op",
        lines = {
            "Authentication code is Kestrel Nine",
            "That is all you get on an open channel",
        },
        opts = {
            { id = "fine", label = "Fine, {name} here", to = "found", tone = "important" },
            { id = "weak", label = "Not good enough", leaf = "refuse_distrust", anchor = true },
        },
    },
    officer_intro = {
        who = "off",
        lines = {
            "Easy, easy.. this is Captain Ruiz, my operator plays it by the book",
            "We lost track of one survivor out there, I need a name, I need to know it's you",
        },
        opts = {
            { id = "name", label = "{name}, confirm it", to = "found", tone = "important", set = { officerFirst = true } },
            { id = "why", label = "Why do you need me", to = "how", once = true },
            { id = "trust", label = "I don't trust you", leaf = "refuse_distrust", anchor = true },
        },
    },
    listen = {
        who = "op",
        lines = {
            "I know someone is on the line, the carrier is open",
            "Say something, a name is enough",
        },
        opts = {
            { id = "name", label = "{name}", to = "found", tone = "important" },
            { id = "officer", label = "Who is that officer", to = "officer_intro" },
            { id = "off", label = "Click off", leaf = "silent_hangup", anchor = true },
        },
    },
    found = {
        who = "op",
        set = { named = true, openChannel = true },
        lines = {
            "{name}",
            "Copy that, {name}, you are exactly the one we were looking for",
            "Stay on the line",
        },
        again = {
            "Still here, {name}",
            "What else do you need",
        },
        opts = {
            { id = "go", label = "Go ahead, I'm listening", to = "offer", tone = "important", anchor = true },
            { id = "how", label = "How did you find me", to = "how", once = true },
            { id = "open", label = "Open channel? Who else hears this", to = "open_ch", once = true },
            { id = "alone", label = "I'm not alone out here", to = "comp_early", once = true, gate = { companions = 1 } },
        },
    },
    how = {
        who = "off",
        lines = {
            "Your trail's easy to read.. long run, still breathing",
        },
        alt = {
            { gate = { repMin = 350 }, lines = { "Word travels, people on the road talk about you, mostly good" } },
            { gate = { repMax = -350 }, lines = { "Your name came up in files we do not like, do not read into it" } },
        },
        opts = {
            { id = "back", label = "Go on", to = "found", anchor = true },
        },
    },
    open_ch = {
        who = "op",
        set = { openAsked = true },
        lines = {
            "Open means open, every survivor and every faction on this band hears us",
            "Raiders, soldiers, kids with a handset, all of them",
        },
        opts = {
            { id = "back", label = "Understood, go on", to = "found", anchor = true },
            { id = "why", label = "Then why use it", to = "open_why", once = true },
        },
    },
    open_why = {
        who = "off",
        lines = {
            "Our long range sets are dead, this is the only band that still carries",
            "I don't like it either, trust me",
        },
        opts = {
            { id = "back", label = "Fine, back to it", to = "found", anchor = true },
        },
    },
    comp_early = {
        who = "off",
        lines = {
            "How many are with you?",
            "Seats are tight, let me say the offer first and then we talk numbers",
        },
        opts = {
            { id = "go", label = "Say it", to = "offer", set = { companionMentioned = true }, anchor = true },
        },
    },
    offer = {
        who = "op",
        lines = {
            "Listen carefully {name}",
            "Be on the roof of the {place} in Louisville at {time} in {days} days",
            "We extract you from there, be on the roof and a helicopter will come",
            "Careful, this is an open channel, prepare yourself",
        },
        again = {
            "The offer stands, {name}",
            "Roof of the {place}, {time}, {days} days",
        },
        opts = {
            { id = "accept", label = "I'll be there", to = "accept1", tone = "important", anchor = true },
            { id = "accept_trusted", over = "accept", label = "Command knows me, I'll be on that roof", leaf = "accept_trusted", tone = "important", gate = { mil = "friendly" } },
            { id = "accept_map", over = "accept", label = "I know that tower, I'll be on that roof", leaf = "accept_map", tone = "important", gate = { item = "Base.Map" } },
            { id = "think", label = "I'll think about it", to = "think" },
            { id = "bargain", label = "What's in it for me", to = "bargain" },
            { id = "insult", label = "Fuck you military scum", to = "defy1", tone = "risky", impact = "Everyone on the channel hears it" },
        },
    },
    accept1 = {
        who = "op",
        lines = {
            "Copy, {name}",
            "Roof of the {place}, {time}, {days} days from now",
            "We hold the bird {minutes} minutes, not one minute more",
        },
        opts = {
            { id = "ready", label = "I'll be ready", leaf = "accept_ready", tone = "important", anchor = true },
            { id = "bring", label = "What should I bring", to = "bring", once = true },
            { id = "late", label = "And if I'm late", to = "late", once = true },
            { id = "people", label = "My people come too", to = "comp", gate = { companions = 1 } },
        },
    },
    bring = {
        who = "op",
        lines = {
            "Bring what you can carry and nothing that slows you",
            "Weapons stay on you, eat and sleep before the day",
        },
        opts = {
            { id = "got", label = "Got it", leaf = "accept_bring", tone = "important", anchor = true },
            { id = "tower", label = "Will the tower be clear", to = "tower" },
        },
    },
    tower = {
        who = "off",
        lines = {
            "No.. expect company on the way up, that's why I said careful",
            "Whoever lives in that tower wasn't invited to our party",
        },
        opts = {
            { id = "clear", label = "I'll clear it myself", leaf = "accept_tower", tone = "important" },
            { id = "cover", label = "Then give me cover from the air", leaf = "bargain_cover" },
            { id = "think", label = "Too hot for me", to = "think" },
        },
    },
    late = {
        who = "off",
        lines = {
            "You get thirty minutes, no more",
            "After that the bird lifts and we try again in three days, if there's fuel",
        },
        opts = {
            { id = "fair", label = "Fair enough", leaf = "accept_late_ok", tone = "important", anchor = true },
            { id = "longer", label = "Thirty minutes is nothing, give me longer", leaf = "bargain_window" },
            { id = "no", label = "Then I'm not coming", to = "think" },
        },
    },
    comp = {
        who = "off",
        lines = {
            "How many are with you?",
            "Seats are tight, I can't promise more than one extra",
        },
        opts = {
            { id = "stay", label = "Then we all stay", leaf = "refuse_companions" },
            { id = "two", label = "Two seats or no deal", leaf = "bargain_seats" },
            { id = "alone", label = "I'll come alone then", leaf = "accept_alone" },
            { id = "ask", label = "Ask command, they will find room", leaf = "accept_companions", tone = "important" },
        },
    },
    think = {
        who = "off",
        cutToday = true,
        lines = {
            "{name}, listen to me",
            "They're cutting our comms at the end of the day",
            "You need to decide now.. please, we need you",
        },
        again = {
            "{name}, the clock is running",
            "Comms die tonight, I need an answer, {name}",
        },
        opts = {
            { id = "yes", label = "All right, I'll be there", leaf = "accept_pressed", tone = "important", anchor = true },
            { id = "why", label = "Why are you so desperate", to = "desperate", once = true },
            { id = "midnight", label = "Give me until midnight", leaf = "delay_midnight" },
            { id = "no", label = "No, take me off your list", to = "refuse1" },
        },
    },
    desperate = {
        who = "off",
        lines = {
            "Because when the comms go, the line closes with 'em",
            "I'm not supposed to tell you that",
        },
        opts = {
            { id = "yes", label = "Then I'll be there", leaf = "accept_pressed", tone = "important" },
            { id = "trap", label = "That sounds like a trap", to = "trap" },
            { id = "back", label = "Let me think again", to = "think", anchor = true },
        },
    },
    trap = {
        who = "op",
        lines = {
            "A trap needs bait",
            "You are one hungry survivor, we would not burn a helicopter on that",
        },
        opts = {
            { id = "fair", label = "Fair, I'll be there", leaf = "accept_pressed", tone = "important" },
            { id = "still", label = "Still no", to = "refuse1", anchor = true },
        },
    },
    bargain = {
        who = "off",
        lines = {
            "Ruiz here, I'll give it to you straight",
        },
        again = {
            "Anything else, {name}",
        },
        opts = {
            { id = "people", label = "Can my people come", to = "comp", gate = { companions = 1 } },
            { id = "offer", label = "What do you offer", to = "b_offer", once = true },
            { id = "knox", label = "What about Knox and the quarantine", to = "b_knox", once = true },
            { id = "who", label = "Who are you really", to = "b_who", once = true },
            { id = "done", label = "All right, I've heard enough", to = "decide", anchor = true },
        },
    },
    b_offer = {
        who = "off",
        lines = {
            "A bed, food, a doctor and a wall that holds",
            "A safe zone behind the quarantine line, nobody asks about your past",
        },
        alt = {
            { gate = { repMax = -350 }, lines = { "A place to hide and a clean slate, I leave your file where it is" } },
        },
        opts = {
            { id = "back", label = "Go on", to = "bargain", anchor = true },
        },
    },
    b_knox = {
        who = "off",
        lines = {
            "Knox is lost outside the cordon, we hold what we hold",
            "The quarantine line doesn't move for anyone, not you, not me",
        },
        opts = {
            { id = "back", label = "I see", to = "bargain", anchor = true },
        },
    },
    b_who = {
        who = "off",
        lines = {
            "Captain Ruiz, third relief, I lost my unit in the first month",
            "I'm what's left of the people you wanted to hear from",
        },
        opts = {
            { id = "back", label = "Sorry to hear it", to = "bargain", anchor = true },
        },
    },
    decide = {
        who = "off",
        lines = {
            "That's all I got, {name}",
            "Yes or no",
        },
        opts = {
            { id = "yes", label = "I'll be there", to = "accept1", tone = "important", anchor = true },
            { id = "think", label = "I'll think about it", to = "think" },
            { id = "no", label = "No", to = "refuse1" },
            { id = "insult", label = "Fuck you military scum", to = "defy1", tone = "risky", impact = "Everyone on the channel hears it" },
        },
    },
    refuse1 = {
        who = "off",
        lines = {
            "I'll ask once more.. you sure?",
            "A seat with your name on it, roof of the {place}, {time}, {days} days",
        },
        opts = {
            { id = "sure", label = "I'm sure, forget me", leaf = "refuse_final" },
            { id = "whyme", label = "Why me", to = "why_me", once = true },
            { id = "come", label = "Wait, I'll come", to = "accept1", tone = "important", anchor = true },
        },
    },
    why_me = {
        who = "off",
        lines = {
            "Because you're still alive, after all this time",
            "We need people who know how to stay that way",
        },
        alt = {
            { gate = { repMin = 350 }, lines = { "Because people follow you, we want that on our side of the line" } },
        },
        opts = {
            { id = "back", label = "Say that again", to = "refuse1", anchor = true },
            { id = "still", label = "Still no", leaf = "refuse_final" },
        },
    },
    defy1 = {
        who = "op",
        lines = {
            "Say again, survivor",
            "You are on an open channel, everyone is hearing you",
        },
        opts = {
            { id = "again", label = "You heard me, military scum", to = "defy2", tone = "risky" },
            { id = "sorry", label = "Forget it, I was angry", to = "offer", set = { apologized = true }, impact = "Command lets it slide this once", anchor = true },
            { id = "loud", label = "Say it louder, let Knox hear", leaf = "defy_open", tone = "risky", impact = "Raiders and survivors will remember" },
            { id = "ambush", label = "Send your bird, I'll wait with a rifle", leaf = "hostile_ambush", tone = "risky", gate = { perk = { "Aiming", 6 } } },
        },
    },
    defy2 = {
        who = "off",
        lines = {
            "That's ENOUGH",
            "This is Captain Ruiz, I'm the one who has to log this",
            "Last chance to take it back",
        },
        opts = {
            { id = "log", label = "Log it", leaf = "defy_hard", tone = "risky" },
            { id = "back", label = "Fine, I take it back", to = "offer", set = { apologized = true }, anchor = true },
            { id = "shoot", label = "Come near me and I'll shoot", leaf = "hostile_threat", tone = "risky" },
        },
    },
}

Data.leaves = {
    accept_ready = {
        outcome = "accept",
        who = "op",
        lines = {
            "Copy, {name}",
            "Roof of the {place}, {time}, {days} days",
            "Hold on until the bird lands, we will see you there",
        },
    },
    accept_bring = {
        outcome = "accept",
        who = "off",
        lines = {
            "Good, travel light and eat before you climb",
            "See you on the roof, {name}, {time}, {days} days",
        },
    },
    accept_late_ok = {
        outcome = "accept",
        who = "off",
        lines = {
            "Then don't be late",
            "{minutes} minutes on the roof, then she lifts, {time}, {days} days",
        },
    },
    accept_pressed = {
        outcome = "accept",
        who = "off",
        lines = {
            "Thank you, {name}, I mean it",
            "Roof of the {place}, {time}, {days} days, keep your head down until then",
        },
    },
    accept_trusted = {
        outcome = "accept",
        who = "op",
        lines = {
            "{name}, command has your file, marked friendly",
            "Roof of the {place}, {time}, {days} days, we keep the bird warm for you",
        },
    },
    accept_map = {
        outcome = "accept",
        who = "op",
        lines = {
            "Good, you know the tower",
            "Roof, {time}, {days} days, the stairwell is yours to find",
        },
    },
    accept_tower = {
        outcome = "accept",
        who = "op",
        lines = {
            "Understood, expect company on the way up",
            "Roof of the {place}, {time}, {days} days, the bird holds {minutes} minutes",
        },
    },
    accept_alone = {
        outcome = "accept",
        who = "off",
        set = { leftCompanions = true },
        lines = {
            "Hard call, {name}, you carry that",
            "Roof of the {place}, {time}, {days} days, one seat",
        },
    },
    accept_companions = {
        outcome = "accept",
        who = "off",
        set = { companionsRequested = true },
        lines = {
            "I'll push it up the chain, no promises on seats",
            "Roof of the {place}, {time}, {days} days, bring them if they can climb",
        },
    },
    bargain_window = {
        outcome = "bargain",
        who = "off",
        set = { windowRequested = true },
        lines = {
            "I can ask for ten more minutes, can't promise",
            "Be early and it won't matter, roof, {time}, {days} days",
        },
    },
    bargain_cover = {
        outcome = "bargain",
        who = "off",
        set = { coverRequested = true },
        lines = {
            "No air cover, the tower belongs to whoever stands in it",
            "I'll mark your roof so nobody on our side fires at you, {time}, {days} days",
        },
    },
    bargain_seats = {
        outcome = "bargain",
        who = "off",
        set = { companionsRequested = true, seatsDemanded = true },
        lines = {
            "Two seats.. I'll fight for 'em",
            "Roof of the {place}, {time}, {days} days, all of you or nobody",
        },
    },
    delay_midnight = {
        outcome = "delay",
        who = "off",
        lines = {
            "Midnight is when the comms die, not a minute later",
            "I keep the line open until then, call me",
        },
    },
    refuse_final = {
        outcome = "refuse",
        who = "op",
        lines = {
            "Copy, {name}, logged as declined",
            "The band stays open, if you change your mind we will hear you",
        },
    },
    refuse_companions = {
        outcome = "refuse",
        who = "off",
        set = { refusedForCompanions = true },
        lines = {
            "Then none of you leaves.. I'm sorry, {name}",
            "The offer stands if you change your mind",
        },
    },
    refuse_distrust = {
        outcome = "refuse",
        who = "op",
        set = { distrust = true },
        lines = {
            "Understood, trust is a luxury",
            "We will call again",
        },
    },
    defy_hard = {
        outcome = "defy",
        who = "op",
        lines = {
            "Logged, {name}",
            "The whole of Knox heard that, so did we",
            "Do not expect another call soon",
        },
    },
    defy_open = {
        outcome = "defy",
        who = "op",
        set = { crowdHeard = true },
        lines = {
            "Channel logged, every listener knows your voice now",
            "We are done here",
        },
    },
    hostile_threat = {
        outcome = "hostile",
        who = "op",
        lines = {
            "A threat on an open channel is recorded, {name}",
            "Every patrol will treat you as hostile",
        },
    },
    hostile_ambush = {
        outcome = "hostile",
        who = "off",
        set = { ambushPromised = true },
        lines = {
            "A rifle on a roof is exactly what we feared",
            "If you walk out of this, you walk out as a target",
        },
    },
    silent_hangup = {
        outcome = "silent",
        who = "op",
        lines = {
            "Carrier dropped",
            "We will try again",
        },
    },
}

return Data
