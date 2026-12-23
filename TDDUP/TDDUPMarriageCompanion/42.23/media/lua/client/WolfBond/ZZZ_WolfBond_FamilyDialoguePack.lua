-- WolfBond Family Dialogue Pack
-- WolfForge v0.7
--
-- Purpose:
--   Give the Family Awareness Director richer spouse/family subtitle lines.
--   This file is dialogue-only. It does not move, animate, queue timed actions,
--   mutate models, or change pregnancy/baby/child state.

WolfBond = WolfBond or {}
WolfBond.FamilyDialoguePack = WolfBond.FamilyDialoguePack or {}

local Pack = WolfBond.FamilyDialoguePack
Pack.version = "v1.0h-family-dialogue-managed-wound-aware"

WolfBond.Config = WolfBond.Config or {}
if WolfBond.Config.familyDialoguePackEnabled == nil then WolfBond.Config.familyDialoguePackEnabled = true end
if WolfBond.Config.familyDialoguePackDebug == nil then WolfBond.Config.familyDialoguePackDebug = false end

local MEMORY_KEY = "WolfBond_FamilyDialoguePack_Memory"

local function safe(label, fn, fallback)
    local ok, a = pcall(fn)
    if ok then
        if a == nil then return fallback end
        return a
    end
    if WolfBond.Config and WolfBond.Config.familyDialoguePackDebug == true then
        print("[WolfBondFamilyDialoguePack] safe failed " .. tostring(label) .. " err=" .. tostring(a))
    end
    return fallback
end

local function n(value, fallback)
    if type(value) == "number" then return value end
    if type(value) == "string" then
        local ok, result = pcall(function() return tonumber(value) end)
        if ok and result ~= nil then return result end
    end
    local ok, text = pcall(function() return tostring(value) end)
    if ok and type(text) == "string" then
        local first = text:match("[-+]?%d+%.?%d*")
        if first then
            local parsed = tonumber(first)
            if parsed ~= nil then return parsed end
        end
    end
    return fallback or 0
end

local function memory()
    if ModData and ModData.getOrCreate then
        local data = safe("ModData.getOrCreate", function() return ModData.getOrCreate(MEMORY_KEY) end, nil)
        if type(data) == "table" then return data end
    end
    Pack.__memory = Pack.__memory or {}
    return Pack.__memory
end

local function choose(key, lines)
    if type(lines) ~= "table" or #lines == 0 then return nil end
    local mem = memory()
    local idxKey = "idx:" .. tostring(key)
    local idx = n(mem[idxKey], 0) + 1
    if idx > #lines then idx = 1 end
    mem[idxKey] = idx
    return lines[idx]
end

local function fill(text, vars)
    if not text then return nil end
    vars = vars or {}
    return (tostring(text):gsub("{([%w_]+)}", function(k)
        local v = vars[k]
        if v == nil or v == "" then return "" end
        return tostring(v)
    end))
end

local function pairDistance(snapshot)
    if snapshot and snapshot.pair then return n(snapshot.pair.distance, 0) end
    return 0
end

local function currentWeatherTag(snapshot)
    local s = snapshot and snapshot.situation or {}
    if s.storm == true then return "storm" end
    if s.raining == true then return "rain" end
    if s.cold == true then return "cold" end
    if s.hot == true then return "heat" end
    if s.dark == true then return "dark" end
    return "safe"
end

