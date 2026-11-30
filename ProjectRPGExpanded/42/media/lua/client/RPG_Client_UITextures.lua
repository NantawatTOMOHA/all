-------------------------------------------------
-- RPG_Client_UITextures.lua
-- Client UI texture loader for RPGSkillTree
-- ID == filename (RPG_<ID>.png)
-------------------------------------------------
local T = {}

function T.Load(o)
    if not o then return end

    local basePath = "media/ui/RPGSkillTree/"

    -- v17: Ammo Collector branch icons
    o.texAmmoCollector = getTexture(basePath .. "RPG_AmmoCollector.png")
    o.texAmmo9mm = getTexture(basePath .. "RPG_Ammo9mm.png")
    o.texAmmo38 = getTexture(basePath .. "RPG_Ammo38.png")
    o.texAmmo45 = getTexture(basePath .. "RPG_Ammo45.png")
    o.texAmmo357 = getTexture(basePath .. "RPG_Ammo357.png")
    o.texAmmo44 = getTexture(basePath .. "RPG_Ammo44.png")
    o.texAmmo12g = getTexture(basePath .. "RPG_Ammo12g.png")
    o.texAmmo3030 = getTexture(basePath .. "RPG_Ammo3030.png")
    o.texAmmo308 = getTexture(basePath .. "RPG_Ammo308.png")
    o.texAmmo556 = getTexture(basePath .. "RPG_Ammo556.png")

    -- 🔹 Start
    o.startNodeTex = getTexture(basePath .. "RPG_Start.png")

    -------------------------------------------------
    -- 🔹 Survival / Needs
    -------------------------------------------------
    o.texHunger         = getTexture(basePath .. "RPG_Hunger.png")
    o.texThirst         = getTexture(basePath .. "RPG_Thirst.png")
    o.texStress         = getTexture(basePath .. "RPG_Stress.png")
    o.texBoredom        = getTexture(basePath .. "RPG_Boredom.png")
    o.texUnhappy        = getTexture(basePath .. "RPG_Unhappy.png")
    o.texFoodSickness   = getTexture(basePath .. "RPG_FoodSickness.png")
    o.texPanic          = getTexture(basePath .. "RPG_Panic.png")

    -------------------------------------------------
    -- 🔹 Health / Body
    -------------------------------------------------
    o.texHealth         = getTexture(basePath .. "RPG_Health.png")
    o.texHealthRegen    = getTexture(basePath .. "RPG_HealthRegen.png")
    o.texFitness        = getTexture(basePath .. "RPG_Fitness.png")
    o.texWet            = getTexture(basePath .. "RPG_Wet.png")
    o.texPain           = getTexture(basePath .. "RPG_Pain.png")
    o.texStaPain        = getTexture(basePath .. "RPG_StaPain.png")

    -------------------------------------------------
    -- 🔹 Stamina
    -------------------------------------------------
    o.texStaminaRegen   = getTexture(basePath .. "RPG_StaminaRegen.png")
    o.texStamina        = getTexture(basePath .. "RPG_Stamina.png")
    o.texEnduranceKeystone = getTexture(basePath .. "RPG_EnduranceKeystone.png")
    o.texEnduranceChance   = getTexture(basePath .. "RPG_EnduranceChance.png")
    o.texDimensionalVault = getTexture(basePath .. "RPG_DimensionalVault.png")
    o.texItemFind = getTexture(basePath .. "RPG_ItemFind.png")
    o.texVaultCount = getTexture(basePath .. "RPG_VaultCount.png")
    o.texVaultWeight = getTexture(basePath .. "RPG_VaultWeight.png")
    o.texVaultTabs = getTexture(basePath .. "RPG_VaultTabs.png")

    -------------------------------------------------
    -- 🔹 Movement / Combat
    -------------------------------------------------
    o.texRunning        = getTexture(basePath .. "RPG_Running.png")
    o.texNimble         = getTexture(basePath .. "RPG_Nimble.png")
    o.texStrength       = getTexture(basePath .. "RPG_Strength.png")

    -------------------------------------------------
    -- 🔹 Weight
    -------------------------------------------------
    o.texWeight         = getTexture(basePath .. "RPG_Weight.png")

    -------------------------------------------------
    -- 🔹 XP
    -------------------------------------------------
    o.texXPgain         = getTexture(basePath .. "RPG_XPgain.png")
    o.texXPVer2         = getTexture(basePath .. "RPG_XPVer2.png")
    o.texXPMixed        = getTexture(basePath .. "RPG_XPMixed.png")
    o.texXPWeight       = getTexture(basePath .. "RPG_XPWeight.png")
	o.texGeneEditing    = getTexture(basePath .. "RPG_GeneEditing.png")

    -------------------------------------------------
    -- 🔹 Specials
    -------------------------------------------------
    o.texGravityAdaptation = getTexture(basePath .. "RPG_GravityAdaptation.png")
	o.texAccumulatedPower = getTexture(basePath .. "RPG_AccumulatedPower.png")
    o.texCrowbarMastery   = getTexture(basePath .. "RPG_CrowbarMastery.png")
    o.texPickaxeMastery   = getTexture(basePath .. "RPG_PickaxeMastery.png")
    o.texSwordMastery     = getTexture(basePath .. "RPG_SwordMastery.png")
	
	o.texBloodCollector = getTexture(basePath .. "RPG_BloodCollector.png")
    o.texSoulCollector   = getTexture(basePath .. "RPG_SoulCollector.png")
    o.texSacrificeCollector   = getTexture(basePath .. "RPG_SacrificeCollector.png")
    o.texMemoryStone     = getTexture(basePath .. "RPG_MemoryStone.png")
end

return T
