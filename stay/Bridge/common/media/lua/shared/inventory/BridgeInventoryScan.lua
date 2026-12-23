BridgeInventoryScan = BridgeInventoryScan or {}
local S = BridgeInventoryScan

S.TTL = 6

S.stats = {
    builds = 0, hits = 0, misses = 0,
    lastMs = 0, maxMs = 0, lastError = nil,
}

local memo = setmetatable({}, { __mode = "k" })
local epoch = 0

local function nowMs()
    local f = getTimestampMs
    if type(f) ~= "function" then return 0 end
    local t = f()
    if type(t) == "number" then return t end
    return 0
end

local function tickNow()
    if Bridge ~= nil and tonumber(Bridge.tick) ~= nil then return tonumber(Bridge.tick) end
    if BridgeServer ~= nil and tonumber(BridgeServer.tick) ~= nil then return tonumber(BridgeServer.tick) end
    return 0
end

local function ttl()
    if BridgePerf ~= nil and type(BridgePerf.age) == "function" then
        return BridgePerf.age("items", S.TTL)
    end
    return S.TTL
end

local function seqNow()
    if Bridge ~= nil and tonumber(Bridge.itemsChangedSeq) ~= nil then
        return tonumber(Bridge.itemsChangedSeq)
    end
    return epoch
end

local function containerItems(container)
    if container ~= nil then return container:getItems() end
end

local function itemInnerInventory(item)
    if item ~= nil and item:IsInventoryContainer() then return item:getInventory() end
end

local function bodyInventory(body)
    if body ~= nil then return body:getInventory() end
end

local function getWornItems(body) return body:getWornItems() end
local function wornSize(worn) return worn:size() end
local function wornGet(worn, i) return worn:get(i) end
local function wornGetItemByIndex(worn, i) return worn:getItemByIndex(i) end
local function entryGetItem(entry) return entry:getItem() end
local function itemsGet(items, i) return items:get(i) end

local function wornSetOf(body)
    local set = {}
    if body == nil then return set end
    local okWorn, worn = pcall(getWornItems, body)
    if not okWorn or worn == nil then return set end
    local okSize, n = pcall(wornSize, worn)
    if not okSize or type(n) ~= "number" then return set end
    for i = 0, n - 1 do
        local entry = nil
        local ok, v = pcall(wornGet, worn, i)
        if ok and v ~= nil then entry = v end
        if entry == nil then
            local okIdx, idxEntry = pcall(wornGetItemByIndex, worn, i)
            if okIdx and idxEntry ~= nil then entry = idxEntry end
        end
        local item = entry
        if entry ~= nil then
            local okInner, inner = pcall(entryGetItem, entry)
            if okInner and inner ~= nil then item = inner end
        end
        if item ~= nil then set[item] = true end
    end
    return set
end

