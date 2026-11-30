-- v0.10.87: Node power (setting NodePower: x1 .. x5, x1 = the normal game). Every node effect is
-- multiplied for real, on the server and on the client alike:
--  * the reward rows of every class, ring, hybrid and prestige node (PRPGE_NodeRework): every reader
--    (class cores, ring and prestige totals, the effects page) sees the multiplied value;
--  * the specialty nodes of the original systems: item find, the endurance keystone chance, the ammo
--    collector drop chances, the blood / soul / sacrifice collector drop chances and the vault size
--    (weight and items; the number of tabs stays);
--  * the balance caps grow with it, with safety ceilings: a time or cost reduction never passes 90%,
--    a per-kill drop chance never passes 50%, a chance never passes 100%.
-- Values are set from the stored base each time (never multiplied again); the node cache is cleared.
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
local N=PRPGE_NodePower or {applied=1,rows={},caps={}}
N.MAX=3
N.SCALE={0.5,1,2,3}   -- 1.0.0: the choices of NodePowerScale
local CEIL_SAVE,CEIL_DROP=.90,.50
local NO_CEILING={axeDamage=true,bluntDamage=true,firearmDamage=true,shortBladeDamage=true,carry=true,regen=true,healthRecovery=true,runSpeed=true,
 longBladeDamage=true,shortBluntDamage=true,spearDamage=true,pistolDamage=true,rifleDamage=true,sniperDamage=true,assaultDamage=true,carbineDamage=true,shotgunDamage=true,   -- v0.10.89
 bandageDuration=true,treatmentSpeed=true}
function N.Factor()
 -- 1.0.0: NodePowerScale 1..4 = x0.5, x1, x2, x3 (default 2 = x1)
 local ok,v=pcall(function() return require('PRPGE_Settings').Get('NodePowerScale') end)
 local n=math.floor((ok and tonumber(v) or 2)+.5)
 return N.SCALE[n] or 1
end
local function each(fn)
 local D=require 'PRPGE_NodeRework'
 for _,stages in pairs(D.CLASSES) do for _,rows in pairs(stages) do for _,r in ipairs(rows) do fn(r) end end end
 for _,group in ipairs({D.RINGS,D.HYBRIDS,D.PRESTIGE}) do for _,def in pairs(group) do for _,r in ipairs(def.rewards or {}) do fn(r) end end end
end
local function ceiling(key)
 if key:sub(-6)=='Supply' or key:sub(-4)=='Find' or key=='AMMO_CAP' or key=='GUN_CAP' then return CEIL_DROP end   -- v0.10.89: + finds
 if NO_CEILING[key] or key:sub(-2)=='XP' or key=='XP_CAP' or key=='FIREARM_DAMAGE_CAP' or key=='MELEE_DAMAGE_CAP' or key=='CARRY_CAP'
  or key=='REGEN_CAP' or key=='HEALING_CAP' or key=='RUN_SPEED_CAP' then return math.huge end
 return CEIL_SAVE
end
-- The specialty systems of the original mod: their exported functions return node values.
-- Each wrapper remembers itself: if another module replaces the function later (PRPGE_HybridFeatures
-- and PRPGE_CollectorUpgrades do, depending on load order), the next apply wraps the new one.
-- A replacement may call the function it replaced (already wrapped): only the outermost call multiplies.
local mine,depth={},{}
local function wrapField(name,field,make)
 local ok,mod=pcall(require,name)
 if not ok or type(mod)~='table' or type(mod[field])~='function' then return end   -- not loadable yet: next apply
 local key=name..'.'..field
 if mod[field]==mine[key] then return end
 local base=mod[field];local scaled=make(base)
 local w=function(...)
  if (depth[key] or 0)>0 then return base(...) end
  depth[key]=1
  local ok2,a,b,c=pcall(scaled,...)
  depth[key]=0
  if not ok2 then error(a,0) end
  return a,b,c
 end
 mod[field]=w;mine[key]=w
