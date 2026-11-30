return {
  bloc = "law",
  lines = {
    greet_stranger = {
      "Hold it right there", "You. Stop where you are", "Hands where I can see them",
      "Easy, friend, nice and slow", "Sheriff's office, who are you with?", "Whoa, slow down, let me see your hands",
      "Don't make me ask twice, who are you", "Stop! Stop, let me get a look at you", "You're not bit, are you?",
      "Hey, you from around {town}?", "Evening. Or whatever time it is now", "You armed? Course you are, everybody is",
      "Keep your distance and we'll get along fine", "Hey! Over here, slowly", "Name and where you're headed",
      "I'm not gonna hurt you, just stay right there", "Another live one, huh. Hi",
      "Slow down! Talk to me first", "Whoa. You alive? Say something"
    },
    greet_known = {
      "Oh it's you, {playerName}", "Back again? Good, means you're still breathing", "Hey {playerName}, didn't think I'd see you so soon",
      "You look like hell, come on over", "{playerName}, you keeping out of trouble?", "Figured you'd turn up",
      "Still kicking huh", "Look who it is", "Thought I recognised that walk",
      "Hey, good timing, I was about to head out", "You again! Alright, alright, what's up", "Glad you're not one of them yet",
      "Morning {playerName}. Is it morning?", "Ah, the regular", "There you are, I was wondering",
      "Well if it isn't {playerName}",
    },
    greet_friend = {
      "{playerName}! Damn, it's good to see you", "Get over here, you crazy bastard", "You made it! I was starting to worry",
      "*Smiles* There you are", "Hey hey, the one person I trust out here", "Sit down a sec, you look beat",
      "Every time you show up the day gets better", "I saved you some coffee, don't tell anyone", "If anyone's getting through this it's you",
      "You're a sight for sore eyes, honest to god", "Thought about you last night, hoped you were okay", "A real friend, rare thing these days",
      "Pull up a crate, {playerName}", "My favourite civilian! Don't let it go to your head", "Christ, you're alive! Come here",
      "Knew you'd make it back",
    },
    warn_lower_weapon = {
      "Lower the weapon. Now", "Put it down, put it DOWN!", "Point that somewhere else!",
      "Muzzle down or this goes bad fast", "Drop the {weapon}, I won't say it again", "Hey! Lower it, I'm not your enemy",
      "Easy with that thing, easy", "Barrel down, hands open, let's talk", "Keep pointing that at me and I stop being polite",
      "Lower it! I swear to god", "I've got people waiting on me, lower it", "Nobody needs to die today, put it down",
      "Weapon down, then we talk", "Don't do it, don't you fucking do it", "You want to talk? Lower it first",
      "That {weapon} stays pointed at the dirt, understand?", "I can see your finger on the trigger, take it off",
    },
    warn_back_off = {
      "Back off!", "That's close enough", "Stay back, I mean it",
      "One more step and we have a problem", "Get back! Back up!", "Give me some room, okay?",
      "Step away from the car", "Not one more step", "Back the hell up",
      "You're crowding me, move back", "Distance, please, I don't know you", "Stay on that side of the road",
      "Hey hey hey, back it up", "Don't come any closer, I'm warning you", "Turn around and walk the way you came",
      "This is your last warning, back off",
    },
    refuse_talk = {
      "Not now", "I'm working, move along", "No time, sorry",
      "Keep walking", "I don't talk to strangers anymore", "Leave it, I'm not in the mood",
      "Later, maybe", "We're done here", "Can't. Got eyes on the road",
      "Nope", "Go bother someone else", "Ask me tomorrow, if there is one",
      "I've got nothing to say to you", "Move along, nothing to see", "Not today, I'm running on two hours of sleep",
      "Talk to me when you've earned it",
    },
    bye = {
      "Stay safe out there", "Watch your corners", "Keep your head down",
      "Go on, git", "Don't get bit", "See you around, hopefully",
      "Lock your doors tonight", "Take care of yourself", "Alright, move along now",
      "Godspeed I guess", "Don't do anything stupid", "Get home before dark",
      "We never had this talk", "Be smart out there", "Later",
      "Check your six, always",
    },
    ask_supplies_yes = {
      "Here, take it, I've got a couple more", "Fine, but you owe me one", "Take it, don't make me regret it",
      "Alright. Just this once", "Here, don't tell my sergeant", "Yeah I can spare that",
      "Go on, take it, you need it more", "Sure, we look after our own", "Take it and keep moving",
      "Okay okay, here", "It's yours. Pay it forward", "Grab it before I change my mind",
      "Here, it's not much", "Take it, I'd want someone to do the same for me", "Shit, fine, here",
      "You look worse than I feel, take it",
    },
    ask_supplies_no = {
      "Can't, we're running on fumes", "No. That's evidence. Was evidence. Whatever, no", "Sorry, it's all spoken for",
      "I barely have enough for me", "Nope, not happening", "Ask me again when I'm not starving",
      "We don't hand out, we trade", "Can't spare it, I've got people", "If I gave stuff to everyone who asked I'd be dead",
      "No, and don't ask again", "I wish I could, honestly", "That's the last of it, sorry",
      "Earn it first", "You're asking the wrong cop", "Not a chance, friend",
      "I'd love to, I really would. I can't",
    },
    give_thanks = {
      "Thank you, really", "Damn, thanks, I owe you", "You didn't have to do that",
      "That means a lot", "Huh. A decent person. Thanks", "Appreciated, more than you know",
      "I'll remember this", "Thanks, partner", "God bless you, seriously",
      "That's gonna keep us going a while", "Shit, thank you", "You're alright, you know that?",
      "I won't forget it", "Faith in people, restored. A little", "Owe you one. A big one",
      "*Smiles* Thank you",
    },
    surrender_beg = {
      "Okay okay! I'm down, don't shoot!", "Please! I've got a family", "I give up! I give up!",
      "Don't, please, I'm just a cop", "Take it, take whatever you want", "I'm unarmed, see? See?!",
      "Wait! Wait, we can talk about this", "Please, I just want to go home", "I surrender, alright?! I surrender",
      "Not like this, please not like this", "I'm on the ground, I'm on the ground!", "Mercy, man, have some mercy",
      "I won't follow you, I swear", "Gun's down! It's down!", "Don't shoot, I'll do whatever you say",
      "Please.. I've seen enough people die",
    },
    surrender_comply = {
      "Alright, smart choice", "Hands on your head, interlock your fingers", "Good. Stay down",
      "Don't move, don't even breathe", "On your knees, slowly", "There we go, nobody has to get hurt",
      "Keep those hands up", "Kick the weapon over here", "Face the wall",
      "Now we can talk like people", "That's it, nice and easy", "Stay down and you walk away",
      "Smart. Real smart", "Good. Now breathe, nobody's shooting", "Hands flat, where I can see them",
      "Stay there and we all go home",
    },
    flee_panic = {
      "Fall back! FALL BACK!", "I'm out, I'm out!", "Fuck this, run!",
      "Too many, too many!", "Get to the car!", "Run! Don't look back!",
      "Nope, nope, nope", "Leave it, go!", "Back, back, back!",
      "Oh god, oh god", "We can't hold this!", "Everybody move!",
      "Screw the post, run!", "Retreat! Now!", "I'm not dying for this!",
      "Go go go, move your ass!",
    },
    hurt_pain = {
      "Agh! I'm hit!", "Son of a bitch!", "Ah fuck, that hurts",
      "I'm bleeding, I'm bleeding", "Shit! My arm!", "Oh god, that's bad",
      "I'm okay, I'm okay.. no I'm not", "Ow, damn it!", "Fuck! Officer down!",
      "Someone get me a bandage!", "Gah! Keep going, keep going", "That's gonna leave a mark",
      "Vest caught it.. I think", "Christ that burns!", "I can't feel my hand",
      "Hngh! Still standing",
    },
    help_me = {
      "Help! Somebody help!", "I need backup, anyone!", "Over here! Please!",
      "I can't hold them off!", "Requesting assistance! Anyone!", "Get them off me!",
      "Don't leave me here!", "Help me up, help me up!", "I'm pinned! Need help!",
      "Hey! Hey you! Help!", "Please, I can't do this alone", "Cover me, cover me!",
      "They're on me! HELP!", "Somebody, anybody!", "I'm out of ammo, help!",
      "Need a hand here, NOW!",
    },
    ally_down = {
      "Officer down! Officer down!", "No, no, no, stay with me!", "They got him!",
      "Damn it, she's down!", "Man down! Man down!", "We lost one!",
      "Shit, he's not moving", "Get to him! Cover him!", "Not you too, not you too",
      "Somebody check on them!", "Fuck! He had a kid!", "Keep it together, keep it together",
      "Partner's down! Partner's DOWN!", "Hold on buddy, hold on", "No! Get up, come on, get up!",
      "Drag them back, drag them back!",
    },
    taking_fire = {
      "Shots fired! Shots fired!", "Contact! Take cover!", "Get down!",
      "They're shooting at us!", "Behind the car! Move!", "Where's it coming from?!",
      "Taking fire, taking fire!", "Down, down, down!", "Shooter! Find the shooter!",
      "Cover! Now!", "Jesus, that was close!", "Keep your head down!",
      "Rounds incoming!", "Find cover, find cover!", "They've got us pinned!",
      "Return fire!",
    },
    reloading = {
      "Reloading!", "Changing mags!", "Cover me, I'm dry!",
      "Out! Reloading!", "Gimme a sec!", "Mag out!",
      "Last mag, make it count", "Loading, loading!", "Click.. shit, reloading!",
      "Swapping, cover!", "Shells, I need shells", "Hold them, I'm reloading",
      "Empty! Covering?", "Reload, reload!", "Two seconds, I need two seconds!",
      "Fresh mag, I'm up",
    },
    kill_confirm = {
      "Suspect down", "Got him", "Target's down",
      "That one's done", "He's not getting up", "Down and staying down",
      "Threat's down", "Christ.. got 'em", "One less",
      "Clear on this one", "Rest easy, whoever you were", "That's done",
      "Dropped him", "Stay down this time", "Clear! He's clear",
      "Got it. God help me, got it",
    },
    threat_spotted = {
      "Movement! Over there!", "Eyes up, we got company", "Contact front!",
      "Hostile, two o'clock!", "I see 'em, I see 'em", "Something's moving out there",
      "Heads up! Walkers!", "Got a group coming in", "Hold up, I saw something",
      "Check that window!", "Shapes in the trees", "Here they come",
      "Possible hostile, stay sharp", "Someone's watching us", "We're not alone",
      "Eyes on, eyes on!",
    },
    all_in_charge = {
      "Push! Push now!", "Everybody, on me! Go!", "Move in, move in!",
      "Go, go, go!", "Take them! Now!", "Breach! Breach!",
      "All units, advance!", "Hit 'em hard!", "Now! While they're reloading!",
      "Together! Forward!", "This is it, MOVE!", "For the county! Go!",
      "Stack up and push!", "Don't stop, keep moving!", "Now or never, GO!",
      "Everybody in, no hesitation!",
    },
    fear_break = {
      "I can't.. I can't do this anymore", "This isn't what I signed up for", "I don't wanna die out here",
      "Oh god, they're everywhere", "The academy didn't train us for this", "I'm done, I'm done",
      "Screw the badge, I'm out", "Mom.. I'm sorry mom", "My hands won't stop shaking",
      "We're all gonna die here", "No more, please, no more", "This is hell, this is actual hell",
      "I want to go home, I just want to go home", "Somebody tell me what to do!", "I can't breathe, I can't breathe",
      "Why won't they stay dead?!",
    },
    melee_taunt = {
      "Come on then!", "Stay down!", "You want some?!",
      "Back! Get back!", "Eat this!", "Night night",
      "Not today, freak", "Come at me!", "That's for my partner!",
      "You picked the wrong cop", "Lights out", "Get off me, get OFF!",
      "Down you go", "Again? Fine!", "Stop. Moving!",
      "Resisting, huh? Resist this",
    },
    idle_chatter = {
      "Still can't believe I used to write parking tickets", "My feet are killing me", "Remember coffee that wasn't burnt?",
      "I keep reaching for the radio, habit", "Quiet. Too quiet", "Wonder if anyone's still on dispatch",
      "I should've retired last spring", "My partner used to sing in the car, awful voice", "If I see one more walker in a uniform I'm gonna lose it",
      "I miss donuts. Go on, laugh", "This {season} is gonna be a bastard", "I used to know every name in {town}",
      "Day {day}. Still here", "Can't sleep, keep hearing sirens that aren't there", "You think the state's coming back?",
      "I gave a guy a ticket for jaywalking a month ago. Jaywalking", "Hand me that, would you",
      "Ever notice they don't blink?", "I keep my boots on when I sleep now",
    },
    visitor_arrive = {
      "Knock knock. Law's here, for what it's worth", "Hello the house! Sheriff's office!", "Easy, it's just a patrol",
      "Anybody home? We're friendly", "Just checking in on folks", "Didn't mean to spook you",
      "Doing rounds, wanted to see you're okay", "Mind if we stop a while?", "Hey there, it's me, don't shoot",
      "Patrol coming in, hold your fire!", "Just passing, thought I'd say hi", "Wellness check! Old habit",
      "It's alright, it's just me, the cop", "Saw your light, figured I'd check",
      "Friendly! Friendly, coming up the drive", "Hey neighbour, brought news, not trouble", "Don't shoot the messenger, it's me"
    },
    visitor_wait_gate = {
      "I'll wait out here", "Take your time, I'm not going anywhere", "I can wait at the gate, it's fine",
      "Not coming in unless you say so", "I'll keep watch while you decide", "Just open up when you're ready",
      "Standing right here, hands visible", "I get it. Trust is hard now", "No rush. Well, some rush, walkers",
      "I'll be by the road", "Holster's snapped, see? I'll wait", "Your house, your rules",
      "Gate's your call, I'll stand here", "If you're busy I can come back", "Waiting. Freezing, but waiting"
    },
    visitor_leave = {
      "Alright, I'll head out", "Thanks for having me", "Lock up behind me",
      "Gotta finish my rounds", "Stay safe in there", "I'll swing by again",
      "Back to it then", "Don't open for strangers", "Good place you got, keep it that way",
      "See you next patrol", "I'm off, keep your lights low", "Thanks for the chair, my back thanks you",
      "Back on the road, wish me luck", "Same time next week, if we're alive", "Keep that door barred, I mean it"
    },
    companion_follow_ack = {
      "Right behind you", "Copy, moving", "On you",
      "Lead the way", "Following", "Ten-four",
      "Roger that, I'm with you", "Got your six", "Alright, go, I'm coming",
      "Stay close, I'll cover", "Moving up", "Like old times, let's go",
      "On your six, partner", "Yep, coming", "Lead on, I'll watch the windows"
    },
    companion_hold_ack = {
      "Holding here", "Copy, I'll hold", "Staying put",
      "Got it, I'll watch this spot", "Holding position", "I'll be right here",
      "Ten-four, holding", "Don't be long", "Nobody gets past me",
      "Roger, holding", "I'll keep the door", "Holding. Hurry back",
      "Got this spot locked down", "Holding. Yell if you need me", "Nobody in, nobody out"
    },
    companion_idle = {
      "We good? We good", "Want me to check that building?", "I've got eyes on the road",
      "Quiet patrol, I like it", "You eat today? Eat something", "I'll take first watch",
      "Feels weird, having a partner again", "Hey, thanks for keeping me around", "My old partner would've liked you",
      "Smells like rain", "If you need to sleep, I've got it", "Still a cop, still on shift, I guess",
      "You ever think about after? Like, after after", "Boots are falling apart. Note to self", "Heard something earlier. Probably nothing. Probably"
    },
    radio_chatter = {
      "Any unit, any unit, come in", "Dispatch, this is.. never mind", "Anyone on this channel? Anyone?",
      "Static. Always static", "Unit four, you copy? Unit four?", "Repeat, roads north are blocked",
      "This is a public safety broadcast, stay indoors", "Officer needs assistance, anyone", "All units, avoid the main road",
      "Is anybody still out there?", "Signal's dying, battery's dying, everything's dying", "If you hear this, don't go near the cordon",
      "Ten-four.. nobody. Okay", "Post, come in, Post, please",
      "Anyone receiving, we have water and we have room", "Mayday, this is a civilian channel now, I guess", "Talking to myself again. Over"
    },
  },
  trees = {
    { id = "law_city_news_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 2, cooldownHours = 12,
      prompt = "What's going on around the city right now?",
      nodes = {
        start = { npc = { "Infected humans, don't get bitten, you'll turn into one of them, there is no law anymore, hit them in the head, those are not humans but monsters, they eat people, they can be killed" }, next = "ask" },
        ask = { npc = { "By the way have you seen any houses nearby with survivors?" }, choices = {
          { text = "No I have not", go = "no" },
          { text = "Yeah I did, there's some people around", go = "yes" },
          { text = "I heard something, not sure where exactly", go = "maybe" },
          { text = "You shouldn't play hero with all this going on", go = "hero" } } },
        no = { npc = { "Shit, they might be all dead at this point, this thing.. I heard it spreads in the air? Which means that we are either infected or- we are special!" }, next = "no2" },
        no2 = { npc = { "But shit, ain't no happy endings in Knox County. Remember that alright?" }, choices = {
          { text = "I will", go = "bye" },
          { text = "We'll make one", go = "bye" },
          { text = "We sure are special", go = "bye" } } },
        bye = { npc = { "*Smiles* I'm glad I met you, but I have to go now. In a world full of monsters, we do not differ" }, emote = "smile", finish = { afterMs = 3000, mood = "warm" } },
        yes = { npc = { "Good. Humans will be resources if this is a real apocalypse" }, effect = { rep = 2 }, finish = { afterMs = 3000 } },
        maybe = { npc = { "Alright, I'll look around" }, emote = "nod", finish = { afterMs = 3000 } },
        hero = { npc = { "Not all heroes wear capes, fuck it, we ball" }, emote = "laugh", finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_protocol_id_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 12,
      prompt = "Officer, am I in trouble or something?",
      nodes = {
        start = { npc = { "Depends. You got ID on you?", "Depends who's asking. Got some ID?" }, choices = {
          { text = "Here, take a look", go = "id" },
          { text = "Are you serious right now?", go = "serious" },
          { text = "Lost my wallet running from those things", go = "lost" },
          { text = "Go ask the dead guys for ID", go = "smart" } } },
        id = { npc = { "Alright {playerName}, you're clear. Weird that I still check, huh" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        serious = { npc = { "Dead serious. Procedure's the only thing keeping my hands from shaking" }, choices = {
          { text = "Okay, okay, here", go = "id" },
          { text = "Fair enough. You holding up?", go = "holding" } } },
        holding = { npc = { "No. But I'm still in uniform and the uniform says I check IDs, so" }, emote = "sigh", finish = { afterMs = 3000 } },
        lost = { npc = { "Course you did. Everybody did. Fine, go on, keep your hands out of your pockets" }, finish = { afterMs = 3000 } },
        smart = { npc = { "Hilarious. Keep moving before I find a reason to care" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_no_law_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Is there still any law out here?",
      nodes = {
        start = { npc = { "I.. honestly don't know. Dispatch went quiet this morning and nobody's picked up since" }, emote = "look_away", choices = {
          { text = "Then you're the law now", go = "now" },
          { text = "Why are you still wearing the uniform?", go = "uniform" },
          { text = "Go home to your family", go = "home" },
          { text = "Then help me stay alive", go = "help" } } },
        now = { npc = { "Me? I can't even keep my own street. But yeah. Somebody's got to pretend" }, effect = { rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        uniform = { npc = { "Because if I take it off I'm just a scared guy with a gun. People trust the shirt" }, finish = { afterMs = 3000 } },
        home = { npc = { "I tried. Phone just rings. I'm scared of what I'll find, okay?" }, emote = "sigh", choices = {
          { text = "Better to know than to wonder", go = "know" },
          { text = "I get it. I'm sorry", go = "sorry" } } },
        know = { npc = { "Yeah. Yeah, you're right. Tomorrow. I'll go tomorrow" }, effect = { memory = "law_d0_gohome" }, finish = { afterMs = 3000 } },
        sorry = { npc = { "Don't be. Just.. stay alive, alright?" }, finish = { afterMs = 3000, mood = "warm" } },
        help = { npc = { "Stay off the main roads, lock everything, don't open for anyone who won't talk. That's all I got" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_evac_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "Is there an evacuation going on?",
      nodes = {
        start = { npc = { "That's what they told us. Buses, a staging area, the whole speech. Then nothing" }, choices = {
          { text = "Where's the staging area?", go = "where" },
          { text = "So nobody's coming", go = "nobody" },
          { text = "Maybe the army's got it handled", go = "army" },
          { text = "Thanks for being straight with me", go = "thanks" } } },
        where = { npc = { "Nobody ever told us. The order to set it up never came, I'm not gonna make one up for you" }, finish = { afterMs = 3000 } },
        nobody = { npc = { "Not today. Maybe not this week. Plan like nobody's coming and you won't get your heart broken" }, emote = "sigh", finish = { afterMs = 3000 } },
        army = { npc = { "The army closed the roads. Out, not in. That should tell you how handled it is" }, finish = { afterMs = 2500, mood = "cold" } },
        thanks = { npc = { "Straight's all I've got left to give. Go on, get indoors" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_census_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "Why are you writing names down?",
      nodes = {
        start = { npc = { "Census. Who's alive, where they're holed up. Somebody's got to keep count" }, choices = {
          { text = "Put me down. {playerName}", go = "named" },
          { text = "Put me down as dead, nobody's looking for me", go = "dead" },
          { text = "None of your business where I sleep", go = "private" },
          { text = "How many names you got so far?", go = "count" } } },
        named = { npc = { "{playerName}. Got it. If somebody comes asking, I'll know you were alive today" }, effect = { rep = 3, memory = "law_census_named" }, finish = { afterMs = 3000, mood = "warm" } },
        dead = { npc = { "That's dark, friend. I'll put a question mark" }, finish = { afterMs = 3000 } },
        private = { npc = { "Fair. I didn't ask where, just who. Suit yourself" }, finish = { afterMs = 2500, mood = "cold" } },
        count = { npc = { "Too few. And I've been crossing more out than I've been adding" }, emote = "look_away", choices = {
          { text = "Keep counting, it matters", go = "matters" },
          { text = "Why bother then?", go = "bother" } } },
        matters = { npc = { "*Smiles* Thanks. Needed to hear that" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        bother = { npc = { "Because one day someone's gonna ask what happened to their mother, and I want an answer" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_stay_inside_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral" }, tab = "info", weight = 1, cooldownHours = 12,
      prompt = "What should I be doing right now?",
      nodes = {
        start = { npc = { "Stay inside. Lock the doors, cover the windows, fill every bathtub and pot with water while it still runs" }, choices = {
          { text = "Water? Why water?", go = "water" },
          { text = "What about the noise, should I fight them?", go = "noise" },
          { text = "I can't just sit and wait", go = "wait" } } },
        water = { npc = { "Because when the taps go dry, and they will, you've got days not weeks" }, finish = { afterMs = 3000 } },
        noise = { npc = { "Quiet beats brave. Sound brings them. One shot and you've got the whole block on your porch" }, finish = { afterMs = 3000 } },
        wait = { npc = { "Then move by day, alone or in twos, and never into a building you haven't watched first" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
      } },

    { id = "law_roadblock_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "neutral", "careful" }, tab = "order", weight = 1, cooldownHours = 6,
      prompt = "I need to get through the roadblock",
      nodes = {
        start = { npc = { "Nobody goes through. Orders", "Road's closed. Turn around" }, choices = {
          { text = "Whose orders? Nobody's answering the radio", go = "whose" },
          { text = "I'm on the job too, come on, let me by", go = "cop", need = { profession = "police" } },
          { text = "My family's on the other side, please", go = "nolet", effect = { negotiate = { skill = "charm", dc = 12, win = "let", lose = "nolet" } } },
          { text = "Fine, I'll go around", go = "around" } } },
        whose = { npc = { "Last orders I got. Until I get new ones, those are the orders" }, finish = { afterMs = 2500, mood = "cold" } },
        cop = { npc = { "Badge? .. Ah hell. Go. And you didn't see me let you" }, effect = { rep = 4, memory = "law_fellow_cop" }, finish = { afterMs = 3000, mood = "warm" } },
        let = { npc = { "Shit. Okay. Go, quick, before my partner turns around" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        nolet = { npc = { "I'm sorry. I really am. Not through here" }, emote = "look_away", finish = { afterMs = 2500, mood = "cold" } },
        around = { npc = { "Don't. The cordon past the trees shoots at anything that moves" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_bite_check_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "neutral", "careful" }, tab = "order", weight = 1, cooldownHours = 6,
      prompt = "Can I come a bit closer?",
      nodes = {
        start = { npc = { "Not yet. Roll up your sleeves, both arms, and turn around slow" }, choices = {
          { text = "Fine. Look, nothing", go = "clean" },
          { text = "I'm not showing you shit", go = "refuse" },
          { text = "I got scratched, it's nothing, really", go = "scratch" },
          { text = "You first, officer", go = "you" } } },
        clean = { npc = { "Okay. Okay good. Sorry, I had to. Last guy who said he was fine wasn't" }, effect = { rep = 3, memory = "law_checked_clean" }, finish = { afterMs = 3000, mood = "warm" } },
        refuse = { npc = { "Then stay where you are. I'm not having that conversation with a bullet" }, finish = { afterMs = 2500, mood = "cold" } },
        scratch = { npc = { "Scratched? Back up. Back UP. I'm sorry, I can't, I just can't" }, emote = "scared", finish = { afterMs = 2500, mood = "scared" } },
        you = { npc = { "*Laughs* Fair. There. Clean. Now you" }, emote = "laugh", choices = {
          { text = "Alright, here you go", go = "clean" },
          { text = "Nah, I'm good where I am", go = "refuse" } } },
      } },

    { id = "law_fellow_cop_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "You working alone out here?",
      nodes = {
        start = { npc = { "Partner's checking the houses up the road. Why, you offering?" }, choices = {
          { text = "I'm on the job too. Was off duty when it hit", go = "cop", need = { profession = "police" } },
          { text = "Did a tour overseas, I know how to watch a road", go = "vet", need = { profession = "veteran" } },
          { text = "Just asking. Feels safer near a uniform", go = "safer" },
          { text = "Your partner's been gone a while, huh", go = "partner" } } },
        cop = { npc = { "No shit? Then you know. Nothing in the manual for this, nothing" }, effect = { rep = 5, memory = "law_fellow_cop" }, next = "cop2" },
        cop2 = { npc = { "Keep your badge. Some folks still listen to it. For now" }, choices = {
          { text = "We should stick together", go = "stick" },
          { text = "Stay safe, brother", go = "bye" } } },
        stick = { npc = { "Maybe we should. Come find me if things go sideways" }, effect = { contact = "self", rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        vet = { npc = { "Good. Then you know not to bunch up. Thank you for your service and all that, I mean it" }, effect = { rep = 4, memory = "law_vet_known" }, finish = { afterMs = 3000, mood = "warm" } },
        safer = { npc = { "Don't count on it. Uniform draws more attention than it stops" }, finish = { afterMs = 3000 } },
        partner = { npc = { "Yeah.. yeah he has. He'll be back. He'll be back" }, emote = "look_away", finish = { afterMs = 3000 } },
        bye = { npc = { "You too. Watch the windows" }, finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_trusties_d0", who = { blocs = { "law" }, factions = { "alife_county_jail" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "What's with the guys in orange helping you?",
      nodes = {
        start = { npc = { "Trusties. Low level, short sentences. They're carrying sandbags instead of running. Mostly" }, choices = {
          { text = "You trust them?", go = "trust" },
          { text = "What happens to the rest of the cells?", go = "rest" },
          { text = "Smart. More hands", go = "smart" } } },
        trust = { npc = { "I trust that they're scared too. That's close enough today" }, finish = { afterMs = 3000 } },
        rest = { npc = { "Locked. Fed when we can. Don't ask me about tomorrow, I don't have a tomorrow plan" }, emote = "sigh", finish = { afterMs = 3000 } },
        smart = { npc = { "That's what I keep telling the sergeant. He keeps saying lawsuit. Lawsuit! From who?" }, emote = "laugh", finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_prison_hold_d0", who = { blocs = { "law" }, factions = { "alife_rosewood_corrections", "alife_county_jail" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "How's the prison holding up?",
      nodes = {
        start = { npc = { "The walls hold. The people inside them, that's another story" }, choices = {
          { text = "Are the inmates getting sick too?", go = "sick" },
          { text = "Why don't you just open the gates?", go = "open" },
          { text = "Need any help in there?", go = "help" } } },
        sick = { npc = { "One bites another, lights out, and by morning a whole tier's banging on the bars. Yeah" }, emote = "scared", finish = { afterMs = 3000 } },
        open = { npc = { "And let the men in there loose on {town}? Some of them earned those cells. I'm not god" }, choices = {
          { text = "Neither is a locked door", go = "door" },
          { text = "Fair enough", go = "fair" } } },
        door = { npc = { "*Sighs* I know. I know. I'm thinking about it every hour" }, effect = { memory = "law_prison_doubt" }, finish = { afterMs = 3000 } },
        fair = { npc = { "Thanks. Don't come near the gate, they'll shoot first and ID never" }, finish = { afterMs = 3000 } },
        help = { npc = { "Not unless you've got keys to a bigger prison. Just stay clear of the walls" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_srt_asset_d0", who = { blocs = { "law" }, factions = { "alife_ksp_srt" } }, days = { 0, 7 }, stance = { "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Who sent you in?",
      nodes = {
        start = { npc = { "State. In and out in a day, secure an asset, wait for pickup" }, choices = {
          { text = "What asset?", go = "asset" },
          { text = "And the pickup?", go = "pickup" },
          { text = "Sounds like they lied to you", go = "lied" } } },
        asset = { npc = { "Can't say. Doesn't matter now. Nobody's asking for it back" }, finish = { afterMs = 2500, mood = "cold" } },
        pickup = { npc = { "Six hours late. Twelve. Whatever. We hold the perimeter until somebody says otherwise" }, finish = { afterMs = 3000 } },
        lied = { npc = { "*Clenches jaw* Maybe. Doesn't change the job. Move along, civilian" }, emote = "angry", finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_trooper_radio_d0", who = { blocs = { "law" }, factions = { "alife_ksp_post" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 12,
      prompt = "Does your radio still work?",
      nodes = {
        start = { npc = { "Some. Post answers maybe one call in five. The other four are people screaming" }, choices = {
          { text = "What's the post saying?", go = "post" },
          { text = "Can you call for help for me?", go = "call" },
          { text = "Turn it off, that'd drive me crazy", go = "off" } } },
        post = { npc = { "Hold your roadblock, report numbers, don't engage crowds. Same three lines since yesterday" }, finish = { afterMs = 3000 } },
        call = { npc = { "I can call. I can't promise anyone picks up, and I can't promise who comes if they do" }, finish = { afterMs = 3000 } },
        off = { npc = { "If I turn it off I'm alone out here. Rather hear the screaming" }, emote = "look_away", finish = { afterMs = 3000 } },
      } },

    { id = "law_mint_d0", who = { blocs = { "law" }, factions = { "alife_vault_police" } }, days = { 0, 7 }, stance = { "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "You're not county. Who are you with?",
      nodes = {
        start = { npc = { "Federal. Mint police. And that's about all you get" }, choices = {
          { text = "Guarding what exactly?", go = "what" },
          { text = "Federal? So the government's still around?", go = "gov" },
          { text = "Fine, I'll mind my own", go = "mind" } } },
        what = { npc = { "Something nobody needs right now. Ironic, isn't it" }, finish = { afterMs = 2500, mood = "cold" } },
        gov = { npc = { "We got a phone call three days ago. Hold the vault. That's the government I know of" }, finish = { afterMs = 3000 } },
        mind = { npc = { "Good habit. Keep it" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_woods_d0", who = { blocs = { "law" }, factions = { "alife_conservation" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "Is it safer out in the woods?",
      nodes = {
        start = { npc = { "Fewer people means fewer of them. But the woods don't forgive you for being stupid" }, choices = {
          { text = "What do I need out there?", go = "need" },
          { text = "Do they follow you into the trees?", go = "follow" },
          { text = "You know the woods well, huh", go = "know" } } },
        need = { npc = { "Water you can boil, a fire you can hide, and a way to see who's coming before they see you" }, finish = { afterMs = 3000 } },
        follow = { npc = { "They follow noise. A twig, a cough, a gunshot. In the woods everything echoes" }, finish = { afterMs = 3000 } },
        know = { npc = { "Twenty years writing fishing tickets. Never thought it'd be a survival course" }, emote = "smile", effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_city_county_d0", who = { blocs = { "law" }, factions = { "alife_louisville_police", "alife_jefferson_police" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Can't the city and county guys work together on this?",
      nodes = {
        start = { npc = { "*Snorts* You'd think. Turns out the end of the world doesn't cancel a twenty year grudge" }, choices = {
          { text = "That's insane", go = "insane" },
          { text = "Who's in the wrong?", go = "wrong" },
          { text = "Maybe it's time to talk to them", go = "talk" } } },
        insane = { npc = { "Yep. People die on the line between us because nobody wants to cross it first" }, emote = "sigh", finish = { afterMs = 3000 } },
        wrong = { npc = { "Them. Obviously. Ask them and they'll say us. That's the problem" }, emote = "laugh", finish = { afterMs = 3000 } },
        talk = { npc = { "You go talk to them then. Tell them we've got shells and they've got fuel" }, effect = { memory = "law_city_county_go" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_who_charge_d0", who = { blocs = { "law" }, factions = { "alife_sheriff", "alife_police" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Who's in charge around here?",
      nodes = {
        start = { npc = { "The sheriff, last I checked. Then his chief deputy. Then me, God help us" }, choices = {
          { text = "Where's the sheriff now?", go = "where" },
          { text = "What do you need from people like me?", go = "need" },
          { text = "Nobody's in charge, man", go = "nobody" } } },
        where = { npc = { "Holding the courthouse road with whoever stayed. Don't go there unannounced" }, finish = { afterMs = 3000 } },
        need = { npc = { "Stay put, stay quiet, tell us if you see a house with live people in it. That's all" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
        nobody = { npc = { "Maybe. But while I'm wearing this, I'm going to act like somebody is" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_task_oldlady_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral" }, tab = "task", weight = 2, cooldownHours = 2,
      prompt = "Need a hand with anything?",
      nodes = {
        start = { npc = { "Maybe. Got a call before the lines died. Old woman, alone, nobody ever went" }, choices = {
          { text = "I'll check on her", go = "take", need = { notFlag = "law_t_oldlady" }, effect = { task = { id = "find_person" }, memory = "law_t_oldlady" } },
          { text = "Still looking for her house", go = "active", need = { taskActive = "find_person" } },
          { text = "I found her place. Here's what was left", go = "done", need = { taskDone = "find_person", notFlag = "law_t_oldlady_paid" } },
          { text = "Not right now", go = "no" } } },
        take = { npc = { "Thank you. I marked it. If she's.. if she's not okay, bring me something of hers. Anything" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        active = { npc = { "Take your time. Just, you know, not too much time" }, finish = { afterMs = 3000 } },
        done = { npc = { "*Takes it slowly* Okay. Okay, at least someone went. That counts for something" }, emote = "sigh", choices = {
          { text = "Whatever you can spare", go = "pay" },
          { text = "That wasn't easy. I think it's worth more", go = "pay", effect = { negotiate = { skill = "charm", dc = 10, win = "paybig", lose = "payless" } } },
          { text = "Keep it. Didn't do it for pay", go = "free" } } },
        pay = { npc = { "Here. Food. It's what I've got" }, effect = { reward = "food_small", memory = "law_t_oldlady_paid" }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "Yeah. You're right. Take the box, I'll find more" }, effect = { reward = "ammo_small", memory = "law_t_oldlady_paid" }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "Don't push it. Food's all I can do and it's more than most would" }, effect = { reward = "food_small", memory = "law_t_oldlady_paid" }, finish = { afterMs = 2500, mood = "cold" } },
        free = { npc = { "*Smiles* There's still a few of you left. Take this anyway, I insist" }, effect = { reward = "food_small", rep = 5, memory = "law_t_oldlady_paid" }, finish = { afterMs = 3000, mood = "warm" } },
        no = { npc = { "Sure. She's probably fine. Probably" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_task_bandages_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "task", weight = 2, cooldownHours = 2,
      prompt = "You look like you've got a problem",
      nodes = {
        start = { npc = { "My partner took a bad fall going through a window. Not a bite, swear to god. I need bandages" }, choices = {
          { text = "I'll find you some", go = "take", need = { notFlag = "law_t_band" }, effect = { task = { id = "fetch_item", item = "Base.Bandage", count = 3 }, memory = "law_t_band" } },
          { text = "Still looking", go = "active", need = { taskActive = "fetch_item" } },
          { text = "Got your bandages", go = "done", need = { taskDone = "fetch_item", notFlag = "law_t_band_paid" } },
          { text = "Not a bite? You sure?", go = "sure" } } },
        sure = { npc = { "I watched it happen. Glass, not teeth. Please" }, emote = "scared", choices = {
          { text = "Okay. Three bandages, I'm on it", go = "take", need = { notFlag = "law_t_band" }, effect = { task = { id = "fetch_item", item = "Base.Bandage", count = 3 }, memory = "law_t_band" } },
          { text = "Sorry. Can't risk it", go = "no" } } },
        take = { npc = { "Three should do. Hurry, he's pale" }, finish = { afterMs = 3000 } },
        active = { npc = { "He's still breathing. Hurry" }, finish = { afterMs = 3000 } },
        done = { npc = { "Oh thank god. You might've just saved him" }, emote = "smile", choices = {
          { text = "What can you give me for it?", go = "pay" },
          { text = "A life's worth more than a box of shells, right?", go = "pay", effect = { negotiate = { skill = "charm", dc = 12, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "Take a box. Nine mil" }, effect = { reward = "ammo_small", memory = "law_t_band_paid", rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "You're right. Take his sidearm, he can't hold it anyway. Bring it back if he lives, ha" }, effect = { reward = "pistol_m9", memory = "law_t_band_paid", rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "It is. But a box is what I can give. Sorry" }, effect = { reward = "ammo_small", memory = "law_t_band_paid" }, finish = { afterMs = 3000 } },
        no = { npc = { "Yeah. Yeah, I'd say the same" }, emote = "look_away", finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_task_clear_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral" }, tab = "task", weight = 1, cooldownHours = 2,
      prompt = "Is there anything I can do to help?",
      nodes = {
        start = { npc = { "There's a house up the block. Family I knew. They didn't come out and now something's banging in there" }, choices = {
          { text = "I'll clear it", go = "take", need = { notFlag = "law_t_clear0" }, effect = { task = { id = "clear_house" }, memory = "law_t_clear0" } },
          { text = "Working on it", go = "active", need = { taskActive = "clear_house" } },
          { text = "It's done. Quiet now", go = "done", need = { taskDone = "clear_house", notFlag = "law_t_clear0_paid" } },
          { text = "Why don't you do it?", go = "why" } } },
        why = { npc = { "Because I coached their kid's ball team. I can't. I just can't" }, emote = "look_away", choices = {
          { text = "I'll do it", go = "take", need = { notFlag = "law_t_clear0" }, effect = { task = { id = "clear_house" }, memory = "law_t_clear0" } },
          { text = "Sorry, not my mess", go = "no" } } },
        take = { npc = { "Thank you. Be quick and be quiet. Marked it for you" }, finish = { afterMs = 3000 } },
        active = { npc = { "Still banging. You'll hear it" }, finish = { afterMs = 3000 } },
        done = { npc = { "*Nods slowly* Thank you. I'll bury them tomorrow" }, emote = "nod", choices = {
          { text = "I'll take whatever you've got", go = "pay" },
          { text = "Rough job. You got anything better?", go = "pay", effect = { negotiate = { skill = "charm", dc = 12, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "Shells. Use them on anything that comes for you" }, effect = { reward = "ammo_small", memory = "law_t_clear0_paid", rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "Take my backup piece. I won't need two. Don't make me regret it" }, effect = { reward = "pistol_m9", memory = "law_t_clear0_paid", rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "Better? Pal, I just asked you to kill my neighbours. Take the box" }, effect = { reward = "ammo_small", memory = "law_t_clear0_paid" }, finish = { afterMs = 2500, mood = "cold" } },
        no = { npc = { "Right. Nobody's mess. That's how it all fell apart" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_trade_ammo_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral" }, tab = "trade", weight = 1, cooldownHours = 6,
      prompt = "You got any ammo to trade?",
      nodes = {
        start = { npc = { "Nine mil, maybe a box. What've you got?" }, choices = {
          { text = "Two cans of beans for a box", go = "beans", need = { item = "Base.TinnedBeans", count = 2 }, effect = { take = { item = "Base.TinnedBeans", count = 2 }, give = { item = "Base.Bullets9mmBox", count = 1 } } },
          { text = "Three bandages?", go = "band", need = { item = "Base.Bandage", count = 3 }, effect = { take = { item = "Base.Bandage", count = 3 }, give = { item = "Base.Bullets9mmBox", count = 1 } } },
          { text = "A pack of smokes", go = "smokes", need = { item = "Base.CigarettePack", count = 1 }, effect = { take = { item = "Base.CigarettePack", count = 1 }, give = { item = "Base.Bullets9mmBox", count = 1 } } },
          { text = "Nothing, just asking", go = "nothing" } } },
        beans = { npc = { "Deal. Haven't eaten since yesterday, don't tell anyone" }, finish = { afterMs = 3000, mood = "warm" } },
        band = { npc = { "Done. Bandages go faster than bullets lately" }, finish = { afterMs = 3000, mood = "warm" } },
        smokes = { npc = { "Oh you beautiful bastard. Deal, deal" }, emote = "laugh", finish = { afterMs = 3000, mood = "warm" } },
        nothing = { npc = { "Then don't waste my time asking about guns, it makes people nervous" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_trade_info_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "trade", weight = 1, cooldownHours = 12,
      prompt = "What would you want for some information?",
      nodes = {
        start = { npc = { "Depends what you want to know. And coffee. I'd sell my mother for real coffee" }, choices = {
          { text = "Here's some coffee. Where's safe to scavenge?", go = "coffee", need = { item = "Base.Coffee2", count = 1 }, effect = { take = { item = "Base.Coffee2", count = 1 }, reward = "info" } },
          { text = "Chocolate do it?", go = "choc", need = { item = "Base.Chocolate", count = 1 }, effect = { take = { item = "Base.Chocolate", count = 1 }, reward = "info" } },
          { text = "What if I just ask nicely?", go = "nope", effect = { negotiate = { skill = "charm", dc = 14, win = "freebie", lose = "nope" } } } } },
        coffee = { npc = { "Oh god, it smells like a Monday. Okay, here's what I know" }, emote = "smile", finish = { afterMs = 3000, mood = "warm" } },
        choc = { npc = { "Close enough. Alright, listen" }, finish = { afterMs = 3000 } },
        freebie = { npc = { "Ha. Fine, you got an honest face. Here" }, effect = { reward = "info" }, finish = { afterMs = 3000, mood = "warm" } },
        nope = { npc = { "Nice doesn't fill a cup. Come back with something" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_ask_food_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Could you spare some food?",
      nodes = {
        start = { npc = { "Food? Hah. Let me look", "We're not a soup kitchen.. what do you need" }, choices = {
          { text = "Anything, please, I'm starving", go = "one" },
          { text = "I'll pay you back, I promise", go = "two", need = { rep = 10 } },
          { text = "I can work for it", go = "work" },
          { text = "Never mind", go = "never" } } },
        one = { npc = { "Here. One can. Eat it slow, don't puke it up" }, effect = { give = { item = "Base.TinnedBeans", count = 1 } }, finish = { afterMs = 3000, mood = "warm" } },
        two = { npc = { "You I believe. Two cans, and you do pay me back, {playerName}" }, effect = { give = { item = "Base.TinnedBeans", count = 2 }, memory = "law_owes_food" }, finish = { afterMs = 3000, mood = "warm" } },
        work = { npc = { "Ask me about the houses up the road. There's always a job" }, finish = { afterMs = 3000 } },
        never = { npc = { "Pride's a luxury, friend. Remember that" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_needs_batteries_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "trade", weight = 1, cooldownHours = 12,
      prompt = "You look like you need something",
      nodes = {
        start = { npc = { "Batteries. This radio's the only line I've got to anybody and it's dying" }, choices = {
          { text = "Here, take two", go = "give", need = { item = "Base.Battery", count = 2 }, effect = { take = { item = "Base.Battery", count = 2 } } },
          { text = "What's it worth to you?", go = "worth" },
          { text = "Haven't got any, sorry", go = "none" } } },
        give = { npc = { "You have no idea. Here, take this, fair's fair" }, effect = { reward = "ammo_small", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        worth = { npc = { "A box of shells. More if you're good at haggling" }, choices = {
          { text = "Deal, here", go = "give", need = { item = "Base.Battery", count = 2 }, effect = { take = { item = "Base.Battery", count = 2 } } },
          { text = "A radio's worth more than a box, come on", go = "give", need = { item = "Base.Battery", count = 2 }, effect = { take = { item = "Base.Battery", count = 2 }, negotiate = { skill = "charm", dc = 12, win = "more", lose = "give" } } },
          { text = "I'll keep an eye out", go = "none" } } },
        more = { npc = { "Ugh. Fine. Box and some bandages. Don't tell my sergeant I got hustled" }, effect = { reward = "ammo_small", give = { item = "Base.Bandage", count = 2 }, rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        none = { npc = { "If you find some, you know where I am" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_lower_weapon_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "neutral", "careful" }, tab = "order", weight = 2, cooldownHours = 1,
      prompt = "Easy, I'm not looking for trouble",
      nodes = {
        start = { npc = { "Then lower the {weapon}. Slowly", "Great. Then that {weapon} points at the ground. Slowly" }, choices = {
          { text = "Okay. It's down", go = "down", effect = { rep = 3, memory = "law_lowered" } },
          { text = "You first", go = "you" },
          { text = "I'm not armed, look", go = "unarmed", need = { unarmed = true } },
          { text = "No", go = "no" } } },
        down = { npc = { "Thank you. Hands where I can see them and we're good. See? Easy" }, emote = "nod", finish = { afterMs = 3000, mood = "warm" } },
        you = { npc = { "I've got a badge, you've got a {weapon}. Guess which one of us blinks" }, choices = {
          { text = "Fine. Lowering it", go = "down", effect = { rep = 2, memory = "law_lowered" } },
          { text = "We both lower on three", go = "three" },
          { text = "Not happening", go = "no" } } },
        three = { npc = { "*Exhales* Okay. One.. two.. three. There. Was that so hard?" }, effect = { rep = 3, memory = "law_lowered" }, finish = { afterMs = 3000, mood = "warm" } },
        unarmed = { npc = { "Oh. Okay, sorry. Jumpy. Everybody's jumpy" }, effect = { rep = 2 }, finish = { afterMs = 3000 } },
        no = { npc = { "Then back away. Slowly. Don't make me do this" }, emote = "angry", finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_npc_surrender_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful", "hostile" }, tab = "order", weight = 1, cooldownHours = 6,
      prompt = "Drop it, officer. Hands up",
      nodes = {
        start = { npc = { "You're making a big mistake", "Whoa whoa, you really want to do this?" }, choices = {
          { text = "Hands up. Now", go = "up", need = { armed = true }, effect = { surrender = true, rep = -10, factionRep = -5 } },
          { text = "I don't wanna hurt you, I just need your ammo", go = "ammo", need = { armed = true } },
          { text = "Relax, I'm kidding", go = "kid" } } },
        up = { npc = { "Okay! Okay. They're up. Take what you want and go" }, emote = "scared", choices = {
          { text = "Toss me your ammo", go = "rob", effect = { give = { item = "Base.Bullets9mmBox", count = 1 }, rep = -10, factionRep = -10, memory = "law_robbed" } },
          { text = "Just stay put till I'm gone", go = "leave" } } },
        ammo = { npc = { "Then you ask, you idiot. You don't point" }, choices = {
          { text = "Fine. Can I have some?", go = "ask" },
          { text = "I'm asking with this", go = "up", effect = { surrender = true, rep = -10, factionRep = -5 } } } },
        ask = { npc = { "No. But I'd have thought about it if you didn't start like that" }, finish = { afterMs = 2500, mood = "cold" } },
        rob = { npc = { "There. You'll remember my face. I'll remember yours" }, finish = { afterMs = 2500, mood = "hostile" } },
        leave = { npc = { "Go. Just go" }, finish = { afterMs = 2500, mood = "scared" } },
        kid = { npc = { "Kidding. Real funny. Real fucking funny. Get out of here" }, emote = "angry", effect = { rep = -3 }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_player_surrender_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful", "hostile" }, tab = "order", weight = 1, cooldownHours = 1,
      prompt = "I give up, don't shoot!",
      nodes = {
        start = { npc = { "Hands on your head! On your knees! Do it!" }, choices = {
          { text = "Okay, okay, I'm down", go = "down", effect = { rep = 2 } },
          { text = "I didn't do anything!", go = "didnt" },
          { text = "Are you arresting me?", go = "arrest" } } },
        down = { npc = { "Good. Stay there. ..Alright, get up. You're not under arrest, there's no jail to put you in" }, next = "go" },
        go = { npc = { "Just don't give me a reason next time, understand?" }, choices = {
          { text = "Understood", go = "ok" },
          { text = "You scared the shit out of me", go = "scared" } } },
        ok = { npc = { "Go on then" }, finish = { afterMs = 3000 } },
        scared = { npc = { "Join the club. Everybody's scared, I'm just the one with a gun" }, finish = { afterMs = 3000 } },
        didnt = { npc = { "Then you've got nothing to worry about. Knees!" }, choices = {
          { text = "Fine, fine, knees", go = "down" } } },
        arrest = { npc = { "And put you where? Just stay down a second while I think" }, next = "down" },
      } },

    { id = "law_contact_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "How do I find you again?",
      nodes = {
        start = { npc = { "Why would you want to?", "Depends. Why?" }, choices = {
          { text = "In case I see something you should know", go = "know" },
          { text = "Feels good knowing a cop's nearby", go = "good" },
          { text = "Forget it", go = "forget" } } },
        know = { npc = { "Fair. I run this stretch mornings. If I'm not here, I'm dead or I'm back at the station" }, effect = { contact = "self", rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        good = { npc = { "*Smiles* Don't get used to it. But okay, here's where I'll be" }, effect = { contact = "self" }, finish = { afterMs = 3000, mood = "warm" } },
        forget = { npc = { "Alright then" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_where_live_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Where are you holed up?",
      nodes = {
        start = { npc = { "Why do you want to know?", "Nice try. Who's asking?" }, choices = {
          { text = "So I know where to run if it gets bad", go = "run", need = { rep = 15 } },
          { text = "I've got nowhere to go", go = "nowhere" },
          { text = "Just making conversation", go = "convo" } } },
        run = { npc = { "You've been decent to me. Here. Don't bring trouble to the door" }, effect = { contact = "home", rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        nowhere = { npc = { "Then find somewhere with a lock and two exits. I can't take strays, I'm sorry" }, emote = "sigh", finish = { afterMs = 3000 } },
        convo = { npc = { "Make conversation about the weather then" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_heli_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 12,
      prompt = "Did you hear that helicopter?",
      nodes = {
        start = { npc = { "Yeah. Didn't land. Never lands. Just circles and leaves" }, choices = {
          { text = "Maybe it's looking for survivors", go = "looking" },
          { text = "It's pulling them in, isn't it", go = "pulling" },
          { text = "Can we signal it?", go = "signal" } } },
        looking = { npc = { "Then it's looking real hard and finding nothing. Same as me" }, finish = { afterMs = 3000 } },
        pulling = { npc = { "Every pass. Half the street follows it like a parade. Stay inside when it's up" }, finish = { afterMs = 3000 } },
        signal = { npc = { "Tried. Flare, waving, screaming. It didn't even slow down" }, emote = "sigh", finish = { afterMs = 3000 } },
      } },

    { id = "law_family_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "Do you have family?",
      nodes = {
        start = { npc = { "Wife's at home in {town}. I keep telling myself she locked the door", "Two kids. They're with their mom. I hope" }, choices = {
          { text = "Why aren't you with them?", go = "why" },
          { text = "I'm sure they're okay", go = "okay" },
          { text = "Mine are gone", go = "gone" } } },
        why = { npc = { "Because I swore an oath and right now that's the only thing I'm sure about. And it's killing me" }, emote = "look_away", finish = { afterMs = 3000 } },
        okay = { npc = { "You can't be sure. But thanks for saying it" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        gone = { npc = { "Shit. I'm sorry. I'm really sorry" }, emote = "sigh", effect = { rep = 2 }, finish = { afterMs = 3000 } },
      } },

    { id = "law_radio_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 12,
      prompt = "What's the emergency broadcast saying?",
      nodes = {
        start = { npc = { "Stay indoors, avoid contact with the sick, wait for instructions. They've been waiting a while" }, choices = {
          { text = "Do you believe it?", go = "believe" },
          { text = "What instructions are you getting?", go = "you" } } },
        believe = { npc = { "I believe the guy reading it is scared shitless. Hear his voice crack at the end? Every time" }, finish = { afterMs = 3000 } },
        you = { npc = { "Same as you. Except mine come with a gun and a quota of people I'm supposed to save" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_looters_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "What are you doing about the looters?",
      nodes = {
        start = { npc = { "Nothing. Taking food isn't looting anymore. Taking TVs, that's just stupid" }, choices = {
          { text = "So it's a free-for-all now?", go = "free" },
          { text = "I took some stuff from a store", go = "confess" },
          { text = "Somebody should stop them", go = "stop" } } },
        free = { npc = { "No. Hurt somebody for it and you'll find out I still care about that" }, finish = { afterMs = 3000 } },
        confess = { npc = { "*Laughs* Did you pay? No? Good. Dead people don't need beans" }, emote = "laugh", finish = { afterMs = 3000, mood = "warm" } },
        stop = { npc = { "With what jail? Look around you" }, emote = "sigh", finish = { afterMs = 3000 } },
      } },

    { id = "law_first_shot_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "You okay? You look shaken",
      nodes = {
        start = { npc = { "I shot a man today. A neighbour. He was already.. one of them. I knew his kids" }, emote = "look_away", choices = {
          { text = "He wasn't your neighbour anymore", go = "wasnt" },
          { text = "Want to talk about it?", go = "talk" },
          { text = "Get used to it", go = "used" } } },
        wasnt = { npc = { "I know. I know that. My hands don't" }, effect = { rep = 2 }, finish = { afterMs = 3000 } },
        talk = { npc = { "He was wearing his church shirt. That's what I keep seeing. The shirt" }, choices = {
          { text = "You did what you had to", go = "had" },
          { text = "Sit with me a minute", go = "sit" } } },
        had = { npc = { "Yeah. Thanks. Seriously" }, effect = { rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        sit = { npc = { "*Sighs* Yeah. Okay. Just a minute" }, effect = { rep = 5, memory = "law_sat_with" }, finish = { afterMs = 3000, mood = "warm" } },
        used = { npc = { "I hope I never do" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_gunstore_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "Where can I find guns around here?",
      nodes = {
        start = { npc = { "I'm not telling a stranger that", "You're asking a cop where the guns are. Bold" }, choices = {
          { text = "I'm not a stranger anymore", go = "known", need = { rep = 20 } },
          { text = "I need to protect my family", go = "notell", effect = { negotiate = { skill = "charm", dc = 14, win = "tell", lose = "notell" } } },
          { text = "Fair enough", go = "fair" } } },
        known = { npc = { "No, you're not. Alright. Here's what I know, don't make me regret it" }, effect = { reward = "info" }, finish = { afterMs = 3000, mood = "warm" } },
        tell = { npc = { "Okay. I believe you. Here" }, effect = { reward = "info" }, finish = { afterMs = 3000 } },
        notell = { npc = { "Everybody's got a family. Not everybody tells the truth about them" }, finish = { afterMs = 2500, mood = "cold" } },
        fair = { npc = { "Melee's quieter anyway. Remember that" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_curfew_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "neutral", "careful" }, tab = "order", weight = 1, cooldownHours = 12,
      prompt = "Am I allowed to be out here?",
      nodes = {
        start = { npc = { "Curfew's at dusk. I can't enforce it but I'm asking. Nicely, for now" }, choices = {
          { text = "I'll be in by dark", go = "dark", effect = { rep = 2 } },
          { text = "You can't tell me where to go", go = "cant" },
          { text = "Why dusk?", go = "why" } } },
        dark = { npc = { "Appreciate it. Makes my night simpler" }, finish = { afterMs = 3000, mood = "warm" } },
        cant = { npc = { "Nope. But I can tell you what I find out here after dark, and you won't sleep" }, finish = { afterMs = 2500, mood = "cold" } },
        why = { npc = { "Because anything moving after dark is either one of them or someone up to no good. I can't tell which" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_last_call_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "What was the last call you got?",
      nodes = {
        start = { npc = { "Domestic disturbance. Guy biting his wife. We thought it was a domestic, can you believe it" }, choices = {
          { text = "What happened?", go = "what" },
          { text = "That's how it started everywhere", go = "every" } } },
        what = { npc = { "My partner pulled him off her. Got bit for it. The rest you can guess" }, emote = "look_away", finish = { afterMs = 3000 } },
        every = { npc = { "Yeah. Thousands of calls just like it. We were so damn slow" }, emote = "sigh", finish = { afterMs = 3000 } },
      } },

    { id = "law_cells_d0", who = { blocs = { "law" }, factions = { "alife_county_jail", "alife_rosewood_corrections" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "Are you letting the prisoners out?",
      nodes = {
        start = { npc = { "That's the question, isn't it. Leave them and they starve. Open up and some of them hunt" }, choices = {
          { text = "Let the small-timers go", go = "small" },
          { text = "Keep them all locked", go = "lock" },
          { text = "Not your call anymore", go = "call" } } },
        small = { npc = { "That's what I'm leaning. Sort by sentence, open by row. Like it's a fucking DMV" }, effect = { memory = "law_cells_small" }, finish = { afterMs = 3000 } },
        lock = { npc = { "And who brings them water when I'm gone? You?" }, emote = "angry", finish = { afterMs = 2500, mood = "cold" } },
        call = { npc = { "It's exactly my call. That's what's keeping me up" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_drive_d0", who = { blocs = { "law" } }, days = { 0, 7 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "Is it safe to drive anywhere?",
      nodes = {
        start = { npc = { "Main roads are jammed with wrecks and the noise of an engine pulls them in from blocks away" }, choices = {
          { text = "So walk?", go = "walk" },
          { text = "What about the back roads?", go = "back" } } },
        walk = { npc = { "Walk short, drive long. And never park where you can't pull straight out" }, finish = { afterMs = 3000 } },
        back = { npc = { "Better. Until you hit a roadblock nobody's manning anymore, and then you're stuck in the open" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_city_news_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 2, cooldownHours = 12,
      prompt = "What's going on around the city right now?",
      nodes = {
        start = { npc = { "City? There's no city. There's {town} and it's full of dead people walking to the grocery store like nothing happened" }, choices = {
          { text = "You sound like you've seen it up close", go = "close" },
          { text = "Any people left in there?", go = "people" },
          { text = "Where's the rest of your department?", go = "dept" } } },
        close = { npc = { "I walked my old beat yesterday. Mrs Carver was still at her bus stop. Still waiting. Still hungry" }, emote = "look_away", finish = { afterMs = 3000 } },
        people = { npc = { "Some. Upstairs, behind boards. They don't answer the door anymore, not even for a badge" }, finish = { afterMs = 3000 } },
        dept = { npc = { "Home, dead, or out there wearing the uniform and moaning. Take your pick" }, emote = "sigh", choices = {
          { text = "And you?", go = "you" },
          { text = "I'm sorry", go = "sorry" } } },
        you = { npc = { "Me? I'm the idiot who's still out here asking questions. Like you" }, emote = "laugh", finish = { afterMs = 3000, mood = "warm" } },
        sorry = { npc = { "Yeah. Me too" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_abandoned_post_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 2, cooldownHours = 24,
      prompt = "Shouldn't you be at your post?",
      nodes = {
        start = { npc = { "Post's gone. I left. Took the cruiser and drove till the tank ran dry", "There's no post. There's a car with the doors open and blood on the seat" }, choices = {
          { text = "You did what you had to", go = "had" },
          { text = "You ran out on people who needed you", go = "ran" },
          { text = "Where were you headed?", go = "where" } } },
        had = { npc = { "Tell that to the guy I left at the barricade. He was screaming for me to wait" }, emote = "look_away", choices = {
          { text = "Would you have saved him?", go = "saved" },
          { text = "He'd have done the same", go = "same" } } },
        saved = { npc = { "No. I'd have died next to him. That's the math, and I hate it" }, finish = { afterMs = 3000 } },
        same = { npc = { "Maybe. Thanks. Doesn't help, but thanks" }, effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        ran = { npc = { "*Flinches* Yeah. I did. You want to arrest me for it? Be my guest" }, emote = "angry", effect = { rep = -2 }, finish = { afterMs = 2500, mood = "cold" } },
        where = { npc = { "Home. Didn't make it. Turned out the road home was the worst place to be" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_dispatch_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 12,
      prompt = "Anyone still on the radio?",
      nodes = {
        start = { npc = { "Day {day} and it's been dead for most of them. Some nights I hear a carrier tone and I just sit there listening" }, choices = {
          { text = "Maybe somebody's trying", go = "trying" },
          { text = "Keep the batteries for something useful", go = "useful" },
          { text = "Let me listen", go = "listen" } } },
        trying = { npc = { "Or it's a radio sitting in an empty car broadcasting to nobody. Like me" }, finish = { afterMs = 3000 } },
        useful = { npc = { "Like what? A flashlight to see how alone I am? ..Okay, fair" }, emote = "laugh", finish = { afterMs = 3000 } },
        listen = { npc = { "*Hands it over* There. Hear it? That hum. That's the sound of nobody coming" }, emote = "sigh", finish = { afterMs = 3000 } },
      } },

    { id = "law_uniform_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Why are you still wearing the uniform?",
      nodes = {
        start = { npc = { "It's the only clean shirt I've got. Also.. habit. Also people still hesitate before they shoot a cop" }, choices = {
          { text = "Or they shoot you first", go = "first" },
          { text = "Do you still feel like a cop?", go = "feel" },
          { text = "Looks good on you", go = "good" } } },
        first = { npc = { "Yeah, that's starting to happen too. Maybe I'll switch to flannel" }, finish = { afterMs = 3000 } },
        feel = { npc = { "I feel like a guy who knows how to clear a room. Same thing, minus the paperwork" }, finish = { afterMs = 3000 } },
        good = { npc = { "*Laughs* Smells like a week of fear-sweat. But thanks" }, emote = "laugh", effect = { rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_prison_fell_d7", who = { blocs = { "law" }, factions = { "alife_rosewood_corrections", "alife_corrections_remnants", "alife_county_jail" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "What happened at the prison?",
      nodes = {
        start = { npc = { "We lost the east tier first. Then the yard. Then the gate. I opened cells on the way out, god help me" }, emote = "look_away", choices = {
          { text = "Which cells?", go = "which" },
          { text = "You gave them a chance", go = "chance" },
          { text = "So who's in there now?", go = "who" } } },
        which = { npc = { "Didn't check. Just ran down the row hitting buttons. Some of those men.. I'll find out what I did, one day" }, finish = { afterMs = 3000 } },
        chance = { npc = { "I gave some of them a chance. I gave some of them {town}" }, emote = "sigh", finish = { afterMs = 3000 } },
        who = { npc = { "The ones who didn't want to leave. They're the ones you should worry about" }, effect = { memory = "law_knows_yard" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_srt_stranded_d7", who = { blocs = { "law" }, factions = { "alife_ksp_srt" } }, days = { 7, 14 }, stance = { "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Your team still waiting for extraction?",
      nodes = {
        start = { npc = { "Extraction's a story we tell the new guy. There's two of us. There was eight" }, choices = {
          { text = "What happened to the other six?", go = "six" },
          { text = "What now then?", go = "now" },
          { text = "You could use a third", go = "third" } } },
        six = { npc = { "Doorway. Stairwell. Bad mag. Two who walked off in the night. Same as anywhere" }, finish = { afterMs = 3000 } },
        now = { npc = { "We do what we know. Clear, hold, move. Repeat till something changes" }, finish = { afterMs = 3000 } },
        third = { npc = { "Could. Don't know you. Ask me again when I've seen you move" }, effect = { memory = "law_srt_offer" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_trooper_left_d7", who = { blocs = { "law" }, factions = { "alife_ksp_post" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Why'd you leave the roadblock?",
      nodes = {
        start = { npc = { "Post called us in. Then the post stopped calling. Then the post was a building full of dead troopers" }, choices = {
          { text = "Jesus", go = "jesus" },
          { text = "So you're on your own now", go = "own" } } },
        jesus = { npc = { "Didn't help them either" }, emote = "sigh", finish = { afterMs = 3000 } },
        own = { npc = { "Me and the car. The car's got half a tank and a shotgun. That's my department" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_guilt_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "Do you think you did the right thing?",
      nodes = {
        start = { npc = { "About what? Leaving? Shooting? Not shooting? Pick one, I've got a list" }, choices = {
          { text = "Any of it", go = "any" },
          { text = "Doesn't matter, you're alive", go = "alive" },
          { text = "Tell me about the worst one", go = "worst" } } },
        any = { npc = { "Some days yes. Today no. Ask me tomorrow" }, finish = { afterMs = 3000 } },
        alive = { npc = { "That's the thing. Alive feels like the thing I'm guilty of" }, emote = "look_away", finish = { afterMs = 3000 } },
        worst = { npc = { "A kid. Maybe sixteen. Not bit, just scared, pointing a rifle at me. I didn't shoot. He did. Missed" }, next = "worst2" },
        worst2 = { npc = { "And I keep thinking, what if he didn't miss. And worse, what if I had shot" }, choices = {
          { text = "You made the human call", go = "human" },
          { text = "Next time, shoot", go = "shoot" } } },
        human = { npc = { "*Smiles weakly* Yeah. Human. Hold on to that word for me" }, effect = { rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        shoot = { npc = { "Maybe. That's the part that scares me, that you might be right" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_task_partner_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "task", weight = 2, cooldownHours = 2,
      prompt = "You need help with something?",
      nodes = {
        start = { npc = { "My partner went into a house three days ago to grab supplies. Never came out. I.. I couldn't go in after him" }, choices = {
          { text = "I'll go see", go = "take", need = { notFlag = "law_t_partner7" }, effect = { task = { id = "find_person" }, memory = "law_t_partner7" } },
          { text = "Haven't been yet", go = "active", need = { taskActive = "find_person" } },
          { text = "I found him. Here's his tag", go = "done", need = { taskDone = "find_person", notFlag = "law_t_partner7_paid" } },
          { text = "Three days? He's gone, man", go = "gone" } } },
        gone = { npc = { "I know. I just need to know HOW. Please" }, choices = {
          { text = "Okay. I'll go", go = "take", need = { notFlag = "law_t_partner7" }, effect = { task = { id = "find_person" }, memory = "law_t_partner7" } },
          { text = "I can't, sorry", go = "no" } } },
        take = { npc = { "Marked it. If he's one of them.. you do it. Don't let him walk around like that" }, finish = { afterMs = 3000 } },
        active = { npc = { "Still there? I see that window every time I close my eyes" }, finish = { afterMs = 3000 } },
        done = { npc = { "*Holds it a long time* Thank you. Thank you for going in" }, emote = "cry", choices = {
          { text = "Anything you can spare would help", go = "pay" },
          { text = "That wasn't pretty in there. I earned more than a box", go = "pay", effect = { negotiate = { skill = "charm", dc = 12, win = "paybig", lose = "payless" } } },
          { text = "Keep it. Remember him", go = "free" } } },
        pay = { npc = { "Take the box. He'd want it used" }, effect = { reward = "ammo_small", memory = "law_t_partner7_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "Take his sidearm. It should go to somebody who went back for him" }, effect = { reward = "pistol_m9", memory = "law_t_partner7_paid", rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "I know what it was like. I can't give you what I haven't got. Box. Sorry" }, effect = { reward = "ammo_small", memory = "law_t_partner7_paid" }, finish = { afterMs = 3000 } },
        free = { npc = { "I will. Take this anyway, please, before I break down in front of you" }, effect = { reward = "food_small", rep = 8, memory = "law_t_partner7_paid" }, finish = { afterMs = 3000, mood = "warm" } },
        no = { npc = { "Yeah. Nobody can" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_task_shells_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral" }, tab = "task", weight = 1, cooldownHours = 2,
      prompt = "What do you need most right now?",
      nodes = {
        start = { npc = { "Shells. Twelve gauge. I've got the gun, I've got the will, I've got four shells" }, choices = {
          { text = "I'll find you two boxes", go = "take", need = { notFlag = "law_t_shells7" }, effect = { task = { id = "fetch_item", item = "Base.ShotgunShellsBox", count = 2 }, memory = "law_t_shells7" } },
          { text = "Still hunting for them", go = "active", need = { taskActive = "fetch_item" } },
          { text = "Two boxes, as promised", go = "done", need = { taskDone = "fetch_item", notFlag = "law_t_shells7_paid" } },
          { text = "Good luck with that", go = "no" } } },
        take = { npc = { "Gun stores are picked clean, try farmhouses. Every farmer had a box under the sink" }, finish = { afterMs = 3000 } },
        active = { npc = { "Four shells. Still four. Hurry" }, finish = { afterMs = 3000 } },
        done = { npc = { "Oh you beauty. Okay, I owe you" }, emote = "smile", choices = {
          { text = "What's it worth?", go = "pay" },
          { text = "I risked my neck for those. Let's talk real pay", go = "pay", effect = { negotiate = { skill = "charm", dc = 13, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "Meds. Not many. Enough for a bad night" }, effect = { reward = "meds", memory = "law_t_shells7_paid", rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "Fine. Fine! Take the .45. It's heavy and I never liked it anyway" }, effect = { reward = "pistol_1911", memory = "law_t_shells7_paid", rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "Nice try. Meds, and be happy about it" }, effect = { reward = "meds", memory = "law_t_shells7_paid" }, finish = { afterMs = 3000 } },
        no = { npc = { "Thanks for nothing" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_task_station_d7", who = { blocs = { "law" }, factions = { "alife_police", "alife_sheriff", "alife_county_law_remnants", "alife_ksp_post" } }, days = { 7, 14 }, stance = { "friendly", "neutral" }, tab = "task", weight = 1, cooldownHours = 2,
      prompt = "Got any work for me?",
      nodes = {
        start = { npc = { "There's a crowd of them pressed around the station. Our old station. I want back in, there's still stuff in the locker" }, choices = {
          { text = "I'll thin them out", go = "take", need = { notFlag = "law_t_kill7" }, effect = { task = { id = "kill_zeds", count = 15 }, memory = "law_t_kill7" } },
          { text = "Still working on it", go = "active", need = { taskActive = "kill_zeds" } },
          { text = "Your station's clear enough now", go = "done", need = { taskDone = "kill_zeds", notFlag = "law_t_kill7_paid" } },
          { text = "What's in the locker?", go = "locker" } } },
        locker = { npc = { "Spare vest, a box or two, my kid's drawing taped inside the door. Don't laugh" }, choices = {
          { text = "Not laughing. I'll clear it", go = "take", need = { notFlag = "law_t_kill7" }, effect = { task = { id = "kill_zeds", count = 15 }, memory = "law_t_kill7" } },
          { text = "Not worth dying over", go = "no" } } },
        take = { npc = { "Fifteen or so. Hit the ones near the doors first. And watch the roof" }, finish = { afterMs = 3000 } },
        active = { npc = { "Still hear them? I do" }, finish = { afterMs = 3000 } },
        done = { npc = { "*Grins* Okay. Okay! Let's go home. Sort of" }, emote = "smile", choices = {
          { text = "Pay me in ammo", go = "pay" },
          { text = "That was a lot of dead. Make it worth it", go = "pay", effect = { negotiate = { skill = "charm", dc = 12, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "A box from the locker, fair and square" }, effect = { reward = "ammo_small", memory = "law_t_kill7_paid", rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "Take the spare piece from the armoury. Department-issue. Don't sell it to anyone stupid" }, effect = { reward = "pistol_m9", memory = "law_t_kill7_paid", rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "It's a box. Department budget, ha" }, effect = { reward = "ammo_small", memory = "law_t_kill7_paid" }, finish = { afterMs = 3000 } },
        no = { npc = { "Fair. Nothing's worth it anymore, is it" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_task_daughter_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "task", weight = 1, cooldownHours = 2,
      prompt = "Something's eating at you, huh",
      nodes = {
        start = { npc = { "My daughter's running a fever. It's not a bite. I'd know. I need pills, anything for fever" }, choices = {
          { text = "I'll find some medicine", go = "take", need = { notFlag = "law_t_med7" }, effect = { task = { id = "medicine" }, memory = "law_t_med7" } },
          { text = "Still searching", go = "active", need = { taskActive = "medicine" } },
          { text = "Here, this should help her", go = "done", need = { taskDone = "medicine", notFlag = "law_t_med7_paid" } },
          { text = "You sure it's not a bite?", go = "sure" } } },
        sure = { npc = { "I checked every inch of her. Twice. Please don't make me say it again" }, emote = "angry", choices = {
          { text = "Okay. I'll find meds", go = "take", need = { notFlag = "law_t_med7" }, effect = { task = { id = "medicine" }, memory = "law_t_med7" } },
          { text = "Sorry. Good luck", go = "no" } } },
        take = { npc = { "Pharmacies are stripped. Try bathrooms. Everybody's got old pills in a bathroom" }, finish = { afterMs = 3000 } },
        active = { npc = { "Still hot. Still sleeping a lot. Please" }, finish = { afterMs = 3000 } },
        done = { npc = { "Oh god. Thank you. You don't know.. thank you" }, emote = "cry", choices = {
          { text = "Glad I could help", go = "pay" },
          { text = "Those weren't easy to find", go = "pay", effect = { negotiate = { skill = "charm", dc = 10, win = "paybig", lose = "payless" } } } } },
        pay = { npc = { "Here. Food. And my word, whatever that's worth now" }, effect = { reward = "food_small", memory = "law_t_med7_paid", rep = 6 }, finish = { afterMs = 3000, mood = "warm" } },
        paybig = { npc = { "You're right. Take a box of shells too, I'll manage" }, effect = { reward = "ammo_small", give = { item = "Base.TinnedBeans", count = 1 }, memory = "law_t_med7_paid", rep = 6 }, finish = { afterMs = 3000, mood = "warm" } },
        payless = { npc = { "I know. This is all I've got. I swear it is" }, effect = { reward = "food_small", memory = "law_t_med7_paid", rep = 3 }, finish = { afterMs = 3000 } },
        no = { npc = { "*Turns away* Right" }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_trade_meds_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "trade", weight = 1, cooldownHours = 6,
      prompt = "Want to trade?",
      nodes = {
        start = { npc = { "Shells for antibiotics. Bullets for bandages. That's my whole store" }, choices = {
          { text = "Antibiotics for a box of shells", go = "anti", need = { item = "Base.Antibiotics", count = 1 }, effect = { take = { item = "Base.Antibiotics", count = 1 }, give = { item = "Base.ShotgunShellsBox", count = 1 } } },
          { text = "Four bandages for a box of nine mil", go = "band", need = { item = "Base.Bandage", count = 4 }, effect = { take = { item = "Base.Bandage", count = 4 }, give = { item = "Base.Bullets9mmBox", count = 1 } } },
          { text = "What do you need most?", go = "need" },
          { text = "Nothing today", go = "bye" } } },
        anti = { npc = { "That might save a life. Deal" }, finish = { afterMs = 3000, mood = "warm" } },
        band = { npc = { "Done, and you got the better end of that" }, finish = { afterMs = 3000, mood = "warm" } },
        need = { npc = { "Anything that stops bleeding or fever. Guns I've got. Being alive to use them, less so" }, finish = { afterMs = 3000 } },
        bye = { npc = { "Offer stands" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_trade_smokes_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral" }, tab = "trade", weight = 1, cooldownHours = 12,
      prompt = "You smoke?",
      nodes = {
        start = { npc = { "Quit six years ago. Started again on day two. You got some?" }, choices = {
          { text = "A pack, for a flashlight", go = "torch", need = { item = "Base.CigarettePack", count = 1 }, effect = { take = { item = "Base.CigarettePack", count = 1 }, give = { item = "Base.HandTorch", count = 1 } } },
          { text = "A pack, for whatever you think is fair", go = "fair", need = { item = "Base.CigarettePack", count = 1 }, effect = { take = { item = "Base.CigarettePack", count = 1 }, reward = "food_small" } },
          { text = "Those things'll kill you", go = "kill" } } },
        torch = { npc = { "Deal. Batteries are in. Mostly charged" }, finish = { afterMs = 3000, mood = "warm" } },
        fair = { npc = { "Fair? Here, food. And my eternal love" }, emote = "laugh", finish = { afterMs = 3000, mood = "warm" } },
        kill = { npc = { "*Laughs* Get in line" }, emote = "laugh", finish = { afterMs = 3000 } },
      } },

    { id = "law_trade_fuel_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "trade", weight = 1, cooldownHours = 12,
      prompt = "You need fuel for that car?",
      nodes = {
        start = { npc = { "The cruiser's on fumes. Half a can would get me somewhere that isn't here" }, choices = {
          { text = "Here's a full can", go = "can", need = { item = "Base.PetrolCan", count = 1 }, effect = { take = { item = "Base.PetrolCan", count = 1 }, reward = "ammo_small", rep = 3 } },
          { text = "Where would you go?", go = "where" },
          { text = "Don't have any", go = "none" } } },
        can = { npc = { "Hell yes. Here, take this, and if you ever need a ride I'm your cab" }, effect = { contact = "self" }, finish = { afterMs = 3000, mood = "warm" } },
        where = { npc = { "Honestly? Don't know. Just away. Away's a direction" }, finish = { afterMs = 3000 } },
        none = { npc = { "Nobody does. Every tank in {town} is dry" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_lower_weapon_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "neutral", "careful" }, tab = "order", weight = 2, cooldownHours = 1,
      prompt = "Hey, I'm friendly",
      nodes = {
        start = { npc = { "Friendly people don't walk up with a {weapon} in their hands. Lower it or leave", "I've seen what friendly does now. Lower it" }, choices = {
          { text = "Fine, it's down. See?", go = "down", effect = { rep = 3, memory = "law_lowered" } },
          { text = "I'm keeping it, but it's pointed at the ground", go = "ground" },
          { text = "I don't have one", go = "unarmed", need = { unarmed = true } },
          { text = "Make me", go = "make" } } },
        down = { npc = { "Okay. Okay. Sorry. Last friendly guy took my partner's boots" }, finish = { afterMs = 3000, mood = "warm" } },
        ground = { npc = { "Finger off the trigger. I'm watching it. Alright. Talk" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
        unarmed = { npc = { "Oh. Then why's my heart going like that. Sorry. Come closer, slow" }, effect = { rep = 2 }, finish = { afterMs = 3000 } },
        make = { npc = { "I'm not making anything. I'm backing away, and if you follow, I stop backing" }, emote = "angry", finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_test_gun_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Why are you looking at me like that?",
      nodes = {
        start = { npc = { "Question for you. If I handed you my gun right now, what would you do with it?" }, choices = {
          { text = "Hand it back", go = "back" },
          { text = "Keep it. I need one", go = "keep" },
          { text = "Why would you do that?", go = "why" },
          { text = "Shoot you with it, obviously", go = "joke" } } },
        back = { npc = { "*Studies you* Huh. I believe you. Okay, you can stay a minute" }, effect = { rep = 5, memory = "law_test_passed" }, finish = { afterMs = 3000, mood = "warm" } },
        keep = { npc = { "Honest. Not smart, but honest. I'll take honest" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
        why = { npc = { "I wouldn't. I just wanted to see your face when you thought about it" }, finish = { afterMs = 3000 } },
        joke = { npc = { "That supposed to be funny? Back up. Now" }, emote = "angry", effect = { rep = -5 }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_raiders_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 12,
      prompt = "Have you seen raiders around here?",
      nodes = {
        start = { npc = { "Seen them? I arrested half of them last year. Now they've got my old shotgun and a truck" }, choices = {
          { text = "Where do they hang out?", go = "where" },
          { text = "How do I avoid them?", go = "avoid" },
          { text = "Can you do anything about it?", go = "do_n" } } },
        where = { npc = { "Wherever there's food and nobody shooting back. Don't go looking" }, finish = { afterMs = 3000 } },
        avoid = { npc = { "Move at dawn, never on the main road, and if you see a car parked across a lane, turn around" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
        do_n = { npc = { "Like what, write them a citation? Two of me against a truckful of them" }, emote = "sigh", finish = { afterMs = 3000 } },
      } },

    { id = "law_heli_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 12,
      prompt = "That helicopter keeps coming back",
      nodes = {
        start = { npc = { "It's dragging them across the county. Every pass, a hundred more follow it straight through somebody's yard" }, choices = {
          { text = "Who's flying it?", go = "who" },
          { text = "What do I do when it comes?", go = "do_n" } } },
        who = { npc = { "Army, news, some rich asshole, does it matter? It doesn't land. It doesn't help" }, emote = "angry", finish = { afterMs = 3000 } },
        do_n = { npc = { "Get inside, get upstairs, kill the lights. Don't move till the noise is gone" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_where_live_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Where are you staying these days?",
      nodes = {
        start = { npc = { "Here and there", "Wherever the door locks" }, choices = {
          { text = "Come on, I've been straight with you", go = "tell", need = { rep = 20 } },
          { text = "I'm not going to rob you", go = "rob" },
          { text = "Alright, keep your secrets", go = "fine" } } },
        tell = { npc = { "Alright. Here. If you see smoke from that direction, come running, please" }, effect = { contact = "home", rep = 2 }, finish = { afterMs = 3000, mood = "warm" } },
        rob = { npc = { "That's what the last guy said. Maybe next time" }, finish = { afterMs = 2500, mood = "cold" } },
        fine = { npc = { "Thanks for not pushing. That's rare" }, effect = { rep = 1 }, finish = { afterMs = 3000 } },
      } },

    { id = "law_ask_supplies_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "I'm out of everything. Can you help?",
      nodes = {
        start = { npc = { "Everybody's out of everything", "Join the club. What do you need" }, choices = {
          { text = "Just a bandage, I'm bleeding", go = "band" },
          { text = "Some water", go = "water" },
          { text = "Food, I'll pay you back", go = "food", need = { rep = 15 } } } },
        band = { npc = { "Christ, let me see. Here, keep pressure on it" }, effect = { give = { item = "Base.Bandage", count = 1 }, rep = 1 }, finish = { afterMs = 3000, mood = "warm" } },
        water = { npc = { "One bottle. Don't drink it all at once, your stomach'll hate you" }, effect = { give = { item = "Base.WaterBottle", count = 1 } }, finish = { afterMs = 3000, mood = "warm" } },
        food = { npc = { "For you, yeah. Here. Pay it forward if you can't pay it back" }, effect = { give = { item = "Base.CannedCorn", count = 2 } }, finish = { afterMs = 3000, mood = "warm" } },
      } },

    { id = "law_npc_hungry_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "trade", weight = 1, cooldownHours = 12,
      prompt = "When did you last eat?",
      nodes = {
        start = { npc = { "Day before yesterday. Half a can of dog food. Don't look at me like that" }, choices = {
          { text = "Here, take this", go = "give", need = { item = "Base.TinnedBeans", count = 1 }, effect = { take = { item = "Base.TinnedBeans", count = 1 }, rep = 6 } },
          { text = "What'll you give me for a can?", go = "sell", need = { item = "Base.TinnedBeans", count = 1 } },
          { text = "Sorry, I'm in the same boat", go = "same" } } },
        give = { npc = { "You.. thank you. Here, I know something you'll want to hear" }, effect = { reward = "info" }, finish = { afterMs = 3000, mood = "warm" } },
        sell = { npc = { "Shells. Two. Last ones I can spare" }, choices = {
          { text = "Deal", go = "deal", effect = { take = { item = "Base.TinnedBeans", count = 1 }, reward = "ammo_small" } },
          { text = "Forget it, just take it", go = "give", effect = { take = { item = "Base.TinnedBeans", count = 1 }, rep = 6 } } } },
        deal = { npc = { "Fair trade. Thanks" }, finish = { afterMs = 3000 } },
        same = { npc = { "Then good luck to both of us" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_badge_cop_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "You still carry your badge?",
      nodes = {
        start = { npc = { "Yeah. Can't bring myself to toss it. Why, you looking for one?" }, choices = {
          { text = "Got mine right here. Couldn't toss it either", go = "cop", need = { profession = "police" } },
          { text = "I served. Kept my tags, same thing", go = "vet", need = { profession = "veteran" } },
          { text = "Seems heavy for a piece of tin", go = "tin" } } },
        cop = { npc = { "*Laughs* Look at us. Two cops and no precinct. Want to split a can and pretend it's a donut?" }, effect = { rep = 6, memory = "law_fellow_cop" }, choices = {
          { text = "Hell yes", go = "donut" },
          { text = "Rain check, I've got to move", go = "later" } } },
        donut = { npc = { "*Smiles* Best shift I've had in a week" }, effect = { rep = 3 }, finish = { afterMs = 3000, mood = "warm" } },
        later = { npc = { "Hold you to that, officer" }, finish = { afterMs = 3000, mood = "warm" } },
        vet = { npc = { "Yeah. Same thing. You know what it's like when the people who sent you stop answering" }, effect = { rep = 4, memory = "law_vet_known" }, finish = { afterMs = 3000, mood = "warm" } },
        tin = { npc = { "It's heavier than it looks. Trust me" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_player_surrender_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful", "hostile" }, tab = "order", weight = 1, cooldownHours = 1,
      prompt = "Don't shoot, I'm surrendering!",
      nodes = {
        start = { npc = { "Keep your hands up! I don't have cuffs, I have a gun, that's the whole system now" }, choices = {
          { text = "Hands are up, I swear", go = "up", effect = { rep = 2 } },
          { text = "Take what you want, just let me go", go = "take" },
          { text = "Please, I've got nobody left", go = "nobody" } } },
        up = { npc = { "Good. Now why were you sneaking up on me?" }, choices = {
          { text = "I wasn't sneaking, I was scared", go = "scared" },
          { text = "I thought you were one of them", go = "them" } } },
        scared = { npc = { "*Lowers it a little* Yeah. Yeah, me too. Alright, go. Slowly" }, finish = { afterMs = 3000 } },
        them = { npc = { "Do I moan? Do I shuffle? Don't answer that. Go on, get" }, emote = "laugh", finish = { afterMs = 3000 } },
        take = { npc = { "I'm not robbing you, Jesus. I'm a cop. Was. Just walk away" }, finish = { afterMs = 3000 } },
        nobody = { npc = { "*Sighs* Neither do I. Hands down. Go on" }, effect = { rep = 2 }, finish = { afterMs = 3000 } },
      } },

    { id = "law_npc_surrender_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful", "hostile" }, tab = "order", weight = 1, cooldownHours = 6,
      prompt = "Hands up. Drop the gun",
      nodes = {
        start = { npc = { "Take it. Take it, I'm tired of being scared", "You know what? Fine. Fine!" }, choices = {
          { text = "On your knees", go = "knees", need = { armed = true }, effect = { surrender = true, rep = -8 } },
          { text = "Give me your food and walk", go = "food", need = { armed = true }, effect = { surrender = true, give = { item = "Base.TinnedBeans", count = 1 }, rep = -12, factionRep = -8, memory = "law_robbed" } },
          { text = "Relax. I just needed you to listen", go = "listen" } } },
        knees = { npc = { "*Kneels* Done. Now what? You gonna shoot a guy who's already given up?" }, choices = {
          { text = "No. Just stay there", go = "stay" },
          { text = "Get out of my sight", go = "out" } } },
        stay = { npc = { "Staying. Christ" }, finish = { afterMs = 2500, mood = "scared" } },
        out = { npc = { "Gladly" }, effect = { flee = true }, finish = { afterMs = 2500, mood = "scared" } },
        food = { npc = { "There. Hope it chokes you" }, finish = { afterMs = 2000, mood = "hostile" } },
        listen = { npc = { "With a gun on me? You've got a funny way of asking" }, effect = { rep = -4 }, finish = { afterMs = 2500, mood = "cold" } },
      } },

    { id = "law_courthouse_rumour_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "Is anybody holding out at the courthouse?",
      nodes = {
        start = { npc = { "Clerks. A deputy. They barred the doors and won't open for anybody, not even me" }, choices = {
          { text = "What are they doing in there?", go = "doing" },
          { text = "Have they got supplies?", go = "supplies" } } },
        doing = { npc = { "Last I heard, filing. Death certificates. I wish I was joking" }, finish = { afterMs = 3000 } },
        supplies = { npc = { "Vending machines and a basement pantry. Don't get ideas, the deputy's got a rifle and nothing to lose" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_quarantine_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "info", weight = 1, cooldownHours = 24,
      prompt = "Is the army still holding the roads?",
      nodes = {
        start = { npc = { "Holding? They're shooting anything that comes near the line. People, them, a dog. I watched it" }, choices = {
          { text = "Did you try talking to them?", go = "talk" },
          { text = "So we're walled in", go = "walled" } } },
        talk = { npc = { "Through a bullhorn, from a quarter mile out. They told me to turn around. Nicely, the first time" }, finish = { afterMs = 3000 } },
        walled = { npc = { "Like a zoo. Except nobody's coming to feed us" }, emote = "sigh", finish = { afterMs = 3000 } },
      } },

    { id = "law_trusties_gone_d7", who = { blocs = { "law" }, factions = { "alife_county_jail", "alife_corrections_remnants" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Where are the trusties now?",
      nodes = {
        start = { npc = { "Some stayed. Carry water, stand watch, call me boss out of habit. Some ran with the keys to the van" }, choices = {
          { text = "The ones who stayed, you trust them?", go = "trust" },
          { text = "You let them go?", go = "go" } } },
        trust = { npc = { "More than half the free folk I've met this week. Funny how that works" }, finish = { afterMs = 3000 } },
        go = { npc = { "Let them, chased them, what's the difference now? There's no paperwork for this" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_partner_dead_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "Where's your partner?",
      nodes = {
        start = { npc = { "*Long pause* I had to. You understand? He asked me to. Before he turned" }, emote = "cry", choices = {
          { text = "I understand", go = "under" },
          { text = "You gave him mercy", go = "mercy" },
          { text = "Sorry I asked", go = "sorry" } } },
        under = { npc = { "Thank you. I needed somebody to just.. understand" }, effect = { rep = 4 }, finish = { afterMs = 3000, mood = "warm" } },
        mercy = { npc = { "Mercy. Yeah. It looked a lot like murder from where I stood" }, effect = { rep = 2 }, finish = { afterMs = 3000 } },
        sorry = { npc = { "Don't be. I need to say it out loud sometimes" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_vigilante_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "Somebody's hanging looters by the road",
      nodes = {
        start = { npc = { "I saw. Sign around his neck and everything. Real justice, huh" }, choices = {
          { text = "Are you going to do anything?", go = "do_n" },
          { text = "Maybe they deserved it", go = "deserved" },
          { text = "That's not justice", go = "notj" } } },
        do_n = { npc = { "Not my county anymore. Not my problem. ..I wish it was. God, I wish it was" }, emote = "sigh", finish = { afterMs = 3000 } },
        deserved = { npc = { "For a bag of rice? Watch what you say around me" }, emote = "angry", effect = { rep = -3 }, finish = { afterMs = 2500, mood = "cold" } },
        notj = { npc = { "No. It's what's left when justice walks off the job" }, effect = { rep = 2 }, finish = { afterMs = 3000 } },
      } },

    { id = "law_woods_life_d7", who = { blocs = { "law" }, factions = { "alife_conservation", "alife_conservation_remnants" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 24,
      prompt = "You living out in the woods now?",
      nodes = {
        start = { npc = { "Always did, more or less. Only difference is now nobody files a complaint about the deer" }, choices = {
          { text = "Teach me something useful", go = "teach" },
          { text = "Lonely out there?", go = "lonely" } } },
        teach = { npc = { "Rain barrel, a snare line, and never build a fire in the same spot two nights running" }, effect = { rep = 2 }, finish = { afterMs = 3000 } },
        lonely = { npc = { "I like lonely. Lonely doesn't bite" }, emote = "smile", finish = { afterMs = 3000 } },
      } },

    { id = "law_sheriff_gone_d7", who = { blocs = { "law" }, factions = { "alife_sheriff", "alife_police", "alife_county_law_remnants" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "ask", weight = 1, cooldownHours = 48,
      prompt = "Is the sheriff still running things?",
      nodes = {
        start = { npc = { "Sheriff walked out the back door on day five. Didn't say a word. Took the good truck" }, choices = {
          { text = "So who's in charge?", go = "who" },
          { text = "Can't blame him", go = "blame" } } },
        who = { npc = { "Whoever yells loudest at the morning count. Today that was me. Tomorrow, who knows" }, finish = { afterMs = 3000 } },
        blame = { npc = { "I can. I do. Every morning. Also, I get it. Both things, all day" }, finish = { afterMs = 3000 } },
      } },

    { id = "law_order_wait_d7", who = { blocs = { "law" } }, days = { 7, 14 }, stance = { "friendly", "neutral", "careful" }, tab = "order", weight = 1, cooldownHours = 6,
      prompt = "Wait here, I'll check the house first",
      nodes = {
        start = { npc = { "You're giving me orders now?", "Since when do you call it?" }, choices = {
          { text = "I'm quieter. You've got the gun to cover me", go = "quiet" },
          { text = "Somebody has to", go = "some" },
          { text = "Fine, you go first then", go = "you" } } },
        quiet = { npc = { "*Huffs* Okay, that's actually smart. Go. I've got the door" }, effect = { rep = 2 }, finish = { afterMs = 3000 } },
        some = { npc = { "Ha. Okay. Okay boss. Don't get bit" }, finish = { afterMs = 3000 } },
        you = { npc = { "No no, your idea, your house. I'll be right here" }, emote = "laugh", finish = { afterMs = 3000 } },
      } }
  },
}
