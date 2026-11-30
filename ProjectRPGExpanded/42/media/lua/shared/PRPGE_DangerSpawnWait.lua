-- Survivor PDA 1.0.12 (player report: an A-Life raid sent goons and one came in as a zombie): the game fires
-- OnZombieCreate INSIDE createZombie, so an NPC mod's body (Project A-Life makes its people from zombies, then marks
-- them) is still a plain zombie when that event runs. World danger then set its speed and health. Now the first look
-- at a zombie waits one tick: by then the NPC mod has marked its body and PRPGE_NPCs.IsNPC leaves it alone.
local Danger=require('RPG_Shared_WorldDanger')
local W={queue={},n=0,MAX=600}
if Danger.PRPGE_SpawnWait then return Danger.PRPGE_SpawnWait end
local apply=Danger.applyZombie
W.apply=apply
local function tagged(z)
 local ok,md=pcall(function() return z:getModData() end)
 return ok and md and md.RPGWorldDangerStage67~=nil
end
function Danger.applyZombie(zombie,authority,ctx)
 if zombie==nil or W.now or tagged(zombie) then return W.apply(zombie,authority,ctx) end
 if W.n>=W.MAX then return false end   -- a huge cell load: the passes look again later
 W.n=W.n+1;W.queue[W.n]={zombie,authority,ctx}
 return false
end
function W.Flush()
 if W.n<=0 then return end
 local q,n=W.queue,W.n
 W.queue,W.n={},0
 local ctx=Danger.RecentContext and Danger.RecentContext() or nil
 W.now=true
 for i=1,n do
  local e=q[i]
  local ok,err=pcall(W.apply,e[1],e[2],e[3] or ctx)   -- W.apply: a compat may wrap it (monster mods)
  if not ok and not W.warned then W.warned=true;print('[Survivor PDA] world danger check failed: '..tostring(err)) end
 end
 W.now=nil
end
Danger.PRPGE_SpawnWait=W
local okT,Tick=pcall(require,'PRPGE_Tick')
if okT and type(Tick)=='table' and Tick.Add then Tick.Add(W.Flush,1,'DangerSpawnWait') end
return W
