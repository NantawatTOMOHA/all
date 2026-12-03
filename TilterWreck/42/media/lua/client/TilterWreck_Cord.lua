-- Collapse (TilterWreck) - fitil sag tik menusu (1 Kas, Cord.lua): envanterde infilakli / yavas fitil varken tiklanan
-- karenin duvarlari boyunca ("Lay det cord" > kuzey / bati / dogu / guney duvari) ya da oyuncudan o kareye duz hat
-- ("Line to here"); ates kaynagi varken tiklanan kareye yakin fitil parcasi "Light fuse". Secilen is TWCordAction.
require "TilterWreck/Cord"
require "TimedActions/TWCordAction"

local TW = TilterWreck
local DIRS = { N = "ContextMenu_TW_CordWall_N", W = "ContextMenu_TW_CordWall_W", E = "ContextMenu_TW_CordWall_E", S = "ContextMenu_TW_CordWall_S" }

local function lay(pl, mode, sq, side, count, cord)
  if mode == "wall" then
    if not luautils.walkAdjWall(pl, sq, side == "N", true) then return end
  end
  ISTimedActionQueue.add(TWCordAction:new(pl, sq, mode, side, count, cord))
end

local function light(pl, c)
  if not luautils.walkAdj(pl, c.s, true) then return end
  ISTimedActionQueue.add(TWCordAction:new(pl, c.s, "light", nil, 0, nil))
end

local function menu(player, context, worldobjects)
  local pl = getSpecificPlayer(player)
  if not pl or pl:getVehicle() then return end
  local sq = nil
  for _, o in ipairs(worldobjects) do
    sq = o:getSquare()
    if sq then break end
  end
  if not sq or sq:getZ() ~= math.floor(pl:getZ()) then return end
  local inv = pl:getInventory()
  local cell = getCell()
  local x, y, z = sq:getX(), sq:getY(), sq:getZ()
  for _, cord in ipairs({ TW.DETCORD, TW.FUSE }) do
    local have = inv:getCountTypeRecurse(cord)
    if have > 0 then
      local opt = context:addOption(getText(cord == TW.DETCORD and "ContextMenu_TW_LayDetCord" or "ContextMenu_TW_LayFuse") .. " (" .. have .. ")")
      local sub = ISContextMenu:getNew(context)
      context:addSubMenu(opt, sub)
      if cord == TW.DETCORD then
        local edges = { { sq, "N", "N" }, { sq, "W", "W" }, { cell:getGridSquare(x + 1, y, z), "W", "E" }, { cell:getGridSquare(x, y + 1, z), "N", "S" } }
        for _, e in ipairs(edges) do
          local s, side = e[1], e[2]
          if s and TW.findWall(s, side) then
            local n = #TW.cordPlan("wall", s, side, pl:getX(), pl:getY(), have)
            if n > 0 then sub:addOption(getText(DIRS[e[3]]) .. " (" .. n .. ")", pl, lay, "wall", s, side, n, cord) end
          end
        end
      end
      local n = #TW.cordPlan("line", sq, nil, pl:getX(), pl:getY(), have)
      if n > 0 then sub:addOption(getText("ContextMenu_TW_CordLine") .. " (" .. n .. ")", pl, lay, "line", sq, nil, n, cord) end
    end
  end
  local c = TW.cordsNear(x + 0.5, y + 0.5, z, 1.5)[1]
  if c and TWCordAction.fireSource(pl) then context:addOption(getText("ContextMenu_TW_LightCord"), pl, light, c) end
end
Events.OnFillWorldObjectContextMenu.Add(menu)
