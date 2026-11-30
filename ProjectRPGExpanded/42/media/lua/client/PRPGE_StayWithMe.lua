-- Survivor PDA 1.0.6: Stay With Me support (mod id Bridge), only while that mod is active (the user's request): a zombie
-- the companion kills gives her owner a share of a kill's XP ('Companion kill XP (%)'). She fights on her owner's game,
-- hitting with the game's shared hit zombie as the attacker, and her own ledger (BridgeKills.confirm / sweep) marks a
-- zombie she hit as killed when it dies. A death counts as hers only when that shared hit zombie is still its attacker
-- (a finishing blow of the player is the player's own kill). Single player: paid at once, once per death (the kill guard).
-- Multiplayer: the game only reports the death (network id and place); the server pays only a death it saw itself,
-- near this player, that nobody was paid for and no other player killed. Its files are never changed.
local Compat=require 'PRPGE_Compat'
local M={done=false,sent=0}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
-- her hits set the game's shared hit zombie as the attacker
function M.Hers(z)
 local by,fake=nil,nil
 pcall(function() by=z:getAttackedBy() end)
 pcall(function() fake=getCell():getFakeZombieForHit() end)
 return by~=nil and fake~=nil and by==fake
end
function M.Kill(z)
 if not z or not M.Hers(z) then return false end
 local p=getSpecificPlayer and getSpecificPlayer(0);if not p then return false end
 if single() then return type(PRPGE_CompanionKill)=='function' and PRPGE_CompanionKill(p,z) or false end
 local x,y=nil,nil;pcall(function() x,y=z:getX(),z:getY() end)
 if not x or not sendClientCommand then return false end
 local id=require('PRPGE_KillGuard').ID(z)
 sendClientCommand(p,'PRPGECompanion','Kill',{i=id or -1,x=math.floor(x*10+.5)/10,y=math.floor(y*10+.5)/10})
 M.sent=M.sent+1;return true
end
local function dead(z)
 local d=false
 pcall(function() d=z:isDead() or (not z:isAlive()) or z:getHealth()<=0 end)
 return d==true
end
-- after every mod's files are loaded (its ledger is ready); never at load time
function M.Install()
 if M.done or not Compat.Active('Bridge') then return false end
 local BK=BridgeKills
 if type(BK)~='table' or type(BK.confirm)~='function' or type(BK.pending)~='table' then return false end
 M.done=true
 local confirm,sweep=BK.confirm,BK.sweep
 BK.confirm=function(z,...)
  local ok=confirm(z,...)
  if ok==true then pcall(M.Kill,z) end
  return ok
 end
 if type(sweep)=='function' then
  BK.sweep=function(...)
   local before={};for z in pairs(BK.pending) do before[#before+1]=z end
   local r=sweep(...)
   for _,z in ipairs(before) do if BK.pending[z]==nil and dead(z) then pcall(M.Kill,z) end end
   return r
  end
 end
 print('[Survivor PDA] Stay With Me: the companion\'s kills give her owner a share of a kill\'s XP')
 return true
end
if Events and Events.OnCreatePlayer then Events.OnCreatePlayer.Add(function() M.Install() end) end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() M.Install() end) end
return M
