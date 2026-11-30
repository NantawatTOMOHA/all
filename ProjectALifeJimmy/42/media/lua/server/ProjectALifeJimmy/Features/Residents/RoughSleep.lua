-- Sleeping rough (beds a comfort: J.bedRule "comfort"): a resident at home known to have no bed (jimmyResident.rough:
-- BedAssign.lua found no free place for them in loaded quarters) thinks a little less of the base's people each game day
-- it lasts. One whose bed isn't known yet (their quarters not loaded since they came) is left alone. Once a game day
-- (server, single player), A-Life's per-person opinion (NpcOpinion.adjust) of each of the base's people online is set to
-- a target that falls RS.daily a day (RS.target): A-Life's own drift toward their baseline (NpcOpinion.decay, points a
-- day, worked out when the opinion is read, never past the baseline) moves it back between our writes, so the target
-- goes on from the last one we wrote (data.roughTarget) while the opinion is what that drift made of it, and from the
-- reading when anything else changed it (a gift, a hit). Above the baseline, where the drift already falls faster, nothing
-- is added. It stops at RS.floor (-20, inside "Unsure of
-- you"), above A-Life's refusals (deals and information below -25, dearer prices at -30) and far above the "Hates you"
-- bound below which Residents/Hated.lua sends someone away: sleeping rough alone never makes anyone leave, refuse a trade
-- or keep news back. A day with none of the base's people online waits (as Hated does), and someone out on a mission isn't
-- sleeping at home. Under "needed" and "ignored" nothing happens.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local RS = { daily = 2, floor = -20, why = "They have no bed of their own here.", metrics = { nudged = 0, waited = 0 } }
R.roughSleep = RS

local function on()
    return J.enabled("residents") and J.isAuthority() and J.bedRule() == "comfort"
end

function RS.data()
    local data = ModData.getOrCreate("ProjectALifeJimmy.Residents")
    data.roughDay = type(data.roughDay) == "table" and data.roughDay or {}   -- uid -> the game day their opinion last went down
    return data.roughDay
end

-- A-Life's per-person opinion where it runs, is on and can be changed, or nil.
function RS.opinion()
    local o = ProjectALife and ProjectALife.NpcOpinion
    if type(o) ~= "table" or type(o.valueOf) ~= "function" or type(o.adjust) ~= "function" then return nil end
    if type(o.enabled) == "function" then
        local ok, yes = pcall(o.enabled)
        if not ok or yes ~= true then return nil end
    end
    return o
end

-- What A-Life reads at hours for an opinion v written at hour at, drifting toward base by decay points a day and never
-- past it (as NpcOpinion.drift does). Pure.
function RS.drifted(v, at, hours, base, decay)
    local step = math.max(0, tonumber(decay) or 0) * math.max(0, (hours - at) / 24)
    if v > base then return math.max(base, v - step) elseif v < base then return math.min(base, v + step) end
    return v
end

-- Today's opinion to write: RS.daily under where it went on from (the last target, last = { v, at }, when the reading
-- value is what A-Life's drift made of it, within a point: its rounding; else the reading), never under RS.floor and
-- never above the reading (above the baseline the drift alone may fall faster). nil when the reading is at or under the
-- floor, or nothing is to be taken off. Pure.
function RS.target(value, base, decay, hours, last)
    value = tonumber(value) or 0
    if value <= RS.floor then return nil end
    base = tonumber(base) or value
    local from = value
    if type(last) == "table" and tonumber(last.v) and tonumber(last.at)
            and math.abs(RS.drifted(last.v, last.at, hours, base, decay) - value) < 1 then from = last.v end
    local target = math.min(value, math.max(RS.floor, from - RS.daily))
    if target >= value then return nil end
    return target
end

function RS.targets()
    local data = ModData.getOrCreate("ProjectALifeJimmy.Residents")
    data.roughTarget = type(data.roughTarget) == "table" and data.roughTarget or {}   -- uid -> player key -> { v, at }
    return data.roughTarget
end

local function keyOf(o, player)
    if type(o.keyOf) == "function" then
        local ok, key = pcall(o.keyOf, player)
        if ok and key ~= nil then return tostring(key) end
    end
    return tostring(J.playerKey(player) or J.username(player) or player)
end

local function players()
    local H = R.hated
    if H ~= nil and type(H.players) == "function" then return H.players() end
    return {}
end

-- One look (every game hour; acts once a game day per resident). Returns how many residents' opinions went down.
function RS.tick(hours)
    if not on() then return 0 end
    local o = RS.opinion()
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if o == nil or actors == nil or type(actors.each) ~= "function" then return 0 end
    hours = tonumber(hours) or J.worldHours()
    local day, done, list, online = math.floor(hours / 24), RS.data(), {}, players()
    local decay = 0
    if type(o.decay) == "function" then
        local ok, d = pcall(o.decay)
        decay = ok and tonumber(d) or 0
    end
    pcall(actors.each, function(record)
        local resident = R.residentOf(record)
        if resident ~= nil and record.uid ~= nil and record.lifecycle ~= "dead" then list[#list + 1] = { record = record, resident = resident } end
        return false
    end)
    local n, living = 0, {}
    for _, item in ipairs(list) do living[tostring(item.record.uid)] = true end
    local stale, targets = {}, RS.targets()
    for uid in pairs(done) do if not living[uid] then stale[#stale + 1] = uid end end
    for uid in pairs(targets) do if not living[uid] then stale[#stale + 1] = uid end end
    for _, uid in ipairs(stale) do done[uid], targets[uid] = nil, nil end
    for _, item in ipairs(list) do
        local record, resident, uid = item.record, item.resident, tostring(item.record.uid)
        local away = type(record.memory) == "table" and record.memory.jimmyMission ~= nil
        if resident.rough ~= true then   -- (a bed of their own, or not known yet: neither counts)
            done[uid], targets[uid] = nil, nil
        elseif not away and done[uid] ~= day then
            local asked = false
            for _, player in ipairs(online) do
                if R.isMember(resident.baseId, player) then
                    asked = true
                    local ok, value, _, base = pcall(o.valueOf, record, player)
                    local key = keyOf(o, player)
                    targets[uid] = targets[uid] or {}
                    local target = ok and RS.target(value, base, decay, hours, targets[uid][key]) or nil
                    if target ~= nil and pcall(o.adjust, record, player, target - value, RS.why) then
                        targets[uid][key] = { v = target, at = hours }
                    end
                end
            end
            if asked then
                done[uid] = day
                n = n + 1
                RS.metrics.nudged = RS.metrics.nudged + 1
            else
                RS.metrics.waited = RS.metrics.waited + 1
            end
        end
    end
    return n
end

if Events ~= nil and Events.EveryHours then
    Events.EveryHours.Add(function()
        local ok, err = pcall(RS.tick)
        if not ok then J.log("residents: sleeping rough check failed: " .. tostring(err)) end
    end)
end

return RS
