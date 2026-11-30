-- Hold-ups on A-Life 1.4: its own (TalkOrders, server/ProjectALife/Talk/ALifeTalkOrders.lua) with ours on top. Runs where
-- its talk orders run (the server, or single player).
--
-- 1. Its hold-ups end in Mercy too. TalkOrders.release(uid, reason) ends one of its surrenders; letting them go there
--    is reported as our "captiveReleased" (Mercy's aftermath, AlifeDeeds' kept word), the way our own let-go does:
--      at_ease  "Lower your hands"            let go
--      expired  its surrender ran out         let go (you stood there and let it end)
--      lost     you walked off (8 s away)     let go (also how "Get out of here" to a captive ends)
--      flee     searched, they run off (its fleeNow, 6 s after any frisk or a rob: state.robbed)   let go
--    Not combat, zombie, player_gone, nor a flight that wasn't after a search: nobody let them go. How they were treated
--    comes from its own steps: disarmed (its disarm, or a weapons frisk), robbed (an items frisk or a rob),
--    hurt (health 10 points under what it was when they gave up). One report per crew (its at_ease releases each member).
--    Killing one of its captives (or one it just let go in a fight) is reported as "captiveKilled" for Mercy.
-- 2. Q as a shortcut into its orders (Intimidation_Mode14 "alife", the 1.4 default; Client.lua sends "holdup14"): said to
--    the NPC you aim at the way a typed order is (Talk.respond with that listener and its own choice id), so its odds,
--    refusals, hostility, busy and talk rules all apply:
--      not held      "Hands up!"              ORDER_HANDS_UP   (its hands_up: crew may give up with them)
--      held by you   "Drop your weapon!"      FRISK_WEAPONS    (weapons into your inventory, within 3.5 tiles)
--                    "Empty your pockets!"    FRISK_ITEMS      (then they run off, as its rob does)
--      talk window   "Hands up!"              ORDER_HANDS_UP   (its "hands stay up": Q again while it's open)
--    The held reply says whether they just gave in (fresh): the player's game then opens its talk window on the Orders
--    tab (Client.lua C.openTalk). Letting them go is its "Lower your hands" there, or just walking away.
-- 3. Our extras on its hold-ups (talk window or Q), while Hold people up (Intimidation_Enabled) is on:
--      disarm that lasts   whoever its disarm or a weapons frisk took a weapon from drops the rest at their feet and
--                          stays unarmed after every respawn (memory.jimmyDisarmed: I.plan, I.keepDisarmed)
--      standing            holding up someone not hostile costs S.holdUpCost with their faction; letting them go gives
--                          their crew S.mercy (not when they ran off after a search)
--      grudge              a refused hands up / drop / surrender / rob leaves that crew with a grudge against you
--      odds                our own parts of the odds (S.ownOdds: hurt, stress, pain, crew-mates you killed) shift its
--                          chance for those four orders, at most H.oddsCap either way (Intimidation_Odds14)
-- Writes to records wait a tick (H.later): its calls may still hold a revision to write with.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Intimidation/Server"
local J = ProjectALifeJimmy
local I = J.Intimidation
local S = I.server

local H = {
    letGo = { at_ease = true, expired = true, lost = true },
    hard = { hands_up = true, drop = true, surrender = true, rob = true },
    choices = { demand = "ORDER_HANDS_UP", disarm = "FRISK_WEAPONS", pockets = "FRISK_ITEMS" },
    steps = { ORDER_HANDS_UP = "demand", FRISK_WEAPONS = "disarm", FRISK_ITEMS = "pockets" },
    words = { ORDER_HANDS_UP = "hands up", FRISK_WEAPONS = "give me your weapons", FRISK_ITEMS = "empty your pockets" },
    reach = 12, hurtBy = 10, oddsCap = 30, crewMs = 3000, recentMs = 15000, keepMs = 900000, cooldownMs = 2000,
    treated = {}, recent = {}, reported = {}, frisked = {}, lastTry = {}, queue = {},
    messages = { off = "IGUI_ALJ_Holdup_Off", too_far = "IGUI_ALJ_Holdup_TooFar", gone = "IGUI_ALJ_Holdup_Gone",
        yours = "IGUI_ALJ_Holdup_Yours", hostile = "IGUI_ALJ_Holdup_Hostile14", busy = "IGUI_ALJ_Holdup_Busy14",
        alife_off = "IGUI_ALJ_Holdup_AlifeOff14" },
    metrics = { orders = 0, held = 0, released = 0, ignored = 0, disarmed = 0, grudges = 0, shifted = 0, killed = 0 },
}
I.holdups14 = H

local function actors() return ProjectALife and ProjectALife.ActorRegistry end
local function orders() return ProjectALife and ProjectALife.TalkOrders end
local function extras() return J.enabled("intimidation") end

local function groupOf(memory)
    memory = type(memory) == "table" and memory or {}
    return memory.groupId or (memory.outpostId and ("outpost:" .. tostring(memory.outpostId))) or nil
end

local function shellFor(uid)
    local talk = ProjectALife and ProjectALife.Talk
    if talk and type(talk.shellFor) == "function" then
        local ok, shell = pcall(talk.shellFor, uid)
        if ok and shell ~= nil then return shell end
    end
    return nil
end

local function whereIs(record)
    local shell = shellFor(record.uid)
    local okX, x = J.call(shell, "getX")
    local okY, y = J.call(shell, "getY")
    if okX and okY and tonumber(x) then return x, y end
    return J.xy(record.worldPosition)
end

local function uidOf(shell)
    local _, data = J.call(shell, "getModData")
    local uid = type(data) == "table" and data.ProjectALifeUID or nil
    return type(uid) == "string" and uid or nil
end

-- Its surrender on uid, held by this player key?
function H.heldBy(uid, key)
    local o = orders()
    local state = o and type(o.states) == "table" and o.states[uid] or nil
    return type(state) == "table" and key ~= nil and state.playerKey == key, state
end

-- Tell the player's game about a hold-up it started (I.note14): in single player it's this same Lua.
function H.tell(player, uid, info)
    if player == nil or uid == nil then return end
    if J.isMultiplayer() then
        local args = { uid = uid }
        for k, v in pairs(info) do args[k] = v end
        J.reply(player, "holdup14", args)
    else
        I.note14(uid, info)
    end
end

-- A record write for after this tick.
function H.later(fn)
    H.queue[#H.queue + 1] = fn
end

function H.flush()
    if #H.queue == 0 then return 0 end
    local list = H.queue
    H.queue = {}
    for _, fn in ipairs(list) do
        local ok, err = pcall(fn)
        if not ok then J.log("hold-ups (1.4): " .. tostring(err)) end
    end
    return #list
end

-- ---------------------------------------------------------------- what happened to them
function H.onBegin(record, player)
    local key = J.playerKey(player)
    if type(record) ~= "table" or record.uid == nil or key == nil then return end
    local t = H.treated[record.uid]
    if t ~= nil and t.key == key then return end
    H.treated[record.uid] = { key = key, health = S.healthPercent(record), atMs = J.nowMs() }
end

local function treat(uid, field)
    local t = H.treated[uid]
    if t ~= nil then t[field] = true end
end

-- A weapon came off them (its disarm or a weapons frisk): the rest of what they carry drops at their feet and they stay
-- unarmed (a tick later: a rob takes what's left into your inventory first).
function H.onDisarmed(uid, shell)
    if uid == nil then return end
    treat(uid, "disarmed")
    if not extras() then return end
    H.later(function()
        local reg = actors()
        local record = reg and reg.read(uid)
        if record == nil then return end
        local carried = shell ~= nil and S.dropCarried(record, shell) or {}
        record = reg.read(uid)
        if record ~= nil and S.markDisarmed(record, carried) ~= false then H.metrics.disarmed = H.metrics.disarmed + 1 end
    end)
end

function H.onFrisk(record, shell, mode, taken)
    local uid = type(record) == "table" and record.uid or nil
    if uid == nil then return end
    H.frisked[uid] = mode
    if type(taken) ~= "table" or #taken == 0 then return end
    if mode == "weapons" then H.onDisarmed(uid, shell) else treat(uid, "robbed") end
end

-- One of its surrenders ended (snap: its state just before). The player's game forgets it; a let-go goes to Mercy.
function H.onRelease(uid, reason, snap)
    H.tell(snap.player, uid, { free = true })
    local robbedFlee = reason == "flee" and snap.robbed == true
    local t = H.treated[uid] or {}
    H.treated[uid] = nil
    if not (H.letGo[reason] or robbedFlee) then
        H.metrics.ignored = H.metrics.ignored + 1
        if reason == "combat" or reason == "zombie" then H.recent[uid] = { key = snap.key, untilMs = J.nowMs() + H.recentMs } end
        return nil
    end
    local reg = actors()
    local record = reg and reg.read(uid)
    if record == nil or record.lifecycle == "dead" then return nil end
    local m = type(record.memory) == "table" and record.memory or {}
    local group = groupOf(m)
    local now = J.nowMs()
    local slot = tostring(snap.key) .. "|" .. tostring(group or uid)
    if now - (H.reported[slot] or -1e12) < H.crewMs then return nil end   -- (the rest of the crew, let go with them)
    H.reported[slot] = now
    local hurt = tonumber(t.health) ~= nil and S.healthPercent(record) < tonumber(t.health) - H.hurtBy
    local x, y = whereIs(record)
    local event = { key = snap.key, uid = uid, factionId = record.factionId, groupId = group, squadId = m.squadId,
        name = J.nameOf(record, J.t("IGUI_ALJ_Holdup_They")), disarmed = t.disarmed == true or m.jimmyDisarmed == true,
        robbed = t.robbed == true, hurt = hurt == true, x = x, y = y,
        alife = true, reason = reason }
    if group and reason ~= "flee" and extras() then
        J.emit("standingDeed", { key = snap.key, factionId = record.factionId, points = 0, groupId = group, groupPoints = S.mercy,
            kind = "mercy", x = x, y = y })
    end
    H.metrics.released = H.metrics.released + 1
    J.emit("captiveReleased", event)
    J.log(string.format("hold-ups (1.4): %s let %s go (%s)", tostring(snap.key), tostring(uid), tostring(reason)))
    return event
end

-- Its captive (or one it let go in a fight just now) killed by their captor: Mercy's execution.
function H.onDied(actor, kind, key)
    if kind ~= "player" or key == nil or type(actor) ~= "table" or actor.uid == nil then return false end
    local t = H.treated[actor.uid] or H.recent[actor.uid]
    H.treated[actor.uid], H.recent[actor.uid] = nil, nil
    if t == nil or (t.untilMs ~= nil and J.nowMs() > t.untilMs) or not J.sameSide(t.key, key) then return false end
    local memory = type(actor.memory) == "table" and actor.memory or {}
    if type(memory.jimmySurrender) == "table" then return false end   -- (ours: Mercy sees that one itself)
    H.metrics.killed = H.metrics.killed + 1
    J.emit("captiveKilled", { actor = actor, key = key, alife = true })
    return true
end

-- Old entries go (a surrender lasts 10 to 600 s in its settings).
function H.prune(now)
    now = now or J.nowMs()
    for uid, t in pairs(H.treated) do if now - (tonumber(t.atMs) or 0) > H.keepMs then H.treated[uid] = nil end end
    for uid, t in pairs(H.recent) do if now > (tonumber(t.untilMs) or 0) then H.recent[uid] = nil end end
    for slot, at in pairs(H.reported) do if now - at > H.crewMs then H.reported[slot] = nil end end
end

-- ---------------------------------------------------------------- our extras
-- Its order went through on someone not hostile: the standing cost of a hold-up (once, for the one addressed).
function H.onComply(kind, record, player, context)
    if not H.hard[kind] or not extras() or type(record) ~= "table" then return end
    if type(context) == "table" and context.stance == "hostile" then return end
    if not H.heldBy(record.uid, J.playerKey(player)) then return end
    local x, y = whereIs(record)
    J.emit("standingDeed", { key = J.playerKey(player), factionId = record.factionId, points = S.holdUpCost, kind = "intimidate", x = x, y = y })
end

-- Refused (not a fight it starts itself): the crew holds a grudge.
function H.onRefuse(kind, record, shell, player, context, reason)
    if reason ~= "refused" or not H.hard[kind] or not extras() or type(record) ~= "table" then return end
    if type(context) == "table" and context.stance == "hostile" then return end
    local key = J.playerKey(player)
    local o = orders()
    local uids = { record.uid }
    if o and type(o.crew) == "function" then
        local ok, crew = pcall(o.crew, record, shell)
        if ok and type(crew) == "table" then
            uids = {}
            for _, member in ipairs(crew) do
                if type(member) == "table" and type(member.record) == "table" then uids[#uids + 1] = member.record.uid end
            end
        end
    end
    H.later(function()
        local reg = actors()
        for _, uid in ipairs(uids) do
            local r = reg and reg.read(uid)
            if r ~= nil then reg.update(uid, r.revision, function(x) J.grudge(x.memory, key) end) end
        end
        H.metrics.grudges = H.metrics.grudges + 1
    end)
end

-- Our parts of the odds on its chance (its own clamp, 2 to 96).
function H.shift(kind, record, player, chance)
    if not H.hard[kind] or not extras() or J.opt("Intimidation_Odds14", true) ~= true or tonumber(chance) == nil then return chance end
    local ok, own = pcall(S.ownOdds, record, J.playerKey(player))
    if not ok or tonumber(own) == nil or own == 0 then return chance end
    own = math.max(-H.oddsCap, math.min(H.oddsCap, own))
    H.metrics.shifted = H.metrics.shifted + 1
    return math.max(2, math.min(96, chance + own))
end

-- ---------------------------------------------------------------- Q
-- The order Q gives (step from Client.lua: what the player shouted). Returns its reason ("ordered", "refused", ...) or
-- nil and why not.
function H.order(player, uid, step)
    if not extras() or I.mode() ~= "alife" then return nil, "off" end
    local key = J.playerKey(player)
    if key == nil or type(uid) ~= "string" then return nil, "gone" end
    local now = J.nowMs()
    if now - (H.lastTry[key] or -1e12) < H.cooldownMs then return nil, "too_soon" end
    H.lastTry[key] = now
    local talk, o = ProjectALife and ProjectALife.Talk, orders()
    if talk == nil or type(talk.respond) ~= "function" or type(talk.listeners) ~= "function" or o == nil
            or type(o.settings) == "table" and o.settings.enabled == false then
        return nil, "alife_off"
    end
    local reg = actors()
    local record = reg and reg.read(uid)
    if record == nil or record.lifecycle ~= "active" then return nil, "gone" end
    if type(record.memory) == "table" and type(record.memory.jimmyResident) == "table" then return nil, "yours" end
    local held = H.heldBy(uid, key)
    local choice = H.choices.demand
    if held then
        if step == "pockets" then choice = H.choices.pockets
        elseif step == "stay" then return "stay"
        elseif step ~= "demand" then choice = H.choices.disarm end   -- (demand: Q again with its talk window open, hands up again)
    end
    local reach = type(talk.settings) == "table" and tonumber(talk.settings.listenRadius) or H.reach
    local listener
    for _, row in ipairs(talk.listeners(player, reach)) do
        if type(row) == "table" and type(row.record) == "table" and tostring(row.record.uid) == uid then listener = row break end
    end
    if listener == nil then return nil, "too_far" end
    H.metrics.orders = H.metrics.orders + 1
    H.frisked[uid] = nil
    local said, reason = talk.respond(player, listener, H.words[choice], now, choice)
    if reason == "hostile" or reason == "busy" then return nil, reason end
    if choice == H.choices.demand then
        local nowHeld = H.heldBy(uid, key)
        if nowHeld then
            H.metrics.held = H.metrics.held + 1
            local ms = type(o.settings) == "table" and tonumber(o.settings.surrenderMs) or 90000
            H.tell(player, uid, { held = true, seconds = ms / 1000, fresh = not held })
        end
    elseif H.frisked[uid] ~= nil then   -- (it searched them, found something or not; too far off, it asks you closer)
        H.tell(player, uid, { done = H.steps[choice] })
    end
    J.log(string.format("hold-ups (1.4): %s Q at %s: %s -> %s", key, uid, choice, tostring(reason)))
    return reason or (said and "answered") or "no_reply"
end

J.command("holdup14", function(player, args)
    if type(args) ~= "table" or type(args.uid) ~= "string" then return end
    local result, why = H.order(player, args.uid, args.step)
    if result == nil and H.messages[why] then J.notice(player, H.messages[why]) end
end)

-- ---------------------------------------------------------------- hooks
local function wrapAll()
    local f = "alife_holdups"
    J.wrap(f, "ProjectALife.TalkOrders", "release", function(original)
        return function(uid, reason, quiet, ...)
            local o = orders()
            local state = o and type(o.states) == "table" and o.states[uid] or nil
            local snap = type(state) == "table" and { key = state.playerKey, player = state.player, robbed = state.robbed } or nil
            local released = original(uid, reason, quiet, ...)
            if released == true and snap ~= nil then
                local ok, err = pcall(H.onRelease, uid, reason, snap)
                if not ok then J.log("hold-ups (1.4) release: " .. tostring(err)) end
            end
            return released
        end
    end)
    J.wrap(f, "ProjectALife.TalkOrders", "beginSurrender", function(original)
        return function(record, shell, player, now, kind, ...)
            local began = original(record, shell, player, now, kind, ...)
            if began == true then pcall(H.onBegin, record, player) end
            return began
        end
    end)
    J.wrap(f, "ProjectALife.TalkOrders", "disarm", function(original)
        return function(shell, ...)
            local dropped = original(shell, ...)
            if (tonumber(dropped) or 0) > 0 then pcall(H.onDisarmed, uidOf(shell), shell) end
            return dropped
        end
    end)
    J.wrap(f, "ProjectALife.TalkOrders", "frisk", function(original)
        return function(record, shell, player, mode, limit, ...)
            local taken = original(record, shell, player, mode, limit, ...)
            pcall(H.onFrisk, record, shell, mode, taken)
            return taken
        end
    end)
    J.wrap(f, "ProjectALife.TalkOrders", "comply", function(original)
        return function(kind, record, shell, player, context, now, ...)
            local text, reason = original(kind, record, shell, player, context, now, ...)
            pcall(H.onComply, kind, record, player, context)
            return text, reason
        end
    end)
    J.wrap(f, "ProjectALife.TalkOrders", "refuse", function(original)
        return function(kind, record, shell, player, context, now, ...)
            local text, reason = original(kind, record, shell, player, context, now, ...)
            pcall(H.onRefuse, kind, record, shell, player, context, reason)
            return text, reason
        end
    end)
    J.wrap(f, "ProjectALife.TalkOrders", "chanceFor", function(original)
        return function(kind, record, shell, player, context, crew, ...)
            local chance, class = original(kind, record, shell, player, context, crew, ...)
            local ok, shifted = pcall(H.shift, kind, record, player, chance)
            return ok and shifted or chance, class
        end
    end)
end

J.feature{
    id = "alife_holdups",
    diag = function(delta, side)
        if side ~= "world" then return nil end
        local m = H.metrics
        return { holdups14_orders = delta("holdups14_orders", m.orders), holdups14_held = delta("holdups14_held", m.held),
            holdups14_released = delta("holdups14_released", m.released), holdups14_disarmed = delta("holdups14_disarmed", m.disarmed),
            holdups14_grudges = delta("holdups14_grudges", m.grudges), holdups14_shifted = delta("holdups14_shifted", m.shifted) }
    end,
}
J.addInstaller("alife_holdups", function()
    if not J.isAuthority() then return J.NOTHING_TO_INSTALL end
    wrapAll()
end)

J.on("actorDied", function(e) if type(e) == "table" then pcall(H.onDied, e.actor, e.kind, e.key) end end)

if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function() if #H.queue > 0 then H.flush() end end)
end
if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function() pcall(H.prune) end)
end

return H
