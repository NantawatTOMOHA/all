require "ProjectALife/Talk/ALifeFactionTalkLines"
require "ProjectALife/Missions/ALifeTaskBoardData"

ProjectALife = ProjectALife or {}

local Text = {}
ProjectALife.TaskBoardText = Text

local Lines = ProjectALife.FactionTalkLines

Text.paths = {
    soft = { text = "I'll take it slow and careful", impact = "Safer, steadier pay" },
    hard = { text = "I'll go in hard and finish it", impact = "Riskier, better pay and more thanks" },
    own = { text = "I'll hand over what I'm carrying", impact = "Done now, smaller pay, more thanks" },
    no = { text = "Not for me", impact = "They find someone else" },
    find = { text = "I'll see what I can find", impact = "Bring it back for the promised pay" },
    have = { text = "Got some on me right now", impact = "Done now, smaller pay, more thanks" },
    worth = { text = "What's it worth to you?", impact = "They tell you what they'll pay" },
    risk = { text = "For that? I'll go where the good stuff is", impact = "Riskier, better pay and more thanks" },
    cant = { text = "Can't help, sorry", impact = "They find someone else" },
}

Text.rows = {
    nudge = { text = "About that job of yours", impact = "Ask how it stands" },
    quit = { text = "I'm out. Find someone else", impact = "Gives the job up and costs you some trust" },
}

