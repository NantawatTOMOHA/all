-- polished: load banner removed

WolfBond = WolfBond or {}
WolfBond.ChatterPackWeatherEnvironmentSafeIdle = WolfBond.ChatterPackWeatherEnvironmentSafeIdle or {
    loaded = true,
    version = "v25e1b-safe-idle-relationship-expansion-dialogue01",
    registeredScenes = {},
    registeredSets = {}
}
WolfBond.ChatterPackWeatherEnvironmentSafeIdle.loaded = true
WolfBond.ChatterPackWeatherEnvironmentSafeIdle.version = "v25e1b-safe-idle-relationship-expansion-dialogue01"
WolfBond.ChatterPackWeatherEnvironmentSafeIdle.registeredScenes = WolfBond.ChatterPackWeatherEnvironmentSafeIdle.registeredScenes or {}
WolfBond.ChatterPackWeatherEnvironmentSafeIdle.registeredSets = WolfBond.ChatterPackWeatherEnvironmentSafeIdle.registeredSets or {}

WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.chatterPackWeatherEnvironmentSafeIdleEnabled = WolfBond.Config.chatterPackWeatherEnvironmentSafeIdleEnabled ~= false
WolfBond.Config.chatterPackWeatherEnvironmentSafeIdleContext = WolfBond.Config.chatterPackWeatherEnvironmentSafeIdleContext ~= false
WolfBond.Config.chatterPackWeatherEnvironmentSafeIdleDebug = WolfBond.Config.chatterPackWeatherEnvironmentSafeIdleDebug == true

require "WolfBond/WolfBond_ChatterFramework"

local Pack = WolfBond.ChatterPackWeatherEnvironmentSafeIdle

local function log(msg)
    if WolfBond.Config.chatterPackWeatherEnvironmentSafeIdleDebug == true then
        print("WolfBond_ChatterPack_WeatherEnvironmentSafeIdle: " .. tostring(msg))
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
    if WolfBond.Config.chatterPackWeatherEnvironmentSafeIdleEnabled ~= true then return 0 end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.registerScene then
        print("WolfBond_ChatterPack_WeatherEnvironmentSafeIdle: failed to register set reason=missing_chatter_framework")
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
                    source = "WolfBond_ChatterPack_WeatherEnvironmentSafeIdle",
                    pack = "weather_environment_safe_idle",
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
                    print("WolfBond_ChatterPack_WeatherEnvironmentSafeIdle: registerScene failed scene=" .. tostring(sceneId) .. " reason=" .. tostring(reason))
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



local function variantAt(list, idx)
    if type(list) ~= "table" or #list == 0 then return "" end
    local i = ((tonumber(idx) or 1) - 1) % #list + 1
    return tostring(list[i] or "")
end

local function maxVariantCount(lines)
    local n = 1
    if type(lines) ~= "table" then return n end
    for i = 1, #lines do
        local variants = lines[i] and lines[i].variants or nil
        if type(variants) == "table" and #variants > n then n = #variants end
    end
    return n
end

local function mirrorRole(role)
    if role == "spouseA" then return "spouseB" end
    if role == "spouseB" then return "spouseA" end
    return role
end

