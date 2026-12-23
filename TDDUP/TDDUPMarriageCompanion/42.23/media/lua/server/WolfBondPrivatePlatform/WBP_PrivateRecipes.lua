-- WolfBondPrivatePlatform private medical/fertility/lactation item callbacks v0.4-p5
-- Replaces ZLBF recipe hooks with WolfBond-owned state.

require "WolfBondPrivatePlatform/WBP_Config"
local U = require "WolfBondPrivatePlatform/WBP_Utils"
local Fertility = require "WolfBondPrivatePlatform/WBP_Fertility"
local Lactation = require "WolfBondPrivatePlatform/WBP_Lactation"

WolfBondPrivatePlatform = WolfBondPrivatePlatform or {}
WolfBondPrivateRecipes = WolfBondPrivateRecipes or {}
WolfBondPrivateRecipes.OnCreate = WolfBondPrivateRecipes.OnCreate or {}
WolfBondPrivateRecipes.OnTest = WolfBondPrivateRecipes.OnTest or {}

local function nowHours(character)
    if character and character.getHoursSurvived then
        local ok, h = pcall(function() return character:getHoursSurvived() end)
        if ok and tonumber(h) then return tonumber(h) end
    end
    if getGameTime and getGameTime() and getGameTime().getWorldAgeHours then
        local ok, h = pcall(function() return getGameTime():getWorldAgeHours() end)
        if ok and tonumber(h) then return tonumber(h) end
    end
    return 0
end

local function md(character)
    if character and character.getModData then
        local ok, data = pcall(function() return character:getModData() end)
        if ok then return data end
    end
    return nil
end

local function getListFirst(list)
    if not list then return nil end
    local ok, size = pcall(function() return list:size() end)
    if ok and size and size > 0 then
        local ok2, item = pcall(function() return list:get(0) end)
        if ok2 then return item end
    end
    return nil
end

local function addItem(character, fullType)
    if not character or not character.getInventory then return nil end
    local inv = character:getInventory()
    if not inv then return nil end
    local ok, item = pcall(function() return inv:AddItem(fullType) end)
    if ok then return item end
    return nil
end

local function allCreated(data)
    if data and data.getAllCreatedItems then
        local ok, result = pcall(function() return data:getAllCreatedItems() end)
        if ok then return result end
    end
    return nil
end

local function allConsumed(data)
    if data and data.getAllConsumedItems then
        local ok, result = pcall(function() return data:getAllConsumedItems() end)
        if ok then return result end
    end
    return nil
end

local function allKeep(data)
    if data and data.getAllKeepInputItems then
        local ok, result = pcall(function() return data:getAllKeepInputItems() end)
        if ok then return result end
    end
    return nil
end

local function markHumanMilkBottle(item, amountUnits, source)
    if Lactation and Lactation.MarkBottle then
        Lactation.MarkBottle(item, amountUnits, source)
        return
    end
    if not item then return end
    if item.setName then pcall(function() item:setName("Expressed Milk Bottle") end) end
    if item.getModData then
        local imd = item:getModData()
        imd.WolfBondHumanMilk = true
        imd.WolfBondBabyFood = true
        imd.WolfBondMilkAmount = tonumber(amountUnits) or 1
        imd.WolfBondMilkSource = source or "expressed"
    end
end

local function bottleUnits()
    return tonumber(WolfBondPrivatePlatform.Config.LactationBottleUnits) or 1.0
end

local function canUseMilk(character, amount)
    if Lactation and Lactation.CanUseMilk then
        return Lactation.CanUseMilk(character, amount)
    end
    return false, "lactation_bridge_missing"
end

function WolfBondPrivateRecipes.OnTest.TakeLactationAid(item, character)
    return character ~= nil
end

function WolfBondPrivateRecipes.OnTest.HandExpression(item, character)
    local amount = tonumber(WolfBondPrivatePlatform.Config.HandExpressionMilkCostUnits) or (bottleUnits() * 2)
    local ok = canUseMilk(character, amount)
    return ok == true
end

function WolfBondPrivateRecipes.OnTest.PumpMilk(item, character)
    local amount = tonumber(WolfBondPrivatePlatform.Config.PumpMilkCostUnits) or bottleUnits()
    local ok = canUseMilk(character, amount)
    return ok == true
end

function WolfBondPrivateRecipes.OnTest.BreastFeedBaby(item, character)
    local amount = tonumber(WolfBondPrivatePlatform.Config.NursingMilkCostUnits) or bottleUnits()
    local ok = canUseMilk(character, amount)
    return ok == true
