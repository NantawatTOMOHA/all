ProjectALife = ProjectALife or {}

if ProjectALife.EndingData ~= nil then return ProjectALife.EndingData end

local Data = {}
ProjectALife.EndingData = Data

Data.numbers = {
    day = 365,
    airEveryMinutes = 30,
    cardEveryAirs = 4,
    flybyEveryMinutes = 90,
    flybyMaxLive = 1,
    leadDays = 3,
    landHour = 14,
    callHour = 18,
    callWindowHours = 6,
    callRepeatDays = 1,
    stayMinutes = 30,
    minStayMinutes = 8,
    waitMoreMinutes = 20,
    askSeconds = 100,
    reofferSeconds = 25,
    spawnRange = 130,
    padBuildRange = 90,
    padTries = 40,
    padRetryMs = 500,
    boardRadius = 7,
    boardAnyFloor = true,
    approachTiles = 46,
    approachHeightM = 24,
    approachSpeedMs = 22,
    descendMs = 3,
    liftMs = 4,
    cruiseHeightM = 15,
    turnRate = 0.9,
    cutSeconds = 163,
    maxSpeedMs = 36,
    followShift = 3,
    fadeMs = 1200,
    titleMs = 5200,
    slideMs = 4200,
    keepPlaying = true,
    retryCap = 0,
}

Data.fx = {
    everyMs = 600,
    realFire = true,
    flamesMax = 36,
    smokeMax = 28,
    perStep = 4,
    tries = 14,
    ahead = 40,
    side = 26,
    stride = 5,
    topLevel = 7,
    ttlMs = 9000,
    fireEnergy = 100,
    fireLife = 450,
    smokeEnergy = 60,
    smokeLife = 500,
    safeRadius = 80,
    fightEveryMs = 4500,
    fightAhead = 55,
    fightSide = 22,
    zombiesPerFight = 2,
    corpsesPerFight = 2,
    zombiesCap = 40,
    corpsesCap = 60,
    bloodPerCorpse = 6,
    soundEveryMs = 5500,
    outfits = { "Police", "ArmyCamoGreen", "Fireman", "Doctor" },
    cues = { "PALWorldArtillery1", "PALWorldArtillery2", "PALWorldArtillery3", "PALWorldWarExplosions", "PALWorldShootout", "ALifeHeli_Explosion" },
    gunCues = { "PALWorldShootout", "PALWorldShootout2" },
}

Data.padOld = {
    id = "louisville_hospital",
    label = "Louisville hospital",
    x = 14523, y = 4320, z = 4,
    size = 9,
    heading = 0,
    floor = "floors_exterior_street_01_17",
    lightRadius = 9,
    lightOffsets = { { -4, -4 }, { 4, -4 }, { -4, 4 }, { 4, 4 } },
    arrive = { dx = -6, dy = 0, z = 0 },
    visit = { dx = -12, dy = 0, z = 0 },
}

Data.pads = {
    louisville_general = {
        id = "louisville_general",
        label = "Louisville General Hospital",
        x = 12958, y = 2026, z = 3,
        size = 9,
        heading = 0,
        floor = "floors_exterior_street_01_17",
        lightRadius = 9,
        lightOffsets = { { -4, -4 }, { 4, -4 }, { -4, 4 }, { 4, 4 } },
        arrive = { dx = -6, dy = 0, z = 3 },
        visit = { dx = -8, dy = 0, z = 3 },
    },
}

Data.pads.louisville_helipad = {
    id = "louisville_helipad",
    label = "Oris Tower",
    x = 12772, y = 1627, z = 22,
    size = 5,
    real = true,
    heading = 0,
    landHeading = -math.pi / 2,
    floor = "floors_exterior_street_01_17",
    lightRadius = 9,
    lightOffsets = { { -3, -3 }, { 3, -3 }, { -3, 3 }, { 3, 3 } },
    arrive = { dx = -4, dy = 0, z = 22 },
    visit = { dx = -4, dy = 0, z = 22 },
}

Data.padId = "louisville_helipad"
Data.pad = Data.pads[Data.padId]

