require "WolfBond/WolfBond_DialogueExtension"
-- Till Death Do Us Part B42.21 v1.1.36 | Location-aware spouse dialogue + extended categories.
-- Independent content/presentation bridge: no AI, pathfinding, scoring, inventory,
-- medical actions, or new renderer. OnPlayerMove plus one-minute fallback.
-- No OnTick/OnPlayerUpdate scan: OnPlayerMove plus a one-minute event fallback
-- to catch rooms on maps/events where movement callbacks are missed.
WolfBond = WolfBond or {}
WolfBond.LocationChatter = WolfBond.LocationChatter or {}
local LC = WolfBond.LocationChatter
if LC._registered == true then return end
LC.version = "v1.1.36-location-entry-dialogue"
LC.enabled = LC.enabled ~= false
LC.debug = LC.debug == true
LC.state = LC.state or {}
local S = LC.state
local MEMORY_KEY = "WolfBond_LocationChatterMemory_V1"
local ENTRY_WINDOW_HOURS = 1.0    -- allow busy dialogue to finish while still at the same site
local CATEGORY_COOLDOWN_HOURS = 3.0     -- a category can speak at most once every 3 game hours
local PLACE_COOLDOWN_HOURS = 8.0        -- no chatter on repeated visits to the same site
local GLOBAL_COOLDOWN_HOURS = 0.166667 -- at least 10 game minutes between different visits
local SAFE_ZOMBIE_RADIUS_SQ = 144      -- 12 tiles, checked only on a real entry attempt

