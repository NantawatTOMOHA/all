require "ProjectALife/Eggs/ALifeEggRegistry"

ProjectALife.EggRegistry.add({
    id = "matching_shirts",
    title = "Matching Shirts",
    weight = 5,
    rarity = "rare",
    flags = { cooldownHours = 168 },
    conditions = {
        hours = { from = 10, to = 17 },
        weather = { "clear", "cloudy" },
        area = { "road", "open", "town" },
        player = { "foot" },
        minDaysSurvived = 2,
        maxZombiesNear = 2,
        noCombat = true,
        notInBase = true,
    },
    site = { minDist = 30, maxDist = 60, ground = "any", los = "any" },
    actors = {
        { key = "left", faction = "civilian", outfit = "Gaudy", role = "line", dx = -2, dy = 0 },
        { key = "middle", faction = "civilian", outfit = "Gaudy", role = "line", dx = 0, dy = 0 },
        { key = "right", faction = "civilian", outfit = "Gaudy", role = "line", dx = 2, dy = 0 },
    },
    script = {
        start = "line",
        states = {
            line = {
                act = "stand",
                near = { tiles = 6, to = "scatter" },
                shot = "scatter",
                lost = "scatter",
                unseen = { seconds = 120, to = "gone" },
                after = { seconds = 1200, to = "gone" },
            },
            scatter = { act = "flee", say = "scatter", after = { seconds = 14, to = "gone" } },
            gone = { act = "vanish" },
        },
    },
    lines = {
        scatter = { "not the shirts", "split up, split up", "nobody saw us in a line" },
    },
    lifetimeMinutes = 25,
    farTiles = 120,
})
