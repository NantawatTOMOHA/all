ProjectALife = ProjectALife or {}

if ProjectALife.PhonesData ~= nil then return ProjectALife.PhonesData end

local Data = {}
ProjectALife.PhonesData = Data

Data.item = "Base.ALifeCellphone"
Data.testItem = "Base.ALifeTestPhone"

Data.freqNames = { "Low", "Medium", "High" }

-- rates per Phones_Frequency step (1 Low, 2 Medium, 3 High; High equals the old behaviour of the landline)
Data.rates = {
    { homeChancePct = 0.15, weekCap = 3, cellChancePct = 0.15, cellWeekCap = 2, officeChancePct = 0.15, officeWeekCap = 2 },
    { homeChancePct = 0.3, weekCap = 5, cellChancePct = 0.3, cellWeekCap = 4, officeChancePct = 0.3, officeWeekCap = 4 },
    { homeChancePct = 0.5, weekCap = 7, cellChancePct = 0.5, cellWeekCap = 7, officeChancePct = 0.5, officeWeekCap = 7 },
}

-- office desk phones are world objects. Sprite names come from the vanilla tile sheet
-- location_business_office_generic_02 (tiles 0..23, CustomName "Phone": rotary and modern desk phones, four facings each)
Data.office = { spritePrefix = "location_business_office_generic_02_", first = 0, last = 23,
    scanReach = 14, keyReach = 1, dropDist = 30, cue = "phoneHome" }

-- chance in percent that a plain zombie body carries a phone, per Phones_Rarity step
Data.lootPct = { 0.6, 1.5, 3 }

Data.numbers = { ringMs = 40000, ringGapMs = 6000, ringVolume = 0.7, checkMs = 25000, holdSeconds = 1800, replySeconds = 15,
    nextDelayMs = 450, reaskMs = 2500, morale = 0.03, callLog = 20 }

Data.femaleNames = {
    "Katie", "Ashley", "Megan", "Brittany", "Jessica", "Amanda", "Lauren", "Kayla", "Courtney", "Tiffany",
    "Jasmine", "Danielle", "Rachel", "Stephanie", "Heather", "Brooke", "Whitney", "Shelby", "Savannah", "Mackenzie",
    "Alyssa", "Destiny", "Kimberly", "Marisol", "Gabriela", "Tamika", "Carly", "Hannah", "Paige", "Dakota",
}

Data.maleNames = {
    "Tyler", "Austin", "Cody", "Dustin", "Jake", "Brandon", "Kyle", "Travis", "Caleb", "Luke",
    "Garrett", "Hunter", "Colton", "Trevor", "Jordan", "Marcus", "DeShawn", "Mateo", "Carlos", "Wyatt",
    "Dalton", "Chase", "Tanner", "Jesse", "Eli", "Brody", "Cooper", "Riley", "Mason", "Dylan",
}

Data.pronouns = {
    female = { he = "she", He = "She", him = "her", his = "her" },
    male = { he = "he", He = "He", him = "him", his = "his" },
}

Data.text = {
    answer = "Answer the phone",
    ringNow = "Ring now (test)",
    hangUp = "Hang up",
    ringToast = "Your phone is ringing",
    lineDead = "The line goes dead",
    callDone = "The call is over",
    noSignal = "Nobody on the line",
}