local DECKS = {
    gasstation = {
        female = {
            { "This place has gas pumps and an entire aisle of questionable snacks.", "Fuel first, then we can inspect the snack museum.", "I reserve the right to be impressed by a surviving candy bar." },
            { "I want to know whether those pumps still have anything in them.", "We'll check without making a mess or a spark.", "Good. No dramatic explosions on our shopping trip." },
            { "Someone left the coffee sign on. That's just mean.", "You can investigate the shelves. I'll watch the entrance.", "Romance is finding me coffee and guarding the door." },
            { "Look at that road map. Think the next station is marked?", "Worth checking before we commit to a long drive.", "Excellent. Research with actual consequences." },
            { "If this place has clean water and a working flashlight, I'm thrilled.", "I'll look for batteries while you check the drinks.", "A division of labor worthy of a tiny convenience store." },
            { "Do you think any of the tire supplies are still useful?", "Maybe. Let's read the labels before hauling everything.", "Fine. You're in charge of the sensible department." },
        },
        male = {
            { "Fuel, tires, and anything we can use on the road. That's the list.", "I'm adding a snack, if anything survived.", "Reasonable amendment. One snack does not count as cargo." },
            { "We should check the pumps, but keep clear of anything damaged.", "I'll watch the storefront while you look.", "Good. We work where we can see each other." },
            { "There might be a decent road atlas behind the counter.", "And perhaps a packet of something delicious.", "You search with excellent priorities." },
            { "This gas station might save us a trip back to the garage.", "If the shelves haven't been stripped.", "Then we find out quickly and leave safely." },
            { "Check the batteries and flashlights before we look at the junk food.", "You always put the practical things first.", "One of us has to protect our highly professional snack operation." },
            { "If we find an intact gas can, it's worth carrying.", "I'll check the storage room, carefully.", "And I'll keep the exit clear. No heroics." },
        },
    },
    grocery = {
        female = {
            { "If this place has canned peaches, I am declaring a tiny holiday.", "I'll check the shelves. You handle the celebrations.", "Good. I require a very dignified snack parade." },
            { "Look at all these aisles. I forgot shopping could feel like an adventure.", "Our shopping cart is a backpack and a crowbar.", "Minimalist retail. Very fashionable." },
            { "I wonder which foods survived on the top shelves.", "We'll check the expiration dates before we celebrate.", "You ruin all my thrilling discoveries with sensible advice." },
            { "Do you think we could make an actual dinner out of what's left?", "Tell me what you find, and I'll make a plan.", "Then I'm hunting for spices. No more sad beans." },
            { "I'm inspecting every shelf for coffee. This is important research.", "Critical supplies. I understand the assignment.", "Good. I knew I married a serious man." },
            { "If I find chocolate here, you're getting the first piece.", "That sounds suspiciously generous.", "Don't worry. I'm getting the second and third." },
        },
        male = {
            { "Check the dry goods. We can build a week's meals from the basics.", "I'll look for something with actual flavor, too.", "A valid addition to the mission." },
            { "We have room for food, not an entire supermarket.", "You say that like I haven't already found a treat.", "I expected nothing less." },
            { "Let's get staples first, then we can go treasure hunting.", "Does chocolate count as treasure?", "In this economy? Absolutely." },
            { "Somewhere in here is a decent cup of coffee waiting to happen.", "Now that's a cause I can support.", "I thought you'd appreciate my priorities." },
            { "I can cook almost anything if we find the right ingredients.", "I'm holding you to that claim.", "Fair. Just don't judge the presentation." },
            { "We should leave a few supplies where we can find them next trip.", "Planning the next grocery run already?", "Optimism looks strange on me, I know." },
        },
    },
    clothing = {
        female = {
            { "Survival clothes can be practical and cute. I refuse to choose.", "Then we look for something that does both.", "See? You're learning my fashion philosophy." },
            { "Oh, this jacket has pockets. Actual useful pockets.", "A rare triumph in clothing design.", "I'm taking it before civilization changes its mind." },
            { "Would this color look good on me, or is the lighting lying?", "I trust my eyes more than these fluorescent lights.", "That was almost smooth. Try it again." },
            { "I'm looking for dry socks before I look at anything pretty.", "That might be the smartest shopping plan we've had.", "Don't sound surprised. I contain multitudes." },
            { "This place smells like old perfume and dust.", "We can leave if it bothers you.", "No, I'm curious what treasures got abandoned." },
            { "If we find matching coats, we're going to be insufferable.", "Only if we wear them at the same time.", "So you're saying there's a chance." },
        },
        male = {
            { "Look for strong seams and pockets that close.", "And you were hoping I'd pick something stylish.", "I can multitask. Ask me about the color." },
            { "We should replace anything that's torn before it gets colder.", "I'll check the sweaters. You check the boots?", "Deal. I'll find you something warm." },
            { "This jacket might survive a few bad days.", "You're judging clothes like vehicles again.", "Good construction is good construction." },
            { "I found a shirt that doesn't look like it lost a fight.", "Only one? We better protect it.", "I'll hang it up beside the emergency supplies." },
            { "There's probably a better pair of boots in the back.", "I hope so. My feet are filing complaints.", "Let's address their grievances." },
            { "Take a minute. You don't have to rush past everything you like.", "Even with the world like this?", "Especially with the world like this." },
        },
    },
    salon = {
        female = {
            { "Imagine finding shampoo that smells like something other than survival.", "I'd call that a successful expedition.", "Good. I'm naming this operation Soft Hair." },
            { "I wonder if any of these dyes are still good.", "Is that a question I should be nervous about?", "Only if I start holding up color swatches." },
            { "This mirror is brutally honest.", "It gets a lot wrong about you.", "Sweet talk won't fix my split ends, but continue." },
            { "If there's a decent brush here, I'm keeping it.", "I'll help search the drawers.", "Look at us, conducting an important salon rescue." },
            { "Would you trust me to trim your hair?", "Under good lighting and with a written agreement.", "Coward. Sensible coward, but coward." },
            { "I miss taking an afternoon just to feel put together.", "We can make time for that again.", "Then I'm claiming an hour with hot water someday." },
        },
        male = {
            { "Hair products. Brushes. Probably a treasure trove for you.", "And a comb for you, if I get lucky.", "A comb? You're too generous." },
            { "There may be clean towels in the storage room.", "Useful. And maybe something that smells nice.", "I'll consider that a strategic bonus." },
            { "Want me to help look for conditioner?", "You remember what I use?", "I've been paying attention." },
            { "My hair has survived worse, but a trim wouldn't hurt.", "Are you volunteering as my practice model?", "I may regret the wording of that." },
            { "A quiet place to fix your hair sounds almost luxurious now.", "I'd settle for ten uninterrupted minutes.", "I'll stand watch. You take twenty." },
            { "I can't promise professional results with those scissors.", "I didn't ask you to open a salon.", "Excellent. My business plan was terrible." },
        },
    },
    pharmacy = {
        female = {
            { "Let's find bandages before one of us invents a new injury.", "I'll start with the first-aid shelves.", "Perfect. I'll hunt for the smaller supplies." },
            { "Please tell me this pharmacy still has pain relievers.", "We'll check labels and dates carefully.", "Agreed. No mystery pills for either of us." },
            { "I'm looking for hygiene supplies, and I'm not apologizing for it.", "Didn't ask you to. Which shelves should I check?", "The ones with the sensible packaging." },
            { "We could use antiseptic and spare dressings.", "I'll take stock while you check the cabinets.", "A surprisingly romantic errand." },
            { "There's a whole wall of things I wish we'd stocked years ago.", "We're learning. Let's bring home what we need.", "Fine, but I'm still glaring at past us." },
            { "I wonder if there's a thermometer that actually works.", "Worth checking. It beats guessing.", "Exactly. Evidence before panic." },
        },
        male = {
            { "Medical supplies first. We can sort them properly at home.", "I'll check the cabinets for anything sealed.", "Good. Call me over if you find something unfamiliar." },
            { "Let's check dates before any of this goes into the kit.", "I know. You're the label-reading department.", "A prestigious appointment." },
            { "Pain relief, antiseptic, clean dressings. Those are our priorities.", "And the personal-care aisle.", "Absolutely. It isn't optional." },
            { "We should make a list of what the medical bag is missing.", "I've already got three things in mind.", "Then you're ahead of me." },
            { "I don't like running short of supplies when someone gets hurt.", "Neither do I. Let's stock up while we can.", "We'll keep it organized, too." },
            { "Find anything useful for our hygiene shelf?", "A few things, if the boxes are intact.", "Good. Take what you actually need." },
        },
    },
    clinic = {
        female = {
            { "This treatment room makes me want to check every drawer.", "Carefully. We don't know what's sterile anymore.", "Right. My curiosity can wear gloves." },
            { "I wonder how many people waited here thinking it was an ordinary day.", "More than we could count.", "Then let's make the supplies they left matter." },
            { "There might be a working blood-pressure cuff in here.", "Good thing to have if it's intact.", "I like answers better than guesses." },
            { "Let's look for medical charts only if they help us find the supplies.", "Agreed. We don't need strangers' private business.", "Just what keeps us safe." },
            { "I can handle a scraped knee. Bigger injuries are another story.", "We'll learn our limits before we reach them.", "Thank you. That's all I ask." },
            { "If you get hurt, you are telling me. No heroic hiding.", "I heard you. Same rule for you.", "Deal. Written in imaginary ink." },
        },
        male = {
            { "Start with sealed dressings and antiseptic. Leave questionable stock.", "I'll check the examination cabinets.", "I'll look at the supply cart." },
            { "A clinic might have tools we can't improvise.", "Then let's not waste the chance.", "Agreed. Inventory first, wishful thinking later." },
            { "Somebody spent years learning how to work in this room.", "We should be careful with what we take.", "And honest about what we know how to use." },
            { "If either of us needs care, I want supplies ready before that day.", "That is a plan I can get behind.", "Good. Let's make the kit worth carrying." },
            { "This place is quieter than I like.", "I can hear that cabinet rattling from here.", "Then we check the room before we get comfortable." },
            { "If you find anything with unclear instructions, show me.", "We can read it together.", "Exactly. No guessing with medicine." },
        },
    },
    hospital = {
        female = {
            { "Hospitals used to make me nervous even when they were staffed.", "Want to take this one room at a time?", "Yes. And I'd rather you stayed close." },
            { "I wonder whether the emergency carts were emptied.", "We'll find out without rushing into blind corners.", "That is a very reasonable answer." },
            { "The signs are still telling people where to go.", "Funny how a little paint outlasts everything.", "Not funny exactly. But I know what you mean." },
            { "There could be useful supplies in the wards.", "We search the safe rooms first.", "Good. I like plans that include getting home." },
            { "All these empty beds feel wrong.", "I know. Let's focus on what we can still do.", "Start with the medical storage, then." },
            { "Promise me you'll say something if this place gets to you.", "I will. You too.", "Good. No pretending we're made of stone." },
        },
        male = {
            { "Hospitals are big. We take one corridor at a time.", "No splitting up, then?", "Not unless we have a very good reason." },
            { "This place used to be someone's last chance on a bad day.", "Maybe it can still help us.", "That's what we're here for." },
            { "We may find surgical supplies, but we don't pretend we're surgeons.", "Agreed. Useful isn't the same as safe to use.", "Exactly." },
            { "Let's mark the exit before we explore the next wing.", "Already watching the signs.", "Then we're thinking alike." },
            { "If it gets too quiet, we listen harder, not relax.", "I was just thinking the same thing.", "Good. We leave together." },
            { "We can take supplies without taking every risk in the building.", "That sounds like a plan.", "It's the only kind I like." },
        },
    },
    hardware = {
        female = {
            { "This place is full of things that look useful and dangerous.", "Usually the same aisle, in my experience.", "Excellent. I found our natural habitat." },
            { "What does this little metal piece do?", "Show me the label. Might be for a hinge.", "I knew asking you would be more fun than guessing." },
            { "We need nails, screws, and whatever fixes that stubborn door.", "I'll check the fasteners.", "I love a man with an extremely boring plan." },
            { "I found three kinds of tape. How many do we actually need?", "Depends on what we're fixing.", "So your answer is 'all three.'" },
            { "I could spend hours figuring out these tools.", "We have enough time for the useful ones.", "Fine. My museum tour will be brief." },
            { "Look at that paint. We could make the safehouse less depressing.", "Once the walls are solid, absolutely.", "You heard it here: future decorating rights secured." },
        },
        male = {
            { "Fasteners, hand tools, spare blades. Start with the basics.", "And maybe something for that ugly wall?", "I'm not opposed to aesthetics after structural integrity." },
            { "A good wrench is worth more than a bad dozen.", "That's oddly romantic, coming from you.", "It was meant to be practical. I'll accept both." },
            { "If we find weather stripping, the house gets a lot quieter.", "And warmer. I'll check the back shelves.", "You're already ahead of me." },
            { "This is where I get tempted to take everything.", "Look who's suddenly the impulsive shopper.", "I contain contradictions." },
            { "We should grab enough to repair the gate properly.", "And not have to come back tomorrow.", "That's the plan." },
            { "Do you want the smaller tool kit for your projects?", "You remembered I wanted one?", "Of course I did." },
        },
    },
    bookstore = {
        female = {
            { "Oh, I missed the smell of a bookstore.", "Paper and old coffee?", "And about a thousand possible worlds." },
            { "I'm looking for something that teaches us one useful thing.", "Only one?", "Fine. Also a mystery novel. Don't judge." },
            { "These shelves could keep me occupied for weeks.", "We have to carry what we pick.", "Why must logistics keep defeating literature?" },
            { "I wonder whether there's a gardening book with actual diagrams.", "I'll check the practical section.", "I'll check the titles with dramatic covers." },
            { "Tell me you weren't thinking of leaving without browsing.", "Not if you want a few minutes.", "See? That's why I like taking you places." },
            { "I found a book with a very questionable survival claim.", "Read the fine print.", "The fine print is somehow worse." },
        },
        male = {
            { "A repair manual could save us a lot of trial and error.", "I'll look for gardening guides, too.", "Good call. Between us, we'll build a library." },
            { "Pick a book you'd enjoy, not just one that solves problems.", "You mean I'm allowed fun reading?", "I'll make an official exception." },
            { "We ought to find something on first aid that isn't nonsense.", "There's a medical shelf over there.", "I'll check the author before we trust it." },
            { "I forgot how nice it is to walk around books quietly.", "You? Quiet in a bookstore?", "A rare phenomenon. Appreciate it." },
            { "There might be an atlas with roads we haven't considered.", "I'll look for maps in the back.", "Good. Let's learn before we travel." },
            { "You find a story. I'll find a manual. We'll trade later.", "That sounds like a perfect evening.", "No complaints from me." },
        },
    },
    restaurant = {
        female = {
            { "I can almost remember the smell of fresh bread in places like this.", "I can make you bread if we find flour.", "That offer just improved my entire day." },
            { "Let's see if the kitchen has spices. Actual spices.", "I'll check the pantry with you.", "Good. My standards refuse to die." },
            { "Do you think this place made decent coffee?", "We'll never know unless some survived.", "Then I vote for a thorough investigation." },
            { "It's strange seeing all the tables set for people who never came.", "Yeah. Let's take what helps, then get out.", "All right. I just needed a second." },
            { "We used to argue about where to eat. I miss that.", "We can argue about tonight's dinner instead.", "Perfect. I choose whatever you're cooking." },
            { "If there's a clean frying pan here, I might cry happy tears.", "That sounds like a high-priority find.", "It really, truly is." },
        },
        male = {
            { "Kitchen first. A working stove and decent cookware would help.", "And the spice rack. Don't forget the spice rack.", "I wouldn't dare." },
            { "Every restaurant has a back room. That's where the useful things hide.", "And occasionally the horrible surprises.", "Which is why we check it together." },
            { "You should pick the first meal we try to recreate at home.", "Now that's a dangerous amount of power.", "I trust you with it." },
            { "Look at these old menus. People had so many choices.", "Now we pick from what's left in the pantry.", "Still worth making it taste good." },
            { "I'm searching for intact pots before anything decorative.", "I'm checking the coffee machine.", "Two specialists, one excellent team." },
            { "I miss taking you somewhere we could just sit and eat.", "We can still do that at home.", "Then I'll make it a proper dinner." },
        },
    },
}

