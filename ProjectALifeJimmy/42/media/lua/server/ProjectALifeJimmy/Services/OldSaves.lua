-- Old saves: what earlier versions of this mod left in a world, for things A-Life now does itself, let go of.
--   Provoked grudges: our calm down (before A-Life had its own) noted each grudge A-Life's careful turn added to a group
--   (memory.jimmyProvoked[player key] = world hour) and took it back after its CalmDown_Hours (2 by default; a save that
--   still has the option keeps its value), unless the faction was naturally
--   hostile to that player. A-Life's own calm down knows nothing of those, so the ones still noted would last for good:
--   they are taken back here on the same terms, every ten minutes while any are left (the server, or single player).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local O = { provokedHours = 2, provokedDone = false, metrics = { calmed = 0 } }
J.OldSaves = O

local function actors() return ProjectALife and ProjectALife.ActorRegistry end

-- Naturally hostile: A-Life's own starting attitude of the faction toward this player (their profession counts).
function O.naturallyHostile(record, key)
    local rep = ProjectALife and ProjectALife.Reputation
    if rep == nil or type(rep.escalationBaseline) ~= "function" then return false end
    local ok, baseline = pcall(rep.escalationBaseline, record, key)
    return ok and baseline == "hostile"
end

-- The hours a noted grudge lasted: the save's old CalmDown_Hours where it still has one, else ours by default.
function O.hours()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALifeJimmy or nil
    local h = type(vars) == "table" and tonumber(vars.CalmDown_Hours) or nil
    return h ~= nil and math.max(0, h) or O.provokedHours
end

-- Take back the noted grudges whose time is up. Returns how many were let go, and how many records still carry a note.
function O.sweepProvoked(hours)
    local reg = actors()
    if reg == nil or type(reg.each) ~= "function" then return 0, 0 end
    hours = hours or J.worldHours()
    local due = {}
    pcall(reg.each, function(record)
        local m = type(record) == "table" and record.memory or nil
        if type(m) == "table" and type(m.jimmyProvoked) == "table" then due[#due + 1] = record.uid end
    end)
    local calmed, waiting, limit = 0, 0, O.hours()
    for _, uid in ipairs(due) do
        local record = reg.read(uid)
        local left, wrote = false, nil
        if record ~= nil then
            wrote = reg.update(uid, record.revision, function(x)
                left = false
                for key, at in pairs(x.memory.jimmyProvoked or {}) do
                    if O.naturallyHostile(record, key) then
                        x.memory.jimmyProvoked[key] = nil
                    elseif hours - (tonumber(at) or hours) >= limit then
                        if type(x.memory.hostileToPlayerKeys) == "table" then x.memory.hostileToPlayerKeys[key] = nil end
                        x.memory.jimmyProvoked[key] = nil
                        calmed = calmed + 1
                    else
                        left = true
                    end
                end
                if not left then x.memory.jimmyProvoked = nil end
            end)
        end
        -- (a write A-Life refused, its revision moved on: still waiting, looked at again next time)
        if left or (record ~= nil and wrote == nil) then waiting = waiting + 1 end
    end
    if calmed > 0 then J.log("old saves: " .. calmed .. " provoked grudge(s) noted by an earlier version let go") end
    O.metrics.calmed = O.metrics.calmed + calmed
    return calmed, waiting
end

-- Every ten minutes until a pass, once A-Life's world has started, finds nothing left to wait for.
function O.tick()
    if O.provokedDone or not J.isAuthority() then return end
    local runtime = ProjectALife and ProjectALife.Runtime
    if type(runtime) == "table" and runtime.started ~= true then return end
    local ok, _, waiting = pcall(O.sweepProvoked)
    if ok and waiting == 0 then O.provokedDone = true end
end

if Events ~= nil and Events.EveryTenMinutes then
    Events.EveryTenMinutes.Add(function() O.tick() end)
end

return O
