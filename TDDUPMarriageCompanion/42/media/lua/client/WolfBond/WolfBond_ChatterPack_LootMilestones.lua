-- polished: load banner removed

WolfBond = WolfBond or {}
WolfBond.ChatterPackLootMilestones = WolfBond.ChatterPackLootMilestones or {
    loaded = true,
    version = "v25e6-loot-milestones-dialogue-pack",
    registeredScenes = {},
    registeredSets = {}
}
WolfBond.ChatterPackLootMilestones.loaded = true
WolfBond.ChatterPackLootMilestones.version = "v25e6-loot-milestones-dialogue-pack"
WolfBond.ChatterPackLootMilestones.registeredScenes = WolfBond.ChatterPackLootMilestones.registeredScenes or {}
WolfBond.ChatterPackLootMilestones.registeredSets = WolfBond.ChatterPackLootMilestones.registeredSets or {}

WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.chatterPackLootMilestonesEnabled = WolfBond.Config.chatterPackLootMilestonesEnabled ~= false
WolfBond.Config.chatterPackLootMilestonesContext = WolfBond.Config.chatterPackLootMilestonesContext ~= false
WolfBond.Config.chatterPackLootMilestonesDebug = WolfBond.Config.chatterPackLootMilestonesDebug == true

require "WolfBond/WolfBond_ChatterFramework"

local Pack = WolfBond.ChatterPackLootMilestones

