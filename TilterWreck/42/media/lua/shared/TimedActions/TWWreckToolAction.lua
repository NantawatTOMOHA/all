-- Collapse (TilterWreck) - el aletiyle duvar kirma (30 Eki; salumo, levye - Tools.lua TW.HAND_TOOLS; 1 Kas kirici kaldirildi).
-- Sure kalan dayanca gore (kalan J / (guc x malzeme carpani)); hasar eylemin ilerleme oranina gore darbe darbe islenir
-- (catlak + kopan parca), son pay complete()'te: duvar dagilir / zemin coker. Vanilla ISUnbarricadeAction gibi: alet
-- elde (setOverrideHandModels), profilin animasyonu ve dongu sesi (stopOrTriggerSound ile kesilir).
-- MP: new()'in parametre adlari (square, side, tool) eylem alanlarinda - sunucu eylemi bunlarla yeniden kurar ve
-- complete()'i orada cagirir (javap NetTimedAction); aradaki darbeler "jack" istegiyle gider.
require "TimedActions/ISBaseTimedAction"
require "TilterWreck/Tools"

TWWreckToolAction = ISBaseTimedAction:derive("TWWreckToolAction")

local TW = TilterWreck
local PULSE = 0.06          -- ilerlemenin bu payinda bir darbe
local UNITS_PER_S = 48      -- zamanli eylem birimi / sn (GameTime.getMultiplier: 60 fps x 0.8, javap)

function TWWreckToolAction:item()
  local h = self.character:getPrimaryHandItem()
  return self.prof and self.prof.match(h) and h or nil
end

function TWWreckToolAction:inReach()
  local tx, ty = TW.jackPoint(self.square, self.side)
  local c = self.character
  return math.abs(c:getX() - tx) <= TW.JACK_REACH and math.abs(c:getY() - ty) <= TW.JACK_REACH and math.floor(c:getZ()) == self.square:getZ()
end

function TWWreckToolAction:isValid()
  if not self:item() or not self:inReach() then return false end
  if isClient() then return not self.gone end
  return TW.toolFactor(self.prof, self.square, self.side) > 0
end

function TWWreckToolAction:waitToStart()
  self.character:faceLocation(TW.jackPoint(self.square, self.side))
  return self.character:shouldBeTurning()
end

function TWWreckToolAction:dir()
  local tx, ty = TW.jackPoint(self.square, self.side)
  local dx, dy = tx - self.character:getX(), ty - self.character:getY()
  local l = math.sqrt(dx * dx + dy * dy)
  if l < 0.01 then return 0, 1 end
  return dx / l, dy / l
end

--- bir darbe: enerji e (J). Tek oyunculuda dogrudan, MP'de sunucuya
function TWWreckToolAction:hit(e)
  if e <= 0 then return end
  local sq = self.square
  if isClient() then
    sendClientCommand(self.character, "TilterWreck", "jack", { x = sq:getX(), y = sq:getY(), z = sq:getZ(), side = self.side, energy = e, tool = self.tool })
    return
  end
  local dx, dy = self:dir()
  if TW.toolHit(self.prof, sq, self.side, e, dx, dy) == "break" then self.gone = true end
end

function TWWreckToolAction:update()
  self.character:faceLocation(TW.jackPoint(self.square, self.side))
  self.character:setMetabolicTarget(Metabolics.HeavyWork)
  local d = self:getJobDelta()
  if d - self.lastDelta < PULSE then return end
  -- son pay complete()'e kalir (duvar orada dagilir; MP'de sunucunun kovasina pay birakir)
  local upTo = math.min(d, 0.92)
  local e = self.total * (upTo - self.lastDelta)
  self.lastDelta = d
  self.sent = self.sent + math.max(0, e)
  self:hit(e)
  self.pulses = self.pulses + 1
  local p = self.prof
  local snd = self.side == "F" and (p.hitFloor or p.hit) or p.hit
  if snd then self.character:playSound(snd) end
  if self.pulses % 4 == 1 then
    addSound(self.character, self.character:getX(), self.character:getY(), self.character:getZ(), p.noise, p.noise)
  end
end

function TWWreckToolAction:start()
  local p = self.prof
  self:setActionAnim(self.side == "F" and (p.animFloor or p.anim) or p.anim)
  self:setOverrideHandModels(self:item(), nil)
  if p.loop then self.sound = self.character:playSound(p.loop) end
  addSound(self.character, self.character:getX(), self.character:getY(), self.character:getZ(), p.noise, p.noise)
end

function TWWreckToolAction:stopSound()
  if self.sound and self.sound ~= 0 then self.character:stopOrTriggerSound(self.sound) end
  self.sound = nil
end

function TWWreckToolAction:stop()
  self:stopSound()
  ISBaseTimedAction.stop(self)
end

function TWWreckToolAction:perform()
  self:stopSound()
  -- MP istemcisi: kalan pay (sunucu kovasi en cok 3 sn'lik izin verir; asil son darbe sunucunun complete()'i)
  if isClient() then self:hit(math.max(0, self.total * 1.05 - self.sent)) end
  ISBaseTimedAction.perform(self)
end

function TWWreckToolAction:complete()
  if isClient() then return true end
  -- 9 Kas (Workshop Minidoracat): MP sunucusu isValid'i calistirmaz - alet, menzil ve safehouse burada yeniden
  if not self:item() or not self:inReach() then return false end
  if not TW.mayBreak(self.square, self.character, self.side ~= "F" and self.side or nil) then return false end
  local rem = TW.jackRemaining(self.square, self.side)
  if rem and rem > 0 and TW.toolFactor(self.prof, self.square, self.side) > 0 then
    local dx, dy = self:dir()
    -- 19 Kas: yapan oyuncu baglami - alt seviye safehouse denetimi + moloz sahibi (PvP kapaliyken baskasini yaralamaz)
    TW.asActor(self.character, TW.toolHit, self.prof, self.square, self.side, rem + 1, dx, dy)
  end
  local it = self:item()
  if it then
    TW.toolCost(self.prof, it, self.secs)
    if isServer() and self.prof.wear then it:syncItemFields() end
  end
  return true
end

function TWWreckToolAction:getDuration()
  if self.character:isTimedActionInstant() then return 1 end
  return math.max(40, math.floor(self.secs * UNITS_PER_S))
end

--- side: "N" | "W" (kenar) | "F" (zemin); tool: profil kimligi (Tools.lua TW.HAND_TOOLS)
function TWWreckToolAction:new(character, square, side, tool)
  local o = ISBaseTimedAction.new(self, character)
  o.square = square
  o.side = side
  o.tool = tool
  o.prof = TW.toolById(tool) or TW.HAND_TOOLS[1]
  o.total = TW.jackRemaining(square, side) or 0
  o.secs = TW.toolSeconds(o.prof, square, side) or 0
  o.lastDelta = 0
  o.sent = 0
  o.pulses = 0
  o.caloriesModifier = o.prof.id == "torch" and 3 or 8
  o.stopOnWalk = true
  o.stopOnRun = true
  o.maxTime = o:getDuration()
  return o
end
