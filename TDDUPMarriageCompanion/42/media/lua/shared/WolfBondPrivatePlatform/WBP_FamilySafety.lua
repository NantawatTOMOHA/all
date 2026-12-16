require "WolfBondPrivatePlatform/WBP_Config"
local U = require "WolfBondPrivatePlatform/WBP_Utils"

WolfBondPrivatePlatform = WolfBondPrivatePlatform or {}
local WBP = WolfBondPrivatePlatform
local Gate = {}

local function modDataMarksBaby(item)
    if not item or not item.getModData then return false end
    local ok, md = pcall(function() return item:getModData() end)
    if not ok or not md then return false end
    if md.WolfBondBabyCare then
        local state = md.WolfBondBabyCare
        if state.isBaby == true or state.childId or state.birthTime or state.gender then return true end
    end
    if md.wolfBondBaby == true or md.WolfBondBaby == true or md.WBBC_isBaby == true then return true end
    return false
end

function Gate.IsBabyCarryItem(item)
    if not item then return false end
    if WolfBondBabyCare and WolfBondBabyCare.IsBabyOrCarrier then
        local ok, result = pcall(function() return WolfBondBabyCare.IsBabyOrCarrier(item) end)
        if ok and result == true then return true end
    end
    if modDataMarksBaby(item) then return true end

    local ft = U.fullType(item)
    local typ = U.itemType(item)
    if ft == "" and typ == "" then return false end

    local function startsWith(s, prefix) return string.sub(s, 1, #prefix) == prefix end

    if startsWith(ft, "WolfBondBabyCare.") or startsWith(ft, "Babies.") then
        if string.find(typ, "^Baby_carrier_.*baby_") then return true end
        if string.find(typ, "^Baby_%d+") then return true end
        if string.find(typ, "^Baby_5") then return true end
        if typ == "BabyFull" then return true end
    end

    return false
end

local function scanItemList(list)
    if not list then return nil end
    local ok, size = pcall(function() return list:size() end)
    if not ok or not size then return nil end
    for i = 0, size - 1 do
        local okItem, item = pcall(function() return list:get(i) end)
        if okItem and Gate.IsBabyCarryItem(item) then return item end
    end
    return nil
end

local function scanInventory(actor)
    if not actor or not actor.getInventory then return nil end
    local ok, inv = pcall(function() return actor:getInventory() end)
    if not ok or not inv then return nil end
    if inv.getItems then
        local ok2, items = pcall(function() return inv:getItems() end)
        if ok2 and items then return scanItemList(items) end
    end
    return nil
end

local function scanHands(actor)
    if not actor then return nil end
    local checks = { "getPrimaryHandItem", "getSecondaryHandItem" }
    for i = 1, #checks do
        local fn = actor[checks[i]]
        if fn then
            local ok, item = pcall(function() return fn(actor) end)
            if ok and Gate.IsBabyCarryItem(item) then return item end
        end
    end
    return nil
end

local function scanWorn(actor)
    if not actor or not actor.getWornItems then return nil end
    local ok, worn = pcall(function() return actor:getWornItems() end)
    if not ok or not worn then return nil end
    local okSize, size = pcall(function() return worn:size() end)
    if not okSize or not size then return nil end
    for i = 0, size - 1 do
        local okEntry, entry = pcall(function() return worn:get(i) end)
        if okEntry and entry then
            local item = nil
            if entry.getItem then
                local okItem, got = pcall(function() return entry:getItem() end)
                if okItem then item = got end
            else
                item = entry
            end
            if Gate.IsBabyCarryItem(item) then return item end
        end
    end
    return nil
end

function Gate.FindCarriedBaby(actor)
    return scanHands(actor) or scanWorn(actor) or scanInventory(actor)
end

function Gate.ActorHasCarriedBaby(actor)
    return Gate.FindCarriedBaby(actor) ~= nil
end

local function isChildActor(actor)
    local md = U.md(actor)
    if not md then return false end
    if md.WolfBondChild == true or md.WolfBondIsChild == true then return true end
    if md.WolfBondChildhood and md.WolfBondChildhood.age and tonumber(md.WolfBondChildhood.age) < 18 then return true end
    return false
end

function Gate.ValidateActors(actors)
    if WBP.Config.BlockScenesWhenCarryingBaby ~= false then
        for i = 1, #(actors or {}) do
            local actor = actors[i]
            local item = Gate.FindCarriedBaby(actor)
            if item then
                return false, { reason = "carrying_baby", actor = actor, item = item, itemName = U.itemName(item) }
            end
        end
    end
    if WBP.Config.BlockScenesWithChildActors ~= false then
        for i = 1, #(actors or {}) do
            if isChildActor(actors[i]) then
                return false, { reason = "child_actor", actor = actors[i], itemName = "child" }
            end
        end
    end
    return true, nil
end

function Gate.ReportBlocked(block)
    if not block then return end
    local msg = "Not while carrying the baby."
    if block.reason == "child_actor" then msg = "This is adults-only." end
    U.say(block.actor, msg)
    print("[WolfBondPrivatePlatform] family safety gate blocked scene reason="
        .. tostring(block.reason) .. " actor=" .. tostring(U.actorName(block.actor))
        .. " item=" .. tostring(block.itemName))
end

WBP.FamilySafetyGate = Gate
print("[WolfBondPrivatePlatform] family safety gate loaded v0.1")
return Gate
