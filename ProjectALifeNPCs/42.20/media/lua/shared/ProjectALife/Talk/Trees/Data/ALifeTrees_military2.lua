return {
  bloc = "military",
  lines = {},
  trees = {
    {
      id = "military_d7_command_silent", who = { blocs = { "military" } }, days = { 7, 14 },
      stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 3, once = false, cooldownHours = 12,
      prompt = "Heard anything from command?",
      nodes = {
        start = { npc = { "Static", "Static. Six days of static" }, next = "s2" },
        s2 = { npc = { "Radio guy calls every hour on the hour. Like a prayer. Nobody answers" }, choices = {
          { text = "Maybe their radios are down", go = "down" },
          { text = "Maybe there's no command left", go = "gone" },
          { text = "So what are you gonna do?", go = "plan_do" } } },
        down = { npc = { "Yeah. Yeah, that's what we tell each other" }, finish = { afterMs = 3000 } },
        gone = { npc = { "Don't say that out loud here. Half these guys are hanging on by that one thread" }, emote = "angry", finish = { afterMs = 3500, mood = "cold" } },
        plan_do = { npc = { "Hold. Until someone tells us not to. Or until we can't" }, choices = {
          { text = "And when you can't?", go = "cant" },
          { text = "Good luck", go = "bye" } } },
        cant = { npc = { "*Looks at the road behind you* ..then we walk, I guess" }, emote = "look_away", finish = { afterMs = 3500 } },
        bye = { npc = { "Yeah. You too" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d7_lt_left", who = { blocs = { "military" } }, days = { 7, 14 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "Where's your officer?",
      nodes = {
        start = { npc = { "Took the Humvee on day nine. Said he'd bring help", "The LT? Gone. Said he was driving to battalion for orders" }, next = "s2" },
        s2 = { npc = { "Took the good radio too. And the coffee" }, choices = {
          { text = "Maybe he'll come back", go = "back" },
          { text = "He ran", go = "ran" },
          { text = "Who's in charge now?", go = "who" } } },
        back = { npc = { "Sure. And my ex is gonna call to apologize" }, emote = "laugh", finish = { afterMs = 3000 } },
        ran = { npc = { "Yeah. He ran. You'd be surprised how fast officers run" }, emote = "angry", finish = { afterMs = 3000, mood = "cold" } },
        who = { npc = { "Sarge. Guy's been awake for three days straight. Don't ask him anything stupid" }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d7_why_still_here", who = { blocs = { "military" } }, days = { 7, 14 },
      stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "Why are you still here?",
      nodes = {
        start = { npc = { "Nobody told us to leave", "Where would I go?" }, choices = {
          { text = "Anywhere. Home", go = "home" },
          { text = "That's loyalty, I guess", go = "loyal" },
          { text = "You could come with me", go = "come" } } },
        home = { npc = { "Home's behind that wire. And past that I don't even know if it's there" }, emote = "sigh", finish = { afterMs = 3500 } },
        loyal = { npc = { "Or stupid. Hard to tell the difference this week" }, finish = { afterMs = 3000 } },
        come = { npc = { "..don't. Don't offer that. I might say yes" }, emote = "look_away", effect = { rep = 2 }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d7_rations", who = { blocs = { "military" } }, days = { 7, 14 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "You guys still eating okay?",
      nodes = {
        start = { npc = { "Half rations. Then quarter. Tomorrow it's a joke", "We're eating the stuff we used to throw at each other in basic" }, choices = {
          { text = "I brought some food. Here", go = "give", need = { item = "Base.TinnedBeans", count = 2 } },
          { text = "Why not loot the town?", go = "loot" },
          { text = "That's rough", go = "rough" } } },
        give = { npc = { "You're.. giving it? Free?", "Oh man. Oh MAN" }, emote = "smile", effect = { take = { item = "Base.TinnedBeans", count = 2 }, rep = 5, factionRep = 1, memory = "military_fed_squad" }, next = "give2" },
        give2 = { npc = { "Hey, you're welcome here. Anytime. Tell them I said so" }, finish = { afterMs = 3000, mood = "warm" } },
        loot = { npc = { "Sarge says we're not thieves. Yet. Give it a week" }, finish = { afterMs = 3000 } },
        rough = { npc = { "Yep" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d7_desert_whisper", who = { blocs = { "military" } }, days = { 7, 14 },
      stance = { "friendly" }, tab = "ask", weight = 2, once = false, cooldownHours = 24, minRep = 10,
      prompt = "You ever think about just leaving?",
      nodes = {
        start = { npc = { "*Looks over shoulder* keep your voice down", "Shh! Jesus" }, emote = "scared", next = "s2" },
        s2 = { npc = { "Every night. Two guys went yesterday. Sarge called them traitors, then cried in the truck" }, choices = {
          { text = "If you go, where?", go = "where" },
          { text = "You'd be safer with me", go = "me" },
          { text = "Stay. They need you", go = "stay" } } },
        where = { npc = { "South. I heard the river's still open. Heard, ha. I hear a lot" }, finish = { afterMs = 3000 } },
        me = { npc = { "Maybe. Not yet. Not while the kid on the tower still looks at me like I know things" }, effect = { rep = 2 }, finish = { afterMs = 3500, mood = "warm" } },
        stay = { npc = { "*Nods slowly* yeah. Yeah, someone has to" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d7_trade_batteries", who = { blocs = { "military" } }, days = { 7, 30 },
      stance = { "friendly", "neutral" }, tab = "trade", weight = 2, once = false, cooldownHours = 12,
      prompt = "What are you short on?",
      nodes = {
        start = { npc = { "Batteries. For the radio. In case they ever call", "Batteries, food, sleep, hope. Batteries first" }, choices = {
          { text = "Four batteries for a box of 9mm", go = "deal", need = { item = "Base.Battery", count = 4 } },
          { text = "I've got bandages to trade", go = "band", need = { item = "Base.Bandage", count = 4 } },
          { text = "I've got nothing, sorry", go = "none" } } },
        deal = { npc = { "Done. DONE. Here" }, emote = "smile", effect = { take = { item = "Base.Battery", count = 4 }, give = { item = "Base.Bullets9mmBox", count = 1 }, rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        band = { npc = { "Corpsman'll kiss you. Here, a can and a box of shells" }, effect = { take = { item = "Base.Bandage", count = 4 }, give = { item = "Base.ShotgunShellsBox", count = 1 }, rep = 2 }, finish = { afterMs = 3000 } },
        none = { npc = { "Then keep your eyes open for them" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d7_task_batteries", who = { blocs = { "military" } }, days = { 7, 14 },
      stance = { "friendly", "neutral" }, tab = "task", weight = 2, once = false, cooldownHours = 24,
      prompt = "Your radio guy looks desperate",
      nodes = {
        start = { npc = { "Set's dying. If command calls and we're dead air, that's it. We're forgotten", "I need batteries. If the set dies we can't even hear the static" }, choices = {
          { text = "Got your batteries", go = "done", need = { taskDone = "fetch_item" } },
          { text = "How many?", go = "ask" },
          { text = "Command's not calling, man", go = "harsh" } } },
        ask = { npc = { "Six. Flashlights, smoke alarms, remotes, whatever" }, choices = {
          { text = "I'll get them", go = "yes", effect = { task = { id = "fetch_item", item = "Base.Battery", count = 6, reward = "ammo_small" } } },
          { text = "Not now", go = "bye" } } },
        harsh = { npc = { "Then let me be wrong with a working radio, okay?" }, emote = "angry", finish = { afterMs = 3000, mood = "cold" } },
        yes = { npc = { "You're a saint. Ammo when you're back" }, finish = { afterMs = 2500 } },
        done = { npc = { "*Clicks them in, the static hisses back* ..there it is. There it is" }, emote = "smile", next = "done2" },
        done2 = { npc = { "Box of rounds, as promised" }, choices = {
          { text = "Glad to help", go = "paid", effect = { reward = "ammo_small", rep = 3 } },
          { text = "Six batteries in this mess? Worth more", effect = { negotiate = { skill = "charm", dc = 4, win = "win", lose = "lose" } } } } },
        paid = { npc = { "If they call, you're the first one I tell" }, effect = { memory = "military_radio_friend" }, finish = { afterMs = 3000, mood = "warm" } },
        win = { npc = { "..yeah. Okay. Take my spare sidearm. Don't make me regret it" }, effect = { reward = "pistol_m9", rep = 2 }, finish = { afterMs = 3000 } },
        lose = { npc = { "It's a box or nothing, friend" }, effect = { reward = "ammo_small" }, finish = { afterMs = 2500 } },
        bye = { npc = { "Okay" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d7_task_scout", who = { blocs = { "military" } }, days = { 7, 30 },
      stance = { "friendly", "neutral" }, tab = "task", weight = 2, once = false, cooldownHours = 24,
      prompt = "Anything you need eyes on?",
      nodes = {
        start = { npc = { "There's movement at {outpost}. Lights at night. Could be ours, could be anybody", "Somebody set up at {outpost}. I need to know who before they know us" }, choices = {
          { text = "I took a look", go = "done", need = { taskDone = "scout_outpost" } },
          { text = "I'll take a look from a distance", go = "yes", effect = { task = { id = "scout_outpost", reward = "ammo_small" } } },
          { text = "Why not send your own?", go = "own" } } },
        own = { npc = { "Because they'd shoot a uniform on sight. You they might just yell at" }, choices = {
          { text = "Fine. I'll go", go = "yes", effect = { task = { id = "scout_outpost", reward = "ammo_small" } } },
          { text = "No thanks", go = "bye" } } },
        yes = { npc = { "Don't go in. Count heads, count rifles, come back" }, finish = { afterMs = 3000 } },
        done = { npc = { "Talk to me. How many?" }, choices = {
          { text = "Here's what I saw. Pay up", go = "paid", effect = { reward = "ammo_small", rep = 3, factionRep = 1 } },
          { text = "Worth more than a box, trust me", effect = { negotiate = { skill = "charm", dc = 4, win = "win", lose = "lose" } } } } },
        paid = { npc = { "Good work. Really" }, finish = { afterMs = 2500, mood = "warm" } },
        win = { npc = { "Okay, you know your worth. Here, extra, and a tip on a cache" }, effect = { reward = "ammo_small", give = { item = "Base.Bullets9mmBox", count = 1 }, rep = 2 }, finish = { afterMs = 3000 } },
        lose = { npc = { "It's what I've got. Take it" }, effect = { reward = "ammo_small" }, finish = { afterMs = 2500 } },
        bye = { npc = { "Fine" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d7_info_command_gone", who = { blocs = { "military" } }, days = { 7, 30 },
      stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 2, once = false, cooldownHours = 24,
      prompt = "I think command is gone. For real",
      nodes = {
        start = { npc = { "You don't know that", "Says who? You?" }, emote = "angry", choices = {
          { text = "I found a dead convoy. Officers inside", go = "convoy" },
          { text = "Nobody's answering anywhere. Not just you", go = "nobody" },
          { text = "Forget I said it", go = "forget" } } },
        convoy = { npc = { "..what markings?", "*Goes quiet for a long time*" }, next = "convoy2" },
        convoy2 = { npc = { "Don't tell the others. Please. Let me figure out how to say it" }, emote = "look_away", effect = { rep = 2, memory = "military_told_convoy" }, finish = { afterMs = 3500 } },
        nobody = { npc = { "I know. I know. I just.. I needed one more day of not knowing" }, emote = "sigh", finish = { afterMs = 3500 } },
        forget = { npc = { "Already did" }, finish = { afterMs = 2000, mood = "cold" } },
      },
    },
    {
      id = "military_d7_info_heli_down", who = { blocs = { "military" } }, days = { 7, 60 },
      stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 2, once = false, cooldownHours = 24,
      prompt = "I saw a helicopter go down",
      nodes = {
        start = { npc = { "Where? Ours? Was there smoke?", "Down? Like crashed? Where?!" }, choices = {
          { text = "Near {nearTown}. Big smoke", go = "near" },
          { text = "Didn't see markings, just the fall", go = "fall" },
          { text = "Doesn't matter, it's gone", go = "gone" } } },
        near = { npc = { "Crews carry rifles, medkits, radios.. and the dead will be all over it by now" }, next = "near2" },
        near2 = { npc = { "If you go, go fast. And if there's a tag on anyone.. bring it back. Please" }, effect = { rep = 2 }, finish = { afterMs = 3500 } },
        fall = { npc = { "*Rubs face* another one. That's how they talk to us now. They fall" }, emote = "sigh", finish = { afterMs = 3500 } },
        gone = { npc = { "It matters to someone's mom", "Everything matters to somebody, man" }, finish = { afterMs = 3000, mood = "cold" } },
      },
    },
    {
      id = "military_d7_order_stand_down", who = { blocs = { "military" } }, days = { 7, 30 },
      stance = { "neutral", "careful" }, tab = "order", weight = 1, once = false, cooldownHours = 24,
      prompt = "Stand down. It's over",
      nodes = {
        start = { npc = { "Over? Who are you to tell me it's over?", "It's over when command says it's over" }, choices = {
          { text = "Command's not saying anything. Ever again", go = "cmd" },
          { text = "Retired sergeant. Look at me, son. It's over", go = "vet", need = { profession = "veteran" } },
          { text = "Fine. Hold your line", go = "fine" } } },
        cmd = { npc = { "Then I'll stand here till they do", "Get out of here" }, finish = { afterMs = 3000, mood = "cold" } },
        vet = { npc = { "*Long breath* ..I know. I know it is" }, emote = "cry", next = "vet2" },
        vet2 = { npc = { "I just don't know what I am if I'm not standing here" }, choices = {
          { text = "You're alive. Start there", go = "alive" },
          { text = "Then stand here. Your choice", go = "fine" } } },
        alive = { npc = { "..yeah. Thanks. Thank you, sergeant" }, effect = { rep = 5, memory = "military_vet_known" }, finish = { afterMs = 3500, mood = "warm" } },
        fine = { npc = { "I will" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d7_checkpoint_test", who = { blocs = { "military" } }, days = { 7, 30 },
      stance = { "careful" }, tab = "ask", weight = 3, once = false, cooldownHours = 4,
      prompt = "I just want to talk, that's all",
      nodes = {
        start = { npc = { "Hands where I can see them. Now turn around. Slow", "Talk from there. Hands up. Higher" }, choices = {
          { text = "Okay, turning. I'm alone", go = "turn", need = { unarmed = true } },
          { text = "My rifle stays on my back. It's slung", go = "slung", need = { armed = true } },
          { text = "Why the hell are you so jumpy?", go = "jumpy" } } },
        turn = { npc = { "Alone? Then who's that by the fence?", "You sure you're alone?" }, choices = {
          { text = "Nobody. I swear, just me", go = "truth" },
          { text = "Okay, there's one more. My friend. They're scared", go = "friend" } } },
        truth = { npc = { "..yeah, it's a mailbox. I'm seeing things. Okay, talk" }, effect = { rep = 2 }, choices = {
          { text = "Any work for a stranger?", go = "work" },
          { text = "Just checking who holds this road", go = "road" } } },
        friend = { npc = { "Honest. Good. Tell them to stay where they are and we're fine" }, effect = { rep = 3 }, finish = { afterMs = 3000 } },
        work = { npc = { "Maybe. Come back when I know your face better" }, finish = { afterMs = 3000 } },
        road = { npc = { "We do. For now. Remember that" }, finish = { afterMs = 2500 } },
        slung = { npc = { "Keep your hands away from that strap. Good. You can talk" }, finish = { afterMs = 3000 } },
        jumpy = { npc = { "Last 'friendly' guy pulled a pistol on our medic. So yeah. Jumpy" }, finish = { afterMs = 3000, mood = "cold" } },
      },
    },
    {
      id = "military_d7_task_letter", who = { blocs = { "military" } }, days = { 7, 30 },
      stance = { "friendly" }, tab = "task", weight = 2, once = false, cooldownHours = 48,
      prompt = "You look like you want to ask me something",
      nodes = {
        start = { npc = { "I wrote a letter. Can't leave the line to deliver it", "There's someone I need to.. I wrote her a letter" }, choices = {
          { text = "I delivered it", go = "done", need = { taskDone = "deliver" } },
          { text = "Who's it for?", go = "who" },
          { text = "I'm not a mailman", go = "no" } } },
        who = { npc = { "My wife. Near {home}. If she's.. if she's there. If not, leave it on the table" }, choices = {
          { text = "I'll take it", go = "yes", effect = { task = { id = "deliver", reward = "food_small" } } },
          { text = "Sorry, too far", go = "no" } } },
        yes = { npc = { "*Hands it over carefully* don't read it. Okay, read it, I don't care. Just get it there" }, finish = { afterMs = 3500, mood = "warm" } },
        done = { npc = { "Was she.. did you see anyone?" }, choices = {
          { text = "Left it on the table. House was quiet", go = "quiet", effect = { reward = "food_small", rep = 5 } },
          { text = "It's there. Now about payment, that road was hell", effect = { negotiate = { skill = "charm", dc = 5, win = "win", lose = "lose" } } } } },
        quiet = { npc = { "Quiet's okay. Quiet means maybe. Thank you. I mean it" }, emote = "cry", finish = { afterMs = 3500, mood = "warm" } },
        win = { npc = { "Yeah. Yeah, you're right. Take this. And thank you" }, effect = { reward = "ammo_small", rep = 3 }, finish = { afterMs = 3000 } },
        lose = { npc = { "*Hurt look* I don't have much. Here" }, effect = { reward = "food_small" }, finish = { afterMs = 3000, mood = "cold" } },
        no = { npc = { "Right. Sure" }, emote = "look_away", finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d7_cordon_paper", who = { factions = { "alife_cordon" } }, days = { 7, 30 },
      stance = { "careful", "neutral" }, tab = "ask", weight = 3, once = false, cooldownHours = 12,
      prompt = "Is the cordon still holding?",
      nodes = {
        start = { npc = { "On paper", "Depends who's asking" }, next = "s2" },
        s2 = { npc = { "Half the towers are empty. The rest are kids who haven't slept since the wire went up" }, choices = {
          { text = "So it's breaking", go = "breaking" },
          { text = "What's on the other side now?", go = "other" },
          { text = "Why tell me this?", go = "why" } } },
        breaking = { npc = { "It's bending. We're bending. Don't push on it" }, finish = { afterMs = 3000 } },
        other = { npc = { "Same as here, I think. Nobody's come to the wire from that side in four days" }, emote = "look_away", finish = { afterMs = 3500 } },
        why = { npc = { "Because I'm tired of lying to people through a fence" }, emote = "sigh", effect = { rep = 2 }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d7_crossers", who = { blocs = { "military" } }, days = { 7, 30 },
      stance = { "neutral", "careful" }, tab = "ask", weight = 1, once = false, cooldownHours = 48,
      prompt = "I heard you shot people trying to cross",
      nodes = {
        start = { npc = { "Who told you that?", "*Freezes*" }, choices = {
          { text = "Everyone's saying it", go = "everyone" },
          { text = "Is it true?", go = "is_true" },
          { text = "Forget it", go = "forget" } } },
        everyone = { npc = { "Everyone says a lot of things" }, finish = { afterMs = 2500, mood = "cold" } },
        is_true = { npc = { "..they were running. Some of them were sick. Some of them, we didn't know" }, emote = "look_away", next = "true2" },
        true2 = { npc = { "I aimed high. I always aim high. I don't know about the others" }, choices = {
          { text = "That's on the orders, not you", go = "orders" },
          { text = "Doesn't make it right", go = "right" } } },
        orders = { npc = { "Keep telling me that. Maybe one day it sticks" }, effect = { rep = 2 }, finish = { afterMs = 3500 } },
        right = { npc = { "I know. Get away from me" }, finish = { afterMs = 2500, mood = "cold" } },
        forget = { npc = { "Gladly" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d7_task_antibiotics", who = { blocs = { "military" }, professions = { "medic", "corpsman", "orderly", "medical officer" } }, days = { 7, 30 },
      stance = { "friendly", "neutral" }, tab = "task", weight = 2, once = false, cooldownHours = 24,
      prompt = "Your medic need anything?",
      nodes = {
        start = { npc = { "Antibiotics. Anything. I've got infections I can't name", "Meds. I've got a guy with a cut that went green" }, choices = {
          { text = "I found meds", go = "done", need = { taskDone = "medicine" } },
          { text = "I'll look for some", go = "yes", effect = { task = { id = "medicine", reward = "ammo_small" } } },
          { text = "Is it.. the bite kind?", go = "bite" } } },
        bite = { npc = { "No. A rusty fence. That's the joke, the world ends and you die of a fence" }, choices = {
          { text = "I'll find something", go = "yes", effect = { task = { id = "medicine", reward = "ammo_small" } } },
          { text = "I can't, sorry", go = "no" } } },
        yes = { npc = { "Clinics, pharmacies, bathroom cabinets. Please hurry" }, finish = { afterMs = 3000 } },
        done = { npc = { "Oh thank you. THANK you. He might actually make it" }, emote = "smile", choices = {
          { text = "Just tell him to stay away from fences", go = "paid", effect = { reward = "ammo_small", rep = 5 } },
          { text = "Meds are worth more than a box now", effect = { negotiate = { skill = "charm", dc = 4, win = "win", lose = "lose" } } } } },
        paid = { npc = { "*Laughs* I'll tell him" }, emote = "laugh", finish = { afterMs = 3000, mood = "warm" } },
        win = { npc = { "You're right, they are. Here. The LT's pistol, he left it in a drawer" }, effect = { reward = "pistol_1911", rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        lose = { npc = { "I know what they're worth. I don't have more than this" }, effect = { reward = "ammo_small" }, finish = { afterMs = 3000 } },
        no = { npc = { "Okay" }, emote = "sigh", finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d7_sf_waiting", who = { factions = { "alife_sf_detachment", "alife_delta_detachment" } }, days = { 7, 30 },
      stance = { "careful", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "Are you waiting on extraction?",
      nodes = {
        start = { npc = { "We're waiting", "We wait. It's most of the job" }, next = "s2" },
        s2 = { npc = { "That's all you get" }, choices = {
          { text = "If it comes, take me", go = "take" },
          { text = "And if it never comes?", go = "never" },
          { text = "Okay. I'll go", go = "bye" } } },
        take = { npc = { "*Almost a smile* it won't have room for you. It barely has room for us" }, finish = { afterMs = 3000 } },
        never = { npc = { "Then we stop waiting and start walking. We're good at walking" }, finish = { afterMs = 3000 } },
        bye = { npc = { "Yep" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d7_militia_in_charge", who = { factions = { "alife_road_militia" } }, days = { 7, 30 },
      stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "Who's in charge around here now?",
      nodes = {
        start = { npc = { "Sheriff's gone. We are", "Us. Whoever's got the trucks and the rifles. So us" }, choices = {
          { text = "That's a big job", go = "big" },
          { text = "What happened to the Guard?", go = "guard" },
          { text = "Does that mean rules?", go = "rules" } } },
        big = { npc = { "Feels like it. Most days I'm just a guy with a deer rifle and a headache" }, finish = { afterMs = 3000 } },
        guard = { npc = { "Some still at their posts. Some.. took off. We picked up a couple, actually. Good shots" }, finish = { afterMs = 3500 } },
        rules = { npc = { "Don't steal from farms. Don't shoot first. Don't bring the dead to the road" }, effect = { rep = 1 }, finish = { afterMs = 3500 } },
      },
    },
    {
      id = "military_d7_task_wire", who = { blocs = { "military" } }, days = { 7, 30 },
      stance = { "friendly", "neutral" }, tab = "task", weight = 2, once = false, cooldownHours = 24,
      prompt = "Your wire's full of them",
      nodes = {
        start = { npc = { "They pile up every night. We're burning ammo we don't have", "Yeah. Rattling the fence all night, nobody sleeps" }, choices = {
          { text = "Wire's clean, more or less", go = "done", need = { taskDone = "kill_zeds" } },
          { text = "I'll thin them out. Quietly", go = "yes", effect = { task = { id = "kill_zeds", count = 15, reward = "ammo_small" } } },
          { text = "Use the bayonets", go = "bayo" } } },
        bayo = { npc = { "Through a fence? You try it. I've done it two nights straight, my arms are dead" }, choices = {
          { text = "Okay, I'll do it", go = "yes", effect = { task = { id = "kill_zeds", count = 15, reward = "ammo_small" } } },
          { text = "Sounds like a you problem", go = "no" } } },
        yes = { npc = { "Do it from the outside, we'll watch your back from the tower" }, finish = { afterMs = 3000 } },
        done = { npc = { "Holy hell, the fence is quiet. I forgot what quiet sounds like" }, choices = {
          { text = "Enjoy it", go = "paid", effect = { reward = "ammo_small", rep = 3 } },
          { text = "Fifteen of them. That's worth more", effect = { negotiate = { skill = "charm", dc = 4, win = "win", lose = "lose" } } } } },
        paid = { npc = { "I'm sleeping tonight. Thanks to you" }, finish = { afterMs = 3000, mood = "warm" } },
        win = { npc = { "Yeah okay. Two boxes. Don't tell anyone how I pay" }, effect = { reward = "ammo_small", give = { item = "Base.Bullets9mmBox", count = 1 }, rep = 2 }, finish = { afterMs = 3000 } },
        lose = { npc = { "We're rationing bullets, man. One box" }, effect = { reward = "ammo_small" }, finish = { afterMs = 2500 } },
        no = { npc = { "Yeah, it is" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d7_join_up", who = { blocs = { "military" } }, days = { 7, 30 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 1, once = false, cooldownHours = 48,
      prompt = "Can I join you?",
      nodes = {
        start = { npc = { "Can you shoot? Can you follow orders?", "Join? Why would anybody want to join this?" }, choices = {
          { text = "I can shoot and I don't panic", go = "shoot" },
          { text = "I served. I know how this goes", go = "vet", need = { profession = "veteran" } },
          { text = "I just don't want to be alone", go = "alone" } } },
        shoot = { npc = { "Good. Problem is we can't feed you. We can barely feed us" }, finish = { afterMs = 3000 } },
        vet = { npc = { "..Sarge would take you. But a vet's better off out there, free. Help when you can" }, effect = { rep = 3, memory = "military_vet_known" }, finish = { afterMs = 3500, mood = "warm" } },
        alone = { npc = { "*Softens* yeah. Me neither. Come by the fire sometimes, okay? That we can do" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
      },
    },
    {
      id = "military_d7_rotors_east", who = { blocs = { "military" } }, days = { 7, 30 },
      stance = { "friendly", "neutral" }, tab = "info", weight = 2, once = false, cooldownHours = 12,
      prompt = "I heard rotors to the east",
      nodes = {
        start = { npc = { "Don't. Don't get my hopes up", "East? When?" }, choices = {
          { text = "This morning. Low and fast", go = "low" },
          { text = "Faint. Could've been nothing", go = "faint" } } },
        low = { npc = { "Low and fast means they're not looking for us. They're looking for something else" }, next = "low2" },
        low2 = { npc = { "Still.. thanks. It means someone's still flying" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
        faint = { npc = { "Yeah. Everything's faint lately" }, emote = "sigh", finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d7_no_sleep", who = { blocs = { "military" } }, days = { 7, 30 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "When's the last time you slept?",
      nodes = {
        start = { npc = { "Define slept", "What day is it? {day}? Then.. I don't know" }, next = "s2" },
        s2 = { npc = { "Every time I close my eyes I hear the fence rattle. Even when it's quiet" }, choices = {
          { text = "Sit down. I'll watch for a bit", go = "watch" },
          { text = "You'll get yourself killed like this", go = "killed" },
          { text = "Hang in there", go = "bye" } } },
        watch = { npc = { "You'd.. do that? Ten minutes. Just ten" }, emote = "smile", effect = { rep = 4 }, finish = { afterMs = 3500, mood = "warm" } },
        killed = { npc = { "Probably. At least I'll finally rest" }, finish = { afterMs = 3000 } },
        bye = { npc = { "Hanging. By a thread, but hanging" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d7_other_soldiers", who = { blocs = { "military" } }, days = { 7, 60 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24, minRep = 5,
      prompt = "Any other soldiers around here?",
      nodes = {
        start = { npc = { "There's a group holding {outpost}. Last I heard", "Some of ours dug in at {outpost}" }, choices = {
          { text = "Can you mark it for me?", go = "mark" },
          { text = "Are they friendly?", go = "friendly" },
          { text = "Thanks", go = "bye" } } },
        mark = { npc = { "Here. Don't walk in like you own the place. Say a checkpoint sent you" }, effect = { contact = "outpost", rep = 1 }, finish = { afterMs = 3000 } },
        friendly = { npc = { "They were. Week like this changes people. Approach slow" }, choices = {
          { text = "Mark it anyway", go = "mark" },
          { text = "I'll pass", go = "bye" } } },
        bye = { npc = { "Watch yourself" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d7_order_share", who = { blocs = { "military" } }, days = { 7, 30 },
      stance = { "friendly", "neutral" }, tab = "order", weight = 1, once = false, cooldownHours = 48,
      prompt = "People in {town} are starving. Share your food",
      nodes = {
        start = { npc = { "With what? We're on quarter rations", "Don't you dare lecture me about food" }, emote = "angry", choices = {
          { text = "You took an oath to protect them", go = "oath" },
          { text = "Kids, man. There are kids there", go = "kids" },
          { text = "Okay. Forget it", go = "bye" } } },
        oath = { npc = { "And they took an oath to send us supplies. Look how that went" }, finish = { afterMs = 3000, mood = "cold" } },
        kids = { npc = { "*Long silence* ..take this. For the kids. Not for you" }, emote = "sigh", effect = { give = { item = "Base.TinnedBeans", count = 2 }, rep = 2 }, finish = { afterMs = 3500 } },
        bye = { npc = { "Yeah" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d7_broadcast", who = { blocs = { "military" } }, days = { 7, 14 },
      stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 2, once = false, cooldownHours = 12,
      prompt = "What's the emergency broadcast saying now?",
      nodes = {
        start = { npc = { "It stopped. Yesterday. Just a tone now", "Nothing. The tape ran out or the guy running it did" }, next = "s2" },
        s2 = { npc = { "Funny, I hated that tape. Now I miss it" }, choices = {
          { text = "Silence is worse", go = "worse" },
          { text = "Maybe they're rerouting", go = "reroute" } } },
        worse = { npc = { "So much worse" }, emote = "sigh", finish = { afterMs = 2500 } },
        reroute = { npc = { "*Smiles a little* you're an optimist. Keep that. Somebody should" }, emote = "smile", effect = { rep = 1 }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d7_sarge_holding", who = { blocs = { "military" }, professions = { "sergeant", "team leader", "leader" } }, days = { 7, 30 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "How are your people holding up, sergeant?",
      nodes = {
        start = { npc = { "Badly", "You want the report or the truth?" }, choices = {
          { text = "The truth", go = "truth" },
          { text = "The report", go = "report" } } },
        truth = { npc = { "Eleven kids look at me like I've got answers. I don't. I make them up every morning" }, next = "truth2" },
        truth2 = { npc = { "Yesterday I told them help comes Sunday. I don't even know what day Sunday is" }, emote = "sigh", choices = {
          { text = "You're keeping them alive. That's the answer", go = "alive" },
          { text = "They'll find out you lied", go = "lied" } } },
        alive = { npc = { "..thank you. Don't make me cry in front of the squad" }, effect = { rep = 3 }, finish = { afterMs = 3500, mood = "warm" } },
        lied = { npc = { "By then I hope they're tough enough not to care" }, finish = { afterMs = 3000 } },
        report = { npc = { "Sector holding. Ammo amber. Food red. Morale.. we don't have a color for that" }, finish = { afterMs = 3500 } },
      },
    },
    {
      id = "military_d7_info_survivors", who = { blocs = { "military" } }, days = { 7, 30 },
      stance = { "friendly", "neutral" }, tab = "info", weight = 2, once = false, cooldownHours = 24,
      prompt = "There are survivors holed up in {town}",
      nodes = {
        start = { npc = { "How many?", "Alive? You sure?" }, choices = {
          { text = "A family. Kids too", go = "family" },
          { text = "A few. Running low on everything", go = "few" },
          { text = "Can you help them?", go = "help" } } },
        family = { npc = { "*Closes eyes* we can't go. I'm sorry. We can't leave the line" }, next = "family2" },
        family2 = { npc = { "Tell them about {outpost}. That's all I can do" }, effect = { rep = 1 }, finish = { afterMs = 3500 } },
        few = { npc = { "Then they're doing better than us. Good for them" }, finish = { afterMs = 3000 } },
        help = { npc = { "With eleven guys and no fuel? I'd lose half of them on the road" }, emote = "angry", finish = { afterMs = 3000, mood = "cold" } },
      },
    },
    {
      id = "military_d14_deserter_was", who = { factions = { "alife_deserters" } }, days = { 14, 60 },
      stance = { "neutral", "careful" }, tab = "ask", weight = 3, once = false, cooldownHours = 12,
      prompt = "You're Army, right?",
      nodes = {
        start = { npc = { "Was", "Used to be. Now I'm just a guy in a dirty jacket" }, choices = {
          { text = "What happened?", go = "what" },
          { text = "So you deserted", go = "deserted" },
          { text = "Doesn't matter to me", go = "matter" } } },
        what = { npc = { "Command stopped talking. Food stopped coming. The LT ran first. We just ran second" }, finish = { afterMs = 3500 } },
        deserted = { npc = { "Careful with that word, friend", "You deserted too. Your house, your job. Everybody deserted something" }, emote = "angry", finish = { afterMs = 3000, mood = "cold" } },
        matter = { npc = { "Good. Keep it that way and we'll get along" }, effect = { rep = 1 }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d14_why_leave", who = { factions = { "alife_deserters" } }, days = { 14, 60 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24, minRep = 5,
      prompt = "Why'd you really leave?",
      nodes = {
        start = { npc = { "You want the real answer?", "*Stares at the fire*" }, next = "s2" },
        s2 = { npc = { "Orders were shoot anybody at the wire. A grandpa came with a kid. I couldn't. So I walked" }, emote = "look_away", choices = {
          { text = "That's not desertion. That's being human", go = "human" },
          { text = "What happened to them?", go = "them" },
          { text = "You left your squad", go = "squad" } } },
        human = { npc = { "..nobody's said that. Thank you" }, emote = "cry", effect = { rep = 4 }, finish = { afterMs = 3500, mood = "warm" } },
        them = { npc = { "I took them with me. Kid's with us. Grandpa didn't make the first week" }, finish = { afterMs = 3500 } },
        squad = { npc = { "Half my squad left with me. The other half are probably dead at that fence" }, finish = { afterMs = 3000, mood = "cold" } },
      },
    },
    {
      id = "military_d14_holding_why", who = { blocs = { "military" } }, days = { 14, 30 },
      stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 3, once = false, cooldownHours = 24,
      prompt = "You're still holding? After everything?",
      nodes = {
        start = { npc = { "Somebody has to", "Half of us left. The other half are stubborn" }, next = "s2" },
        s2 = { npc = { "We're not holding for command anymore. We're holding for us. This is ours now" }, choices = {
          { text = "Ours, like a base?", go = "base" },
          { text = "Do you still follow orders?", go = "orders" },
          { text = "Respect", go = "respect" } } },
        base = { npc = { "Like a home. With a fence. And a lot of guns" }, finish = { afterMs = 3000 } },
        orders = { npc = { "Sarge's orders. Not because of rank. Because he's never been wrong yet" }, finish = { afterMs = 3000 } },
        respect = { npc = { "*Nods* appreciated" }, effect = { rep = 1 }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d14_deserter_toll", who = { factions = { "alife_deserters" } }, days = { 14, 9999 },
      stance = { "hostile", "careful" }, tab = "order", weight = 3, once = false, cooldownHours = 4,
      prompt = "Let me pass",
      nodes = {
        start = { npc = { "Road's ours. Road costs", "Sure. Pay first" }, choices = {
          { text = "Here, two cans", go = "pay", need = { item = "Base.TinnedBeans", count = 2 } },
          { text = "You were soldiers. Act like it", go = "shame" },
          { text = "I've got a rifle too. Let's not", go = "armed", need = { armed = true } },
          { text = "I'll go around", go = "around" } } },
        pay = { npc = { "Pleasure doing business. Road's yours till sundown" }, effect = { take = { item = "Base.TinnedBeans", count = 2 }, rep = 1 }, finish = { afterMs = 3000 } },
        shame = { npc = { "We WERE soldiers. Soldiers get paid. Nobody's paying. So you pay" }, emote = "angry", choices = {
          { text = "Fine. Two cans", go = "pay", need = { item = "Base.TinnedBeans", count = 2 } },
          { text = "Forget it, I'm leaving", go = "around" } } },
        armed = { npc = { "*Counts your hands, counts his guys*", "..yeah. We're all tired. Go. Don't come back this way" }, effect = { rep = -2 }, finish = { afterMs = 3000, mood = "cold" } },
        around = { npc = { "Smart. Long way's safer" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d14_deserter_guns", who = { factions = { "alife_deserters" } }, days = { 14, 9999 },
      stance = { "neutral", "careful" }, tab = "trade", weight = 2, once = false, cooldownHours = 24,
      prompt = "You selling anything?",
      nodes = {
        start = { npc = { "Government property, ha. What's it worth to you?", "Ammo. Bit of gear. Depends what you've got" }, choices = {
          { text = "Six cans for a box of 9mm", go = "ammo", need = { item = "Base.TinnedBeans", count = 6 } },
          { text = "Antibiotics for a box of rounds", go = "meds", need = { item = "Base.Antibiotics", count = 1 } },
          { text = "Just looking", go = "look" } } },
        ammo = { npc = { "Done. Count 'em if you want, I'm honest. Mostly" }, effect = { take = { item = "Base.TinnedBeans", count = 6 }, give = { item = "Base.Bullets9mmBox", count = 1 }, rep = 1 }, finish = { afterMs = 3000 } },
        meds = { npc = { "Oh, that's good. That's real good. Here, two boxes" }, effect = { take = { item = "Base.Antibiotics", count = 1 }, give = { item = "Base.Bullets9mmBox", count = 2 }, rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        look = { npc = { "Looking's free. Touching isn't" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d14_holdout_rules", who = { blocs = { "military" } }, days = { 14, 60 },
      stance = { "neutral", "careful" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "What are the rules here?",
      nodes = {
        start = { npc = { "Three rules. Listen", "Easy rules. Break one, you're out" }, next = "s2" },
        s2 = { npc = { "No bites hidden. No stealing. No weapon drawn inside the fence. Ever" }, choices = {
          { text = "And if I break one?", go = "breaking" },
          { text = "Fair enough", go = "fair" },
          { text = "Who made these?", go = "who" } } },
        breaking = { npc = { "Then you walk out the gate. If you're lucky, with your boots" }, finish = { afterMs = 3000 } },
        fair = { npc = { "It is. Welcome. Hands visible anyway" }, effect = { rep = 1 }, finish = { afterMs = 2500 } },
        who = { npc = { "Every one of them is written in somebody's blood. That's who" }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d14_task_ammo_coords", who = { blocs = { "military" } }, days = { 14, 60 },
      stance = { "friendly", "neutral" }, tab = "task", weight = 2, once = false, cooldownHours = 48,
      prompt = "What would it take to earn your trust?",
      nodes = {
        start = { npc = { "Rifle ammo. We're nearly dry", "Bring me rifle rounds and I'll show you something worth your time" }, choices = {
          { text = "Got your rounds", go = "done", need = { taskDone = "fetch_item" } },
          { text = "How much?", go = "ask" },
          { text = "Show me what?", go = "what" } } },
        what = { npc = { "Where there's another group holding out. Real coordinates. Not a rumor" }, choices = {
          { text = "Okay. How much ammo?", go = "ask" },
          { text = "Not worth it", go = "no" } } },
        ask = { npc = { "Two boxes of five-five-six. Gun stores, police cars, dead soldiers" }, choices = {
          { text = "I'll find them", go = "yes", effect = { task = { id = "fetch_item", item = "Base.556Box", count = 2, reward = "outpost_coords" } } },
          { text = "Too much", go = "no" } } },
        yes = { npc = { "Good hunting. Don't get shot for it" }, finish = { afterMs = 2500 } },
        done = { npc = { "*Weighs the boxes* yeah. Yeah, that's real" }, choices = {
          { text = "Your turn. Where are they?", go = "paid", effect = { reward = "outpost_coords", rep = 3, factionRep = 1 } },
          { text = "Coordinates and a little extra. Those boxes cost me", effect = { negotiate = { skill = "charm", dc = 5, win = "win", lose = "lose" } } } } },
        paid = { npc = { "There. Approach slow. They're jumpy like us" }, finish = { afterMs = 3000 } },
        win = { npc = { "Okay, you earned it. Coordinates, and a box of 9 for your trouble" }, effect = { reward = "outpost_coords", give = { item = "Base.Bullets9mmBox", count = 1 }, rep = 2 }, finish = { afterMs = 3000 } },
        lose = { npc = { "Deal was the deal. Coordinates" }, effect = { reward = "outpost_coords" }, finish = { afterMs = 2500 } },
        no = { npc = { "Your loss" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d14_task_find_deserter", who = { blocs = { "military" }, professions = { "sergeant", "team leader", "leader" } }, days = { 14, 60 },
      stance = { "friendly", "neutral" }, tab = "task", weight = 2, once = false, cooldownHours = 48,
      prompt = "You look like you lost someone",
      nodes = {
        start = { npc = { "One of mine walked off three nights ago. Good kid. Stupid kid", "My radio operator. Walked out the gate at night and never came back" }, choices = {
          { text = "Found what's left of him", go = "done", need = { taskDone = "find_person" } },
          { text = "Want me to find him?", go = "ask" },
          { text = "He left. Let him go", go = "let" } } },
        let = { npc = { "Easy to say. I recruited him. I told his dad I'd bring him home" }, choices = {
          { text = "Okay. I'll look", go = "ask" },
          { text = "Sorry", go = "no" } } },
        ask = { npc = { "Last seen heading for the trees by the mark. Bring back his tag. Or him, if he wants" }, choices = {
          { text = "I'll find him", go = "yes", effect = { task = { id = "find_person", reward = "ammo_small" } } },
          { text = "Not today", go = "no" } } },
        yes = { npc = { "If he's alive, tell him nobody's mad. Tell him I'm not mad" }, finish = { afterMs = 3500, mood = "warm" } },
        done = { npc = { "*Takes the tag, turns it over and over*" }, emote = "sigh", next = "done2" },
        done2 = { npc = { "..okay. At least he's not out there walking. Here" }, choices = {
          { text = "I'm sorry, sergeant", go = "paid", effect = { reward = "ammo_small", rep = 4 } },
          { text = "That took me two days. Make it worth it", effect = { negotiate = { skill = "charm", dc = 5, win = "win", lose = "lose" } } } } },
        paid = { npc = { "Yeah. Thanks for bringing him back. Part of him" }, finish = { afterMs = 3000, mood = "warm" } },
        win = { npc = { "*Hands over a pistol* his. He'd want it used" }, effect = { reward = "pistol_m9", rep = 2 }, finish = { afterMs = 3500 } },
        lose = { npc = { "Not today, friend. Not about him" }, effect = { reward = "ammo_small" }, finish = { afterMs = 3000, mood = "cold" } },
        no = { npc = { "Right" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d14_task_escort", who = { blocs = { "military" } }, days = { 14, 60 },
      stance = { "friendly", "neutral" }, tab = "task", weight = 2, once = false, cooldownHours = 48,
      prompt = "Need someone to watch your back?",
      nodes = {
        start = { npc = { "Actually, yeah. Got a cache stashed nearby. Two guns are better than one", "Need to get to a supply stash. Alone is stupid" }, choices = {
          { text = "We made it. Your stash is safe", go = "done", need = { taskDone = "escort_short" } },
          { text = "Lead the way", go = "yes", effect = { task = { id = "escort_short", reward = "food_small" } } },
          { text = "What's in the cache?", go = "what" } } },
        what = { npc = { "Food, mostly. You get a cut" }, choices = {
          { text = "Let's go", go = "yes", effect = { task = { id = "escort_short", reward = "food_small" } } },
          { text = "Not now", go = "no" } } },
        yes = { npc = { "Stay on my left, watch the windows. Moving" }, finish = { afterMs = 2500 } },
        done = { npc = { "We made it. Good. Here's your cut" }, choices = {
          { text = "Thanks", go = "paid", effect = { reward = "food_small", rep = 3 } },
          { text = "I covered you the whole way. Bigger cut", effect = { negotiate = { skill = "charm", dc = 3, win = "win", lose = "lose" } } } } },
        paid = { npc = { "Good working with you" }, finish = { afterMs = 2500, mood = "warm" } },
        win = { npc = { "Fair. You did. Take the box of rounds too" }, effect = { reward = "food_small", give = { item = "Base.Bullets9mmBox", count = 1 }, rep = 2 }, finish = { afterMs = 3000 } },
        lose = { npc = { "A cut's a cut" }, effect = { reward = "food_small" }, finish = { afterMs = 2500 } },
        no = { npc = { "Fine" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d14_info_deserters_road", who = { blocs = { "military" } }, days = { 14, 60 },
      stance = { "friendly", "neutral" }, tab = "info", weight = 2, once = false, cooldownHours = 24,
      prompt = "Some deserters set up on the road",
      nodes = {
        start = { npc = { "Ours?", "Uniforms? Patches?" }, choices = {
          { text = "Some of them looked like your unit", go = "ours" },
          { text = "They're charging tolls", go = "toll" },
          { text = "They seemed okay, honestly", go = "okay" } } },
        ours = { npc = { "*Jaw tightens* then I know exactly who. Thanks. Stay off that road" }, emote = "angry", effect = { rep = 2, factionRep = 1 }, finish = { afterMs = 3000 } },
        toll = { npc = { "Tolls. Soldiers charging tolls. Jesus, what are we" }, emote = "sigh", effect = { rep = 1 }, finish = { afterMs = 3000 } },
        okay = { npc = { "Okay today. Wait till they get hungry" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d14_order_drop_deserter", who = { factions = { "alife_deserters" } }, days = { 14, 9999 },
      stance = { "hostile", "careful" }, tab = "order", weight = 2, once = false, cooldownHours = 4,
      prompt = "Drop the rifle. Now",
      nodes = {
        start = { npc = { "Or what?", "You're one guy. Think about that" }, choices = {
          { text = "Or I fire first. I've got you dead to rights", go = "fire", need = { armed = true } },
          { text = "Nobody needs to die. Put it down, walk away", go = "calm", need = { armed = true } },
          { text = "Okay, okay, I'm leaving", go = "leave" } } },
        fire = { npc = { "*Hands shaking* ..okay. Okay. Shit. It's down" }, emote = "scared", effect = { surrender = true, rep = -3 }, finish = { afterMs = 3000, mood = "scared" } },
        calm = { npc = { "..walk away? You'd let me walk?" }, choices = {
          { text = "Yeah. Go", go = "go" },
          { text = "After you drop it", go = "fire" } } },
        go = { npc = { "*Backs into the trees* ..thanks. Weird thing to say. Thanks" }, effect = { flee = true, rep = 3 }, finish = { afterMs = 3000 } },
        leave = { npc = { "Yeah you are" }, finish = { afterMs = 2000, mood = "cold" } },
      },
    },
    {
      id = "military_d14_command_back", who = { blocs = { "military" } }, days = { 14, 60 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "If command came back tomorrow, would you go?",
      nodes = {
        start = { npc = { "*Laughs, then stops* ..I don't know", "Two weeks ago? Running. Now?" }, next = "s2" },
        s2 = { npc = { "They left us. If they show up now, I'd want to know where the hell they were" }, choices = {
          { text = "And if they had a good reason?", go = "reason" },
          { text = "So you wouldn't go", go = "no" } } },
        reason = { npc = { "There's no good reason for leaving kids at a fence with three days of food" }, emote = "angry", finish = { afterMs = 3500 } },
        no = { npc = { "I'd go. I'd hate myself, but I'd go. That's the training" }, emote = "sigh", finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d14_uniform", who = { blocs = { "military" } }, days = { 14, 60 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 1, once = false, cooldownHours = 48,
      prompt = "Why do you still wear the uniform?",
      nodes = {
        start = { npc = { "It's warm", "Because I don't have anything else" }, next = "s2" },
        s2 = { npc = { "And because when people see it, sometimes they still put their guns down" }, choices = {
          { text = "And sometimes they shoot", go = "shoot" },
          { text = "Makes sense", go = "sense" } } },
        shoot = { npc = { "Yeah. It's a coin flip with a flag on it" }, finish = { afterMs = 3000 } },
        sense = { npc = { "Plus it's got a lot of pockets" }, emote = "smile", finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d14_ammo_low", who = { blocs = { "military" } }, days = { 14, 60 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "Can you spare some ammo?",
      nodes = {
        start = { npc = { "Are you kidding?", "We count rounds at night like money" }, choices = {
          { text = "Just a few. I'm almost dry", go = "few" },
          { text = "I helped you before", go = "helped", need = { rep = 20 } },
          { text = "I'll trade for it", go = "trade" } } },
        few = { npc = { "*Sighs* here's a box. That's a meal's worth to me. Remember it" }, effect = { give = { item = "Base.Bullets9mmBox", count = 1 }, rep = -1 }, finish = { afterMs = 3000 } },
        helped = { npc = { "Yeah, you did. Here. Two. Don't argue" }, effect = { give = { item = "Base.Bullets9mmBox", count = 2 } }, finish = { afterMs = 3000, mood = "warm" } },
        trade = { npc = { "Talk to me with food in your hands" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d14_task_perimeter", who = { blocs = { "military" } }, days = { 14, 60 },
      stance = { "friendly", "neutral" }, tab = "task", weight = 2, once = false, cooldownHours = 24,
      prompt = "Got work?",
      nodes = {
        start = { npc = { "The dead keep drifting toward our perimeter. Thin them before tonight", "Always. Kill some of them before they kill some of us" }, choices = {
          { text = "Done. They're down", go = "done", need = { taskDone = "kill_zeds" } },
          { text = "On it", go = "yes", effect = { task = { id = "kill_zeds", count = 20, reward = "ammo_small" } } },
          { text = "Not today", go = "no" } } },
        yes = { npc = { "Twenty or so, near the mark. Don't draw the whole county" }, finish = { afterMs = 3000 } },
        done = { npc = { "Saw it from the tower. Clean work" }, choices = {
          { text = "Thanks. Pay me", go = "paid", effect = { reward = "ammo_small", rep = 3 } },
          { text = "Twenty of them. That's worth a gun", effect = { negotiate = { skill = "charm", dc = 5, win = "win", lose = "lose" } } } } },
        paid = { npc = { "Here. Come back tomorrow, there'll be more. There's always more" }, finish = { afterMs = 3000 } },
        win = { npc = { "Ha. Okay. You've got a mouth on you. Take it" }, effect = { reward = "pistol_m9", rep = 2 }, finish = { afterMs = 3000 } },
        lose = { npc = { "It's worth a box. Here's a box" }, effect = { reward = "ammo_small" }, finish = { afterMs = 2500 } },
        no = { npc = { "Okay" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d14_task_fever", who = { blocs = { "military" } }, days = { 14, 60 },
      stance = { "friendly" }, tab = "task", weight = 2, once = false, cooldownHours = 48,
      prompt = "Your buddy doesn't look good",
      nodes = {
        start = { npc = { "Fever. Three days. It's not a bite, I checked. Twice", "It's not the bite. It's just a fever. Just a fever" }, choices = {
          { text = "I found medicine", go = "done", need = { taskDone = "medicine" } },
          { text = "I'll find him meds", go = "yes", effect = { task = { id = "medicine", reward = "ammo_small" } } },
          { text = "You sure it's not a bite?", go = "sure" } } },
        sure = { npc = { "I SAID I checked! ..sorry. Sorry. I checked" }, emote = "angry", choices = {
          { text = "Okay. I'll get meds", go = "yes", effect = { task = { id = "medicine", reward = "ammo_small" } } },
          { text = "I can't help", go = "no" } } },
        yes = { npc = { "Hurry. Please. He's all I've got left from the platoon" }, finish = { afterMs = 3000, mood = "warm" } },
        done = { npc = { "*Grabs them with shaking hands* thank you. Thank you" }, emote = "cry", choices = {
          { text = "Just get him better", go = "paid", effect = { reward = "ammo_small", rep = 6 } },
          { text = "Meds are worth a lot. I need more than ammo", effect = { negotiate = { skill = "charm", dc = 4, win = "win", lose = "lose" } } } } },
        paid = { npc = { "If he lives, he owes you. If he dies.. I still owe you" }, finish = { afterMs = 3500, mood = "warm" } },
        win = { npc = { "Take the pistol. Take it, I don't care, just thank you" }, effect = { reward = "pistol_1911", rep = 3 }, finish = { afterMs = 3000 } },
        lose = { npc = { "I.. I've only got this. I'm sorry" }, effect = { reward = "ammo_small" }, finish = { afterMs = 3000 } },
        no = { npc = { "Then get away from us" }, finish = { afterMs = 2500, mood = "cold" } },
      },
    },
    {
      id = "military_d14_cordon_down", who = { factions = { "alife_cordon" } }, days = { 14, 60 },
      stance = { "careful", "neutral" }, tab = "info", weight = 2, once = false, cooldownHours = 24,
      prompt = "The wire's down on the far side. The cordon's gone",
      nodes = {
        start = { npc = { "I know", "Not here it's not" }, next = "s2" },
        s2 = { npc = { "This stretch is still standing. As long as I'm standing" }, choices = {
          { text = "What's the point?", go = "point" },
          { text = "Come with me. It's over", go = "come" },
          { text = "Respect. Really", go = "respect" } } },
        point = { npc = { "The point is I said I would. I don't have much else left that's mine" }, finish = { afterMs = 3500 } },
        come = { npc = { "*Looks down the empty wire* ..maybe tomorrow" }, emote = "look_away", effect = { rep = 2 }, finish = { afterMs = 3000 } },
        respect = { npc = { "Thanks. Don't tell anyone how scared I am" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
      },
    },
    {
      id = "military_d14_recruit", who = { factions = { "alife_guard_remnants" } }, days = { 14, 60 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 48,
      prompt = "You looking for people?",
      nodes = {
        start = { npc = { "Always. Can you shoot? Can you dig?", "Depends. You bit? Lazy? Thief?" }, choices = {
          { text = "I can do both", go = "both" },
          { text = "What's in it for me?", go = "what" },
          { text = "Just asking", go = "asking" } } },
        both = { npc = { "Then come by our post when you're ready. You'll earn your bunk. Everybody does" }, effect = { contact = "outpost", rep = 2 }, finish = { afterMs = 3500 } },
        what = { npc = { "A wall. Hot food twice a day. People who'll drag you out if you go down" }, finish = { afterMs = 3500 } },
        asking = { npc = { "Ask again when you mean it" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d14_vet_served", who = { blocs = { "military" } }, days = { 14, 60 },
      stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 2, once = false, cooldownHours = 48,
      prompt = "I served too, you know",
      nodes = {
        start = { npc = { "Yeah? Where?", "Uh huh. What was your MOS?" }, choices = {
          { text = "Infantry. Two tours. You still keep your mags dirty, specialist", go = "real", need = { profession = "veteran" } },
          { text = "Uh, the Army part", go = "fake" } } },
        real = { npc = { "*Laughs* yeah, that's a real one. Sit down, vet" }, emote = "laugh", next = "real2" },
        real2 = { npc = { "You get it. You get what it's like when the orders stop. Most people don't" }, choices = {
          { text = "Orders stop. The job doesn't", go = "job" },
          { text = "You don't owe them anything now", go = "owe" } } },
        job = { npc = { "..yeah. Yeah. Thanks for that" }, effect = { rep = 5, factionRep = 1, memory = "military_vet_known" }, finish = { afterMs = 3000, mood = "warm" } },
        owe = { npc = { "Maybe. But I owe the guys next to me" }, effect = { rep = 3, memory = "military_vet_known" }, finish = { afterMs = 3000, mood = "warm" } },
        fake = { npc = { "The Army part. Right. Get out of here" }, emote = "laugh", effect = { rep = -1 }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d14_heli_dawn", who = { blocs = { "military" } }, days = { 14, 60 },
      stance = { "friendly", "neutral" }, tab = "info", weight = 2, once = false, cooldownHours = 24,
      prompt = "A helicopter flew over at dawn",
      nodes = {
        start = { npc = { "Yeah. We heard it", "We waved. It didn't wave back" }, next = "s2" },
        s2 = { npc = { "They're picking up their own. Not us. Not anymore" }, choices = {
          { text = "How do you know?", go = "know" },
          { text = "Maybe next time", go = "next" } } },
        know = { npc = { "Because we fired flares and it turned away. You don't turn away from your own" }, emote = "angry", finish = { afterMs = 3500 } },
        next = { npc = { "*Shrugs* sure. Next time" }, emote = "shrug", finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d14_order_lower_easy", who = { factions = { "alife_deserters" } }, days = { 14, 9999 },
      stance = { "careful", "neutral" }, tab = "order", weight = 2, once = false, cooldownHours = 4,
      prompt = "Easy. Lower it. I'm not here for you",
      nodes = {
        start = { npc = { "Then what are you here for?", "That's what they all say" }, choices = {
          { text = "Passing through. That's it", go = "pass" },
          { text = "Looking for supplies, same as you", go = "supplies" },
          { text = "Nobody sent me. Nobody's hunting deserters", go = "hunt" } } },
        pass = { npc = { "Pass then. Fast" }, finish = { afterMs = 2500 } },
        supplies = { npc = { "Not here you're not. Move on" }, finish = { afterMs = 2500, mood = "cold" } },
        hunt = { npc = { "..you sure?", "*Lowers the rifle a little*" }, next = "hunt2" },
        hunt2 = { npc = { "We keep thinking someone's coming for us. MPs. Anybody. Nobody comes, huh" }, effect = { rep = 2 }, finish = { afterMs = 3500 } },
      },
    },
    {
      id = "military_d14_trade_meds", who = { blocs = { "military" } }, days = { 14, 60 },
      stance = { "friendly", "neutral" }, tab = "trade", weight = 2, once = false, cooldownHours = 24,
      prompt = "Want to trade medical stuff?",
      nodes = {
        start = { npc = { "Medical? Talk", "What have you got?" }, choices = {
          { text = "Painkillers for a box of 9mm", go = "pills", need = { item = "Base.Pills", count = 1 } },
          { text = "Disinfectant for food", go = "dis", need = { item = "Base.Disinfectant", count = 1 } },
          { text = "Nothing, just asking", go = "none" } } },
        pills = { npc = { "Yes. God yes. Here" }, effect = { take = { item = "Base.Pills", count = 1 }, give = { item = "Base.Bullets9mmBox", count = 1 }, rep = 2 }, finish = { afterMs = 2500 } },
        dis = { npc = { "Two cans for it. Deal?" }, effect = { take = { item = "Base.Disinfectant", count = 1 }, give = { item = "Base.TinnedBeans", count = 2 }, rep = 1 }, finish = { afterMs = 2500 } },
        none = { npc = { "Don't tease me like that" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d14_password", who = { blocs = { "military" } }, days = { 14, 9999 },
      stance = { "careful" }, tab = "ask", weight = 2, once = false, cooldownHours = 4,
      prompt = "Can I come closer?",
      nodes = {
        start = { npc = { "What's the word?", "Password. Now" }, choices = {
          { text = "I don't know any password", go = "nopass" },
          { text = "The vet who fixed your perimeter", go = "known", need = { flag = "military_vet_known" } },
          { text = "I'm the one who brought your medic meds", go = "known", need = { flag = "military_medic_friend" } },
          { text = "Uh.. freedom?", go = "guess" } } },
        nopass = { npc = { "Honest. Good. Stay at the cones, hands up, someone'll come out" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
        known = { npc = { "Oh, it's you. Okay, come in. Slow anyway, habit" }, effect = { rep = 1 }, finish = { afterMs = 3000, mood = "warm" } },
        guess = { npc = { "*Snorts* no. Stay right there and keep your hands up, comedian" }, finish = { afterMs = 2500 } },
      },
    },
    {
      id = "military_d14_coin_flip", who = { blocs = { "military" } }, days = { 14, 60 },
      stance = { "friendly", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 24,
      prompt = "Your squad split up?",
      nodes = {
        start = { npc = { "Half went south. Half stayed", "Yep. Like a bad divorce" }, next = "s2" },
        s2 = { npc = { "I flipped a coin. Honest to god. Heads I go, tails I stay" }, choices = {
          { text = "What was it?", go = "what" },
          { text = "Do you regret it?", go = "regret" } } },
        what = { npc = { "Heads. I stayed anyway. Turns out I just wanted to see what I'd hope for" }, emote = "smile", finish = { afterMs = 3500 } },
        regret = { npc = { "Every day. Doesn't matter which way, I'd regret it" }, finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d14_deserter_kid", who = { factions = { "alife_deserters" } }, days = { 14, 60 },
      stance = { "friendly" }, tab = "ask", weight = 1, once = false, cooldownHours = 48, minRep = 10,
      prompt = "Do you sleep okay? With what you did?",
      nodes = {
        start = { npc = { "With leaving?", "*Long pause*" }, next = "s2" },
        s2 = { npc = { "I sleep better than the guys who stayed. They're the ones dreaming about the fence" }, choices = {
          { text = "That's fair", go = "fair" },
          { text = "Some of them are still alive, you know", go = "alive" } } },
        fair = { npc = { "Yeah. It's not fair. But it's true" }, finish = { afterMs = 3000 } },
        alive = { npc = { "..still? Damn. Good for them. Don't tell them you saw me" }, emote = "look_away", finish = { afterMs = 3000 } },
      },
    },
    {
      id = "military_d14_deserter_pharmacy", who = { factions = { "alife_deserters" } }, days = { 14, 60 },
      stance = { "neutral", "friendly" }, tab = "task", weight = 2, once = false, cooldownHours = 48,
      prompt = "You guys need a hand with something?",
      nodes = {
        start = { npc = { "There's a house the dead won't leave. Got stuff we need inside. Clear it, we split", "Maybe. Got a job, if you've got the stomach" }, choices = {
          { text = "It's cleared. Where's my half?", go = "done", need = { taskDone = "clear_house" } },
          { text = "I'll clear it", go = "yes", effect = { task = { id = "clear_house", reward = "meds" } } },
          { text = "Why don't you do it?", go = "why" } } },
        why = { npc = { "Lost two guys there already. You're fresh, we're not" }, choices = {
          { text = "Fine. I'm in", go = "yes", effect = { task = { id = "clear_house", reward = "meds" } } },
          { text = "Pass", go = "no" } } },
        yes = { npc = { "Back door's jammed, go through the garage" }, finish = { afterMs = 2500 } },
        done = { npc = { "Huh. You're good. Here's your half" }, choices = {
          { text = "Pleasure", go = "paid", effect = { reward = "meds", rep = 3 } },
          { text = "Half? I did all of it", effect = { negotiate = { skill = "charm", dc = 5, win = "win", lose = "lose" } } } } },
        paid = { npc = { "Come back if you want more work. We pay. Usually" }, finish = { afterMs = 3000 } },
        win = { npc = { "Ha. Fine, fine. Take a box of rounds too, you earned it" }, effect = { reward = "meds", give = { item = "Base.Bullets9mmBox", count = 1 }, rep = 2 }, finish = { afterMs = 3000 } },
        lose = { npc = { "Half's half, friend. Don't get greedy around armed people" }, effect = { reward = "meds" }, finish = { afterMs = 3000, mood = "cold" } },
        no = { npc = { "Coward" }, finish = { afterMs = 2000, mood = "cold" } },
      },
    },
    {
      id = "military_d14_sf_job", who = { factions = { "alife_sf_detachment", "alife_delta_detachment" } }, days = { 14, 9999 },
      stance = { "careful", "neutral" }, tab = "task", weight = 2, once = false, cooldownHours = 72, minRep = 5,
      prompt = "You guys need anything?",
      nodes = {
        start = { npc = { "Eyes on a site. You blend in. We don't", "There's a place. We need a count. You're less conspicuous" }, choices = {
          { text = "Got your count", go = "done", need = { taskDone = "scout_outpost" } },
          { text = "Okay. Where?", go = "yes", effect = { task = { id = "scout_outpost", reward = "ammo_small" } } },
          { text = "What do I get?", go = "pay" } } },
        pay = { npc = { "Paid. Properly" }, choices = {
          { text = "Fine", go = "yes", effect = { task = { id = "scout_outpost", reward = "ammo_small" } } },
          { text = "No", go = "no" } } },
        yes = { npc = { "Marked. Don't get closer than you need to. Don't get seen" }, finish = { afterMs = 2500 } },
        done = { npc = { "Report" }, choices = {
          { text = "Here's everything I saw", go = "paid", effect = { reward = "ammo_small", rep = 3 } },
          { text = "Details cost extra. Your guys can't do this", effect = { negotiate = { skill = "charm", dc = 6, win = "win", lose = "lose" } } } } },
        paid = { npc = { "Good. Clean report" }, finish = { afterMs = 2500 } },
        win = { npc = { "*Almost smiles* fair. Take this. It's worth more than it looks" }, effect = { reward = "pistol_1911", rep = 2 }, finish = { afterMs = 3000 } },
        lose = { npc = { "You're not in a position to negotiate. Take the ammo" }, effect = { reward = "ammo_small" }, finish = { afterMs = 2500, mood = "cold" } },
        no = { npc = { "Then we didn't talk" }, finish = { afterMs = 2000 } },
      },
    },
    {
      id = "military_d14_militia_block", who = { factions = { "alife_road_militia" } }, days = { 14, 60 },
      stance = { "careful", "neutral" }, tab = "ask", weight = 2, once = false, cooldownHours = 12,
      prompt = "Why are you blocking the road?",
      nodes = {
        start = { npc = { "Raiders. Took a farm two miles back. We're not losing another", "Because last time we didn't, somebody's daughter didn't come home" }, choices = {
          { text = "Can I pass?", go = "pass" },
          { text = "Need another gun?", go = "gun" },
          { text = "That's not your call", go = "call" } } },
        pass = { npc = { "Show us your hands and your face, then yeah, go on" }, finish = { afterMs = 3000 } },
        gun = { npc = { "Always. Come by when you've got a day to spare" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        call = { npc = { "Whose is it then? Yours? You gonna stand here all night?" }, emote = "angry", finish = { afterMs = 3000, mood = "cold" } },
      },
    },
    {
      id = "military_d14_info_raid_farm", who = { blocs = { "military" } }, days = { 14, 60 },
      stance = { "friendly", "neutral" }, tab = "info", weight = 2, once = false, cooldownHours = 24,
      prompt = "Raiders hit a farm near {town}",
      nodes = {
        start = { npc = { "When?", "Survivors?" }, choices = {
          { text = "Last night. Some got out", go = "some" },
          { text = "Nobody. Nobody got out", go = "none" },
          { text = "Are you gonna do anything?", go = "plan_do" } } },
        some = { npc = { "Send them here. We'll make room. We always say that, but we'll actually do it" }, effect = { rep = 2 }, finish = { afterMs = 3000 } },
        none = { npc = { "*Closes eyes* damn it" }, emote = "sigh", effect = { rep = 1 }, finish = { afterMs = 2500 } },
        plan_do = { npc = { "With what? Six rifles and a truck on fumes? We'll double the watch. That's what we can do" }, emote = "angry", finish = { afterMs = 3500 } },
      },
    },
    {
      id = "military_d14_can_i_stay", who = { blocs = { "military" } }, days = { 14, 60 },
      stance = { "friendly" }, tab = "ask", weight = 1, once = false, cooldownHours = 48, minRep = 15,
      prompt = "Could I stay here a night?",
      nodes = {
        start = { npc = { "One night?", "*Looks you over*" }, next = "s2" },
        s2 = { npc = { "You've been good to us. One night. You take a watch shift like everybody" }, choices = {
          { text = "Deal", go = "deal" },
          { text = "Can't you just let me sleep?", go = "sleep" } } },
        deal = { npc = { "Second watch. Wake the next guy by kicking his boot, not by yelling" }, effect = { rep = 1 }, finish = { afterMs = 3000, mood = "warm" } },
        sleep = { npc = { "Nobody here just sleeps. That's how places like this die" }, finish = { afterMs = 3000 } },
      },
    },
  },
}
