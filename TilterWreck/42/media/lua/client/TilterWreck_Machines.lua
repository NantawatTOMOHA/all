-- Collapse (TilterWreck) - IS MAKINELERI istemcisi (28 Eki): ekskavator kontrolu + gorseli, damperli kamyon kasasi,
-- buldozer bicagi istekleri. Paylasilan kisim TilterWreck/Machines.lua.
--
-- EKSKAVATOR (surucu):
--   sag tus basili  : uc (kirici / kepce / makas) farenin gosterdigi noktaya gider - ust govde doner, bom / kol uzanir
--                     (hidrolik hizlariyla, ani degil). 29 Eki: imlecin altinda ust kat duvari / dosemesi varsa uc o kata
--                     kalkar (MC.pickLevel); yoksa fare zemin katinin duzleminde okunur.
--   tekerlek (sag tus basiliyken) / PgUp / PgDn : ucu elle yukseltir / alcaltir (sag tus birakilana kadar otomatik kat
--                     secimi durur)
--   sol tus         : is dongusu (1.5 - 1.8 sn): kirici duvari / zemini doger, makas keser (metal + donati verir),
--                     kepce molozu alir; doluyken kamyon kasasina ya da yere bosaltir; kiskac (28 Eki) molozdan
--                     yalniz metal + ahsabi alir, ahsap / alci duvari soker
--   Hedef (duvar / zemin / moloz / kasa) vurgulanir, adi ekranda yazar.
-- KAMYON (surucu): bosalt tusu (varsayilan End) kasayi kaldirir, moloz arkaya dokulur.
-- BULDOZER (surucu): ilerlerken bicak molozu toplar / iter (sunucu M.dozerBlade).
-- MOBIL KIRICI: huni kamyon kasasi gibi hedeflenir; motor calisirken volanlar doner (kirma sunucuda M.crushAll),
--   surucuye huni / cikis durumu yazilir.
-- Gorsel: parca modellerinin betik vektorleri arac turu basina ORTAKTIR (crane.js notu) -> poz yalniz surulen (yoksa en
-- yakin) makineye gore yazilir; uc / yuk gorunurlugu arac basina.
require "TilterWreck/Machines"
require "TilterWreck/TruckData"
require "TilterWreck/LoaderData"
require "TilterWreck/CrusherData"
require "TilterWreck/SkipData"

local TW = TilterWreck
local M = TW.Machines
local XD = TW.ExcavatorData
local TD = TW.TruckData
local LD = TW.LoaderData
local CD = TW.CrusherData
local KD = TW.SkipData
local floor, abs, sqrt, min, max = math.floor, math.abs, math.sqrt, math.min, math.max
local PI = math.pi
local RAD = PI / 180
local LH = 2.44949

local MC = { st = {}, near = {}, scanT = 0, wheel = 0, lit = nil, litKey = nil, models = {} }
TW.MachineClient = MC

-- hidrolik hizlari (rad / sn, m / sn)
MC.SPEED = { yaw = 55 * RAD, boom = 40 * RAD, stick = 55 * RAD, height = 1.4 }

local function key(k)
  local C = TW.CraneClient
  if C and C.key then return C.key(k, true) end
  return Keyboard and Keyboard[({ up = "KEY_PRIOR", down = "KEY_NEXT", drop = "KEY_END" })[k]] or 0
end

local function overUI()
  local uis = UIManager and UIManager.getUI and UIManager.getUI()
  if not uis then return false end
  for i = 0, uis:size() - 1 do
    local ui = uis:get(i)
    if ui and ui:isMouseOver() then return true end
  end
  return false
end
MC.overUI = overUI

Events.OnMouseWheel.Add(function(del)
  if MC.aiming then MC.wheel = MC.wheel + (tonumber(del) or 0) end
end)

local function approach(cur, want, rate)
  local d = want - cur
  if d > rate then return cur + rate elseif d < -rate then return cur - rate end
  return want
end
local function wrap(a)
  while a > PI do a = a - 2 * PI end
  while a < -PI do a = a + 2 * PI end
  return a
end

local function state(veh)
  local id = veh:getId()
  local st = MC.st[id]
  if not st then
    st = { pose = { yaw = M.REST.yaw, boom = M.REST.boom, stick = M.REST.stick, curl = 0 }, aim = nil, work = nil, tilt = 0, dump = nil }
    MC.st[id] = st
  end
  return st
end
MC.state = state

-- ---------- hedef vurgusu ----------
local function unlight()
  if MC.lit then
    for _, o in ipairs(MC.lit) do pcall(function() o:setHighlighted(false) end) end
  end
  MC.lit = nil
