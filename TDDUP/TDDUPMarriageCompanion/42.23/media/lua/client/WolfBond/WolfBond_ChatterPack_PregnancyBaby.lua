-- polished: load banner removed

WolfBond = WolfBond or {}
WolfBond.ChatterPackPregnancyBaby = WolfBond.ChatterPackPregnancyBaby or {
    loaded = true,
    version = "v25d5-hf67a-baby-only-pregnancy-role-aware",
    registeredScenes = {},
    registeredSets = {}
}
WolfBond.ChatterPackPregnancyBaby.loaded = true
WolfBond.ChatterPackPregnancyBaby.version = "v25d5-hf67a-baby-only-pregnancy-role-aware"
WolfBond.ChatterPackPregnancyBaby.registeredScenes = WolfBond.ChatterPackPregnancyBaby.registeredScenes or {}
WolfBond.ChatterPackPregnancyBaby.registeredSets = WolfBond.ChatterPackPregnancyBaby.registeredSets or {}

WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.chatterPackPregnancyBabyEnabled = WolfBond.Config.chatterPackPregnancyBabyEnabled ~= false
WolfBond.Config.chatterPackPregnancyBabyContext = WolfBond.Config.chatterPackPregnancyBabyContext ~= false
WolfBond.Config.chatterPackPregnancyBabyDebug = WolfBond.Config.chatterPackPregnancyBabyDebug == true

require "WolfBond/WolfBond_ChatterFramework"

local Pack = WolfBond.ChatterPackPregnancyBaby

local function log(msg)
    if WolfBond.Config.chatterPackPregnancyBabyDebug == true then
        print("WolfBond_ChatterPack_PregnancyBaby: " .. tostring(msg))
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
    if WolfBond.Config.chatterPackPregnancyBabyEnabled ~= true then return 0 end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.registerScene then
        print("WolfBond_ChatterPack_PregnancyBaby: failed to register set reason=missing_chatter_framework")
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
                    source = "WolfBond_ChatterPack_PregnancyBaby",
                    pack = "pregnancy_baby",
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
                    print("WolfBond_ChatterPack_PregnancyBaby: registerScene failed scene=" .. tostring(sceneId) .. " reason=" .. tostring(reason))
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
        category = "pregnancy_support",
        subcategory = "pregnancy_discomfort",
        severity = 2,
        addressTone = "pregnancy_support",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "pregnant_spouse_first",
        adultPartnerOnly = true,
        initials = {
            "Uh oh... this doesn't feel like regular sick.",
            "God, my back.",
            "I want something, but it's weird."
        },
        replies = {
            "Whatever you need, {partner_pregnancy_support}, just tell me, okay?",
            "Try to relax and breathe.",
            "Let's get you some rest."
        }
    },
    {
        category = "pregnancy_support",
        subcategory = "late_pregnancy_labor_warning",
        severity = 5,
        addressTone = "pregnancy_support",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "pregnant_spouse_first",
        adultPartnerOnly = true,
        initials = {
            "Oh... oh God, {partner_pregnancy_support}, I think it's coming.",
            "Um... I think... I'm going into labor.",
            "{partner_pregnancy_support}! I think it's happening."
        },
        replies = {
            "Oh shit, oh fuck, okay.",
            "Okay, easy, try to breathe, I'm right here.",
            "Let's get you down, {partner_pregnancy_support}."
        }
    },
    {
        category = "pregnancy_support",
        subcategory = "postpartum_recovery_support",
        severity = 3,
        addressTone = "pregnancy_support",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "recovering_spouse_first",
        adultPartnerOnly = true,
        familyCareAllowed = true,
        initials = {
            "Oh my God... owww.",
            "*sobs*",
            "*panting*"
        },
        replies = {
            "You did it, {partner_pregnancy_support}. Look at us; we're parents!",
            "I can't believe it, {partner_pregnancy_support}. I'm so proud of you.",
            "Oh my God, {partner_pregnancy_support}, you are so strong."
        }
    },
    {
        category = "baby_family_care",
        subcategory = "baby_crying_needs_attention",
        severity = 2,
        addressTone = "baby_family_care",
        cooldownMinutes = 60,
        ideaCooldownMinutes = 60,
        speakerPattern = "caregiver_or_nearer_spouse_first",
        familyCareAllowed = true,
        neverIntimacy = true,
        initials = {
            "Oh my baby, I'm here.",
            "It's okay, baby, I'm coming.",
            "Shhhhh, it's okay. See?"
        },
        replies = {
            "I'm here, too, baby. Don't cry.",
            "We love you, baby, it's okay.",
            "Oooo. So sad. Why so sad?"
        }
    },
    {
        category = "baby_family_care",
        subcategory = "baby_hungry_supplies_needed",
        severity = 3,
        addressTone = "baby_family_care",
        cooldownMinutes = 60,
        ideaCooldownMinutes = 60,
        speakerPattern = "caregiver_or_nearer_spouse_first",
        familyCareAllowed = true,
        neverIntimacy = true,
        initials = {
            "Hungry?",
            "Want bottle?",
            "Want mommy?"
        },
        replies = {
            "We'll get you, baby.",
            "See? It's okay.",
            "Numnumnumnum."
        }
    },
    {
        category = "baby_family_care",
        subcategory = "baby_unsafe_need_shelter",
        severity = 4,
        addressTone = "baby_family_care",
        cooldownMinutes = 120,
        ideaCooldownMinutes = 120,
        speakerPattern = "either_spouse",
        familyCareAllowed = true,
        neverIntimacy = true,
        initials = {
            "Okay, we gotta get out of this.",
            "This isn't good.",
            "Come on, we need to get safe."
        },
        replies = {
            "Come on, baby, we're going.",
            "We have you, baby.",
            "We're going bye-bye, baby."
        }
    }
}

