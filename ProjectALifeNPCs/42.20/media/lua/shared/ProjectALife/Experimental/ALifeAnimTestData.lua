ProjectALife = ProjectALife or {}

local Data = {}
ProjectALife.AnimTestData = Data

Data.row = "anim4_testfaction"
Data.factionId = "alife_animtest"
Data.category = "TEST LAB"
Data.presetId = "animtest_squad"
Data.distance = 4
Data.arenaDistance = 12
Data.arena = { gang = "N", mil = "S", police = "E", survivor = "W" }

Data.forced = {
    anim4_prone = true, anim4_core = true, anim4_styles = true, anim4_hurt = true, anim4_death = true, anim4_dying = true,
    anim4_cover = true, anim4_look = true, anim4_hold = true, anim4_weapon = true, anim4_gait = true,
    anim4_tact = true,
}
Data.global = { anim4_probe = true }

Data.defaults = {
    spawn = { enabled = true, natural = false, odds = 0, firstDay = 0, lastDay = 3650 },
    memberRounds = 90,
    memberMags = 3,
}

Data.members = {
    milRifle = { src = "guard_rifleman", main = "Base.AssaultRifle", ammoStyle = "magazines", mags = 3, rounds = 90 },
    copRifle = { src = "police_deputy", main = "Base.AssaultRifle", ammoStyle = "magazines", mags = 3, rounds = 90 },
    copPistol = { src = "police_deputy", main = "Base.Pistol", ammoStyle = "magazines", mags = 3, rounds = 45 },
    raiderPistol = { src = "kettle_shooter", main = "Base.Pistol", ammoStyle = "magazines", mags = 3, rounds = 45 },
    raiderBat = { src = "kettle_shooter", bare = true, melee = "Base.BaseballBat" },
    civilian = { src = "riverside_hunter", bare = true, melee = "none" },
    gangPistol = { src = "kettle_shooter", main = "Base.Pistol", ammoStyle = "magazines", mags = 5, rounds = 75 },
    gangShotgun = { src = "kettle_shooter", main = "Base.Shotgun", ammoStyle = "rounds", rounds = 48 },
    gangBat = { src = "kettle_breaker", bare = true, melee = "Base.BaseballBat" },
    soldierLead = { src = "guard_sergeant", main = "Base.AssaultRifle", ammoStyle = "magazines", mags = 5, rounds = 150 },
    soldierRifle = { src = "guard_rifleman", main = "Base.AssaultRifle", ammoStyle = "magazines", mags = 5, rounds = 150 },
    soldierSmg = { src = "guard_rifleman", main = "Base.JS5_SMG", ammoStyle = "magazines", mags = 5, rounds = 150 },
    officerPistol = { src = "police_deputy", main = "Base.Pistol", ammoStyle = "magazines", mags = 5, rounds = 75 },
    officerRifle = { src = "police_deputy", main = "Base.AssaultRifle", ammoStyle = "magazines", mags = 5, rounds = 150 },
    officerShotgun = { src = "police_shotgun", main = "Base.Shotgun", ammoStyle = "rounds", rounds = 48 },
    survivorHunter = { src = "riverside_hunter", main = "Base.HuntingRifle", ammoStyle = "magazines", mags = 5, rounds = 75 },
    survivorPistol = { src = "riverside_scrapper", main = "Base.Pistol", ammoStyle = "magazines", mags = 5, rounds = 75 },
    survivorAxe = { src = "riverside_scrapper", bare = true, melee = "Base.Axe" },
    survivorBat = { src = "riverside_scrapper", bare = true, melee = "Base.BaseballBat" },
    survivorUnarmed = { src = "riverside_hunter", bare = true, melee = "none" },
}

local support = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" }
local fighters = { flee = false, cover = true, gunner = true, strafe = true, stance = true, leader = true, flanking = true }

