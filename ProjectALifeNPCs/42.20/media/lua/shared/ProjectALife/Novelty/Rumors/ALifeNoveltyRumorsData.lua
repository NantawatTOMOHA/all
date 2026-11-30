require "ProjectALife/Novelty/Core/ALifeNoveltyCore"

ProjectALife = ProjectALife or {}

ProjectALife.NoveltyData.rumors = {
    numbers = {
        hearAfterHours = 4,
        speedTilesPerHour = 6,
        maxReach = 600,
        expireDays = 8,
        coolHours = 5,
        listenTiles = 12,
        told = 8,
        cap = 14,
        chance = 0.8,
        moodStep = 0.25,
    },
    lines = {
        kill_other = {
            "Folks say one of that crew went down {where}.. nobody saw who",
            "Those people lost somebody {where} this week, a stranger did it, they say",
            "Somebody put one of their runners in the ground {where}, keep your head down around them",
        },
        kill_same = {
            "One of ours dropped {where}. If you saw anything, now is the time",
            "We lost a man {where}. Quiet job, no warning, they say a stranger",
        },
        raid = {
            "A crew hit a house {where}, took EVERYTHING",
            "Heard shooting {where}.. that was them, I'd bet on it",
            "Those people are organized now, raids, not scavenging",
        },
        returned = {
            "Somebody carried a dead man's tags home {where}. People still do that",
            "Heard a stranger brought {name} their lost things back {where}. Good people exist",
        },
    },
    cards = { title = "Word on the road", label = "RUMOR" },
}
