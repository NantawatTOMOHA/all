require "WolfBond/WolfBond_DialogueExtension"
-- TDDUP / WolfBond v28dv - Trait recognition dialogue toggle, map-source guard, single-loader cleanup, category banks
-- Adds supportive/appreciative trait-based couple dialogue without taking ownership of combat, pathing, or hard survival gameplay.
WolfBond = WolfBond or {}

-- v28dt cleanup:
-- Older v28dk/v28dr/v28ds files could stay in a user's mod folder after an overwrite install.
-- If one registered OnTick before this file loads, remove the currently exposed handler before replacing the table.
do
    local prior = WolfBond.TraitRecognitionDialogue
    if prior and prior.onTick and Events and Events.OnTick then
        pcall(function() Events.OnTick.Remove(prior.onTick) end)
    end
end

WolfBond.TraitRecognitionDialogue = {
    loaded = true,
    version = "hf54-trait-dialogue-lover-spouse-separated",
    tickRegistered = false,
    legacyCleanup = true
}
local TR = WolfBond.TraitRecognitionDialogue
WolfBond.Config = WolfBond.Config or {}
if WolfBond.Config.traitRecognitionDialogueEnabled == nil then WolfBond.Config.traitRecognitionDialogueEnabled = true end
if WolfBond.Config.traitRecognitionDebug == nil then WolfBond.Config.traitRecognitionDebug = false end
if WolfBond.Config.traitRecognitionIntervalTicks == nil then WolfBond.Config.traitRecognitionIntervalTicks = 3600 end
if WolfBond.Config.traitRecognitionChancePercent == nil then WolfBond.Config.traitRecognitionChancePercent = 45 end
if WolfBond.Config.traitRecognitionPairMaxDistance == nil then WolfBond.Config.traitRecognitionPairMaxDistance = 8.0 end
if WolfBond.Config.traitRecognitionZombieRadius == nil then WolfBond.Config.traitRecognitionZombieRadius = 16 end
if WolfBond.Config.traitRecognitionGlobalCooldownHours == nil then WolfBond.Config.traitRecognitionGlobalCooldownHours = 6 end
if WolfBond.Config.traitRecognitionTraitCooldownHours == nil then WolfBond.Config.traitRecognitionTraitCooldownHours = 72 end
if WolfBond.Config.traitRecognitionSmokerWeanEnabled == nil then WolfBond.Config.traitRecognitionSmokerWeanEnabled = true end
if WolfBond.Config.traitRecognitionSmokerWeanDays == nil then WolfBond.Config.traitRecognitionSmokerWeanDays = 21 end
if WolfBond.Config.traitRecognitionSmokerNeedsDialogueEnabled == nil then WolfBond.Config.traitRecognitionSmokerNeedsDialogueEnabled = true end

-- Save/server sandbox + local Mod Options safety toggle.
-- When disabled, the module keeps loaded/shim-safe but performs no trait scans and plays no trait dialogue.
local function TDDUPOptionText(key, fallback)
    local value = nil
    if getText then
        local ok, result = pcall(getText, key)
        if ok then value = result end
    end
    if type(value) ~= "string" or value == "" or value == key or value:find("IGUI_") or value:find("TDDUP") or value:find("_") then
        return fallback or tostring(key or ""):gsub("IGUI_TDDUP_", ""):gsub("_", " ")
    end
    return value
end

local function boolValue(value, fallback)
    if value == true or value == 1 or value == "1" then return true end
    if value == false or value == 0 or value == "0" then return false end
    local s = string.lower(tostring(value or ""))
    if s == "true" or s == "yes" or s == "on" or s == "enabled" then return true end
    if s == "false" or s == "no" or s == "off" or s == "disabled" then return false end
    return fallback
end

local function sv()
    return SandboxVars and (SandboxVars.MarriageCompanion or SandboxVars.TDDUP or SandboxVars.TDDUPMarriageCompanion or SandboxVars.WolfBond) or nil
end

local function sandboxBool(key, fallback)
    local t = sv()
    if t and t[key] ~= nil then return boolValue(t[key], fallback) end
    if SandboxVars and SandboxVars[key] ~= nil then return boolValue(SandboxVars[key], fallback) end
    return fallback
end

function TR.isEnabled()
    if TDDUPFamilyControls and TDDUPFamilyControls.IsEnabled then
        local ok, v = pcall(function() return TDDUPFamilyControls.IsEnabled("TraitRecognitionDialogueEnabled") end)
        if ok and v ~= nil then return v == true end
    end
    local v = sandboxBool("TraitRecognitionDialogueEnabled", nil)
    if v ~= nil then return v == true end
    v = sandboxBool("TraitTalk", nil)
    if v ~= nil then return v == true end
    return boolValue(WolfBond.Config.traitRecognitionDialogueEnabled, true)
end

function TR.applyEnabledSetting()

if Events and Events.EveryTenMinutes and TR._hf33Scheduled ~= true then
    Events.EveryTenMinutes.Add(TR.onScheduledCheck)
    TR._hf33Scheduled = true
end
    WolfBond.Config.traitRecognitionDialogueEnabled = TR.isEnabled() == true
    return WolfBond.Config.traitRecognitionDialogueEnabled
end

function TR.registerModOptions()
    -- HF32: central TDDUP Family Controls owns this setting.
    TR._registeredOptions = true
    return true
end

TR.applyEnabledSetting()

