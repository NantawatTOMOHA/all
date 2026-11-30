require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Talk/ALifeFactionTalkData"
require "ProjectALife/Talk/ALifeFactionTalkLines"
require "ProjectALife/Talk/ALifeTalkTreesData"

ProjectALife = ProjectALife or {}

local Trees = { option = "dialogue_trees", maxOptions = 4, rows = {}, byId = {}, roots = {}, metrics = { rows = 0, led = 0, roots = 0 } }
ProjectALife.TalkTrees = Trees

local Data = ProjectALife.FactionTalkData
local Lines = ProjectALife.FactionTalkLines

function Trees.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(Trees.option) == true
end

function Trees.riskOf(need)
    if type(need) ~= "table" then return nil end
    if need.kind == "rep" then return "Needs their trust" end
    if need.kind == "skill" then return "Needs " .. string.lower(tostring(need.perk)) .. " skill" end
    return nil
end

function Trees.install()
    if Trees.installed == true then return Trees.metrics.rows end
    Trees.installed = true
    local source = ProjectALife.TalkTreesData
    for _, tree in ipairs(source.trees) do
        for _, node in ipairs(tree.nodes) do
            local row = { id = node.id, tab = "Personal", text = node.text, impact = node.impact, effect = node.effect or "flavor", delta = node.delta,
                tree = tree.id, after = node.after, need = node.need, risk = Trees.riskOf(node.need), flag = Trees.option, tags = node.sit, tagsAny = node.sitAny,
                stances = node.stances or { friendly = true, neutral = true, careful = true } }
            Data.rows[#Data.rows + 1] = row
            Trees.rows[#Trees.rows + 1] = row
            Trees.byId[row.id] = row
            if row.after == nil then Trees.roots[#Trees.roots + 1] = row end
            local set = { any = node.any, civ = node.any, work = node.any, rescue = node.any, law = node.law, mil = node.mil, out = node.out, raid = node.out }
            Lines.sets[node.id .. ".ok"] = set
            Trees.metrics.rows = Trees.metrics.rows + 1
        end
    end
    return Trees.metrics.rows
end

function Trees.matches(row, view)
    if type(row) ~= "table" or row.tree == nil then return true end
    if not Trees.on() then return false end
    if row.tags == nil and row.tagsAny == nil then return true end
    local tags = ProjectALife.TalkSituation.tags(view)
    for _, need in ipairs(row.tags or {}) do
        if tags[need] ~= true then return false end
    end
    if row.tagsAny ~= nil then
        for _, need in ipairs(row.tagsAny) do
            if tags[need] == true then return true end
        end
        return false
    end
    return true
end

function Trees.score(row, seed, hash)
    local score = (hash(seed .. row.id) % 7) / 10
    if row.tagsAny ~= nil or row.tags ~= nil then score = score + 2 end
    if row.stances ~= nil and row.stances.friendly ~= true then score = score + 3 end
    return score
end

function Trees.lead(pool, available, asked, heads, limit, hash)
    if not Trees.on() then return pool end
    local room = limit - heads
    if room <= 0 then return pool end
    local follow, taken = {}, {}
    for _, row in ipairs(Trees.rows) do
        if row.after ~= nil and asked[row.after] == true and asked[row.id] ~= true and available[row.id] ~= nil
                and #follow < math.min(Trees.maxOptions, room) then
            follow[#follow + 1] = row.id
            taken[row.id] = true
        end
    end
    local out = {}
    if #follow > 0 then
        for _, id in ipairs(follow) do out[#out + 1] = id end
        for _, id in ipairs(pool) do
            if not taken[id] then out[#out + 1] = id end
        end
        Trees.metrics.led = Trees.metrics.led + 1
        return out
    end
    local seed = table.concat(pool, ",", 1, math.min(#pool, 6))
    local best, bestScore = nil, -1
    for _, row in ipairs(Trees.roots) do
        if available[row.id] ~= nil and asked[row.id] ~= true then
            local score = Trees.score(row, seed, hash)
            if score > bestScore then best, bestScore = row, score end
        end
    end
    if best == nil then return pool end
    local at = math.max(2, room + 1)
    for index = 1, math.min(at - 1, #pool) do
        if pool[index] ~= best.id then out[#out + 1] = pool[index] end
    end
    out[#out + 1] = best.id
    for index = at, #pool do
        if pool[index] ~= best.id then out[#out + 1] = pool[index] end
    end
    Trees.metrics.roots = Trees.metrics.roots + 1
    return out
end

function Trees.chain(id)
    local out = {}
    local row = Trees.byId[id]
    while row ~= nil and #out < 12 do
        table.insert(out, 1, row.id)
        row = row.after ~= nil and Trees.byId[row.after] or nil
    end
    return out
end

function Trees.skillAtLeast(ctx, perkName, minimum)
    local player = type(ctx) == "table" and ctx.player or nil
    if player == nil and type(getPlayer) == "function" then player = getPlayer() end
    if player == nil or type(player.getPerkLevel) ~= "function" or Perks == nil or type(Perks.FromString) ~= "function" then return false end
    local perk = Perks.FromString(tostring(perkName))
    if perk == nil then return false end
    return (tonumber(player:getPerkLevel(perk)) or 0) >= (tonumber(minimum) or 1)
end

if Trees.on() then Trees.install() end

return Trees
