ProjectALife = ProjectALife or {}
ProjectALife.CaptiveTreesData = {
civ = {
days = {
{ ask = "Are you hurt?", lines = { "My wrists, mostly, please loosen them", "I'm scared, that's all, I'm just scared" } },
{ ask = "What were you doing out here?", lines = { "Looking for food, same as everyone", "We had a kid back home, I needed medicine" } },
{ ask = "Who's waiting for you?", lines = { "My brother and his wife, they'll be worried sick", "Just a few of us in a house up the road" } },
{ ask = "Where is your house?", lines = { "I can't tell you that, they'd come looking", "Please don't take this to them, they're good people" } },
{ ask = "What would it take for you to be loyal to me?", lines = { "Let me go home and I'll never forget it", "Feed my people once in a while, that's all" } },
},
outcomes = {
strength_ok = { "Alright, alright, stop, I'll tell you", "Don't hit me again, I'll say whatever you want" },
strength_fail = { "Do what you want, I won't give them up", "You can't scare me more than I already am" },
talk_ok = { "You've treated me decent, I owe you that much", "Fine, you listened, so I'll tell you what I know" },
talk_fail = { "I don't trust you, not yet", "Nice words, but I've heard nice words before" },
reveal = { "There's a house near {where}, we keep a few there", "Go to {where}, that's where our people stay" },
silent = { "I've got nothing to say", "Please, I'm too tired to talk" },
},
},
work = {
days = {
{ ask = "Are you hurt?", lines = { "Bruised, nothing worse, I've had harder days", "My shoulder's sore from the rope, that's it" } },
{ ask = "What were you doing out here?", lines = { "Hauling scrap for the yard, that's the job", "Fuel run, we're short on everything" } },
{ ask = "Who gives the orders?", lines = { "The foreman, he's a hard man but fair", "We vote, mostly, but one guy decides" } },
{ ask = "Where do you sleep?", lines = { "In the garage by the tracks, you'd never find it", "I won't say, they'd lose their work because of me" } },
{ ask = "What would you do for a pardon?", lines = { "Work for you a season if I have to", "Show you a better route for your hauling, nothing else" } },
},
outcomes = {
strength_ok = { "Easy, easy, I'll talk, just ease off", "Fine, the yard is north of here, happy now?" },
strength_fail = { "Go ahead, I've been punched by better", "My crew's more important than my skin" },
talk_ok = { "You gave me water, so I'll give you something", "Treat a man right and he'll talk, even me" },
talk_fail = { "Smooth talk won't open me up", "Come back when you mean it" },
reveal = { "The yard's at {where}, loading bay in the back", "Follow the tracks to {where}, you'll see the lights" },
silent = { "Nothing to say, boss", "I'm tired, leave me be" },
},
},
rescue = {
days = {
{ ask = "Are you hurt?", lines = { "I'm fine, but I'd like to check on the others", "Cuts and bruises, nothing a bandage won't fix" } },
{ ask = "What were you doing out here?", lines = { "Looking for someone who needs help, it's what we do", "We heard a call, so we went" } },
{ ask = "Who do you work for?", lines = { "The people who can't help themselves", "We're volunteers, there's no boss, only a duty" } },
{ ask = "Where do you treat the sick?", lines = { "A church hall at the edge of town, I'll say no more", "I won't lead you to people who are hurt" } },
{ ask = "What would you ask in return for helping me?", lines = { "Let me go back to the wounded, I'll see to you first", "Your word that nobody gets harmed at our door" } },
},
outcomes = {
strength_ok = { "Stop, please, there are sick people there, I'll tell you", "I'll talk, I can't watch more of this" },
strength_fail = { "I took an oath, you won't break it with fists", "Hurt me if you must, they stay hidden" },
talk_ok = { "You've shown kindness, so I'll trust you", "You listened, and few do, so I'll answer" },
talk_fail = { "I want to believe you, but I can't yet", "Kind words don't buy my patients" },
reveal = { "Our clinic is at {where}, please don't bring trouble", "Go to {where}, ask for the nurse, she'll vouch" },
silent = { "I'll tell you nothing about my patients", "I need to rest, sorry" },
},
},
law = {
days = {
{ ask = "Are you hurt?", lines = { "Nothing that'll stop me, don't waste your breath", "Just my pride, and my wrists, loosen the cuffs" } },
{ ask = "What was your patrol doing?", lines = { "Keeping order, what's left of it", "Looking for the ones who've been robbing travelers" } },
{ ask = "Who is your commander?", lines = { "I won't give you a name, you know that", "The sheriff, and he'll come for me eventually" } },
{ ask = "Where is your post?", lines = { "Name, rank and nothing else, that's all you get", "Not a chance, I know how this goes" } },
{ ask = "What would make you turn?", lines = { "Nothing, but I'd listen if the terms were fair", "Let me go with my badge and I'll remember it" } },
},
outcomes = {
strength_ok = { "Alright, enough, the post is where you think it is", "I'll tell you, just keep your hands off" },
strength_fail = { "I've heard it all before, you're wasting your time", "Hit me again and you'll have a bigger problem" },
talk_ok = { "You're not what I expected, so I'll answer", "You played it straight, so will I" },
talk_fail = { "I know what you're doing and it won't work", "Say what you want, I'm not budging" },
reveal = { "The substation at {where}, three of us hold it", "We keep a post at {where}, don't go in loud" },
silent = { "No statement", "I've said all I'm going to say" },
},
},
mil = {
days = {
{ ask = "Are you hurt?", lines = { "Functional, thank you", "Minor injuries, I can continue" } },
{ ask = "What was your unit doing here?", lines = { "Reconnaissance, that's all I'm authorized to say", "A routine sweep, nothing you need to know" } },
{ ask = "Who is your commander?", lines = { "That's classified", "I'll give you a rank and nothing more" } },
{ ask = "Where is your base?", lines = { "No answer, ask me something else", "I won't compromise my position" } },
{ ask = "What would make you stand down?", lines = { "A formal agreement, and my weapon back", "Nothing, but I'll listen to an offer" } },
},
outcomes = {
strength_ok = { "Enough, I'll give you the location", "Fine, you've made your point, stop" },
strength_fail = { "I've been trained for this, try harder", "You won't get anything from me" },
talk_ok = { "You've treated me professionally, I'll respond in kind", "A fair deal, then, here's what I can say" },
talk_fail = { "Nice try, I know the technique", "I'm not falling for it" },
reveal = { "Forward post at {where}, a squad of six", "You'll find our outpost at {where}, it's lightly held" },
silent = { "I have nothing to report", "Request denied" },
},
},
out = {
days = {
{ ask = "Are you hurt?", lines = { "I'll live, you should see the other guy", "My ribs hurt like hell, and you know it" } },
{ ask = "What were you doing out here?", lines = { "Business, none of yours", "Looking for a better deal than I had" } },
{ ask = "Who do you answer to?", lines = { "The boss, and he'll make you pay for this", "A guy named Dutch, and he doesn't forgive" } },
{ ask = "Where do you stash your supplies?", lines = { "You think I'm stupid? No", "Maybe, for the right price, but not today" } },
{ ask = "What's your price to switch sides?", lines = { "A cut of whatever you've got, and my gun", "Safe passage and a fair share, that's it" } },
},
outcomes = {
strength_ok = { "Okay, okay, stop it, I'll sing", "You win, you bastard, it's at the old yard" },
strength_fail = { "Do your worst, I've taken worse", "I'd rather die than rat on the family" },
talk_ok = { "You're alright, for a stranger, I'll tell you", "Feed me and I'll talk, you've done that" },
talk_fail = { "Sweet words, no deal", "I don't talk to people who cuff me" },
reveal = { "Our spot is at {where}, back of the lot", "Look near {where}, there's a light in the loft" },
silent = { "Nothing", "Go to hell" },
},
},
raid = {
days = {
{ ask = "Are you hurt?", lines = { "Come closer and find out", "Hurts, doesn't it? Keep going and I'll bleed on you" } },
{ ask = "Why were you out here?", lines = { "To take what we want, same as always", "Hunting, and now you're the prey" } },
{ ask = "Who sent you?", lines = { "Nobody sends us, we go where we please", "The boss, and he'll burn you for this" } },
{ ask = "Where do you sleep?", lines = { "Go to hell, you won't find it", "You'd like to know, wouldn't you" } },
{ ask = "What would make you stop?", lines = { "Kill me or let me go, there's nothing in between", "Food, a bed, and a gun, then we'll see" } },
},
outcomes = {
strength_ok = { "Fine! Stop! It's near {where}", "Alright, damn you, I'll show you the way" },
strength_fail = { "Spit on you, do your worst", "I'll never tell you, never" },
talk_ok = { "You didn't kick me when I was down, I'll say that", "Better than I expected, so here's something" },
talk_fail = { "Save the pity, I don't need it", "You want a friend? Buy a dog" },
reveal = { "We hole up at {where}, watch the roof", "Go to {where}, you'll smell the fires" },
silent = { "Hah, you wish", "Not a word" },
},
},
}
