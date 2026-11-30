ProjectALife = ProjectALife or {}

if ProjectALife.NpcLifeData ~= nil then return ProjectALife.NpcLifeData end

local Data = {}
ProjectALife.NpcLifeData = Data

Data.timing = {
    windowMs = 600000,
    gapResetMs = 45000,
    minWalkMs = 3000,
    walkSpreadMs = 4000,
    dwellRetryMs = 5000,
    sweepMs = 30000,
    recordTtlMs = 240000,
    recordCap = 96,
    pickRetryMs = 45000,
    failBackoffMs = 30000,
    neighbourTiles = 7,
    neighbourScanMs = 4000,
    poiCacheMs = 300000,
    poiCacheCells = 16,
    poiCellTiles = 48,
}

Data.idleScale = 1.0

Data.archetypes = {
    road_runner = { idleShare = 0.25, travel = 17, scavenge = 6, rest = 3, buildings = { 1, 1 }, stageScale = 1.4, mercy = 0.5, betrayal = 0 },
    area_clearer = { idleShare = 0.36, travel = 32, scavenge = 24, rest = 17, buildings = { 2, 3 }, stageScale = 1.0, mercy = 0.5, betrayal = 0 },
    logistics_clearer = { idleShare = 0.43, travel = 24, scavenge = 20, rest = 20, buildings = { 2, 3 }, stageScale = 1.0, mercy = 0.2, betrayal = 0 },
    expedition_runner = { idleShare = 0.51, travel = 16, scavenge = 12, rest = 25, buildings = { 1, 2 }, stageScale = 0.8, mercy = 0.5, betrayal = 0, longRestMs = { 840000, 1440000 }, prepares = true },
    block_scavenger = { idleShare = 0.61, travel = 19, scavenge = 28, rest = 47, buildings = { 1, 2 }, stageScale = 0.7, sortieMs = { 180000, 360000 }, mercy = 0.5, betrayal = 0 },
    key_hunter = { idleShare = 0.42, travel = 25, scavenge = 37, rest = 14, buildings = { 2, 4 }, stageScale = 1.0, mercy = 0.5, betrayal = 0 },
    search_first = { idleShare = 0.44, travel = 26, scavenge = 33, rest = 24, buildings = { 2, 4 }, stageScale = 1.0, mercy = 0.5, betrayal = 0 },
}

Data.archetypeOrder = {
    "road_runner", "area_clearer", "logistics_clearer", "expedition_runner",
    "block_scavenger", "key_hunter", "search_first",
}

Data.archetypeDraw = {
    road_runner = 1, area_clearer = 1, logistics_clearer = 1, expedition_runner = 1,
    block_scavenger = 1, key_hunter = 1, search_first = 1,
}

Data.flatArchetype = "area_clearer"

Data.recover = {
    hurtBelow = 0.6,
    tiredBelow = 0.3,
    restMs = { 150000, 210000 },
    cooldownMs = 600000,
    checkMs = 5000,
}

Data.prepare = { enabled = false, searchMs = 5400000, travelBoost = 2 }

Data.spread = { idleShare = 0.05, minShare = 0.19, maxShare = 0.61 }

Data.stops = {
    inside = { median = 5000, p90 = 17000 },
    outside = { median = 4000, p90 = 12000 },
    minMs = 1500,
    maxMs = 30000,
}

Data.modes = {
    roam = { travel = 1, scavenge = 1, rest = 1, guard = 0, patrol = 0 },
    scavenge = { travel = 1, scavenge = 0.5, rest = 1, guard = 0, patrol = 0 },
    patrol = { travel = 0.2, scavenge = 0.2, rest = 0.6, guard = 14, patrol = 28 },
}

Data.purposes = {
    scavenge = {
        sessionMaxMs = 600000, bodyStepsMax = 6, cooldownMs = 60000,
        visit = { median = 61000, p90 = 221000, minMs = 15000, maxMs = 480000 },
    },
    rest = {
        ms = { 150000, 210000 }, indoorsRadius = 30, outdoorMs = { 60000, 120000 },
        cooldownMs = 240000, walkMs = 120000, longChance = 0.2,
    },
    guard = { ms = { 50000, 150000 } },
    patrol = { ms = { 90000, 240000 } },
    travel = {
        minTiles = 35, poiRadius = 110, legTiles = 30, legSpread = 10, arriveTiles = 6,
        stepMs = 90000, msPerTile = 2600, subLeg = { 5, 10 }, restMs = { 8000, 20000 }, longRestEvery = 3, loadedTries = 4,
        categories = { guns = 3, police = 2, medical = 2, warehouse = 2, fire = 1 },
        homeReturnTiles = 45, visitedCap = 12, afterArrival = { "scavenge", "rest" }, afterCamp = { "rest" },
    },
}

Data.idleKinds = {
    stand = { weight = 4, skew = true },
    look = { weight = 4, skew = true },
    smoke = { weight = 0.5, ms = { 10000, 25000 }, pose = "smoke" },
    talk = { weight = 1.5, ms = { 6000, 14000 }, needs = "neighbour", gestures = { "yes", "shrug", "thumbs_up", "no" } },
    sit = { weight = 1, ms = { 20000, 60000 }, pose = "sit_ground", restOnly = true },
}

Data.idleGuard = { look = 5, stand = 3, smoke = 0, talk = 2, sit = 0 }

Data.choice = {
    lureGroup = 8,
    kiteGroup = 4,
    cacheMs = 1500,
}

return Data