local function registerBranchedSet(def)
    if WolfBond.Config.chatterPackWeatherEnvironmentSafeIdleEnabled ~= true then return 0 end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.registerScene then
        return 0
    end

    local category = tostring(def.category or "safe_idle")
    local subcategory = tostring(def.subcategory or "branched")
    local severity = tonumber(def.severity) or 1
    local branches = def.branches or {}
    local openers = def.openers or { "If you could have anything right now..." }
    local reactions = def.reactions or { "Yeah?", "Really?", "Oh?" }
    local closings = def.closings or { "I get that.", "Yeah... that sounds good." }
    local orientations = def.mirror == false and { "AB" } or { "AB", "BA" }

    local count = 0
    for b = 1, #branches do
        local branch = branches[b] or {}
        local reasons = branch.reasons or { branch.reason or "" }
        for r = 1, #reasons do
            for o = 1, #orientations do
                local orient = orientations[o]
                local startRole = orient == "BA" and "spouseB" or "spouseA"
                local answerRole = orient == "BA" and "spouseA" or "spouseB"
                local sceneId = "pack_" .. safeId(category) .. "_" .. safeId(subcategory)
                    .. "_branch_" .. tostring(b) .. "_" .. tostring(r) .. "_" .. string.lower(orient)

                local ok, reason = WolfBond.ChatterFramework.registerScene(sceneId, {
                    category = category,
                    subcategory = subcategory,
                    severity = severity,
                    source = "WolfBond_ChatterPack_WeatherEnvironmentSafeIdle",
                    pack = "weather_environment_safe_idle",
                    addressTone = def.addressTone,
                    speakerPattern = def.speakerPattern or "either_spouse",
                    cooldownMinutes = tonumber(def.cooldownMinutes) or 720,
                    ideaCooldownMinutes = tonumber(def.ideaCooldownMinutes) or tonumber(def.cooldownMinutes) or 720,
                    timingMode = "fixed",
                    startDelayTicks = tonumber(def.startDelayTicks) or 45,
                    lineSpacingTicks = tonumber(def.lineSpacingTicks) or 175,
                    pauseAfter = tonumber(def.pauseAfter) or 140,
                    adultPartnerOnly = def.adultPartnerOnly == true,
                    familyCareAllowed = def.familyCareAllowed == true,
                    neverIntimacy = def.neverIntimacy == true,
                    nonExplicit = def.nonExplicit == true,
                    selectionGroup = category .. "::" .. subcategory .. "::desire",
                    selectionValue = tostring(branch.id or b),
                    lines = {
                        {
                            speaker = startRole,
                            lineId = sceneId .. "_question",
                            idea = category .. "_" .. subcategory .. "_question",
                            text = variantAt(openers, b + r)
                        },
                        {
                            speaker = answerRole,
                            lineId = sceneId .. "_want",
                            idea = category .. "_" .. subcategory .. "_want",
                            text = tostring(branch.want or "")
                        },
                        {
                            speaker = startRole,
                            lineId = sceneId .. "_reaction",
                            idea = category .. "_" .. subcategory .. "_reaction",
                            text = variantAt(reactions, b * 2 + r)
                        },
                        {
                            speaker = answerRole,
                            lineId = sceneId .. "_reason",
                            idea = category .. "_" .. subcategory .. "_reason",
                            text = tostring(reasons[r] or "")
                        },
                        {
                            speaker = startRole,
                            lineId = sceneId .. "_close",
                            idea = category .. "_" .. subcategory .. "_close",
                            text = variantAt(closings, b + r * 2)
                        }
                    }
                })

                if ok == true then
                    count = count + 1
                    Pack.registeredScenes[#Pack.registeredScenes + 1] = sceneId
                else
                    print("WolfBond_ChatterPack_WeatherEnvironmentSafeIdle: registerBranchedScene failed scene="
                        .. tostring(sceneId) .. " reason=" .. tostring(reason))
                end
            end
        end
    end

    Pack.registeredSets[#Pack.registeredSets + 1] = {
        category = category, subcategory = subcategory, severity = severity, scenes = count
    }
    log("registered branched set category=" .. category .. " subcategory=" .. subcategory
        .. " branches=" .. tostring(#branches) .. " scenes=" .. tostring(count))
    return count
end

local function registerScriptedSet(def)
    if WolfBond.Config.chatterPackWeatherEnvironmentSafeIdleEnabled ~= true then return 0 end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.registerScene then
        print("WolfBond_ChatterPack_WeatherEnvironmentSafeIdle: failed to register scripted set reason=missing_chatter_framework")
        return 0
    end

    def = def or {}
    if type(def.branches) == "table" and #def.branches > 0 then
        return registerBranchedSet(def)
    end
    local category = tostring(def.category or "safe_idle")
    local subcategory = tostring(def.subcategory or "scripted")
    local severity = tonumber(def.severity) or 1
    local lines = def.lines or {}
    local orientations = {}
    if def.mirror == false then
        orientations = { "AB" }
    else
        orientations = { "AB", "BA" }
    end

    local count = 0
    local variantCount = maxVariantCount(lines)

    for v = 1, variantCount do
        for o = 1, #orientations do
            local orient = orientations[o]
            local sceneId = "pack_" .. safeId(category) .. "_" .. safeId(subcategory)
                .. "_script_" .. tostring(v) .. "_" .. string.lower(orient)

            local sceneLines = {}
            for i = 1, #lines do
                local sourceLine = lines[i] or {}
                local role = tostring(sourceLine.role or ((i % 2 == 1) and "spouseA" or "spouseB"))
                if orient == "BA" then role = mirrorRole(role) end
                sceneLines[#sceneLines + 1] = {
                    speaker = role,
                    lineId = sceneId .. "_line_" .. tostring(i),
                    idea = category .. "_" .. subcategory .. "_line_" .. tostring(i),
                    text = variantAt(sourceLine.variants, v)
                }
            end

            local ok, reason = WolfBond.ChatterFramework.registerScene(sceneId, {
                category = category,
                subcategory = subcategory,
                severity = severity,
                source = "WolfBond_ChatterPack_WeatherEnvironmentSafeIdle",
                pack = "weather_environment_safe_idle",
                addressTone = def.addressTone,
                speakerPattern = def.speakerPattern or "either_spouse",
                cooldownMinutes = tonumber(def.cooldownMinutes) or 720,
                ideaCooldownMinutes = tonumber(def.ideaCooldownMinutes) or tonumber(def.cooldownMinutes) or 720,
                timingMode = "fixed",
                startDelayTicks = tonumber(def.startDelayTicks) or 45,
                lineSpacingTicks = tonumber(def.lineSpacingTicks) or 175,
                pauseAfter = tonumber(def.pauseAfter) or 140,
                adultPartnerOnly = def.adultPartnerOnly == true,
                familyCareAllowed = def.familyCareAllowed == true,
                neverIntimacy = def.neverIntimacy == true,
                nonExplicit = def.nonExplicit == true,
                lines = sceneLines
            })

            if ok == true then
                count = count + 1
                Pack.registeredScenes[#Pack.registeredScenes + 1] = sceneId
            else
                print("WolfBond_ChatterPack_WeatherEnvironmentSafeIdle: registerScriptedScene failed scene=" .. tostring(sceneId) .. " reason=" .. tostring(reason))
            end
        end
    end

    Pack.registeredSets[#Pack.registeredSets + 1] = {
        category = category,
        subcategory = subcategory,
        severity = severity,
        scenes = count
    }
    log("registered scripted set category=" .. category .. " subcategory=" .. subcategory .. " severity=" .. tostring(severity) .. " scenes=" .. tostring(count))
    return count
end

local dialogueSets = {
    {
        category = "weather_body",
        subcategory = "hot_weather_overheating",
        severity = 2,
        addressTone = "survival_need",
        cooldownMinutes = 90,
        ideaCooldownMinutes = 90,
        speakerPattern = "either_spouse",
        menuLabel = "Weather: Hot / Overheating",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "God, it's hot.",
            "I'm sweating through everything, {partner}.",
            "We need shade or water soon."
        },
        replies = {
            "Yeah, {partner}, don't push too hard.",
            "Let's get inside if we can.",
            "Drink something before you drop."
        }
    },
    {
        category = "weather_body",
        subcategory = "cold_weather_freezing",
        severity = 2,
        addressTone = "survival_need",
        cooldownMinutes = 90,
        ideaCooldownMinutes = 90,
        speakerPattern = "either_spouse",
        menuLabel = "Weather: Cold / Freezing",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "I can't feel my fingers.",
            "It's freezing out here, {partner}.",
            "We need heat before this gets worse."
        },
        replies = {
            "Come here, {partner}. Stay close.",
            "We'll find a fire or get inside.",
            "Keep moving. Don't let yourself lock up."
        }
    },
    {
        category = "weather_body",
        subcategory = "rain_soaked_miserable",
        severity = 2,
        addressTone = "survival_need",
        cooldownMinutes = 90,
        ideaCooldownMinutes = 90,
        speakerPattern = "either_spouse",
        menuLabel = "Weather: Rain Soaked",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "I am soaked through.",
            "This rain is getting old, {partner}.",
            "Everything I own feels wet."
        },
        replies = {
            "Yeah, we need somewhere dry.",
            "Come on, {partner}. Roof first.",
            "We'll warm up once we're inside."
        }
    },
    {
        category = "weather_body",
        subcategory = "storm_thunder",
        severity = 2,
        addressTone = "survival_need",
        cooldownMinutes = 120,
        ideaCooldownMinutes = 120,
        speakerPattern = "either_spouse",
        menuLabel = "Weather: Storm / Thunder",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "That thunder sounded close.",
            "I hate storms like this, {partner}.",
            "Hard to hear anything over this."
        },
        replies = {
            "Stay close. We'll keep eyes open.",
            "Yeah, {partner}, I don't like it either.",
            "Then we move careful and slow."
        }
    },
    {
        category = "weather_body",
        subcategory = "heat_source_campfire_comfort",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 480,
        ideaCooldownMinutes = 480,
        speakerPattern = "either_spouse",
        menuLabel = "Weather: Heat Source / Campfire",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Oh, that's better.",
            "Come here. You're stealing my warm spot.",
            "I could stand here all night."
        },
        replies = {
            "Scoot over, I'm stealing some heat.",
            "Yeah, that feels good.",
            "Stay. I like you right there."
        }
    },
    {
        category = "environment_location",
        subcategory = "outdoors_too_long",
        severity = 1,
        addressTone = "survival_need",
        cooldownMinutes = 360,
        ideaCooldownMinutes = 360,
        speakerPattern = "either_spouse",
        menuLabel = "Environment: Outdoors Too Long",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "We've been outside too long.",
            "I need walls for a minute, {partner}.",
            "Feels like the whole world is watching us out here."
        },
        replies = {
            "Yeah, let's find somewhere with a door.",
            "I know. Roof, walls, then breathe.",
            "Come on, {partner}. We'll duck inside soon."
        }
    },
    {
        category = "environment_location",
        subcategory = "indoors_safe_shelter",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 480,
        ideaCooldownMinutes = 480,
        speakerPattern = "either_spouse",
        menuLabel = "Environment: Indoors / Shelter",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Okay. Walls. And you. Better.",
            "I can unclench a little in here.",
            "Come here, {partner_soft}. No jobs for ten seconds."
        },
        replies = {
            "Yeah. Door shut. Come stand by me.",
            "Stay close. We'll look around once.",
            "One second. I want you near me first."
        }
    },
    {
        category = "environment_location",
        subcategory = "dark_room_poor_visibility",
        severity = 2,
        addressTone = "combat_warning",
        cooldownMinutes = 240,
        ideaCooldownMinutes = 240,
        speakerPattern = "either_spouse",
        menuLabel = "Environment: Dark Room",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Can't see a damn thing in here.",
            "{partner}, stay close. It's too dark.",
            "I don't like blind corners."
        },
        replies = {
            "Slow steps.",
            "I'm right here, {partner_affectionate}.",
            "Check the floor before you move."
        }
    },
    {
        category = "environment_location",
        subcategory = "corpse_house_bad_interior",
        severity = 2,
        addressTone = "hygiene",
        cooldownMinutes = 480,
        ideaCooldownMinutes = 480,
        speakerPattern = "either_spouse",
        menuLabel = "Environment: Corpse House",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Oh, this place is bad.",
            "That smell hit me in the teeth.",
            "Someone died in here, {partner}."
        },
        replies = {
            "Don't breathe too deep.",
            "Quick look, then we leave.",
            "Yeah. Keep your hands off anything wet."
        }
    },
    {
        category = "environment_location",
        subcategory = "woods_deep_trees",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "either_spouse",
        menuLabel = "Environment: Woods / Trees",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Quiet out here.",
            "The trees make me feel hidden, at least.",
            "I keep expecting something to come out of the brush."
        },
        replies = {
            "Quiet's good. Still watching, though.",
            "Stay near me, {partner}.",
            "Yeah. Woods have their own kind of creepy."
        }
    },
    {
        category = "safe_idle",
        subcategory = "quiet_idle_no_zombies",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "either_spouse",
        menuLabel = "Safe Idle: No Zombies Nearby",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "It's quiet for once, {partner}.",
            "No deadheads. No jobs. Just you.",
            "I forgot quiet could feel this good with you in it."
        },
        replies = {
            "Don't jinx it.",
            "Yeah. I'll take one minute of you.",
            "Come here, then, {partner_soft}. Just for a second."
        }
    },
    {
        category = "safe_idle",
        subcategory = "safehouse_night",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 1440,
        ideaCooldownMinutes = 1440,
        speakerPattern = "either_spouse",
        menuLabel = "Safe Idle: Safehouse Night",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Night feels better when I know where you are.",
            "Door's shut. Come sit down before you invent another job.",
            "I like hearing you in the next room. Means you're still mine to annoy."
        },
        replies = {
            "Yeah. You make it feel like ours.",
            "For now, I've got what I want.",
            "Where else would I be?"
        }
    },
    {
        category = "safe_idle",
        subcategory = "rain_at_window_indoors",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 1440,
        ideaCooldownMinutes = 1440,
        speakerPattern = "either_spouse",
        menuLabel = "Safe Idle: Rain at Window",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = false,
        nonExplicit = false,
        initials = {
            "Rain sounds nicer from this side of the wall.",
            "Could almost be one of those nights we wasted doing nothing.",
            "Just rain. Sit with me before it remembers to be awful."
        },
        replies = {
            "Yeah. No screaming, no banging. I'll take it.",
            "Almost.",
            "Come here. I saved the good side for you."
        }
    }
}