local function walkDirect(container, depth, seen, out, worn, skip, maxDepth)
    if container == nil or seen[container] then return end
    seen[container] = true
    local items = container:getItems()
    if items == nil then return end
    local n = items:size()
    for i = 0, n - 1 do
        local item = items:get(i)
        if item ~= nil then
            local omit = false
            if worn ~= nil and worn[item] then omit = true end
            if skip ~= nil and skip[item] then omit = true end
            if not omit then out[#out + 1] = item end
            local inner = nil
            if item:IsInventoryContainer() then inner = item:getInventory() end
            if inner ~= nil and (maxDepth == nil or depth < maxDepth) then
                walkDirect(inner, depth + 1, seen, out, worn, skip, maxDepth)
            end
        end
    end
end

local function walkScan(container, depth, seen, out, worn, skip, maxDepth)
    if container == nil or seen[container] then return end
    seen[container] = true
    local okItems, items = pcall(containerItems, container)
    if not okItems or items == nil then return end
    local n = items:size()
    for i = 0, n - 1 do
        local okItem, item = pcall(itemsGet, items, i)
        if okItem and item ~= nil then
            local omit = false
            if worn ~= nil and worn[item] then omit = true end
            if skip ~= nil and skip[item] then omit = true end
            if not omit then out[#out + 1] = item end
            local okInner, inner = pcall(itemInnerInventory, item)
            if okInner and inner ~= nil then
                if maxDepth == nil or depth < maxDepth then
                    walkScan(inner, depth + 1, seen, out, worn, skip, maxDepth)
                end
            end
        end
    end
end

local function walk(root, opts, out)
    if root == nil then return out end
    local excludeWorn = type(opts) == "table" and opts.excludeWorn == true
    local skip = type(opts) == "table" and opts.skip or nil
    local maxDepth = type(opts) == "table" and tonumber(opts.maxDepth) or nil
    local worn = excludeWorn and opts.wornSet or nil
    local seen = {}
    local ok = pcall(walkDirect, root, 0, seen, out, worn, skip, maxDepth)
    if not ok then
        for i = #out, 1, -1 do out[i] = nil end
        local safeSeen = {}
        pcall(walkScan, root, 0, safeSeen, out, worn, skip, maxDepth)
    end
    return out
end

local function runWalk(body, opts, out)
    return walk(bodyInventory(body), opts, out)
end

local function optsKey(opts)
    if type(opts) ~= "table" then return "d" end
    if type(opts.skip) == "table" then return nil end
    local parts = {}
    if opts.excludeWorn == true then parts[#parts + 1] = "w" end
    if tonumber(opts.maxDepth) ~= nil then parts[#parts + 1] = "m" .. tostring(math.floor(tonumber(opts.maxDepth))) end
    if #parts == 0 then return "d" end
    return table.concat(parts, ",")
end

function S.itemsFrom(container, opts)
    if container == nil then return {} end
    local o = opts
    if type(o) == "table" and o.excludeWorn == true and o.wornSet == nil then
        o = {}
        for k, v in pairs(opts) do o[k] = v end
        o.excludeWorn = false
    end
    local key = optsKey(o)
    local cacheable = key ~= nil and not (type(o) == "table" and o.wornSet ~= nil)
    local now = tickNow()
    local seq = seqNow()
    if cacheable then
        local slot = memo[container]
        local cached = slot ~= nil and slot[key] or nil
        if cached ~= nil and cached.seq == seq and now - cached.tick < ttl() then
            S.stats.hits = S.stats.hits + 1
            return cached.list
        end
    end
    local t0 = nowMs()
    local out = {}
    local ok, err = pcall(walk, container, o, out)
    if not ok then
        S.stats.lastError = tostring(err)
        return {}
    end
    if cacheable then
        local slot = memo[container]
        if slot == nil then
            slot = {}
            memo[container] = slot
        end
        slot[key] = { tick = now, seq = seq, list = out }
    end
    S.stats.builds = S.stats.builds + 1
    S.stats.misses = S.stats.misses + 1
    local ms = nowMs() - t0
    S.stats.lastMs = ms
    if ms > S.stats.maxMs then S.stats.maxMs = ms end
    return out
end

function S.items(body, opts)
    if body == nil then return {} end

    local now = tickNow()
    local seq = seqNow()
    local key = optsKey(opts)
    if key ~= nil then
        local slot = memo[body]
        local cached = slot ~= nil and slot[key] or nil
        if cached ~= nil and cached.seq == seq and now - cached.tick < ttl() then
            S.stats.hits = S.stats.hits + 1
            return cached.list
        end
    end

    local t0 = nowMs()
    local o = {}
    if type(opts) == "table" then
        for k, v in pairs(opts) do o[k] = v end
    end
    if o.excludeWorn == true and o.wornSet == nil then
        o.wornSet = wornSetOf(body)
    end

    local out = {}
    local ok, err = pcall(runWalk, body, o, out)
    if not ok then
        S.stats.lastError = tostring(err)
        return {}
    end

    if key ~= nil then
        local slot = memo[body]
        if slot == nil then
            slot = {}
            memo[body] = slot
        end
        slot[key] = { tick = now, seq = seq, list = out }
    end
    S.stats.builds = S.stats.builds + 1
    S.stats.misses = S.stats.misses + 1
    local ms = nowMs() - t0
    S.stats.lastMs = ms
    if ms > S.stats.maxMs then S.stats.maxMs = ms end
    return out
end

function S.containers(body, opts)
    if body == nil then return {} end
    local out = {}
    local seen = {}
    local maxDepth = type(opts) == "table" and tonumber(opts.maxDepth) or nil

    local function scan(container, depth)
        if container == nil or seen[container] then return end
        seen[container] = true
        out[#out + 1] = container

        local okItems, items = pcall(containerItems, container)
        if not okItems or items == nil then return end
        local n = items:size()
        for i = 0, n - 1 do
            local okItem, item = pcall(itemsGet, items, i)
            if okItem and item ~= nil then
                local okInner, inner = pcall(itemInnerInventory, item)
                if okInner and inner ~= nil then
                    if maxDepth == nil or depth < maxDepth then
                        scan(inner, depth + 1)
                    end
                end
            end
        end
    end

    pcall(scan, bodyInventory(body), 0)
    return out
end

function S.invalidate(reason)
    memo = setmetatable({}, { __mode = "k" })
    epoch = epoch + 1
end

function S.statsText()
    local s = S.stats
    return string.format("builds=%d hits=%d miss=%d ms=%.2f/%.2f err=%s",
        s.builds, s.hits, s.misses, s.lastMs, s.maxMs, tostring(s.lastError or "none"))
end

if Events ~= nil and Events.OnGameStart ~= nil then
    pcall(function() Events.OnGameStart.Add(function() S.invalidate("start") end) end)
end

if Events ~= nil and Events.OnCreatePlayer ~= nil then
    pcall(function() Events.OnCreatePlayer.Add(function() S.invalidate("start") end) end)
end
