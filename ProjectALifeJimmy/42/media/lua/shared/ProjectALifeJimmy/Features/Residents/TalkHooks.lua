-- Resident talk (shared): the hooks into A-Life's conversation (lines, choices and answers in Talk.lua). A resident
-- talking to one of their base's people ("home", RT.home):
--   * says our lines where A-Life's are for strangers met on the road: its greetings, passing and first-meeting barks,
--     who-are-you, join / come-with-me, its questions back, "where's home", "what do you think of me" (Talk.bark,
--     Talk.speak, Speech.bark by event or pool; the choose path's own lines: Havens.homeAnswer, PersonalRep.aboutLine and
--     recognize; our answers through J.talkAnswer before A-Life's respond);
--   * counts as someone who knows you: never refuses as a stranger (PersonalRep / NpcOpinion talkRefusal, greetTone),
--     personal talk is familiar (TalkSocial.inParty), has told you their name (Names.knows), asks no questions of a
--     stranger (TalkQuestions.start / follow);
--   * doesn't offer A-Life's recruiting, party, robbery and walk choices (TalkIntents.offered, on the client), and has a
--     Home tab (A-Life 1.4: the TalkMenu.groups wrap) answered from real data;
--   * has our own Orders tab (TalkOrders.lua: follow, wait, end an escort, back to work), and none at all when nothing
--     there applies to them (the TalkMenu.groups wrap, RT.ordersEmpty);
--   * keeps A-Life's background talk (their job before, family, stories, advice, weather, jokes), voiced by the dialogue
--     role their old preset gave them (DialogueRoles.describe; pinned in memory.dialogueRole as they join a faction).
-- Their small talk at the base is about the base (OutpostGossip.siteTopicFor -> "jimmy_home": our scenes and A-Life's
-- general ones, not its road and camp-on-the-move ones; ChatterDirector's topics for a resident group likewise).
-- Our lines go through A-Life's Speech as markers, translated by the AudioPolicy.caption wrap where they're shown.
-- Hooks on A-Life's choose path, choices' show and groups are only made where the function exists (some are client only).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/Talk"
require "ProjectALifeJimmy/Features/Residents/TalkOrders"
local J = ProjectALifeJimmy
local R = J.Residents
local RT = J.ResidentTalk or {}
J.ResidentTalk = RT

-- A-Life's barks (by event) and replies (by pool) a resident says differently to their own people: our pool, or false
-- for nothing at all (questions for a stranger, staring, sizing up).
RT.barkPools = { GREET_PLAYER = "Greet", PASSING_PLAYER = "Passing", HELPED_BY_PLAYER = "Helped", COME_WITH_ME_REFUSE = "Join",
    TALK_GREET_OPEN = "Greet", STARE_PLAYER = false, SPOT_STRANGER = false,
    NPC_ASKS_COPING = false, NPC_ASKS_DESTINATION = false, NPC_ASKS_ROAD = false }
RT.replyPools = { GREETING = "Greet", HOW_ARE_YOU = "Holding", FAREWELL = "Farewell", THANKS = "Thanks",
    ASK_GROUP = "Group", ASK_LEADER = "Group", ASK_BASE = "Home", ASK_OUTPOST = "Home", ASK_PLANS = "Plans",
    ASK_DESTINATION = "Plans", JOIN_REQUEST = "Join", COME_WITH_ME = "Join", WHO_ARE_YOU = "Known", TELL_NAME = "Known",
    I_AM_FRIENDLY = "Known", TALK_GREET_OPEN = "Greet", HOME_TELL = "Home", HOME_NONE = "Home", HOME_REFUSE = "Home",
    TALK_NOT_FAMILIAR = false, TALK_NOT_YET = false, NPC_ASKS_COPING = false, NPC_ASKS_DESTINATION = false, NPC_ASKS_ROAD = false }
-- A-Life 1.5's talk-tree rows about joining a group or running with it (ALifeTalkTreesData.lua "join" tree and TT_FACTION_B).
RT.joinRows = { "TT_JOIN", "TT_JOIN_A", "TT_JOIN_A1", "TT_JOIN_B", "TT_JOIN_B1", "TT_JOIN_C", "TT_FACTION_B", "TT_FACTION_B1" }
-- A-Life 1.5's dialogue trees (its tree engine, offered as prompts that never pass TalkIntents.offered) that ask a group to take
-- you in or whether it is recruiting: for the military, crime, survivor and law blocs. A resident keeps the bloc of the role
-- pinned when they joined, so a former soldier would still be offered "Can I join you?".
RT.joinTrees = { military_d7_join_up = true, military_d14_recruit = true, crime_d7_crew_recruit = true, crime_d60_choir_recruit = true,
    surv_outpost_join = true, law_srt_join_d7 = true }
-- What we answer ourselves (J.talkAnswer, before A-Life's respond), menu choice or typed.
RT.intentPools = { NPC_OPEN = "Greet", GREETING = "Greet", HOW_ARE_YOU = "Holding", ASK_OKAY = "Holding", FAREWELL = "Farewell",
    THANKS = "Thanks", ASK_GROUP = "Group", ASK_LEADER = "Group", ASK_BASE = "Home", ASK_OUTPOST = "Home", ASK_HOME = "Home",
    ASK_PLANS = "Plans", ASK_DESTINATION = "Plans", JOIN_REQUEST = "Join", COME_WITH_ME = "Join", PARTY_JOIN = "Join",
    WHO_ARE_YOU = "Known", TELL_NAME = "Known", I_AM_FRIENDLY = "Known", ASK_NAME = "Known", ASK_ABOUT_ME = "Opinion",
    JIMMY_HOME_HOLDING = "Holding", JIMMY_HOME_DOING = "Doing", JIMMY_HOME_NEWS = "News", JIMMY_HOME_SINCE = "Since",
    JIMMY_HOME_OPINION = "Opinion",
    -- A-Life 1.5's row hooks (ALifeTalk6.lua): what do you do around here, and how did you end up here
    T6_JOB = "Job", T6_FU_JOB_WHY = "Since" }
for _, id in ipairs(RT.joinRows) do RT.intentPools[id] = "Join" end
-- A-Life's choices not offered to one's own people: recruiting and joining their group, its party rows, hold-up and toll
-- orders, profession bluffs, walks, and where they're headed / their group / their name (they live with you).
RT.hidden = { PARTY_JOIN = true, PARTY_LEAVE = true, PARTY_TASK_ASK = true, PARTY_TASK_REMIND = true, PARTY_TASK_DONE = true,
    PARTY_STORY = true, JOIN_REQUEST = true, COME_WITH_ME = true, ASK_TOLL = true, ASK_SHELTER = true, ASK_ORDERS = true,
    ORDER_HANDS_UP = true, ORDER_DROP_WEAPON = true, ORDER_SURRENDER = true, ORDER_ROB = true, ORDER_GET_OUT = true,
    ORDER_LEAVE_AREA = true, FRISK_WEAPONS = true, FRISK_ITEMS = true, PRO_LAW = true, PRO_MEDIC = true, PRO_MILITARY = true,
    PRO_TRADE = true, WALK_WITH_ME = true, WALK_STOP = true, ASK_DESTINATION = true, ASK_GROUP = true, ASK_NAME = true,
    JIMMY_INVITE = true,
    -- no effect for one's own people: how to earn trust, asking leave to pass a checkpoint (each only a line of advice).
    -- Kept: where to find supplies and the raid warning (real information), trade, medic and the rest.
    ASK_RELATIONS = true, ASK_PASSAGE = true }
for _, id in ipairs(RT.joinRows) do RT.hidden[id] = true end
-- The Home tab's choices (A-Life 1.4), answered from real data (Talk.lua RT.builders).
RT.choices = {
    { id = "JIMMY_HOME_HOLDING", key = "ChoiceHolding", words = "how are you holding up" },
    { id = "JIMMY_HOME_DOING", key = "ChoiceDoing", words = "what are you on right now" },
    { id = "JIMMY_HOME_NEWS", key = "ChoiceNews", words = "any news around here" },
    { id = "JIMMY_HOME_SINCE", key = "ChoiceSince", words = "how long have you been here" },
    { id = "JIMMY_HOME_OPINION", key = "ChoiceOpinion", words = "what do you think of me" },
}
-- Small talk at the base: our scenes (IGUI_ALJ_ResTalk_Scene<n>_<turn>), topic "jimmy_home"; A-Life's registered general
-- scenes still play there, except those about the road and moving camp.
RT.TOPIC = "jimmy_home"
RT.scenes = { 3, 3, 3, 3, 3, 3 }   -- turns in each
RT.awayScenes = { road_memory = true, supplies_caption = true, route_caption = true }
RT.ownSceneShare = 50              -- percent of a base's scenes from our own (else A-Life's general corpus)

-- ---------------------------------------------------------------- what the hooks do
local function speech() return ProjectALife and ProjectALife.Speech end
local function registry() return ProjectALife and ProjectALife.ActorRegistry end

-- A bark of theirs to one of their own people: ours instead (or nothing). nil: not ours to change.
function RT.barkFor(record, shell, player, event)
    local pool = RT.barkPools[event]
    if pool == nil or RT.home(record, player) == nil then return nil end
    if pool == false then
        RT.metrics.silenced = RT.metrics.silenced + 1
        return false
    end
    local talk, s = ProjectALife.Talk, speech()
    if (event == "GREET_PLAYER" or event == "PASSING_PLAYER") and type(talk) == "table" and type(talk.calmGreeting) == "function" then
        local ok, calm = pcall(talk.calmGreeting, record, shell, player, J.nowMs())
        if ok and calm ~= true then return false end
    end
    if type(s) == "table" and type(s.allows) == "function" then
        local ok, allowed = pcall(s.allows, shell, record, event, nil, nil)
        if ok and allowed == false then return false end
    end
    local text, said = RT.speak(shell, player, RT.build(pool, record, player))
    if not said then return false end
    RT.metrics.replaced = RT.metrics.replaced + 1
    return text
end

-- Which of A-Life's pools records is (only the ones we change; rawget: never loads one).
function RT.poolOf(records)
    local data = ProjectALife and ProjectALife.DialogueData
    if type(records) ~= "table" or type(data) ~= "table" then return nil end
    for name, pool in pairs(RT.replyPools) do
        if type(data.replies) == "table" and rawget(data.replies, name) == records then return pool end
    end
    for name, pool in pairs(RT.barkPools) do
        if type(data.barks) == "table" and rawget(data.barks, name) == records then return pool end
    end
    return nil
end

-- Our answer to what one of their own people asked (J.talkAnswer): text and reason, or nil for A-Life's. Not while
-- they're busy (A-Life says so), never to someone else.
function RT.talkAnswer(ctx)
    local record, player = ctx.record, ctx.player
    local pool = ctx.intent ~= nil and RT.intentPools[ctx.intent] or nil
    if pool == nil or RT.home(record, player) == nil then return nil end
    local talk = ProjectALife.Talk
    if type(talk) == "table" and type(talk.busy) == "function" then
        local ok, busy = pcall(talk.busy, record, ctx.now or J.nowMs())
        if ok and busy then return nil end
    end
    local shell = type(ctx.listener) == "table" and ctx.listener.shell or nil
    local text = RT.speak(shell, player, RT.build(pool, record, player))
    if text == nil then return nil end
    if ctx.intent == "FAREWELL" and type(talk) == "table" and type(talk.releaseHold) == "function" then
        pcall(talk.releaseHold, record.uid, J.playerKey(player))
    end
    RT.metrics.answered = RT.metrics.answered + 1
    return text, "answered"
end

-- The record a choice is being made on (Talk.choose's args.uid, kept while it runs), for the hooks it calls with only
-- the player (PersonalRep.aboutLine).
function RT.choosingRecord(player)
    local c = RT.choosing
    if c == nil or c.player ~= player then return nil end
    local reg = registry()
    if type(reg) ~= "table" or type(reg.read) ~= "function" then return nil end
    local ok, record = pcall(reg.read, c.uid)
    return ok and type(record) == "table" and record or nil
end

-- Their dialogue role from the preset they came with, while none is pinned: our profile copy and faction would make
-- most of them a plain civilian (DialogueRoles reads the faction and the preset's tags and label).
function RT.originalFor(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory == nil or memory.dialogueRole ~= nil then return nil end
    local resident = RT.residentOf(record)
    if resident == nil or resident.originalProfile == nil or resident.originalProfile == record.profileId then return nil end
    local proxy = {}
    for k, v in pairs(record) do proxy[k] = v end
    proxy.profileId, proxy.factionId = resident.originalProfile, resident.originalFaction or record.factionId
    return proxy
end

-- As they join the base owner's faction (Adopt.lua, before the swap): their dialogue role pinned, and their name told
-- to the base's people (the creator, a player owner, and its people online).
function RT.onAdopting(r, base)
    if not RT.on() or type(r) ~= "table" or type(r.memory) ~= "table" or type(base) ~= "table" then return false end
    local roles = ProjectALife and ProjectALife.DialogueRoles
    if r.memory.dialogueRole == nil and type(roles) == "table" and type(roles.describe) == "function" then
        local ok, who = pcall(roles.describe, r, nil)
        if ok and type(who) == "table" and who.role ~= nil then
            r.memory.dialogueRole = who.role
            RT.metrics.pinned = RT.metrics.pinned + 1
        end
    end
    local names = ProjectALife and ProjectALife.Names
    if type(names) ~= "table" or type(names.markIntroduced) ~= "function" then return true end
    local keys = { base.createdBy }
    if base.ownerKind == "player" then keys[#keys + 1] = base.owner end
    local online = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local _, size = J.call(online, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local _, p = J.call(online, "get", i)
        if p ~= nil and R.isMember(base.id, p) then keys[#keys + 1] = J.playerKey(p) end
    end
    if type(getSpecificPlayer) == "function" and not J.isMultiplayer() then
        local p = getSpecificPlayer(0)
        if p ~= nil then keys[#keys + 1] = J.playerKey(p) end
    end
    for _, key in ipairs(keys) do
        if key ~= nil and key ~= "?" then pcall(names.markIntroduced, r.memory, key) end
    end
    return true
end

-- Is this talk-window view (A-Life 1.4's choice.show / offered view) of one of the viewer's residents?
function RT.viewHome(view)
    if type(view) ~= "table" then return false end
    local player = view.player
    if player == nil and type(getSpecificPlayer) == "function" then player = getSpecificPlayer(0) end
    return RT.homeOf(view.uid, view.record, player) ~= nil
end

function RT.panelHome(panel)
    if type(panel) ~= "table" or panel.visitor ~= nil or panel.doorPeer == true then return false end
    local menu = ProjectALife and ProjectALife.TalkMenu
    if type(menu) ~= "table" or type(menu.recordFor) ~= "function" or panel.uid == nil then return false end
    local ok, record = pcall(menu.recordFor, panel.uid)
    local player = panel.player
    if player == nil and type(getSpecificPlayer) == "function" then player = getSpecificPlayer(tonumber(panel.playerNum) or 0) end
    return RT.homeOf(panel.uid, ok and record or nil, player) ~= nil
end

-- A talk window on one of the viewer's own people (TalkOrders' RO.own) with nothing on A-Life's Orders tab for them: the
-- tab is left out rather than shown empty.
function RT.ordersEmpty(panel)
    if type(panel) ~= "table" or panel.visitor ~= nil or panel.doorPeer == true or panel.uid == nil then return false end
    local menu, intents = ProjectALife and ProjectALife.TalkMenu, ProjectALife and ProjectALife.TalkIntents
    if type(menu) ~= "table" or type(menu.recordFor) ~= "function" or type(intents) ~= "table" or type(intents.offered) ~= "function" then return false end
    local okR, record = pcall(menu.recordFor, panel.uid)
    local player = panel.player
    if player == nil and type(getSpecificPlayer) == "function" then player = getSpecificPlayer(tonumber(panel.playerNum) or 0) end
    if not okR or not J.ResidentOrders.own(record, player) then return false end
    local view = { topic = "Orders", stance = panel.stance, known = panel.known == true, uid = panel.uid, record = record, player = player,
        surrendered = panel.surrendered == true, social = panel.social }
    for _, choice in ipairs(type(intents.choices) == "table" and intents.choices or {}) do
        local hidden = type(intents.followHidden) == "function" and intents.followHidden(choice)
        local okO, offered = pcall(intents.offered, choice, view)
        if not hidden and okO and offered == true then return false end
    end
    return true
end

-- A talk window's tabs: A-Life's groups, the Home tab added for one of the viewer's residents (home), Orders left out when
-- nothing there applies (dropOrders).
function RT.tabsFor(groups, home, dropOrders)
    local out, hasHome = {}, false
    for _, g in ipairs(groups) do
        if type(g) == "table" and g.id == RT.GROUP then hasHome = true end
        if not (dropOrders and type(g) == "table" and g.id == J.ResidentOrders.GROUP) then out[#out + 1] = g end
    end
    if home and not hasHome then out[#out + 1] = { id = RT.GROUP, label = J.t(RT.KEY .. "Tab") } end
    return out
end

-- ---------------------------------------------------------------- the hooks
-- Wrap only where A-Life has the function (the window is client only): a missing
-- one is not a fault of the feature.
local function hook(path, key, make)
    local owner = J.resolve(path)
    if type(owner) ~= "table" or type(owner[key]) ~= "function" then return false end
    return J.wrap("resident_talk", path, key, make)
end

function RT.installChoices()
    if RT.choicesAdded then return true end
    local intents = ProjectALife and ProjectALife.TalkIntents
    if type(intents) ~= "table" or type(intents.choices) ~= "table" then return false end
    for _, c in ipairs(RT.choices) do
        J.addTalkChoice("resident_talk", { id = c.id, text = J.t(RT.KEY .. c.key), words = c.words, topic = RT.GROUP, group = RT.GROUP,
            tip = J.t(RT.KEY .. c.key .. "Tip"), show = RT.viewHome, jimmyQuestion = true })
    end
    RT.choicesAdded = true
    return true
end

-- Is this registered scene left out for topic? Ours (jimmy_home_<n>) anywhere but at a base; A-Life's road scenes there.
function RT.offTopic(scene, topic)
    local ours = type(scene.id) == "string" and string.sub(scene.id, 1, 11) == "jimmy_home_"
    if topic == RT.TOPIC then return not ours and RT.awayScenes[scene.id] == true end
    return ours
end

function RT.installScenes()
    local gossip = ProjectALife and ProjectALife.Gossip
    if RT.scenesAdded or type(gossip) ~= "table" or type(gossip.register) ~= "function" then return false end
    for n, turns in ipairs(RT.scenes) do
        local list = {}
        for t = 1, turns do list[t] = { text = RT.marker(RT.line(RT.KEY .. "Scene" .. n .. "_" .. t)), duration = 3.2, textOnly = true } end
        pcall(gossip.register, "jimmy_home_" .. n, list, { context = "ambient", topic = RT.TOPIC, voiceProfile = "*", minParticipants = 2 })
    end
    RT.scenesAdded = true
    return true
end

function RT.install()
    -- Our lines in this machine's language wherever A-Life shows a line (bubbles, the talk window, the transcript, the
    -- chat log): it captions each one first. A server shows nothing and passes the marker on.
    hook("ProjectALife.AudioPolicy", "caption", function(original)
        return function(text, ...)
            if RT.hasMarker(text) and not (type(isServer) == "function" and isServer()) then
                local ok, shown = pcall(RT.render, text)
                if ok then text = shown end
            end
            return original(text, ...)
        end
    end)
    hook("ProjectALife.Talk", "bark", function(original)
        return function(record, shell, player, event, ...)
            local ok, said = pcall(RT.barkFor, record, shell, player, event)
            if ok and said == false then return nil end
            if ok and said ~= nil then return said end
            return original(record, shell, player, event, ...)
        end
    end)
    hook("ProjectALife.Talk", "speak", function(original)
        return function(record, shell, player, records, ...)
            if RT.home(record, player) ~= nil then
                local okPool, pool = pcall(RT.poolOf, records)
                if okPool and pool == false then
                    RT.metrics.silenced = RT.metrics.silenced + 1
                    return nil, nil
                end
                if okPool and pool ~= nil then
                    local okLine, line = pcall(RT.build, pool, record, player)
                    local text, said = RT.speak(shell, player, okLine and line or nil)
                    if said then
                        RT.metrics.replaced = RT.metrics.replaced + 1
                        return text, { t = text }
                    end
                end
            end
            return original(record, shell, player, records, ...)
        end
    end)
    hook("ProjectALife.Speech", "bark", function(original)
        return function(record, shell, event, options, ...)
            local player = type(options) == "table" and options.player or nil
            if player ~= nil and RT.barkPools[event] ~= nil then
                local ok, said = pcall(RT.barkFor, record, shell, player, event)
                if ok and said == false then return nil end
                if ok and said ~= nil then return said end
            end
            return original(record, shell, event, options, ...)
        end
    end)
    hook("ProjectALife.Talk", "observations", function(original)
        return function(record, shell, player, ...)
            local facts = original(record, shell, player, ...)
            if type(facts) == "table" and RT.on() and RT.residentOf(record) ~= nil then
                facts.jimmy_resident = true
                if RT.home(record, player) ~= nil then facts.jimmy_home = true end
            end
            return facts
        end
    end)
    hook("ProjectALife.DialogueRoles", "describe", function(original)
        return function(record, ...)
            if RT.on() then
                local ok, proxy = pcall(RT.originalFor, record)
                if ok and proxy ~= nil then return original(proxy, ...) end
            end
            return original(record, ...)
        end
    end)
    hook("ProjectALife.Names", "knows", function(original)
        return function(record, playerKey, ...)
            if original(record, playerKey, ...) == true then return true end
            local resident = RT.on() and RT.residentOf(record) or nil
            if resident ~= nil and playerKey ~= nil then
                local ok, member = pcall(RT.memberKey, resident.baseId, playerKey)
                if ok and member then return true end
            end
            return false
        end
    end)
    -- the choose path (A-Life 1.4)
    hook("ProjectALife.Talk", "choose", function(original)
        return function(player, args, ...)
            local previous = RT.choosing
            RT.choosing = { player = player, uid = type(args) == "table" and tostring(args.uid or "") or nil }
            local a, b, c = original(player, args, ...)
            RT.choosing = previous
            return a, b, c
        end
    end)
    hook("ProjectALife.PersonalRep", "aboutLine", function(original)
        return function(player, ...)
            local record = RT.choosingRecord(player)
            if record ~= nil and RT.home(record, player) ~= nil then
                local ok, line = pcall(RT.opinion, record, player)
                if ok and line ~= nil then RT.metrics.replaced = RT.metrics.replaced + 1 return RT.marker(line) end
            end
            return original(player, ...)
        end
    end)
    hook("ProjectALife.PersonalRep", "recognize", function(original)
        return function(player, record, ...)
            if RT.home(record, player) ~= nil then return nil end
            return original(player, record, ...)
        end
    end)
    hook("ProjectALife.PersonalRep", "talkRefusal", function(original)
        return function(player, record, ...)
            if RT.home(record, player) ~= nil then return nil end
            return original(player, record, ...)
        end
    end)
    hook("ProjectALife.NpcOpinion", "talkRefusal", function(original)
        return function(player, record, ...)
            if RT.home(record, player) ~= nil then return nil end
            return original(player, record, ...)
        end
    end)
    hook("ProjectALife.NpcOpinion", "greetTone", function(original)
        return function(record, player, ...)
            local tone = original(record, player, ...)
            if tone == "cold" and RT.home(record, player) ~= nil then return "plain" end
            return tone
        end
    end)
    hook("ProjectALife.Havens", "homeAnswer", function(original)
        return function(player, record, stance, ...)
            if RT.home(record, player) ~= nil then
                local ok, line = pcall(RT.build, "Home", record, player)
                if ok and line ~= nil then
                    RT.metrics.replaced = RT.metrics.replaced + 1
                    return { vars = {}, text = RT.marker(line) }
                end
            end
            return original(player, record, stance, ...)
        end
    end)
    hook("ProjectALife.TalkSocial", "inParty", function(original)
        return function(record, player, ...)
            if RT.home(record, player) ~= nil then return true end
            return original(record, player, ...)
        end
    end)
    hook("ProjectALife.TalkSocial", "gate", function(original)
        return function(player, listener, choice, ...)
            if type(choice) == "table" and type(choice.id) == "string" and string.sub(choice.id, 1, 11) == "JIMMY_HOME_"
                    and type(listener) == "table" and RT.home(listener.record, player) ~= nil then return nil end
            return original(player, listener, choice, ...)
        end
    end)
    hook("ProjectALife.TalkQuestions", "start", function(original)
        return function(record, shell, player, ...)
            if RT.home(record, player) ~= nil then return nil end
            return original(record, shell, player, ...)
        end
    end)
    hook("ProjectALife.TalkQuestions", "follow", function(original)
        return function(player, listener, ...)
            if type(listener) == "table" and RT.home(listener.record, player) ~= nil then return false end
            return original(player, listener, ...)
        end
    end)
    -- the window (A-Life 1.4, client): their choices and the Home tab
    hook("ProjectALife.TalkIntents", "offered", function(original)
        return function(choice, view, ...)
            if type(choice) == "table" and RT.hidden[choice.id] and RT.viewHome(view) then
                RT.metrics.hidden = RT.metrics.hidden + 1
                return false
            end
            return original(choice, view, ...)
        end
    end)
    -- (server: the tree prompts a window is sent, left out for one's own people; the offer is cached, so it is copied)
    hook("ProjectALife.TreeServer", "offerFor", function(original)
        return function(uid, player, ...)
            local offer = original(uid, player, ...)
            if type(offer) ~= "table" or not RT.on() then return offer end
            local reg = registry()
            local okR, record = pcall(type(reg) == "table" and reg.read or function() end, uid)
            if RT.homeOf(uid, okR and record or nil, player) == nil then return offer end
            local out = {}
            for tab, rows in pairs(offer) do
                local kept = {}
                for _, row in ipairs(type(rows) == "table" and rows or {}) do
                    if type(row) == "table" and RT.joinTrees[row.id] then RT.metrics.hidden = RT.metrics.hidden + 1
                    else kept[#kept + 1] = row end
                end
                if #kept > 0 then out[tab] = kept end
            end
            return out
        end
    end)
    hook("ProjectALife.TalkMenu", "groups", function(original)
        return function(panel, ...)
            local groups = original(panel, ...)
            if type(groups) ~= "table" then return groups end
            local okE, empty = pcall(RT.ordersEmpty, panel)
            local home = RT.panelHome(panel)
            if not home and not (okE and empty) then return groups end
            return RT.tabsFor(groups, home, okE and empty)
        end
    end)
    hook("ProjectALife.TalkMenu", "groupLabel", function(original)
        return function(group, ...)
            if type(group) == "table" and group.id == RT.GROUP then return J.t(RT.KEY .. "Tab") end
            return original(group, ...)
        end
    end)
    -- small talk at the base
    hook("ProjectALife.OutpostGossip", "siteTopicFor", function(original)
        return function(site, ...)
            if RT.on() and R.isBaseSite(site) then return RT.TOPIC end
            return original(site, ...)
        end
    end)
    hook("ProjectALife.Gossip", "selectCorpus", function(original)
        return function(context, topic, ...)
            if topic == RT.TOPIC then
                if RT.roll(100) <= RT.ownSceneShare then return nil end
                return original(context, "any", ...)
            end
            return original(context, topic, ...)
        end
    end)
    -- Our scenes only at a base (A-Life takes any registered scene for the topic "any", and falls back to it for "rest",
    -- "scavenge", "after_fight"...: raiders on the road talked about the food store); there, not A-Life's road ones.
    hook("ProjectALife.Gossip", "selectScene", function(original)
        return function(context, topic, ...)
            local gossip = ProjectALife.Gossip
            if type(gossip.registry) ~= "table" then return original(context, topic, ...) end
            local all, kept = gossip.registry, {}
            for _, scene in ipairs(all) do
                if type(scene) == "table" and not RT.offTopic(scene, topic) then kept[#kept + 1] = scene end
            end
            gossip.registry = kept
            local ok, a, b = pcall(original, context, topic, ...)
            gossip.registry = all
            if ok then return a, b end
            return nil, "gossip_scene_unavailable"
        end
    end)
    hook("ProjectALife.ChatterDirector", "situation", function(original)
        return function(group, cluster, ...)
            local situation = original(group, cluster, ...)
            local first = type(cluster) == "table" and type(cluster[1]) == "table" and cluster[1].actor or nil
            if type(situation) == "table" and RT.on() and RT.residentOf(first) ~= nil then situation.jimmyHome = true end
            return situation
        end
    end)
    hook("ProjectALife.ChatterKit", "topicChain", function(original)
        return function(situation, ...)
            if type(situation) == "table" and situation.jimmyHome == true and RT.on() then
                local chain = {}
                if situation.fight then chain[#chain + 1] = "after_fight" end
                chain[#chain + 1] = "any"
                return chain
            end
            return original(situation, ...)
        end
    end)
    RT.installChoices()
    J.ResidentOrders.install()
    RT.installScenes()
    J.talkAnswer("resident_talk", 18, RT.talkAnswer)
end

J.on("residentAdopting", function(r, base) pcall(RT.onAdopting, r, base) end)

J.feature{
    id = "resident_talk", option = "Residents_Talk", default = true,
    gate = function() return J.enabled("residents") end,
    diag = function(delta, side)
        if side ~= "world" then return nil end
        local m = RT.metrics
        return { resident_talk_said = delta("resident_talk_said", m.said), resident_talk_replaced = delta("resident_talk_replaced", m.replaced),
            resident_talk_silenced = delta("resident_talk_silenced", m.silenced), resident_talk_answered = delta("resident_talk_answered", m.answered),
            resident_talk_hidden = delta("resident_talk_hidden", m.hidden), resident_talk_pinned = delta("resident_talk_pinned", m.pinned) }
    end,
    install = function() RT.install() end,
}

return RT
