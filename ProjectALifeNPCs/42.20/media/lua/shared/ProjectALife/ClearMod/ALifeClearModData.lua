ProjectALife = ProjectALife or {}

local Data = {}
ProjectALife.ClearModData = Data

Data.profileOrder = { "off", "walker", "clearer" }

Data.profiles = {
    off = { travel = false, clear = false, silent = false },
    walker = { travel = true, clear = false, silent = true },
    clearer = { travel = true, clear = true, silent = true },
}

Data.factions = {}

Data.travel = {
    avoidRadius = 6,
    hardRadius = 2.5,
    hardPenalty = 400,
    weight = 30,
    lookAhead = 28,
    sampleStep = 1.5,
    offsets = { 4, -4, 8, -8, 13, -13 },
    detourGain = 0.12,
    detourFloor = 6,
    blockedCost = 140,
    maxNear = 60,
    waitMs = 2500,
    waitLimit = 3,
    planMs = 1200,
    contactTiles = 1.6,
    shortLeg = 6,
    gunMemoMs = 500,
    corneredGuns = 2,
}

Data.clear = {
    stageTiles = 9,
    entranceTiles = 8,
    engageTiles = 10,
    floorSlack = 1.5,
    beatMs = 500,
    confirmBeats = 3,
    assembleMs = 12000,
    legMs = 9000,
    roomDwellMs = 5000,
    timeoutMs = 240000,
    stuckMs = 15000,
    stuckTiles = 0.8,
    sweepReach = 2.5,
    emptySweepRooms = 2,
    corneredGuns = 0,
    retreatMs = 10000,
    coverGap = 3.5,
    coverWaitMs = 6000,
    useStack = true,
    stackMinMembers = 3,
    stackWaitMs = 20000,
    hordeRadius = 16,
    retreatRatio = 4,
    minStrength = 1,
    woundedHealth = 0.4,
    woundedWeight = 0.4,
    noMeleeWeight = 0.3,
    refuseMs = 900000,
    clearedHours = 24,
    clearedCap = 160,
    preferRadius = 40,
    maxJobs = 24,
    jobIdleMs = 60000,
}

Data.offline = {
    markChance = 1,
    housesPerMark = 1,
}

return Data
