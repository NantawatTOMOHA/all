-- HF67G3J physical single-use condom owner.
WolfBondPrivatePlatform = WolfBondPrivatePlatform or {}
local WBP = WolfBondPrivatePlatform

WBP.Protection = WBP.Protection or {}
local P = WBP.Protection

P.VERSION = "0.1-hf73-java-number-safe-physical-condoms"
P.CONDOM_TYPE = "WolfBondPrivatePlatform.Condom"
P.USED_TYPE = "WolfBondPrivatePlatform.CondomUsed"

local function safe(fn, fallback)
    local ok,a,b,c = pcall(fn)
    if ok then
        if a == nil then return fallback,b,c end
        return a,b,c
    end
    return fallback
end

-- HF73: Kahlua Java numeric values (notably ArrayList:size()) may be boxed
-- Doubles.  Never pass a numeric Java value directly to tonumber(), whose
-- string-conversion path can throw java.lang.ClassCastException on B42.21.
local rawTonumber = tonumber
local function numberValue(v, fallback)
    if v == nil then return fallback end
    if type(v) == "number" then return v end
    local ok, n = pcall(function() return v + 0 end)
    if ok and n ~= nil then return n end
    ok, n = pcall(function() return rawTonumber(tostring(v)) end)
    if ok and n ~= nil then return n end
    return fallback
end

local function md(actor)
    if not actor or not actor.getModData then return nil end
    return safe(function() return actor:getModData() end, nil)
end

local function nowHours(actor)
    if actor and actor.getHoursSurvived then
        local h = safe(function() return actor:getHoursSurvived() end, nil)
        if numberValue(h) then return numberValue(h) end
    end
    if getGameTime and getGameTime() and getGameTime().getWorldAgeHours then
        local h = safe(function() return getGameTime():getWorldAgeHours() end, nil)
        if numberValue(h) then return numberValue(h) end
    end
    return 0
end

local function inventoryOf(actor)
    if not actor or not actor.getInventory then return nil end
    return safe(function() return actor:getInventory() end, nil)
end

local function fullType(item)
    if item and item.getFullType then
        local value = safe(function() return item:getFullType() end, nil)
        if value then return tostring(value) end
    end
    return nil
end

local function itemList(container)
    if not container or not container.getItems then return nil end
    return safe(function() return container:getItems() end, nil)
end

local function findRecursive(container, wanted, visited)
    if not container then return nil,nil end
    visited = visited or {}
    local key = tostring(container)
    if visited[key] then return nil,nil end
    visited[key] = true

    local items = itemList(container)
    if not items or not items.size or not items.get then return nil,nil end
    local n = numberValue(safe(function() return items:size() end, 0)) or 0

    for i=0,n-1 do
        local item = safe(function() return items:get(i) end, nil)
        if item then
            if fullType(item) == wanted then
                return item,container
            end

            if item.getInventory then
                local child = safe(function() return item:getInventory() end, nil)
                if child then
                    local found,owner = findRecursive(child,wanted,visited)
                    if found then return found,owner end
                end
            end
        end
    end
    return nil,nil
end

local function countRecursive(container, wanted, visited)
    if not container then return 0 end
    visited = visited or {}
    local key = tostring(container)
    if visited[key] then return 0 end
    visited[key] = true

    local count = 0
    local items = itemList(container)
    if not items or not items.size or not items.get then return 0 end
    local n = numberValue(safe(function() return items:size() end, 0)) or 0

    for i=0,n-1 do
        local item = safe(function() return items:get(i) end, nil)
        if item then
            if fullType(item) == wanted then count = count + 1 end
            if item.getInventory then
                local child = safe(function() return item:getInventory() end, nil)
                if child then
                    count = count + countRecursive(child,wanted,visited)
                end
            end
        end
    end
    return count
end

local function policyAllows(policy)
    if not policy then return false end
    if WBP.ScenePolicy and WBP.ScenePolicy.CondomApplies then
        return WBP.ScenePolicy.CondomApplies(policy) == true
    end
    return policy.condomApplies == true
end

local function legacyReady(actor)
    local data = md(actor)
    if not data then return false end
    return data.WolfBondPrivateCondomReady == true
        and numberValue(data.WolfBondPrivateCondomReadyUntilHour, 0) > nowHours(actor)
end

local function clearLegacy(actor)
    local data = md(actor)
    if not data then return end
    data.WolfBondPrivateCondomReady = false
    data.WolfBondPrivateCondomReadyUntilHour = 0
