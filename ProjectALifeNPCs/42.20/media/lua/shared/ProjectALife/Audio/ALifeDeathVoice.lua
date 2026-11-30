require "ProjectALife/Audio/ALifeDeathVoiceData"
require "ProjectALife/Audio/ALifeInteractionCues"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Audio/ALifeAudioPolicy"

ProjectALife = ProjectALife or {}

local DeathVoice = {
    row = "deathsfx_voices",
    data = ProjectALife.DeathVoiceData or { sets = {}, seconds = {} },
    settings = {
        enabled = true,
        ringSize = 8,
        reachTiles = 40,
        dedupeMs = 30000,
        helpCooldownMs = 15000,
        helpPlayerGapMs = 2000,
        maxDecks = 256,
        maxStamps = 256,
    },
    voices = { "v1", "v2", "v3", "v4", "v5", "v6", "misc" },
    helpVoices = { v1 = true, v5 = true, v6 = true },
    decks = {}, deckCount = 0, ring = {},
    stamps = { played = {}, help = {}, player = {} },
    stampCounts = { played = 0, help = 0, player = 0 },
    adapters = {},
    metrics = { played = 0, help = 0, deduped = 0, clientSkipped = 0, refused = 0, relayed = 0, relayRefused = 0 },
}
ProjectALife.DeathVoice = DeathVoice

function DeathVoice.register()
    local cues = ProjectALife.InteractionCues
    if cues == nil or type(cues.sounds) ~= "table" then return 0 end
    local count = 0
    for _, pool in pairs(DeathVoice.data.sets or {}) do
        for index = 1, #pool do
            local id = pool[index]
            cues.sounds[id] = { seconds = tonumber(DeathVoice.data.seconds[id]) or 0, kind = "death_voice", world = true }
            count = count + 1
        end
    end
    if type(cues.reach) == "table" then cues.reach.death_voice = DeathVoice.settings.reachTiles end
    return count
end

function DeathVoice.active()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(DeathVoice.row) == true
end

function DeathVoice.now()
    if type(DeathVoice.adapters.now) == "function" then return DeathVoice.adapters.now() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function DeathVoice.pureClient()
    local client = type(isClient) == "function" and isClient() == true
    local server = type(isServer) == "function" and isServer() == true
    return client and not server
end

function DeathVoice.allowed()
    if DeathVoice.settings.enabled ~= true then return false end
    local reactions = ProjectALife.HumanReactions
    return reactions == nil or type(reactions.settings) ~= "table" or reactions.settings.enabled == true
end

function DeathVoice.hash(text)
    text = tostring(text or "")
    local total = 0.0
    for index = 1, #text do
        total = (total * 31.0 + string.byte(text, index)) % 2147483647.0
    end
    return total
end

function DeathVoice.shuffle(count, seed)
    local order = {}
    for index = 1, count do order[index] = index end
    local state = (math.floor(tonumber(seed) or 0) % 2147483646.0) + 1.0
    for index = count, 2, -1 do
        state = (state * 48271.0) % 2147483647.0
        local swap = 1 + math.floor(state % index)
        order[index], order[swap] = order[swap], order[index]
    end
    return order
end

function DeathVoice.ringAge(id)
    local ring = DeathVoice.ring
    for index = #ring, 1, -1 do
        if ring[index] == id then return index end
    end
    return nil
end

