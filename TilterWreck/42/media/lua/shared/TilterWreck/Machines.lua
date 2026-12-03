-- Collapse (TilterWreck) - IS MAKINELERI (28 Eki): ekskavator (Base.TW_Excavator, tools/excavator.js), damperli kamyon
-- (Base.TW_DumpTruck, tools/dumptruck.js), buldozer (temizlik) ve vincin ortak paylasilan kismi.
--
--   * TW.eachVehicle: hucredeki araclar. IsoCell.getVehicles() B42'de java Set (javap) - get(i) yok, ArrayList'e
--     kopyalanip dolasilir (29 Eki vinc istemcisi vs:get(i) ile her tick "tried to call nil" verip duruyordu)
--   * ekskavator kinematigi: yaw (ust govde), bom, kol, uc acisi; ters kinematik (iki kol: bom + [kol + uc]),
--     parca modeli donusleri (Euler Rx*Ry*Rz, crane.js kurali)
--   * hedef: uc noktasinin yakinindaki duvar kenari / zemin / moloz / kamyon kasasi
--   * is (tek oyunculu / sunucu): kirici, kepce, makas darbesi; kepceyle moloz alma, kamyona ya da yere bosaltma
--   * kamyon kasasi yuku (malzeme hacimleri, part modData) + bosaltma (arkaya moloz yigini)
--   * buldozer bicagi: gectigi karelerin molozunu toplar, bicak dolunca onune yigar, geri vitese takinca birakir
--   * mobil kirici (Base.TW_MobileCrusher, tools/crusher.js): hunisi kamyon kasasi gibi alicidir (kepce, yukleyici,
--     kamyon arkadan doldurur); motor calisirken molozu malzemesine gore esyaya cevirir, esyalar bant ucundan yere duser
-- MP: istemci "exc" / "dump" / "blade" ister (server/TilterWreck_Server.lua), sunucu surucuyu, araci ve uzakligi denetler.
require "TilterWreck/Core"
require "TilterWreck/ExcavatorData"
require "TilterWreck/LoaderData"
require "TilterWreck/CrusherData"
require "TilterWreck/HighReachData"
require "TilterWreck/SkidSteerData"
require "TilterWreck/SkipData"
require "TilterWreck/World"
require "TilterWreck/Rubble"
require "TilterWreck/Tools"

local TW = TilterWreck
local XD = TW.ExcavatorData
local HD = TW.HighReachData
local SD = TW.SkidSteerData
local LD = TW.LoaderData
local CD = TW.CrusherData
local KD = TW.SkipData
local M = {}
TW.Machines = M
local floor, abs, sqrt, min, max, sin, cos = math.floor, math.abs, math.sqrt, math.min, math.max, math.sin, math.cos
local PI = math.pi
local LH = 2.44949
local RAD = PI / 180

-- trig (Kahlua: yalniz tek argumanli math.atan guvenli)
local function atan2(y, x)
  if x > 0 then return math.atan(y / x) end
  if x < 0 then return math.atan(y / x) + (y >= 0 and PI or -PI) end
  if y > 0 then return PI / 2 elseif y < 0 then return -PI / 2 end
  return 0
end
local function asin(v)
  if v >= 1 then return PI / 2 elseif v <= -1 then return -PI / 2 end
  return math.atan(v / sqrt(1 - v * v))
end
local function acos(v) return PI / 2 - asin(v) end
local function clamp(v, a, b) if v < a then return a elseif v > b then return b end return v end
M.atan2, M.asin, M.acos, M.clamp = atan2, asin, acos, clamp

-- ---------- araclar ----------
M.KINDS = { TW_Bulldozer = "dozer", TW_WreckingCrane = "crane", TW_Excavator = "excavator", TW_DumpTruck = "truck", TW_WheelLoader = "loader", TW_MobileCrusher = "crusher", TW_HighReach = "excavator", TW_SkidSteer = "loader", TW_RubbleSkip = "skip" }
function M.kind(veh)
  local sc = veh and veh.getScript and veh:getScript()
  return sc and M.KINDS[sc:getName()] or nil
end

--- hucredeki her arac icin fn(veh); fn true donerse durur
function TW.eachVehicle(fn)
  local cell = getCell()
  local vs = cell and cell:getVehicles()
  if not vs then return end
  -- Set: get(i) yok -> ArrayList'e kopya (iterator Lua katalogunda yok; saniyede bir cagrilir)
  if not vs.get then
    local a = ArrayList.new()
    a:addAll(vs)
    vs = a
  end
  for i = 0, vs:size() - 1 do if fn(vs:get(i)) then return end end
end

-- ---------- arac cercevesi (yatay) ----------
local vec = nil
local function wpos(veh, x, y, z)
  vec = vec or Vector3f.new()
  veh:getWorldPos(x, y, z, vec)
  return vec:x(), vec:y()
end
--- orijin, ileri, sol (birim), orijin yuksekligi h (m). h duz zeminde: katin tabani + paletin yuksekligi (-ground) -
--- BaseVehicle.getZ'nin kesir kismina guvenmez.
function M.frame(veh, ground)
  local ox, oy = wpos(veh, 0, 0, 0)
  local fx, fy = wpos(veh, 0, 0, 1)
  local lx, ly = wpos(veh, 1, 0, 0)
  fx, fy, lx, ly = fx - ox, fy - oy, lx - ox, ly - oy
  local fl, ll = sqrt(fx * fx + fy * fy), sqrt(lx * lx + ly * ly)
  if fl < 1e-4 or ll < 1e-4 then return nil end
  return { ox = ox, oy = oy, fx = fx / fl, fy = fy / fl, lx = lx / ll, ly = ly / ll, h = floor(veh:getZ()) * LH - (ground or -1.0), z = floor(veh:getZ()) }
end
--- yerel (x sol, y yukari, z ileri) -> dunya (x, y, yukseklik m)
function M.toWorld(fr, p)
  return fr.ox + p[1] * fr.lx + p[3] * fr.fx, fr.oy + p[1] * fr.ly + p[3] * fr.fy, fr.h + p[2]
end
--- dunya -> yerel
function M.toLocal(fr, wx, wy, wh)
  local dx, dy = wx - fr.ox, wy - fr.oy
  return { dx * fr.lx + dy * fr.ly, wh - fr.h, dx * fr.fx + dy * fr.fy }
end

-- ---------- 3x3 matris (satir oncelikli) ----------
local function Ry(a) local c, s = cos(a), sin(a); return { c, 0, s, 0, 1, 0, -s, 0, c } end
local function Rx(a) local c, s = cos(a), sin(a); return { 1, 0, 0, 0, c, -s, 0, s, c } end
local function mm(A, B)
  local C = {}
  for i = 0, 2 do for j = 1, 3 do C[i * 3 + j] = A[i * 3 + 1] * B[j] + A[i * 3 + 2] * B[3 + j] + A[i * 3 + 3] * B[6 + j] end end
  return C
end
local function mv(A, v) return { A[1] * v[1] + A[2] * v[2] + A[3] * v[3], A[4] * v[1] + A[5] * v[2] + A[6] * v[3], A[7] * v[1] + A[8] * v[2] + A[9] * v[3] } end
M.Ry, M.Rx, M.mm, M.mv = Ry, Rx, mm, mv
--- R = Rx(a) * Ry(b) * Rz(c) -> a, b, c (derece) - arac parca modeli betik rotate'i (fizik cercevesi)
function M.euler(R)
  local b = asin(clamp(R[3], -1, 1))
  local a = atan2(-R[6], R[9])
  local c = atan2(-R[2], R[1])
  return a / RAD, b / RAD, c / RAD
end
--- yaw (Y ekseni) sonra pitch (X ekseni, yukari +): parcanin +Z ekseni pitch kadar kalkar, yaw kadar sola doner
function M.yawPitch(yaw, pitch) return mm(Ry(yaw), Rx(-pitch)) end

-- ---------- ekskavator kinematigi ----------
M.NO_TOOL = { model = nil, len = 0, delta = 0 }
-- 28 Eki: ekskavator geometrisi arac basina (uzun bomlu yikim ekskavatoru TW_HighReach: HighReachData). D verilmezse
-- standart ekskavator.
M.TOOL_MODELS = { "Bucket", "BucketLoad", "Breaker", "Shear", "Grapple", "GrappleLoad", "CrushBucket" }
function M.excData(veh)
  local sc = veh and veh:getScript()
  if HD and sc and sc:getName() == "TW_HighReach" then return HD end
  return XD
end
function M.toolDef(tool, D) return (tool and (D or XD).tools[tool]) or M.NO_TOOL end

local function add3(a, b) return { a[1] + b[1], a[2] + b[2], a[3] + b[3] } end
local function dirP(p, L) return { 0, sin(p) * L, cos(p) * L } end

