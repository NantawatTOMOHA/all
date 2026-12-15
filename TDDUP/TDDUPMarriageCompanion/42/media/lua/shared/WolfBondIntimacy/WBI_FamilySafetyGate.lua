-- WolfBond Intimacy - Family Safety Gate v0.1r
-- Hard-blocks intimacy scenes while either scene actor is carrying a BabyCare baby/toddler/carrier item.
-- This is intentionally independent of desire/consent scoring.

require "WolfBondIntimacy/WBI_Config"

local Gate = {}
WolfBondIntimacy.FamilySafetyGate = Gate

local function safeFullType(item)
    if not item then return "" end
    if item.getFullType then
        local ok, ft = pcall(function() return item:getFullType() end)
        if ok and ft then return tostring(ft) end
    end
    return ""
end

local function safeType(item)
    if not item then return "" end
    if item.getType then
        local ok, t = pcall(function() return item:getType() end)
        if ok and t then return tostring(t) end
    end
    local ft = safeFullType(item)
    local dot = string.find(ft, "%.")
    if dot then return string.sub(ft, dot + 1) end
    return ft
end

local function safeDisplayName(item)
    if not item then return "baby" end
    if item.getDisplayName then
        local ok, name = pcall(function() return item:getDisplayName() end)
        if ok and name then return tostring(name) end
    end
    if item.getName then
        local ok, name = pcall(function() return item:getName() end)
        if ok and name then return tostring(name) end
    end
    local ft = safeFullType(item)
    if ft ~= "" then return ft end
    return "baby"
end

local function safeActorName(actor)
    if not actor then return "Someone" end
    if actor.getDescriptor then
        local ok, desc = pcall(function() return actor:getDescriptor() end)
        if ok and desc then
            if desc.getForename then
                local ok2, name = pcall(function() return desc:getForename() end)
                if ok2 and name and tostring(name) ~= "" then return tostring(name) end
            end
            if desc.getSurname then
                local ok2, name = pcall(function() return desc:getSurname() end)
                if ok2 and name and tostring(name) ~= "" then return tostring(name) end
            end
        end
    end
    if actor.getUsername then
        local ok, name = pcall(function() return actor:getUsername() end)
        if ok and name and tostring(name) ~= "" then return tostring(name) end
    end
    return "Someone"
end

local function say(actor, text)
    if not actor or not text or text == "" then return false end
    text = tostring(text)
    if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
        local ok, result = pcall(function() return WolfBond.PairedDialogue.say(actor, text, nil) end)
        if ok and result ~= false then return true end
    end
    if actor.Say then
        local ok = pcall(function() actor:Say(text) end)
        return ok == true
    end
    return false
end

local function modDataMarksBaby(item)
    if not item or not item.getModData then return false end
    local ok, md = pcall(function() return item:getModData() end)
    if not ok or not md then return false end

    if md.WolfBondBabyCare then
        local state = md.WolfBondBabyCare
        if state.isBaby == true or state.childId or state.birthTime or state.gender then return true end
    end

    -- Compatibility with older experimental builds / carried conversions.
    if md.wolfBondBaby == true or md.WolfBondBaby == true or md.WBBC_isBaby == true then return true end
    return false
end

function Gate.IsBabyCarryItem(item)
    if not item then return false end

    -- Prefer BabyCare's own API if it is loaded.
    if WolfBondBabyCare and WolfBondBabyCare.IsBabyOrCarrier then
        local ok, result = pcall(function() return WolfBondBabyCare.IsBabyOrCarrier(item) end)
        if ok and result == true then return true end
    end

    if modDataMarksBaby(item) then return true end

    local ft = safeFullType(item)
    local typ = safeType(item)

    if ft == "" and typ == "" then return false end

    -- Explicit BabyCare baby/carrier items. Do not treat formula, diapers, jars, bowls, toys, or wipes as a carried child.
    if string.sub(ft, 1, #"WolfBondBabyCare.") == "WolfBondBabyCare." then
        if string.find(typ, "^Baby_carrier_.*baby_") then return true end
        if string.find(typ, "^Baby_%d+") then return true end
        if string.find(typ, "^Baby_5") then return true end -- toddler side-carry variants
        if typ == "BabyFull" then return true end
    end

    -- Legacy Babies module support in case an old save still has original items.
    if string.sub(ft, 1, #"Babies.") == "Babies." then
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
        if ok2 and items then
            local found = scanItemList(items)
            if found then return found end
        end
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
    -- WornItems usually stores entries whose getItem() returns InventoryItem.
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

function Gate.ValidateActors(actors)
    if WolfBondIntimacy.Config and WolfBondIntimacy.Config.BlockScenesWhenCarryingBaby == false then
        return true, nil
    end
    if not actors then return true, nil end
    for i = 1, #actors do
        local actor = actors[i]
        local item = Gate.FindCarriedBaby(actor)
        if item then
            return false, {
                actor = actor,
                actorName = safeActorName(actor),
                item = item,
                itemName = safeDisplayName(item),
                reason = "carrying_baby"
            }
        end
    end
    return true, nil
end

function Gate.ReportBlocked(block)
    if not block then return end
    local msg = "Not while carrying " .. tostring(block.itemName or "the baby") .. "."
    say(block.actor, msg)
    print("[WolfBondIntimacy] family safety gate blocked scene reason=carrying_baby actor="
        .. tostring(block.actorName) .. " item=" .. tostring(block.itemName)
        .. " fullType=" .. tostring(safeFullType(block.item)))
end

print("[WolfBondIntimacy] family safety gate loaded v0.1r baby-carry block")

return Gate
