require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Records/ALifeNpcLifeData"

ProjectALife = ProjectALife or {}

if ProjectALife.NpcChoice ~= nil then return ProjectALife.NpcChoice end

local Choice = {
    row = "npclife_choice",
    adapters = {},
    metrics = { asked = 0, acted = 0, errors = 0, verdicts = {}, acts = {} },
    cache = {},
    journal = {},
}
ProjectALife.NpcChoice = Choice

function Choice.on()
    return ProjectALife.Experiments.enabled(Choice.row) == true
end

function Choice.xy(shell)
    return shell:getX(), shell:getY()
end

function Choice.groupAround(actor, shell, now)
    if type(Choice.adapters.group) == "function" then return Choice.adapters.group(actor, shell, now) end
    local data = ProjectALife.NpcLifeData.choice
    local hit = Choice.cache[actor.uid]
    if hit ~= nil and now < hit.untilMs then return hit.count end
    local discretion = ProjectALife.Discretion
    if discretion == nil or type(discretion.countZombies) ~= "function" then return 0 end
    local ok, x, y = pcall(Choice.xy, shell)
    if not ok or type(x) ~= "number" then return 0 end
    local ok2, count = pcall(discretion.countZombies, x, y, shell)
    count = ok2 and tonumber(count) or 0
    Choice.cache[actor.uid] = { count = count, untilMs = now + data.cacheMs }
    return count
end

function Choice.verdict(facts, group)
    local data = ProjectALife.NpcLifeData.choice
    local escape = facts.canEscape == true
    local engaged = facts.targetAttacking == true or facts.immediateDanger == true
    if facts.inTerritory == true or facts.mission == "guard" or facts.mission == "rescue" or facts.mission == "combat" then
        return "hold", "defend_post"
    end
    if group >= data.lureGroup and escape and not engaged then return "lure", "crowd_goal_elsewhere" end
    if group >= data.kiteGroup and escape and not engaged and (facts.exhausted == true or facts.ammoLow == true) then
        return "kite", "crowd_no_stamina_or_ammo"
    end
    if group >= data.kiteGroup and facts.wounded == true then return "flee", "crowd_wounded" end
    return "attack", "default"
end

function Choice.run(actor, shell, threat, facts, choice, reason, now)
    local metrics = Choice.metrics
    metrics.asked = metrics.asked + 1
    local group = Choice.groupAround(actor, shell, now)
    local verdict, why = Choice.verdict(facts, group)
    metrics.verdicts[verdict] = (metrics.verdicts[verdict] or 0) + 1
    facts.npclifeVerdict, facts.npclifeGroup = verdict, group
    if verdict == "lure" or verdict == "kite" then
        metrics.acted = metrics.acted + 1
        metrics.acts[verdict] = (metrics.acts[verdict] or 0) + 1
        local journal = Choice.journal
        journal[#journal + 1] = tostring(math.floor(now / 1000)) .. "s " .. tostring(actor.uid) .. " " .. verdict .. " g=" .. tostring(group)
        while #journal > 20 do table.remove(journal, 1) end
        return "bypass", "npclife_" .. verdict
    end
    return choice, reason
end

function Choice.decide(actor, shell, threat, facts, choice, reason, now)
    if choice ~= "commit" or type(facts) ~= "table" or facts.targetKind ~= "zombie" or not Choice.on() then
        return choice, reason
    end
    local ok, newChoice, newReason = pcall(Choice.run, actor, shell, threat, facts, choice, reason, now)
    if ok and newChoice ~= nil then return newChoice, newReason end
    Choice.metrics.errors = Choice.metrics.errors + 1
    return choice, reason
end

function Choice.reset()
    Choice.cache, Choice.journal = {}, {}
    Choice.metrics = { asked = 0, acted = 0, errors = 0, verdicts = {}, acts = {} }
end

return Choice
