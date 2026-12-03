-- Collapse (TilterWreck) - ortak: veri ayristirma + 3B matematik.
-- Fizik MODEL uzayinda calisir (oyunun model cizim cercevesi, javap Core.DoPushIsoStuff):
--   X = dunya x, Y = yukari (metre), Z = -dunya y.   Kat yuksekligi 2.44949 m.
-- Donus R = Rx(a) * Ry(b) * Rz(c); esya alanlari: worldXRotation = a, worldZRotation = b, worldYRotation = c (derece).
require "TilterWreck/WallData"

TilterWreck = TilterWreck or {}
local TW = TilterWreck
local D = TW.Data
local M = {}
TW.Math = M

local sqrt, sin, cos, asin, abs = math.sqrt, math.sin, math.cos, math.asin, math.abs
-- Kahlua (5.1) math.atan2 tasir (vanilla ISKnob.lua); 5.3 testleri icin yedek
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local DEG = 180 / math.pi

-- ---------- veri ----------
local walls = nil
local function splitBar(line)
  local out, s = {}, 1
  while true do
    local e = string.find(line, "|", s, true)
    if not e then out[#out + 1] = string.sub(line, s); break end
    out[#out + 1] = string.sub(line, s, e - 1)
    s = e + 1
  end
  return out
end

local function parse()
  walls = {}
  local raw = D.raw
  local s = 1
  local n = string.len(raw)
  while s <= n do
    local e = string.find(raw, "\n", s, true) or (n + 1)
    if e > s then
      local f = splitBar(string.sub(raw, s, e - 1))
      walls[f[1]] = {
        faceN = tonumber(f[2]), faceW = tonumber(f[3]),
        maskN = tonumber(f[4]), maskW = tonumber(f[5]),
        mat = f[6], window = string.find(f[7] or "", "w", 1, true) ~= nil,
        door = string.find(f[7] or "", "d", 1, true) ~= nil, fence = string.find(f[7] or "", "f", 1, true) ~= nil,
        overlay = string.find(f[7] or "", "o", 1, true) ~= nil,
        pane = string.find(f[7] or "", "g", 1, true) ~= nil, leaf = string.find(f[7] or "", "D", 1, true) ~= nil,
        cornerN = (f[8] ~= "" and f[8]) or nil, cornerW = (f[9] ~= "" and f[9]) or nil,
      }
    end
    s = e + 1
  end
end

local floors = nil
local function parseFloors()
  floors = {}
  local raw = D.floorRaw or ""
  local s, n = 1, string.len(raw)
  while s <= n do
    local e = string.find(raw, "\n", s, true) or (n + 1)
    if e > s then
      local f = splitBar(string.sub(raw, s, e - 1))
      floors[f[1]] = { face = tonumber(f[2]), mat = f[3] }
    end
    s = e + 1
  end
end

function TW.floorInfo(spriteName)
  if not spriteName then return nil end
  if not floors then parseFloors() end
  return floors[spriteName]
end

local furn = nil
local function parseFurn()
  furn = {}
  local raw = D.furnRaw or ""
  local s, n = 1, string.len(raw)
  while s <= n do
    local e = string.find(raw, "\n", s, true) or (n + 1)
    if e > s then
      local f = splitBar(string.sub(raw, s, e - 1))
      furn[f[1]] = { r = tonumber(f[2]) / 255, g = tonumber(f[3]) / 255, b = tonumber(f[4]) / 255, mat = f[5] }
    end
    s = e + 1
  end
end

--- kati tasinabilir mobilya: { r, g, b (0..1 ortalama renk), mat }
function TW.furnInfo(spriteName)
  if not spriteName then return nil end
  if not furn then parseFurn() end
  return furn[spriteName]
end

local roofs = nil
--- cati sprite'i: { r, g, b } (0..1 ortalama renk) ya da nil
function TW.roofInfo(spriteName)
  if not spriteName then return nil end
  if not roofs then
    roofs = {}
    local raw = D.roofRaw or ""
    local s, n = 1, string.len(raw)
    while s <= n do
      local e = string.find(raw, "\n", s, true) or (n + 1)
      if e > s then
        local f = splitBar(string.sub(raw, s, e - 1))
        roofs[f[1]] = { r = tonumber(f[2]) / 255, g = tonumber(f[3]) / 255, b = tonumber(f[4]) / 255 }
      end
      s = e + 1
    end
  end
  return roofs[spriteName]
end

function TW.wallInfo(spriteName)
  if not spriteName then return nil end
  if not walls then parse() end
  return walls[spriteName]
end

function TW.wallCount()
  if not walls then parse() end
  local c = 0
  for _ in pairs(walls) do c = c + 1 end
  return c
end

-- maske dizgesi "1101.../0111.../..." -> desen d icin hucre h dogar mi
function TW.cellAlive(maskIndex, d, h)
  local m = D.masks[(maskIndex or 0) + 1]
  if not m then return true end
  local pos = 1
  for _ = 1, d - 1 do pos = (string.find(m, "/", pos, true) or 0) + 1 end
  return string.sub(m, pos + h - 1, pos + h - 1) ~= "0"
end

--- sandbox ayari (SandboxVars.TilterWreck.<ad>), yoksa varsayilan - istemci ve sunucu ortak
function TW.sandbox(name, def)
  local o = SandboxVars and SandboxVars.TilterWreck
  if o and o[name] ~= nil then return o[name] end
  return def
end

--- 13 Kas (Workshop: "dinamitle kirdigim citin yerinde gorunmez cit, ustunden tirmanmak zorunda kaldim"): vanilla
--- IsoGridSquare.RemoveTileObject karenin ozellik onbellegini yenilemez (propertiesDirty yalniz kare kurulurken / chunk
--- yuklenirken kurulur - javap). Kaldirilan citin HoppableN / collideN bayragi karede kalir: karakter bos kenara tirmanir,
--- yol bulma engel sanir. Her kaldirmadan sonra ozellikler yeniden toplanir, sonra komsular + yol bulma / carpisma haritasi.
function TW.recalc(sq)
  if not sq then return end
  sq:RecalcProperties()
  sq:RecalcAllWithNeighbours(true)
  if sq.setSquareChanged then sq:setSquareChanged() end
end
--- MP istemcisi: sunucunun kaldirma paketi kirilma olayiyla ayni anda gelmeyebilir; kare (3x3) biraz sonra iki kez yenilenir
local recalcQ = {}
function TW.queueRecalc(x, y, z)
  local now = getTimestampMs()
  recalcQ[#recalcQ + 1] = { x = x, y = y, z = z, t = now + 150 }
  recalcQ[#recalcQ + 1] = { x = x, y = y, z = z, t = now + 1500 }
end
function TW.tickRecalc()
  if not recalcQ[1] then return end
  local now = getTimestampMs()
  local cell = getCell()
  for i = #recalcQ, 1, -1 do
    local q = recalcQ[i]
    if now >= q.t then
      table.remove(recalcQ, i)
      for dy = -1, 1 do
        for dx = -1, 1 do
          local s = cell and cell:getGridSquare(q.x + dx, q.y + dy, q.z)
          if s then s:RecalcProperties() end
        end
      end
      TW.recalc(cell and cell:getGridSquare(q.x, q.y, q.z))
    end
  end
end

--- 9 Kas (Workshop: "kapi molozu kapidan buyuk"): sandbox RubbleSize (yuzde) - yeni kirilan parcanin yigina kattigi
--- hacim carpani. Var olan yiginin tasinmasi (yayilma, kat dusmesi, kepce) olceklenmez.
function TW.rubbleScale()
  local v = tonumber(TW.sandbox("RubbleSize", 100)) or 100
  return math.max(0.1, math.min(3, v / 100))
end
--- 10 Kas (Workshop: "binalar cok kolay yikiliyor"): malzeme basina dayanim yuzdesi (sandbox Strength<Malzeme>, 100 =
--- normal, 200 = iki kat enerji). Duvar / zemin dayanci (Fracture.resolve, Tools floorHP) bununla carpilir: arac, el aleti,
--- patlayici, ekskavator ve gulle hepsi ayni esigi kullanir. Cam ve mobilya etkilenmez.
TW.MAT_STRENGTH = { plaster = "StrengthDrywall", wood = "StrengthWood", brick = "StrengthBrick", concrete = "StrengthConcrete", metal = "StrengthMetal" }
function TW.matStrength(mat)
  local opt = TW.MAT_STRENGTH[mat or "plaster"]
  if not opt then return 1 end
  local v = tonumber(TW.sandbox(opt, 100)) or 100
  return math.max(0.1, math.min(10, v / 100))
end

--- 10 Kas (Workshop istek 13): sandbox ToolCollapse kapaliysa balyoz / levye / salumo ile kirilan duvar ust kati, catiyi
--- dusurmez ve binayi kararsiz yapmaz (ev.noCollapse) - us kuranlar ic duvarlari guvenle kaldirir. Arac, patlayici ve
--- makine etkilenmez.
function TW.toolsKeepBuildings() return not TW.sandbox("ToolCollapse", true) end

--- ince kenar (kapi kanadi, cit) molozu duvarin bu kadari: 12 cm duvar yerine ~4 cm levha
TW.THIN_SHARE = 0.35
function TW.wallRubbleShare(info)
  if info and (info.leaf or info.fence or info.pane) then return TW.THIN_SHARE end
  return 1
end

--- modun kendi kaldirmalari sirasinda (cokme, mobilya parcalama) TW.busy > 0: OnObjectAboutToBeRemoved ayni nesneyi
--- ikinci kez parcalamasin. Hata olursa sayac Collapse.lua OnTick'inde sifirlanir.
function TW.guarded(fn)
  return function(...)
    TW.busy = (TW.busy or 0) + 1
    local r = fn(...)
    TW.busy = TW.busy - 1
    return r
  end
end

-- hata ayiklama gunlugu: yalniz -debug ile console.txt [Collapse] satirlari (oyun testi geri bildirimi icin)
function TW.log(msg)
  if isDebugEnabled and isDebugEnabled() then print("[Collapse] " .. tostring(msg)) end
end

-- ---------- vektor ----------
function M.v(x, y, z) return { x, y, z } end
function M.add(a, b) return { a[1] + b[1], a[2] + b[2], a[3] + b[3] } end
function M.sub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
function M.scale(a, s) return { a[1] * s, a[2] * s, a[3] * s } end
function M.dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
function M.cross(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
function M.len(a) return sqrt(a[1] * a[1] + a[2] * a[2] + a[3] * a[3]) end

-- ---------- kuaterniyon {w,x,y,z} ----------
function M.qaxis(ax, ay, az, ang)
  local h = ang * 0.5
  local s = sin(h)
  return { cos(h), ax * s, ay * s, az * s }
end
function M.qmul(a, b)
  return {
    a[1] * b[1] - a[2] * b[2] - a[3] * b[3] - a[4] * b[4],
    a[1] * b[2] + a[2] * b[1] + a[3] * b[4] - a[4] * b[3],
    a[1] * b[3] - a[2] * b[4] + a[3] * b[1] + a[4] * b[2],
    a[1] * b[4] + a[2] * b[3] - a[3] * b[2] + a[4] * b[1],
  }
end
function M.qnorm(q)
  local l = sqrt(q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
  if l < 1e-9 then return { 1, 0, 0, 0 } end
  return { q[1] / l, q[2] / l, q[3] / l, q[4] / l }
end
-- dunya acisal hizi w ile dt kadar dondur: q' = q + 0.5 * (0,w) * q * dt
function M.qintegrate(q, w, dt)
  local wx, wy, wz = w[1] * dt * 0.5, w[2] * dt * 0.5, w[3] * dt * 0.5
  local nq = {
    q[1] - wx * q[2] - wy * q[3] - wz * q[4],
    q[2] + wx * q[1] + wy * q[4] - wz * q[3],
    q[3] - wx * q[4] + wy * q[1] + wz * q[2],
    q[4] + wx * q[3] - wy * q[2] + wz * q[1],
  }
  return M.qnorm(nq)
end
-- 3x3 satir dizisi: m[1..9], (satir, sutun) = m[(r-1)*3 + c]
function M.qmat(q)
  local w, x, y, z = q[1], q[2], q[3], q[4]
  return {
    1 - 2 * (y * y + z * z), 2 * (x * y - w * z), 2 * (x * z + w * y),
    2 * (x * y + w * z), 1 - 2 * (x * x + z * z), 2 * (y * z - w * x),
    2 * (x * z - w * y), 2 * (y * z + w * x), 1 - 2 * (x * x + y * y),
  }
end
function M.mvec(m, v)
  return { m[1] * v[1] + m[2] * v[2] + m[3] * v[3], m[4] * v[1] + m[5] * v[2] + m[6] * v[3], m[7] * v[1] + m[8] * v[2] + m[9] * v[3] }
end
function M.mtvec(m, v)   -- transpoz * v
  return { m[1] * v[1] + m[4] * v[2] + m[7] * v[3], m[2] * v[1] + m[5] * v[2] + m[8] * v[3], m[3] * v[1] + m[6] * v[2] + m[9] * v[3] }
end

-- R = Rx(a) Ry(b) Rz(c)  ->  (a, b, c) derece.  R[1][3] = sin b, R[2][3] = -sin a cos b, R[3][3] = cos a cos b,
-- R[1][1] = cos b cos c, R[1][2] = -cos b sin c
function M.euler(m)
  local sb = m[3]
  if sb > 1 then sb = 1 elseif sb < -1 then sb = -1 end
  local b = asin(sb)
  local a, c
  if abs(sb) < 0.9999 then
    a = atan2(-m[6], m[9])
    c = atan2(-m[2], m[1])
  else
    a = atan2(m[8], m[5])
    c = 0
  end
  return a * DEG, b * DEG, c * DEG
end

-- dunya (x, y, kat z) <-> model (X, Y metre, Z)
function M.toModel(x, y, z) return { x, z * D.LEVEL_H, -y } end
function M.toWorld(p) return p[1], -p[3], p[2] / D.LEVEL_H end

return TW
