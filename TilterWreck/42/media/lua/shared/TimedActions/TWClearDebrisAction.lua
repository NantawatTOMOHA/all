-- Collapse (TilterWreck) - "Clear debris": karedeki duvar / zemin / mobilya parcalarini topla; parca basina yari yariya
-- vanilla malzeme (tugla -> Stone, ahsap -> Unusable Wood, alci -> Concrete Powder, metal -> Scrap Metal, cam -> Broken Glass)
-- kare ortasina yigilir. MP (30 Eki): sunucu complete() ile yigini kaldirir, istemci perform()'da yerel parcalarini.
-- Yapi vanilla ISPickupBrokenGlass ile ayni (ISBaseTimedAction, etki complete()'te).
-- 27 Eki: karedeki 2B moloz yigini (Rubble.lua) da toplanir; malzeme basina hacimle orantili (0.03 m3 basina bir,
-- en cok 6) vanilla malzeme.
require "TimedActions/ISBaseTimedAction"

TWClearDebrisAction = ISBaseTimedAction:derive("TWClearDebrisAction")

-- 30 Eki: esya TilterWreck.salvage(mat) (Rubble.lua) - kereste, civi, tugla, donati, sac sansla
local function salvage(mat) return TilterWreck.salvage(type(mat) == "string" and mat or "plaster") end

function TWClearDebrisAction.isDebris(it)
  if not it or it:getModule() ~= "TilterWreck" then return false end
  local t = it:getType()
  return string.find(t, "TWF_", 1, true) == 1 or string.find(t, "TWG_", 1, true) == 1 or string.find(t, "TWC_", 1, true) == 1
end

--- karedeki parca dunya nesneleri
function TWClearDebrisAction.debrisOn(sq)
  local out = {}
  if not sq then return out end
  local wobs = sq:getWorldObjects()
  for i = 0, wobs:size() - 1 do
    local wo = wobs:get(i)
    if TWClearDebrisAction.isDebris(wo:getItem()) then out[#out + 1] = wo end
  end
  return out
end

--- karedeki moloz yigini (yoksa nil)
function TWClearDebrisAction.rubbleOn(sq)
  local RB = TilterWreck and TilterWreck.Rubble
  return RB and sq and RB.find(sq) or nil
end

--- temizlenecek miktar (parca sayisi + yigin hacmi birimi): menu sayisi ve sure
function TWClearDebrisAction.amountOn(sq)
  local n = #TWClearDebrisAction.debrisOn(sq)
  local o = TWClearDebrisAction.rubbleOn(sq)
  local st = o and o:getModData().twRubble
  if o then
    local v = 0
    for _, x in pairs(type(st) == "table" and st.v or {}) do v = v + x end
    n = n + math.max(1, math.floor(v / 0.03 + 0.5))
  end
  return n
end

function TWClearDebrisAction:isValid()
  return TWClearDebrisAction.amountOn(self.square) > 0
end

function TWClearDebrisAction:waitToStart()
  self.character:faceLocation(self.square:getX() + 0.5, self.square:getY() + 0.5)
  return self.character:shouldBeTurning()
end

function TWClearDebrisAction:update()
  self.character:faceLocation(self.square:getX() + 0.5, self.square:getY() + 0.5)
end

function TWClearDebrisAction:start()
  self:setActionAnim("Loot")
  self.character:SetVariable("LootPosition", "Low")
  self:setOverrideHandModels(nil, nil)
  self.square:playSound("DropSoilFromGravelBag")
end

function TWClearDebrisAction:stop()
  ISBaseTimedAction.stop(self)
end

function TWClearDebrisAction:perform()
  -- MP istemcisi: ucan parcalar bu istemcinin yerel dunya esyalari (sunucuda yoklar) - burada kalkar; yigini ve
  -- malzemeyi sunucunun complete()'i isler
  if isClient() then
    for _, wo in ipairs(TWClearDebrisAction.debrisOn(self.square)) do self.square:removeWorldObject(wo) end
    self.square:invalidateRenderChunkLevel(256)
  end
  ISBaseTimedAction.perform(self)
  if self.chain then TWClearDebrisAction.queueChain(self.character, self.chain, self.chainI) end
end

--- 31 Eki: sirali temizlik (alan / saha). Kareler tek tek kuyruga girer: her eylem bitince sonrakine o anki yerden
--- yurunur - luautils.walkAdj yakinligi kuyruga eklendigi an olcer, toplu kuyrukta donuste yakin kare uzaktan
--- temizlenirdi. Oyuncu iptal ederse zincir biter. Bos kalmis kareler atlanir.
function TWClearDebrisAction.queueChain(pl, list, i)
  i = i or 1
  while list[i] do
    local s = list[i]
    i = i + 1
    if TWClearDebrisAction.amountOn(s) > 0 and luautils.walkAdj(pl, s, true) then
      local a = TWClearDebrisAction:new(pl, s)
      a.chain, a.chainI = list, i
      ISTimedActionQueue.add(a)
      return true
    end
  end
  return false
end

function TWClearDebrisAction:complete()
  local sq = self.square
  local n = 0
  for _, wo in ipairs(TWClearDebrisAction.debrisOn(sq)) do
    local it = wo:getItem()
    local mat = it and it:getModData().twDebris
    sq:transmitRemoveItemFromSquare(wo)
    n = n + 1
    local t = n % 2 == 1 and salvage(mat)
    if t then sq:AddWorldInventoryItem(t, 0.35 + ZombRand(30) / 100, 0.35 + ZombRand(30) / 100, 0, true) end
  end
  local RB = TilterWreck and TilterWreck.Rubble
  local st = RB and RB.take(sq)
  if st then
    for mat, v in pairs(st.v or {}) do
      local k = math.min(6, math.max(1, math.floor(v / 0.03 + 0.5)))
      for i = 1, k do
        local t = salvage(mat)
        if t then sq:AddWorldInventoryItem(t, 0.3 + ZombRand(40) / 100, 0.3 + ZombRand(40) / 100, 0, true) end
      end
    end
  end
  sq:invalidateRenderChunkLevel(256)
  return true
end

function TWClearDebrisAction:getDuration()
  if self.character:isTimedActionInstant() then return 1 end
  return math.min(400, 40 + 15 * TWClearDebrisAction.amountOn(self.square))
end

function TWClearDebrisAction:new(character, square)
  local o = ISBaseTimedAction.new(self, character)
  o.square = square
  o.caloriesModifier = 6
  o.maxTime = o:getDuration()
  return o
end
