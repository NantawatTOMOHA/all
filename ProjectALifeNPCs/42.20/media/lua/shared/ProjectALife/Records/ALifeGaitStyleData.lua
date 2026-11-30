ProjectALife = ProjectALife or {}

ProjectALife.GaitStyleData = {
    settings = {
        holdMs = 6000,
        releaseMs = 6000,
        woundWindowMs = 90000,
        sprintMinMs = 3000,
        tiredAfterSprintMs = 20000,
        exhaustedMs = 8000,
        hurtBelow = 0.65,
        sweepStepMs = 250,
    },
    blocs = {
        law = "law", military = "mil", elite = "mil",
        crime = "crim", raider = "crim", gang = "crim",
        civilian = "civ", family = "civ", worker = "civ",
        rescue = "survivor", survivor = "survivor",
    },
    kinds = { law = true, mil = true, survivor = true, neutral = true },
    tiredKinds = {},
    priority = { hurt = 4, scared = 3, tired = 1 },
    armedOk = { tired = true },
    parts = { torso = "gut", arm = "arm" },
}

return ProjectALife.GaitStyleData
