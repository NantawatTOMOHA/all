require "ProjectALife/Talk/ALifeTalkGeneral"
require "ProjectALife/Talk/ALifeFactionTalk"
require "ProjectALife/Talk/ALifeFactionTalkServer"
require "ProjectALife/Talk/ALifeTalk"
require "ProjectALife/Talk/ALifeTalk5Home"
require "ProjectALife/Talk/ALifeContacts"
require "ProjectALife/Talk/ALifeSpeech"

ProjectALife = ProjectALife or {}

local GS = { adapters = {}, installed = {}, state = nil,
    metrics = { asked = 0, exact = 0, vague = 0, lied = 0, refused = 0, none = 0, marked = 0, contacts = 0, noted = 0, merged = 0 } }
ProjectALife.TalkGeneralServer = GS

local TG = ProjectALife.TalkGeneral
local FT = ProjectALife.FactionTalk
local FTS = ProjectALife.FactionTalkServer
local Talk = ProjectALife.Talk

GS.TAG = "ProjectALife.TalkNews.v1"

GS.settings = {
    exactLevel = 2,
    lieChance = 40,
    groupRadius = 1200,
    newsRadius = 1500,
    newsHours = 72,
    newsMax = 16,
    lootRadius = 600,
    fightMergeHours = 6,
    fightMergeTiles = 150,
}

GS.crewNouns = {
    civilian = "some families", family = "some families", worker = "some workers", rescue = "some medics",
    law = "cops", swat = "SWAT guys", military = "soldiers", elite = "soldiers",
    outlaw = "outlaws", club = "bikers", crime = "gangsters", raider = "raiders", gang = "gangbangers", prison = "escaped cons",
}

GS.placeNouns = { house = "the house", motel = "the motel", warehouse = "the warehouse", gas = "the gas station",
    food = "the diner", store = "the store", church = "the church", school = "the school" }

GS.seasonTails = {
    summer = "and this heat.. it's killing us", autumn = "and it's getting cold already",
    winter = "and this cold, God, the cold", spring = "at least it's warming up",
}
GS.seasonDefault = "every day's the same now"

function GS.on()
    return TG.on()
end

function GS.hours()
    if type(GS.adapters.hours) == "function" then return GS.adapters.hours() end
    local time = type(getGameTime) == "function" and getGameTime() or nil
    if time == nil or type(time.getWorldAgeHours) ~= "function" then return 0 end
    return tonumber(time:getWorldAgeHours()) or 0
end

function GS.days()
    if type(GS.adapters.days) == "function" then return GS.adapters.days() end
    local speech = ProjectALife.Speech
    if speech ~= nil and type(speech.clock) == "function" then
        local clock = speech.clock()
        if type(clock) == "table" and tonumber(clock.daysSurvived) ~= nil then return math.floor(tonumber(clock.daysSurvived)) end
    end
    return math.floor(GS.hours() / 24)
end

function GS.span(days)
    days = math.max(0, math.floor(tonumber(days) or 0))
    if days < 1 then return "since this morning" end
    if days == 1 then return "a day" end
    if days < 14 then return tostring(days) .. " days" end
    if days < 60 then return tostring(math.floor(days / 7)) .. " weeks" end
    return tostring(math.floor(days / 30)) .. " months"
end

function GS.ago(hours)
    hours = tonumber(hours) or 0
    if hours < 3 then return "a little while ago" end
    if hours < 12 then return "earlier today" end
    if hours < 30 then return "yesterday" end
    if hours < 72 then return "a couple days back" end
    return "a while back"
end

function GS.season()
    local seasons = ProjectALife.Seasons
    local name = seasons ~= nil and type(seasons.current) == "function" and seasons.current() or nil
    return GS.seasonTails[tostring(name)] or GS.seasonDefault
end

function GS.capital(text)
    if type(text) ~= "string" or text == "" then return text end
    return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

function GS.position(object)
    if object == nil or type(object.getX) ~= "function" or type(object.getY) ~= "function" then return nil, nil end
    return tonumber(object:getX()), tonumber(object:getY())
end

function GS.area(x, y)
    local T5 = ProjectALife.Talk5Home
    if T5 == nil or x == nil or y == nil then return nil, nil end
    return T5.areaOf(x, y)
end

function GS.level(record, player)
    local level = math.floor(FTS.opinionValue(record, player) / 20)
    if level < 0 then level = 0 elseif level > 5 then level = 5 end
    return level
