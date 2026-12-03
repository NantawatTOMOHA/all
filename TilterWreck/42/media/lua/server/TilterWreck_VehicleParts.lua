-- Collapse (TilterWreck) - is makinesi parcalari (10 Kas, Workshop DANKE: "farlarin bir kismi calisiyor, bir kismi
-- calismiyor"). Vanilla Vehicles.Create.Headlight lambayi rastgele durumda (bazen kirik) dogurur; makinelerin far / stop
-- cami parlamasi tek lambaya bagli (tools/machinekit.js lampTextures: on camlar HeadlightRight, arka HeadlightRearRight),
-- kirik dogan lamba "bazi farlar yanmiyor" gibi gorunuyordu. Makine dogarken dort lamba saglam dogar (sonradan kirilan
-- vanilla gibi ampulle onarilir). Yalniz yeni dogan araclar; tek oyunculu + sunucu (MP istemcisi bu klasoru calistirmaz).
if isClient() then return end
require "Vehicles/Vehicles"
require "TilterWreck/Machines"

local TW = TilterWreck

if Vehicles and Vehicles.Create and Vehicles.Create.Headlight and not Vehicles.twHeadlightWrapped then
  Vehicles.twHeadlightWrapped = true
  local orig = Vehicles.Create.Headlight
  Vehicles.Create.Headlight = function(vehicle, part, ...)
    local r = orig(vehicle, part, ...)
    if part and TW.Machines and TW.Machines.kind(vehicle) then
      part:setCondition(100)
      local it = part:getInventoryItem()
      if it then it:setCondition(it:getConditionMax()) end
    end
    return r
  end
end

-- 10 Kas (kullanici: "anahtar yoksa is makinesi binilemeyen kocaman bir kutu"): makinelerin kapisina vanilla cam parcasi
-- eklendi (template = Window/part/WindowFrontLeft; kamyonda sag da). Vanilla akis: kilitli kapinin cami kirilir
-- (ISVehiclePartMenu.onSmashWindow) -> BaseVehicle.canUnlockDoor kapinin cocuk camina bakar (kirik / acik / eksik ise
-- kilit acilir - javap) -> iceri binilir -> vanilla duz kontak (Elektrik 1 + Mekanik 2 ya da Hirsiz). Cam gorsel olarak
-- cizilmez. Eski kayittaki makinede yeni parca esyasiz olusur (VehicleParts.setScript create lua'sini calistirmaz);
-- esyasiz cam "eksik" sayilir ve kapi kirmadan acilirdi - burada bir kez vanilla gibi cam esyasi takilir.
local WINDOWS = { "WindowFrontLeft", "WindowFrontRight" }
local fillT = 0
local function fillWindows()
  local now = getTimestampMs()
  if now < fillT then return end
  fillT = now + 10000
  if not TW.eachVehicle or not VehicleUtils or not VehicleUtils.createPartInventoryItem then return end
  TW.eachVehicle(function(veh)
    if TW.Machines.kind(veh) then
      for _, id in ipairs(WINDOWS) do
        local part = veh:getPartById(id)
        if part and not part:getInventoryItem() and not part:getModData().twWin then
          part:getModData().twWin = true
          VehicleUtils.createPartInventoryItem(part)
          if isServer() and part:getInventoryItem() then veh:transmitPartItem(part) end
        end
      end
    end
  end)
end
TW.fillMachineWindows = fillWindows
Events.OnTick.Add(fillWindows)

-- yeni doguda vanilla Create.Window calisir; isaret konur ki sonradan sokulen cam yeniden takilmasin
if Vehicles and Vehicles.Create and Vehicles.Create.Window and not Vehicles.twWindowWrapped then
  Vehicles.twWindowWrapped = true
  local origW = Vehicles.Create.Window
  Vehicles.Create.Window = function(vehicle, part, ...)
    local r = origW(vehicle, part, ...)
    if part and TW.Machines and TW.Machines.kind(vehicle) then part:getModData().twWin = true end
    return r
  end
end
