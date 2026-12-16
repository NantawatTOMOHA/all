-- TDDUP / WolfBond v1.1.36: extended location dialogue content.
-- Loaded after the original Location Chatter runtime; no new event hooks.
-- Six three-line dialogues per spouse voice in each new category.
WolfBond = WolfBond or {}
local LC = WolfBond.LocationChatter
if not LC or type(LC.registerCategory) ~= "function"
    or type(LC.registerRoomType) ~= "function"
    or type(LC.registerZoneType) ~= "function" then
    print("[TDDUP Location Expansion v1.1.36] Original Location Chatter runtime not ready")
    return
end

local DECKS = {
    liquor = {
        female = {
            {"The shelves are still full of fancy labels.", "Labels don't tell us what's safe to drink.", "No, but they do tell us somebody had expensive taste."},
            {"I used to judge a bottle by the picture on it.", "Your famously scientific method?", "It worked exactly once, and I'm proud of it."},
            {"Look at these tiny cocktail umbrellas.", "Those might actually cheer up the kitchen.", "Excellent. Emergency morale equipment."},
            {"I wonder whether this place sold any decent mixers.", "Let's check sealed drinks before anything else.", "Sensible. My imaginary bartender approves."},
            {"That whole wall of bottles feels strange now.", "We don't need to carry everything we see.", "I know. A few useful things and we're gone."},
            {"There might be corkscrews and clean glassware.", "We could use those more than the alcohol.", "Look at us, becoming very practical customers."},
        },
        male = {
            {"Let's check for sealed drinks and useful kitchen tools.", "And maybe something with a ridiculous label.", "I'll allow a brief tour of bad advertising."},
            {"Glass all over the floor. Watch where you step.", "I see it. You watch the back room.", "Deal. Nobody gets cut shopping for cups."},
            {"I think that shelf used to hold the expensive bottles.", "How can you tell?", "From the prices. Still couldn't afford them."},
            {"We need containers more than a liquor collection.", "I found a sturdy bottle and a funnel.", "Those I can justify carrying home."},
            {"A place like this might have clean bar towels.", "And cocktail umbrellas, which are vital.", "I won't argue with our head of morale."},
            {"Let's leave the broken bottles where they are.", "No dramatic tasting session?", "Not until we invent a much safer world."},
        },
    },
    video = {
        female = {
            {"A whole video store. We should pick a movie night.", "We still need something to play it on.", "Details, darling. Let me have my dream."},
            {"I wonder which tapes got rented the most.", "The empty cases might tell us.", "This is detective work I actually enjoy."},
            {"Look, somebody alphabetized the horror aisle.", "In this world, that feels a little unnecessary.", "Horror movies had better special effects, at least."},
            {"I miss arguing over what to watch together.", "You picked the film and fell asleep halfway.", "And you loved every minute of it."},
            {"If we find a working VCR, I'm claiming this place.", "Let's find a power source first.", "You bring logic to all my beautiful schemes."},
            {"This cover art is aggressively dramatic.", "Let me see. That's a lot of lightning.", "And not a single useful survival tip."},
        },
        male = {
            {"We could make a real movie night if we find a player.", "I'll choose something with terrible acting.", "I'll bring popcorn, if popcorn still exists."},
            {"All these tapes need somewhere dry to live.", "So you're planning a whole media shelf?", "I prefer the term essential morale infrastructure."},
            {"Remember the last film we saw together?", "I remember you predicting every twist.", "I was right about at least one of them."},
            {"The instruction manuals might be behind the counter.", "You'd read a VCR manual on a date?", "Only if you insisted we call it a date."},
            {"There may be blank tapes we can reuse.", "For what, exactly?", "Future documentaries about our spectacular survival."},
            {"Let's check this aisle without knocking down the racks.", "I'll be gentle with cinematic history.", "That's all any of us can ask."},
        },
    },
    cafe = {
        female = {
            {"If there's even one clean coffee mug here, I want it.", "I'll check the counter while you browse.", "Good. My standards are small but specific."},
            {"This place must have smelled incredible in the morning.", "Coffee and toast, probably.", "Now I'm hungry and nostalgic. Excellent."},
            {"Can we pretend we're on an ordinary coffee date?", "For five minutes, if we watch the doors.", "Deal. Safest date in town."},
            {"Look at the chalkboard menu. So many choices.", "We can still make a couple at home.", "Then I'm ordering something unnecessarily fancy."},
            {"I wonder if the grinder survived.", "Check the cupboards. I'll find a container.", "You make my coffee ambitions sound organized."},
            {"It's odd seeing all these empty tables.", "We can take our time for a minute.", "Thanks. I just wanted to remember what this felt like."},
        },
        male = {
            {"Coffee beans, filters, and mugs. That's the practical list.", "You forgot a little treat for me.", "I'll revise the list immediately."},
            {"You want a table by the window?", "Only if you sit across from me.", "Then we've got ourselves a date."},
            {"This espresso machine looks complicated.", "You mean you can't fix it with a wrench?", "I said complicated, not impossible."},
            {"There might be sealed tea behind the counter.", "I'll check; you look for coffee.", "A perfectly balanced partnership."},
            {"I miss bringing you coffee before you asked.", "You still do when we have any.", "Then I intend to keep doing it."},
            {"Let's not linger if the windows are open.", "One minute to check the pastry case?", "One minute. You negotiate well."},
        },
    },
    icecream = {
        female = {
            {"An ice cream shop. This is cruel.", "The freezers probably stopped a long time ago.", "I know. I'm mourning the possibilities."},
            {"Do you remember my favorite flavor?", "I remember you always stole some of mine.", "That's not a flavor. That's a tradition."},
            {"Look at those bright little menus.", "You still get to pick an imaginary cone.", "Then I'm getting three scoops and no judgment."},
            {"I wonder if any toppings survived in sealed jars.", "We'll check the dry shelves.", "You understand the importance of sprinkles."},
            {"This place used to make people smile.", "You just smiled when we walked in.", "Guilty. The sign got me."},
            {"If we ever make frozen dessert again, I want a proper bowl.", "Noted. Bowl goes on the scavenging list.", "Romance lives in the details."},
        },
        male = {
            {"I can almost hear the little bell over the door.", "And somebody asking for extra sprinkles.", "I know exactly who that somebody was."},
            {"There might be good mixing bowls in the back.", "And syrup. Don't forget the syrup.", "Your priorities are impeccable."},
            {"What would you order if the machines worked?", "Something with more chocolate than sense.", "Then we'd need two spoons."},
            {"Check that freezer carefully. The power's been gone.", "I know. No mysterious melted surprises.", "That's the kind of caution I appreciate."},
            {"We could learn to make ice cream at home someday.", "You're volunteering to churn it?", "Apparently I just did."},
            {"Let's see whether the shop has sealed dry ingredients.", "I'll check the cupboards.", "Good. We'll salvage the parts that are safe."},
        },
    },
    bakery = {
        female = {
            {"This place smells like flour and old dreams.", "Mostly flour, I think.", "Let me be dramatic around a bakery."},
            {"If we find yeast, I may actually cheer.", "Then check the sealed containers.", "I'm on it. Nothing comes between me and good bread."},
            {"Look at these cake pans. They're adorable.", "We could use one for a birthday.", "That is the best excuse I've heard all week."},
            {"I miss warm bread straight from the oven.", "We can try baking when we're home.", "You have just acquired a very willing assistant."},
            {"Somebody left a recipe pinned to the wall.", "We can copy it down if it's useful.", "I'm copying the dessert part first."},
            {"Tell me those racks are as useful as they look.", "For cooling food? Absolutely.", "Then they're coming home with us."},
        },
        male = {
            {"Flour, yeast, pans, and clean utensils. That's our list.", "And something to decorate a cake with.", "Adding frosting to the strategic inventory."},
            {"I never appreciated bakeries enough before.", "I certainly appreciated them for both of us.", "Yes, I remember your enthusiasm."},
            {"That oven might be worth studying.", "Planning a bakery in the safehouse?", "I'm planning bread that doesn't taste like defeat."},
            {"There could be sealed ingredients in the storeroom.", "I'll check labels and dates.", "Good. No guessing with old food."},
            {"A loaf of fresh bread would improve any day.", "Even one of these days?", "Especially one of these days."},
            {"Watch the flour dust if we disturb those sacks.", "I'll move carefully.", "Good. Let's keep our lungs for breathing."},
        },
    },
    laundromat = {
        female = {
            {"Look at all these washers. Imagine doing laundry in bulk.", "Imagine finding enough power and water.", "Please stop spoiling my luxury fantasy."},
            {"I miss clothes that smelled like fresh detergent.", "We can still look for sealed soap.", "Then we have a mission."},
            {"Somebody left a basket full of mismatched socks.", "It happens even at the end of the world.", "The mystery survives humanity."},
            {"Do you think any of these dryers work?", "We can inspect one when it's safe.", "You say the sweetest mechanical things."},
            {"This place makes me miss ordinary errands.", "I never thought I'd say that about laundry.", "Neither did I, but here we are."},
            {"I want the biggest clean laundry basket we can carry.", "Then you get to choose one.", "Careful. That's how you spoil me."},
        },
        male = {
            {"Detergent, clothespins, and baskets are worth checking.", "And a machine that doesn't rattle like a truck.", "One miracle at a time."},
            {"There might be a manual for these washers.", "You'd actually read it, wouldn't you?", "Every page, if it gets our clothes clean."},
            {"A laundromat used to mean a wasted afternoon.", "Now it sounds almost peaceful.", "I'd take an ordinary afternoon with you."},
            {"Check the supply closet for unopened soap.", "I'll look behind the counter.", "Good. We can split the search."},
            {"Those dryers might hold forgotten clothes.", "I'll check carefully before reaching in.", "Exactly. No blind surprises."},
            {"We could organize a better laundry corner at home.", "Are you proposing domestic luxury?", "I suppose I am. Don't tell anyone."},
        },
    },
    hotel = {
        female = {
            {"I wonder what this hotel was like when it was busy.", "Probably noisy, with terrible coffee.", "Then it was just like every place we visited."},
            {"Look at that lobby furniture. It's almost fancy.", "Could be useful if it's in good condition.", "I vote for a proper chair at home."},
            {"I used to love leaving the luggage in a hotel room.", "You also unpacked every single thing.", "I like making strange places feel ours."},
            {"All those numbered doors make me nervous now.", "We'll check them one at a time.", "Good. I prefer adventures with a plan."},
            {"If the beds are clean, we might get spare linens.", "We'll inspect them carefully.", "I promise not to steal every pillow."},
            {"I almost miss those tiny shampoo bottles.", "There may be sealed ones at reception.", "Please tell me we can keep the tiny luxury."},
        },
        male = {
            {"Let's keep track of exits before exploring guest rooms.", "You think somebody left the good towels?", "We can look, after we find our way back."},
            {"A hotel might have clean blankets in storage.", "I'll check the linen closet.", "Good. Take only what we can carry."},
            {"I remember you rating hotels by the pillows.", "It was a perfectly valid system.", "And an extremely strict one."},
            {"This lobby must have been full of people once.", "It's strange hearing only our footsteps.", "I know. Stay close."},
            {"The front desk might have a map of the building.", "And a list of amenities?", "I admire your optimism."},
            {"We could use a proper bed frame if one survives.", "You're thinking of redecorating again.", "I'm thinking of sleeping well beside you."},
        },
    },
    arcade = {
        female = {
            {"No way. An arcade. I used to be dangerous at these.", "Dangerous how?", "I made losing look very dramatic."},
            {"If one machine still worked, I'd challenge you.", "I'd accept, provided you explain the controls.", "Absolutely not. That's my advantage."},
            {"Look at all those faded prize tickets.", "You'd still try to win a stuffed animal.", "I would win you the most ridiculous one."},
            {"I miss the noise of all the games together.", "It's certainly quieter now.", "Don't make it sad. Let's find the fun part."},
            {"Remember when I beat your high score?", "I remember you celebrating for an hour.", "It was a historic achievement."},
            {"There's a whole row of racing games.", "So you can criticize my imaginary driving?", "You know me so well."},
        },
        male = {
            {"I bet you could still beat me at half these games.", "Only half?", "I was being generous to myself."},
            {"Those machines might have useful electrical components.", "You found a practical reason to visit an arcade.", "It took me six seconds."},
            {"I miss having nothing important to worry about here.", "We could pretend for a minute.", "I could use that minute with you."},
            {"A working pinball machine would be a miracle.", "I'd settle for a handful of intact parts.", "Fair. We can save the miracle for later."},
            {"You'd go straight to the prize counter, wouldn't you?", "And I'd get you a terrible stuffed animal.", "Then I'd keep it forever."},
            {"Let's stay alert even if the room looks harmless.", "The zombies don't care about high scores.", "Unfortunately, neither do I right now."},
        },
    },
    militarysurplus = {
        female = {
            {"Now this is the kind of shop where every shelf has a story.", "And half the stories need fact-checking.", "Fine. You handle the sensible half."},
            {"If there's a sturdy backpack here, I want to see it.", "Check the straps before you fall in love.", "You're a harsh but useful shopping companion."},
            {"Look at those old field manuals.", "Some might be genuinely useful.", "Then let's find the ones with diagrams."},
            {"I wonder who bought these boots before everything happened.", "Someone hoping they'd last a long time.", "Let's hope the next pair does."},
            {"This jacket looks impressive and very uncomfortable.", "Try moving your shoulders in it.", "You make fashion practical. Again."},
            {"There might be mess kits and waterproof bags in the back.", "Those would earn their weight.", "Excellent. We agree on the interesting shelves."},
        },
        male = {
            {"Boots, packs, rain gear. Quality over quantity.", "I'm checking the patches and badges first.", "I'll pretend not to notice your detour."},
            {"Some of this surplus is older than both of us.", "Does old mean useless?", "Not if it was built well."},
            {"Check the seams on those jackets.", "Already doing it. You taught me.", "Apparently my lectures were useful."},
            {"A proper compass would be worth its weight.", "And a map that isn't fifty years old.", "A very fair condition."},
            {"We should look for water containers and field kits.", "I'll check the camping section.", "Good. Nothing fancy required."},
            {"That helmet looks dramatic but might not fit.", "Please tell me you're not trying it on.", "Only if you promise not to laugh."},
        },
    },
    checkpoint = {
        female = {
            {"A military checkpoint. I don't like how exposed this is.", "We'll keep moving and watch the barriers.", "Good. No sightseeing from the middle of the road."},
            {"Somebody tried very hard to control this crossing.", "And it didn't stay controlled.", "Then let's not assume it's safe now."},
            {"Those barricades look like trouble for the car.", "We'll go slow and pick a clear route.", "My suspension thanks you."},
            {"This place gives me an awful feeling.", "I feel it too. We don't need to linger.", "That's the most romantic answer available."},
            {"I wonder whether they left supplies behind.", "Only worth checking if we can get out again.", "Agreed. Exits before loot."},
            {"If there's a guard booth, we approach carefully.", "And never block the way out.", "Deal. I want both of us leaving."},
        },
        male = {
            {"Checkpoint ahead. Let's look for a safe route first.", "I'll watch the fences and blind corners.", "Good. Keep the exits in sight."},
            {"Those barriers could do a number on our tires.", "Then we don't squeeze through blindly.", "Exactly. We can walk the route if needed."},
            {"Someone might have left a map or radio here.", "If the post is safe to search.", "Right. No supply is worth getting trapped."},
            {"This was supposed to keep people safe.", "It doesn't look like it worked.", "No. We should respect what went wrong here."},
            {"Stay close around the guard structures.", "I wasn't planning to wander.", "Good. I prefer our team intact."},
            {"Let's not treat this like a shortcut without checking.", "I'll look for open space beyond the gate.", "Then we'll decide together."},
        },
    },
    police = {
        female = {
            {"This station feels strange without anyone at the desk.", "We'll stay alert and check the exits.", "Good. The quiet is getting to me."},
            {"I wonder whether the evidence lockers are still sealed.", "We should only take what keeps us safe.", "That was my thought. No curiosity detours."},
            {"Look at these abandoned report forms.", "So many ordinary emergencies on paper.", "And now one enormous emergency outside."},
            {"Do you think the radios still have batteries?", "Worth checking if we can do it safely.", "Then I volunteer as chief button inspector."},
            {"I used to feel safe seeing a police station.", "I know. We'll make our own safe exit.", "Thank you. I needed to hear that."},
            {"There might be first-aid kits in the offices.", "I'll check with you, not ahead of you.", "Excellent. My favorite kind of backup."},
        },
        male = {
            {"Police stations can have supplies, but also blind corridors.", "We'll work room by room.", "Good. Nobody runs off alone."},
            {"Check the office cabinets for maps and batteries.", "I'll watch the hall while you search.", "Then we trade places."},
            {"That holding area is one place I don't want to get stuck.", "Agreed. We leave every door accessible.", "Exactly. No closed-in surprises."},
            {"A working radio might help us, if we find one.", "I can check the desk equipment.", "Carefully. Old wiring and dark corners."},
            {"I wish someone were still here to answer questions.", "We can still make decisions together.", "We can. That's something."},
            {"Let's inspect the emergency kits before the armory.", "You always start with first aid.", "It's what I want ready for both of us."},
        },
    },
    firehouse = {
        female = {
            {"Look at this firehouse. They must have moved fast every day.", "And hauled a lot of equipment.", "I'm suddenly impressed by every stairwell."},
            {"Those jackets look heavy enough to be furniture.", "They were made for difficult work.", "Then let's respect them before we borrow anything."},
            {"I wonder if the trucks are still usable.", "We'll inspect from a safe distance first.", "My inner mechanic is absolutely not qualified."},
            {"There might be medical supplies beside the turnout gear.", "That's a good place to check.", "You take that side; I'll watch the door."},
            {"The alarm bell must have been deafening in here.", "Now the silence is almost louder.", "I was thinking the same thing."},
            {"If we find a sturdy ladder, can we bring it home?", "Only if we can carry it safely.", "A disappointingly reasonable condition."},
        },
        male = {
            {"A fire station could have protective gear and tools.", "And a very impressive kitchen.", "We'll check both, in that order."},
            {"Those hoses might be useful for moving water.", "I'll look for connectors and fittings.", "Good. No need to haul a useless coil."},
            {"Keep away from the bay doors until we've checked outside.", "I can watch the windows.", "Thanks. Two sets of eyes."},
            {"They kept their equipment in order for a reason.", "And we should do the same at home.", "Exactly. Let's borrow the habit."},
            {"A rescue kit would be useful if one survived.", "I'll check the lockers.", "I'll stay close."},
            {"This place used to mean help was on the way.", "It's hard seeing it empty.", "I know. We'll help each other now."},
        },
    },
    church = {
        female = {
            {"It's so quiet in here. Different from other empty places.", "We can take a moment if you want.", "I'd like that, just for a moment."},
            {"These pews have held a lot of people together.", "Somebody cared enough to keep them polished.", "I hope that mattered to them."},
            {"Look at the stained glass in that window.", "It's still beautiful.", "I'm glad something like that survived."},
            {"I wonder if there's a community kitchen attached.", "We can check after we look around.", "Thank you for not rushing me."},
            {"This place must have hosted weddings once.", "I was thinking of our day, too.", "Then come stand beside me a second."},
            {"I'm not sure what to say in a place like this.", "You don't have to say anything.", "That's exactly what I needed."},
        },
        male = {
            {"Let's be careful with this place. It meant a lot to people.", "I know. We can leave it as we found it.", "That's what I'd prefer."},
            {"The windows are beautiful even with everything outside.", "I'm glad you noticed.", "Hard not to, when you're beside me."},
            {"There may be a supply closet or small kitchen here.", "We'll check without making a mess.", "Good. No need to wreck what survived."},
            {"I remember the way we held hands at our wedding.", "You remember more than you let on.", "Every important bit."},
            {"Want a moment of quiet before we go?", "With you? Yes.", "Then we'll take it."},
            {"Those chairs might shelter us if the weather turns.", "As long as we can leave safely.", "Right. We don't make a habit of risky stops."},
        },
    },
    graveyard = {
        female = {
            {"All these names. I wish we'd known their stories.", "We can be respectful and keep moving.", "Yes. This isn't a place for jokes."},
            {"Some of these flowers have been here a long time.", "Someone cared enough to bring them.", "I hope they knew how much that mattered."},
            {"I don't like how quiet this path is.", "I'll stay beside you.", "That's all I wanted."},
            {"Look at those old carved stones.", "The dates go back a very long way.", "It makes our troubles feel both bigger and smaller."},
            {"I wonder if anyone still visits here.", "Maybe someone did not long ago.", "Then we'll leave the place undisturbed."},
            {"Can we stand here for a moment?", "Of course. I'll keep watch.", "Thank you, love."},
        },
        male = {
            {"Let's stay on the path and be respectful.", "I'm not touching anything.", "I know. I just want us safe."},
            {"I never know what to say in a cemetery.", "We don't have to fill the silence.", "Then let's share it."},
            {"There are generations of families here.", "Somebody remembered each of them.", "I hope we keep remembering ours."},
            {"Watch the hedges. They hide the view ahead.", "I'll keep an eye on the far gate.", "Good. We can take our time carefully."},
            {"That old tree must have watched decades pass.", "And it's still standing.", "A small comfort, isn't it?"},
            {"Do you want a minute before we head back?", "Yes, if you're not in a rush.", "I'm right here. No rush."},
        },
    },
    farm = {
        female = {
            {"There's something hopeful about a farm, even now.", "Land still grows things if we care for it.", "Then I'm voting for seeds and patience."},
            {"I want to see whether that field was planted.", "Let's check the edges before stepping in.", "Good. No trampling somebody's hard work."},
            {"Do you think the barn has useful tools?", "Maybe. We'll look carefully together.", "A sensible little farming expedition."},
            {"Those fences could keep animals from wandering.", "If we find wire and sound posts.", "Listen to us planning a whole homestead."},
            {"I wonder what they grew here last year.", "The soil might tell us more than the signs.", "Then let's investigate without ruining it."},
            {"If we ever have a garden like this, I'm naming every row.", "You can name them; I'll water them.", "A perfect division of labor."},
        },
        male = {
            {"Let's check the tool shed before the larger buildings.", "I'll watch for animals and open gates.", "Good. We shouldn't startle anything."},
            {"This soil looks like it might be worth working.", "Then maybe we take notes for home.", "Exactly. Learn first, dig later."},
            {"The irrigation equipment could be useful.", "If we can move it without breaking it.", "We'll inspect the fittings."},
            {"A farm reminds me how much work goes into dinner.", "You noticed before you offered to help?", "I deserve that. I'll prove myself."},
            {"Maybe there are spare seeds in a dry cupboard.", "I'll look for sealed packets.", "Good. Keep them away from damp."},
            {"We could learn a lot from this property.", "And maybe have our own little patch someday.", "I like that thought."},
        },
    },
    warehouse = {
        female = {
            {"This warehouse looks like someone organized an entire universe.", "Then we need to pick the useful corner.", "But I wanted to explore all of it."},
            {"Those shelves go higher than our patience.", "And higher than we should climb.", "Fine. I'll keep both feet down."},
            {"I wonder what all these boxes used to hold.", "Labels first, surprises second.", "Your risk management is adorable."},
            {"There could be pallets and storage crates we can use.", "Let's check condition before loading the car.", "I knew you'd say that. You're right."},
            {"This echo makes every step sound suspicious.", "Then we keep voices down and listen.", "Noted. My commentary will be whispered."},
            {"Do you think any sealed tools are still here?", "We can look, but stay near the doors.", "Agreed. No disappearing down aisles."},
        },
        male = {
            {"A warehouse can hide a lot of useful supplies.", "And just as many unpleasant surprises.", "So we'll move carefully."},
            {"Check the labels before opening anything.", "I already found three mystery boxes.", "Set those aside until we know what's inside."},
            {"Those racks might be unstable after all this time.", "I'll avoid the tall stacks.", "Good. Our skulls are more valuable than cargo."},
            {"The loading bay could offer an easy exit.", "Unless something's waiting outside.", "Then we check before approaching."},
            {"We should make a list rather than fill every pocket.", "You're asking me not to take every useful thing?", "I'm asking us to carry only what gets home."},
            {"A proper storage bin would help the safehouse.", "I can choose ones that stack.", "And I will pretend that's not exciting."},
        },
    },
    home = {
        female = {
            {"Somebody made a whole life in this house.", "We'll take only what we really need.", "I know. It feels personal."},
            {"Look at that little table by the window.", "It reminds me of ours.", "Then let's keep making places feel like home."},
            {"I wonder what they cooked in this kitchen.", "Maybe something good enough to leave a recipe.", "I'd like to find one."},
            {"This sofa looks dangerously comfortable.", "We can sit when the area is secure.", "You make relaxation sound like an operation."},
            {"Even a stranger's house has familiar things.", "Plates, blankets, books.", "All the small parts of a life."},
            {"Promise we'll make our place more than a barricade.", "I already think of it as home with you.", "That was a very unfairly sweet answer."},
        },
        male = {
            {"Let's check the doors and windows first.", "I'll look for supplies after that.", "Thank you. A good habit to keep."},
            {"A normal kitchen feels almost like a miracle now.", "Especially one with clean dishes.", "We'll leave with whatever we can use."},
            {"This place had a family once.", "I know. Let's be respectful.", "Agreed. Take what helps us survive."},
            {"I keep thinking of improvements for our place.", "You saw one cupboard and started planning.", "You know me too well."},
            {"There's a good chair by that window.", "It would look nice at home.", "If we can move it, we'll see."},
            {"I want our house to feel safe for both of us.", "It already does when you're there.", "Then let's keep it that way."},
        },
    },
    trailer = {
        female = {
            {"This little trailer makes excellent use of every inch.", "And leaves very little room to turn around.", "I know. It's practically a puzzle box."},
            {"A tiny kitchen still counts as a proper kitchen.", "Especially if there's a kettle.", "You have learned the important rules."},
            {"I wonder who lived here before everything changed.", "Someone who kept their things close.", "Then let's tread lightly."},
            {"These cabinets might hide useful supplies.", "We'll open them one at a time.", "Agreed. No mystery avalanche."},
            {"If we ever lived somewhere this small, we'd drive each other mad.", "We already share one bathroom.", "A compelling counterargument."},
            {"There's something cozy about a place this compact.", "As long as we can get out quickly.", "You really know how to decorate a fantasy."},
        },
        male = {
            {"Trailers have tight corners. Let's check our way out.", "I'll watch the doorway.", "Good. No getting boxed in."},
            {"Someone built a lot of storage into this place.", "I'd like to steal a few of those ideas.", "Then let's take measurements in our heads."},
            {"A small space could be easy to keep warm.", "And easy to fill with clutter.", "We'll work on that second problem."},
            {"That little table is surprisingly useful.", "You thinking of a new one for us?", "I'm always looking for good designs."},
            {"Let's not crowd the narrow hallway.", "I'll stay behind you until we clear it.", "Thanks. Then we'll switch positions."},
            {"I could live in a place this size with you.", "For about ten minutes before we argued over shelves.", "I was going to give us fifteen."},
        },
    },
    pawnshop = {
        female = {
            {"A pawn shop is a museum of other people's emergencies.", "And maybe a few useful tools.", "That is an unexpectedly sad shopping list."},
            {"Look at all these watches. Nobody knows the time anymore.", "We still have appointments with daylight.", "You've become poetic about clocks."},
            {"I wonder what stories these old guitars carry.", "Maybe somebody played them every night.", "I hope they had good nights."},
            {"There might be a decent flashlight in this case.", "We'll look for working batteries.", "A realistic treasure hunt. I approve."},
            {"That's a very dramatic piece of jewelry.", "You thinking of trying it on?", "Only to improve morale, obviously."},
            {"I could lose an hour browsing a place like this.", "Let's take ten careful minutes.", "You bargain harder than the old owner."},
        },
        male = {
            {"Pawn shops can have tools and electronics worth inspecting.", "And some very strange decorations.", "I'll let you judge the decorations."},
            {"Let's check anything electrical before we haul it.", "You and your inspection routine.", "One habit I intend to keep."},
            {"That old guitar deserves better than dust.", "Do you think you could play it?", "I could make a determined noise."},
            {"Somebody traded this in for a reason.", "Maybe they needed help at the time.", "I hope they found it."},
            {"A reliable watch would actually be useful.", "And a pretty ring wouldn't hurt.", "I knew you were looking at that case."},
            {"We can browse without taking every interesting thing.", "A difficult but worthy challenge.", "I'll supervise myself too."},
        },
    },
    furniture = {
        female = {
            {"I am absolutely not leaving without looking at the couches.", "We still have to get one through the door.", "Please let logistics take one day off."},
            {"That armchair looks like it could cure exhaustion.", "Only if the cushions are clean.", "Fine. Inspect my throne."},
            {"Look at all these lamps. We could make our place cozy.", "Once we have a safe power setup.", "You always bring the practical romance."},
            {"We should pick matching chairs someday.", "Or two comfortable ones that don't match.", "That is embarrassingly convincing."},
            {"I love that tiny kitchen table.", "Would it fit our space?", "I knew you were the right person to ask."},
            {"Somebody arranged this showroom so carefully.", "Maybe we can borrow the ideas.", "Oh, I'm borrowing all the ideas."},
        },
        male = {
            {"A solid table is worth more than fancy decoration.", "And yet you were looking at that lovely chair.", "I contain multitudes."},
            {"Let's check drawers and joints before moving anything.", "I'll test for wobble.", "You can be the official furniture inspector."},
            {"We could make a quieter corner at home with these shelves.", "Somewhere to read together?", "That's exactly what I was thinking."},
            {"That sofa looks comfortable but incredibly heavy.", "You could carry your end, right?", "My optimism is under review."},
            {"I think we can improve our storage without adding clutter.", "You've clearly never seen my collections.", "I have. That's why I said improve."},
            {"Someday I'd like a proper dining table again.", "With room for both of us to spread out?", "And to eat dinner without moving the tools."},
        },
    },
}

