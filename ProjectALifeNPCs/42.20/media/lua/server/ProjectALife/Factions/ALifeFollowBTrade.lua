require "ProjectALife/Factions/ALifeFollowB"
require "ProjectALife/Factions/ALifeFollowBLines"
require "ProjectALife/Talk/ALifeTalkRowHookServer"
require "ProjectALife/Missions/ALifeTaskRules"

ProjectALife = ProjectALife or {}

local FB = ProjectALife.FollowB
local D = ProjectALife.FollowBData
local Hook = ProjectALife.TalkRowHook
local HS = ProjectALife.TalkRowHookServer
local FS = ProjectALife.FactionTalkServer
local FT = ProjectALife.FactionTalk

local T = { metrics = { quotes = 0, swaps = 0, nothing = 0, poor = 0, cold = 0, rolledBack = 0, given = 0, taken = 0 } }
ProjectALife.FollowBTrade = T

T.data = D.trade

function T.call(object, name, ...)
    if object == nil or type(object[name]) ~= "function" then return nil end
    return object[name](object, ...)
end

function T.categoryOf(item)
    return tostring(T.call(item, "getDisplayCategory") or "")
end

function T.valueOf(item)
    local full = tostring(T.call(item, "getFullType") or "")
    if full == "" then return nil, nil, full end
    local category = T.categoryOf(item)
    local value = T.data.byType[full]
    if value == nil then
        value = T.data.byCategory[category]
        if value ~= nil and category == "Ammo" and string.find(full, T.data.boxMark, 1, true) ~= nil then value = T.data.boxValue end
    end
    if value == nil or value <= 0 then return nil, category, full end
    if category == "Food" and T.call(item, "isRotten") == true then return nil, category, full end
    if T.call(item, "isEquipped") == true then return nil, category, full end
    if T.call(item, "isFavorite") == true then return nil, category, full end
    return value, category, full
end

