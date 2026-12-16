-- WolfBond Family Provide Bridge
-- WolfForge v1.2
--
-- Purpose:
--   Direct inventory-based family care:
--     * feed a held/carried BabyCare infant from either spouse inventory
--     * change/clean/comfort/check a BabyCare infant without pathing or timed actions
--     * provide toys, food, and drinks to ChildProfile records
--
-- Safety:
--   Inventory/profile state only. No pathing, no timed actions, no animations,
--   no body/model mutation, no automatic care loops.

WolfBond = WolfBond or {}
WolfBond.FamilyProvideBridge = WolfBond.FamilyProvideBridge or {}

local Provide = WolfBond.FamilyProvideBridge
Provide.version = "v1.8-family-provide-item-recipe-distribution-polish"

WolfBond.Config = WolfBond.Config or {}
if WolfBond.Config.familyProvideBridgeEnabled == nil then WolfBond.Config.familyProvideBridgeEnabled = true end
if WolfBond.Config.familyProvideBridgeDebug == nil then WolfBond.Config.familyProvideBridgeDebug = false end
if WolfBond.Config.familyProvideContextStatusOptions == nil then WolfBond.Config.familyProvideContextStatusOptions = true end

local FEED_REPLACEMENTS = {
    ["WolfBond.BottleMilk"] = "WolfBond.BottleEmpty",
    ["WolfBond.BabyFoodJar"] = "Base.EmptyJar",
    ["WolfBondBabyCare.Biberon_milk"] = "WolfBondBabyCare.Empty_Biberon",
    ["WolfBondBabyCare.Biberon_strawberry"] = "WolfBondBabyCare.Empty_Biberon",
    ["WolfBondBabyCare.Biberon_blueberry"] = "WolfBondBabyCare.Empty_Biberon",
    ["WolfBondBabyCare.Biberon_carrot"] = "WolfBondBabyCare.Empty_Biberon",
    ["WolfBondBabyCare.Baby_OpenFoodJarApple"] = "Base.EmptyJar",
    ["WolfBondBabyCare.Baby_OpenFoodJarBanana"] = "Base.EmptyJar",
    ["WolfBondBabyCare.Baby_OpenFoodJarPear"] = "Base.EmptyJar",
    ["WolfBondBabyCare.Baby_OpenFoodJarPeas"] = "Base.EmptyJar",
    ["WolfBondBabyCare.Baby_OpenFoodJarCarrot"] = "Base.EmptyJar",
    ["WolfBondBabyCare.Baby_OpenFoodJarSalmon"] = "Base.EmptyJar",
    ["WolfBondBabyCare.Baby_OpenFoodJarVeal"] = "Base.EmptyJar",
    ["WolfBondBabyCare.Baby_OpenFoodJarHamburger"] = "Base.EmptyJar",
    ["WolfBondBabyCare.Baby_ClosedFoodJarApple"] = "Base.EmptyJar",
    ["WolfBondBabyCare.Baby_ClosedFoodJarBanana"] = "Base.EmptyJar",
    ["WolfBondBabyCare.Baby_ClosedFoodJarPear"] = "Base.EmptyJar",
    ["WolfBondBabyCare.Baby_ClosedFoodJarPeas"] = "Base.EmptyJar",
    ["WolfBondBabyCare.Baby_ClosedFoodJarCarrot"] = "Base.EmptyJar",
    ["WolfBondBabyCare.Baby_ClosedFoodJarSalmon"] = "Base.EmptyJar",
    ["WolfBondBabyCare.Baby_ClosedFoodJarVeal"] = "Base.EmptyJar",
    ["WolfBondBabyCare.Baby_ClosedFoodJarHamburger"] = "Base.EmptyJar",
    ["WolfBondBabyCare.Baby_foodBowlBlueberry"] = "Base.Bowl",
    ["WolfBondBabyCare.Baby_foodBowlCarrot"] = "Base.Bowl",
    ["WolfBondBabyCare.Baby_foodBowlStrawberry"] = "Base.Bowl",
    ["WolfBondBabyCare.Baby_foodBowlBroccoli"] = "Base.Bowl",
    ["WolfBondBabyCare.Baby_foodBowlMeat"] = "Base.Bowl",
    ["WolfBondBabyCare.Baby_foodBowlFish"] = "Base.Bowl",
}

