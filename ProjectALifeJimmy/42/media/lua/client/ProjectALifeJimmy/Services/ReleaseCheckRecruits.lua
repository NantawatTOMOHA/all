-- Release check 0.8.1: Debug > Spawn recruits (server Residents/DebugRecruits.lua). The step is in ReleaseChecks.lua's 0.8.1
-- block; here are its setup (RCSu.fns: the menu's own command, for your nearest base or an allied group), its test (RCA.checks,
-- reading the server's "rc_debug_recruits": server Services/ReleaseCheckRecruitsServer.lua) and its verdict (RCA.judge),
-- kept apart from the shared files. The menu's look, its words and the save and reload take a person's eyes.
require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/ReleaseChecks"
require "ProjectALifeJimmy/Services/ReleaseCheckSetups"
require "ProjectALifeJimmy/Services/ReleaseCheckAuto"
require "ProjectALifeJimmy/Services/Menu"
local J = ProjectALifeJimmy
local RC, RCSu, RCA = J.ReleaseChecks, J.ReleaseCheckSetups, J.ReleaseCheckAuto
local F, V, NS = RCSu.fns, RCA.judge, RC.NOT_SET_UP

RCSu.recruitCount = 2   -- "debug recruits": this many, so a test base with a few beds still has room by the Needed rule
RCSu.recruitMs = 90000  -- ... and they get this long (A-Life's spawn: Residents/DebugRecruits.lua DR.waitMs, and some)
RCSu.unstaged.IGUI_ALJ_RelCheck_RecruitsRefused = true

-- Debug recruits: the Spawn recruits command, for your nearest base within the setups' reach (else an allied group). Single
-- player: run here and waited for; multiplayer: sent (the server's notices say what happened).
function F.debug_recruits(player)
    local RCS = J.ReleaseCheckServer
    local base = RCS and type(RCS.baseFor) == "function" and RCS.baseFor(player, RCS.setupTiles) or nil
    local args = { count = RCSu.recruitCount, baseId = base and base.id or nil }
    if J.isMultiplayerClient() then
        J.Menu.run(player, "debugRecruits", args)
        return "IGUI_ALJ_RelCheck_SetupSent"
    end
    local R = J.Residents
    local DR = R and R.debugRecruits or nil
    if DR == nil then return "IGUI_ALJ_RelCheck_SetupFailed" end
    local n, why, extra = DR.start(player, args)
    if n == nil then
        local key, arg = DR.refusal(why, type(extra) == "table" and extra or nil, type(extra) ~= "table" and extra or nil)
        return "IGUI_ALJ_RelCheck_RecruitsRefused", J.keyed(key, arg)
    end
    local who = J.playerKey(player)
    return "IGUI_ALJ_RelCheck_SetupDone_Recruits", n, { timeoutMs = RCSu.recruitMs,
        untilFn = function() local last = DR.last[who] return type(last) == "table" and last.state ~= "waiting" end,
        doneFn = function()
            local last = DR.last[who] or {}
            if last.state ~= "done" then return "IGUI_ALJ_RelCheck_SpawnFailed", tostring(last.why or last.state) end
            return "IGUI_ALJ_RelCheck_SetupDone_RecruitsCame", last.spawned
        end }
end

RCA.checks.debug_recruits = { ask = { "rc_debug_recruits" } }

-- Spawned and recruited: your last Spawn recruits came, every spot picked is one someone can stand on, everyone is an
-- ordinary saved NPC (no admin table, persistent), and lives at the base picked (or, with none, is allied with you).
function V.debug_recruits(f, ctx)
    local s = f.s.rc_debug_recruits or {}
    if s.asked ~= true then return NS, "no Spawn recruits asked for yet" end
    if s.state == "gone" then return NS, "they came after you had gone" end
    if s.state == "waiting" then
        if ctx.final then return false, "still on their way" end
        return nil, "on their way"
    end
    if s.state == "failed" then return false, "they never came: " .. tostring(s.why) end
    local people = s.people or {}
    if #people == 0 then return false, "nobody came" end
    local blocked = {}
    for _, t in ipairs(s.tiles or {}) do if t.stands == false then blocked[#blocked + 1] = t.x .. "," .. t.y end end
    if #blocked > 0 then return false, "spots nobody can stand on: " .. table.concat(blocked, " ") end
    local wrong, waiting = {}, false
    for _, p in ipairs(people) do
        if not p.here then wrong[#wrong + 1] = p.name .. " gone"
        elseif p.admin or not p.saved then wrong[#wrong + 1] = p.name .. (p.admin and " still an admin spawn" or " not saved")
        elseif s.baseId ~= nil and p.home ~= s.baseId then
            if s.recruited == nil then wrong[#wrong + 1] = p.name .. " not moved in (" .. tostring(s.why) .. ")" else waiting = true end
        elseif s.baseId == nil and not p.allied then wrong[#wrong + 1] = p.name .. " not allied" end
    end
    if #wrong > 0 then return false, table.concat(wrong, ", ") end
    if waiting then
        if ctx.final then return false, "accepted but not living at " .. tostring(s.base) .. " yet" end
        return nil, "moving in"
    end
    local where = s.baseId ~= nil and ("moved into " .. tostring(s.base)) or "allied with you, no base"
    return true, string.format("%d came on standable spots, ordinary saved NPCs, %s", #people, where)
end

return RCA
