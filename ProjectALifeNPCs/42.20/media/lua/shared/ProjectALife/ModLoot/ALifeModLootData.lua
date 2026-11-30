ProjectALife = ProjectALife or {}

local Data = {}
ProjectALife.ModLootData = Data

Data.rows = { weapons = "modloot_weapons", clothing = "modloot_clothing", sets = "modloot_sets" }
Data.vanillaMod = "pz-vanilla"
Data.modsFile = "alife_modloot_mods.txt"
Data.reportFile = "alife_modloot_latest.txt"
Data.locationsFile = "alife_modloot_locations.txt"
Data.budgetMs = 3
Data.checkEvery = 16
Data.shareWeapons = 20
Data.shareClothing = 20
Data.upgradeMargin = 1.12
Data.spareMagazines = 3
Data.minSwapRounds = 8
Data.strictModels = false
Data.maxFaults = 64
Data.shippedAccessoryScale = 0.35

Data.ownMods = { "projectalife", "alife_" }
Data.excludeNames = { "debug", "admin", "cheat", "godmode", "test", "dummy", "placeholder", "dev", "devtool", "devitem" }
Data.zombiePatterns = { "^zombie", "zombiebite", "^zed", "_zombie$", "infected" }
Data.toolNames = { "screwdriver", "wrench", "spanner", "pliers", "scissors", "pen", "pencil", "fork", "spoon", "ladle", "paintbrush", "toothbrush", "ruler", "tweezers", "chopstick", "whisk", "spatula", "thermometer" }
Data.excludeExact = {}
Data.neutralReasons = { mod_off = true, own_item = true, no_group = true }

Data.pistolCals = {
    ["9"] = true, ["9x19"] = true, ["9x18"] = true, ["9x21"] = true, ["9x17"] = true, ["9x39"] = false, ["45"] = true,
    ["38"] = true, ["357"] = true, ["44"] = true, ["40"] = true, ["10"] = true, ["22"] = true, ["22lr"] = true,
    ["32"] = true, ["380"] = true, ["762x25"] = true, ["57x28"] = true, ["46x30"] = true, ["9para"] = true,
}
Data.shellWords = { "shell", "gauge", "shotgun", "12g", "12x70", "20x70", "23x75", "buckshot", "slug" }
Data.sniperRange = 35
Data.sniperMaxCapacity = 10
Data.heavyWeight = 3.0
Data.minMeleeDamage = 0.5
Data.minRangedDamage = 0.1

Data.categoryClass = {
    axe = "axe", spear = "spear", longblade = "blade", smallblade = "blade_light",
    blunt = "blunt", smallblunt = "melee_light", improvised = "melee_light",
}

Data.holdClass = {
    handgun = "handgun", revolver = "handgun", smg = "rifle", rifle = "rifle", shotgun = "rifle", sniper = "rifle",
    spear = "spear", blade = "melee", blade_light = "melee", axe = "melee", blunt = "melee", melee_light = "melee",
    heavy = "melee",
}

Data.family = {
    handgun = "side", revolver = "side", smg = "long", rifle = "long", shotgun = "long", sniper = "long",
    spear = "melee", blade = "melee", blade_light = "melee", axe = "melee", blunt = "melee", melee_light = "melee",
    heavy = "melee",
}

Data.slotOfFamily = { side = "secondary", long = "primary" }

Data.rangedWeights = { damage = 22, range = 0.9, capacity = 1.2, condition = 0.8, noise = 0.08, scale = 1.0 }
Data.meleeWeights = { damage = 18, range = 6, condition = 0.9, weight = 1.5, hits = 1.5, scale = 1.0 }
Data.tierCuts = { 22, 40, 58, 76 }

