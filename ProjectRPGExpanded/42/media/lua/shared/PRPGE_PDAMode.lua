-- v0.10.55: PDA mode (mod option "PDAMode", chosen when the world is set up).
--   1 = Permanent: the PDA is always available; there is no PDA item.
--   2 = Immersive (the default for a new world since v0.10.100, sandbox-options.txt): the PDA works only while the survivor carries a Survivor PDA
--       (any one, also someone else's). Without one the PDA, its hotkey and its HUD
--       are off. A new PDA is crafted from parts. Progress is never stored on the
--       device: it belongs to the survivor, however many PDAs they carry.
local M={TYPE='Base.PRPGE_SurvivorPDA',SHORT='PRPGE_SurvivorPDA',PERMANENT=1,IMMERSIVE=2}
-- A mod (sandbox) option only, read as the world was set up (not changed from the PDA).
function M.Mode()
 local g=SandboxVars and SandboxVars.ProjectRPGExpanded;local v=g and tonumber(g.PDAMode)
 return v==M.IMMERSIVE and M.IMMERSIVE or M.PERMANENT
end
-- 1.0.12 (profiler: asked ~11 times a frame): read the option directly, no nested calls
function M.Immersive() local g=SandboxVars and SandboxVars.ProjectRPGExpanded;return g~=nil and tonumber(g.PDAMode)==M.IMMERSIVE end
-- v0.10.56: immersive mode - a new character starts with a Survivor PDA (default on).
function M.StartWithPDA()
 local g=SandboxVars and SandboxVars.ProjectRPGExpanded
 if g and g.PDAStartWithPDA==false then return false end
 return true
end
local function now() return getTimestampMs and getTimestampMs() or 0 end
-- Any Survivor PDA anywhere in the survivor's inventory (bags included).
-- Cached briefly: the PDA asks every frame.
local cache=require('PRPGE_PlayerTables').New('PDAMode.cache')   -- v0.10.86
function M.Carries(p,fresh)
 if not p or not p.getInventory then return false end
 local c=cache[p];local t=now()
 if c and not fresh and t-c.at<250 then return c.v end
 local inv=p:getInventory();local v=false
 if inv and inv.getFirstTypeRecurse then
  local ok,item=pcall(function() return inv:getFirstTypeRecurse(M.TYPE) or inv:getFirstTypeRecurse(M.SHORT) end)
  v=ok and item~=nil
 end
 cache[p]={v=v,at=t};return v
end
----------------------------------------------------------------------------
-- v0.10.56: battery (immersive mode only). The charge is stored on the PDA item
-- (mod data, kept by the server): prpgeHasBat (false = no battery inside) and
-- prpgeBat (0..1). A PDA that never had data (crafted, older) holds the battery
-- it was built with, full. Mod option PDABatteryMinutes = minutes of use per full
-- battery; 0 turns the battery off (immersive PDAs then need no power).
----------------------------------------------------------------------------
M.BATTERY_TYPE='Base.Battery'
function M.BatteryMinutes()
 local g=SandboxVars and SandboxVars.ProjectRPGExpanded;local v=g and tonumber(g.PDABatteryMinutes)
 if v==nil then return 120 end
 return math.max(0,math.min(1440,v))
end
function M.BatteryOn()   -- 1.0.12: the same answer as Immersive() and BatteryMinutes()>0, in one call
 local g=SandboxVars and SandboxVars.ProjectRPGExpanded;if not g or tonumber(g.PDAMode)~=M.IMMERSIVE then return false end
 local v=tonumber(g.PDABatteryMinutes);return v==nil or v>0
end
-- Charge used per real second while the PDA is on.
function M.DrainPerSecond() local m=M.BatteryMinutes();return m>0 and 1/(m*60) or 0 end
function M.Charge(item)
 local md=item and item.getModData and item:getModData()
 if not md then return 0,false end
 if md.prpgeHasBat==nil then return 1,true end
 return math.max(0,math.min(1,tonumber(md.prpgeBat) or 0)),md.prpgeHasBat==true
end
function M.SetCharge(item,charge,has)
 local md=item and item.getModData and item:getModData();if not md then return end
 md.prpgeHasBat=has==true;md.prpgeBat=has and math.max(0,math.min(1,tonumber(charge) or 0)) or 0
end
function M.IsPDA(item)
 local ok,t=pcall(item.getFullType,item)   -- 1.0.12: asked several times a frame, no new function
 return ok and (t==M.TYPE or t==M.SHORT)
end
-- Every PDA the survivor carries (bags included).
function M.All(p)
 local out={};local inv=p and p.getInventory and p:getInventory()
 if not inv or not inv.getAllTypeRecurse then return out end
 local ok,list=pcall(function() return inv:getAllTypeRecurse(M.TYPE) end)
 if ok and list then for i=0,list:size()-1 do out[#out+1]=list:get(i) end end
 return out
end
-- The PDA in use: the one in the hand if it has power, else the most charged one.
-- v0.10.115: remembered for 250 ms (a recursive inventory search, asked every frame by the HUD, the bezel and
-- the drain); cleared by M.Forget on every battery change.
-- It is searched again at once when the item in the hand changes or the remembered PDA gains / loses power.
local bcache=require('PRPGE_PlayerTables').New('PDAMode.bcache')
local bestNow
local function powered(it) if not it then return false end;if not M.BatteryOn() then return true end;local c,h=M.Charge(it);return h and c>0 end
function M.Best(p)
 if not p then return nil end
 local c=bcache[p];local t=now();local prim=p.getPrimaryHandItem and p:getPrimaryHandItem() or nil
 if c and t-c.at<1000 and c.prim==prim and powered(c.v)==c.on then return c.v end
 local v=bestNow(p);bcache[p]={v=v,at=t,prim=prim,on=powered(v)};return v
end
bestNow=function(p)
 local prim=p and p.getPrimaryHandItem and p:getPrimaryHandItem()
 if prim and M.IsPDA(prim) then local c,h=M.Charge(prim);if not M.BatteryOn() or (h and c>0) then return prim end end
 local best,bc=nil,-1
 for _,it in ipairs(M.All(p)) do
  local c,h=M.Charge(it);local score=h and c or -.5
  if score>bc then best,bc=it,score end
 end
 if not best and M.Carries(p,true) then
  local inv=p:getInventory();local ok,it=pcall(function() return inv:getFirstTypeRecurse(M.TYPE) end);best=ok and it or nil
 end
 return best
end
-- 'ok' | 'none' (no PDA) | 'nobattery' | 'empty'.
local scache=require('PRPGE_PlayerTables').New('PDAMode.scache')
function M.Status(p,fresh)
 if not p then return 'none' end
 local c0=scache[p];local t=now()
 if c0 and not fresh and t-c0.at<250 then return c0.v end
 local v
 if not M.Carries(p,fresh) then v='none'
 elseif not M.BatteryOn() then v='ok'
 else
  local c,h=M.Charge(M.Best(p))
  v=not h and 'nobattery' or c<=0 and 'empty' or 'ok'
 end
 scache[p]={v=v,at=t};return v
end
function M.Forget(p) cache[p]=nil;scache[p]=nil;bcache[p]=nil end
-- The PDA (and its HUD) is usable: permanent mode, or carrying a working one.
function M.Available(p) return not M.Immersive() or M.Status(p)=='ok' end
PRPGE_PDAMode=M
return M
