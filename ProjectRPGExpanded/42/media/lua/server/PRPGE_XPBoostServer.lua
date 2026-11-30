-- Survivor PDA: the XP event an admin starts from the admin panel. Every XP reward of the mod (kills, actions, traders,
-- elixirs: everything through RPG_Server_Commands.GiveXP) is multiplied for everyone until it ends, on the server's
-- real clock (getTimestampMs), not game time; it ends on its own and the XP is as before. Kept in the world's mod
-- data (a restart keeps it, a running event goes on to its end). Every survivor gets a SURVIVOR.NET mail; the
-- clients get the multiplier, the end and the server's clock (the HUD counts down).
local Commands=require 'RPG_Server_Commands'
local B={MODULE='PRPGEBoost',KEY='PRPGE_XPBoost',MIN_MULT=1.1,MAX_MULT=10,MIN_MIN=1,MAX_MIN=10080,live=nil,skip=false}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function ms() return getTimestampMs and getTimestampMs() or 0 end
local function data() if not ModData or not ModData.getOrCreate then return {} end;return ModData.getOrCreate(B.KEY) end
-- the running event, or nil (an ended one is cleared)
function B.Active()
 if B.live==false then return nil end
 local s=data();local e=tonumber(s.endsAt)
 if e and e>ms() and (tonumber(s.mult) or 0)>1 then B.live=true;return s end
 if s.endsAt~=nil then B.ended={mult=s.mult,mins=s.mins,id=s.id};s.endsAt=nil;s.mult=nil end   -- it just ran out: the end mail goes once
 B.live=false;return nil
end
function B.Factor() local s=B.Active();return s and tonumber(s.mult) or 1 end
function B.State()
 local s=B.Active()
 return {mult=s and tonumber(s.mult) or 1,endsAt=s and tonumber(s.endsAt) or 0,id=s and s.id or nil,mins=s and s.mins or nil,now=ms()}
end
local function online()
 local t={}
 if single() then local p=getSpecificPlayer and getSpecificPlayer(0);if p then t[#t+1]=p end
 elseif getOnlinePlayers then local l=getOnlinePlayers();for i=0,l:size()-1 do t[#t+1]=l:get(i) end end
 return t
end
function B.Send(p)
 local st=B.State()
 if single() then if triggerEvent then triggerEvent('OnServerCommand',B.MODULE,'State',st) end
 elseif p and sendServerCommand then sendServerCommand(p,B.MODULE,'State',st) end
end
function B.Broadcast() if single() then B.Send(nil) else for _,p in ipairs(online()) do B.Send(p) end end end
-- the SURVIVOR.NET mail to every survivor the network knows (one of three, the same for everyone); kind 'end': the
-- party is over (three more)
function B.Mail(s,kind)
 local ok,M=pcall(require,'PRPGE_MailServer');if not (ok and type(M)=='table' and M.SystemMail and M.Data) then return 0 end
 local names={}
 for _,p in ipairs(online()) do local u=p.getUsername and tostring(p:getUsername() or '') or '';if u~='' then names[u]=true end end
 local okD,d=pcall(M.Data);if okD and type(d)=='table' and type(d.users)=='table' then for u in pairs(d.users) do names[u]=true end end
 local n=0
 local sys=kind=='end' and 'XPBoostEnd' or 'XPBoost';local v=kind=='end' and (ZombRand and ZombRand(3) or 0)+1 or s.v
 for u in pairs(names) do if pcall(M.SystemMail,u,{sys=sys,v=v,mult=s.mult,mins=s.mins,bid=s.id}) then n=n+1 end end
 return n
end
function B.Start(by,mult,minutes)
 mult=tonumber(mult);minutes=math.floor(tonumber(minutes) or 0)
 if not mult or mult<B.MIN_MULT or mult>B.MAX_MULT or minutes<B.MIN_MIN or minutes>B.MAX_MIN then return false end
 local s=data();local t=ms()
 s.mult=math.floor(mult*100+.5)/100;s.mins=minutes;s.startedAt=t;s.endsAt=t+minutes*60000
 s.id=tostring(t);s.v=(ZombRand and ZombRand(3) or 0)+1
 s.by=by and by.getUsername and tostring(by:getUsername() or '') or ''
 B.live=true
 if ModData and ModData.transmit and not single() then pcall(ModData.transmit,B.KEY) end
 B.Broadcast();B.Mail(s)
 print('[Survivor PDA] XP event x'..tostring(s.mult)..' for '..minutes..' min by '..tostring(s.by))
 return true
end
function B.Stop()
 local s=data();local was={mult=s.mult,mins=s.mins,id=s.id};s.endsAt=nil;s.mult=nil;B.live=false;B.ended=nil
 B.Broadcast();if was.mult then B.Mail(was,'end') end;return true
end
-- every XP reward through GiveXP, once (the admin's exact gifts are not multiplied)
if not Commands._PRPGE_XPBOOST then
 Commands._PRPGE_XPBOOST=true
 local give=Commands.GiveXP
 Commands.GiveXP=function(player,amt,...)
  if not B.skip then local f=B.Factor();local n=tonumber(amt);if f>1 and n and n>0 then amt=n*f end end
  return give(player,amt,...)
 end
end
-- the admin panel's commands (the admin server checks the sender)
local okA,Admin=pcall(require,'PRPGE_AdminServer')
if okA and type(Admin)=='table' and Admin.ACTIONS and not Admin._PRPGE_XPBOOST then
 Admin._PRPGE_XPBOOST=true
 local gift=Admin.ACTIONS.GiveXP
 Admin.ACTIONS.GiveXP=function(...) B.skip=true;local ok,r=pcall(gift,...);B.skip=false;if not ok then error(r) end;return r end
 Admin.ACTIONS.XPBoost=function(p,tp,args) if not B.Start(p,args.mult,args.minutes) then return 'AdminInvalid' end;return nil end
 Admin.ACTIONS.XPBoostEnd=function(p,tp,args) if not B.Active() then return 'AdminXPNone' end;B.Stop();return nil end
end
-- a client asks for the state (joining, loading)
if Events and Events.OnClientCommand then Events.OnClientCommand.Add(function(module,command,p) if module==B.MODULE and command=='Get' then B.Send(p) end end) end
-- the end reaches every client at once (a cheap check once a second; nothing to do without an event)
local seen=nil
require('PRPGE_Tick').Add(function()
 if B.live==false and seen==nil then return end
 local on=B.Active()~=nil
 if seen==true and not on then B.Broadcast();if B.ended then B.Mail(B.ended,'end');B.ended=nil end end
 seen=on or nil
end,60,'XPBoostEnd')
PRPGE_XPBoostServer=B
return B
