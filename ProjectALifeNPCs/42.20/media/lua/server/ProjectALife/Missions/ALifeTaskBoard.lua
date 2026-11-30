require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifePersistence"
require "ProjectALife/Talk/ALifeTalkRowHook"
require "ProjectALife/Talk/ALifeFactionTalkServer"
require "ProjectALife/Talk/ALifeTalkRowHookServer"
require "ProjectALife/Talk/ALifeTalkOrders"
require "ProjectALife/Missions/ALifeTaskBoardData"
require "ProjectALife/Missions/ALifeTaskBoardRules"
require "ProjectALife/Missions/ALifeTaskBoardRows"
require "ProjectALife/Missions/ALifeMissionRules"
require "ProjectALife/Missions/ALifeMissionService"

ProjectALife = ProjectALife or {}

local Hook = ProjectALife.TalkRowHook
local HS = ProjectALife.TalkRowHookServer
local FS = ProjectALife.FactionTalkServer
local Rows = ProjectALife.TaskBoardRows
local Rules = ProjectALife.TaskBoardRules
local Data = ProjectALife.TaskBoardData

local Board = {
    world = {}, live = {}, lastTickMs = 0, lastScanMs = 0, scanMs = 30000, memory = nil, digests = {},
    metrics = { offered = 0, accepted = 0, declined = 0, completed = 0, failed = 0, stale = 0, situations = 0, steps = 0, spawned = 0, failedBy = {} },
}
ProjectALife.TaskBoard = Board

local W = Board.world

function Board.on()
    if (ProjectALife.Features ~= nil and not ProjectALife.Features.on("Quests")) then return false end
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("tasks30_board") == true
end

function Board.situationsOn()
    local lab = ProjectALife.Experiments
    return Board.on() and lab ~= nil and lab.enabled("tasks30_situations") == true
end

function Board.reset()
    Board.live, Board.lastTickMs, Board.lastScanMs, Board.memory, Board.digests = {}, 0, 0, nil, {}
    Board.metrics = { offered = 0, accepted = 0, declined = 0, completed = 0, failed = 0, stale = 0, situations = 0, steps = 0, spawned = 0, failedBy = {} }
end

function W.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function W.call(object, method, ...)
    return ProjectALife.MissionRules.call(object, method, ...)
end

function W.hours()
    local game = type(getGameTime) == "function" and getGameTime() or nil
    return tonumber(W.call(game, "getWorldAgeHours")) or 0
end

function W.pos(player)
    local x = tonumber(W.call(player, "getX"))
    local y = tonumber(W.call(player, "getY"))
    if x == nil or y == nil then return nil end
    return { x = x, y = y, z = tonumber(W.call(player, "getZ")) or 0 }
end

function W.dead(player)
    return W.call(player, "isDead") == true
end

function W.filled(item)
    local container = W.call(item, "getFluidContainer")
    if container == nil then return false end
    return W.call(container, "isEmpty") == false
end