end

function WolfBondPrivateRecipes.OnTest.BottleFeedBaby(item, character)
    return item ~= nil
end

function WolfBondPrivateRecipes.OnCreate.TakeContraceptive(craftRecipeData, character)
    local data = md(character)
    if not data then return end
    local hours = tonumber(WolfBondPrivatePlatform.Config.ContraceptiveDurationHours) or 24
    data.WolfBondPrivateContraceptiveUntilHour = nowHours(character) + hours
    U.say(character, "Okay. That's taken care of.")
    print("[WolfBondPrivatePlatform] contraceptive active hours=" .. tostring(hours))
end

function WolfBondPrivateRecipes.OnCreate.TakeLactationAid(craftRecipeData, character)
    local ok, state = false, nil
    if Lactation and Lactation.TakeAid then
        ok, state = Lactation.TakeAid(character)
    else
        local data = md(character)
        if not data then return end
        local hours = tonumber(WolfBondPrivatePlatform.Config.LactationAidDurationHours) or 24
        data.WolfBondPrivateLactationAidUntilHour = nowHours(character) + hours
        data.WolfBondPrivateLactation = data.WolfBondPrivateLactation or {}
        data.WolfBondPrivateLactation.supported = true
        ok = true
    end
    U.say(character, "That should help with milk.")
    print("[WolfBondPrivatePlatform] lactation aid active ok=" .. tostring(ok))
end

function WolfBondPrivateRecipes.OnCreate.PrepareCondom(craftRecipeData, character)
    -- Compatibility callback only. G3J uses the physical inventory item
    -- directly and no longer creates a six-hour abstract prepared state.
    local data = md(character)
    if data then
        data.WolfBondPrivateCondomReady = false
        data.WolfBondPrivateCondomReadyUntilHour = 0
    end
    U.say(character, "Protection is in the inventory.")
    print("[WolfBondPrivatePlatform] legacy PrepareCondom callback retired; physical condom item is authoritative")
end

function WolfBondPrivateRecipes.OnCreate.CleanSelf(craftRecipeData, character)
    local data = md(character)
    if not data then return end

    -- Clear WolfBond-owned scene hygiene.
    data.WolfBondNeedsSceneShower = nil
    data.WolfBondNeedsTABASShower = nil
    data.WolfBondSceneResidue = nil
    data.WolfBondSceneHygieneDirty = 0
    data.WolfBondSceneHygieneNeedsTABAS = nil
    data.WolfBondSceneHygieneInternal = nil
    data.WolfBondSceneHygieneAnalLike = nil
    data.WolfBondPrivateNeedsCleanup = nil
    data.WolfBondPrivateInternalResidue = 0

    if DirtyHands and DirtyHands.cleanDirt then
        pcall(function() DirtyHands.cleanDirt(character, 100) end)
    else
        data.WolfBondDirtyHands = 0
        data.WolfBondDirtyHandsFromScene = nil
    end

    -- HF74: the clean-self recipe also clears wearable body overlays and the
    -- canonical private hygiene ledger when the client bridge is present.
    local bridge = WolfBondSceneHygieneBridge
    if not bridge then
        local ok, module = pcall(require, "WolfBondSceneHygieneBridge/WBSHB_Main")
        if ok then bridge = module end
    end
    if bridge and bridge.CleanActor then
        pcall(function() bridge.CleanActor(character, "CleanSelf") end)
    end
    U.say(character, "I feel cleaned up.")
    print("[WolfBondPrivatePlatform] private cleanup completed")
end

function WolfBondPrivateRecipes.OnCreate.HandExpression(craftRecipeData, character)
    local amount = tonumber(WolfBondPrivatePlatform.Config.HandExpressionMilkCostUnits) or (bottleUnits() * 2)
    local stimulus = tonumber(WolfBondPrivatePlatform.Config.HandExpressionStimulusMultiplier) or 0.10
    local used, reason = Lactation.UseMilk(character, amount, stimulus, "hand_expression")
    if not used then
        U.say(character, "There isn't enough milk yet.")
        print("[WolfBondPrivatePlatform] hand expression failed reason=" .. tostring(reason))
        return
    end
    local item = getListFirst(allCreated(craftRecipeData)) or addItem(character, "WolfBondPrivatePlatform.ExpressedMilkBottle")
    markHumanMilkBottle(item, bottleUnits(), "hand_expression")
    local data = md(character)
    if data then
        data.WolfBondPrivateLactation = data.WolfBondPrivateLactation or {}
        data.WolfBondPrivateLactation.lastExpressedHour = nowHours(character)
        data.WolfBondPrivateLactation.expressedCount = tonumber(data.WolfBondPrivateLactation.expressedCount or 0) + 1
    end
    print("[WolfBondPrivatePlatform] hand expression completed")
