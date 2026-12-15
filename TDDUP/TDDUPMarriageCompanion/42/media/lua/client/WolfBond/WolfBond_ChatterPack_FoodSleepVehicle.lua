-- polished: load banner removed

WolfBond = WolfBond or {}
WolfBond.ChatterPackFoodSleepVehicle = WolfBond.ChatterPackFoodSleepVehicle or {
    loaded = true,
    version = "v25e2-food-sleep-vehicle-dialogue-pack-dialogue01",
    registeredScenes = {},
    registeredSets = {}
}
WolfBond.ChatterPackFoodSleepVehicle.loaded = true
WolfBond.ChatterPackFoodSleepVehicle.version = "v25e2-food-sleep-vehicle-dialogue-pack-dialogue01"
WolfBond.ChatterPackFoodSleepVehicle.registeredScenes = WolfBond.ChatterPackFoodSleepVehicle.registeredScenes or {}
WolfBond.ChatterPackFoodSleepVehicle.registeredSets = WolfBond.ChatterPackFoodSleepVehicle.registeredSets or {}

WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.chatterPackFoodSleepVehicleEnabled = WolfBond.Config.chatterPackFoodSleepVehicleEnabled ~= false
WolfBond.Config.chatterPackFoodSleepVehicleContext = WolfBond.Config.chatterPackFoodSleepVehicleContext ~= false
WolfBond.Config.chatterPackFoodSleepVehicleDebug = WolfBond.Config.chatterPackFoodSleepVehicleDebug == true

require "WolfBond/WolfBond_ChatterFramework"

local Pack = WolfBond.ChatterPackFoodSleepVehicle

local function log(msg)
    if WolfBond.Config.chatterPackFoodSleepVehicleDebug == true then
        print("WolfBond_ChatterPack_FoodSleepVehicle: " .. tostring(msg))
    end
end

local function safeId(value)
    local s = tostring(value or "unknown")
    s = s:gsub("[^%w_]+", "_")
    s = s:gsub("_+", "_")
    s = s:gsub("^_+", "")
    s = s:gsub("_+$", "")
    return string.lower(s)
end

