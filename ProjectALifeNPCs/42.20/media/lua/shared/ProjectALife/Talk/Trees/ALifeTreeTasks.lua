require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Talk/Trees/ALifeTreeRegistry"

ProjectALife = ProjectALife or {}

local T = { metrics = { given = 0, done = 0, turned = 0, failed = 0, rewards = 0 } }
ProjectALife.TreeTasks = T

T.settings = {
    expireHours = 96,
    rewardDays = 14,
    freeRewardHours = 24,
    checkTiles = 30,
}

T.templates = {
    fetch_item = { kind = "fetch", item = "Base.TinnedBeans", count = 3, reward = "food_small", title = "Bring supplies" },
    medicine = { kind = "fetch", items = { "Base.Bandage", "Base.Pills", "Base.Antibiotics", "Base.AlcoholWipes", "Base.Disinfectant", "Base.PillsBeta" },
        count = 2, reward = "ammo_small", title = "Bring medicine" },
    clear_house = { kind = "clear", radius = 10, minTiles = 20, maxTiles = 120, reward = "ammo_small", title = "Clear a house" },
    find_person = { kind = "find", item = "Base.Necklace_DogTag", radius = 4, minTiles = 60, maxTiles = 220, reward = "meds", title = "Find someone" },
    deliver = { kind = "deliver", item = "Base.Note", radius = 5, minTiles = 40, maxTiles = 400, reward = "food_small", title = "Deliver a note" },
    scout_outpost = { kind = "scout", radius = 45, maxTiles = 700, reward = "info", title = "Scout an outpost" },
    escort_short = { kind = "escort", radius = 6, minTiles = 20, maxTiles = 55, reward = "food_small", title = "Walk them somewhere" },
    kill_zeds = { kind = "kill", count = 8, radius = 25, reward = "ammo_small", title = "Thin out the dead" },
}

T.rewards = {
    food_small = { rank = 2, pick = 2, pool = { "Base.TinnedBeans", "Base.CannedChili", "Base.CannedCorn", "Base.CannedSardines",
        "Base.PeanutButter", "Base.Crisps", "Base.Chocolate", "Base.Cereal" } },
    ammo_small = { rank = 4, pick = 1, pool = { "Base.Bullets9mmBox", "Base.Bullets45Box" } },
    pistol_m9 = { rank = 5, items = { { "Base.Pistol", 1 }, { "Base.Bullets9mmBox", 2 } }, bonus = { "Base.Bullets9mmBox", 1 } },
    pistol_1911 = { rank = 5, items = { { "Base.Pistol2", 1 }, { "Base.Bullets45Box", 2 } }, bonus = { "Base.Bullets45Box", 1 } },
    meds = { rank = 3, items = { { "Base.Bandage", 2 } }, pick = 1, pool = { "Base.Pills", "Base.Antibiotics", "Base.AlcoholWipes", "Base.Disinfectant" } },
    tools = { rank = 3, items = { { "Base.NailsBox", 1 } }, pick = 1, pool = { "Base.Hammer", "Base.Screwdriver", "Base.Saw", "Base.Wrench" } },
    outpost_coords = { rank = 4, reveal = "outpost", minDay = 14, fallback = "info" },
    info = { rank = 1, reveal = "rumour" },
}

T.upgrade = { info = "food_small", food_small = "meds", meds = "ammo_small", tools = "ammo_small", ammo_small = "pistol_m9" }

do
    local tasks, rewards = {}, {}
    for id in pairs(T.templates) do tasks[id] = true end
    for id in pairs(T.rewards) do rewards[id] = true end
    ProjectALife.TreeRegistry.taskIds = tasks
    ProjectALife.TreeRegistry.rewardIds = rewards
end

function T.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("dlgtrees_tasks") == true
end

function T.copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for key, item in pairs(value) do out[key] = T.copy(item) end
    return out
end

function T.tierFor(tier, day)
    local row = T.rewards[tier]
    if row == nil then return nil end
    if row.minDay ~= nil and (tonumber(day) or 0) < row.minDay then return row.fallback end
    return tier
end

function T.better(tier)
    local row = T.rewards[tier]
    if row == nil then return tier, false end
    if T.upgrade[tier] ~= nil then return T.upgrade[tier], false end
    return tier, true
end