end

function GS.tier(record, player, stance)
    if FT.isCrew(record, player, nil) then return "exact" end
    if stance == "hostile" then return "refuse" end
    if stance == "careful" then
        if FT.roll(GS.settings.lieChance, "gq_lie") then return "lie" end
        return "refuse"
    end
    if GS.level(record, player) >= GS.settings.exactLevel then return "exact" end
    return "vague"
end

function GS.count(tier)
    GS.metrics.asked = GS.metrics.asked + 1
    if tier == "exact" then GS.metrics.exact = GS.metrics.exact + 1
    elseif tier == "vague" then GS.metrics.vague = GS.metrics.vague + 1
    elseif tier == "lie" then GS.metrics.lied = GS.metrics.lied + 1
    else GS.metrics.refused = GS.metrics.refused + 1 end
end

function GS.say(record, shell, player, key, vars, context)
    local info = FT.info(record)
    return FTS.say(record, shell, player, key, vars or {}, context, info.group)
end

function GS.nameOf(record, shell)
    local havens = ProjectALife.Havens
    if havens == nil or type(havens.annotate) ~= "function" then return nil end
    local names = havens.annotate({}, record, shell)
    if type(names.npc) == "string" and names.npc ~= "" then return names.npc end
    return nil
end

function GS.jobOf(record)
    local info = FT.info(record)
    local title = type(info.title) == "string" and info.title or ""
    title = string.gsub(title, "^%s+", "")
    if title == "" then return nil end
    return string.lower(title)
end

function GS.crewNoun(factionId)
    local catalog, layers = ProjectALife.Catalog, ProjectALife.RelationLayers
    local faction = catalog ~= nil and type(catalog.faction) == "function" and catalog.faction(factionId) or nil
    local bloc = layers ~= nil and type(layers.blocOf) == "function" and layers.blocOf(faction) or nil
    return GS.crewNouns[string.lower(tostring(bloc or ""))] or "some people", faction
end

function GS.sideOf(record, factionId)
    local catalog, layers = ProjectALife.Catalog, ProjectALife.RelationLayers
    if catalog == nil or type(catalog.faction) ~= "function" or layers == nil or type(layers.towardFaction) ~= "function" then return nil end
    local rumors = ProjectALife.Rumors
    if rumors ~= nil and type(rumors.robberFaction) == "function" and rumors.robberFaction(factionId) then return "bad" end
    local word = layers.towardFaction(catalog.faction(record.factionId), catalog.faction(factionId))
    word = string.lower(tostring(word or ""))
    if word == "hostile" then return "bad" end
    if word == "friendly" or word == "allied" then return "good" end
    return nil
end

function GS.groupsNear(record, shell)
    local sx, sy = GS.position(shell)
    local sites = ProjectALife.OutpostRegistry
    local out = {}
    if sx == nil or sites == nil or type(sites.list) ~= "function" then return out end
    local radius = GS.settings.groupRadius
    for _, site in ipairs(sites.list()) do
        local x, y = tonumber(site.x), tonumber(site.y)
        if x ~= nil and y ~= nil and site.factionId ~= nil and site.factionId ~= record.factionId and tostring(site.state) ~= "abandoned" then
            local distance = math.sqrt((x - sx) ^ 2 + (y - sy) ^ 2)
            local side = distance <= radius and GS.sideOf(record, site.factionId) or nil
            if side ~= nil and (out[side] == nil or distance < out[side].distance) then
                local town, at = GS.area(x, y)
                out[side] = { x = x, y = y, distance = distance, crew = GS.crewNoun(site.factionId), at = at or "out past here",
                    town = town, id = site.id }
            end
        end
    end
    return out
end

function GS.mark(player, spot, name)
    local havens = ProjectALife.Havens
    if spot == nil or havens == nil or type(havens.sendMarker) ~= "function" then return false end
    havens.sendMarker(player, { x = math.floor(spot.x), y = math.floor(spot.y), name = name })
    GS.metrics.marked = GS.metrics.marked + 1
    return true
end

