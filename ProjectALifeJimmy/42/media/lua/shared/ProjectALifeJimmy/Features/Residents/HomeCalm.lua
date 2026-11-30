-- At home, at ease (shared, A-Life 1.4.5: on the machine running the NPC). Residents at their own base behave like people
-- at home, not a squad in hostile ground. "At home" (H.atHome): a resident (memory.jimmyResident) standing inside their
-- base's bounds (memory.jimmySite, SafeBase's C.inBase), not on a mission (jimmyMission) and not under a player's order
-- (jimmyOrder: following or waiting for someone) - or, with no job (jimmyJob) either, up to C.belongTiles outside them
-- (C.belongs). "Settled" adds: no base alarm and no lead from it (R.alarmed, R.alarmLead). Sandbox Residents_HomeCalm (on by default) switches all of this; off, A-Life decides as everywhere else.
--   * No sneaking. A-Life 1.4.5 has a stealth-conduct NPC sneak whenever its combat phase is idle, target or not
--     (Stealth.stanceActive, asked every frame by AIFence for the ALifeSneak variable and ProjectALifeSneakActive), and
--     its caution rolls quiet sneaking legs for anyone (Caution.sneakRoll). For a resident at a safe base (SafeBase's
--     C.quiet: settled, no threat held or remembered) both answer no while the phase is idle - the roll's own boosts for
--     zombies near or a noise heard included; in a fight (approach, cover) or with a threat held, A-Life's answer stands.
--   * No hunting a lost zombie outside the fence. A-Life remembers where a target it held went out of sight
--     (Perception.lastKnown, 12 s, 25 s for a player) and walks there to look (DecisionLoop's last-known search, ahead of
--     every routine after the decision modules). At home with no muster point from the alarm (an alarm without one
--     counts as settled here), a zombie's lead (not one shared by the crew or the alarm) outside their base's bounds is dropped (cleared as A-Life clears an expired one), and a guard on their post
--     (jimmyTargetHold) drops a zombie's lead farther than postLeashTiles from the post. A person's lead (a player, an NPC:
--     someone who shot at them and ducked) is never touched: everything that reads lastKnownFor (aim, pursuit, sitting and
--     sleeping back down, SafeBase) keeps the threat in mind.
--   * No chasing every noise or clue. A-Life asks its courtesy check (ModuleTalkPresence.refusesLead) for every noise
--     mark it would walk to (Investigation.destinationFor: the decision loop's own walk, the investigate module and the
--     interruption of a walk) and every clue zone (Clues.selectZone; its room sweep through refusesSweep). Settled at
--     home: clue zones and room sweeps are refused (their own base is what the clues point at); a noise of their own side
--     (C.ownNoise), or one outside the base, is refused; a guard on their post goes to none, except a crewmate's call for
--     help (a contact mark) within postLeashTiles of the post. A contact mark is never refused to anyone else. A running
--     generator's noise (SafeBase's C.machineNoise) is refused to every resident, settled or not, and isn't gunfire for
--     the first days' panic (FirstDays.noteMark), for anyone.
--   * No first-days panic at a safe base. A-Life's outbreak panic asks FirstDays.moduleOn for each NPC before all of it:
--     the idle hold after a loud noise, hiding, the startle that refuses a lead, panic chatter, and the flight on seeing a
--     zombie (FirstDays.sees through eligible). With no threat held (no engagement, no attacker, no lead: asked fresh, not
--     from the cache) at a safe base (C.quiet) it says no; the moment they hold a threat it's A-Life's again. Zombie fear,
--     panic at first contact with a person, fear of a gun and crowd pressure all need something real and are left alone.
-- Numbers and why in docs/tuning.md ("At home, at ease").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local H = R.homeCalm or {}
R.homeCalm = H
H.postLeashTiles = 6   -- a guard on their post follows a zombie's lead or a crewmate's call this close to the post, no farther
H.metrics = H.metrics or { stance = 0, sneakRolls = 0, leads = 0, marks = 0, clues = 0, firstDays = 0, belonging = 0 }
H.logMs = 60000        -- the counts' log line (H.report): at most this often (real ms), only when one changed

function H.on() return J.enabled("residents") and J.opt("Residents_HomeCalm", true) == true end

local function memoryOf(record)
    return type(record) == "table" and type(record.memory) == "table" and record.memory or nil
end

-- Where they stand: their shell (given, or the one loaded here), else A-Life's last known position of the record.
function H.whereOf(record, shell)
    shell = shell or (type(record) == "table" and J.shellOf(record.uid)) or nil
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    if tonumber(x) ~= nil and tonumber(y) ~= nil then return tonumber(x), tonumber(y), shell end
    local px, py = J.xy(type(record) == "table" and record.worldPosition or nil)
    return px, py, shell