Data.n2 = {
    maxSpeedMs = 42,
    model = "uh1",
    flySpeedMs = 20,
    approachAbove = 24,
    liftAbove = 8,
    descentSeconds = 24,
    cutOutMs = 600,
    cutHoldMs = 600,
    cutInMs = 600,
    cutHoldMaxMs = 2500,
    paceMin = 0.25,
    paceLook = 24,
    paceEveryMs = 250,
    paceStallMs = 3000,
    seat = 2,
    boardRadius = 12,
    cameraLagUpdates = 15,
    cameraUps = 60,
    rigTauMs = 220,
    rigSnapTiles = 30,
    rigMaxMs = 64,
    takeFadeMs = 500,
    takeHoldMs = 600,
    takeInMs = 900,
    rigReadyMs = 2500,
    rigPollMs = 250,
    barShare = 0.115,
    barInMs = 1000,
    barOutMs = 900,
    subtitleMs = 3800,
    talkSpeedMs = 8,
    talkMaxSeconds = 150,
    talkAskSeconds = 40,
    talkGapMs = 1200,
    endFadeMs = 1400,
    skidBottomM = -0.92,
    modelLiftM = 0.52,
    landMarginM = 0.02,
    skidCentreZ = 0.35,
    tileCentre = 0.5,
}

Data.route = {
    { id = "valley_station", label = "Valley Station" },
    { id = "west_point", label = "West Point" },
}

Data.route2 = {
    { id = "louisville", label = "Louisville", weight = 1.4, fromPad = true },
    { id = "west_point", label = "West Point", weight = 1 },
    { id = "riverside", label = "Riverside", weight = 1 },
    { id = "brandenburg", label = "Brandenburg", weight = 1 },
}

Data.startLabel = "Louisville"

Data.fxBig = {
    everyMs = 250,
    realFire = true,
    flamesMax = 64,
    smokeMax = 40,
    engineCap = 75,
    raiseCap = 160,
    perStep = 8,
    perTick = 3,
    chunk = 16,
    minAhead = 24,
    ahead = 96,
    side = 56,
    perChunk = 3,
    chunksPerStep = 3,
    pending = 96,
    cluster = 3,
    clusterSpread = 3,
    topLevel = 10,
    ttlMs = 12000,
    fireEnergy = 260,
    fireLife = 900,
    smokeEnergy = 160,
    smokeLife = 1200,
    lightRadius = 14,
    safeRadius = 14,
    burstMs = 30000,
    burstFactor = 2,
    surround = 36,
    trackCap = 320,
    putOutPerStep = 30,
    fightEveryMs = 3500,
    fightAhead = 60,
    fightSide = 26,
    zombiesPerFight = 2,
    corpsesPerFight = 2,
    zombiesCap = 40,
    corpsesCap = 60,
    bloodPerCorpse = 6,
    soundEveryMs = 4000,
    outfits = { "Police", "ArmyCamoGreen", "Fireman", "Doctor" },
    cues = { "PALWorldArtillery1", "PALWorldArtillery2", "PALWorldArtillery3", "PALWorldWarExplosions", "PALWorldShootout", "ALifeHeli_Explosion" },
    gunCues = { "PALWorldShootout", "PALWorldShootout2" },
}

Data.battle = {
    everyMs = 4500,
    ahead = 60,
    side = 16,
    gap = 14,
    members = 3,
    zombies = 4,
    battlesPerLeg = 2,
    maxNpcs = 14,
    retirePerStep = 6,
    mode = "guard",
    profile = "patrol",
    pairs = {
        { a = "alife_louisville_police", b = "alife_bone_raiders" },
        { a = "alife_louisville_police", b = "alife_cinder_raiders" },
    },
}

