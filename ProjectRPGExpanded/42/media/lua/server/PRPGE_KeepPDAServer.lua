-- Survivor PDA 1.0.12 (Workshop request, Extraction mode: 'an option to keep the PDA on you ... where you die and respawn'):
-- world option 'Keep the PDA after death' (PDAKeepOnDeath, immersive mode). A survivor who dies carrying a Survivor PDA
-- keeps it: the server takes it off the body (no copy stays on the corpse), keeps its battery charge by player name
-- (world mod data PRPGE_KeptPDA) and gives it to that player's next living survivor - a new character, or the same one
-- brought back by another mod. One who already carries a PDA (a starting one) keeps that one. Server only (SP too).
local K={KEY='PRPGE_KeptPDA',TYPE='Base.PRPGE_SurvivorPDA',EVERY=60}
local function authority() return not (isClient and isClient()) end
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function ms() return getTimestampMs and getTimestampMs() or 0 end
local function mode() local ok,M=pcall(require,'PRPGE_PDAMode');return ok and type(M)=='table' and M or nil end
function K.On()
 local g=SandboxVars and SandboxVars.ProjectRPGExpanded;if not (g and g.PDAKeepOnDeath==true) then return false end
 local M=mode();return M~=nil and M.Immersive()
end
local function store() if not ModData or not ModData.getOrCreate then K._mem=K._mem or {};return K._mem end;return ModData.getOrCreate(K.KEY) end
local function uname(p) local ok,u=pcall(p.getUsername,p);u=ok and u and tostring(u) or '';return u end
local function pdas(p)
 local inv=p and p.getInventory and p:getInventory();if not inv then return {} end
 local ok,list=pcall(inv.getAllTypeRecurse,inv,K.TYPE);local out={}
 if ok and list then for i=0,list:size()-1 do out[#out+1]=list:get(i) end end
 return out
end
-- the dying survivor: the PDA comes off the body, its charge kept for the player's next survivor
function K.Died(p)
 if not authority() or not p or not K.On() then return false end
 local u=uname(p);if u=='' then return false end
 local list=pdas(p);if #list==0 then return false end
 local M=mode();local best,bc,bh=nil,-1,true
 for _,it in ipairs(list) do local c,h=M.Charge(it);local s=h and c or -.5;if s>bc then best,bc,bh=it,c,h end end
 for _,it in ipairs(list) do
  local box=it.getContainer and it:getContainer()
  if box then pcall(box.DoRemoveItem,box,it);if not single() and sendRemoveItemFromContainer then pcall(sendRemoveItemFromContainer,box,it) end end
 end
 store()[u]={at=ms(),c=math.max(0,math.min(1,tonumber(bc) or 1)),h=bh~=false}
 return true
end
-- a living survivor of a player with a kept PDA gets it back (once)
function K.Give(p)
 if not p or (p.isDead and p:isDead()) then return false end
 local u=uname(p);if u=='' then return false end
 local all=store();local rec=all[u];if type(rec)~='table' then return false end
 all[u]=nil
 if #pdas(p)>0 then return false end   -- already carries one (a starting PDA): nothing more
 local inv=p:getInventory();local ok,item=pcall(inv.AddItem,inv,K.TYPE)
 if not ok or not item then return false end
 local M=mode();if M then M.SetCharge(item,rec.c,rec.h) end
 if not single() and sendAddItemToContainer then pcall(sendAddItemToContainer,inv,item) end
 return true
end
function K.Run()
 if not authority() then return end
 local all=store();local any=false;for _ in pairs(all) do any=true;break end;if not any then return end
 local list={}
 if single() then local p=getSpecificPlayer and getSpecificPlayer(0);if p then list[1]=p end
 elseif getOnlinePlayers then local l=getOnlinePlayers();if l then for i=0,l:size()-1 do list[#list+1]=l:get(i) end end end
 for _,p in ipairs(list) do pcall(K.Give,p) end
end
if authority() then
 local function died(c) if c and instanceof and instanceof(c,'IsoPlayer') then local ok,err=pcall(K.Died,c);if not ok then print('[Survivor PDA] keep PDA: '..tostring(err)) end end end
 if Events and Events.OnPlayerDeath then Events.OnPlayerDeath.Add(died) end
 local okT,T=pcall(require,'PRPGE_Tick');if okT and type(T)=='table' and T.Add then T.Add(K.Run,K.EVERY,'KeepPDA') end
end
PRPGE_KeepPDAServer=K
return K