local scriptedSets = {
    {
        category = "safe_idle",
        subcategory = "relationship_reassurance",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "either_spouse",
        menuLabel = "Safe Idle: Love Reassurance",
        adultPartnerOnly = true,
        familyCareAllowed = false,
        neverIntimacy = true,
        nonExplicit = true,
        lines = {
            { role = "spouseA", variants = {
                "Still picking me?",
                "Still glad you got stuck with me?",
                "Still glad it's me?"
            } },
            { role = "spouseB", variants = {
                "Every time.",
                "Obviously.",
                "Not about you.",
                "I'd pick you again. Even knowing all your nonsense."
            } },
            { role = "spouseA", variants = {
                "What if I get all scarred up?",
                "What if I get old and weird?",
                "What if all this changes me?"
            } },
            { role = "spouseB", variants = {
                "You think a scar is getting rid of me?",
                "I want you. The whole annoying package.",
                "Then I'll keep choosing whoever you become."
            } },
            { role = "spouseA", variants = {
                "Yeah?",
                "Even me like this?",
                "You must really want me, huh?"
            } },
            { role = "spouseB", variants = {
                "Embarrassingly much.",
                "Enough to keep following you around the apocalypse.",
                "There you are. That's the part I care about."
            } }
        }
    },
    {
        category = "safe_idle",
        subcategory = "future_loss_reflection",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 720,
        ideaCooldownMinutes = 720,
        speakerPattern = "either_spouse",
        menuLabel = "Safe Idle: Thinking Quietly",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = true,
        nonExplicit = true,
        lines = {
            { role = "spouseA", variants = {
                "Where'd you go just now?",
                "That face means your brain is somewhere else.",
                "Hey. Come back to me a second."
            } },
            { role = "spouseB", variants = {
                "Nothing bad. Just thinking.",
                "You ever miss just... us before all this?",
                "I was thinking about those dumb drives where we talked about everything."
            } },
            { role = "spouseA", variants = {
                "Yeah. I miss that too.",
                "We can still talk, {partner}. I'm right here.",
                "Start anywhere. I'm listening."
            } },
            { role = "spouseB", variants = {
                "Okay. Then sit with me a while.",
                "I still like hearing what's in your head.",
                "There's still you. I still want all of you."
            } }
        }
    },
    {
        category = "safe_idle",
        subcategory = "intimate_memory_callback",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 1440,
        ideaCooldownMinutes = 1440,
        speakerPattern = "either_spouse",
        menuLabel = "Safe Idle: Private Memory",
        adultPartnerOnly = true,
        familyCareAllowed = false,
        neverIntimacy = true,
        nonExplicit = true,
        lines = {
            { role = "spouseA", variants = {
                "Do you remember that time we...",
                "I'm thinking about when we...",
                "I just thought about how you..."
            } },
            { role = "spouseB", variants = {
                "Oh my God, yeah, that was wild.",
                "So many people saw us.",
                "That was just so intense."
            } },
            { role = "spouseA", variants = {
                "You know?",
                "You were so into me.",
                "Still works on me, apparently."
            } },
            { role = "spouseB", variants = {
                "Exactly.",
                "Different world. Same idiots.",
                "Yeah. I still look at you like that."
            } }
        }
    },
    {
        category = "safe_idle",
        subcategory = "friends_family_missing",
        severity = 2,
        addressTone = "bond_separation",
        cooldownMinutes = 1440,
        ideaCooldownMinutes = 1440,
        speakerPattern = "either_spouse",
        menuLabel = "Safe Idle: Friends and Family",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = true,
        nonExplicit = true,
        lines = {
            { role = "spouseA", variants = {
                "Our friends...",
                "Our families...",
                "Our co-workers..."
            } },
            { role = "spouseB", variants = {
                "It's too hard to think about.",
                "I wonder what happened to them.",
                "I hope they're making it."
            } },
            { role = "spouseA", variants = {
                "I don't know.",
                "It's hard to say.",
                "I wish we knew."
            } },
            { role = "spouseB", variants = {
                "Can't shake that feeling, though.",
                "Yeah...",
                "I miss them, too."
            } }
        }
    },
    {
        category = "safe_idle",
        subcategory = "outbreak_origin_questions",
        severity = 1,
        addressTone = "comfort_private",
        cooldownMinutes = 1440,
        ideaCooldownMinutes = 1440,
        speakerPattern = "either_spouse",
        menuLabel = "Safe Idle: What Happened",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = true,
        nonExplicit = true,
        lines = {
            { role = "spouseA", variants = {
                "What do you think happened?",
                "How'd we get to this point?",
                "Wonder if it's the whole world now."
            } },
            { role = "spouseB", variants = {
                "Some lab maybe?",
                "Some new plague?",
                "From animals maybe?"
            } },
            { role = "spouseA", variants = {
                "I don't even know if that matters anymore.",
                "Wonder if anyone is left who can figure it out.",
                "Even if the answer was in front of us... I wouldn't recognize it."
            } },
            { role = "spouseB", variants = {
                "All we can do is live it out.",
                "We lived somehow... everyone else...",
                "Crazy, right?"
            } }
        }
    },
    {
        category = "safe_idle",
        subcategory = "apology_regret",
        severity = 2,
        addressTone = "comfort_private",
        cooldownMinutes = 1440,
        ideaCooldownMinutes = 1440,
        speakerPattern = "either_spouse",
        menuLabel = "Safe Idle: Apology and Regret",
        adultPartnerOnly = true,
        familyCareAllowed = false,
        neverIntimacy = true,
        nonExplicit = true,
        lines = {
            { role = "spouseA", variants = {
                "Hey. I know I was a pain in the ass sometimes.",
                "I wish I could take back some of the dumb little fights.",
                "I could've reached for you more."
            } },
            { role = "spouseB", variants = {
                "What do you mean, {partner}?",
                "Why? What about?",
                "Oh? Like what?"
            } },
            { role = "spouseA", variants = {
                "Stuff we used to argue about.",
                "Stupid bickering, nitpicking, nagging.",
                "All the small meaningless things we got into it about."
            } },
            { role = "spouseB", variants = {
                "Yeah. We were married, not enlightened.",
                "Hey. We both missed each other sometimes. We're here now.",
                "Come here. I'm still choosing you."
            } },
            { role = "spouseA", variants = {
                "I know. I just don't want to waste the little things anymore.",
                "I want the stupid talks. The car rides. All of it.",
                "I keep noticing you again. I don't want to stop."
            } },
            { role = "spouseB", variants = {
                "Yeah.",
                "I get it. Come sit by me.",
                "Me too. So keep reaching for me."
            } }
        }
    },
    {
        category = "safe_idle",
        subcategory = "old_world_luxuries",
        severity = 1,
        addressTone = "playful",
        cooldownMinutes = 1440,
        ideaCooldownMinutes = 1440,
        speakerPattern = "either_spouse",
        menuLabel = "Safe Idle: Old-World Luxuries",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = true,
        nonExplicit = true,
        openers = {
            "What do you miss most?",
            "What do you wish was still easy?",
            "If you could have anything right now..."
        },
        reactions = {
            "Yeah?",
            "Really?",
            "Okay, I can see that.",
            "Oh, absolutely.",
            "That's your pick?"
        },
        closings = {
            "I get that.",
            "Okay, now I want it too.",
            "Yeah... that sounds ridiculously good.",
            "I'd take that in a heartbeat."
        },
        branches = {
            {
                id = "restaurant",
                want = "A real restaurant meal.",
                reasons = {
                    "Somebody else cooks, somebody else does the dishes. That's luxury now.",
                    "I want a menu, a booth, and absolutely no responsibility for cleanup."
                }
            },
            {
                id = "room_service",
                want = "Room service.",
                reasons = {
                    "Food shows up at the door and we don't even have to put shoes on.",
                    "Clean sheets, a tray of food, and no dishes afterward. Perfect."
                }
            },
            {
                id = "full_grocery_store",
                want = "A grocery store with full shelves.",
                reasons = {
                    "Just choosing what we want without counting cans would feel unreal.",
                    "I miss being annoyed by having too many choices."
                }
            },
            {
                id = "delivery",
                want = "Delivery.",
                reasons = {
                    "Dinner arriving while we stay on the couch sounds impossibly fancy now.",
                    "Paying somebody else to bring food to us? I'd feel like royalty."
                }
            },
            {
                id = "movie_theater",
                want = "A movie theater.",
                reasons = {
                    "Bad popcorn, a dark room, and two hours where nothing is our problem.",
                    "I want the biggest annoyance to be somebody talking behind us."
                }
            },
            {
                id = "road_trip",
                want = "A road trip just for fun.",
                reasons = {
                    "Driving because we want to, not because something is chasing us.",
                    "Open gas stations, dumb snacks, and nowhere we actually have to be."
                }
            },
            {
                id = "hot_shower",
                want = "A long, stupidly hot shower.",
                reasons = {
                    "Hot water that stays hot. No buckets, no rationing, no hurry.",
                    "I'd stand there until my fingers wrinkled and feel zero guilt about it."
                }
            },
            {
                id = "lazy_morning",
                want = "A lazy Sunday morning.",
                reasons = {
                    "Coffee, clean clothes, and no watch shifts. Just us wasting time.",
                    "No inventory, no barricades, no plan. I miss having nothing to do."
                }
            }
        }
    },
    {
        category = "safe_idle",
        subcategory = "unchanged_absurdities",
        severity = 1,
        addressTone = "playful",
        cooldownMinutes = 1440,
        ideaCooldownMinutes = 1440,
        speakerPattern = "either_spouse",
        menuLabel = "Safe Idle: Still Sucks",
        adultPartnerOnly = false,
        familyCareAllowed = false,
        neverIntimacy = true,
        nonExplicit = true,
        lines = {
            { role = "spouseA", variants = {
                "What still sucks now that the world is ending?",
                "What didn't change after the outbreak?",
                "What got worse after this started?"
            } },
            { role = "spouseB", variants = {
                "Traffic, for sure.",
                "Some people were already like that.",
                "There's still a line at the DMV. Same exact one.",
                "Still can't get on a plane.",
                "Food quality at some places is about the same."
            } },
            { role = "spouseA", variants = {
                "Ha!",
                "*giggles*",
                "Right?",
                "Oh my God, I know."
            } }
        }
    }
}