pcall(function() require "WolfBond/WolfBond_State" end)
pcall(function() require "WolfBond/WolfBond_BondIdentity" end)
pcall(function() require "WolfBond/WolfBond_PairedDialogue" end)
pcall(function() require "WolfBond/WolfBond_ChatterFramework" end)
local STORE_KEY = "WolfBond_TraitRecognitionDialogue"
local TRAITS = {
    { id = "AdrenalineJunkie", label = "Adrenaline Junkie", tone = "positive", focus = "staying sharp under pressure", detail = "I can feel you come alive when every second counts." },
    { id = "Agoraphobic", label = "Agoraphobic", tone = "negative", focus = "open spaces", detail = "Open ground can feel cruel, but I will cross it with you." },
    { id = "AllThumbs", label = "All Thumbs", tone = "negative", focus = "slow handling", detail = "When your hands fight you, we slow down and breathe." },
    { id = "Artisan", label = "Artisan", tone = "positive", focus = "craft imagination", detail = "You can still make fragile, useful things in a world that breaks them." },
    { id = "Asthmatic", label = "Asthmatic", tone = "negative", focus = "breathing strain", detail = "Your breathing matters more than rushing." },
    { id = "Athletic", label = "Athletic", tone = "positive", focus = "endurance", detail = "You keep moving when the world tries to pin us down." },
    { id = "Axeman", label = "Axeman", tone = "positive", focus = "axe handling", detail = "You handle an axe like it has always belonged in your hands." },
    { id = "BaseballPlayer", label = "Baseball Player", tone = "positive", focus = "swing control", detail = "Your swing has that practiced confidence to it." },
    { id = "Blacksmith", label = "Blacksmith", tone = "positive", focus = "forge work", detail = "You can turn heat, metal, and patience into something that protects us." },
    { id = "Blacksmith2", label = "Blacksmith", tone = "positive", focus = "forge work", detail = "That blacksmithing skill gives us options most people would never see." },
    { id = "Brave", label = "Brave", tone = "positive", focus = "courage", detail = "You stand steady when fear would be easier." },
    { id = "Brawler", label = "Brawler", tone = "positive", focus = "close fighting", detail = "You know how to stay standing when things get too close." },
    { id = "Burglar", label = "Burglar", tone = "positive", focus = "quiet entry", detail = "You know how to get us through locked problems without making a scene." },
    { id = "Claustrophobic", label = "Claustrophobic", tone = "negative", focus = "tight rooms", detail = "Tight spaces can press in hard, but you are not trapped alone." },
    { id = "Clumsy", label = "Clumsy", tone = "negative", focus = "awkward movement", detail = "A stumble does not make you weak; it just tells us to move smarter." },
    { id = "Conspicuous", label = "Conspicuous", tone = "negative", focus = "drawing attention", detail = "If the world notices you, then I keep watch harder." },
    { id = "Cook", label = "Cook", tone = "positive", focus = "cooking", detail = "You make survival food feel like someone cared." },
    { id = "Cook2", label = "Cook", tone = "positive", focus = "cooking", detail = "You make survival food feel like someone cared." },
    { id = "Cowardly", label = "Cowardly", tone = "negative", focus = "fear", detail = "Fear is not failure; it is your body begging to live." },
    { id = "Crafty", label = "Crafty", tone = "positive", focus = "practical making", detail = "You look at scraps and see what they can become." },
    { id = "Deaf", label = "Deaf", tone = "negative", focus = "hearing loss", detail = "I will be your ears when the world goes quiet for you." },
    { id = "Desensitized", label = "Desensitized", tone = "positive", focus = "steady nerves", detail = "You stay calm when panic would get the rest of us killed." },
    { id = "Dextrous", label = "Dextrous", tone = "positive", focus = "quick hands", detail = "Your hands are steady even when the moment is not." },
    { id = "Disorganized", label = "Disorganized", tone = "negative", focus = "messy packing", detail = "We can make order together, one bag at a time." },
    { id = "EagleEyed", label = "Eagle Eyed", tone = "positive", focus = "watchful eyes", detail = "You catch the little things before they become big problems." },
    { id = "Emaciated", label = "Emaciated", tone = "negative", focus = "frailty", detail = "We rebuild strength slowly; you do not have to prove it today." },
    { id = "FastHealer", label = "Fast Healer", tone = "positive", focus = "resilience", detail = "Your body fights hard to get you back to me." },
    { id = "FastLearner", label = "Fast Learner", tone = "positive", focus = "adaptability", detail = "You turn every mistake into a lesson we can survive by." },
    { id = "FastReader", label = "Fast Reader", tone = "positive", focus = "quick studying", detail = "You can pull answers out of a book before panic has time to settle." },
    { id = "Feeble", label = "Feeble", tone = "negative", focus = "limited strength", detail = "We will carry what we can and leave what is not worth you breaking over." },
    { id = "FirstAid", label = "First Aid", tone = "positive", focus = "first aid", detail = "You make a bandage feel like reassurance." },
    { id = "Fishing", label = "Fishing", tone = "positive", focus = "fishing patience", detail = "You can turn quiet water into dinner and patience into hope." },
    { id = "Fit", label = "Fit", tone = "positive", focus = "stamina", detail = "You keep enough breath for both of us when the day runs long." },
    { id = "Gardener", label = "Gardener", tone = "positive", focus = "growing things", detail = "You still know how to coax life out of rough ground." },
    { id = "Graceful", label = "Graceful", tone = "positive", focus = "quiet movement", detail = "You move through trouble like you refuse to let it own you." },
    { id = "Gymnast", label = "Gymnast", tone = "positive", focus = "balance", detail = "You make hard movement look like muscle memory." },
    { id = "Handy", label = "Handy", tone = "positive", focus = "repair skill", detail = "You see a broken thing and start imagining it whole again." },
    { id = "HardOfHearing", label = "Hard of Hearing", tone = "negative", focus = "reduced hearing", detail = "I will repeat myself every time if it keeps us together." },
    { id = "HeartyAppetite", label = "Hearty Appetite", tone = "negative", focus = "hunger", detail = "Hunger gets loud, but we will plan around it." },
    { id = "Hemophobic", label = "Hemophobic", tone = "negative", focus = "blood panic", detail = "Blood can shake anyone; I will help you look away when you need to." },
    { id = "Herbalist", label = "Herbalist", tone = "positive", focus = "plant knowledge", detail = "You notice what the woods are offering before anyone else would." },
    { id = "Herbalist_Prof", label = "Herbalist", tone = "positive", focus = "plant knowledge", detail = "You notice what the woods are offering before anyone else would." },
    { id = "Hiker", label = "Hiker", tone = "positive", focus = "trail sense", detail = "You read distance and weather like old friends." },
    { id = "HighThirst", label = "High Thirst", tone = "negative", focus = "thirst", detail = "We will keep water in the plan before it becomes a crisis." },
    { id = "Hunter", label = "Hunter", tone = "positive", focus = "tracking and patience", detail = "You know how to wait, watch, and bring us home fed." },
    { id = "Illiterate", label = "Illiterate", tone = "negative", focus = "reading limits", detail = "You do not need a book to prove your worth to me." },
    { id = "Inconspicuous", label = "Inconspicuous", tone = "positive", focus = "staying unnoticed", detail = "You know how to pass through chaos without inviting it in." },
    { id = "Inventive", label = "Inventive", tone = "positive", focus = "inventive thinking", detail = "You find answers hiding inside broken things." },
    { id = "Inventive_prof", label = "Inventive", tone = "positive", focus = "inventive thinking", detail = "You make strange parts feel like a plan." },
    { id = "IronGut", label = "Iron Gut", tone = "positive", focus = "tough stomach", detail = "You have a way of getting through meals the apocalypse should apologize for." },
    { id = "Insomniac", label = "Insomniac", tone = "negative", focus = "broken sleep", detail = "If sleep keeps dodging you, I will still be here in the dark." },
    { id = "Jogger", label = "Jogger", tone = "positive", focus = "pace", detail = "You keep a rhythm even when the road gets ugly." },
    { id = "KeenHearing", label = "Keen Hearing", tone = "positive", focus = "listening", detail = "You hear trouble before it has a chance to reach us." },
    { id = "LightEater", label = "Light Eater", tone = "positive", focus = "careful appetite", detail = "You stretch our food farther than either of us expected." },
    { id = "LowThirst", label = "Low Thirst", tone = "positive", focus = "water discipline", detail = "You stretch supplies without making it look like sacrifice." },
    { id = "Marksman", label = "Marksman", tone = "positive", focus = "aim", detail = "You keep your hands steady when a shot matters." },
    { id = "Mason", label = "Mason", tone = "positive", focus = "stonework", detail = "You understand how to make walls and weight hold together." },
    { id = "Mechanics", label = "Mechanics", tone = "positive", focus = "mechanical skill", detail = "You hear a bad engine and start bargaining with it." },
    { id = "Mechanics2", label = "Mechanics", tone = "positive", focus = "mechanical skill", detail = "You hear a bad engine and start bargaining with it." },
    { id = "NeedsLessSleep", label = "Needs Less Sleep", tone = "positive", focus = "light sleep", detail = "You never seem far from watching over us." },
    { id = "NeedsMoreSleep", label = "Needs More Sleep", tone = "negative", focus = "deep tiredness", detail = "Rest is not weakness; we just plan around what your body needs." },
    { id = "NightOwl", label = "Night Owl", tone = "positive", focus = "late-night focus", detail = "You seem to find your rhythm when the world gets quiet." },
    { id = "NightVision", label = "Night Vision", tone = "positive", focus = "night sight", detail = "You always seem to find the shape of a room before I do." },
    { id = "Nutritionist", label = "Nutritionist", tone = "positive", focus = "food sense", detail = "You make every can and label mean something useful." },
    { id = "Nutritionist2", label = "Nutritionist", tone = "positive", focus = "food sense", detail = "You make every can and label mean something useful." },
    { id = "Obese", label = "Obese", tone = "negative", focus = "weight strain", detail = "We take the road at the pace that keeps you safe." },
    { id = "Organized", label = "Organized", tone = "positive", focus = "order", detail = "You turn piles of panic into something we can actually use." },
    { id = "Outdoorsman", label = "Outdoorsman", tone = "positive", focus = "weather sense", detail = "Outside never seems to unsettle you the way it unsettles the rest of us." },
    { id = "Out of Shape", label = "Out of Shape", tone = "negative", focus = "low endurance", detail = "Every safe step still counts." },
    { id = "Overweight", label = "Overweight", tone = "negative", focus = "weight strain", detail = "We pace ourselves; surviving is not a race." },
    { id = "Pacifist", label = "Pacifist", tone = "negative", focus = "reluctance to hurt", detail = "The fact that violence still bothers you is part of why I love you." },
    { id = "ProneToIllness", label = "Prone to Illness", tone = "negative", focus = "getting sick", detail = "We will watch warmth, food, and rest before sickness sneaks up." },
    { id = "Resilient", label = "Resilient", tone = "positive", focus = "illness resistance", detail = "You bend without breaking, even when the world keeps leaning on you." },
    { id = "FormerScout", label = "Former Scout", tone = "positive", focus = "preparedness", detail = "That old preparedness still shows when we need it most." },
    { id = "ShortSighted", label = "Short Sighted", tone = "negative", focus = "vision limits", detail = "I will help call out what is far ahead." },
    { id = "SlowHealer", label = "Slow Healer", tone = "negative", focus = "slow recovery", detail = "Healing slowly still means healing." },
    { id = "SlowLearner", label = "Slow Learner", tone = "negative", focus = "learning pace", detail = "You do not have to learn fast to learn well." },
    { id = "SlowReader", label = "Slow Reader", tone = "negative", focus = "reading speed", detail = "We can read the world at your pace." },
    { id = "Smoker", label = "Smoker", tone = "negative", focus = "cigarette cravings", detail = "Cravings can get sharp, but I will help you through the next one." },
    { id = "SpeedDemon", label = "Speed Demon", tone = "positive", focus = "fast driving", detail = "You can make a bad road obey when seconds matter." },
    { id = "Stout", label = "Stout", tone = "positive", focus = "strength", detail = "There is a solidness in you I trust without thinking." },
    { id = "Strong", label = "Strong", tone = "positive", focus = "strength", detail = "You carry more than weight; you carry hope with it." },
    { id = "SundayDriver", label = "Sunday Driver", tone = "negative", focus = "careful driving", detail = "Careful beats reckless when the roads are full of graves." },
    { id = "Tailor", label = "Tailor", tone = "positive", focus = "clothing repair", detail = "You make protection out of scraps and patience." },
    { id = "target_shooter", label = "Target Shooter", tone = "positive", focus = "aim practice", detail = "That practiced aim shows when your hands settle." },
    { id = "ThickSkinned", label = "Thick Skinned", tone = "positive", focus = "toughness", detail = "You take the rough edges of the world better than most." },
    { id = "ThinSkinned", label = "Thin Skinned", tone = "negative", focus = "injury risk", detail = "We protect your skin like armor we cannot replace." },
    { id = "tinkerer", label = "Tinkerer", tone = "positive", focus = "tinkering", detail = "You make small repairs feel like a way back to ourselves." },
    { id = "Underweight", label = "Underweight", tone = "negative", focus = "low weight", detail = "We will build you back up meal by meal." },
    { id = "Unfit", label = "Unfit", tone = "negative", focus = "poor fitness", detail = "We move carefully until your lungs catch up." },
    { id = "Very Underweight", label = "Very Underweight", tone = "negative", focus = "low weight", detail = "We rebuild slowly; I am not measuring you by today." },
    { id = "Weak", label = "Weak", tone = "negative", focus = "limited strength", detail = "You are not less mine on the days the weight is too much." },
    { id = "WeakStomach", label = "Weak Stomach", tone = "negative", focus = "sensitive stomach", detail = "We will be picky with food because your body deserves that care." },
    { id = "WeightGain", label = "Weight Gain", tone = "negative", focus = "weight change", detail = "We will steady your body together, one meal and one day at a time." },
    { id = "WeightLoss", label = "Weight Loss", tone = "negative", focus = "weight change", detail = "We will steady your body together, one meal and one day at a time." },
    { id = "Whittler", label = "Whittler", tone = "positive", focus = "woodcraft", detail = "You can pull something useful out of a simple piece of wood." },
    { id = "WildernessKnowledge", label = "Wilderness Knowledge", tone = "positive", focus = "wilderness sense", detail = "You read the wild places like they are still willing to teach us." },
}

local function log(msg)
    if WolfBond.Config.traitRecognitionDebug == true then
        print("WolfBond_TraitRecognitionDialogue: " .. tostring(msg))
    end
end

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if not ok then
        print("WolfBond_TraitRecognitionDialogue ERROR [" .. tostring(label) .. "]: " .. tostring(a))
        return fallback
    end
    if a == nil then return fallback end
    return a, b, c
end

local function n(value, fallback)
    value = tonumber(value)
    if value == nil then return fallback end
    return value
end

local function nowHours()
    if WolfBond and WolfBond.nowHours then
        local ok, h = pcall(WolfBond.nowHours)
        if ok and tonumber(h) then return tonumber(h) end
    end
    if getGameTime and getGameTime() and getGameTime().getWorldAgeHours then
        return safe("worldAgeHours", function() return getGameTime():getWorldAgeHours() end, 0) or 0
    end
    return 0
end

local function getStore()
    local data = nil
    if ModData and ModData.getOrCreate then
        local ok, result = pcall(function() return ModData.getOrCreate(STORE_KEY) end)
        if ok and type(result) == "table" then data = result end
    end
    if not data then
        WolfBond.__TraitRecognitionStoreFallback = WolfBond.__TraitRecognitionStoreFallback or {}
        data = WolfBond.__TraitRecognitionStoreFallback
    end
    data.version = TR.version
    data.lastGlobalAt = tonumber(data.lastGlobalAt) or -999999
    data.lastTraitAt = data.lastTraitAt or {}
    data.smoker = data.smoker or {}
    data.lastStatus = data.lastStatus or {}
    return data
end

local function transmitStore()
    if ModData and ModData.transmit then pcall(function() ModData.transmit(STORE_KEY) end) end
end

local function randomInt(max)
    max = tonumber(max) or 0
    if max <= 0 then return 0 end
    if ZombRand then
        local ok, v = pcall(function() return ZombRand(max) end)
        if ok and tonumber(v) then return tonumber(v) end
    end
    return math.random(0, max - 1)
end

local function percentRoll(chance)
    chance = tonumber(chance) or 0
    if chance >= 100 then return true end
    if chance <= 0 then return false end
    return randomInt(100) < chance
end

local function safeId(value)
    local s = tostring(value or "unknown")
    s = s:gsub("[^%w_]+", "_")
    s = s:gsub("_+", "_")
    s = s:gsub("^_+", "")
    s = s:gsub("_+$", "")
    return string.lower(s)
end

