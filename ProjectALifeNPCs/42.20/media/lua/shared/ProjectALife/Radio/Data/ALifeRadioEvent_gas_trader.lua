require "ProjectALife/Radio/ALifeRadioEvents"

ProjectALife.RadioEvents.add({
    id = "gas_trader",
    title = "Mobile trader",
    weight = 9,
    minDay = 3,
    liar = 0.4,
    place = { kinds = { "gas", "road" }, min = 80, max = 300 },
    windowHours = 10,
    cast = {
        { key = "harlan", name = "Harlan Voss", role = "Mobile trader", sex = "m", faction = "alife_truckstop",
            profile = "k93_truckstop_02", outfit = "Trader",
            quirk = "never says a price twice and never says it first" },
        { key = "doyle", name = "Doyle", role = "Trunk minder", sex = "m", faction = "alife_truckstop",
            profile = "k93_truckstop_03", outfit = "Trucker", weapon = "Base.Shotgun",
            quirk = "chews a toothpick and only talks when Harlan taps the hood" },
    },
    props = { { item = "Base.Matchbox", dx = 1, dy = 1 } },
    task = {
        summary = "Harlan Voss is selling out of a car trunk {dist} steps {dir} of you",
        stages = { "Get to Harlan's pitch", "Talk to Harlan" },
    },
    nodes = {
        call = {
            lines = {
                { who = "harlan", text = "Break break, this is Harlan Voss, mobile trading, anyone with ears" },
                { who = "harlan", text = "I'm parked about {dist} steps {dir} of you, trunk full of things you need" },
                { who = "harlan", text = "Bullets, batteries, bandages, no questions, I like doing business in daylight" },
            },
            truth = {
                { who = "harlan", text = "Bring a friend if you want, I like witnesses, they keep me honest" },
            },
            lie = {
                { who = "harlan", text = "Come alone and come straight up the road where I can see you, I'm packing up soon" },
            },
            ask = { who = "harlan", text = "So, are we doing business or am I talking to static?", seconds = 45 },
            onTimeout = "end:silence",
            onSilent = "wait",
            options = {
                { id = "accept", tone = "important", text = "I'll come by",
                    say = { who = "harlan", text = "Smart, mind the pumps, the left one leaks" }, next = "wait" },
                { id = "more", text = "What are you selling, exactly?", again = true,
                    say = { who = "harlan", text = "Nine mil, shells, a few batteries, a first aid kit I'm not proud of" } },
                { id = "threat", tone = "risky", text = "Whatever you have, you're sharing it",
                    say = { who = "harlan", text = "Wrong channel, friend, I've got a minder and a shotgun, think it over" }, next = "end:threatened" },
                { id = "decline", text = "Not interested",
                    say = { who = "harlan", text = "Suit yourself, the road's long and I'm still here" }, next = "end:declined" },
            },
        },
        scene = {
            truth = {
                { who = "harlan", text = "Right on time, I like you already, don't make me regret it" },
                { who = "doyle", text = "Hm" },
            },
            lie = {
                { who = "harlan", text = "Closer, closer, that's it, nice and slow, no sudden anything" },
                { who = "doyle", text = "Bag on the ground, friend" },
            },
            ask = { who = "harlan", text = "Well? What's it going to be", seconds = 60 },
            onTimeout = "end:walked",
            options = {
                { id = "trade", when = "truth", tone = "important", text = "Show me what you've got",
                    say = { who = "harlan", text = "Two bandages and a box of nine mil, call it fair and don't tell anyone how fair" }, next = "end:traded" },
                { id = "haggle", when = "truth", tone = "risky", text = "That's robbery, cut it in half",
                    say = { who = "harlan", text = "Half? Doyle, did you hear that? Half" }, next = "end:insulted" },
                { id = "leave_t", when = "truth", text = "Maybe next time",
                    say = { who = "harlan", text = "There's always a next time, that's the whole job" }, next = "end:walked" },
                { id = "drop", when = "lie", tone = "risky", text = "Alright, the bag's on the ground",
                    say = { who = "harlan", text = "Good, good, now the other one too" }, next = "end:robbed" },
                { id = "bluff", when = "lie", tone = "important", text = "Back off, my friends are in the trees",
                    say = { who = "harlan", text = "Friends, huh? Doyle, count the trees" }, next = "end:ambush" },
                { id = "walk", when = "lie", text = "Something's off, I'm leaving",
                    say = { who = "doyle", text = "No, you're not" }, next = "end:ambush" },
            },
        },
    },
    outcomes = {
        traded = { text = "You did a fair deal with Harlan Voss", rep = "fair_trade", memory = "traded",
            give = { { "Base.Bandage", 2 }, { "Base.Bullets9mm", 1 } },
            say = { who = "harlan", text = "Pleasure, tell your friends the road still has a store" } },
        insulted = { text = "You insulted Harlan Voss over the price", memory = "insulted",
            say = { who = "harlan", text = "Cheap and loud, that's two things I can't sell" } },
        walked = { text = "You left Harlan's pitch with nothing", memory = "walked" },
        robbed = { text = "Harlan Voss lightened your bag", memory = "robbed", provoke = true, turn = true,
            say = { who = "harlan", text = "No hard feelings, it's just business with a different font" } },
        ambush = { text = "Harlan's deal was rigged and it went loud", memory = "ambushed", provoke = true, turn = true },
        threatened = { text = "You threatened a trader on an open channel", memory = "threatened", provoke = true },
        declined = { text = "You turned the trader down", memory = "declined" },
        silence = { text = "The trader got nothing but static", memory = "silent" },
        expired = { text = "Harlan Voss packed up before you got there", memory = "late" },
    },
    memory = {
        { who = "harlan", text = "Harlan Voss again, remember the pumps? Left one still leaks" },
    },
    reminder = {
        { who = "harlan", text = "Light's going soon, I won't wait around" },
    },
})
