ProjectALife = ProjectALife or {}

local Prison = {
    row = "basestate_prison",
    settings = {
        breachTries = 3,
        breachKeepMs = 1800000,
        giveUpBanMs = 600000,
        cleanupTiles = 30,
        logGapMs = 10000,
    },
    cellNames = { prisoncells = true, prisoncell = true, jailcells = true, jailcell = true,
        holdingcells = true, holdingcell = true, cells = true, cell = true },
    tries = {},
    logged = {},
    metrics = { cellRefused = 0, roomsSkipped = 0, breachFailed = 0, givenUp = 0, cleaned = 0, held = 0,
        sitesWiped = 0, spawnsHeld = 0 },
}
ProjectALife.BaseStatePrison = Prison

function Prison.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(Prison.row) == true
end

function Prison.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Prison.log(key, text)
    local now = Prison.now()
    local last = Prison.logged[key]
    if last ~= nil and now >= last and now - last < Prison.settings.logGapMs then return false end
    Prison.logged[key] = now
    print("[ALIFE-BASE] " .. text)
    return true
end

function Prison.cellRoom(name)
    if type(name) ~= "string" or name == "" then return false end
    local lower = string.lower(name)
    if Prison.cellNames[lower] == true then return true end
    if string.find(lower, "cellar", 1, true) ~= nil then return false end
    if string.find(lower, "cell", 1, true) == nil then return false end
    return string.find(lower, "prison", 1, true) ~= nil or string.find(lower, "jail", 1, true) ~= nil
        or string.find(lower, "holding", 1, true) ~= nil
end

function Prison.roomName(square)
    if square == nil then return nil end
    local name
    if type(square.getRoom) == "function" then
        local ok, room = pcall(square.getRoom, square)
        if ok and room ~= nil and type(room.getName) == "function" then
            local read, value = pcall(room.getName, room)
            if read then name = value end
        end
    end
    if name == nil and type(square.getRoomDef) == "function" then
        local ok, definition = pcall(square.getRoomDef, square)
        if ok and definition ~= nil and type(definition.getName) == "function" then
            local read, value = pcall(definition.getName, definition)
            if read then name = value end
        end
    end
    return name
end

function Prison.cellSquare(square)
    return Prison.cellRoom(Prison.roomName(square))
end

function Prison.spawnRefusal(square, options)
    if not Prison.on() then return nil end
    if type(options) == "table" and options.allowCell == true then return nil end
    if not Prison.cellSquare(square) then return nil end
    Prison.metrics.cellRefused = Prison.metrics.cellRefused + 1
    return "inside_cell"
end

function Prison.skipRoom(name)
    if not Prison.on() or not Prison.cellRoom(name) then return false end
    Prison.metrics.roomsSkipped = Prison.metrics.roomsSkipped + 1
    return true
end

function Prison.actorOf(shell)
    local policy = ProjectALife.DoorPolicy
    if policy == nil or type(policy.actorOf) ~= "function" then return nil end
    return policy.actorOf(shell)
end

function Prison.doorKey(object)
    if object == nil or type(object.getSquare) ~= "function" then return nil end
    local ok, square = pcall(object.getSquare, object)
    if not ok or square == nil then return nil end
    return math.floor(square:getX()) .. ":" .. math.floor(square:getY()) .. ":" .. math.floor(square:getZ())
end

function Prison.uncapped(actor)
    local breaching = ProjectALife.Breaching
    if breaching == nil or type(breaching.motive) ~= "function" then return false end
    local ok, motive = pcall(breaching.motive, actor, Prison.now())
    return ok and (motive == "raid" or motive == "order")
end

function Prison.triesKey(shell, object)
    local actor = Prison.actorOf(shell)
    local door = Prison.doorKey(object)
    if actor == nil or door == nil or Prison.uncapped(actor) then return nil, actor end
    return tostring(actor.uid) .. "|" .. door, actor
end

function Prison.prune(now)
    for key, row in pairs(Prison.tries) do
        if now - (tonumber(row.lastMs) or 0) > Prison.settings.breachKeepMs then Prison.tries[key] = nil end
    end
end

function Prison.breachFailed(shell, object)
    if not Prison.on() then return 0 end
    local key = Prison.triesKey(shell, object)
    if key == nil then return 0 end
    local now = Prison.now()
    local row = Prison.tries[key]
    if row == nil or now - (tonumber(row.lastMs) or 0) > Prison.settings.breachKeepMs then
        row = { count = 0 }
        Prison.tries[key] = row
    end
    row.count = row.count + 1
    row.lastMs = now
    Prison.metrics.breachFailed = Prison.metrics.breachFailed + 1
    return row.count
end

