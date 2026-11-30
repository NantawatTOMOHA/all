require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifePersistence"
require "ProjectALife/Talk/ALifeSpeech"
require "ProjectALife/Talk/ALifeTalk"
require "ProjectALife/World/ALifePOI"
require "ProjectALife/Compat/ALifeFeatureGate"
require "ProjectALife/Missions/ALifeMissionDefs"
require "ProjectALife/Missions/ALifeMissionRules"
require "ProjectALife/Missions/ALifeMissionRows"

ProjectALife = ProjectALife or {}

local Missions = {
    tickMs = 500, lastTick = 0, session = 0, seq = 0,
    metrics = { started = 0, completed = 0, ambushes = 0, spawnsFailed = 0, synced = 0, answered = 0 },
    commands = { ui2MissionSync = true, ui2MissionTrack = true },
}
ProjectALife.MissionService = Missions

function Missions.defs() return ProjectALife.MissionDefs end
function Missions.rules() return ProjectALife.MissionRules end
function Missions.now() return type(getTimestampMs) == "function" and getTimestampMs() or 0 end

function Missions.roll(n)
    if n <= 1 then return 0 end
    if type(ZombRand) == "function" then return ZombRand(n) end
    return 0
end

function Missions.pick(key)
    local pool = Missions.defs().lines[key]
    if type(pool) ~= "table" or #pool == 0 then return nil end
    return pool[Missions.roll(#pool) + 1]
end

function Missions.store()
    local Persistence = ProjectALife.Persistence
    if Persistence == nil or type(Persistence.bucket) ~= "function" then
        Missions.memory = Missions.memory or { byPlayer = {} }
        return Missions.memory
    end
    local bucket = Persistence.bucket("ui2missions", { byPlayer = {} })
    if type(bucket) ~= "table" then
        Missions.memory = Missions.memory or { byPlayer = {} }
        return Missions.memory
    end
    bucket.byPlayer = type(bucket.byPlayer) == "table" and bucket.byPlayer or {}
    return bucket
end

function Missions.peekStore()
    local Persistence = ProjectALife.Persistence
    local state = Persistence ~= nil and Persistence.storage or nil
    if type(state) == "table" and type(state.stores) == "table" and type(state.stores.ui2missions) == "table" then
        return state.stores.ui2missions
    end
    return Missions.memory
end

function Missions.peek(player)
    local store = Missions.peekStore()
    local key = store ~= nil and Missions.keyOf(player) or nil
    local entry = key ~= nil and type(store.byPlayer) == "table" and store.byPlayer[key] or nil
    if type(entry) ~= "table" then return nil end
    return Missions.entry(player)
end

function Missions.touch()
    local Persistence = ProjectALife.Persistence
    if Persistence ~= nil and type(Persistence.touch) == "function" then pcall(Persistence.touch) end
end

function Missions.keyOf(player)
    local Speech = ProjectALife.Speech
    if Speech == nil or type(Speech.playerKey) ~= "function" then return nil end
    return Speech.playerKey(player)
end

function Missions.entry(player)
    local key = Missions.keyOf(player)
    if key == nil then return nil end
    local store = Missions.store()
    local entry = store.byPlayer[key]
    if type(entry) ~= "table" then
        entry = { scenes = {}, missions = {}, events = {}, eventSeq = 0 }
        store.byPlayer[key] = entry
    end
    entry.scenes = type(entry.scenes) == "table" and entry.scenes or {}
    entry.missions = type(entry.missions) == "table" and entry.missions or {}
    entry.events = type(entry.events) == "table" and entry.events or {}
    entry.key = key
    return entry
end

function Missions.node(entry, sceneId)
    local scene = Missions.defs().scenes[sceneId]
    return entry.scenes[sceneId] or (scene and scene.start) or "intro"
end

function Missions.event(entry, kind, title, text)
    entry.eventSeq = (tonumber(entry.eventSeq) or 0) + 1
    entry.events[#entry.events + 1] = { seq = entry.eventSeq, kind = kind, title = title, text = text }
    while #entry.events > 6 do table.remove(entry.events, 1) end
end

function Missions.log(mission, text)
    mission.log = type(mission.log) == "table" and mission.log or {}
    mission.log[#mission.log + 1] = text
    while #mission.log > 12 do table.remove(mission.log, 1) end
end

function Missions.dist(player, target)
    local dx, dy = player:getX() - target.x, player:getY() - target.y
    return math.sqrt(dx * dx + dy * dy)
end

function Missions.vars(player, mission)
    local target = mission and mission.target
    if target == nil or player == nil then return { place = "warehouse", dist = "?", dir = "out there" } end
    local d = Missions.dist(player, target)
    local out = { place = target.place or "warehouse", dist = tostring(math.max(10, math.floor(d / 10 + 0.5) * 10)),
        dir = Missions.defs().direction(player:getX(), player:getY(), target.x, target.y) }
    if Missions.defs().fallbackOn() then out.tail = Missions.defs().speechTail(target.x, target.y) end
    return out
end

Missions.placeWords = { police = "police station", fire = "fire station", medical = "clinic", guns = "gun store",
    warehouse = "storage building" }

Missions.searchRadii = { 200, 350, 600 }

function Missions.findTarget(x, y)
    local POI = ProjectALife.POI
    if POI == nil or type(POI.search) ~= "function" then return nil end
    local scans = {}
    for _, kind in ipairs(Missions.defs().places) do
        for index, radius in ipairs(Missions.searchRadii) do
            scans[index] = scans[index] or POI.search(x, y, radius, { "warehouse" })
            for _, row in ipairs(scans[index]) do
                local dx, dy = row.x - x, row.y - y
                if kind.rooms[string.lower(tostring(row.name or ""))] == true and dx * dx + dy * dy >= 60 * 60
                        and (tonumber(row.z) or 0) == 0 then
                    return { x = row.x, y = row.y, z = 0, place = kind.place, room = row.name }
                end
            end
        end
    end
    for _, row in ipairs(POI.search(x, y, 400, nil)) do
        local dx, dy = row.x - x, row.y - y
        if dx * dx + dy * dy >= 60 * 60 and (tonumber(row.z) or 0) == 0 then
            return { x = row.x, y = row.y, z = 0, place = Missions.placeWords[row.category] or "building", room = row.name }
        end
    end
    return nil
end

function Missions.placeText(mission, text)
    local target = mission and mission.target
    return Missions.rules().fill(text or "", { place = target and target.place or "warehouse" })
end

function Missions.square(x, y, z)
    local cell = type(getCell) == "function" and getCell() or nil
    if cell == nil then return nil end
    return cell:getGridSquare(math.floor(x), math.floor(y), z or 0)
end

function Missions.insideSquares(target, count)
    local found = Missions.scanSquares(target, count, true)
    if #found == 0 then found = Missions.scanSquares(target, count, false) end
    return found
end

function Missions.scanSquares(target, count, indoors)
    local found = {}
    for radius = 0, 12 do
        for dx = -radius, radius do
            for dy = -radius, radius do
                if math.max(math.abs(dx), math.abs(dy)) == radius then
                    local sq = Missions.square(target.x + dx, target.y + dy, target.z or 0)
                    if sq ~= nil and (not indoors or Missions.rules().call(sq, "getRoom") ~= nil)
                            and Missions.rules().call(sq, "isFree", false) == true then
                        local spaced = true
                        for _, other in ipairs(found) do
                            if math.abs(other:getX() - sq:getX()) + math.abs(other:getY() - sq:getY()) < 3 then spaced = false end
                        end
                        if spaced then found[#found + 1] = sq end
                        if #found >= count then return found end
                    end
                end
            end
        end
    end
    return found
end

function Missions.spawnZombies(mission, def)
    local squares = Missions.insideSquares(mission.target, def.zombies)
    local made = 0
    for _, sq in ipairs(squares) do
        if type(addZombiesInOutfit) == "function" and pcall(addZombiesInOutfit, sq:getX(), sq:getY(), sq:getZ(), 1, nil, 50) then
            made = made + 1
        end
    end
    mission.zombies = made
    mission.zombiesSpawned = #squares > 0
    return made
end

function Missions.countZombies(target, radius)
    local cell = type(getCell) == "function" and getCell() or nil
    local list = cell ~= nil and Missions.rules().call(cell, "getZombieList") or nil
    if list == nil or type(list.size) ~= "function" then return 0 end
    local Gate = ProjectALife.FeatureGate
    local count = 0
    for index = 0, list:size() - 1 do
        local z = list:get(index)
        if z ~= nil and not z:isDead() then
            local npc = Gate ~= nil and type(Gate.uidOf) == "function" and Gate.uidOf(z) ~= nil
            if not npc then
                local dx, dy = z:getX() - target.x, z:getY() - target.y
                if dx * dx + dy * dy <= radius * radius and math.floor(z:getZ()) == (target.z or 0) then count = count + 1 end
            end
        end
    end
    return count
end

function Missions.placeBag(mission, def)
    local sq = Missions.insideSquares(mission.target, 1)[1]
    if sq == nil then return false end
    local ok, item = pcall(sq.AddWorldInventoryItem, sq, def.bagItem, 0.5, 0.5, 0)
    if not ok or item == nil then return false end
    item:getModData().ALifeUI2Bag = mission.bagTag
    local container = Missions.rules().call(item, "getInventory") or Missions.rules().call(item, "getItemContainer")
    if container ~= nil then
        for _, fullType in ipairs(def.bagContents) do pcall(container.AddItem, container, fullType) end
    end
    mission.bagPlaced = true
    mission.bagAt = { x = sq:getX(), y = sq:getY(), z = sq:getZ() }
    return true
end

function Missions.playerBag(player, tag)
    local inv = player ~= nil and player:getInventory() or nil
    local items = inv ~= nil and inv:getItems() or nil
    if items == nil then return nil end
    for index = 0, items:size() - 1 do
        local item = items:get(index)
        if item ~= nil and item:getModData().ALifeUI2Bag == tag then return item end
    end
    return nil
end

function Missions.takeBag(player, item)
    local inv = player:getInventory()
    pcall(function() if player:isEquipped(item) then player:removeWornItem(item) end end)
    pcall(function() if player:getPrimaryHandItem() == item then player:setPrimaryHandItem(nil) end end)
    pcall(function() if player:getSecondaryHandItem() == item then player:setSecondaryHandItem(nil) end end)
    pcall(inv.Remove, inv, item)
    if type(isServer) == "function" and isServer() and type(sendRemoveItemFromContainer) == "function" then
        pcall(sendRemoveItemFromContainer, inv, item)
    end
end

function Missions.halveBag(item)
    local container = Missions.rules().call(item, "getInventory") or Missions.rules().call(item, "getItemContainer")
    local items = container ~= nil and container:getItems() or nil
    if items == nil then return end
    local doomed = {}
    for index = 0, items:size() - 1 do
        if index % 2 == 0 then doomed[#doomed + 1] = items:get(index) end
    end
    for _, each in ipairs(doomed) do pcall(container.Remove, container, each) end
end

function Missions.removeWorldBag(target, tag)
    for dx = -26, 26 do
        for dy = -26, 26 do
            local sq = Missions.square(target.x + dx, target.y + dy, target.z or 0)
            local objects = sq ~= nil and sq:getWorldObjects() or nil
            if objects ~= nil then
                for index = objects:size() - 1, 0, -1 do
                    local object = objects:get(index)
                    local item = object ~= nil and Missions.rules().call(object, "getItem") or nil
                    if item ~= nil and item:getModData().ALifeUI2Bag == tag then
                        pcall(sq.transmitRemoveItemFromSquare, sq, object)
                        pcall(object.removeFromWorld, object)
                        pcall(object.removeFromSquare, object)
                        return true
                    end
                end
            end
        end
    end
    return false
end

function Missions.rewardList(def, name)
    local board = ProjectALife.TaskBoardData
    local table_ = board ~= nil and type(board.leftBehind) == "table" and board.leftBehind or def.rewards
    local list = table_[name]
    if type(list) ~= "table" then list = def.rewards[name] end
    return list or {}
end

function Missions.give(player, list)
    local inv = player:getInventory()
    for _, pair in ipairs(list or {}) do
        for _ = 1, pair[2] or 1 do
            local ok, item = pcall(inv.AddItem, inv, pair[1])
            if ok and item ~= nil and type(isServer) == "function" and isServer() and type(sendAddItemToContainer) == "function" then
                pcall(sendAddItemToContainer, inv, item)
            end
        end
    end
end

Missions.raiderGap = 10

Missions.slotSearch = 6

function Missions.freeNear(x, y, taken, px, py)
    for radius = 0, Missions.slotSearch do
        for dx = -radius, radius do
            for dy = -radius, radius do
                if math.max(math.abs(dx), math.abs(dy)) == radius then
                    local cx, cy = x + dx, y + dy
                    local far = px == nil or (cx - px) * (cx - px) + (cy - py) * (cy - py) >= Missions.raiderGap * Missions.raiderGap
                    local sq = far and not taken[cx .. "," .. cy] and Missions.square(cx, cy, 0) or nil
                    if sq ~= nil and Missions.rules().call(sq, "isFree", true) == true then return cx, cy end
                end
            end
        end
    end
    return x, y
end

function Missions.ring(target, radius, player)
    local slots, taken = {}, {}
    local px, py = player and player:getX(), player and player:getY()
    for index = 0, 3 do
        local angle = math.pi / 4 + index * math.pi / 2
        local sx, sy = target.x + math.cos(angle) * radius, target.y + math.sin(angle) * radius
        if px ~= nil then
            local dx, dy = sx - px, sy - py
            local d = math.sqrt(dx * dx + dy * dy)
            if d < Missions.raiderGap then
                if d < 0.5 then dx, dy, d = math.cos(angle), math.sin(angle), 1 end
                sx, sy = px + dx / d * Missions.raiderGap, py + dy / d * Missions.raiderGap
            end
        end
        local fx, fy = Missions.freeNear(math.floor(sx), math.floor(sy), taken, px, py)
        taken[fx .. "," .. fy] = true
        slots[#slots + 1] = { x = fx, y = fy, z = 0 }
    end
    return slots
end

function Missions.spawnRaiders(player, mission, def)
    local Service = ProjectALife.DebugService
    if Service == nil or type(Service.spawnEncounter) ~= "function" then return false end
    local requestId = "ui2_ambush:" .. tostring(mission.bagTag) .. ":" .. tostring(Missions.now())
    local ok, reason = pcall(Service.spawnEncounter, player, {
        requestId = requestId, profileIds = def.raiders, x = mission.target.x, y = mission.target.y, z = 0,
        slots = Missions.ring(mission.target, def.raiderRing, player), mode = "guard", playerStance = "careful",
        careful = { warnRadius = 12, closeRadius = 6, contactRadius = 2.5, contactHoldMs = 3000 },
        adminPick = true, encounterPersistent = false,
        playerKeepOut = 0,
    }, true)
    local ambush = { requestId = requestId, startedAt = Missions.now(), step = 0, session = Missions.session, uids = {} }
    mission.ambush = ambush
    if not ok then
        Missions.metrics.spawnsFailed = Missions.metrics.spawnsFailed + 1
        print("[ALIFE-UI2] ambush spawn failed: " .. tostring(reason))
        return false
    end
    if type(Service.watchGroup) == "function" then
        pcall(Service.watchGroup, requestId, function(outcome)
            if type(outcome) == "table" and type(outcome.actorUids) == "table" then
                ambush.uids = {}
                for _, uid in ipairs(outcome.actorUids) do ambush.uids[#ambush.uids + 1] = uid end
                Missions.touch()
            end
        end)
    end
    Missions.metrics.ambushes = Missions.metrics.ambushes + 1
    return true
end

function Missions.recordOf(uid)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.read) ~= "function" then return nil end
    return registry.read(uid)
end

function Missions.raidersAlive(ambush)
    local alive, leader = 0, nil
    for _, uid in ipairs(ambush.uids or {}) do
        local record = Missions.recordOf(uid)
        if record ~= nil and record.lifecycle ~= "dead" then
            alive = alive + 1
            if record.profileId == "ui2_sixmile_01" then leader = record end
        end
    end
    return alive, leader
end

function Missions.shellOf(uid)
    local Talk = ProjectALife.Talk
    if Talk ~= nil and type(Talk.shellFor) == "function" then return Talk.shellFor(uid) end
    return nil
end

function Missions.leaderSay(ambush, player, key)
    local _, leader = Missions.raidersAlive(ambush)
    if leader == nil then return end
    local shell = Missions.shellOf(leader.uid)
    local text = Missions.pick(key)
    if shell ~= nil and text ~= nil then ProjectALife.Speech.say(shell, text, { face = player, earshot = 45 }) end
end

function Missions.calmRaiders(ambush, player)
    local _, leader = Missions.raidersAlive(ambush)
    local Talk = ProjectALife.Talk
    if leader ~= nil and Talk ~= nil and type(Talk.tolerate) == "function" then
        pcall(Talk.tolerate, leader, Missions.keyOf(player), Missions.now() + 15 * 60000)
    end
end

function Missions.angerRaiders(ambush, player)
    local _, leader = Missions.raidersAlive(ambush)
    local careful = ProjectALife.ModuleCareful
    if leader ~= nil and careful ~= nil and type(careful.turnGroup) == "function" then
        pcall(careful.turnGroup, leader, Missions.shellOf(leader.uid), player, true)
    end
end

function Missions.purgeRaiders(ambush)
    local Service = ProjectALife.DebugService
    if Service == nil or type(Service.purgeActor) ~= "function" then return end
    for _, uid in ipairs(ambush.uids or {}) do
        local record = Missions.recordOf(uid)
        if record ~= nil and record.lifecycle ~= "dead" then pcall(Service.purgeActor, record, "ui2_mission_done") end
    end
    ambush.purged = true
end

function Missions.advance(entry, mission, def, stageIndex, kind)
    mission.stage = stageIndex
    local stage = def.stages[stageIndex]
    if stage ~= nil then
        local text = Missions.placeText(mission, stage.text)
        Missions.log(mission, text)
        Missions.event(entry, kind or "updated", def.title, text)
    end
    Missions.touch()
end

function Missions.resolve(entry, mission, def, outcome)
    mission.outcome = outcome
    mission.resolvedAt = Missions.now()
    if outcome == "complied" then
        mission.state = "lost"
        entry.scenes.dell = "lost"
        entry.scenes.wade = "gone"
        Missions.log(mission, "Gave the bag to the Six Mile Boys")
        Missions.event(entry, "failed", def.title, "The bag is gone. Tell Dell")
    else
        entry.scenes.wade = "gone"
        Missions.advance(entry, mission, def, 5, "updated")
    end
    Missions.touch()
end

function Missions.tickMission(player, entry, mission, def)
    local stage = def.stages[mission.stage or 1]
    if stage == nil or mission.state ~= "active" then return end
    local d = Missions.dist(player, mission.target)
    if stage.id == "reach" then
        if not mission.zombiesSpawned and d <= def.spawnZombiesAt then Missions.spawnZombies(mission, def) end
        if d <= def.reachRadius then Missions.advance(entry, mission, def, 2) end
    elseif stage.id == "clear" then
        if not mission.zombiesSpawned and d <= def.spawnZombiesAt then Missions.spawnZombies(mission, def) end
        local left = Missions.countZombies(mission.target, def.clearRadius)
        mission.left = left
        if left == 0 and d <= def.clearRadius + 10 then
            if Missions.placeBag(mission, def) then Missions.advance(entry, mission, def, 3) end
        end
    elseif stage.id == "bag" then
        if not mission.bagPlaced and d <= 30 then Missions.placeBag(mission, def) end
        if Missions.playerBag(player, mission.bagTag) ~= nil then
            entry.scenes.wade = "standoff"
            if type(entry.givers) == "table" then entry.givers.wade = nil end
            Missions.spawnRaiders(player, mission, def)
            Missions.advance(entry, mission, def, 4, "alert")
        end
    elseif stage.id == "ambush" then
        Missions.tickAmbush(player, entry, mission, def, d)
    end
end

function Missions.tickAmbush(player, entry, mission, def, d)
    local ambush = mission.ambush or {}
    local now = Missions.now()
    local hasBag = Missions.playerBag(player, mission.bagTag) ~= nil
    if ambush.session ~= Missions.session then
        Missions.resolve(entry, mission, def, hasBag and "ran" or "complied")
        return
    end
    local elapsed = now - (ambush.startedAt or now)
    local alive = Missions.raidersAlive(ambush)
    ambush.alive = alive
    if ambush.deal == nil and #(ambush.uids or {}) > 0 then
        if ambush.step == 0 and elapsed > 1500 then ambush.step = 1; Missions.leaderSay(ambush, player, "wade_open")
        elseif ambush.step == 1 and elapsed > 5000 then ambush.step = 2; Missions.leaderSay(ambush, player, "wade_demand")
        elseif ambush.step == 2 and elapsed > 11000 then ambush.step = 3; Missions.leaderSay(ambush, player, "wade_warn"); ambush.nagAt = now + 14000
        elseif ambush.step >= 3 and now >= (ambush.nagAt or 0) and d < 45 then
            ambush.nagAt = now + 14000
            Missions.leaderSay(ambush, player, "wade_nag")
        end
    end
    if #(ambush.uids or {}) > 0 and alive == 0 then
        Missions.resolve(entry, mission, def, "fought")
    elseif ambush.deal ~= nil then
        if ambush.deal == "complied" then Missions.resolve(entry, mission, def, "complied")
        elseif d > 30 or now - (ambush.dealAt or now) > 20000 then Missions.resolve(entry, mission, def, ambush.deal) end
    elseif not hasBag and d > def.complyRadius then
        Missions.removeWorldBag(mission.target, mission.bagTag)
        Missions.calmRaiders(ambush, player)
        Missions.resolve(entry, mission, def, "complied")
    elseif hasBag and d > def.escapeRadius then
        Missions.resolve(entry, mission, def, "ran")
    elseif elapsed > 20000 and #(ambush.uids or {}) == 0 then
        Missions.resolve(entry, mission, def, hasBag and "ran" or "complied")
    end
end

function Missions.cleanup(player, mission)
    local ambush = mission.ambush
    if ambush == nil or ambush.purged == true or mission.outcome == nil then return end
    if mission.outcome == "fought" then ambush.purged = true; return end
    if Missions.dist(player, mission.target) > 60 then Missions.purgeRaiders(ambush) end
end

function Missions.say(shell, player, key, vars)
    local text = Missions.pick(key)
    if text == nil then return nil end
    text = Missions.rules().fill(text, vars)
    if type(vars) == "table" and vars.tail ~= nil then text = text .. ".. " .. vars.tail end
    ProjectALife.Speech.say(shell, text, { face = player })
    return text
end

Missions.reply = {}

function Missions.reply.UI2_DELL_WHAT(c)
    if c.read.aiming then return Missions.say(c.shell, c.player, "dell_what_aimed") end
    c.entry.scenes.dell = "offer"
    if c.read.bleeding > 0 then return Missions.say(c.shell, c.player, "dell_what_bleeding") end
    if c.read.law then return Missions.say(c.shell, c.player, "dell_what_badge") end
    return Missions.say(c.shell, c.player, "dell_what")
end

function Missions.reply.UI2_DELL_WHY(c) return Missions.say(c.shell, c.player, "dell_why") end

function Missions.reply.UI2_DELL_PAY(c)
    if (c.read.rep or 0) >= 40 then return Missions.say(c.shell, c.player, "dell_pay_good") end
    if (c.read.rep or 0) <= -40 then return Missions.say(c.shell, c.player, "dell_pay_bad") end
    return Missions.say(c.shell, c.player, "dell_pay")
end

function Missions.reply.UI2_DELL_ACCEPT(c)
    if c.read.aiming then return Missions.say(c.shell, c.player, "dell_what_aimed") end
    local def = Missions.defs().missions.left_behind
    local target = Missions.findTarget(c.player:getX(), c.player:getY())
    if target == nil then return Missions.say(c.shell, c.player, "dell_accept_none") end
    local mission = { id = def.id, state = "active", stage = 1, target = target, startedAt = Missions.now(),
        giverUid = c.record.uid, bagTag = tostring(c.entry.key) .. ":" .. def.id .. ":" .. tostring(Missions.now()), log = {} }
    if Missions.guideOn() and c.shell ~= nil and type(c.shell.getX) == "function" then
        mission.home = { x = c.shell:getX(), y = c.shell:getY() }
    end
    c.entry.missions[def.id] = mission
    c.entry.scenes.dell = "active"
    c.entry.tracked = def.id
    Missions.metrics.started = Missions.metrics.started + 1
    Missions.log(mission, "Took the job from Dell Tolliver")
    Missions.log(mission, Missions.placeText(mission, def.stages[1].text))
    Missions.event(c.entry, "new", def.title, Missions.placeText(mission, def.stages[1].text))
    local key = "dell_accept"
    if c.read.bleeding > 0 or c.read.health < 55 then key = "dell_accept_hurt" elseif c.read.armed then key = "dell_accept_armed" end
    return Missions.say(c.shell, c.player, key, Missions.vars(c.player, mission))
end

function Missions.reply.UI2_DELL_NO(c)
    c.entry.scenes.dell = "declined"
    return Missions.say(c.shell, c.player, "dell_no")
end

function Missions.reply.UI2_DELL_BACK(c)
    c.entry.scenes.dell = "offer"
    return Missions.say(c.shell, c.player, "dell_back")
end

function Missions.reply.UI2_DELL_WHERE(c)
    local mission = c.entry.missions.left_behind
    return Missions.say(c.shell, c.player, "dell_where", Missions.vars(c.player, mission))
end

function Missions.reply.UI2_DELL_QUIT(c)
    local mission = c.entry.missions.left_behind
    if mission ~= nil then
        mission.state = "abandoned"
        Missions.log(mission, "Gave the job up")
        Missions.event(c.entry, "failed", Missions.defs().missions.left_behind.title, "You gave the job up")
        if mission.ambush ~= nil then Missions.purgeRaiders(mission.ambush) end
    end
    c.entry.scenes.dell = "declined"
    return Missions.say(c.shell, c.player, "dell_quit")
end

function Missions.reply.UI2_DELL_GIVE(c)
    local def = Missions.defs().missions.left_behind
    local mission = c.entry.missions.left_behind
    local bag = mission ~= nil and Missions.playerBag(c.player, mission.bagTag) or nil
    if bag == nil then return nil end
    Missions.takeBag(c.player, bag)
    if mission.outcome == nil and mission.ambush ~= nil then mission.outcome = "ran" end
    local outcome = mission.outcome or "clean"
    local key = "dell_give_" .. outcome
    if Missions.defs().lines[key] == nil then key = "dell_give_clean" end
    Missions.give(c.player, Missions.rewardList(def, outcome == "split" and "split" or "full"))
    mission.state = "done"
    mission.stage = #def.stages + 1
    c.entry.scenes.dell = "done"
    Missions.metrics.completed = Missions.metrics.completed + 1
    Missions.log(mission, "Handed Earl's bag to Dell")
    Missions.event(c.entry, "complete", def.title, "Task complete")
    return Missions.say(c.shell, c.player, key)
end

function Missions.reply.UI2_DELL_LOST(c)
    local mission = c.entry.missions.left_behind
    if mission ~= nil then
        mission.state = "failed"
        Missions.log(mission, "Told Dell the bag is gone")
        Missions.give(c.player, Missions.rewardList(Missions.defs().missions.left_behind, "lost"))
        Missions.event(c.entry, "complete", Missions.defs().missions.left_behind.title, "Task over")
    end
    c.entry.scenes.dell = "done"
    return Missions.say(c.shell, c.player, "dell_lost")
end

function Missions.reply.UI2_DELL_AFTER(c) return Missions.say(c.shell, c.player, "dell_after") end

function Missions.ambushOf(entry)
    local mission = entry.missions.left_behind
    if mission == nil or mission.state ~= "active" then return nil end
    local stage = Missions.defs().missions.left_behind.stages[mission.stage or 1]
    if stage == nil or stage.id ~= "ambush" or mission.ambush == nil then return nil end
    return mission, mission.ambush
end

function Missions.reply.UI2_WADE_GIVE(c)
    local mission, ambush = Missions.ambushOf(c.entry)
    if mission == nil then return nil end
    local bag = Missions.playerBag(c.player, mission.bagTag)
    if bag == nil then return nil end
    Missions.takeBag(c.player, bag)
    ambush.deal, ambush.dealAt = "complied", Missions.now()
    Missions.calmRaiders(ambush, c.player)
    return Missions.say(c.shell, c.player, "wade_give")
end

function Missions.reply.UI2_WADE_BLUFF(c)
    local mission, ambush = Missions.ambushOf(c.entry)
    if mission == nil then return nil end
    local chance = Missions.rules().bluffChance(c.read, Missions.raidersAlive(ambush))
    if Missions.roll(100) < chance then
        ambush.deal, ambush.dealAt = "talked", Missions.now()
        Missions.calmRaiders(ambush, c.player)
        return Missions.say(c.shell, c.player, "wade_bluff_ok")
    end
    local text = Missions.say(c.shell, c.player, "wade_bluff_fail")
    Missions.angerRaiders(ambush, c.player)
    c.entry.scenes.wade = "gone"
    return text
end

function Missions.reply.UI2_WADE_SPLIT(c)
    local mission, ambush = Missions.ambushOf(c.entry)
    if mission == nil then return nil end
    local bag = Missions.playerBag(c.player, mission.bagTag)
    if bag == nil then return nil end
    Missions.halveBag(bag)
    ambush.deal, ambush.dealAt = "split", Missions.now()
    Missions.calmRaiders(ambush, c.player)
    return Missions.say(c.shell, c.player, "wade_split")
end

function Missions.reply.UI2_WADE_WHO(c) return Missions.say(c.shell, c.player, "wade_who") end

function Missions.reply.UI2_WADE_REFUSE(c)
    local mission, ambush = Missions.ambushOf(c.entry)
    if mission == nil then return nil end
    local text = Missions.say(c.shell, c.player, "wade_refuse")
    Missions.angerRaiders(ambush, c.player)
    c.entry.scenes.wade = "gone"
    return text
end

function Missions.answer(rowId, record, shell, player, context, now)
    local Defs = Missions.defs()
    local row = Defs.row(rowId)
    if row == nil or type(record) ~= "table" then return nil end
    local scene = Defs.scenes[row.scene]
    if scene == nil or record.factionId ~= scene.faction then return nil end
    if scene.profile ~= nil and record.profileId ~= scene.profile then return nil end
    local entry = Missions.entry(player)
    if entry == nil then return nil end
    entry.givers = type(entry.givers) == "table" and entry.givers or {}
    Missions.dropGoneGivers(entry)
    local giver = entry.givers[row.scene]
    if giver ~= nil and giver ~= record.uid then
        Missions.sync(player)
        return nil
    end
    if row.nodes[Missions.node(entry, row.scene)] ~= true then
        Missions.sync(player)
        return nil
    end
    local handler = Missions.reply[rowId]
    if handler == nil then return nil end
    local c = { entry = entry, record = record, shell = shell, player = player, read = Missions.rules().readPlayer(player), now = now }
    local ok, text = pcall(handler, c)
    if not ok then
        print("[ALIFE-UI2] mission reply " .. tostring(rowId) .. " failed: " .. string.sub(tostring(text), 1, 160))
        return nil
    end
    entry.givers[row.scene] = record.uid
    Missions.metrics.answered = Missions.metrics.answered + 1
    Missions.touch()
    Missions.sync(player)
    if text == nil then return nil end
    return text, "answered"
end

function Missions.dropGoneGivers(entry)
    if type(entry.givers) ~= "table" then return end
    for sceneId, uid in pairs(entry.givers) do
        local record = Missions.recordOf(uid)
        if record == nil or record.lifecycle == "dead" then entry.givers[sceneId] = nil end
    end
end

function Missions.installHandlers()
    local Talk = ProjectALife.Talk
    if Talk == nil or type(Talk.choiceHandlers) ~= "table" then return false end
    for _, row in ipairs(Missions.defs().rows) do
        local id = row.id
        Talk.choiceHandlers[id] = function(record, shell, player, context, now)
            return Missions.answer(id, record, shell, player, context, now)
        end
    end
    return true
end

function Missions.guideOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("journalui_task") == true
end

function Missions.guidePoint(mission, def)
    local place = mission.target
    if not Missions.guideOn() or mission.home == nil then return place end
    local back = mission.state == "lost" or (mission.state == "active" and mission.stage == #def.stages)
    if not back then return place end
    local shell = mission.giverUid ~= nil and Missions.shellOf(mission.giverUid) or nil
    if shell ~= nil and type(shell.getX) == "function" then return { x = shell:getX(), y = shell:getY() } end
    return mission.home
end

function Missions.pointOut(mission, def)
    local point = Missions.guidePoint(mission, def)
    if point == nil then return nil end
    return { x = point.x, y = point.y }
end

function Missions.payload(player, entry)
    local Defs = Missions.defs()
    local out = { scenes = {}, givers = {}, missions = {}, events = entry.events, tracked = entry.tracked }
    for id, node in pairs(entry.scenes) do out.scenes[id] = node end
    Missions.dropGoneGivers(entry)
    for id, uid in pairs(entry.givers or {}) do out.givers[id] = uid end
    for id, mission in pairs(entry.missions) do
        local def = Defs.missions[id]
        if def ~= nil then
            local vars = Missions.vars(player, mission)
            local stages = {}
            for index, stage in ipairs(def.stages) do
                stages[index] = { text = Missions.rules().fill(stage.text, vars), detail = Missions.rules().fill(stage.detail or "", vars),
                    done = index < (mission.stage or 1) or mission.state == "done", current = index == mission.stage and mission.state == "active",
                    optional = stage.optional == true }
            end
            local remaining = nil
            if def.limitMs ~= nil and mission.state == "active" and mission.startedAt ~= nil then
                remaining = math.max(0, def.limitMs - (Missions.now() - mission.startedAt))
            end
            out.missions[id] = { id = id, title = def.title, summary = Missions.rules().fill(def.summary, vars),
                state = mission.state, stage = mission.stage,
                stages = stages, target = Missions.pointOut(mission, def),
                outcome = mission.outcome, left = mission.left, log = mission.log,
                hasBag = mission.bagTag ~= nil and Missions.playerBag(player, mission.bagTag) ~= nil,
                raidersLeft = mission.ambush ~= nil and mission.ambush.alive or nil, limitMs = def.limitMs, remainingMs = remaining }
        end
    end
    local board = ProjectALife.TaskBoard
    if board ~= nil and type(board.decorate) == "function" then board.decorate(player, out) end
    local radio = ProjectALife.RadioMissions
    if radio ~= nil then radio.decorate(player, out) end
    Defs.decorateWhere(out, player)
    return out
end

function Missions.send(player, command, payload)
    if type(isServer) == "function" and isServer() then
        sendServerCommand(player, "ProjectALife", command, payload)
    elseif ProjectALife.UI2MissionsReceive ~= nil then
        ProjectALife.UI2MissionsReceive("ProjectALife", command, payload)
    end
end

function Missions.digest(entry, payload, player)
    local digest = tostring(entry.eventSeq) .. "|" .. tostring(entry.tracked)
    if ProjectALife.RadioMissions ~= nil then digest = digest .. ProjectALife.RadioMissions.digest(player) end
    if ProjectALife.TaskBoard ~= nil and type(ProjectALife.TaskBoard.digest) == "function" then digest = digest .. ProjectALife.TaskBoard.digest(player) end
    for id, node in pairs(payload.scenes) do digest = digest .. "|" .. id .. "=" .. tostring(node) end
    for id, uid in pairs(payload.givers or {}) do digest = digest .. "|g" .. id .. "=" .. tostring(uid) end
    for id, m in pairs(payload.missions) do
        digest = digest .. "|" .. id .. ":" .. tostring(m.state) .. ":" .. tostring(m.stage) .. ":" .. tostring(m.left)
            .. ":" .. tostring(m.hasBag) .. ":" .. tostring(m.raidersLeft) .. ":" .. tostring(m.outcome)
    end
    return digest
end

function Missions.sync(player, onlyIfChanged)
    local entry = Missions.peek(player)
    if entry == nil then
        local radio = ProjectALife.RadioMissions
        local state = { scenes = {}, missions = {}, events = {} }
        local board = ProjectALife.TaskBoard
        if board ~= nil and type(board.decorate) == "function" then board.decorate(player, state) end
        if radio ~= nil then radio.decorate(player, state) end
        local has = false
        for _ in pairs(state.missions) do has = true end
        if onlyIfChanged ~= true or has then Missions.send(player, "ui2MissionState", state) end
        return
    end
    local payload = Missions.payload(player, entry)
    local digest = Missions.digest(entry, payload, player)
    Missions.lastDigest = Missions.lastDigest or {}
    if onlyIfChanged == true and Missions.lastDigest[entry.key] == digest then return end
    Missions.lastDigest[entry.key] = digest
    Missions.metrics.synced = Missions.metrics.synced + 1
    Missions.send(player, "ui2MissionState", payload)
end

function Missions.players()
    local list = {}
    if type(isServer) == "function" and isServer() and type(getOnlinePlayers) == "function" then
        local online = getOnlinePlayers()
        for index = 0, online:size() - 1 do list[#list + 1] = online:get(index) end
    elseif type(getNumActivePlayers) == "function" then
        for index = 0, getNumActivePlayers() - 1 do
            local player = getSpecificPlayer(index)
            if player ~= nil then list[#list + 1] = player end
        end
    end
    return list
end

function Missions.tick()
    local now = Missions.now()
    if now - Missions.lastTick < Missions.tickMs and now >= Missions.lastTick then return end
    Missions.lastTick = now
    local Speech = ProjectALife.Speech
    if Speech ~= nil and type(Speech.authoritative) == "function" and not Speech.authoritative() then return end
    if Missions.handlersInstalled ~= true then Missions.handlersInstalled = Missions.installHandlers() end
    if Missions.peekStore() == nil then return end
    local Defs = Missions.defs()
    for _, player in ipairs(Missions.players()) do
        if not player:isDead() then
            local entry = Missions.peek(player)
            if entry ~= nil then
                for id, mission in pairs(entry.missions) do
                    local def = Defs.missions[id]
                    if def ~= nil then
                        if mission.state == "active" then Missions.tickMission(player, entry, mission, def) end
                        Missions.cleanup(player, mission)
                    end
                end
                Missions.sync(player, true)
            end
        end
    end
end

function Missions.decorated(player, id)
    local board = ProjectALife.TaskBoard
    if board ~= nil and type(board.owns) == "function" and board.owns(player, id) then return true end
    local radio = ProjectALife.RadioMissions
    local experiments = ProjectALife.Experiments
    if radio == nil or type(id) ~= "string" or experiments == nil or experiments.enabled("ending5_track") ~= true then return false end
    local probe = { scenes = {}, missions = {}, events = {} }
    pcall(radio.decorate, player, probe)
    return probe.missions[id] ~= nil
end

function Missions.trackExternal(player, id)
    if not Missions.decorated(player, id) then return false end
    local entry = Missions.entry(player)
    if entry == nil then return false end
    entry.tracked = id
    Missions.touch()
    Missions.sync(player)
    return true
end

function Missions.onClientCommand(module, command, player, args)
    if module ~= "ProjectALife" or Missions.commands[command] ~= true or player == nil then return end
    if (ProjectALife.Features ~= nil and not ProjectALife.Features.on("Quests")) then return end
    local entry = Missions.peek(player)
    if command == "ui2MissionTrack" and type(args) == "table" and type(args.id) == "string" then
        if entry == nil and Missions.decorated(player, args.id) then entry = Missions.entry(player) end
        if entry ~= nil and (entry.missions[args.id] ~= nil or args.id == "none" or Missions.decorated(player, args.id)) then
            entry.tracked = args.id
            Missions.touch()
        end
    end
    Missions.sync(player)
end

ProjectALife.UI2MissionServerCommand = Missions.onClientCommand

function Missions.boot()
    Missions.session = Missions.now()
    Missions.handlersInstalled = Missions.installHandlers()
end

Missions.boot()

if type(Events) == "table" then
    if Events.OnTick ~= nil then
        local missionTick = function()
            local ok, err = pcall(Missions.tick)
            if not ok then
                Missions.faults = (Missions.faults or 0) + 1
                if Missions.faults <= 3 then print("[ALIFE-UI2] mission tick failed: " .. string.sub(tostring(err), 1, 160)) end
            end
        end
        if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeMissionService", missionTick) else Events.OnTick.Add(missionTick) end
    end
    if Events.OnClientCommand ~= nil then Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:Missions.onClientCommand", Missions.onClientCommand) or Missions.onClientCommand) end
end

return Missions
