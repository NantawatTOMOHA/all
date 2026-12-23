BridgeHomeCache = BridgeHomeCache or {}

local C = BridgeHomeCache

local HOME_CAP = 400
local HOME_TTL = 120

local builtAt, builtSeq, builtKey = nil, nil, nil
local builtPerFloor, builtTotal = 0, 0
local list, entries, byCont = nil, nil, nil
local itemsDirty = false
local builds, lastReason = 0, nil

local function log(text)
    if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeHomeCache] " .. tostring(text)) end
end

local function allFloorsOn()
    if BridgeData == nil or Bridge == nil then return false end
    return BridgeData.optionOf(Bridge.store, "homeAllFloors") == true
end

local function bodyFloor()
    local bz = nil
    pcall(function()
        local b = Bridge ~= nil and Bridge.body or nil
        if b ~= nil then bz = math.floor(b:getZ()) end
    end)
    return bz
end

local function floorList(h)
    local out = {}
    if h == nil then return out end
    local floors = nil
    if BridgeHome ~= nil and type(BridgeHome.includedFloors) == "function" then
        local ok, res = pcall(BridgeHome.includedFloors, h, allFloorsOn())
        if ok and type(res) == "table" then floors = res end
    end
    if floors == nil or #floors == 0 then floors = { h.z } end
    local base = bodyFloor() or h.z
    for i = 1, #floors do out[#out + 1] = floors[i] end
    table.sort(out, function(a, c)
        local da, dc = math.abs(a - base), math.abs(c - base)
        if da == dc then return a > c end
        return da < dc
    end)
    return out
end

local function homeKey(h, floors)
    local base = nil
    if BridgeHome ~= nil and type(BridgeHome.homeKey) == "function" then
        local ok, res = pcall(BridgeHome.homeKey, h)
        if ok and type(res) == "string" then base = res end
    end
    if base == nil and type(h) == "table" then
        base = string.format("%s:%s:%s:%s:%s", tostring(h.x), tostring(h.y),
            tostring(h.z), tostring(h.w), tostring(h.h))
    end
    base = tostring(base)
    local parts = {}
    for i = 1, #(floors or {}) do parts[i] = tostring(floors[i]) end
    return base .. "|" .. tostring(allFloorsOn()) .. "|" .. table.concat(parts, ",")
end

local function ttl()
    if BridgePerf ~= nil and type(BridgePerf.age) == "function" then
        return BridgePerf.age("homeItems", HOME_TTL)
    end
    return HOME_TTL
end

local function seq()
    return tonumber(Bridge ~= nil and Bridge.itemsChangedSeq) or 0
end

local function now()
    return tonumber(Bridge ~= nil and Bridge.time) or 0
end

local function currentHome()
    local h = nil
    pcall(function() h = BridgeHome ~= nil and BridgeHome.get() or nil end)
    return h
end

local function buildingOk(h, x, y, z, cache)
    if h == nil or h.bld == nil then return true end
    local key = tostring(x) .. ":" .. tostring(y) .. ":" .. tostring(z)
    local hit = cache[key]
    if hit ~= nil then return hit end
    local sq = nil
    pcall(function()
        local cell = getCell()
        if cell ~= nil then sq = cell:getGridSquare(x, y, z) end
    end)
    local ok = BridgeData.homeBuildingOk(h, sq)
    cache[key] = ok
    return ok
end

