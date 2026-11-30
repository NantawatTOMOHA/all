-- Survivor PDA 1.0.5: Guns of Marz (only while that mod is active; never a dependency). Guns of Marz has its own ammo
-- (boxes and magazines MarzGuns.*, loose rounds SWMG.* in its current build, MarzGuns.* in the older one) and its option
-- "Enable Vanilla Ammo Replacement" (on by default) turns the vanilla boxes into its own: a job asking for a vanilla box
-- could never be done (player report).
--  * Always (Guns of Marz active): its ammo counts as the vanilla ammo of the same calibre (T.SAME groups: trader
--    jobs, purchases and mission deliveries take either), and the Tactician loot bonus knows its ammo.
--  * With its vanilla ammo replacement on: what Survivor PDA asks for and gives - trader shops, wants and jobs, mission
--    deliveries and rewards, A-Life demands, ammo supplies, ammo drops and Mystery Box ammo - is its ammo instead.
-- Only item types its scripts really have are used (checked with the game's script manager).
local G={DONE_SAME=false,DONE_SWAP=false}
G.BOX='MarzGuns.';G.ROUND={'SWMG.','MarzGuns.'}
G.BOXES={
 ['Base.Bullets9mmBox']={'9x19_Box'},['Base.Bullets45Box']={'45_Box'},['Base.Bullets44Box']={'44_Box'},
 ['Base.Bullets38Box']={'38_Box'},['Base.Bullets357Box']={'357_Box'},
 ['Base.ShotgunShellsBox']={'12Gauge_Box_Buckshot','12Gauge_Box_Slug'},['Base.3030Box']={'3030_Box'},
 ['Base.308Box']={'308_Box','762x51_Box'},['Base.223Box']={'223_Box'},
 ['Base.556Box']={'556x45_Box','556x45_Box_HollowPoint','556x45_Box_ArmorPiercing','556x45_Box_Subsonic','556x45_Box_Overpressured'},
}
G.ROUNDS={
 ['Base.Bullets9mm']={'9x19_Bullet'},['Base.Bullets45']={'45_Bullet'},['Base.Bullets44']={'44_Bullet'},
 ['Base.Bullets38']={'38_Bullet'},['Base.Bullets357']={'357_Bullet'},
 ['Base.ShotgunShells']={'12Gauge_Shell_Buckshot','12Gauge_Shell_Slug'},['Base.3030Bullets']={'3030_Bullet'},
 ['Base.308Bullets']={'308_Bullet','762x51_Bullet'},['Base.223Bullets']={'223_Bullet'},
 ['Base.556Bullets']={'556x45_Bullet','556x45_Bullet_HollowPoint','556x45_Bullet_ArmorPiercing','556x45_Bullet_Subsonic','556x45_Bullet_Overpressured'},
}
G.MAGS={
 ['Base.556Clip']={'556x45Magazine30_STANAG','556x45Magazine20_STANAG','556x45Magazine30_G36'},
 ['Base.9mmClip']={'9x19Magazine15_M92FS','9x19Magazine17_GLOCK','9x19Magazine13_HIPOWER','9x19Magazine10_P226'},
}
-- the loose round of a box (for the Tactician bonus: a looted box may give rounds)
G.BOX_ROUND={['Base.Bullets9mmBox']='Base.Bullets9mm',['Base.Bullets45Box']='Base.Bullets45',['Base.Bullets44Box']='Base.Bullets44',
 ['Base.Bullets38Box']='Base.Bullets38',['Base.Bullets357Box']='Base.Bullets357',['Base.ShotgunShellsBox']='Base.ShotgunShells',
 ['Base.3030Box']='Base.3030Bullets',['Base.308Box']='Base.308Bullets',['Base.556Box']='Base.556Bullets',['Base.223Box']='Base.223Bullets'}
function G.On()
 local ok,C=pcall(require,'PRPGE_Compat')
 return ok and type(C)=='table' and C.Active~=nil and (C.Active('GunsOfMarz') or C.Active('MarzGuns'))
end
-- its vanilla ammo replacement (nil while the world's settings are not loaded yet)
function G.Replacing()
 if type(SandboxVars)~='table' then return nil end
 local v=SandboxVars.MarzGuns;return type(v)=='table' and v.VanillaAmmoReplacement==true
end
local known={}
function G.Exists(t)
 if known[t]~=nil then return known[t] end
 local mgr=ScriptManager and ScriptManager.instance or getScriptManager and getScriptManager()
 local ok,it=false,nil;if mgr then ok,it=pcall(function() return mgr:FindItem(t) end) end
 known[t]=ok and it~=nil;return known[t]
end
-- the Guns of Marz items of a vanilla item type, the closest first (only those that exist)
function G.Equivalents(v)
 local out={}
 local function add(prefixes,names) for _,n in ipairs(names or {}) do for _,pre in ipairs(prefixes) do local t=pre..n;if G.Exists(t) then out[#out+1]=t;break end end end end
 if G.BOXES[v] then add({G.BOX},G.BOXES[v]) elseif G.ROUNDS[v] then add(G.ROUND,G.ROUNDS[v]) elseif G.MAGS[v] then add({G.BOX},G.MAGS[v]) end
 return out
end
-- what to ask for / give instead of a vanilla item (itself when there is nothing to swap)
function G.Swap(v)
 if type(v)~='string' or not G.On() or G.Replacing()~=true then return v end
 return G.Equivalents(v)[1] or v
end
local function swapField(e,f) if type(e)=='table' and type(e[f])=='string' then local s=G.Swap(e[f]);if s~=e[f] then e[f]=s;G.swapped=(G.swapped or 0)+1 end end end
local function swapList(l,f) for _,e in ipairs(type(l)=='table' and l or {}) do swapField(e,f) end end
local function need(m) local ok,v=pcall(require,m);if ok and type(v)=='table' then return v end end
-- 1. Guns of Marz ammo counts as the vanilla ammo of its calibre (T.SAME), the Tactician bonus knows it
function G.Same()
 if G.DONE_SAME or not G.On() then return false end
 G.DONE_SAME=true
 local T=need('PRPGE_TradersData')
 if T and type(T.SAME)=='table' then
  for _,map in ipairs({G.BOXES,G.ROUNDS,G.MAGS}) do
   for v in pairs(map) do
    local eq=G.Equivalents(v)
    if #eq>0 then
     local g=T.SameOf and T.SameOf(v)
     if not g then g={v};T.SAME[#T.SAME+1]=g end
     for _,x in ipairs(eq) do local has=false;for _,y in ipairs(g) do if y==x then has=true end end;if not has then g[#g+1]=x end end
    end
   end
  end
  T.SAME_REV=(tonumber(T.SAME_REV) or 0)+1
 end
 local TC=need('PRPGE_TacticianCore')
 if TC and type(TC.AMMO)=='table' then
  for v,r in pairs(G.BOX_ROUND) do
   local round=G.Equivalents(r)[1]
   if round then for _,b in ipairs(G.Equivalents(v)) do TC.AMMO[b]=round end;TC.AMMO[round]=round end
  end
  for v in pairs(G.ROUNDS) do for _,x in ipairs(G.Equivalents(v)) do TC.AMMO[x]=TC.AMMO[x] or x end end
 end
 return true
end
-- 2. with its vanilla ammo replacement on: what we ask for and give is its ammo
function G.SwapData()
 if G.DONE_SWAP or not G.On() then return false end
 local r=G.Replacing();if r==nil then return false end   -- the world's settings are not loaded yet: later
 G.DONE_SWAP=true
 if not r then return false end
 local T=need('PRPGE_TradersData')
 if T then
  for _,tab in ipairs({T.SELLS,T.BUYS,T.MISSIONS}) do for _,l in pairs(type(tab)=='table' and tab or {}) do swapList(l,'item') end end
  if type(T.WORTH)=='table' then for v in pairs(G.BOXES) do local s=G.Swap(v);if s~=v and T.WORTH[v] then T.WORTH[s]=T.WORTH[v] end end
   for v in pairs(G.ROUNDS) do local s=G.Swap(v);if s~=v and T.WORTH[v] then T.WORTH[s]=T.WORTH[v] end end end
 end
 local P=need('PRPGE_TraderPool')
 if P and type(P.DEFAULT)=='table' then for _,kind in ipairs({'sells','buys'}) do for _,l in pairs(P.DEFAULT[kind] or {}) do swapList(l,'item') end end end
 local SD=need('PRPGE_StoryData')
 if SD and type(SD.STORIES)=='table' then
  for _,st in pairs(SD.STORIES) do
   for _,def in pairs(type(st)=='table' and type(st.steps)=='table' and st.steps or {}) do
    if type(def)=='table' then
     for _,grp in pairs(type(def.need)=='table' and def.need or {}) do swapList(grp,'t');for _,g in ipairs(type(grp)=='table' and grp or {}) do if type(g.alt)=='table' then for i,a in ipairs(g.alt) do g.alt[i]=G.Swap(a) end end end end
     swapList(def.gift,'t')
    end
   end
  end
 end
 local SU=need('PRPGE_Supplies')
 if SU and type(SU.POOLS)=='table' then for _,l in pairs(SU.POOLS) do if type(l)=='table' then for i,v in ipairs(l) do l[i]=G.Swap(v) end end end end
 local AD=need('RPG_Shared_AmmoDrops')
 if AD and type(AD.entries)=='table' then swapList(AD.entries,'ammo') end
 local B=need('PRPGE_BoxBalance')
 if B and type(B.CANDIDATES)=='table' then
  for _,rows in pairs(B.CANDIDATES) do for _,row in ipairs(type(rows)=='table' and rows or {}) do if type(row)=='table' and type(row[1])=='string' then local s=G.Swap(row[1]);if s~=row[1] then row[1]=s;G.swapped=(G.swapped or 0)+1 end end end end
  if B.UpdatePool then B._poolReady=false;pcall(B.UpdatePool) end
 end
 return true
end
function G.Apply() local a=G.Same();local b=G.SwapData();return a or b end
if Events then
 for _,e in ipairs({'OnInitGlobalModData','OnGameStart','OnServerStarted'}) do
  if Events[e] and Events[e].Add then Events[e].Add(function() local ok,err=pcall(G.Apply);if not ok then print('[Survivor PDA][Guns of Marz] '..tostring(err)) end end) end
 end
end
PRPGE_GunsOfMarz=G
return G