local function getDialogueSetCount()
    return #(dialogueSets or {}) + #(scriptedSets or {})
end

local function getDialogueSet(idx)
    idx = tonumber(idx or 0) or 0
    if idx >= 1 and idx <= #(dialogueSets or {}) then
        return dialogueSets[idx]
    end
    local scriptedIdx = idx - #(dialogueSets or {})
    if scriptedIdx >= 1 and scriptedIdx <= #(scriptedSets or {}) then
        return scriptedSets[scriptedIdx]
    end
    return nil
end

function Pack.registerAll()
    Pack.registeredScenes = {}
    Pack.registeredSets = {}

    local total = 0
    for i = 1, #dialogueSets do
        total = total + registerPairSet(dialogueSets[i])
    end
    for i = 1, #scriptedSets do
        total = total + registerScriptedSet(scriptedSets[i])
    end

    print("WolfBond_ChatterPack_WeatherEnvironmentSafeIdle: registered sets=" .. tostring(getDialogueSetCount()) .. " scenes=" .. tostring(total))
    return total
end

function Pack.play(category, subcategory, severity)
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.playByCategory then
        print("WolfBond_ChatterPack_WeatherEnvironmentSafeIdle: play failed reason=missing_chatter_framework")
        return false, "missing_chatter_framework"
    end
    return WolfBond.ChatterFramework.playByCategory(category, subcategory, severity, {
        clearExisting = true,
        ignoreIdeaCooldown = true,
        startDelayTicks = 35
    })
