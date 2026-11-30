-- Clothing slots (shared): which clothes a base's Clothing store holds and which body slot each one dresses. The body
-- location is the game's (ItemBodyLocation from 42.13: its text is "base:hat"; older builds a plain "Hat"), read as a key
-- without namespace, case or underscores ("hat", "jacketbulky"). Slots group the locations for the faction window's
-- picker (Head, Face, Torso, Legs, Feet, Hands, Accessories). Bags, holsters, webbing and anything that is a container
-- are no store clothes (StoreKinds.of: none of them is "clothing").

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local S = { known = {}, knownCount = 0, knownCap = 512 }
J.ClothingSlots = S

S.groups = { "head", "face", "torso", "legs", "feet", "hands", "accessories" }
S.nameKeys = { head = "IGUI_ALJ_Clothes_Head", face = "IGUI_ALJ_Clothes_Face", torso = "IGUI_ALJ_Clothes_Torso",
    legs = "IGUI_ALJ_Clothes_Legs", feet = "IGUI_ALJ_Clothes_Feet", hands = "IGUI_ALJ_Clothes_Hands",
    accessories = "IGUI_ALJ_Clothes_Accessories" }

local function set(list) local t = {} for _, k in ipairs(list) do t[k] = true end return t end
S.byGroup = {
    head = set({ "hat", "fullhat" }),
    face = set({ "mask", "maskeyes", "maskfull", "eyes", "lefteye", "righteye" }),
    torso = set({ "tanktop", "tshirt", "shortsleeveshirt", "shirt", "sweater", "sweaterhat", "jacket", "jacketdown", "jacketbulky",
        "jackethat", "jackethatbulky", "jacketsuit", "fulltop", "torso1", "torsoextra", "torsoextravest", "torsoextravestbullet",
        "vesttexture", "jersey", "cuirass", "boilersuit", "dress", "longdress", "fullsuit", "fullsuithead", "fullsuitheadscba",
        "bathrobe", "fullrobe", "bodycostume", "sportshoulderpad", "sportshoulderpadontop" }),
    legs = set({ "pants", "pantsextra", "pantsskinny", "shortpants", "shortsshort", "skirt", "longskirt", "legs1", "legs5", "torso1legs1" }),
    feet = set({ "shoes", "socks" }),
    hands = set({ "hands", "handsleft", "handsright" }),
}
-- Never store clothes: carrying gear (bags, belts, holsters, webbing, straps, air tanks) and what isn't clothing at all.
S.excluded = set({ "back", "belt", "beltextra", "ammostrap", "ankleholster", "shoulderholster", "satchel", "fannypackfront",
    "fannypackback", "webbing", "scba", "scbanotank", "bandage", "wound", "zeddmg", "tail", "bellybutton" })
S.excludedPrefixes = { "makeup", "underwear" }