end

-- At home: a resident inside their base's bounds, not on a mission nor under a player's order; or, with no job either,
-- no more than C.belongTiles outside them (SafeBase's C.belongs: a fight or a chase pulled them past the fence, nothing
-- sent them). Judged by where they stand alone, one step out made every zombie's lead, noise and clue out there theirs
-- again, and the next step took them further.
function H.atHome(record, shell)
    local m = memoryOf(record)
    if m == nil or R.residentOf(record) == nil or m.jimmyMission ~= nil or type(m.jimmyOrder) == "table" then return false end
    if R.companionAway(record) then return false end   -- (with a player: out in the world, wherever they stand)
    local C = R.calm
    if C == nil or type(C.inBase) ~= "function" then return false end
    local x, y = H.whereOf(record, shell)
    if x == nil then return false end
    if C.inBase(m, x, y) == true then return true end
    if type(C.belongs) == "function" and C.belongs(m, x, y) then
        H.metrics.belonging = H.metrics.belonging + 1
        return true
    end
    return false
end

-- At home with no base alarm and no lead from it.
function H.settled(record, shell, hours)
    if R.alarmed(record, hours) or R.alarmLead(record, hours) ~= nil then return false end
    return H.atHome(record, shell)
end

-- Their guard post while they hold it (jimmyTargetHold, the target they hold), else nil.
function H.postOf(record)
    local m = memoryOf(record)
    local t = m and m.jimmyTargetHold == true and m.jimmyTarget or nil
    if type(t) ~= "table" or tonumber(t.x) == nil or tonumber(t.y) == nil then return nil end
    return t
end

local function within(post, x, y, tiles)
    return (tonumber(x) - post.x) ^ 2 + (tonumber(y) - post.y) ^ 2 <= tiles * tiles
end

-- SafeBase's answer (C.quiet: settled, no threat held or remembered), kept per resident for C.cacheMs in the cache it
-- shares with the room sweep.
-- The cheap reasons first (not active, not a resident, on a mission), before looking for their body.
function H.quiet(record, shell, now)
    local C = R.calm
    if C == nil or type(C.quiet) ~= "function" or type(record) ~= "table" or record.uid == nil then return false end
    now = tonumber(now) or J.nowMs()
    local hit = C.cache[record.uid]
    if hit ~= nil and now >= hit.atMs and now - hit.atMs < C.cacheMs then return hit.quiet end
    local m = memoryOf(record)
    if record.lifecycle ~= "active" or m == nil or R.residentOf(record) == nil or m.jimmyMission ~= nil then
        C.cache[record.uid] = { atMs = now, quiet = false }
        return false
    end
    local quiet = C.quiet(record, shell or J.shellOf(record.uid), now) == true
    C.cache[record.uid] = { atMs = now, quiet = quiet }
    return quiet
end

-- The same, from a shell's modData (A-Life's uid on it), for what A-Life asks with the shell's data only.
function H.quietData(data, shell, now)
    local uid = type(data) == "table" and data.ProjectALifeUID or nil
    if uid == nil then return false end
    local C = R.calm
    now = tonumber(now) or J.nowMs()
    local hit = C and C.cache[uid] or nil
    if hit ~= nil and now >= hit.atMs and now - hit.atMs < C.cacheMs then return hit.quiet end
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local record = actors and type(actors.read) == "function" and actors.read(uid) or nil
    if record == nil then return false end
    return H.quiet(record, shell, now)
end

local idlePhases = { idle = true, [""] = true, aborted = true }

-- Stealth.stanceActive for a resident at a safe base: no sneaking while the combat phase is idle.
function H.stance(original, data, ...)
    local active = original(data, ...)
    if active ~= true or type(data) ~= "table" or not H.on() then return active end
    if not idlePhases[tostring(data.ProjectALifeCombatPhase or "idle")] then return active end
    if not H.quietData(data, nil) then return active end
    H.metrics.stance = H.metrics.stance + 1
    return false
end

