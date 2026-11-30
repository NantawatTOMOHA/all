-- Survivor PDA 1.0.3: NPC mods whose people are zombie bodies ("shells"). Never a dependency: each check runs only when
-- its mod is active (PRPGE_Compat), otherwise every zombie is a zombie and nothing changes.
--  * Bandits: its NPCs carry the animation variable "Bandit" (the variable never exists without the mod).
--  * Project A-Life [ALIFE NPCS] (ProjectALifeNPCs, also with its Jeem extension): its public check
--    ProjectALife.Interop.isNpc, or its own markers (ModData ProjectALifeOwned / ProjectALifeActor, variable ALifeActor).
-- N.IsNPC(zombie): an NPC, not a zombie. World danger, class bonus damage, horde raids, the loot guard, the extra zombies
-- count and the Scout radar leave NPCs alone (their own mod runs their speed, health and wounds).
-- N.Kind(zombie,player): 'zombie', 'bandit' (an NPC hostile to the player: double kill XP) or 'npc' (any other NPC:
-- no zombie kill rewards). A-Life: a bandit is an NPC whose faction is hostile to the player by its standing
-- (A-Life's Reputation.escalationBaseline), so provoking a friendly NPC never turns it into one.
-- Bandits: hostile unless its brain says otherwise (BanditBrain.Get(zombie).hostile == false: a companion).
local Compat=require 'PRPGE_Compat'
local N={XP={zombie=1,bandit=2,npc=0}}
local function md(z)
 local ok,d=pcall(function() return z:getModData() end)
 if ok and type(d)=='table' then return d end
end
local function flag(z,name)
 local ok,v=pcall(function() return z:getVariableBoolean(name) end)
 return ok and v==true
end
local function aLifeOn() return Compat.Active('ProjectALifeNPCs') end
function N.ALife(z)
 if not z or not aLifeOn() then return false end
 local api=ProjectALife and ProjectALife.Interop
 if api and api.isNpc then
  local ok,yes=pcall(api.isNpc,z)
  if ok and yes==true then return true end
 end
 local d=md(z)
 if d and (d.ProjectALifeOwned==true or d.ProjectALifeActor==true) then return true end
 return flag(z,'ALifeActor')
end
function N.Bandit(z) return z~=nil and Compat.Active('Bandits') and flag(z,'Bandit') end   -- 1.0.7: only with Bandits active
-- 1.0.12 (replaces the line above, kept for the 1.0.7 byte checks): Bandits V2 (mod id Bandits2) too. Its marker is set only on the players' games and cleared by its own death
-- handler: a bandit is also known by isDeadBandit (it died one), its brain (ModData) or, on a server, its cluster record
function N.BanditsOn() return Compat.Active('Bandits') or Compat.Active('Bandits2') end
function N.BanditBrain(z)
 local d=md(z);if d and type(d.brain)=='table' then return d.brain end
 if type(BanditBrain)=='table' and BanditBrain.Get then local ok,b=pcall(BanditBrain.Get,z);if ok and type(b)=='table' then return b end end   -- its own lookup
 if type(GetBanditClusterData)=='function' and type(BanditUtils)=='table' and BanditUtils.GetZombieID then
  local ok,b=pcall(function() local id=BanditUtils.GetZombieID(z);local c=GetBanditClusterData(id);return c and c[id] end)
  if ok and type(b)=='table' then return b end
 end
end
function N.Bandit(z)
 if z==nil or not N.BanditsOn() then return false end   -- 1.0.7: only with Bandits active
 if flag(z,'Bandit') then return true end
 local d=md(z);if d and d.isDeadBandit==true then return true end
 return N.BanditBrain(z)~=nil
end
-- Survivor PDA 1.0.6: Stay With Me (mod id Bridge): its companion is a zombie body with its own markers
function N.StayWithMe(z)
 if not z or not Compat.Active('Bridge') then return false end
 if flag(z,'NotAloneBody') or flag(z,'SurvivorNPC') then return true end
 local d=md(z);return d~=nil and d.notAloneBody==true
end
function N.IsNPC(z) return z~=nil and (N.Bandit(z) or N.ALife(z) or N.StayWithMe(z)) end
local function banditHostile(z)
 local brain=N.BanditBrain(z)   -- 1.0.12: also the server's cluster record
 if type(brain)=='table' and brain.hostile==false then return false end
 return true
end
local function aLifeHostile(z,player)
 local rep=ProjectALife and ProjectALife.Reputation
 if not (rep and rep.escalationBaseline) then return false end
 local ok,base=pcall(rep.escalationBaseline,z,player)
 return ok and base=='hostile'
end
function N.Kind(z,player)
 if not z then return 'zombie' end
 if N.Bandit(z) then return banditHostile(z) and 'bandit' or 'npc' end
 if N.ALife(z) then return aLifeHostile(z,player) and 'bandit' or 'npc' end
 if N.StayWithMe(z) then return 'npc' end   -- 1.0.6: a companion, never a zombie reward
 return 'zombie'
end
function N.XPFactor(z,player) return N.XP[N.Kind(z,player)] or 1 end
PRPGE_NPCs=N
return N
