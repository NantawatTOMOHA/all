-- WolfBondBabyCare API v1.8
-- Clean baby-care object baseline with Lua-driven baby cry audio.
-- Baby items are normal WolfBond care objects, not alarm-clock devices.
-- Uses permitted ZombLust baby model/animation assets where applicable; removed unapproved Babies-provider dependency/content paths.

WolfBondBabyCare = WolfBondBabyCare or {}
WolfBondBabyCare.VERSION = "v1.8b-hf67b-family-dialogue-child-handoff"
WolfBondBabyCare.MODID = "WolfBondBabyCare"
WolfBondBabyCare.ITEM_MODULE = "WolfBondBabyCare"

WolfBondBabyCare.BabyItems = {
    "WolfBond.BabyWrapped",
    "WolfBondBabyCare.Baby_01",
    "WolfBondBabyCare.Baby_01_b",
    "WolfBondBabyCare.Baby_02",
    "WolfBondBabyCare.Baby_02_b",
    "WolfBondBabyCare.Baby_03",
    "WolfBondBabyCare.Baby_03_b",
    "WolfBondBabyCare.Baby_07",
    "WolfBondBabyCare.Baby_07_b",
    "WolfBondBabyCare.Baby_08",
    "WolfBondBabyCare.Baby_08_b",
    "WolfBondBabyCare.Baby_09",
    "WolfBondBabyCare.Baby_09_b",
    "WolfBondBabyCare.Baby_10",
    "WolfBondBabyCare.Baby_10_b",
    "WolfBondBabyCare.Baby_11",
    "WolfBondBabyCare.Baby_11_b",
    "WolfBondBabyCare.Baby_12",
    "WolfBondBabyCare.Baby_12_b",
    "WolfBondBabyCare.Baby_13",
    "WolfBondBabyCare.Baby_14",
}

WolfBondBabyCare.CarrierItems = {
    "WolfBondBabyCare.Baby_carrier_blue_baby_01",
    "WolfBondBabyCare.Baby_carrier_blue_baby_02",
    "WolfBondBabyCare.Baby_carrier_blue_baby_03",
    "WolfBondBabyCare.Baby_carrier_blue_baby_04",
    "WolfBondBabyCare.Baby_carrier_blue_baby_01_bkp",
    "WolfBondBabyCare.Baby_carrier_blue_baby_02_bkp",
    "WolfBondBabyCare.Baby_carrier_blue_baby_03_bkp",
    "WolfBondBabyCare.Baby_carrier_blue_baby_04_bkp",
}

WolfBondBabyCare.NewbornVariants = {
    "WolfBond.BabyWrapped",
}


WolfBondBabyCare.AllDebugItems = {
    "WolfBond.BabyWrapped",
    "WolfBond.BottleMilk",
    "WolfBondPrivatePlatform.ExpressedMilkBottle",
    "WolfBond.BottleEmpty",
    "WolfBond.Formula",
    "WolfBondPrivatePlatform.BreastPump",
    "WolfBondPrivatePlatform.LactationAid",
    "WolfBond.Diaper",
    "WolfBond.DiaperPack",
    "WolfBond.BabyFoodJar",
    "WolfBond.BabyWipesPack",
    "WolfBond.ChildProfile",
    "WolfBond.PlushToy",
    "WolfBond.DrawingSupplies",
    "WolfBond.ToyMedicalKit",
    "WolfBond.BuildingBlocks",
    "WolfBond.ToyCar",
    "WolfBond.DollFigure",
    "WolfBond.BallToy",
    "WolfBond.PictureBook",
    "WolfBond.ToyTools",
}

