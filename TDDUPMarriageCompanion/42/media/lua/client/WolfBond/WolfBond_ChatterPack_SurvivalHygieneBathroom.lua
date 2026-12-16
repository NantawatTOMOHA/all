-- polished: load banner removed

WolfBond = WolfBond or {}
WolfBond.ChatterPackSurvivalHygieneBathroom = WolfBond.ChatterPackSurvivalHygieneBathroom or {
    loaded = true,
    version = "v25d2-survival-hygiene-bathroom-dialogue-pack-dialogue01",
    registeredScenes = {},
    registeredSets = {}
}
WolfBond.ChatterPackSurvivalHygieneBathroom.loaded = true
WolfBond.ChatterPackSurvivalHygieneBathroom.version = "v25d2-survival-hygiene-bathroom-dialogue-pack-dialogue01"
WolfBond.ChatterPackSurvivalHygieneBathroom.registeredScenes = WolfBond.ChatterPackSurvivalHygieneBathroom.registeredScenes or {}
WolfBond.ChatterPackSurvivalHygieneBathroom.registeredSets = WolfBond.ChatterPackSurvivalHygieneBathroom.registeredSets or {}

WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.chatterPackSurvivalHygieneBathroomEnabled = WolfBond.Config.chatterPackSurvivalHygieneBathroomEnabled ~= false
WolfBond.Config.chatterPackSurvivalHygieneBathroomContext = WolfBond.Config.chatterPackSurvivalHygieneBathroomContext ~= false
WolfBond.Config.chatterPackSurvivalHygieneBathroomDebug = WolfBond.Config.chatterPackSurvivalHygieneBathroomDebug == true

require "WolfBond/WolfBond_ChatterFramework"

local Pack = WolfBond.ChatterPackSurvivalHygieneBathroom

