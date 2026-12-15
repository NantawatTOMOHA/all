-- polished: load banner removed

WolfBond = WolfBond or {}
WolfBond.ChatterPackCombatInjury = WolfBond.ChatterPackCombatInjury or {
    loaded = true,
    version = "v25d1-hf67g3i-contextual-injury-antirepeat",
    registeredScenes = {},
    registeredSets = {}
}
WolfBond.ChatterPackCombatInjury.loaded = true
WolfBond.ChatterPackCombatInjury.version = "v25d1-hf67g3i-contextual-injury-antirepeat"
WolfBond.ChatterPackCombatInjury.registeredScenes = WolfBond.ChatterPackCombatInjury.registeredScenes or {}
WolfBond.ChatterPackCombatInjury.registeredSets = WolfBond.ChatterPackCombatInjury.registeredSets or {}

WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.chatterPackCombatInjuryEnabled = WolfBond.Config.chatterPackCombatInjuryEnabled ~= false
WolfBond.Config.chatterPackCombatInjuryContext = WolfBond.Config.chatterPackCombatInjuryContext ~= false
WolfBond.Config.chatterPackCombatInjuryDebug = WolfBond.Config.chatterPackCombatInjuryDebug == true

require "WolfBond/WolfBond_ChatterFramework"

local Pack = WolfBond.ChatterPackCombatInjury

