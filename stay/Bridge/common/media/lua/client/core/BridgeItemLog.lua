Bridge = Bridge or {}
local CFG = Bridge.CFG
local log = Bridge.log
local vlog = Bridge.vlog
local warn = Bridge.warn
local split = Bridge.split
local decode = Bridge.decode
local dist2d = Bridge.dist2d
local ownerNearBody = Bridge.ownerNearBody
local tail = Bridge.tail
local isFragment = Bridge.isFragment
local sigOf = Bridge.sigOf
local perfAge = Bridge.perfAge
local bodyCacheOn = Bridge.bodyCacheOn
local zombieBodyVar = Bridge.zombieBodyVar
local zombieOutfitId = Bridge.zombieOutfitId
local aliveUncached = Bridge.aliveUncached
local engineState = Bridge.engineState
local traceState = Bridge.traceState
local handProbe = Bridge.handProbe
local probeT = Bridge.probeT
local probeAdd = Bridge.probeAdd
local setWant = Bridge.setWant
local outfitStore = Bridge.outfitStore
local checkInventoryWarning = Bridge.checkInventoryWarning
local updatePlayerBody = Bridge.updatePlayerBody
local carTick = Bridge.carTick
local driveTick = Bridge.driveTick

function Bridge.itemLabel(item)
    if item == nil then return nil end
    local kind = type(item)
    if kind ~= "table" and kind ~= "userdata" then return nil end
    local nm = nil
    if type(item.getName) == "function" then pcall(function() nm = item:getName() end) end
    if type(nm) ~= "string" or nm == "" then
        if type(item.getDisplayName) == "function" then pcall(function() nm = item:getDisplayName() end) end
    end
    if type(nm) == "string" and nm ~= "" then return nm end
    local t = nil
    if type(item.getType) == "function" then pcall(function() t = item:getType() end) end
    if type(t) == "string" and t ~= "" then
        local short = string.match(t, "%.([^%.]+)$") or t
        return string.gsub(short, "_", " ")
    end
    return nil
end

local function humanLabel(s)
    if type(s) ~= "string" or s == "" then return nil end
    local cleaned = string.gsub(s, "_", " ")
    cleaned = string.gsub(cleaned, "%d+", "")
    cleaned = string.gsub(cleaned, "%s+", " ")
    cleaned = string.gsub(cleaned, "^%s+", "")
    cleaned = string.gsub(cleaned, "%s+$", "")
    if cleaned == "" then return nil end
    return cleaned
end

local function spriteLike(s)
    if type(s) ~= "string" then return false end
    if string.find(s, "_%d") ~= nil then return true end
    if string.find(s, "^[%a]+$") ~= nil and #s > 16 then return true end
    return false
end

function Bridge.targetLabel(target)
    if type(target) ~= "table" then return Bridge.itemLabel(target) end
    local obj = target.obj
    if obj ~= nil then
        local nm = nil
        if type(obj.getObjectName) == "function" then pcall(function() nm = obj:getObjectName() end) end
        local clean = humanLabel(nm)
        if clean ~= nil then return clean end
        nm = nil
        if type(obj.getDisplayName) == "function" then pcall(function() nm = obj:getDisplayName() end) end
        clean = humanLabel(nm)
        if clean ~= nil then return clean end
        nm = nil
        if type(obj.getName) == "function" then pcall(function() nm = obj:getName() end) end
        if not spriteLike(nm) then
            clean = humanLabel(nm)
            if clean ~= nil then return clean end
        end
    end
    local item = target.item
    if item ~= nil then return Bridge.itemLabel(item) end
    if type(target.name) == "string" and target.name ~= "" then return target.name end
    return Bridge.itemLabel(target)
end

function Bridge.quiet()
    return Bridge.muteLines == true or Bridge.quietLines == true
end

