ProjectALife = ProjectALife or {}

local Data = {}
ProjectALife.Factions3Data = Data

Data.js5 = {
    item = "Base.JS5_SMG",
    fallback = "Base.Pistol",
    options = { "Weapons_Js5Enabled" },
    cap = 60,
    replace = {
        ["Base.Pistol"] = true, ["Base.Pistol2"] = true, ["Base.Pistol3"] = true,
        ["Base.Revolver"] = true, ["Base.Revolver_Short"] = true, ["Base.Revolver_Long"] = true,
        ["Base.Shotgun"] = true, ["Base.ShotgunSawnoff"] = true, ["Base.DoubleBarrelShotgun"] = true,
    },
    bloc = {
        law = 6, military = 8, elite = 30, crime = 10, raider = 18, gang = 10, club = 7,
        prison = 3, federation = 6, worker = 1, civilian = 1, family = 0, rescue = 0,
    },
    role = { Leader = 1.6, Scout = 1.8, Guard = 1.0, Raider = 1.3, Medic = 0, Civilian = 0.6 },
    tag = {
        tactical = 3, mercenary = 3, courier = 2.5, runner = 2.5, scout = 1.8, captain = 1.5,
        gunner = 1.5, rifleman = 1.2, marksman = 0, medic = 0, hunter = 0.3,
    },
    faction = {
        alife_ksp_srt = 45, alife_sf_detachment = 40, alife_delta_detachment = 50, alife_blackglass = 35,
        alife_iron_orchard = 20, alife_mp_brigade = 12, alife_deserters = 18, alife_road_militia = 10,
        alife_redline_reavers = 25, alife_night_shift = 25, alife_the_tithe = 22, alife_convoy_predators = 25,
        alife_false_checkpoint = 22, alife_tollmen = 20, alife_bone_raiders = 22, alife_dixie_road = 18,
        alife_napier_collectors = 18, alife_knob_stalkers = 18, alife_lone_courier = 12,
        alife_police = 8, alife_guard = 10, alife_cordon = 8,
    },
    skipFactions = { alife_fire = true, alife_county_ems = true, alife_hospital = true, alife_red_cross = true },
}

Data.encounters = {
    scale = { interval = 1.33, chance = 1.2, zoneBudget = 1.35, crowdBonus = 1 },
    weights = {
        patrol = 1.25, town_patrol = 1.4, scavenger_crew = 1.3, broken_car = 1.4, blockade = 1.15,
        poi_defenders = 1.1, highway_ambush = 1.2, traveler = 1.5, fishing_party = 1.5, hunting_party = 1.5,
        foraging_party = 1.5, firewood_camp = 1.5, camp_builders = 1.5, scavenging_trip = 1.4, water_run = 1.5,
    },
    never = {
        outpost = true, raid = true, fullscale_raid = true, assassination = true, safehouse_visit = true,
        heli_drop = true, heli2_drop = true, car_crash = true,
    },
    blocFallback = {
        alife_kettle = "gang", alife_guard = "military", alife_cordon = "military", alife_police = "law",
        alife_fire = "rescue", alife_riverside = "civilian",
    },
    blocAdd = {
        law = "patrol|town_patrol|blockade|broken_car|poi_defenders|scavenger_crew@14",
        military = "patrol|blockade|broken_car|poi_defenders|roamer@10|scavenger_crew@14",
        elite = "patrol|poi_defenders|blockade",
        rescue = "roamer|broken_car|scavenger_crew@7|poi_defenders",
        family = "roamer|scavenger_crew|broken_car|patrol@21",
        worker = "roamer|scavenger_crew|broken_car|blockade@14|patrol@21",
        civilian = "roamer|broken_car|scavenger_crew@3",
        crime = "roamer|scavenger_crew|highway_ambush@14|blockade@10|broken_car|patrol@14",
        raider = "roamer|scavenger_crew|highway_ambush@14|blockade@14|broken_car|patrol@21",
        gang = "roamer|scavenger_crew|broken_car|town_patrol@10|highway_ambush@21",
        club = "roamer|scavenger_crew|highway_ambush@14|broken_car|patrol@14",
        prison = "roamer@7|scavenger_crew@7|broken_car|patrol@14",
        federation = "patrol|roamer|scavenger_crew|blockade|broken_car|poi_defenders|town_patrol",
    },
    factionAdd = {
        alife_cordon = "patrol|poi_defenders",
        alife_prison_peaceful = "poi_defenders|patrol@14|roamer@14",
    },
    lastDay = {
        alife_lone_commuter = 30, alife_office_workers = 30, alife_lost_tourist = 30, alife_lost_teen = 30,
        alife_stuck_trucker = 30, alife_traveller_pair = 45, alife_refugee_walkers = 60,
        alife_lone_hitchhiker = 60, alife_lone_student = 60, alife_prison_escape_pair = 45,
        alife_lockup_escapees = 45, alife_roadside_pickers = 60, alife_transit_strike = 60,
        alife_telephone_crew = 14, alife_highway_maintenance = 21, alife_waterworks = 21, alife_sanitation = 21,
    },
}

Data.looks = {
    skipBlocs = { law = true, military = true, elite = true, rescue = true },
    skipFactions = { alife_fire = true },
    seasons = { spring = true, autumn = true, winter = true },
    blocked = {
        "FullSuit", "Mask", "Cuirass", "Gorget", "Neck", "Necklace", "Scarf", "Apron",
    },
    scarves = {
        "Base.Scarf_StripeBlackWhite", "Base.Scarf_StripeBlueWhite", "Base.Scarf_StripeRedWhite", "Base.Scarf_White",
    },
    scarfOdds = {
        raider = 2, gang = 2, club = 2, crime = 2, prison = 1, federation = 2,
        family = 1, worker = 1, civilian = 1,
    },
    necklace = {
        raider = "Base.Necklace_DogTag", prison = "Base.Necklace_DogTag", family = "Base.Necklace_Crucifix",
        federation = "Base.Necklace_Crucifix",
    },
    necklaceOdds = { raider = 1, prison = 1, family = 1, federation = 1 },
    memberShare = 75,
}
