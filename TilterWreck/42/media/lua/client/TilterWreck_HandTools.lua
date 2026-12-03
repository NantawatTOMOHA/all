-- Collapse (TilterWreck) - el aleti sag tik menusu (30 Eki): envanterde salumo / levye varken tiklanan karenin
-- dort kenarindaki duvarlar (kendi N / W kenari + dogudaki karenin W'si + guneydekinin N'si) ve zemini - her alet kendi
-- alt menusunde, yalniz isleyebildigi hedeflerle ve sure tahminiyle. Secince alet ele alinir, duvarin onune yurunur
-- (vanilla luautils.walkAdjWall), TWWreckToolAction kuyruga eklenir.
require "TilterWreck/Tools"
require "TimedActions/TWWreckToolAction"

local TW = TilterWreck
local MAT = { plaster = "IGUI_TW_Mat_plaster", wood = "IGUI_TW_Mat_wood", brick = "IGUI_TW_Mat_brick", concrete = "IGUI_TW_Mat_concrete",
  metal = "IGUI_TW_Mat_metal", glass = "IGUI_TW_Mat_glass" }

--- profile uyan esya: once eldeki, sonra envanter
local function findItem(pl, prof)
  local h = pl:getPrimaryHandItem()
  if prof.match(h) then return h end
  local items = pl:getInventory():getItems()
  for i = 0, items:size() - 1 do
    local it = items:get(i)
    if prof.match(it) then return it end
  end
  return nil
end

local function go(pl, item, prof, sq, side)
  if side == "F" then
    if not luautils.walkAdj(pl, sq, true) then return end
  elseif not luautils.walkAdjWall(pl, sq, side == "N", true) then
    return
  end
  if pl:getPrimaryHandItem() ~= item then ISInventoryPaneContextMenu.equipWeapon(item, true, prof.twoHands, pl:getPlayerNum()) end
  ISTimedActionQueue.add(TWWreckToolAction:new(pl, sq, side, prof.id))
end

local function menu(player, context, worldobjects)
  if not TilterWreck.sandbox("HandTools", true) then return end    -- 9 Kas: sandbox
  local pl = getSpecificPlayer(player)
  if not pl or pl:getVehicle() then return end
  local sq = nil
  for _, o in ipairs(worldobjects) do
    sq = o:getSquare()
    if sq then break end
  end
  if not sq then return end
  -- 9 Kas: uyesi olmadigi safehouse (sunucu da reddeder - World.lua TW.mayBreak)
  if isClient() and SafeHouse and SafeHouse.isSafeHouse(sq, pl:getUsername(), true) ~= nil then return end
  local cell = getCell()
  local x, y, z = sq:getX(), sq:getY(), sq:getZ()
  local cands = { { sq, "N", "N" }, { sq, "W", "W" }, { cell:getGridSquare(x + 1, y, z), "W", "E" }, { cell:getGridSquare(x, y + 1, z), "N", "S" },
    { sq, "F", "F" } }
  for _, prof in ipairs(TW.HAND_TOOLS) do
    local item = findItem(pl, prof)
    if item then
      local sub = nil
      for _, c in ipairs(cands) do
        local s, side = c[1], c[2]
        local t = s and TW.toolSeconds(prof, s, side)
        if t then
          if not sub then
            local opt = context:addOption(getText(prof.label))
            sub = ISContextMenu:getNew(context)
            context:addSubMenu(opt, sub)
          end
          local label
          if side == "F" then label = getText("ContextMenu_TW_JackFloor")
          else label = getText("ContextMenu_TW_JackWall_" .. c[3]) .. " - " .. getText(MAT[TW.targetMat(s, side)] or MAT.plaster) end
          sub:addOption(label .. " (~" .. math.max(1, math.floor(t + 0.5)) .. " s)", pl, go, item, prof, s, side)
        end
      end
    end
  end
end
Events.OnFillWorldObjectContextMenu.Add(menu)