local function getPlayer0()
    local p = nil
    pcall(function()
        if getSpecificPlayer then p = getSpecificPlayer(0) end
        if not p and getPlayer then p = getPlayer() end
    end)
    return p
end

local function characterKey(character)
    if character and WolfBond and WolfBond.getCharacterKey then
        local ok, key = pcall(function() return WolfBond.getCharacterKey(character) end)
        if ok and key then return tostring(key) end
    end
    local md = character and character.getModData and character:getModData() or nil
    if md and md.wolfCompanionId then return tostring(md.wolfCompanionId) end
    if md and md.WolfCompanionId then return tostring(md.WolfCompanionId) end
    return tostring(character or "unknown")
end

local function findCharacterByKey(key)
    if not key then return nil end
    if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.findCharacterByKey then
        local ok, ch = pcall(function() return WolfBond.BondIdentity.findCharacterByKey(key) end)
        if ok and ch then return ch end
    end
    if WolfCompanion and WolfCompanion.members then
        for i = 1, #WolfCompanion.members do
            local m = WolfCompanion.members[i]
            if m and characterKey(m) == tostring(key) then return m end
        end
    end
    local p = getPlayer0()
    if p and characterKey(p) == tostring(key) then return p end
    return nil
end

local function getPairActors()
    local pair = nil
    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.GetActivePairRecordFlexible then
        local ok, p = pcall(function() return TDDUP.MoodArc.GetActivePairRecordFlexible() end)
        if ok then pair = p end
    end
    if not pair and WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord then
        local ok, p = pcall(function() return WolfBond.BondIdentity.getActivePairRecord() end)
        if ok then pair = p end
    end
    if not pair then return nil, nil, nil, nil, nil, "no_active_pair" end

    local player = getPlayer0()
    if not player then return nil, nil, nil, nil, nil, "no_player" end
    local pKey = characterKey(player)
    local playerRole = nil
    local partnerRole = nil
    local partnerKey = nil

    if tostring(pair.spouseAKey or "") == pKey then
        playerRole = "spouseA"; partnerRole = "spouseB"; partnerKey = pair.spouseBKey
    elseif tostring(pair.spouseBKey or "") == pKey then
        playerRole = "spouseB"; partnerRole = "spouseA"; partnerKey = pair.spouseAKey
    else
        playerRole = "spouseA"; partnerRole = "spouseB"; partnerKey = pair.spouseBKey
    end

    local partner = findCharacterByKey(partnerKey)
    if not partner then return pair, player, nil, playerRole, partnerRole, "no_partner" end
    return pair, player, partner, playerRole, partnerRole, "ok"
end

local function displayName(character, fallback)
    if character and WolfBond and WolfBond.getDisplayName then
        local ok, v = pcall(function() return WolfBond.getDisplayName(character) end)
        if ok and v and tostring(v) ~= "" then return tostring(v) end
    end
    if character and character.getDescriptor then
        local ok, desc = pcall(function() return character:getDescriptor() end)
        if ok and desc then
            local first = desc.getForename and tostring(desc:getForename() or "") or ""
            local last = desc.getSurname and tostring(desc:getSurname() or "") or ""
            local full = (first .. " " .. last):gsub("^%s+", ""):gsub("%s+$", "")
            if full ~= "" then return full end
        end
    end
    return fallback or "spouse"
end

local function firstName(character, fallback)
    local full = displayName(character, fallback or "spouse")
    local first = tostring(full):match("^%s*([^%s]+)")
    if first and first ~= "" then return first end
    return full
end

local function isDead(character)
    if not character then return true end
    if character.isDead then
        local ok, v = pcall(function() return character:isDead() end)
        if ok and v == true then return true end
    end
    if character.isAlive then
        local ok, v = pcall(function() return character:isAlive() end)
        if ok and v == false then return true end
    end
    return false
end

local function isAsleep(character)
    if not character then return false end
    return safe("isAsleep", function()
        if character.isAsleep then return character:isAsleep() == true end
        return false
    end, false) == true
end

