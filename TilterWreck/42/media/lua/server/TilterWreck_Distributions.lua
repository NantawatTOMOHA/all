-- Collapse (TilterWreck) - loot (6 Kas kullanici deneyimi turu): patlayicilar ve ekskavator uclari nadir bulunur. Hepsi
-- zanaatla da yapilir; loot kesfi ve boru bombasi tarifini bilmeyen oyuncuyu destekler. Vanilla tabloya calisma aninda
-- ekleme (ezmez). Sandbox DemolitionLoot: carpan, 0 = kapali.
require "Items/ProceduralDistributions"

local LOOT = {
  ArmyStorageAmmunition = { DemolitionCharge = 0.6, BreachingCharge = 0.6, Detonator = 0.6, DetCord = 1.5, SafetyFuse = 1.5 },
  ArmyHangarTools = { BreachingCharge = 0.3, DetCord = 1, SafetyFuse = 1 },
  ArmyHangarMechanics = { ExcBreaker = 0.2, ExcShear = 0.2, ExcGrapple = 0.2, ExcCrushBucket = 0.2, ExcBucket = 0.2 },
  CrateMechanics = { ExcBreaker = 0.1, ExcShear = 0.1, ExcGrapple = 0.1, ExcCrushBucket = 0.1, ExcBucket = 0.1 },
  ConstructionWorkerTools = { DetCord = 0.5, SafetyFuse = 1, Detonator = 0.1 },
  CrateTools = { DetCord = 0.3, SafetyFuse = 0.5 },
}

local function apply()
  local k = SandboxVars and SandboxVars.TilterWreck and SandboxVars.TilterWreck.DemolitionLoot
  if k == nil then k = 1 end
  if k <= 0 then return end
  -- 10 Kas (istek 14: "yalniz yikim"): makineler kapaliysa (sandbox BulldozerSpawn) ekskavator uclari loot'a girmez
  local o = SandboxVars and SandboxVars.TilterWreck
  local noMachines = o and o.BulldozerSpawn == false
  for name, items in pairs(LOOT) do
    local t = ProceduralDistributions.list[name]
    if t then
      t.items = t.items or {}
      for item, w in pairs(items) do
        if not (noMachines and string.sub(item, 1, 3) == "Exc") then
          table.insert(t.items, "TilterWreck." .. item)
          table.insert(t.items, w * k)
        end
      end
    end
  end
end
Events.OnPreDistributionMerge.Add(apply)