local function log(msg)
    if WolfBond.Config and WolfBond.Config.familyProvideBridgeDebug == true then
        print("[WolfBondFamilyProvide] " .. tostring(msg))
    end
end

local function safe(label, fn, fallback)
    local ok, result = pcall(fn)
    if ok then
        if result == nil then return fallback end
        return result
    end
    log("safe failed " .. tostring(label) .. " err=" .. tostring(result))
    return fallback
end

local function n(value, fallback)
    if type(value) == "number" then return value end
    if type(value) == "string" then
        local ok, result = pcall(function() return tonumber(value) end)
        if ok and result ~= nil then return result end
    end
    return fallback or 0
end

local function clamp(value, lo, hi)
    value = n(value, 0)
    if value < lo then return lo end
    if value > hi then return hi end
    return value
end

local function emitFamilyCareRelationship(player, kind, detail)
    if not player then return false end
    if not (TDDUP and TDDUP.RelationshipEvents and TDDUP.RelationshipEvents.Emit) then return false end
    local spouse = TDDUP.MoodArc and TDDUP.MoodArc.GetActiveSpouse and TDDUP.MoodArc.GetActiveSpouse() or nil
    if not spouse or spouse == player then return false end
    local ok = pcall(TDDUP.RelationshipEvents.Emit, "family_care", player, spouse, {
        cooldownKey = tostring(kind or "care"),
        kind = tostring(kind or "care"),
        reason = "family_care_completed",
        detail = tostring(detail or kind or "care"),
    })
    return ok == true
end

local function now()
    if getGametimeTimestamp then return getGametimeTimestamp() end
    if getWorldHours then return getWorldHours() * 3600 end
    return 0
end

local function fullType(item)
    return item and safe("fullType", function() return item.getFullType and item:getFullType() or "" end, "") or ""
end

local function displayName(item)
    if not item then return "item" end
    return safe("displayName", function()
        if item.getDisplayName then return item:getDisplayName() end
        if item.getName then return item:getName() end
        if item.getFullType then return item:getFullType() end
        return tostring(item)
    end, "item")
end

local function actorName(actor)
    if not actor then return "your spouse" end
    if WolfBond and WolfBond.getDisplayName then
        local name = safe("WolfBond.getDisplayName", function() return WolfBond.getDisplayName(actor) end, nil)
        if name and tostring(name) ~= "" then return tostring(name) end
    end
    if actor.getFullName then
        local name = safe("getFullName", function() return actor:getFullName() end, nil)
        if name and tostring(name) ~= "" then return tostring(name) end
    end
    return "your spouse"
end

local function getActualItems(items)
    if ISInventoryPane and ISInventoryPane.getActualItems then
        local ok, actual = pcall(function() return ISInventoryPane.getActualItems(items) end)
        if ok and actual then return actual end
    end
    return items or {}
end

