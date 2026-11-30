ProjectALife = ProjectALife or {}

if ProjectALife.WorldData ~= nil then return ProjectALife.WorldData end

local Data = {
    rows = {
        leash = "world_leash", trail = "world_trail", heat = "world_heat", telegraph = "world_telegraph",
        pity = "world_pity", drift = "world_drift", contact = "world_contact", hubs = "world_hubs",
    },
    data = {
        cell = 300,
        leash = { cells = 3.5, perFaction = {}, postHours = 4, borderPad = 20 },
        trail = { days = 3, revengeDays = 5, detourMax = 2, detourSlack = 400, carSpeedMul = 1.6, carMinTiles = 600 },
        heat = {
            deeds = { attack = 0.5, kill = 10, provoked = 1 },
            cap = 100, decayPerDay = 6, threshold = 25, loneThreshold = 12,
            zoneCells = 1.5, nearCells = 1.5, cooldownHours = 96, maxPerPlayer = 1, maxActive = 3,
            perFaction = {},
        },
        lone = { enabled = true, maxMembers = 2, speedMul = 0.5, leashScale = 0.6, huntHours = 3 },
        telegraph = { closeHours = 1.5 },
        pity = {
            perHour = 1, per100Tiles = 0.5, threshold = 18, minHours = 6, maxPerDay = 3, stepTilesMax = 3000,
            kinds = { scavenger_crew = true, town_patrol = true, fishing_party = true, hunting_party = true,
                foraging_party = true, firewood_camp = true, water_run = true, scavenging_trip = true,
                traveler = true },
        },
        contact = {
            fromHours = 8, untilHours = 72, retryHours = 2,
            kinds = { traveler = true, foraging_party = true, fishing_party = true, hunting_party = true,
                scavenging_trip = true, water_run = true, town_patrol = true, scavenger_crew = true },
        },
        drift = {
            everyHours = 2, keepCells = 3, farCells = 10, wantNear = 4, maxInFlight = 2, scan = 300,
            minArriveTiles = 260, cooldownHours = 24, hostile = false, players = 4, pollMs = 5000,
        },
        hubs = { days = 5, roadWeightMul = 2, peacefulWeightMul = 1.5, chanceMul = 2 },
    },
}
ProjectALife.WorldData = Data

function Data.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(name) == true
end

function Data.rowOn(key)
    return Data.on(Data.rows[key])
end

function Data.tiles(cells)
    return (tonumber(cells) or 0) * Data.data.cell
end

return Data
