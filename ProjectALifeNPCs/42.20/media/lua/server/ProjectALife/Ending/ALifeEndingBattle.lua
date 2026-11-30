require "ProjectALife/Ending/ALifeEndingData"
require "ProjectALife/Ending/ALifeEndingRules"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingBattle ~= nil then return ProjectALife.EndingBattle end

local Battle = { metrics = { battles = 0, groups = 0, npcs = 0, refused = 0, retired = 0, zombies = 0, waits = 0 } }
ProjectALife.EndingBattle = Battle

function Battle.fresh(cut)
    cut.battle = { nextAt = 0, seq = 0, perLeg = {}, groups = {}, alive = 0 }
    return cut.battle
end

function Battle.retireOldest(state, api)
    local group = table.remove(state.groups, 1)
    if group == nil then return false end
    state.alive = math.max(0, state.alive - group.count)
    if type(api.retireGroup) == "function" then api.retireGroup(group.id) end
    Battle.metrics.retired = Battle.metrics.retired + 1
    return true
end

function Battle.spot(view, heading, b, random)
    local cosH, sinH = math.cos(heading), math.sin(heading)
    local lateral = (random() * 2 - 1) * b.side
    local x = view.x + cosH * b.ahead - sinH * lateral
    local y = view.y + sinH * b.ahead + cosH * lateral
    return math.floor(x), math.floor(y), cosH, sinH
end

function Battle.step(cut, view, heading, leg, now, api, b, fx)
    local state = cut.battle or Battle.fresh(cut)
    if now < state.nextAt or type(api.spawnGroup) ~= "function" then return false end
    if (state.perLeg[leg] or 0) >= b.battlesPerLeg then return false end
    state.nextAt = now + b.everyMs
    local x, y, cosH, sinH = Battle.spot(view, heading, b, api.random)
    if type(api.squareReady) == "function" and api.squareReady(x, y, 0) ~= true then
        Battle.metrics.waits = Battle.metrics.waits + 1
        return false
    end
    while state.alive + b.members * 2 > b.maxNpcs and Battle.retireOldest(state, api) do end
    local pair = b.pairs[state.seq % #b.pairs + 1]
    local half = b.gap / 2
    local made = 0
    for index, faction in ipairs({ pair.a, pair.b }) do
        local sign = index == 1 and 1 or -1
        local gx, gy = math.floor(x - sinH * half * sign), math.floor(y + cosH * half * sign)
        state.seq = state.seq + 1
        local id = "ending_battle_" .. tostring(state.seq)
        if api.spawnGroup({ id = id, factionId = faction, count = b.members, x = gx, y = gy, z = 0, mode = b.mode, profile = b.profile }) == true then
            state.groups[#state.groups + 1] = { id = id, count = b.members }
            state.alive = state.alive + b.members
            made = made + 1
            Battle.metrics.groups = Battle.metrics.groups + 1
            Battle.metrics.npcs = Battle.metrics.npcs + b.members
        else
            Battle.metrics.refused = Battle.metrics.refused + 1
        end
    end
    if made > 0 then
        state.perLeg[leg] = (state.perLeg[leg] or 0) + 1
        Battle.metrics.battles = Battle.metrics.battles + 1
        if type(api.fight) == "function" and b.zombies > 0 then
            api.fight(x, y, b.zombies, 0, fx)
            Battle.metrics.zombies = Battle.metrics.zombies + b.zombies
        end
    end
    return made > 0
end

function Battle.cleanup(state, api, b)
    if state == nil then return 0 end
    local done = 0
    while #state.groups > 0 and done < b.retirePerStep do
        Battle.retireOldest(state, api)
        done = done + 1
    end
    return done
end

return Battle
