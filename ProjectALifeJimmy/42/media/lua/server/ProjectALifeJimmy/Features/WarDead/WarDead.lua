-- War dead: people killed in A-Life's off-screen squad fights leave bodies.
-- A-Life resolves fights between hostile off-screen squads (OfflineCombat.apply)
-- 110+ tiles from any player: the loser loses 1-2, the winner 0-1. We compare the
-- two rosters before and after, and queue each casualty (who, which faction,
-- where the fight was). Fights happen where squares usually aren't loaded, so a
-- body is placed later, when a player is 40-110 tiles away: loaded, unseen.
-- Bodies are placed already dead and dressed as that exact NPC (their profile and
-- identity), with a little blood. Unplaced dead are forgotten after 14 game days.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Corpses"
local J = ProjectALifeJimmy

local W = { KEY = "ProjectALifeJimmy.WarDead", ready = false, playerClear = 40, loadedRadius = 110,
    scatter = 5, maxPending = 60, forgetHours = 24 * 14,
    metrics = { died = 0, placed = 0, forgotten = 0 } }
J.WarDead = W

local function enabled() return W.ready and J.enabled("war_dead") end

function W.data()
    local data = ModData.getOrCreate(W.KEY)
    data.pending = type(data.pending) == "table" and data.pending or {}
    data.sequence = tonumber(data.sequence) or 0
    return data
end

local hash01 = J.hash01

-- Members of before that aren't in after (A-Life sheds from the end of the list).
function W.casualties(before, after)
    local lost = {}
    if type(before) ~= "table" then return lost end
    local remaining = type(after) == "table" and #(after.members or {}) or 0
    local members = before.members or {}
    for index = remaining + 1, #members do lost[#lost + 1] = members[index] end
    return lost
end

function W.record(squad, lost, outcome, hours)
    local data = W.data()
    for _, member in ipairs(lost) do
        data.sequence = data.sequence + 1
        local key = tostring(squad.id) .. ":" .. data.sequence
        local angle, reach = hash01(key .. ":a") * math.pi * 2, 1 + hash01(key .. ":r") * W.scatter
        data.pending[#data.pending + 1] = {
            x = math.floor((tonumber(outcome.x) or squad.x or 0) + math.cos(angle) * reach),
            y = math.floor((tonumber(outcome.y) or squad.y or 0) + math.sin(angle) * reach),
            factionId = squad.factionId, profileId = member.profileId,
            identitySeed = member.identitySeed or key, squadName = squad.name, hours = hours }
        W.metrics.died = W.metrics.died + 1
    end
    while #data.pending > W.maxPending do table.remove(data.pending, 1) W.metrics.forgotten = W.metrics.forgotten + 1 end
end

-- Other features report deaths too (sieges: at the outpost gate).
J.on("warDead", function(event)
    if not enabled() or type(event) ~= "table" or event.x == nil then return end
    W.record({ id = tostring(event.squadName or "siege"), name = event.squadName, factionId = event.factionId,
        x = event.x, y = event.y }, { { profileId = event.profileId, identitySeed = event.identitySeed } },
        { x = event.x, y = event.y }, tonumber(event.hours) or J.worldHours())
end)

