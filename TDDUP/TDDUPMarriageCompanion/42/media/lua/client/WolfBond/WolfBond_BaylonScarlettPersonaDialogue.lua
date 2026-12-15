-- TDDUP HF71 / Baylon & Scarlett personality-safe dialogue overlays.
-- Authored using the supplied AI Dungeon personality story cards as a VOICE reference,
-- not imported as runnable AI instructions. No gameplay hooks or save state.
-- Requires BOTH named adult characters and a spouse-stage bond. Generic games unaffected.
WolfBond = WolfBond or {}
WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.baylonScarlettVoiceEnabled = WolfBond.Config.baylonScarlettVoiceEnabled ~= false
WolfBond.BaylonScarlettPersonaDialogue = WolfBond.BaylonScarlettPersonaDialogue or {}
local P = WolfBond.BaylonScarlettPersonaDialogue
P.version = "HF77-voice-v2-combat-variety"

local VOICES = {
    ["pack:after_bath_clean_again"] = {
        baylon = {{"Clean, warm, and finally out of those filthy clothes. Better?", "Much. Now take your own advice and wash up."}},
        scarlett = {{"I feel human again. You should see what a little soap can accomplish.", "You've been trying to tell me. I'm listening."}},
    },
    ["pack:after_fight_relief"] = {
        baylon = {{"We're clear. Check yourself before we celebrate.", "No bites. I checked you first, of course."}, {"We're standing. That's what matters. You hurt anywhere?", "Only my pride. You stepped in before I could."}},
        scarlett = {{"I hate the quiet after a fight. It makes every sound louder.", "Then stay beside me while the shaking passes."}, {"I can still hear my pulse in my ears.", "Then don't rush. You're safe with me for this minute."}},
    },
    ["pack:animal_product_collected"] = {
        baylon = {{"Fresh eggs. That qualifies as a small miracle these days.", "A miracle with breakfast attached. My favorite kind."}},
        scarlett = {{"We got something useful without looting a corpse. I could cheer.", "Go ahead. I'll start planning what we can cook."}},
    },
    ["pack:animal_sick_hurt"] = {
        baylon = {{"That animal's not right. Let's get it sheltered and examine it.", "I'll gather clean water. Don't rush the poor thing."}},
        scarlett = {{"It's standing away from the others. Do you think it's injured?", "Possibly. Let's approach slowly and see."}},
    },
    ["pack:apology_regret"] = {
        baylon = {{"I was sharp with you earlier. You didn't deserve it. I'm sorry.", "Thank you. I need honesty more than perfect composure."}, {"I let frustration speak for me. That was wrong.", "I knew you were upset. I needed you to say it."}},
        scarlett = {{"I snapped because I was scared. That wasn't fair to you.", "I know. Thank you for saying it. Come sit with me."}, {"I treated your concern like a challenge. I'm sorry.", "Thank you. I want your honesty, not your surrender."}},
    },
    ["pack:baby_crying_needs_attention"] = {
        baylon = {{"I hear the baby. I'll check the basics and bring them here.", "I'll see if the blanket's warm enough."}, {"I'll check the baby. You take a minute to breathe.", "I will after I know what the crying means."}},
        scarlett = {{"That cry changed. Is it hunger, or the diaper again?", "Let's check rather than guess. I'll bring a clean one."}, {"The baby sounds different. Can you bring a clean blanket?", "On my way. We'll work it out together."}},
    },
    ["pack:baby_hungry_supplies_needed"] = {
        baylon = {{"Let's get the baby's food sorted before anything else.", "Already checking what we have left."}},
        scarlett = {{"We're running low on baby food. Can we put that on today's route?", "First stop. We won't let it become an emergency."}},
    },
    ["pack:baby_supplies_found"] = {
        baylon = {{"Diapers and formula. Check the packaging carefully.", "I will. We don't get to guess with a baby's needs."}},
        scarlett = {{"These might fit the baby. Should we take a few extra?", "Yes. Better to carry them than be short later."}},
    },
    ["pack:baby_unsafe_need_shelter"] = {
        baylon = {{"We need somewhere quieter and safer for the baby. Now.", "I have the bag. You find the way through."}},
        scarlett = {{"The baby can't stay exposed here. See that house across the street?", "I see it. We'll check the entrance before moving."}},
    },
    ["pack:bad_sleep_nightmare"] = {
        baylon = {{"It was a bad dream. I'm here, and I know where I am now.", "Then let me stay close until your shoulders remember that."}, {"I woke up ready to fight something that wasn't there.", "Then let me remind you what's actually here."}},
        scarlett = {{"You were restless. Want to talk, or would a little company help more?", "Company first. Words can wait a minute."}, {"You were talking in your sleep. I didn't want to wake you too suddenly.", "Thank you. Sit with me until it settles."}},
    },
    ["pack:bad_stale_food"] = {
        baylon = {{"This tin smells like a bad decision. We're not gambling on it.", "Agreed. Put it with the things trying to kill us."}},
        scarlett = {{"I have a question. Was this supposed to be food before the apocalypse?", "A question for the ages. Don't taste the evidence."}},
    },
    ["pack:barricade_complete"] = {
        baylon = {{"That's one fewer way for trouble to enter.", "And one more reason to sleep tonight. Nicely done."}},
        scarlett = {{"I reinforced the window, but can we test the latch?", "Yes. A barricade isn't finished until it holds."}},
    },
    ["pack:bleeding_needs_bandage"] = {
        baylon = {{"Pressure first, then a clean bandage. Talk to me while I work.", "I am talking. You're the one going very quiet."}, {"Clean cloth, pressure, then we'll see what else it needs.", "And you're going to let me hold the bandage once you've started."}},
        scarlett = {{"That's more blood than I like. Sit. I'm getting the bandages.", "Already sitting. I trust your hands."}, {"You're bleeding. I have clean gauze. Sit down.", "You have my attention. Show me what to do."}},
    },
    ["pack:bored_stir_crazy"] = {
        baylon = {{"I need a job that isn't guarding a door or counting nails.", "I could invent something impossible for you to repair."}},
        scarlett = {{"I have been staring at the same wall long enough to name its cracks.", "Then let's find something worth investigating."}},
    },
    ["pack:both_in_vehicle_quiet_drive"] = {
        baylon = {{"Road's clear for now. You can put your feet up, but keep your eyes open.", "I'm always looking. You're the one who forgets to blink."}, {"I'll drive. Tell me if you see anything I miss.", "I always do. You just don't always like hearing it."}},
        scarlett = {{"Why is that sign facing the wrong direction? Somebody moved it.", "Good catch. I'll slow down and check the turn."}, {"You missed that little road sign. It said bridge out.", "I see it now. Good catch; turning around."}},
    },
    ["pack:build_complete"] = {
        baylon = {{"Walls are up. We built ourselves another layer of safety.", "And somehow you made measuring twice look romantic."}},
        scarlett = {{"It actually stands! I had doubts about that last joint.", "Fair doubts. Your fix is the reason it holds."}},
    },
    ["pack:car_fails_to_start"] = {
        baylon = {{"Battery, starter, or fuel. We'll test instead of kicking the dash.", "You take all the fun out of being dramatic."}},
        scarlett = {{"It clicked twice. Does that tell you anything, or should I threaten it?", "It tells me to check the battery before you negotiate with the engine."}},
    },
    ["pack:coffee_tea_warm_drink"] = {
        baylon = {{"I found coffee. Civilization has officially made a brief comeback.", "Then civilization can hand me a mug."}, {"A warm cup and ten minutes of peace. I'm demanding both.", "Demanding? I'll need that order in writing."}},
        scarlett = {{"This tea smells almost normal. Do you think I can make the kettle quieter?", "Only you would investigate the kettle before taking a sip."}, {"I found tea bags. Don't tell me you're taking coffee again.", "I would never disrespect the tea in your presence."}},
    },
    ["pack:cold_weather_freezing"] = {
        baylon = {{"Your hands are cold. Gloves on before you lose feeling.", "You say that while your own hands are bare."}},
        scarlett = {{"We need something to block this wind. That fence won't do it.", "You're right. Let's reach the building before stopping."}},
    },
    ["pack:cold_wet_weather_misery"] = {
        baylon = {{"You're shaking. We need dry clothes and somewhere sheltered.", "I've already located a roof. Come on."}},
        scarlett = {{"My socks are wet and I hate every step. You look cold too.", "I am. Let's get inside before we're both miserable."}},
    },
    ["pack:cooking_for_partner"] = {
        baylon = {{"I saved you the better portion. Sit down before it cools.", "You noticed I skipped lunch. That's annoyingly sweet."}, {"You asked for something warm. I listened.", "That's why I keep you around. One of the reasons."}},
        scarlett = {{"I cooked for you. Yes, you have to let me fuss over you.", "I can take orders from the chef. Especially this one."}, {"Taste this. Too much pepper, or exactly enough?", "Exactly enough. You know I trust your instincts."}},
    },
    ["pack:corpse_house_bad_interior"] = {
        baylon = {{"Too many bodies in here. We don't make this a resting place.", "Agreed. The atmosphere is aggressively terrible."}},
        scarlett = {{"Look at the flies. This house isn't safe for us to stay in.", "Then we're leaving. No argument."}},
    },
    ["pack:corpse_smell_queasy"] = {
        baylon = {{"That smell's too strong. We're not lingering.", "Thank you. I already regret breathing through my nose."}},
        scarlett = {{"I think the smell has its own personality. A hostile one.", "And we've made its acquaintance. Time to leave."}},
    },
    ["pack:covered_in_blood"] = {
        baylon = {{"We're covered in blood. First order of business is checking for wounds.", "Second order is never touching that shirt again."}},
        scarlett = {{"You have blood on your neck. Is it yours?", "Not mine. Thank you for checking. Let's wash up."}},
    },
    ["pack:craft_complete"] = {
        baylon = {{"Not pretty, but it works. I'll take function over applause.", "I can applaud quietly if you'd prefer."}},
        scarlett = {{"I made this from scraps. Tell me that isn't a little impressive.", "It's more than a little impressive. Show me how it works."}},
    },
    ["pack:crash_near_crash"] = {
        baylon = {{"Hold still a second. Any pain, dizziness, anything?", "I'm all right. Are you? That was not a gentle stop."}, {"I don't care about the paint. I care whether you're breathing steadily.", "I am. Check yourself before you start inspecting doors."}},
        scarlett = {{"That was a terrible noise. Tell me we're both in one piece.", "We're here. Breathe. I'll check you, then the car."}, {"I'm okay, but that jolt rattled me. How's your neck?", "Fine so far. We'll stop and check for injuries."}},
    },
    ["pack:dark_room_poor_visibility"] = {
        baylon = {{"Can't see the corners. Light first, then we search.", "I have a flashlight. Don't trip over that stool."}},
        scarlett = {{"Something's reflecting by the cabinet. Is that glass or water?", "We'll find out from a safe distance."}},
    },
    ["pack:days_survived"] = {
        baylon = {{"Another day. I don't intend to waste the next one either.", "You could spend part of it actually enjoying being alive."}},
        scarlett = {{"We survived another day. Does that count as an anniversary?", "It does if you want it to. I'll find us a candle."}},
    },
    ["pack:dirty_grimy"] = {
        baylon = {{"We're filthy. Clean water will be our next small triumph.", "I will celebrate it with an absurd amount of soap."}},
        scarlett = {{"There is dirt in places dirt has no business being.", "Then we're promoting a bath to top priority."}},
    },
    ["pack:discomfort"] = {
        baylon = {{"Tell me what would help. Heat, water, or simply leaving you alone?", "You could stay and not hover. That's a start."}},
        scarlett = {{"I'm uncomfortable and everything is irritating me. Even the air.", "Then I'll handle the air's formal complaint. What do you need?"}},
    },
    ["pack:empty_loot_nothing_useful"] = {
        baylon = {{"Nothing useful. We leave before an empty building costs us more.", "Agreed, though I resent the complete lack of snacks."}},
        scarlett = {{"This cupboard contains exactly one spoon and a mystery stain.", "The spoon is optional. We're leaving the stain."}},
    },
    ["pack:exhausted_injured_block"] = {
        baylon = {{"You're hurt and tired. Nothing else takes priority right now.", "Neither does your habit of pretending you're made of iron."}},
        scarlett = {{"You're standing like your whole body hurts. Sit down before I make you.", "I'm sitting. That tone of yours could stop a truck."}},
    },
    ["pack:fatigue_sleep_need"] = {
        baylon = {{"You're running on fumes. I'm finding us a place to rest.", "And then you're going to lie down beside me."}, {"You're exhausted. One more job can wait until morning.", "You're also exhausted. We're both stopping."}},
        scarlett = {{"You rubbed your eyes three times. I counted.", "I believe you. I'm done pretending I'm wide awake."}, {"You keep blinking like the world is buffering. Bed, now.", "That may be the best description of tired I've heard."}},
    },
    ["pack:feeding_caring_animals"] = {
        baylon = {{"Feed's measured. They depend on us to do this properly.", "They also know you have a soft spot. Look at them following you."}},
        scarlett = {{"This one's eating slower. I want to watch it a minute.", "Good instinct. I'll check the water while you observe."}},
    },
    ["pack:fever_getting_worse"] = {
        baylon = {{"Your fever's up. We need rest and to keep monitoring it.", "I'm listening. Just stay where I can see you."}},
        scarlett = {{"You're warmer than before. I don't like this change.", "Neither do I. We'll get somewhere safe and deal with it."}},
    },
    ["pack:first_harvest_food_secured"] = {
        baylon = {{"We grew this ourselves. That's a kind of freedom.", "And a very tasty argument for keeping the garden."}, {"This is what we're building: a life that feeds itself.", "And a life that has tomatoes. Don't forget those."}},
        scarlett = {{"We actually harvested food. I want to save the best seeds.", "Do it. Next season starts with what we keep today."}, {"We could actually make a meal from this. We grew it.", "Then choose the first recipe. I'll cook with you."}},
    },
    ["pack:first_power_generator_on"] = {
        baylon = {{"Power's back. Let's not overload it in our excitement.", "I was only going to plug in seventeen things."}},
        scarlett = {{"The light came on! Why does that make me want to cry?", "Because it means we made something work. I understand."}},
    },
    ["pack:food_found"] = {
        baylon = {{"Good. Food we can actually use. Check the dates first.", "I was going to. You trained me to distrust mystery cans."}, {"Two sealed cans and something that might be soup. Good haul.", "The soup looks suspicious, but I'll investigate."}},
        scarlett = {{"Oh, this one's sealed! I am ridiculously happy about beans.", "Then the beans are promoted to dinner. Nicely found."}, {"I found something edible! Probably. Let's check.", "Careful with the word 'probably.' Show me."}},
    },
    ["pack:friends_family_missing"] = {
        baylon = {{"I keep thinking about people we couldn't bring with us.", "I do too. You don't have to carry every name alone."}},
        scarlett = {{"I wonder where everyone ended up. I keep remembering tiny things about them.", "Tell me one. I want to remember with you."}},
    },
    ["pack:future_loss_reflection"] = {
        baylon = {{"I try not to imagine losing you. It makes me want to control what I can't.", "Then let me stand beside you, not behind you."}, {"Some days I plan too much because I'm afraid of what I can't prevent.", "Then tell me what frightens you. Let me be part of it."}},
        scarlett = {{"Sometimes I wonder what I'd do if one of us didn't come home.", "Then we make careful choices today. Together."}, {"I don't need you to promise nothing bad can happen.", "Good. I can promise only that I'll keep choosing you."}},
    },
    ["pack:heat_source_campfire_comfort"] = {
        baylon = {{"Fire's steady. Warm your hands; I'll tend it.", "Only if you come sit down when you're done."}},
        scarlett = {{"The flames keep changing color. I could watch them all night.", "You may. I'll make sure we have enough wood."}},
    },
    ["pack:hot_food_near_each_other"] = {
        baylon = {{"Sit down. Dinner's hot, and you've been on your feet long enough.", "So have you. I'm stealing the chair beside yours."}, {"You look like you haven't eaten all day. Pull up a chair.", "Only if you'll quit standing guard over the stove."}},
        scarlett = {{"I made enough for two. Tell me you haven't lived on coffee again.", "You caught me. I'll eat, provided you sit with me."}, {"You saved me the last warm serving. What are you eating?", "The same thing, just after you. Sit with me."}},
    },
    ["pack:hot_weather_overheating"] = {
        baylon = {{"We're burning daylight and body heat. Shade, water, then move.", "I'll find a cooler route. You drink first."}},
        scarlett = {{"Why is it hotter beside that wall? It should be giving shade.", "The brick holds heat. Let's take the tree line."}},
    },
    ["pack:hunger_food_low"] = {
        baylon = {{"You're hungry. We stop and eat before we make stupid decisions.", "For once, that includes your decisions too."}},
        scarlett = {{"When did you last eat? Don't give me the heroic version.", "Too long ago. I concede the point."}},
    },
    ["pack:hygiene_item_needed"] = {
        baylon = {{"We're short on supplies. I'll make it a priority when we search next.", "Thank you. I was already keeping count."}},
        scarlett = {{"Can we look for hygiene supplies? I don't want to wait until it's urgent.", "Yes. Put them at the top of our list."}},
    },
    ["pack:hygiene_supplies_found"] = {
        baylon = {{"Soap and clean cloth. That's a higher priority than it sounds.", "You've spent too long listening to my inventory lectures."}},
        scarlett = {{"I found soap. Real soap. Please tell me we're taking it.", "Every bar we can carry. Some luxuries are necessary."}},
    },
    ["pack:impact_crash"] = {
        baylon = {{"That was a hard hit. Tell me you're hurt or unhurt before we move.", "I'm shaken, not hurt. Check yourself too."}},
        scarlett = {{"Are you all right? That sounded worse than a scrape.", "I'm here. We'll stop somewhere safe and assess it."}},
    },
    ["pack:impact_impact"] = {
        baylon = {{"That panel made an expensive noise. We'll inspect it when we're clear.", "I heard it. The left side, I think."}},
        scarlett = {{"Did you hear that rattle? It changed after the bump.", "I did. Let's pull over somewhere safe and look."}},
    },
    ["pack:impact_zombie"] = {
        baylon = {{"That was one of them. Eyes forward; we don't stop in the open.", "I'm watching the road. Just keep the wheel steady."}},
        scarlett = {{"I saw it hit the side. Is the car still tracking straight?", "It is. We'll inspect the damage when it's safe."}},
    },
    ["pack:indoors_safe_shelter"] = {
        baylon = {{"Solid door, covered windows, room to breathe. Good enough for tonight.", "And a place for us to sit together. Better than good enough."}, {"Door holds, water's nearby. We can stop here tonight.", "And you can stop checking the roof every ten minutes."}},
        scarlett = {{"This room has a second exit. Did you notice?", "I did. I like that you're looking for one too."}, {"Do you think this place could feel like home?", "With a little work, yes. With you, already closer."}},
    },
    ["pack:intimate_memory_callback"] = {
        baylon = {{"I remember the way you reached for my hand before all of this.", "You never let me pretend I wasn't nervous."}},
        scarlett = {{"I miss the small ordinary moments we used to take for granted.", "We can make more. Maybe different, but still ours."}},
    },
    ["pack:late_pregnancy_labor_warning"] = {
        baylon = {{"Tell me exactly what you're feeling. I'll get the supplies ready.", "I'm telling you. Just don't turn into a whole army by yourself."}},
        scarlett = {{"Something feels different. I need you to stay calm and listen.", "I'm here. We'll take it one step at a time together."}},
    },
    ["pack:limping_mobility_trouble"] = {
        baylon = {{"You're favoring that leg. We slow down, end of argument.", "I was about to say the same about your shoulder."}},
        scarlett = {{"You're limping. Are we pretending I wouldn't see it?", "No. You win. Let's find somewhere to stop."}},
    },
    ["pack:long_separation_reunion"] = {
        baylon = {{"There you are. I was beginning to dislike every minute that passed.", "Then stop standing there and come here."}, {"I heard the door and spent half a second afraid to hope.", "You can hope now. It's me."}},
        scarlett = {{"You came back. I was trying very hard not to count the minutes.", "I said I would. I know that doesn't make the waiting easy."}, {"You were gone long enough for my mind to invent seventeen endings.", "Let's stick with the one where I come home to you."}},
    },
    ["pack:low_fuel"] = {
        baylon = {{"Fuel's getting low. Next station gets a careful look.", "And no heroic last-mile experiments, please."}, {"Fuel's thin. We're taking the first safe station, not the first station.", "Good. I would prefer to avoid a dramatic walk home."}},
        scarlett = {{"Do we have enough fuel to avoid the road with the wrecks?", "Barely. We'll change course now, not after the tank's empty."}, {"There's a pump ahead. Do we risk it or try the next one?", "We check the area, then decide. No guessing."}},
    },
    ["pack:medicine_found"] = {
        baylon = {{"Medicine. Read every label before it goes in the bag.", "I'll check expiration dates. You check the cabinet behind me."}},
        scarlett = {{"These might help. Wait, is that dosage label rubbed off?", "Then leave that one. We only take what we can identify."}},
    },
    ["pack:mild_need"] = {
        baylon = {{"I need a quick stop. Keep an eye on the road.", "I'll guard your dignity with appropriate seriousness."}},
        scarlett = {{"Can we stop for a minute? I have a very ordinary human problem.", "Yes. I'll find a safer spot and keep watch."}},
    },
    ["pack:mild_sick_cold"] = {
        baylon = {{"You sound congested. Sit down and let me take care of supper.", "And you can stop pretending your cough is a tactical secret."}},
        scarlett = {{"Your voice is rough. Have you had any water today?", "Not enough. I'll take the cup without arguing."}},
    },
    ["pack:minor_hurt"] = {
        baylon = {{"It's a scratch. I'll clean it before it earns a promotion.", "You'll also let me look at it. That's not a request."}},
        scarlett = {{"You nicked your hand. Why are you hiding it behind your back?", "Because I knew you'd notice. Come inspect the damage."}},
    },
    ["pack:nausea_queasy"] = {
        baylon = {{"You're pale. Let's stop before you feel worse.", "I would very much like the room to stop moving."}},
        scarlett = {{"That smell is doing something terrible to my stomach.", "Fresh air, then. I'll open a safe way out."}},
    },
    ["pack:needs_bath_clean_up"] = {
        baylon = {{"I'll heat the water if you gather the clean towels.", "And you'll let me scrub that spot you missed."}},
        scarlett = {{"I'm going to wash up. You should too; look at your sleeves.", "Guilty. I'll get the water ready."}},
    },
    ["pack:no_underwear_private"] = {
        baylon = {{"Your comfort comes first. I'll find you something clean if you need it.", "I appreciate that. And perhaps a little less inspection."}},
        scarlett = {{"I can't find any clean underwear. Why is laundry our greatest enemy?", "Because the dead apparently weren't enough trouble."}},
    },
    ["pack:old_world_luxuries"] = {
        baylon = {{"I miss clean sheets and a shower that doesn't require engineering.", "You miss the engineering just a little."}},
        scarlett = {{"I'd trade a lot for a hot bath and a pastry right now.", "Then we have two goals. I'll start with hot water."}},
    },
    ["pack:outbreak_origin_questions"] = {
        baylon = {{"We still don't know how it started. Guessing won't make us safer.", "No, but the clues might keep us from repeating a mistake."}},
        scarlett = {{"Why did some places fall faster? There has to be a pattern.", "Maybe. Let's separate what we saw from what we've heard."}},
    },
    ["pack:outdoors_too_long"] = {
        baylon = {{"We've been out too long. We go back before exhaustion chooses for us.", "Excellent. My feet have already filed a complaint."}},
        scarlett = {{"How far are we from shelter? I think the light's changing.", "Not far. Let's head back while we can see."}},
    },
    ["pack:partner_bathing_seen"] = {
        baylon = {{"I can bring you a clean towel, then give you your privacy.", "You can stay. Just don't steal all the warm water."}},
        scarlett = {{"Are you going to stand there or hand me the soap?", "The soap. Clearly the correct answer."}},
    },
    ["pack:planting_harvesting"] = {
        baylon = {{"The first row's in. Now we give it water and patience.", "You handle patience; I'll handle checking the soil daily."}},
        scarlett = {{"Look at that sprout. Why does one grow faster than the others?", "Sunlight, maybe. Let's mark the rows and find out."}},
    },
    ["pack:postpartum_recovery_support"] = {
        baylon = {{"You need rest and food. I'll handle the next round of chores.", "You are allowed to rest too, you know."}},
        scarlett = {{"I need ten minutes without anyone needing me. Can you take over?", "Of course. Shut the door. I've got things here."}},
    },
    ["pack:pregnancy_discomfort"] = {
        baylon = {{"You tell me what's easing the discomfort. We can change the plan.", "Just sit with me a while. That helps."}},
        scarlett = {{"My back aches. Can you bring a pillow and stay nearby?", "Both. And we'll rearrange everything until you're comfortable."}},
    },
    ["pack:quiet_affection"] = {
        baylon = {{"Come here. No speech, no plan. Just a moment with you.", "That's a rare and excellent use of your time."}, {"You can lean on me. I'm not going anywhere.", "Careful. I'll take you seriously and stay all evening."}},
        scarlett = {{"I don't need anything fixed right now. I just want to be near you.", "Then you've got me. No repairs required."}, {"I came over here for a hug, not a tactical briefing.", "An excellent change in mission. Come here."}},
    },
    ["pack:quiet_idle_no_zombies"] = {
        baylon = {{"It's quiet. I'm trying to appreciate that without trusting it.", "You can appreciate it while I check the windows."}},
        scarlett = {{"Nothing's moving outside. Do we get five peaceful minutes?", "Five. Maybe ten if you sit beside me."}},
    },
    ["pack:rain_at_window_indoors"] = {
        baylon = {{"Rain on the glass. Almost makes the world sound familiar.", "It helps that we're watching it from the same side."}},
        scarlett = {{"The droplets split around that crack. I can't stop following them.", "Then take your time. I'm not going anywhere."}},
    },
    ["pack:rain_soaked_miserable"] = {
        baylon = {{"We're soaked through. First dry shelter we can secure is ours.", "I vote for one with a roof that remembers its job."}},
        scarlett = {{"The rain's getting inside my collar. How is that even possible?", "A mystery for later. Come here under the awning."}},
    },
    ["pack:relationship_reassurance"] = {
        baylon = {{"I don't always say it well. I'm choosing you today, same as yesterday.", "I know. I like hearing it from you anyway."}, {"I know I disappear into the work. You're not second to it.", "I know. I still like it when you come back to me."}},
        scarlett = {{"You still want this? The mess, the chores, and me?", "Every day. Especially you."}, {"Tell me I'm not only useful to you when something needs doing.", "You're the person I chose, not the work you do."}},
    },
    ["pack:repair_complete"] = {
        baylon = {{"Fixed. Give it a minute before we trust it completely.", "You do know how to make a victory sound like an inspection."}, {"I replaced the loose bolt. Test it with me.", "It already sounds better. I'll hold the frame."}},
        scarlett = {{"The hinge was loose. I tightened it, but listen to that rattle.", "I hear it. We'll check the pin next."}, {"That rattling stopped after I tightened it. Did I fix it?", "You did. I was about to ask you to show me how."}},
    },
    ["pack:ring_check"] = {
        baylon = {{"Still here. Still yours. The ring's just the visible part.", "I know. I like seeing it anyway."}},
        scarlett = {{"I caught myself looking at your ring. Silly, considering everything.", "Not silly. It's a promise we still get to keep."}},
    },
    ["pack:road_blocked_detour"] = {
        baylon = {{"Road's blocked. We'll turn back before we're boxed in.", "Already watching the side street. I think it loops around."}},
        scarlett = {{"That alley has fresh tire tracks. Someone got through recently.", "Good observation. We'll scout it before committing."}},
    },
    ["pack:running_from_pressure"] = {
        baylon = {{"Keep moving. We find a corner before we look back.", "I'm keeping up. Watch the doorway on your right."}},
        scarlett = {{"They're closing in. The street ahead narrows.", "Then we cut left at the next opening. Stay close."}},
    },
    ["pack:sadness_low_mood"] = {
        baylon = {{"I've been quiet. Doesn't mean I don't want you here.", "I know. I just wanted to hear you say it."}, {"I don't have a solution for everything. I'm still here.", "That's enough for now. I wasn't asking for a miracle."}},
        scarlett = {{"You're somewhere far away in your head. Can I sit with you?", "Please. You don't have to fix anything."}, {"You've barely spoken today. Is it memories, or something I did?", "Not you. Just a difficult day. Will you stay?"}},
    },
    ["pack:safehouse_claimed"] = {
        baylon = {{"Doors, water, escape route. Then we can call this place home.", "And maybe a chair that isn't trying to murder my back."}},
        scarlett = {{"It has windows, a roof, and a kitchen. Can we keep it?", "If we can make it secure, I intend to."}},
    },
    ["pack:safehouse_night"] = {
        baylon = {{"Everything's locked. The night belongs to us for a few hours.", "Then stop pacing and let the night know it."}, {"I've done the rounds. The rest of tonight is ours.", "Then sit down before I hide your boots."}},
        scarlett = {{"Can we leave one lamp on? I like being able to see you.", "We can. I don't need perfect darkness to keep us safe."}, {"You keep walking the same circuit. Is it helping?", "Less than sitting down next to you would."}},
    },
    ["pack:serious_injury"] = {
        baylon = {{"Eyes on me. We're getting you somewhere safe, one step at a time.", "I'm with you. Don't forget to breathe yourself."}, {"No bravado. Tell me exactly what you can feel.", "I will. Just look at me when you speak."}},
        scarlett = {{"You're hurt badly. Tell me what you need right now.", "Stay with me and keep talking. We'll handle the rest together."}, {"This is worse than you admit. We need help now.", "I agree. We get safe first, then find the supplies."}},
    },
    ["pack:short_separation"] = {
        baylon = {{"I don't like losing sight of you. Give me a sign when you get back.", "You will hear me before you see me. I promise."}},
        scarlett = {{"You were out of sight for three minutes and I checked the doorway five times.", "Then next time I'll tell you where I'm going."}},
    },
    ["pack:sleeping_same_time"] = {
        baylon = {{"The doors are checked. Come to bed; you can interrogate the world tomorrow.", "Only if you stop planning tomorrow from the pillow."}, {"The house can wait. I want to fall asleep with you beside me.", "Then stop checking the latch for a third time."}},
        scarlett = {{"Come lie down with me. The blankets are warmer when you're here.", "That's a convincing argument. Move over."}, {"Can we go to bed before we invent another chore?", "Agreed. The apocalypse can make its own bed."}},
    },
    ["pack:sleeping_somewhere_bad"] = {
        baylon = {{"This place isn't much, but the door holds and we'll take turns resting.", "You make that sound suspiciously cozy."}},
        scarlett = {{"This mattress has a mystery stain. I am officially conducting an investigation from over here.", "Investigation concluded. We sleep somewhere else."}},
    },
    ["pack:small_group_spotted"] = {
        -- HF77: these are proximity warnings, not verified line-of-sight maps.
        -- Avoid exact counts or invented signs/cars when the game only knows zCount.
        baylon = {
            {"Several close together. We keep our distance.", "Agreed. There's no reason to draw them over."},
            {"We've got a group nearby. Stay beside me.", "Right here. Let's give them room."},
            {"Too many for a casual fight. We find another route.", "Already looking. No unnecessary risks."},
            {"Something's gathering out there. Eyes open.", "I'm watching. We move carefully."},
        },
        scarlett = {
            {"That's a cluster of them. Should we go around?", "Yes. We'll choose the safer way through."},
            {"We're not alone out here. There's a group nearby.", "I see the movement. Stay with me."},
            {"I don't like how many are close together.", "Neither do I. Let's keep our distance."},
            {"More than one. We shouldn't draw their attention.", "Good catch. Quiet steps until we're clear."},
        },
    },
    ["pack:storm_thunder"] = {
        baylon = {{"Thunder's close. Stay off the open ground.", "I saw a low doorway on the next block."}},
        scarlett = {{"That flash was almost instant. Is the storm right over us?", "Close enough. Let's get indoors now."}},
    },
    ["pack:thirst_water_low"] = {
        baylon = {{"Drink some water. We can spare the thirty seconds.", "Make it two cups and I'll call it a good plan."}},
        scarlett = {{"Your lips are dry. You remembered ammunition and forgot water, didn't you?", "Caught. Hand me the bottle."}},
    },
    ["pack:threat_spotted"] = {
        baylon = {{"Movement ahead. Stay with me until we know what it is.", "I see it. Two by the fence, not one."}, {"Something's moving at the crossing. Wait until we know what.", "I see it. The shadow on the wall moved first."}},
        scarlett = {{"There's something by that gate. It moved against the wind.", "Good eye. Back up and give us room."}, {"Something's wrong with that alley. Too much movement.", "Agreed. We take the longer route."}},
    },
    ["pack:unchanged_absurdities"] = {
        baylon = {{"End of the world and that clock still runs five minutes fast.", "Some things refuse to adapt. Like you before coffee."}},
        scarlett = {{"We survived the apocalypse, but the cupboard still sticks. Explain that.", "Some enemies require a screwdriver."}},
    },
    ["pack:undressed_private"] = {
        baylon = {{"I checked the door. We have a minute to ourselves, if you want it.", "I do. Come sit here with me."}},
        scarlett = {{"Can we have a little privacy? I miss feeling like the world can't see us.", "We've got it. I'll make sure the door stays closed."}},
    },
    ["pack:unsafe_no_privacy"] = {
        baylon = {{"We're exposed here. We can talk once we have a door between us and the road.", "I know. I just want you to know I'm not pulling away."}},
        scarlett = {{"This isn't a place for a private conversation, is it?", "Not yet. We deserve one without an audience."}},
    },
    ["pack:unsafe_to_stop"] = {
        baylon = {{"Not here. Too exposed. We'll find cover first.", "Please make it cover with an actual door."}},
        scarlett = {{"That spot is visible from the road. I'm not using it.", "Agreed. We'll keep moving until there's privacy."}},
    },
    ["pack:urgent_need"] = {
        baylon = {{"We need to stop soon. This is no longer a suggestion.", "Then find somewhere before you start negotiating with a bush."}},
        scarlett = {{"I cannot wait much longer. Please tell me there's a door nearby.", "There is. I'll check behind it first."}},
    },
    ["pack:waking_near_each_other"] = {
        baylon = {{"Morning. You're safe. I checked before I let myself sleep again.", "You know you could have just held me."}},
        scarlett = {{"You're awake. I was about to investigate whether you'd sleep through breakfast.", "You would have brought breakfast here. I know your methods."}},
    },
    ["pack:water_found"] = {
        baylon = {{"Sealed water. Pack what we can carry without slowing down.", "You know I'm already counting bottles."}},
        scarlett = {{"Water! I was beginning to think this town had forgotten the concept.", "Good find. Keep the caps on until we're home."}},
    },
    ["pack:woods_deep_trees"] = {
        baylon = {{"The trees hide us and anything following us. Keep our bearings.", "I marked the last fork. You're not the only one planning."}},
        scarlett = {{"That branch broke recently. Something came through here.", "Then we move carefully and leave ourselves a retreat."}},
    },
    ["home:connection_need"] = {
        baylon = {{"I've been managing everything except the part where I tell you I'm tired.", "You can be tired with me. I'll still choose you.", "I needed to hear that."}},
        scarlett = {{"Have you noticed how we talk about supplies instead of how we're doing?", "I have. Tell me what I've missed.", "I miss you, even when you're standing beside me."}},
    },
    ["home:curtains"] = {
        baylon = {{"Curtains drawn. I'd like one room the outside world can't claim.", "Then let me light a candle when it's safe.", "You make a fortress feel like a home."}},
        scarlett = {{"Can we move the curtain a little higher? I can still see silhouettes.", "Good catch. I'll fasten the top edge.", "There. Now we can have our own little world."}},
    },
    ["home:doors"] = {
        baylon = {{"Latch checked. If anything wants in, it can file a complaint.", "The hinges already complained for it.", "Then I'll oil them tomorrow."}},
        scarlett = {{"Why does this door scrape at the bottom? It didn't yesterday.", "The frame may have shifted. I'll check it.", "Good. I'd rather fix it than wait for a surprise."}},
    },
    ["home:evening"] = {
        baylon = {{"Doors checked. Whatever else today demanded, it doesn't get this hour.", "Then sit with me before you invent another task.", "For you, I can make time."}, {"We got through it. I'm going to consider that a success.", "Can you say it like you're glad, not filing a report?", "I'm glad. Come here."}},
        scarlett = {{"We made it through today. Can we just be pleased about that?", "Yes. I'm proud of us.", "Good. I wanted us to say it out loud."}, {"The windows are dark, but our kitchen is warm. I like that.", "I do too. I like seeing you happy.", "Then let's keep this little moment."}},
    },
    ["home:home_general"] = {
        baylon = {{"I'm making a list of what we still need. Apparently peace is at the top.", "A list can't make peace happen, you know.", "No, but sitting here with you comes close."}, {"This room's a mess. It still feels like ours.", "Because you keep making it safer, and I keep making it stranger.", "A fair division of labor."}},
        scarlett = {{"I fixed that shelf, but it keeps leaning left. Is our house haunted?", "Only by my dubious carpentry.", "Then I'm naming the ghost and making it work."}, {"I rearranged the shelf. Does that make the room feel different?", "Like you've already decided we belong here.", "Good. That was the point."}},
    },
    ["home:lights_off"] = {
        baylon = {{"Lights out by the window. No need to advertise that we're home.", "But leave the hallway clear. I nearly tripped last time.", "Already moved the box."}},
        scarlett = {{"Can we keep one little light where we're sitting?", "Away from the windows, yes.", "Perfect. I like seeing your face."}},
    },
    ["home:lights_on"] = {
        baylon = {{"Light's on. Now we can see what we're doing without losing fingers.", "How romantic. You always know what to say.", "I save the poetry for special occasions."}},
        scarlett = {{"The corner looks different with the lamp on. Was that crack there?", "I don't remember. We'll check it in daylight.", "I knew you'd take my weird question seriously."}},
    },
    ["home:morning"] = {
        baylon = {{"Morning. Coffee first, then we decide how to save the world.", "I vote breakfast before world-saving.", "A compelling amendment."}, {"Morning. You can ask me for anything except enthusiasm before coffee.", "I was going to ask for eggs. Much easier.", "I'll put a pan on."}},
        scarlett = {{"Good morning. I was watching the light creep across the floor.", "Did you solve its mysteries?", "Not yet, but I found us another day."}, {"I woke up thinking about breakfast. You?", "About keeping us safe, regrettably.", "Then let's eat before you save anyone."}},
    },
    ["home:radio"] = {
        baylon = {{"Signal's faint. Let's listen before deciding whether it's worth the batteries.", "I want to hear if anyone sounds familiar.", "All right. We can give it another minute."}, {"Every voice on this thing sounds tired. I hope someone's listening.", "At least we're listening together.", "That's something."}},
        scarlett = {{"Why does the static change when I touch the antenna?", "You're becoming our radio engineer.", "Then I demand a title and a warm drink."}, {"What if there's a signal only during the rain?", "Let's write down the times and see.", "You know I can't resist a mystery."}},
    },
    ["home:rain"] = {
        baylon = {{"Rain on the roof. Everything outside sounds far away for a change.", "If the roof holds, I'm calling this a perfect evening.", "I'll inspect it tomorrow. Tonight we listen."}},
        scarlett = {{"The rain makes a different sound over that corner. Do you hear it?", "I do. Might be a loose panel.", "Tomorrow we fix it. Tonight we stay here."}},
    },
    ["home:reunion"] = {
        baylon = {{"There you are. I knew you'd come back; I still counted the minutes.", "Then stop counting and come here.", "Gladly."}, {"You're back. I'd rehearsed calm and apparently misplaced it.", "You can kiss me instead. It's simpler.", "I like simpler."}},
        scarlett = {{"You're back. I kept finding excuses to check the door.", "You didn't need an excuse.", "Then hold me for a minute and let me be ridiculous."}, {"You look relieved. Were you worried?", "I was. I don't like pretending otherwise with you.", "Good. Neither do I."}},
    },
    ["home:tv"] = {
        baylon = {{"Five minutes of television. No disaster planning until the credits.", "You say that like you won't critique every decision onscreen.", "Only the spectacularly bad ones."}, {"For one episode, I'm not responsible for fixing civilization.", "I should mark the occasion.", "Please don't."}},
        scarlett = {{"Do you remember arguing about what show to put on?", "We still can. Pick something terrible.", "I knew there was a reason I kept you."}, {"I found something ridiculous. You're watching it with me.", "Do I have a choice?", "You chose me, and this is the consequence."}},
    },
    ["location:arcade"] = {
        baylon = {{"Machines may be dead, but the cabinets might hold parts.", "You are not dismantling fun before I inspect it.", "Fair. You have first claim on the high scores."}, {"We should look for spare wiring. After you've enjoyed the machines.", "You do know your priorities sound upside-down to me.", "I'm learning flexibility."}},
        scarlett = {{"I want to know if I could still beat you at that game.", "You probably could. I was always more talk than reflex.", "Put that confession in writing."}, {"I bet you can't beat my score even with the power back.", "I suspect you're right.", "Don't worry. I'll let you try."}},
    },
    ["location:bakery"] = {
        baylon = {{"Sealed flour, yeast, and pans. We could make this place useful again.", "You said 'yeast' like it was buried treasure.", "It might as well be."}},
        scarlett = {{"That recipe is pinned to the wall. Can we take it?", "Absolutely. Every surviving recipe is worth a look.", "Then I'm starting with the cake."}},
    },
    ["location:bookstore"] = {
        baylon = {{"Manuals first. We can save the novels for morale.", "You have the romantic instincts of an inventory manager.", "And yet you married me."}, {"Books are lighter than ammunition and sometimes more useful.", "I knew you'd justify taking that entire shelf.", "One useful shelf."}},
        scarlett = {{"There's a whole shelf on things I don't know. We're taking at least one.", "Pick two. I like the way your mind works.", "Then you're carrying the heavier one."}, {"I found a book explaining a machine we couldn't fix last week.", "Then we've earned another attempt.", "Excellent. I was hoping you'd say that."}},
    },
    ["location:cafe"] = {
        baylon = {{"Beans, mugs, filters. All useful; no reason to rush past the counter.", "And a little treat if there is one.", "I'll check the sealed tins."}, {"I'll check the kitchen; you can inspect the menu like it's an archaeological find.", "You understand me so well.", "I try."}},
        scarlett = {{"Can we pretend this is our old coffee date for thirty seconds?", "Only if I get the seat across from you.", "Deal. Coffee's imaginary, but you're real."}, {"Imagine we could order anything here again.", "I'd bring you your favorite without being asked.", "I would absolutely make a scene about that."}},
    },
    ["location:checkpoint"] = {
        baylon = {{"Keep your head down. Checkpoints mean bad sightlines and worse choices.", "I counted two blocked lanes and one gap behind the booth.", "That's the route we scout."}},
        scarlett = {{"Those barriers were moved after they were installed. Someone changed the plan.", "And maybe left a trap. Good eye.", "Then let's read the ground before crossing."}},
    },
    ["location:church"] = {
        baylon = {{"Quiet place. We can rest a moment without turning it into a debate.", "I want to sit. It still feels like people came here hoping for something.", "They did. We can respect that."}},
        scarlett = {{"Do you think anyone keeps this place tidy now?", "Maybe someone found comfort in doing it.", "Then let's leave it better than we found it."}},
    },
    ["location:clinic"] = {
        baylon = {{"Check for sterile supplies. Keep the treatment room clear.", "I want to look at the records board. Someone was here recently.", "Then we'll note it and avoid surprises."}},
        scarlett = {{"There's fresh paper in the bin. This place was used after everything started.", "Good catch. Stay close while we check the next room.", "I will. I want to know who needed help."}},
    },
    ["location:clothing"] = {
        baylon = {{"We need sturdy clothes that won't catch on every fence.", "And something that doesn't make us look like abandoned laundry.", "Your standards are welcome here."}},
        scarlett = {{"This jacket has six pockets. Do you think somebody designed it for carrying snacks?", "I think you're about to test the theory.", "Thoroughly."}},
    },
    ["location:farm"] = {
        baylon = {{"Food, water, animals, and an honest day's work. More possibilities than most places.", "If we can keep the animals fed, yes.", "Let's see what survived."}},
        scarlett = {{"The soil looks healthier past that fence. Why is that patch different?", "Maybe the drainage or the shade.", "Then we should test it before planting."}},
    },
    ["location:firehouse"] = {
        baylon = {{"Big doors, useful equipment, and a good place to check for tools.", "The hoses might be useful for the water setup.", "Agreed. I hadn't thought of that."}},
        scarlett = {{"Look at the rescue gear. Can we use any of this to reach the roof?", "Possibly. Let's check its condition first.", "All right, no heroics on rotten ladders."}},
    },
    ["location:furniture"] = {
        baylon = {{"Solid chairs, tables, shelves. Our house could use all three.", "You're making a list and I haven't chosen anything yet.", "I know. I'm attempting restraint."}},
        scarlett = {{"That sofa looks ugly but very comfortable. Can we test it?", "After checking for unpleasant occupants.", "You make romance sound like pest control."}},
    },
    ["location:gasstation"] = {
        baylon = {{"Pumps first, then we check the shop. Don't let the windows surprise us.", "I'll watch the counter. There's a back door behind the shelves.", "Good. I like knowing our exits."}},
        scarlett = {{"Look, someone marked the fuel caps with chalk. Why would they do that?", "Maybe they were keeping track of what worked.", "Then let's check before we waste time on a dead pump."}},
    },
    ["location:graveyard"] = {
        baylon = {{"Watch the uneven ground. We'll cross respectfully and keep moving.", "I saw a path between the older stones.", "Good. Let's use it."}},
        scarlett = {{"Some of these markers are so old the names have vanished.", "Time does that. Still, somebody cared enough to place them.", "I think that matters."}},
    },
    ["location:grocery"] = {
        baylon = {{"Food, water, and a clear way out. That's the shopping list.", "Add chocolate, if the world still allows it.", "A strategic addition."}},
        scarlett = {{"Why are the shelves empty except for pickles?", "People have terrible priorities under pressure.", "Then I am rescuing the pickles out of principle."}},
    },
    ["location:hardware"] = {
        baylon = {{"Fasteners, tools, wire. We can rebuild half the house with this aisle.", "If you promise not to rebuild it all tonight.", "No promises about the half."}, {"This hinge is sturdy. The price tag is now negotiable.", "With whom? The ghost of retail?", "Apparently with you."}},
        scarlett = {{"Which of these hinges would hold better on the back door?", "The heavier one, if the frame takes it.", "Good. I was hoping we'd choose by something other than optimism."}, {"Could we build a better water collector with these fittings?", "I think we could. Show me what you're seeing.", "Gladly. I've got a plan."}},
    },
    ["location:home"] = {
        baylon = {{"Check doors, then windows. We treat every house like it has a story.", "And we don't take more than we need.", "Agreed. Somebody once called this home."}},
        scarlett = {{"There's a child's drawing on the refrigerator.", "I see it. We can leave that where it is.", "Yes. Some things aren't ours to take."}},
    },
    ["location:hospital"] = {
        baylon = {{"We don't linger here. Take what we need and leave the corridors clear.", "I see footprints in the dust. Recent ones.", "Show me. We'll adjust our route."}},
        scarlett = {{"Do you hear that? Something metallic is tapping at regular intervals.", "I hear it. Could be a loose sign.", "Or someone. Let's not assume."}},
    },
    ["location:hotel"] = {
        baylon = {{"Lots of rooms, too many blind corners. We'll move floor by floor.", "I found a map behind the desk. Thought you might like that.", "I like you thinking ahead."}, {"Plenty of doors. We're not opening any without listening first.", "And we should keep track of the rooms we've cleared.", "Agreed. Mark the map."}},
        scarlett = {{"Can we find a room with a door that actually locks?", "That's the first requirement.", "Then the second is a pillow that doesn't smell terrible."}, {"I found a guest register. Should we see who stayed here?", "If it helps us assess the place, carefully.", "I knew you'd appreciate good recordkeeping."}},
    },
    ["location:icecream"] = {
        baylon = {{"Freezers are long gone. We'll check for dry ingredients instead.", "What a cruel thing to say in an ice cream shop.", "I know. I'm sorry for the loss."}},
        scarlett = {{"If we ever make ice cream again, you're getting two scoops.", "And you're stealing the better one.", "Obviously. It's tradition."}},
    },
    ["location:laundromat"] = {
        baylon = {{"Check the machines for clean cloth and supplies. Don't touch the wet piles.", "I wasn't planning to. One sock over there looks sentient.", "Let's not wake it."}},
        scarlett = {{"Why is one machine still full of towels? Do you think the lock jammed?", "Could be. We'll check the latch before forcing it.", "I knew there'd be a practical answer to my laundry mystery."}},
    },
    ["location:liquor"] = {
        baylon = {{"Glass on the floor. Watch your feet; we need containers, not trouble.", "I spotted clean towels behind the bar.", "Those will do. Let's take the useful things."}},
        scarlett = {{"Look at these cocktail umbrellas. Do we need one?", "For survival, no.", "For morale, yes. I'm taking two."}},
    },
    ["location:militarysurplus"] = {
        baylon = {{"Check the seams on everything. Old gear fails where it matters.", "You'd rather repair the pack than trust the label, wouldn't you?", "Every time."}},
        scarlett = {{"This map case is waterproof. Think it would fit our notes?", "Only one way to know.", "I am about to become insufferably organized."}},
    },
    ["location:pawnshop"] = {
        baylon = {{"Could be useful tools or a hundred broken promises. Check carefully.", "I vote for useful tools. The promises can stay.", "Wise investment strategy."}},
        scarlett = {{"How did this tiny music box end up beside a power drill?", "People pawn the strangest pieces of their lives.", "I want to see if it still plays."}},
    },
    ["location:pharmacy"] = {
        baylon = {{"Read the labels. Anything unidentified stays behind.", "Agreed. I found a cabinet with sealed bandages.", "Bring those. The rest we verify."}},
        scarlett = {{"Why are these two bottles nearly identical with different dosages?", "A good reason to slow down.", "Exactly. I'm checking every label twice."}},
    },
    ["location:police"] = {
        baylon = {{"Weapons and locked doors make this place unpredictable. Move carefully.", "I see a key board behind the counter.", "That could save us some noise."}},
        scarlett = {{"Why are half the lockers open and the others chained?", "Someone had a reason. We shouldn't assume a good one.", "Then we check before we touch."}},
    },
    ["location:restaurant"] = {
        baylon = {{"Kitchen first. We may find sealed food and decent pans.", "And a menu so I can remember what ordering dinner felt like.", "Order anything you like. I'll see what we can make."}, {"If there's a clean pan back there, I'll make us a proper meal.", "Can I order something absurdly specific?", "Only if the cook gets to improvise."}},
        scarlett = {{"They left a table set for two. That feels strangely sad.", "It does. Want to sit a minute?", "Yes. Just long enough to remember."}, {"This table has a vase. Someone wanted the room to be beautiful.", "Let's leave it where they put it.", "I was hoping you'd say that."}},
    },
    ["location:salon"] = {
        baylon = {{"Scissors, clean towels, disinfectant. Plenty here we can use.", "And maybe a mirror that isn't cracked. Let me look.", "Take your time, but keep the door in sight."}},
        scarlett = {{"If I trim your hair, will you sit still for once?", "Under written protest, perhaps.", "That's all the consent I need to prepare the scissors."}},
    },
    ["location:trailer"] = {
        baylon = {{"Thin walls. We'll check the supports before calling this shelter.", "And the floor, please. It's making noises.", "Noted. Avoid that corner."}},
        scarlett = {{"That window opens outward. Do you think we can use it as an exit?", "Only if the hinge holds.", "Then let's test the hinge while we still have daylight."}},
    },
    ["location:video"] = {
        baylon = {{"If we find a working player, movie night is back on the calendar.", "I'm choosing something with a wonderfully ridiculous plot.", "Then I'm preparing to suffer artistically."}},
        scarlett = {{"This horror cover looks less frightening than our drive here.", "The acting may be worse, though.", "Wonderful. We have standards to lower."}},
    },
    ["location:warehouse"] = {
        baylon = {{"Don't trust a stack just because it hasn't fallen yet.", "I spotted a gap under the pallets. Could be a way around.", "Show me, and keep clear of the load."}},
        scarlett = {{"These crates have fresh scratch marks. Something was moved recently.", "Then somebody's been here. We stay alert.", "I thought so. The dust doesn't match."}},
    },
    ["rest:bed_both"] = {
        baylon = {{"I checked the room. Now I want ten minutes where neither of us has to be brave.", "Then put that serious face on the pillow.", "Only if you're beside me."}, {"If I stay still for five minutes, does the day officially end?", "Only if your brain stays still too.", "That condition may be difficult."}},
        scarlett = {{"You look almost comfortable. Is the bed finally winning against your pride?", "Don't tell the bed. It'll demand recognition.", "Then I'll just hold you while you surrender."}, {"Can you stop being on duty and just hold me?", "Yes. For you, I can.", "Good. That was all I wanted."}},
    },
    ["rest:chair_both"] = {
        baylon = {{"We have two chairs and a few quiet minutes. I intend to use both.", "You're learning. I thought I'd have to confiscate your boots.", "You'd have won that argument."}},
        scarlett = {{"Do you think these chairs used to match? The wood is different.", "A mystery for someone with your talents.", "A mystery I can solve without standing up."}},
    },
    ["rest:floor_bed"] = {
        baylon = {{"If the floor's uncomfortable, we trade places. No debate.", "I know. I'm just glad we're close enough to talk.", "Same here."}},
        scarlett = {{"You know you can sit on the bed with me, right?", "I do. I just wanted to be where I could see the door.", "Then come closer. We can both see it."}},
    },
    ["rest:floor_both"] = {
        baylon = {{"Not the finest seats in town, but the floor's dry and you're here.", "You make that sound almost luxurious.", "I can improve it if you lean closer."}, {"You could ask for a chair. I'm aware chairs exist.", "But you're already down here, and I wanted company.", "Then the floor has won."}},
        scarlett = {{"I wonder how long we can sit here before one of us goes numb.", "Long enough for you to solve the question.", "Then I'll need your arm to stand up."}, {"Can we agree this counts as a picnic without food?", "Only if you promise the food will arrive later.", "Accepted. I knew you'd bargain."}},
    },
    ["rest:floor_chair"] = {
        baylon = {{"Keep the chair. I'll stretch my back on the floor.", "You're impossible to pamper, you know that?", "I learned from a difficult expert."}},
        scarlett = {{"Your chair squeaks every time you move. Want to switch?", "Not if you're comfortable.", "I asked because I wanted to, not because I had to."}},
    },
    ["rest:floor_furniture"] = {
        baylon = {{"We found two places to rest. That's a victory worth sitting still for.", "Then try sitting still without checking your watch.", "For you, I might manage."}},
        scarlett = {{"Different seats, same room. I like this better than being alone.", "Then we'll stay until you feel rested.", "You too. I'm watching."}},
    },
    ["rest:floor_sofa"] = {
        baylon = {{"You take the couch. The floor's fine for me a while.", "That is not a permanent seating arrangement, mister.", "I suspected you'd object."}},
        scarlett = {{"If you're staying on the floor, I'm coming down there too.", "And abandoning the good cushions?", "Yes. The company matters more."}},
    },
    ["rest:furniture_mix"] = {
        baylon = {{"Our furniture arrangement looks ridiculous, but it works.", "Aesthetic excellence was not our first priority.", "Comfort was. Yours in particular."}},
        scarlett = {{"One chair, half a couch, and a borrowed cushion. We're practically royalty.", "Royalty with extremely modest furniture.", "The kind I actually like."}},
    },
    ["rest:radio"] = {
        baylon = {{"Listen to that signal. A human voice is worth sitting still for.", "Even if all it's saying is the weather from last week?", "Sometimes it's enough to hear someone survived."}, {"Hear that? Somebody's broadcasting again.", "Can we listen a little longer?", "As long as we're safe."}},
        scarlett = {{"Is the static stronger when I move this cup? That makes no sense.", "Try moving the cup back.", "You know I will. For science."}, {"The announcer sounds like they're reading from a notebook.", "You hear the details I miss.", "That's why you keep me around."}},
    },
    ["rest:sofa_both"] = {
        baylon = {{"The sofa creaks, but I'm not moving unless the roof falls in.", "I was wondering if you'd ever voluntarily sit down.", "Don't waste the miracle."}, {"You can have the good cushion. I like you comfortable.", "I like you comfortable, too. We may have to negotiate.", "I accept these terms."}},
        scarlett = {{"I claim the corner cushion. It fits my legs better.", "Then I'll take the rest and call it a treaty.", "Excellent. Now scoot closer."}, {"I was going to sit on the other end, but this side has you.", "A sound seating strategy.", "I've learned from a very strategic man."}},
    },
    ["rest:tv"] = {
        baylon = {{"We've got a picture, a chair, and each other. For tonight that's enough.", "You even managed to stop fixing things to watch.", "A rare cultural event."}, {"We used to complain about reruns. Now I'd welcome one.", "Only if you promise not to predict the ending.", "I promise nothing."}},
        scarlett = {{"That actor looks so familiar. Do you remember their name?", "Give me a minute. It's on the tip of my tongue.", "Good. We can argue about it until the credits."}, {"I like the way the room glows when the TV is on.", "I like the way you relax when it is.", "Then sit closer and make it better."}},
    },
}

