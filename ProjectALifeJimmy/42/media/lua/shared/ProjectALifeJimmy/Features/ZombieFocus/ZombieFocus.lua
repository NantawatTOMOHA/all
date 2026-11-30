-- Zombie focus: NPCs only fight zombies that matter to them.
-- A-Life treats every visible zombie within 16-21+ tiles as a target, so in
-- town NPCs are almost always "in combat" - chasing distant zombies and
-- refusing to talk (TALK_BUSY_COMBAT). Here a zombie is worth fighting only if:
--   * it's within ZombieFocus_Radius tiles (default 8), or coming at them within 15, or
--   * it's targeting this NPC, one of its allies (Relations.sameSide), or a
--     player it's friendly with (friendly, or neutral and tolerating them), or
--   * it's at this NPC's outpost or post (a resident's base: residentMargin past its bounds, not
--     outpostMargin: they fought zombies 10 tiles out past the fence and died there; and not postRadius round
--     their stanceAnchor, the quarters' middle, which reached as far past a fence near the house), or
--   * it's on a player a resident is friendly with (within onFriendTiles of them, wherever A-Life sees it: by
--     distance, as its target isn't always known where the NPC runs), or
--   * this NPC is already fighting it (no dropping a fight halfway).
-- Otherwise A-Life's own Perception.ignore skips it briefly and findThreat is
-- asked again, so the NPC falls through to the next real threat, or none.
-- Runs where NPC AI runs (MP clients too).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

-- ignoreMs short (was 4 s): a skipped zombie that then turned and came at them stayed invisible to them until it bit.
local Focus = { ignoreMs = 750, closingRadius = 15, postRadius = 12, outpostMargin = 10, residentMargin = 1,
    onFriendTiles = 2, metrics = { skipped = 0, kept = 0 } }
J.ZombieFocus = Focus

local function xy(object)
    local okX, x = J.call(object, "getX")
    local okY, y = J.call(object, "getY")
    if okX and okY then return x, y end
    return nil
end

local function near(ax, ay, bx, by, radius)
    if ax == nil or bx == nil then return false end
    local dx, dy = ax - bx, ay - by
    return dx * dx + dy * dy <= radius * radius
end

local function isPlayer(object)
    local ok, yes = pcall(instanceof, object, "IsoPlayer")
    return ok and yes == true
end

-- Is the zombie going after someone this NPC cares about?
function Focus.targetsFriend(actor, shell, zombie)
    local ok, target = J.call(zombie, "getTarget")
    if not ok or target == nil then return false end
    if target == shell then return true end
    local relations = ProjectALife.Relations
    if relations == nil then return false end
    if isPlayer(target) then
        if type(relations.playerStance) ~= "function" then return false end
        local okStance, stance = pcall(relations.playerStance, actor, target)
        if not okStance then return false end
        if stance == "friendly" then return true end
        if stance == "neutral" then
            local key = J.playerKey(target)
            local tolerate = type(actor.memory) == "table" and actor.memory.tolerateUntil
            local untilMs = nil
            if type(tolerate) == "table" and key ~= nil then untilMs = tonumber(tolerate[key]) end
            return untilMs ~= nil and J.nowMs() < untilMs
        end
        return false
    end
    -- The target is a character (an NPC's zombie shell), never a record.
    local policy = ProjectALife.DoorPolicy
    local okActor, ally = false, nil
    if policy ~= nil and type(policy.actorOf) == "function" then okActor, ally = pcall(policy.actorOf, target) end
    if not okActor or type(ally) ~= "table" or type(relations.sameSide) ~= "function" then return false end
    local okSide, same = pcall(relations.sameSide, actor, ally)
    return okSide and same == true
end

-- Is the zombie at this NPC's outpost or the post it's holding?
function Focus.atHome(actor, zombie)
    local zx, zy = xy(zombie)
    if zx == nil or type(actor.memory) ~= "table" then return false end
    local m = actor.memory
    local outposts = ProjectALife.OutpostRegistry
    local resident = type(m.jimmyResident) == "table"
    -- (a resident's base bounds also travel in jimmySite: A-Life's outpost registry is server ModData, so on the MP client
    -- running the NPC outposts.read finds nothing and the fence rule fell back to the 12-tile radius)
    local ownSite = resident and type(m.jimmySite) == "table" and m.jimmySite or nil
    if (m.outpostId ~= nil and outposts and type(outposts.read) == "function") or ownSite ~= nil then
        local site = m.outpostId ~= nil and outposts and type(outposts.read) == "function" and outposts.read(m.outpostId) or nil
        local b = site and site.bounds or ownSite
        local margin = resident and Focus.residentMargin or Focus.outpostMargin
        if type(b) == "table" and zx >= (b.x1 or 0) - margin and zx <= (b.x2 or 0) + margin
                and zy >= (b.y1 or 0) - margin and zy <= (b.y2 or 0) + margin then
            return true
        end
        if resident and type(b) == "table" then return false end   -- the base's fence is their home, not a radius
    end
    local anchor = m.stance ~= "route" and (m.stancePost or m.stanceAnchor) or nil
    if type(anchor) == "table" and near(zx, zy, tonumber(anchor.x), tonumber(anchor.y), Focus.postRadius) then
        return true
    end
    return false
end

-- A resident: is the zombie on a player they're friendly with (their base's people)? Within onFriendTiles of one,
-- on its floor.
function Focus.onFriend(actor, zombie)
    if type(actor.memory) ~= "table" or type(actor.memory.jimmyResident) ~= "table" then return false end
    local relations = ProjectALife.Relations
    local zx, zy = xy(zombie)
    if zx == nil or relations == nil or type(relations.playerStance) ~= "function" then return false end
    local _, zz = J.call(zombie, "getZ")
    local list = {}
    local online = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local _, size = J.call(online, "size")
    for i = 0, (tonumber(size) or 0) - 1 do local _, p = J.call(online, "get", i) list[#list + 1] = p end
    for i = 0, 3 do list[#list + 1] = type(getSpecificPlayer) == "function" and getSpecificPlayer(i) or nil end
    for _, p in pairs(list) do
        local px, py = xy(p)
        local _, pz = J.call(p, "getZ")
        if near(zx, zy, px, py, Focus.onFriendTiles) and J.floorOf(pz) == J.floorOf(zz) then
            local ok, stance = pcall(relations.playerStance, actor, p)
            if ok and (stance == "friendly" or stance == "allied") then return true end
        end
    end
    return false
end

-- flat: squared distance, as findThreat returns it.
function Focus.relevant(actor, shell, zombie, flat)
    local radius = tonumber(J.opt("ZombieFocus_Radius", 8)) or 8
    if tonumber(flat) ~= nil and flat <= radius * radius then return true end
    local perception = ProjectALife.Perception
    if tonumber(flat) ~= nil and flat <= Focus.closingRadius * Focus.closingRadius and perception
            and type(perception.closingSpeed) == "function" then
        local ok, speed = pcall(perception.closingSpeed, shell, zombie)
        if ok and (tonumber(speed) or 0) > 0 then return true end
    end
    local decisions = ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and decisions.states[actor.uid]
    if type(state) == "table" and state.kind == "combat" and state.threat == zombie then return true end
    if Focus.targetsFriend(actor, shell, zombie) then return true end
    if Focus.atHome(actor, zombie) then return true end
    return Focus.onFriend(actor, zombie)
end

-- The findThreat wrap's work: A-Life's zombie if it's relevant, else the next one, within the poll's shared skip budget
-- (J.threatSkips, J.threatPoll in Core: our other findThreat wraps draw from the same), then none.
function Focus.findThreat(original, actor, shell, mode, ...)
    local threat, flat, kind = original(actor, shell, mode, ...)
    if threat == nil or kind ~= "zombie" or not J.enabled("zombie_focus")
            or type(actor) ~= "table" or actor.uid == nil then
        return threat, flat, kind
    end
    local perception = ProjectALife.Perception
    while true do
        if Focus.relevant(actor, shell, threat, flat) then
            Focus.metrics.kept = Focus.metrics.kept + 1
            return threat, flat, kind
        end
        Focus.metrics.skipped = Focus.metrics.skipped + 1
        if not J.threatSkip() then return nil end
        perception.ignore(actor.uid, threat, Focus.ignoreMs)
        threat, flat, kind = original(actor, shell, mode, ...)
        if threat == nil or kind ~= "zombie" then return threat, flat, kind end
    end
end

-- ---------------------------------------------------------------- a zombie fight that's over
-- A-Life writes activity "combat" only when a fight starts (startCombat) and changes it only on its own paths out of
-- one. A decision module's answer (our post hold, which sits residents down) or a decision state replaced from
-- outside leaves it as it was, so the record went on saying "fighting zombies" with no fight; and a fight whose
-- zombie died, despawned or wandered off, kept while its combat action ran, held them standing there. Where their
-- AI runs, every sweepMs: a record still saying a zombie fight while the decision state is something else gets its
-- activity put right, and a zombie fight whose zombie has been dead, gone or past giveUpTiles for staleMs (A-Life's
-- own checks first) is ended: its action cancelled, the state back to idle.
Focus.sweepMs, Focus.staleMs, Focus.giveUpTiles = 1000, 3000, 30
Focus.goneSince = {}
Focus.metrics.staleActivity, Focus.metrics.staleFights = 0, 0

local function zombieGone(shell, zombie)
    if zombie == nil then return true end
    local combat = ProjectALife and ProjectALife.Combat
    if combat ~= nil and type(combat.targetAlive) == "function" then
        local ok, alive = pcall(combat.targetAlive, zombie)
        if ok and alive ~= true then return true end
    else
        local _, dead = J.call(zombie, "isDead")
        if dead == true then return true end
    end
    local sx, sy = xy(shell)
    local zx, zy = xy(zombie)
    if sx == nil or zx == nil then return false end
    return not near(sx, sy, zx, zy, Focus.giveUpTiles)
end
Focus.zombieGone = zombieGone

local function setIdle(registry, uid, record, intent)
    if registry == nil or type(registry.setActivity) ~= "function" then return false end
    return (pcall(registry.setActivity, uid, record.revision, "idle", intent or "scan", true))
end

-- One NPC whose AI runs here: "activity" (the record put right), "fight" (a fight with no zombie ended) or nil.
function Focus.staleFight(uid, record, state, shell, now)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory == nil or record.lifecycle ~= "active" or record.activity ~= "combat" or memory.combatTargetKind ~= "zombie"
            or type(state) ~= "table" then
        Focus.goneSince[uid] = nil
        return nil
    end
    local registry = ProjectALife.ActorRegistry
    if state.kind ~= "combat" then
        Focus.goneSince[uid] = nil
        if not setIdle(registry, uid, record, state.intent) then return nil end
        Focus.metrics.staleActivity = Focus.metrics.staleActivity + 1
        return "activity"
    end
    if state.threatKind ~= "zombie" or not zombieGone(shell, state.threat) then
        Focus.goneSince[uid] = nil
        return nil
    end
    local since = Focus.goneSince[uid]
    if since == nil then Focus.goneSince[uid] = now return nil end
    if now - since < Focus.staleMs then return nil end
    Focus.goneSince[uid] = nil
    local ledger = ProjectALife.ActionLedger
    if ledger ~= nil and type(ledger.cancelActor) == "function" then pcall(ledger.cancelActor, uid, record.generation, "jimmy_zombie_gone") end
    local perception = ProjectALife.Perception
    if perception ~= nil then
        local held = type(perception.engagements) == "table" and perception.engagements[uid] or nil
        if type(held) == "table" and held.target == state.threat then perception.engagements[uid] = nil end
        local last = type(perception.lastKnown) == "table" and perception.lastKnown[uid] or nil
        if type(last) == "table" and last.target == state.threat then perception.lastKnown[uid] = nil end
    end
    local decisions = ProjectALife.DecisionLoop
    if decisions ~= nil and type(decisions.states) == "table" and decisions.states[uid] == state then
        decisions.states[uid] = { kind = "idle", intent = "scan", cooldownUntilMs = 0 }
    end
    setIdle(registry, uid, record, "scan")
    Focus.metrics.staleFights = Focus.metrics.staleFights + 1
    J.log(string.format("zombie focus: %s's fight with a zombie that's gone ended", J.nameOf(record, tostring(uid))))
    return "fight"
end

function Focus.sweep(now)
    local registry, decisions = ProjectALife and ProjectALife.ActorRegistry, ProjectALife and ProjectALife.DecisionLoop
    if registry == nil or type(registry.read) ~= "function" or decisions == nil or type(decisions.states) ~= "table" then return end
    local live = {}
    for _, uid in ipairs(J.aiUids()) do
        live[uid] = true
        local record = registry.read(uid)
        if record ~= nil then pcall(Focus.staleFight, uid, record, decisions.states[uid], J.shellOf(uid), now) end
    end
    for uid in pairs(Focus.goneSince) do if not live[uid] then Focus.goneSince[uid] = nil end end
end

J.feature{
    id = "zombie_focus", option = "ZombieFocus_Enabled",
    diag = function(delta, side)
        if side ~= "ai" then return nil end
        return { zombies_skipped = delta("zombies_skipped", Focus.metrics.skipped),
            zombies_fought = delta("zombies_fought", Focus.metrics.kept),
            zombie_fights_stale = delta("zombie_fights_stale", Focus.metrics.staleActivity + Focus.metrics.staleFights) }
    end,
    install = function()
        J.wrap("zombie_focus", "ProjectALife.Perception", "findThreat", function(original)
            return function(actor, shell, mode, ...) return J.threatPoll(original, Focus.findThreat, actor, shell, mode, ...) end
        end)
    end,
}

if Events ~= nil and Events.OnTick then
    local nextMs = 0
    Events.OnTick.Add(function()
        local now = J.nowMs()
        if now < nextMs or not J.enabled("zombie_focus") then return end
        nextMs = now + Focus.sweepMs
        local ok, err = pcall(Focus.sweep, now)
        if not ok then J.log("zombie focus sweep failed: " .. tostring(err)) end
    end)
end

return Focus
