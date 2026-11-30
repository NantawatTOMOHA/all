-- Hated (A-Life 1.4): a resident who has come to hate the base's people leaves instead of staying on.
--   Once a game hour (server, single player) each resident at home is asked what they think of the base's people online
--   (players R.isMember counts for the base), the average of A-Life's NpcOpinion.valueOf over them. Below the bound of its
--   worst label ("Hates you": NpcOpinion.labels[1]) an hour is counted (data.hatedFor[uid]); back above it, the count goes.
--   Only hours with someone of theirs online count: with nobody to ask it waits, neither counting nor ending, so a
--   server left running overnight doesn't send them off the moment someone logs in. After H.hours counted they leave the
--   way one sent away from the faction page does (R.leaveOnTheirOwn: no grudge, back to their old faction, gear by the
--   same rules), and the base's people online are told. Time enough for an admin's reset (Standing's Clear opinions) or a
--   gift to put it right. They go only when free to: not out on a mission, not on shift (a guard post, work, training, a
--   hand-over, a clean-up duty or an errand), not asleep and not on alert; until then the count keeps. The last resident
--   to leave takes the base's hidden A-Life site with them (R.cleanupEmpty expires it, as when the last one is sent
--   away); the base itself stays.
-- Sandbox Residents_LeaveWhenHated (default on).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local H = { hours = 6, metrics = { checked = 0, left = 0, waited = 0 } }
R.hated = H

local function on()
    return J.enabled("residents") and J.opt("Residents_LeaveWhenHated", true) == true and J.isAuthority()
end

function H.data()
    local data = ModData.getOrCreate("ProjectALifeJimmy.Residents")
    data.hated = nil   -- (the first version kept the world hour it began, which ran on while nobody was online)
    data.hatedFor = type(data.hatedFor) == "table" and data.hatedFor or {}   -- uid -> online hours of hate counted
    return data.hatedFor
end

-- Busy, so not leaving yet: out on a mission, on shift (Roster's kind now is a guard post, work or training: hand-overs
-- and covers count as guard), asleep (a live sleep block), on alert, on a clean-up duty or an errand.
function H.busy(record, baseId)
    local memory = type(record.memory) == "table" and record.memory or {}
    if memory.jimmyMission ~= nil or memory.jimmyAlert ~= nil then return true end
    local Sh, Ro, B = R.shifts, R.roster, J.BaseAreas
    if Sh ~= nil and type(Sh.asleep) == "function" then
        local ok, yes = pcall(Sh.asleep, record)
        if ok and yes then return true end
    end
    local base = B ~= nil and type(B.base) == "function" and B.base(baseId) or nil
    if base ~= nil and Ro ~= nil and type(Ro.kindNow) == "function" then
        local ok, kind = pcall(Ro.kindNow, record, base)
        if ok and (kind == "guard" or kind == "work" or kind == "train") then return true end
    end
    if type(R.onDuty) == "function" then
        local ok, yes = pcall(R.onDuty, record)
        if ok and yes then return true end
    end
    if type(R.onErrand) == "function" then
        local ok, yes = pcall(R.onErrand, record, baseId)
        if ok and yes then return true end
    end
    return false
end

-- A-Life's per-person opinion where it runs and is on, or nil.
function H.opinion()
    local o = ProjectALife and ProjectALife.NpcOpinion
    if type(o) ~= "table" or type(o.valueOf) ~= "function" or type(o.labels) ~= "table" or type(o.labels[1]) ~= "table" then return nil end
    if type(o.enabled) == "function" then
        local ok, yes = pcall(o.enabled)
        if not ok or yes ~= true then return nil end
    end
    return o
end

-- Players on this machine (single player) and online (server).
function H.players()
    local out, seen = {}, {}
    local function add(p) if p ~= nil and not seen[p] then seen[p] = true out[#out + 1] = p end end
    local online = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local _, size = J.call(online, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local _, p = J.call(online, "get", i)
        add(p)
    end
    if type(getSpecificPlayer) == "function" then
        for i = 0, 3 do
            local ok, p = pcall(getSpecificPlayer, i)
            if ok then add(p) end
        end
    end
    return out
end

-- What this resident thinks of the base's people online, on average; nil with none of them online.
function H.feeling(o, record, baseId, players)
    local sum, n = 0, 0
    for _, player in ipairs(players) do
        if R.isMember(baseId, player) then
            local ok, value = pcall(o.valueOf, record, player)
            if ok and tonumber(value) then sum, n = sum + tonumber(value), n + 1 end
        end
    end
    if n == 0 then return nil end
    return sum / n
end

-- Tell the base's people online that someone left.
local function tell(baseId, name, players)
    for _, player in ipairs(players) do
        if R.isMember(baseId, player) then J.notice(player, "IGUI_ALJ_Residents_LeftHated", name) end
    end
end

-- One hour's check. Returns how many left.
function H.tick()
    if not on() then return 0 end
    local o = H.opinion()
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if o == nil or actors == nil or type(actors.each) ~= "function" then return 0 end
    local bound = tonumber(o.labels[1][1]) or -71
    local hated, players, mine, going = H.data(), H.players(), {}, {}
    pcall(actors.each, function(record)
        local resident = R.residentOf(record)
        if resident ~= nil and record.lifecycle ~= "dead" and record.uid ~= nil then mine[#mine + 1] = { record, resident.baseId } end
        return false
    end)
    local living = {}
    for _, item in ipairs(mine) do
        local record, uid = item[1], tostring(item[1].uid)
        living[uid] = true
        H.metrics.checked = H.metrics.checked + 1
        local value = H.feeling(o, record, item[2], players)
        if value ~= nil then
            if value >= bound then
                hated[uid] = nil
            else
                hated[uid] = (tonumber(hated[uid]) or 0) + 1
                if hated[uid] >= H.hours then
                    if H.busy(record, item[2]) then H.metrics.waited = H.metrics.waited + 1 else going[#going + 1] = item end
                end
            end
        end
    end
    -- (someone no longer a resident, dead or gone from the registry starts again; someone away on a mission is still a
    -- resident and keeps their count)
    local stale = {}
    for uid in pairs(hated) do
        if not living[uid] then stale[#stale + 1] = uid end
    end
    for _, uid in ipairs(stale) do hated[uid] = nil end
    local n = 0
    for _, item in ipairs(going) do
        -- read again: someone who left before them this hour changed the base (and its records' revisions)
        local okR, record = true, item[1]
        if type(actors.read) == "function" then okR, record = pcall(actors.read, item[1].uid) end
        local resident = okR and R.residentOf(record) or nil
        if resident ~= nil and record.lifecycle ~= "dead" then
            local baseId = resident.baseId
            local name = J.nameOf(record, J.t("IGUI_ALJ_Common_Someone"))
            local ok, left = pcall(R.leaveOnTheirOwn, record, "hated")
            if ok and left then
                hated[tostring(record.uid)] = nil
                n = n + 1
                H.metrics.left = H.metrics.left + 1
                tell(baseId, name, players)
                J.log(string.format("residents: %s (%s) hated the base's people for %d+ hours and left", tostring(name), tostring(record.uid), H.hours))
            end
        end
    end
    return n
end

if Events ~= nil and Events.EveryHours then
    Events.EveryHours.Add(function()
        local ok, err = pcall(H.tick)
        if not ok then J.log("residents: hated check failed: " .. tostring(err)) end
    end)
end

return H
