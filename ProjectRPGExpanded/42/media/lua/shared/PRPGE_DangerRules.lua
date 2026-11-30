-- v0.10.94 (Survivor PDA): the danger level controls the zombies. v0.10.95: really applied to the zombie amount.
-- Each danger stage (x the danger difficulty) sets the world's zombie rules - amount, respawn, strength, senses,
-- memory, doors, drag down, fence lunge, infection death time - and the damage zombies do and the infection chance
-- of every scratch, laceration and bite (PRPGE_DangerWounds). Custom difficulty: amount, damage and the three
-- infection chances of each stage come from the Custom danger values.
-- How the game takes them (Build 42.21, IsoWorld.init): SandboxOptions.load -> GameTime.load -> GlobalModData.init
-- (the PDA settings) -> OnLoadMapZones -> OnLoadedMapZones -> ZombiePopulationManager.init, which reads the zombie
-- amount ONCE (onConfigReloaded; only the admin command reloadoptions reads it again) and the game never writes the
-- sandbox back to the save. So the values are put in place on the map zone events of every load (single player,
-- dedicated server and every client): the population manager starts with the danger amount, never the base game's.
-- 1.0.8: the amount builds on the world's own population multiplier (its Zombie count, as this session loaded it):
-- a stage's pop is a factor of it (1 / 1.3 / 1.7 / 2.15 / 2.75, Custom: a percent of it), at most 4 (the game's
-- limit); start and peak multipliers 1 (no base-game curve on top). Strength, senses, memory and
-- doors are read by every zombie the game creates, loads or reuses (IsoZombie.DoZombieStats) - they apply live.
-- A stage that raises the amount while you play is completed by PRPGE_DangerPopulation (extra zombies come in).
local Danger=require 'PRPGE_DangerForce'   -- the stage an admin fixed counts too
local R={}
-- Vanilla enums: Strength 1 superhuman 2 normal 3 weak; Sight / Hearing 1 eagle-pinpoint 2 normal 3 poor;
-- Memory 1 long 2 normal 3 short; Cognition 1 navigate + doors 3 basic navigation; Mortality 4 0-12 h, 5 2-3 days,
-- 6 1-2 weeks; Transmission 1 blood and saliva (the game rolls every wound, then the stage chance decides).
R.STAGES={
 {pop=1, respawnH=0, respawnMul=0,   dmg=0.7, strength=2,scratch=3, lacer=15,bite=85, mortality=6,sight=3,hearing=3,memory=3,cognition=3,doors=0,  dragDown=false,fenceLunge=false},
 {pop=1.3,respawnH=0, respawnMul=0,   dmg=1,   strength=2,scratch=5, lacer=20,bite=95, mortality=5,sight=2,hearing=2,memory=2,cognition=3,doors=0,  dragDown=true, fenceLunge=false},
 {pop=1.7, respawnH=72,respawnMul=0.05,dmg=1.15,strength=2,scratch=7, lacer=25,bite=100,mortality=5,sight=2,hearing=2,memory=2,cognition=3,doors=0,  dragDown=true, fenceLunge=true},
 {pop=2.15, respawnH=48,respawnMul=0.1, dmg=1.3, strength=2,scratch=10,lacer=30,bite=100,mortality=4,sight=2,hearing=2,memory=1,cognition=1,doors=50, dragDown=true, fenceLunge=true},
 {pop=2.75, respawnH=24,respawnMul=0.15,dmg=1.5, strength=1,scratch=15,lacer=40,bite=100,mortality=4,sight=1,hearing=1,memory=1,cognition=1,doors=100,dragDown=true, fenceLunge=true},
}
-- Danger difficulty 1..6 (Easy, Normal, Hard, Very hard, Insane, Custom): amount / damage / infection.
R.MULT={{pop=0.75,dmg=0.8,inf=0.6},{pop=1,dmg=1,inf=1},{pop=1.15,dmg=1.15,inf=1.2},{pop=1.3,dmg=1.3,inf=1.4},{pop=1.5,dmg=1.5,inf=1.7},{pop=1,dmg=1,inf=1}}
R.CUSTOM_FIELDS={{'PopulationPercent','pop',100},{'DamagePercent','dmg',100},{'ScratchInfect','scratch',1},{'LacerationInfect','lacer',1},{'BiteInfect','bite',1}}
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
-- 1.0.8: the world's own population multiplier, read before the danger first changes it (the game loads the sandbox
-- from the save every time and never writes it back)
R.original={}
function R.WorldPop()
 local k='ZombieConfig.PopulationMultiplier'
 if R.original[k]==nil then
  local so=getSandboxOptions and getSandboxOptions();local opt=so and so:getOptionByName(k)
  if not opt then return 0.65 end
  R.original[k]=opt:getValue()
 end
 return math.max(0,tonumber(R.original[k]) or 0.65)