local function log(msg)
    if WolfBond.Config.chatterPackLootMilestonesDebug == true then
        print("WolfBond_ChatterPack_LootMilestones: " .. tostring(msg))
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
    if WolfBond.Config.chatterPackLootMilestonesEnabled ~= true then return 0 end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.registerScene then
        print("WolfBond_ChatterPack_LootMilestones: failed to register set reason=missing_chatter_framework")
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
                    source = "WolfBond_ChatterPack_LootMilestones",
                    pack = "loot_milestones",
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
                    print("WolfBond_ChatterPack_LootMilestones: registerScene failed scene=" .. tostring(sceneId) .. " reason=" .. tostring(reason))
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
        category = "looting_scavenging",
        subcategory = "food_found",
        severity = 1,
        addressTone = "playful",
        cooldownMinutes = 180,
        ideaCooldownMinutes = 180,
        speakerPattern = "finder_starts",
        menuLabel = "Loot: Food Found",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Food. Actual food.",
            "{partner}, found something edible.",
            "Dinner just got less depressing.",
            "There's enough here for a decent meal.",
            "Found something with an expiration date I can still read.",
            "I think our pantry just got a little less desperate.",
        },
        replies = {
            "Put it somewhere safe, {partner}.",
            "Good find, {partner}.",
            "I could kiss you for that.",
            "Nice find. I'll clear room in the bag.",
            "Check the seals first, then we take it.",
            "I'll handle the cooking if you'll carry it.",
        }
    },
    {
        category = "looting_scavenging",
        subcategory = "medicine_found",
        severity = 1,
        addressTone = "injury_minor",
        cooldownMinutes = 180,
        ideaCooldownMinutes = 180,
        speakerPattern = "finder_starts",
        menuLabel = "Loot: Medicine Found",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Medicine. Thank God.",
            "{partner}, found medical stuff.",
            "This might keep one of us alive later.",
            "There's a first-aid kit tucked behind these boxes.",
            "Bandages and antiseptic. Someone stocked this place properly.",
            "Found supplies I'd rather have and not need.",
        },
        replies = {
            "Good. Don't lose it.",
            "That's worth more than gold now, {partner}.",
            "Put it in the emergency pile.",
            "Good eye. Keep the sterile stuff dry.",
            "Let's count what we've got before we leave.",
            "Pack it where we can reach it in a hurry.",
        }
    },
    {
        category = "looting_scavenging",
        subcategory = "water_found",
        severity = 1,
        addressTone = "survival_need",
        cooldownMinutes = 180,
        ideaCooldownMinutes = 180,
        speakerPattern = "finder_starts",
        menuLabel = "Loot: Water Found",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Water.",
            "{partner}, clean water.",
            "Found something to drink.",
            "These bottles are still sealed.",
            "There's a little water left in the back.",
            "At last, something we can drink without boiling.",
        },
        replies = {
            "Fill everything we can.",
            "Good. Drink some first.",
            "That buys us time.",
            "Check the caps, and let's take what we can carry.",
            "Save some for the road out.",
            "That's worth more than half the junk in here.",
        }
    },
    {
        category = "looting_scavenging",
        subcategory = "hygiene_supplies_found",
        severity = 1,
        addressTone = "hygiene",
        cooldownMinutes = 180,
        ideaCooldownMinutes = 180,
        speakerPattern = "finder_starts",
        menuLabel = "Loot: Hygiene Supplies Found",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Soap. Never thought I'd get excited over soap.",
            "{partner}, hygiene stuff.",
            "Found something to make us less disgusting.",
            "There's a whole pack of clean towels in here.",
            "I found toothpaste. An actual luxury now.",
            "Soap and clean cloths. I'd call that a successful trip.",
        },
        replies = {
            "Grab all of it.",
            "That is absolutely treasure now.",
            "Good. We needed that badly.",
            "Put it with the wash supplies so we can find it.",
            "Oh, we're keeping every last bit of that.",
            "Good. We can clean up properly tonight.",
        }
    },
    {
        category = "looting_scavenging",
        subcategory = "baby_supplies_found",
        severity = 1,
        addressTone = "baby_family_care",
        cooldownMinutes = 180,
        ideaCooldownMinutes = 180,
        speakerPattern = "finder_starts",
        menuLabel = "Loot: Baby Supplies Found",
        adultPartnerOnly = false,
        familyCareAllowed = true,
        neverIntimacy = true,
        nonExplicit = false,
        initials = {
            "{partner}, baby stuff.",
            "Found something for the baby.",
            "This might help keep them comfortable.",
            "These look like unopened baby wipes.",
            "There's a blanket here small enough for the little one.",
            "Found some baby supplies that might come in handy.",
        },
        replies = {
            "Good. Take every bit.",
            "That's worth carrying.",
            "They're gonna need that.",
            "Check they're clean and pack them gently.",
            "That's worth the extra space in the bag.",
            "Good. Let's keep them with the other baby things.",
        }
    },
    {
        category = "looting_scavenging",
        subcategory = "empty_loot_nothing_useful",
        severity = 1,
        addressTone = "playful",
        cooldownMinutes = 180,
        ideaCooldownMinutes = 180,
        speakerPattern = "searcher_starts",
        menuLabel = "Loot: Empty / Nothing Useful",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Nothing.",
            "{partner}, this place is picked clean.",
            "Unless we can eat dust, we're out of luck.",
            "Looks like somebody beat us here.",
            "Every shelf's bare except for dust.",
            "All this searching and not one useful thing.",
        },
        replies = {
            "Figures.",
            "Then we keep moving.",
            "Dust stew. My favorite.",
            "Check behind the counter once, then we're done.",
            "Then we save our strength for the next place.",
            "At least we know not to come back here.",
        }
    },
    {
        category = "milestones_memory",
        subcategory = "days_survived",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 10080,
        ideaCooldownMinutes = 10080,
        speakerPattern = "either_spouse",
        menuLabel = "Milestone: Days Survived",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Another day, {partner}.",
            "Didn't think we'd make it this long.",
            "We're still here.",
            "Another sunrise. That's not nothing.",
            "Look at us, still making plans for tomorrow.",
            "We did what we had to do, and we're both here.",
        },
        replies = {
            "Together.",
            "One more day counts.",
            "Still us. That's what matters.",
            "I intend to see a few more with you.",
            "Then let's make tomorrow a little easier.",
            "We didn't get lucky every time. We worked for this.",
        }
    },
    {
        category = "milestones_memory",
        subcategory = "safehouse_claimed",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 10080,
        ideaCooldownMinutes = 10080,
        speakerPattern = "either_spouse",
        menuLabel = "Milestone: Safehouse Claimed",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Think this could be ours?",
            "Feels strange calling anywhere home now.",
            "Four walls, a door, and you. That's something.",
            "The locks work, the roof holds, and I can picture a table here.",
            "I think we could make this place feel like ours.",
            "We're going to need shelves. A ridiculous number of shelves.",
        },
        replies = {
            "Ours sounds good.",
            "Home can be small.",
            "It's enough to start.",
            "First priority is making it safe. Then we make it comfortable.",
            "I can already think of three things worth fixing.",
            "You find the shelves; I'll find us somewhere to sleep.",
        }
    },
    {
        category = "milestones_memory",
        subcategory = "first_power_generator_on",
        severity = 1,
        addressTone = "survival_need",
        cooldownMinutes = 10080,
        ideaCooldownMinutes = 10080,
        speakerPattern = "either_spouse",
        menuLabel = "Milestone: Generator / Power",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Lights. Actual lights.",
            "{partner}, we have power.",
            "I missed that sound more than I thought.",
            "Hear that? The refrigerator's humming again.",
            "We've got enough power to make a real evening of this.",
            "I never thought I'd be so happy to see a light switch work.",
        },
        replies = {
            "Feels like winning.",
            "Now let's not waste it.",
            "For one second, this place feels alive.",
            "Let's check the fuel before we celebrate too hard.",
            "Good. Now we can keep supplies cold.",
            "One small piece of the old world, working for us.",
        }
    },
    {
        category = "milestones_memory",
        subcategory = "first_harvest_food_secured",
        severity = 1,
        addressTone = "survival_need",
        cooldownMinutes = 10080,
        ideaCooldownMinutes = 10080,
        speakerPattern = "either_spouse",
        menuLabel = "Milestone: First Harvest",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "We grew food, {partner}.",
            "That's dinner we didn't have to steal.",
            "This feels bigger than it should.",
            "That's food we planted with our own hands.",
            "I can't believe something actually grew after all that waiting.",
            "We should save some seed before we cook the lot.",
        },
        replies = {
            "No, it feels exactly big enough.",
            "That's us taking root.",
            "I'm proud of us.",
            "That's a harvest worth celebrating over dinner.",
            "You tended it. You deserve the first bite.",
            "Good thinking. Next season starts with what we save.",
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

    print("WolfBond_ChatterPack_LootMilestones: registered sets=" .. tostring(#dialogueSets) .. " scenes=" .. tostring(total))
    return total
end

function Pack.play(category, subcategory, severity)
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.playByCategory then
        print("WolfBond_ChatterPack_LootMilestones: play failed reason=missing_chatter_framework")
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
        print("WolfBond_ChatterPack_LootMilestones: playIndex failed reason=bad_index idx=" .. tostring(idx))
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
    print("WolfBond_ChatterPack_LootMilestones: queued all tests count=" .. tostring(count))
    return count
end

function Pack.printPack()
    print("===== WolfBond_ChatterPack_LootMilestones =====")
    print("version=" .. tostring(Pack.version))
    print("registeredScenes=" .. tostring(#(Pack.registeredScenes or {})))
    for i = 1, #(Pack.registeredSets or {}) do
        local set = Pack.registeredSets[i]
        print("set category=" .. tostring(set.category)
            .. " subcategory=" .. tostring(set.subcategory)
            .. " severity=" .. tostring(set.severity)
            .. " scenes=" .. tostring(set.scenes))
    end
    print("===== End WolfBond_ChatterPack_LootMilestones =====")
end

function Pack.onFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if WolfBond.Config.chatterPackLootMilestonesContext ~= true then return end
    if not context or not context.addOption then return end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.getActivePair or not WolfBond.ChatterFramework.getActivePair() then return end

    local root = context:addOption("Dialogue Debug: Loot + Milestones", nil, nil)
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
        context:addOption("Dialogue Debug: Loot + Milestones: Run All", nil, function() Pack.playAll() end)
    end
end

Pack.registerAll()

if Events and Events.OnFillWorldObjectContextMenu and not Pack.contextRegistered then
    -- polished: debug/test context menu registration removed
    Pack.contextRegistered = true
end
