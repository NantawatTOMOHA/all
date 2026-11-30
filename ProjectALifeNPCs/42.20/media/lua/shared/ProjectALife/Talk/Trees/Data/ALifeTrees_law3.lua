return {
  bloc = "law",
  lines = {},
  trees = {
    { id = "law_city_news_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 2, cooldownHours = 12,
      prompt = "What's going on around the city right now?",
      nodes = {
        start = { npc = { "The city's a forest with windows now. Weeds through the asphalt, deer on the main street. It's almost pretty" }, choices = {
          { text = "Pretty?", go = "pretty" },
          { text = "Anyone still living there?", go = "living" },
          { text = "You've changed", go = "changed" } } },
        pretty = { npc = { "Quiet. The dead are thinning out, or slowing down. Some mornings you hear birds and nothing else" }, emote = "smile", finish = { afterMs = 3000 } },
        living = { npc = { "Scavengers in and out. Nobody stays. Too many corners" }, finish = { afterMs = 3000 } },
        changed = { npc = { "Everybody who's still here has. The ones who didn't change aren't" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_settlement_law_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 2, cooldownHours = 24,
      prompt = "Is there any law left now?",
      nodes = {
        start = { npc = { "There's rules. Different place, different rules. That's all law ever was, if you think about it" }, choices = {
          { text = "Who enforces them?", go = "who" },
          { text = "Do you miss real law?", go = "miss" },
          { text = "Rules are just power with manners", go = "power" } } },
        who = { npc = { "Whoever the place trusts. Sometimes that's me. Old habits, new county" }, finish = { afterMs = 3000 } },
        miss = { npc = { "I miss courts. Somebody other than me deciding. That was the real luxury" }, emote = "sigh", finish = { afterMs = 3000 } },
        power = { npc = { "*Laughs* Yeah. The manners are the important part though" }, emote = "laugh", effect = { rep = 1 }, finish = { afterMs = 3000 } },
      } },

    { id = "law_old_world_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "Do you think about the old world much?",
      nodes = {
        start = { npc = { "Less every week. I forgot my badge number last month. Fourteen years and it's just gone" }, choices = {
          { text = "Does that scare you?", go = "scare" },
          { text = "Maybe that's healing", go = "heal" } } },
        scare = { npc = { "It used to. Now it's like a coat that doesn't fit anymore. You just stop wearing it" }, finish = { afterMs = 3000 } },
        heal = { npc = { "Maybe. Or forgetting. They look the same from the inside" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_outpost_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 2, cooldownHours = 24,
      prompt = "Is your settlement taking new people?",
      nodes = {
        start = { npc = { "Depends who. We've had a few bad apples. One of them burned the smokehouse" }, choices = {
          { text = "You know me. I've proven myself", go = "proven", need = { rep = 30 } },
          { text = "I can work. Farming, fixing, guarding", go = "work" },
          { text = "Where is it?", go = "where" } } },
        proven = { npc = { "You have. Here. Show this mark at the gate, they'll know I sent you" }, effect = { contact = "outpost", reward = "outpost_coords", rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        work = { npc = { "That's the right answer. Come for a trial week. Here's where" }, effect = { contact = "outpost" }, finish = { afterMs = 3000 } },
        where = { npc = { "Not till I know you better. That's the price of the last guy" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_home_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral" }, tab = "info", weight = 1, cooldownHours = 48,
      prompt = "Where do you call home now?",
      nodes = {
        start = { npc = { "A farmhouse. Garden out back. A dog. Two cats who hate the dog. It's the most normal I've felt since" }, emote = "smile", choices = {
          { text = "That sounds perfect", go = "perfect" },
          { text = "Mind if I visit?", go = "visit", need = { rep = 20 } } } },
        perfect = { npc = { "It's not. But it's close enough that I'm scared of losing it" }, finish = { afterMs = 3000 } },
        visit = { npc = { "*Smiles* Yeah. Here. Bring seeds if you've got any" }, effect = { contact = "home", rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_task_escort_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "task", weight = 1, cooldownHours = 2,
      prompt = "Need anything done?",
      nodes = {
        start = { npc = { "I'm meeting someone to trade seed for salt. Last time I met someone, it was an ambush. Walk with me?" }, choices = {
          { text = "I'll come", go = "take", need = { notFlag = "law_t_escort60" }, effect = { task = { id = "escort_short" }, memory = "law_t_escort60" } },
          { text = "Let's go", go = "active", need = { taskActive = "escort_short" } },
          { text = "Trade went fine", go = "done", need = { taskDone = "escort_short", notFlag = "law_t_escort60_paid" } },
          { text = "Why trust them at all?", go = "why" } } },
        why = { npc = { "Because salt. You can't live without it, and they've got a whole truck" }, choices = {
          { text = "Fair. I'll come", go = "take", need = { notFlag = "law_t_escort60" }, effect = { task = { id = "escort_short" }, memory = "law_t_escort60" } },
          { text = "Not today", go = "no" } } },
        take = { npc = { "Stay a few steps back. If I scratch my ear, something's wrong" }, finish = { afterMs = 3000 } },
        active = { npc = { "Keep your eyes on their hands, not their faces" }, finish = { afterMs = 3000 } },
        done = { npc = { "*Lets out a breath* Good. Salt for the winter. Thank you" }, choices = {
          { text = "Pay me in salt", go = "pay" },
          { text = "I was ready to die for your salt. Let's talk", go = "pay", effect = { negotiate = { skill = "charm", dc = 14, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "Salted meat. Same thing, but tastier" }, effect = { reward = "food_small", memory = "law_t_escort60_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "*Laughs* Alright, alright. The old service pistol. I haven't fired it in weeks" }, effect = { reward = "pistol_m9", memory = "law_t_escort60_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "You weren't. You were bored. Here, meat" }, effect = { reward = "food_small", memory = "law_t_escort60_paid" }, finish = { afterMs = 3000 } },
        no = { npc = { "Okay. I'll take my chances" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_task_scout_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "task", weight = 1, cooldownHours = 2,
      prompt = "Got work for me?",
      nodes = {
        start = { npc = { "There's a group set up near us. Flags, fences, the works. I need eyes on them before we decide neighbours or trouble" }, choices = {
          { text = "I'll scout them", go = "take", need = { notFlag = "law_t_scout60" }, effect = { task = { id = "scout_outpost" }, memory = "law_t_scout60" } },
          { text = "Haven't had a look yet", go = "active", need = { taskActive = "scout_outpost" } },
          { text = "I watched them a while. Here's what I saw", go = "done", need = { taskDone = "scout_outpost", notFlag = "law_t_scout60_paid" } },
          { text = "Not today", go = "no" } } },
        take = { npc = { "Distance. Binoculars if you've got them. Don't let them see you, it'd start something" }, finish = { afterMs = 3000 } },
        active = { npc = { "No rush, but they're building fast" }, finish = { afterMs = 3000 } },
        no = { npc = { "Alright. We'll keep guessing" }, finish = { afterMs = 3000 } },
        done = { npc = { "Kids and gardens? Huh. Maybe neighbours then. That's.. that's actually good news" }, emote = "smile", choices = {
          { text = "Glad to bring good news. What's it worth?", go = "pay" },
          { text = "Intel like that is worth a lot", go = "pay", effect = { negotiate = { skill = "charm", dc = 12, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "A tip of my own. There's a place you'll want to know about" }, effect = { reward = "info", memory = "law_t_scout60_paid", rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "Fine. I'll show you exactly where our people are. You're welcome there" }, effect = { reward = "outpost_coords", memory = "law_t_scout60_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "Worth a rumour. Here" }, effect = { reward = "info", memory = "law_t_scout60_paid" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_task_seeds_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral" }, tab = "task", weight = 1, cooldownHours = 2,
      prompt = "What's the settlement short on?",
      nodes = {
        start = { npc = { "Bandages, always. We've got a farm going and farming is just a long way to cut yourself" }, choices = {
          { text = "I'll bring a stack", go = "take", need = { notFlag = "law_t_band60" }, effect = { task = { id = "fetch_item", item = "Base.Bandage", count = 6 }, memory = "law_t_band60" } },
          { text = "Still gathering", go = "active", need = { taskActive = "fetch_item" } },
          { text = "Six bandages", go = "done", need = { taskDone = "fetch_item", notFlag = "law_t_band60_paid" } },
          { text = "Can't spare the time", go = "no" } } },
        take = { npc = { "Six would last us a month. Thanks" }, finish = { afterMs = 3000 } },
        no = { npc = { "Fair. We'll boil rags again" }, finish = { afterMs = 3000 } },
        active = { npc = { "Someone cut their thumb this morning. Hurry, ha" }, finish = { afterMs = 3000 } },
        done = { npc = { "Perfect. Here, the settlement pays its debts" }, choices = {
          { text = "Thanks", go = "pay" },
          { text = "Six is a lot to find now", go = "pay", effect = { negotiate = { skill = "charm", dc = 10, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "Tools. We've got spares from the barn" }, effect = { reward = "tools", memory = "law_t_band60_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "It is. Tools and a box of shells" }, effect = { reward = "tools", give = { item = "Base.ShotgunShellsBox", count = 1 }, memory = "law_t_band60_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "It's what we agreed. Tools" }, effect = { reward = "tools", memory = "law_t_band60_paid" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_task_herd_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "task", weight = 1, cooldownHours = 2,
      prompt = "Anything threatening the settlement?",
      nodes = {
        start = { npc = { "A pack of old ones by the south road. Slow, rotten, but they don't stop. Clear them and we can plant there" }, choices = {
          { text = "I'll handle it", go = "take", need = { notFlag = "law_t_kill60" }, effect = { task = { id = "kill_zeds", count = 12 }, memory = "law_t_kill60" } },
          { text = "Still working", go = "active", need = { taskActive = "kill_zeds" } },
          { text = "South road's clear", go = "done", need = { taskDone = "kill_zeds", notFlag = "law_t_kill60_paid" } },
          { text = "Find someone else", go = "no" } } },
        take = { npc = { "Melee's fine with these. They fall apart. Don't breathe through your mouth" }, finish = { afterMs = 3000 } },
        no = { npc = { "Sure. The corn can wait" }, finish = { afterMs = 3000 } },
        active = { npc = { "Smell still drifts in at night" }, finish = { afterMs = 3000 } },
        done = { npc = { "Corn by spring! Thank you" }, emote = "laugh", choices = {
          { text = "Pay me", go = "pay" },
          { text = "Make it worth the smell", go = "pay", effect = { negotiate = { skill = "charm", dc = 12, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "Shells. And first pick of the corn" }, effect = { reward = "ammo_small", memory = "law_t_kill60_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "*Laughs* Fair. The .45, then. It's been lonely in the drawer" }, effect = { reward = "pistol_1911", memory = "law_t_kill60_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "Nothing's worth that smell. Shells" }, effect = { reward = "ammo_small", memory = "law_t_kill60_paid" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_trade_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "trade", weight = 1, cooldownHours = 6,
      prompt = "What's for trade today?",
      nodes = {
        start = { npc = { "Smoked meat, shells, some tools. Looking for coffee, smokes, medicine. Same as always" }, choices = {
          { text = "Coffee for shells", go = "coffee", need = { item = "Base.Coffee2", count = 1 }, effect = { take = { item = "Base.Coffee2", count = 1 }, give = { item = "Base.ShotgunShellsBox", count = 1 } } },
          { text = "Smokes for meat", go = "smokes", need = { item = "Base.CigarettePack", count = 1 }, effect = { take = { item = "Base.CigarettePack", count = 1 }, reward = "food_small" } },
          { text = "Antibiotics for tools", go = "anti", need = { item = "Base.Antibiotics", count = 1 }, effect = { take = { item = "Base.Antibiotics", count = 1 }, reward = "tools" } },
          { text = "Just browsing", go = "browse" } } },
        coffee = { npc = { "*Smells it* Oh. Oh that's real. Take the box, take two, no, one. One" }, emote = "laugh", finish = { afterMs = 3000, mood = "warm" } },
        smokes = { npc = { "Deal. I quit four times this year" }, finish = { afterMs = 3000, mood = "warm" } },
        anti = { npc = { "Good trade. Somebody's gonna live because of that" }, finish = { afterMs = 3000, mood = "warm" } },
        browse = { npc = { "Browsing. Like a mall. God, malls" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_trade_dogtag_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral" }, tab = "trade", weight = 1, cooldownHours = 24,
      prompt = "You collect dog tags?",
      nodes = {
        start = { npc = { "I keep a list of the dead. Tags help. Bring me one and I'll write a name down and pay you for it" }, choices = {
          { text = "Here's one I found", go = "tag", need = { item = "Base.Necklace_DogTag", count = 1 }, effect = { take = { item = "Base.Necklace_DogTag", count = 1 }, reward = "food_small", rep = 3 } },
          { text = "Why bother?", go = "why" } } },
        tag = { npc = { "*Reads it quietly* Okay. I've got you now. Here, thank you" }, emote = "sigh", finish = { afterMs = 3000 } },
        why = { npc = { "Because somebody might come looking one day. And they deserve an answer that isn't 'nobody knows'" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_test_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Why are you watching me like that?",
      nodes = {
        start = { npc = { "Because I've heard about someone who looks like you. Depends which story is true" }, choices = {
          { text = "What stories?", go = "stories" },
          { text = "Whatever you heard, judge me by now", go = "now" },
          { text = "The bad ones are true", go = "bad" } } },
        stories = { npc = { "One says you help. One says you take. Which one's walking up to me today?" }, choices = {
          { text = "The one who helps", go = "help" },
          { text = "Depends on you", go = "depends" } } },
        help = { npc = { "We'll see. Come back with your hands empty and we'll talk properly" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
        depends = { npc = { "Honest. Scary, but honest. Okay" }, finish = { afterMs = 3000 } },
        now = { npc = { "*Nods* That's fair. That's what I'd want too" }, effect = { rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        bad = { npc = { "Then turn around and keep walking. I don't want to find out" }, emote = "angry", effect = { rep = -3 }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_lower_weapon_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "neutral", "careful" }, tab = "order", weight = 2, cooldownHours = 1,
      prompt = "Easy, easy, I'm friendly",
      nodes = {
        start = { npc = { "Everyone's friendly till they're not. Put the {weapon} on your back and walk up slow" }, choices = {
          { text = "Done. On my back", go = "done", effect = { rep = 3, memory = "law_lowered" } },
          { text = "I'd rather keep it in hand", go = "hand" },
          { text = "My hands are empty already", go = "empty", need = { unarmed = true } } } },
        done = { npc = { "Thanks. Sorry. Last month someone smiled at our gate and then shot it up" }, finish = { afterMs = 3000, mood = "warm" } },
        hand = { npc = { "Then you stay out past the fence. Talk from there" }, finish = { afterMs = 2500, mood = "cold" } },
        empty = { npc = { "*Relaxes* Okay. Come on in then, slow" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_cop_player_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 72,
      prompt = "People say you used to be a cop",
      nodes = {
        start = { npc = { "People say a lot of things. Yeah. Feels like a story about someone else" }, choices = {
          { text = "Me too. Doesn't feel real anymore, does it", go = "cop", need = { profession = "police" } },
          { text = "I served. Same feeling", go = "vet", need = { profession = "veteran" } },
          { text = "Do you still act like one?", go = "act" } } },
        cop = { npc = { "*Smiles* No. But when someone yells for help, my feet still move before my head does. Yours too?" }, effect = { rep = 5, memory = "law_fellow_cop" }, choices = {
          { text = "Every time", go = "every" },
          { text = "Not anymore", go = "anymore" } } },
        every = { npc = { "Then we're still something. Not cops. Something" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        anymore = { npc = { "That's okay. You did enough of it" }, finish = { afterMs = 3000 } },
        vet = { npc = { "Then you know. The uniform comes off and the habits don't" }, effect = { rep = 4, memory = "law_vet_known" }, finish = { afterMs = 3000, mood = "warm" } },
        act = { npc = { "I still write things down. That's about it. And I still hate liars" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_npc_surrender_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral", "careful", "hostile" }, tab = "order", weight = 1, cooldownHours = 6,
      prompt = "Hands up. Now",
      nodes = {
        start = { npc = { "You know how many people are watching from those windows? Think hard", "Easy. You're about to make the worst choice of your life" }, choices = {
          { text = "Up. I mean it", go = "up", need = { armed = true }, effect = { surrender = true, rep = -10, factionRep = -10 } },
          { text = "..Okay. I'm backing off", go = "back" },
          { text = "Bluffing", go = "bluff" } } },
        up = { npc = { "*Hands rise slowly* Fine. You just lost every friend you had in this place" }, finish = { afterMs = 2000, mood = "hostile" } },
        back = { npc = { "Smart. Go. And don't come back armed" }, effect = { rep = -2 }, finish = { afterMs = 2500, mood = "cold" } },
        bluff = { npc = { "*Whistles once* Hear the safeties clicking? Walk away" }, emote = "angry", finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_raids_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 12,
      prompt = "Still having trouble with raiders?",
      nodes = {
        start = { npc = { "Fewer of them, but meaner. The weak ones died. The ones left are organised, like a business" }, choices = {
          { text = "How do you stop them?", go = "stop" },
          { text = "Do they ever make deals?", go = "deal" } } },
        stop = { npc = { "Make your place cost more than it's worth. Walls, watchers, and a reputation for shooting back" }, finish = { afterMs = 3000 } },
        deal = { npc = { "Some do. Tribute, they call it. We call it robbery with a calendar" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_prison_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "What's become of the prison?",
      nodes = {
        start = { npc = { "It's their kingdom. They've got the walls, the towers, and a mean streak a mile wide" }, choices = {
          { text = "Do they trade?", go = "trade" },
          { text = "Stay away from it, got it", go = "away" } } },
        trade = { npc = { "With people they can't beat. Anyone else, they just take" }, finish = { afterMs = 3000 } },
        away = { npc = { "Good. Too many good folks walked up to that gate thinking they could talk" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_courthouse_d60", who = { blocs = { "law" }, factions = { "alife_courthouse" } }, days = { 60, 100000 }, stance = { "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "What's the courthouse for now?",
      nodes = {
        start = { npc = { "Disputes. People come from miles to argue over a cow or a well. I listen, I write it down, they mostly accept it" }, choices = {
          { text = "So you're the judge now", go = "judge" },
          { text = "Why do they accept it?", go = "why" },
          { text = "I've got a dispute", go = "dispute", need = { rep = 20 } } } },
        judge = { npc = { "Clerk. Judge was a job for someone who wasn't scared. I just keep the paper" }, finish = { afterMs = 3000 } },
        why = { npc = { "Because it's written down. People trust paper more than each other. Always did" }, finish = { afterMs = 3000 } },
        dispute = { npc = { "*Opens ledger* Go on. Names first. I'll hear both sides, I promise" }, effect = { rep = 2, memory = "law_dispute_filed" }, finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_future_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "Do you think it ever gets better?",
      nodes = {
        start = { npc = { "It already is, a little. Fewer dead, more gardens. Kids playing inside the fence. Day {day} and I'm still here" }, emote = "smile", choices = {
          { text = "That's a lot of hope", go = "hope" },
          { text = "It could all fall apart tomorrow", go = "fall" } } },
        hope = { npc = { "Small hope. The kind you can carry. The big kind got everyone killed" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        fall = { npc = { "Sure. So could yesterday. It didn't. That's how you have to count" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_rebuild_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 72,
      prompt = "If the government came back, would you go back to the job?",
      nodes = {
        start = { npc = { "*Laughs* Which government? Whose? ..Honestly? I don't know. Maybe I'd just keep the farm" }, choices = {
          { text = "You'd be good at it now", go = "good" },
          { text = "Keep the farm", go = "farm" } } },
        good = { npc = { "Better than before. I know what people are really like now. That's not always a compliment" }, finish = { afterMs = 3000 } },
        farm = { npc = { "Yeah. Tomatoes don't lie to you" }, emote = "smile", finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_player_surrender_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral", "careful", "hostile" }, tab = "order", weight = 1, cooldownHours = 1,
      prompt = "I yield! Don't shoot",
      nodes = {
        start = { npc = { "Smart. Hands where we can see them. Why'd you come at our fence like that?" }, choices = {
          { text = "I didn't know it was yours", go = "didnt" },
          { text = "I was desperate", go = "desperate" } } },
        didnt = { npc = { "There's a flag. Next time, look for the flag. Go on, slow" }, finish = { afterMs = 3000 } },
        desperate = { npc = { "Then ask at the gate. We feed people who ask. We shoot people who sneak" }, effect = { give = { item = "Base.TinnedBeans", count = 1 } }, finish = { afterMs = 3000 } },
      } },

    { id = "law_name_any", who = { blocs = { "law" } }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "What's your name?",
      nodes = {
        start = { npc = { "{name}. Used to be Officer {name}. Now it's just {name}", "{name}. And you're {playerName}, I heard" }, choices = {
          { text = "Nice to meet you, {name}", go = "nice" },
          { text = "Officer has a nice ring to it", go = "ring" },
          { text = "I'm {playerName}", go = "me" } } },
        nice = { npc = { "Nice to meet anyone who isn't trying to eat me" }, effect = { rep = 1 }, finish = { afterMs = 3000, mood = "warm" } },
        ring = { npc = { "*Smiles* It did. Thanks" }, emote = "smile", effect = { rep = 1 }, finish = { afterMs = 3000, mood = "warm" } },
        me = { npc = { "{playerName}. I'll remember. I'm good with names, it was the job" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_from_any", who = { blocs = { "law" } }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "Where are you from?",
      nodes = {
        start = { npc = { "{town}. Born and raised. Knew every pothole, every drunk, every dog by name" }, choices = {
          { text = "Do you miss it?", go = "miss" },
          { text = "What's left of it?", go = "left" } } },
        miss = { npc = { "I miss the people. The potholes I can live without" }, emote = "smile", finish = { afterMs = 3000 } },
        left = { npc = { "The potholes" }, emote = "sigh", finish = { afterMs = 3000 } },
      } },

    { id = "law_blame_any", who = { blocs = { "law" } }, stance = { "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "You people should've stopped this",
      nodes = {
        start = { npc = { "*Stiffens* You think we didn't try?" }, choices = {
          { text = "Sorry. I'm angry at everybody", go = "sorry" },
          { text = "Not hard enough", go = "hard" },
          { text = "What did you see?", go = "see" } } },
        sorry = { npc = { "Yeah. Me too. Don't take it out on the ones still standing" }, finish = { afterMs = 3000 } },
        hard = { npc = { "I buried six guys from my shift. Say that again, I dare you" }, emote = "angry", effect = { rep = -5 }, finish = { afterMs = 2500, mood = "cold" } },
        see = { npc = { "Everything. Too fast. You can't arrest a fever" }, emote = "look_away", effect = { rep = 1 }, finish = { afterMs = 3000 } },
      } },

    { id = "law_thanks_any", who = { blocs = { "law" } }, stance = { "friendly", "neutral" }, tab = "ask", weight = 1, cooldownHours = 72,
      prompt = "Thanks for still doing what you do",
      nodes = {
        start = { npc = { "*Blinks* Oh. Huh. Nobody's said that in a long time" }, choices = {
          { text = "I mean it", go = "mean" },
          { text = "Someone should say it", go = "should" } } },
        mean = { npc = { "*Smiles* Thank you. Seriously. That's gonna get me through the night" }, effect = { rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        should = { npc = { "Well. You did. Take care of yourself out there" }, effect = { rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_zombie_tips_any", who = { blocs = { "law" } }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "Any tips for dealing with them?",
      nodes = {
        start = { npc = { "Head. Always the head. And never fight in a doorway, you get swarmed from both sides" }, choices = {
          { text = "What about guns?", go = "guns" },
          { text = "What if there's a lot of them?", go = "lot" },
          { text = "Anything else?", go = "else_n" } } },
        guns = { npc = { "Last resort. Every shot is a dinner bell for a mile around" }, finish = { afterMs = 3000 } },
        lot = { npc = { "Then you're not fighting, you're leaving. Fences slow them, stairs slow them, cars don't" }, finish = { afterMs = 3000 } },
        else_n = { npc = { "Rest before you're tired. Eat before you're hungry. Tired people make dead mistakes" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
      } },

    { id = "law_car_any", who = { blocs = { "law" } }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "Know where I can find a working car?",
      nodes = {
        start = { npc = { "Check garages, not streets. Keys are usually in the kitchen, on a hook by the door" }, choices = {
          { text = "What about police cruisers?", go = "cruiser" },
          { text = "Thanks", go = "thanks" } } },
        cruiser = { npc = { "*Laughs* Most are wrecked or out of gas. And the siren's a great way to die" }, emote = "laugh", finish = { afterMs = 3000 } },
        thanks = { npc = { "Don't drive fast. Hitting one at speed is like hitting a deer" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_dead_known_any", who = { blocs = { "law" } }, stance = { "friendly", "neutral" }, tab = "ask", weight = 1, cooldownHours = 72,
      prompt = "You ever recognise any of them?",
      nodes = {
        start = { npc = { "All the time. My barber. The guy from the hardware store. My old sergeant, still in his uniform" }, emote = "look_away", choices = {
          { text = "How do you handle it?", go = "handle" },
          { text = "That's awful", go = "awful" } } },
        handle = { npc = { "I say their name. Then I do it. It feels like the right order" }, finish = { afterMs = 3000 } },
        awful = { npc = { "It is. You get used to it. That's the most awful part" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_order_follow_any", who = { blocs = { "law" } }, stance = { "friendly", "neutral", "careful" }, tab = "order", weight = 1, cooldownHours = 6,
      prompt = "Follow me, I know a safe spot",
      nodes = {
        start = { npc = { "You want me to follow a stranger to a 'safe spot'? That's how bodies end up in basements" }, choices = {
          { text = "You're right, I'll tell you where instead", go = "tell" },
          { text = "Trust me", go = "trust", need = { rep = 30 } },
          { text = "Suit yourself", go = "suit" } } },
        tell = { npc = { "Better. Tell me and I'll go look on my own time" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
        trust = { npc = { "*Hesitates* ..You haven't let me down yet. Lead on. I'll be three steps back" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        suit = { npc = { "I always do" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_order_leave_any", who = { blocs = { "law" } }, stance = { "neutral", "careful" }, tab = "order", weight = 1, cooldownHours = 6,
      prompt = "This is my place. I need you to move on",
      nodes = {
        start = { npc = { "Your place? There's no deed office anymore", "Says who?" }, choices = {
          { text = "Says me. Please, I don't want trouble", go = "please" },
          { text = "I got here first, that's how it works now", go = "first" },
          { text = "Or we could share the watch", go = "share", need = { rep = 15 } } } },
        please = { npc = { "*Shrugs* Asked nicely. Alright. I'll find another roof" }, emote = "shrug", finish = { afterMs = 3000 } },
        first = { npc = { "Fair enough. That's about the only law left. I'm going" }, finish = { afterMs = 2500, mood = "cold" } },
        share = { npc = { "Share? ..Yeah. Okay. Two sets of eyes beats one" }, effect = { rep = 3, contact = "self" }, finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_hostage_any", who = { blocs = { "law" } }, days = { 7, 100000 }, stance = { "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 48,
      prompt = "Have you heard of people being taken?",
      nodes = {
        start = { npc = { "Taken, held, traded. Yeah. It's the newest business around. I used to work these cases" }, choices = {
          { text = "What do I do if I find someone held?", go = "find" },
          { text = "Who's doing it?", go = "who" } } },
        find = { npc = { "Count the guards first, then the exits. Never go in when they're awake. And come get me" }, effect = { contact = "self" }, finish = { afterMs = 3000 } },
        who = { npc = { "Whoever's desperate enough. Which is more people every week" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_cordon_any", who = { blocs = { "law" } }, days = { 7, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 48,
      prompt = "Is anyone getting out past the cordon?",
      nodes = {
        start = { npc = { "I heard of a family who tried. Swam the river at night. Nobody heard what happened after" }, choices = {
          { text = "Maybe they made it", go = "made" },
          { text = "Would you try?", go = "try" } } },
        made = { npc = { "Maybe. I like that version" }, emote = "smile", finish = { afterMs = 3000 } },
        try = { npc = { "And leave all these idiots to themselves? Nah. Somebody's got to keep count" }, emote = "laugh", finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_ask_shift_any", who = { blocs = { "law" } }, stance = { "friendly", "neutral" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "When do you sleep?",
      nodes = {
        start = { npc = { "When I fall over. Usually around dawn. Night's when they move and when people get brave" }, choices = {
          { text = "I could take a watch for you", go = "watch", need = { rep = 15 } },
          { text = "You'll burn out", go = "burn" } } },
        watch = { npc = { "*Looks surprised* You'd do that? ..Yeah. Wake me if anything moves. Anything" }, effect = { rep = 4, memory = "law_took_watch" }, finish = { afterMs = 3000, mood = "warm" } },
        burn = { npc = { "Burned out a while ago. I'm running on the smoke" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_task_letter_d60", who = { blocs = { "law" } }, days = { 60, 100000 }, stance = { "friendly", "neutral" }, tab = "task", weight = 1, cooldownHours = 2,
      prompt = "Need something delivered?",
      nodes = {
        start = { npc = { "A letter. My sister's group is two towns over. First letter I've written since it all fell" }, choices = {
          { text = "I'll carry it", go = "take", need = { notFlag = "law_t_letter60" }, effect = { task = { id = "deliver" }, memory = "law_t_letter60" } },
          { text = "Still on the road", go = "active", need = { taskActive = "deliver" } },
          { text = "She got it. She cried", go = "done", need = { taskDone = "deliver", notFlag = "law_t_letter60_paid" } },
          { text = "Not my kind of job", go = "no" } } },
        take = { npc = { "Don't read it. Okay, read it if you're bored, just don't tell me" }, emote = "laugh", finish = { afterMs = 3000 } },
        active = { npc = { "No rush. She's waited this long" }, finish = { afterMs = 3000 } },
        done = { npc = { "*Covers mouth* She's alive. She's really alive. Thank you" }, emote = "cry", choices = {
          { text = "Glad I could", go = "pay" },
          { text = "That was a long walk", go = "pay", effect = { negotiate = { skill = "charm", dc = 10, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "Meds. Good ones. You earned them twice" }, effect = { reward = "meds", memory = "law_t_letter60_paid", rep = 5 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "It was. Meds, and I'll tell you where our people are, you're welcome anytime" }, effect = { reward = "outpost_coords", give = { item = "Base.Bandage", count = 2 }, memory = "law_t_letter60_paid", rep = 5 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "And I'm grateful. Meds, that's what I've got" }, effect = { reward = "meds", memory = "law_t_letter60_paid" }, finish = { afterMs = 3000 } },
        no = { npc = { "Sure. I'll find a runner" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_order_door_d30", who = { blocs = { "law" } }, days = { 30, 100000 }, stance = { "friendly", "neutral" }, tab = "order", weight = 1, cooldownHours = 6,
      prompt = "Hold this door for me, I'll be quick",
      nodes = {
        start = { npc = { "How quick is quick? I've held doors for people who never came back out" }, choices = {
          { text = "Two minutes. Count them", go = "two" },
          { text = "If I'm not back, leave", go = "leave" },
          { text = "Never mind, I'll go another way", go = "never" } } },
        two = { npc = { "One Mississippi.. go. Go! I'm counting" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
        leave = { npc = { "Don't say that. ..Alright. But I'll wait three" }, emote = "sigh", finish = { afterMs = 3000 } },
        never = { npc = { "Smart. Never go in where you can't come out" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_groups_d14", who = { blocs = { "law" } }, days = { 14, 100000 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "Know any other groups around here?",
      nodes = {
        start = { npc = { "A few. Some decent, some you want nowhere near you. Depends what you're after" }, choices = {
          { text = "Decent ones. Somewhere to trade", go = "decent", need = { rep = 15 } },
          { text = "Who should I avoid?", go = "avoid" },
          { text = "What do you know about {faction}?", go = "faction" } } },
        decent = { npc = { "Here, there's a rumour worth chasing. Go in daylight" }, effect = { reward = "info" }, finish = { afterMs = 3000, mood = "warm" } },
        avoid = { npc = { "Anyone who wants your name before you've got theirs. And anyone blocking a road with a car" }, finish = { afterMs = 3000 } },
        faction = { npc = { "That's us, smart guy. What you see is what we are" }, emote = "laugh", finish = { afterMs = 3000 } },
      } },

    { id = "law_srt_join_d7", who = { blocs = { "law" }, factions = { "alife_ksp_srt" } }, days = { 7, 100000 }, stance = { "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "Still think I can't keep up with your team?",
      nodes = {
        start = { npc = { "Haven't decided. You stack on doors like a civilian" }, choices = {
          { text = "I've done this before", go = "before", need = { profession = "police" } },
          { text = "I was a soldier", go = "soldier", need = { profession = "veteran" } },
          { text = "Teach me then", go = "teach" } } },
        before = { npc = { "Patrol, not tactical. Different animal. But you don't flinch. I'll give you that" }, effect = { rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        soldier = { npc = { "Then you know fire and movement. Good. We'll see if you know quiet" }, effect = { rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        teach = { npc = { "Rule one. The door is where people die. Never stop in it. Rule two, see rule one" }, effect = { rep = 2 }, finish = { afterMs = 3000 } },
      } }
  },
}
