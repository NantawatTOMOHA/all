-- WolfBond spouse firearm maintenance dialogue.
--
-- Dialogue-only layer for spouse firearm logistics.
-- Uses {partner_*} tokens so pet names come from the existing sandbox/client
-- pet-name resolver. No fixed pet-name vocabulary is introduced here.

pcall(require, "WolfBond/WolfBond_PairedDialogue")

WolfBond = WolfBond or {}
WolfBond.SpouseFirearmDialogue = WolfBond.SpouseFirearmDialogue or {}

local D = WolfBond.SpouseFirearmDialogue
D.version = "0.1.36bj-v28ct-firearm-dialogue-no-direct-fire"

local function copyList(list)
    local out = {}
    if type(list) == "table" then
        for i = 1, #list do
            if list[i] ~= nil and tostring(list[i]) ~= "" then
                out[#out + 1] = tostring(list[i])
            end
        end
    end
    return out
end

local function choose(list, fallback)
    if type(list) ~= "table" or #list <= 0 then return tostring(fallback or "") end
    local idx = 1
    if ZombRand then
        local ok, value = pcall(function() return ZombRand(#list) end)
        if ok and type(value) == "number" then idx = math.floor(value) + 1 end
    else
        idx = math.random(1, #list)
    end
    if idx < 1 then idx = 1 end
    if idx > #list then idx = #list end
    return tostring(list[idx] or fallback or "")
end

local function fallbackTokenRender(template)
    local line = tostring(template or "")
    -- "you" is intentional here: it is not a pet name, and avoids injecting a
    -- surprise hard-coded address when the WolfBond pet-name resolver is absent.
    line = line:gsub("%{partner_[%w_]+%}", "you")
    line = line:gsub("%{spouse_[%w_]+%}", "you")
    line = line:gsub("%{partner%}", "you")
    line = line:gsub("%{spouse%}", "you")
    line = line:gsub("%{partnerFirst%}", "you")
    line = line:gsub("%{spouseFirst%}", "you")
    line = line:gsub("%{me%}", "")
    line = line:gsub("%s+,", ",")
    line = line:gsub("%s+%.", ".")
    line = line:gsub("%s%s+", " ")
    return line
end

function D.renderForCharacter(actor, template)
    local line = tostring(template or "")
    if WolfBond and WolfBond.PetNames and type(WolfBond.PetNames.renderForCharacter) == "function" then
        local ok, rendered = pcall(function()
            return WolfBond.PetNames.renderForCharacter(actor, line)
        end)
        if ok and rendered and tostring(rendered) ~= "" then return tostring(rendered) end
    end
    return fallbackTokenRender(line)
end

D.lines = D.lines or {
    carry = {
        "Hand it over. I've got it.",
        "I've got it. You keep those pretty fingers elsewhere.",
        "Give it here. I'll carry it muzzle-down.",
        "I'll hold onto it, {partner}; finger clear.",
        "I can carry that. We'll keep it quiet.",
        "Pass it to me, {partner_survival_need}. I'll keep it safe.",
        "I'll take the weight. You keep looking around.",
        "Set it in my hands, {partner}. I won't let it snag."
    },

    safe = {
        "Gimme a second. I'm clearing it.",
        "Mag out, chamber checked. There. Safe.",
        "I'll safe it before we move.",
        "Easy. I'm unloading it and checking the chamber.",
        "I'm making it cold, {partner}.",
        "Keep an eye out while I make this thing boring.",
        "Let me make sure there are no surprises in it.",
        "I'll take the tension out of it, {partner_combat_warning}."
    },

    load = {
        "I'm loading it now, {partner}. Watch our backs.",
        "Magazine in. I'll keep it safe.",
        "Give me a moment; I'm getting it ready.",
        "I'll prep it and keep it unchambered.",
        "Loading. I won't wave it around.",
        "I'm on it, {partner_combat_warning}. Eyes up.",
        "I'll get it ready and keep the muzzle down.",
        "Let me work it slow. No noise we don't need."
    },

    loadAmmo = {
        "Gimme the magazines. I'll top them off.",
        "I'm counting. Don't make me lose my place.",
        "I've got the ammo. Let me feed the mags.",
        "I'll load these quietly.",
        "Give me the loose rounds. I'll pack the magazines.",
        "I'll make every round count, {partner_survival_need}.",
        "I'll sort the ammo and keep the full mags together.",
        "Hand me the boxes; I'll break them down and load what fits."
    },

    loadReturn = {
        "Loaded. Here--careful.",
        "Here. I checked it. You check it too, because I like you alive.",
        "I've got it loaded. Take it back careful.",
        "Ready enough. Take it slow.",
        "It's set. Grip first.",
        "I loaded it for you, {partner_combat_warning}. Mind the muzzle.",
        "It's ready to carry. I want your hands steady.",
        "I'm passing it back safe-side first."
    },

    loadReturnChambered = {
        "Magazine's seated, round chambered. I'm handing it back, {partner}.",
        "Loaded and racked. Take it carefully, {partner_combat_warning}.",
        "It's ready. Muzzle away from us when you take it.",
        "Chambered. I'm passing it back grip-first.",
        "Round's in. I trust you. Still mind the muzzle.",
        "It's hot now, {partner_combat_warning}. Take it slow.",
        "Chamber is set. Don't let anything bump the trigger.",
        "Ready to fire. I hate saying that, but there it is."
    },

    loadReturnNoChamber = {
        "It didn't chamber clean. Don't trust it yet.",
        "Magazine's in, chamber fought me. Treat it like trouble.",
        "I couldn't get a round to seat. Keep it pointed safe.",
        "It's loaded, but not chambered. Careful.",
        "I did what I could; the chamber didn't feel right.",
        "Something resisted. Check it before you count on it, {partner_combat_warning}.",
        "It took the magazine, but not the chamber. Slow hands.",
        "Loaded, not ready. I don't want that surprising either of us."
    },

    unload = {
        "I'm unloading it, {partner}. Let's not carry surprises.",
        "Magazine out. I'll strip it down safe.",
        "I'll clear it and keep the rounds together.",
        "Making it safe. Keep watch.",
        "I'll empty it before it bites us.",
        "I'll pull the rounds and make sure it stays quiet.",
        "Let me take it down to safe, {partner_survival_need}.",
        "I'll unload it clean. No loose rounds rolling around."
    },

    weaponReady = {
        "I'll keep it. One less thing for you to carry.",
        "I'll carry it where I can reach it.",
        "This gives me a little more cover.",
        "I'll keep it close and safe.",
        "I've got it. One less thing in your hands.",
        "I'll keep track of it, {partner_survival_need}."
    },

    generic = {
        "I've got it, {partner}.",
        "On it, {partner}.",
        "I'll handle it carefully.",
        "Give me a moment.",
        "I'll keep it safe."
    }
}

function D.getVariants(key)
    key = tostring(key or "generic")
    local list = D.lines[key]
    if type(list) == "table" and #list > 0 then return copyList(list) end
    return copyList(D.lines.generic)
end

function D.render(actor, key, fallback)
    local variants = D.getVariants(key)
    local template = choose(variants, fallback or "")
    if template == "" then template = tostring(fallback or "") end
    if template == "" then return "" end
    return D.renderForCharacter(actor, template)
end

function D.say(actor, key, fallback)
    if not actor then return false, "missing_actor" end
    local line = D.render(actor, key, fallback)
    if line == "" then return false, "empty_line" end
    if WolfBond and WolfBond.PairedDialogue and type(WolfBond.PairedDialogue.say) == "function" then
        local ok, result = pcall(function()
            return WolfBond.PairedDialogue.say(actor, line, nil)
        end)
        if ok and result ~= false then return true, result end
    end
    if actor.say then
        local ok = pcall(function() actor:say(line) end)
        if ok then return true, "actor_say" end
    end
    print("[WolfBondSpouseFirearmDialogue] " .. tostring(line))
    return false, "no_speech_renderer"
end

print("[WolfBondSpouseFirearmDialogue] loaded " .. tostring(D.version) .. " tokenizedVariants=true hardcodedPetNames=false firearmFiringDialogueRemoved=true")
