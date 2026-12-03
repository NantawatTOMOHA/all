-- Collapse (TilterWreck) - YIKIM GULLESI VINCI (Base.TW_WreckingCrane, tools/crane.js): paylasilan kisim.
--   * parca baslangici (arac betigi part TW_Ball lua init): gulle + varsayilan halat modeli gorunur
--   * gulle dususu (tek oyunculu ya da sunucu): ust kat zeminine / catiya yukaridan dusen gulle o kareyi (enerjiye gore
--     komsularini da) cokertir - Collapse.collapseSquare / collapseRoof
-- Salinim fizigi, duvar / mobilya / zombi carpmasi ve gorsel istemcide (client/TilterWreck_Crane.lua); MP'de istemci
-- sunucuya "damage" / "furn" / "drop" ister (server/TilterWreck_Server.lua).
require "TilterWreck/CraneData"
require "TilterWreck/Collapse"

local TW = TilterWreck
local CD = TW.CraneData

TW.CRANE = "TW_WreckingCrane"
TW.BALL_KG = 4000             -- gulle kutlesi (darbe enerjisi 1/2 m v^2)
TW.BALL_DROP_J = 25000        -- ust kat zemini / cati bu enerjinin ustunde coker
TW.BALL_WIDE_J = 90000        -- bunun ustunde komsu kareler de (yari ihtimalle)
TW.CRANE_REST_L = 4.0         -- bom basindan gulle merkezine baslangic boyu (m)

function TW.isCrane(veh)
  local sc = veh and veh.getScript and veh:getScript()
  return sc ~= nil and sc:getName() == TW.CRANE
end

--- bom basi (fizik yerel, dunya birimi): ust govde yaw (rad, sola +) ve bom acisi luff (rad, yatay = 0)
function TW.craneTip(yaw, luff)
  local S, f = CD.slew or { 0, 0, 0 }, CD.foot or { 0, 0, 0 }
  if not CD.foot then return CD.tip end
  local c, s = math.cos(yaw), math.sin(yaw)
  local fx, fz = f[1] - S[1], f[3] - S[3]
  local r = CD.boomLen * math.cos(luff)
  return { S[1] + c * fx + s * fz + s * r, f[2] + CD.boomLen * math.sin(luff), S[3] - s * fx + c * fz + c * r }
end

--- halat modeli kimligi (0.5 m adim): gorunen halat boyu -> en yakin model
function TW.cableId(len)
  local best, bd = CD.cables[1], 1e9
  for _, c in ipairs(CD.cables) do
    local d = math.abs(c - len)
    if d < bd then best, bd = c, d end
  end
  return "Cable" .. math.floor(best * 10 + 0.5)
end

-- arac betigi: part TW_Ball { lua { init = TilterWreckCrane.initPart } } (VehicleUtils.callLua genel adla cagirir)
TilterWreckCrane = TilterWreckCrane or {}
function TilterWreckCrane.initPart(vehicle, part)
  if not part then return end
  part:setModelVisible("Upper", true)
  part:setModelVisible("Boom", true)
  part:setModelVisible("Ball", true)
  part:setModelVisible(TW.cableId(TW.CRANE_REST_L - CD.swivel), true)
end

--- gulle (x, y) karesine z katinin tabanindan yukaridan energy J ile dustu. donus: coken kare sayisi
function TW.ballDrop(x, y, z, energy)
  if z < 1 or energy < TW.BALL_DROP_J then return 0 end
  if not TW.sandbox("MachineWork", true) then return 0 end      -- 19 Kas: makine isi anahtari
  local cell = getCell()
  local r = energy >= TW.BALL_WIDE_J and 1 or 0
  local n = 0
  for dx = -r, r do
    for dy = -r, r do
      local s = cell:getGridSquare(x + dx, y + dy, z)
      if s and ((dx == 0 and dy == 0) or ZombRand(100) < 50) then
        if TW.findFloor(s) then
          if TW.collapseSquare(s, 1) then n = n + 1 end
        elseif #TW.roofsOn(s) > 0 then
          if TW.collapseRoof(s, 1) then n = n + 1 end
        end
      end
    end
  end
  if n > 0 then
    addSound(nil, x, y, z, 50, 80)
    if TW.log then TW.log("gulle dustu " .. x .. "," .. y .. "," .. z .. " " .. math.floor(energy / 1000) .. " kJ: " .. n .. " kare coktu") end
  end
  return n
end
TW.ballDrop = TW.guarded(TW.ballDrop)

return TW