-- A body location (ItemBodyLocation, its text, or a plain string) as a key, or nil.
function S.key(where)
    if where == nil then return nil end
    local text = string.lower(tostring(where))
    if text == "" or string.find(text, "@", 1, true) then return nil end   -- (a Java object's default text: unusable)
    local last = string.match(text, ".*:(.*)$") or text
    local word = string.match(last, "[%w_]+")
    if word == nil then return nil end
    word = string.gsub(word, "_", "")
    return word ~= "" and word or nil
end

-- The slot a location key dresses, or nil when it is no store clothing (carrying gear, make-up, underwear, unknown).
function S.groupOf(key)
    if type(key) ~= "string" or key == "" or S.excluded[key] then return nil end
    for _, prefix in ipairs(S.excludedPrefixes) do
        if string.sub(key, 1, #prefix) == prefix then return nil end
    end
    for _, g in ipairs(S.groups) do
        if S.byGroup[g] and S.byGroup[g][key] then return g end
    end
    return "accessories"
end

-- Where an item is worn (A-Life's own reading when it is there: body location, else "can be equipped"), or nil.
function S.whereOfItem(item)
    if item == nil then return nil end
    local hydrator = ProjectALife and ProjectALife.ProfileHydrator
    if hydrator ~= nil and type(hydrator.wornLocation) == "function" then
        local ok, where = pcall(hydrator.wornLocation, item)
        if ok then return where end
    end
    local ok, where = J.call(item, "getBodyLocation")
    if ok and where ~= nil and where ~= "" then return where end
    ok, where = J.call(item, "canBeEquipped")
    if ok and where ~= nil and where ~= "" then return where end
    return nil
end

-- Clothes a Clothing store holds: worn clothing in a slot, not a container, not gear with attachment points (holsters,
-- webbing). Returns the location key and slot, or nil.
function S.ofItem(item)
    if item == nil or J.isa(item, "InventoryContainer") then return nil end
    local _, clothing = J.call(item, "IsClothing")
    if clothing ~= true and not J.isa(item, "Clothing") then return nil end
    local _, provided = J.call(item, "getAttachmentsProvided")
    local _, size = J.call(provided, "size")
    if (tonumber(size) or 0) > 0 then return nil end
    local key = S.key(S.whereOfItem(item))
    local group = S.groupOf(key)
    if group == nil then return nil end
    return key, group
end

-- Where an item type is worn: the location (as the game has it, for the exclusive check) and its key; cached per type.
-- A-Life's script reading first (ProfileHydrator.scriptLocation), else a made item.
function S.whereOfType(fullType)
    if type(fullType) ~= "string" or fullType == "" then return nil, nil end
    local hit = S.known[fullType]
    if hit ~= nil then return hit.where, hit.key end
    local where
    local hydrator = ProjectALife and ProjectALife.ProfileHydrator
    if hydrator ~= nil and type(hydrator.scriptLocation) == "function" then
        local ok, found = pcall(hydrator.scriptLocation, fullType)
        if ok then where = found end
    end
    if where == nil and type(instanceItem) == "function" then
        local ok, item = pcall(instanceItem, fullType)
        if ok and item ~= nil then where = S.whereOfItem(item) end
    end
    if S.knownCount >= S.knownCap then S.known, S.knownCount = {}, 0 end
    S.known[fullType] = { where = where, key = S.key(where) }
    S.knownCount = S.knownCount + 1
    return where, S.key(where)
end

-- A location as the game's object where it has them (42.13+: isExclusive takes an ItemBodyLocation, not its text).
local function asLocation(where)
    if type(where) ~= "string" then return where end
    local registry, resource = rawget(_G, "ItemBodyLocation"), rawget(_G, "ResourceLocation")
    if registry == nil or resource == nil or type(registry.get) ~= "function" or type(resource.of) ~= "function" then return where end
    local text = string.find(where, ":", 1, true) and where or ("base:" .. where)
    local ok, found = pcall(function() return registry.get(resource.of(string.lower(text))) end)
    return ok and found or nil
end

-- Do two locations clash: the same key, or exclusive in the game's Human body locations (a hat and a full hat, a jacket
-- and a padded jacket's hood).
function S.clash(whereA, whereB)
    local a, b = S.key(whereA), S.key(whereB)
    if a == nil or b == nil then return false end
    if a == b then return true end
    whereA, whereB = asLocation(whereA), asLocation(whereB)
    if whereA == nil or whereB == nil then return false end
    if BodyLocations == nil or type(BodyLocations.getGroup) ~= "function" then return false end
    local ok, group = pcall(BodyLocations.getGroup, "Human")
    if not ok or group == nil then return false end
    local _, one = J.call(group, "isExclusive", whereA, whereB)
    if one == true then return true end
    local _, two = J.call(group, "isExclusive", whereB, whereA)
    return two == true
end

-- An item's colour as "r,g,b" (A-Life's authored tint), or nil for clothes the game doesn't tint.
function S.tintOf(item)
    local _, random = J.call(item, "allowRandomTint")
    local _, custom = J.call(item, "isCustomColor")
    if random ~= true and custom ~= true then return nil end
    local _, visual = J.call(item, "getVisual")
    local _, clothingItem = J.call(item, "getClothingItem")
    local ok, tint = J.call(visual, "getTint", clothingItem)
    if not ok or tint == nil then return nil end
    local _, r = J.call(tint, "getRedFloat")
    local _, g = J.call(tint, "getGreenFloat")
    local _, b = J.call(tint, "getBlueFloat")
    if not (tonumber(r) and tonumber(g) and tonumber(b)) then return nil end
    return string.format("%.3f,%.3f,%.3f", r, g, b)
end

-- Colour an item as tint says ("r,g,b"); nothing for nil.
function S.paint(item, tint)
    local r, g, b = string.match(tostring(tint or ""), "^%s*([%d%.]+)%s*,%s*([%d%.]+)%s*,%s*([%d%.]+)%s*$")
    r, g, b = tonumber(r), tonumber(g), tonumber(b)
    if not (r and g and b) or item == nil then return false end
    J.call(item, "setColorRed", r)
    J.call(item, "setColorGreen", g)
    J.call(item, "setColorBlue", b)
    J.call(item, "setCustomColor", true)
    local _, visual = J.call(item, "getVisual")
    if visual ~= nil and ImmutableColor ~= nil and type(ImmutableColor.new) == "function" then
        local ok, color = pcall(ImmutableColor.new, r, g, b, 1)
        if ok then J.call(visual, "setTint", color) end
    end
    return true
end

-- ---------------------------------------------------------------- dressing a shell again
-- (Residents' store clothes, Residents/Clothes.lua, and bags lent through Equip, HandGifts/EquipWear.lua)
local function hydrator() return ProjectALife and ProjectALife.ProfileHydrator end

local function listsOf(data)
    local types = type(data) == "table" and type(data.ProjectALifeClothingTypes) == "table" and data.ProjectALifeClothingTypes or {}
    local tints = type(data) == "table" and type(data.ProjectALifeClothingTints) == "table" and data.ProjectALifeClothingTints or {}
    return types, tints
end

-- Does the shell wear what the plan says (the lists A-Life wrote when it dressed them)?
function S.wears(data, plan)
    local types, tints = listsOf(data)
    local clothing = type(plan) == "table" and type(plan.clothing) == "table" and plan.clothing or {}
    if #types ~= #clothing then return false end
    for i, entry in ipairs(clothing) do
        if types[i] ~= entry.itemType or tostring(tints[i] or "") ~= tostring(entry.tint or "") then return false end
    end
    return true
end

local function authored(item)
    local _, data = J.call(item, "getModData")
    return type(data) == "table" and data.ProjectALifeAuthoredClothing == true
end

-- What's inside the authored bags about to come off (what A-Life scavenged into a profile's backpack, what was put in a
-- lent one): taken out, to go into the bag that goes on (S.repack). A list of items.
function S.unpack(items, size, keep)
    local out = {}
    for i = 0, (tonumber(size) or 0) - 1 do
        local item = items:get(i)
        if authored(item) and not (keep and keep[item]) and J.isa(item, "InventoryContainer") then
            local _, inner = J.call(item, "getInventory")
            local okInner, packed = J.call(inner, "getItems")
            local _, n = J.call(okInner and packed or nil, "size")
            local each = {}
            for k = 0, (tonumber(n) or 0) - 1 do each[#each + 1] = packed:get(k) end
            for _, x in ipairs(each) do
                J.removeItem(inner, x)
                out[#out + 1] = x
            end
        end
    end
    return out
end

-- Those items into the shell's bag now (A-Life's own pick: the worn bag with the most room), else its inventory.
function S.repack(shell, inventory, loose)
    if #loose == 0 then return 0 end
    local scavenging = ProjectALife and ProjectALife.Scavenging
    local bag
    if scavenging ~= nil and type(scavenging.bagFor) == "function" then
        local ok, found = pcall(scavenging.bagFor, shell, inventory)
        bag = ok and found or nil
    end
    local n = 0
    for _, x in ipairs(loose) do
        local ok, added = J.call(bag or inventory, "AddItem", x)
        if not (ok and added ~= nil) and bag ~= nil then ok, added = J.call(inventory, "AddItem", x) end
        if ok and added ~= nil then n = n + 1 end
    end
    return n
end

-- Dress the shell as the plan says, the way A-Life dresses it as it spawns: its authored clothes out (and off), the
-- plan's in, marked as A-Life marks them, worn where this machine wears garments (a multiplayer client), the visuals and
-- the lists its presentation sync sends replaced, the model reset. What was in a bag that came off goes into the one now
-- worn, or their inventory. Returns true when it changed anything.
function S.redress(shell, plan)
    if shell == nil or type(plan) ~= "table" or type(plan.clothing) ~= "table" then return false end
    local _, dead = J.call(shell, "isDead")
    if dead == true then return false end
    local _, data = J.call(shell, "getModData")
    if type(data) ~= "table" or S.wears(data, plan) then return false end
    local _, inventory = J.call(shell, "getInventory")
    if inventory == nil then return false end
    local h = hydrator()
    local wearing = h ~= nil and type(h.wearsGarments) == "function" and h.wearsGarments() == true
    local okItems, items = J.call(inventory, "getItems")
    local _, size = J.call(okItems and items or nil, "size")
    -- An authored item the plan still wants (same type in the same slot) stays the same item, so its wear (condition,
    -- holes) isn't made good by dressing them again for another slot's change.
    local spare, kept, claimed = {}, {}, {}
    for i = 0, (tonumber(size) or 0) - 1 do
        local item = items:get(i)
        if authored(item) then
            local _, itemData = J.call(item, "getModData")
            local _, fullType = J.call(item, "getFullType")
            spare[#spare + 1] = { item = item, t = fullType, slot = type(itemData) == "table" and itemData.ProjectALifeClothingSlot or nil }
        end
    end
    for position, entry in ipairs(plan.clothing) do
        for k, r in ipairs(spare) do
            if r.t == entry.itemType and r.slot == entry.slot then
                table.remove(spare, k)
                kept[r.item], claimed[position] = true, r.item
                break
            end
        end
    end
    -- (a kept bag keeps what is in it: only the bags that come off are emptied)
    local loose = S.unpack(items, size, kept)
    for i = (tonumber(size) or 0) - 1, 0, -1 do
        local item = items:get(i)
        if authored(item) and not kept[item] then
            if wearing then J.call(shell, "removeWornItem", item) end
            J.removeItem(inventory, item)
        end
    end
    local visuals, types, tints = {}, {}, {}
    local seed = plan.appearanceSeed or plan.actorUid
    for position, entry in ipairs(plan.clothing) do
        local item = claimed[position]
        local old = item ~= nil
        if old then
            if wearing then J.call(shell, "removeWornItem", item) end
        else
            local ok, made = J.call(inventory, "AddItem", entry.itemType)
            item = ok and made or nil
        end
        if item ~= nil then
            local _, itemData = J.call(item, "getModData")
            if type(itemData) == "table" then
                itemData.ProjectALifeAuthoredClothing = true
                itemData.ProjectALifeClothingSlot = entry.slot
            end
            -- (a kept piece given the profile's colour again loses its custom-colour flag; prepareClothing resets the tint)
            if old and (entry.tint == nil or entry.tint == "") then J.call(item, "setCustomColor", false) end
            if not old and h ~= nil and type(h.issueCondition) == "function" and type(plan.drop) == "table" then pcall(h.issueCondition, item, plan.drop.armorCondition) end
            if h ~= nil and type(h.prepareClothing) == "function" then pcall(h.prepareClothing, item, entry, seed) end
            local _, visual = J.call(item, "getVisual")
            if visual ~= nil then visuals[#visuals + 1] = visual end
            if wearing and h ~= nil and type(h.wear) == "function" then pcall(h.wear, shell, item) end
        end
        types[#types + 1] = entry.itemType
        tints[#tints + 1] = entry.tint or ""
    end
    local okWorn, worn = J.call(shell, "getItemVisuals")
    if okWorn and worn ~= nil then
        J.call(worn, "clear")
        for _, visual in ipairs(visuals) do J.call(worn, "add", visual) end
    end
    S.repack(shell, inventory, loose)
    data.ProjectALifeClothingTypes, data.ProjectALifeClothingTints = types, tints
    if h ~= nil and type(h.dressed) == "table" then h.dressed[shell] = nil end
    J.call(shell, "onWornItemsChanged")
    J.call(shell, "resetModelNextFrame")
    local animations = ProjectALife and ProjectALife.Animations
    if animations ~= nil and type(animations.syncPresentation) == "function" then pcall(animations.syncPresentation, shell) end
    return true
end

-- The shell this machine holds for a uid, or nil.
function S.shellOf(uid)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    return type(binding) == "table" and binding.shell or nil
end

-- The uids whose shells this machine holds: the NPCs it runs (J.aiUids), and on a multiplayer server its copy of every
-- shell (the presentation it sends every client comes from those).
function S.heldUids()
    local out, seen = {}, {}
    for _, uid in ipairs(J.aiUids()) do if not seen[uid] then out[#out + 1], seen[uid] = uid, true end end
    if type(isServer) == "function" and isServer() then
        local watchdog = ProjectALife and ProjectALife.Watchdog
        for uid in pairs(watchdog and type(watchdog.bindings) == "table" and watchdog.bindings or {}) do
            if not seen[uid] then out[#out + 1], seen[uid] = uid, true end
        end
    end
    return out
end

return S
