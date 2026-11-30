ProjectALife = ProjectALife or {}

local Data = {}
ProjectALife.Js5ZombieData = Data

Data.item = "Base.JS5_SMG"
Data.magazine = "Base.JS5_SMG_Clip"
Data.idPrefix = "alife_js5_police_"
Data.location = "Rifle On Back"
Data.chance = 8
Data.dayFrom = 0
Data.outfits = { "Police", "PoliceState", "PoliceRiot", "Police_SWAT", "Sheriff_Deputy" }
Data.magChance = 35
Data.magRounds = { 4, 12 }

Data.loadouts = {
    noBlocs = { civilian = true, worker = true, family = true, rescue = true },
    eliteCap = 15,
    eliteBlocs = { elite = true },
    eliteFactions = { alife_ksp_srt = true, alife_sf_detachment = true, alife_delta_detachment = true, alife_blackglass = true },
    rifleShare = 0.35,
    rifles = { ["Base.AssaultRifle2"] = true, ["Base.L92_Carbine"] = true },
    rifleBlocs = { law = true, military = true, crime = true, raider = true, gang = true },
    mags = { 2, 3 },
    magazineRounds = 30,
}

return Data
