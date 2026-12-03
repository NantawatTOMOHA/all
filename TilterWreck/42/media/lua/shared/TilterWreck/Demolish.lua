-- Collapse (TilterWreck) - BUTUN YIKIM (28 Eki): bina haritadan tamamen silinir (tek oyunculu ya da sunucu).
-- Uc tetik:
--   sarj      : yikim sarji (TilterWreck.DemolitionCharge, vanilla kumandali tuzak: yerlestir + kumandaya bagla +
--               tetikle) destek noktalarinin en az 3/4 unde 1.2 sn icinde patlarsa -> hizli, sira sira; HICBIR esya kurtulmaz
--   kararsiz  : (29 Eki, C.65 istegi) binanin UnstableWalls (varsayilan 7) duvar kenari kirildiysa bina KARARSIZ olur:
--               UnstableTime (120 sn) boyunca catirdar, tavandan toz dokulur, rastgele duvarlar teker teker patlar.
--               Bu sirada UnstableBursts (4-5) duvar daha giderse (kendiliginden ya da oyuncu kirarsa) bina rastgele
--               yerlerden yavas yavas tamamen yikilir.
--   butun     : ust kat / cati butunuyle coktuyse (Collapse.lua doomComponent) -> geri kalani da iner
-- Yikim alani: BuildingDef siniri + 2 kare (sacak, veranda diregi, dogu / guney dis duvari komsu karede), zemin katindan
-- cati katina. Her kare dalga ile (kaynaktan uzaklik + kat) islenir: ust katlarda zemin coker (Collapse.collapseSquare,
-- mobilya hep parcalanir - asagi tasinmaz), duvarlar parcalanir, cati kalkar, kalan her nesne (perde, dolap, anten,
-- merdiven) gider. Zemin katinin zemini topraga doner (sandbox RazeGround; hali / leke de gider). Komsu binanin karesi,
-- sinir disindaki cit / sokak lambasi / agac dokunulmaz.
-- ACIK ALAN (29 Eki, ic karanlik): yikim bitince binanin kareleri odasindan cikar (setRoomID(-1) -> getRoom /
-- getBuildingDef nil; RecalcProperties: oda yok + cati yok -> exterior bayragi; isik chunk'i yeniden kurulur: gun isigi,
-- yagmur). Oda kimligi kayda yazilmaz (haritadan gelir) -> yuklenen her karede yeniden uygulanir (LoadGridsquare).
require "TilterWreck/Collapse"

local TW = TilterWreck
local floor, max, min, sqrt, abs = math.floor, math.max, math.min, math.sqrt, math.abs

TW.CHARGE = "TilterWreck.DemolitionCharge"
TW.CHARGE_POWER = 120          -- sarjin ExplosionPower'i (tuzak esyasi okunamazsa yedek tanima)
TW.CHARGE_SHARE = 0.75         -- destek noktalarinin bu kadari sarjli patlamali
-- 1 Kas: yikim sarji yerine gecen esyalar (propan sarji da destek noktasini sayar)
TW.PROPANE = "TilterWreck.PropaneCharge"
TW.CHARGE_TYPES = { [TW.CHARGE] = true, [TW.PROPANE] = true }
function TW.isChargeType(t) return t ~= nil and TW.CHARGE_TYPES[t] == true end
local MARGIN = 2
local BUDGET_MS = 6
local SQ_PER_TICK = 8          -- tick basina dolu kare (bos kare sayilmaz)
local FX_PER_SQ = 3            -- kare basina en fazla parca olayi (kalanlar sessizce kalkar)
local SWEEP_MS = 1500          -- dalga bitince son supurme gecisi bu kadar sonra (ust kattan dusenler oturur)
local SIDES = { "N", "W" }

-- warn: ilk kareye kadar bekleme, wave: kaynaktan kare basina gecikme, level: kat basina, items: esya kurtulma carpani,
-- top: ust kattan baslar (cati once coker) / alttan (sarj: once tasiyicilar gider)
-- scatter: kare basina rastgele ek gecikme (ms) - kararsiz bina rastgele yerlerden iner
local MODES = {
  charge   = { warn = 400,  wave = 110, level = 350, items = 0, keep = 0.5, top = false },
  fatigue  = { warn = 6000, wave = 260, level = 900, items = 1, keep = 0.4, top = true, creak = true },
  unstable = { warn = 1500, wave = 180, level = 900, items = 1, keep = 0.4, top = true, creak = true, scatter = 6000 },
  whole    = { warn = 0,    wave = 160, level = 500, items = 1, keep = 0.4, top = true },
}
TW.RAZE_MODES = MODES

function TW.defKey(def) return def:getX() .. "," .. def:getY() .. "," .. def:getW() .. "," .. def:getH() end

