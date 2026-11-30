-- Survivor PDA 1.0.12 (user): three more world events next to the XP event and the Mystery Box hunt, and the EVENT
-- TICKETS that start them.
--   blood   EVIL BLOOD: every credited kill of every survivor can leave Evil Blood in the body at the event's chance -
--           also without the Blood Collector node (with the node its own roll still gives one too: a second chance)
--   soul    EVIL SOULS: the same with Evil Souls (Soul Collector)
--   money   MONEY: the money a body carries (wallets too) times the event's multiplier
-- Each on the server's real clock (getTimestampMs), kept in the world's mod data (PRPGE_DropEvents), ending on its own;
-- the clients get them all in one 'Drops' message (module PRPGEBoost, like the XP event) for the HUD side tags.
-- TICKETS (Base.PRPGE_Ticket*): a very rare find in a zombie's body (TicketDropPercent per credited kill for all of
-- them together, shared by their weights TicketWeight*); right-click > Activate starts that event for everyone on the
-- server for TicketMinutes real minutes with the ticket stats (TicketXPMult, TicketBoxChance, TicketBloodChance,
-- TicketSoulChance, TicketMoneyMult); a ticket used while its event runs only adds its minutes (the stats stay).
-- Single player: the same code on the player's game.
if isClient and isClient() then return {} end
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
local E={MODULE='PRPGEBoost',TMODULE='PRPGETicket',KEY='PRPGE_DropEvents',KINDS={'blood','soul','marrow','bile','money'},live=nil,
 ITEM={blood='RPGSkillTree.Evil_Blood',soul='RPGSkillTree.Evil_Soul',marrow='Base.PRPGE_EvilMarrow',bile='Base.PRPGE_EvilBile'},MONEY='Base.Money',BUNDLE='Base.MoneyBundle',
 LIMIT={blood={.5,100},soul={.5,100},marrow={.5,100},bile={.5,100},money={1.1,10}},MIN_MIN=1,MAX_MIN=10080,USE_GAP=800,lastUse={}}
-- the tickets: item type -> its event and the settings of its stats
E.TICKETS={
 {t='Base.PRPGE_TicketXP',ev='xp',w='TicketWeightXPEvent',v='TicketXPMult',dv=2},
 {t='Base.PRPGE_TicketBox',ev='box',w='TicketWeightBox',v='TicketBoxChance',dv=6},
 {t='Base.PRPGE_TicketBlood',ev='blood',w='TicketWeightBlood',v='TicketBloodChance',dv=25},
 {t='Base.PRPGE_TicketSoul',ev='soul',w='TicketWeightSoul',v='TicketSoulChance',dv=25},
 {t='Base.PRPGE_TicketMarrow',ev='marrow',w='TicketWeightMarrow',v='TicketMarrowChance',dv=25},   -- 1.0.12: the clothing forge's materials
 {t='Base.PRPGE_TicketBile',ev='bile',w='TicketWeightBile',v='TicketBileChance',dv=25},
 {t='Base.PRPGE_TicketMoney',ev='money',w='TicketWeightMoney',v='TicketMoneyMult',dv=2}}
E.BY_TYPE={};for _,k in ipairs(E.TICKETS) do E.BY_TYPE[k.t]=k end
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function ms() local ok,v=pcall(getTimestampMs);return ok and tonumber(v) or 0 end
local cfgCache,cfgAt={},-1e9
local function cfg(key,default)
 local t=ms();if t-cfgAt>=1000 or t<cfgAt then cfgCache={};cfgAt=t end
 local c=cfgCache[key];if c~=nil then if c==E then return default end;return c end
 local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end)
 if ok and v~=nil then cfgCache[key]=v;return v end
 cfgCache[key]=E;return default
end
function E.ForgetSettings() cfgAt=-1e9 end
local function num(key,default,lo,hi) local v=tonumber(cfg(key,default));if not v or v~=v then v=default end;return math.max(lo,math.min(hi,v)) end
local function user(p) local ok,u=pcall(function() return p:getUsername() end);return ok and u and tostring(u) or '' end
local function display(p)
 local ok,n=pcall(function() local d=p:getDescriptor();return d:getForename()..' '..d:getSurname() end)
 if ok and type(n)=='string' and n:gsub('%s','')~='' then return n end
 return user(p)
end
local function data()
 local d=ModData and ModData.getOrCreate and ModData.getOrCreate(E.KEY) or E._mem
 if not d then E._mem={};d=E._mem end
 return d
