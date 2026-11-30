-- Donations: leave supplies or weapons in an outpost's crates and it takes them in.
-- A-Life remembers how many items each outpost crate should hold
-- (site.containers[i].expected) and calls it theft when that drops while a player
-- is inside; anything above it is a gift. Once no player is within 40 tiles (but
-- one is within 110, so the crates are loaded), the outpost takes the extras:
--   food, water       -> supplies (Growth)
--   medicine          -> supplies, and heals the most injured defenders
--   guns, ammo, melee -> the armory (Sieges: defenders fight with them)
--   cigarettes, drink -> a little supplies, a lot of goodwill
-- Credit goes to the players who were inside the outpost in the last 3 game
-- hours, as standing reported by the garrison (so, at once). Capped per day.
-- Other containers inside the outpost count too (a crate you carried in, a growth
-- crate): each one's item count is remembered the first time it's seen, lowered
-- when things are taken out, and anything above it is a gift.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Armory"
require "ProjectALifeJimmy/Services/Gifts"
local J = ProjectALifeJimmy
local A = J.ArmoryService
local Gifts = J.GiftsService

local D = { KEY = "ProjectALifeJimmy.Donations", ready = false, playerClear = 40, loadedRadius = 110,
    insideMargin = 2, creditHours = 3, healPerMed = 20,
    metrics = { items = 0, supplies = 0, guns = 0, ammo = 0, healed = 0 } }
J.Donations = D

local function enabled() return D.ready and J.enabled("donations") end

function D.data()
    local data = ModData.getOrCreate(D.KEY)
    data.inside = type(data.inside) == "table" and data.inside or {}     -- siteId -> { key -> hours }
    data.recent = type(data.recent) == "table" and data.recent or {}     -- siteId -> summary line
    data.baseline = type(data.baseline) == "table" and data.baseline or {} -- siteId -> container key -> item count
    return data
end

-- Item values and kinds live in Services/Gifts (shared with hand gifts).
D.kind = function(item) return Gifts.kind(item) end