-- yikilmis binalar (kayitta): anahtar -> { x0, y0, x1, y1, z0, z1 } (28 Eki kayitlarinda true: alan bilinmez).
-- Bir daha hasar denetimine / yikima girmez; alan kayitliysa kareleri acik alan olarak yuklenir.
local razed = {}
local razedList = {}
TW.razedList = razedList
-- 9 Kas (Workshop Minidoracat: "her yuklenen karede butun liste taraniyor"): alanlar RAZE_CELL karelik hucrelere
-- dizinlenir; yuklenen kare yalniz kendi hucresinin listesine bakar (liste buyudukce maliyet sabit kalir).
local RAZE_CELL = 16
local razedGrid = {}
TW.razedGrid = razedGrid
local function gridKey(cx, cy) return cx * 65536 + cy end
local function rebuildList()
  for i = #razedList, 1, -1 do razedList[i] = nil end
  for k in pairs(razedGrid) do razedGrid[k] = nil end
  for k, v in pairs(razed) do
    if type(v) == "table" and v[1] then
      local r = { v[1], v[2], v[3], v[4], v[5], v[6], key = k }
      razedList[#razedList + 1] = r
      for cx = math.floor(r[1] / RAZE_CELL), math.floor(r[3] / RAZE_CELL) do
        for cy = math.floor(r[2] / RAZE_CELL), math.floor(r[4] / RAZE_CELL) do
          local gk = gridKey(cx, cy)
          local l = razedGrid[gk]
          if not l then l = {}; razedGrid[gk] = l end
          l[#l + 1] = r
        end
      end
    end
  end
end
function TW.attachRazed()
  if not ModData or not ModData.getOrCreate then return end
  local md = ModData.getOrCreate("TilterWreckRazed")
  if md ~= razed then
    for k, v in pairs(razed) do md[k] = v end
    razed = md
  end
  rebuildList()
  if isClient() and ModData.request then ModData.request("TilterWreckRazed") end
end
if Events.OnInitGlobalModData then Events.OnInitGlobalModData.Add(TW.attachRazed) end
function TW.isRazed(def) return razed[TW.defKey(def)] ~= nil end

--- (x, y, z) cevresindeki (r kare) bina: once karenin kendisi, sonra halka halka
function TW.defNear(x, y, z, r)
  local cell = getCell()
  for d = 0, r do
    for dx = -d, d do
      for dy = -d, d do
        if max(abs(dx), abs(dy)) == d then
          local s = cell:getGridSquare(x + dx, y + dy, z)
          local def = s and s:getBuildingDef()
          if def then return def end
        end
      end
    end
  end
  return nil
end

-- ---------- tek kareyi temizle ----------
local function bigThing(o, name)
  return TW.furnInfo(name) ~= nil or o:getContainer() ~= nil or string.find(name, "furniture", 1, true) ~= nil
    or string.find(name, "appliances", 1, true) ~= nil or string.find(name, "fixtures", 1, true) ~= nil
    or string.find(name, "location", 1, true) ~= nil or TW.isStairs(o)
end

local function props(o)
  local spr = o.getSprite and o:getSprite()
  return spr and spr:getProperties()
end

-- sinir disinda (zemin katinda) yalniz binaya ait olanlar: cati, veranda diregi, duvar parcasi (cit degil)
local function outsideTarget(o, name)
  if TW.isRoof(o) then return true end
  local p = props(o)
  if p and (p:has("WallSE") or p:has("WallNW")) then return true end
  local info = TW.wallInfo(name)
  if info and info.fence then return false end
  return string.find(name, "walls_", 1, true) == 1
end

-- zemin katinda kalan zemin cikartmasi (hali, leke, cimen kenari)
local function floorDecal(o)
  local p = props(o)
  return p ~= nil and (p:has("attachedFloor") or p:has("FloorOverlay") or p:has("solidfloor"))
end

-- 29 Eki (resim: ev yikildi, zemini -> ahsap serit ve karanlik oda kaldi): zemin katinin zemini topraga doner (vanilla
-- kurek: ClientCommands shovel -> blends_natural_01_64 + bitisik harman katmanlari silinir). Yalniz binanin kendi
-- karelerinde (oda kimligi bu bina) - sinir payindaki kaldirim / bahce zemini kalir.
local DIRT = { "blends_natural_01_64", "blends_natural_01_69", "blends_natural_01_70", "blends_natural_01_71" }
local function toDirt(fl)
  local spr = getSprite and getSprite(DIRT[ZombRand(#DIRT) + 1])
  if not spr then return false end
  fl:setSprite(spr)
  fl:RemoveAttachedAnims()
  fl:transmitUpdatedSpriteToClients()
  return true
end
TW.toDirt = toDirt

local function spill(c, s, factor)
  local items = c:getItems()
  for i = items:size() - 1, 0, -1 do
    local it = items:get(i)
    c:Remove(it)
    TW.dropItem(s, it, factor)
  end
end

local function razeSquare(job, sq)
  local x, y, z = sq:getX(), sq:getY(), sq:getZ()
  -- 19 Kas (Minidoracat): kare basina safehouse denetimi (yikim sahipsiz: hicbir safehouse karesine dokunmaz)
  if not TW.allowed(sq) then return 0 end
  local d = sq:getBuildingDef()
  if d and TW.defKey(d) ~= job.key then return 0 end      -- komsu bina
  local inside = x >= job.x0 and x <= job.x1 and y >= job.y0 and y <= job.y1
  local m = job.m
  local cell = getCell()
  if not inside then
    -- sinir payindaki kare: altindaki katlardan biri komsu binaya aitse (bitisik ev, sira dukkan) onun sacagidir
    for zz = z - 1, job.zb, -1 do
      local s2 = cell:getGridSquare(x, y, zz)
      local d2 = s2 and s2:getBuildingDef()
      if d2 and TW.defKey(d2) ~= job.key then return 0 end
    end
  end
  local RB = TW.Rubble
  local opt = { keep = m.keep, itemFactor = m.items, noChain = true, smashAll = true }
  local n = 0
  -- 1) ust katta zemin: Collapse yoluyla coker (duvarlari, mobilyasi, esyalari, alttaki merdiven / ezilme)
  if z >= 1 and TW.findFloor(sq) then
    if TW.collapseSquare(sq, 3, opt) then n = n + 1 end
  end
  -- 2) duvarlar (zemin katinda sinir disindaki cit kalir)
  for _, side in ipairs(SIDES) do
    local wall, info = TW.findWall(sq, side)
    if wall and not (info.fence and z == 0 and not inside) and (inside or z > 0 or outsideTarget(wall, TW.spriteName(wall))) then
      local r = TW.removeWall(sq, side)
      if r then
        local ev = TW.eventFor(sq, side, r.sprite, { dir = { x + 0.5 - job.ox, y + 0.5 - job.oy }, speed = 2.2, power = 0.5, iv = 1.2 })
        ev.window = r.window; ev.door = r.door; ev.extra = r.extra; ev.noCollapse = true; ev.noSpread = true
        TW.dispatch(ev)
        if isServer() and RB then
          RB.add(sq, info.mat or "plaster", 0.15 * TW.wallRubbleShare(info) * TW.rubbleScale(), RB.colorOf("TWF_", side == "N" and info.faceN or info.faceW))
        end
        n = n + 1
      end
    end
  end
  -- 3) cati
  if #TW.roofsOn(sq) > 0 then
    TW.collapseRoof(sq, 3, opt)
    n = n + 1
  end
  -- 4) kalan nesneler: parcalanir (buyukler gorselli), icindekiler yere / alt kata
  local hang = z >= 1 and not sq:getFloor()
  local below = hang and cell:getGridSquare(x, y, z - 1) or sq
  local fl = sq:getFloor()
  -- zemin kati, binanin kendi karesi: zemin topraga doner, ustundeki hali / leke de gider
  local ground = z == job.zb and d ~= nil and fl ~= nil and TW.sandbox("RazeGround", true)
  -- zaten toprak (son supurme / ikinci gecis): yeniden boyanmaz
  if ground and string.find(TW.spriteName(fl) or "", "blends_natural_01", 1, true) == 1 then ground = false end
  local objs = sq:getObjects()
  local list = {}
  for i = objs:size() - 1, 0, -1 do
    local o = objs:get(i)
    if o ~= fl and not instanceof(o, "IsoWorldInventoryObject") and not instanceof(o, "IsoTrap") and not (RB and RB.isRubble(o)) then
      local name = TW.spriteName(o)
      local take
      if z == 0 and not inside then take = name ~= nil and outsideTarget(o, name)
      elseif z == 0 then take = ground or not floorDecal(o)
      else take = true end
      if take then list[#list + 1] = { o = o, name = name } end
    end
  end
  local fx = 0
  for _, e in ipairs(list) do
    local c = e.o:getContainer()
    if c then spill(c, below, 0.6 * m.items) end
    if e.name and fx < FX_PER_SQ and bigThing(e.o, e.name) then
      TW.smashObject(sq, e.o, e.name, z)
      fx = fx + 1
    else
      local mates = TW.gridMates(e.o)
      sq:transmitRemoveItemFromSquare(e.o)
      if mates then TW.smashMates(mates, 0.6 * m.items) end
    end
    n = n + 1
  end
  if ground and toDirt(fl) then n = n + 1 end
  if #list > 0 or ground then TW.recalc(sq) end
  -- 5) yerdeki esyalar: havadakiler duser; sarjda zemin katindakiler de kirilir
  local wobs = sq:getWorldObjects()
  if wobs:size() > 0 and (hang or m.items <= 0) then
    local items = {}
    for i = wobs:size() - 1, 0, -1 do items[#items + 1] = wobs:get(i) end
    for _, wo in ipairs(items) do
      local it = wo:getItem()
      sq:transmitRemoveItemFromSquare(wo)
      if hang and below ~= sq and it then
        local a = TW.dropItem(below, it, m.items)
        if a and TW.fallItem then TW.fallItem(a, z) end
      end
      n = n + 1
    end
  end
  -- 6 Kas: zemini giden karedeki yigin asagi iner
  if RB and RB.settle(sq) then n = n + 1 end
  return n
end
razeSquare = TW.guarded(razeSquare)

-- ---------- yikim isleri ----------
local jobs = {}
TW.razeJobs = jobs

--- binayi yik. ox, oy: dalganin kaynagi; mode: "charge" | "fatigue" | "whole"; delay: ek bekleme (ms). donus: basladi mi
function TW.raze(def, ox, oy, mode, delay)
  if isClient() or not def then return false end
  local key = TW.defKey(def)
  if razed[key] then return false end
  -- sarj, patlamalarin kirdigi duvarlarla baslamis yavas yikimi devralir (hizli, esya kurtulmaz)
  if jobs[key] and not (mode == "charge" and jobs[key].mode ~= "charge") then return false end
  local m = MODES[mode] or MODES.fatigue
  local now = getTimestampMs()
  local job = { key = key, mode = mode, m = m, ox = ox, oy = oy, x0 = def:getX(), y0 = def:getY(), x1 = def:getX2(), y1 = def:getY2(),
    list = {}, i = 1 }
  local zb = max(0, def:getMinLevel())
  local zt = def:getMaxLevel() + 1
  job.zb, job.zt = zb, zt
  job.start = now + (delay or 0) + m.warn
  for z = zb, zt do
    local lv = m.top and (zt - z) or (z - zb)
    for x = job.x0 - MARGIN, job.x1 + MARGIN do
      for y = job.y0 - MARGIN, job.y1 + MARGIN do
        local dd = sqrt((x + 0.5 - ox) ^ 2 + (y + 0.5 - oy) ^ 2)
        local jit = m.scatter and ZombRand(m.scatter) or 0
        job.list[#job.list + 1] = { x = x, y = y, z = z, t = job.start + dd * m.wave + lv * m.level + jit }
      end
    end
  end
  table.sort(job.list, function(a, b) return a.t < b.t end)
  if m.creak then job.nextCreak = now end
  jobs[key] = job
  if TW.unstable then TW.unstable[key] = nil end
  if TW.log then TW.log("YIKIM (" .. tostring(mode) .. ") bina " .. key .. ": " .. #job.list .. " kare, kat " .. zb .. "-" .. zt) end
  return true
end

local function tickJob(job, now, t0)
  -- yorgunluk: yikimdan once rastgele noktalarda catirti + tavandan toz
  if job.nextCreak and now < job.start and now >= job.nextCreak then
    job.nextCreak = now + 900
    local x = ZombRand(job.x0, job.x1 + 1)
    local y = ZombRand(job.y0, job.y1 + 1)
    TW.dispatch({ kind = "creak", x = x, y = y, z = job.zb + 1 })
  end
  local done = 0
  local cell = getCell()
  while job.i <= #job.list and job.list[job.i].t <= now and done < SQ_PER_TICK do
    if getTimestampMs() - t0 > BUDGET_MS then return false end
    local e = job.list[job.i]
    job.i = job.i + 1
    local sq = cell:getGridSquare(e.x, e.y, e.z)
    local k = sq and razeSquare(job, sq) or 0
    if k > 0 then
      done = done + 1
      if e.sweep then job.leftover = (job.leftover or 0) + k end
    end
  end
  if job.i <= #job.list then return false end
  -- 30 Eki SON SUPURME: kareler zaman sirasiyla islenir; ust kat cokerken daha once islenmis alt karelere dusen /
  -- kayan nesneler (yarim dolap, zemin seridi bildirimleri) kalabiliyordu. Dalga bitince ayni alan bir kez daha
  -- taranir (bos kare ucuz); kalan sayisi gunlukte.
  if not job.swept then
    job.swept = true
    local t = now + SWEEP_MS
    for z = job.zb, job.zt do
      for x = job.x0 - MARGIN, job.x1 + MARGIN do
        for y = job.y0 - MARGIN, job.y1 + MARGIN do job.list[#job.list + 1] = { x = x, y = y, z = z, t = t, sweep = true } end
      end
    end
    return false
  end
  return true
end

-- ---------- destek noktalari (yikim sarji) ----------
-- Zemin katinin duvar kavsaklari: dikey ve yatay duvarin bulustugu kose (L), T ve arti kavsaklar. Bunlardan binanin
-- buyuklugune gore 3-8 tanesi birbirine en uzak olacak sekilde secilir (kuzeybati kosesinden baslar). Nokta: kavsaga
-- bitisik, binanin icindeki zeminli kare (oyuncu orada durup sarji yerlestirir). Oturum boyunca bina basina bir kez
-- hesaplanir (sonradan kirilan duvar noktalari kaydirmasin; kirilmis kenar da duvar sayilir).
local pointsCache = {}
TW.pointsCache = pointsCache

local function standOn(cell, key, x0, y0, x1, y1, cx, cy, z)
  local best = nil
  for _, o in ipairs({ { -1, -1 }, { 0, -1 }, { -1, 0 }, { 0, 0 } }) do
    local x, y = cx + o[1], cy + o[2]
    if x >= x0 and x <= x1 and y >= y0 and y <= y1 then
      local s = cell:getGridSquare(x, y, z)
      local d = s and s:getBuildingDef()
      if s and s:getFloor() and d and TW.defKey(d) == key and not s:isSolid() then
        if s:getRoom() then return s end
        best = best or s
      end
    end
  end
  return best
end

function TW.supportPoints(def)
  local key = TW.defKey(def)
  local c = pointsCache[key]
  if c then return c end
  local cell = getCell()
  local z = max(0, def:getMinLevel())
  local x0, y0, x1, y1 = def:getX(), def:getY(), def:getX2(), def:getY2()
  local br = TW.brokenEdges
  local memo = {}
  local function has(x, y, side)
    local k = x .. "," .. y .. side
    local r = memo[k]
    if r == nil then
      r = false
      local s = cell:getGridSquare(x, y, z)
      if s then
        local w, info = TW.findWall(s, side)
        r = w ~= nil and not info.fence
      end
      if not r and br and br[TW.edgeKey(x, y, z, side)] then r = true end
      memo[k] = r
    end
    return r
  end
  local cand = {}
  for cx = x0, x1 + 1 do
    for cy = y0, y1 + 1 do
      local v = (has(cx, cy - 1, "W") and 1 or 0) + (has(cx, cy, "W") and 1 or 0)
      local h = (has(cx - 1, cy, "N") and 1 or 0) + (has(cx, cy, "N") and 1 or 0)
      if v >= 1 and h >= 1 then
        local s = standOn(cell, key, x0, y0, x1, y1, cx, cy, z)
        if s then cand[#cand + 1] = { cx = cx, cy = cy, x = s:getX(), y = s:getY(), z = z, deg = v + h } end
      end
    end
  end
  local out = {}
  local area = (x1 - x0 + 1) * (y1 - y0 + 1)
  local n = min(#cand, max(3, min(8, floor(sqrt(area) / 2.5 + 0.5))))
  if n > 0 then
    local first, bd = nil, 1e9
    for _, p in ipairs(cand) do
      local d = (p.cx - x0) ^ 2 + (p.cy - y0) ^ 2
      if d < bd then first, bd = p, d end
    end
    first.used = true
    out[1] = first
    while #out < n do
      local pick, pd = nil, -1
      for _, p in ipairs(cand) do
        if not p.used then
          local md = 1e9
          for _, q in ipairs(out) do
            local d = (p.cx - q.cx) ^ 2 + (p.cy - q.cy) ^ 2
            if d < md then md = d end
          end
          md = md + p.deg * 0.01     -- esitlikte T / arti kavsak
          if md > pd then pick, pd = p, md end
        end
      end
      if not pick then break end
      pick.used = true
      out[#out + 1] = pick
    end
  end
  pointsCache[key] = out
  return out
end

-- 31 Eki: ON ZAYIFLATMA - binanin kirik duvar orani (agirlikli, TW.buildingDamage) kadar sarj payi duser:
-- %0 -> 3/4, %20 -> 0.55, en az CHARGE_SHARE_MIN. Gercek yikimdaki gibi: once duvarlari sok / kir, sonra az sarjla indir.
-- Sayi ilk sarj patladiginda sabitlenir (sarjin kendi kirdigi duvarlar sayiyi dusurmez).
TW.CHARGE_SHARE_MIN = 0.35
function TW.chargeShare(def)
  if not def then return TW.CHARGE_SHARE end
  local alive, lost = TW.buildingDamage(def)
  if alive + lost <= 0 then return TW.CHARGE_SHARE end
  return max(TW.CHARGE_SHARE_MIN, TW.CHARGE_SHARE - lost / (alive + lost))
end
function TW.chargesNeeded(pts, def) return max(1, math.ceil(#pts * TW.chargeShare(def) - 1e-6)) end

--- sarj bu noktaya mi konmus (patlama karesi noktanin 1 kare cevresinde, ayni kat)
function TW.pointIndex(pts, x, y, z)
  for i, p in ipairs(pts) do
    if p.z == z and abs(p.x - x) <= 1 and abs(p.y - y) <= 1 then return i end
  end
  return nil
end

-- patlayan sarjlar: bina basina 1.2 sn biriktirilir, sonra sayilir
local hits = {}
TW.chargeHits = hits

local function isCharge(trap)
  local it = trap and trap.getItem and trap:getItem()
  if it and it.getFullType then return TW.isChargeType(it:getFullType()) end
  return trap ~= nil and trap.getExplosionPower ~= nil and trap:getExplosionPower() == TW.CHARGE_POWER
end

function TW.onCharge(trap, sq)
  if isClient() or not sq or not isCharge(trap) then return end
  -- 9 Kas: sandbox DemolitionCharges kapali -> yikim sarji binayi yikmaz (vanilla patlama aynen)
  if not TW.sandbox("DemolitionCharges", true) then return end
  local x, y, z = sq:getX(), sq:getY(), sq:getZ()
  local def = TW.defNear(x, y, z, 2) or (z > 0 and TW.defNear(x, y, 0, 2)) or nil
  if not def or TW.isRazed(def) then return end
  -- safehouse ile kesisen bina yikilmaz (sarji kimin kurdugu bilinmez)
  -- 19 Kas (Minidoracat): denetim dikdortgeni yikimin taradigi alanla AYNI (TW.raze: x0 - MARGIN .. getX2() + MARGIN;
  -- getX2 / getY2 zaten son karenin bir otesi -> dogu / guney 3 kare). Kare basina denetim razeSquare'de de var.
  if TW.safehouseIn(def:getX() - MARGIN, def:getY() - MARGIN, def:getX2() + MARGIN, def:getY2() + MARGIN) then
    if TW.log then TW.log("sarj: bina safehouse icinde, yikilmaz") end
    return
  end
  local key = TW.defKey(def)
  local h = hits[key]
  if not h then
    h = { def = def, hit = {}, sx = 0, sy = 0, n = 0, need = TW.chargesNeeded(TW.supportPoints(def), def) }
    hits[key] = h
  end
  -- 20 Kas (Workshop Nowasette: "hapishane gibi buyuk binada sarjlar dedektorun menzili disinda kaliyor"): ZINCIRLEME -
  -- binadaki ilk sarj patlayinca ayni binadaki (yikim alani) diger kurulu yikim sarjlari yakindan uzaga sirayla patlar;
  -- tek sarji tetiklemek yeter. Sandbox ChargeChain.
  if not h.chained and TW.sandbox("ChargeChain", true) then
    h.chained = true
    TW.queueChain(def, x, y, z)
  end
  h.t = getTimestampMs() + 1200
  h.sx, h.sy, h.n = h.sx + x + 0.5, h.sy + y + 0.5, h.n + 1
  local i = TW.pointIndex(TW.supportPoints(def), x, y, z)
  if i then h.hit[i] = true end
end

--- binanin yikim alanindaki (kurulu, patlamamis) yikim sarjlari -> zincir kuyrugu (kaynaga yakindan uzaga)
TW.CHAIN_FIRST_MS, TW.CHAIN_STEP_MS = 350, 180
TW.chainQ = {}
local function chargeTrap(s)
  local objs = s and s:getObjects()
  for i = 0, (objs and objs:size() or 0) - 1 do
    local o = objs:get(i)
    if instanceof(o, "IsoTrap") and not o:isExploding() and isCharge(o) then return o end
  end
  return nil
end
function TW.queueChain(def, ox, oy, oz)
  local cell = getCell()
  local key = TW.defKey(def)
  local list = {}
  for zz = max(0, def:getMinLevel()), def:getMaxLevel() do
    for xx = def:getX() - MARGIN, def:getX2() + MARGIN do
      for yy = def:getY() - MARGIN, def:getY2() + MARGIN do
        if not (xx == ox and yy == oy and zz == oz) then
          local s = cell:getGridSquare(xx, yy, zz)
          -- yalniz BU binanin sarji: kenar payindaki kare komsu binaya aitse (defNear baska bina) o sarj zincire girmez
          local own = s and chargeTrap(s) and (TW.defNear(xx, yy, zz, 2) or (zz > 0 and TW.defNear(xx, yy, 0, 2)) or nil)
          if own and TW.defKey(own) == key then list[#list + 1] = { x = xx, y = yy, z = zz, d = (xx - ox) ^ 2 + (yy - oy) ^ 2 + ((zz - oz) * 3) ^ 2 } end
        end
      end
    end
  end
  table.sort(list, function(a, b) return a.d < b.d end)
  local now = getTimestampMs()
  for i, e in ipairs(list) do
    e.t = now + TW.CHAIN_FIRST_MS + (i - 1) * TW.CHAIN_STEP_MS
    TW.chainQ[#TW.chainQ + 1] = e
  end
  if #list > 0 and TW.log then TW.log("sarj zinciri: " .. #list .. " sarj sirada (bina " .. TW.defKey(def) .. ")") end
  return #list
end
function TW.tickChain(now)
  local i = 1
  while i <= #TW.chainQ do
    local e = TW.chainQ[i]
    if now >= e.t then
      table.remove(TW.chainQ, i)
      local trap = chargeTrap(getCell():getGridSquare(e.x, e.y, e.z))
      if trap then trap:triggerExplosion(false) end
    else
      i = i + 1
    end
  end
end

local function tickCharges(now)
  if #TW.chainQ > 0 then TW.tickChain(now) end
  for key, h in pairs(hits) do
    if now >= h.t then
      hits[key] = nil
      local pts = TW.supportPoints(h.def)
      local got = 0
      for _ in pairs(h.hit) do got = got + 1 end
      local need = h.need or TW.chargesNeeded(pts)
      if TW.log then TW.log("sarj: bina " .. key .. " " .. got .. " / " .. #pts .. " destek noktasi (gereken " .. need .. "), patlayan " .. h.n) end
      if #pts > 0 and got >= need then
        TW.raze(h.def, h.sx / h.n, h.sy / h.n, "charge", 300)
      elseif not isServer() then
        local pl = getPlayer and getPlayer()
        if pl and pl.setHaloNote then pl:setHaloNote(getText("IGUI_TW_NotEnoughCharges") .. " " .. got .. " / " .. need, 255, 180, 80, 400) end
      end
    end
  end
end

-- ---------- acik alan: yikilan binanin kareleri odasindan cikar ----------
--- r = { x0, y0, x1, y1, z0, z1 }: alandaki BU binanin (oda kimligi) kareleri disari acilir. donus: acilan kare
function TW.openAir(r, key)
  if not r or not r[1] then return 0 end
  local cell = getCell()
  local list = {}
  for z = r[5], r[6] do
    for x = r[1], r[3] do
      for y = r[2], r[4] do
        local s = cell:getGridSquare(x, y, z)
        local d = s and s:getBuildingDef()
        if d and TW.defKey(d) == key then list[#list + 1] = s end
      end
    end
  end
  -- cati sutunu (haveRoof: ustunde yagmur tutan karo kalmadi) -> RecalcProperties exterior bayragini koyar
  for x = r[1], r[3] do
    for y = r[2], r[4] do cell:checkHaveRoof(x, y) end
  end
  local chunks = {}
  for _, s in ipairs(list) do
    s:setRoomID(-1)
    TW.recalc(s)
    local c = s:getChunk()
    if c and not chunks[c] then
      chunks[c] = true
      c:checkLightingLater_AllPlayers_AllLevels()
    end
  end
  return #list
end

-- yuklenen kare: kayitli yikim alanindaysa ve hala bu binanin odasindaysa (oda kimligi haritadan gelir) acilir
local function onLoadSquare(sq)
  if not razedList[1] then return end
  local x, y = sq:getX(), sq:getY()
  local cellList = razedGrid[gridKey(math.floor(x / RAZE_CELL), math.floor(y / RAZE_CELL))]
  if not cellList then return end
  for _, r in ipairs(cellList) do
    if x >= r[1] and x <= r[3] and y >= r[2] and y <= r[4] then
      local d = sq:getBuildingDef()
      if d and TW.defKey(d) == r.key then
        sq:setRoomID(-1)
        sq:RecalcProperties()
      end
      return
    end
  end
end
TW.onLoadRazedSquare = onLoadSquare
if Events.LoadGridsquare then Events.LoadGridsquare.Add(onLoadSquare) end

-- MP istemcisi: sunucunun yikim listesi (yeni yikilan bina: yuklu kareleri hemen acilir)
local function onReceive(key, data)
  if key ~= "TilterWreckRazed" or type(data) ~= "table" then return end
  for k, v in pairs(data) do
    if razed[k] == nil then
      razed[k] = v
      if type(v) == "table" then TW.openAir(v, k) end
    end
  end
  rebuildList()
end
if Events.OnReceiveGlobalModData then Events.OnReceiveGlobalModData.Add(function(key, data) if isClient() then onReceive(key, data) end end) end
TW.onReceiveRazed = onReceive

-- ---------- KARARSIZ BINA (29 Eki, C.65 istegi) ----------
-- Binanin kirik duvar kenari UnstableWalls'a (7) ulasinca bina kararsiz olur. UnstableTime (120 sn) icinde: catirti +
-- tavandan toz (gittikce sik), rastgele bir duvar patlar (kendi dokusuyla parcalanir, ustundeki kat desteksiz kalirsa
-- yerel cokme de olur). Kararsizken kirilan her duvar kenari (patlayan, oyuncunun kirdigi, cokmenin goturdugu) sayilir;
-- UnstableBursts (4-5) kenar gidince bina "unstable" kipinde rastgele yerlerden yavas yavas tamamen yikilir. Sure dolup
-- yetecek duvar patlamadiysa (duvar kalmadi) yine yikilir.
local dmgQ = {}
TW.damageQ = dmgQ
local unstable = {}
TW.unstable = unstable
TW.settled = TW.settled or {}

-- 30 Eki: TASIYICI OLMAYAN BOLME. Iki yani da bina icinde (oda) olan alci / ahsap duvar bolmedir: kirilmasi esige
-- 0.25 sayilir (levyeyle ic tadilat evi yikmaz). Dis duvar, tugla / beton / metal ic duvar ve kararsiz binada
-- kendiliginden patlayan duvar 1.
TW.PARTITION_WEIGHT = 0.25
function TW.edgeWeight(e)
  if e.burst or not e.sprite then return 1 end
  local info = TW.wallInfo(e.sprite)
  if not info or info.fence or (info.mat ~= "plaster" and info.mat ~= "wood") then return 1 end
  local cell = getCell()
  local a = cell:getGridSquare(e.x, e.y, e.z)
  local b = e.side == "N" and cell:getGridSquare(e.x, e.y - 1, e.z) or cell:getGridSquare(e.x - 1, e.y, e.z)
  if a and b and a:getRoom() ~= nil and b:getRoom() ~= nil then return TW.PARTITION_WEIGHT end
  return 1
end

--- binanin duvar kenarlari (tum katlar): ayakta / kirilmis (cit sayilmaz; kirik kenar agirligiyla)
function TW.buildingDamage(def)
  local cell = getCell()
  local br = TW.brokenEdges or {}
  local alive, lost = 0, 0
  for z = max(0, def:getMinLevel()), def:getMaxLevel() do
    for x = def:getX(), def:getX2() + 1 do
      for y = def:getY(), def:getY2() + 1 do
        local s = cell:getGridSquare(x, y, z)
        for _, side in ipairs(SIDES) do
          local wall, info = nil, nil
          if s then wall, info = TW.findWall(s, side) end
          if wall and not info.fence then alive = alive + 1
          else
            local v = br[TW.edgeKey(x, y, z, side)]
            if v then lost = lost + (type(v) == "number" and v or 1) end
          end
        end
      end
    end
  end
  return alive, lost
end

local function selfCollapseOn() return TW.sandbox("UnstableWalls", 7) > 0 end

-- 28 Eki (oyun testi: March Ridge askeri binasi 4134 kenarin 7'si kirilinca 22330 kare yikildi): TASIYICI SISTEM.
-- Binayi yalniz zemin katinin tasiyici duvarlari tasir (ust kat duvari yerel cokme yapar, binayi indirmez). Bina kararsiz
-- olur: (a) zemin kati tasiyici agirliginin UnstableShare'i (%25, en az UnstableWalls) gidince, ya da (b) anahtar
-- noktalarin (TW.supportPoints: kose / T kavsagi - sarjlarin noktalari) UnstableKeyShare'i (%60) kirilinca. Anahtar
-- nokta kirik = kavsaktaki duvarlarin yarisindan fazlasi gitmis. Kucuk evde esik yine ~7 duvar, buyuk binada yuzlerce
-- duvar ya da birkac dogru nokta (vinc / sarj anlamli).
TW.STRUCT_SHARE = 25
TW.STRUCT_KEY_SHARE = 60
--- zemin kati kenarinin tasiyici agirligi (ayakta duvar icin): bolme 0.25, digeri 1
function TW.wallWeight(x, y, z, side, name)
  return TW.edgeWeight({ x = x, y = y, z = z, side = side, sprite = name })
end
--- yapi durumu: { lost, total, lim, keyLost, keyN, keyNeed, unstable }
function TW.structure(def)
  local cell = getCell()
  local br = TW.brokenEdges or {}
  local z = max(0, def:getMinLevel())
  local key = TW.defKey(def)
  local alive, lost = 0, 0
  for x = def:getX(), def:getX2() + 1 do
    for y = def:getY(), def:getY2() + 1 do
      local s = cell:getGridSquare(x, y, z)
      for _, side in ipairs(SIDES) do
        local wall, info, name = nil, nil, nil
        if s then wall, info, name = TW.findWall(s, side) end
        if wall and not info.fence then
          -- kenarin bir yani bu binanin karesi (bitisik binanin duvari sayilmaz)
          local o = side == "N" and cell:getGridSquare(x, y - 1, z) or cell:getGridSquare(x - 1, y, z)
          local d1, d2 = s:getBuildingDef(), o and o:getBuildingDef()
          if (d1 and TW.defKey(d1) == key) or (d2 and TW.defKey(d2) == key) then alive = alive + TW.wallWeight(x, y, z, side, name) end
        else
          local v = br[TW.edgeKey(x, y, z, side)]
          if v then lost = lost + (type(v) == "number" and v or 1) end
        end
      end
    end
  end
  local total = alive + lost
  local lim = max(TW.sandbox("UnstableWalls", 7), total * TW.sandbox("UnstableShare", TW.STRUCT_SHARE) / 100)
  -- anahtar noktalar: kavsaktaki ayakta duvar sayisi, ilk (cache) derecenin yarisina inmis mi
  local pts = TW.supportPoints(def)
  local keyLost = 0
  for _, p in ipairs(pts) do
    local n = 0
    for _, e in ipairs({ { p.cx, p.cy - 1, "W" }, { p.cx, p.cy, "W" }, { p.cx - 1, p.cy, "N" }, { p.cx, p.cy, "N" } }) do
      local w, info = TW.findWall(cell:getGridSquare(e[1], e[2], z), e[3])
      if w and not info.fence then n = n + 1 end
    end
    if n * 2 < (p.deg or 2) then keyLost = keyLost + 1 end
  end
  local keyNeed = #pts > 0 and max(1, math.ceil(#pts * TW.sandbox("UnstableKeyShare", TW.STRUCT_KEY_SHARE) / 100 - 1e-6)) or 0
  local st = { lost = lost, total = total, lim = lim, keyLost = keyLost, keyN = #pts, keyNeed = keyNeed }
  local settled = TW.settled and TW.settled[key]
  if settled then
    -- oturmus bina: yeniden kararsiz olmak icin oturdugu andan sonra yeni hasar gerekir
    st.lim = max(st.lim, settled.lost + settled.need)
    st.keyNeed = max(st.keyNeed, min(#pts, settled.keyLost + 1))
  end
  st.unstable = (lost >= st.lim) or (#pts > 0 and keyLost >= st.keyNeed)
  return st
end

--- kirilan kenarlar (Collapse.afterBreak): kararsiz binada sayilir, digerinde bina denetim kuyruguna (1.5 sn sonra)
function TW.noteDamage(edges)
  if isClient() or not selfCollapseOn() then return end
  for _, e in ipairs(edges) do
    local def = TW.defNear(e.x, e.y, e.z, 1) or (e.z > 0 and TW.defNear(e.x, e.y, 0, 1)) or nil
    if def then
      local key = TW.defKey(def)
      local st = unstable[key]
      if st then
        -- 28 Eki: kendiliginden patlayan duvar binayi zayiflatir ama sayaca girmez - yikimi oyuncu tamamlar
        -- yalniz zemin kati tasiyicisi (ust kattaki yerel cokme zinciri sayaci doldurmaz)
        if not e.burst and e.z <= max(0, def:getMinLevel()) then st.hits = st.hits + TW.edgeWeight(e) end
        if TW.log then TW.log("kararsiz bina " .. key .. ": duvar gitti " .. st.hits .. " / " .. st.need) end
      elseif not razed[key] and not jobs[key] and not dmgQ[key] then
        dmgQ[key] = { def = def, t = getTimestampMs() + 1500, x = e.x + 0.5, y = e.y + 0.5 }
      end
    end
  end
end

--- binayi kararsiz yap (esik asildi)
function TW.makeUnstable(def, x, y, ss)
  local key = TW.defKey(def)
  if unstable[key] or jobs[key] or razed[key] then return false end
  local now = getTimestampMs()
  local span = max(20, TW.sandbox("UnstableTime", 120)) * 1000
  -- 28 Eki: buyuk binada son darbe de buyuk - esigin 1/5'i kadar (kucuk evde UnstableBursts)
  ss = ss or TW.structure(def)
  local need = max(1, TW.sandbox("UnstableBursts", 5) - ZombRand(2), math.ceil(ss.lim / 5))
  unstable[key] = { def = def, key = key, x = x, y = y, t0 = now, tEnd = now + span, hits = 0, need = need,
    nextCreak = now, nextBurst = now + min(span * 0.2, 8000 + ZombRand(6000)), bursts = 0, ss = ss }
  if TW.log then TW.log("bina KARARSIZ " .. key .. ": " .. need .. " duvar daha giderse yikilir, sure " .. floor(span / 1000) .. " sn") end
  return true
end

local function tickDamage(now)
  for key, q in pairs(dmgQ) do
    if now >= q.t then
      dmgQ[key] = nil
      local st = TW.structure(q.def)
      if TW.log then TW.log("bina hasari " .. key .. ": zemin kati tasiyici kirik " .. st.lost .. " / " .. st.total .. " (esik " .. floor(st.lim * 100 + 0.5) / 100 ..
        "), anahtar nokta " .. st.keyLost .. " / " .. st.keyN .. " (esik " .. st.keyNeed .. ")") end
      if st.unstable then TW.makeUnstable(q.def, q.x, q.y, st) end
      return     -- tick basina bir bina
    end
  end
end

--- binanin ayakta rastgele bir duvar kenari (cit degil): s, side
local function randomWall(def)
  local cell = getCell()
  local key = TW.defKey(def)
  local cand = {}
  for z = max(0, def:getMinLevel()), def:getMaxLevel() do
    for x = def:getX(), def:getX2() + 1 do
      for y = def:getY(), def:getY2() + 1 do
        local s = cell:getGridSquare(x, y, z)
        if s then
          for _, side in ipairs(SIDES) do
            local wall, info = TW.findWall(s, side)
            if wall and not info.fence then
              -- kenarin iki yanindan biri bu binanin karesi olmali (komsu bitisik binanin duvari gitmesin)
              local o = side == "N" and cell:getGridSquare(x, y - 1, z) or cell:getGridSquare(x - 1, y, z)
              local d1, d2 = s:getBuildingDef(), o and o:getBuildingDef()
              if (d1 and TW.defKey(d1) == key) or (d2 and TW.defKey(d2) == key) then cand[#cand + 1] = { s, side } end
            end
          end
        end
      end
    end
  end
  if #cand == 0 then return nil end
  local c = cand[ZombRand(#cand) + 1]
  return c[1], c[2]
end

--- kendiliginden duvar patlamasi: duvar kendi dokusuyla disa dogru parcalanir (Collapse.afterBreak sayar)
local function burst(st)
  local s, side = randomWall(st.def)
  if not s then return false end
  local cx = (st.def:getX() + st.def:getX2() + 1) / 2
  local cy = (st.def:getY() + st.def:getY2() + 1) / 2
  local dx, dy = s:getX() + 0.5 - cx, s:getY() + 0.5 - cy
  local l = sqrt(dx * dx + dy * dy)
  if l < 0.01 then dx, dy, l = 1, 0, 1 end
  local sp = 1.5 + ZombRand(100) / 60
  local ev = { iu = ZombRand(20, 80) / 100, iv = ZombRand(30, 80) / 100, vx = dx / l * sp, vy = 0.6, vz = -dy / l * sp, power = 0.9,
    seed = ZombRand(1, 2000000000), burst = true }
  ev.vel = { ev.vx, ev.vy, ev.vz }
  local r = TW.damageWall(s, side, 1e12, ev)
  if r == "break" then
    addSound(nil, s:getX(), s:getY(), s:getZ(), 45, 70)
    if TW.log then TW.log("kararsiz bina " .. st.key .. ": duvar patladi " .. s:getX() .. "," .. s:getY() .. "," .. s:getZ() .. side) end
    return true
  end
  return false
end

local function tickUnstable(now)
  for key, st in pairs(unstable) do
    if jobs[key] or razed[key] then
      unstable[key] = nil
    elseif st.hits >= st.need then
      unstable[key] = nil
      if TW.log then TW.log("kararsiz bina " .. key .. " coker (" .. st.hits .. " / " .. st.need .. " duvar)") end
      TW.raze(st.def, st.x, st.y, "unstable")
    elseif now >= st.tEnd then
      -- 28 Eki: sure doldu, yeterince duvar gitmedi -> bina oturur (yikilmaz). Yeniden kararsiz olmasi icin yeni hasar.
      unstable[key] = nil
      local ss = TW.structure(st.def)
      TW.settled[key] = { lost = ss.lost, need = st.need, keyLost = ss.keyLost }
      if TW.log then TW.log("kararsiz bina " .. key .. " OTURDU (" .. st.hits .. " / " .. st.need .. " duvar), yeniden esik " .. floor(ss.lost + st.need)) end
    else
      local def = st.def
      -- catirti: ilk ~4 sn, sona dogru ~1 sn arayla; zemin katinin tavanindan (bir ust kat)
      if now >= st.nextCreak then
        local p = (now - st.t0) / (st.tEnd - st.t0) + st.hits / st.need
        st.nextCreak = now + max(700, floor(4000 * (1 - min(0.8, p)))) + ZombRand(800)
        TW.dispatch({ kind = "creak", x = ZombRand(def:getX(), def:getX2() + 1), y = ZombRand(def:getY(), def:getY2() + 1),
          z = max(0, def:getMinLevel()) + 1 })
      end
      if now >= st.nextBurst then
        st.bursts = st.bursts + 1
        if not burst(st) then st.hits = st.hits + 1 end      -- duvar kalmadi: yine de sayilir
        local left = max(1, st.need - st.hits)
        st.nextBurst = now + floor(max(2500, (st.tEnd - now) / (left + 0.3)) * (0.6 + ZombRand(60) / 100))
      end
    end
  end
end

--- kat / cati butunuyle coktu (Collapse.doomComponent): binanin geri kalani dalga bittikten sonra
function TW.onWholeCollapse(list, lx, ly, delay)
  if isClient() or not selfCollapseOn() then return end
  for i = 1, min(#list, 16) do
    local s = list[i]
    local def = TW.defNear(s:getX(), s:getY(), s:getZ() - 1, 0) or TW.defNear(s:getX(), s:getY(), 0, 0)
    if def then
      TW.raze(def, lx, ly, "whole", delay)
      return
    end
  end
end

local function finish(key, job)
  local r = { job.x0 - MARGIN, job.y0 - MARGIN, job.x1 + MARGIN, job.y1 + MARGIN, job.zb, job.zt }
  local n = TW.openAir(r, key)
  razed[key] = r
  rebuildList()
  if isServer() and ModData.transmit then ModData.transmit("TilterWreckRazed") end
  if TW.log then TW.log("YIKIM bitti: bina " .. key .. ", acik alan " .. n .. " kare, son supurmede " .. (job.leftover or 0) .. " kalan") end
end
TW.finishRaze = finish

local function onTick()
  local now = getTimestampMs()
  local t0 = now
  tickCharges(now)
  tickDamage(now)
  tickUnstable(now)
  for key, job in pairs(jobs) do
    if tickJob(job, now, t0) then
      jobs[key] = nil
      finish(key, job)
    end
  end
  TW.perfCollapse = (TW.perfCollapse or 0) + (getTimestampMs() - t0)
end
Events.OnTick.Add(onTick)

return TW
