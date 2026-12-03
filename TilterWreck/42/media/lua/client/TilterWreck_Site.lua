-- Collapse (TilterWreck) - YIKIM SAHASI (31 Eki): yikilmis binanin alani (Demolish razedList: sinir + 2 kare) bir is
-- sahasidir. Oyuncu sahanin icindeyken 2 sn'de bir kalan moloz sayilir (parca + 2B yigin, TWClearDebrisAction.amountOn)
-- ve ustunde yazar; sifira inince "saha temizlendi" (oyuncu basina bir kez, oyuncu ModData twSites). Sag tik > "Clear
-- demolition site (N)": sahadaki butun molozlu kareler en yakin komsu sirasiyla kuyruga girer (yuruyus kisa).
require "TilterWreck/Demolish"
require "TimedActions/TWClearDebrisAction"

local TW = TilterWreck
local S = { key = nil, n = -1, t = 0 }
TW.Site = S

--- (x, y) noktasini iceren yikim sahasi (razedList kaydi: { x0, y0, x1, y1, zb, zt, key = } ) ya da nil
function TW.siteAt(x, y)
  for _, r in ipairs(TW.razedList or {}) do
    if x >= r[1] and x <= r[3] and y >= r[2] and y <= r[4] then return r end
  end
  return nil
end

--- sahadaki molozlu kareler ve toplam miktar (yuklu kareler; parcalar zemin katina duser ama her kat taranir)
function TW.siteDebris(r)
  local cell = getCell()
  local list, total = {}, 0
  for z = r[5] or 0, r[6] or 0 do
    for x = r[1], r[3] do
      for y = r[2], r[4] do
        local s = cell:getGridSquare(x, y, z)
        if s then
          local n = TWClearDebrisAction.amountOn(s)
          if n > 0 then
            list[#list + 1] = s
            total = total + n
          end
        end
      end
    end
  end
  return list, total
end

--- en yakin komsu sirasi (kat farki 10 kare sayilir): her adimda kalanlarin en yakini
function TW.siteOrder(list, px, py, pz)
  local left, out = {}, {}
  for i, s in ipairs(list) do left[i] = s end
  local cx, cy, cz = px, py, pz or 0
  while #left > 0 do
    local bi, bd = 1, nil
    for i, s in ipairs(left) do
      local dx, dy, dz = s:getX() - cx, s:getY() - cy, (s:getZ() - cz) * 10
      local d = dx * dx + dy * dy + dz * dz
      if not bd or d < bd then bi, bd = i, d end
    end
    local s = table.remove(left, bi)
    out[#out + 1] = s
    cx, cy, cz = s:getX(), s:getY(), s:getZ()
  end
  return out
end

local function cleared(pl, key)
  local md = pl:getModData()
  return type(md.twSites) == "table" and md.twSites[key] == true
end

local function markCleared(pl, key)
  local md = pl:getModData()
  if type(md.twSites) ~= "table" then md.twSites = {} end
  md.twSites[key] = true
end

--- sahadaysa kalan molozu yazar; temizlenince bir kez bildirir
function S.refresh(pl)
  local r = TW.siteAt(math.floor(pl:getX()), math.floor(pl:getY()))
  if not r then S.key, S.n = nil, -1; return end
  local _, total = TW.siteDebris(r)
  local key = r.key
  if key == S.key and total == S.n then return end
  local was = key == S.key and S.n or -1
  S.key, S.n = key, total
  if total > 0 then
    if TW.showStatusText and not TW.showStatusText() then return end
    pl:setHaloNote(getText("IGUI_TW_SiteDebris") .. " " .. total, 230, 200, 120, 300)
  elseif not cleared(pl, key) then
    markCleared(pl, key)
    -- yikimdan hemen sonra parcalar daha dususte olabilir: yalniz moloz gorulmusse (was > 0) kutlanir
    if was > 0 then
      pl:setHaloNote(getText("IGUI_TW_SiteCleared"), 90, 255, 110, 500)
      TW.log("yikim sahasi temizlendi: " .. key)
    end
  end
end

local function onTick()
  local now = getTimestampMs()
  if now < S.t then return end
  S.t = now + 2000
  local pl = getPlayer()
  if not pl or pl:getVehicle() then return end
  local ok, err = pcall(S.refresh, pl)
  if not ok then TW.log("saha hatasi: " .. tostring(err)) end
end
Events.OnTick.Add(onTick)

local function menu(player, context, worldobjects)
  local sq = nil
  for _, o in ipairs(worldobjects) do
    sq = o:getSquare()
    if sq then break end
  end
  local r = sq and TW.siteAt(sq:getX(), sq:getY())
  if not r then return end
  local list = TW.siteDebris(r)
  if #list < 2 then return end
  context:addOption(getText("ContextMenu_TW_ClearSite") .. " (" .. #list .. ")", list, function(l)
    local pl = getSpecificPlayer(player)
    ISTimedActionQueue.clear(pl)
    TWClearDebrisAction.queueChain(pl, TW.siteOrder(l, pl:getX(), pl:getY(), pl:getZ()))
  end)
end
Events.OnFillWorldObjectContextMenu.Add(menu)
