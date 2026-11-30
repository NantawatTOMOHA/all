-- v0.10.113: the Survivor PDA in grid inventories. Never a dependency: each part runs only when that mod is active
-- (PRPGE_Compat), otherwise it is skipped and the game's own inventory is untouched.
--  * Knox Inventory (Tarkov-style UI, KnoxInventory / KnoxInventoryBeta): the PDA lies flat, 2 cells wide and 1 high
--    (its size table KnoxFootprintData: items per tile x 100 + w x 10 + h), drawn with its own wide picture
--    (Item_PRPGE_SurvivorPDA_Wide.png; the tall one when the player turns it) instead of the small square icon.
--  * Inventory Tetris: 2 x 1 (TetrisItemData.registerItemDefinitions), one per cell.
-- Applied at load, on boot and on game start (idempotent): whichever order the mods load in.
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
local Compat=require 'PRPGE_Compat'
local G={TYPES={'Base.PRPGE_SurvivorPDA'},W=2,H=1,
 WIDE='media/textures/Item_PRPGE_SurvivorPDA_Wide.png',TALL='media/textures/Item_PRPGE_SurvivorPDA_Tall.png'}
-- 1.0.12 (user): small items of the mod in one cell, stacked: Evil Blood 1 x 1, 99 per tile
G.SMALL={['RPGSkillTree.Evil_Blood']={w=1,h=1,stack=99},['RPGSkillTree.Evil_Soul']={w=1,h=1,stack=99},['Base.PRPGE_TicketXP']={w=1,h=1,stack=99},['Base.PRPGE_TicketBox']={w=1,h=1,stack=99},['Base.PRPGE_TicketBlood']={w=1,h=1,stack=99},['Base.PRPGE_TicketSoul']={w=1,h=1,stack=99},['Base.PRPGE_TicketMoney']={w=1,h=1,stack=99},['Base.PRPGE_EvilMarrow']={w=1,h=1,stack=99},['Base.PRPGE_EvilBile']={w=1,h=1,stack=99},['Base.PRPGE_TicketMarrow']={w=1,h=1,stack=99},['Base.PRPGE_TicketBile']={w=1,h=1,stack=99}}   -- user: 99 a stack (big stacks made moving them heavy)
local pics=nil
local function pictures()
 if pics==nil then pics={wide=getTexture(G.WIDE),tall=getTexture(G.TALL)} end
 return pics.wide,pics.tall
end
function G.IsPDA(item)
 local ok,t=pcall(item.getFullType,item)   -- 1.0.12: asked for every tile every frame - no new function each time
 if not ok then return false end
 for _,x in ipairs(G.TYPES) do if t==x then return true end end
 return false
end
-- The picture over a Knox tile: wide on a flat tile, tall on a turned one, fitted (never stretched) and centred,
-- lifted with the tile under the mouse; nothing while Knox hides the tile (a search) or drops it in (a moment).
function G.KnoxPicture(ui,e,alpha)
 local V,T,KG=KnoxGridView,KnoxTheme,KnoxGrid
 local item=e and e.item;if not (item and T and T.cell and KG and KG.dims) then return false end
 if KnoxSearch and not e.ghost and KnoxSearch.stateOf and KnoxSearch.stateOf(item) then return false end
 if V.settle and V.settle[item] and not e.ghost then return false end
 local wide,tall=pictures()
 local cs=T.cell;local w,h=KG.dims(e,e.r)
 local x,y,pw,ph
 -- 1.0.3: Knox 1.0 beta places tiles itself (a backpack's compartments have gaps between them): its tileRect, like its frame
 if type(ui.tileRect)=='function' then x,y,pw,ph=ui:tileRect(e);if not x then return false end
 else x,y=e.x*cs+1,e.y*cs+1;pw,ph=w*cs-1,h*cs-1 end
 if not e.ghost and V.liftPx then y=y-(V.liftPx(item) or 0) end
 if y<0 then y=0 end   -- Knox keeps a lifted tile of the first row inside the grid too
 local tex,tw,th=wide,128,64
 if h>w then tex,tw,th=tall,64,128 end
 if not tex then return false end
 local k=math.min(pw*.94/tw,ph*.88/th);local dw,dh=math.floor(tw*k),math.floor(th*k)
 ui:drawTextureScaled(tex,x+math.floor((pw-dw)/2),y+math.floor((ph-dh)/2),dw,dh,alpha or 1,1,1,1)
 return true
end
function G.Knox()
 if not Compat.Knox() then return false end
 if type(KnoxFootprintData)=='table' then
  for _,t in ipairs(G.TYPES) do KnoxFootprintData[t]=100+G.W*10+G.H end
  for t,s in pairs(G.SMALL) do KnoxFootprintData[t]=s.stack*100+s.w*10+s.h end
 end
 -- also as a Knox override (read before a size it measured and remembered), unless the player wrote their own line
 local F=KnoxFootprint
 if type(F)=='table' and type(F.overrides)=='table' then
  for t,s in pairs(G.SMALL) do local o=F.overrides[t];if not o or o.prpge then F.overrides[t]={w=s.w,h=s.h,stack=s.stack,prpge=true} end end
 end
 local V=KnoxGridView
 if type(V)=='table' and type(V.drawTile)=='function' and V.drawTile~=G.knoxDraw then
  local draw=V.drawTile
  G.knoxDraw=function(self,e,alpha,...)
   local item=e and e.item
   if not (item and G.IsPDA(item) and pictures()) then return draw(self,e,alpha,...) end
   -- Knox's own tile (frame, colour, meters, marks) without its square icon, then our picture
   local d=self.tileInfo and self:tileInfo(e);local had=d and d.hasTex
   if d then d.hasTex=false end
   local ok,a,b=pcall(draw,self,e,alpha,...)
   if d then d.hasTex=had end
   if not ok then error(a,0) end
   pcall(G.KnoxPicture,self,e,alpha)
   return a,b
  end
  V.drawTile=G.knoxDraw
 end
 return true
end
function G.Tetris()
 if not Compat.Tetris() then return false end
 if type(TetrisItemData)~='table' or type(TetrisItemData.registerItemDefinitions)~='function' then return false end
 if G.tetrisDone then return true end
 local pack={}
 for _,t in ipairs(G.TYPES) do pack[t]={width=G.W,height=G.H,maxStackSize=1} end
 for t,s in pairs(G.SMALL) do pack[t]={width=s.w,height=s.h,maxStackSize=s.stack} end   -- 1.0.12
 G.tetrisDone=pcall(TetrisItemData.registerItemDefinitions,pack)
 return G.tetrisDone
end
function G.Apply() pcall(G.Knox);pcall(G.Tetris) end
if Events then
 if Events.OnGameBoot then Events.OnGameBoot.Add(G.Apply) end
 if Events.OnGameStart then Events.OnGameStart.Add(G.Apply) end
end
G.Apply()
PRPGE_GridInventory=G
return G