function GS.contactNear(record, shell, player)
    local contacts = ProjectALife.Contacts
    local sx, sy = GS.position(shell)
    if sx == nil or contacts == nil or type(contacts.list) ~= "function" then return nil end
    local best, bestDistance = nil, GS.settings.groupRadius
    for _, entry in ipairs(contacts.list(player) or {}) do
        local home = type(entry) == "table" and entry.home or nil
        if type(home) == "table" and tonumber(home.x) ~= nil and tostring(entry.uid) ~= tostring(record.uid)
                and type(entry.name) == "string" and entry.name ~= "" then
            local distance = math.sqrt((tonumber(home.x) - sx) ^ 2 + (tonumber(home.y) - sy) ^ 2)
            if distance <= bestDistance then
                local _, at = GS.area(tonumber(home.x), tonumber(home.y))
                best, bestDistance = { contact = entry.name, contactat = at or "out past here" }, distance
            end
        end
    end
    if best ~= nil then GS.metrics.contacts = GS.metrics.contacts + 1 end
    return best
end

function GS.store()
    if GS.state ~= nil then return GS.state end
    local value
    if type(GS.adapters.getOrCreate) == "function" then
        value = GS.adapters.getOrCreate(GS.TAG)
    elseif ModData ~= nil and type(ModData.getOrCreate) == "function" then
        value = ModData.getOrCreate(GS.TAG)
    end
    if type(value) ~= "table" then value = {} end
    if type(value.events) ~= "table" then value.events = {} end
    GS.state = value
    return value
end