LC.categories = {
    "gasstation", "grocery", "clothing", "salon", "pharmacy", "clinic",
    "hospital", "hardware", "bookstore", "restaurant",
}
LC.roomTypeOverrides = LC.roomTypeOverrides or {}
LC.zoneTypeOverrides = LC.zoneTypeOverrides or {}

-- Content packs register with the existing runtime, not a competing event hook.
-- Existing original decks and their persistent shuffle memory remain intact.
local function validPool(pool)
    if type(pool) ~= "table" or #pool ~= 6 then return false end
    for i = 1, 6 do
        local e = pool[i]
        if type(e) ~= "table" or #e ~= 3 then return false end
        for j = 1, 3 do
            if type(e[j]) ~= "string" or e[j] == "" then return false end
        end
    end
    return true
end

function LC.registerCategory(name, female, male)
    if type(name) ~= "string" or name == "" then
        return false, "missing_category"
    end
    if DECKS[name] then return false, "already_registered" end
    if not validPool(female) or not validPool(male) then
        return false, "requires_six_three_line_exchanges_per_voice"
    end
    DECKS[name] = {female=female, male=male}
    table.insert(LC.categories, name)
    return true
end

local ROOM_TYPES = {
    -- B42 room/loot definitions: gasstore, fossoil, cornerstore, gigamart.
    -- Do not classify generic kitchen/storage/shop as a grocery store.
    gasstore="gasstation", gasstation="gasstation", gasstorage="gasstation",
    fossoil="gasstation", gas2go="gasstation", fuelstation="gasstation",
    gasstationstore="gasstation", gasstationstorage="gasstation",
    petrolstation="gasstation", fuelstore="gasstation",
    gigamart="grocery", grocerystore="grocery", grocery="grocery",
    supermarket="grocery", conveniencestore="grocery", convenience="grocery",
    foodmarket="grocery", foodstore="grocery", market="grocery",
    grocerymarket="grocery", zippeemarket="grocery", cornerstore="grocery",
    mart="grocery", generalstore="grocery",
    clothingstore="clothing", clothingshop="clothing",
    fashionstore="clothing", boutique="clothing", clothesstore="clothing",
    aesthetic="salon", aestheticstorage="salon", salon="salon",
    hairsalon="salon", beautysalon="salon", barbershop="salon",
    pharmacy="pharmacy", drugstore="pharmacy", chemist="pharmacy",
    medclinic="clinic", medicalclinic="clinic", clinic="clinic",
    doctorsoffice="clinic", dentist="clinic",
    hospital="hospital", hospitalroom="hospital", hospitalstorage="hospital",
    hospitalward="hospital", hospitalcorridor="hospital", emergencyroom="hospital",
    hospitalpatient="hospital", operatingtheatre="hospital",
    toolstore="hardware", hardware="hardware", hardwarestore="hardware",
    toolshop="hardware", constructionstore="hardware",
    bookstore="bookstore", bookshop="bookstore",
    restaurant="restaurant", restaurantkitchen="restaurant", diner="restaurant",
    fastfood="restaurant", cafe="restaurant", cafeteria="restaurant",
    pizzeria="restaurant",
}
-- Cache is runtime-only: real Java room/building objects must not be serialized.
S.buildingClassificationCache = S.buildingClassificationCache or {}
S.fallbackSeed = tonumber(S.fallbackSeed) or 23