local function registerPairSet(def)
    if WolfBond.Config.chatterPackFoodSleepVehicleEnabled ~= true then return 0 end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.registerScene then
        print("WolfBond_ChatterPack_FoodSleepVehicle: failed to register set reason=missing_chatter_framework")
        return 0
    end

    def = def or {}
    local category = tostring(def.category or "debug")
    local subcategory = tostring(def.subcategory or "general")
    local severity = tonumber(def.severity) or 1
    local initials = def.initials or {}
    local replies = def.replies or {}
    local orientations = {}

    if def.mirror == false then
        orientations = { "AB" }
    else
        orientations = { "AB", "BA" }
    end

    local count = 0
    for i = 1, #initials do
        for j = 1, #replies do
            for o = 1, #orientations do
                local orient = orientations[o]
                local startRole = orient == "BA" and "spouseB" or "spouseA"
                local replyRole = orient == "BA" and "spouseA" or "spouseB"
                local sceneId = "pack_" .. safeId(category) .. "_" .. safeId(subcategory)
                    .. "_" .. tostring(i) .. "_" .. tostring(j) .. "_" .. string.lower(orient)

                local ok, reason = WolfBond.ChatterFramework.registerScene(sceneId, {
                    category = category,
                    subcategory = subcategory,
                    severity = severity,
                    source = "WolfBond_ChatterPack_FoodSleepVehicle",
                    pack = "food_sleep_vehicle",
                    addressTone = def.addressTone,
                    speakerPattern = def.speakerPattern or "either_spouse",
                    cooldownMinutes = tonumber(def.cooldownMinutes) or 240,
                    ideaCooldownMinutes = tonumber(def.ideaCooldownMinutes) or tonumber(def.cooldownMinutes) or 240,
                    timingMode = "fixed",
                    startDelayTicks = tonumber(def.startDelayTicks) or 45,
                    lineSpacingTicks = tonumber(def.lineSpacingTicks) or 185,
                    pauseAfter = tonumber(def.pauseAfter) or 110,
                    adultPartnerOnly = def.adultPartnerOnly == true,
                    familyCareAllowed = def.familyCareAllowed == true,
                    neverIntimacy = def.neverIntimacy == true,
                    nonExplicit = def.nonExplicit == true,
                    lines = {
                        {
                            speaker = startRole,
                            lineId = sceneId .. "_initial",
                            idea = category .. "_" .. subcategory .. "_initial",
                            text = tostring(initials[i] or "")
                        },
                        {
                            speaker = replyRole,
                            lineId = sceneId .. "_reply",
                            idea = category .. "_" .. subcategory .. "_reply",
                            text = tostring(replies[j] or "")
                        }
                    }
                })

                if ok == true then
                    count = count + 1
                    Pack.registeredScenes[#Pack.registeredScenes + 1] = sceneId
                else
                    print("WolfBond_ChatterPack_FoodSleepVehicle: registerScene failed scene=" .. tostring(sceneId) .. " reason=" .. tostring(reason))
                end
            end
        end
    end

    Pack.registeredSets[#Pack.registeredSets + 1] = {
        category = category,
        subcategory = subcategory,
        severity = severity,
        scenes = count
    }
    log("registered set category=" .. category .. " subcategory=" .. subcategory .. " severity=" .. tostring(severity) .. " scenes=" .. tostring(count))
    return count
end

local dialogueSets = {
    {
        category = "food_meals",
        subcategory = "hot_food_near_each_other",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "either_spouse",
        menuLabel = "Food: Hot Food Together",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Hot food. I could cry.",
            "Okay, this actually smells good.",
            "Sit with me, {partner_soft}. I want five normal minutes.",
            "Whatever happened out there, dinner gets five peaceful minutes.",
            "I managed to make something that isn't eaten cold out of a tin.",
            "The steam alone is making this room feel civilized.",
        },
        replies = {
            "Eat, {partner}. I made room for you.",
            "Yeah, sit with me a minute.",
            "Food and you. That's most of my morale.",
            "Set a plate down. I'll take the watch after we eat.",
            "If you cooked it, I'm at least giving it a fair hearing.",
            "That's a proper reason to stop working for a minute.",
        }
    },
    {
        category = "food_meals",
        subcategory = "coffee_tea_warm_drink",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "either_spouse",
        menuLabel = "Food: Coffee / Tea",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Coffee still counts as hope, right?",
            "Warm drink. Small miracle.",
            "I needed this. Come be near me while I drink it.",
            "I swear this cup is doing half the work of keeping me sane.",
            "If the kettle's on, I'm officially off duty for a minute.",
            "Smell that? Almost makes this kitchen feel normal.",
        },
        replies = {
            "Absolutely counts.",
            "Drink it before I steal it, {partner_teasing}.",
            "Then drink it near me.",
            "Take the first sip before you start another project.",
            "I can spare five minutes for a hot drink with you.",
            "You made enough for two? That's excellent planning.",
        }
    },
    {
        category = "food_meals",
        subcategory = "bad_stale_food",
        severity = 2,
        addressTone = "survival_need",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "either_spouse",
        menuLabel = "Food: Bad / Stale Food",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "This tastes like regret.",
            "I don't know if this is food anymore.",
            "{partner}, if I die, blame this can.",
            "That aftertaste is making some very specific threats.",
            "Do we have anything that wasn't stored during the last century?",
            "I'm not sure this meal passed inspection by the living.",
        },
        replies = {
            "Take small bites, dramatic.",
            "If it smells wrong, don't.",
            "Noted. Death by beans.",
            "Then leave it. We can find something safer.",
            "I refuse to let questionable beans be the end of us.",
            "Check the next tin before opening it, please.",
        }
    },
    {
        category = "food_meals",
        subcategory = "cooking_for_partner",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 1440,
        ideaCooldownMinutes = 1440,
        speakerPattern = "cook_starts",
        menuLabel = "Food: Cooking for Partner",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Made you something, {partner_affectionate}. Come here.",
            "Don't get too excited, but I cooked.",
            "It's hot, edible, and specifically yours.",
            "I saved you the good portion. Don't make a speech about it.",
            "Come taste this before I decide it needs another hour.",
            "You looked like you needed a meal, so I made one.",
        },
        replies = {
            "You cooked? I love you, {partner_affectionate}.",
            "You made it for me. That makes it fancy.",
            "Bring it here. I'm hungry and impressed.",
            "You noticed I hadn't eaten. Thank you.",
            "That smells promising. What did you put in it?",
            "I'll get the dishes; you already did the hard part.",
        }
    },
    {
        category = "sleep_rest",
        subcategory = "sleeping_same_time",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 1440,
        ideaCooldownMinutes = 1440,
        speakerPattern = "either_spouse",
        menuLabel = "Sleep: Same Time",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Come cuddle me.",
            "You're warm. Stay.",
            "Don't move. I like you right there.",
            "The doors are checked. Can we call it a night now?",
            "I've had enough of being brave today. Bed?",
            "Come lie down; neither of us needs another midnight chore.",
        },
        replies = {
            "Obviously.",
            "This part. You. Best part.",
            "Yeah. I'd pick this spot every time.",
            "I'll take the side nearest the door. Habit.",
            "Five minutes and I'll be asleep against your shoulder.",
            "Agreed. We earned an uneventful night.",
        }
    },
    {
        category = "sleep_rest",
        subcategory = "waking_near_each_other",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 1440,
        ideaCooldownMinutes = 1440,
        speakerPattern = "either_spouse",
        menuLabel = "Sleep: Waking Near Each Other",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "There you are.",
            "First thing I saw was you. Good start.",
            "I like getting you before the world does.",
            "You're awake. Did you sleep any better this time?",
            "Morning. The roof's still over us, so there's that.",
            "I had a whole plan for today until I saw you still sleeping.",
        },
        replies = {
            "Morning, gorgeous.",
            "Where else would I be?",
            "Good. I like being your first problem.",
            "A little better. How about you?",
            "The roof and the company both passed inspection.",
            "Then give me one more minute before the plan starts.",
        }
    },
    {
        category = "sleep_rest",
        subcategory = "bad_sleep_nightmare",
        severity = 2,
        addressTone = "comfort_private",
        cooldownMinutes = 1440,
        ideaCooldownMinutes = 1440,
        speakerPattern = "distressed_spouse_starts",
        menuLabel = "Sleep: Bad Dream",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Bad dream.",
            "I woke up and couldn't find you for a second.",
            "My brain can knock that shit off.",
            "That felt real enough to leave me shaking.",
            "I know it was a dream. My heart hasn't caught up.",
            "I'm awake, but I need a second before talking about it.",
        },
        replies = {
            "I'm here.",
            "I'm here. Feel me? I'm here.",
            "Come here. You don't have to say anything.",
            "Look at me. We're right here in the room.",
            "You can tell me, or we can just sit until it passes.",
            "I'll check the door if it helps. You stay put.",
        }
    },
    {
        category = "sleep_rest",
        subcategory = "sleeping_somewhere_bad",
        severity = 2,
        addressTone = "comfort_private",
        cooldownMinutes = 1440,
        ideaCooldownMinutes = 1440,
        speakerPattern = "either_spouse",
        menuLabel = "Sleep: Bad Sleeping Spot",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "This is not a bed.",
            "Tomorrow my spine is filing for divorce.",
            "Tell me we've slept somewhere worse.",
            "Which part of the floor is supposed to be the pillow?",
            "I can feel every board through this blanket.",
            "We need to put a real mattress on tomorrow's list.",
        },
        replies = {
            "Barely.",
            "Come here. You make bad beds less bad.",
            "Tomorrow we find somewhere better.",
            "I'll trade you the slightly less terrible corner.",
            "You take the blanket; I'm not cold yet.",
            "Agreed. Our backs have made a formal complaint.",
        }
    },
    {
        category = "vehicle_travel",
        subcategory = "both_in_vehicle_quiet_drive",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 480,
        ideaCooldownMinutes = 480,
        speakerPattern = "either_spouse",
        menuLabel = "Vehicle: Quiet Drive",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "This almost feels like one of our old drives.",
            "Eyes on the road. I like your face attached.",
            "Kinda waiting for one of us to start singing.",
            "I'd forgotten how nice a road can sound without a crowd on it.",
            "Tell me when you spot a turn worth taking.",
            "For a minute there, I almost forgot why we're driving.",
        },
        replies = {
            "Give it a minute. We can fake normal.",
            "You drive. I'll judge your music choices.",
            "Quiet's fine. I still know you're here.",
            "I'm watching the shoulders. You keep us straight.",
            "There's an old song trying to come back to me.",
            "Enjoy the quiet. I'll handle the map.",
        }
    },
    {
        category = "vehicle_travel",
        subcategory = "car_fails_to_start",
        severity = 3,
        addressTone = "combat_warning",
        cooldownMinutes = 60,
        ideaCooldownMinutes = 60,
        speakerPattern = "driver_starts",
        menuLabel = "Vehicle: Fails to Start",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Come on, come on...",
            "No, no, no, start.",
            "The car's not turning over, {partner}.",
            "That sounded expensive. Try it one more time?",
            "Battery, fuel, or starter. Pick your favorite problem.",
            "I do not like how silent the engine just went.",
        },
        replies = {
            "Try again.",
            "Don't flood it.",
            "If it won't start, we move.",
            "Give it a moment before trying the ignition again.",
            "Pop the hood when it's safe; we'll look.",
            "No argument. We need another way out if it stays dead.",
        }
    },
    {
        category = "vehicle_travel",
        subcategory = "low_fuel",
        severity = 2,
        addressTone = "survival_need",
        cooldownMinutes = 480,
        ideaCooldownMinutes = 480,
        speakerPattern = "either_spouse",
        menuLabel = "Vehicle: Low Fuel",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Fuel's getting low.",
            "{partner}, we need gas soon.",
            "Needle's making me nervous.",
            "We're running on fumes and optimism now.",
            "I'd rather stop for gas than stop in the middle of the road.",
            "The fuel gauge has started insulting our planning.",
        },
        replies = {
            "Gas station if we see one.",
            "Then we don't waste this trip.",
            "Yeah. Eyes open for cans too.",
            "I'll mark the next station if we pass one.",
            "Then let's avoid idling and take the shortest route.",
            "Check the trunk for a spare can at the next stop.",
        }
    },
    {
        category = "vehicle_travel",
        subcategory = "crash_near_crash",
        severity = 3,
        addressTone = "combat_urgent",
        cooldownMinutes = 60,
        ideaCooldownMinutes = 60,
        speakerPattern = "either_spouse",
        menuLabel = "Vehicle: Crash / Near Crash",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Jesus, {partner}!",
            "Watch it!",
            "That was too close.",
            "Was that the road or did we just hit something?",
            "Okay. Everybody breathing? Good.",
            "That was a lot closer than I ever want again.",
        },
        replies = {
            "I saw it, I saw it.",
            "You okay?",
            "Yeah. Slowing down.",
            "Pull over when it's clear. We should check the tires.",
            "I'm fine. Tell me you're not hurt.",
            "Taking it slow now. That was enough excitement.",
        }
    },
    {
        category = "vehicle_travel",
        subcategory = "road_blocked_detour",
        severity = 2,
        addressTone = "combat_warning",
        cooldownMinutes = 60,
        ideaCooldownMinutes = 60,
        speakerPattern = "either_spouse",
        menuLabel = "Vehicle: Road Blocked",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Road's blocked.",
            "That's not passable, {partner}.",
            "We're not getting through that way.",
            "Well, the road has made its opinion known.",
            "There's no sensible way to squeeze through that wreck.",
            "We need a route that doesn't turn us into a barricade.",
        },
        replies = {
            "Then we turn around.",
            "Look for a side street.",
            "Fine. Detour before we get boxed in.",
            "Reverse carefully; I'll watch behind us.",
            "Let me check the map for another crossing.",
            "We're not gambling the car on that gap.",
        }
    }
}

