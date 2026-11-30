ProjectALife = ProjectALife or {}

ProjectALife.FireAvoidData = {
    avoid = {
        margin = 1,
        cacheMs = 750,
        searchRadius = 4,
        maxCells = 81,
    },
    burn = {
        deathSeconds = 20,
    },
    pat = {
        patMs = 1000,
        holdSlackMs = 250,
        baseChance = 0.6,
        chanceStep = 0.2,
        maxPats = 3,
        fleeMs = 1500,
        fleeTiles = 5,
        maxMs = 12000,
    },
    memory = {
        flushMs = 60000,
        maxWrites = 6,
        staleGameHours = 0.5,
        msPerGameHour = 150000,
        maxAgeMs = 90000,
        grudgeMaxMs = 45000,
    },
    tactical = {
        radius = 45,
        gapMs = 3000,
        moveTiles = 6,
        holdMs = 8000,
        staleMs = 60000,
        maxMates = 8,
        arriveTiles = 6,
        sweepAt = 64,
    },
    melee = {
        rushTiles = 5,
        rushHoldMs = 2500,
        movingSpeed = 0.35,
        sampleMs = 400,
        staleMs = 3000,
        stepTiles = 0.8,
        stepEveryMs = 2600,
        stepBackMs = 700,
        stepBand = 1.1,
    },
    wounded = {
        reasons = { low_health = true, endurance_or_recent_damage = true, morale_broken = true },
        minHealth = 0.18,
        chance = 0.45,
        bucketMs = 15000,
        gunReasons = { gun_fear = true, fear = true },
        gunTiles = 7,
    },
    startFear = {
        factor = 0.6,
        rampDays = 6,
    },
}

return ProjectALife.FireAvoidData