local function safe(fn, fallback)
    local ok, v = pcall(fn)
    if ok then return v end
    if LC.debug then print("[TDDUP Location v1.1.36] safe failed: " .. tostring(v)) end
    return fallback
end

local function sayDebug(msg)
    if LC.debug then print("[TDDUP Location v1.1.36] " .. tostring(msg)) end
end

local function normalize(value)
    return tostring(value or ""):lower():gsub("[^%w]", "")
end

function LC.registerRoomType(roomName, category)
    local kind = tostring(category or "")
    if not DECKS[kind] then return false, "unknown_category" end
    local key = normalize(roomName)
    if key == "" then return false, "missing_room_name" end
    LC.roomTypeOverrides[key] = kind
    return true
end

function LC.registerZoneType(zoneNameOrType, category)
    local kind = tostring(category or "")
    if not DECKS[kind] then return false, "unknown_category" end
    local key = normalize(zoneNameOrType)
    if key == "" then return false, "missing_zone_name" end
    LC.zoneTypeOverrides[key] = kind
    return true
end

local function categoryForName(value)
    local key = normalize(value)
    if key == "" then return nil end
    return LC.roomTypeOverrides[key] or ROOM_TYPES[key]
end

local function worldHours()
    local gt = getGameTime and safe(function() return getGameTime() end, nil) or nil
    return gt and safe(function() return tonumber(gt:getWorldAgeHours()) end, 0) or 0
end

local function rand(n)
    if n <= 1 then return 1 end
    if type(ZombRand) == "function" then
        local r = safe(function() return ZombRand(n) end, nil)
        if type(r) == "number" and r >= 0 and r < n then
            return math.floor(r) + 1
        end
    end
    -- B42 Kahlua installations may not expose math.random. No dependency on it.
    S.fallbackSeed = (S.fallbackSeed * 16807) % 2147483647
    return math.floor(S.fallbackSeed % n) + 1
end

local function getMemory()
    local data = nil
    if ModData and ModData.getOrCreate then
        data = safe(function() return ModData.getOrCreate(MEMORY_KEY) end, nil)
    end
    if type(data) ~= "table" then
        LC.fallbackMemory = LC.fallbackMemory or {}
        data = LC.fallbackMemory
    end
    if type(data.pairs) ~= "table" then data.pairs = {} end
    return data
