-- Resident orders (shared): A-Life 1.4's Orders tab for your own people (residents of a base you belong to, members of your
-- own faction). A-Life's rows there are hold-ups, robbery and its own follow, none of which one's own people should get
-- (TalkHooks' RT.hidden), so the tab was empty. Ours instead, each only while it applies (RO.show):
--   Follow me.                     a follow order (memory.jimmyOrder, Friendlies turns it into A-Life's order where they run)
--   Wait here.                     a hold order where they stand; on an escort they leave it (Missions.leave) to wait, the
--                                  others keep escorting
--   That's all, head back.         on an escort with you (Missions' "Escort me"): ends it as My people's Call back does
--   Back to work. / Head home.     under a follow or wait order of yours: the order ends and they go back to their post
--                                  (a resident away from their base heads home)
--   Go home.                       A-Life 1.5: one of your residents with you as A-Life's companion (CompanionAway.lua):
--                                  A-Life lets them go and they head home to their post
-- and Gear up for this. (EquipKit's Orders choice). On A-Life 1.5 our Follow me gives way to A-Life's own companions for a
-- resident who may go with you as one ("Come with me", CompanionAway's CA.mayGo); A-Life gives a companion's orders, so
-- none of ours but Go home shows for one. Answered on the server (J.talkAnswer); the tab goes when none applies
-- (TalkHooks' groups wrap). Feature resident_talk; follow and wait need Friendlies (it walks them), and are refused as
-- Friendlies' F.order refuses them while A-Life 1.4's own order holds them (one owner per NPC) or they're a visiting trader.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/Talk"
require "ProjectALifeJimmy/Features/Residents/CompanionAway"
local J = ProjectALifeJimmy
local R = J.Residents
local RT = J.ResidentTalk

local RO = J.ResidentOrders or {}
J.ResidentOrders = RO
RO.GROUP = "Orders"                    -- A-Life 1.4's tab (TalkOrderRows)
RO.KEY = "IGUI_ALJ_ResOrders_"
RO.followHours = 3                     -- as Friendlies' follow me
RO.waitHours = 6                       -- as Friendlies' wait here
RO.maxFollowers = 4                    -- as Friendlies: followers per player, escorts included
RO.metrics = RO.metrics or { ordered = 0, refused = 0 }
-- (words: what A-Life's classifier would match in typed chat; ours are menu only, so they're unlikely phrases)
RO.choices = {
    { id = "JIMMY_ORD_FOLLOW", key = "Follow", words = "jimmy order follow", act = "follow" },
    { id = "JIMMY_ORD_WAIT", key = "Wait", words = "jimmy order wait", act = "wait" },
    { id = "JIMMY_ORD_ESCORT_END", key = "EscortEnd", words = "jimmy order escort end", act = "escortEnd" },
    { id = "JIMMY_ORD_WORK", key = "Work", words = "jimmy order work", act = "work" },
    { id = "JIMMY_ORD_HOME", key = "Home", words = "jimmy order home", act = "home" },
    { id = "JIMMY_ORD_COMPANION_HOME", key = "CompanionHome", words = "jimmy order companion home", act = "companionHome" },
}
RO.ids = {}
for _, c in ipairs(RO.choices) do RO.ids[c.id] = c end

function RO.on() return J.enabled("resident_talk") end

local function memoryOf(record) return type(record) == "table" and type(record.memory) == "table" and record.memory or nil end

-- One of this player's own people: a resident of a base they belong to, or of their own faction.
function RO.own(record, player)
    if type(record) ~= "table" or player == nil or record.lifecycle == "dead" then return false end
    return RT.home(record, player) ~= nil or J.isOwnPerson(record, player)
end

-- On an escort mission with this player (Missions: jimmyMission escort, its follow order): the mission, else nil.
function RO.escortOf(record, key)
    local memory = memoryOf(record)
    local mission = J.jimmyField(memory, "jimmyMission")
    local order = J.jimmyField(memory, "jimmyOrder")
    if type(mission) ~= "table" or mission.kind ~= "escort" or type(order) ~= "table" or order.source ~= "mission" then return nil end
    return J.sameSide(order.player, key) and mission or nil
end

-- A follow or wait order of this player's side running now (not an escort's, not a captive's): the order, else nil.
function RO.orderOf(record, key, hours)
    local order = J.jimmyField(memoryOf(record), "jimmyOrder")
    if type(order) ~= "table" or (order.kind ~= "follow" and order.kind ~= "hold") then return nil end
    if order.source == "mission" or order.source == "surrender" then return nil end
    if (hours or J.worldHours()) >= (tonumber(order.untilHours) or 0) or not J.sameSide(order.player, key) then return nil end
    return order
end

-- Inside their own base right now (a resident), as this machine knows where they are.
function RO.atBase(record)
    local resident = RT.residentOf(record)
    local B = J.BaseAreas
    if resident == nil or B == nil or type(B.baseAt) ~= "function" then return false end
    local x, y = J.xy(record.worldPosition)
    if x == nil then return false end
    local ok, base = pcall(B.baseAt, x, y, 0)
    return ok and type(base) == "table" and base.id == resident.baseId
end

-- Which of our Orders apply to them for player now: { follow, wait, escortEnd, work, home, companionHome } (true where it
-- applies).
function RO.applies(record, player)
    local out = {}
    if not RO.on() or not RO.own(record, player) then return out end
    local CA = J.ResidentCompanions
    if J.alifeCompanion(memoryOf(record)) then
        out.companionHome = CA ~= nil and RT.home(record, player) ~= nil and CA.ownedBy(record.memory, player)
        return out
    end
    local key = J.playerKey(player)
    local escort, order = RO.escortOf(record, key), RO.orderOf(record, key)
    local walks = J.enabled("friendlies")
    out.follow = walks and escort == nil and not (order ~= nil and order.kind == "follow")
        and not (CA ~= nil and CA.offered(record, player))
    out.wait = walks and not (order ~= nil and order.kind == "hold")
    out.escortEnd = escort ~= nil
    if order ~= nil then
        local away = RT.home(record, player) ~= nil and not RO.atBase(record)
        out.home, out.work = away, not away
    end
    return out
end

local function viewPlayer(view)
    local player = type(view) == "table" and view.player or nil
    if player == nil and type(getSpecificPlayer) == "function" then player = getSpecificPlayer(0) end
    return player
end

-- A-Life 1.4's choice.show for one of ours.
function RO.show(act)
    return function(view)
        if type(view) ~= "table" or type(view.record) ~= "table" then return false end
        return RO.applies(view.record, viewPlayer(view))[act] == true
    end
end

function RO.installChoices()
    if RO.choicesAdded then return true end
    local intents = ProjectALife and ProjectALife.TalkIntents
    if type(intents) ~= "table" or type(intents.choices) ~= "table" then return false end
    for _, c in ipairs(RO.choices) do
        J.addTalkChoice("resident_talk", { id = c.id, text = J.t(RO.KEY .. c.key), words = c.words, topic = RO.GROUP, group = RO.GROUP,
            tip = J.t(RO.KEY .. c.key .. "Tip"), show = RO.show(c.act) })
    end
    RO.choicesAdded = true
    return true
end

-- ---------------------------------------------------------------- the server's answers
local function registry() return ProjectALife and ProjectALife.ActorRegistry end

local function followersOf(key, hours)
    local reg, n = registry(), 0
    if reg == nil or type(reg.each) ~= "function" then return 0 end
    pcall(reg.each, function(r)
        local o = memoryOf(r) and r.memory.jimmyOrder or nil
        if type(o) == "table" and o.kind == "follow" and o.player == key and hours < (tonumber(o.untilHours) or 0) and r.lifecycle ~= "dead" then
            n = n + 1
        end
    end)
    return n
end

-- Their order set to order (nil clears it), on a fresh read of their record. true when written.
function RO.write(uid, order)
    local reg = registry()
    local record = reg and type(reg.read) == "function" and reg.read(uid) or nil
    if record == nil then return false end
    return reg.update(uid, record.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        r.memory.jimmyOrder = order
    end) ~= nil
end

local function position(ctx)
    local shell = type(ctx.listener) == "table" and ctx.listener.shell or nil
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    if tonumber(x) ~= nil then return { x = tonumber(x), y = tonumber(y), z = math.floor(tonumber(z) or 0) } end
    local p = type(ctx.record.worldPosition) == "table" and ctx.record.worldPosition or {}
    return { x = p.x, y = p.y, z = p.z or 0 }
end

local function say(ctx, name)
    local shell = type(ctx.listener) == "table" and ctx.listener.shell or nil
    local text = RT.speak(shell, ctx.player, RT.line(RO.KEY .. "Answer" .. name))
    return text, "jimmy_order"
end

-- End their escort with this player (Missions.recall, as My people's Call back). true when it ended.
function RO.endEscort(player, record)
    local mission = RO.escortOf(record, J.playerKey(player))
    local M = R.missions
    if mission == nil or M == nil or type(M.recall) ~= "function" then return false end
    local ok, done = pcall(M.recall, player, mission.id)
    return ok and done == true
end

-- Take them off their escort with this player alone (Missions.leave): the rest of it goes on. true when they left it.
function RO.leaveEscort(player, record)
    local mission = RO.escortOf(record, J.playerKey(player))
    local M = R.missions
    if mission == nil or M == nil or type(M.leave) ~= "function" then return false end
    local ok, done = pcall(M.leave, player, mission.id, record.uid)
    return ok and done == true
end

-- Someone else holds them, as Friendlies' F.order refuses: A-Life 1.4's own order (one owner per NPC), or a visiting trader.
function RO.heldElsewhere(record)
    local memory = memoryOf(record) or {}
    local relay = J.relayCopy(memory) or {}
    local visit = memory.jimmyTrader or relay.jimmyTrader
    return (visit ~= nil and J.TraderGoods.isTrader(visit.kind)) or J.alifeOrderOf(memory) ~= nil
end

-- What one of our Orders does (J.talkAnswer): text and reason, or nil for anything else.
function RO.answer(ctx)
    local c = ctx.choiceIntent ~= nil and RO.ids[ctx.choiceIntent] or nil
    if c == nil or not RO.on() or not J.isAuthority() or ctx.record == nil then return nil end
    local record, player = ctx.record, ctx.player
    if not RO.own(record, player) then RO.metrics.refused = RO.metrics.refused + 1 return say(ctx, "No") end
    local talk = ProjectALife and ProjectALife.Talk
    if talk and type(talk.inCombat) == "function" and talk.inCombat(record) then return say(ctx, "Busy") end
    local key, hours, act = J.playerKey(player), J.worldHours(), c.act
    if not RO.applies(record, player)[act] then return say(ctx, "Already") end
    if (act == "follow" or act == "wait") and RO.heldElsewhere(record) then RO.metrics.refused = RO.metrics.refused + 1 return say(ctx, "Held") end
    local resident = RT.residentOf(record)
    if act == "escortEnd" then
        if not RO.endEscort(player, record) then return say(ctx, "No") end
    elseif act == "companionHome" then
        local CA = J.ResidentCompanions
        -- (A-Life lets them go, then home the way Head home sends them: CA.sendHome)
        if CA == nil or CA.sendHome(player, record.uid) ~= true then return say(ctx, "No") end
    elseif act == "follow" then
        if followersOf(key, hours) >= RO.maxFollowers then return say(ctx, "TooMany") end
        RO.write(record.uid, { kind = "follow", player = key, untilHours = hours + RO.followHours, source = "talk" })
    elseif act == "wait" then
        local anchor = position(ctx)
        if RO.escortOf(record, key) ~= nil and not RO.leaveEscort(player, record) then return say(ctx, "No") end
        RO.write(record.uid, { kind = "hold", player = key, untilHours = hours + RO.waitHours, anchor = anchor, source = "talk" })
    else
        RO.write(record.uid, nil)
        if resident ~= nil and type(R.reassign) == "function" then pcall(R.reassign, resident.baseId) end
    end
    RO.metrics.ordered = RO.metrics.ordered + 1
    local kind = (act == "follow" and "follow") or (act == "wait" and "hold") or "clear"
    J.emit("npcOrdered", { uids = { record.uid }, kind = kind, player = key })   -- (a guard due a relief gets one: Shifts)
    J.log(string.format("resident orders: %s told %s to %s", tostring(key), tostring(record.uid), act))
    return say(ctx, c.key)
end

-- (TalkHooks' RT.install)
function RO.install()
    RO.installChoices()
    J.talkAnswer("resident_orders", 16, RO.answer)
end

return RO
