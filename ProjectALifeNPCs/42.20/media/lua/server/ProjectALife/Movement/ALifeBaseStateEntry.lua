ProjectALife = ProjectALife or {}

local Entry = {
    row = "basestate_entry",
    settings = {
        blocksBeforeOpen = 2,
        blockWindowMs = 60000,
        giveUpAfter = 3,
        holdMs = 180000,
        logGapMs = 10000,
    },
    blocks = {},
    logged = {},
    metrics = { blocked = 0, opened = 0, dismantled = 0, unlocked = 0, failed = 0, held = 0 },
}
ProjectALife.BaseStateEntry = Entry

function Entry.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(Entry.row) == true
end

function Entry.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Entry.log(key, text)
    local now = Entry.now()
    local last = Entry.logged[key]
    if last ~= nil and now >= last and now - last < Entry.settings.logGapMs then return false end
    Entry.logged[key] = now
    print("[ALIFE-BASE] " .. text)
    return true
end

function Entry.resident(shell)
    local policy = ProjectALife.DoorPolicy
    if policy == nil or type(policy.actorOf) ~= "function" then return nil end
    local actor = policy.actorOf(shell)
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
    if memory == nil or memory.outpostSquadId ~= nil or type(memory.outpostId) ~= "string" then return nil end
    if memory.captive ~= nil then return nil end
    return actor
end

function Entry.ask(object, method, ...)
    if object == nil or type(object[method]) ~= "function" then return nil end
    local ok, value = pcall(object[method], object, ...)
    if not ok then return nil end
    return value
end

function Entry.barricadeOf(door)
    return Entry.ask(door, "getBarricadeOnSameSquare") or Entry.ask(door, "getBarricadeOnOppositeSquare")
end

function Entry.prune(now)
    for uid, row in pairs(Entry.blocks) do
        if now - (tonumber(row.lastMs) or 0) > Entry.settings.blockWindowMs * 3 then Entry.blocks[uid] = nil end
    end
end

function Entry.open(shell, door, square)
    local traversal, policy = ProjectALife.ObstacleTraversal, ProjectALife.DoorPolicy
    local removed, unlocked = 0, false
    local barricade = Entry.barricadeOf(door)
    if barricade ~= nil and traversal ~= nil and type(traversal.dismantle) == "function" then
        removed = traversal.dismantle(barricade, door) or 0
        if removed > 0 then Entry.metrics.dismantled = Entry.metrics.dismantled + 1 end
    end
    local kind = policy ~= nil and type(policy.lockKind) == "function" and policy.lockKind(door, square) or nil
    if kind ~= nil and not (type(policy.playerLock) == "function" and policy.playerLock(kind)) then
        if type(policy.unlock) == "function" then unlocked = policy.unlock(door) == true end
        if Entry.ask(door, "isLocked") == true and type(door.setIsLocked) == "function" then
            unlocked = pcall(door.setIsLocked, door, false) or unlocked
        end
        if unlocked then Entry.metrics.unlocked = Entry.metrics.unlocked + 1 end
    end
    local clear
    if traversal ~= nil and type(traversal.doorBlockKind) == "function" then
        clear = traversal.doorBlockKind(door, square) == nil
    else
        clear = Entry.ask(door, "isBarricaded") ~= true and Entry.ask(door, "isLocked") ~= true
    end
    return clear, removed, unlocked
end

function Entry.hold(actor, shell, target, now)
    Entry.metrics.held = Entry.metrics.held + 1
    local movement = ProjectALife.Movement
    if movement ~= nil and type(movement.refuseGoal) == "function" and type(target) == "table" then
        pcall(movement.refuseGoal, actor.uid, target, now, Entry.settings.holdMs)
    end
    local animations = ProjectALife.Animations
    if animations ~= nil and type(animations.apply) == "function" then pcall(animations.apply, shell, "smoke") end
end

function Entry.ownDoor(shell, door, square, nextSquare, target)
    if shell == nil or door == nil or not Entry.on() then return false end
    local traversal = ProjectALife.ObstacleTraversal
    if traversal == nil or type(traversal.ownSiteObject) ~= "function" or traversal.ownSiteObject(shell, door) ~= true then
        return false
    end
    local actor = Entry.resident(shell)
    if actor == nil then return false end
    local now = Entry.now()
    local uid = tostring(actor.uid)
    local row = Entry.blocks[uid]
    if row == nil or now - (tonumber(row.lastMs) or 0) > Entry.settings.blockWindowMs then
        Entry.prune(now)
        row = { count = 0, fails = 0 }
        Entry.blocks[uid] = row
    end
    row.count = row.count + 1
    row.lastMs = now
    Entry.metrics.blocked = Entry.metrics.blocked + 1
    if row.count < Entry.settings.blocksBeforeOpen then return false end
    if row.fails >= Entry.settings.giveUpAfter then
        Entry.hold(actor, shell, target, now)
        Entry.log("hold|" .. uid, "resident " .. uid .. " stays put at " .. tostring(actor.memory.outpostId) .. ": no way through its own doors")
        return false
    end
    pcall(function() shell:faceThisObject(door) end)
    local animations = ProjectALife.Animations
    if animations ~= nil and type(animations.apply) == "function" then pcall(animations.apply, shell, "pick_lock") end
    local clear, removed, unlocked = Entry.open(shell, door, square)
    local at = tostring(Entry.ask(square, "getX")) .. "," .. tostring(Entry.ask(square, "getY"))
    if clear then
        Entry.metrics.opened = Entry.metrics.opened + 1
        Entry.blocks[uid] = nil
        Entry.log("open|" .. uid, "resident " .. uid .. " opened its own way at " .. at .. " planks=" .. tostring(removed)
            .. " unlocked=" .. tostring(unlocked))
        return true
    end
    row.fails = row.fails + 1
    Entry.metrics.failed = Entry.metrics.failed + 1
    Entry.log("fail|" .. uid, "resident " .. uid .. " could not open its own door at " .. at .. " try=" .. tostring(row.fails))
    if row.fails >= Entry.settings.giveUpAfter then Entry.hold(actor, shell, target, now) end
    return false
end

return Entry