local LINES = {
    danger = {
        default = {
            "Stay sharp. Something's too close.",
            "Keep your weapon ready. I don't like this.",
            "Eyes up. We are not clear.",
            "Stay with me. We can handle this together.",
        },
    },
    medical = {
        bleeding = {
            "I'm bleeding. We need to deal with it now.",
            "That's blood. Don't push past this.",
            "We need bandages before this gets worse.",
        },
        bite_wound = {
            "I was bitten. Don't ignore this.",
            "This bite needs checking right now.",
            "I need you calm, but I need you to look at this.",
        },
        severe_injury = {
            "I need a medical check.",
            "Something feels wrong. Please check me.",
            "We should stop and check my condition.",
        },
        current_wound = {
            "I found an injury. We should handle it before it gets worse.",
            "This is an actual wound. I need first aid when it's safe.",
            "I need you to check this injury.",
        },
        managed_wound_followup = {
            "The dressing needs a check, but it's not a panic switch.",
            "This is already treated. Let's monitor the dressing when we have a safe moment.",
            "It is sore, but the wound is covered. Just keep an eye on it.",
        },
        managed_wound_monitor = {
            "It's bandaged. I'm okay for now.",
            "The wound is handled. I'll let you know if it changes.",
            "It still hurts, but it is covered and under control.",
        },
        pain_no_wound = {
            "I'm hurting, but I don't see a wound. Let's slow down and monitor it.",
            "Pain's there, but I don't see anything to bandage.",
            "I feel sore. I need a breather, not a panic switch.",
        },
        reduced_health_no_wound = {
            "I feel run down, but I don't see a wound.",
            "Something knocked me down a bit. Let's watch it before we assume first aid.",
            "I need to take it easier for a moment.",
        },
        sickness_or_exposure = {
            "I don't feel right. Let's keep an eye on it.",
            "Something feels off. I need a medical check when it's safe.",
            "I'm not hurt, but I don't feel okay.",
        },
        medical_attention = {
            "I need a medical check when we have a safe moment.",
            "Let's check my condition before this gets worse.",
            "Something is off. We should watch it.",
        },
        default = {
            "Someone needs a medical check.",
            "We should check our condition before moving on.",
            "This is not something to shrug off.",
        },
    },
    thirst = {
        critical_thirst = {
            "I'm getting dangerously thirsty.",
            "{targetName} needs water before this gets worse.",
            "Water first. Everything else can wait a minute.",
        },
        thirst = {
            "We should drink when we get a safe moment.",
            "I'm starting to feel dried out.",
            "Let's not ignore water too long.",
        },
    },
    hunger = {
        critical_hunger = {
            "I'm getting too hungry to ignore.",
            "{targetName} needs food before weakness sets in.",
            "Food soon. This is starting to matter.",
        },
        hunger = {
            "We should eat when we get a safe moment.",
            "I'm hungry enough that it is distracting.",
            "Let's check our food before we push farther.",
        },
    },
    pregnancy = {
        labor_pending = {
            "It's starting. I need you with me.",
            "This is it. Stay close to me.",
            "I need calm, safety, and you. Now.",
        },
        birth_handoff_ready = {
            "The baby needs us now.",
            "We need to handle the baby care handoff.",
            "No more putting this off. The baby needs attention.",
        },
        postpartum_recovery = {
            "I need to recover. Just keep close for a bit.",
            "I'm still not back to myself yet.",
            "I can manage, but I need you paying attention.",
        },
        late_pregnancy = {
            "I need to slow down for a bit.",
            "The baby is making every step harder.",
            "I'm okay, but I need us to be careful.",
        },
        default = {
            "I need you to keep an eye on me.",
            "Let's be careful with me for a while.",
        },
    },
    baby = {
        baby_hungry = {
            "{babyName} needs feeding.",
            "The baby is hungry. We need to handle it.",
            "{babyName} is not going to settle until fed.",
        },
        baby_temperature = {
            "{babyName} is not warm enough.",
            "The baby needs warmth.",
            "{babyName} feels uncomfortable. Check warmth.",
        },
        baby_diaper = {
            "{babyName} needs changing.",
            "The diaper situation needs attention.",
            "{babyName} needs cleanup.",
        },
        baby_crying = {
            "{babyName} is crying for a reason.",
            "The baby needs us. Something is wrong.",
            "We should check {babyName}.",
        },
        default = {
            "{babyName} needs us.",
            "The baby needs attention.",
        },
    },
    child = {
        child_distress = {
            "{childName} needs attention.",
            "{childName} is not doing well. We should check.",
            "The kid needs us to pay attention.",
        },
        default = {
            "{childName} needs attention.",
            "We should check on the child.",
            "Family comes first. Let's check on them.",
        },
    },
    rest = {
        exhaustion = {
            "I'm worn down. I need to rest soon.",
            "{targetName} is running on fumes.",
            "We need rest before someone collapses.",
        },
        needs_rest = {
            "We should rest when we can.",
            "I'm tired enough that it is starting to show.",
            "A safe pause would help.",
        },
    },
    hygiene = {
        severe_hygiene = {
            "I need to clean up. This is getting uncomfortable.",
            "This much blood and grime is not okay.",
            "We should clean up before it affects us.",
        },
        hygiene = {
            "We should clean up when we get a chance.",
            "I feel filthy. Let's handle hygiene soon.",
            "A wash would help more than I want to admit.",
        },
    },
    separation = {
        too_far_apart = {
            "We're too far apart. I don't like this.",
            "Stay where I can see you.",
            "Distance makes this worse. Get back to me.",
            "I need us together, not split up.",
        },
    },
    comfort = {
        safe_together_rain = {
            "Rain outside, you beside me. I'll take that.",
            "For a minute, this almost feels safe.",
            "At least we're together and out of it.",
        },
        safe_together_dark = {
            "I hate the dark less when you're close.",
            "Stay close. The quiet feels better with you here.",
            "As long as we're together, I can breathe.",
        },
        safe_together = {
            "I'm glad you're close.",
            "This is easier with you next to me.",
            "For once, we have a little room to breathe.",
            "I'm here. You're here. That's enough for this minute.",
        },
    },
    none = {
        no_need = {
            "I'm with you.",
            "We keep moving together.",
            "No panic. No rush. Just us.",
        },
    },
}