--- poz -> parca pivotlari (arac yerel): foot, boomTip, stickEnd, tip; toolPitch
function M.excFK(p, tool, D)
  local XD = D or XD
  local Y = Ry(p.yaw)
  local S = XD.slew
  local f = XD.foot
  local foot = add3(S, mv(Y, { f[1] - S[1], f[2] - S[2], f[3] - S[3] }))
  local boomTip = add3(foot, mv(Y, dirP(p.boom, XD.boomLen)))
  local stickEnd = add3(boomTip, mv(Y, dirP(p.stick, XD.stickLen)))
  local td = M.toolDef(tool, XD)
  local tp = p.stick + td.delta * RAD + (p.curl or 0)
  local tip = add3(stickEnd, mv(Y, dirP(tp, td.len)))
  return { foot = foot, boomTip = boomTip, stickEnd = stickEnd, tip = tip, toolPitch = tp }
end

--- hedef T (arac yerel) -> poz. Bom dirsegi yukarida; acilar sinirlanir (uc hedefe varamayabilir: FK ile bak)
function M.excIK(T, tool, curl, D)
  local XD = D or XD
  local S, f = XD.slew, XD.foot
  local e = f[1] - S[1]                       -- bomun yanal kaymasi (sag: -)
  local tx, tz = T[1] - S[1], T[3] - S[3]
  local rho = sqrt(tx * tx + tz * tz)
  if rho < abs(e) + 0.4 then rho = abs(e) + 0.4 end
  local yaw = atan2(tx, tz) - asin(e / rho)
  local fwd = sqrt(max(0, rho * rho - e * e)) - (f[3] - S[3])
  local up = T[2] - f[2]
  local td = M.toolDef(tool, XD)
  local d = td.delta * RAD + (curl or 0)
  local Ls, Lt = XD.stickLen, td.len
  local L2 = sqrt(Ls * Ls + Lt * Lt + 2 * Ls * Lt * cos(d))
  local eps = atan2(Lt * sin(d), Ls + Lt * cos(d))
  local L1 = XD.boomLen
  local D = sqrt(fwd * fwd + up * up)
  local Dmin, Dmax = abs(L1 - L2) + 0.05, L1 + L2 - 0.05
  if D < 1e-4 then fwd, up, D = Dmin, 0, Dmin end
  if D > Dmax then fwd, up, D = fwd * Dmax / D, up * Dmax / D, Dmax end
  if D < Dmin then fwd, up, D = fwd * Dmin / D, up * Dmin / D, Dmin end
  local A = acos(clamp((L1 * L1 + D * D - L2 * L2) / (2 * L1 * D), -1, 1))
  local boom = atan2(up, fwd) + A
  local bx, by = L1 * cos(boom), L1 * sin(boom)
  local stick = atan2(up - by, fwd - bx) - eps
  local cb = clamp(boom, XD.boomMin * RAD, XD.boomMax * RAD)
  if cb ~= boom then
    -- bom sinirda: kol (+ uc) sinirli bom ucundan hedefe yonelir (uc hedefe en yakin)
    boom = cb
    bx, by = L1 * cos(boom), L1 * sin(boom)
    stick = atan2(up - by, fwd - bx) - eps
  end
  stick = boom + clamp(stick - boom, XD.relMin * RAD, XD.relMax * RAD)
  return { yaw = yaw, boom = boom, stick = stick, curl = curl or 0 }
end

--- poz -> parca modeli donusumleri: { id = { off = {x, y, z} (betik birimi), rot = {a, b, c} } }
function M.excTransforms(p, tool, D)
  local XD = D or XD
  local k = M.excFK(p, tool, XD)
  local Fs = XD.F
  local function T(pos, pitch)
    local a, b, c = M.euler(pitch and M.yawPitch(p.yaw, pitch) or Ry(p.yaw))
    return { off = { pos[1] / Fs, pos[2] / Fs, pos[3] / Fs }, rot = { a, b, c } }
  end
  return {
    Upper = T(XD.slew, nil),
    Boom = T(k.foot, p.boom),
    Stick = T(k.boomTip, p.stick),
    Tool = T(k.stickEnd, k.toolPitch),
  }, k
end

M.REST = { yaw = 0, boom = 25 * RAD, stick = -70 * RAD, curl = 0 }

-- ---------- uclar ----------
-- power: J / darbe (bir is dongusu ~1.5 sn); mats: malzeme carpani (yoksa 1); floor: zemine carpan
M.TOOLS = {
  breaker = { item = "TilterWreck.ExcBreaker", power = 45000, mats = { concrete = 1.2, metal = 0.4 }, floor = 1.0, cycle = 1.6, sound = "HitObjectWithSledgehammer" },
  bucket = { item = "TilterWreck.ExcBucket", power = 18000, mats = { concrete = 0.3, metal = 0.2, brick = 0.6 }, floor = 0.4, cycle = 1.5, sound = "HitObjectWithSledgehammer" },
  shear = { item = "TilterWreck.ExcShear", power = 30000, mats = { metal = 2.5, wood = 1.2, brick = 0.5, glass = 1 }, floor = 0.5, cycle = 1.8, sound = "MetalGateBreak",
    yield = { metal = { { "Base.SmallSheetMetal", 1 }, { "Base.MetalBar", 0.6 }, { "Base.SmallSheetMetal", 0.5 } },
      concrete = { { "Base.MetalBar", 0.8 }, { "Base.MetalBar", 0.4 } }, wood = { { "Base.Plank", 0.5 } } } },
  -- 28 Eki ayiklama kiskaci: ahsap / alci duvari soker; molozdan yalniz metal + ahsabi secer (geri kalan kiriciya)
  -- 28 Eki kirici kepce: mineral molozu yerinde kirar, cikti ekskavatorun alet kutusuna (M.CRUSH tablosu)
  crushbucket = { item = "TilterWreck.ExcCrushBucket", power = 22000, mats = { concrete = 0.7, brick = 0.8, plaster = 1.0, metal = 0.1, wood = 0.4 }, floor = 0.5, cycle = 2.2, sound = "HitObjectWithSledgehammer" },
  grapple = { item = "TilterWreck.ExcGrapple", power = 20000, mats = { wood = 2.2, plaster = 1.2, metal = 0.6, brick = 0.35, concrete = 0.12, glass = 1 }, floor = 0.3, cycle = 1.6, sound = "BinDumpsterOpen" },
}
-- tasiyan uclar: kapasite (m3) ve molozdan alabildigi malzemeler (nil: hepsi)
M.CARRY = { bucket = { cap = 1.2 }, grapple = { cap = 0.8, mats = { metal = true, wood = true } } }
--- yigindaki ayiklanabilir hacim (uc kepce ise hepsi)
function M.sortable(st, tool)
  local c = M.CARRY[tool or ""]
  if not c or not st or not st.v then return 0 end
  local n = 0
  for mat, v in pairs(st.v) do if not c.mats or c.mats[TW.Rubble.matOf(mat)] then n = n + v end end
  return n
end
M.BUCKET_CAP = 1.2           -- m3 (M.CARRY.bucket)
M.SORTED_MAX = 30            -- kiskacin yere biraktigi ayiklanmis yukten en cok esya
M.TRUCK_CAP = 15.0           -- m3 (30 Eki: 9 -> 15; kasa ici 2.4 x 5.05 x 1.35 m)
M.REACH = 9.5                -- donus ekseninden en uzak hedef (sunucu denetimi)
M.WORK_GAP_MS = 1100         -- sunucu: arac basina iki is arasi en az

function M.toolOfItem(it)
  if not it then return nil end
  local t = it:getFullType()
  for id, d in pairs(M.TOOLS) do if d.item == t then return id end end
  return nil
end
--- aracta takili uc (yoksa nil)
function M.excTool(veh)
  local part = veh and veh:getPartById("TW_Attachment")
  return part and M.toolOfItem(part:getInventoryItem()) or nil
end

-- ---------- yuk (part modData: twLoad = { v = { mat = m3 }, r, g, b }) ----------
local function loadOf(part)
  if not part then return nil end
  local md = part:getModData()
  local st = md.twLoad
  if type(st) ~= "table" or type(st.v) ~= "table" then st = { v = {} }; md.twLoad = st end
  return st
end
M.loadOf = loadOf
-- ---------- cesetler (10 Kas, Workshop istek 18: "zombileri kepceyle tasiyip kamyonun arkasina koymak") ----------
-- Kepce (yukleyici, mini yukleyici, ekskavator kepcesi / kiskaci) yerdeki cesetleri molozla birlikte alir; kamyon kasasina /
-- moloz konteynerine aktarilir, yere / kasa arkasina bosaltilir. Vanilla yol: IsoDeadBody:becomeCorpseItem (ceset esyasi,
-- kiyafet + gorunum icinde; kareden kaldirma paketi gider) -> IsoGridSquare:AddWorldInventoryItem (tryAddCorpseToWorld,
-- ceset geri gelir). Esya sunucu belleginde (heldItems); yukte yalniz anahtar + cinsiyet / kiyafet. Sunucu yeniden
-- baslarsa esya yoktur: o ceset createRandomDeadBody ile rastgele gorunumle iner. Her ceset yukte BODY_VOL m3 sayilir
-- (dolu kepce gorunur, kapasite ortak). Canli zombi alinmaz (once oldurulur). Kirici hunisi ceset almaz.
M.BODY_VOL = 0.25
M.BODY_TOOLS = { bucket = true, grapple = true }
local heldItems = {}
M.heldItems = heldItems
local bodySeq = 0
function M.bodies(st) return (st and type(st.dead) == "table") and #st.dead or 0 end
function M.total(st)
  local t = 0
  if st and st.v then for _, v in pairs(st.v) do t = t + v end end
  return t + M.bodies(st) * M.BODY_VOL
