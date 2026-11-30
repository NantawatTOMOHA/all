require "ProjectALife/Novelty/Core/ALifeNoveltyCore"

ProjectALife = ProjectALife or {}

ProjectALife.NoveltyData.memorials = {
    numbers = {
        cap = 30,
        approachTiles = 6,
        friendTiles = 25,
        friendChance = 0.9,
        expireDays = 60,
        walkEvery = 120,
    },
    markers = { "Base.Necklace_DogTag", "Base.Candle" },
    cause = {
        zombie = {
            "Taken by the dead, day {day}",
            "The ground is scraped flat. Day {day}",
            "Day {day}. The dead got there first",
        },
        person = {
            "Shot down, day {day}. Nobody buried more than this",
            "A person did this, day {day}",
        },
        other = {
            "Went down here, day {day}",
            "Day {day}. Tag and a candle",
        },
    },
    friend = "Left by {friend}",
    alone = "Nobody stayed to say anything",
    cries = {
        "No no no",
        "Not him",
        "Stay with me",
        "Damn it, not like this",
        "We were so close",
        "I'll carry the tag",
    },
    tagName = "{name}'s dog tag",
    card = { label = "GRAVE" },
}