function T.itemsFor(tier, roll, bonus)
    local row = T.rewards[tier]
    local out = {}
    if row == nil then return out end
    for _, entry in ipairs(row.items or {}) do out[#out + 1] = { entry[1], entry[2] } end
    if row.pool ~= nil and (row.pick or 0) > 0 then
        local pool = {}
        for _, id in ipairs(row.pool) do pool[#pool + 1] = id end
        for _ = 1, math.min(row.pick, #pool) do
            local index = (math.floor(tonumber(roll(#pool)) or 0) % #pool) + 1
            out[#out + 1] = { pool[index], 1 }
            table.remove(pool, index)
        end
    end
    if bonus == true then
        if row.bonus ~= nil then
            out[#out + 1] = { row.bonus[1], row.bonus[2] }
        elseif row.reveal == "outpost" then
            for _, item in ipairs(T.itemsFor("ammo_small", roll, false)) do out[#out + 1] = item end
        end
    end
    return out
end

function T.new(spec, giver, day, hours)
    local id = type(spec) == "table" and spec.id or spec
    local template = T.templates[id]
    if template == nil then return nil, "unknown_task" end
    local params = type(spec) == "table" and spec or {}
    local task = { id = id, kind = template.kind, giver = giver.uid, giverName = giver.name, tree = giver.tree,
        item = params.item or template.item, items = template.items, count = tonumber(params.count) or template.count or 1,
        radius = tonumber(params.radius) or template.radius, reward = params.reward or template.reward,
        state = "active", given = tonumber(hours) or 0, day = tonumber(day) or 0, kills = 0, title = template.title }
    task.expires = task.given + (tonumber(params.hours) or T.settings.expireHours)
    if task.kind == "kill" then task.need = task.count end
    T.metrics.given = T.metrics.given + 1
    return task
end

function T.needsSpot(task)
    return task.kind == "clear" or task.kind == "find" or task.kind == "deliver" or task.kind == "scout" or task.kind == "escort" or task.kind == "kill"
end

function T.carried(task, facts)
    if type(facts.itemCount) ~= "function" then return 0 end
    if task.items ~= nil then
        local total = 0
        for _, id in ipairs(task.items) do total = total + (tonumber(facts.itemCount(id)) or 0) end
        return total
    end
    return tonumber(facts.itemCount(task.item)) or 0
end

function T.step(task, facts)
    if type(task) ~= "table" or task.state ~= "active" then return task ~= nil and task.state == "done", nil end
    if (tonumber(facts.hours) or 0) > (tonumber(task.expires) or math.huge) then
        task.state = "failed"
        T.metrics.failed = T.metrics.failed + 1
        return false, { failed = true }
    end
    local near = tonumber(facts.playerDist)
    local radius = tonumber(task.radius) or 5
    local action = nil
    if task.kind == "fetch" then
        if T.carried(task, facts) >= task.count then task.state = "done" end
    elseif task.kind == "clear" then
        if near ~= nil and near <= radius + 4 then task.visited = true end
        if task.visited == true and type(facts.zombiesNear) == "function" and near ~= nil and near <= radius + 12
                and (tonumber(facts.zombiesNear()) or 1) == 0 then
            task.state = "done"
        end
    elseif task.kind == "find" then
        if task.found ~= true and near ~= nil and near <= radius then
            task.found = true
            action = { give = task.item, count = 1 }
        end
        if task.found == true then task.state = "done" end
    elseif task.kind == "deliver" then
        if near ~= nil and near <= radius and T.carried(task, facts) >= 1 then
            task.state = "done"
            action = { take = task.item, count = 1 }
        end
    elseif task.kind == "scout" then
        if near ~= nil and near <= radius then task.state = "done" end
    elseif task.kind == "escort" then
        local npc = tonumber(facts.npcDist)
        if npc ~= nil and npc <= radius then task.state = "done" end
    elseif task.kind == "kill" then
        if (tonumber(task.kills) or 0) >= (tonumber(task.need) or 1) then task.state = "done" end
    end
    if task.state == "done" then T.metrics.done = T.metrics.done + 1 end
    return task.state == "done", action
end

function T.noteKill(task, zx, zy)
    if type(task) ~= "table" or task.state ~= "active" or task.kind ~= "kill" or task.x == nil then return false end
    local dx, dy = zx - task.x, zy - task.y
    if dx * dx + dy * dy > (task.radius or 25) * (task.radius or 25) then return false end
    task.kills = (tonumber(task.kills) or 0) + 1
    return true
end

function T.describe(task)
    if type(task) ~= "table" then return "" end
    if task.kind == "fetch" then return tostring(task.title) .. " (" .. tostring(task.count) .. ")" end
    if task.kind == "kill" then return tostring(task.title) .. " (" .. tostring(task.kills or 0) .. "/" .. tostring(task.need or 0) .. ")" end
    return tostring(task.title)
end

return T
