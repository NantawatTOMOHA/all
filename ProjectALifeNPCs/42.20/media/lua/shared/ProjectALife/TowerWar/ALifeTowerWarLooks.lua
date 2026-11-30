require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/TowerWar/ALifeTowerWarData"

ProjectALife = ProjectALife or {}

local Looks = { metrics = { built = 0, armed = 0, m60 = 0, ammo = 0, swapped = 0 } }
ProjectALife.TowerWarLooks = Looks

Looks.settings = {
    six = { "vulture", "choir", "remnant", "police", "mercs", "militia" },
    swap = { glass = { "choir", "vulture", "mercs" }, gang = { "militia", "police", "remnant" } },
    lateMags = { holding = 5, assault = 4 },
    gunnerMain = "Base.AssaultRifle",
    m60Percent = 35,
    m60Belts = 2,
    fallbackGun = "Base.AssaultRifle",
    fallbackMags = 4,
    crewGear = { rifle = true, rifle2 = true, sniper = true, gunner = true },
    fiestaOrder = { "vulture", "choir", "mercs", "remnant", "police", "militia" },
    body = { hp = 70, might = 7, stamina = 7, alertness = 7, aim = 7 },
    drop = { magsMost = 2, magsOdds = 35, gunOdds = 100, armorOdds = 25 },
}

local VOICE = {
    vulture = { "pal_outlaw_1", "pal_outlaw_2" },
    choir = { "pal_outlaw_2", "pal_outlaw_1" },
    remnant = { "pal_military_1", "pal_military_3" },
    police = { "pal_law_enforcement_operator_1", "pal_law_enforcement_operator_3" },
    mercs = { "pal_mercenary_1", "pal_mercenary_2", "pal_mercenary_5" },
    militia = { "pal_american_survivor_1", "pal_american_survivor_3" },
}
-- Four profiles are women's voices, so each group's women speak with the one of its kind.
local WOMEN_VOICE = { remnant = "pal_military_2", vulture = "pal_outlaw_3", choir = "pal_outlaw_3",
    police = "pal_law_enforcement_operator_2", militia = "pal_american_survivor_2" }
Looks.voices = VOICE
Looks.womenVoices = WOMEN_VOICE

