require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Barks = {
    settings = { shellGapMs = 6000, groupGapMs = 2500, pruneMs = 30000 },
    lines = {
        fear_break = { "Nope, nope, I'm out", "He's got a gun, run!", "Not worth dying for", "Screw this!" },
        fear_surrender = { "Okay okay, don't shoot!", "I'm done, I'm done", "Hands up, look, hands up" },
        all_in_charge = { "Rush him, now!", "He won't get a shot off, go!", "Close the gap!", "Get in his face!" },
        melee_taunt = { "That all you got?", "Come on then", "Too slow", "Swing again, I dare you" },
        crew_fear_react = { "Get back here, coward!", "Don't you run on me!", "Hold it together!" },
        crew_charge_join = { "I'm with you!", "Go go go!", "Take him down!" },
    },
    shellAt = {},
    groupAt = {},
    pruneAtMs = 0,
    metrics = { said = 0, tree = 0, builtin = 0, muted = 0 },
}
ProjectALife.MeleeBarks = Barks

function Barks.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("melee_barks") == true
end

function Barks.roll(count)
    if count <= 1 then return 0 end
    if type(ZombRand) == "function" then return ZombRand(count) end
    return 0
end

function Barks.blocOf(actor)
    local id = type(actor) == "table" and actor.factionId or nil
    local catalog, rules = ProjectALife.Catalog, ProjectALife.FactionSpawnRules
    if id == nil or catalog == nil or rules == nil or type(catalog.faction) ~= "function" or type(rules.blocOf) ~= "function" then
        return nil
    end
    local ok, faction = pcall(catalog.faction, id)
    if not ok or type(faction) ~= "table" then return nil end
    local okBloc, bloc = pcall(rules.blocOf, faction)
    if okBloc and type(bloc) == "string" and bloc ~= "" then return bloc end
    return nil
end

function Barks.lineFor(bloc, key, roll)
    local trees = ProjectALife.TreeRegistry
    if trees ~= nil and type(trees.lineFor) == "function" then
        for _, which in ipairs({ bloc or "social", "social" }) do
            local ok, line = pcall(trees.lineFor, which, key, roll)
            if ok and type(line) == "string" and line ~= "" then
                Barks.metrics.tree = Barks.metrics.tree + 1
                return line
            end
        end
    end
    local list = Barks.lines[key]
    if type(list) ~= "table" or #list == 0 then return nil end
    Barks.metrics.builtin = Barks.metrics.builtin + 1
    return list[(math.floor(tonumber(roll) or 0) % #list) + 1]
end

function Barks.muted(uid, group, now)
    if now < (Barks.shellAt[uid] or -1e12) then return true end
    if group ~= nil and now < (Barks.groupAt[group] or -1e12) then return true end
    local perf = ProjectALife.PerfCombat
    if perf ~= nil and type(perf.skipChatter) == "function" and perf.skipChatter() == true then return true end
    return false
end

function Barks.prune(now)
    if now < Barks.pruneAtMs then return end
    Barks.pruneAtMs = now + Barks.settings.pruneMs
    for key, untilMs in pairs(Barks.shellAt) do if now >= untilMs then Barks.shellAt[key] = nil end end
    for key, untilMs in pairs(Barks.groupAt) do if now >= untilMs then Barks.groupAt[key] = nil end end
end

function Barks.say(actor, shell, key, player, now)
    if not Barks.on() or shell == nil or type(actor) ~= "table" then return nil end
    now = tonumber(now) or 0
    local uid = tostring(actor.uid or "")
    local memory = type(actor.memory) == "table" and actor.memory or {}
    local group = memory.groupId ~= nil and tostring(memory.groupId) or nil
    if Barks.muted(uid, group, now) then
        Barks.metrics.muted = Barks.metrics.muted + 1
        return nil
    end
    local list = Barks.lines[key]
    local count = type(list) == "table" and #list or 1
    local line = Barks.lineFor(Barks.blocOf(actor), key, Barks.roll(math.max(count, 4)))
    if line == nil then return nil end
    local speech = ProjectALife.Speech
    if speech == nil or type(speech.say) ~= "function" then return nil end
    local ok, said = pcall(speech.say, shell, line, { face = player, scope = "ambient" })
    if not ok or said ~= true then return nil end
    Barks.shellAt[uid] = now + Barks.settings.shellGapMs
    if group ~= nil then Barks.groupAt[group] = now + Barks.settings.groupGapMs end
    Barks.metrics.said = Barks.metrics.said + 1
    Barks.prune(now)
    return line
end

return Barks