local function distance(a, b)
    if not a or not b or not a.getX or not b.getX then return 999999 end
    local ax, ay, az, bx, by, bz = 0, 0, 0, 0, 0, 0
    pcall(function() ax = a:getX(); ay = a:getY(); az = a:getZ() end)
    pcall(function() bx = b:getX(); by = b:getY(); bz = b:getZ() end)
    local dx, dy, dz = n(ax, 0) - n(bx, 0), n(ay, 0) - n(by, 0), n(az, 0) - n(bz, 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function countThreatsNear(character, radius)
    if not character or not getCell then return 0 end
    local cell = getCell()
    if not cell or not cell.getZombieList then return 0 end
    local zlist = nil
    local ok = pcall(function() zlist = cell:getZombieList() end)
    if not ok or not zlist then return 0 end
    local size = 0
    pcall(function() size = zlist:size() end)
    local count = 0
    for i = 0, size - 1 do
        local z = nil
        pcall(function() z = zlist:get(i) end)
        if z and not isDead(z) and distance(character, z) <= radius and not WolfBond.DialogueExtension.protectedActor(z) then count = count + 1 end
    end
    return count
end

local function safeForDialogue(player, spouse)
    if not player or not spouse then return false, "missing_actor" end
    if isDead(player) or isDead(spouse) then return false, "dead_actor" end
    if isAsleep(player) or isAsleep(spouse) then return false, "asleep_actor" end
    if distance(player, spouse) > (tonumber(WolfBond.Config.traitRecognitionPairMaxDistance) or 8.0) then return false, "too_far" end
    local radius = tonumber(WolfBond.Config.traitRecognitionZombieRadius) or 16
    if countThreatsNear(player, radius) > 0 or countThreatsNear(spouse, radius) > 0 then return false, "danger" end
    if WolfBond.PairedDialogue and type(WolfBond.PairedDialogue.queue) == "table" and #WolfBond.PairedDialogue.queue > 0 then return false, "dialogue_busy" end
    return true, "ok"
end

local function softRemoved(character, traitId)
    local md = character and character.getModData and character:getModData() or nil
    if not md then return false end
    md.WolfBond_TraitRecognitionSoftRemoved = md.WolfBond_TraitRecognitionSoftRemoved or {}
    return md.WolfBond_TraitRecognitionSoftRemoved[tostring(traitId)] == true
end

local function markSoftRemoved(character, traitId)
    local md = character and character.getModData and character:getModData() or nil
    if not md then return end
    md.WolfBond_TraitRecognitionSoftRemoved = md.WolfBond_TraitRecognitionSoftRemoved or {}
    md.WolfBond_TraitRecognitionSoftRemoved[tostring(traitId)] = true
end

local function normalizeTraitId(value)
    local s = tostring(value or "")
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    s = s:gsub("^base:", ""):gsub("^Base:", "")
    s = s:gsub("[^%w]+", "")
    return string.lower(s)
end

local function traitObjectMatches(value, traitId)
    local wanted = normalizeTraitId(traitId)
    if wanted == "" or value == nil then return false end

    local function check(v)
        if v == nil then return false end
        local n = normalizeTraitId(v)
        return n ~= "" and n == wanted
    end

    if check(value) then return true end
    if type(value) == "string" then return false end

    if value.getName then
        local ok, v = pcall(function() return value:getName() end)
        if ok and check(v) then return true end
    end
    if value.getType then
        local ok, v = pcall(function() return value:getType() end)
        if ok and check(v) then return true end
    end
    if value.toString then
        local ok, v = pcall(function() return value:toString() end)
        if ok and check(v) then return true end
    end
    return false
end

local function listHasTrait(list, traitId)
    if not list then return false end

    if type(list) == "table" then
        for k, v in pairs(list) do
            if v == true and traitObjectMatches(k, traitId) then return true end
            if traitObjectMatches(v, traitId) then return true end
        end
        return false
    end

    if list.size and list.get then
        local okSize, size = pcall(function() return list:size() end)
        size = tonumber(size) or 0
        if okSize and size > 0 then
            for i = 0, size - 1 do
                local okItem, item = pcall(function() return list:get(i) end)
                if okItem and traitObjectMatches(item, traitId) then return true end
            end
        end
    end

    if list.iterator then
        local okIter, iter = pcall(function() return list:iterator() end)
        if okIter and iter then
            local safety = 0
            while safety < 256 do
                safety = safety + 1
                local okHas, hasNext = pcall(function() return iter:hasNext() end)
                if not okHas or hasNext ~= true then break end
                local okNext, item = pcall(function() return iter:next() end)
                if okNext and traitObjectMatches(item, traitId) then return true end
            end
        end
    end

    return false
end

local function mapHasTrait(map, traitId)
    -- B42 CharacterTraits:getTraits() may return a Java-ish map whose entrySet()/iterator
    -- looks table-like but throws "attempted index: iterator of non-table" when probed
    -- from Lua. Keep this as a guarded direct-key fallback only; known-traits lists are
    -- the primary source.
    if not map or not traitId then return false end

    local rawId = tostring(traitId)
    local lower = string.lower(rawId)
    local nospaceLower = string.gsub(lower, "%s+", "")
    local keys = {
        rawId,
        lower,
        nospaceLower,
        "Base:" .. rawId,
        "Base:" .. lower,
        "Base:" .. nospaceLower,
        "base:" .. rawId,
        "base:" .. lower,
        "base:" .. nospaceLower
    }

    for i = 1, #keys do
        local k = keys[i]
        local okContains, contains = pcall(function()
            if map.containsKey then return map:containsKey(k) end
            return false
        end)
        if okContains and contains == true then
            local okGet, val = pcall(function()
                if map.get then return map:get(k) end
                return nil
            end)
            if okGet and val == true then return true end
        end

        local okGetOnly, valOnly = pcall(function()
            if map.get then return map:get(k) end
            return nil
        end)
        if okGetOnly and valOnly == true then return true end
    end

    return false
end

local function collectTraitSources(character)
    local sources = {}
    if not character then return sources end

    -- B42: IsoGameCharacter exposes CharacterTraits, whose known traits are CharacterTrait objects.
    if character.getCharacterTraits then
        local ok, traits = pcall(function() return character:getCharacterTraits() end)
        if ok and traits then
            if traits.getKnownTraits then
                local okKnown, known = pcall(function() return traits:getKnownTraits() end)
                if okKnown and known then sources[#sources + 1] = { kind = "list", value = known } end
            end
            -- Do not add traits:getTraits() as a normal source in B42. It may expose a
            -- Java map of all trait flags and can throw when Lua probes its iterator.
            -- KnownTraits + character/descriptor trait lists are safer and sufficient.
        end
    end

    -- Older/descriptor paths are kept as data-source readers only. Do not call character:hasTrait("String");
    -- in B42 that overload does not exist and spams the console even when wrapped in pcall.
    if character.getTraits then
        local ok, traits = pcall(function() return character:getTraits() end)
        if ok and traits then sources[#sources + 1] = { kind = "list", value = traits } end
    end
    if character.getDescriptor then
        local ok, desc = pcall(function() return character:getDescriptor() end)
        if ok and desc and desc.getTraits then
            local ok2, traits = pcall(function() return desc:getTraits() end)
            if ok2 and traits then sources[#sources + 1] = { kind = "list", value = traits } end
        end
    end

    return sources
end

local function hasTrait(character, traitId)
    if not character or not traitId then return false end
    traitId = tostring(traitId)
    if softRemoved(character, traitId) == true then return false end

    local sources = collectTraitSources(character)
    for i = 1, #sources do
        local src = sources[i]
        if src.kind == "map" then
            if mapHasTrait(src.value, traitId) then return true end
        else
            if listHasTrait(src.value, traitId) then return true end
        end
    end

    return false
end

local function traitListFor(character)
    local out = {}
    if not character then return out end
    local seen = {}
    for i = 1, #TRAITS do
        local def = TRAITS[i]
        if def and def.id and seen[def.id] ~= true and hasTrait(character, def.id) == true then
            out[#out + 1] = def
            seen[def.id] = true
        end
    end
    return out
end

local function traitCooldownKey(pair, ownerRole, traitId)
    return tostring(pair and pair.pairId or "no_pair") .. "::" .. tostring(ownerRole) .. "::" .. tostring(traitId)
end

local CATEGORY_BY_TRAIT = {
    ["AdrenalineJunkie"] = "combat_confidence",
    ["Agoraphobic"] = "fear_anxiety_support",
    ["AllThumbs"] = "handling_learning_support",
    ["Artisan"] = "crafting_profession",
    ["Asthmatic"] = "physical_limits_support",
    ["Athletic"] = "physical_strength",
    ["Axeman"] = "combat_confidence",
    ["BaseballPlayer"] = "combat_confidence",
    ["Blacksmith"] = "crafting_profession",
    ["Blacksmith2"] = "crafting_profession",
    ["Brave"] = "combat_confidence",
    ["Brawler"] = "combat_confidence",
    ["Burglar"] = "stealth_attention_positive",
    ["Claustrophobic"] = "fear_anxiety_support",
    ["Clumsy"] = "stealth_attention_support",
    ["Conspicuous"] = "stealth_attention_support",
    ["Cook"] = "medical_food_care",
    ["Cook2"] = "medical_food_care",
    ["Cowardly"] = "fear_anxiety_support",
    ["Crafty"] = "crafting_profession",
    ["Deaf"] = "sensory_support",
    ["Desensitized"] = "combat_confidence",
    ["Dextrous"] = "handling_learning_positive",
    ["Disorganized"] = "handling_learning_support",
    ["EagleEyed"] = "perception_awareness",
    ["Emaciated"] = "weight_body_support",
    ["FastHealer"] = "health_recovery_positive",
    ["FastLearner"] = "handling_learning_positive",
    ["FastReader"] = "handling_learning_positive",
    ["Feeble"] = "physical_limits_support",
    ["FirstAid"] = "medical_food_care",
    ["Fishing"] = "wilderness_survival",
    ["Fit"] = "physical_strength",
    ["Gardener"] = "medical_food_care",
    ["Graceful"] = "stealth_attention_positive",
    ["Gymnast"] = "physical_strength",
    ["Handy"] = "crafting_profession",
    ["HardOfHearing"] = "sensory_support",
    ["HeartyAppetite"] = "resource_needs_support",
    ["Hemophobic"] = "fear_anxiety_support",
    ["Herbalist"] = "wilderness_survival",
    ["Herbalist_Prof"] = "wilderness_survival",
    ["Hiker"] = "wilderness_survival",
    ["HighThirst"] = "resource_needs_support",
    ["Hunter"] = "wilderness_survival",
    ["Illiterate"] = "handling_learning_support",
    ["Inconspicuous"] = "stealth_attention_positive",
    ["Inventive"] = "crafting_profession",
    ["Inventive_prof"] = "crafting_profession",
    ["IronGut"] = "resource_needs_positive",
    ["Insomniac"] = "sleep_rhythm_support",
    ["Jogger"] = "physical_strength",
    ["KeenHearing"] = "perception_awareness",
    ["LightEater"] = "resource_needs_positive",
    ["LowThirst"] = "resource_needs_positive",
    ["Marksman"] = "combat_confidence",
    ["Mason"] = "crafting_profession",
    ["Mechanics"] = "crafting_profession",
    ["Mechanics2"] = "crafting_profession",
    ["NeedsLessSleep"] = "sleep_rhythm_positive",
    ["NeedsMoreSleep"] = "sleep_rhythm_support",
    ["NightOwl"] = "sleep_rhythm_positive",
    ["NightVision"] = "perception_awareness",
    ["Nutritionist"] = "medical_food_care",
    ["Nutritionist2"] = "medical_food_care",
    ["Obese"] = "weight_body_support",
    ["Organized"] = "handling_learning_positive",
    ["Outdoorsman"] = "wilderness_survival",
    ["Out of Shape"] = "physical_limits_support",
    ["Overweight"] = "weight_body_support",
    ["Pacifist"] = "pacifist_support",
    ["ProneToIllness"] = "health_recovery_support",
    ["Resilient"] = "health_recovery_positive",
    ["FormerScout"] = "wilderness_survival",
    ["ShortSighted"] = "sensory_support",
    ["SlowHealer"] = "health_recovery_support",
    ["SlowLearner"] = "handling_learning_support",
    ["SlowReader"] = "handling_learning_support",
    ["SpeedDemon"] = "driving_positive",
    ["Stout"] = "physical_strength",
    ["Strong"] = "physical_strength",
    ["SundayDriver"] = "driving_support",
    ["Tailor"] = "crafting_profession",
    ["target_shooter"] = "combat_confidence",
    ["ThickSkinned"] = "health_recovery_positive",
    ["ThinSkinned"] = "health_recovery_support",
    ["tinkerer"] = "crafting_profession",
    ["Underweight"] = "weight_body_support",
    ["Unfit"] = "physical_limits_support",
    ["Very Underweight"] = "weight_body_support",
    ["Weak"] = "physical_limits_support",
    ["WeakStomach"] = "resource_needs_support",
    ["WeightGain"] = "weight_body_support",
    ["WeightLoss"] = "weight_body_support",
    ["Whittler"] = "crafting_profession",
    ["WildernessKnowledge"] = "wilderness_survival"
}

local TRAIT_DIALOGUE_BANKS = {
    fallback_positive = {
        speaker = {
            "I notice your {label}, {partner}. {detail}",
            "That {focus} of yours keeps showing up when we need it.",
            "I do not say it enough: your {label} makes me feel safer.",
            "I love watching your {focus} turn a bad moment into something survivable.",
            "You make {label} look like it belongs to you, not just some trait on paper.",
            "When everything gets loud, I remember your {focus} and breathe easier.",
            "That part of you matters to me. Your {label} is one of the ways you take care of us.",
            "I am proud of how your {focus} keeps finding a way forward.",
            "I see the work behind your {label}, even when you pretend it is nothing.",
            "Whatever else this world takes, it has not taken that {focus} from you."
        },
        reply = {
            "Hearing you say that helps more than you know.",
            "I just keep thinking about getting us through one more day.",
            "It feels easier when you see it in me.",
            "Then I will keep using it for both of us.",
            "You make me want to be worthy of that faith.",
            "I learned to trust it because you are beside me.",
            "I do not feel strong every day, but I feel less alone.",
            "That means something, especially from you.",
            "I will keep showing up. For you. For us.",
            "Together, it feels less like a trait and more like a promise."
        }
    },

    fallback_negative = {
        speaker = {
            "I know your {label} can make days harder, {partner}. {detail}",
            "When {focus} starts weighing on you, tell me. We adjust together.",
            "That part of you is not a burden to me.",
            "We do not have to fight your {label} with shame. We plan around it with love.",
            "If {focus} slows us down, then we slow down. I would rather keep you safe.",
            "You are more than the hard parts your body and mind carry.",
            "I see you pushing through {focus}, and I am proud of you for trying.",
            "We can work with your {label}. We have worked with worse than labels.",
            "On the rough days, let me be steady enough for both of us.",
            "Nothing about your {label} makes me want to leave your side."
        },
        reply = {
            "I hate needing help with it, but I am glad it is you.",
            "I can try again if you stay close.",
            "Thank you for not making me feel small about it.",
            "I needed to hear that today.",
            "Then we take it slower and smarter.",
            "I am trying. Some days that is all I have.",
            "You make the hard parts feel less humiliating.",
            "I will tell you when it starts getting bad.",
            "I can breathe a little easier when you say it like that.",
            "Together, even the ugly parts feel survivable."
        }
    },

    combat_confidence = {
        speaker = {
            "I see your {focus} when trouble closes in, {partner}. It steadies me before I even ask.",
            "That {label} side of you is not just violence. It is the way you keep us alive.",
            "When your shoulders set like that, I know you are choosing to protect us.",
            "You have a way of meeting danger without letting it make you cruel.",
            "I trust your {focus}. I trust the heart behind it even more.",
            "You are brave in the little seconds before everything goes loud.",
            "I notice how you keep yourself between me and the worst of it.",
            "Your {label} gives me courage because it still belongs to someone gentle.",
            "You make fear feel less final when you stand beside me.",
            "I am proud of the control you keep when this world begs us to lose it."
        },
        reply = {
            "I am only steady because I know who I am protecting.",
            "I do not want the fighting to be all I am.",
            "Then remind me to stay gentle when it is over.",
            "I can face more when I know you are behind me.",
            "I will keep my head. For you. For us.",
            "I am scared too. I just know where I need to stand.",
            "Hearing you trust me helps me trust myself.",
            "I want my strength to feel safe to you.",
            "We survive the danger, then we come back to each other.",
            "I will protect us without letting this place turn me hollow."
        }
    },

    crafting_profession = {
        speaker = {
            "I love watching your {focus}, {partner}. You make broken things feel like they still have a future.",
            "Your {label} is one of the ways this place fails to beat us.",
            "You look at scraps and see shelter, tools, repairs, and time.",
            "That skill of yours turns panic into a plan I can hold onto.",
            "I feel safer when your hands start solving the problem.",
            "You make ordinary work feel like love made visible.",
            "Every repair you make says we are still worth building around.",
            "I notice the patience behind your {focus}. It is beautiful, not just useful.",
            "You keep making a home out of pieces everyone else would walk past.",
            "Your {label} reminds me we are not only surviving. We are still making."
        },
        reply = {
            "I like making something that keeps you safe.",
            "It helps to have a reason to fix things.",
            "When I work on it, I can almost believe tomorrow is real.",
            "I want us to have more than walls. I want us to have a life.",
            "You noticing makes the work feel less lonely.",
            "Then I will keep building around us.",
            "Every little repair is easier when it is for you.",
            "I am trying to make this place gentler where I can.",
            "We deserve things that hold together.",
            "I will keep making. You keep believing in me."
        }
    },

    wilderness_survival = {
        speaker = {
            "Your {focus} changes how I see the world outside, {partner}. It feels less hostile with you reading it.",
            "You notice paths, weather, tracks, and quiet signs I would miss.",
            "That {label} of yours makes the woods feel like a teacher instead of a threat.",
            "I trust you when the road ends and the trees start making decisions for us.",
            "You carry a kind of old patience this world still understands.",
            "You make wild places feel survivable without pretending they are safe.",
            "I see how carefully you listen to the land before we move.",
            "Your {focus} helps me breathe when the map stops helping.",
            "Out there, your confidence feels like a lantern.",
            "I am grateful for every quiet thing your {label} catches before it catches us."
        },
        reply = {
            "The wild is honest, at least. It tells you what it needs.",
            "I like knowing something out here still makes sense.",
            "Stay close and I will keep reading the signs.",
            "I learned it before the world ended. Now it keeps mattering.",
            "I am calmer out there when you trust me.",
            "We move with it, not against it.",
            "I will get us through the trees and back again.",
            "It helps when you see it as care, not just skill.",
            "The woods can be cruel, but they are not empty.",
            "I will keep watching the trail for both of us."
        }
    },

    medical_food_care = {
        speaker = {
            "Your {focus} feels like care turned into action, {partner}.",
            "You remember that bodies need more than courage to keep going.",
            "That {label} of yours keeps us fed, patched, and thinking clearly.",
            "I love how practical your tenderness can be.",
            "You take the small needs seriously, and that saves us more than you know.",
            "When you plan food, medicine, or care, I feel the world get a little less sharp.",
            "You make survival feel less like punishment and more like being looked after.",
            "I notice how often your {focus} becomes comfort for both of us.",
            "Your care is not soft in a weak way. It is strong enough to keep us alive.",
            "You make me believe we can still take care of each other properly."
        },
        reply = {
            "I need to know you are cared for too.",
            "Keeping us fed and patched up is how I fight back.",
            "It helps to make one thing better, even if it is small.",
            "You are worth the extra planning.",
            "I cannot fix the world, but I can make sure you eat.",
            "Care still matters. Maybe it matters more now.",
            "I learned to watch the little things because they become big things.",
            "Then let me take care of you without arguing every time.",
            "We survive better when we treat our bodies like they belong to people we love.",
            "I will keep doing the careful things. They add up."
        }
    },

    perception_awareness = {
        speaker = {
            "I notice your {focus}, {partner}. You catch the world before it catches us.",
            "Your {label} makes me feel like we have one more second to choose wisely.",
            "You see and hear the edges of danger before I even understand the shape of it.",
            "I trust the way you pause and read a room.",
            "That watchfulness of yours is a kind of love, and I see it.",
            "You make the dark feel less absolute.",
            "When you say something feels wrong, I believe you.",
            "Your {focus} gives us time, and time is everything now.",
            "I am grateful for how much you notice without making me feel foolish for missing it.",
            "You help me feel found in a world that keeps trying to hide the exits."
        },
        reply = {
            "I will keep watching. I just need you close enough to warn.",
            "Sometimes I wish I noticed less, but it helps us live.",
            "If I say stop, please trust me.",
            "I like being useful before the danger starts.",
            "The dark is easier when I know you are beside me.",
            "I catch more when I am not alone.",
            "You believing me makes me braver about speaking up.",
            "I will keep my eyes open for both of us.",
            "It is not paranoia if it keeps you safe.",
            "Then I will keep listening to those little warnings."
        }
    },

    physical_strength = {
        speaker = {
            "Your {focus} is impressive, {partner}, but what I love is how you use it for us.",
            "You carry more than weight. You carry hope when I am running low.",
            "That {label} of yours makes hard miles feel possible.",
            "I see the discipline behind it. It is not just muscle or stamina.",
            "You make endurance look like devotion.",
            "When you keep going, I remember I can keep going too.",
            "Your body has become one of the ways you protect our future.",
            "I love that your strength still knows how to be gentle with me.",
            "You make survival look less like desperation and more like resolve.",
            "I am proud of the way you keep showing up in your own skin."
        },
        reply = {
            "I want this strength to mean safety, not distance.",
            "I keep going because stopping would mean leaving you alone.",
            "You make the hard miles worth it.",
            "Remind me to rest before I turn stubborn.",
            "I am glad it helps you feel safer.",
            "I will carry what I can. You carry me when I forget why.",
            "I want to be strong enough to stay kind.",
            "The discipline is easier when it has your name on it.",
            "I am tired too, but I am not done.",
            "Then we keep moving, and we keep choosing each other."
        }
    },

    health_recovery_positive = {
        speaker = {
            "Your {label} gives me hope, {partner}. Your body keeps finding a way back.",
            "I see how hard you fight to recover, even when you pretend it is automatic.",
            "That {focus} of yours makes me believe we can come back from damage.",
            "You heal with a stubbornness I deeply admire.",
            "I am grateful for every day your body gives us another chance.",
            "Your toughness is not just taking hits. It is returning to yourself afterward.",
            "I notice the resilience in you, and it helps me breathe.",
            "You remind me that being hurt is not the same as being finished.",
            "Your recovery gives me courage to care for my own wounds too.",
            "I love the way you keep choosing life after every scrape and scare."
        },
        reply = {
            "I still need you to make me rest when I get reckless.",
            "Healing feels less frightening when you are watching over me.",
            "I am lucky, but I know luck still needs care.",
            "I want to come back whole enough to hold you properly.",
            "You make recovery feel like something we do together.",
            "I will not waste the second chances.",
            "Being hurt scares me less when I know you will stay.",
            "Then I will listen to my body before it has to yell.",
            "Your care is part of why I bounce back.",
            "I will keep coming back to you."
        }
    },

    fear_anxiety_support = {
        speaker = {
            "I know your {label} can make the world feel too big or too tight, {partner}. I am right here.",
            "When {focus} grabs you, look at me first. We will make the next choice together.",
            "Fear is not a failure. It is your body trying to keep you alive.",
            "You do not have to be fearless to be brave with me.",
            "If the panic rises, we slow down before it gets to name the whole day.",
            "I will not shame you for what scares you.",
            "Your fear does not make you hard to love. It tells me where to hold on tighter.",
            "We can make a smaller plan, a safer route, a quieter minute.",
            "I see you fighting {focus}, and I am proud of every step you still take.",
            "You are allowed to be scared and still be mine."
        },
        reply = {
            "I needed you to say it was not weakness.",
            "Stay where I can see you for a second.",
            "I can do the next step. Not the whole road. Just the next step.",
            "It helps when you do not rush me.",
            "I hate feeling small, but I do not feel alone.",
            "Talk to me until my body believes we are safe enough.",
            "I can try if we go carefully.",
            "Thank you for not making the fear uglier.",
            "I am scared, but I still want to move with you.",
            "Then hold onto me until it passes."
        }
    },

    sensory_support = {
        speaker = {
            "Your {label} changes how the world reaches you, {partner}. I will not pretend it is easy.",
            "When {focus} makes things uncertain, I can be another set of senses beside you.",
            "You are not less capable because the world comes through differently.",
            "We will make signals, habits, and space for what you need.",
            "I will face you when I speak, check corners with you, and keep close.",
            "Your limits are not an inconvenience to me. They are part of how we plan.",
            "If something is hard to hear or see, we slow the room down together.",
            "I trust you to tell me what you need, and I will listen.",
            "The world is already cruel enough. I will not add impatience to it.",
            "You do not have to compensate alone while I am here."
        },
        reply = {
            "Thank you for making it practical instead of pitying me.",
            "I need clear signals more than speeches.",
            "Stay where I can find you quickly.",
            "It helps when you check in without making me feel helpless.",
            "I can handle it better when we plan for it.",
            "I will tell you when I miss something.",
            "Your patience keeps the frustration from taking over.",
            "I hate needing the extra care, but I trust yours.",
            "Together, it feels less like a blind spot.",
            "Then help me build the habits before danger teaches us the hard way."
        }
    },

    sleep_rhythm_positive = {
        speaker = {
            "Your {focus} has its own rhythm, {partner}. I love how you use it to watch over us.",
            "You find useful hours where most people only find exhaustion.",
            "That {label} of yours can turn the quiet parts of the night into safety.",
            "I notice how you stay clear when the world gets dim and strange.",
            "You make our schedule feel flexible instead of fragile.",
            "I am grateful for the way your body keeps a different kind of watch.",
            "Your rhythm helps us cover more of the day without burning out.",
            "I like knowing you can hold the late hours when I am fading.",
            "You make wakefulness feel like care, not restlessness.",
            "Just promise me your gift does not become an excuse to never rest."
        },
        reply = {
            "I will rest. I just like being useful when it is quiet.",
            "The night feels less empty when I am watching over you.",
            "Wake me if you need me before I push too hard.",
            "I can take the late watch if you take the morning gently.",
            "It helps to have a rhythm instead of pretending we are normal.",
            "I will use the energy carefully.",
            "You sleeping safely is worth the odd hours.",
            "Remind me when enough is enough.",
            "I like that you see the care in it.",
            "We can trade rest without keeping score."
        }
    },

    sleep_rhythm_support = {
        speaker = {
            "Your {label} can make rest feel like a fight, {partner}. I do not want you fighting it alone.",
            "When {focus} drags at you, we adjust the day instead of blaming your body.",
            "Sleep is survival too. I will help protect it.",
            "You are not lazy for needing more rest or struggling to find it.",
            "If your body is begging for sleep, we listen before the world makes us pay.",
            "I can take watch while you catch the hours your body keeps asking for.",
            "Bad sleep makes everything sharper. Let me soften the edges where I can.",
            "We will build routines around your rest, not shame around your exhaustion.",
            "You deserve sleep that feels safe, not stolen.",
            "I would rather lose an hour of travel than lose you to exhaustion."
        },
        reply = {
            "I am tired of being tired, but I can accept help from you.",
            "Please wake me gently if I drift too far.",
            "I hate slowing us down.",
            "It helps when you treat sleep like care instead of weakness.",
            "I can think again after real rest.",
            "Take watch only if you promise to rest after.",
            "I need a safer place before my body will believe it.",
            "Thank you for not being angry at my limits.",
            "We can plan around it. I just needed to hear that.",
            "Then help me lie down before stubbornness wins."
        }
    },

    handling_learning_positive = {
        speaker = {
            "Your {focus} is one of those quiet advantages I never take for granted, {partner}.",
            "I love how quickly your mind or hands find the next right step.",
            "That {label} of yours turns pressure into progress.",
            "You make learning and handling things look calm, even when nothing is calm.",
            "I see the skill in how efficiently you move through little tasks.",
            "You save us time in ways that add up to life.",
            "Your {focus} keeps the day from becoming a pile of unfinished panic.",
            "I admire how you organize skill into action.",
            "You make competence feel comforting.",
            "When you figure something out, I feel the whole room exhale."
        },
        reply = {
            "I like being able to make the day easier for us.",
            "The little efficiencies matter now.",
            "I am glad you see it. It can feel invisible.",
            "I keep learning because we keep needing tomorrow.",
            "It helps when you trust me to handle it.",
            "I will keep sharpening the useful parts.",
            "Competence feels better when it protects someone I love.",
            "One small task at a time. That is how we stay ahead.",
            "You make me want to keep improving.",
            "Then I will keep turning practice into safety."
        }
    },

    handling_learning_support = {
        speaker = {
            "Your {label} can make simple things feel unfair, {partner}. I see how hard you still try.",
            "When {focus} slows you down, we make room for patience.",
            "You are not stupid, careless, or less useful because something takes longer.",
            "I would rather wait with you than rush you into shame.",
            "We can split tasks around what is hard and let you breathe.",
            "The world is already impatient. I do not have to be.",
            "I notice the effort behind every slow page, tangled bag, or clumsy moment.",
            "Your worth is not measured by speed.",
            "If a task fights you, hand me the other half. We are married, not competing.",
            "You are allowed to learn at the pace that keeps you whole."
        },
        reply = {
            "Thank you for not making me feel like dead weight.",
            "I get angry at myself before anyone else gets the chance.",
            "Patience from you helps more than advice from anyone else.",
            "I can keep trying if I do not feel watched like a failure.",
            "Let us split it before I spiral.",
            "I hate needing more time, but I trust you with that part of me.",
            "I needed to hear speed is not the same as worth.",
            "Stay nearby. I will get through it.",
            "I can ask for help before frustration turns ugly.",
            "Then we do it together, slower and better."
        }
    },

    resource_needs_positive = {
        speaker = {
            "Your {focus} helps us stretch supplies without turning it into fear, {partner}.",
            "That {label} of yours makes rationing feel less like punishment.",
            "You have a steady way of respecting what our bodies need.",
            "I notice how carefully you manage hunger, thirst, and stomach trouble.",
            "You help us avoid waste without making care feel scarce.",
            "Your body asks less from the pantry, but I still want you cared for.",
            "I am grateful for how your {focus} gives us breathing room.",
            "You make resource discipline feel calm, not desperate.",
            "Just because you can go with less does not mean you should be neglected.",
            "Your restraint helps us, but your comfort still matters to me."
        },
        reply = {
            "I will not use it as an excuse to skip care.",
            "A little breathing room helps my head too.",
            "Remind me to eat before useful becomes foolish.",
            "I like making supplies last for us.",
            "It feels better when rationing is a plan, not panic.",
            "I will listen when my body does need something.",
            "Your concern keeps me honest.",
            "We stretch supplies, not each other to the breaking point.",
            "I am glad it helps without making you worry more.",
            "Then we keep the pantry careful and the marriage kinder."
        }
    },

    resource_needs_support = {
        speaker = {
            "Your {label} can make supplies feel personal, {partner}. I will not shame you for needing what you need.",
            "When {focus} starts pressing at you, tell me early so we can plan.",
            "A body with needs is not a problem. It is someone I love staying alive.",
            "We will ration around reality, not guilt.",
            "If hunger, thirst, or stomach trouble gets loud, we respond before it becomes fear.",
            "You do not have to hide your needs to seem easier to love.",
            "I would rather share the last bottle honestly than watch you suffer quietly.",
            "We can build habits for your body instead of arguments around it.",
            "Your needs matter even when the shelves look thin.",
            "Taking care of you is not waste. It is the point."
        },
        reply = {
            "I hate feeling like I cost more to keep alive.",
            "I will tell you before it turns into panic.",
            "Thank you for making need feel less shameful.",
            "We can plan it. I just did not want to scare you.",
            "I need help being honest about it sometimes.",
            "I want to be careful, not punished.",
            "Hearing that makes the hunger feel less lonely.",
            "I will not hide it from you.",
            "Then we count supplies together, not against me.",
            "I am still worth feeding. I needed that reminder."
        }
    },

    stealth_attention_positive = {
        speaker = {
            "Your {focus} helps us pass through danger like a held breath, {partner}.",
            "That {label} of yours is a quiet kind of protection.",
            "I love how carefully you move when noise would cost us.",
            "You make restraint feel brave.",
            "Your quiet confidence gives us chances loud people never get.",
            "I notice the grace in how you avoid a fight before it starts.",
            "You turn patience and silence into safety.",
            "When you lead softly, I trust the space around us more.",
            "You make unseen work feel heroic.",
            "I am grateful for every danger your {focus} lets us walk past."
        },
        reply = {
            "Avoiding a fight feels like winning one.",
            "I like keeping us safe without making the world louder.",
            "Stay close and match my pace.",
            "Quiet feels useful when you see it.",
            "I would rather pass through than prove anything.",
            "A little patience can save a lot of blood.",
            "I will keep us low and careful.",
            "You trusting my quiet makes it easier to lead.",
            "Not being noticed is sometimes the kindest outcome.",
            "Then we keep moving softly together."
        }
    },

    stealth_attention_support = {
        speaker = {
            "Your {label} can draw trouble or trip you up, {partner}. That does not make you a liability.",
            "When {focus} makes things messy, we widen the margin and keep each other calm.",
            "A stumble, a sound, or a bad angle is not the end of your worth.",
            "I will not turn one noisy moment into a verdict on you.",
            "We can build routes that forgive mistakes.",
            "If the world notices you, I notice you with love first.",
            "I would rather adjust the plan than watch you shrink from shame.",
            "You are not hard to protect because you are visible. You are worth protecting because you are you.",
            "When movement gets awkward, take my hand and reset.",
            "We survive better when mistakes become signals, not accusations."
        },
        reply = {
            "I always feel like I ruin the quiet.",
            "Thank you for not looking at me like a problem.",
            "I can reset if you give me a second.",
            "Let us make a wider plan before I panic.",
            "It helps when you respond instead of blame.",
            "I hate being noticed for the wrong reasons.",
            "Take my hand before I start spiraling.",
            "I will try again, just slower.",
            "I needed a signal, not a lecture.",
            "Then we keep moving and let the mistake stay behind us."
        }
    },

    physical_limits_support = {
        speaker = {
            "Your {label} can make every mile ask more of you, {partner}. I see the cost.",
            "When {focus} pushes back, we pace ourselves without blaming you.",
            "Your body having limits does not make your love or courage smaller.",
            "I would rather slow down with you than run ahead and call it survival.",
            "We can rest before the pain, breath, or weakness becomes dangerous.",
            "You do not have to pretend you are fine to earn your place beside me.",
            "I see the effort in each lift, step, and breath.",
            "We build strength carefully. We do not punish the body that carried you here.",
            "If you need a pause, ask for one before pride makes it cruel.",
            "You are not less mine on the hard-body days."
        },
        reply = {
            "I hate how quickly my body argues with me.",
            "I can keep going if we pace it honestly.",
            "Thank you for not making rest feel like failure.",
            "I need help stopping before stubbornness hurts me.",
            "I want to get stronger without hating where I am starting.",
            "Stay with me while I catch my breath.",
            "It helps when you see the effort, not just the limit.",
            "I can ask for a pause. I am learning.",
            "Do not let me pretend fine when I am not.",
            "Then we move at the speed that gets us both there."
        }
    },

    health_recovery_support = {
        speaker = {
            "Your {label} means we have to treat wounds and sickness seriously, {partner}. That is not weakness.",
            "When {focus} makes recovery slow or risky, we protect the healing time.",
            "I will not rush your body just because the world is impatient.",
            "Every bandage, rest stop, and clean meal is part of keeping you with me.",
            "You are worth the extra caution.",
            "If your body is slower to mend, then my patience gets stronger.",
            "We do not gamble with infection, fever, or fragile skin.",
            "Tell me early when something feels wrong. I can help more before it gets loud.",
            "Healing is not a race. It is you coming back to me.",
            "I would rather be careful ten times than careless once with you."
        },
        reply = {
            "I am scared of being the fragile one.",
            "Careful sounds better when you say it like love.",
            "I will tell you before I try to hide it.",
            "I hate needing the extra time, but I want to stay.",
            "Please make me rest if I start bargaining with pain.",
            "I can accept caution from you.",
            "Coming back to you is worth slowing down for.",
            "I will not gamble with a wound just to look tough.",
            "Thank you for treating my body like it still deserves mercy.",
            "Then we heal properly, even if it takes longer."
        }
    },

    weight_body_support = {
        speaker = {
            "Your {label} is something your body is carrying, {partner}, not a measure of your worth.",
            "When {focus} makes movement, food, or recovery complicated, we answer with care.",
            "I love you in the body that survived long enough to stand beside me.",
            "We can rebuild, steady, or protect your health without cruelty.",
            "No scale, hunger day, or hard mile gets to decide whether you are lovable.",
            "Food is not a moral test. Rest is not a verdict. Your body is not an enemy.",
            "We will make patient choices that help you feel safer inside yourself.",
            "I will not let this world turn your body into another battlefield if I can help it.",
            "You deserve gentleness while we work on strength, weight, and health.",
            "The goal is not a perfect body. The goal is you alive, held, and here."
        },
        reply = {
            "I needed to hear my body was not the enemy.",
            "It is hard not to feel ashamed when survival shows on me.",
            "Please help me choose care instead of punishment.",
            "I want to be healthier without hating myself first.",
            "You saying you love me now matters more than you know.",
            "One meal and one day. I can do that.",
            "Do not let me turn this into cruelty toward myself.",
            "I want to feel safe in my own skin again.",
            "Thank you for seeing me, not just the strain.",
            "Then we build health without losing kindness."
        }
    },

    driving_positive = {
        speaker = {
            "Your {focus} behind the wheel can get us out of bad places fast, {partner}.",
            "That {label} of yours makes escape feel possible when the road is the only plan.",
            "I trust your reflexes when we need distance more than dignity.",
            "You read openings in traffic and wrecks like a second map.",
            "Fast can be foolish, but with you it can also be our way home.",
            "I like the confidence in your hands when the engine catches.",
            "You turn panic into motion without freezing.",
            "Just promise me speed stays a tool, not a dare.",
            "When we need to run, I am glad you know how.",
            "You make the road feel less like a trap."
        },
        reply = {
            "I will keep it a tool. Not a dare.",
            "I drive fast because I want us alive at the end of it.",
            "Tell me if it gets too reckless.",
            "The road makes sense when the rest of the world does not.",
            "I like knowing I can get you away from danger.",
            "I will not show off with you in the seat.",
            "Escape is the goal, not pride.",
            "I trust you to call me back if I push it.",
            "When I hit the gas, I am thinking of us.",
            "Then buckle in and keep talking to me."
        }
    },

    driving_support = {
        speaker = {
            "Your {label} makes you careful on the road, {partner}. Careful is not useless.",
            "When {focus} slows us down, we plan earlier instead of mocking it.",
            "I would rather arrive alive than prove we can drive like fools.",
            "You do not have to turn the car into a weapon to be useful.",
            "A steady driver can save us from mistakes fast drivers never get to regret.",
            "We can leave sooner, choose safer roads, and let your caution help us.",
            "I will not shame you for protecting the person in the passenger seat.",
            "Slow can be survival when the road is full of teeth.",
            "Your caution counts as care to me.",
            "If we need speed, we decide together. Until then, steady is enough."
        },
        reply = {
            "I hate feeling like I am holding us back.",
            "Alive sounds better than impressive.",
            "Give me warning, not panic, and I can handle the road.",
            "I can drive steady if you help watch the sides.",
            "Thank you for calling it care.",
            "I would rather be slow than lose control.",
            "We can leave early. That works for me.",
            "If we need speed, talk me through it.",
            "Steady is something I can do.",
            "Then I will keep us on the road, not in a wreck."
        }
    },

    pacifist_support = {
        speaker = {
            "Your {label} makes this world cut deeper, {partner}. I know hurting things costs you.",
            "Reluctance to kill is not weakness. It is proof part of you stayed human.",
            "When violence feels impossible, tell me before it becomes shame.",
            "I will not ask you to become cruel to prove you love me.",
            "We can plan distance, tools, exits, and defense around your heart.",
            "Your mercy still matters, even when the dead do not understand it.",
            "If you freeze because you hate hurting, I will not hate you for it.",
            "I love the part of you that grieves what this world made necessary.",
            "We survive without celebrating every ugly thing survival demands.",
            "You can be gentle and still belong beside me."
        },
        reply = {
            "I am afraid my softness will get you hurt.",
            "I do not want to be cruel, even when I know we have to live.",
            "Thank you for not asking me to enjoy it.",
            "Help me plan before panic chooses for me.",
            "I can defend us better if I do not feel ashamed for hesitating.",
            "I want to stay human with you.",
            "If I freeze, call my name, not my weakness.",
            "Mercy feels useless sometimes. It helps when you still see it.",
            "I will do what I must, but I do not want to lose myself.",
            "Then we survive, and we mourn what deserves mourning."
        }
    }
}

local function dialogueBankForTrait(def)
    if not def then return TRAIT_DIALOGUE_BANKS.fallback_negative end
    local key = def.category or CATEGORY_BY_TRAIT[tostring(def.id or "")]
    local bank = key and TRAIT_DIALOGUE_BANKS[key] or nil
    if bank then return bank, key end
    if def.tone == "positive" then return TRAIT_DIALOGUE_BANKS.fallback_positive, "fallback_positive" end
    return TRAIT_DIALOGUE_BANKS.fallback_negative, "fallback_negative"
end

local function lineFromBank(lines, variant)
    if type(lines) ~= "table" or #lines <= 0 then return "" end
    local idx = tonumber(variant) or 1
    while idx > #lines do idx = idx - #lines end
    if idx < 1 then idx = 1 end
    return lines[idx] or lines[1] or ""
end

local SMOKER_SPEAKER_LINES = {
    "I can tell the craving is needling at you. We can get through the next minute together.",
    "Your hands are searching for a cigarette again, {partner}. Take my hand instead for a second.",
    "I know quitting in the old world was hard. In this world, I am even prouder of you for trying.",
    "If the urge spikes, tell me before it turns into anger or panic.",
    "One craving does not own you. We will wait it out together.",
    "I am not judging the habit. I am loving the person fighting it.",
    "Every smoke-free stretch is still a victory, even if it feels tiny.",
    "Your lungs deserve mercy after everything else this world throws at them.",
    "We can find something for your hands to do until the urge passes.",
    "I am proud of every hour you do not let that craving make the choice for you."
}

local SMOKER_REPLY_LINES = {
    "It is louder than I want to admit.",
    "Stay close. That helps more than the cigarette would.",
    "I am trying not to snap at you when it gets bad.",
    "I want to be done needing it.",
    "One more minute. I can do one more minute.",
    "Thank you for seeing the fight instead of just the habit.",
    "I miss it, but I do not miss what it did to me.",
    "I can keep my hands busy. I just need a second.",
    "If I get sharp, remind me this is the craving talking.",
    "I want to come out of this freer than I went in."
}

local WEANED_LINES = {
    { speaker = "owner", text = "I think the worst of the cigarette cravings is finally behind me." },
    { speaker = "partner", text = "I have watched you fight for that every day. I am proud of you." },
    { speaker = "owner", text = "It still whispers sometimes, but it does not feel like it owns me anymore." },
    { speaker = "partner", text = "Then we keep protecting that peace, together." }
}

local function fillTemplate(template, def, partnerName)
    local line = tostring(template or "")
    line = line:gsub("{label}", tostring(def.label or def.id or "that trait"))
    line = line:gsub("{focus}", tostring(def.focus or "that part of you"))
    line = line:gsub("{detail}", tostring(def.detail or "I see it."))
    line = line:gsub("{partner}", tostring(partnerName or "you"))
    return line
end

local function registerAndPlayScene(pair, sceneId, lines, cooldownHours)
    if not (WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.registerScene and WolfBond.PairedDialogue.playScene) then
        return false, "missing_paired_dialogue"
    end
    WolfBond.PairedDialogue.registerScene(sceneId, {
        category = "trait_recognition",
        subcategory = "supportive_traits",
        severity = 1,
        source = "WolfBond_TraitRecognitionDialogue",
        cooldownMinutes = math.floor((tonumber(cooldownHours) or 0) * 60),
        ideaCooldownMinutes = math.floor((tonumber(cooldownHours) or 0) * 60),
        timingMode = "fixed",
        startDelayTicks = 45,
        lineSpacingTicks = 185,
        pauseAfter = 120,
        lines = lines
    })
    return WolfBond.PairedDialogue.playScene(sceneId, pair, { clearExisting = false, startDelayTicks = 45 })
end


local function relationshipStage(pair)
    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.GetStageFromPairRecord then
        local ok, s = pcall(function() return TDDUP.MoodArc.GetStageFromPairRecord(pair) end)
        if ok and s then return tostring(s) end
    end
    return tostring(pair and (pair.relationshipStage or pair.stage or pair.relationship) or "spouse")
end

local function relationshipRank(stage)
    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.StageRank then
        local ok, r = pcall(function() return TDDUP.MoodArc.StageRank(stage) end)
        if ok and tonumber(r) then return tonumber(r) end
    end
    if stage == "spouse" then return 7 end
    if stage == "lover" then return 6 end
    return 1
end

local function loverSafeMatureLine(text)
    text = tostring(text or "")
    text = text:gsub("We are married, not competing%.", "We're together in this, not competing.")
    text = text:gsub("we are married, not competing%.", "we're together in this, not competing.")
    text = text:gsub("the marriage kinder", "what we have kinder")
    text = text:gsub("the Marriage kinder", "what we have kinder")
    return text
end

local function lowerTierTraitLines(stage, def, ownerName)
    local label = tostring(def and def.label or "that side of you")
    local focus = tostring(def and def.focus or "how you handle things")
    if stage == "stranger" or stage == "survivor" then
        return "I've noticed your " .. label .. " side. It shows in " .. focus .. ".",
            "Yeah. It's part of how I get through things."
    elseif stage == "acquaintance" then
        return "I'm starting to notice how much your " .. label .. " side shapes " .. focus .. ".",
            "You pay attention. I appreciate that."
    elseif stage == "friend" then
        return "Your " .. label .. " side really shows in " .. focus .. ". It's good to have that around.",
            "Coming from you, that means something."
    elseif stage == "close_friend" then
        return "I know that " .. label .. " side of you now. I see what it costs, and what it gives you.",
            "You know me better than most people ever did."
    elseif stage == "romantic_interest" then
        return "That " .. label .. " side of you keeps catching my attention. Especially when I see " .. focus .. ".",
            "I've noticed you noticing."
    end
    return nil, nil
end

local function playTraitDialogue(pair, owner, partner, ownerRole, partnerRole, def)
    if not pair or not def then return false, "missing_trait_scene" end
    local ownerName = firstName(owner, "you")
    local stage = relationshipStage(pair)
    local rank = relationshipRank(stage)

    if rank < 6 then
        local speakerLine, replyLine = lowerTierTraitLines(stage, def, ownerName)
        if speakerLine and replyLine then
            local sceneId = "trait_recognition_tier_" .. safeId(stage) .. "_" .. safeId(def.id) .. "_" .. safeId(ownerRole)
            local lines = {
                { speaker = partnerRole, lineId = sceneId .. "_recognize", idea = "trait_recognition_tier_" .. tostring(stage), text = speakerLine },
                { speaker = ownerRole, lineId = sceneId .. "_reply", idea = "trait_recognition_tier_" .. tostring(stage) .. "_reply", text = replyLine }
            }
            return registerAndPlayScene(pair, sceneId, lines, 0)
        end
    end
    local speakerLine = nil
    local replyLine = nil
    local bankKey = "smoker"

    if def.id == "Smoker" and WolfBond.Config.traitRecognitionSmokerNeedsDialogueEnabled == true then
        local variant = randomInt(math.max(#SMOKER_SPEAKER_LINES, #SMOKER_REPLY_LINES)) + 1
        speakerLine = fillTemplate(lineFromBank(SMOKER_SPEAKER_LINES, variant), def, ownerName)
        replyLine = fillTemplate(lineFromBank(SMOKER_REPLY_LINES, variant), def, ownerName)
        if stage == "lover" then
            speakerLine = loverSafeMatureLine(speakerLine)
            replyLine = loverSafeMatureLine(replyLine)
        end
        local sceneId = "trait_recognition_" .. safeId(def.id) .. "_" .. safeId(ownerRole) .. "_v" .. tostring(variant)
        local lines = {
            { speaker = partnerRole, lineId = sceneId .. "_recognize", idea = "trait_recognition_" .. tostring(def.id) .. "_recognize", text = speakerLine },
            { speaker = ownerRole, lineId = sceneId .. "_reply", idea = "trait_recognition_" .. tostring(def.id) .. "_reply", text = replyLine }
        }
        return registerAndPlayScene(pair, sceneId, lines, 0)
    end

    local bank = nil
    bank, bankKey = dialogueBankForTrait(def)
    local maxVariants = 10
    if bank then maxVariants = math.max(#(bank.speaker or {}), #(bank.reply or {}), 1) end
    local variant = randomInt(maxVariants) + 1
    speakerLine = fillTemplate(lineFromBank(bank and bank.speaker or nil, variant), def, ownerName)
    replyLine = fillTemplate(lineFromBank(bank and bank.reply or nil, variant), def, ownerName)
    if stage == "lover" then
        speakerLine = loverSafeMatureLine(speakerLine)
        replyLine = loverSafeMatureLine(replyLine)
    end

    local sceneId = "trait_recognition_" .. safeId(bankKey) .. "_" .. safeId(def.id) .. "_" .. safeId(ownerRole) .. "_v" .. tostring(variant)
    local lines = {
        { speaker = partnerRole, lineId = sceneId .. "_recognize", idea = "trait_recognition_" .. tostring(bankKey) .. "_" .. tostring(def.id) .. "_recognize", text = speakerLine },
        { speaker = ownerRole, lineId = sceneId .. "_reply", idea = "trait_recognition_" .. tostring(bankKey) .. "_" .. tostring(def.id) .. "_reply", text = replyLine }
    }
    return registerAndPlayScene(pair, sceneId, lines, 0)
end

local function inventoryItemText(item)
    local s = tostring(item or "")
    if item then
        if item.getFullType then local ok, v = pcall(function() return item:getFullType() end); if ok and v then s = s .. " " .. tostring(v) end end
        if item.getType then local ok, v = pcall(function() return item:getType() end); if ok and v then s = s .. " " .. tostring(v) end end
        if item.getDisplayName then local ok, v = pcall(function() return item:getDisplayName() end); if ok and v then s = s .. " " .. tostring(v) end end
        if item.getName then local ok, v = pcall(function() return item:getName() end); if ok and v then s = s .. " " .. tostring(v) end end
    end
    return string.lower(s)
end

local function countSmokeItems(character)
    if not character or not character.getInventory then return 0 end
    local inv = nil
    local ok = pcall(function() inv = character:getInventory() end)
    if not ok or not inv or not inv.getItems then return 0 end
    local items = nil
    ok = pcall(function() items = inv:getItems() end)
    if not ok or not items or not items.size then return 0 end
    local count = 0
    for i = 0, items:size() - 1 do
        local item = nil
        pcall(function() item = items:get(i) end)
        local text = inventoryItemText(item)
        if string.find(text, "cigarette", 1, true)
            or string.find(text, "cigar", 1, true)
            or string.find(text, "tobacco", 1, true)
            or string.find(text, "smokes", 1, true) then
            count = count + 1
        end
    end
    return count
end

local function tryRemoveTraitList(list, traitId)
    if not list then return false end
    local changed = false
    local methods = { "remove", "Remove", "removeTrait", "RemoveTrait", "removeAll", "RemoveAll" }
    for i = 1, #methods do
        local m = methods[i]
        if type(list[m]) == "function" then
            local ok = pcall(function() list[m](list, traitId) end)
            if ok then changed = true end
        end
    end
    return changed
end

local function tryRemoveTrait(character, traitId)
    if not character then return false end
    -- Soft wean only: do not mutate B42 CharacterTraits from Lua. This avoids hard gameplay penalties
    -- and avoids Java overload errors from passing strings where CharacterTrait objects are required.
    markSoftRemoved(character, traitId)
    return true
end

local function playWeanedDialogue(pair, ownerRole, partnerRole)
    local sceneId = "trait_recognition_smoker_weaned_" .. safeId(ownerRole) .. "_" .. tostring(math.floor(nowHours() * 100))
    local lines = {}
    for i = 1, #WEANED_LINES do
        local role = WEANED_LINES[i].speaker == "owner" and ownerRole or partnerRole
        lines[#lines + 1] = {
            speaker = role,
            lineId = sceneId .. "_line_" .. tostring(i),
            idea = "smoker_weaned_line_" .. tostring(i),
            text = WEANED_LINES[i].text
        }
    end
    return registerAndPlayScene(pair, sceneId, lines, 0)
end

local function processSpouseSmokerWean(pair, spouse, spouseRole, playerRole)
    if WolfBond.Config.traitRecognitionSmokerWeanEnabled ~= true then return false, "disabled" end
    if not spouse or not hasTrait(spouse, "Smoker") then return false, "not_smoker" end

    local key = characterKey(spouse)
    local store = getStore()
    store.smoker[key] = store.smoker[key] or {}
    local st = store.smoker[key]
    local now = nowHours()
    local count = countSmokeItems(spouse)
    local lastCount = tonumber(st.lastSmokeItemCount)

    -- Soft immersion rule: the smoke-free clock only runs while spouse has no tobacco/smoking items.
    -- A new or shrinking tobacco count resets the clock as a best-effort sign that smoking access resumed.
    if count > 0 or (lastCount and count < lastCount) then
        st.smokeFreeStartAt = nil
        st.lastResetAt = now
        st.lastSmokeItemCount = count
        transmitStore()
        return false, "smoking_items_present"
    end

    st.lastSmokeItemCount = count
    if not st.smokeFreeStartAt then
        st.smokeFreeStartAt = now
        transmitStore()
        return false, "smoke_free_started"
    end

    local days = math.max(0, (now - tonumber(st.smokeFreeStartAt)) / 24.0)
    if days >= (tonumber(WolfBond.Config.traitRecognitionSmokerWeanDays) or 21) then
        st.weanedAt = now
        st.weanedDays = days
        tryRemoveTrait(spouse, "Smoker")
        transmitStore()
        playWeanedDialogue(pair, spouseRole, playerRole)
        return true, "weaned"
    end

    transmitStore()
    return false, "smoke_free_days=" .. tostring(math.floor(days * 10) / 10)
end

local function buildCandidates(pair, player, spouse, playerRole, spouseRole)
    local candidates = {}
    local playerTraits = traitListFor(player)
    local spouseTraits = traitListFor(spouse)

    for i = 1, #playerTraits do
        candidates[#candidates + 1] = { owner = player, partner = spouse, ownerRole = playerRole, partnerRole = spouseRole, def = playerTraits[i] }
    end
    for i = 1, #spouseTraits do
        candidates[#candidates + 1] = { owner = spouse, partner = player, ownerRole = spouseRole, partnerRole = playerRole, def = spouseTraits[i] }
    end
    return candidates
end

local function pickEligibleCandidate(pair, candidates, store)
    if type(candidates) ~= "table" or #candidates == 0 then return nil, "no_traits" end
    local now = nowHours()
    local traitCd = tonumber(WolfBond.Config.traitRecognitionTraitCooldownHours) or 72
    local eligible = {}
    for i = 1, #candidates do
        local c = candidates[i]
        local key = traitCooldownKey(pair, c.ownerRole, c.def and c.def.id)
        local last = tonumber(store.lastTraitAt[key]) or -999999
        if (now - last) >= traitCd then
            eligible[#eligible + 1] = c
        end
    end
    if #eligible == 0 then return nil, "trait_cooldown" end

    -- Smoker support is weighted a little higher because cravings are a visible spouse/mood concern.
    local weighted = {}
    for i = 1, #eligible do
        weighted[#weighted + 1] = eligible[i]
        if eligible[i].def and eligible[i].def.id == "Smoker" then
            weighted[#weighted + 1] = eligible[i]
            weighted[#weighted + 1] = eligible[i]
        end
    end
    return weighted[randomInt(#weighted) + 1], "ok"
end

function TR.evaluateAndMaybePlay(force)
    force = force == true
    if WolfBond.Config.traitRecognitionDialogueEnabled ~= true and force ~= true then return false, "disabled" end

    local pair, player, spouse, playerRole, spouseRole, reason = getPairActors()
    if reason ~= "ok" then return false, reason end

    local safeOk, safeReason = safeForDialogue(player, spouse)
    if safeOk ~= true and force ~= true then return false, safeReason end

    local weaned, weanReason = processSpouseSmokerWean(pair, spouse, spouseRole, playerRole)
    if weaned == true then
        local store = getStore()
        store.lastGlobalAt = nowHours()
        store.lastStatus.lastFired = "spouse/Smoker/weaned"
        transmitStore()
        return true, weanReason or "weaned"
    end

    local store = getStore()
    local now = nowHours()
    local globalCd = tonumber(WolfBond.Config.traitRecognitionGlobalCooldownHours) or 6
    if force ~= true and (now - (tonumber(store.lastGlobalAt) or -999999)) < globalCd then
        return false, "global_cooldown"
    end

    if force ~= true and percentRoll(tonumber(WolfBond.Config.traitRecognitionChancePercent) or 45) ~= true then
        return false, "chance_skip"
    end

    local candidates = buildCandidates(pair, player, spouse, playerRole, spouseRole)
    local c, pickReason = pickEligibleCandidate(pair, candidates, store)
    store.lastStatus.lastEvalAt = now
    store.lastStatus.candidateCount = #(candidates or {})
    store.lastStatus.pickReason = tostring(pickReason)
    if not c then transmitStore(); return false, pickReason end

    local ok, playReason = playTraitDialogue(pair, c.owner, c.partner, c.ownerRole, c.partnerRole, c.def)
    if ok == true then
        store.lastGlobalAt = now
        store.lastTraitAt[traitCooldownKey(pair, c.ownerRole, c.def.id)] = now
        store.lastStatus.lastFired = tostring(c.ownerRole) .. "/" .. tostring(c.def.id)
        transmitStore()
        if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.GameplayBridge
            and TDDUP.MoodArc.GameplayBridge.OnTraitTalk then
            pcall(function() TDDUP.MoodArc.GameplayBridge.OnTraitTalk(c.owner, c.partner, c.def) end)
        end
        return true, "fired"
    end

    store.lastStatus.lastFailed = tostring(c.def and c.def.id) .. ":" .. tostring(playReason)
    transmitStore()
    return false, playReason
end

function TR.onScheduledCheck()
    TR.applyEnabledSetting()
    if WolfBond.Config.traitRecognitionDialogueEnabled ~= true then return end
    if TR.disabledAfterError == true then return end

    local okCall, ok, reason = pcall(TR.evaluateAndMaybePlay, false)
    if okCall ~= true then
        TR.lastError = tostring(ok)
        TR.errorCount = (tonumber(TR.errorCount) or 0) + 1
        if TR.errorCount >= 3 then
            TR.disabledAfterError = true
            print("[WolfBondTraitRecognitionDialogue] disabled after repeated unexpected errors: " .. tostring(ok))
        end
        return
    end
    TR.errorCount = 0
    log("scheduled evaluate result=" .. tostring(ok) .. " reason=" .. tostring(reason))
end

function TR.printStatus()
    local pair, player, spouse, playerRole, spouseRole, reason = getPairActors()
    local store = getStore()
    print("===== WolfBond Trait Recognition Dialogue =====")
    print("version=" .. tostring(TR.version))
    print("enabled=" .. tostring(TR.isEnabled()) .. " sandboxOrModOption=true")
    print("pairReason=" .. tostring(reason) .. " playerRole=" .. tostring(playerRole) .. " spouseRole=" .. tostring(spouseRole))
    print("player=" .. tostring(displayName(player, "Player")) .. " partner=" .. tostring(displayName(spouse, "Partner")))
    print("playerTraits=" .. tostring(#traitListFor(player)) .. " spouseTraits=" .. tostring(#traitListFor(spouse)))
    print("lastFired=" .. tostring(store.lastStatus and store.lastStatus.lastFired))
    print("lastFailed=" .. tostring(store.lastStatus and store.lastStatus.lastFailed))
    print("smokerWeanEnabled=" .. tostring(WolfBond.Config.traitRecognitionSmokerWeanEnabled) .. " days=" .. tostring(WolfBond.Config.traitRecognitionSmokerWeanDays))
    print("===== End Trait Recognition Dialogue =====")
end

if WolfBond.ChatterFramework and WolfBond.ChatterFramework.registerCategory then
    WolfBond.ChatterFramework.registerCategory("trait_recognition", {
        description = "supportive/appreciative B42 trait recognition, partner mood awareness, and soft smoker weaning"
    })
end

if Events and Events.OnGameBoot then Events.OnGameBoot.Add(function() TR.registerModOptions(); TR.applyEnabledSetting() end) end
if Events and Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function() TR.registerModOptions(); TR.applyEnabledSetting() end) end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() TR.registerModOptions(); TR.applyEnabledSetting() end) end

if Events and Events.OnTick then
    pcall(function() Events.OnTick.Remove(TR.onTick) end)
    pcall(function() Events.OnTick.Remove(traitOptionsPoll) end)
    
    
    TR.tickRegistered = true
end

print("[WolfBondTraitRecognitionDialogue] loaded " .. tostring(TR.version) .. " traits=" .. tostring(#TRAITS) .. " categoryBanks=25 variantsPerTrait=10 smokerWean=soft legacyCleanup=true mapSourceGuard=true traitToggle=" .. tostring(TR.isEnabled()))