Text.lines = {
    clear_house = {
        pitch = { "There's a house near {where} full of them, I can't use the road till it's empty", "The dead moved into a place we need, can you clear it" },
        law = { "Dispatch wants that house near {where} cleared before dark" },
        yes = { "Good, go in quiet, there are more than you think" },
        no = { "Understood, then it stays dead for now" },
        nudge = { "Still not done? The house won't empty itself", "Anything moving in there yet" },
        done = { "Thank you, we can finally sleep over there", "Clean, then, here's what I promised" },
        lapse = { "Too late, they crowded back in", "They've spread out again, the job is gone" },
    },
    escort_walk = {
        pitch = { "I have to get to {where}, and I'm not making it alone", "Will you walk me to {where}? I'll pay what I can" },
        yes = { "Thank God, stay close and keep your head down" },
        no = { "I understand, nobody wants to walk that road" },
        nudge = { "We're not there yet, keep moving", "Don't leave me out here" },
        done = { "I can't thank you enough, take this", "You kept your word, that's rare" },
        lapse = { "You left me behind, I won't forget it", "I made it myself, no thanks to you" },
    },
    fetch_medicine = {
        pitch = { "My boy has a fever, I need antibiotics and clean dressings, try the pharmacy near {where}", "We're out of bandages and the pills ran dry, anything clean will do" },
        yes = { "Hurry, please, I'll wait right here" },
        no = { "Then I'll try someone else, thank you anyway" },
        nudge = { "Did you find anything yet? Time matters", "Please, he's getting worse" },
        done = { "That's exactly what we needed, thank you", "You may have saved a life today" },
        lapse = { "It's too late for it now", "We managed without, no thanks to anyone" },
    },
    bring_water = {
        pitch = { "The well's dry and the pump is shot, I need clean bottles", "Anything wet and safe, I'll take it" },
        yes = { "Boil it first if it's not sealed, I'm begging you" },
        no = { "No problem, we'll ration" },
        nudge = { "Still dry here, how's the search", "Three days of rationing now" },
        done = { "You're a lifesaver", "That will do, we owe you" },
        lapse = { "We got by without it, but not well" },
    },
    fix_generator = {
        pitch = { "The generator's coughing, I need wire and a screwdriver or the lights go out", "No power, no radio, no anything, the generator needs parts" },
        mil = { "Generator's at ten percent, a repair kit is overdue" },
        yes = { "Try the garages first, the house ones are picked clean" },
        no = { "We'll sit in the dark then" },
        nudge = { "It's flickering, hurry", "Any luck with the parts" },
        done = { "That'll keep us running a while", "Light again, thank you" },
        lapse = { "It died last night, too late" },
    },
    recover_crate = {
        pitch = { "A truck went off the road near {where}, the crate in the back is ours", "We dropped supplies in a panic, they're by {where}" },
        yes = { "Careful, others will have noticed it too" },
        no = { "Fair enough, it's probably gone anyway" },
        nudge = { "Still out there? Someone else will take it", "Any sign of the wreck" },
        done = { "That's the one, thank you", "Everything's here, you're honest" },
        lapse = { "Somebody beat you to it", "Too late, it was stripped" },
    },
    scout_road = {
        pitch = { "I need eyes on the road toward {where}, are there wrecks, are there crews", "Tell me what's between here and {where}" },
        law = { "Patrol is short, can you walk the road toward {where} for us" },
        yes = { "Stay low, report what you see, no heroics" },
        no = { "Understood, we'll send someone else" },
        nudge = { "Nothing yet? Don't walk into it blind", "What's on the road" },
        done = { "Good intel, that's what we needed", "That saves us a bad trip" },
        lapse = { "We sent someone else, your report is stale" },
    },
    deliver_message = {
        pitch = { "My people are at {where}, take this note and tell them we're alive", "Carry this to the camp at {where}, they'll know what it means" },
        yes = { "Say it exactly as I told you, and keep the note dry" },
        no = { "Then it stays unsent" },
        nudge = { "Have you delivered it yet? People are waiting", "Don't lose that note" },
        done = { "Thank you, that lifts a weight", "They'll act on it now, good work" },
        lapse = { "They've moved on, the word is useless" },
    },
    haul_planks = {
        pitch = { "The fence has a hole, bring me planks and nails and we'll patch it", "Six planks and a box of nails will hold the line" },
        yes = { "Pile it by the gate, I'll take it from there" },
        no = { "Alright, we'll patch it with scrap" },
        nudge = { "The gap's still open, I can't sleep", "How's the wood coming" },
        done = { "That seals it, thank you", "Good wood, solid work" },
        lapse = { "They got through before you came back" },
    },
    hunt_food = {
        pitch = { "We've had beans for a week, bring us meat and I'll make it worth your while", "Rabbit, deer, anything that isn't from a can" },
        yes = { "Skin it where you shot it, carry it clean" },
        no = { "We'll make the beans last" },
        nudge = { "Empty bellies here, any luck", "Got anything yet" },
        done = { "Now that's a meal, thank you", "The kids will eat well tonight" },
        lapse = { "We ate the last can, too late for it" },
    },
    find_missing = {
        pitch = { "{name} went out two days ago and hasn't returned, last seen near {where}", "Please find {name}, they were heading toward {where}" },
        yes = { "Thank you, whatever you find, tell me" },
        no = { "I understand, I'll keep hoping" },
        nudge = { "Any sign of {name}", "Did you find anything" },
        done = { "Thank God, thank you", "At least now I know, thank you for telling me" },
        lapse = { "It's too late for hope now", "We found them ourselves, don't trouble" },
    },
    guard_gate = {
        pitch = { "I'm two men short, can you hold the gate through the watch", "Somebody needs to stay awake at the gate, it's a long one" },
        mil = { "Post two is vacant, your shift starts now" },
        yes = { "Good, don't open for anyone you don't know" },
        no = { "Then we'll double up and sleep less" },
        nudge = { "Stay sharp, the quiet hours are the worst", "Eyes on the road" },
        done = { "Quiet night, thank you", "You earned this" },
        lapse = { "You left your post, don't come back" },
    },
    burn_pile = {
        pitch = { "There's a pile near {where}, the smell is drawing them, we need it burned", "The bodies have to go before they spread something worse" },
        yes = { "You need planks and something to light it, stay upwind" },
        no = { "Understood, I won't ask again" },
        nudge = { "It's still there, I can smell it from here", "Planks and a light, that's all it takes" },
        done = { "That's cleaner, thank you", "Good, no more flies" },
        lapse = { "They've turned into a bigger problem now" },
    },
    salvage_battery = {
        pitch = { "The truck won't turn over, bring me a good battery and I'll get it moving", "A battery is all I need to get the line going" },
        yes = { "Check it before you carry it, dead ones are everywhere" },
        no = { "Then the truck sits" },
        nudge = { "Still no battery? The engine's cold", "Found one yet" },
        done = { "That'll do it, thank you", "It's still got a charge, nice work" },
        lapse = { "We got one from somewhere else, don't worry" },
    },
    medical_aid = {
        pitch = { "Someone near {where} is bleeding out, bring dressings and disinfectant, I can't leave my post", "{name} needs real treatment, get bandages to them" },
        yes = { "Please be quick, they don't have long" },
        no = { "Then I'll keep pressing the wound" },
        nudge = { "They're weaker, please hurry", "Did the dressings arrive" },
        done = { "You've done a great thing, thank you", "They're stable now, bless you" },
        lapse = { "It's over, we don't need help anymore" },
    },
    get_back_stolen = {
        pitch = { "A crew took our food stores, they're holed up near {where}", "They stole our tools, bring them back and I'll owe you" },
        law = { "Recover the stolen goods near {where} and bring them back intact" },
        yes = { "Watch yourself, they don't give up what they take" },
        no = { "I wouldn't blame you for saying no" },
        nudge = { "Don't get killed over a box of cans", "Any sign of our things" },
        done = { "I never thought I'd see them again, thank you", "That's all of it, I'm in your debt" },
        lapse = { "They moved it, the trail's cold" },
    },
    trade_run = {
        pitch = { "Take this crate to {where}, they'll hand you something in return, bring it back", "I need a trader who won't skim, will you carry it" },
        yes = { "Count it when you hand it over, count it when you get it back" },
        no = { "I'll find another mule" },
        nudge = { "The crate's not going to deliver itself", "Did they pay you in full" },
        done = { "Fair exchange, thank you", "You didn't skim, I noticed" },
        lapse = { "They won't deal with me now, thanks to you" },
    },
    hunt_pack = {
        pitch = { "A pack keeps drifting along the road near {where}, hunt it down before it finds us", "They're moving as one, tight, near {where}, end it" },
        yes = { "Pick your ground and make it count, don't let them circle you" },
        no = { "Alright, we'll keep the road closed" },
        nudge = { "They're still out there, we heard them last night", "Is the road safe yet" },
        done = { "That's a relief, thank you", "Now we can finally move" },
        lapse = { "They found the camp first, you're late" },
    },
    light_beacon = {
        pitch = { "Climb to the high point near {where} and set a signal fire, we need a light for the others", "We need a light up high so the others know where to come" },
        yes = { "Take the matches, get up there quick and get down quicker" },
        no = { "We'll find another way to signal" },
        nudge = { "It's getting dark, is the light up", "Keep it burning" },
        done = { "They'll see it, thank you", "Perfect, now we wait" },
        lapse = { "No signal came, we lost them" },
    },
    restore_power = {
        pitch = { "The breaker panel near {where} is burnt out, a spliced wire will bring the lights back", "There's a dead line near {where}, bring a wire and a screwdriver" },
        yes = { "Careful, the wires may be live, wear gloves if you have any" },
        no = { "We'll stay dark" },
        nudge = { "Still dark, any luck", "Found the wire" },
        done = { "There it is, bright as day, thank you", "That's one less thing to worry about" },
        lapse = { "The line's dead for good, it's too late" },
    },
    find_radio_part = {
        pitch = { "The radio needs parts, find electronics scrap and batteries and bring what you can", "We've lost contact, bring scrap and a few batteries" },
        yes = { "Don't come back without most of it" },
        no = { "Then we stay deaf" },
        nudge = { "No parts yet? We're blind without the radio", "Anything from the electronics" },
        done = { "That's it, now we can listen again", "You've saved our link, thank you" },
        lapse = { "We've given up on that radio" },
    },
    rescue_trapped = {
        pitch = { "Someone is pinned in a house near {where}, the dead are all around it, get them out", "We heard knocking from a house near {where}, there's a survivor in there" },
        yes = { "Clear a way first, they can barely move" },
        no = { "Then they're on their own, God help them" },
        nudge = { "Still no word, are they alive", "Hurry, we heard them again" },
        done = { "You got them out, I owe you everything", "They're alive, thank you" },
        lapse = { "We went in too late, it's over" },
    },
    guard_harvest = {
        pitch = { "The crows and the thieves are both at the tomatoes, stand guard near {where}", "Watch the field until the last row is in" },
        yes = { "Scare them off, don't waste ammo on crows" },
        no = { "I'll hire a kid then" },
        nudge = { "Something's in the beans, go look", "Is the field quiet" },
        done = { "Every plant is accounted for, thank you", "That's a good haul, here's your share" },
        lapse = { "Half of it is gone, I blame the timing" },
    },
    meet_contact = {
        pitch = { "Take this note to my contact near {where}, no questions, hand it over in person", "Meet my contact out by {where}, give him this and say nothing" },
        yes = { "Don't be late, and don't look nervous" },
        no = { "Then I'll send someone I trust less" },
        nudge = { "He's waiting, you're late", "Keep that note out of sight" },
        done = { "Good, he gave me the nod", "That's one thing off my back" },
        lapse = { "He left, you cost us a deal" },
    },
    silence_alarm = {
        pitch = { "An alarm has been wailing near {where} for an hour, it'll bring every dead one in the county", "Shut that siren near {where} down before it pulls a crowd" },
        yes = { "Smash it or cut the power, anything, just stop it" },
        no = { "Then we run and hope" },
        nudge = { "Still wailing, hear it", "It's drawing more by the minute" },
        done = { "Blessed quiet, thank you", "They'll drift off now, good work" },
        lapse = { "It drew a crowd, too late" },
    },
    check_neighbor = {
        pitch = { "The family near {where} hasn't come out in days, I'm afraid to look myself", "Can you knock on the house near {where} and tell me what you see" },
        yes = { "Be gentle, and tell me the truth" },
        no = { "I'll go myself, then" },
        nudge = { "Anything? Please don't keep me waiting", "Did you reach the house" },
        done = { "Thank you, even bad news is better than none", "I'm glad they're safe" },
        lapse = { "I found out another way, don't worry" },
    },
    find_cloth = {
        pitch = { "We're out of bandages, any clean sheets will do, we'll cut them up", "Bring me cloth, the cleaner the better" },
        yes = { "Boil what you can, wash what you can't" },
        no = { "We'll use what we have" },
        nudge = { "We're down to the last strip, hurry", "How much cloth" },
        done = { "That's what we needed, thank you", "You may have saved several, truly" },
        lapse = { "We used our shirts, don't worry" },
    },
    lure_horde = {
        pitch = { "A big group is camped on the road near {where}, draw them off with noise", "If you can pull them away from the road, we can slip past" },
        yes = { "Make your noise, then run, don't fight, and don't lead them back" },
        no = { "Alright, we'll find another way around" },
        nudge = { "They haven't moved yet, we're pinned", "Did the noise work" },
        done = { "Brilliant, they bought it, thank you", "That's a weight off, take this" },
        lapse = { "They stayed put, we gave up" },
    },
    relay_radio = {
        pitch = { "A crew is heading for the next camp and they have no idea, take this radio to the high ground near {where} and send the warning", "Set this radio up near {where}, there are raiders on the road and the next camp must hear it" },
        yes = { "Run, don't walk, we've no time" },
        no = { "Understood, may the road be kind to them" },
        nudge = { "Have they been warned yet? Every hour counts", "Is the radio on" },
        done = { "Good, they'll be ready, thank you", "You may have saved that whole camp" },
        lapse = { "They were hit before the warning went out" },
    },
    check_lookout = {
        pitch = { "The lookout near {where} went silent, climb up and tell me why", "I haven't heard from the tower in a day, go see" },
        mil = { "Observation post near {where} is silent, verify and report" },
        yes = { "Careful, we don't know who's up there now" },
        no = { "Alright, I'll send someone sturdier" },
        nudge = { "No word from the tower yet", "What's up there" },
        done = { "So that's what happened, thank you", "Good to know, we'll cover it" },
        lapse = { "We sent someone else already" },
    },
}

