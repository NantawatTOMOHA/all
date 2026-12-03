-- Collapse (TilterWreck) - KALICI MOLOZ (27 Eki): oturan 3B parca yer esyasi olarak kalmaz, karedeki TEK bir 2B moloz
-- nesnesine (tools/rubble.js sprite'lari) hacmi eklenir. Vanilla binlerce 3B yer esyasini kaldiramiyordu (her parca
-- kendi atlas kaydi; 30x30 bina yikimi 12.400 parca -> kayit ilk karede OutOfMemory). Tile nesnesi chunk dokusuna bir
-- kez cizilir, kayitta birkac bayt.
--   * malzeme basina hacim (m3) birikir; baskin malzeme sprite'i secer, toplam hacim yigin seviyesini (serpinti / kucuk /
--     buyuk), kare konumu varyanti
--   * renk: katkilarin hacim agirlikli ortalamasi -> IsoObject.setCustomColor (kayda yazilir; cam boyanmaz)
--   * durum nesnenin modData'sinda (twRubble): { v = { mat = m3 }, r, g, b }
-- Tek oyunculu ve sunucu ortak (MP'de sunucu yazar, transmit ile istemcilere gider).
require "TilterWreck/Core"
require "TilterWreck/RubbleData"

local TW = TilterWreck
local D = TW.Data
local floor, max, min = math.floor, math.max, math.min

local R = {}
TW.Rubble = R
R.TILESET = "tilterwreck_rubble_01"
R.MATS = {}
for i, m in ipairs(D.RUBBLE_MATS) do R.MATS[m] = i - 1 end
-- seviye esikleri (karedeki toplam hacim, m3): bir duvar ~0.29 m3, parcalari 2-3 kareye dagilir
R.LEVEL_V = { 0.04, 0.14 }
-- malzeme -> yogunluk (kg / m3, WallData D.materials ile ayni); veride olmayan malzeme esi
local ALIAS = { fabric = "wood", tile = "concrete", stone = "concrete" }
function R.matOf(m)
  if m and R.MATS[m] then return m end
  return ALIAS[m or ""] or "plaster"
end
function R.rho(m) local d = D.materials[R.matOf(m)]; return d and d.rho or 900 end

-- GERI KAZANIM (30 Eki): temizlenen molozun malzemesine gore vanilla esya. Birikimli olasilik (%): ilk tutan verilir,
-- hicbiri tutmazsa HICBIR SEY (nil; cagiran denetler). 1 Kas kullanici: "molozlardan cikan urunlerin dengesi" - eskiden her
-- zar bir esya verirdi (alcipan %92 Bag of Concrete Powder 5 kg, tugla %70 tas): yikilan ev esya yagmuruydu. Simdi bir
-- duvarin molozu birkac kullanilir parca verir (tugla duvar ~4-6 tugla), cogu toz olur. Alcidan cimento cikmaz.
-- Kurtarilan: kereste / civi / hurda odun, saglam tugla, beton donatisi (metal cubuk), sac / hurda metal.
-- Sandbox Salvage kapali: hic esya.
local SALVAGE = {
  plaster = { { "Base.Nails", 10 } },
  wood = { { "Base.Plank", 18 }, { "Base.Nails", 15 }, { "Base.UnusableWood", 20 } },
  brick = { { "Base.ClayBrick", 30 }, { "Base.Stone2", 8 } },
  concrete = { { "Base.MetalBar", 5 }, { "Base.Stone2", 10 } },
  metal = { { "Base.SmallSheetMetal", 15 }, { "Base.ScrapMetal", 25 } },
  glass = { { "Base.BrokenGlass", 10 } },
}
R.SALVAGE = SALVAGE
--- donus: esya tipi ya da nil (bu zar bos). sorted: ayiklanmis yuk (kiskac) - zar bos cikmaz, ayni oranlarla dagilir
function TW.salvage(mat, sorted)
  if not TW.sandbox("Salvage", true) then return nil end
  local t = SALVAGE[R.matOf(mat)] or SALVAGE.plaster
  local sum = 100
  if sorted then
    sum = 0
    for i = 1, #t do sum = sum + t[i][2] end
  end
  local r = ZombRand(sum)
  for i = 1, #t do
    if r < t[i][2] then return t[i][1] end
    r = r - t[i][2]
  end
  return nil
end

--- 6 haneli hex tablosundan renk (0..1); yoksa nil
local function hexAt(raw, i)
  if not raw or not i or i < 0 then return nil end
  local s = string.sub(raw, i * 6 + 1, i * 6 + 6)
  if string.len(s) < 6 then return nil end
  return tonumber(string.sub(s, 1, 2), 16) / 255, tonumber(string.sub(s, 3, 4), 16) / 255, tonumber(string.sub(s, 5, 6), 16) / 255
end

--- parcanin rengi: duvar parcasi (TWF) yuz dokusu, zemin (TWG) zemin dokusu, genel parca (TWC) kendi boyasi
function R.colorOf(itemType, face, tint)
  if tint then return tint[1], tint[2], tint[3] end
  if itemType and string.find(itemType, "TWG_", 1, true) then return hexAt(D.floorRGB, face) end
  return hexAt(D.faceRGB, face)
end

function R.isRubble(o)
  local s = o and o:getSprite()
  local n = s and s:getName()
  return n ~= nil and string.find(n, R.TILESET, 1, true) == 1
end

function R.find(sq)
  local objs = sq and sq:getObjects()
  if not objs then return nil end
  for i = 0, objs:size() - 1 do
    local o = objs:get(i)
    if R.isRubble(o) then return o end
  end
  return nil
end

local LAY = D.RUBBLE_LAYOUT or { per = 28, single = 4, gvars = 2, groups = { { 2, 1 }, { 1, 2 }, { 2, 2 } } }
R.LAYOUT = LAY
-- buyuk yigin bicimlerinin malzeme icindeki ilk sirasi (tek kareler 0 .. 3 * single - 1)
local GBASE = {}
do
  local o = 3 * LAY.single
  for gi, g in ipairs(LAY.groups) do GBASE[gi] = o; o = o + g[1] * g[2] * LAY.gvars end
end
-- 30 Eki: 3x3 dev yigin (tools/rubble.js BIG) - malzeme bloklarinin ardinda; grup kimligi R.BIG_S
if LAY.big and #LAY.groups == 3 then LAY.groups[4] = { LAY.big.w, LAY.big.h } end
R.BIG_S = LAY.big and 4 or nil

--- baskin malzeme, toplam hacim (cam 5 kat), seviye
function R.measure(st)
  local best, bv, total = "plaster", -1, 0
  for m, v in pairs(st.v) do
    total = total + v
    if v > bv then best, bv = m, v end
  end
  if best == "glass" then total = total * 5 end
  local lvl = total < R.LEVEL_V[1] and 1 or (total < R.LEVEL_V[2] and 2 or 3)
  return best, total, lvl
end

--- durum -> sprite adi (st.grp varsa buyuk yiginin bu kareye dusen parcasi)
function R.spriteFor(st, x, y)
  local best, total, lvl = R.measure(st)
  local g = st.grp
  if g and g.s == R.BIG_S then
    local B = LAY.big
    local idx = B.base + R.MATS[g.mat] * B.w * B.h * B.vars + (g.var % B.vars) * B.w * B.h + (y - g.y) * B.w + (x - g.x)
    return R.TILESET .. "_" .. idx, g.mat, total
  end
  if g and LAY.groups[g.s] then
    local gw = LAY.groups[g.s][1]
    local idx = GBASE[g.s] + g.var * LAY.groups[g.s][1] * LAY.groups[g.s][2] + (y - g.y) * gw + (x - g.x)
    return R.TILESET .. "_" .. (R.MATS[g.mat] * LAY.per + idx), g.mat, total
  end
  local var = (x * 7 + y * 13) % LAY.single
  return R.TILESET .. "_" .. (R.MATS[best] * LAY.per + (lvl - 1) * LAY.single + var), best, total
end

local function place(sq, st, old)
  local name, best = R.spriteFor(st, sq:getX(), sq:getY())
  if old then sq:transmitRemoveItemFromSquare(old) end
  local o = IsoObject.new(getCell(), sq, name)
  if not o then return nil end
  o:getModData().twRubble = st
  if best ~= "glass" and st.r then o:setCustomColor(st.r, st.g, st.b, 1) end
  sq:transmitAddObjectToSquare(o, -1)
  if isServer() then
    if o.transmitCustomColorToClients then o:transmitCustomColorToClients() end
    o:transmitModData()
  end
  return o
end

--- kareye moloz ekle: mat malzeme, vol hacim (m3), r g b renk (0..1, nil = degismez). raw: renk zaten yigin rengi
--- (acilmaz - yigin buyumesi komsuya kendi rengini tasir). donus: moloz nesnesi
function R.add(sq, mat, vol, r, g, b, raw)
  if not sq or not vol or vol <= 0 then return nil end
  -- 6 Kas (Workshop: "ust katlarin molozu yere inmiyor"): moloz zemini olan ilk kata iner
  sq = R.land(sq)
  if not sq then return nil end
  mat = R.matOf(mat)
  local old = R.find(sq)
  local st = old and old:getModData().twRubble
  if type(st) ~= "table" or type(st.v) ~= "table" then st = { v = {} } end
  local t0 = 0
  for _, v in pairs(st.v) do t0 = t0 + v end
  st.v[mat] = (st.v[mat] or 0) + vol
  if r and mat ~= "glass" then
    -- boya hafif acilir: sprite notr gri tonlarda cizildi, carpimla koyulasir
    if not raw then r, g, b = min(1, r * 1.12 + 0.04), min(1, g * 1.12 + 0.04), min(1, b * 1.12 + 0.04) end
    if st.r then
      local w = vol / (t0 + vol)
      st.r, st.g, st.b = st.r + (r - st.r) * w, st.g + (g - st.g) * w, st.b + (b - st.b) * w
    else
      st.r, st.g, st.b = r, g, b
    end
  end
  local name, best = R.spriteFor(st, sq:getX(), sq:getY())
  local o
  if old and old:getSprite():getName() == name then
    old:getModData().twRubble = st
    if st.r and best ~= "glass" then old:setCustomColor(st.r, st.g, st.b, 1) end
    if isServer() then old:transmitModData() end
    o = old
  else
    o = place(sq, st, old)
  end
  local _, _, lvl = R.measure(st)
  if best ~= "glass" and lvl >= 2 and R.groupArea(st.grp) < (R.BIG_S and 9 or 4) then R.tryGroup(sq) end
  if R.spread and st.v and R.total(st) > R.CAP + 1e-4 then R.spread(sq) end
  return R.find(sq) or o
end

-- ---------- buyuk yigin (birden cok kare) ----------
-- Komsu karelerde ayni baskin malzemeden en az kucuk yigin (seviye 2) biriktiyse ve aralarinda duvar yoksa kareler tek
-- bir buyuk yiginin parcalarina doner (2x2 once, sonra 2x1 / 1x2). Parcalar ortak (hacim agirlikli) rengi alir.
-- Gruptaki bir kare temizlenirse / kalkarsa kalanlar tek kare yiginina doner (R.take). Daha kucuk bir gruptaki kareler
-- daha buyuk gruba katilabilir (2x1 + 2x1 -> 2x2); eski grubun disarida kalan kareleri tek kareye doner.
local function cellAt(x, y, z)
  local c = getCell()
  return c and c:getGridSquare(x, y, z)
end

--- karede moloz tasiyacak yuzey var mi (zemin ya da cati)
function R.hasDeck(s)
  if s:getFloor() then return true end
  if TW.findFloor and TW.findFloor(s) then return true end
  return TW.roofsOn ~= nil and #TW.roofsOn(s) > 0
end

--- molozun duracagi kare: sq'dan asagi dogru yuzeyi olan ilk kat (zemin kati her zaman). Kare yuklu degilse nil.
function R.land(sq)
  local z = sq:getZ()
  if z <= 0 or R.hasDeck(sq) then return sq end
  local x, y = sq:getX(), sq:getY()
  for zz = z - 1, 1, -1 do
    local s = cellAt(x, y, zz)
    if s and R.hasDeck(s) then return s end
  end
  return cellAt(x, y, 0)
end

--- altindaki zemini giden yigini indirir. donus: indi mi
function R.settle(sq)
  if not sq or sq:getZ() <= 0 or not R.find(sq) or R.hasDeck(sq) then return false end
  local to = R.land(sq)
  if not to then return false end
  local st = R.take(sq)
  for m, v in pairs(st and st.v or {}) do R.add(to, m, v, st.r, st.g, st.b, true) end
  return true
end

function R.groupArea(g)
  local d = g and LAY.groups[g.s]
  return d and d[1] * d[2] or 1
end

local function joinable(s, mat, area)
  if not s then return nil end
  local o = R.find(s)
  local st = o and o:getModData().twRubble
  if type(st) ~= "table" or type(st.v) ~= "table" or R.groupArea(st.grp) >= area then return nil end
  local best, _, lvl = R.measure(st)
  if best ~= mat or lvl < 2 then return nil end
  return o, st
end

--- kenarda duvar var mi (yigin duvarin icinden gecmesin)
local function wallBetween(s, side)
  return TW.findWall ~= nil and s ~= nil and TW.findWall(s, side) ~= nil
end

function R.tryGroup(sq)
  local o0 = R.find(sq)
  local st0 = o0 and o0:getModData().twRubble
  local topA = R.BIG_S and 9 or 4
  if type(st0) ~= "table" or R.groupArea(st0.grp) >= topA then return false end
  local mat = R.measure(st0)
  local x, y, z = sq:getX(), sq:getY(), sq:getZ()
  local order = R.BIG_S and { R.BIG_S, 3, 1, 2 } or { 3, 1, 2 }   -- (3x3), 2x2, 2x1, 1x2
  for _, gi in ipairs(order) do
    local gw, gh = LAY.groups[gi][1], LAY.groups[gi][2]
    local area = gw * gh
    for ay = y - gh + 1, y do
      for ax = x - gw + 1, x do
        local cells, ok = {}, true
        for j = 0, gh - 1 do
          for i = 0, gw - 1 do
            if ok then
              local s = (ax + i == x and ay + j == y) and sq or cellAt(ax + i, ay + j, z)
              local o, st = joinable(s, mat, area)
              if not o then ok = false
              else
                -- ic kenarlar: (i > 0) bati, (j > 0) kuzey duvari olmamali
                if (i > 0 and wallBetween(s, "W")) or (j > 0 and wallBetween(s, "N")) then ok = false end
                cells[#cells + 1] = { s = s, o = o, st = st }
              end
            end
          end
        end
        if ok then
          -- katilan karelerin eski (kucuk) gruplari: yeni ayak izinin disinda kalan kareleri tek kareye doner
          for _, c in ipairs(cells) do
            local g0 = c.st.grp
            if g0 then
              for j = 0, LAY.groups[g0.s][2] - 1 do
                for i = 0, LAY.groups[g0.s][1] - 1 do
                  local gx, gy = g0.x + i, g0.y + j
                  if gx < ax or gx >= ax + gw or gy < ay or gy >= ay + gh then
                    local s2 = cellAt(gx, gy, z)
                    local o2 = s2 and R.find(s2)
                    local st2 = o2 and o2:getModData().twRubble
                    if type(st2) == "table" then st2.grp = nil; place(s2, st2, o2) end
                  end
                end
              end
            end
          end
          local var = (ax * 3 + ay * 5) % LAY.gvars
          local tv, r, g, b, cv = 0, 0, 0, 0, 0
          for _, c in ipairs(cells) do
            local v = 0
            for _, x2 in pairs(c.st.v) do v = v + x2 end
            tv = tv + v
            if c.st.r then cv = cv + v; r = r + c.st.r * v; g = g + c.st.g * v; b = b + c.st.b * v end
          end
          for _, c in ipairs(cells) do
            c.st.grp = { s = gi, x = ax, y = ay, var = var, mat = mat }
            if cv > 0 then c.st.r, c.st.g, c.st.b = r / cv, g / cv, b / cv end
            place(c.s, c.st, c.o)
          end
          return true
        end
      end
    end
  end
  return false
end

-- ---------- yigin buyumesi (30 Eki) ----------
-- Kullanici: "topladigimiz urunleri hep ayni yere yigdigimizda pile giderek buyuyebilir". Bir kare en cok R.CAP m3
-- tasir (dogal yigilma acisi: ~1 m2 tabanda 0.8 m tepecik); fazlasi duvarsiz komsu karelere halka halka akar (once en
-- yakin halka, halkada en az dolu kare once). Ayni yere dokuldukce yigin genisler, komsular dolunca 2x2 buyuk yigin
-- olur. R.SPREAD_R kare icinde yer kalmazsa fazla merkezde kalir. Zemini olmayan / kati kareye akmaz.
R.CAP = 0.8
R.SPREAD_R = 5
function R.total(st)
  local t = 0
  for _, v in pairs(st.v) do t = t + v end
  return t
end
--- a karesinden komsu b'ye (dx, dy) gecilebilir mi
local function stepOpen(a, b, dx, dy)
  if dx == 1 then return not wallBetween(b, "W") end
  if dx == -1 then return not wallBetween(a, "W") end
  if dy == 1 then return not wallBetween(b, "N") end
  return not wallBetween(a, "N")
end
local function canHold(s)
  if not s or (s.isSolid and s:isSolid()) or (s.isSolidTrans and s:isSolidTrans()) then return false end
  return s:getZ() == 0 or (TW.findFloor ~= nil and TW.findFloor(s) ~= nil)
end
local spreading = false
function R.spread(sq)
  if spreading or not sq then return 0 end
  local o = R.find(sq)
  local st = o and o:getModData().twRubble
  if type(st) ~= "table" or type(st.v) ~= "table" then return 0 end
  local tot = R.total(st)
  if tot <= R.CAP then return 0 end
  -- fazla: ayni karisimla
  local mix, left = {}, tot - R.CAP
  for m, v in pairs(st.v) do mix[m] = v / tot end
  local z = sq:getZ()
  local seen = { [sq:getX() .. "," .. sq:getY()] = true }
  local ring = { sq }
  local moved = 0
  spreading = true
  local ok, err = pcall(function()
    for _ = 1, R.SPREAD_R do
      if left <= 1e-4 or #ring == 0 then break end
      local nxt = {}
      for _, a in ipairs(ring) do
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
          local x, y = a:getX() + d[1], a:getY() + d[2]
          local k = x .. "," .. y
          if not seen[k] then
            local b = cellAt(x, y, z)
            if b and stepOpen(a, b, d[1], d[2]) and canHold(b) then
              seen[k] = true
              local ob = R.find(b)
              local sb = ob and ob:getModData().twRubble
              nxt[#nxt + 1] = { s = b, fill = (type(sb) == "table" and type(sb.v) == "table") and R.total(sb) or 0 }
            end
          end
        end
      end
      table.sort(nxt, function(p, q) return p.fill < q.fill end)
      ring = {}
      for _, e in ipairs(nxt) do
        ring[#ring + 1] = e.s
        local room = R.CAP - e.fill
        if left > 1e-4 and room > 1e-3 then
          local amt = min(room, left)
          for m, f in pairs(mix) do
            if f * amt > 1e-5 then R.add(e.s, m, f * amt, st.r, st.g, st.b, true) end
          end
          left = left - amt
          moved = moved + amt
        end
      end
    end
  end)
  spreading = false
  if not ok then print("[Collapse] rubble spread: " .. tostring(err)) end
  if moved > 0 then
    -- merkez: akan kadar azalir (seviye ayni kalir - CAP tek kare tepeciginin ustunde; yalniz durum guncellenir)
    local k = (tot - moved) / tot
    for m, v in pairs(st.v) do st.v[m] = v * k end
    local o2 = R.find(sq)
    if o2 then
      o2:getModData().twRubble = st
      if isServer() then o2:transmitModData() end
    end
  end
  return moved
end

--- karedeki moloz nesnesini kaldir; donus: durum (malzeme hacimleri) ya da nil. Grubun kalan kareleri tek kareye doner.
function R.take(sq)
  local o = R.find(sq)
  if not o then return nil end
  local st = o:getModData().twRubble
  sq:transmitRemoveItemFromSquare(o)
  if type(st) ~= "table" then return { v = {} } end
  local g = st.grp
  st.grp = nil
  if g and LAY.groups[g.s] then
    for j = 0, LAY.groups[g.s][2] - 1 do
      for i = 0, LAY.groups[g.s][1] - 1 do
        local s = cellAt(g.x + i, g.y + j, sq:getZ())
        if s and s ~= sq then
          local o2 = R.find(s)
          local st2 = o2 and o2:getModData().twRubble
          if type(st2) == "table" then st2.grp = nil; place(s, st2, o2) end
        end
      end
    end
  end
  return st
end

-- ---------- havada kalmis yiginlarin onarimi (6 Kas) ----------
-- Eski surumun kayitlarinda havada yigin kalmis olabilir (oyuncu oraya ulasamaz, temizleyemez). Kare yuklenirken
-- (chunk yuklemesi sirasinda dunyaya dokunulmaz) sira olusur; tick basina R.FALL_PER_TICK kare indirilir.
R.FALL_PER_TICK = 30
R.fallQ = {}
function R.onLoadSquare(sq)
  if sq:getZ() > 0 and R.find(sq) then R.fallQ[#R.fallQ + 1] = { sq:getX(), sq:getY(), sq:getZ() } end
end
function R.tickFall()
  local q = R.fallQ
  for _ = 1, min(#q, R.FALL_PER_TICK) do
    local e = table.remove(q)
    R.settle(cellAt(e[1], e[2], e[3]))
  end
end
if not isClient() and Events then
  if Events.LoadGridsquare then Events.LoadGridsquare.Add(TW.guarded(R.onLoadSquare)) end
  if Events.OnTick then Events.OnTick.Add(TW.guarded(R.tickFall)) end
end

return R
