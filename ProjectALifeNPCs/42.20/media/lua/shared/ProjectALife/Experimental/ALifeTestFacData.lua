ProjectALife = ProjectALife or {}

local Data = {}
ProjectALife.TestFacData = Data

Data.row = "testfactions"
Data.category = "TEST LAB"
Data.distance = 15
Data.places = {
    { id = "me", label = "Place: on me", distance = 0 },
    { id = "d15", label = "Place: 15 ahead", distance = 15 },
    { id = "d30", label = "Place: 30 ahead", distance = 30 },
    { id = "cursor", label = "Place: clicked spot", distance = 15 },
}
Data.defaultPlace = "d15"

Data.defaults = {
    spawn = { enabled = true, natural = false, odds = 0, firstDay = 0, lastDay = 3650 },
    memberRounds = 90,
    memberMags = 3,
}

Data.members = {
    m16 = { src = "guard_rifleman", main = "Base.AssaultRifle", ammoStyle = "magazines", mags = 3, rounds = 90 },
    pistol = { src = "guard_rifleman", main = "Base.Pistol", ammoStyle = "magazines", mags = 3, rounds = 45 },
    smg = { src = "guard_rifleman", main = "Base.JS5_SMG", ammoStyle = "magazines", mags = 3, rounds = 90 },
    shotgun = { src = "guard_rifleman", main = "Base.Shotgun", ammoStyle = "rounds", rounds = 40 },
    scoped = { src = "guard_marksman", main = "Base.HuntingRifle", ammoStyle = "magazines", mags = 3, rounds = 45,
        attach = { ["Base.HuntingRifle"] = "Base.x4Scope" } },
    bat = { src = "guard_rifleman", bare = true, melee = "Base.BaseballBat" },
    knife = { src = "guard_rifleman", bare = true, melee = "Base.HuntingKnife" },
    heavy = { src = "guard_rifleman", main = "Base.AssaultRifle", ammoStyle = "magazines", mags = 8, rounds = 240,
        health = 300, reduction = 35,
        clothing = {
            Cuirass = "Base.Cuirass_Metal", Gorget = "Base.Gorget_Metal", Hands = "Base.Gloves_MetalArmour",
            Hat = "Base.Hat_MetalHelmet", Tshirt = "Base.Tshirt_Metal", Shoes = "Base.Shoes_ArmyBoots",
            Pants = "Base.Trousers_CamoGreen",
            LeftForearm = "Base.Vambrace_FullMetal_Left", RightForearm = "Base.Vambrace_FullMetal_Right",
            LeftGreave = "Base.ShinKneeGuard_L_Metal", RightGreave = "Base.ShinKneeGuard_R_Metal",
            LeftThigh = "Base.ThighMetal_L", RightThigh = "Base.ThighMetal_R",
        } },
    raiderRifle = { src = "kettle_shooter", main = "Base.AssaultRifle", ammoStyle = "magazines", mags = 3, rounds = 90 },
    raiderSmg = { src = "kettle_shooter", main = "Base.JS5_SMG", ammoStyle = "magazines", mags = 3, rounds = 90 },
    raiderShotgun = { src = "kettle_shooter", main = "Base.Shotgun", ammoStyle = "rounds", rounds = 40 },
    raiderPistol = { src = "kettle_shooter", main = "Base.Pistol", ammoStyle = "magazines", mags = 3, rounds = 45 },
    friendHunter = { src = "riverside_hunter", main = "Base.HuntingRifle", ammoStyle = "magazines", mags = 3, rounds = 45 },
    friendPistol = { src = "police_deputy", main = "Base.Pistol", ammoStyle = "magazines", mags = 3, rounds = 45 },
    friendRifle = { src = "guard_rifleman", main = "Base.AssaultRifle", ammoStyle = "magazines", mags = 3, rounds = 90 },
    friendAxe = { src = "riverside_scrapper", melee = "Base.Axe" },
}

local squadSupport = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" }
local squadHabits = { flee = false, cover = true, gunner = true, strafe = true, flanking = true, leader = true, stance = true }