Data.rolePrefs = {
    default = { handgun = 0.85, revolver = 0.8, smg = 1.0, rifle = 1.05, shotgun = 0.95, sniper = 0.7, blade = 1.0, blade_light = 0.8, axe = 1.0, blunt = 1.0, melee_light = 0.8, spear = 0.8, heavy = 0.95 },
    assault = { handgun = 0.7, revolver = 0.65, smg = 1.1, rifle = 1.2, shotgun = 1.0, sniper = 0.6, blade = 0.9, axe = 0.9, blunt = 0.9 },
    marksman = { handgun = 0.75, revolver = 0.75, smg = 0.7, rifle = 1.0, shotgun = 0.6, sniper = 1.3 },
    guard = { handgun = 0.9, revolver = 0.9, smg = 1.0, rifle = 1.0, shotgun = 1.2, sniper = 0.6 },
    police = { handgun = 1.1, revolver = 1.0, smg = 1.0, rifle = 0.95, shotgun = 1.2, sniper = 0.7 },
    scavenger = { handgun = 1.0, revolver = 1.0, smg = 0.9, rifle = 0.95, shotgun = 1.1, sniper = 0.6, blade = 1.1, axe = 1.1, blunt = 1.1 },
    raider = { handgun = 0.95, revolver = 0.95, smg = 1.1, rifle = 1.0, shotgun = 1.2, sniper = 0.5, axe = 1.2, blunt = 1.15, heavy = 1.1 },
    medic = { handgun = 1.1, revolver = 1.0, smg = 0.8, rifle = 0.6, shotgun = 0.6, sniper = 0.4, blade_light = 1.0 },
    civilian = { handgun = 1.1, revolver = 1.1, smg = 0.6, rifle = 0.8, shotgun = 1.0, sniper = 0.4, blade = 0.9, blunt = 1.0 },
}

Data.blocRole = {
    military = "assault", elite = "assault", federation = "assault", law = "police", rescue = "guard", crime = "raider",
    raider = "raider", gang = "raider", club = "raider", prison = "guard", family = "civilian", civilian = "civilian",
    worker = "scavenger",
}

Data.tagRole = { medic = "medic", doctor = "medic", nurse = "medic", sniper = "marksman", marksman = "marksman", scout = "marksman", scavenger = "scavenger", gunner = "assault", guard = "guard" }

Data.blocStyle = {
    military = "tactical", elite = "tactical", federation = "tactical", law = "law", rescue = "rescue", crime = "raider",
    raider = "raider", gang = "biker", club = "punk", prison = "law", family = "civilian", civilian = "civilian", worker = "scavenger",
}

Data.tagStyle = { medic = "medic", doctor = "medic", nurse = "medic", sniper = "ranger", scout = "ranger", scavenger = "scavenger", ranger = "ranger" }

Data.groupOfLocation = {
    hat = "Hat", fullhat = "Hat", mask = "Mask", maskeyes = "Mask", maskfull = "Mask", eyes = "Eyes",
    tshirt = "Tshirt", tanktop = "Tshirt", shortsleeveshirt = "Tshirt", jersey = "Tshirt", shirt = "Top",
    sweater = "Sweater", sweaterhat = "Sweater",
    jacket = "Jacket", jacketdown = "Jacket", jacketbulky = "Jacket", jackethat = "Jacket", jackethatbulky = "Jacket", jacketsuit = "Jacket",
    torsoextravest = "Vest", torsoextravestbullet = "Vest", cuirass = "Vest", webbing = "Webbing",
    boilersuit = "FullSuit", fullsuit = "FullSuit", bodycostume = "FullSuit", dress = "FullSuit", longdress = "FullSuit",
    hands = "Hands", pants = "Pants", pantsskinny = "Pants", pantsextra = "Pants", shortpants = "Pants", shortsshort = "Pants",
    skirt = "Pants", longskirt = "Pants", legs1 = "Pants", socks = "Socks", shoes = "Shoes", scarf = "Scarf", neck = "Neck",
    back = "Back", satchel = "Back", belt = "Belt", beltextra = "Holster",
}

Data.fullBody = { FullSuit = true }
Data.torsoGroups = { Top = true, Tshirt = true, Sweater = true, FullSuit = true }
Data.legGroups = { Pants = true, FullSuit = true }
Data.footGroups = { Shoes = true }
Data.required = { torso = true, legs = true, feet = true }
Data.coldOuter = { Jacket = true, Sweater = true }
Data.bulkyGroups = { Jacket = true, Vest = true, Sweater = true }
Data.maxBulky = 2

Data.seasonWarm = {
    winter = { min = 0.3, max = 9 }, autumn = { min = 0.15, max = 9 },
    spring = { min = 0, max = 0.75 }, summer = { min = 0, max = 0.5 },
}
Data.warmGroups = { Jacket = true, Sweater = true, Hat = true, Scarf = true, Hands = true }

