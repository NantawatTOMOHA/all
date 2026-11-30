require "ProjectALife/Records/ALifeCatalog"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Companions/ALifeCompanionRules"
require "ProjectALife/Companions/ALifeHireGate"
require "ProjectALife/Companions/ALifeTestCompanionsData"

ProjectALife = ProjectALife or {}

local Catalog = ProjectALife.Catalog
local Data = ProjectALife.TestCompanionsData
local Pack = {
    data = Data,
    row = "comp4_pack",
    devIds = { ProjectALifeDevBuildUI2 = true, ProjectALifeDevBuild2 = true, ProjectALifeDevBuild = true },
    met = {},
    turn = {},
    lastTickMs = 0,
    metrics = { met = 0, joined = 0, refused = 0, spawned = 0, recruited = 0 },
}
ProjectALife.TestCompanions = Pack

function Pack.enabled()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(Pack.row) == true
end

function Pack.devBuild()
    return Pack.devIds[Catalog.MOD_ID] == true
end

function Pack.active()
    return Pack.enabled() and Pack.devBuild()
end

function Pack.profileId(key)
    return Data.profilePrefix .. tostring(key)
end

function Pack.keyOf(profileId)
    for _, key in ipairs(Data.order) do
        if Pack.profileId(key) == profileId then return key end
    end
    return nil
end

function Pack.isPackId(profileId)
    return Pack.keyOf(profileId) ~= nil
end

