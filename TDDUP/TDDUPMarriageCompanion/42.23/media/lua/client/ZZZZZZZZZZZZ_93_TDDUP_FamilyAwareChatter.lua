-- HF67G3H Family-Aware Chatter
--
-- This is NOT a second ambient dialogue scheduler.
-- Existing ChatterTriggers/ChatterFramework still decide when/why a conversation
-- happens. This component only transforms an already-selected adult scene when
-- a live age-3..18 child is close enough to naturally join it.

WolfBond = WolfBond or {}
WolfBond.FamilyDialogueAugmenter = WolfBond.FamilyDialogueAugmenter or {}
local F = WolfBond.FamilyDialogueAugmenter

F.VERSION = "0.1.3-v1.1.23-family-scene-privacy"
F.enabled = true
F.radius = 8.0
F.generalJoinChance = 68
F.safeIdleJoinChance = 55
F.criticalJoinChance = 100
F._joined = tonumber(F._joined) or 0
F._skippedChance = tonumber(F._skippedChance) or 0
F._lastScene = F._lastScene or nil
F._lastBand = F._lastBand or nil
F._lastReason = F._lastReason or nil
F._lastChild = F._lastChild or nil

local function safe(label, fn, fallback)
    local ok,a,b,c = pcall(fn)
    if ok then
        if a == nil then return fallback,b,c end
        return a,b,c
    end
    return fallback
end


-- HF67G3L.3: Build 42/Kahlua can expose age values as java.lang.Double.
-- Never pass Java numeric wrappers directly to Lua tonumber().
local function num(value, fallback)
    if value == nil then return fallback end
    if type(value) == "number" then return value end
    local okText, text = pcall(tostring, value)
    if not okText or text == nil then return fallback end
    local okNum, n = pcall(tonumber, text)
    if okNum and n ~= nil then return n end
    return fallback
end

local function md(actor)
    if not actor or not actor.getModData then return nil end
    return safe("getModData", function() return actor:getModData() end, nil)
end

local function isChild(actor)
    local m = md(actor)
    return m and (
        m.WolfBondFamilyRole == "child"
        or m.familyRole == "child"
        or m.WolfBondChildActor == true
        or m.WolfBondDescendant == true
        or m.WolfBondP35JPartyStyleChild == true
        or m.WolfBondChildID ~= nil
        or m.WolfBondChildId ~= nil
        or m.TDDUPHF67GAutoChild == true
    ) or false
end

-- v1.1.23: cached children must still exist in-world and be alive.
-- A stale IsoPlayer shell can retain a valid name/position after despawning.
local function childInWorld(actor)
    if not actor or not isChild(actor) or not actor.getSquare then return false end
    if safe("child.square", function() return actor:getSquare() end, nil) == nil then return false end
    if actor.isDead and safe("child.dead", function() return actor:isDead() end, true) == true then
        return false
    end
    return true
end

function F.resolveChild()
    if F._lastChild and childInWorld(F._lastChild) then
        return F._lastChild, "cached"
    end

    if TDDUPMorph and type(TDDUPMorph.GetLastActor) == "function" then
        local a = safe("GetLastActor", function() return TDDUPMorph.GetLastActor() end, nil)
        if childInWorld(a) then
            F._lastChild = a
            return a, "GrowthMorph.lastActor"
        end
    end

    local C = WolfBondChildhood or {}
    local a = C.P35JPartyStyleChildCreatorAdoptionProbe
        and C.P35JPartyStyleChildCreatorAdoptionProbe.lastActor
        or nil
    if childInWorld(a) then
        F._lastChild = a
        return a, "P35J.lastActor"
    end

    local D = C.P35DChildIsoPlayerLaneShellRetirement
    a = D and D.activeChildActor or nil
    if childInWorld(a) then
        F._lastChild = a
        return a, "P35D.activeChildActor"
    end

    return nil, "child_not_found"
end

local function pos(actor)
    if not actor then return nil,nil,nil end
    local x = actor.getX and tonumber(tostring(
        safe("x", function() return actor:getX() end, nil))) or nil
    local y = actor.getY and tonumber(tostring(
        safe("y", function() return actor:getY() end, nil))) or nil
    local z = actor.getZ and tonumber(tostring(
        safe("z", function() return actor:getZ() end, 0))) or 0
    return x,y,z
