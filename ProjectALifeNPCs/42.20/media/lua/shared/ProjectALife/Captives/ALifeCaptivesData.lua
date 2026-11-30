ProjectALife = ProjectALife or {}

if ProjectALife.CaptivesData ~= nil then return ProjectALife.CaptivesData end

local D = {}
ProjectALife.CaptivesData = D

D.pose = "surrender"

D.limits = {
    maxPerPlayer = 2,
    takeReach = 3.5,
    feedReach = 6,
    tickMs = 4000,
    holdMs = 15000,
    syncMs = 20000,
    disarmCount = 3,
    maxNameLen = 40,
}

D.capture = {
    hpBelow = 0.5,
    minRepLevel = nil,
}

D.care = {
    feedGapHours = 20,
    graceHours = 36,
    dayHours = 24,
    waterLitres = 0.25,
    feedHpFraction = 0.05,
    treatHpFraction = 0.2,
    hpFloor = 0.05,
    missedHpFraction = 0.08,
    moodFed = 12,
    moodMissed = -18,
    moodTreated = 10,
    moodChat = 2,
    moodForce = -15,
    moodIntelMiss = -5,
    escapeMissedDays = 4,
    maxTier = 5,
}

D.mood = {
    start = { civ = 45, work = 45, rescue = 50, law = 30, mil = 25, out = 25, raid = 15 },
    min = 0,
    max = 100,
    sullen = 10,
    joinMin = 60,
}

D.unlock = {
    hand = 1,
    intel = 2,
    join = 3,
}

D.intel = {
    base = { civ = 55, work = 55, rescue = 60, law = 25, mil = 15, out = 30, raid = 25 },
    moodScale = 0.4,
    cap = 95,
    force = { base = 35, perStrength = 5, armed = 15, resolve = { civ = 0, work = 0, rescue = 0, law = 20, mil = 30, out = 10, raid = 10 }, cap = 90, floor = 5 },
    cooldownHours = 72,
    globalCap = 4,
    revealedKeep = 24,
}

D.hand = {
    reach = 12,
    groups = { law = true, mil = true, rescue = true },
}

D.rep = {
    fed = 1,
    freed = 6,
    handed = 10,
    handedOutlaw = 14,
    forced = -6,
    starved = -12,
    executed = 0,
    joined = 4,
}

D.deeds = {
    captive_fed = { value = 1, perDay = 1 },
    captive_freed = { value = 6, perDay = 2 },
    captive_handed = { value = 10, perDay = 2 },
    captive_forced = { value = -6, perDay = 2 },
    captive_starved = { value = -12, perDay = 1 },
    captive_joined = { value = 4, perDay = 2 },
}

D.groupOfFallback = "civ"

local function set(civ, law, mil, out, raid, any)
    return { civ = civ, work = civ, rescue = civ, law = law, mil = mil, out = out, raid = raid, any = any or civ }
end

