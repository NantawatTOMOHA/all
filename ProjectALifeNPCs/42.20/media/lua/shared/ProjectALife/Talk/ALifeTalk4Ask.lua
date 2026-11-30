require "ProjectALife/Talk/ALifeTalk3"
require "ProjectALife/Talk/ALifeFactionTalk"
require "ProjectALife/Talk/ALifeFactionTalkLines"

ProjectALife = ProjectALife or {}

local T3 = ProjectALife.Talk3
local Lines = ProjectALife.FactionTalkLines

local A = { metrics = { reacted = 0, ordered = 0, skipped = 0, replaced = 0 } }
ProjectALife.Talk4Ask = A

A.numbers = {
    chance = 40,
    orderChance = 35,
    delayBaseMs = 1700,
    delayPerChar = 22,
    delayMaxMs = 4200,
    replaceMax = 1,
}

A.askOrder = { "hurt", "kills", "meds", "water", "gun", "melee", "night", "indoors", "trusted", "wary" }
A.orderOrder = { "hurt", "gun", "melee", "kills", "meds", "night", "trusted", "wary" }

A.orderEvents = { ORD_HANDS_UP_OK = true, ORD_DROP_OK = true, ORD_LEAVE_OK = true, ORD_FOLLOW_OK = true, ORD_ROB_OK = true, ORD_REFUSE_SOFT = true }

A.askExtra = { HOW_ARE_YOU = true }

