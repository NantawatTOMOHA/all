-- The radio, server side (or single player): a player's call to their bases' people (command "radioCall", sent by the
-- client's radio menu, RadioMenu.lua). Everything is checked here: the radio, whose base it is, the range.
--   args  { op, baseId (nil for a status check of every base), src = "item" (itemId) | "world" (x, y, z), count, uid }
--   op    status     each base in range reports in: who's at home, on a post, asleep, out; the alarm; who's hurt or
--                    bitten. Out of range: static. The reply's people list ({ uid, name, baseId }) lets the menu offer
--                    "Call <name>".
--         come       up to count (or the named uid) of the base's people at home go to the caller as an escort
--                    (Missions' escort: the follow order, back to their posts after a day or when called back). Without
--                    a name, only people off a post and not captive or under orders; awake ones first. Nobody can see
--                    them on the way: after RA.travelHours of the distance they're put RA.approachFrom-RA.approachMin
--                    tiles from the caller, out of sight (RA.tick), and A-Life brings them on and they walk up.
--         hold       everyone at home up and alert for RA.holdHours where they are (jimmyAlarmUntil with no muster
--                    point: sleepers stand up, acts, training and work pause - BaseAlarm.lua's readers)
--         alarm      the same for RA.alarmHours, with a line in the base's News
--         standDown  the alarm and the hold end now (the base alarm raises them again if a threat is really there)
--         home       whoever this player called over the radio from that base heads home now (Missions.recall)
-- Replies come back as radio chatter: a list of keyed lines (J.keyed) the client shows one after another.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/Radio"
require "ProjectALifeJimmy/Features/Residents/Server"
require "ProjectALifeJimmy/Features/Residents/Missions"
require "ProjectALifeJimmy/Features/Residents/News"
require "ProjectALifeJimmy/Features/Residents/FactionPage"
local J = ProjectALifeJimmy
local R = J.Residents
local RA = R.radio

RA.metrics = RA.metrics or { calls = 0, refused = 0, sent = 0, placed = 0, alerts = 0 }

local function B() return J.BaseAreas end
local function actors() return ProjectALife and ProjectALife.ActorRegistry end

local function posOf(player)
    local _, x = J.call(player, "getX")
    local _, y = J.call(player, "getY")
    local _, z = J.call(player, "getZ")
    return tonumber(x), tonumber(y), J.floorOf(z)
end

-- ---------------------------------------------------------------- the radio
-- The radio the call is made on: its range (tiles), or nil and a RA.deviceKeys reason. An item: found in the player's
-- inventory (bags too) by its id; on a multiplayer server only two-way and range are checked (RA.device). A placed
-- radio: a two-way device on the square, within RA.worldReach tiles of the player.
function RA.verify(player, args)
    if type(args) ~= "table" then return nil, "no_radio" end
    if args.src == "world" then
        local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z) or 0
        local px, py = posOf(player)
        if x == nil or y == nil or px == nil then return nil, "no_radio" end
        if (px - x - 0.5) ^ 2 + (py - y - 0.5) ^ 2 > (RA.worldReach + 1) ^ 2 then return nil, "too_far" end
        local okCell, cell = pcall(getCell)
        local _, square = J.call(okCell and cell or nil, "getGridSquare", math.floor(x), math.floor(y), math.floor(z))
        local _, objects = J.call(square, "getObjects")
        local _, size = J.call(objects, "size")
        local why = "no_radio"
        for i = 0, (tonumber(size) or 0) - 1 do
            local range, w = RA.device(RA.itemDevice(objects:get(i)), true)
            if range ~= nil then return range end
            if w ~= "no_radio" and w ~= "not_two_way" then why = w end
        end
        return nil, why
    end
    local id = tonumber(args.itemId)
    local _, inv = J.call(player, "getInventory")
    if id == nil or inv == nil then return nil, "no_radio" end
    local _, item = J.call(inv, "getItemWithIDRecursiv", id)
    if item == nil then _, item = J.call(inv, "getItemWithID", id) end
    if item == nil then return nil, "no_radio" end
    return RA.device(RA.itemDevice(item), not J.isMultiplayer())
end

-- A radioman (A-Life's specialty, memory.conduct) among those at home.
function RA.radioman(home)
    for _, r in ipairs(home) do
        if type(r.memory) == "table" and r.memory.conduct == "radioman" and r.lifecycle ~= "dead" then return true end
    end
    return false
end

-- Can the call reach this base? true, distance, reach; or false, distance, reach (out of range).
function RA.link(base, range, px, py, home)
    local d = RA.distance(base.id, px, py)
    local reach = RA.reach(range, RA.radioman(home or R.atHome(base.id)))
    if d == nil then return false, nil, reach end
    return d <= reach, d, reach
end

-- ---------------------------------------------------------------- reports
local function healthOf(memory)
    local s = type(memory) == "table" and type(memory.shellState) == "table" and memory.shellState or nil
    if s == nil or tonumber(s.health) == nil then return nil end
    local max = tonumber(s.maximumHealth) or 100
    return math.floor(100 * tonumber(s.health) / (max > 0 and max or 100) + 0.5)
end
RA.hurtBelow = 60      -- a status check names people under this much health (percent of their maximum)
RA.namesMax = 3        -- ... and at most this many of them

-- A base's status lines, and its people for the menu ({ uid, name, baseId }).
function RA.status(base, nowH)
    nowH = nowH or J.worldHours()
    local home = R.atHome(base.id)
    local all = R.residents(base.id)
    local out = #all - #home + (R.missions and R.missions.away(base.id) or 0)
    if #home == 0 then return { J.keyed("IGUI_ALJ_Radio_Nobody", base.name, out) }, {} end
    local posted, asleep, alarm, hurt, people = 0, 0, false, {}, {}
    for _, r in ipairs(home) do
        local m = r.memory
        if m.jimmyTargetHold == true then posted = posted + 1 end
        local day = R.liveDay(r, nowH)
        if day ~= nil and day.act == "sleep" then asleep = asleep + 1 end
        if (tonumber(m.jimmyAlarmUntil) or -math.huge) > nowH then alarm = true end
        local name = J.nameOf(r, tostring(r.uid))
        people[#people + 1] = { uid = r.uid, name = name, baseId = base.id }
        local bitten = R.page and R.page.bitten(m, nowH) or nil
        local hp = healthOf(m)
        if bitten ~= nil then hurt[#hurt + 1] = J.keyed("IGUI_ALJ_Radio_Bitten", name)
        elseif hp ~= nil and hp < RA.hurtBelow then hurt[#hurt + 1] = J.keyed("IGUI_ALJ_Radio_Hurt", name, hp) end
    end
    local lines = { J.keyed("IGUI_ALJ_Radio_Status", base.name, #home, posted, asleep, out),
        J.keyed(alarm and "IGUI_ALJ_Radio_OnAlert" or "IGUI_ALJ_Radio_Quiet", base.name) }
    for i = 1, math.min(#hurt, RA.namesMax) do lines[#lines + 1] = hurt[i] end
    if #hurt > RA.namesMax then lines[#lines + 1] = J.keyed("IGUI_ALJ_Radio_MoreHurt", #hurt - RA.namesMax) end
    return lines, people
end

-- ---------------------------------------------------------------- orders
-- Who "come to me" sends: those at home who are free (no mission or player's order, not a captive), off a post unless
-- named, awake ones first, then in arrival order. uid: only that one (posted or asleep too).
function RA.pick(home, count, uid, nowH)
    local free = {}
    for _, r in ipairs(home) do
        local m = r.memory
        local ok = r.lifecycle ~= "dead" and m.jimmyMission == nil and type(m.jimmyOrder) ~= "table" and m.jimmySurrender == nil
        if uid ~= nil then
            if ok and r.uid == uid then return { r.uid } end
        elseif ok and m.jimmyTargetHold ~= true then
            local day = R.liveDay(r, nowH)
            free[#free + 1] = { uid = r.uid, asleep = day ~= nil and day.act == "sleep", i = #free }
        end
    end
    if uid ~= nil then return {} end
    table.sort(free, function(a, b)
        if a.asleep ~= b.asleep then return not a.asleep end
        return a.i < b.i
    end)
    local out = {}
    for i = 1, math.min(#free, math.max(1, math.min(RA.comeMax, math.floor(tonumber(count) or 1)))) do out[#out + 1] = free[i].uid end
    return out
end

function RA.come(player, base, args, d, nowH)
    nowH = nowH or J.worldHours()
    local M = R.missions
    local uids = RA.pick(R.atHome(base.id), args.count, args.uid, nowH)
    if #uids == 0 then return { J.keyed(args.uid ~= nil and "IGUI_ALJ_Radio_NotFree" or "IGUI_ALJ_Radio_NobodyFree", base.name) } end
    local who = B().who(player)
    local id, why = M.startAs(who, "escort", uids, { baseId = base.id })
    if id == nil then return { J.keyed("IGUI_ALJ_Radio_CantCome", base.name, R.explainKey(why) and J.keyed(R.explainKey(why)) or tostring(why)) } end
    local m = M.data().list[id]
    local x, y, z = posOf(player)
    local hours = RA.travelHours(d)
    m.radio = { key = who.key, calledH = nowH, etaH = nowH + hours, x = x, y = y, z = z }
    local names, reg = {}, actors()
    for _, uid in ipairs(m.members) do names[#names + 1] = J.nameOf(reg.read(uid), tostring(uid)) end
    RA.metrics.sent = RA.metrics.sent + #m.members
    J.log(string.format("radio: %s called %d from %s '%s' (%s), %.0f tiles away: there in about %.0f game minutes",
        tostring(who.key), #m.members, tostring(base.id), tostring(base.name), id, d or 0, hours * 60))
    return { J.keyed("IGUI_ALJ_Radio_Coming", base.name, table.concat(names, ", "), math.ceil(hours * 60)) }
end

-- Everyone at home: jimmyAlarmUntil = untilH (nil: cleared) and no muster point. Returns how many records were written.
function RA.alert(base, untilH)
    local reg, n = actors(), 0
    for _, r in ipairs(R.atHome(base.id)) do
        local record = reg.read(r.uid)
        local m = record and record.memory or nil
        if m ~= nil and (untilH ~= nil or m.jimmyAlarmUntil ~= nil or m.jimmyAlarmLead ~= nil)
                and reg.update(r.uid, record.revision, function(x) x.memory.jimmyAlarmUntil, x.memory.jimmyAlarmLead = untilH, nil end) ~= nil then
            n = n + 1
        end
    end
    RA.metrics.alerts = RA.metrics.alerts + n
    return n
end

-- This player's radio escorts from the base head home now. Returns how many people.
function RA.home(player, base)
    local M, key, n = R.missions, J.playerKey(player), 0
    for _, m in ipairs(M.ofBase(base.id)) do
        if type(m.radio) == "table" and m.radio.key == key then
            local count = #(m.members or {})
            if M.recall(player, m.id) then n = n + count end
        end
    end
    return n
end

-- ---------------------------------------------------------------- the call
-- One call: its chatter (keyed lines) and the people list a status check sends.
function RA.call(player, args)
    if not RA.on() then return { "IGUI_ALJ_Radio_Disabled" } end
    if type(args) ~= "table" or not RA.ops[args.op] then return { "IGUI_ALJ_Radio_NoRadio" } end
    RA.metrics.calls = RA.metrics.calls + 1
    local range, why = RA.verify(player, args)
    if range == nil then
        RA.metrics.refused = RA.metrics.refused + 1
        return { RA.deviceKeys[why] or "IGUI_ALJ_Radio_NoRadio" }
    end
    local who = B().who(player)
    local px, py = posOf(player)
    local nowH = J.worldHours()
    local bases = {}
    if args.op == "status" and args.baseId == nil then
        for _, b in ipairs(B().basesFor(who.key, who.faction, false)) do if b.siteId ~= nil then bases[#bases + 1] = b end end
        if #bases == 0 then return { "IGUI_ALJ_Radio_NoBases" } end
    else
        local base = B().base(args.baseId)
        if base == nil or base.siteId == nil then return { "IGUI_ALJ_Radio_NoBases" } end
        if not B().canManage(base, who.key, who.faction, who.admin) then return { J.keyed("IGUI_ALJ_Radio_NotYours", base.name) } end
        bases[1] = base
    end
    local lines, people = {}, {}
    for _, base in ipairs(bases) do
        local home = R.atHome(base.id)
        local ok, d, reach = RA.link(base, range, px, py, home)
        if not ok then
            lines[#lines + 1] = J.keyed("IGUI_ALJ_Radio_OutOfRange", base.name, math.floor(d or 0), math.floor(reach))
        elseif args.op == "status" then
            local l, p = RA.status(base, nowH)
            for _, x in ipairs(l) do lines[#lines + 1] = x end
            for _, x in ipairs(p) do people[#people + 1] = x end
        elseif args.op == "come" then
            for _, x in ipairs(RA.come(player, base, args, d, nowH)) do lines[#lines + 1] = x end
        elseif args.op == "hold" then
            local n = RA.alert(base, nowH + RA.holdHours)
            lines[#lines + 1] = J.keyed(n > 0 and "IGUI_ALJ_Radio_Holding" or "IGUI_ALJ_Radio_NoAnswer", base.name, n)
        elseif args.op == "alarm" then
            local n = RA.alert(base, nowH + RA.alarmHours)
            if n > 0 and R.news then R.news.add(base.id, "IGUI_ALJ_Radio_NewsAlarm", { J.username(player) or tostring(who.key) }, false) end
            lines[#lines + 1] = J.keyed(n > 0 and "IGUI_ALJ_Radio_AlarmUp" or "IGUI_ALJ_Radio_NoAnswer", base.name, n)
        elseif args.op == "standDown" then
            RA.alert(base, nil)
            lines[#lines + 1] = J.keyed("IGUI_ALJ_Radio_StoodDown", base.name)
        elseif args.op == "home" then
            local n = RA.home(player, base)
            lines[#lines + 1] = J.keyed(n > 0 and "IGUI_ALJ_Radio_GoingHome" or "IGUI_ALJ_Radio_NoneOut", base.name, n)
        end
    end
    J.log(string.format("radio: %s: %s (%s), range %d", tostring(who.key), tostring(args.op), tostring(args.baseId or "every base"), range))
    return lines, people
end

-- The reply: chatter to the client (in single player straight to the menu).
function RA.reply(player, lines, people)
    local payload = { lines = lines or {}, people = people }
    if J.isMultiplayer() then J.reply(player, "radioChatter", payload)
    elseif J.RadioMenu and J.RadioMenu.chatter then J.RadioMenu.chatter(player, payload) end
end

J.command("radioCall", function(player, args)
    local lines, people = RA.call(player, args)
    RA.reply(player, lines, people)
end)

-- ---------------------------------------------------------------- on their way
-- A radio escort's mission (Missions' list entry with .radio), for a record on one; nil otherwise.
function RA.missionOf(record)
    local mm = type(record) == "table" and type(record.memory) == "table" and record.memory.jimmyMission or nil
    if type(mm) ~= "table" or mm.kind ~= "escort" or R.missions == nil then return nil end
    local m = R.missions.data().list[mm.id]
    return type(m) == "table" and type(m.radio) == "table" and m or nil
end

-- Someone on their way to a player who called them (the off-screen arrival home and R.approach leave them alone).
function RA.travelling(record) return RA.missionOf(record) ~= nil end

-- Where to put someone stored dist tiles from the caller at (px, py), coming from (x, y): on the line between, k tiles
-- from the caller (RA.approachFrom down to RA.approachMin), shifted sideways by `side` tiles; outside every base, out of
-- every player's sight, clear of the loaded area's edge, and on a free tile where the square is loaded. nil: nowhere.
function RA.spot(px, py, x, y, side, nowMs)
    local d = math.sqrt((x - px) ^ 2 + (y - py) ^ 2)
    if d <= RA.approachMin then return nil end
    local dx, dy = (x - px) / d, (y - py) / d
    local population = ProjectALife and ProjectALife.Population
    for k = math.min(d, RA.approachFrom), RA.approachMin, -1 do
        local ax, ay = math.floor(px + dx * k - dy * side) + 0.5, math.floor(py + dy * k + dx * side) + 0.5
        local seen = type(population) == "table" and type(population.inPlayerView) == "function"
            and population.inPlayerView({ x = ax, y = ay, z = 0 }) == true
        if not seen and not B().contains(ax, ay, 2) and J.clearOfWindowEdge(ax, ay, nowMs, R.edgePad)
                and R.missions.openTile(math.floor(ax), math.floor(ay)) ~= false then
            return { x = ax, y = ay, z = 0 }
        end
    end
    return nil
end

-- Every game minute: radio escorts past their travel time, still stored more than RA.moveBeyond tiles from the caller
-- (online), are put near them out of sight; A-Life's next try to bring them on is made at once. Returns how many were moved.
function RA.tick(hours, nowMs)
    if not RA.on() or R.missions == nil then return 0 end
    local reg = actors()
    if reg == nil then return 0 end
    hours, nowMs = hours or J.worldHours(), nowMs or J.nowMs()
    local n = 0
    for _, m in pairs(R.missions.data().list) do
        local radio = type(m) == "table" and m.phase == "escort" and m.radio or nil
        local player = radio and hours >= (tonumber(radio.etaH) or 0) and J.playerByKey(radio.key) or nil
        local px, py = posOf(player)
        if px ~= nil then
            for i, uid in ipairs(m.members or {}) do
                local record = reg.read(uid)
                local x, y = J.xy(record and record.worldPosition)
                if record ~= nil and record.lifecycle == "dormant" and x ~= nil and (x - px) ^ 2 + (y - py) ^ 2 > RA.moveBeyond ^ 2 then
                    local side = (i % 2 == 0 and 1 or -1) * math.floor(i / 2) * RA.spread
                    local spot = RA.spot(px, py, x, y, side, nowMs)
                    if spot ~= nil and reg.update(uid, record.revision, function(r) r.worldPosition = spot end) ~= nil then
                        n = n + 1
                        local P = ProjectALife.Population
                        if type(P) == "table" and type(P.retryAtMs) == "table" then P.retryAtMs[uid] = nowMs end
                        J.log(string.format("radio: %s on the way to %s: put at %d,%d (was %d,%d)", J.nameOf(record, tostring(uid)),
                            tostring(radio.key), math.floor(spot.x), math.floor(spot.y), math.floor(x), math.floor(y)))
                        if not radio.told then
                            radio.told = true
                            local base = B().base(m.baseId)
                            RA.reply(player, { J.keyed("IGUI_ALJ_Radio_Close", base and base.name or "") })
                        end
                    end
                end
            end
        end
    end
    RA.metrics.placed = RA.metrics.placed + n
    return n
end

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.isAuthority() or ModData == nil then return end
        local ok, err = pcall(RA.tick)
        if not ok then J.log("radio tick failed: " .. tostring(err)) end
    end)
end

return RA