Data.colourWords = {
    black = "black", dark = "black", noir = "black", white = "white", grey = "grey", gray = "grey", ash = "grey", silver = "grey",
    green = "green", olive = "green", forest = "green", od = "green", blue = "blue", navy = "blue", denim = "blue", red = "red",
    crimson = "red", maroon = "red", brown = "brown", leather = "brown", tan = "tan", khaki = "tan", coyote = "tan", sand = "tan",
    beige = "tan", yellow = "yellow", orange = "orange", purple = "purple", pink = "pink",
}
Data.camoWords = {
    woodland = "camo_green", jungle = "camo_green", olive = "camo_green", forest = "camo_green", flecktarn = "camo_green",
    multicam = "camo_green", desert = "camo_desert", dcu = "camo_desert", sand = "camo_desert", tiger = "camo_green",
    urban = "camo_urban", arctic = "camo_urban", snow = "camo_urban", digital = "camo_urban",
}

Data.palettes = {
    tactical = { "green", "camo_green", "tan", "black", "camo_desert", "camo_urban", "grey" },
    law = { "blue", "black", "grey", "white" },
    rescue = { "red", "yellow", "blue", "black", "orange" },
    raider = { patchwork = true },
    biker = { "black", "brown", "red", "grey" },
    punk = { "black", "red", "grey", "purple", "green" },
    medic = { "white", "blue", "green", "grey" },
    ranger = { "green", "brown", "tan", "camo_green" },
    scavenger = { "brown", "grey", "green", "tan", "black", "blue" },
    civilian = { "blue", "grey", "brown", "green", "black", "white", "tan", "red" },
}

Data.styles = {
    tactical = {
        words = { "tactical", "combat", "kevlar", "plate", "assault", "operator", "swat", "bdu", "recon", "army", "military", "camo", "ranger", "molle", "helmet", "vest", "webbing", "gloves", "boots", "utility", "cargo" },
        groups = { Hat = 55, Hands = 70, Vest = 80, Back = 35, Mask = 12, Eyes = 15 },
        camo = true,
    },
    law = {
        words = { "police", "sheriff", "swat", "deputy", "trooper", "patrol", "officer", "uniform", "kevlar", "vest", "cap", "boots", "duty" },
        groups = { Hat = 60, Hands = 40, Vest = 70, Eyes = 15 },
    },
    rescue = {
        words = { "fire", "fireman", "rescue", "ems", "paramedic", "reflective", "hivis", "helmet", "boots", "gloves", "coverall" },
        groups = { Hat = 60, Hands = 60, Vest = 30 },
    },
    raider = {
        words = { "leather", "spike", "studded", "scrap", "patch", "worn", "ripped", "bandana", "mask", "gloves", "boots", "hide", "armor", "armour", "plate" },
        groups = { Hat = 40, Hands = 55, Vest = 45, Mask = 30, Back = 25, Scarf = 20 },
    },
    biker = {
        words = { "biker", "leather", "jacket", "boots", "gloves", "bandana", "helmet", "vest", "denim", "chain" },
        groups = { Hat = 25, Hands = 70, Vest = 45, Scarf = 20 },
    },
    punk = {
        words = { "punk", "spike", "studded", "ripped", "band", "leather", "boots", "mohawk", "chain", "graffiti" },
        groups = { Hands = 45, Scarf = 25, Vest = 30, Mask = 10 },
    },
    medic = {
        words = { "medic", "medical", "scrubs", "nurse", "doctor", "surgical", "lab", "coat", "paramedic" },
        groups = { Hat = 20, Hands = 50, Mask = 25, Back = 30 },
    },
    ranger = {
        words = { "ranger", "forest", "hunter", "hunting", "camo", "boonie", "poncho", "ghillie", "wool", "boots" },
        groups = { Hat = 55, Hands = 50, Vest = 40, Back = 55, Scarf = 20 },
        camo = true,
    },
    scavenger = {
        words = { "work", "cargo", "utility", "denim", "leather", "hiking", "backpack", "bag", "pack", "boots", "gloves", "hat", "cap" },
        groups = { Hat = 40, Hands = 45, Vest = 25, Back = 70, Scarf = 20 },
    },
    civilian = {
        words = { "casual", "denim", "shirt", "sweater", "jumper", "hoodie", "jeans", "trainers", "cap", "beanie" },
        groups = { Hat = 25, Hands = 20, Back = 20, Scarf = 15 },
    },
}