end

local function pairMemory(pair)
    local root = getMemory()
    local pid = tostring(pair.pairId or "unknown_pair")
    if type(root.pairs[pid]) ~= "table" then root.pairs[pid] = {} end
    local m = root.pairs[pid]
    if type(m.bags) ~= "table" then m.bags = {} end
    if type(m.lastByPool) ~= "table" then m.lastByPool = {} end
    if type(m.lastPlaceAt) ~= "table" then m.lastPlaceAt = {} end
    if type(m.lastCategoryAt) ~= "table" then m.lastCategoryAt = {} end
    m.lastGlobalAt = tonumber(m.lastGlobalAt) or -99999
    return m
end

local function transmit()
    if ModData and ModData.transmit then
        safe(function() ModData.transmit(MEMORY_KEY) end)
    end
end

local function getRoom(square)
    return square and safe(function() return square:getRoom() end, nil) or nil
end

local function getZone(square)
    return square and safe(function() return square:getZone() end, nil) or nil
end

local function zoneName(zone)
    return zone and safe(function() return tostring(zone:getName() or "") end, "") or ""
end

local function zoneType(zone)
    return zone and safe(function() return tostring(zone:getType() or "") end, "") or ""
end

local function zoneCategory(zone)
    if not zone then return nil end
    local byName = LC.zoneTypeOverrides[normalize(zoneName(zone))]
    local byType = LC.zoneTypeOverrides[normalize(zoneType(zone))]
    return byName or byType
end

local function getBuilding(square, room)
    local fromRoom = room and safe(function() return room:getBuilding() end, nil) or nil
    if fromRoom then return fromRoom end
    return square and safe(function() return square:getBuilding() end, nil) or nil
end

local function roomName(room)
    return room and safe(function() return tostring(room:getName() or "") end, "") or ""
end

local function buildingDef(building)
    return building and safe(function() return building:getDef() end, nil) or nil
end

local function buildingKey(building, square)
    local def = buildingDef(building)
    if def then
        local id = safe(function() return def:getIDString() end, nil)
        if id ~= nil and tostring(id) ~= "" then return "b:" .. tostring(id) end
        local x = safe(function() return def:getX() end, nil)
        local y = safe(function() return def:getY() end, nil)
        if x ~= nil and y ~= nil then
            return "b:" .. tostring(x) .. ":" .. tostring(y)
        end
    end
    -- Custom maps sometimes lack a building def; keep these noncanonical keys
    -- only for a room whose category is known.
    local x = square and safe(function() return square:getX() end, 0) or 0
    local y = square and safe(function() return square:getY() end, 0) or 0
    local level = square and safe(function() return square:getZ() end, 0) or 0
    return "unknown:" .. math.floor(tonumber(x) / 20)
        .. ":" .. math.floor(tonumber(y) / 20) .. ":" .. tostring(level)
end

local function zoneSiteKey(zone, square)
    if not zone then return nil end
    local x = safe(function() return zone:getX() end, nil)
    local y = safe(function() return zone:getY() end, nil)
    if x == nil or y == nil then
        x = square and safe(function() return math.floor(square:getX() / 20) * 20 end, 0) or 0
        y = square and safe(function() return math.floor(square:getY() / 20) * 20 end, 0) or 0
    end
    return "zone:" .. normalize(zoneType(zone)) .. ":" .. normalize(zoneName(zone))
        .. ":" .. tostring(x) .. ":" .. tostring(y)
end

local function classifyBuilding(building)
    if not building then return nil end
    local cached = S.buildingClassificationCache[building]
    if cached ~= nil then return cached or nil end
    local def = buildingDef(building)
    local rooms = def and safe(function() return def:getRooms() end, nil) or nil
    if not rooms then
        S.buildingClassificationCache[building] = false
        return nil
    end
    local size = tonumber(safe(function() return rooms:size() end, 0)) or 0
    local found = {}
    local hasBedroom, hasKitchen, hasLiving = false, false, false
    for i = 0, math.min(size, 512) - 1 do
        local defRoom = safe(function() return rooms:get(i) end, nil)
        local name = defRoom and safe(function() return defRoom:getName() end, nil) or nil
        local key = normalize(name)
        if key == "bedroom" or key == "masterbedroom" then hasBedroom = true end
        if key == "kitchen" then hasKitchen = true end
        if key == "livingroom" or key == "livingroom2" then hasLiving = true end
        local kind = categoryForName(name)
        if kind then found[kind] = true end
    end
    -- Mixed-use sites have a strong building-wide identity.
    local value = nil
    if found.hospital then
        value = "hospital"
    elseif found.gasstation then
        value = "gasstation"
    elseif found.hotel then
        value = "hotel"
    elseif found.trailer then
        value = "trailer"
    else
        local count = 0
        for kind in pairs(found) do
            value, count = kind, count + 1
        end
        if count ~= 1 then
            value = nil
            -- Residential homes have generic kitchen/bedroom/living room tags.
            -- Do not mislabel commercial buildings that have an explicit type.
            if count == 0 and hasBedroom and (hasKitchen or hasLiving) then
                value = "home"
            end
        end
    end
    S.buildingClassificationCache[building] = value or false
    return value
end

