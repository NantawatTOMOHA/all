require "ProjectALife/Talk/ALifeFactionTalkLines"
require "ProjectALife/Talk/ALifeTalkRowLines"

ProjectALife = ProjectALife or {}

local Lines = ProjectALife.FactionTalkLines
local B = {}
ProjectALife.FollowBLines = B

B.sets = {
    ["FB_OFFER.man_building"] = {
        any = { "Hey, you, got a minute, I need somebody to sit on a building for a few hours, it pays",
            "You look like you can hold a window, I've got work if you want it" },
        civ = { "Excuse me, can you watch a place for us a while, we'll make it worth your time",
            "We're short on hands, could you keep an eye on that building for a bit, we'll pay" },
        work = { "Got a post that needs a body in it a few hours, easy money if you're up for it",
            "You, yeah, you, need a job, hold a building for us and we'll square it" },
        rescue = { "Could you watch that building for us a while, we can't spare anyone, we'll pay you back",
            "We need eyes on that place and everyone's busy, will you take it, we'll make it right" },
        out = { "You want some work, sit in that building and watch the road, pay's decent",
            "Need somebody to babysit a window, you in or not" },
    },
    ["FB_OFFER.lookout"] = {
        any = { "I need somebody up high watching the street a few hours, you in",
            "Want a job, go up top and tell us what moves, we'll pay for it" },
        civ = { "Could you go up and keep watch for us, we can't see the road from down here, we'll pay",
            "We need a lookout, someone steady, you look steady, will you do it" },
        work = { "Need a set of eyes on a roof or upstairs, easy work, decent pay, interested",
            "Sit up high, shout if you see a crew, we'll pay when you're done" },
        rescue = { "We need someone upstairs watching the road, we'll make it worth it, can you do that",
            "Please, a lookout, just a few hours, we'll pay you back properly" },
        out = { "Need a lookout, climb up, watch, shout, pay's fair, you want it",
            "You, go up and watch the road for us, we pay for the trouble" },
    },
    ["FB_OFFER_NO.ok"] = {
        any = { "Fine, I'll find somebody else", "Your loss, the offer's gone" },
        civ = { "No worries, I understand, maybe another time", "That's alright, I'll ask around" },
        out = { "Suit yourself, don't come crying later", "Your call, offer's off" },
        raid = { "Wasted my breath, get lost", "Fine, forget it" },
    },
    ["FB_TRADE.ok"] = {
        any = { "Deal, that's a fair swap", "Done, we're square", "Good, nice doing business" },
        civ = { "Thank you, that really helps us, and here's yours", "That works for me, thanks, take this" },
        work = { "Fair enough, here you go, we're even", "Sound deal, take it" },
        rescue = { "Thank you, we needed that, here's your side", "Good, that helps both of us" },
        out = { "Alright, a fair trade, don't make it a habit", "We're even, keep your hands where I can see them" },
    },
    ["FB_TRADE.cold"] = {
        any = { "I'm keeping what I've got, come back when I know you better", "Not at that price, you're asking too much for a stranger" },
        out = { "No deal, I don't do business with people I don't know", "Not today" },
    },
    ["FB_TRADE.nothing"] = {
        any = { "I've got nothing I can spare right now", "Cupboard's bare, nothing to swap" },
        civ = { "I wish I could, I need everything I have", "We're running low ourselves, sorry" },
        out = { "Nothing to trade, try the next crew", "I don't have a thing to spare" },
    },
    ["FB_TRADE.poor"] = {
        any = { "You've got nothing I want that's worth it", "Nothing in your pack covers that, come back with more" },
        civ = { "I'd love to but nothing you have matches, I'm sorry", "That doesn't cover it, I can't give it away" },
        out = { "Your junk won't cover this, bring real stuff", "Not enough, show me something better" },
    },
    ["FB_RESUPPLY.go"] = {
        any = { "We're dry, back to the stash, keep your head down", "Almost out, heading home to restock" },
        law = { "Low on rounds, falling back to resupply", "Ammo's thin, we're pulling back to the post" },
        mil = { "Resupply, we're moving out, hold the line without us", "Low on mags, returning to base for restock" },
        out = { "Running empty, we go back for more, don't follow", "Dry, we're heading home, stay out of our way" },
    },
    ["FB_RESUPPLY.back"] = {
        any = { "Restocked, let's go", "Full again, back to work" },
        law = { "Resupplied, back on patrol", "Loaded up, moving out" },
        out = { "Packed again, let's move", "Full mags, now we're talking" },
    },
}