function Pack.registerAll()
    Pack.registeredScenes = {}
    Pack.registeredSets = {}

    local total = 0
    for i = 1, #dialogueSets do
        total = total + registerPairSet(dialogueSets[i])
    end

    print("WolfBond_ChatterPack_FoodSleepVehicle: registered sets=" .. tostring(#dialogueSets) .. " scenes=" .. tostring(total))
    return total
end

function Pack.play(category, subcategory, severity)
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.playByCategory then
        print("WolfBond_ChatterPack_FoodSleepVehicle: play failed reason=missing_chatter_framework")
        return false, "missing_chatter_framework"
    end
    return WolfBond.ChatterFramework.playByCategory(category, subcategory, severity, {
        clearExisting = true,
        ignoreIdeaCooldown = true,
        startDelayTicks = 35
    })
end

function Pack.playIndex(idx)
    local def = dialogueSets[tonumber(idx or 0)]
    if not def then
        print("WolfBond_ChatterPack_FoodSleepVehicle: playIndex failed reason=bad_index idx=" .. tostring(idx))
        return false, "bad_index"
    end
    return Pack.play(def.category, def.subcategory, def.severity)
end

function Pack.playAll()
    if WolfBond.PairedDialogue and WolfBond.PairedDialogue.clearQueue then
        WolfBond.PairedDialogue.clearQueue()
    end
    local count = 0
    for i = 1, #dialogueSets do
        local ok = Pack.playIndex(i)
        if ok == true then count = count + 1 end
    end
    print("WolfBond_ChatterPack_FoodSleepVehicle: queued all tests count=" .. tostring(count))
    return count
end

function Pack.printPack()
    print("===== WolfBond_ChatterPack_FoodSleepVehicle =====")
    print("version=" .. tostring(Pack.version))
    print("registeredScenes=" .. tostring(#(Pack.registeredScenes or {})))
    for i = 1, #(Pack.registeredSets or {}) do
        local set = Pack.registeredSets[i]
        print("set category=" .. tostring(set.category)
            .. " subcategory=" .. tostring(set.subcategory)
            .. " severity=" .. tostring(set.severity)
            .. " scenes=" .. tostring(set.scenes))
    end
    print("===== End WolfBond_ChatterPack_FoodSleepVehicle =====")
end

function Pack.onFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if WolfBond.Config.chatterPackFoodSleepVehicleContext ~= true then return end
    if not context or not context.addOption then return end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.getActivePair or not WolfBond.ChatterFramework.getActivePair() then return end

    local root = context:addOption("Dialogue Debug: Food + Sleep + Vehicle", nil, nil)
    if root and ISContextMenu and ISContextMenu.getNew and context.addSubMenu then
        local sub = ISContextMenu:getNew(context)
        context:addSubMenu(root, sub)
        for i = 1, #dialogueSets do
            local idx = i
            local def = dialogueSets[i]
            sub:addOption(tostring(def.menuLabel or (def.category .. ": " .. def.subcategory)), nil, function() Pack.playIndex(idx) end)
        end
        sub:addOption("Run ALL Tests in This Pack", nil, function() Pack.playAll() end)
        sub:addOption("Print This Pack", nil, function() Pack.printPack() end)
    else
        context:addOption("Dialogue Debug: Food + Sleep + Vehicle: Run All", nil, function() Pack.playAll() end)
    end
end

Pack.registerAll()

if Events and Events.OnFillWorldObjectContextMenu and not Pack.contextRegistered then
    -- polished: debug/test context menu registration removed
    Pack.contextRegistered = true
end