end

local function distance(a,b)
    local ax,ay,az = pos(a)
    local bx,by,bz = pos(b)
    if not ax or not ay or not bx or not by then return math.huge end
    if math.floor(az or 0) ~= math.floor(bz or 0) then return math.huge end
    local dx,dy = ax-bx, ay-by
    return math.sqrt(dx*dx + dy*dy)
end

local function childAge(child)
    local m = md(child) or {}
    local record = m.WolfBondChildhood or m.WolfBondChildRecord or {}
    local age = num(record.ageYears or record.debugAgeYears
        or m.TDDUPGrowthMorphDebugAge, 0)

    if WolfBondChildhood
        and WolfBondChildhood.AgeStages
        and type(WolfBondChildhood.AgeStages.GetAgeFromRecord) == "function"
        and type(record) == "table" then

        age = num(safe("GetAgeFromRecord", function()
            return WolfBondChildhood.AgeStages.GetAgeFromRecord(record)
        end, age), age)
    end

    return math.floor(age), record
end

local function childName(child)
    if not child then return "kiddo" end
    if TDDUPChildIdentityNames
        and type(TDDUPChildIdentityNames.GetAddressName) == "function" then
        local value = safe("ChildIdentity.GetAddressName", function()
            return TDDUPChildIdentityNames.GetAddressName(child, true)
        end, nil)
        if value and tostring(value) ~= "" then return tostring(value) end
    end
    if child.getDescriptor then
        local d = safe("descriptor", function() return child:getDescriptor() end, nil)
        if d and d.getForename then
            local n = safe("forename", function() return d:getForename() end, nil)
            local s = string.lower(tostring(n or ""))
            if n and s ~= "" and s ~= "child" and s ~= "baby" then return tostring(n) end
        end
    end
    return "kiddo"
end

local function ageBand(age)
    if age >= 18 then return "eighteen" end
    if age >= 16 then return "older_teen" end
    if age >= 13 then return "young_teen" end
    if age >= 9 then return "older_child" end
    if age >= 6 then return "young_child" end
    if age >= 3 then return "little_child" end
    return nil
end

local excludedCategories = {
    bathroom = true,
    cycle_support = true,
    pregnancy_support = true,
    baby_family_care = true,
    wif_comfort = true,
}

local excludedSubcategories = {
    intimate_memory_callback = true,
    quiet_affection = true,
    unsafe_no_privacy = true,
}

local categoryTheme = {
    combat = "danger",
    injury = "injury",
    survival_need = "survival",
    hygiene = "care",
    sickness_mood = "care",
    crafting_building = "learning",
    farming_animals = "learning",
    environment_location = "environment",
    safe_idle = "reflection",
    weather_body = "survival",
    looting_scavenging = "learning",
    milestones_memory = "reflection",
    food_meals = "home",
    sleep_rest = "home",
    vehicle_travel = "travel",
    bond = "family",
}