-- Specific room/loot names; avoids misclassifying ordinary home kitchens,
-- personal laundry closets, or unrelated small shops.
local ROOMS = {
    liquor = {"liquorstore", "liquorshop", "liquor", "liquorstorage", "winestore", "wineshop"},
    video = {"videostore", "videoshop", "videorental", "movierental", "video"},
    cafe = {"cafe", "cafeteria", "coffeeshop", "coffeehouse", "coffeeplace"},
    icecream = {"icecream", "icecreamshop", "icecreamstore", "icecreamparlor", "icecreamparlour", "icecreamstand"},
    bakery = {"bakery", "bakeshop", "bakerystore", "bakehouse"},
    laundromat = {"laundromat", "launderette", "laundrette", "laundrymat", "coinlaundry", "laundryshop"},
    hotel = {"hotel", "hotelroom", "hotelhallway", "hotelreception", "hotelstorage", "motel", "motelroom", "motelreception"},
    arcade = {"arcade", "arcadehall", "arcadegame", "videoarcade"},
    militarysurplus = {"armysurplus", "militarysurplus", "surplusstore", "surplusshop", "militarystore"},
    checkpoint = {"militarycheckpoint", "checkpointguard", "checkpointbooth", "militaryguardpost", "roadblockguard"},
    police = {"policestation", "police", "policestorage", "policeoffice", "policelockers", "policecell", "policestationlocker"},
    firehouse = {"firestation", "firehouse", "firedepartment", "firedept", "firestationgarage", "firestationstorage"},
    church = {"church", "chapel", "sanctuary", "vestry", "churchhall", "chapelhall"},
    graveyard = {"mausoleum", "cemeterybuilding", "cemeteryoffice"},
    farm = {"farm", "farmhouse", "barn", "farmstorage", "farmshop", "farmbarn"},
    warehouse = {"warehouse", "warehousestorage", "warehouseoffice", "distributioncenter", "industrialwarehouse"},
    home = {"home", "house", "residence", "residentialhouse"},
    trailer = {"trailer", "mobilehome", "trailerbedroom", "trailerkitchen", "trailerhouse", "mobilehomebedroom"},
    pawnshop = {"pawnshop", "pawnstore", "pawn", "pawnshopstorage"},
    furniture = {"furniturestore", "furnitureshop", "furnitureshowroom", "furniture"},
}