-- Caution.sneakRoll for a resident at a safe base: no quiet leg (A-Life's own "no": the wish cleared).
function H.sneakRoll(original, actor, shell, intent, options, now, ...)
    if H.on() and type(actor) == "table" and R.residentOf(actor) ~= nil and H.quiet(actor, shell, now) then
        local _, data = J.call(shell, "getModData")
        if type(data) == "table" then data.ProjectALifeSneakWant = nil end
        H.metrics.sneakRolls = H.metrics.sneakRolls + 1
        return false
    end
    return original(actor, shell, intent, options, now, ...)
end

-- Keep this last-known lead? (see the header) false: drop it.
function H.keepLead(record, lead, hours)
    if type(lead) ~= "table" or tonumber(lead.x) == nil or tonumber(lead.y) == nil then return true end
    if lead.kind ~= "zombie" or lead.shared == true then return true end
    -- (an alarm with no muster point - zombies at the base, or told to stay home - doesn't send them after a lost zombie
    -- past the fence either: only a muster point does)
    if R.alarmLead(record, hours) ~= nil or not H.atHome(record, nil) then return true end
    local m = memoryOf(record)
    if not R.calm.inBase(m, tonumber(lead.x), tonumber(lead.y)) then return false end
    local post = H.postOf(record)
    if post ~= nil and not within(post, lead.x, lead.y, H.postLeashTiles) then return false end
    return true
end

-- Perception.lastKnownFor for a resident: A-Life's lead, unless it's one to drop at home (then cleared, as A-Life clears
-- an expired one, and nil).
function H.lead(original, actor, now, ...)
    local lead = original(actor, now, ...)
    if lead == nil or type(actor) ~= "table" or not H.on() or R.residentOf(actor) == nil then return lead end
    local ok, keep = pcall(H.keepLead, actor, lead)
    if not ok or keep then return lead end
    local perception = ProjectALife and ProjectALife.Perception
    if perception ~= nil and type(perception.lastKnown) == "table" and perception.lastKnown[actor.uid] == lead then
        perception.lastKnown[actor.uid] = nil
    end
    H.metrics.leads = H.metrics.leads + 1
    return nil
end

-- Refuse this noise mark, clue zone or room sweep for them? (see the header)
function H.refuseLead(actor, shell, lead, now)
    if type(lead) ~= "table" or tonumber(lead.x) == nil or tonumber(lead.y) == nil then return false end
    if not H.settled(actor, shell) then return false end
    if lead.kind == nil or lead.kind == "sweep" then   -- (a clue zone has a key and a score, no kind)
        H.metrics.clues = H.metrics.clues + 1
        return true
    end
    local post, m = H.postOf(actor), memoryOf(actor)
    local refuse
    if lead.kind == "contact" then
        refuse = post ~= nil and not within(post, lead.x, lead.y, H.postLeashTiles)
    else
        local C = R.calm
        refuse = post ~= nil or not C.inBase(m, tonumber(lead.x), tonumber(lead.y))
            or C.ownNoise(actor, lead, tonumber(now) or J.nowMs()) == true
    end
    if refuse then H.metrics.marks = H.metrics.marks + 1 end
    return refuse
end

-- A running generator's noise (SafeBase's C.machineNoise) is nobody to go and look at, settled or not: under an alarm, a
-- lead or a player's order a resident walked to every pulse (each a fresh mark, so consuming one never stopped the next).
H.metrics.machines = H.metrics.machines or 0
function H.machineLead(lead)
    local C = R.calm
    if type(lead) ~= "table" or C == nil or type(C.machineNoise) ~= "function" or not C.machineNoise(lead) then return false end
    H.metrics.machines = H.metrics.machines + 1
    return true
end