WolfBondBabyCare.ObsoleteDebugItems = {
    -- Kept for audit/reference only. These are NOT spawned by the current v1.8 tests.
    -- They include old provider-era/pose/carrier/debug IDs that caused save-load or item-class problems.
    "WolfBondBabyCare.Baby_01",
    "WolfBondBabyCare.Baby_01_b",
    "WolfBondBabyCare.Baby_02",
    "WolfBondBabyCare.Baby_02_b",
    "WolfBondBabyCare.Baby_03",
    "WolfBondBabyCare.Baby_03_b",
    "WolfBondBabyCare.Baby_07",
    "WolfBondBabyCare.Baby_07_b",
    "WolfBondBabyCare.Baby_08",
    "WolfBondBabyCare.Baby_08_b",
    "WolfBondBabyCare.Baby_09",
    "WolfBondBabyCare.Baby_09_b",
    "WolfBondBabyCare.Baby_10",
    "WolfBondBabyCare.Baby_10_b",
    "WolfBondBabyCare.Baby_11",
    "WolfBondBabyCare.Baby_11_b",
    "WolfBondBabyCare.Baby_12",
    "WolfBondBabyCare.Baby_12_b",
    "WolfBondBabyCare.Baby_13",
    "WolfBondBabyCare.Baby_14",
    "WolfBondBabyCare.Baby_5WW",
    "WolfBondBabyCare.Baby_5Wsitt",
    "WolfBondBabyCare.Baby_5Wlying",
    "WolfBondBabyCare.Baby_5WB",
    "WolfBondBabyCare.Baby_5Bsitt",
    "WolfBondBabyCare.Baby_5Blying",
    "WolfBondBabyCare.Baby_carrier_blue_baby_01",
    "WolfBondBabyCare.Baby_carrier_blue_baby_02",
    "WolfBondBabyCare.Baby_carrier_blue_baby_03",
    "WolfBondBabyCare.Baby_carrier_blue_baby_04",
    "WolfBondBabyCare.BabyWipesPack",
    "WolfBondBabyCare.Baby_carrier_blue_floor",
    "WolfBondBabyCare.Baby_carrier_floor_bkp",
    "WolfBondBabyCare.Baby_carrier_blue_baby_01_bkp",
    "WolfBondBabyCare.Baby_carrier_blue_baby_02_bkp",
    "WolfBondBabyCare.Baby_carrier_blue_baby_03_bkp",
    "WolfBondBabyCare.Baby_carrier_blue_baby_04_bkp",
    "WolfBondBabyCare.Baby_formula",
    "WolfBondBabyCare.BabyFull",
    "WolfBondBabyCare.Biberon",
    "WolfBondBabyCare.Empty_Biberon",
    "WolfBondBabyCare.Biberon_milk",
    "WolfBondBabyCare.Biberon_strawberry",
    "WolfBondBabyCare.Biberon_blueberry",
    "WolfBondBabyCare.Biberon_carrot",
    "WolfBondBabyCare.Biberon_rotten",
    "WolfBondBabyCare.Baby_ClosedFoodJarApple",
    "WolfBondBabyCare.Baby_OpenFoodJarApple",
    "WolfBondBabyCare.Baby_ClosedFoodJarBanana",
    "WolfBondBabyCare.Baby_OpenFoodJarBanana",
    "WolfBondBabyCare.Baby_ClosedFoodJarPear",
    "WolfBondBabyCare.Baby_OpenFoodJarPear",
    "WolfBondBabyCare.Baby_ClosedFoodJarVeal",
    "WolfBondBabyCare.Baby_OpenFoodJarVeal",
    "WolfBondBabyCare.Baby_ClosedFoodJarPeas",
    "WolfBondBabyCare.Baby_OpenFoodJarPeas",
    "WolfBondBabyCare.Baby_ClosedFoodJarHamburger",
    "WolfBondBabyCare.Baby_OpenFoodJarHamburger",
    "WolfBondBabyCare.Baby_ClosedFoodJarCarrot",
    "WolfBondBabyCare.Baby_OpenFoodJarCarrot",
    "WolfBondBabyCare.Baby_ClosedFoodJarSalmon",
    "WolfBondBabyCare.Baby_OpenFoodJarSalmon",
    "WolfBondBabyCare.Baby_foodBowlBlueberry",
    "WolfBondBabyCare.Baby_foodBowlCarrot",
    "WolfBondBabyCare.Baby_foodBowlStrawberry",
    "WolfBondBabyCare.Baby_foodBowlBroccoli",
    "WolfBondBabyCare.Baby_foodBowlMeat",
    "WolfBondBabyCare.Baby_foodBowlFish",
}


WolfBondBabyCare.DiaperingItems = {
    "WolfBond.Diaper",
    "WolfBond.DiaperPack",
    "WolfBondBabyCare.Diaper",
    "WolfBondBabyCare.DiaperPack96",
    "WolfBondBabyCare.ClothDiaper",
}