end

function P.Count(actor)
    return countRecursive(inventoryOf(actor), P.CONDOM_TYPE)
end

function P.Find(actor)
    return findRecursive(inventoryOf(actor), P.CONDOM_TYPE)
end

function P.FindForPair(primary, partner)
    local item,container = P.Find(primary)
    if item then return item,container,primary,"primary" end

    item,container = P.Find(partner)
    if item then return item,container,partner,"partner" end

    return nil,nil,nil,"none"
end

local function tokenWasConsumed(primary, partner, token)
    token = tostring(token or "")
    if token == "" then return false end

    local actors = { primary, partner }
    for i=1,#actors do
        local data = md(actors[i])
        if data
            and data.WolfBondPrivateLastCondomConsumed == true
            and tostring(data.WolfBondPrivateLastCondomSceneToken or "") == token then
            return true
        end
    end
    return false
end

function P.AvailableForPair(primary, partner, policy, sceneToken)
    if not policyAllows(policy) then return false,"policy_not_eligible" end

    if tokenWasConsumed(primary, partner, sceneToken) then
        return true,"already_consumed_for_scene"
    end

    local item = P.FindForPair(primary,partner)
    if item then return true,"physical" end

    -- Old-save bridge only. G3J never creates this state.
    if legacyReady(primary) or legacyReady(partner) then
        return true,"legacy_prepared"
    end

    return false,"none"
end

local function addUsed(actor)
    local inv = inventoryOf(actor)
    if inv and inv.AddItem then
        safe(function()
            inv:AddItem(P.USED_TYPE)
            return true
        end, false)
    end
end

local function markConsumed(primary, partner, carrier, token, source, physical)
    local h = nowHours(carrier or primary or partner)
    local actors = { primary, partner }
    for i=1,#actors do
        local data = md(actors[i])
        if data then
            data.WolfBondPrivateLastCondomConsumed = true
            data.WolfBondPrivateLastCondomConsumedHour = h
            data.WolfBondPrivateLastCondomSceneToken = tostring(token or "")
            data.WolfBondPrivateLastCondomSource = tostring(source or "scene")
            data.WolfBondPrivateLastCondomPhysical = physical == true
        end
    end
end

function P.ConsumeForPair(primary, partner, policy, sceneToken, source)
    if not policyAllows(policy) then return false,"policy_not_eligible" end

    if tokenWasConsumed(primary, partner, sceneToken) then
        return true,"already_consumed_for_scene"
    end

    local item,container,carrier,carrierRole = P.FindForPair(primary,partner)
    if item and container and container.Remove then
        local removed = safe(function()
            container:Remove(item)
            return true
        end, false)

        if removed then
            addUsed(carrier or primary)
            clearLegacy(primary)
            clearLegacy(partner)
            markConsumed(primary,partner,carrier,sceneToken,source,true)

            print("[WolfBond Protection] condom consumed"
                .. " source=" .. tostring(source or "scene")
                .. " route=" .. tostring(policy.route or "unknown")
                .. " token=" .. tostring(sceneToken or "none")
                .. " inventory=" .. tostring(carrierRole)
                .. " physical=true")

            return true,"physical"
        end
    end

    if legacyReady(primary) or legacyReady(partner) then
        local carrier = legacyReady(primary) and primary or partner
        clearLegacy(primary)
        clearLegacy(partner)
        addUsed(carrier or primary)
        markConsumed(primary,partner,carrier,sceneToken,source,false)

        print("[WolfBond Protection] legacy prepared state consumed"
            .. " source=" .. tostring(source or "scene")
            .. " route=" .. tostring(policy.route or "unknown")
            .. " token=" .. tostring(sceneToken or "none"))

        return true,"legacy_prepared"
    end

    return false,"none"
end

function P.Status(primary, partner)
    return {
        version = P.VERSION,
        primaryCount = P.Count(primary),
        partnerCount = P.Count(partner),
        primaryLegacyReady = legacyReady(primary),
        partnerLegacyReady = legacyReady(partner),
    }
end

print("[WolfBond Protection] loaded " .. P.VERSION
    .. " item=" .. P.CONDOM_TYPE
    .. " onePerEligibleScene=true"
    .. " oralConsumes=false"
    .. " partnerInventoryFallback=true"
    .. " sceneTokenDedup=true")

return P
