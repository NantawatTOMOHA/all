-- Refugees join (server, or single player): a refugee party waiting at a base is taken in or turned away. The talk choices
-- and the right-click check are shared (Residents/RefugeeStay.lua). Taken in: the visit's members (not their crew) become
-- residents through R.recruit with opts.refugee, which skips the allied, trader and standing checks and brings no supplies;
-- the supplies are taken after it has worked. Turned away: one line, and the visit leaves by the normal path (it closes
-- "refused"). Either way the visit is answered once: a second answer finds it not waiting.
-- Refusals come in the order a player fixes them, each with one line and nothing changed.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/RefugeeStay"
require "ProjectALifeJimmy/Features/Traders/Visits"
local J = ProjectALifeJimmy
local R, RY = J.Residents, J.RefugeeStay
local V, S = J.Traders.visits, J.TraderStock

local RJ = J.RefugeeJoin or {}
J.RefugeeJoin = RJ

-- The refusals this file words itself (the rest are Residents' recruit reasons, R.explainKey).
RJ.own = { not_waiting = true, not_yours = true, beds_unknown = true, no_beds = true, supplies = true, busy = true, far = true }

local function B() return J.BaseAreas end
local function actors() return ProjectALife and ProjectALife.ActorRegistry end

function RJ.whyKey(why) return "IGUI_ALJ_Refugees_Join_Why_" .. tostring(why) end

-- Say why, once, to the player who answered.
function RJ.refuse(player, why, base)
    local named, arg = R.explainKeyAt(why, base)   -- (the quarters not counted, by name)
    if why == "beds_unknown" and arg ~= nil then return J.notice(player, named, arg) end
    local key = RJ.own[why] and RJ.whyKey(why) or R.explainKey(why) or RJ.whyKey("busy")
    J.notice(player, key)
end

local function no(player, why, base)
    RJ.refuse(player, why, base)
    return false, why
end

-- What the party pays in supplies to take them in (Refugees_Cost, 0 by default).
function RJ.cost() return math.max(0, math.floor(tonumber(J.opt("Refugees_Cost", 0)) or 0)) end

-- Put back the trader memory taken off each member (saved: uid and the info it had).
local function restore(saved)
    local reg = actors()
    for _, e in ipairs(saved) do
        local fresh = reg and reg.read(e.uid)
        if fresh then
            reg.update(fresh.uid, fresh.revision, function(r)
                r.memory = type(r.memory) == "table" and r.memory or {}
                r.memory.jimmyTrader = e.info
            end)
        end
    end
end

-- Take the visiting trader memory off each member, so the traders' module lets go of them before they're recruited.
-- Returns what was taken (for restore), or nil when a record can't be read or changed (nothing is left changed).
local function clearTrader(uids)
    local reg = actors()
    if reg == nil or type(reg.read) ~= "function" or type(reg.update) ~= "function" then return nil end
    local saved = {}
    for _, uid in ipairs(uids) do
        local fresh = reg.read(uid)
        local memory = fresh and type(fresh.memory) == "table" and fresh.memory or nil
        local done = fresh and reg.update(uid, fresh.revision, function(r)
            r.memory = type(r.memory) == "table" and r.memory or {}
            r.memory.jimmyTrader = nil
        end)
        if done == nil then
            restore(saved)
            return nil
        end
        saved[#saved + 1] = { uid = uid, info = memory and memory.jimmyTrader or nil }
    end
    return saved
end

-- The event's listener (Visits.lua) must have settled the visit by now; if it hasn't, say so (the answer is already done).
local function settle(visit, what)
    if visit.phase == "waiting" then J.log("refugees: visit " .. tostring(visit.id) .. " still waiting after it was " .. what) end
end

-- Right-click answers come from within the ask's reach (V.C.hailRadius, the same 12 tiles) of the party: nil, or "far".
-- Their position is the record's; the player's is read from the player. Unknown either way counts as far.
function RJ.near(player, uid)
    local reg = actors()
    local record = reg and type(reg.read) == "function" and reg.read(uid) or nil
    local rx, ry = J.xy(record and record.worldPosition)
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    if rx == nil or type(px) ~= "number" or type(py) ~= "number" then return "far" end
    if (px - rx) ^ 2 + (py - ry) ^ 2 > V.C.hailRadius ^ 2 then return "far" end
    return nil
end

-- Answer for the visit that uid is in: yes takes the whole party in, no turns them away. Returns ok, why, line. A refusal
-- is said to the player (RJ.refuse) with why; line is what the refugee says back (nil for none).
function RJ.answer(player, uid, yes)
    local visit = S.visitOf(uid)
    if visit == nil or visit.kind ~= "refugees" or visit.phase ~= "waiting" then return no(player, "not_waiting") end
    local base = B().base(visit.baseId)
    local who = B().who(player)
    if base == nil or not B().canManage(base, who.key, who.faction, who.admin) then return no(player, "not_yours") end
    local uids = {}
    for _, m in ipairs(visit.members) do
        if not m.dead and not m.gone and not m.stayed then uids[#uids + 1] = m.uid end
    end
    if #uids == 0 then return no(player, "not_waiting") end

    -- (events run at once and in order: Visits.lua settles the visit before this returns, so a second answer finds it leaving or closed)
    if not yes then
        local lines = J.lines("IGUI_ALJ_Refugees_TurnedAway")
        local line = #lines > 0 and lines[math.floor(J.hash01(visit.id .. ":away") * #lines) + 1] or nil
        J.emit("refugeesTurnedAway", { visitId = visit.id, uids = uids, baseId = base.id, by = who.key })
        settle(visit, "turned away")
        J.log(string.format("refugees: %s turned away at %s (visit %s)", tostring(who.key), tostring(base.id), tostring(visit.id)))
        return true, nil, line
    end

    local capacity = R.capacity(base)
    if capacity == nil then return no(player, R.unknownBedsWhy(base), base) end
    if capacity - R.headcount(base.id) < #uids then return no(player, R.shortWhy(base, "no_beds"), base) end
    local cost = RJ.cost()
    local stores = R.stores
    local supplies = stores and tonumber(stores.data().supplies[base.id]) or 0
    if supplies < cost then return no(player, "supplies") end

    local saved = clearTrader(uids)
    if saved == nil then return no(player, "busy") end
    local n, why = R.recruit(player, uid, base.id, false, { refugee = { visitId = visit.id, uids = uids, factionId = visit.factionId } })
    if n == nil then
        restore(saved)
        return no(player, why or "busy")
    end
    if cost > 0 and stores then stores.addSupplies(base.id, -cost) end
    J.emit("refugeesJoined", { visitId = visit.id, uids = uids, baseId = base.id, by = who.key })
    settle(visit, "joined")
    J.log(string.format("refugees: %d taken in at %s by %s (visit %s, %d supplies)", #uids, tostring(base.id), tostring(who.key), tostring(visit.id), cost))
    local thanks = J.lines("IGUI_ALJ_Refugees_Thanks")
    return true, nil, #thanks > 0 and thanks[math.floor(J.hash01(visit.id .. ":thanks") * #thanks) + 1] or nil
end

-- A refugee says a line aloud, to whoever is talking to them (where A-Life has them on the map).
function RJ.speak(uid, line)
    local speech = ProjectALife and ProjectALife.Speech
    local shell = V.shellOf(uid)
    if shell and speech and type(speech.say) == "function" then pcall(speech.say, shell, line, { earshot = 15 }) end
end

-- The right-click entries (GiftWindow) send this; in single player the command runs here directly.
J.command("refugeeAnswer", function(player, args)
    if type(args) ~= "table" or type(args.uid) ~= "string" or type(args.yes) ~= "boolean" then return end
    if not J.enabled("refugee_join") then return end
    local far = RJ.near(player, args.uid)
    if far then return RJ.refuse(player, far) end
    local ok, _, line = RJ.answer(player, args.uid, args.yes)
    if ok and line then RJ.speak(args.uid, line) end
end)

J.addInstaller("refugee_join_answers", function()
    if not J.isAuthority() then return end
    -- Talk: "You can stay with us." / "Sorry, we can't take anyone." (RefugeeStay.lua). A refusal is said, and A-Life answers as usual.
    J.talkAnswer("refugee_join", 26, function(ctx)
        if not J.enabled("refugee_join") or not J.isAuthority() or ctx.record == nil then return nil end
        local yes = ctx.intent == RY.yes.id
        if not yes and ctx.intent ~= RY.no.id then return nil end
        local ok, _, line = RJ.answer(ctx.player, ctx.record.uid, yes)
        if not ok or line == nil then return nil end
        return line, "refugees"
    end)
end)

return RJ