D.lines = {
    ["CAP_FEED.ok"] = set(
        { "Thank you, I mean it", "God, I needed that" },
        { "Noted", "Fine, I'll eat" },
        { "Received", "I'll take it" },
        { "Huh, you feed all your prisoners", "Alright, I'll eat your bread" },
        { "Don't think this makes us friends", "Give it here" },
        { "Thanks", "I was starving" }),
    ["CAP_FEED.again"] = set(
        { "I already ate today", "Not hungry yet, thanks" },
        { "I was fed already", "Not now" },
        { "Already fed", "Negative, I ate" },
        { "You fed me, remember", "I'm good for now" },
        { "I ate, back off", "Not yet" },
        { "I ate already", "Later" }),
    ["CAP_FEED.no"] = set(
        { "You've got nothing for me?", "Please, anything" },
        { "Nothing at all?", "I'll wait" },
        { "No ration, no water?", "I'll hold" },
        { "Empty hands, that's cold", "Come back with something" },
        { "Nothing? Figures", "Starve me then" },
        { "You have nothing?", "I'll wait" }),
    ["CAP_CHAT.t0"] = set(
        { "What do you want from me", "Just let me go" },
        { "I have nothing to say", "Ask my lawyer" },
        { "I'm not talking", "Name and number, that's all" },
        { "Get lost", "You don't scare me" },
        { "Go to hell", "Not saying a word" },
        { "Leave me alone", "I'm not talking" }),
    ["CAP_CHAT.t1"] = set(
        { "My name's not worth much now, but I'm still here", "I just wanted to get home" },
        { "Don't write anything down", "You want a statement, you won't get one" },
        { "I'm keeping to my orders", "Nothing you can use" },
        { "Fine, you're not what I expected", "Food helps the mood a bit" },
        { "Don't get comfortable", "You feed me, I'll listen, that's all" },
        { "Thanks for the food", "I'll listen, that's all" }),
    ["CAP_CHAT.t2"] = set(
        { "We were moving south, then they took the road", "My family's out there somewhere" },
        { "I was on patrol, they hit us from the trees", "I lost my partner today" },
        { "We got split, my squad's gone", "Command left us out here" },
        { "It started as a favour, then it was a job", "Nobody forgives a debt around here" },
        { "We took what we could, that's it", "Nobody asked me if I wanted this" },
        { "I was just trying to eat", "It went bad fast" }),
    ["CAP_CHAT.t3"] = set(
        { "The ones in charge don't care who gets hurt", "I don't sleep anymore" },
        { "My chief doesn't know I'm alive", "We were short on everything" },
        { "Orders kept changing, nobody told us why", "We ran out of ammo twice" },
        { "The boss takes the best and leaves the rest", "I wanted out for months" },
        { "The boss would skin me for this", "I'm not scared of you, I'm scared of them" },
        { "They never told me the plan", "I'm tired" }),
    ["CAP_CHAT.t4"] = set(
        { "You could've killed me and you fed me, why", "I owe you, I know that" },
        { "You're fair, I'll give you that", "Maybe you're not the problem" },
        { "You treated me by the book, I respect that", "I might consider talking" },
        { "You've got a funny way of running a jail", "I'm starting to think you're alright" },
        { "Nobody's ever done that for me", "Don't tell them I said this" },
        { "You kept your word", "I might know things" }),
    ["CAP_CHAT.t5"] = set(
        { "Ask me anything, I'll answer", "I'd rather fight for you than run" },
        { "I'll cooperate, you've earned it", "If you let me go I won't forget it" },
        { "I'm ready to talk, say what you need", "I'd follow a leader like you" },
        { "Alright, you won me over, ask", "I'd go with you if you asked" },
        { "You win, ask what you want", "I'd ride with you" },
        { "Ask me anything", "I'd stick with you" }),
    ["CAP_INTEL.hit"] = set(
        { "There's a place they keep, I'll show you where", "I'll tell you, just keep me safe" },
        { "Fine, there's a post I know, I'll point it out", "Here, I'll mark it, don't make me regret it" },
        { "Coordinates, then we're done", "Sector's yours, check your map" },
        { "Alright, they hole up out there, look at your map", "I'll show you, then we're even" },
        { "Out there, I marked it, now stay off me", "They sleep out there, you won't like it" },
        { "I'll show you where", "It's marked, don't ask twice" }),
    ["CAP_INTEL.miss"] = set(
        { "I don't know, honestly", "I'd tell you if I knew" },
        { "I can't, not yet", "Ask me later" },
        { "Not in my clearance", "Not yet" },
        { "You haven't earned that", "Not yet, pal" },
        { "Never heard of it", "Try someone else" },
        { "I don't know", "Not today" }),
    ["CAP_INTEL.none"] = set(
        { "We never had a place, we moved around", "There's nowhere to show you" },
        { "No post, we're on the road", "Nothing to mark" },
        { "No fixed position", "Nothing to give you" },
        { "No camp, just a few roads", "Nothing to show" },
        { "We don't stay put", "Nothing to mark" },
        { "There's nowhere", "Nothing to show" }),
    ["CAP_INTEL.done"] = set(
        { "I told you already", "That's all I know" },
        { "Already said it", "That's all of it" },
        { "Already reported", "No further" },
        { "I already gave you that", "That's all I've got" },
        { "Told you once", "That's everything" },
        { "I told you", "That's all" }),
    ["CAP_INTEL.cold"] = set(
        { "I don't trust you enough for that", "Not yet" },
        { "Not talking about that", "Not yet" },
        { "Not talking about that", "Not yet" },
        { "You haven't earned that", "Not yet" },
        { "Nope", "Not yet" },
        { "Not yet", "Later" }),
    ["CAP_FORCE.hit"] = set(
        { "Okay okay, stop, I'll show you", "Please, don't, I'll tell you" },
        { "Fine, I'll tell you, put that down", "You didn't hear this from me" },
        { "Alright, you've got your answer", "I'll give you the position" },
        { "Alright, you win, look at your map", "Easy, easy, I'll tell you" },
        { "Damn it, fine, it's marked", "Fine, you got it" },
        { "Alright, I'll tell you", "Stop, I'll show you" }),
    ["CAP_FORCE.miss"] = set(
        { "I can't, I really don't know", "Do what you want, I don't know" },
        { "I'm not saying anything", "Go ahead" },
        { "Not a word", "No comment" },
        { "Go ahead, I don't scare easy", "You hit like my mother" },
        { "Do it, I'll still say nothing", "Not a word" },
        { "I won't talk", "Not a word" }),
    ["CAP_RELEASE.ok"] = set(
        { "Thank you, I won't forget this", "I'll go quietly" },
        { "Understood, I'll leave", "I won't be back" },
        { "Copy, leaving", "Moving out" },
        { "You're letting me walk, huh", "I owe you one" },
        { "Don't expect me to like you for it", "I'm gone" },
        { "Thanks", "I'm gone" }),
    ["CAP_HAND.ok"] = set(
        { "Please, not them", "I'll do what they say" },
        { "Understood", "I'll answer for it" },
        { "Taken into custody, noted", "I'll answer to them" },
        { "Rotten deal, but fine", "Whatever, it's over" },
        { "Don't do this", "I'll remember this" },
        { "Please no", "Fine" }),
    ["CAP_JOIN.ok"] = set(
        { "I'll stick with you, you've been fair", "Lead the way" },
        { "I'll follow you, you've been straight", "Lead on" },
        { "I'll follow orders, yours now", "Lead the way" },
        { "Alright, I'm with you", "Lead the way" },
        { "I'm with you, don't make me regret it", "Lead the way" },
        { "I'm with you", "Lead on" }),
    ["CAP_JOIN.no"] = set(
        { "I can't, I'm sorry", "Not yet" },
        { "I can't switch sides", "Not yet" },
        { "Negative", "Not yet" },
        { "Not yet, pal", "Not today" },
        { "Not a chance", "Not yet" },
        { "Not yet", "I can't" }),
    ["CAP_KILL.ok"] = set(
        { "No, please", "Don't do it" },
        { "Do it then", "Make it quick" },
        { "Get it over with", "Make it quick" },
        { "Go on then", "Do it" },
        { "Do it, coward", "Pull the trigger" },
        { "Please no", "Do it" }),
}

