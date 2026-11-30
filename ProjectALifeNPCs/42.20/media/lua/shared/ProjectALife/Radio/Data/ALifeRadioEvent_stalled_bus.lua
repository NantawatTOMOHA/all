require "ProjectALife/Radio/ALifeRadioEvents"

ProjectALife.RadioEvents.add({
    id = "stalled_bus",
    experiment = "followa_radio_stalled_bus",
    title = "Last bus",
    weight = 7,
    minDay = 3,
    kit = "brokenCar",
    place = { kinds = { "road" }, min = 100, max = 300 },
    windowHours = 12,
    cast = {
        { key = "greta", name = "Greta Halloran", role = "Teacher with a busload of kids", sex = "f", faction = "alife_schoolhouse",
            profile = "k93_schoolhouse_02", outfit = "Teacher",
            quirk = "counts heads out loud every time anything happens" },
        { key = "amos", name = "Amos Pike", role = "Bus driver", sex = "m", faction = "alife_truckstop",
            profile = "k93_truckstop_03", outfit = "Trucker",
            quirk = "talks to the bus like it can hear him" },
    },
    props = { { item = "Base.Notebook", dx = 1, dy = 1 } },
    task = {
        summary = "Greta Halloran and Amos Pike have a stalled school bus about {dist} steps {dir} of you",
        stages = { "Find the stalled bus", "Talk to Greta" },
    },
    nodes = {
        call = {
            lines = {
                { who = "greta", text = "This is Greta Halloran, the Dunmore school bus, if anyone is out there please answer" },
                { who = "greta", text = "Amos says the engine is flooded or dead or both, we're about {dist} steps {dir} of you, on the road" },
                { who = "greta", text = "Fourteen kids and me, nine, ten, I keep counting, I'm sorry, I count when I'm scared" },
            },
            ask = { who = "greta", text = "Did you copy? Are you near the road?", seconds = 50 },
            onTimeout = "end:silence",
            onSilent = "wait",
            options = {
                { id = "accept", tone = "important", text = "Hang tight, I'll bring tools",
                    say = { who = "amos", text = "A wrench and a screwdriver and she'll run, I swear on her mirrors" }, next = "wait" },
                { id = "ask", text = "Is anyone hurt?", again = true,
                    say = { who = "greta", text = "Scrapes and a sprained wrist, nothing worse, they're being brave, mostly" } },
                { id = "decline", text = "I can't get there",
                    say = { who = "greta", text = "I understand, I do, we'll try the walk" }, next = "end:declined" },
            },
        },
        scene = {
            lines = {
                { who = "amos", text = "You're real, you're actually real, kids, look, a real person" },
                { who = "greta", text = "Eleven, twelve, thirteen, fourteen, everyone is here, thank you for coming" },
            },
            ask = { who = "amos", text = "Got a wrench for her? She needs a wrench and a screwdriver", seconds = 60 },
            onTimeout = "end:walked",
            options = {
                { id = "wrench", tone = "important", text = "Here, take the wrench and the screwdriver",
                    cost = { { "Base.Wrench", 1 }, { "Base.Screwdriver", 1 } },
                    lack = { who = "amos", text = "That's not in your hands yet, I need both, the wrench and the screwdriver" },
                    say = { who = "amos", text = "Hear her cough, there she goes, she's alive, good girl" }, next = "end:fixed" },
                { id = "escort", text = "Come with me, I'll walk you to a safe place",
                    say = { who = "greta", text = "The kids can walk, they've walked worse, line up, line up" }, next = "end:escorted" },
                { id = "supplies", text = "I can spare some food for the kids",
                    cost = { { "Base.Apple", 2 } },
                    lack = { who = "greta", text = "You're kind, but I don't see it in your hands" },
                    say = { who = "greta", text = "Look at that, apples, everybody say thank you" }, next = "end:fed" },
                { id = "leave", text = "I can't help, sorry",
                    say = { who = "greta", text = "Of course, of course, thank you for coming" }, next = "end:walked" },
            },
        },
    },
    outcomes = {
        fixed = { text = "You gave Amos the tools and the school bus started", rep = "finished_job", memory = "fixed", sooner = 12,
            give = { { "Base.Pop", 2 }, { "Base.Map", 1 } },
            say = { who = "amos", text = "Take the road atlas, I have three, and tell the road we said thank you" } },
        escorted = { text = "You walked the schoolchildren off the road", rep = "census_answer", memory = "escorted",
            say = { who = "greta", text = "Fourteen, fourteen, all fourteen, thank you" } },
        fed = { text = "You fed the children on the stalled bus", rep = "census_answer", memory = "fed",
            say = { who = "greta", text = "They'll remember the apples, honestly they will" } },
        walked = { text = "You left the school bus where it stood", memory = "walked" },
        declined = { text = "You told Greta you could not reach the bus", memory = "declined" },
        silence = { text = "Greta's count went unanswered", memory = "silent" },
        expired = { text = "The school bus was empty when you got there", memory = "late" },
    },
    rumor = {
        { outcome = "fixed", text = "a school bus got its engine started on the Dunmore road because somebody brought a wrench" },
        { outcome = "escorted", text = "a teacher walked fourteen kids off a stalled bus behind a stranger from the radio" },
        { outcome = "fed", text = "somebody left apples with a busload of schoolkids on the road" },
    },
    callbacks = {
        { from = "lost_convoy", outcome = "patched", lines = {
            { who = "amos", text = "Heard there was a sergeant in a ditch who got patched up by a stranger, hope the stranger is you" },
        } },
    },
    memory = {
        { who = "greta", text = "Greta again, the bus is still here, we are still counting" },
    },
    reminder = {
        { who = "amos", text = "Bus is still dead, kids are still hopeful" },
    },
})