function LC.classify(square)
    if not square then return nil, "no_square", nil, nil end
    local room = getRoom(square)
    local zone = getZone(square)
    local building = getBuilding(square, room)
    local rawName = roomName(room)
    if rawName == "" and room then
        local def = safe(function() return room:getRoomDef() end, nil)
        rawName = def and safe(function() return tostring(def:getName() or "") end, "") or ""
    end
    local direct = categoryForName(rawName)
    local fromBuilding = room and classifyBuilding(building) or nil
    -- Corner stores embedded in fuel stations stay gas stations.
    local kind = (fromBuilding == "gasstation" and direct == "grocery")
        and "gasstation" or (direct or fromBuilding)
    local zoneKind = zoneCategory(zone)
    local ext=WolfBond.DialogueExtension
    if room and ext and ext.locationCategory then
        local ok,value=pcall(ext.locationCategory,kind,rawName,zoneName(zone),zoneType(zone))
        if ok and value and DECKS[value] then kind=value end
    end
    if room then
        -- Trailer park zoning disambiguates an otherwise generic small home.
        if kind == "home" and zoneKind == "trailer" then kind = "trailer" end
    else
        -- Only these explicitly tagged outdoor zones have safe location labels.
        -- Never classify an adjacent shop by its nearest building while outside.
        kind = (zoneKind == "graveyard" or zoneKind == "farm"
            or zoneKind == "checkpoint") and zoneKind or nil
        rawName = zone and ("zone:" .. zoneType(zone) .. "/" .. zoneName(zone)) or ""
    end
    local site = (not room and kind and zoneSiteKey(zone, square))
        or buildingKey(building, square)
    return kind, rawName, site, room
end

local function getPair()
    local bond = WolfBond.BondIdentity
    if not bond or type(bond.getActivePairRecord) ~= "function" then return nil end
    return safe(function() return bond.getActivePairRecord() end, nil)
end

local function currentPlayer()
    local active = getPlayer and safe(function() return getPlayer() end, nil) or nil
    if not active and getSpecificPlayer then
        active = safe(function() return getSpecificPlayer(0) end, nil)
    end
    return active
end

local function voices(pair, controlled)
    local pd = WolfBond.PairedDialogue
    if not pair or not pd or type(pd.resolveSpeaker) ~= "function" then
        return nil, nil, nil
    end
    local a = safe(function() return pd.resolveSpeaker(pair, "spouseA") end, nil)
    local b = safe(function() return pd.resolveSpeaker(pair, "spouseB") end, nil)
    if not a or not b or a == b then return nil, nil, nil end
    if controlled == a then return "spouseB", "spouseA", b end
    if controlled == b then return "spouseA", "spouseB", a end
    return nil, nil, nil
end

local function closeZombie(actor)
    local cell = getCell and safe(function() return getCell() end, nil) or nil
    local zombies = cell and safe(function() return cell:getZombieList() end, nil) or nil
    if not zombies then return false end
    local size = tonumber(safe(function() return zombies:size() end, 0)) or 0
    local ax = tonumber(safe(function() return actor:getX() end, 0)) or 0
    local ay = tonumber(safe(function() return actor:getY() end, 0)) or 0
    local az = tonumber(safe(function() return actor:getZ() end, 0)) or 0
    for i = 0, size - 1 do
        local zombie = safe(function() return zombies:get(i) end, nil)
        if zombie and safe(function() return zombie:isDead() ~= true end, false) and not WolfBond.DialogueExtension.protectedActor(zombie) then
            local near = safe(function()
                local dx = zombie:getX() - ax
                local dy = zombie:getY() - ay
                return math.abs(zombie:getZ() - az) < 0.2
                    and (dx * dx + dy * dy) <= SAFE_ZOMBIE_RADIUS_SQ
            end, false)
            if near then return true end
        end
    end
    return false
end

local function canSpeak(controlled, pair)
    if LC.enabled == false then return false, "disabled" end
    local cfg = WolfBond.Config or {}
    if cfg.pairedDialogueEnabled == false or cfg.chatterFrameworkEnabled == false
        or cfg.chatterTriggersEnabled == false then
        return false, "dialogue_disabled"
    end
    local pd, cf = WolfBond.PairedDialogue, WolfBond.ChatterFramework
    if not pd or type(pd.registerScene) ~= "function" or not cf
        or type(cf.playScene) ~= "function" then
        return false, "dialogue_framework_missing"
    end
    if not pair then return false, "no_pair" end
    local init, reply, partner = voices(pair, controlled)
    if not init then return false, "not_controlled_pair" end
    local care = WolfBond.PartnerCare and WolfBond.PartnerCare.state or nil
    if care and care.active == true then return false, "partner_care_active" end
    local household = TDDUPHousehold and TDDUPHousehold.state or nil
    if household and household.active == true then return false, "household_active" end
    if pd.isPassiveOrderSpeechSuspended
        and safe(function() return pd.isPassiveOrderSpeechSuspended() end, true) then
        return false, "passive_suspended"
    end
    if pd.isDialogueBusy and safe(function() return pd.isDialogueBusy() end, true) then
        return false, "dialogue_busy"
    end
    if pd.isSceneProximityOk then
        local okay = safe(function() return pd.isSceneProximityOk(pair) end, false)
        if not okay then return false, "pair_not_near" end
    else
        return false, "proximity_guard_missing"
    end
    -- No conversation while seated in a vehicle; no location trigger from driving.
    if safe(function() return controlled:getVehicle() end, nil) ~= nil then
        return false, "in_vehicle"
    end
    if closeZombie(controlled) then return false, "zombie_nearby" end
    return true, "ready", init, reply, partner
end