function W.rowOn(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function W.freshMeat(item)
    local full = W.call(item, "getFullType")
    local kind = W.call(item, "getFoodType")
    local known = type(full) == "string" and Data.meatTypes[full] == true
    if not known and not (type(kind) == "string" and Data.meatFoodTypes[kind] == true) then return false end
    if W.call(item, "isCooked") == true or W.call(item, "isBurnt") == true or W.call(item, "isRotten") == true then return false end
    local age, off = tonumber(W.call(item, "getAge")), tonumber(W.call(item, "getOffAgeMax"))
    if age ~= nil and off ~= nil and off > 0 and age >= off then return false end
    if not known and W.call(item, "isbDangerousUncooked") == false then return false end
    return true
end

W.bottleLitres = 1.0

function W.pureWater(fluid)
    if type(Fluid) ~= "table" and type(Fluid) ~= "userdata" then return false end
    local water = Fluid.Water
    if water == nil then return false end
    return W.call(fluid, "isPureFluid", water) == true
end

function W.waterSources(player)
    local out = {}
    local inventory = W.call(player, "getInventory")
    if inventory == nil then return out end
    local all = {}
    W.walk(inventory, all, 0)
    for _, item in ipairs(all) do
        local fluid = W.call(item, "getFluidContainer")
        if fluid ~= nil and W.call(fluid, "isEmpty") == false and W.pureWater(fluid) then
            local litres = tonumber(W.call(fluid, "getAmount"))
            if litres ~= nil and litres > 0 then out[#out + 1] = { item = item, fluid = fluid, litres = litres } end
        end
    end
    return out
end

function W.waterBottles(player)
    local total = 0
    for _, source in ipairs(W.waterSources(player)) do total = total + source.litres end
    return total / W.bottleLitres
end

function W.takeWater(player, bottles)
    local need = bottles * W.bottleLitres
    local sources = W.waterSources(player)
    local total = 0
    for _, source in ipairs(sources) do total = total + source.litres end
    if total < need - 0.000001 then return false end
    table.sort(sources, function(a, b) return a.litres < b.litres end)
    for _, source in ipairs(sources) do
        if need <= 0.000001 then break end
        local use = math.min(source.litres, need)
        local left = source.litres - use
        if left < 0.0001 then left = 0 end
        W.call(source.fluid, "adjustAmount", left)
        if type(isServer) == "function" and isServer() and type(source.item.syncItemFields) == "function" then pcall(source.item.syncItemFields, source.item) end
        need = need - use
    end
    return true
end

function W.walk(container, out, depth)
    local list = W.call(container, "getItems")
    local size = tonumber(W.call(list, "size")) or 0
    for index = 0, size - 1 do
        local item = W.call(list, "get", index)
        if item ~= nil then
            out[#out + 1] = item
            local inner = W.call(item, "getInventory")
            if inner ~= nil and depth < 4 then W.walk(inner, out, depth + 1) end
        end
    end
end

function W.matching(player, types, filled)
    local found = {}
    local inventory = W.call(player, "getInventory")
    if inventory == nil then return found end
    if types.rawMeat == true then
        if W.rowOn("quest_meat_match") then
            local all = {}
            W.walk(inventory, all, 0)
            for _, item in ipairs(all) do
                if W.freshMeat(item) then found[#found + 1] = item end
            end
            return found
        end
        types = Data.meatLegacy
    end
    for _, typeId in ipairs(types) do
        local list = W.call(inventory, "getAllTypeRecurse", typeId)
        local size = tonumber(W.call(list, "size")) or 0
        for index = 0, size - 1 do
            local item = W.call(list, "get", index)
            if item ~= nil and (filled ~= true or W.filled(item)) then found[#found + 1] = item end
        end
    end
    return found
end

function W.count(player, types, filled, water)
    if water == true and W.rowOn("quest_water_match") then return W.waterBottles(player) end
    return #W.matching(player, types, filled)
end

function W.take(player, types, count, filled, water)
    if water == true and W.rowOn("quest_water_match") then return W.takeWater(player, count) end
    local found = W.matching(player, types, filled)
    if #found < count then return false end
    for index = 1, count do
        local item = found[index]
        local container = W.call(item, "getContainer") or W.call(player, "getInventory")
        if container ~= nil then
            W.call(container, "Remove", item)
            if type(isServer) == "function" and isServer() and type(sendRemoveItemFromContainer) == "function" then
                pcall(sendRemoveItemFromContainer, container, item)
            end
        end
    end
    return true
end

function W.give(player, list)
    local missions = ProjectALife.MissionService
    if missions == nil or type(missions.give) ~= "function" then return false end
    missions.give(player, list)
    return true
end

function W.poi(x, y, radius, names)
    local poi = ProjectALife.POI
    if poi == nil or type(poi.search) ~= "function" then return {} end
    local ok, rows = pcall(poi.search, x, y, radius, names)
    if ok and type(rows) == "table" then return rows end
    return {}
end

function W.zombies(site, radius)
    local missions = ProjectALife.MissionService
    if missions == nil then return 0 end
    local ok, count = pcall(missions.countZombies, { x = site.x, y = site.y, z = 0 }, radius)
    if ok then return tonumber(count) or 0 end
    return 0
end

function W.spawn(site, count)
    local missions = ProjectALife.MissionService
    if missions == nil or type(missions.spawnZombies) ~= "function" then return 0 end
    local ok, made = pcall(missions.spawnZombies, { target = { x = site.x, y = site.y, z = 0 } }, { zombies = count })
    made = ok and tonumber(made) or 0
    Board.metrics.spawned = Board.metrics.spawned + made
    return made
end

function W.noise(site)
    local world = ProjectALife.SituationsWorld
    if world == nil or type(world.lure) ~= "function" then return false end
    return world.lure(site.x, site.y, 0)
end

function W.record(uid)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.read) ~= "function" or uid == nil then return nil end
    return registry.read(uid)
end

function W.status(player, record)
    local reputation = ProjectALife.Reputation
    if reputation == nil or type(reputation.statusFor) ~= "function" or record == nil then return nil end
    local ok, status = pcall(reputation.statusFor, player, record)
    if ok then return status end
    return nil
end

function W.playerKey(player)
    return ProjectALife.Speech.playerKey(player)
end

function W.playerByKey(key)
    local orders = ProjectALife.TalkOrders
    if orders ~= nil and type(orders.playerByKey) == "function" then return orders.playerByKey(key) end
    return nil
end

function W.players()
    local locator = ProjectALife.PlayerLocator
    if locator == nil or type(locator.list) ~= "function" then return {} end
    return locator.list()
end

function W.deed(kind, record, player)
    local personal = ProjectALife.PersonalRep
    if personal == nil or type(personal.onOpinion) ~= "function" then return false end
    return personal.onOpinion(kind, record, player) == true
end

function W.bump(record, player, delta, why)
    if FS == nil or type(FS.bump) ~= "function" then return false end
    return FS.bump(record, player, delta, why) == true
end

-- quest_rep_credit: a finished job pays a clear opinion gain and a personal deed with a token of its own per job
W.questOpinion = 6
function W.jobCredit(record, player, factionId, token, opinion, why)
    if not W.rowOn("quest_rep_credit") then return false end
    if record ~= nil then
        W.bump(record, player, math.max(tonumber(opinion) or 0, W.questOpinion), why or "You did the job")
        factionId = factionId or record.factionId
    end
    local personal, reputation = ProjectALife.PersonalRep, ProjectALife.Reputation
    local key = nil
    if reputation ~= nil and type(reputation.playerKey) == "function" then key = reputation.playerKey(player) end
    if key ~= nil and token ~= nil and personal ~= nil and type(personal.onDeed) == "function" then
        local uid = nil
        if record ~= nil then uid = record.uid end
        personal.onDeed("party_task", key, factionId, uid, "job:" .. tostring(token))
    end
    local home = ProjectALife.Talk5HomeServer
    if record ~= nil and home ~= nil and type(home.deedContact) == "function" then home.deedContact(record, player) end
    Board.metrics.credited = (Board.metrics.credited or 0) + 1
    return true
end

-- quest_giver_keep: memory.questKeep[playerKey] = untilHours keeps a giver out of the far cleaner and the dormant TTL
W.keepCapHours = 72
function W.keepGiver(uid, player, untilHours)
    if uid == nil or not W.rowOn("quest_giver_keep") then return false end
    local key, talk = W.playerKey(player), ProjectALife.Talk
    if key == nil or talk == nil or type(talk.writeMemory) ~= "function" then return false end
    local hours = W.hours()
    local stamp = math.min(tonumber(untilHours) or (hours + W.keepCapHours), hours + W.keepCapHours)
    return talk.writeMemory(uid, function(memory)
        local keep = type(memory.questKeep) == "table" and memory.questKeep or {}
        keep[tostring(key)] = stamp
        memory.questKeep = keep
    end) == true
end

function W.dropGiver(uid, player)
    local record = uid ~= nil and W.record(uid) or nil
    local memory = record ~= nil and type(record.memory) == "table" and record.memory or nil
    local key = player ~= nil and W.playerKey(player) or nil
    if memory == nil or key == nil or type(memory.questKeep) ~= "table" or memory.questKeep[tostring(key)] == nil then return false end
    local talk = ProjectALife.Talk
    if talk == nil or type(talk.writeMemory) ~= "function" then return false end
    return talk.writeMemory(uid, function(m)
        if type(m.questKeep) ~= "table" then return end
        m.questKeep[tostring(key)] = nil
        local left = false
        for _ in pairs(m.questKeep) do
            left = true
            break
        end
        if not left then m.questKeep = nil end
    end) == true
end

function W.kept(memory)
    if type(memory) ~= "table" or type(memory.questKeep) ~= "table" or not W.rowOn("quest_giver_keep") then return false end
    local hours = W.hours()
    for _, untilHours in pairs(memory.questKeep) do
        if (tonumber(untilHours) or 0) > hours then return true end
    end
    return false
end

function W.sync(player)
    local missions = ProjectALife.MissionService
    if missions ~= nil and type(missions.sync) == "function" then pcall(missions.sync, player) end
end

function W.event(player, kind, title, text)
    local missions = ProjectALife.MissionService
    if missions == nil or type(missions.entry) ~= "function" then return false end
    local entry = missions.entry(player)
    if entry == nil then return false end
    missions.event(entry, kind, title, text)
    missions.touch()
    return true
end

function Board.store()
    local persistence = ProjectALife.Persistence
    local bucket = persistence ~= nil and type(persistence.bucket) == "function" and persistence.bucket("taskboard", { byPlayer = {} }) or nil
    if type(bucket) ~= "table" then
        Board.memory = Board.memory or { byPlayer = {} }
        return Board.memory
    end
    bucket.byPlayer = type(bucket.byPlayer) == "table" and bucket.byPlayer or {}
    return bucket
end

function Board.touch()
    local persistence = ProjectALife.Persistence
    if persistence ~= nil and type(persistence.touch) == "function" then pcall(persistence.touch) end
end

function Board.fresh()
    return { done = {}, unlocks = {}, recent = {}, groups = {}, counts = { done = 0, failed = 0 }, seq = 0 }
end

function Board.entry(player)
    local key = W.playerKey(player)
    if key == nil then return nil end
    local store = Board.store()
    local entry = store.byPlayer[key]
    if type(entry) ~= "table" then
        entry = Board.fresh()
        store.byPlayer[key] = entry
    end
    entry.done = type(entry.done) == "table" and entry.done or {}
    entry.unlocks = type(entry.unlocks) == "table" and entry.unlocks or {}
    entry.recent = type(entry.recent) == "table" and entry.recent or {}
    entry.groups = type(entry.groups) == "table" and entry.groups or {}
    entry.counts = type(entry.counts) == "table" and entry.counts or { done = 0, failed = 0 }
    entry.key = key
    return entry
end

function Board.peek(player)
    local key = W.playerKey(player)
    local store = Board.store()
    local entry = key ~= nil and store.byPlayer[key] or nil
    if type(entry) ~= "table" then return nil end
    return Board.entry(player)
end

function Board.groupKey(record)
    local memory = type(record.memory) == "table" and record.memory or {}
    return tostring(memory.groupId or record.factionId or record.uid)
end

function Board.giverOk(record, player)
    local memory = type(record.memory) == "table" and record.memory or {}
    if memory.companion ~= nil or memory.taskGiver ~= nil or memory.encounterKind ~= nil or memory.visit ~= nil or memory.guest ~= nil then return false end
    local companions = ProjectALife.CompanionRules
    if companions ~= nil and type(companions.devHidden) == "function" and companions.devHidden(record, player) then return false end
    return true
end

function Board.giverGone(job)
    if job.giver == nil then return false end
    local record = W.record(job.giver)
    return record == nil or record.lifecycle == "dead"
end

function Board.factionLeft(job)
    local registry = ProjectALife.ActorRegistry
    if job.faction == nil or registry == nil or type(registry.each) ~= "function" then return false end
    local found = false
    registry.each(function(record)
        if record.factionId == job.faction and record.lifecycle ~= "dead" then found = true return true end
    end)
    return found
end

function Board.holder(job, record)
    if job.giver == record.uid then return true end
    if not W.rowOn("audtalk_task_handin") or record.lifecycle ~= "active" or job.faction == nil then return false end
    return record.factionId == job.faction and Board.giverGone(job)
end

function Board.provider(ctx)
    if not Board.on() or ctx.player == nil or type(ctx.record) ~= "table" then return nil end
    local entry = Board.entry(ctx.player)
    if entry == nil then return nil end
    local hours = W.hours()
    local record = ctx.record
    local facts = {}
    local job = entry.job
    if type(job) == "table" then
        local mine = Board.holder(job, record)
        facts.job = { id = job.id, state = job.state }
        facts.nudge = mine and (job.state == "active" or job.state == "ready")
        if mine and job.state == "ready" then facts.reportId = Rows.reportId(job.id) end
        return facts
    end
    local offer = entry.offer
    if type(offer) == "table" and hours >= (tonumber(offer.untilHours) or 0) then
        entry.offer = nil
        Board.metrics.stale = Board.metrics.stale + 1
        offer = nil
    end
    if type(offer) == "table" then
        if offer.giver == record.uid then
            local def = Data.byId[offer.task]
            local styles = {}
            for _, style in ipairs(def ~= nil and Rules.styleList(def) or {}) do
                if style ~= "own" or Rules.canOwn(def, W, ctx.player) then styles[style] = true end
            end
            facts.offer = { task = offer.task, styles = styles, worth = offer.worth == true }
        end
        return facts
    end
    if not Board.giverOk(record, ctx.player) or not Rules.groupReady(entry, Board.groupKey(record), hours) then return facts end
    local day = math.floor(hours / 12)
    local def = Rules.pick({ group = ctx.group, repLevel = ctx.repLevel, entry = entry, hours = hours }, tostring(record.uid) .. ":" .. day)
    if def ~= nil then facts.askId = Rows.askId(def.id) end
    return facts
end

Hook.provider("taskboard", Board.provider)

function Board.say(ctx, key, vars)
    return HS.say(ctx, key, vars)
end

function Board.keyFor(id, name)
    return "TB_" .. string.upper(id) .. "." .. name
end

function Board.markLive(player)
    local key = W.playerKey(player)
    if key ~= nil then Board.live[key] = true end
end

function Board.toast(player, kind, title, text)
    W.event(player, kind, title, text)
end

function Board.stepText(job, def, index, pos)
    local path = def.paths[job.style]
    local step = path ~= nil and path.steps[index] or nil
    if step == nil then return "Report back" end
    return ProjectALife.MissionRules.fill(step.label, Rules.vars(job, index, pos))
end

function Board.handleAsk(rowDef, record, shell, player, ctx, now)
    local entry = Board.entry(player)
    local facts = Hook.facts(ctx, "taskboard")
    local def = Data.byId[rowDef.task]
    if entry == nil or def == nil or facts == nil or facts.askId ~= rowDef.id or entry.job ~= nil then return nil end
    local hours = W.hours()
    local anchor = W.pos(shell) or W.pos(player)
    if anchor == nil then return nil end
    local seedKey = tostring(record.uid) .. ":" .. math.floor(hours)
    local styles = Rules.styleList(def)
    local preview = Rules.build(def, styles[1], { seedKey = seedKey, anchor = anchor, hours = hours, giverUid = record.uid, group = ctx.group, world = W })
    if preview == nil then
        Board.metrics.stale = Board.metrics.stale + 1
        return Board.say(ctx, "TB_GEN.none"), "answered"
    end
    entry.offer = { task = def.id, giver = record.uid, group = ctx.group, faction = record.factionId, seedKey = seedKey, anchor = anchor,
        at = hours, untilHours = hours + Data.limits.offerHours }
    Rules.markGroup(entry, Board.groupKey(record), hours)
    Board.metrics.offered = Board.metrics.offered + 1
    Board.touch()
    local index = Rules.firstSite(preview)
    local vars = Rules.vars(preview, index or 1, anchor)
    local text = Board.say(ctx, Board.keyFor(def.id, "pitch"), vars)
    if type(text) == "string" and Rows.kindOf(def.id) == "job" and Rows.splitOn() then
        local how = Board.say(ctx, "TB_GEN.how", vars)
        if type(how) == "string" and how ~= "" then text = text .. "... " .. how end
    end
    return text, "answered"
end

-- pro_trade_job: a profession talk row (TalkOrders.proAnswer) offers one board job by id through the ask path
Board.proRepMin = 0

function Board.proCount(why)
    local by = Board.metrics.proBy
    if type(by) ~= "table" then
        by = {}
        Board.metrics.proBy = by
    end
    local name = tostring(why or "nil")
    by[name] = (by[name] or 0) + 1
end

function Board.offerGate(record, shell, player, ctx, taskId)
    local def = taskId ~= nil and Data.byId[taskId] or nil
    if not Board.on() or player == nil or type(record) ~= "table" or def == nil then return false, "off", nil end
    if not Hook.on() or not W.rowOn("factions2_questions") then return false, "off", nil end
    if type(ctx) ~= "table" or ctx.record ~= record then ctx = HS.ctx(record, shell, player, ctx) end
    local entry = Board.entry(player)
    if entry == nil or type(ctx) ~= "table" then return false, "entry", ctx end
    local hours = W.hours()
    local offer = entry.offer
    if type(offer) == "table" and hours >= (tonumber(offer.untilHours) or 0) then
        entry.offer = nil
        Board.metrics.stale = Board.metrics.stale + 1
        offer = nil
    end
    local open = 0
    if entry.job ~= nil then open = open + 1 end
    if type(offer) == "table" then open = open + 1 end
    if open >= (tonumber(Data.limits.maxActive) or 1) then
        local held = type(entry.job) == "table" and entry.job or offer
        if type(held) == "table" and held.giver == record.uid then
            ctx.proOwn = held.id or held.task
            return false, "own", ctx
        end
        return false, "busy", ctx
    end
    if not Board.giverOk(record, player) then return false, "giver", ctx end
    if not Rules.groupReady(entry, Board.groupKey(record), hours) then return false, "cooldown", ctx end
    local listed = false
    for _, group in ipairs(def.giver or {}) do
        if group == ctx.group then listed = true end
    end
    if not listed then return false, "group", ctx end
    if (tonumber(ctx.repLevel) or 0) < Board.proRepMin then return false, "rep", ctx end
    if def.needs ~= nil and entry.unlocks[def.needs] ~= true then return false, "needs", ctx end
    local doneAt = tonumber(entry.done[def.id])
    if doneAt ~= nil and hours - doneAt < Data.limits.repeatHours then return false, "repeat", ctx end
    if Rules.mapSkip(def) then return false, "map", ctx end
    return true, nil, ctx
end

function Board.offerCheck(record, shell, player, ctx, taskId)
    local ok, why, out = Board.offerGate(record, shell, player, ctx, taskId)
    if ok ~= true then Board.proCount(why) end
    return ok == true, why, out
end

function Board.offerTask(record, shell, player, ctx, taskId)
    local ok, why, out = Board.offerGate(record, shell, player, ctx, taskId)
    if ok ~= true then return nil, why end
    local rowId = Rows.askId(taskId)
    out.facts = type(out.facts) == "table" and out.facts or {}
    out.facts.taskboard = { askId = rowId }
    local text = Board.handleAsk({ id = rowId, task = taskId }, record, shell, player, out, out.now)
    local entry = Board.entry(player)
    local offer = entry ~= nil and entry.offer or nil
    if type(offer) == "table" and offer.task == taskId and offer.giver == record.uid then
        Board.proCount("offered")
        return text, "offered"
    end
    Board.proCount("none")
    return text, "none"
end

function Board.handleWorth(rowDef, record, shell, player, ctx, now)
    local entry = Board.entry(player)
    local offer = entry ~= nil and entry.offer or nil
    if type(offer) ~= "table" or offer.giver ~= record.uid then return nil end
    if W.hours() >= (tonumber(offer.untilHours) or 0) then
        entry.offer = nil
        return Board.say(ctx, "TB_GEN.stale"), "answered"
    end
    offer.worth = true
    Board.metrics.worth = (Board.metrics.worth or 0) + 1
    Board.touch()
    return Board.say(ctx, "TB_GEN.worth"), "answered"
end

function Board.handlePath(rowDef, record, shell, player, ctx, now)
    local entry = Board.entry(player)
    local offer = entry ~= nil and entry.offer or nil
    local hours = W.hours()
    if entry == nil or type(offer) ~= "table" or offer.giver ~= record.uid or hours >= offer.untilHours or entry.job ~= nil then
        if entry ~= nil then entry.offer = nil end
        Board.metrics.stale = Board.metrics.stale + 1
        return Board.say(ctx, "TB_GEN.stale"), "answered"
    end
    local def = Data.byId[offer.task]
    local style = rowDef.style
    if def == nil or def.paths[style] == nil then return nil end
    if style == "own" and not Rules.canOwn(def, W, player) then return Board.say(ctx, "TB_GEN.missing"), "answered" end
    local job = Rules.build(def, style, { seedKey = offer.seedKey, anchor = offer.anchor, hours = hours, giverUid = record.uid,
        group = offer.group, faction = offer.faction, world = W })
    if job == nil then return Board.say(ctx, "TB_GEN.none"), "answered" end
    local path = def.paths[style]
    if path.carry ~= nil then W.give(player, path.carry) end
    job.giverPos = W.pos(shell)
    entry.job, entry.offer = job, nil
    W.keepGiver(record.uid, player, job.untilHours)
    Board.markLive(player)
    Board.metrics.accepted = Board.metrics.accepted + 1
    Board.touch()
    local pos = W.pos(player)
    Board.toast(player, "new", def.title, Board.stepText(job, def, 1, pos))
    W.sync(player)
    local vars = Rules.vars(job, Rules.firstSite(job) or 1, pos)
    if style == "own" then return Board.say(ctx, "TB_GEN.own", vars), "answered" end
    return Board.say(ctx, Board.keyFor(def.id, "yes"), vars), "answered"
end

function Board.handleDecline(rowDef, record, shell, player, ctx, now)
    local entry = Board.entry(player)
    local offer = entry ~= nil and entry.offer or nil
    if type(offer) ~= "table" or offer.giver ~= record.uid then return nil end
    entry.offer = nil
    Board.metrics.declined = Board.metrics.declined + 1
    Board.touch()
    return Board.say(ctx, Board.keyFor(offer.task, "no")), "answered"
end

function Board.handleNudge(rowDef, record, shell, player, ctx, now)
    local entry = Board.entry(player)
    local job = entry ~= nil and entry.job or nil
    if type(job) ~= "table" or not Board.holder(job, record) then return nil end
    local pos = W.pos(player)
    local index = Rules.currentSite(job)
    return Board.say(ctx, Board.keyFor(job.id, "nudge"), Rules.vars(job, index or 1, pos)), "answered"
end

function Board.record(entry, job, state, text)
    entry.seq = (tonumber(entry.seq) or 0) + 1
    entry.recent[#entry.recent + 1] = { id = job.id, n = entry.seq, state = state, text = text }
    while #entry.recent > Data.limits.recent do table.remove(entry.recent, 1) end
end

function Board.fail(player, entry, job, why, quiet)
    local def = Data.byId[job.id]
    local hours = W.hours()
    entry.job = nil
    job.state = "failed"
    W.dropGiver(job.giver, player)
    job.why = why
    local key = W.playerKey(player)
    if key ~= nil then Board.live[key] = nil end
    Board.metrics.failed = Board.metrics.failed + 1
    Board.metrics.failedBy[why] = (Board.metrics.failedBy[why] or 0) + 1
    entry.counts.failed = (tonumber(entry.counts.failed) or 0) + 1
    Rules.markGroup(entry, tostring(job.group or "x"), hours, Data.limits.failMult)
    local record = job.giver ~= nil and W.record(job.giver) or nil
    if record ~= nil and why ~= "giver_lost" and why ~= "player_dead" and job.auto ~= true then
        local cost = why == "abandoned" and Data.limits.failRepAbandon or Data.limits.failRepExpired
        W.bump(record, player, -cost, "You let the job slip")
        if why == "abandoned" or why == "expired" then W.deed("party_fail", record, player) end
    end
    local reasons = { expired = "You missed the window", abandoned = "You gave the job up", giver_lost = "The one who asked is gone",
        rep_lost = "They don't trust you with it anymore", cargo_lost = "The cargo is gone", stale = "The job is no longer on offer",
        player_dead = "You did not make it" }
    local text = reasons[why] or "The job failed"
    Board.record(entry, job, "failed", text)
    if quiet ~= true then Board.toast(player, "failed", def ~= nil and def.title or job.id, text) end
    Board.touch()
    W.sync(player)
    return true
end

function Board.reward(player, entry, job, def, record)
    local path = def.paths[job.style]
    local hours = W.hours()
    if #(job.reward or {}) > 0 then W.give(player, job.reward) end
    if job.auto ~= true and W.rowOn("quest_rep_credit") then
        W.jobCredit(record, player, job.faction, "tb:" .. tostring(job.id) .. ":" .. tostring(job.startHours), path.rep)
    elseif record ~= nil and job.auto ~= true then
        W.bump(record, player, path.rep, "You did the job")
        W.deed("party_task", record, player)
    end
    W.dropGiver(job.giver, player)
    if def.unlock ~= nil then entry.unlocks[def.unlock] = true end
    entry.done[def.id] = hours
    entry.counts.done = (tonumber(entry.counts.done) or 0) + 1
    entry.job = nil
    job.state = "done"
    local key = W.playerKey(player)
    if key ~= nil then Board.live[key] = nil end
    Board.metrics.completed = Board.metrics.completed + 1
    local text = "Task complete"
    if def.unlock ~= nil then text = "Task complete, " .. string.lower(Data.unlockLabels[def.unlock]) .. " unlocked" end
    Board.record(entry, job, "done", text)
    Board.toast(player, "complete", def.title, text)
    Board.touch()
    W.sync(player)
end

function Board.handleReport(rowDef, record, shell, player, ctx, now)
    local entry = Board.entry(player)
    local job = entry ~= nil and entry.job or nil
    local def = job ~= nil and Data.byId[job.id] or nil
    if def == nil or not Board.holder(job, record) then return nil end
    if W.rowOn("quest_reward_on_complete") then
        local done, took, short, why = Rules.handIn(job, def, W, player)
        if not done then
            if why ~= nil then return nil end
            if took > 0 then
                local have, need, water = 0, 0, false
                for _, entry in ipairs(def.paths[job.style].turn or {}) do
                    need = need + entry.n
                    have = have + math.min(entry.n, tonumber(job.handed[tostring(entry.t[1])]) or 0)
                    if entry.water == true and W.rowOn("quest_water_match") then water = true end
                end
                local text = "Handed in " .. have .. " of " .. need
                if water then text = string.format("Handed in %.1f of %.1f L of water", have * W.bottleLitres, need * W.bottleLitres) end
                Board.toast(player, "updated", def.title, text)
                Board.touch()
                W.sync(player)
            end
            return Board.say(ctx, "TB_GEN.missing"), "answered"
        end
    else
        local ok, why = Rules.report(job, def, W, player)
        if not ok then
            if why == "missing" then return Board.say(ctx, "TB_GEN.missing"), "answered" end
            return nil
        end
    end
    local vars = { name = job.name }
    Board.reward(player, entry, job, def, record)
    return Board.say(ctx, Board.keyFor(def.id, "done"), vars), "answered"
end

function Board.handleQuit(rowDef, record, shell, player, ctx, now)
    local entry = Board.entry(player)
    local job = entry ~= nil and entry.job or nil
    if type(job) ~= "table" or not Board.holder(job, record) then return nil end
    local id = job.id
    Board.fail(player, entry, job, "abandoned")
    return Board.say(ctx, Board.keyFor(id, "lapse")), "answered"
end

Rows.handlers.ask = Board.handleAsk
Rows.handlers.path = Board.handlePath
Rows.handlers.decline = Board.handleDecline
Rows.handlers.worth = Board.handleWorth
Rows.handlers.nudge = Board.handleNudge
Rows.handlers.report = Board.handleReport
Rows.handlers.quit = Board.handleQuit

function Board.stepEvents(player, entry, job, def, events, pos)
    for _, event in ipairs(events) do
        if event.kind == "step" then
            Board.metrics.steps = Board.metrics.steps + 1
            if event.last ~= true then Board.toast(player, "updated", def.title, Board.stepText(job, def, job.stage, pos)) end
        elseif event.kind == "ready" then
            if job.auto == true then
                Board.reward(player, entry, job, def, nil)
            else
                Board.toast(player, "updated", def.title, "Report back")
            end
        elseif event.kind == "fail" then
            Board.fail(player, entry, job, event.why or "stale")
        end
    end
end

function Board.step(player, entry, job, hours)
    local def = Data.byId[job.id]
    if def == nil then
        Board.fail(player, entry, job, "stale", true)
        return
    end
    if W.dead(player) then
        Board.fail(player, entry, job, "player_dead", true)
        return
    end
    local record = job.giver ~= nil and W.record(job.giver) or nil
    local ctx = { hours = hours }
    ctx.giverGone = job.giver ~= nil and (record == nil or record.lifecycle == "dead")
    if ctx.giverGone and W.rowOn("audtalk_task_handin") and job.auto ~= true and hours < job.untilHours then
        ctx.giverGone = false
        if job.state == "ready" and not Board.factionLeft(job) then
            Board.metrics.autoResolved = (Board.metrics.autoResolved or 0) + 1
            Board.reward(player, entry, job, def, nil)
            return
        end
    end
    ctx.hostile = record ~= nil and W.status(player, record) == "hostile"
    local why = Rules.failCheck(job, ctx)
    if why == nil and Rules.cargoLost(job, def, W, player) then why = "cargo_lost" end
    if why ~= nil then
        Board.fail(player, entry, job, why)
        return
    end
    local pos = W.pos(player)
    if pos == nil then return end
    local events = Rules.advance(job, def, pos, W, player, hours)
    if #events > 0 then
        Board.stepEvents(player, entry, job, def, events, pos)
        Board.touch()
    end
    local key = entry.key
    local digest = Rules.digest(entry.job)
    if key ~= nil and Board.digests[key] ~= digest then
        Board.digests[key] = digest
        W.sync(player)
    end
end

function Board.scan(now)
    Board.lastScanMs = now
    local key
    for _, player in ipairs(W.players()) do
        local entry = Board.peek(player)
        key = W.playerKey(player)
        if entry ~= nil and type(entry.job) == "table" and key ~= nil then Board.live[key] = true end
    end
end

function Board.tick(now)
    now = tonumber(now) or W.nowMs()
    if not Board.on() then return end
    local speech = ProjectALife.Speech
    if speech ~= nil and type(speech.authoritative) == "function" and not speech.authoritative() then return end
    if now - Board.lastScanMs >= Board.scanMs or now < Board.lastScanMs then Board.scan(now) end
    if now - Board.lastTickMs < Data.limits.tickMs and now >= Board.lastTickMs then return end
    Board.lastTickMs = now
    local hours = W.hours()
    for key in pairs(Board.live) do
        local player = W.playerByKey(key)
        if player == nil and ProjectALife.Experiments ~= nil and ProjectALife.Experiments.enabled("audfix_a15_board") == true then
            Board.live[key] = nil
            Board.digests[key] = nil
        end
        local entry = player ~= nil and Board.peek(player) or nil
        local job = entry ~= nil and entry.job or nil
        if player ~= nil and type(job) ~= "table" then
            Board.live[key] = nil
        elseif player ~= nil then
            Board.step(player, entry, job, hours)
        end
    end
end

function Board.stages(job, def, pos)
    local path = def.paths[job.style]
    local out = {}
    for index, step in ipairs(path.steps) do
        local vars = Rules.vars(job, index, pos)
        local current = job.state == "active" and index == job.stage
        local detail = ""
        if current then
            detail = Rules.progressText(job, step)
            if job.sites[index] ~= nil then
                local where = "About " .. vars.dist .. " meters " .. vars.dir
                detail = detail ~= "" and (where .. ". " .. detail) or where
            end
        end
        out[index] = { text = ProjectALife.MissionRules.fill(step.label, vars), detail = detail, done = index < job.stage or job.state == "ready",
            current = current }
    end
    if job.auto ~= true then
        out[#out + 1] = { text = "Report back", detail = "Talk to the one who asked", done = false, current = job.state == "ready" }
    end
    return out
end

function Board.targetOf(job)
    if job.state == "ready" then
        local giver = job.giverPos
        if job.giver ~= nil then
            local shell = ProjectALife.MissionService.shellOf(job.giver)
            if shell ~= nil and type(shell.getX) == "function" then return { x = shell:getX(), y = shell:getY() } end
        end
        if giver ~= nil then return { x = giver.x, y = giver.y } end
        return nil
    end
    local _, site = Rules.currentSite(job)
    if site == nil then return nil end
    return { x = site.x, y = site.y }
end

function Board.expiryText(left)
    local hours = math.max(1, math.ceil(left))
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("uitext_task_labels") ~= true then
        return "Expires in about " .. tostring(hours) .. " hours"
    end
    if left <= 0 then return "Expiring" end
    if hours == 1 then return "Expires in about 1 hour" end
    return "Expires in about " .. tostring(hours) .. " hours"
end

function Board.view(player, entry, job)
    local def = Data.byId[job.id]
    if def == nil then return nil end
    local pos = W.pos(player)
    local index = Rules.currentSite(job)
    local vars = Rules.vars(job, index or 1, pos)
    local stages = Board.stages(job, def, pos)
    local stage = job.state == "ready" and #stages or job.stage
    local left = math.max(0, job.untilHours - W.hours())
    local log = { Board.expiryText(left) }
    return { id = "tb_" .. job.id, title = def.title, summary = ProjectALife.MissionRules.fill(def.summary, vars), state = "active", stage = stage,
        stages = stages, target = Board.targetOf(job), glyph = def.glyph, log = log, board = true }
end

function Board.decorate(player, out)
    if not Board.on() or type(out) ~= "table" or type(out.missions) ~= "table" then return false end
    local entry = Board.peek(player)
    if entry == nil then return false end
    local job = entry.job
    if type(job) == "table" then
        local view = Board.view(player, entry, job)
        if view ~= nil then out.missions[view.id] = view end
    end
    for _, row in ipairs(entry.recent) do
        local def = Data.byId[row.id]
        if def ~= nil then
            out.missions["tb_" .. row.id .. "_" .. row.n] = { id = "tb_" .. row.id .. "_" .. row.n, title = def.title, summary = def.summary,
                state = row.state == "done" and "done" or "failed", stage = 1, stages = {}, glyph = def.glyph, log = { row.text }, board = true }
        end
    end
    return true
end

function Board.digest(player)
    if not Board.on() then return "" end
    local entry = Board.peek(player)
    if entry == nil then return "" end
    local text = "|tb" .. tostring(entry.seq) .. ":" .. tostring(entry.counts.done)
    if type(entry.job) == "table" then text = text .. ":" .. Rules.digest(entry.job) end
    return text
end

function Board.owns(player, id)
    if type(id) ~= "string" or string.sub(id, 1, 3) ~= "tb_" then return false end
    local probe = { missions = {} }
    return Board.decorate(player, probe) and probe.missions[id] ~= nil
end

function Board.unlocked(player, id)
    local entry = Board.peek(player)
    return entry ~= nil and entry.unlocks[id] == true
end

function Board.offerSituation(player, missionId, inst)
    if not Board.situationsOn() or player == nil then return false end
    local taskId = Data.situations[missionId]
    local def = taskId ~= nil and Data.byId[taskId] or nil
    local entry = Board.entry(player)
    if def == nil or entry == nil or entry.job ~= nil then return false end
    local hours = W.hours()
    if hours < (tonumber(entry.sitUntil) or 0) then return false end
    local anchor = (type(inst) == "table" and tonumber(inst.x) ~= nil and tonumber(inst.y) ~= nil) and { x = inst.x, y = inst.y, z = 0 } or W.pos(player)
    if anchor == nil then return false end
    local style = Rules.styleList(def)[1]
    local job = Rules.build(def, style, { seedKey = "sit:" .. tostring(type(inst) == "table" and inst.id or missionId) .. ":" .. math.floor(hours),
        anchor = anchor, hours = hours, group = "situation", auto = true, world = W })
    if job == nil then return false end
    entry.job = job
    entry.sitUntil = hours + Data.limits.situationHours
    Board.markLive(player)
    Board.metrics.situations = Board.metrics.situations + 1
    Board.toast(player, "new", def.title, Board.stepText(job, def, 1, W.pos(player)))
    Board.touch()
    W.sync(player)
    return true
end

ProjectALife.Missions = ProjectALife.Missions or {}

function ProjectALife.Missions.offerSituation(player, missionId, inst)
    return Board.offerSituation(player, missionId, inst)
end

if type(ProjectALife.Missions.give) ~= "function" then
    ProjectALife.Missions.give = function(player, list)
        local missions = ProjectALife.MissionService
        if missions == nil or type(missions.give) ~= "function" then return false end
        return missions.give(player, list)
    end
end

if type(Events) == "table" and Events.OnTick ~= nil then
    local boardTick = function()
        local ok, err = pcall(Board.tick)
        if not ok then
            Board.faults = (Board.faults or 0) + 1
            if Board.faults <= 3 then print("[ALIFE] task board tick failed: " .. string.sub(tostring(err), 1, 160)) end
        end
    end
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeTaskBoard", boardTick)
    else Events.OnTick.Add(boardTick) end
end

return Board
