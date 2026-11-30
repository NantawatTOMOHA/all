-- Resident talk (shared): people living at a base talk to its own players as their people, not as strangers met on
-- the road. Here: who is "home" to whom, our lines (IG_UI keys, translated where they're shown), and the answers built
-- from what we know of them. The hooks into A-Life's conversation are in TalkHooks.lua (feature resident_talk, sandbox
-- Residents_Talk).
--
-- A spoken line of ours goes through A-Life's Speech.say, so bubbles, the talk window, typed chat and its transcript all
-- show it; it travels as a marker (RT.PREFIX, then key(args), args escaped, a nested line as ~key(...)) and each machine
-- that shows it translates it (the AudioPolicy.caption wrap). A dedicated server has none of our texts; RT.text reads
-- the English there (J.t's server copy), for logs.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local RT = J.ResidentTalk or {}
J.ResidentTalk = RT
RT.PREFIX = "~ALJ~"
RT.KEY = "IGUI_ALJ_ResTalk_"
RT.GROUP = "JimmyHome"
RT.metrics = RT.metrics or { said = 0, replaced = 0, silenced = 0, hidden = 0, translated = 0, answered = 0, pinned = 0 }
RT.newsHours = 72          -- base news older than this isn't "news"
RT.voicedShare = 50        -- percent of the time a voiced variant (Rough / Trained / Fresh) is said, when one exists
RT.last = RT.last or {}    -- uid .. pool -> the variant said last (not twice running)
RT.counts = RT.counts or {}

-- ---------------------------------------------------------------- the marker
local function esc(v)
    return (string.gsub(tostring(v), "[%%%(%),~]", function(c) return string.format("%%%02X", string.byte(c)) end))
end
local function unesc(v)
    return (string.gsub(v, "%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

-- A line: { k = key, a = { args } }; an argument is a string, a number or another line.
function RT.line(key, ...)
    local args = { ... }
    for i = 1, select("#", ...) do if args[i] == nil then args[i] = "" end end
    return { k = key, a = args }
end

function RT.encode(line)
    local parts = {}
    for _, v in ipairs(type(line.a) == "table" and line.a or {}) do
        if type(v) == "table" and type(v.k) == "string" then parts[#parts + 1] = "~" .. RT.encode(v)
        else parts[#parts + 1] = esc(v) end
    end
    return tostring(line.k) .. "(" .. table.concat(parts, ",") .. ")"
end

function RT.marker(line) return RT.PREFIX .. RT.encode(line) end

-- Parse key(args) from text at pos: the line and the position after it, or nil.
local function parse(text, pos)
    local open = string.find(text, "(", pos, true)
    if open == nil then return nil end
    local key = string.sub(text, pos, open - 1)
    if not string.match(key, "^[%w_]+$") then return nil end
    local line, i = { k = key, a = {} }, open + 1
    if string.sub(text, i, i) == ")" then return line, i + 1 end
    while i <= #text do
        local arg
        if string.sub(text, i, i) == "~" then
            arg, i = parse(text, i + 1)
            if arg == nil then return nil end
        else
            local stop = string.find(text, "[,%)]", i)
            if stop == nil then return nil end
            arg, i = unesc(string.sub(text, i, stop - 1)), stop
        end
        line.a[#line.a + 1] = arg
        local c = string.sub(text, i, i)
        if c == ")" then return line, i + 1 end
        if c ~= "," then return nil end
        i = i + 1
    end
    return nil
end

function RT.decode(text)
    if type(text) ~= "string" or string.sub(text, 1, #RT.PREFIX) ~= RT.PREFIX then return nil end
    return (parse(text, #RT.PREFIX + 1))
end

function RT.hasMarker(text)
    return type(text) == "string" and string.find(text, RT.PREFIX, 1, true) ~= nil
end

-- One of A-Life's own English texts (a faction's name, a preset's title) as an argument: each machine that shows the line
-- puts it in its language through A-Life's Text.ui, as A-Life's own windows do (RT.textOf).
RT.ALIFE_TEXT = "ALJ_ALIFE_TEXT"
function RT.alifeText(english) return RT.line(RT.ALIFE_TEXT, english) end

-- A line in this machine's language.
function RT.textOf(line)
    if type(line) ~= "table" then return tostring(line or "") end
    if line.k == RT.ALIFE_TEXT then
        local english = type(line.a) == "table" and line.a[1] or nil
        local text = ProjectALife and ProjectALife.Text
        if type(english) == "string" and type(text) == "table" and type(text.ui) == "function" then
            local ok, out = pcall(text.ui, english)
            if ok and type(out) == "string" and out ~= "" then return out end
        end
        return tostring(english or "")
    end
    local args = {}
    for i, v in ipairs(type(line.a) == "table" and line.a or {}) do
        args[i] = type(v) == "table" and RT.textOf(v) or v
    end
    return J.t(line.k, unpack(args))
end

-- Every marker in text translated (a marker may sit inside other words); text without one as it is.
function RT.render(text)
    if not RT.hasMarker(text) then return text end
    local out, pos = {}, 1
    while true do
        local at = string.find(text, RT.PREFIX, pos, true)
        if at == nil then out[#out + 1] = string.sub(text, pos) break end
        out[#out + 1] = string.sub(text, pos, at - 1)
        local line, after = parse(text, at + #RT.PREFIX)
        if line == nil then out[#out + 1] = string.sub(text, at) break end
        out[#out + 1] = RT.textOf(line)
        pos = after
    end
    RT.metrics.translated = RT.metrics.translated + 1
    return table.concat(out)
end
RT.text = RT.render

-- ---------------------------------------------------------------- who is home to whom
function RT.on() return J.enabled("resident_talk") end

function RT.residentOf(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    local resident = memory and J.jimmyField(memory, "jimmyResident") or nil
    return type(resident) == "table" and resident.baseId ~= nil and resident or nil
end

-- The resident record's jimmyResident when player is one of their base's people (and the feature is on), else nil.
function RT.home(record, player)
    if player == nil or type(record) ~= "table" or not RT.on() then return nil end
    local resident = RT.residentOf(record)
    if resident == nil then return nil end
    local ok, member = pcall(R.isMember, resident.baseId, player)
    return ok and member == true and resident or nil
end

-- The base whose crew lists this uid. The server keeps base.crew on the base data (Residents/Server.lua R.syncCrew), which
-- every machine holds: a talk window's record (TalkMenu.recordFor) can be missing or stale on a client, and the uid is
-- always there.
function RT.crewBase(uid)
    local B = J.BaseAreas
    if uid == nil or B == nil then return nil end
    uid = tostring(uid)
    for id, base in pairs(B.data().bases) do
        if type(base) == "table" and type(base.crew) == "table" and base.crew[uid] == true then return id end
    end
    return nil
end

-- RT.home for a window that has a uid and maybe a record: with no record that says who they are (none, or one without
-- our fields), the base crew list does. A record that is some other base's resident stays that base's.
function RT.homeOf(uid, record, player)
    if player == nil or not RT.on() then return nil end
    local resident = RT.home(record, player)
    if resident ~= nil then return resident end
    if RT.residentOf(record) ~= nil then return nil end
    if uid == nil and type(record) == "table" then uid = record.uid end
    local baseId = RT.crewBase(uid)
    if baseId == nil then return nil end
    local ok, member = pcall(R.isMember, baseId, player)
    return ok and member == true and { baseId = baseId } or nil
end

-- The same by player key (A-Life's Names.knows has only the key).
function RT.memberKey(baseId, key)
    local B = J.BaseAreas
    local base = B and B.base(baseId)
    if base == nil or key == nil then return false end
    key = tostring(key)
    if base.createdBy == key or (base.ownerKind == "player" and base.owner == key) then return true end
    if not J.isMultiplayer() then return true end
    return base.ownerKind == "faction" and J.factionOfKey(key) == base.owner
end

-- ---------------------------------------------------------------- who they are
function RT.playerName(player)
    local _, desc = J.call(player, "getDescriptor")
    local _, first = J.call(desc, "getForename")
    if type(first) == "string" and first ~= "" then return first end
    return J.username(player) or J.t(RT.KEY .. "You")
end

function RT.baseName(baseId)
    local B = J.BaseAreas
    local base = B and B.base(baseId)
    local name = type(base) == "table" and base.name or nil
    return type(name) == "string" and name ~= "" and name or RT.KEY .. "OurPlace"
end

function RT.ownName(record)
    local first = J.splitName(J.nameOf(record, J.t(RT.KEY .. "Me")))
    return first
end

-- Their way of talking, from A-Life's dialogue role for them (DialogueRoles.describe: their pinned role, or their
-- preset's): "Rough" (outlaw, raider, gang... registers), "Trained" (law, military...), "Fresh" (a fresh temperament),
-- else nil (plain).
RT.rough = { outlaw = true, raider = true, gang = true, club = true, crime = true, prison = true }
RT.trained = { law = true, swat = true, military = true, elite = true }
function RT.voiceOf(record)
    local roles = ProjectALife and ProjectALife.DialogueRoles
    if type(roles) ~= "table" or type(roles.describe) ~= "function" then return nil end
    local ok, who = pcall(roles.describe, record, nil)
    if not ok or type(who) ~= "table" then return nil end
    if RT.trained[who.register] then return "Trained" end
    if RT.rough[who.register] then return "Rough" end
    if who.temperament == "fresh" then return "Fresh" end
    return nil
end

-- ---------------------------------------------------------------- picking a line
function RT.count(prefix)
    local n = RT.counts[prefix]
    if n == nil then
        n = #J.lines(prefix)
        RT.counts[prefix] = n
    end
    return n
end

function RT.roll(n)
    if n <= 1 then return 1 end
    if type(ZombRand) == "function" then
        local ok, v = pcall(ZombRand, n)
        if ok and tonumber(v) then return tonumber(v) + 1 end
    end
    return math.random(1, n)
end

-- One variant's key of pool (IGUI_ALJ_ResTalk_<pool>_<n>, or <pool><voice>_<n> some of the time), never the one this
-- person said last when there are more.
function RT.pickKey(pool, voice, uid)
    local prefix = RT.KEY .. pool
    if voice ~= nil and RT.count(prefix .. voice) > 0 and (RT.count(prefix) == 0 or RT.roll(100) <= RT.voicedShare) then
        prefix = prefix .. voice
    end
    local n = RT.count(prefix)
    if n == 0 then return nil end
    local slot = tostring(uid) .. ":" .. prefix
    local i = RT.roll(n)
    if n > 1 and RT.last[slot] == i then i = i % n + 1 end
    RT.last[slot] = i
    return prefix .. "_" .. i
end

-- The arguments every line of ours may use: %1 the player's first name, %2 the base's name, %3 their own first name.
function RT.args(record, player)
    local resident = RT.residentOf(record) or {}
    return RT.playerName(player), RT.baseName(resident.baseId), RT.ownName(record)
end

-- A line from one of our simple pools, with the usual arguments and any more after them (%4...).
function RT.pooled(pool, record, player, ...)
    local key = RT.pickKey(pool, RT.voiceOf(record), type(record) == "table" and record.uid or "?")
    if key == nil then return nil end
    local a1, a2, a3 = RT.args(record, player)
    return RT.line(key, a1, a2, a3, ...)
end

-- Two or three lines said as one.
function RT.joined(...)
    local parts = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if v ~= nil then parts[#parts + 1] = v end
    end
    if #parts <= 1 then return parts[1] end
    return RT.line(RT.KEY .. "Join" .. #parts, unpack(parts))
end

-- ---------------------------------------------------------------- answers from what we know
local function hours() return J.worldHours() end

-- How they're holding up: the worst of a bite, pain, grief, hunger, thirst, tiredness, sickness and stress, else fine.
-- Pain is the severity of every wound not bandaged or splinted: with A-Life's own wounds running
-- (J.alifeWoundsOn) from its list (memory.injuries, entries { p, k, s, h, b, sp }: the only record of a wound there),
-- else from ours (memory.jimmyBody).
RT.holdingAt = { hunger = 60, thirst = 60, fatigue = 70, sickness = 40, stress = 50, pain = 30 }
function RT.pain(memory)
    local pain = 0
    if J.alifeWoundsOn() then
        for _, i in ipairs(type(memory.injuries) == "table" and memory.injuries or {}) do
            if type(i) == "table" and i.b ~= true and i.sp ~= true then pain = pain + (tonumber(i.s) or 0) end
        end
        return pain
    end
    local body = J.jimmyField(memory, "jimmyBody")
    for _, i in ipairs(type(body) == "table" and type(body.injuries) == "table" and body.injuries or {}) do
        if not i.bandaged and not i.splinted then pain = pain + (tonumber(i.severity) or 0) end
    end
    return pain
end

function RT.holdingKind(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or {}
    if J.infectionOf(memory) ~= nil then return "Bitten" end
    local pain = RT.pain(memory)
    if pain >= RT.holdingAt.pain then return "Hurt" end
    local grief = J.jimmyField(memory, "jimmyGrief")
    if type(grief) == "table" and grief.name ~= nil and hours() < (tonumber(grief.untilHours) or 0) then return "Grief", grief.name end
    local needs = J.jimmyField(memory, "jimmyNeeds")
    needs = type(needs) == "table" and needs or {}
    for _, kind in ipairs({ "hunger", "thirst", "fatigue", "sickness", "stress" }) do
        if (tonumber(needs[kind]) or 0) >= RT.holdingAt[kind] then
            return ({ hunger = "Hungry", thirst = "Thirsty", fatigue = "Tired", sickness = "Sick", stress = "Stressed" })[kind]
        end
    end
    return "Fine"
end

function RT.holding(record, player)
    local kind, arg = RT.holdingKind(record)
    return RT.pooled("Holding" .. kind, record, player, arg)
end

-- What they're on, in their own words: a pool for their task's kind (Tasks.lua memory.jimmyTask.kind; the hover tag's
-- text is a tag about them, not something they'd say), %4 the name of whoever they mourn; the alarm and staying on past a
-- watch have their own. A kind without a pool, or no task: what their schedule has them doing.
RT.doingKinds = { sleep = "Sleep", guard = "Guard", work = "Work", train = "Train", free = "Free", trip = "Trip" }
RT.taskPools = { escort = "Escort", follow = "Follow", wait = "Wait", patrol = "Patrol", mission_out = "MissionOut",
    mission = "Mission", alert = "Alert", body_carry = "BodyCarry", body_get = "BodyGet", fetch = "Fetch", cleanup = "Cleanup",
    train = "Train", work = "Work", relieving = "Relieving", guard = "Guard", grieve = "Grieve", sleep = "Sleep",
    relax = "Relax", meal = "Meal", smoke = "Smoke", read = "Read", exercise = "Exercise", rest = "Rest" }
function RT.taskPool(task)
    if type(task) ~= "table" then return nil end
    if task.key == "IGUI_ALJ_Tasks_Alarm" then return "DoingTaskAlarm" end
    if task.key == "IGUI_ALJ_Tasks_Overtime" then return "DoingTaskOvertime" end
    local pool = task.kind ~= nil and RT.taskPools[task.kind] or nil
    return pool ~= nil and "DoingTask" .. pool or nil
end

function RT.doing(record, player)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or {}
    if J.jimmyField(memory, "jimmyMission") ~= nil then return RT.pooled("DoingTrip", record, player) end
    local task = J.jimmyField(memory, "jimmyTask")
    local pool = RT.taskPool(task)
    if pool ~= nil then
        local detail = task.kind == "grieve" and type(task.detail) == "string" and task.detail or nil
        local line = RT.pooled(pool, record, player, detail)
        if line ~= nil then return line end
    end
    local resident = RT.residentOf(record) or {}
    return RT.pooled("Doing" .. (RT.doingKinds[tostring(resident.now)] or "Nothing"), record, player)
end

-- What they do around here, for "What do you do around here?": their job on the roster (a worker's job, a sentry, a
-- scavenger, else an all-rounder), their specialty if they have one, and what they're on now. The job and specialty lines
-- are the same every time for the same person (a variant picked by their uid, never at random): a job is a fact.
RT.jobNames = { woodcutter = "Woodcutter", carpenter = "Carpenter", branches = "Branches", twigs = "Twigs", stones = "Stones",
    quartermaster = "Quartermaster", farmer = "Farmer" }
RT.roleNames = { sentry = "Sentry", scavenger = "Scavenger" }

local function hashOf(text)
    local h = 7
    for i = 1, #text do h = (h * 31 + string.byte(text, i)) % 1000003 end
    return h
end

-- The pool of their job line.
function RT.jobPool(record)
    local resident = RT.residentOf(record) or {}
    local role = type(resident.role) == "table" and resident.role or nil
    if role ~= nil and role.k == "worker" and RT.jobNames[tostring(role.job)] ~= nil then return "JobAs" .. RT.jobNames[tostring(role.job)] end
    if role ~= nil and RT.roleNames[tostring(role.k)] ~= nil then return "JobAs" .. RT.roleNames[tostring(role.k)] end
    return "JobAsAll"
end

-- The pool of their specialty line (A-Life's primary conduct, R.specialtyKeys), or nil.
function RT.specialtyPool(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or {}
    local conduct = memory.conduct
    if type(conduct) ~= "string" or R.specialtyKeys[conduct] == nil then return nil end
    return "JobSpec" .. string.upper(string.sub(conduct, 1, 1)) .. string.sub(conduct, 2)
end

-- One line of pool, the variant chosen by their uid (the same one every time).
function RT.stable(pool, record, player)
    local prefix = RT.KEY .. pool
    local n = RT.count(prefix)
    if n == 0 then return nil end
    local a1, a2, a3 = RT.args(record, player)
    return RT.line(prefix .. "_" .. (hashOf(tostring(record.uid) .. ":" .. pool) % n + 1), a1, a2, a3)
end

function RT.job(record, player)
    local specialty = RT.specialtyPool(record)
    return RT.joined(RT.stable(RT.jobPool(record), record, player), specialty ~= nil and RT.stable(specialty, record, player) or nil,
        RT.doing(record, player))
end

-- The news items a resident would tell (Residents/News.lua's key -> our spoken key IGUI_ALJ_ResTalk_Said_<name> and
-- which of the item's arguments it takes, as its %1, %2): what happened, not the News tab's notes about rules, rosters
-- and settings, and each a sentence of its own for the NewsOne / NewsTwo lines.
RT.newsSaid = {
    IGUI_ALJ_News_Alarm = { "Alarm" }, IGUI_ALJ_News_Bitten = { "Bitten", 1 }, IGUI_ALJ_News_Died = { "Died", 1 },
    IGUI_ALJ_News_Evicted = { "Evicted", 1 }, IGUI_ALJ_News_Hungry = { "Hungry" }, IGUI_ALJ_News_Joined = { "Joined", 1 },
    IGUI_ALJ_News_Left = { "Left", 1 }, IGUI_ALJ_News_MissionLost = { "MissionLost" }, IGUI_ALJ_News_MissionOut = { "MissionOut", 1 },
    IGUI_ALJ_Roster_TripLeft = { "MissionOut", 1 }, IGUI_ALJ_News_RaidHeld = { "RaidHeld" }, IGUI_ALJ_News_RaidLost = { "RaidLost" },
    IGUI_ALJ_News_TraderArrived = { "TraderArrived", 1 }, IGUI_ALJ_News_TraderLeft = { "TraderLeft", 1 },
    IGUI_ALJ_News_TraderKilled = { "TraderKilled", 1 }, IGUI_ALJ_News_TraderFled = { "TraderFled", 1 },
    IGUI_ALJ_News_TraderAllDead = { "TraderAllDead", 1 }, IGUI_ALJ_News_Trained = { "Trained", 1 },
    IGUI_ALJ_News_TrainedFree = { "Trained", 1 }, IGUI_ALJ_News_Caffeine = { "Caffeine", 1 },
}

-- The base's news (Residents/News.lua: { h, k, a }, newest last) in the last RT.newsHours that a resident would tell
-- (RT.newsSaid), newest first; on the server.
function RT.recentNews(baseId)
    local news = R.news
    local B = J.BaseAreas
    local base = B and B.base(baseId)
    if base == nil or type(news) ~= "table" or type(news.recent) ~= "function" then return {} end
    local ok, items = pcall(news.recent, { base }, 12)
    local out, now = {}, hours()
    for _, item in ipairs(ok and type(items) == "table" and items or {}) do
        if type(item.k) == "string" and RT.newsSaid[item.k] ~= nil and now - (tonumber(item.h) or -1e9) <= RT.newsHours then out[#out + 1] = item end
    end
    return out
end

-- A news item as they'd say it (RT.newsSaid).
function RT.newsLine(item)
    local said = RT.newsSaid[item.k]
    local a = type(item.a) == "table" and item.a or {}
    local args = {}
    for i = 2, #said do
        local v = a[said[i]]
        args[#args + 1] = (type(v) == "string" or type(v) == "number") and v or tostring(v or "")
    end
    return RT.line(RT.KEY .. "Said_" .. said[1], unpack(args))
end
local newsLine = RT.newsLine

function RT.news(record, player)
    local resident = RT.residentOf(record) or {}
    local items = RT.recentNews(resident.baseId)
    if #items >= 2 then return RT.pooled("NewsTwo", record, player, newsLine(items[1]), newsLine(items[2])) end
    if #items == 1 then return RT.pooled("NewsOne", record, player, newsLine(items[1])) end
    local data = type(R.data) == "function" and R.data() or nil
    if type(data) == "table" and type(data.hungrySince) == "table" and data.hungrySince[resident.baseId] ~= nil then
        return RT.pooled("NewsHungry", record, player)
    end
    return RT.pooled("NewsQuiet", record, player)
end

-- How long they've been here and where they came from (their old faction, and their preset's title from its
-- "Faction - Title" label), and whether it was you who brought them in.
-- Both are A-Life's English texts, sent as RT.alifeText: the machine that shows the line puts them in its language.
function RT.factionLabel(id)
    local catalog = ProjectALife and ProjectALife.Catalog
    if id == nil or type(catalog) ~= "table" or type(catalog.faction) ~= "function" then return nil end
    local ok, faction = pcall(catalog.faction, id)
    local name = ok and type(faction) == "table" and type(faction.general) == "table" and faction.general.name or nil
    return type(name) == "string" and name ~= "" and RT.alifeText(name) or nil
end

function RT.titleOf(profileId)
    local catalog = ProjectALife and ProjectALife.Catalog
    if profileId == nil or type(catalog) ~= "table" or type(catalog.npc) ~= "function" then return nil end
    local ok, profile = pcall(catalog.npc, profileId)
    local label = ok and type(profile) == "table" and type(profile.general) == "table" and profile.general.name or nil
    local title = type(label) == "string" and string.match(label, " %- (.+)$") or nil
    return title ~= nil and RT.alifeText(title) or nil
end

function RT.since(record, player)
    local resident = RT.residentOf(record) or {}
    local since = tonumber(resident.since)
    local days = since ~= nil and math.max(0, math.floor((hours() - since) / 24)) or nil
    local first
    if days == nil then first = RT.pooled("SinceLong", record, player)
    elseif days < 1 then first = RT.pooled("SinceToday", record, player)
    elseif days == 1 then first = RT.pooled("SinceOneDay", record, player)
    else first = RT.pooled("SinceDays", record, player, days) end
    local factionId = resident.originalFaction or resident.fromFaction
    local faction = factionId ~= nil and not R.isProfileCopy(factionId) and string.sub(tostring(factionId), 1, 6) ~= "jimmy_"
        and RT.factionLabel(factionId) or nil
    local title = RT.titleOf(resident.originalProfile)
    local from
    if faction ~= nil and title ~= nil then from = RT.pooled("FromFactionTitle", record, player, faction, title)
    elseif faction ~= nil then from = RT.pooled("FromFaction", record, player, faction)
    else from = RT.pooled("FromRoad", record, player) end
    local key = J.playerKey(player)
    local brought = key ~= nil and resident.recruitedBy == key and RT.pooled("BroughtByYou", record, player) or nil
    return RT.joined(first, from, brought)
end

-- What they think of you: A-Life's opinion of you (NpcOpinion, 1.4), in their words; and you brought them in.
RT.opinionTiers = { { 60, "Great" }, { 25, "Good" }, { -5, "Fine" }, { -30, "Cool" } }
function RT.opinionValue(record, player)
    local opinion = ProjectALife and ProjectALife.NpcOpinion
    if type(opinion) == "table" and type(opinion.valueOf) == "function" then
        local ok, v = pcall(opinion.valueOf, record, player)
        if ok and tonumber(v) then return tonumber(v) end
    end
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or {}
    local key = J.playerKey(player)
    local row = key ~= nil and type(memory.opinion) == "table" and memory.opinion[key] or nil
    return type(row) == "table" and tonumber(row.v) or nil
end

function RT.opinion(record, player)
    local v = RT.opinionValue(record, player)
    local tier = "Fine"
    if v ~= nil then
        tier = "Bad"
        for _, t in ipairs(RT.opinionTiers) do if v >= t[1] then tier = t[2] break end end
    end
    local resident = RT.residentOf(record) or {}
    local key = J.playerKey(player)
    local brought = key ~= nil and resident.recruitedBy == key and (tier == "Great" or tier == "Good" or tier == "Fine")
        and RT.pooled("BroughtByYou", record, player) or nil
    return RT.joined(RT.pooled("Opinion" .. tier, record, player), brought)
end

-- A greeting: "welcome back" lines (GreetBack) only for a player who has been away - this machine heard none of the base's
-- people talk to them for RT.backHours, after having done so before (RT.seenAt, this session); else plain ones (Greet):
-- greetings fire whenever a player comes near a resident or opens their talk window, away or not.
RT.backHours = 4
RT.seenAt = RT.seenAt or {}   -- baseId .. "|" .. player key -> world hours this machine last built a line for them there
function RT.away(record, player, now)
    local resident = RT.residentOf(record)
    local key = J.playerKey(player)
    if resident == nil or key == nil then return false end
    local slot = tostring(resident.baseId) .. "|" .. tostring(key)
    local last = RT.seenAt[slot]
    now = now or hours()
    RT.seenAt[slot] = now
    return last ~= nil and now >= last and now - last >= RT.backHours
end

function RT.greet(record, player)
    local back = RT.away(record, player)
    return RT.pooled(back and "GreetBack" or "Greet", record, player)
end

-- Every answer by name: a data answer, else a simple pool of that name. Any line built for a player at a base counts as
-- seeing them there (RT.away).
RT.builders = { Holding = RT.holding, Doing = RT.doing, News = RT.news, Since = RT.since, Opinion = RT.opinion, Greet = RT.greet,
    Job = RT.job }
function RT.build(pool, record, player)
    local fn = RT.builders[pool]
    if pool ~= "Greet" then pcall(RT.away, record, player) end
    if fn ~= nil then return fn(record, player) end
    return RT.pooled(pool, record, player)
end

-- Say a line: through A-Life's Speech (a bubble, typed chat), facing player. Returns the marker (what the talk window
-- shows) and whether Speech said it (not when they can't speak, or nobody is in earshot).
function RT.speak(shell, player, line)
    if line == nil then return nil, false end
    local text = RT.marker(line)
    local speech = ProjectALife and ProjectALife.Speech
    if type(speech) ~= "table" or type(speech.say) ~= "function" then return text, false end
    local ok, said = pcall(speech.say, shell, text, { face = player })
    if ok and said == true then RT.metrics.said = RT.metrics.said + 1 end
    return text, ok and said == true
end

return RT
