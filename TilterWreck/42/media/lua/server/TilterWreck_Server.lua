-- Collapse (TilterWreck) - cok oyunculu sunucu: istemcinin "bu duvari kirdim" istegini dogrula, duvari herkes icin
-- kaldir (transmitRemoveItemFromSquare), kirilmayi butun istemcilere yayinla (her istemci parcalari YEREL canlandirir)
-- ve kalici moloz olarak 2B moloz yigini birak (Rubble.lua; istemcinin gorsel parcalari kayda girmez).
-- MP istemcisi de server/ klasorunu yukler (javap GameLoadingState.enter) -> istemcide calismaz.
if isClient() then return end
require "TilterWreck/World"
require "TilterWreck/Causes"
require "TilterWreck/Collapse"
require "TilterWreck/Rubble"
require "TilterWreck/Crane"
require "TilterWreck/Tools"
require "TilterWreck/Cord"
require "TilterWreck/Machines"

local TW = TilterWreck

-- ---------- arac istegi denetimi (9 Kas, Workshop Minidoracat) ----------
-- Sunucu arac hizini kendisi olcer (surucunun aracinin konumu 250 ms arayla; aracin bildirdigi hizla buyugu), istek
-- sikligini oyuncu basina kovayla sinirlar ve kirilacak nesnenin dayanimini aracin kutle + hizindan yeniden hesaplar.
-- Park etmis aractan, yanlis kattan ya da asiri enerjiyle gelen istek islenmez.
local G = { RATE = 16, BURST = 40, SLACK = 1.6, TRACK_MS = 250, DROP_MS = 1500, BOOM_M = 11, lastDrop = {} }
TW.ServerGuard = G
local track, bucket = {}, {}
function G.speedKmh(veh)
  local id = veh:getId()
  local t = track[id]
  local m = t and t.kmh or 0
  local r = math.abs(veh:getCurrentSpeedKmHour() or 0)
  return math.max(m, r)
end
function G.tick(now)
  local list = getOnlinePlayers and getOnlinePlayers()
  for i = 0, (list and list:size() or 0) - 1 do
    local pl = list:get(i)
    local veh = pl and pl:getVehicle()
    if veh and veh:getDriver() == pl then
      local id = veh:getId()
      local t = track[id]
      local x, y = veh:getX(), veh:getY()
      if not t then
        track[id] = { x = x, y = y, t = now, kmh = 0 }
      elseif now - t.t >= G.TRACK_MS then
        local d = math.sqrt((x - t.x) ^ 2 + (y - t.y) ^ 2)
        local k = d / ((now - t.t) / 1000) * 3.6
        -- tepe 1 sn tutulur (carpma ani yavaslatir; olcum araligi istek anina denk gelmeyebilir)
        if k >= t.kmh or now > (t.peakT or 0) then t.kmh, t.peakT = k, now + 1000 end
        t.x, t.y, t.t = x, y, now
      end
    end
  end
end
--- oyuncu basina kova: saniyede RATE istek, en cok BURST birikir
function G.take(player, n)
  local id = player:getOnlineID()
  local now = getTimestampMs()
  local b = bucket[id] or { v = G.BURST, t = now }
  b.v = math.min(G.BURST, b.v + (now - b.t) / 1000 * G.RATE)
  b.t = now
  bucket[id] = b
  if b.v < (n or 1) then return false end
  b.v = b.v - (n or 1)
  return true
end
local function isDozer(veh) local sc = veh:getScript(); return sc ~= nil and sc:getName() == "TW_Bulldozer" end
--- aracin carpma enerjisi tavani (J, istemcinin VEH.update hesabiyla ayni pay + olcum payi)
function G.maxEnergy(veh, forTree)
  local kmh = G.speedKmh(veh)
  local v = kmh / 3.6 + 1
  local e = 0.5 * math.max(300, veh:getMass()) * v * v * 0.6 * TW.sandbox("Fragility", 1.0) * G.SLACK
  -- 19 Kas: MachineWork kapali -> buldozer siradan arac gibi (yalniz kutle + hiz)
  if isDozer(veh) and TW.sandbox("MachineWork", true) then e = math.max(e, (forTree and 700000 or 30000) * 0.6 * G.SLACK) end
  return e, kmh
end
--- arac hizi esigi gecildi mi (buldozer 2 km/s, digerleri sandbox MinSpeed); 0.5 pay
function G.moving(veh)
  local kmh = G.speedKmh(veh)
  local min = isDozer(veh) and 2 or TW.sandbox("MinSpeed", 15)
  return kmh >= min * 0.5
end