WolfBondBabyCare.CleaningItems = {
    "WolfBond.BabyWipesPack",
    "WolfBondBabyCare.BabyWipesPack", -- legacy/compat only; current tests use WolfBond.BabyWipesPack
}

WolfBondBabyCare.NoProviderFamilyItems = {
    "WolfBond.BabyWrapped",
    "WolfBond.BottleMilk",
    "WolfBondPrivatePlatform.ExpressedMilkBottle",
    "WolfBond.BottleEmpty",
    "WolfBond.Formula",
    "WolfBond.Diaper",
    "WolfBond.DiaperPack",
    "WolfBond.BabyFoodJar",
    "WolfBond.BabyWipesPack",
}

WolfBondBabyCare.CareDebugItems = {
    -- v1.8: legacy care-debug items are no longer appended to current active debug kits.
    -- Current test kits use WolfBond.Diaper, WolfBond.DiaperPack, and WolfBond.BabyWipesPack.
}

local function addUnique(list, item)
    if not list or not item then return end
    for _, existing in ipairs(list) do
        if existing == item then return end
    end
    table.insert(list, item)
end

for _, item in ipairs(WolfBondBabyCare.CareDebugItems) do
    addUnique(WolfBondBabyCare.AllDebugItems, item)
end

WolfBondBabyCare.Config = WolfBondBabyCare.Config or {
    wetDiaperHours = 2.2,
    dirtyDiaperHours = 6.0,
    hungerHours = 4.0,
    cryingHungerThreshold = 65,
    cryingWetnessThreshold = 85,
    cryingHygieneThreshold = 45,
    coldF = 64,
    hotF = 98,
    parentStressSmall = 0.004,
    parentStressMedium = 0.008,
    parentStressRelief = 0.006,
    babyDialogueCooldownHours = 0.75,
    babyHappyDialogueCooldownHours = 1.25,
}


local function now()
    if getGametimeTimestamp then return getGametimeTimestamp() end
    return 0
end

local function pickGender()
    if ZombRand then
        local ok, value = pcall(function() return ZombRand(2) end)
        if ok and tonumber(value) == 0 then return "boy" end
    else
        if math.random(1, 2) == 1 then return "boy" end
    end
    return "girl"
end

local function cleanText(value, fallback)
    value = tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if value == "" then return fallback end
    return value
end

local function getItemDisplayName(item)
    if item and item.getName then
        local ok, name = pcall(function() return item:getName() end)
        if ok and name and tostring(name) ~= "" then return tostring(name) end
    end
    if item and item.getDisplayName then
        local ok, name = pcall(function() return item:getDisplayName() end)
        if ok and name and tostring(name) ~= "" then return tostring(name) end
    end
    return "Baby"
end

function WolfBondBabyCare.IsBabyItem(itemOrFullType)
    local fullType = itemOrFullType
    if type(itemOrFullType) ~= "string" and itemOrFullType and itemOrFullType.getFullType then
        fullType = itemOrFullType:getFullType()
    end
    for _, ft in ipairs(WolfBondBabyCare.BabyItems) do
        if ft == fullType then return true end
    end
    return false
end

function WolfBondBabyCare.IsCarrierItem(itemOrFullType)
    local fullType = itemOrFullType
    if type(itemOrFullType) ~= "string" and itemOrFullType and itemOrFullType.getFullType then
        fullType = itemOrFullType:getFullType()
    end
    for _, ft in ipairs(WolfBondBabyCare.CarrierItems) do
        if ft == fullType then return true end
    end
    return false
end

function WolfBondBabyCare.IsBabyOrCarrier(item)
    return WolfBondBabyCare.IsBabyItem(item) or WolfBondBabyCare.IsCarrierItem(item)
end


-- v1.6c: Babies are normal care objects, not alarm-clock devices.
-- This guard is deliberately no-op for normal objects. It only suppresses alarm state if an old/debug item
-- somehow still exposes alarm-clock methods.
function WolfBondBabyCare.DisableAlarmClockBehavior(item)
    if not item then return end
    if item.stopRinging then pcall(function() item:stopRinging() end) end
    if item.setAlarmSet then pcall(function() item:setAlarmSet(false) end) end
    if item.setRinging then pcall(function() item:setRinging(false) end) end
    local md = item.getModData and item:getModData() or nil
    if md then
        md.WolfBondBabyCareAlarmDisabled = true
        md.alarmDisabledByWolfBond = true
    end
