-- polished: load banner removed

WolfBond = WolfBond or {}
WolfBond.ChatterPackBondWIFRedDays = WolfBond.ChatterPackBondWIFRedDays or {
    loaded = true,
    version = "v25d3-bond-wif-red-days-dialogue-pack",
    registeredScenes = {},
    registeredSets = {}
}
WolfBond.ChatterPackBondWIFRedDays.loaded = true
WolfBond.ChatterPackBondWIFRedDays.version = "v25d3-bond-wif-red-days-dialogue-pack"
WolfBond.ChatterPackBondWIFRedDays.registeredScenes = WolfBond.ChatterPackBondWIFRedDays.registeredScenes or {}
WolfBond.ChatterPackBondWIFRedDays.registeredSets = WolfBond.ChatterPackBondWIFRedDays.registeredSets or {}

WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.chatterPackBondWIFRedDaysEnabled = WolfBond.Config.chatterPackBondWIFRedDaysEnabled ~= false
WolfBond.Config.chatterPackBondWIFRedDaysContext = WolfBond.Config.chatterPackBondWIFRedDaysContext ~= false
WolfBond.Config.chatterPackBondWIFRedDaysDebug = WolfBond.Config.chatterPackBondWIFRedDaysDebug == true

require "WolfBond/WolfBond_ChatterFramework"

local Pack = WolfBond.ChatterPackBondWIFRedDays