A.sets = {
    ["T4_ASK.hurt"] = {
        any = { "Get that wound seen to, you're dripping", "Take a minute, you look rough", "Seriously, you're hurt, don't skip that" },
        rescue = { "Let me look at that before you leave" },
        law = { "Stop by a medic before you go anywhere" },
        mil = { "You're wounded, get it treated before the next move" },
        out = { "That cut looks nasty, I know someone who can sew" },
        raid = { "You're leaking, try not to die on my doorstep" },
    },
    ["T4_ASK.kills"] = {
        any = { "Word is you've been thinning them out, I'm grateful", "Heard how many you dropped, that helps everyone", "You've been busy out there, I can tell" },
        law = { "Your count makes my job easier" },
        mil = { "Kill count noted, keep it quiet" },
        out = { "Business is better when somebody clears the road" },
        raid = { "Leave a few for us, we like the sport" },
    },
    ["T4_ASK.meds"] = {
        any = { "Bandages in your pack, that's worth more than gold now", "Keep that kit close, somebody will ask for it", "Nice to see someone who packs a medical kit" },
        rescue = { "Good, you carry dressings, that's what I'd tell anyone" },
        law = { "A medical kit is smart, keep it out of sight" },
        mil = { "Carry the dressings low, they get stolen" },
        out = { "Those bandages, I might buy them off you" },
        raid = { "Bandages, huh, we could use some of those" },
    },
    ["T4_ASK.water"] = {
        any = { "Water in your pack, you're smarter than most", "Don't flash that bottle around, people get ideas", "A full bottle, nice, guard it" },
        law = { "Clean water is rarer than guns these days" },
        mil = { "Water discipline, noted" },
        out = { "Clean water, I'd pay for that" },
        raid = { "You've got water, don't make me notice it" },
    },
    ["T4_ASK.gun"] = {
        any = { "Keep that pointed at the floor while we talk", "You hold that like you've needed it before", "Guns make me jumpy, nothing personal" },
        law = { "Keep it low, I'm watching your hands" },
        mil = { "Weapon discipline, finger off the trigger" },
        out = { "That's a serious gun, what did it cost you" },
        raid = { "Nice piece, keep your hand off it" },
    },
    ["T4_ASK.melee"] = {
        any = { "A quiet weapon, I like that", "Hope that handle holds up", "Good call, noise brings them all" },
        law = { "Something blunt, fine by me" },
        mil = { "Silent option, approved" },
        out = { "Old fashioned, but it works" },
        raid = { "You'd lose that fight against us, just saying" },
    },
    ["T4_ASK.night"] = {
        any = { "It's dark out, stay inside after this", "Late for a chat, but I don't sleep much", "Careful on the way back, they're thicker at night" },
        law = { "Curfew's a joke now, but be careful anyway" },
        mil = { "Night movement carries risk, keep your light low" },
        out = { "Dark is good for business" },
        raid = { "Night is when we work, stay out of the way" },
    },
    ["T4_ASK.indoors"] = {
        any = { "Four walls and a roof, I forgot what that feels like", "Stay away from the windows, that's all", "Funny how a door makes you feel safe" },
        law = { "Inside is fine, just keep the noise down" },
        mil = { "Good cover here, don't prop the door" },
        out = { "Don't touch anything, we're only talking" },
        raid = { "Make yourself at home, then leave" },
    },
    ["T4_ASK.trusted"] = {
        any = { "You know I'd back you, right", "Ask me anything, I mean it", "Not many people I'd say this to, you're one" },
        law = { "I'd vouch for you in front of anyone" },
        mil = { "Your name is good here" },
        out = { "You're family as far as I'm concerned" },
        raid = { "You're okay, I'd hate to have to hurt you" },
    },
    ["T4_ASK.wary"] = {
        any = { "Don't take it personally, I just don't know you yet", "Trust takes time, I'm still counting", "I'm answering, but I'm watching" },
        law = { "Answers are free, trust isn't" },
        mil = { "Your file is thin, don't push it" },
        out = { "We're not friends yet, so stay polite" },
        raid = { "Don't mistake a chat for a favor" },
    },
    ["T4_ORD.hurt"] = {
        any = { "You can barely stand, so I'm not going to argue", "Easy, you look half dead" },
        law = { "You're in no shape to give orders, but fine" },
        mil = { "Wounded and still giving orders, I'll allow it" },
        out = { "Look at you, bleeding and bossy" },
        raid = { "Bleeding and barking, I could take you right now" },
    },
    ["T4_ORD.gun"] = {
        any = { "Fine, just point that somewhere else", "Everything goes easier with a gun in your hand" },
        law = { "Lower it and we do this properly" },
        mil = { "That weapon is the only reason I'm listening" },
        out = { "You always lead with the muzzle" },
        raid = { "Point it somewhere else and we'll see" },
    },
    ["T4_ORD.melee"] = {
        any = { "You'd really swing that at me, wouldn't you", "I'd rather not find out what that does" },
        law = { "A club is still a weapon, mind it" },
        mil = { "I'm not afraid of a stick, I'm just tired" },
        out = { "A club, that's a statement" },
        raid = { "A bat, how brave" },
    },
    ["T4_ORD.kills"] = {
        any = { "I've heard what you do to them, I'm not stupid", "People talk about your body count, so I'll listen" },
        law = { "Your record says do as you say" },
        mil = { "I know your reputation, I'll comply" },
        out = { "Everyone knows what you've done, fine" },
        raid = { "Heard you kill a lot, I won't be next" },
    },
    ["T4_ORD.meds"] = {
        any = { "You carry bandages, so you can't be all bad", "At least you're packing medicine, that counts for something" },
        law = { "A kit like that says you're no thug" },
        mil = { "Medical supplies noted, it changes my mind a little" },
        out = { "Medicine in your pack, I'd rather not cross you" },
        raid = { "You've got bandages, that's the only reason I'm calm" },
    },
    ["T4_ORD.night"] = {
        any = { "No one around at this hour, so I'll behave", "Dark, no witnesses, I see how it is" },
        law = { "No backup this late, I'll do as you say" },
        mil = { "Night, no cover, fine, I'll cooperate" },
        out = { "Nobody's watching, which is the only reason I'm nice" },
        raid = { "It's dark and I'm patient, enjoy it while it lasts" },
    },
    ["T4_ORD.trusted"] = {
        any = { "From you I'll take it, nobody else", "Anyone else and I'd have said no" },
        law = { "Only because it's you" },
        mil = { "You've earned that much" },
        out = { "For you, fine, but don't make it a habit" },
        raid = { "You've got a nerve, and I like you" },
    },
    ["T4_ORD.wary"] = {
        any = { "I don't know you, so don't push", "I'll do it, but I'm not happy about it" },
        law = { "Don't make me regret this" },
        mil = { "I don't take orders from strangers, but fine" },
        out = { "I'm not trusting you, just so we're clear" },
        raid = { "Don't think this makes us friends" },
    },
}

function A.on(name)
    return T3.on(name)
end

function A.keyFor(kind, fact)
    return (kind == "ord" and "T4_ORD." or "T4_ASK.") .. tostring(fact)
end

function A.isAsk(intent)
    if type(intent) ~= "string" then return false end
    return string.sub(intent, 1, 4) == "ASK_" or A.askExtra[intent] == true
end

function A.pick(order, facts, used)
    if type(facts) ~= "table" then return nil end
    used = used or {}
    for _, id in ipairs(order) do
        if facts[id] == true and used[id] ~= true then return id end
    end
    return nil
end

function A.delayFor(text)
    local n = A.numbers
    local ms = n.delayBaseMs + #tostring(text or "") * n.delayPerChar
    if ms > n.delayMaxMs then ms = n.delayMaxMs end
    return ms
end

function A.merge()
    for key, set in pairs(A.sets) do Lines.sets[key] = set end
end

A.merge()

return A
