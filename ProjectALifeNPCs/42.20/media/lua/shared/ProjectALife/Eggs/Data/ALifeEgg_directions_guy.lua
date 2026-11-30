require "ProjectALife/Eggs/ALifeEggRegistry"

ProjectALife.EggRegistry.add({
    id = "directions_guy",
    title = "The Directions Guy",
    weight = 9,
    rarity = "common",
    flags = { cooldownHours = 96 },
    conditions = {
        hours = { from = 8, to = 20 },
        weather = { "clear", "cloudy", "rain" },
        area = { "road", "town" },
        player = { "foot", "car" },
        maxZombiesNear = 2,
        noCombat = true,
        notInBase = true,
    },
    site = { minDist = 25, maxDist = 60, ground = "road", los = "any" },
    actors = {
        { key = "asker", faction = "civilian", outfit = "Tourist", role = "asker" },
    },
    script = {
        start = "wander",
        states = {
            wander = {
                act = "wander",
                radius = 8,
                near = { tiles = 10, to = "ask" },
                shot = "gone",
                lost = "gone",
                unseen = { seconds = 120, to = "gone" },
                after = { seconds = 1200, to = "gone" },
            },
            ask = {
                act = "face",
                say = "ask",
                talk = "thanks",
                far = { tiles = 26, to = "wander" },
                shot = "gone",
                lost = "gone",
                after = { seconds = 150, to = "leave" },
            },
            thanks = { act = "wave", say = "thanks", after = { seconds = 8, to = "leave" } },
            leave = { act = "flee", after = { seconds = 15, to = "gone" } },
            gone = { act = "vanish" },
        },
    },
    lines = {
        ask = {
            "excuse me, is the Pinewood Plaza mall still this way",
            "I swear the mall was right here last week",
            "do you know how to get to the mall, my map says it is on this street",
        },
        thanks = { "you are a lifesaver, I will keep looking", "right, I will try the next street" },
    },
    lifetimeMinutes = 25,
    farTiles = 120,
})