local function log(msg)
    if WolfBond.Config.chatterPackCombatInjuryDebug == true then
        print("WolfBond_ChatterPack_CombatInjury: " .. tostring(msg))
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
    if WolfBond.Config.chatterPackCombatInjuryEnabled ~= true then return 0 end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.registerScene then
        print("WolfBond_ChatterPack_CombatInjury: failed to register set reason=missing_chatter_framework")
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
                    source = "WolfBond_ChatterPack_CombatInjury",
                    pack = "combat_injury",
                    addressTone = def.addressTone,
                    speakerPattern = def.speakerPattern or "either_spouse",
                    cooldownMinutes = tonumber(def.cooldownMinutes) or 20,
                    ideaCooldownMinutes = tonumber(def.ideaCooldownMinutes) or tonumber(def.cooldownMinutes) or 20,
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
                    print("WolfBond_ChatterPack_CombatInjury: registerScene failed scene=" .. tostring(sceneId) .. " reason=" .. tostring(reason))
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
        category = "combat",
        subcategory = "threat_spotted",
        severity = 2,
        addressTone = "combat_warning",
        cooldownMinutes = 15,
        ideaCooldownMinutes = 15,
        speakerPattern = "either_spouse",
        initials = {
            "There's one.",
            "Eyes open.",
            "Heads up.",
            "Movement by the fence.",
            "One ahead. Don't rush it.",
            "I saw that shoulder move. We've got company."

        },
        replies = {
            "Yeah, got it.",
            "I'm watching.",
            "Okay, yeah.",
            "I see it. We'll give it room.",
            "Got your signal. Staying sharp.",
            "One problem at a time. I'm with you."

        }
    },
    {
        category = "combat",
        subcategory = "small_group_spotted",
        severity = 3,
        addressTone = "combat_warning",
        cooldownMinutes = 20,
        ideaCooldownMinutes = 20,
        speakerPattern = "either_spouse",
        initials = {
            "That is way too many.",
            "Nope. That's a crowd.",
            "Yeah. We are not doing that.",
            "Three? Four? I'm not staying to count.",
            "That's not a fight worth taking.",
            "We should find another way, {partner_soft}."

        },
        replies = {
            "Around. I like us alive.",
            "They can have that whole direction.",
            "Absolutely the fuck not.",
            "Agreed. Pride doesn't get a vote.",
            "Quiet detour. Follow my lead.",
            "We can be brave someplace else."

        }
    },
    {
        category = "combat",
        subcategory = "running_from_pressure",
        severity = 4,
        addressTone = "combat_urgent",
        cooldownMinutes = 15,
        ideaCooldownMinutes = 15,
        speakerPattern = "either_spouse",
        lineSpacingTicks = 150,
        initials = {
            "Damn it!",
            "Run!",
            "Oh fuck!",
            "Too close! Move!",
            "No stopping here!",
            "This way, now!"

        },
        replies = {
            "Come on!",
            "Let's go!",
            "Go, go!",
            "Right behind you!",
            "Keep going, I've got your back!",
            "I'm moving! Don't look back!"

        }
    },
    {
        category = "combat",
        subcategory = "after_fight_relief",
        severity = 2,
        addressTone = "combat_relief",
        cooldownMinutes = 30,
        ideaCooldownMinutes = 30,
        speakerPattern = "either_spouse",
        initials = {
            "Jesus...",
            "Okay. Come here--you intact?",
            "I need ten seconds before anything else exists.",
            "Let me see you. Quickly.",
            "I had a whole speech planned. Forgot it.",
            "That one got personal. You good?"

        },
        replies = {
            "Yeah. Still here.",
            "Hey. Look at me. You okay?",
            "Too close. Come here a second.",
            "Breathing. Still annoyed.",
            "No speech needed. Just stay here a second.",
            "Yeah. Shaking a little. It'll pass."

        }
    },
    {
        category = "injury",
        subcategory = "minor_hurt",
        severity = 1,
        addressTone = "injury_minor",
        cooldownMinutes = 45,
        ideaCooldownMinutes = 45,
        speakerPattern = "either_spouse",
        initials = {
            "Hey--lemme see.",
            "Hey, you okay?",
            "You keep the rest of your skin, please.",
            "You flinched. What happened?",
            "That's blood. Let me see where from.",
            "Please tell me it's only a scratch."

        },
        replies = {
            "It looks worse than it feels. Mostly.",
            "Just nicked me.",
            "I'm okay. You can stop making that face.",
            "I caught the edge of something. I'm okay.",
            "Not proud of that one. It's small.",
            "We'll clean it when we're safe."

        }
    },
    {
        category = "injury",
        subcategory = "bleeding_needs_bandage",
        severity = 3,
        addressTone = "injury_serious",
        cooldownMinutes = 30,
        ideaCooldownMinutes = 30,
        speakerPattern = "injured_spouse_first",
        initials = {
            "Shit. I'm bleeding.",
            "Bandage. Now.",
            "I need to stop this bleeding.",
            "It's not stopping. I need a dressing.",
            "My sleeve's soaking through.",
            "I'm losing blood. Help me get pressure on it."

        },
        replies = {
            "Pressure. I'm right here.",
            "Let me see it. Stay still.",
            "I've got it. Don't move.",
            "Keep pressure there. We'll find supplies.",
            "I've got you. Breathe while I check.",
            "Okay. Hold that in place. We move when it's safe."

        }
    },
    {
        category = "injury",
        subcategory = "limping_mobility_trouble",
        severity = 3,
        addressTone = "injury_serious",
        cooldownMinutes = 120,
        ideaCooldownMinutes = 180,
        speakerPattern = "injured_spouse_first",
        initials = {
            "Ow--my leg.",
            "I can't run on this.",
            "My leg's bad. Slow down.",
            "I need to put weight off this for a minute.",
            "That ankle isn't cooperating.",
            "I can walk, just not quickly."

        },
        replies = {
            "Easy. Lean on me.",
            "Then we slow down. I've got you.",
            "Don't force it. We stop here.",
            "Okay. Short steps until we can deal with it.",
            "Then we set a slower pace.",
            "No race today. Tell me if it gets worse."

        }
    },
    {
        category = "injury",
        subcategory = "serious_injury",
        severity = 4,
        addressTone = "injury_serious",
        cooldownMinutes = 180,
        ideaCooldownMinutes = 240,
        speakerPattern = "injured_spouse_first",
        lineSpacingTicks = 170,
        initials = {
            "I'm hurt. Give me a second.",
            "That's worse than I thought.",
            "I need help with this.",
            "Give me a minute. That really hurts.",
            "Something's wrong. I need to stop.",
            "Don't let me fall."
        },
        replies = {
            "I'm here. Don't rush.",
            "Sit down. Let me look at it.",
            "Stay with me. We'll handle it.",
            "Easy. Tell me where it hurts.",
            "I've got you. We stop here.",
            "Okay. Lean on me and breathe."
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

    print("WolfBond_ChatterPack_CombatInjury: registered sets=" .. tostring(#dialogueSets) .. " scenes=" .. tostring(total))
    return total
end

function Pack.play(category, subcategory, severity)
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.playByCategory then
        print("WolfBond_ChatterPack_CombatInjury: play failed reason=missing_chatter_framework")
        return false, "missing_chatter_framework"
    end
    return WolfBond.ChatterFramework.playByCategory(category, subcategory, severity, {
        clearExisting = true,
        ignoreIdeaCooldown = true,
        startDelayTicks = 35
    })
end

function Pack.playCombatThreat()
    return Pack.play("combat", "threat_spotted", 2)
end

function Pack.playCombatSmallGroup()
    return Pack.play("combat", "small_group_spotted", 3)
end

function Pack.playCombatRunPressure()
    return Pack.play("combat", "running_from_pressure", 4)
end

function Pack.playCombatRelief()
    return Pack.play("combat", "after_fight_relief", 2)
end

function Pack.playInjuryMinor()
    return Pack.play("injury", "minor_hurt", 1)
end

function Pack.playInjuryBleeding()
    return Pack.play("injury", "bleeding_needs_bandage", 3)
end

function Pack.playInjuryLimping()
    return Pack.play("injury", "limping_mobility_trouble", 3)
end

function Pack.playInjurySerious()
    return Pack.play("injury", "serious_injury", 4)
end

function Pack.printPack()
    print("===== WolfBond Combat + Injury Chatter Pack =====")
    print("version=" .. tostring(Pack.version))
    print("registeredScenes=" .. tostring(#(Pack.registeredScenes or {})))
    for i = 1, #(Pack.registeredSets or {}) do
        local set = Pack.registeredSets[i]
        print("set category=" .. tostring(set.category)
            .. " subcategory=" .. tostring(set.subcategory)
            .. " severity=" .. tostring(set.severity)
            .. " scenes=" .. tostring(set.scenes))
    end
    print("===== End Combat + Injury Chatter Pack =====")
end

function Pack.onFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if WolfBond.Config.chatterPackCombatInjuryContext ~= true then return end
    if not context or not context.addOption then return end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.getActivePair or not WolfBond.ChatterFramework.getActivePair() then return end

    local root = context:addOption("Dialogue Debug: Combat + Injury", nil, nil)
    if root and ISContextMenu and ISContextMenu.getNew and context.addSubMenu then
        local sub = ISContextMenu:getNew(context)
        context:addSubMenu(root, sub)
        sub:addOption("Combat: Threat Spotted", nil, function() Pack.playCombatThreat() end)
        sub:addOption("Combat: Small Group", nil, function() Pack.playCombatSmallGroup() end)
        sub:addOption("Combat: Run Pressure", nil, function() Pack.playCombatRunPressure() end)
        sub:addOption("Combat: After-Fight Relief", nil, function() Pack.playCombatRelief() end)
        sub:addOption("Injury: Minor Hurt", nil, function() Pack.playInjuryMinor() end)
        sub:addOption("Injury: Bleeding / Bandage", nil, function() Pack.playInjuryBleeding() end)
        sub:addOption("Injury: Limping", nil, function() Pack.playInjuryLimping() end)
        sub:addOption("Injury: Serious", nil, function() Pack.playInjurySerious() end)
        sub:addOption("Print Combat + Injury Pack", nil, function() Pack.printPack() end)
    else
        context:addOption("Dialogue Debug: Combat Threat", nil, function() Pack.playCombatThreat() end)
        context:addOption("Dialogue Debug: Injury Serious", nil, function() Pack.playInjurySerious() end)
    end
end

Pack.registerAll()

if Events and Events.OnFillWorldObjectContextMenu and not Pack.contextRegistered then
    -- polished: debug/test context menu registration removed
    Pack.contextRegistered = true
end