-- Tree layout: kind = "cell" (carried phone, the missing person) or "office" (desk phone object, no body name)
-- nodes[id] = { say = { caller lines }, opts = { option, ... } }
-- option = { id, label, to = node } | { id, label, ends = ending } | { id, label, reply = { lines } } (ask: stays on the node)
-- an option may carry need = { kind = "skill", perk = "Doctor", min = 3 } or { kind = "rep", min = 1 } (the talk UI checks) and tag = "FIRST AID 3":
-- it is only offered while the need is met, and never counts as the exit of a node
-- ends[id] = { say = { caller lines } or nil, impact = "yellow toast", morale = delta, hang = true to show a Hang up row }
-- tokens: {lost} the missing person (matches the body), {you} the player's first name, {he} {He} {him} {his} for the missing person
Data.trees = {
    {
        id = "parents_fl", kind = "cell", title = "Parents in Florida", caller = "Parents (Florida)", start = "start",
        nodes = {
            start = {
                say = { "{lost}, are you okay?", "I've been calling you all day, why haven't you picked up, are you safe?" },
                opts = {
                    { id = "a", label = "This is {you}... {lost}'s... dead. There's an infection, people are monsters everywhere, haven't you seen the news?!", to = "a" },
                    { id = "b", label = "I killed {lost}.", to = "b" },
                    { id = "c", label = "Hey this is {you}. Where are you calling in from? I found this phone.", to = "c" },
                },
            },
            a = {
                say = { "No... no no no, don't you say that to me", "Put {lost} on the phone right now, I mean it" },
                opts = {
                    { id = "a1", label = "I can't. {He}'s gone, I'm sorry", ends = "grief" },
                    { id = "a2", label = "Are you two somewhere safe? I can tell you what's working here", to = "safe" },
                    { id = "a3", label = "I can't do this, I'm hanging up", ends = "cut" },
                },
            },
            b = {
                say = { "What did you just say to me?", "What did you say?!" },
                opts = {
                    { id = "b1", label = "{He} turned, I didn't have a choice. I'm sorry", to = "turned" },
                    { id = "b2", label = "Forget it, wrong number", ends = "wrong" },
                    { id = "b3", label = "It's true. I'd do it again", ends = "cold" },
                },
            },
            c = {
                say = { "We're in Florida, we're the parents, please tell me {lost}'s safe and okay?" },
                opts = {
                    { id = "d", label = "Yeah, {he}'s fine, just left the phone here, we're all safe.", to = "d" },
                    { id = "e", label = "I killed {lost}.", to = "e" },
                    { id = "f", label = "{He}'s dead, turned into a monster, haven't you seen the news?", to = "f" },
                },
            },
            d = {
                say = { "Jesus Christ... B-but... the infection in Knox, is... is everyone alright?! Is everyone okay? There's so many rumours." },
                opts = {
                    { id = "g", label = "Yes, there's an infection, people are turning into monsters...", to = "g" },
                    { id = "h", label = "God's in heaven and all's right with the world", ends = "disconnect" },
                },
            },
            e = {
                say = { "You... you what? Ray! Ray, get on the other line!", "Say that again, I dare you" },
                opts = {
                    { id = "e1", label = "It's the infection. {He} turned and I had to", to = "turned" },
                    { id = "e2", label = "I'm sorry", ends = "cut" },
                },
            },
            f = {
                say = { "The news said a few cases up north, that's all they said", "Please tell me you're lying" },
                opts = {
                    { id = "f1", label = "I wish I was. It's everywhere, don't go out", ends = "advice" },
                    { id = "f2", label = "Where are you? Are the roads open down there?", to = "safe" },
                    { id = "f3", label = "I'm sorry, I have to go", ends = "cut" },
                },
            },
            g = {
                say = { "Oh God... like on that video from Louisville?", "We've got canned food for maybe two weeks and Ray's hunting rifle" },
                opts = {
                    { id = "g1", label = "Stay inside, don't answer the door, keep this line free", ends = "advice" },
                    { id = "g2", label = "Fill the tub, bleach in the water, get your pills together", ends = "advice" },
                    { id = "g3", label = "Don't believe the rumours. Keep quiet and keep low", ends = "calm" },
                },
            },
            turned = {
                say = { "Turned... into one of those things?", "Oh God, oh God, Ray pick up, pick up" },
                opts = {
                    { id = "t1", label = "{He} didn't suffer. It was quick", ends = "grief" },
                    { id = "t2", label = "Stay inside. Don't open the door for anyone who's bitten", ends = "advice" },
                },
            },
            safe = {
                say = { "It's just the two of us in Panama City, the roads out are all jammed up", "What do we do?" },
                opts = {
                    { id = "s1", label = "Stay put. Doors locked, lights off at night", ends = "advice" },
                    { id = "s2", label = "Head inland, away from the big towns", ends = "flee" },
                    { id = "s3", label = "I can't help you from here, I'm sorry", ends = "cut" },
                    { id = "s4", label = "How long have the phones been working for you?", reply = { "On and off since Tuesday, it drops out when the wind picks up" } },
                    { id = "s5", label = "Is there anyone else near you?", reply = { "The Hendersons across the street left, and the church van hasn't come back" } },
                },
            },
        },
        ends = {
            grief = { say = { "Then... I'm going to sit down now", "Thank you for telling me, whoever you are" }, impact = "A mother cries on the line", morale = 0.02, hang = true },
            cut = { impact = "You hung up while they were shouting", morale = 0.01 },
            wrong = { say = { "Wait, don't you dare hang up, where is {lost}?!" }, impact = "The line goes dead", morale = 0.01 },
            cold = { say = { "..." }, impact = "A long silence, then the line drops", morale = 0.03, hang = true },
            advice = { say = { "Okay. Okay, we'll stay in, we'll do what you said", "God bless you, whoever you are" }, impact = "They'll stay put", morale = -0.02, hang = true },
            flee = { say = { "Inland. Ray, get the truck, we're going up to his brother's" }, impact = "They'll leave town", morale = -0.01, hang = true },
            calm = { say = { "We'll keep our heads down. Thank you for being straight with us" }, impact = "They stay calm", morale = -0.01, hang = true },
            disconnect = { impact = "The line disconnects", morale = 0.0 },
        },
    },
    {
        id = "boss_ca", kind = "cell", title = "The boss in Fresno", caller = "Doug (the boss, California)", start = "start",
        nodes = {
            start = {
                say = { "{lost}? It's Doug from the distribution center", "You're two shifts down and HR keeps asking me where you are" },
                opts = {
                    { id = "a", label = "{lost} can't come in. {He} died and the dead are walking around", to = "doubt" },
                    { id = "b", label = "Hey, I found this phone. Where are you calling from?", to = "where" },
                    { id = "c", label = "Tell HR I'm on a very long break", to = "joke" },
                },
            },
            doubt = {
                say = { "Come on, {lost} has been in a mood before, don't mess with me", "Is this a prank? Who is this?" },
                opts = {
                    { id = "d1", label = "No prank. Nobody is coming in. Lock the doors", ends = "lock" },
                    { id = "d2", label = "Check the news if you can still get a signal", to = "news" },
                    { id = "d3", label = "Never mind", ends = "cut" },
                },
            },
            where = {
                say = { "Fresno, the distribution center off Highway 99", "We've got forty people locked in the break room and the manager says nobody leaves till the Guard shows up" },
                opts = {
                    { id = "w1", label = "Don't wait for the Guard. Take the trucks and get out of town", ends = "trucks" },
                    { id = "w2", label = "Stay locked in. Don't open the loading bay for anyone", ends = "lock" },
                    { id = "w3", label = "{lost} isn't coming back, I'm sorry", to = "doubt" },
                    { id = "w4", label = "What's the manager saying about the news?", reply = { "That it's a flu, that corporate has a plan, that we should clock out at five like normal" } },
                    { id = "w5", label = "How many trucks are in the yard?", reply = { "Twenty, thirty, half of them with a full tank because of the Friday runs" } },
                },
            },
            joke = {
                say = { "Ha. Ha. Very funny, who's got {lost}'s phone?", "People are calling in sick all over the Valley, you wouldn't believe it" },
                opts = {
                    { id = "j1", label = "They're not sick, they bite. Stay away from them", to = "news" },
                    { id = "j2", label = "Yeah, it's going around", ends = "shrug" },
                    { id = "j3", label = "Where are you calling from?", to = "where" },
                },
            },
            news = {
                say = { "Okay, I saw something on the TV in the break room...", "A guy bit a security guard in the parking lot an hour ago, that's what all the shouting was" },
                opts = {
                    { id = "n1", label = "Keep everyone away from the bitten, everyone", ends = "lock" },
                    { id = "n2", label = "Get out. Take the trucks", ends = "trucks" },
                    { id = "n3", label = "I have to go", ends = "cut" },
                },
            },
        },
        ends = {
            lock = { say = { "Alright... alright, I'll have them barricade the dock doors", "If this is a joke I'm writing you up" }, impact = "They barricade the warehouse", morale = -0.01, hang = true },
            trucks = { say = { "Trucks. Yeah. We've got a whole yard full of trucks", "Thanks, whoever you are" }, impact = "A convoy leaves Fresno", morale = -0.01, hang = true },
            shrug = { say = { "Right. Sick. I'll put you down as sick" }, impact = "Doug marks you down as sick", morale = 0.0, hang = true },
            cut = { impact = "You hung up on a stranger", morale = 0.01 },
        },
    },
    {
        id = "sister_ms", kind = "cell", title = "Dee from Tupelo", caller = "Dee (sister, Mississippi)", start = "start",
        nodes = {
            start = {
                say = { "{lost}! Finally, pick up, where have you been?", "Mama's been cooking since six, y'all still coming Sunday or is the whole thing off?" },
                opts = {
                    { id = "a", label = "{lost} isn't coming. Not Sunday, not ever. {He} died. I'm sorry", to = "grief" },
                    { id = "b", label = "This is {you}. I found this phone. Who's calling?", to = "who" },
                    { id = "c", label = "Sunday's off. Don't leave the house, don't go to church", to = "warn" },
                },
            },
            who = {
                say = { "It's Dee, {his} sister, up in Tupelo", "Why are you holding {his} phone? Is {he} hurt?" },
                opts = {
                    { id = "w1", label = "{He}'s fine, just dropped the phone", to = "relief" },
                    { id = "w2", label = "{He}'s dead, Dee. I'm sorry", to = "grief" },
                    { id = "w3", label = "I took it off {him}. {He} was one of those things", to = "turned" },
                },
            },
            relief = {
                say = { "Thank the Lord, thank the Lord", "Is it true what they say about the sickness at the hospital in Jackson?" },
                opts = {
                    { id = "r1", label = "It's true. Stay home and keep the doors shut", ends = "advice" },
                    { id = "r2", label = "No, it's a flu, it'll pass", ends = "rumour" },
                    { id = "r3", label = "Go be with Mama and stay together", ends = "together" },
                },
            },
            grief = {
                say = { "No... no, don't you tell me that", "Was it one of those sick people? Tell me it wasn't" },
                opts = {
                    { id = "g1", label = "It was the sickness. {He} didn't feel it", ends = "weep" },
                    { id = "g2", label = "I buried {him} out back, I can tell you where", ends = "weep" },
                    { id = "g3", label = "I'm sorry, I can't talk", ends = "cut" },
                    { id = "g4", label = "Is there anyone with you?", reply = { "Just Mama and Uncle Roy, and Roy's been asleep in the chair since noon" } },
                },
            },
            warn = {
                say = { "What do you mean don't go to church, are you drunk?", "Mama's gonna have your hide, {lost}" },
                opts = {
                    { id = "wa1", label = "I'm not {lost}. {He}'s dead, and a lot of people are", to = "grief" },
                    { id = "wa2", label = "Bar the doors, I mean it", ends = "advice" },
                    { id = "wa3", label = "Tell Mama I love her", ends = "together" },
                },
            },
            turned = {
                say = { "One of... those things off the TV?", "And you what, you put {him} down?" },
                opts = {
                    { id = "t1", label = "Yes. It was quick, I'm sorry", ends = "weep" },
                    { id = "t2", label = "I had no choice", ends = "cold" },
                    { id = "t3", label = "Stay inside, Dee", ends = "advice" },
                },
            },
        },
        ends = {
            advice = { say = { "Okay. Okay, I'll go tell Mama, we'll nail the porch door shut", "Lord watch over you, whoever you are" }, impact = "They'll stay indoors", morale = -0.02, hang = true },
            rumour = { say = { "A flu. Alright. I'll tell the church folks it's just a flu" }, impact = "A rumour spreads, softer than the truth", morale = 0.0, hang = true },
            together = { say = { "Yes ma'am, I'll go sit with her. Y'all take care now" }, impact = "A family stays together", morale = -0.02, hang = true },
            weep = { say = { "I'm going to hang up now and tell Mama", "Thank you for not lying to me" }, impact = "You gave them the truth", morale = 0.02, hang = true },
            cold = { say = { "I hope you can sleep tonight" }, impact = "The line goes quiet and drops", morale = 0.03, hang = true },
            cut = { impact = "You ended the call", morale = 0.01 },
        },
    },
    {
        id = "friend_ca", kind = "cell", title = "Jolene from Sacramento", caller = "Jolene (best friend, California)", start = "start",
        nodes = {
            start = {
                say = { "{lost}!! finally, you ghosted me for three days, are you even alive?!", "Sacramento has gone nuts, the Safeway on Fulton is empty and I'm on my roof with a lawn chair and a bag of Doritos" },
                opts = {
                    { id = "a", label = "{lost} is gone, Jo. {He} didn't make it", to = "grief" },
                    { id = "b", label = "I'm not {lost}. I found this phone, who is this?", to = "who" },
                    { id = "c", label = "Doritos? You're actually on your roof?", to = "roof" },
                },
            },
            who = {
                say = { "This is Jolene, {lost}'s best friend since sixth grade, why do YOU have {his} phone?", "Is {he} with you? Put {him} on right now" },
                opts = {
                    { id = "w1", label = "{He}'s dead, Jolene. I'm sorry", to = "grief" },
                    { id = "w2", label = "{He} left it behind. {He}'s fine, last I saw", ends = "lie" },
                    { id = "w3", label = "Tell me what you've seen first", reply = { "Smoke over the river, a helicopter that didn't come back, and the guy two doors down eating a raw chicken breast on his porch" } },
                    { id = "w4", label = "I have to go", ends = "cut" },
                },
            },
            roof = {
                say = { "Yes! It's the only place the neighbors' dog can't get me", "Where are you, are you with people?" },
                opts = {
                    { id = "r1", label = "People here know me and they trust me. Find your way to us", ends = "vouch", need = { kind = "rep", min = 1 }, tag = "REP 1" },
                    { id = "r2", label = "Stay up there. Ration the chips, watch the street", ends = "roofadvice" },
                    { id = "r3", label = "Which neighbors' dog?", reply = { "Biscuit, the corgi, he is not a corgi anymore, Biscuit is a PROBLEM" } },
                    { id = "r4", label = "I gotta go", ends = "cut" },
                },
            },
            grief = {
                say = { "No. No no no, we have tickets for the Warriors game in March", "Say it was fast, just say it was fast" },
                opts = {
                    { id = "g1", label = "It was fast, {he} didn't feel anything", ends = "sweet" },
                    { id = "g2", label = "I'll give it to you straight, it wasn't fast", ends = "truth" },
                    { id = "g3", label = "I can't do this right now", ends = "cut" },
                },
            },
        },
        ends = {
            sweet = { say = { "Okay.. okay. I'm gonna go down to the river and yell at the water", "Thank you for being kind about it" }, impact = "A friend grieves, gently", morale = -0.01, hang = true },
            truth = { say = { "Yeah. Yeah I figured", "Thanks for not lying to me, everyone else is" }, impact = "You gave her the hard truth", morale = 0.02, hang = true },
            lie = { say = { "Tell {lost} to call me, I mean it, I'll keep my phone on" }, impact = "A lie keeps the line warm", morale = 0.02, hang = true },
            roofadvice = { say = { "Rationing chips, copy that, I'll watch for Biscuit" }, impact = "She stays on her roof", morale = -0.01, hang = true },
            vouch = { say = { "You'd really do that? Okay, tell me where, I'll find a way" }, impact = "A friend heads your way", morale = -0.02, hang = true },
            cut = { impact = "You hung up on a friend", morale = 0.01 },
        },
    },
    {
        id = "pastor_ms", kind = "cell", title = "Pastor Earl in Gulfport", caller = "Pastor Earl (Mississippi)", start = "start",
        nodes = {
            start = {
                say = { "{lost}, it's Pastor Earl at Gulfport First Baptist, thank the Lord the line is up", "{He} had the church van keys and we've got forty souls in the fellowship hall" },
                opts = {
                    { id = "a", label = "This is {you}. {lost} is dead, Pastor", to = "dead" },
                    { id = "b", label = "Why are forty people in a hall? What happened?", to = "bite" },
                    { id = "c", label = "Where's the church van right now?", to = "van" },
                },
            },
            dead = {
                say = { "Lord have mercy, {he} rang the bell every Sunday for eleven years", "Did {he} go peaceful, child?" },
                opts = {
                    { id = "d1", label = "{He} went quick. {He} didn't know", ends = "peace" },
                    { id = "d2", label = "{He} turned. I had to put {him} down", ends = "hard" },
                    { id = "d3", label = "Pastor, tell me what's happening in that hall", to = "bite" },
                },
            },
            bite = {
                say = { "Sister Loretta was bit on the forearm helping a man at the door, she's burning up", "The congregation wants to lay hands on her and I don't know what's right" },
                opts = {
                    { id = "b1", label = "Tourniquet above the elbow and take the arm, now, it's her only chance", ends = "doctor", need = { kind = "skill", perk = "Doctor", min = 3 }, tag = "FIRST AID 3" },
                    { id = "b2", label = "Separate her from the others, gently, and keep someone sitting with her", ends = "isolate" },
                    { id = "b3", label = "Let them pray, and keep a hand on the door", ends = "pray" },
                    { id = "b4", label = "How many are bitten?", reply = { "Just her, but two of the Dubois boys went out the back and haven't come home" } },
                    { id = "b5", label = "Pastor I have to go", ends = "cut" },
                },
            },
            van = {
                say = { "Parked behind the hall, tank is full and nobody here can drive stick", "The deacons say wait for the Guard" },
                opts = {
                    { id = "v1", label = "Don't wait for the Guard. Load the van and go north", ends = "van" },
                    { id = "v2", label = "Stay in. A moving van draws a crowd", ends = "stay" },
                    { id = "v3", label = "Tell me about the people inside", to = "bite" },
                },
            },
        },
        ends = {
            peace = { say = { "Thank you for that mercy", "We'll ring the bell for {him} on Sunday" }, impact = "A church rings its bell", morale = -0.01, hang = true },
            hard = { say = { "The Lord sees what we have to do in this life", "I'll pray for you too" }, impact = "You told a pastor the hard truth", morale = 0.02, hang = true },
            doctor = { say = { "Lord.. okay. Hollis, bring the saw from the shed, hold her hand", "God keep you, whoever you are" }, impact = "Your advice may save a life", morale = -0.02, hang = true },
            isolate = { say = { "The choir room has a lock, we'll sit with her" }, impact = "They keep her apart", morale = -0.01, hang = true },
            pray = { say = { "We'll pray and we'll watch the door, you have our thanks" }, impact = "A church prays and watches", morale = 0.01, hang = true },
            van = { say = { "North. Somebody get Hollis, he drove a school bus once" }, impact = "A church van heads north", morale = -0.02, hang = true },
            stay = { say = { "We'll stay behind the doors, God willing" }, impact = "They stay behind the doors", morale = -0.01, hang = true },
            cut = { impact = "You hung up on a pastor", morale = 0.01 },
        },
    },
    {
        id = "landlord_fl", kind = "cell", title = "The landlord in Orlando", caller = "Mr. Pruitt (landlord, Florida)", start = "start",
        nodes = {
            start = {
                say = { "{lost}? Walt Pruitt, your landlord at Palm Gardens", "That's the third complaint about the smell from 4B and rent was due on the first" },
                opts = {
                    { id = "a", label = "{lost} is dead, Mr. Pruitt, that's why the rent is late", to = "dead" },
                    { id = "b", label = "I'm not {lost}. Where are you?", to = "where" },
                    { id = "c", label = "Take it out of the deposit", to = "joke" },
                },
            },
            joke = {
                say = { "Out of the deposit! That deposit is spoken for, there's a hole in the ceiling from the last tenant", "You think I'm joking? What is going on over there?" },
                opts = {
                    { id = "j1", label = "The dead walk, Mr. Pruitt. Get out of your office", to = "real" },
                    { id = "j2", label = "Fine, I'll mail a check", ends = "check" },
                    { id = "j3", label = "Who else lives in the building?", reply = { "The Gonzalez family in 2A, the retired Navy fella in 3C, and a guy who plays bongos at midnight" } },
                },
            },
            where = {
                say = { "In the manager's office at Palm Gardens off Semoran, I have the master keys and a golf cart", "Power's on and off, the pool pump sounds like a dying goose" },
                opts = {
                    { id = "w1", label = "Use the master keys and check on the families", ends = "keys" },
                    { id = "w2", label = "Pull the golf cart battery, wire it to the office lights and a radio", ends = "battery", need = { kind = "skill", perk = "Mechanics", min = 2 }, tag = "MECHANICS 2" },
                    { id = "w3", label = "Stay in the office and lock up", ends = "lock" },
                    { id = "w4", label = "What's the pool pump doing?", reply = { "Groaning, then a bang, then nothing, then groaning again" } },
                    { id = "w5", label = "Gotta go", ends = "cut" },
                },
            },
            dead = {
                say = { "Dead.. dead how", "Don't tell me it's that flu thing again.." },
                opts = {
                    { id = "d1", label = "The flu thing yes, and it's much worse", to = "real" },
                    { id = "d2", label = "The rent is waived, forget it", ends = "waive" },
                    { id = "d3", label = "I'm sorry, Mr. Pruitt", ends = "sorry" },
                },
            },
            real = {
                say = { "Dead.. walking? Don't be ridiculous", "Hold on, someone's at the office door.. hello? HELLO?!" },
                opts = {
                    { id = "r1", label = "Don't open it! Lock it and get under the desk", ends = "hide" },
                    { id = "r2", label = "Out the back, take the golf cart", ends = "cart" },
                    { id = "r3", label = "Open it, it might be a tenant", ends = "oops" },
                },
            },
        },
        ends = {
            check = { say = { "A check, good, the post office is closed but I'll take it" }, impact = "A landlord keeps his schedule", morale = 0.0, hang = true },
            keys = { say = { "The keys, yes.. 2A first, the little ones" }, impact = "He checks on the tenants", morale = -0.01, hang = true },
            battery = { say = { "A battery on the lights.. you're a smart one, whoever you are" }, impact = "The office gets power", morale = -0.02, hang = true },
            lock = { say = { "Locked.. all right, all right" }, impact = "He locks the office", morale = -0.01, hang = true },
            hide = { say = { "Under the desk, okay, okay, don't hang up on me" }, impact = "He hides under his desk", morale = 0.01, hang = true },
            cart = { say = { "The cart! Yes! Hold on to your hat" }, impact = "He flees in a golf cart", morale = -0.01, hang = true },
            oops = { say = { "It's.. Mr. Ortega? Ortega, why are you.. AAAH" }, impact = "The line fills with screaming", morale = 0.03, hang = true },
            waive = { say = { "Waived. Well. First nice thing anyone's said to me today" }, impact = "The rent is waived at last", morale = -0.01, hang = true },
            sorry = { impact = "You apologised to a landlord", morale = 0.0 },
            cut = { impact = "You hung up on a landlord", morale = 0.01 },
        },
    },
    {
        id = "supplier_ca", kind = "office", title = "The supplier in Bakersfield", caller = "Hector (supplier, California)", start = "start",
        nodes = {
            start = {
                say = { "Kern Valley Supply, Hector here, your pallet of filters is on a truck that died on the Grapevine", "Driver says the dash is lit up like Christmas and something is walking at him, who am I even talking to?" },
                opts = {
                    { id = "a", label = "This is {you}. Is the driver okay?", to = "driver" },
                    { id = "b", label = "Nobody runs this office anymore, Hector", to = "gone" },
                    { id = "c", label = "Filters? Sure, put it on my tab", to = "joke" },
                },
            },
            joke = {
                say = { "Your tab is over ninety days, my friend, but fine, fine", "Now about my driver, he's yelling at me about a man in the road" },
                opts = {
                    { id = "j1", label = "What's the driver saying?", to = "driver" },
                    { id = "j2", label = "Forget the filters, tell him to leave the truck", ends = "leave" },
                    { id = "j3", label = "Whatever, call me back", ends = "cut" },
                },
            },
            gone = {
                say = { "Gone? Gone where, I talked to Dana on Tuesday", "Look I just need somebody to sign for a delivery" },
                opts = {
                    { id = "g1", label = "Nobody is signing, the delivery is the least of your worries", to = "driver" },
                    { id = "g2", label = "Fine, send it, I'll sign", ends = "sign" },
                    { id = "g3", label = "Dana is dead, Hector", ends = "dana" },
                },
            },
            driver = {
                say = { "Tomas, twenty-two years driving, says the rig won't turn over and he heard a click", "The thing in the road isn't moving fast but it isn't stopping either" },
                opts = {
                    { id = "d1", label = "Check the battery cable, then tap the starter with a wrench, it's a click-no-start", ends = "fix", need = { kind = "skill", perk = "Mechanics", min = 3 }, tag = "MECHANICS 3" },
                    { id = "d2", label = "Tell him to leave the truck and walk, fast", ends = "leave" },
                    { id = "d3", label = "Tell him to lock the doors, stay low and wait", ends = "wait" },
                    { id = "d4", label = "What does the thing in the road look like?", reply = { "Tomas says it's wearing a high-vis vest and it doesn't blink.. or it does, he can't tell" } },
                    { id = "d5", label = "I have to go", ends = "cut" },
                },
            },
        },
        ends = {
            leave = { say = { "Tomas! Leave the rig! LEAVE it!", "Thanks, whoever you are" }, impact = "A driver abandons his truck", morale = -0.01, hang = true },
            wait = { say = { "Locked, low, quiet, okay, he says okay" }, impact = "A driver hides in his cab", morale = 0.0, hang = true },
            fix = { say = { "He's banging the starter.. it's turning over! It's turning over!!" }, impact = "A truck starts and rolls away", morale = -0.03, hang = true },
            sign = { say = { "Ha! Great, I'll tell Tomas to drop it at your dock, if he lives" }, impact = "You signed for a pallet of filters", morale = 0.0, hang = true },
            dana = { say = { "Dana.. oh no", "I'll.. I'll call you back" }, impact = "Another name crossed off", morale = 0.02, hang = true },
            cut = { impact = "You hung up on a supplier", morale = 0.01 },
        },
    },
    {
        id = "clinic_ms", kind = "office", title = "The clinic in Greenwood", caller = "Denise (clinic, Mississippi)", start = "start",
        nodes = {
            start = {
                say = { "Delta Family Clinic, this is Denise, I'm calling about the lab results for the Whitfield boy", "Is Doctor Ames there? I've been ringing this number since the lights went out" },
                opts = {
                    { id = "a", label = "This is {you}. Nobody named Ames is here", to = "who" },
                    { id = "b", label = "Doctor Ames isn't coming back, Denise", to = "ames" },
                    { id = "c", label = "Tell me about the Whitfield boy", to = "boy" },
                },
            },
            who = {
                say = { "Who is this? Then maybe you can help, I've got six people on cots in the waiting room and the generator is coughing" },
                opts = {
                    { id = "w1", label = "How bad are they?", to = "patients" },
                    { id = "w2", label = "I can't help, I'm too far away", ends = "cut" },
                    { id = "w3", label = "Keep calm, I'll stay on the line", to = "patients" },
                },
            },
            ames = {
                say = { "No.. he was right here at lunch eating a chicken salad sandwich", "I'm the nurse's aide, I'm not the doctor, what do I do?" },
                opts = {
                    { id = "m1", label = "You are now, Denise. Tell me what you have", to = "patients" },
                    { id = "m2", label = "Lock up and get your people out of town", ends = "evac" },
                    { id = "m3", label = "Hang on, I'll try to find help", ends = "cut" },
                },
            },
            boy = {
                say = { "Tyrell Whitfield, nine years old, strep and a fever, his mama brought him in last night", "She's been bit, she won't say it, she keeps her hand under a towel" },
                opts = {
                    { id = "b1", label = "Wash the bite, watch her pulse and temperature, write the time on her wrist", ends = "chart", need = { kind = "skill", perk = "Doctor", min = 2 }, tag = "FIRST AID 2" },
                    { id = "b2", label = "Separate her, kindly, and keep the boy with the nurses", ends = "apart" },
                    { id = "b3", label = "Tell her the truth, she deserves it", ends = "truth" },
                    { id = "b4", label = "How is the boy right now?", reply = { "Asleep on cot three with a stuffed alligator, his fever's coming down" } },
                    { id = "b5", label = "I can't talk", ends = "cut" },
                },
            },
            patients = {
                say = { "Six cots, two with fever, one with chest pain, one lady who keeps asking for her cat", "I've got the key to the pharmacy cabinet and nine bottles of amoxicillin" },
                opts = {
                    { id = "p1", label = "Keep the sick ones apart, wash hands, wait for the Guard", ends = "apart" },
                    { id = "p2", label = "Fever and bites in the back room, the rest by the front door, who can walk first", ends = "triage", need = { kind = "skill", perk = "Doctor", min = 2 }, tag = "FIRST AID 2" },
                    { id = "p3", label = "Take the antibiotics and leave before dark", ends = "evac" },
                    { id = "p4", label = "Tell me about the lady and her cat", reply = { "Miss Odessa, her cat is Pickles, she says Pickles knows when a storm is coming" } },
                    { id = "p5", label = "I have to go", ends = "cut" },
                },
            },
        },
        ends = {
            apart = { say = { "Apart, yes, the back hall, thank you" }, impact = "The clinic splits its patients", morale = -0.01, hang = true },
            triage = { say = { "Triage, like at the training day. Back room, front door. Bless you" }, impact = "A clinic gets organised", morale = -0.02, hang = true },
            evac = { say = { "Take the pills and go. Yes. Yes I can do that" }, impact = "A nurse leaves with the antibiotics", morale = -0.01, hang = true },
            chart = { say = { "Time on her wrist, okay, okay, I'm doing it now" }, impact = "A mother is watched through the night", morale = -0.01, hang = true },
            truth = { say = { "You're right.. you're right. I'll tell her softly" }, impact = "A mother hears the truth", morale = 0.02, hang = true },
            cut = { impact = "You hung up on a nurse", morale = 0.01 },
        },
    },
    {
        id = "coworker_fl", kind = "office", title = "Marty in Tampa", caller = "Marty (coworker, Florida)", start = "start",
        nodes = {
            start = {
                say = { "Hey it's Marty from accounting, I'm in the supply closet on four and I don't know who else to call", "Everybody left. Everybody. Nobody told me, I was in the bathroom" },
                opts = {
                    { id = "a", label = "Marty, you're the last one in the building?", to = "alone" },
                    { id = "b", label = "Why are you whispering?", to = "whisper" },
                    { id = "c", label = "Take the stairs and leave, now", ends = "go" },
                },
            },
            alone = {
                say = { "I think so. The vending machine is still humming so that's something", "There's something dragging itself down the hall, it keeps bumping into the copier" },
                opts = {
                    { id = "al1", label = "Stay in the closet, stay quiet, wait it out", ends = "closet" },
                    { id = "al2", label = "I know people with a safe spot near Tampa. Give me your address", ends = "pickup", need = { kind = "rep", min = 1 }, tag = "REP 1" },
                    { id = "al3", label = "Throw something down the hall, then run for the stairs", ends = "distract" },
                    { id = "al4", label = "What's on the shelves in there?", reply = { "Toner, printer paper, and a box of Mrs. Dahl's retirement cake nobody finished" } },
                    { id = "al5", label = "I have to go", ends = "cut" },
                },
            },
            whisper = {
                say = { "Because it can hear me, that's why", "It's wearing Carol's lanyard, I swear to God it's wearing Carol's lanyard" },
                opts = {
                    { id = "wh1", label = "Marty, breathe. Tell me exactly what you see", to = "alone" },
                    { id = "wh2", label = "Carol's gone, Marty", ends = "carol" },
                    { id = "wh3", label = "Hang up and stay silent", ends = "closet" },
                },
            },
        },
        ends = {
            closet = { say = { "Quiet. Okay. I'll text my wife from the other phone" }, impact = "A coworker hides in a closet", morale = 0.0, hang = true },
            pickup = { say = { "Bayshore office tower, floor four, I'll be at the fire door. Please" }, impact = "Marty marks a meeting point", morale = -0.02, hang = true },
            distract = { say = { "A stapler! I've got a stapler! Wish me luck" }, impact = "A stapler flies down the hall", morale = 0.0, hang = true },
            carol = { say = { "I know.. I know it is, I just needed someone to say it" }, impact = "Marty faces the truth", morale = 0.02, hang = true },
            go = { say = { "The stairs. Right. Past the.. thing. Okay okay okay" }, impact = "Marty makes a run for it", morale = 0.01, hang = true },
            cut = { impact = "You hung up on Marty", morale = 0.01 },
        },
    },
    {
        id = "client_fl", kind = "office", title = "A client in Pensacola", caller = "Mr. Ledbetter (client, Florida)", start = "start",
        nodes = {
            start = {
                say = { "Yes hello, Ledbetter, Pensacola, I'm calling about claim four-four-one on my boat, the Second Wind", "It's been at the dock eleven days and nobody has called me back, eleven days" },
                opts = {
                    { id = "a", label = "This is {you}. Mr. Ledbetter, the office is closed for good", to = "closed" },
                    { id = "b", label = "What happened to the boat?", to = "boat" },
                    { id = "c", label = "I'll put you on hold", to = "hold" },
                },
            },
            hold = {
                say = { "No no, don't you hold me, I've been on hold with this company since the Obama administration", "Hello? Hello? I can hear a song" },
                opts = {
                    { id = "h1", label = "Okay okay, I'm here, tell me about the boat", to = "boat" },
                    { id = "h2", label = "The hold music is the only thing still working, enjoy it", ends = "music" },
                    { id = "h3", label = "Mr. Ledbetter, there's an emergency, leave the dock", to = "closed" },
                },
            },
            boat = {
                say = { "A 34 foot Catalina, took on water in the surge, I've been living aboard because the house is worse", "Something keeps knocking on the hull at night, thump thump, like it wants in" },
                opts = {
                    { id = "b1", label = "People here vouch for me, we'd take you in. Come find us", ends = "invite", need = { kind = "rep", min = 1 }, tag = "REP 1" },
                    { id = "b2", label = "Pull up the ladder, cast off and anchor out in the bay", ends = "anchor" },
                    { id = "b3", label = "Don't answer the knocking, don't light a lamp", ends = "dark" },
                    { id = "b4", label = "How long has the knocking been going on?", reply = { "Three nights, always around two, and it stops when the gulls start" } },
                    { id = "b5", label = "I have to go", ends = "cut" },
                },
            },
            closed = {
                say = { "Closed.. closed for good? That's not allowed, I paid premiums for forty years", "Is there anyone there? A manager? A human being?" },
                opts = {
                    { id = "c1", label = "I'm the last human being here, and I'm sorry", ends = "last" },
                    { id = "c2", label = "Your claim is approved, Mr. Ledbetter, in full", ends = "approve" },
                    { id = "c3", label = "Get off the boat and find higher ground", to = "boat" },
                },
            },
        },
        ends = {
            music = { say = { "This is.. this is actually a very nice song" }, impact = "A man enjoys the hold music", morale = 0.0, hang = true },
            invite = { say = { "You'd vouch for an old man? I'll bring the fishing gear" }, impact = "A sailor heads for your people", morale = -0.02, hang = true },
            anchor = { say = { "Anchor out, yes, I can do that, I did it in '04" }, impact = "He drops anchor in the bay", morale = -0.01, hang = true },
            dark = { say = { "Dark, quiet, right. Thank you, young person" }, impact = "He sits in the dark", morale = 0.01, hang = true },
            last = { say = { "Then I'll take that apology, it's more than I've had in eleven days" }, impact = "An old customer is heard", morale = 0.01, hang = true },
            approve = { say = { "Approved! In full! Well I'll be.. Second Wind, did you hear that?" }, impact = "A claim is approved in a dead office", morale = -0.02, hang = true },
            cut = { impact = "You hung up on a client", morale = 0.01 },
        },
    },
}

return Data
