-- Survivor PDA: the Mystery Box hunt an admin starts from the admin panel. While it runs, every credited kill of every
-- survivor can drop a Mystery Box at the hunt's chance - also without the Mystery Box node (a survivor with the node
-- gets the higher of the two chances, never both). On the server's real clock (getTimestampMs), not game time; kept in
-- the world's mod data; it ends on its own. Every survivor gets a SURVIVOR.NET mail when it starts and when it ends;
-- the clients get the chance, the end and the server's clock (the HUD side tag counts down).
local Catalog=require 'RPG_Shared_BoxCatalog'
local H={MODULE='PRPGEBoost',KEY='PRPGE_BoxHunt',MIN=.5,MAX=100,MIN_MIN=1,MAX_MIN=10080,live=nil}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function ms() return getTimestampMs and getTimestampMs() or 0 end
local function data() if not ModData or not ModData.getOrCreate then return {} end;return ModData.getOrCreate(H.KEY) end
function H.Active()
 if H.live==false then return nil end
 local s=data();local e=tonumber(s.endsAt)
 if e and e>ms() and (tonumber(s.chance) or 0)>0 then H.live=true;return s end
 if s.endsAt~=nil then H.ended={chance=s.chance,mins=s.mins,id=s.id};s.endsAt=nil;s.chance=nil end
 H.live=false;return nil
end
function H.Chance() local s=H.Active();return s and tonumber(s.chance) or 0 end
function H.State()
 local s=H.Active()
 return {chance=s and tonumber(s.chance) or 0,endsAt=s and tonumber(s.endsAt) or 0,id=s and s.id or nil,mins=s and s.mins or nil,now=ms()}
end
local function online()
 local t={}
 if single() then local p=getSpecificPlayer and getSpecificPlayer(0);if p then t[#t+1]=p end
 elseif getOnlinePlayers then local l=getOnlinePlayers();for i=0,l:size()-1 do t[#t+1]=l:get(i) end end
 return t
end
function H.Send(p)
 local st=H.State()
 if single() then if triggerEvent then triggerEvent('OnServerCommand',H.MODULE,'Hunt',st) end
 elseif p and sendServerCommand then sendServerCommand(p,H.MODULE,'Hunt',st) end
end
function H.Broadcast() if single() then H.Send(nil) else for _,p in ipairs(online()) do H.Send(p) end end end
function H.Mail(s,kind)
 local ok,M=pcall(require,'PRPGE_MailServer');if not (ok and type(M)=='table' and M.SystemMail and M.Data) then return 0 end
 local names={}
 for _,p in ipairs(online()) do local u=p.getUsername and tostring(p:getUsername() or '') or '';if u~='' then names[u]=true end end
 local okD,d=pcall(M.Data);if okD and type(d)=='table' and type(d.users)=='table' then for u in pairs(d.users) do names[u]=true end end
 local v=(ZombRand and ZombRand(3) or 0)+1;local n=0
 for u in pairs(names) do if pcall(M.SystemMail,u,{sys=kind=='end' and 'BoxHuntEnd' or 'BoxHunt',v=v,chance=s.chance,mins=s.mins,bid=s.id}) then n=n+1 end end
 return n
end
function H.Start(by,chance,minutes)
 chance=tonumber(chance);minutes=math.floor(tonumber(minutes) or 0)
 if not chance or chance<H.MIN or chance>H.MAX or minutes<H.MIN_MIN or minutes>H.MAX_MIN then return false end
 local s=data();local t=ms()
 s.chance=math.floor(chance*100+.5)/100;s.mins=minutes;s.startedAt=t;s.endsAt=t+minutes*60000;s.id='h'..tostring(t)
 s.by=by and by.getUsername and tostring(by:getUsername() or '') or ''
 H.live=true;H.ended=nil
 if ModData and ModData.transmit and not single() then pcall(ModData.transmit,H.KEY) end
 H.Broadcast();H.Mail(s,'start')
 print('[Survivor PDA] Mystery Box hunt '..tostring(s.chance)..'% for '..minutes..' min by '..tostring(s.by))
 return true
end
function H.Stop()
 local s=data();local was={chance=s.chance,mins=s.mins,id=s.id};s.endsAt=nil;s.chance=nil;H.live=false;H.ended=nil
 H.Broadcast();if was.chance then H.Mail(was,'end') end;return true
end
-- the kill roll: the hunt's chance for everyone, the node's own chance when it is higher
if not Catalog._PRPGE_HUNT then
 Catalog._PRPGE_HUNT=true
 local roll=Catalog.rollDrop
 Catalog.rollDrop=function(value,player)
  local hc=H.Chance();if hc<=0 then return roll(value,player) end
  local own=Catalog.KillChance and Catalog.KillChance(player) or 0
  if own>=hc then return roll(value,player) end
  local r=tonumber(value);if r==nil then r=ZombRandFloat and ZombRandFloat(0,100) or (ZombRand and ZombRand(1000000)/10000) or 100 end
  r=math.max(0,math.min(99.999999999,r))
  if r>=hc then return nil end
  local boxes=Catalog.DropBoxes and Catalog.DropBoxes('hunt') or Catalog.load().boxes;if #boxes==0 then return nil end   -- 1.0.9: the boxes in the hunt
  return boxes[math.min(#boxes,math.floor(r/hc*#boxes)+1)].id
 end
end
local okA,Admin=pcall(require,'PRPGE_AdminServer')
if okA and type(Admin)=='table' and Admin.ACTIONS and not Admin._PRPGE_HUNT then
 Admin._PRPGE_HUNT=true
 Admin.ACTIONS.BoxHunt=function(p,tp,args) if not H.Start(p,args.chance,args.minutes) then return 'AdminInvalid' end;return nil end
 Admin.ACTIONS.BoxHuntEnd=function(p,tp,args) if not H.Active() then return 'AdminHuntNone' end;H.Stop();return nil end
end
if Events and Events.OnClientCommand then Events.OnClientCommand.Add(function(module,command,p) if module==H.MODULE and command=='Get' then H.Send(p) end end) end
local seen=nil
require('PRPGE_Tick').Add(function()
 if H.live==false and seen==nil then return end
 local on=H.Active()~=nil
 if seen==true and not on then H.Broadcast();if H.ended then H.Mail(H.ended,'end');H.ended=nil end end
 seen=on or nil
end,60,'BoxHuntEnd')
PRPGE_BoxHuntServer=H
return H
