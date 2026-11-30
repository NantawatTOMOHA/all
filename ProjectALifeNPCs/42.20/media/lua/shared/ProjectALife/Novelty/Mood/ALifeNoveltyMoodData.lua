require "ProjectALife/Novelty/Core/ALifeNoveltyCore"

ProjectALife = ProjectALife or {}

ProjectALife.NoveltyData.mood = {
    numbers = {
        chance = 0.7,
        listenTiles = 14,
        repeatHours = 6,
        hotAbove = 30,
        coldBelow = 2,
        nightFrom = 21,
        dawnFrom = 5,
        dawnTo = 7,
        recent = 4,
    },
    priority = { "storm", "snow", "rain", "fog", "hot", "cold", "night", "dawn" },
    lines = {
        rain = {
            "Rain again. At least it washes the smell off",
            "Cover. Now. Not worth getting soaked for",
            "Hear that on the roof? I missed that sound",
            "Wet socks, wet rifle, wet mood",
            "Gutters are working, grab a bucket",
            "Rain covers our noise. Also theirs",
        },
        storm = {
            "That thunder covers a lot of noise. Good night to move",
            "Lightning hit something big, you saw that",
            "Nobody goes out in this",
            "Storm like this, even the dead stay down",
        },
        fog = {
            "Can't see ten steps. They can't see us either",
            "Keep talking so I know you're there",
            "Hate fog. Everything looks like a person",
        },
        snow = {
            "Snow. Tracks everywhere, ours too",
            "Put something dry on, you're turning blue",
            "First snow and nobody is moving much",
        },
        hot = {
            "Hot as hell, drink something",
            "Sweat through my shirt already",
            "Bodies go bad faster in this. Stay upwind",
        },
        cold = {
            "Fingers don't work in this cold",
            "Frost on every window this morning",
            "Cold like this finds every hole in your coat",
        },
        night = {
            "Dark soon. Keep the fire low",
            "Night shift. Eyes open",
            "Quiet tonight. Too quiet maybe",
        },
        dawn = {
            "Made it to morning again",
            "Sun's coming up. Another one survived",
            "Coffee would be great right now, just saying",
        },
    },
}
