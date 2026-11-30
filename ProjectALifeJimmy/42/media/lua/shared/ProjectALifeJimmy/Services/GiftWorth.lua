-- Gift worth (shared): what an item is worth as a gift - its kind, supplies for an outpost, standing points.
-- Shared so the Give window can show the worth of each item before you hand anything over; the server
-- (Services/Gifts.lua) adds the daily cap and does the giving.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local W = { ammoPerBox = 20,   -- a box whose count we can't read (see W.rounds; vanilla boxes: W.boxRounds)
    cartonBoxes = 12, crateCartons = 4,   -- boxes in a carton (the game's OpenCarton12), cartons in a Guns of Marz crate
    recipeCount = { min = 5, max = 100 },   -- a round count read from an open-box recipe's name is believed only in here
    value = {   -- { supplies, standing } per item
        food = { 2, 1.5 }, medical = { 3, 3 }, ammo = { 0, 0.25 }, gun = { 0, 8 }, melee = { 0, 2 },
        vice = { 1, 2 }, other = { 0.5, 0.25 }, valuables = { 0, 0.5 } },
    -- Jewellery and watches (kind "valuables", W.jewellery) by how precious: gold, silver or pearl, and gems (or an
    -- expensive watch); plain ones (steel, bone, a friendship bracelet, a digital watch) take the "valuables" row.
    -- All below a meal (food 1.5), first aid (3) or a box of rounds: they feed, heal and arm no one.
    valuableTiers = { precious = { 0, 1 }, gem = { 0, 1.25 } },
    -- Cheap first aid (kind medical all the same: stores and trader demand see it as medical), by name without module:
    -- a tissue, cotton wool or a tongue depressor was worth a bandage or a bottle of pills.
    minorMedical = { Tissue = true, TissueBox = true, CottonBalls = true, CottonBallsBox = true, AlcoholedCottonBalls = true,
        TongueDepressor = true, TongueDepressorBox = true, BandageDirty = true },
    minorValue = { 0.5, 0.25 } }   -- { supplies, standing } per whole item of those
J.GiftWorth = W

local function isa(object, class)
    if object == nil or type(instanceof) ~= "function" then return false end
    local ok, yes = pcall(instanceof, object, class)
    return ok and yes == true
end

local function lower(value) return string.lower(tostring(value or "")) end

-- Drinks that count as vices (not food), by name.
W.viceWords = { "whiskey", "wine", "beer", "vodka", "rum", "gin", "scotch", "bourbon", "tequila", "brandy", "champagne",
    "cider", "liquor", "sake", "mead", "cigar", "tobacco", "cigarette" }
-- Rounds in a box, by calibre (the game's own "open box" recipes); a carton holds 12 boxes.
W.boxRounds = { Bullets9mmBox = 50, Bullets45Box = 50, Bullets38Box = 50, Bullets357Box = 50,
    Bullets44Box = 20, ["308Box"] = 20, ["556Box"] = 20, ["3030Box"] = 20, ShotgunShellsBox = 25 }

local function has(t, word) return string.find(t, word, 1, true) ~= nil end

-- A type's name without its module ("MarzGuns.9x19_Box" -> "9x19_Box"): a box is known by name in any module.
function W.bare(fullType) return (string.gsub(tostring(fullType or ""), "^[^.]*%.", "")) end

-- Planks, branches, sticks and stones are HandWeapons in B42 (you can swing them), but they're materials, free for
-- the picking: not weapons (a stick was worth a knife, and traders took them by the armful).
W.materialCategories = { materialweapon = true, material = true, junk = true }
-- A meal's worth of hunger (the game's fraction: 0.15 = 15 hunger): less nourishing food is worth a share of that.
W.mealHunger = 0.15

-- Loose rounds, boxes and cartons: things with a round count. Magazines (MaxAmmo) and ammo cans and straps (containers)
-- are filed as Ammo or named "bullets"/"shells" too, but aren't rounds: taken for their "1 round", they were destroyed.
function W.isRounds(item)
    if isa(item, "InventoryContainer") then return false end
    local _, maxAmmo = J.call(item, "getMaxAmmo")
    return not ((tonumber(maxAmmo) or 0) > 0)
end

-- Display categories that mean ammo: the game's "Ammo", and Better Sorting's (2313387159) "WepAmmo", which that mod puts
-- on every item the game files as Ammo with no MaxAmmo (rounds, boxes, cartons; its magazines become "WepAmmoMag").
-- With Better Sorting on, Guns of Marz's rounds (SWMG.9x19_Bullet, MarzGuns.12Gauge_Shell_Buckshot: no "bullets" or
-- "shells" in the name) were ammo to nothing here: a store full of them read 0 rounds. Last, the item's script tag
-- base:ammo (every round and box of the game's and Guns of Marz's has it), whatever another mod calls its category.
W.ammoCategories = { ammo = true, wepammo = true }
W.ammoTagKnown = {}
local function ammoTagged(fullType)
    local key = tostring(fullType or "")
    local known = W.ammoTagKnown[key]
    if known ~= nil then return known end
    if type(getScriptManager) ~= "function" then return false end
    local okS, manager = pcall(getScriptManager)
    local _, script = J.call(okS and manager or nil, "FindItem", key)
    local okT, tags = J.call(script, "getTags")
    local yes = has(string.lower(okT and tags ~= nil and tostring(tags) or ""), "base:ammo")
    W.ammoTagKnown[key] = yes
    return yes