end
local function online()
 local t={}
 if single() then local p=getSpecificPlayer and getSpecificPlayer(0);if p then t[#t+1]=p end
 elseif getOnlinePlayers then local ok,l=pcall(getOnlinePlayers);if ok and l then for i=0,l:size()-1 do t[#t+1]=l:get(i) end end end
 return t
end
local function send(p,module,cmd,args)
 if single() then if triggerEvent then triggerEvent('OnServerCommand',module,cmd,args) end
 elseif p and sendServerCommand then sendServerCommand(p,module,cmd,args) end
end
----------------------------------------------------------------------------
-- The events.
----------------------------------------------------------------------------
-- the running event of a kind, or nil (an ended one is cleared)
function E.Active(kind)
 local s=data()[kind];if type(s)~='table' then return nil end
 local e=tonumber(s.endsAt)
 if e and e>ms() and (tonumber(s.v) or 0)>0 then return s end
 data()[kind]=nil;return nil
end
-- the chance (blood, soul: 0..1) or the multiplier (money: 1 = none) a kill gets now
function E.Value(kind)
 if E.live==false then return kind=='money' and 1 or 0 end
 local s=E.Active(kind)
 if kind=='money' then return s and tonumber(s.v) or 1 end
 return s and (tonumber(s.v) or 0)/100 or 0
end
function E.State()
 local out={now=ms()}
 for _,k in ipairs(E.KINDS) do local s=E.Active(k);out[k]=s and {v=s.v,endsAt=s.endsAt,mins=s.mins,id=s.id} or nil end
 return out
end
function E.Any() for _,k in ipairs(E.KINDS) do if E.Active(k) then return true end end;return false end
function E.Send(p) send(p,E.MODULE,'Drops',E.State()) end
function E.Broadcast() if single() then E.Send(nil) else for _,p in ipairs(online()) do E.Send(p) end end end
local function valid(kind,v,minutes)
 local l=E.LIMIT[kind];v=tonumber(v);minutes=math.floor(tonumber(minutes) or 0)
 if not l or not v or v<l[1] or v>l[2] or minutes<E.MIN_MIN or minutes>E.MAX_MIN then return nil end
 return math.floor(v*100+.5)/100,minutes
end
function E.Start(kind,by,v,minutes)
 v,minutes=valid(kind,v,minutes);if not v then return false end
 local t=ms();local d=data()
 d[kind]={v=v,mins=minutes,startedAt=t,endsAt=t+minutes*60000,id=kind:sub(1,1)..tostring(t),by=by and user(by) or ''}
 E.live=true
 if ModData and ModData.transmit and not single() then pcall(ModData.transmit,E.KEY) end
 E.Broadcast()
 print('[Survivor PDA] '..kind..' event '..tostring(v)..' for '..minutes..' min by '..tostring(d[kind].by))
 return true
end
-- a ticket: a running event of that kind only gets the minutes; else it starts with the ticket's value
function E.Extend(kind,by,v,minutes)
 local s=E.Active(kind)
 if not s then return E.Start(kind,by,v,minutes),'start' end
 minutes=math.max(1,math.floor(tonumber(minutes) or 0))
 -- never longer than an event an admin can start (E.MAX_MIN from now)
 local cap=ms()+E.MAX_MIN*60000;local to=math.min(cap,tonumber(s.endsAt)+minutes*60000);local add=math.max(0,math.floor((to-tonumber(s.endsAt))/60000))
 s.endsAt=to;s.mins=(tonumber(s.mins) or 0)+add
 if ModData and ModData.transmit and not single() then pcall(ModData.transmit,E.KEY) end
 E.Broadcast();return true,'more'
end
function E.Stop(kind) if not E.Active(kind) then return false end;data()[kind]=nil;E.Broadcast();return true end
-- the XP event and the box hunt take a ticket the same way (their own modules, their own mails when they start)
local function xpMod() local ok,B=pcall(require,'PRPGE_XPBoostServer');return ok and type(B)=='table' and B.Start and B or nil end
local function huntMod() local ok,H=pcall(require,'PRPGE_BoxHuntServer');return ok and type(H)=='table' and H.Start and H or nil end
local function more(mod,key,minutes)
 local s=ModData.getOrCreate(key);local cap=ms()+E.MAX_MIN*60000;local to=math.min(cap,tonumber(s.endsAt)+minutes*60000)
 s.mins=(tonumber(s.mins) or 0)+math.max(0,math.floor((to-tonumber(s.endsAt))/60000));s.endsAt=to
 if ModData.transmit and not single() then pcall(ModData.transmit,key) end
 mod.Broadcast()
end
function E.ExtendXP(by,mult,minutes)
 local B=xpMod();if not B then return false end
 if B.Active() then more(B,B.KEY,minutes);return true,'more' end
 return B.Start(by,mult,minutes),'start'
end
function E.ExtendHunt(by,chance,minutes)
 local H=huntMod();if not H then return false end
 if H.Active() then more(H,H.KEY,minutes);return true,'more' end
 return H.Start(by,chance,minutes),'start'
end
----------------------------------------------------------------------------
-- Tickets.
----------------------------------------------------------------------------
function E.TicketMinutes() return math.floor(num('TicketMinutes',15,1,1440)) end
function E.TicketValue(k) return num(k.v,k.dv,k.ev=='xp' and 1.1 or k.ev=='money' and 1.1 or .5,k.ev=='xp' and 10 or k.ev=='money' and 10 or 100) end
-- one ticket: what it starts (ok, 'start' | 'more')
function E.UseTicket(p,k)
 local mins=E.TicketMinutes();local v=E.TicketValue(k)
 if k.ev=='xp' then return E.ExtendXP(p,v,mins) end
 if k.ev=='box' then return E.ExtendHunt(p,v,mins) end
 return E.Extend(k.ev,p,v,mins)
end
local function findItem(p,id)
 local okD,PD=pcall(require,'PRPGE_PlayerTradeData')
 if okD and type(PD)=='table' and PD.Index then local by=PD.Index(p);return by[id] end
 local inv=p:getInventory();local items=inv:getItems()
 for i=0,items:size()-1 do local it=items:get(i);local ok,iid=pcall(function() return it:getID() end);if ok and iid==id then return it end end
end
function E.Use(p,args)
 if not p then return 'TicketFailed' end
 local me=user(p);local t=ms();if E.lastUse[me] and t-E.lastUse[me]<E.USE_GAP then return 'TicketTooFast' end
 local id=tonumber(args and args.id);local it=id and findItem(p,id)
 if not it then return 'TicketGone' end
 local ok0,ft=pcall(function() return it:getFullType() end);local k=ok0 and E.BY_TYPE[tostring(ft)]
 if not k then return 'TicketFailed' end
 E.lastUse[me]=t
 local okU,started,how=pcall(E.UseTicket,p,k)
 if not okU or not started then if not okU then print('[Survivor PDA] ticket: '..tostring(started)) end;return 'TicketFailed' end
 pcall(function() if p:isEquipped(it) then p:removeFromHands(it) end end)   -- a ticket in the hands leaves them first (as vanilla)
 local c=it:getContainer();if c then c:Remove(it);if sendRemoveItemFromContainer then pcall(sendRemoveItemFromContainer,c,it) end end
 local info={ev=k.ev,how=how,mins=E.TicketMinutes(),v=E.TicketValue(k),n=display(p),u=me}
 if single() then send(nil,E.TMODULE,'Used',info) else for _,q in ipairs(online()) do send(q,E.TMODULE,'Used',info) end end
 print('[Survivor PDA] '..me..' used a '..k.ev..' ticket ('..tostring(how)..')')
 return nil
end
-- a credited kill: at TicketDropPercent one ticket, picked by the weights
function E.RollTicket(r1,r2)
 local pct=num('TicketDropPercent',.05,0,100);if pct<=0 then return nil end
 r1=r1 or (ZombRandFloat and ZombRandFloat(0,100) or ZombRand(1000000)/10000)
 if r1>=pct then return nil end
 local total=0;for _,k in ipairs(E.TICKETS) do total=total+math.max(0,num(k.w,1,0,100)) end
 if total<=0 then return nil end
 r2=r2 or (ZombRandFloat and ZombRandFloat(0,total) or ZombRand(1000000)/1000000*total)
 local acc=0
 for _,k in ipairs(E.TICKETS) do local w=math.max(0,num(k.w,1,0,100));acc=acc+w;if w>0 and r2<acc then return k.t end end
 return nil
end
----------------------------------------------------------------------------
-- The kill: what the body gets.
----------------------------------------------------------------------------
local function roll(p) if p<=0 then return false end;if p>=1 then return true end;local r=ZombRandFloat and ZombRandFloat(0,1) or ZombRand(1000000)/1000000;return r<p end
local function count(inv,t) local ok,l=pcall(function() return inv:getAllTypeRecurse(t) end);return ok and l and l:size() or 0 end
local function add(inv,t,n) local got=0;for _=1,n do local ok,it=pcall(function() return inv:AddItem(t) end);if ok and it then got=got+1 end end;return got end
E.stats={blood=0,soul=0,marrow=0,bile=0,money=0,ticket=0}
-- the extras of one credited kill into the zombie's inventory (it becomes the body's)
function E.Fill(zombie,killer)
 local inv=zombie and zombie.getInventory and zombie:getInventory();if not inv then return end
 for _,k in ipairs({'blood','soul','marrow','bile'}) do
  if roll(E.Value(k)) then E.stats[k]=E.stats[k]+add(inv,E.ITEM[k],1) end
 end
 local m=E.Value('money')
 if m>1 then
  local cash,bundles=count(inv,E.MONEY),count(inv,E.BUNDLE)
  local extra=math.floor(cash*(m-1)+.5);local extraB=math.floor(bundles*(m-1)+.5)
  if extra>0 then E.stats.money=E.stats.money+add(inv,E.MONEY,extra) end
  if extraB>0 then E.stats.money=E.stats.money+add(inv,E.BUNDLE,extraB)*100 end
 end
 local tk=E.RollTicket();if tk then E.stats.ticket=E.stats.ticket+add(inv,tk,1) end
end
local function onZombieDead(zombie)
 if not zombie then return end
 -- nothing to do without an event and without tickets (no kill credit asked)
 if E.live==false and num('TicketDropPercent',.05,0,100)<=0 then return end
 -- the player attacker, else (no attacker: multiplayer gun kills) the nearest survivor; NPC / dog kills: nobody
 local okX,KX=pcall(require,'PRPGE_KillXP')
 local killer=nil
 if okX and type(KX)=='table' and KX.Killer then killer=KX.Killer(zombie)
 else pcall(function() killer=zombie:getAttackedBy() end);if killer and not (instanceof and instanceof(killer,'IsoPlayer')) then killer=nil end end
 if not killer then return end
 local okK,K=pcall(require,'PRPGE_KillGuard');if okK and type(K)=='table' and K.First and not K.First(zombie,'evdrop') then return end
 local okN,N=pcall(require,'PRPGE_NPCs');if okN and type(N)=='table' and N.IsNPC and N.IsNPC(zombie) then return end
 E.Fill(zombie,killer)
end
if Events and Events.OnZombieDead then Events.OnZombieDead.Add(onZombieDead) end
----------------------------------------------------------------------------
-- Commands, admin actions, the end of an event.
----------------------------------------------------------------------------
local okA,Admin=pcall(require,'PRPGE_AdminServer')
if okA and type(Admin)=='table' and Admin.ACTIONS and not Admin._PRPGE_DROPS then
 Admin._PRPGE_DROPS=true
 Admin.ACTIONS.DropEvent=function(p,tp,args) if not E.Start(tostring(args.kind),p,args.v,args.minutes) then return 'AdminInvalid' end;return nil end
 Admin.ACTIONS.DropEventEnd=function(p,tp,args) if not E.Stop(tostring(args.kind)) then return 'AdminDropNone' end;return nil end
end
if Events and Events.OnClientCommand then
 Events.OnClientCommand.Add(function(module,command,p,args)
  if module==E.MODULE and command=='Get' then E.Send(p)
  elseif module==E.TMODULE and command=='Use' then local code=E.Use(p,args);if code then send(p,E.TMODULE,'Result',{ok=false,code=code}) end end
 end)
end
PRPGE_SP_Ticket=function(p,command,args)
 if not single() or command~='Use' then return false end
 local code=E.Use(p,args);if code then send(p,E.TMODULE,'Result',{ok=false,code=code}) end;return code==nil
end
local seen=nil
require('PRPGE_Tick').Add(function()
 if isClient and isClient() then return end
 if E.live==false and seen==nil then return end
 local on=E.Any()
 if seen==true and not on then E.Broadcast() end
 -- one ended while others run: everyone gets the new list
 if on then local n=0;for _,k in ipairs(E.KINDS) do if E.Active(k) then n=n+1 end end;if E.count and n<E.count then E.Broadcast() end;E.count=n else E.count=0 end
 E.live=on;seen=on or nil
end,60,'DropEventsEnd')
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() E.live=E.Any() end) end
if Events and Events.OnServerStarted then Events.OnServerStarted.Add(function() E.live=E.Any() end) end
PRPGE_DropEventsServer=E
return E
