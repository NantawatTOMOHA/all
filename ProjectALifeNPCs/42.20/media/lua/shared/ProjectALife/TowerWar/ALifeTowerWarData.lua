ProjectALife = ProjectALife or {}

local Data = {}
ProjectALife.TowerWarData = Data

Data.prefix = "alife_tw_"
Data.folderId = "alife_endgame_tower"
Data.folderName = "ENDGAME TOWER"
Data.category = "ENDGAME TOWER"
Data.stateKey = "towerWarState"

Data.tower = {
    x = 12772, y = 1627, roofZ = 22, topFloor = 22,
    foot = { x1 = 12747, y1 = 1604, x2 = 12790, y2 = 1641 },
    core = { x1 = 12759, y1 = 1606, x2 = 12786, y2 = 1640 },
    doors = { { 12752, 1606 }, { 12753, 1606 }, { 12768, 1606 } },
    plaza = { x = 12760, y = 1600 },
}

Data.n = {
    triggerRange = 150,
    resumeRange = 220,
    clearRadius = 150,
    keepClearRadius = 110,
    sweepEveryMs = 2000,
    sweepSlice = 160,
    sweepRemovePerTick = 24,
    npcRetirePerTick = 4,
    streetEveryMs = 2500,
    streetQueueRoom = 10,
    streetSpawnRange = 110,
    floorEveryMs = 1500,
    floorAhead = 2,
    floorBehind = 3,
    liveCap = 60,
    streetCap = 36,
    floorCap = 18,
    retryMs = 4000,
    giveUpTries = 12,
    buildAheadFloors = 2,
    buildOpsPerTick = 6,
    buildBudgetMs = 5,
    buildEveryMs = 400,
    buildTriesPerOp = 8,
    planks = 3,
    insideMargin = 2,
    groundRange = 60,
    recentMs = 20000,
}

Data.damage = {
    aim = { vulture = 120, choir = 120, glass = 115, mercs = 110, remnant = 105, police = 100, gang = 100, militia = 95 },
    note = "per profile accuracy against players in percent, the global Combat_AimPlayerPercent still applies",
}

Data.stairSprites = {
    west = { "fixtures_stairs_01_16", "fixtures_stairs_01_17", "fixtures_stairs_01_18" },
    north = { "fixtures_stairs_01_8", "fixtures_stairs_01_9", "fixtures_stairs_01_10" },
    sandbag = "carpentry_02_13",
}

Data.kits = {
    rifle = { src = "guard_rifleman", main = "Base.AssaultRifle", rounds = 180 },
    rifle2 = { src = "guard_sergeant", main = "Base.AssaultRifle2", rounds = 150 },
    smg = { src = "kettle_shooter", main = "Base.JS5_SMG", rounds = 240, ammoStyle = "rounds" },
    pistol = { src = "police_deputy", main = "Base.Pistol", rounds = 90 },
    shotgun = { src = "police_shotgun", main = "Base.Shotgun", rounds = 50 },
    hunter = { src = "riverside_hunter", main = "Base.HuntingRifle", rounds = 60 },
    breaker = { src = "kettle_breaker", melee = "Base.Crowbar" },
    stalker = { src = "k93_knob_stalkers_01", main = "Base.HuntingRifle", rounds = 60 },
}

Data.defaults = {
    spawn = { enabled = true, natural = false, odds = 0, firstDay = 0, lastDay = 3650 },
    memberMags = 3,
}

local RAIDER_HABITS = { flee = false, cover = true, gunner = true, strafe = true, flanking = true, leader = true,
    doorstack = true, cqbsweep = true, squadPush = true, suppression = true, supportFire = true, focusFire = true,
    friendlyLine = true, fortify = true, warning = false, robbery = false, careful = false, talk = false }
local FIGHT_HABITS = { flee = false, cover = true, gunner = true, strafe = true, flanking = true, leader = true,
    squadPush = true, suppression = true, supportFire = true, focusFire = true, friendlyLine = true,
    warning = false, robbery = false, careful = false, talk = false }

Data.formations = {
    stack = { doorstack = true, cqbsweep = true },
    wedge = { flanking = true, squadPush = true, spread = true },
    line = { groupMarch = true, friendlyLine = true, cqbsweep = true },
}

