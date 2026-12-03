-- Collapse (TilterWreck) - ust kat COKMESI (tek oyunculu ya da sunucu tarafinda).
--
-- Destek: z katindaki bir zemin karesini z-1 katindaki duvarlar tasir. Karenin 3x3 cevresinin kenarlarinda
-- (kendi kenarlari dahil) saglam duvar sayilir. Kirilan duvarlardan ONCE destekli olup SONRA hic duvarsiz kalan
-- kare coker: zemini kendi dokusuyla parcalanir, ustundeki duvarlar parcalanir, mobilya bir kat asagi iner
-- (kap icerigi yere saclir), yerdeki esyalar duser, cati kiremitleri kalkar. Zincir: coken karenin ustu de denetlenir.
-- Genis odalar zaten duvarsiz ortadadir ("once destekli" sarti) -> kendiliginden cokmez.
--
-- BUTUN COKME: yerel kural tek tek kareye bakar; ev buyuk olcude yikilinca catinin / ust katin tamami da gider.
-- Kirilan kenarin ustundeki kat (z+1) bagli bir bilesen olarak bulunur (4 komsu, zemini ya da catisi olan kareler),
-- altindaki (z) kenarlar sayilir: ayakta duvar (alive) / bu oturumda kirilan (lost). Bilesen comer:
--   * alive == 0 (hic tutucu kenar yok), ya da
--   * alive < oran x (alive + lost) (sandbox WholeCollapse, varsayilan %35), ya da
--   * kalan duvarlarin kutusu (+1.5 kare) bilesenin agirlik merkezini icine almiyor (hepsi bir tarafta: konsol).
--   * dis cevre duvarlarinin en az yarisi kirildi (en az 3; 27 Eki - ic bolmeler orani yuksek tutuyordu)
-- (en az 2 kenar kirilmis olmali). Comen bilesen kirilma bolgesinden disa dogru dalga halinde iner (kare basina
-- gecikme uzakliga gore); buyuk bilesende kare basina parca seyreltilir (keep).
require "TilterWreck/World"
require "TilterWreck/Rubble"

local TW = TilterWreck
local D = TW.Data
local floor, max, min, abs = math.floor, math.max, math.min, math.abs

local DELAY_MS = 450        -- duvar gider, destek bir an sonra denetlenir
local WARN_MS = 1200        -- destegi giden kare once gicirdar + tavandan toz dokulur, sonra coker (kacma payi)
local RADIUS = 2

function TW.findFloor(sq)
  if not sq then return nil end
  local f = sq:getFloor()
  if not f then return nil end
  local name = TW.spriteName(f)
  return f, TW.floorInfo(name), name
end