local childLines = {
    danger = {
        little_child = {
            "Are we okay?",
            "I'm staying close.",
            "I don't like them."
        },
        young_child = {
            "I'll stay between you.",
            "Tell me where to stand.",
            "I see them. I'm staying close."
        },
        older_child = {
            "I'll keep close and watch behind us.",
            "I know the drill. Stay together.",
            "Tell me if we need to move."
        },
        young_teen = {
            "I'll keep my head down and stay with you.",
            "I'm watching our way out.",
            "Say when we move."
        },
        older_teen = {
            "I've got our retreat route. Don't split up.",
            "I'll cover the safe side and stay out of the way.",
            "I see the pressure. We move together."
        },
        eighteen = {
            "I've got the safe side. Call it if we need to move.",
            "I'll watch our exit. Handle what's in front of you.",
            "Understood. We stay together."
        },
    },

    injury = {
        little_child = {
            "Are you hurt?",
            "Please be okay.",
            "Do you need a bandage?"
        },
        young_child = {
            "Tell me what I can bring.",
            "I can get the clean bandages.",
            "Is there something safe I can do?"
        },
        older_child = {
            "I'll get the medical things. Tell me which ones.",
            "I'll stay calm. What do you need?",
            "I can bring supplies and keep watch."
        },
        young_teen = {
            "I'll get supplies. Tell me what not to touch.",
            "I can help from the safe side.",
            "I'll keep watch while you handle the wound."
        },
        older_teen = {
            "I'll get the kit and watch the room.",
            "Tell me what you need; I won't interfere.",
            "I'll handle supplies while you stabilize them."
        },
        eighteen = {
            "I'll take supplies and security. You handle the injury.",
            "I'm here. Give me a task.",
            "I'll cover the room and bring whatever you need."
        },
    },

    survival = {
        little_child = {
            "Can we get warm soon?",
            "I'm hungry too.",
            "Can we go somewhere safe?"
        },
        young_child = {
            "Can I help find what we need?",
            "We should save some for later too.",
            "I can carry the light stuff."
        },
        older_child = {
            "Let's check what we have before we use more.",
            "I can help sort food, water, and warm clothes.",
            "We should fix the need before it gets worse."
        },
        young_teen = {
            "I'll check supplies while you decide where we stop.",
            "We can solve this before it becomes a bigger problem.",
            "I'll take inventory."
        },
        older_teen = {
            "I'll check reserves and the nearest safe option.",
            "We should handle this now instead of paying for it later.",
            "I'll work the supply side."
        },
        eighteen = {
            "I'll check reserves and options. We'll make a plan.",
            "Agreed. Let's fix the need before we move on.",
            "I'll handle inventory; you handle the route."
        },
    },

    care = {
        little_child = {
            "Do you feel bad?",
            "Can I get you something?",
            "I can stay quiet."
        },
        young_child = {
            "I'll give you some room.",
            "Tell me if you need water.",
            "I can help with the easy things."
        },
        older_child = {
            "Rest if you need it. I'll keep things quiet.",
            "I can bring water or clean things.",
            "Tell me what would actually help."
        },
        young_teen = {
            "I'll handle a few things while you recover.",
            "Don't push through it just because we're watching.",
            "I can take some of the small jobs."
        },
        older_teen = {
            "I'll cover the routine work. Take care of yourself.",
            "Tell me what needs handling while you recover.",
            "I can keep things moving without making this worse."
        },
        eighteen = {
            "I'll take over the routine work. Recover properly.",
            "I've got the small jobs. Focus on getting better.",
            "Say what needs doing and I'll handle my share."
        },
    },

    learning = {
        little_child = {
            "Can I watch?",
            "What are you making?",
            "Can I help a little?"
        },
        young_child = {
            "Show me the safe part.",
            "I want to learn how you do that.",
            "Can I help with the easy step?"
        },
        older_child = {
            "Show me why you do it that way.",
            "I can sort or carry while you work.",
            "Let me try the safe part after you show me."
        },
        young_teen = {
            "Walk me through the part that matters.",
            "I think I understand the order. Let me check.",
            "Give me a supervised step."
        },
        older_teen = {
            "Let me take one part of the job.",
            "I want to understand the failure points, not just copy you.",
            "I'll do the setup if you check my work."
        },
        eighteen = {
            "Give me a section of the job and check the result.",
            "I can take responsibility for part of this now.",
            "Let's split the work and compare what we did."
        },
    },

    environment = {
        little_child = {
            "I don't like this place.",
            "Can we stay close?",
            "Is this place safe?"
        },
        young_child = {
            "This place feels wrong.",
            "Where do you want me to stay?",
            "I noticed that too."
        },
        older_child = {
            "We should keep track of the way back out.",
            "I'll stay alert. This place has bad sight lines.",
            "I can watch the route we came in."
        },
        young_teen = {
            "The environment is telling us something. We should listen.",
            "I'll keep track of exits and landmarks.",
            "We shouldn't ignore what feels off here."
        },
        older_teen = {
            "I'll mark the safest way back out.",
            "Visibility and exits first. Then we decide if we stay.",
            "I agree. This place changes how we should move."
        },
        eighteen = {
            "I'll track exits and our fallback route.",
            "Agreed. We adjust the plan to the location.",
            "I'll take the environment side of the assessment."
        },
    },

    reflection = {
        little_child = {
            "Was it different before?",
            "I like when you tell me stories.",
            "Were you together then too?"
        },
        young_child = {
            "What was it like before all this?",
            "I want to remember that story.",
            "Did you think life would be like this?"
        },
        older_child = {
            "It's strange hearing about things I barely remember.",
            "Those stories make the old world feel real.",
            "I think I understand why you miss it."
        },
        young_teen = {
            "I get why those memories matter more now.",
            "Sometimes I wonder what I would have been like before this.",
            "You two remember a world I mostly know through stories."
        },
        older_teen = {
            "I think the stories are part of how we keep a family history.",
            "I miss things I hardly got the chance to know.",
            "It's good to remember something besides survival."
        },
        eighteen = {
            "Those memories are part of my history too, even if I inherited them from you.",
            "I want us to keep the old stories without living only in them.",
            "Maybe surviving is also deciding what memories we carry forward."
        },
    },

    home = {
        little_child = {
            "Can I have some too?",
            "Are we resting now?",
            "Can we all stay here?"
        },
        young_child = {
            "Can I help set things out?",
            "I like when we eat together.",
            "Maybe we should all rest while it's quiet."
        },
        older_child = {
            "I'll help with the food and cleanup.",
            "We should use the quiet while we have it.",
            "Eating together still feels normal."
        },
        young_teen = {
            "I'll handle cleanup if you handle the food.",
            "We should actually rest instead of just talking about it.",
            "A real meal and some sleep would do all of us good."
        },
        older_teen = {
            "I'll take my share of the meal and cleanup work.",
            "Let's use the safe window to recover properly.",
            "I'll help make this feel like a home, not just a stop."
        },
        eighteen = {
            "I'll take part of the meal and cleanup. Split the work.",
            "Agreed. Recovery is part of the plan, not wasted time.",
            "I'll handle my share. Let's make the safe time count."
        },
    },

    travel = {
        little_child = {
            "Are we there soon?",
            "I'm staying with you.",
            "Tell me when it's safe to move."
        },
        young_child = {
            "I'll keep my things together.",
            "Tell me if the route changes.",
            "I'll stay ready when we stop."
        },
        older_child = {
            "I'll watch for landmarks and blocked roads.",
            "Let me know if you want me checking the map.",
            "I'll keep track of what we pass."
        },
        young_teen = {
            "I'll watch the route and call out anything useful.",
            "If we detour, I can keep track of the old route.",
            "I'll stay alert instead of zoning out."
        },
        older_teen = {
            "I'll help navigate and watch our fuel stops.",
            "I can track the detour while you focus on driving.",
            "I'll keep an eye on route options."
        },
        eighteen = {
            "I'll navigate and keep track of fuel and fallback routes.",
            "I'll take route planning while you focus on the road.",
            "I've got navigation. Call out anything you want double-checked."
        },
    },

    family = {
        little_child = {
            "We're all together.",
            "I like us together.",
            "You're both staying, right?"
        },
        young_child = {
            "We're still a team.",
            "I know where I belong.",
            "I'm glad we're all here."
        },
        older_child = {
            "Whatever happens, we're still family.",
            "I think I understand what you mean about choosing each other.",
            "The three of us have been through a lot."
        },
        young_teen = {
            "I notice how hard you both work to keep us together.",
            "Family feels more like something we do than something we say.",
            "I know this doesn't stay together by accident."
        },
        older_teen = {
            "You've both taught me what commitment looks like when it's difficult.",
            "I know being a family takes work. I see it.",
            "Whatever changes, I want to carry the good parts of this with me."
        },
        eighteen = {
            "I'm old enough to understand how much work this family took.",
            "I want to build my own life without losing where I came from.",
            "Growing up changes my role here, not the fact that we're family."
        },
    },
}