end

function WolfBondBabyCare.InitBabyState(item, opts)
    if not item or not item.getModData then return nil end
    opts = opts or {}
    local md = item:getModData()
    WolfBondBabyCare.DisableAlarmClockBehavior(item)
    md.WolfBondBabyCare = md.WolfBondBabyCare or {}
    local state = md.WolfBondBabyCare
    state.version = WolfBondBabyCare.VERSION
    state.isBaby = true
    state.birthTime = tonumber(state.birthTime) or opts.birthTime or now()
    state.lastFedTime = tonumber(state.lastFedTime) or opts.lastFedTime or now()
    state.lastChangedTime = tonumber(state.lastChangedTime) or opts.lastChangedTime or now()
    state.lastCleanedTime = tonumber(state.lastCleanedTime) or opts.lastCleanedTime or now()
    state.lastCareUpdateTime = tonumber(state.lastCareUpdateTime) or now()

    state.hunger = tonumber(state.hunger) or 0
    state.digestion = tonumber(state.digestion) or 0
    state.bladder = tonumber(state.bladder) or 0
    state.bowel = tonumber(state.bowel) or 0
    state.diaperWetness = tonumber(state.diaperWetness) or 0
    state.diaperSoiled = state.diaperSoiled == true
    state.hygiene = tonumber(state.hygiene) or 100
    state.comfort = tonumber(state.comfort) or 100
    state.health = tonumber(state.health) or 100
    state.careQuality = tonumber(state.careQuality) or 60
    state.crying = state.crying == true
    state.cryingReason = state.cryingReason or "none"
    state.temperatureState = state.temperatureState or "safe"

    -- Identity layer. Existing v0.2 babies are upgraded quietly; birth-created babies
    -- can set needsNaming=true so the client opens the naming/pet-name prompt.
    state.gender = cleanText(state.gender or opts.gender, nil) or pickGender()
    if state.gender ~= "boy" and state.gender ~= "girl" then
        state.gender = pickGender()
    end
    state.babyName = cleanText(state.babyName or opts.babyName or opts.name, nil) or getItemDisplayName(item)
    if state.babyName == "Baby_01" or state.babyName == "Baby_02" or state.babyName == "Baby_03" then
        state.babyName = "Baby"
    end
    state.petName1 = cleanText(state.petName1 or opts.petName1, (state.gender == "boy") and "little guy" or "little one")
    state.petName2 = cleanText(state.petName2 or opts.petName2, (state.gender == "boy") and "buddy" or "sweetpea")
    state.nameConfirmed = state.nameConfirmed == true or opts.nameConfirmed == true
    if opts.needsNaming ~= nil then
        state.needsNaming = opts.needsNaming == true
    else
        state.needsNaming = state.needsNaming == true
    end
    if (opts.source == "birth_handoff" or opts.source == "ZLBF_birth" or opts.source == "debug_birth_test") and state.nameConfirmed ~= true then
        state.needsNaming = true
    end

    state.parentA = state.parentA or opts.parentA
    state.parentB = state.parentB or opts.parentB
    state.source = state.source or opts.source or "manual_or_loot"
    -- Legacy field preserved so older carrier/pose recipes retain feed timing.
    md.feedTime = md.feedTime or state.lastFedTime
    return state
end

function WolfBondBabyCare.GetBabyState(item)
    if not item or not item.getModData then return nil end
    return WolfBondBabyCare.InitBabyState(item)
end

function WolfBondBabyCare.HoursSinceFed(item)
    local state = WolfBondBabyCare.GetBabyState(item)
    if not state then return 0 end
    local last = tonumber(state.lastFedTime or item:getModData().feedTime or 0) or 0
    return math.max(0, (now() - last) / 3600)
end