-- MALIYET (26 Eki, buyuk bina yikilirken 9 dakikalik durma): her duvar kirilmasi ust katin bilesenini bastan
-- tariyordu (900 kareye kadar; 900'u asan bilesen taranip atiliyordu) ve her coken kare kendi denetimini aciyordu ->
-- ayni buyuk bilesen kare basina bir kez taranirdi. Onlemler: (1) ayni tick'te vadesi gelen denetimler derinlige gore
-- TEK islemde birlesir, (2) bir islem icindeki duvar sorulari onbellekte (memo; komsu 3x3 bloklar ayni kenarlari
-- tekrar soruyordu), (3) siniri asan bilesenin kareleri CAPPED_MS hatirlanir, yeniden taranmaz, (4) tick basina
-- BUDGET_MS: asilirsa kalan cokme / denetim sonraki tick'e kalir (dalga biraz uzar, donma yok).
local BUDGET_MS = 8
local CAPPED_MS = 10000

--- kenarda saglam duvar var mi (memo verilirse islem boyunca onbellekte)
local function wallQ(memo, cell, x, y, z, side)
  if not memo then
    local s = cell:getGridSquare(x, y, z)
    return s ~= nil and TW.findWall(s, side) ~= nil
  end
  local k = ((x * 65536 + y) * 128 + (z + 32) * 2) + (side == "N" and 0 or 1)
  local r = memo[k]
  if r == nil then
    local s = cell:getGridSquare(x, y, z)
    r = s ~= nil and TW.findWall(s, side) ~= nil
    memo[k] = r
  end
  return r
end
TW.wallQ = wallQ

--- z katindaki (x, y) zemin karesini tasiyan, z-1 katindaki saglam duvar kenari sayisi (3x3 blok kenarlari)
function TW.supportCount(x, y, z, memo)
  local cell = getCell()
  local n = 0
  local lz = z - 1
  for xx = x - 1, x + 2 do
    for yy = y - 1, y + 1 do
      if wallQ(memo, cell, xx, yy, lz, "W") then n = n + 1 end
    end
  end
  for xx = x - 1, x + 1 do
    for yy = y - 1, y + 2 do
      if wallQ(memo, cell, xx, yy, lz, "N") then n = n + 1 end
    end
  end
  return n
end

local function edgeInBlock(e, x, y, z)
  if e.z ~= z - 1 then return false end
  if e.side == "W" then return e.x >= x - 1 and e.x <= x + 2 and e.y >= y - 1 and e.y <= y + 1 end
  return e.x >= x - 1 and e.x <= x + 1 and e.y >= y - 1 and e.y <= y + 2
end

local pending = {}
local doomed = {}           -- "x,y,z" -> { sq, t, depth }: uyarisi verilmis, cokecek kare
local broken = {}           -- kirilan kenarlar (ust duvar sarkmasi + butun cokme sayimi)
TW.brokenEdges = broken
-- 27 Eki: kirilan kenarlar kayda yazilir (global ModData). Onceden yalniz oturum ici tutuluyordu: yarisi yikilmis ev
-- kaydedilip yeniden acilinca eski kiriklar sayilmaz, ust kat "hala tasiniyor" sanilirdi.
function TW.attachBroken()
  if not ModData or not ModData.getOrCreate then return end
  local md = ModData.getOrCreate("TilterWreckBroken")
  if md == broken then return end
  for k, v in pairs(broken) do md[k] = v end
  broken = md
  TW.brokenEdges = md
end
if Events.OnInitGlobalModData then Events.OnInitGlobalModData.Add(TW.attachBroken) end

--- kirilan duvar kenarlari (z katinda) -> z+1 katindaki zeminleri biraz sonra denetle
function TW.afterBreak(edges, depth)
  if isClient() or not edges or #edges == 0 or not TW.sandbox("StructuralCollapse", true) then return end
  -- 30 Eki: deger = kenarin agirligi (Demolish TW.edgeWeight: ic bolme 0.25, digerleri 1; eski kayitta true = 1)
  for _, e in ipairs(edges) do broken[TW.edgeKey(e.x, e.y, e.z, e.side)] = TW.edgeWeight and TW.edgeWeight(e) or 1 end
  -- binanin toplam hasari (Demolish.lua: esik asilinca bina kendiliginden yikilir)
  if TW.noteDamage then TW.noteDamage(edges) end
  pending[#pending + 1] = { t = getTimestampMs() + DELAY_MS, edges = edges, depth = depth }
end

local function isRoof(o)
  local name = TW.spriteName(o)
  if not name then return false end
  if string.find(name, "roofs_", 1, true) == 1 or string.find(name, "walls_exterior_roofs", 1, true) == 1 then return true end
  local p = o:getSprite():getProperties()
  return p:has("RoofGroup")
end
TW.isRoof = isRoof

local function roofEvent(x, y, z, name, n, keep)
  if name and TW.roofInfo(name) then
    local count = min(9, 3 + n * 2)
    if keep and keep < 1 then count = max(1, floor(count * keep + 0.5)) end
    TW.dispatch({ kind = "roof", x = x, y = y, z = z, sprite = name, count = count, seed = ZombRand(1, 2000000000) })
  end
end

--- karedeki cati nesneleri (kiremit, kalkan duvari)
local function roofsOn(sq)
  local out = {}
  if not sq then return out end
  local objs = sq:getObjects()
  for i = objs:size() - 1, 0, -1 do
    local o = objs:get(i)
    if not instanceof(o, "IsoWorldInventoryObject") and isRoof(o) then out[#out + 1] = o end
  end
  return out
end
TW.roofsOn = roofsOn

--- yalniz catisi olan kare (tek katli evin cati kati): kiremitler parcalanip asagi duser, ustundeki cati da (egimli
-- catilar iki kata yayilir). donus: coktu mu
function TW.collapseRoof(sq, depth, opt)
  if not sq or not TW.allowed(sq) then return false end      -- 19 Kas: safehouse (World.lua TW.allowed)
  local list = roofsOn(sq)
  if #list == 0 then return false end
  local x, y, z = sq:getX(), sq:getY(), sq:getZ()
  local name = nil
  for _, o in ipairs(list) do
    local nm = TW.spriteName(o)
    if not name and TW.roofInfo(nm) then name = nm end
    sq:transmitRemoveItemFromSquare(o)
  end
  TW.recalc(sq)
  if TW.Rubble then TW.Rubble.settle(sq) end
  roofEvent(x, y, z, name, #list, opt and opt.keep)
  addSound(nil, x, y, z, 30, 50)
  if (depth or 0) < 3 then
    local up = getCell():getGridSquare(x, y, z + 1)
    if up and not TW.findFloor(up) then TW.collapseRoof(up, (depth or 0) + 1, opt) end
  end
  return true
end

-- ---------- coken kattaki esyalar ve merdiven (27 Eki): gercekci kayip ----------
-- Mobilya / cihaz FURN_SMASH yuzde ihtimalle parcalanir (kendi rengiyle), digerleri bir kat asagi iner. Kap icerigi ve
-- yerdeki esyalar kirilganliga gore kurtulur: cam / porselen cogu kez kirilir (yerine bazen kirik cam), elektronik
-- cogunlukla bozulur, digerleri cogu kez kurtulur; parcalanan mobilyanin icindekiler daha az sansli. ZombRand (oyun RNG).
TW.FURN_SMASH = 50
local FRAGILE = { "Bottle", "Glass", "Jar", "Mirror", "Plate", "Mug", "Cup", "Bowl", "Vase", "Lamp", "Bulb" }
local ELECTRIC = { "Radio", "TV", "Television", "Phone", "Laptop", "Computer", "Microwave", "Console" }
local GENERIC = { mat = "wood", r = 0.55, g = 0.45, b = 0.35 }
local APPLIANCE = { mat = "metal", r = 0.75, g = 0.75, b = 0.72 }
local function hasWord(s, list)
  for _, w in ipairs(list) do if string.find(s, w, 1, true) then return true end end
  return false
end

--- esya dususten kurtulur mu (factor < 1: parcalanan mobilyanin icinden). donus: kurtuldu, cam mi
function TW.itemSurvives(it, factor)
  local t = it and it:getType() or ""
  local p = 70
  local glass = hasWord(t, FRAGILE)
  if glass then p = 20 elseif hasWord(t, ELECTRIC) then p = 35 end
  return ZombRand(100) < p * (factor or 1), glass
end

--- esyayi alt kata birak (ya da kirilsin). donus: dunyaya eklenen esya ya da nil
local function dropItem(below, it, factor, ox, oy)
  -- 6 Kas: alt kat da bossa esya havada kalmaz
  if below and TW.Rubble then below = TW.Rubble.land(below) or below end
  local ok, glass = TW.itemSurvives(it, factor)
  if ok then return below:AddWorldInventoryItem(it, ox or ZombRand(20, 80) / 100, oy or ZombRand(20, 80) / 100, 0, true) end
  if glass and ZombRand(2) == 0 then below:AddWorldInventoryItem("Base.BrokenGlass", ZombRand(20, 80) / 100, ZombRand(20, 80) / 100, 0, true) end
  return nil
end
TW.dropItem = dropItem

local function isStairs(o) return o ~= nil and o.isStairsObject ~= nil and o:isStairsObject() end
-- merdiven setinin bayraksiz parcalari (direk / yan destek: fixtures_stairs_01_6, 7, 14, 15 ...) - hattin cevresinde.
-- 28 Eki (C.57 tekrar): baska setlerdeki merdiven parcalari da (adinda "stairs" gecen her sprite)
local function isStairPart(name) return name ~= nil and string.find(name, "stairs", 1, true) ~= nil end
TW.isStairs = isStairs
TW.isStairPart = isStairPart

--- nesneyi kendi rengiyle parcala (veride yoksa genel ahsap / cihazsa metal)
local function smashObject(s, o, name, z)
  local info = TW.furnInfo(name) or (name and string.find(name, "appliances", 1, true) and APPLIANCE) or GENERIC
  local mates = TW.gridMates and TW.gridMates(o)
  s:transmitRemoveItemFromSquare(o)
  TW.recalc(s)
  TW.dispatch({ kind = "furn", x = s:getX(), y = s:getY(), z = z, sprite = name, info = info,
    vx = (ZombRand(100) - 50) / 40, vy = 0, vz = (ZombRand(100) - 50) / 40, seed = ZombRand(1, 2000000000), count = 6 })
  if mates then TW.smashMates(mates, 0.6) end
end
TW.smashObject = smashObject

--- coken zeminin altindaki (z katindaki) merdivenler: 3x3 cevrede bulunan basamaklar + hatlari (yon boyunca 3 kare)
--- parcalanir. Ayni kare 3 sn icinde bir daha taranmaz (butun cokmede yuzlerce kare). donus: parcalanan basamak
local stairsSeen = {}
function TW.destroyStairs(x, y, z)
  local cell = getCell()
  local now = getTimestampMs()
  local found, seen = {}, {}
  local function scan(xx, yy)
    local k = (xx * 65536 + yy) * 64 + z + 32
    if seen[k] or (stairsSeen[k] or 0) > now then return end
    seen[k] = true
    stairsSeen[k] = now + 3000
    local s = cell:getGridSquare(xx, yy, z)
    local objs = s and s:getObjects()
    if not objs then return end
    for i = objs:size() - 1, 0, -1 do
      local o = objs:get(i)
      if isStairs(o) then found[#found + 1] = { s = s, o = o, north = o:isStairsNorth() }
      elseif isStairPart(TW.spriteName(o)) then found[#found + 1] = { s = s, o = o, part = true } end
    end
  end
  for dx = -1, 1 do for dy = -1, 1 do scan(x + dx, y + dy) end end
  local i = 1
  while i <= #found do
    local f = found[i]
    local sx, sy = f.s:getX(), f.s:getY()
    if not f.part then
      -- hat boyunca 3 kare + hattin iki yani (direk / korkuluk yanda durur)
      for d = -3, 3 do
        if f.north then scan(sx, sy + d); scan(sx - 1, sy + d); scan(sx + 1, sy + d)
        else scan(sx + d, sy); scan(sx + d, sy - 1); scan(sx + d, sy + 1) end
      end
    end
    i = i + 1
  end
  local n = 0
  for _, f in ipairs(found) do
    -- 19 Kas: safehouse icindeki basamak / direk kalir
    if TW.allowed(f.s) then
      smashObject(f.s, f.o, TW.spriteName(f.o), z)
      TW.recalc(f.s)
      n = n + 1
    end
  end
  return n
end

TW.CRUSH = 60
function TW.crushBelow(s, z, factor)
  if not TW.allowed(s) then return 0 end
  local objs = s:getObjects()
  local list = {}
  for i = objs:size() - 1, 0, -1 do
    local o = objs:get(i)
    local name = TW.spriteName(o)
    if o ~= s:getFloor() and name and not instanceof(o, "IsoWorldInventoryObject") and not TW.wallInfo(name) and not isRoof(o)
      and not (TW.Rubble and TW.Rubble.isRubble(o)) and not isStairs(o) and not isStairPart(name)
      and (TW.furnInfo(name) or o:getContainer() or string.find(name, "furniture", 1, true) or string.find(name, "appliances", 1, true)) then
      list[#list + 1] = { o = o, name = name }
    end
  end
  local n = 0
  for _, e in ipairs(list) do
    if ZombRand(100) < TW.CRUSH then
      local c = e.o:getContainer()
      if c then
        local items = c:getItems()
        for i = items:size() - 1, 0, -1 do
          local it = items:get(i)
          c:Remove(it)
          dropItem(s, it, 0.6 * (factor or 1))
        end
      end
      smashObject(s, e.o, e.name, z)
      n = n + 1
    end
  end
  if n > 0 then TW.recalc(s) end
  return n
end

--- bir zemin karesini cokert (z = zeminin kati >= 1). donus: coktu mu
function TW.collapseSquare(sq, depth, opt)
  -- 19 Kas (Minidoracat: gulle / ekskavator / yapisal cokme safehouse katini indiriyordu): alt seviyede denetim
  if not sq or not TW.allowed(sq) then return false end
  local fobj, info, fname = TW.findFloor(sq)
  if not fobj or sq:getZ() < 1 then return false end
  local x, y, z = sq:getX(), sq:getY(), sq:getZ()
  local below = getCell():getGridSquare(x, y, z - 1)
  local walls = {}
  local itf = opt and opt.itemFactor or 1   -- esya kurtulma carpani (yikim sarji: 0 = hicbiri kurtulmaz)
  -- 1) bu karedeki duvarlar (zemin gidince ayakta kalamaz): yavas, asagi dogru parcalanir
  for _, side in ipairs({ "N", "W" }) do
    local r = TW.removeWall(sq, side)
    if r then
      local ev = TW.eventFor(sq, side, r.sprite, { dir = { ZombRand(-100, 101) / 100, ZombRand(-100, 101) / 100 }, speed = 1.2, power = 0.6, iv = 1.4 })
      ev.window = r.window; ev.door = r.door; ev.extra = r.extra; ev.noCollapse = true
      TW.dispatch(ev)
      walls[#walls + 1] = { x = x, y = y, z = z, side = side }
    end
  end
  -- 1b) 28 Eki (C.58 resim): dogu / guney dis duvari KOMSU karenin kenarindadir (x+1 karesinin W, y+1 karesinin N
  --     kenari). O kare katin disindadir (zemini yok) -> hic cokmez, duvar havada kaliyordu. Zeminsiz komsunun bu
  --     kareye bakan duvari da gider.
  for _, nb in ipairs({ { 1, 0, "W" }, { 0, 1, "N" } }) do
    local ns = getCell():getGridSquare(x + nb[1], y + nb[2], z)
    if ns and not TW.findFloor(ns) then
      local r = TW.removeWall(ns, nb[3])
      if r then
        local ev = TW.eventFor(ns, nb[3], r.sprite, { dir = { ZombRand(-100, 101) / 100, ZombRand(-100, 101) / 100 }, speed = 1.2, power = 0.6, iv = 1.4 })
        ev.window = r.window; ev.door = r.door; ev.extra = r.extra; ev.noCollapse = true
        TW.dispatch(ev)
        walls[#walls + 1] = { x = x + nb[1], y = y + nb[2], z = z, side = nb[3] }
      end
    end
  end
  -- 2) kalan nesneler: cati kalkar, mobilya bir kat asagi (kap icerigi yere), digerleri kalkar
  local objs = sq:getObjects()
  local list = {}
  local roofName, roofN = nil, 0
  if isRoof(fobj) then roofName, roofN = fname, 1 end
  for i = objs:size() - 1, 0, -1 do
    local o = objs:get(i)
    if o ~= fobj and not instanceof(o, "IsoWorldInventoryObject") then list[#list + 1] = o end
  end
  local RB = TW.Rubble
  for _, o in ipairs(list) do
    local name = TW.spriteName(o)
    local roof = isRoof(o)
    if roof then
      roofN = roofN + 1
      if not roofName and TW.roofInfo(name) then roofName = name end
    end
    if RB and RB.isRubble(o) then
      -- bu kattaki moloz yigini bir kat asagi iner (malzeme hacimleri + renk)
      local st = RB.take(sq)
      if st and below then
        for m, v in pairs(st.v or {}) do RB.add(below, m, v, st.r, st.g, st.b, true) end
      end
    elseif isStairs(o) then
      smashObject(sq, o, name, z)
    else
      -- smashAll (Demolish.lua yikimi): hepsi parcalanir, asagi tasinmaz (alt kat zaten temizlendi)
      local smash = not roof and not TW.wallInfo(name) and ((opt and opt.smashAll) or ZombRand(100) < TW.FURN_SMASH)
      local container = o:getContainer()
      if container and below then
        local items = container:getItems()
        for i = items:size() - 1, 0, -1 do
          local it = items:get(i)
          container:Remove(it)
          dropItem(below, it, (smash and 0.6 or 1) * itf)
        end
      end
      if smash then
        smashObject(sq, o, name, z)
      else
        sq:transmitRemoveItemFromSquare(o)
        if name and below and not roof and not below:isSolid() and not TW.wallInfo(name) then
          local n = IsoObject.getNew(below, name, nil, false)
          if n then below:transmitAddObjectToSquare(n, -1) end
        end
      end
    end
  end
  -- 3) yerdeki esyalar: bir kat asagi, kirilganliga gore bir kismi kirilir (tek oyunculuda istemci fizikle dusurur)
  local wobs = sq:getWorldObjects()
  local items = {}
  for i = wobs:size() - 1, 0, -1 do items[#items + 1] = wobs:get(i) end
  for _, wo in ipairs(items) do
    local it = wo:getItem()
    local ox, oy = wo:getOffX(), wo:getOffY()
    sq:transmitRemoveItemFromSquare(wo)
    if below and it then
      local added = dropItem(below, it, itf, ox, oy)
      if TW.fallItem and added then TW.fallItem(added, z) end
    end
  end
  -- 3b) alttaki merdiven (bu kata cikan): hattiyla parcalanir
  if below then TW.destroyStairs(x, y, z - 1) end
  -- 3c) alttaki karedeki mobilya / cihaz: dusen zeminin altinda CRUSH yuzde ihtimalle ezilir (icindekiler yere,
  --     kirilganliga gore); duvar, zemin, cati, moloz, merdiven haric
  if below then TW.crushBelow(below, z - 1, itf) end
  -- 4) zemin: kendi dokusuyla parcalanir
  sq:transmitRemoveItemFromSquare(fobj)
  TW.recalc(sq)
  if below then TW.recalc(below) end
  if info then
    TW.dispatch({ kind = "floor", x = x, y = y, z = z, sprite = fname, seed = ZombRand(1, 2000000000), keep = opt and opt.keep })
    -- MP: istemcinin parcalari yerel; kalici molozu sunucu yazar (tek oyunculuda parcalar oturunca yigina doner)
    if isServer() and below and RB then RB.add(below, info.mat, 0.05 * TW.rubbleScale(), RB.colorOf("TWG_", info.face)) end
  end
  if roofN > 0 then roofEvent(x, y, z, roofName, roofN, opt and opt.keep) end
  addSound(nil, x, y, z, 40, 70)
  -- 5) zincir: bu karenin ustundeki kat
  if depth < 3 and #walls > 0 and not (opt and opt.noChain) then TW.afterBreak(walls, depth + 1) end
  return true
end

-- ust duvar sarkmasi: kirilan kenarin ustundeki (z+1) duvar, altindaki kenar VE hattaki bir komsusu kirilmissa
-- (en az 2 kenarlik aciklik) duser - tek kenarlik delik lento gibi tasinir. Asagi dogru, yavas parcalanir; zincir
-- olarak onun ustu de denetlenir.
-- 30 Eki: deger agirlik sayisi da olabilir (true = eski kayit)
local function isBroken(x, y, z, side) return broken[TW.edgeKey(x, y, z, side)] ~= nil end

local function upperWalls(p)
  local cell = getCell()
  local fell = {}
  local seen = {}
  for _, e in ipairs(p.edges) do
    local uz = e.z + 1
    for k = -1, 1 do
      local x, y = e.x, e.y
      if e.side == "N" then x = x + k else y = y + k end
      local key = TW.edgeKey(x, y, uz, e.side)
      if not seen[key] and isBroken(x, y, e.z, e.side) then
        seen[key] = true
        local ax, ay, bx, by = x - 1, y, x + 1, y
        if e.side == "W" then ax, ay, bx, by = x, y - 1, x, y + 1 end
        if isBroken(ax, ay, e.z, e.side) or isBroken(bx, by, e.z, e.side) then
          local usq = cell:getGridSquare(x, y, uz)
          local r = usq and TW.removeWall(usq, e.side)
          if r then
            local ev = TW.eventFor(usq, e.side, r.sprite, { dir = { ZombRand(-100, 101) / 100, ZombRand(-100, 101) / 100 }, speed = 1.0, power = 0.5, iv = 0.3 })
            ev.window = r.window; ev.door = r.door; ev.extra = r.extra; ev.noCollapse = true; ev.noSpread = true
            TW.dispatch(ev)
            fell[#fell + 1] = { x = x, y = y, z = uz, side = e.side }
          end
        end
      end
    end
  end
  return fell
end
TW.upperWalls = upperWalls

-- ---------- butun cokme ----------
local WHOLE_MAX = 600       -- en buyuk bilesen (kare); fazlasi bina degil mahalle - degerlendirilmez
local WAVE_MS = 70          -- dalga: kirilma bolgesinden uzaklik (kare) basina gecikme
local WAVE_MAX_MS = 3000
local MARGIN = 1.5          -- kalan duvar kutusu bu kadar genisletilir (agirlik merkezi icinde mi)
local NB = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local function hasDeck(sq) return sq ~= nil and (TW.findFloor(sq) ~= nil or #roofsOn(sq) > 0) end

--- z katinda sq0'dan baslayan bagli bilesen (zemini ya da catisi olan kareler, 4 komsu). donus: liste, sinir asildi mi
function TW.deckComponent(sq0)
  local cell = getCell()
  local z = sq0:getZ()
  local out, seen = {}, {}
  local stack = { sq0 }
  seen[sq0:getX() * 65536 + sq0:getY()] = true
  while #stack > 0 do
    local sq = table.remove(stack)
    out[#out + 1] = sq
    if #out >= WHOLE_MAX then return out, true end
    local x, y = sq:getX(), sq:getY()
    for _, o in ipairs(NB) do
      local nx, ny = x + o[1], y + o[2]
      local k = nx * 65536 + ny
      if not seen[k] then
        seen[k] = true
        local n = cell:getGridSquare(nx, ny, z)
        if hasDeck(n) then stack[#stack + 1] = n end
      end
    end
  end
  return out, false
end

--- bilesenin altindaki (z-1) kenarlar: her karenin N / W kenari + dogu / guney siniri.
-- donus: { alive, lost, box = {x0, y0, x1, y1} (ayakta duvarlarin orta noktalari), lx, ly (kirilanlarin ortasi) }
function TW.deckSupport(list, z, memo)
  local cell = getCell()
  local lz = z - 1
  local seen = {}
  local r = { alive = 0, lost = 0, extAlive = 0, extLost = 0 }
  -- dis cevre: bilesenin bir yaninda olup diger yaninda olmadigi kenar (kat sinirindaki dis duvar)
  local inside = {}
  for _, sq in ipairs(list) do inside[sq:getX() * 65536 + sq:getY()] = true end
  local function outer(x, y, side)
    local a = inside[x * 65536 + y] == true
    local b = side == "N" and inside[x * 65536 + y - 1] == true or (side == "W" and inside[(x - 1) * 65536 + y] == true)
    return a ~= b
  end
  local x0, y0, x1, y1 = 1e9, 1e9, -1e9, -1e9
  local sx, sy = 0, 0
  local function edge(x, y, side)
    local k = TW.edgeKey(x, y, lz, side)
    if seen[k] then return end
    seen[k] = true
    local mx, my = x + (side == "N" and 0.5 or 0), y + (side == "W" and 0.5 or 0)
    local ext = outer(x, y, side)
    if wallQ(memo, cell, x, y, lz, side) then
      r.alive = r.alive + 1
      if ext then r.extAlive = r.extAlive + 1 end
      if mx < x0 then x0 = mx end
      if mx > x1 then x1 = mx end
      if my < y0 then y0 = my end
      if my > y1 then y1 = my end
    elseif broken[k] then
      -- 30 Eki: ic bolme agirligiyla (Demolish TW.edgeWeight) - sokulen bolmeler kati dusurmez
      local w = type(broken[k]) == "number" and broken[k] or 1
      r.lost = r.lost + w
      if ext then r.extLost = r.extLost + 1 end
      sx, sy = sx + mx * w, sy + my * w
    end
  end
  for _, sq in ipairs(list) do
    local x, y = sq:getX(), sq:getY()
    edge(x, y, "N"); edge(x, y, "W"); edge(x + 1, y, "W"); edge(x, y + 1, "N")
  end
  if r.alive > 0 then r.box = { x0, y0, x1, y1 } end
  if r.lost > 0 then r.lx, r.ly = sx / r.lost, sy / r.lost end
  return r
end

--- bilesen comer mu? donus: neden ("none" / "ratio" / "side") ya da nil
function TW.deckFalls(list, sup, pct)
  if sup.lost < 2 or pct <= 0 then return nil end
  if sup.alive == 0 then return "none" end
  if sup.alive < pct / 100 * (sup.alive + sup.lost) then return "ratio" end
  -- 27 Eki: dis duvarlarin en az yarisi kirildiysa ic duvarlar kati tek basina tasimaz (ic bolmeler orani yuksek
  -- tutuyordu, iki katli evin ust kati cokmuyordu). Yalniz kirildigi bilinen kenar sayilir (sacak / balkon kenari degil).
  if (sup.extLost or 0) >= 3 and sup.extLost >= (sup.extAlive or 0) then return "outer" end
  local cx, cy = 0, 0
  for _, sq in ipairs(list) do cx, cy = cx + sq:getX() + 0.5, cy + sq:getY() + 0.5 end
  cx, cy = cx / #list, cy / #list
  local b = sup.box
  if cx < b[1] - MARGIN or cx > b[3] + MARGIN or cy < b[2] - MARGIN or cy > b[4] + MARGIN then return "side" end
  return nil
end

--- comen bilesen: her kare uyarili listeye, kirilma bolgesinden uzakliga gore gecikmeyle (dalga)
local function doomComponent(list, sup, why, depth)
  local now = getTimestampMs()
  local lx, ly = sup.lx or list[1]:getX(), sup.ly or list[1]:getY()
  -- buyuk bilesen: kare basina parca seyrelir (40 kareye kadar tam, 160 karede ~1/4)
  local keep = max(0.25, min(1, 40 / #list))
  local opt = { keep = keep }
  local n, creaks = 0, 0
  for _, sq in ipairs(list) do
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    local key = x .. "," .. y .. "," .. z
    if not doomed[key] then
      local dist = math.sqrt((x + 0.5 - lx) ^ 2 + (y + 0.5 - ly) ^ 2)
      doomed[key] = { x = x, y = y, z = z, t = now + WARN_MS + min(WAVE_MAX_MS, dist * WAVE_MS), depth = depth, force = true, opt = opt }
      n = n + 1
      -- uyari: kirilma bolgesine yakin birkac karede gicirti + tavandan toz
      if dist < 3 and creaks < 3 then
        creaks = creaks + 1
        TW.dispatch({ kind = "creak", x = x, y = y, z = z })
      end
    end
  end
  if TW.log then TW.log("butun cokme (" .. why .. "): " .. n .. " kare, ayakta " .. sup.alive .. " / kirik " .. sup.lost .. " kenar, seyrek " .. string.format("%.2f", keep)) end
  -- 28 Eki: kat / cati butunuyle cokunce binanin geri kalani da (alt kat duvarlari, direkler, sacak) yikilir (Demolish.lua)
  if n > 0 and TW.onWholeCollapse then TW.onWholeCollapse(list, lx, ly, WARN_MS + WAVE_MAX_MS) end
  return n
end

--- adaylarin bilesenlerini degerlendir (her bilesen bir kez). donus: comen kare sayisi
local cappedT = {}          -- kare -> zaman: siniri asan bilesene ait (bu sureye kadar yeniden taranmaz)
TW.cappedT = cappedT
local function capKey(x, y, z) return (x * 65536 + y) * 64 + z + 32 end

function TW.wholeCheck(cand, depth, memo)
  local pct = TW.sandbox("WholeCollapse", 35)
  if pct <= 0 then return 0 end
  local done = {}
  local total = 0
  local now = getTimestampMs()
  for _, sq in ipairs(cand) do
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    local k = x * 65536 + y
    if not done[k] and not doomed[x .. "," .. y .. "," .. z] and not ((cappedT[capKey(x, y, z)] or 0) > now) then
      local list, capped = TW.deckComponent(sq)
      for _, s in ipairs(list) do done[s:getX() * 65536 + s:getY()] = true end
      if capped then
        for _, s in ipairs(list) do cappedT[capKey(s:getX(), s:getY(), z)] = now + CAPPED_MS end
      else
        local sup = TW.deckSupport(list, sq:getZ(), memo)
        local why = TW.deckFalls(list, sup, pct)
        if why then total = total + doomComponent(list, sup, why, depth) end
      end
    end
  end
  return total
end

local function process(p)
  local cell = getCell()
  local memo = {}
  local fell = upperWalls(p)
  if #fell > 0 then
    if TW.log then TW.log("ust duvar sarkti: " .. #fell .. " kenar") end
    if (p.depth or 0) < 2 then TW.afterBreak(fell, (p.depth or 0) + 1) end
  end
  local seen = {}
  local cand = {}
  for _, e in ipairs(p.edges) do
    for xx = e.x - RADIUS, e.x + RADIUS do
      for yy = e.y - RADIUS, e.y + RADIUS do
        local k = xx .. "," .. yy .. "," .. (e.z + 1)
        if not seen[k] then
          seen[k] = true
          local sq = cell:getGridSquare(xx, yy, e.z + 1)
          if sq and (TW.findFloor(sq) or #roofsOn(sq) > 0) then cand[#cand + 1] = sq end
        end
      end
    end
  end
  -- once butun: bilesen comuyorsa tum kareleri dalgaya girer (yerel kural ayni kareleri bir daha isaretlemez)
  TW.wholeCheck(cand, p.depth or 0, memo)
  local warned = 0
  for _, sq in ipairs(cand) do
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    local after = TW.supportCount(x, y, z, memo)
    if after == 0 then
      local before = 0
      for _, e in ipairs(p.edges) do if edgeInBlock(e, x, y, z) then before = before + 1 end end
      local key = x .. "," .. y .. "," .. z
      if before > 0 and not doomed[key] then
        doomed[key] = { x = x, y = y, z = z, t = getTimestampMs() + WARN_MS, depth = p.depth or 0 }
        -- uyari: her ikinci karede (ses / toz kalabalik olmasin)
        warned = warned + 1
        if warned % 2 == 1 then TW.dispatch({ kind = "creak", x = x, y = y, z = z }) end
      end
    end
  end
end

-- uyari suresi dolan kare: destek hala yoksa coker (arada onarim / yeni duvar olduysa durur)
local function processDoomed(now, t0)
  local due = {}
  for k, d in pairs(doomed) do if now >= d.t then due[#due + 1] = k end end
  -- erken vadeli once (dalga sirasi); butce asilirsa kalanlar sonraki tick
  table.sort(due, function(a, b) return doomed[a].t < doomed[b].t end)
  for _, k in ipairs(due) do
    if getTimestampMs() - t0 > BUDGET_MS then return end
    local d = doomed[k]
    doomed[k] = nil
    -- 6 Kas: kare yeniden alinir. Oyuncu uzaklasip chunk bosaldiysa eski nesnenin chunk'i null olur, nesne kaldirmak
    -- vanilla'da NPE atar (PathfindNative.squareChanged). Yuklu degilse bu kare cokmez.
    local sq = getCell():getGridSquare(d.x, d.y, d.z)
    -- butun cokme (force): bilesen karari verildi, kare kendi destegine bakilmadan iner
    if sq and (d.force or TW.supportCount(d.x, d.y, d.z) == 0) then
      if TW.findFloor(sq) then TW.collapseSquare(sq, d.depth, d.opt) elseif #roofsOn(sq) > 0 then TW.collapseRoof(sq, 0, d.opt) end
    end
  end
end

local function onTick()
  TW.busy = 0
  local now = getTimestampMs()
  local t0 = now
  processDoomed(now, t0)
  if #pending > 0 then
    local keep = {}
    local groups = {}
    for _, p in ipairs(pending) do
      if now >= p.t then
        local d = p.depth or 0
        local g = groups[d]
        if not g then g = { edges = {}, depth = d }; groups[d] = g end
        for _, e in ipairs(p.edges) do g.edges[#g.edges + 1] = e end
      else
        keep[#keep + 1] = p
      end
    end
    pending = keep
    for d = 0, 8 do
      local g = groups[d]
      if g then
        if getTimestampMs() - t0 > BUDGET_MS then
          g.t = now
          pending[#pending + 1] = g
        else
          process(g)
        end
      end
    end
  end
  TW.perfCollapse = (TW.perfCollapse or 0) + (getTimestampMs() - t0)
end
TW.collapseSquare = TW.guarded(TW.collapseSquare)
TW.collapseRoof = TW.guarded(TW.collapseRoof)
Events.OnTick.Add(onTick)

return TW