end
local function light(tgt)
  local objs = {}
  if tgt and tgt.sq then
    if tgt.kind == "wall" then
      local w = TW.findWall(tgt.sq, tgt.side)
      if w then objs[1] = w end
    elseif tgt.kind == "rubble" then
      -- 28 Eki: makine bir hamlede cevredeki yiginlari da alir - hepsi isaretlenir
      for _, s in ipairs(tgt.sqs or { tgt.sq }) do
        local r = TW.Rubble.find(s)
        if r then objs[#objs + 1] = r end
      end
    else
      local f = TW.findFloor(tgt.sq)
      if f then objs[1] = f end
    end
  end
  local k = tgt and (tgt.kind .. (tgt.sq and (tgt.sq:getX() .. "," .. tgt.sq:getY() .. "," .. tgt.sq:getZ()) or "") .. (tgt.side or "")) or nil
  if k == MC.litKey then return false end
  unlight()
  MC.litKey = k
  for _, o in ipairs(objs) do
    if tgt.kind == "rubble" or tgt.kind == "ground" then o:setHighlightColor(0.3, 0.8, 1.0, 0.7)
    elseif tgt.kind == "wall" then o:setHighlightColor(1.0, 0.45, 0.15, 0.7)
    else o:setHighlightColor(1.0, 0.85, 0.2, 0.7) end
    o:setHighlighted(true, false)
  end
  MC.lit = objs
  return true
end

local function targetLabel(tgt, veh)
  if not tgt then return getText("IGUI_TW_ExcNoTarget") end
  if tgt.kind == "wall" then
    local _, info = TW.findWall(tgt.sq, tgt.side)
    return getText("IGUI_TW_ExcWall") .. (info and info.mat and (" (" .. getText("IGUI_TW_Mat_" .. info.mat) .. ")") or "")
  end
  if tgt.kind == "rubble" and tgt.bodies then return getText("IGUI_TW_Exc_bodies") end
  if tgt.kind == "rubble" and tgt.sort then return getText("IGUI_TW_Exc_sort") end
  if tgt.kind == "rubble" and tgt.crush then
    local tb = veh and veh:getPartById("TW_Toolbox")
    local box = tb and tb:getItemContainer()
    if box and box:getContentsWeight() > box:getCapacity() - M.CRUSH_ROOM then return getText("IGUI_TW_ExcBoxFull") end
    return getText("IGUI_TW_Exc_crush")
  end
  if tgt.kind == "ground" and veh and M.excTool(veh) == "grapple" then return getText("IGUI_TW_Exc_drop") end
  if tgt.kind == "truck" then
    local part, cap = M.receiver(tgt.truck)
    local st = M.loadOf(part)
    local tk = M.kind(tgt.truck)
    local lbl = tk == "crusher" and "IGUI_TW_ExcHopper" or (tk == "skip" and "IGUI_TW_ExcSkip") or "IGUI_TW_ExcTruck"
    return getText(lbl) .. " " .. string.format("%.1f", M.total(st)) .. " / " .. cap
  end
  return getText("IGUI_TW_Exc_" .. tgt.kind)
end

-- ---------- ekskavator ----------
local function help(pl, kind)
  local kn = function(k) return Keyboard.getKeyName(key(k)) or "?" end
  if kind == "excavator" then
    local ek = function(k) return Keyboard.getKeyName(MC.excKey(k, true)) or "?" end
    pl:setHaloNote(getText("IGUI_TW_ExcHelp") .. "  " .. ek("up") .. "/" .. ek("down") .. ". " .. getText("IGUI_TW_ExcPanelHint") .. " " .. (Keyboard.getKeyName(MC.panelKey and MC.panelKey() or 0) or "?"), 255, 220, 120, 700)
  elseif kind == "truck" then
    pl:setHaloNote(getText("IGUI_TW_TruckHelp") .. " " .. (Keyboard.getKeyName(MC.mkey("trk_dump", true)) or "?"), 255, 220, 120, 500)
  elseif kind == "dozer" then
    pl:setHaloNote(getText("IGUI_TW_DozerHelp"), 255, 220, 120, 500)
  elseif kind == "loader" then
    pl:setHaloNote(getText("IGUI_TW_LoaderHelp") .. " " .. (Keyboard.getKeyName(MC.mkey("ldr_up", true)) or "?") .. "/" .. (Keyboard.getKeyName(MC.mkey("ldr_down", true)) or "?"), 255, 220, 120, 600)
  elseif kind == "crusher" then
    pl:setHaloNote(getText("IGUI_TW_CrusherHelp"), 255, 220, 120, 600)
  end
end

--- 28 Eki: motor kapali -> hidrolik yok (uc saniyede bir uyari)
local function hydNote(pl, now)
  if (MC.hydT or 0) > now then return end
  MC.hydT = now + 3000
  pl:setHaloNote(getText("IGUI_TW_HydraulicsOff"), 255, 140, 90, 300)
end
MC.hydNote = hydNote

local function sendWork(veh, tool, tgt)
  if not tgt then return end
  if isClient() then
    local a = { vid = veh:getId(), kind = tgt.kind, side = tgt.side }
    if tgt.sq then a.x, a.y, a.z = tgt.sq:getX(), tgt.sq:getY(), tgt.sq:getZ()
    else a.x, a.y, a.z = floor(tgt.truck:getX()), floor(tgt.truck:getY()), 0; a.truck = tgt.truck:getId() end
    sendClientCommand(getPlayer(), "TilterWreck", "exc", a)
  else
    local r = M.excWork(veh, tool, tgt)
    if r and TW.log then TW.log("ekskavator: " .. r) end
  end
end

--- is bitince hedefte toz (malzemenin renginde; yalniz gorsel)
local function dustAt(x, y, h, tgt, n)
  local V = TW.Visual
  if not V or not V.dust or not x then return end
  local mat = "plaster"
  if tgt and tgt.kind == "wall" then local _, info = TW.findWall(tgt.sq, tgt.side); mat = info and info.mat or mat
  elseif tgt and tgt.sq then local _, info = TW.findFloor(tgt.sq); mat = info and info.mat or "concrete" end
  pcall(V.dust, x, y, h, mat, n or 3, 0.35)
end
MC.dustAt = dustAt

local function loaded(veh)
  local arm = veh:getPartById("TW_Arm")
  return arm ~= nil and M.total(M.loadOf(arm)) > 0.05
end

--- 29 Eki: izometrikte ust kat duvarini gostermek zemin duzleminde daha uzak bir noktaya duser - kol yukari kalkmiyor,
--- ileri uzaniyordu. Sag tus basiliyken imlecin altindaki yapi (duvar / doseme) yukaridan asagi aranir, ilk bulunan kat secilir.
local function structureAt(cell, x, y, z)
  local sq = cell:getGridSquare(x, y, z)
  if sq and (TW.findWall(sq, "N") or TW.findWall(sq, "W")) then return "wall" end
  -- duvarlar karenin K / B kenarinda: imlecin dokundugu duvar dogudaki / guneydeki kareye ait olabilir
  local e = cell:getGridSquare(x + 1, y, z)
  if e and TW.findWall(e, "W") then return "wall" end
  local s = cell:getGridSquare(x, y + 1, z)
  if s and TW.findWall(s, "N") then return "wall" end
  if sq and TW.findFloor(sq) then return "floor" end
  return nil
end
--- imlecin altindaki en ust yapi kati (makinenin katinin ustunde, uzanabildigi yukseklige kadar): x, y, uc yuksekligi
local function pickLevel(pl, fr, D)
  local pn = pl:getPlayerNum()
  local mx, my = getMouseX(), getMouseY()
  local top = min(fr.z + 7, floor((fr.h + D.foot[2] + D.boomLen + D.stickLen) / LH))
  local cell = getCell()
  for z = top, fr.z + 1, -1 do
    local ix, iy = screenToIsoX(pn, mx, my, z), screenToIsoY(pn, mx, my, z)
    local hit = structureAt(cell, floor(ix), floor(iy), z)
    if hit then return ix, iy, z * LH + (hit == "wall" and 1.1 or 0.35) end
  end
  return nil
end
MC.pickLevel = pickLevel

-- ---------- kol: tuslar, tasima konumu, carpisma (30 Eki) ----------
-- Kullanici: "excavatorun ucu yerin dibine ya da binalarin icine giriyor, ya da diger makinelerin uzanti kollari.
-- Hareket halindeyken en son sag tiklanmis yere bakacak sekilde kaliyor... arac hareket ederken uzun kolun sabit
-- haline gecmesi cok mantikli. Kontrol unitesi koysak, tus atamalarini kullanici belirlese". Tuslar Mod Ayarlari'nda
-- (Collapse > Excavator) ve surucu panelinde (TilterWreck_ExcPanel.lua) degistirilir.
MC.EXC_KEYS = { "fwd", "back", "left", "right", "up", "down", "work", "stow" }
MC.EXC_DEFAULT = { fwd = "KEY_UP", back = "KEY_DOWN", left = "KEY_LEFT", right = "KEY_RIGHT", up = "KEY_PRIOR", down = "KEY_NEXT",
  work = "KEY_DELETE", stow = "KEY_END" }
MC.SPEED.reach = 1.6                  -- tusla uc ileri / geri (m / sn)
-- 30 Eki: yukleyici (lastikli + mini) ve kamyon tuslari da ayri, panelden degisir (eskiden vinc tuslarini paylasiyordu)
MC.MKEYS = { ldr = { "up", "down", "work" }, trk = { "dump" } }
MC.MKEY_DEFAULT = { ldr_up = "KEY_PRIOR", ldr_down = "KEY_NEXT", ldr_work = "KEY_DELETE", trk_dump = "KEY_END" }
MC.STOW = { yaw = 0, boom = 40 * RAD, stick = -90 * RAD }   -- tasima: bom yarim kalkik, kol dik asagi, uc toplu
MC.MOVE_KMH = 1.0
do
  local C = TW.CraneClient
  if C and C.opts then
    C.opts:addTitle(getText("UI_TW_ExcTitle"))
    for _, k in ipairs(MC.EXC_KEYS) do C.opts:addKeyBind("exc_" .. k, getText("UI_TW_Exc_" .. k), Keyboard[MC.EXC_DEFAULT[k]] or 0) end
    C.opts:addTickBox("exc_mouse", getText("UI_TW_ExcMouse"), true)
    C.opts:addTickBox("exc_marker", getText("UI_TW_ExcMarker"), true)
    C.opts:addTitle(getText("UI_TW_LdrTitle"))
    for _, k in ipairs(MC.MKEYS.ldr) do C.opts:addKeyBind("ldr_" .. k, getText("UI_TW_Ldr_" .. k), Keyboard[MC.MKEY_DEFAULT["ldr_" .. k]] or 0) end
    C.opts:addTitle(getText("UI_TW_TrkTitle"))
    C.opts:addKeyBind("trk_dump", getText("UI_TW_Trk_dump"), Keyboard[MC.MKEY_DEFAULT.trk_dump] or 0)
    C.opts:addTickBox("exc_panel", getText("UI_TW_ExcPanelShow"), true)
  end
end
local function opt(id)
  local C = TW.CraneClient
  return C and C.opts and C.opts:getOption(id) or nil
end
MC.opt = opt
-- 31 Eki: is tusu varsayilani K idi - vanilla K = FPS goster (keyBinding.lua DISPLAY_FPS 37). Kayitli K bir kez Delete olur
-- (ModOptions.ini degerleri oyun basinda yuklenir, dosya yuklenirken degil)
function MC.migrateKeys()
  local changed = false
  for _, id in ipairs({ "exc_work", "ldr_work" }) do
    local o = opt(id)
    if o and Keyboard.KEY_K and o:getValue() == Keyboard.KEY_K then o:setValue(Keyboard.KEY_DELETE); changed = true end
  end
  if changed and PZAPI and PZAPI.ModOptions and PZAPI.ModOptions.save then PZAPI.ModOptions:save() end
  return changed
end
Events.OnGameStart.Add(function() pcall(MC.migrateKeys) end)
function MC.excKey(k, raw)
  if not raw and (TW.keyMute or 0) > getTimestampMs() then return 0 end
  local o = opt("exc_" .. k)
  local v = o and o:getValue()
  if v and v > 0 then return v end
  return Keyboard and Keyboard[MC.EXC_DEFAULT[k]] or 0
end
--- yukleyici / kamyon tusu: id "ldr_up" gibi
function MC.mkey(id, raw)
  if not raw and (TW.keyMute or 0) > getTimestampMs() then return 0 end
  local o = opt(id)
  local v = o and o:getValue()
  if v and v > 0 then return v end
  return Keyboard and Keyboard[MC.MKEY_DEFAULT[id]] or 0
end
--- sag tus nisani acik mi (panel / Mod Ayarlari)
function MC.mouseAim()
  local o = opt("exc_mouse")
  if o == nil or o:getValue() == nil then return true end
  return o:getValue() == true
end

-- carpisma: bom, kol ve uc boyunca ~0.7 m'de bir nokta; makinenin zemininin altina inemez, saglam duvar kenarindan /
-- ust kat dosemesinden gecemez, baska bir aracin govdesine giremez. Simdiki poz zaten engelliyse her hareket serbest
-- (kol sikismasin).
MC.others = {}
function MC.scanOthers(pl)
  local list = {}
  TW.eachVehicle(function(v)
    if abs(v:getX() - pl:getX()) < 20 and abs(v:getY() - pl:getY()) < 20 then
      local fr = M.frame(v, -1)
      local sc = v:getScript()
      if fr and sc then
        local e, c = sc:getExtents(), sc:getCenterOfMassOffset()
        local k = M.kind(v)
        local top = (k == "truck" or k == "skip" or k == "crusher") and 1.2 or (k and 2.6 or 1.7)
        list[#list + 1] = { v = v, fr = fr, cx = c:x(), cz = c:z(), hw = e:x() / 2 + 0.1, hl = e:z() / 2 + 0.1, top = fr.z * LH + top }
      end
    end
  end)
  MC.others = list
end
--- 30 Eki: yakindaki diger ekskavatorlerin kollari (ayak - bom basi - kol ucu - uc; dunya x, y, yukseklik). Her tick
--- surulen ekskavator icin bir kez (poz MP'de "pose" ile gelir)
MC.arms = {}
MC.ARM_GAP = 0.6
function MC.otherArms(veh)
  local list = {}
  for _, o in ipairs(MC.others) do
    if o.v ~= veh and M.kind(o.v) == "excavator" then
      local D = M.excData(o.v)
      local fr = M.frame(o.v, D.ground)
      if fr then
        local k = M.excFK(state(o.v).pose, M.excTool(o.v), D)
        local pts = {}
        for _, j in ipairs({ k.foot, k.boomTip, k.stickEnd, k.tip }) do
          local x, y, h = M.toWorld(fr, j)
          pts[#pts + 1] = { x, y, h }
        end
        list[#list + 1] = pts
      end
    end
  end
  MC.arms = list
end
--- p noktasinin a-b dogru parcasina uzakligi (3B)
local function segDist(p, a, b)
  local ux, uy, uz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
  local wx, wy, wz = p[1] - a[1], p[2] - a[2], p[3] - a[3]
  local L2 = ux * ux + uy * uy + uz * uz
  local t = L2 > 1e-9 and M.clamp((wx * ux + wy * uy + wz * uz) / L2, 0, 1) or 0
  local dx, dy, dz = wx - ux * t, wy - uy * t, wz - uz * t
  return sqrt(dx * dx + dy * dy + dz * dz)
end
MC.segDist = segDist
local function wallBetween(cell, a, b)
  local V = TW.Vehicle
  if not V or not V.crossings then return false end
  local out = {}
  V.crossings(a[1], a[2], b[1], b[2], out)
  for _, c in ipairs(out) do
    local h = a[3] + (b[3] - a[3]) * c[5]
    local z = floor((h + 0.05) / LH)
    local s = z >= 0 and cell:getGridSquare(c[1], c[2], z)
    if s and TW.findWall(s, c[3]) then return true end
  end
  return false
end
local function slabBetween(cell, a, b)
  local za, zb = floor((a[3] + 0.05) / LH), floor((b[3] + 0.05) / LH)
  if za == zb then return false end
  local s = cell:getGridSquare(floor((a[1] + b[1]) / 2), floor((a[2] + b[2]) / 2), max(za, zb))
  return s ~= nil and TW.findFloor(s) ~= nil
end
--- poz serbest mi: true | false, neden
function MC.armClear(veh, fr, pose, tool, D)
  local k = M.excFK(pose, tool, D)
  local cell = getCell()
  local g = fr.h + D.ground
  local joints = { k.foot, k.boomTip, k.stickEnd, k.tip }
  local x0, y0, h0 = M.toWorld(fr, k.foot)
  local prev = { x0, y0, h0 }
  for j = 2, 4 do
    local a, b = joints[j - 1], joints[j]
    local dx, dy, dz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
    local n = max(2, math.ceil(sqrt(dx * dx + dy * dy + dz * dz) / 0.7))
    for i = 1, n do
      local t = i / n
      local x, y, h = M.toWorld(fr, { a[1] + dx * t, a[2] + dy * t, a[3] + dz * t })
      local p = { x, y, h }
      if h < g + ((j == 4 and i == n) and 0 or 0.05) then return false, "ground" end
      if wallBetween(cell, prev, p) then return false, "wall" end
      if slabBetween(cell, prev, p) then return false, "floor" end
      for _, arm in ipairs(MC.arms) do
        for q = 2, #arm do
          if segDist(p, arm[q - 1], arm[q]) < MC.ARM_GAP then return false, "arm" end
        end
      end
      for _, o in ipairs(MC.others) do
        if o.v ~= veh and h < o.top then
          local l = M.toLocal(o.fr, x, y, h)
          if abs(l[1] - o.cx) < o.hw and abs(l[3] - o.cz) < o.hl then return false, "vehicle" end
        end
      end
      prev = p
    end
  end
  return true
end
--- pozu hedefe dogru bir adim ilerlet; engellenen eklem durur, digerleri devam eder
function MC.stepPose(pl, veh, fr, st, want, dt, tool, D, now)
  local p = st.pose
  local ny = wrap(p.yaw + M.clamp(wrap(want.yaw - p.yaw), -MC.SPEED.yaw * dt, MC.SPEED.yaw * dt))
  local nb = approach(p.boom, want.boom, MC.SPEED.boom * dt)
  local ns = approach(p.stick, want.stick, MC.SPEED.stick * dt)
  if ny == p.yaw and nb == p.boom and ns == p.stick then return end
  local cur = MC.armClear(veh, fr, p, tool, D)
  local cands = { { ny, nb, ns }, { p.yaw, nb, ns }, { ny, p.boom, p.stick }, { p.yaw, nb, p.stick }, { p.yaw, p.boom, ns } }
  for _, c in ipairs(cands) do
    if not cur or MC.armClear(veh, fr, { yaw = c[1], boom = c[2], stick = c[3], curl = p.curl }, tool, D) then
      if c[1] ~= p.yaw or c[2] ~= p.boom or c[3] ~= p.stick then
        p.yaw, p.boom, p.stick = c[1], c[2], c[3]
        return
      end
    end
  end
  st.blocked = true
  if (MC.blockT or 0) < now then MC.blockT = now + 2500; pl:setHaloNote(getText("IGUI_TW_ExcBlocked"), 255, 160, 90, 150) end
end

--- tuslarla uc: ileri / geri (donus eksenine gore), saga / sola (ust govde), yukari / asagi ayri
local function keyAim(fr, aim, tx, ty, th, D, dt)
  local kf = (isKeyDown(MC.excKey("fwd")) and 1 or 0) - (isKeyDown(MC.excKey("back")) and 1 or 0)
  local kl = (isKeyDown(MC.excKey("left")) and 1 or 0) - (isKeyDown(MC.excKey("right")) and 1 or 0)
  if kf == 0 and kl == 0 then return false end
  -- nisan uctan uzaklasmissa (engel) once uca cekilir: tus hemen tepki versin
  if (aim.x - tx) ^ 2 + (aim.y - ty) ^ 2 > 1.0 then aim.x, aim.y = tx, ty end
  local L = M.toLocal(fr, aim.x, aim.y, aim.h)
  local S = D.slew
  local sx, sz = L[1] - S[1], L[3] - S[3]
  local r = M.clamp(sqrt(sx * sx + sz * sz) + kf * MC.SPEED.reach * dt, 1.5, D.boomLen + D.stickLen + 1)
  local a = M.atan2(sx, sz) + kl * MC.SPEED.yaw * dt
  aim.x, aim.y = M.toWorld(fr, { S[1] + r * math.sin(a), L[2], S[3] + r * math.cos(a) })
  return true
end

-- ---------- uc isareti (30 Eki) ----------
-- Izometrik gorunumde ucun nerede oldugu (ozellikle hangi katta) kestirilemiyordu: ucun altindaki kare, ucun katinda
-- hedefin renginde isaretlenir (duvar turuncu, zemin sari, moloz mavi, kasa yesil, hedef yok soluk beyaz); uc ust kattaysa
-- makinenin katinda da soluk golge. Mod Ayarlari > Collapse ile kapatilir.
local MARK_COL = { wall = { 1.0, 0.5, 0.15 }, floor = { 1.0, 0.85, 0.2 }, rubble = { 0.3, 0.8, 1.0 }, ground = { 0.3, 0.8, 1.0 },
  truck = { 0.4, 1.0, 0.4 }, none = { 0.8, 0.8, 0.8 } }
local function marker(old, sq, c, size)
  if not sq then
    if old then old:remove() end
    return nil
  end
  if old and not old:isRemoved() then
    old:setPos(sq:getX(), sq:getY(), sq:getZ())
    old:setR(c[1]); old:setG(c[2]); old:setB(c[3])
    return old
  end
  return getWorldMarkers():addGridSquareMarker(sq, c[1], c[2], c[3], true, size)
end
function MC.clearMarkers()
  if MC.mk1 then MC.mk1:remove(); MC.mk1 = nil end
  if MC.mk2 then MC.mk2:remove(); MC.mk2 = nil end
end
--- 30 Eki: yukleyici kepce agzinin hedefi (kare; kasa hedefinde agzin altindaki kare)
function MC.lipMarker(tgt)
  local o = opt("exc_marker")
  if not tgt or (o and o:getValue() == false) then MC.clearMarkers() return end
  local sq = tgt.sq or getCell():getGridSquare(floor(tgt.x), floor(tgt.y), max(0, floor((tgt.h + 0.05) / LH)))
  MC.mk1 = marker(MC.mk1, sq, MARK_COL[tgt.kind] or MARK_COL.none, 0.8)
  if MC.mk2 then MC.mk2:remove(); MC.mk2 = nil end
end
function MC.tipMarkers(fr, tx, ty, th, tgt)
  local o = opt("exc_marker")
  if o and o:getValue() == false then MC.clearMarkers() return end
  local cell = getCell()
  local z = max(fr.z, floor((th + 0.05) / LH))
  local c = MARK_COL[tgt and tgt.kind or "none"] or MARK_COL.none
  MC.mk1 = marker(MC.mk1, cell:getGridSquare(floor(tx), floor(ty), z), c, 0.7)
  MC.mk2 = marker(MC.mk2, z > fr.z and cell:getGridSquare(floor(tx), floor(ty), fr.z) or nil, { 0.55, 0.55, 0.55 }, 0.45)
end

--- 30 Eki hizli baglanti: panelden ister; kol 2.5 sn durur (baglanti sesi), sonra degisim (MP: sunucu)
function MC.requestSwap(pl, veh, tool, now)
  local st = state(veh)
  if st.swap or st.work or st.moving then return false end
  local okSwap, why = M.canSwap(veh, tool)
  if not okSwap then
    pl:setHaloNote(getText("IGUI_TW_Swap_" .. (why or "fit")), 255, 160, 90, 200)
    return false
  end
  st.swap = { tool = tool, t1 = now + M.SWAP_MS }
  if veh:getSquare() then getSoundManager():PlayWorldSound("MetalGateBreak", veh:getSquare(), 0, 15, 0.5, false) end
  return true
end
local function finishSwap(pl, veh, st, now)
  local sw = st.swap
  if not sw or now < sw.t1 then return end
  st.swap = nil
  if isClient() then sendClientCommand(pl, "TilterWreck", "swaptool", { vid = veh:getId(), tool = sw.tool })
  else M.swapTool(veh, sw.tool) end
  pl:setHaloNote(getText("IGUI_TW_SwapDone") .. " " .. getText("IGUI_TW_ExcTool_" .. sw.tool), 200, 230, 200, 200)
end

--- surucunun ekskavator adimi
function MC.driveExcavator(pl, veh, dt, now)
  local XD = M.excData(veh)
  local fr = M.frame(veh, XD.ground)
  if not fr then return end
  local st = state(veh)
  st.blocked = nil
  MC.otherArms(veh)
  local tool = M.excTool(veh)
  local k = M.excFK(st.pose, tool, XD)
  local tx, ty, th = M.toWorld(fr, k.tip)
  if not st.aim then st.aim = { x = tx, y = ty, h = th } end
  local aim = st.aim
  local workKey = isKeyDown(MC.excKey("work"))
  local kUp, kDown = isKeyDown(MC.excKey("up")), isKeyDown(MC.excKey("down"))
  -- hizli baglanti suruyor: kol bekler
  if st.swap then
    aim.x, aim.y, aim.h = tx, ty, th
    light(nil)
    finishSwap(pl, veh, st, now)
    return
  end
  if not M.hydraulics(veh) and not st.work then
    -- motor kapali: kol yerinde kalir, nisan kola baglanir; 31 Eki: son hedefin vurgusu kalmasin
    aim.x, aim.y, aim.h = tx, ty, th
    light(nil)
    st.tgt = nil
    if isMouseButtonDown(0) or isMouseButtonDown(1) or kUp or kDown or workKey then hydNote(pl, now) end
    return
  end
  -- 30 Eki: arac yururken kol tasima konumuna toplanir (nisan uca baglanir - durunca eski hedefe donmez); tasima
  -- tusu da ayni pozu ister (sag tus / uc tuslari birakir)
  local moving = abs(veh:getCurrentSpeedKmHour()) > MC.MOVE_KMH
  st.moving = moving
  local sk = isKeyDown(MC.excKey("stow"))
  if sk and not MC.stowWas and not moving then st.stow = not st.stow end
  MC.stowWas = sk
  if (moving or st.stow) and not st.work then
    aim.x, aim.y, aim.h = tx, ty, th
    MC.stepPose(pl, veh, fr, st, MC.STOW, dt, tool, XD, now)
    MC.aiming = false
    light(nil)
    if moving then MC.wheel = 0 return end
    if not (isMouseButtonDown(1) and MC.mouseAim() and not overUI()) and not keyAim(fr, aim, tx, ty, th, XD, dt) and not kUp and not kDown then
      MC.wheel = 0
      return
    end
    st.stow = nil
  end
  -- yukseklik: tuslar + tekerlek (sag tus basiliyken)
  local dh = 0
  if kUp then dh = dh + MC.SPEED.height * dt end
  if kDown then dh = dh - MC.SPEED.height * dt end
  if MC.wheel ~= 0 then dh = dh - MC.wheel * 0.3; MC.wheel = 0 end
  local hLo, hHi = fr.h + XD.ground + 0.1, fr.h + XD.foot[2] + XD.boomLen + XD.stickLen
  aim.h = M.clamp(aim.h + dh, hLo, hHi)
  -- uc tuslari (panel / Mod Ayarlari): ileri / geri / saga / sola
  keyAim(fr, aim, tx, ty, th, XD, dt)
  -- sag tus: fareyi izle (panelden kapatilabilir)
  local rmb = isMouseButtonDown(1) and MC.mouseAim() and not overUI()
  MC.aiming = rmb
  -- yukseklik elle (tus / tekerlek) ayarlandiysa sag tus birakilana kadar otomatik kat secimi durur
  if not rmb then st.manualH = nil elseif dh ~= 0 then st.manualH = true end
  local px, py, ph = nil, nil, nil
  if rmb and not st.manualH then px, py, ph = pickLevel(pl, fr, XD) end
  if px then
    aim.x, aim.y, aim.h = px, py, M.clamp(ph, hLo, hHi)
    st.autoH = true
  elseif rmb then
    -- ust kattan zemine donuldu: uc zemin kati calisma yuksekligine iner
    if st.autoH and not st.manualH then aim.h = M.clamp(fr.z * LH + 1.0, hLo, hHi) end
    st.autoH = nil
    local zp = max(fr.z, floor((aim.h + 0.3) / LH))
    local pn = pl:getPlayerNum()
    aim.x = screenToIsoX(pn, getMouseX(), getMouseY(), zp)
    aim.y = screenToIsoY(pn, getMouseX(), getMouseY(), zp)
    -- alan uc: fare zemindeki bir yiginin yakinindaysa nisan yiginin ortasina ve kazma yuksekligine oturur
    -- (28 Eki: molozu secmek zordu - uc tam karede + 1.3 m altinda olmaliydi). Yukseklik tusu basiliyken yalniz konum.
    if tool and ((M.CARRY[tool] and not loaded(veh)) or tool == "crushbucket") then
      local gx = screenToIsoX(pn, getMouseX(), getMouseY(), fr.z)
      local gy = screenToIsoY(pn, getMouseX(), getMouseY(), fr.z)
      local rs = M.rubbleNear(gx, gy, fr.z, tool, 1.2)
      if rs then
        aim.x, aim.y = rs:getX() + 0.5, rs:getY() + 0.5
        if dh == 0 then aim.h = max(fr.z * LH + 0.6, fr.h + XD.ground + 0.1) end
      end
    end
  end
  local w = st.work
  if w then
    -- is dongusu: poz sabit, uc animasyonu
    local t = (now - w.t0) / w.dur
    if w.tool == "breaker" then st.pose.curl = (floor(now / 45) % 2 == 0) and 0.025 or -0.025
    elseif w.tool == "shear" then st.pose.curl = math.sin(t * PI) * 0.18
    elseif w.tool == "grapple" then st.pose.curl = math.sin(t * PI) * 0.35
    elseif w.tool == "crushbucket" then st.pose.curl = math.sin(t * PI) * 0.5 + ((floor(now / 60) % 2 == 0) and 0.03 or -0.03)
    elseif w.tool == "bucket" then st.pose.curl = (w.tgt and (w.tgt.kind == "truck" or w.tgt.kind == "ground")) and -math.sin(t * PI) * 1.0 or math.sin(t * PI) * 0.9
    end
    if w.tool == "breaker" and now >= (w.snd or 0) then
      w.snd = now + 260
      local sq = w.tgt and w.tgt.sq or veh:getSquare()
      if sq then getSoundManager():PlayWorldSound(M.TOOLS.breaker.sound, sq, 0, 25, 0.9, false) end
      -- 30 Eki: her darbede uca biraz toz (eskiden yalniz is sonunda)
      if w.tgt and (floor(now / 260) % 2 == 0) then dustAt(tx, ty, th, w.tgt, 1) end
    end
    if t >= 1 then
      st.pose.curl = 0
      st.work = nil
      if w.tgt then dustAt(tx, ty, th, w.tgt, w.tool == "breaker" and 4 or 2) end
      sendWork(veh, w.tool, w.tgt)
    end
  else
    -- hidrolik: istenen poza hizla sinirli yaklas (engellenen eklem durur - MC.stepPose)
    local want = M.excIK(M.toLocal(fr, aim.x, aim.y, aim.h), tool, 0, XD)
    MC.stepPose(pl, veh, fr, st, want, dt, tool, XD, now)
    -- hedef
    local lt = loaded(veh)
    local tgt = M.excTarget(tx, ty, th, tool, lt, veh)
    if light(tgt) then pl:setHaloNote(targetLabel(tgt, veh), 220, 220, 200, 120) end
    st.tgt = tgt
    MC.tipMarkers(fr, tx, ty, th, tgt)
    -- sol tus / is tusu: is
    if ((isMouseButtonDown(0) and not overUI()) or workKey) and not MC.lmbBlock then
      if not tool then
        if (MC.noToolT or 0) < now then MC.noToolT = now + 3000; pl:setHaloNote(getText("IGUI_TW_ExcNoTool"), 255, 120, 90, 300) end
      else
        local d = M.TOOLS[tool]
        local dur = d.cycle * 1000
        if M.CARRY[tool] and tgt and (tgt.kind == "truck" or tgt.kind == "ground") then dur = 1200 end
        st.work = { t0 = now, dur = dur, tgt = tgt, tool = tool }
        local sq = tgt and tgt.sq or veh:getSquare()
        if sq and tool ~= "breaker" then
          local snd = (tool == "shear" or tool == "grapple" or tool == "crushbucket") and M.TOOLS[tool].sound or ((tgt and (tgt.kind == "rubble")) and "Shoveling" or (tgt and (tgt.kind == "truck" or tgt.kind == "ground") and "DropSoilFromGravelBag" or M.TOOLS.bucket.sound))
          getSoundManager():PlayWorldSound(snd, sq, 0, 25, 1.0, false)
        end
      end
    end
  end
end

-- ---------- gorsel ----------
-- 31 Eki kullanici: "bir high reach'e binip sag sol yaptigimda diger calismayan high reach de hareket ediyor". Parca
-- modelinin donusumu (offset / rotate) betikteki ModelScript'te - turun butun araclarinda ortak; oyun araci basina
-- donusum vermiyor. Betikte her model MC.SLOTS kopya (Id_2..Id_n, tools/machinekit.js slotModels); her yakin makine
-- kendi kopyasini gosterip pozlar, digerlerini gizler (setModelVisible arac basina). Kopyasi kalmayan (ayni turden
-- 4. makine) 1. kopyayi gosterir, poz almaz.
MC.SLOTS = 3
MC.slot = {}                   -- vid -> kopya no
local function sid(id, k) return (k or 1) == 1 and id or (id .. "_" .. k) end
MC.sid = sid
MC.SLOT_KINDS = { excavator = true, loader = true, truck = true }
--- yakin makinelere kopya dagit (betik basina): eski atama korunur, surulen makine kopyasiz kalmaz
function MC.assignSlots(list, mine)
  local groups = {}
  for _, v in ipairs(list) do
    if MC.SLOT_KINDS[M.kind(v)] then
      local n = v:getScript():getName()
      groups[n] = groups[n] or {}
      local g = groups[n]
      if v == mine then table.insert(g, 1, v) else g[#g + 1] = v end
    end
  end
  local out = {}
  for _, g in pairs(groups) do
    local used = {}
    for _, v in ipairs(g) do
      local k = MC.slot[v:getId()]
      if k and k <= MC.SLOTS and not used[k] then out[v:getId()] = k; used[k] = v end
    end
    for _, v in ipairs(g) do
      if not out[v:getId()] then
        for k = 1, MC.SLOTS do
          if not used[k] then out[v:getId()] = k; used[k] = v; break end
        end
      end
    end
    if mine and g[1] == mine and not out[mine:getId()] then
      local other = used[MC.SLOTS]
      out[other:getId()] = nil
      out[mine:getId()] = MC.SLOTS
    end
  end
  MC.slot = out
  return out
end
--- aracin parcasinda yalniz kendi kopyasi gorunur: on[id] = (taban adla) model gorunsun mu
function MC.showSlot(part, st, on, slot)
  if st.visPart ~= part then st.vis, st.visPart = {}, part end
  local vis = st.vis
  for id, o in pairs(on) do
    for k = 1, MC.SLOTS do
      local full = sid(id, k)
      local want = o and k == (slot or 1)
      if vis[full] ~= want then part:setModelVisible(full, want); vis[full] = want end
    end
  end
end
--- betik parcasinin kopya modelleri (betik + kopya basina onbellek)
local function slotModels(veh, partId, ids, slot)
  local sc = veh:getScript()
  local key = partId .. sc:getName() .. "#" .. (slot or 1)
  if MC.models[key] then return MC.models[key] end
  local part = sc:getPartById(partId)
  if not part then return nil end
  local m = {}
  for _, id in ipairs(ids) do m[id] = part:getModelById(sid(id, slot)) end
  if not m[ids[1]] then return nil end
  MC.models[key] = m
  return m
end
MC.ARM_IDS = { "Upper", "Counter", "Boom", "Stick" }
for _, id in ipairs(M.TOOL_MODELS) do MC.ARM_IDS[#MC.ARM_IDS + 1] = id end
local function armModels(veh, slot) return slotModels(veh, "TW_Arm", MC.ARM_IDS, slot) end
local function put(sm, t)
  if not sm or not t then return end
  sm:getOffset():set(t.off[1], t.off[2], t.off[3])
  sm:getRotate():set(t.rot[1], t.rot[2], t.rot[3])
end

--- slot: makinenin model kopyasi (MC.assignSlots); nil = kopyasi yok, 1. kopya gorunur ve poz verilmez
function MC.renderExcavator(veh, pose, slot)
  local part = veh:getPartById("TW_Arm")
  if not part then return end
  local tool = M.excTool(veh)
  local st = state(veh)
  local lt = loaded(veh)
  local D = M.excData(veh)
  local base = armModels(veh, 1)
  local vis = { Upper = true, Boom = true, Stick = true, Counter = (base and base.Counter) and true or nil,
    Bucket = tool == "bucket", Breaker = tool == "breaker", Shear = tool == "shear", BucketLoad = tool == "bucket" and lt,
    Grapple = tool == "grapple", GrappleLoad = tool == "grapple" and lt, CrushBucket = tool == "crushbucket" }
  for _, id in ipairs(M.TOOL_MODELS) do
    if D.models and not D.models[id] then vis[id] = nil end     -- bu betikte olmayan uc modeli
  end
  MC.showSlot(part, st, vis, slot)
  if not slot then return end
  local m = armModels(veh, slot)
  if not m then return end
  local T = M.excTransforms(pose, tool, D)
  put(m.Upper, T.Upper); put(m.Counter, T.Upper); put(m.Boom, T.Boom); put(m.Stick, T.Stick)
  for _, id in ipairs(M.TOOL_MODELS) do put(m[id], T.Tool) end
end

-- ---------- lastikli yukleyici ----------
MC.LIFT = 0.6                  -- kol hizi (rad / sn)
local function loaderPart(veh) return veh:getPartById("TW_Loader") end
local function loaderLoaded(veh)
  local p = loaderPart(veh)
  return p ~= nil and M.total(M.loadOf(p)) > 0.05
end
--- surucunun yukleyici adimi: PgUp / PgDn kollari kaldirir / indirir, sol tus is (1.3 sn)
function MC.driveLoader(pl, veh, dt, now)
  local LD = M.loaderData(veh)
  local st = state(veh)
  st.lift = st.lift or LD.liftMin * RAD
  local loaded = loaderLoaded(veh)
  local w = st.work
  if w then
    local t = (now - w.t0) / w.dur
    if w.dump then st.pose.curl = -math.sin(min(1, t) * PI) * 1.0 + (1 - t) * 0.2
    else st.pose.curl = math.sin(min(1, t) * PI * 0.5) * 0.55 end
    if t >= 1 then
      st.work = nil
      st.pose.curl = loaded and 0.2 or 0
      if st.tgt then dustAt(st.tgt.x, st.tgt.y, st.tgt.h, st.tgt, 3) end
      if isClient() then sendClientCommand(pl, "TilterWreck", "loader", { vid = veh:getId(), lift = st.lift })
      else
        local r = M.loaderWork(veh, st.lift)
        if r and TW.log then TW.log(r) end
      end
    end
    return
  end
  if not M.hydraulics(veh) then
    if (isMouseButtonDown(0) and not overUI()) or isKeyDown(MC.mkey("ldr_up")) or isKeyDown(MC.mkey("ldr_down")) or isKeyDown(MC.mkey("ldr_work")) then hydNote(pl, now) end
    MC.wheel = 0
    light(nil)
    st.tgt = nil
    return
  end
  local dl = 0
  if isKeyDown(MC.mkey("ldr_up")) then dl = dl + MC.LIFT * dt end
  if isKeyDown(MC.mkey("ldr_down")) then dl = dl - MC.LIFT * dt end
  if MC.wheel ~= 0 then dl = dl - MC.wheel * 0.08; MC.wheel = 0 end
  st.lift = M.clamp(st.lift + dl, LD.liftMin * RAD, LD.liftMax * RAD)
  st.pose.curl = loaded and 0.2 or 0
  if now >= (st.tgtT or 0) then
    st.tgtT = now + 150
    local tgt = M.loaderTarget(veh, st.lift, loaded)
    if light(tgt) then pl:setHaloNote(targetLabel(tgt, veh), 220, 220, 200, 120) end
    st.tgt = tgt
    MC.lipMarker(tgt)
  end
  if ((isMouseButtonDown(0) and not overUI()) or isKeyDown(MC.mkey("ldr_work"))) and not MC.lmbBlock then
    local tgt = st.tgt
    if not tgt then
      if (MC.noToolT or 0) < now then MC.noToolT = now + 2500; pl:setHaloNote(getText(loaded and "IGUI_TW_LoaderRaise" or "IGUI_TW_LoaderLower"), 255, 200, 120, 250) end
      return
    end
    st.work = { t0 = now, dur = 1300, dump = loaded }
    local sq = tgt.sq or veh:getSquare()
    if sq then getSoundManager():PlayWorldSound(loaded and "DropSoilFromGravelBag" or "Shoveling", sq, 0, 25, 1.0, false) end
  end
end

local LOADER_IDS = { "Arms", "Bucket", "BucketLoad" }
local function loaderModels(veh, slot) return slotModels(veh, "TW_Loader", LOADER_IDS, slot) end
function MC.renderLoader(veh, slot)
  local part = loaderPart(veh)
  if not part then return end
  local st = state(veh)
  local lv = M.total(M.loadOf(part)) > 0.05
  MC.showSlot(part, st, { Arms = true, Bucket = true, BucketLoad = lv }, slot)
  if not slot then return end
  local m = loaderModels(veh, slot)
  if not m then return end
  local LD = M.loaderData(veh)
  local lift = st.lift or LD.liftMin * RAD
  local _, tip = M.loaderLip(lift, 0, LD)
  local Fs, P = LD.F, LD.armPivot
  local a, b, c = M.euler(M.Rx(-lift))
  put(m.Arms, { off = { P[1] / Fs, P[2] / Fs, P[3] / Fs }, rot = { a, b, c } })
  local a2, b2, c2 = M.euler(M.Rx(-(st.pose.curl or 0)))
  local t = { off = { tip[1] / Fs, tip[2] / Fs, tip[3] / Fs }, rot = { a2, b2, c2 } }
  put(m.Bucket, t); put(m.BucketLoad, t)
end

-- ---------- mobil kirici ----------
local function crusherModels(veh)
  if MC.models.crusher then return MC.models.crusher end
  local part = veh:getScript():getPartById("TW_Crusher")
  if not part then return nil end
  local m = { Flywheels = part:getModelById("Flywheels") }
  if not m.Flywheels then return nil end
  MC.models.crusher = m
  return m
end
local function outputItems(veh)
  local p = veh:getPartById("TW_Output")
  local box = p and p:getItemContainer()
  return box and box:getItems():size() or 0
end
--- calisiyor mu (motor + hunide yuk + tikali degil)
function MC.crusherBusy(veh)
  local part = veh:getPartById("TW_Crusher")
  if not part or not M.crusherPowered(veh) then return false end
  return M.total(M.loadOf(part)) > 1e-3 and part:getModData().twJam ~= true
end
function MC.renderCrusher(veh, dt, setPose)
  local part = veh:getPartById("TW_Crusher")
  if not part then return end
  local st = state(veh)
  local lv = M.total(M.loadOf(part)) > 0.05
  if st.lvis ~= lv then part:setModelVisible("HopperLoad", lv); st.lvis = lv end
  local pv = outputItems(veh) > 0
  if st.pvis ~= pv then part:setModelVisible("Pile", pv); st.pvis = pv end
  local busy = MC.crusherBusy(veh)
  if busy and veh:getSquare() and (st.sndT or 0) < getTimestampMs() then
    st.sndT = getTimestampMs() + 1400
    getSoundManager():PlayWorldSound("HitObjectWithSledgehammer", veh:getSquare(), 0, 25, 0.6, false)
  end
  if not setPose then return end
  local m = crusherModels(veh)
  if not m then return end
  st.fly = ((st.fly or 0) + (busy and 7 or (M.crusherPowered(veh) and 1.5 or 0)) * dt) % (2 * PI)
  local a, b, c = M.euler(M.Rx(-st.fly))
  local P = CD.fly
  put(m.Flywheels, { off = { P[1] / CD.F, P[2] / CD.F, P[3] / CD.F }, rot = { a, b, c } })
end
--- surucuye durum (2 sn'de bir): huni m3, cikis bolmesi, tikanma / motor
function MC.driveCrusher(pl, veh, now)
  if (MC.crushNoteT or 0) > now then return end
  MC.crushNoteT = now + 2000
  local part = veh:getPartById("TW_Crusher")
  if not part then return end
  local v = M.total(M.loadOf(part))
  local msg
  if part:getModData().twJam then msg = getText("IGUI_TW_CrusherFull")
  elseif v <= 1e-3 then msg = getText("IGUI_TW_CrusherEmpty")
  elseif not M.crusherPowered(veh) then msg = getText("IGUI_TW_CrusherEngine")
  else msg = getText("IGUI_TW_CrusherWorking") .. " " .. string.format("%.1f", v) .. " / " .. CD.cap end
  pl:setHaloNote(msg, 255, 220, 120, 120)
end

-- ---------- kamyon ----------
local BED_IDS = { "Bed" }
for i = 1, TD.loads do BED_IDS[#BED_IDS + 1] = "Load" .. i end
local function bedModels(veh, slot) return slotModels(veh, "TW_Bed", BED_IDS, slot) end
--- 30 Eki: son seviye (kasa agzina kadar + tepecik) yalniz kasa dolunca
function MC.truckLevel(total)
  if total < 0.15 then return 0 end
  return max(1, min(TD.loads, math.ceil(total / M.TRUCK_CAP * TD.loads - 0.05)))
end
function MC.renderTruck(veh, tilt, slot)
  local part = veh:getPartById("TW_Bed")
  if not part then return end
  local st = state(veh)
  local lvl = MC.truckLevel(M.total(M.loadOf(part)))
  local on = { Bed = true }
  for i = 1, TD.loads do on["Load" .. i] = i == lvl end
  MC.showSlot(part, st, on, slot)
  if not slot then return end
  local m = bedModels(veh, slot)
  if not m then return end
  local a, b, c = M.euler(M.Rx(-tilt))
  local h = TD.hinge
  local t = { off = { h[1] / TD.F, h[2] / TD.F, h[3] / TD.F }, rot = { a, b, c } }
  put(m.Bed, t)
  for i = 1, TD.loads do put(m["Load" .. i], t) end
end

-- ---------- moloz konteyneri ----------
function MC.skipLevel(total)
  if total < 0.1 then return 0 end
  return min(KD.loads, 1 + floor(total / KD.cap * KD.loads))
end
function MC.renderSkip(veh)
  local part = veh:getPartById("TW_Bed")
  if not part then return end
  local st = state(veh)
  local lvl = MC.skipLevel(M.total(M.loadOf(part)))
  if st.lvl ~= lvl then
    for i = 1, KD.loads do part:setModelVisible("Load" .. i, i == lvl) end
    st.lvl = lvl
  end
end
local function skipEmpty(pl, veh)
  if not M.nearSkip(pl, veh) then return end
  if isClient() then sendClientCommand(pl, "TilterWreck", "skipdump", { vid = veh:getId() }) else M.skipDump(veh) end
  if veh:getSquare() then
    getSoundManager():PlayWorldSound("BinDumpsterOpen", veh:getSquare(), 0, 25, 1.0, false)
    getSoundManager():PlayWorldSound("DropSoilFromGravelBag", veh:getSquare(), 0, 30, 1.0, false)
  end
end
--- sag tik: yakindaki dolu konteyneri bosalt (yuk / kapasite gosterilir)
local function skipMenu(playerNum, context, worldobjects, test)
  if test then return end
  local pl = getSpecificPlayer(playerNum)
  if not pl or pl:getVehicle() then return end
  TW.eachVehicle(function(v)
    if M.kind(v) == "skip" and M.nearSkip(pl, v) then
      local part = v:getPartById("TW_Bed")
      local tot = part and M.total(M.loadOf(part)) or 0
      local o = context:addOption(getText("ContextMenu_TW_SkipEmpty") .. " (" .. string.format("%.1f", tot) .. " / " .. KD.cap .. ")", pl, skipEmpty, v)
      if tot < 0.05 then o.notAvailable = true end
      return true
    end
  end)
end
Events.OnFillWorldObjectContextMenu.Add(skipMenu)

--- surucunun kamyon adimi: bosalt tusu -> kalk (2.5 sn), bosalt, bekle (1 sn), in (2 sn)
function MC.driveTruck(pl, veh, dt, now)
  local st = state(veh)
  local dp = isKeyDown(MC.mkey("trk_dump"))
  if dp and not MC.dropWas and not st.dump then
    local part = veh:getPartById("TW_Bed")
    if not M.hydraulics(veh) then
      hydNote(pl, now)
    elseif part and M.total(M.loadOf(part)) > 0.05 then
      st.dump = { t0 = now }
      if veh:getSquare() then getSoundManager():PlayWorldSound("BinDumpsterOpen", veh:getSquare(), 0, 25, 1.0, false) end
    else
      pl:setHaloNote(getText("IGUI_TW_TruckEmpty"), 230, 200, 120, 200)
    end
  end
  MC.dropWas = dp
end
local function truckTilt(st, now)
  local d = st.dump
  if not d then return 0 end
  local t = (now - d.t0) / 1000
  local mx = TD.tiltMax * RAD
  if t < 2.5 then return mx * t / 2.5 end
  if t < 3.5 then
    if not d.done then d.done = true; d.sent = true; return mx, true end
    return mx
  end
  if t < 5.5 then return mx * (1 - (t - 3.5) / 2) end
  st.dump = nil
  return 0
end

-- ---------- MP: poz paylasimi ----------
-- surucu pozu (saniyede en cok 5, degisince) sunucuya; sunucu herkese yayar, digerleri yalniz gorsel icin uygular
function MC.sendPose(veh, st, now)
  if not isClient() or now < (st.poseT or 0) then return end
  local p = st.pose
  local key = string.format("%.2f %.2f %.2f %.2f %.2f", p.yaw, p.boom, p.stick, p.curl or 0, st.tilt or 0)
  if key == st.poseKey then return end
  st.poseT, st.poseKey = now + 200, key
  sendClientCommand(getPlayer(), "TilterWreck", "pose", { vid = veh:getId(), yaw = p.yaw, boom = p.boom, stick = p.stick, curl = p.curl or 0, tilt = st.tilt or 0 })
end
Events.OnServerCommand.Add(function(module, command, args)
  if module ~= "TilterWreck" or command ~= "pose" or type(args) ~= "table" then return end
  local vid = tonumber(args.vid)
  if not vid or (MC.driving and MC.driving:getId() == vid) then return end
  local st = MC.st[vid]
  if not st then st = { pose = { yaw = 0, boom = M.REST.boom, stick = M.REST.stick, curl = 0 }, tilt = 0 }; MC.st[vid] = st end
  local p = st.pose
  local ny, nb, ns, nt = tonumber(args.yaw) or 0, tonumber(args.boom) or 0, tonumber(args.stick) or 0, tonumber(args.tilt) or 0
  p.yaw, p.boom, p.stick, p.curl = ny, nb, ns, tonumber(args.curl) or 0
  st.remoteTilt = nt
end)

-- ---------- tick ----------
local lastMs = nil

-- ---------- inis noktasi ----------
-- 30 Eki kullanici: "ekskavatorden indikten sonra beni alakasiz bir yere, mapin altina itiyor". Vanilla inis noktasi
-- (koltuk alani - 0.3 x genislik) ekskavatorde govde kutusuna ~0.1 m uzakta; karakter araca degip itiliyordu.
-- 31 Eki (2) kullanici: "aractan indigim an beni baska bir yere isinladi". Iki hata bizdeydi (log: koruma hic calismadi,
-- isinlama inis aninda): (1) IsoGameCharacter.teleportTo(float, float, int) x / y'yi tam sayiya yuvarlar (javap:
-- fastfloor -> teleportTo(III)) - karakter karenin ortasina degil kosesine, cogu zaman makinenin dibine konuyordu;
-- (2) uygun kare yoksa makinenin cevresinde 5 kareye kadar halka aranip (moloz / yikik zemin yuzunden) uzak, hatta duvar
-- otesi kare seciliyordu; ustune 2.5 sn'lik koruma karakteri geri isinliyordu.
-- Artik: vanilla nokta esas. Yalniz govdeye fazla yakinsa ayni hizada makinenin yanina (govde kenari + MC.EXIT_GAP)
-- kaydirilir; o yan kapaliysa karsi yan; ikisi de kotuyse vanilla nokta oldugu gibi kalir. Konum vanilla'nin yaptigi
-- gibi setX / setY / setZ (BaseVehicle.setCharacterPosition) - yuvarlama yok, sonradan isinlama yok. Inisten 1 sn sonra
-- konum loglanir (sorun surerse console.txt'de "inis" satirlari).
MC.EXIT_GAP = 0.45              -- govde kenarindan uzaklik (kare); karakter yaricapi ~0.3
local function standOK(cell, x, y, z)
  local sq = cell:getGridSquare(floor(x), floor(y), z)
  return sq and sq:getFloor() and not sq:isSolid() and not sq:isSolidTrans() and true or false
end
--- inis noktasi: (x, y, z, neden) ya da nil (vanilla nokta kalir)
function MC.exitSpot(veh, x, y)
  MC.diagV = MC.diagV or Vector3f.new()
  local function wpos(v, a, b, c)
    local p = v:getWorldPos(a, b, c, MC.diagV)
    return p:x(), p:y()
  end
  local ox, oy = wpos(veh, 0, 0, 0)
  local fx, fy = wpos(veh, 0, 0, 1)
  local lx, ly = wpos(veh, 1, 0, 0)
  fx, fy, lx, ly = fx - ox, fy - oy, lx - ox, ly - oy
  local fl, ll = sqrt(fx * fx + fy * fy), sqrt(lx * lx + ly * ly)
  if fl < 1e-4 or ll < 1e-4 then return nil end
  -- betik birimi -> kare: eksen vektorlerinin boyu (birim vektore bolup carpmak yerine dogrudan betik koordinati)
  local sc = veh:getScript()
  local e, c = sc:getExtents(), sc:getCenterOfMassOffset()
  local dx, dy = x - ox, y - oy
  local px = (dx * lx + dy * ly) / (ll * ll)           -- betik birimi, sol
  local pz = (dx * fx + dy * fy) / (fl * fl)           -- betik birimi, ileri
  local hw = e:x() / 2 + MC.EXIT_GAP / ll
  local hl = e:z() / 2 + MC.EXIT_GAP / fl
  local z = floor(veh:getZ())
  local cell = getCell()
  local clear = abs(px - c:x()) > hw or abs(pz - c:z()) > hl
  if clear and standOK(cell, x, y, z) then return nil end
  local side = px >= c:x() and 1 or -1
  for _, s in ipairs({ side, -side }) do
    local sx = c:x() + s * hw
    local wx, wy = ox + sx * lx + pz * fx, oy + sx * ly + pz * fy
    if standOK(cell, wx, wy, z) then return wx, wy, z, s == side and "yan" or "karsi yan" end
  end
  return nil
end
function MC.placeAt(chr, x, y, z)
  chr:setX(x); chr:setY(y); chr:setZ(z)
  chr:setLastX(x); chr:setLastY(y)
end
Events.OnExitVehicle.Add(function(chr)
  local veh = MC.inMachine
  if not veh or chr ~= getPlayer() then return end
  MC.inMachine = nil
  MC.dropCheatZ(floor(veh:getZ()))
  -- (inerken kare: karakter koltuk alaninda, makinenin dibinde) - uzaksa baska bir aracdan iniyordur
  if abs(veh:getX() - chr:getX()) > 6 or abs(veh:getY() - chr:getY()) > 6 then return end
  -- surucusuz kalan makine kaymasin (CarController yoksa istisna)
  if abs(veh:getCurrentSpeedKmHour()) > 0.5 then pcall(function() veh:setForceBrake() end) end
  local vx, vy, vz = chr:getX(), chr:getY(), chr:getZ()
  local x, y, z, why = MC.exitSpot(veh, vx, vy)
  if x then MC.placeAt(chr, x, y, z) end
  local now = getTimestampMs()
  MC.exitLog = { t = now + 1000, t1 = now + MC.EXIT_ZWATCH_MS, x = chr:getX(), y = chr:getY(), z = floor(veh:getZ()), n = 0 }
  if TW.log then
    TW.log(string.format("inis %s: vanilla %.2f,%.2f,%.2f -> %s, makine %.1f,%.1f,%.2f hiz %.1f", veh:getScript():getName(), vx, vy, vz,
      x and string.format("%.2f,%.2f,%d (%s)", x, y, z, why) or "ayni", veh:getX(), veh:getY(), veh:getZ(), veh:getCurrentSpeedKmHour()))
  end
end)
-- 31 Eki (3) kullanici: "wheelloader'dan indigi an dusuyor gibi oluyor" (fotograf: kabin hizasinda dusme pozu). Log:
-- yatay nokta dogru (0.00 m kayma) ama 1 sn sonra z 0.92 - karakter ayni yerde neredeyse bir kat yukarida asili, sonra
-- dusus suresi biriktigi icin yere inince hasar / olum. Yatay isinlama YOK: inisten sonra MC.EXIT_ZWATCH_MS boyunca
-- karakter inis katinin ustune cikarsa (merdiven / egim yoksa) z inis katina indirilir, dusme durumu ve suresi sifirlanir.
MC.EXIT_ZWATCH_MS = 3000
-- 1 Kas kullanici: "wheelloader'dan indim yine karakteri havaya spawnladi" (log: inisten 24 ms sonra z 2.00, 1 sn'de 60
-- duzeltme - her tick geri cikiyor). Sebep bizde degil: debug / admin "Fast Move" hilesi (vanilla ISFastTeleportMove)
-- PgUp / PgDn'de karakteri bir kat tasir ve OnTick'te currentZ'de tutar. Makinede PgUp / PgDn kol / uc tusu - her basis
-- hilenin katini artirir, inince karakter o katta asili kalir. Makinedeyken hilenin tuttugu kat makinenin katina cekilir.
function MC.dropCheatZ(z)
  local F = ISFastTeleportMove
  if not F or (F.currentZ or 0) == z then return end
  if F.currentZ == 0 and not F.isAdded then return end
  F.currentZ = z
  if z == 0 and F.isAdded then Events.OnTick.Remove(F.OnTick); F.isAdded = false end
end
--- inisten sonra: havada kalma duzeltmesi (yalniz z) + 1 sn sonra tani satiri
function MC.exitWatch(pl, now)
  local g = MC.exitLog
  if not g then return end
  if now > g.t1 or pl:getVehicle() then MC.exitLog = nil return end
  -- 31 Eki (6): ekskavatorden inince 1 sn sonra z 2.92 (3 kat) - eski sinir (z < inis + 1) yakalamadi. Karakter 3 sn icinde
  -- merdivensiz kat cikamaz: inis katindaki kare (karakterin altindaki) duz ve bossa her yukseklik geri alinir; gecerli
  -- kare de o kareye cekilir (yoksa snapZToCurrentSquare z'yi eski katin karesine geri tasir).
  local z = pl:getZ()
  local cur = pl:getCurrentSquare()
  if cur and cur:HasStairs() then g.stairs = true end   -- merdivene bastiysa cikis gercek: dokunma
  if z > g.z + 0.05 and not g.stairs then
    local sq = getCell():getGridSquare(floor(pl:getX()), floor(pl:getY()), g.z)
    local flat = sq and sq:getFloor() and not sq:isSolid() and not sq:isSolidTrans() and not sq:HasStairs()
      and not sq:hasSlopedSurface()
    if flat then
      g.n = g.n + 1
      if g.n == 1 and TW.log then
        TW.log(string.format("inis: havada %.2f -> %d, inisten %d ms sonra (kare z %s, durum %s, dusuyor %s, ragdoll %s, arac carpmasi %s, yerde %s, dusus %.2f)",
          z, g.z, now - (g.t1 - MC.EXIT_ZWATCH_MS), cur and tostring(cur:getZ()) or "yok", tostring(pl:getCurrentActionContextStateName()),
          tostring(pl:isbFalling()), tostring(pl:isRagdoll()), tostring(pl:isVehicleCollision()), tostring(pl:isKnockedDown()), pl:getFallTime()))
      end
      pl:setZ(g.z); pl:setLastZ(g.z)
      if cur ~= sq then pl:setCurrent(sq) end
      pl:setbFalling(false); pl:setFallTime(0)
    end
  end
  if g.t and now >= g.t then
    g.t = nil
    if TW.log then
      local sq = pl:getCurrentSquare()
      TW.log(string.format("inis +1 sn: %.2f,%.2f,%.2f (%.2f m kaydi), zemin %s, z duzeltme %d", pl:getX(), pl:getY(), pl:getZ(),
        sqrt((pl:getX() - g.x) ^ 2 + (pl:getY() - g.y) ^ 2), tostring(sq and sq:getFloor() ~= nil), g.n))
    end
  end
end

-- ---------- hiz siniri ----------
-- 30 Eki kullanici: "is makinelerinin km hizlari yuksek olmaz, olmamali". Betik maxSpeed sert sinir degil (CarController:
-- kuvvet maxSpeed ile maxSpeed + 20 arasinda azalir; ekskavator maxSpeed 9 ile 14 km/s gitti).
-- 31 Eki kullanici: "12'yi gecince fren niye yapiyor, sabit 12 ile gitsin; fren olayini sevmedim". Fren yok: tavana
-- yaklasirken motor gucu kisilir (CarController.control_Forward kuvveti getEnginePower ile carpar; sunucunun SpeedLimit
-- ayari da ayni yolla kuvveti sifirlar - javap), makine tavanda suzulur. Guc kayitla saklandigi icin asil deger aracin
-- modData'sinda (twPow); inince / baska makineye gecince geri yuklenir (MC.uncap, yakin makinelerde saniyede bir).
MC.TOP_KMH = { TW_Excavator = 12, TW_HighReach = 9, TW_WreckingCrane = 12, TW_Bulldozer = 20, TW_MobileCrusher = 6,
  TW_WheelLoader = 26, TW_SkidSteer = 15, TW_DumpTruck = 42 }
MC.CAP_BAND = 2.0              -- tavanin bu kadar km/s altindan baslayarak guc azalir (tavanda en az)
local function setPower(veh, p)
  pcall(function() veh:setEngineFeature(veh:getEngineQuality(), veh:getEngineLoudness(), p) end)
end
--- tavana gore gucu ayarla (surulen makine, her tick)
function MC.speedCap(veh)
  local cap = MC.TOP_KMH[veh:getScript():getName()]
  if not cap then return end
  local md = veh:getModData()
  local pow = veh:getEnginePower()
  if not md.twPow then
    if pow <= 0 then return end
    md.twPow = pow
  end
  local f = M.clamp((cap - abs(veh:getCurrentSpeedKmHour())) / MC.CAP_BAND, 0, 1)
  local want = max(1, floor(md.twPow * f + 0.5))
  if want ~= pow then setPower(veh, want) end
  MC.capVeh = veh
end
--- asil gucu geri yukle
function MC.uncap(veh)
  local md = veh:getModData()
  if md.twPow and veh:getEnginePower() ~= md.twPow then setPower(veh, md.twPow) end
end

function MC.tick()
  local now = getTimestampMs()
  local dt = lastMs and (now - lastMs) / 1000 or 0
  lastMs = now
  if dt <= 0 or isGamePaused() then return end
  if dt > 0.1 then dt = 0.1 end
  local pl = getPlayer()
  if not pl then return end
  local inV = pl:getVehicle()
  if inV then MC.inMachine = M.kind(inV) and inV or nil end
  if MC.inMachine then MC.dropCheatZ(floor(MC.inMachine:getZ())) end
  MC.exitWatch(pl, now)
  if now >= MC.scanT then
    MC.scanT = now + 1000
    local list = {}
    TW.eachVehicle(function(v)
      local k = M.kind(v)
      if (k == "excavator" or k == "truck" or k == "loader" or k == "crusher" or k == "skip") and abs(v:getX() - pl:getX()) < 50 and abs(v:getY() - pl:getY()) < 50 then list[#list + 1] = v end
      if k and v ~= inV then MC.uncap(v) end
    end)
    MC.near = list
    if pl:getVehicle() and M.kind(pl:getVehicle()) == "excavator" then MC.scanOthers(pl) end
  end
  local mine = pl:getVehicle()
  local kind = mine and M.kind(mine)
  if mine and (not kind or mine:getDriver() ~= pl) then mine, kind = nil, nil end
  if mine ~= MC.driving then
    unlight()
    MC.litKey = nil
    MC.lmbBlock = isMouseButtonDown(0)       -- binerken basili sol tus is baslatmasin
    if mine then help(pl, kind) end
  end
  if MC.lmbBlock and not isMouseButtonDown(0) then MC.lmbBlock = false end
  MC.driving = mine
  if MC.capVeh and MC.capVeh ~= mine then MC.uncap(MC.capVeh); MC.capVeh = nil end
  if mine then MC.speedCap(mine) end
  MC.aiming = false
  if kind == "excavator" then
    MC.driveExcavator(pl, mine, dt, now); MC.sendPose(mine, state(mine), now)
    if state(mine).moving or state(mine).stow or not M.hydraulics(mine) then MC.clearMarkers(); state(mine).tgt = nil end
  elseif kind ~= "loader" then
    MC.clearMarkers()
  end
  if kind == "excavator" then -- surus yukarida (isaretlerle)
  elseif kind == "loader" then
    MC.driveLoader(pl, mine, dt, now); state(mine).pose.boom = state(mine).lift or 0; MC.sendPose(mine, state(mine), now)
    if not M.hydraulics(mine) then MC.clearMarkers() end
  elseif kind == "truck" then
    MC.driveTruck(pl, mine, dt, now); MC.sendPose(mine, state(mine), now)
  elseif kind == "crusher" then MC.driveCrusher(pl, mine, now)
  elseif kind == "dozer" and now >= (MC.bladeT or 0) then
    MC.bladeT = now + 250
    if abs(mine:getCurrentSpeedKmHour()) > 0.1 or (M.blades[mine:getId()] and M.total(M.blades[mine:getId()]) > 0) then
      if isClient() then sendClientCommand(pl, "TilterWreck", "blade", { vid = mine:getId() }) else M.dozerBlade(mine) end
    end
  end
  -- gorsel: her makine kendi model kopyasini pozlar (MC.assignSlots); kirici volani tek (en yakin)
  local slots = MC.assignSlots(MC.near, mine)
  local bestC, dC = nil, 1e9
  for _, v in ipairs(MC.near) do
    local d = (v:getX() - pl:getX()) ^ 2 + (v:getY() - pl:getY()) ^ 2
    if M.kind(v) == "crusher" and d < dC then bestC, dC = v, d end
  end
  for _, v in ipairs(MC.near) do
    local k = M.kind(v)
    if k == "skip" then
      MC.renderSkip(v)
    elseif k == "crusher" then
      MC.renderCrusher(v, dt, v == bestC)
    elseif k == "loader" then
      local st = state(v)
      if v ~= mine and st.pose.boom and st.pose.boom ~= M.REST.boom then st.lift = st.pose.boom end
      MC.renderLoader(v, slots[v:getId()])
    elseif k == "excavator" then
      MC.renderExcavator(v, state(v).pose, slots[v:getId()])
    elseif k == "truck" then
      local st = state(v)
      local tilt, fire = truckTilt(st, now)
      if v ~= mine and st.remoteTilt then tilt = st.remoteTilt end
      if fire then
        if isClient() then sendClientCommand(pl, "TilterWreck", "dump", { vid = v:getId() }) else M.truckDump(v) end
        if v:getSquare() then getSoundManager():PlayWorldSound("DropSoilFromGravelBag", v:getSquare(), 0, 30, 1.0, false) end
        -- 30 Eki: dokulen yukun tozu (kasanin arkasi)
        local tfr = M.frame(v, TD.ground)
        if tfr then
          local rx, ry, rh = M.toWorld(tfr, { 0, 0.4, (TD.rear or -4) - 1.0 })
          dustAt(rx, ry, rh, nil, 6)
        end
      end
      st.tilt = tilt
      MC.renderTruck(v, tilt, slots[v:getId()])
    end
  end
end

local fuse = 0
Events.OnTick.Add(function()
  if fuse >= 3 then return end
  local ok, err = pcall(MC.tick)
  if ok then fuse = 0 return end
  fuse = fuse + 1
  print("[Collapse] machines error (" .. fuse .. "): " .. tostring(err))
end)


-- 10 Kas (Workshop DANKE: "isitmayi acinca hata"): vanilla isitici tusu (ISVehicleMenu.onToggleHeater) aracta Heater
-- parcasi olup olmadigina bakmadan klima panelini acar; panel getPartById("Heater"):getModData() ile coker. Makinelerin
-- betiginde artik Heater var (template = Heater); eski kayitta parcasi olmayan makinede tus sessizce yok sayilir.
local function wrapHeater()
  if not ISVehicleMenu or not ISVehicleMenu.onToggleHeater or ISVehicleMenu.twHeaterWrapped then return end
  ISVehicleMenu.twHeaterWrapped = true
  local orig = ISVehicleMenu.onToggleHeater
  ISVehicleMenu.onToggleHeater = function(playerObj, ...)
    local veh = playerObj and playerObj:getVehicle()
    if veh and TW.Machines.kind(veh) and not veh:getPartById("Heater") then return end
    return orig(playerObj, ...)
  end
end
if Events.OnGameStart then Events.OnGameStart.Add(wrapHeater) end

return MC
