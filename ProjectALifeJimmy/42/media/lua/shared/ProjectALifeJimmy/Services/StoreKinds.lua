-- Store kinds (shared): a base's store containers each carry one or more kinds, and each item belongs to one
-- kind (or none). Incoming goods go to the store of their kind; each consumer reads its own kind (Residents'
-- Manage.lua and Stores.lua). The base data lives in BaseAreas/Store.lua (base.stores).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/GiftWorth"
require "ProjectALifeJimmy/Services/ClothingSlots"
local J = ProjectALifeJimmy
local W = J.GiftWorth

-- trade: the resident trader's stall (Residents/TraderShop.lua): they stand beside it and buy what's put in it.
-- dropbox: the quartermaster's drop box (Residents/Quartermaster.lua): what you put in it is sorted into the stores of its
-- kind. compost: a compost bin (a vanilla composter) the quartermaster takes rotten food to.
-- No item is of these kinds (K.of; K.whole): every item in one counts (Stores.lua), and nothing is delivered to it.
local K = {
    order = { "weapons", "ammo", "food", "medical", "tools", "materials", "clothing", "trade", "dropbox", "compost" },
    -- Every kind a store can be. How many of one a base may have: K.limit (sandbox Base_StoresPerKind, 0 = no limit), except
    -- the kinds in `fixed`, one each: the trader stands at one stall, the quartermaster sorts out of one drop box and into
    -- one compost bin.
    known = { weapons = true, ammo = true, food = true, medical = true, tools = true, materials = true, clothing = true, trade = true,
        dropbox = true, compost = true },
    fixed = { trade = 1, dropbox = 1, compost = 1 },
    -- Store containers a base may have in all: the base record (and every store on it) goes to every player each time a
    -- base changes, so this stays a constant.
    maxTiles = 64,
    nameKeys = { weapons = "IGUI_ALJ_Stores_KindWeapons", ammo = "IGUI_ALJ_Stores_KindAmmo", food = "IGUI_ALJ_Stores_KindFood",
        medical = "IGUI_ALJ_Stores_KindMedical", tools = "IGUI_ALJ_Stores_KindTools", materials = "IGUI_ALJ_Stores_KindMaterials",
        clothing = "IGUI_ALJ_Stores_KindClothing", trade = "IGUI_ALJ_Stores_KindTrade", dropbox = "IGUI_ALJ_Stores_KindDropbox",
        compost = "IGUI_ALJ_Stores_KindCompost" },
    -- The faction window's Stores line, one part per kind: %1 items, %2 rounds.
    lineKeys = { weapons = "IGUI_ALJ_Stores_LineWeapons", ammo = "IGUI_ALJ_Stores_LineAmmo", food = "IGUI_ALJ_Stores_LineFood",
        medical = "IGUI_ALJ_Stores_LineMedical", tools = "IGUI_ALJ_Stores_LineTools", materials = "IGUI_ALJ_Stores_LineMaterials",
        clothing = "IGUI_ALJ_Stores_LineClothing", trade = "IGUI_ALJ_Stores_LineTrade", dropbox = "IGUI_ALJ_Stores_LineDropbox",
        compost = "IGUI_ALJ_Stores_LineCompost" },
    optional = { trade = "resident_traders" },   -- a kind offered only while its feature is on
    whole = { trade = true, dropbox = true, compost = true },   -- kinds no item is of: everything in one counts, nothing goes to it
    -- kinds a container holds alone: the quartermaster moves things out of the drop box and into the compost bin, so a
    -- tile that was also a Food store would have things moved from it into itself, or fresh food left to rot in the bin
    alone = { dropbox = true, compost = true },
}
J.StoreKinds = K

-- How many stores of this kind a base may have, or nil: no limit (but K.maxTiles in all). An unknown kind: 0.
function K.limit(kind)
    if not K.known[kind] then return 0 end
    if K.fixed[kind] ~= nil then return K.fixed[kind] end
    local n = math.floor(tonumber(J.opt("Base_StoresPerKind", 0)) or 0)
    if n <= 0 then return nil end
    return math.min(50, n)
end

-- Do incoming goods (a haul, made things, what goes back) ever go to a store of this kind? Not to the kinds no item is of.
function K.routed(kind)
    return kind ~= nil and K.known[kind] == true and not K.whole[kind]
end

-- May this kind be marked now (its feature on, for an optional one)?
function K.offered(kind)
    local feature = K.optional[kind]
    return feature == nil or J.enabled(feature)
end

local function lower(value) return string.lower(tostring(value or "")) end
local function has(t, word) return string.find(t, word, 1, true) ~= nil end

-- The kind an item is stored as, or nil. The game's category first (an axe is a tool, a plank a material,
-- alcohol wipes first aid), then anything you can swing is a weapon (before names: a trumpet has "rum" in it),
-- then food and drink by name or flag, the way GiftWorth values them. Clothes worn in a slot are "clothing" (not bags,
-- holsters, webbing or anything else that is a container: ClothingSlots.ofItem).
function K.of(item)
    if item == nil then return nil end
    local _, fullType = J.call(item, "getFullType")
    local _, category = J.call(item, "getDisplayCategory")
    local t, c = lower(fullType), lower(category)
    if W.isAmmo(fullType, category) then return "ammo" end   -- (Better Sorting's "WepAmmo" too: GiftWorth.isAmmo)
    if c == "firstaid" or c == "medical" then return "medical" end
    if c == "toolweapon" or c == "tool" then return "tools" end
    if c == "material" or c == "materialweapon" then return "materials" end
    if c == "weaponpart" then return "weapons" end
    if J.isa(item, "HandWeapon") then
        if W.materialCategories[c] or t == "base.barehands" then return nil end   -- junk you can swing isn't a weapon (GiftWorth.kind)
        return "weapons"
    end
    if has(t, "empty") then return nil end
    if J.isa(item, "InventoryContainer") then return nil end   -- (a cooler of beer, a cigar box: not food themselves)
    if J.ClothingSlots.ofItem(item) ~= nil then return "clothing" end
    if W.isDrinkOrSmoke(item, t, c) then
        for _, word in ipairs(W.viceWords) do if has(t, word) then return "food" end end
    end
    local _, food = J.call(item, "IsFood")
    if food == true or c == "food" or c == "water" then return "food" end
    return nil
end

return K
