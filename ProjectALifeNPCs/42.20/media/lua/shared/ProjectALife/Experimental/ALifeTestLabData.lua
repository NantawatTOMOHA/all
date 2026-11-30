ProjectALife = ProjectALife or {}

local Data = {}
ProjectALife.TestLabData = Data

Data.prefix = "alife_test_"
Data.folderId = "alife_test_lab"
Data.folderName = "TEST LAB"
Data.category = "TEST LAB"

Data.defaults = {
    spawn = { enabled = true, natural = false, odds = 0, firstDay = 0, lastDay = 3650 },
    memberRounds = 60,
    memberMags = 3,
}

Data.members = {
    rifle = { src = "guard_rifleman", main = "Base.AssaultRifle" },
    rifle2 = { src = "guard_sergeant", main = "Base.AssaultRifle2" },
    pistol = { src = "police_deputy", main = "Base.Pistol" },
    shotgun = { src = "police_shotgun", main = "Base.Shotgun" },
    hunter = { src = "riverside_hunter", main = "Base.HuntingRifle" },
    melee = { src = "riverside_scrapper", melee = "Base.Axe" },
    unarmed = { src = "test_unarmed" },
    kettle = { src = "kettle_shooter", main = "Base.Pistol" },
    breaker = { src = "kettle_breaker", melee = "Base.Crowbar" },
    stalker = { src = "k93_knob_stalkers_01", main = "Base.HuntingRifle" },
    stalkerGun = { src = "k93_knob_stalkers_03", main = "Base.Shotgun", rounds = 30, ammoStyle = "rounds" },
}