local function log(msg)
    if WolfBond.Config.chatterPackSurvivalHygieneBathroomDebug == true then
        print("WolfBond_ChatterPack_SurvivalHygieneBathroom: " .. tostring(msg))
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
    if WolfBond.Config.chatterPackSurvivalHygieneBathroomEnabled ~= true then return 0 end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.registerScene then
        print("WolfBond_ChatterPack_SurvivalHygieneBathroom: failed to register set reason=missing_chatter_framework")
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
                    source = "WolfBond_ChatterPack_SurvivalHygieneBathroom",
                    pack = "survival_hygiene_bathroom",
                    addressTone = def.addressTone,
                    speakerPattern = def.speakerPattern or "either_spouse",
                    cooldownMinutes = tonumber(def.cooldownMinutes) or 45,
                    ideaCooldownMinutes = tonumber(def.ideaCooldownMinutes) or tonumber(def.cooldownMinutes) or 45,
                    timingMode = "fixed",
                    startDelayTicks = tonumber(def.startDelayTicks) or 45,
                    lineSpacingTicks = tonumber(def.lineSpacingTicks) or 185,
                    pauseAfter = tonumber(def.pauseAfter) or 110,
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
                    print("WolfBond_ChatterPack_SurvivalHygieneBathroom: registerScene failed scene=" .. tostring(sceneId) .. " reason=" .. tostring(reason))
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
        category = "survival_need",
        subcategory = "hunger_food_low",
        severity = 2,
        addressTone = "survival_need",
        cooldownMinutes = 60,
        ideaCooldownMinutes = 60,
        speakerPattern = "either_spouse",
        initials = {
            "I'm starting to get kinda hungry.",
            "I want a snack.",
            "I could eat.",
            "My stomach has been negotiating with me for an hour.",
            "Did we put anything aside for lunch?",
            "I'm losing focus. Time to find something edible."
        },
        replies = {
            "Eat something before you get mean.",
            "Go eat, {partner_soft}. I like you functional.",
            "Come on. We'll find you something.",
            "There's a little food left in the cupboard.",
            "Let's eat before we make foolish decisions on empty stomachs.",
            "You pick what we have; I'll get it ready."
        }
    },
    {
        category = "survival_need",
        subcategory = "thirst_water_low",
        severity = 2,
        addressTone = "survival_need",
        cooldownMinutes = 60,
        ideaCooldownMinutes = 60,
        speakerPattern = "either_spouse",
        initials = {
            "Lips are sticking together.",
            "My eyes are burning.",
            "I'm starting to get a headache.",
            "I've gone too long without a drink.",
            "That walk took more out of me than I expected.",
            "Can we stop at the next clean water source?"
        },
        replies = {
            "Hey. Drink something. Your face is doing the thing.",
            "Water first, {partner}. Then you can pretend you're fine.",
            "Come on, thirsty. Water.",
            "We should fill both bottles while we're at it.",
            "Here, take a drink before we keep moving.",
            "Good catch. I was forgetting water too."
        }
    },
    {
        category = "survival_need",
        subcategory = "fatigue_sleep_need",
        severity = 2,
        addressTone = "survival_need",
        cooldownMinutes = 90,
        ideaCooldownMinutes = 90,
        speakerPattern = "either_spouse",
        initials = {
            "I need a nap.",
            "I need to chill for a minute.",
            "Fuck this shit.",
            "I'm getting clumsy. That's my cue to stop.",
            "I've reached the point where every floor looks comfortable.",
            "I want ten quiet minutes with my eyes closed."
        },
        replies = {
            "Oh, look at you. Done with today?",
            "Go lie down, {partner_soft}. I'll come steal half the space.",
            "Yeah. Come be useless with me for a minute.",
            "Let's get somewhere we can rest without surprises.",
            "You can have the better pillow this time.",
            "Rest now. We'll do the hard part with clearer heads."
        }
    },
    {
        category = "survival_need",
        subcategory = "cold_wet_weather_misery",
        severity = 2,
        addressTone = "survival_need",
        cooldownMinutes = 90,
        ideaCooldownMinutes = 90,
        speakerPattern = "either_spouse",
        initials = {
            "God, this sucks.",
            "My teeth are chattering.",
            "My eyes are sticking.",
            "My sleeves are soaked all the way through.",
            "I can't feel my fingertips properly.",
            "We need a roof before this turns into a problem."
        },
        replies = {
            "Come here, {partner_affectionate}. I've got some body heat left.",
            "Get over here. I can fix at least one problem.",
            "Cool. We can freeze romantically.",
            "Dry clothes are worth the detour.",
            "I've got a blanket tucked away if we can stop safely.",
            "Let's find heat first, complain about the weather second."
        }
    },
    {
        category = "hygiene",
        subcategory = "covered_in_blood",
        severity = 2,
        addressTone = "hygiene",
        cooldownMinutes = 60,
        ideaCooldownMinutes = 60,
        speakerPattern = "either_spouse",
        initials = {
            "So much for infection control.",
            "This is just nasty.",
            "I need to get this off.",
            "I need clean clothes before I touch any supplies.",
            "There's blood on my sleeves again.",
            "I don't want to track this through our sleeping area."
        },
        replies = {
            "Do not touch me with the murder hands.",
            "Please tell me most of that belongs to somebody else.",
            "Sexy. Absolutely filthy. Go wash.",
            "I'll set aside water and soap for you.",
            "Good idea. We'll keep the clean things clean.",
            "Wash up first; then we can check for cuts."
        }
    },
    {
        category = "hygiene",
        subcategory = "dirty_grimy",
        severity = 1,
        addressTone = "hygiene",
        cooldownMinutes = 90,
        ideaCooldownMinutes = 90,
        speakerPattern = "either_spouse",
        initials = {
            "I don't know if this is dirt or...",
            "God, what is this smell?",
            "I'm making cheese.",
            "There is mud in places mud has no business being.",
            "I miss the feeling of a clean shirt.",
            "I've been wearing the same dirt for three days."
        },
        replies = {
            "Oh, wow. You've got a whole ecosystem going.",
            "I love you very much, {partner_teasing}. You smell terrible.",
            "Come on, cheese factory. Bath.",
            "Let's see what we can wash with the water we've got.",
            "You can take first turn cleaning up.",
            "I found a clean towel. Guard it with your life."
        }
    },
    {
        category = "hygiene",
        subcategory = "needs_bath_clean_up",
        severity = 2,
        addressTone = "hygiene",
        cooldownMinutes = 120,
        ideaCooldownMinutes = 120,
        speakerPattern = "either_spouse",
        initials = {
            "Oh my God, I stink.",
            "It's a little reeky.",
            "Oh gross, I'm flaking.",
            "If we find a working shower, I'm claiming five minutes.",
            "I'd trade half these supplies for hot water right now.",
            "I need a wash before I can feel human again."
        },
        replies = {
            "Yeah. I choose you. I do not choose that smell.",
            "Oh, {partner_teasing}. No. Absolutely not.",
            "I was trying to be supportive from farther away.",
            "I'll keep an eye on the door while you clean up.",
            "We can spare enough water for a proper rinse.",
            "I'm not arguing. A clean start sounds good."
        }
    },
    {
        category = "bathroom",
        subcategory = "mild_need",
        severity = 1,
        addressTone = "bathroom_privacy",
        cooldownMinutes = 90,
        ideaCooldownMinutes = 90,
        speakerPattern = "either_spouse",
        initials = {
            "Might need to start looking for a bathroom.",
            "Hm, kinda have to go.",
            "I need a bathroom before this becomes our problem.",
            "Let me know if you spot a place with a working toilet.",
            "We should stop soon. I need a little privacy.",
            "Next safe building, I'm checking the bathroom first."
        },
        replies = {
            "Number one or number two?",
            "Oh man, now I might have to.",
            "Please let civilization have left us one toilet.",
            "I'll keep watch outside the door.",
            "Fair. Better now than halfway down the road.",
            "There's a house ahead; we can check it safely."
        }
    },
    {
        category = "bathroom",
        subcategory = "urgent_need",
        severity = 4,
        addressTone = "bathroom_privacy",
        cooldownMinutes = 45,
        ideaCooldownMinutes = 45,
        speakerPattern = "needing_spouse_first",
        lineSpacingTicks = 165,
        initials = {
            "Oh man, I don't think I can hold it.",
            "Oop. That uh... might be...",
            "Gotta go gotta go gotta go right now.",
            "We need to stop as soon as it's safe. Seriously.",
            "I'm not making it another mile without a break.",
            "Please tell me that building has a bathroom."
        },
        replies = {
            "Go. I love you and I do not need to witness history.",
            "Go now. I'll protect your dignity as best I can.",
            "Go quick!",
            "Okay. First safe stop is yours.",
            "I'll check the entrance so you can hurry.",
            "Understood. No teasing until we're somewhere safe."
        }
    },
    {
        category = "bathroom",
        subcategory = "unsafe_to_stop",
        severity = 3,
        addressTone = "bathroom_privacy",
        cooldownMinutes = 45,
        ideaCooldownMinutes = 45,
        speakerPattern = "privacy_need_unsafe",
        initials = {
            "Fuck fuck fuck, I gotta go.",
            "Are you kidding me? I have to go.",
            "Go away, I'm trying to potty!",
            "I need a bathroom, but there are too many of them here.",
            "This is terrible timing. We can't stop out in the open.",
            "Can you check if that doorway is clear?"
        },
        replies = {
            "I'll get rid of them.",
            "Hang on, let me see what I can do.",
            "We might have to leave.",
            "Not here. I'll help find somewhere secure.",
            "Stay close. We can circle to the quieter side.",
            "Safety first; we'll find a private spot as soon as we can."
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

    print("WolfBond_ChatterPack_SurvivalHygieneBathroom: registered sets=" .. tostring(#dialogueSets) .. " scenes=" .. tostring(total))
    return total
end

function Pack.play(category, subcategory, severity)
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.playByCategory then
        print("WolfBond_ChatterPack_SurvivalHygieneBathroom: play failed reason=missing_chatter_framework")
        return false, "missing_chatter_framework"
    end
    return WolfBond.ChatterFramework.playByCategory(category, subcategory, severity, {
        clearExisting = true,
        ignoreIdeaCooldown = true,
        startDelayTicks = 35
    })
end

function Pack.playSurvivalHunger()
    return Pack.play("survival_need", "hunger_food_low", 2)
end

function Pack.playSurvivalThirst()
    return Pack.play("survival_need", "thirst_water_low", 2)
end

function Pack.playSurvivalFatigue()
    return Pack.play("survival_need", "fatigue_sleep_need", 2)
end

function Pack.playSurvivalWeather()
    return Pack.play("survival_need", "cold_wet_weather_misery", 2)
end

function Pack.playHygieneBlood()
    return Pack.play("hygiene", "covered_in_blood", 2)
end

function Pack.playHygieneGrime()
    return Pack.play("hygiene", "dirty_grimy", 1)
end

function Pack.playHygieneBath()
    return Pack.play("hygiene", "needs_bath_clean_up", 2)
end

function Pack.playBathroomMild()
    return Pack.play("bathroom", "mild_need", 1)
end

function Pack.playBathroomUrgent()
    return Pack.play("bathroom", "urgent_need", 4)
end

function Pack.playBathroomUnsafe()
    return Pack.play("bathroom", "unsafe_to_stop", 3)
end

function Pack.printPack()
    print("===== WolfBond Survival + Hygiene + Bathroom Chatter Pack =====")
    print("version=" .. tostring(Pack.version))
    print("registeredScenes=" .. tostring(#(Pack.registeredScenes or {})))
    for i = 1, #(Pack.registeredSets or {}) do
        local set = Pack.registeredSets[i]
        print("set category=" .. tostring(set.category)
            .. " subcategory=" .. tostring(set.subcategory)
            .. " severity=" .. tostring(set.severity)
            .. " scenes=" .. tostring(set.scenes))
    end
    print("===== End Survival + Hygiene + Bathroom Chatter Pack =====")
end

function Pack.onFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if WolfBond.Config.chatterPackSurvivalHygieneBathroomContext ~= true then return end
    if not context or not context.addOption then return end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.getActivePair or not WolfBond.ChatterFramework.getActivePair() then return end

    local root = context:addOption("Dialogue Debug: Survival + Hygiene", nil, nil)
    if root and ISContextMenu and ISContextMenu.getNew and context.addSubMenu then
        local sub = ISContextMenu:getNew(context)
        context:addSubMenu(root, sub)
        sub:addOption("Survival: Hunger / Food", nil, function() Pack.playSurvivalHunger() end)
        sub:addOption("Survival: Thirst / Water", nil, function() Pack.playSurvivalThirst() end)
        sub:addOption("Survival: Fatigue / Sleep", nil, function() Pack.playSurvivalFatigue() end)
        sub:addOption("Survival: Cold / Weather", nil, function() Pack.playSurvivalWeather() end)
        sub:addOption("Hygiene: Covered in Blood", nil, function() Pack.playHygieneBlood() end)
        sub:addOption("Hygiene: Dirty / Grimy", nil, function() Pack.playHygieneGrime() end)
        sub:addOption("Hygiene: Needs Bath", nil, function() Pack.playHygieneBath() end)
        sub:addOption("Bathroom: Mild Need", nil, function() Pack.playBathroomMild() end)
        sub:addOption("Bathroom: Urgent Need", nil, function() Pack.playBathroomUrgent() end)
        sub:addOption("Bathroom: Unsafe to Stop", nil, function() Pack.playBathroomUnsafe() end)
        sub:addOption("Print Survival + Hygiene Pack", nil, function() Pack.printPack() end)
    else
        context:addOption("Dialogue Debug: Hunger", nil, function() Pack.playSurvivalHunger() end)
        context:addOption("Dialogue Debug: Needs Bath", nil, function() Pack.playHygieneBath() end)
        context:addOption("Dialogue Debug: Bathroom Urgent", nil, function() Pack.playBathroomUrgent() end)
    end
end

Pack.registerAll()

if Events and Events.OnFillWorldObjectContextMenu and not Pack.contextRegistered then
    -- polished: debug/test context menu registration removed
    Pack.contextRegistered = true
end
