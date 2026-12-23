BridgeCrossedCompat = BridgeCrossedCompat or {}

local M = BridgeCrossedCompat

local function log(text)
    if BridgeLog ~= nil and type(BridgeLog.on) == "function" and BridgeLog.on() then
        print("[BridgeCrossedCompat] " .. tostring(text))
    end
end

local function hasMod(mods, id)
    if mods == nil then return false end
    local function match(value)
        value = tostring(value)
        return value == id or value == "\\" .. id
    end
    if type(mods) == "table" then
        for _, value in ipairs(mods) do
            if match(value) then return true end
        end
        return false
    end
    local ok, yes = pcall(function() return mods:contains(id) end)
    if ok and yes then return true end
    ok, yes = pcall(function() return mods:contains("\\" .. id) end)
    if ok and yes then return true end
    local n = 0
    pcall(function() n = mods:size() end)
    for i = 0, n - 1 do
        local value = nil
        pcall(function() value = mods:get(i) end)
        if value ~= nil and match(value) then return true end
    end
    return false
end

local function crossedActive()
    local on = false
    pcall(function() on = hasMod(getActivatedMods(), "Crossed") end)
    if on then return true end
    return rawget(_G, "CrossedCore") ~= nil
end

local function isSWMBody(z)
    if z == nil then return false end
    local zombie = false
    pcall(function() zombie = instanceof(z, "IsoZombie") == true end)
    if not zombie then return false end
    local marked = false
    pcall(function() marked = z:getVariableBoolean("NotAloneBody") == true end)
    if marked then return true end
    local md = nil
    pcall(function() md = z:getModData() end)
    if type(md) == "table" and md.notAloneBody == true then return true end
    local comp = rawget(_G, "BridgeCompanion")
    if type(comp) == "table" and type(comp.isBody) == "function" then
        local ok, yes = pcall(comp.isBody, z)
        if ok and yes == true then return true end
    end
    return false
end

local function installMixerCompat()
    local CM = rawget(_G, "CrossedMixer")
    if type(CM) ~= "table" then return false end
    local installed = false
    if type(CM.isRegular) == "function" and CM.isRegular ~= CM.__swmRegularWrapper then
        local isRegular = CM.isRegular
        local wrapper = function(z)
            if isSWMBody(z) then return false end
            return isRegular(z)
        end
        CM.isRegular = wrapper
        CM.__swmRegularWrapper = wrapper
        installed = true
        log("mixer regular wrapped")
    end
    if type(CM.isCrossed) == "function" and CM.isCrossed ~= CM.__swmCrossedWrapper then
        local isCrossed = CM.isCrossed
        local wrapper = function(z)
            if isSWMBody(z) then return false end
            return isCrossed(z)
        end
        CM.isCrossed = wrapper
        CM.__swmCrossedWrapper = wrapper
        installed = true
        log("mixer crossed wrapped")
    end
    return installed
end

function M.install()
    local Core = rawget(_G, "CrossedCore")
    if type(Core) ~= "table" then return false end

    local coreWrapped = false
    if type(Core.isNPCBody) == "function" and Core.isNPCBody ~= Core.__swmIsNPCBody then
        local isNPCBody = Core.isNPCBody
        local wrapper = function(z)
            if isSWMBody(z) then return true end
            return isNPCBody(z)
        end
        Core.isNPCBody = wrapper
        Core.__swmIsNPCBody = wrapper
        coreWrapped = true
    end

    if type(Core.isPrey) == "function" and Core.isPrey ~= Core.__swmIsPrey then
        local isPrey = Core.isPrey
        local wrapper = function(c)
            if isSWMBody(c) then return false end
            return isPrey(c)
        end
        Core.isPrey = wrapper
        Core.__swmIsPrey = wrapper
        coreWrapped = true
    end

    if type(Core.getNPCs) == "function" and Core.getNPCs ~= Core.__swmGetNPCs then
        local getNPCs = Core.getNPCs
        local filteredCache, filteredTick = nil, nil
        local wrapper = function()
            local cache = getNPCs()
            if type(cache) ~= "table" or type(cache.list) ~= "table" or type(cache.count) ~= "number" then
                return cache
            end
            if filteredCache ~= nil and filteredTick == cache.tick then return filteredCache end
            local list, count = {}, 0
            for i = 1, cache.count do
                local n = cache.list[i]
                if n ~= nil and not isSWMBody(n) then
                    count = count + 1
                    list[count] = n
                end
            end
            if count == cache.count then
                filteredCache = cache
            else
                filteredCache = { list = list, count = count, tick = cache.tick }
            end
            filteredTick = cache.tick
            return filteredCache
        end
        Core.getNPCs = wrapper
        Core.__swmGetNPCs = wrapper
        coreWrapped = true
    end

    if coreWrapped then log("core wrapped") end
    Core.__swmCrossedCompat = true

    local compat = rawget(_G, "CrossedNPCCompat")
    if type(compat) == "table" and type(compat.hit) == "function" and not compat.__swmWrapped then
        local hit = compat.hit
        compat.hit = function(npc, attacker, weapon, damage, kind)
            if isSWMBody(npc) then return end
            return hit(npc, attacker, weapon, damage, kind)
        end
        compat.__swmWrapped = true
        log("npc hit wrapped")
    end

    installMixerCompat()

    return true