local function playerPositions()
    local list = {}
    local players = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local okSize, size = J.call(players, "size")
    if okSize and size > 0 then
        for i = 0, size - 1 do list[#list + 1] = players:get(i) end
    elseif type(getSpecificPlayer) == "function" then
        for i = 0, 3 do local p = getSpecificPlayer(i); if p then list[#list + 1] = p end end
    end
    local result = {}
    for _, p in ipairs(list) do
        local okX, x = J.call(p, "getX")
        local okY, y = J.call(p, "getY")
        if okX and okY then result[#result + 1] = { x = x, y = y } end
    end
    return result
end

local function nearestPlayer(x, y, players)
    local best
    for _, p in ipairs(players) do
        local dx, dy = x - p.x, y - p.y
        local d = math.sqrt(dx * dx + dy * dy)
        if best == nil or d < best then best = d end
    end
    return best or math.huge
end

local function inBase(x, y)
    local policy = ProjectALife and ProjectALife.SpawnPolicy
    if policy == nil or type(policy.inPlayerBase) ~= "function" then return false end
    local ok, yes = pcall(policy.inPlayerBase, { x = x, y = y, z = 0 })
    return ok and yes == true
end

-- A free ground square at or near (x, y).
local function groundNear(x, y)
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return nil end
    for ring = 0, 3 do
        for dx = -ring, ring do
            for dy = -ring, ring do
                if math.max(math.abs(dx), math.abs(dy)) == ring then
                    local _, square = J.call(cell, "getGridSquare", x + dx, y + dy, 0)
                    local _, free = J.call(square, "isFree", false)
                    if square ~= nil and free == true then return square end
                end
            end
        end
    end
    return nil
end

-- Place one queued body now. Returns true when placed.
function W.place(dead)
    local corpses = J.CorpseService
    if inBase(dead.x, dead.y) then return true end   -- never in a player's base: just drop it
    local square = groundNear(dead.x, dead.y)
    if square == nil or corpses == nil then return false end
    local ok, body = corpses.plain(square, 8)
    if not ok or body == nil then return false end
    corpses.dress(body, dead.factionId, dead.identitySeed, dead.profileId)
    if type(addBloodSplat) == "function" then pcall(addBloodSplat, square, 6) end
    W.metrics.placed = W.metrics.placed + 1
    return true
end

function W.tick(hours)
    local data = W.data()
    if #data.pending == 0 then return end
    local players = playerPositions()
    local keep = {}
    for _, dead in ipairs(data.pending) do
        local placed = false
        if hours - (tonumber(dead.hours) or hours) > W.forgetHours then
            placed = true
            W.metrics.forgotten = W.metrics.forgotten + 1
        else
            local d = nearestPlayer(dead.x, dead.y, players)
            if d >= W.playerClear and d <= W.loadedRadius then placed = W.place(dead) end
        end
        if not placed then keep[#keep + 1] = dead end
    end
    data.pending = keep
end

J.feature{
    id = "war_dead", option = "WarDead_Enabled", default = true,
    diag = function(delta, side)
        if side ~= "world" then return nil end
        return { war_dead = delta("war_dead", W.metrics.died), war_dead_placed = delta("war_dead_placed", W.metrics.placed),
            war_dead_waiting = #W.data().pending }
    end,
    status = function(ctx)
        return { title = J.t("IGUI_ALJ_WarDead_Title"), adminOnly = true, order = 76, lines = {
            J.t("IGUI_ALJ_WarDead_Status", enabled() and J.t("IGUI_ALJ_Status_On") or J.t("IGUI_ALJ_Status_Off", "WarDead_Enabled"),
                W.metrics.died, W.metrics.placed, #W.data().pending) } }
    end,
    install = function()
        J.wrap("war_dead", "ProjectALife.OfflineCombat", "apply", function(original)
            return function(outcome, hours, ...)
                local ledger = ProjectALife.SquadLedger
                local before = {}
                if enabled() and type(outcome) == "table" and ledger and type(ledger.read) == "function" then
                    before.winner, before.loser = ledger.read(outcome.winner), ledger.read(outcome.loser)
                end
                local result = original(outcome, hours, ...)
                if before.winner ~= nil or before.loser ~= nil then
                    local ok, err = pcall(function()
                        for _, side in ipairs({ "winner", "loser" }) do
                            local squad = before[side]
                            if squad ~= nil then
                                local lost = W.casualties(squad, ledger.read(outcome[side]))
                                if #lost > 0 then W.record(squad, lost, outcome, tonumber(hours) or J.worldHours()) end
                            end
                        end
                    end)
                    if not ok then J.log("war dead failed: " .. tostring(err)) end
                end
                return result
            end
        end)
    end,
}

if Events ~= nil then
    if Events.OnInitGlobalModData then Events.OnInitGlobalModData.Add(function() W.ready = true end) end
    if Events.EveryTenMinutes then
        Events.EveryTenMinutes.Add(function()
            if not enabled() or not J.isAuthority() then return end
            local ok, err = pcall(W.tick, J.worldHours())
            if not ok then J.log("war dead tick failed: " .. tostring(err)) end
        end)
    end
end

return W