D.rows = {
    { id = "CAP_FEED", tab = "Personal", priority = 1, text = "Eat something, drink up",
        impact = "Uses a meal and some water from your pack, once a day", min = 0 },
    { id = "CAP_CHAT", tab = "Personal", priority = 2, text = "How are you holding up",
        impact = "A new thing to say after every fed day", min = 0 },
    { id = "CAP_INTEL", tab = "Personal", priority = 3, text = "Where do your people sleep",
        impact = "A fed, calmer prisoner may tell you and mark it on your map", risk = "One try a day, once per prisoner", min = 2 },
    { id = "CAP_FORCE", tab = "Personal", priority = 4, text = "Talk, or this gets worse", tone = "risky",
        impact = "Needs strength or a weapon in hand, can break them", risk = "Costs trust and your name", min = 0 },
    { id = "CAP_RELEASE", tab = "Orders", priority = 1, text = "Walk away, you're free",
        impact = "They leave and go back to being who they were", min = 0 },
    { id = "CAP_HAND", tab = "Orders", priority = 2, text = "I'm handing you over",
        impact = "Needs soldiers, police or medics close by, your name goes up", min = 1 },
    { id = "CAP_JOIN", tab = "Orders", priority = 3, text = "Come with me",
        impact = "A calm, well fed prisoner may join your crew", risk = "Needs trust", min = 3 },
    { id = "CAP_KILL", tab = "Orders", priority = 4, text = "This ends here", tone = "risky",
        impact = "You kill a prisoner", risk = "Everyone who hears it remembers", min = 0 },
}

return D
