-- Traders (shared): now and then a small party of traders from a peaceable faction walks to a player base, waits
-- 4 tiles outside its grounds, trades through the Trade window, and walks away again.
-- The visit lives on the server (server/.../Traders/Visits.lua: when, who, where, the stock list); each trader's
-- record carries memory.jimmyTrader = { visit, role, phase, waitAt, exitAt, archetype, untilHours }, relayed to the
-- machine running them (Services/Relay.lua). Here, on that machine:
--   * the decision module jimmy_trader (priority 9: after A-Life's talk, careful and robbery reactions and our
--     captive / keep-out / wound modules, before standing orders at 10): walk to their own waiting spot (waitAt)
--     while arriving or waiting, to the exit while leaving (running when they flee); at the stall they stand
--     still, and anyone who comes within 4 tiles gets a look (they stop for a player on the way too);
--   * their module switches (no scavenging, robbing, noise-chasing or leading), which MP doesn't sync;
--   * the hover line ("Trader: tools - leaves in about 3 h", "Packing up").
-- The module isn't gated by Traders_Enabled: switched off, a party already there still walks out.
-- On A-Life 1.4 a party at a base's door is A-Life's visitor (server/.../Traders/VisitsDoor.lua): their record's
-- jimmyTrader has alife = true and no waiting spot, so the module and the switches leave them alone; the hover line stays,
-- and the door gets "Let's trade" (JIMMY_DOOR_TRADE, in A-Life's door choices) for our Trade window.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/TraderGoods"
local J = ProjectALifeJimmy
local Goods = J.TraderGoods

local T = { module = "jimmy_trader", priority = 9, arrive = 2.5, stopRadius = 4, legFar = 30, legLength = 20, turnLength = 8,
    stuckMs = 8000, progress = 1, walkMs = 8000, longWalkMs = 20000, longWalk = 20,
    overrides = { scavenge = "off", robbery = "off", investigate = "off", leader = "off", patrolRest = "off", fortify = "off", cqbsweep = "off" },
    colors = { trader = { 1, 0.82, 0.3 }, leaving = { 0.85, 0.7, 0.4 } },
    track = {}, metrics = { walks = 0, holds = 0, faced = 0, turned = 0, overrides = 0 } }
J.Traders = T

-- A-Life 1.4's universal modules that would walk a party off on business of its own: a squad's goal (plan), work trip
-- (activity) or haven (home). Fear, gunFear, zombieAvoid and warning stay A-Life's: running from zombies or a raised
-- gun and coming back is how any visitor would behave, and our module walks them on afterwards.
T.overrides14 = { plan = "off", activity = "off", home = "off" }

-- Every switch a trader gets: ours, and A-Life's own new ones.
function T.switches()
    local out = {}
    for key, value in pairs(T.overrides) do out[key] = value end
    for key, value in pairs(T.overrides14) do out[key] = value end
    return out
end

local function enabled() return J.enabled("traders") end

-- Our field straight, or from the old relay copy (J.relayCopy) on a record not cleaned yet.
function T.field(memory, key)
    if type(memory) ~= "table" then return nil end
    if memory[key] ~= nil then return memory[key] end
    local relay = J.relayCopy(memory) or nil
    return relay and relay[key] or nil
end

function T.infoOf(record)
    local info = type(record) == "table" and T.field(record.memory, "jimmyTrader") or nil
    return type(info) == "table" and info or nil
end

-- Where they're headed: their waiting spot while arriving or waiting, the exit after.
function T.targetFor(info)
    if type(info) ~= "table" then return nil end
    if info.phase == "arriving" or info.phase == "waiting" then return info.waitAt end
    return info.exitAt
end

local function players()
    local out, seen = {}, {}
    local function consider(p)
        if p == nil or seen[p] then return end
        seen[p] = true
        local _, dead = J.call(p, "isDead")
        if dead ~= true then out[#out + 1] = p end
    end
    local online = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local okSize, size = J.call(online, "size")
    for i = 0, (okSize and tonumber(size) or 0) - 1 do consider(online:get(i)) end
    for i = 0, 3 do consider(type(getSpecificPlayer) == "function" and getSpecificPlayer(i) or nil) end
    return out
end
T.players = players

-- The nearest living player within radius of (x, y), and how far.
function T.playerWithin(x, y, radius)
    local best, bestD = nil, radius
    for _, p in ipairs(players()) do
        local _, px = J.call(p, "getX")
        local _, py = J.call(p, "getY")
        if tonumber(px) and tonumber(py) then
            local d = math.sqrt((px - x) ^ 2 + (py - y) ^ 2)
            if d <= bestD then best, bestD = p, d end
        end
    end
    return best, bestD
end

-- The next spot to walk to: the target itself when near, else a leg of legLength along the way. Getting no closer
-- for stuckMs, they try another way: a short leg 45, 90, 135 degrees off, alternating sides, until they gain ground.
function T.legTarget(uid, x, y, target, now)
    local dx, dy = target.x - x, target.y - y
    local d = math.sqrt(dx * dx + dy * dy)
    local track = T.track[uid]
    if track == nil or track.tx ~= target.x or track.ty ~= target.y or d <= track.best - T.progress then
        track = { best = d, atMs = now, turns = 0, tx = target.x, ty = target.y }
        T.track[uid] = track
    elseif now - track.atMs >= T.stuckMs then
        track.turns, track.atMs = (track.turns + 1) % 7, now
        T.metrics.turned = T.metrics.turned + 1
    end
    if d <= T.legFar and track.turns == 0 then return { x = target.x, y = target.y, z = target.z or 0 } end
    local angle = math.atan2(dy, dx)
    local k = track.turns
    if k > 0 then angle = angle + (k % 2 == 1 and 1 or -1) * math.ceil(k / 2) * math.pi / 4 end
    local length = math.min(d, k > 0 and T.turnLength or T.legLength)
    local lx, ly, lz = x + math.cos(angle) * length, y + math.sin(angle) * length, target.z or 0
    return J.nearestStandable(lx, ly, lz, 2) or { x = lx, y = ly, z = lz }   -- (a leg on a wall, a tree or water failed)
end

function T.evaluate(actor, shell, context)
    local info = T.infoOf(actor)
    if info == nil then return nil end
    local target = T.targetFor(info)
    local tx, ty = J.xy(target)
    if tx == nil then return nil end
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return nil end
    local now = (context and tonumber(context.now)) or J.nowMs()
    local fled = info.phase == "fled"
    local speech = ProjectALife and ProjectALife.Speech
    local function hold(intent, p)
        if p ~= nil and speech and type(speech.face) == "function" then
            if pcall(speech.face, shell, p) then T.metrics.faced = T.metrics.faced + 1 end
        end
        if context and type(context.setActivity) == "function" then pcall(context.setActivity, actor, "idle", intent) end
        T.metrics.holds = T.metrics.holds + 1
        return { kind = "idle", intent = intent, cooldownUntilMs = now + (p ~= nil and 1000 or 2000) }
    end
    if not fled and info.phase ~= "closed" then
        local p = T.playerWithin(x, y, T.stopRadius)   -- someone wants a word: stop and look at them
        if p ~= nil then T.track[actor.uid] = nil return hold("trader_serve", p) end
    end
    local d = math.sqrt((tx - x) ^ 2 + (ty - y) ^ 2)
    if d <= T.arrive then
        T.track[actor.uid] = nil
        return hold("trader_wait", nil)
    end
    if context == nil or type(context.startMovement) ~= "function" then return nil end
    local goal = T.legTarget(actor.uid, x, y, { x = tx, y = ty, z = target.z or 0 }, now)
    local ok, state = pcall(context.startMovement, actor, shell, goal, "trader_walk",
        { timeoutMs = d > T.longWalk and T.longWalkMs or T.walkMs, pace = fled and "run" or nil })
    if not ok or state == nil then return nil end
    T.metrics.walks = T.metrics.walks + 1
    return state
end

function T.moduleActive()
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    return type(registry) == "table" and type(registry.modules) == "table" and registry.modules[T.module] ~= nil
end

function T.registerModule()
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    if type(registry) ~= "table" or type(registry.register) ~= "function" or T.moduleActive() then return false end
    return J.registerModule({ id = T.module, kind = "upkeep", priority = T.priority, defaultEnabled = true,
        label = J.t("IGUI_ALJ_Module_Trader"), summary = J.t("IGUI_ALJ_Module_TraderHelp"),
        evaluate = function(actor, shell, context) return T.evaluate(actor, shell, context) end })
end

-- In MP, A-Life doesn't sync moduleOverrides to the machine running an NPC: that machine switches them itself.
function T.applyOverrides()
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil or type(actors.read) ~= "function" or type(actors.update) ~= "function" then return 0 end
    local n = 0
    for _, uid in ipairs(J.aiUids()) do
        local record = actors.read(uid)
        local info = T.infoOf(record)
        if info ~= nil and info.alife ~= true then
            local current = type(record.memory.moduleOverrides) == "table" and record.memory.moduleOverrides or {}
            local missing = false
            local wanted = T.switches()
            for key, value in pairs(wanted) do if current[key] ~= value then missing = true end end
            if missing then
                actors.update(uid, record.revision, function(r)
                    r.memory.moduleOverrides = type(r.memory.moduleOverrides) == "table" and r.memory.moduleOverrides or {}
                    for key, value in pairs(wanted) do r.memory.moduleOverrides[key] = value end
                end)
                n = n + 1
            end
        end
    end
    T.metrics.overrides = T.metrics.overrides + n
    return n
end

-- ---------------------------------------------------------------- hover line
function T.tagLine(record, player, shell)
    local info = T.infoOf(record)
    if info == nil or not Goods.isTrader(info.kind) then return nil end
    if info.phase == "leaving" or info.phase == "fled" or info.phase == "closed" then
        return { text = J.t("IGUI_ALJ_Traders_TagLeaving"), color = T.colors.leaving }
    end
    local kind = J.t(Goods.archetypeKey(info.archetype))
    local text
    if info.role == "guard" then
        text = J.t("IGUI_ALJ_Traders_TagGuard", kind)
    elseif (info.phase == "waiting" or info.phase == "inside") and tonumber(info.untilHours) then
        local left = math.max(0, tonumber(info.untilHours) - J.worldHours())
        text = left < 1 and J.t("IGUI_ALJ_Traders_TagSoon", kind) or J.t("IGUI_ALJ_Traders_Tag", kind, math.floor(left + 0.5))
    else
        text = J.t("IGUI_ALJ_Traders_TagArriving", kind)
    end
    return { text = text, color = T.colors.trader }
end
J.tagLines = J.tagLines or {}
table.insert(J.tagLines, T.tagLine)

J.feature{
    id = "traders", option = "Traders_Enabled", default = true,
    diag = function(delta, side)
        if side == "ai" then return { trader_walks = delta("trader_walks", T.metrics.walks), trader_holds = delta("trader_holds", T.metrics.holds) } end
        local m = T.server
        if m == nil then return nil end
        return { traders_started = delta("traders_started", m.started), traders_arrived = delta("traders_arrived", m.arrived),
            traders_traded = delta("traders_traded", m.traded), traders_left = delta("traders_left", m.left),
            traders_recreated = delta("traders_recreated", m.recreated), traders_killed = delta("traders_killed", m.killed) }
    end,
    status = function(ctx)
        if type(T.status) ~= "function" then return nil end
        return T.status(ctx)
    end,
    install = function() pcall(T.registerModule) end,
}

-- A-Life 1.4's door: "Let's trade." among its door choices (shown only for our traders: the server's Visit.choices wrap).
T.doorChoice = { id = "JIMMY_DOOR_TRADE", text = "Let's trade.", words = "open the trade window", topic = "Personal", door = true }
J.addInstaller("traders_door_choice", function()
    T.doorChoice.text = J.t("IGUI_ALJ_Traders_DoorTrade")
    J.addTalkChoice("traders_door_choice", T.doorChoice)
end)

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not T.moduleActive() then pcall(T.registerModule) end
        pcall(T.applyOverrides)
    end)
end

return T
