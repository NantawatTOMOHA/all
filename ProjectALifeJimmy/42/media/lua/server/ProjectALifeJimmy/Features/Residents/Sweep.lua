-- Residents sweep their base: zombies inside a base's areas (grounds and buildings) are
-- noticed, and up to R.sweep.maxResponders residents go and deal with them - the awake ones first, nearest first (a
-- guard as if guardTiles further off, so posts stay manned unless the guard is much nearer; a bleeding one as if
-- bleedingTiles further off), sleepers last and only when they're needed (W.mayWake): one zombie in the yard doesn't
-- get the whole house out of bed.
-- A responder goes after the nearest zombie in the base and keeps to it (the walking code gets them there; A-Life's
-- combat takes over once they see it). A zombie someone has been close to (nearTiles, their floor) for maxMs in all
-- without an end (out of reach: a locked room, a roof) is left be for retryMs; one on a base member (within
-- onMemberTiles of them, their floor, or within memberStickMs of it: a shove or a step back is still on you) only
-- after memberMaxMs, never with the others round it, and one left be that then gets onto a member is chased again
-- (once a retry window).
-- However far they stay, assignedMaxMs of being after it leaves it be too (nobody gets near: upstairs with the stairs
-- gone). The others are still answered. With nothing to chase for graceMs they go back to their posts; the alert ends
-- after clearMs with no zombies inside.
-- Everything runs on the server (or in single player).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local W = { maxResponders = 3, perZombie = 2, margin = 1, maxMs = 120000, retryMs = 600000, graceMs = 15000,
    clearMs = 60000, forgetMs = 300000, stepCapMs = 65000, slackMs = 1000, recycleTiles = 10, clusterTiles = 4, scanCap = 800,
    nearTiles = 12, onMemberTiles = 2, memberMaxMs = 600000, memberStickMs = 66000, assignedMaxMs = 300000, bleedingTiles = 100,
    guardTiles = 20, wakeTiles = 4, wakeCount = 3, logMs = 20000,
    alerts = {}, bases = {}, logged = {}, metrics = { alerts = 0, responders = 0, cleared = 0, gaveUp = 0 } }
R.sweep = W

local function actors() return ProjectALife and ProjectALife.ActorRegistry end

local function isNpc(z)
    local _, data = J.call(z, "getModData")
    return type(data) == "table" and data.ProjectALifeUID ~= nil
end

