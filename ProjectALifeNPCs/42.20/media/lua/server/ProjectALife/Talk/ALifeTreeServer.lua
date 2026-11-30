require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Talk/Trees/ALifeTreeRegistry"
require "ProjectALife/Talk/Trees/ALifeTreeTasks"
require "ProjectALife/Talk/Trees/ALifeTreeEngine"
require "ProjectALife/Talk/ALifeSpeech"
require "ProjectALife/Talk/ALifeFactionTalk"
require "ProjectALife/Talk/ALifeFactionTalkServer"
require "ProjectALife/Talk/ALifeTalk"
require "ProjectALife/Talk/ALifeTalkOrders"
require "ProjectALife/Talk/ALifeTalkGeneralServer"
require "ProjectALife/Talk/ALifeTalk5HomeServer"

ProjectALife = ProjectALife or {}

local S = { sessions = {}, cache = {}, lastAt = {}, calls = {}, roleProviders = {}, adapters = {},
    metrics = { offers = 0, starts = 0, steps = 0, refused = 0, effects = 0, tasks = 0, turnIns = 0, rewards = 0, notes = 0, exCompanions = 0 } }
ProjectALife.TreeServer = S

S.settings = {
    exactRep = 2,
    sessionMs = 180000,
    offerCacheMs = 3000,
    intervalMs = 250,
    giveCap = 12,
    maxTasks = 3,
    keepCool = 40,
    keepFlags = 40,
    escortMs = 1200000,
    outpostTiles = 900,
    rumourTiles = 900,
    vagueGrid = 60,
    exBond = 46,
    talkRadius = 6,
    killMinZombies = 1,
}
S.emoteGesture = { smile = "yes", laugh = "yes", nod = "yes", sigh = "breathe", shrug = "shrug", scared = "shiver",
    angry = "shout", cry = "breathe", look_away = "undecided" }

function S.on() return ProjectALife.TreeEngine.on() end

function S.authority()
    if type(S.adapters.authority) == "function" then return S.adapters.authority() end
    local speech = ProjectALife.Speech
    return speech == nil or type(speech.authoritative) ~= "function" or speech.authoritative() == true
end

function S.now()
    if type(S.adapters.now) == "function" then return S.adapters.now() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function S.hours()
    if type(S.adapters.hours) == "function" then return S.adapters.hours() end
    local time = type(getGameTime) == "function" and getGameTime() or nil
    if time == nil or type(time.getWorldAgeHours) ~= "function" then return 0 end
    return tonumber(time:getWorldAgeHours()) or 0
end

function S.day()
    if type(S.adapters.day) == "function" then return S.adapters.day() end
    return math.floor(S.hours() / 24)
end

function S.keyOf(player) return ProjectALife.Speech.playerKey(player) end

function S.log(text) if type(print) == "function" then print("[ALIFE-TREES] " .. tostring(text)) end end


function S.bucket()
    if S.store ~= nil then return S.store end
    local persistence = ProjectALife.Persistence
    local bucket = nil
    if persistence ~= nil and type(persistence.bucket) == "function" then bucket = persistence.bucket("dlgTrees", { v = 1, players = {} }) end
    if type(bucket) ~= "table" then bucket = { v = 1, players = {} } end
    bucket.players = type(bucket.players) == "table" and bucket.players or {}
    S.store = bucket
    return bucket
end

function S.dirty()
    local persistence = ProjectALife.Persistence
    if persistence ~= nil then persistence.dirty = true end
end

function S.playerRow(key)
    local players = S.bucket().players
    local row = players[key]
    if type(row) ~= "table" then
        row = { once = {}, tasks = {}, rewardAt = {} }
        players[key] = row
    end
    row.once = type(row.once) == "table" and row.once or {}
    row.tasks = type(row.tasks) == "table" and row.tasks or {}
    row.rewardAt = type(row.rewardAt) == "table" and row.rewardAt or {}
    return row
end

function S.npcRow(record, key)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or {}
    local book = type(memory.dlgT) == "table" and memory.dlgT or {}
    local row = type(book[key]) == "table" and book[key] or {}
    return { c = type(row.c) == "table" and row.c or {}, f = type(row.f) == "table" and row.f or {}, t = tonumber(row.t) or 0 }
end

function S.prune(map, keep, hours)
    local count, oldestKey, oldest = 0, nil, math.huge
    for id, at in pairs(map) do
        count = count + 1
        local value = tonumber(at) or 0
        if value < oldest then oldestKey, oldest = id, value end
    end
    if count > keep and oldestKey ~= nil then map[oldestKey] = nil end
end

function S.writeNpc(record, key, mutate)
    local talk = ProjectALife.Talk
    local function apply(memory)
        memory.dlgT = type(memory.dlgT) == "table" and memory.dlgT or {}
        local row = type(memory.dlgT[key]) == "table" and memory.dlgT[key] or {}
        memory.dlgT[key] = row
        row.c = type(row.c) == "table" and row.c or {}
        row.f = type(row.f) == "table" and row.f or {}
        row.t = tonumber(row.t) or 0
        mutate(row)
        S.prune(row.c, S.settings.keepCool)
    end
    local ok = type(talk.writeMemory) == "function" and talk.writeMemory(record.uid, apply) == true
    if not ok then
        record.memory = type(record.memory) == "table" and record.memory or {}
        apply(record.memory)
    end
    return true
end


function S.opinion(record, player)
    local fts = ProjectALife.FactionTalkServer
    return tonumber(fts.opinionValue(record, player)) or 0
end

function S.roles(record, shell, player, key)
    local FT = ProjectALife.FactionTalk
    local memory = type(record.memory) == "table" and record.memory or {}
    local roles = {}
    if FT.companionOf(record, player) then roles.companion = true
    elseif FT.isCrew(record, player, nil) then roles.party = true end
    local kept = memory.companionKept
    if roles.companion ~= true and type(kept) == "table" and kept.owner == key then roles.excompanion = true end
    if type(memory.person) == "table" or type(memory.guest) == "table" or type(memory.visit) == "table" then roles.visitor = true end
    local home = ProjectALife.Talk5HomeServer
    if home ~= nil and home.isTrader(record) then roles.trader = true end
    if type(memory.captive) == "table" then roles.captive = true end
    for name, fn in pairs(S.roleProviders) do
        if type(fn) == "function" and fn(record, shell, player) == true then roles[name] = true end
    end
    if roles.companion ~= true and roles.party ~= true and roles.excompanion ~= true then roles.stranger = true end
    return roles
end

function S.view(record, shell, player)
    local E, FT = ProjectALife.TreeEngine, ProjectALife.FactionTalk
    local key = S.keyOf(player)
    local info = FT.info(record)
    local view = E.persona(record, info, S.day())
    view.playerKey = key
    view.roles = S.roles(record, shell, player, key)
    view.blocs = { [view.bloc] = true, [string.lower(tostring(info.register or ""))] = true, [tostring(info.group)] = true }
    if info.group == "civ" then view.blocs.civilian, view.blocs.family = true, true end
    if info.group == "work" then view.blocs.worker = true end
    view.pros = E.proTags(info)
    if view.roles.visitor or view.roles.companion or view.roles.excompanion or view.roles.trader or view.roles.party then view.blocs.social = true end
    view.stance = ProjectALife.Talk.stance(record, player)
    view.opinion = S.opinion(record, player)
    local level = math.floor(view.opinion / 20)
    if level < 0 then level = 0 elseif level > 5 then level = 5 end
    view.repLevel = level
    local names = ProjectALife.Names
    view.name = names ~= nil and type(names.of) == "function" and names.of(record) or nil
    local roles = ProjectALife.DialogueRoles
    if roles ~= nil and type(roles.factsFor) == "function" then
        local facts = roles.factsFor(record)
        if type(facts) == "table" and facts.female ~= nil then view.female = facts.female == true or facts.female == "true" end
    end
    return view
end


function S.itemCount(player, id)
    if type(S.adapters.itemCount) == "function" then return S.adapters.itemCount(player, id) end
    local inventory = player ~= nil and type(player.getInventory) == "function" and player:getInventory() or nil
    if inventory == nil or type(inventory.getCountTypeRecurse) ~= "function" then return 0 end
    return tonumber(inventory:getCountTypeRecurse(id)) or 0
end

function S.armed(player)
    if type(S.adapters.armed) == "function" then return S.adapters.armed(player) end
    if player == nil or type(player.getPrimaryHandItem) ~= "function" then return false end
    local held = player:getPrimaryHandItem()
    if held == nil then return false end
    return type(instanceof) == "function" and instanceof(held, "HandWeapon") == true
end

function S.skill(player, name)
    if player == nil or type(player.getPerkLevel) ~= "function" or Perks == nil or type(Perks.FromString) ~= "function" then return 0 end
    local perk = Perks.FromString(tostring(name))
    if perk == nil then return 0 end
    return tonumber(player:getPerkLevel(perk)) or 0
end

