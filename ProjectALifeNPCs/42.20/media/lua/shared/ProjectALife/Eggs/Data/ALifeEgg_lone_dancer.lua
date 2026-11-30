require "ProjectALife/Eggs/ALifeEggRegistry"

ProjectALife.EggRegistry.add({
    id = "lone_dancer",
    title = "The Lone Dancer",
    weight = 10,
    rarity = "common",
    flags = { cooldownHours = 72 },
    conditions = {
        hours = { from = 4, to = 8 },
        weather = { "clear", "cloudy" },
        area = { "road" },
        player = { "foot" },
        minDaysSurvived = 1,
        maxZombiesNear = 3,
        noCombat = true,
        notInBase = true,
    },
    site = { minDist = 30, maxDist = 60, ground = "road", los = "any" },
    actors = {
        { key = "dancer", faction = "civilian", outfit = "Party", role = "dancer" },
    },
    props = {
        { item = "Base.RadioBlack", dx = 1, dy = 0 },
    },
    script = {
        start = "dance",
        states = {
            dance = {
                act = "dance",
                near = { tiles = 8, to = "flee" },
                shot = "flee",
                lost = "gone",
                unseen = { seconds = 90, to = "gone" },
                after = { seconds = 900, to = "gone" },
            },
            flee = { act = "flee", say = "startled", after = { seconds = 10, to = "gone" } },
            gone = { act = "vanish" },
        },
    },
    lines = {
        startled = { "oh no no no", "sorry sorry I was just leaving", "you were not supposed to see that" },
    },
    lifetimeMinutes = 25,
    farTiles = 120,
})
