-- Crops under the glass roof. Vanilla's changeHealth only spares an indoor plant in a map room named "greenhouse":
-- KillInsideCrops takes 1 x badMultiplier and withholds the sunny gain of 0.25 / badMultiplier. The cold drain
-- (0.5 x badMultiplier) applies to everything that isn't cold hardy, all year in 42.21: season.lua's updater is
-- commented out, so season.currentTemp stays at -1. This runs after vanilla and gives those three back.
--
-- Vanilla runs this for unloaded plants too, with the indoor state stored on the plant and no greenhouse check, so
-- the roof is remembered per plant position in world ModData.

if isClient() then return end

require "Farming/SFarmingSystem"
require "Farming/SPlantGlobalObject"
require "GlassGreenhouse"

if not (SFarmingSystem and SFarmingSystem.changeHealth and SPlantGlobalObject and SPlantGlobalObject.seed) then
    print("[GlassGreenhouse] SFarmingSystem.changeHealth not found; crops are not protected")
    return
end

local STORE = "GlassGreenhouse_Plants"

local function isUnderRoof(plant, store)
    local key = plant.x .. "," .. plant.y .. "," .. plant.z
    local sq = plant:getSquare()
    -- plant loaded: look and remember; a level with no square above holds no roof. Plant unloaded: the last answer.
    local above = sq and getCell():getGridSquare(sq:getX(), sq:getY(), sq:getZ() + 1)
    if above then
        store[key] = GlassGreenhouse.hasRoof(above) or nil
    elseif sq then
        store[key] = nil
    end
    return store[key] == true, sq
end

local function badMultiplier(plant)
    local bad = 1
    if plant.cursed then bad = bad * 2 end
    if plant.hasWeeds then bad = bad * 2 end
    if plant.naturalLight then bad = bad / plant.naturalLight end
    return bad
end

local function isHouseplant(plant)
    local prop = plant.typeOfSeed and farming_vegetableconf.props[plant.typeOfSeed]
    return prop and prop.isHouseplant
end

-- 42.22 (2026-11-11, crops died under the roof): the game may count a square under our roof as OUTSIDE (exterior).
-- Then vanilla curses the plant in a bad month or in winter (the curse doubles all its damage), takes 3 x bad an hour
-- for the bad month and 1.5 x bad for a houseplant in winter, and the old check (exterior == false only) skipped it.
-- Now a plant under our roof is protected either way: the curse vanilla put on it in this pass is taken back and the
-- season damage it dealt is given back. Rain still waters it, as for any plant the game thinks is outside.
local function wasCursedBefore(system)
    local store = ModData.getOrCreate(STORE)
    local before = {}
    for i = 1, system:getLuaObjectCount() do
        local plant = system:getLuaObjectByIndex(i)
        if plant and plant:isAlive() and plant.state ~= "plow" and isUnderRoof(plant, store) then
            before[plant] = plant.cursed and true or false
        end
    end
    return before
end

local function protect(system, cursedBefore)
    local noInside = getSandboxOptions():getOptionByName("KillInsideCrops"):getValue() == true
    local seasons = getSandboxOptions():getOptionByName("PlantGrowingSeasons"):getValue() == true
    local sunny = getWorld():getWeather() == "sunny"
    local cold = season.currentTemp <= 10
    local winter = getClimateManager():getSeasonName() == "Winter"
    local store = ModData.getOrCreate(STORE) -- per pass: the table is replaced when the world's ModData loads
    for i = 1, system:getLuaObjectCount() do
        local plant = system:getLuaObjectByIndex(i)
        if plant:isAlive() and plant.state ~= "plow" then
            local roofed, sq = isUnderRoof(plant, store)
            if roofed and plant.exterior == false then
                local bad = badMultiplier(plant)
                local spared = sq and GlassGreenhouse.isVanillaGreenhouse(sq)
                if noInside and not spared and not isHouseplant(plant) then
                    plant.health = plant.health + bad
                    if sunny then plant.health = plant.health + 0.25 / bad end
                end
                if cold and not plant:isColdHardy() then
                    plant.health = plant.health + 0.5 * bad
                end
            elseif roofed then
                -- the multiplier vanilla used this pass (with the curse it may just have put on)
                local bad = badMultiplier(plant)
                if seasons and plant:isBadMonth() and not plant:isBadMonthHardy() then
                    plant.health = plant.health + 3 * bad
                end
                if seasons and winter and isHouseplant(plant) then
                    plant.health = plant.health + 1.5 * bad
                end
                if cold and not plant:isColdHardy() then
                    plant.health = plant.health + 0.5 * bad
                end
                local was = cursedBefore and cursedBefore[plant]
                if was == false and plant.cursed then plant.cursed = false end
            end
        end
    end
end

-- Sowing out of season curses the plant wherever it stands. Under the glass the season doesn't matter. Only the curse
-- from this sowing goes: too much fertilizer curses it later, as in vanilla.
-- 0.7.2: growth speed under the glass (sandbox GlassGreenhouse.GrowthSpeed, 0.5..3). Vanilla grows a plant one stage
-- when SFarmingSystem.hoursElapsed reaches plant.nextGrowing, set to "now + hours of this stage" by the stage before.
-- Under the roof the hours left are divided by the speed each time a new stage is set, at least one hour.
local function growthSpeed()
    local opts = SandboxVars.GlassGreenhouse
    local v = opts and tonumber(opts.GrowthSpeed) or 1
    if not v or v ~= v then return 1 end
    return math.max(0.5, math.min(3, v))
end

local function speedUp(plant)
    local speed = growthSpeed()
    if speed == 1 or not plant or not plant.nextGrowing then return end
    local system = SFarmingSystem.instance
    local now = system and system.hoursElapsed
    if not now then return end
    local roofed = isUnderRoof(plant, ModData.getOrCreate(STORE))
    if not roofed then return end
    local left = plant.nextGrowing - now
    if left <= 0 then return end
    plant.nextGrowing = now + math.max(1, math.floor(left / speed + 0.5))
end

local vanillaSeed = SPlantGlobalObject.seed
function SPlantGlobalObject:seed(...)
    local wasCursed = self.cursed
    local result = vanillaSeed(self, ...)
    if self.cursed and not wasCursed then
        local sq = self:getSquare()
        local above = sq and getCell():getGridSquare(sq:getX(), sq:getY(), sq:getZ() + 1)
        if above and GlassGreenhouse.hasRoof(above) then
            self.cursed = false
            self:saveData()
        end
    end
    pcall(speedUp, self)
    pcall(function() self:saveData() end)
    return result
end

local vanillaGrowPlant = SFarmingSystem.growPlant
function SFarmingSystem:growPlant(luaObject, nextGrowing, updateNbOfGrow)
    local before = luaObject and luaObject.nextGrowing
    local result = vanillaGrowPlant(self, luaObject, nextGrowing, updateNbOfGrow)
    -- only when vanilla set a new stage time (a grown plant gets a fresh nextGrowing)
    if luaObject and luaObject.nextGrowing and luaObject.nextGrowing ~= before then
        pcall(speedUp, luaObject)
    end
    return result
end

local vanillaChangeHealth = SFarmingSystem.changeHealth
function SFarmingSystem:changeHealth(...)
    local ok, cursedBefore = pcall(wasCursedBefore, self)
    local result = vanillaChangeHealth(self, ...)
    local done, err = pcall(protect, self, ok and cursedBefore or nil)
    if not done then print("[GlassGreenhouse] crop protection failed: " .. tostring(err)) end
    return result
end
print("[GlassGreenhouse] crop protection installed")
