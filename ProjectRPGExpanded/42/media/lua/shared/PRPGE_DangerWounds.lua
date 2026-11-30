-- v0.10.94 (Survivor PDA): the damage zombies do and the infection of their wounds follow the danger stage.
-- Runs where health is decided: the single player game or the server (never on an MP client).
-- Damage: a zombie hit ("ZOMBIE" damage) is scaled to the stage's damage (the difference is taken from / given
-- back to the general health right away). Infection: a scratch, laceration or bite that appears on a player within
-- 2 s of a zombie hit gets the stage's chance (the game's own roll is replaced); someone already infected is never
-- cured. Fake infection (hypochondria) is left alone.
local Rules=require 'PRPGE_DangerRules'
local Danger=require 'PRPGE_DangerForce'   -- the stage an admin fixed counts too
local W={state={},hit={},busy=false,seen={},last=0,log={}}
W.WINDOW_MS=2000;W.SWEEP_MS=250
local function authority() return not (type(isClient)=='function' and isClient()) end
local function now() if getTimestampMs then return getTimestampMs() end;return os.time()*1000 end
local function key(p)
 local ok,name=pcall(function() return p:getUsername() end)
 if ok and name then return tostring(name) end;return tostring(p)
end
local function isPlayer(p) return p~=nil and (type(instanceof)~='function' or instanceof(p,'IsoPlayer')) end
local function stageValues() return Rules.Values(math.max(1,math.min(5,math.floor(tonumber(Danger.stage()) or 1)))) end
function W.Players()
 local t={}
 if type(isServer)=='function' and isServer() and getOnlinePlayers then
  local list=getOnlinePlayers();if list then for i=0,list:size()-1 do t[#t+1]=list:get(i) end end
 else
  local n=getNumActivePlayers and getNumActivePlayers() or 1
  for i=0,math.max(0,n-1) do local p=getSpecificPlayer(i);if p then t[#t+1]=p end end
 end
 return t
end
function W.Snapshot(p)
 local bd=p:getBodyDamage();local parts=bd:getBodyParts();local s={infected=bd:IsInfected(),parts={}}
 for i=0,parts:size()-1 do
  local part=parts:get(i)
  s.parts[i]={bite=part:bitten(),cut=part:isCut(),scratch=part:scratched(),infected=part:IsInfected()}
 end
 return s
end
local function roll(chance) return chance>=100 or (chance>0 and ZombRand(10000)<chance*100) end
-- New wounds of one player since the last look (only within the window after a zombie hit).
function W.Check(p)
 local k=key(p);local cur=W.Snapshot(p);local prev=W.state[k];W.state[k]=cur
 local hit=W.hit[k]
 -- 1.0.5: "Danger controls infection" off: the game's own roll stands (the stage still scales the damage)
 if not prev or not hit or now()-hit>W.WINDOW_MS or not Rules.Enabled() or not Rules.InfectionOn() then return 0 end
 local v=stageValues();local bd=p:getBodyDamage();local parts=bd:getBodyParts();local changed=0;local any=false
 for i,c in pairs(cur.parts) do
  local o=prev.parts[i] or {}
  local kind=(c.bite and not o.bite and 'bite') or (c.cut and not o.cut and 'lacer') or (c.scratch and not o.scratch and 'scratch') or nil
  if kind then
   local infect=roll(v[kind]);local part=parts:get(i)
   part:SetInfected(infect);c.infected=infect;changed=changed+1
   W.log[#W.log+1]=kind..':'..(infect and 'infected' or 'clean')
  end
 end
 for _,c in pairs(cur.parts) do if c.infected then any=true end end
 if changed>0 then
  if any and not bd:IsInfected() then
   bd:setInfected(true);bd:setInfectionTime(bd:getCurrentTimeForInfection());bd:setInfectionMortalityDuration(-1)
  elseif not any and bd:IsInfected() and not prev.infected then
   bd:setInfected(false)
  end
  cur.infected=bd:IsInfected()
 end
 return changed
end
function W.OnDamage(character,kind,amount)
 if W.busy or not authority() or not isPlayer(character) then return end
 if kind and not W.seen[tostring(kind)] then W.seen[tostring(kind)]=true;print('[Survivor PDA] damage type seen: '..tostring(kind)) end
 if kind~='ZOMBIE' or not Rules.Enabled() then return end
 local k=key(character);W.hit[k]=now()
 if not W.state[k] then pcall(function() W.state[k]=W.Snapshot(character) end) end
 local dmg=tonumber(amount) or 0;local f=stageValues().dmg
 if dmg>0 and math.abs(f-1)>1e-6 then
  W.busy=true
  pcall(function()
   local bd=character:getBodyDamage();local d=(f-1)*dmg
   if d>0 then bd:ReduceGeneralHealth(d) else bd:AddGeneralHealth(-d) end
  end)
  W.busy=false
 end
end
function W.Sweep()
 if W.broken or not authority() then return end
 local t=now();if t-W.last<W.SWEEP_MS then return end;W.last=t
 -- one failure switches the sweep off (a Java error would otherwise be logged 4 times a second)
 local ok,err=pcall(function()
  W.snapAt=W.snapAt or {}
  for _,p in ipairs(W.Players()) do
   local k=key(p);local h=W.hit[k]
   if h and t-h<=W.WINDOW_MS+W.SWEEP_MS and t>=h then W.Check(p)
   elseif not W.state[k] or t-(W.snapAt[k] or 0)>=2000 or t<(W.snapAt[k] or 0) then W.state[k]=W.Snapshot(p);W.snapAt[k]=t end
  end
 end)
 if not ok then W.broken=true;print('[Survivor PDA] danger wounds off: '..tostring(err)) end
 while #W.log>20 do table.remove(W.log,1) end
end
if Events then
 if Events.OnPlayerGetDamage then Events.OnPlayerGetDamage.Add(W.OnDamage) end
 if Events.OnTick then require('PRPGE_Tick').Add(W.Sweep,1,'DangerWounds') end
end
return W