B.encounter = {
    ["visit_lost|ENC_SURPRISE"] = { "Oh thank God, someone, please wait, we're lost out here", "Hey, hello, sorry, can you spare a second, we need help" },
    ["visit_lost|ENC_CALLOUT"] = { "Hello in there, we're not trouble, we just need some help" },
    ["visit_lost|ENC_BASE_CALLOUT"] = { "Anyone home, please, we only need a hand, nothing more" },
    ["visit_lost|ENC_ASK_HELP"] = { "We lost our way and our food, can you help us out a little" },
    ["visit_wary|ENC_SURPRISE"] = { "Who's there, stop where you are, who are you", "Easy, don't move, what are you doing out here" },
    ["visit_wary|ENC_CALLOUT"] = { "Don't come closer, say who you are first" },
    ["visit_wary|ENC_BASE_CALLOUT"] = { "Whoever's inside, we're watching the door, come out slow" },
    ["visit_peddler|ENC_SURPRISE"] = { "Hey, friend, got a minute, I might have something you need", "Psst, over here, I'm not looking for a fight, I'm looking to trade" },
    ["visit_peddler|ENC_CALLOUT"] = { "Hello, anybody, I've got things to swap if you've got things to spare" },
    ["visit_peddler|ENC_BASE_CALLOUT"] = { "Door's yours, I only want to talk about a swap" },
    ["camp_welcome|ENC_SURPRISE"] = { "Hey there, friend, you're welcome at the fire, come say hi", "Easy, you're alright, we know you, come closer" },
    ["camp_welcome|ENC_CALLOUT"] = { "We've got a fire going, come out and warm up" },
    ["camp_welcome|ENC_BASE_CALLOUT"] = { "No trouble here, come and sit a minute" },
    ["camp_welcome|ENC_ASK_HELP"] = { "We could use a steady hand around the camp, you in" },
    ["camp_guarded|ENC_SURPRISE"] = { "Lower the weapon, this is our camp, nobody gets hurt", "Gun down, slowly, then we talk" },
    ["camp_guarded|ENC_CALLOUT"] = { "Weapon down and come out, this is our camp" },
    ["camp_guarded|ENC_BASE_CALLOUT"] = { "Inside the house, weapons down and step out" },
    ["camp_toll|ENC_SURPRISE"] = { "This camp has a price, stop and pay it", "Stop, you're on our ground, it costs to walk through" },
    ["camp_toll|ENC_CALLOUT"] = { "Pay up or turn around, those are your options" },
    ["camp_toll|ENC_BASE_CALLOUT"] = { "Inside, come out and pay what you owe us" },
    ["camp_night|ENC_SURPRISE"] = { "Not at this hour, who goes there, say it now", "It's night, nobody wanders in here, who are you" },
    ["camp_night|ENC_CALLOUT"] = { "Stay inside or come out slow, but say who you are" },
    ["camp_night|ENC_BASE_CALLOUT"] = { "Night, whoever's in there, come out and talk, hands visible" },
    ["car_help|ENC_SURPRISE"] = { "Hey, over here, our engine died, can you give us a hand", "Please, wait, the car's dead and we've got nothing, help us" },
    ["car_help|ENC_CALLOUT"] = { "Anyone in there, we've broken down, we only need a hand" },
    ["car_help|ENC_BASE_CALLOUT"] = { "Hello, car trouble out here, can you help" },
    ["car_help|ENC_ASK_HELP"] = { "Fuel, a part, anything, we're stuck, can you spare something" },
    ["car_bait|ENC_SURPRISE"] = { "Friend, thank God, our car died, come take a look", "Over here, just you, we need a hand with the engine" },
    ["car_bait|ENC_CALLOUT"] = { "Hello, we're stuck, please, come out and help" },
    ["car_bait|ENC_BASE_CALLOUT"] = { "Open up, we broke down, we only want a hand" },
    ["car_bait|ENC_ASK_HELP"] = { "Come closer and help us with the hood, it's quick" },
    ["car_wave|ENC_SURPRISE"] = { "Hold up, vehicle trouble, identify yourself", "Stop there, this road's tied up, state your business" },
    ["car_wave|ENC_CALLOUT"] = { "Inside, step out, we're dealing with a breakdown" },
    ["car_wave|ENC_BASE_CALLOUT"] = { "Occupants, step out, we've a vehicle down on the road" },
    ["car_swap|ENC_SURPRISE"] = { "Hey, got a spare part or some gas, we can swap for it", "Hello, car's dead, we've got goods to trade if you've got the part" },
    ["car_swap|ENC_CALLOUT"] = { "Anybody, we need a part, we can pay in kind" },
    ["car_swap|ENC_BASE_CALLOUT"] = { "Open up, we can swap, we just need a part" },
    ["road_toll|ENC_SURPRISE"] = { "Road's ours, pay to pass or turn back", "Stop, there's a toll, hand it over and go" },
    ["road_toll|ENC_CALLOUT"] = { "Pay the toll or this road ends here for you" },
    ["road_toll|ENC_BASE_CALLOUT"] = { "Inside, come out and pay the road tax" },
    ["road_hit|ENC_SURPRISE"] = { "Stop right there, empty your pockets and live", "Not a sound, drop everything and walk away" },
    ["road_hit|ENC_CALLOUT"] = { "Come out, hands up, and leave your stuff" },
    ["road_hit|ENC_BASE_CALLOUT"] = { "Open up and hand it over, nobody has to bleed" },
    ["road_stop|ENC_SURPRISE"] = { "Checkpoint, stop where you are, hands visible", "Halt, this road's controlled, tell me your business" },
    ["road_stop|ENC_CALLOUT"] = { "Step out of the building, checkpoint inspection" },
    ["road_stop|ENC_BASE_CALLOUT"] = { "Inside, step out for inspection, now" },
    ["road_scared|ENC_SURPRISE"] = { "Please, don't shoot, we're just trying to get through", "Hey, stop, are you with them, we're just passing" },
    ["road_scared|ENC_CALLOUT"] = { "Please, we don't want trouble, are you safe" },
    ["road_scared|ENC_BASE_CALLOUT"] = { "Please, whoever's there, we're not armed, we just want past" },
    ["road_scared|ENC_ASK_HELP"] = { "Can you get us past this stretch, we're scared, please" },
}

for key, set in pairs(B.sets) do
    Lines.sets[key] = set
end
for key, list in pairs(B.encounter) do
    Lines.encounter[key] = list
end

return B
