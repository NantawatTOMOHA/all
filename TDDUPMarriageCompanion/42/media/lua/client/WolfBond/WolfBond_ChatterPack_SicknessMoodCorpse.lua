-- polished: load banner removed

WolfBond = WolfBond or {}
WolfBond.ChatterPackSicknessMoodCorpse = WolfBond.ChatterPackSicknessMoodCorpse or {
    loaded = true,
    version = "v25e5-sickness-mood-corpse-dialogue-pack-dialogue01",
    registeredScenes = {},
    registeredSets = {}
}
WolfBond.ChatterPackSicknessMoodCorpse.loaded = true
WolfBond.ChatterPackSicknessMoodCorpse.version = "v25e5-sickness-mood-corpse-dialogue-pack-dialogue01"
WolfBond.ChatterPackSicknessMoodCorpse.registeredScenes = WolfBond.ChatterPackSicknessMoodCorpse.registeredScenes or {}
WolfBond.ChatterPackSicknessMoodCorpse.registeredSets = WolfBond.ChatterPackSicknessMoodCorpse.registeredSets or {}

WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.chatterPackSicknessMoodCorpseEnabled = WolfBond.Config.chatterPackSicknessMoodCorpseEnabled ~= false
WolfBond.Config.chatterPackSicknessMoodCorpseContext = WolfBond.Config.chatterPackSicknessMoodCorpseContext ~= false
WolfBond.Config.chatterPackSicknessMoodCorpseDebug = WolfBond.Config.chatterPackSicknessMoodCorpseDebug == true

require "WolfBond/WolfBond_ChatterFramework"

local Pack = WolfBond.ChatterPackSicknessMoodCorpse

