require "ProjectALife/Radio/ALifeRadioEvents"

ProjectALife.RadioEvents.add({
    id = "quiet_choir",
    title = "The quiet choir",
    weight = 6,
    minDay = 5,
    place = { kinds = { "house", "farm" }, min = 90, max = 260 },
    windowHours = 9,
    cast = {
        { key = "wren", name = "Sister Wren", role = "Leads the singing", sex = "f", faction = "alife_church_volunteers",
            profile = "k93_church_volunteers_04", outfit = "Cultist",
            quirk = "speaks in counting rhymes and never raises her voice, even when she should" },
        { key = "ansel", name = "Brother Ansel", role = "Keeps the door", sex = "m", faction = "alife_church_volunteers",
            profile = "k93_church_volunteers_06", outfit = "Cultist",
            quirk = "finishes Wren's sentences a second too early and never blinks while he does it" },
    },
    props = { { item = "Base.Candle", dx = 1, dy = 0 }, { item = "Base.Candle", dx = -1, dy = 0 }, { item = "Base.Candle", dx = 0, dy = 1 } },
    task = {
        summary = "A choir is humming along to your radio. Their house is about {dist} steps {dir} of you",
        stages = { "Find the house with the lit lamps", "Speak to Sister Wren" },
    },
    nodes = {
        call = {
            lines = {
                { who = "wren", text = "One for the quiet, two for the hush, three for the one who is listening" },
                { who = "wren", text = "We can hear your radio hum, it's such a lovely hum, we're about {dist} steps {dir} of it" },
                { who = "ansel", text = "She means the house with the porch, the lamps are lit, they've been lit a while" },
                { who = "wren", text = "Four for the door, five for the floor, six for the one who is coming" },
            },
            ask = { who = "wren", text = "Are you humming? Hum back, please", seconds = 45 },
            onTimeout = "end:silence",
            onSilent = "wait",
            options = {
                { id = "listen", tone = "important", text = "I'm listening",
                    say = { who = "wren", text = "We know, we always know, the door's open, it's been open since you first tuned in" }, next = "wait" },
                { id = "who", text = "Who are you people?", again = true,
                    say = { who = "ansel", text = "A choir, a small one, there used to be more, there will be" } },
                { id = "hum", text = "Mmm, mmm, mmm",
                    say = { who = "wren", text = "Ahh, there you are, there you are, come sit" }, next = "wait" },
                { id = "trace", tone = "risky", text = "I'm tracing this call",
                    say = { who = "ansel", text = "We're all traced here, friend, every one of us" }, next = "end:threatened" },
            },
        },
        scene = {
            lines = {
                { who = "wren", text = "There you are, we left the door open and you came in by the window of the road" },
                { who = "ansel", text = "Nobody ever arrives, they only return" },
            },
            ask = { who = "wren", text = "Will you sit with us a while? It's only a song", seconds = 60 },
            onTimeout = "end:chased",
            options = {
                { id = "sit", tone = "important", text = "Alright, I'll sit",
                    say = { who = "wren", text = "Hush now, hush, we'll turn the radio down, there, isn't that nicer" }, next = "end:sat" },
                { id = "ask", text = "What's the song about?", again = true,
                    say = { who = "ansel", text = "About whoever is listening, it has a new verse every time" } },
                { id = "door", text = "I'm only passing, I'll go",
                    say = { who = "wren", text = "Nobody leaves, they only return" }, next = "end:chased" },
                { id = "burn", tone = "risky", text = "Put the candles out, all of them",
                    say = { who = "ansel", text = "That's the one thing we can't allow" }, next = "end:chased" },
            },
        },
    },
    outcomes = {
        sat = { text = "You sat with the choir until the singing stopped", memory = "sat",
            give = { { "Base.Candle", 3 } },
            say = { who = "wren", text = "You can go now, you came in loud and you're leaving quiet, take the candles" } },
        chased = { text = "The choir would not let you leave quietly", memory = "chased", turn = true,
            say = { who = "wren", text = "Six for the one who is leaving, seven for the one who stays" } },
        threatened = { text = "You told the choir you were tracing them", memory = "traced" },
        declined = { text = "You stopped listening to the choir", memory = "declined" },
        silence = { text = "The humming faded without an answer", memory = "silent" },
        expired = { text = "The lamps were out when you got to the house", memory = "late" },
    },
    memory = {
        { who = "wren", text = "You're back, we kept the verse for you, it's almost finished" },
    },
    reminder = {
        { who = "wren", text = "Seven for the heaven, eight for the wait, nine for the one who is late" },
    },
})
