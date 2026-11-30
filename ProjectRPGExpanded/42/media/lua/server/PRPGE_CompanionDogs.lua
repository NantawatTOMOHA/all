-- Survivor PDA 1.0.6: Companion Dogs support, only while that mod is active (player request: "the zombies its dogs kill
-- give the player no XP"). Its dogs kill with zombie:Kill(dog), so the game credits the dog: our kill guard never pays a
-- death credited to someone else, and in single player the dog mod does not raise the owner's kill counter either.
-- Now a zombie killed by a companion dog pays the dog's owner a share of a normal kill (M.SHARE), once per death through
-- the same guard as every kill (a multiplayer game reporting the same death later is never paid again). Its files are
-- never changed; only its own lookups are used (CompanionDogs.isDog / isCompanion / getOwnerPlayer).
local Compat=require 'PRPGE_Compat'
local K=require 'PRPGE_KillGuard'
local M={SHARE=0.5,paid=0}
-- the share of a kill's XP: the 'Companion kill XP (%)' setting (default 50)
function M.Share()
 local ok,v=pcall(function() return require('PRPGE_Settings').Get('CompanionKillXP') end)
 v=ok and tonumber(v) or nil;if not v then return M.SHARE end
 return math.max(0,math.min(100,v))/100
end
local function authority() return not (type(isClient)=='function' and isClient()) end
-- the owner of the companion dog that killed this zombie, else nil
function M.Owner(zombie)
 if not zombie or not Compat.Active('CompanionDogs') then return nil end
 local CD=CompanionDogs
 if type(CD)~='table' or type(CD.isDog)~='function' or type(CD.getOwnerPlayer)~='function' then return nil end
 local by=nil;pcall(function() by=zombie:getAttackedBy() end)
 if not by or not instanceof(by,'IsoAnimal') then return nil end
 local ok,dog=pcall(CD.isDog,by);if not ok or not dog then return nil end
 if type(CD.isCompanion)=='function' then local okC,c=pcall(CD.isCompanion,by);if okC and c==false then return nil end end
 local okO,owner=pcall(CD.getOwnerPlayer,by)
 if okO and owner and instanceof(owner,'IsoPlayer') then return owner end
 return nil
end
function M.OnDeath(zombie)
 if not authority() then return end
 local owner=M.Owner(zombie);if not owner then return end
 local f=K.XPFactor(zombie);if f<=0 then return end   -- a normal NPC: no zombie reward
 if not K.First(zombie,'xp') then return end           -- once per death, by any path
 local share=M.Share();if share<=0 then return end
 if type(PRPGE_RewardKills)=='function' then PRPGE_RewardKills(owner,1,zombie,share,f-1);M.paid=M.paid+1 end
end
-- Stay With Me (mod id Bridge, client/PRPGE_StayWithMe.lua): its companion's kills, seen by her owner's game.
-- Single player: the owner's game is the server - paid at once, once per death.
function PRPGE_CompanionKill(owner,zombie)
 if not owner or not zombie or not Compat.Active('Bridge') then return false end
 local f=K.XPFactor(zombie);if f<=0 then return false end
 if not K.First(zombie,'xp') then return false end
 local share=M.Share and M.Share() or M.SHARE;if share<=0 then return false end
 if type(PRPGE_RewardKills)~='function' then return false end
 PRPGE_RewardKills(owner,1,zombie,share,f-1);M.paid=M.paid+1;return true
end
-- Multiplayer: only a death the server saw itself, near this player, nobody was paid for, no other player killed.
function M.Reported(player,args)
 if not player or type(args)~='table' or not authority() or not Compat.Active('Bridge') then return false end
 local e=K.TakeDeath and K.TakeDeath(player,tonumber(args.i),tonumber(args.x),tonumber(args.y));if not e then return false end
 local share=M.Share and M.Share() or M.SHARE;if share<=0 or type(PRPGE_RewardKills)~='function' then return false end
 PRPGE_RewardKills(player,1,nil,share,e.kind=='bandit' and 1 or 0);M.paid=M.paid+1;return true
end
if Events and Events.OnZombieDead then Events.OnZombieDead.Add(function(z) pcall(M.OnDeath,z) end) end
if Events and Events.OnClientCommand then Events.OnClientCommand.Add(function(module,command,player,args)
 if module=='PRPGECompanion' and command=='Kill' then pcall(M.Reported,player,args) end
end) end
return M