Data.specs = {
    {
        key = "kos", name = "TEST: KOS hostile", base = "alife_guard", bloc = "raider", player = "hostile",
        about = "Kill on sight. Shoots you the moment it sees you, no warning. Tests the hostile first contact and the KOS rules.",
        spawn = { program = "patrol", programPool = "patrol", encounterPool = "roamer", fewest = 3, most = 3 },
        support = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" },
        habits = { flee = false, cover = true, gunner = true, strafe = true },
        members = { { "rifle", "KOS Rifleman" }, { "rifle", "KOS Rifleman" }, { "shotgun", "KOS Shotgun" } },
    },
    {
        key = "standoff", name = "TEST: Standoff warn first", base = "alife_police", bloc = "law", player = "careful",
        about = "Careful law crew. Warns first, then shoots if you stay or come closer. Tests the standoff, the badge bluff and I did time answers.",
        spawn = { program = "guard", programPool = "guard|patrol", encounterPool = "roamer", fewest = 3, most = 3 },
        support = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" },
        habits = { flee = false, cover = true, leader = true, withdraw = true },
        members = { { "pistol", "Standoff Deputy" }, { "pistol", "Standoff Deputy" }, { "shotgun", "Standoff Shotgun" } },
    },
    {
        key = "robbery", name = "TEST: Robbery crew", base = "alife_kettle", bloc = "gang", player = "careful",
        about = "Armed crew that walks up and demands your things. Tests the robbery module, bargaining and surrender.",
        spawn = { program = "roam", programPool = "roam|patrol", encounterPool = "roamer", fewest = 3, most = 3 },
        support = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" },
        habits = { flee = false, cover = true, ambusher = true },
        members = { { "kettle", "Robber" }, { "kettle", "Robber" }, { "breaker", "Robber Muscle" } },
    },
    {
        key = "fear", name = "TEST: Fear cowards", base = "alife_riverside", bloc = "civilian", player = "neutral",
        about = "Unarmed civilians that panic. Tests fear, fleeing from zombies and gunshots, panic and cowering.",
        spawn = { program = "roam", programPool = "roam", encounterPool = "roamer", fewest = 3, most = 3 },
        support = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" },
        habits = { flee = true, panic = true, gunFear = true, cover = false, withdraw = true },
        members = { { "unarmed", "Coward" }, { "unarmed", "Coward" }, { "unarmed", "Coward" } },
    },
    {
        key = "bravery", name = "TEST: Bravery armed group", base = "alife_riverside", bloc = "civilian", player = "friendly",
        about = "Armed civilians that should stand together. Tests early day bravery from allies in view and shattered morale when a mate dies.",
        spawn = { program = "patrol", programPool = "patrol", encounterPool = "roamer", fewest = 4, most = 4 },
        support = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" },
        habits = { flee = true, panic = true, cover = true, regroup = true, groupMarch = true },
        members = { { "hunter", "Brave Hunter" }, { "hunter", "Brave Hunter" }, { "pistol", "Brave Sidearm" }, { "melee", "Brave Axe" } },
    },
    {
        key = "clearmod", name = "TEST: Clear and breach squad", base = "alife_guard", bloc = "military", player = "neutral",
        about = "Disciplined squad for building clearing. Tests ClearMod, door stacking, room sweeps and routing round zombies.",
        spawn = { program = "patrol", programPool = "patrol", encounterPool = "roamer", fewest = 4, most = 4 },
        support = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" },
        habits = { flee = false, cover = true, doorstack = true, cqbsweep = true, flanking = true, leader = true, gunner = true },
        members = { { "rifle2", "Clear Lead" }, { "rifle", "Clear Rifle" }, { "rifle", "Clear Rifle" }, { "shotgun", "Clear Breacher" } },
    },
    {
        key = "stance", name = "TEST: Stance and weapon classes", base = "alife_guard", bloc = "military", player = "neutral",
        about = "One rifle, one pistol and one melee carrier in a disciplined squad. Tests crouch, kneel and prone stances and the stance rules per weapon class.",
        spawn = { program = "guard", programPool = "guard|patrol", encounterPool = "roamer", fewest = 3, most = 3 },
        support = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" },
        habits = { flee = false, cover = true, stance = true, withdraw = true, strafe = true },
        members = { { "rifle", "Stance Rifle" }, { "pistol", "Stance Pistol" }, { "melee", "Stance Melee" } },
    },
    {
        key = "hunters", name = "TEST: Hunters always hunt", base = "alife_knob_stalkers", bloc = "raider", player = "hostile",
        about = "Stealthy hunters that track you down. Tests the hunt and manhunt programs, ambushes and the assassination encounter.",
        spawn = { program = "hunt", programPool = "hunt|patrol", encounterPool = "assassination|roamer", fewest = 3, most = 3 },
        support = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" },
        habits = { flee = false, ambusher = true, stealth = true, sniper = true, cover = true },
        members = { { "stalker", "Hunter Marksman" }, { "stalkerGun", "Hunter Close" }, { "stalkerGun", "Hunter Close" } },
    },
    {
        key = "evolution", name = "TEST: Evolution scavengers", base = "alife_riverside", bloc = "civilian", player = "neutral",
        about = "Small scavenger crew for the faction evolution stages. Tests stage ups, kept gear, found clothing and the ammo stash.",
        spawn = { program = "looter", programPool = "looter|scavenge|patrol", encounterPool = "scavenger_crew|roamer", fewest = 3, most = 3 },
        support = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" },
        habits = { flee = true, scavenge = true, regroup = true, healing = true },
        members = { { "melee", "Evo Scavenger" }, { "pistol", "Evo Scavenger" }, { "hunter", "Evo Scavenger" } },
    },
    {
        key = "raid", name = "TEST: Raid wave", base = "alife_kettle", bloc = "raider", player = "hostile",
        about = "Six armed raiders that come as a wave. Tests the raid director, the warning cards, breach, holding and retreat phases.",
        spawn = { program = "patrol", programPool = "patrol|hunt", encounterPool = "fullscale_raid|raid", fewest = 6, most = 6 },
        support = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" },
        habits = { flee = false, cover = true, flanking = true, strafe = true, groupMarch = true },
        members = { { "kettle", "Raider Gun" }, { "kettle", "Raider Gun" }, { "rifle", "Raider Rifle" }, { "rifle", "Raider Rifle" },
            { "shotgun", "Raider Shotgun" }, { "breaker", "Raider Muscle" } },
    },
    {
        key = "support", name = "TEST: Radio support and Black Hawk", base = "alife_guard", bloc = "military", player = "hostile",
        about = "Hostile soldiers whose sergeant calls a helicopter. Tests support calls, the helicopter drop, rappel and the Black Hawk.",
        spawn = { program = "patrol", programPool = "patrol", encounterPool = "roamer", fewest = 3, most = 3 },
        support = { policy = "radio", type = "heli", size = 4, maxCalls = 2, heli = "support" },
        habits = { flee = false, cover = true, radioman = true, leader = true, gunner = true },
        members = { { "rifle2", "Support Sergeant", caller = true }, { "rifle", "Support Rifle" }, { "rifle", "Support Rifle" } },
    },
    {
        key = "driveby", name = "TEST: Drive-by car crew", base = "alife_kettle", bloc = "raider", player = "hostile",
        about = "Hostile crew that arrives by pickup. Tests car arrivals, drive-by shooting, pull-up and dismount.",
        spawn = { program = "patrol", programPool = "patrol", encounterPool = "roamer|broken_car", fewest = 3, most = 3 },
        support = { policy = "any", type = "ground", size = 3, maxCalls = 1, heli = "none", vehicle = "pickup" },
        habits = { flee = false, cover = true, strafe = true },
        members = { { "kettle", "Driver Gun" }, { "kettle", "Driver Gun" }, { "shotgun", "Driver Shotgun" } },
    },
    {
        key = "traveler", name = "TEST: Traveler car crew", base = "alife_riverside", bloc = "civilian", player = "friendly",
        about = "Friendly travelers with a worn pickup. Tests traveler crews, fuel life, the horn, camps and the car talk rows (fuel, jump start, repair, ride).",
        spawn = { program = "roam", programPool = "roam|patrol", encounterPool = "broken_car|roamer", fewest = 2, most = 3 },
        support = { policy = "any", type = "ground", size = 2, maxCalls = 1, heli = "none", vehicle = "pickup" },
        habits = { flee = true, scavenge = true, regroup = true },
        members = { { "hunter", "Traveler" }, { "pistol", "Traveler" }, { "unarmed", "Traveler Kid" } },
    },
    {
        key = "radio", name = "TEST: Radio caller crew", base = "alife_guard", bloc = "military", player = "neutral",
        about = "Neutral crew with a radio caller. Tests unit radio calls, answers, the Field Band and the radio event scenes next to a live crew.",
        spawn = { program = "guard", programPool = "guard|patrol", encounterPool = "roamer", fewest = 2, most = 3 },
        support = { policy = "radio", type = "ground", size = 3, maxCalls = 1, heli = "none" },
        habits = { flee = false, cover = true, radioman = true, leader = true },
        members = { { "rifle2", "Radio Sergeant", caller = true }, { "rifle", "Radio Operator" }, { "pistol", "Radio Guard" } },
    },
    {
        key = "tasks", name = "TEST: Task givers and traders", base = "alife_riverside", bloc = "civilian", player = "friendly",
        about = "Six friendly settlers. Tests the task draw, the giver marker, window posts, rewards, orders (follow, hold, guard) and trade talk.",
        spawn = { program = "guard", programPool = "guard|patrol", encounterPool = "roamer", fewest = 6, most = 6 },
        support = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" },
        habits = { flee = true, cover = true, orders = true, scavenge = true, healing = true },
        members = { { "hunter", "Task Hunter" }, { "pistol", "Task Guard" }, { "melee", "Task Handyman" },
            { "unarmed", "Task Farmer" }, { "unarmed", "Task Trader" }, { "pistol", "Task Elder" } },
    },
    {
        key = "outpost", name = "TEST: Outpost crew", base = "alife_guard", bloc = "family", player = "neutral",
        about = "Settlers that live in a staffed outpost. Tests outpost building, staffing, shift programs and the guard routine.",
        spawn = { program = "guard", programPool = "guard", encounterPool = "outpost", fewest = 4, most = 4, seats = "sturdy_house|holdout_house" },
        support = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" },
        habits = { flee = false, cover = true, fortify = true, nightHold = true, patrolRest = true },
        members = { { "rifle", "Outpost Watch" }, { "shotgun", "Outpost Watch" }, { "pistol", "Outpost Hand" }, { "melee", "Outpost Hand" } },
    },
    {
        key = "talk", name = "TEST: Talk and factions profiles", base = "alife_police", bloc = "worker", player = "friendly",
        about = "Friendly workers for the talk window. Tests the curated question pool, impact lines, locked hints, orders and the rumor rows.",
        spawn = { program = "guard", programPool = "guard", encounterPool = "roamer", fewest = 4, most = 4 },
        support = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" },
        habits = { flee = true, cover = true, orders = true },
        members = { { "pistol", "Talk Worker" }, { "melee", "Talk Worker" }, { "unarmed", "Talk Worker" }, { "hunter", "Talk Worker" } },
    },
    {
        key = "red", name = "TEST: Combat red team", base = "alife_guard", bloc = "military", player = "neutral",
        about = "Red team, hostile to the blue team, neutral to you. Spawn both teams 30 tiles apart to test squad fights, cover and stairs.",
        spawn = { program = "patrol", programPool = "patrol", encounterPool = "roamer", fewest = 3, most = 3 },
        support = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" },
        habits = { flee = false, cover = true, gunner = true, strafe = true, flanking = true, leader = true },
        members = { { "rifle2", "Red Lead" }, { "rifle", "Red Rifle" }, { "shotgun", "Red Shotgun" } },
        versus = "blue",
    },
    {
        key = "blue", name = "TEST: Combat blue team", base = "alife_police", bloc = "law", player = "neutral",
        about = "Blue team, hostile to the red team, neutral to you. Spawn both teams 30 tiles apart to test squad fights, cover and stairs.",
        spawn = { program = "patrol", programPool = "patrol", encounterPool = "roamer", fewest = 3, most = 3 },
        support = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" },
        habits = { flee = false, cover = true, gunner = true, strafe = true, flanking = true, leader = true },
        members = { { "shotgun", "Blue Shotgun" }, { "pistol", "Blue Pistol" }, { "pistol", "Blue Pistol" } },
        versus = "red",
    },
}
return Data