end

local CROSSED_VARS = {
    "CrossedBody", "CrossedWalkStyle", "CrossedRunStyle", "CrossedIdleVariant",
    "CrossedHit", "CrossedFirearmKind", "CrossedFirearmState", "CrossedMolotovPhase",
    "CrossedMolotovThrowDone", "CrossedVehicleArmed", "CrossedVehiclePullShove",
    "CrossedVehicleWeaponStyle", "CrossedLimp", "CrossedLegAnim", "CrossedRightArmShot",
}

local function flagged(item)
    if item == nil then return false end
    local md = nil
    pcall(function() md = item:getModData() end)
    return type(md) == "table" and md.CrossedPreviousGear == true
end

local function dropCrossedGear(z)
    local p = nil
    pcall(function() p = z:getPrimaryHandItem() end)
    if flagged(p) then
        pcall(function() z:setPrimaryHandItem(nil) end)
    end
    local s = nil
    pcall(function() s = z:getSecondaryHandItem() end)
    if flagged(s) then
        pcall(function() z:setSecondaryHandItem(nil) end)
    end
end

function M.cleanup(z)
    if not isSWMBody(z) then return end
    for i = 1, #CROSSED_VARS do
        pcall(function() z:clearVariable(CROSSED_VARS[i]) end)
    end
    local hr = nil
    pcall(function() hr = z:getVariableString("hitreaction") end)
    if type(hr) == "string" and string.sub(hr, 1, 2) == "CX" then
        pcall(function() z:setVariable("hitreaction", "") end)
    end
    local md = nil
    pcall(function() md = z:getModData() end)
    if type(md) == "table" then
        local keys, n = {}, 0
        for k in pairs(md) do
            if type(k) == "string" and string.sub(k, 1, 7) == "Crossed" then
                n = n + 1
                keys[n] = k
            end
        end
        for i = 1, n do md[keys[i]] = nil end
    end
    dropCrossedGear(z)
    pcall(function() z:setNoTeeth(true) end)
end

function M.cleanupAll()
    local comp = rawget(_G, "BridgeCompanion")
    if type(comp) ~= "table" or type(comp.bodies) ~= "function" then return end
    local ok, list = pcall(comp.bodies)
    if not ok or type(list) ~= "table" then return end
    for i = 1, #list do M.cleanup(list[i]) end
end

function M.selftest()
    local Core = rawget(_G, "CrossedCore")
    local compat = rawget(_G, "CrossedNPCCompat")
    local CM = rawget(_G, "CrossedMixer")
    local mixer = type(CM) == "table"
    return table.concat({
        "active=" .. tostring(crossedActive()),
        "core=" .. tostring(Core ~= nil),
        "wrapped=" .. tostring(Core ~= nil and Core.__swmIsNPCBody ~= nil and Core.isNPCBody == Core.__swmIsNPCBody),
        "hitWrapped=" .. tostring(compat ~= nil and compat.__swmWrapped == true),
        "mixer=" .. tostring(mixer),
        "mixerRegularWrapped=" .. tostring(mixer and CM.__swmRegularWrapper ~= nil and CM.isRegular == CM.__swmRegularWrapper),
        "mixerCrossedWrapped=" .. tostring(mixer and CM.__swmCrossedWrapper ~= nil and CM.isCrossed == CM.__swmCrossedWrapper),
    }, " ")
end

pcall(M.install)

if Events ~= nil and Events.OnGameStart ~= nil then
    Events.OnGameStart.Add(function()
        pcall(M.install)
        pcall(M.cleanupAll)
    end)
end

if Events ~= nil and Events.OnCreatePlayer ~= nil then
    Events.OnCreatePlayer.Add(function() pcall(M.install) end)
end

local cleaned = setmetatable({}, { __mode = "k" })
if Events ~= nil and Events.OnZombieUpdate ~= nil then
    Events.OnZombieUpdate.Add(function(z)
        if rawget(_G, "CrossedCore") == nil then return end
        if z == nil or cleaned[z] then return end
        local marked = false
        pcall(function() marked = z:getVariableBoolean("NotAloneBody") == true end)
        if not marked then return end
        cleaned[z] = true
        pcall(M.cleanup, z)
    end)
end
