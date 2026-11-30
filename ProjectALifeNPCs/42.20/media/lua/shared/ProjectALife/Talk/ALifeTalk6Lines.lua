ProjectALife = ProjectALife or {}

local L = {}
ProjectALife.Talk6Lines = L

L.sets = {
    ["T6_OPEN.party"] = {
        any = { "Ready when you say so", "What's the plan", "Talk to me, I'm listening" },
        civ = { "Still here, still with you" },
        law = { "Your call, I'm with you" },
        mil = { "What do you need, boss?" },
        out = { "Say the word and we move" },
        raid = { "Make it quick, I get bored" },
    },
    ["T6_OPEN.repLow"] = {
        any = { "I know who you are, keep your hands where I can see them", "Word gets around, and it wasn't kind to you", "Say what you came to say and keep walking" },
        civ = { "People talk about you, none of it good" },
        rescue = { "I won't turn away a patient, but I'm watching you" },
        law = { "I've seen your name on a list, make this short" },
        mil = { "I know your name, and not in a good way, careful" },
        out = { "Heard about you, I'm not scared, just careful" },
        raid = { "So you're the one they talk about" },
    },
    ["T6_OPEN.repHigh"] = {
        any = { "Good to see you, your name opens doors out here", "You're the one folks keep praising, hello", "Word gets around, and it was good news about you" },
        civ = { "Everyone says you help, so thank you" },
        work = { "People at the yard talk about you, good things" },
        law = { "Your name came up the right way, welcome" },
        mil = { "Your record's solid, go ahead" },
        out = { "You've got a name, a good one, rare these days" },
        raid = { "Heard you're decent, don't make me look foolish" },
    },
    ["T6_OPEN.hurt"] = {
        any = { "Hey, you're hurt, sit before you drop", "That looks bad, can you even walk on it", "You're leaking, hold on a second" },
        civ = { "Oh no, that needs wrapping, come here" },
        rescue = { "Let me see that wound, sit down" },
        law = { "Injured, do you need an escort" },
        mil = { "You're wounded, get it dressed" },
        out = { "You look rough, don't die on my doorstep" },
        raid = { "Ha, somebody beat you up good" },
    },
    ["T6_OPEN.gun"] = {
        any = { "That's a lot of iron for a hello", "Easy on the trigger, we're just talking", "Keep it pointed at the ground, please" },
        civ = { "Please, put that down, I'm nervous" },
        work = { "No need for that out here, put it away" },
        rescue = { "I don't like guns near the wounded, lower it" },
        law = { "Lower the weapon and we'll talk" },
        mil = { "Weapon down, THEN we talk" },
        out = { "Nice hardware, keep it right where it is" },
        raid = { "Careful where that points, friend" },
    },
    ["T6_OPEN.melee"] = {
        any = { "That blade has seen some work", "Quiet weapon, smart, I like it", "That's a serious piece of steel" },
        law = { "Heavy weapon, keep it low" },
        mil = { "Blunt and quiet, fine by me" },
        out = { "Old school, respect" },
        raid = { "You came to a gunfight with that" },
    },
    ["T6_OPEN.kills"] = {
        any = { "I heard the shooting, that was you", "You've been busy out there", "Fewer of them walking around because of you, thanks" },
        civ = { "Thank God somebody is thinning them" },
        law = { "The noise carried this way, you did some work" },
        mil = { "Contacts down, noted, good work" },
        out = { "You clean up well, I like that" },
        raid = { "You kill a lot of them, show me how" },
    },
    ["T6_OPEN.night"] = {
        any = { "Out in the dark, you're either brave or lost", "Nobody wanders at night unless they have to", "Keep your voice down, the night carries" },
        civ = { "Quiet please, they hear everything after dark" },
        law = { "Out late, say what you are doing here" },
        mil = { "After dark movement, keep it short" },
        out = { "A night owl, I like that" },
        raid = { "The night is ours, what do you want" },
    },
    ["T6_OPEN.indoors"] = {
        any = { "Walls and a roof, I forgot how nice that is", "Stay off the windows and we'll talk", "Close the door behind you" },
        law = { "Inside is better, keep clear of the glass" },
        out = { "Decent roof, do not get used to it" },
    },

    ["T6_JOB.medic"] = {
        any = { "I patch people up, when there's anything left to patch with", "Wounds, fevers, whatever walks in, I try", "I keep the sick alive and the healthy away from them" },
    },
    ["T6_JOB.clergy"] = {
        any = { "I sit with the dying and I bury the rest", "I pray, I listen, and I try to keep people from giving up", "Somebody has to say the words, so it's me" },
    },
    ["T6_JOB.firefighter"] = {
        any = { "Smoke, wrecks, pulling people out of places they should've left", "I put out what I can and keep people off the rest", "Old habits, I still watch for fire first" },
    },
    ["T6_JOB.mechanic"] = {
        any = { "I keep engines alive and scrap the ones that aren't worth it", "Anything with a motor, and a lot with none", "Fixing things, same as before, just fewer parts" },
    },
    ["T6_JOB.builder"] = {
        any = { "I board things up and make walls that actually hold", "I build what keeps us in and them out", "Nails, planks and patience, that's the job now" },
    },
    ["T6_JOB.farmer"] = {
        any = { "I grow what I can and guard it with my life", "Dirt, seed and prayer, mostly the dirt", "I keep food coming for the people who can't grow their own" },
    },
    ["T6_JOB.police"] = {
        any = { "I keep the peace, or what's left of it", "Patrol, check on folks, break up the stupid stuff", "Same badge, a lot less law behind it" },
        law = { "I watch the roads and write down who passes" },
    },
    ["T6_JOB.soldier"] = {
        any = { "I hold the line and follow orders, what's left of them", "Security, mostly, and I don't discuss the rest", "I do what needs doing, nothing fancy" },
        mil = { "Sector watch, that's all you get" },
    },
    ["T6_JOB.crook"] = {
        any = { "I take what I need and I take it fast", "I make deals, mostly the kind you don't tell people about", "Let's say I'm in the business of getting things" },
        raid = { "I take things, and you're holding some" },
    },
    ["T6_JOB.survivor"] = {
        any = { "Staying alive, that's the whole job", "Same as you, find food and don't die", "I get through the day, then I do it again" },
    },
    ["T6_JOB.laborer"] = {
        any = { "I haul, fix and carry, same work, worse pay", "Whatever needs hands, and everything needs hands", "I work the yard, or what's left of it" },
    },

    ["T6_NEED.medic"] = {
        any = { "Bandages, alcohol, clean cloth, anything that's sterile", "Painkillers, if you have any to spare" },
    },
    ["T6_NEED.clergy"] = {
        any = { "Candles, water and a little company, that's plenty", "Come sit with someone who's grieving, that helps most" },
    },
    ["T6_NEED.firefighter"] = {
        any = { "Water, rope, and somebody who can keep their head", "A set of working hands for the next wreck" },
    },
    ["T6_NEED.mechanic"] = {
        any = { "Spare parts, fuel and a decent socket set", "Batteries, if you come across any" },
    },
    ["T6_NEED.builder"] = {
        any = { "Nails, planks and rope, more than anyone can carry", "Hammer heads, hinges, anything that holds a door shut" },
    },
    ["T6_NEED.farmer"] = {
        any = { "Seed, hands for the harvest and quiet around the fields", "Fertilizer or compost, and nobody trampling the rows" },
    },
    ["T6_NEED.police"] = {
        any = { "Ammo, honest news and a few good witnesses", "Tell me where trouble gathers and I'll take it from there" },
    },
    ["T6_NEED.soldier"] = {
        any = { "Rounds and rations, in that order", "Who's moving where, that's all I can tell you" },
    },
    ["T6_NEED.crook"] = {
        any = { "Cash is dead, so bring things that burn, shoot or feed", "A favor, and I'll remember who did it" },
    },
    ["T6_NEED.survivor"] = {
        any = { "Food, water and a safe place to sleep, same as anyone", "Another pair of eyes at night" },
    },
    ["T6_NEED.laborer"] = {
        any = { "Fuel for the generator and a day without a horde", "Gloves, tools and somebody to share the load" },
    },

    ["T6_TRADE.have"] = {
        any = { "I might have something, depends what you bring", "A few things, nothing fancy, make me an offer" },
        civ = { "A little food and some canned goods, not much else", "We can swap, but I'll want to see what you've got first" },
        work = { "Tools, fuel, odds and ends, show me what you'd give", "I've got parts and a few spare tools, make an offer" },
        rescue = { "Some supplies, but they're for the wounded first", "I can spare a little, tell me what you need most" },
        law = { "Nothing official, but a few things might change hands", "We keep some stock, I'd want it kept quiet" },
        mil = { "Rations, maybe, nothing that carries a serial number", "No trading, but I might lose a crate someday" },
        out = { "Depends what you bring, my prices are fair, mostly", "I always have something, you always pay for it" },
        raid = { "Everything's for sale, if you have more to give than I do", "I'll sell you what I stole, make an offer" },
    },
    ["T6_TRADE.none"] = {
        any = { "Nothing spare right now, sorry", "I'm picked clean, check back another day", "We're barely feeding ourselves, so no" },
    },
    ["T6_TRADE.cold"] = {
        any = { "I do not swap with strangers", "Maybe once I know you better", "Show me you're good for it first" },
    },

    ["T6_AROUND.town"] = {
        any = { "Mostly folks holed up around {town}, keep your voice down", "People gather near {town}, some friendly, some not", "Anyone left is probably near {town}, I'd start there" },
    },
    ["T6_AROUND.plain"] = {
        any = { "A few holed up here and there, nobody I'd call a crowd", "Scattered groups, mostly keeping to themselves", "Some people are left, I just can't tell you where" },
        law = { "We log what we see, it's thin out there" },
        mil = { "Civilians in scattered pockets, nothing organised" },
        out = { "Plenty of faces, I know which ones pay" },
        raid = { "Weak ones, mostly, easy to find" },
    },

    ["T6_FU.home_way"] = {
        any = { "It's {where}, you can't miss it once you're close", "Head {where}, and keep an eye on the windows", "{where}, look for the light at night" },
    },
    ["T6_FU.home_visit.ok"] = {
        any = { "Sure, knock twice and say who you are", "You're welcome, just don't bring a crowd", "Come by, I'll put a kettle on if I still have one" },
        law = { "Fine, announce yourself at the door" },
        mil = { "Clear the gate first, then come in" },
        out = { "Come by, bring something to trade" },
        raid = { "Come by, if you're brave" },
    },
    ["T6_FU.danger_where.hit"] = {
        any = { "Stay clear of {where}, that's where the worst of it sleeps", "{where}, I wouldn't go near it", "They hole up in {where}, don't go in light" },
    },
    ["T6_FU.danger_where.none"] = {
        any = { "I can't point to a spot, it's just a feeling", "Nothing I could swear to, so keep your eyes open", "No single place, it's everywhere and nowhere" },
    },
    ["T6_FU.danger_where.cold"] = {
        any = { "Not to a stranger, ask me again when we know each other", "I don't hand out places to people I just met" },
    },
    ["T6_FU.danger_who.hit"] = {
        any = { "{faction}, that's who I'd watch", "It's {faction}, and they don't forget", "Everyone's afraid of {faction}, and for good reason" },
    },
    ["T6_FU.danger_who.none"] = {
        any = { "Nobody I could name, just the dead", "No one in particular, it's mostly the dead out there", "I couldn't name a crew, and I'd rather not guess" },
    },
    ["T6_FU.trade_need"] = {
        any = { "Food, bandages, ammo, whatever keeps me breathing", "Anything that lasts, nothing that spoils" },
        civ = { "Medicine for my people, if you can find it" },
        work = { "Fuel and parts, those never stop being useful" },
        rescue = { "Clean bandages and clean water" },
        law = { "Ammo and good information" },
        mil = { "Rounds and rations" },
        out = { "Something I can sell on" },
        raid = { "Guns, ammo, whatever you've got that's loud" },
    },
    ["T6_FU.trade_who.town"] = {
        any = { "Try near {town}, somebody always has something to swap", "I've heard people trade around {town}, nothing certain", "Folks near {town} talk about swapping, ask around" },
    },
    ["T6_FU.trade_who.plain"] = {
        any = { "Don't know of anyone, ask around", "There's always someone, but I can't name them", "Wander far enough and somebody will deal" },
    },
    ["T6_FU.around_friend"] = {
        any = { "Folks that help rather than shoot, they're out there, just quiet", "Look for smoke and a white rag on the door", "Anyone who waves first is a good start" },
        civ = { "Families mostly, they'll feed you if you ask nicely" },
        law = { "Anyone wearing a badge, if it's real" },
        mil = { "Stay near the checkpoints, they're safest" },
        out = { "Anyone who owes me, which is plenty" },
        raid = { "Me, if you pay, nobody else" },
    },
    ["T6_FU.around_avoid"] = {
        any = { "Anyone who offers too much too fast", "Crews that don't wave back, and any road with fresh blood on it", "Don't trust anyone who watches you and won't talk" },
        civ = { "Strangers with guns, always" },
        law = { "Anyone who runs when I show up" },
        mil = { "Armed groups without markings" },
        out = { "Crews that hit hard and take everything" },
        raid = { "Me, honestly" },
    },
    ["T6_FU.job_why"] = {
        any = { "Long story, short version is I had nowhere else to go", "Because someone had to, and nobody else did", "It found me, I didn't pick it" },
        civ = { "I stayed because I couldn't leave my home" },
        law = { "The oath doesn't care if the town's gone" },
        mil = { "Orders never got cancelled, so here I am" },
        out = { "I saw a gap and filled it" },
        raid = { "Because the weak make it easy" },
    },
}

return L