end
local function setting(key)
 local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end)
 if ok then return v end
end
function R.Enabled()
 if not Danger.enabled() then return false end
 local v=setting('DangerZombieRules')
 return v~=false
end
-- Survivor PDA 1.0.5: "Danger controls respawn" off: the world keeps its own respawn hours and multiplier.
function R.RespawnOn() return setting('DangerZombieRespawn')~=false end
-- Survivor PDA 1.0.5: "Danger controls infection" off: the world keeps its own transmission and infection death time,
-- and the game's own infection roll decides every wound (PRPGE_DangerWounds).
function R.InfectionOn() return setting('DangerZombieInfection')~=false end
-- 1.0.12 (Workshop request: no door-opening zombies from the danger): off = the world's own senses, memory and doors
function R.SensesOn() return setting('DangerZombieSenses')~=false end
function R.Stage() return math.max(1,math.min(5,math.floor(tonumber(Danger.stage()) or 1))) end
-- The values of a stage (1..5) at the current difficulty.
function R.Values(stage)
 local n=math.max(1,math.min(5,math.floor(tonumber(stage) or 1)))
 local base=R.STAGES[n];local v={}
 for k,x in pairs(base) do v[k]=x end
 local _,diff=Danger.difficulty();local m=R.MULT[diff] or R.MULT[2]
 if Danger.custom() then
  for _,f in ipairs(R.CUSTOM_FIELDS) do
   local c=tonumber(setting('WorldDangerS'..n..f[1]))
   if c then v[f[2]]=c/f[3] end
  end
 end
 v.popFactor=clamp(v.pop*m.pop,0,10)   -- 1.0.8: x the world's own amount
 v.pop=clamp(R.WorldPop()*v.popFactor,0,Danger.custom() and 4 or 2.5)   -- 1.0.8b: at most 2.5 (vanilla Insane; player report: every stage lagged), Custom up to 4
 if R.WorldPop()>0 then v.popFactor=v.pop/R.WorldPop() end   -- 1.0.8b: the danger page shows the multiple really used (after the cap)
 v.dmg=clamp(v.dmg*m.dmg,0.1,5)
 v.scratch=clamp(v.scratch*m.inf,0,100);v.lacer=clamp(v.lacer*m.inf,0,100);v.bite=clamp(v.bite*m.inf,0,100)
 return v
end
-- Vanilla sandbox option -> value for a stage.
function R.Sandbox(stage)
 local v=R.Values(stage)
 local s={
  ['ZombieConfig.PopulationMultiplier']=v.pop,['ZombieConfig.PopulationStartMultiplier']=1,['ZombieConfig.PopulationPeakMultiplier']=1,
  ['ZombieConfig.RespawnHours']=v.respawnH,['ZombieConfig.RespawnMultiplier']=v.respawnMul,
  -- v0.10.98: toughness Normal - the stage health (World Danger) is the only health rule; a world with Random
  -- toughness otherwise rolled Tough zombies with far more health even at stage 1
  ['ZombieLore.Strength']=v.strength,['ZombieLore.Toughness']=2,['ZombieLore.Transmission']=1,['ZombieLore.Mortality']=v.mortality,
  ['ZombieLore.Sight']=v.sight,['ZombieLore.Hearing']=v.hearing,['ZombieLore.Memory']=v.memory,['ZombieLore.Cognition']=v.cognition,
  ['ZombieLore.DoorOpeningPercentage']=v.doors,['ZombieLore.ZombiesDragDown']=v.dragDown,['ZombieLore.ZombiesFenceLunge']=v.fenceLunge,
 }
 -- 1.0.5: the world's own respawn (its values as this session loaded them, when the danger had already changed them)
 if not R.RespawnOn() then for _,k in ipairs({'ZombieConfig.RespawnHours','ZombieConfig.RespawnMultiplier'}) do s[k]=R.original[k] end end
 if not R.InfectionOn() then for _,k in ipairs({'ZombieLore.Transmission','ZombieLore.Mortality'}) do s[k]=R.original[k] end end
 if not R.SensesOn() then for _,k in ipairs({'ZombieLore.Sight','ZombieLore.Hearing','ZombieLore.Memory','ZombieLore.Cognition','ZombieLore.DoorOpeningPercentage'}) do s[k]=R.original[k] end end
 return s
