require "ProjectALife/Novelty/Core/ALifeNoveltyCore"

ProjectALife = ProjectALife or {}

local World = {
    metrics = { placed = 0, placeFailed = 0, removed = 0, said = 0, cards = 0, cardFailed = 0, given = 0 },
}
ProjectALife.NoveltyWorld = World

function World.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function World.hours()
    local hours = 0
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return tonumber(hours) or 0
end

function World.hourOfDay()
    local hour = 12
    pcall(function() hour = getGameTime():getHour() end)
    return tonumber(hour) or 12
end

function World.random()
    if type(ZombRand) == "function" then return ZombRand(10000) / 10000 end
    return 0.5
end

function World.authoritative()
    local speech = ProjectALife.Speech
    if speech ~= nil and type(speech.authoritative) == "function" then return speech.authoritative() == true end
    return not (type(isClient) == "function" and isClient() == true)
end

function World.keyOf(player)
    local speech = ProjectALife.Speech
    if speech ~= nil and type(speech.playerKey) == "function" then
        local key = speech.playerKey(player)
        if key ~= nil then return tostring(key) end
    end
    return "sp"
end

function World.pointOf(object)
    local x, y, z
    pcall(function() x, y, z = object:getX(), object:getY(), object:getZ() end)
    return x, y, z
end

function World.players()
    local result = {}
    pcall(function()
        local locator = ProjectALife.PlayerLocator
        if locator == nil then return end
        for _, player in ipairs(locator.list()) do
            local at = locator.position(player)
            if at ~= nil then
                result[#result + 1] = { player = player, key = World.keyOf(player), x = at.x, y = at.y, z = at.z }
            end
        end
    end)
    return result
end

function World.weather()
    local out = { kind = "clear", temp = nil }
    pcall(function()
        if type(getClimateManager) ~= "function" then return end
        local climate = getClimateManager()
        if climate == nil then return end
        local function read(name)
            if type(climate[name]) ~= "function" then return 0 end
            return tonumber(climate[name](climate)) or 0
        end
        local storm = type(climate.getIsThunderStorming) == "function" and climate:getIsThunderStorming() == true
        if storm then out.kind = "storm"
        elseif read("getSnowStrength") > 0.2 then out.kind = "snow"
        elseif read("getPrecipitationIntensity") > 0.15 then out.kind = "rain"
        elseif read("getFogIntensity") > 0.3 then out.kind = "fog" end
        if type(climate.getTemperature) == "function" then out.temp = tonumber(climate:getTemperature()) end
    end)
    return out
end

function World.devHidden(record, player)
    local rules = ProjectALife.CompanionRules
    return type(rules) == "table" and type(rules.devHidden) == "function" and rules.devHidden(record, player) == true
end

function World.bodies(entry, radius)
    local list = {}
    local watchdog = ProjectALife.Watchdog
    local registry = ProjectALife.ActorRegistry
    if watchdog == nil or type(watchdog.bindings) ~= "table" or registry == nil then return list end
    local r2 = radius * radius
    local relations = ProjectALife.Relations
    for uid, binding in pairs(watchdog.bindings) do
        local shell = type(binding) == "table" and binding.shell or nil
        if shell ~= nil then
            local x, y, z = World.pointOf(shell)
            if x ~= nil and math.floor(z) == math.floor(entry.z) then
                local dx, dy = x - entry.x, y - entry.y
                if dx * dx + dy * dy <= r2 then
                    local record = registry.read(uid)
                    if record ~= nil and record.lifecycle ~= "dead" and not World.devHidden(record, entry.player) then
                        local stance = "neutral"
                        if relations ~= nil and type(relations.playerStance) == "function" then
                            local ok, value = pcall(relations.playerStance, record, entry.player)
                            if ok and type(value) == "string" then stance = value end
                        end
                        list[#list + 1] = { uid = uid, shell = shell, record = record, x = x, y = y, z = z,
                            dist = math.sqrt(dx * dx + dy * dy), stance = stance, factionId = record.factionId }
                    end
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.dist < b.dist end)
    return list
end

function World.friendly(body)
    return body.stance == "friendly" or body.stance == "neutral" or body.stance == "allied"
end

function World.sees(player, shell)
    local speech = ProjectALife.Speech
    if speech == nil or type(speech.sees) ~= "function" then return true end
    local ok, seen = pcall(speech.sees, player, shell)
    return ok and seen == true
