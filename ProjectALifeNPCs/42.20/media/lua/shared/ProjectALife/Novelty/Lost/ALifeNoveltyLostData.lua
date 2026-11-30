require "ProjectALife/Novelty/Core/ALifeNoveltyCore"

ProjectALife = ProjectALife or {}

ProjectALife.NoveltyData.lost = {
    numbers = {
        minTier = 2,
        offerEveryHours = 36,
        expireDays = 6,
        listenTiles = 10,
        spotMin = 30,
        spotMax = 70,
        handTiles = 3.5,
        walkEvery = 120,
        chance = 0.5,
        deed = "finished_job",
    },
    tiers = { friendly = 2, allied = 3 },
    things = {
        { type = "Base.Necklace_DogTag", thing = "dog tags" },
        { type = "Base.Locket", thing = "locket" },
        { type = "Base.Photo", thing = "photo" },
        { type = "Base.Toolbox", thing = "toolbox" },
        { type = "Base.Notebook", thing = "notebook" },
    },
    itemName = "{name}'s {thing}",
    ask = {
        "I lost my {thing} {where}. Can't sleep without it",
        "You look like you can walk. I dropped my {thing} {where}. It matters to me",
        "My {thing} is out there {where}. Find it and I owe you",
    },
    thanks = {
        "That's it. That's the one. Thank you",
        "You found it. I thought it was gone",
        "I won't forget this",
    },
    reward = {
        { "Base.Bandage", 2 }, { "Base.TinnedBeans", 2 }, { "Base.Disinfectant", 1 }, { "Base.Battery", 2 },
        { "Base.Chocolate", 1 },
    },
    rewardRolls = 2,
    cards = {
        offer = "Lost and found",
        offerText = "{name} lost their {thing}: {where}",
        done = "Returned",
        doneText = "{name} has their {thing} back",
        label = "REQUEST",
    },
}