function S.rawProfession(player)
    local layers = ProjectALife.RelationLayers
    if player == nil or layers == nil or type(layers.professionOf) ~= "function" then return nil end
    return layers.professionOf(player)
end

S.socialTraits = { BRAVE = 1, FIRST_AID = 1, FORMER_SCOUT = 1, COOK = 1, PACIFIST = 1, COWARDLY = -1, DEAF = -1, HARD_OF_HEARING = -1, AGORAPHOBIC = -1 }

function S.traitScore(player)
    if type(S.adapters.traits) == "function" then return S.adapters.traits(player) end
    if player == nil or type(player.hasTrait) ~= "function" or type(CharacterTrait) ~= "table" then return 0 end
    local score = 0
    for name, value in pairs(S.socialTraits) do
        local trait = CharacterTrait[name]
        if trait ~= nil and player:hasTrait(trait) == true then score = score + value end
    end
    return score
end

function S.playerFemale(player)
    if player == nil or type(player.isFemale) ~= "function" then return nil end
    return player:isFemale() == true
end

function S.ctx(view, record, shell, player)
    local E = ProjectALife.TreeEngine
    local rows = ProjectALife.TalkOrderRows
    local npc = S.npcRow(record, view.playerKey)
    local own = S.playerRow(view.playerKey)
    local flags = {}
    for flag in pairs(S.factionFlags(own, record.factionId)) do flags[flag] = true end
    for flag in pairs(npc.f) do flags[flag] = true end
    local ctx = { repLevel = view.repLevel, opinion = view.opinion, day = view.day, flags = flags, female = S.playerFemale(player),
        playerJob = rows ~= nil and rows.jobOf(player) or nil, playerProfession = S.rawProfession(player), armed = S.armed(player) }
    ctx.itemCount = function(id) return S.itemCount(player, id) end
    ctx.skill = function(name) return S.skill(player, name) end
    local task = own.tasks[tostring(record.uid)]
    S.readyFetch(task, ctx)
    ctx.tasks = type(task) == "table" and { task } or {}
    ctx.ownFlags = npc.f
    ctx.taken = E.takenSubjects(own, record.uid)
    ctx.charm, ctx.charmParts = E.charmScore({ repLevel = view.repLevel, profession = view.profession, playerJob = ctx.playerJob,
        traits = S.traitScore(player), treated = npc.t })
    return ctx, npc, own
end


function S.townAt(x, y)
    local speech = ProjectALife.Speech
    if x == nil or type(speech.nearestTown) ~= "function" then return nil end
    return speech.nearestTown(x, y)
end

function S.outpostNear(record, x, y, maxTiles)
    local sites = ProjectALife.OutpostRegistry
    if x == nil or sites == nil or type(sites.list) ~= "function" then return nil end
    local best, bestDistance = nil, maxTiles or S.settings.outpostTiles
    for _, site in ipairs(sites.list() or {}) do
        local sx, sy = tonumber(site.x), tonumber(site.y)
        if sx ~= nil and sy ~= nil and tostring(site.state) ~= "abandoned" and (record == nil or site.factionId ~= record.factionId) then
            local distance = math.sqrt((sx - x) ^ 2 + (sy - y) ^ 2)
            if distance <= bestDistance then best, bestDistance = { x = sx, y = sy, z = 0, id = site.id, factionId = site.factionId }, distance end
        end
    end
    return best
end

function S.homeOf(record)
    local havens = ProjectALife.Havens
    if havens == nil or type(havens.homeOf) ~= "function" then return nil end
    return havens.homeOf(record)
end

function S.posOf(object)
    if object == nil or type(object.getX) ~= "function" then return nil, nil, 0 end
    return tonumber(object:getX()), tonumber(object:getY()), type(object.getZ) == "function" and (tonumber(object:getZ()) or 0) or 0
end

function S.vars(record, shell, player, view)
    local vars = {}
    local sx, sy = S.posOf(shell)
    local town = S.townAt(sx, sy)
    vars.town = town
    vars.name = view.name
    if player ~= nil and type(player.getDescriptor) == "function" then
        local descriptor = player:getDescriptor()
        if descriptor ~= nil and type(descriptor.getForename) == "function" then vars.playerName = descriptor:getForename() end
    end
    vars.day = tostring((tonumber(view.day) or 0) + 1)
    local seasons = ProjectALife.Seasons
    local season = seasons ~= nil and type(seasons.current) == "function" and seasons.current() or nil
    if type(season) == "string" and season ~= "" then vars.season = string.lower(season) end
    local info = ProjectALife.FactionTalk.info(record)
    if type(info.title) == "string" and info.title ~= "" then vars.profession = string.lower(info.title) else vars.profession = view.profession end
    local gs = ProjectALife.TalkGeneralServer
    local noun = gs ~= nil and record.factionId ~= nil and gs.crewNoun(record.factionId) or nil
    if type(noun) == "string" and noun ~= "some people" then vars.faction = noun end
    local home = S.homeOf(record)
    if type(home) == "table" and tonumber(home.x) ~= nil then
        local where = S.townAt(tonumber(home.x), tonumber(home.y))
        if where ~= nil then vars.home = (home.kind == "camp" and "a camp in " or "a house in ") .. where end
    end
    local site = S.outpostNear(record, sx, sy)
    if site ~= nil then
        local where = S.townAt(site.x, site.y)
        if where ~= nil then vars.outpost = "a camp in " .. where end
        vars.nearTown = where ~= town and where or nil
    end
    if player ~= nil and type(player.getPrimaryHandItem) == "function" then
        local held = player:getPrimaryHandItem()
        if held ~= nil and type(held.getDisplayName) == "function" then vars.weapon = held:getDisplayName() end
    end
    return vars
end


function S.lookup(uid)
    local registry = ProjectALife.ActorRegistry
    local record = registry ~= nil and type(registry.read) == "function" and registry.read(uid) or nil
    local talk = ProjectALife.Talk
    local shell = record ~= nil and type(talk.shellFor) == "function" and talk.shellFor(uid) or nil
    return record, shell
end

function S.build(record, shell, player)
    local view = S.view(record, shell, player)
    local ctx, npc, own = S.ctx(view, record, shell, player)
    local vars = S.vars(record, shell, player, view)
    local memo = { cool = npc.c, once = own.once }
    return { view = view, ctx = ctx, npc = npc, own = own, vars = vars, memo = memo, record = record, shell = shell, player = player }
end

function S.offerFor(uid, player, fresh)
    if not S.on() then return nil end
    ProjectALife.TreeRegistry.ensure()
    local key = S.keyOf(player)
    if key == nil then return nil end
    local cacheKey = key .. "|" .. tostring(uid)
    local cached = S.cache[cacheKey]
    local now = S.now()
    if fresh ~= true and cached ~= nil and now - cached.at < S.settings.offerCacheMs then return cached.offer end
    local record, shell = S.lookup(uid)
    if type(record) ~= "table" or shell == nil then return nil end
    local env = S.build(record, shell, player)
    local offer = ProjectALife.TreeEngine.offer(env.view, env.memo, S.hours(), env.ctx, env.vars)
    if S.taskFixOn() then S.dropImpossible(offer, env) end
    S.addTaskStatus(offer, env)
    S.cache[cacheKey] = { at = now, offer = offer }
    S.metrics.offers = S.metrics.offers + 1
    return offer
end

function S.readyFetch(task, ctx)
    local T = ProjectALife.TreeTasks
    if type(task) ~= "table" or task.state ~= "active" or task.kind ~= "fetch" or T == nil then return false end
    if T.carried(task, { itemCount = ctx.itemCount }) < (tonumber(task.count) or 1) then return false end
    task.state = "done"
    return true
end

