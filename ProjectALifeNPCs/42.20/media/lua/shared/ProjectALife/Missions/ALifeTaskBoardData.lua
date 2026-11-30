ProjectALife = ProjectALife or {}

local Data = {}
ProjectALife.TaskBoardData = Data

Data.glyphBase = "media/ui/alife_codex/"

Data.glyphs = { escort = true, supply = true, scout = true, signal = true, repair = true, defend = true, extract = true, investigate = true }

Data.styles = { "soft", "hard", "own" }

Data.limits = {
    visible = 4, offerHours = 3, askCooldownHours = 6, groupCooldownHours = 10, repeatHours = 48, failMult = 2,
    recent = 3, claimHours = 6, tickMs = 2000, reachRadius = 7, spawnRange = 45, clearRadius = 14, holdGap = 0.2,
    waveHours = 0.5, noiseHours = 0.17, alarmHours = 0.25, situationHours = 6, maxActive = 1,
    failRepAbandon = 1, failRepExpired = 1, ringTries = 3, poiRadius = 260, taskMaxHours = 72, stepMaxHours = 2,
}

Data.places = {
    house = { word = "house", names = { "livingroom", "kitchen", "bedroom" }, min = 40, max = 220 },
    clinic = { word = "clinic", names = { "medical" }, min = 50, max = 300 },
    pharmacy = { word = "pharmacy", names = { "pharmacy", "pharmacystorage", "medical" }, min = 50, max = 300 },
    warehouse = { word = "warehouse", names = { "warehouse" }, min = 50, max = 300 },
    store = { word = "store", names = { "grocery", "generalstore", "bakery", "butcher", "gasstore" }, min = 50, max = 300 },
    electronics = { word = "electronics store", names = { "electronicstore", "electronicsstorage", "radiostorage", "radioshipping" }, min = 50, max = 320 },
    garage = { word = "garage", names = { "mechanic", "garagestorage", "gasstorage", "shed" }, min = 50, max = 300 },
    farm = { word = "farm", names = { "farmstorage", "barn", "gardenstore" }, min = 50, max = 320 },
    clothes = { word = "clothing store", names = { "clothingstore", "laundry" }, min = 50, max = 300 },
    office = { word = "office", names = { "office", "post", "poststorage" }, min = 50, max = 300 },
    church = { word = "church", names = { "church" }, min = 50, max = 300 },
    ring_near = { word = "spot", ring = { 30, 80 } },
    ring_mid = { word = "marker", ring = { 80, 160 } },
    ring_far = { word = "far marker", ring = { 160, 280 } },
    onward = { word = "next spot", ring = { 30, 70 }, fromPrev = true },
    giver = { word = "post", here = true },
}

Data.rewards = {
    food = { picks = 1, pool = { { "Base.TinnedBeans", 4 }, { "Base.CannedChili", 3 }, { "Base.Chocolate", 3 } } },
    medical = { picks = 2, pool = { { "Base.Bandage", 3 }, { "Base.Disinfectant", 1 }, { "Base.Pills", 2 }, { "Base.AlcoholWipes", 3 } } },
    ammo = { picks = 1, pool = { { "Base.Bullets9mm", 12 }, { "Base.ShotgunShells", 6 } } },
    build = { picks = 1, pool = { { "Base.Nails", 8 }, { "Base.Plank", 4 }, { "Base.Hammer", 1 } } },
    tools = { picks = 1, pool = { { "Base.Screwdriver", 1 }, { "Base.Battery", 2 }, { "Base.ElectricWire", 2 }, { "Base.Lighter", 1 } } },
    trade = { picks = 2, pool = { { "Base.Battery", 2 }, { "Base.Chocolate", 3 }, { "Base.Matches", 4 }, { "Base.Bullets9mm", 8 } } },
    intel = { picks = 1, pool = { { "Base.Map", 1 }, { "Base.Battery", 1 }, { "Base.Matches", 2 } } },
    favor = { picks = 2, pool = { { "Base.WalkieTalkie2", 1 }, { "Base.Battery", 2 }, { "Base.Bullets9mm", 10 }, { "Base.Bandage", 3 } } },
}