end

function World.say(shell, text)
    local speech = ProjectALife.Speech
    if speech == nil or type(speech.say) ~= "function" or shell == nil then return false end
    local ok, done = pcall(speech.say, shell, text, {})
    if ok and done ~= false then
        World.metrics.said = World.metrics.said + 1
        return true
    end
    return false
end

function World.card(player, payload)
    local channel = ProjectALife.AnswerChannel
    if channel == nil or type(channel.send) ~= "function" then
        World.metrics.cardFailed = World.metrics.cardFailed + 1
        return false
    end
    local ok = channel.send(player, ProjectALife.Novelty.cardCommand, payload) == true
    if ok then World.metrics.cards = World.metrics.cards + 1 else World.metrics.cardFailed = World.metrics.cardFailed + 1 end
    return ok
end

function World.squareAt(x, y, z)
    local square
    pcall(function() square = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z or 0)) end)
    return square
end

function World.spot(entry, low, high, indoor)
    for _ = 1, 30 do
        local angle = World.random() * 2 * math.pi
        local distance = low + World.random() * (high - low)
        local x = math.floor(entry.x + math.cos(angle) * distance)
        local y = math.floor(entry.y + math.sin(angle) * distance)
        local square = World.squareAt(x, y, 0)
        if square ~= nil then
            local good = false
            pcall(function()
                local inside = square:getBuilding() ~= nil
                good = square:isFree(false) == true and square:TreatAsSolidFloor() == true and inside == (indoor == true)
                if good then
                    local policy = ProjectALife.SpawnPolicy
                    if policy ~= nil and type(policy.inPlayerBase) == "function"
                            and policy.inPlayerBase({ x = x, y = y, z = 0 }, 0) then good = false end
                end
            end)
            if good then return { x = x, y = y, z = 0 } end
        end
    end
    return nil
end

function World.makeItem(fullType, name, tag)
    local item
    pcall(function()
        item = type(instanceItem) == "function" and instanceItem(fullType) or nil
        if item == nil then return end
        if name ~= nil and type(item.setName) == "function" then item:setName(name) end
        if type(tag) == "table" then
            local data = item:getModData()
            for key, value in pairs(tag) do data[key] = value end
        end
    end)
    return item
end

function World.drop(spot, item, id, fullType)
    local handle
    pcall(function()
        local square = World.squareAt(spot.x, spot.y, spot.z)
        if square == nil or item == nil then return end
        local made = square:AddWorldInventoryItem(item, 0.5, 0.5, 0)
        if made ~= nil then handle = { id = id, type = fullType, x = math.floor(spot.x), y = math.floor(spot.y), z = math.floor(spot.z or 0) } end
    end)
    if handle ~= nil then World.metrics.placed = World.metrics.placed + 1 else World.metrics.placeFailed = World.metrics.placeFailed + 1 end
    return handle
end

function World.place(spot, fullType, name, tag, id)
    local item = World.makeItem(fullType, name, tag)
    if item == nil then
        World.metrics.placeFailed = World.metrics.placeFailed + 1
        return nil
    end
    return World.drop(spot, item, id, fullType), item
end

function World.stock(item, list)
    local count = 0
    pcall(function()
        local container = item:getInventory()
        if container == nil then return end
        for _, pair in ipairs(list) do
            for _ = 1, pair[2] or 1 do
                if container:AddItem(pair[1]) ~= nil then count = count + 1 end
            end
        end
    end)
    return count
end

function World.remove(handle)
    local square = World.squareAt(handle.x, handle.y, handle.z)
    if square == nil then return false, "unloaded" end
    local removed = false
    pcall(function()
        local list = square:getWorldObjects()
        if list == nil then return end
        for index = list:size() - 1, 0, -1 do
            local found = list:get(index)
            local item = found ~= nil and found:getItem() or nil
            if item ~= nil and item:hasModData() and item:getModData().PALId == handle.id then
                found:removeFromWorld()
                found:removeFromSquare()
                removed = true
            end
        end
    end)
    if removed then World.metrics.removed = World.metrics.removed + 1 end
    return true, removed and "removed" or "absent"
end

