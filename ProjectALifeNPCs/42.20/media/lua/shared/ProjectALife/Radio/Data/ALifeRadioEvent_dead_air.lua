require "ProjectALife/Radio/ALifeRadioEvents"

ProjectALife.RadioEvents.add({
    id = "dead_air",
    title = "Dead air",
    weight = 8,
    minDay = 3,
    place = { kinds = { "house" }, min = 100, max = 320 },
    windowHours = 16,
    cast = {
        { key = "orrin", name = "Orrin Fitch", role = "Ham operator", sex = "m", faction = "alife_radio_station",
            profile = "k93_radio_station_05", outfit = "IT",
            quirk = "signs off every sentence with his call sign and reads old log entries aloud for company" },
    },
    props = { { item = "Base.Notebook", dx = 1, dy = 0 }, { item = "Base.Battery", dx = 0, dy = 1 } },
    task = {
        summary = "A ham operator named Orrin Fitch wants batteries. His house is about {dist} steps {dir} of you",
        stages = { "Get to Orrin's house", "Talk to Orrin" },
    },
    nodes = {
        call = {
            lines = {
                { who = "orrin", text = "CQ, CQ, CQ, this is Kilo Echo Seven, Orrin Fitch, is anybody home" },
                { who = "orrin", text = "Fourteen days since I heard a live voice, I counted them on the wall, Kilo Echo Seven" },
                { who = "orrin", text = "The big set is on its last battery and I'm about {dist} steps {dir} of you, if you've got spares I'll make it worth your walk" },
                { who = "orrin", text = "I hear things on this band nobody else is listening to, Kilo Echo Seven" },
            },
            ask = { who = "orrin", text = "Say something, anything, I'll even take the weather", seconds = 50 },
            onTimeout = "end:silence",
            onSilent = "wait",
            options = {
                { id = "accept", tone = "important", text = "I'll bring batteries",
                    say = { who = "orrin", text = "Bless the batteries, Kilo Echo Seven, the door's the green one, knock three times" }, next = "wait" },
                { id = "tip", text = "What kind of thing do you hear?", again = true,
                    say = { who = "orrin", text = "Convoys, calls, a man who reads numbers all night, I'll tell you more in person, Kilo Echo Seven" } },
                { id = "now", tone = "risky", text = "Tell me now, I'm not walking all that way for static",
                    say = { who = "orrin", text = "Batteries first, I'm lonely, not stupid, Kilo Echo Seven" }, next = "end:pushed" },
                { id = "decline", text = "I can't spare any, sorry",
                    say = { who = "orrin", text = "That's fine, that's fine, I'll be here, I'm always here, Kilo Echo Seven" }, next = "end:declined" },
            },
        },
        scene = {
            lines = {
                { who = "orrin", text = "Is that a footstep? That's a footstep, I know a footstep when I hear one" },
                { who = "orrin", text = "Come in, come in, mind the cables, they're expensive and I'm fond of them" },
            },
            ask = { who = "orrin", text = "Did you bring anything for the big set?", seconds = 60 },
            onTimeout = "end:walked",
            options = {
                { id = "give", tone = "important", text = "Here, a battery for the big set",
                    cost = { { "Base.Battery", 1 } }, lack = { who = "orrin", text = "That's a good thought but it's not in your hand, Kilo Echo Seven" },
                    say = { who = "orrin", text = "Hear that hum? That's the sound of a man being alive, Kilo Echo Seven" }, next = "end:powered" },
                { id = "talk", text = "I just came to talk",
                    say = { who = "orrin", text = "Then sit, sit, I'll read you the log, day one, a dog barked, day two, the dog stopped" }, next = "end:company" },
                { id = "scrap", tone = "risky", text = "Give me the radio, you won't need it",
                    say = { who = "orrin", text = "That's the only thing I've got that talks back, no, no, no" }, next = "end:robbed" },
                { id = "leave", text = "Wrong house, I'm leaving",
                    say = { who = "orrin", text = "Of course, of course, Kilo Echo Seven, out" }, next = "end:walked" },
            },
        },
    },
    outcomes = {
        powered = { text = "You brought Orrin Fitch a battery and he gave you a tip", rep = "finished_job", memory = "powered",
            sooner = 24, give = { { "Base.Receiver", 1 }, { "Base.ElectronicsScrap", 2 } },
            say = { who = "orrin", text = "Whatever comes over this band next, I'll point it your way first, Kilo Echo Seven" } },
        company = { text = "You sat with Orrin and listened to the log", rep = "census_answer", memory = "company",
            sooner = 12, say = { who = "orrin", text = "That's the longest anyone has stayed, thank you, thank you" } },
        robbed = { text = "You tried to take Orrin's radio", memory = "robbed", provoke = true,
            say = { who = "orrin", text = "I'll remember the voice, I never forget a voice, Kilo Echo Seven" } },
        pushed = { text = "You pushed Orrin for his secrets", memory = "pushed" },
        walked = { text = "You left Orrin's house without a word", memory = "walked" },
        declined = { text = "You told Orrin you had no batteries", memory = "declined" },
        silence = { text = "Orrin's call went unanswered", memory = "silent" },
        expired = { text = "Orrin's house was dark when you got there", memory = "late" },
    },
    callbacks = {
        { from = "locked_in", outcome = "helped", lines = {
            { who = "orrin", text = "Nell Brannock, bless her, she told everyone on this band about the voice that walks to people" },
        } },
        { from = "gas_trader", outcome = "ambushed", lines = {
            { who = "orrin", text = "Harlan Voss is not a name to trust on any band, Kilo Echo Seven, I have it in the log" },
        } },
    },
    memory = {
        { who = "orrin", text = "Kilo Echo Seven again, Orrin, it's been a while, and I counted" },
    },
    reminder = {
        { who = "orrin", text = "Day one of waiting, still no footsteps, Kilo Echo Seven" },
    },
})