function Bridge.itemLogAdd(kind, source, item)
    if kind == nil or source == nil or item == nil then return end
    if kind == "loot" and source ~= "area" and BridgeTask ~= nil and BridgeTask.kind == "lootArea" then return end
    local n = 1
    if type(item.getCount) == "function" then pcall(function() n = tonumber(item:getCount()) or 1 end) end
    local name = nil
    if type(Bridge.itemLabel) == "function" then name = Bridge.itemLabel(item) end
    local t = nil
    if type(item.getType) == "function" then pcall(function() t = item:getType() end) end
    if name == nil then name = t end
    if name == nil then return end
    if t == nil then t = name end
    local key = kind .. "|" .. source
    local batch = Bridge.lootBatch[key]
    if batch == nil then
        batch = { kind = kind, source = source, entries = {}, order = {}, at = Bridge.time or 0 }
        Bridge.lootBatch[key] = batch
    end
    batch.at = Bridge.time or 0
    local entry = batch.entries[t]
    if entry == nil then
        entry = { n = 0, name = name }
        batch.entries[t] = entry
        batch.order[#batch.order + 1] = t
    end
    entry.n = entry.n + n
end

function Bridge.itemLogFlush(kind, source)
    local key = kind .. "|" .. source
    local batch = Bridge.lootBatch[key]
    if batch == nil then return end
    Bridge.lootBatch[key] = nil
    local order = {}
    local total = 0
    for i = 1, #batch.order do
        local entry = batch.entries[batch.order[i]]
        if entry ~= nil then
            order[#order + 1] = entry
            total = total + entry.n
        end
    end
    table.sort(order, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return tostring(a.name) < tostring(b.name)
    end)
    local bits = {}
    for i = 1, #order do
        bits[#bits + 1] = tostring(order[i].n) .. "x " .. tostring(order[i].name)
    end
    if #bits == 0 then return end
    local list = table.concat(bits, ", ")
    local text
    if kind == "loot" and source == "area" then
        text = "area " .. tostring(total) .. " items: " .. list
    elseif kind == "deposit" then
        text = tostring(source) .. " " .. tostring(total) .. " items: " .. list
    else
        text = tostring(source) .. " " .. list
    end
    Bridge.noteEvent(kind, text)
end

function Bridge.lootAdd(source, item)
    return Bridge.itemLogAdd("loot", source, item)
end

function Bridge.lootFlush(source)
    return Bridge.itemLogFlush("loot", source)
end

function Bridge.lootClear(source)
    Bridge.lootBatch["loot|" .. tostring(source)] = nil
end

function Bridge.depositAdd(source, item)
    if type(log) == "function" then
        local t = nil
        if item ~= nil and type(item.getType) == "function" then pcall(function() t = item:getType() end) end
        log("deposit add " .. tostring(source) .. " " .. tostring(t))
    end
    return Bridge.itemLogAdd("deposit", source, item)
end

function Bridge.depositFlush(source)
    return Bridge.itemLogFlush("deposit", source)
end

function Bridge.depositFlushAll()
    local keys = {}
    for key, batch in pairs(Bridge.lootBatch) do
        if batch.kind == "deposit" then keys[#keys + 1] = key end
    end
    for i = 1, #keys do
        local batch = Bridge.lootBatch[keys[i]]
        if batch ~= nil then Bridge.itemLogFlush(batch.kind, batch.source) end
    end
end

function Bridge.depositClearAll()
    local keys = {}
    for key, batch in pairs(Bridge.lootBatch) do
        if batch.kind == "deposit" then keys[#keys + 1] = key end
    end
    for i = 1, #keys do Bridge.lootBatch[keys[i]] = nil end
end

function Bridge.lootFlushTick()
    local now = Bridge.time or 0
    local due = {}
    for key, batch in pairs(Bridge.lootBatch) do
        if batch.kind == "loot" and batch.source ~= "area" and (now - (batch.at or now)) >= 18000 then
            due[#due + 1] = key
        end
    end
    for i = 1, #due do
        local batch = Bridge.lootBatch[due[i]]
        if batch ~= nil then Bridge.itemLogFlush(batch.kind, batch.source) end
    end
end

function Bridge.lootFlushIfIdle(source, character, current)
    local n = 0
    local checked = false
    if BridgeQueue ~= nil and type(BridgeQueue.jobs) == "table" then
        checked = true
        for i = 1, #BridgeQueue.jobs do
            local a = BridgeQueue.jobs[i]
            if a ~= nil and a ~= current and (a.bridgeStays == true or a.bridgeOwn == true) then
                n = n + 1
            end
        end
    end
    if n == 0 and type(ISTimedActionQueue) == "table" and type(ISTimedActionQueue.getTimedActionQueue) == "function" then
        local q = nil
        local ok = pcall(function() q = ISTimedActionQueue.getTimedActionQueue(character) end)
        if ok and q ~= nil and q.queue ~= nil then
            checked = true
            for i = 1, #q.queue do
                local a = q.queue[i]
                if a ~= nil and a ~= current and (a.bridgeStays == true or a.bridgeHers == true
                        or a.Type == "ISInventoryTransferAction") then
                    n = n + 1
                end
            end
        end
    end
    if checked and n == 0 then Bridge.lootFlush(source) end
end

function Bridge.depositFlushIfIdle(source, character, current)
    local n = 0
    local checked = false
    if BridgeQueue ~= nil and type(BridgeQueue.jobs) == "table" then
        checked = true
        for i = 1, #BridgeQueue.jobs do
            local a = BridgeQueue.jobs[i]
            if a ~= nil and a ~= current and (a.bridgeStays == true or a.bridgeOwn == true) then
                n = n + 1
            end
        end
    end
    if n == 0 and type(ISTimedActionQueue) == "table" and type(ISTimedActionQueue.getTimedActionQueue) == "function" then
        local q = nil
        local ok = pcall(function() q = ISTimedActionQueue.getTimedActionQueue(character) end)
        if ok and q ~= nil and q.queue ~= nil then
            checked = true
            for i = 1, #q.queue do
                local a = q.queue[i]
                if a ~= nil and a ~= current and (a.bridgeStays == true or a.bridgeHers == true
                        or a.Type == "ISInventoryTransferAction") then
                    n = n + 1
                end
            end
        end
    end
    if checked and n == 0 then Bridge.depositFlush(source) end
end