-- ONLY explicit outdoor zone labels; do not scan surrounding buildings or tiles.
-- A trailer park zone disambiguates residential trailer interiors, not outdoors.
local ZONES = {
    graveyard = {"graveyard", "cemetery", "churchyard", "burialground", "burialsite", "graveyardzone"},
    farm = {"farm", "farmland", "farmfield", "farmlandzone", "orchard", "agriculturalfield"},
    checkpoint = {"militarycheckpoint", "militaryroadblock", "militarycheckpost", "armycheckpoint", "militarycheckpointzone"},
    trailer = {"trailerpark", "mobilehomepark", "trailerparkzone"},
}

local added, mapped, zones = 0, 0, 0
for name, pool in pairs(DECKS) do
    local ok, why = LC.registerCategory(name, pool.female, pool.male)
    if ok then added = added + 1
    else print("[TDDUP Location Expansion] category=" .. name .. " reason=" .. tostring(why)) end
end
for kind, names in pairs(ROOMS) do
    for i = 1, #names do
        local ok = LC.registerRoomType(names[i], kind)
        if ok then mapped = mapped + 1 end
    end
end
for kind, names in pairs(ZONES) do
    for i = 1, #names do
        local ok = LC.registerZoneType(names[i], kind)
        if ok then zones = zones + 1 end
    end
end
if LC.state then LC.state.buildingClassificationCache = {} end
print("[TDDUP Location Expansion v1.1.36] added=" .. tostring(added)
    .. " categories=" .. tostring(#LC.categories)
    .. " roomAliases=" .. tostring(mapped) .. " zoneAliases=" .. tostring(zones)
    .. " variantsPerCategory=12")
