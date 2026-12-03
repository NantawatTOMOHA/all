-- Collapse (TilterWreck) - YIKIM GULLESI VINCI istemcisi (Base.TW_WreckingCrane, tools/crane.js).
--
-- Gulle bom basindan halatla asili bir sarkactir (3B): yercekimi + halat siniri (gergin halat disa dogru hizi keser,
-- gevsek halat serbest dusus) + hafif sonum. Bom basi aracla hareket eder -> vinc yurur / durursa gulle sallanir.
-- Surucu (Mod Ayarlari > Collapse tuslari, varsayilan oklar / PgUp / PgDn / End):
--   ileri / geri / sol / sag : gulleyi o yone iter (bom savurma; ritimle itince salinim buyur)
--   yukari / asagi           : vinc halati toplar / salar (1.4 m/s; gulle yuksekligi)
--   birak                    : fren acilir, gulle serbest duser (cati / ust kat yikimi); bir yere oturunca fren kapanir
-- Carpma (yalniz surucunun istemcisi; MP'de istek sunucuya):
--   duvar   : gullenin on yuzu kare kenarini gecerse 1/2 m v^2 (duvara dik hiz) -> TW.requestDamage (catlak birikir,
--             dayanim asilinca kirilir). Kirildiysa gulle hiz kaybederek gecer, kirilmadiysa geri seker.
--   zemin   : yukaridan dusen gulle ust kat zeminine / catiya carparsa TW.ballDrop (25 kJ ustu coker)
--   mobilya : gullenin gectigi karede, gulle o kattaki esya yuksekligindeyse parcalanir
--   zombi   : devrilir + hasar; yaya oyuncu sendeler
-- 28 Eki: SAG TUS basiliyken vinc farenin gosterdigi noktaya doner (ust govde + bom, 22 derece / sn) ve uzakliga gore
-- bomu kaldirir / indirir (40 - 78 derece, 8 derece / sn): bom basi hareket ettikce gulle savrulur.
-- Gorsel: arac betigi part TW_Ball modelleri (Upper + Boom + Ball + 14 halat boyu). BaseVehicle.update -> updateTransform parca
-- modelinin betik nesnesindeki offset / rotate vektorunu HER guncellemede okur (javap) -> bu vektorler yerinde yazilir.
-- Not: betik nesnesi ayni turden butun vinclerde ortaktir (ayni anda iki vinc gorunurse ikisi ayni gulle durusunu
-- cizer); fizik vinc basina ayridir.
require "TilterWreck/Crane"
require "TilterWreck/World"
require "TilterWreck/Machines"

local TW = TilterWreck
local CD = TW.CraneData
local floor, abs, sqrt, min, max = math.floor, math.abs, math.sqrt, math.min, math.max

local LH = 2.44949            -- kat yuksekligi (m)
local GRAV = 9.8
local R = CD.ballR
local LMIN = CD.cables[1] + CD.swivel
local LMAX = CD.cables[#CD.cables] + CD.swivel
local WINCH = 1.4             -- halat hizi (m/s)
local PUSH = 4.5              -- surucu itisi (m/s^2)
local PUSH_MAX = 6.5          -- itis bu hizin ustunde etkisiz (gercek gulle 5-8 m/s; tugla ~1, beton ~2 darbe)
local DAMP = 0.10             -- hava / makara sonumu (1/s)
local SUB = 3                 -- tick basina alt adim
local HIT_MS = 350            -- ayni kenara arka arkaya darbe araligi

local C = { states = {}, cranes = {}, scanT = 0, models = nil }

-- trig: Kahlua (Lua 5.1) ile Lua 5.3 test ortami ortak alt kume - yalniz tek argumanli math.atan
local PI = math.pi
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
TW.CraneClient = C
C.LMIN, C.LMAX = LMIN, LMAX     -- 30 Eki: makine paneli (halat cubugu)

-- ---------- tuslar (Mod Ayarlari) ----------
local DEFAULT_KEYS = { fwd = "KEY_UP", back = "KEY_DOWN", left = "KEY_LEFT", right = "KEY_RIGHT", up = "KEY_PRIOR", down = "KEY_NEXT", drop = "KEY_END" }
local KEY_ORDER = { "fwd", "back", "left", "right", "up", "down", "drop" }
local opts = nil
local function defaultKey(k) return Keyboard and Keyboard[DEFAULT_KEYS[k]] or 0 end
if PZAPI and PZAPI.ModOptions and PZAPI.ModOptions.create then
  opts = PZAPI.ModOptions:create("TilterWreck", getText("UI_TW_ModOptions"))
  -- 9 Kas (Workshop "microstutters"): yikim efekti miktari - istemci basina (FPS). Kapali / az: dusen parcalarin
  -- yerine hacim dogrudan yigina gider (TilterWreck_Client.lua V.fxShare)
  opts:addTitle(getText("UI_TW_FxTitle"))
  local fx = opts:addComboBox("fx_level", getText("UI_TW_FxLevel"), getText("UI_TW_FxLevel_tooltip"))
  fx:addItem(getText("UI_TW_Fx_Full"), true)
  fx:addItem(getText("UI_TW_Fx_Reduced"), false)
  fx:addItem(getText("UI_TW_Fx_Minimal"), false)
  fx:addItem(getText("UI_TW_Fx_Off"), false)
  -- 13 Kas (Workshop SpikesXX1 / Ziggylata / Layaya003): levyeyle dovuserken duvar boyamasi ve bina yazisi kapatilabilir
  opts:addTitle(getText("UI_TW_LookTitle"))
  opts:addTickBox("show_walls", getText("UI_TW_ShowWalls"), true, getText("UI_TW_ShowWalls_tooltip"))
  opts:addTickBox("show_notes", getText("UI_TW_ShowNotes"), true, getText("UI_TW_ShowNotes_tooltip"))
  opts:addKeyBind("overlay_key", getText("UI_TW_OverlayKey"), 0, getText("UI_TW_OverlayKey_tooltip"))
  opts:addTitle(getText("UI_TW_CraneTitle"))
  for _, k in ipairs(KEY_ORDER) do opts:addKeyBind("crane_" .. k, getText("UI_TW_Crane_" .. k), defaultKey(k)) end
end
--- raw: susturmayi yok say (panel / kilavuz tus adi). 31 Eki: panelde tus atanirken basilan tus makineyi oynatmasin
--- (TW.keyMute - TilterWreck_ExcPanel.lua)
local function key(k, raw)
  if not raw and (TW.keyMute or 0) > getTimestampMs() then return 0 end
  local o = opts and opts:getOption("crane_" .. k)
  local v = o and o:getValue()
  if v and v > 0 then return v end
  return defaultKey(k)
end
C.key = key
C.opts = opts

-- ---------- gorunum (13 Kas) ----------
local function optOn(id)
  local o = opts and opts:getOption(id)
  if not o then return true end
  return o:getValue() ~= false
end
--- el aleti (levye / salumo) elde: yakindaki duvarlar tasiyici / bolme diye boyansin mi
function TW.showWallColors() return optOn("show_walls") end
--- bina durumu (kirik duvar, kararsizlik) ve yikim sahasi molozu yazilari
function TW.showStatusText() return optOn("show_notes") end
--- kisayol: ikisini birlikte ac / kapat (ayar kaydedilir). donus: yeni durum
function TW.toggleOverlay()
  local on = not (TW.showWallColors() or TW.showStatusText())
  for _, id in ipairs({ "show_walls", "show_notes" }) do
    local o = opts and opts:getOption(id)
    if o then o:setValue(on) end
  end
  if PZAPI and PZAPI.ModOptions and PZAPI.ModOptions.save then pcall(function() PZAPI.ModOptions:save() end) end
  return on
end
function TW.overlayKey()
  local o = opts and opts:getOption("overlay_key")
  local v = o and o:getValue()
  return (v and v > 0) and v or 0
end

-- ---------- arac cercevesi ----------
local vec = nil
local function wpos(veh, x, y, z)
  vec = vec or Vector3f.new()
  veh:getWorldPos(x, y, z, vec)
  return vec:x(), vec:y()
end

--- aracin yatay cercevesi: orijin, ileri, sol (birim), taban yuksekligi (m)
local function frame(veh)
  return TW.Machines.frame(veh, CD.ground)
end
C.frame = frame

--- bom basi (dunya x, y, yukseklik m); st: donus / bom acisi (yoksa dinlenme pozu)
local function anchor(fr, st)
  local t = TW.craneTip(st and st.yaw or 0, st and st.luff or CD.boomDeg * PI / 180)
  return fr.ox + fr.lx * t[1] + fr.fx * t[3], fr.oy + fr.ly * t[1] + fr.fy * t[3], fr.h + t[2]
end
C.anchor = anchor

local function newState(veh, fr)
  local st = { yaw = 0, luff = CD.boomDeg * PI / 180, vx = 0, vy = 0, vh = 0, L = TW.CRANE_REST_L, free = false, hits = {}, furn = {}, zed = {}, cable = nil }
  local ax, ay, ah = anchor(fr, st)
  st.x, st.y, st.h = ax, ay, ah - st.L
  return st
end

-- ---------- dunya sorgulari ----------
local function solidAt(x, y, k)
  if k <= 0 then return true, false end
  local sq = getCell():getGridSquare(floor(x), floor(y), k)
  if not sq then return false, false end
  if TW.findFloor(sq) then return true, false end
  if #TW.roofsOn(sq) > 0 then return true, true end
  return false, false
end

-- ---------- carpmalar (yalniz surucu) ----------
local function hitWalls(st, px, py, now, out)
  local hx, hy = st.x - px, st.y - py
  local hl = sqrt(hx * hx + hy * hy)
  if hl < 1e-5 then return end
  local ux, uy = hx / hl, hy / hl
  local lead = R * 0.85
  local list = {}
  TW.Vehicle.crossings(px + ux * lead, py + uy * lead, st.x + ux * lead, st.y + uy * lead, list)
  local cl = floor(st.h / LH)
  local iv = st.h - cl * LH
  if iv < 0.05 then return end
  local cell = getCell()
  table.sort(list, function(a, b) return a[5] < b[5] end)
  for _, c in ipairs(list) do
    local sq = cell:getGridSquare(c[1], c[2], cl)
    local wall = sq and TW.findWall(sq, c[3])
    if wall then
      local k = c[1] .. "," .. c[2] .. "," .. cl .. c[3]
      local vn = c[3] == "W" and st.vx or st.vy
      local e = 0.5 * TW.BALL_KG * vn * vn
      local broke = false
      if (st.hits[k] or 0) < now and e > 1500 then
        st.hits[k] = now + HIT_MS
        local vel = { st.vx, st.vh, -st.vy }
        TW.requestDamage(sq, c[3], e, c[4], min(2.2, max(0.2, iv)), vel)
        getSoundManager():PlayWorldSound("HitObjectWithSledgehammer", sq, 0, 30, 1.2, false)
        addSound(nil, c[1], c[2], cl, 40, 60)
        broke = not isClient() and TW.findWall(sq, c[3]) == nil
        out.hits = out.hits + 1
        if broke then out.broke = out.broke + 1 end
      end
      if broke then
        -- kirildi: gulle enerjisinin bir kismini birakip gecer
        if c[3] == "W" then st.vx = st.vx * 0.55 else st.vy = st.vy * 0.55 end
      else
        -- kirilmadi (ya da hafif dokunus): duvardan geri seker, yatayda onceki yerine
        if c[3] == "W" then st.vx = -st.vx * 0.3 else st.vy = -st.vy * 0.3 end
        st.x, st.y = px, py
        return
      end
    end
  end
end

local function hitFurniture(st, now, out)
  local sp2 = st.vx * st.vx + st.vy * st.vy + st.vh * st.vh
  if sp2 < 4 then return end
  local cl = floor((st.h - R) / LH + 0.02)
  if st.h - R - cl * LH > 1.3 then return end
  local tx, ty = floor(st.x), floor(st.y)
  local sq = getCell():getGridSquare(tx, ty, cl)
  if not sq then return end
  local k = tx .. "," .. ty .. "," .. cl
  if (st.furn[k] or 0) > now then return end
  st.furn[k] = now + 600
  local e = 0.5 * TW.BALL_KG * sp2
  for _, f in ipairs(TW.findFurniture(sq)) do
    local hp = (TW.Fracture.FURN_HP[f.info.mat] or 4000)
    if e * TW.sandbox("Fragility", 1.0) >= hp then
      TW.requestFurniture(sq, f.obj, f.name, { st.vx * 0.6, 0, -st.vy * 0.6 })
      out.furn = out.furn + 1
    end
  end
end

local function hitCharacters(st, now, driver)
  local sp2 = st.vx * st.vx + st.vy * st.vy + st.vh * st.vh
  if sp2 < 4 then return end
  local cl = floor((st.h - R) / LH + 0.02)
  local cell = getCell()
  local mp = isClient()
  for dx = -1, 1 do
    for dy = -1, 1 do
      local sq = cell:getGridSquare(floor(st.x) + dx, floor(st.y) + dy, cl)
      local mov = sq and sq:getMovingObjects()
      if mov then
        for i = 0, mov:size() - 1 do
          local c = mov:get(i)
          if c ~= driver and (st.zed[c] or 0) < now then
            local ddx, ddy = c:getX() - st.x, c:getY() - st.y
            local h = st.h - c:getZ() * LH
            if ddx * ddx + ddy * ddy < (R + 0.35) ^ 2 and h > -R and h < 1.9 + R then
              st.zed[c] = now + 800
              if not mp and instanceof(c, "IsoZombie") then
                c:setHealth(c:getHealth() - sqrt(sp2) * 0.25)
                c:knockDown(false)
              elseif instanceof(c, "IsoPlayer") and c:isLocalPlayer() and not c:getVehicle() then
                c:setBumpType("stagger")
                c:setVariable("BumpDone", false)
                c:setVariable("BumpFall", true)
                c:setVariable("BumpFallType", "pushedFront")
                local body = c:getBodyDamage()
                local bp = body and body:getBodyPart(BodyPartType.Torso_Upper)
                if bp then bp:AddDamage(min(40, sp2 * 1.5)) end
              end
            end
          end
        end
      end
    end
  end
end

--- yukaridan dusen gulle: kat tabanini (cati: +0.6 m) gecti mi -> carpma; donus: indi mi
local function hitFloors(st, ph, out)
  if st.vh >= 0 then return false end
  local pb, nb = ph - R, st.h - R
  local k0 = floor(pb / LH)
  for k = k0, max(0, floor(nb / LH)), -1 do
    local solid, roof = solidAt(st.x, st.y, k)
    local surf = k * LH + (roof and 0.6 or 0)
    if solid and pb >= surf - 0.01 and nb < surf then
      local e = 0.5 * TW.BALL_KG * st.vh * st.vh
      local n = 0
      if k >= 1 and e >= TW.BALL_DROP_J then
        if isClient() then
          sendClientCommand(getPlayer(), "TilterWreck", "drop", { x = floor(st.x), y = floor(st.y), z = k, energy = e })
          n = 1
        else
          n = TW.ballDrop(floor(st.x), floor(st.y), k, e)
        end
        out.drops = out.drops + 1
      end
      if n > 0 then
        st.vh = st.vh * 0.55          -- zemin coktu: dusmeye devam
      else
        st.h = surf + R
        local land = st.vh
        st.vh = -st.vh * 0.15
        st.vx, st.vy = st.vx * 0.7, st.vy * 0.7
        if land < -3 then getSoundManager():PlayWorldSound("HitObjectWithSledgehammer", getCell():getGridSquare(floor(st.x), floor(st.y), k) or getPlayer():getCurrentSquare(), 0, 30, 1.0, false) end
        return true
      end
    end
  end
  return false
end

-- ---------- adim ----------
--- in: surucu girdisi (nil = edilgen); carp: carpma denetimi (surucu). donus: istatistik
function C.step(st, fr, dt, inp, carp, now, driver)
  local out = { hits = 0, broke = 0, furn = 0, drops = 0 }
  local ax, ay, ah = anchor(fr, st)
  local h = dt / SUB
  for _ = 1, SUB do
    -- surucu: itme (yatay) + vinc
    local accx, accy = 0, 0
    if inp then
      -- itis yonundeki hiz PUSH_MAX ustundeyse o yone itis yok (sinirsiz pompalama olmasin)
      -- ve gulle o yone ~37 dereceden fazla acilmissa da (bom savurmanin siniri)
      local function push(ux, uy)
        local off = (st.x - ax) * ux + (st.y - ay) * uy
        if st.vx * ux + st.vy * uy < PUSH_MAX and off < 0.6 * st.L then accx, accy = accx + ux * PUSH, accy + uy * PUSH end
      end
      if inp.fwd then push(fr.fx, fr.fy) end
      if inp.back then push(-fr.fx, -fr.fy) end
      if inp.left then push(fr.lx, fr.ly) end
      if inp.right then push(-fr.lx, -fr.ly) end
      if inp.up then st.L = max(LMIN, st.L - WINCH * h); st.free = false end
      if inp.down then st.L = min(LMAX, st.L + WINCH * h) end
    end
    st.vx = st.vx + accx * h
    st.vy = st.vy + accy * h
    st.vh = st.vh - GRAV * h
    local k = 1 - DAMP * h
    st.vx, st.vy, st.vh = st.vx * k, st.vy * k, st.vh * k
    local px, py, ph = st.x, st.y, st.h
    st.x, st.y, st.h = st.x + st.vx * h, st.y + st.vy * h, st.h + st.vh * h
    -- halat
    local dx, dy, dh = st.x - ax, st.y - ay, st.h - ah
    local d = sqrt(dx * dx + dy * dy + dh * dh)
    if st.free then
      if d >= LMAX then st.free = false; st.L = LMAX else st.L = max(st.L, d) end
    end
    if d > st.L and d > 1e-4 then
      local nx, ny, nh = dx / d, dy / d, dh / d
      st.x, st.y, st.h = ax + nx * st.L, ay + ny * st.L, ah + nh * st.L
      local vr = st.vx * nx + st.vy * ny + st.vh * nh
      if vr > 0 then st.vx, st.vy, st.vh = st.vx - vr * nx, st.vy - vr * ny, st.vh - vr * nh end
    end
    -- zemin / kat / cati
    if carp then
      if hitFloors(st, ph, out) and st.free then st.free = false; st.L = sqrt((st.x - ax) ^ 2 + (st.y - ay) ^ 2 + (st.h - ah) ^ 2) end
      hitWalls(st, px, py, now, out)
    else
      local gnd = fr.h + CD.ground + R
      if st.h < gnd then st.h = gnd; if st.vh < 0 then st.vh = -st.vh * 0.15 end end
    end
  end
  if carp then
    hitFurniture(st, now, out)
    hitCharacters(st, now, driver)
  end
  return out
end

-- ---------- gorsel: parca modellerinin betik vektorleri ----------
local function models(veh)
  if C.models then return C.models end
  local part = veh:getScript():getPartById("TW_Ball")
  if not part then return nil end
  local m = { ball = part:getModelById("Ball"), upper = part:getModelById("Upper"), boom = part:getModelById("Boom"), cables = {} }
  for _, c in ipairs(CD.cables) do
    local id = "Cable" .. floor(c * 10 + 0.5)
    m.cables[id] = part:getModelById(id)
  end
  if not m.ball then return nil end
  C.models = m
  return m
end

function C.render(veh, st, fr)
  local m = models(veh)
  if not m then return end
  local part = veh:getPartById("TW_Ball")
  if not part then return end
  local F = CD.F
  local yaw, luff = st.yaw or 0, st.luff or CD.boomDeg * PI / 180
  local MM = TW.Machines
  if m.upper then
    m.upper:getOffset():set(CD.slew[1] / F, CD.slew[2] / F, CD.slew[3] / F)
    m.upper:getRotate():set(0, yaw * 180 / PI, 0)
  end
  if m.boom then
    local c, s = math.cos(yaw), math.sin(yaw)
    local fx, fz = CD.foot[1] - CD.slew[1], CD.foot[3] - CD.slew[3]
    m.boom:getOffset():set((CD.slew[1] + c * fx + s * fz) / F, CD.foot[2] / F, (CD.slew[3] - s * fx + c * fz) / F)
    local a, b, cc = MM.euler(MM.yawPitch(yaw, luff))
    m.boom:getRotate():set(a, b, cc)
  end
  -- dunya -> fizik yerel (dunya birimi)
  local rx, ry = st.x - fr.ox, st.y - fr.oy
  local lx, lz = rx * fr.lx + ry * fr.ly, rx * fr.fx + ry * fr.fy
  local ly = st.h - fr.h
  m.ball:getOffset():set(lx / F, ly / F, lz / F)
  -- halat: bom basindan gulleye (kanca payi kadar kisa); mesh uzayi = fizik yerelin X aynasi
  local t = TW.craneTip(yaw, luff)
  local dx, dy, dz = lx - t[1], ly - t[2], lz - t[3]
  local d = sqrt(dx * dx + dy * dy + dz * dz)
  if d < 1e-4 then return end
  local mx, my, mz = -dx / d, dy / d, dz / d
  local c = asin(mx)
  local a = atan2(-mz, -my)
  local ra, rc = a * 180 / PI, c * 180 / PI
  local id = TW.cableId(d - CD.swivel)
  if st.cable ~= id then
    if st.cable then part:setModelVisible(st.cable, false) else
      for cid in pairs(m.cables) do if cid ~= id then part:setModelVisible(cid, false) end end
      part:setModelVisible("Ball", true)
    end
    part:setModelVisible(id, true)
    st.cable = id
  end
  local cm = m.cables[id]
  -- VehicleScript.Loaded betikteki offset'i modelScale ile carpar (javap); gulle gibi her karede yaz
  if cm then
    cm:getOffset():set(t[1] / F, t[2] / F, t[3] / F)
    cm:getRotate():set(ra, 0, -rc)
  end
  m.ball:getRotate():set(ra, 0, -rc)
end

-- ---------- tick ----------
local function input()
  return { fwd = isKeyDown(key("fwd")), back = isKeyDown(key("back")), left = isKeyDown(key("left")), right = isKeyDown(key("right")),
    up = isKeyDown(key("up")), down = isKeyDown(key("down")) }
end

local function help(pl)
  local kn = function(k) return Keyboard.getKeyName(key(k, true)) or "?" end
  pl:setHaloNote(getText("IGUI_TW_CraneSwing") .. " " .. kn("fwd") .. "/" .. kn("back") .. "/" .. kn("left") .. "/" .. kn("right") .. "  " ..
    getText("IGUI_TW_CraneWinch") .. " " .. kn("up") .. "/" .. kn("down") .. "  " .. getText("IGUI_TW_CraneDrop") .. " " .. kn("drop") .. "  " .. getText("IGUI_TW_CraneSlew"),
    255, 220, 120, 600)
end

-- sag tus: vinc fareye doner, uzakliga gore bomu kaldirir / indirir
C.SLEW = 22 * PI / 180
C.LUFF = 8 * PI / 180
function C.slewTarget(st, fr, wx, wy)
  local MM = TW.Machines
  local p = MM.toLocal(fr, wx, wy, fr.h)
  local px, pz = p[1] - CD.slew[1], p[3] - CD.slew[3]
  local reach = sqrt(px * px + pz * pz)
  if reach < 0.5 then return nil end
  local yaw = atan2(px, pz)
  local r = (reach - (CD.foot[3] - CD.slew[3])) / CD.boomLen
  local lo, hi = math.cos(CD.luffMax * PI / 180), math.cos(CD.luffMin * PI / 180)
  if r < lo then r = lo elseif r > hi then r = hi end
  return yaw, PI / 2 - asin(r)
end
function C.slew(pl, st, fr, dt)
  local MC = TW.MachineClient
  if not isMouseButtonDown(1) or (MC and MC.overUI and MC.overUI()) then return end
  local pn = pl:getPlayerNum()
  local wx = screenToIsoX(pn, getMouseX(), getMouseY(), fr.z)
  local wy = screenToIsoY(pn, getMouseX(), getMouseY(), fr.z)
  local yaw, luff = C.slewTarget(st, fr, wx, wy)
  if not yaw then return end
  local d = yaw - st.yaw
  while d > PI do d = d - 2 * PI end
  while d < -PI do d = d + 2 * PI end
  local ry, rl = C.SLEW * dt, C.LUFF * dt
  st.yaw = st.yaw + (d > ry and ry or (d < -ry and -ry or d))
  if st.yaw > PI then st.yaw = st.yaw - 2 * PI elseif st.yaw < -PI then st.yaw = st.yaw + 2 * PI end
  local dl = luff - st.luff
  st.luff = st.luff + (dl > rl and rl or (dl < -rl and -rl or dl))
end

local lastMs = nil
local dropWas = false
function C.tick()
  local now = getTimestampMs()
  local dt = lastMs and (now - lastMs) / 1000 or 0
  lastMs = now
  if dt <= 0 or isGamePaused() then return end
  if dt > 0.05 then dt = 0.05 end
  local pl = getPlayer()
  if not pl then return end
  -- yakindaki vincler (saniyede bir)
  if now >= C.scanT then
    C.scanT = now + 1000
    local list = {}
    TW.eachVehicle(function(v)
      if TW.isCrane(v) and abs(v:getX() - pl:getX()) < 50 and abs(v:getY() - pl:getY()) < 50 then list[#list + 1] = v end
    end)
    C.cranes = list
  end
  local mine = pl:getVehicle()
  if mine and (not TW.isCrane(mine) or mine:getDriver() ~= pl) then mine = nil end
  if mine and C.driving ~= mine then help(pl) end
  C.driving = mine
  for _, veh in ipairs(C.cranes) do
    local fr = frame(veh)
    if fr then
      local id = veh:getId()
      local st = C.states[id]
      if not st then st = newState(veh, fr); C.states[id] = st end
      if now > (st.clearT or 0) then st.hits, st.furn, st.zed, st.clearT = {}, {}, {}, now + 30000 end
      local inp = nil
      if veh == mine and not TW.Machines.hydraulics(veh) then
        -- 28 Eki: motor kapali - vinc donmez, halat / itis yok (gulle yine sallanir)
        local kd = isMouseButtonDown(1) or isKeyDown(key("drop"))
        for _, k in ipairs({ "fwd", "back", "left", "right" }) do if isKeyDown(key(k)) then kd = true end end
        if kd and TW.MachineClient and TW.MachineClient.hydNote then TW.MachineClient.hydNote(pl, now) end
      elseif veh == mine then
        C.slew(pl, st, fr, dt)
        inp = input()
        local dp = isKeyDown(key("drop"))
        if dp and not dropWas then st.free = true end
        dropWas = dp
      end
      local r = C.step(st, fr, dt, inp, veh == mine, now, pl)
      if r.hits > 0 or r.drops > 0 then
        TW.log("gulle: " .. r.hits .. " darbe (" .. r.broke .. " kirildi), " .. r.drops .. " dusus, " .. r.furn .. " mobilya; hiz " ..
          string.format("%.1f", sqrt(st.vx * st.vx + st.vy * st.vy + st.vh * st.vh)) .. " m/s, halat " .. string.format("%.1f", st.L) .. " m")
      end
      C.render(veh, st, fr)
    end
  end
end

local fuse = 0
Events.OnTick.Add(function()
  if fuse >= 3 then return end
  local ok, err = pcall(C.tick)
  if ok then fuse = 0 return end
  fuse = fuse + 1
  print("[Collapse] crane error (" .. fuse .. "): " .. tostring(err))
end)

return C