local function safe(fn)
    local ok, value = pcall(fn)
    if ok then return value end
    return nil
end

local function normalizedName(actor)
    if not actor then return nil end
    -- Display character name first; account username is only a last resort.
    local name = safe(function() return actor:getFullName() end)
    if not name or tostring(name) == "" then
        local descriptor = safe(function() return actor:getDescriptor() end)
        if descriptor then
            local first = safe(function() return descriptor:getForename() end)
            local last = safe(function() return descriptor:getSurname() end)
            name = tostring(first or "") .. " " .. tostring(last or "")
        end
    end
    if not name or tostring(name) == "" then
        name = safe(function() return actor:getUsername() end)
    end
    return tostring(name or ""):lower():gsub("[^%a ]", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
end

local function actorPersona(actor)
    local name = normalizedName(actor)
    if name == "baylon" or name == "baylon grovel" then return "baylon" end
    if name == "scarlett" or name == "scarlett jade" then return "scarlett" end
    return nil
end

function P.resolvePair(pairRecord)
    if WolfBond.Config.baylonScarlettVoiceEnabled == false then return nil end
    local pd = WolfBond.PairedDialogue
    if not pairRecord or not pd or type(pd.resolveSpeaker) ~= "function" then return nil end
    local a = safe(function() return pd.resolveSpeaker(pairRecord, "spouseA") end)
    local b = safe(function() return pd.resolveSpeaker(pairRecord, "spouseB") end)
    if not a or not b or a == b then return nil end
    local pa, pb = actorPersona(a), actorPersona(b)
    if pa and pb and pa ~= pb then
        return { spouseA = pa, spouseB = pb }
    end
    return nil
end

-- Optional direct lookup for private/implied animation dialogue. Never identity
-- a single Baylon or Scarlett without verifying BOTH actors are the named pair.
function P.personaForActor(actor, other)
    if WolfBond.Config.baylonScarlettVoiceEnabled == false then return nil end
    local a, b = actorPersona(actor), actorPersona(other)
    if a and b and a ~= b then return a end
    return nil
end

local function categoryKey(scene)
    local sub = tostring(scene.subcategory or "")
    local source = tostring(scene.source or "")
    if source:find("WolfBond_ChatterPack_", 1, true) == 1 then
        return "pack:" .. sub
    end
    if source == "TDDUP_HomeChatter_PhaseC" and sub:sub(1, 5) == "home_" then
        return "home:" .. sub:sub(6)
    end
    if source:find("TDDUP_LocationChatter", 1, true) == 1 and sub:sub(1, 9) == "location_" then
        return "location:" .. sub:sub(10)
    end
    if source:find("TDDUP_SharedRestMedia", 1, true) == 1 and sub:sub(1, 18) == "shared_rest_media_" then
        return "rest:" .. sub:sub(19)
    end
    if source:find("TDDUP_CarChatter", 1, true) == 1 and sub:sub(1, 7) == "impact_" then
        return "pack:" .. sub
    end
    return nil
end

local function deterministicIndex(scene, count)
    if count < 2 then return 1 end
    local s = tostring(scene.id or "")
    for i = 1, #(scene.lines or {}) do
        s = s .. tostring(scene.lines[i].text or "")
    end
    local hash = 7
    for i = 1, #s do hash = (hash * 33 + s:byte(i)) % 2147483629 end
    return (hash % count) + 1
end

function P.transformScene(scene, pairRecord)
    if type(scene) ~= "table" or type(scene.lines) ~= "table" then return scene end
    if #scene.lines ~= 2 and #scene.lines ~= 3 then return scene end
    -- We never turn pre-marriage meetings or estranged couples into intimate
    -- spouse conversations. This does not override the engine's stage rules.
    local cf = WolfBond.ChatterFramework
    local stage = cf and type(cf.getRelationshipStage) == "function"
        and cf.getRelationshipStage(pairRecord) or "stranger"
    if stage ~= "spouse" then return scene end
    local roles = P.resolvePair(pairRecord)
    if not roles then return scene end
    local key = categoryKey(scene)
    local bank = key and VOICES[key] or nil
    if not bank then return scene end
    local first = scene.lines[1]
    local speaker = first and first.speaker
    local persona = roles[speaker]
    local variants = persona and bank[persona] or nil
    if type(variants) ~= "table" or #variants == 0 then return scene end
    local chosen = variants[deterministicIndex(scene, #variants)]
    if not chosen or #chosen ~= #scene.lines then return scene end
    local copy = {}
    for k, v in pairs(scene) do copy[k] = v end
    copy.lines = {}
    for i = 1, #scene.lines do
        local old = scene.lines[i]
        local line = {}
        for k, v in pairs(old) do line[k] = v end
        line.text = chosen[i]
        copy.lines[i] = line
    end
    copy.personaVoice = "baylon_scarlett"
    return copy
end

P.bankCount = 150
return P