function Pack.GetLine(snapshot, concern, ctx)
    if WolfBond.Config and WolfBond.Config.familyDialoguePackEnabled ~= true then return nil end
    if not concern then return nil end
    ctx = ctx or {}

    local primary = tostring(concern.primary or "none")
    local reason = tostring(concern.reason or "default")
    local targetName = tostring(concern.targetName or "your spouse")
    local details = concern.details or {}
    local babyName = tostring(details.babyName or "The baby")
    local childName = tostring(details.childName or "The child")

    local weather = currentWeatherTag(snapshot)
    local reasonKey = reason
    if primary == "comfort" and reason == "safe_together" then
        if weather == "rain" or weather == "storm" then
            reasonKey = "safe_together_rain"
        elseif weather == "dark" then
            reasonKey = "safe_together_dark"
        end
    end

    local group = LINES[primary] or LINES.none
    local pool = group[reasonKey] or group[reason] or group.default or LINES.none.no_need

    local repeatCount = n(concern.repeatCount, 0)
    local key = tostring(primary) .. ":" .. tostring(reasonKey) .. ":" .. tostring(concern.targetRole or "pair")
    local line = choose(key, pool)

    local isWoundMedical = false
    if primary == "medical" then
        local d = concern.details or {}
        isWoundMedical =
            reasonKey == "bleeding" or
            reasonKey == "bite_wound" or
            reasonKey == "current_wound" or
            reasonKey == "severe_injury" or
            n(d.bleedingParts, 0) > 0 or
            n(d.bittenParts, 0) > 0 or
            n(d.woundParts, 0) > 0 or
            d.currentWound == true
    end

    -- v1.0g: repeat escalation is for actionable/urgent needs only.
    -- Pain, reduced-health, sickness, and exposure without a current wound should
    -- stay in low-pressure "monitor/rest/check when safe" language.  This prevents
    -- urgent repeat-scolding from firing when there is no
    -- bandageable first-aid problem.
    if repeatCount >= 4 and (primary == "thirst" or primary == "hunger" or primary == "baby" or (primary == "medical" and isWoundMedical == true)) then
        local escalated = {
            medical = "This wound still needs us. We need to check it before it gets worse.",
            thirst = "This is getting dangerous. Water, now.",
            hunger = "We are past ignoring hunger. Food soon.",
            baby = "The baby still needs us. We need to handle it.",
        }
        line = escalated[primary] or line
    end

    return fill(line, {
        targetName = targetName,
        babyName = babyName,
        childName = childName,
        distance = pairDistance(snapshot),
    })
end

function Pack.PrintMemory()
    local mem = memory()
    print("===== WolfBond Family Dialogue Pack " .. tostring(Pack.version) .. " =====")
    for k, v in pairs(mem) do
        print(tostring(k) .. "=" .. tostring(v))
    end
    print("===== End WolfBond Family Dialogue Pack =====")
end

print("[WolfBondFamilyDialoguePack] loaded " .. tostring(Pack.version) .. " dialogue-only; managed/bandaged wounds use monitor wording; no pathing/no timed actions/no animations/no model mutation")
return Pack
