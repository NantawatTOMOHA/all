-- Zombie bites (server): an old save's infections handed to A-Life, and A-Life's infections told for the news.
-- A-Life infects and turns NPCs itself. An infection an earlier version of ours wrote (memory.jimmyInfection) is given
-- A-Life's turn time once a session (S.handOver: memory.infectedTurnAtHours), so A-Life turns them when it comes.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/ZombieBites/ZombieBites"
local J = ProjectALifeJimmy
local Z = J.ZombieBites

local S = {}
Z.server = S

local function actors() return ProjectALife and ProjectALife.ActorRegistry end

-- Every infection of ours (an old save's) given A-Life's own turn time (memory.infectedTurnAtHours, which its Health.turning
-- and Lifecycle read), unless A-Life has one for them already. Once a session. Returns how many.
function S.handOver()
    local reg = actors()
    if reg == nil or type(reg.each) ~= "function" then return 0 end
    local due = {}
    pcall(reg.each, function(record)
        local m = type(record) == "table" and record.memory or nil
        if type(m) == "table" and type(m.jimmyInfection) == "table" and m.jimmyInfection.test ~= true and m.infectedTurnAtHours == nil
                and record.lifecycle ~= "dead" then
            due[#due + 1] = record.uid
        end
    end)
    local n = 0
    for _, uid in ipairs(due) do
        local record = reg.read(uid)
        local turnAt = record and type(record.memory) == "table" and type(record.memory.jimmyInfection) == "table"
            and tonumber(record.memory.jimmyInfection.turnAtHours) or nil
        if turnAt ~= nil then
            reg.update(uid, record.revision, function(x)
                if type(x.memory) == "table" and x.memory.infectedTurnAtHours == nil then x.memory.infectedTurnAtHours = turnAt end
            end)
            n = n + 1
        end
    end
    if n > 0 then J.log(string.format("zombie bites: A-Life turns bitten NPCs itself: %d infection(s) of ours from an old save handed to it", n)) end
    return n
end

-- A client says A-Life infected someone it runs: believed only for a record A-Life has an infection on, near that player.
S.nearTiles = 60
J.command("npcInfected", function(player, args)
    local uid = type(args) == "table" and args.uid or nil
    local reg = actors()
    local record = type(uid) == "string" and reg and reg.read(uid) or nil
    if record == nil or type(record.memory) ~= "table" or record.memory.infectedTurnAtHours == nil then return end
    local x, y = J.xy(record.worldPosition)
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    if x == nil or tonumber(px) == nil or (x - px) ^ 2 + (y - py) ^ 2 > S.nearTiles * S.nearTiles then return end
    J.emit("npcInfected", { uid = uid })
end)

function S.onTick()
    if S.handOverDone or not J.isAuthority() then return end
    local runtime = ProjectALife and ProjectALife.Runtime
    if type(runtime) == "table" and runtime.started ~= true then return end
    S.handOverDone = true
    pcall(S.handOver)
end
if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function() S.onTick() end)
end

return S