local function flatten(items)
    local out = {}
    local seen = {}
    local function add(obj)
        if not obj then return end
        if obj.getFullType and seen[obj] ~= true then
            seen[obj] = true
            out[#out + 1] = obj
            return
        end
        if type(obj) == "table" then
            if obj.items and type(obj.items) == "table" then
                for _, child in ipairs(obj.items) do add(child) end
            elseif obj.item then
                add(obj.item)
            else
                for _, child in ipairs(obj) do add(child) end
            end
        end
    end
    add(getActualItems(items))
    return out
end

local function invItems(actor)
    local out = {}
    if not actor or not actor.getInventory then return out end
    local inv = safe("inventory", function() return actor:getInventory() end, nil)
    local items = inv and inv.getItems and safe("items", function() return inv:getItems() end, nil) or nil
    if not items or not items.size or not items.get then return out end
    local size = n(safe("size", function() return items:size() end, 0), 0)
    for i = 0, size - 1 do
        local item = safe("item", function() return items:get(i) end, nil)
        if item then out[#out + 1] = item end
    end
    return out
end

local function pairActors(playerIndex)
    local player = getSpecificPlayer and getSpecificPlayer(playerIndex or 0) or getPlayer and getPlayer() or nil
    local spouse = WolfCompanion and WolfCompanion.findNearbyInactiveMember and WolfCompanion.findNearbyInactiveMember(playerIndex or 0) or nil
    return player, spouse
end

local function isBabyFeed(item)
    return FEED_REPLACEMENTS[fullType(item)] ~= nil
end

local function isDiaperItem(item)
    local ft = fullType(item)
    return ft == "WolfBond.Diaper" or ft == "WolfBond.DiaperPack" or ft == "WolfBondBabyCare.Diaper" or ft == "WolfBondBabyCare.ClothDiaper" or ft == "WolfBondBabyCare.DiaperPack96"
end

local function isWipesItem(item)
    local ft = fullType(item)
    local text = string.lower(tostring(ft) .. " " .. displayName(item))
    if ft == "WolfBond.BabyWipesPack" or ft == "WolfBondBabyCare.BabyWipesPack" then return true end
    if text:find("babywipes", 1, true) or text:find("baby wipes", 1, true) then return true end
    if text:find("tabas", 1, true) and text:find("wipe", 1, true) then return true end
    if text:find("takeabath", 1, true) and text:find("wipe", 1, true) then return true end
    if text:find("take a bath", 1, true) and text:find("wipe", 1, true) then return true end
    if text:find("bathandshower", 1, true) and text:find("wipe", 1, true) then return true end
    return false
end

local function isBabyComfortItem(item)
    local ft = fullType(item)
    local text = string.lower(ft .. " " .. displayName(item))
    return ft == "WolfBondBabyCare.bb_Monkey" or text:find("plush", 1, true) or text:find("toy", 1, true)
        or text:find("blanket", 1, true) or text:find("teddy", 1, true) or text:find("monkey", 1, true)
end

local function babyFoodKind(item)
    local ft = string.lower(fullType(item) or "")
    if ft:find("biberon") or ft:find("milk") then return "biberon_milk" end
    if ft:find("jar") then return "jar_food" end
    if ft:find("bowl") then return "bowl_food" end
    return "baby_food"
end

local function isFoodItem(item)
    if not item then return false end
    local okFood = safe("isFood", function()
        if item.isFood then return item:isFood() end
        if item.IsFood then return item:IsFood() end
        return false
    end, false)
    if okFood == true then return true end
    local text = string.lower(fullType(item) .. " " .. displayName(item))
    if text:find("rotten", 1, true) then return false end
    return text:find("food", 1, true) or text:find("bread", 1, true) or text:find("fruit", 1, true)
        or text:find("vegetable", 1, true) or text:find("canned", 1, true) or text:find("soup", 1, true)
        or text:find("stew", 1, true) or text:find("meat", 1, true)
end

local function isDrinkItem(item)
    if not item then return false end
    local text = string.lower(fullType(item) .. " " .. displayName(item))
    if text:find("alcohol", 1, true) or text:find("whiskey", 1, true) or text:find("beer", 1, true) or text:find("wine", 1, true) then
        return false
    end
    if text:find("water", 1, true) or text:find("juice", 1, true) or text:find("milk", 1, true) or text:find("drink", 1, true) then return true end
    local ok = safe("canStoreWater", function()
        if item.canStoreWater then return item:canStoreWater() end
        if item.isWaterSource then return item:isWaterSource() end
        return false
    end, false)
    return ok == true
end

local function removeAndReplace(player, item, replacement)
    if not player or not player.getInventory or not item then return false end
    local inv = safe("inventory", function() return player:getInventory() end, nil)
    if not inv then return false end
    safe("remove", function() if inv.Remove then inv:Remove(item) end end, nil)
    if replacement and replacement ~= "" then
        safe("addReplacement", function() if inv.AddItem then inv:AddItem(replacement) end end, nil)
    end
    return true
end

local function chargeKey(item)
    return "WolfBondProvideCharges:" .. tostring(fullType(item))
end

local function consumeChargedSupply(player, item, maxCharges, replacementWhenEmpty)
    if not item or not item.getModData then return removeAndReplace(player, item, replacementWhenEmpty) end
    local md = safe("itemModData", function() return item:getModData() end, nil)
    if not md then return removeAndReplace(player, item, replacementWhenEmpty) end
    local key = chargeKey(item)
    local remaining = n(md[key], maxCharges)
    if remaining <= 1 then
        md[key] = 0
        return removeAndReplace(player, item, replacementWhenEmpty)
    end
    md[key] = remaining - 1
    log("charged supply used item=" .. tostring(fullType(item)) .. " remaining=" .. tostring(md[key]))
    return true
end

local function consumeDiaper(player, item)
    local ft = fullType(item)
    if ft == "WolfBondBabyCare.DiaperPack96" then
        return consumeChargedSupply(player, item, 96, nil)
    end
    if ft == "WolfBondBabyCare.ClothDiaper" then
        return removeAndReplace(player, item, "WolfBondBabyCare.UsedClothDiaper")
    end
    return removeAndReplace(player, item, "WolfBondBabyCare.UsedDiaper")
end

local function consumeWipe(player, item)
    return consumeChargedSupply(player, item, 80, nil)
end

local function say(actor, text)
    if not actor or not text or tostring(text) == "" then return end
    if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
        safe("pairedDialogue", function() WolfBond.PairedDialogue.say(actor, text, nil) end, nil)
    elseif actor.Say then
        safe("say", function() actor:Say(text) end, nil)
    end
end

local function findBabies(player, spouse)
    local out = {}
    for _, actor in ipairs({ player, spouse }) do
        if actor then
            for _, item in ipairs(invItems(actor)) do
                if WolfBondBabyCare and WolfBondBabyCare.IsBabyOrCarrier and WolfBondBabyCare.IsBabyOrCarrier(item) then
                    out[#out + 1] = { item = item, holder = actor }
                end
            end
        end
    end
    return out
end

local function findChildProfiles(player, spouse)
    local out = {}
    for _, actor in ipairs({ player, spouse }) do
        if actor then
            for _, item in ipairs(invItems(actor)) do
                if WolfBondChildhood and WolfBondChildhood.IsChildProfileMarker and WolfBondChildhood.IsChildProfileMarker(item) then
                    local record = WolfBondChildhood.GetRecord and WolfBondChildhood.GetRecord(item) or nil
                    if record then out[#out + 1] = { item = item, holder = actor, record = record } end
                end
            end
        end
    end
    return out
end

local function bestBaby(player, spouse)
    local babies = findBabies(player, spouse)
    local best = nil
    local bestScore = -1
    for _, rec in ipairs(babies) do
        local state = WolfBondBabyCare and WolfBondBabyCare.GetBabyState and WolfBondBabyCare.GetBabyState(rec.item) or nil
        local hunger = n(state and state.hunger, 0)
        local wet = n(state and state.diaperWetness, 0)
        local hygieneNeed = 100 - n(state and state.hygiene, 100)
        local comfortNeed = 100 - n(state and state.comfort, 100)
        local score = hunger + wet + hygieneNeed + comfortNeed
        if state and state.diaperSoiled == true then score = score + 100 end
        if not best or score > bestScore then
            best = rec
            bestScore = score
        end
    end
    return best
end

local function selectedBabyFromItem(item, player, spouse)
    if item and WolfBondBabyCare and WolfBondBabyCare.IsBabyOrCarrier and WolfBondBabyCare.IsBabyOrCarrier(item) then
        return { item = item, holder = player }
    end
    return bestBaby(player, spouse)
end

local function childDisplayName(childRec)
    if not childRec or not childRec.record then return "child" end
    return tostring(childRec.record.name or childRec.record.childName or childRec.record.displayName or "child")
end

function Provide.FeedBaby(player, babyRec, feedItem)
    if not player or not babyRec or not babyRec.item or not feedItem then return false, "missing" end
    if not (WolfBondBabyCare and WolfBondBabyCare.MarkFed) then return false, "baby_api_missing" end
    WolfBondBabyCare.InitBabyState(babyRec.item, { source = "provided_inventory_feed" })
    local kind = babyFoodKind(feedItem)
    WolfBondBabyCare.MarkFed(babyRec.item, player, "provided_inventory_feed", kind)
    removeAndReplace(player, feedItem, FEED_REPLACEMENTS[fullType(feedItem)])
    if WolfBondBabyCare.EmitCareEvent then
        safe("emitCareEvent", function() WolfBondBabyCare.EmitCareEvent("fed", player, babyRec.item, { reason = "provided_inventory_feed", foodKind = kind }) end, nil)
    end
    say(player, "Here you go, little one.")
    if babyRec.holder and babyRec.holder ~= player then say(babyRec.holder, "Thank you.") end
    log("fed baby item=" .. tostring(fullType(babyRec.item)) .. " feed=" .. tostring(fullType(feedItem)))
    emitFamilyCareRelationship(player, "baby_feed", fullType(feedItem))
    return true, "fed"
end

function Provide.ChangeBaby(player, babyRec, diaperItem)
    if not player or not babyRec or not babyRec.item or not diaperItem then return false, "missing" end
    if not (WolfBondBabyCare and WolfBondBabyCare.MarkChanged) then return false, "baby_api_missing" end
    WolfBondBabyCare.InitBabyState(babyRec.item, { source = "provided_inventory_diaper" })
    local quality = fullType(diaperItem) == "WolfBondBabyCare.ClothDiaper" and 0.85 or 1.0
    WolfBondBabyCare.MarkChanged(babyRec.item, player, "provided_inventory_diaper", quality)
    consumeDiaper(player, diaperItem)
    if WolfBondBabyCare.EmitCareEvent then
        safe("emitCareEvent", function() WolfBondBabyCare.EmitCareEvent("changed", player, babyRec.item, { reason = "provided_inventory_diaper" }) end, nil)
    end
    local name = WolfBondBabyCare.GetBabyDisplayName and WolfBondBabyCare.GetBabyDisplayName(babyRec.item) or "the baby"
    say(player, "Fresh diaper for " .. tostring(name) .. ".")
    if babyRec.holder and babyRec.holder ~= player then say(babyRec.holder, "That helped. Thank you.") end
    log("changed baby item=" .. tostring(fullType(babyRec.item)) .. " diaper=" .. tostring(fullType(diaperItem)))
    emitFamilyCareRelationship(player, "baby_change", fullType(diaperItem))
    return true, "changed"
end

function Provide.CleanBaby(player, babyRec, wipesItem)
    if not player or not babyRec or not babyRec.item or not wipesItem then return false, "missing" end
    if not (WolfBondBabyCare and WolfBondBabyCare.MarkCleaned) then return false, "baby_api_missing" end
    WolfBondBabyCare.InitBabyState(babyRec.item, { source = "provided_inventory_wipes" })
    WolfBondBabyCare.MarkCleaned(babyRec.item, player, "provided_inventory_wipes", 0.65)
    consumeWipe(player, wipesItem)
    if WolfBondBabyCare.EmitCareEvent then
        safe("emitCareEvent", function() WolfBondBabyCare.EmitCareEvent("cleaned", player, babyRec.item, { reason = "provided_inventory_wipes" }) end, nil)
    end
    say(player, "Let's get you cleaned up.")
    if babyRec.holder and babyRec.holder ~= player then say(babyRec.holder, "Much better.") end
    log("cleaned baby item=" .. tostring(fullType(babyRec.item)) .. " wipes=" .. tostring(fullType(wipesItem)))
    emitFamilyCareRelationship(player, "baby_clean", fullType(wipesItem))
    return true, "cleaned"
end

function Provide.ComfortBaby(player, babyRec, comfortItem)
    if not player or not babyRec or not babyRec.item then return false, "missing" end
    if not (WolfBondBabyCare and WolfBondBabyCare.GetBabyState) then return false, "baby_api_missing" end
    local state = WolfBondBabyCare.GetBabyState(babyRec.item)
    if not state then return false, "no_state" end
    state.lastComfortedTime = now()
    state.comfort = clamp(n(state.comfort, 60) + (comfortItem and 30 or 18), 0, 100)
    state.careQuality = clamp(n(state.careQuality, 60) + 2, 0, 100)
    if tostring(state.cryingReason or "") == "comfort" then
        state.crying = false
        state.cryingReason = "none"
    end
    local name = WolfBondBabyCare.GetBabyDisplayName and WolfBondBabyCare.GetBabyDisplayName(babyRec.item) or "the baby"
    if comfortItem then
        say(player, "Here, " .. tostring(name) .. ". Hold onto this.")
    else
        say(player, "I've got you, little one.")
    end
    if babyRec.holder and babyRec.holder ~= player then say(babyRec.holder, "They needed that.") end
    log("comforted baby item=" .. tostring(fullType(babyRec.item)) .. " comfortItem=" .. tostring(fullType(comfortItem)))
    emitFamilyCareRelationship(player, "baby_comfort", fullType(comfortItem))
    return true, "comforted"
end

function Provide.PrintBabyStatus(player, babyRec)
    if not player or not babyRec or not babyRec.item then return false, "missing" end
    if not (WolfBondBabyCare and WolfBondBabyCare.GetStatusLines) then return false, "baby_api_missing" end
    local lines = WolfBondBabyCare.GetStatusLines(babyRec.item)
    say(player, lines and lines.parent or "The baby seems okay.")
    if babyRec.holder and babyRec.holder ~= player and lines and lines.spouse then say(babyRec.holder, lines.spouse) end
    return true, "status"
end

function Provide.ProvideToy(player, childRec, toyItem)
    if not player or not childRec or not childRec.record or not toyItem then return false, "missing" end
    if not (WolfBondChildhood and WolfBondChildhood.GetToyProfileForItem and WolfBondChildhood.ApplyToyComfort) then return false, "childhood_api_missing" end
    local toyProfile = WolfBondChildhood.GetToyProfileForItem(toyItem)
    if not toyProfile then return false, "not_toy" end
    local ok, reason = WolfBondChildhood.ApplyToyComfort(childRec.record, toyProfile, "provided_by_parent")
    if ok then
        say(player, "I found something for you.")
        if childRec.item and childRec.item.setName then
            safe("profileRename", function() childRec.item:setName((childRec.record.name or "Child") .. " - " .. tostring(childRec.record.stage or "child")) end, nil)
        end
    end
    if ok == true then emitFamilyCareRelationship(player, "child_toy", fullType(toyItem)) end
    return ok == true, reason
end

function Provide.ProvideChildFood(player, childRec, foodItem)
    if not player or not childRec or not childRec.record or not foodItem then return false, "missing" end
    local record = childRec.record
    record.familyCare = record.familyCare or {}
    record.familyCare.lastFoodProvidedTime = now()
    record.familyCare.lastFoodProvidedName = displayName(foodItem)
    record.familyCare.foodComfort = math.min(100, n(record.familyCare.foodComfort, 0) + 20)
    record.familyCare.totalFoodProvided = n(record.familyCare.totalFoodProvided, 0) + 1
    record.lastChildhoodInteraction = "provided_food:" .. tostring(fullType(foodItem))
    removeAndReplace(player, foodItem, nil)
    say(player, "Eat this when you're ready.")
    if childRec.item and childRec.item.setName then
        safe("profileRename", function() childRec.item:setName((record.name or "Child") .. " - " .. tostring(record.stage or "child")) end, nil)
    end
    log("provided child food=" .. tostring(fullType(foodItem)) .. " childId=" .. tostring(record.childId))
    emitFamilyCareRelationship(player, "child_food", fullType(foodItem))
    return true, "child_food_provided"
end

function Provide.ProvideChildDrink(player, childRec, drinkItem)
    if not player or not childRec or not childRec.record or not drinkItem then return false, "missing" end
    local record = childRec.record
    record.familyCare = record.familyCare or {}
    record.familyCare.lastDrinkProvidedTime = now()
    record.familyCare.lastDrinkProvidedName = displayName(drinkItem)
    record.familyCare.hydrationComfort = math.min(100, n(record.familyCare.hydrationComfort, 0) + 20)
    record.familyCare.totalDrinksProvided = n(record.familyCare.totalDrinksProvided, 0) + 1
    record.lastChildhoodInteraction = "provided_drink:" .. tostring(fullType(drinkItem))
    -- Most vanilla water containers should not be destroyed blindly. Only consume obvious single-use drinks.
    local text = string.lower(fullType(drinkItem) .. " " .. displayName(drinkItem))
    if text:find("juice", 1, true) or text:find("pop", 1, true) or text:find("milk", 1, true) then
        removeAndReplace(player, drinkItem, nil)
    end
    say(player, "Take a drink for me.")
    if childRec.item and childRec.item.setName then
        safe("profileRename", function() childRec.item:setName((record.name or "Child") .. " - " .. tostring(record.stage or "child")) end, nil)
    end
    log("provided child drink=" .. tostring(fullType(drinkItem)) .. " childId=" .. tostring(record.childId))
    emitFamilyCareRelationship(player, "child_drink", fullType(drinkItem))
    return true, "child_drink_provided"
end

function Provide.PrintChildStatus(player, childRec)
    if not player or not childRec or not childRec.record then return false, "missing" end
    local rec = childRec.record
    local care = rec.familyCare or {}
    local name = childDisplayName(childRec)
    local stage = tostring(rec.stage or "child")
    local msg = tostring(name) .. " is marked as " .. stage
        .. ". Food support=" .. tostring(n(care.foodComfort, 0))
        .. " hydration=" .. tostring(n(care.hydrationComfort, 0))
        .. " comfort=" .. tostring(n(care.toyComfort or care.comfort or 0, 0))
        .. "."
    say(player, msg)
    return true, "child_status"
end

function Provide.OnFillInventoryObjectContextMenu(playerIndex, context, items)
    if not (WolfBond.Config and WolfBond.Config.familyProvideBridgeEnabled == true) then return end
    if not context or not context.addOption then return end

    local selected = flatten(items)
    if #selected <= 0 then return end
    local item = selected[1]
    local player, spouse = pairActors(playerIndex)
    if not player then return end

    local baby = nil
    if WolfBondBabyCare then
        baby = selectedBabyFromItem(item, player, spouse)
    end

    if baby and WolfBond.Config.familyProvideContextStatusOptions == true and item == baby.item then
        local name = WolfBondBabyCare.GetBabyDisplayName and WolfBondBabyCare.GetBabyDisplayName(baby.item) or "baby"
        context:addOption("Check " .. tostring(name), { player = player, baby = baby }, function(data)
            Provide.PrintBabyStatus(data.player, data.baby)
        end)
        context:addOption("Comfort " .. tostring(name), { player = player, baby = baby }, function(data)
            Provide.ComfortBaby(data.player, data.baby, nil)
        end)
    end

    if isBabyFeed(item) and WolfBondBabyCare then
        baby = baby or bestBaby(player, spouse)
        if baby then
            local name = WolfBondBabyCare.GetBabyDisplayName and WolfBondBabyCare.GetBabyDisplayName(baby.item) or "baby"
            context:addOption("Feed " .. tostring(name) .. " with " .. displayName(item), { player = player, baby = baby, feed = item }, function(data)
                Provide.FeedBaby(data.player, data.baby, data.feed)
            end)
        end
    elseif isDiaperItem(item) and WolfBondBabyCare then
        baby = baby or bestBaby(player, spouse)
        if baby then
            local name = WolfBondBabyCare.GetBabyDisplayName and WolfBondBabyCare.GetBabyDisplayName(baby.item) or "baby"
            context:addOption("Change " .. tostring(name) .. " with " .. displayName(item), { player = player, baby = baby, diaper = item }, function(data)
                Provide.ChangeBaby(data.player, data.baby, data.diaper)
            end)
        end
    elseif isWipesItem(item) and WolfBondBabyCare then
        baby = baby or bestBaby(player, spouse)
        if baby then
            local name = WolfBondBabyCare.GetBabyDisplayName and WolfBondBabyCare.GetBabyDisplayName(baby.item) or "baby"
            context:addOption("Clean " .. tostring(name) .. " with Wipes", { player = player, baby = baby, wipes = item }, function(data)
                Provide.CleanBaby(data.player, data.baby, data.wipes)
            end)
        end
    elseif isBabyComfortItem(item) and WolfBondBabyCare then
        baby = baby or bestBaby(player, spouse)
        if baby then
            local name = WolfBondBabyCare.GetBabyDisplayName and WolfBondBabyCare.GetBabyDisplayName(baby.item) or "baby"
            context:addOption("Comfort " .. tostring(name) .. " with " .. displayName(item), { player = player, baby = baby, comfort = item }, function(data)
                Provide.ComfortBaby(data.player, data.baby, data.comfort)
            end)
        end
    end

    if WolfBondChildhood then
        local profiles = findChildProfiles(player, spouse)
        local child = profiles[1]
        if child then
            if WolfBond.Config.familyProvideContextStatusOptions == true and item == child.item then
                context:addOption("Check Child Status", { player = player, child = child }, function(data)
                    Provide.PrintChildStatus(data.player, data.child)
                end)
            end

            local toyProfile = WolfBondChildhood.GetToyProfileForItem and WolfBondChildhood.GetToyProfileForItem(item) or nil
            if toyProfile then
                context:addOption("Give Toy to " .. childDisplayName(child) .. " (" .. tostring(toyProfile.label or displayName(item)) .. ")", { player = player, child = child, item = item }, function(data)
                    Provide.ProvideToy(data.player, data.child, data.item)
                end)
            elseif isFoodItem(item) and not isBabyFeed(item) then
                context:addOption("Give Food to " .. childDisplayName(child) .. " (" .. displayName(item) .. ")", { player = player, child = child, item = item }, function(data)
                    Provide.ProvideChildFood(data.player, data.child, data.item)
                end)
            elseif isDrinkItem(item) then
                context:addOption("Give Drink to " .. childDisplayName(child) .. " (" .. displayName(item) .. ")", { player = player, child = child, item = item }, function(data)
                    Provide.ProvideChildDrink(data.player, data.child, data.item)
                end)
            end
        end
    end
end

if Events and Events.OnFillInventoryObjectContextMenu and not Provide.inventoryContextRegistered then
    Events.OnFillInventoryObjectContextMenu.Add(Provide.OnFillInventoryObjectContextMenu)
    Provide.inventoryContextRegistered = true
end

print("[WolfBondFamilyProvide] loaded " .. tostring(Provide.version) .. " direct baby/child provide; feed/change/clean/comfort/status; no pathing/no timed actions/no animations/no model mutation")
return Provide