Data.specs = {
    { key = "vulture", name = "Red Vulture Cartel", base = "alife_bone_raiders", role = "raider", bloc = "raider",
        about = "Endgame raiders that hold the tower lower floors. SMGs, rifles and shotguns, big crew, close quarters stacks, full auto, kill on sight",
        habits = RAIDER_HABITS, formation = "stack",
        members = { { "smg", "Vulture Gun" }, { "smg", "Vulture Gun" }, { "rifle", "Vulture Rifle" }, { "shotgun", "Vulture Breacher" },
            { "smg", "Vulture Gun" }, { "rifle2", "Vulture Lead" }, { "pistol", "Vulture Sidearm" }, { "breaker", "Vulture Muscle" } } },
    { key = "choir", name = "Iron Choir", base = "alife_cinder_raiders", role = "raider", bloc = "raider",
        about = "Endgame raiders that hold the middle of the tower. Rifles and SMGs, wedge entries, full auto, kill on sight",
        habits = RAIDER_HABITS, formation = "wedge",
        members = { { "rifle", "Choir Rifle" }, { "rifle", "Choir Rifle" }, { "smg", "Choir Gun" }, { "rifle2", "Choir Lead" },
            { "shotgun", "Choir Breacher" }, { "smg", "Choir Gun" }, { "pistol", "Choir Sidearm" }, { "rifle", "Choir Rifle" } } },
    { key = "glass", name = "Glass Kings", base = "alife_kettle", role = "raider", bloc = "raider",
        about = "Endgame raiders that hold the top floors and the roof stair. Shotguns and SMGs, line sweeps, full auto, kill on sight",
        habits = RAIDER_HABITS, formation = "line",
        members = { { "shotgun", "King Breacher" }, { "smg", "King Gun" }, { "smg", "King Gun" }, { "rifle2", "King Lead" },
            { "shotgun", "King Breacher" }, { "rifle", "King Rifle" }, { "pistol", "King Sidearm" }, { "smg", "King Gun" } } },
    { key = "remnant", name = "Remnant Battalion", base = "alife_guard_remnants", role = "street", bloc = "military",
        about = "Military remnant that fights for the tower, disciplined rifle teams and a sergeant",
        habits = FIGHT_HABITS, formation = "wedge",
        members = { { "rifle2", "Remnant Sergeant" }, { "rifle", "Remnant Rifle" }, { "rifle", "Remnant Rifle" }, { "shotgun", "Remnant Breacher" },
            { "rifle", "Remnant Rifle" } } },
    { key = "police", name = "Blue Line Holdouts", base = "alife_louisville_police", role = "street", bloc = "law",
        about = "Police holdouts, pistols and shotguns, hold windows and cover",
        habits = FIGHT_HABITS, formation = "line",
        members = { { "shotgun", "Holdout Shotgun" }, { "pistol", "Holdout Deputy" }, { "pistol", "Holdout Deputy" }, { "rifle", "Holdout Rifle" },
            { "pistol", "Holdout Deputy" } } },
    { key = "mercs", name = "Black Ledger Contractors", base = "alife_knob_stalkers", role = "street", bloc = "raider",
        about = "Hired guns, rifles and SMGs, flank hard and shoot from range",
        habits = FIGHT_HABITS, formation = "stack",
        members = { { "stalker", "Contractor Marksman" }, { "smg", "Contractor Gun" }, { "smg", "Contractor Gun" }, { "rifle", "Contractor Rifle" },
            { "pistol", "Contractor Sidearm" } } },
    { key = "gang", name = "Dockside Mob", base = "alife_gangster_disciples", role = "street", bloc = "gang",
        about = "Street gang, pistols, shotguns and muscle, loud and reckless",
        habits = FIGHT_HABITS, formation = "line",
        members = { { "pistol", "Mob Gun" }, { "pistol", "Mob Gun" }, { "shotgun", "Mob Shotgun" }, { "breaker", "Mob Muscle" }, { "smg", "Mob Gun" } } },
    { key = "militia", name = "Ninth Ward Militia", base = "alife_road_militia", role = "street", bloc = "civilian",
        about = "Survivor militia, hunting rifles and shotguns, stubborn defenders",
        habits = FIGHT_HABITS, formation = "line",
        members = { { "hunter", "Militia Hunter" }, { "hunter", "Militia Hunter" }, { "shotgun", "Militia Shotgun" }, { "pistol", "Militia Hand" },
            { "rifle", "Militia Rifle" } } },
}

