ProjectALife = ProjectALife or {}

local D = {}
ProjectALife.FollowBData = D

D.offers = {
    tickMs = 6000, radius = 24, meetTiles = 3.5, walkMs = 40000, holdMs = 90000, pendingMs = 120000,
    cooldownHours = 8, playerGapHours = 3, dayCap = 3, minShare = 0.10, maxWalkers = 3, bindingCap = 400,
    kinds = { "man_building", "lookout" },
}

D.offerRows = {
    { id = "FB_OFFER_YES", text = "Alright, I'll take the job", impact = "Starts the job they offered you",
        risk = "Do it before the offer lapses" },
    { id = "FB_OFFER_NO", text = "Not now, find someone else", impact = "They drop it and move on",
        risk = "They will not ask again for a while" },
}

D.toasts = {
    offer = { title = "Somebody wants a word", text = "A neighbour has a job for you" },
}

D.trade = {
    row = { id = "FB_TRADE", text = "Swap something with me", impact = "Trades one of their items for one of yours",
        risk = "The better they know you the fairer the rate" },
    cooldownHours = 6, giveMax = 8, payLimit = 3, reserve = 1,
    marginByLevel = { [0] = 140, [1] = 130, [2] = 120, [3] = 110, [4] = 100, [5] = 90 },
    groups = { "civ", "work", "rescue", "out" },
    giveCategories = {
        medic = { "FirstAid" }, farmer = { "Food" }, mechanic = { "Tool" }, builder = { "Tool" },
        firefighter = { "FirstAid", "Tool" }, clergy = { "Food" }, police = { "FirstAid", "Food" }, soldier = { "FirstAid", "Food" },
        crook = { "Food", "Tool" }, survivor = { "Food", "FirstAid", "Tool" }, laborer = { "Food", "Tool" },
    },
    payCategories = { Food = true, FirstAid = true, Tool = true, Ammo = true, Clothing = true, Literature = true, Cooking = true },
    byCategory = { Food = 2, FirstAid = 4, Tool = 4, Ammo = 1, Clothing = 3, Literature = 1, Cooking = 2 },
    byType = {
        ["Base.Bandage"] = 3, ["Base.Bandaid"] = 1, ["Base.AlcoholBandage"] = 4, ["Base.Disinfectant"] = 4, ["Base.Antibiotics"] = 8,
        ["Base.PillsAntiDep"] = 3, ["Base.Pills"] = 4, ["Base.PillsBeta"] = 3, ["Base.PillsSleepingTablets"] = 3, ["Base.PillsVitamins"] = 2,
        ["Base.SutureNeedle"] = 5, ["Base.Splint"] = 4, ["Base.Tweezers"] = 3,
        ["Base.TinnedBeans"] = 3, ["Base.CannedCorn"] = 3, ["Base.CannedChili"] = 3, ["Base.TunaTin"] = 3, ["Base.CannedSardines"] = 3,
        ["Base.Chocolate"] = 2, ["Base.Crackers"] = 1, ["Base.Peanuts"] = 1, ["Base.Cereal"] = 2,
        ["Base.Hammer"] = 5, ["Base.Screwdriver"] = 3, ["Base.Saw"] = 4, ["Base.Wrench"] = 4, ["Base.Pliers"] = 3,
        ["Base.Battery"] = 3, ["Base.Matches"] = 2, ["Base.Lighter"] = 3, ["Base.Candle"] = 2,
        ["Base.Bullets9mm"] = 1, ["Base.Bullets45"] = 1, ["Base.Bullets38"] = 1, ["Base.ShotgunShells"] = 1, ["Base.556Bullets"] = 1,
        ["Base.Bullets9mmBox"] = 6, ["Base.Bullets45Box"] = 6, ["Base.Bullets38Box"] = 6, ["Base.ShotgunShellsBox"] = 6, ["Base.223Box"] = 7,
    },
    boxMark = "Box", boxValue = 6,
    lineVars = { received = "Received", gave = "Gave" },
}

D.stance = {
    store = "ProjectALife.FollowBStance", stepPoints = 25, maxRungs = 2, scoreCap = 100, perDayCap = 12,
    decayPerDay = 1.5, hostileLifts = false, rungs = { "hostile", "careful", "neutral", "friendly" },
    deeds = {
        gave_food = 3, treated_wounded = 6, sheltered_chased = 6, finished_job = 5, answered_call = 4, let_sleep = 3,
        fair_trade = 2, census_answer = 1, neighbour_watch = 3, walk = 2, party_task = 3, party_desert = -4,
        party_fail = -2, robbery = -8, betrayal = -10, threat_failed = -3, kill = -12,
    },
    spill = {
        law = { military = 0.4, elite = 0.3 }, military = { law = 0.4, elite = 0.3 }, elite = { military = 0.3, law = 0.2 },
        raider = { gang = 0.3, crime = 0.3, club = 0.2 }, gang = { crime = 0.3, raider = 0.3 }, crime = { gang = 0.3, raider = 0.2 },
        club = { raider = 0.3, crime = 0.2 }, civilian = { family = 0.3, worker = 0.2 }, family = { civilian = 0.3, federation = 0.2 },
        worker = { civilian = 0.2, federation = 0.2 }, rescue = { civilian = 0.2, family = 0.2 }, federation = { family = 0.2, worker = 0.2 },
    },
    names = {
        law = { text = "Law" }, military = { text = "Military" }, elite = { text = "Special forces" }, civilian = { text = "Civilians" },
        family = { text = "Families" }, worker = { text = "Workers" }, rescue = { text = "Rescue crews" }, crime = { text = "Crime crews" },
        gang = { text = "Gangs" }, raider = { text = "Raiders" }, club = { text = "Biker clubs" }, federation = { text = "Leagues" },
        prison = { text = "Prison crews" },
    },
    sendMax = 8,
}

