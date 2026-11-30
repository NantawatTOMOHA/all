require "ProjectALife/Eggs/ALifeEggRegistry"

ProjectALife.EggRegistry.add({
    id = "cone_collector",
    title = "The Traffic Cone Collector",
    weight = 8,
    rarity = "common",
    flags = { cooldownHours = 96 },
    conditions = {
        hours = { from = 9, to = 18 },
        area = { "outdoors", "road", "town" },
        player = { "foot" },
        maxZombiesNear = 2,
        noCombat = true,
        notInBase = true,
    },
    site = { minDist = 25, maxDist = 55, ground = "any", los = "any" },
    actors = {
        { key = "collector", faction = "worker", outfit = "ConstructionWorker", role = "collector" },
    },
    props = {
        { item = "Base.Mov_RoadCone", dx = -1, dy = 1 },
        { item = "Base.Mov_RoadCone", dx = 0, dy = 2 },
        { item = "Base.Mov_RoadCone", dx = 1, dy = 1 },
        { item = "Base.Mov_RoadCone", dx = 2, dy = 2 },
    },
    loot = {
        { item = "Base.Mov_RoadCone", count = 1 },
    },
    script = {
        start = "stand",
        states = {
            stand = {
                act = "stand",
                near = { tiles = 7, to = "greet" },
                talk = "gift",
                shot = "gone",
                lost = "gone",
                unseen = { seconds = 120, to = "gone" },
                after = { seconds = 1500, to = "gone" },
            },
            greet = {
                act = "face",
                say = "greet",
                talk = "gift",
                far = { tiles = 16, to = "stand" },
                shot = "gone",
                lost = "gone",
                after = { seconds = 240, to = "gone" },
            },
            gift = {
                act = "wave",
                say = "gift",
                loot = true,
                after = { seconds = 12, to = "leave" },
            },
            leave = { act = "flee", say = "bye", after = { seconds = 20, to = "gone" } },
            gone = { act = "vanish" },
        },
    },
    lines = {
        greet = { "twelve cones and not one of them is mine", "have you seen a cone anywhere", "careful, that one is spoken for" },
        gift = { "take one, you look like you need a cone", "this one is lucky, do not lose it" },
        bye = { "back to the collection then" },
    },
    lifetimeMinutes = 30,
    farTiles = 120,
})