function S.addTaskStatus(offer, env)
    if type(offer) ~= "table" then return false end
    local T = ProjectALife.TreeTasks
    local task = env.ctx.tasks[1]
    if T == nil or type(task) ~= "table" or task.state ~= "active" then return false end
    local text = T.describe(task)
    if task.kind == "fetch" then
        local have = T.carried(task, { itemCount = env.ctx.itemCount })
        local item = task.item ~= nil and S.itemName(task.item) or "the items"
        text = text .. ": you need " .. tostring(task.count) .. " x " .. tostring(item) .. ", you have " .. tostring(have)
    end
    local rows = { { id = "task_status", text = text, locked = true } }
    for _, row in ipairs(offer.Tasks or {}) do rows[#rows + 1] = row end
    offer.Tasks = rows
    return true
end

function S.inOffer(offer, treeId)
    for _, rows in pairs(offer or {}) do
        for _, row in ipairs(rows) do
            if row.id == treeId then return true end
        end
    end
    return false
end


function S.send(player, command, payload)
    if type(S.adapters.send) == "function" then return S.adapters.send(player, command, payload) end
    if type(isServer) == "function" and isServer() then
        if type(sendServerCommand) == "function" then sendServerCommand(player, "ProjectALife", command, payload) end
        return true
    end
    local client = ProjectALife.UI2TalkTrees
    if client ~= nil and type(client.receive) == "function" then client.receive("ProjectALife", command, payload) end
    return true
end

function S.notify(player, text)
    S.metrics.notes = S.metrics.notes + 1
    return S.send(player, "treeNote", { text = text })
end

function S.say(env, text)
    local speech = ProjectALife.Speech
    if env.shell == nil or text == nil then return false end
    local rendered = text
    if type(speech.render) == "function" then rendered = speech.render(text, {}, env.shell, nil) or text end
    local options = { face = env.player }
    if env.emote ~= nil then options.gesture = false end
    local said = type(speech.say) == "function" and speech.say(env.shell, rendered, options) == true
    return said, rendered
end

function S.emote(env, emote)
    local id = S.emoteGesture[tostring(emote)]
    local gesture = ProjectALife.TalkGesture
    if id == nil or env.shell == nil or gesture == nil or type(gesture.plans) ~= "table" then return false end
    gesture.plans[env.shell] = { steps = { { atMs = S.now() + 250, id = id } }, target = env.player, mood = "friendly" }
    return true
end

function S.hold(env)
    local talk = ProjectALife.Talk
    if type(talk.hold) == "function" then talk.hold(env.record, env.shell, env.player, S.now()) end
end


S.effects = {}

function S.note(env, text)
    env.notes = env.notes or {}
    env.notes[#env.notes + 1] = text
end

function S.effects.rep(env, value)
    local opinion = ProjectALife.NpcOpinion
    local delta = tonumber(value) or 0
    if delta == 0 then return end
    if opinion ~= nil and type(opinion.adjust) == "function" then opinion.adjust(env.record, env.player, delta, "Something you said") end
    S.writeNpc(env.record, env.key, function(row) row.t = math.max(-10, math.min(10, (tonumber(row.t) or 0) + delta)) end)
end

function S.effects.factionRep(env, value)
    local opinion = ProjectALife.NpcOpinion
    local delta = tonumber(value) or 0
    if delta == 0 or opinion == nil then return end
    if type(opinion.adjust) == "function" then opinion.adjust(env.record, env.player, delta, "Something you said") end
    if type(opinion.spreadTo) == "function" then opinion.spreadTo(env.record, env.player, delta, "Something you said", true, false) end
end

function S.exact(env)
    return env.view.repLevel >= S.settings.exactRep or env.view.roles.companion == true or env.view.roles.party == true
end

function S.vague(x, y)
    local grid = S.settings.vagueGrid
    return math.floor(x / grid) * grid + math.floor(grid / 2), math.floor(y / grid) * grid + math.floor(grid / 2)
end

function S.mark(env, x, y, name)
    local gs = ProjectALife.TalkGeneralServer
    if x == nil or gs == nil then return false end
    if not S.exact(env) then x, y = S.vague(x, y) end
    local ok = gs.mark(env.player, { x = x, y = y }, name)
    return ok, math.floor(x), math.floor(y)
end

function S.effects.contact(env, kind)
    local save = ProjectALife.Talk5HomeServer
    if save == nil then return end
    local stance = env.view.stance
    if kind == "home" then
        local home = S.homeOf(env.record)
        if type(home) ~= "table" or tonumber(home.x) == nil then S.note(env, "They didn't say where they stay"); return end
        local town = S.townAt(home.x, home.y)
        local entry = { kind = home.kind, town = town }
        if S.exact(env) then
            entry.x, entry.y, entry.z, entry.text = home.x, home.y, tonumber(home.z) or 0, "home in " .. tostring(town or "the area")
        else
            entry.text = "somewhere in " .. tostring(town or "the area")
        end
        save.save(env.record, env.shell, env.player, entry, "tree", stance)
        S.mark(env, home.x, home.y, env.view.name ~= nil and (env.view.name .. "'s place") or "Their place")
        S.note(env, "Saved to contacts")
    elseif kind == "outpost" then
        local x, y = S.posOf(env.shell)
        local site = S.outpostNear(env.record, x, y)
        save.save(env.record, env.shell, env.player, nil, "tree", stance)
        if site == nil then S.note(env, "Saved to contacts"); return end
        S.mark(env, site.x, site.y, "Outpost")
        S.note(env, "Saved to contacts, outpost marked on the map")
    else
        save.save(env.record, env.shell, env.player, nil, "tree", stance)
        S.note(env, "Saved to contacts")
    end
end

function S.giveItems(player, list)
    if type(S.adapters.giveItems) == "function" then return S.adapters.giveItems(player, list) end
    local missions = ProjectALife.MissionService
    if missions ~= nil and type(missions.give) == "function" then missions.give(player, list); return true end
    local inventory = player:getInventory()
    for _, pair in ipairs(list) do
        for _ = 1, pair[2] or 1 do
            local item = inventory:AddItem(pair[1])
            if item ~= nil and type(isServer) == "function" and isServer() and type(sendAddItemToContainer) == "function" then sendAddItemToContainer(inventory, item) end
        end
    end
    return true
end

function S.takeItems(player, id, count)
    if type(S.adapters.takeItems) == "function" then return S.adapters.takeItems(player, id, count) end
    if S.itemCount(player, id) < count then return false end
    local inventory = player:getInventory()
    for _ = 1, count do
        local item = inventory:getFirstTypeRecurse(id)
        if item == nil then return false end
        local container = item:getContainer() or inventory
        container:Remove(item)
        if type(isServer) == "function" and isServer() and type(sendRemoveItemFromContainer) == "function" then sendRemoveItemFromContainer(container, item) end
    end
    return true
end

function S.effects.give(env, spec)
    local count = math.max(1, math.min(S.settings.giveCap, math.floor(tonumber(spec.count) or 1)))
    S.giveItems(env.player, { { spec.item, count } })
    S.note(env, "Received " .. tostring(count) .. "x " .. S.itemName(spec.item))
end

function S.effects.take(env, spec)
    local count = math.max(1, math.floor(tonumber(spec.count) or 1))
    if S.takeItems(env.player, spec.item, count) then
        S.note(env, "Gave " .. tostring(count) .. "x " .. S.itemName(spec.item))
        S.writeNpc(env.record, env.key, function(row) row.t = math.min(10, (tonumber(row.t) or 0) + 1) end)
    else
        env.failed = "take"
    end
end

function S.itemName(id)
    if type(getItemNameFromFullType) == "function" then
        local name = getItemNameFromFullType(id)
        if type(name) == "string" and name ~= "" then return name end
    end
    return tostring(string.match(tostring(id), "%.(.+)$") or id)
end

function S.factionFlags(own, factionId)
    own.ff = type(own.ff) == "table" and own.ff or {}
    local key = tostring(factionId or "none")
    own.ff[key] = type(own.ff[key]) == "table" and own.ff[key] or {}
    return own.ff[key]
end

function S.effects.memory(env, value, effect)
    local list = type(value) == "table" and value or { value }
    if type(effect) == "table" and effect.flagScope == "faction" then
        local flags = S.factionFlags(env.own, env.record.factionId)
        for _, flag in ipairs(list) do
            flag = tostring(flag)
            if string.sub(flag, 1, 1) == "!" then flags[string.sub(flag, 2)] = nil; env.ctx.flags[string.sub(flag, 2)] = nil
            else flags[flag] = true; env.ctx.flags[flag] = true end
        end
        return
    end
    S.writeNpc(env.record, env.key, function(row)
        for _, flag in ipairs(list) do
            flag = tostring(flag)
            if string.sub(flag, 1, 1) == "!" then row.f[string.sub(flag, 2)] = nil else row.f[flag] = true end
        end
        local count = 0
        for _ in pairs(row.f) do count = count + 1 end
        if count > S.settings.keepFlags then row.f = {} end
    end)
    for _, flag in ipairs(list) do
        flag = tostring(flag)
        if string.sub(flag, 1, 1) == "!" then env.ctx.flags[string.sub(flag, 2)] = nil else env.ctx.flags[flag] = true end
    end
end

function S.effects.surrender(env)
    local orders = ProjectALife.TalkOrders
    if orders ~= nil and type(orders.beginSurrender) == "function" then orders.beginSurrender(env.record, env.shell, env.player, S.now(), "tree") end
end

function S.effects.flee(env)
    local orders = ProjectALife.TalkOrders
    if orders ~= nil and type(orders.runAway) == "function" then orders.runAway(env.record, env.shell, env.player, S.now()) end
end

function S.effects.hostile(env)
    if env.view.roles.companion or env.view.roles.visitor or env.view.roles.party then
        S.log("hostile effect skipped for crew or visitor " .. tostring(env.record.uid) .. " tree " .. tostring(env.tree.id))
        return
    end
    local orders = ProjectALife.TalkOrders
    if orders ~= nil and type(orders.turnUids) == "function" then orders.turnUids({ env.record.uid }, env.player) end
    env.hostile = true
end

-- tree_join_open: a social tree join node already ran its own checks, so recruit opens past the candidate profile
function S.joinOpen()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("tree_join_open") == true
end

function S.jobWorld()
    local board = ProjectALife.TaskBoard
    local world = board ~= nil and board.world or nil
    if world == nil or type(world.jobCredit) ~= "function" then return nil end
    return world
end

function S.keepGiver(env, task)
    local world = S.jobWorld()
    if world == nil then return false end
    return world.keepGiver(task.giver, env.player, task.expires)
end

function S.turnCredit(env, task)
    local world = S.jobWorld()
    if world == nil then return false end
    world.dropGiver(task.giver, env.player)
    local token = "tree:" .. tostring(task.giver) .. ":" .. tostring(task.given)
    if not world.jobCredit(env.record, env.player, env.record.factionId, token, nil) then return false end
    S.note(env, "They think better of you")
    return true
end

function S.effects.join(env)
    local social = env.tree._bloc == "social" or env.view.blocs.social == true
    local companions = ProjectALife.Companions
    if not social or companions == nil or type(companions.recruit) ~= "function" then env.failed = "join"; return end
    local opts = nil
    if S.joinOpen() then opts = { open = true } end
    if companions.recruit(env.player, env.record.uid, opts) == true then S.note(env, "They joined you") else env.failed = "join" end
end

function S.effects.leave(env)
    local companions = ProjectALife.Companions
    if env.view.roles.companion ~= true or companions == nil or type(companions.dismiss) ~= "function" then return end
    companions.dismiss(env.player, env.record.uid, "tree")
    S.note(env, "They left your crew")
end

function S.effects.task(env, spec, effect)
    S.giveTask(env, spec)
    S.noteSubject(env, effect)
end

function S.noteSubject(env, effect)
    if env.failed ~= nil then return end
    ProjectALife.TreeEngine.noteSubject(env.own, env.record.uid, env.tree.id, effect)
end

function S.effects.reward(env, tier)
    S.payTurnIn(env, tier, false, true)
end

function S.effects.call(env, name)
    local fn = S.calls[tostring(name)]
    if type(fn) == "function" then fn(env) end
end

S.effectOrder = { "take", "give", "rep", "factionRep", "memory", "contact", "task", "reward", "join", "leave", "surrender", "flee", "hostile", "call" }

S.effectOrderTaskFirst = { "take", "give", "task", "rep", "factionRep", "memory", "contact", "reward", "join", "leave", "surrender", "flee", "hostile", "call" }

function S.taskFixOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("taskaccept_fix") == true
end

function S.taskRefuse(env, spec, why)
    if not S.taskFixOn() then return end
    local id = type(spec) == "table" and spec.id or spec
    S.log("task refused: " .. tostring(why) .. " tree=" .. tostring(env.tree ~= nil and env.tree.id or "?") .. " spec=" .. tostring(id))
end

function S.taskPlan(env, spec)
    local T = ProjectALife.TreeTasks
    if not T.on() then return false, "off" end
    local id = type(spec) == "table" and spec.id or spec
    local template = T.templates[id]
    if template == nil then return false, "unknown" end
    local count = 0
    for _, task in pairs(env.own.tasks) do
        if type(task) == "table" and task.state == "active" then count = count + 1 end
    end
    if count >= S.settings.maxTasks then return false, "max" end
    if T.needsSpot({ kind = template.kind }) and S.spotFor(env, { id = id, kind = template.kind }, template, true) == nil then
        return false, "nospot"
    end
    return true
end

function S.taskSpecs(tree)
    local cached = tree._taskSpecs
    if cached ~= nil then return cached end
    local list = {}
    for _, node in pairs(type(tree.nodes) == "table" and tree.nodes or {}) do
        if type(node) == "table" then
            if type(node.effect) == "table" and node.effect.task ~= nil then list[#list + 1] = node.effect.task end
            for _, choice in ipairs(type(node.choices) == "table" and node.choices or {}) do
                if type(choice) == "table" and type(choice.effect) == "table" and choice.effect.task ~= nil then list[#list + 1] = choice.effect.task end
            end
        end
    end
    tree._taskSpecs = list
    return list
end

function S.ownTree(env, id)
    local tree = ProjectALife.TreeRegistry.byId[id]
    local E = ProjectALife.TreeEngine
    return tree ~= nil and type(E.ownTask) == "function" and E.ownTask(tree, env.ctx) ~= nil
end

function S.keepalive(player, uid, sessionId)
    local talk = ProjectALife.Talk
    if talk ~= nil and type(talk.touchSession) == "function" then talk.touchSession(player, uid, sessionId) end
end

function S.dropImpossible(offer, env)
    if type(offer) ~= "table" then return end
    local byId = ProjectALife.TreeRegistry.byId
    local tabs = {}
    for tab in pairs(offer) do tabs[#tabs + 1] = tab end
    for _, tab in ipairs(tabs) do
        local rows = offer[tab]
        if type(rows) == "table" then
            local keep = {}
            for _, row in ipairs(rows) do
                local tree = byId[row.id]
                local specs = tree ~= nil and S.taskSpecs(tree) or {}
                local ok = #specs == 0 or S.ownTree(env, row.id)
                for _, spec in ipairs(specs) do
                    if S.taskPlan(env, spec) then ok = true; break end
                end
                if ok then keep[#keep + 1] = row end
            end
            offer[tab] = #keep > 0 and keep or nil
        end
    end
end

function S.hideImpossible(env, node, view)
    local keep = {}
    for _, row in ipairs(view.choices) do
        local choice = node._choices ~= nil and node._choices[row.i] or nil
        local spec = type(choice) == "table" and type(choice.effect) == "table" and choice.effect.task or nil
        if spec == nil or S.taskPlan(env, spec) then keep[#keep + 1] = row end
    end
    if #keep > 0 then view.choices = keep end
end

function S.apply(env, effect)
    if type(effect) ~= "table" then return end
    local order = S.taskFixOn() and S.effectOrderTaskFirst or S.effectOrder
    for _, name in ipairs(order) do
        local value = effect[name]
        if value ~= nil and value ~= false and type(S.effects[name]) == "function" then
            S.metrics.effects = S.metrics.effects + 1
            S.effects[name](env, value, effect)
            if env.failed == "take" or (env.failed == "task" and order == S.effectOrderTaskFirst) then break end
        end
    end
    S.dirty()
end


function S.placesNear(x, y, minTiles, maxTiles)
    local out = {}
    local populate = ProjectALife.PopulateDirector
    local places = populate ~= nil and type(populate.state) == "table" and populate.state.places or nil
    for _, place in ipairs(type(places) == "table" and places or {}) do
        local px, py = tonumber(place.x), tonumber(place.y)
        if px ~= nil and py ~= nil and place.manned ~= true then
            local distance = math.sqrt((px - x) ^ 2 + (py - y) ^ 2)
            if distance >= minTiles and distance <= maxTiles then out[#out + 1] = { x = px, y = py, z = tonumber(place.z) or 0, category = place.category } end
        end
    end
    return out
end

function S.spotFor(env, task, template, dry)
    local x, y = S.posOf(env.shell)
    if x == nil then return nil end
    if type(S.adapters.spot) == "function" then return S.adapters.spot(task, x, y) end
    if task.kind == "scout" then return S.outpostNear(env.record, x, y, template.maxTiles) end
    if task.kind == "kill" then
        local px, py = math.floor(x), math.floor(y)
        if S.killCheckOn() and S.killZombies(px, py, template.radius or 25) < S.settings.killMinZombies then
            env.spotWhy = "nozombies"
            return nil
        end
        return { x = px, y = py, z = 0 }
    end
    if task.kind == "deliver" then
        local contacts = ProjectALife.Contacts
        for _, entry in ipairs(contacts ~= nil and type(contacts.list) == "function" and contacts.list(env.player) or {}) do
            local home = type(entry) == "table" and entry.home or nil
            if type(home) == "table" and tonumber(home.x) ~= nil and tostring(entry.uid) ~= tostring(env.record.uid) then
                local distance = math.sqrt((tonumber(home.x) - x) ^ 2 + (tonumber(home.y) - y) ^ 2)
                if distance >= (template.minTiles or 0) and distance <= (template.maxTiles or 400) then
                    return { x = tonumber(home.x), y = tonumber(home.y), z = tonumber(home.z) or 0, label = entry.name }
                end
            end
        end
    end
    local list = S.placesNear(x, y, template.minTiles or 20, template.maxTiles or 200)
    if #list == 0 and S.taskFixOn() then
        list = S.placesNear(x, y, template.minTiles or 20, (template.maxTiles or 200) * 2)
        if #list == 0 and (task.kind == "clear" or task.kind == "find") then
            return S.outpostNear(env.record, x, y, (template.maxTiles or 200) * 2)
        end
    end
    if #list == 0 then return nil end
    if dry == true then return list[1] end
    return list[(ProjectALife.TreeEngine.roll(#list)) + 1]
end

function S.giveTask(env, spec)
    local T = ProjectALife.TreeTasks
    if not T.on() then S.note(env, "No tasks right now"); S.taskRefuse(env, spec, "off"); env.failed = "task"; return end
    local uid = tostring(env.record.uid)
    local open = env.own.tasks[uid]
    if type(open) == "table" and (open.state == "active" or open.state == "done") then S.note(env, "You already have a job from them"); return end
    local count = 0
    for _, task in pairs(env.own.tasks) do
        if type(task) == "table" and task.state == "active" then count = count + 1 end
    end
    if count >= S.settings.maxTasks then S.note(env, "You have too many jobs going"); S.taskRefuse(env, spec, "max"); env.failed = "task"; return end
    local task = T.new(spec, { uid = uid, name = env.view.name, tree = env.tree.id }, env.view.day, S.hours())
    if task == nil then S.taskRefuse(env, spec, "unknown"); env.failed = "task"; return end
    local template = T.templates[task.id]
    if T.needsSpot(task) then
        env.spotWhy = nil
        local spot = S.spotFor(env, task, template)
        if spot == nil then
            S.note(env, env.spotWhy == "nozombies" and "There's nothing left to kill around here" or "They couldn't point you anywhere real")
            S.taskRefuse(env, spec, env.spotWhy or "nospot"); env.failed = "task"; return
        end
        task.x, task.y, task.z, task.label = spot.x, spot.y, spot.z or 0, spot.label
        local marked, mx, my = S.mark(env, spot.x, spot.y, "Task: " .. task.title)
        if marked and mx ~= nil then task.markName, task.markX, task.markY = "Task: " .. task.title, mx, my end
    end
    if task.kind == "deliver" then S.giveItems(env.player, { { task.item, 1 } }) end
    if task.kind == "escort" then
        local orders = ProjectALife.TalkOrders
        if orders ~= nil and type(orders.writeOrdered) == "function" then
            orders.writeOrdered(env.record.uid, { kind = "follow", playerKey = env.key, untilMs = S.now() + S.settings.escortMs })
        end
    end
    env.own.tasks[uid] = task
    if S.backOn() then S.noteGiver(task, env.record, env.shell) end
    S.keepGiver(env, task)
    env.ctx.tasks = { task }
    S.syncJournal(env.player)
    S.metrics.tasks = S.metrics.tasks + 1
    S.note(env, "New task: " .. T.describe(task))
end

function S.revealTier(env, reveal)
    local x, y = S.posOf(env.shell)
    if x == nil then return false end
    if reveal == "outpost" then
        local site = S.outpostNear(env.record, x, y, S.settings.outpostTiles)
        if site == nil then return false end
        local gs = ProjectALife.TalkGeneralServer
        gs.mark(env.player, site, "Outpost")
        S.note(env, "Outpost marked on the map")
        return true
    end
    local list = S.placesNear(x, y, 30, S.settings.rumourTiles)
    if #list > 0 then
        local place = list[(ProjectALife.TreeEngine.roll(#list)) + 1]
        ProjectALife.TalkGeneralServer.mark(env.player, place, "Rumour")
        S.note(env, "A rumour marked on the map")
        return true
    end
    local site = S.outpostNear(env.record, x, y, S.settings.outpostTiles)
    if site ~= nil then
        S.mark(env, site.x, site.y, "Rumour")
        S.note(env, "A rumour marked on the map")
        return true
    end
    return false
end

function S.payTurnIn(env, tier, bonus, explicit)
    local T, E = ProjectALife.TreeTasks, ProjectALife.TreeEngine
    local uid = tostring(env.record.uid)
    local task = env.own.tasks[uid]
    local turning = type(task) == "table" and task.state == "done"
    if turning and env.paid == true then return end
    if turning and task.kind == "fetch" and T.carried(task, { itemCount = env.ctx.itemCount }) < task.count then
        task.state = "active"
        S.note(env, "You don't have it all on you")
        return
    end
    if not turning then
        if env.paid == true then return end
        local last = tonumber(env.own.rewardAt[uid])
        if last ~= nil and S.hours() - last < T.settings.freeRewardHours then S.note(env, "They have nothing more to give today"); return end
        env.own.rewardAt[uid] = S.hours()
    end
    tier = tier or (turning and task.reward) or "food_small"
    if bonus == nil and env.bonus ~= nil then bonus = env.bonus end
    if env.upgrade == true and explicit ~= true then
        local better, extra = T.better(tier)
        tier, bonus = better, extra or bonus
    end
    local paid = T.tierFor(tier, env.view.day)
    local row = T.rewards[paid]
    if row ~= nil and row.reveal ~= nil then
        if not S.revealTier(env, row.reveal) and row.reveal == "outpost" then paid = "info"; S.revealTier(env, "rumour") end
    end
    local items = T.itemsFor(paid, E.roll, bonus == true)
    if #items > 0 then
        S.giveItems(env.player, items)
        for _, pair in ipairs(items) do S.note(env, "Received " .. tostring(pair[2]) .. "x " .. S.itemName(pair[1])) end
    end
    env.paid = true
    T.metrics.rewards = T.metrics.rewards + 1
    S.metrics.rewards = S.metrics.rewards + 1
    if turning then
        if task.kind == "fetch" then S.takeFetch(env, task) end
        if task.kind == "find" then S.takeItems(env.player, task.item, 1) end
        task.state = "turned"
        S.dropMark(env.player, task)
        T.metrics.turned = T.metrics.turned + 1
        S.metrics.turnIns = S.metrics.turnIns + 1
        env.own.tasks[uid] = nil
        local orders = ProjectALife.TalkOrders
        if task.kind == "escort" and orders ~= nil and type(orders.endEscort) == "function" then orders.endEscort(uid, env.key) end
        S.writeNpc(env.record, env.key, function(r) r.t = math.min(10, (tonumber(r.t) or 0) + 2) end)
        S.turnCredit(env, task)
        S.syncJournal(env.player)
    end
end

function S.takeFetch(env, task)
    local left = task.count
    for _, id in ipairs(task.items or { task.item }) do
        while left > 0 and S.itemCount(env.player, id) > 0 do
            if not S.takeItems(env.player, id, 1) then break end
            left = left - 1
        end
    end
end

function S.facts(task, player)
    local facts = { hours = S.hours() }
    facts.itemCount = function(id) return S.itemCount(player, id) end
    local px, py = S.posOf(player)
    if task.x ~= nil and px ~= nil then facts.playerDist = math.sqrt((px - task.x) ^ 2 + (py - task.y) ^ 2) end
    if task.kind == "escort" and task.x ~= nil then
        local talk = ProjectALife.Talk
        local shell = type(talk.shellFor) == "function" and talk.shellFor(task.giver) or nil
        local nx, ny = S.posOf(shell)
        if nx ~= nil then facts.npcDist = math.sqrt((nx - task.x) ^ 2 + (ny - task.y) ^ 2) end
    end
    if task.kind == "clear" then facts.zombiesNear = function() return S.zombiesNear(task.x, task.y, task.radius or 10) end end
    return facts
end

function S.zombiesNear(x, y, radius)
    if type(S.adapters.zombiesNear) == "function" then return S.adapters.zombiesNear(x, y, radius) end
    local cell = type(getCell) == "function" and getCell() or nil
    local list = cell ~= nil and cell:getZombieList() or nil
    if list == nil then return 1 end
    local count, r2 = 0, radius * radius
    for index = 0, list:size() - 1 do
        local zombie = list:get(index)
        if zombie ~= nil and not zombie:isDead()
                and not (ProjectALife.ForeignAllies ~= nil and ProjectALife.ForeignAllies.is(zombie)) then
            local dx, dy = zombie:getX() - x, zombie:getY() - y
            if dx * dx + dy * dy <= r2 then count = count + 1 end
        end
    end
    return count
end

function S.killCheckOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("kill_task_zombie_check") == true
end

S.killScan = { key = nil, at = nil, count = 0 }

function S.ownData(zombie)
    local data = zombie:getModData()
    return type(data) == "table" and (data.ProjectALifeOwned == true or data.ProjectALifeActor == true
        or (type(data.ProjectALifeUID) == "string" and data.ProjectALifeUID ~= ""))
end

function S.ownBody(zombie)
    local ok, own = pcall(S.ownData, zombie)
    if ok and own == true then return true end
    return ProjectALife.ForeignAllies ~= nil and ProjectALife.ForeignAllies.is(zombie) == true
end

function S.killZombies(x, y, radius)
    if type(S.adapters.killZombies) == "function" then return S.adapters.killZombies(x, y, radius) end
    local scan = S.killScan
    local now = S.now()
    local key = tostring(math.floor(x / 8)) .. ":" .. tostring(math.floor(y / 8)) .. ":" .. tostring(radius)
    if scan.key == key and scan.at ~= nil and now >= scan.at and now - scan.at < 5000 then return scan.count end
    local cell = type(getCell) == "function" and getCell() or nil
    local list = cell ~= nil and type(cell.getZombieList) == "function" and cell:getZombieList() or nil
    if list == nil then return 1000 end
    local count, r2 = 0, radius * radius
    for index = 0, list:size() - 1 do
        local zombie = list:get(index)
        if zombie ~= nil and not zombie:isDead() then
            local dx, dy = zombie:getX() - x, zombie:getY() - y
            if dx * dx + dy * dy <= r2 and not S.ownBody(zombie) then count = count + 1 end
        end
        if count >= S.settings.killMinZombies then break end
    end
    scan.key, scan.at, scan.count = key, now, count
    return count
end

function S.progress(key, player, task)
    local T = ProjectALife.TreeTasks
    local was = task.state
    local done, action = T.step(task, S.facts(task, player))
    if type(action) == "table" then
        if action.give ~= nil then
            S.giveItems(player, { { action.give, action.count or 1 } })
            S.notify(player, "Found: " .. S.itemName(action.give))
        elseif action.take ~= nil then
            S.takeItems(player, action.take, action.count or 1)
            S.notify(player, "Delivered")
        elseif action.failed == true then
            if type(S.failTask) == "function" then S.failTask(player, task.giver) else S.notify(player, "Task failed: " .. T.describe(task)) end
        end
    end
    if done and was == "active" and task.kind == "escort" then
        local orders = ProjectALife.TalkOrders
        if orders ~= nil and type(orders.endFollow) == "function" then pcall(orders.endFollow, task.giver, key) end
    end
    if done and was == "active" then
        local who = task.giverName or "them"
        S.dropMark(player, task)
        if S.backOn() then S.markGiver(player, task) end
        S.notify(player, "Task done: go back to " .. tostring(who))
        S.cache = {}
        S.syncJournal(player)
    end
    if action ~= nil or done ~= (was == "done") then S.dirty() end
    return done
end

function S.syncJournal(player)
    local missions = ProjectALife.MissionService
    if type(S.adapters.sync) == "function" then return S.adapters.sync(player) end
    if missions ~= nil and type(missions.sync) == "function" and player ~= nil then missions.sync(player) end
end

function S.endEscort(uid, key)
    uid = tostring(uid)
    local ended = false
    for rowKey, row in pairs(S.bucket().players) do
        if (key == nil or rowKey == key) and type(row) == "table" and type(row.tasks) == "table" then
            local task = row.tasks[uid]
            if type(task) == "table" and task.kind == "escort" then
                row.tasks[uid] = nil
                ended = true
                S.dirty()
                local player = S.playerFor(rowKey)
                if player ~= nil then
                    S.dropMark(player, task)
                    S.syncJournal(player)
                end
            end
        end
    end
    return ended
end

function S.playerFor(key)
    if type(S.adapters.playerFor) == "function" then return S.adapters.playerFor(key) end
    local orders = ProjectALife.TalkOrders
    if orders ~= nil and type(orders.playerByKey) == "function" then return orders.playerByKey(key) end
    return nil
end

function S.standInOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("giver_standin") == true
end

function S.giverLost(uid)
    local board = ProjectALife.TaskBoard
    local world = board ~= nil and board.world or nil
    if world == nil or type(world.record) ~= "function" then return false end
    local record = world.record(uid)
    if record == nil and S.backOn() then return false end
    return record == nil or record.lifecycle == "dead"
end

function S.giverUnloaded(uid)
    local talk = ProjectALife.Talk
    if talk == nil or type(talk.shellFor) ~= "function" then return false end
    return talk.shellFor(uid) == nil
end

function S.standInPay(key, player, uid, task)
    local T, E = ProjectALife.TreeTasks, ProjectALife.TreeEngine
    local row = S.playerRow(key)
    if row.tasks[uid] ~= task or task.state ~= "done" then return false end
    if task.kind == "fetch" and T.carried(task, { itemCount = function(id) return S.itemCount(player, id) end }) < (tonumber(task.count) or 1) then
        task.state = "active"
        S.dirty()
        return false
    end
    local paid = T.tierFor(task.reward or "food_small", S.day()) or "food_small"
    local tier = T.rewards[paid]
    if tier == nil or tier.reveal ~= nil then paid = "food_small" end
    local items = T.itemsFor(paid, E.roll, false)
    if #items > 0 then
        S.giveItems(player, items)
        for _, pair in ipairs(items) do S.notify(player, "Received " .. tostring(pair[2]) .. "x " .. S.itemName(pair[1])) end
    end
    if task.kind == "fetch" then S.takeFetch({ player = player }, task) end
    if task.kind == "find" then S.takeItems(player, task.item, 1) end
    task.state = "turned"
    S.dropMark(player, task)
    row.tasks[uid] = nil
    T.metrics.rewards = T.metrics.rewards + 1
    T.metrics.turned = T.metrics.turned + 1
    S.metrics.rewards = S.metrics.rewards + 1
    S.metrics.turnIns = S.metrics.turnIns + 1
    S.metrics.standIns = (S.metrics.standIns or 0) + 1
    local orders = ProjectALife.TalkOrders
    if task.kind == "escort" and orders ~= nil and type(orders.endEscort) == "function" then orders.endEscort(uid, key) end
    S.notify(player, "The one who asked is gone, their people settled up")
    S.dirty()
    S.syncJournal(player)
    return true
end

function S.standInPass()
    if not S.standInOn() then return 0 end
    local hold = tonumber(S.settings.standInHours) or 24
    local due = {}
    for key, row in pairs(S.bucket().players) do
        if type(row) == "table" and type(row.tasks) == "table" then
            for uid, task in pairs(row.tasks) do
                if type(task) == "table" and task.state == "done" and #due < 4 then
                    local lost = S.giverLost(uid)
                    if not lost and S.giverUnloaded(uid) then
                        if task.doneSeen == nil then task.doneSeen = S.hours(); S.dirty() end
                        lost = S.hours() - task.doneSeen >= hold
                    elseif not lost and task.doneSeen ~= nil then
                        task.doneSeen = nil
                    end
                    if lost then due[#due + 1] = { key = key, uid = uid, task = task } end
                end
            end
        end
    end
    local paid = 0
    for _, item in ipairs(due) do
        local player = S.playerFor(item.key)
        if player ~= nil and S.standInPay(item.key, player, item.uid, item.task) then paid = paid + 1 end
    end
    return paid
end

function S.markCleanOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("task_marker_cleanup") == true
end

function S.dropMark(player, task)
    if player == nil or type(task) ~= "table" or task.markName == nil or not S.markCleanOn() then return false end
    local havens = ProjectALife.Havens
    if havens == nil or type(havens.clearMarker) ~= "function" then return false end
    local marker = { name = task.markName, x = task.markX, y = task.markY }
    task.markName, task.markX, task.markY = nil, nil, nil
    havens.clearMarker(player, marker)
    S.metrics.markDrops = (S.metrics.markDrops or 0) + 1
    S.dirty()
    return true
end

function S.sweepMarks(key, player)
    local havens = ProjectALife.Havens
    if havens == nil or type(havens.clearMarker) ~= "function" then return false end
    local keep = {}
    local row = S.bucket().players[key]
    if type(row) == "table" and type(row.tasks) == "table" then
        for _, task in pairs(row.tasks) do
            if type(task) == "table" and task.state == "active" then
                keep[string.sub(task.markName or ("Task: " .. tostring(task.title)), 1, 60)] = true
            elseif type(task) == "table" and task.state == "done" and task.markName ~= nil and S.backOn() then
                keep[string.sub(task.markName, 1, 60)] = true
            end
        end
    end
    return havens.clearMarker(player, { sweep = true, prefix = "Task: ", keep = keep }) == true
end

function S.markSweepPass()
    if not S.markCleanOn() then return 0 end
    S.swept = S.swept or {}
    local sent = 0
    for key, row in pairs(S.bucket().players) do
        if type(row) == "table" then
            local player = S.playerFor(key)
            if player ~= nil and S.swept[key] ~= player and S.sweepMarks(key, player) then
                S.swept[key] = player
                sent = sent + 1
            end
        end
    end
    return sent
end

S.back = { syncTiles = 8, markTiles = 24, seekMs = 30000, cap = 16 }
S.backSeen, S.backSeek = {}, {}

function S.backOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("reportback_marker") == true
end

function S.giverSeed(record)
    if type(record) ~= "table" then return nil end
    local memory = type(record.memory) == "table" and record.memory or {}
    if memory.identitySeed ~= nil then return tostring(memory.identitySeed) end
    if record.uid ~= nil then return tostring(record.uid) end
    return nil
end

function S.noteGiver(task, record, shell)
    task.giverSeed = S.giverSeed(record)
    local x, y = S.posOf(shell)
    if x ~= nil then task.lastX, task.lastY = math.floor(x), math.floor(y) end
    local home = S.homeOf(record)
    if type(home) == "table" and tonumber(home.x) ~= nil and tonumber(home.y) ~= nil then
        task.homeX, task.homeY = math.floor(tonumber(home.x)), math.floor(tonumber(home.y))
    end
end

function S.giverRecord(uid)
    local board = ProjectALife.TaskBoard
    local world = board ~= nil and board.world or nil
    if world ~= nil and type(world.record) == "function" then return world.record(uid) end
    local actors = ProjectALife.ActorRegistry
    if actors ~= nil and type(actors.read) == "function" then return actors.read(uid) end
    return nil
end

function S.giverSpot(task)
    if type(task) ~= "table" or task.giver == nil then return nil end
    local talk = ProjectALife.Talk
    local shell = nil
    if talk ~= nil and type(talk.shellFor) == "function" then shell = talk.shellFor(task.giver) end
    local x, y = S.posOf(shell)
    if x ~= nil then return math.floor(x), math.floor(y), "live" end
    local record = S.giverRecord(task.giver)
    if type(record) == "table" and record.lifecycle == "dead" then return nil end
    local at = type(record) == "table" and type(record.worldPosition) == "table" and record.worldPosition or nil
    if at ~= nil and tonumber(at.x) ~= nil and tonumber(at.y) ~= nil then
        return math.floor(tonumber(at.x)), math.floor(tonumber(at.y)), "last"
    end
    if tonumber(task.lastX) ~= nil and tonumber(task.lastY) ~= nil then return tonumber(task.lastX), tonumber(task.lastY), "last" end
    if tonumber(task.homeX) ~= nil and tonumber(task.homeY) ~= nil then return tonumber(task.homeX), tonumber(task.homeY), "base" end
    return nil
end

function S.markGiver(player, task, x, y)
    if player == nil or type(task) ~= "table" or task.markName ~= nil or not S.markCleanOn() then return false end
    local gs = ProjectALife.TalkGeneralServer
    if gs == nil or type(gs.mark) ~= "function" then return false end
    if x == nil then x, y = S.giverSpot(task) end
    if x == nil then return false end
    local name = string.sub("Task: Report to " .. tostring(task.giverName or "them"), 1, 60)
    if gs.mark(player, { x = x, y = y }, name) ~= true then return false end
    task.markName, task.markX, task.markY = name, math.floor(x), math.floor(y)
    S.metrics.backMarks = (S.metrics.backMarks or 0) + 1
    S.dirty()
    return true
end

function S.seekGiver(seed, oldUid)
    local actors = ProjectALife.ActorRegistry
    if seed == nil or actors == nil or type(actors.each) ~= "function" then return nil end
    local found = nil
    actors.each(function(record)
        local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
        if memory ~= nil and memory.identitySeed ~= nil and tostring(memory.identitySeed) == seed
                and record.lifecycle ~= "dead" and tostring(record.uid) ~= tostring(oldUid) then
            found = tostring(record.uid)
            return true
        end
        return false
    end)
    return found
end

function S.rebind(key, row, uid, task, now)
    local seekKey = tostring(key) .. "|" .. tostring(uid)
    local last = S.backSeek[seekKey]
    if last ~= nil and now >= last and now - last < S.back.seekMs then return uid end
    S.backSeek[seekKey] = now
    local fresh = S.seekGiver(task.giverSeed or tostring(uid), uid)
    if fresh == nil or row.tasks[fresh] ~= nil then return uid end
    row.tasks[fresh], row.tasks[uid] = task, nil
    task.giver = fresh
    S.backSeek[seekKey] = nil
    S.metrics.rebinds = (S.metrics.rebinds or 0) + 1
    S.cache = {}
    S.dirty()
    S.log("report-back giver re-bodied " .. tostring(uid) .. " -> " .. tostring(fresh))
    return fresh
end

function S.backOne(key, row, uid, task, now)
    local was = uid
    if S.giverRecord(uid) == nil then uid = S.rebind(key, row, uid, task, now) end
    local x, y, kind = S.giverSpot(task)
    if x == nil then return false end
    if kind ~= "base" and (tonumber(task.lastX) == nil or math.abs(task.lastX - x) > 2 or math.abs(task.lastY - y) > 2) then
        task.lastX, task.lastY = x, y
        S.dirty()
    end
    local player = S.playerFor(key)
    if player == nil then return false end
    local seenKey = tostring(key) .. "|" .. tostring(uid)
    local seen = S.backSeen[seenKey]
    local moved = seen ~= nil and (math.abs(seen.x - x) > S.back.syncTiles or math.abs(seen.y - y) > S.back.syncTiles or seen.kind ~= kind)
    if seen == nil or moved then S.backSeen[seenKey] = { x = x, y = y, kind = kind } end
    local far = tonumber(task.markX) == nil or tonumber(task.markY) == nil
        or math.abs(task.markX - x) > S.back.markTiles or math.abs(task.markY - y) > S.back.markTiles
    if (task.markName == nil or far) and S.markCleanOn() then
        S.dropMark(player, task)
        S.markGiver(player, task, x, y)
    end
    if moved or uid ~= was then S.syncJournal(player) end
    return moved or uid ~= was
end

function S.backPass()
    if not S.backOn() then return 0 end
    local due = {}
    for key, row in pairs(S.bucket().players) do
        if type(row) == "table" and type(row.tasks) == "table" then
            for uid, task in pairs(row.tasks) do
                if type(task) == "table" and task.state == "done" and #due < S.back.cap then
                    due[#due + 1] = { key = key, row = row, uid = uid, task = task }
                end
            end
        end
    end
    local now = S.now()
    for _, item in ipairs(due) do S.backOne(item.key, item.row, tostring(item.uid), item.task, now) end
    return #due
end

function S.tick()
    if not S.on() or not ProjectALife.TreeTasks.on() or not S.authority() then return 0 end
    local checked = 0
    for key, row in pairs(S.bucket().players) do
        if type(row) == "table" and type(row.tasks) == "table" then
            local player = nil
            for _, task in pairs(row.tasks) do
                if type(task) == "table" and task.state == "active" and checked < 16 then
                    player = player or S.playerFor(key)
                    if player ~= nil then
                        S.progress(key, player, task)
                        checked = checked + 1
                    end
                end
            end
        end
    end
    S.markSweepPass()
    S.backPass()
    S.standInPass()
    return checked
end

function S.onZombieDead(zombie)
    if not S.on() or not S.authority() or zombie == nil or type(zombie.getX) ~= "function" then return end
    local zx, zy = zombie:getX(), zombie:getY()
    local T = ProjectALife.TreeTasks
    for key, row in pairs(S.bucket().players) do
        for _, task in pairs(type(row) == "table" and type(row.tasks) == "table" and row.tasks or {}) do
            if type(task) == "table" and task.kind == "kill" and task.state == "active" then
                local player = S.playerFor(key)
                local px, py = S.posOf(player)
                if px ~= nil and (px - zx) ^ 2 + (py - zy) ^ 2 <= 1600 and T.noteKill(task, zx, zy) then S.dirty() end
            end
        end
    end
end


function S.sessionKey(key, uid) return tostring(key) .. "|" .. tostring(uid) end

function S.listener(player, uid)
    if type(S.adapters.listener) == "function" then return S.adapters.listener(player, uid) end
    local talk = ProjectALife.Talk
    for _, row in ipairs(talk.listeners(player, S.settings.talkRadius)) do
        if tostring(row.record.uid) == tostring(uid) then return row.record, row.shell end
    end
    return nil, nil
end

function S.reply(player, args, payload)
    payload.uid = tostring(args.uid or "")
    payload.sessionId = type(args.sessionId) == "string" and #args.sessionId <= 160 and args.sessionId or nil
    payload.playerKey = S.keyOf(player)
    return S.send(player, "treeResult", payload)
end

function S.enter(env, session, nodeId, depth)
    local E = ProjectALife.TreeEngine
    local node = env.tree.nodes[nodeId]
    if node == nil then return { ended = true } end
    depth = (depth or 0) + 1
    session.done = session.done or {}
    if type(node.effect) == "table" and session.done["n:" .. nodeId] ~= true then
        local deal = node.effect.negotiate
        session.done["n:" .. nodeId] = true
        S.apply(env, node.effect)
        if type(deal) == "table" and depth < 4 then
            local win, lose = ProjectALife.TreeRegistry.dealTargets(deal, nil)
            local won = E.charmCheck(env.ctx.charm, deal.dc)
            env.upgrade, session.upgrade = won, won
            S.notify(env.player, won and "[Charm] Success" or "[Charm] Failed")
            return S.enter(env, session, won and win or lose, depth)
        end
    end
    local seed = E.hash(tostring(env.record.uid) .. nodeId .. tostring(math.floor(S.now() / 1000)))
    env.emote = node.emote
    local view = E.nodeView(env.tree, nodeId, env.ctx, env.vars, seed)
    local said, rendered = S.say(env, view.text)
    if node.emote ~= nil then S.emote(env, node.emote) end
    view.text = rendered or view.text
    session.node, session.next = nodeId, view.next
    if S.taskFixOn() then S.hideImpossible(env, node, view) end
    session.shown = {}
    for _, choice in ipairs(view.choices) do
        if choice.locked ~= true then session.shown[choice.i] = true end
    end
    session.at = S.now()
    return view
end

function S.envFor(record, shell, player, tree)
    local env = S.build(record, shell, player)
    env.key, env.tree, env.notes = env.view.playerKey, tree, {}
    return env
end

function S.finishView(player, args, env, view, session, key, uid)
    if view.finish ~= nil or view.ended == true or env.hostile == true then
        S.sessions[S.sessionKey(key, uid)] = nil
        view.offer = S.offerFor(uid, player, true)
    end
    view.notes = env.notes
    view.ok = true
    S.dirty()
    return S.reply(player, args, view)
end

function S.start(player, args, key, uid, record, shell)
    local tree = ProjectALife.TreeRegistry.byId[tostring(args.tree)]
    if tree == nil or not S.inOffer(S.offerFor(uid, player, true), tree.id) then
        S.metrics.refused = S.metrics.refused + 1
        return S.reply(player, args, { ok = false, reason = "not_offered" })
    end
    local env = S.envFor(record, shell, player, tree)
    local hours = S.hours()
    S.writeNpc(record, key, function(row) row.c[tree.id] = hours end)
    if tree.once == true then env.own.once[tree.id] = true end
    S.cache[S.sessionKey(key, uid)] = nil
    local session = { tree = tree.id, at = S.now() }
    S.sessions[S.sessionKey(key, uid)] = session
    S.hold(env)
    S.metrics.starts = S.metrics.starts + 1
    return S.finishView(player, args, env, S.enter(env, session, "start"), session, key, uid)
end

function S.step(player, args, key, uid, record, shell, session)
    local tree = ProjectALife.TreeRegistry.byId[session.tree]
    if tree == nil then return S.reply(player, args, { ok = false, reason = "gone", ended = true }) end
    local env = S.envFor(record, shell, player, tree)
    env.upgrade = session.upgrade
    S.hold(env)
    S.metrics.steps = S.metrics.steps + 1
    if args.advance == true then
        if session.next == nil then return S.reply(player, args, { ok = false, reason = "no_next" }) end
        return S.finishView(player, args, env, S.enter(env, session, session.next), session, key, uid)
    end
    local index = math.floor(tonumber(args.choice) or 0)
    local node = tree.nodes[session.node]
    local choice = node ~= nil and node._choices[index] or nil
    if choice == nil or session.shown == nil or session.shown[index] ~= true then
        S.metrics.refused = S.metrics.refused + 1
        return S.reply(player, args, { ok = false, reason = "bad_choice" })
    end
    local E = ProjectALife.TreeEngine
    if not E.needMet(choice.need, env.ctx) or not E.needAllMet(choice.needAll, env.ctx) then
        S.metrics.refused = S.metrics.refused + 1
        return S.reply(player, args, { ok = false, reason = "need" })
    end
    local target = choice.go
    local effect = type(choice.effect) == "table" and choice.effect or nil
    local deal = effect ~= nil and effect.negotiate or nil
    if type(deal) == "table" then
        local win, lose = ProjectALife.TreeRegistry.dealTargets(deal, choice.go)
        local won = E.charmCheck(env.ctx.charm, deal.dc)
        env.upgrade, session.upgrade = won, won
        target = won and win or lose
        S.note(env, won and "[Charm] Success" or "[Charm] Failed")
    end
    session.done = session.done or {}
    local once = "c:" .. tostring(session.node) .. ":" .. tostring(index)
    if effect ~= nil and session.done[once] ~= true then
        session.done[once] = true
        S.apply(env, effect)
    end
    if S.turnsIn(choice.need) and env.paid ~= true and tree._pays ~= true then
        S.payTurnIn(env, nil, nil, false)
    end
    if env.failed ~= nil and env.failed ~= "take" then S.log("effect " .. tostring(env.failed) .. " refused in " .. tree.id) end
    if env.failed == "task" and effect ~= nil and effect.task ~= nil and S.taskFixOn() then
        S.sessions[S.sessionKey(key, uid)] = nil
        local why = env.notes ~= nil and env.notes[#env.notes] or nil
        if why ~= nil then S.notify(player, why) end
        return S.reply(player, args, { ok = true, ended = true, offer = S.offerFor(uid, player, true) })
    end
    if target == nil or env.hostile == true then
        S.sessions[S.sessionKey(key, uid)] = nil
        return S.reply(player, args, { ok = true, ended = true, notes = env.notes, offer = S.offerFor(uid, player, true) })
    end
    return S.finishView(player, args, env, S.enter(env, session, target), session, key, uid)
end

function S.turnsIn(need)
    if type(need) ~= "table" then return false end
    if need.taskDone ~= nil then return true end
    for _, part in ipairs(need) do
        if type(part) == "table" and part.taskDone ~= nil then return true end
    end
    return false
end

function S.handle(player, args)
    if not S.on() or not S.authority() then return false end
    local key = S.keyOf(player)
    if key == nil or type(args) ~= "table" then return false end
    local now = S.now()
    if now - (S.lastAt[key] or -math.huge) < S.settings.intervalMs then
        return S.reply(player, args, { ok = false, reason = "rate_limited" })
    end
    S.lastAt[key] = now
    local uid = tostring(args.uid or "")
    if uid == "" or #uid > 160 then return false end
    ProjectALife.TreeRegistry.ensure()
    local record, shell = S.listener(player, uid)
    if record == nil then
        S.sessions[S.sessionKey(key, uid)] = nil
        return S.reply(player, args, { ok = false, reason = "gone", ended = true })
    end
    S.keepalive(player, uid, args.sessionId)
    local session = S.sessions[S.sessionKey(key, uid)]
    if args.cancel == true then
        S.sessions[S.sessionKey(key, uid)] = nil
        return S.reply(player, args, { ok = true, ended = true, offer = S.offerFor(uid, player, true) })
    end
    if session ~= nil and now - (session.at or 0) > S.settings.sessionMs then session = nil end
    if args.choice == nil and args.advance ~= true then return S.start(player, args, key, uid, record, shell) end
    if session == nil or session.tree ~= tostring(args.tree) then return S.reply(player, args, { ok = false, reason = "no_session", ended = true }) end
    return S.step(player, args, key, uid, record, shell, session)
end

function S.onClientCommand(module, command, player, args)
    if module ~= "ProjectALife" or command ~= "treeStep" or player == nil then return end
    S.handle(player, args)
end


function S.decorate(player, payload)
    if not S.on() or not S.authority() or type(payload) ~= "table" or payload.uid == nil or payload.uid == "" then return end
    local offer = S.offerFor(tostring(payload.uid), player, false)
    if offer ~= nil then payload.dlgTrees = { offer = offer } end
end

function S.noteDismissed(player, uid)
    local key = S.keyOf(player)
    local record = S.lookup(uid)
    if key == nil or type(record) ~= "table" then return end
    local row = S.playerRow(key)
    row.ex = type(row.ex) == "table" and row.ex or {}
    row.ex[tostring(uid)] = S.hours()
    S.metrics.exCompanions = S.metrics.exCompanions + 1
    local memory = type(record.memory) == "table" and record.memory or {}
    local person = type(memory.person) == "table" and memory.person.id or nil
    local ledger = ProjectALife.VisitorLedger
    if type(person) == "string" and ledger ~= nil and type(ledger.note) == "function" then
        local bond = type(ledger.bond) == "function" and (tonumber(ledger.bond(person, key)) or 0) or 0
        ledger.note(person, key, { bond = math.max(bond, S.settings.exBond), flags = { "excompanion" } })
    end
    S.dirty()
end

function S.preload()
    if S.on() or ProjectALife.TreeLines ~= nil and ProjectALife.TreeLines.on() then ProjectALife.TreeRegistry.ensure() end
end

function S.install()
    if S.installed == true then return end
    S.installed = true
    local talk = ProjectALife.Talk
    local previousReply = talk.choiceReply
    talk.choiceReply = function(player, payload)
        if S.on() then S.decorate(player, payload) end
        return previousReply(player, payload)
    end
    local companions = ProjectALife.Companions
    if companions ~= nil and type(companions.dismiss) == "function" then
        local previousDismiss = companions.dismiss
        companions.dismiss = function(player, uid, reason)
            local done = previousDismiss(player, uid, reason)
            if done == true and S.on() then S.noteDismissed(player, uid) end
            return done
        end
    end
    if type(Events) == "table" then
        if Events.OnClientCommand ~= nil then Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:S.onClientCommand", S.onClientCommand) or S.onClientCommand) end
        if Events.EveryOneMinute ~= nil then Events.EveryOneMinute.Add(S.tick) end
        if Events.OnZombieDead ~= nil then Events.OnZombieDead.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnZombieDead:S.onZombieDead", S.onZombieDead) or S.onZombieDead) end
        if Events.OnGameStart ~= nil then Events.OnGameStart.Add(S.preload) end
        if Events.OnServerStarted ~= nil then Events.OnServerStarted.Add(S.preload) end
    end
end

S.install()

return S