function Prison.breachSpent(shell, object)
    if not Prison.on() then return false end
    local key, actor = Prison.triesKey(shell, object)
    if key == nil then return false end
    local row = Prison.tries[key]
    if row == nil or row.count < Prison.settings.breachTries then return false end
    local now = Prison.now()
    if now - (tonumber(row.lastMs) or 0) > Prison.settings.breachKeepMs then
        Prison.tries[key] = nil
        return false
    end
    if row.givenUp ~= true then
        row.givenUp = true
        Prison.metrics.givenUp = Prison.metrics.givenUp + 1
        Prison.log("giveup|" .. key, "breach given up uid=" .. tostring(actor.uid) .. " door=" .. tostring(Prison.doorKey(object))
            .. " tries=" .. tostring(row.count))
        Prison.prune(now)
    end
    Prison.banEdge(shell, now)
    Prison.cellStuck(actor, shell)
    return true
end

function Prison.banEdge(shell, now)
    local traversal = ProjectALife.ObstacleTraversal
    if traversal == nil or type(traversal.edgeKey) ~= "function" or type(traversal.edgeBans) ~= "table" then return nil end
    local square, nextSquare = traversal.trySquare, traversal.tryNext
    if square == nil or nextSquare == nil then return nil end
    local key = traversal.edgeKey(square, nextSquare)
    if key == nil then return nil end
    traversal.edgeBans[key] = now + Prison.settings.giveUpBanMs
    if type(traversal.noteBanOrigin) == "function" then pcall(traversal.noteBanOrigin, key, shell, "breach_given_up") end
    return key
end

function Prison.exempt(actor)
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or {}
    if memory.captive ~= nil or memory.companion ~= nil or memory.adminAnchor == true then return true end
    local admin = memory.admin
    return type(admin) == "table" and admin.persistent == true
end

function Prison.nearestPlayer(x, y)
    local best = math.huge
    local policy = ProjectALife.SpawnPolicy
    local points = policy ~= nil and type(policy.playerPoints) == "function" and policy.playerPoints() or {}
    for _, point in ipairs(points) do
        local px, py = tonumber(point.x), tonumber(point.y)
        if px ~= nil and py ~= nil then
            local d = math.sqrt((px - x) ^ 2 + (py - y) ^ 2)
            if d < best then best = d end
        end
    end
    return best
end

function Prison.cellStuck(actor, shell)
    if type(actor) ~= "table" or shell == nil or Prison.exempt(actor) then return false end
    local square = type(shell.getSquare) == "function" and shell:getSquare() or nil
    if not Prison.cellSquare(square) then return false end
    local x, y = shell:getX(), shell:getY()
    if Prison.nearestPlayer(x, y) < Prison.settings.cleanupTiles then
        Prison.metrics.held = Prison.metrics.held + 1
        Prison.log("held|" .. tostring(actor.uid), "cell stuck uid=" .. tostring(actor.uid) .. " held, player near")
        return false
    end
    local service = ProjectALife.SpawnService
    if service == nil or type(service.dehydrate) ~= "function" then return false end
    local ok, done, why = pcall(service.dehydrate, actor.uid, "basestate_cell")
    if ok and done == true then
        Prison.metrics.cleaned = Prison.metrics.cleaned + 1
        Prison.log("clean|" .. tostring(actor.uid), "cell stuck uid=" .. tostring(actor.uid) .. " stored for a new placement at "
            .. math.floor(x) .. "," .. math.floor(y))
        return true
    end
    Prison.log("cleanfail|" .. tostring(actor.uid), "cell stuck uid=" .. tostring(actor.uid) .. " not stored: " .. tostring(ok and why or done))
    return false
end

function Prison.siteWiped(site, alive, total, hours)
    if type(site) ~= "table" or site.adminBuilt == true or not Prison.on() then return false end
    if site.basestateWiped ~= nil then return true end
    if (tonumber(alive) or 0) > 0 then return false end
    if (tonumber(total) or 0) <= 0 and tonumber(site.garrisonCount) ~= 0 then return false end
    local registry = ProjectALife.OutpostRegistry
    if registry == nil or type(registry.update) ~= "function" then return false end
    local written = registry.update(site.id, site.revision, function(s) s.basestateWiped = tonumber(hours) or 0 end)
    if written == nil then return true end
    Prison.metrics.sitesWiped = Prison.metrics.sitesWiped + 1
    Prison.log("wiped|" .. tostring(site.id), "site " .. tostring(site.id) .. " garrison wiped: no more squads, refills or regarrison")
    return true
end

function Prison.keepsWiped(site)
    if type(site) ~= "table" or site.basestateWiped == nil or site.adminBuilt == true then return false end
    if not Prison.on() then return false end
    Prison.metrics.spawnsHeld = Prison.metrics.spawnsHeld + 1
    return true
end

return Prison
