-- Collapse (TilterWreck) - buldozer (Base.TW_Bulldozer, tools/dozer.js) ve yikim gullesi vinci (Base.TW_WreckingCrane,
-- tools/crane.js) dogal dogma: esnaf (trades), McCoy kerestecilik ve
-- hurdalik arac bolgelerine dusuk sansla eklenir (vanilla tablolar degismez, yalniz yeni giris). Sandbox
-- Collapse > Bulldozers spawn kapaliysa eklenmez. Hata ayiklama modunda vanilla arac yaratici listesinde de vardir.
require "VehicleZoneDefinition"
require "TilterWreck/Core"

local TW = TilterWreck

local ZONES = { trades = 6, mccoy = 8, junkyard = 5 }
-- yikim gullesi vinci (tools/crane.js): daha nadir
local CRANE_ZONES = { trades = 3, mccoy = 3, junkyard = 2 }
-- 28 Eki: ekskavator (tools/excavator.js) ve damperli kamyon (tools/dumptruck.js)
local MACHINE_ZONES = { ["Base.TW_Excavator"] = { trades = 4, mccoy = 5, junkyard = 3 }, ["Base.TW_DumpTruck"] = { trades = 5, mccoy = 6, junkyard = 4 },
  ["Base.TW_WheelLoader"] = { trades = 4, mccoy = 5, junkyard = 3 }, ["Base.TW_MobileCrusher"] = { mccoy = 3, junkyard = 2 },
  ["Base.TW_HighReach"] = { trades = 2, mccoy = 2, junkyard = 1 },
  ["Base.TW_SkidSteer"] = { trades = 6, mccoy = 4, junkyard = 3 },
  ["Base.TW_RubbleSkip"] = { trades = 6, mccoy = 5, junkyard = 5 } }

local function addDozer()
  if TW.sandbox and not TW.sandbox("BulldozerSpawn", true) then return end
  if not VehicleZoneDistribution then return end
  for zone, chance in pairs(ZONES) do
    local z = VehicleZoneDistribution[zone]
    if z and z.vehicles and not z.vehicles["Base.TW_Bulldozer"] then
      z.vehicles["Base.TW_Bulldozer"] = { index = -1, spawnChance = chance }
    end
  end
  for zone, chance in pairs(CRANE_ZONES) do
    local z = VehicleZoneDistribution[zone]
    if z and z.vehicles and not z.vehicles["Base.TW_WreckingCrane"] then
      z.vehicles["Base.TW_WreckingCrane"] = { index = -1, spawnChance = chance }
    end
  end
  for veh, zones in pairs(MACHINE_ZONES) do
    for zone, chance in pairs(zones) do
      local z = VehicleZoneDistribution[zone]
      if z and z.vehicles and not z.vehicles[veh] then z.vehicles[veh] = { index = -1, spawnChance = chance } end
    end
  end
end

-- sandbox degerleri dunya yuklenince okunur: OnInitWorld (sunucu / tek oyunculu; araclar ondan sonra dogar)
TW.addDozer = addDozer
Events.OnInitWorld.Add(addDozer)