function WolfBondBabyCare.MarkFed(item, character, source, foodKind)
    local state = WolfBondBabyCare.GetBabyState(item)
    if not state then return end
    local t = now()
    state.lastFedTime = t
    state.hunger = 0
    state.sourceLastFed = source or "unknown"

    -- Feeding starts digestion. Softer foods create more bowel pressure than milk.
    local kind = tostring(foodKind or source or "unknown"):lower()
    local digestionGain = 45
    if kind:find("human") then
        digestionGain = 35
        state.comfort = math.min(100, (tonumber(state.comfort) or 100) + 10)
        state.careQuality = math.min(100, (tonumber(state.careQuality) or 60) + 2)
    elseif kind:find("formula") or kind:find("biberon") or kind:find("milk") then
        digestionGain = 45
        state.comfort = math.min(100, (tonumber(state.comfort) or 100) + 8)
        state.careQuality = math.min(100, (tonumber(state.careQuality) or 60) + 1)
    elseif kind:find("jar") or kind:find("bowl") or kind:find("food") then
        digestionGain = 65
        state.comfort = math.min(100, (tonumber(state.comfort) or 100) + 6)
    end

    state.digestion = math.min(100, (tonumber(state.digestion) or 0) + digestionGain)
    state.crying = false
    state.cryingReason = "none"
    item:getModData().feedTime = t

    -- v1.4b: do not use Project Zomboid alarm-clock behavior for baby care reminders.
    -- Hunger/crying remains tracked in WolfBondBabyCare state and client cry audio only.
    state.nextCareDueTime = t + 6
    WolfBondBabyCare.DisableAlarmClockBehavior(item)
end

function WolfBondBabyCare.MarkChanged(item, character, source, quality)
    local state = WolfBondBabyCare.GetBabyState(item)
    if not state then return end
    state.lastChangedTime = now()
    state.bladder = 0
    state.bowel = 0
    state.diaperWetness = 0
    state.diaperSoiled = false
    local q = tonumber(quality) or 1.0
    state.hygiene = math.min(100, (tonumber(state.hygiene) or 60) + math.floor(35 * q))
    state.comfort = math.min(100, (tonumber(state.comfort) or 60) + math.floor(25 * q))
    state.careQuality = math.min(100, (tonumber(state.careQuality) or 60) + math.floor(3 * q))
    if state.cryingReason == "diaper" or state.cryingReason == "hygiene" then
        state.crying = false
        state.cryingReason = "none"
    end
    state.sourceLastChanged = source or "unknown"
end

function WolfBondBabyCare.MarkCleaned(item, character, source, strength)
    local state = WolfBondBabyCare.GetBabyState(item)
    if not state then return end
    local s = tonumber(strength) or 0.5
    state.lastCleanedTime = now()
    state.hygiene = math.min(100, (tonumber(state.hygiene) or 50) + math.floor(65 * s))
    state.comfort = math.min(100, (tonumber(state.comfort) or 60) + math.floor(20 * s))
    state.careQuality = math.min(100, (tonumber(state.careQuality) or 60) + math.floor(3 * s))
    if state.cryingReason == "hygiene" then
        state.crying = false
        state.cryingReason = "none"
    end
    state.sourceLastCleaned = source or "unknown"
end

function WolfBondBabyCare.DecideCryingReason(state)
    if not state then return "none" end
    if tostring(state.temperatureState or "safe") == "cold" then return "cold" end
    if tostring(state.temperatureState or "safe") == "hot" then return "hot" end
    if state.diaperSoiled or (tonumber(state.diaperWetness) or 0) >= (WolfBondBabyCare.Config.cryingWetnessThreshold or 85) then return "diaper" end
    if (tonumber(state.hunger) or 0) >= (WolfBondBabyCare.Config.cryingHungerThreshold or 65) then return "hungry" end
    if (tonumber(state.hygiene) or 100) <= (WolfBondBabyCare.Config.cryingHygieneThreshold or 45) then return "hygiene" end
    if (tonumber(state.comfort) or 100) <= 30 then return "comfort" end
    return "none"
end

function WolfBondBabyCare.GetBabyDisplayName(item)
    local state = WolfBondBabyCare.GetBabyState(item)
    if state and state.babyName then return tostring(state.babyName) end
    return getItemDisplayName(item)
end

function WolfBondBabyCare.GetBabyGender(item)
    local state = WolfBondBabyCare.GetBabyState(item)
    if state and (state.gender == "boy" or state.gender == "girl") then return state.gender end
    return "baby"
end

function WolfBondBabyCare.GetBabyGenderAnnouncement(item)
    local gender = WolfBondBabyCare.GetBabyGender(item)
    if gender == "boy" then return "It's a boy." end
    if gender == "girl" then return "It's a girl." end
    return "The baby is here."
