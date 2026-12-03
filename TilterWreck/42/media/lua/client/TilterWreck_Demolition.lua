-- Collapse (TilterWreck) - yikim sarji / tetikleyici elde: en yakin binanin destek noktalari (Demolish.supportPoints)
-- zeminde isaretlenir - turuncu = bos, yesil = sarj konmus. Sarj vanilla tuzak gibi oyuncunun durdugu kareye konur
-- (envanter > Place), kumandaya baglanir (Link to), tetikleyiciden patlatilir. Destek noktalarinin 3/4'u sarjliysa bina
-- sira sira tamamen yikilir. Durum oyuncunun ustunde yazar (sayi degisince).
-- 30 Eki: el aleti elde (Tools.lua) yalniz yapi durumu yazar (tek oyunculu: sayac sunucuda).
-- 31 Eki: el aleti elde yakindaki duvarlar tasiyici (turuncu) / bolme (yesil) diye boyanir (MP'de de).
require "TilterWreck/Demolish"
require "TilterWreck/Tools"

local TW = TilterWreck
local O = { lit = {}, key = nil, got = -1, tick = 0 }
TW.Overlay = O

local DETONATOR = "TilterWreck.Detonator"

local function holding(pl)
  local h = pl:getPrimaryHandItem()
  local t = h and h:getFullType()
  return TW.isChargeType(t) or t == DETONATOR
end

local function unlight()
  for _, f in ipairs(O.lit) do f:setHighlighted(false) end
  O.lit = {}
end

--- noktanin 3x3 cevresinde yerlestirilmis sarj (IsoTrap) var mi
local function charged(cell, p)
  for dx = -1, 1 do
    for dy = -1, 1 do
      local s = cell:getGridSquare(p.x + dx, p.y + dy, p.z)
      local objs = s and s:getObjects()
      if objs then
        for i = 0, objs:size() - 1 do
          local o = objs:get(i)
          if instanceof(o, "IsoTrap") then
            local it = o:getItem()
            if it and TW.isChargeType(it:getFullType()) then return true end
          end
        end
      end
    end
  end
  return false
end

--- yapi durumu yazisi: zemin kati tasiyici kirik / esik, anahtar nokta kirik / esik (TW.structure)
function TW.structureNote(def)
  local ss = TW.structure(def)
  local t = getText("IGUI_TW_BrokenWalls") .. " " .. math.floor(ss.lost) .. " / " .. math.ceil(ss.lim - 1e-6)
  if ss.keyN > 0 then t = t .. ", " .. getText("IGUI_TW_KeyPoints") .. " " .. ss.keyLost .. " / " .. ss.keyNeed end
  return t
end

--- 30 Eki: el aleti (kirici / levye / salumo) elde: destek noktasi yok, yalniz yapi durumu (kirik duvar / kararsizlik)
local function damageNote(pl, def, key)
  local now = getTimestampMs()
  if key == O.key and now < (O.dmgT or 0) then return end
  O.dmgT = now + 3000
  local st = TW.unstable and TW.unstable[key]
  local dmg
  if st then dmg = getText("IGUI_TW_Unstable") .. " " .. math.floor(st.hits) .. " / " .. st.need
  elseif TW.sandbox("UnstableWalls", 7) > 0 then dmg = TW.structureNote(def) end
  if dmg and (key ~= O.key or dmg ~= O.dmg) then
    pl:setHaloNote(dmg, st and 255 or 230, st and 120 or 200, st and 60 or 120, 300)
  end
  O.key, O.dmg = key, dmg
end

--- 31 Eki: el aleti elde - oyuncunun katinda WALL_R kare icindeki duvarlar tasiyiciligina gore boyanir: yesil = bolme
--- (TW.edgeWeight 0.25, sokmek binayi zorlamaz), turuncu = tasiyici (1). Kose duvari (iki yuz) tek nesne: biri
--- tasiyiciysa turuncu. Cit boyanmaz.
local WALL_R = 6
local function lightWalls(pl)
  local cell = getCell()
  local px, py, z = math.floor(pl:getX()), math.floor(pl:getY()), math.floor(pl:getZ())
  local w = {}
  local order = {}
  for x = px - WALL_R, px + WALL_R do
    for y = py - WALL_R, py + WALL_R do
      local s = cell:getGridSquare(x, y, z)
      if s then
        for _, side in ipairs({ "N", "W" }) do
          local o, info, name = TW.findWall(s, side)
          if o and not info.fence then
            local k = TW.edgeWeight({ x = x, y = y, z = z, side = side, sprite = name })
            if w[o] == nil then order[#order + 1] = o end
            w[o] = math.max(w[o] or 0, k)
          end
        end
      end
    end
  end
  for _, o in ipairs(order) do
    if w[o] < 1 then o:setHighlightColor(0.3, 1.0, 0.4, 0.55) else o:setHighlightColor(1.0, 0.5, 0.15, 0.55) end
    o:setHighlighted(true, false)
    O.lit[#O.lit + 1] = o
  end
end
TW.lightWalls = lightWalls

local function refresh(pl)
  unlight()
  local tool = not holding(pl) and TW.toolFor(pl:getPrimaryHandItem())
  if not holding(pl) and not tool then O.key = nil; return end
  local x, y, z = math.floor(pl:getX()), math.floor(pl:getY()), math.floor(pl:getZ())
  local def = TW.defNear(x, y, z, 8) or (z > 0 and TW.defNear(x, y, 0, 8)) or nil
  if not def or TW.isRazed(def) then O.key = nil; return end
  if tool then
    -- 13 Kas: sandbox HandTools kapaliyken levye duvar kirmaz - boyama / yazi da yok; Mod Ayarlari > Appearance
    if not TW.sandbox("HandTools", true) then O.key = nil; return end
    if not TW.showWallColors or TW.showWallColors() then lightWalls(pl) end
    if not isClient() and (not TW.showStatusText or TW.showStatusText()) then damageNote(pl, def, TW.defKey(def)) end
    return
  end
  local pts = TW.supportPoints(def)
  if #pts == 0 then return end
  local cell = getCell()
  local got = 0
  for _, p in ipairs(pts) do
    local s = cell:getGridSquare(p.x, p.y, p.z)
    local fl = s and s:getFloor()
    if fl then
      local ok = charged(cell, p)
      if ok then got = got + 1 end
      local here = x == p.x and y == p.y and z == p.z
      if ok then fl:setHighlightColor(0.25, 1.0, 0.35, 0.9)
      elseif here then fl:setHighlightColor(1.0, 0.9, 0.2, 1.0)
      else fl:setHighlightColor(1.0, 0.45, 0.1, 0.85) end
      fl:setHighlighted(true, false)
      O.lit[#O.lit + 1] = fl
    end
  end
  local key = TW.defKey(def)
  -- 29 Eki: yapi durumu (kirik duvar kenari / kararsizlik esigi) - tek oyunculuda; 3 sn'de bir sayilir
  local now = getTimestampMs()
  local dmg = O.dmg
  if not isClient() and (key ~= O.key or now >= (O.dmgT or 0)) then
    O.dmgT = now + 3000
    local st = TW.unstable and TW.unstable[key]
    if st then dmg = getText("IGUI_TW_Unstable") .. " " .. math.floor(st.hits) .. " / " .. st.need
    elseif TW.sandbox("UnstableWalls", 7) > 0 then dmg = TW.structureNote(def)
    else dmg = nil end
  end
  if key ~= O.key or got ~= O.got or dmg ~= O.dmg then
    O.key, O.got, O.dmg = key, got, dmg
    local need = TW.chargesNeeded(pts, not isClient() and def or nil)
    local done = got >= need
    pl:setHaloNote(getText("IGUI_TW_SupportPoints") .. " " .. got .. " / " .. #pts .. " - " .. getText("IGUI_TW_ChargesNeeded") .. " " .. need ..
      (dmg and ("  |  " .. dmg) or ""), done and 90 or 255, done and 255 or 170, done and 110 or 60, 350)
  end
end

local function onTick()
  O.tick = O.tick + 1
  if O.tick % 15 ~= 0 then return end
  local pl = getPlayer()
  if not pl then return end
  local ok, err = pcall(refresh, pl)
  if not ok then
    unlight()
    TW.log("isaret hatasi: " .. tostring(err))
  end
end
Events.OnTick.Add(onTick)

-- 13 Kas (Workshop SpikesXX1: "show integrity icin ac/kapa tusu"): Mod Ayarlari > Appearance kisayolu (varsayilan yok)
local function onKey(k)
  if not TW.overlayKey or k == 0 or k ~= TW.overlayKey() then return end
  local pl = getPlayer()
  if not pl or not TW.toggleOverlay then return end
  local on = TW.toggleOverlay()
  unlight()
  O.key = nil
  pl:setHaloNote(getText(on and "IGUI_TW_OverlayOn" or "IGUI_TW_OverlayOff"), 220, 220, 200, 200)
end
Events.OnKeyPressed.Add(onKey)