local function crateAt(container)
    local okCell, cell = pcall(getCell)
    local _, square = J.call(okCell and cell or nil, "getGridSquare", container.x, container.y, container.z or 0)
    local okObjects, objects = J.call(square, "getObjects")
    local _, size = J.call(okObjects and objects or nil, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local _, inventory = J.call(objects:get(i), "getContainer")
        if inventory ~= nil then return inventory end
    end
    return nil
end

-- Take in whatever is above the expected count in each crate. Returns totals.
function D.takeIn(site)
    local totals = { supplies = 0, standing = 0, items = 0, meds = 0, lines = {} }
    for _, container in ipairs(type(site.containers) == "table" and site.containers or {}) do
        local inventory = crateAt(container)
        local okItems, items = J.call(inventory, "getItems")
        local _, size = J.call(okItems and items or nil, "size")
        local count = tonumber(size) or 0
        local extra = count - (tonumber(container.expected) or 0)
        for i = count - 1, count - extra, -1 do
            local item = items:get(i)
            local kind, supplies, standing, rounds = Gifts.worth(item)
            local _, fullType = J.call(item, "getFullType")
            totals.supplies = totals.supplies + supplies
            totals.standing = totals.standing + standing
            if kind == "gun" then A.addGun(site.id, fullType) D.metrics.guns = D.metrics.guns + 1
            elseif kind == "melee" then A.addMelee(site.id, fullType)
            elseif kind == "ammo" then
                A.addAmmo(site.id, rounds)
                D.metrics.ammo = D.metrics.ammo + rounds
            elseif kind == "medical" then totals.meds = totals.meds + 1 end
            totals.items = totals.items + 1
            totals.lines[kind] = (totals.lines[kind] or 0) + 1
            J.call(inventory, "Remove", item)
            if type(isServer) == "function" and isServer() and type(sendRemoveItemFromContainer) == "function" then
                pcall(sendRemoveItemFromContainer, inventory, item)
            end
        end
    end
    return totals
end

-- Every other container inside the outpost's bounds (floors 0-1), with a key.
function D.otherContainers(site)
    local out = {}
    local b = type(site.bounds) == "table" and site.bounds or nil
    local okCell, cell = pcall(getCell)
    if b == nil or not okCell or cell == nil then return out end
    local known = {}
    for _, c in ipairs(type(site.containers) == "table" and site.containers or {}) do
        known[tostring(c.x) .. "," .. tostring(c.y) .. "," .. tostring(c.z or 0)] = true
    end
    for z = 0, 1 do
        for x = b.x1, b.x2 do
            for y = b.y1, b.y2 do
                if not known[x .. "," .. y .. "," .. z] then
                    local _, square = J.call(cell, "getGridSquare", x, y, z)
                    local okObjects, objects = J.call(square, "getObjects")
                    local _, size = J.call(okObjects and objects or nil, "size")
                    for i = 0, (tonumber(size) or 0) - 1 do
                        local _, count = J.call(objects:get(i), "getContainerCount")
                        for c = 0, (tonumber(count) or 0) - 1 do
                            local _, inventory = J.call(objects:get(i), "getContainerByIndex", c)
                            if inventory ~= nil then
                                out[#out + 1] = { key = x .. "," .. y .. "," .. z .. "," .. i .. "," .. c, inventory = inventory }
                            end
                        end
                    end
                end
            end
        end
    end
    return out
end

-- While a player is about: remember containers we haven't seen yet (and lower counts
-- when things were taken), so later additions stand out. Takes nothing.
function D.recordBaselines(site)
    local data = D.data()
    local baseline = type(data.baseline[site.id]) == "table" and data.baseline[site.id] or {}
    data.baseline[site.id] = baseline
    for _, c in ipairs(D.otherContainers(site)) do
        local okItems, items = J.call(c.inventory, "getItems")
        local _, size = J.call(okItems and items or nil, "size")
        local count = tonumber(size) or 0
        if baseline[c.key] == nil or count < baseline[c.key] then baseline[c.key] = count end
    end
end

-- Take in what was added to the other containers since they were first seen.
function D.takeInOthers(site, totals)
    local data = D.data()
    local baseline = type(data.baseline[site.id]) == "table" and data.baseline[site.id] or {}
    data.baseline[site.id] = baseline
    for _, c in ipairs(D.otherContainers(site)) do
        local okItems, items = J.call(c.inventory, "getItems")
        local _, size = J.call(okItems and items or nil, "size")
        local count = tonumber(size) or 0
        local seen = tonumber(baseline[c.key])
        if seen == nil or count < seen then
            baseline[c.key] = count
        elseif count > seen then
            for i = count - 1, seen, -1 do
                local item = items:get(i)
                local kind, supplies, standing, rounds = Gifts.worth(item)
                local _, fullType = J.call(item, "getFullType")
                totals.supplies = totals.supplies + supplies
                totals.standing = totals.standing + standing
                if kind == "gun" then A.addGun(site.id, fullType) D.metrics.guns = D.metrics.guns + 1
                elseif kind == "melee" then A.addMelee(site.id, fullType)
                elseif kind == "ammo" then A.addAmmo(site.id, rounds) D.metrics.ammo = D.metrics.ammo + rounds
                elseif kind == "medical" then totals.meds = totals.meds + 1 end
                totals.items = totals.items + 1
                totals.lines[kind] = (totals.lines[kind] or 0) + 1
                J.call(c.inventory, "Remove", item)
                if type(isServer) == "function" and isServer() and type(sendRemoveItemFromContainer) == "function" then
                    pcall(sendRemoveItemFromContainer, c.inventory, item)
                end
            end
            baseline[c.key] = seen
        end
    end
    return totals
end

-- Medicine heals the most injured defenders (dormant records).
function D.heal(site, meds)
    local actors = ProjectALife.ActorRegistry
    if meds <= 0 or actors == nil or type(actors.each) ~= "function" then return 0 end
    local tag, wounded = "outpost:" .. tostring(site.id), {}
    pcall(actors.each, function(record)
        local memory = type(record.memory) == "table" and record.memory or nil
        local state = memory and type(memory.shellState) == "table" and memory.shellState or nil
        if memory and memory.encounter == tag and record.lifecycle == "dormant" and state
                and (tonumber(state.health) or 100) < (tonumber(state.maximumHealth) or 100) then
            wounded[#wounded + 1] = record
        end
    end)
    table.sort(wounded, function(a, b) return (a.memory.shellState.health or 100) < (b.memory.shellState.health or 100) end)
    local healed = 0
    for i = 1, math.min(meds, #wounded) do
        local record = wounded[i]
        actors.update(record.uid, record.revision, function(r)
            local s = r.memory.shellState
            s.health = math.min(tonumber(s.maximumHealth) or 100, (tonumber(s.health) or 0) + D.healPerMed)
        end)
        healed = healed + 1
    end
    D.metrics.healed = D.metrics.healed + healed
    return healed
end

local function garrisonUids(site)
    local actors, tag, out = ProjectALife.ActorRegistry, "outpost:" .. tostring(site.id), {}
    if actors == nil or type(actors.each) ~= "function" then return out end
    pcall(actors.each, function(record)
        local memory = type(record.memory) == "table" and record.memory or nil
        if memory and memory.encounter == tag and record.lifecycle ~= "dead" then out[#out + 1] = record.uid end
    end)
    return out
end

-- Standing for the players who were inside lately (split), capped per day. Food among it is also A-Life 1.4's gave_food
-- (Standing/AlifeDeeds).
function D.credit(site, points, food)
    local data, hours = D.data(), J.worldHours()
    local inside = type(data.inside[site.id]) == "table" and data.inside[site.id] or {}
    local keys = {}
    for key, at in pairs(inside) do
        if hours - (tonumber(at) or -math.huge) <= D.creditHours then keys[#keys + 1] = key end
    end
    if #keys == 0 or points <= 0 or site.factionId == nil then return 0 end
    local share, witnesses = points / #keys, garrisonUids(site)
    for _, key in ipairs(keys) do
        local give = Gifts.allow(key, site.factionId, share)
        if give > 0 then
            J.emit("standingDeed", { key = key, factionId = site.factionId, points = give, kind = "gift",
                x = site.x, y = site.y, witnesses = witnesses, act = food and "donation_food" or nil })
        end
    end
    return #keys
end

local function playerPositions()
    local list = {}
    local players = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local okSize, size = J.call(players, "size")
    if okSize and size > 0 then
        for i = 0, size - 1 do list[#list + 1] = players:get(i) end
    elseif type(getSpecificPlayer) == "function" then
        for i = 0, 3 do local p = getSpecificPlayer(i); if p then list[#list + 1] = p end end
    end
    local result = {}
    for _, p in ipairs(list) do
        local okX, x = J.call(p, "getX")
        local okY, y = J.call(p, "getY")
        if okX and okY then result[#result + 1] = { x = x, y = y, key = J.playerKey(p) } end
    end
    return result
end

local function inside(site, x, y, margin)
    local b = type(site.bounds) == "table" and site.bounds or nil
    if b == nil then return false end
    return x >= b.x1 - margin and x <= b.x2 + margin and y >= b.y1 - margin and y <= b.y2 + margin
end

function D.tick(hours)
    local sites = ProjectALife.OutpostRegistry
    if sites == nil or type(sites.list) ~= "function" then return end
    local data = D.data()
    local players = playerPositions()
    local ok, list = pcall(sites.list)
    for _, site in ipairs(ok and type(list) == "table" and list or {}) do
        if site.state == "garrisoned" then pcall(A.assign, site.id) end   -- hand donated guns to guards
        if site.state == "garrisoned" and site.presetId ~= "jimmy_player_base" then
            local nearest = math.huge
            for _, p in ipairs(players) do
                if p.key and inside(site, p.x, p.y, D.insideMargin) then
                    data.inside[site.id] = type(data.inside[site.id]) == "table" and data.inside[site.id] or {}
                    data.inside[site.id][p.key] = hours
                end
                nearest = math.min(nearest, math.sqrt((p.x - site.x) ^ 2 + (p.y - site.y) ^ 2))
            end
            if nearest < D.playerClear then pcall(D.recordBaselines, site) end
            if nearest >= D.playerClear and nearest <= D.loadedRadius then
                local totals = D.takeIn(site)
                pcall(D.takeInOthers, site, totals)
                if totals.items > 0 then
                    D.metrics.items = D.metrics.items + totals.items
                    D.metrics.supplies = D.metrics.supplies + totals.supplies
                    if totals.supplies > 0 then J.emit("outpostSupplies", { siteId = site.id, amount = totals.supplies }) end
                    local healed = D.heal(site, totals.meds)
                    local credited = D.credit(site, totals.standing, (tonumber(totals.lines.food) or 0) > 0)
                    local parts = {}
                    for kind, n in pairs(totals.lines) do parts[#parts + 1] = n .. " " .. kind end
                    table.sort(parts)
                    data.recent[site.id] = J.t("IGUI_ALJ_Donations_TookIn", table.concat(parts, ", "),
                        math.floor(totals.supplies), healed > 0 and J.t("IGUI_ALJ_Donations_Healed", healed) or "",
                        credited > 0 and "" or J.t("IGUI_ALJ_Donations_NobodyToThank"))
                    J.log(string.format("donations: outpost %s (%s) %s", tostring(site.id), tostring(site.factionId), data.recent[site.id]))
                end
            end
        end
    end
end

J.feature{
    id = "donations", option = "Donations_Enabled", default = true,
    diag = function(delta, side)
        if side ~= "world" then return nil end
        return { donations_items = delta("donations_items", D.metrics.items), donations_guns = delta("donations_guns", D.metrics.guns) }
    end,
    status = function(ctx)
        local lines = { J.t("IGUI_ALJ_Donations_Status", enabled() and J.t("IGUI_ALJ_Donations_On") or J.t("IGUI_ALJ_Donations_Off"),
            D.metrics.items, math.floor(D.metrics.supplies), D.metrics.guns, D.metrics.ammo, D.metrics.healed) }
        for siteId, line in pairs(D.data().recent) do
            if #lines < 8 then
                local armory = A.summary(siteId)
                lines[#lines + 1] = siteId .. ": " .. line .. (armory and J.t("IGUI_ALJ_Donations_Armory", armory) or "")
            end
        end
        return { title = J.t("IGUI_ALJ_Donations_Title"), adminOnly = true, order = 78, lines = lines }
    end,
}

if Events ~= nil then
    if Events.OnInitGlobalModData then Events.OnInitGlobalModData.Add(function() D.ready = true end) end
    if Events.EveryTenMinutes then
        Events.EveryTenMinutes.Add(function()
            if not enabled() or not J.isAuthority() then return end
            local ok, err = pcall(D.tick, J.worldHours())
            if not ok then J.log("donations tick failed: " .. tostring(err)) end
        end)
    end
end

return D