function Pack.ids()
    local ids = {}
    for _, key in ipairs(Data.order) do ids[#ids + 1] = Pack.profileId(key) end
    return ids
end

function Pack.copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = Pack.copy(item) end
    return result
end

function Pack.rgb(text)
    local r, g, b = string.match(tostring(text or ""), "^([%d%.]+),([%d%.]+),([%d%.]+)$")
    return { r = tonumber(r) or 0.5, g = tonumber(g) or 0.5, b = tonumber(b) or 0.5 }
end

function Pack.buildFaction(source)
    local faction = Pack.copy(source)
    faction.id = Data.factionId
    faction.general = { name = Data.factionName, category = Data.category, description = Data.about }
    local spawn = faction.spawn
    if type(spawn) ~= "table" then spawn = {}; faction.spawn = spawn end
    spawn.enabled, spawn.natural, spawn.odds = true, false, 0
    spawn.firstDay, spawn.lastDay = 0, 3650
    spawn.fewest, spawn.most = 1, #Data.order
    spawn.visitorOnly, spawn.hiddenFromSpawn = nil, nil
    return faction
end

function Pack.buildProfile(key, source)
    local def = Data.members[key]
    local profile = Pack.copy(source)
    profile.id = Pack.profileId(key)
    profile.shippedProgression = false
    local g = profile.general
    g.faction, g.name, g.fixedName, g.nameMode = Data.factionId, def.name, def.name, "fixed"
    g.female, g.skin = def.female == true, def.skin or 0
    g.hairStyle, g.hairColor, g.beardStyle, g.beardColor = def.hair, def.hairTint, def.beard or "", def.hairTint
    g.healthHP, g.strength, g.endurance, g.awareness, g.aiming = def.hp, def.might, def.stamina, def.alertness, def.aiming
    g.voiceProfile, g.role, g.rank, g.spawnWeight = def.voice, def.role, "Regular", 1
    g.tags = "companion, test, " .. key
    g.ammoMode, g.primaryMagazines, g.secondaryMagazines = def.kit.ammoMode, def.kit.mainMags, def.kit.sideMags
    profile.weapons = { primary = def.weapons.primary, secondary = def.weapons.secondary, melee = def.weapons.melee }
    profile.ammo = { primary = def.kit.mainRounds, secondary = def.kit.sideRounds }
    profile.clothing = Pack.copy(def.clothing)
    profile.outfitEnabled = { A = true, B = true, C = true, D = true, E = false, F = false }
    profile.outfitSeason = Pack.copy(Data.seasons)
    for set in pairs(Data.seasons) do profile["outfit" .. set] = Pack.copy(def.outfits[set]) end
    profile.weaponAttachments = Pack.copy(def.fittings)
    local overrides = type(profile.moduleOverrides) == "table" and profile.moduleOverrides or {}
    for habit, value in pairs(def.habits) do overrides[habit] = value end
    profile.moduleOverrides = overrides
    return profile
end

function Pack.ownsId(id)
    return id == Data.factionId or Pack.isPackId(id)
end

function Pack.enrich(loaded)
    if not Pack.active() or type(loaded) ~= "table" or type(loaded.factions) ~= "table" then return false end
    if loaded.factions[Data.factionId] ~= nil then return true end
    local base = loaded.factions.alife_companions
    local source = type(loaded.npcs) == "table" and loaded.npcs[Data.source] or nil
    if base == nil or source == nil then return false end
    local faction = Pack.buildFaction(base)
    loaded.factions[faction.id] = faction
    loaded.factionOrder[#loaded.factionOrder + 1] = faction
    for _, key in ipairs(Data.order) do
        local profile = Pack.buildProfile(key, source)
        loaded.npcs[profile.id] = profile
        loaded.npcOrder[#loaded.npcOrder + 1] = profile
    end
    return true
end

function Pack.register()
    local rules = ProjectALife.CompanionRules
    local gate = ProjectALife.HireGate
    if rules == nil or not Pack.active() then return false end
    for _, key in ipairs(Data.order) do
        local def = Data.members[key]
        local id = Pack.profileId(key)
        rules.PROFILES[id] = { id = id, name = def.name, female = def.female, hairColor = Pack.rgb(def.hairTint),
            skills = Pack.copy(def.skills), likes = Pack.copy(Data.likes), dislikes = Pack.copy(Data.dislikes) }
        if gate ~= nil then gate.data.profiles[id] = Data.hireLevel end
    end
    return true
end

function Pack.say(uid, kind, player)
    local actors = ProjectALife.ActorRegistry
    local companions = ProjectALife.Companions
    local speech = ProjectALife.Speech
    if actors == nil or companions == nil or speech == nil or type(speech.say) ~= "function" then return false end
    local record = actors.read(uid)
    local key = type(record) == "table" and Pack.keyOf(record.profileId) or nil
    if key == nil then return false end
    local list = Data.members[key].lines[kind]
    if type(list) ~= "table" or #list == 0 then return false end
    local slot = kind .. ":" .. tostring(uid)
    local index = (Pack.turn[slot] or 0) % #list + 1
    Pack.turn[slot] = index
    local shell = companions.shellOf(uid)
    if shell == nil then return false end
    return speech.say(shell, list[index], { face = player, earshot = 20 }) == true
end

function Pack.afterRecruit(player, uid, ok)
    if ok == true then
        Pack.metrics.joined = Pack.metrics.joined + 1
        Pack.say(uid, "join", player)
    elseif ok == false then
        local actors = ProjectALife.ActorRegistry
        local record = actors ~= nil and actors.read(uid) or nil
        if type(record) == "table" and Pack.isPackId(record.profileId) then
            Pack.metrics.refused = Pack.metrics.refused + 1
            Pack.say(uid, "refuse", player)
        end
    end
end

function Pack.authorized(player)
    local debug = ProjectALife.DebugService
    local companions = ProjectALife.Companions
    if debug == nil or type(debug.authorizedPlayer) ~= "function" or not debug.authorizedPlayer(player) then
        if companions ~= nil then companions.refuse(player, "admin_required") end
        return false
    end
    return true
end

function Pack.spawnAll(player)
    local companions = ProjectALife.Companions
    if companions == nil or not Pack.authorized(player) then return false end
    local count = 0
    for _, id in ipairs(Pack.ids()) do
        if companions.spawnProfile(player, { profile = id }) then count = count + 1 end
    end
    Pack.metrics.spawned = Pack.metrics.spawned + count
    return count > 0
end

function Pack.recruitAll(player)
    local companions = ProjectALife.Companions
    if companions == nil or not Pack.authorized(player) then return false end
    local count = 0
    for _, id in ipairs(Pack.ids()) do
        local uid = companions.findProfileRecord(id)
        local shell = uid ~= nil and companions.shellOf(uid) or nil
        if shell ~= nil then
            companions.bringNear(shell, player)
            if companions.recruit(player, uid) == true then count = count + 1 end
        end
    end
    Pack.metrics.recruited = Pack.metrics.recruited + count
    return count > 0
end

function Pack.players()
    local list = {}
    if type(getOnlinePlayers) == "function" then
        local online = getOnlinePlayers()
        if online ~= nil and type(online.size) == "function" and online:size() > 0 then
            for index = 0, online:size() - 1 do list[#list + 1] = online:get(index) end
            return list
        end
    end
    if type(getSpecificPlayer) == "function" then
        local player = getSpecificPlayer(0)
        if player ~= nil then list[1] = player end
    end
    return list
end

function Pack.contact(uid, record, now)
    local companions = ProjectALife.Companions
    if type(record.memory) == "table" and type(record.memory.companion) == "table" then return end
    local shell = companions.shellOf(uid)
    if shell == nil then return end
    for _, player in ipairs(Pack.players()) do
        if companions.flatDistance(shell, player) <= Data.contactReach then
            local slot = tostring(uid) .. ":" .. tostring(companions.playerKey(player))
            if now - (Pack.met[slot] or -Data.contactGapMs) >= Data.contactGapMs then
                Pack.met[slot] = now
                Pack.metrics.met = Pack.metrics.met + 1
                Pack.say(uid, "meet", player)
            end
            return
        end
    end
end

function Pack.tick()
    if not Pack.active() then return end
    if type(isClient) == "function" and isClient() then return end
    if not Pack.wrapped then Pack.wrap() end
    local companions = ProjectALife.Companions
    local actors = ProjectALife.ActorRegistry
    if companions == nil or actors == nil or type(actors.records) ~= "table" then return end
    local now = companions.nowMs()
    if now - Pack.lastTickMs < Data.contactTickMs then return end
    Pack.lastTickMs = now
    for uid, record in pairs(actors.records) do
        if type(record) == "table" and record.lifecycle == "active" and Pack.isPackId(record.profileId) then
            pcall(Pack.contact, uid, record, now)
        end
    end
end

function Pack.wrap()
    local companions = ProjectALife.Companions
    if Pack.wrapped or companions == nil or type(companions.recruit) ~= "function" or type(companions.handle) ~= "function" then return false end
    local recruit, handle = companions.recruit, companions.handle
    companions.recruit = function(player, uid)
        local ok, why = recruit(player, uid)
        if Pack.enabled() then pcall(Pack.afterRecruit, player, uid, ok) end
        return ok, why
    end
    companions.handle = function(command, player, args)
        if Pack.enabled() then
            if command == "companionPackSpawn" then return Pack.spawnAll(player) end
            if command == "companionPackRecruit" then return Pack.recruitAll(player) end
        end
        return handle(command, player, args)
    end
    Pack.wrapped = true
    return true
end

function Pack.install()
    if not Pack.installed and Pack.active() then
        for _, name in ipairs({ "load", "loadFromText" }) do
            local original = Catalog[name]
            Catalog[name] = function(a, b)
                local loaded, reason = original(a, b)
                if loaded ~= nil then Pack.enrich(loaded); Catalog.keepCustom(loaded, Pack.ownsId) end
                return loaded, reason
            end
        end
        if Catalog.current ~= nil then Pack.enrich(Catalog.current); Catalog.keepCustom(Catalog.current, Pack.ownsId) end
        Pack.installed = true
    end
    Pack.register()
    if Pack.active() or not (ProjectALife.Experiments ~= nil and ProjectALife.Experiments.enabled("audfix_a15_testpack") == true) then Pack.wrap() end
    return Pack.installed == true
end

Pack.install()

if type(Events) == "table" then
    if Events.OnGameBoot ~= nil then Events.OnGameBoot.Add(Pack.install) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Pack.install) end
    if Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
        if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeTestCompanions", Pack.tick) else Events.OnTick.Add(Pack.tick) end
    end
end

return Pack