local function nextExchange(m, poolKey, pool)
    local bag = m.bags[poolKey]
    local seen = {}
    if type(bag) == "table" then
        for i = 1, #bag do
            local n = tonumber(bag[i])
            if not n or n ~= math.floor(n) or n < 1 or n > #pool or seen[n] then
                bag = nil
                break
            end
            seen[n] = true
        end
    end
    if type(bag) ~= "table" or #bag == 0 then
        bag = {}
        for i = 1, #pool do bag[i] = i end
        for i = #bag, 2, -1 do
            local j = rand(i)
            bag[i], bag[j] = bag[j], bag[i]
        end
        local last = tonumber(m.lastByPool[poolKey])
        if #bag > 1 and last and bag[1] == last then
            local swap = rand(#bag - 1) + 1
            bag[1], bag[swap] = bag[swap], bag[1]
        end
        m.bags[poolKey] = bag
    end
    local idx = table.remove(bag, 1)
    return idx, pool[idx], bag
end

function LC.play(kind, opts)
    opts = opts or {}
    local deck = DECKS[kind]
    if not deck then return false, "unknown_category" end
    local controlled = currentPlayer()
    local pair = getPair()
    local ready, why, initiatorRole, replyRole, partner = canSpeak(controlled, pair)
    if not ready then return false, why end

    local time = worldHours()
    local memory = pairMemory(pair)
    local site = tostring(opts.placeKey or "manual")
    local siteKey = site .. "::" .. kind
    local bypass = opts.manual == true
    if not bypass then
        if time - memory.lastGlobalAt < GLOBAL_COOLDOWN_HOURS then
            return false, "global_cooldown"
        end
        local lastCategory = tonumber(memory.lastCategoryAt[kind]) or -99999
        if time - lastCategory < CATEGORY_COOLDOWN_HOURS then
            return false, "category_cooldown"
        end
        local lastPlace = tonumber(memory.lastPlaceAt[siteKey]) or -99999
        if time - lastPlace < PLACE_COOLDOWN_HOURS then
            return false, "place_cooldown"
        end
    end

    local woman = safe(function() return partner:isFemale() end, false) == true
    local poolKey = kind .. (woman and "::female" or "::male")
    local pool = woman and deck.female or deck.male
    local index, lines, bag = nextExchange(memory, poolKey, pool)
    if not lines then return false, "no_lines" end
    local extensionLocation=false
    local ext=WolfBond.DialogueExtension
    if ext and ext.locationLines then
        local ok,replacement=pcall(ext.locationLines,kind,pair,index)
        if ok and type(replacement)=="table" and #replacement==3 then lines=replacement; extensionLocation=true end
    end

    local pd = WolfBond.PairedDialogue
    local cf = WolfBond.ChatterFramework
    local id = "tddup_location_entry_" .. kind
    local scene = {
        category = "bond",
        subcategory = "location_" .. kind,
        source = "TDDUP_LocationChatter_v1136",
        extensionContext = extensionLocation,
        severity = 1,
        adultPartnerOnly = true,
        familyCareAllowed = false,
        cooldownMinutes = 0,
        oncePerPair = false,
        timingMode = "fixed",
        startDelayTicks = 60,
        lineSpacingTicks = 380,
        pauseAfter = 180,
        lines = {
            { speaker = initiatorRole, text = lines[1] },
            { speaker = replyRole, text = lines[2] },
            { speaker = initiatorRole, text = lines[3] },
        },
    }
    local registered = safe(function() return pd.registerScene(id, scene) end, false)
    if registered ~= true then
        table.insert(bag, 1, index)
        return false, "scene_registration_failed"
    end
    local ok, played, reason = pcall(cf.playScene, id, {
        pairRecord = pair, startDelayTicks = 60, clearExisting = false,
    })
    if not ok or played ~= true then
        table.insert(bag, 1, index)
        return false, ok and tostring(reason) or tostring(played)
    end

    memory.lastByPool[poolKey] = index
    if not bypass then
        memory.lastGlobalAt = time
        memory.lastCategoryAt[kind] = time
        memory.lastPlaceAt[siteKey] = time
    end
    transmit()
    S.played = (tonumber(S.played) or 0) + 1
    S.lastPlayedCategory = kind
    S.lastReason = "played"
    local original = TDDUP and TDDUP.Console and TDDUP.Console.originalPrint or print
    original("[TDDUP Location v1.1.36] EXCHANGE category=" .. kind
        .. " initiator=" .. initiatorRole .. " pair=" .. tostring(pair.pairId)
        .. " place=" .. tostring(site) .. " voice=" .. (woman and "female" or "male"))
    return true, "queued"
end

local function attemptPending(player)
    local pending = S.pending
    if not pending then return end
    local time = worldHours()
    if time > pending.untilHours then
        S.pending = nil
        S.lastReason = "entry_window_expired"
        return
    end
    local kind, _, site = LC.classify(safe(function() return player:getCurrentSquare() end, nil))
    if kind ~= pending.category or site ~= pending.site then
        S.pending = nil
        return
    end
    local played, reason = LC.play(pending.category, { placeKey = pending.site })
    S.lastReason = tostring(reason)
    if not played then
        local blockKey = tostring(pending.category) .. ":" .. tostring(reason)
        if S.lastBlockedDiagnostic ~= blockKey then
            S.lastBlockedDiagnostic = blockKey
            local original = TDDUP and TDDUP.Console
                and TDDUP.Console.originalPrint or print
            original("[TDDUP Location v1.1.36] DEFERRED category="
                .. tostring(pending.category) .. " reason=" .. tostring(reason))
        end
    else
        S.lastBlockedDiagnostic = nil
    end
    if played or reason == "place_cooldown" or reason == "category_cooldown"
        or reason == "disabled" or reason == "dialogue_disabled" then
        S.pending = nil
    end
end

function LC.onPlayerMove(player, source)
    if LC.enabled == false then return end
    -- Only the locally controlled actor may trigger a scene, including after
    -- Direct Control switches between the bonded spouses.
    local active = currentPlayer()
    if not player then player = active end
    if not player or player ~= active then return end
    if source == "minute" then
        S.minuteChecks = (tonumber(S.minuteChecks) or 0) + 1
    else
        S.moveEvents = (tonumber(S.moveEvents) or 0) + 1
    end
    local square = safe(function() return player:getCurrentSquare() end, nil)
    if not square then return end
    if S.actor ~= player or S.primed ~= true then
        local kind, _, site, room = LC.classify(square)
        S.actor, S.square, S.room = player, square, room
        S.building = getBuilding(square, room)
        S.zone = getZone(square)
        S.insideCategory, S.insideSite = kind, site
        S.primed, S.pending = true, nil
        S.lastReason = "primed_no_entry"
        return -- a load/Direct Control switch is not an entrance
    end
    if S.square == square then
        if S.pending then attemptPending(player) end
        return
    end
    S.square = square
    local room = getRoom(square)
    local building = getBuilding(square, room)
    local zone = getZone(square)
    if S.room == room and S.building == building and S.zone == zone then
        if S.pending then attemptPending(player) end
        return
    end
    S.room, S.building, S.zone = room, building, zone
    local kind, _, site = LC.classify(square)
    if kind ~= S.insideCategory or site ~= S.insideSite then
        S.insideCategory, S.insideSite = kind, site
        S.pending = nil
        S.lastReason = kind and "entry_detected" or "unclassified"
        if not kind and room then
            local original=TDDUP and TDDUP.Console and TDDUP.Console.originalPrint or print
            original("[TDDUP Location R4] UNCLASSIFIED room="..tostring(roomName(room)).." zone="..zoneType(zone).."/"..zoneName(zone).." site="..tostring(site))
        end
        if kind then
            S.pending = {
                category = kind, site = site,
                untilHours = worldHours() + ENTRY_WINDOW_HOURS,
                roomName = roomName(room),
            }
            local original = TDDUP and TDDUP.Console
                and TDDUP.Console.originalPrint or print
            original("[TDDUP Location v1.1.36] DETECTED category=" .. tostring(kind)
                .. " room=" .. tostring(roomName(room))
                .. " site=" .. tostring(site))
        end
    end
    if S.pending then attemptPending(player) end
end

function LC.status()
    local actor = currentPlayer()
    local square = actor and safe(function() return actor:getCurrentSquare() end, nil) or nil
    local kind, room, site = LC.classify(square)
    local zone = getZone(square)
    local pair = getPair()
    local pm = pair and pairMemory(pair) or nil
    local activeReady, activeWhy = canSpeak(actor, pair)
    local report = {
        version = LC.version,
        enabled = LC.enabled,
        registered = LC._registered == true,
        event = "OnPlayerMove + EveryOneMinute fallback",
        room = room, category = kind or "unclassified",
        zoneType = zoneType(zone), zoneName = zoneName(zone),
        site = site, pair = pair and tostring(pair.pairId) or "none",
        pending = S.pending and S.pending.category or "none",
        lastReason = S.lastReason or "none",
        readiness = activeReady and "ready" or tostring(activeWhy),
        moveEvents = tonumber(S.moveEvents) or 0,
        minuteChecks = tonumber(S.minuteChecks) or 0,
        lastPlayedCategory = S.lastPlayedCategory or "none",
        played = tonumber(S.played) or 0,
        persistentMemory = pm and LC.fallbackMemory ~= getMemory() or false,
    }
    local original = TDDUP and TDDUP.Console and TDDUP.Console.originalPrint or print
    original("[TDDUP Location v1.1.36] room=" .. tostring(report.room)
        .. " zone=" .. tostring(report.zoneType) .. "/" .. tostring(report.zoneName)
        .. " category=" .. tostring(report.category)
        .. " site=" .. tostring(report.site)
        .. " pending=" .. tostring(report.pending)
        .. " result=" .. tostring(report.lastReason)
        .. " readiness=" .. tostring(report.readiness)
        .. " moveEvents=" .. tostring(report.moveEvents)
        .. " minuteChecks=" .. tostring(report.minuteChecks)
        .. " played=" .. tostring(report.played)
        .. " persistent=" .. tostring(report.persistentMemory))
    return report
end

function LC.test(category)
    local actor = currentPlayer()
    local square = actor and safe(function() return actor:getCurrentSquare() end, nil) or nil
    local currentKind = LC.classify(square)
    local kind = category or currentKind
    if not kind then return false, "no_known_location" end
    -- Manual debug requests bypass ONLY the location visit timer. They do not
    -- bypass the pair, danger, speech, privacy, or relationship-stage guards.
    return LC.play(kind, { placeKey = "manual", manual = true })
end

function TDDUPLocationChatter_Status()
    return LC.status()
end
function TDDUPLocationChatter_Test(category)
    return LC.test(category)
end
function TDDUPLocationChatter_Enable(value)
    LC.enabled = value ~= false
    -- Do not treat re-enabling inside a store as another entrance.
    S.pending = nil
    S.primed = false
    S.actor = nil
    return LC.enabled
end

-- Prime from the current square at game start so the very first doorway crossed
-- isn't accidentally consumed as the baseline square.
local function primeAtGameStart()
    S.primed, S.actor, S.pending = false, nil, nil
    local actor = currentPlayer()
    local square = actor and safe(function() return actor:getCurrentSquare() end, nil) or nil
    if not square then return end
    local kind, _, site, room = LC.classify(square)
    S.actor, S.square, S.room = actor, square, room
    S.building = getBuilding(square, room)
    S.zone = getZone(square)
    S.insideCategory, S.insideSite = kind, site
    S.primed = true
    S.lastReason = "primed_game_start"
end

if Events and Events.OnGameStart and Events.OnGameStart.Add then
    Events.OnGameStart.Add(primeAtGameStart)
end

-- One inexpensive current-square check per in-game minute. This is not an
-- OnTick scan; it covers movement-event gaps and retries a queued conversation
-- after the player stops moving, respecting all normal conversation guards.
if Events and Events.EveryOneMinute and Events.EveryOneMinute.Add then
    Events.EveryOneMinute.Add(function()
        local active = currentPlayer()
        if active then LC.onPlayerMove(active, "minute") end
    end)
end

if Events and Events.OnPlayerMove and Events.OnPlayerMove.Add then
    Events.OnPlayerMove.Add(LC.onPlayerMove)
    LC._registered = true
    local original = TDDUP and TDDUP.Console and TDDUP.Console.originalPrint or print
    original("[TDDUP Location v1.1.36] loaded OnPlayerMove=true baseCategories=10 (+ registered expansions)")
else
    print("[TDDUP Location v1.1.36] not registered: OnPlayerMove unavailable")
end