Data.talk = {
    intro = "Look at it burn",
    outro = "Hold on, we're almost out",
    beats = {
        {
            id = "regret",
            row = "regret",
            ask = "So tell me survivor, do you regret anything",
            silent = { id = "quiet", reply = "Fair, silence is an answer too" },
            options = {
                { id = "unsaved", label = "Everyone I couldn't save", reply = "Yeah, we all keep that list, just don't read it out loud" },
                { id = "nothing", label = "Not one damn thing", reply = "Liar or saint, either way you're still breathing" },
                { id = "trust", label = "Trusting the wrong people", reply = "Trust is a bullet with your name on it, you learned that cheap" },
                { id = "stayed", label = "Staying as long as I did", reply = "Long enough to learn what it costs, welcome to the club" },
            },
        },
        {
            id = "miss",
            row = "miss",
            ask = "Anything you're gonna miss down there",
            silent = { id = "quiet", reply = "Yeah, me neither" },
            options = {
                { id = "mornings", label = "The quiet mornings", reply = "Quiet was the first thing they took, keep the memory" },
                { id = "buried", label = "The people I buried", reply = "They got the easy part, you carry them now" },
                { id = "nothing", label = "Nothing, let it burn", reply = "Cold, I like it, cold keeps you alive" },
                { id = "bed", label = "A hot meal and a real bed", reply = "Ha, aim low, I respect it" },
            },
        },
        {
            id = "worth",
            row = "worth",
            ask = "Last one, was it worth it",
            silent = { id = "quiet", reply = "Sure, keep it" },
            options = {
                { id = "every", label = "Every second", reply = "Good answer, worst part is I almost believe you" },
                { id = "ask", label = "Ask me when we land", reply = "Smart, nobody knows till they're on the ground" },
                { id = "stayed", label = "Ask the ones who stayed", reply = "I would if they could answer" },
                { id = "no", label = "No", reply = "Honest, at least you're not selling me anything" },
            },
        },
    },
}

Data.audio = {
    music = "ALifeEndingMusic",
    interior = "ALifeEndingHeliInterior",
    ready = "ProjectALife/Ending/ALifeEndingAudioReady",
    musicSeconds = 163,
    hush = { "VehicleEngine", "Ambient" },
}

Data.source = {
    musicFrom = "00:01:52",
    musicTo = "00:04:35",
}

Data.who = { mil = "US Military", pilot = "Pilot" }

Data.lines = {
    broadcast = {
        "This is the United States military",
        "There is a safe zone for survivors",
        "We are extracting survivors from the Knox infection",
        "If you can hear this, answer on this channel",
    },
    reply = {
        "Copy that, we hear you survivor",
        "Extraction zone is marked on your map",
        "Helicopter in {days} days, on the roof of the {place}",
        "It lands at {time} and stays {minutes} minutes",
        "Be there or stay here",
    },
    missed = {
        "Extraction window is closed",
        "We try again in {days} days, same roof, {time}",
    },
    pilot = {
        board = "Get in, quick",
        ready = "Are we good to go",
        waiting = "Take your time, we wait {minutes} more minutes",
        go = "Hold on, taking off",
    },
}

Data.options = {
    answer = "I am a survivor, looking for extraction",
    board = "Climb in",
    stay = "Not yet",
    yes = "Yes, let's go",
    no = "No, wait",
    again = "Alright we can take off now",
}

Data.task = {
    title = "Don't Fear the Reaper",
    subtitle = "Storm the Oris Tower",
    summary = "The military will land a helicopter on the {place} roof",
    stages = { "Reach the {place} roof before {time}", "Get on the helicopter" },
}

Data.n3 = {
    playerSeat = 2,
    pilotSeat = 0,
    pilotFaction = "alife_guard_infantry",
    seatAttemptMs = 250,
    seatAttempts = 6,
    pilotAttempts = 6,
    pilotSpawnWaitMs = 8000,
    seatWaitMs = 3200,
    holdEveryMs = 500,
    reseatMax = 3,
    camCheckMs = 500,
    camGraceMs = 3000,
    camZSlackFloors = 2.5,
    camXYSlackTiles = 8,
    camMinAboveM = 6,
    closeHoldMs = 1800,
    cutGraceMs = 4000,
    viewShift = false,
    shiftPerFloor = 3,
    roofSlackFloors = 0.5,
    lockParts = { "DoorFrontLeft", "DoorFrontRight" },
    seats = {
        [0] = { x = 0.6, y = 0.45, z = 2.58, turn = 0 },
        [1] = { x = -0.6, y = 0.45, z = 2.58, turn = 0 },
        [2] = { x = 0.66, y = 0.45, z = 1.4, turn = 180 },
        [3] = { x = -0.66, y = 0.45, z = 1.4, turn = 180 },
    },
}