Data.specs = {
    {
        key = "animtest", id = "alife_animtest", presetId = "animtest_squad", button = "Anim Test Squad",
        name = "Anim Test Squad", base = "alife_guard", bloc = "military", player = "neutral",
        about = "Six NPCs for the new animations: military rifle, police rifle, police pistol, raider pistol, raider bat, unarmed civilian. Neutral to you, they fight zombies",
        spawn = { program = "guard", programPool = "guard|patrol", encounterPool = "roamer", fewest = 6, most = 6 },
        support = { policy = "disabled", type = "ground", size = 2, maxCalls = 0, heli = "none" },
        habits = { flee = false, cover = true, gunner = true, strafe = true, stance = true, leader = true },
        mode = "guard",
        members = {
            { "milRifle", "Anim Soldier", group = "military", gait = "mil" },
            { "copRifle", "Anim Cop Rifle", group = "police", gait = "law" },
            { "copPistol", "Anim Cop Pistol", group = "police", gait = "law" },
            { "raiderPistol", "Anim Raider Pistol", group = "raider", gait = "crim" },
            { "raiderBat", "Anim Raider Bat", group = "raider", gait = "crim" },
            { "civilian", "Anim Civilian", group = "survivor", gait = "civ" },
        },
    },
    {
        key = "gang", id = "alife_animtest_gang", presetId = "animtest_gang", button = "Anim Test Raiders",
        name = "Anim Test Raiders", base = "alife_kettle", bloc = "raider", player = "neutral",
        about = "Six raiders in street clothes: two pistols, two pump shotguns, two baseball bats. Neutral to you until you make the test squads hostile",
        spawn = { program = "guard", programPool = "guard|patrol", encounterPool = "roamer", fewest = 6, most = 6 },
        support = support, habits = fighters, mode = "guard",
        members = {
            { "gangPistol", "Raider Pistol 1", group = "raider", gait = "crim" },
            { "gangPistol", "Raider Pistol 2", group = "raider", gait = "crim" },
            { "gangShotgun", "Raider Shotgun 1", group = "raider", gait = "crim" },
            { "gangShotgun", "Raider Shotgun 2", group = "raider", gait = "crim" },
            { "raiderBat", "Raider Bat 1", group = "raider", gait = "crim" },
            { "gangBat", "Raider Bat 2", group = "raider", gait = "crim" },
        },
    },
    {
        key = "mil", id = "alife_animtest_mil", presetId = "animtest_mil", button = "Anim Test Military",
        name = "Anim Test Military", base = "alife_guard", bloc = "military", player = "neutral",
        about = "Six soldiers: a sergeant and four riflemen with M16 rifles, one JS-5 SMG gunner, five magazines each. Neutral to you until you make the test squads hostile",
        spawn = { program = "guard", programPool = "guard|patrol", encounterPool = "roamer", fewest = 6, most = 6 },
        support = support, habits = fighters, mode = "guard",
        members = {
            { "soldierLead", "Soldier Sergeant", group = "military", gait = "mil" },
            { "soldierRifle", "Soldier Rifle 1", group = "military", gait = "mil" },
            { "soldierRifle", "Soldier Rifle 2", group = "military", gait = "mil" },
            { "soldierRifle", "Soldier Rifle 3", group = "military", gait = "mil" },
            { "soldierRifle", "Soldier Rifle 4", group = "military", gait = "mil" },
            { "soldierSmg", "Soldier SMG", group = "military", gait = "mil" },
        },
    },
    {
        key = "police", id = "alife_animtest_police", presetId = "animtest_police", button = "Anim Test Police",
        name = "Anim Test Police", base = "alife_police", bloc = "law", player = "neutral",
        about = "Six officers: two M9 pistols, two M16 rifles, two pump shotguns. Neutral to you until you make the test squads hostile",
        spawn = { program = "guard", programPool = "guard|patrol", encounterPool = "roamer", fewest = 6, most = 6 },
        support = support, habits = fighters, mode = "guard",
        members = {
            { "officerPistol", "Officer Pistol 1", group = "police", gait = "law" },
            { "officerPistol", "Officer Pistol 2", group = "police", gait = "law" },
            { "officerRifle", "Officer Rifle 1", group = "police", gait = "law" },
            { "officerRifle", "Officer Rifle 2", group = "police", gait = "law" },
            { "officerShotgun", "Officer Shotgun 1", group = "police", gait = "law" },
            { "officerShotgun", "Officer Shotgun 2", group = "police", gait = "law" },
        },
    },
    {
        key = "survivor", id = "alife_animtest_survivor", presetId = "animtest_survivor", button = "Anim Test Survivors",
        name = "Anim Test Survivors", base = "alife_riverside", bloc = "civilian", player = "neutral",
        about = "Six civilians: two hunting rifles, one pistol, an axe, a baseball bat and one unarmed. Neutral to you until you make the test squads hostile",
        spawn = { program = "guard", programPool = "guard|patrol", encounterPool = "roamer", fewest = 6, most = 6 },
        support = support, habits = fighters, mode = "guard",
        members = {
            { "survivorHunter", "Survivor Hunter 1", group = "survivor", gait = "civ" },
            { "survivorHunter", "Survivor Hunter 2", group = "survivor", gait = "civ" },
            { "survivorPistol", "Survivor Pistol", group = "survivor", gait = "civ" },
            { "survivorAxe", "Survivor Axe", group = "survivor", gait = "civ" },
            { "survivorBat", "Survivor Bat", group = "survivor", gait = "civ" },
            { "survivorUnarmed", "Survivor Unarmed", group = "survivor", gait = "civ" },
        },
    },
}

return Data
