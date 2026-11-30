-- Zombie bites: what a bite means for an NPC, on top of A-Life's own infection and turning.
--   A-Life infects bitten NPCs (ShellSimulation.infect, from its Mortality / Transmission settings) and turns them
--   (Health.turning, Lifecycle). Its own crowd limit (8 biters at once) stands; ZombieBites_BiteGap sets how long each
--   zombie waits before biting the same NPC again.
--   Hover tag: "Bitten" on infected NPCs (NpcTags). Medical Check moodles as it takes hold: Unwell, Feverish, Delirious,
--     Zombified; feverish ones aim worse, delirious ones can't sprint. All read A-Life's turn time (J.infectionOf).
--   A-Life's Combat_Wounds off switches its Health off, and its turning with it, while its bites still infect: there the
--     death at the turn is ours (Z.sync); the body getting up stays A-Life's.
--   An infection of ours from an old save (memory.jimmyInfection) is handed to A-Life's turning (Z.handOver, and the
--     server's record sweep), so it still ends the way it would have.
-- HordeRelations is client Lua: the bite gap lives on player machines (and single player), never on a dedicated server.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/AimFactors"
local J = ProjectALifeJimmy

local Z = { graceMs = 30000, seenAt = {}, turned = {}, originals = nil, metrics = { turned = 0 } }
J.ZombieBites = Z

local function enabled() return J.enabled("zombie_bites") end

local function dedicatedServer()
    return type(isServer) == "function" and isServer() and not (type(isClient) == "function" and isClient())
end

-- Our field straight, or from the old relay copy (J.relayCopy) on a record not cleaned yet.
function Z.field(memory, key)
    if type(memory) ~= "table" then return nil end
    if memory[key] ~= nil then return memory[key] end
    local relay = J.relayCopy(memory) or nil
    return relay and relay[key] or nil
end

function Z.infection(memory) return J.infectionOf(memory) end

-- A-Life's gap between one zombie's bites, from the sandbox (and put back when switched off).
function Z.applyCrowd()
    local horde = ProjectALife and ProjectALife.HordeRelations
    local settings = horde and type(horde.settings) == "table" and horde.settings or nil
    if settings == nil then return false end
    if Z.originals == nil then Z.originals = { damageCooldownMs = settings.damageCooldownMs } end
    if enabled() then
        settings.damageCooldownMs = math.floor(1000 * math.max(0.5, tonumber(J.opt("ZombieBites_BiteGap", 3.5)) or 3.5))
    else
        settings.damageCooldownMs = Z.originals.damageCooldownMs
    end
    return true
end

local function shellOf(uid)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    return type(binding) == "table" and binding.shell or nil
end

-- Kill a shell the way A-Life's own bites do (its death handling takes it from there).
function Z.kill(shell)
    local sim = ProjectALife and ProjectALife.ShellSimulation
    if sim ~= nil and type(sim.setHealth) == "function" then pcall(sim.setHealth, shell, 0) end
    return pcall(function() shell:Kill(nil) end)
end

-- What killed them, told to the server before the kill (Services/Deaths.lua's "bite"): A-Life would put it down to
-- zombies, or to whoever hit them last, and the News would say so.
local function sendCause(uid, cause, clear)
    local args = { uid = uid, cause = cause, clear = clear }
    if J.isMultiplayerClient() then
        local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
        if player ~= nil and type(sendClientCommand) == "function" then sendClientCommand(player, J.MODULE, "npcDeathCause", args) end
    elseif J.commands.npcDeathCause then
        J.commands.npcDeathCause(nil, args)
    end
end

-- The one line a death at the turn of ours logs: who, their base, since when infected and when the turn was due, and
-- that it's this rule (A-Life's own turning is off with its NPC wounds).
function Z.deathLine(uid, record, infection, hours)
    local memory = type(record) == "table" and record.memory or nil
    local resident = type(memory) == "table" and memory.jimmyResident or nil
    if resident == nil then
        local relay = J.relayCopy(memory) or nil
        resident = relay and relay.jimmyResident or nil
    end
    local baseId = type(resident) == "table" and resident.baseId or nil
    local B = J.BaseAreas
    local base = baseId ~= nil and B ~= nil and type(B.base) == "function" and B.base(baseId) or nil
    local at, turn = tonumber(infection.atHours), tonumber(infection.turnAtHours)
    return string.format("zombie bites: %s (%s) died of a bite infection at world hour %.1f: infected since hour %s, turn due at hour %s;"
        .. " killed by our bite rule because A-Life's NPC wounds (Combat_Wounds) are off, which stops A-Life's own turning",
        J.nameOf(record, tostring(uid)), base and ("base " .. tostring(base.name or baseId)) or (baseId and ("base " .. tostring(baseId)) or "no base"),
        tonumber(hours) or 0, at and string.format("%.1f", at) or "?", turn and string.format("%.1f", turn) or "?")
