-- Collapse (TilterWreck) - araba disindaki yikim nedenleri (tek oyunculu ya da sunucu tarafinda):
--   balyoz   : vanilla ISDestroyStuffAction:complete (kendi davranisi aynen calisir; once yalniz neden kaydi)
--   yikilma  : zombilerin / silahlarin yiktigi oyuncu yapisi (IsoThumpable saglik <= 0) ve vanilla kapi (IsoDoor.isDestroyed)
--   patlama  : OnThrowableExplode (boru bombasi, aerosol...) - cevredeki duvarlar enerjiye gore kirilir
-- Nesne kaldirilirken (OnObjectAboutToBeRemoved, javap IsoGridSquare.RemoveTileObject) nedeni bilinen duvar /
-- kapi / cam kendi dokusuyla parcalanir. Nedeni bilinmeyen kaldirma (esya olarak sokme, baska modlar) DOKUNULMAZ.
-- MP istemcisi parcalari yalniz sunucunun "shatter" komutundan uretir.
require "TilterWreck/World"

local TW = TilterWreck
local D = TW.Data
local floor, sqrt, max, min = math.floor, math.sqrt, math.max, math.min

-- ---------- olay temizligi (9 Kas, Workshop Minidoracat: "sunucu istemcinin alanlarini herkese iletiyor") ----------
-- Istemciden gelen istek ve sunucudan gelen kirilma olayi yalniz bilinen alanlarla, sinirlanmis degerlerle yeni bir
-- tabloya kopyalanir. Sinirsiz count / extra listesi (Fracture.furniture count kez doner) istemcileri donduruyordu.
local EV_KINDS = { chips = true, creak = true, floor = true, furn = true, roof = true }
local function num(v, lo, hi, def)
  v = tonumber(v)
  if not v or v ~= v then return def end
  if v < lo then return lo elseif v > hi then return hi end
  return v
