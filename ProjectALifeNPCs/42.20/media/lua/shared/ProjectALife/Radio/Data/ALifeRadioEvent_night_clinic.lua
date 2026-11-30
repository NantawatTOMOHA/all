require "ProjectALife/Radio/ALifeRadioEvents"

ProjectALife.RadioEvents.add({
    id = "night_clinic",
    title = "Night clinic",
    weight = 8,
    minDay = 4,
    place = { kinds = { "medical", "house" }, min = 90, max = 300 },
    windowHours = 12,
    cast = {
        { key = "ingrid", name = "Ingrid Solheim", role = "Emergency doctor", sex = "f", faction = "alife_hospital",
            profile = "k93_hospital_08", outfit = "Doctor",
            quirk = "names every injury in Latin first, then apologises and says it in English" },
    },
    props = { { item = "Base.Bandage", dx = 1, dy = 0 }, { item = "Base.Candle", dx = 0, dy = 1 } },
    task = {
        summary = "Doctor Ingrid Solheim needs antibiotics for her patients. Her clinic is about {dist} steps {dir} of you",
        stages = { "Get to the clinic", "Talk to Doctor Solheim" },
    },
    nodes = {
        call = {
            lines = {
                { who = "ingrid", text = "This is Doctor Ingrid Solheim, I have six patients and a fridge that has stopped being a fridge" },
                { who = "ingrid", text = "Sepsis, fractura, febris, that's infection, a break and a fever, forgive me, I'm tired" },
                { who = "ingrid", text = "I'm out of antibiotics, I'm about {dist} steps {dir} of you, if you have a bottle, I can pay you in kind" },
            },
            ask = { who = "ingrid", text = "Is there a human on this frequency?", seconds = 45 },
            onTimeout = "end:silence",
            onSilent = "wait",
            options = {
                { id = "accept", tone = "important", text = "I'll bring what I can find",
                    say = { who = "ingrid", text = "Thank you, thank you, ring the bell by the side door, the front is a bad idea" }, next = "wait" },
                { id = "what", text = "What exactly do you need?", again = true,
                    say = { who = "ingrid", text = "Antibiotics first, then anything for pain, then a good night's sleep that nobody can sell me" } },
                { id = "price", tone = "risky", text = "What's it worth to you?",
                    say = { who = "ingrid", text = "A kit, a proper kit, and my gratitude, in that order" }, next = "wait" },
                { id = "decline", text = "I have nothing to spare",
                    say = { who = "ingrid", text = "Then I'll find another way, I always do, even when I shouldn't" }, next = "end:declined" },
            },
        },
        scene = {
            lines = {
                { who = "ingrid", text = "You made it, you actually made it, sit, no, stand, I don't know, hello" },
                { who = "ingrid", text = "Tell me you've got antibiotics, I'll weep, professionally" },
            },
            ask = { who = "ingrid", text = "What did you bring me?", seconds = 60 },
            onTimeout = "end:walked",
            options = {
                { id = "meds", tone = "important", text = "Here, antibiotics",
                    cost = { { "Base.Antibiotics", 1 } }, lack = { who = "ingrid", text = "You don't actually have any, do you? It's okay, I'm used to hope" },
                    say = { who = "ingrid", text = "Ex malo bonum, out of bad comes good, take the kit, you've earned it" }, next = "end:treated" },
                { id = "pills", text = "Painkillers, will that do?",
                    cost = { { "Base.Pills", 1 } }, lack = { who = "ingrid", text = "You mean the idea of painkillers, I assume, because your pockets say otherwise" },
                    say = { who = "ingrid", text = "It'll do for tonight, and tonight is all I'm planning" }, next = "end:eased" },
                { id = "help", text = "I can't bring anything, but I can hold a lamp",
                    say = { who = "ingrid", text = "Hold it steady, don't look, look if you must" }, next = "end:lamp" },
                { id = "steal", tone = "risky", text = "Hand over the supplies, I'll tell you if you need them",
                    say = { who = "ingrid", text = "Over my dead body, which is on the list for tonight" }, next = "end:refused" },
            },
        },
    },
    outcomes = {
        treated = { text = "You brought Doctor Solheim her antibiotics", rep = "treated_wounded", memory = "treated",
            give = { { "Base.FirstAidKit", 1 }, { "Base.Bandage", 2 } },
            say = { who = "ingrid", text = "Go carefully, and when you bleed, come here first" } },
        eased = { text = "You gave Doctor Solheim your painkillers", rep = "census_answer", memory = "eased",
            give = { { "Base.Bandage", 1 } },
            say = { who = "ingrid", text = "Dolor is a bad word in any language, thank you" } },
        lamp = { text = "You held the lamp while Doctor Solheim worked", rep = "census_answer", memory = "lamp",
            say = { who = "ingrid", text = "Steady hands, you should do this for a living" } },
        refused = { text = "You tried to take medicine from a doctor", memory = "refused", provoke = true },
        walked = { text = "You left the clinic empty handed", memory = "walked" },
        declined = { text = "You told Doctor Solheim you had no medicine", memory = "declined" },
        silence = { text = "Doctor Solheim's call went unanswered", memory = "silent" },
        expired = { text = "The clinic was quiet when you got there", memory = "late" },
    },
    callbacks = {
        { from = "dead_air", outcome = "powered", lines = {
            { who = "ingrid", text = "A man with a green door told me a stranger brings batteries, is that you?" },
        } },
    },
    memory = {
        { who = "ingrid", text = "Doctor Solheim again, the fridge is still not a fridge" },
    },
    reminder = {
        { who = "ingrid", text = "Febris is climbing, I won't wait much longer" },
    },
})
