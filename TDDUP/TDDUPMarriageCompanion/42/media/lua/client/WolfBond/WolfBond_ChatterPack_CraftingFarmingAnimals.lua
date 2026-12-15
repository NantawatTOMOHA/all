-- polished: load banner removed

WolfBond = WolfBond or {}
WolfBond.ChatterPackCraftingFarmingAnimals = WolfBond.ChatterPackCraftingFarmingAnimals or {
    loaded = true,
    version = "v25e4-hf83-contextual-crop-ranch-chatter",
    registeredScenes = {},
    registeredSets = {}
}
WolfBond.ChatterPackCraftingFarmingAnimals.loaded = true
WolfBond.ChatterPackCraftingFarmingAnimals.version = "v25e4-hf83-contextual-crop-ranch-chatter"
WolfBond.ChatterPackCraftingFarmingAnimals.registeredScenes = WolfBond.ChatterPackCraftingFarmingAnimals.registeredScenes or {}
WolfBond.ChatterPackCraftingFarmingAnimals.registeredSets = WolfBond.ChatterPackCraftingFarmingAnimals.registeredSets or {}

WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.chatterPackCraftingFarmingAnimalsEnabled = WolfBond.Config.chatterPackCraftingFarmingAnimalsEnabled ~= false
WolfBond.Config.chatterPackCraftingFarmingAnimalsContext = WolfBond.Config.chatterPackCraftingFarmingAnimalsContext ~= false
WolfBond.Config.chatterPackCraftingFarmingAnimalsDebug = WolfBond.Config.chatterPackCraftingFarmingAnimalsDebug == true

require "WolfBond/WolfBond_ChatterFramework"

local Pack = WolfBond.ChatterPackCraftingFarmingAnimals