Data.n5 = {
    door = { x = 1.62, z = 0.1 },
    walkReach = 1.7,
    walkMaxMs = 9000,
    walkPollMs = 250,
    walkFadeMs = 350,
    walkHoldMs = 250,
    symptomGraceMs = 800,
    symptomZFloors = 2.5,
    symptomJumpTiles = 6,
    symptomLog = true,
    stillProbeTicks = 12,
    stillDriftTiles = 1.5,
    keepOutTiles = 0,
    trackId = "ending_extraction",
    climbTiles = 45,
    taskSyncMs = 5000,
    fpsSlow = 20,
    fpsLow = 12,
    fire = {
        flamesMax = 560,
        smokeMax = 120,
        raiseCap = 760,
        chunk = 12,
        perChunk = 4,
        cluster = 5,
        clusterSpread = 4,
        perStep = 40,
        perTick = 8,
        pending = 140,
        minAhead = 6,
        ahead = 72,
        side = 44,
        surround = 40,
        fireEnergy = 480,
        fireLife = 1100,
        glowEvery = 4,
        strict = true,
        trackCap = 900,
        slowPerTick = 4,
        lowPerTick = 2,
    },
    battle = {
        battlesPerLeg = 6,
        maxNpcs = 42,
        everyMs = 3000,
        zombies = 6,
        extraPairs = { { a = "alife_guard_infantry", b = "alife_cinder_raiders" }, { a = "alife_louisville_police", b = "alife_cinder_raiders" } },
    },
}

Data.fxFive = {}
for key, value in pairs(Data.fxBig) do Data.fxFive[key] = value end
for key, value in pairs(Data.n5.fire) do Data.fxFive[key] = value end

Data.battleFive = {}
for key, value in pairs(Data.battle) do Data.battleFive[key] = value end
for key, value in pairs(Data.n5.battle) do
    if key ~= "extraPairs" then Data.battleFive[key] = value end
end
Data.battleFive.pairs = {}
for _, pair in ipairs(Data.battle.pairs) do Data.battleFive.pairs[#Data.battleFive.pairs + 1] = pair end
for _, pair in ipairs(Data.n5.battle.extraPairs) do Data.battleFive.pairs[#Data.battleFive.pairs + 1] = pair end

Data.task5 = {
    title = "Don't Fear the Reaper",
    subtitle = "Storm the Oris Tower",
    summary = "The army lifts survivors off the {place} roof at {time}, {when}. One chance",
    early = {
        summary = "The army is lifting survivors off a roof. Answer them to get the time and the place",
        last = "Board the helicopter when it lands",
    },
    stages = {
        "Listen to the broadcast",
        "Answer on the radio",
        "Get to the {place}",
        "Climb to the roof",
        "Board the helicopter at {time}, {when}",
    },
    details = {
        "The Field Band repeats it every half hour",
        "Turn the radio on and answer when it asks",
        "{n} tiles to go",
        "The helicopter lands at {time} and leaves at {until}",
        "It leaves at {until} with or without you",
    },
    done = "You got out",
}

Data.nh = {
    endingId = "ending_heli",
    tag = "ProjectALifeAircraft",
    scripts = { "Base.ALifeHeli", "Base.ALifeBlackHawk" },
    openDoors = { "DoorRearLeft", "DoorRearRight" },
    allDoors = { "DoorFrontLeft", "DoorFrontRight", "DoorRearLeft", "DoorRearRight" },
    requestGapMs = 1200,
    guard = {
        everyMs = 500,
        strayMs = 800,
        blackMs = 3000,
        busyBlackMs = 6500,
        unseatedMs = 3000,
        deadMs = 1500,
        stallMs = 8000,
        stallTiles = 0.3,
        viewVoidMs = 4000,
        abortsBeforeEnding = 2,
        leftMs = 3000,
    },
    hints = {
        wait = "The helicopter lands at {time}, {when}",
        coming = "The helicopter is on its way, wait for it to land",
        gone = "The helicopter left",
        far = "Get closer to the helicopter",
        none = "Nothing to climb into yet",
    },
    names = { ALifeHeli = "Huey", ALifeBlackHawk = "Black Hawk" },
    keepNear = { maxShiftTiles = 18, lostGraceMs = 15000 },
    simple = { cruiseM = 70, flySpeedMs = 12, flySpeed3Ms = 7, liftMs = 2, rampMs = 8000, reseatMax = 3 },
    view = { cruiseM = 30 },
    seats = { occupied = { 0, 1 }, passenger = { 2, 3 }, crewWaitMs = 8000, crewTries = 6, moveMax = 3 },
    vision = { AMBIENT = 1, GLOBAL_LIGHT_INTENSITY = 1, NIGHT_STRENGTH = 0, FOG_INTENSITY = 0 },
    mem = { freeMb = 600, heapMb = 6500, heapShare = 0.85 },
}

return Data