function Pack.registerAll()
    Pack.registeredScenes = {}
    Pack.registeredSets = {}

    local total = 0
    local activeSets = 0
    for i = 1, #dialogueSets do
        local def = dialogueSets[i]
        -- HF67A: pregnancy/labor/postpartum lines require carrier/partner roles and are owned by PregnancyFeatureBridge.
        -- Keep only baby/family-care scenes here; mirrored pregnancy AB/BA scenes could invert who is pregnant.
        if tostring(def.category or "") ~= "pregnancy_support" then
            total = total + registerPairSet(def)
            activeSets = activeSets + 1
        end
    end

    print("WolfBond_ChatterPack_PregnancyBaby: registered baby/family sets=" .. tostring(activeSets) .. " scenes=" .. tostring(total) .. " pregnancyOwner=PregnancyFeatureBridge")
    return total
end

function Pack.play(category, subcategory, severity, clearExisting)
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.playByCategory then
        print("WolfBond_ChatterPack_PregnancyBaby: play failed reason=missing_chatter_framework")
        return false, "missing_chatter_framework"
    end
    return WolfBond.ChatterFramework.playByCategory(category, subcategory, severity, {
        clearExisting = clearExisting ~= false,
        ignoreIdeaCooldown = true,
        startDelayTicks = 35
    })
end

function Pack.queue(category, subcategory, severity)
    return Pack.play(category, subcategory, severity, false)
end

function Pack.playPregnancyDiscomfort()
    log("playPregnancyDiscomfort retired: role-aware pregnancy dialogue is owned by WolfBondPregnancyFeatureBridge")
    return false, "role_aware_pregnancy_feature_bridge_owner"
end

function Pack.playLaborWarning()
    log("playLaborWarning retired: role-aware pregnancy dialogue is owned by WolfBondPregnancyFeatureBridge")
    return false, "role_aware_pregnancy_feature_bridge_owner"
end