end
R.ORDER={'ZombieConfig.PopulationMultiplier','ZombieConfig.PopulationStartMultiplier','ZombieConfig.PopulationPeakMultiplier',
 'ZombieConfig.RespawnHours','ZombieConfig.RespawnMultiplier',
 'ZombieLore.Strength','ZombieLore.Toughness','ZombieLore.Transmission','ZombieLore.Mortality','ZombieLore.Sight','ZombieLore.Hearing','ZombieLore.Memory',
 'ZombieLore.Cognition','ZombieLore.DoorOpeningPercentage','ZombieLore.ZombiesDragDown','ZombieLore.ZombiesFenceLunge'}
----------------------------------------------------------------------------
-- Applying: one pcall per call that switches itself off after a failure (the sandbox API is the game's).
----------------------------------------------------------------------------
-- R.original: the world's own values as this session loaded them (the game never saves the sandbox back, so every
-- load starts from them). R.loadedPop: the amount the population manager was started with (it keeps it until the
-- next load); R.targetPop: the amount the danger wants now.
R.applied=nil;R.broken=false
local function write(values)
 local so=getSandboxOptions and getSandboxOptions();if not so then return false end
 local changed=false
 for _,name in ipairs(R.ORDER) do
  local v=values[name]
  if v~=nil then
   local opt=so:getOptionByName(name)
   if opt then
    local cur=opt:getValue()
    if R.original[name]==nil then R.original[name]=cur end
    if cur~=v then opt:setValue(v);changed=true end   -- 1.0.8b: only the options whose value changes
   end
  end
 end
 if not changed then return true end
 so:toLua()
 if so.applySettings then so:applySettings() end
 return true
end
local function currentPop()
 local so=getSandboxOptions and getSandboxOptions()
 local opt=so and so:getOptionByName('ZombieConfig.PopulationMultiplier')
 return opt and tonumber(opt:getValue()) or 1
end
function R.Signature(stage)
 local s=R.Sandbox(stage);local t={tostring(stage)}
 for _,k in ipairs(R.ORDER) do t[#t+1]=tostring(s[k]) end
 return table.concat(t,'|')
end
-- Puts the current stage's values in place (or the world's own values back when switched off).
-- beforePopulation: called on the map zone events, right before the population manager reads the amount.
function R.Update(force,beforePopulation)
 if R.broken then return false end
 local ok,res=pcall(function()
  if not R.Enabled() then
   if R.applied and R.applied~='off' then
    local back={};for _,k in ipairs(R.ORDER) do if R.original[k]~=nil then back[k]=R.original[k] end end
    write(back)
   end
   R.applied='off';R.targetPop=nil
   if beforePopulation or R.loadedPop==nil then R.loadedPop=currentPop() end
   return false
  end
  local stage=R.Stage();local sig=R.Signature(stage)
  if R.loadedPop==nil and not beforePopulation then R.loadedPop=currentPop() end   -- started before the rules
  if sig~=R.applied or force then write(R.Sandbox(stage));R.applied=sig end
  R.stage=stage;R.targetPop=R.Values(stage).pop
  if beforePopulation then R.loadedPop=R.targetPop end
  return true
 end)
 if not ok then R.broken=true;print('[Survivor PDA] danger zombie rules off: '..tostring(res));return false end
 return res
end
-- The amount still missing in the loaded world (1 = nothing; 1.5 = half again as many as the game spawned).
function R.Factor()
 if not R.Enabled() or not R.targetPop or not R.loadedPop then return 1 end
 return R.targetPop/math.max(0.1,R.loadedPop)
end
local function beforePopulation() R.Update(true,true) end
local function tick() R.Update(false,false) end
if Events then
 if Events.OnLoadMapZones then Events.OnLoadMapZones.Add(beforePopulation) end
 if Events.OnLoadedMapZones then Events.OnLoadedMapZones.Add(beforePopulation) end
 if Events.OnGameStart then Events.OnGameStart.Add(tick) end
 if Events.OnServerStarted then Events.OnServerStarted.Add(tick) end
 if Events.EveryTenMinutes then Events.EveryTenMinutes.Add(tick) end
end
return R
