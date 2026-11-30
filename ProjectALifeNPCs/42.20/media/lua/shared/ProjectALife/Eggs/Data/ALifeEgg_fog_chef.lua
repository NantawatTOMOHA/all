require "ProjectALife/Eggs/ALifeEggRegistry"

ProjectALife.EggRegistry.add({
    id = "fog_chef",
    title = "The Fog Chef",
    weight = 3,
    rarity = "mythic",
    flags = { oncePerWorld = true },
    conditions = {
        weather = { "fog", "rain" },
        area = { "road", "open", "outdoors" },
        player = { "foot" },
        minDaysSurvived = 3,
        maxZombiesNear = 1,
        noCombat = true,
        notInBase = true,
    },
    site = { minDist = 25, maxDist = 45, ground = "any", los = "visible" },
    actors = {
        { key = "chef", faction = "civilian", outfit = "Chef", role = "cook" },
    },
    props = {
        { item = "Base.Pot", dx = 1, dy = 0 },
    },
    script = {
        start = "stir",
        states = {
            stir = {
                act = "stand",
                near = { tiles = 9, to = "bow" },
                shot = "gone",
                lost = "gone",
                unseen = { seconds = 45, to = "gone" },
                after = { seconds = 600, to = "gone" },
            },
            bow = { act = "wave", say = "soup", after = { seconds = 6, to = "gone" } },
            gone = { act = "vanish" },
        },
    },
    lines = {
        soup = { "the soup is almost ready", "come back when the fog lifts", "only the fog gets a bowl tonight" },
    },
    lifetimeMinutes = 15,
    farTiles = 120,
})