function GS.note(kind, x, y, extra)
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return false end
    local events = GS.store().events
    local hours = GS.hours()
    if kind == "fight" then
        for _, event in ipairs(events) do
            if event.kind == "fight" and hours - (tonumber(event.hours) or 0) <= GS.settings.fightMergeHours
                    and math.abs(event.x - x) + math.abs(event.y - y) <= GS.settings.fightMergeTiles then
                event.count = (tonumber(event.count) or 1) + 1
                event.hours = hours
                GS.metrics.merged = GS.metrics.merged + 1
                return true
            end
        end
    end
    local event = { kind = kind, x = math.floor(x), y = math.floor(y), hours = hours, count = 1 }
    if type(extra) == "table" then
        event.factionId, event.target = extra.factionId, extra.target
    end
    event.town = (GS.area(x, y))
    events[#events + 1] = event
    while #events > GS.settings.newsMax do table.remove(events, 1) end
    GS.metrics.noted = GS.metrics.noted + 1
    return true
end

function GS.lastEvent(shell, player)
    local sx, sy = GS.position(shell)
    if sx == nil then return nil end
    local hours = GS.hours()
    local best = nil
    for _, event in ipairs(GS.store().events) do
        local age = hours - (tonumber(event.hours) or 0)
        local near = math.sqrt((event.x - sx) ^ 2 + (event.y - sy) ^ 2) <= GS.settings.newsRadius
        if near and age >= 0 and age <= GS.settings.newsHours and (best == nil or (tonumber(event.hours) or 0) > (tonumber(best.hours) or 0)) then
            best = event
        end
    end
    return best, best ~= nil and hours - (tonumber(best.hours) or 0) or nil
end

function GS.describe(event, age, player)
    local _, at = GS.area(event.x, event.y)
    at = at or "out past here"
    local ago = GS.ago(age)
    if event.kind == "raid" then
        local crew = GS.crewNoun(event.factionId)
        local key = FT.playerKey(player)
        if key ~= nil and event.target ~= nil and tostring(event.target) == tostring(key) then
            return crew .. " came after you " .. ago .. ", the whole county heard it"
        end
        return crew .. " hit somebody " .. at .. " " .. ago
    end
    if event.kind == "heli" then return "a helicopter came over " .. (event.town or "here") .. " " .. ago end
    if event.kind == "hostage" then return "somebody's been taking prisoners " .. at end
    local dead = tonumber(event.count) or 1
    local many = dead >= 6 and "a lot of people dead" or (dead >= 3 and "a few dead" or "somebody died")
    return "there was shooting " .. at .. " " .. ago .. ", " .. many
end

function GS.answer(record, shell, player, context, key, vars, tier)
    GS.count(tier)
    local text = GS.say(record, shell, player, key, vars, context)
    if text == nil then return nil end
    return text, "answered"
end

function GS.story(record, shell, player, context)
    local tier = GS.tier(record, player, context.stance)
    local vars = { span = GS.span(GS.days()) }
    if tier == "refuse" or tier == "lie" then return GS.answer(record, shell, player, context, "GQ_STORY.refuse", vars, tier) end
    local key = "GQ_STORY.vague"
    if tier == "exact" then
        local who, job = GS.nameOf(record, shell), GS.jobOf(record)
        if who ~= nil and job ~= nil then
            key, vars.who, vars.job = "GQ_STORY.full", who, job
        elseif who ~= nil then
            key, vars.who = "GQ_STORY.name", who
        end
    end
    return GS.answer(record, shell, player, context, key, vars, tier)
end

function GS.howLong(record, shell, player, context)
    local tier = GS.tier(record, player, context.stance)
    if tier == "refuse" then return GS.answer(record, shell, player, context, "GQ_HOWLONG.refuse", {}, tier) end
    if tier == "lie" then return GS.answer(record, shell, player, context, "GQ_HOWLONG.lie", {}, tier) end
    return GS.answer(record, shell, player, context, "GQ_HOWLONG.tell", { span = GS.span(GS.days()), season = GS.season() }, tier)
end

function GS.groups(record, shell, player, context)
    local tier = GS.tier(record, player, context.stance)
    if tier == "refuse" then return GS.answer(record, shell, player, context, "GQ_GROUPS.refuse", {}, tier) end
    if tier == "lie" then return GS.answer(record, shell, player, context, "GQ_GROUPS.lie", {}, tier) end
    local near = GS.groupsNear(record, shell)
    local bad, good = near.bad, near.good
    local vars = {}
    if bad ~= nil then vars.bad, vars.badat = bad.crew, bad.at end
    if good ~= nil then vars.good, vars.goodat = good.crew, good.at end
    if bad == nil and good == nil then
        local contact = GS.contactNear(record, shell, player)
        if contact ~= nil then return GS.answer(record, shell, player, context, "GQ_GROUPS.contact", contact, tier) end
        GS.metrics.none = GS.metrics.none + 1
        return GS.answer(record, shell, player, context, "GQ_GROUPS.none", {}, tier)
    end
    if tier == "vague" then
        local spot = bad or good
        vars.town = spot.town or "here"
        return GS.answer(record, shell, player, context, bad ~= nil and "GQ_GROUPS.vague" or "GQ_GROUPS.vaguegood", vars, tier)
    end
    local key = (bad ~= nil and good ~= nil) and "GQ_GROUPS.exact" or (bad ~= nil and "GQ_GROUPS.bad" or "GQ_GROUPS.good")
    local text, why = GS.answer(record, shell, player, context, key, vars, tier)
    if text ~= nil then
        GS.mark(player, bad, "Trouble")
        GS.mark(player, good, "Friendly people")
    end
    return text, why
end

function GS.rumour(record, shell, player, context)
    local tier = GS.tier(record, player, context.stance)
    if tier == "refuse" then return GS.answer(record, shell, player, context, "GQ_RUMOUR.refuse", {}, tier) end
    if tier == "lie" then return GS.answer(record, shell, player, context, "GQ_RUMOUR.lie", {}, tier) end
    local event, age = GS.lastEvent(shell, player)
    if event == nil then
        local contact = tier == "exact" and GS.contactNear(record, shell, player) or nil
        if contact ~= nil then return GS.answer(record, shell, player, context, "GQ_RUMOUR.contact", contact, tier) end
        GS.metrics.none = GS.metrics.none + 1
        return GS.answer(record, shell, player, context, "GQ_RUMOUR.none", {}, tier)
    end
    if tier == "vague" then
        return GS.answer(record, shell, player, context, "GQ_RUMOUR.vague", { town = event.town or "here" }, tier)
    end
    local said = GS.describe(event, age, player)
    return GS.answer(record, shell, player, context, "GQ_RUMOUR.tell", { event = said }, tier)
end

function GS.news(record, shell, player, context)
    local tier = GS.tier(record, player, context.stance)
    if tier ~= "exact" and tier ~= "vague" then return nil end
    local event, age = GS.lastEvent(shell, player)
    local near = GS.groupsNear(record, shell)
    if event ~= nil and tier == "vague" then
        return GS.answer(record, shell, player, context, "GQ_RUMOUR.vague", { town = event.town or "here" }, tier)
    end
    if event ~= nil then
        local said = GS.describe(event, age, player)
        local vars = { event = said }
        if near.bad ~= nil and tier == "exact" then
            vars.bad, vars.badat = near.bad.crew, near.bad.at
            return GS.answer(record, shell, player, context, "GQ_NEWS.tell", vars, tier)
        end
        return GS.answer(record, shell, player, context, "GQ_RUMOUR.tell", vars, tier)
    end
    if near.bad ~= nil and tier == "exact" then
        return GS.answer(record, shell, player, context, "GQ_NEWS.threat", { bad = near.bad.crew, badat = near.bad.at }, tier)
    end
    return nil
end

function GS.lootSpot(record, shell, player, context)
    local tier = GS.tier(record, player, context.stance)
    if tier ~= "exact" then return nil end
    local sx, sy = GS.position(shell)
    local populate = ProjectALife.PopulateDirector
    local places = populate ~= nil and type(populate.state) == "table" and populate.state.places or nil
    local best, bestDistance = nil, GS.settings.lootRadius
    for _, place in ipairs(type(places) == "table" and places or {}) do
        local x, y = tonumber(place.x), tonumber(place.y)
        local noun = GS.placeNouns[tostring(place.category)]
        if sx ~= nil and x ~= nil and y ~= nil and noun ~= nil and place.manned ~= true then
            local distance = math.sqrt((x - sx) ^ 2 + (y - sy) ^ 2)
            if distance <= bestDistance then best, bestDistance = { x = x, y = y, noun = noun }, distance end
        end
    end
    if best ~= nil then
        local _, at = GS.area(best.x, best.y)
        return GS.answer(record, shell, player, context, "GQ_LOOT.tell", { place = best.noun, placeat = at or "out past here" }, tier)
    end
    local good = GS.groupsNear(record, shell).good
    if good ~= nil then
        return GS.answer(record, shell, player, context, "GQ_LOOT.safe", { good = good.crew, goodat = good.at }, tier)
    end
    return nil
end

GS.handlers = { GQ_STORY = GS.story, GQ_HOWLONG = GS.howLong, GQ_GROUPS = GS.groups, GQ_RUMOUR = GS.rumour,
    ASK_NEWS = GS.news, ASK_LOOT_SPOT = GS.lootSpot }

function GS.handlerFor(id, previous)
    return function(record, shell, player, context, now, text, asked)
        if GS.on() and type(record) == "table" and type(context) == "table" then
            local said, why = GS.handlers[id](record, shell, player, context)
            if said ~= nil then return said, why end
        end
        if type(previous) == "function" then return previous(record, shell, player, context, now, text, asked) end
        return nil
    end
end

function GS.installHandlers()
    if GS.installed.handlers == true then return true end
    for id in pairs(GS.handlers) do
        Talk.choiceHandlers[id] = GS.handlerFor(id, Talk.choiceHandlers[id])
    end
    GS.installed.handlers = true
    return true
end

function GS.wrap(module, name, after)
    if type(module) ~= "table" or type(module[name]) ~= "function" then return false end
    local previous = module[name]
    module[name] = function(...)
        local a, b, c, d = previous(...)
        if GS.on() then pcall(after, a, ...) end
        return a, b, c, d
    end
    return true
end

function GS.installHooks()
    local raids, heli, captives, registry = ProjectALife.RaidDirector, ProjectALife.HeliArrival, ProjectALife.Captives, ProjectALife.ActorRegistry
    if GS.installed.raid ~= true and GS.wrap(raids, "start", function(ok)
        local state = raids.state
        if ok == true and type(state) == "table" then GS.note("raid", state.objectiveX, state.objectiveY, { factionId = state.factionId, target = state.targetUsername }) end
    end) then GS.installed.raid = true end
    if GS.installed.heli ~= true and GS.wrap(heli, "launch", function(ok, player)
        if ok == true then GS.note("heli", GS.position(player)) end
    end) then GS.installed.heli = true end
    if GS.installed.hostage ~= true and GS.wrap(captives, "take", function(ok, player)
        if ok == true then GS.note("hostage", GS.position(player)) end
    end) then GS.installed.hostage = true end
    if GS.installed.fight ~= true and GS.wrap(registry, "markDead", function(dead, uid, revision, generation, position)
        if dead ~= nil and dead ~= false and type(position) == "table" then GS.note("fight", position.x, position.y) end
    end) then GS.installed.fight = true end
end

function GS.install()
    GS.installHandlers()
    GS.installHooks()
    return true
end

GS.install()

if type(Events) == "table" then
    if Events.OnGameStart ~= nil and type(Events.OnGameStart.Add) == "function" then Events.OnGameStart.Add(GS.install) end
    if Events.OnServerStarted ~= nil and type(Events.OnServerStarted.Add) == "function" then Events.OnServerStarted.Add(GS.install) end
end

return GS
