-- Diagnostics service. Every Diagnostics_IntervalMinutes (real time) log
-- counters as deltas since the last report:
--   A-Life's own counters, collected here (they belong to no feature), and
--   each feature's own via its `diag(delta, side)` provider.
--   side "ai": the machine running NPC AI (MP clients send theirs to the server)
--   side "world": the server (or single player)
-- Lines look like: [ALIFE-JIMMY] diag client=<user> rel_ownership_lost=3 stalls=12 ...

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local Diagnostics = { last = {}, nextAtMs = nil, peeking = false,
    -- Combat watch: NPCs A-Life says are fighting that haven't moved in a while.
    combat = {}, combatStuck = 0, stuckIntents = {}, nextSampleMs = 0,
    sampleMs = 2000, stuckMs = 10000, stuckTiles = 1.0 }
J.Diagnostics = Diagnostics

-- Delta of a monotonically increasing counter; A-Life resets some on configure.
-- While peeking (status panel), return the running total and leave the baseline alone.
local function delta(key, value)
    value = tonumber(value) or 0
    if Diagnostics.peeking then return value end
    local previous = Diagnostics.last[key]
    Diagnostics.last[key] = value
    if previous == nil or value < previous then return value end
    return value - previous
end
Diagnostics.delta = delta

local function format(fields)
    local keys = {}
    for key in pairs(fields) do keys[#keys + 1] = key end
    table.sort(keys)
    local parts = {}
    for _, key in ipairs(keys) do parts[#parts + 1] = key .. "=" .. tostring(fields[key]) end
    return table.concat(parts, " ")
end

local function addFeatureFields(fields, side)
    J.eachFeature(function(def)
        if type(def.diag) ~= "function" then return end
        local ok, extra = pcall(def.diag, delta, side)
        if ok and type(extra) == "table" then
            for key, value in pairs(extra) do fields[key] = value end
        end
    end)
end

local function shellOf(uid)
    local executor = ProjectALife and ProjectALife.Executor
    local entry = executor and type(executor.executed) == "table" and executor.executed[uid]
    if type(entry) == "table" and entry.shell ~= nil then return entry.shell end
    local talk = ProjectALife and ProjectALife.Talk
    if talk and type(talk.shellFor) == "function" then
        local ok, shell = pcall(talk.shellFor, uid)
        if ok then return shell end
    end
    return nil
end

-- Every sampleMs: for each NPC in combat on this machine, count it stuck once
-- per episode if it moved less than stuckTiles over stuckMs.
function Diagnostics.sampleCombat(now)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local states = decisions and type(decisions.states) == "table" and decisions.states or {}
    local seen = {}
    for uid, state in pairs(states) do
        if type(state) == "table" and state.kind == "combat" then
            seen[uid] = true
            local shell = shellOf(uid)
            local okX, x = J.call(shell, "getX")
            local okY, y = J.call(shell, "getY")
            if okX and okY then
                local watch = Diagnostics.combat[uid]
                if watch == nil then
                    Diagnostics.combat[uid] = { x = x, y = y, atMs = now }
                else
                    local dx, dy = x - watch.x, y - watch.y
                    if dx * dx + dy * dy >= Diagnostics.stuckTiles * Diagnostics.stuckTiles then
                        watch.x, watch.y, watch.atMs, watch.flagged = x, y, now, nil
                    elseif not watch.flagged and now - watch.atMs >= Diagnostics.stuckMs then
                        watch.flagged = true
                        Diagnostics.combatStuck = Diagnostics.combatStuck + 1
                        local intent = tostring(state.intent or "?")
                        Diagnostics.stuckIntents[intent] = (Diagnostics.stuckIntents[intent] or 0) + 1
                    end
                end
            end
        end
    end
    for uid in pairs(Diagnostics.combat) do if not seen[uid] then Diagnostics.combat[uid] = nil end end
end

-- What this machine's AI did since the last report.
function Diagnostics.collectAI()
    local fields = {}
    local executor = ProjectALife and ProjectALife.Executor
    if type(executor) == "table" and type(executor.metrics) == "table" then
        local m = executor.metrics
        fields.owned = type(executor.order) == "table" and #executor.order or 0
        fields.adopted = delta("adopted", m.adopted)
        fields.released = delta("released", m.released)
        for reason, count in pairs(type(m.releaseReasons) == "table" and m.releaseReasons or {}) do
            local d = delta("release." .. reason, count)
            if d > 0 then fields["rel_" .. tostring(reason)] = d end
        end
        fields.faults = delta("faults", m.faults)
    end
    local movement = ProjectALife and ProjectALife.Movement
    if type(movement) == "table" and type(movement.metrics) == "table" then
        local m = movement.metrics
        fields.moves = delta("moves", m.requested)
        fields.stalls = delta("stalls", m.stalls)
        fields.unreachable = delta("unreachable", m.unreachableFailures)
        fields.traversal_fail = delta("traversal_fail", m.traversalFailures)
        fields.flooded = delta("flooded", m.flooded)
    end
    local inCombat = 0
    for _ in pairs(Diagnostics.combat) do inCombat = inCombat + 1 end
    fields.combat_npcs = inCombat
    fields.combat_stuck = delta("combat_stuck", Diagnostics.combatStuck)
    for intent, n in pairs(Diagnostics.stuckIntents) do
        local d = delta("stuck_intent." .. intent, n)
        if d > 0 then fields["stuck_" .. intent] = d end
    end
    local combat = ProjectALife and ProjectALife.Combat
    if type(combat) == "table" and type(combat.metrics) == "table" then
        fields.combat_unstuck = delta("combat_unstuck", combat.metrics.unstuck)
    end
    addFeatureFields(fields, "ai")
    return fields
end

-- World state, from the server (or single player).
function Diagnostics.collectWorld()
    local fields = {}
    local ledger = ProjectALife and ProjectALife.SquadLedger
    if ledger and type(ledger.count) == "function" then
        local ok, count = pcall(ledger.count)
        if ok then fields.squads = count end
    end
    local outposts = ProjectALife and ProjectALife.OutpostRegistry
    if outposts and type(outposts.count) == "function" then
        local ok, count = pcall(outposts.count)
        if ok then fields.outposts = count end
    end
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors and type(actors.each) == "function" then
        local active, dormant = 0, 0
        pcall(actors.each, function(record)
            if record.lifecycle == "active" or record.lifecycle == "spawning" then active = active + 1
            elseif record.lifecycle == "dormant" then dormant = dormant + 1 end
        end)
        fields.npcs_active, fields.npcs_dormant = active, dormant
    end
    local pressure = ProjectALife and ProjectALife.WorldPressure
    if pressure and type(pressure.metrics) == "table" then
        fields.crowded_refusals = delta("crowded", pressure.metrics.crowded)
    end
    local render = ProjectALife and ProjectALife.RenderProtocol
    if render and type(render.metrics) == "table" then
        fields.squads_rendered = delta("rendered", render.metrics.rendered)
        fields.squads_released = delta("render_released", render.metrics.released)
    end
    local persistence = ProjectALife and ProjectALife.Persistence
    if persistence and type(persistence.metrics) == "table" then
        fields.saved_actors = persistence.metrics.retainedActors
        fields.session_actors = persistence.metrics.sessionActors
    end
    addFeatureFields(fields, "world")
    return fields
end

-- Totals for the status panel, without disturbing the periodic deltas.
function Diagnostics.peekWorld()
    Diagnostics.peeking = true
    local ok, fields = pcall(Diagnostics.collectWorld)
    Diagnostics.peeking = false
    return ok and fields or {}
end

function Diagnostics.report()
    if J.isMultiplayerClient() then
        if type(sendClientCommand) == "function" then
            sendClientCommand(J.MODULE, "diag", Diagnostics.collectAI())
        end
        return
    end
    if type(isServer) == "function" and isServer() then
        J.log("diag world " .. format(Diagnostics.collectWorld()))
    else
        local fields = Diagnostics.collectWorld()
        for key, value in pairs(Diagnostics.collectAI()) do fields[key] = value end
        J.log("diag sp " .. format(fields))
    end
end

J.command("diag", function(player, args)
    if type(args) ~= "table" then return end
    J.log("diag client=" .. tostring(J.username(player) or "?") .. " " .. format(args))
end)

local function onTick()
    if J.opt("Diagnostics_Enabled", false) ~= true then return end
    local t = J.nowMs()
    if t >= Diagnostics.nextSampleMs then
        Diagnostics.nextSampleMs = t + Diagnostics.sampleMs
        pcall(Diagnostics.sampleCombat, t)
    end
    local interval = math.max(1, tonumber(J.opt("Diagnostics_IntervalMinutes", 5)) or 5) * 60000
    if Diagnostics.nextAtMs == nil then Diagnostics.nextAtMs = t + interval return end
    if t < Diagnostics.nextAtMs then return end
    Diagnostics.nextAtMs = t + interval
    local ok, err = pcall(Diagnostics.report)
    if not ok then J.log("diag failed: " .. tostring(err)) end
end

if Events ~= nil and Events.OnTick then Events.OnTick.Add(onTick) end

return Diagnostics