D.templates = {
    visitor = {
        { id = "visit_lost", weight = 4, groups = { "civ", "work", "rescue" }, gate = {},
            patch = { callout = 0.5, toll = false, join = 0.25, betray = 0, surpriseAttack = 0, questions = { "ENC_ASK_HELP" } } },
        { id = "visit_wary", weight = 3, groups = { "civ", "work", "rescue", "law", "mil", "out" }, gate = { hours = { 21, 5 } },
            patch = { callout = 0.85, toll = false, join = 0.02, questions = { "ENC_ASK_WHO", "ENC_DEMAND_LEAVE" } } },
        { id = "visit_peddler", weight = 3, groups = { "civ", "work", "out" }, gate = { crewMax = 2 },
            patch = { callout = 0.45, toll = false, join = 0.1, questions = { "ENC_ASK_INTENT", "ENC_ASK_CARRY" } } },
    },
    camp = {
        { id = "camp_welcome", weight = 4, groups = { "civ", "work", "rescue" }, gate = { repMin = 2 },
            patch = { callout = 0.4, toll = false, join = 0.35, betray = 0, questions = { "ENC_ASK_WHO", "ENC_ASK_HELP" } } },
        { id = "camp_guarded", weight = 4, groups = { "civ", "work", "rescue", "law", "mil", "out", "raid" }, gate = { weaponVisible = true },
            patch = { callout = 0.8, toll = false, join = 0.03, questions = { "ENC_DEMAND_DROP", "ENC_ASK_WHO" } } },
        { id = "camp_toll", weight = 3, groups = { "out", "raid" }, gate = {},
            patch = { callout = 0.5, toll = true, questions = { "ENC_ASK_WHO", "ENC_DEMAND_TOLL" } } },
        { id = "camp_night", weight = 3, groups = { "civ", "work", "rescue", "law", "mil", "out" }, gate = { hours = { 21, 5 } },
            patch = { callout = 0.9, toll = false, join = 0.02, questions = { "ENC_DEMAND_LEAVE", "ENC_ASK_WHO" } } },
    },
    broken_car = {
        { id = "car_help", weight = 4, groups = { "civ", "work", "rescue" }, gate = {},
            patch = { callout = 0.55, toll = false, join = 0.1, betray = 0, surpriseAttack = 0, questions = { "ENC_ASK_HELP" } } },
        { id = "car_bait", weight = 3, groups = { "out", "raid" }, gate = { soloPlayer = true },
            patch = { callout = 0.3, toll = true, surpriseAttack = 0.35, shakedown = 0.5, questions = { "ENC_ASK_HELP", "ENC_ASK_CARRY" } } },
        { id = "car_wave", weight = 3, groups = { "law", "mil" }, gate = {},
            patch = { callout = 0.6, toll = false, join = 0.05, questions = { "ENC_ASK_WHO", "ENC_ASK_HOWMANY" } } },
        { id = "car_swap", weight = 3, groups = { "work", "civ", "out" }, gate = { crewMax = 3 },
            patch = { callout = 0.45, toll = false, join = 0.1, questions = { "ENC_ASK_INTENT", "ENC_ASK_CARRY" } } },
    },
    highway_ambush = {
        { id = "road_toll", weight = 4, groups = { "out", "raid" }, gate = {},
            patch = { callout = 0.4, toll = true, questions = { "ENC_ASK_CARRY", "ENC_DEMAND_TOLL" } } },
        { id = "road_hit", weight = 3, groups = { "out", "raid" }, gate = { hours = { 20, 5 }, soloPlayer = true },
            patch = { callout = 0.15, toll = true, surpriseAttack = 0.5, shakedown = 0.8, questions = { "ENC_ASK_CARRY", "ENC_DEMAND_TOLL" } } },
        { id = "road_stop", weight = 4, groups = { "law", "mil" }, gate = {},
            patch = { callout = 0.8, toll = false, join = 0.03, questions = { "ENC_ASK_WHO", "ENC_DEMAND_DROP" } } },
        { id = "road_scared", weight = 3, groups = { "civ", "work", "rescue" }, gate = { crewMax = 3 },
            patch = { callout = 0.5, toll = false, join = 0.2, questions = { "ENC_ASK_HELP" }, afterCallout = "left" } },
    },
}

D.templateKinds = {
    broken_car = "broken_car", highway_ambush = "highway_ambush", firewood_camp = "camp", camp_builders = "camp",
    safehouse_visit = "visitor",
}

D.surrender = {
    tickMs = 2500, radius = 11, percent = 45, woundedBonus = 20, woundedBelow = 0.5, maxPerTick = 3,
    groups = { civ = true, work = true, rescue = true, out = true },
    lineKey = "ORD_GROUP_HANDS_UP", kind = "surrender",
}

D.clear = {
    sendGapMs = 4000, marksMax = 24, jobsMax = 12, helloGapMs = 10000, nodeRadius = 60, nodeAgeHours = 24,
}

return D