function T.collect(inventory, accept)
    local list = {}
    local items = T.call(inventory, "getItems")
    local size = items ~= nil and tonumber(T.call(items, "size")) or 0
    if size > 256 then size = 256 end
    for index = 0, size - 1 do
        local item = items:get(index)
        local value, category, full = T.valueOf(item)
        if value ~= nil and accept(category, full) then list[#list + 1] = { item = item, value = value, category = category, full = full } end
    end
    return list
end

function T.giveList(inventory, profession)
    local wanted = T.data.giveCategories[profession] or T.data.giveCategories.survivor
    local allowed = {}
    for _, category in ipairs(wanted) do allowed[category] = true end
    local list = T.collect(inventory, function(category) return allowed[category] == true end)
    local counts = {}
    for _, entry in ipairs(list) do counts[entry.category] = (counts[entry.category] or 0) + 1 end
    local out = {}
    for _, entry in ipairs(list) do
        if entry.value <= T.data.giveMax and counts[entry.category] > T.data.reserve then out[#out + 1] = entry end
    end
    table.sort(out, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        return a.full < b.full
    end)
    return out
end

function T.payList(inventory)
    local list = T.collect(inventory, function(category) return T.data.payCategories[category] == true end)
    table.sort(list, function(a, b)
        if a.value ~= b.value then return a.value < b.value end
        return a.full < b.full
    end)
    return list
end

function T.margin(level)
    local margins = T.data.marginByLevel
    level = math.floor(tonumber(level) or 0)
    if level < 0 then level = 0 elseif level > 5 then level = 5 end
    return margins[level]
end

function T.need(value, level)
    return math.ceil(value * T.margin(level) / 100)
end

function T.choosePay(pays, need)
    for _, entry in ipairs(pays) do
        if entry.value >= need then return { entry }, entry.value end
    end
    local out, sum = {}, 0
    for index = #pays, 1, -1 do
        if #out >= T.data.payLimit then break end
        out[#out + 1] = pays[index]
        sum = sum + pays[index].value
        if sum >= need then return out, sum end
    end
    return nil, sum
end

function T.pickGive(gives, uid)
    if #gives == 0 then return nil end
    local top = math.min(3, #gives)
    local roll = ProjectALife.TaskRules.hash("fbgive:" .. tostring(uid) .. ":" .. tostring(math.floor(FB.hours() / 24)))
    return gives[roll % top + 1]
end

function T.send(kind, container, item)
    if type(isServer) ~= "function" or isServer() ~= true then return end
    local fn = kind == "remove" and sendRemoveItemFromContainer or sendAddItemToContainer
    if type(fn) == "function" then pcall(fn, container, item) end
end

function T.add(container, item)
    return container:AddItem(item)
end

function T.move(item, from, to)
    if type(from.Remove) ~= "function" or type(to.AddItem) ~= "function" then return false end
    from:Remove(item)
    T.send("remove", from, item)
    local ok, received = pcall(T.add, to, item)
    if ok and received ~= nil then
        T.send("add", to, item)
        return true
    end
    from:AddItem(item)
    T.send("add", from, item)
    return false
end

function T.label(item)
    return tostring(T.call(item, "getDisplayName") or T.call(item, "getFullType") or "item")
end

function T.swap(give, pays, npcInv, playerInv)
    local done = {}
    if not T.move(give.item, npcInv, playerInv) then return false end
    done[1] = { item = give.item, from = npcInv, to = playerInv }
    for _, pay in ipairs(pays) do
        if T.move(pay.item, playerInv, npcInv) then
            done[#done + 1] = { item = pay.item, from = playerInv, to = npcInv }
        else
            for index = #done, 1, -1 do T.move(done[index].item, done[index].to, done[index].from) end
            T.metrics.rolledBack = T.metrics.rolledBack + 1
            return false
        end
    end
    return true
end

function T.inventories(shell, player)
    local npcInv = T.call(shell, "getInventory")
    local playerInv = T.call(player, "getInventory")
    return npcInv, playerInv
end

function T.gate(ctx)
    if ctx.shell == nil then return false, "no_shell" end
    local npcInv = T.call(ctx.shell, "getInventory")
    if npcInv == nil then return false, "no_inventory" end
    local facts = ctx.facts
    local gives = facts ~= nil and facts.fbGives or nil
    if gives == nil then
        gives = T.giveList(npcInv, ctx.profession)
        if facts ~= nil then facts.fbGives = gives end
    end
    if #gives == 0 then return false, "nothing" end
    return true
end

function T.handle(def, record, shell, player, ctx, now)
    T.metrics.quotes = T.metrics.quotes + 1
    local npcInv, playerInv = T.inventories(shell, player)
    if npcInv == nil or playerInv == nil then return nil end
    local level = tonumber(ctx.repLevel) or 0
    if ctx.group == "out" and level < 1 then
        T.metrics.cold = T.metrics.cold + 1
        return HS.say(ctx, "FB_TRADE.cold"), "answered"
    end
    local give = T.pickGive(T.giveList(npcInv, ctx.profession), record.uid)
    if give == nil then
        T.metrics.nothing = T.metrics.nothing + 1
        return HS.say(ctx, "FB_TRADE.nothing"), "answered"
    end
    local need = T.need(give.value, level)
    local pays = T.choosePay(T.payList(playerInv), need)
    if pays == nil then
        T.metrics.poor = T.metrics.poor + 1
        return HS.say(ctx, "FB_TRADE.poor"), "answered"
    end
    local label = T.label(give.item)
    local paid = {}
    for _, pay in ipairs(pays) do paid[#paid + 1] = T.label(pay.item) end
    if not T.swap(give, pays, npcInv, playerInv) then return nil end
    T.metrics.swaps = T.metrics.swaps + 1
    T.metrics.given = T.metrics.given + 1
    T.metrics.taken = T.metrics.taken + #pays
    T.reward(record, player, ctx)
    local text = HS.say(ctx, "FB_TRADE.ok")
    if text == nil then return nil end
    return text .. " [" .. T.data.lineVars.received .. ": " .. label .. "] [" .. T.data.lineVars.gave .. ": " .. table.concat(paid, ", ") .. "]", "answered"
end

function T.reward(record, player, ctx)
    FS.bump(record, player, 1, "Fair trade")
    local standing = ProjectALife.Standing
    local key = ProjectALife.Speech.playerKey(player)
    if standing ~= nil and type(standing.onDeed) == "function" and key ~= nil and record.factionId ~= nil then
        local token = "fbtrade:" .. tostring(record.uid) .. ":" .. tostring(math.floor(FB.hours() / 24))
        standing.onDeed("fair_trade", key, record.factionId, record.uid, token)
    end
end

function T.register()
    local row = T.data.row
    Hook.register({ id = row.id, text = row.text, impact = row.impact, risk = row.risk, tab = "Personal", priority = 40,
        experiment = "followb_trade", group = row.id, cooldownHours = T.data.cooldownHours, grp = T.data.groups,
        stances = { friendly = true, neutral = true }, tone = "important", gate = T.gate, handler = T.handle })
end

function T.qaLine()
    local m = T.metrics
    return "[ALIFE-QA] FollowBTrade: quotes=" .. m.quotes .. " swaps=" .. m.swaps .. " nothing=" .. m.nothing .. " poor=" .. m.poor
        .. " cold=" .. m.cold .. " rolledBack=" .. m.rolledBack
end

T.register()

return T
