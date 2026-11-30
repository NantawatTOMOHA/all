-- Admin spawns through A-Life's own spawner (DebugService.spawnEncounter), shared by the debug menu's Spawn recruits
-- (Residents/DebugRecruits.lua) and the release check's spawns (ReleaseCheckServer.lua): where people can go beside a
-- player, the ask itself, and how it went (A-Life's group outcome: it takes a request first and may refuse it a moment
-- later, so "asked" isn't "came"). Server, or single player. Every number is in docs/tuning.md ("Spawn recruits").

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local DS = J.DebugSpawn or {}
J.DebugSpawn = DS

DS.reach = 6     -- tiles: spots are looked for within this box round the player ...
DS.minGap = 2    -- ... at least this many steps from them (not on top of them) ...
DS.apart = 2     -- ... and this far from each other while there's room (then any free tile)

local function actors() return ProjectALife and ProjectALife.ActorRegistry end

-- Up to count tiles beside (x, y) on floor z where someone can stand and that can be walked to from there over open ground
-- (J.flood: 4-way steps between loaded squares someone can stand on, no shut door, window, fence or wall crossed, so never
-- inside a wall or behind one), nearest first, at least DS.minGap steps away and DS.apart from each other while there's
-- room. opts: reach, minGap, apart. { { x, y, z } } at tile centres: fewer, or none, when the open ground runs out.
function DS.tiles(x, y, z, count, opts)
    opts = opts or {}
    x, y = tonumber(x), tonumber(y)
    count = math.floor(tonumber(count) or 0)
    if x == nil or y == nil or count < 1 then return {} end
    local reach, minGap, apart = opts.reach or DS.reach, opts.minGap or DS.minGap, opts.apart or DS.apart
    local fx, fy, fz = math.floor(x), math.floor(y), math.floor(tonumber(z) or 0)
    local _, order = J.flood(fx, fy, fz, { x1 = fx - reach, y1 = fy - reach, x2 = fx + reach, y2 = fy + reach })
    local picked = {}
    for _, gap in ipairs({ apart, 1 }) do
        for _, t in ipairs(type(order) == "table" and order or {}) do
            if #picked >= count then break end
            local fits = t.d >= minGap
            for _, p in ipairs(picked) do
                if fits and math.max(math.abs(p.tx - t.x), math.abs(p.ty - t.y)) < gap then fits = false end
            end
            if fits then picked[#picked + 1] = { tx = t.x, ty = t.y } end
        end
    end
    local out = {}
    for i, p in ipairs(picked) do out[i] = { x = p.tx + 0.5, y = p.ty + 0.5, z = fz } end
    return out
end

-- Ask A-Life for a spawn: args as spawnEncounter takes them, with its admin flags allowed (as its own admin tools do).
-- Returns true, or false and why (A-Life's reason, or "no_spawner" without its DebugService).
function DS.ask(player, args)
    local service = ProjectALife and ProjectALife.DebugService
    if service == nil or type(service.spawnEncounter) ~= "function" then return false, "no_spawner" end
    local ok, accepted, reason = pcall(service.spawnEncounter, player, args, true)
    if not ok then return false, tostring(accepted) end
    if accepted ~= true then return false, tostring(reason or "refused") end
    return true
end

-- How the spawn asked for under requestId went, from A-Life's group outcome (DebugService.groupStatus): "waiting"; "done"
-- and the uids that are there (alive); or "failed" and why.
function DS.status(requestId)
    if requestId == nil then return "failed", "never asked" end
    local service = ProjectALife and ProjectALife.DebugService
    if service == nil or type(service.groupStatus) ~= "function" then return "failed", "no DebugService.groupStatus" end
    local ok, outcome = pcall(service.groupStatus, requestId)
    if not ok then return "failed", tostring(outcome) end
    if type(outcome) ~= "table" then return "failed", "A-Life lost the request" end
    if outcome.completed ~= true then return "waiting" end
    local uids, reg = {}, actors()
    for _, uid in ipairs(type(outcome.actorUids) == "table" and outcome.actorUids or {}) do
        local record = reg and reg.read(uid) or nil
        if record ~= nil and record.lifecycle == "active" then uids[#uids + 1] = uid end
    end
    if #uids == 0 then return "failed", tostring(outcome.reason or "nobody came") end
    return "done", uids
end

return DS