Looks.factions = {
    vulture = {
        about = "Endgame raiders that hold the tower lower floors. Black leather, red bandanas, spiked plates, stolen armour, kill on sight",
        presets = {
            { name = "Vulture Hog", gear = "gunner", sex = "male", hair = "Mullet", beard = "Chops",
                A = { Hat = "Base.Hat_Army", Mask = "Base.Hat_BandanaMask", Jacket = "Base.Jacket_LeatherBlack", Tshirt = "Base.Tshirt_Rock",
                    Vest = "Base.Vest_BulletCivilian", Pants = "Base.Trousers_LeatherBlack", Shoes = "Base.Shoes_BlackBoots",
                    Hands = "Base.Gloves_FingerlessLeatherGloves_Black", Back = "Base.Bag_ALICEpack" },
                B = { Hat = "Base.Hat_CrashHelmetFULL_Black_Spiked", Jacket = "Base.Jacket_Leather_Punk", Tshirt = "Base.Tshirt_Metal",
                    Vest = "Base.Vest_BulletSWAT", Pants = "Base.Trousers_LeatherBlack", Shoes = "Base.Shoes_BlackBoots",
                    Hands = "Base.Gloves_LeatherGlovesBlack", Back = "Base.Bag_ALICEpack" } },
            { name = "Vulture Gun", gear = "smg", sex = "female", hair = "Cornrows",
                A = { Hat = "Base.Hat_CrashHelmet", Mask = "Base.Hat_BandanaMask", Eyes = "Base.Glasses_Shooting", Tshirt = "Base.Tshirt_Rock",
                    Vest = "Base.Vest_CatcherVest_Red", Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_BlackBoots",
                    Hands = "Base.Gloves_LeatherGlovesBlack", LeftForearm = "Base.Vambrace_LeatherSpike_Left", RightForearm = "Base.Vambrace_LeatherSpike_Right",
                    Back = "Base.Bag_SurvivorBag" },
                B = { Hat = "Base.Hat_Army", Mask = "Base.Hat_BalaclavaFace", Tshirt = "Base.Tshirt_Metal", Jacket = "Base.Jacket_LeatherBlack",
                    Vest = "Base.Vest_CatcherVest_Red", Pants = "Base.Trousers_LeatherBlack", Shoes = "Base.Shoes_BlackBoots",
                    Hands = "Base.Gloves_FingerlessLeatherGloves_Black", Back = "Base.Bag_SurvivorBag" } },
            { name = "Vulture Breacher", gear = "shotgun", sex = "male", hair = "Bald", beard = "Full",
                A = { Hat = "Base.Hat_CrashHelmetFULL_Spiked", Tshirt = "Base.Tshirt_Rock", Vest = "Base.Vest_BulletSWAT",
                    Jacket = "Base.Jacket_LeatherBlack", Pants = "Base.Trousers_LeatherBlack", Shoes = "Base.Shoes_BlackBoots",
                    Hands = "Base.Gloves_LeatherGlovesBlack", LeftGreave = "Base.GreaveSpike_Left", RightGreave = "Base.GreaveSpike_Right",
                    Back = "Base.Bag_ALICEpack" },
                B = { Hat = "Base.Hat_MetalScrapHelmet", Tshirt = "Base.Tshirt_Metal", Vest = "Base.Vest_CatcherVest_Red",
                    Jacket = "Base.Jacket_Leather_Punk", Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_BlackBoots",
                    Hands = "Base.Gloves_FingerlessLeatherGloves_Black", Back = "Base.Bag_ALICEpack" } },
            { name = "Vulture Lead", gear = "rifle2", sex = "male", hair = "GreasedBack", beard = "Moustache",
                A = { Hat = "Base.Hat_RiotHelmet", Tshirt = "Base.Tshirt_Metal", Jacket = "Base.Jacket_LeatherBlack", Vest = "Base.Vest_BulletSWAT",
                    Pants = "Base.Trousers_LeatherBlack", Shoes = "Base.Shoes_BlackBoots", Hands = "Base.Gloves_LeatherGlovesBlack",
                    Back = "Base.Bag_Military" },
                B = { Hat = "Base.Hat_Army", Mask = "Base.Hat_BandanaMask", Eyes = "Base.Glasses_Aviators", Tshirt = "Base.Tshirt_Rock",
                    Jacket = "Base.Jacket_Leather_Punk", Vest = "Base.Vest_BulletCivilian", Pants = "Base.Trousers_Black",
                    Shoes = "Base.Shoes_BlackBoots", Hands = "Base.Gloves_LeatherGlovesBlack", Back = "Base.Bag_Military" } },
            { name = "Vulture Rifle", gear = "rifle", sex = "female", hair = "PonyTail",
                A = { Hat = "Base.Hat_CrashHelmet", Mask = "Base.Hat_BandanaMask", Tshirt = "Base.Tshirt_Metal", Jacket = "Base.Jacket_LeatherBlack",
                    Vest = "Base.Vest_BulletCivilian", Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_BlackBoots",
                    Hands = "Base.Gloves_FingerlessLeatherGloves_Black", Back = "Base.Bag_SurvivorBag" },
                B = { Hat = "Base.Hat_CrashHelmetFULL_Black", Tshirt = "Base.Tshirt_Rock", Vest = "Base.Vest_CatcherVest_Red",
                    Pants = "Base.Trousers_LeatherBlack", Shoes = "Base.Shoes_BlackBoots", Hands = "Base.Gloves_LeatherGlovesBlack",
                    LeftThigh = "Base.ThighMetalSpike_L", RightThigh = "Base.ThighMetalSpike_R", Back = "Base.Bag_SurvivorBag" } },
        },
    },
    choir = {
        about = "Endgame raiders that hold the middle of the tower. Welded scrap plate, metal helmets, welding goggles, black coats, kill on sight",
        presets = {
            { name = "Choir Rifle", gear = "rifle", sex = "male", hair = "Short", beard = "BeardOnly",
                A = { Hat = "Base.Hat_MetalHelmet", Tshirt = "Base.Tshirt_Metal", Jacket = "Base.Jacket_Black", Cuirass = "Base.Cuirass_Metal",
                    Gorget = "Base.Gorget_Metal", Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_WorkBoots", Hands = "Base.Gloves_MetalArmour",
                    Back = "Base.Bag_Military" },
                B = { Hat = "Base.Hat_Army", Eyes = "Base.Glasses_OldWeldingGoggles", Mask = "Base.Hat_BalaclavaFace", Tshirt = "Base.Tshirt_Metal",
                    Cuirass = "Base.Cuirass_MetalScrap", Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_WorkBoots",
                    Hands = "Base.Gloves_LeatherGlovesBlack", LeftThigh = "Base.ThighScrapMetal_L", RightThigh = "Base.ThighScrapMetal_R",
                    Back = "Base.Bag_Military" } },
            { name = "Choir Hammer", gear = "gunner", sex = "male", hair = "Bald", beard = "Full",
                A = { Hat = "Base.Hat_MetalScrapHelmet", Tshirt = "Base.Tshirt_Metal", Cuirass = "Base.Cuirass_CoatOfPlates",
                    Gorget = "Base.Gorget_Metal", Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_WorkBoots",
                    Hands = "Base.Gloves_MetalScrapArmour", LeftForearm = "Base.Vambrace_FullMetal_Left", RightForearm = "Base.Vambrace_FullMetal_Right",
                    LeftThigh = "Base.ThighMetal_L", RightThigh = "Base.ThighMetal_R", Back = "Base.Bag_ALICEpack" },
                B = { Hat = "Base.Hat_MetalHelmet", Tshirt = "Base.Tshirt_Metal", Cuirass = "Base.Cuirass_Metal", Jacket = "Base.Jacket_Black",
                    Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_WorkBoots", Hands = "Base.Gloves_MetalArmour",
                    LeftGreave = "Base.ShinKneeGuard_L_Metal", RightGreave = "Base.ShinKneeGuard_R_Metal", Back = "Base.Bag_ALICEpack" } },
            { name = "Choir Cantor", gear = "rifle2", sex = "female", hair = "Bun",
                A = { Hat = "Base.Hat_Army", Eyes = "Base.Glasses_OldWeldingGoggles", Mask = "Base.Hat_BalaclavaFull", Tshirt = "Base.Tshirt_Metal",
                    Jacket = "Base.Jacket_Black", Cuirass = "Base.Cuirass_Metal", Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_BlackBoots",
                    Hands = "Base.Gloves_LeatherGlovesBlack", Back = "Base.Bag_Military" },
                B = { Hat = "Base.Hat_MetalHelmet", Tshirt = "Base.Tshirt_Rock", Cuirass = "Base.Cuirass_CoatOfPlates", Gorget = "Base.Gorget_Metal",
                    Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_BlackBoots", Hands = "Base.Gloves_MetalArmour", Back = "Base.Bag_Military" } },
            { name = "Choir Breacher", gear = "shotgun", sex = "male", hair = "Messy", beard = "Chin",
                A = { Hat = "Base.Hat_MetalScrapHelmet", Tshirt = "Base.Tshirt_Rock", Cuirass = "Base.Cuirass_MetalScrap", Jacket = "Base.Jacket_Black",
                    Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_WorkBoots", Hands = "Base.Gloves_MetalScrapArmour",
                    LeftGreave = "Base.GreaveScrap_Left", RightGreave = "Base.GreaveScrap_Right", Back = "Base.Bag_SurvivorBag" },
                B = { Hat = "Base.Hat_Army", Eyes = "Base.Glasses_OldWeldingGoggles", Mask = "Base.Hat_BalaclavaFace", Tshirt = "Base.Tshirt_Rock",
                    Cuirass = "Base.Cuirass_Metal", Gorget = "Base.Gorget_Metal", Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_WorkBoots",
                    Hands = "Base.Gloves_MetalArmour", Back = "Base.Bag_SurvivorBag" } },
            { name = "Choir Gun", gear = "smg", sex = "female", hair = "LongBraids",
                A = { Hat = "Base.Hat_MetalHelmet", Tshirt = "Base.Tshirt_Metal", Jacket = "Base.Jacket_Black", Cuirass = "Base.Cuirass_CoatOfPlates",
                    Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_BlackBoots", Hands = "Base.Gloves_LeatherGlovesBlack",
                    LeftThigh = "Base.ThighScrapMetal_L", RightThigh = "Base.ThighScrapMetal_R", Back = "Base.Bag_ALICEpack" },
                B = { Hat = "Base.Hat_MetalScrapHelmet", Tshirt = "Base.Tshirt_Metal", Cuirass = "Base.Cuirass_MetalScrap", Gorget = "Base.Gorget_Metal",
                    Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_BlackBoots", Hands = "Base.Gloves_MetalScrapArmour",
                    LeftForearm = "Base.VambraceScrap_Left", RightForearm = "Base.VambraceScrap_Right", Back = "Base.Bag_ALICEpack" } },
        },
    },
    remnant = {
        about = "Ragged army remnant turned raider: torn woodland and olive kit, gas masks, scavenged civilian layers, rifles and a gun team",
        presets = {
            { name = "Remnant Sergeant", gear = "rifle2", sex = "male", hair = "CrewCut", beard = "Chops",
                A = { Hat = "Base.Hat_Army", Mask = "Base.Hat_GasMask", Top = "Base.Shirt_Lumberjack_Green", Jacket = "Base.Jacket_ArmyOliveDrab",
                    Vest = "Base.Vest_BulletArmy", Pants = "Base.Trousers_CamoGreen", Shoes = "Base.Shoes_ArmyBoots",
                    Hands = "Base.Gloves_FingerlessLeatherGloves_Brown", Back = "Base.Bag_ALICEpack_Army" },
                B = { Hat = "Base.Hat_Army", Mask = "Base.ShemaghScarfFace_Green", Tshirt = "Base.Tshirt_ArmyGreen", Vest = "Base.Vest_BulletOliveDrab",
                    Pants = "Base.Trousers_OliveDrab", Shoes = "Base.Shoes_ArmyBoots", Hands = "Base.Gloves_LeatherGlovesBrown",
                    LeftGreave = "Base.GreaveBodyArmour_Left_Army", RightGreave = "Base.GreaveBodyArmour_Right_Army", Back = "Base.Bag_ALICEpack_Army" } },
            { name = "Remnant Rifle", gear = "rifle", sex = "female", hair = "Bob",
                A = { Hat = "Base.Hat_Army", Mask = "Base.Hat_BalaclavaFace", Tshirt = "Base.Tshirt_CamoGreen", Jacket = "Base.Jacket_ArmyCamoGreen",
                    Vest = "Base.Vest_BulletArmy", Pants = "Base.Trousers_Denim", Shoes = "Base.Shoes_ArmyBoots",
                    Hands = "Base.Gloves_FingerlessLeatherGloves_Brown", Back = "Base.Bag_ALICEpack_Army" },
                B = { Hat = "Base.Hat_Army", Mask = "Base.Hat_GasMask", Top = "Base.Shirt_OliveDrab", Vest = "Base.Vest_BulletOliveDrab",
                    Pants = "Base.Trousers_CamoGreen", Shoes = "Base.Shoes_WorkBoots", Hands = "Base.Gloves_LeatherGloves",
                    Back = "Base.Bag_ALICEpack_Army" } },
            { name = "Remnant Gun Team", gear = "gunner", sex = "male", hair = "Recede", beard = "BeardOnly",
                A = { Hat = "Base.Hat_Army", Mask = "Base.Hat_GasMask", Tshirt = "Base.Tshirt_OliveDrab", Vest = "Base.Vest_BulletArmy",
                    Pants = "Base.Trousers_CamoGreen", Shoes = "Base.Shoes_ArmyBoots", Hands = "Base.Gloves_LeatherGlovesBrown",
                    LeftForearm = "Base.Vambrace_BodyArmour_Left_Army", RightForearm = "Base.Vambrace_BodyArmour_Right_Army",
                    LeftThigh = "Base.ThighBodyArmour_L_Army", RightThigh = "Base.ThighBodyArmour_R_Army", Back = "Base.Bag_ALICEpack_Army" },
                B = { Hat = "Base.Hat_Army", Mask = "Base.Hat_BalaclavaFull", Top = "Base.Shirt_Lumberjack_Green", Jacket = "Base.Jacket_ArmyOliveDrab",
                    Vest = "Base.Vest_BulletArmy", Pants = "Base.Trousers_OliveDrab", Shoes = "Base.Shoes_ArmyBoots",
                    Hands = "Base.Gloves_FingerlessLeatherGloves_Brown", Back = "Base.Bag_ALICEpack_Army" } },
            { name = "Remnant Marksman", gear = "sniper", sex = "male", hair = "Short", beard = "Moustache",
                A = { Hat = "Base.Hat_Army", Mask = "Base.ShemaghScarfFace_Green", Top = "Base.Shirt_CamoGreen", Vest = "Base.Vest_BulletOliveDrab",
                    Pants = "Base.Trousers_HuntingCamo", Shoes = "Base.Shoes_ArmyBoots", Hands = "Base.Gloves_LeatherGlovesBrown",
                    Back = "Base.Bag_ALICEpack_Army" },
                B = { Hat = "Base.Hat_Army", Mask = "Base.Hat_GasMask", Tshirt = "Base.Tshirt_HuntingCamo", Jacket = "Base.Jacket_ArmyCamoGreen",
                    Vest = "Base.Vest_BulletArmy", Pants = "Base.Trousers_CamoGreen", Shoes = "Base.Shoes_WorkBoots",
                    Hands = "Base.Gloves_FingerlessLeatherGloves_Brown", Back = "Base.Bag_ALICEpack_Army" } },
            { name = "Remnant Breacher", gear = "shotgun", sex = "female", hair = "PonyTailBraids",
                A = { Hat = "Base.Hat_Army", Mask = "Base.Hat_GasMask", Tshirt = "Base.Tshirt_ArmyGreen", Vest = "Base.Vest_BulletArmy",
                    Pants = "Base.Trousers_OliveDrab", Shoes = "Base.Shoes_ArmyBoots", Hands = "Base.Gloves_LeatherGloves",
                    LeftGreave = "Base.GreaveBodyArmour_Left_Army", RightGreave = "Base.GreaveBodyArmour_Right_Army", Back = "Base.Bag_ALICEpack_Army" },
                B = { Hat = "Base.Hat_Army", Mask = "Base.Hat_BalaclavaFace", Top = "Base.Shirt_Lumberjack_Green", Jacket = "Base.Jacket_ArmyCamoGreen",
                    Vest = "Base.Vest_BulletOliveDrab", Pants = "Base.Trousers_Denim", Shoes = "Base.Shoes_ArmyBoots",
                    Hands = "Base.Gloves_LeatherGlovesBrown", Back = "Base.Bag_ALICEpack_Army" } },
        },
    },
    police = {
        about = "Police holdouts gone bad: riot helmets and police vests over torn uniforms, balaclavas, leather, kill on sight",
        presets = {
            { name = "Holdout Breacher", gear = "shotgun", sex = "male", hair = "FlatTop", beard = "Moustache",
                A = { Hat = "Base.Hat_RiotHelmet", Top = "Base.Shirt_PoliceBlue", Vest = "Base.Vest_BulletPolice", Pants = "Base.Trousers_Police",
                    Shoes = "Base.Shoes_BlackBoots", Hands = "Base.Gloves_LeatherGlovesBlack",
                    LeftForearm = "Base.Vambrace_BodyArmour_Left_Police", RightForearm = "Base.Vambrace_BodyArmour_Right_Police",
                    Back = "Base.Bag_NormalHikingBag" },
                B = { Hat = "Base.Hat_CrashHelmet_Police", Mask = "Base.Hat_BalaclavaFace", Top = "Base.Shirt_PoliceBlue", Jacket = "Base.Jacket_Leather",
                    Vest = "Base.Vest_BulletPolice", Pants = "Base.Trousers_Police", Shoes = "Base.Shoes_BlackBoots",
                    Hands = "Base.Gloves_FingerlessLeatherGloves_Black", Back = "Base.Bag_NormalHikingBag" } },
            { name = "Holdout Rifle", gear = "rifle", sex = "female", hair = "Kate",
                A = { Hat = "Base.Hat_CrashHelmet_Police", Mask = "Base.Hat_BalaclavaFull", Tshirt = "Base.Tshirt_PoliceBlue", Jacket = "Base.Jacket_Police",
                    Vest = "Base.Vest_BulletPolice", Pants = "Base.Trousers_Police", Shoes = "Base.Shoes_BlackBoots",
                    Hands = "Base.Gloves_LeatherGlovesBlack", Back = "Base.Bag_NormalHikingBag" },
                B = { Hat = "Base.Hat_RiotHelmet", Top = "Base.Shirt_PoliceBlue", Vest = "Base.Vest_BulletPolice", Pants = "Base.Trousers_Denim",
                    Shoes = "Base.Shoes_BlackBoots", Hands = "Base.Gloves_LeatherGlovesBlack",
                    LeftThigh = "Base.ThighBodyArmour_L_Police", RightThigh = "Base.ThighBodyArmour_R_Police", Back = "Base.Bag_NormalHikingBag" } },
            { name = "Holdout Gun", gear = "smg", sex = "male", hair = "Fresh", beard = "Chin",
                A = { Hat = "Base.Hat_RiotHelmet", Tshirt = "Base.Tshirt_PoliceBlue", Jacket = "Base.Jacket_Leather", Vest = "Base.Vest_BulletPolice",
                    Pants = "Base.Trousers_Police", Shoes = "Base.Shoes_BlackBoots", Hands = "Base.Gloves_LeatherGlovesBlack",
                    Back = "Base.Bag_DuffelBag" },
                B = { Hat = "Base.Hat_CrashHelmet_Police", Mask = "Base.Hat_BandanaMask", Tshirt = "Base.Tshirt_Profession_PoliceBlue",
                    Vest = "Base.Vest_BulletPolice", Pants = "Base.Trousers_Police", Shoes = "Base.Shoes_BlackBoots",
                    Hands = "Base.Gloves_FingerlessLeatherGloves_Black", LeftGreave = "Base.GreaveBodyArmour_Left_Police",
                    RightGreave = "Base.GreaveBodyArmour_Right_Police", Back = "Base.Bag_DuffelBag" } },
            { name = "Holdout Sergeant", gear = "rifle2", sex = "male", hair = "Recede", beard = "Moustache",
                A = { Hat = "Base.Hat_CrashHelmet_Police", Mask = "Base.Hat_GasMask", Top = "Base.Shirt_PoliceBlue", Vest = "Base.Vest_BulletPolice",
                    Pants = "Base.Trousers_Police", Shoes = "Base.Shoes_BlackBoots", Hands = "Base.Gloves_LeatherGlovesBlack",
                    Back = "Base.Bag_NormalHikingBag" },
                B = { Hat = "Base.Hat_RiotHelmet", Top = "Base.Shirt_PoliceBlue", Jacket = "Base.Jacket_Police", Vest = "Base.Vest_BulletPolice",
                    Pants = "Base.Trousers_Police", Shoes = "Base.Shoes_BlackBoots", Hands = "Base.Gloves_LeatherGlovesBlack",
                    Back = "Base.Bag_NormalHikingBag" } },
            { name = "Holdout Marksman", gear = "sniper", sex = "female", hair = "Bun",
                A = { Hat = "Base.Hat_CrashHelmet_Police", Mask = "Base.Hat_BalaclavaFace", Eyes = "Base.Glasses_Shooting", Tshirt = "Base.Tshirt_PoliceBlue",
                    Vest = "Base.Vest_BulletPolice", Pants = "Base.Trousers_Police", Shoes = "Base.Shoes_BlackBoots",
                    Hands = "Base.Gloves_LeatherGlovesBlack", Back = "Base.Bag_NormalHikingBag" },
                B = { Hat = "Base.Hat_RiotHelmet", Tshirt = "Base.Tshirt_Profession_PoliceBlue", Jacket = "Base.Jacket_Leather", Vest = "Base.Vest_BulletPolice",
                    Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_BlackBoots", Hands = "Base.Gloves_LeatherGlovesBlack",
                    Back = "Base.Bag_NormalHikingBag" } },
        },
    },
    mercs = {
        about = "Hired guns in black tactical kit: SWAT suits, balaclavas, shooting glasses, plate carriers, rifles and SMGs, kill on sight",
        presets = {
            { name = "Contractor Marksman", gear = "sniper", sex = "male", hair = "CrewCut", beard = "BeardOnly",
                A = { Hat = "Base.Hat_SWAT", Mask = "Base.Hat_BalaclavaFull", Eyes = "Base.Glasses_Shooting", FullSuit = "Base.Boilersuit_SWAT",
                    Vest = "Base.Vest_BulletSWAT", Shoes = "Base.Shoes_BlackBoots", Hands = "Base.Gloves_LeatherGlovesBlack", Back = "Base.Bag_Military" },
                B = { Hat = "Base.Hat_SWAT", Mask = "Base.Hat_GasMask", Tshirt = "Base.Tshirt_CamoUrban", Jacket = "Base.Jacket_Black",
                    Vest = "Base.Vest_BulletSWAT", Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_BlackBoots",
                    Hands = "Base.Gloves_LeatherGlovesBlack", Back = "Base.Bag_Military" } },
            { name = "Contractor Gun", gear = "smg", sex = "female", hair = "PonyTail",
                A = { Hat = "Base.Hat_SWAT", Mask = "Base.Hat_BalaclavaFace", Eyes = "Base.Glasses_Shooting", FullSuit = "Base.Boilersuit_SWAT",
                    Vest = "Base.Vest_BulletSWAT", Shoes = "Base.Shoes_BlackBoots", Hands = "Base.Gloves_LeatherGlovesBlack",
                    LeftKnee = "Base.Kneepad_Left_Leather", RightKnee = "Base.Kneepad_Right_Leather", Back = "Base.Bag_Military" },
                B = { Hat = "Base.Hat_SPHhelmet", Jacket = "Base.Jacket_Black", Tshirt = "Base.Tshirt_CamoUrban", Vest = "Base.Vest_BulletSWAT",
                    Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_BlackBoots", Hands = "Base.Gloves_LeatherGlovesBlack", Back = "Base.Bag_Military" } },
            { name = "Contractor Rifle", gear = "rifle", sex = "male", hair = "Short", beard = "Chin",
                A = { Hat = "Base.Hat_SWAT", Mask = "Base.Hat_BalaclavaFull", FullSuit = "Base.Boilersuit_SWAT", Vest = "Base.Vest_BulletSWAT",
                    Shoes = "Base.Shoes_BlackBoots", Hands = "Base.Gloves_LeatherGlovesBlack",
                    LeftForearm = "Base.Vambrace_BodyArmour_Left_SWAT", RightForearm = "Base.Vambrace_BodyArmour_Right_SWAT", Back = "Base.Bag_ALICEpack" },
                B = { Hat = "Base.Hat_SWAT", Mask = "Base.Hat_BalaclavaFace", Eyes = "Base.Glasses_Shooting", Tshirt = "Base.Tshirt_CamoUrban",
                    Vest = "Base.Vest_BulletSWAT", Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_BlackBoots",
                    Hands = "Base.Gloves_LeatherGlovesBlack", LeftThigh = "Base.ThighBodyArmour_L_SWAT", RightThigh = "Base.ThighBodyArmour_R_SWAT",
                    Back = "Base.Bag_ALICEpack" } },
            { name = "Contractor Heavy", gear = "gunner", sex = "male", hair = "Bald", beard = "Full",
                A = { Hat = "Base.Hat_SWAT", Mask = "Base.Hat_GasMask", FullSuit = "Base.Boilersuit_SWAT", Vest = "Base.Vest_BulletSWAT",
                    Shoes = "Base.Shoes_BlackBoots", Hands = "Base.Gloves_LeatherGlovesBlack",
                    LeftGreave = "Base.GreaveBodyArmour_Left_SWAT", RightGreave = "Base.GreaveBodyArmour_Right_SWAT",
                    LeftThigh = "Base.ThighBodyArmour_L_SWAT", RightThigh = "Base.ThighBodyArmour_R_SWAT", Back = "Base.Bag_ALICEpack" },
                B = { Hat = "Base.Hat_SPHhelmet", FullSuit = "Base.Boilersuit_SWAT", Vest = "Base.Vest_BulletSWAT", Shoes = "Base.Shoes_BlackBoots",
                    Hands = "Base.Gloves_LeatherGlovesBlack", LeftForearm = "Base.Vambrace_BodyArmour_Left_SWAT",
                    RightForearm = "Base.Vambrace_BodyArmour_Right_SWAT", Back = "Base.Bag_ALICEpack" } },
            { name = "Contractor Lead", gear = "rifle2", sex = "female", hair = "Bob",
                A = { Hat = "Base.Hat_SWAT", Mask = "Base.Hat_BalaclavaFace", Eyes = "Base.Glasses_Aviators", Tshirt = "Base.Tshirt_CamoUrban",
                    Jacket = "Base.Jacket_Black", Vest = "Base.Vest_BulletSWAT", Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_BlackBoots",
                    Hands = "Base.Gloves_LeatherGlovesBlack", Back = "Base.Bag_Military" },
                B = { Hat = "Base.Hat_SWAT", Mask = "Base.Hat_BalaclavaFull", FullSuit = "Base.Boilersuit_SWAT", Vest = "Base.Vest_BulletSWAT",
                    Shoes = "Base.Shoes_BlackBoots", Hands = "Base.Gloves_LeatherGlovesBlack", Back = "Base.Bag_Military" } },
        },
    },
    militia = {
        about = "Ninth Ward street crew: sports helmets and pads, biker leather, green bandanas, hunting rifles and shotguns, kill on sight",
        presets = {
            { name = "Ward Hunter", gear = "sniper", sex = "male", hair = "ShortAfroCurly", beard = "Moustache",
                A = { Hat = "Base.Hat_BaseballHelmet", Mask = "Base.Hat_BandanaMask_Green", Tshirt = "Base.Tshirt_HuntingCamo",
                    Vest = "Base.Vest_CatcherVest_Green", Pants = "Base.Trousers_Denim_Punk", Shoes = "Base.Shoes_WorkBoots",
                    Hands = "Base.Gloves_FingerlessLeatherGloves_Brown", Back = "Base.Bag_BigHikingBag" },
                B = { Hat = "Base.Hat_HockeyHelmet", Mask = "Base.Hat_BandanaMask_Green", Jacket = "Base.Jacket_LeatherWildRacoons", Tshirt = "Base.Tshirt_Rock",
                    Vest = "Base.Vest_BulletCivilian", Pants = "Base.Trousers_HuntingCamo", Shoes = "Base.Shoes_WorkBoots",
                    Hands = "Base.Gloves_LeatherGlovesBrown", Back = "Base.Bag_BigHikingBag" } },
            { name = "Ward Shotgun", gear = "shotgun", sex = "male", hair = "Cornrows", beard = "Chin",
                A = { Hat = "Base.Hat_FootballHelmet", Tshirt = "Base.Tshirt_Rock", Jacket = "Base.Jacket_LeatherBarrelDogs", Vest = "Base.Vest_CatcherVest_Green",
                    Pants = "Base.Trousers_Denim_Punk", Shoes = "Base.Shoes_WorkBoots", Hands = "Base.Gloves_FingerlessLeatherGloves",
                    LeftGreave = "Base.ShinKneeGuardSpike_L_Baseball", RightGreave = "Base.ShinKneeGuardSpike_R_Baseball", Back = "Base.Bag_SurvivorBag" },
                B = { Hat = "Base.Hat_BaseballHelmet", Mask = "Base.Hat_BandanaMask_Green", Tshirt = "Base.Tshirt_Metal", Vest = "Base.Vest_BulletCivilian",
                    Pants = "Base.Trousers_Denim", Shoes = "Base.Shoes_WorkBoots", Hands = "Base.Gloves_LeatherGloves",
                    LeftElbow = "Base.ElbowPad_Left_Leather", RightElbow = "Base.ElbowPad_Right_Leather", Back = "Base.Bag_SurvivorBag" } },
            { name = "Ward Rifle", gear = "rifle", sex = "female", hair = "Braids",
                A = { Hat = "Base.Hat_HockeyHelmet", Mask = "Base.Hat_BandanaMask_Green", Tshirt = "Base.Tshirt_Rock", Jacket = "Base.Jacket_LeatherIronRodent",
                    Vest = "Base.Vest_BulletCivilian", Pants = "Base.Trousers_Denim_Punk", Shoes = "Base.Shoes_WorkBoots",
                    Hands = "Base.Gloves_FingerlessLeatherGloves", Back = "Base.Bag_BigHikingBag" },
                B = { Hat = "Base.Hat_FootballHelmet_White", Tshirt = "Base.Tshirt_Metal", Vest = "Base.Vest_CatcherVest_Green", Pants = "Base.Trousers_Denim",
                    Shoes = "Base.Shoes_WorkBoots", Hands = "Base.Gloves_LeatherGloves", LeftKnee = "Base.Kneepad_Left_Leather",
                    RightKnee = "Base.Kneepad_Right_Leather", Back = "Base.Bag_BigHikingBag" } },
            { name = "Ward Gun", gear = "smg", sex = "male", hair = "TopCurls", beard = "BeardOnly",
                A = { Hat = "Base.Hat_CrashHelmet_Stars", Mask = "Base.Hat_BandanaMask_Green", Tshirt = "Base.Tshirt_Metal", Jacket = "Base.Jacket_LeatherWildRacoons",
                    Vest = "Base.Vest_BulletCivilian", Pants = "Base.Trousers_Denim_Punk", Shoes = "Base.Shoes_WorkBoots",
                    Hands = "Base.Gloves_FingerlessLeatherGloves", Back = "Base.Bag_SurvivorBag" },
                B = { Hat = "Base.Hat_FootballHelmet", Tshirt = "Base.Tshirt_Rock", Vest = "Base.Vest_CatcherVest_Green", Pants = "Base.Trousers_Denim_Punk",
                    Shoes = "Base.Shoes_WorkBoots", Hands = "Base.Gloves_FingerlessLeatherGloves_Brown",
                    LeftGreave = "Base.ShinKneeGuardSpike_L_Baseball", RightGreave = "Base.ShinKneeGuardSpike_R_Baseball", Back = "Base.Bag_SurvivorBag" } },
            { name = "Ward Boss", gear = "gunner", sex = "male", hair = "ShortCurly", beard = "Full",
                A = { Hat = "Base.Hat_FootballHelmet", Tshirt = "Base.Tshirt_Rock", Jacket = "Base.Jacket_LeatherBarrelDogs", Vest = "Base.Vest_BulletCivilian",
                    Pants = "Base.Trousers_Denim", Shoes = "Base.Shoes_WorkBoots", Hands = "Base.Gloves_LeatherGloves",
                    LeftGreave = "Base.ShinKneeGuardSpike_L_Baseball", RightGreave = "Base.ShinKneeGuardSpike_R_Baseball", Back = "Base.Bag_BigHikingBag" },
                B = { Hat = "Base.Hat_CrashHelmet_Stars", Mask = "Base.Hat_BandanaMask_Green", Tshirt = "Base.Tshirt_HuntingCamo",
                    Vest = "Base.Vest_CatcherVest_Green", Pants = "Base.Trousers_HuntingCamo", Shoes = "Base.Shoes_WorkBoots",
                    Hands = "Base.Gloves_FingerlessLeatherGloves_Brown", Back = "Base.Bag_BigHikingBag" } },
        },
    },
}

Looks.gearKits = {
    gunner = { main = "Base.AssaultRifle", mags = true, m60 = true },
}

function Looks.on(name)
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("towerwar_master") ~= true then return false end
    return lab.enabled(name) == true
end

function Looks.active() return Looks.on("towerlook_raiders") end
function Looks.late() return Looks.on("towerwar_lategame") end

function Looks.inSix(key)
    for _, value in ipairs(Looks.settings.six) do
        if value == key then return true end
    end
    return false
end

function Looks.side(key, taken)
    if not Looks.late() or Looks.inSix(key) then return key end
    for _, value in ipairs(Looks.settings.swap[key] or Looks.settings.six) do
        if type(taken) ~= "table" or taken[value] ~= true then
            Looks.metrics.swapped = Looks.metrics.swapped + 1
            return value
        end
    end
    return Looks.settings.six[1]
end

function Looks.sides(keys)
    if type(keys) ~= "table" or not Looks.late() then return keys end
    local taken, out = {}, {}
    for _, key in ipairs(keys) do
        if Looks.inSix(key) then taken[key] = true end
    end
    for _, key in ipairs(keys) do
        local picked = Looks.side(key, taken)
        taken[picked] = true
        out[#out + 1] = picked
    end
    return out
end

function Looks.presets(key)
    local row = Looks.factions[key]
    return row ~= nil and row.presets or nil
end

function Looks.preset(key, index)
    local list = Looks.presets(key)
    return list ~= nil and list[tonumber(index) or 0] or nil
end

function Looks.count(key)
    local list = Looks.presets(key)
    return list ~= nil and #list or 0
end

function Looks.gearKey(key, index)
    if not Looks.active() then return nil end
    local preset = Looks.preset(key, index)
    return preset ~= nil and preset.gear or nil
end

function Looks.kitDef(kitKey)
    if Looks.gearKits[kitKey] ~= nil then return Looks.gearKits[kitKey] end
    return ProjectALife.TowerWarData.gear.kits[kitKey]
end

function Looks.copySet(set)
    local out = {}
    for slot, item in pairs(set) do out[slot] = item end
    return out
end

function Looks.profile(spec, faction, index)
    local preset = Looks.preset(spec.key, index)
    if preset == nil then return nil end
    local data = ProjectALife.TowerWarData
    local s = Looks.settings
    local voices = VOICE[spec.key] or VOICE.militia
    local female = preset.sex == "female"
    local kit = Looks.kitDef(preset.gear) or {}
    local general = {
        faction = faction.id, name = preset.name, female = female, skin = (index % 5) + 1,
        hairStyle = preset.hair or "Short", hairColor = "0.10,0.08,0.06",
        beardStyle = female and "" or (preset.beard or ""), beardColor = "0.10,0.08,0.06",
        healthHP = s.body.hp, strength = s.body.might, endurance = s.body.stamina, awareness = s.body.alertness, aiming = s.body.aim,
        voiceProfile = female and (WOMEN_VOICE[spec.key] or "pal_american_survivor_2") or voices[((index - 1) % #voices) + 1],
        profession = "none", spawnWeight = 1, aimPlayerPercent = data.damage.aim[spec.key],
        supportCaller = false, infiniteAmmo = false,
        dropAmmo = true, magazineDropMax = s.drop.magsMost, magazineDropChance = s.drop.magsOdds,
        dropWeapon = true, dropWeaponChance = s.drop.gunOdds, dropWeaponCondition = 1,
        dropArmorChance = s.drop.armorOdds, armorCondition = 5,
        ammoMode = kit.mags == true and "magazines" or "rounds", primaryMagazines = kit.mags == true and 3 or nil,
        towerLook = true, towerPreset = index,
    }
    local profile = {
        id = data.profileId(spec.key, index), kind = "member", source = "towerwar_looks", line = index,
        shippedProgression = false, general = general,
        clothing = Looks.copySet(preset.A),
        outfitEnabled = { A = true, B = preset.B ~= nil, C = false, D = false, E = false, F = false },
        outfitSeason = { A = "random", B = "random" },
        weapons = { primary = kit.main or s.fallbackGun, secondary = "none", melee = data.gear.melee },
        ammo = { primary = kit.mags == true and 3 or 60, secondary = 0 },
        moduleOverrides = {},
    }
    profile.outfitA = Looks.copySet(preset.A)
    if preset.B ~= nil then profile.outfitB = Looks.copySet(preset.B) end
    if kit.attach ~= nil then profile.weaponAttachments = { [kit.main] = kit.attach } end
    Looks.metrics.built = Looks.metrics.built + 1
    return profile
end

function Looks.crewIds(key, count)
    local ids, list = {}, Looks.presets(key) or {}
    for index, preset in ipairs(list) do
        if Looks.settings.crewGear[preset.gear] == true then ids[#ids + 1] = ProjectALife.TowerWarData.profileId(key, index) end
    end
    if #ids == 0 then return nil end
    local out = {}
    for index = 1, math.max(1, math.min(8, tonumber(count) or #ids)) do out[index] = ids[((index - 1) % #ids) + 1] end
    return out
end

function Looks.rotation(key)
    Looks.turn = Looks.turn or {}
    Looks.turn[key] = (Looks.turn[key] or 0) + 1
    return Looks.turn[key]
end

function Looks.profileIds(key, count)
    local data = ProjectALife.TowerWarData
    local total = Looks.count(key)
    local ids = {}
    if total == 0 then return ids end
    local start = Looks.rotation(key)
    for step = 0, math.min(count, 8) - 1 do
        ids[#ids + 1] = data.profileId(key, ((start + step - 1) % total) + 1)
    end
    return ids
end

function Looks.hash(text)
    local value = 0
    text = tostring(text or "")
    for index = 1, #text do value = (value * 31 + string.byte(text, index)) % 2147483647 end
    return value
end

function Looks.towerActor(profile, actor)
    local data = ProjectALife.TowerWarData
    if type(profile) == "table" and data.isTowerId(profile.id) then return true end
    local memory = type(actor) == "table" and actor.memory or nil
    return type(memory) == "table" and (memory.towerWar ~= nil or memory.fiesta ~= nil)
end

function Looks.firearm(item)
    if type(item) ~= "string" or item == "" or item == "none" then return false end
    local hydrator = ProjectALife.ProfileHydrator
    if hydrator ~= nil and type(hydrator.itemKnown) == "function" then
        local ok, known = pcall(hydrator.itemKnown, item)
        if ok and known == false then return false end
    end
    return true
end

function Looks.armPlan(plan, profile, actor)
    if type(plan) ~= "table" or not Looks.towerActor(profile, actor) then return false end
    local s = Looks.settings
    local changed = false
    if Looks.late() then
        plan.weapons = type(plan.weapons) == "table" and plan.weapons or {}
        plan.ammo = type(plan.ammo) == "table" and plan.ammo or {}
        plan.ammoMode = type(plan.ammoMode) == "table" and plan.ammoMode or {}
        if not Looks.firearm(plan.weapons.primary) then
            plan.weapons.primary = s.fallbackGun
            plan.ammo.primary = s.fallbackMags
            plan.ammoMode.primary = "magazines"
            Looks.metrics.armed = Looks.metrics.armed + 1
            changed = true
        end
        local general = type(profile) == "table" and type(profile.general) == "table" and profile.general or {}
        local preset = general.towerLook == true and Looks.preset(string.match(tostring(profile.id), "^alife_tw_(.-)_%d+$"), general.towerPreset) or nil
        if preset ~= nil and Looks.m60For(preset, plan, actor) then changed = true end
    end
    if Looks.on("towerwar_unlimited_ammo") then
        local hydrator = ProjectALife.ProfileHydrator
        local mode = 1
        if hydrator ~= nil and type(hydrator.worldSetting) == "function" then
            mode = math.floor(tonumber(hydrator.worldSetting("ammoBottomless", "Ammo_Bottomless")) or 1)
        end
        if mode ~= 3 and plan.infiniteAmmo ~= true then
            plan.infiniteAmmo = true
            Looks.metrics.ammo = Looks.metrics.ammo + 1
            changed = true
        end
    end
    return changed
end

function Looks.m60For(preset, plan, actor)
    local kit = Looks.gearKits[preset.gear]
    if kit == nil or kit.m60 ~= true then return false end
    local jugg = ProjectALife.Juggernaut
    if jugg == nil or type(jugg.m60Ready) ~= "function" or type(jugg.settings) ~= "table" or not jugg.m60Ready() then return false end
    local seed = tostring(type(actor) == "table" and actor.uid or plan.actorUid or plan.appearanceSeed or "")
    if Looks.hash(seed .. ":m60") % 100 >= Looks.settings.m60Percent then return false end
    local gun = jugg.settings.m60
    plan.weapons.primary = gun
    plan.ammo.primary = Looks.settings.m60Belts
    plan.ammoMode.primary = "magazines"
    plan.firearmsAuthored = true
    plan.drop = type(plan.drop) == "table" and plan.drop or {}
    plan.drop.weaponConditionBy = type(plan.drop.weaponConditionBy) == "table" and plan.drop.weaponConditionBy or {}
    if type(jugg.m60Rating) == "function" then plan.drop.weaponConditionBy[gun] = jugg.m60Rating() end
    plan.towerM60 = true
    Looks.metrics.m60 = Looks.metrics.m60 + 1
    return true
end

return Looks