local function log(msg)
    if WolfBond.Config.chatterPackCraftingFarmingAnimalsDebug == true then
        print("WolfBond_ChatterPack_CraftingFarmingAnimals: " .. tostring(msg))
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
    if WolfBond.Config.chatterPackCraftingFarmingAnimalsEnabled ~= true then return 0 end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.registerScene then
        print("WolfBond_ChatterPack_CraftingFarmingAnimals: failed to register set reason=missing_chatter_framework")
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
                    source = "WolfBond_ChatterPack_CraftingFarmingAnimals",
                    pack = "crafting_farming_animals",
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
                    print("WolfBond_ChatterPack_CraftingFarmingAnimals: registerScene failed scene=" .. tostring(sceneId) .. " reason=" .. tostring(reason))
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
        category="farming_animals", subcategory="crop_ambient", severity=1,
        cooldownMinutes=300,ideaCooldownMinutes=300, addressTone="survival_need",
        initials={
            "The rows are holding up. I keep checking the leaves.",
            "We should watch that patch after the next rain.",
            "I never thought I'd be this invested in a vegetable garden."
        },
        replies={
            "Every green shoot is another meal we don't have to scavenge.",
            "I'll check the soil if you'll keep an eye on the weather.",
            "It's good having something we can actually help grow."
        }
    },
    {
        category="farming_animals",subcategory="crop_watered",severity=1,
        cooldownMinutes=210,ideaCooldownMinutes=210,addressTone="survival_need",
        initials={
            "The dry rows finally got their water.",
            "Those plants were thirstier than they looked.",
            "I got the soil damp without drowning the roots."
        },
        replies={
            "Good. Let them drink before we make another round.",
            "I'll check the far end while you put things away.",
            "That's one more thing we can stop worrying about today."
        }
    },
    {
        category="farming_animals",subcategory="crop_harvested",severity=1,
        cooldownMinutes=180,ideaCooldownMinutes=180,addressTone="playful",
        initials={
            "We actually brought something in from the garden.",
            "That row was ready. The harvest's in.",
            "I think we're getting better at knowing when to pick them."
        },
        replies={
            "I'll find somewhere cool to put it.",
            "That's dinner we grew ourselves. I like the sound of that.",
            "Good call. No sense leaving ripe food out there."
        }
    },
    {
        category="farming_animals",subcategory="crop_no_work",severity=1,
        cooldownMinutes=360,ideaCooldownMinutes=360,addressTone="comfort_private",
        initials={
            "The garden's quiet. Nothing needs picking yet.",
            "I checked the rows. They're doing fine on their own.",
            "We can give the plants a little time."
        },
        replies={
            "That's a rare kind of good news.",
            "Then let's leave the roots alone and enjoy the quiet.",
            "I'll remember to check again later."
        }
    },
    {
        category="farming_animals",subcategory="animal_ambient",severity=1,
        cooldownMinutes=300,ideaCooldownMinutes=300,addressTone="comfort_private",
        initials={
            "That one looks up every time we come near.",
            "They've started recognizing our footsteps.",
            "Listen to them. It's nice hearing something alive out here."
        },
        replies={
            "Maybe they've figured out who brings the food.",
            "Makes this place feel less empty, doesn't it?",
            "I'll keep the gate shut. They don't need more excitement."
        }
    },
    {
        category="farming_animals",subcategory="animal_cared",severity=1,
        cooldownMinutes=180,ideaCooldownMinutes=180,addressTone="comfort_private",
        initials={
            "I made the rounds. They're settled for now.",
            "The animals got some attention today.",
            "They seem calmer when someone checks on them."
        },
        replies={
            "Good. They depend on us showing up.",
            "I'll take the next round if you want a rest.",
            "That matters as much as collecting anything from them."
        }
    },
    {
        category="farming_animals",subcategory="animal_products",severity=1,
        cooldownMinutes=180,ideaCooldownMinutes=180,addressTone="playful",
        initials={
            "We got fresh food from the animals today.",
            "The animal chores actually paid off.",
            "Careful with these. They didn't come from a store."
        },
        replies={
            "I'll put it away before we break something.",
            "That's a proper breakfast starting to happen.",
            "All right, ranch hand. That was worth the effort."
        }
    },
    {
        category="farming_animals",subcategory="animal_no_work",severity=1,
        cooldownMinutes=360,ideaCooldownMinutes=360,addressTone="survival_need",
        initials={
            "The animals are all right, but I can't do more without supplies.",
            "No eggs ready, and the others don't need handling just now.",
            "I'd rather come back prepared than bother them for nothing."
        },
        replies={
            "Fair. We'll gather what we need first.",
            "Let's make another round when they're ready.",
            "Then we leave them calm and check again later."
        }
    },
    {
        category = "crafting_building",
        subcategory = "build_complete",
        severity = 1,
        addressTone = "playful",
        cooldownMinutes = 240,
        ideaCooldownMinutes = 240,
        speakerPattern = "builder_starts",
        menuLabel = "Crafting: Build Complete",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Look at that. I made a thing.",
            "Not bad, right, {partner}?",
            "If it falls apart, we never speak of this.",
            "I measured twice. The wall only argued once.",
            "There. Something solid we didn't have yesterday.",
            "I know it's crooked, but that corner finally feels like ours."
        },
        replies = {
            "I'm impressed, {partner_affectionate}.",
            "I'll pretend I didn't see the crooked part.",
            "That's my apocalypse contractor.",
            "I saw the care you put into that joint.",
            "That's one less thing for tomorrow to worry about.",
            "A house made by hand has more character anyway."
        }
    },
    {
        category = "crafting_building",
        subcategory = "barricade_complete",
        severity = 1,
        addressTone = "combat_warning",
        cooldownMinutes = 240,
        ideaCooldownMinutes = 240,
        speakerPattern = "builder_starts",
        menuLabel = "Crafting: Barricade Complete",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "That should slow them down.",
            "One more thing between us and them, {partner}.",
            "Not pretty, but it'll hold.",
            "Door's reinforced. We bought ourselves some warning.",
            "The boards aren't pretty, but neither are our visitors.",
            "I left us room to pull this down if we need an exit."
        },
        replies = {
            "Good. I like things between us and teeth.",
            "I'll take ugly and useful.",
            "Let's hope they don't test it.",
            "I like that you thought about getting out, too.",
            "We'll sleep easier with that between us and the street.",
            "Good. I can keep watch while you put the tools away."
        }
    },
    {
        category = "crafting_building",
        subcategory = "craft_complete",
        severity = 1,
        addressTone = "playful",
        cooldownMinutes = 240,
        ideaCooldownMinutes = 240,
        speakerPattern = "crafter_starts",
        menuLabel = "Crafting: Craft Complete",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Made something useful.",
            "That actually worked, {partner}.",
            "I only almost broke it twice.",
            "Found a use for the scraps in the drawer.",
            "I had a plan. Somehow the materials cooperated.",
            "This should save us a trip into town."
        },
        replies = {
            "Proud of you, {partner}.",
            "Almost is better than broke.",
            "Look at you being handy.",
            "That's clever. Show me how you joined it.",
            "Useful beats shiny out here.",
            "Keep the leftovers; you always find another use for them."
        }
    },
    {
        category = "crafting_building",
        subcategory = "repair_complete",
        severity = 1,
        addressTone = "playful",
        cooldownMinutes = 240,
        ideaCooldownMinutes = 240,
        speakerPattern = "repairer_starts",
        menuLabel = "Crafting: Repair Complete",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Fixed it. Mostly.",
            "That should last a while, {partner}.",
            "Good news: it's less broken.",
            "The loose part's finally staying put.",
            "I think I found what was making that rattle.",
            "Try it now. I replaced the worn piece."
        },
        replies = {
            "Less broken is a win.",
            "I trust your mostly.",
            "Nice work, {partner}.",
            "That sounds better already.",
            "You caught that before it failed on us.",
            "Good. I'll remember where you put the spare parts."
        }
    },
    {
        category = "farming_animals",
        subcategory = "planting_harvesting",
        severity = 1,
        addressTone = "survival_need",
        cooldownMinutes = 480,
        ideaCooldownMinutes = 480,
        speakerPattern = "worker_starts",
        menuLabel = "Farming: Plant / Harvest",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Look at us, farming.",
            "If this grows, I'm calling it a miracle.",
            "Food from dirt still feels wild, {partner}.",
            "Those rows finally look like a real garden.",
            "There's something satisfying about dirt under your nails.",
            "If the weather holds, we might eat well this week."
        },
        replies = {
            "Miracle dirt. I like it.",
            "Keep it alive and I'll be impressed.",
            "Future dinner, right there.",
            "I counted new shoots this morning.",
            "Now we just need to keep the pests from getting lunch first.",
            "I like having a reason to come outside that isn't trouble."
        }
    },
    {
        category = "farming_animals",
        subcategory = "feeding_caring_animals",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 480,
        ideaCooldownMinutes = 480,
        speakerPattern = "caregiver_starts",
        menuLabel = "Animals: Feed / Care",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "They're counting on us too, you know.",
            "Easy, little one. Food's coming.",
            "I didn't expect animal chores at the end of the world.",
            "That one's getting brave enough to eat from my hand.",
            "I checked the trough. They were nearly out.",
            "They've learned the sound of our footsteps."
        },
        replies = {
            "Honestly? Kind of nice.",
            "They make this place feel alive.",
            "Look at you, ranch hand.",
            "They trust us to show up. That's worth protecting.",
            "I'll top off the water while you finish feeding.",
            "I think they've figured out which one of us carries treats."
        }
    },
    {
        category = "farming_animals",
        subcategory = "animal_product_collected",
        severity = 1,
        addressTone = "playful",
        cooldownMinutes = 480,
        ideaCooldownMinutes = 480,
        speakerPattern = "worker_starts",
        menuLabel = "Animals: Product Collected",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "We got something from them.",
            "Eggs, milk, wool... this is actual civilization.",
            "{partner}, this feels like winning.",
            "Fresh eggs. I almost forgot what that feels like.",
            "The animals actually gave us something to put away.",
            "Today's chores came with a reward."
        },
        replies = {
            "Tiny farm victory.",
            "Put it somewhere safe before I get excited.",
            "Look at us providing.",
            "I can make breakfast with that.",
            "Careful with the basket; those are precious now.",
            "Let's put some aside before we get hungry and ambitious."
        }
    },
    {
        category = "farming_animals",
        subcategory = "animal_sick_hurt",
        severity = 3,
        addressTone = "survival_need",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "caregiver_starts",
        menuLabel = "Animals: Sick / Hurt",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Something's wrong with them.",
            "{partner}, they don't look right.",
            "I think they're hurt.",
            "That animal's moving differently. Can you see it?",
            "It didn't come over for food like usual.",
            "I want to check its leg before we let it wander."
        },
        replies = {
            "Okay, let's check them.",
            "Easy. We'll do what we can.",
            "Get what they need. I'll stay close.",
            "I'll bring clean water and give it some space.",
            "Let's look closely before we decide what it needs.",
            "Poor thing. We can at least keep it calm and sheltered."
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

    print("WolfBond_ChatterPack_CraftingFarmingAnimals: registered sets=" .. tostring(#dialogueSets) .. " scenes=" .. tostring(total))
    return total
end

function Pack.play(category, subcategory, severity)
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.playByCategory then
        print("WolfBond_ChatterPack_CraftingFarmingAnimals: play failed reason=missing_chatter_framework")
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
        print("WolfBond_ChatterPack_CraftingFarmingAnimals: playIndex failed reason=bad_index idx=" .. tostring(idx))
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
    print("WolfBond_ChatterPack_CraftingFarmingAnimals: queued all tests count=" .. tostring(count))
    return count
end

function Pack.printPack()
    print("===== WolfBond_ChatterPack_CraftingFarmingAnimals =====")
    print("version=" .. tostring(Pack.version))
    print("registeredScenes=" .. tostring(#(Pack.registeredScenes or {})))
    for i = 1, #(Pack.registeredSets or {}) do
        local set = Pack.registeredSets[i]
        print("set category=" .. tostring(set.category)
            .. " subcategory=" .. tostring(set.subcategory)
            .. " severity=" .. tostring(set.severity)
            .. " scenes=" .. tostring(set.scenes))
    end
    print("===== End WolfBond_ChatterPack_CraftingFarmingAnimals =====")
end

function Pack.onFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if WolfBond.Config.chatterPackCraftingFarmingAnimalsContext ~= true then return end
    if not context or not context.addOption then return end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.getActivePair or not WolfBond.ChatterFramework.getActivePair() then return end

    local root = context:addOption("Dialogue Debug: Crafting + Animals", nil, nil)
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
        context:addOption("Dialogue Debug: Crafting + Animals: Run All", nil, function() Pack.playAll() end)
    end
end

Pack.registerAll()

if Events and Events.OnFillWorldObjectContextMenu and not Pack.contextRegistered then
    -- polished: debug/test context menu registration removed
    Pack.contextRegistered = true
end
