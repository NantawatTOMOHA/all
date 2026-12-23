










BridgeWash = BridgeWash or {}
BridgeWash.state = "idle"
BridgeWash.sink = nil
BridgeWash.spot = nil
BridgeWash.since = 0
BridgeWash.info = "none"
BridgeWash.queue = nil
BridgeWash.best = nil
BridgeWash.progressAt = 0

local RADIUS = 15
local GO_TICKS = 1800
local STALL_TICKS = 240
local WASH_TICKS = 420
local REACH = 1.6
local OTHER_HOUSE = 225

local function log(text) if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeWash] " .. tostring(text)) end end
local function warn(text) print("[BridgeWash] " .. tostring(text)) end

BridgeWash.DEBUG = false

local function dbg(text)
    if BridgeWash.DEBUG then
        print("[BridgeWash] " .. tostring(text))
    end
end





function BridgeWash.sayLine(pool, fallbackKey)
    local text = nil
    pcall(function()
        if BridgeMoments ~= nil and BridgeMoments.line ~= nil then text = BridgeMoments.line(pool) end
    end)
    if text ~= nil and text ~= "" then
        if Bridge ~= nil and type(Bridge.speakJobText) == "function" then
            Bridge.speakJobText(text)
        else
            Bridge.speakText(text)
        end
    elseif Bridge ~= nil and type(Bridge.speakJob) == "function" then
        Bridge.speakJob(fallbackKey)
    else
        Bridge.speak(fallbackKey)
    end
end

local function sayWash(pool, key)
    BridgeWash.sayLine(pool, key)
end



local function washWhat(body)
    local g = BridgeWash.dirtyGear(body)
    local mine = (g.skin or 0) > 0
    local things = #g.cloth + #g.blood + #g.rags > 0
    if mine and things then return "Both" end
    if mine then return "Self" end
    return "Clothes"
end

local function dist(a, x, y)
    local dx, dy = a:getX() - x, a:getY() - y
    return math.sqrt(dx * dx + dy * dy)
end


BridgeWash.RAGS = {
    ["Base.BandageDirty"] = "Base.Bandage", ["Base.RippedSheetsDirty"] = "Base.RippedSheets",
    ["Base.DenimStripsDirty"] = "Base.DenimStrips", ["Base.LeatherStripsDirty"] = "Base.LeatherStrips",
}


