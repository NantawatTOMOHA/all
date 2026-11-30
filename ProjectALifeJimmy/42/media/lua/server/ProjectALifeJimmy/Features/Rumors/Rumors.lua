-- Rumors: once a faction hears about something you did (a witness got home - Standing's
-- "standingReported"), the story spreads to the other factions over the next 6-30 game hours, and each
-- reacts by how it feels about the victim's faction (A-Life's faction-to-faction relations):
--   friends    friendly or allied to the victim: 25 percent of the points, same sign (harm costs, help earns)
--   enemies    hostile to the victim: 10 percent the other way ("the enemy of my enemy")
--   others     neutral or careful: not their business; players' own factions don't gossip
--   kind       for harm, scaled by the hearing faction's kind (care): raiders and gangs barely care, law and
--              military most, civilians and families in between (on top of Standing's own rates)
--   hostile    harm to people who were against you at the time (Standing's againstHostile) angers nobody;
--              their enemies may still approve
--   distorted  15 percent exaggerated (double), 15 percent played down (half), 10 percent never
--              arrives, 8 percent pinned on someone else (another player the world knows; in
--              single player it's simply lost)
--   capped     at 15 points a day per faction, either way
-- Only deeds worth 3+ points travel, and a rumor never starts another. What a faction only heard is kept
-- apart by the Standing service: it fades, and can't make a faction hostile (careful at worst).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

-- The ModData key keeps the old spelling (Rumours) so saves carry over.
local U = { KEY = "ProjectALifeJimmy.Rumours", minPoints = 3, share = { friendly = 0.25, allied = 0.25, hostile = -0.10 },
    delayHours = { 6, 30 }, dailyCap = 15,
    care = { law = 1, military = 1, elite = 1, rescue = 0.75, family = 0.6, civilian = 0.6, worker = 0.6,
        raider = 0.25, gang = 0.25, club = 0.25, crime = 0.25, prison = 0.25, other = 0.6 },   -- harm only, by hearing bloc
    distort = { { "exaggerated", 15, 2 }, { "played down", 15, 0.5 }, { "lost", 10, 0 }, { "misplaced", 8, 1 } },
    metrics = { started = 0, delivered = 0, lost = 0, misplaced = 0 } }
J.Rumors = U

function U.data()
    local d = ModData ~= nil and ModData.getOrCreate(U.KEY) or (U.memory or {})
    U.memory = d
    d.queue = type(d.queue) == "table" and d.queue or {}
    d.today = type(d.today) == "table" and d.today or {}
    return d
end

local function roll(n)
    if type(ZombRand) == "function" then
        local ok, v = pcall(ZombRand, n)
        if ok and tonumber(v) then return v end
    end
    return math.random(0, n - 1)
end

-- Every A-Life faction id with its bloc (civilian, raider, military...).
function U.factions()
    local catalog = ProjectALife and ProjectALife.Catalog
    local out, seen = {}, {}
    local sources = {}   -- (not a literal list: a nil first entry would stop ipairs)
    if catalog and type(catalog.network) == "table" and type(catalog.network.factions) == "table" then sources[#sources + 1] = catalog.network.factions end
    if catalog and type(catalog.current) == "table" and type(catalog.current.factions) == "table" then sources[#sources + 1] = catalog.current.factions end
    for _, source in ipairs(sources) do
        for id, f in pairs(type(source) == "table" and source or {}) do
            if not seen[id] then
                seen[id] = true
                local relations = type(f) == "table" and type(f.relations) == "table" and f.relations or {}
                out[#out + 1] = { id = id, bloc = relations.bloc, record = f }
            end
        end
    end
    table.sort(out, function(a, b) return tostring(a.id) < tostring(b.id) end)
    return out
end

-- Someone else the world knows (for a rumor pinned on the wrong person), or nil.
function U.someoneElse(key)
    local service = J.StandingService
    local players = service and type(service.data) == "function" and service.data().players or {}
    local others = {}
    for other in pairs(players) do
        if other ~= key then others[#others + 1] = other end
    end
    table.sort(others)
    if #others == 0 then return nil end
    return others[roll(#others) + 1]
end

-- How a rumor turns out: name, multiplier (from a roll of 0-99).
function U.twist(r)
    local total = 0
    for _, d in ipairs(U.distort) do
        total = total + d[2]
        if r < total then return d[1], d[3] end
    end
    return "as it happened", 1
end

-- How faction `from` feels about faction `to` (A-Life's relation layers): allied .. hostile, or nil.
function U.feeling(from, to)
    local layers = ProjectALife and ProjectALife.RelationLayers
    if layers == nil or type(layers.towardFaction) ~= "function" or type(from) ~= "table" or type(to) ~= "table" then return nil end
    local ok, word = pcall(layers.towardFaction, from, to)
    return ok and word or nil
end

-- The share of a deed's points the hearing faction f takes, given how it feels about the victim.
function U.shareFor(f, victim, points, againstHostile)
    local share = U.share[tostring(U.feeling(f.record, victim and victim.record))] or 0
    if points < 0 then
        if share > 0 and againstHostile then return 0 end   -- their friends had it coming
        share = share * (U.care[tostring(f.bloc)] or U.care.other)
    end
    return share
end

-- A deed was reported to its faction: queue the rumors.
function U.spread(event, rolls)
    if not J.enabled("rumors") or type(event) ~= "table" or event.rumor then return 0 end
    local points = tonumber(event.points) or 0
    if math.abs(points) < U.minPoints or event.key == nil or event.factionId == nil then return 0 end
    local victim
    local all = U.factions()
    for _, f in ipairs(all) do if f.id == event.factionId then victim = f end end
    if victim == nil then return 0 end
    local queue, hours, n = U.data().queue, J.worldHours(), 0
    for i, f in ipairs(all) do
        if f.id ~= event.factionId and string.sub(tostring(f.id), 1, 6) ~= "jimmy_" then
            local share = U.shareFor(f, victim, points, event.againstHostile)
            local twist, mult = U.twist(rolls and rolls[i] or roll(100))
            local key = event.key
            if twist == "misplaced" then key = U.someoneElse(event.key) end
            local amount = points * share * mult
            if share == 0 then
                -- not their business
            elseif twist == "lost" or key == nil then
                U.metrics.lost = U.metrics.lost + 1
            elseif math.abs(amount) >= 1 then
                local delay = U.delayHours[1] + roll(U.delayHours[2] - U.delayHours[1] + 1)
                queue[#queue + 1] = { key = key, factionId = f.id, points = amount, kind = tostring(event.kind), twist = twist,
                    from = event.factionId, dueHours = hours + delay }
                if twist == "misplaced" then U.metrics.misplaced = U.metrics.misplaced + 1 end
                n = n + 1
            end
        end
    end
    U.metrics.started = U.metrics.started + n
    return n
end

-- Deliver the rumors that are due (up to the daily cap per faction).
function U.tick(hours)
    if not J.enabled("rumors") then return 0 end
    local d = U.data()
    local day = math.floor(hours / 24)
    if d.day ~= day then d.day, d.today = day, {} end
    local keep, n = {}, 0
    for _, item in ipairs(d.queue) do
        if hours >= (tonumber(item.dueHours) or 0) then
            local tally = item.key .. "|" .. item.factionId
            local used = tonumber(d.today[tally]) or 0
            local room = U.dailyCap - math.abs(used)
            local points = math.max(-room, math.min(room, item.points))
            if math.abs(points) >= 1 then
                d.today[tally] = used + points
                J.emit("standingDeed", { key = item.key, factionId = item.factionId, points = points, rumor = true,
                    kind = string.format("rumor from %s: %s (%s)", tostring(item.from), item.kind, item.twist) })
                U.metrics.delivered = U.metrics.delivered + 1
                n = n + 1
            end
        else
            keep[#keep + 1] = item
        end
    end
    d.queue = keep
    return n
end

J.on("standingReported", function(event) U.spread(event) end)
-- A player's standing was reset: rumors about them on the way never arrive, and today's cap starts over.
function U.forget(key)
    local d = U.data()
    local keep = {}
    for _, item in ipairs(d.queue) do if item.key ~= key then keep[#keep + 1] = item end end
    d.queue = keep
    local prefix = tostring(key) .. "|"
    local today = {}
    for tally, used in pairs(d.today) do
        if string.sub(tally, 1, #prefix) ~= prefix then today[tally] = used end
    end
    d.today = today
end

J.on("standingReset", function(event) if type(event) == "table" then U.forget(event.key) end end)

J.feature{
    -- The sandbox option keeps the old spelling (Rumours) so saves and server settings carry over.
    id = "rumors", option = "Rumours_Enabled", default = false,
    diag = function(delta, side)
        if side ~= "world" then return nil end
        return { rumors_started = delta("rumors_started", U.metrics.started), rumors_delivered = delta("rumors_delivered", U.metrics.delivered),
            rumors_waiting = #U.data().queue }
    end,
}

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.isAuthority() then return end
        local ok, err = pcall(U.tick, J.worldHours())
        if not ok then J.log("rumors failed: " .. tostring(err)) end
    end)
end

return U