Data.fallbacks = {
    default = {
        Top = { "Base.Shirt_Denim", "Base.Shirt_Lumberjack", "Base.Shirt_Workman" },
        Tshirt = { "Base.Tshirt_DefaultTEXTURE_TINT" },
        Pants = { "Base.Trousers_Black", "Base.Trousers_Denim", "Base.Trousers_DefaultTEXTURE_TINT" },
        Shoes = { "Base.Shoes_Black", "Base.Shoes_BlackBoots", "Base.Shoes_TrainerTINT" },
        Hat = { "Base.Hat_Beany" }, Hands = { "Base.Gloves_LeatherGloves" }, Back = { "Base.Bag_Schoolbag" },
    },
    tactical = {
        Tshirt = { "Base.Tshirt_ArmyGreen" }, Pants = { "Base.Trousers_ArmyService" }, Shoes = { "Base.Shoes_ArmyBoots" },
        Hat = { "Base.Hat_Army", "Base.Hat_BaseballCapArmy" }, Hands = { "Base.Gloves_LeatherGloves" },
        Vest = { "Base.Vest_BulletArmy" }, Back = { "Base.Bag_ALICEpack_Army", "Base.Bag_ALICEpack" },
    },
    law = {
        Tshirt = { "Base.Tshirt_Profession_PoliceBlue" }, Pants = { "Base.Trousers_Police" }, Shoes = { "Base.Shoes_BlackBoots" },
        Hat = { "Base.Hat_Police" }, Hands = { "Base.Gloves_LeatherGloves" }, Vest = { "Base.Vest_BulletPolice" },
    },
    rescue = {
        Pants = { "Base.Trousers_Black" }, Shoes = { "Base.Shoes_BlackBoots" }, Hat = { "Base.Hat_HardHat" },
        Hands = { "Base.Gloves_LeatherGloves" },
    },
    raider = {
        Top = { "Base.Shirt_Denim" }, Pants = { "Base.Trousers_Denim", "Base.Trousers_Black" },
        Shoes = { "Base.Shoes_BlackBoots", "Base.Shoes_Black" }, Hat = { "Base.Hat_Bandana" }, Hands = { "Base.Gloves_LeatherGloves" },
    },
    biker = {
        Pants = { "Base.Trousers_Denim" }, Shoes = { "Base.Shoes_BlackBoots" },
        Hands = { "Base.Gloves_LeatherGloves" }, Hat = { "Base.Hat_Bandana" },
    },
    punk = {
        Pants = { "Base.Trousers_Denim", "Base.Trousers_Black" },
        Shoes = { "Base.Shoes_BlackBoots" }, Hands = { "Base.Gloves_FingerlessGloves" },
    },
    medic = {
        Top = { "Base.Shirt_Scrubs" }, Pants = { "Base.Trousers_Scrubs" }, Shoes = { "Base.Shoes_Black" },
        Hat = { "Base.Hat_SurgicalCap" }, Hands = { "Base.Gloves_Surgical" },
    },
    ranger = {
        Top = { "Base.Shirt_Lumberjack" }, Pants = { "Base.Trousers_Denim" },
        Shoes = { "Base.Shoes_BlackBoots" }, Hat = { "Base.Hat_BaseballCapGreen" }, Hands = { "Base.Gloves_LeatherGloves" },
        Back = { "Base.Bag_NormalHikingBag", "Base.Bag_ALICEpack" },
    },
    scavenger = {
        Top = { "Base.Shirt_Workman", "Base.Shirt_Lumberjack" }, Pants = { "Base.Trousers_Denim" },
        Shoes = { "Base.Shoes_BlackBoots", "Base.Shoes_Brown" }, Hat = { "Base.Hat_BaseballCapGreen" },
        Hands = { "Base.Gloves_LeatherGloves" }, Back = { "Base.Bag_Schoolbag", "Base.Bag_NormalHikingBag" },
    },
    civilian = {
        Top = { "Base.Shirt_Denim" }, Pants = { "Base.Trousers_Denim", "Base.Trousers_Black" },
        Shoes = { "Base.Shoes_TrainerTINT", "Base.Shoes_Black" },
    },
}

Data.shareGroups = { "Jacket", "Pants", "Hat", "Vest", "Hands", "Shoes", "Back" }
Data.boxRounds = { pistol = 50, rifle = 20, shell = 25, other = 20 }
Data.cartonFactor = 12
Data.cartonWords = { "carton", "case" }
Data.boxWords = { "box", "crate" }

return Data
