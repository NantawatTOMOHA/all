-- Collapse (TilterWreck) - fitil eylemi (1 Kas, Cord.lua):
--   mode "wall" : tiklanan duvar kenari (square, side) boyunca, oyuncunun tarafina en cok count parca diz
--   mode "line" : oyuncunun karesinden square'e duz cizgi
--   mode "light": square'deki (ya da cevresindeki) en yakin fitil parcasini cakmak / kibritle tutustur
-- cord: dizilecek esya turu (TW.DETCORD / TW.FUSE). Etki complete()'te (MP: sunucu eylemi new()'in parametre
-- adlariyla yeniden kurar - square, mode, side, count, cord eylem alanlarinda).
require "TimedActions/ISBaseTimedAction"
require "TilterWreck/Cord"

TWCordAction = ISBaseTimedAction:derive("TWCordAction")

local TW = TilterWreck
local UNITS_PER_S = 48

function TWCordAction.fireSource(pl)
  local inv = pl:getInventory()
  return (ItemTag and ItemTag.START_FIRE and inv:getFirstTagRecurse(ItemTag.START_FIRE)) or inv:getFirstTypeRecurse("Base.Lighter")
    or inv:getFirstTypeRecurse("Base.Matches")
end

function TWCordAction.plan(pl, mode, square, side, count)
  return TW.cordPlan(mode, square, side, pl:getX(), pl:getY(), count)
end

function TWCordAction:isValid()
  if self.mode == "light" then return TWCordAction.fireSource(self.character) ~= nil end
  return self.character:getInventory():getCountTypeRecurse(self.cord) > 0
end

function TWCordAction:waitToStart()
  self.character:faceLocation(self.square:getX() + 0.5, self.square:getY() + 0.5)
  return self.character:shouldBeTurning()
end

function TWCordAction:update()
  self.character:faceLocation(self.square:getX() + 0.5, self.square:getY() + 0.5)
end

function TWCordAction:start()
  self:setActionAnim("Loot")
  self.character:SetVariable("LootPosition", "Low")
  self:setOverrideHandModels(nil, nil)
  if self.mode == "light" then self.square:playSound("FireplaceLight") end
end

function TWCordAction:stop()
  ISBaseTimedAction.stop(self)
end

function TWCordAction:perform()
  ISBaseTimedAction.perform(self)
end

--- 19 Kas (Workshop Minidoracat): MP sunucusu eylemi istemcinin alanlarindan kurar ve isValid'i calistirmaz ->
--- complete() her alani yeniden denetler: esya turu yalniz fitil / yavas fitil, mod bilinen, kare yakin (ayni kat,
--- REACH kare), safehouse (uye olmayan), sayi sinirli. Sandbox Cords kapali -> eylem hic islemez.
TWCordAction.REACH = 3
TWCordAction.MAX_COUNT = TW.CORD_MAX or 16
function TWCordAction.validFields(pl, sq, mode, cord, count)
  if not pl or not sq then return false end
  if mode ~= "wall" and mode ~= "line" and mode ~= "light" then return false end
  if mode ~= "light" and cord ~= TW.DETCORD and cord ~= TW.FUSE then return false end
  if not TW.sandbox("Cords", true) then return false end
  if math.floor(pl:getZ()) ~= sq:getZ() then return false end
  -- cizgi kipinde hedef oyuncudan uzak olabilir (parca sayisi kadar): menzil = REACH + sayi
  local reach = TWCordAction.REACH + (mode == "line" and TWCordAction.MAX_COUNT or 0)
  if math.abs(pl:getX() - (sq:getX() + 0.5)) > reach or math.abs(pl:getY() - (sq:getY() + 0.5)) > reach then return false end
  if mode ~= "light" and (tonumber(count) == nil or tonumber(count) < 1) then return false end
  if not TW.mayBreak(sq, pl) then return false end
  return true
end

function TWCordAction:complete()
  local pl, sq = self.character, self.square
  if not TWCordAction.validFields(pl, sq, self.mode, self.cord, self.count) then return false end
  self.count = math.min(math.floor(tonumber(self.count) or 1), TWCordAction.MAX_COUNT)
  if self.side ~= "N" and self.side ~= "W" then self.side = nil end
  if self.mode == "light" then
    local c = TW.cordsNear(sq:getX() + 0.5, sq:getY() + 0.5, sq:getZ(), 1.5)[1]
    if c and TWCordAction.fireSource(pl) then TW.igniteCord(c.wo, 300) end
    return true
  end
  local inv = pl:getInventory()
  for _, p in ipairs(TWCordAction.plan(pl, self.mode, sq, self.side, self.count)) do
    local it = inv:getFirstTypeRecurse(self.cord)
    if not it then break end
    -- 19 Kas: hat bir safehouse'a girerse orada durur
    if not TW.mayBreak(p.s, pl) then break end
    local box = it:getContainer()
    box:Remove(it)
    sendRemoveItemFromContainer(box, it)
    p.s:AddWorldInventoryItem(self.cord, p.ox, p.oy, 0, true)
  end
  return true
end

function TWCordAction:getDuration()
  if self.character:isTimedActionInstant() then return 1 end
  if self.mode == "light" then return 60 end
  return math.max(40, math.floor((self.count or 1) * 0.6 * UNITS_PER_S))
end

function TWCordAction:new(character, square, mode, side, count, cord)
  local o = ISBaseTimedAction.new(self, character)
  o.square = square
  o.mode = mode
  o.side = side
  o.count = count
  o.cord = cord
  o.stopOnWalk = true
  o.stopOnRun = true
  o.maxTime = o:getDuration()
  return o
end