Data.specs = {
    {
        key = "tf_rifle_squad", name = "TEST Rifle Squad", base = "alife_guard", bloc = "military", player = "neutral",
        about = "Four soldiers with M16 rifles (Base.AssaultRifle), 3 magazines each. Neutral to you; the Hostile stance makes them attack. For leaning, cover and squad fights.",
        spawn = { program = "patrol", programPool = "patrol", encounterPool = "roamer", fewest = 4, most = 4 },
        support = squadSupport, habits = squadHabits, mode = "patrol",
        members = { { "m16", "Rifle 1" }, { "m16", "Rifle 2" }, { "m16", "Rifle 3" }, { "m16", "Rifle 4" } },
    },
    {
        key = "tf_handgun_squad", name = "TEST Handgun Squad", base = "alife_guard", bloc = "military", player = "neutral",
        about = "Four soldiers with the M9 pistol (Base.Pistol), 3 magazines each. Neutral to you. For handgun stances and cover.",
        spawn = { program = "patrol", programPool = "patrol", encounterPool = "roamer", fewest = 4, most = 4 },
        support = squadSupport, habits = squadHabits, mode = "patrol",
        members = { { "pistol", "Handgun 1" }, { "pistol", "Handgun 2" }, { "pistol", "Handgun 3" }, { "pistol", "Handgun 4" } },
    },
    {
        key = "tf_smg_squad", name = "TEST SMG Squad", base = "alife_guard", bloc = "military", player = "neutral",
        about = "Four soldiers with the JS-5 (Base.JS5_SMG, magazine Base.JS5_SMG_Clip), 3 magazines each. Neutral to you. For automatic fire and the JS-5 look.",
        spawn = { program = "patrol", programPool = "patrol", encounterPool = "roamer", fewest = 4, most = 4 },
        support = squadSupport, habits = squadHabits, mode = "patrol",
        members = { { "smg", "SMG 1" }, { "smg", "SMG 2" }, { "smg", "SMG 3" }, { "smg", "SMG 4" } },
    },
    {
        key = "tf_sniper_pair", name = "TEST Sniper Pair", base = "alife_guard", bloc = "military", player = "neutral",
        about = "Two marksmen with scoped hunting rifles (Base.HuntingRifle with Base.x4Scope) that hold position crouched. Neutral to you. For overwatch and long range fire.",
        spawn = { program = "guard", programPool = "guard", encounterPool = "roamer", fewest = 2, most = 2 },
        support = squadSupport,
        habits = { flee = false, cover = true, stance = true, sniper = true, stealth = true, ambusher = true, withdraw = true },
        mode = "guard",
        members = { { "scoped", "Sniper 1" }, { "scoped", "Sniper 2" } },
    },
    {
        key = "tf_shotgun_squad", name = "TEST Shotgun Squad", base = "alife_guard", bloc = "military", player = "neutral",
        about = "Four soldiers with pump shotguns (Base.Shotgun). Neutral to you. For close range fights and breaching.",
        spawn = { program = "patrol", programPool = "patrol", encounterPool = "roamer", fewest = 4, most = 4 },
        support = squadSupport, habits = squadHabits, mode = "patrol",
        members = { { "shotgun", "Shotgun 1" }, { "shotgun", "Shotgun 2" }, { "shotgun", "Shotgun 3" }, { "shotgun", "Shotgun 4" } },
    },
    {
        key = "tf_melee_squad", name = "TEST Melee Squad", base = "alife_guard", bloc = "military", player = "neutral",
        about = "Four soldiers with no gun: two baseball bats and two hunting knives. Neutral to you; the Hostile stance makes them rush you. For melee footwork.",
        spawn = { program = "patrol", programPool = "patrol", encounterPool = "roamer", fewest = 4, most = 4 },
        support = squadSupport,
        habits = { flee = false, cover = false, strafe = true, groupMarch = true, leader = true },
        mode = "patrol",
        members = { { "bat", "Bat 1" }, { "bat", "Bat 2" }, { "knife", "Knife 1" }, { "knife", "Knife 2" } },
    },
    {
        key = "tf_juggernaut", name = "TEST Juggernaut", base = "alife_guard", bloc = "military", player = "neutral",
        about = "One heavy NPC: metal armor set, 300 health, damage reduction 35, an M16 with 8 magazines. A plain stand-in until the juggernaut class lands. Neutral to you.",
        spawn = { program = "patrol", programPool = "patrol", encounterPool = "roamer", fewest = 1, most = 1 },
        support = squadSupport,
        habits = { flee = false, cover = false, gunner = true, strafe = false, stance = false, withdraw = false },
        mode = "patrol",
        members = { { "heavy", "Heavy 1" } },
    },
    {
        key = "tf_team_a", name = "TEST-A", base = "alife_guard", bloc = "military", player = "hostile", versus = "tf_team_b",
        about = "Mixed team of four (M16, JS-5, shotgun, pistol). Kill on sight to you and to TEST-B. Spawn A and B 30 tiles apart to test squad fights.",
        spawn = { program = "patrol", programPool = "patrol", encounterPool = "roamer", fewest = 4, most = 4 },
        support = squadSupport, habits = squadHabits, mode = "patrol",
        members = { { "m16", "A Rifle" }, { "smg", "A SMG" }, { "shotgun", "A Shotgun" }, { "pistol", "A Pistol" } },
    },
    {
        key = "tf_team_b", name = "TEST-B", base = "alife_kettle", bloc = "raider", player = "hostile", versus = "tf_team_a",
        about = "Mixed team of four (M16, JS-5, shotgun, pistol). Kill on sight to you and to TEST-A. Spawn A and B 30 tiles apart to test squad fights.",
        spawn = { program = "patrol", programPool = "patrol", encounterPool = "roamer", fewest = 4, most = 4 },
        support = squadSupport, habits = squadHabits, mode = "patrol",
        members = { { "raiderRifle", "B Rifle" }, { "raiderSmg", "B SMG" }, { "raiderShotgun", "B Shotgun" }, { "raiderPistol", "B Pistol" } },
    },
    {
        key = "tf_friend", name = "TEST-FRIEND", base = "alife_riverside", bloc = "civilian", player = "friendly",
        about = "Four friendly survivors (hunting rifle, pistol, M16, axe) on your side. Talk to one and give the follow order to make them followers.",
        spawn = { program = "guard", programPool = "guard|patrol", encounterPool = "roamer", fewest = 4, most = 4 },
        support = squadSupport,
        habits = { flee = false, cover = true, orders = true, gunner = true, strafe = true, healing = true },
        mode = "guard",
        members = { { "friendHunter", "Friend Hunter" }, { "friendPistol", "Friend Pistol" }, { "friendRifle", "Friend Rifle" }, { "friendAxe", "Friend Axe" } },
    },
}

return Data