local function log(msg)
    if WolfBond.Config.chatterPackBondWIFRedDaysDebug == true then
        print("WolfBond_ChatterPack_BondWIFRedDays: " .. tostring(msg))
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
    if WolfBond.Config.chatterPackBondWIFRedDaysEnabled ~= true then return 0 end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.registerScene then
        print("WolfBond_ChatterPack_BondWIFRedDays: failed to register set reason=missing_chatter_framework")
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
                    source = "WolfBond_ChatterPack_BondWIFRedDays",
                    pack = "bond_wif_red_days",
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
                    print("WolfBond_ChatterPack_BondWIFRedDays: registerScene failed scene=" .. tostring(sceneId) .. " reason=" .. tostring(reason))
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
        category = "bond",
        subcategory = "ring_check",
        severity = 1,
        addressTone = "ring",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "either_spouse",
        initials = {
            "I see yours.",
            "Still love me, {partner_ring}?",
            "Till the end, right?"
        },
        replies = {
            "Always and forever, {partner_ring}.",
            "And that's never going to change, {partner_ring}.",
            "I see yours... and yes."
        }
    },
    {
        category = "bond",
        subcategory = "short_separation",
        severity = 2,
        addressTone = "bond_separation",
        cooldownMinutes = 180,
        ideaCooldownMinutes = 180,
        speakerPattern = "reunited_or_worried_spouse_first",
        initials = {
            "That's a little too long, I was starting to worry.",
            "Gotta stay where I can see you, {partner_bond_separation}.",
            "I was getting nervous. Thought something might've happened."
        },
        replies = {
            "I know; I was worried, too.",
            "I didn't want to, but...",
            "I tried to get back sooner, but..."
        }
    },
    {
        category = "bond",
        subcategory = "long_separation_reunion",
        severity = 4,
        addressTone = "bond_separation",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "reunited_spouse_first",
        initials = {
            "Oh my God, {partner_bond_separation}, you scared me.",
            "Where have you been? I was so worried.",
            "Shit, {partner_bond_separation}, I thought I lost you."
        },
        replies = {
            "I'm so sorry, {partner_bond_separation}. I didn't want to.",
            "I got held up, but I'm back. I know.",
            "I thought I lost me, too."
        }
    },
    {
        category = "wif_comfort",
        subcategory = "unsafe_no_privacy",
        severity = 2,
        addressTone = "comfort_private",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "either_spouse",
        adultPartnerOnly = true,
        initials = {
            "Not the time or place, {partner_comfort_private}.",
            "Gonna have to wait, {partner_comfort_private}.",
            "Can't ever seem to be alone together, can we?"
        },
        replies = {
            "Yeah, I know... just sayin'.",
            "It's just hard to think when you look like that, you know?",
            "Just wanted to put it out there."
        }
    },
    {
        category = "wif_comfort",
        subcategory = "exhausted_injured_block",
        severity = 3,
        addressTone = "comfort_private",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "either_spouse",
        adultPartnerOnly = true,
        initials = {
            "I can't like this, {partner_comfort_private}. I want to, too.",
            "You'd literally ruin me if we did.",
            "I'm already laid low, {partner_injury_serious}."
        },
        replies = {
            "It's okay... we have nothing but time.",
            "I'm right here with you. And when you're okay...",
            "No rush, just wanted to tell you... you still look great. Even like this."
        }
    },
    {
        category = "wif_comfort",
        subcategory = "quiet_affection",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "either_spouse",
        adultPartnerOnly = true,
        initials = {
            "Can't ever seem to stop looking at you.",
            "Can't seem to keep my hands to myself when you're around.",
            "I couldn't do this without you, {partner_comfort_private}."
        },
        replies = {
            "I wouldn't want anyone else.",
            "Only you.",
            "You and you alone, {partner_comfort_private}."
        }
    },
    {
        category = "cycle_support",
        subcategory = "discomfort",
        severity = 2,
        addressTone = "cycle_support",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "affected_spouse_first",
        initials = {
            "I think I'm bleeding.",
            "Cramps suck.",
            "I feel like it's going to fall out."
        },
        replies = {
            "God, {partner_cycle_support}, I hate that for you.",
            "I'll keep my eyes open for tampons.",
            "Poor {partner_cycle_support}, go easy, okay?"
        }
    },
    {
        category = "cycle_support",
        subcategory = "hygiene_item_needed",
        severity = 3,
        addressTone = "cycle_support",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "affected_spouse_first",
        initials = {
            "{partner_cycle_support}, I need like pads and tampons.",
            "It's that time of month, {partner_cycle_support}. I need stuff.",
            "Shark week, {partner_cycle_support}, can you keep an eye out for what I need?"
        },
        replies = {
            "Yeah, {partner_cycle_support}, definitely.",
            "I'll see if I can find a hot water bottle, too.",
            "I got you. Just let me know when you need to rest, okay?"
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

    print("WolfBond_ChatterPack_BondWIFRedDays: registered sets=" .. tostring(#dialogueSets) .. " scenes=" .. tostring(total))
    return total
end

function Pack.play(category, subcategory, severity, clearExisting)
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.playByCategory then
        print("WolfBond_ChatterPack_BondWIFRedDays: play failed reason=missing_chatter_framework")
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

function Pack.playBondRing()
    return Pack.play("bond", "ring_check", 1)
end

function Pack.playBondShortSeparation()
    return Pack.play("bond", "short_separation", 2)
end

function Pack.playBondLongReunion()
    return Pack.play("bond", "long_separation_reunion", 4)
end

function Pack.playWIFNoPrivacy()
    return Pack.play("wif_comfort", "unsafe_no_privacy", 2)
end

function Pack.playWIFInjuredBlock()
    return Pack.play("wif_comfort", "exhausted_injured_block", 3)
end

function Pack.playWIFQuietAffection()
    return Pack.play("wif_comfort", "quiet_affection", 1)
end

function Pack.playRedDaysDiscomfort()
    return Pack.play("cycle_support", "discomfort", 2)
end

function Pack.playRedDaysItems()
    return Pack.play("cycle_support", "hygiene_item_needed", 3)
end

function Pack.playAll(clearExisting)
    if clearExisting ~= false and WolfBond.PairedDialogue and WolfBond.PairedDialogue.clearQueue then
        WolfBond.PairedDialogue.clearQueue()
    end
    local total = 0
    local tests = {
        { "bond", "ring_check", 1 },
        { "bond", "short_separation", 2 },
        { "bond", "long_separation_reunion", 4 },
        { "wif_comfort", "unsafe_no_privacy", 2 },
        { "wif_comfort", "exhausted_injured_block", 3 },
        { "wif_comfort", "quiet_affection", 1 },
        { "cycle_support", "discomfort", 2 },
        { "cycle_support", "hygiene_item_needed", 3 }
    }
    for i = 1, #tests do
        local t = tests[i]
        local ok = Pack.queue(t[1], t[2], t[3])
        if ok == true then total = total + 1 end
    end
    print("WolfBond_ChatterPack_BondWIFRedDays: queued all tests count=" .. tostring(total))
    return total
end

function Pack.printPack()
    print("===== WolfBond Bond + WIF + Red Days Chatter Pack =====")
    print("version=" .. tostring(Pack.version))
    print("registeredScenes=" .. tostring(#(Pack.registeredScenes or {})))
    for i = 1, #(Pack.registeredSets or {}) do
        local set = Pack.registeredSets[i]
        print("set category=" .. tostring(set.category)
            .. " subcategory=" .. tostring(set.subcategory)
            .. " severity=" .. tostring(set.severity)
            .. " scenes=" .. tostring(set.scenes))
    end
    print("===== End Bond + WIF + Red Days Chatter Pack =====")
end

function Pack.onFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if WolfBond.Config.chatterPackBondWIFRedDaysContext ~= true then return end
    if not context or not context.addOption then return end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.getActivePair or not WolfBond.ChatterFramework.getActivePair() then return end

    local root = context:addOption("Dialogue Debug: Bond + WIF + Red Days", nil, nil)
    if root and ISContextMenu and ISContextMenu.getNew and context.addSubMenu then
        local sub = ISContextMenu:getNew(context)
        context:addSubMenu(root, sub)
        sub:addOption("Run All Bond/WIF/Red Days Tests", nil, function() Pack.playAll(true) end)
        sub:addOption("Bond: Ring Check", nil, function() Pack.playBondRing() end)
        sub:addOption("Bond: Short Separation", nil, function() Pack.playBondShortSeparation() end)
        sub:addOption("Bond: Long Reunion", nil, function() Pack.playBondLongReunion() end)
        sub:addOption("WIF: Unsafe / No Privacy", nil, function() Pack.playWIFNoPrivacy() end)
        sub:addOption("WIF: Exhausted / Injured Block", nil, function() Pack.playWIFInjuredBlock() end)
        sub:addOption("WIF: Quiet Affection", nil, function() Pack.playWIFQuietAffection() end)
        sub:addOption("Red Days: Discomfort", nil, function() Pack.playRedDaysDiscomfort() end)
        sub:addOption("Red Days: Hygiene Item Needed", nil, function() Pack.playRedDaysItems() end)
        sub:addOption("Print Bond + WIF + Red Days Pack", nil, function() Pack.printPack() end)
    else
        context:addOption("Dialogue Debug: Bond Ring", nil, function() Pack.playBondRing() end)
        context:addOption("Dialogue Debug: WIF Quiet Affection", nil, function() Pack.playWIFQuietAffection() end)
        context:addOption("Dialogue Debug: Red Days Items", nil, function() Pack.playRedDaysItems() end)
    end
end

Pack.registerAll()

if Events and Events.OnFillWorldObjectContextMenu and not Pack.contextRegistered then
    -- polished: debug/test context menu registration removed
    Pack.contextRegistered = true
end