end
local function str(v, n) if type(v) == "string" and string.len(v) <= (n or 128) then return v end return nil end
TW.EV_MAX_COUNT, TW.EV_MAX_EXTRA = 30, 4
function TW.cleanEvent(a)
  if type(a) ~= "table" then return nil end
  local x, y, z = tonumber(a.x), tonumber(a.y), tonumber(a.z)
  if not x or not y or not z then return nil end
  local ev = { x = math.floor(x), y = math.floor(y), z = math.floor(num(z, -32, 31, 0)) }
  if a.kind ~= nil then
    if not EV_KINDS[a.kind] then return nil end
    ev.kind = a.kind
  end
  if a.side == "N" or a.side == "W" or a.side == "F" then ev.side = a.side end
  ev.sprite = str(a.sprite)
  ev.iu, ev.iv = num(a.iu, 0, 1, 0.5), num(a.iv, 0, 2.5, 0.6)
  ev.vx, ev.vy, ev.vz = num(a.vx, -40, 40, 0), num(a.vy, -40, 40, 0), num(a.vz, -40, 40, 0)
  ev.power = num(a.power, 0, 4, 1)
  ev.seed = math.floor(num(a.seed, 1, 2000000000, 1))
  if a.count ~= nil then ev.count = math.floor(num(a.count, 0, TW.EV_MAX_COUNT, 6)) end
  if a.keep ~= nil then ev.keep = num(a.keep, 0, 1, 1) end
  if a.minChips ~= nil then ev.minChips = math.floor(num(a.minChips, 0, 6, 1)) end
  if a.by ~= nil then ev.by = math.floor(num(a.by, -1, 100000, -1)) end
  ev.window, ev.door, ev.floorTile, ev.furn, ev.coarse = a.window == true, a.door == true, a.floorTile == true, a.furn == true, a.coarse == true
  if type(a.extra) == "table" then
    ev.extra = {}
    for i = 1, TW.EV_MAX_EXTRA do
      local e = a.extra[i]
      local s = type(e) == "table" and str(e.sprite)
      if s then ev.extra[#ev.extra + 1] = { sprite = s } end
    end
  end
  if type(a.info) == "table" then
    local m = str(a.info.mat, 16)
    if m then ev.info = { mat = m, r = num(a.info.r, 0, 1, 0.6), g = num(a.info.g, 0, 1, 0.55), b = num(a.info.b, 0, 1, 0.5) } end
  end
  return ev
end

-- 9 Kas (Workshop Minidoracat: "shatter her oyuncuya gidiyor, 300 kare otede de FPS dusuyor"): kirilma olayi yalniz
-- SHATTER_R kare icindeki oyunculara (parcalar gorsel; uzaktaki istemci kareyi zaten yuklemez, kalici moloz sunucuda).
TW.SHATTER_R = 70
function TW.sendNear(ev)
  -- 9 Kas: kirilmayi yapan oyuncu (PvP kapaliyken baskasinin molozu yaralamaz - TilterWreck_Client.lua debrisMayHurt)
  if TW.actorId and ev.by == nil then ev.by = TW.actorId end
  local list = getOnlinePlayers and getOnlinePlayers()
  if not list then sendServerCommand("TilterWreck", "shatter", ev) return end
  local r = TW.SHATTER_R
  for i = 0, list:size() - 1 do
    local pl = list:get(i)
    if pl and math.abs(pl:getX() - ev.x) <= r and math.abs(pl:getY() - ev.y) <= r then
      sendServerCommand(pl, "TilterWreck", "shatter", ev)
    end
  end
end

--- parcalanmayi her yere ulastir: tek oyunculuda dogrudan, sunucuda butun istemcilere
function TW.dispatch(ev)
  if ev.kind == nil then TW.claimEdge(ev.x, ev.y, ev.z, ev.side) end
  if isServer() then
    TW.sendNear(ev)
  elseif TW.shatter then
    ev.vel = ev.vel or { ev.vx or 0, ev.vy or 0, ev.vz or 0 }
    TW.shatter(ev)
  end
  -- ust kat destegi (Collapse.lua): kirilan duvar kenari
  if ev.kind == nil and not ev.noCollapse and TW.afterBreak then
    TW.afterBreak({ { x = ev.x, y = ev.y, z = ev.z, side = ev.side, sprite = ev.sprite, burst = ev.burst } })
  end
  -- yayilma: guclu darbe ayni duvar hattindaki komsu parcalari catlatir (yeterince buyukse onlar da kirilir)
  if ev.kind == nil and not isClient() and (ev.power or 0) > 1.2 and not ev.noSpread then
    local spill = ((ev.power or 1) - 1.0) * 0.45
    local cell = getCell()
    local a, b
    if ev.side == "N" then a, b = cell:getGridSquare(ev.x - 1, ev.y, ev.z), cell:getGridSquare(ev.x + 1, ev.y, ev.z)
    else a, b = cell:getGridSquare(ev.x, ev.y - 1, ev.z), cell:getGridSquare(ev.x, ev.y + 1, ev.z) end
    for k, s in ipairs({ a, b }) do
      local wall, info = TW.findWall(s, ev.side)
      if wall and info then
        local _, _, hp = TW.Fracture.resolve(info, 0)
        local nev = { iu = k == 1 and 0.9 or 0.1, iv = 0.8, vx = ev.vx, vy = ev.vy, vz = ev.vz, vel = ev.vel, power = 1.0, noSpread = true,
          seed = (ev.seed or 1) + k * 104729 }
        TW.damageWall(s, ev.side, hp * spill, nev)
      end
    end
  end
end

function TW.claimEdge(x, y, z, side)
  local sq = getCell():getGridSquare(x, y, z)
  if sq then TW.claim(sq, side) end
end

-- ---------- neden kayitlari ----------
local causes = {}          -- nesne -> { dir = {x, y} dunya, speed, power, side }
TW.causes = causes

function TW.markCause(obj, c) if obj then causes[obj] = c end end

-- balyoz: vanilla tamamlanmadan once vurulan nesne + yon (oyuncudan duvara) + kose yonu
if ISDestroyStuffAction and ISDestroyStuffAction.complete and not ISDestroyStuffAction.twWrapped then
  local orig = ISDestroyStuffAction.complete
  ISDestroyStuffAction.twWrapped = true
  function ISDestroyStuffAction:complete()
    local ok = pcall(function()
      local o, ch = self.item, self.character
      if o and ch and o.getSquare and o:getSquare() then
        local sq = o:getSquare()
        local side = nil
        if DESTROY_NORTH ~= nil and self.cornerCounter == DESTROY_NORTH then side = "N" end
        if DESTROY_WEST ~= nil and self.cornerCounter == DESTROY_WEST then side = "W" end
        TW.markCause(o, { dir = { sq:getX() + 0.5 - ch:getX(), sq:getY() + 0.5 - ch:getY() }, speed = 4.5, power = 0.9, side = side, tool = true })
      end
    end)
    -- 19 Kas: yapan oyuncu baglami (moloz sahibi + alt seviye safehouse denetimi, World.lua TW.asActor)
    return TW.asActor(self.character, orig, self)
  end
end

local function sidesOf(info)
  local s = {}
  if info.faceN ~= nil then s[#s + 1] = "N" end
  if info.faceW ~= nil then s[#s + 1] = "W" end
  return s
end

local function eventFor(sq, side, sprite, c, seed)
  local dx, dy = c.dir[1], c.dir[2]
  local l = sqrt(dx * dx + dy * dy)
  if l < 1e-3 then dx, dy, l = 0, 1, 1 end
  dx, dy = dx / l, dy / l
  local sp = c.speed or 4
  return { x = sq:getX(), y = sq:getY(), z = sq:getZ(), side = side, sprite = sprite, iu = c.iu or 0.5, iv = c.iv or 1.0,
    vx = dx * sp, vy = 0, vz = -dy * sp, power = c.power or 1, seed = seed or ZombRand(1, 2000000000) }
end
TW.eventFor = eventFor

local function onRemoved(obj)
  if isClient() or not obj or (TW.busy or 0) > 0 then return end
  local c = causes[obj]
  causes[obj] = nil
  if not c and instanceof(obj, "IsoThumpable") and obj:getHealth() <= 0 then
    -- yikilan oyuncu yapisi: en yakin zombiden / oyuncudan disari
    c = { dir = { ZombRand(-100, 101) / 100, ZombRand(-100, 101) / 100 }, speed = 3.5, power = 0.8 }
  end
  local leaf = false
  if not c and instanceof(obj, "IsoDoor") and obj:isDestroyed() then
    -- zombilerin kirdigi kapi kanadi (IsoDoor.destroy: destroyed = true, sonra kaldirma - javap): cerceve kalir,
    -- yalniz kanat parcalanir; duvar sayilmaz (ust kat / yayilma yok)
    c = { dir = { ZombRand(-100, 101) / 100, ZombRand(-100, 101) / 100 }, speed = 2.5, power = 0.7 }
    leaf = true
  end
  if not c and TW.recentBlast then c = TW.recentBlast(obj) end
  if not c then return end
  local sq = obj:getSquare()
  local name = TW.spriteName(obj)
  local info = TW.wallInfo(name)
  if sq and not info and not leaf then
    -- nedeni bilinen (balyoz / patlama) zemin karesi (ust katta) ya da mobilya: kendi dokusu / rengiyle parcalanir;
    -- vanilla kendi isini (malzeme dusurme) aynen yapar
    if sq:getZ() >= 1 and TW.floorInfo(name) then
      TW.dispatch({ kind = "floor", x = sq:getX(), y = sq:getY(), z = sq:getZ(), sprite = name, seed = ZombRand(1, 2000000000) })
      return
    end
    if TW.furnInfo(name) then
      local e = eventFor(sq, nil, name, { dir = c.dir, speed = (c.speed or 4) * 0.6, power = c.power })
      e.kind = "furn"; e.side = nil; e.count = 7
      TW.dispatch(e)
      return
    end
  end
  if not sq or not info or info.overlay then return end
  local sides = c.side and { c.side } or sidesOf(info)
  for _, side in ipairs(sides) do
    if not TW.claimed(sq:getX(), sq:getY(), sq:getZ(), side) then
      local ev = eventFor(sq, side, name, c)
      if leaf then ev.noCollapse = true; ev.noSpread = true end
      if c.tool and TW.toolsKeepBuildings() then ev.noCollapse = true end
      TW.dispatch(ev)
    end
  end
end
Events.OnObjectAboutToBeRemoved.Add(onRemoved)

-- ---------- patlama ----------
local blasts = {}
function TW.recentBlast(obj)
  local sq = obj:getSquare()
  if not sq then return nil end
  local now = getTimestampMs()
  for i = #blasts, 1, -1 do
    local b = blasts[i]
    if now - b.t > 3000 then table.remove(blasts, i)
    elseif math.abs(sq:getX() + 0.5 - b.x) < 5 and math.abs(sq:getY() + 0.5 - b.y) < 5 and sq:getZ() == b.z then
      return { dir = { sq:getX() + 0.5 - b.x, sq:getY() + 0.5 - b.y }, speed = 9, power = 1.2 }
    end
  end
  return nil
end

--- patlama enerjisi (J) kenara uzaklikla: guc 90 (boru bombasi) 0.5 karede ~108 kJ (tugla kirilir), 1.5'te ~42 (ahsap),
--- 3.5'te ~10 (alci)
function TW.blastEnergy(power, d) return power * 1500 / (1 + d * d) end

-- patlama kuyrugu: OnThrowableExplode aninda yalniz kayit (bomba patlamadan once takilma vardi: 9x9 karedeki butun
-- duvarlar ayni tick'te kalkip parcalaniyor + cokme denetimi yapiliyordu, patlamanin goruntusu bu tick'i bekliyordu).
-- Sonraki tick kenarlar taranip merkezden uzakliga gore siralanir, ardindan tick basina BLAST_OPS kenar islenir
-- kirilma = 1, catlatma = 1/3, dayanan duvar = 0: 12 duvarlik patlama ~0.1 sn'de disari dogru yayilir. Duvar islenirken yeniden sorulur.
local blastQ = {}
local BLAST_R, BLAST_OPS = 4, 2
TW.blastQ = blastQ

-- DELME SARJI (29 Eki, TilterWreck.BreachingCharge): patladigi karenin dort kenarindaki duvarlar - malzemesi ne olursa
-- olsun (beton dahil) - kareden disa dogru delinir; cevredeki duvarlar normal patlamayla catlar (power 70).
TW.BREACH = "TilterWreck.BreachingCharge"
local function isBreach(trap)
  local it = trap and trap.getItem and trap:getItem()
  return it ~= nil and it.getFullType ~= nil and it:getFullType() == TW.BREACH
end

--- karenin dort kenarindaki duvarlari del. donus: delinen kenar sayisi
function TW.breach(sq)
  local x, y, z = sq:getX(), sq:getY(), sq:getZ()
  local cell = getCell()
  local edges = { { sq, "N", 0, -1 }, { sq, "W", -1, 0 }, { cell:getGridSquare(x + 1, y, z), "W", 1, 0 }, { cell:getGridSquare(x, y + 1, z), "N", 0, 1 } }
  local n = 0
  for _, e in ipairs(edges) do
    local s, side = e[1], e[2]
    if s and TW.findWall(s, side) and TW.mayBreak(s, nil, side) then
      local r = TW.removeWall(s, side)
      if r then
        local ev = eventFor(s, side, r.sprite, { dir = { e[3], e[4] }, speed = 9, power = 1.5, iv = 1.0 })
        ev.window = r.window; ev.door = r.door; ev.extra = r.extra
        TW.dispatch(ev)
        n = n + 1
      end
    end
  end
  if TW.log then TW.log("delme sarji " .. x .. "," .. y .. "," .. z .. ": " .. n .. " duvar delindi") end
  return n
end

local function onExplode(trap, sq)
  if isClient() or not sq then return end
  local power = trap and trap.getExplosionPower and trap:getExplosionPower() or 0
  if power <= 0 then return end
  -- yikim sarji (Demolish.lua; kendi sandbox anahtari DemolitionCharges) patlayici duvar hasarindan bagimsiz
  if TW.onCharge then TW.onCharge(trap, sq) end
  -- 9 Kas: sandbox ExplosiveWalls kapali -> patlamalar duvar / mobilya kirmaz, fitil tutusmaz (vanilla patlama aynen)
  if not TW.sandbox("ExplosiveWalls", true) then return end
  if isBreach(trap) then TW.breach(sq) end
  local cx, cy, z = sq:getX() + 0.5, sq:getY() + 0.5, sq:getZ()
  blasts[#blasts + 1] = { x = cx, y = cy, z = z, t = getTimestampMs() }
  blastQ[#blastQ + 1] = { x = cx, y = cy, z = z, power = power }
  -- 1 Kas: yakindaki infilakli fitili tutustur (Cord.lua)
  if TW.cordBlast then TW.cordBlast(sq) end
end
TW.onExplode = onExplode
Events.OnThrowableExplode.Add(onExplode)

-- 28 Eki (C.56 tekrar): patlama mobilyayi da parcalar. Merkeze uzakliga gore enerji: FURN_J ustu kesin, yarisi ustu
-- yari ihtimalle (boru bombasi ~2.5 kareye kadar kesin, ~3.5'e kadar belki). Kap icerigi saclir (kirilganliga gore),
-- yerdeki esyalar 2 kare icinde kirilganliga gore kirilir. Duvar, zemin, cati, moloz, tuzak (bomba) dokunulmaz.
local FURN_J = 12000
local OBJ_R = 3

local function blastable(o, name)
  if not name or instanceof(o, "IsoWorldInventoryObject") or instanceof(o, "IsoTrap") then return false end
  if TW.wallInfo(name) or (o.getSquare and o:getSquare() and o == o:getSquare():getFloor()) then return false end
  if TW.isRoof and TW.isRoof(o) then return false end
  if TW.Rubble and TW.Rubble.isRubble(o) then return false end
  return TW.furnInfo(name) ~= nil or o:getContainer() ~= nil or string.find(name, "furniture", 1, true) ~= nil
    or string.find(name, "appliances", 1, true) ~= nil or string.find(name, "fixtures", 1, true) ~= nil
    or string.find(name, "location", 1, true) ~= nil
end

local function scanObjects(job, s, x, y, list)
  local dx, dy = x + 0.5 - job.x, y + 0.5 - job.y
  local d = sqrt(dx * dx + dy * dy)
  if d > OBJ_R + 0.5 then return end
  local objs = s:getObjects()
  local any = false
  -- 13 Kas (Workshop DANKE): sokak / kenar engelleri (korkuluk, yarim duvar, lamba, tel) dayanimlariyla; agac degil
  local obst = {}
  for _, f in ipairs(TW.findObstacles(s)) do
    if not f.info.tree then
      obst[f.obj] = true
      list[#list + 1] = { s = s, o = f.obj, name = f.name, obst = f.info, dx = dx, dy = dy, d = d }
      any = true
    end
  end
  for i = objs:size() - 1, 0, -1 do
    local o = objs:get(i)
    local name = TW.spriteName(o)
    if not obst[o] and blastable(o, name) then
      list[#list + 1] = { s = s, o = o, name = name, dx = dx, dy = dy, d = d }
      any = true
    end
  end
  if d <= 2 and s:getWorldObjects():size() > 0 then list[#list + 1] = { s = s, items = true, dx = dx, dy = dy, d = d } end
  return any
end

--- patlamanin nesneye etkisi. donus: islem maliyeti
local function blastObject(job, e)
  local s = e.s
  if not TW.mayBreak(s, nil) then return 0 end      -- 9 Kas: safehouse esyasi / mobilyasi
  if e.items then
    local wobs = s:getWorldObjects()
    local gone = {}
    for i = wobs:size() - 1, 0, -1 do
      local wo = wobs:get(i)
      local it = wo:getItem()
      if it and TW.itemSurvives and not TW.itemSurvives(it, 1.2 - 0.25 * (2 - e.d)) then gone[#gone + 1] = wo end
    end
    for _, wo in ipairs(gone) do s:transmitRemoveItemFromSquare(wo) end
    return #gone > 0 and 0.34 or 0
  end
  -- nesne hala yerinde mi (bir onceki islem kaldirmis olabilir)
  local objs = s:getObjects()
  local here = false
  for i = 0, objs:size() - 1 do if objs:get(i) == e.o then here = true; break end end
  if not here then return 0 end
  local energy = TW.blastEnergy(job.power, e.d)
  if e.obst then
    local hp = e.obst.hp or 10000
    if energy < hp * 0.5 or (energy < hp and ZombRand(2) == 0) then return 0 end
    local l0 = max(0.2, e.d)
    local sp0 = min(8, energy / 6000)
    return TW.smashObstacle(s, e.o, e.name, { e.dx / l0 * sp0, 0, -e.dy / l0 * sp0 }, e.obst) and 1 or 0
  end
  if energy < FURN_J * 0.5 or (energy < FURN_J and ZombRand(2) == 0) then return 0 end
  local mates = TW.gridMates(e.o)
  local c = e.o:getContainer()
  if c then
    local items = c:getItems()
    for i = items:size() - 1, 0, -1 do
      local it = items:get(i)
      c:Remove(it)
      if TW.dropItem then TW.dropItem(s, it, 0.6) end
    end
  end
  s:transmitRemoveItemFromSquare(e.o)
  TW.recalc(s)
  TW.smashMates(mates, 0.6)
  local l = max(0.2, e.d)
  local sp = min(8, energy / 6000)
  TW.dispatch({ kind = "furn", x = s:getX(), y = s:getY(), z = s:getZ(), sprite = e.name,
    info = TW.furnInfo(e.name) or (string.find(e.name, "appliances", 1, true) and { mat = "metal", r = 0.75, g = 0.75, b = 0.72 }) or { mat = "wood", r = 0.55, g = 0.45, b = 0.35 },
    vx = e.dx / l * sp, vy = 0, vz = -e.dy / l * sp, seed = ZombRand(1, 2000000000), count = 6 })
  return 1
end

local function scanBlast(job)
  local list = {}
  local cell = getCell()
  local cx, cy, z = job.x, job.y, job.z
  for x = floor(cx) - BLAST_R, floor(cx) + BLAST_R do
    for y = floor(cy) - BLAST_R, floor(cy) + BLAST_R do
      local s = cell:getGridSquare(x, y, z)
      if s then
        scanObjects(job, s, x, y, list)
        for _, side in ipairs({ "N", "W" }) do
          if TW.findBreakable(s, side) then
            local mx, my = x + 0.5, y + 0.5
            if side == "N" then my = y else mx = x end
            local dx, dy = mx - cx, my - cy
            list[#list + 1] = { s = s, side = side, dx = dx, dy = dy, d = sqrt(dx * dx + dy * dy) }
          end
        end
      end
    end
  end
  table.sort(list, function(a, b) return a.d < b.d end)
  job.list, job.i = list, 1
end

--- tek kenara enerji (J, Fragility carpani icinde): duvar kirilir ya da catlar. iv: darbe yuksekligi (1 = orta,
--- fitil 0.15 = dip). donus: islem maliyeti (1 kirildi, 0.34 catladi, 0 yok)
function TW.edgeBlast(s, side, energy, dx, dy, iv)
  -- 13 Kas: kenarda duvar yoksa cercevesiz kanat / vitrin cami (TW.findLeaf)
  local wall, info = TW.findWall(s, side)
  if not wall then
    wall, info = TW.findLeaf(s, side)
    if not wall or not TW.mayBreak(s, nil, side) or not TW.sandbox("ExplosiveWalls", true) then return 0 end
    local fr0 = (TW.sandbox and TW.sandbox("Fragility", 1.0)) or 1.0
    local ok0, ratio0 = TW.Fracture.resolve(info, energy * fr0)
    if not ok0 then return 0 end
    local r0 = TW.removeWall(s, side)
    if not r0 then return 0 end
    local ev0 = eventFor(s, side, r0.sprite, { dir = { dx, dy }, speed = min(20, 5 + 6 * sqrt(ratio0 - 1 + 0.01)), power = min(2, ratio0), iv = iv or 1.0 })
    ev0.window = r0.window; ev0.door = r0.door; ev0.extra = r0.extra; ev0.noCollapse = true; ev0.noSpread = true
    TW.dispatch(ev0)
    return 1
  end
  if not wall or not info then return 0 end
  if not TW.mayBreak(s, nil, side) or not TW.sandbox("ExplosiveWalls", true) then return 0 end
  local fr = (TW.sandbox and TW.sandbox("Fragility", 1.0)) or 1.0
  local ok, ratio = TW.Fracture.resolve(info, energy * fr)
  if not ok and ratio > 0.1 then
    TW.damageWall(s, side, energy, eventFor(s, side, nil, { dir = { dx, dy }, speed = 5, power = 0.5, iv = iv or 1.0 }))
    return 0.34
  end
  if ok then
    local r = TW.removeWall(s, side)
    if r then
      local sp = min(20, 5 + 6 * sqrt(ratio - 1 + 0.01))
      local ev = eventFor(s, side, r.sprite, { dir = { dx, dy }, speed = sp, power = min(2, ratio), iv = iv or 1.0 })
      ev.window = r.window; ev.door = r.door; ev.extra = r.extra
      TW.dispatch(ev)
      return 1
    end
  end
  return 0
end

local function blastEdge(job, e)
  if not e.side then return blastObject(job, e) end
  return TW.edgeBlast(e.s, e.side, TW.blastEnergy(job.power, e.d), e.dx, e.dy)
end

function TW.tickBlasts()
  local job = blastQ[1]
  if not job then return end
  if not job.list then scanBlast(job) return end
  local n = 0
  while n < BLAST_OPS and job.i <= #job.list do
    local e = job.list[job.i]
    job.i = job.i + 1
    n = n + blastEdge(job, e)
  end
  if job.i > #job.list then table.remove(blastQ, 1) end
end
Events.OnTick.Add(function() TW.tickBlasts() end)

return TW
