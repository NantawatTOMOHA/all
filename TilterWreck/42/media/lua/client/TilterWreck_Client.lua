-- Collapse (TilterWreck) - istemci: parcalarin 3B dunya esyasi olarak canlandirilmasi + arac carpmasi.
--
-- Parca = TilterWreck.TWF_<desen>_<hucre> giysi esyasi; ItemVisual.baseTexture = kirilan duvarin yuz dokusu.
-- Her tick: fizik adimi -> IsoWorldInventoryObject.setOffX/Y/Z (ag trafigi yok, javap: yalniz alan yazar) +
-- InventoryItem.setWorldX/Y/ZRotation + kare degisirse esya yeni kareye tasinir + FBO chunk'i yenilenir
-- (IsoObject.invalidateRenderChunkLevel(256) - setOffset'in kendi cagirdigi deger).
-- MP: parcalar her istemcide YEREL (sunucuya gitmez); duvarin kaldirilmasi sunucuda (TilterWreck_Server.lua).
require "TilterWreck/World"
require "TilterWreck/Physics"
require "TilterWreck/Causes"
require "TilterWreck/Collapse"
require "TilterWreck/Rubble"
require "TimedActions/TWClearDebrisAction"

local TW = TilterWreck
local M = TW.Math
local D = TW.Data
local floor, abs, sqrt, min, max = math.floor, math.abs, math.sqrt, math.min, math.max

local STEP = 1 / 60
local RENDER_DIRTY = 256

local V = { sim = nil, acc = 0, pieces = 0 }
TW.Visual = V

-- cizim yenileme (FBO): IsoGridSquare.invalidateRenderChunkLevel yalniz chunk.invalidateRenderChunkLevel(z) cagirir
-- (javap) -> birim (8x8 chunk, kat). V.dirty anahtari Lua'da bilinen koordinattan chunk + kat: ayni chunk'taki 30 hareketli
-- parca tick basina 1 Java cagrisi. Koordinati bilinmeyen kare kendisiyle anahtarlanir. Deger = kare.
local function chunkKey(x, y, z) return ((floor(x / 8) % 8192) * 8192 + floor(y / 8) % 8192) * 32 + z % 32 end
V.chunkKey = chunkKey

-- GOZ KIRPMA (javap B42): yerdeki 3B esya chunk dokusuna (FBO) WorldItemAtlas kaydi uzerinden cizilir; kayit anahtari
-- esyanin worldX/Y/ZRotation degerleri (ItemParams.isStillValid tam esitlik). Donus degisince yeni kayit acilir ve
-- ItemTextureDrawer kayit hazir olana kadar HICBIR SEY cizmez (entry.ready) -> o anki chunk yenilemesinde parca yok;
-- chunk bir daha yenilenene kadar da yok. Iki onlem: (1) donus ROT_Q dereceye yuvarlanir (yavas donen / oturan parca
-- her tick yeni kayit acmaz, ayni aci hazir kaydi bulur), (2) donusu degisen parcanin chunk'i sonraki iki tick yeniden
-- yenilenir (V.redraw -> redrawA -> redrawB): kayit o arada hazirdir, parca dokuya geri girer.
local ROT_Q, ROT_Q_FINAL = 15, 4
V.ROT_Q, V.ROT_Q_FINAL = ROT_Q, ROT_Q_FINAL

-- ATLAS BUTCESI (javap B42 WorldItemAtlas): her (model, doku, olcek*1000, renk, donus*1000) anahtari 512x512 atlas
-- dokusuna bir kez cizilir ve kayit oturum boyunca SILINMEZ (yalniz debug Reset); atlas dolunca yenisi acilir (renk +
-- derinlik dokusu). Yeni anahtar = kalici bellek + o anki cizimde bos (goz kirpma). Iki katli ev cokerken 600 ucan
-- parca her tick yeni aci + toz her guncellemede yeni olcek -> binlerce kayit, 9 FPS, Java heap doldu (OutOfMemoryError).
-- Onlem: parca basina (esya|doku|olcek|renk) bilinen acilar AT.known'da; bilinen aciya donmek serbest (yeni kayit yok).
-- Ucarken YENI aci jetonla (saniyede RATE, birikim BURST, oturumda MAX); jeton yoksa parca eski acisinda kalir, konum
-- yine akar. Ilk yerlesim (duvardaki durus) ve oturma acisi her zaman yazilir (kalici moloz = parca basina bir kayit).
local AT = { known = {}, n = 0, flight = 0, tokens = 20, RATE = 60, BURST = 20, MAX = 5000, DUST_SQ = 0.2 }
V.atlas = AT
function V.atlasReset() AT.known, AT.n, AT.flight, AT.tokens = {}, 0, 0, AT.BURST end
function V.atlasRefill(dt) AT.tokens = min(AT.BURST, AT.tokens + dt * AT.RATE) end
function V.atlasAllow(d, ax, az, ay, must)
  local pk = d.pk
  if not pk then pk = tostring(d.item); d.pk = pk end
  local set = AT.known[pk]
  if not set then set = {}; AT.known[pk] = set end
  local rk = ((ax + 400) * 1000 + az + 400) * 1000 + ay + 400
  if set[rk] then return true end
  if not must then
    if AT.tokens < 1 or AT.flight >= AT.MAX then return false end
    AT.tokens = AT.tokens - 1
    AT.flight = AT.flight + 1
  end
  set[rk] = true
  AT.n = AT.n + 1
  if AT.n % 1000 == 0 then TW.log("atlas: " .. AT.n .. " kayit (ucus " .. AT.flight .. ")") end
  return true
end
-- toz olcegi sabit adimda (surekli buyume her guncellemede yeni kalici kayit acardi): 3 renk x 5 asama x ~20 olcek
function V.dustScale(s) return max(AT.DUST_SQ, floor(s / AT.DUST_SQ + 0.5) * AT.DUST_SQ) end
V.redraw = {}
local redrawA, redrawB = {}, {}
local function flushDirty()
  local n = 0
  for k, sq in pairs(redrawA) do V.dirty[k] = sq end
  for k, sq in pairs(redrawB) do V.dirty[k] = sq end
  for _, sq in pairs(V.dirty) do n = n + 1; sq:invalidateRenderChunkLevel(RENDER_DIRTY) end
  V.dirty = {}
  redrawB, redrawA, V.redraw = redrawA, V.redraw, {}
  return n
end
V.flushDirty = flushDirty

local sandbox = TW.sandbox

local function ensureSim()
  if not V.sim then
    V.sim = TW.Physics.new(TW.WorldQuery)
    V.sim.onSleep = function(b) V.place(b, true); V.expire(b) end
  end
  return V.sim
end

-- govdenin dunya esyasini fizik konumuna getir
function V.place(b, final)
  local d = b.data
  if not d or not d.item then return end
  -- konum ve donus ayri ayri: son YAZILANDAN 2 mm / ~0.7 dereceden az degisen alan yazilmaz (kayan parcada 3 donus
  -- cagrisi + euler, donen ama yerinde parcada 3 konum cagrisi atlanir; ikisi de az ise hic)
  local p, q, lp, lq = b.p, b.q, d.lp, d.lq
  local setPos = final or not lp or abs(p[1] - lp[1]) + abs(p[2] - lp[2]) + abs(p[3] - lp[3]) >= 0.002
  local setRot = final or not lq or abs(q[1] * lq[1] + q[2] * lq[2] + q[3] * lq[3] + q[4] * lq[4]) < 0.99998
  if not setPos and not setRot then
    V.skipped = (V.skipped or 0) + 1
    return
  end
  if setPos then
    if lp then lp[1], lp[2], lp[3] = p[1], p[2], p[3] else d.lp = { p[1], p[2], p[3] } end
  end
  if setRot then
    if lq then lq[1], lq[2], lq[3], lq[4] = q[1], q[2], q[3], q[4] else d.lq = { q[1], q[2], q[3], q[4] } end
  end
  local x, y, z = M.toWorld(p)
  local lvl = floor(z + 0.04)
  local tx, ty = floor(x), floor(y)
  local sq = d.sq
  -- karenin koordinatlari Lua'da tutulur (Kahlua -> Java cagrisi yansima ile pahali; tick basina 6 cagri az)
  if sq and not d.sqx then d.sqx, d.sqy, d.sqz = sq:getX(), sq:getY(), sq:getZ() end
  if not sq or d.sqx ~= tx or d.sqy ~= ty or d.sqz ~= lvl then
    local nsq = getCell():getGridSquare(tx, ty, lvl)
    if nsq then
      if d.wobj and sq then
        sq:removeWorldObject(d.wobj)
        V.dirty[chunkKey(d.sqx, d.sqy, d.sqz)] = sq
      end
      nsq:AddWorldInventoryItem(d.item, x - tx, y - ty, max(0, z - lvl), false)
      d.wobj = d.item:getWorldItem()
      d.sq = nsq
      d.sqx, d.sqy, d.sqz = tx, ty, lvl
      sq = nsq
    end
  end
  if d.wobj and setPos then
    d.wobj:setOffX(x - d.sqx)
    d.wobj:setOffY(y - d.sqy)
    d.wobj:setOffZ(max(0, z - d.sqz))
  end
  if setRot then
    -- donus adima yuvarlanir: yeni aci = yeni atlas kaydi (bkz. V.redraw); ayni aci tekrar gelince hazir kayit kullanilir
    local keepFinal = final and (d.own or isClient())
    local qs = keepFinal and ROT_Q_FINAL or ROT_Q
    local ax, az, ay = M.euler(b.R)
    ax, az, ay = floor(ax / qs + 0.5) * qs, floor(az / qs + 0.5) * qs, floor(ay / qs + 0.5) * qs
    if (ax ~= d.ax or az ~= d.az or ay ~= d.ay) and V.atlasAllow(d, ax, az, ay, keepFinal or d.ax == nil) then
      d.ax, d.az, d.ay = ax, az, ay
      d.item:setWorldXRotation(ax)
      d.item:setWorldZRotation(az)
      d.item:setWorldYRotation(ay)
      if sq then V.redraw[chunkKey(d.sqx, d.sqy, d.sqz)] = sq end
    end
  end
  if sq then V.dirty[chunkKey(d.sqx, d.sqy, d.sqz)] = sq end
  if final and d.wobj then
    -- KALICI MOLOZ (27 Eki): tek oyunculuda oturan parca 3B yer esyasi olarak KALMAZ - CONV_MS sonra kalkar, hacmi
    -- karedeki 2B moloz yiginina eklenir (V.flushConv -> TW.Rubble). Dusen gercek esya (own) ve MP istemcisi haric
    -- (MP'de parcalar yerel, kalici molozu sunucu yazar).
    if not d.own and not isClient() then
      if not d.conv then
        d.conv = true
        V.convQ[#V.convQ + 1] = { b = b, t = getTimestampMs() + V.CONV_MS }
      end
      return
    end
    d.item:getModData().twSettled = getGameTime():getWorldAgeHours()
    if sq then V.capQueue[sq] = true end
  end
end

-- DONUSUM: oturan parca CONV_MS sonra (hala uyuyorsa; yeniden uyandiysa bekler) dunyadan kalkar, hacmi (kutle /
-- yogunluk) ve rengi kare + malzeme basina toplanip TW.Rubble.add ile tek seferde yigina eklenir. Tick basina en cok
-- CONV_PER_TICK parca. Oturma ani rotasyonu yazilmaz (atlas: parca zaten kalkacak).
V.CONV_MS = 1500
V.CONV_PER_TICK = 80
V.convQ = {}
local function convAdd(agg, sq, x, y, z, mat, vol, rgb)
  local k = (x * 65536 + y) * 32 + z
  local a = agg[k]
  if not a then a = { sq = sq, m = {} }; agg[k] = a end
  mat = TW.Rubble.matOf(mat)
  local e = a.m[mat]
  if not e then e = { v = 0, cv = 0, r = 0, g = 0, b = 0 }; a.m[mat] = e end
  e.v = e.v + vol
  if rgb and rgb[1] then e.cv = e.cv + vol; e.r = e.r + rgb[1] * vol; e.g = e.g + rgb[2] * vol; e.b = e.b + rgb[3] * vol end
end
local function convFlush(agg)
  for _, a in pairs(agg) do
    for mat, e in pairs(a.m) do
      if e.cv > 0 then TW.Rubble.add(a.sq, mat, e.v, e.r / e.cv, e.g / e.cv, e.b / e.cv) else TW.Rubble.add(a.sq, mat, e.v) end
    end
  end
end
function V.flushConv(now)
  local q = V.convQ
  if #q == 0 then return 0 end
  local keep, agg, n = {}, {}, 0
  for _, e in ipairs(q) do
    local b = e.b
    local d = b.data
    if not d or not d.item then
      -- zaten kalkti (temizlik / sinir)
    elseif n >= V.CONV_PER_TICK or e.t > now then
      keep[#keep + 1] = e
    elseif not b.asleep then
      e.t = now + V.CONV_MS
      keep[#keep + 1] = e
    else
      n = n + 1
      -- 6 Kas: oyuncu uzaklastiysa d.sq bosalan chunk'in eski nesnesi olabilir (chunk null -> vanilla NPE). Kare yeniden
      -- alinir; yuklu degilse parca chunk'la kaydedilmistir, kare yuklenince yigina doner (V.onLoadSquare).
      local sq = d.sqx and getCell():getGridSquare(d.sqx, d.sqy, d.sqz)
      if sq and d.wobj and (not d.wobj.getSquare or d.wobj:getSquare() == sq) then
        sq:removeWorldObject(d.wobj)
        V.dirty[chunkKey(d.sqx, d.sqy, d.sqz)] = sq
        convAdd(agg, sq, d.sqx, d.sqy, d.sqz, d.mat, b.m / TW.Rubble.rho(d.mat) * TW.rubbleScale(), d.rgb)
      end
      d.item, d.wobj, d.split = nil, nil, nil
      b.gone = true
      V.anyGone = true
    end
  end
  V.convQ = keep
  convFlush(agg)
  return n
end

-- kare basina moloz siniri (sandbox DebrisPerSquare): fazlasinin en eskisi kalkar. Fizik dongusu disinda (V.tick sonu).
V.capQueue = {}
function V.capSquare(sq)
  local cap = sandbox("DebrisPerSquare", 24)
  local wobs = sq:getWorldObjects()
  if not wobs or wobs:size() <= cap then return 0 end
  local list = {}
  for i = 0, wobs:size() - 1 do
    local wo = wobs:get(i)
    local it = wo and wo:getItem()
    local md = it and it:getModData()
    if md and md.twDebris then list[#list + 1] = { wo = wo, it = it, t = md.twSettled or 1e12 } end
  end
  if #list <= cap then return 0 end
  table.sort(list, function(a, b) return a.t < b.t end)
  local drop = {}
  for k = 1, #list - cap do
    drop[list[k].it] = true
    sq:removeWorldObject(list[k].wo)
  end
  local sim = V.sim
  if sim then
    local keep = {}
    for _, b in ipairs(sim.bodies) do
      if b.data and drop[b.data.item] then V.pieces = V.pieces - 1 else keep[#keep + 1] = b end
    end
    sim.bodies = keep
  end
  V.dirty[sq] = sq
  return #list - cap
end

local function flushCaps()
  V.flushConv(getTimestampMs())
  V.flushLoadRubble()
  -- yigina donen parcalarin govdeleri (oturma ani fizik adiminin icinde; liste burada temizlenir)
  if V.anyGone and V.sim then
    V.anyGone = false
    local keep = {}
    for _, b in ipairs(V.sim.bodies) do if not b.gone then keep[#keep + 1] = b end end
    V.sim.bodies = keep
    V.pieces = #keep
  end
  local any = false
  for _ in pairs(V.capQueue) do any = true; break end
  if not any then return end
  local q = V.capQueue
  V.capQueue = {}
  for sq, _ in pairs(q) do V.capSquare(sq) end
end
V.flushCaps = flushCaps

-- oyuncudan cok uzaktaki (60 kare) hareketli parca hemen yerine oturtulur: baskasinin uzak carpmasi (MP) ya da
-- yuklenmemis kareler islemci yemesin
local FAR2 = 60 * 60
local function sleepFar(sim)
  local pl = getPlayer()
  if not pl then return end
  local px, py = pl:getX(), pl:getY()
  for _, b in ipairs(sim.bodies) do
    if not b.asleep then
      local dx, dy = b.p[1] - px, -b.p[3] - py
      if dx * dx + dy * dy > FAR2 then
        b.asleep = true
        b.pin = nil
        b.v[1], b.v[2], b.v[3], b.w[1], b.w[2], b.w[3] = 0, 0, 0, 0, 0, 0
        if sim.onSleep then sim.onSleep(b) end
      end
    end
  end
end
V.sleepFar = sleepFar
local farT = 0

--- kirilma parcalarini sahneye koy (Fracture.pieces ciktisi)
-- dogum kuyrugu (amortisman): tick basina en cok SPAWN_PER_TICK govde; bir evin cokmesi (cati + zemin + ust duvar +
-- mobilya = yuzlerce parca) tek tick'te binlerce Java cagrisi ve fizik sicramasi yapip oyunu donduruyordu. Kalanlar
-- sonraki tick'lere yayilir (300 parca ~8 tick = 0.13 sn, fark edilmez). Kuyruk 300'u asarsa fazlasi dogmaz.
local SPAWN_PER_TICK = 40
local SPAWN_QMAX = 300
local spawnQ, qHead, qTail = {}, 1, 0
local spawnLeft = SPAWN_PER_TICK
local spawnOne

-- 9 Kas: Mod Ayarlari "Destruction effects" (TilterWreck_Crane.lua fx_level): 1 tam, 2 azaltilmis, 3 en az, 4 kapali.
-- Pay disinda kalan parca fizige girmez, hacmi dogrudan yigina gider (tek oyunculu; MP molozu sunucu yazar).
V.FX_SHARE = { 1, 0.45, 0.15, 0 }
local fxT, fxShare, fxAcc = 0, 1, 0
function V.fxShare()
  local now = getTimestampMs()
  if now > fxT then
    fxT = now + 1000
    local C = TW.CraneClient
    local o = C and C.opts and C.opts:getOption("fx_level")
    local i = o and o:getValue() or 1
    fxShare = V.FX_SHARE[i] or 1
  end
  return fxShare
end
--- bu parca dogsun mu (pay kadar, esit aralikli)
function V.fxKeep()
  local s = V.fxShare()
  if s >= 1 then return true end
  fxAcc = fxAcc + s
  if fxAcc >= 1 then fxAcc = fxAcc - 1; return true end
  return false
end

function V.spawn(list)
  for _, p in ipairs(list) do
    if V.curBy ~= nil and p.by == nil then p.by = V.curBy end
    if not V.fxKeep() then
      if not isClient() then V.directRubble(p) end
    elseif qTail - qHead + 1 < SPAWN_QMAX then
      qTail = qTail + 1
      spawnQ[qTail] = p
    elseif not isClient() then
      V.directRubble(p)
    end
  end
  V.flushSpawn()
end

-- HAREKETLI PARCA SINIRI (27 Eki): olcum - 400-500 hareketli parcada TEK fizik adimi 35-42 ms (butce bolemez), oyun
-- 13-17 FPS. Ayni anda en cok ACTIVE_CAP govde simule edilir (bu tick dogan dahil); doluluk %60'i asinca 1.5 kg alti
-- kucuk parcalar da. Fazlasi fizige girmez: atildigi yone ~0.3 sn'lik yol, ustunde zemin olmayan kat asagi inilir, hacmi
-- ~0.9 sn sonra o karenin yiginina eklenir (tek oyunculu; MP istemcisinde yalniz dogmaz - kalici molozu sunucu yazar).
V.ACTIVE_CAP = 120
V.MP_CAP_SHARE = 0.75     -- MP istemcisi: ag gecikmesiyle kirilmalar topak gelir, sinir biraz daha dusuk
V.HALF_RATE_N = 60       -- bundan cok hareketli govdede fizik adimi 1/30 sn (tick basina yarim is)
V.spawnedTick, V.direct = 0, 0
function V.directRubble(p)
  if isClient() or not p.pos then return end
  local pos, v = p.pos, p.v or { 0, 0, 0 }
  local x, y, h = pos[1] + v[1] * 0.3, -pos[3] - v[3] * 0.3, pos[2]
  local z = floor(h / D.LEVEL_H + 0.04)
  local tx, ty = floor(x), floor(y)
  local cell = getCell()
  local sq = cell:getGridSquare(tx, ty, z)
  while z > 0 and (not sq or not sq:getFloor()) do
    z = z - 1
    sq = cell:getGridSquare(tx, ty, z)
  end
  if not sq then return end
  V.loadRubble[#V.loadRubble + 1] = { x = tx, y = ty, z = z, mat = p.mat, vol = (p.mass or 1) / TW.Rubble.rho(p.mat) * TW.rubbleScale(),
    rgb = { TW.Rubble.colorOf(p.item, p.face, p.tint) }, t = getTimestampMs() + 900 }
  V.direct = V.direct + 1
end

function V.flushSpawn()
  while spawnLeft > 0 and qHead <= qTail do
    local p = spawnQ[qHead]
    spawnQ[qHead] = nil
    qHead = qHead + 1
    spawnLeft = spawnLeft - 1
    spawnOne(p)
  end
  if qHead > qTail then spawnQ, qHead, qTail = {}, 1, 0 end
end

function V.queued() return qTail - qHead + 1 end
function V.newTick() spawnLeft = SPAWN_PER_TICK; V.spawnedTick = 0; V.flushSpawn() end

spawnOne = function(p)
  local sim = ensureSim()
  local maxN = sandbox("MaxPieces", 400)
  do
    if V.pieces >= maxN then V.trim(maxN * 0.8) end
    -- hepsi hareketliyse kirpma yer acmaz: sert ust sinir (yeni parca dogmaz; donmaya karsi sigorta)
    if V.pieces >= maxN * 1.25 then return end
    local act = (sim.nAct or 0) + V.spawnedTick
    -- 9 Kas (Workshop Minidoracat): sinir MP istemcisinde de (eskiden yalniz tek oyunculu - istemci 500 parca simule
    -- ediyordu). MP istemcisinde fazla parca hic dogmaz (kalici molozu sunucu yazar); tek oyunculuda hacmi yigina gider.
    local cap = V.ACTIVE_CAP * (isClient() and V.MP_CAP_SHARE or 1)
    if act >= cap or (act >= cap * 0.6 and (p.mass or 1) < 1.5) then
      if not isClient() then V.directRubble(p) end
      return
    end
    local item = instanceItem(p.item)
    if not item then TW.log("spawn: esya yok " .. tostring(p.item)) end
    if item then
      local vis = item:getVisual()
      if vis then vis:setBaseTexture(p.face) end
      if p.scale then item:setWorldScale(p.scale) end
      if p.tint then
        item:setColorRed(p.tint[1]); item:setColorGreen(p.tint[2]); item:setColorBlue(p.tint[3])
        item:setCustomColor(true)
      end
      item:setCondition(0)
      item:getModData().twDebris = p.mat or true
      local b = sim:add({ pts = p.pts, thick = p.thick, mass = p.mass, pos = p.pos, q = p.q, v = p.v, w = p.w, delay = p.delay,
        data = { item = item, split = p.split, mat = p.mat, by = p.by, rgb = { TW.Rubble.colorOf(p.item, p.face, p.tint) },
          pk = p.item .. "|" .. tostring(p.face) .. "|" .. tostring(p.scale) .. (p.tint and ("|" .. p.tint[1] .. "," .. p.tint[2] .. "," .. p.tint[3]) or "") } })
      V.place(b, false)
      V.pieces = V.pieces + 1
      V.spawnedTick = V.spawnedTick + 1
    end
  end
end

--- en eski uyuyan parcalari simulasyondan cikar (esya dunyada kalir) - liste buyumesin
function V.trim(keep)
  local sim = V.sim
  if not sim then return end
  local out, n = {}, #sim.bodies
  local drop = n - keep
  for _, b in ipairs(sim.bodies) do
    if drop > 0 and b.asleep then drop = drop - 1; V.pieces = V.pieces - 1 else out[#out + 1] = b end
  end
  sim.bodies = out
end

local BUDGET_MS = 6          -- tick basina fizik butcesi: asilirsa zaman birakilir (an icin yavas cekim, donma yok)
local MP_LIFE_MS = 120000    -- MP: istemcinin yerel gorsel parcalari durduktan sonra (kalici moloz sunucuda)

-- parca oyuncuya carpar: carpma yuksekligine gore bas / govde / bacak hasari, enerjiye gore sendeler ya da duser
-- (vanilla itilme: setBumpType("stagger") + BumpFall, DebugContextMenu ile ayni). Yalniz yerel oyuncu (MP'de de
-- kendi karakterin - parcalar istemcide yerel).
-- 9 Kas (Workshop Minidoracat: "moloz hasarinda PvP denetimi yok"): MP'de baska bir oyuncunun kirdigi duvarin parcasi
-- PvP kapaliyken (ya da guvenlik acikken) yaralamaz. Kendi kirdigin ve sahipsiz cokme (zamanla coken bina) yaralar.
function V.debrisMayHurt(pl, by)
  if not isClient() or by == nil or by < 0 then return true end
  if pl.getOnlineID and pl:getOnlineID() == by then return true end
  local so = getServerOptions and getServerOptions()
  if so and not so:getBoolean("PVP") then return false end
  local sf = pl.getSafety and pl:getSafety()
  if sf and sf:isEnabled() then return false end
  return true
end

local function hitPlayer(pl, b, sp, h)
  if not sandbox("DebrisHurtsPlayers", true) then return end
  if not V.debrisMayHurt(pl, b.data and b.data.by) then return end
  if pl:getVehicle() or (pl:getModData().twHitT or 0) > getTimestampMs() then return end
  -- 6 Kas: NPC modlarinin bazi karakterlerinde BodyDamage yok (A-Life)
  local body = pl:getBodyDamage()
  if not body then return end
  pl:getModData().twHitT = getTimestampMs() + 600
  local e = 0.5 * b.m * sp * sp
  local part = h > 1.45 and BodyPartType.Head or (h > 0.85 and BodyPartType.Torso_Upper or (ZombRand(2) == 0 and BodyPartType.UpperLeg_L or BodyPartType.UpperLeg_R))
  local bp = body:getBodyPart(part)
  -- 31 Eki: giyilen koruma (vanilla cizilme savunmasi, ISCharacterProtection ile ayni): baret basa 80 -> hasar %72 azalir
  local def = min(95, pl:getBodyPartClothingDefense(BodyPartType.ToIndex(part), false, false) or 0)
  if bp then
    bp:AddDamage(min(30, e * 0.025) * (1 - def * 0.009))
    if e > 60 and def < 50 and ZombRand(3) == 0 then bp:setScratched(true, true) end
  end
  pl:setBumpType("stagger")
  pl:setVariable("BumpDone", false)
  pl:setVariable("BumpFall", e > 180)
  pl:setVariable("BumpFallType", "pushedFront")
  TW.log("oyuncuya carpti: " .. string.format("%.1f", b.m) .. " kg " .. string.format("%.1f", sp) .. " m/s " .. string.format("%.0f", e) .. " J")
end

-- hizli ucan agir parca zombiye carparsa devirir + hasar (yalniz tek oyunculu: MP'de zombi sahibince esitlenir)
local function hitCharacters(sim)
  local mp = isClient()
  local cell = getCell()
  for _, b in ipairs(sim.bodies) do
    if not b.asleep and b.m > 1.5 then
      local v = b.v
      local sp2 = v[1] * v[1] + v[2] * v[2] + v[3] * v[3]
      if sp2 > 12 then
        local x, y, z = M.toWorld(b.p)
        local sq = cell:getGridSquare(floor(x), floor(y), floor(z + 0.04))
        local mov = sq and sq:getMovingObjects()
        if mov then
          for i = 0, mov:size() - 1 do
            local zed = mov:get(i)
            local isPl = instanceof(zed, "IsoPlayer") and zed:isLocalPlayer()
            if (isPl or (not mp and instanceof(zed, "IsoZombie"))) and not (b.hit and b.hit[zed]) then
              local dx, dy = zed:getX() - x, zed:getY() - y
              local h = b.p[2] - zed:getZ() * D.LEVEL_H
              if dx * dx + dy * dy < 0.2 and h > 0.05 and h < 1.9 then
                b.hit = b.hit or {}
                b.hit[zed] = true
                local sp = sqrt(sp2)
                -- oyuncu: yeni dogan parca (balyozu vuranin dibinde) ve oyuncudan uzaklasan parca sayilmaz
                local toward = v[1] * dx - v[3] * dy > 0 or v[2] < -3
                if isPl then
                  if b.life > 0.25 and toward then hitPlayer(zed, b, sp, h) end
                else
                  zed:setHealth(zed:getHealth() - b.m * sp * 0.012)
                  zed:knockDown(false)
                end
                v[1], v[2], v[3] = v[1] * 0.45, v[2] * 0.45, v[3] * 0.45
              end
            end
          end
        end
      end
    end
  end
end

V.hitCharacters = hitCharacters

-- yere / duvara sert carpan parca: malzemesine gore dusme sesi (saniyede en cok 8, parca basina 0.3 sn)
local IMPACT = { wood = "PlankDrop", plaster = "PlankBrokenDrop", brick = "MaceStoneDrop", concrete = "MaceStoneDrop",
  metal = "MetalPipeDrop", glass = "GlassShivDrop" }
local sndBudget, sndT, puffBudget = 0, 0, 0
local function impactSounds(sim)
  local now = getTimestampMs()
  if now - sndT > 1000 then sndT = now; sndBudget = 8; puffBudget = 4 end
  for _, b in ipairs(sim.bodies) do
    local hit = b.impact
    b.impact = nil
    if hit and hit > 2.2 and b.m > 0.6 and sndBudget > 0 and (b.sndT or 0) < now then
      local d = b.data
      local mat = d and d.item and d.item:getModData().twDebris
      local name = IMPACT[type(mat) == "string" and mat or "plaster"]
      if name and d.sq then
        b.sndT = now + 300
        sndBudget = sndBudget - 1
        getSoundManager():PlayWorldSound(name, d.sq, 0, 12, math.min(1, 0.25 + hit * 0.08), false)
      end
      -- agir parca sert oturunca kucuk toz pufu (alci / tugla / beton)
      if hit > 4 and b.m > 8 and puffBudget > 0 and mat ~= "glass" and mat ~= "metal" and mat ~= "wood" then
        puffBudget = puffBudget - 1
        local x, y = M.toWorld(b.p)
        V.dust(x, y, b.p[2] - 0.1, type(mat) == "string" and mat or "plaster", 1, 0.05)
      end
    end
  end
end

-- ikincil kirilma: sert carpan iri parca (Fracture.shouldSplit) 2-3 kucuk parcaya bolunur - tick basina en cok 3;
-- fizik butcesi asildiysa (agir sahne) bolunme yok
local function splitHard(sim)
  local fr = sandbox("Fragility", 1.0)
  local maxN = sandbox("MaxPieces", 400)
  local done, spawn, gone = 0, nil, nil
  for _, b in ipairs(sim.bodies) do
    local d = b.data
    local s = d and d.split
    if s and done < 3 and not V.over and V.pieces < maxN * 0.9 and TW.Fracture.shouldSplit(s, b.impact, b.m, fr) then
      done = done + 1
      spawn = spawn or {}
      gone = gone or {}
      gone[b] = true
      -- 10 Kas: bolunen parca yapanin kimligini tasir (V.debrisMayHurt)
      for _, c in ipairs(TW.Fracture.split(s, b, ZombRand(1, 2000000000), b.impact)) do c.by = d.by; spawn[#spawn + 1] = c end
      if d.wobj and d.sq then
        d.sq:removeWorldObject(d.wobj)
        V.dirty[d.sq] = d.sq
        local name = IMPACT[s.mat or "plaster"]
        if name and sndBudget > 0 then
          sndBudget = sndBudget - 1
          getSoundManager():PlayWorldSound(name, d.sq, 0, 14, 1.0, false)
        end
      end
      local x, y = M.toWorld(b.p)
      V.dust(x, y, b.p[2], s.mat, 1, 0.1)
      TW.log("bolundu " .. tostring(s.mat) .. " kusak " .. (s.gen or 0) .. " carpma " .. string.format("%.1f", b.impact or 0) .. " m/s")
    end
  end
  if not gone then return end
  local keep = {}
  for _, b in ipairs(sim.bodies) do if gone[b] then V.pieces = V.pieces - 1 else keep[#keep + 1] = b end end
  sim.bodies = keep
  V.spawn(spawn)
end
V.splitHard = splitHard

local expiring = {}
function V.tick(dt)
  local now = getTimestampMs()
  if #expiring > 0 and expiring[1].t <= now then
    local keep = {}
    for _, e in ipairs(expiring) do
      if e.t <= now then
        if e.sq and e.wobj then e.sq:removeWorldObject(e.wobj); e.sq:invalidateRenderChunkLevel(RENDER_DIRTY) end
      else keep[#keep + 1] = e end
    end
    expiring = keep
  end
  local sim = V.sim
  -- sayac = simulasyondaki govde sayisi (dusen esya sayilmayip cikarilirken dusuluyordu -> eksiye inip parca siniri ve
  -- kaba kirilma (LOD) devre disi kaliyordu; her tick esitlenir)
  V.pieces = sim and #sim.bodies or 0
  if not sim or #sim.bodies == 0 then
    flushCaps()
    flushDirty()
    return
  end
  if sim:activeCount() == 0 and #sim.obstacles == 0 then
    if #sim.bodies > 120 then V.trim(60) end
    flushCaps()
    flushDirty()
    return
  end
  V.atlasRefill(dt)
  V.acc = min(V.acc + dt, STEP * 4)
  local stepped = false
  local t0 = getTimestampMs()
  V.over = false
  local stepDt = (sim.nAct or 0) > V.HALF_RATE_N and STEP * 2 or STEP
  while V.acc >= stepDt do
    sim:step(stepDt)
    V.acc = V.acc - stepDt
    stepped = true
    if getTimestampMs() - t0 > BUDGET_MS then V.acc = 0; V.over = true; break end
  end
  V.perf.phys = V.perf.phys + (getTimestampMs() - t0)
  if not stepped then flushCaps(); flushDirty() return end
  if now - farT > 500 then farT = now; sleepFar(sim) end
  if now - (V.cacheT or 0) > 1000 then V.cacheT = now; TW.WorldQuery.resetCache() end
  hitCharacters(sim)
  splitHard(sim)
  impactSounds(sim)
  local tp, nc = getTimestampMs(), 0
  for _, b in ipairs(sim.bodies) do
    if b.moved then b.moved = false; V.place(b, false) end
  end
  flushCaps()
  nc = flushDirty()
  V.perf.place = V.perf.place + (getTimestampMs() - tp)
  V.perf.chunks = V.perf.chunks + nc
end

-- MP: duran yerel parca bir sure sonra kalkar (sunucuya ait degil; yerden alinamaz, kayda girmez)
function V.expire(b)
  local d = b.data
  if isClient() and d and d.wobj and not d.own then
    expiring[#expiring + 1] = { t = getTimestampMs() + MP_LIFE_MS, sq = d.sq, wobj = d.wobj }
  end
end
V.dirty = {}

-- ---------- on yukleme: parca modeli kirilmadan once hazir olsun ----------
-- Oyun her (model, doku) cifti icin ayri bir model kurar ve EZSAMANSIZ yukler (ItemModelRenderer.renderMain ->
-- ModelManager.loadAdditionalModel; hazir olana kadar RenderStatus.Loading = esya hic cizilmez). Duvarin kendi
-- dokusu ilk kez kirilinca 20 yeni cift kuyruga girer; surus sirasinda yukleyici chunk da okudugu icin parcalar
-- ucarken gorunmez, yere oturduktan sonra belirirdi. Cozum: arac yaklasirken / ilk darbede (cip) ayni ciftlerden
-- minik (olcek 0.01) birer esya kisa sure dunyaya konur - cizilmeye calisilinca model yuklenir ve oyun onu bellekte
-- tutar (modelMap, bosaltilmaz). Desen konumdan secildigi icin (Fracture.patternAt) liste kirilmadan bellidir.
local warmed = {}       -- "esya|doku" -> true
local warmEdges = {}    -- kenar -> true (ayni duvari bir daha listeleme)
local warmEdgeN = 0
local warmItems = {}
local WARM_MS = 2500

-- oyuncunun karesi ve komsulari (yer ganimeti penceresi bunlari listeler) yerine 3 kare otesi: minik esya listede gorunmesin
local function awayFromPlayer(sq)
  local pl = getPlayer()
  if not pl then return sq end
  local px, py = floor(pl:getX()), floor(pl:getY())
  local x, y = sq:getX(), sq:getY()
  if abs(x - px) > 1 or abs(y - py) > 1 then return sq end
  return getCell():getGridSquare(px + (x >= px and 3 or -3), py, sq:getZ()) or sq
end

-- life (ms, istege bagli): model yuklemesi ilk cizim denemesinde baslar, esya kalkinca iptal olmaz - kisa omur yeter
function V.warm(sq, list, life)
  if not sq or not list or V.fxShare() <= 0 then return 0 end
  local n = 0
  local moved = false
  for _, w in ipairs(list) do
    local key = w.item .. "|" .. w.face
    if not warmed[key] then
      local item = instanceItem(w.item)
      if not moved then moved = true; sq = awayFromPlayer(sq) end
      if item then
        warmed[key] = true
        local vis = item:getVisual()
        if vis then vis:setBaseTexture(w.face) end
        item:setWorldScale(0.01)
        item:getModData().twWarm = true
        sq:AddWorldInventoryItem(item, 0.5, 0.5, 0, false)
        local wo = item:getWorldItem()
        if wo then warmItems[#warmItems + 1] = { sq = sq, wobj = wo, t = getTimestampMs() + (life or WARM_MS) } end
        n = n + 1
      end
    end
  end
  if n > 0 then V.dirty[sq] = sq end
  return n
end

-- duvarin oyuncu tarafindaki kare (gorunen taraf cizilir)
local function nearSide(sq, side)
  local pl = getPlayer()
  if not pl then return sq end
  local x, y, z = sq:getX(), sq:getY(), sq:getZ()
  if side == "N" and pl:getY() < y then return getCell():getGridSquare(x, y - 1, z) or sq end
  if side == "W" and pl:getX() < x then return getCell():getGridSquare(x - 1, y, z) or sq end
  return sq
end

function V.warmWall(sq, side)
  if not sq then return 0 end
  local key = sq:getX() .. "," .. sq:getY() .. "," .. sq:getZ() .. side
  if warmEdges[key] then return 0 end
  if warmEdgeN > 4000 then warmEdges = {}; warmEdgeN = 0 end
  warmEdges[key] = true
  warmEdgeN = warmEdgeN + 1
  local wall, info, name = TW.findWall(sq, side)
  if not wall or not info then return 0 end
  return V.warm(nearSide(sq, side), TW.Fracture.warmList({ x = sq:getX(), y = sq:getY(), z = sq:getZ(), side = side, sprite = name }))
end

function V.warmFurniture(sq, name)
  local key = sq:getX() .. "," .. sq:getY() .. "," .. sq:getZ() .. "F" .. name
  if warmEdges[key] then return 0 end
  warmEdges[key] = true
  warmEdgeN = warmEdgeN + 1
  return V.warm(sq, TW.Fracture.warmList({ x = sq:getX(), y = sq:getY(), z = sq:getZ(), sprite = name, furn = true }))
end

-- arka plan on yuklemesi (balyoz / patlama / zombi kapisi icin; arac kendi on bakisini yapar): oyuncunun cevresindeki
-- kareler mesafe sirasiyla, 200 ms'de 4 kare taranir; karedeki duvar (kapi kanadi / cam da - ayni kenar deseni) ve
-- mobilyalarin ciftleri yuklenir. Canli on yukleme esyasi 40'i asarsa bekler; oyuncu 6 kare uzaklasinca tarama
-- yeniden baslar. Taranan kare bir daha Java'ya sorulmaz.
local PREFETCH_R = 8
local ring = {}
for dx = -PREFETCH_R, PREFETCH_R do
  for dy = -PREFETCH_R, PREFETCH_R do
    if dx * dx + dy * dy <= PREFETCH_R * PREFETCH_R then ring[#ring + 1] = { dx, dy, dx * dx + dy * dy } end
  end
end
table.sort(ring, function(a, b) return a[3] < b[3] end)
local pf = { i = 1, cx = nil, cy = nil, cz = nil, t = 0, scanned = {}, n = 0 }
V.prefetchState = pf

function V.prefetchSquare(sq, x, y, z)
  local objs = sq:getObjects()
  local n = 0
  for i = 0, objs:size() - 1 do
    local name = TW.spriteName(objs:get(i))
    local info = name and TW.wallInfo(name)
    if info then
      if not info.overlay then
        if info.faceN ~= nil then n = n + V.warm(sq, TW.Fracture.warmList({ x = x, y = y, z = z, side = "N", sprite = name })) end
        if info.faceW ~= nil then n = n + V.warm(sq, TW.Fracture.warmList({ x = x, y = y, z = z, side = "W", sprite = name })) end
      end
    elseif name and TW.furnInfo(name) then
      n = n + V.warm(sq, TW.Fracture.warmList({ x = x, y = y, z = z, sprite = name, furn = true }))
    end
  end
  return n
end

local function tickPrefetch(now)
  if now < pf.t then return end
  pf.t = now + 200
  if #warmItems > 40 then return end
  local pl = getPlayer()
  local psq = pl and pl:getCurrentSquare()
  if not psq then return end
  local px, py, pz = psq:getX(), psq:getY(), psq:getZ()
  if not pf.cx or abs(px - pf.cx) + abs(py - pf.cy) > 6 or pz ~= pf.cz then
    pf.cx, pf.cy, pf.cz, pf.i = px, py, pz, 1
  end
  local cell = getCell()
  local done = 0
  while done < 4 and pf.i <= #ring do
    local o = ring[pf.i]
    pf.i = pf.i + 1
    local x, y = pf.cx + o[1], pf.cy + o[2]
    local k = ((x % 65536) * 65536 + y % 65536) * 16 + pz % 16
    if not pf.scanned[k] then
      pf.scanned[k] = true
      pf.n = pf.n + 1
      if pf.n > 20000 then pf.scanned = {}; pf.n = 0 end
      local sq = cell:getGridSquare(x, y, pz)
      if sq then V.prefetchSquare(sq, x, y, pz) end
      done = done + 1
    end
  end
end
V.tickPrefetch = tickPrefetch

local function tickWarm()
  if #warmItems == 0 then return end
  local now = getTimestampMs()
  local keep = {}
  for _, w in ipairs(warmItems) do
    if w.t <= now then
      w.sq:removeWorldObject(w.wobj)
      V.dirty[w.sq] = w.sq
    else keep[#keep + 1] = w end
  end
  warmItems = keep
end
V.tickWarm = tickWarm

-- ---------- toz bulutu (tools/dust.js): kameraya donuk kare, buyur + yukselir + titresimli dokuyla soner ----------
-- Kameraya donuk donus: oyunun bakisi (DoPushIsoStuff) model uzayinda kameraya dogru n = (0.612, 0.5, -0.612);
-- R sutunlari X' = (-0.707, 0, -0.707), Y' = (-0.354, 0.866, 0.354), Z' = n  (dik, det +1).
local DUST_R = { -0.70711, -0.35355, 0.61237, 0, 0.86603, 0.5, -0.70711, 0.35355, -0.61237 }
local DUST_AX, DUST_AZ, DUST_AY = M.euler(DUST_R)
local DUST_PAL = { plaster = 0, wood = 0, glass = 0, brick = 1, concrete = 2, metal = 2 }
local puffs = {}
-- parcacik butcesi: ayni anda en cok bu kadar toz (her biri tick basina birkac Java cagrisi); fazlasi dogmaz
local DUST_MAX = 40
local dustFrame = 0

-- opt (istege bagli): size = olcek carpani, life = { en az ms, ek ms }, drift = { vx, vy } kare / sn (darbe yonu)
function V.dust(x, y, h, mat, count, spread, opt)
  local pal = DUST_PAL[mat or "plaster"] or 0
  local size = opt and opt.size or 1
  local life0, life1 = 1800, 1400
  if opt and opt.life then life0, life1 = opt.life[1], opt.life[2] end
  local drx, dry = 0, 0
  if opt and opt.drift then drx, dry = opt.drift[1], opt.drift[2] end
  local cell = getCell()
  local share = V.fxShare()
  if share < 1 then count = floor(count * share + 0.5) end
  for k = 1, count do
    if #puffs >= DUST_MAX then return end
    local px, py = x + (ZombRand(-100, 101) / 100) * spread, y + (ZombRand(-100, 101) / 100) * spread
    local lvl = floor(h / D.LEVEL_H + 0.04)
    local sq = cell:getGridSquare(floor(px), floor(py), lvl)
    local item = sq and instanceItem("TilterWreck.TWD_Dust")
    if item then
      local vis = item:getVisual()
      if vis then vis:setBaseTexture(pal * 5) end
      item:setWorldXRotation(DUST_AX); item:setWorldZRotation(DUST_AZ); item:setWorldYRotation(DUST_AY)
      local s0 = (0.5 + ZombRand(30) / 100) * size
      local sc = V.dustScale(s0)
      item:setWorldScale(sc)
      local zoff = max(0, (h - lvl * D.LEVEL_H) / D.LEVEL_H)
      sq:AddWorldInventoryItem(item, px - floor(px), py - floor(py), zoff, false)
      local wo = item:getWorldItem()
      if wo then
        puffs[#puffs + 1] = { item = item, wobj = wo, sq = sq, x = px, y = py, h = h, lvl = lvl,
          vx = (ZombRand(-100, 101) / 100) * 0.35 + drx * (0.5 + ZombRand(100) / 100),
          vy = (ZombRand(-100, 101) / 100) * 0.35 + dry * (0.5 + ZombRand(100) / 100), vh = (0.25 + ZombRand(30) / 100) * (opt and opt.rise or 1),
          t0 = getTimestampMs(), life = life0 + ZombRand(life1), s0 = s0, s1 = (1.4 + ZombRand(80) / 100) * size, sc = sc, pal = pal, stage = 0,
          sqx = floor(px), sqy = floor(py), lt = getTimestampMs(), par = #puffs % 2 }
      end
    end
  end
end

-- yarim hiz: her toz iki tick'te bir guncellenir (yavas bulut 30 Hz'de ayni gorunur), kendi gecen suresiyle
local function tickDust()
  if #puffs == 0 then return end
  local now = getTimestampMs()
  dustFrame = dustFrame + 1
  local keep = {}
  for _, f in ipairs(puffs) do
    local a = (now - f.t0) / f.life
    if a >= 1 then
      f.sq:removeWorldObject(f.wobj)
      f.sq:invalidateRenderChunkLevel(RENDER_DIRTY)
    elseif (f.par + dustFrame) % 2 ~= 0 then
      keep[#keep + 1] = f
    else
      local dt = min(0.2, (now - f.lt) / 1000)
      f.lt = now
      local damp = 1 - 1.2 * dt
      f.vx, f.vy, f.vh = f.vx * damp, f.vy * damp, f.vh * (1 - 0.6 * dt)
      f.x, f.y, f.h = f.x + f.vx * dt, f.y + f.vy * dt, f.h + f.vh * dt
      local ox = min(1.4, max(-0.4, f.x - f.sqx))
      local oy = min(1.4, max(-0.4, f.y - f.sqy))
      f.wobj:setOffX(ox); f.wobj:setOffY(oy)
      f.wobj:setOffZ(max(0, (f.h - f.lvl * D.LEVEL_H) / D.LEVEL_H))
      local e = 1 - (1 - a) * (1 - a)
      local sc = V.dustScale(f.s0 + (f.s1 - f.s0) * e)
      if sc ~= f.sc then f.sc = sc; f.item:setWorldScale(sc) end
      local st = min(4, floor(a * 5))
      if st ~= f.stage then
        f.stage = st
        local vis = f.item:getVisual()
        if vis then vis:setBaseTexture(f.pal * 5 + st) end
      end
      V.dirty[chunkKey(f.sqx, f.sqy, f.lvl)] = f.sq
      keep[#keep + 1] = f
    end
  end
  puffs = keep
end
V.tickDust = tickDust

-- kare yuklenince: kayitta kalmis toz / on yukleme esyasi kalkar. Tek oyunculuda eski surumlerin kalici 3B molozu
-- (yer esyasi) da kalkar ve 2B moloz yiginina doner (27 Eki: 12.400 parcalik kayit ilk karede OutOfMemory ile
-- acilmiyordu). Esya hemen kalkar (ilk cizimden once); yigin sonraki tick'lerde eklenir (V.loadRubble kuyrugu).
V.loadRubble = {}
local OLD_VOL = { TWF = 0.012, TWG = 0.014, TWC = 0.004 }
function V.onLoadSquare(sq)
  local wobs = sq:getWorldObjects()
  if not wobs or wobs:size() == 0 then return 0 end
  local sp = not isClient()
  local removed = 0
  for i = wobs:size() - 1, 0, -1 do
    local wo = wobs:get(i)
    local it = wo and wo:getItem()
    if it and (it:getFullType() == "TilterWreck.TWD_Dust" or (it:hasModData() and it:getModData().twWarm)) then
      sq:removeWorldObject(wo)
      removed = removed + 1
    elseif sp and it and it:hasModData() and it:getModData().twDebris then
      local t = it:getType()
      local mat = it:getModData().twDebris
      local vis = it:getVisual()
      local face = vis and vis:getBaseTexture()
      local tint = it:isCustomColor() and { it:getColorRed(), it:getColorGreen(), it:getColorBlue() } or nil
      V.loadRubble[#V.loadRubble + 1] = { x = sq:getX(), y = sq:getY(), z = sq:getZ(), mat = type(mat) == "string" and mat or "plaster",
        vol = OLD_VOL[string.sub(t, 1, 3)] or 0.008, rgb = { TW.Rubble.colorOf(t, face, tint) } }
      sq:removeWorldObject(wo)
      removed = removed + 1
    end
  end
  return removed
end
function V.flushLoadRubble()
  local q = V.loadRubble
  if #q == 0 then return 0 end
  V.loadRubble = {}
  local cell = getCell()
  local agg, n, rest = {}, 0, {}
  local now = getTimestampMs()
  for _, e in ipairs(q) do
    local sq = n < 400 and not (e.t and e.t > now) and cell:getGridSquare(e.x, e.y, e.z)
    if e.t and e.t > now then
      rest[#rest + 1] = e
    elseif sq then
      n = n + 1
      convAdd(agg, sq, e.x, e.y, e.z, e.mat, e.vol, e.rgb)
    elseif n >= 400 then
      rest[#rest + 1] = e
    else
      -- kare henuz hazir degil: birkac tick daha dene
      e.tries = (e.tries or 0) + 1
      if e.tries < 50 then rest[#rest + 1] = e end
    end
  end
  for _, e in ipairs(rest) do V.loadRubble[#V.loadRubble + 1] = e end
  convFlush(agg)
  return n
end
Events.LoadGridsquare.Add(function(sq) V.onLoadSquare(sq) end)

-- ---------- kirilma olayi: ses + gorsel ----------
local SOUND = { plaster = "BreakObject", wood = "BreakWoodItem", brick = "SmashStoneFinish", concrete = "SmashStoneFinish",
  metal = "BreakMetalItem", glass = "SmashWindow" }

-- kaba kirilma (LOD: duvar basina ~7 iri parca, 20 yerine): cokme zinciri (ust duvar, guc <= 0.5), yuk (60+ hareketli,
-- 250+ parca, kuyrukta 40+) ya da oyuncudan 25 kareden uzak
function V.wantCoarse(ev)
  if (ev.power or 1) <= 0.5 then return true end
  local sim = V.sim
  if V.queued() > 40 or V.pieces > 250 or (sim and sim.nAct and sim.nAct > 60) then return true end
  local pl = getPlayer()
  if pl then
    local dx, dy = pl:getX() - ev.x, pl:getY() - ev.y
    if dx * dx + dy * dy > 625 then return true end
  end
  return false
end

function TW.shatter(ev)
  V.curBy = ev.by
  TW.shatter0(ev)
  V.curBy = nil
end
function TW.shatter0(ev)
  -- duvar / zemin / mobilya kalkti (cip haric): fizigin dunya onbellekleri yenilensin
  if ev.kind ~= "chips" and ev.kind ~= "creak" and TW.worldChanged then TW.worldChanged() end
  if ev.kind == "chips" then
    ev.vel = ev.vel or { ev.vx or 0, ev.vy or 0, ev.vz or 0 }
    local wsq = getCell():getGridSquare(ev.x, ev.y, ev.z)
    if wsq then V.warmWall(wsq, ev.side) end
    V.spawn(TW.Fracture.chips(ev))
    local ci = TW.wallInfo(ev.sprite)
    local cx, cy = ev.x + (ev.side == "N" and (ev.iu or 0.5) or 0), ev.y + (ev.side == "W" and (ev.iu or 0.5) or 0)
    V.dust(cx, cy, ev.z * D.LEVEL_H + (ev.iv or 0.55), ci and ci.mat, 1, 0.1)
    return
  end
  if ev.kind == "furn" then
    ev.vel = ev.vel or { ev.vx or 0, ev.vy or 0, ev.vz or 0 }
    local fi = TW.furnInfo(ev.sprite) or ev.info
    local sq = getCell():getGridSquare(ev.x, ev.y, ev.z)
    if sq then getSoundManager():PlayWorldSound(fi and fi.mat == "metal" and "BreakFurnitureMetal" or "BreakFurniture", sq, 0, 25, 1.0, false) end
    V.spawn(TW.Fracture.furniture(ev))
    V.dust(ev.x + 0.5, ev.y + 0.5, ev.z * D.LEVEL_H + 0.4, fi and fi.mat == "metal" and "metal" or "plaster", 2, 0.3)
    return
  end
  if ev.kind == "creak" then
    -- cokme uyarisi: gicirti + tavandan (ev.z katinin tabani) asagi toz
    local sq = getCell():getGridSquare(ev.x, ev.y, ev.z - 1) or getCell():getGridSquare(ev.x, ev.y, ev.z)
    if sq then getSoundManager():PlayWorldSound("WoodDoorCreaks", sq, 0, 18, 0.9, false) end
    V.dust(ev.x + 0.5, ev.y + 0.5, ev.z * D.LEVEL_H - 0.35, "plaster", 2, 0.35)
    -- 1.2 sn sonra coker: bu kare + 4 komsusunun zemin parca modelleri simdiden yuklensin
    if sq then
      for _, o in ipairs({ { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local fsq = getCell():getGridSquare(ev.x + o[1], ev.y + o[2], ev.z)
        local fl = fsq and fsq:getFloor()
        local name = fl and TW.spriteName(fl)
        if name then V.warm(sq, TW.Fracture.warmList({ x = ev.x + o[1], y = ev.y + o[2], z = ev.z, sprite = name, floorTile = true })) end
      end
    end
    TW.log("gicirti " .. ev.x .. "," .. ev.y .. "," .. ev.z)
    return
  end
  if ev.kind == "roof" then
    local sq = getCell():getGridSquare(ev.x, ev.y, ev.z)
    if sq then getSoundManager():PlayWorldSound("BreakWoodItem", sq, 0, 20, 0.8, false) end
    local list = TW.Fracture.roof(ev)
    TW.log("roof " .. tostring(ev.sprite) .. " " .. ev.x .. "," .. ev.y .. "," .. ev.z .. " parca=" .. #list)
    V.spawn(list)
    V.dust(ev.x + 0.5, ev.y + 0.5, ev.z * D.LEVEL_H + 0.5, "plaster", 2, 0.4)
    return
  end
  if ev.kind == "floor" then
    local sq = getCell():getGridSquare(ev.x, ev.y, ev.z - 1) or getCell():getGridSquare(ev.x, ev.y, ev.z)
    if sq then
      getSoundManager():PlayWorldSound("BreakWoodItem", sq, 0, 25, 1.0, false)
      getSoundManager():PlayWorldSound("ZombieThumpWoodCollapse", sq, 0, 30, 1.0, false)
    end
    V.spawn(TW.Fracture.floorPieces(ev))
    local fi = TW.floorInfo(ev.sprite)
    V.dust(ev.x + 0.5, ev.y + 0.5, (ev.z - 1) * D.LEVEL_H + 0.4, fi and fi.mat, 4, 0.5)
    return
  end
  ev.coarse = V.wantCoarse(ev)
  local list = TW.Fracture.pieces(ev)
  TW.log("shatter " .. tostring(ev.sprite) .. " " .. ev.x .. "," .. ev.y .. "," .. ev.z .. " " .. tostring(ev.side) ..
    " power=" .. string.format("%.2f", ev.power or 0) .. " parca=" .. #list .. " ek=" .. #(ev.extra or {}) .. " sim=" .. V.pieces)
  -- kenardaki kapi kanadi / cam: ayni darbe, kendi dokusu
  for i, ex in ipairs(ev.extra or {}) do
    local sub = {}
    for k, v in pairs(ev) do sub[k] = v end
    sub.sprite = ex.sprite; sub.seed = (ev.seed or 1) + i * 7919; sub.extra = nil
    for _, p in ipairs(TW.Fracture.pieces(sub)) do list[#list + 1] = p end
  end
  local sq = getCell():getGridSquare(ev.x, ev.y, ev.z)
  if sq then
    local info = TW.wallInfo(ev.sprite)
    local snd = SOUND[info and info.mat or "plaster"] or "BreakObject"
    getSoundManager():PlayWorldSound(snd, sq, 0, 25, 1.0, false)
    if ev.window then getSoundManager():PlayWorldSound("SmashWindow", sq, 0, 20, 1.0, false) end
  end
  V.spawn(list)
  -- toz: kirilan duvar boyunca, darbe tarafinda
  local info = TW.wallInfo(ev.sprite)
  if info and info.mat ~= "glass" then
    local cx, cy = ev.x + (ev.side == "N" and 0.5 or 0), ev.y + (ev.side == "W" and 0.5 or 0)
    V.dust(cx, cy, ev.z * D.LEVEL_H + 0.6, info.mat, 4 + min(2, floor(ev.power or 1)), 0.45)
    -- sert darbe (arac / patlama): darbe yonune suruklenen, yere yakin genis toz-duman, 2-3 sn'de dagilir
    local vel = ev.vel or { 0, 0, 0 }
    local sp = sqrt(vel[1] * vel[1] + vel[3] * vel[3])
    if sp > 3 then
      local ux, uy = vel[1] / sp, -vel[3] / sp
      V.dust(cx + ux * 0.35, cy + uy * 0.35, ev.z * D.LEVEL_H + 0.25, info.mat, 3, 0.6,
        { size = 1.7, life = { 2000, 1000 }, drift = { ux * 0.9, uy * 0.9 }, rise = 0.35 })
    end
  end
end

-- oyuncu cami kirinca (vanilla ISSmashWindow:start -> character:smashWindow) camin kendi dokusuyla kirik cam parcalari
-- (Fracture.chips, kucuk olcek) oyuncudan uzaga duser. Gorsel, yerel (MP'de her istemci kendi kirdigini gorur).
function TW.glassShards(window, ch)
  local sq = window and window:getSquare()
  local name = TW.spriteName(window)
  local info = TW.wallInfo(name)
  if not sq or not info or not ch then return false end
  local side = info.faceN ~= nil and "N" or (info.faceW ~= nil and "W" or nil)
  if not side then return false end
  -- chips darbe yonunun tersine seker: darbe yonu = duvardan oyuncuya -> parcalar oyuncudan uzaga
  local dx, dy = ch:getX() - (sq:getX() + 0.5), ch:getY() - (sq:getY() + 0.5)
  local l = sqrt(dx * dx + dy * dy); if l < 0.01 then l = 1 end
  V.spawn(TW.Fracture.chips({ x = sq:getX(), y = sq:getY(), z = sq:getZ(), side = side, sprite = name, iu = 0.5, iv = 1.35,
    vel = { dx / l * 3, 0, -dy / l * 3 }, count = 6, seed = ZombRand(1, 2000000000) }))
  return true
end

if ISSmashWindow and ISSmashWindow.start and not ISSmashWindow.twWrapped then
  ISSmashWindow.twWrapped = true
  local origStart = ISSmashWindow.start
  function ISSmashWindow:start()
    local w = self.window
    if self.vehiclePart == nil and w and instanceof(w, "IsoWindow") and not w:isSmashed() then
      TW.glassShards(w, self.character)
    end
    return origStart(self)
  end
end

--- yerel kirma: tek oyunculuda dogrudan, MP'de sunucuya istek
function TW.requestBreak(sq, side, iu, iv, vel, power)
  local ev = { x = sq:getX(), y = sq:getY(), z = sq:getZ(), side = side, iu = iu, iv = iv,
    vx = vel[1], vy = vel[2], vz = vel[3], power = power, seed = ZombRand(1, 2000000000) }
  if isClient() then
    sendClientCommand(getPlayer(), "TilterWreck", "break", ev)
    return true
  end
  local r = TW.removeWall(sq, side)
  if not r then return false end
  ev.sprite = r.sprite; ev.window = r.window; ev.door = r.door; ev.extra = r.extra
  if r.leafOnly then ev.noCollapse = true; ev.noSpread = true end
  ev.vel = { ev.vx, ev.vy, ev.vz }
  addSound(nil, ev.x, ev.y, ev.z, 40, 60)
  TW.dispatch(ev)
  return true
end

--- mobilya: tek oyunculuda dogrudan, MP'de sunucuya
function TW.requestFurniture(sq, obj, name, vel)
  if isClient() then
    sendClientCommand(getPlayer(), "TilterWreck", "furn", { x = sq:getX(), y = sq:getY(), z = sq:getZ(), sprite = name, vx = vel[1], vy = vel[2], vz = vel[3] })
    return true
  end
  TW.smashFurniture(sq, obj, name, vel)
  return true
end

--- sokak engeli / agac: tek oyunculuda dogrudan, MP'de sunucuya
function TW.requestObstacle(sq, obj, name, vel, info)
  if isClient() then
    sendClientCommand(getPlayer(), "TilterWreck", "obst", { x = sq:getX(), y = sq:getY(), z = sq:getZ(), sprite = name, vx = vel[1], vy = vel[2], vz = vel[3] })
    return true
  end
  return TW.smashObstacle(sq, obj, name, vel, info, getPlayer())
end

--- kirmaya yetmeyen darbe: hasar (catlak + kopan parca); tek oyunculuda dogrudan, MP'de sunucuya
function TW.requestDamage(sq, side, energyJ, iu, iv, vel)
  local ev = { iu = iu, iv = iv, vx = vel[1], vy = vel[2], vz = vel[3], seed = ZombRand(1, 2000000000) }
  if isClient() then
    ev.x, ev.y, ev.z, ev.side, ev.energy = sq:getX(), sq:getY(), sq:getZ(), side, energyJ
    sendClientCommand(getPlayer(), "TilterWreck", "damage", ev)
    return
  end
  ev.vel = { ev.vx, ev.vy, ev.vz }
  TW.damageWall(sq, side, energyJ, ev)
end

local function onServerCommand(module, command, args)
  if module ~= "TilterWreck" then return end
  if command == "shatter" then
    -- 9 Kas: bilinen alanlar, sinirli degerler (Causes.lua TW.cleanEvent)
    local ev = TW.cleanEvent(args)
    if not ev then return end
    ev.vel = { ev.vx, ev.vy, ev.vz }
    -- 13 Kas: kaldirilan duvar / cit / engelin bayraklari istemcide de silinsin (gorunmez cit)
    if TW.queueRecalc then TW.queueRecalc(ev.x, ev.y, ev.z) end
    TW.shatter(ev)
  end
end
Events.OnServerCommand.Add(onServerCommand)
Events.OnTick.Add(function() if isClient() and TW.tickRecalc then TW.tickRecalc() end end)

--- coken zeminden dusen esya (tek oyunculu): kendi 3B modeliyle fizikle duser (kaba kutu govdesi)
function TW.fallItem(item, fromLevel, vel)
  local wo = item and item:getWorldItem()
  local sq = wo and wo:getSquare()
  if not sq then return end
  local sim = ensureSim()
  local x, y = sq:getX() + wo:getOffX(), sq:getY() + wo:getOffY()
  -- zemin coktugunde tasinan esya zaten bir govdeye bagliysa (ust kattaki moloz parcasi) yeni govde acilmaz: eski govde
  -- esyayi eski karesinden yeniden ekler, ayni esya iki karede kalirdi (yer penceresi her yenilemede "container already
  -- has id" + iki govde). Mevcut govde yeni kareye baglanir ve uyanir.
  for _, b in ipairs(sim.bodies) do
    local d = b.data
    if d and d.item == item then
      d.wobj, d.sq, d.sqx, d.lp = wo, sq, nil, nil
      b.p[1], b.p[2], b.p[3] = x, fromLevel * D.LEVEL_H + 0.06, -y
      b.asleep, b.calm, b.pin = false, 0, nil
      return
    end
  end
  local a = (item:getWorldZRotation() or 0) * math.pi / 180
  local b = sim:add({ pts = { -0.12, -0.12, 0.12, -0.12, 0.12, 0.12, -0.12, 0.12 }, thick = 0.12, mass = max(0.2, item:getActualWeight()),
    pos = { x, fromLevel * D.LEVEL_H + (vel and 0.4 or 0.06), -y }, q = M.qaxis(0, 1, 0, a),
    v = vel and { vel[1] * (0.4 + ZombRand(50) / 100), 1 + ZombRand(100) / 60, vel[3] * (0.4 + ZombRand(50) / 100) }
      or { (ZombRand(100) - 50) / 120, 0, (ZombRand(100) - 50) / 120 }, w = { (ZombRand(100) - 50) / 25, (ZombRand(100) - 50) / 40, (ZombRand(100) - 50) / 25 },
    data = { item = item, wobj = wo, sq = sq, own = true, pk = item:getFullType() } })
  V.pieces = V.pieces + 1
  V.place(b, false)
end

-- ---------- arac carpmasi (on goru: duvara varmadan kirilir -> arac duvara takilmadan delip gecer) ----------
local VEH = {}
TW.Vehicle = VEH

-- kare anahtari (sayisal: dize uretmez)
local function sqKey(x, y, z) return ((x % 65536) * 65536 + y % 65536) * 16 + z % 16 end

-- karedeki mobilya listesi 300 ms onbellekte: arac her tick onundeki kareleri sorar (nesne basina 3 Java cagrisi);
-- dunya degisince (TW.worldChanged -> V.onWorldChanged) bosalir - kirilmis mobilyaya ikinci istek gitmesin
local furnCache, furnCacheT = {}, 0
local function furnitureAt(sq, k, now)
  if now - furnCacheT > 300 then furnCache = {}; furnCacheT = now end
  local r = furnCache[k]
  if not r then
    r = TW.findFurniture(sq)
    -- 9 Kas: agac + sokak engelleri ayni listede (obst = true)
    for _, e in ipairs(TW.findObstacles(sq)) do e.obst = true; r[#r + 1] = e end
    furnCache[k] = r
  end
  return r
end
-- duvar: ayni onbellek (anahtar uzayi ayri: kare * 2 + yon + 0.25); yok = false
local function wallAt(sq, side, k, now)
  if now - furnCacheT > 300 then furnCache = {}; furnCacheT = now end
  local r = furnCache[k]
  if r == nil then
    local w, info = TW.findBreakable(sq, side)
    r = w and { w, info } or false
    furnCache[k] = r
  end
  if r then return r[1], r[2] end
  return nil
end

function V.onWorldChanged() furnCache = {} end

-- arac nesneye carpmis gibi geri itilir; nesne dunyadan kalkmissa (karesi yok) vanilla NPE atar -> atla
local function pushBack(veh, obj, f)
  if obj and obj:getSquare() and f > 0 then
    veh:applyImpulseFromHitObject(obj, f)
  end
end
VEH.pushBack = pushBack
local vec = nil
local function wpos(veh, x, y, z)
  vec = vec or Vector3f.new()
  veh:getWorldPos(x, y, z, vec)
  return vec:x(), vec:y()
end

-- p -> p + d dogru parcasinin kestigi kare kenarlari: { sq x, y, kenar, kesisim noktasi }
local function crossings(x0, y0, x1, y1, out)
  local tx0, ty0, tx1, ty1 = floor(x0), floor(y0), floor(x1), floor(y1)
  if tx1 ~= tx0 then
    local k = tx1 > tx0 and tx1 or tx0          -- x = k siniri: (k, y) karesinin BATI duvari
    local t = (k - x0) / (x1 - x0)
    local yc = y0 + (y1 - y0) * t
    out[#out + 1] = { k, floor(yc), "W", yc - floor(yc), t }
  end
  if ty1 ~= ty0 then
    local k = ty1 > ty0 and ty1 or ty0          -- y = k siniri: (x, k) karesinin KUZEY duvari
    local t = (k - y0) / (y1 - y0)
    local xc = x0 + (x1 - x0) * t
    out[#out + 1] = { floor(xc), k, "N", xc - floor(xc), t }
  end
end

VEH.crossings = crossings

-- buldozer (Base.TW_Bulldozer, tools/dozer.js): 28 Eki - YIKIM DEGIL TEMIZLIK makinesi (kullanici istegi). Bicak
-- molozu toplar / iter (Machines.lua M.dozerBlade); saglam duvara yalniz DOZER_E (alci / ahsap kalintilari devrilir,
-- tugla / beton durur - onlar ekskavator, gulle ya da patlayiciyla yikilir). 2 km/s'ten itibaren etkin; parcalar
-- bicagin onune devrilir, buldozer neredeyse yavaslamaz
local DOZER_E = 30000
-- 9 Kas: buldozer agaclari ve sokak engellerini devirir (arac hizindan bagimsiz). 10 Kas: enerji payi (x 0.6) en buyuk
-- agacin dayanimini (boy 6 = 360 kJ) asmali - 400 kJ x 0.6 = 240 kJ boy 5-6 agaclari devirmiyordu
VEH.DOZER_TREE_E = 700000
local dozers = {}
function VEH.isDozer(veh)
  local r = dozers[veh]
  if r == nil then
    local sc = veh:getScript()
    r = sc ~= nil and sc:getName() == "TW_Bulldozer"
    dozers[veh] = r
  end
  return r
end

-- 9 Kas (Workshop: "cit / ahsap ev kagit gibi kiriliyor"): arac carpmasinda cit ve ahsap duvar 1.2 kat dayanikli
-- (enerji payi bolunur; el aletleri ve patlayicilar etkilenmez)
VEH.TOUGH_FENCE, VEH.TOUGH_WOOD = 1.2, 1.2
function VEH.toughness(info)
  if info.fence then return VEH.TOUGH_FENCE end
  if info.mat == "wood" then return VEH.TOUGH_WOOD end
  return 1
end

-- 9 Kas (Workshop: TheRentCollector helikopterleri ucarken binalari yikiyordu): ucan / havadaki araclar kirmaz.
-- Vanilla araclar z = 0 katinda surulur; kat yuksekliginde ya da script adi ucak / helikopter olan arac yok sayilir.
VEH.AIR_WORDS = { "heli", "copter", "chopper", "plane", "aircraft", "huey", "blackhawk", "chinook", "apache",
  "uh1", "uh60", "ah64", "ch47", "cessna", "osprey" }
local airCache = {}
function VEH.isAircraft(veh)
  local r = airCache[veh]
  if r == nil then
    r = false
    local sc = veh:getScript()
    local name = sc and sc:getName()
    name = name and string.lower(tostring(name))
    if name then
      for _, w in ipairs(VEH.AIR_WORDS) do
        if string.find(name, w, 1, true) then r = true; break end
      end
    end
    airCache[veh] = r
  end
  return r
end
function VEH.airborne(veh)
  if VEH.isAircraft(veh) then return true end
  return veh:getZ() >= 0.5
end

function VEH.update(veh)
  if not sandbox("VehicleBreaks", true) then return 0 end
  if VEH.airborne(veh) then return 0 end
  local kmh = veh:getCurrentSpeedKmHour()
  local minKmh = sandbox("MinSpeed", 15)
  -- 19 Kas: sandbox MachineWork kapali -> buldozer siradan arac (sunucu G.maxEnergy ile ayni)
  local dozer = VEH.isDozer(veh) and kmh > 0 and sandbox("MachineWork", true)
  if dozer then minKmh = 2 end
  local st = VEH.state
  -- bekleme anahtarlari (kenar / mobilya basina) dakikada bir temizlenir - uzun surus boyunca birikmesin
  if not st or (st._reset or 0) < getTimestampMs() then
    st = { _reset = getTimestampMs() + 60000 }
    VEH.state = st
  end
  if abs(kmh) < minKmh * 0.6 then st.last = nil; return end
  local v = kmh / 3.6
  local sgn = v >= 0 and 1 or -1
  local script = veh:getScript()
  local ext, com = script:getExtents(), script:getCenterOfMassOffset()
  local hx, hz = ext:x() * 0.5, ext:z() * 0.5
  local fz = com:z() + sgn * hz
  local cx, cy = wpos(veh, 0, 0, 0)
  local fx, fy = wpos(veh, 0, 0, 1)
  local dx, dy = (fx - cx) * sgn, (fy - cy) * sgn
  local dl = sqrt(dx * dx + dy * dy)
  if dl < 1e-4 then return end
  dx, dy = dx / dl, dy / dl
  -- on yukleme: kirilmadan ~1.2 sn once parca modelleri yuklenmeye baslar (V.warm)
  local warmLook = abs(v) * 1.2 + 2.0
  local lvl0 = floor(veh:getZ())
  local cell = getCell()
  -- (en cok 10 kez / sn; crossings eksen basina tek sinir bulur -> yol 0.5 m'lik dilimlerle). Taranan kare / kenar
  -- sayisal anahtarla hatirlanir: ayni kare icin Java'ya (getGridSquare + nesne listesi) bir daha gidilmez.
  local now = getTimestampMs()
  if (st.warmT or 0) < now then
    st.warmT = now + 100
    if (VEH.scanT or 0) < now or VEH.scanN > 3000 then VEH.scanned = {}; VEH.scanN = 0; VEH.scanT = now + 5000 end
    local scanned = VEH.scanned
    local wh = {}
    for _, lx in ipairs({ -hx * 0.85, 0, hx * 0.85 }) do
      local px, py = wpos(veh, lx, 0, fz)
      for t = 0, warmLook - 0.01, 0.5 do
        local ax, ay = px + dx * t, py + dy * t
        crossings(ax, ay, ax + dx * 0.5, ay + dy * 0.5, wh)
        local tx, ty = floor(ax), floor(ay)
        local k = sqKey(tx, ty, lvl0)
        if not scanned[k] then
          scanned[k] = true
          VEH.scanN = VEH.scanN + 1
          local fsq = cell:getGridSquare(tx, ty, lvl0)
          if fsq then for _, fu in ipairs(furnitureAt(fsq, k, now)) do V.warmFurniture(fsq, fu.name) end end
        end
      end
    end
    for _, h in ipairs(wh) do
      local k = sqKey(h[1], h[2], lvl0) * 2 + (h[3] == "N" and 0 or 1) + 0.5
      if not scanned[k] then
        scanned[k] = true
        VEH.scanN = VEH.scanN + 1
        V.warmWall(cell:getGridSquare(h[1], h[2], lvl0), h[3])
      end
    end
  end
  if abs(kmh) < minKmh then st.last = nil; return end
  -- MP: duvar sunucuda kalkip geri gelene kadar arac yol alir (gecikme) -> daha ileriye bak
  local look = abs(v) * (isClient() and 0.22 or 0.11) + 0.35
  local lvl = floor(veh:getZ())
  local hits = {}
  for _, lx in ipairs({ -hx * 0.85, 0, hx * 0.85 }) do
    local px, py = wpos(veh, lx, 0, fz)
    crossings(px, py, px + dx * look, py + dy * look, hits)
  end
  local mass = max(300, veh:getMass())
  local energy = 0.5 * mass * v * v
  if dozer then energy = max(energy, DOZER_E) end
  local vs = dozer and max(abs(v), 3) or abs(v)     -- parcalarin itilme hizi
  local done = {}
  local broke = 0
  -- mobilya: on noktalarin yolu boyunca girilecek kareler (yarim karelik adimlarla)
  local lvlSq = {}
  for _, lx in ipairs({ -hx * 0.85, 0, hx * 0.85 }) do
    local px, py = wpos(veh, lx, 0, fz)
    for t = 0.15, look + 0.01, 0.35 do
      local tx, ty = floor(px + dx * t), floor(py + dy * t)
      local k = tx .. "," .. ty
      if not lvlSq[k] then
        lvlSq[k] = true
        local sq = getCell():getGridSquare(tx, ty, lvl)
        for _, f in ipairs(sq and furnitureAt(sq, sqKey(tx, ty, lvl), now) or {}) do
          local hp = f.info.hp or (TW.Fracture.FURN_HP[f.info.mat] or 4000)
          local fk = "fur" .. k .. f.name
          -- buldozer bicagi agac / engel devirir (DOZER_TREE_E)
          local e = (dozer and f.obst) and max(energy, VEH.DOZER_TREE_E) or energy
          if e * 0.6 * sandbox("Fragility", 1.0) >= hp and (st[fk] or 0) < getTimestampMs() then
            st[fk] = getTimestampMs() + 1000
            local vel = { dx * vs, 0, -dy * vs }
            local okHit
            if f.obst then okHit = TW.requestObstacle(sq, f.obj, f.name, vel, f.info) else okHit = TW.requestFurniture(sq, f.obj, f.name, vel) end
            if okHit then
              V.onWorldChanged()
              local v2 = max(0, v * v - 2 * hp * 0.8 / mass)
              local dv = abs(v) - sqrt(v2)
              if dv > 0 then pushBack(veh, f.obj, mass * dv * (dozer and 0.15 or 0.9)) end
            end
          end
        end
      end
    end
  end
  for _, h in ipairs(hits) do
    local key = h[1] .. "," .. h[2] .. h[3]
    if not done[key] then
      done[key] = true
      local sq = getCell():getGridSquare(h[1], h[2], lvl)
      local wall, info = wallAt(sq, h[3], sqKey(h[1], h[2], lvl) * 2 + (h[3] == "N" and 0 or 1) + 0.25, now)
      if wall and info then
        -- 13 Kas (Workshop DANKE: "buldozer demir kapiyi / citi kiramiyor"): buldozer cit ve kapi kanadini agac gibi devirir
        local e0 = (dozer and (info.fence or info.leaf)) and max(energy, VEH.DOZER_TREE_E) or energy
        local share = e0 * 0.6 * sandbox("Fragility", 1.0) / VEH.toughness(info)
        local ok, power, hp = TW.Fracture.resolve(info, share)
        local vel = { dx * vs, 0, -dy * vs }
        if (st["log" .. key] or 0) < getTimestampMs() then
          st["log" .. key] = getTimestampMs() + 1000
          TW.log("arac " .. string.format("%.0f", kmh) .. " km/s " .. string.format("%.0f", mass) .. " kg -> " .. key .. " " ..
            tostring(info.mat) .. " enerji=" .. string.format("%.0f", share / 1000) .. " kJ dayanim=" .. string.format("%.0f", hp / 1000) ..
            " kJ " .. (ok and "KIRILIR" or "kirilmaz"))
        end
        if not ok then
          -- kiramayacak: carpmanin hemen oncesinde (tampon duvara ~0.3 m) bir kez hasar, vanilla carpma araci durdurur
          local dist = h[5] * look
          local hk = "dmg" .. key
          local now = getTimestampMs()
          if dist < 0.3 + abs(v) * 0.04 and (st[hk] or 0) < now and power > 0.08 then
            st[hk] = now + 1500
            TW.requestDamage(sq, h[3], share, h[4], 0.55, vel)
          end
        end
        local bk = "brk" .. key
        if ok and (st[bk] or 0) < getTimestampMs() then
          st[bk] = getTimestampMs() + 1000      -- MP: kaldirma geri gelene kadar ayni istegi yineleme
          if TW.requestBreak(sq, h[3], h[4], 0.55, vel, power) then
            broke = broke + 1
            -- arac enerji kaybeder (vanilla nesneye carpma durtusu: araci nesneden geri iter)
            local lost = hp * 0.7
            local v2 = max(0, v * v - 2 * lost / mass)
            local dv = abs(v) - sqrt(v2)
            if dv > 0 then pushBack(veh, wall, mass * dv * (dozer and 0.15 or 0.9)) end
            -- arac hasari (vanilla karaktere carpma yolu): duvar ne kadar sertse o kadar
            local dmg = math.floor(min(25, 2 + hp / 6000 + power * 2))
            if dozer then dmg = 0 end
            if dmg > 0 and sgn > 0 then veh:addDamageFrontHitAChr(dmg) elseif dmg > 0 then veh:addDamageRearHitAChr(dmg) end
          end
        end
      end
    end
  end
  return broke
end

-- ---------- olcum (performans kaynagi): 5 sn'de bir, hareket varken ----------
-- tick/sn ~ FPS (OnTick kare basina). Lua ms/tick dusuk ama FPS dusukse darbogaz cizimde (atlas / chunk yenileme),
-- Lua ms yuksekse hangi kalem oldugu satirda. Tek tick 100 ms'yi asarsa hemen yazar (saniyede en cok bir).
V.perf = { t = 0, n = 0, lua = 0, phys = 0, place = 0, veh = 0, chunks = 0, worst = 0, slowT = 0 }
function V.perfTick(now, total)
  local pf = V.perf
  pf.n = pf.n + 1
  pf.lua = pf.lua + total
  if total > pf.worst then pf.worst = total end
  if total > 100 and now > pf.slowT then
    pf.slowT = now + 1000
    TW.log("yavas tick: " .. total .. " ms (parca " .. V.pieces .. ", kuyruk " .. V.queued() .. ")")
  end
  if pf.t == 0 then pf.t = now + 5000 end
  if now < pf.t then return end
  local col = TW.perfCollapse or 0
  TW.perfCollapse = 0
  local sim = V.sim
  local act = sim and sim:activeCount() or 0
  if pf.lua + col > 0 and (V.pieces > 0 or col > 0) then
    local secs = 5 + (now - pf.t) / 1000
    local per = function(v) return string.format("%.1f", v / max(1, pf.n)) end
    TW.log("perf " .. string.format("%.0f", secs) .. " sn: " .. string.format("%.0f", pf.n / secs) .. " tick/sn, Lua " .. per(pf.lua + col) ..
      " ms/tick (fizik " .. per(pf.phys) .. ", yerlestirme+cizim " .. per(pf.place) .. ", arac " .. per(pf.veh) .. ", cokme " .. per(col) ..
      ", diger " .. per(pf.lua - pf.phys - pf.place - pf.veh) .. "), en kotu " .. pf.worst .. " ms, chunk yenileme " .. per(pf.chunks) ..
      "/tick, parca " .. V.pieces .. " (hareketli " .. act .. "), dogrudan yigina " .. V.direct .. ", toz " .. #puffs .. ", atlas " .. AT.n)
    V.direct = 0
  end
  pf.t, pf.n, pf.lua, pf.phys, pf.place, pf.veh, pf.chunks, pf.worst = now + 5000, 0, 0, 0, 0, 0, 0, 0
end

-- ---------- tick ----------
local lastMs = nil
local function onTick()
  local now = getTimestampMs()
  local dt = lastMs and (now - lastMs) / 1000 or 0
  lastMs = now
  if dt <= 0 or isGamePaused() then return end
  if dt > 0.1 then dt = 0.1 end
  V.dirty = V.dirty or {}
  V.newTick()
  tickDust()
  tickWarm()
  tickPrefetch(getTimestampMs())
  if not V.dustWarm then
    -- acilis kuyrugu: toz (3 renk x 5 asama) + genel parca dokulu her cift (mobilya / cati: TWC x 4 tur = 240) -
    -- doku az, desen cok; 200 ms'de 20 cift, oyunun ilk ~3 sn'sinde. Duvar / zemin dokulari binlerce: onlar yerinde.
    local list = {}
    for k = 0, 14 do list[#list + 1] = { item = "TilterWreck.TWD_Dust", face = k } end
    for kind = 0, 3 do
      for d = 1, D.FINE or #D.patterns do
        for h = 1, #D.patterns[d] do list[#list + 1] = { item = "TilterWreck.TWC_" .. (d - 1) .. "_" .. (h - 1), face = kind } end
      end
    end
    V.dustWarm = list
    V.startT = 0
  end
  if type(V.dustWarm) == "table" and getTimestampMs() > V.startT then
    local p0 = getPlayer()
    local sq0 = p0 and p0:getCurrentSquare()
    if sq0 then
      V.startT = getTimestampMs() + 200
      local q, chunk = V.dustWarm, {}
      for i = 1, 20 do
        if #q == 0 then break end
        chunk[#chunk + 1] = table.remove(q)
      end
      V.warm(sq0, chunk, 600)
      if #q == 0 then V.dustWarm = true end
    end
  end
  local sim = V.sim
  if sim then sim.obstacles = {} end
  local pl = getPlayer()
  local veh = pl and pl:getVehicle()
  if veh and veh:getDriver() == pl then
    local tv = getTimestampMs()
    VEH.update(veh)
    V.perf.veh = V.perf.veh + (getTimestampMs() - tv)
    -- arac yakindaki parcalari iter
    if sim and sim:activeCount() + #sim.bodies > 0 then
      local script = veh:getScript()
      local ext = script:getExtents()
      local cx, cy = wpos(veh, 0, 0, script:getCenterOfMassOffset():z())
      local rx, ry = wpos(veh, ext:x() * 0.5, 0, script:getCenterOfMassOffset():z())
      local fx, fy = wpos(veh, 0, 0, script:getCenterOfMassOffset():z() + ext:z() * 0.5)
      local ax = { rx - cx, 0, -(ry - cy) }
      local az = { fx - cx, 0, -(fy - cy) }
      local hxw, hzw = M.len(ax), M.len(az)
      if hxw > 0.01 and hzw > 0.01 then
        local kmh = veh:getCurrentSpeedKmHour() / 3.6
        local c = M.toModel(cx, cy, veh:getZ())
        sim.obstacles[1] = { c = c, ax = M.scale(ax, 1 / hxw), az = M.scale(az, 1 / hzw), hx = hxw, hz = hzw,
          y0 = -0.2, y1 = 1.5, v = M.scale(az, kmh / hzw) }
      end
    end
  end
  V.tick(dt)
  -- moloz direnci: aracin bu tick parcalara verdigi momentum araci geri iter (vanilla nesneye carpma durtusu)
  local ob = sim and sim.obstacles[1]
  if ob and veh and ob.push and ob.push > 1 then
    local wo = ob.hit and ob.hit.data and ob.hit.data.wobj
    pushBack(veh, wo, min(ob.push * 0.8, max(300, veh:getMass()) * 1.5))
    ob.push = 0
  end
  local te = getTimestampMs()
  V.perfTick(te, te - now)
end
-- hata sigortasi: oyunda beklenmeyen bir hata her tick yinelenip konsolu doldurmasin. Ust uste 3 hatada
-- fizik kendini durdurur (bir kez yazar); arada basarili tick sayaci sifirlar.
local fuse = { n = 0 }
V.fuse = fuse
local function guardedTick()
  local ok, err = pcall(onTick)
  if ok then fuse.n = 0 return end
  fuse.n = fuse.n + 1
  print("[Collapse] tick error (" .. fuse.n .. "): " .. tostring(err))
  if fuse.n == 3 then
    Events.OnTick.Remove(guardedTick)
    print("[Collapse] physics stopped after repeated errors - please send console.txt")
  end
end
V.guardedTick = guardedTick
Events.OnTick.Add(guardedTick)

-- ---------- yerden alinan parca -> vanilla malzeme (parca bir giysi esyasi; envanterde tutulmaz) ----------
local function convertDebris(container)
  if not container then return end
  local items = container:getItems()
  for i = items:size() - 1, 0, -1 do
    local it = items:get(i)
    if it and it:getModule() == "TilterWreck" and (string.find(it:getType(), "TWF_", 1, true) == 1 or string.find(it:getType(), "TWG_", 1, true) == 1 or string.find(it:getType(), "TWC_", 1, true) == 1) then
      local mat = it:getModData().twDebris
      container:Remove(it)
      local t = TW.salvage(mat)
      if t then container:AddItem(t) end
    end
  end
end
Events.OnContainerUpdate.Add(function()
  local pl = getPlayer()
  if pl then convertDebris(pl:getInventory()) end
end)

--- karenin r kare cevresinde temizlenecek molozu olan kareler (ayni kat)
function TW.debrisArea(sq, r)
  local out = {}
  local cell = getCell()
  for dx = -r, r do
    for dy = -r, r do
      local s = cell:getGridSquare(sq:getX() + dx, sq:getY() + dy, sq:getZ())
      if s and TWClearDebrisAction.amountOn(s) > 0 then out[#out + 1] = s end
    end
  end
  return out
end

-- moloz temizleme. 30 Eki: MP de - B42 eylemi sunucuda new(character, square) ile yeniden kurar, complete() orada
-- calisir (javap NetTimedAction.set/parse: new'in parametre adlari = gonderilen alanlar); yigin sunucu nesnesi
local function clearMenu(player, context, worldobjects)
  if not TWClearDebrisAction then return end
  local seen = {}
  for _, o in ipairs(worldobjects) do
    local sq = o:getSquare()
    if sq and not seen[sq] then
      seen[sq] = true
      local n = TWClearDebrisAction.amountOn(sq)
      if n > 0 then
        context:addOption(getText("ContextMenu_TW_ClearDebris") .. " (" .. n .. ")", sq, function(s)
          local pl = getSpecificPlayer(player)
          if luautils.walkAdj(pl, s, true) then ISTimedActionQueue.add(TWClearDebrisAction:new(pl, s)) end
        end)
        -- 30 Eki: cevresiyle birlikte (3x3) - her kare icin yuru + temizle, oyuncuya yakindan uzaga
        local area = TW.debrisArea(sq, 1)
        if #area >= 2 then
          context:addOption(getText("ContextMenu_TW_ClearDebrisArea") .. " (" .. #area .. ")", area, function(list)
            local pl = getSpecificPlayer(player)
            ISTimedActionQueue.clear(pl)
            TWClearDebrisAction.queueChain(pl, TW.siteOrder(list, pl:getX(), pl:getY(), pl:getZ()))
          end)
        end
        return
      end
    end
  end
end
Events.OnFillWorldObjectContextMenu.Add(clearMenu)

return TW