local adultTails = {
    danger = function(n) return n .. ", stay with us and keep to the safe side." end,
    injury = function(n) return n .. ", stay close and let us handle the injury." end,
    survival = function(n) return "We'll sort it out together, " .. n .. "." end,
    care = function(n) return n .. ", give us a little room and we'll take care of this." end,
    learning = function(n) return n .. ", you can watch the safe part." end,
    environment = function(n) return n .. ", stay close while we check the area." end,
    reflection = function(n) return n .. ", you're part of this story too." end,
    home = function(n) return n .. ", we'll make sure you're taken care of too." end,
    travel = function(n) return n .. ", stay ready and keep close when we stop." end,
    family = function(n) return n .. ", this includes you too." end,
}

local function cloneLine(line)
    local out = {}
    for k,v in pairs(line or {}) do out[k]=v end
    return out
end

local function cloneScene(scene)
    local out = {}
    for k,v in pairs(scene or {}) do out[k]=v end
    out.lines = {}
    for i=1,#(scene.lines or {}) do
        out.lines[i] = cloneLine(scene.lines[i])
    end
    return out
end

local function choose(list)
    if type(list) ~= "table" or #list == 0 then return nil end
    if #list == 1 then return list[1] end
    if ZombRand then
        local ok,n = pcall(function() return ZombRand(#list) end)
        if ok and tonumber(n) then return list[(tonumber(n) or 0)+1] end
    end
    return list[1]
end

local function percent(chance)
    chance = math.max(0, math.min(100, tonumber(chance) or 0))
    if chance >= 100 then return true end
    if chance <= 0 then return false end
    if ZombRand then
        local ok,n = pcall(function() return ZombRand(100) end)
        if ok and tonumber(n) then return tonumber(n) < chance end
    end
    return true
end

local function pairActors(pairRecord)
    local PD = WolfBond.PairedDialogue
    if not PD or type(PD.resolveSpeaker) ~= "function" then
        return nil,nil
    end
    local a = select(1, PD.resolveSpeaker(pairRecord, "spouseA"))
    local b = select(1, PD.resolveSpeaker(pairRecord, "spouseB"))
    return a,b
end

local function joinChance(scene)
    local cat = tostring(scene.category or "")
    if cat == "combat" or cat == "injury" then return F.criticalJoinChance end
    if cat == "safe_idle" then return F.safeIdleJoinChance end
    return F.generalJoinChance
end

function F.isFamilySceneEligible(scene, pairRecord, opts)
    if F.enabled ~= true then return false, "disabled" end
    if type(scene) ~= "table" then return false, "bad_scene" end

    -- Respect authored consent/privacy flags BEFORE forced diagnostic joins.
    -- "adultPartnerOnly" wins even if "familyCareAllowed" was also set.
    if scene.adultPartnerOnly == true then
        return false, "adult_partner_only"
    end
    if scene.familyCareAllowed == false then
        return false, "family_care_disallowed"
    end
    if scene.privateScene == true or scene.intimateScene == true then
        return false, "private_scene"
    end

    local cat = tostring(scene.category or "")
    local sub = tostring(scene.subcategory or "")
    -- Unflagged bond scenes (including Phase C) are private by default.
    -- Explicit familyCareAllowed=true is required for a child to join.
    if cat == "bond" and scene.familyCareAllowed ~= true then
        return false, "bond_requires_family_opt_in"
    end
    if excludedCategories[cat] then return false, "adult_only_category:" .. cat end
    if excludedSubcategories[sub] then return false, "adult_only_subcategory:" .. sub end

    local theme = categoryTheme[cat]
    if not theme then return false, "unmapped_category:" .. cat end

    local child, source = F.resolveChild()
    if not child or not childInWorld(child) then return false, "child_missing_or_stale:" .. tostring(source) end

    local age = childAge(child)
    local band = ageBand(age)
    if not band then return false, "age_outside_3_18:" .. tostring(age) end

    local a,b = pairActors(pairRecord)
    if not a or not b then return false, "pair_actors_missing" end

    if distance(child,a) > F.radius or distance(child,b) > F.radius then
        return false, "child_not_near_pair"
    end

    if not (opts and opts.forceFamilyChild == true)
        and not percent(joinChance(scene)) then
        F._skippedChance = F._skippedChance + 1
        return false, "join_chance"
    end

    return true, {
        child = child,
        source = source,
        age = age,
        band = band,
        theme = theme,
        name = childName(child),
    }
end

function F.augmentScene(scene, pairRecord, opts)
    local eligible, detail = F.isFamilySceneEligible(scene, pairRecord, opts)
    if eligible ~= true then
        F._lastReason = tostring(detail)
        return scene, tostring(detail)
    end

    local bank = childLines[detail.theme]
    local lineBank = bank and bank[detail.band] or nil
    local childText = choose(lineBank)
    if not childText then
        return scene, "missing_child_line_bank"
    end

    local copy = cloneScene(scene)
    local original = copy.lines or {}
    if #original < 2 then return scene, "scene_too_short" end

    local first = original[1]
    local second = original[2]

    -- Child joins between the adult observation/reaction and the adult reply.
    local childLine = {
        speaker = "child",
        familyChatterChildActor = detail.child,
        lineId = tostring(scene.id or "scene") .. "_family_child",
        idea = tostring(scene.category or "family")
            .. "_" .. tostring(scene.subcategory or "general")
            .. "_child_" .. detail.band,
        text = childText,
        pauseBefore = 0,
    }

    local tailFn = adultTails[detail.theme]
    if tailFn and second and type(second.text) == "string" then
        local tail = tailFn(detail.name)
        if tail and tail ~= "" then
            second.familyAwareOriginalText = second.text
            second.text = tostring(second.text) .. " " .. tostring(tail)
            second.familyAwareAdultLine = true
        end
    end

    copy.lines = { first, childLine, second }
    for i=3,#original do copy.lines[#copy.lines+1] = original[i] end

    copy.familyAware = true
    copy.familyChildActor = detail.child
    copy.familyChildAge = detail.age
    copy.familyChildBand = detail.band
    copy.familyChildTheme = detail.theme
    copy.familyChildSource = detail.source
    copy.lineSpacingTicks = math.max(
        150, math.min(220, tonumber(copy.lineSpacingTicks) or 185))

    F._joined = F._joined + 1
    F._lastScene = tostring(scene.id or "unknown")
    F._lastBand = detail.band
    F._lastReason = "joined"

    -- Child-development participation is recorded only after the child
    -- actually speaks, not when a candidate scene is queued.
    return copy, "family_augmented"
end

function F.isChildTurnEligible(scene, pairRecord, child)
    if not scene or scene.familyAware ~= true then return false, "not_family_scene" end
    if not child or scene.familyChildActor ~= child or not childInWorld(child) then
        return false, "child_missing_or_replaced"
    end
    if ageBand(childAge(child)) == nil then return false, "child_age_ineligible" end

    local a, b = pairActors(pairRecord)
    if not a or not b then return false, "pair_actors_missing" end
    if distance(child, a) > F.radius or distance(child, b) > F.radius then
        return false, "child_moved_away"
    end

    -- The renderer looks up the live child by role at the speaking moment.
    -- Never allow a different child shell to deliver the queued child's line.
    local PD = WolfBond and WolfBond.PairedDialogue
    if PD and type(PD.resolveSpeaker) == "function" then
        local live = select(1, PD.resolveSpeaker(pairRecord, "child"))
        if live ~= child then return false, "child_role_changed" end
    end
    return true, "child_nearby"
end

function TDDUP_FamilyChatter_Status()
    local child,source = F.resolveChild()
    local age = child and childAge(child) or 0
    print("[TDDUPFamilyChatter] STATUS"
        .. " version=" .. F.VERSION
        .. " enabled=" .. tostring(F.enabled)
        .. " child=" .. tostring(child)
        .. " childSource=" .. tostring(source)
        .. " age=" .. tostring(age)
        .. " band=" .. tostring(ageBand(age))
        .. " joined=" .. tostring(F._joined)
        .. " skippedChance=" .. tostring(F._skippedChance)
        .. " lastScene=" .. tostring(F._lastScene)
        .. " lastBand=" .. tostring(F._lastBand)
        .. " lastReason=" .. tostring(F._lastReason))
    return child
end

function TDDUP_FamilyChatter_Test(category, subcategory, severity)
    if not WolfBond.ChatterFramework
        or type(WolfBond.ChatterFramework.playByCategory) ~= "function" then
        return false, "chatter_framework_missing"
    end

    local ok,why = WolfBond.ChatterFramework.playByCategory(
        tostring(category or "safe_idle"),
        tostring(subcategory or "quiet_idle_no_zombies"),
        tonumber(severity) or 1,
        {
            clearExisting = true,
            ignoreIdeaCooldown = true,
            startDelayTicks = 25,
            forceFamilyChild = true,
        })

    print("[TDDUPFamilyChatter] TEST"
        .. " category=" .. tostring(category)
        .. " subcategory=" .. tostring(subcategory)
        .. " severity=" .. tostring(severity)
        .. " ok=" .. tostring(ok)
        .. " result=" .. tostring(why))
    return ok,why
end

print("[TDDUPFamilyChatter] loaded " .. F.VERSION
    .. " scheduler=false"
    .. " existingTriggers=true"
    .. " childRole=true"
    .. " privateAdultCategoriesExcluded=true")