local function buildList(h, floors, perFloorCap, totalCap)
    local out, seen, bldCache = {}, {}, {}
    for index = 1, #floors do
        if #out >= totalCap then break end
        local z = floors[index]
        local rect = { x1 = h.x, y1 = h.y, x2 = h.x + h.w - 1, y2 = h.y + h.h - 1, z = z }
        local left = math.min(perFloorCap, totalCap - #out)
        local targets = nil
        if BridgeWorkSelect ~= nil and type(BridgeWorkSelect.lootTargets) == "function" then
            local ok, res = pcall(BridgeWorkSelect.lootTargets, rect, left)
            if ok then targets = res end
        end
        if type(targets) == "table" then
            for j = 1, #targets do
                local t = targets[j]
                if #out >= totalCap then break end
                if t ~= nil and t.cont ~= nil and not seen[t.cont]
                        and buildingOk(h, t.x, t.y, t.z, bldCache) then
                    seen[t.cont] = true
                    out[#out + 1] = t
                end
            end
        end
    end
    return out
end

local function buildItems()
    local e, bc = {}, {}
    if list ~= nil then
        for i = 1, #list do
            local t = list[i]
            local cont = t.cont
            if cont ~= nil then
                local items = nil
                pcall(function() items = cont:getItems() end)
                if items ~= nil then
                    local bucket = bc[cont]
                    if bucket == nil then
                        bucket = {}
                        bc[cont] = bucket
                    end
                    for j = 0, items:size() - 1 do
                        local it = items:get(j)
                        if it ~= nil then
                            local rec = { item = it, cont = cont, x = t.x, y = t.y, z = t.z }
                            e[#e + 1] = rec
                            bucket[#bucket + 1] = rec
                        end
                    end
                end
            end
        end
    end
    entries, byCont = e, bc
    itemsDirty = false
end

local function fresh(key)
    if builtKey == nil or builtKey ~= key then return false end
    if builtAt == nil then return false end
    if (now() - builtAt) >= ttl() then return false end
    return true
end

local function ensureBuild(perFloorCap, totalCap, force)
    local h = currentHome()
    if h == nil then
        list, entries, byCont = nil, nil, nil
        builtAt, builtSeq, builtKey = nil, nil, nil
        builtPerFloor, builtTotal = 0, 0
        return false
    end
    local floors = floorList(h)
    local key = homeKey(h, floors)
    local pf = tonumber(perFloorCap) or HOME_CAP
    local tc = tonumber(totalCap) or (pf * math.max(1, #floors))
    if pf < 1 then pf = 1 end
    if tc < 1 then tc = 1 end
    local stale = force == true or not fresh(key)
    if stale then
        list = buildList(h, floors, pf, tc)
        itemsDirty = true
        builtAt, builtSeq, builtKey = now(), seq(), key
        builtPerFloor, builtTotal = pf, tc
        builds = builds + 1
        return true
    end
    if pf > builtPerFloor or tc > builtTotal then
        list = buildList(h, floors, pf, tc)
        itemsDirty = true
        builtAt, builtSeq = now(), seq()
        builtPerFloor, builtTotal = pf, tc
        builds = builds + 1
        return true
    end
    if entries == nil then
        itemsDirty = true
    elseif builtSeq ~= seq() then
        builtSeq = seq()
        itemsDirty = true
    end
    return false
end

function C.invalidate(reason)
    list, entries, byCont = nil, nil, nil
    itemsDirty = true
    builtAt, builtSeq, builtKey = nil, nil, nil
    builtPerFloor, builtTotal = 0, 0
    lastReason = tostring(reason or "invalidate")
end

function C.targets(perFloorCap, totalCap, force)
    ensureBuild(perFloorCap, totalCap, force == true)
    if list == nil then return nil end
    local tc = tonumber(totalCap) or builtTotal
    if tc >= #list then return list end
    local out = {}
    for i = 1, tc do out[i] = list[i] end
    return out
end

function C.items(force, perFloorCap, totalCap)
    ensureBuild(perFloorCap, totalCap, force == true)
    if list == nil then return nil, nil end
    if itemsDirty or entries == nil then buildItems() end
    if entries == nil then return nil, nil end
    return entries, byCont
end

function C.dropEntry(rec)
    if entries == nil or rec == nil then return end
    for i = #entries, 1, -1 do
        if entries[i] == rec then
            table.remove(entries, i)
            break
        end
    end
    local bucket = byCont ~= nil and byCont[rec.cont] or nil
    if bucket ~= nil then
        for i = #bucket, 1, -1 do
            if bucket[i] == rec then
                table.remove(bucket, i)
                break
            end
        end
    end
end

function C.dropItem(item)
    if entries == nil or item == nil then return end
    for i = #entries, 1, -1 do
        if entries[i].item == item then
            C.dropEntry(entries[i])
            return
        end
    end
end

function C.statusText()
    local age = 0
    if builtAt ~= nil then age = math.max(0, now() - builtAt) end
    return string.format("homecache builds=%d age=%d seq=%d containers=%d items=%d cap=%d reason=%s",
        builds, age, seq(), list ~= nil and #list or 0, entries ~= nil and #entries or 0,
        builtTotal, tostring(lastReason or "none"))
end

function C.reset()
    C.invalidate("reset")
    builds = 0
    return C.statusText()
end

function C.selftest()
    local fails, checks = {}, 0
    local function check(name, cond)
        checks = checks + 1
        if not cond then fails[#fails + 1] = name end
    end
    local h = { x = 1, y = 2, z = 0, w = 3, h = 4 }
    check("key-stable", homeKey(h, { 0 }) == homeKey(h, { 0 }))
    check("key-floors", homeKey(h, { 0 }) ~= homeKey(h, { 0, 1 }))
    check("ttl", ttl() >= 1)
    if #fails == 0 then return string.format("homecache selftest PASS (%d checks)", checks) end
    return string.format("homecache selftest FAIL (%d of %d): %s", #fails, checks, table.concat(fails, "; "))
end

log("loaded")
