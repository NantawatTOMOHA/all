-- WolfBondBabyCare recipe hooks v1.8

require "WolfBondBabyCare/WBB_API"

WolfBondBabyCareRecipe = WolfBondBabyCareRecipe or {}
WolfBondBabyCareRecipe.OnCreate = WolfBondBabyCareRecipe.OnCreate or {}

local function getFirst(list)
    if not list then return nil end
    if list.size and list:size() > 0 then return list:get(0) end
    return nil
end

local function now()
    if getGametimeTimestamp then return getGametimeTimestamp() end
    return 0
end

local function addFluidSafe(item, fluidName, amount)
    if not item or not item.getFluidContainer then return false end
    local fc = item:getFluidContainer()
    if not fc or not fc.addFluid then return false end
    local fluid = Fluid and Fluid[fluidName]
    if not fluid and Fluid and Fluid["ZLBF." .. fluidName] then fluid = Fluid["ZLBF." .. fluidName] end
    if not fluid then return false end
    local ok = pcall(function() fc:addFluid(fluid, amount or 0.5) end)
    return ok == true
end

function WolfBondBabyCareRecipe.OnCreate.RefillBiberon(craftRecipeData, character)
    local biberon = getFirst(craftRecipeData:getAllKeepInputItems())
    -- Formula + water produces a milk bottle mechanically. HumanMilk is handled by bridge code later.
    addFluidSafe(biberon, "AnimalMilk", 0.5)
end

function WolfBondBabyCareRecipe.OnCreate.GetCarrier(craftRecipeData, character)
    if character and character.getInventory then
        character:getInventory():AddItem("WolfBondBabyCare.Baby_carrier_blue_floor")
    end
    local carrier = getFirst(craftRecipeData:getAllConsumedItems())
    local result = getFirst(craftRecipeData:getAllCreatedItems())
    if carrier and result then
        local name = carrier:getModData().name
        if name then result:setName(name) end
        result:getModData().feedTime = carrier:getModData().feedTime
        if carrier:getModData().WolfBondBabyCare then
            result:getModData().WolfBondBabyCare = carrier:getModData().WolfBondBabyCare
        end
    end
end

function WolfBondBabyCareRecipe.OnCreate.PutBabyInCarrier(craftRecipeData, character)
    local consumed = craftRecipeData:getAllConsumedItems()
    local item = consumed and consumed:size() > 0 and consumed:get(0) or nil
    local item2 = consumed and consumed:size() > 1 and consumed:get(1) or nil
    local result = getFirst(craftRecipeData:getAllCreatedItems())
    if not result then return end
    local baby = item
    if item and item.getType and item:getType() == "Baby_carrier_blue_floor" then baby = item2 end
    if not baby then return end
    result:getModData().name = baby:getName()
    result:getModData().feedTime = baby:getModData().feedTime
    if baby:getModData().WolfBondBabyCare then
        result:getModData().WolfBondBabyCare = baby:getModData().WolfBondBabyCare
    end
    result:setName(string.format("Baby Carrier (%s)", baby:getName()))
end

function WolfBondBabyCareRecipe.OnCreate.GetBackPack(craftRecipeData, character)
    if character and character.getInventory then
        character:getInventory():AddItem("WolfBondBabyCare.Baby_carrier_floor_bkp")
    end
    local carrier = getFirst(craftRecipeData:getAllConsumedItems())
    local result = getFirst(craftRecipeData:getAllCreatedItems())
    if carrier and result then
        local name = carrier:getModData().name
        if name then result:setName(name) end
        result:getModData().feedTime = carrier:getModData().feedTime
        if carrier:getModData().WolfBondBabyCare then
            result:getModData().WolfBondBabyCare = carrier:getModData().WolfBondBabyCare
        end
    end
end

function WolfBondBabyCareRecipe.OnCreate.PutBabyInBackpack(craftRecipeData, character)
    local consumed = craftRecipeData:getAllConsumedItems()
    local item = consumed and consumed:size() > 0 and consumed:get(0) or nil
    local item2 = consumed and consumed:size() > 1 and consumed:get(1) or nil
    local result = getFirst(craftRecipeData:getAllCreatedItems())
    if not result then return end
    local baby = item
    if item and item.getType and item:getType() == "Baby_carrier_floor_bkp" then baby = item2 end
    if not baby then return end
    result:getModData().name = baby:getName()
    result:getModData().feedTime = baby:getModData().feedTime
    if baby:getModData().WolfBondBabyCare then
        result:getModData().WolfBondBabyCare = baby:getModData().WolfBondBabyCare
    end
    result:setName(string.format("Baby Backpack (%s)", baby:getName()))
end

function WolfBondBabyCareRecipe.OnCreate.KeepName(craftRecipeData, character)
    local item = getFirst(craftRecipeData:getAllConsumedItems())
    local result = getFirst(craftRecipeData:getAllCreatedItems())
    if not item or not result then return end
    if item.getDisplayName then result:setName(item:getDisplayName()) end
    result:getModData().feedTime = item:getModData().feedTime or now()
    if item:getModData().WolfBondBabyCare then
        result:getModData().WolfBondBabyCare = item:getModData().WolfBondBabyCare
    end
end

function WolfBondBabyCareRecipe.OnCreate.FeedBaby(craftRecipeData, character)
    local result = getFirst(craftRecipeData:getAllCreatedItems()) -- dummy BabyFull result
    local item = getFirst(craftRecipeData:getAllKeepInputItems()) -- baby
    if character and result and character.getInventory then
        pcall(function() character:getInventory():Remove(result) end)
    end
    if not item then return end

    WolfBondBabyCare.InitBabyState(item)
    local hours = WolfBondBabyCare.HoursSinceFed(item)
    if hours < 4 and character and character.Say then
        character:Say("The baby spits up a little.")
    end
    WolfBondBabyCare.MarkFed(item, character, "recipe", "biberon_milk")
    local emitter = character and character.getEmitter and character:getEmitter() or nil
    if emitter then
        if emitter.isPlaying and emitter:isPlaying("WolfBondBabyCry") then
            pcall(function() emitter:stopSoundByName("WolfBondBabyCry") end)
        end
        if emitter.isPlaying and emitter:isPlaying("Cry") then
            pcall(function() emitter:stopSoundByName("Cry") end)
        end
    end
end

print("[WolfBondBabyCare] recipe hooks loaded v1.8-clean-no-provider-recipes")
