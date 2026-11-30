ProjectALife = ProjectALife or {}

if ProjectALife.FiestaData ~= nil then return ProjectALife.FiestaData end

local Data = {}
ProjectALife.FiestaData = Data

Data.stateKey = "fiesta"
Data.tag = "fiesta"
Data.shift = { x = 0, y = 0 }

Data.factionNames = {
    Bone_Raiders = "alife_bone_raiders",
    Convoy_Predators = "alife_convoy_predators",
    ["Delta_Force_-_Isolated_Team"] = "alife_delta_detachment",
    Iron_Orchard_Raiders = "alife_iron_orchard",
}

Data.scenario = {
    "P1 place mg_nest dir=S x=12740 y=1604 z=0 faction=Bone_Raiders note=",
    "S2 spawn faction=Bone_Raiders faction_id=alife_bone_raiders count=3 role=none stance=hostile behaviour=hold x=12743 y=1604 z=0 note=",
    "S3 spawn faction=Bone_Raiders faction_id=alife_bone_raiders count=3 role=none stance=hostile behaviour=hold x=12783 y=1627 z=0 note=",
    "S4 spawn faction=Blackglass faction_id=alife_blackglass count=3 role=none stance=hostile behaviour=hold x=12776 y=1627 z=0 note=",
    "S5 spawn faction=Bone_Raiders faction_id=alife_bone_raiders count=6 role=gunner stance=hostile behaviour=roam x=12754 y=1620 z=0 note=",
    "S6 spawn faction=Guard faction_id=alife_guard count=5 role=none stance=hostile behaviour=roam x=12750 y=1639 z=0 note=",
    "P7 place sniper_nest dir=N x=12759 y=1668 z=3 faction=Convoy_Predators note=",
    "P8 place sniper_nest dir=N x=12773 y=1668 z=3 faction=Convoy_Predators note=",
    "S9 spawn faction=Delta_Force_-_Isolated_Team faction_id=alife_delta_detachment count=6 role=gunner stance=hostile behaviour=hunt x=12796 y=1673 z=0 note=",
    "S10 spawn faction=Ironhorse faction_id=alife_ironhorse count=3 role=none stance=hostile behaviour=roam x=12714 y=1626 z=0 note=",
    "P11 place barricade dir=N x=12766 y=1694 z=0 faction=Delta_Force_-_Isolated_Team length=5 note=",
    "S12 spawn faction=Iron_Orchard_Raiders faction_id=alife_iron_orchard count=5 role=none stance=hostile behaviour=patrol x=12769 y=1694 z=0 note=",
    "S13 spawn faction=Prison_Predators faction_id=alife_prison_predators count=8 role=none stance=hostile behaviour=hunt x=12725 y=1670 z=0 note=",
    "P14 place barricade dir=N x=12758 y=1655 z=0 faction=Iron_Orchard_Raiders length=9 note=",
    "P15 place barricade dir=N x=12718 y=1655 z=0 faction=Iron_Orchard_Raiders length=5 note=",
    "P16 place barricade dir=E x=12739 y=1662 z=0 faction=Iron_Orchard_Raiders length=5 note=",
    "P17 place sniper_nest dir=S x=12770 y=1704 z=3 faction=Iron_Orchard_Raiders note=",
    "P18 place sniper_nest dir=W x=12770 y=1715 z=3 faction=Iron_Orchard_Raiders note=",
    "P19 place mg_nest dir=N x=12821 y=1683 z=2 faction=Iron_Orchard_Raiders note=",
}

Data.gotoSpot = { x = 12760, y = 1600, z = 0 }

Data.n = {
    triggerRange = 160,
    sequenceRange = 60,
    sequenceDelayS = 15,
    armStages = { extraction = true },
    checkMs = 1000,
    activeMs = 120,
    batchEveryMs = 1500,
    batchSpawns = 1,
    batchPlaces = 2,
    queueMargin = 6,
    npcCap = 64,
    retryMs = 4000,
    maxTries = 30,
    tailS = 20,
    retirePerStep = 6,
    buildSpeed = 2.5,
}

Data.zclear = {
    margin = 15,
    minRadius = 60,
    range = 170,
    firstSlice = 600,
    firstCap = 60,
    firstEveryMs = 250,
    slice = 200,
    cap = 24,
    everyMs = 2000,
}

Data.street = {
    from = { x = 12700, y = 1651 },
    to = { x = 12840, y = 1651 },
    towerMargin = 6,
    gateTiles = 40,
    maxPlayerZ = 2,
    speedScale = 0.45,
    heightM = 22,
    wingOffset = 7,
    wingDelayS = 2.5,
    casualty = 2,
    hitShare = 0.45,
    hitLast = 0.9,
    hitSound = "PALWorldWarExplosions",
    gunSounds = { "PALWireGauSummer", "PALWireM240Burst", "PALWireGauYuma", "PALWireM240Door" },
    gunEveryMs = 700,
    gunBurstMin = 2,
    gunBurstMax = 4,
    gunGapMs = 220,
    noiseRadius = 60,
    noiseVolume = 70,
}

Data.fleet = {
    profile = "blackhawk",
    heightM = 32,
    wingHeightM = 30,
    speedMs = 14,
    from = 40,
    minFrom = 16,
    centreShare = 0.55,
    minAhead = 18,
    maxAhead = 50,
    wingDelayS = 2,
    wingOffset = 13,
    spawnSearch = 10,
}

Data.crash = {
    profile = "blackhawk",
    gapS = 7,
    heightM = 26,
    speedMs = 12,
    from = 34,
    minFrom = 16,
    tolerance = 4,
    safeTiles = 24,
    maxFlightS = 70,
    pollMs = 250,
    smokeEveryMs = 1500,
    smokeMax = 6,
    target = { x = 12766, y = 1650 },
    search = 14,
    candidates = { { 0, 0 }, { 10, 4 }, { -10, -4 }, { 4, -12 }, { -4, 12 } },
    aftershocks = 3,
    aftershockGapS = 1.6,
}

Data.fire = {
    buildings = 5,
    startAfterS = 4,
    everyS = 6,
    untilS = 240,
    radius = 60,
    minRadius = 6,
    tries = 24,
    playerSafe = 35,
    padSafe = 22,
    max = 24,
    reserve = 12,
    ttlMs = 300000,
    energy = 260,
    life = 900,
    smokeEnergy = 160,
    smokeLife = 1200,
    topLevel = 10,
    pad = { x = 12772, y = 1627 },
}

Data.blast = {
    count = 7,
    firstS = 3,
    minGapS = 5,
    maxGapS = 13,
    radius = 55,
    playerSafe = 18,
    noiseRadius = 90,
    noiseVolume = 90,
    smoke = true,
    sounds = { "PALWorldArtillery1", "PALWorldArtillery2", "PALWorldArtillery3", "PALWorldWarExplosions", "PipeBombExplode" },
}

Data.guns = {
    startRange = 110,
    stopRange = 150,
    afterDoneS = 90,
    totalS = 900,
    everyMs = 650,
    burstMin = 1,
    burstMax = 3,
    gapMs = 320,
    perSecondMax = 3,
    noiseEveryMs = 4000,
    noiseRadius = 70,
    noiseVolume = 60,
    hearTiles = 110,
    weightMg = 3,
    weightSniper = 2,
    weightCrew = 1,
    mg = { "M16Shoot", "M14Shoot", "M16Shoot" },
    sniper = { "SniperRifleShoot", "MSR788Shoot" },
    crew = { "M14Shoot", "JS2000ShotgunShoot", "M16Shoot" },
}

return Data
