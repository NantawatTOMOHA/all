-- Collapse (TilterWreck) - FITIL (1 Kas). Yere dizilen dunya esyasi, parca basina bir esya; iki tur:
--   infilakli fitil (TilterWreck.DetCord)   : parca basina 80 ms yanar; duvar kenarina EDGE_R kareden yakin parca o
--                                             kenari dibinden EDGE_J ile keser (alci / ahsap / tugla kopar, beton catlar)
--   yavas fitil     (TilterWreck.SafetyFuse) : parca basina 1.5 sn, hicbir sey kesmez - yakip uzaklasmak icin
-- Tutusma: bir parcaya cakmak / kibrit (sag tik, TWCordAction "light") ya da BLAST_R kare icinde bir patlama (Causes
-- onExplode -> TW.cordBlast). Yanan parca LINK_R kare icindeki parcalari tutusturur (ayni kat) ve karesindeki kurulu
-- tuzagi (yikim / propan sarji, boru bombasi) patlatir -> tek fitil birden fazla sarji kumandasiz ateslar.
-- Dizme: TW.cordPlan - duvar boyunca (tiklanan kenardan iki yana, oyuncunun tarafinda) ya da oyuncudan hedef kareye
-- duz cizgi. Yanma tek oyunculu / sunucuda (dunya esyasi transmitRemoveItemFromSquare ile herkesten kalkar).
require "TilterWreck/Causes"

local TW = TilterWreck
local floor, abs, sqrt, max = math.floor, math.abs, math.sqrt, math.max

TW.DETCORD = "TilterWreck.DetCord"
TW.FUSE = "TilterWreck.SafetyFuse"
local KIND = { [TW.DETCORD] = { ms = 80, cut = true }, [TW.FUSE] = { ms = 1500 } }
TW.CORD_KIND = KIND
local LINK_R, EDGE_R, BLAST_R = 1.6, 0.4, 2
TW.CORD_J = 70000             -- kesim enerjisi: tugla (60 kJ) kopar, beton (150) catlar
TW.CORD_MAX = 16              -- bir dizmede en cok parca

function TW.isCord(it) return it ~= nil and it.getFullType ~= nil and KIND[it:getFullType()] ~= nil end

