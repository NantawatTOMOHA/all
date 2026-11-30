ProjectALife = ProjectALife or {}

local Data = {}
ProjectALife.BalancePassData = Data

Data.twins = {
    alife_fire = "alife_vfd",
    alife_guard = "alife_guard_infantry",
    alife_police = "alife_muldraugh_pd",
    alife_kettle = "alife_bledsoe",
    alife_riverside = "alife_refugee_walkers",
}

Data.stance = {
    alife_mp_brigade = "careful",
}

Data.spawn = {
    alife_deserters = { firstDay = 7, lastDay = 60, odds = 0.05 },
}

Data.reconcileSkip = { alife_companions = true }

Data.aimCaps = {
    { before = 7, cap = 5 },
    { before = 30, cap = 7 },
}
Data.aimCapOnly = { hostile = true }
Data.floorExempt = { friendly = true, allied = true }

Data.stageWeights = {
    [0] = { raider = 0.7 },
    [1] = { outlaw = 0.6, raider = 0.7 },
}

Data.lateFloors = {
    { from = 30, aiming = 5, healthHP = 60 },
    { from = 120, aiming = 6, healthHP = 65 },
    { from = 360, aiming = 7, healthHP = 70 },
}
Data.lateSkipClasses = { elite = true }

Data.lateBlocs = { raider = true, crime = true, gang = true, club = true, prison = true }
Data.lateClasses = {
    { from = 30, class = "police" },
    { from = 360, class = "military" },
}

Data.meds = {
    normal = 0.5,
    strong = 0.25,
    strongItems = {
        ["Base.Antibiotics"] = true, ["Base.Pills"] = true, ["Base.PillsBeta"] = true, ["Base.PillsAntiDep"] = true,
        ["Base.PillsSleepingTablets"] = true, ["Base.SutureNeedle"] = true, ["Base.SutureNeedleHolder"] = true,
    },
    normalItems = {
        ["Base.Bandage"] = true, ["Base.AlcoholBandage"] = true, ["Base.Bandaid"] = true, ["Base.AlcoholWipes"] = true,
        ["Base.Disinfectant"] = true, ["Base.Coldpack"] = true, ["Base.Splint"] = true, ["Base.Tweezers"] = true,
        ["Base.PillsVitamins"] = true, ["Base.AlcoholRippedSheets"] = true,
    },
}

Data.rounds = {
    ranges = { pistol = { 2, 8 }, smg = { 3, 10 }, rifle = { 1, 6 }, hunting = { 1, 4 }, shotgun = { 1, 5 }, machinegun = { 2, 6 } },
    byWeapon = {
        ["Base.JS5_SMG"] = "smg",
        ["Base.AssaultRifle"] = "rifle", ["Base.AssaultRifle2"] = "rifle", ["Base.PALServiceRifle"] = "rifle",
        ["Base.L92_Carbine"] = "rifle", ["Base.JS14_Rifle"] = "rifle",
        ["Base.HuntingRifle"] = "hunting", ["Base.VarmintRifle"] = "hunting", ["Base.MSR7T_Rifle"] = "hunting",
        ["Base.L94_Rifle"] = "hunting",
        ["Base.ALifeM60"] = "machinegun",
    },
    byAmmo = {
        ["Base.ShotgunShells"] = "shotgun", ["Base.308Bullets"] = "hunting", ["Base.556Bullets"] = "rifle",
    },
    fallback = "pistol",
    neverMagazines = { ["Base.ALifeM60Belt"] = true },
}

return Data