end

-- Is a type with this display category ammo (rounds, a box or carton, or a magazine: W.isRounds tells those apart)?
function W.isAmmo(fullType, category)
    local t, c = lower(fullType), lower(category)
    if W.ammoCategories[c] or has(t, "bullets") or has(t, "shells") or W.boxRounds[W.bare(fullType)] then return true end
    return ammoTagged(fullType)
end

-- Something you drink or smoke (the vice words are only read on these): "foraging" has "gin" in it, "twine" has
-- "wine", and a cooler of beer or a cigar box is a container.
function W.isDrinkOrSmoke(item, t, c)
    if isa(item, "InventoryContainer") then return false end
    local _, food = J.call(item, "IsFood")
    local _, fluid = J.call(item, "getFluidContainer")
    return food == true or fluid ~= nil or c == "food" or c == "water" or has(t, "cigar") or has(t, "tobacco")
end

-- ---------------------------------------------------------------- jewellery
-- Jewellery and watches (B42: Clothing, AlarmClockClothing or AlarmClock items filed as Accessory or Memento): rings,
-- necklaces and chokers, earrings, nose and belly-button piercings, bracelets, wrist and pocket watches, lockets, medals,
-- by the vanilla names (each a prefix of the type's name without its module) or a jewellery body location (a mod's). Not
-- dog tags (a name on a chain, not a valuable). Read from the item's script, so a type is enough (traders' lists).
W.jewelleryCategories = { accessory = true, memento = true, jewelry = true, jewellery = true }
W.jewelleryNames = { "necklace", "ring_", "earring", "bracelet", "bellybutton", "nosering", "nosestud", "wristwatch", "pocketwatch",
    "locket", "medal_" }
W.jewelleryLocations = { necklace = true, necklace_long = true, ears = true, eartop = true, nose = true, bellybutton = true,
    left_middlefinger = true, left_ringfinger = true, right_middlefinger = true, right_ringfinger = true, leftwrist = true,
    rightwrist = true }
W.jewelleryNot = { "dogtag" }
-- How precious, by the game's own scrap and gem tags (base:tinygoldscrap, base:diamondjewellery, ...), else by name.
W.gemWords = { "diamond", "ruby", "emerald", "sapphire", "amethyst", "expensive" }
W.preciousWords = { "gold", "silver", "pearl", "platinum" }
W.jewelleryKnown = {}

local function scriptOf(fullType)
    if type(getScriptManager) ~= "function" then return nil end
    local okS, manager = pcall(getScriptManager)
    local _, script = J.call(okS and manager or nil, "FindItem", tostring(fullType or ""))
    return script
end

