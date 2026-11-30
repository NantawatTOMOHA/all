ProjectALife = ProjectALife or {}

if ProjectALife.GmData ~= nil then return ProjectALife.GmData end

local Data = {}
ProjectALife.GmData = Data

Data.caps = {
    spawnCount = 8,
    orders = 12,
    places = 12,
    listMembers = 12,
    membersPerRun = 12,
    propsPerRun = 4,
    barricadeMin = 3,
    barricadeMax = 15,
    coordinate = 1000000,
    plan = 200,
    note = 200,
}

Data.timing = {
    cadenceMs = 4000,
    placeCadenceMs = 500,
    crewWaitMs = 600000,
    goneRuns = 3,
    refreshMs = 5000,
}

Data.orders = {
    kinds = { "move", "defend", "attack" },
    logKinds = { "move", "defend", "attack", "holdfire", "freefire" },
    expiryHours = { 1, 3, 12, 0 },
    defaultHours = 3,
    moveRing = 1.6,
    defendRing = 3.0,
    faceReach = 8,
    attackRadius = 15,
}

Data.defaultFaction = "alife_guard"

Data.dirs = {
    N = { 0, -1 }, E = { 1, 0 }, S = { 0, 1 }, W = { -1, 0 },
}

Data.dirOrder = { "N", "E", "S", "W" }

Data.pieces = {
    sand = { x = "carpentry_02_13", y = "street_decoration_01_29" },
    block = { x = "street_decoration_01_28", y = "street_decoration_01_29" },
}

Data.spawn = {
    roles = { "none", "leader", "medic", "sniper", "gunner", "juggernaut" },
    modes = { "guard", "patrol", "roam", "camp", "hunt" },
    stances = { "profile", "friendly", "neutral", "careful", "hostile" },
}

Data.places = {
    mg_nest = {
        label = "Machine gun nest",
        crew = { count = 2, role = "gunner", stance = "garrison", hold = true,
            slots = { { 1, 0 }, { 1, 1 } }, awareness = 40, damageOutput = 100, fire = "auto", accuracy = "high" },
        props = {
            { piece = "sand", run = "side", fwd = 2, side = -2 }, { piece = "sand", run = "side", fwd = 2, side = -1 },
            { piece = "sand", run = "side", fwd = 2, side = 0 }, { piece = "sand", run = "side", fwd = 2, side = 1 },
            { piece = "sand", run = "side", fwd = 2, side = 2 },
            { piece = "block", run = "fwd", fwd = 0, side = -2 }, { piece = "block", run = "fwd", fwd = 1, side = -2 },
            { piece = "block", run = "fwd", fwd = 0, side = 2 }, { piece = "block", run = "fwd", fwd = 1, side = 2 },
        },
        radius = 3,
    },
    sniper_nest = {
        label = "Sniper nest",
        crew = { count = 1, role = "sniper", stance = "occupy_high", hold = true,
            slots = { { 0, 0 } }, awareness = 70, damageOutput = 100, fire = "single", accuracy = "high" },
        props = {
            { piece = "sand", run = "side", fwd = 1, side = -1 }, { piece = "sand", run = "side", fwd = 1, side = 0 },
            { piece = "sand", run = "side", fwd = 1, side = 1 },
            { piece = "block", run = "fwd", fwd = 0, side = -1 }, { piece = "block", run = "fwd", fwd = 0, side = 1 },
        },
        radius = 2,
    },
    barricade = {
        label = "Barricade line",
        lengths = { 5, 9, 13 },
        defaultLength = 9,
        crew = nil,
        line = { piece = "sand", run = "side" },
        radius = 0,
    },
    checkpoint = {
        label = "Checkpoint",
        crew = { count = 3, role = "none", stance = "blockade", hold = false,
            slots = { { 1, -1 }, { 1, 0 }, { 1, 1 } }, awareness = 30, damageOutput = 100, fire = "profile", accuracy = "profile" },
        props = {
            { piece = "sand", run = "side", fwd = 0, side = -5 }, { piece = "sand", run = "side", fwd = 0, side = -4 },
            { piece = "sand", run = "side", fwd = 0, side = -3 }, { piece = "sand", run = "side", fwd = 0, side = -2 },
            { piece = "sand", run = "side", fwd = 0, side = 2 }, { piece = "sand", run = "side", fwd = 0, side = 3 },
            { piece = "sand", run = "side", fwd = 0, side = 4 }, { piece = "sand", run = "side", fwd = 0, side = 5 },
        },
        radius = 5,
    },
}

Data.placeOrder = { "mg_nest", "sniper_nest", "barricade", "checkpoint" }

return Data