local onClientCommand0
--- 9 Kas: istek islenirken yapan oyuncunun kimligi olaylara eklenir (Causes.lua TW.sendNear)
local function onClientCommand(module, command, player, args)
  if module ~= "TilterWreck" then return end
  -- 19 Kas: TW.actor = alt seviye safehouse denetiminin oyuncusu (World.lua TW.allowed)
  TW.actorId = player and player:getOnlineID() or nil
  TW.actor = player
  onClientCommand0(module, command, player, args)
  TW.actorId = nil
  TW.actor = nil
end

onClientCommand0 = function(module, command, player, args)
  -- 30 Eki kirici: elde alet, yakin hedef, saniyede guc kadar (Tools.lua TW.jackServer)
  if module == "TilterWreck" and command == "jack" and type(args) == "table" then TW.jackServer(player, args) return end
  -- 28 Eki is makineleri (Machines.lua): ekskavator isi, buldozer bicagi, kamyon bosaltma - surucu + arac denetimi orada
  if module == "TilterWreck" and type(args) == "table" and player then
    if command == "exc" then TW.Machines.serverExc(player, args) return end
    if command == "blade" then TW.Machines.serverBlade(player, args) return end
    if command == "dump" then TW.Machines.serverDump(player, args) return end
    if command == "skipdump" then TW.Machines.serverSkipDump(player, args) return end
    if command == "pose" then TW.Machines.serverPose(player, args) return end
    if command == "loader" then TW.Machines.serverLoader(player, args) return end
    if command == "swaptool" then TW.Machines.serverSwap(player, args) return end
  end
  if module ~= "TilterWreck" or (command ~= "break" and command ~= "damage" and command ~= "furn" and command ~= "obst" and command ~= "drop") then return end
  if type(args) ~= "table" or not player then return end
  local x, y, z, side = tonumber(args.x), tonumber(args.y), tonumber(args.z), args.side
  if not x or not y or not z then return end
  if not TW.sandbox("VehicleBreaks", true) then return end   -- istekler yalniz aractan gelir
  if command ~= "furn" and command ~= "obst" and command ~= "drop" and side ~= "N" and side ~= "W" then return end    -- mobilya / gulle isteginde kenar yok
  -- yalniz yakindaki bir aracin surucusu kirabilir
  local veh = player:getVehicle()
  local px, py = player:getX(), player:getY()
  -- yikim gullesi vinci: gulle bom basindan ~10 kare ileride olabilir
  local crane = TW.isCrane(veh)
  if command == "drop" and not crane then return end
  if not veh or veh:getDriver() ~= player then return end
  local lim = crane and 16 or 8
  if math.abs(px - x) > lim or math.abs(py - y) > lim then return end
  -- 9 Kas: istek sikligi, kat ve hiz (gulle disinda: gulle bom basindan, ust katlara duser)
  if not G.take(player, 1) then return end
  if command ~= "drop" then
    if math.floor(z) ~= math.floor(veh:getZ() + 0.05) then return end
    if not G.moving(veh) then return end
  end
  -- 19 Kas: vinc gullesi de bir is makinesi (sandbox MachineWork)
  if crane and not TW.sandbox("MachineWork", true) then return end
  if command == "drop" then
    if not TW.mayBreak(getCell():getGridSquare(x, y, z), player) then return end
    -- 19 Kas (Minidoracat: "drop enerjisi istemciden, hiza / yukseklige bagli degil"): sunucu sinirlari - gulle
    -- yeniden kaldirilmadan dusemez (vinc basina G.DROP_MS), enerji en cok bom basi yuksekliginden serbest dusus
    -- (vinc katindan hedef kata + bom boyu), istek motor calisirken
    if not veh:isEngineRunning() then return end
    local vid = veh:getId()
    local now = getTimestampMs()
    -- coken zeminden gecen gulle bir alt kata da carpar (istemci: hiz x 0.55) -> bekleme yalniz ayni / ust kata
    local last = G.lastDrop[vid]
    if last and last.t > now and z >= last.z then return end
    G.lastDrop[vid] = { t = now + G.DROP_MS, z = z }
    -- bom basi (CraneData tip ~9 m) aracin ~BOOM_M m ustunde; hedef kat ne kadar yuksekse dusus o kadar kisa (kat
    -- 2.45 m). Salinim payi G.SLACK.
    local fall = math.max(1, G.BOOM_M - (z - veh:getZ()) * 2.45)
    local emax = TW.BALL_KG * 9.81 * fall * G.SLACK
    TW.ballDrop(x, y, z, math.min(tonumber(args.energy) or 0, emax, 400000))
    return
  end
  local sq = getCell():getGridSquare(x, y, z)
  if not sq then return end
  -- 9 Kas: safehouse (World.lua TW.mayBreak)
  if not TW.mayBreak(sq, player, (command == "break" or command == "damage") and side or nil) then return end
  if command == "furn" then
    local emax = G.maxEnergy(veh)
    for _, f in ipairs(TW.findFurniture(sq)) do
      if f.name == args.sprite and emax >= (TW.Fracture.FURN_HP[f.info.mat] or 4000) then
        TW.smashFurniture(sq, f.obj, f.name, { tonumber(args.vx) or 0, 0, tonumber(args.vz) or 0 })
        break
      end
    end
    return
  end
  if command == "obst" then
    -- 9 Kas: agac / sokak engeli (World.lua TW.findObstacles - sandbox TreeBreaks / ObstacleBreaks orada)
    local emax = G.maxEnergy(veh, true)
    for _, f in ipairs(TW.findObstacles(sq)) do
      if f.name == args.sprite and emax >= (f.info.hp or 10000) then
        TW.smashObstacle(sq, f.obj, f.name, { tonumber(args.vx) or 0, 0, tonumber(args.vz) or 0 }, f.info, player)
        break
      end
    end
    return
  end
  -- 9 Kas: istemcinin alanlarindan yalniz bilinenler, sinirli (Causes.lua TW.cleanEvent); dayanim sunucuda
  local ev = TW.cleanEvent(args)
  if not ev then return end
  ev.kind, ev.x, ev.y, ev.z, ev.side, ev.count, ev.extra, ev.info = nil, x, y, z, side, nil, nil, nil
  ev.by = player:getOnlineID()
  local _, winfo = TW.findBreakable(sq, side)
  if not winfo then return end
  -- 13 Kas: buldozer citi / kapi kanadini agac gibi devirir (istemci VEH.update ile ayni kural)
  local emax = G.maxEnergy(veh, winfo.fence or winfo.leaf)
  local tough = (winfo.fence or winfo.mat == "wood") and 1.2 or 1
  local _, _, hp = TW.Fracture.resolve(winfo, 0)
  if command == "damage" then
    local e = math.min(tonumber(args.energy) or 0, 400000, emax / tough)
    ev.vel = { ev.vx, 0, ev.vz }
    -- 19 Kas (Minidoracat: "yayilma gucu istemciden"): guc sunucunun enerji / dayanim oranindan, en cok istenen
    ev.power = math.min(ev.power or 1, math.max(1, e / math.max(1, hp)))
    TW.damageWall(sq, side, e, ev)
    return
  end
  if emax / tough < hp then return end
  ev.power = math.min(ev.power or 1, math.max(1, emax / tough / math.max(1, hp)))
  local r = TW.removeWall(sq, side)
  if not r then return end
  local info = r.info
  ev.sprite = r.sprite; ev.window = r.window; ev.door = r.door; ev.extra = r.extra
  if r.leafOnly then ev.noCollapse = true; ev.noSpread = true end
  TW.dispatch(ev)        -- yakindaki istemcilere + ust kat destek denetimi
  local vxa, vza = ev.vx, ev.vz
  addSound(nil, x, y, z, 40, 60)
  -- kalici moloz (27 Eki): vanilla malzeme esyasi yerine 2B moloz yigini (Rubble.lua) - darbe tarafindaki kareye
  -- duvarin cogu, kendi karesine kalani; duvarin kendi yuz rengiyle
  local RB = TW.Rubble
  if RB then
    local mat = info and info.mat or "plaster"
    local face = info and (side == "N" and info.faceN or info.faceW)
    local cr, cg, cb = RB.colorOf("TWF_", face)
    local tx, ty = x, y
    if side == "N" then ty = y + (vza <= 0 and 0 or -1) else tx = x + (vxa >= 0 and 0 or -1) end
    local dsq = getCell():getGridSquare(tx, ty, z) or sq
    -- 9 Kas: kapi kanadi / cit ince (TW.wallRubbleShare), sandbox RubbleSize
    local k = TW.wallRubbleShare(info) * TW.rubbleScale()
    RB.add(dsq, mat, 0.2 * k, cr, cg, cb)
    if dsq ~= sq then RB.add(sq, mat, 0.09 * k, cr, cg, cb) end
  end
end
Events.OnClientCommand.Add(onClientCommand)

-- 28 Eki mobil kirici (Machines.lua M.crushAll): motoru calisan kiricilar saniyede bir hunidekini kirar. Tek oyunculuda
-- da burada calisir (server/ klasoru yuklenir); MP istemcisi dosyanin basinda doner.
local crushMs = 0
Events.OnTick.Add(function()
  local now = getTimestampMs()
  if isServer() then G.tick(now) end
  if now < crushMs or isGamePaused() then return end
  crushMs = now + 1000
  TW.Machines.crushAll(1.0)
  TW.Machines.bladeIdle()
end)