--- (x, y) noktasinin r kare cevresindeki fitil parcalari (ayni kat): { wo, s, x, y, z, kind, d }
function TW.cordsNear(x, y, z, r)
  local out = {}
  local cell = getCell()
  for sx = floor(x - r), floor(x + r) do
    for sy = floor(y - r), floor(y + r) do
      local s = cell:getGridSquare(sx, sy, z)
      local wobs = s and s:getWorldObjects()
      if wobs then
        for i = 0, wobs:size() - 1 do
          local wo = wobs:get(i)
          local it = wo:getItem()
          if TW.isCord(it) then
            local px, py = wo:getWorldPosX(), wo:getWorldPosY()
            local d = sqrt((px - x) ^ 2 + (py - y) ^ 2)
            if d <= r then out[#out + 1] = { wo = wo, s = s, x = px, y = py, z = z, kind = KIND[it:getFullType()], d = d } end
          end
        end
      end
    end
  end
  table.sort(out, function(a, b) return a.d < b.d end)
  return out
end

--- (x, y) noktasina EDGE_R'den yakin duvarli kenar: kare, kenar, duvara dogru yon (dx, dy). yoksa nil
function TW.cordEdge(x, y, z)
  local cell = getCell()
  local sx, sy = floor(x), floor(y)
  local fx, fy = x - sx, y - sy
  local cands = {
    { fy, sx, sy, "N", 0, -1 }, { 1 - fy, sx, sy + 1, "N", 0, 1 },
    { fx, sx, sy, "W", -1, 0 }, { 1 - fx, sx + 1, sy, "W", 1, 0 },
  }
  table.sort(cands, function(a, b) return a[1] < b[1] end)
  for _, c in ipairs(cands) do
    if c[1] > EDGE_R then break end
    local s = cell:getGridSquare(c[2], c[3], z)
    if s and TW.findWall(s, c[4]) then return s, c[4], c[5], c[6] end
  end
  return nil
end

-- ---------- yanma ----------
local queue = {}
local lit = {}
TW.cordQ = queue

--- parcayi delay ms sonra tutustur (zaten yaniyorsa false)
function TW.igniteCord(wo, delay)
  if not wo or lit[wo] then return false end
  lit[wo] = true
  queue[#queue + 1] = { wo = wo, t = getTimestampMs() + (delay or 0) }
  return true
end

--- patlama karesinin BLAST_R cevresindeki fitili tutustur
function TW.cordBlast(sq)
  if isClient() or not sq then return 0 end
  local n = 0
  for _, c in ipairs(TW.cordsNear(sq:getX() + 0.5, sq:getY() + 0.5, sq:getZ(), BLAST_R)) do
    if TW.igniteCord(c.wo, 40 + floor(c.d * 40)) then n = n + 1 end
  end
  return n
end

local function burn(q)
  local wo = q.wo
  local s = wo:getSquare()
  local it = wo:getItem()
  if not s or not TW.isCord(it) then return end      -- toplanmis / tasinmis
  local k = KIND[it:getFullType()]
  local x, y, z = wo:getWorldPosX(), wo:getWorldPosY(), s:getZ()
  s:transmitRemoveItemFromSquare(wo)
  if k.cut then
    s:playSound("FireCrackerSingleExplode")
    addSound(nil, floor(x), floor(y), z, 25, 25)
    local es, side, dx, dy = TW.cordEdge(x, y, z)
    if es then TW.edgeBlast(es, side, TW.CORD_J, dx, dy, 0.15) end
  end
  -- karedeki kurulu tuzak (sarj, boru bombasi)
  local objs = s:getObjects()
  for i = objs:size() - 1, 0, -1 do
    local o = objs:get(i)
    if instanceof(o, "IsoTrap") and not o:isExploding() then o:triggerExplosion(false) end
  end
  for _, c in ipairs(TW.cordsNear(x, y, z, LINK_R)) do
    TW.igniteCord(c.wo, floor(c.kind.ms * max(0.5, c.d)))
  end
end
TW.cordBurn = burn

function TW.tickCord()
  if #queue == 0 then return end
  local now = getTimestampMs()
  local n = 0
  local i = 1
  while i <= #queue and n < 8 do
    local q = queue[i]
    if now >= q.t then
      table.remove(queue, i)
      burn(q)
      n = n + 1
    else
      i = i + 1
    end
  end
  if #queue == 0 then lit = {} end
end
Events.OnTick.Add(function() TW.tickCord() end)

-- ---------- dizme plani ----------
--- duvar boyunca: tiklanan kenar (sq, side) ve oyuncu konumu (px, py). Kenar dogrultusunda iki yana duvar oldukca,
--- yakindan uzaga. donus: { { s, ox, oy } ... } en cok n
local function wallPlan(sq, side, px, py, n)
  local cell = getCell()
  local x0, y0, z = sq:getX(), sq:getY(), sq:getZ()
  local list = {}
  local function add(x, y)
    local es = cell:getGridSquare(x, y, z)
    if not es or not TW.findWall(es, side) then return false end
    local s, ox, oy
    if side == "N" then
      if py < y0 then s, ox, oy = cell:getGridSquare(x, y - 1, z), 0.5, 0.85 else s, ox, oy = es, 0.5, 0.15 end
    else
      if px < x0 then s, ox, oy = cell:getGridSquare(x - 1, y, z), 0.85, 0.5 else s, ox, oy = es, 0.15, 0.5 end
    end
    if s then list[#list + 1] = { s = s, ox = ox, oy = oy } end
    return true
  end
  if not add(x0, y0) then return list end
  local up, down = true, true
  for k = 1, TW.CORD_MAX do
    if #list >= n then break end
    if up then up = side == "N" and add(x0 + k, y0) or (side == "W" and add(x0, y0 + k)) end
    if #list >= n then break end
    if down then down = side == "N" and add(x0 - k, y0) or (side == "W" and add(x0, y0 - k)) end
    if not up and not down then break end
  end
  return list
end

--- duz cizgi: oyuncunun karesinden hedef kareye (ikisi dahil), kare ortalari
local function linePlan(sq, px, py, n)
  local cell = getCell()
  local x0, y0, z = floor(px), floor(py), sq:getZ()
  local x1, y1 = sq:getX(), sq:getY()
  local steps = max(abs(x1 - x0), abs(y1 - y0))
  local list = {}
  for i = 0, steps do
    local t = steps > 0 and i / steps or 0
    local s = cell:getGridSquare(floor(x0 + (x1 - x0) * t + 0.5), floor(y0 + (y1 - y0) * t + 0.5), z)
    if s then list[#list + 1] = { s = s, ox = 0.5, oy = 0.5 } end
    if #list >= n then break end
  end
  return list
end

--- mode "wall" | "line". Zaten fitil olan nokta atlanir. n en cok TW.CORD_MAX
function TW.cordPlan(mode, sq, side, px, py, n)
  n = math.min(n or TW.CORD_MAX, TW.CORD_MAX)
  local raw = mode == "wall" and wallPlan(sq, side, px, py, TW.CORD_MAX) or linePlan(sq, px, py, TW.CORD_MAX)
  local out = {}
  for _, p in ipairs(raw) do
    if #out >= n then break end
    if #TW.cordsNear(p.s:getX() + p.ox, p.s:getY() + p.oy, p.s:getZ(), 0.3) == 0 then out[#out + 1] = p end
  end
  return out
end

return TW
