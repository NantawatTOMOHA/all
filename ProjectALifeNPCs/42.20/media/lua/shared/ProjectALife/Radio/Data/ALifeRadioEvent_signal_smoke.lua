require "ProjectALife/Radio/ALifeRadioEvents"

ProjectALife.RadioEvents.add({
    id = "signal_smoke",
    experiment = "followa_radio_signal_smoke",
    title = "Signal smoke",
    weight = 7,
    minDay = 4,
    place = { kinds = { "farm", "house" }, min = 90, max = 280 },
    windowHours = 14,
    cast = {
        { key = "cal", name = "Cal Dreyer", role = "Hunter with a torn leg", sex = "m", faction = "alife_gunclub",
            profile = "k93_gunclub_02", outfit = "Hunter",
            quirk = "narrates his own injury like a nature documentary" },
    },
    props = { { item = "Base.Matches", dx = 1, dy = 0 }, { item = "Base.Rope", dx = 0, dy = 1 } },
    task = {
        summary = "A hunter named Cal Dreyer is laid up with a torn leg about {dist} steps {dir} of you, a thin smoke marks the spot",
        stages = { "Follow the smoke", "Talk to Cal" },
    },
    nodes = {
        call = {
            lines = {
                { who = "cal", text = "Cal Dreyer here, fell through a rotten porch chasing a deer, which I'd like to point out I did not get" },
                { who = "cal", text = "Leg's opened up and I can't stand on it, I lit a smoky fire so you can find me, about {dist} steps {dir} of you" },
                { who = "cal", text = "Bring a bandage and something to clean it with and I'll owe you a venison dinner I may never cook" },
            },
            ask = { who = "cal", text = "Anybody there? Speak up, I'm losing blood but not my manners", seconds = 50 },
            onTimeout = "end:silence",
            onSilent = "wait",
            options = {
                { id = "accept", tone = "important", text = "Keep the fire going, I'm on my way",
                    say = { who = "cal", text = "Fire's going, I'll feed it my last chair, no hurry, fast hurry" }, next = "wait" },
                { id = "how", text = "How bad is it, really?", again = true,
                    say = { who = "cal", text = "Bone is where it should be, skin isn't, I've had worse at weddings" } },
                { id = "decline", text = "I can't come, sorry",
                    say = { who = "cal", text = "Understood, understood, I'll tell the deer you said hello" }, next = "end:declined" },
            },
        },
        scene = {
            lines = {
                { who = "cal", text = "There you are, the smoke worked, I'm a genius with a tragic leg" },
                { who = "cal", text = "I need a bandage on this and something to clean it, in that order or the other order" },
            },
            ask = { who = "cal", text = "What have you got for me?", seconds = 60 },
            onTimeout = "end:walked",
            options = {
                { id = "dress", tone = "important", text = "Hold still, I'll clean it and wrap it",
                    cost = { { "Base.Bandage", 1 }, { "Base.Disinfectant", 1 } },
                    lack = { who = "cal", text = "That's the idea but you're short a bandage or something to clean with" },
                    say = { who = "cal", text = "Ow, ow, thank you, ow, this is the most alive I've felt all week" }, next = "end:dressed" },
                { id = "wrap", text = "I only have a bandage, it will have to do",
                    cost = { { "Base.Bandage", 1 } },
                    lack = { who = "cal", text = "You don't have one on you, friend" },
                    say = { who = "cal", text = "Better than nothing, and I'm good at nothing" }, next = "end:wrapped" },
                { id = "gun", tone = "risky", text = "Nice rifle, I'll take it off your hands",
                    say = { who = "cal", text = "You'll take it off my cold hands, and they're getting colder, so decide" }, next = "end:robbed" },
                { id = "leave", text = "I can't help after all",
                    say = { who = "cal", text = "Fine, fine, tell the smoke I'm still here" }, next = "end:walked" },
            },
        },
    },
    outcomes = {
        dressed = { text = "You cleaned and wrapped Cal Dreyer's leg", rep = "treated_wounded", memory = "dressed", sooner = 12,
            give = { { "Base.Bullets44", 4 }, { "Base.Matches", 1 } },
            say = { who = "cal", text = "Take the shells, I'll find deer without them, and thank you, you hear me, thank you" } },
        wrapped = { text = "You wrapped Cal Dreyer's leg with what you had", rep = "census_answer", memory = "wrapped",
            say = { who = "cal", text = "It'll hold till morning, I owe you one" } },
        robbed = { text = "You tried to take Cal Dreyer's rifle", memory = "robbed", provoke = true,
            say = { who = "cal", text = "I never forget a face and I've got a lot of time to practice" } },
        walked = { text = "You left Cal Dreyer by his fire", memory = "walked" },
        declined = { text = "You told Cal you could not come", memory = "declined" },
        silence = { text = "Cal's call went unanswered", memory = "silent" },
        expired = { text = "Only the ashes of Cal's fire were left", memory = "late" },
    },
    rumor = {
        { outcome = "dressed", text = "a hunter with a torn leg is walking again because someone followed his smoke and brought a bandage" },
        { outcome = "wrapped", text = "a hunter got his leg wrapped by a stranger who followed his smoke" },
        { outcome = "robbed", text = "a stranger tried to take a hunter's rifle while he lay hurt by his own fire" },
    },
    callbacks = {
        { from = "night_clinic", outcome = "treated", lines = {
            { who = "cal", text = "There's a doctor on the band at night, I'd hold my tongue about my leg until daylight" },
        } },
    },
    memory = {
        { who = "cal", text = "Cal Dreyer again, the leg held, the pride did not" },
    },
    reminder = {
        { who = "cal", text = "Smoke is thin now, I'm out of chairs" },
    },
})
