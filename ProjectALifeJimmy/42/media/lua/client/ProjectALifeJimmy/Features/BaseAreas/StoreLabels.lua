-- Store roles on the loot window (client): a container that is one of a base's marked stores (BaseAreas' base.stores,
-- StoreKinds.lua) shows its role in the loot window's title and its container button's tooltip, "Crate · Medical store
-- (Home)", and the tooltip adds what the base does with it where that helps (the drop box: the quartermaster sorts what
-- you put in it). The game's inventory page fires OnRefreshInventoryWindowContainers with "buttonsAdded" once its
-- container buttons are made, before it takes its title from the chosen button's name, so renaming the buttons there
-- labels both. With "Use every container in Quarters" on, the quarters' other containers say they're stores for weapons,
-- ammo and clothing (L.quartersAt). Stores are read from this machine's copy of the base data, which the server transmits to every client
-- (BaseAreas.transmit), as the Base manager reads them.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/StoreKinds"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
local J = ProjectALifeJimmy
local K = J.StoreKinds

local L = {
    -- one line on what the base does with a store of this kind, for the tooltip (the first of a store's kinds that has one)
    hintKeys = { dropbox = "IGUI_ALJ_StoreLabel_Hint_dropbox", compost = "IGUI_ALJ_StoreLabel_Hint_compost",
        trade = "IGUI_ALJ_StoreLabel_Hint_trade", food = "IGUI_ALJ_StoreLabel_Hint_food",
        medical = "IGUI_ALJ_StoreLabel_Hint_medical", tools = "IGUI_ALJ_StoreLabel_Hint_tools",
        quarters = "IGUI_ALJ_StoreLabel_Hint_quarters" },
    hintOrder = { "dropbox", "compost", "trade", "food", "medical", "tools" },
    metrics = { labelled = 0 },
}
J.StoreLabels = L

-- The tile a container stands on, x, y, z, or nil when it isn't a square object's (a bag, a body, a vehicle's part,
-- anyone's inventory: their parent is a moving object, or none).
function L.tileOf(inventory)
    local _, parent = J.call(inventory, "getParent")
    if parent == nil or J.isa(parent, "IsoMovingObject") then return nil end
    local _, square = J.call(parent, "getSquare")
    local okX, x = J.call(square, "getX")
    local okY, y = J.call(square, "getY")
    local _, z = J.call(square, "getZ")
    if not okX or not okY or tonumber(x) == nil or tonumber(y) == nil then return nil end
    return tonumber(x), tonumber(y), tonumber(z) or 0
end

-- The store on a tile and its base (the base whose area holds the tile), or nil.
function L.storeAt(x, y, z)
    local B = J.BaseAreas
    local base = B.baseAt(x, y, 0)
    if base == nil then return nil end
    local st = B.storeAt(base, x, y, z)
    if type(st) ~= "table" or type(st.kinds) ~= "table" then return nil end
    return st, base
end

-- With a base's "Use every container in Quarters" on (BaseAreas.usesQuarters), a container in its quarters that isn't a
-- marked store is a store for BaseAreas.quartersKinds too: a tile whose smallest area is quarters, on one of its floors (a
-- room's own), as Residents' Stores.lua finds them. Its base, or nil.
function L.quartersAt(x, y, z)
    local B = J.BaseAreas
    local area = B.areaAt(x, y, 0)
    if type(area) ~= "table" or area.role ~= "quarters" then return nil end
    local base = B.base(area.baseId)
    if not B.usesQuarters(base) then return nil end
    local onFloor = false
    for _, f in ipairs(B.floorsOf(area)) do if f == z then onFloor = true end end
    if not onFloor then return nil end
    if area.roomId ~= nil then
        local okCell, cell = false, nil
        if type(getCell) == "function" then okCell, cell = pcall(getCell) end
        if not okCell or cell == nil or B.tileIn(area, cell, x, y, z) == nil then return nil end
    end
    return base
end

-- A store's role in words: a drop box or a compost bin (kinds a container holds alone) by its name, any other store its
-- kinds in StoreKinds' order ("Weapons + Ammo store"); nil with no kind.
function L.role(kinds)
    local names = {}
    for _, kind in ipairs(K.order) do
        local key = K.nameKeys[kind]
        if kinds[kind] == true and key ~= nil then
            if K.alone[kind] then return J.t(key) end
            names[#names + 1] = J.t(key)
        end
    end
    if #names == 0 then return nil end
    return J.t("IGUI_ALJ_StoreLabel_Store", table.concat(names, " + "))
end

function L.hint(kinds)
    for _, kind in ipairs(L.hintOrder) do
        if kinds[kind] == true then return J.t(L.hintKeys[kind]) end
    end
    return nil
end

-- The tooltip is rich text (ISToolTip): angle brackets in a container's or a base's name would read as tags.
local function plain(text) return (string.gsub(string.gsub(tostring(text), "<", "&lt;"), ">", "&gt;")) end

-- A container button's title and tooltip with the store's role, or nil when the container is no store.
function L.label(name, inventory)
    local x, y, z = L.tileOf(inventory)
    if x == nil then return nil end
    local st, base = L.storeAt(x, y, z)
    if st == nil then
        base = L.quartersAt(x, y, z)
        if base == nil then return nil end
        local title = J.t("IGUI_ALJ_StoreLabel_Title", tostring(name or ""),
            J.t("IGUI_ALJ_StoreLabel_Quarters", L.role(J.BaseAreas.quartersKinds) or ""), tostring(base.name or ""))
        return title, plain(title) .. "\n" .. J.t(L.hintKeys.quarters)
    end
    local role = L.role(st.kinds)
    if role == nil then return nil end
    local title = J.t("IGUI_ALJ_StoreLabel_Title", tostring(name or ""), role, tostring(base.name or ""))
    local hint = L.hint(st.kinds)
    return title, hint ~= nil and (plain(title) .. "\n" .. hint) or plain(title)
end

-- The loot window's buttons, as they're added: each store's name and tooltip with its role. Returns how many.
function L.refresh(page, state)
    if state ~= "buttonsAdded" or type(page) ~= "table" or page.onCharacter or not J.BaseAreas.inUse() then return 0 end
    local n = 0
    for _, button in ipairs(type(page.backpacks) == "table" and page.backpacks or {}) do
        local title, tip = L.label(button.name, button.inventory)
        if title ~= nil then
            button.name, button.tooltip = title, tip
            n = n + 1
        end
    end
    L.metrics.labelled = L.metrics.labelled + n
    return n
end

if Events ~= nil and Events.OnRefreshInventoryWindowContainers ~= nil then
    Events.OnRefreshInventoryWindowContainers.Add(function(page, state)
        if state ~= "buttonsAdded" then return end
        local ok, err = pcall(L.refresh, page, state)
        if not ok then J.log("store labels failed: " .. tostring(err)) end
    end)
end

return L