local function wornList(body)
    local out = {}
    pcall(function()
        local worn = body:getWornItems()
        for i = 0, worn:size() - 1 do
            local it = worn:getItemByIndex(i)
            if it ~= nil then out[#out + 1] = it end
        end
    end)
    return out
end

local function handList(body)
    local out = {}
    pcall(function()
        local p = body:getPrimaryHandItem()
        local s = body:getSecondaryHandItem()
        if p ~= nil then out[#out + 1] = p end
        if s ~= nil and s ~= p then out[#out + 1] = s end
    end)
    return out
end

local function gearList(body, scope)
    local worn = wornList(body)
    local hands = handList(body)
    if scope == "inventory" then
        local skip = {}
        for _, it in ipairs(worn) do skip[it] = true end
        for _, it in ipairs(hands) do skip[it] = true end
        return BridgeInventoryScan.items(body, { skip = skip })
    end
    local out = {}
    for _, it in ipairs(worn) do out[#out + 1] = it end
    for _, it in ipairs(hands) do out[#out + 1] = it end
    if scope ~= "self" then
        local skip = {}
        for _, it in ipairs(worn) do skip[it] = true end
        for _, it in ipairs(hands) do skip[it] = true end
        for _, it in ipairs(BridgeInventoryScan.items(body, { skip = skip })) do out[#out + 1] = it end
    end
    return out
end


local function clothDirt(item)
    local isCloth = false
    pcall(function() isCloth = instanceof(item, "Clothing") or instanceof(item, "InventoryContainer") end)
    if not isCloth then return nil end
    local blood, dirt = 0, 0
    pcall(function()
        local parts = BloodClothingType.getCoveredParts(item:getBloodClothingType())
        if parts == nil then return end
        for j = 0, parts:size() - 1 do
            local part = parts:get(j)
            blood = blood + item:getBlood(part)
            dirt = dirt + item:getDirt(part)
        end
    end)
    return blood, dirt
end


local function bloodLevel(item)
    local b = 0
    pcall(function() b = item:getBloodLevel() or 0 end)
    return b
end


function BridgeWash.dirtyGear(body, scope)
    local out = { skin = 0, cloth = {}, blood = {}, rags = {} }
    if scope ~= "inventory" then
        pcall(function()
            local visual = body:getHumanVisual()
            for i = 1, BloodBodyPartType.MAX:index() do
                local part = BloodBodyPartType.FromIndex(i - 1)
                if visual:getBlood(part) + visual:getDirt(part) > 0 then out.skin = out.skin + 1 end
            end
        end)
    end
    local seen = {}
    for _, it in ipairs(gearList(body, scope)) do
        if it ~= nil and not seen[it] then
            seen[it] = true
            local full = nil
            pcall(function() full = it:getFullType() end)
            if full ~= nil and BridgeWash.RAGS[full] ~= nil then
                out.rags[#out.rags + 1] = it
            else
                local blood, dirt = clothDirt(it)
                if blood ~= nil then
                    if blood + dirt > 0 then out.cloth[#out.cloth + 1] = it end
                elseif bloodLevel(it) > 0 then
                    out.blood[#out.blood + 1] = it
                end
            end
        end
    end
    return out
end


function BridgeWash.dirtyParts(body, scope)
    local g = BridgeWash.dirtyGear(body, scope)
    return g.skin + #g.cloth + #g.blood + #g.rags
end


BridgeWash.SOAP_SPEED = 0.5
BridgeWash.SOAP_TYPES = { ["Base.Soap"] = true, ["Base.Soap2"] = true }

local function soapItem(item)
    if item == nil then return false end
    local ok = false
    pcall(function()
        local full = item:getFullType()
        if full ~= nil then
            ok = BridgeWash.SOAP_TYPES[full] == true
                or string.find(string.lower(tostring(full)), "soap", 1, true) ~= nil
        end
    end)
    return ok
end
BridgeWash.soapItem = soapItem

local soapBody, soapSeq, soapValue = nil, nil, nil

function BridgeWash.hasSoap(body)
    if body == nil then return false end
    local seq = Bridge ~= nil and tonumber(Bridge.itemsChangedSeq) or 0
    if soapBody == body and soapSeq == seq and soapValue ~= nil then return soapValue end
    local found = false
    pcall(function()
        local items = body:getInventory():getAllEvalRecurse(soapItem)
        found = items ~= nil and items:size() > 0
    end)
    soapBody, soapSeq, soapValue = body, seq, found
    return found
end

function BridgeWash.washTicks(body)
    local base = WASH_TICKS
    if BridgeWash.hasSoap(body) then
        base = math.max(1, math.floor(base * (BridgeWash.SOAP_SPEED or 0.5)))
    end
    return base
end

function BridgeWash.waterNeeded(body, tainted, scope)
    if body == nil then return 0 end
    local g = BridgeWash.dirtyGear(body, scope)
    local total = g.skin or 0
    for _, item in ipairs(g.cloth) do
        local blood, dirt = clothDirt(item)
        if blood ~= nil then total = total + math.ceil(4 + blood * 3 + dirt) end
    end
    for _, item in ipairs(g.blood) do
        total = total + math.ceil(4 + bloodLevel(item) * 3)
    end
    if not tainted then total = total + #g.rags end
    return total
end

function BridgeWash.safeCall(o, name, ...)
    if o == nil then return nil end
    local args = { n = select("#", ...), ... }
    local m = nil
    pcall(function() m = o[name] end)
    if type(m) ~= "function" then return nil end
    local r = nil
    pcall(function() r = m(o, unpack(args, 1, args.n)) end)
    return r
end

function BridgeWash.objInfo(o)
    if o == nil then return "nil" end
    local flags = {}
    local function try(name)
        local is = false
        if instanceof ~= nil then pcall(function() is = instanceof(o, name) end) end
        if is then flags[#flags + 1] = name end
    end
    try("IsoWorldInventoryObject")
    try("IsoThumpable")
    try("IsoObject")
    local hw = BridgeWash.safeCall(o, "hasWater")
    local hf = BridgeWash.safeCall(o, "hasFluid")
    local amt = BridgeWash.safeCall(o, "getFluidAmount")
    local fc = BridgeWash.safeCall(o, "getFluidContainer")
    local fcws = "nil"
    if fc ~= nil then fcws = tostring(BridgeWash.safeCall(fc, "isWaterSource")) end
    return string.format("%s classes=%s hasWater=%s hasFluid=%s amount=%s fcWater=%s",
        tostring(o), table.concat(flags, "|"), tostring(hw), tostring(hf), tostring(amt), fcws)
end

function BridgeWash.isWaterFluid(fc)
    if fc == nil then return false end
    if BridgeWash.safeCall(fc, "isWaterSource") == true then return true end
    local water = false
    pcall(function()
        water = BridgeWash.safeCall(fc, "contains", Fluid.Water) == true
            or (Fluid.TaintedWater ~= nil and BridgeWash.safeCall(fc, "contains", Fluid.TaintedWater) == true)
    end)
    return water
end

function BridgeWash.isWaterObject(o)
    if o == nil then return false end
    local custom = nil
    local props = BridgeWash.safeCall(o, "getProperties")
    if props ~= nil then custom = BridgeWash.safeCall(props, "get", "CustomName") end
    if custom == "Dispenser" then return true end
    local fc = BridgeWash.safeCall(o, "getFluidContainer")
    if fc ~= nil then
        if BridgeWash.isWaterFluid(fc) then return true end
        if BridgeWash.safeCall(o, "hasWater") == true then return true end
        return false
    end
    if BridgeWash.safeCall(o, "hasWater") == true then return true end
    return false
end

function BridgeWash.waterUnits(o)
    if o == nil then return 0 end
    local amt = BridgeWash.safeCall(o, "getFluidAmount")
    if type(amt) ~= "number" or amt <= 0 then
        local fc = BridgeWash.safeCall(o, "getFluidContainer")
        if fc ~= nil then amt = BridgeWash.safeCall(fc, "getAmount") end
    end
    if type(amt) ~= "number" then amt = 0 end
    return amt
end

function BridgeWash.waterSquare(square)
    local wet = false
    pcall(function()
        if square == nil then return end
        local w = square:getWater()
        wet = w ~= nil and w:isValid() == true
    end)
    return wet
end

function BridgeWash.waterProxy(square)
    local proxy = {}
    proxy.getSquare = function() return square end
    proxy.getName = function() return getText("ContextMenu_WaterName") end
    proxy.isTaintedWater = function() return false end
    proxy.getFluidAmount = function() return 99999 end
    proxy.getFluidContainer = function() return nil end
    proxy.transferFluidTo = function() end
    proxy.transmitModData = function() end
    proxy.useFluid = function() return 1 end
    return proxy
end

function BridgeWash.waterOn(square)
    local found = nil
    if square == nil then return nil end
    pcall(function()
        local objects = square:getObjects()
        for i = 0, objects:size() - 1 do
            local o = objects:get(i)
            if BridgeWash.isWaterObject(o) then
                if found == nil then found = o end
                dbg("waterOn " .. BridgeWash.objInfo(o))
            end
        end
    end)
    if found == nil and BridgeWash.waterSquare(square) then
        found = BridgeWash.waterProxy(square)
        dbg("waterOn natural water square " .. tostring(square:getX()) .. "," .. tostring(square:getY()))
    end
    return found
end


function BridgeWash.isFeedingTrough(o)
    if o == nil then return false end
    local yes = false
    pcall(function() yes = instanceof(o, "IsoFeedingTrough") == true end)
    return yes
end

function BridgeWash.waterRank(o)
    if o == nil then return 4 end
    local text = ""
    local function add(s)
        if type(s) == "string" and s ~= "" then text = text .. " " .. string.lower(s) end
    end
    pcall(function() add(o:getName()) end)
    pcall(function() add(o:getType()) end)
    pcall(function() add(o:getObjectName()) end)
    pcall(function()
        local spr = o:getSprite()
        if spr ~= nil then add(spr:getName()) end
    end)
    local props = BridgeWash.safeCall(o, "getProperties")
    if props ~= nil then add(BridgeWash.safeCall(props, "get", "CustomName")) end
    if string.find(text, "well", 1, true) ~= nil then return 2 end
    if string.find(text, "sink", 1, true) ~= nil or string.find(text, "tap", 1, true) ~= nil
            or string.find(text, "bath", 1, true) ~= nil or string.find(text, "toilet", 1, true) ~= nil
            or o.bridgeTap == true then
        return 3
    end
    if type(o.getFluidContainer) ~= "function" then return 4 end
    local fc = BridgeWash.safeCall(o, "getFluidContainer")
    if fc == nil then return 1 end
    return 4
end


local waterListBody, waterListKey, waterListTick, waterListOut = nil, nil, nil, nil
local WATER_LIST_TTL = 60
local function copyWaterList(src)
    local out = {}
    for i = 1, #(src or {}) do out[i] = src[i] end
    return out
end

function BridgeWash.waterList(body, centre, radius, rect, noProxy)
    local nowTick = Bridge ~= nil and tonumber(Bridge.tick) or nil
    local key = nil
    if body ~= nil then
        local r = radius or RADIUS
        local bx = math.floor(body:getX() or 0)
        local by = math.floor(body:getY() or 0)
        if rect ~= nil then
            key = "r|" .. tostring(rect.x1) .. ":" .. tostring(rect.y1) .. ":"
                .. tostring(rect.x2) .. ":" .. tostring(rect.y2) .. ":" .. tostring(rect.z)
                .. "|" .. tostring(r)
        else
            local cx, cy = bx, by
            if centre ~= nil then
                cx = math.floor(tonumber(centre.x) or bx)
                cy = math.floor(tonumber(centre.y) or by)
            end
            key = "c|" .. cx .. ":" .. cy .. "|" .. tostring(r)
        end
        if nowTick ~= nil and waterListBody == body and waterListKey == key
                and waterListTick ~= nil and (nowTick - waterListTick) < WATER_LIST_TTL
                and waterListOut ~= nil then
            return copyWaterList(waterListOut)
        end
    end
    local list = {}
    local proxies = {}
    local ranked = centre ~= nil or rect ~= nil
    pcall(function()
        local cell = getCell()
        local bx, by, bz = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())
        local home = nil
        pcall(function() local sq = body:getCurrentSquare() if sq ~= nil then home = sq:getBuilding() end end)
        local r = radius or RADIUS
        local scanZ = bz
        if rect ~= nil and rect.z ~= nil then scanZ = math.floor(rect.z) end
        local cx, cy = bx, by
        if rect == nil and centre ~= nil then
            cx = math.floor(tonumber(centre.x) or bx)
            cy = math.floor(tonumber(centre.y) or by)
        end
        local xs, ys = {}, {}
        if rect ~= nil then
            for x = rect.x1, rect.x2 do xs[#xs + 1] = x end
            for y = rect.y1, rect.y2 do ys[#ys + 1] = y end
        else
            for d = -r, r do
                xs[#xs + 1] = cx + d
                ys[#ys + 1] = cy + d
            end
        end
        for xi = 1, #xs do
            for yi = 1, #ys do
                local x, y = xs[xi], ys[yi]
                local sq = cell:getGridSquare(x, y, scanZ)
                if sq ~= nil then
                    local objects = sq:getObjects()
                    local added = false
                    for i = 0, objects:size() - 1 do
                        local o = objects:get(i)
                        local trough = BridgeWash.isFeedingTrough(o)
                        local wet = false
                        if not trough then
                            pcall(function()
                                wet = BridgeWash.isWaterObject(o) and (o:getFluidAmount() or 0) > 0
                            end)
                        else
                            added = true
                        end
                        if wet and not trough then
                            local d
                            if rect ~= nil then
                                d = (x - bx) ^ 2 + (y - by) ^ 2
                            else
                                d = (x - cx) ^ 2 + (y - cy) ^ 2
                            end
                            local house = nil
                            pcall(function() house = sq:getBuilding() end)
                            if house ~= home then d = d + OTHER_HOUSE end
                            local rank = BridgeWash.waterRank(o)
                            list[#list + 1] = { o = o, d = d, rank = rank }
                            added = true
                            if BridgeWash.DEBUG or (Bridge ~= nil and Bridge.verbose == true) then
                                dbg(string.format("waterEntry d2=%.1f rank=%s obj=%s", d, tostring(rank), BridgeWash.objInfo(o)))
                            end
                        end
                    end
                    if ranked and not added and BridgeWash.waterSquare(sq) then
                        local pd
                        if rect ~= nil then
                            pd = (x - bx) ^ 2 + (y - by) ^ 2
                        else
                            pd = (x - cx) ^ 2 + (y - cy) ^ 2
                        end
                        proxies[#proxies + 1] = { o = BridgeWash.waterProxy(sq), d = pd, rank = 1 }
                        if BridgeWash.DEBUG or (Bridge ~= nil and Bridge.verbose == true) then
                            dbg(string.format("waterProxy d2=%.1f x=%d y=%d z=%d", pd, x, y, scanZ))
                        end
                    end
                end
            end
        end
    end)
    if ranked and #list == 0 and not noProxy then
        for i = 1, #proxies do list[#list + 1] = proxies[i] end
    end
    if ranked then
        table.sort(list, function(a, b)
            if a.rank ~= b.rank then return a.rank < b.rank end
            return a.d < b.d
        end)
    else
        table.sort(list, function(a, b) return a.d < b.d end)
    end
    if body ~= nil and nowTick ~= nil and key ~= nil then
        waterListBody, waterListKey, waterListTick, waterListOut = body, key, nowTick, list
    end
    return copyWaterList(list)
end


function BridgeWash.findWater(body)
    local list = BridgeWash.waterList(body)
    return list[1] and list[1].o or nil
end


function BridgeWash.fillCompatible(item, fluid)
    if item == nil then return false end
    fluid = fluid or Fluid.Water
    local ok = false
    pcall(function()
        local fc = item:getFluidContainer()
        if fc == nil then return end
        if item:canStoreWater() ~= true then return end
        if fc:canAddFluid(fluid) ~= true then return end
        if fc:getAmount() > 0 then
            if fluid == Fluid.Water then
                local water = false
                pcall(function()
                    water = fc:contains(Fluid.Water) == true
                        or (Fluid.TaintedWater ~= nil and fc:contains(Fluid.TaintedWater) == true)
                end)
                if not water then return end
            else
                if fc:contains(fluid) ~= true then return end
            end
        end
        ok = true
    end)
    return ok
end

function BridgeWash.isFillable(item, fluid)
    if not BridgeWash.fillCompatible(item, fluid) then return false end
    local room = false
    pcall(function() room = item:getFluidContainer():getFreeCapacity() > 0 end)
    return room
end

function BridgeWash.fillables(body, fluid)
    local out = {}
    local candidates = 0
    if body == nil then return out, candidates end
    pcall(function()
        for _, it in ipairs(BridgeInventoryScan.items(body, { excludeWorn = true })) do
            if BridgeWash.fillCompatible(it, fluid) then
                candidates = candidates + 1
                if BridgeWash.isFillable(it, fluid) then out[#out + 1] = it end
            end
        end
    end)
    return out, candidates
end

function BridgeWash.fuelUnits(obj)
    if obj == nil then return 0 end
    local n = nil
    pcall(function() n = tonumber(obj:getPipedFuelAmount()) end)
    return n or 0
end

function BridgeWash.isFuelSource(obj)
    if obj == nil then return false end
    local has = false
    pcall(function() has = obj:hasProperty("fuelAmount") == true end)
    if has then return true end
    return BridgeWash.fuelUnits(obj) > 0
end

function BridgeWash.fuelPower(sq)
    if sq == nil then return false end
    if type(sq.hasGridPower) ~= "function" then return true end
    local grid = false
    pcall(function() grid = sq:hasGridPower() == true end)
    if grid then return true end
    local exterior = false
    pcall(function()
        exterior = SandboxOptions ~= nil and SandboxOptions.instance ~= nil
            and SandboxOptions.instance.allowExteriorGenerator ~= nil
            and SandboxOptions.instance.allowExteriorGenerator:getValue() == true
    end)
    if not exterior then return false end
    local electricity = false
    pcall(function() electricity = sq:haveElectricity() == true end)
    return electricity
end

function BridgeWash.waterSource(sink)
    if sink == nil then return nil end
    local sq = nil
    pcall(function() sq = sink:getSquare() end)
    local tainted = false
    pcall(function() tainted = sink:isTaintedWater() == true end)
    return {
        fluid = function() return (tainted and Fluid.TaintedWater ~= nil) and Fluid.TaintedWater or Fluid.Water end,
        amount = function() return BridgeWash.waterUnits(sink) end,
        tainted = function() return tainted end,
        square = function() return sq end,
        target = function()
            if sq == nil then return nil end
            return { x = sq:getX(), y = sq:getY(), z = sq:getZ() }
        end,
        sound = function(item) return BridgeWash.fillSoundFor(sink, item) end,
        wetSquare = function(s) return BridgeWash.waterSquare(s) end,
        drain = function(amount)
            pcall(function() sink:useFluid(amount) end)
            pcall(function() sink:transmitModData() end)
        end,
        mp = {
            command = "water",
            args = function(amount)
                if sq == nil then return nil end
                return { x = sq:getX(), y = sq:getY(), z = sq:getZ(), amount = amount }
            end,
        },
    }
end

function BridgeWash.fuelSource(pump)
    if pump == nil then return nil end
    local sq = nil
    pcall(function() sq = pump:getSquare() end)
    return {
        fluid = function() return Fluid.Petrol end,
        amount = function() return BridgeWash.fuelUnits(pump) end,
        powered = function() return BridgeWash.fuelPower(sq) end,
        tainted = function() return false end,
        square = function() return sq end,
        target = function()
            if sq == nil then return nil end
            return { x = sq:getX(), y = sq:getY(), z = sq:getZ() }
        end,
        sound = function(item) return "CanisterAddFuelFromGasPump" end,
        wetSquare = function(s) return false end,
        drain = function(amount)
            pcall(function()
                local left = BridgeWash.fuelUnits(pump) - amount
                if left < 0 then left = 0 end
                pump:setPipedFuelAmount(left)
            end)
        end,
        mp = {
            command = "fuel",
            args = function(amount)
                if sq == nil then return nil end
                return { kind = "pump", x = sq:getX(), y = sq:getY(), z = sq:getZ(), amount = amount }
            end,
        },
    }
end

function BridgeWash.vehicleFuelSource(vehicle)
    if vehicle == nil then return nil end
    local part = nil
    pcall(function() part = vehicle:getPartById("GasTank") end)
    if part == nil then return nil end
    local sq = nil
    pcall(function() sq = vehicle:getSquare() end)
    return {
        fluid = function() return Fluid.Petrol end,
        amount = function()
            local n = 0
            pcall(function() n = tonumber(part:getContainerContentAmount()) or 0 end)
            return n
        end,
        tainted = function() return false end,
        square = function() return sq end,
        target = function()
            if sq == nil then return nil end
            return { x = sq:getX(), y = sq:getY(), z = sq:getZ() }
        end,
        sound = function(item) return "CanisterAddFuelSiphon" end,
        wetSquare = function(s) return false end,
        drain = function(amount)
            pcall(function()
                local left = (tonumber(part:getContainerContentAmount()) or 0) - amount
                if left < 0 then left = 0 end
                part:setContainerContentAmount(left)
                vehicle:transmitPartModData(part)
            end)
        end,
        mp = {
            command = "fuel",
            args = function(amount)
                if sq == nil then return nil end
                return { kind = "vehicle", vehicle = vehicle:getId(), part = "GasTank",
                    x = sq:getX(), y = sq:getY(), z = sq:getZ(), amount = amount }
            end,
        },
    }
end

function BridgeWash.groupByName(list)
    local groups = {}
    if list == nil then return groups end
    local sorted = {}
    for i = 1, #list do sorted[i] = list[i] end
    table.sort(sorted, function(a, b)
        local an, bn = "", ""
        pcall(function() an = tostring(a:getName() or "") end)
        pcall(function() bn = tostring(b:getName() or "") end)
        return string.lower(an) < string.lower(bn)
    end)
    local byName, order = {}, {}
    for _, it in ipairs(sorted) do
        local nm = ""
        pcall(function() nm = tostring(it:getName() or "") end)
        local g = byName[nm]
        if g == nil then g = {} byName[nm] = g order[#order + 1] = g end
        g[#g + 1] = it
    end
    for i = 1, #order do groups[i] = order[i] end
    return groups
end

function BridgeWash.emptyables(body)
    local out = {}
    if body == nil then return out end
    pcall(function()
        for _, it in ipairs(BridgeInventoryScan.items(body, { excludeWorn = true })) do
            local ok = false
            pcall(function()
                local fc = it:getFluidContainer()
                ok = fc ~= nil and fc:getAmount() > 0
            end)
            if ok then out[#out + 1] = it end
        end
    end)
    return out
end

function BridgeWash.fillSoundFor(obj, item)
    if type(obj) == "table" then
        if obj.bridgeTap == true then return "GetWaterFromTap" end
        return "GetWaterFromLake"
    end
    local function itemSound(fn)
        local s = nil
        if item ~= nil then s = BridgeWash.safeCall(item, fn) end
        if type(s) == "string" and s ~= "" then return s end
        return nil
    end
    local name = nil
    if obj ~= nil then
        local props = BridgeWash.safeCall(obj, "getProperties")
        local custom = nil
        if props ~= nil then custom = BridgeWash.safeCall(props, "get", "CustomName") end
        if custom == "Dispenser" then
            name = itemSound("getFillFromDispenserSound") or "GetWaterFromDispenser"
        elseif custom == "Toilet" then
            name = itemSound("getFillFromToiletSound") or "GetWaterFromToilet"
        else
            local hasWaterFlag = props ~= nil and BridgeWash.safeCall(props, "has", IsoFlagType.water) == true
            local isInventoryItem = false
            if instanceof ~= nil then pcall(function() isInventoryItem = instanceof(obj, "IsoWorldInventoryObject") end) end
            local isLakeOrRiver = false
            if not isInventoryItem then
                local spr = BridgeWash.safeCall(obj, "getSprite")
                local sn = spr ~= nil and BridgeWash.safeCall(spr, "getName") or nil
                isLakeOrRiver = type(sn) == "string" and luautils.stringStarts(sn, "blends_natural_02")
            end
            local isPuddle = not hasWaterFlag and not isLakeOrRiver and props ~= nil
                and BridgeWash.safeCall(props, "has", IsoFlagType.solidfloor) == true
            local thumpable = false
            if instanceof ~= nil then pcall(function() thumpable = instanceof(obj, "IsoThumpable") end) end
            if thumpable or hasWaterFlag or isLakeOrRiver or isPuddle then
                name = "GetWaterFromLake"
            else
                name = itemSound("getFillFromTapSound") or "GetWaterFromTap"
            end
        end
    end
    return name or "GetWaterFromTap"
end





local function besideWater(sinkSq, s)
    if sinkSq == nil or s == nil or s:getZ() ~= sinkSq:getZ() then return false end
    if math.abs(s:getX() - sinkSq:getX()) > 1 or math.abs(s:getY() - sinkSq:getY()) > 1 then return false end
    if s == sinkSq then return false end
    local ok = false
    pcall(function() ok = AdjacentFreeTileFinder.privTrySquareForWalls(sinkSq, s) end)
    return ok
end
BridgeWash.besideWater = besideWater

local function spotNear(body, sink)
    local sq = sink:getSquare()
    if sq == nil then return nil end



    local who = body
    if BridgeMove ~= nil and BridgeMove.keepFar ~= nil and BridgeMove.keepFar() then
        pcall(function()
            local red = BridgeData.owner()
            if red ~= nil then who = red end
        end)
    end
    local found = nil
    pcall(function() found = AdjacentFreeTileFinder.Find(sq, who) end)
    if found ~= nil and besideWater(sq, found) then
        return { x = found:getX() + 0.5, y = found:getY() + 0.5, z = found:getZ(), square = found }
    end
    return nil
end
BridgeWash.spotNear = spotNear

function BridgeWash.findBrushWater(body, rect)
    local list = BridgeWash.waterList(body, nil, nil, rect, true)
    local out = {}
    for i = 1, #list do
        local spot = nil
        pcall(function() spot = spotNear(body, list[i].o) end)
        if spot ~= nil then out[#out + 1] = { o = list[i].o, spot = spot } end
    end
    if #out == 0 then return nil, nil, out end
    return out[1].o, out[1].spot, out
end


function BridgeWash.busy()
    if BridgeWash.state ~= nil and BridgeWash.state ~= "idle" then return true end
    if BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "washSink" then return true end
    return false
end


function BridgeWash.stop(why)
    if (why == "menu" or why == "command") and BridgeChores ~= nil
            and type(BridgeChores.noteManualStop) == "function" then
        pcall(BridgeChores.noteManualStop, "wash")
    end
    if BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "washSink" then
        pcall(BridgeTask.cancel, tostring(why or "wash"))
    end
    BridgeWash.state = "idle"
    BridgeWash.sink = nil
    BridgeWash.spot = nil
    BridgeWash.queue = nil
    BridgeWash.chore = nil
    BridgeWash.info = "stopped: " .. tostring(why)
end






local function clean(body, sink, scope)
    if sink == nil then return 0, 0 end
    if type(sink) ~= "table" and not (BridgeWash.isWaterObject ~= nil and BridgeWash.isWaterObject(sink)) then
        return 0, 0
    end
    local water, washed = 0, 0
    local left = 0
    pcall(function() left = sink:getFluidAmount() end)

    if isClient() and left > 60 then left = 60 end
    local tainted = false
    pcall(function() tainted = sink:isTaintedWater() == true end)
    local g = BridgeWash.dirtyGear(body, scope)
    if scope ~= "inventory" then
        pcall(function()
            local visual = body:getHumanVisual()
            for i = 1, BloodBodyPartType.MAX:index() do
                local part = BloodBodyPartType.FromIndex(i - 1)
                if visual:getBlood(part) + visual:getDirt(part) > 0 and water + 1 <= left then
                    visual:setBlood(part, 0)
                    visual:setDirt(part, 0)
                    water = water + 1
                end
            end
        end)
    end
    for _, item in ipairs(g.cloth) do
        local blood, dirt = clothDirt(item)
        local need = math.ceil(4 + blood * 3 + dirt)
        if water + need <= left then
            pcall(function()
                local parts = BloodClothingType.getCoveredParts(item:getBloodClothingType())
                for j = 0, parts:size() - 1 do
                    item:setBlood(parts:get(j), 0)
                    item:setDirt(parts:get(j), 0)
                end
            end)
            pcall(function() if instanceof(item, "Clothing") then item:setWetness(100) item:setDirtiness(0) end end)
            pcall(function() item:setBloodLevel(0) end)
            water = water + need
            washed = washed + 1
        end
    end
    for _, item in ipairs(g.blood) do
        local need = math.ceil(4 + bloodLevel(item) * 3)
        if water + need <= left then
            local after = nil
            pcall(function() after = item:getItemAfterCleaning() end)
            if after ~= nil and after ~= "" then

                pcall(function()
                    local box = item:getContainer()
                    box:Remove(item)
                    box:AddItem(after)
                end)
            else
                pcall(function() item:setBloodLevel(0) end)
            end
            water = water + need
            washed = washed + 1
        end
    end

    if not tainted then
        for _, item in ipairs(g.rags) do
            if water + 1 <= left then
                pcall(function()
                    local box = item:getContainer()
                    local cleanType = BridgeWash.RAGS[item:getFullType()]
                    box:Remove(item)
                    box:AddItem(cleanType)
                end)
                water = water + 1
                washed = washed + 1
            end
        end
    end
    pcall(function()
        if water <= 0 then return end
        if isClient() then

            local sq = sink:getSquare()
            sendClientCommand(BridgeData.owner(), "Bridge", "water", { x = sq:getX(), y = sq:getY(), z = sq:getZ(), amount = water })
        elseif sink:useFluid(water) > 0 then
            pcall(function() sink:transmitModData() end)
        end
    end)
    pcall(function() BridgeInventory.applyWorn(body) end)
    if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
    pcall(function() body:resetModelNextFrame() end)
    pcall(function() body:resetModel() end)
    return water, washed
end
BridgeWash.clean = clean



if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeWash] loaded") end
