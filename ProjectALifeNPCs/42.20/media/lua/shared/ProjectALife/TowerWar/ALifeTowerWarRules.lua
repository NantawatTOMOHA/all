require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeFeatures"
require "ProjectALife/TowerWar/ALifeTowerWarData"
require "ProjectALife/TowerWar/ALifeTowerWarPlan"
require "ProjectALife/TowerWar/ALifeTowerWarLooks"

ProjectALife = ProjectALife or {}

local Rules = {}
ProjectALife.TowerWarRules = Rules

function Rules.on(name)
    local experiments = ProjectALife.Experiments
    if experiments == nil or experiments.enabled("towerwar_master") ~= true then return false end
    if (ProjectALife.Features ~= nil and not ProjectALife.Features.on("Endings")) then return false end
    if name == nil or name == "towerwar_master" then return true end
    return experiments.enabled(name) == true
end

function Rules.environment()
    return {
        client = type(isClient) == "function" and isClient() == true,
        server = type(isServer) == "function" and isServer() == true,
        coopHost = type(isCoopHost) == "function" and isCoopHost() == true,
    }
end

function Rules.allowed(env)
    env = env or {}
    if env.server == true and env.coopHost ~= true then return false end
    if env.client == true and env.coopHost ~= true then return false end
    return true
end

function Rules.distance(ax, ay, bx, by)
    local dx, dy = (tonumber(ax) or 0) - (tonumber(bx) or 0), (tonumber(ay) or 0) - (tonumber(by) or 0)
    return math.sqrt(dx * dx + dy * dy)
end

function Rules.towerDistance(x, y)
    local tower = ProjectALife.TowerWarData.tower
    return Rules.distance(x, y, tower.x, tower.y)
end

function Rules.inFoot(x, y, margin)
    local foot = ProjectALife.TowerWarData.tower.foot
    margin = tonumber(margin) or 0
    return x >= foot.x1 - margin and x <= foot.x2 + margin and y >= foot.y1 - margin and y <= foot.y2 + margin
end

function Rules.floorOf(z)
    local top = ProjectALife.TowerWarData.tower.topFloor
    local floor = math.floor(tonumber(z) or 0) + 1
    if floor < 1 then floor = 1 end
    if floor > top then floor = top end
    return floor
end

function Rules.windowOpen(ending, hours)
    if type(ending) ~= "table" or ending.stage ~= "extraction" then return false end
    local landAt = tonumber(ending.landAt)
    if landAt == nil then return true end
    return (tonumber(hours) or 0) < landAt
end

function Rules.active(towerState, ending, hours)
    if type(towerState) == "table" and towerState.stopped ~= nil then return false, "stopped" end
    if type(towerState) == "table" and towerState.forced == true then return true, "forced" end
    if Rules.on("towerwar_trigger") and Rules.windowOpen(ending, hours) then return true, "extraction" end
    return false, "idle"
end

function Rules.floorsWanted(playerFloor)
    local n = ProjectALife.TowerWarData.n
    local top = ProjectALife.TowerWarData.tower.topFloor
    local out = {}
    for f = playerFloor, math.min(top, playerFloor + n.floorAhead) do out[#out + 1] = f end
    return out
end

function Rules.squadsOn()
    return Rules.on("tower_squads")
end

function Rules.floorsAhead(playerFloor, inside)
    local data = ProjectALife.TowerWarData
    local war, top = data.war, data.tower.topFloor
    local out = {}
    local last = inside and playerFloor + war.allAhead or war.approachFloors
    local first = inside and playerFloor or 1
    if inside and Rules.squadsOn() then last = playerFloor + data.squads.ahead end
    for f = first, math.min(top, last) do out[#out + 1] = f end
    return out
end

function Rules.floorMode(index)
    local modes = ProjectALife.TowerWarData.war.floorModes
    return modes[index] or modes[#modes]
end

function Rules.floorsToRetire(playerFloor, spawned)
    local n = ProjectALife.TowerWarData.n
    local out = {}
    for key in pairs(spawned or {}) do
        local f = tonumber(key)
        if f ~= nil and f < playerFloor - n.floorBehind then out[#out + 1] = f end
    end
    table.sort(out)
    return out
end

function Rules.zoneArea(f)
    local row = ProjectALife.TowerWarPlan.floors[f]
    local zone = row ~= nil and row.zone or nil
    if zone == nil then return 0 end
    return (zone.x2 - zone.x1 + 1) * (zone.y2 - zone.y1 + 1)
end

function Rules.floorRoster(f)
    local data = ProjectALife.TowerWarData
    local keys = data.floorFactions[f]
    local looks = ProjectALife.TowerWarLooks
    if looks ~= nil then keys = looks.sides(keys) end
    local out = {}
    if keys == nil then return out end
    local thin = Rules.zoneArea(f) < data.floorCounts.thinArea
    for _, key in ipairs(keys) do
        local spec = data.spec(key)
        local count = data.floorCounts.street
        if spec ~= nil and spec.role == "raider" then count = data.floorCounts.raider end
        if #keys >= 3 then count = data.floorCounts.final end
        if Rules.squadsOn() then
            local sq = data.squads
            count = sq.min + (f + _) % (sq.max - sq.min + 1)
            if spec ~= nil then count = math.min(count, #spec.members) end
            if thin then count = math.max(sq.thinMin, math.floor(count * data.floorCounts.thinScale + 0.5)) end
        elseif thin then count = math.max(1, math.floor(count * data.floorCounts.thinScale + 0.5)) end
        out[#out + 1] = { faction = key, count = count }
    end
    return out
end

function Rules.profileIds(key, count)
    local data = ProjectALife.TowerWarData
    local looks = ProjectALife.TowerWarLooks
    if looks ~= nil then key = looks.side(key) end
    local spec = data.spec(key)
    local ids = {}
    if spec == nil then return ids end
    if looks ~= nil and looks.active() and looks.count(key) > 0 then return looks.profileIds(key, count) end
    for index = 1, math.min(count, #spec.members, 8) do ids[#ids + 1] = data.profileId(key, index) end
    return ids
end

function Rules.conducts(key, count)
    local looks = ProjectALife.TowerWarLooks
    if looks ~= nil then key = looks.side(key) end
    local spec = ProjectALife.TowerWarData.spec(key)
    local out = {}
    for index = 1, count do
        if index == 1 then out[index] = "leader"
        elseif spec ~= nil and spec.role == "raider" then out[index] = "gunner"
        elseif index % 2 == 0 then out[index] = "gunner" end
    end
    return out
end

function Rules.room(live, cap, ask)
    local left = (tonumber(cap) or 0) - (tonumber(live) or 0)
    if left <= 0 then return 0 end
    return math.min(left, tonumber(ask) or 0)
end

function Rules.streetDue(entry, state, now)
    if state.streetDone ~= nil and state.streetDone[entry.id] == true then return false end
    local tries = state.streetTries ~= nil and state.streetTries[entry.id] or 0
    if tries >= ProjectALife.TowerWarData.n.giveUpTries then return false end
    return true
end

function Rules.sweepRadius(phase)
    local n = ProjectALife.TowerWarData.n
    if phase == "clear" then return n.clearRadius end
    return n.keepClearRadius
end

return Rules