local function log(msg)
    if WolfBond.Config.chatterPackSicknessMoodCorpseDebug == true then
        print("WolfBond_ChatterPack_SicknessMoodCorpse: " .. tostring(msg))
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
    if WolfBond.Config.chatterPackSicknessMoodCorpseEnabled ~= true then return 0 end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.registerScene then
        print("WolfBond_ChatterPack_SicknessMoodCorpse: failed to register set reason=missing_chatter_framework")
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
                    source = "WolfBond_ChatterPack_SicknessMoodCorpse",
                    pack = "sickness_mood_corpse",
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
                    print("WolfBond_ChatterPack_SicknessMoodCorpse: registerScene failed scene=" .. tostring(sceneId) .. " reason=" .. tostring(reason))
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
        category = "sickness_mood",
        subcategory = "mild_sick_cold",
        severity = 2,
        addressTone = "injury_minor",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "sick_spouse_starts",
        menuLabel = "Sickness: Mild Sick / Cold",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "I think I'm coming down with something.",
            "My throat feels wrong, {partner}.",
            "I can't tell if I'm sick or just exhausted.",
            "My head feels stuffed full of cotton.",
            "I keep shivering, even in here.",
            "I woke up feeling like old dishwater."

        },
        replies = {
            "Then we slow down, {partner_soft}. Not negotiable.",
            "Come here. Warm, water, rest--in that order.",
            "You tell me if it changes. I'm paying attention.",
            "All right. Water first, then some rest.",
            "You don't need to prove you're fine to me.",
            "If you feel worse, tell me early. Promise?"

        }
    },
    {
        category = "sickness_mood",
        subcategory = "fever_getting_worse",
        severity = 3,
        addressTone = "injury_serious",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "sick_spouse_starts",
        menuLabel = "Sickness: Fever / Worse",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "I'm burning up.",
            "Something's not right, {partner}.",
            "I feel hot and cold at the same time.",
            "The room feels too bright all of a sudden.",
            "I'm sweating and I can't get warm.",
            "This is getting worse. I don't like it."

        },
        replies = {
            "Sit. Let me look at you.",
            "Medicine, water, bed. I've got the list.",
            "Stay with me, {partner_affectionate}. We'll handle the rest.",
            "We get you somewhere safe and check again.",
            "No pushing through this. Rest now.",
            "Stay close. We take the next step carefully."

        }
    },
    {
        category = "sickness_mood",
        subcategory = "nausea_queasy",
        severity = 2,
        addressTone = "injury_minor",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "sick_spouse_starts",
        menuLabel = "Sickness: Nausea / Queasy",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "I think I'm gonna be sick.",
            "My stomach is doing flips, {partner}.",
            "I need a second before I throw up.",
            "Something I ate is arguing with me.",
            "Hold on. I need some air.",
            "My stomach just changed its mind about breakfast."

        },
        replies = {
            "Okay, {partner_soft}. Breathe. I'm here.",
            "Go be sick. I'll guard your dignity.",
            "When you're done, I'm bringing you water.",
            "Then let's stop moving for a minute.",
            "Okay. Easy breaths. I'm not going anywhere.",
            "If you need a bucket, you say so."

        }
    },
    {
        category = "sickness_mood",
        subcategory = "corpse_smell_queasy",
        severity = 2,
        addressTone = "hygiene",
        cooldownMinutes = 480,
        ideaCooldownMinutes = 480,
        speakerPattern = "either_spouse",
        menuLabel = "Sickness: Corpse Smell",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "That smell is getting to me.",
            "Too many bodies, {partner}.",
            "I can taste the air in here.",
            "How does it keep getting worse in here?",
            "I can't stay in this room much longer.",
            "My stomach votes we leave. Unanimously."

        },
        replies = {
            "Then we get out before the smell becomes a personality trait.",
            "Cover your mouth if you can.",
            "In, out, fresh air. Come on.",
            "I am not arguing with your stomach.",
            "Agreed. Fresh air before anything else.",
            "Let's clear out. We can think outside."

        }
    },
    {
        category = "sickness_mood",
        subcategory = "sadness_low_mood",
        severity = 2,
        addressTone = "comfort_private",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "sad_spouse_starts",
        menuLabel = "Mood: Sadness / Low Mood",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "I'm having one of those days.",
            "Everything feels heavier than it should.",
            "I miss us when things were easy.",
            "I don't want to be brave today.",
            "Can we have a quiet minute together?",
            "I can't explain it. I just feel worn down."

        },
        replies = {
            "I know. Come here anyway.",
            "You don't have to be interesting or okay. Just stay here.",
            "I miss it too. I still choose this. You and me.",
            "You don't have to explain. I'm here.",
            "We can sit without fixing anything.",
            "All right. No speeches. Just us for a minute."

        }
    },
    {
        category = "sickness_mood",
        subcategory = "bored_stir_crazy",
        severity = 1,
        addressTone = "playful",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "either_spouse",
        menuLabel = "Mood: Bored / Stir Crazy",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "I am so bored I could scream.",
            "If I stare at this wall any longer, {partner}, I'm gonna name it.",
            "Talk to me before I start naming furniture.",
            "If I rearrange the cans again, stop me.",
            "I've invented three games. All terrible.",
            "I need something that isn't another inventory list."

        },
        replies = {
            "Please don't scream.",
            "Fine. But if you name the wall, I get visitation.",
            "Cards, chores, or making bad decisions together?",
            "We could rank the cans by personality.",
            "Tell me about the worst game first.",
            "Okay, let's find something small and useful."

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

    print("WolfBond_ChatterPack_SicknessMoodCorpse: registered sets=" .. tostring(#dialogueSets) .. " scenes=" .. tostring(total))
    return total
end

function Pack.play(category, subcategory, severity)
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.playByCategory then
        print("WolfBond_ChatterPack_SicknessMoodCorpse: play failed reason=missing_chatter_framework")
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
        print("WolfBond_ChatterPack_SicknessMoodCorpse: playIndex failed reason=bad_index idx=" .. tostring(idx))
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
    print("WolfBond_ChatterPack_SicknessMoodCorpse: queued all tests count=" .. tostring(count))
    return count
end

function Pack.printPack()
    print("===== WolfBond_ChatterPack_SicknessMoodCorpse =====")
    print("version=" .. tostring(Pack.version))
    print("registeredScenes=" .. tostring(#(Pack.registeredScenes or {})))
    for i = 1, #(Pack.registeredSets or {}) do
        local set = Pack.registeredSets[i]
        print("set category=" .. tostring(set.category)
            .. " subcategory=" .. tostring(set.subcategory)
            .. " severity=" .. tostring(set.severity)
            .. " scenes=" .. tostring(set.scenes))
    end
    print("===== End WolfBond_ChatterPack_SicknessMoodCorpse =====")
end

function Pack.onFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if WolfBond.Config.chatterPackSicknessMoodCorpseContext ~= true then return end
    if not context or not context.addOption then return end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.getActivePair or not WolfBond.ChatterFramework.getActivePair() then return end

    local root = context:addOption("Dialogue Debug: Sickness + Mood", nil, nil)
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
        context:addOption("Dialogue Debug: Sickness + Mood: Run All", nil, function() Pack.playAll() end)
    end
end

Pack.registerAll()

if Events and Events.OnFillWorldObjectContextMenu and not Pack.contextRegistered then
    -- polished: debug/test context menu registration removed
    Pack.contextRegistered = true
end
