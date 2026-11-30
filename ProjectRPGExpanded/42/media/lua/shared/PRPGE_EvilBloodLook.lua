-- Survivor PDA 1.0.12 (user): Evil Blood (RPGSkillTree.Evil_Blood, the forge's material) has its own icon, a blood
-- bag (media/textures/Item_PRPGE_EvilBlood.png), instead of the game's red paint tin. The item's script is the
-- author's and stays as it is: its icon is set at boot (Item:DoParam 'Icon = ...' sets the name and the picture, as
-- the game's own script loader does). A saved item keeps the picture it was saved with (InventoryItem.load), so the
-- Evil Blood a survivor carries - bags too - gets the new picture when the game starts and on passes after (every 5 s, further apart while nothing needs it).
if PRPGE_EvilBloodLook then return PRPGE_EvilBloodLook end
local E={TYPE='RPGSkillTree.Evil_Blood',ICON='PRPGE_EvilBlood',EVERY=300}
function E.Script()
 local mgr=(ScriptManager and ScriptManager.instance) or (getScriptManager and getScriptManager())
 if not mgr then return false end
 local ok,s=pcall(function() return mgr:FindItem(E.TYPE) end)
 if not ok or not s then return false end
 if E.done==s then return true end
 pcall(function() s:DoParam('WorldStaticModel = '..E.ICON..'_Ground') end)   -- 1.0.12 (user: the icon lay giant on the ground): its own small 3D model
 if pcall(function() s:DoParam('Icon = '..E.ICON) end) then E.done=s;return true end
 return false
end
function E.Tex()
 if E.tex==nil then local ok,tx=pcall(getTexture,'media/textures/Item_'..E.ICON..'.png');E.tex=ok and tx or false end
 return E.tex or nil
end
E.BUDGET=200;E.wait=0;E.idle=0
-- the Evil Blood a survivor carries (the game finds it in the inventory and its bags), at most E.BUDGET per pass
local function fixAll(inv,tx)
 local ok,list=pcall(function() return inv:getAllTypeRecurse(E.TYPE) end);if not ok or not list then return 0 end
 local n,seen=0,0
 for i=0,list:size()-1 do
  local it=list:get(i);local okG,cur=pcall(function() return it:getTex() end)
  if not (okG and cur==tx) then if pcall(function() it:setTexture(tx) end) then n=n+1 end;seen=seen+1;if seen>=E.BUDGET then break end end
 end
 return n
end
-- the survivors of this game (clients and single player only: a dedicated server draws nothing); with nothing left
-- to fix the passes come further apart (up to about 5 minutes), something fixed brings them back
function E.Fix(force)
 if isServer and isServer() and not (isClient and isClient()) then return 0 end
 if not force then if E.wait>0 then E.wait=E.wait-1;return 0 end end
 local tx=E.Tex();if not tx then return 0 end
 local n=0
 if getSpecificPlayer then for i=0,3 do local p=getSpecificPlayer(i);if p then local ok,inv=pcall(function() return p:getInventory() end);if ok and inv then n=n+fixAll(inv,tx) end end end end
 if n>0 then E.idle=0 else E.idle=math.min(6,E.idle+1) end
 E.wait=math.floor(2^E.idle)-1
 return n
end
E.Script()
if Events then
 if Events.OnGameBoot then Events.OnGameBoot.Add(E.Script) end
 if Events.OnGameStart then Events.OnGameStart.Add(function() E.Script();pcall(E.Fix,true) end) end
end
do local okT,Tick=pcall(require,'PRPGE_Tick');if okT and type(Tick)=='table' and Tick.Add then Tick.Add(function() pcall(E.Fix) end,E.EVERY,'EvilBloodLook') end end
PRPGE_EvilBloodLook=E
return E
