require "ProjectALife/Talk/ALifeTalk3"
require "ProjectALife/Talk/ALifeFactionTalk"
require "ProjectALife/Talk/ALifeFactionTalkLines"
require "ProjectALife/Talk/ALifeTalkRowHook"

ProjectALife = ProjectALife or {}

local T3 = ProjectALife.Talk3
local Hook = ProjectALife.TalkRowHook
local FT = ProjectALife.FactionTalk
local Lines = ProjectALife.FactionTalkLines

local R = { metrics = { picked = 0, rows = 0 } }
ProjectALife.Talk3React = R

R.numbers = {
    chance = 45,
    killsDelta = 5,
    nightFrom = 22,
    nightTo = 5,
    hurtBelow = 60,
    doctorLevel = 3,
    trustedLevel = 4,
    rowTrustLevel = 3,
    rowCooldownHours = 6,
    usedMax = 96,
}

R.order = { "hurt", "kills", "gun", "melee", "night", "indoors", "trusted" }

R.sets = {
    ["T3_REACT.hurt"] = {
        any = { "You look like hell, sit down a minute", "You're hurt, don't tell me you're fine", "That's a lot of red on you, get it looked at" },
        law = { "You're bleeding, sit, I'm not dealing with a man who can't stand" },
        mil = { "Wounded, get that dressed before you report anything" },
        out = { "Somebody got a piece of you, tough day" },
        raid = { "Ha, look at you, bleeding, what happened" },
    },
    ["T3_REACT.kills"] = {
        any = { "Heard you dropped {n} of them, good", "You've been busy, fewer of them out there because of you", "Word is you put down a pile of them, thanks for that" },
        law = { "Heard the noise, you thinned them out, good" },
        mil = { "Contact reports say you thinned them out, noted" },
        out = { "You've been working, I like that, they stay off my street" },
        raid = { "Heard you've been killing them, keep it up, leave some for us" },
    },
    ["T3_REACT.gun"] = {
        any = { "Gun's out, easy, we're friends here", "You always walk in with that in your hand", "Mind where that's pointing" },
        law = { "Weapon down while we talk, thanks" },
        mil = { "Lower the weapon, then speak" },
        out = { "Nice piece, you using it or showing it" },
        raid = { "Put that away before somebody gets nervous" },
    },
    ["T3_REACT.melee"] = {
        any = { "That thing's seen use, I can tell by the stains", "Nice to see someone who doesn't waste bullets", "Swinging that all day, your arms must be shot" },
        law = { "Heavy swing, keep it low in here" },
        mil = { "Blunt only, quiet, I'll allow it" },
        out = { "Old school, I respect it" },
        raid = { "Ha, a stick, good luck with that" },
    },
    ["T3_REACT.night"] = {
        any = { "Out this late, you're brave or stupid", "Dark out there, glad you made it in", "Nobody walks at this hour on purpose" },
        law = { "Late to be walking, state your business" },
        mil = { "After dark movement, noted, go ahead" },
        out = { "Night crawler, I like it" },
        raid = { "Night's ours, what are you doing out" },
    },
    ["T3_REACT.indoors"] = {
        any = { "Good to talk under a roof for once", "Walls and a ceiling, almost forgot what that's like", "Make yourself at home, stay off the windows" },
        law = { "Inside is better, keep away from the glass" },
        mil = { "Cover overhead, good, keep it brief" },
        out = { "Nice place, don't get comfortable" },
        raid = { "Your place or mine, doesn't matter, say what you want" },
    },
    ["T3_REACT.trusted"] = {
        any = { "You're one of ours by now, you know that", "Glad it's you at the door, always", "Pull up a seat, you don't need to ask" },
        law = { "You're alright, I'll vouch for you" },
        mil = { "Cleared, as far as I'm concerned" },
        out = { "You're good people, don't let it get around" },
        raid = { "You're not so bad, don't tell anyone" },
    },
    ["T3_KILLS.ok"] = {
        any = { "Good, every one you drop is one less at my door", "I heard it from here, thank you", "Keep that up and you'll be famous, or dead" },
        law = { "Good, that makes my patrol easier" },
        mil = { "Noted, the sector is quieter for it" },
        out = { "Nice, the street is cleaner when you're around" },
        raid = { "Good, more for us to loot later" },
    },
    ["T3_HURT.ok"] = {
        any = { "Sit down, I'll find you a rag", "You're not fooling anyone, take a minute", "Rest while you can, it won't last" },
        law = { "Sit, drink something, then move on" },
        mil = { "Get it treated, a wounded man is a liability" },
        out = { "Toughen up, then, but sit while you do it" },
        raid = { "Don't bleed on my floor" },
    },
    ["T3_DOC.ok"] = {
        any = { "Hands like that are worth more than bullets", "Good, we've got more cuts than cloth, stay close", "Keep it quiet or they'll never let you leave" },
        law = { "Useful, I'll remember that when someone gets hurt" },
        mil = { "Medical training, noted, that's worth something here" },
        out = { "A medic, huh, that makes you valuable, careful who knows" },
        raid = { "Patch up my guys and we'll talk" },
    },
    ["T3_NIGHT.ok"] = {
        any = { "Not by choice, I'd bet, same here", "The dark's got teeth now, keep your back to a wall", "Day's for scavengers, night's for nerves" },
        law = { "Nobody's safe after dark, stay in lit areas" },
        mil = { "Night movement is a risk, keep it short" },
        out = { "Best time to move if you know the streets" },
        raid = { "Dark is when they come, remember that" },
    },
    ["T3_TRUSTED.ok"] = {
        any = { "You're welcome here, and I mean it", "We talk about you, mostly good", "You're the one who comes back, that counts" },
        law = { "You're one of the few I'd vouch for" },
        mil = { "Your record is clean, as far as I know" },
        out = { "You pay and you come back, that's all anyone asks" },
        raid = { "You're tolerable, take it as praise" },
    },
}