end

-- An infection the body carries (A-Life's own ProjectALifeTurnAtHours, ShellSimulation.infect's) where the record has
-- none yet: A-Life writes the record's copy from the body later, and the death at the turn mustn't wait for it.
function Z.bodyInfection(data)
    local turnAt = type(data) == "table" and tonumber(data.ProjectALifeTurnAtHours) or nil
    if turnAt == nil then return nil end
    return J.infectionOf({ infectedTurnAtHours = turnAt })
end

-- The machine running the NPC: an infection of ours (memory.jimmyInfection, from before) put on the body
-- the way ShellSimulation.infect does (ProjectALifeTurnAtHours, read by Health.turning), unless A-Life infected it already.
function Z.handOver(data, infection)
    if type(data) ~= "table" or type(infection) ~= "table" or infection.alife or infection.test or data.ProjectALifeTurnAtHours ~= nil then
        return false   -- (test: the self-test's stand-in, never handed to A-Life's turning)
    end
    local turnAt = tonumber(infection.turnAtHours)
    if turnAt == nil then return false end
    data.ProjectALifeTurnAtHours, data.ProjectALifeInfectedBy = turnAt, "bite"
    Z.metrics.handedOver = (Z.metrics.handedOver or 0) + 1
    return true
end

-- For each NPC this machine runs: infected ones whose time has come die, once they've been
-- loaded for graceMs (so nobody drops dead the instant they appear). A-Life turns them itself (Health.turning), unless
-- its Combat_Wounds is off: Health.tick, and its turning with it, stops while its bites still infect, so the death at the
-- turn is ours again there. The body getting up stays 1.4's (Lifecycle reads ProjectALifeTurnAtHours / infectedTurnAtHours).
function Z.sync(now, hours)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil then return 0 end
    now, hours = now or J.nowMs(), hours or J.worldHours()
    local died, live = 0, {}
    for _, uid in ipairs(J.aiUids()) do
        live[uid] = true
        Z.seenAt[uid] = Z.seenAt[uid] or now
        local record = actors.read(uid)
        local shellNow = record and shellOf(uid) or nil
        local _, data = J.call(shellNow, "getModData")
        local infection = record and (Z.infection(record.memory) or Z.bodyInfection(data))
        if infection and type(data) == "table" then
            local aim, cap = Z.effects(Z.progress(infection, hours))
            J.AimFactors.set(data, "infection", aim)
            if cap ~= nil and (tonumber(data.ProjectALifeEndurance) or 100) > cap then data.ProjectALifeEndurance = cap end
            Z.handOver(data, infection)
        end
        if infection and not Z.turned[uid] and not J.alifeWoundsOn() and hours >= (tonumber(infection.turnAtHours) or math.huge)
                and now - Z.seenAt[uid] >= Z.graceMs then
            local shell = shellOf(uid)
            if shell ~= nil and J.has(shell, "Kill") then
                pcall(sendCause, uid, "bite")   -- (before the kill: the death reaches A-Life's attribution at once)
                if not Z.kill(shell) then
                    pcall(sendCause, uid, "bite", true)   -- (no death after all: the cause mustn't hang on, sparing a real killer)
                else
                    Z.turned[uid] = true
                    Z.metrics.turned = Z.metrics.turned + 1
                    died = died + 1
                    local okLine, line = pcall(Z.deathLine, uid, record, infection, hours)
                    J.log(okLine and line or ("zombie bites: " .. tostring(uid) .. " died of a bite infection (A-Life's NPC wounds off)"))
                end
            end
        end
    end
    for uid in pairs(Z.seenAt) do if not live[uid] then Z.seenAt[uid] = nil end end
    return died
end

-- How far along the infection is, 0-1 (nil: not infected).
function Z.progress(infection, hours)
    if type(infection) ~= "table" then return nil end
    local at, turn = tonumber(infection.atHours) or 0, tonumber(infection.turnAtHours) or 0
    if turn <= at then return 1 end
    return math.max(0, math.min(1, ((hours or J.worldHours()) - at) / (turn - at)))
end

Z.stages = { { 0.9, "Zombified", "Mood_Zombified", "IGUI_ALJ_Moodle_Zombified" }, { 0.6, "Delirious", "Mood_Ill", "IGUI_ALJ_Moodle_Delirious" },
    { 0.3, "Feverish", "Mood_Ill", "IGUI_ALJ_Moodle_Feverish" }, { 0, "Unwell", "Mood_Nauseous", "IGUI_ALJ_Moodle_Unwell" } }
function Z.stage(p)
    if p == nil then return nil end
    for _, s in ipairs(Z.stages) do if p >= s[1] then return s end end
    return nil
end

-- What the infection does: aim factor, endurance cap.
function Z.stagesOn() return J.opt("ZombieBites_Stages", true) == true end

function Z.effects(p)
    if p == nil or p < 0.3 or not Z.stagesOn() then return 1, nil end
    if p < 0.6 then return 0.9, nil end
    return 0.75, 20
end

J.moodleProviders = J.moodleProviders or {}
table.insert(J.moodleProviders, function(record)
    if not enabled() or not Z.stagesOn() or type(record) ~= "table" then return {} end
    local s = Z.stage(Z.progress(Z.infection(record.memory)))
    if s == nil then return {} end
    return { { icon = s[3], name = J.t(s[4]), bad = true } }
end)

-- Hover tag: "Bitten" on anyone infected.
Z.tagColor = { 0.85, 0.3, 0.3 }
function Z.tagLine(record)
    if not enabled() or type(record) ~= "table" then return nil end
    if Z.infection(record.memory) == nil then return nil end
    return { text = J.t("IGUI_ALJ_ZombieBites_Tag"), color = Z.tagColor }
end
J.tagLines = J.tagLines or {}
table.insert(J.tagLines, Z.tagLine)

-- A-Life infected someone (ShellSimulation.infect, on the machine running them): the server is told, once a session per
-- NPC, so a base's news can say a resident was bitten (npcInfected; Server.lua checks it in MP).
Z.toldInfected = {}
function Z.onInfected(shell)
    local _, data = J.call(shell, "getModData")
    local uid = type(data) == "table" and data.ProjectALifeUID or nil
    if type(uid) ~= "string" or Z.toldInfected[uid] then return false end
    Z.toldInfected[uid] = true
    if J.isMultiplayerClient() then
        local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
        if player ~= nil and type(sendClientCommand) == "function" then sendClientCommand(player, J.MODULE, "npcInfected", { uid = uid }) end
    else
        J.emit("npcInfected", { uid = uid })
    end
    return true
end

J.feature{
    id = "zombie_bites", option = "ZombieBites_Enabled", default = true,
    diag = function(delta, side)
        if side == "ai" then return { npc_turned = delta("npc_turned", Z.metrics.turned) } end
        return nil
    end,
    install = function()
        J.wrap("zombie_bites", "ProjectALife.ShellSimulation", "infect", function(original)
            return function(shell, ...)
                local infected = original(shell, ...)
                if infected == true and enabled() then pcall(Z.onInfected, shell) end
                return infected
            end
        end)
    end,
}

Z.nextSyncMs = 0
if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function()
        if dedicatedServer() then return end
        local now = J.nowMs()
        if now < Z.nextSyncMs then return end
        Z.nextSyncMs = now + 1000
        pcall(Z.applyCrowd)
        if enabled() then pcall(Z.sync, now) end
    end)
end

return Z