Data.leftBehind = {
    full = { { "Base.ShotgunShells", 2 }, { "Base.Bullets9mm", 2 }, { "Base.Bandage", 4 }, { "Base.TinnedBeans", 3 }, { "Base.WalkieTalkie2", 1 } },
    split = { { "Base.Bandage", 2 }, { "Base.TinnedBeans", 2 } },
    lost = {},
    link = {},
}

Data.situations = { freight_drop = "recover_crate" }

Data.unlockLabels = {
    road_intel = "Road intel", search_party = "Search party", trader_pass = "Trader pass", radio_link = "Radio link",
    convoy_trust = "Convoy trust", house_cleared = "Cleared house", grid_fixed = "Power back", gate_watch = "Gate watch",
    medic_debt = "Medic's debt", field_notes = "Field notes",
}

local function item(types, count, filled, water)
    if type(types) == "string" then types = { types } end
    return { t = types, n = count, filled = filled == true or nil, water = water == true or nil }
end

local function reach(place, label, o)
    o = o or {}
    return { k = "reach", place = place, label = label, give = o.give, spawn = o.spawn, r = o.r, alarm = o.alarm }
end

local function hold(place, hours, label, o)
    o = o or {}
    return { k = "hold", place = place, hours = hours, label = label, wave = o.wave, noise = o.noise }
end

local function clear(place, spawn, max, label, o)
    o = o or {}
    return { k = "clear", place = place, spawn = spawn, max = max, label = label, r = o.r }
end

local function fetch(items, label)
    return { k = "fetch", items = items, label = label }
end

local function use(place, items, label, o)
    o = o or {}
    return { k = "use", place = place, items = items, label = label, keep = o.keep, give = o.give }
end

local function path(rep, mult, steps, o)
    o = o or {}
    return { rep = rep, mult = mult, steps = steps, carry = o.carry, turn = o.turn }
end

Data.meatLegacy = { "Base.Steak", "Base.Rabbitmeat", "Base.Venison" }

Data.meatFoodTypes = { Meat = true, Beef = true, Venison = true, Game = true, Poultry = true, Pork = true, Mutton = true }

local MEAT = { "Base.Steak", "Base.Rabbitmeat", "Base.Venison", "Base.Pork", "Base.PorkChop", "Base.Beef", "Base.MuttonChop",
    "Base.ChickenWhole", "Base.TurkeyWhole", "Base.Chicken", "Base.ChickenFillet", "Base.ChickenWings", "Base.TurkeyFillet", "Base.TurkeyLegs",
    "Base.TurkeyWings", "Base.Smallanimalmeat", "Base.Smallbirdmeat", "Base.MincedMeat", "Base.MeatPatty", rawMeat = true }
Data.meatTypes = {}
for _, typeId in ipairs(MEAT) do Data.meatTypes[typeId] = true end
local CLOTH = { "Base.Sheet", "Base.RippedSheets" }
local BATTERY = { "Base.CarBattery1", "Base.CarBattery2", "Base.CarBattery3" }
local CRATE = { { "Base.TinnedBeans", 4 }, { "Base.Bandage", 2 } }

