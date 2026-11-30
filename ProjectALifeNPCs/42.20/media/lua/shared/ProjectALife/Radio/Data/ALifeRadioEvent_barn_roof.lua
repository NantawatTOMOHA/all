require "ProjectALife/Radio/ALifeRadioEvents"

ProjectALife.RadioEvents.add({
    id = "barn_roof",
    experiment = "followa_radio_barn_roof",
    title = "Barn roof",
    weight = 6,
    minDay = 5,
    place = { kinds = { "farm" }, min = 110, max = 300 },
    windowHours = 8,
    cast = {
        { key = "piper", name = "Piper Lund", role = "Farm hand on the roof", sex = "f", faction = "alife_stockyard",
            profile = "k93_stockyard_04", outfit = "Farmer",
            quirk = "whispers everything, even when shouting would be safer" },
        { key = "wes", name = "Wes Lund", role = "Her little brother", sex = "m", faction = "alife_stockyard",
            profile = "k93_stockyard_03", outfit = "Student",
            quirk = "keeps asking if the quiet is over yet" },
    },
    props = { { item = "Base.Rope", dx = 1, dy = 0 }, { item = "Base.Notebook", dx = 0, dy = 1 } },
    task = {
        summary = "Piper and Wes Lund are stuck on a barn roof with the dead all around it, about {dist} steps {dir} of you",
        stages = { "Get to the barn", "Get the Lunds off the roof" },
    },
    nodes = {
        call = {
            lines = {
                { who = "piper", text = "Anyone, anyone, please, I found Dad's radio in the loft and I'm whispering because they can hear me" },
                { who = "piper", text = "My brother and I are on the barn roof, about {dist} steps {dir} of you, there must be a dozen of them down in the yard" },
                { who = "piper", text = "We can't climb down and the ladder is under them, please say you heard this" },
            },
            ask = { who = "piper", text = "Can you hear me? Please say something quietly", seconds = 50 },
            onTimeout = "end:silence",
            onSilent = "wait",
            options = {
                { id = "accept", tone = "important", text = "Hold on, I'm coming for you",
                    say = { who = "piper", text = "Okay, okay, we'll be quiet, Wes is holding my sleeve, please hurry" }, next = "wait" },
                { id = "advice", text = "Stay low and don't make a sound", again = true,
                    say = { who = "piper", text = "Staying flat, the shingles are cold, nobody is moving" } },
                { id = "decline", text = "I can't make it, sorry",
                    say = { who = "piper", text = "Oh, okay, that's okay, we'll think of something" }, next = "end:declined" },
            },
        },
        scene = {
            horde = { count = 12, radius = 16 },
            lines = {
                { who = "wes", text = "Is it over? Is the quiet over?" },
                { who = "piper", text = "Don't shout, there are so many, the ladder is right under them" },
            },
            ask = { who = "piper", text = "What do we do? Tell us what to do", seconds = 60 },
            onTimeout = "end:stuck",
            options = {
                { id = "lure", tone = "important", text = "I'll draw them off, come down when you hear the noise", lure = true,
                    say = { who = "piper", text = "Okay, Wes, on my count, one more breath, go" }, next = "end:drawn" },
                { id = "quiet", text = "Come down the back, I'll cover the corner",
                    say = { who = "piper", text = "The back is the hay door, we can swing from there, Wes, hold the rope" }, next = "end:sneaked" },
                { id = "shoot", tone = "risky", text = "Stay put, I'm clearing the yard",
                    say = { who = "piper", text = "Please not loud, please not loud" }, next = "end:loud" },
                { id = "leave", text = "Too many, I'm leaving",
                    say = { who = "wes", text = "Wait, no, please" }, next = "end:abandoned" },
            },
        },
    },
    outcomes = {
        drawn = { text = "You pulled the dead off the yard and the Lunds got down", rep = "finished_job", memory = "drawn", tip = true,
            sooner = 24, give = { { "Base.Corn", 3 }, { "Base.Apple", 2 } },
            say = { who = "piper", text = "Dad said watch the east road, somebody was glassing the farms from the ridge, take care of yourself" } },
        sneaked = { text = "The Lunds slipped down the hay door behind you", rep = "census_answer", memory = "sneaked",
            give = { { "Base.Apple", 2 } },
            say = { who = "wes", text = "We did it, we did it quietly, can I tell people" } },
        loud = { text = "You shot the yard clear and the whole valley heard", memory = "loud",
            say = { who = "piper", text = "Thank you, thank you, but they heard that for miles" } },
        abandoned = { text = "You left the Lunds on the roof", memory = "abandoned" },
        stuck = { text = "The Lunds waited on the roof and you said nothing", memory = "stuck" },
        declined = { text = "You told Piper you could not come", memory = "declined" },
        silence = { text = "Piper's whisper went unanswered", memory = "silent" },
        expired = { text = "The barn roof was empty when you got there", memory = "late" },
    },
    rumor = {
        { outcome = "drawn", text = "a farm girl and her little brother got off a barn roof because somebody drew a whole yard of dead away" },
        { outcome = "sneaked", text = "two kids came down a hay door quiet as mice on the say so of a voice on the band" },
        { outcome = "loud", text = "a shooter cleared a barn yard and every dead thing for a mile turned that way after" },
        { outcome = "abandoned", text = "two kids sat on a barn roof all night while the one who heard them walked off" },
    },
    callbacks = {
        { from = "dead_air", outcome = "powered", lines = {
            { who = "piper", text = "Is that you from Orrin's band, he said a voice walks to people, he was right" },
        } },
    },
    memory = {
        { who = "piper", text = "It's Piper again, the roof was bad, this is worse, but I whispered anyway" },
    },
    reminder = {
        { who = "piper", text = "Still up here, Wes asked me to say please again" },
    },
})