-- "plain", "precious" or "gem" for jewellery, nil for anything else (cached per type once the scripts can be read).
function W.jewellery(fullType, category)
    local key = tostring(fullType or "")
    local known = W.jewelleryKnown[key]
    if known ~= nil then return known or nil end
    local script = scriptOf(key)
    if category == nil then
        local _, c = J.call(script, "getDisplayCategory")
        category = c
    end
    local out = false
    local name = string.lower(W.bare(key))
    if W.jewelleryCategories[lower(category)] then
        local yes = false
        for _, word in ipairs(W.jewelleryNames) do if string.sub(name, 1, #word) == word then yes = true end end
        if not yes then
            local _, location = J.call(script, "getBodyLocation")
            local loc = string.gsub(lower(location), "^.*:", "")
            yes = W.jewelleryLocations[loc] == true
        end
        for _, word in ipairs(W.jewelleryNot) do if has(name, word) then yes = false end end
        if yes then
            local okT, tags = J.call(script, "getTags")
            local t = string.lower(okT and tags ~= nil and tostring(tags) or "")
            out = "plain"
            for _, word in ipairs(W.preciousWords) do if has(name, word) then out = "precious" end end
            if has(t, "goldscrap") or has(t, "silverscrap") then out = "precious" end
            for _, word in ipairs(W.gemWords) do if has(name, word) or has(t, word .. "jewellery") then out = "gem" end end
        end
    end
    if script ~= nil then W.jewelleryKnown[key] = out end
    return out or nil
end

-- What kind of gift an item is. Category before names: alcohol wipes and bandages are first aid, not drink;
-- empties are rubbish; any liquor is a vice, not food.
function W.kind(item)
    local _, fullType = J.call(item, "getFullType")
    local _, category = J.call(item, "getDisplayCategory")
    local t, c = lower(fullType), lower(category)
    if isa(item, "HandWeapon") then
        local _, ranged = J.call(item, "isRanged")
        if ranged == true then return "gun" end
        if W.materialCategories[c] then return "other" end
        if t ~= "base.barehands" then return "melee" end
    end
    if W.isAmmo(fullType, category) and W.isRounds(item) then return "ammo" end
    if c == "firstaid" or c == "medical" then return "medical" end
    if W.jewelleryCategories[c] and W.jewellery(fullType, category) ~= nil then return "valuables" end
    if has(t, "empty") then return "other" end
    if W.isDrinkOrSmoke(item, t, c) then
        for _, word in ipairs(W.viceWords) do if has(t, word) then return "vice" end end
    end
    local _, food = J.call(item, "IsFood")
    if food == true or c == "food" or c == "water" then return "food" end
    return "other"
end

-- The round count in an open-box recipe's name (lower case), only where a count goes: OpenBoxOf25Bullets (Guns of Marz),
-- OpenBoxOfBullets50 (the game's), OpenBox100; and only within W.recipeCount. A calibre in the name isn't a count:
-- Open556Box, OpenBox9mmAmmo or OpenBoxOf308 were read as 556, 9 and 308 rounds, and an over-read box handed back
-- hundreds of loose rounds that were never in it (review, 0.4.5 hotfix). nil: count unknown (W.ammoPerBox).
W.recipeCountForms = { "of(%d+)bullets$", "of(%d+)rounds$", "of(%d+)shells$", "of(%d+)$", "bullets(%d+)$", "rounds(%d+)$",
    "shells(%d+)$", "^openbox(%d+)$" }
function W.recipeRounds(recipe)
    local r = string.lower(tostring(recipe or ""))
    for _, form in ipairs(W.recipeCountForms) do
        local n = tonumber(string.match(r, form))
        if n then return (n >= W.recipeCount.min and n <= W.recipeCount.max) and n or nil end
    end
    return nil
end

-- What a box or carton's script says (a mod's ammo, which W.boxRounds doesn't know): "box", rounds (tags like
-- marzguns:ammobox25, or an open-box recipe with a count: W.recipeRounds); "carton", boxes or nil (marzguns:ammocarton,
-- OpenCarton12); "crate" (marzguns:ammocrate). nil when there's no script or it says none of these (W.rounds then goes
-- by the name: a box W.ammoPerBox).
local function fromScript(fullType)
    if type(getScriptManager) ~= "function" then return nil end
    local okS, manager = pcall(getScriptManager)
    local _, script = J.call(okS and manager or nil, "FindItem", fullType)
    if script == nil then return nil end
    local okT, tags = J.call(script, "getTags")
    local _, recipe = J.call(script, "getDoubleClickRecipe")
    local t = string.lower(okT and tags ~= nil and tostring(tags) or "")   -- (the game's tag set reads "[base:ammo, marzguns:ammobox25]")
    local r = string.lower(tostring(recipe or ""))
    local n = tonumber(string.match(t, "ammobox(%d+)"))
    if n and n > 0 then return "box", n end
    if has(t, "ammocrate") or has(r, "crate") then return "crate" end
    if has(t, "ammocarton") or has(r, "carton") then return "carton", tonumber(string.match(r, "carton(%d+)")) end
    n = has(r, "box") and W.recipeRounds(r) or nil
    if n then return "box", n end
    return nil
end

-- Swap one word of a type's name ("MarzGuns.9x19_Carton" -> "MarzGuns.9x19_Box"), the module left alone; nil if absent.
local function swapped(fullType, from, to)
    local s = tostring(fullType or "")
    local module, name = string.match(s, "^(.-%.)(.*)$")
    if module == nil then module, name = "", s end
    local out, n = string.gsub(name, from, to, 1)
    return n > 0 and module .. out or nil
end

-- Rounds of ammo in an item: a vanilla box by calibre (in any module), else what its script says, else by name (a box
-- W.ammoPerBox, a carton 12 boxes, a crate 4 cartons); anything else one round. A mod's box used to count 1: arming one
-- gun took 15 whole Guns of Marz boxes. Cached per type (the store walks read every item often).
W.roundsKnown = {}
function W.rounds(fullType)
    local key = tostring(fullType or "")
    local known = W.roundsKnown[key]
    if known ~= nil then return known end
    local name = W.bare(key)
    local n = W.boxRounds[name]
    if n == nil then
        local form, count = fromScript(key)
        local lname = string.lower(name)
        if form == nil then
            if has(lname, "crate") then form = "crate" elseif has(lname, "carton") then form = "carton" elseif has(lname, "box") then form = "box" end
        end
        if form == "box" then n = count or W.ammoPerBox
        elseif form == "carton" then
            local box = swapped(key, "Carton", "Box")
            n = (count or W.cartonBoxes) * (box and W.rounds(box) or W.ammoPerBox)
        elseif form == "crate" then
            local carton = swapped(key, "Crate", "Carton")
            n = W.crateCartons * (carton and W.rounds(carton) or W.cartonBoxes * W.ammoPerBox)
        else n = 1 end
    end
    if type(getScriptManager) == "function" then W.roundsKnown[key] = n end   -- (not before the scripts can be read)
    return n
end

-- The loose round an item is a copy of (its own AmmoType's item key: Guns of Marz has MarzGuns.9x19_Bullet beside the
-- framework's SWMG.9x19_Bullet), or nil.
function W.roundKey(item)
    local _, ammoType = J.call(item, "getAmmoType")
    local _, key = J.call(ammoType, "getItemKey")
    return type(key) == "string" and key ~= "" and key or nil
end

-- Calibre families (Gunworks / SWMG, 3722064198, the framework Guns of Marz is built on): there a gun loads every round of
-- its family, not only its own AmmoType's: a vanilla pistol takes SWMG.9x19_Bullet, a 5.56 rifle its hollow points and
-- .223, a shotgun slugs as well as buckshot. A-Life's NPCs carry vanilla guns, so matching only a gun's own round and box
-- left Guns of Marz ammo in an Ammo store fitting none of them. Read from the framework's own registry when it's loaded
-- (its tables { [gun or magazine type] = family } and { [family] = { { type = round type }, ... } }, filled as the mods
-- load and on OnInitGlobalModData, before any gun here is asked about); without it nothing changes.
W.familyModule = "WeaponSystems/Utils/Ammo"
function W.families()
    if type(SWMG_AmmoTypes) ~= "table" or type(require) ~= "function" then return nil end   -- (the framework's global: never require a missing file)
    local ok, m = pcall(require, W.familyModule)
    if not ok or type(m) ~= "table" or type(m.ItemAmmoFamily) ~= "table" or type(m.AmmoFamilies) ~= "table" then return nil end
    return m
end

-- The round types of a gun's family, and the family's name; nil when it has none (or there's no framework). The family
-- is the gun's own entry, else its magazine's (Guns of Marz lists most magazine-fed guns by magazine: M16A3 by
-- 556x45Magazine30_STANAG), else the family that lists the gun's own round (a gun no one registered still loads its kin).
local function roundsOf(list)
    if type(list) ~= "table" then return nil end
    local out = {}
    for _, entry in ipairs(list) do
        if type(entry) == "table" and type(entry.type) == "string" and entry.type ~= "" then out[#out + 1] = entry.type end
    end
    return #out > 0 and out or nil
end
function W.familyRounds(gunType, magazineType, roundKey)
    local m = W.families()
    if m == nil then return nil end
    local family = m.ItemAmmoFamily[gunType]
    if family == nil and magazineType ~= nil then family = m.ItemAmmoFamily[magazineType] end
    local out = family ~= nil and roundsOf(m.AmmoFamilies[family]) or nil
    if out ~= nil or roundKey == nil then return out, out and family or nil end
    for name, list in pairs(m.AmmoFamilies) do
        local rounds = roundsOf(list)
        for _, t in ipairs(rounds or {}) do if t == roundKey then return rounds, name end end
    end
    return nil
end

-- The names (no module, as W.bare) of the box a loose round comes in, by the game's and Guns of Marz's naming:
-- Bullets9mm -> Bullets9mmBox, 308Bullets -> 308Box, 9x19_Bullet -> 9x19_Box, 556x45_Bullet_HollowPoint ->
-- 556x45_Box_HollowPoint, 12Gauge_Shell_Slug -> 12Gauge_Box_Slug. (A name no box has matches nothing.)
function W.boxNames(roundType)
    local name = W.bare(roundType)
    local out = { name .. "Box" }
    for _, word in ipairs({ "Bullets", "Bullet", "Shells", "Shell" }) do
        local s, n = string.gsub(name, word, "Box", 1)
        if n > 0 then out[#out + 1] = s break end
    end
    return out
end

-- What a gun takes, for residents' rounds (Manage.roundsFor) and scavenged rounds (Manage.storeRounds):
-- { key = its loose round (its AmmoType's item key: what the game reloads it with, ISReloadWeaponAction), box = its
-- AmmoBox, perBox = rounds in that box, carton = the box's carton by name (Bullets9mmBox -> Bullets9mmCarton,
-- 9x19_Box -> 9x19_Carton) }, or nil when it takes no ammo or it can't be read here. With a calibre family (W.familyRounds)
-- also family = its name, rounds = { [round type] = true } and boxes / cartons = { [name without module] = the round they
-- hold } for every round of it. Cached per type.
W.ammoKnown = {}
function W.ammoOf(gunType)
    if type(gunType) ~= "string" or gunType == "" then return nil end
    local known = W.ammoKnown[gunType]
    if known ~= nil then return known or nil end
    if type(instanceItem) ~= "function" then return nil end
    local ok, gun = pcall(instanceItem, gunType)
    if not ok or gun == nil then return nil end
    local key = W.roundKey(gun)
    local out = false
    if key ~= nil then
        out = { key = key }
        local _, box = J.call(gun, "getAmmoBox")
        if type(box) == "string" and box ~= "" then
            local per = W.rounds(box)
            out.box, out.perBox, out.carton = box, per > 1 and per or W.ammoPerBox, swapped(box, "Box", "Carton")
        end
        local _, magazine = J.call(gun, "getMagazineType")
        local family, name = W.familyRounds(gunType, type(magazine) == "string" and magazine ~= "" and magazine or nil, key)
        if family ~= nil then
            out.family, out.rounds, out.boxes, out.cartons = name, {}, {}, {}
            for _, round in ipairs(family) do
                out.rounds[round] = true
                for _, b in ipairs(W.boxNames(round)) do
                    if out.boxes[b] == nil then out.boxes[b] = round end
                    local c = swapped(b, "Box", "Carton")
                    if c ~= nil and out.cartons[c] == nil then out.cartons[c] = round end
                end
            end
        end
    end
    W.ammoKnown[gunType] = out
    return out or nil
end

-- Does a counted type fit what a gun takes (ammo: W.ammoOf), and how: "loose" its rounds (by type, or a round whose own
-- AmmoType is the gun's: roundKey), "box" its AmmoBox, "carton" that box's carton; then the same for the rest of its
-- calibre family (boxes and cartons by name in any module); nil when it doesn't. The one rule for arming (Residents'
-- Manage.roundsFor, through W.fits) and for the stores' count by calibre (Residents' Stores.lua).
function W.fitStep(fullType, roundKey, ammo)
    if fullType == nil or type(ammo) ~= "table" then return nil end
    if fullType == ammo.key or (roundKey ~= nil and roundKey == ammo.key) then return "loose" end
    if ammo.box ~= nil and fullType == ammo.box then return "box" end
    if ammo.carton ~= nil and fullType == ammo.carton then return "carton" end
    if ammo.rounds ~= nil and (ammo.rounds[fullType] or (roundKey ~= nil and ammo.rounds[roundKey])) then return "loose" end
    local name = W.bare(fullType)
    if ammo.boxes ~= nil and ammo.boxes[name] ~= nil then return "box" end
    if ammo.cartons ~= nil and ammo.cartons[name] ~= nil then return "carton" end
    return nil
end

-- Does a store item fit the gun at this step ("loose", "box", "carton")? (Moved here from Manage.lua.)
function W.fits(item, fullType, ammo, step)
    return W.fitStep(fullType, step == "loose" and W.roundKey(item) or nil, ammo) == step
end

-- Is there anything to look for at this step (a box or carton of its own or of its family)?
function W.hasStep(ammo, step)
    if step == "loose" then return true end
    return ammo[step] ~= nil or ammo[step == "box" and "boxes" or "cartons"] ~= nil
end

-- The rounds one item of a counted type is worth to that gun at its step, as arming takes them (Manage.roundsFor): a loose
-- round 1, its own box the gun's box count, a family box its own count, a carton what its type says.
function W.stepRounds(fullType, ammo, step)
    if step == "loose" then return 1 end
    if step == "box" then
        if fullType == ammo.box then return tonumber(ammo.perBox) or W.ammoPerBox end
        local n = W.rounds(fullType)
        return n > 1 and n or W.ammoPerBox
    end
    return W.rounds(fullType)
end

-- What an opened box or carton that fits at this step holds, for what arming hands back: its loose round, and for a carton
-- its box type and that box's rounds (the gun's own, or by name: MarzGuns.9x19_Carton -> MarzGuns.9x19_Box).
function W.contents(fullType, ammo, step)
    local name = W.bare(fullType)
    if step == "carton" then
        if fullType == ammo.carton then return ammo.key, ammo.box, ammo.perBox end
        local box = swapped(fullType, "Carton", "Box")
        local per = box ~= nil and W.rounds(box) or 0
        return ammo.cartons and ammo.cartons[name] or ammo.key, box, per > 1 and per or W.ammoPerBox
    end
    if step == "box" and fullType ~= ammo.box and ammo.boxes ~= nil and ammo.boxes[name] ~= nil then return ammo.boxes[name] end
    return ammo.key
end

-- { supplies, standing } of one whole item of this type and kind: the kind's row, but the cheap first aid of W.minorMedical
-- and jewellery by how precious (W.valuableTiers).
function W.valueOf(fullType, kind)
    if kind == "medical" and W.minorMedical[W.bare(fullType)] == true then return W.minorValue end
    if kind == "valuables" then return W.valuableTiers[W.jewellery(fullType) or "plain"] or W.value.valuables end
    return W.value[kind] or W.value.other
end

-- Standing worth of one item of this type and kind (no item needed: traders' stock is a list, not items).
-- Returns standing, rounds (ammo). A cigarette carton is ten packs.
function W.worthOf(fullType, kind)
    local value = W.valueOf(fullType, kind)
    if kind == "ammo" then
        local rounds = W.rounds(fullType)
        return value[2] * rounds, rounds
    elseif kind == "vice" and string.find(lower(fullType), "carton", 1, true) then
        return value[2] * 10, 0
    end
    return value[2], 0
end

-- How much of a food item's worth it carries (0-1): a drink by how full it is (an empty bottle nothing), food by how
-- nourishing (a worm or a berry a tenth of a meal). No hunger value (a closed tin, salt): all of it.
function W.foodShare(item)
    local _, fluid = J.call(item, "getFluidContainer")
    if fluid ~= nil then
        local _, amount = J.call(fluid, "getAmount")
        local _, capacity = J.call(fluid, "getCapacity")
        amount, capacity = tonumber(amount), tonumber(capacity)
        if amount ~= nil and capacity ~= nil and capacity > 0 then return math.max(0, math.min(1, amount / capacity)) end
        return 1
    end
    local okH, hunger = J.call(item, "getHungChange")
    if not okH or tonumber(hunger) == nil then okH, hunger = J.call(item, "getHungerChange") end
    hunger = math.abs(tonumber(hunger) or 0)
    if hunger <= 0 then return 1 end
    return math.max(0.1, math.min(1, hunger / W.mealHunger))
end

-- How much of a first-aid item's worth it carries (0-1): a drainable (pills, wipes, a box of tissues) by the uses it has
-- left, everything else (a bandage, a splint) all of it. An item whose uses can't be read counts whole.
function W.useShare(item)
    local _, drainable = J.call(item, "IsDrainable")
    if drainable ~= true then return 1 end
    local _, uses = J.call(item, "getCurrentUses")
    local _, most = J.call(item, "getMaxUses")
    uses, most = tonumber(uses), tonumber(most)
    if uses ~= nil and most ~= nil and most > 0 then return math.max(0, math.min(1, uses / most)) end
    local _, fraction = J.call(item, "getCurrentUsesFloat")
    fraction = tonumber(fraction)
    if fraction ~= nil then return math.max(0, math.min(1, fraction)) end
    return 1
end

-- The share of an item's worth it carries by what it is: food by how much is left to eat or drink (W.foodShare),
-- first aid by the uses it has left (W.useShare), anything else all of it. One rule for the quote, the Give and Trade
-- windows' stacks and the stores' supplies, which all read worth through W.worth.
function W.share(item, kind)
    if kind == "food" then return W.foodShare(item) end
    if kind == "medical" then return W.useShare(item) end
    return 1
end

-- Supplies, standing, rounds (ammo) for one item. Rotten food is worth nothing (it made a standing farm of rot).
function W.worth(item)
    local kind = W.kind(item)
    local _, rotten = J.call(item, "isRotten")
    if rotten == true then return kind, 0, 0, 0 end
    local _, fullType = J.call(item, "getFullType")
    local value = W.valueOf(fullType, kind)
    local standing, rounds = W.worthOf(fullType, kind)
    local share = W.share(item, kind)
    return kind, value[1] * share, standing * share, rounds
end

-- Trading: what they ask over the worth of their things, by how they feel about you (hostile won't trade).
W.markup = { allied = 1.0, friendly = 1.15, neutral = 1.35, careful = 1.6 }

-- What one of your things is worth to them, given what they need ({ food = 1.6, ... }).
function W.tradeValue(item, wants)
    local kind, _, standing = W.worth(item)
    return standing * (type(wants) == "table" and tonumber(wants[kind]) or 1)
end

-- Is the deal on? offer: your things' worth to them; ask: their things' worth. Returns fair, surplus (a gift),
-- and what they'd need from you.
function W.deal(offer, ask, markup)
    local need = (tonumber(ask) or 0) * (tonumber(markup) or 1)
    local fair = (tonumber(offer) or 0) + 1e-9 >= need
    return fair, math.max(0, (tonumber(offer) or 0) - need), need
end

-- ---------------------------------------------------------------- caffeine
-- What in an item keeps someone awake (the game's own: B42.21 items and fluids with a fatigueChange): "pills" (Vitamins,
-- the caffeine pills), "coffee" (instant coffee, or a cup of it), "tea", "beans" (chocolate-covered coffee beans), "cola"
-- (colas and sodas); nil for anything else or an empty cup. Needs (Server.lua S.caffeine) says how much each wakes them.
W.caffeineTypes = { ["Base.PillsVitamins"] = "pills", ["Base.Coffee2"] = "coffee", ["Base.Teabag2"] = "tea",
    ["Base.ChocolateCoveredCoffeeBeans"] = "beans" }
W.caffeineFluids = { Coffee = "coffee", Tea = "tea", Cola = "cola", ColaDiet = "cola", GingerAle = "cola", SodaPop = "cola",
    SodaBlueberry = "cola", SodaBubblegum = "cola", SodaLime = "cola", SodaGrape = "cola", SodaPineapple = "cola", SodaStrewberry = "cola" }
function W.caffeine(item)
    local _, fullType = J.call(item, "getFullType")
    local known = fullType ~= nil and W.caffeineTypes[fullType] or nil
    if known ~= nil then return known end
    local _, fluid = J.call(item, "getFluidContainer")
    if fluid == nil then return nil end
    local _, empty = J.call(fluid, "isEmpty")
    if empty == true then return nil end
    local _, primary = J.call(fluid, "getPrimaryFluid")
    local _, name = J.call(primary, "getFluidTypeString")
    return name ~= nil and W.caffeineFluids[tostring(name)] or nil
end

return W
