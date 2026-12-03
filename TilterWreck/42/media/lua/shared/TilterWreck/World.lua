-- Collapse (TilterWreck) - oyun dunyasi: duvar bulma / kirma (sunucu ya da tek oyunculu), fizik icin dunya sorgulari.
require "TilterWreck/Core"
require "TilterWreck/Fracture"

local TW = TilterWreck
local D = TW.Data
local floor = math.floor

-- ---------- MP koruma (9 Kas, Workshop Minidoracat: "safehouse / sahiplik denetimi yok") ----------
-- Vanilla balyoz gibi: sunucuda, oyuncunun uyesi olmadigi safehouse'un karesi kirilmaz (SafeHouse.isSafeHouse(kare,
-- kullanici, true) uye olmayana safehouse dondurur - javap; DisableSafehouseWhenPlayerConnected kurali orada).
-- Sahibi bilinmeyen patlama (boru bombasi, fitil, sarj) HICBIR safehouse karesine dokunmaz. Tek oyunculuda safehouse yok.
-- Kenar iki kareyi ayirir: iki yani da denetlenir (safehouse'un dogu / guney dis duvari disaridaki karede durur).
local function edgeOther(sq, side)
  if not sq then return nil end
  if side == "N" then return getCell():getGridSquare(sq:getX(), sq:getY() - 1, sq:getZ()) end
  if side == "W" then return getCell():getGridSquare(sq:getX() - 1, sq:getY(), sq:getZ()) end
  return nil
end
function TW.privileged(pl)
  local role = pl and pl.getRole and pl:getRole()
  return role ~= nil and Capability ~= nil and Capability.UseBuildCheat ~= nil and role:hasCapability(Capability.UseBuildCheat) == true
end
local function guardOn() return isServer() and SafeHouse ~= nil end
--- sunucuda en az bir safehouse var mi (bos listede her kare serbest - cokme dongulerinde ucuz cikis)
local function anySafehouse()
  local l = SafeHouse.getSafehouseList and SafeHouse.getSafehouseList()
  return l == nil or l:size() > 0
end
--- oyuncu (pl) bu karede / kenarda kirabilir mi. pl nil = sahipsiz patlama
function TW.mayBreak(sq, pl, side)
  if not guardOn() or not sq or not anySafehouse() then return true end
  if pl and TW.privileged(pl) then return true end
  for _, s in ipairs({ sq, side and edgeOther(sq, side) or false }) do
    if s then
      if pl then
        if SafeHouse.isSafeHouse(s, pl:getUsername(), true) ~= nil then return false end
      elseif SafeHouse.getSafeHouse(s) ~= nil then
        return false
      end
    end
  end
  return true
end
-- 19 Kas (Workshop Minidoracat, 15 Kas testi: "denetim yalniz hedef karede; yan karelere yayilan etkiler safehouse'a
-- giriyor"): denetim ALT SEVIYE islevlerde de yapilir (TW.damageWall, TW.removeWall, TW.collapseSquare / collapseRoof,
-- merdiven / ezilme, cok kareli esyalar, yikim dongusu) -> bugunku ve gelecekteki her yol kapsanir.
-- TW.actor = istegi su an isleyen oyuncu (sunucu komutu / zamanli eylem); bos ise etki sahipsiz sayilir (patlama,
-- gecikmeli cokme, kararsiz bina) ve HICBIR safehouse karesine dokunmaz. Uye kendi safehouse'unda kirabilir.
TW.actor = nil
function TW.allowed(sq, side) return TW.mayBreak(sq, TW.actor, side) end
--- fn'i oyuncu baglaminda calistir (onceki baglam geri yuklenir). pcall yok (Kahlua yakalanan hatayi da loglar); hata
--- olursa baglam her tick basinda sifirlanir (Server.lua / Client tick) - baska bir etkiye sizmaz
function TW.asActor(pl, fn, ...)
  local prev, prevId = TW.actor, TW.actorId
  TW.actor = pl
  TW.actorId = pl and pl.getOnlineID and pl:getOnlineID() or prevId
  local a, b = fn(...)
  TW.actor, TW.actorId = prev, prevId
  return a, b
end
Events.OnTick.Add(function() TW.actor = nil end)

--- dikdortgen (x0..x1, y0..y1) bir safehouse ile kesisiyor mu (yikim sarji: butun bina)
function TW.safehouseIn(x0, y0, x1, y1)
  if not guardOn() then return false end
  local l = SafeHouse.getSafehouseList()
  for i = 0, (l and l:size() or 0) - 1 do
    local h = l:get(i)
    local hx, hy = h:getX(), h:getY()
    if hx <= x1 and hx + h:getW() - 1 >= x0 and hy <= y1 and hy + h:getH() - 1 >= y0 then return true end
  end
  return false
end

-- ---------- duvar nesnesi ----------
local function spriteName(obj)
  local s = obj and obj.getSprite and obj:getSprite()
  return s and s:getName() or nil
end
TW.spriteName = spriteName

--- karede side ("N" | "W") yuzu olan duvar nesnesi + veri satiri
function TW.findWall(sq, side)
  if not sq then return nil end
  local objs = sq:getObjects()
  for i = objs:size() - 1, 0, -1 do
    local o = objs:get(i)
    local name = spriteName(o)
    local info = TW.wallInfo(name)
    if info and not info.overlay and not info.pane and not info.leaf then
      if (side == "N" and info.faceN ~= nil) or (side == "W" and info.faceW ~= nil) then return o, info, name end
    end
  end
  return nil
end

--- 9 Kas (Workshop: "bahce / kontrol noktasi kapilari kirilmiyor"): cerceve duvari OLMAYAN kenardaki kapi kanadi
--- (cit kapisi, cift kanatli bahce kapisi). findWall kanadi saymaz (cerceveli kapida kanat duvarla birlikte gider);
--- arac carpmasi ve sunucu kirma istegi kenarda duvar yoksa kanadi kirar.
function TW.findLeaf(sq, side)
  if not sq then return nil end
  local objs = sq:getObjects()
  for i = objs:size() - 1, 0, -1 do
    local o = objs:get(i)
    local name = spriteName(o)
    local info = TW.wallInfo(name)
    -- 13 Kas (Workshop GoofBall: "arac tugla duvari yikiyor ama cam panelde duruyor"): cercevesiz vitrin cami da kanat gibi
    if info and (info.leaf or info.pane) and ((side == "N" and info.faceN ~= nil) or (side == "W" and info.faceW ~= nil)) then return o, info, name end
  end
  return nil
end
--- duvar, yoksa cercevesiz kanat
function TW.findBreakable(sq, side)
  local o, info, name = TW.findWall(sq, side)
  if o then return o, info, name end
  return TW.findLeaf(sq, side)
end

local function edgeMatches(o, side)
  local north = side == "N"
  if instanceof(o, "IsoWindow") or instanceof(o, "IsoDoor") or instanceof(o, "IsoCurtain") or instanceof(o, "IsoBarricade") then
    return o:getNorth() == north
  end
  if instanceof(o, "IsoThumpable") and (o:isDoor() or o:isWindow()) then return o:getNorth() == north end
  local name = spriteName(o)
  if not name then return false end
  local props = o:getSprite():getProperties()
  if north then return props:has("attachedN") or props:has("WallOverlay") and TW.wallInfo(name) and TW.wallInfo(name).faceN ~= nil end
  return props:has("attachedW") or props:has("WallOverlay") and TW.wallInfo(name) and TW.wallInfo(name).faceW ~= nil
end

--- kenara bagli nesneler (pencere, kapi, perde, tahta barikat, duvar ustu esyalar, boya / kagit katmanlari)
function TW.edgeObjects(sq, side, wall)
  local out = {}
  local objs = sq:getObjects()
  for i = 0, objs:size() - 1 do
    local o = objs:get(i)
    if o ~= wall and edgeMatches(o, side) then out[#out + 1] = o end
  end
  return out
end

-- 28 Eki (C.58 resim): duvarin OBUR yuzune asili nesneler komsu karede durur - W kenarinin obur yani (x-1, y) karesi,
-- orada attachedE / curtainE; N kenarininki (x, y-1), attachedS / curtainS (perde, ust mutfak dolabi, raf, tablo).
-- Duvar gidince havada kaliyorlardi. Kap icerigi yere dokulur (kirilganliga gore), buyuk olanlar kendi rengiyle parcalanir.
local FAR = { W = { -1, 0, "attachedE", "curtainE" }, N = { 0, -1, "attachedS", "curtainS" } }
local function bigThing(name, o)
  return TW.furnInfo(name) or o:getContainer() ~= nil or string.find(name, "fixtures", 1, true) or string.find(name, "furniture", 1, true)
    or string.find(name, "appliances", 1, true)
end

-- ---------- cok kareli nesneler (29 Eki, C.61-63: "dolaplarin yarisi kaliyor") ----------
-- 2 kareli gardirop / buzdolabi / tezgah / yatak ayri karelerde ayri IsoObject'tir (sprite izgarasi). Biri parcalaninca
-- obur parcalari havada kaliyordu. Kaldirmadan ONCE izgara esleri toplanir (kaldirilan nesnenin izgarasi okunamaz),
-- sonra onlar da icindekileri dokerek parcalanir.
local mateList = nil
function TW.gridMates(o)
  if not o or not o.hasSpriteGrid or not o:hasSpriteGrid() then return nil end
  mateList = mateList or ArrayList.new()
  mateList:clear()
  local l = o:getSpriteGridObjectsExcludingSelf(mateList)
  if not l or l:size() == 0 then return nil end
  local out = {}
  for i = 0, l:size() - 1 do
    local m = l:get(i)
    local s = m and m:getSquare()
    if s then out[#out + 1] = { s = s, o = m } end
  end
  return #out > 0 and out or nil
end

--- toplanan izgara eslerini parcala (icindekiler kendi karelerine, kirilganliga gore)
function TW.smashMates(mates, factor)
  if not mates then return 0 end
  for _, e in ipairs(mates) do
    local s, o = e.s, e.o
    -- 19 Kas: dolabin / tezgahin safehouse icindeki esi kalir (icerigi dokulmez)
    if not TW.allowed(s) then o = nil end
    if o then
    local name = spriteName(o)
    local c = o:getContainer()
    if c then
      local items = c:getItems()
      for i = items:size() - 1, 0, -1 do
        local it = items:get(i)
        c:Remove(it)
        if TW.dropItem then TW.dropItem(s, it, factor or 0.6) end
      end
    end
    s:transmitRemoveItemFromSquare(o)
    TW.recalc(s)
    if name and TW.dispatch then
      TW.dispatch({ kind = "furn", x = s:getX(), y = s:getY(), z = s:getZ(), sprite = name,
        info = TW.furnInfo(name) or (string.find(name, "appliances", 1, true) and { mat = "metal", r = 0.75, g = 0.75, b = 0.72 }) or { mat = "wood", r = 0.55, g = 0.45, b = 0.35 },
        vx = (ZombRand(100) - 50) / 40, vy = 0, vz = (ZombRand(100) - 50) / 40, seed = ZombRand(1, 2000000000), count = 4 })
    end
    end
  end
  return #mates
end

--- duvara asili nesneyi kaldir: icindekiler yere, buyukse parca olayi
local function dropAttached(s, o)
  local mates = TW.gridMates(o)
  local name = spriteName(o)
  local c = o:getContainer()
  if c then
    local items = c:getItems()
    for i = items:size() - 1, 0, -1 do
      local it = items:get(i)
      c:Remove(it)
      if TW.dropItem then TW.dropItem(s, it, 1) end
    end
  end
  s:transmitRemoveItemFromSquare(o)
  if name and TW.dispatch and not instanceof(o, "IsoCurtain") and bigThing(name, o) then
    TW.dispatch({ kind = "furn", x = s:getX(), y = s:getY(), z = s:getZ(), sprite = name, info = TW.furnInfo(name) or { mat = "wood", r = 0.6, g = 0.55, b = 0.5 },
      vx = 0, vy = 0, vz = 0, seed = ZombRand(1, 2000000000), count = 4 })
  end
  TW.smashMates(mates, 1)
end
TW.dropAttached = dropAttached

--- kenarin obur yanindaki (komsu karedeki) perde / asili nesneler
function TW.farObjects(sq, side)
  local f = FAR[side]
  local out = {}
  local s = getCell():getGridSquare(sq:getX() + f[1], sq:getY() + f[2], sq:getZ())
  if not s then return out, nil end
  local objs = s:getObjects()
  for i = 0, objs:size() - 1 do
    local o = objs:get(i)
    local spr = o.getSprite and o:getSprite()
    local p = spr and spr:getProperties()
    if p and (p:has(f[3]) or p:has(f[4])) and not instanceof(o, "IsoWorldInventoryObject") then out[#out + 1] = o end
  end
  return out, s
end

--- DUVARI KIR (tek oyunculu ya da sunucu): nesneyi kaldir / kose duvarinda kalan yarisi yerine konur.
--- Kenardaki kapi kanadi / pencere cami verimizde varsa onlar da kendi dokusuyla parcalanir (extra).
--- donus: { sprite, info, window, door, extra = { { sprite = ad }, ... } } ya da nil
function TW.removeWall(sq, side)
  -- 19 Kas: safehouse denetimi burada da (yan karelere yayilan her yol buradan gecer)
  if not sq or not TW.allowed(sq, side) then return nil end
  local wall, info, name = TW.findWall(sq, side)
  if wall and info.faceN ~= nil and info.faceW ~= nil then
    -- 19 Kas (Minidoracat: walls_exterior_wooden_02_2): kose verisi olmayan iki yuzlu nesne butunuyle gider -> OBUR yuz
    -- de denetlenir; o yuz safehouse'a bakiyorsa hic kirilmaz
    local keep0 = (side == "N") and info.cornerW or info.cornerN
    if not keep0 and not TW.allowed(sq, side == "N" and "W" or "N") then return nil end
  end
  if not wall then
    -- cercevesiz kanat (cit kapisi): yalniz kanat gider, kenardaki diger nesneler kalir
    local leaf, li, ln = TW.findLeaf(sq, side)
    if not leaf then return nil end
    TW.claim(sq, side)
    sq:transmitRemoveItemFromSquare(leaf)
    TW.recalc(sq)
    return { sprite = ln, info = li, window = li.pane == true, door = not li.pane, extra = {}, leafOnly = true }
  end
  local out = { sprite = name, info = info, window = info.window, door = info.door, extra = {} }
  TW.claim(sq, side)
  for _, o in ipairs(TW.edgeObjects(sq, side, wall)) do
    if instanceof(o, "IsoWindow") then out.window = true end
    if instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor()) then out.door = true end
    local en = spriteName(o)
    local ei = TW.wallInfo(en)
    if ei and (ei.pane or ei.leaf) and ((side == "N" and ei.faceN ~= nil) or (side == "W" and ei.faceW ~= nil)) then
      out.extra[#out.extra + 1] = { sprite = en }
      sq:transmitRemoveItemFromSquare(o)
    elseif ei or instanceof(o, "IsoWindow") or instanceof(o, "IsoDoor") or instanceof(o, "IsoCurtain") or instanceof(o, "IsoBarricade") then
      sq:transmitRemoveItemFromSquare(o)
    else
      dropAttached(sq, o)      -- bu yuze asili dolap / raf: icindekiler yere
    end
  end
  -- 13 Kas (Workshop DANKE: "ciftlik citinde yalniz kazik kiriliyor, tel kaliyor"): ayni kenardaki kenar engeli (tel,
  -- korkuluk) duvar / kazikla birlikte gider
  if TW.obstacleSet then
    local objs = sq:getObjects()
    for i = objs:size() - 1, 0, -1 do
      local o = objs:get(i)
      local n = spriteName(o)
      local st = n and o ~= wall and TW.obstacleSet(n)
      if st and st.edge and not TW.wallInfo(n) and TW.edgeFaces(o:getSprite():getProperties(), side) then
        sq:transmitRemoveItemFromSquare(o)
      end
    end
  end
  local far, fsq = TW.farObjects(sq, side)
  for _, o in ipairs(far) do dropAttached(fsq, o) end
  local keep = (side == "N") and info.cornerW or info.cornerN
  if keep and info.faceN ~= nil and info.faceW ~= nil then
    -- kose: vanilla ISDestroyStuffAction gibi kalan tek yan sprite'i ayni siraya koy
    local idx = wall:getObjectIndex()
    local objNew = IsoObject.getNew(sq, keep, keep, false)
    sq:transmitRemoveItemFromSquare(wall)
    if objNew then sq:transmitAddObjectToSquare(objNew, idx) end
  else
    sq:transmitRemoveItemFromSquare(wall)
  end
  TW.recalc(sq)
  -- pencere kirildiysa kenarin iki yanina vanilla kirik cam (uzerine basan yaralanir)
  if out.window then
    local other = getCell():getGridSquare(sq:getX() - (side == "W" and 1 or 0), sq:getY() - (side == "N" and 1 or 0), sq:getZ())
    for _, s in ipairs({ sq, other }) do
      if s and not s:getBrokenGlass() then
        local g = s:addBrokenGlass()
        if g and isServer() then g:transmitCompleteItemToClients() end
      end
    end
  end
  return out
end

-- ---------- mobilya ----------
--- karedeki kati tasinabilir mobilya nesneleri (veride olanlar)
function TW.findFurniture(sq)
  local out = {}
  if not sq then return out end
  local objs = sq:getObjects()
  for i = objs:size() - 1, 0, -1 do
    local o = objs:get(i)
    local name = spriteName(o)
    local info = TW.furnInfo(name)
    if info then out[#out + 1] = { obj = o, info = info, name = name } end
  end
  return out
end

-- ---------- sokak engelleri + agaclar (9 Kas, Workshop: "agac, direk, tabela kirilmiyor") ----------
-- Mobilya verisine girmeyen (tasinamaz, "araci durdurur") sokak nesneleri ve vanilla agaclar. Arac carpmasi (on goru)
-- enerjisi dayanimi asarsa nesne kalkar, parcalari malzeme renginde sacilir. Agac vanilla IsoTree.toppleTree ile
-- devrilir (kutuk + odun vanilla gibi; sunucu / tek oyunculu). Bina tabelalari (signs_*, location_*) dahil degil.
TW.OBSTACLE_SETS = {
  lighting_outdoor_01 = { mat = "metal", hp = 30000, r = 0.42, g = 0.43, b = 0.45 },
  street_roadsigns_01 = { mat = "metal", hp = 9000, r = 0.55, g = 0.57, b = 0.6 },
  street_decoration_01 = { mat = "metal", hp = 10000, r = 0.4, g = 0.42, b = 0.45 },
  damaged_objects_01 = { mat = "metal", hp = 20000, r = 0.45, g = 0.4, b = 0.36 },
  fencing_damaged_01 = { mat = "metal", hp = 7000, r = 0.5, g = 0.5, b = 0.5 },
  fencing_damaged_03 = { mat = "wood", hp = 5000, r = 0.5, g = 0.4, b = 0.3 },
  recreational_sports_01 = { mat = "metal", hp = 14000, r = 0.5, g = 0.5, b = 0.52 },
  location_community_park_01 = { mat = "metal", hp = 14000, r = 0.55, g = 0.45, b = 0.35 },
  location_community_cemetary_01 = { mat = "concrete", hp = 25000, r = 0.55, g = 0.55, b = 0.55 },
  construction_01 = { mat = "wood", hp = 7000, r = 0.6, g = 0.5, b = 0.35 },
  camping_01 = { mat = "wood", hp = 5000, r = 0.5, g = 0.4, b = 0.3 },
  location_farm_accesories_01 = { mat = "wood", hp = 7000, r = 0.5, g = 0.4, b = 0.3 },
}
-- 13 Kas (Workshop DANKE / GoofBall): duvar verisinde (WallData) olmayan KENAR engelleri - yarim tugla duvar, demir
-- korkuluk, ciftlik dikenli teli, hasarli cit parcalari, acik cift kanatli kapi (guney / dogu kenarina bagli).
-- edge = true: StopCar yerine kenar bayragi (Hoppable / WallTrans / collide / kapi) yeter. Malzeme karonun Material
-- ozelliginden (Wood -> ahsap). Arac, buldozer ve patlama kirar; el aletleri degil.
TW.EDGE_SETS = {
  walls_exterior_house_low_01 = { mat = "brick", hp = 30000, r = 0.6, g = 0.38, b = 0.3, edge = true },
  fixtures_railings_01 = { mat = "metal", hp = 12000, r = 0.3, g = 0.31, b = 0.33, edge = true },
  fencing_01 = { mat = "metal", hp = 5000, r = 0.5, g = 0.5, b = 0.5, edge = true },
  fencing_damaged_02 = { mat = "metal", hp = 7000, r = 0.5, g = 0.5, b = 0.5, edge = true },
  fencing_damaged_04 = { mat = "metal", hp = 9000, r = 0.35, g = 0.35, b = 0.37, edge = true },
  fencing_damaged_05 = { mat = "metal", hp = 7000, r = 0.5, g = 0.5, b = 0.5, edge = true },
  fencing_damaged_06 = { mat = "metal", hp = 7000, r = 0.5, g = 0.5, b = 0.5, edge = true },
  fixtures_doors_fences_01 = { mat = "metal", hp = 12000, r = 0.35, g = 0.35, b = 0.37, edge = true },
  walls_logs = { mat = "wood", hp = 9000, r = 0.5, g = 0.38, b = 0.26, edge = true },
}
TW.EDGE_WOOD = { mat = "wood", hp = 6000, r = 0.52, g = 0.4, b = 0.28, edge = true }
local EDGE_PROPS = { "HoppableN", "HoppableW", "TallHoppableN", "TallHoppableW", "WallNTrans", "WallWTrans", "WallN", "WallW",
  "collideN", "collideW", "doorN", "doorW" }
local function edgeProp(p)
  for _, k in ipairs(EDGE_PROPS) do if p:has(k) then return true end end
  return false
end
TW.edgeProp = edgeProp
--- kenar engeli bu yuzde mi (side "N" | "W"); acik cift kanat (attachedS / E) karenin obur kenarindadir, sayilmaz
function TW.edgeFaces(p, side)
  if side == "N" then return p:has("HoppableN") or p:has("TallHoppableN") or p:has("WallNTrans") or p:has("WallN") or p:has("collideN") end
  return p:has("HoppableW") or p:has("TallHoppableW") or p:has("WallWTrans") or p:has("WallW") or p:has("collideW")
end
-- agac dayanimi (J) = TREE_HP * boy^2 (vanilla IsoTree.getSize 1-6): fidan ~10 kJ, buyuk agac ~360 kJ
TW.TREE_HP = 10000
TW.TREE_RGB = { 0.42, 0.31, 0.2 }
local obstCache = {}
local function obstacleSet(name)
  local r = obstCache[name]
  if r == nil then
    r = false
    local u = string.find(name, "_%d+$")
    local set = u and string.sub(name, 1, u - 1)
    if set and TW.OBSTACLE_SETS[set] then r = TW.OBSTACLE_SETS[set]
    elseif set and TW.EDGE_SETS[set] then r = TW.EDGE_SETS[set] end
    obstCache[name] = r
  end
  return r
end
TW.obstacleSet = obstacleSet
--- karedeki kirilabilir engeller: { obj, name, info = { mat, hp, r, g, b, tree } }
function TW.findObstacles(sq)
  local out = {}
  if not sq then return out end
  local trees = TW.sandbox("TreeBreaks", true)
  local obst = TW.sandbox("ObstacleBreaks", true)
  if not trees and not obst then return out end
  local objs = sq:getObjects()
  for i = objs:size() - 1, 0, -1 do
    local o = objs:get(i)
    local name = spriteName(o)
    if name then
      if instanceof(o, "IsoTree") then
        if trees then
          local s = math.max(1, math.min(6, tonumber(o:getSize()) or 3))
          out[#out + 1] = { obj = o, name = name, info = { mat = "wood", hp = TW.TREE_HP * s * s, r = TW.TREE_RGB[1], g = TW.TREE_RGB[2], b = TW.TREE_RGB[3], tree = s } }
        end
      elseif obst then
        local set = obstacleSet(name)
        if set and not TW.furnInfo(name) and not TW.wallInfo(name) then
          local p = o:getSprite():getProperties()
          if set.edge then
            if edgeProp(p) then
              -- ahsap kanat / korkuluk: karonun Material ozelligi (13 Kas)
              local m = p:has("Material") and p:get("Material") or ""
              local m2 = p:has("Material2") and p:get("Material2") or ""
              local wood = set.mat ~= "brick" and (string.find(m, "Wood", 1, true) or string.find(m2, "Wood", 1, true))
              out[#out + 1] = { obj = o, name = name, info = wood and TW.EDGE_WOOD or set }
            end
          elseif p:has("StopCar") or p:has("streetlight") or p:has("solid") or p:has("solidtrans") then
            out[#out + 1] = { obj = o, name = name, info = set }
          end
        end
      end
    end
  end
  return out
end

-- 13 Kas (Workshop DANKE: "sokak lambasi / bayrak diregi kiriliyor ama ust parcasi havada kaliyor"): uzun engelin
-- basligi / kolu ayni setten ayri, carpismasiz karolardir (yan karede ya da ust katta). Govde kalkinca TOP_R kare ve
-- 2 kat icindeki ayni setten carpismasiz parcalar - en yakin govdesi kirilan govde olanlar - kalkar.
local TOP_R = 2
local function setOf(name)
  local u = name and string.find(name, "_%d+$")
  return u and string.sub(name, 1, u - 1) or nil
end
local function isBase(p) return p:has("StopCar") or p:has("solid") or p:has("solidtrans") end
local function isPart(o, p)
  if isBase(p) or p:has("IsMoveAble") or o:getContainer() ~= nil then return false end
  if p:has("attachedN") or p:has("attachedW") or p:has("attachedE") or p:has("attachedS") then return false end
  if instanceof(o, "IsoWorldInventoryObject") or instanceof(o, "IsoTree") then return false end
  return true
end
function TW.dropTops(sq, name)
  local set = setOf(name)
  if not set or not TW.OBSTACLE_SETS[set] then return 0 end
  local cell = getCell()
  local x0, y0, z0 = sq:getX(), sq:getY(), sq:getZ()
  -- ayni setin kalan govdeleri (baska lambanin basligina dokunma)
  local bases = {}
  for dx = -TOP_R - 2, TOP_R + 2 do
    for dy = -TOP_R - 2, TOP_R + 2 do
      local s = cell:getGridSquare(x0 + dx, y0 + dy, z0)
      local objs = s and s:getObjects()
      for i = 0, (objs and objs:size() or 0) - 1 do
        local o = objs:get(i)
        local n = spriteName(o)
        if n and setOf(n) == set and isBase(o:getSprite():getProperties()) then bases[#bases + 1] = { x0 + dx, y0 + dy } end
      end
    end
  end
  local n = 0
  for dz = 0, 2 do
    for dx = -TOP_R, TOP_R do
      for dy = -TOP_R, TOP_R do
        local s = cell:getGridSquare(x0 + dx, y0 + dy, z0 + dz)
        local objs = s and s:getObjects()
        local d = math.max(math.abs(dx), math.abs(dy))
        local mine = true
        for _, b in ipairs(bases) do
          if math.max(math.abs(x0 + dx - b[1]), math.abs(y0 + dy - b[2])) < d then mine = false; break end
        end
        if objs and mine then
          for i = objs:size() - 1, 0, -1 do
            local o = objs:get(i)
            local nm = spriteName(o)
            if nm and setOf(nm) == set and isPart(o, o:getSprite():getProperties()) then
              s:transmitRemoveItemFromSquare(o)
              TW.recalc(s)
              n = n + 1
            end
          end
        end
      end
    end
  end
  if n > 0 and TW.log then TW.log("engel ust parcalari: " .. n .. " (" .. name .. ")") end
  return n
end

--- engeli kir (tek oyunculu ya da sunucu). ch: surucu (tek oyunculuda agac devrilme sesi)
function TW.smashObstacle(sq, obj, name, vel, info, ch)
  if not sq or not obj or not info then return false end
  if info.tree then
    if instanceof(obj, "IsoTree") then
      if ch and not isServer() then obj:toppleTree(ch) else obj:toppleTree() end
    else
      return false
    end
  else
    local mates = TW.gridMates(obj)
    sq:transmitRemoveItemFromSquare(obj)
    TW.recalc(sq)
    if mates then for _, m in ipairs(mates) do if TW.allowed(m.s) then m.s:transmitRemoveItemFromSquare(m.o); TW.recalc(m.s) end end end
    TW.dropTops(sq, name)
  end
  if TW.dispatch then
    TW.dispatch({ kind = "furn", x = sq:getX(), y = sq:getY(), z = sq:getZ(), sprite = name,
      info = { mat = info.mat == "concrete" and "wood" or info.mat, r = info.r, g = info.g, b = info.b },
      vx = vel[1], vy = vel[2], vz = vel[3], seed = ZombRand(1, 2000000000), count = info.tree and (4 + info.tree * 2) or 6 })
  end
  return true
end

--- mobilyayi parcala: icindekiler arac hiziyla sacilir (tek oyunculuda fizikle), nesne kalkar, parca olayi dagitilir
function TW.smashFurniture(sq, obj, name, vel)
  local mates = TW.gridMates(obj)
  local container = obj:getContainer()
  if container then
    local items = container:getItems()
    for i = items:size() - 1, 0, -1 do
      local it = items:get(i)
      container:Remove(it)
      local added = sq:AddWorldInventoryItem(it, ZombRand(20, 80) / 100, ZombRand(20, 80) / 100, 0.3, true)
      if TW.fallItem and added then TW.fallItem(added, sq:getZ(), vel) end
    end
  end
  sq:transmitRemoveItemFromSquare(obj)
  TW.recalc(sq)
  if TW.dispatch then
    TW.dispatch({ kind = "furn", x = sq:getX(), y = sq:getY(), z = sq:getZ(), sprite = name,
      vx = vel[1], vy = vel[2], vz = vel[3], seed = ZombRand(1, 2000000000), count = 7 + ZombRand(5) })
  end
  TW.smashMates(mates, 1)
end

-- ---------- kademeli hasar: catlak katmani (tools/cracks.js) + kopan parcalar; dayaniklilik dolunca kirilir ----------
local CRACKS = "tilterwreck_cracks_01_"
TW.CRACKS = CRACKS

local function setCracks(wall, side, level)
  local list = wall:getAttachedAnimSprite()
  if list then
    for i = list:size() - 1, 0, -1 do
      local inst = list:get(i)
      local spr = inst and inst:getParentSprite()
      local n = spr and spr:getName()
      if n and string.find(n, CRACKS, 1, true) == 1 then
        local k = tonumber(string.sub(n, string.len(CRACKS) + 1)) or 0
        if (side == "N" and k < 3) or (side == "W" and k >= 3) then list:remove(i) end
      end
    end
  end
  if level > 0 then wall:addAttachedAnimSpriteByName(CRACKS .. ((side == "N" and 0 or 3) + level - 1)) end
  if isServer() then wall:transmitUpdatedSpriteToClients() end
  wall:invalidateRenderChunkLevel(256)
end
TW.setCracks = setCracks

--- duvara energyJ hasar (tek oyunculu / sunucu). donus: "break" | "crack" | nil
--- ev: darbe bilgisi (iu, iv, vx, vy, vz, seed) - kirilirsa ya da parca koparsa dagitilir
function TW.damageWall(sq, side, energyJ, ev)
  if not sq or not TW.allowed(sq, side) then return nil end     -- 19 Kas: yayilma / patlama yan duvari
  local wall, info, name = TW.findWall(sq, side)
  if not wall then return nil end
  local fr = (TW.sandbox and TW.sandbox("Fragility", 1.0)) or 1.0
  local _, _, hp = TW.Fracture.resolve(info, 0)
  local md = wall:getModData()
  local key = "twDmg" .. side
  md[key] = (md[key] or 0) + energyJ * fr
  local ratio = md[key] / hp
  ev = ev or {}
  ev.x, ev.y, ev.z, ev.side, ev.sprite = sq:getX(), sq:getY(), sq:getZ(), side, name
  if ratio >= 1 then
    local r = TW.removeWall(sq, side)
    if not r then return nil end
    ev.window = r.window; ev.door = r.door; ev.extra = r.extra; ev.power = ev.power or 1
    if TW.dispatch then TW.dispatch(ev) end
    return "break"
  end
  local level = ratio >= 0.66 and 3 or (ratio >= 0.33 and 2 or (ratio >= 0.12 and 1 or 0))
  local ckey = "twCrack" .. side
  if level > (md[ckey] or 0) then
    md[ckey] = level
    setCracks(wall, side, level)
  end
  -- darbe noktasindan kopan kucuk parcalar (darbenin buyuklugune gore)
  local chips = math.min(5, math.floor(energyJ / (hp * 0.08)))
  if ev.minChips and chips < ev.minChips then chips = ev.minChips end   -- kirici: kucuk ama surekli darbe
  if chips > 0 and TW.dispatch then
    ev.kind = "chips"; ev.count = chips; ev.seed = ev.seed or ZombRand(1, 2000000000)
    TW.dispatch(ev)
  end
  return "crack"
end

TW.smashFurniture = TW.guarded(TW.smashFurniture)

-- ---------- kendi kirdigimiz kenarlar: OnObjectAboutToBeRemoved ikinci kez parcalamasin ----------
local claims = {}
local function edgeKey(x, y, z, side) return x .. "," .. y .. "," .. z .. side end
TW.edgeKey = edgeKey
function TW.claim(sq, side) claims[edgeKey(sq:getX(), sq:getY(), sq:getZ(), side)] = getTimestampMs() end
function TW.claimed(x, y, z, side)
  local t = claims[edgeKey(x, y, z, side)]
  return t ~= nil and getTimestampMs() - t < 3000
end

-- ---------- fizik dunya arayuzu (model uzayi) ----------
local W = {}
TW.WorldQuery = W

local function cell() return getCell() end

local function hasFloor(sq)
  if not sq then return false end
  if sq:getFloor() then return true end
  return sq:TreatAsSolidFloor()
end

function W:floor(x, z, y)
  local wx, wy = floor(x), floor(-z)
  local lvl = floor(y / D.LEVEL_H + 0.12)
  local c = cell()
  for l = lvl, lvl - 4, -1 do
    local sq = c:getGridSquare(wx, wy, l)
    if hasFloor(sq) then return l * D.LEVEL_H end
    if l == 0 and not sq then return 0 end
  end
  return lvl <= 0 and (lvl - 4) * D.LEVEL_H or nil
end

function W:ceil(x, z, y)
  local lvl = floor(y / D.LEVEL_H + 0.12)
  local sq = cell():getGridSquare(floor(x), floor(-z), lvl + 1)
  if sq and sq:getFloor() then return (lvl + 1) * D.LEVEL_H - 0.02 end
  return nil
end

-- pencere boslugu (kat tabanindan metre): parca merkezi bu bantta ise kirik / acik pencereden gecer
local SILL, LINTEL = 0.75, 2.05

local function openWindow(win, h)
  return win and h > SILL and h < LINTEL and (win:isSmashed() or win:IsOpen()) and not win:isBarricaded()
end

local function blocked(ax, ay, bx, by, y)
  local lvl = floor(y / D.LEVEL_H + 0.12)
  local c = cell()
  local a, b = c:getGridSquare(ax, ay, lvl), c:getGridSquare(bx, by, lvl)
  if not a or not b then return false end
  if a:isWallTo(b) or a:isDoorTo(b) then return true end
  if a:isWindowTo(b) then return not openWindow(a:getWindowTo(b), y - lvl * D.LEVEL_H) end
  return false
end

-- kenar onbellegi: kenar basina ~6 Java cagrisi (getGridSquare x2, isWallTo, isDoorTo, isWindowTo...) kose basina
-- tekrarlanmasin. Anahtar = kare + kat + yon (4) + pencere bandi; kirilma olayinda (TW.worldChanged) ve istemci
-- tick'inde saniyede bir bosalir (kapi acilmasi / insa gibi dis degisiklikler).
local bcache = {}
local function blockedC(tx, ty, code, dx, dy, y)
  local lvl = floor(y / D.LEVEL_H + 0.12)
  local h = y - lvl * D.LEVEL_H
  local key = ((((tx % 4096) * 4096 + ty % 4096) * 64 + lvl % 64) * 4 + code) * 2 + ((h > SILL and h < LINTEL) and 1 or 0)
  local r = bcache[key]
  if r == nil then
    r = blocked(tx, ty, tx + dx, ty + dy, y)
    bcache[key] = r
  end
  return r
end

function W:blockedX(tx, ty, dir, y)
  return blockedC(tx, ty, dir > 0 and 0 or 1, dir, 0, y)
end

function W:blockedZ(tx, ty, dir, y)
  return blockedC(tx, ty, dir > 0 and 2 or 3, 0, dir, y)
end

--- dunya degisti (duvar / zemin / pencere): kenar ve zemin-tavan onbellekleri bosalir
function TW.worldChanged()
  bcache = {}
  local V = TW.Visual
  if V and V.sim then V.sim:invalidate() end
  if V and V.onWorldChanged then V.onWorldChanged() end
end
function W.resetCache() bcache = {} end

--- hizli parca pencere camina carpar: cam kirilir (yalniz tek oyunculu / sunucusuz; MP'de istemci parcasi yereldir),
-- parca pencere bandindaysa gecer. Hafif kirinti (momentum < 6) seker.
function W:hitEdge(tx, ty, axis, dir, y, speed, mass)
  if isClient() then return false end
  local lvl = floor(y / D.LEVEL_H + 0.12)
  local c = cell()
  local a = c:getGridSquare(tx, ty, lvl)
  local b = axis == "X" and c:getGridSquare(tx + dir, ty, lvl) or c:getGridSquare(tx, ty + dir, lvl)
  if not a or not b or not a:isWindowTo(b) then return false end
  local win = a:getWindowTo(b)
  local h = y - lvl * D.LEVEL_H
  if not win or h <= SILL or h >= LINTEL or win:isBarricaded() then return false end
  if not win:isSmashed() and not win:IsOpen() then
    if speed * mass < 6 then return false end
    win:smashWindow()
    TW.worldChanged()
    if TW.log then TW.log("pencere kirildi " .. tx .. "," .. ty .. "," .. lvl .. " " .. axis .. " hiz " .. string.format("%.1f", speed)) end
  end
  return true
end

return TW
