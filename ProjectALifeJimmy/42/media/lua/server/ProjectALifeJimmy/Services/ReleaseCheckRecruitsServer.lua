-- Release check 0.8.1, the server's facts for Debug > Spawn recruits (server Residents/DebugRecruits.lua): "rc_debug_recruits"
-- answers the client's verdict (client Services/ReleaseCheckRecruits.lua) through the release check's question
-- (ReleaseCheckServer.lua S.answer looks it up in RCS.facts).
require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/ReleaseCheckServer"
local J = ProjectALifeJimmy
local RCS = J.ReleaseCheckServer

-- How your last Spawn recruits went: { asked (false before any), state ("waiting", "done", "failed", "gone"), count, base
-- (its name, nil for an allied group), baseId, recruited, why, tiles = { { x, y, stands } } (the spots picked: someone can
-- stand there now), people = { { name, here, admin (A-Life's admin table still on), saved (persistent and jimmyPersistent),
-- home (the base they live at, or nil), allied } } }.
function RCS.facts.rc_debug_recruits(player)
    local R = J.Residents
    local DR = R and R.debugRecruits or nil
    local key = J.playerKey(player)
    local last = DR and key and DR.last[key] or nil
    if type(last) ~= "table" then return { asked = false } end
    local out = { asked = true, state = last.state, count = last.asked, base = last.baseName, baseId = last.baseId,
        recruited = last.recruited, why = last.why, tiles = {}, people = {} }
    for _, t in ipairs(type(last.tiles) == "table" and last.tiles or {}) do
        out.tiles[#out.tiles + 1] = { x = math.floor(t.x), y = math.floor(t.y), stands = J.standable(t.x, t.y, t.z, true) }
    end
    local reg = ProjectALife and ProjectALife.ActorRegistry
    for _, uid in ipairs(type(last.uids) == "table" and last.uids or {}) do
        local record = reg and type(reg.read) == "function" and reg.read(uid) or nil
        local m = type(record) == "table" and type(record.memory) == "table" and record.memory or {}
        local res = record and R.residentOf(record) or nil
        out.people[#out.people + 1] = { name = record and J.nameOf(record, tostring(uid)) or tostring(uid),
            here = record ~= nil and record.lifecycle ~= "dead", admin = type(m.admin) == "table",
            saved = m.persistent == true and m.jimmyPersistent == true, home = type(res) == "table" and res.baseId or nil,
            allied = record ~= nil and R.isAlly(key, record) == true }
    end
    return out
end

return RCS