Text.general = {
    ["TB_GEN.busy"] = { any = { "You've got a job from me already, finish that first", "One thing at a time, the job's still open" } },
    ["TB_GEN.none"] = { any = { "Nothing right now, ask me later", "No work today, come back another time" } },
    ["TB_GEN.missing"] = { any = { "You're missing something, I don't see it all", "Not everything's here, check your pack" } },
    ["TB_GEN.stale"] = { any = { "That offer's gone cold, ask me again", "Too slow, I found somebody else" } },
    ["TB_GEN.quit"] = { any = { "Fine, I'll find someone else, but I'll remember this", "Walking out on it, then, noted" } },
    ["TB_GEN.own"] = { any = { "That'll do, you had it on you all along", "Straight from your pack, no questions" } },
    ["TB_GEN.sit"] = { any = { "Our people left a job open, it's yours if you want it", "There's a run waiting for you, ask around the crew" } },
    ["TB_GEN.how"] = { any = { "So how do you want to play it?", "How you gonna handle it, quiet or loud?", "Your call how, just get it done",
        "You going in careful, or all at once?" } },
    ["TB_GEN.worth"] = { any = { "I'll pay fair.. and more if you're brave enough to go where it's still stocked",
        "Whatever I can spare, and a little extra if you take the risky way", "Fair pay, promise.. how you get it is your business, the fast way's the dangerous one" } },
}

local suffixes = { "pitch", "yes", "no", "nudge", "done", "lapse" }

function Text.merge()
    for id, set in pairs(Text.lines) do
        for _, name in ipairs(suffixes) do
            local pool = set[name]
            if type(pool) == "table" then
                local entry = { any = pool }
                if name == "pitch" then
                    if type(set.law) == "table" then entry.law = set.law end
                    if type(set.mil) == "table" then entry.mil = set.mil end
                end
                Lines.sets["TB_" .. string.upper(id) .. "." .. name] = entry
            end
        end
    end
    for key, set in pairs(Text.general) do Lines.sets[key] = set end
end

Text.merge()

return Text