R.extra = {
    ["F2_MED_BLEED.ok"] = { any = { "If it won't stop, pack it with cloth and press harder" }, rescue = { "Pack it if it keeps coming, and don't let go to check" } },
    ["F2_MED_BITTEN.ok"] = { any = { "I won't lie to them, it's kinder in the end" }, rescue = { "I tell them the truth and I stay till the end" }, mil = { "Isolation first, questions after" } },
    ["F2_LAW_PAPERS.ok"] = { any = { "Just don't give anyone a reason to ask" }, law = { "Keep moving and keep it polite, that's the whole rule" } },
    ["F2_FARM_CROP.ok"] = { any = { "Not much left to pick, but the soil still gives" }, civ = { "The rows still need weeding, crows or not" } },
    ["F2_MECH_CARS.ok"] = { any = { "A car's a coffin if you stall in a crowd, plan the way out first" }, work = { "Carry a can, a siphon and a spare battery, nothing else matters" } },
    ["F2_MECH_TOOLS.ok"] = { any = { "A wrench and a hammer, that's all anybody really needs" }, work = { "Bring me a good socket set and I'll talk" } },
    ["F2_BUILD_WALLS.ok"] = { any = { "Nails or quiet, you can't spend both" }, work = { "Two layers on the windows, and never your last nail" } },
    ["F2_FIRE_WRECKS.ok"] = { any = { "Smoke means company, go the other way" }, rescue = { "If you smell gas, turn around, it's never worth it" } },
    ["F2_PRAY.ok"] = { any = { "They deserve a word, and so do you, keep going" }, rescue = { "Hold on to your faith, it's a lighter load than the rest" } },
    ["GREET_AGAIN.same"] = {
        civ = { "Hey, glad you're still around" },
        work = { "Back again, still in one piece" },
        rescue = { "Hi, anything hurting" },
        law = { "Back, anything new" },
        mil = { "Report, then" },
        out = { "You again, I'm listening" },
        raid = { "What do you want now" },
    },
    ["GREET_AGAIN.warm"] = {
        civ = { "Good, a friendly face for once" },
        work = { "Hey you, I saved you a seat" },
        rescue = { "There you are, I was worried" },
        law = { "Good to see you, quiet day so far" },
        mil = { "Welcome back" },
        out = { "My favorite customer" },
        raid = { "Oh, it's you, fine, come in" },
    },
}

R.rows = {
    { id = "T3_KILLS", text = "Cleared a few on the way here", impact = "They notice what you did out there", fact = "kills", priority = 40 },
    { id = "T3_HURT", text = "Rough day, I'm not at my best", impact = "They see you hurt and react", fact = "hurt", priority = 41 },
    { id = "T3_DOC", text = "I know a bit of first aid", impact = "They see you as someone useful", fact = "doctor", priority = 42, notPro = "medic" },
    { id = "T3_NIGHT", text = "Strange hour to be out", impact = "Easy talk about the dark", fact = "night", priority = 43 },
    { id = "T3_TRUSTED", text = "So what do you folks make of me?", impact = "A friend tells you where you stand", risk = "Needs a real bond with them",
        priority = 44, need = { kind = "rep", min = R.numbers.rowTrustLevel } },
}

function R.on()
    return T3.on("talk3_react")
end

function R.keyFor(fact)
    return "T3_REACT." .. tostring(fact)
end

function R.pick(facts, used)
    if type(facts) ~= "table" then return nil end
    used = used or {}
    for _, id in ipairs(R.order) do
        if facts[id] == true and used[id] ~= true then return id end
    end
    return nil
end

function R.isNight(hour)
    hour = tonumber(hour)
    if hour == nil then return false end
    return hour >= R.numbers.nightFrom or hour < R.numbers.nightTo
end

function R.rowGate(row)
    return function(ctx, def)
        if row.notPro ~= nil and ctx.profession == row.notPro then return false, "pro" end
        if row.fact == nil then return true end
        local facts = Hook.facts(ctx, "talk3")
        if facts == nil or facts[row.fact] ~= true then return false, "fact" end
        return true
    end
end

function R.register()
    for _, row in ipairs(R.rows) do
        local def = { id = row.id, text = row.text, impact = row.impact, risk = row.risk, tab = "Personal", priority = row.priority,
            experiment = "talk3_rows", cooldownHours = R.numbers.rowCooldownHours, need = row.need,
            stances = { friendly = true, neutral = true }, gate = R.rowGate(row) }
        if Hook.register(def) then R.metrics.rows = R.metrics.rows + 1 end
    end
end

function R.merge()
    for key, set in pairs(R.sets) do Lines.sets[key] = set end
end

R.merge()
R.register()

R.previousRecordsFor = FT.recordsFor

function FT.recordsFor(key, group)
    local records = R.previousRecordsFor(key, group)
    if records == nil or not T3.on("talk3_pool") then return records end
    local extra = R.extra[key]
    local list = type(extra) == "table" and extra[group] or nil
    if list == nil and type(extra) == "table" then
        local set = Lines.sets[key]
        if type(set) == "table" and set[group] == nil then list = extra.any end
    end
    if type(list) == "table" then
        for index = 1, #list do records[#records + 1] = { t = list[index], w = 1 } end
    end
    return records
end

return R