end
local function wrap()
 wrapField('RPG_Shared_ItemFindChance','bonus',function(base) return function(nodes,...) return base(nodes,...)*N.applied end end)
 wrapField('RPG_Shared_EnduranceKeystone','chance',function(base) return function(nodes,...) return math.min(1,base(nodes,...)*N.applied) end end)
 wrapField('RPG_Shared_EvilDropChance','getProbability',function(base) return function(key,...) return math.min(1,base(key,...)*N.applied) end end)
 wrapField('RPG_Shared_DimensionalVault','limits',function(base) return function(nodes,...)
  local l=base(nodes,...);if l and l.active and N.applied~=1 then l.weight=l.weight*N.applied;l.count=math.max(1,math.floor(l.count*N.applied+.5)) end;return l end end)
 -- the permanent (prestige) budget grows like the ordinary one; ordinary + permanent stays under the ceiling
 wrapField('PRPGE_Balance','PermanentCap',function(base) return function(field,...)
  local v=base(field,...);if N.applied==1 or type(field)~='string' then return v end
  return math.min(v*N.applied,math.max(v,ceiling(field))) end end)
 local function total(base,fieldArg) return function(value,nodes,a,b,...)
  local v=base(value,nodes,a,b,...);local field=fieldArg(a,b)
  if N.applied==1 or type(field)~='string' or type(v)~='number' then return v end
  return math.min(v,ceiling(field)) end end
 wrapField('PRPGE_Balance','Field',function(base) return total(base,function(a) return a end) end)
 wrapField('PRPGE_Balance','Limited',function(base) return total(base,function(a,b) return b end) end)
end
function N.Apply(force)
 wrap()
 local m=N.Factor()
 if m==N.applied and not force then return m end
 each(function(r) if r._base==nil then r._base=r.value end;r.value=r._base*m end)
 local B=require 'PRPGE_Balance'
 for k,v in pairs(B.CAPS) do if N.caps['CAPS.'..k]==nil then N.caps['CAPS.'..k]=v end;B.CAPS[k]=math.min(N.caps['CAPS.'..k]*m,math.max(N.caps['CAPS.'..k],ceiling(k))) end
 for k,v in pairs(B) do
  if type(v)=='number' and k:sub(-4)=='_CAP' then if N.caps[k]==nil then N.caps[k]=v end;B[k]=math.min(N.caps[k]*m,math.max(N.caps[k],ceiling(k))) end
 end
 local okA,A=pcall(require,'RPG_Shared_AmmoDrops')
 if okA and type(A)=='table' and type(A.entries)=='table' then
  for _,e in ipairs(A.entries) do if e._base==nil then e._base=e.percent end;e.percent=math.min(CEIL_DROP*100,e._base*m) end
 end
 N.applied=m
 local okC,C=pcall(require,'PRPGE_NodeCache');if okC and C.Clear then C.Clear() end
 return m
end
-- "+5%" written on a node becomes the real value ("+15%" at x3).
-- v0.10.88: string.match, never gsub with a function: Kahlua passes only the FIRST capture to a gsub
-- function (the number arrived as nil and every node read "+0%" above x1).
function N.Number(v)
 local txt=string.format('%.2f',tonumber(v) or 0)
 txt=string.gsub(txt,'0+$','');txt=string.gsub(txt,'%.$','')
 return txt
end
function N.Text(s)
 if N.applied==1 or type(s)~='string' then return s end   -- v0.10.112: x0.5 too ("+5%" reads "+2.5%")
 local sign,num,rest=string.match(s,'^([+-])([%d%.]+)%%(.*)$')
 if not sign or not tonumber(num) then return s end
 return sign..N.Number(tonumber(num)*N.applied)..'%'..rest
end
if not PRPGE_NodePower and Events then
 if Events.OnGameStart then Events.OnGameStart.Add(function() pcall(N.Apply) end) end
 if Events.OnServerStarted then Events.OnServerStarted.Add(function() pcall(N.Apply) end) end
 if Events.EveryOneMinute then Events.EveryOneMinute.Add(function() pcall(N.Apply) end) end
end
PRPGE_NodePower=N
pcall(N.Apply)
return N