end
--- karede alinabilir ceset var mi (suruklenen haric)
function M.hasBodies(sq)
  local list = sq and sq:getDeadBodys()
  if not list then return false end
  for i = 0, list:size() - 1 do
    if not list:get(i):isPerformingGrappleAnimation() then return true end
  end
  return false
end
--- karedeki cesetleri yuke al (kapasiteye kadar); donus: alinan sayi
function M.pickBodies(st, sq, cap)
  local list = st and sq and sq:getDeadBodys()
  if not list then return 0 end
  local n = 0
  for i = list:size() - 1, 0, -1 do
    if M.total(st) + M.BODY_VOL > cap + 1e-3 then break end
    local body = list:get(i)
    if body and not body:isPerformingGrappleAnimation() then
      local fem, outfit = body:isFemale(), body:getOutfitName()
      local item = body:becomeCorpseItem(false)
      if item then
        bodySeq = bodySeq + 1
        local k = tostring(getTimestampMs()) .. "-" .. bodySeq
        heldItems[k] = item
        if type(st.dead) ~= "table" then st.dead = {} end
        table.insert(st.dead, { k = k, f = fem and true or false, o = outfit })
        if not st.r then st.r, st.g, st.b = 0.34, 0.26, 0.23 end
        n = n + 1
      end
    end
  end
  return n