Data.street = {
    { id = "s_remnant", faction = "remnant", x = 12830, y = 1620, z = 0, count = 5, radius = 9, kind = "house" },
    { id = "s_police", faction = "police", x = 12819, y = 1615, z = 0, count = 4, radius = 8, kind = "house" },
    { id = "s_mercs", faction = "mercs", x = 12778, y = 1698, z = 0, count = 5, radius = 10, kind = "house" },
    { id = "s_gang", faction = "gang", x = 12811, y = 1557, z = 0, count = 5, radius = 10, kind = "house" },
    { id = "s_militia", faction = "militia", x = 12830, y = 1586, z = 0, count = 4, radius = 9, kind = "house" },
    { id = "s_vulture", faction = "vulture", x = 12766, y = 1596, z = 0, count = 5, radius = 7, kind = "street" },
    { id = "s_choir", faction = "choir", x = 12729, y = 1625, z = 0, count = 5, radius = 7, kind = "street" },
}

Data.floorFactions = {
    { "mercs", "gang" }, { "militia", "gang" }, { "police", "mercs" }, { "remnant", "militia" },
    { "gang", "vulture" }, { "police", "choir" }, { "remnant", "vulture" }, { "militia", "glass" },
    { "mercs", "choir" }, { "vulture", "choir" }, { "gang", "glass" }, { "choir", "glass" },
    { "remnant", "vulture" }, { "vulture", "glass" }, { "police", "choir" }, { "choir", "glass" },
    { "vulture", "choir" }, { "glass", "vulture" }, { "choir", "glass" }, { "vulture", "choir" },
    { "glass", "vulture" }, { "vulture", "choir", "glass" },
}

Data.floorCounts = { street = 3, raider = 4, final = 3, thinArea = 140, thinScale = 0.5 }

Data.squads = { min = 3, max = 5, thinMin = 2, ahead = 2 }

Data.war = {
    liveCap = 72,
    allAhead = 4,
    approachFloors = 3,
    floorModes = { "guard", "hunt", "hunt" },
    zoneMargin = 1,
    fiestaMargin = 2,
    passPrefixes = { "tw:", "ending" },
    intruderEveryMs = 5000,
    intruderPerStep = 6,
    floorSweepCap = 200,
    floorSweepMargin = 2,
    sfxNearTiles = 25,
    brassTiles = 8,
    sfxFloorCueMs = 2500,
    cues = { shotgun = "PALWireShotgun5", auto = "PALWireMachinegun", rifle = "PALWorldHunterRifle", other = "PALWorldShootout2" },
    stairsFrom = 3,
    stairsScanRows = 4,
    stairsOpsPerTick = 4,
    stairsMaxTiles = 12,
    stairsPlayerTiles = 3,
    streetRetireFloor = 4,
    streetRetirePerStep = 6,
}

Data.gear = {
    melee = "Base.HuntingKnife",
    tiers = {
        holding = { mags = 4, rounds = 40, damageReduction = 15 },
        assault = { mags = 3, rounds = 30, damageReduction = 10 },
    },
    kits = {
        smg = { main = "Base.JS5_SMG", mags = true },
        rifle = { main = "Base.AssaultRifle", mags = true },
        rifle2 = { main = "Base.AssaultRifle2", mags = true },
        shotgun = { main = "Base.Shotgun" },
        sniper = { main = "Base.HuntingRifle", attach = "Base.x8Scope" },
    },
    lookAs = { sniper = "hunter" },
    loadout = {
        vulture = { "smg", "smg", "smg", "shotgun", "smg", "rifle", "sniper", "shotgun" },
        choir = { "rifle", "rifle", "smg", "rifle2", "shotgun", "smg", "sniper", "rifle" },
        glass = { "shotgun", "smg", "smg", "rifle", "shotgun", "sniper", "smg", "smg" },
        remnant = { "rifle2", "rifle", "rifle", "shotgun", "sniper" },
        police = { "shotgun", "smg", "rifle", "rifle", "shotgun" },
        mercs = { "sniper", "smg", "smg", "rifle", "smg" },
        gang = { "smg", "smg", "shotgun", "shotgun", "smg" },
        militia = { "sniper", "sniper", "shotgun", "rifle", "rifle" },
    },
}

function Data.factionId(key) return Data.prefix .. tostring(key) end
function Data.profileId(key, index) return Data.prefix .. tostring(key) .. "_" .. tostring(index) end
function Data.isTowerId(id) return type(id) == "string" and string.sub(id, 1, #Data.prefix) == Data.prefix end

function Data.spec(key)
    for _, spec in ipairs(Data.specs) do
        if spec.key == key then return spec end
    end
    return nil
end

return Data
