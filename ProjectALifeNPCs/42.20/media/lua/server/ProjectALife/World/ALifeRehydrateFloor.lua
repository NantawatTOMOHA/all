require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Floor = {
    adapters = {},
    settings = { stuckLives = 3, minLifeMs = 60000, moveTiles = 6, noSquareTries = 12, avoidTiles = 8, logGapMs = 10000 },
    flagged = {},
    fails = {},
    lastLog = {},
    metrics = { corrected = 0, rejected = 0, homeFixed = 0, flagged = 0, cleared = 0, excluded = 0 },
}
ProjectALife.RehydrateFloor = Floor

local function clock()
    if type(Floor.adapters.nowMs) == "function" then return Floor.adapters.nowMs() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Floor.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(name) == true
end

function Floor.log(key, text)
    local now = clock()
    local last = Floor.lastLog[key]
    if last ~= nil and now >= last and now - last < Floor.settings.logGapMs then return false end
    Floor.lastLog[key] = now
    print("[ALIFE-REHYDRATE] " .. text)
    return true
end

function Floor.squareAt(x, y, z)
    if type(Floor.adapters.squareAt) == "function" then return Floor.adapters.squareAt(x, y, z) end
    if type(getCell) ~= "function" then return nil end
    local cell = getCell()
    if cell == nil or type(cell.getGridSquare) ~= "function" then return nil end
    return cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z))
end

function Floor.hasFloor(x, y, z)
    z = math.floor(tonumber(z) or 0)
    if z <= 0 then return true end
    local square = Floor.squareAt(x, y, z)
    if square ~= nil then
        if type(square.TreatAsSolidFloor) == "function" then return square:TreatAsSolidFloor() == true end
        return true
    end
    return Floor.squareAt(x, y, 0) == nil
end

function Floor.floorZ(x, y, z)
    z = math.floor(tonumber(z) or 0)
    for level = z, 1, -1 do
        if Floor.hasFloor(x, y, level) then return level end
    end
    return 0
end

function Floor.correct(position)
    if type(position) ~= "table" then return position, false end
    local x, y, z = tonumber(position.x), tonumber(position.y), tonumber(position.z)
    if x == nil or y == nil or z == nil or z < 1 then return position, false end
    if Floor.hasFloor(x, y, z) then return position, false end
    local level = Floor.floorZ(x, y, z - 1)
    return { x = position.x, y = position.y, z = level }, true
end

function Floor.trackable(memory)
    if type(memory) ~= "table" then return true end
    if type(memory.visit) == "table" or type(memory.guest) == "table" or type(memory.admin) == "table" then return false end
    return memory.adminAnchor ~= true and memory.outpostId == nil and memory.garrisonPost == nil
        and memory.holdPost ~= true and memory.companionOwner == nil
end

function Floor.update(actor, mutation)
    local registry = ProjectALife.ActorRegistry
    if registry == nil then return actor end
    local fn = registry.updateTransient or registry.update
    if type(fn) ~= "function" then return actor end
    local updated = fn(actor.uid, actor.revision, mutation)
    if type(updated) == "table" then return updated end
    return actor
end

function Floor.noteHydrate(actor, spot, now)
    Floor.fails[actor.uid] = nil
    Floor.flagged[actor.uid] = nil
    if not Floor.on("rehydratez_crowd") or type(spot) ~= "table" then return actor end
    local memory = type(actor.memory) == "table" and actor.memory or {}
    if not Floor.trackable(memory) then return actor end
    local settings = Floor.settings
    local lives = tonumber(memory.rzLives) or 0
    local flag = memory.rzFlag == true
    local px, py, since = tonumber(memory.rzX), tonumber(memory.rzY), tonumber(memory.rzMs)
    local here = actor.worldPosition
    if px ~= nil and py ~= nil and since ~= nil and now >= since and type(here) == "table"
            and now - since >= settings.minLifeMs then
        local dx, dy = (tonumber(here.x) or px) - px, (tonumber(here.y) or py) - py
        if dx * dx + dy * dy <= settings.moveTiles * settings.moveTiles then
            lives = lives + 1
        else
            lives = 0
        end
    end
    if lives >= settings.stuckLives then
        if not flag then
            Floor.metrics.flagged = Floor.metrics.flagged + 1
            Floor.log("flag:" .. actor.uid, "stuck uid=" .. tostring(actor.uid) .. " lives=" .. lives
                .. " at=" .. math.floor(px or 0) .. "," .. math.floor(py or 0) .. " excluded from crowd, re-placing")
        end
        flag = true
    elseif lives == 0 and flag then
        flag = false
        Floor.metrics.cleared = Floor.metrics.cleared + 1
        Floor.log("clear:" .. actor.uid, "recovered uid=" .. tostring(actor.uid) .. " moved again")
    end
    local x, y, z = tonumber(spot.x) or 0, tonumber(spot.y) or 0, tonumber(spot.z) or 0
    return Floor.update(actor, function(record)
        record.memory = type(record.memory) == "table" and record.memory or {}
        local m = record.memory
        m.rzLives, m.rzFlag = lives, flag
        m.rzX, m.rzY, m.rzZ, m.rzMs = x, y, z, now
    end)
end

function Floor.noteFail(uid)
    if not Floor.on("rehydratez_crowd") then return 0 end
    local count = (Floor.fails[uid] or 0) + 1
    Floor.fails[uid] = count
    if count >= Floor.settings.noSquareTries and Floor.flagged[uid] ~= true then
        Floor.flagged[uid] = true
        Floor.metrics.flagged = Floor.metrics.flagged + 1
        Floor.log("fail:" .. uid, "never hydrated uid=" .. tostring(uid) .. " tries=" .. count .. " excluded from crowd")
    end
    return count
end

function Floor.excluded(record)
    if type(record) ~= "table" or record.lifecycle == "active" or record.lifecycle == "spawning" then return false end
    if not Floor.on("rehydratez_crowd") then return false end
    local memory = type(record.memory) == "table" and record.memory or nil
    if Floor.flagged[record.uid] == true or (memory ~= nil and memory.rzFlag == true) then
        Floor.metrics.excluded = Floor.metrics.excluded + 1
        return true
    end
    return false
end

function Floor.avoid(actor, candidate)
    if type(actor) ~= "table" or type(candidate) ~= "table" or not Floor.on("rehydratez_crowd") then return false end
    local memory = type(actor.memory) == "table" and actor.memory or nil
    if memory == nil or memory.rzFlag ~= true then return false end
    local px, py = tonumber(memory.rzX), tonumber(memory.rzY)
    if px == nil or py == nil then return false end
    local dx, dy = (tonumber(candidate.x) or 0) - px, (tonumber(candidate.y) or 0) - py
    return dx * dx + dy * dy < Floor.settings.avoidTiles * Floor.settings.avoidTiles
end

function Floor.reset()
    Floor.flagged, Floor.fails, Floor.lastLog = {}, {}, {}
    Floor.metrics = { corrected = 0, rejected = 0, homeFixed = 0, flagged = 0, cleared = 0, excluded = 0 }
end

return Floor