end

function WolfBondPrivateRecipes.OnCreate.PumpMilk(craftRecipeData, character)
    local amount = tonumber(WolfBondPrivatePlatform.Config.PumpMilkCostUnits) or bottleUnits()
    local stimulus = tonumber(WolfBondPrivatePlatform.Config.PumpStimulusMultiplier) or 0.20
    local used, reason = Lactation.UseMilk(character, amount, stimulus, "pump")
    if not used then
        U.say(character, "There isn't enough milk yet.")
        print("[WolfBondPrivatePlatform] breast pump failed reason=" .. tostring(reason))
        return
    end
    local item = getListFirst(allCreated(craftRecipeData)) or addItem(character, "WolfBondPrivatePlatform.ExpressedMilkBottle")
    markHumanMilkBottle(item, bottleUnits(), "pump")
    local data = md(character)
    if data then
        data.WolfBondPrivateLactation = data.WolfBondPrivateLactation or {}
        data.WolfBondPrivateLactation.lastPumpedHour = nowHours(character)
        data.WolfBondPrivateLactation.pumpedCount = tonumber(data.WolfBondPrivateLactation.pumpedCount or 0) + 1
    end
    print("[WolfBondPrivatePlatform] breast pump completed")
end

local function initOrFeedBaby(baby, character, source, foodKind)
    if not baby then return end
    if WolfBondBabyCare and WolfBondBabyCare.InitBabyState then
        pcall(function() WolfBondBabyCare.InitBabyState(baby, { source = source or "wolfbond_private_feed" }) end)
    end
    if WolfBondBabyCare and WolfBondBabyCare.MarkFed then
        pcall(function() WolfBondBabyCare.MarkFed(baby, character, source or "wolfbond_private_feed", foodKind or "human_milk") end)
    elseif baby.getModData then
        local bmd = baby:getModData()
        bmd.WolfBondBabyCare = bmd.WolfBondBabyCare or {}
        local state = bmd.WolfBondBabyCare
        state.lastFedTime = getGametimeTimestamp and getGametimeTimestamp() or state.lastFedTime
        state.hunger = math.max(0, tonumber(state.hunger or 0) - 35)
        state.comfort = math.min(100, tonumber(state.comfort or 50) + 15)
        state.crying = false
        state.cryingReason = "none"
    end
    U.say(character, "There we go, sweetheart.")
end

function WolfBondPrivateRecipes.OnCreate.BreastFeedBaby(craftRecipeData, character)
    local amount = tonumber(WolfBondPrivatePlatform.Config.NursingMilkCostUnits) or bottleUnits()
    local stimulus = tonumber(WolfBondPrivatePlatform.Config.NursingStimulusMultiplier) or 0.35
    local used, reason = Lactation.UseMilk(character, amount, stimulus, "nursing")
    if not used then
        U.say(character, "There isn't enough milk yet.")
        print("[WolfBondPrivatePlatform] nursing failed reason=" .. tostring(reason))
        return
    end
    local baby = getListFirst(allKeep(craftRecipeData)) or getListFirst(allConsumed(craftRecipeData))
    initOrFeedBaby(baby, character, "wolfbond_nursing", "human_milk_direct")
    local data = md(character)
    if data then
        data.WolfBondPrivateLactation = data.WolfBondPrivateLactation or {}
        data.WolfBondPrivateLactation.lastNursedHour = nowHours(character)
        data.WolfBondPrivateLactation.nursedCount = tonumber(data.WolfBondPrivateLactation.nursedCount or 0) + 1
    end
    print("[WolfBondPrivatePlatform] nursing feed baby completed")
end

function WolfBondPrivateRecipes.OnCreate.BottleFeedBaby(craftRecipeData, character)
    local baby = getListFirst(allKeep(craftRecipeData)) or getListFirst(allConsumed(craftRecipeData))
    initOrFeedBaby(baby, character, "wolfbond_expressed_milk_bottle", "human_milk_bottle")
    print("[WolfBondPrivatePlatform] expressed milk bottle feed baby completed")
end

print("[WolfBondPrivatePlatform] private item recipe callbacks loaded v0.4-p5-lactation-mechanics")
