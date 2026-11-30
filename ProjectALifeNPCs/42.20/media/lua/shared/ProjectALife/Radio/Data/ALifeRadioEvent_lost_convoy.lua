require "ProjectALife/Radio/ALifeRadioEvents"

ProjectALife.RadioEvents.add({
    id = "lost_convoy",
    title = "Convoy in the ditch",
    weight = 7,
    minDay = 4,
    kit = "carCrash",
    place = { kinds = { "road" }, min = 120, max = 320 },
    windowHours = 12,
    cast = {
        { key = "dale", name = "Dale Whitcomb", role = "Guard sergeant, wounded", sex = "m", faction = "alife_guard_remnants",
            profile = "k93_guard_remnants_02", outfit = "ArmyCamoGreen",
            quirk = "salutes whoever is nearest, then apologises for it" },
    },
    props = { { item = "Base.Notebook", dx = 1, dy = 1 } },
    task = {
        summary = "Sergeant Whitcomb is down with a bad leg beside a wrecked convoy {dist} steps {dir} of you",
        stages = { "Find the wrecked convoy", "Talk to Whitcomb" },
    },
    nodes = {
        call = {
            lines = {
                { who = "dale", text = "Any station, any station, Sergeant Dale Whitcomb, Kentucky Guard, 149th" },
                { who = "dale", text = "I've got a hole in my leg and two trucks in a ditch about {dist} steps {dir} of you" },
                { who = "dale", text = "One of them is still sealed, I'm not allowed to say what's in it, I'm also not allowed to bleed out, doing badly at both" },
            },
            ask = { who = "dale", text = "Can you copy? Say again, can you copy?", seconds = 45 },
            onTimeout = "end:silence",
            onSilent = "wait",
            options = {
                { id = "accept", tone = "important", text = "Hold on, I'm coming with bandages",
                    say = { who = "dale", text = "Copy that, civilian, I'll hold the ditch" }, next = "wait" },
                { id = "more", text = "What's in the sealed truck?", again = true,
                    say = { who = "dale", text = "Orders say sealed, my leg says medicine, my gut says crates of something heavy" } },
                { id = "deserter", text = "You a deserter?", again = true,
                    say = { who = "dale", text = "I'm a man in a ditch, you pick the word" } },
                { id = "decline", tone = "risky", text = "Sounds like a problem for the army",
                    say = { who = "dale", text = "The army left an hour after the ditch did, copy, out" }, next = "end:declined" },
            },
        },
        scene = {
            lines = {
                { who = "dale", text = "Easy, easy, I've got a rifle but I can't stand up to use it" },
                { who = "dale", text = "Sorry, sir, ma'am, whoever you are, it's the leg talking" },
            },
            ask = { who = "dale", text = "Can you do anything about this leg?", seconds = 60 },
            onTimeout = "end:walked",
            options = {
                { id = "patch", tone = "important", text = "Let me look at that leg",
                    say = { who = "dale", text = "Tight as you can, I've had worse, I think" }, next = "end:patched" },
                { id = "truck", tone = "risky", text = "Forget the leg, open the truck",
                    say = { who = "dale", text = "That's not what the sealed means, but you've got the hands" }, next = "end:looted" },
                { id = "manifest", text = "Give me the manifest and I'll tell people where you are",
                    say = { who = "dale", text = "In the cab, notebook, I'd be grateful, I'd also be gone" }, next = "end:manifest" },
                { id = "leave", text = "I can't help you, I'm sorry",
                    say = { who = "dale", text = "No, I understand, I wouldn't either" }, next = "end:walked" },
            },
        },
    },
    outcomes = {
        patched = { text = "You patched Sergeant Whitcomb's leg", rep = "treated_wounded", memory = "patched",
            give = { { "Base.Bullets9mm", 2 }, { "Base.Notebook", 1 } },
            say = { who = "dale", text = "Take the notebook, it has the route, and the name of the man who left us" } },
        manifest = { text = "You took the convoy manifest and left Whitcomb where he lay", memory = "manifest",
            give = { { "Base.Notebook", 1 } },
            say = { who = "dale", text = "Tell someone with a radio the road still has a sergeant on it" } },
        looted = { text = "You went through the sealed truck while Whitcomb watched", memory = "looted", provoke = true,
            give = { { "Base.ShotgunShells", 1 } },
            say = { who = "dale", text = "Someone will count what's missing, I'd like it not to be me" } },
        walked = { text = "You left Sergeant Whitcomb in the ditch", memory = "walked" },
        declined = { text = "You told the sergeant it was an army problem", memory = "declined" },
        silence = { text = "The sergeant's call went unanswered", memory = "silent" },
        expired = { text = "The convoy was empty when you finally got there", memory = "late" },
    },
    memory = {
        { who = "dale", text = "Whitcomb again, the leg and I are on speaking terms now" },
    },
    reminder = {
        { who = "dale", text = "Still here, still bleeding politely" },
    },
})