-- FirstDays.noteMark for a running generator's pulse: no "gunfire" for the first days' panic, for anyone (A-Life notes
-- every noise of its minNoiseRadius, 20, or more as gunfire, and an outdoor generator's is 20 by default). Asked for
-- every world sound, so only when A-Life would note it at all.
function H.machinePanic(x, y, z, radius, kind, source)
    local C, first = R.calm, ProjectALife and ProjectALife.FirstDays
    if source ~= nil or C == nil or type(C.machineNoise) ~= "function" or (kind ~= nil and kind ~= "noise") then return false end
    local settings = type(first) == "table" and type(first.settings) == "table" and first.settings or nil
    if settings == nil or settings.enabled ~= true or (tonumber(radius) or 0) < (tonumber(settings.minNoiseRadius) or 0) then return false end
    return C.machineNoise({ kind = "noise", x = x, y = y, z = z })
end

-- Holding a threat now: an engagement, an attacker, or a lead (asked fresh: the cached no-threat answer can be a second
-- old, and FirstDays.sees asks the moment a zombie is picked).
function H.threatHeld(actor, now)
    local perception = ProjectALife and ProjectALife.Perception
    if perception == nil then return false end
    local uid = actor.uid
    if type(perception.engagements) == "table" and perception.engagements[uid] ~= nil then return true end
    if type(perception.attackers) == "table" and perception.attackers[uid] ~= nil then return true end
    if type(perception.lastKnownFor) == "function" then
        local ok, lead = pcall(perception.lastKnownFor, actor, tonumber(now) or J.nowMs())
        if ok and lead ~= nil then return true end
    end
    return false
end

-- FirstDays.moduleOn for a resident at a safe base holding no threat: off.
function H.firstDaysOff(actor)
    if not H.on() or type(actor) ~= "table" or R.residentOf(actor) == nil then return false end
    if H.threatHeld(actor) then return false end
    if not H.quiet(actor, nil) then return false end
    H.metrics.firstDays = H.metrics.firstDays + 1
    return true
end

-- Once a minute (real, from the residents' minute): what was answered for A-Life since the last line. Only when
-- something was. Returns true when it logged.
H.reportKeys = { "stance", "sneakRolls", "leads", "marks", "clues", "firstDays", "belonging" }
function H.report(now)
    now = tonumber(now) or J.nowMs()
    if now < (H.nextLogMs or 0) then return false end
    H.nextLogMs = now + H.logMs
    local last, d, any = H.lastLogged or {}, {}, false
    H.lastLogged = {}
    for _, k in ipairs(H.reportKeys) do
        local v = tonumber(H.metrics[k]) or 0
        d[k] = v - (tonumber(last[k]) or 0)
        H.lastLogged[k] = v
        if d[k] ~= 0 then any = true end
    end
    if not any then return false end
    J.log(string.format("residents: at home, at ease this minute - sneaking refused %d time(s) (%d quiet leg(s)), %d zombie lead(s) past the fence or a post dropped, %d noise(s) and %d clue(s) refused, %d first-days panic(s) held off; %d answer(s) counted someone just outside the fence as at home",
        d.stance, d.sneakRolls, d.leads, d.marks, d.clues, d.firstDays, d.belonging))
    return true
end

-- The wraps, each only where its A-Life table is loaded (server Lua: single player, the server, and an MP client once a
-- world starts): from the residents install and again each game minute, quietly until then (no "missing" status).
function H.install()
    local alife = ProjectALife
    if type(alife) ~= "table" then return end
    local function has(path, key)
        local owner = J.resolve(path)
        return type(owner) == "table" and type(owner[key]) == "function"
    end
    if has("ProjectALife.Stealth", "stanceActive") then
        J.wrap("residents", "ProjectALife.Stealth", "stanceActive", function(original)
            return function(data, ...)
                local ok, active = pcall(H.stance, original, data, ...)
                if ok then return active end
                return original(data, ...)
            end
        end)
    end
    if has("ProjectALife.Caution", "sneakRoll") then
        J.wrap("residents", "ProjectALife.Caution", "sneakRoll", function(original)
            return function(actor, shell, intent, options, now, ...)
                local ok, want = pcall(H.sneakRoll, original, actor, shell, intent, options, now, ...)
                if ok then return want end
                return original(actor, shell, intent, options, now, ...)
            end
        end)
    end
    if has("ProjectALife.Perception", "lastKnownFor") then
        J.wrap("residents", "ProjectALife.Perception", "lastKnownFor", function(original)
            return function(actor, now, ...)
                local ok, lead = pcall(H.lead, original, actor, now, ...)
                if ok then return lead end
                return original(actor, now, ...)
            end
        end)
    end
    if has("ProjectALife.ModuleTalkPresence", "refusesLead") then
        J.wrap("residents", "ProjectALife.ModuleTalkPresence", "refusesLead", function(original)
            return function(actor, shell, lead, now, ...)
                if type(actor) == "table" and R.residentOf(actor) ~= nil then
                    local okM, machine = pcall(H.machineLead, lead)
                    if okM and machine then return true end
                    if H.on() then
                        local ok, refuse = pcall(H.refuseLead, actor, shell, lead, now)
                        if ok and refuse then return true end
                    end
                end
                return original(actor, shell, lead, now, ...)
            end
        end)
    end
    if has("ProjectALife.FirstDays", "noteMark") then
        J.wrap("residents", "ProjectALife.FirstDays", "noteMark", function(original)
            return function(x, y, z, radius, kind, source, ...)
                local ok, machine = pcall(H.machinePanic, x, y, z, radius, kind, source)
                if ok and machine then return false end
                return original(x, y, z, radius, kind, source, ...)
            end
        end)
    end
    if has("ProjectALife.FirstDays", "moduleOn") then
        J.wrap("residents", "ProjectALife.FirstDays", "moduleOn", function(original)
            return function(actor, ...)
                local ok, off = pcall(H.firstDaysOff, actor)
                if ok and off then return false end
                return original(actor, ...)
            end
        end)
    end
end

return H