Data.tasks = {
    { id = "clear_house", report = "The house is clear", title = "Clear a house", glyph = "defend", family = "clear", giver = { "civ", "work", "law" }, repMin = 1, hours = 36,
        reward = "food", unlock = "house_cleared", summary = "Empty a house of the dead so the group can use it",
        ask = "Got a house that needs clearing?", impact = "Pays for emptying a building of the dead",
        paths = {
            hard = path(2, 1.3, { reach("house", "Get to the {place}"), clear("house", 6, 0, "Clear the {place}") }),
            soft = path(1, 1.0, { reach("house", "Get to the {place}"), clear("house", 3, 1, "Thin out the {place}") }),
        } },
    { id = "escort_walk", report = "You're safe, this is the place", title = "Escort to the next town", glyph = "escort", family = "escort", giver = { "civ", "rescue", "work" }, repMin = 1, hours = 30,
        reward = "trade", unlock = "convoy_trust", hook = "ward_npc", summary = "Walk the road with a traveller until the far marker",
        ask = "Anyone need walking to the next town?", impact = "Pays for getting someone there alive",
        paths = {
            hard = path(2, 1.3, { reach("ring_mid", "Walk to the first marker"), reach("ring_far", "Bring them to the far marker", { spawn = 3 }) }),
            soft = path(1, 1.0, { reach("ring_mid", "Walk to the first marker"), hold("ring_mid", 0.15, "Rest at the marker"), reach("ring_far", "Bring them to the far marker") }),
        } },
    { id = "fetch_medicine", report = "I brought the medicine", title = "Fetch medicine", glyph = "supply", family = "medical", giver = { "rescue", "civ" }, repMin = 1, hours = 36,
        reward = "medical", unlock = "medic_debt", summary = "Bring antibiotics and bandages for a sick patient",
        ask = "Anyone short on medicine?", impact = "Pays for bringing pills and bandages",
        paths = {
            hard = path(2, 1.3, { reach("pharmacy", "Get to the {place}", { give = { { "Base.Antibiotics", 1 }, { "Base.Bandage", 3 } }, spawn = 3 }) },
                { turn = { item("Base.Antibiotics", 1), item("Base.Bandage", 3) } }),
            soft = path(1, 1.0, { fetch({ item("Base.Antibiotics", 1) }, "Find antibiotics"), fetch({ item("Base.Bandage", 3) }, "Find bandages") },
                { turn = { item("Base.Antibiotics", 1), item("Base.Bandage", 3) } }),
        } },
    { id = "bring_water", report = "Here's the water", title = "Bring water", glyph = "supply", family = "scavenge", giver = { "civ", "work", "rescue" }, repMin = 0, hours = 30,
        reward = "food", summary = "Carry clean drinking water back to a dry camp",
        ask = "Need water carried in?", impact = "Pays for clean water bottles",
        paths = {
            soft = path(1, 1.0, { fetch({ item("Base.WaterBottle", 3, true, true) }, "Find three litres of clean water (any container)") },
                { turn = { item("Base.WaterBottle", 3, true, true) } }),
            hard = path(2, 1.2, { reach("store", "Get to the {place}", { give = { { "Base.Pop", 4 } }, spawn = 3 }) },
                { turn = { item("Base.Pop", 4) } }),
        } },
    { id = "fix_generator", report = "I've got the parts", title = "Fix the generator", glyph = "repair", family = "repair", giver = { "work", "civ", "mil" }, repMin = 1, hours = 36,
        reward = "tools", unlock = "grid_fixed", summary = "Find wire and a screwdriver to get a generator running",
        ask = "Is a generator giving you trouble?", impact = "Pays for carrying in repair parts",
        paths = {
            soft = path(1, 1.0, { fetch({ item("Base.ElectricWire", 2) }, "Find electric wire"), fetch({ item("Base.Screwdriver", 1) }, "Find a screwdriver") },
                { turn = { item("Base.ElectricWire", 2), item("Base.Screwdriver", 1) } }),
            hard = path(2, 1.3, { reach("garage", "Get to the {place}", { give = { { "Base.ElectricWire", 2 }, { "Base.Screwdriver", 1 } }, spawn = 4 }) },
                { turn = { item("Base.ElectricWire", 2), item("Base.Screwdriver", 1) } }),
        } },
    { id = "recover_crate", report = "I found your crate", title = "Recover a lost crate", glyph = "extract", family = "retrieve", giver = { "work", "mil", "civ" }, repMin = 1, hours = 36,
        reward = "food", unlock = "convoy_trust", summary = "Bring back a crate lost on the road",
        ask = "Anything need recovering?", impact = "Pays for bringing back lost cargo",
        paths = {
            hard = path(2, 1.3, { reach("ring_mid", "Reach the wreck", { give = CRATE, spawn = 5 }) },
                { turn = { item("Base.TinnedBeans", 4), item("Base.Bandage", 2) } }),
            soft = path(1, 1.0, { reach("ring_near", "Reach the wreck", { give = { { "Base.TinnedBeans", 3 } }, spawn = 2 }) },
                { turn = { item("Base.TinnedBeans", 3) } }),
        } },
    { id = "scout_road", report = "I scouted the road", title = "Scout a road", glyph = "scout", family = "scout", giver = { "mil", "law", "work" }, repMin = 2, hours = 30,
        reward = "intel", unlock = "road_intel", summary = "Walk out and report what is on the road",
        ask = "Need a road scouted?", impact = "Pays for a report on what is ahead",
        paths = {
            hard = path(2, 1.3, { reach("ring_mid", "Walk out to the first marker"), reach("ring_far", "Look at the far end", { spawn = 3 }) }),
            soft = path(1, 1.0, { reach("ring_mid", "Walk out to the first marker"), hold("ring_mid", 0.2, "Watch the road from cover") }),
        } },
    { id = "deliver_message", report = "I delivered it", title = "Deliver a message", glyph = "signal", family = "deliver", giver = { "civ", "law", "work", "rescue" }, repMin = 1, hours = 36,
        reward = "trade", summary = "Carry a written message to another camp",
        ask = "Got a message to send?", impact = "Pays for carrying a word to someone",
        paths = {
            hard = path(2, 1.2, { use("ring_far", { item("Base.Notebook", 1) }, "Hand the note over at the far marker") },
                { carry = { { "Base.Notebook", 1 } } }),
            soft = path(1, 1.0, { reach("ring_mid", "Stop at the safe marker"), use("onward", { item("Base.Notebook", 1) }, "Hand the note over at the {place}") },
                { carry = { { "Base.Notebook", 1 } } }),
        } },
    { id = "haul_planks", report = "I brought the planks", title = "Haul planks for the fence", glyph = "supply", family = "scavenge", giver = { "work", "civ", "mil" }, repMin = 1, hours = 36,
        reward = "build", summary = "Bring planks and nails to patch a fence",
        ask = "Need building material hauled?", impact = "Pays for carrying planks and nails",
        paths = {
            soft = path(1, 1.0, { fetch({ item("Base.Plank", 6) }, "Find six planks"), fetch({ item("Base.Nails", 1) }, "Find a box of nails") },
                { turn = { item("Base.Plank", 6), item("Base.Nails", 1) } }),
            hard = path(2, 1.3, { reach("warehouse", "Get to the {place}", { give = { { "Base.Plank", 8 }, { "Base.Nails", 2 } }, spawn = 5 }) },
                { turn = { item("Base.Plank", 6), item("Base.Nails", 1) } }),
        } },
    { id = "hunt_food", report = "I've got the meat", title = "Hunt for food", glyph = "supply", family = "scavenge", giver = { "civ", "work", "rescue" }, repMin = 0, hours = 30,
        reward = "food", summary = "Bring fresh meat to a camp that lives on cans",
        ask = "Need food brought in?", impact = "Pays for fresh meat",
        paths = {
            soft = path(1, 1.0, { fetch({ item(MEAT, 3) }, "Bring back three pieces of fresh meat") },
                { turn = { item(MEAT, 3) } }),
            hard = path(2, 1.2, { reach("farm", "Get to the {place}", { give = { { "Base.Steak", 3 } }, spawn = 3 }) },
                { turn = { item(MEAT, 3) } }),
        } },
    { id = "find_missing", report = "I found them", title = "Find a missing person", glyph = "investigate", family = "find", giver = { "civ", "rescue", "law" }, repMin = 2, hours = 48,
        reward = "favor", unlock = "search_party", hook = "hostage_find", summary = "Follow the last known trail and bring back proof",
        ask = "Is anyone missing?", impact = "Pays for finding someone who didn't come back",
        paths = {
            hard = path(2, 1.3, { reach("ring_mid", "Check where they were last seen", { give = { { "Base.Notebook", 1 } } }),
                reach("ring_far", "Search the far site", { give = { { "Base.Photo", 1 } }, spawn = 4 }) }, { turn = { item("Base.Photo", 1) } }),
            soft = path(1, 1.0, { reach("ring_near", "Check where they were last seen", { give = { { "Base.Notebook", 1 } } }),
                reach("ring_mid", "Search the next site", { give = { { "Base.Photo", 1 } }, spawn = 2 }) }, { turn = { item("Base.Photo", 1) } }),
        } },
    { id = "guard_gate", report = "The night is over", title = "Guard the gate", glyph = "defend", family = "defend", giver = { "law", "mil", "work", "civ" }, repMin = 2, hours = 24,
        reward = "ammo", unlock = "gate_watch", summary = "Hold the gate against whatever comes",
        ask = "Need someone on the gate tonight?", impact = "Pays for holding the gate through the watch",
        paths = {
            hard = path(2, 1.3, { reach("giver", "Get to the gate"), hold("giver", 1.0, "Hold the gate", { wave = 4 }) }),
            soft = path(1, 1.0, { reach("giver", "Get to the gate"), hold("giver", 1.5, "Keep watch at the gate") }),
        } },
    { id = "burn_pile", report = "It's burned", title = "Burn the pile", glyph = "repair", family = "sabotage", giver = { "rescue", "civ", "law" }, repMin = 1, hours = 30,
        reward = "medical", summary = "Stack planks on the pile and light it",
        ask = "Anything that needs burning?", impact = "Pays for clearing a pile of the dead",
        paths = {
            soft = path(1, 1.0, { fetch({ item({ "Base.Matches", "Base.Lighter" }, 1) }, "Find something to light it with"), fetch({ item("Base.Plank", 4) }, "Find four planks"),
                use("ring_near", { item("Base.Plank", 4) }, "Stack the planks and light the pile") }),
            hard = path(2, 1.3, { fetch({ item({ "Base.Matches", "Base.Lighter" }, 1) }, "Find something to light it with"), fetch({ item("Base.Plank", 4) }, "Find four planks"),
                reach("ring_near", "Get to the pile", { spawn = 4 }), use("ring_near", { item("Base.Plank", 4) }, "Stack the planks and light the pile") }),
        } },
    { id = "salvage_battery", report = "I've got a battery", title = "Salvage a car battery", glyph = "repair", family = "retrieve", giver = { "work", "mil", "civ" }, repMin = 1, hours = 36,
        reward = "tools", summary = "Find a working car battery",
        ask = "Need a battery for something?", impact = "Pays for a working car battery",
        paths = {
            soft = path(1, 1.0, { fetch({ item(BATTERY, 1) }, "Find a car battery") }, { turn = { item(BATTERY, 1) } }),
            hard = path(2, 1.3, { reach("garage", "Get to the {place}", { give = { { "Base.CarBattery1", 1 } }, spawn = 4 }) }, { turn = { item("Base.CarBattery1", 1) } }),
        } },
    { id = "medical_aid", report = "I brought help", title = "Bring medical aid", glyph = "supply", family = "medical", giver = { "civ", "rescue", "work" }, repMin = 2, hours = 36,
        reward = "favor", unlock = "medic_debt", summary = "Carry dressings to a wounded person and treat them",
        ask = "Anyone badly hurt here?", impact = "Pays for bringing medical help",
        paths = {
            soft = path(1, 1.0, { fetch({ item("Base.Bandage", 4), item("Base.Disinfectant", 1) }, "Gather dressings and disinfectant"),
                use("ring_mid", { item("Base.Bandage", 4), item("Base.Disinfectant", 1) }, "Treat the wounded at the {place}") }),
            hard = path(2, 1.3, { fetch({ item("Base.Bandage", 4), item("Base.Disinfectant", 1) }, "Gather dressings and disinfectant"),
                reach("ring_mid", "Get through to the wounded", { spawn = 3 }), use("ring_mid", { item("Base.Bandage", 4), item("Base.Disinfectant", 1) }, "Treat the wounded") }),
        } },
    { id = "get_back_stolen", report = "I got your things back", title = "Get back what was stolen", glyph = "extract", family = "retrieve", giver = { "civ", "work", "law" }, repMin = 3, hours = 48,
        reward = "ammo", hook = "raider_den", summary = "Take back goods from the crew that raided the group",
        ask = "Did someone take something from you?", impact = "Pays for retrieving stolen goods",
        paths = {
            hard = path(3, 1.4, { reach("ring_far", "Reach the thieves' hideout", { give = { { "Base.TinnedBeans", 6 }, { "Base.Hammer", 1 } }, spawn = 6 }) },
                { turn = { item("Base.TinnedBeans", 6), item("Base.Hammer", 1) } }),
            soft = path(2, 1.0, { reach("ring_mid", "Reach the stash", { give = { { "Base.TinnedBeans", 4 } }, spawn = 3 }) },
                { turn = { item("Base.TinnedBeans", 4) } }),
        } },
    { id = "trade_run", report = "The trade is done", title = "Trade run", glyph = "supply", family = "trade", giver = { "work", "civ", "out" }, repMin = 2, hours = 48,
        reward = "trade", unlock = "trader_pass", summary = "Carry a crate to another camp and bring something back",
        ask = "Got goods to move between camps?", impact = "Pays for carrying a trade between two camps",
        paths = {
            soft = path(1, 1.0, { use("ring_mid", { item("Base.Nails", 6), item("Base.TinnedBeans", 4) }, "Hand the crate over at the {place}", { give = { { "Base.Battery", 3 } } }) },
                { carry = { { "Base.Nails", 6 }, { "Base.TinnedBeans", 4 } }, turn = { item("Base.Battery", 3) } }),
            hard = path(2, 1.3, { use("ring_far", { item("Base.Nails", 6), item("Base.TinnedBeans", 4) }, "Hand the crate over at the far marker", { give = { { "Base.Battery", 3 }, { "Base.Matches", 4 } } }) },
                { carry = { { "Base.Nails", 6 }, { "Base.TinnedBeans", 4 } }, turn = { item("Base.Battery", 3), item("Base.Matches", 4) } }),
        } },
    { id = "hunt_pack", report = "The pack is gone", title = "Hunt a roaming pack", glyph = "defend", family = "hunt", giver = { "work", "mil", "law" }, repMin = 2, hours = 36,
        reward = "ammo", needs = "road_intel", summary = "Track down the pack that keeps turning up on the road",
        ask = "Is a pack of the dead hanging around?", impact = "Pays for hunting down a roaming pack",
        paths = {
            hard = path(2, 1.3, { reach("ring_mid", "Track the pack to the {place}"), clear("ring_mid", 8, 0, "Put down the whole pack", { r = 22 }) }),
            soft = path(1, 1.0, { reach("ring_mid", "Track the pack to the {place}"), clear("ring_mid", 4, 2, "Thin the pack out", { r = 22 }) }),
        } },
    { id = "light_beacon", report = "The signal is lit", title = "Light the beacon", glyph = "signal", family = "signal", giver = { "mil", "rescue", "civ" }, repMin = 2, hours = 30,
        reward = "favor", summary = "Carry a light up high and set a signal fire",
        ask = "Need a signal lit?", impact = "Pays for lighting a signal fire",
        paths = {
            soft = path(1, 1.0, { reach("ring_mid", "Climb to the signal point"), use("ring_mid", { item("Base.Matches", 1) }, "Light the signal"), hold("ring_mid", 0.25, "Keep the signal lit") },
                { carry = { { "Base.Matches", 2 } } }),
            hard = path(2, 1.3, { reach("ring_mid", "Climb to the signal point", { spawn = 3 }), use("ring_mid", { item("Base.Matches", 1) }, "Light the signal"), hold("ring_mid", 0.25, "Keep the signal lit", { wave = 2 }) },
                { carry = { { "Base.Matches", 2 } } }),
        } },
    { id = "restore_power", report = "The power is back", title = "Restore the power", glyph = "repair", family = "repair", giver = { "work", "mil", "civ" }, repMin = 2, hours = 36,
        reward = "tools", unlock = "grid_fixed", summary = "Take wire and a screwdriver to a dead breaker box",
        ask = "Is the power out here?", impact = "Pays for fixing a dead line",
        paths = {
            soft = path(1, 1.0, { fetch({ item("Base.ElectricWire", 1), item("Base.Screwdriver", 1) }, "Find a wire and a screwdriver"),
                use("ring_mid", { item("Base.ElectricWire", 1) }, "Splice the line at the {place}") }),
            hard = path(2, 1.3, { fetch({ item("Base.ElectricWire", 1), item("Base.Screwdriver", 1) }, "Find a wire and a screwdriver"),
                reach("ring_mid", "Get to the breaker box", { spawn = 4 }), use("ring_mid", { item("Base.ElectricWire", 1) }, "Splice the line") }),
        } },
    { id = "find_radio_part", report = "I found the parts", title = "Find a radio part", glyph = "signal", family = "scavenge", giver = { "mil", "rescue", "work" }, repMin = 2, hours = 48,
        reward = "tools", unlock = "radio_link", summary = "Find electronics to get a radio talking again",
        ask = "Anything broken that needs a part?", impact = "Pays for finding electronic parts",
        paths = {
            soft = path(1, 1.0, { fetch({ item("Base.ElectronicsScrap", 3) }, "Find electronics scrap"), fetch({ item("Base.Battery", 2) }, "Find two batteries") },
                { turn = { item("Base.ElectronicsScrap", 3), item("Base.Battery", 2) } }),
            hard = path(2, 1.3, { reach("electronics", "Get to the {place}", { give = { { "Base.ElectronicsScrap", 3 }, { "Base.Battery", 2 } }, spawn = 4 }) },
                { turn = { item("Base.ElectronicsScrap", 3), item("Base.Battery", 2) } }),
        } },
    { id = "rescue_trapped", report = "They're out and alive", title = "Rescue a trapped survivor", glyph = "extract", family = "rescue", giver = { "rescue", "civ", "law" }, repMin = 2, hours = 36,
        reward = "favor", needs = "search_party", hook = "hostage_rescue", summary = "Get a pinned survivor out of a building full of the dead",
        ask = "Is anyone trapped somewhere?", impact = "Pays for getting a survivor out alive",
        paths = {
            hard = path(3, 1.4, { reach("house", "Get to the {place}"), clear("house", 6, 0, "Clear the way to the survivor"), hold("house", 0.15, "Get the survivor out") }),
            soft = path(2, 1.0, { reach("house", "Get to the {place}"), clear("house", 3, 1, "Open a way to the survivor"), hold("house", 0.15, "Get the survivor out") }),
        } },
    { id = "guard_harvest", report = "The harvest is safe", title = "Guard the harvest", glyph = "defend", family = "defend", giver = { "civ", "work" }, repMin = 1, hours = 30,
        reward = "food", summary = "Watch the crops until the last row is in",
        ask = "Got crops that need watching?", impact = "Pays for watching a garden through the day",
        paths = {
            soft = path(1, 1.0, { reach("farm", "Get to the {place}"), hold("farm", 1.5, "Watch the crops") }),
            hard = path(2, 1.3, { reach("farm", "Get to the {place}"), hold("farm", 1.0, "Defend the crops", { wave = 3 }) }),
        } },
    { id = "meet_contact", report = "I made the meeting", title = "Meet a contact", glyph = "investigate", family = "deliver", giver = { "law", "out", "mil" }, repMin = 3, hours = 48,
        reward = "intel", needs = "trader_pass", unlock = "field_notes", summary = "Hand a note to a contact at a quiet spot",
        ask = "Anyone need a meeting arranged?", impact = "Pays for showing up where a contact waits",
        paths = {
            hard = path(3, 1.3, { use("ring_far", { item("Base.Notebook", 1) }, "Hand the note to the contact") }, { carry = { { "Base.Notebook", 1 } } }),
            soft = path(2, 1.0, { reach("ring_mid", "Go to the waiting spot"), hold("ring_mid", 0.2, "Wait for the contact"), use("onward", { item("Base.Notebook", 1) }, "Hand the note to the contact") },
                { carry = { { "Base.Notebook", 1 } } }),
        } },
    { id = "silence_alarm", report = "The noise is gone", title = "Silence the alarm", glyph = "repair", family = "sabotage", giver = { "civ", "work", "law" }, repMin = 1, hours = 24,
        reward = "tools", summary = "Shut off an alarm that is pulling the dead in",
        ask = "Is something making noise nearby?", impact = "Pays for shutting off a noisy alarm",
        paths = {
            hard = path(2, 1.3, { reach("ring_near", "Reach the alarm", { alarm = true, spawn = 4 }) }),
            soft = path(1, 1.0, { fetch({ item({ "Base.Screwdriver", "Base.Hammer" }, 1) }, "Find a screwdriver or a hammer"), reach("ring_near", "Reach the alarm", { alarm = true }) }),
        } },
    { id = "check_neighbor", report = "I checked on them", title = "Check on a neighbor", glyph = "investigate", family = "find", giver = { "civ", "rescue", "law" }, repMin = 1, hours = 30,
        reward = "food", summary = "Knock on a door and report what you find",
        ask = "Anyone you haven't heard from?", impact = "Pays for checking that a neighbor is alive",
        paths = {
            soft = path(1, 1.0, { reach("house", "Check the {place}", { give = { { "Base.Notebook", 1 } } }) }, { turn = { item("Base.Notebook", 1) } }),
            hard = path(2, 1.2, { reach("house", "Check the {place}", { give = { { "Base.Notebook", 1 } }, spawn = 3 }) }, { turn = { item("Base.Notebook", 1) } }),
        } },
    { id = "find_cloth", report = "I've got the cloth", title = "Find clean cloth", glyph = "supply", family = "scavenge", giver = { "rescue", "civ" }, repMin = 0, hours = 30,
        reward = "medical", summary = "Bring sheets and rags for dressings",
        ask = "Need clean cloth for dressings?", impact = "Pays for bringing sheets and rags",
        paths = {
            soft = path(1, 1.0, { fetch({ item(CLOTH, 5) }, "Bring five sheets or rags") }, { turn = { item(CLOTH, 5) } }),
            hard = path(2, 1.2, { reach("clothes", "Get to the {place}", { give = { { "Base.RippedSheets", 8 } }, spawn = 3 }) }, { turn = { item("Base.RippedSheets", 6) } }),
        } },
    { id = "lure_horde", report = "The horde is gone", title = "Lure a horde away", glyph = "signal", family = "lure", giver = { "mil", "law", "work" }, repMin = 3, hours = 30,
        reward = "ammo", summary = "Make noise far from the road and slip away",
        ask = "Is a horde in the way?", impact = "Pays for drawing a horde off with noise",
        paths = {
            hard = path(3, 1.4, { reach("ring_far", "Get to the noise point"), hold("ring_far", 0.3, "Make noise", { noise = true }), reach("giver", "Get clear and come back") }),
            soft = path(2, 1.0, { reach("ring_mid", "Get to the noise point"), hold("ring_mid", 0.15, "Make noise", { noise = true }), reach("giver", "Get clear and come back") }),
        } },
    { id = "relay_radio", report = "The warning went out", title = "Run the radio relay", glyph = "signal", family = "relay", giver = { "law", "mil", "rescue", "civ" }, repMin = 3, hours = 24,
        reward = "favor", needs = "radio_link", summary = "Set a radio up on high ground so a warning reaches the next camp",
        ask = "Anything the next camp should hear?", impact = "Pays for setting up a radio link",
        paths = {
            hard = path(3, 1.3, { reach("ring_far", "Climb to the relay point", { spawn = 3 }), hold("ring_far", 0.3, "Keep the radio on and send the warning") },
                { carry = { { "Base.WalkieTalkie2", 1 } }, turn = { item("Base.WalkieTalkie2", 1) } }),
            soft = path(2, 1.0, { reach("ring_mid", "Climb to the relay point"), hold("ring_mid", 0.3, "Keep the radio on and send the warning") },
                { carry = { { "Base.WalkieTalkie2", 1 } }, turn = { item("Base.WalkieTalkie2", 1) } }),
        } },
    { id = "check_lookout", report = "I checked the lookout", title = "Check the old lookout", glyph = "scout", family = "scout", giver = { "law", "mil", "work", "civ" }, repMin = 2, hours = 30,
        reward = "intel", summary = "Climb to a silent lookout and report who is up there",
        ask = "Is an old lookout still manned?", impact = "Pays for climbing up and reporting",
        paths = {
            hard = path(2, 1.3, { reach("ring_mid", "Climb to the lookout", { spawn = 3 }), hold("ring_mid", 0.1, "Look around") }),
            soft = path(1, 1.0, { reach("ring_near", "Climb to the lookout", { spawn = 1 }), hold("ring_near", 0.1, "Look around") }),
        } },
}

for _, def in ipairs(Data.tasks) do
    local soft = def.paths.soft
    local plain = soft ~= nil and #soft.steps > 0 and soft.turn ~= nil
    for _, step in ipairs(soft ~= nil and soft.steps or {}) do
        if step.k ~= "fetch" then plain = false end
    end
    if plain then def.paths.own = path(2, 0.7, {}, { turn = soft.turn }) end
end

Data.byId = {}
for _, def in ipairs(Data.tasks) do Data.byId[def.id] = def end

Data.order = {}
for index, def in ipairs(Data.tasks) do Data.order[index] = def.id end

return Data