end

function Pack.playIndex(idx)
    local def = getDialogueSet(idx)
    if not def then
        print("WolfBond_ChatterPack_WeatherEnvironmentSafeIdle: playIndex failed reason=bad_index idx=" .. tostring(idx))
        return false, "bad_index"
    end
    return Pack.play(def.category, def.subcategory, def.severity)
end

function Pack.playAll()
    if WolfBond.PairedDialogue and WolfBond.PairedDialogue.clearQueue then
        WolfBond.PairedDialogue.clearQueue()
    end
    local count = 0
    for i = 1, getDialogueSetCount() do
        local ok = Pack.playIndex(i)
        if ok == true then count = count + 1 end
    end
    print("WolfBond_ChatterPack_WeatherEnvironmentSafeIdle: queued all tests count=" .. tostring(count))
    return count
end

function Pack.printPack()
    print("===== WolfBond_ChatterPack_WeatherEnvironmentSafeIdle =====")
    print("version=" .. tostring(Pack.version))
    print("registeredScenes=" .. tostring(#(Pack.registeredScenes or {})))
    for i = 1, #(Pack.registeredSets or {}) do
        local set = Pack.registeredSets[i]
        print("set category=" .. tostring(set.category)
            .. " subcategory=" .. tostring(set.subcategory)
            .. " severity=" .. tostring(set.severity)
            .. " scenes=" .. tostring(set.scenes))
    end
    print("===== End WolfBond_ChatterPack_WeatherEnvironmentSafeIdle =====")
end

function Pack.onFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if WolfBond.Config.chatterPackWeatherEnvironmentSafeIdleContext ~= true then return end
    if not context or not context.addOption then return end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.getActivePair or not WolfBond.ChatterFramework.getActivePair() then return end

    local root = context:addOption("Dialogue Debug: Weather + Environment", nil, nil)
    if root and ISContextMenu and ISContextMenu.getNew and context.addSubMenu then
        local sub = ISContextMenu:getNew(context)
        context:addSubMenu(root, sub)
        for i = 1, getDialogueSetCount() do
            local idx = i
            local def = getDialogueSet(i)
            sub:addOption(tostring(def.menuLabel or (def.category .. ": " .. def.subcategory)), nil, function() Pack.playIndex(idx) end)
        end
        sub:addOption("Run ALL Tests in This Pack", nil, function() Pack.playAll() end)
        sub:addOption("Print This Pack", nil, function() Pack.printPack() end)
    else
        context:addOption("Dialogue Debug: Weather + Environment: Run All", nil, function() Pack.playAll() end)
    end
end

Pack.registerAll()

if Events and Events.OnFillWorldObjectContextMenu and not Pack.contextRegistered then
    -- polished: debug/test context menu registration removed
    Pack.contextRegistered = true
end
