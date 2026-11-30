require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeMpGate"
require "ProjectALife/Driving/ALifeCarOffline"
require "ProjectALife/Driving/ALifeCarsStart"
require "ProjectALife/Offline/ALifeSquadLedger"
require "ProjectALife/Offline/ALifeOfflineDirector"

local CS = ProjectALife.CarsStart
local W = CS.world

function W.ledger()
    return ProjectALife.SquadLedger
end

function W.nowMs()
    return getTimestampMs()
end

function W.hours()
    local hours = 0
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return hours
end

function W.roll()
    if type(ZombRandFloat) == "function" then return ZombRandFloat(0, 1) end
    return ZombRand(1000000) / 1000000
end

function W.players()
    local out = {}
    local locator = ProjectALife.PlayerLocator
    if locator == nil then return out end
    pcall(function()
        for _, player in ipairs(locator.list()) do
            local position = locator.position(player)
            if position ~= nil then out[#out + 1] = { x = position.x, y = position.y, player = player } end
        end
    end)
    return out
end

function W.store()
    local result
    pcall(function()
        if ModData ~= nil and type(ModData.getOrCreate) == "function" then result = ModData.getOrCreate("ProjectALife.CarsStart.v1") end
    end)
    return type(result) == "table" and result or nil
end

function W.rosters()
    return ProjectALife.OfflineDirector.rostersNow()
end

function W.label(factionId)
    local catalog = ProjectALife.Catalog
    local faction = catalog ~= nil and type(catalog.faction) == "function" and catalog.faction(factionId) or nil
    return tostring(faction ~= nil and (faction.label or faction.name) or factionId)
end

function W.makeCrew(squadId, factionId, size, x, y, hours)
    local director, registry, render = ProjectALife.OfflineDirector, ProjectALife.ActorRegistry, ProjectALife.RenderProtocol
    local roster = director.rostersNow()[factionId]
    if registry == nil or type(roster) ~= "table" or #roster == 0 then return nil, "roster" end
    local members = director.drawMembers(roster, size)
    if members == nil then return nil, "roster" end
    local fake = { id = squadId, factionId = factionId, members = members, task = { kind = "car_trip" }, foundedHours = hours, x = x, y = y }
    local specs, made = {}, {}
    for index, member in ipairs(members) do
        local memory = {}
        if render ~= nil and type(render.memoryFor) == "function" then
            local ok, built = pcall(render.memoryFor, fake, index, x, y, member.health, { x = x, y = y })
            if ok and type(built) == "table" then memory = built end
        end
        memory.persistent = true
        memory.squadId = squadId
        memory.carCrew = { squad = squadId, seat = index - 1 }
        local operation = "carsstart:" .. tostring(squadId) .. ":" .. index
        local record = registry.create({ operationId = operation, fingerprint = operation, profileId = member.profileId, factionId = factionId,
            worldPosition = { x = x, y = y, z = 0 }, activity = "idle", intent = "hold", memory = memory })
        if record == nil then
            for _, uid in ipairs(made) do
                local fresh = registry.read(uid)
                if fresh ~= nil then registry.remove(uid, fresh.revision, "cars_start_failed") end
            end
            return nil, "actor"
        end
        made[#made + 1] = record.uid
        specs[#specs + 1] = { uid = record.uid, generation = record.generation, seat = index - 1, name = record.name }
    end
    return specs
end

function W.spotAllowed(x, y, players)
    local render = ProjectALife.RenderProtocol
    if render == nil or type(render.spotAllowed) ~= "function" or type(render.ringTiles) ~= "function" then return true end
    local settings = render.settings or {}
    local ok, allowed = pcall(render.spotAllowed, x, y, players, render.ringTiles(players), settings.coneRange, settings.coneHalfCos)
    if not ok then return true end
    return allowed == true
end

function CS.serverTick()
    if ProjectALife.MpGate.clientStops() then return end
    local handlers = ProjectALife.Handlers
    local ok, err
    if handlers ~= nil and type(handlers.latchedCall) == "function" then
        ok, err = handlers.latchedCall("ALifeCarsStartServer.tick", CS.tick, getTimestampMs())
    else
        ok, err = pcall(CS.tick, getTimestampMs())
    end
    if not ok then
        local last = CS.state.lastError
        CS.state.lastError = tostring(err)
        if last ~= CS.state.lastError then print("[ALIFE-CARS] carsstart_tick_error " .. tostring(err)) end
    end
end

if ProjectALife.Handlers ~= nil then
    ProjectALife.Handlers.add("OnTick", "ALifeCarsStartServer", CS.serverTick, { safe = true })
else
    Events.OnTick.Add(CS.serverTick)
end