-- Every live zombie loaded here that isn't an NPC's body: { { x, y, obj }, ... } (the first W.scanCap of the cell's list).
-- One pass of the list; the base alarm reads it too (BaseAlarm.lua BA.zombiesNow).
function W.liveZombies()
    local out = {}
    local okCell, cell = pcall(getCell)
    local okList, list = J.call(okCell and cell or nil, "getZombieList")
    local _, size = J.call(okList and list or nil, "size")
    for i = 0, math.min(tonumber(size) or 0, W.scanCap) - 1 do
        local z = list:get(i)
        local _, dead = J.call(z, "isDead")
        if dead ~= true and not isNpc(z) then
            local okX, x = J.call(z, "getX")
            local okY, y = J.call(z, "getY")
            if okX and okY and tonumber(x) and tonumber(y) then out[#out + 1] = { x = x, y = y, obj = z } end
        end
    end
    return out
end

-- A zombie's floor (an entry of W.liveZombies; read once, only for the ones someone asks about: a getZ for each of the
-- 800 every minute would cost more than the rest of the pass).
function W.floorOfZombie(z)
    if z.z == nil then
        local _, floor = J.call(z.obj, "getZ")
        z.z = J.floorOf(floor)
    end
    return z.z
end

-- Live zombies inside each base with residents: baseId -> { {x, y}, ... }.
function W.zombiesInBases()
    local out = {}
    local B = J.BaseAreas
    for _, z in ipairs(W.liveZombies()) do
        local base = B.baseAt(z.x, z.y, W.margin)
        if base and base.siteId then
            out[base.id] = out[base.id] or {}
            table.insert(out[base.id], { x = z.x, y = z.y, z = W.floorOfZombie(z), obj = z.obj })
        end
    end
    return out
end

-- The base's members about (online players who may manage it; in single player, you): { {x, y, z} }.
function W.members(base)
    local out = {}
    for _, p in ipairs(R.playerObjects and R.playerObjects() or {}) do
        local ok, member = pcall(R.isMember, base.id, p)
        local _, x = J.call(p, "getX")
        local _, y = J.call(p, "getY")
        local _, z = J.call(p, "getZ")
        if ok and member and tonumber(x) and tonumber(y) then out[#out + 1] = { x = x, y = y, z = J.floorOf(z) } end
    end
    return out
end

-- On a member: within onMemberTiles of one, on their floor. By distance, not the zombie's target: a dedicated server
-- doesn't keep zombies' targets reliably.
function W.onMember(z, members)
    for _, m in ipairs(members or {}) do
        if (m.z or 0) == (z.z or 0) and (m.x - z.x) ^ 2 + (m.y - z.y) ^ 2 <= W.onMemberTiles ^ 2 then return true end
    end
    return false
end

-- Bleeding, read off the record (Injuries' wounds, which the server keeps): an open wound neither bandaged nor stitched,
-- from the last clotHours (every wound that clots has by then) or of a kind that never clots.
W.openKinds, W.neverClot, W.clotHours = { scratch = true, laceration = true, bite = true, deep = true, bullet = true }, { deep = true, bullet = true }, 1.5
function W.bleeding(record, hours)
    local body = type(record.memory) == "table" and record.memory.jimmyBody or nil
    hours = hours or J.worldHours()
    for _, i in ipairs(type(body) == "table" and type(body.injuries) == "table" and body.injuries or {}) do
        if W.openKinds[i.kind] and not i.bandaged and not i.stitched
                and (W.neverClot[i.kind] or hours < (tonumber(i.atHours) or 0) + W.clotHours) then return true end
    end
    return false
end

-- Worn out (R.spent: A-Life 1.4's endurance on the shell, where this machine has it): not sent, and one already after a
-- zombie stands down - unless a zombie is on one of the base's people (then everyone goes). Sent out again with no
-- endurance left after a long fight, a resident can't swing or run and dies to the next zombie.
function W.spent(record)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[record.uid] or nil
    local shell = type(binding) == "table" and binding.shell or nil
    return shell ~= nil and R.spent(shell) == true
end

-- A floor away counts as W.floorTiles tiles (the way round is by the stairs): a zombie right overhead isn't nearer
-- than one down the hall.
W.floorTiles = 10
local function nearest(list, x, y, floor)
    local best, bestD
    for _, z in ipairs(list) do
        local d = (z.x - x) ^ 2 + (z.y - y) ^ 2 + (((z.z or 0) - (floor or 0)) * W.floorTiles) ^ 2
        if bestD == nil or d < bestD then best, bestD = z, d end
    end
    return best, bestD
end

-- Send r (a record) after the zombie at z; remembers their post the first time. Already after that tile: left as is
-- (a rewrite every tick only churned the record's revision).
local function chase(record, z)
    local m0, tx, ty, tz = record.memory, math.floor(z.x), math.floor(z.y), z.z or 0
    local t = type(m0.jimmyTarget) == "table" and m0.jimmyTarget or nil
    if m0.jimmyAlert and t and t.x == tx and t.y == ty and (t.z or 0) == tz then return true end
    return actors().update(record.uid, record.revision, function(r)
        local m = r.memory
        if m.jimmyAlert == nil then
            m.jimmyPost = type(m.jimmyTarget) == "table" and { x = m.jimmyTarget.x, y = m.jimmyTarget.y, z = m.jimmyTarget.z or 0 } or nil
            m.jimmyPostHold = m.jimmyTargetHold
        end
        m.jimmyAlert = true
        m.jimmyTarget = { x = math.floor(z.x), y = math.floor(z.y), z = z.z or 0 }   -- (upstairs too)
        m.jimmyTargetHold = false
        m.holdPost = false
    end) ~= nil
end

-- Back to their post.
local function standDown(record)
    return actors().update(record.uid, record.revision, function(r)
        local m = r.memory
        if m.jimmyPost then m.jimmyTarget = m.jimmyPost end
        if m.jimmyPostHold ~= nil then m.jimmyTargetHold = m.jimmyPostHold end
        m.jimmyAlert, m.jimmyPost, m.jimmyPostHold = nil, nil, nil
    end) ~= nil
end

local function standDownAll(residents, st)
    local any = false
    for _, r in ipairs(residents) do if r.memory.jimmyAlert then standDown(r) any = true end end
    if st then for uid in pairs(st.assign) do st.assign[uid] = nil end end
    return any
end

-- One base's zombies (list of {x, y, z, obj}) this tick. State per base (W.bases[id]):
--   zombies  obj -> { x, y, z, seenMs, chasedMs, assignedMs, chasing, near, memberUntilMs }: how long someone has been
--            after each one.
--            chasedMs runs only while a responder after it is within nearTiles of it on its floor (being sent after one
--            and held up elsewhere - another fight, the way there - isn't trying: the 2026-09-28 full test gave up on
--            the zombie eating you 2 minutes after the alert while the responders fought outside the fence);
--            assignedMs while anyone is after it at all. Both only while it's in the base, and move at most stepCapMs
--            a tick (a pause doesn't count; a 24-hour day's minute is 60 s). Forgotten forgetMs after it was last seen.
--   gaveUp   obj -> { untilMs, x, y, z, onMember }: left be. One seen on another floor or more than recycleTiles away
--            counts again (moved within reach, or the game reused the zombie object for another), and so does one on a
--            member now that wasn't when it was left be (it got to you: the 10-minute rule starts afresh), once: one
--            chased again that's left be again counts as on a member (walking past one on the fence every minute or
--            two had it chased for ever, the give-up and the re-chase closer together than graceMs).
--   assign   uid -> obj: who's after which. A responder keeps their zombie while it's remembered (one stepping out of
--            the base for a moment isn't swapped for another and back); fewer are needed only after graceMs.
--   Responders spread out: each goes for the zombie with the fewest after it (then the nearest), so the clocks of a
--   group they can't reach run side by side; and when one is left be, so are the unreached ones within clusterTiles on
--   its floor (a crowd in a fenced corner or on the fence is one problem, not one zombie at a time for ever) - except
--   one on a member: it keeps its own 10 minutes.
-- W.alerts[id] = { since, responded, resting } while there are zombies inside; resting: nobody's after any (only ones
-- left be, or nobody free to go): routines don't wait for those.
function W.step(base, raw, residents, nowMs, members)
    local st = W.bases[base.id]
    if st == nil then st = { zombies = {}, gaveUp = {}, assign = {} } W.bases[base.id] = st end
    local dt = st.lastMs and math.max(0, math.min(nowMs - st.lastMs, W.stepCapMs)) or 0
    st.lastMs = nowMs
    for key, e in pairs(st.zombies) do
        if e.near then e.chasedMs = e.chasedMs + dt end
        if e.chasing then e.assignedMs = (e.assignedMs or 0) + dt end
        e.chasing, e.near = false, false
        if nowMs - e.seenMs > W.forgetMs then st.zombies[key] = nil end
    end
    for key, g in pairs(st.gaveUp) do if nowMs >= g.untilMs then st.gaveUp[key] = nil end end
    local targets, byKey, dropped = {}, {}, 0
    for _, z in ipairs(raw) do
        local key = z.obj or z
        local onMember = W.onMember(z, members)
        local g, again = st.gaveUp[key], false
        if g and (g.z ~= z.z or math.max(math.abs(z.x - g.x), math.abs(z.y - g.y)) > W.recycleTiles) then
            st.gaveUp[key], g = nil, nil
        elseif g and onMember and not g.onMember then
            st.gaveUp[key], g, again = nil, nil, true
        end
        if g == nil then
            local e = st.zombies[key]
            if e == nil then e = { chasedMs = 0, assignedMs = 0, again = again } st.zombies[key] = e end
            e.x, e.y, e.z, e.seenMs = z.x, z.y, z.z, nowMs
            -- on a member lately counts: in a fight it's 1 tile off one moment and 3 the next (a shove, a step back;
            -- memberStickMs covers the next tick at a 24-hour day, a minute a tick give or take a frame)
            if onMember then e.memberUntilMs = nowMs + W.memberStickMs elseif nowMs < (e.memberUntilMs or 0) then onMember = true end
            local limit = onMember and W.memberMaxMs or W.maxMs
            if e.chasedMs >= limit - W.slackMs   -- (a tick can land a frame short of a minute)
                    or (e.assignedMs or 0) >= math.max(limit, W.assignedMaxMs) - W.slackMs then
                st.gaveUp[key] = { untilMs = nowMs + W.retryMs, x = z.x, y = z.y, z = z.z, onMember = onMember or e.again }
                st.zombies[key] = nil
                dropped = dropped + 1
            else
                local t = { x = z.x, y = z.y, z = z.z, key = key, onMember = onMember }
                targets[#targets + 1] = t
                byKey[key] = t
            end
        end
    end
    if dropped > 0 then
        -- the unreached ones right by a zombie left be go with it (not one on a member: that one has its own 10 minutes)
        local keep = {}
        for _, t in ipairs(targets) do
            local near = false
            if not t.onMember then
                for _, g in pairs(st.gaveUp) do
                    if g.untilMs == nowMs + W.retryMs and g.z == t.z and math.max(math.abs(g.x - t.x), math.abs(g.y - t.y)) <= W.clusterTiles then near = true break end
                end
            end
            if near then
                st.gaveUp[t.key] = { untilMs = nowMs + W.retryMs, x = t.x, y = t.y, z = t.z }
                st.zombies[t.key] = nil
                byKey[t.key] = nil
                dropped = dropped + 1
            else
                keep[#keep + 1] = t
            end
        end
        targets = keep
        W.metrics.gaveUp = W.metrics.gaveUp + dropped
        J.log(string.format("residents: couldn't deal with %d zombie(s) in base %s '%s' (%d min near it, %d on one of the base's people, or %d after it; out of reach?); again in %d min",
            dropped, base.id, base.name, math.floor(W.maxMs / 60000), math.floor(W.memberMaxMs / 60000), math.floor(W.assignedMaxMs / 60000),
            math.floor(W.retryMs / 60000)))
    end
    local alert = W.alerts[base.id]
    if #targets == 0 then
        if alert == nil then standDownAll(residents, st) return end   -- (flags left from before)
        st.idleSince = st.idleSince or nowMs
        if nowMs - st.idleSince >= W.graceMs then
            standDownAll(residents, st)   -- (every tick: a stand-down that failed is tried again)
            alert.resting = true
        end
        if #raw == 0 and nowMs - st.idleSince >= W.clearMs then
            W.alerts[base.id] = nil
            if alert.responded then
                W.metrics.cleared = W.metrics.cleared + 1
                J.log(string.format("residents: base %s '%s' is clear again", base.id, base.name))
            end
        end
        return
    end
    st.idleSince = nil
    if alert == nil then
        alert = { since = nowMs }
        W.alerts[base.id] = alert
        W.metrics.alerts = W.metrics.alerts + 1
        J.log(string.format("residents: %d zombie(s) inside base %s '%s'", #targets, base.id, base.name))
    end
    alert.resting = false
    -- Who's on it now, and who could be: the awake first, nearest first (a guard guardTiles and a bleeding one
    -- bleedingTiles further off), sleepers after them and only those W.mayWake lets go; on screen, not on a mission or a job.
    local current, candidates, sleepers, hours = {}, {}, {}, J.worldHours()
    local onMember = false
    for _, t in ipairs(targets) do if t.onMember then onMember = true break end end
    for _, r in ipairs(residents) do
        local m = r.memory
        local free = r.lifecycle == "active" and m.jimmyMission == nil and m.jimmyJob == nil
            and (onMember or not W.spent(r))
        if m.jimmyAlert and free then
            current[#current + 1] = r
        elseif m.jimmyAlert then
            standDown(r)
            st.assign[r.uid] = nil
        elseif free then
            local x, y, floor = R.livePosition(r)
            if x then
                local _, d = nearest(targets, x, y, floor)
                d = math.sqrt(d) + (m.jimmyTargetHold == true and W.guardTiles or 0) + (W.bleeding(r, hours) and W.bleedingTiles or 0)
                local c = { record = r, d = d, x = x, y = y, floor = floor }
                local day = R.liveDay(r, hours)
                if day ~= nil and day.act == "sleep" then sleepers[#sleepers + 1] = c else candidates[#candidates + 1] = c end
            end
        end
    end
    local function byDistance(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return tostring(a.record.uid) < tostring(b.record.uid)
    end
    table.sort(candidates, byDistance)
    if #sleepers > 0 then
        local woken, nobodyAwake = {}, #current == 0 and #candidates == 0
        for _, c in ipairs(sleepers) do
            if W.mayWake(base, c, targets, nobodyAwake) then woken[#woken + 1] = c end
        end
        table.sort(woken, byDistance)
        for _, c in ipairs(woken) do candidates[#candidates + 1] = c end
    end
    local want = math.min(W.maxResponders, #targets * W.perZombie)
    local load = {}   -- zombie -> responders after it
    for _, r in ipairs(current) do
        local key = st.assign[r.uid]
        if key ~= nil and byKey[key] then load[key] = (load[key] or 0) + 1 end
    end
    local function unanswered()
        for _, t in ipairs(targets) do if (load[t.key] or 0) == 0 then return true end end
        return false
    end
    -- The zombie for someone at x, y: the fewest after it, then the nearest (a floor counts as floorTiles).
    local function pick(x, y, floor)
        local best, bestLoad, bestD
        for _, t in ipairs(targets) do
            local n = load[t.key] or 0
            local d = (t.x - x) ^ 2 + (t.y - y) ^ 2 + (((t.z or 0) - (floor or 0)) * W.floorTiles) ^ 2
            if best == nil or n < bestLoad or (n == bestLoad and d < bestD) then best, bestLoad, bestD = t, n, d end
        end
        return best
    end
    local active = #current
    local function drop(r)
        standDown(r)
        st.assign[r.uid] = nil
        active = active - 1
    end
    if active > want then
        st.overSince = st.overSince or nowMs
        if nowMs - st.overSince >= W.graceMs then
            -- fewer needed for a while: those whose zombie is gone first, then the farthest from theirs
            local rank = {}
            for _, r in ipairs(current) do
                local t = byKey[st.assign[r.uid]]
                local x, y = R.livePosition(r)
                rank[r.uid] = (t == nil or x == nil) and math.huge or (t.x - x) ^ 2 + (t.y - y) ^ 2
            end
            table.sort(current, function(a, b)
                if rank[a.uid] ~= rank[b.uid] then return rank[a.uid] < rank[b.uid] end
                return tostring(a.uid) < tostring(b.uid)
            end)
            for k = #current, want + 1, -1 do
                local key = st.assign[current[k].uid]
                if key ~= nil and load[key] then load[key] = load[key] - 1 end
                drop(current[k])
                current[k] = nil
            end
            st.overSince = nil
        end
    else
        st.overSince = nil
    end
    local sent = 0
    local function send(r, x, y, floor)
        local t = byKey[st.assign[r.uid]]
        if t == nil then
            local e = st.zombies[st.assign[r.uid]]
            -- theirs stepped out a moment: keep at it, unless another is left unanswered
            if e ~= nil and nowMs - e.seenMs < W.graceMs and not unanswered() then sent = sent + 1 return end
            if active > want then drop(r) return end   -- (fewer needed: the one whose zombie is gone goes back)
            if x == nil then x, y, floor = R.livePosition(r) end
            if x == nil then return end
            t = pick(x, y, floor)
            load[t.key] = (load[t.key] or 0) + 1
            W.note(r, t, x, y, floor, members, nowMs)
        end
        st.assign[r.uid] = t.key
        local e = st.zombies[t.key]
        e.chasing = true
        if x == nil then x, y, floor = R.livePosition(r) end
        if x ~= nil and (floor or 0) == (t.z or 0) and (t.x - x) ^ 2 + (t.y - y) ^ 2 <= W.nearTiles ^ 2 then e.near = true end
        sent = sent + 1
        if chase(r, t) then alert.responded = true end
    end
    for _, r in ipairs(current) do send(r) end
    for k = 1, math.min(#candidates, want - active) do
        local c = candidates[k]
        W.metrics.responders = W.metrics.responders + 1
        active = active + 1
        send(c.record, c.x, c.y, c.floor)
    end
    alert.resting = sent == 0   -- (nobody free to go: routines needn't wait)
end

-- May the sleeper c ({ record, x, y, floor }) be woken for these zombies (W.step's targets)? Only when they're needed:
-- nobody awake can go (nobodyAwake), one is on a base member, wakeCount or more are inside, or one is in the building
-- (or quarters room) they sleep in or within wakeTiles of them on their floor. One in the yard leaves them asleep.
function W.mayWake(base, c, targets, nobodyAwake)
    if nobodyAwake or #targets >= W.wakeCount then return true end
    local floor = c.floor or 0
    local rooms
    for _, t in ipairs(targets) do
        if t.onMember then return true end
        if (t.z or 0) == floor and (t.x - c.x) ^ 2 + (t.y - c.y) ^ 2 <= W.wakeTiles ^ 2 then return true end
        rooms = rooms or W.buildingsAround(base, c.x, c.y, floor)
        for _, a in ipairs(rooms) do
            if W.inArea(a, t.x, t.y, t.z) then return true end
        end
    end
    return false
end

-- Is (x, y, z) in the building area a (a quarters room: on its floor too)? By the tile, as BaseAreas.areaAt.
function W.inArea(a, x, y, z)
    x, y = math.floor(x), math.floor(y)
    if x < a.x1 or x > a.x2 or y < a.y1 or y > a.y2 then return false end
    return a.roomId == nil or math.floor(tonumber(a.z) or 0) == math.floor(tonumber(z) or 0)
end

-- The base's buildings (main, quarters, quarters rooms) someone at x, y on floor z is in.
function W.buildingsAround(base, x, y, z)
    local out, B = {}, J.BaseAreas
    for _, a in ipairs(B.areasOf(base.id)) do
        if B.isBuilding(a) and W.inArea(a, x, y, z) then out[#out + 1] = a end
    end
    return out
end

-- Log a new assignment: who goes after which zombie, how far, whether it's on a member (one line per resident per logMs).
function W.note(r, t, x, y, floor, members, now)
    if (W.logged[r.uid] or -math.huge) > now then return end
    W.logged[r.uid] = now + W.logMs
    local d = x and math.sqrt((t.x - x) ^ 2 + (t.y - y) ^ 2) or -1
    J.log(string.format("residents: sweep sends %s after the zombie at %d,%d,%d (%.0f tiles%s%s)", J.nameOf(r, tostring(r.uid)),
        math.floor(t.x), math.floor(t.y), t.z or 0, d, (floor or 0) ~= (t.z or 0) and ", another floor" or "",
        W.onMember(t, members) and ", on one of the base's people" or ""))
end

function W.tick(nowMs)
    local reg = actors()
    if reg == nil or type(reg.update) ~= "function" then return end
    local zombies = W.zombiesInBases()
    local bases = J.BaseAreas.data().bases
    for id in pairs(W.bases) do   -- a base gone, or without a crew for now: its alert and clocks go (and anyone chasing is called back)
        if bases[id] == nil or bases[id].siteId == nil then
            standDownAll(R.residents(id))
            W.bases[id], W.alerts[id] = nil, nil
        end
    end
    for _, base in pairs(bases) do
        -- (not those with a player as A-Life's companion: R.companionAway)
        if base.siteId ~= nil then W.step(base, zombies[base.id] or {}, R.notAway(R.residents(base.id)), nowMs, W.members(base)) end
    end
end

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.enabled("residents") or not J.isAuthority() then return end
        local ok, err = pcall(W.tick, J.nowMs())
        if not ok then J.log("residents sweep failed: " .. tostring(err)) end
    end)
end

return W
