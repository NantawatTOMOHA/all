require "ProjectALife/Radio/ALifeRadioEvents"

ProjectALife.RadioEvents.add({
    id = "night_courier",
    experiment = "followa_radio_night_courier",
    title = "Night courier",
    weight = 6,
    minDay = 6,
    place = { kinds = { "warehouse" }, min = 100, max = 320 },
    windowHours = 12,
    cast = {
        { key = "ines", name = "Ines Moreau", role = "Courier waiting for a light", sex = "f", faction = "alife_lineworkers",
            profile = "k93_lineworkers_03", outfit = "Postal",
            quirk = "never says what is in the parcel and never lets go of it" },
    },
    props = { { item = "Base.Notebook", dx = 1, dy = 0 }, { item = "Base.Pen", dx = 0, dy = 1 } },
    task = {
        summary = "A courier named Ines Moreau is waiting in the dark of a warehouse about {dist} steps {dir} of you",
        stages = { "Get to the warehouse", "Talk to Ines" },
    },
    nodes = {
        call = {
            lines = {
                { who = "ines", text = "Ines Moreau, line crew courier, I'm in a warehouse about {dist} steps {dir} of you and my torch just died" },
                { who = "ines", text = "I have a parcel that has to reach the next town by dawn and the stairs to the loading dock are pitch black" },
                { who = "ines", text = "A light and a battery would do it, I'd pay in whatever I'm allowed to pay in" },
            },
            ask = { who = "ines", text = "Is this channel open? Say yes if it's open", seconds = 50 },
            onTimeout = "end:silence",
            onSilent = "wait",
            options = {
                { id = "accept", tone = "important", text = "Sit tight, I'll bring a light",
                    say = { who = "ines", text = "I'm in the office with the door shut, knock twice and say the weather" }, next = "wait" },
                { id = "parcel", text = "What's in the parcel?", again = true,
                    say = { who = "ines", text = "Paper, mostly, don't ask the other thing, I'm not allowed" } },
                { id = "decline", text = "I can't, sorry",
                    say = { who = "ines", text = "Understood, I'll feel my way along the wall" }, next = "end:declined" },
            },
        },
        scene = {
            lines = {
                { who = "ines", text = "Two knocks and a weather report, that's the code, you're good at this" },
                { who = "ines", text = "Dark in here, dark on the stairs, dark everywhere, I hate it" },
            },
            ask = { who = "ines", text = "Did you bring a light?", seconds = 60 },
            onTimeout = "end:walked",
            options = {
                { id = "light", tone = "important", text = "Here, a torch and a battery",
                    cost = { { "Base.HandTorch", 1 }, { "Base.Battery", 1 } },
                    lack = { who = "ines", text = "I need both a torch and a battery, you're missing one" },
                    say = { who = "ines", text = "Light, glorious light, look at the stairs, I can count them" }, next = "end:lit" },
                { id = "battery", text = "I only have a battery for yours",
                    cost = { { "Base.Battery", 1 } },
                    lack = { who = "ines", text = "That's kind, but your pockets say otherwise" },
                    say = { who = "ines", text = "That'll bring mine back to life, thank you, thank you" }, next = "end:recharged" },
                { id = "open", tone = "risky", text = "Let me see what's in that parcel",
                    say = { who = "ines", text = "No, that's the one thing nobody gets to do" }, next = "end:pushed" },
                { id = "leave", text = "Wrong warehouse, I'm leaving",
                    say = { who = "ines", text = "Understood, go quietly" }, next = "end:walked" },
            },
        },
    },
    outcomes = {
        lit = { text = "You gave Ines Moreau a torch and she reached the loading dock", rep = "finished_job", memory = "lit", sooner = 12,
            give = { { "Base.Map", 1 }, { "Base.Pen", 1 } },
            say = { who = "ines", text = "Take this map of the line routes and the pen, the pen is just a pen, the map is not" } },
        recharged = { text = "You gave Ines Moreau a fresh battery", rep = "census_answer", memory = "recharged",
            say = { who = "ines", text = "It's not much but it's enough, tell no one I got through" } },
        pushed = { text = "You pushed Ines Moreau to show you the parcel", memory = "pushed",
            say = { who = "ines", text = "I'll remember who asked" } },
        walked = { text = "You left Ines Moreau in the dark", memory = "walked" },
        declined = { text = "You told Ines you could not bring a light", memory = "declined" },
        silence = { text = "Ines's call went unanswered", memory = "silent" },
        expired = { text = "The warehouse office was empty when you got there", memory = "late" },
    },
    rumor = {
        { outcome = "lit", text = "a courier crossed a pitch black warehouse and made it out because somebody brought a torch" },
        { outcome = "recharged", text = "a courier on the line crew circuit is back on the road with a borrowed battery" },
        { outcome = "pushed", text = "a stranger leaned on a courier to open her parcel and she never forgot it" },
    },
    callbacks = {
        { from = "gas_trader", outcome = "ambushed", lines = {
            { who = "ines", text = "Harlan Voss runs bad fuel on that road, I'd go round, the long way" },
        } },
    },
    memory = {
        { who = "ines", text = "Ines Moreau again, still carrying, still in the dark" },
    },
    reminder = {
        { who = "ines", text = "Dawn's getting closer and my light isn't" },
    },
})
