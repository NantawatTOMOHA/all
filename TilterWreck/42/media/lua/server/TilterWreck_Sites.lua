-- Collapse (TilterWreck) - INSAAT ALANI MAKINELERI (30 Eki kullanici: "bu mod secildiginde bazi insaat bolgelerinde
-- bu araclar spawn noktasi olarak secilmeli"). Vanilla aracin dogma bolgelerinde insaat alani yok; haritanin zombi
-- bolgeleri (objects.lua, ZombiesType "ConstructionSite" - Muldraugh 61 alan) kullanilir. Oyuncunun cevresindeki
-- (S.RADIUS) alanlar 5 sn'de bir aranir; her alan BIR KEZ islenir (global ModData "TilterWreckSites"): sandbox
-- SiteMachines olasiligiyla 1-2 makine alanin bos, bina disi, zemini olan 3 x 5 karelik yerine dogar (vanilla meslek
-- araclari gibi addVehicleDebug, sonra anahtar dunyaya - addKeyToWorld). Tek oyunculu + sunucu; istemci calistirmaz.
-- 6 Kas SEHIR SAHALARI (kullanici: "makineler her sehirde mutlaka hepsi spawn olmali"): TownYards.lua'daki her sehir
-- noktasinin cevresine 9 makinenin hepsi dogar. Oyuncu yaklasinca; bos yer bulunamayan makine sonraki taramada denenir,
-- kayda (ModData) her makine ayri yazilir: eski kayitlarda da calisir, yarim kalmaz.
require "TilterWreck/Core"
require "TilterWreck/TownYards"

if isClient() then return end

local TW = TilterWreck
local S = {}
TW.SiteSpawn = S
local floor = math.floor

-- makine + agirlik (yikim / tasima isinin cekirdegi sik, ozel makineler nadir)
S.LIST = { { "Base.TW_Excavator", 22 }, { "Base.TW_WheelLoader", 18 }, { "Base.TW_DumpTruck", 18 }, { "Base.TW_Bulldozer", 14 },
  { "Base.TW_SkidSteer", 12 }, { "Base.TW_RubbleSkip", 10 }, { "Base.TW_WreckingCrane", 8 }, { "Base.TW_HighReach", 4 }, { "Base.TW_MobileCrusher", 2 } }
S.SCAN_MS = 5000
S.RADIUS = 60
S.STEP = 12
S.TRIES = 60          -- alan basina aday kare
S.NEAR = 12           -- oyuncunun dibinde dogmasin
S.YARD_SEE = 90       -- oyuncu sahaya bu kadar yaklasinca (kare)
S.YARD_PER_SCAN = 3   -- tarama basina en cok bu kadar makine (takilma olmasin)
S.YARD_TRIES = 90     -- makine basina aday kare
S.YARD_GIVEUP = 60    -- sahada bu kadar taramada (5 sn arayla) hic yer bulunamazsa kalan makinelerden vazgecilir
S.YARD_GAP = 7        -- makineler arasi en az uzaklik (kare; park yerleri 3 kare arayla)

local function data() return ModData.getOrCreate("TilterWreckSites") end

--- 31 Eki: ayni alanda ayni makine iki kez dogmaz (ayni turden iki makinenin kol / kasa pozu ortak cizilir - README
--- Bilinen sinirlar); yukleyen makinenin (ekskavator / yukleyiciler) yanina cogunlukla damperli kamyon
S.LOADS = { ["Base.TW_Excavator"] = true, ["Base.TW_WheelLoader"] = true, ["Base.TW_SkidSteer"] = true, ["Base.TW_HighReach"] = true }
function S.pick(have)
  have = have or {}
  local first = have[1]
  if first and S.LOADS[first] and ZombRand(100) < 65 then
    local dup = false
    for _, h in ipairs(have) do if h == "Base.TW_DumpTruck" then dup = true end end
    if not dup then return "Base.TW_DumpTruck" end
  end
  local tot = 0
  local function used(n) for _, h in ipairs(have) do if h == n then return true end end return false end
  for _, e in ipairs(S.LIST) do if not used(e[1]) then tot = tot + e[2] end end
  if tot <= 0 then return S.LIST[1][1] end
  local r = ZombRand(tot)
  for _, e in ipairs(S.LIST) do
    if not used(e[1]) then
      r = r - e[2]
      if r < 0 then return e[1] end
    end
  end
  return S.LIST[1][1]
end

--- (x, y) ortali (2 ax + 1) x (2 ay + 1) kare bos mu: zemin var, kati / agac / bina / arac yok
function S.freeBox(cell, x, y, ax, ay)
  for dx = -ax, ax do
    for dy = -ay, ay do
      local sq = cell:getGridSquare(x + dx, y + dy, 0)
      if not sq or not sq:getFloor() or sq:isSolid() or sq:isSolidTrans() or sq:getBuilding() or sq:getTree() or sq:getVehicleContainer() then return false end
    end
  end
  return true
end
--- 3 x 5 (yatay: 5 x 3)
function S.free(cell, x, y, horiz)
  return S.freeBox(cell, x, y, horiz and 2 or 1, horiz and 1 or 2)
end

--- oyuncularin cevresindeki insaat alanlari (Zone listesi, tekrarsiz)
function S.zonesNear(pls)
  local mg = getWorld():getMetaGrid()
  local out, seen = {}, {}
  for _, p in ipairs(pls) do
    local px, py = floor(p:getX()), floor(p:getY())
    for gx = px - S.RADIUS, px + S.RADIUS, S.STEP do
      for gy = py - S.RADIUS, py + S.RADIUS, S.STEP do
        local zs = mg:getZonesAt(gx, gy, 0)
        for i = 0, (zs and zs:size() or 0) - 1 do
          local z = zs:get(i)
          if z:getType() == "ZombiesType" and z:getName() == "ConstructionSite" then
            local k = z:getX() .. "," .. z:getY()
            if not seen[k] then seen[k] = true; out[#out + 1] = { z = z, k = k } end
          end
        end
      end
    end
  end
  return out
end

local function nearPlayer(pls, x, y)
  for _, p in ipairs(pls) do
    if (p:getX() - x) ^ 2 + (p:getY() - y) ^ 2 < S.NEAR * S.NEAR then return true end
  end
  return false
end

--- dogan makineye anahtar (dunyaya) ve yakit
local function outfit(veh)
  pcall(function() veh:addKeyToWorld() end)
  -- depo: dogal dogma gibi yari dolu (addVehicleDebug yakit koymaz) - surulebilsin
  pcall(function()
    local tank = veh:getPartById("GasTank")
    local cap = tank and tank:getContainerCapacity()
    if cap and cap > 0 and tank:getContainerContentAmount() < cap * 0.2 then
      tank:setContainerContentAmount(cap * (0.3 + ZombRand(50) / 100))
    end
  end)
end

--- saha icin bos yer: YALNIZ sahanin dikdortgenleri (yard.areas: insaat alani / otoparkin park yerleri) icinde,
--- alan buyuklugune gore secilir. 14 Kas: eski surum arama yaricapini 40 kare buyutup sehir ortasina (Ekron) tasiyordu.
--- once makine boyu (7 x 11), olmazsa dar yer (3 x 5). donus: x, y, yatay mi
function S.yardAreas(yard)
  if yard.areas then return yard.areas end
  local r = yard.r or 16
  return { { yard.x - r, yard.y - r, yard.x + r, yard.y + r } }
end
function S.yardSpot(cell, yard, rec, pls)
  local areas = S.yardAreas(yard)
  local tot = 0
  for _, a in ipairs(areas) do tot = tot + (a[3] - a[1] + 1) * (a[4] - a[2] + 1) end
  if tot <= 0 then return nil end
  for i = 1, S.YARD_TRIES do
    local pick, area = ZombRand(tot), areas[1]
    for _, a in ipairs(areas) do
      pick = pick - (a[3] - a[1] + 1) * (a[4] - a[2] + 1)
      if pick < 0 then area = a; break end
    end
    local x, y = area[1] + ZombRand(area[3] - area[1] + 1), area[2] + ZombRand(area[4] - area[2] + 1)
    -- park yeri seridi uzun kenarina dizilir
    local w, h = area[3] - area[1], area[4] - area[2]
    local horiz = (w == h) and (ZombRand(2) == 0) or (w > h)
    local far = true
    for _, u in ipairs(rec.pos) do
      if math.abs(u[1] - x) < S.YARD_GAP and math.abs(u[2] - y) < S.YARD_GAP then far = false; break end
    end
    if far and not nearPlayer(pls, x, y) then
      local roomy = i <= S.YARD_TRIES * 0.7
      local a, b = roomy and 3 or 1, roomy and 5 or 2
      if S.freeBox(cell, x, y, horiz and b or a, horiz and a or b) then return x, y, horiz end
      if not roomy and S.freeBox(cell, x, y, horiz and a or b, horiz and b or a) then return x, y, not horiz end
    end
  end
  return nil
end

--- sehir sahasi: eksik makineleri dogur. donus: hepsi tamam mi
function S.yard(yard, pls)
  local d = data()
  local key = "yard:" .. yard.n
  local rec = d[key]
  if type(rec) ~= "table" then rec = { pos = {} }; d[key] = rec end
  if rec.done then return true end
  local cell = getCell()
  if not cell:getGridSquare(yard.x, yard.y, 0) then return false end
  local made, missing = 0, 0
  for _, e in ipairs(S.LIST) do
    local name = e[1]
    if not rec[name] then
      missing = missing + 1
      if made < S.YARD_PER_SCAN then
        local x, y, horiz = S.yardSpot(cell, yard, rec, pls)
        if x then
          local dir = horiz and (ZombRand(2) == 0 and IsoDirections.E or IsoDirections.W) or (ZombRand(2) == 0 and IsoDirections.N or IsoDirections.S)
          local veh = addVehicleDebug(name, dir, nil, cell:getGridSquare(x, y, 0))
          if veh then
            made = made + 1
            missing = missing - 1
            rec[name] = true
            rec.pos[#rec.pos + 1] = { x, y }
            outfit(veh)
            if TW.log then TW.log("sehir sahasi " .. yard.n .. ": " .. name .. " @" .. x .. "," .. y) end
          end
        end
      end
    end
  end
  if missing > 0 and made == 0 then
    rec.fail = (rec.fail or 0) + 1
    if rec.fail >= S.YARD_GIVEUP then
      rec.done = true
      if TW.log then TW.log("sehir sahasi " .. yard.n .. ": " .. missing .. " makineye yer yok, birakildi") end
    end
  end
  if missing == 0 then rec.done = true end
  return missing == 0
end

--- oyuncunun yaklastigi sahalar
function S.yards(pls)
  local list = TW.TownYards or {}
  for _, yard in ipairs(list) do
    for _, p in ipairs(pls) do
      if math.abs(p:getX() - yard.x) < S.YARD_SEE and math.abs(p:getY() - yard.y) < S.YARD_SEE then
        S.yard(yard, pls)
        break
      end
    end
  end
end

--- bir alani isle: donus "done" (bir daha bakilmaz) ya da nil (alan henuz yuklu degil)
function S.site(zone, pls)
  local cell = getCell()
  local x0, y0, w, h = zone:getX(), zone:getY(), zone:getWidth(), zone:getHeight()
  if not cell:getGridSquare(floor(x0 + w / 2), floor(y0 + h / 2), 0) then return nil end
  local chance = TW.sandbox("SiteMachines", 60)
  if ZombRand(100) >= chance then return "done" end
  local want = 1 + (ZombRand(100) < 35 and 1 or 0)
  local made, used, names = 0, {}, {}
  for _ = 1, S.TRIES do
    if made >= want then break end
    local x, y = x0 + 2 + ZombRand(math.max(1, w - 4)), y0 + 2 + ZombRand(math.max(1, h - 4))
    local horiz = ZombRand(2) == 0
    local far = true
    for _, u in ipairs(used) do if math.abs(u[1] - x) < 6 and math.abs(u[2] - y) < 6 then far = false end end
    if far and not nearPlayer(pls, x, y) and S.free(cell, x, y, horiz) then
      local dir = horiz and (ZombRand(2) == 0 and IsoDirections.E or IsoDirections.W) or (ZombRand(2) == 0 and IsoDirections.N or IsoDirections.S)
      local name = S.pick(names)
      local veh = addVehicleDebug(name, dir, nil, cell:getGridSquare(x, y, 0))
      if veh then
        made = made + 1
        used[#used + 1] = { x, y }
        names[#names + 1] = name
        outfit(veh)
        if TW.log then TW.log("insaat alani " .. x0 .. "," .. y0 .. ": " .. name .. " @" .. x .. "," .. y) end
      end
    end
  end
  return "done"
end

local function players()
  local t = {}
  if isServer() then
    local l = getOnlinePlayers()
    for i = 0, (l and l:size() or 0) - 1 do t[#t + 1] = l:get(i) end
  else
    for i = 0, getNumActivePlayers() - 1 do
      local p = getSpecificPlayer(i)
      if p and not p:isDead() then t[#t + 1] = p end
    end
  end
  return t
end

function S.scan()
  if not TW.sandbox("BulldozerSpawn", true) then return end
  local pls = players()
  if #pls == 0 then return end
  if TW.sandbox("TownYards", true) then S.yards(pls) end
  if TW.sandbox("SiteMachines", 60) <= 0 then return end
  local d = data()
  for _, e in ipairs(S.zonesNear(pls)) do
    if not d[e.k] and S.site(e.z, pls) == "done" then d[e.k] = true end
  end
end

local nextT = 0
Events.OnTick.Add(function()
  local now = getTimestampMs()
  if now < nextT then return end
  nextT = now + S.SCAN_MS
  local ok, err = pcall(S.scan)
  if not ok then print("[Collapse] site machines error: " .. tostring(err)) end
end)

return S
