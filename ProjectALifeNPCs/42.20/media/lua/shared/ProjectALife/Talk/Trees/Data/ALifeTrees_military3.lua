return {
  bloc = "military",
  lines = {},
  trees = {
    {
      id = "military_d30_battalion_ground", who = { factions = { "alife_guard_remnants" } }, days = { 30, 9999 },
      stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 3, once = false, cooldownHours = 24,
      prompt = "What is this place?",
      nodes = {
        start = { npc = { "Battalion ground", "You're standing on Battalion ground, friend" }, next = "s2" },
        s2 = { npc = { "No bites. No theft. No weapon drawn on a soldier. Curfew at dark. That's the law here" }, choices = {
          { text = "Whose law?", go = "whose" },
          { text = "What happens at curfew?", go = "curfew" },
          { text = "Understood", go = "ok" } } },
        whose = { npc = { "Ours. Nobody else wrote one. Somebody had to" }, finish = { afterMs = 3000 } },
        curfew = { npc = { "After dark, anything moving outside the wall gets a warning. One" }, finish = { afterMs = 3000 } },
        ok = { npc = { "Good. Keep your hands where the towers can see them and you'll do fine" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d30_toll", who = { factions = { "alife_guard_remnants" } }, days = { 30, 9999 },
      stance = { "neutral", "careful" }, tab = "trade", weight = 2, once = false, cooldownHours = 12,
      prompt = "What's the toll to pass?",
      nodes = {
        start = { npc = { "One can of food or ten rounds. Battalion keeps the road clear, the road pays", "Road tax. One can. Don't make a face, it's cheaper than raiders" }, choices = {
          { text = "Here's a can", go = "pay", need = { item = "Base.TinnedBeans", count = 1 } },
          { text = "I helped your people before", go = "friend", need = { rep = 20 } },
          { text = "That's robbery", go = "rob" },
          { text = "I'll go around", go = "around" } } },
        pay = { npc = { "Logged. Road's yours today. Stay off the shoulder, it's mined with idiots" }, effect = { take = { item = "Base.TinnedBeans", count = 1 } }, finish = { afterMs = 3000 } },
        friend = { npc = { "Yeah, I know your face. Go on. Free today" }, effect = { rep = 1 }, finish = { afterMs = 2500, mood = "warm" } },
        rob = { npc = { "Robbery's what happens on the road we DON'T hold. Go try it" }, finish = { afterMs = 3000, mood = "cold" } },
        around = { npc = { "Your funeral. Literally, maybe" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d30_conscription", who = { factions = { "alife_guard_remnants" } }, days = { 30, 9999 },
      stance = { "neutral", "careful" }, tab = "ask", weight = 2, once = false, cooldownHours = 48,
      prompt = "Why do you keep asking me to sign up?",
      nodes = {
        start = { npc = { "Because we lose people every week", "Because you're alive, armed, and not stupid. That's rare" }, next = "s2" },
        s2 = { npc = { "Sign up, you get a bunk, food, a wall. And a duty roster. That's the catch" }, choices = {
          { text = "And if I say no?", go = "no" },
          { text = "Do people get forced?", go = "forced" },
          { text = "Maybe later", go = "later" } } },
        no = { npc = { "Then you're a civilian. Civilians pay the toll and don't get the wall" }, finish = { afterMs = 3000 } },
        forced = { npc = { "*Hesitates* ..not here. Not yet. Some posts, I hear things" }, emote = "look_away", finish = { afterMs = 3500 } },
        later = { npc = { "Later's how most people die out there" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d30_ranks", who = { blocs = { "military" } }, days = { 30, 9999 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "Do you guys still use ranks?",
      nodes = {
        start = { npc = { "Some of us", "Ranks? We have the guy who knows stuff and the rest of us" }, next = "s2" },
        s2 = { npc = { "The Major's a Major because he says so. And he kept forty people alive through the worst" }, choices = {
          { text = "Self-promoted?", go = "self" },
          { text = "Sounds like he earned it", go = "earned" } } },
        self = { npc = { "*Lowers voice* he was a captain in a supply unit. Don't repeat that" }, finish = { afterMs = 3000 } },
        earned = { npc = { "He did. Most days I'd follow him into a burning building" }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d30_task_nails", who = { blocs = { "military" } }, days = { 30, 9999 },
      stance = { "friendly", "neutral" }, tab = "task", weight = 2, once = false, cooldownHours = 48,
      prompt = "Your wall's looking rough",
      nodes = {
        start = { npc = { "Tell me about it. Nails. We need nails", "The north side's held up with prayers. Bring me nails" }, choices = {
          { text = "Got your nails", go = "done", need = { taskDone = "fetch_item" } },
          { text = "How many?", go = "ask" },
          { text = "Not my wall", go = "no" } } },
        ask = { npc = { "Two boxes. Hardware stores, garages, sheds" }, choices = {
          { text = "I'll bring them", go = "yes", effect = { task = { id = "fetch_item", item = "Base.NailsBox", count = 2, reward = "tools" } } },
          { text = "Pass", go = "no" } } },
        yes = { npc = { "Good. Tools on return, I keep a spare set" }, finish = { afterMs = 2500 } },
        done = { npc = { "Beautiful. Look at those. Shiny" }, emote = "smile", choices = {
          { text = "Glad to help", go = "paid", effect = { reward = "tools", rep = 3 } },
          { text = "Your wall stands because of me. Bit more?", effect = { negotiate = { skill = "charm", dc = 5, win = "win", lose = "lose" } } } } },
        paid = { npc = { "Come see it when it's done. You'll be proud" }, finish = { afterMs = 3000, mood = "warm" } },
        win = { npc = { "Ha, fine. Tools and a sidearm from the armory. Don't tell the Major" }, effect = { reward = "tools", give = { item = "Base.Bullets9mmBox", count = 1 }, rep = 2 }, finish = { afterMs = 3000 } },
        lose = { npc = { "The tools are already generous, friend" }, effect = { reward = "tools" }, finish = { afterMs = 2500 } },
        no = { npc = { "It's everybody's wall when the horde comes" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d30_task_count_raiders", who = { blocs = { "military" } }, days = { 30, 9999 },
      stance = { "friendly", "neutral" }, tab = "task", weight = 2, once = false, cooldownHours = 72,
      prompt = "Need intel on anyone?",
      nodes = {
        start = { npc = { "Raiders set up at {outpost}. I need heads and rifles counted", "There's a crew at {outpost} that's been watching our trucks. I want to watch them back" }, choices = {
          { text = "Counted them", go = "done", need = { taskDone = "scout_outpost" } },
          { text = "I'll go have a look", go = "yes", effect = { task = { id = "scout_outpost", reward = "outpost_coords" } } },
          { text = "Why me?", go = "why" } } },
        why = { npc = { "Because they know our uniforms. They don't know you" }, choices = {
          { text = "Alright", go = "yes", effect = { task = { id = "scout_outpost", reward = "outpost_coords" } } },
          { text = "No thanks", go = "no" } } },
        yes = { npc = { "Binoculars if you have them. Don't engage. If they see you, run, don't come here" }, finish = { afterMs = 3000 } },
        done = { npc = { "Talk. Numbers" }, choices = {
          { text = "Here's what I saw", go = "paid", effect = { reward = "outpost_coords", rep = 3, factionRep = 2 } },
          { text = "I risked a lot. I want a weapon, not just a map", effect = { negotiate = { skill = "charm", dc = 6, win = "win", lose = "lose" } } } } },
        paid = { npc = { "Good intel. Here's where our other post is, in case you need a friend" }, finish = { afterMs = 3000 } },
        win = { npc = { "Fair. You earned it. Map and a forty-five from the armory" }, effect = { reward = "pistol_1911", rep = 2 }, finish = { afterMs = 3000 } },
        lose = { npc = { "The map's the payment. Take it or don't" }, effect = { reward = "outpost_coords" }, finish = { afterMs = 2500, mood = "cold" } },
        no = { npc = { "Then stay clear of that road" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d30_task_deliver_post", who = { factions = { "alife_guard_remnants" } }, days = { 30, 9999 },
      stance = { "friendly", "neutral" }, tab = "task", weight = 2, once = false, cooldownHours = 48,
      prompt = "Anything that needs running?",
      nodes = {
        start = { npc = { "Our post at {outpost} needs a message. Radio's not safe, everybody listens", "Courier work. Take this to {outpost}. Sealed" }, choices = {
          { text = "Delivered", go = "done", need = { taskDone = "deliver" } },
          { text = "I'll carry it", go = "yes", effect = { task = { id = "deliver", reward = "ammo_small" }, contact = "outpost" } },
          { text = "What's in it?", go = "what" } } },
        what = { npc = { "None of your business. That's why it's sealed" }, choices = {
          { text = "Fine, I'll take it", go = "yes", effect = { task = { id = "deliver", reward = "ammo_small" }, contact = "outpost" } },
          { text = "Then carry it yourself", go = "no" } } },
        yes = { npc = { "Tell them the password's still the same. They'll know" }, finish = { afterMs = 3000 } },
        done = { npc = { "They got it? Good. Here's your pay" }, choices = {
          { text = "Thanks", go = "paid", effect = { reward = "ammo_small", rep = 3 } },
          { text = "That road's crawling. Pay me better", effect = { negotiate = { skill = "charm", dc = 4, win = "win", lose = "lose" } } } } },
        paid = { npc = { "Good courier. We'll call on you again" }, finish = { afterMs = 2500 } },
        win = { npc = { "Fine. Extra box, and you're on the trusted list" }, effect = { reward = "ammo_small", give = { item = "Base.Bullets9mmBox", count = 1 }, rep = 3 }, finish = { afterMs = 3000 } },
        lose = { npc = { "Courier rate is courier rate" }, effect = { reward = "ammo_small" }, finish = { afterMs = 2500 } },
        no = { npc = { "Noted" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d30_trade_rifle", who = { blocs = { "military" } }, days = { 30, 9999 },
      stance = { "friendly", "neutral" }, tab = "trade", weight = 2, once = false, cooldownHours = 24,
      prompt = "What does the armory trade?",
      nodes = {
        start = { npc = { "Armory doesn't trade. I do. Quietly", "Depends. Food buys a lot here" }, choices = {
          { text = "Eight cans for a box of rifle rounds", go = "rifle", need = { item = "Base.TinnedBeans", count = 8 } },
          { text = "Three bandages for shotgun shells", go = "shells", need = { item = "Base.Bandage", count = 3 } },
          { text = "Not today", go = "no" } } },
        rifle = { npc = { "Done. Don't wave it around inside" }, effect = { take = { item = "Base.TinnedBeans", count = 8 }, give = { item = "Base.556Box", count = 1 }, rep = 1 }, finish = { afterMs = 2500 } },
        shells = { npc = { "Fair. Here" }, effect = { take = { item = "Base.Bandage", count = 3 }, give = { item = "Base.ShotgunShellsBox", count = 1 }, rep = 1 }, finish = { afterMs = 2500 } },
        no = { npc = { "Come back hungry. Or with food" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d30_army_alive", who = { blocs = { "military" } }, days = { 30, 9999 },
      stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 2, once = false, cooldownHours = 24,
      prompt = "I heard the real Army is still out there",
      nodes = {
        start = { npc = { "We ARE the Army now", "Real Army? What are we, cosplay?" }, emote = "angry", choices = {
          { text = "I mean the ones with command", go = "command" },
          { text = "Someone on the radio says so", go = "radio" },
          { text = "Sorry. Didn't mean it like that", go = "sorry" } } },
        command = { npc = { "If they're out there, they've got reasons for not being here. I don't want to hear them" }, finish = { afterMs = 3500 } },
        radio = { npc = { "Everybody on the radio says something. Half of it's bait" }, next = "radio2" },
        radio2 = { npc = { "If it's real.. tell me first. Okay? First" }, emote = "look_away", effect = { rep = 1 }, finish = { afterMs = 3000 } },
        sorry = { npc = { "*Exhales* yeah. Sore spot. Forget it" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d30_courtmartial", who = { factions = { "alife_guard_remnants" } }, days = { 30, 9999 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 1, once = false, cooldownHours = 48,
      prompt = "What happens to people who break your rules?",
      nodes = {
        start = { npc = { "Depends which rule", "We hold a hearing. Three soldiers, one civilian. Fair as we can" }, next = "s2" },
        s2 = { npc = { "Thieves get walked out. People who hide a bite.. we don't wait for a hearing" }, emote = "look_away", choices = {
          { text = "That's harsh", go = "harsh" },
          { text = "That's sensible", go = "sense" } } },
        harsh = { npc = { "We lost nine people to one hidden bite. Harsh is what keeps the rest alive" }, finish = { afterMs = 3500 } },
        sense = { npc = { "Yeah. Doesn't make it easier" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d30_deserter_made_it", who = { factions = { "alife_deserters" } }, days = { 30, 9999 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "You guys made it this long?",
      nodes = {
        start = { npc = { "Barely", "Six of us left the line. Three of us are here" }, next = "s2" },
        s2 = { npc = { "We hunt, we trade, we stay away from the Battalion. They'd hang us for walking" }, choices = {
          { text = "Would they really?", go = "really" },
          { text = "You could go back", go = "back" } } },
        really = { npc = { "Ask anyone who went back. Oh wait, you can't" }, finish = { afterMs = 3000, mood = "cold" } },
        back = { npc = { "*Laughs* back to what? Saluting a supply captain who calls himself Major?" }, emote = "laugh", finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d30_deserter_bold", who = { factions = { "alife_deserters" } }, days = { 30, 9999 },
      stance = { "hostile", "careful" }, tab = "ask", weight = 2, once = false, cooldownHours = 6,
      prompt = "What do you want from me?",
      nodes = {
        start = { npc = { "Your pack. Your boots maybe. Depends on the size", "Everything you've got. Then you can walk" }, choices = {
          { text = "You were soldiers once", go = "once" },
          { text = "Take one step and you won't make two", go = "threat", need = { armed = true } },
          { text = "Okay, okay, here, take the food", go = "food", need = { item = "Base.TinnedBeans", count = 2 } } } },
        once = { npc = { "Once. Then we got hungry. Bag. Now" }, choices = {
          { text = "Fine, here, the food", go = "food", need = { item = "Base.TinnedBeans", count = 2 } },
          { text = "No", go = "refuse" } } },
        threat = { npc = { "*Steps back* ..easy. Easy. We're just talking. Go" }, emote = "scared", effect = { rep = -2 }, finish = { afterMs = 2500, mood = "scared" } },
        food = { npc = { "Smart. Get out of here before my buddy changes his mind" }, effect = { take = { item = "Base.TinnedBeans", count = 2 } }, finish = { afterMs = 2500, mood = "cold" } },
        refuse = { npc = { "Wrong answer" }, effect = { hostile = true, rep = -10 }, finish = { afterMs = 1500, mood = "hostile" } },
      },
    },
    {
      id = "military_d30_rotors_hope", who = { blocs = { "military" } }, days = { 30, 9999 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "Do you still listen for helicopters?",
      nodes = {
        start = { npc = { "Every day", "*Glances at the sky without meaning to*" }, next = "s2" },
        s2 = { npc = { "Most of us stopped. I can't. I hear rotors in the wind, in the generator, in my head" }, choices = {
          { text = "One came over last week", go = "came" },
          { text = "Maybe stop listening", go = "stop" } } },
        came = { npc = { "I know. It didn't land. They never land. But it flew, so somebody's flying" }, finish = { afterMs = 3500 } },
        stop = { npc = { "If I stop listening I stop being a soldier. I'm not ready for that" }, emote = "look_away", finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d30_miss", who = { blocs = { "military" } }, days = { 30, 9999 },
      stance = { "friendly" }, tab = "ask", weight = 2, once = false, cooldownHours = 48,
      prompt = "What do you miss most?",
      nodes = {
        start = { npc = { "Hot showers. Easy", "My dog. Ha, not my family, my dog. What does that say about me" }, choices = {
          { text = "That you loved your dog", go = "dog" },
          { text = "Me? Cold beer", go = "beer" },
          { text = "I miss being bored", go = "bored" } } },
        dog = { npc = { "*Smiles* yeah. She was a good girl. Hope someone let her out" }, emote = "smile", effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        beer = { npc = { "Oh, don't. Don't say that out loud. You'll start a riot" }, emote = "laugh", effect = { rep = 1 }, finish = { afterMs = 3000 } },
        bored = { npc = { "God yes. Remember being bored? On a couch?" }, emote = "laugh", effect = { rep = 1 }, finish = { afterMs = 3000, mood = "warm" } },
      },
    },
    {
      id = "military_d30_gate_check", who = { blocs = { "military" } }, days = { 30, 9999 },
      stance = { "careful" }, tab = "ask", weight = 3, once = false, cooldownHours = 4,
      prompt = "I'm friendly, I want to come in",
      nodes = {
        start = { npc = { "Hands where I can see them. Higher. Turn. Slow", "Everybody's friendly at the gate. Hands up" }, choices = {
          { text = "Hands up. I'm alone and I'm clean", go = "clean", need = { unarmed = true } },
          { text = "Rifle's slung, hands are up", go = "slung", need = { armed = true } },
          { text = "I've been here before", go = "before", need = { flag = "military_vet_known" } },
          { text = "Why so much paranoia?", go = "why" } } },
        clean = { npc = { "Okay. Tower's watching you. Walk to the cones and kneel" }, next = "clean2" },
        clean2 = { npc = { "Arms. Neck. Okay.. you're clean. Welcome to the wall. Behave" }, effect = { rep = 2 }, finish = { afterMs = 3000 } },
        slung = { npc = { "Keep it slung. You touch that strap inside, you're out. Or worse" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
        before = { npc = { "*Squints* oh. The vet. Okay, come on, but hands visible anyway, it's the rule" }, effect = { rep = 1 }, finish = { afterMs = 3000, mood = "warm" } },
        why = { npc = { "Last month a 'friendly' walked in with four friends in the trees. We buried six" }, finish = { afterMs = 3500, mood = "cold" } },
      },
    },
    {
      id = "military_d30_order_drop", who = { factions = { "alife_guard_remnants" } }, days = { 30, 9999 },
      stance = { "careful", "hostile" }, tab = "order", weight = 2, once = false, cooldownHours = 4,
      prompt = "Drop your weapon!",
      nodes = {
        start = { npc = { "You know how many rifles are watching you right now?", "On Battalion ground? You're out of your mind" }, choices = {
          { text = "I don't care. Drop it", go = "press", need = { armed = true } },
          { text = "Okay. Bad idea. Lowering mine", go = "back" } } },
        press = { npc = { "*Looks at the tower, looks at you* ..fine. FINE. It's down" }, emote = "angry", next = "press2" },
        press2 = { npc = { "You just made a lot of enemies, friend. Walk away while you still can" }, effect = { surrender = true, rep = -6, factionRep = -4 }, finish = { afterMs = 3000, mood = "cold" } },
        back = { npc = { "Smartest thing you've done today. Now leave" }, effect = { rep = -2 }, finish = { afterMs = 3000, mood = "cold" } },
      },
    },
    {
      id = "military_d30_task_meds_infirmary", who = { blocs = { "military" }, professions = { "medic", "corpsman", "orderly", "medical officer" } }, days = { 30, 9999 },
      stance = { "friendly", "neutral" }, tab = "task", weight = 2, once = false, cooldownHours = 48,
      prompt = "How's the infirmary?",
      nodes = {
        start = { npc = { "Six beds, two pills, one exhausted medic. Me", "Bad. I'm boiling bandages twice now" }, choices = {
          { text = "Brought you medicine", go = "done", need = { taskDone = "medicine" } },
          { text = "I'll find you meds", go = "yes", effect = { task = { id = "medicine", reward = "ammo_small" } } },
          { text = "Rough. Hang in there", go = "no" } } },
        yes = { npc = { "Anything. Antibiotics, painkillers, even vitamins. Go" }, finish = { afterMs = 2500 } },
        done = { npc = { "*Holds the bottle like gold* you have no idea" }, emote = "smile", choices = {
          { text = "Use it well", go = "paid", effect = { reward = "ammo_small", rep = 5 } },
          { text = "I need some for myself too. Trade me back meds", effect = { negotiate = { skill = "charm", dc = 4, win = "win", lose = "lose" } } } } },
        paid = { npc = { "You just saved someone. Come get patched free, anytime" }, effect = { memory = "military_medic_friend" }, finish = { afterMs = 3000, mood = "warm" } },
        win = { npc = { "Fair. Here's a kit. Bandages, wipes. And thanks" }, effect = { reward = "meds", rep = 3, memory = "military_medic_friend" }, finish = { afterMs = 3000 } },
        lose = { npc = { "I can't give back what I just begged for. Take the rounds" }, effect = { reward = "ammo_small" }, finish = { afterMs = 3000 } },
        no = { npc = { "Hanging. By a stitch" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d30_vet_rank", who = { blocs = { "military" } }, days = { 30, 9999 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 72,
      prompt = "You know I served, right?",
      nodes = {
        start = { npc = { "Rumor says. Prove it", "So you say" }, choices = {
          { text = "Your sentry's sleeping with his weapon on safe and his back to the gap", go = "real", need = { profession = "veteran" } },
          { text = "Take my word for it", go = "word" } } },
        real = { npc = { "*Turns, sees it* ..son of a. Hey! HEY, wake up!" }, emote = "angry", next = "real2" },
        real2 = { npc = { "Okay. Major would give you stripes on the spot. You'd want them?" }, choices = {
          { text = "No. I work alone. But I'll help", go = "alone" },
          { text = "Maybe. Tell him I asked", go = "maybe" } } },
        alone = { npc = { "Respect. Door's open, sergeant" }, effect = { rep = 5, factionRep = 2, memory = "military_vet_known" }, finish = { afterMs = 3000, mood = "warm" } },
        maybe = { npc = { "I'll tell him. He'll like that" }, effect = { rep = 4, factionRep = 1, memory = "military_vet_known" }, finish = { afterMs = 3000, mood = "warm" } },
        word = { npc = { "Words are cheap at the end of the world" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d30_outpost_contact", who = { blocs = { "military" } }, days = { 30, 9999 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 48, minRep = 10,
      prompt = "Where can I find more of your people?",
      nodes = {
        start = { npc = { "We hold {outpost}. You'd be welcome, mostly", "There's our post at {outpost}" }, choices = {
          { text = "Mark it on my map", go = "mark" },
          { text = "And where do you sleep?", go = "home", need = { rep = 25 } },
          { text = "Thanks, I'll remember", go = "bye" } } },
        mark = { npc = { "Done. Come in daylight, shout your name. Your name's on the list now" }, effect = { contact = "outpost", rep = 1 }, finish = { afterMs = 3000, mood = "warm" } },
        home = { npc = { "*Hesitates* ..you've earned it. Here. Don't bring trouble there" }, effect = { contact = "home" }, finish = { afterMs = 3000, mood = "warm" } },
        bye = { npc = { "Do that. Seriously" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d30_trade_food", who = { factions = { "alife_guard_remnants", "alife_road_militia" } }, days = { 30, 9999 },
      stance = { "friendly", "neutral" }, tab = "trade", weight = 2, once = false, cooldownHours = 24,
      prompt = "Anything to trade for food?",
      nodes = {
        start = { npc = { "Food? Always. What do you want?", "Food's the only real money left. What do you need" }, choices = {
          { text = "Four cans for a box of 9mm", go = "ammo", need = { item = "Base.TinnedBeans", count = 4 } },
          { text = "Four cans for bandages and pills", go = "meds", need = { item = "Base.TinnedBeans", count = 4 } },
          { text = "Never mind", go = "no" } } },
        ammo = { npc = { "Done. Pleasure" }, effect = { take = { item = "Base.TinnedBeans", count = 4 }, give = { item = "Base.Bullets9mmBox", count = 1 } }, finish = { afterMs = 2500 } },
        meds = { npc = { "Medic'll grumble. Here" }, effect = { take = { item = "Base.TinnedBeans", count = 4 }, give = { item = "Base.Bandage", count = 3 } }, finish = { afterMs = 2500 } },
        no = { npc = { "Okay" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d30_sf_mission", who = { factions = { "alife_sf_detachment", "alife_delta_detachment" } }, days = { 30, 9999 },
      stance = { "careful", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 48,
      prompt = "Are you still on a mission?",
      nodes = {
        start = { npc = { "Mission's whatever keeps us alive", "Original tasking expired a month ago" }, next = "s2" },
        s2 = { npc = { "We had a target. A package. A person. Doesn't matter now" }, choices = {
          { text = "Did you find it?", go = "find" },
          { text = "So what now?", go = "now" } } },
        find = { npc = { "*Long silence* we found it. Too late" }, emote = "look_away", finish = { afterMs = 3000 } },
        now = { npc = { "Now we keep the four of us breathing. Same as you" }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d30_militia_battalion", who = { factions = { "alife_road_militia" } }, days = { 30, 9999 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "You work with the Battalion?",
      nodes = {
        start = { npc = { "With? Under, more like", "We have an arrangement" }, next = "s2" },
        s2 = { npc = { "They hold the big roads, we hold the farm roads. They take a cut of the harvest" }, choices = {
          { text = "Fair deal?", go = "fair" },
          { text = "Sounds like taxes", go = "tax" } } },
        fair = { npc = { "Fair as anything is. Their rifles kept the bikers off us twice" }, finish = { afterMs = 3000 } },
        tax = { npc = { "*Laughs* yeah. Turns out the apocalypse has taxes too" }, emote = "laugh", finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d30_order_release", who = { factions = { "alife_guard_remnants" } }, days = { 30, 9999 },
      stance = { "neutral", "careful" }, tab = "order", weight = 1, once = false, cooldownHours = 48,
      prompt = "Let those people go. They're not prisoners",
      nodes = {
        start = { npc = { "They're labor detail. They broke the rules", "They stole from the stores. They work it off" }, choices = {
          { text = "How long?", go = "long" },
          { text = "That's slavery", go = "slave" },
          { text = "I'll pay their debt", go = "pay", need = { item = "Base.TinnedBeans", count = 6 } } } },
        long = { npc = { "Two weeks. Then they're free to leave. Or stay. Most stay" }, finish = { afterMs = 3000 } },
        slave = { npc = { "*Flinches* ..it's not. It's not. It's two weeks and three meals. Watch your mouth" }, emote = "angry", effect = { rep = -2 }, finish = { afterMs = 3000, mood = "cold" } },
        pay = { npc = { "..for strangers? Okay. Okay, they're yours. Get them out before the Major sees" }, effect = { take = { item = "Base.TinnedBeans", count = 6 }, rep = 4 }, finish = { afterMs = 3500, mood = "warm" } },
      },
    },
    {
      id = "military_d30_task_horde_edge", who = { blocs = { "military" } }, days = { 30, 9999 },
      stance = { "friendly", "neutral" }, tab = "task", weight = 2, once = false, cooldownHours = 24,
      prompt = "Need some of them thinned out?",
      nodes = {
        start = { npc = { "A pack's been circling the fields. Thin them before they find the wall", "Yes. Twenty-ish near the mark. Quietly" }, choices = {
          { text = "They're done", go = "done", need = { taskDone = "kill_zeds" } },
          { text = "I'll handle it", go = "yes", effect = { task = { id = "kill_zeds", count = 20, reward = "ammo_small" } } },
          { text = "Not today", go = "no" } } },
        yes = { npc = { "Pull them away from the wall first. Then go to work" }, finish = { afterMs = 2500 } },
        done = { npc = { "The fields are quiet. Good work" }, choices = {
          { text = "Pay up", go = "paid", effect = { reward = "ammo_small", rep = 3 } },
          { text = "Twenty of them alone. I want a gun", effect = { negotiate = { skill = "charm", dc = 5, win = "win", lose = "lose" } } } } },
        paid = { npc = { "Here. You're good at this" }, finish = { afterMs = 2500 } },
        win = { npc = { "You're right, you earned it. Armory's spare" }, effect = { reward = "pistol_m9", rep = 2 }, finish = { afterMs = 3000 } },
        lose = { npc = { "We pay in boxes, friend" }, effect = { reward = "ammo_small" }, finish = { afterMs = 2500 } },
        no = { npc = { "Okay" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d30_info_horde", who = { blocs = { "military" } }, days = { 30, 9999 },
      stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 2, once = false, cooldownHours = 12,
      prompt = "There's a horde moving through {nearTown}",
      nodes = {
        start = { npc = { "How big?", "Direction. Give me a direction" }, choices = {
          { text = "Huge. Coming this way", go = "huge" },
          { text = "Big but heading away", go = "away" },
          { text = "Thought you should know", go = "know" } } },
        huge = { npc = { "*Grabs the radio* all posts, all posts, horde inbound, double the wall!" }, emote = "scared", effect = { rep = 3, factionRep = 2 }, finish = { afterMs = 3000 } },
        away = { npc = { "Good. Thank god. Thanks for running here to say it" }, effect = { rep = 2, factionRep = 1 }, finish = { afterMs = 3000 } },
        know = { npc = { "We should. Thanks. That's what friends do now" }, effect = { rep = 2 }, finish = { afterMs = 2500, mood = "warm" } },
      },
    },
    {
      id = "military_d30_raid_heard", who = { blocs = { "military" } }, days = { 30, 9999 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "You hear about the raid?",
      nodes = {
        start = { npc = { "Which one? There's one every week", "We heard the gunfire. All night" }, choices = {
          { text = "The one on the settlement near {town}", go = "settle" },
          { text = "Are you gonna answer it?", go = "answer" } } },
        settle = { npc = { "Yeah. We sent a truck in the morning. Too late. Always too late" }, emote = "sigh", finish = { afterMs = 3000 } },
        answer = { npc = { "We answer it by not being next. Walls up, rifles up. That's the answer now" }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d60_warlord_toll", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "careful", "hostile" }, tab = "order", weight = 2, once = false, cooldownHours = 4,
      prompt = "Let me through",
      nodes = {
        start = { npc = { "The Colonel's road. The Colonel's toll", "This road belongs to the Colonel. You pay or you kneel" }, choices = {
          { text = "Here, three cans", go = "pay", need = { item = "Base.TinnedBeans", count = 3 } },
          { text = "Kneel? Are you serious?", go = "kneel" },
          { text = "Who the hell is the Colonel?", go = "who" },
          { text = "I'll turn back", go = "back" } } },
        pay = { npc = { "The Colonel thanks you. Go" }, effect = { take = { item = "Base.TinnedBeans", count = 3 } }, finish = { afterMs = 2500, mood = "cold" } },
        kneel = { npc = { "*Doesn't blink* everyone kneels. It's quicker than arguing" }, choices = {
          { text = "Fine. Three cans", go = "pay", need = { item = "Base.TinnedBeans", count = 3 } },
          { text = "No", go = "back" } } },
        who = { npc = { "A man who kept sixty soldiers alive when command forgot them. You'd kneel too" }, finish = { afterMs = 3000 } },
        back = { npc = { "Then turn back. The trees have eyes, remember that" }, finish = { afterMs = 2500, mood = "cold" } },
      },
    },
    {
      id = "military_d60_colonel", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "neutral", "careful" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "Who's in charge here now?",
      nodes = {
        start = { npc = { "The Colonel", "*Points up the hill* him. The Colonel" }, next = "s2" },
        s2 = { npc = { "Self-promoted. Don't say that near him. He gets ideas about loyalty" }, choices = {
          { text = "You don't sound like a fan", go = "fan" },
          { text = "Is he good to his people?", go = "good" } } },
        fan = { npc = { "*Quiet* I eat every day. I'm a fan of eating" }, emote = "look_away", finish = { afterMs = 3000 } },
        good = { npc = { "To the ones who kneel. Ask the ones who didn't. Oh wait" }, finish = { afterMs = 3000, mood = "cold" } },
      },
    },
    {
      id = "military_d60_ghost", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 3, once = false, cooldownHours = 24,
      prompt = "Are you still Army?",
      nodes = {
        start = { npc = { "*Quiet* there's no Army", "Army? Huh. I forgot that word for a while" }, next = "s2" },
        s2 = { npc = { "There's me. A rifle. A patch I can't bring myself to cut off" }, choices = {
          { text = "Why keep it?", go = "keep" },
          { text = "You could be part of something again", go = "part" },
          { text = "That's enough, maybe", go = "enough" } } },
        keep = { npc = { "Because one day somebody might ask what I was. I want to remember" }, emote = "sigh", finish = { afterMs = 3500 } },
        part = { npc = { "Been part of something. It fell apart. People do that" }, finish = { afterMs = 3000 } },
        enough = { npc = { "*Small smile* yeah. Maybe it is" }, emote = "smile", effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
      },
    },
    {
      id = "military_d60_hermit", who = { factions = { "alife_deserters", "alife_guard_remnants" } }, days = { 60, 9999 },
      stance = { "neutral", "careful" }, tab = "ask", weight = 2, once = false, cooldownHours = 48,
      prompt = "You live out here alone?",
      nodes = {
        start = { npc = { "Mostly", "Me and the crows. Crows don't ask questions. You do" }, next = "s2" },
        s2 = { npc = { "Last person I lived with was my squad. Last person I buried was my squad" }, choices = {
          { text = "I'm sorry", go = "sorry" },
          { text = "Want company sometimes?", go = "company" },
          { text = "Okay. I'll leave you be", go = "leave" } } },
        sorry = { npc = { "Don't be. It was a long time ago. Two months, ha. A long time" }, finish = { afterMs = 3000 } },
        company = { npc = { "..maybe. If you bring coffee. Nobody has coffee" }, emote = "smile", effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        leave = { npc = { "Thanks. Most don't" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d60_task_tribute", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "neutral", "careful" }, tab = "task", weight = 2, once = false, cooldownHours = 72,
      prompt = "How do I get on the Colonel's good side?",
      nodes = {
        start = { npc = { "Tribute. Food. The Colonel feeds sixty mouths", "Bring food. Lots of it. Then he remembers your name" }, choices = {
          { text = "Brought the tribute", go = "done", need = { taskDone = "fetch_item" } },
          { text = "How much?", go = "ask" },
          { text = "I don't do tribute", go = "no" } } },
        ask = { npc = { "Ten cans. And don't bring dented ones, he notices" }, choices = {
          { text = "I'll bring them", go = "yes", effect = { task = { id = "fetch_item", item = "Base.TinnedBeans", count = 10, reward = "ammo_small" } } },
          { text = "Ten? No", go = "no" } } },
        yes = { npc = { "Good. Loyal people eat. That's the deal" }, finish = { afterMs = 2500 } },
        done = { npc = { "*Counts, nods* the Colonel's pleased. Here's your due" }, choices = {
          { text = "Thanks", go = "paid", effect = { reward = "ammo_small", rep = 3, factionRep = 2 } },
          { text = "Ten cans is a fortune now. I want a real gun", effect = { negotiate = { skill = "charm", dc = 6, win = "win", lose = "lose" } } } } },
        paid = { npc = { "Your name's on the list. The road's open to you" }, finish = { afterMs = 3000 } },
        win = { npc = { "..you've got guts asking. He likes guts. Here, a forty-five" }, effect = { reward = "pistol_1911", rep = 2 }, finish = { afterMs = 3000 } },
        lose = { npc = { "You don't haggle with the Colonel. Take the box and be grateful" }, effect = { reward = "ammo_small" }, finish = { afterMs = 3000, mood = "cold" } },
        no = { npc = { "Then the road stays closed to you" }, finish = { afterMs = 2500, mood = "cold" } },
      },
    },
    {
      id = "military_d60_task_hunt", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "friendly", "neutral" }, tab = "task", weight = 2, once = false, cooldownHours = 24,
      prompt = "Still killing them?",
      nodes = {
        start = { npc = { "Every day. Want to help? There's a nest near the mark", "Somebody has to. Bunch of them by the mark. You in?" }, choices = {
          { text = "Nest's cleared", go = "done", need = { taskDone = "kill_zeds" } },
          { text = "I'm in", go = "yes", effect = { task = { id = "kill_zeds", count = 20, reward = "ammo_small" } } },
          { text = "No", go = "no" } } },
        yes = { npc = { "Go loud and you'll get the whole county. Go quiet" }, finish = { afterMs = 2500 } },
        done = { npc = { "Heh. You're better than half the soldiers I knew" }, choices = {
          { text = "I'll take that and the ammo", go = "paid", effect = { reward = "ammo_small", rep = 3 } },
          { text = "Better than your soldiers? Pay me like one", effect = { negotiate = { skill = "charm", dc = 5, win = "win", lose = "lose" } } } } },
        paid = { npc = { "Fair. Come back for more" }, finish = { afterMs = 2500 } },
        win = { npc = { "Ha, fine. My old sidearm. It's seen worse" }, effect = { reward = "pistol_m9", rep = 2 }, finish = { afterMs = 3000 } },
        lose = { npc = { "Soldiers got paid in boxes too" }, effect = { reward = "ammo_small" }, finish = { afterMs = 2500 } },
        no = { npc = { "Suit yourself" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d60_task_brother", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "friendly" }, tab = "task", weight = 2, once = false, cooldownHours = 72,
      prompt = "You're looking for someone, aren't you?",
      nodes = {
        start = { npc = { "My brother. He was at the cordon. I was at the bridge. We never found each other", "My brother. Same unit, different post. Two months of nothing" }, choices = {
          { text = "I found something of his", go = "done", need = { taskDone = "find_person" } },
          { text = "Where should I look?", go = "ask" },
          { text = "Two months.. you know what that means", go = "harsh" } } },
        harsh = { npc = { "I know what it means. I want to KNOW it. There's a difference" }, emote = "angry", choices = {
          { text = "Okay. Where?", go = "ask" },
          { text = "Sorry. I can't", go = "no" } } },
        ask = { npc = { "His post was by the mark. His tag, his lighter, silver, he never put it down. Anything" }, choices = {
          { text = "I'll go", go = "yes", effect = { task = { id = "find_person", reward = "ammo_small" } } },
          { text = "I can't", go = "no" } } },
        yes = { npc = { "Thank you. Whatever you find. Whatever" }, finish = { afterMs = 3000, mood = "warm" } },
        done = { npc = { "*Takes it, sits down on the ground*", "That's his. That's.. yeah" }, emote = "cry", next = "done2" },
        done2 = { npc = { "Thank you. I can stop looking now. Here, take this" }, choices = {
          { text = "I'm so sorry", go = "paid", effect = { reward = "ammo_small", rep = 6 } },
          { text = "That was dangerous ground. I need more", effect = { negotiate = { skill = "charm", dc = 6, win = "win", lose = "lose" } } } } },
        paid = { npc = { "Me too. Me too. Come back sometime, okay? I don't want to be alone tonight" }, finish = { afterMs = 3500, mood = "warm" } },
        win = { npc = { "*Hands over a pistol without looking* his spare. He'd want you to have it" }, effect = { reward = "pistol_1911", rep = 2 }, finish = { afterMs = 3500 } },
        lose = { npc = { "Not now. Please. Just take the box" }, effect = { reward = "ammo_small" }, finish = { afterMs = 3000, mood = "cold" } },
        no = { npc = { "Okay" }, emote = "look_away", finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d60_trade_guns", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "neutral", "friendly" }, tab = "trade", weight = 2, once = false, cooldownHours = 24,
      prompt = "You still have military gear to trade?",
      nodes = {
        start = { npc = { "Some. Not cheap", "What's left of it. What's it worth to you" }, choices = {
          { text = "Antibiotics for two boxes of rifle rounds", go = "rifle", need = { item = "Base.Antibiotics", count = 1 } },
          { text = "Ten cans for a forty-five and a box", go = "pistol", need = { item = "Base.TinnedBeans", count = 10 } },
          { text = "Just looking", go = "no" } } },
        rifle = { npc = { "Done. You know what you're doing" }, effect = { take = { item = "Base.Antibiotics", count = 1 }, give = { item = "Base.556Box", count = 2 } }, finish = { afterMs = 2500 } },
        pistol = { npc = { "Ten cans? ..yeah. Deal. Clean it, it's been in a ditch" }, effect = { take = { item = "Base.TinnedBeans", count = 10 }, give = { item = "Base.Pistol2", count = 1 } }, finish = { afterMs = 3000 } },
        no = { npc = { "Look fast" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d60_order_stand_down", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "careful", "hostile" }, tab = "order", weight = 1, once = false, cooldownHours = 12,
      prompt = "Stand down. You're not soldiers anymore",
      nodes = {
        start = { npc = { "Says who?", "Then what are we? Tell me. Go on" }, emote = "angry", choices = {
          { text = "You're men with guns, robbing people", go = "rob" },
          { text = "You're survivors. Like me. That's enough", go = "surv" },
          { text = "Forget it", go = "forget" } } },
        rob = { npc = { "And you're a civilian with a mouth. Walk. Before I forget I used to protect you people" }, effect = { rep = -3 }, finish = { afterMs = 3000, mood = "cold" } },
        surv = { npc = { "*Lowers the rifle slightly* ..survivors. Huh. Haven't heard it put like that" }, effect = { rep = 3 }, finish = { afterMs = 3000 } },
        forget = { npc = { "Good" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d60_cordon_rust", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "friendly", "neutral" }, tab = "info", weight = 2, once = false, cooldownHours = 24,
      prompt = "I walked past the old cordon. The wire's all rust",
      nodes = {
        start = { npc = { "Yeah?", "*Long breath*" }, next = "s2" },
        s2 = { npc = { "I stood on that wire for nineteen days. Funny it rusted faster than I did" }, choices = {
          { text = "Do you miss it?", go = "miss" },
          { text = "It did its job, for a while", go = "job" } } },
        miss = { npc = { "I miss knowing what I was supposed to do. Not the wire" }, emote = "look_away", finish = { afterMs = 3000 } },
        job = { npc = { "Did it? I never figured out who it was keeping safe" }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d60_how_it_ended", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "friendly" }, tab = "ask", weight = 2, once = false, cooldownHours = 48, minRep = 10,
      prompt = "How did it end? The cordon?",
      nodes = {
        start = { npc = { "Quietly", "Not with a bang. With a radio that stopped" }, next = "s2" },
        s2 = { npc = { "One morning the relief didn't come. Then the food. Then one night the dead came through" }, next = "s3" },
        s3 = { npc = { "And nobody shot. We just watched. Too tired. Then we walked" }, emote = "sigh", choices = {
          { text = "You did everything you could", go = "could" },
          { text = "Where'd you go?", go = "where" } } },
        could = { npc = { "Maybe. Maybe not. Thanks for saying it" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        where = { npc = { "Wherever the road went. Here, eventually" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d60_rotors", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "Ever hear rotors anymore?",
      nodes = {
        start = { npc = { "Once in a while. Way up", "Sometimes. Far off. Never close" }, next = "s2" },
        s2 = { npc = { "Somebody out there still has fuel and a pilot. Means somebody still has a plan" }, choices = {
          { text = "Does that give you hope?", go = "hope" },
          { text = "Or they're just looting from the air", go = "loot" } } },
        hope = { npc = { "Hope's a strong word. It gives me something to look at" }, finish = { afterMs = 3000 } },
        loot = { npc = { "*Snorts* yeah. Probably that" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d60_outpost", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 48,
      prompt = "Anyone left who's still decent?",
      nodes = {
        start = { npc = { "Some. There's a group at {outpost}. Ex-Guard. They still share", "A few. The ones at {outpost} took in kids. That says enough" }, choices = {
          { text = "Mark it for me", go = "mark" },
          { text = "Why don't you go there?", go = "why" } } },
        mark = { npc = { "Done. Tell them the ghost sent you. They'll laugh. That's the password" }, effect = { contact = "outpost", rep = 1 }, finish = { afterMs = 3000, mood = "warm" } },
        why = { npc = { "I don't play well with walls anymore" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d60_vet_old", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 2, once = false, cooldownHours = 72,
      prompt = "I was a soldier too. Before all this",
      nodes = {
        start = { npc = { "Before. Everything's before now", "Yeah? Doesn't count for much anymore" }, choices = {
          { text = "Old habits. I still check corners", go = "real", need = { profession = "veteran" } },
          { text = "It counts to me", go = "counts" } } },
        real = { npc = { "*Looks at your stance* ..yeah, you do. Real one" }, next = "real2" },
        real2 = { npc = { "Sit. Nobody talks the same language anymore. It's nice to hear it" }, effect = { rep = 4, memory = "military_vet_known" }, finish = { afterMs = 3000, mood = "warm" } },
        counts = { npc = { "Good for you. Keep it" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d60_surrender", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "hostile", "careful" }, tab = "order", weight = 2, once = false, cooldownHours = 4,
      prompt = "Hands up! Drop the rifle!",
      nodes = {
        start = { npc = { "*Stares* you think I'm scared of dying?", "Go ahead. I've been dead for weeks" }, choices = {
          { text = "I don't want to kill you. Put it down", go = "soft", need = { armed = true } },
          { text = "Last chance. Drop it", go = "hard", need = { armed = true } },
          { text = "Okay. I'll back off", go = "back" } } },
        soft = { npc = { "..why not? Everybody else does" }, choices = {
          { text = "Because I'm tired of it too", go = "tired" },
          { text = "Drop it, now", go = "hard" } } },
        tired = { npc = { "*Rifle drops* ..yeah. Yeah. Me too" }, emote = "cry", effect = { surrender = true, rep = 2 }, finish = { afterMs = 3500 } },
        hard = { npc = { "*Lowers it slowly* fine. Fine. Do what you came to do" }, effect = { surrender = true, rep = -3 }, finish = { afterMs = 3000, mood = "cold" } },
        back = { npc = { "Smart" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d60_task_medicine", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "friendly", "neutral" }, tab = "task", weight = 2, once = false, cooldownHours = 72,
      prompt = "You're limping bad",
      nodes = {
        start = { npc = { "Old wound. Opened again. Infected, I think", "It's nothing. It's.. it's getting hot. That's bad, right?" }, choices = {
          { text = "Found you something", go = "done", need = { taskDone = "medicine" } },
          { text = "I'll find you medicine", go = "yes", effect = { task = { id = "medicine", reward = "ammo_small" } } },
          { text = "Let me see it", go = "see" } } },
        see = { npc = { "*Rolls up the trouser* ..don't make that face" }, choices = {
          { text = "I'll get meds. Stay put", go = "yes", effect = { task = { id = "medicine", reward = "ammo_small" } } },
          { text = "I can't help with that", go = "no" } } },
        yes = { npc = { "Okay. I'll be here. Not like I'm running anywhere" }, finish = { afterMs = 3000 } },
        done = { npc = { "You came back. People don't come back" }, emote = "smile", choices = {
          { text = "Course I did", go = "paid", effect = { reward = "ammo_small", rep = 6 } },
          { text = "Meds are rare now. What else you got?", effect = { negotiate = { skill = "charm", dc = 5, win = "win", lose = "lose" } } } } },
        paid = { npc = { "Owe you my leg. Maybe my life. I'll remember" }, finish = { afterMs = 3000, mood = "warm" } },
        win = { npc = { "Take my pistol. I can't run anyway, you can" }, effect = { reward = "pistol_m9", rep = 3 }, finish = { afterMs = 3000 } },
        lose = { npc = { "I'm a cripple with a box of rounds. Take the box" }, effect = { reward = "ammo_small" }, finish = { afterMs = 3000 } },
        no = { npc = { "Yeah" }, emote = "sigh", finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d60_flag_patch", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 1, once = false, cooldownHours = 48,
      prompt = "Why keep the flag patch on?",
      nodes = {
        start = { npc = { "Habit", "*Touches it* this?" }, next = "s2" },
        s2 = { npc = { "Some days it gets me shot. Some days, fed. Most days it reminds me I swore something" }, choices = {
          { text = "What did you swear?", go = "swear" },
          { text = "Doesn't mean anything now", go = "nothing" } } },
        swear = { npc = { "To protect people. I've been bad at it. I'm still trying" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        nothing = { npc = { "Means something to me. That's all it ever had to do" }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d60_real_name", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "friendly" }, tab = "ask", weight = 1, once = false, cooldownHours = 72, minRep = 15,
      prompt = "What's your name? Your real one",
      nodes = {
        start = { npc = { "Nobody's asked in weeks", "*Surprised* ..huh" }, next = "s2" },
        s2 = { npc = { "{name}. Was a callsign before that, was a kid's name before that. {name}'s fine" }, choices = {
          { text = "Nice to meet you, {name}", go = "nice" },
          { text = "What was the callsign?", go = "call" } } },
        nice = { npc = { "*Smiles* yeah. Nice to meet you too, {playerName}" }, emote = "smile", effect = { rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        call = { npc = { "Doesn't matter. Everyone who used it is gone" }, emote = "look_away", finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d60_sf_ghosts", who = { factions = { "alife_sf_detachment", "alife_delta_detachment" } }, days = { 60, 9999 },
      stance = { "careful", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 48,
      prompt = "People say you're ghosts",
      nodes = {
        start = { npc = { "People say a lot", "Good. Let them" }, next = "s2" },
        s2 = { npc = { "Being a ghost keeps the raiders scared and the warlords polite" }, choices = {
          { text = "Are you scared of anything?", go = "scared" },
          { text = "So it's an act?", go = "act" } } },
        scared = { npc = { "*Pause* running out of reasons to keep going. That one" }, emote = "look_away", finish = { afterMs = 3000 } },
        act = { npc = { "Everything's an act now. Ours just works better" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d60_militia_lords", who = { factions = { "alife_road_militia" } }, days = { 60, 9999 },
      stance = { "neutral", "careful" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "The road's yours now, huh?",
      nodes = {
        start = { npc = { "Every mile we bled for", "Ours. We earned it" }, next = "s2" },
        s2 = { npc = { "Farmers eat because we patrol. We eat because they farm. Simple" }, choices = {
          { text = "And if a farmer says no?", go = "no" },
          { text = "Sounds like it works", go = "works" } } },
        no = { npc = { "*Shifts the rifle* nobody says no. Nobody's needed to" }, finish = { afterMs = 3000, mood = "cold" } },
        works = { npc = { "It does. Don't break it" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d60_raid_report", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "friendly", "neutral" }, tab = "info", weight = 2, once = false, cooldownHours = 24,
      prompt = "Raiders are gathering near {town}",
      nodes = {
        start = { npc = { "How many trucks?", "Gathering means a raid. Where?" }, choices = {
          { text = "Three trucks, lots of guns", go = "trucks" },
          { text = "Don't know, I didn't stick around", go = "dunno" } } },
        trucks = { npc = { "Three trucks.. that's a real raid. Thanks. We'll be ready. Or we'll be gone" }, effect = { rep = 3, factionRep = 1 }, finish = { afterMs = 3000 } },
        dunno = { npc = { "Smart. Thanks for the heads up" }, effect = { rep = 1 }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d60_deliver", who = { blocs = { "military" } }, days = { 60, 9999 },
      stance = { "friendly", "neutral" }, tab = "task", weight = 2, once = false, cooldownHours = 72,
      prompt = "Anything you need carried?",
      nodes = {
        start = { npc = { "Yeah. Ammo to the folks at {outpost}. They're short and I can't walk that far anymore", "Take this box to {outpost}. They need it more than me" }, choices = {
          { text = "Delivered", go = "done", need = { taskDone = "deliver" } },
          { text = "I'll take it", go = "yes", effect = { task = { id = "deliver", reward = "food_small" }, contact = "outpost" } },
          { text = "Why give it away?", go = "why" } } },
        why = { npc = { "Because one day they'll give it back. That's how this works now. Or it should" }, choices = {
          { text = "Okay, I'll take it", go = "yes", effect = { task = { id = "deliver", reward = "food_small" }, contact = "outpost" } },
          { text = "Not me", go = "no" } } },
        yes = { npc = { "Don't open it. Don't keep it. I'll know" }, finish = { afterMs = 2500 } },
        done = { npc = { "They got it? Good. Good people" }, choices = {
          { text = "They said thanks", go = "paid", effect = { reward = "food_small", rep = 4 } },
          { text = "Long walk. Little more?", effect = { negotiate = { skill = "charm", dc = 4, win = "win", lose = "lose" } } } } },
        paid = { npc = { "*Smiles* good. Here, eat" }, finish = { afterMs = 2500, mood = "warm" } },
        win = { npc = { "Fine, fine. A box for you too" }, effect = { reward = "ammo_small", rep = 2 }, finish = { afterMs = 2500 } },
        lose = { npc = { "It's food. Food's plenty" }, effect = { reward = "food_small" }, finish = { afterMs = 2500 } },
        no = { npc = { "Okay" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_any_checkpoint_hands", who = { blocs = { "military" } }, days = nil,
      stance = { "careful" }, tab = "ask", weight = 4, once = false, cooldownHours = 2,
      prompt = "Don't shoot! I'm friendly",
      nodes = {
        start = { npc = { "Hands where I can see them!", "Stop! Hands! Show me your HANDS" }, choices = {
          { text = "They're up. Look. Empty", go = "empty", need = { unarmed = true } },
          { text = "Okay, okay, slinging my weapon", go = "sling", need = { armed = true } },
          { text = "I'm with nobody. Just me", go = "alone" },
          { text = "You first", go = "you" } } },
        empty = { npc = { "Keep them there. Now walk. Slow. Stop at the car" }, next = "test" },
        sling = { npc = { "Slow.. slower. Okay. Hands away from it. Walk to the car" }, next = "test" },
        alone = { npc = { "Everybody's alone till their friends open up from the trees", "Then you won't mind if my guy checks the tree line" }, next = "test" },
        test = { npc = { "Question. What day is it?", "Where'd you sleep last night?" }, choices = {
          { text = "Day {day}. I think", go = "pass" },
          { text = "A house near {town}. Alone, with the door nailed", go = "pass" },
          { text = "Why does that matter?", go = "matter" } } },
        pass = { npc = { "*Lowers the rifle an inch* okay. You talk like a person, not a trap. Good" }, effect = { rep = 2 }, choices = {
          { text = "Can I come closer now?", go = "closer" },
          { text = "Thanks. I'll keep moving", go = "bye" } } },
        matter = { npc = { "Because people who rehearse answers are the ones who shoot. Answer it" }, choices = {
          { text = "Day {day}. Okay? Day {day}", go = "pass" },
          { text = "Forget this, I'm leaving", go = "bye" } } },
        closer = { npc = { "Couple more steps. That's good. That's close enough to talk, not to touch" }, finish = { afterMs = 3000 } },
        you = { npc = { "You're standing in front of four rifles. You don't get to say 'you first'" }, choices = {
          { text = "Okay. Hands up", go = "empty", need = { unarmed = true } },
          { text = "Fine. Slinging it", go = "sling", need = { armed = true } },
          { text = "I'm leaving", go = "bye" } } },
        bye = { npc = { "Walk backwards. Don't turn your back on the line till you're past the bend" }, finish = { afterMs = 3000, mood = "cold" } },
      },
    },
    {
      id = "military_any_checkpoint_armed", who = { blocs = { "military" } }, days = nil,
      stance = { "careful", "hostile" }, tab = "order", weight = 3, once = false, cooldownHours = 2,
      prompt = "I'm not putting my gun down",
      nodes = {
        start = { npc = { "Then this conversation's over", "Then you don't get closer. Simple" }, choices = {
          { text = "I'll keep it pointed at the ground", go = "ground", need = { armed = true } },
          { text = "Your people put theirs down first", go = "first" },
          { text = "Fine. It's down", go = "down" } } },
        ground = { npc = { "Ground. Finger off the trigger. I'm watching that finger" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
        first = { npc = { "*Laughs, no humor* we're the ones holding the road. Not happening" }, choices = {
          { text = "Okay. Muzzle down", go = "ground", need = { armed = true } },
          { text = "Then I'm out", go = "out" } } },
        down = { npc = { "Thank you. Now we can be people" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        out = { npc = { "Backwards. Slowly. Don't make anyone nervous" }, finish = { afterMs = 2500, mood = "cold" } },
      },
    },
    {
      id = "military_any_player_surrender", who = { blocs = { "military" } }, days = nil,
      stance = { "hostile", "careful" }, tab = "ask", weight = 3, once = false, cooldownHours = 2,
      prompt = "I give up! Don't shoot!",
      nodes = {
        start = { npc = { "On your knees! Hands on your head!", "Down! DOWN! Fingers laced!" }, choices = {
          { text = "Okay, I'm down, I'm down", go = "down" },
          { text = "Please, I've got nothing worth taking", go = "nothing" },
          { text = "I'm not kneeling", go = "no" } } },
        down = { npc = { "*Pats you down roughly* ..okay. You're nothing. Get up. Get out of here" }, next = "down2" },
        down2 = { npc = { "And don't come back this way. Next guy won't be in a good mood" }, finish = { afterMs = 3000, mood = "cold" } },
        nothing = { npc = { "Everybody's got something. Fine. Keep your rags. Go" }, finish = { afterMs = 3000, mood = "cold" } },
        no = { npc = { "Then stand there like an idiot and walk backwards. Now" }, effect = { rep = -2 }, finish = { afterMs = 3000, mood = "cold" } },
      },
    },
    {
      id = "military_any_sf_no_surrender", who = { factions = { "alife_sf_detachment", "alife_delta_detachment" } }, days = nil,
      stance = { "careful", "hostile" }, tab = "order", weight = 2, once = false, cooldownHours = 4,
      prompt = "Drop it! You're surrounded!",
      nodes = {
        start = { npc = { "No. I'm not", "*Doesn't move at all* count again" }, choices = {
          { text = "I mean it. Drop it", go = "mean", need = { armed = true } },
          { text = "..okay, bluff. Let's both walk", go = "walk" } } },
        mean = { npc = { "You've got a shaking muzzle and no cover. I've got a man on your left. Walk away" }, choices = {
          { text = "I'm walking", go = "walk" },
          { text = "Not a chance", go = "fight" } } },
        walk = { npc = { "Good call. Don't make it twice" }, effect = { rep = -1 }, finish = { afterMs = 2500, mood = "cold" } },
        fight = { npc = { "Your call" }, effect = { hostile = true, rep = -10 }, finish = { afterMs = 1500, mood = "hostile" } },
      },
    },
    {
      id = "military_any_raid_aftermath", who = { blocs = { "military" } }, days = { 7, 9999 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "Were you hit in the raid?",
      nodes = {
        start = { npc = { "Hit? We got gutted", "*Wipes hands on a rag, it doesn't help*" }, next = "s2" },
        s2 = { npc = { "They came at night. Two trucks, maybe more. We held the wall, lost the storehouse" }, choices = {
          { text = "Anyone hurt?", go = "hurt" },
          { text = "Need help rebuilding?", go = "help" },
          { text = "Who were they?", go = "who" } } },
        hurt = { npc = { "Three. One won't see morning. Don't ask me his name, I can't say it right now" }, emote = "look_away", finish = { afterMs = 3500 } },
        help = { npc = { "Bring nails, food, bandages. Anything. You'll be remembered" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        who = { npc = { "Didn't stop to introduce themselves. Painted trucks, loud music, laughing. Laughing" }, emote = "angry", finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_any_raid_warning", who = { blocs = { "military" } }, days = { 7, 9999 },
      stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 2, once = false, cooldownHours = 12,
      prompt = "Raiders are coming for your post",
      nodes = {
        start = { npc = { "What? How do you know?", "Say that again. Slower" }, emote = "scared", choices = {
          { text = "Heard them talking on the road. Tonight", go = "tonight" },
          { text = "They've been watching you for days", go = "watch" },
          { text = "Just a feeling", go = "feeling" } } },
        tonight = { npc = { "*Shouts over shoulder* double the wall, everybody up! ..thank you. If we live, we owe you" }, effect = { rep = 4, factionRep = 2, memory = "military_warned_raid" }, finish = { afterMs = 3000 } },
        watch = { npc = { "I knew it. I KNEW those were scopes. Thanks" }, effect = { rep = 3, factionRep = 1 }, finish = { afterMs = 3000 } },
        feeling = { npc = { "Feelings don't stop trucks, friend" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_any_heli_blackhawk", who = { blocs = { "military" } }, days = { 7, 9999 },
      stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "That Black Hawk flying around. Whose is it?",
      nodes = {
        start = { npc = { "Not ours", "*Squints at the sky* not anybody's I know" }, next = "s2" },
        s2 = { npc = { "Ours stopped flying when the fuel stopped. Somebody out there still has both" }, choices = {
          { text = "Should I signal it?", go = "signal" },
          { text = "Could it be rescue?", go = "rescue" },
          { text = "Could it be hostile?", go = "hostile" } } },
        signal = { npc = { "And tell everybody with a rifle where you are? Your call. I wouldn't" }, finish = { afterMs = 3000 } },
        rescue = { npc = { "For somebody. Maybe. Never for the ones who want it most" }, emote = "sigh", finish = { afterMs = 3000 } },
        hostile = { npc = { "If it's hovering over you, it's hostile. Get under a roof" }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_any_heli_signal", who = { blocs = { "military" } }, days = nil,
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "How do I get a helicopter's attention?",
      nodes = {
        start = { npc = { "Roof. Smoke. Something bright. And pray", "Get high, get visible, get lucky" }, next = "s2" },
        s2 = { npc = { "But the dead hear rotors from miles. They'll come for the noise, every one of them" }, choices = {
          { text = "So it's a bad idea", go = "bad" },
          { text = "Worth the risk", go = "risk" } } },
        bad = { npc = { "It's a coin flip. One side's rescue, other side's a roof surrounded by teeth" }, finish = { afterMs = 3000 } },
        risk = { npc = { "Then pick a roof with a ladder you can kick away. Trust me" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_any_open_channel", who = { blocs = { "military" } }, days = { 14, 9999 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 1, once = false, cooldownHours = 48, minRep = 10,
      prompt = "Someone on the radio is looking for a survivor. Is it real?",
      nodes = {
        start = { npc = { "The open channel? You heard it too?", "*Goes very still* the military one?" }, next = "s2" },
        s2 = { npc = { "Could be real. Could be bait. Everybody with a radio hears that band" }, choices = {
          { text = "What would you do?", go = "you" },
          { text = "Why would anyone fake it?", go = "fake" },
          { text = "They asked for a name", go = "name" } } },
        you = { npc = { "Me? I'd go. And I'd hate myself for hoping. Save first, if you get what I mean" }, finish = { afterMs = 3500 } },
        fake = { npc = { "To find out who's alive and where. Raiders love a rescue story" }, finish = { afterMs = 3000 } },
        name = { npc = { "Then they want someone specific. If it's you, it's you. If not, watch what you say" }, finish = { afterMs = 3500 } },
      },
    },
    {
      id = "military_any_juggernaut_seen", who = { blocs = { "military" } }, days = { 7, 9999 },
      stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 2, once = false, cooldownHours = 24,
      prompt = "There's a guy in heavy armor out there. Bullets don't stop him",
      nodes = {
        start = { npc = { "Juggernaut. Shit", "Big plates, helmet, walks like a truck? Yeah. Juggernaut" }, emote = "scared", next = "s2" },
        s2 = { npc = { "We lost two guys trying to drop one. Rounds just spark off him" }, choices = {
          { text = "How do you stop one?", go = "stop" },
          { text = "Who is he with?", go = "who" },
          { text = "He's heading your way", go = "way" } } },
        stop = { npc = { "Don't. Go around. If you have to.. legs, joints, and a lot of ammo. Or a car" }, finish = { afterMs = 3500 } },
        who = { npc = { "Whoever's paying in food that week" }, finish = { afterMs = 2500 } },
        way = { npc = { "*Grabs the radio* everybody pull back from the gate! Thanks, friend. Get gone" }, effect = { rep = 3, factionRep = 1 }, finish = { afterMs = 3000, mood = "scared" } },
      },
    },
    {
      id = "military_any_juggernaut_ask", who = { blocs = { "military" } }, days = { 7, 9999 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 1, once = false, cooldownHours = 48,
      prompt = "Ever fought one of the armored ones?",
      nodes = {
        start = { npc = { "Once", "*Rubs the scar on his arm* once was enough" }, next = "s2" },
        s2 = { npc = { "Emptied two mags into him. He kept walking. Like the dead, but smarter. And angrier" }, choices = {
          { text = "How'd you survive?", go = "survive" },
          { text = "Is there a trick?", go = "trick" } } },
        survive = { npc = { "Ran. Not proud. Alive" }, finish = { afterMs = 2500 } },
        trick = { npc = { "Make him run. That armor's heavy. Tired men miss, and tired men fall" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_any_vet_salute", who = { blocs = { "military" } }, days = nil,
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "Morning, specialist",
      nodes = {
        start = { npc = { "*Snaps a salute out of reflex* ..oh. Ha. Morning, sergeant", "Hey, it's the vet. Morning" }, choices = {
          { text = "At ease. How's the line?", go = "line", need = { flag = "military_vet_known" } },
          { text = "Don't salute me, I'm a civilian", go = "civ" } } },
        line = { npc = { "Holding. Better since you pointed out that gap. Guys still talk about it" }, effect = { rep = 1 }, finish = { afterMs = 3000, mood = "warm" } },
        civ = { npc = { "Uh huh. You walk like a sergeant. Can't unsee it" }, emote = "smile", finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_any_mos_test", who = { blocs = { "military" } }, days = nil,
      stance = { "neutral", "careful" }, tab = "ask", weight = 2, once = false, cooldownHours = 48,
      prompt = "I'm ex-military, I can be trusted",
      nodes = {
        start = { npc = { "Yeah? What's the first thing you do when you take a new position?", "Quick question then. What do you call it when you check your gear before moving?" }, choices = {
          { text = "Security first. Then I check my gear", go = "right", need = { profession = "veteran" } },
          { text = "Uh.. set up camp?", go = "wrong" },
          { text = "I don't do quizzes", go = "quiz" } } },
        right = { npc = { "*Nods slowly* yeah. You're real. Good to meet you" }, effect = { rep = 4, memory = "military_vet_known" }, finish = { afterMs = 3000, mood = "warm" } },
        wrong = { npc = { "*Laughs* set up camp. Okay, scout. Nice try" }, emote = "laugh", effect = { rep = -1 }, finish = { afterMs = 2500 } },
        quiz = { npc = { "Then I don't do trust" }, finish = { afterMs = 2500, mood = "cold" } },
      },
    },
    {
      id = "military_any_firefighter_player", who = { blocs = { "military" } }, days = nil,
      stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, once = false, cooldownHours = 72,
      prompt = "I'm a firefighter. If you need hands, I've got them",
      nodes = {
        start = { npc = { "Fire crew? Seriously?", "Huh. You don't see many of you anymore" }, choices = {
          { text = "Station's gone. I'm still here", go = "real", need = { profession = "firefighter" } },
          { text = "Well, close enough", go = "close" } } },
        real = { npc = { "We had a fire in the barracks last week, burned half our blankets. Could've used you" }, next = "real2" },
        real2 = { npc = { "Come by anytime. Anybody who runs toward trouble is welcome at our fire. Ha, fire" }, emote = "smile", effect = { rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        close = { npc = { "Close enough doesn't put fires out" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_any_water", who = { blocs = { "military" } }, days = nil,
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 12,
      prompt = "Got any water?",
      nodes = {
        start = { npc = { "Canteen's half full", "Water's the one thing we've still got. Barely" }, next = "s2" },
        s2 = { npc = { "Here. Drink. Don't take the canteen, it's my only one" }, choices = {
          { text = "Thank you. Seriously", go = "thanks" },
          { text = "Where do you get it?", go = "where" } } },
        thanks = { npc = { "It's water. Don't make it weird. ..you're welcome" }, emote = "smile", effect = { rep = 1 }, finish = { afterMs = 2500, mood = "warm" } },
        where = { npc = { "Rain barrels. Boil it twice. Never trust a river now, the dead float in them" }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_any_bandage", who = { blocs = { "military" } }, days = nil,
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "I'm hurt. Got a bandage?",
      nodes = {
        start = { npc = { "Hurt how? Show me", "Bitten? Don't lie to me" }, choices = {
          { text = "Cut myself on glass. Look", go = "glass" },
          { text = "It's.. I don't know what it is", go = "dunno" } } },
        glass = { npc = { "*Checks it* yeah, that's glass. Here, wrap it tight, keep it dry" }, effect = { give = { item = "Base.Bandage", count = 2 }, rep = 1 }, finish = { afterMs = 3000, mood = "warm" } },
        dunno = { npc = { "*Steps back* then I don't know either. Here, one, and please go" }, emote = "scared", effect = { give = { item = "Base.Bandage", count = 1 } }, finish = { afterMs = 3000, mood = "scared" } },
      },
    },
    {
      id = "military_any_food_kid", who = { blocs = { "military" } }, days = nil,
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 48,
      prompt = "There's a kid with my group. Anything to eat?",
      nodes = {
        start = { npc = { "A kid?", "*Face changes* how old?" }, next = "s2" },
        s2 = { npc = { "..here. Two cans. For the kid. If I find out it's for you, I'll be real disappointed" }, effect = { give = { item = "Base.TinnedBeans", count = 2 } }, choices = {
          { text = "It's for the kid. I promise", go = "promise" },
          { text = "You have kids?", go = "kids" } } },
        promise = { npc = { "Good. Keep them alive. That's the whole job now" }, effect = { rep = 1 }, finish = { afterMs = 3000, mood = "warm" } },
        kids = { npc = { "Had. Have. I don't know which word to use" }, emote = "look_away", finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_any_contact_self", who = { blocs = { "military" } }, days = nil,
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 48, minRep = 5,
      prompt = "How do I find you again?",
      nodes = {
        start = { npc = { "You want to?", "Huh. Most people want to get away from us" }, choices = {
          { text = "Yeah. You're alright", go = "yes" },
          { text = "In case I need help", go = "help" } } },
        yes = { npc = { "*Smiles* okay. Here's where I patrol. Shout before you come close" }, emote = "smile", effect = { contact = "self", rep = 1 }, finish = { afterMs = 3000, mood = "warm" } },
        help = { npc = { "Fair. Here. No promises we'll come running, but we'll listen" }, effect = { contact = "self" }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_any_camp", who = { blocs = { "military" } }, days = { 7, 9999 },
      stance = { "friendly" }, tab = "ask", weight = 2, once = false, cooldownHours = 72, minRep = 20,
      prompt = "Where's your camp?",
      nodes = {
        start = { npc = { "That's a big ask", "*Studies you for a while*" }, next = "s2" },
        s2 = { npc = { "You've been straight with us. Okay. Bring anyone, ANYONE, and we move. You'd never find us" }, choices = {
          { text = "Just me. Always", go = "mark" },
          { text = "Keep it. I don't need to know", go = "keep" } } },
        mark = { npc = { "Marked. Knock twice on the gate, wait, knock once. That's us" }, effect = { contact = "home", rep = 2 }, finish = { afterMs = 3500, mood = "warm" } },
        keep = { npc = { "..that's actually the most trustworthy thing anyone's said to me" }, effect = { rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
      },
    },
    {
      id = "military_any_order_follow", who = { blocs = { "military" } }, days = nil,
      stance = { "friendly", "neutral" }, tab = "order", weight = 1, once = false, cooldownHours = 48,
      prompt = "Come with me. I could use a soldier",
      nodes = {
        start = { npc = { "I've got a post", "Can't. I've got people counting on me here" }, choices = {
          { text = "Your post is a dead end", go = "dead" },
          { text = "Fair. Just asking", go = "fair" } } },
        dead = { npc = { "It's MY dead end. Those guys behind me are all I've got" }, emote = "angry", finish = { afterMs = 3000 } },
        fair = { npc = { "Ask again in a month. If I'm still here, maybe the answer's different" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_any_order_leave_base", who = { blocs = { "military" } }, days = nil,
      stance = { "neutral", "careful", "friendly" }, tab = "order", weight = 1, once = false, cooldownHours = 6,
      prompt = "You're on my property. Leave",
      nodes = {
        start = { npc = { "Your property?", "Didn't see a sign" }, choices = {
          { text = "My house, my fence. Out", go = "out" },
          { text = "Unless you're here to trade", go = "trade" } } },
        out = { npc = { "*Raises hands* okay. Okay. Just passing through. Leaving" }, effect = { rep = -1 }, finish = { afterMs = 2500 } },
        trade = { npc = { "Maybe. Later. I'll knock next time, promise" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_any_info_pack", who = { blocs = { "military" } }, days = nil,
      stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 2, once = false, cooldownHours = 12,
      prompt = "There's a pack of them in the trees behind you",
      nodes = {
        start = { npc = { "*Spins around* where?!", "Behind? How many?" }, emote = "scared", choices = {
          { text = "Ten, maybe more. Coming slow", go = "ten" },
          { text = "Just kidding", go = "joke" } } },
        ten = { npc = { "Thanks. Okay. Fall back to the truck, quiet. You too, come on" }, effect = { rep = 2 }, finish = { afterMs = 2500, mood = "scared" } },
        joke = { npc = { "Jesus Christ, man. Not funny. NOT funny" }, emote = "angry", effect = { rep = -3 }, finish = { afterMs = 2500, mood = "cold" } },
      },
    },
    {
      id = "military_any_trade_generic", who = { blocs = { "military" } }, days = nil,
      stance = { "friendly", "neutral" }, tab = "trade", weight = 2, once = false, cooldownHours = 12,
      prompt = "What are you buying?",
      nodes = {
        start = { npc = { "Matches, bandages, food. What's in the bag?", "Depends. Show me" }, choices = {
          { text = "Two boxes of matches for a can", go = "matches", need = { item = "Base.Matches", count = 2 } },
          { text = "Duct tape for a box of shells", go = "tape", need = { item = "Base.DuctTape", count = 1 } },
          { text = "Never mind", go = "no" } } },
        matches = { npc = { "Fire. Yes. Done" }, effect = { take = { item = "Base.Matches", count = 2 }, give = { item = "Base.TinnedBeans", count = 1 } }, finish = { afterMs = 2500 } },
        tape = { npc = { "Duct tape fixes everything. Except this. Deal" }, effect = { take = { item = "Base.DuctTape", count = 1 }, give = { item = "Base.ShotgunShellsBox", count = 1 } }, finish = { afterMs = 2500 } },
        no = { npc = { "Okay" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_any_remember_me", who = { blocs = { "military" } }, days = nil,
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 48,
      prompt = "Remember me?",
      nodes = {
        start = { npc = { "Should I?", "*Squints*" }, choices = {
          { text = "I found your fire team", go = "team", need = { flag = "military_lost_team" } },
          { text = "I warned you about the raid", go = "raid", need = { flag = "military_warned_raid" } },
          { text = "I brought food for your squad", go = "food", need = { flag = "military_fed_squad" } },
          { text = "No. Never mind", go = "no" } } },
        team = { npc = { "..yeah. Yeah, I remember. Thank you. I still have the tag" }, emote = "sigh", effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        raid = { npc = { "Oh, it's YOU. You saved the wall that night. Hey, sit, eat with us" }, emote = "smile", effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        food = { npc = { "The food guy! Hey, everybody, it's the food guy!" }, emote = "laugh", effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        no = { npc = { "Then nope" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_any_task_crash_tags", who = { blocs = { "military" } }, days = { 7, 9999 },
      stance = { "friendly", "neutral" }, tab = "task", weight = 2, once = false, cooldownHours = 72,
      prompt = "You've been staring at the smoke all day",
      nodes = {
        start = { npc = { "Chopper went down past the trees. Crew might've been ours", "That smoke's a crash. Could be people I trained with" }, choices = {
          { text = "Got the tags. I'm sorry", go = "done", need = { taskDone = "find_person" } },
          { text = "I'll go look", go = "yes", effect = { task = { id = "find_person", reward = "ammo_small" } } },
          { text = "It's crawling with the dead by now", go = "dead" } } },
        dead = { npc = { "I know. That's why I'm asking someone faster than me" }, choices = {
          { text = "Okay. I'll go", go = "yes", effect = { task = { id = "find_person", reward = "ammo_small" } } },
          { text = "No", go = "no" } } },
        yes = { npc = { "Tags. Anything with a name. And whatever's in the crates, that's yours" }, finish = { afterMs = 3000 } },
        done = { npc = { "*Reads the names, lips moving*", "..I knew this one" }, emote = "sigh", next = "done2" },
        done2 = { npc = { "Thank you. Here" }, choices = {
          { text = "Rest easy, all of them", go = "paid", effect = { reward = "ammo_small", rep = 5 } },
          { text = "It was a nightmare out there. I want more", effect = { negotiate = { skill = "charm", dc = 5, win = "win", lose = "lose" } } } } },
        paid = { npc = { "Yeah. Rest easy" }, finish = { afterMs = 3000, mood = "warm" } },
        win = { npc = { "You did go through hell for them. Take this. M9, it was mine" }, effect = { reward = "pistol_m9", rep = 2 }, finish = { afterMs = 3000 } },
        lose = { npc = { "You got the crates. Don't push it" }, effect = { reward = "ammo_small" }, finish = { afterMs = 2500, mood = "cold" } },
        no = { npc = { "Okay" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_any_where_from", who = { blocs = { "military" } }, days = nil,
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 48,
      prompt = "Where are you from, originally?",
      nodes = {
        start = { npc = { "Grew up near {nearTown}. Small house, big yard", "Near {nearTown}. Funny, I'm closer to home now than I was in basic" }, choices = {
          { text = "You ever go back?", go = "back" },
          { text = "Nice. What was it like?", go = "like" } } },
        back = { npc = { "Drove past once. Didn't stop. Didn't want to see who was in the yard" }, emote = "look_away", finish = { afterMs = 3000 } },
        like = { npc = { "Boring. God, I'd give anything for boring" }, emote = "smile", effect = { rep = 1 }, finish = { afterMs = 2500, mood = "warm" } },
      },
    },
    {
      id = "military_any_why_not_shoot", who = { blocs = { "military" } }, days = nil,
      stance = { "careful", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "Why didn't you just shoot me?",
      nodes = {
        start = { npc = { "Because you didn't run at me", "Wanted to know if you were a person first" }, next = "s2" },
        s2 = { npc = { "Every bullet I fire at a living person I keep. Up here. I don't have room for many more" }, choices = {
          { text = "Thank you", go = "thanks" },
          { text = "Most people out here don't think like that", go = "most" } } },
        thanks = { npc = { "Don't thank me. Just don't make me regret it" }, effect = { rep = 2 }, finish = { afterMs = 3000 } },
        most = { npc = { "I know. That's why I'm careful. Now you know why the rifle's still up" }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_any_bitten_confess", who = { blocs = { "military" } }, days = nil,
      stance = { "friendly" }, tab = "ask", weight = 1, once = false, cooldownHours = 72, minRep = 10,
      prompt = "I think I got bit",
      nodes = {
        start = { npc = { "*Freezes* ..where?", "What? Show me. Don't move fast" }, emote = "scared", next = "s2" },
        s2 = { npc = { "Okay. Okay. You told me. That means something. Most people hide it" }, choices = {
          { text = "What do I do?", go = "do_what" },
          { text = "Will you.. if it comes to that?", go = "mercy" } } },
        do_what = { npc = { "Stay off the wall. Drink water. Wait. Still you in a few days? You're lucky. Some are" }, finish = { afterMs = 3500, mood = "scared" } },
        mercy = { npc = { "*Long silence* ..if you ask me to. Yeah. I'd make it quick. I'm sorry" }, emote = "cry", effect = { rep = 3 }, finish = { afterMs = 4000, mood = "scared" } },
      },
    },
    {
      id = "military_any_funny", who = { blocs = { "military" } }, days = nil,
      stance = { "friendly" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "Tell me something funny. Please",
      nodes = {
        start = { npc = { "Funny? Ha.. okay", "*Thinks hard*" }, next = "s2" },
        s2 = { npc = { "Our cook saluted a dead guy in a general's uniform. Full salute. Then ran screaming", "Private on watch tried to arrest a dead guy for looting. Read him his rights and all" }, emote = "laugh", choices = {
          { text = "*Laughs* that's terrible", go = "terrible" },
          { text = "Did the dead guy comply?", go = "comply" } } },
        terrible = { npc = { "It's the best we've got. Thanks for laughing. Feels human" }, emote = "smile", effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        comply = { npc = { "*Snorts* he resisted. Heavily" }, emote = "laugh", effect = { rep = 2 }, finish = { afterMs = 2500, mood = "warm" } },
      },
    },
    {
      id = "military_any_info_dead_convoy", who = { blocs = { "military" } }, days = { 7, 9999 },
      stance = { "friendly", "neutral" }, tab = "info", weight = 2, once = false, cooldownHours = 24,
      prompt = "I found dead soldiers in a truck near {nearTown}",
      nodes = {
        start = { npc = { "Markings? Unit patches?", "Dead how? Turned or shot?" }, choices = {
          { text = "Shot. Somebody took their rifles", go = "shot" },
          { text = "Turned. Still buckled in", go = "turned" },
          { text = "I didn't look close", go = "close" } } },
        shot = { npc = { "Then somebody out there has Army rifles and no problem using them. Watch yourself" }, emote = "angry", effect = { rep = 2, factionRep = 1 }, finish = { afterMs = 3000 } },
        turned = { npc = { "*Closes eyes* buckled in. Waiting for orders. God" }, emote = "sigh", effect = { rep = 1 }, finish = { afterMs = 3000 } },
        close = { npc = { "Good. Don't. Some things you don't need in your head" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_any_order_quiet", who = { blocs = { "military" } }, days = nil,
      stance = { "friendly", "neutral" }, tab = "order", weight = 1, once = false, cooldownHours = 6,
      prompt = "Keep your voice down, they'll hear us",
      nodes = {
        start = { npc = { "*Whispers* right. Right, sorry", "*Drops to a whisper* yeah. Habit. Drill sergeant voice" }, choices = {
          { text = "Follow my lead. Slow", go = "lead" },
          { text = "It's fine. Just be careful", go = "fine" } } },
        lead = { npc = { "*Nods, crouches* on you" }, effect = { rep = 1 }, finish = { afterMs = 2500 } },
        fine = { npc = { "*Thumbs up*" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_any_how_many", who = { blocs = { "military" } }, days = nil,
      stance = { "careful", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 12,
      prompt = "How many of you are out here?",
      nodes = {
        start = { npc = { "Plenty", "Enough. More than you can see" }, choices = {
          { text = "Come on, I'm not counting you for anyone", go = "press" },
          { text = "We've talked before. You can tell me", go = "trust", need = { rep = 25 } },
          { text = "Fair. Shouldn't have asked", go = "fair" } } },
        press = { npc = { "*Glances at the empty trees* thirty. Thirty rifles. Watching you right now" }, next = "press2" },
        press2 = { npc = { "So don't get ideas" }, finish = { afterMs = 2500, mood = "cold" } },
        trust = { npc = { "*Sighs* four. There's four of us. And one of us can't walk. Don't tell a soul" }, emote = "sigh", effect = { rep = 2, memory = "military_told_numbers" }, finish = { afterMs = 3500 } },
        fair = { npc = { "Smart. People who count us usually come back with friends" }, effect = { rep = 1 }, finish = { afterMs = 2500 } },
      },
    },
  },
}