end

function WolfBondBabyCare.GetBabyColor(item)
    local gender = WolfBondBabyCare.GetBabyGender(item)
    if gender == "boy" then return { r = 0.34, g = 0.64, b = 1.00 } end
    if gender == "girl" then return { r = 1.00, g = 0.46, b = 0.74 } end
    return { r = 0.72, g = 0.78, b = 1.00 }
end

function WolfBondBabyCare.GetBabyPetName(item)
    local state = WolfBondBabyCare.GetBabyState(item)
    if not state then return "little one" end
    if ZombRand and ZombRand(2) == 0 then
        return tostring(state.petName1 or "little one")
    end
    return tostring(state.petName2 or state.petName1 or "little one")
end

function WolfBondBabyCare.SetBabyIdentity(item, babyName, petName1, petName2, gender)
    local state = WolfBondBabyCare.GetBabyState(item)
    if not state then return false end
    state.babyName = cleanText(babyName, "Baby")
    state.petName1 = cleanText(petName1, (gender == "boy") and "little guy" or "little one")
    state.petName2 = cleanText(petName2, (gender == "boy") and "buddy" or "sweetpea")
    if gender == "boy" or gender == "girl" then state.gender = gender end
    state.nameConfirmed = true
    state.needsNaming = false
    state.identityVersion = WolfBondBabyCare.VERSION
    if item and item.setName then
        pcall(function() item:setName(state.babyName) end)
    end
    return true
end

function WolfBondBabyCare.NeedsNaming(item)
    local state = WolfBondBabyCare.GetBabyState(item)
    return state and state.needsNaming == true and state.nameConfirmed ~= true
end

function WolfBondBabyCare.MarkNeedsNaming(item, value)
    local state = WolfBondBabyCare.GetBabyState(item)
    if not state then return false end
    state.needsNaming = value ~= false
    if value ~= false then state.nameConfirmed = false end
    return true
end

