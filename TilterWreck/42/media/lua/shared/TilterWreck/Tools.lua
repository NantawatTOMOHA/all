-- Collapse (TilterWreck) - el yikim aletleri. 30 Eki benzinli kiricla basladi, ayni gun genel ALET PROFILLERINE
-- donustu - vanilla levye ve salumo kendi isini yapar. 1 Kas kullanici: kirici kaldirildi (model / durus kotuydu):
--   salumo  : yalniz metal duvar / cit, 12 kJ/sn, sessize yakin, propan harcar (6 sn'de 1 kullanim)
--   levye   : alci + ahsap, 2.5 kJ/sn, sessiz (gizli sokme), asinir
-- Duvara tutulur, malzemenin dayanci (alci 8 kJ ... beton 150 kJ) bitince duvar fizikle dagilir. Zemin kirma (TW.jackHit
-- "F": ust katta zemin coker, zemin katinda doseme kalkar, toprak kalir) artik yalniz makinelerde - hicbir el aleti zemin kirmaz.
-- Hasar eylemin ilerleme oranina baglidir (getJobDelta) - oyun hizindan bagimsiz. Tek oyunculu / sunucu uygular;
-- MP istemcisi "jack" istegi gonderir, sunucu eldeki aleti, uzakligi ve hizi denetler (server/TilterWreck_Server.lua).
require "TilterWreck/World"
require "TilterWreck/Collapse"
require "TilterWreck/Demolish"

local TW = TilterWreck
local D = TW.Data

TW.JACK_REACH = 2.2          -- oyuncu - hedef kenar ortasi (kare)
TW.JACK_FLOOR_HP = 0.6       -- zemin dayanci = malzeme dayanci x bu
TW.JACK_WEAR_S = 12          -- bu kadar saniyelik is basina 1/3 olasilikla 1 kondisyon

-- ---------- alet profilleri ----------
-- mats: malzeme -> guc carpani (yoksa def; 0 = isleyemez). floors: zemin kirabilir mi. uses: sn basina harcanan
-- kullanim (drainable). wear: kondisyon asinir. loop / hit: ses. noise: zombi duyma yaricapi.
local function usable(it) return it ~= nil and not it:isBroken() end
TW.HAND_TOOLS = {
  {
    id = "torch", label = "ContextMenu_TW_Blowtorch",
    match = function(it) return it ~= nil and it:getType() == "BlowTorch" and it:getCurrentUses() >= 1 end,
    power = function() return 12000 end, mats = { metal = 1 }, def = 0, floors = false, twoHands = false,
    anim = "BlowTorchMid", loop = "BlowTorch", noise = 6, uses = 1 / 6,
    yield = { metal = { { "Base.SmallSheetMetal", 1 }, { "Base.SmallSheetMetal", 0.5 }, { "Base.MetalBar", 0.4 } } },
  },
  {
    id = "crowbar", label = "ContextMenu_TW_Crowbar",
    match = function(it) return usable(it) and (it:getType() == "Crowbar" or it:getType() == "CrowbarForged") end,
    power = function() return 2500 end, mats = { plaster = 1, wood = 0.8, glass = 1 }, def = 0, floors = false, twoHands = false,
    anim = "RemoveBarricade", loop = "BeginRemoveBarricadePlankCrowbar", hit = "RemoveBarricadePlank", noise = 10, wear = true,
    yield = { wood = { { "Base.Plank", 1 }, { "Base.Plank", 0.6 }, { "Base.Nails", 0.8 }, { "Base.Nails", 0.5 } } },
  },
}
function TW.toolById(id)
  for _, p in ipairs(TW.HAND_TOOLS) do if p.id == id then return p end end
  return nil
end
--- esyaya uyan ilk profil (yoksa nil)
function TW.toolFor(it)
  if not it then return nil end
  for _, p in ipairs(TW.HAND_TOOLS) do if p.match(it) then return p end end
  return nil
end
--- oyuncunun elindeki esya bu profile uyuyor mu
function TW.holdsTool(pl, prof)
  return prof ~= nil and pl ~= nil and prof.match(pl:getPrimaryHandItem()) == true
end

local function fragility() return math.max(0.05, TW.sandbox("Fragility", 1.0)) end

--- zemin katinda dogal zemin (cim / toprak / kum) kirilmaz; ust katta her zemin
function TW.jackFloorOK(sq, name)
  if not sq or not name then return false end
  if sq:getZ() >= 1 then return true end
  return string.find(name, "blends_natural", 1, true) == nil and string.find(name, "floors_exterior_natural", 1, true) == nil
end

local function floorHP(info)
  local mat = D.materials[(info and info.mat) or "wood"] or D.materials.wood
  return mat.hp * 1000 * TW.JACK_FLOOR_HP * TW.matStrength((info and info.mat) or "wood")
end

--- hedefin malzemesi (yoksa nil)
function TW.targetMat(sq, side)
  if not sq then return nil end
  if side == "F" then
    local f, info, name = TW.findFloor(sq)
    if not f or not TW.jackFloorOK(sq, name) then return nil end
    return (info and info.mat) or "wood"
  end
  local wall, info = TW.findWall(sq, side)
  return wall and info.mat or nil
end

--- profilin bu hedefteki guc carpani (0 = isleyemez)
function TW.toolFactor(prof, sq, side)
  if not prof then return 0 end
  -- 9 Kas: sandbox HandTools kapali -> levye / salumo duvar kirmaz
  if not TW.sandbox("HandTools", true) then return 0 end
  if side == "F" and not prof.floors then return 0 end
  local mat = TW.targetMat(sq, side)
  if not mat then return 0 end
  local f = prof.mats[mat]
  if f == nil then f = prof.def end
  return f
end

--- hedefi bitirmek icin kalan enerji (J); nil = hedef yok. side: "N" | "W" | "F" (zemin)
function TW.jackRemaining(sq, side)
  if not sq then return nil end
  if side == "F" then
    local f, info, name = TW.findFloor(sq)
    if not f or not TW.jackFloorOK(sq, name) then return nil end
    return math.max(0, floorHP(info) - (f:getModData().twDmgF or 0)) / fragility()
  end
  local wall, info = TW.findWall(sq, side)
  if not wall then return nil end
  local _, _, hp = TW.Fracture.resolve(info, 0)
  return math.max(0, hp - (wall:getModData()["twDmg" .. side] or 0)) / fragility()
end

--- 30 Eki makine paneli: hedefin kalan dayanimi (J, kirilganlik dahil) ve tam dayanim; nil = hedef yok
function TW.jackHealth(sq, side)
  local rem = TW.jackRemaining(sq, side)
  if not rem then return nil end
  local full
  if side == "F" then
    local _, info = TW.findFloor(sq)
    full = floorHP(info) / fragility()
  else
    local _, info = TW.findWall(sq, side)
    local _, _, hp = TW.Fracture.resolve(info, 0)
    full = hp / fragility()
  end
  return rem, math.max(full, rem, 1)
end

--- profil ile kalan sure (sn); nil = isleyemez
function TW.toolSeconds(prof, sq, side)
  local k = TW.toolFactor(prof, sq, side)
  if k <= 0 then return nil end
  local rem = TW.jackRemaining(sq, side)
  if not rem then return nil end
  return rem / (prof.power() * k)
end

--- hedef nokta (dunya): kenar ortasi / kare ortasi
function TW.jackPoint(sq, side)
  local x, y = sq:getX(), sq:getY()
  if side == "N" then return x + 0.5, y end
  if side == "W" then return x, y + 0.5 end
  return x + 0.5, y + 0.5
end

--- zemine hasar (tek oyunculu / sunucu). donus: "break" | "crack" | nil
function TW.damageFloor(sq, energyJ)
  local f, info, name = TW.findFloor(sq)
  if not f or not TW.jackFloorOK(sq, name) then return nil end
  local md = f:getModData()
  md.twDmgF = (md.twDmgF or 0) + energyJ * fragility()
  if md.twDmgF < floorHP(info) then return "crack" end
  md.twDmgF = nil
  if sq:getZ() >= 1 then
    return TW.collapseSquare(sq, 1) and "break" or nil
  end
  -- zemin kati: doseme / beton kalkar, toprak kalir; ustundeki cizgi / leke katmanlari da gider
  TW.toDirt(f)
  addSound(nil, sq:getX(), sq:getY(), 0, 20, 30)
  return "break"
end

--- bir darbe (tek oyunculu / sunucu): dx, dy = oyuncudan hedefe birim yon (parcalarin ucusu)
function TW.jackHit(sq, side, energyJ, dx, dy, keep)
  if side == "F" then return TW.damageFloor(sq, energyJ) end
  local ev = { iu = 0.3 + ZombRand(40) / 100, iv = 0.7 + ZombRand(60) / 100, vx = (dx or 0) * 2.5, vy = 0, vz = -(dy or 0) * 2.5,
    power = 0.6, seed = ZombRand(1, 2000000000), minChips = 1 }
  if keep then ev.noCollapse = true end   -- el aleti + sandbox ToolCollapse kapali
  ev.vel = { ev.vx, 0, ev.vz }
  return TW.damageWall(sq, side, energyJ, ev)
end
TW.jackHit = TW.guarded(TW.jackHit)

-- 31 Eki: TEMIZ SOKUM - dogru aletle sokulen duvar malzemesini verir (sandbox Salvage): levye ahsap duvari tahta
-- tahta soker (kereste + civi), salumo metal duvari / citi levha levha keser (sac + metal cubuk). Kirici yalniz parcalar
-- (moloz; temizlikte sansli geri kazanim). yield: malzeme -> { { esya, olasilik } ... }; esyalar duvarin karesine duser.
-- Vanilla marangoz duvari (2+ kereste + civi) bundan pahali: sokmek kazanc kapisi degil.
function TW.toolYield(prof, sq, mat)
  local list = prof and prof.yield and mat and prof.yield[mat]
  if not list or not sq or not TW.sandbox("Salvage", true) then return 0 end
  local n = 0
  for _, e in ipairs(list) do
    if ZombRand(1000) < e[2] * 1000 then
      sq:AddWorldInventoryItem(e[1], 0.3 + ZombRand(40) / 100, 0.3 + ZombRand(40) / 100, 0, true)
      n = n + 1
    end
  end
  return n
end

--- aletle darbe + kirilirsa temiz sokum (tek oyunculu / sunucu)
function TW.toolHit(prof, sq, side, energyJ, dx, dy)
  local mat = side ~= "F" and TW.targetMat(sq, side) or nil
  local r = TW.jackHit(sq, side, energyJ, dx, dy, TW.toolsKeepBuildings())
  if r == "break" and mat then TW.toolYield(prof, sq, mat) end
  return r
end

--- alet asinmasi: sn saniyelik is
function TW.jackWear(item, sec)
  if not item then return end
  local n = math.floor(sec / TW.JACK_WEAR_S + ZombRand(100) / 100)
  for _ = 1, n do
    if ZombRand(3) == 0 then item:setCondition(math.max(0, item:getCondition() - 1)) end
  end
end

--- is bitince alet bedeli (tek oyunculu / sunucu): asinma ya da yakit
function TW.toolCost(prof, item, sec)
  if not prof or not item then return end
  if prof.wear then TW.jackWear(item, sec) end
  if prof.uses then
    local n = math.max(1, math.floor(sec * prof.uses + 0.5))
    for _ = 1, n do
      if item:getCurrentUses() <= 0 then break end
      item:UseAndSync()
    end
  end
end

-- ---------- sunucu: istemci aletinin istegi ----------
-- jeton kovasi: oyuncu basina saniyede (guc x malzeme carpani) kadar dolar, en cok 3 saniyelik birikir (son pay)
local bucket = {}
TW.JACK_GAP_MS, TW.JACK_MIN = 120, 0.02
function TW.jackServer(player, args)
  if not player or player:getVehicle() then return end
  local prof = TW.toolFor(player:getPrimaryHandItem())
  if not prof or (args.tool and args.tool ~= prof.id) then return end
  local x, y, z, side = tonumber(args.x), tonumber(args.y), tonumber(args.z), args.side
  if not x or not y or not z or (side ~= "N" and side ~= "W" and side ~= "F") then return end
  local sq = getCell():getGridSquare(x, y, z)
  if not sq then return end
  if not TW.mayBreak(sq, player, side ~= "F" and side or nil) then return end
  local tx, ty = TW.jackPoint(sq, side)
  if math.abs(player:getX() - tx) > TW.JACK_REACH or math.abs(player:getY() - ty) > TW.JACK_REACH or math.abs(player:getZ() - z) > 1 then return end
  local k = TW.toolFactor(prof, sq, side)
  if k <= 0 then return end
  local id = player:getOnlineID()
  local now = getTimestampMs()
  local p = prof.power() * k
  local b = bucket[id] or { t = now, v = p }
  b.v = math.min(p * 3, b.v + p * (now - b.t) / 1000)
  b.t = now
  -- 19 Kas (Minidoracat: "jack kovasi var ama siklik siniri yok; minicik enerji de darbe sayilip herkese shatter
  -- gonderiyor"): oyuncu basina en sik JACK_GAP_MS, darbe en az saniyelik gucun JACK_MIN payi (kalan kovada birikir,
  -- son pay zamanli eylemin complete()inde gelir)
  bucket[id] = b
  if now - (b.last or 0) < TW.JACK_GAP_MS then return end
  local e = math.min(math.max(0, tonumber(args.energy) or 0), b.v)
  if e < p * TW.JACK_MIN then return end
  b.v = b.v - e
  b.last = now
  local l = math.sqrt((tx - player:getX()) ^ 2 + (ty - player:getY()) ^ 2)
  if l < 0.01 then l = 1 end
  TW.toolHit(prof, sq, side, e, (tx - player:getX()) / l, (ty - player:getY()) / l)
end

return TW