function Pack.playPostpartumRecovery()
    log("playPostpartumRecovery retired: role-aware pregnancy dialogue is owned by WolfBondPregnancyFeatureBridge")
    return false, "role_aware_pregnancy_feature_bridge_owner"
end

function Pack.playBabyCrying()
    return Pack.play("baby_family_care", "baby_crying_needs_attention", 2)
end

function Pack.playBabyHungry()
    return Pack.play("baby_family_care", "baby_hungry_supplies_needed", 3)
end

function Pack.playBabyUnsafe()
    return Pack.play("baby_family_care", "baby_unsafe_need_shelter", 4)
end

function Pack.playAll(clearExisting)
    if clearExisting ~= false and WolfBond.PairedDialogue and WolfBond.PairedDialogue.clearQueue then
        WolfBond.PairedDialogue.clearQueue()
    end
    local total = 0
    local tests = {
        { "baby_family_care", "baby_crying_needs_attention", 2 },
        { "baby_family_care", "baby_hungry_supplies_needed", 3 },
        { "baby_family_care", "baby_unsafe_need_shelter", 4 }
    }
    for i = 1, #tests do
        local t = tests[i]
        local ok = Pack.queue(t[1], t[2], t[3])
        if ok == true then total = total + 1 end
    end
    print("WolfBond_ChatterPack_PregnancyBaby: queued all tests count=" .. tostring(total))
    return total
end

function Pack.printPack()
    print("===== WolfBond Baby/Family-Care Chatter Pack (pregnancy dialogue is role-aware elsewhere) =====")
    print("version=" .. tostring(Pack.version))
    print("registeredScenes=" .. tostring(#(Pack.registeredScenes or {})))
    for i = 1, #(Pack.registeredSets or {}) do
        local set = Pack.registeredSets[i]
        print("set category=" .. tostring(set.category)
            .. " subcategory=" .. tostring(set.subcategory)
            .. " severity=" .. tostring(set.severity)
            .. " scenes=" .. tostring(set.scenes))
    end
    print("===== End Baby/Family-Care Chatter Pack =====")
end

function Pack.onFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if WolfBond.Config.chatterPackPregnancyBabyContext ~= true then return end
    if not context or not context.addOption then return end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.getActivePair or not WolfBond.ChatterFramework.getActivePair() then return end

    local root = context:addOption("Dialogue Debug: Pregnancy + Baby", nil, nil)
    if root and ISContextMenu and ISContextMenu.getNew and context.addSubMenu then
        local sub = ISContextMenu:getNew(context)
        context:addSubMenu(root, sub)
        sub:addOption("Run All Pregnancy/Baby Tests", nil, function() Pack.playAll(true) end)
        sub:addOption("Pregnancy: Discomfort", nil, function() Pack.playPregnancyDiscomfort() end)
        sub:addOption("Pregnancy: Labor Warning", nil, function() Pack.playLaborWarning() end)
        sub:addOption("Pregnancy: Postpartum Recovery", nil, function() Pack.playPostpartumRecovery() end)
        sub:addOption("Baby: Crying / Needs Attention", nil, function() Pack.playBabyCrying() end)
        sub:addOption("Baby: Hungry / Supplies Needed", nil, function() Pack.playBabyHungry() end)
        sub:addOption("Baby: Unsafe / Need Shelter", nil, function() Pack.playBabyUnsafe() end)
        sub:addOption("Print Pregnancy + Baby Pack", nil, function() Pack.printPack() end)
    else
        context:addOption("Dialogue Debug: Pregnancy Discomfort", nil, function() Pack.playPregnancyDiscomfort() end)
        context:addOption("Dialogue Debug: Baby Crying", nil, function() Pack.playBabyCrying() end)
        context:addOption("Dialogue Debug: Baby Unsafe", nil, function() Pack.playBabyUnsafe() end)
    end
end

Pack.registerAll()

if Events and Events.OnFillWorldObjectContextMenu and not Pack.contextRegistered then
    -- polished: debug/test context menu registration removed
    Pack.contextRegistered = true
end