function DeathVoice.remember(id)
    local ring = DeathVoice.ring
    ring[#ring + 1] = id
    local size = math.max(0, math.floor(tonumber(DeathVoice.settings.ringSize) or 0))
    while #ring > size do table.remove(ring, 1) end
end

function DeathVoice.pick(set, groupKey)
    local pool = DeathVoice.data.sets[set]
    if type(pool) ~= "table" or #pool == 0 then return nil end
    local key = tostring(groupKey or "solo") .. "|" .. set
    local deck = DeathVoice.decks[key]
    if deck == nil then
        if DeathVoice.deckCount >= DeathVoice.settings.maxDecks then
            DeathVoice.decks, DeathVoice.deckCount = {}, 0
        end
        deck = { round = 0, pos = 0, order = {} }
        DeathVoice.decks[key] = deck
        DeathVoice.deckCount = DeathVoice.deckCount + 1
    end
    if deck.pos >= #deck.order or #deck.order ~= #pool then
        deck.round = deck.round + 1
        deck.order = DeathVoice.shuffle(#pool, DeathVoice.hash(key .. "#" .. tostring(deck.round)))
        deck.pos = 0
    end
    local best, bestAge
    for index = deck.pos + 1, #pool do
        local age = DeathVoice.ringAge(pool[deck.order[index]])
        if age == nil then
            best = index
            break
        end
        if bestAge == nil or age < bestAge then best, bestAge = index, age end
    end
    deck.pos = deck.pos + 1
    deck.order[deck.pos], deck.order[best] = deck.order[best], deck.order[deck.pos]
    local id = pool[deck.order[deck.pos]]
    DeathVoice.remember(id)
    return id
end

function DeathVoice.stamp(name, key, now)
    local list = DeathVoice.stamps[name]
    if list[key] == nil then
        if DeathVoice.stampCounts[name] >= DeathVoice.settings.maxStamps then
            list = {}
            DeathVoice.stamps[name] = list
            DeathVoice.stampCounts[name] = 0
        end
        DeathVoice.stampCounts[name] = DeathVoice.stampCounts[name] + 1
    end
    list[key] = now
end

function DeathVoice.recent(name, key, now, windowMs)
    local last = DeathVoice.stamps[name][key]
    return last ~= nil and now - last < windowMs
end

function DeathVoice.maskOf(typeName)
    local text = string.lower(tostring(typeName or ""))
    local dot = string.find(text, ".", 1, true)
    if dot ~= nil then text = string.sub(text, dot + 1) end
    if text == "" or string.sub(text, 1, 4) == "bag_" then return nil end
    if string.find(text, "filter", 1, true) and not string.find(text, "nofilter", 1, true) then return nil end
    if string.find(text, "gasmask", 1, true) or string.find(text, "buildersrespirator", 1, true) then return "gasmask" end
    if string.find(text, "hazmat", 1, true) or string.find(text, "scba", 1, true)
            or string.find(text, "nbc", 1, true) then return "scba" end
    if string.find(text, "respirator", 1, true) then return "scba" end
    return nil
end

function DeathVoice.wornTypes(shell)
    local types = {}
    if shell == nil then return types end
    if type(shell.getItemVisuals) == "function" then
        pcall(function()
            local visuals = shell:getItemVisuals()
            if visuals == nil or type(visuals.size) ~= "function" then return end
            for index = 0, visuals:size() - 1 do
                local visual = visuals:get(index)
                if visual ~= nil and type(visual.getItemType) == "function" then types[#types + 1] = visual:getItemType() end
            end
        end)
    end
    if type(shell.getWornItems) == "function" then
        pcall(function()
            local worn = shell:getWornItems()
            if worn == nil or type(worn.size) ~= "function" then return end
            for index = 0, worn:size() - 1 do
                local entry = worn:get(index)
                local item = entry ~= nil and type(entry.getItem) == "function" and entry:getItem() or nil
                if item ~= nil and type(item.getFullType) == "function" then types[#types + 1] = item:getFullType() end
            end
        end)
    end
    return types
end

function DeathVoice.mask(shell)
    local found
    for _, typeName in ipairs(DeathVoice.wornTypes(shell)) do
        local mask = DeathVoice.maskOf(typeName)
        if mask == "gasmask" then return "gasmask" end
        if mask ~= nil then found = mask end
    end
    return found
end

function DeathVoice.isFemale(shell, record)
    if shell ~= nil then
        local female
        if type(shell.getModData) == "function" then
            pcall(function()
                local data = shell:getModData()
                if type(data) == "table" and data.ProjectALifeFemale ~= nil then female = data.ProjectALifeFemale == true end
            end)
        end
        if female == nil and type(shell.isFemale) == "function" then
            pcall(function() female = shell:isFemale() == true end)
        end
        if female ~= nil then return female end
    end
    local catalog = ProjectALife.Catalog
    if type(record) == "table" and type(record.profileId) == "string" and catalog ~= nil and type(catalog.npc) == "function" then
        local ok, profile = pcall(catalog.npc, record.profileId)
        if ok and type(profile) == "table" and type(profile.general) == "table" then return profile.general.female == true end
    end
    return false
end

function DeathVoice.voiceOf(uid)
    local voices = DeathVoice.voices
    return voices[1 + math.floor(DeathVoice.hash(uid) % #voices)]
end

function DeathVoice.setFor(shell, uid, record, kind)
    if DeathVoice.isFemale(shell, record) then
        if kind == "help" then return nil end
        return "female"
    end
    local mask = DeathVoice.mask(shell)
    if mask ~= nil then
        if kind == "help" then return nil end
        return mask == "gasmask" and "male_gasmask" or "male_scba"
    end
    local voice = DeathVoice.voiceOf(uid)
    if kind == "help" then
        if DeathVoice.helpVoices[voice] ~= true then return nil end
        return "male_" .. voice .. "_help"
    end
    return "male_" .. voice
end

function DeathVoice.groupKey(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory ~= nil then
        if memory.groupId ~= nil then return "g:" .. tostring(memory.groupId) end
        if memory.squadId ~= nil then return "s:" .. tostring(memory.squadId) end
    end
    return "solo"
end

function DeathVoice.recordOf(uid)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.read) ~= "function" then return nil end
    local ok, record = pcall(registry.read, uid)
    if ok then return record end
    return nil
end

function DeathVoice.position(shell, position)
    if type(position) == "table" and type(position.x) == "number" and type(position.y) == "number" then
        return position.x, position.y, tonumber(position.z) or 0
    end
    if shell == nil or type(shell.getX) ~= "function" then return nil end
    local ok, x, y, z = pcall(function() return shell:getX(), shell:getY(), shell:getZ() end)
    if not ok or type(x) ~= "number" or type(y) ~= "number" or x ~= x or y ~= y then return nil end
    return x, y, tonumber(z) or 0
end

function DeathVoice.point(x, y, z)
    local px, py, pz = math.floor(x), math.floor(y), math.floor(z or 0)
    return { getX = function() return px end, getY = function() return py end, getZ = function() return pz end }
end

function DeathVoice.emit(id, x, y, z, shell)
    local policy = ProjectALife.AudioPolicy
    if policy == nil or type(policy.allowsDeathVoice) ~= "function" or policy.allowsDeathVoice(id) ~= true then
        DeathVoice.last = "policy_muted"
        return false
    end
    if type(DeathVoice.adapters.play) == "function" then
        return DeathVoice.adapters.play(id, x, y, z, shell) ~= false
    end
    local cues = ProjectALife.InteractionCues
    if cues == nil or type(cues.playAt) ~= "function" then
        DeathVoice.last = "no_cues"
        return false
    end
    local ok, played, why = pcall(cues.playAt, DeathVoice.point(x, y, z), id)
    if not ok then DeathVoice.last = "cue_error" elseif played ~= true then DeathVoice.last = "cue_" .. tostring(why) end
    return ok and played == true
end

function DeathVoice.death(shell, uid, position)
    if not DeathVoice.active() then return nil end
    if DeathVoice.pureClient() then
        DeathVoice.metrics.clientSkipped = DeathVoice.metrics.clientSkipped + 1
        DeathVoice.last = "client_skipped"
        return nil
    end
    local key = tostring(uid or "")
    if key == "" or shell == nil then
        DeathVoice.metrics.refused = DeathVoice.metrics.refused + 1
        DeathVoice.last = "no_shell"
        return nil
    end
    local now = DeathVoice.now()
    if DeathVoice.recent("played", key, now, DeathVoice.settings.dedupeMs) then
        DeathVoice.metrics.deduped = DeathVoice.metrics.deduped + 1
        DeathVoice.last = "deduped"
        return nil
    end
    local x, y, z = DeathVoice.position(shell, position)
    if x == nil or not DeathVoice.allowed() then
        DeathVoice.metrics.refused = DeathVoice.metrics.refused + 1
        DeathVoice.last = x == nil and "no_position" or "disallowed"
        return nil
    end
    local record = DeathVoice.recordOf(key)
    local set = DeathVoice.setFor(shell, key, record, "death")
    DeathVoice.stamp("played", key, now)
    local id = set ~= nil and DeathVoice.pick(set, DeathVoice.groupKey(record)) or nil
    if id == nil then DeathVoice.last = "no_clip" end
    if id == nil or not DeathVoice.emit(id, x, y, z, shell) then
        DeathVoice.metrics.refused = DeathVoice.metrics.refused + 1
        return nil
    end
    DeathVoice.metrics.played = DeathVoice.metrics.played + 1
    DeathVoice.last = "played"
    return id
end

function DeathVoice.playHelp(shell, key, record, now)
    if not DeathVoice.allowed() then return nil end
    record = record or DeathVoice.recordOf(key)
    local set = DeathVoice.setFor(shell, key, record, "help")
    local x, y, z = DeathVoice.position(shell, nil)
    if set == nil or x == nil then return nil end
    DeathVoice.stamp("help", key, now)
    local id = DeathVoice.pick(set, DeathVoice.groupKey(record))
    if id == nil or not DeathVoice.emit(id, x, y, z, shell) then
        DeathVoice.metrics.refused = DeathVoice.metrics.refused + 1
        return nil
    end
    DeathVoice.metrics.help = DeathVoice.metrics.help + 1
    return id
end

function DeathVoice.help(shell, uid)
    if not DeathVoice.active() or shell == nil then return nil end
    local key = tostring(uid or "")
    if key == "" then return nil end
    local now = DeathVoice.now()
    if DeathVoice.recent("help", key, now, DeathVoice.settings.helpCooldownMs) then return nil end
    if not DeathVoice.pureClient() then return DeathVoice.playHelp(shell, key, nil, now) end
    if DeathVoice.setFor(shell, key, DeathVoice.recordOf(key), "help") == nil then return nil end
    DeathVoice.stamp("help", key, now)
    local sent = false
    if type(DeathVoice.adapters.send) == "function" then
        sent = DeathVoice.adapters.send("deathVoiceHelp", { uid = key }) ~= false
    elseif type(sendClientCommand) == "function" then
        sent = pcall(sendClientCommand, "ProjectALife", "deathVoiceHelp", { uid = key }) == true
    end
    if sent then DeathVoice.metrics.relayed = DeathVoice.metrics.relayed + 1 end
    return sent and "relay" or nil
end

function DeathVoice.shellFor(uid)
    if type(DeathVoice.adapters.shellFor) == "function" then return DeathVoice.adapters.shellFor(uid) end
    local watchdog = ProjectALife.Watchdog
    local binding = watchdog ~= nil and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    return binding ~= nil and binding.shell or nil
end

function DeathVoice.refuseRelay()
    DeathVoice.metrics.relayRefused = DeathVoice.metrics.relayRefused + 1
    return false
end

function DeathVoice.onClientCommand(module, command, player, args)
    if module ~= "ProjectALife" or command ~= "deathVoiceHelp" then return false end
    if not DeathVoice.active() or player == nil or type(args) ~= "table" or type(args.uid) ~= "string"
            or #args.uid < 1 or #args.uid > 64 then return DeathVoice.refuseRelay() end
    local now = DeathVoice.now()
    local who = tostring(player)
    if type(player.getUsername) == "function" then
        local ok, name = pcall(player.getUsername, player)
        if ok and name ~= nil then who = tostring(name) end
    end
    if DeathVoice.recent("player", who, now, DeathVoice.settings.helpPlayerGapMs)
            or DeathVoice.recent("help", args.uid, now, DeathVoice.settings.helpCooldownMs) then
        return DeathVoice.refuseRelay()
    end
    DeathVoice.stamp("player", who, now)
    local shell = DeathVoice.shellFor(args.uid)
    local record = DeathVoice.recordOf(args.uid)
    if shell == nil or type(record) ~= "table" or record.lifecycle == "dead" then return DeathVoice.refuseRelay() end
    if type(shell.isDead) == "function" then
        local ok, dead = pcall(shell.isDead, shell)
        if ok and dead == true then return DeathVoice.refuseRelay() end
    end
    local injury = type(record.memory) == "table" and record.memory.injury or nil
    local rules = ProjectALife.InjuryRules
    if type(injury) == "table" and rules ~= nil and type(rules.holds) == "function" and not rules.holds(injury.s) then
        return DeathVoice.refuseRelay()
    end
    local sx, sy = DeathVoice.position(shell, nil)
    local px, py = DeathVoice.position(player, nil)
    local reach = DeathVoice.settings.reachTiles
    if sx == nil or px == nil or (sx - px) * (sx - px) + (sy - py) * (sy - py) > reach * reach then
        return DeathVoice.refuseRelay()
    end
    return DeathVoice.playHelp(shell, args.uid, record, now) ~= nil
end

function DeathVoice.reset()
    DeathVoice.decks, DeathVoice.deckCount, DeathVoice.ring = {}, 0, {}
    DeathVoice.stamps = { played = {}, help = {}, player = {} }
    DeathVoice.stampCounts = { played = 0, help = 0, player = 0 }
    DeathVoice.metrics = { played = 0, help = 0, deduped = 0, clientSkipped = 0, refused = 0, relayed = 0, relayRefused = 0 }
end

DeathVoice.register()

if type(Events) == "table" and Events.OnClientCommand ~= nil and type(Events.OnClientCommand.Add) == "function"
        and type(isServer) == "function" and isServer() == true then
    local previous = rawget(ProjectALife, "DeathVoiceHandler")
    if previous ~= nil and type(Events.OnClientCommand.Remove) == "function" then pcall(Events.OnClientCommand.Remove, previous) end
    ProjectALife.DeathVoiceHandler = DeathVoice.onClientCommand
    Events.OnClientCommand.Add(DeathVoice.onClientCommand)
end

return DeathVoice
