return {
  bloc = "law",
  lines = {},
  trees = {
    { id = "law_city_news_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 2, cooldownHours = 12,
      prompt = "What's going on around the city right now?",
      nodes = {
        start = { npc = { "Same as yesterday. Dead walking, living hiding, everybody hungry. Somebody's burning houses on the east side" }, choices = {
          { text = "Burning? Why?", go = "why" },
          { text = "You still keep track of all this?", go = "track" },
          { text = "Any good news at all?", go = "good" } } },
        why = { npc = { "Clearing the dead, or clearing the living out of the way. Smoke looks the same either way" }, finish = { afterMs = 3000 } },
        track = { npc = { "Old habit. I can't stop taking notes. Twenty pages of who died where and nobody to give it to" }, emote = "sigh", finish = { afterMs = 3000 } },
        good = { npc = { "The water in the creek's still clean. A family moved into the house by the school and they're all alive. That's my good news" }, emote = "smile", finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_still_cop_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 2, cooldownHours = 24,
      prompt = "Do you still think of yourself as a cop?",
      nodes = {
        start = { npc = { "I think of myself as alive. Badge comes second. Some days third, after dinner" }, choices = {
          { text = "What's the badge good for now?", go = "good" },
          { text = "People still look up to you", go = "look" },
          { text = "Then take the uniform off", go = "off" } } },
        good = { npc = { "Opening doors. Folks still hesitate at the shirt. That second of hesitation's saved my life twice" }, finish = { afterMs = 3000 } },
        look = { npc = { "They look at me like I'm gonna fix it. I can't fix it. I can barely fix dinner" }, emote = "look_away", finish = { afterMs = 3000 } },
        off = { npc = { "And be what? Just some asshole with a shotgun? There's enough of those" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_outpost_where_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 2, cooldownHours = 24,
      prompt = "You set up somewhere with other people?",
      nodes = {
        start = { npc = { "Maybe. Why?", "Who wants to know?" }, choices = {
          { text = "I want to trade, not take", go = "trade", need = { rep = 20 } },
          { text = "I'm alone. I'm tired of being alone", go = "alone" },
          { text = "Just curious", go = "curious" } } },
        trade = { npc = { "Trade's welcome. Raiders aren't. Here, I'll mark the place. You come with your hands visible" }, effect = { contact = "outpost", rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        alone = { npc = { "*Looks you over a long time* Okay. I'll tell them about you. Come by in daylight. Don't bring company" }, effect = { contact = "outpost", memory = "law_outpost_vouched" }, finish = { afterMs = 3000, mood = "warm" } },
        curious = { npc = { "Curious gets people killed. No offence" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_safe_place_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "Is there anywhere safe around here?",
      nodes = {
        start = { npc = { "Safe? No. Safer? {outpost}. If they still like you" }, choices = {
          { text = "Mark it for me?", go = "mark", need = { rep = 10 } },
          { text = "Why wouldn't they like me?", go = "why" },
          { text = "Do they take strangers?", go = "strangers" } } },
        mark = { npc = { "There. Approach from the road, slow. They shoot sneaky people" }, effect = { contact = "outpost" }, finish = { afterMs = 3000, mood = "warm" } },
        why = { npc = { "Because you're a stranger with a weapon and they've been robbed twice by strangers with weapons" }, finish = { afterMs = 3000 } },
        strangers = { npc = { "They take useful ones. Can you fix a pump? Stitch a cut? Then maybe" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_task_scout_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral", "careful" }, tab = "task", weight = 2, cooldownHours = 2,
      prompt = "Got a job for someone with good eyes?",
      nodes = {
        start = { npc = { "Yeah. Somebody set up a camp near our water. I need to know who and how many before we go knocking" }, choices = {
          { text = "I'll take a look from a distance", go = "take", need = { notFlag = "law_t_scout14" }, effect = { task = { id = "scout_outpost" }, memory = "law_t_scout14" } },
          { text = "Haven't got close enough yet", go = "active", need = { taskActive = "scout_outpost" } },
          { text = "I counted them. Here's what I saw", go = "done", need = { taskDone = "scout_outpost", notFlag = "law_t_scout14_paid" } },
          { text = "Why not go knocking yourself?", go = "why" } } },
        why = { npc = { "Because last time we knocked on a stranger's door, they knocked back with a rifle" }, choices = {
          { text = "Okay, I'll scout it", go = "take", need = { notFlag = "law_t_scout14" }, effect = { task = { id = "scout_outpost" }, memory = "law_t_scout14" } },
          { text = "Not my fight", go = "no" } } },
        take = { npc = { "Don't get seen. Don't talk to them. Count guns, count heads, come back" }, finish = { afterMs = 3000 } },
        active = { npc = { "Take your time. Getting seen is worse than being slow" }, finish = { afterMs = 3000 } },
        done = { npc = { "That many? Shit. Okay. Okay, that changes things" }, choices = {
          { text = "What do I get?", go = "pay" },
          { text = "That intel's worth something real", go = "pay", effect = { negotiate = { skill = "charm", dc = 13, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "Here's something back. There's a place you should know about" }, effect = { reward = "info", memory = "law_t_scout14_paid", rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "Alright. I'll show you where we keep our people. That's trust, don't spend it stupid" }, effect = { reward = "outpost_coords", memory = "law_t_scout14_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "It's worth a rumour and a thank you. Here" }, effect = { reward = "info", memory = "law_t_scout14_paid" }, finish = { afterMs = 3000 } },
        no = { npc = { "Sure. Nobody's fight, until it's at your door" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_task_deliver_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral" }, tab = "task", weight = 1, cooldownHours = 2,
      prompt = "Need anything carried somewhere?",
      nodes = {
        start = { npc = { "There's a family I check on. I can't make the walk this week, my knee's shot. Take them this?" }, choices = {
          { text = "Sure, I'll take it", go = "take", need = { notFlag = "law_t_deliver14" }, effect = { task = { id = "deliver" }, memory = "law_t_deliver14" } },
          { text = "Still on my way", go = "active", need = { taskActive = "deliver" } },
          { text = "Delivered. They say thanks", go = "done", need = { taskDone = "deliver", notFlag = "law_t_deliver14_paid" } },
          { text = "What's in it?", go = "what" } } },
        what = { npc = { "Seeds, a letter, and some antibiotics for the little one. Don't get any ideas" }, choices = {
          { text = "I won't. I'll take it", go = "take", need = { notFlag = "law_t_deliver14" }, effect = { task = { id = "deliver" }, memory = "law_t_deliver14" } },
          { text = "Find someone else", go = "no" } } },
        take = { npc = { "I marked their place. Knock three times, they know it" }, finish = { afterMs = 3000 } },
        active = { npc = { "They're waiting. The kid's waiting" }, finish = { afterMs = 3000 } },
        done = { npc = { "Good. Good. That's one thing that went right this week" }, emote = "smile", choices = {
          { text = "Happy to help", go = "pay" },
          { text = "Long walk. How about something extra?", go = "pay", effect = { negotiate = { skill = "charm", dc = 11, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "Food. It's what I've got this week" }, effect = { reward = "food_small", memory = "law_t_deliver14_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "Ha. Fine, a box of shells too. You walk well" }, effect = { reward = "ammo_small", memory = "law_t_deliver14_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "Extra? I gave you my week's food. That's extra" }, effect = { reward = "food_small", memory = "law_t_deliver14_paid" }, finish = { afterMs = 3000 } },
        no = { npc = { "Okay. I'll limp it myself" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_task_meds_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral", "careful" }, tab = "task", weight = 1, cooldownHours = 2,
      prompt = "You look sick",
      nodes = {
        start = { npc = { "Infection. Cut my hand on a fence. Not a bite, I swear on my mother. I need antibiotics or I lose the hand" }, choices = {
          { text = "I'll find you some", go = "take", need = { notFlag = "law_t_med14" }, effect = { task = { id = "medicine" }, memory = "law_t_med14" } },
          { text = "Still looking", go = "active", need = { taskActive = "medicine" } },
          { text = "Got them. Take them now", go = "done", need = { taskDone = "medicine", notFlag = "law_t_med14_paid" } },
          { text = "Show me the hand", go = "show" } } },
        show = { npc = { "*Unwraps it* See? Red, swollen, no teeth marks. Fence wire. Please" }, choices = {
          { text = "Alright. I'll find something", go = "take", need = { notFlag = "law_t_med14" }, effect = { task = { id = "medicine" }, memory = "law_t_med14" } },
          { text = "That looks bad. Good luck", go = "no" } } },
        take = { npc = { "Thank you. I'm not going anywhere, as you can tell" }, finish = { afterMs = 3000 } },
        active = { npc = { "Red line's moving up my arm. That's bad, right? That's bad" }, emote = "scared", finish = { afterMs = 3000 } },
        done = { npc = { "*Swallows two at once* Oh god. Okay. I owe you my hand" }, choices = {
          { text = "What've you got?", go = "pay" },
          { text = "A hand's worth more than a box", go = "pay", effect = { negotiate = { skill = "charm", dc = 12, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "Box of nine. And you get a favour, any time" }, effect = { reward = "ammo_small", memory = "law_t_med14_paid", rep = 5 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "You're right. Take my service pistol. I can't hold it steady anyway, not yet" }, effect = { reward = "pistol_m9", memory = "law_t_med14_paid", rep = 5 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "It is. But a box is all I've got. Sorry" }, effect = { reward = "ammo_small", memory = "law_t_med14_paid" }, finish = { afterMs = 3000 } },
        no = { npc = { "Yeah. Okay" }, emote = "look_away", finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_task_escort_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral", "careful" }, tab = "task", weight = 1, cooldownHours = 2,
      prompt = "You heading somewhere?",
      nodes = {
        start = { npc = { "Trying to. There's a house I need to get to and I'm not walking that road alone again" }, choices = {
          { text = "I'll walk with you", go = "take", need = { notFlag = "law_t_escort14" }, effect = { task = { id = "escort_short" }, memory = "law_t_escort14" } },
          { text = "Let's keep moving", go = "active", need = { taskActive = "escort_short" } },
          { text = "We made it", go = "done", need = { taskDone = "escort_short", notFlag = "law_t_escort14_paid" } },
          { text = "What happened last time?", go = "last" } } },
        last = { npc = { "Got jumped. Not by the dead. Two kids with a bat. I didn't want to shoot them so I ran" }, choices = {
          { text = "I'll come along", go = "take", need = { notFlag = "law_t_escort14" }, effect = { task = { id = "escort_short" }, memory = "law_t_escort14" } },
          { text = "Can't today", go = "no" } } },
        take = { npc = { "You take point, I'll watch behind. Like a real patrol" }, finish = { afterMs = 3000 } },
        active = { npc = { "Keep your eyes on the ditches" }, finish = { afterMs = 3000 } },
        done = { npc = { "*Exhales* Made it. Thank you, partner" }, emote = "smile", choices = {
          { text = "Got anything for the trouble?", go = "pay" },
          { text = "Bodyguards don't come cheap", go = "pay", effect = { negotiate = { skill = "charm", dc = 14, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "Tools. Hammer, screwdriver, some nails. Useful stuff" }, effect = { reward = "tools", memory = "law_t_escort14_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "*Laughs* Fine. The .45, it's been in my bag doing nothing" }, effect = { reward = "pistol_1911", memory = "law_t_escort14_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "Then it's a good thing you're not a bodyguard. Tools, take them" }, effect = { reward = "tools", memory = "law_t_escort14_paid" }, finish = { afterMs = 3000 } },
        no = { npc = { "Another day then. If I'm still here" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_task_fuel_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral" }, tab = "task", weight = 1, cooldownHours = 2,
      prompt = "What would make your week easier?",
      nodes = {
        start = { npc = { "Fuel. One can and the generator runs the freezer for three days. We've got meat in there" }, choices = {
          { text = "I'll bring you a can", go = "take", need = { notFlag = "law_t_fuel14" }, effect = { task = { id = "fetch_item", item = "Base.PetrolCan", count = 1 }, memory = "law_t_fuel14" } },
          { text = "Still siphoning", go = "active", need = { taskActive = "fetch_item" } },
          { text = "Here's your fuel", go = "done", need = { taskDone = "fetch_item", notFlag = "law_t_fuel14_paid" } },
          { text = "Fuel's hard to find", go = "hard" } } },
        hard = { npc = { "Cars in garages. Nobody thinks of garages. Bring a hose" }, finish = { afterMs = 3000 } },
        take = { npc = { "One can. The meat thanks you in advance" }, finish = { afterMs = 3000 } },
        active = { npc = { "Freezer's at half. Clock's ticking" }, finish = { afterMs = 3000 } },
        done = { npc = { "Steak tonight! Real steak. You eat with us?" }, emote = "laugh", choices = {
          { text = "I'd love to, and some pay", go = "pay" },
          { text = "Steak's nice, but I need something lasting", go = "pay", effect = { negotiate = { skill = "charm", dc = 12, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "Food for the road then, cooked and wrapped" }, effect = { reward = "food_small", memory = "law_t_fuel14_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "Okay okay. Food and a box of shells" }, effect = { reward = "ammo_small", give = { item = "Base.CannedChili", count = 1 }, memory = "law_t_fuel14_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "Lasting? Kid, nothing lasts. Here's dinner" }, effect = { reward = "food_small", memory = "law_t_fuel14_paid" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_trade_guns_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral" }, tab = "trade", weight = 1, cooldownHours = 12,
      prompt = "You trading any guns?",
      nodes = {
        start = { npc = { "Maybe one. Service pistol, belonged to a guy who doesn't need it. What's it worth to you?" }, choices = {
          { text = "Two antibiotics", go = "anti", need = { item = "Base.Antibiotics", count = 2 }, effect = { take = { item = "Base.Antibiotics", count = 2 }, reward = "pistol_m9" } },
          { text = "Three cans of food and a bottle of whiskey", go = "food", need = { item = "Base.Whiskey", count = 1 }, effect = { take = { item = "Base.Whiskey", count = 1 }, reward = "pistol_m9" } },
          { text = "Why sell it?", go = "why" },
          { text = "Too rich for me", go = "rich" } } },
        anti = { npc = { "Done. Treat it right, it was his whole job" }, finish = { afterMs = 3000, mood = "warm" } },
        food = { npc = { "Whiskey I'll take. Keep your cans, you look hungrier than me" }, emote = "laugh", finish = { afterMs = 3000, mood = "warm" } },
        why = { npc = { "Because I can't carry two and the antibiotics are worth more than a dead man's gun" }, finish = { afterMs = 3000 } },
        rich = { npc = { "Everything's too rich now" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_trade_shells_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral", "careful" }, tab = "trade", weight = 1, cooldownHours = 6,
      prompt = "Got shells to spare?",
      nodes = {
        start = { npc = { "For the right price. Disinfectant, pills, batteries. I'm a cop, not a charity" }, choices = {
          { text = "Disinfectant for a box", go = "dis", need = { item = "Base.Disinfectant", count = 1 }, effect = { take = { item = "Base.Disinfectant", count = 1 }, give = { item = "Base.ShotgunShellsBox", count = 1 } } },
          { text = "Painkillers for a box", go = "pills", need = { item = "Base.Pills", count = 1 }, effect = { take = { item = "Base.Pills", count = 1 }, give = { item = "Base.ShotgunShellsBox", count = 1 } } },
          { text = "Batteries for a box", go = "bat", need = { item = "Base.Battery", count = 3 }, effect = { take = { item = "Base.Battery", count = 3 }, give = { item = "Base.ShotgunShellsBox", count = 1 } } },
          { text = "I'll come back", go = "later" } } },
        dis = { npc = { "Good stuff. Here" }, finish = { afterMs = 3000, mood = "warm" } },
        pills = { npc = { "My back thanks you. Here's your shells" }, finish = { afterMs = 3000, mood = "warm" } },
        bat = { npc = { "Radio lives another week. Deal" }, finish = { afterMs = 3000, mood = "warm" } },
        later = { npc = { "Prices go up every day, just so you know" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_yard_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "Anyone left in the prison?",
      nodes = {
        start = { npc = { "The ones who should never get out. They run it now. Got the armoury and the guard towers" }, choices = {
          { text = "Are they coming out?", go = "out" },
          { text = "How do I recognise them?", go = "recog" },
          { text = "Can they be talked to?", go = "talk" } } },
        out = { npc = { "They already are. Raiding parties. They like houses with kids, because the parents give everything up" }, emote = "angry", finish = { afterMs = 3000 } },
        recog = { npc = { "Mags taped across the chest, guards' shotguns, prison khaki under stolen jackets. You'll know" }, effect = { memory = "law_knows_yard" }, finish = { afterMs = 3000 } },
        talk = { npc = { "Sure. Once. Then they take your boots" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_courthouse_why_d14", who = { blocs = { "law" }, factions = { "alife_courthouse" } }, days = { 14, 30 }, stance = { "neutral", "careful" }, tab = "ask", weight = 2, cooldownHours = 24,
      prompt = "Why are you still in here?",
      nodes = {
        start = { npc = { "Records. Deeds, births, deaths, who owned what. When this ends somebody's gonna need to know" }, choices = {
          { text = "Who's going to read them?", go = "read" },
          { text = "That's actually kind of beautiful", go = "beauty" },
          { text = "You're wasting your life on paper", go = "waste" } } },
        read = { npc = { "Maybe nobody. But if somebody does, they'll find out their grandma's farm was really hers" }, finish = { afterMs = 3000 } },
        beauty = { npc = { "*Blinks* Huh. Nobody's said anything nice about this place in a long time. Thank you" }, effect = { rep = 5 }, finish = { afterMs = 3000, mood = "warm" } },
        waste = { npc = { "And you're wasting yours on cans. At least my paper doesn't run out" }, emote = "angry", finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_courthouse_door_d14", who = { blocs = { "law" }, factions = { "alife_courthouse" } }, days = { 14, 30 }, stance = { "neutral", "careful" }, tab = "order", weight = 1, cooldownHours = 6,
      prompt = "Open up, I need to come inside",
      nodes = {
        start = { npc = { "Nobody gets through that door", "The door stays shut. Talk from there" }, choices = {
          { text = "I'm hurt, please", go = "shut", effect = { negotiate = { skill = "charm", dc = 14, win = "open", lose = "shut" } } },
          { text = "I can help you hold the place", go = "hold", need = { rep = 25 } },
          { text = "I'll break it down", go = "break_n" },
          { text = "Fine, talk from here then", go = "talk" } } },
        open = { npc = { "*Bolts slide* Quick, quick, get in. Touch nothing" }, effect = { rep = 3, memory = "law_courthouse_in" }, finish = { afterMs = 3000, mood = "warm" } },
        shut = { npc = { "Everybody's hurt. I've got a bandage, I'll slide it under the door" }, effect = { give = { item = "Base.Bandage", count = 1 } }, finish = { afterMs = 2500, mood = "cold" } },
        hold = { npc = { "We've heard about you. Okay. Just you, nobody else, and you sign the ledger" }, effect = { contact = "outpost", memory = "law_courthouse_in" }, finish = { afterMs = 3000, mood = "warm" } },
        break_n = { npc = { "The deputy upstairs has a rifle and a view of your head. Try it" }, emote = "angry", finish = { afterMs = 2000, mood = "hostile" } },
        talk = { npc = { "Thank you. Most people just shout" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_courthouse_ledger_d14", who = { blocs = { "law" }, factions = { "alife_courthouse" } }, days = { 14, 100000 }, stance = { "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "Can you look someone up for me?",
      nodes = {
        start = { npc = { "Name? Births, deaths, marriages. I've got everyone up to the week it hit, and some after" }, choices = {
          { text = "Me. {playerName}", go = "me" },
          { text = "Do you have the dead from after?", go = "after" },
          { text = "Never mind, I don't want to know", go = "dont" } } },
        me = { npc = { "*Flips pages* There. You're here. You exist. Want me to write 'still alive' next to it?" }, choices = {
          { text = "Yeah. Write it", go = "write" },
          { text = "Leave it blank, it's bad luck", go = "blank" } } },
        write = { npc = { "*Writes* 'Alive, day {day}'. There. Official" }, emote = "smile", effect = { rep = 3, memory = "law_ledger_alive" }, finish = { afterMs = 3000, mood = "warm" } },
        blank = { npc = { "Superstitious. I like that. Blank it is" }, finish = { afterMs = 3000 } },
        after = { npc = { "Some. People come and tell me. I write it down. It's the only funeral most of them get" }, emote = "sigh", finish = { afterMs = 3000 } },
        dont = { npc = { "That's okay too. Most don't" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_lower_weapon_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "neutral", "careful" }, tab = "order", weight = 2, cooldownHours = 1,
      prompt = "I mean you no harm",
      nodes = {
        start = { npc = { "Let me see your hands. Both. Okay. Now tell me why you followed me for three blocks" }, choices = {
          { text = "I wasn't sure you were alive", go = "alive" },
          { text = "I wanted to talk but didn't want to spook you", go = "spook" },
          { text = "I didn't follow you", go = "lie" } } },
        alive = { npc = { "Fair. I walk like the dead these days. Lower the {weapon} and come talk" }, effect = { rep = 2 }, choices = {
          { text = "Lowering it", go = "low", effect = { rep = 2, memory = "law_lowered" } },
          { text = "I'll keep it, pointed down", go = "keep" } } },
        spook = { npc = { "Following someone's the best way to spook them. Next time, whistle. Okay, what do you want?" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
        lie = { npc = { "You did. I saw you in the window reflections. Don't lie to me on day one, it's a bad start" }, emote = "angry", effect = { rep = -3 }, finish = { afterMs = 2500, mood = "cold" } },
        low = { npc = { "Thanks. Okay. Hi. Sorry, I'm out of practice at hi" }, emote = "smile", finish = { afterMs = 3000, mood = "warm" } },
        keep = { npc = { "I'll take that. Talk fast" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_test_others_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Where are the others in your group?",
      nodes = {
        start = { npc = { "Others? It's just me", "What others? There's nobody" }, choices = {
          { text = "I saw two people with you yesterday", go = "saw" },
          { text = "Okay. Just you then", go = "okay" },
          { text = "I'm not a threat to them, I swear", go = "swear", need = { rep = 25 } } } },
        saw = { npc = { "*Jaw tightens* You've been watching us. That's a bad way to make friends" }, emote = "angry", effect = { rep = -2 }, finish = { afterMs = 2500, mood = "cold" } },
        okay = { npc = { "Yeah. Just me" }, effect = { memory = "law_lied_others" }, finish = { afterMs = 3000 } },
        swear = { npc = { "*Sighs* Four of us. Two kids. I lied because that's what you do now. Sorry" }, effect = { rep = 3, memory = "law_told_truth" }, choices = {
          { text = "Don't be. I'd lie too", go = "lie" },
          { text = "Can I meet them?", go = "meet" } } },
        lie = { npc = { "Thanks. Come by sometime. Daylight, empty hands" }, effect = { contact = "home" }, finish = { afterMs = 3000, mood = "warm" } },
        meet = { npc = { "Slowly. Maybe. Here, this is where we are. Don't make me regret it" }, effect = { contact = "home", rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_raid_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 12,
      prompt = "Did you hear about the raid?",
      nodes = {
        start = { npc = { "Hit a house two days back. Took everything, left nobody standing. I found the dog still tied up out back" }, choices = {
          { text = "Who did it?", go = "who" },
          { text = "Is anyone hunting them?", go = "hunt" },
          { text = "What happened to the dog?", go = "dog" } } },
        who = { npc = { "Tyre tracks, lots of brass, no mercy. That narrows it down to everybody with a truck" }, finish = { afterMs = 3000 } },
        hunt = { npc = { "Hunting them with what? Prayer? If they come here, though, we're ready" }, finish = { afterMs = 3000 } },
        dog = { npc = { "*Smiles a little* He's with me now. Only one who doesn't ask me to fix things" }, emote = "smile", finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_heli_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "Seen the helicopter lately?",
      nodes = {
        start = { npc = { "Not for days. Last time it was trailing smoke. Maybe it went down. Maybe that's for the best" }, choices = {
          { text = "Why for the best?", go = "best" },
          { text = "If it crashed, there's gear in it", go = "gear" } } },
        best = { npc = { "Every time it flew over, a crowd followed it straight through somebody's walls. I counted" }, finish = { afterMs = 3000 } },
        gear = { npc = { "And a few hundred dead that followed it down. Go look if you're tired of living" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_ask_help_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Can you spare anything? I'm in a bad way",
      nodes = {
        start = { npc = { "Bad way like hungry, or bad way like bleeding?", "Depends what bad way" }, choices = {
          { text = "Hungry. Real hungry", go = "hungry" },
          { text = "I'm hurt", go = "hurt" },
          { text = "I've got nothing left at all", go = "nothing", need = { rep = 20 } } } },
        hungry = { npc = { "Here. One can. That's my lunch, so you owe me a lunch" }, effect = { give = { item = "Base.CannedCorn", count = 1 }, memory = "law_owes_food" }, finish = { afterMs = 3000, mood = "warm" } },
        hurt = { npc = { "Sit. Let me see. ..Okay, here, disinfectant and a wrap. You'll live" }, effect = { give = { item = "Base.Bandage", count = 1 }, rep = 1 }, finish = { afterMs = 3000, mood = "warm" } },
        nothing = { npc = { "*Looks at you a long time* Here. Food, water, a bandage. Because it's you" }, effect = { give = { item = "Base.WaterBottle", count = 1 }, reward = "food_small" }, finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_npc_needs_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral", "careful" }, tab = "trade", weight = 1, cooldownHours = 12,
      prompt = "Anything you're short on?",
      nodes = {
        start = { npc = { "Antibiotics. The kid in our group's got an ear infection, screaming all night. Draws them" }, choices = {
          { text = "Here, take these", go = "give", need = { item = "Base.Antibiotics", count = 1 }, effect = { take = { item = "Base.Antibiotics", count = 1 } } },
          { text = "I might, what's it worth?", go = "worth", need = { item = "Base.Antibiotics", count = 1 } },
          { text = "Can't help, sorry", go = "no" } } },
        give = { npc = { "Oh thank god. Here, take this. And come by any time" }, effect = { reward = "ammo_small", rep = 6, contact = "home" }, finish = { afterMs = 3000, mood = "warm" } },
        worth = { npc = { "A box of shells and our gratitude, which is a real thing out here" }, choices = {
          { text = "Deal", go = "give", effect = { take = { item = "Base.Antibiotics", count = 1 } } },
          { text = "A sick kid's worth more than that to you", go = "give", effect = { take = { item = "Base.Antibiotics", count = 1 }, negotiate = { skill = "charm", dc = 10, win = "more", lose = "give" } } } } },
        more = { npc = { "*Grits teeth* You're right, and you're an asshole for saying it. The .45. Take it" }, effect = { reward = "pistol_1911", rep = 2 }, finish = { afterMs = 3000 } },
        no = { npc = { "Okay. If you find some, please" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_cop_meets_cop_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "You were on the job before, right?",
      nodes = {
        start = { npc = { "Fourteen years. Why?" }, choices = {
          { text = "Me too. You can tell, can't you", go = "cop", need = { profession = "police" } },
          { text = "Served overseas. Different uniform, same nightmares", go = "vet", need = { profession = "veteran" } },
          { text = "You've got that cop look", go = "look" } } },
        cop = { npc = { "*Laughs* Yeah. The way you stand at the edge of a doorway. Academy never leaves you" }, effect = { rep = 6, memory = "law_fellow_cop" }, choices = {
          { text = "Want to team up?", go = "team" },
          { text = "Good to meet a colleague", go = "colleague" } } },
        team = { npc = { "Maybe. Here's where I bed down. If you ever need a partner, knock twice" }, effect = { contact = "home", rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        colleague = { npc = { "Colleague. God, I forgot that word existed" }, emote = "smile", finish = { afterMs = 3000, mood = "warm" } },
        vet = { npc = { "Then you know about orders that never come. Respect. Real respect" }, effect = { rep = 5, memory = "law_vet_known" }, finish = { afterMs = 3000, mood = "warm" } },
        look = { npc = { "The tired look? Yeah, that's the uniform now" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_npc_surrender_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral", "careful", "hostile" }, tab = "order", weight = 1, cooldownHours = 6,
      prompt = "Put the gun down. Slowly",
      nodes = {
        start = { npc = { "You sure about this? I've got friends who'll ask where I went", "Easy. Easy. You don't want this" }, choices = {
          { text = "I'm sure. Down", go = "down", need = { armed = true }, effect = { surrender = true, rep = -8 } },
          { text = "I just want you to back off from my house", go = "house" },
          { text = "Forget it", go = "forget" } } },
        down = { npc = { "*Sets it down* Okay. Now what" }, choices = {
          { text = "Walk away and we're done", go = "walk" },
          { text = "Leave your ammo", go = "ammo", effect = { give = { item = "Base.ShotgunShellsBox", count = 1 }, rep = -10, factionRep = -8, memory = "law_robbed" } } } },
        walk = { npc = { "Done. Remember I could have shot you and didn't" }, effect = { flee = true }, finish = { afterMs = 2500, mood = "cold" } },
        ammo = { npc = { "You'll need it more than you think. Because I'll be back" }, finish = { afterMs = 2000, mood = "hostile" } },
        house = { npc = { "Then say that. With your mouth, not your barrel. ..Okay. I'll stay off your street" }, effect = { rep = -2 }, finish = { afterMs = 2500, mood = "cold" } },
        forget = { npc = { "Already forgotten. Not really" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_player_surrender_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral", "careful", "hostile" }, tab = "order", weight = 1, cooldownHours = 1,
      prompt = "Okay! Okay, I give up",
      nodes = {
        start = { npc = { "Drop it and step back three steps. Good. Who sent you?" }, choices = {
          { text = "Nobody, I'm alone", go = "alone" },
          { text = "I was just looking for food", go = "food" },
          { text = "I thought you were raiders", go = "raid" } } },
        alone = { npc = { "Everybody's alone till their friends show up. ..Alright. Pick it up and go. Other direction" }, finish = { afterMs = 3000 } },
        food = { npc = { "*Sighs* Here. A can. Now go before I change my mind" }, effect = { give = { item = "Base.TinnedBeans", count = 1 }, rep = 1 }, finish = { afterMs = 3000 } },
        raid = { npc = { "Do we look like raiders? Don't answer that. Go on, grab your stuff" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_justice_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "What do you do with criminals now?",
      nodes = {
        start = { npc = { "Turn 'em loose without boots or a weapon. That's the sentence. The road does the rest" }, choices = {
          { text = "That's harsh", go = "harsh" },
          { text = "Better than a rope", go = "rope" },
          { text = "Who decides who's a criminal?", go = "decide" } } },
        harsh = { npc = { "Harsh is what they did to get there. Nobody gets that for stealing bread" }, finish = { afterMs = 3000 } },
        rope = { npc = { "That's the idea. We're not them. Not yet" }, effect = { rep = 2 }, finish = { afterMs = 3000 } },
        decide = { npc = { "Three of us vote. It's not a court, it's what we've got. Don't like it? Neither do I" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_woods_camp_d14", who = { blocs = { "law" }, factions = { "alife_conservation", "alife_conservation_remnants" } }, days = { 14, 30 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "How do you stay hidden out here?",
      nodes = {
        start = { npc = { "Smokeless fire, no straight paths, and I move camp when the birds go quiet" }, choices = {
          { text = "Birds?", go = "birds" },
          { text = "Can I camp near you?", go = "near" } } },
        birds = { npc = { "They shut up before anything big comes through. Dead or alive. Best alarm there is" }, effect = { rep = 2 }, finish = { afterMs = 3000 } },
        near = { npc = { "Not near. Downhill, maybe. And if you're loud, I'm moving" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_srt_d14", who = { blocs = { "law" }, factions = { "alife_ksp_srt" } }, days = { 14, 100000 }, stance = { "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Your team still together?",
      nodes = {
        start = { npc = { "What's left. We do what we trained for. Clear, hold, move. Repeat" }, choices = {
          { text = "Could you train me?", go = "train" },
          { text = "Who gives the orders now?", go = "orders" },
          { text = "Doesn't sound like living", go = "living" } } },
        train = { npc = { "First lesson. Never stand in a doorway. You just did. Second lesson tomorrow" }, effect = { rep = 2 }, finish = { afterMs = 3000 } },
        orders = { npc = { "Senior man. Then me. Then nobody. Hierarchy's the last piece of the world that still works" }, finish = { afterMs = 3000 } },
        living = { npc = { "It's not. It's surviving with good posture" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_vault_d14", who = { blocs = { "law" }, factions = { "alife_vault_police" } }, days = { 14, 100000 }, stance = { "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "What's at the depository anyway?",
      nodes = {
        start = { npc = { "Gold. Tons of it. You can't eat it, can't burn it, can't shoot with it. We guard it anyway" }, choices = {
          { text = "Why?", go = "why" },
          { text = "Give me a bar and I'll leave", go = "bar" },
          { text = "That's the saddest job in the world", go = "sad" } } },
        why = { npc = { "Because that's the order. And when you stop following the last order, what are you?" }, finish = { afterMs = 3000 } },
        bar = { npc = { "*Snorts* And do what with it, buy a can of beans for a million dollars?" }, emote = "laugh", finish = { afterMs = 3000 } },
        sad = { npc = { "Second saddest. The saddest is guarding it alone. I'm getting there" }, emote = "sigh", finish = { afterMs = 3000 } },
      } },

    { id = "law_family_found_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "Did you ever find your family?",
      nodes = {
        start = { npc = { "Found the house. Door was open. Kitchen table set for four", "I found my brother. What was left of him" }, emote = "look_away", choices = {
          { text = "I'm so sorry", go = "sorry" },
          { text = "Maybe they got out", go = "out" },
          { text = "What keeps you going?", go = "going" } } },
        sorry = { npc = { "Thanks. Everybody's sorry. It's the new hello" }, finish = { afterMs = 3000 } },
        out = { npc = { "Maybe. I tell myself that on the good nights" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        going = { npc = { "Spite, mostly. And people like you asking questions like that" }, emote = "smile", effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_contact_d14", who = { blocs = { "law" } }, days = { 14, 30 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "Can I count on you if things get bad?",
      nodes = {
        start = { npc = { "Things are bad", "Define bad" }, choices = {
          { text = "Worse than now. Raiders at my door bad", go = "worse" },
          { text = "I'd come help you too", go = "both", need = { rep = 15 } },
          { text = "Forget it", go = "forget" } } },
        worse = { npc = { "Then you run, not fight. But okay, here's where to find me. I'll come if I can" }, effect = { contact = "self" }, finish = { afterMs = 3000 } },
        both = { npc = { "Deal. Here. Two knocks, then one. That's us" }, effect = { contact = "self", rep = 3, memory = "law_mutual_aid" }, finish = { afterMs = 3000, mood = "warm" } },
        forget = { npc = { "Okay" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_city_rivalry_d14", who = { blocs = { "law" }, factions = { "alife_louisville_police", "alife_jefferson_police" } }, days = { 14, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "Still feuding with the other department?",
      nodes = {
        start = { npc = { "*Laughs* There's maybe nine of us total between both. We share a fire now. Feels like a joke" }, choices = {
          { text = "Took the end of the world", go = "took" },
          { text = "Who's in charge of the nine?", go = "charge" } } },
        took = { npc = { "And a lot of funerals. But yeah. Turns out the other guys are alright. Don't tell them" }, emote = "smile", finish = { afterMs = 3000, mood = "warm" } },
        charge = { npc = { "We argue about it every night. It's the only normal thing left" }, emote = "laugh", finish = { afterMs = 3000 } },
      } },

    { id = "law_rules_d14", who = { blocs = { "law" } }, days = { 14, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "What are the rules where you live?",
      nodes = {
        start = { npc = { "Three. Nobody eats alone, nobody goes out alone, nobody points a gun at anybody inside the fence" }, choices = {
          { text = "And if someone breaks them?", go = "break_n" },
          { text = "Simple. I like it", go = "like" } } },
        break_n = { npc = { "First time, a talk. Second time, a long walk without a weapon" }, finish = { afterMs = 3000 } },
        like = { npc = { "Simple's all we can enforce" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
      } },

    { id = "law_order_cover_d14", who = { blocs = { "law" } }, days = { 14, 100000 }, stance = { "friendly", "neutral" }, tab = "order", weight = 1, cooldownHours = 6,
      prompt = "Cover me while I loot this place",
      nodes = {
        start = { npc = { "Loot? It's called recovering property now. ..Fine. What's my cut?" }, choices = {
          { text = "Half of what I find", go = "half", effect = { rep = 2 } },
          { text = "Gratitude", go = "grat" },
          { text = "Your cut is not dying", go = "dying" } } },
        half = { npc = { "Deal. I've got the street. Be quick, quiet, and don't trip any alarms" }, finish = { afterMs = 3000, mood = "warm" } },
        grat = { npc = { "*Snorts* I'll take a can of gratitude. Go, I've got you" }, finish = { afterMs = 3000 } },
        dying = { npc = { "Charming. I'll cover you anyway, because I'm a sucker" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_city_news_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 2, cooldownHours = 12,
      prompt = "What's going on around the city right now?",
      nodes = {
        start = { npc = { "News? There's no news. There's weather and there's who died. Today it's cloudy and a guy named Pete" }, choices = {
          { text = "Who was Pete?", go = "pete" },
          { text = "You used to care about this stuff", go = "care" },
          { text = "Cloudy's not bad", go = "cloudy" } } },
        pete = { npc = { "Guy who fixed radios. Nobody'll fix radios now. That's how it goes, one skill at a time, gone" }, emote = "sigh", finish = { afterMs = 3000 } },
        care = { npc = { "I still care. I just stopped thinking caring does anything" }, finish = { afterMs = 3000 } },
        cloudy = { npc = { "*Snorts* Look at you, an optimist. Hang onto that" }, emote = "laugh", finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_badge_past_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 2, cooldownHours = 48,
      prompt = "You still carry the badge?",
      nodes = {
        start = { npc = { "*Sighs* It's in a drawer somewhere. With the rest of who I was", "Traded it. Guy wanted it for his kid. Got a can of peaches" }, choices = {
          { text = "Do you miss it?", go = "miss" },
          { text = "Who are you now then?", go = "who" },
          { text = "Good. Badges never meant much anyway", go = "never" } } },
        miss = { npc = { "I miss knowing what I was supposed to do. The badge just said it out loud" }, finish = { afterMs = 3000 } },
        who = { npc = { "Someone who's good at staying alive. That's the whole resume now" }, choices = {
          { text = "That's not nothing", go = "not_n" },
          { text = "Sounds lonely", go = "lonely" } } },
        not_n = { npc = { "No. I guess it's not. Thanks" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        lonely = { npc = { "It is. You're the first person I've talked to in four days who wasn't trying to take something" }, emote = "look_away", effect = { rep = 2 }, finish = { afterMs = 3000 } },
        never = { npc = { "To you, maybe. To me it was a promise. I broke it. Different thing" }, emote = "angry", finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_stopped_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "You used to keep order around here, right?",
      nodes = {
        start = { npc = { "Used to. Tried. Then I watched a man shoot his brother over a can of peaches, and I stopped" }, choices = {
          { text = "Somebody has to keep trying", go = "try" },
          { text = "Can't blame you", go = "blame" },
          { text = "What would it take to start again?", go = "again" } } },
        try = { npc = { "Then you do it. I'll hold your coat" }, finish = { afterMs = 3000 } },
        blame = { npc = { "Nobody blames anyone anymore. That's sort of the problem" }, finish = { afterMs = 3000 } },
        again = { npc = { "People who'd listen. Enough of them in one place. ..Maybe. Ask me in a month" }, effect = { memory = "law_maybe_again" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_own_law_d30", who = { blocs = { "law" }, factions = { "alife_county_law_remnants", "alife_corrections_remnants", "alife_police", "alife_sheriff" } }, days = { 30, 100000 }, stance = { "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Who made you judge out here?",
      nodes = {
        start = { npc = { "Nobody. That's the problem. Also kind of the point" }, choices = {
          { text = "So you just make it up", go = "make" },
          { text = "What's your law then?", go = "law" },
          { text = "I'd follow it, if it's fair", go = "fair" } } },
        make = { npc = { "Every law ever was made up by somebody. We just skipped the voting" }, finish = { afterMs = 3000 } },
        law = { npc = { "Don't hurt people who aren't hurting you. Share water. Bury the dead. Everything else is negotiable" }, finish = { afterMs = 3000 } },
        fair = { npc = { "*Nods* Fair's what we're aiming at. We miss a lot. Come by and see" }, effect = { contact = "outpost", rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_outpost_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 2, cooldownHours = 24,
      prompt = "Where do you live these days?",
      nodes = {
        start = { npc = { "Somewhere with walls", "Not telling. No offence" }, choices = {
          { text = "I've helped you before. Trust me a little", go = "trust", need = { rep = 25 } },
          { text = "I've got supplies to trade", go = "trade" },
          { text = "Fair. I'd keep it quiet too", go = "fair" } } },
        trust = { npc = { "*Long look* Yeah. You have. Here. Come with empty hands and a white rag, they know the signal" }, effect = { contact = "outpost", rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        trade = { npc = { "Traders I'll tell where to wait. Not where we sleep. Here's the drop spot" }, effect = { contact = "self" }, finish = { afterMs = 3000 } },
        fair = { npc = { "Smart. You'll live longer than most" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
      } },

    { id = "law_home_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "friendly", "neutral" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "Can I come visit sometime?",
      nodes = {
        start = { npc = { "Visit? Like a neighbour? *Laughs* That's adorable" }, choices = {
          { text = "I mean it. Coffee and talk", go = "mean", need = { rep = 15 } },
          { text = "Forget I asked", go = "forget" } } },
        mean = { npc = { "..Okay. Yeah. Here's the place. Knock, say your name, wait. Bring coffee, actually" }, effect = { contact = "home", rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        forget = { npc = { "Hey, no, it's.. it was nice to be asked" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_task_fuel_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "friendly", "neutral", "careful" }, tab = "task", weight = 1, cooldownHours = 2,
      prompt = "Need a hand with anything?",
      nodes = {
        start = { npc = { "Fuel. Two cans. We've got a car that runs and a sick man who needs to get somewhere with a doctor" }, choices = {
          { text = "I'll find two cans", go = "take", need = { notFlag = "law_t_fuel30" }, effect = { task = { id = "fetch_item", item = "Base.PetrolCan", count = 2 }, memory = "law_t_fuel30" } },
          { text = "Still siphoning", go = "active", need = { taskActive = "fetch_item" } },
          { text = "Two cans, here", go = "done", need = { taskDone = "fetch_item", notFlag = "law_t_fuel30_paid" } },
          { text = "Is there even a doctor left?", go = "doctor" } } },
        doctor = { npc = { "Rumour says yes. Rumours are all we've got. Help or don't" }, finish = { afterMs = 3000 } },
        take = { npc = { "Thanks. He's got a few days. Maybe" }, finish = { afterMs = 3000 } },
        active = { npc = { "He's coughing worse. Hurry if you can" }, finish = { afterMs = 3000 } },
        done = { npc = { "That'll do it. You might've bought him a life" }, choices = {
          { text = "What do I get?", go = "pay" },
          { text = "Fuel's gold now, you know that", go = "pay", effect = { negotiate = { skill = "charm", dc = 13, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "Box of shells. Same as gold, these days" }, effect = { reward = "ammo_small", memory = "law_t_fuel30_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "I know. *Sighs* Take the pistol. He can't shoot anyway, he can barely sit up" }, effect = { reward = "pistol_m9", memory = "law_t_fuel30_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "And bullets are diamonds. Take the box" }, effect = { reward = "ammo_small", memory = "law_t_fuel30_paid" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_task_clear_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "friendly", "neutral", "careful" }, tab = "task", weight = 1, cooldownHours = 2,
      prompt = "Anything you need cleared out?",
      nodes = {
        start = { npc = { "There's a house we want. Good walls, a well. Problem is the family inside never left. Not alive, anyway" }, choices = {
          { text = "I'll clear it", go = "take", need = { notFlag = "law_t_clear30" }, effect = { task = { id = "clear_house" }, memory = "law_t_clear30" } },
          { text = "Working on it", go = "active", need = { taskActive = "clear_house" } },
          { text = "It's empty now", go = "done", need = { taskDone = "clear_house", notFlag = "law_t_clear30_paid" } },
          { text = "Why don't you do it?", go = "why" } } },
        why = { npc = { "I did the last three. I'm tired of faces. Your turn" }, choices = {
          { text = "Fine. I'll go", go = "take", need = { notFlag = "law_t_clear30" }, effect = { task = { id = "clear_house" }, memory = "law_t_clear30" } },
          { text = "Pass", go = "no" } } },
        take = { npc = { "Marked it. Bury them out back if you've got the stomach. If not, we'll do it" }, finish = { afterMs = 3000 } },
        active = { npc = { "Still in there? Slow and quiet" }, finish = { afterMs = 3000 } },
        done = { npc = { "Good. We move in tomorrow. Christ, a well" }, emote = "smile", choices = {
          { text = "Pay up", go = "pay" },
          { text = "A house with a well is worth a lot more than shells", go = "pay", effect = { negotiate = { skill = "charm", dc = 12, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "Shells. And a room, if you ever need one" }, effect = { reward = "ammo_small", contact = "home", memory = "law_t_clear30_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "Okay, you're right. The .45, a box, and the room" }, effect = { reward = "pistol_1911", contact = "home", memory = "law_t_clear30_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "It's worth what I have. Shells" }, effect = { reward = "ammo_small", memory = "law_t_clear30_paid" }, finish = { afterMs = 3000 } },
        no = { npc = { "Sure. Someone else's turn then" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_task_kill_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "friendly", "neutral" }, tab = "task", weight = 1, cooldownHours = 2,
      prompt = "You look busy",
      nodes = {
        start = { npc = { "A herd's been drifting toward our fence. Twenty, thirty. If someone thins the front, the rest wander off" }, choices = {
          { text = "I'll thin them", go = "take", need = { notFlag = "law_t_kill30" }, effect = { task = { id = "kill_zeds", count = 20 }, memory = "law_t_kill30" } },
          { text = "Still on it", go = "active", need = { taskActive = "kill_zeds" } },
          { text = "They're thinned. Mostly dead", go = "done", need = { taskDone = "kill_zeds", notFlag = "law_t_kill30_paid" } },
          { text = "Thirty? Alone?", go = "alone" } } },
        alone = { npc = { "Pick them off from the edge. Don't let them bunch. And run if it goes bad, no shame" }, choices = {
          { text = "Okay, I'm in", go = "take", need = { notFlag = "law_t_kill30" }, effect = { task = { id = "kill_zeds", count = 20 }, memory = "law_t_kill30" } },
          { text = "No way", go = "no" } } },
        take = { npc = { "Go get 'em. Watch your flanks" }, finish = { afterMs = 3000 } },
        active = { npc = { "Still hear them groaning at night" }, finish = { afterMs = 3000 } },
        done = { npc = { "*Whistles* You're a machine. Thank you" }, choices = {
          { text = "Ammo, please", go = "pay" },
          { text = "I spent more than I'll get back", go = "pay", effect = { negotiate = { skill = "charm", dc = 12, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "A box back. Fair trade" }, effect = { reward = "ammo_small", memory = "law_t_kill30_paid", rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "Right. Box and some meds then. You're bleeding a bit, by the way" }, effect = { reward = "ammo_small", give = { item = "Base.Bandage", count = 2 }, memory = "law_t_kill30_paid", rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "We all spend more than we get back. That's the economy. Box" }, effect = { reward = "ammo_small", memory = "law_t_kill30_paid" }, finish = { afterMs = 3000 } },
        no = { npc = { "Smart, probably" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_task_find_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "friendly", "neutral", "careful" }, tab = "task", weight = 1, cooldownHours = 2,
      prompt = "Got anything I can help with?",
      nodes = {
        start = { npc = { "Our runner went out three days ago and didn't come back. Kid, nineteen. Bring me something, so I can tell his mother" }, choices = {
          { text = "I'll find him", go = "take", need = { notFlag = "law_t_find30" }, effect = { task = { id = "find_person" }, memory = "law_t_find30" } },
          { text = "Still searching", go = "active", need = { taskActive = "find_person" } },
          { text = "I found him. I'm sorry", go = "done", need = { taskDone = "find_person", notFlag = "law_t_find30_paid" } },
          { text = "Maybe he ran", go = "ran" } } },
        ran = { npc = { "Maybe. Then bring me proof he ran. Either way she needs to know" }, choices = {
          { text = "Okay. I'll look", go = "take", need = { notFlag = "law_t_find30" }, effect = { task = { id = "find_person" }, memory = "law_t_find30" } },
          { text = "Can't do it", go = "no" } } },
        take = { npc = { "His last spot's marked. Be careful, whatever got him might still be there" }, finish = { afterMs = 3000 } },
        active = { npc = { "She asks me every morning" }, finish = { afterMs = 3000 } },
        done = { npc = { "*Closes eyes* Okay. Okay. I'll tell her. Thank you for not making me guess" }, emote = "cry", choices = {
          { text = "Whatever you can give", go = "pay" },
          { text = "It cost me to go out there", go = "pay", effect = { negotiate = { skill = "charm", dc = 11, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "Meds. Ours, but you earned them" }, effect = { reward = "meds", memory = "law_t_find30_paid", rep = 5 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "His mother said give you this. His pistol. She doesn't want to see it again" }, effect = { reward = "pistol_m9", memory = "law_t_find30_paid", rep = 5 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "It costs everyone. Meds, that's it" }, effect = { reward = "meds", memory = "law_t_find30_paid" }, finish = { afterMs = 3000 } },
        no = { npc = { "Right. I'll go myself then" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_task_medicine_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "friendly", "neutral" }, tab = "task", weight = 1, cooldownHours = 2,
      prompt = "How's everyone holding up at your place?",
      nodes = {
        start = { npc = { "Badly. We've got a fever going around. Real flu, not the other thing. We need medicine" }, choices = {
          { text = "I'll bring some", go = "take", need = { notFlag = "law_t_med30" }, effect = { task = { id = "medicine" }, memory = "law_t_med30" } },
          { text = "Still looking", go = "active", need = { taskActive = "medicine" } },
          { text = "Here's what I found", go = "done", need = { taskDone = "medicine", notFlag = "law_t_med30_paid" } },
          { text = "Wish I could help", go = "no" } } },
        take = { npc = { "Anything. Pills, antibiotics, even cough syrup. Thank you" }, finish = { afterMs = 3000 } },
        no = { npc = { "Yeah. Everyone wishes" }, finish = { afterMs = 3000 } },
        active = { npc = { "Two more down since yesterday" }, finish = { afterMs = 3000 } },
        done = { npc = { "This is.. this is a lot. Thank you" }, emote = "smile", choices = {
          { text = "Glad to help", go = "pay" },
          { text = "You know what medicine's worth right now", go = "pay", effect = { negotiate = { skill = "charm", dc = 12, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "Food and shells. And you're welcome at our fire" }, effect = { reward = "ammo_small", contact = "outpost", memory = "law_t_med30_paid", rep = 5 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "I do. The .45 and a box. And our fire's yours" }, effect = { reward = "pistol_1911", contact = "outpost", memory = "law_t_med30_paid", rep = 5 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "I do, and I can't pay it. Shells, food, sorry" }, effect = { reward = "ammo_small", memory = "law_t_med30_paid" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_trade_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "friendly", "neutral", "careful" }, tab = "trade", weight = 1, cooldownHours = 6,
      prompt = "What are you trading?",
      nodes = {
        start = { npc = { "Nine mil, shells, a flashlight. Want antibiotics, batteries, booze. Booze mostly, I won't lie" }, choices = {
          { text = "Whiskey for a box of nine", go = "whiskey", need = { item = "Base.Whiskey", count = 1 }, effect = { take = { item = "Base.Whiskey", count = 1 }, give = { item = "Base.Bullets9mmBox", count = 2 } } },
          { text = "Antibiotics for shells", go = "anti", need = { item = "Base.Antibiotics", count = 1 }, effect = { take = { item = "Base.Antibiotics", count = 1 }, give = { item = "Base.ShotgunShellsBox", count = 2 } } },
          { text = "Batteries for the flashlight", go = "torch", need = { item = "Base.Battery", count = 2 }, effect = { take = { item = "Base.Battery", count = 2 }, give = { item = "Base.HandTorch", count = 1 } } },
          { text = "Just looking", go = "look" } } },
        whiskey = { npc = { "Two boxes for that. Don't judge me" }, emote = "laugh", finish = { afterMs = 3000, mood = "warm" } },
        anti = { npc = { "Two boxes. Good trade for both of us" }, finish = { afterMs = 3000, mood = "warm" } },
        torch = { npc = { "There. Funny trade, but okay" }, finish = { afterMs = 3000 } },
        look = { npc = { "Looking's free. For now" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_trade_radio_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "friendly", "neutral" }, tab = "trade", weight = 1, cooldownHours = 24,
      prompt = "That radio for sale?",
      nodes = {
        start = { npc = { "This? Walkie. Long range. Nobody left to talk to on it though" }, choices = {
          { text = "Two antibiotics", go = "deal", need = { item = "Base.Antibiotics", count = 2 }, effect = { take = { item = "Base.Antibiotics", count = 2 }, give = { item = "Base.WalkieTalkie2", count = 1 } } },
          { text = "Why sell it?", go = "why" },
          { text = "Keep it, it's yours", go = "keep" } } },
        deal = { npc = { "Done. If you ever hear anyone on it, tell me. Please" }, effect = { memory = "law_sold_radio" }, finish = { afterMs = 3000, mood = "warm" } },
        why = { npc = { "Because I stopped listening for an answer about a week ago" }, emote = "sigh", finish = { afterMs = 3000 } },
        keep = { npc = { "Yeah. Maybe I'll try one more night" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_npc_asks_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "friendly", "neutral", "careful" }, tab = "trade", weight = 1, cooldownHours = 12,
      prompt = "You need anything?",
      nodes = {
        start = { npc = { "Matches. Lighter. Anything that makes fire. Ours got wet and it's getting cold" }, choices = {
          { text = "Here, take my lighter", go = "give", need = { item = "Base.Lighter", count = 1 }, effect = { take = { item = "Base.Lighter", count = 1 } } },
          { text = "Matches, here", go = "give", need = { item = "Base.Matches", count = 1 }, effect = { take = { item = "Base.Matches", count = 1 } } },
          { text = "Got none, sorry", go = "none" } } },
        give = { npc = { "You just saved our night. Here, take some food, it's cooked" }, effect = { reward = "food_small", rep = 5 }, finish = { afterMs = 3000, mood = "warm" } },
        none = { npc = { "We'll rub sticks together then. Like idiots" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_lower_weapon_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "neutral", "careful" }, tab = "order", weight = 2, cooldownHours = 1,
      prompt = "Don't shoot, I just want to talk",
      nodes = {
        start = { npc = { "Then talk with the {weapon} on the ground. I've buried people who wanted to just talk" }, choices = {
          { text = "Okay, it's on the ground", go = "ground", effect = { rep = 4, memory = "law_lowered" } },
          { text = "I keep it, you keep yours, we both relax", go = "both" },
          { text = "I'm not putting it down", go = "no" } } },
        ground = { npc = { "*Lowers own* Alright. Alright. I'm sorry. You learn to be like this" }, finish = { afterMs = 3000, mood = "warm" } },
        both = { npc = { "Fine. Fingers off triggers. And you stay on that side of the car" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
        no = { npc = { "Then we're done. Walk away. Backwards" }, emote = "angry", finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_test_truth_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Can I trust you?",
      nodes = {
        start = { npc = { "Funny, I was about to ask. Tell me something true about yourself. Something you wouldn't tell a stranger" }, choices = {
          { text = "I left someone behind to save myself", go = "left" },
          { text = "I'm scared all the time", go = "scared" },
          { text = "I don't trust anyone either", go = "either" },
          { text = "Nothing. That's my business", go = "nothing" } } },
        left = { npc = { "*Quiet* Yeah. Me too. Okay. I trust you a little more now" }, effect = { rep = 5, memory = "law_test_passed" }, finish = { afterMs = 3000, mood = "warm" } },
        scared = { npc = { "Good. The ones who aren't scared are the ones who get people killed" }, effect = { rep = 4, memory = "law_test_passed" }, finish = { afterMs = 3000, mood = "warm" } },
        either = { npc = { "That's not a secret, that's a fact. But okay, honest" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
        nothing = { npc = { "Then I'll keep mine too. And my distance" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_raids_d30", who = { blocs = { "law" } }, days = { 30, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 12,
      prompt = "Are the raids getting worse?",
      nodes = {
        start = { npc = { "Worse and smarter. They scout now. Watch a house for days, count the guns, then hit at dawn" }, choices = {
          { text = "How do I know if I'm being watched?", go = "watched" },
          { text = "What do I do if they come?", go = "come" } } },
        watched = { npc = { "Same car twice. Smoke on a hill that wasn't there. Somebody walking past who doesn't look at you" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
        come = { npc = { "Don't defend stuff, defend people. If it's more than you can count, leave the stuff" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_prison_d30", who = { blocs = { "law" } }, days = { 30, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "What's happening at the prison these days?",
      nodes = {
        start = { npc = { "The yard boys turned it into a fort. Towers manned, gates welded. They send crews out and they don't come back empty" }, choices = {
          { text = "Anyone peaceful left in there?", go = "peace" },
          { text = "Someone should hit them back", go = "hit" } } },
        peace = { npc = { "A cell block barred themselves in from the rest. Just want to be left alone. I respect that" }, finish = { afterMs = 3000 } },
        hit = { npc = { "With what army? You see one around? I don't" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_courthouse_d30", who = { blocs = { "law" }, factions = { "alife_courthouse" } }, days = { 30, 100000 }, stance = { "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Still keeping your records?",
      nodes = {
        start = { npc = { "Every day. Births too, believe it or not. Two this month. Two little people with no birth certificates till I wrote them" }, emote = "smile", choices = {
          { text = "That's amazing", go = "amazing" },
          { text = "What do you write for the dead?", go = "dead" },
          { text = "Write me in as a citizen", go = "citizen", need = { flag = "law_ledger_alive" } } } },
        amazing = { npc = { "It is. It really is. I cried on the page, smudged the ink" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        dead = { npc = { "Name, if known. Where. 'Put to rest by' and whoever did it. Everyone gets a line" }, finish = { afterMs = 3000 } },
        citizen = { npc = { "*Writes carefully* Citizen of what's left. Signed and sealed. Congratulations, you're official" }, effect = { rep = 4, memory = "law_citizen" }, finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_heli_d30", who = { blocs = { "law" } }, days = { 30, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "Heard a helicopter this morning",
      nodes = {
        start = { npc = { "You too? Thought I dreamed it. First one in weeks" }, choices = {
          { text = "Maybe someone's out there", go = "someone" },
          { text = "It'll drag every corpse in the county here", go = "drag" } } },
        someone = { npc = { "Someone with fuel and a working engine. That's either hope or the worst news yet" }, finish = { afterMs = 3000 } },
        drag = { npc = { "Yep. Lock down tonight. I'm telling everyone" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_cop_player_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "What did you do before all this?",
      nodes = {
        start = { npc = { "Wore a badge. Doesn't matter now. You?" }, choices = {
          { text = "Same. Still feels weird to say it", go = "cop", need = { profession = "police" } },
          { text = "Army. Feels like a different life", go = "vet", need = { profession = "veteran" } },
          { text = "Something useless. Like everybody", go = "useless" } } },
        cop = { npc = { "*Laughs* We're a dying breed. Literally. Come here, I'll show you something" }, effect = { rep = 5, memory = "law_fellow_cop" }, next = "cop2" },
        cop2 = { npc = { "My notebook. Every name I've helped since it fell. I bet yours would look the same" }, choices = {
          { text = "Mine's shorter", go = "short" },
          { text = "Keep writing", go = "keep" } } },
        short = { npc = { "Then make it longer. That's the job now, the only one left" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        keep = { npc = { "You too, officer" }, finish = { afterMs = 3000, mood = "warm" } },
        vet = { npc = { "Then you know. The day the orders stop, you find out who you really are" }, effect = { rep = 4, memory = "law_vet_known" }, finish = { afterMs = 3000, mood = "warm" } },
        useless = { npc = { "Nobody's useless now. Can you carry water? Then you're useful" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_ask_supplies_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Could you spare some water?",
      nodes = {
        start = { npc = { "Water's the one thing we've got. The creek's still clean, god knows how" }, choices = {
          { text = "A bottle would save me", go = "bottle" },
          { text = "Where's the creek?", go = "creek" } } },
        bottle = { npc = { "Here. Boil it next time, okay? Even clean water lies" }, effect = { give = { item = "Base.WaterBottle", count = 1 } }, finish = { afterMs = 3000, mood = "warm" } },
        creek = { npc = { "*Smiles* Nice try. Ask me again when I know you better" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_npc_surrender_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "friendly", "neutral", "careful", "hostile" }, tab = "order", weight = 1, cooldownHours = 6,
      prompt = "Drop your weapon",
      nodes = {
        start = { npc = { "*Laughs bitterly* Go on then. Do it. I'm too tired to be scared of you" }, choices = {
          { text = "Down. Now", go = "down", need = { armed = true }, effect = { surrender = true, rep = -6 } },
          { text = "Hey. I'm not gonna shoot you", go = "not_n" },
          { text = "You okay?", go = "ok" } } },
        down = { npc = { "There. Happy? Take it. Take the boots too, they pinch" }, effect = { give = { item = "Base.Bullets9mmBox", count = 1 }, memory = "law_robbed" }, finish = { afterMs = 2500, mood = "cold" } },
        not_n = { npc = { "Then why point it? ..Sorry. I'm not okay" }, choices = {
          { text = "Let's sit down a minute", go = "sit" },
          { text = "Get some sleep", go = "sleep" } } },
        ok = { npc = { "No. No I'm not. Nobody asked in a while" }, next = "not_n" },
        sit = { npc = { "*Sits* Yeah. Okay. Thanks" }, effect = { rep = 5 }, finish = { afterMs = 3000, mood = "warm" } },
        sleep = { npc = { "Sleep. Right. I'll try" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_player_surrender_d30", who = { blocs = { "law" } }, days = { 30, 60 }, stance = { "friendly", "neutral", "careful", "hostile" }, tab = "order", weight = 1, cooldownHours = 1,
      prompt = "Don't shoot! I'm done, I give up",
      nodes = {
        start = { npc = { "*Gun stays up* Give me one reason not to. You came in quiet, you came in armed" }, choices = {
          { text = "I've got nobody. I'm just trying to live", go = "live" },
          { text = "I'll leave everything, just let me go", go = "leave" },
          { text = "Because you're still a cop, deep down", go = "cop" } } },
        live = { npc = { "*Long breath* Yeah. Everybody is. Go on. Other way" }, finish = { afterMs = 3000 } },
        leave = { npc = { "Keep your stuff. I'm not them. Go" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
        cop = { npc = { "*Lowers it* Low blow. Effective, but low. Get out of here" }, emote = "sigh", effect = { rep = 2 }, finish = { afterMs = 3000 } },
      } },

    { id = "law_miss_d30", who = { blocs = { "law" } }, days = { 30, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "What do you miss most?",
      nodes = {
        start = { npc = { "Boring calls. Cat in a tree. Kid lost at the fair. Fender bender, everyone yelling, nobody hurt" }, choices = {
          { text = "Sounds nice", go = "nice" },
          { text = "I miss hot showers", go = "shower" },
          { text = "I miss my people", go = "people" } } },
        nice = { npc = { "It was. I complained every day. Idiot" }, emote = "smile", finish = { afterMs = 3000, mood = "warm" } },
        shower = { npc = { "*Laughs* Oh god, don't. I'd shoot a man for a hot shower. Kidding. Mostly" }, emote = "laugh", effect = { rep = 1 }, finish = { afterMs = 3000, mood = "warm" } },
        people = { npc = { "Yeah. That's the real answer, isn't it. Mine too" }, emote = "sigh", finish = { afterMs = 3000 } },
      } },

    { id = "law_woods_d30", who = { blocs = { "law" }, factions = { "alife_conservation_remnants", "alife_conservation" } }, days = { 30, 100000 }, stance = { "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "How's the hunting out here?",
      nodes = {
        start = { npc = { "Deer are back. Bolder every week. Nobody's shooting them. Except me" }, choices = {
          { text = "Could you teach me to track?", go = "track" },
          { text = "Got any meat to trade?", go = "meat" } } },
        track = { npc = { "Watch the ground, not the trees. Fresh dirt is dark. Then wait. Most people can't wait" }, effect = { rep = 2 }, finish = { afterMs = 3000 } },
        meat = { npc = { "Smoked. For ammo. Rifle rounds, not pistol junk" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_corrections_d30", who = { blocs = { "law" }, factions = { "alife_corrections_remnants", "alife_rosewood_corrections" } }, days = { 30, 100000 }, stance = { "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "You used to be a prison guard?",
      nodes = {
        start = { npc = { "Corrections officer. Twelve years. Now I live in a house with three guys who used to be in my block" }, choices = {
          { text = "How's that working out?", go = "work" },
          { text = "That's insane", go = "insane" } } },
        work = { npc = { "Better than with some free folk I've met. They know what walls are for" }, finish = { afterMs = 3000 } },
        insane = { npc = { "*Laughs* One of them makes the best stew I ever had. Insane's relative now" }, emote = "laugh", finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_season_d30", who = { blocs = { "law" } }, days = { 30, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "How are you getting ready for {season}?",
      nodes = {
        start = { npc = { "Same as everyone. Stack wood, salt meat, pray. Mostly pray" }, choices = {
          { text = "Any tips?", go = "tips" },
          { text = "Do they slow down in the cold?", go = "cold" } } },
        tips = { npc = { "Pick one room and seal it. Heat that room only. Sleep in your clothes" }, finish = { afterMs = 3000 } },
        cold = { npc = { "They stiffen up. So do we. It's an even trade" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_regret_d30", who = { blocs = { "law" } }, days = { 30, 100000 }, stance = { "friendly", "neutral" }, tab = "ask", weight = 1, cooldownHours = 72,
      prompt = "Anything you'd do differently?",
      nodes = {
        start = { npc = { "Day one. I'd have gone home. Not to the station, home. Everything after that's just noise" }, emote = "look_away", choices = {
          { text = "You didn't know", go = "know" },
          { text = "You'd do it the same, I think", go = "same" } } },
        know = { npc = { "Nobody knew. That's what I tell myself at three in the morning" }, effect = { rep = 2 }, finish = { afterMs = 3000 } },
        same = { npc = { "*Small laugh* Yeah. Probably. Stupid oath" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_joke_d30", who = { blocs = { "law" } }, days = { 30, 100000 }, stance = { "friendly", "neutral" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "Tell me something funny",
      nodes = {
        start = { npc = { "Funny? Okay. A walker in a traffic cop vest was directing traffic yesterday. Arms flapping. Nobody listened. Same as before" }, emote = "laugh", choices = {
          { text = "*Laughs*", go = "laugh" },
          { text = "That's grim", go = "grim" } } },
        laugh = { npc = { "*Grins* See? Still got it" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        grim = { npc = { "Grim's all we've got. You laugh at grim or you cry at it" }, finish = { afterMs = 3000 } },
      } }
  },
}