end
--- yukteki cesetleri karelere birak (sirayla dagitir); donus: birakilan sayi
function M.dropBodies(st, squares)
  if M.bodies(st) == 0 or not squares or #squares == 0 then return 0 end
  local n = 0
  for i, e in ipairs(st.dead) do
    local sq = squares[((i - 1) % #squares) + 1]
    local item = heldItems[e.k]
    heldItems[e.k] = nil
    if item then
      sq:AddWorldInventoryItem(item, 0.2 + ZombRand(60) / 100, 0.2 + ZombRand(60) / 100, 0)
    else
      createRandomDeadBody(sq, 3)
    end
    n = n + 1
  end
  st.dead = {}
  return n
end
--- a'ya b'nin cesetlerini aktar (kapasiteye kadar)
function M.pourBodies(a, b, cap)
  local n = 0
  while M.bodies(b) > 0 and M.total(a) + M.BODY_VOL <= cap + 1e-3 do
    if type(a.dead) ~= "table" then a.dead = {} end
    table.insert(a.dead, table.remove(b.dead))
    if not a.r then a.r, a.g, a.b = b.r, b.g, b.b end
    n = n + 1
  end
  return n
end
--- a'ya b'den en cok cap kadar aktar (renk hacim agirlikli); donus: aktarilan
function M.pour(a, b, cap)
  local tb = M.total(b) - M.bodies(b) * M.BODY_VOL
  if tb <= 1e-6 then return 0 end
  local room = max(0, cap - M.total(a))
  local k = min(1, room / tb)
  if k <= 0 then return 0 end
  local ta = M.total(a)
  local moved = 0
  for mat, v in pairs(b.v) do
    local m = v * k
    a.v[mat] = (a.v[mat] or 0) + m
    b.v[mat] = v - m
    if b.v[mat] < 1e-4 then b.v[mat] = nil end
    moved = moved + m
  end
  if b.r then
    if a.r and ta > 0 then
      local w = moved / (ta + moved)
      a.r, a.g, a.b = a.r + (b.r - a.r) * w, a.g + (b.g - a.g) * w, a.b + (b.b - a.b) * w
    else
      a.r, a.g, a.b = b.r, b.g, b.b
    end
  end
  if M.total(b) <= 1e-4 then b.v, b.r, b.g, b.b = {}, nil, nil, nil end
  return moved
end
--- moloz + ceset aktarimi (kamyon kasasi / konteyner; kirici hunisi bodies = false)
function M.pourAll(a, b, cap, bodies)
  local moved = M.pour(a, b, cap)
  if bodies then moved = moved + M.pourBodies(a, b, cap) * M.BODY_VOL end
  if M.total(b) <= 1e-4 then b.v, b.r, b.g, b.b = {}, nil, nil, nil end
  return moved
end
--- yuk bosaltildi: renk yalniz ceset de kalmadiysa silinir
local function emptied(st)
  st.v = {}
  if M.bodies(st) == 0 then st.r, st.g, st.b = nil, nil, nil end
end
M.emptied = emptied
--- yukun bir kismini (frac) kareye moloz olarak birak
local function spill(st, sq, frac)
  if not sq or not st then return 0 end
  local n = 0
  -- 31 Eki (6): yuk rengi zaten yigin rengi (R.take / M.pour) - raw: her aktarmada yeniden acilmasin (itilen yigin beyazlasiyordu)
  for mat, v in pairs(st.v) do
    local m = v * frac
    if m > 1e-3 then TW.Rubble.add(sq, mat, m, st.r, st.g, st.b, true); n = n + m end
  end
  return n
end
M.spill = spill
--- yukten kareye yalniz karenin bos yeri kadar birak (R.CAP asilmaz -> R.spread komsulara dagitmaz); yukten duser.
--- donus: birakilan m3. Kati / zeminsiz (ust katta) kare almaz.
local function shove(st, sq)
  if not sq or not st or sq:isSolid() or sq:isSolidTrans() then return 0 end
  if sq:getZ() > 0 and not sq:getFloor() then return 0 end
  local R = TW.Rubble
  local tot = R.total(st)
  if tot <= 1e-3 then return 0 end
  local o = R.find(sq)
  local s2 = o and o:getModData().twRubble
  local fill = (type(s2) == "table" and type(s2.v) == "table") and R.total(s2) or 0
  local room = R.CAP - fill - 0.005
  if room <= 0.01 then return 0 end
  local k = min(1, room / tot)
  local n = spill(st, sq, k)
  for mat, v in pairs(st.v) do
    st.v[mat] = v * (1 - k)
    if st.v[mat] < 1e-3 then st.v[mat] = nil end
  end
  if R.total(st) <= 1e-3 then st.v, st.r, st.g, st.b = {}, nil, nil, nil end
  return n
end
M.shove = shove
local function sync(veh, part)
  if isServer() and veh and part then veh:transmitPartModData(part) end
end

-- ---------- hedef ----------
--- alici parca + kapasite: damperli kamyon kasasi ya da kirici hunisi (yoksa nil)
function M.receiver(v)
  local k = v and M.kind(v)
  if k == "truck" then return v:getPartById("TW_Bed"), M.TRUCK_CAP end
  if k == "skip" and KD then return v:getPartById("TW_Bed"), KD.cap end
  if k == "crusher" and CD then return v:getPartById("TW_Crusher"), CD.cap end
  return nil
end
--- (wx, wy, wh) noktasi bir alicinin (kamyon kasasi / kirici hunisi) ustunde mi: arac ya da nil. wh nil: yukseklik
--- denetlenmez (kamyon arkadan huniye dokerken). Dikdortgen: { yari genislik, -, z0, z1, taban / ust kenar y }
function M.truckAt(wx, wy, wh, self)
  local hit = nil
  local TD = TW.TruckData
  TW.eachVehicle(function(v)
    if v == self or abs(v:getX() - wx) >= 6 or abs(v:getY() - wy) >= 6 then return end
    local k = M.kind(v)
    local D = (k == "truck" and TD) or (k == "crusher" and CD) or (k == "skip" and KD) or nil
    if not D then return end
    local rect = (k == "truck" or k == "skip") and D.bed or D.hopper
    local fr = M.frame(v, D.ground)
    if fr then
      local p = M.toLocal(fr, wx, wy, wh or 0)
      if abs(p[1]) <= rect[1] + 0.3 and p[3] >= rect[3] - 0.3 and p[3] <= rect[4] + 0.3 and (not wh or p[2] >= rect[5] - 0.6) then hit = v; return true end
    end
  end)
  return hit
end

--- uc noktasi (dunya x, y, yukseklik) yakinindaki is hedefi. tool: uc kimligi, loaded: kepce dolu
--- donus: { kind = "wall" | "floor" | "rubble" | "truck" | "ground", sq, side, z, truck } ya da nil
--- uc icin alinabilir moloz mu (kepce hepsi, kiskac ayiklanabilir, kirici kepce mineral)
local function rubbleFor(r, tool)
  local st = r and r:getModData().twRubble
  if not st then return false end
  if tool == "crushbucket" then return M.mineral(st) > 0.01 end
  return tool == "bucket" or M.sortable(st, tool) > 0.01
end
--- (wx, wy) cevresindeki (en cok rad) en yakin uygun moloz karesi. 28 Eki kullanici: "yerdeki molozlari secmekte
--- gucluk" - uc tam karede olmali + duvar onceligi + izometrik tiklama yigin ustunden bir kare kayiyordu.
M.RUBBLE_SNAP = 0.95
function M.rubbleNear(wx, wy, z, tool, rad)
  rad = rad or M.RUBBLE_SNAP
  local cell = getCell()
  local best, bd = nil, rad * rad
  local cx, cy = floor(wx), floor(wy)
  for dx = -1, 1 do
    for dy = -1, 1 do
      local sq = cell:getGridSquare(cx + dx, cy + dy, z)
      if sq then
        local ex, ey = sq:getX() + 0.5 - wx, sq:getY() + 0.5 - wy
        local d = ex * ex + ey * ey
        if d < bd and rubbleFor(TW.Rubble.find(sq), tool) then best, bd = sq, d end
      end
    end
  end
  return best
end

-- 28 Eki kullanici: "molozu tek tek toplamak ile makineyle toplamak arasinda fark olmali". Makine bir hamlede hedef
-- yiginin cevresindeki (duvar arkasi haric) birden cok yigini alir, en yakindan baslayarak; ucun yigin siniri ve
-- kapasitesi (m3) sinirlar. El ile toplama yigin yigin kalir.
M.SWEEP = { bucket = { piles = 6, rad = 1.5 }, grapple = { piles = 4, rad = 1.5 }, crushbucket = { piles = 3, rad = 1.5 } }
--- (x, y) karesinden bir adim (dx | dy) gecilebilir mi (arada duvar yok)
local function stepOpen(cell, x, y, z, dx, dy)
  if dx == 1 then return TW.findWall(cell:getGridSquare(x + 1, y, z), "W") == nil end
  if dx == -1 then return TW.findWall(cell:getGridSquare(x, y, z), "W") == nil end
  if dy == 1 then return TW.findWall(cell:getGridSquare(x, y + 1, z), "N") == nil end
  if dy == -1 then return TW.findWall(cell:getGridSquare(x, y, z), "N") == nil end
  return true
end
--- komsu kareye duvarsiz yol var mi (kosegen: iki L yolundan biri acik)
local function reachOpen(cell, x, y, z, dx, dy)
  if dx == 0 or dy == 0 then return stepOpen(cell, x, y, z, dx, dy) end
  return (stepOpen(cell, x, y, z, dx, 0) and stepOpen(cell, x + dx, y, z, 0, dy))
    or (stepOpen(cell, x, y, z, 0, dy) and stepOpen(cell, x, y + dy, z, dx, 0))
end
--- hedef karenin cevresinde ucun alabildigi yiginlar (en yakindan, en cok SWEEP.piles; ilk eleman sq0)
function M.rubbleSweep(sq0, tool)
  local sw = M.SWEEP[tool or ""]
  if not sq0 then return {} end
  if not sw then return rubbleFor(TW.Rubble.find(sq0), tool) and { sq0 } or {} end
  local cell = getCell()
  local x0, y0, z = sq0:getX(), sq0:getY(), sq0:getZ()
  local list = {}
  local r = math.ceil(sw.rad)
  for dx = -r, r do
    for dy = -r, r do
      local d = dx * dx + dy * dy
      if d <= sw.rad * sw.rad then
        local s = d == 0 and sq0 or cell:getGridSquare(x0 + dx, y0 + dy, z)
        if s and rubbleFor(TW.Rubble.find(s), tool) and (d == 0 or (abs(dx) <= 1 and abs(dy) <= 1 and reachOpen(cell, x0, y0, z, dx, dy))) then
          list[#list + 1] = { s, d }
        end
      end
    end
  end
  table.sort(list, function(a, b) return a[2] < b[2] end)
  local out = {}
  for i = 1, min(#list, sw.piles) do out[i] = list[i][1] end
  return out
end

--- ucun ulastigi (3x3, duvar arkasi haric) cesetli kareler
function M.bodySweep(sq0)
  if not sq0 then return {} end
  local cell = getCell()
  local x0, y0, z = sq0:getX(), sq0:getY(), sq0:getZ()
  local out = {}
  for dx = -1, 1 do
    for dy = -1, 1 do
      local s = (dx == 0 and dy == 0) and sq0 or cell:getGridSquare(x0 + dx, y0 + dy, z)
      if s and M.hasBodies(s) and ((dx == 0 and dy == 0) or reachOpen(cell, x0, y0, z, dx, dy)) then out[#out + 1] = s end
    end
  end
  return out
end
--- (wx, wy) cevresindeki en yakin cesetli kare (moloz gibi RUBBLE_SNAP)
function M.bodyNear(wx, wy, z)
  local cell = getCell()
  local best, bd = nil, M.RUBBLE_SNAP * M.RUBBLE_SNAP
  for dx = -1, 1 do
    for dy = -1, 1 do
      local sq = cell:getGridSquare(floor(wx) + dx, floor(wy) + dy, z)
      if sq then
        local ex, ey = sq:getX() + 0.5 - wx, sq:getY() + 0.5 - wy
        local d = ex * ex + ey * ey
        if d < bd and M.hasBodies(sq) then best, bd = sq, d end
      end
    end
  end
  return best
end

function M.excTarget(wx, wy, wh, tool, loaded, self)
  local cell = getCell()
  local z = floor((wh + 0.05) / LH)
  if z < 0 then z = 0 end
  local hv = wh - z * LH
  if M.CARRY[tool or ""] and loaded then
    -- kamyon kasasi: uc kasa dikdortgeninin ustunde mi
    local hit = M.truckAt(wx, wy, wh, self)
    if hit then return { kind = "truck", truck = hit, z = z } end
    -- yere: uc altindaki ilk zemin
    local sq = cell:getGridSquare(floor(wx), floor(wy), z)
    while sq and z > 0 and not TW.findFloor(sq) do z = z - 1; sq = cell:getGridSquare(floor(wx), floor(wy), z) end
    if sq then return { kind = "ground", sq = sq, z = z } end
    return nil
  end
  -- moloz (alan uclar): duvardan once ve yakin karelerde ara
  if (M.CARRY[tool or ""] or tool == "crushbucket") and hv < 1.8 then
    local rs = M.rubbleNear(wx, wy, z, tool)
    if rs then return { kind = "rubble", sq = rs, sqs = M.rubbleSweep(rs, tool), z = z, sort = M.CARRY[tool] ~= nil and tool ~= "bucket", crush = tool == "crushbucket" or nil } end
    local bs = M.BODY_TOOLS[tool or ""] and M.bodyNear(wx, wy, z)
    if bs then return { kind = "rubble", sq = bs, sqs = { bs }, z = z, bodies = true } end
  end
  -- duvar kenari
  if hv >= 0.2 then
    local sx, sy = floor(wx), floor(wy)
    local fx, fy = wx - sx, wy - sy
    local cands = { { fy, sx, sy, "N" }, { 1 - fy, sx, sy + 1, "N" }, { fx, sx, sy, "W" }, { 1 - fx, sx + 1, sy, "W" } }
    table.sort(cands, function(a, b) return a[1] < b[1] end)
    for _, c in ipairs(cands) do
      if c[1] > 0.6 then break end
      local s = cell:getGridSquare(c[2], c[3], z)
      if s and TW.findWall(s, c[4]) then return { kind = "wall", sq = s, side = c[4], z = z } end
    end
  end
  local sq = cell:getGridSquare(floor(wx), floor(wy), z)
  if not sq then return nil end
  local fl, _, fname = TW.findFloor(sq)
  if hv < 0.7 and fl and TW.jackFloorOK(sq, fname) then
    return { kind = "floor", sq = sq, side = "F", z = z }
  end
  return nil
end

-- ---------- is (tek oyunculu / sunucu) ----------
local lastWork = {}
--- veh: ekskavator, tool, tgt (excTarget), from: darbe yonu icin arac konumu. donus: sonuc metni (gunluk)
function M.excWork(veh, tool, tgt)
  if not veh or not tgt then return nil end
  local d = M.TOOLS[tool or ""]
  local arm = veh:getPartById("TW_Arm")
  local now = getTimestampMs()
  local id = veh:getId()
  if (lastWork[id] or 0) > now then return nil end
  lastWork[id] = now + M.WORK_GAP_MS
  local sq = tgt.sq
  local x, y = sq and sq:getX() + 0.5 or veh:getX(), sq and sq:getY() + 0.5 or veh:getY()
  local dx, dy = x - veh:getX(), y - veh:getY()
  local dl = sqrt(dx * dx + dy * dy)
  if dl < 0.01 then dl = 1 end
  dx, dy = dx / dl, dy / dl
  if tgt.kind == "wall" or tgt.kind == "floor" then
    if not d then return nil end
    -- 19 Kas (Minidoracat: makine islerinin kendi sandbox anahtari yok): MachineWork kapali -> uclar bina kirmaz
    if not TW.sandbox("MachineWork", true) then return nil end
    local mat = TW.targetMat and TW.targetMat(sq, tgt.side) or nil
    local k = (mat and d.mats[mat]) or 1
    if tgt.kind == "floor" then k = k * d.floor end
    local e = d.power * k
    local r = TW.jackHit(sq, tgt.side, e, dx, dy)
    if r == "break" and d.yield and mat and TW.toolYield then TW.toolYield(d, sq, mat) end
    addSound(nil, sq:getX(), sq:getY(), sq:getZ(), 40, 50)
    return tool .. " " .. tgt.kind .. " " .. (mat or "?") .. " " .. floor(e / 1000) .. " kJ -> " .. tostring(r)
  end
  if tool == "crushbucket" and tgt.kind == "rubble" then
    local box = veh:getPartById("TW_Toolbox")
    box = box and box:getItemContainer()
    -- yalniz mineral malzeme, cevrim basina en cok CRUSH_BUCKET m3 (cevredeki yiginlardan); geri kalan yerinde
    local want = M.CRUSH_BUCKET
    local made, left, piles = 0, nil, 0
    local amd = arm and arm:getModData() or {}
    if type(amd.twAcc) ~= "table" then amd.twAcc = {} end
    for _, s in ipairs(M.rubbleSweep(sq, tool)) do
      if want <= 1e-4 or left then break end
      local st = TW.Rubble.take(s)
      if st then
        local pick = { v = {} }
        for mat, v in pairs(st.v) do
          if M.MINERAL[TW.Rubble.matOf(mat)] and want > 1e-4 then
            local m = min(v, want)
            pick.v[mat] = m
            st.v[mat] = v - m
            if st.v[mat] < 1e-4 then st.v[mat] = nil end
            want = want - m
          end
        end
        if box and M.total(pick) > 0 then
          local n
          n, left = M.crushInto(pick, 1, box, amd.twAcc)
          made = made + n
          piles = piles + 1
        end
        for mat, v in pairs(pick.v) do st.v[mat] = (st.v[mat] or 0) + v end    -- sigmayan / kirilmayan geri
        if M.total(st) > 1e-3 then spill(st, s, 1) end
      end
    end
    if piles == 0 and not box then return nil end
    if arm then sync(veh, arm) end
    addSound(nil, sq:getX(), sq:getY(), sq:getZ(), 30, 40)
    return "kirici kepce " .. made .. " esya, " .. piles .. " yigin" .. (left and " (kutu dolu)" or "")
  end
  local carry = M.CARRY[tool or ""]
  if not carry or not arm then return nil end
  local bucket = loadOf(arm)
  if tgt.kind == "rubble" then
    local piles = 0
    for _, s in ipairs(M.rubbleSweep(sq, tool)) do
      if M.total(bucket) >= carry.cap - 1e-3 then break end
      local st = TW.Rubble.take(s)
      if st then
        if carry.mats then
          -- kiskac: yalniz secilen malzemeler; geri kalan yerinde kalir
          local pick = { v = {}, r = st.r, g = st.g, b = st.b }
          for mat, v in pairs(st.v) do if carry.mats[TW.Rubble.matOf(mat)] then pick.v[mat] = v; st.v[mat] = nil end end
          M.pour(bucket, pick, carry.cap)
          for mat, v in pairs(pick.v) do st.v[mat] = (st.v[mat] or 0) + v end
        else
          M.pour(bucket, st, carry.cap)
        end
        if M.total(st) > 1e-3 then spill(st, s, 1) end       -- sigmayan geri
        piles = piles + 1
      end
    end
    local got = 0
    if M.BODY_TOOLS[tool] then
      for _, s in ipairs(M.bodySweep(sq)) do got = got + M.pickBodies(bucket, s, carry.cap) end
    end
    if piles == 0 and got == 0 then return nil end
    sync(veh, arm)
    addSound(nil, sq:getX(), sq:getY(), sq:getZ(), 15, 20)
    return "kepce aldi " .. string.format("%.2f", M.total(bucket)) .. " m3, " .. piles .. " yigin, " .. got .. " ceset"
  end
  if tgt.kind == "truck" and tgt.truck then
    local bed, cap = M.receiver(tgt.truck)
    if not bed then return nil end
    local tl = loadOf(bed)
    local moved = M.pourAll(tl, bucket, cap, M.kind(tgt.truck) ~= "crusher")
    sync(veh, arm); sync(tgt.truck, bed)
    return "kamyona " .. string.format("%.2f", moved) .. " m3 (kasa " .. string.format("%.1f", M.total(tl)) .. ")"
  end
  if tgt.kind == "ground" and carry.mats then
    -- 28 Eki: kiskacin ayiklanmis yuku (metal + ahsap) yere molozdan yigin degil, malzeme olarak iner (el ile temizlikle
    -- ayni oran: 0.03 m3 basina bir esya, TW.salvage) - ayiklamanin karsiligi
    local n = 0
    for mat, v in pairs(bucket.v) do
      local k = min(M.SORTED_MAX - n, max(1, floor(v / 0.03 + 0.5)))
      for i = 1, k do
        local t = TW.salvage(mat, true)
        if t then sq:AddWorldInventoryItem(t, 0.2 + ZombRand(60) / 100, 0.2 + ZombRand(60) / 100, 0, true) end
      end
      n = n + k
    end
    M.dropBodies(bucket, { sq })
    emptied(bucket)
    sync(veh, arm)
    addSound(nil, sq:getX(), sq:getY(), sq:getZ(), 15, 20)
    return "kiskac ayiklanmis yuku birakti: " .. n .. " esya"
  end
  if tgt.kind == "ground" then
    local n = spill(bucket, sq, 1)
    M.dropBodies(bucket, { sq })
    emptied(bucket)
    sync(veh, arm)
    return "kepce bosaltti " .. string.format("%.2f", n) .. " m3"
  end
  return nil
end
-- 28 Eki: HIDROLIK MOTORA BAGLI. Kol / kepce / kasa yalniz motor calisirken oynar (eskiden motor kapaliyken de
-- calisiyordu); her is cevrimi depodan ek yakit yakar (hidrolik pompa yuku; rolanti tuketimi vanilla). Litre / is,
-- sandbox MachineFuel (%) ile carpilir (0 = ek yakit yok). Depo 200 L: ekskavator ~2000 hamle.
M.FUEL = { excavator = 0.1, loader = 0.08, truck = 0.3 }
function M.hydraulics(veh)
  return veh ~= nil and veh:isEngineRunning() == true
end
function M.burn(veh, kind)
  local l = (M.FUEL[kind or ""] or 0) * TW.sandbox("MachineFuel", 100) / 100
  if not veh or l <= 0 then return 0 end
  local tank = veh:getPartById("GasTank")
  if not tank then return 0 end
  local amt = tank:getContainerContentAmount()
  local n = max(0, amt - l)
  tank:setContainerContentAmount(n)
  if isServer() then veh:transmitPartModData(tank) end
  return amt - n
end
local excWork0 = M.excWork
function M.excWork(veh, tool, tgt)
  if not M.hydraulics(veh) then return nil end
  local r = excWork0(veh, tool, tgt)
  if r then M.burn(veh, "excavator") end
  return r
end
M.excWork = TW.guarded(M.excWork)

--- sunucu dogrulamasi: surucu, uc, uzaklik (donus ekseninden)
function M.serverExc(player, args)
  local veh = getVehicleById and getVehicleById(tonumber(args.vid) or -1)
  if not veh or M.kind(veh) ~= "excavator" or veh:getDriver() ~= player then return end
  local tool = M.excTool(veh)
  local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z)
  if not x or not y or not z then return end
  local reach = M.excData(veh).reach or M.REACH
  if abs(veh:getX() - x) > reach or abs(veh:getY() - y) > reach then return end
  local tgt = { kind = args.kind }
  if args.kind == "truck" then
    tgt.truck = getVehicleById(tonumber(args.truck) or -1)
    if not tgt.truck or not M.receiver(tgt.truck) or abs(tgt.truck:getX() - x) > 8 or abs(tgt.truck:getY() - y) > 8 then return end
  else
    tgt.sq = getCell():getGridSquare(x, y, z)
    if not tgt.sq then return end
    if args.kind == "wall" or args.kind == "floor" then
      tgt.side = args.kind == "floor" and "F" or args.side
      if tgt.side ~= "N" and tgt.side ~= "W" and tgt.side ~= "F" then return end
    elseif args.kind ~= "rubble" and args.kind ~= "ground" then
      return
    end
    -- 9 Kas: safehouse (World.lua TW.mayBreak)
    if not TW.mayBreak(tgt.sq, player, (tgt.side == "N" or tgt.side == "W") and tgt.side or nil) then return end
  end
  M.excWork(veh, tool, tgt)
end

-- ---------- kamyon ----------
--- kasayi arkaya bosalt: yuk arka 3 sira x 3 kareye yayilir
--- kasa yukunu aracin arkasina birak (kamyon kasasi / moloz konteyneri); arkada kirici varsa hunisine
local function dumpRear(veh, D)
  local bed = veh:getPartById("TW_Bed")
  local st = loadOf(bed)
  local tot = M.total(st)
  if tot <= 1e-3 then return 0 end
  local fr = M.frame(veh, D and D.ground)
  if not fr then return 0 end
  local cell = getCell()
  local rear = D and D.rear or -4.0
  local hx, hy = M.toWorld(fr, { 0, 0, rear - 0.8 })
  local cr = M.truckAt(hx, hy, nil, veh)
  if cr and (M.kind(cr) == "crusher" or M.kind(cr) == "skip") then   -- 29 Eki: arkadaki konteynere de
    local hp, cap = M.receiver(cr)
    local moved = hp and M.pourAll(loadOf(hp), st, cap, M.kind(cr) == "skip") or 0
    if hp then sync(cr, hp) end
    if M.total(st) <= 1e-3 then
      st.v, st.r, st.g, st.b = {}, nil, nil, nil
      sync(veh, bed)
      addSound(nil, floor(veh:getX()), floor(veh:getY()), fr.z, 25, 30)
      if TW.log then TW.log("kasa huniye bosaltildi " .. string.format("%.1f", moved) .. " m3") end
      return moved
    end
  end
  local spots, seen = {}, {}
  for _, dz in ipairs({ 0.6, 1.6, 2.6 }) do
    for _, lx in ipairs({ -0.9, 0, 0.9 }) do
      local wx, wy = M.toWorld(fr, { lx, 0, rear - dz })
      local k = floor(wx) .. "," .. floor(wy)
      local sq = not seen[k] and cell:getGridSquare(floor(wx), floor(wy), fr.z)
      if sq then seen[k] = true; spots[#spots + 1] = sq end
    end
  end
  if #spots == 0 then return 0 end
  local n = 0
  for _, sq in ipairs(spots) do n = n + spill(st, sq, 1 / #spots) end
  n = n + M.dropBodies(st, spots) * M.BODY_VOL
  emptied(st)
  sync(veh, bed)
  addSound(nil, floor(veh:getX()), floor(veh:getY()), fr.z, 25, 30)
  if TW.log then TW.log("kasa bosaltildi " .. string.format("%.1f", n) .. " m3, " .. #spots .. " kare") end
  return n
end
function M.truckDump(veh)
  if not veh or M.kind(veh) ~= "truck" then return 0 end
  return dumpRear(veh, TW.TruckData)
end
-- 29 Eki MOLOZ KONTEYNERI (tools/skip.js): motor yok - yanindaki oyuncu arka kapagi acar (sag tik menusu)
M.SKIP_REACH = 3.5
function M.skipDump(veh)
  if not veh or M.kind(veh) ~= "skip" then return 0 end
  return dumpRear(veh, KD)
end
M.skipDump = TW.guarded(M.skipDump)
--- oyuncu konteynerin yaninda mi (aracta degil, ayni kat, merkezden SKIP_REACH kare)
function M.nearSkip(player, veh)
  if not player or not veh or player:getVehicle() then return false end
  if floor(player:getZ()) ~= floor(veh:getZ()) then return false end
  local dx, dy = player:getX() - veh:getX(), player:getY() - veh:getY()
  return dx * dx + dy * dy <= M.SKIP_REACH * M.SKIP_REACH
end
function M.serverSkipDump(player, args)
  local veh = getVehicleById and getVehicleById(tonumber(args.vid) or -1)
  if not veh or not M.nearSkip(player, veh) then return end
  M.skipDump(veh)
end
local truckDump0 = M.truckDump
function M.truckDump(veh)
  if not M.hydraulics(veh) then return 0 end
  local n = truckDump0(veh)
  if n and n > 0 then M.burn(veh, "truck") end
  return n
end
M.truckDump = TW.guarded(M.truckDump)

-- ---------- buldozer bicagi ----------
-- Bicak yolundaki karelerin molozunu toplar (kapasite BLADE_CAP); dolunca fazlasi bicagin hemen onune yigilir
-- (moloz ileri itilir); geri giderken ya da durunca bicaktaki yuk onune birakilir. Saglam duvara buldozer artik
-- yikim araci gibi vurmaz (TilterWreck_Client.lua DOZER_E).
M.BLADE_CAP = 1.6
local blades = {}
M.blades = blades
function M.dozerBlade(veh)
  if not veh or M.kind(veh) ~= "dozer" then return 0 end
  local kmh = veh:getCurrentSpeedKmHour()
  local id = veh:getId()
  local b = blades[id]
  if not b then b = { v = {} }; blades[id] = b end
  local fr = M.frame(veh, -0.585)
  if not fr then return 0 end
  local sc = veh:getScript()
  local ext = sc:getExtents()
  local front = ext:z() * 0.5 + 0.35
  local cell = getCell()
  local moved = 0
  local function sqAt(lx, lz)
    local wx, wy = M.toWorld(fr, { lx, 0, lz })
    return cell:getGridSquare(floor(wx), floor(wy), fr.z)
  end
  if kmh > 0.8 then
    -- 31 Eki (2) kullanici: "ileri gidince molozlar kayboluyor, geri gelince gorunuyor" - yuk gorunmez bicak
    -- belleginde tutuluyordu. Artik itilir: her seritte bicagin onundeki karenin molozu bir ilerideki kareye tasinir
    -- (yigin bicagin onunde gorunur kalir); ilerisi kapaliysa (duvar / kati / zeminsiz) bicakta birikir.
    -- 31 Eki (6) kullanici: "biraz ileri gidince spawn olanlar" (fotograf: buldozerin ustunde / arkasinda yeni yiginlar).
    -- Itilen kare R.CAP'i asinca R.spread fazlayi EN BOS komsulara dagitiyordu - en bos kareler buldozerin az once
    -- temizledigi (altinda kalan) kareler. Artik ileri kareye yalniz bos yeri kadar itilir (M.shove, yayilma yok); kalan
    -- bicakta birikir, bicak dolunca fazlasi onune ve yanlara (bicak genisliginin disina, set gibi) birakilir - hicbir
    -- zaman makinenin altina / arkasina.
    local seen = {}
    for _, lx in ipairs({ -ext:x() * 0.42, 0, ext:x() * 0.42 }) do
      local sq = sqAt(lx, front)
      if sq and not seen[sq] then
        seen[sq] = true
        local st = TW.Rubble.take(sq)
        if st then
          local ahead = sqAt(lx, front + 1.0)
          if ahead and ahead ~= sq then
            seen[ahead] = true
            moved = moved + shove(st, ahead)
          end
          moved = moved + M.pour(b, st, 1e9)
        end
      end
    end
    if M.total(b) > M.BLADE_CAP then
      local over = { v = {}, r = b.r, g = b.g, b = b.b }
      local k = (M.total(b) - M.BLADE_CAP) / M.total(b)
      for mat, v in pairs(b.v) do over.v[mat] = v * k; b.v[mat] = v * (1 - k) end
      local side = ext:x() * 0.5 + 0.6
      for _, p in ipairs({ { 0, front + 1.0 }, { -side, front }, { side, front }, { -side, front - 1.0 }, { side, front - 1.0 } }) do
        if M.total(over) <= 1e-3 then break end
        shove(over, sqAt(p[1], p[2]))
      end
      M.pour(b, over, 1e9)                 -- yer yoksa bicakta kalir (durunca birakilir)
    end
  elseif M.total(b) > 1e-3 and kmh < 0.3 then
    -- durdu / geri: yuk bicagin onune (once on sira, sonra bir ileri, sonra yanlar); sigmayan on ortaya (yayilir)
    local side = ext:x() * 0.5 + 0.6
    for _, p in ipairs({ { 0, front + 0.3 }, { -ext:x() * 0.42, front + 0.3 }, { ext:x() * 0.42, front + 0.3 },
      { 0, front + 1.3 }, { -ext:x() * 0.42, front + 1.3 }, { ext:x() * 0.42, front + 1.3 }, { -side, front }, { side, front } }) do
      if M.total(b) <= 1e-3 then break end
      shove(b, sqAt(p[1], p[2]))
    end
    if M.total(b) > 1e-3 then spill(b, sqAt(0, front + 0.3), 1) end
    b.v, b.r, b.g, b.b = {}, nil, nil, nil
  end
  return moved
end
M.dozerBlade = TW.guarded(M.dozerBlade)
--- 31 Eki: surucusu inmis buldozerin bicagindaki yuk onune birakilir (eskiden surucu donene kadar bellekte kaliyor,
--- kayit / cikista kayboluyordu). Sunucu / tek oyunculu, saniyede bir (TilterWreck_Server.lua).
function M.bladeIdle()
  for id, b in pairs(blades) do
    local veh = getVehicleById and getVehicleById(id)
    if not veh then
      if M.total(b) <= 1e-3 then blades[id] = nil end
    elseif not veh:getDriver() and M.total(b) > 1e-3 then
      M.dozerBlade(veh)
    end
  end
end
M.bladeIdle = TW.guarded(M.bladeIdle)

-- ---------- lastikli yukleyici ----------
-- Kollar lift (rad) kadar kalkar; kepce mutlak egim pitch (rad, + geri kivrik). Kepce agzi (lip) is noktasi: kollar
-- asagidayken (liftMin + 12 derece altinda) bos kepce agzin onundeki 3 karenin (kepce genisligi) molozunu alir
-- (LD.cap m3); dolu kepce agiz kamyon kasasinin ustundeyse kasaya, degilse agzin altindaki kareye bosalir.
--- yukleyici geometrisi arac basina (mini yukleyici TW_SkidSteer: SkidSteerData)
function M.loaderData(veh)
  local sc = veh and veh:getScript()
  if SD and sc and sc:getName() == "TW_SkidSteer" then return SD end
  return LD
end
function M.loaderLip(lift, pitch, D)
  local LD = D or LD
  local P = LD.armPivot
  local tip = { P[1], P[2] + LD.armLen * sin(lift), P[3] + LD.armLen * cos(lift) }
  local l = mv(Rx(-(pitch or 0)), LD.lip)
  return { tip[1] + l[1], tip[2] + l[2], tip[3] + l[3] }, tip
end
function M.loaderTarget(veh, lift, loaded)
  local LD = M.loaderData(veh)
  local fr = M.frame(veh, LD.ground)
  if not fr then return nil end
  lift = clamp(lift or 0, LD.liftMin * RAD, LD.liftMax * RAD)
  local lip = M.loaderLip(lift, loaded and 0.2 or 0, LD)
  local wx, wy, wh = M.toWorld(fr, lip)
  local cell = getCell()
  if loaded then
    local t = M.truckAt(wx, wy, wh, veh)
    if t then return { kind = "truck", truck = t, x = wx, y = wy, h = wh } end
    local sq = cell:getGridSquare(floor(wx), floor(wy), fr.z)
    return sq and { kind = "ground", sq = sq, x = wx, y = wy, h = wh } or nil
  end
  if lift > (LD.liftMin + 12) * RAD then return nil end
  -- 28 Eki: kepce genisligi x iki sira (agzin onu + bir kare ilerisi) - bir hamlede birden cok yigin, kapasiteye kadar
  local list, seen = {}, {}
  for _, dz in ipairs({ 0.3, 1.2 }) do
    for _, lx in ipairs({ 0, -LD.width * 0.33, LD.width * 0.33 }) do
      local x, y = M.toWorld(fr, { lip[1] + lx, 0, lip[3] + dz })
      local sq = cell:getGridSquare(floor(x), floor(y), fr.z)
      if sq and not seen[sq] then
        seen[sq] = true
        if TW.Rubble.find(sq) or M.hasBodies(sq) then list[#list + 1] = sq end
      end
    end
  end
  if #list == 0 then return nil end
  return { kind = "rubble", sqs = list, sq = list[1], x = wx, y = wy, h = wh }
end
--- yukleyici isi (tek oyunculu / sunucu): hedef sunucunun arac konumundan hesaplanir
function M.loaderWork(veh, lift)
  if not veh or M.kind(veh) ~= "loader" then return nil end
  local part = veh:getPartById("TW_Loader")
  if not part then return nil end
  local now = getTimestampMs()
  local id = veh:getId()
  if (lastWork[id] or 0) > now then return nil end
  lastWork[id] = now + M.WORK_GAP_MS
  local LD = M.loaderData(veh)
  local bucket = loadOf(part)
  local loaded = M.total(bucket) > 0.05
  local tgt = M.loaderTarget(veh, lift, loaded)
  if not tgt then return nil end
  if tgt.kind == "rubble" then
    for _, sq in ipairs(tgt.sqs) do
      if M.total(bucket) >= LD.cap - 1e-3 then break end
      local st = TW.Rubble.take(sq)
      if st then
        M.pour(bucket, st, LD.cap)
        if M.total(st) > 1e-3 then spill(st, sq, 1) end
      end
      M.pickBodies(bucket, sq, LD.cap)
    end
    sync(veh, part)
    addSound(nil, tgt.sq:getX(), tgt.sq:getY(), tgt.sq:getZ(), 15, 20)
    return "yukleyici aldi " .. string.format("%.2f", M.total(bucket)) .. " m3"
  end
  if tgt.kind == "truck" then
    local bed, cap = M.receiver(tgt.truck)
    if not bed then return nil end
    local moved = M.pourAll(loadOf(bed), bucket, cap, M.kind(tgt.truck) ~= "crusher")
    sync(veh, part); sync(tgt.truck, bed)
    return "yukleyici kamyona " .. string.format("%.2f", moved) .. " m3"
  end
  local n = spill(bucket, tgt.sq, 1)
  M.dropBodies(bucket, { tgt.sq })
  emptied(bucket)
  sync(veh, part)
  return "yukleyici bosaltti " .. string.format("%.2f", n) .. " m3"
end
local loaderWork0 = M.loaderWork
function M.loaderWork(veh, lift)
  if not M.hydraulics(veh) then return nil end
  local r = loaderWork0(veh, lift)
  if r then M.burn(veh, "loader") end
  return r
end
M.loaderWork = TW.guarded(M.loaderWork)
-- ---------- hizli baglanti (30 Eki) ----------
-- Surucu panelden ucu degistirir: istenen uc alet kutusundan (TW_Toolbox) kola (TW_Attachment), takili olan kutuya.
-- Hidrolik (motor) gerekir; kepce / kiskac doluyken olmaz (once bosalt). MP: sunucu yapar, parca + kutu esitlenir
-- (vanilla installPart: transmitPartItem; ISBuildUtil: sendRemoveItemFromContainer / sendAddItemToContainer).
M.SWAP_MS = 2500
--- alet kutusundaki uc esyasi (yoksa nil)
function M.toolInBox(veh, tool)
  local d = M.TOOLS[tool or ""]
  local tb = veh and veh:getPartById("TW_Toolbox")
  local box = tb and tb:getItemContainer()
  if not d or not box then return nil, box end
  return box:getFirstTypeRecurse(d.item), box
end
--- degisim yapilabilir mi: true | false, neden ("engine", "loaded", "same", "missing", "fit")
function M.canSwap(veh, tool)
  if not veh or M.kind(veh) ~= "excavator" then return false, "fit" end
  if not M.excData(veh).tools[tool or ""] then return false, "fit" end
  if M.excTool(veh) == tool then return false, "same" end
  if not M.hydraulics(veh) then return false, "engine" end
  local arm = veh:getPartById("TW_Arm")
  if arm and M.total(loadOf(arm)) > 0.05 then return false, "loaded" end
  if not M.toolInBox(veh, tool) then return false, "missing" end
  return true
end
function M.swapTool(veh, tool)
  if not M.canSwap(veh, tool) then return nil end
  local att = veh:getPartById("TW_Attachment")
  local new, box = M.toolInBox(veh, tool)
  if not att or not new or not box then return nil end
  local old = att:getInventoryItem()
  box:Remove(new)
  if isServer() then sendRemoveItemFromContainer(box, new) end
  att:setInventoryItem(new)
  if isServer() then veh:transmitPartItem(att) end
  if old then
    box:AddItem(old)
    if isServer() then sendAddItemToContainer(box, old) end
  end
  return tool
end
M.swapTool = TW.guarded(M.swapTool)
function M.serverSwap(player, args)
  local veh = getVehicleById and getVehicleById(tonumber(args.vid) or -1)
  if not veh or M.kind(veh) ~= "excavator" or veh:getDriver() ~= player then return end
  M.swapTool(veh, tostring(args.tool))
end

function M.serverLoader(player, args)
  local veh = getVehicleById and getVehicleById(tonumber(args.vid) or -1)
  if not veh or M.kind(veh) ~= "loader" or veh:getDriver() ~= player then return end
  M.loaderWork(veh, tonumber(args.lift) or 0)
end

function M.serverBlade(player, args)
  local veh = getVehicleById and getVehicleById(tonumber(args.vid) or -1)
  if not veh or M.kind(veh) ~= "dozer" or veh:getDriver() ~= player then return end
  M.dozerBlade(veh)
end
--- surucunun pozu (ekskavator kolu / kamyon kasasi) diger istemcilere (gorsel; sunucuda etkisi yok)
function M.serverPose(player, args)
  local veh = getVehicleById and getVehicleById(tonumber(args.vid) or -1)
  if not veh or veh:getDriver() ~= player then return end
  local k = M.kind(veh)
  if k ~= "excavator" and k ~= "truck" and k ~= "loader" then return end
  -- 19 Kas (Minidoracat: "pose herkese, menzil / siklik siniri yok"): arac basina en sik POSE_GAP_MS, yalniz
  -- TW.SHATTER_R kare icindeki oyunculara, sayilar sinirli
  local id = veh:getId()
  local now = getTimestampMs()
  if now - (M.poseT[id] or 0) < M.POSE_GAP_MS then return end
  M.poseT[id] = now
  local function n(v) v = tonumber(v) or 0; if v ~= v then return 0 end; return math.max(-100, math.min(100, v)) end
  local msg = { vid = id, yaw = n(args.yaw), boom = n(args.boom), stick = n(args.stick), curl = n(args.curl), tilt = n(args.tilt) }
  local list = getOnlinePlayers and getOnlinePlayers()
  if not list then sendServerCommand("TilterWreck", "pose", msg) return end
  local r, vx, vy = TW.SHATTER_R or 70, veh:getX(), veh:getY()
  for i = 0, list:size() - 1 do
    local pl = list:get(i)
    if pl and pl ~= player and abs(pl:getX() - vx) <= r and abs(pl:getY() - vy) <= r then
      sendServerCommand(pl, "TilterWreck", "pose", msg)
    end
  end
end
M.POSE_GAP_MS = 150          -- istemci en cok 5 / sn (200 ms) gonderir
M.poseT = {}
--- 31 Eki: kasa kalkarken (2.5 sn) surucu inerse bosaltma yine olur (README) - MP sunucusu "surucu degil" diye
--- reddediyordu, kasa inip yuk kaliyordu. Surucu ya da kamyonun 6 kare yakinindaki yaya oyuncu.
function M.serverDump(player, args)
  local veh = getVehicleById and getVehicleById(tonumber(args.vid) or -1)
  if not veh or M.kind(veh) ~= "truck" then return end
  if veh:getDriver() ~= player then
    if veh:getDriver() or player:getVehicle() then return end
    if abs(player:getX() - veh:getX()) > 6 or abs(player:getY() - veh:getY()) > 6 then return end
  end
  M.truckDump(veh)
end

-- ---------- mobil kirici ----------
-- Malzeme -> m3 basina esya (birikimli kesir: 0.4 = her 2.5 m3'te bir). Cakil torbasi (Gravelbag) dolu doger; tugla
-- kirmasindan saglam tugla ayiklanir, betondan donati / metalden hurda miknatisla ayrilir.
M.CRUSH = {
  concrete = { { "Base.Gravelbag", 1.6 }, { "Base.MetalBar", 0.4 } },
  brick = { { "Base.Gravelbag", 1.2 }, { "Base.ClayBrick", 6 } },
  plaster = { { "Base.ConcretePowder", 0.6 } },
  wood = { { "Base.UnusableWood", 3 }, { "Base.Nails", 8 } },
  metal = { { "Base.ScrapMetal", 5 }, { "Base.SmallSheetMetal", 0.6 } },
  glass = { { "Base.BrokenGlass", 2 } },
}
M.CRUSH_ROOM = 4                 -- cikis bolmesinde bu kadar agirlik bos kalmazsa kirici durur (tikanma)
M.CRUSH_BUCKET = 0.3             -- kirici kepce: cevrim basina m3
M.CRUSH_PILE = 60                -- mobil kirici: bant ucundaki karede bu kadar esya varsa durur (tikanma)
M.MINERAL = { concrete = true, brick = true, plaster = true }
--- yigindaki mineral (kirilabilir) hacim
--- kirici calisiyor mu: motor + kontakta anahtar (28 Eki kullanici: anahtar cikinca / inince volan dursun)
function M.crusherPowered(veh)
  return veh:isEngineRunning() and veh:isKeysInIgnition()
end
function M.mineral(st)
  local n = 0
  if st and st.v then for mat, v in pairs(st.v) do if M.MINERAL[TW.Rubble.matOf(mat)] then n = n + v end end end
  return n
end
--- st yukunun k kesrini kir, esyalar box'a (acc: kesir birikimi). Kutu dolarsa durur, kirilmayan st'de kalir.
--- donus: uretilen esya sayisi, kutu doldu mu
function M.crushInto(st, k, box, acc, noSend)
  local made = 0
  for mat, v in pairs(st.v) do
    if box:getContentsWeight() > box:getCapacity() - M.CRUSH_ROOM then return made, true end
    local m = v * k
    st.v[mat] = v - m
    if st.v[mat] < 1e-4 then st.v[mat] = nil end
    for _, e in ipairs(M.CRUSH[TW.Rubble.matOf(mat)] or M.CRUSH.plaster) do
      local id = e[1]
      acc[id] = (acc[id] or 0) + m * e[2]
      while acc[id] >= 1 do
        acc[id] = acc[id] - 1
        local it = box:AddItem(id)
        if it and isServer() and not noSend then sendAddItemToContainer(box, it) end
        made = made + 1
      end
    end
  end
  return made, false
end
-- 6 Kas (kullanici: "sonunda bir seyler dusuyor ama kullanilabilir esya yok, sadece goruntu"): cikti artik bolmede
-- saklanmaz, bant ucunun karesine gercek yer esyasi olarak duser; oyuncu normal yerden alir.
local function beltEnd(veh)
  local wx, wy = wpos(veh, CD.pile[1], 0, CD.pile[3])
  local c = getCell()
  return c and c:getGridSquare(math.floor(wx), math.floor(wy), math.floor(veh:getZ()))
end
local function spot() return ZombRand(15, 85) / 100 end
local function groundBox(sq)
  local b = {}
  function b:getContentsWeight() return 0 end
  function b:getCapacity() return M.CRUSH_ROOM + 1 end
  function b:AddItem(id) return sq:AddWorldInventoryItem(id, spot(), spot(), 0, true) end
  return b
end
--- eski kayit: bolmede kalmis esyalar calisirken yavas yavas yere iner (saniyede en cok 4)
local function ejectBin(veh, sq)
  local outp = veh:getPartById("TW_Output")
  local box = outp and outp:getItemContainer()
  local items = box and box:getItems()
  if not items then return end
  for _ = 1, min(4, items:size()) do
    local it = items:get(items:size() - 1)
    box:Remove(it)
    if isServer() then sendRemoveItemFromContainer(box, it) end
    sq:AddWorldInventoryItem(it, spot(), spot(), 0, true)
  end
end
--- hunideki molozu dt saniye kir (motor calisirken; tek oyunculu / sunucu). donus: uretilen esya sayisi
function M.crushTick(veh, dt)
  if not veh or M.kind(veh) ~= "crusher" or not CD or not M.crusherPowered(veh) then return 0 end
  local part = veh:getPartById("TW_Crusher")
  if not part then return 0 end
  local sq = beltEnd(veh)
  local jam = not sq or sq:getWorldObjects():size() >= M.CRUSH_PILE
  if not jam then ejectBin(veh, sq) end
  local st = loadOf(part)
  local tot = M.total(st)
  if tot <= 1e-4 then return 0 end
  local md = part:getModData()
  if jam ~= (md.twJam == true) then md.twJam = jam or nil; sync(veh, part) end
  if jam then return 0 end
  local acc = md.twAcc
  if type(acc) ~= "table" then acc = {}; md.twAcc = acc end
  local made = M.crushInto(st, min(tot, CD.rate * dt) / tot, groundBox(sq), acc, true)
  local empty = M.total(st) <= 1e-4
  if empty then st.v, st.r, st.g, st.b = {}, nil, nil, nil end
  if made > 0 or empty then sync(veh, part) end
  return made
end
M.crushTick = TW.guarded(M.crushTick)
--- butun kiricilar (sunucu / tek oyunculu, saniyede bir)
function M.crushAll(dt)
  TW.eachVehicle(function(v) if M.kind(v) == "crusher" then M.crushTick(v, dt) end end)
end

-- ---------- arac betigi lua kancalari (VehicleUtils.callLua genel adla cagirir) ----------
TilterWreckMachines = TilterWreckMachines or {}
--- ekskavator dogarken kepce takili
function TilterWreckMachines.createAttachment(vehicle, part)
  if not part or part:getInventoryItem() then return end
  local it = instanceItem and instanceItem("TilterWreck.ExcBucket")
  if it then part:setInventoryItem(it) end
end
--- alet kutusu: kirici (cogu zaman) ve makas (bazen)
function TilterWreckMachines.createToolbox(vehicle, part)
  local box = part and part:getItemContainer()
  if not box then return end
  -- 31 Eki: uzun bomlu makasla dogar, kepce / kirici kepce takamaz - kutusuna yalniz takabildigi diger uclar
  local sc = vehicle and vehicle:getScript()
  if sc and sc:getName() == "TW_HighReach" then
    if ZombRand(100) < 80 then box:AddItem("TilterWreck.ExcBreaker") end
    if ZombRand(100) < 45 then box:AddItem("TilterWreck.ExcGrapple") end
    return
  end
  if ZombRand(100) < 70 then box:AddItem("TilterWreck.ExcBreaker") end
  if ZombRand(100) < 40 then box:AddItem("TilterWreck.ExcShear") end
  if ZombRand(100) < 35 then box:AddItem("TilterWreck.ExcGrapple") end
  if ZombRand(100) < 25 then box:AddItem("TilterWreck.ExcCrushBucket") end
end
--- uzun bomlu: makasla gelir (kepce takilamaz)
function TilterWreckMachines.createHRAttachment(vehicle, part)
  if not part or part:getInventoryItem() then return end
  local it = instanceItem and instanceItem("TilterWreck.ExcShear")
  if it then part:setInventoryItem(it) end
end
function TilterWreckMachines.initHighReach(vehicle, part)
  if not part then return end
  part:setModelVisible("Upper", true)
  part:setModelVisible("Counter", true)
  part:setModelVisible("Boom", true)
  part:setModelVisible("Stick", true)
end
function TilterWreckMachines.initArm(vehicle, part)
  if not part then return end
  part:setModelVisible("Upper", true)
  part:setModelVisible("Boom", true)
  part:setModelVisible("Stick", true)
end
function TilterWreckMachines.initLoader(vehicle, part)
  if not part then return end
  part:setModelVisible("Arms", true)
  part:setModelVisible("Bucket", true)
end
function TilterWreckMachines.initCrusher(vehicle, part)
  if not part then return end
  part:setModelVisible("Flywheels", true)
end
function TilterWreckMachines.initBed(vehicle, part)
  if not part then return end
  part:setModelVisible("Bed", true)
end

return M
