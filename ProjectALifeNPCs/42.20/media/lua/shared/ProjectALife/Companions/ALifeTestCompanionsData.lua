ProjectALife = ProjectALife or {}

local Data = {}
ProjectALife.TestCompanionsData = Data

Data.factionId = "alife_test_companions"
Data.profilePrefix = "alife_test_comp_"
Data.source = "alife_companion_arianne"
Data.category = "TEST COMPANIONS"
Data.factionName = "TEST COMPANIONS"
Data.about = "Four recruitable test companions: rifleman, medic, scavenger, overwatch. Friendly, never natural. Spawn them by hand, then use Come with me."
Data.contactReach = 7
Data.contactGapMs = 600000
Data.contactTickMs = 1500
Data.hireLevel = 1
Data.seasons = { A = "spring", B = "summer", C = "autumn", D = "winter" }

Data.likes = { helped_stranger = 3, gave_food = 4, gave_water = 3, bandaged = 4, shared_ammo = 2, careful = 1, played_music = 3 }
Data.dislikes = { killed_surrendered = -10, killed_neutral = -4, robbed_friendly = -6, left_behind = -5, shot_near = -1,
    hit_her = -8, ignored_talk = -2 }

Data.order = { "rifleman", "medic", "scavenger", "overwatch" }

Data.members = {
    rifleman = {
        name = "Garrett Hale", female = false, skin = 0, hair = "Short", hairTint = "0.15,0.12,0.09", beard = "",
        role = "Guard", voice = "pal_american_survivor_1", hp = 70, might = 7, stamina = 7, alertness = 6, aiming = 6,
        weapons = { primary = "Base.AssaultRifle", secondary = "Base.Pistol", melee = "Base.Crowbar" },
        kit = { ammoMode = "magazines", mainMags = 4, sideMags = 2, mainRounds = 30, sideRounds = 15 },
        habits = { gunner = "on", doorstack = "on", cqbsweep = "on", flanking = "on", cover = "on", careful = "off" },
        skills = { melee = 2, aiming = 6, firstAid = 1, cooking = 1, carpentry = 0, mechanics = 1, music = 0, stealth = 2, foraging = 1 },
        clothing = { Top = "Base.Shirt_Denim", Jacket = "Base.Jacket_Black", Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_BlackBoots", Belt = "Base.Belt2" },
        outfits = {
            A = { Tshirt = "Base.Tshirt_WhiteLongSleeve", Jacket = "Base.Jacket_NavyBlue", Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_BlackBoots" },
            B = { Tshirt = "Base.Tshirt_DefaultTEXTURE", Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_BlackBoots", Hat = "Base.Hat_BaseballCap" },
            C = { Top = "Base.Shirt_Denim", Jacket = "Base.Jacket_LeatherBrown", Hat = "Base.Hat_Beany", Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_BlackBoots", Belt = "Base.Belt2" },
            D = { Sweater = "Base.Jumper_RoundNeck", Jacket = "Base.Jacket_SheepSkin", Hat = "Base.Hat_WinterHat", Scarf = "Base.Scarf_StripeBlackWhite",
                Hands = "Base.Gloves_LeatherGlovesBlack", Pants = "Base.Trousers_Black", Shoes = "Base.Shoes_BlackBoots" },
        },
        lines = {
            meet = {
                "Easy there, I'm on your side",
                "Rifle's loaded and I'm bored, say the word",
                "You look like someone who needs a second gun",
                "Name's Garrett, I clear rooms, you point at the door",
                "Don't stand in my line of fire and we'll get along",
            },
            join = { "Lead the way, I've got your back", "Fine by me, I was going nowhere anyway" },
            refuse = { "Not right now, give me a minute", "Can't, I'm tied up with something" },
        },
    },
    medic = {
        name = "Ingrid Solis", female = true, skin = 0, hair = "Bob", hairTint = "0.55,0.35,0.20", beard = "",
        role = "Civilian", voice = "pal_american_survivor_2", hp = 55, might = 4, stamina = 6, alertness = 7, aiming = 3,
        weapons = { primary = "none", secondary = "Base.Pistol", melee = "none" },
        kit = { ammoMode = "magazines", mainMags = 0, sideMags = 2, mainRounds = 0, sideRounds = 15 },
        habits = { medic = "on", healing = "on", careful = "on", cover = "on", gunner = "off", doorstack = "off", cqbsweep = "off" },
        skills = { melee = 1, aiming = 2, firstAid = 8, cooking = 3, carpentry = 0, mechanics = 0, music = 1, stealth = 3, foraging = 4 },
        clothing = { Top = "Base.Tshirt_WhiteLongSleeve", Jacket = "Base.Jacket_Padded", Pants = "Base.Trousers_Denim", Shoes = "Base.Shoes_WorkBoots" },
        outfits = {
            A = { Tshirt = "Base.Tshirt_WhiteLongSleeve", Jacket = "Base.Jacket_NavyBlue", Pants = "Base.Trousers_Denim", Shoes = "Base.Shoes_WorkBoots" },
            B = { Tshirt = "Base.Tshirt_Sport", Pants = "Base.Trousers_Denim", Shoes = "Base.Shoes_WorkBoots" },
            C = { Top = "Base.Shirt_Denim", Jacket = "Base.Jacket_Black", Hat = "Base.Hat_Beany", Pants = "Base.Trousers_Denim", Shoes = "Base.Shoes_WorkBoots" },
            D = { Sweater = "Base.Jumper_PoloNeck", Jacket = "Base.Jacket_Padded", Hat = "Base.Hat_WinterHat", Scarf = "Base.Scarf_StripeBlueWhite",
                Hands = "Base.Gloves_LeatherGlovesBrown", Pants = "Base.Trousers_Denim", Shoes = "Base.Shoes_WorkBoots" },
        },
        lines = {
            meet = {
                "You're bleeding, or you will be, let me look at you",
                "I've got bandages and not enough people to use them on",
                "Hurt yourself yet today? Give it time",
                "If you're heading out there, take a medic with you",
            },
            join = { "Okay, I'm in, try not to get shot", "Stay close and I'll keep you in one piece" },
            refuse = { "Not now, I've got someone to look after", "Ask me again when it's quiet" },
        },
    },
    scavenger = {
        name = "Wes Calder", female = false, skin = 0, hair = "Short", hairTint = "0.45,0.30,0.15", beard = "",
        role = "Civilian", voice = "pal_american_survivor_3", hp = 75, might = 7, stamina = 8, alertness = 5, aiming = 2,
        weapons = { primary = "none", secondary = "none", melee = "Base.Axe" },
        kit = { ammoMode = "rounds", mainMags = 0, sideMags = 0, mainRounds = 0, sideRounds = 0 },
        habits = { scavenge = "on", search = "on", investigate = "on", meleeFootwork = "on", gunner = "off", doorstack = "off", cqbsweep = "off" },
        skills = { melee = 6, aiming = 1, firstAid = 2, cooking = 2, carpentry = 4, mechanics = 5, music = 0, stealth = 4, foraging = 6 },
        clothing = { Top = "Base.Shirt_Lumberjack_Green", Jacket = "Base.Jacket_LeatherBrown", Pants = "Base.Trousers_OliveDrab", Shoes = "Base.Shoes_HikingBoots" },
        outfits = {
            A = { Tshirt = "Base.Tshirt_WhiteLongSleeve", Jacket = "Base.Jacket_LeatherBrown", Pants = "Base.Trousers_OliveDrab", Shoes = "Base.Shoes_HikingBoots" },
            B = { Tshirt = "Base.Tshirt_DefaultTEXTURE", Pants = "Base.Trousers_OliveDrab", Shoes = "Base.Shoes_HikingBoots", Hat = "Base.Hat_BaseballCapGreen" },
            C = { Top = "Base.Shirt_Workman", Jacket = "Base.Jacket_LeatherBrown", Hat = "Base.Hat_Beany", Pants = "Base.Trousers_OliveDrab", Shoes = "Base.Shoes_HikingBoots" },
            D = { Sweater = "Base.Jumper_RoundNeck", Jacket = "Base.Jacket_Padded_HuntingCamo", Hat = "Base.Hat_WinterHat", Scarf = "Base.Scarf_StripeBlackWhite",
                Hands = "Base.Gloves_LeatherGlovesBlack", Pants = "Base.Trousers_Padded_HuntingCamo", Shoes = "Base.Shoes_HikingBoots" },
        },
        lines = {
            meet = {
                "Hey, you heading anywhere with a decent loot run?",
                "I can carry more than I look like I can",
                "Houses full of stuff out there and nobody to take it",
                "Axe in one hand, backpack in the other, I'm your guy",
            },
            join = { "Sure, I'll haul whatever you find", "Let's go raid some cupboards" },
            refuse = { "Can't leave yet, I just found a stash", "Nah, not today" },
        },
    },
    overwatch = {
        name = "Mara Quist", female = true, skin = 0, hair = "BobCurly", hairTint = "0.08,0.07,0.07", beard = "",
        role = "Guard", voice = "pal_american_survivor_2", hp = 55, might = 5, stamina = 6, alertness = 9, aiming = 9,
        weapons = { primary = "Base.HuntingRifle", secondary = "Base.Pistol", melee = "Base.Crowbar" },
        fittings = { ["Base.HuntingRifle"] = "Base.x4Scope" },
        kit = { ammoMode = "magazines", mainMags = 3, sideMags = 1, mainRounds = 28, sideRounds = 15 },
        habits = { sniper = "on", stance = "on", nightHold = "on", careful = "on", cover = "on", strafe = "off", doorstack = "off", cqbsweep = "off" },
        skills = { melee = 1, aiming = 9, firstAid = 2, cooking = 1, carpentry = 0, mechanics = 1, music = 0, stealth = 7, foraging = 3 },
        clothing = { Top = "Base.Shirt_Lumberjack_Green", Jacket = "Base.Jacket_Padded_HuntingCamo", Pants = "Base.Trousers_Padded_HuntingCamo", Shoes = "Base.Shoes_HikingBoots", Hat = "Base.Hat_BonnieHat" },
        outfits = {
            A = { Tshirt = "Base.Tshirt_WhiteLongSleeve", Jacket = "Base.Jacket_NavyBlue", Pants = "Base.Trousers_OliveDrab", Shoes = "Base.Shoes_ArmyBoots", Hat = "Base.Hat_BonnieHat_OliveDrab" },
            B = { Tshirt = "Base.Tshirt_DefaultTEXTURE", Pants = "Base.Trousers_OliveDrab", Shoes = "Base.Shoes_ArmyBoots", Hat = "Base.Hat_BonnieHat_OliveDrab" },
            C = { Top = "Base.Shirt_Lumberjack_Green", Jacket = "Base.Jacket_Black", Pants = "Base.Trousers_OliveDrab", Shoes = "Base.Shoes_ArmyBoots", Hat = "Base.Hat_BonnieHat" },
            D = { Sweater = "Base.Jumper_PoloNeck", Jacket = "Base.Jacket_Padded_HuntingCamo", Hat = "Base.Hat_WinterHat", Scarf = "Base.Scarf_StripeBlueWhite",
                Hands = "Base.Gloves_LeatherGlovesBlack", Pants = "Base.Trousers_Padded_HuntingCamo", Shoes = "Base.Shoes_ArmyBoots" },
        },
        lines = {
            meet = {
                "Keep it quiet, I'm watching the road",
                "I see everything from up here, you included",
                "Give me a spot with a good view and I'll cover you",
                "Talk low, sound carries",
            },
            join = { "Alright, I'll watch your back from wherever you put me", "Point me at a high spot and go" },
            refuse = { "Not yet, I'm still on watch", "Ask later, I don't leave a post for nothing" },
        },
    },
}

return Data