function WolfBondBabyCare.GetBabyCueText(item, reason, positive)
    reason = tostring(reason or "")
    if positive == true then
        local happy = { "*coos softly*", "*giggles*", "*kicks excitedly*", "*settles against you*" }
        local i = 1
        if ZombRand then i = ZombRand(#happy) + 1 else i = math.random(1, #happy) end
        return happy[i]
    end
    if reason == "hungry" then return "*whimpers and roots around*" end
    if reason == "diaper" then return "*wriggles and fusses*" end
    if reason == "hygiene" then return "*frowns and squirms*" end
    if reason == "cold" then return "*shivers and whimpers*" end
    if reason == "hot" then return "*squirms and fusses*" end
    if reason == "comfort" then return "*sniffles softly*" end
    local neutral = { "*coos*", "*blinks up at you*", "*wiggles their tiny fingers*" }
    local i = 1
    if ZombRand then i = ZombRand(#neutral) + 1 else i = math.random(1, #neutral) end
    return neutral[i]
end

function WolfBondBabyCare.GetStatusLines(item)
    local state = WolfBondBabyCare.GetBabyState(item)
    if not state then
        return { parent = "Something's bothering them. Let me look.", baby = "*fusses*", spouse = "I'm here. What do you need?" }
    end

    local name = WolfBondBabyCare.GetBabyDisplayName(item)
    local pet = WolfBondBabyCare.GetBabyPetName(item)
    local wet = tonumber(state.diaperWetness) or 0
    local hunger = tonumber(state.hunger) or 0
    local hygiene = tonumber(state.hygiene) or 100
    local comfort = tonumber(state.comfort) or 100
    local temp = tostring(state.temperatureState or "safe")
    local subj = (state.gender == "girl") and "she" or ((state.gender == "boy") and "he" or "they")
    local obj = (state.gender == "girl") and "her" or ((state.gender == "boy") and "him" or "them")
    local Subj = string.upper(string.sub(subj, 1, 1)) .. string.sub(subj, 2)

    if temp == "cold" then
        return {
            parent = name .. "'s cold. Feel " .. tostring(obj) .. " hands.",
            baby = WolfBondBabyCare.GetBabyCueText(item, "cold"),
            spouse = "Come on, " .. pet .. ". Let's get you warm."
        }
    end
    if temp == "hot" then
        return {
            parent = name .. "'s too warm.",
            baby = WolfBondBabyCare.GetBabyCueText(item, "hot"),
            spouse = "Yeah. Let's cool " .. tostring(obj) .. " down a little."
        }
    end
    if state.diaperSoiled == true or wet >= 85 then
        return {
            parent = "Okay, " .. name .. " needs a clean diaper.",
            baby = WolfBondBabyCare.GetBabyCueText(item, "diaper"),
            spouse = "I've got the clean stuff. You take " .. tostring(obj) .. "."
        }
    end
    if hunger >= 75 then
        return {
            parent = name .. "'s hungry. I know that sound.",
            baby = WolfBondBabyCare.GetBabyCueText(item, "hungry"),
            spouse = "Yeah. " .. Subj .. "'s ready to eat."
        }
    end
    if hygiene <= 45 then
        return {
            parent = name .. " could use a wash.",
            baby = WolfBondBabyCare.GetBabyCueText(item, "hygiene"),
            spouse = "I'll get some warm water."
        }
    end
    if comfort <= 35 then
        return {
            parent = "Nothing obvious. I think " .. name .. " just wants us.",
            baby = WolfBondBabyCare.GetBabyCueText(item, "comfort"),
            spouse = "Then bring " .. tostring(obj) .. " here. We've got time."
        }
    end
    if wet < 35 and hygiene > 70 and hunger < 45 then
        return {
            parent = name .. " looks comfortable. I think " .. subj .. "'s okay.",
            baby = WolfBondBabyCare.GetBabyCueText(item, "content", true),
            spouse = "Yeah. Let " .. tostring(obj) .. " rest."
        }
    end

    return {
        parent = name .. " seems all right. I'll keep an eye on " .. tostring(obj) .. ".",
        baby = WolfBondBabyCare.GetBabyCueText(item, "neutral"),
        spouse = "Me too. " .. Subj .. "'s calmer now."
    }
end

function WolfBondBabyCare.GetStatusText(item)
    local lines = WolfBondBabyCare.GetStatusLines(item)
    return tostring(lines and lines.parent or "The baby seems okay.")
end

function WolfBondBabyCare.CreateNewborn(parent, partner, opts)
    opts = opts or {}
    if not parent or not parent.getInventory then
        print("[WolfBondBabyCare] CreateNewborn failed: no parent/inventory")
        return nil
    end
    local variant = opts.itemType or WolfBondBabyCare.NewbornVariants[(ZombRand and ZombRand(#WolfBondBabyCare.NewbornVariants) + 1) or 1] or "WolfBondBabyCare.Baby_01"
    local baby = parent:getInventory():AddItem(variant)
    if baby then
        local gender = opts.gender
        if gender ~= "boy" and gender ~= "girl" then gender = pickGender() end
        local state = WolfBondBabyCare.InitBabyState(baby, {
            parentA = opts.parentA or (parent.getUsername and parent:getUsername() or nil),
            parentB = opts.parentB or (partner and partner.getUsername and partner:getUsername() or nil),
            source = opts.source or "birth_handoff",
            gender = gender,
            name = opts.name or "Baby",
            petName1 = opts.petName1,
            petName2 = opts.petName2,
            needsNaming = opts.promptName ~= false,
            nameConfirmed = opts.nameConfirmed == true,
        })
        if opts.name and baby.setName then pcall(function() baby:setName(opts.name) end) end
        if state and opts.promptName ~= false then
            state.needsNaming = true
            state.nameConfirmed = false
        end
        if triggerEvent then
            pcall(function() triggerEvent("WolfBondBabyCare_NewbornCreated", parent, partner, baby, state) end)
        end
        print("[WolfBondBabyCare] newborn created: " .. tostring(variant) .. " gender=" .. tostring(gender) .. " promptName=" .. tostring(opts.promptName ~= false))
    end
    return baby
end

function WolfBondBabyCare.OnBeingFemaleBirth(parent, partner, opts)
    opts = opts or {}
    opts.source = opts.source or "ZLBF_birth"
    opts.promptName = opts.promptName ~= false
    return WolfBondBabyCare.CreateNewborn(parent, partner, opts)
end

print("[WolfBondBabyCare] API loaded " .. tostring(WolfBondBabyCare.VERSION))