function World.findCarried(player, id)
    local found
    pcall(function()
        local items = player:getInventory():getItems()
        for index = 0, items:size() - 1 do
            local item = items:get(index)
            if item ~= nil and item:hasModData() and item:getModData().PALId == id then found = item return end
        end
    end)
    return found
end

function World.take(player, item)
    local ok = false
    pcall(function()
        local container = item:getContainer() or player:getInventory()
        container:Remove(item)
        if type(isServer) == "function" and isServer() and type(sendRemoveItemFromContainer) == "function" then
            sendRemoveItemFromContainer(container, item)
        end
        ok = true
    end)
    return ok
end

function World.give(player, list)
    local inventory
    pcall(function() inventory = player:getInventory() end)
    if inventory == nil then return 0 end
    local count = 0
    for _, pair in ipairs(list or {}) do
        for _ = 1, pair[2] or 1 do
            local ok, item = pcall(inventory.AddItem, inventory, pair[1])
            if ok and item ~= nil then
                count = count + 1
                if type(isServer) == "function" and isServer() and type(sendAddItemToContainer) == "function" then
                    pcall(sendAddItemToContainer, inventory, item)
                end
            end
        end
    end
    World.metrics.given = World.metrics.given + count
    return count
end

function World.tier(player, factionId)
    local key = World.keyOf(player)
    local standing = ProjectALife.Standing
    if standing ~= nil and type(standing.tierFor) == "function" then
        local ok, tier = pcall(standing.tierFor, key, factionId)
        if ok and type(tier) == "string" then return tier end
    end
    local reputation = ProjectALife.Reputation
    if reputation ~= nil and type(reputation.statusFor) == "function" then
        local ok, status = pcall(reputation.statusFor, player, factionId)
        if ok and type(status) == "string" then return status end
    end
    return "neutral"
end

function World.deed(player, factionId, deed, token, uid)
    local standing = ProjectALife.Standing
    if standing == nil or type(standing.onDeed) ~= "function" then return false end
    local ok, done = pcall(standing.onDeed, deed, World.keyOf(player), factionId, uid, tostring(token))
    return ok and done == true
end

function World.factionLabel(factionId)
    local catalog = ProjectALife.Catalog
    if catalog == nil or type(catalog.faction) ~= "function" or factionId == nil then return nil end
    local ok, faction = pcall(catalog.faction, factionId)
    local about = ok and type(faction) == "table" and faction.general or nil
    local name = type(about) == "table" and about.name or nil
    if name == nil or tostring(name) == "" then return nil end
    return tostring(name)
end

function World.records()
    local registry = ProjectALife.ActorRegistry
    local list = {}
    if registry == nil or type(registry.each) ~= "function" then return list end
    pcall(function()
        registry.each(function(record)
            list[#list + 1] = record
            return false
        end)
    end)
    return list
end

function World.sites()
    local registry = ProjectALife.OutpostRegistry
    if registry == nil or type(registry.list) ~= "function" then return {} end
    local ok, list = pcall(registry.list)
    return ok and type(list) == "table" and list or {}
end

function World.raid()
    local out = { live = false }
    local director = ProjectALife.RaidDirector
    if director == nil then return out end
    local state = director.state
    if type(state) == "table" then
        out.live = true
        out.factionId = state.factionId
        out.waves = tonumber(state.wavesRemaining) or tonumber(state.wavesTotal) or 0
        out.id = state.raidId
        out.x, out.y = state.objectiveX, state.objectiveY
    end
    local persistence = ProjectALife.Persistence
    if persistence ~= nil and type(persistence.bucket) == "function" then
        local ok, store = pcall(persistence.bucket, "raid", { lastHour = -1e9 })
        if ok and type(store) == "table" then
            out.lastHour = tonumber(store.lastHour)
            local scout = store.scout
            if type(scout) == "table" and scout.status == "warned" then
                out.scouts = true
                out.scoutFaction = scout.factionId
            end
        end
    end
    return out
end

function World.load()
    local persistence = ProjectALife.Persistence
    if persistence == nil or type(persistence.bucket) ~= "function" then return nil end
    local ok, store = pcall(persistence.bucket, "novelty", { v = 1 })
    if ok and type(store) == "table" then return store end
    return nil
end

function World.touch()
    local persistence = ProjectALife.Persistence
    if persistence ~= nil and type(persistence.touch) == "function" then pcall(persistence.touch) end
end

return World
